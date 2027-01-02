#!/usr/bin/env bash
# Toggle the Windows 11 VM (win11) with RDP:
# - First press: start VM (if needed), wait for RDP, open sdl-freerdp.
# - Closing the RDP window OR pressing the hotkey again: close RDP and
#   gracefully shut down the VM so RAM and CPU are freed.
# WIN_USER overrides the default Windows account name.
set -euo pipefail

URI="qemu:///system"
VM="win11"
LOG="${XDG_STATE_HOME:-$HOME/.local/state}/winrdp.log"
PIDFILE="${XDG_RUNTIME_DIR:-${XDG_STATE_HOME:-$HOME/.local/state}}/winrdp.pid"
NETMARKER="${PIDFILE}.net"
NET_STARTED=0
NETWORK_FREED=0
mkdir -p "$(dirname "$LOG")"
if [ -f "$LOG" ] && [ "$(stat -c%s "$LOG" 2>/dev/null || echo 0)" -gt 1048576 ]; then
  : > "$LOG"
fi

notify() {
  if command -v notify-send >/dev/null 2>&1; then
    notify-send -a "Windows 11 VM" -u "${3:-low}" "$1" "$2" >/dev/null 2>&1 || true
  fi
}

log() {
  printf '[%s] %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$*" >> "$LOG"
}

get_state() {
  virsh -c "$URI" domstate "$VM" 2>/dev/null || echo "unknown"
}

pid_is_winrdp() {
  local pid="$1"
  [ -n "$pid" ] || return 1
  [ -r "/proc/$pid/cmdline" ] || return 1
  local -a argv=()
  mapfile -d '' argv < "/proc/$pid/cmdline"
  local argv0="${argv[0]:-}"
  case "${argv0##*/}" in
    winrdp|winrdp.sh) return 0 ;;
  esac
  case "${argv[1]:-}" in
    */winrdp|*/winrdp.sh|winrdp|winrdp.sh) return 0 ;;
  esac
  return 1
}

stop_network_if_started() {
  if [ "$NET_STARTED" = "1" ] || [ -f "$NETMARKER" ]; then
    if virsh -c "$URI" net-destroy default >/dev/null 2>&1; then
      NETWORK_FREED=1
      rm -f "$NETMARKER"
    elif ! virsh -c "$URI" net-info default 2>/dev/null | grep -q 'Active:.*yes'; then
      NETWORK_FREED=1
      rm -f "$NETMARKER"
    fi
    NET_STARTED=0
  fi
}

find_ip() {
  local ip
  ip=$(virsh -c "$URI" domifaddr "$VM" --source lease 2>/dev/null \
    | awk '$4 ~ /^192\.168\./ {sub(/\/.*/, "", $4); print $4; exit}') || true
  if [ -z "$ip" ]; then
    ip=$(virsh -c "$URI" domifaddr "$VM" --source arp 2>/dev/null \
      | awk '$4 ~ /^192\.168\./ {sub(/\/.*/, "", $4); print $4; exit}') || true
  fi
  printf '%s' "$ip"
}

shutdown_vm() {
  local state
  state=$(get_state)
  case "$state" in
    "shut off")
      stop_network_if_started
      return 0
      ;;
  esac

  log "Shutting down $VM (state=$state)"
  notify "Windows 11" "Shutting down VM to free system memory…" "low"
  virsh -c "$URI" shutdown "$VM" >> "$LOG" 2>&1 || true

  for i in $(seq 1 120); do
    state=$(get_state)
    if [ "$state" = "shut off" ]; then
      log "$VM shut down cleanly"
      stop_network_if_started
      if [ "$NETWORK_FREED" = "1" ]; then
        notify "Windows 11" "VM stopped. RAM, CPU, and network freed" "low"
      else
        notify "Windows 11" "VM stopped. RAM and CPU freed" "low"
      fi
      return 0
    fi
    if [ "$i" = "60" ]; then
      log "$VM still running after 60s; sending shutdown again"
      virsh -c "$URI" shutdown "$VM" >> "$LOG" 2>&1 || true
    fi
    sleep 1
  done

  log "$VM still running after 120s (state=$state)"
  notify "Windows 11" "VM is still shutting down. Wait for it to stop before reopening" "normal"
  return 0
}

# If an RDP session is already open, close it. The owning winrdp instance will
# shut down the VM automatically once sdl-freerdp exits.
if pgrep -x sdl-freerdp >/dev/null 2>&1; then
  log "Toggle pressed while sdl-freerdp running; closing RDP window"
  pkill -TERM -x sdl-freerdp || true
  owner_pid=$(cat "$PIDFILE" 2>/dev/null || true)
  if ! pid_is_winrdp "$owner_pid" || ! kill -0 "$owner_pid" 2>/dev/null; then
    shutdown_vm
  fi
  exit 0
fi

# Prevent duplicate concurrent startup loops on double-press.
if [ -f "$PIDFILE" ]; then
  OLD_PID=$(cat "$PIDFILE" 2>/dev/null || echo "")
  if pid_is_winrdp "$OLD_PID" && kill -0 "$OLD_PID" 2>/dev/null && [ "$OLD_PID" != "$$" ]; then
    log "Startup already in progress (pid=$OLD_PID); cancelling"
    kill -TERM "$OLD_PID" 2>/dev/null || true
    for _ in $(seq 1 20); do
      kill -0 "$OLD_PID" 2>/dev/null || break
      sleep 0.1
    done
    shutdown_vm
    exit 0
  fi
fi

echo "$$" > "$PIDFILE"
cleanup() {
  if [ "$(cat "$PIDFILE" 2>/dev/null || true)" = "$$" ]; then
    rm -f "$PIDFILE"
  fi
}
trap cleanup EXIT

STATE=$(get_state)
log "Launch requested (state=$STATE)"

case "$STATE" in
  running)
    notify "Windows 11" "VM is running, connecting…" "low"
    ;;
  pmsuspended)
    notify "Windows 11" "Waking up VM…" "low"
    virsh -c "$URI" dompmwakeup "$VM" >> "$LOG" 2>&1 || true
    ;;
  paused)
    notify "Windows 11" "Resuming VM…" "low"
    virsh -c "$URI" resume "$VM" >> "$LOG" 2>&1 || true
    ;;
  "shut off")
    notify "Windows 11" "Starting VM (first boot takes ~20-60s)…" "low"
    if virsh -c "$URI" net-start default >> "$LOG" 2>&1; then
      NET_STARTED=1
      echo "$$" > "$NETMARKER"
    fi
    if ! START_ERR=$(virsh -c "$URI" start "$VM" 2>&1); then
      log "Failed to start $VM: $START_ERR"
      notify "Windows 11" "Failed to start VM: $START_ERR" "critical"
      stop_network_if_started
      exit 1
    fi
    ;;
  *)
    log "Unknown VM state: $STATE"
    notify "Windows 11" "VM unavailable (state: $STATE)" "critical"
    exit 1
    ;;
esac

IP=""
for _ in $(seq 1 60); do
  IP=$(find_ip)
  if [ -n "$IP" ] && timeout 2 bash -c "cat < /dev/null > /dev/tcp/$IP/3389" 2>/dev/null; then
    break
  fi
  IP=""
  sleep 2
done

if [ -z "$IP" ]; then
  log "Timed out waiting for RDP on $VM"
  notify "Windows 11" "Timed out waiting for RDP (see $LOG)" "critical"
  shutdown_vm
  exit 1
fi

log "Connecting sdl-freerdp to $IP"
notify "Windows 11" "Connecting ($IP)…" "low"

# Do not exec: wait for the window to close so we can shut down the VM and
# release the 6 GiB RAM + 4 vCPUs back to the host.
sdl-freerdp \
  /v:"$IP" \
  "/u:${WIN_USER:-Lappland}" \
  /cert:ignore \
  /sound \
  /mic \
  +clipboard \
  /dynamic-resolution \
  /size:1600x1000 >> "$LOG" 2>&1 || true

log "sdl-freerdp exited"
shutdown_vm
