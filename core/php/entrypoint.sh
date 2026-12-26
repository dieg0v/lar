#!/bin/sh
set -eu

if [ -n "${TZ:-}" ] && [ -f "/usr/share/zoneinfo/$TZ" ]; then
  ln -sfn "/usr/share/zoneinfo/$TZ" /etc/localtime
  printf '%s\n' "$TZ" > /etc/timezone
fi

# Link the pools only. The extra (xdebug/coverage) masters start after the main ones listen.
LAR_RELOAD_PRE=1 /usr/local/bin/lar-php-reload

pids=''
while read -r version listen; do
  case "$version" in
    ''|\#*)
      continue
      ;;
  esac
  conf=/etc/php/$version/fpm/pool.d/www.conf
  sed -i "s|^listen = .*|listen = ${listen}|" "$conf"
  sed -i "s|^user = .*|user = web|" "$conf"
  sed -i "s|^group = .*|group = web|" "$conf"
  sed -i 's|^listen.allowed_clients|;listen.allowed_clients|' "$conf"
  if grep -q '^clear_env' "$conf"; then
    sed -i 's|^clear_env = .*|clear_env = no|' "$conf"
  else
    printf '\n%s\n' 'clear_env = no' >> "$conf"
  fi
  php-fpm"$version" --nodaemonize &
  pids="$pids $!"
done < /usr/local/lar/versions

# Wait until every main master listens on its port, then start the extra masters.
while read -r version listen; do
  case "$version" in
    ''|\#*)
      continue
      ;;
  esac
  listen_hex=$(printf '%04X' "$listen")
  tries=0
  while [ "$tries" -lt 100 ]; do
    if grep -Eq ":${listen_hex} [0-9A-F:]+ 0A" /proc/net/tcp /proc/net/tcp6 2>/dev/null; then
      break
    fi
    tries=$((tries + 1))
    sleep 0.2
  done
done < /usr/local/lar/versions
/usr/local/bin/lar-php-reload

if [ -x /usr/local/bin/lar-rust-runner ]; then
  /usr/local/bin/lar-rust-runner &
  pids="$pids $!"
fi

trap 'kill $pids 2>/dev/null || true; wait' TERM INT
wait
