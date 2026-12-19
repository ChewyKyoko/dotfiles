{ writeShellScriptBin }:

writeShellScriptBin "game-performance" ''
  set -u
  lock="''${XDG_RUNTIME_DIR:-/tmp}/game-performance.lock"
  exec 9>"$lock"
  if ! flock -n 9; then
    exec "$@"
  fi
  prev=$(powerprofilesctl get 2>/dev/null || echo balanced)
  [ -n "$prev" ] || prev=balanced
  restore() { powerprofilesctl set "$prev" >/dev/null 2>&1 || true; }
  trap restore EXIT INT TERM HUP
  powerprofilesctl set performance >/dev/null 2>&1 || true
  systemd-inhibit --what=idle:sleep --who=game-performance \
    --why="performance profile active" -- "$@"
''
