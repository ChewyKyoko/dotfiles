#!/usr/bin/env bash
set -euo pipefail

cmd="${1:-get-state}"

case "$cmd" in
  get-state)
    line=$(brightnessctl -m 2>/dev/null | head -n1 || echo "")
    dev=""
    pct=100
    if [[ -n "$line" ]]; then
      dev=$(echo "$line" | cut -d, -f1)
      pct=$(echo "$line" | cut -d, -f4 | tr -cd '0-9')
      [[ -z "$pct" ]] && pct=100
    fi
    jq -n \
      --argjson percent "$pct" \
      --arg device "$dev" \
      '{
        percent: $percent,
        device: $device,
        present: ($device != "")
      }'
    ;;

  set)
    val="${2:-}"
    if [[ -n "$val" ]]; then
      [[ "$val" != *%* ]] && val="${val}%"
      brightnessctl set "$val" >/dev/null 2>&1 || true
    fi
    ;;

  *)
    echo "Unknown command: $cmd" >&2
    exit 1
    ;;
esac
