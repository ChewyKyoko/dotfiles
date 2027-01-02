#!/usr/bin/env bash
set -euo pipefail

cmd="${1:-get-details}"

case "$cmd" in
  wifi-connect)
    ssid="${2:-}"
    if [[ -z "$ssid" || "$ssid" == -* ]]; then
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
    if [[ ! -t 0 ]]; then
      IFS= read -r identity || true
      IFS= read -r pass || true
    fi

    if [[ -n "$ssid" ]]; then
      set +e
      if [[ -n "$identity" && -n "$pass" ]]; then
        target_uuid=$(find_uuid_by_ssid "$ssid" || true)
        created_new=false
        old_identity=""
        old_pass=""
        old_keymgmt=""
        old_eap=""
        old_phase2=""
        old_pwflags=""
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
          # NOTE: show uses 802-11-wireless-security.* (wifi-sec.* is modify-only
          # and errors in -g queries); per-field calls avoid trailing-empty shifts.
          old_keymgmt=$(nmcli -g 802-11-wireless-security.key-mgmt connection show uuid "$target_uuid" 2>/dev/null | head -n1 || true)
          old_eap=$(nmcli -g 802-1x.eap connection show uuid "$target_uuid" 2>/dev/null | head -n1 || true)
          old_phase2=$(nmcli -g 802-1x.phase2-auth connection show uuid "$target_uuid" 2>/dev/null | head -n1 || true)
          old_pwflags=$(nmcli -g 802-1x.password-flags connection show uuid "$target_uuid" 2>/dev/null | head -n1 || true)
          old_identity=$(nmcli --show-secrets -g 802-1x.identity connection show uuid "$target_uuid" 2>/dev/null | head -n1 || true)
          old_pass=$(nmcli --show-secrets -g 802-1x.password connection show uuid "$target_uuid" 2>/dev/null | head -n1 || true)
        fi

        if [[ -n "$target_uuid" ]]; then
          nmcli connection modify uuid "$target_uuid" \
            wifi-sec.key-mgmt wpa-eap \
            802-1x.eap peap \
            802-1x.phase2-auth mschapv2 \
            802-1x.identity "$identity" \
            802-1x.password-flags 0 >/dev/null 2>&1
          printf 'set 802-1x.password %s\nsave\nquit\n' "$pass" | nmcli connection edit uuid "$target_uuid" >/dev/null 2>&1
          res=$?
          if [[ $res -eq 0 ]]; then
            out=$(nmcli connection up uuid "$target_uuid" 2>&1)
            res=$?
          else
            out="Failed to set enterprise password"
          fi
          if [[ $res -ne 0 && "$created_new" == "true" ]]; then
            nmcli connection delete uuid "$target_uuid" >/dev/null 2>&1 || true
          elif [[ $res -ne 0 ]]; then
            restore_args=()
            restore_args+=(wifi-sec.key-mgmt "$old_keymgmt" 802-1x.eap "$old_eap" 802-1x.phase2-auth "$old_phase2")
            [ -n "$old_pwflags" ] && restore_args+=(802-1x.password-flags "$old_pwflags")
            restore_args+=(802-1x.identity "$old_identity")
            nmcli connection modify uuid "$target_uuid" "${restore_args[@]}" >/dev/null 2>&1 || true
            if [ -n "$old_pass" ]; then
              printf 'set 802-1x.password %s\nsave\nquit\n' "$old_pass" | nmcli connection edit uuid "$target_uuid" >/dev/null 2>&1 || true
            fi
          fi
        else
          out="Failed to configure connection profile for $ssid"
          res=1
        fi
      else
        out="Enterprise credentials required"
        res=1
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
    fi
    ;;

  get-details)
    active_dev=$(nmcli -t -f DEVICE,TYPE,STATE dev 2>/dev/null | awk -F: '$2=="wifi" && $3=="connected"{print $1; exit}' || echo "")

    wifi_meta_tsv=$(nmcli -m multiline -f in-use,bssid,ssid,chan,freq,rate,signal,security dev wifi list --rescan no 2>/dev/null | awk '
      function ltrim(s) { sub(/^[ \t]+/, "", s); return s }
      function emit() {
        gsub(/[\t\r\n]/, " ", ssid)
        if (seen && ssid != "" && ssid != "--")
          printf "%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n", inuse, bssid, ssid, chan, freq, rate, signal, security
        seen = 0
        inuse = ""; bssid = ""; ssid = ""; chan = ""; freq = ""; rate = ""; signal = ""; security = ""
      }
      /^IN-USE:/ { if (seen) emit(); inuse = ltrim(substr($0, 8)); seen = 1 }
      /^BSSID:/ { bssid = ltrim(substr($0, 7)) }
      /^SSID:/ { ssid = ltrim(substr($0, 6)) }
      /^CHAN:/ { chan = ltrim(substr($0, 6)) }
      /^FREQ:/ { freq = ltrim(substr($0, 6)) }
      /^RATE:/ { rate = ltrim(substr($0, 6)) }
      /^SIGNAL:/ { signal = ltrim(substr($0, 8)) }
      /^SECURITY:/ { security = ltrim(substr($0, 10)) }
      END { emit() }
    ' || true)

    visible_meta_json=$(printf '%s\n' "$wifi_meta_tsv" | awk -F'\t' '
      NF >= 8 {
        ssid = $3
        sig = $7 + 0
        if ($1 ~ /\*/) {
          if (!(ssid in activeSeen)) {
            activeSeen[ssid] = 1
            best[ssid] = sig
            row[ssid] = $0
          }
        } else if (!(ssid in activeSeen) && (!(ssid in best) || sig > best[ssid])) {
          best[ssid] = sig
          row[ssid] = $0
        }
      }
      END {
        for (k in row) print row[k]
      }
    ' | jq -R '
      split("\t") | {
        key: .[2],
        value: {
          bssid: .[1],
          channel: .[3],
          frequency: .[4],
          rate: .[5],
          signal: ((.[6] | tonumber?) // 0),
          security: .[7]
        }
      }
    ' | jq -s 'from_entries' 2>/dev/null || echo "{}")

    saved_json=$(nmcli -t -f UUID,TYPE,AUTOCONNECT connection show 2>/dev/null | awk -F: '$2 == "802-11-wireless" {print $1 "\t" $3}' | while IFS=$'\t' read -r uuid autoconn; do
      [[ -z "$uuid" ]] && continue
      mapfile -t fields < <(nmcli -g connection.id,802-11-wireless.ssid,802-11-wireless-security.key-mgmt connection show uuid "$uuid" 2>/dev/null || true)
      name="${fields[0]:-}"
      ssid="${fields[1]:-}"
      sec="${fields[2]:-}"
      printf "%s\t%s\t%s\t%s\t%s\n" "$uuid" "$name" "$ssid" "$autoconn" "$sec"
    done | jq -R '
      split("\t") | {
        uuid: .[0],
        name: .[1],
        ssid: .[2],
        autoconnect: (.[3] == "yes"),
        security: (if .[4] == "" then "open" else .[4] end)
      }
    ' | jq -s 'sort_by(.name | ascii_downcase)' 2>/dev/null || echo "[]")

    active_json="null"
    if [[ -n "$active_dev" ]]; then
      dev_show=$(nmcli -t dev show "$active_dev" 2>/dev/null || true)
      hwaddr=$(printf '%s\n' "$dev_show" | awk -F: '$1=="GENERAL.HWADDR"{sub(/^[^:]+:/,""); print; exit}')
      con_name=$(printf '%s\n' "$dev_show" | awk -F: '$1=="GENERAL.CONNECTION"{sub(/^[^:]+:/,""); print; exit}')
      ip4=$(printf '%s\n' "$dev_show" | awk -F: '$1=="IP4.ADDRESS[1]"{sub(/^[^:]+:/,""); sub(/\/.*$/,""); print; exit}')
      gw4=$(printf '%s\n' "$dev_show" | awk -F: '$1=="IP4.GATEWAY"{sub(/^[^:]+:/,""); print; exit}')
      dns_list=$(printf '%s\n' "$dev_show" | awk -F: '$1 ~ /^IP4\.DNS\[/{sub(/^[^:]+:/,""); print}' | paste -sd ',' - | sed 's/,/, /g' || true)
      active_uuid=$(nmcli -t -f UUID,DEVICE,TYPE connection show --active 2>/dev/null | awk -F: -v d="$active_dev" '$2==d && $3=="802-11-wireless"{print $1; exit}' || true)
      active_autoconn="false"
      active_metered="unknown"
      if [[ -n "$active_uuid" ]]; then
        mapfile -t conn_fields < <(nmcli -g connection.autoconnect,connection.metered connection show uuid "$active_uuid" 2>/dev/null || true)
        [[ "${conn_fields[0]:-}" == "yes" ]] && active_autoconn="true"
        active_metered="${conn_fields[1]:-unknown}"
      fi

      ap_line=$(printf '%s\n' "$wifi_meta_tsv" | awk -F'\t' '$1 ~ /\*/{print; exit}')
      bssid=$(printf '%s\n' "$ap_line" | cut -f2)
      ssid=$(printf '%s\n' "$ap_line" | cut -f3)
      chan=$(printf '%s\n' "$ap_line" | cut -f4)
      freq_raw=$(printf '%s\n' "$ap_line" | cut -f5)
      rate=$(printf '%s\n' "$ap_line" | cut -f6)
      sig=$(printf '%s\n' "$ap_line" | cut -f7)
      [[ "$sig" =~ ^[0-9]+$ ]] || sig=0
      sec=$(printf '%s\n' "$ap_line" | cut -f8)
      [[ -z "$ssid" ]] && ssid="$con_name"
      freq_mhz=$(printf '%s' "$freq_raw" | tr -cd '0-9')
      band="--"
      if [[ "$freq_mhz" =~ ^[0-9]+$ ]]; then
        if (( freq_mhz >= 5925 )); then
          band="6 GHz"
        elif (( freq_mhz >= 5000 )); then
          band="5 GHz"
        elif (( freq_mhz >= 2400 )); then
          band="2.4 GHz"
        fi
      fi

      active_json=$(jq -n \
        --arg device "$active_dev" \
        --arg ssid "$ssid" \
        --arg uuid "$active_uuid" \
        --arg mac "$hwaddr" \
        --arg ip "$ip4" \
        --arg gateway "$gw4" \
        --arg dns "$dns_list" \
        --arg bssid "$bssid" \
        --arg channel "$chan" \
        --arg frequency "$freq_raw" \
        --arg band "$band" \
        --arg rate "$rate" \
        --arg security "$sec" \
        --argjson signal "${sig:-0}" \
        --argjson autoconnect "$active_autoconn" \
        --arg metered "$active_metered" \
        '{
          device: $device,
          ssid: $ssid,
          uuid: $uuid,
          mac: $mac,
          ip: $ip,
          gateway: $gateway,
          dns: $dns,
          bssid: $bssid,
          channel: $channel,
          frequency: $frequency,
          band: $band,
          rate: $rate,
          security: $security,
          signal: $signal,
          autoconnect: $autoconnect,
          metered: $metered
        }')
    fi

    jq -n \
      --argjson active "$active_json" \
      --argjson saved "$saved_json" \
      --argjson visibleMeta "$visible_meta_json" \
      '{
        active: $active,
        saved: $saved,
        visibleMeta: $visibleMeta
      }'
    ;;

  wifi-forget)
    uuid="${2:-}"
    if [[ ! "$uuid" =~ ^[0-9a-fA-F-]+$ ]]; then
      jq -n '{success: false, error: "Invalid connection UUID"}'
      exit 1
    fi
    set +e
    out=$(nmcli connection delete uuid "$uuid" 2>&1)
    res=$?
    set -e
    if [[ $res -eq 0 ]]; then
      jq -n '{success: true}'
    else
      clean_err=$(echo "$out" | sed 's/^Error: *//' | tr '\n' ' ' | sed 's/ *$//')
      jq -n --arg err "$clean_err" '{success: false, error: $err}'
      exit 1
    fi
    ;;

  wifi-set-autoconnect)
    uuid="${2:-}"
    val="${3:-}"
    if [[ ! "$uuid" =~ ^[0-9a-fA-F-]+$ ]] || [[ "$val" != "yes" && "$val" != "no" ]]; then
      jq -n '{success: false, error: "Invalid arguments"}'
      exit 1
    fi
    set +e
    out=$(nmcli connection modify uuid "$uuid" connection.autoconnect "$val" 2>&1)
    res=$?
    set -e
    if [[ $res -eq 0 ]]; then
      jq -n --arg val "$val" '{success: true, autoconnect: ($val == "yes")}'
    else
      clean_err=$(echo "$out" | sed 's/^Error: *//' | tr '\n' ' ' | sed 's/ *$//')
      jq -n --arg err "$clean_err" '{success: false, error: $err}'
      exit 1
    fi
    ;;

  *)
    echo "Unknown command: $cmd" >&2
    exit 1
    ;;
esac
