# N1 Controller by toybox nc

Termux 中运行的本地网页 N1 遥控器，使用 toybox `nc` 替代 socat。

## 使用

启动服务（`/sdcard` 通常不可直接执行脚本）：

```sh
bash server.sh
```

浏览器打开 `http://127.0.0.1:8765`。服务只监听本机；扫描会探测当前 Wi-Fi `/24` 网段的 TCP `8080` HTTP 服务。

N1 IP 保存在浏览器的 local storage 中，不再使用 `config.env`；更换浏览器或清除站点数据后需要重新设置。

依赖 `bash`、toybox `nc`、`mkfifo`、`mktemp`、`ip`、`seq`、`sed`、`grep`、`head`、`paste` 和 `dd`。

## 与 socat 版本的差异

服务端使用 toybox `nc -l` 接收单个连接并启动 handler，再由外层 shell 循环继续监听。
