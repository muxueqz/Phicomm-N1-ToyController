#!/usr/bin/env bash
export PATH=/product/bin:/apex/com.android.runtime/bin:/apex/com.android.art/bin:/apex/com.android.virt/bin:/system_ext/bin:/system/bin:/system/xbin:/odm/bin:/vendor/bin:/vendor/xbin:$PATH

set -u
script_dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
valid_ipv4() {
  local address=$1 octet extra
  local -a octets
  IFS=. read -r -a octets <<<"$address"
  [ "${#octets[@]}" -eq 4 ] || return 1
  for octet in "${octets[@]}"; do
    case "$octet" in ''|*[!0-9]*) return 1 ;; esac
    [ "$((10#$octet))" -le 255 ] || return 1
  done
}
respond() {
  local st=$1 ct=$2 body=$3
  local body_length
  body_length=$(printf '%s' "$body" | wc -c)
  printf 'HTTP/1.1 %s\r\nContent-Type: %s\r\nContent-Length: %s\r\nCache-Control: no-store\r\nConnection: close\r\n\r\n%s' "$st" "$ct" "$body_length" "$body"
}
json() { respond "$1" 'application/json; charset=utf-8' "$2"; }
send_n1() {
  local n1_ip=$1 keycode=$2 longclick=$3
  if ! valid_ipv4 "${n1_ip:-}"; then
    json '500 Internal Server Error' '{"ok":false,"error":"请先设置 N1 IP"}'
    return
  fi
  local body req resp
  body=$(printf '{"keycode":%s,"longclick":%s}' "$keycode" "$longclick")
  req=$(mktemp)
  resp=$(mktemp)
  trap 'rm -f "$req" "$resp"' EXIT
  printf 'POST /v1/keyevent HTTP/1.1\r\nHost: %s:8080\r\nContent-Type: application/json\r\nContent-Length: %s\r\nConnection: close\r\n\r\n%s' "$n1_ip" "${#body}" "$body" >"$req"
  if nc -w 3 "$n1_ip" 8080 <"$req" >"$resp" 2>/dev/null && grep -q '^HTTP/.* 2[0-9][0-9] ' "$resp"; then json '200 OK' '{"ok":true}'; else json '502 Bad Gateway' '{"ok":false,"error":"cannot connect to N1:8080"}'; fi
}
run_ifconfig() {
  if command -v ifconfig >/dev/null 2>&1; then
    ifconfig "$@"
  elif command -v toybox >/dev/null 2>&1; then
    toybox ifconfig "$@"
  else
    return 127
  fi
}
local_ip() {
  local address

  # Android 13+ restricts NETLINK_ROUTE for ordinary applications, so
  # `ip route` may fail even though the interface address is readable via
  # ifconfig's non-netlink interface.
  address=$(run_ifconfig wlan0 2>/dev/null | sed -n 's/.*inet[[:space:]]\+\(addr:\)\?\([0-9.]*\).*/\2/p' | head -n1)
  if valid_ipv4 "${address:-}" && [ "${address#127.}" != "$address" ]; then
    printf '%s\n' "$address"
    return
  fi

  run_ifconfig 2>/dev/null |
    sed -n 's/.*inet[[:space:]]\+\(addr:\)\?\([0-9.]*\).*/\2/p' |
    grep -v '^127\.' |
    head -n1
}
scan_n1() {
  local scan_ip prefix result found pids host candidate pid batch
  scan_ip=${1:-}
  if [ -z "$scan_ip" ]; then scan_ip=$(local_ip); fi
  if ! valid_ipv4 "${scan_ip:-}" || [ "${scan_ip#127.}" != "$scan_ip" ]; then
    json '400 Bad Request' '{"ok":false,"error":"请输入有效的当前设备 IPv4 地址"}'
    return
  fi
  prefix=${scan_ip%.*}
  result=$(mktemp)
  pids=
  batch=0
  for host in $(seq 1 254); do
    candidate="$prefix.$host"
    ({ printf 'GET / HTTP/1.0\r\nHost: %s\r\nConnection: close\r\n\r\n' "$candidate"; } | nc -w 1 "$candidate" 8080 2>/dev/null | head -n1 | grep -q '^HTTP/' && printf '%s\n' "$candidate" >>"$result"
    ) &
    pids="$pids $!"
    batch=$((batch + 1))
    if [ "$batch" -eq 32 ]; then
      for pid in $pids; do wait "$pid" 2>/dev/null || true; done
      pids=
      batch=0
    fi
  done
  for pid in $pids; do wait "$pid" 2>/dev/null || true; done
  found=$(sed '/^$/d' "$result" | sed 's/.*/"&"/' | paste -sd, -)
  rm -f "$result"
  json '200 OK' "{\"ok\":true,\"ip\":\"$scan_ip\",\"candidates\":[${found:-}]}"
}
IFS= read -r request_line || exit 0
request_line=${request_line%$'\r'}
read -r method request_target version <<<"$request_line"
path=${request_target%%\?*}
query=
case "$request_target" in *\?*) query=${request_target#*\?} ;; esac
length=0
while IFS= read -r header; do
  header=${header%$'\r'}
  [ -z "$header" ] && break
  case "$header" in [Cc]ontent-[Ll]ength:*)
    length=${header#*:}
    length=${length//[[:space:]]/}
    ;;
  esac
done
request_body=
if printf '%s' "$length" | grep -Eq '^[0-9]+$' && [ "$length" -gt 0 ] 2>/dev/null; then request_body=$(dd bs=1 count="$length" 2>/dev/null); fi
case "$method $path" in
'GET /')
  html=$(cat "$script_dir/index.html")
  respond '200 OK' 'text/html; charset=utf-8' "$html"
  ;;
'GET /app.js')
  js=$(cat "$script_dir/app.js")
  respond '200 OK' 'application/javascript; charset=utf-8' "$js"
  ;;
'GET /health') json '200 OK' '{"ok":true}' ;;
'GET /api/scan')
  scan_ip=$(printf '%s' "$query" | sed -n 's/\(^\|&\)ip=\([0-9.]*\)\(&.*\)\?$/\2/p')
  scan_n1 "$scan_ip"
  ;;
'POST /api/key')
  n1_ip=$(printf '%s' "$request_body" | sed -n 's/.*"ip"[[:space:]]*:[[:space:]]*"\([0-9.]*\)".*/\1/p')
  keycode=$(printf '%s' "$request_body" | sed -n 's/.*"keycode"[[:space:]]*:[[:space:]]*\([0-9][0-9]*\).*/\1/p')
  longclick=$(printf '%s' "$request_body" | sed -n 's/.*"longclick"[[:space:]]*:[[:space:]]*\(true\|false\).*/\1/p')
  case "$keycode" in 3 | 4 | 19 | 20 | 21 | 22 | 23 | 24 | 25 | 26 | 82) ;; *)
    json '400 Bad Request' '{"ok":false,"error":"invalid keycode"}'
    exit 0
    ;;
  esac
  case "$longclick" in true | false) ;; *) longclick=false ;; esac
  send_n1 "$n1_ip" "$keycode" "$longclick"
  ;;
*) respond '404 Not Found' 'text/plain; charset=utf-8' 'Not found' ;;
esac
