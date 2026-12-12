#!/usr/bin/env bash
set -euo pipefail

cmd="${1:-get-state}"

wifi_list_tsv() {
  nmcli -m multiline -f in-use,ssid,signal,freq,security dev wifi list --rescan no 2>/dev/null | awk '
    function ltrim(s) { sub(/^[ \t]+/, "", s); return s }
    function emit() {
      gsub(/[\t\r\n]/, " ", ssid)
      if (seen && ssid != "" && ssid != "--")
        printf "%s\t%s\t%s\t%s\t%s\n", inuse, ssid, signal, freq, security
      seen = 0
      inuse = ""; ssid = ""; signal = ""; freq = ""; security = ""
    }
    /^IN-USE:/ { if (seen) emit(); inuse = ltrim(substr($0, 8)); seen = 1 }
    /^SSID:/ { ssid = ltrim(substr($0, 6)) }
    /^SIGNAL:/ { signal = ltrim(substr($0, 8)) }
    /^FREQ:/ { freq = ltrim(substr($0, 6)) }
    /^SECURITY:/ { security = ltrim(substr($0, 10)) }
    END { emit() }
  '
}

case "$cmd" in
  get-state)
    wifi_status=$(nmcli -t radio wifi 2>/dev/null || echo "disabled")
    wifi_enabled=false
    [[ "$wifi_status" == "enabled" ]] && wifi_enabled=true

    active_dev=$(nmcli -t -f DEVICE,TYPE,STATE dev 2>/dev/null | awk -F: '$2=="wifi" && $3=="connected"{print $1; exit}' || echo "")
    active_json="null"

    wifi_tsv=""
    if [[ "$wifi_enabled" == "true" ]]; then
      wifi_tsv=$(wifi_list_tsv || true)
    fi

    if [[ -n "$active_dev" && "$wifi_enabled" == "true" ]]; then
      ssid=$(printf '%s\n' "$wifi_tsv" | awk -F'\t' '$1 ~ /\*/{print $2; exit}')
      ip=$(nmcli -t -f IP4.ADDRESS dev show "$active_dev" 2>/dev/null | head -n1 | cut -d: -f2 | cut -d/ -f1 || echo "")

      wifi_line=$(printf '%s\n' "$wifi_tsv" | SSID="$ssid" awk -F'\t' '$2 == ENVIRON["SSID"]{print; exit}')
      sig=$(printf '%s\n' "$wifi_line" | cut -f3)
      freq_mhz=$(printf '%s\n' "$wifi_line" | cut -f4 | tr -cd '0-9')
      [[ -z "$sig" ]] && sig=100
      freq="--"
      if [[ "$freq_mhz" =~ ^[0-9]+$ ]]; then
        freq=$(awk -v f="$freq_mhz" 'BEGIN { printf "%.1f GHz", f / 1000 }')
      fi

      active_json=$(jq -n \
        --arg dev "$active_dev" \
        --arg ssid "$ssid" \
        --arg ip "$ip" \
        --argjson signal "${sig:-100}" \
        --arg freq "$freq" \
        '{
          device: $dev,
          ssid: $ssid,
          ip: $ip,
          signal: ($signal | tonumber),
          frequency: $freq
        }')
    fi

    networks_json="[]"
    if [[ "$wifi_enabled" == "true" ]]; then
      saved_json=$(nmcli -m multiline -f NAME,TYPE connection show 2>/dev/null | awk '
        function ltrim(s) { sub(/^[ \t]+/, "", s); return s }
        /^NAME:/ { name = ltrim(substr($0, 6)) }
        /^TYPE:/ { if (ltrim(substr($0, 6)) ~ /^(wifi|802-11-wireless)$/) print name }
      ' | jq -R . | jq -s . 2>/dev/null || echo "[]")
      networks_json=$(printf '%s\n' "$wifi_tsv" | awk -F'\t' '
        {
          in_use = ($1 ~ /\*/) ? "true" : "false"
          ssid = $2
          if (ssid == "" || ssid == "--") next
          signal = $3
          security = $5
          if (seen[ssid] && seen_signal[ssid] >= signal) next
          seen[ssid] = 1
          seen_signal[ssid] = signal
          printf "%s\t%s\t%s\t%s\n", in_use, ssid, signal, security
        }
      ' | jq -R --argjson saved "${saved_json:-[]}" '
        split("\t") as $fields | {
          inUse: ($fields[0] == "true"),
          ssid: $fields[1],
          signal: ($fields[2] | tonumber),
          security: $fields[3],
          requiresPassword: ($fields[3] != "" and $fields[3] != "--"),
          requiresEnterprise: ($fields[3] | test("802\\.1X|EAP|Enterprise"; "i")),
          isKnown: ($saved | contains([$fields[1]]))
        }
      ' | jq -s 'group_by(.ssid) | map(. as $g | ($g | max_by(.signal)) + {inUse: ($g | any(.inUse))}) | sort_by(-.signal)' 2>/dev/null || echo "[]")
    fi

    jq -n \
      --argjson enabled "$wifi_enabled" \
      --argjson active "$active_json" \
      --argjson networks "$networks_json" \
      '{
        enabled: $enabled,
        active: $active,
        networks: ($networks // [])
      }'
    ;;

  wifi-toggle)
    current=$(nmcli -t radio wifi 2>/dev/null || echo "disabled")
    if [[ "$current" == "enabled" ]]; then
      nmcli radio wifi off >/dev/null 2>&1 || true
    else
      nmcli radio wifi on >/dev/null 2>&1 || true
    fi
    ;;

  wifi-rescan)
    wifi_status=$(nmcli -t radio wifi 2>/dev/null || echo "disabled")
    if [[ "$wifi_status" == "enabled" ]]; then
      nmcli dev wifi rescan >/dev/null 2>&1 || true
      sleep 4
    fi
    ;;

  wifi-connect)
    ssid="${2:-}"
    mode="${3:-}"
    if [[ "$ssid" == -* ]]; then
      jq -n '{success: false, error: "Invalid SSID"}'
      exit 1
    fi
    find_uuid_by_ssid() {
      local target="$1" uuid cand
      while IFS= read -r uuid; do
        [[ -z "$uuid" ]] && continue
        cand=$(nmcli -g 802-11-wireless.ssid connection show uuid "$uuid" 2>/dev/null | head -n1 || true)
        if [[ "$cand" == "$target" ]]; then
          echo "$uuid"
          return 0
        fi
      done < <(nmcli -t -f UUID,TYPE connection show 2>/dev/null | awk -F: '$2 == "802-11-wireless" {print $1}')
      return 1
    }
    identity=""
    pass=""
    if [[ "$mode" == "enterprise" ]]; then
      if [[ ! -t 0 ]]; then
        IFS= read -r identity || true
        IFS= read -r pass || true
      fi
    elif [[ "$mode" != "known" ]]; then
      if [[ ! -t 0 ]]; then
        IFS= read -r pass || true
      fi
    fi

    if [[ -n "$ssid" ]]; then
      set +e
      if [[ "$mode" == "known" ]]; then
        target_uuid=$(find_uuid_by_ssid "$ssid" || true)
        if [[ -n "$target_uuid" ]]; then
          out=$(nmcli connection up uuid "$target_uuid" 2>&1)
          res=$?
        else
          out="Saved connection not found for $ssid"
          res=1
        fi
      elif [[ "$mode" == "enterprise" && -n "$identity" && -n "$pass" ]]; then
        target_uuid=$(find_uuid_by_ssid "$ssid" || true)
        created_new=false
        old_identity=""
        old_pass=""
        if [[ -z "$target_uuid" ]]; then
          target_uuid=$(uuidgen)
          if nmcli connection add type wifi con-name "$ssid" ssid "$ssid" connection.uuid "$target_uuid" wifi-sec.key-mgmt wpa-eap 802-1x.eap peap 802-1x.phase2-auth mschapv2 802-1x.identity "$identity" 802-1x.password-flags 0 >/dev/null 2>&1; then
            created_new=true
          else
            target_uuid=""
          fi
        else
          # --show-secrets: without it nmcli -g returns empty for saved secrets,
          # and a rollback would then wipe the working credentials.
          old_identity=$(nmcli --show-secrets -g 802-1x.identity connection show uuid "$target_uuid" 2>/dev/null | head -n1 || true)
          old_pass=$(nmcli --show-secrets -g 802-1x.password connection show uuid "$target_uuid" 2>/dev/null | head -n1 || true)
        fi

        if [[ -n "$target_uuid" ]]; then
          nmcli connection modify uuid "$target_uuid" \
            wifi-sec.key-mgmt wpa-eap \
            802-1x.eap peap \
            802-1x.phase2-auth mschapv2 \
            802-1x.identity "$identity" \
            802-1x.password "$pass" \
            802-1x.password-flags 0 >/dev/null 2>&1
          out=$(nmcli connection up uuid "$target_uuid" 2>&1)
          res=$?
          if [[ $res -ne 0 && "$created_new" == "true" ]]; then
            nmcli connection delete uuid "$target_uuid" >/dev/null 2>&1 || true
          elif [[ $res -ne 0 && ( -n "$old_identity" || -n "$old_pass" ) ]]; then
            nmcli connection modify uuid "$target_uuid" 802-1x.identity "$old_identity" 802-1x.password "$old_pass" >/dev/null 2>&1 || true
          fi
        else
          out="Failed to configure connection profile for $ssid"
          res=1
        fi
      elif [[ -n "$pass" ]]; then
        target_uuid=$(find_uuid_by_ssid "$ssid" || true)
        created_new=false
        old_psk=""
        if [[ -z "$target_uuid" ]]; then
          target_uuid=$(uuidgen)
          if nmcli connection add type wifi con-name "$ssid" ssid "$ssid" connection.uuid "$target_uuid" wifi-sec.key-mgmt wpa-psk >/dev/null 2>&1; then
            created_new=true
          else
            target_uuid=""
          fi
        else
          old_psk=$(nmcli --show-secrets -g wifi-sec.psk connection show uuid "$target_uuid" 2>/dev/null | head -n1 || true)
        fi

        if [[ -n "$target_uuid" ]]; then
          nmcli connection modify uuid "$target_uuid" wifi-sec.psk "$pass" >/dev/null 2>&1
          out=$(nmcli connection up uuid "$target_uuid" 2>&1)
          res=$?
          if [[ $res -ne 0 && "$created_new" == "true" ]]; then
            nmcli connection delete uuid "$target_uuid" >/dev/null 2>&1 || true
          elif [[ $res -ne 0 && -n "$old_psk" ]]; then
            nmcli connection modify uuid "$target_uuid" wifi-sec.psk "$old_psk" >/dev/null 2>&1 || true
          fi
        else
          out="Failed to configure connection profile for $ssid"
          res=1
        fi
      else
        out=$(nmcli dev wifi connect "$ssid" 2>&1)
        res=$?
      fi
      set -e
      if [[ $res -eq 0 ]]; then
        jq -n --arg ssid "$ssid" '{success: true, message: $ssid}'
        exit 0
      else
        clean_err=$(echo "$out" | sed 's/^Error: *//' | tr '\n' ' ' | sed 's/ *$//')
        jq -n --arg err "$clean_err" '{success: false, error: $err}'
        exit 1
      fi
    else
      jq -n '{success: false, error: "No SSID specified"}'
      exit 1
    fi
    ;;

  wifi-disconnect)
    active_dev=$(nmcli -t -f DEVICE,TYPE,STATE dev 2>/dev/null | awk -F: '$2=="wifi" && $3=="connected"{print $1; exit}' || echo "")
    if [[ -n "$active_dev" ]]; then
      nmcli dev disconnect "$active_dev" >/dev/null 2>&1 || true
    fi
    ;;

  *)
    echo "Unknown command: $cmd" >&2
    exit 1
    ;;
esac
