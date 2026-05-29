#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
if [ -d pids ]; then
  for pidfile in pids/*.pid; do
    [ -e "$pidfile" ] || continue
    pid=$(cat "$pidfile")
    if kill -0 "$pid" >/dev/null 2>&1; then
      echo "Stopping $(basename "$pidfile" .pid) pid=$pid"
      kill "$pid" || true
    fi
    rm -f "$pidfile"
  done
fi
ports=(8081 8082 8083 8084 8085 8086 8087 8088 8089 8090 8091 8092)
for port in "${ports[@]}"; do
  pids=$(ss -ltnp 2>/dev/null | awk -v p=":$port" '$4 ~ p && $0 ~ /java/ {print $0}' | sed -n 's/.*pid=\([0-9][0-9]*\).*/\1/p' | sort -u)
  for pid in $pids; do
    echo "Stopping stale java process on port $port pid=$pid"
    kill "$pid" || true
  done
done
