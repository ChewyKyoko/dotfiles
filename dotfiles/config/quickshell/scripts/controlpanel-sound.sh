#!/usr/bin/env bash
set -euo pipefail

cmd="${1:-}"

case "$cmd" in
  audio-get)
    vol_num="0.5"
    vol_raw=$(wpctl get-volume @DEFAULT_AUDIO_SINK@ 2>/dev/null || echo "Volume: 0.5")
    if [[ -n "$vol_raw" ]]; then
      vol_num=$(echo "$vol_raw" | awk '{print $2}' || echo "0.5")
    fi
    is_muted=false
    [[ "$vol_raw" =~ \[MUTED\] ]] && is_muted=true

    vol_percent=50
    if [[ -n "$vol_num" ]]; then
      vol_percent=$(awk -v v="$vol_num" 'BEGIN { printf "%d", (v * 100) + 0.5 }' 2>/dev/null || echo "50")
    fi
    if ! [[ "$vol_percent" =~ ^[0-9]+$ ]]; then vol_percent=50; fi
    if (( vol_percent > 100 )); then vol_percent=100; fi
    if (( vol_percent < 0 )); then vol_percent=0; fi

    sinks_json=""
    if command -v wpctl >/dev/null 2>&1; then
      sinks_json=$(wpctl status 2>/dev/null | awk '
        /Audio/,/Sources/ {
          if ($0 ~ /Sinks:/) { in_sinks=1; next }
          if ($0 ~ /Sources:/) { in_sinks=0 }
          if (in_sinks && match($0, /([0-9]+)\.[[:space:]]+(.*)[[:space:]]+\[vol:/, m)) {
            is_default = ($0 ~ /\*/) ? "true" : "false"
            gsub(/[[:space:]]+$/, "", m[2])
            gsub(/[\t\r\n]/, " ", m[2])
            printf "%s\t%s\t%s\n", m[1], m[2], is_default
          }
        }
      ' | jq -R 'split("\t") | {id: .[0], name: .[1], isDefault: (.[2] == "true")}' | jq -s . 2>/dev/null || echo "[]")
    fi
    [[ -z "$sinks_json" ]] && sinks_json="[]"

    input_vol_num="1.0"
    input_vol_raw=$(wpctl get-volume @DEFAULT_AUDIO_SOURCE@ 2>/dev/null || echo "Volume: 1.0")
    if [[ -n "$input_vol_raw" ]]; then
      input_vol_num=$(echo "$input_vol_raw" | awk '{print $2}' || echo "1.0")
    fi
    input_is_muted=false
    [[ "$input_vol_raw" =~ \[MUTED\] ]] && input_is_muted=true

    input_vol_percent=100
    if [[ -n "$input_vol_num" ]]; then
      input_vol_percent=$(awk -v v="$input_vol_num" 'BEGIN { printf "%d", (v * 100) + 0.5 }' 2>/dev/null || echo "100")
    fi
    if ! [[ "$input_vol_percent" =~ ^[0-9]+$ ]]; then input_vol_percent=100; fi
    if (( input_vol_percent > 100 )); then input_vol_percent=100; fi
    if (( input_vol_percent < 0 )); then input_vol_percent=0; fi

    sources_json=""
    if command -v wpctl >/dev/null 2>&1; then
      sources_json=$(wpctl status 2>/dev/null | awk '
        /Sources:/,/Filters:/ {
          if ($0 ~ /Sources:/) { in_sources=1; next }
          if ($0 ~ /Filters:/ || $0 ~ /Streams:/) { in_sources=0 }
          if (in_sources && match($0, /([0-9]+)\.[[:space:]]+(.*)[[:space:]]+\[vol:/, m)) {
            is_default = ($0 ~ /\*/) ? "true" : "false"
            gsub(/[[:space:]]+$/, "", m[2])
            gsub(/[\t\r\n]/, " ", m[2])
            printf "%s\t%s\t%s\n", m[1], m[2], is_default
          }
        }
      ' | jq -R 'split("\t") | {id: .[0], name: .[1], isDefault: (.[2] == "true")}' | jq -s . 2>/dev/null || echo "[]")
    fi
    [[ -z "$sources_json" ]] && sources_json="[]"

    apps_json="[]"
    if command -v pw-dump >/dev/null 2>&1 && command -v wpctl >/dev/null 2>&1; then
      apps_json=$(pw-dump 2>/dev/null | jq -r '
        .[] | select(.type == "PipeWire:Interface:Node")
        | select(.info.props["media.class"] == "Stream/Output/Audio")
        | [.id, (.info.props["application.name"] // .info.props["node.name"] // "Application"), (.info.props["application.icon-name"] // "audio-speakers")]
        | @tsv
      ' | while IFS=$'\t' read -r id name icon; do
        raw=$(wpctl get-volume "$id" 2>/dev/null || true)
        vol=$(awk '{print $2}' <<<"$raw")
        if [[ -z "$vol" ]]; then vol=1.0; fi
        pct=$(awk -v v="$vol" 'BEGIN { printf "%d", (v * 100) + 0.5 }')
        muted=false
        if [[ "$raw" == *"[MUTED]"* ]]; then muted=true; fi
        printf '%s\t%s\t%s\t%s\t%s\n' "$id" "$name" "$icon" "$muted" "$pct"
      done | jq -R 'split("\t") | {id: (.[0] | tonumber), name: .[1], icon: .[2], muted: (.[3] == "true"), volume: (.[4] | tonumber)}' | jq -s . 2>/dev/null || echo "[]")
    fi
    [[ -z "$apps_json" ]] && apps_json="[]"

    jq -n \
      --argjson volume "$vol_percent" \
      --argjson muted "$is_muted" \
      --argjson sinks "$sinks_json" \
      --argjson inputVolume "$input_vol_percent" \
      --argjson inputMuted "$input_is_muted" \
      --argjson sources "$sources_json" \
      --argjson apps "$apps_json" \
      '{
        volume: $volume,
        muted: $muted,
        sinks: ($sinks // []),
        inputVolume: $inputVolume,
        inputMuted: $inputMuted,
        sources: ($sources // []),
        apps: ($apps // [])
      }'
    ;;

  audio-set-volume)
    val="${2:-}"
    if [[ -n "$val" ]]; then
      num=$(printf '%.0f' "$val")
      if (( num < 0 )); then num=0; fi
      if (( num > 100 )); then num=100; fi
      # wpctl requires float 0.0 - 1.0 (e.g. 0.50 for 50%)
      float_val=$(awk -v n="$num" 'BEGIN { printf "%.2f", n / 100 }')
      wpctl set-volume @DEFAULT_AUDIO_SINK@ "$float_val" >/dev/null 2>&1 || true
    fi
    ;;

  audio-set-mute)
    action="${2:-toggle}"
    wpctl set-mute @DEFAULT_AUDIO_SINK@ "$action" >/dev/null 2>&1 || true
    ;;

  audio-set-sink)
    sink_id="${2:-}"
    if [[ -n "$sink_id" ]]; then
      wpctl set-default "$sink_id" >/dev/null 2>&1 || true
    fi
    ;;

  audio-test-speaker)
    channel="${2:-stereo}"
    sound_dir="/run/current-system/sw/share/sounds/freedesktop/stereo"
    sound_file="$sound_dir/audio-volume-change.oga"
    if [[ "$channel" == "left" ]]; then
      sound_file="$sound_dir/audio-channel-front-left.oga"
    elif [[ "$channel" == "right" ]]; then
      sound_file="$sound_dir/audio-channel-front-right.oga"
    fi
    [[ ! -f "$sound_file" ]] && sound_file="$sound_dir/bell.oga"
    if [[ ! -f "$sound_file" ]]; then
      echo '{"success":false,"error":"sound theme file not found"}'
      exit 1
    fi

    if command -v pw-play >/dev/null 2>&1; then
      if ! pw-play "$sound_file" >/dev/null 2>&1; then
        echo '{"success":false,"error":"playback failed"}'
        exit 1
      fi
    elif command -v paplay >/dev/null 2>&1; then
      if ! paplay "$sound_file" >/dev/null 2>&1; then
        echo '{"success":false,"error":"playback failed"}'
        exit 1
      fi
    elif command -v canberra-gtk-play >/dev/null 2>&1; then
      if ! canberra-gtk-play -f "$sound_file" >/dev/null 2>&1; then
        echo '{"success":false,"error":"playback failed"}'
        exit 1
      fi
    else
      echo '{"success":false,"error":"no audio player found"}'
      exit 1
    fi
    echo "{\"success\":true,\"channel\":\"$channel\"}"
    ;;

  audio-set-input-volume)
    val="${2:-}"
    if [[ -n "$val" ]]; then
      num=$(printf '%.0f' "$val")
      if (( num < 0 )); then num=0; fi
      if (( num > 100 )); then num=100; fi
      float_val=$(awk -v n="$num" 'BEGIN { printf "%.2f", n / 100 }')
      wpctl set-volume @DEFAULT_AUDIO_SOURCE@ "$float_val" >/dev/null 2>&1 || true
    fi
    ;;

  audio-set-input-mute)
    action="${2:-toggle}"
    wpctl set-mute @DEFAULT_AUDIO_SOURCE@ "$action" >/dev/null 2>&1 || true
    ;;

  audio-set-source)
    source_id="${2:-}"
    if [[ -n "$source_id" ]]; then
      wpctl set-default "$source_id" >/dev/null 2>&1 || true
    fi
    ;;

  audio-set-app-volume)
    stream_id="${2:-}"
    val="${3:-}"
    if [[ -n "$stream_id" && -n "$val" ]]; then
      num=$(printf '%.0f' "$val")
      if (( num < 0 )); then num=0; fi
      if (( num > 100 )); then num=100; fi
      float_val=$(awk -v n="$num" 'BEGIN { printf "%.2f", n / 100 }')
      wpctl set-volume "$stream_id" "$float_val" >/dev/null 2>&1 || true
    fi
    ;;

  audio-set-app-mute)
    stream_id="${2:-}"
    action="${3:-toggle}"
    if [[ -n "$stream_id" ]]; then
      wpctl set-mute "$stream_id" "$action" >/dev/null 2>&1 || true
    fi
    ;;

  *)
    echo "Unknown command: $cmd" >&2
    exit 1
    ;;
esac
