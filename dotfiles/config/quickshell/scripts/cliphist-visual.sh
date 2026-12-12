#!/usr/bin/env bash
set -o pipefail

tmp_dir="${XDG_RUNTIME_DIR:-/tmp}/cliphist"
umask 077
mkdir -p "$tmp_dir"
chmod 700 "$tmp_dir" 2>/dev/null || true
find "$tmp_dir" -type f -mtime +1 -delete 2>/dev/null || true
find "$tmp_dir" -type f -exec chmod 600 {} + 2>/dev/null || true

cliphist list | gawk -v tmp="$tmp_dir" '
BEGIN { FS="\t"; OFS="\t" }
{
    # img_path is built from $1 and passed through a shell command below;
    # only cliphist numeric IDs may reach it.
    if ($1 !~ /^[0-9]+$/) next
    if ($2 ~ /^\[\[\s?binary.*(jpg|jpeg|png|bmp|webp)/) {
        match($2, /(jpg|jpeg|png|bmp|webp)/, ext)
        img_path = tmp "/" $1 "." ext[1]

        if (system("test -s \"" img_path "\"") != 0) {
            # Use awks native pipe to safely send the exact line to cliphist
            cmd = "cliphist decode > \"" img_path "\""
            print $0 | cmd
            close(cmd)
        }

        # Output: ID \t DISPLAY_TEXT \t /path/to/image
        print $1, $2, img_path
    } else {
        print $0
    }
}'
