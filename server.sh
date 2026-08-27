#!/usr/bin/env bash
set -u

# toybox nc 的 -l 接收一个连接并执行 handler；外层循环负责持续监听。
script_dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
listen_addr=127.0.0.1
listen_port=8765

while :; do
  nc -l -s "$listen_addr" -p "$listen_port" bash "$script_dir/handler.sh"
done
