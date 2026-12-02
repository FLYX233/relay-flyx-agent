# Relay-FLYX Agent

Relay-FLYX 的 Linux 转发 Agent。Agent 接入面板后，执行面板分配的 TCP/UDP 转发任务。支持 Linux AMD64 和 ARM64。

## 安装

在 Relay-FLYX 面板生成 Docker 安装命令。管理员从「服务器」操作，普通用户从「我的服务器」复制命令。Docker 负责服务重启。命令包含该节点的密钥或一次性接入凭证，请勿转发给其他人。

[GitHub Releases](https://github.com/FLYX233/relay-flyx-agent/releases) 提供 `install.sh`、`gost-amd64`、`gost-arm64` 及各自的 SHA-256 校验文件。原生安装需要 Bash 和 curl。下载并运行该版本的 `bash ./install.sh`，输入面板地址和节点密钥。脚本校验二进制，并在当前目录下的 `relay-flyx-agent` 中写入 `config.json` 和初始转发配置 `gost.json`。进入该目录后，执行 `./flyx-agent -C ./gost.json` 在前台启动。

### 离线安装

将对应架构的二进制、校验文件和安装脚本放在同一个目录。安装脚本会自动选择架构。

```sh
bash ./install.sh --assets "$PWD"
cd relay-flyx-agent
./flyx-agent -C ./gost.json
```

### 从旧 Agent 升级

3.13.1 移除了内置服务器网络调优。已启用旧版调优的节点，应先用原 Agent 恢复原来的网络设置，再升级。Docker 部署升级时可沿用原数据卷和面板接入配置。

## 构建

使用 Go 1.25。主模块通过相对路径引用仓库中的 `go-gost/x`。

```sh
(cd go-gost && go build . && go test ./...)
(cd go-gost/x && go test ./...)
```

主分支建立后，更新 `VERSION` 会触发 **Release Agent**。恢复仓库后的首次发布可在 Actions 手动输入版本号运行该流程。它会发布二进制、校验文件和同版本的多架构镜像。镜像使用 `ghcr.io/flyx233/relay-flyx-agent/agent`，在 GHCR 包设置中将它设为公开后即可匿名拉取。

源自 [FLYX](https://github.com/kure29/flyx)。许可及第三方声明见 [GPLv3](LICENSE)、[Apache 2.0](LICENSE-APACHE) 和 [NOTICE](NOTICE)。
