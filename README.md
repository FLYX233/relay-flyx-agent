# Relay-FLYX Agent

Relay-FLYX 的 Linux 转发 Agent。Agent 接入面板后，执行面板分配的 TCP/UDP 转发任务。支持 Linux AMD64 和 ARM64。

## 安装

在 Relay-FLYX 面板生成安装命令。管理员可在「服务器」选择 Bash 或 Docker，普通用户可在「我的服务器」复制 Docker 命令。命令包含该节点的密钥或一次性接入凭证，请勿转发给其他人。

[GitHub Releases](https://github.com/FLYX1024/relay-flyx-agent/releases) 提供 `install.sh`、`gost-amd64`、`gost-arm64` 及各自的 SHA-256 校验文件。通过 Docker 安装时，选择面板指定的镜像版本。

### 离线安装

将对应的发布附件传到节点同一个目录。以下命令适用于 AMD64，ARM64 节点使用 `gost-arm64` 及对应的校验文件。

```sh
sha256sum -c gost-amd64.sha256 &&
chmod +x ./install.sh &&
PROXY_ENABLED=false DOWNLOAD_URL="file://$PWD/gost-amd64" ./install.sh
```

在安装菜单选择 `1`，输入面板地址和节点密钥。

## 构建

使用 Go 1.25。主模块通过相对路径引用仓库中的 `go-gost/x`。

```sh
(cd go-gost && go build . && go test ./...)
(cd go-gost/x && go test ./...)
```

维护者在 Actions 运行 **Release Agent**，输入版本号以发布二进制、校验文件和同版本的多架构镜像。镜像使用 `ghcr.io/flyx1024/relay-flyx-agent/agent`，在 GHCR 包设置中将它设为公开后即可匿名拉取。

源自 [FLYX](https://github.com/kure29/flyx)。许可及第三方声明见 [GPLv3](LICENSE)、[Apache 2.0](LICENSE-APACHE) 和 [NOTICE](NOTICE)。
