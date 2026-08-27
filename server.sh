#!/usr/bin/env bash
set -u

# toybox nc 的 -L 会保持监听，并为每个连接启动一个子进程。
script_dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
listen_addr=127.0.0.1
listen_port=8765

exec nc -L -s "$listen_addr" -p "$listen_port" bash "$script_dir/handler.sh"
