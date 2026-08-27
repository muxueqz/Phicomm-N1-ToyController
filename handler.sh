#!/usr/bin/env bash
set -u
script_dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
config_file="$script_dir/config.env"
load_config() {
  N1_IP=
  raw_ip=$(sed -n 's/^N1_IP=//p' "$config_file" 2>/dev/null | head -n1)
  valid_ipv4 "$raw_ip" && N1_IP=$raw_ip
}
valid_ipv4() { printf '%s' "$1" | grep -Eq '^[0-9]{1,3}(\.[0-9]{1,3}){3}$'; }
respond() {
  local st=$1 ct=$2 body=$3
  local body_length
  body_length=$(printf '%s' "$body" | wc -c)
  printf 'HTTP/1.1 %s\r\nContent-Type: %s\r\nContent-Length: %s\r\nCache-Control: no-store\r\nConnection: close\r\n\r\n%s' "$st" "$ct" "$body_length" "$body"
}
json() { respond "$1" 'application/json; charset=utf-8' "$2"; }
send_n1() {
  if ! valid_ipv4 "${N1_IP:-}"; then
    json '500 Internal Server Error' '{"ok":false,"error":"请先设置 N1 IP"}'
    return
  fi
  local body req resp
  body=$(printf '{"keycode":%s,"longclick":%s}' "$1" "$2")
  req=$(mktemp)
  resp=$(mktemp)
  trap 'rm -f "$req" "$resp"' EXIT
  printf 'POST /v1/keyevent HTTP/1.1\r\nHost: %s:8080\r\nContent-Type: application/json\r\nContent-Length: %s\r\nConnection: close\r\n\r\n%s' "$N1_IP" "${#body}" "$body" >"$req"
  if nc -w 3 "$N1_IP" 8080 <"$req" >"$resp" 2>/dev/null && grep -q '^HTTP/.* 2[0-9][0-9] ' "$resp"; then json '200 OK' '{"ok":true}'; else json '502 Bad Gateway' '{"ok":false,"error":"cannot connect to N1:8080"}'; fi
}
local_ip() { ip -4 route get 1.1.1.1 2>/dev/null | sed -n 's/.* src \([0-9.]*\).*/\1/p' | head -n1; }
scan_n1() {
  local scan_ip prefix result found pids host candidate pid batch
  scan_ip=$(local_ip)
  if ! valid_ipv4 "${scan_ip:-}" || [ "${scan_ip#127.}" != "$scan_ip" ]; then
    json '500 Internal Server Error' '{"ok":false,"error":"无法获取手机 Wi-Fi IPv4 地址"}'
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
load_config
IFS= read -r request_line || exit 0
request_line=${request_line%$'\r'}
read -r method path version <<<"$request_line"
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
'GET /api/config')
  load_config
  json '200 OK' "{\"ok\":true,\"ip\":\"${N1_IP:-}\"}"
  ;;
'GET /api/scan') scan_n1 ;;
'POST /api/config')
  new_ip=$(printf '%s' "$request_body" | sed -n 's/.*"ip"[[:space:]]*:[[:space:]]*"\([0-9.]*\)".*/\1/p')
  if valid_ipv4 "$new_ip"; then
    printf 'N1_IP=%s\n' "$new_ip" >"$config_file"
    json '200 OK' '{"ok":true}'
  else json '400 Bad Request' '{"ok":false,"error":"invalid IPv4 address"}'; fi
  ;;
'POST /api/key')
  keycode=$(printf '%s' "$request_body" | sed -n 's/.*"keycode"[[:space:]]*:[[:space:]]*\([0-9][0-9]*\).*/\1/p')
  longclick=$(printf '%s' "$request_body" | sed -n 's/.*"longclick"[[:space:]]*:[[:space:]]*\(true\|false\).*/\1/p')
  case "$keycode" in 3 | 4 | 19 | 20 | 21 | 22 | 23 | 24 | 25 | 26 | 82) ;; *)
    json '400 Bad Request' '{"ok":false,"error":"invalid keycode"}'
    exit 0
    ;;
  esac
  case "$longclick" in true | false) ;; *) longclick=false ;; esac
  send_n1 "$keycode" "$longclick"
  ;;
*) respond '404 Not Found' 'text/plain; charset=utf-8' 'Not found' ;;
esac
