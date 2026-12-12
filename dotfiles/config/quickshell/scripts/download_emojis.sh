#!/usr/bin/env bash
set -uo pipefail

TARGET_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/quickshell"
TARGET_FILE="$TARGET_DIR/emojis.json"
TMP_FILE="$TARGET_DIR/emojis_tmp.json"
URL="https://raw.githubusercontent.com/muan/emojilib/main/dist/emoji-en-US.json"

mkdir -p "$TARGET_DIR"

curl_cmd=(curl -sL -f -R --connect-timeout 3 --max-time 15 --max-filesize 5000000)

valid_download() {
    [ -s "$TMP_FILE" ] && jq -e 'type == "object"' "$TMP_FILE" >/dev/null 2>&1
}

echo "Checking for emoji database updates..."

if [ -f "$TARGET_FILE" ]; then
    # Download to a temporary file to prevent QML from reading a half-written file
    if "${curl_cmd[@]}" -z "$TARGET_FILE" -o "$TMP_FILE" "$URL" && valid_download; then
        mv "$TMP_FILE" "$TARGET_FILE"
        echo "Emojis successfully updated to the latest version!"
    else
        rm -f "$TMP_FILE"
        echo "Emojis are up to date or network is offline. Using local cache."
    fi
else
    if "${curl_cmd[@]}" -o "$TMP_FILE" "$URL" && valid_download; then
        mv "$TMP_FILE" "$TARGET_FILE"
        echo "Done! Database downloaded to $TARGET_FILE."
    else
        rm -f "$TMP_FILE"
        echo "Error: Download failed and no local cache exists."
    fi
fi
