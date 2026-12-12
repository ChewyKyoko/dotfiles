#!/usr/bin/env bash
set -euo pipefail

cmd="${1:-get-state}"

case "$cmd" in
  get-state)
    ppd_available=false
    if command -v powerprofilesctl >/dev/null 2>&1; then
      ppd_available=true
    fi
    profile=$(powerprofilesctl get 2>/dev/null || echo "balanced")

    bat_cap=100
    bat_status="Unknown"
    bat_present=false
    ac_online=false
    ac_found=false
    bat_sum=0
    bat_count=0

    for psu in /sys/class/power_supply/*; do
      [[ -f "$psu/type" ]] || continue
      ptype=$(cat "$psu/type" 2>/dev/null || echo "")
      case "$ptype" in
        Battery)
          bat_present=true
          cap=$(cat "$psu/capacity" 2>/dev/null || echo 100)
          [[ "$cap" =~ ^[0-9]+$ ]] || cap=100
          bat_sum=$((bat_sum + cap))
          bat_count=$((bat_count + 1))
          st=$(cat "$psu/status" 2>/dev/null || echo "")
          if [[ -n "$st" && "$st" != "Unknown" ]]; then bat_status="$st"; fi
          ;;
        Mains|USB|USB_C|USB_PD|Wireless)
          ac_found=true
          if [[ $(cat "$psu/online" 2>/dev/null || echo 0) == "1" ]]; then ac_online=true; fi
          ;;
      esac
    done
    if [[ "$bat_count" -gt 0 ]]; then
      bat_cap=$((bat_sum / bat_count))
    fi
    if [[ "$ac_found" == "false" ]]; then ac_online=true; fi

    stay_awake=false
    if systemctl --user is-active --quiet controlpanel-stay-awake 2>/dev/null; then
      stay_awake=true
    fi

    jq -n \
      --arg profile "$profile" \
      --argjson profilesAvailable "$ppd_available" \
      --argjson stay_awake "$stay_awake" \
      --argjson bat_present "$bat_present" \
      --argjson bat_cap "$bat_cap" \
      --arg bat_status "$bat_status" \
      --argjson ac_online "$ac_online" \
      '{
        profile: $profile,
        profilesAvailable: $profilesAvailable,
        stayAwake: $stay_awake,
        battery: {
          present: $bat_present,
          capacity: $bat_cap,
          status: $bat_status,
          acOnline: $ac_online
        }
      }'
    ;;

  set-profile)
    profile="${2:-}"
    if [[ "$profile" =~ ^(power-saver|balanced|performance)$ ]]; then
      powerprofilesctl set "$profile" >/dev/null 2>&1 || true
    fi
    ;;

  stay-awake-toggle)
    if systemctl --user is-active --quiet controlpanel-stay-awake 2>/dev/null; then
      systemctl --user stop controlpanel-stay-awake >/dev/null 2>&1 || true
    else
      systemd-run --user --unit=controlpanel-stay-awake --description="Control Panel Stay Awake" systemd-inhibit --what=idle:sleep --who="Control Panel" --why="Stay Awake enabled" sleep infinity >/dev/null 2>&1 || true
    fi
    ;;

  *)
    echo "Unknown command: $cmd" >&2
    exit 1
    ;;
esac
