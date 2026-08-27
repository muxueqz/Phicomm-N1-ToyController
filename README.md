# N1 Controller by toybox nc

Termux 中运行的本地网页 N1 遥控器，使用 toybox `nc` 替代 socat。

## 使用

修改 `config.env` 中的 `N1_IP`，或启动后用网页设置，然后运行（`/sdcard` 通常不可直接执行脚本）：

```sh
bash server.sh
```

浏览器打开 `http://127.0.0.1:8765`。服务只监听本机；扫描会探测当前 Wi-Fi `/24` 网段的 TCP `8080` HTTP 服务。

依赖 `bash`、toybox `nc`、`mkfifo`、`mktemp`、`ip`、`seq`、`sed`、`grep`、`head`、`paste` 和 `dd`。

## 与 socat 版本的差异

设备上的 toybox `nc` 支持 `-L`，由 nc 保持监听并为每个连接启动一个 handler。
