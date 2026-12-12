#!/usr/bin/env bash
set -euo pipefail

WALL_DIR="${1:-}"
THUMB_DIR="${2:-}"

if [[ -z "$WALL_DIR" || -z "$THUMB_DIR" ]]; then
    echo "Usage: $0 <wall_dir> <thumb_dir>" >&2
    exit 1
fi

if [[ ! -d "$WALL_DIR" ]]; then
    echo "Wall dir does not exist: $WALL_DIR" >&2
    exit 1
fi

if ! command -v ffmpeg >/dev/null 2>&1; then
    if command -v notify-send >/dev/null 2>&1; then
        notify-send -u critical "Wallpaper Widget" "ffmpeg is missing! Please install it to generate thumbnails."
    fi
    exit 0
fi

mkdir -p "$THUMB_DIR" || exit 1

find_walls() {
    find "$WALL_DIR" -maxdepth 1 -type f \
        \( -iname "*.png" -o -iname "*.jpg" -o -iname "*.jpeg" -o -iname "*.webp" \
        -o -iname "*.gif" \) -print0
}

# Lock to prevent concurrent runs
exec 200>"$THUMB_DIR/.thumb_lock"
flock -n 200 || exit 0

# Clean up stale tmp files from crashed encodes
find "$THUMB_DIR" -maxdepth 1 -name "*.tmp.jpg" -delete

# Build a set of valid thumb names from current wall files,
# then delete any .jpg in thumb dir that has no matching wallpaper.
declare -A valid_thumbs

while IFS= read -r -d '' wallfile; do
    filename="${wallfile##*/}"
    base="${filename%.*}"
    valid_thumbs["${base}.jpg"]=1
done < <(find_walls)

while IFS= read -r -d '' thumb; do
    thumbname="${thumb##*/}"
    if [[ -z "${valid_thumbs[$thumbname]+_}" ]]; then
        rm -f "$thumb"
    fi
done < <(find "$THUMB_DIR" -maxdepth 1 -name "*.jpg" -print0)

export THUMB_DIR
# Single quotes are intentional: $THUMB_DIR comes from the exported
# environment and $1 is the xargs argument, both read by the inner bash.
# shellcheck disable=SC2016
find_walls | \
    xargs -0 -n 1 -P 4 bash -c '
        set -euo pipefail
        img="$1"
        filename="${img##*/}"
        base="${filename%.*}"
        thumb="$THUMB_DIR/${base}.jpg"
        tmp_thumb="$THUMB_DIR/${base}.tmp.jpg"

        if [ ! -f "$thumb" ]; then
            nice -n 19 ionice -c 3 ffmpeg -y -v quiet -threads 1 -i "$img" \
                -vf "scale=640:-2:flags=lanczos" -frames:v 1 -q:v 3 "$tmp_thumb" \
            && mv "$tmp_thumb" "$thumb" \
            || rm -f "$tmp_thumb"
        fi
    ' _
