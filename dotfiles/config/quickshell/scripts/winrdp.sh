#!/usr/bin/env bash
# Toggle the win11 VM's RDP window: close if open, otherwise make sure the
# VM is running and connect. WIN_USER overrides the default account name.
set -euo pipefail

if pgrep -x sdl-freerdp >/dev/null 2>&1; then
  pkill -x sdl-freerdp
  exit 0
fi

URI=qemu:///system
STATE=$(virsh -c "$URI" domstate win11 2>/dev/null || echo "")
case "$STATE" in
  running) ;;
  pmsuspended) virsh -c "$URI" dompmwakeup win11 >/dev/null 2>&1 || true ;;
  *) virsh -c "$URI" start win11 >/dev/null 2>&1 || true ;;
esac

IP=""
for _ in $(seq 1 60); do
  IP=$(virsh -c "$URI" domifaddr win11 --source lease 2>/dev/null | awk '$4 ~ /^192\.168\./ {sub(/\/.*/, "", $4); print $4; exit}')
  if [ -n "$IP" ] && timeout 2 bash -c "cat < /dev/null > /dev/tcp/$IP/3389" 2>/dev/null; then
    break
  fi
  IP=""
  sleep 2
done

if [ -z "$IP" ]; then
  echo "winrdp: win11 not reachable over RDP yet (still booting?)" >&2
  exit 1
fi

exec sdl-freerdp /v:"$IP" "/u:${WIN_USER:-Lappland}" /cert:ignore /sound /mic +clipboard /size:1600x1000
