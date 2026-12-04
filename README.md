# Relay-FLYX Agent

Relay-FLYX 的 Linux 转发 Agent。Agent 接入面板后，执行面板分配的 TCP/UDP 转发任务。支持 Linux AMD64 和 ARM64。

## 安装

在 Relay-FLYX 面板生成 Docker 安装命令。管理员从「服务器」操作，普通用户从「我的服务器」复制命令。Docker 负责服务重启。命令包含该节点的密钥或一次性接入凭证，请勿转发给其他人。

[GitHub Releases](https://github.com/FLYX233/relay-flyx-agent/releases) 提供原生安装脚本、AMD64 和 ARM64 二进制及对应 SHA-256 校验文件。使用面板复制的一键命令，或以 root 下载并运行该版本的 `bash ./install.sh`。脚本会校验二进制，将配置保存在 `/etc/flyx-agent`，启动 systemd 或 OpenRC 服务并设置开机启动。

默认从 `https://gcode.hostcentral.cc` 加速下载，失败时尝试直连 GitHub。可以加 `--mirror https://your-mirror.example` 指定支持 `镜像地址/原始 GitHub URL` 的可信镜像，或通过 `--mirror direct` 直接下载。

### 离线安装

把对应架构的二进制、校验文件和安装脚本放在同一个目录，以 root 运行 `bash ./install.sh --assets "$PWD"`。只解包或调试可用以下命令。

```sh
bash ./install.sh --assets "$PWD" --no-start
cd relay-flyx-agent
./flyx-agent -C ./gost.json
```

### 从旧 Agent 升级

3.13.1 移除了内置服务器网络调优。已启用旧版调优的节点，应先用原 Agent 恢复原来的网络设置，再升级。Docker 部署升级时可沿用原数据卷和面板接入配置。

### 可选的连接审计

连接审计默认关闭。要让自营直转节点参与审计，在 Agent 容器或服务的环境变量中设置 `FLYX_AUDIT_ENABLED=true` 并重启 Agent。面板也需要启用审计、将节点加入允许列表并重新下发规则。Agent 仅按已下发的采集配置记录出口套接字元数据，并通过 HTTPS 上报。面板开启原生 TLS 隧道审计后，入口 Agent 生成加密归属标记，中转 Agent 传递标记，出口 Agent 随连接记录上报标记。请先升级隧道上的所有 Agent，再重新下发隧道和规则。

## 构建

使用 Go 1.25。主模块通过相对路径引用仓库中的 `go-gost/x`。

```sh
(cd go-gost && go build . && go test ./...)
(cd go-gost/x && go test ./...)
```

主分支建立后，更新 `VERSION` 会触发 **Release Agent**。恢复仓库后的首次发布可在 Actions 手动输入版本号运行该流程。它会发布二进制、校验文件和同版本的多架构镜像。镜像使用 `ghcr.io/flyx233/relay-flyx-agent/agent`，在 GHCR 包设置中将它设为公开后即可匿名拉取。

源自 [FLYX](https://github.com/kure29/flyx)。许可及第三方声明见 [GPLv3](LICENSE)、[Apache 2.0](LICENSE-APACHE) 和 [NOTICE](NOTICE)。
