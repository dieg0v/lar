#!/bin/sh
# Starts Laravel Rust sites listed in /usr/local/lar/rust-config/sites.tsv.
# Columns: name path port vite_port process node
set -eu

MANIFEST=/usr/local/lar/rust-config/sites.tsv
LOG_DIR=/var/log/lar-rust
PID_DIR=/run/lar-rust
PID_FILE=$PID_DIR/runner.pid
CHILDREN=''

mkdir -p "$LOG_DIR" "$PID_DIR"
chown web:web "$LOG_DIR" 2>/dev/null || true
printf '%s\n' "$$" > "$PID_FILE"

lar_rust_stop() {
  for child in $CHILDREN; do
    if [ -n "$child" ] && kill -0 "$child" 2>/dev/null; then
      kill -TERM "-$child" 2>/dev/null || kill "$child" 2>/dev/null || true
      wait "$child" 2>/dev/null || true
    fi
  done
  CHILDREN=''
  for site_pid in "$PID_DIR"/*.pid; do
    if [ ! -f "$site_pid" ]; then
      continue
    fi
    case "$site_pid" in
      */runner.pid) continue ;;
    esac
    old_pid=$(cat "$site_pid")
    if kill -0 "$old_pid" 2>/dev/null; then
      kill -TERM "-$old_pid" 2>/dev/null || kill "$old_pid" 2>/dev/null || true
    fi
    rm -f "$site_pid"
  done
}

lar_rust_start_one() {
  site_name=$1
  site_path=$2
  site_port=$3
  site_vite=$4
  site_process=$5
  site_node=$6
  site_log=$LOG_DIR/${site_name}.log

  if [ ! -f "$site_path/Cargo.toml" ]; then
    printf '%s\n' "lar-rust: $site_name has no Cargo.toml at $site_path" >> "$site_log"
    chown web:web "$site_log" 2>/dev/null || true
    return 0
  fi

  : >> "$site_log"
  chown web:web "$site_log" 2>/dev/null || true

  # setsid so TERM to the process group stops cargo and its children.
  setsid su - web -s /bin/sh -c "
    set -eu
    . \"\$HOME/.cargo/env\"
    export PATH=\"\$HOME/.laravel/bin:\$PATH\"
    if [ -n \"$site_node\" ] && [ \"$site_node\" != '-' ]; then
      export NVM_DIR=\"\$HOME/.nvm\"
      set +u
      . \"\$NVM_DIR/nvm.sh\"
      nvm use \"$site_node\" >/dev/null
      set -u
    fi
    cd \"$site_path\"
    export SERVER_HOST=0.0.0.0
    export SERVER_PORT=$site_port
    if [ \"$site_process\" = 'dev' ]; then
      if [ -n \"$site_vite\" ] && [ \"$site_vite\" != '-' ]; then
        export VITE_PORT=$site_vite
        export VITE_DEV_SERVER_PORT=$site_vite
      fi
      export VITE_HOST=0.0.0.0
      export VITE_DEV_SERVER_HOST=0.0.0.0
      exec laravel dev
    fi
    pkg=\$(awk -F\\\" '/^name[[:space:]]*=/ { print \$2; exit }' Cargo.toml)
    if [ -n \"\$pkg\" ] && [ -x \"target/release/\$pkg\" ]; then
      exec \"target/release/\$pkg\"
    fi
    exec cargo run
  " >> "$site_log" 2>&1 &
  child=$!
  printf '%s\n' "$child" > "$PID_DIR/${site_name}.pid"
  CHILDREN="$CHILDREN $child"
}

lar_rust_start_all() {
  lar_rust_stop
  if [ ! -f "$MANIFEST" ]; then
    return 0
  fi
  while IFS=$(printf '\t') read -r site_name site_path site_port site_vite site_process site_node || [ -n "${site_name:-}" ]; do
    case "$site_name" in
      ''|\#*) continue ;;
    esac
    lar_rust_start_one "$site_name" "$site_path" "$site_port" "$site_vite" "$site_process" "$site_node"
  done < "$MANIFEST"
}

lar_rust_exit() {
  lar_rust_stop
  rm -f "$PID_FILE"
  exit 0
}

trap 'lar_rust_start_all' HUP
trap 'lar_rust_exit' TERM INT

lar_rust_start_all

while true; do
  sleep 5
done
