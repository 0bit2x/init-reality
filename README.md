# init-reality

在 **Alpine Linux（LXC / 小内存 NAT VPS）** 上一键部署 **VLESS + Reality + Vision** 代理的初始化脚本。

适合在 VPS 重装系统时作为「初始化命令」执行：装完即用，开机自启，并提供一个 `vless` 管理命令，随时查看运行状态和节点链接。

## 特性

- 使用 Alpine 官方源的 `sing-box`，由 OpenRC 托管，开机自启
- 协议：VLESS + Reality + `xtls-rprx-vision`，默认监听 TCP `38443`
- Reality SNI 可自定义；安装时自动检测 SNI 是否支持 TLS 1.3 + h2，未通过则回退到备选列表
- 内存占用低，192MB 内存的小鸡可用
- 密钥、UUID、Short ID 在机器上首次运行时随机生成，仓库中不含任何密钥
- 可重复执行：已有节点时不会重新生成参数，已发出的节点链接不会失效
- 自带 `vless` 管理命令：状态、链接、改 SNI、检测 SNI、查看日志

## 环境要求

| 项目 | 要求 |
| --- | --- |
| 系统 | Alpine Linux 3.23（其他版本需确认 community 源中有 `sing-box` 与 `sing-box-openrc`） |
| 权限 | root |
| 网络 | 能访问 Alpine 软件源；`vless link` 自动获取公网 IP 时需访问 `api.ipify.org`（也可用 `HOST` 手动指定） |
| 内存 | 192MB 起 |

## 快速开始

在 VPS 上以 root 执行（或填入面板的初始化命令）：

```sh
wget -qO- https://raw.githubusercontent.com/0bit2x/init-reality/main/init.sh | sh
```

执行结束后会直接输出运行状态和 `vless://` 节点链接。

指定参数时，把环境变量写在 `sh` 前面：

```sh
wget -qO- https://raw.githubusercontent.com/0bit2x/init-reality/main/init.sh | SNI=www.dlsu.edu.ph NAME=my-node sh
```

> 建议把链接里的 `main` 换成某次提交的完整哈希来固定版本，避免后续改动影响已有的重装流程：
> `https://raw.githubusercontent.com/0bit2x/init-reality/<commit>/init.sh`

如果全新系统上 `wget` 下载 https 报证书或 TLS 错误，先执行：

```sh
apk add --no-cache ssl_client ca-certificates
```

## 参数

均通过环境变量传入，均可省略：

| 变量 | 默认值 | 说明 |
| --- | --- | --- |
| `SNI` | `www.ateneo.edu` | Reality 握手目标域名（同时用作客户端 SNI） |
| `SNI_FALLBACK` | `www.dlsu.edu.ph www.ust.edu.ph www.up.edu.ph` | 备选 SNI，空格分隔；`SNI` 未通过检测时按顺序尝试。设为空字符串（`SNI_FALLBACK=""`）则不回退 |
| `PORT` | `38443` | 服务监听端口（TCP） |
| `EXT_PORT` | 空 | 节点链接中使用的端口；留空则与 `PORT` 相同 |
| `HOST` | 空 | 节点链接中的地址（IP 或域名）；留空则自动获取公网 IP |
| `NAME` | `alpine-reality` | 节点备注名 |

## 管理命令 `vless`

脚本会安装 `/usr/local/bin/vless`：

| 命令 | 作用 |
| --- | --- |
| `vless` | 显示运行状态 + 节点链接 |
| `vless status` | 运行状态（是否运行、PID、内存占用、端口是否在监听） |
| `vless link` | 只输出 `vless://` 链接 |
| `vless info` | 显示全部节点参数（地址、端口、UUID、公钥、Short ID 等） |
| `vless check [域名]` | 检测域名是否支持 TLS 1.3 + h2，不带域名则检测当前 SNI |
| `vless sni <域名> [force]` | 检测并修改 Reality SNI，自动重启服务；未通过检测时拒绝，加 `force` 强制使用 |
| `vless host <地址\|auto>` | 修改链接中的节点地址，`auto` 为自动获取公网 IP |
| `vless extport <端口>` | 修改链接中的端口 |
| `vless start` / `stop` / `restart` | 控制服务 |
| `vless log` | 查看最近 50 行日志 |

修改 SNI 后，客户端里的 SNI 需要同步修改；其余参数（公钥、Short ID、UUID）不变。

## 如何选择 Reality SNI

SNI 对应的站点需要满足：

- 支持 **TLS 1.3** 和 **HTTP/2**
- 你的 VPS 能正常访问它的 443 端口
- 该域名本身不做跳转
- 延迟尽量低，站点稳定

可以在 VPS 上直接检测：

```sh
vless check www.example.com
```

输出 `OK` 表示通过。默认的 `www.ateneo.edu` 及备选域名是否可用，取决于你的 VPS 所在网络，以安装时脚本的实测结果为准。

## 客户端参数

| 项目 | 值 |
| --- | --- |
| 协议 | VLESS |
| 传输 | TCP |
| 安全 | Reality |
| Flow | `xtls-rprx-vision` |
| Fingerprint | `chrome` |
| SNI | 与服务端一致 |
| Public Key / Short ID / UUID | 见 `vless info` |

直接导入 `vless link` 输出的链接即可。

## 文件位置

| 路径 | 说明 |
| --- | --- |
| `/etc/sing-box/config.json` | sing-box 配置（由脚本生成，请勿手改，改参数用 `vless` 命令） |
| `/etc/sing-box/reality.env` | 节点参数（含私钥，权限 600） |
| `/usr/local/bin/vless` | 管理命令 |
| `/var/log/sing-box.log` | 运行日志 |

服务名为 `sing-box`，由 OpenRC 管理：`rc-service sing-box status|start|stop|restart`。

## 常见操作

**修改监听端口**

```sh
vi /etc/sing-box/reality.env   # 修改 PORT
vless apply && vless restart
```

**重新生成全部参数（UUID、密钥、Short ID）**

```sh
rm /etc/sing-box/reality.env
wget -qO- https://raw.githubusercontent.com/0bit2x/init-reality/main/init.sh | sh
```

旧节点链接会全部失效。

**卸载**

```sh
rc-service sing-box stop
rc-update del sing-box default
apk del sing-box sing-box-openrc
rm -rf /etc/sing-box /usr/local/bin/vless /var/log/sing-box.log
```

## 故障排查

- **服务没起来**：执行 `vless log` 查看日志，或 `sing-box check -c /etc/sing-box/config.json` 检查配置。
- **安装时找不到 `sing-box` 包**：确认 `/etc/apk/repositories` 中启用了 `community` 源（脚本会自动尝试启用），并执行 `apk update`。
- **启动时报监听失败**：容器未启用 IPv6 时，脚本会自动改为监听 `0.0.0.0`；如仍失败，检查端口是否被占用。
- **`vless link` 的地址显示 `YOUR_IP`**：自动获取公网 IP 失败，用 `vless host <地址>` 手动指定。
- **SNI 检测未通过**：换一个站点，用 `vless sni <域名>` 切换；该命令会先检测再生效。

## 注意事项

- 私钥保存在本机 `/etc/sing-box/reality.env`，请勿将其提交到公开仓库或发给他人。
- 请遵守所在地区及服务商的法律法规与使用条款。
