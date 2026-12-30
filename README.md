Linux上快速部署使用[mosdns](https://github.com/IrineSistiana/mosdns)，每周打包更新分流数据。

## 项目核心内容

- [脚本](https://github.com/caleee/mosdns/blob/main/usr/local/bin/mosdns.sh) 功能包括: 
  - 自动化全新安装 [IrineSistiana](https://github.com/IrineSistiana)大神的[mosdns](https://github.com/IrineSistiana/mosdns)，安装后无需其他配置即可满足基础使用需求
    - 理论适用于 amd64/arm64 架构下的 'Ubuntu', 'Debian', 'RedHat', 'CentOS', 'Fedora', 'Alpine' 等使用 'apt', 'yum', 'apk'包管理器的Linux发行版，amd64架构下'Ubuntu 24.04''CentOS 9 stream''Alpine 3.21'已不充分测试、可用
    - 默认端口: 5353
  - 升级[mosdns](https://github.com/IrineSistiana/mosdns/releases)程序
  - 升级规则数据[Releases](https://github.com/caleee/mosdns/releases)
  - 卸载程序及所有数据(配置文件、规则数据、日志、备份)
  - 服务相关基础功能(start|stop|restart|status)

- [配置文件](https://github.com/caleee/mosdns/blob/main/etc/mosdns/config.yaml)是一个即用的配置，常用功能和规则已设置，详见下方 [配置说明](### 配置说明)

- **[Releases](https://github.com/caleee/mosdns/releases)** `mosdns-rule.tar.gz`包含配置文件所需的规则文件（解压后位于`etc/mosdns/rule/`），其中的`GEOIP`(IP分流数据)、`GEOSITE`(域名数据)每周从上游拉取，由`Actions`自动发布为 release 资产，不再提交进 git 历史；仓库内`etc/mosdns/rule/`仅保留静态自定义规则。
- [GitHub Actions](https://github.com/caleee/mosdns/tree/main/.github/workflows) 构建docker镜像（每日检测上游 mosdns 新版本，有新版本时自动构建发布）、每日上游兼容性冒烟验证、shell 脚本静态检查等功能 [镜像地址](https://hub.docker.com/r/caleee/mosdns)，已验证上游版本见 [UPSTREAM.md](UPSTREAM.md)

## 项目结构

| 路径 | 职责 | 接口 / 约束 |
|---|---|---|
| `usr/local/bin/mosdns.sh` | Linux 安装/升级/规则更新/卸载 | CLI 子命令；单文件设计，由 README 直接 `curl` 执行，不依赖仓库内其他脚本 |
| `etc/mosdns/config.yaml` | mosdns 默认配置 | 上游 mosdns 配置格式；引用的规则文件由静态规则与 Release 归档提供，依赖清单由 `.github/scripts/smoke_test.sh` 审计 |
| `.github/scripts/smoke_test.sh` | 部署冒烟测试 | 输入 `MOSDNS_BIN`/`MOSDNS_CONFIG`/`MOSDNS_DIR`/`MOSDNS_PORT`/`MOSDNS_LOG`；输出 `PASS`/`FAIL` 与退出码 |
| `.github/workflows/` | 规则发布（`auto_v2dat`）、镜像构建（`auto_image`）、上游兼容性冒烟（`upstream_smoke`）、脚本静态检查（`script_lint`）、旧 Release 清理（`auto_delete`） | 发布资产契约见 [`UPSTREAM.md`](UPSTREAM.md) |
| `Dockerfile`、`docker/` | 镜像构建、容器内规则更新、compose 示例 | 运行期依赖容器重启策略（规则变更后重启） |

架构约定保持轻量：本仓是配置分发/运维工具仓，不套用分层应用框架；修改 `etc/mosdns/config.yaml` 或发布资产格式后需同步更新契约文档并跑上游冒烟。

### 快速开始

!  以下命令都需要 root 用户或 sudo 执行

```bash
curl -sSL https://raw.githubusercontent.com/caleee/mosdns/refs/heads/main/usr/local/bin/mosdns.sh -O && sh mosdns.sh
```

国内可选:

```bash
curl -sSL https://testingcf.jsdelivr.net/gh/caleee/mosdns@main/usr/local/bin/mosdns.sh -O && sh mosdns.sh
```

### 升级 [mosdns](https://github.com/IrineSistiana/mosdns/releases) 主程序

- 与`快速开始`命令相同，脚本会自行判断是否需要升级

### 升级规则数据

```bash
curl -sSL https://raw.githubusercontent.com/caleee/mosdns/refs/heads/main/usr/local/bin/mosdns.sh -O && sh mosdns.sh update-rules
```

国内可选:

```bash
curl -sSL https://testingcf.jsdelivr.net/gh/caleee/mosdns@main/usr/local/bin/mosdns.sh -O && sh mosdns.sh update-rules
```

#### 设置数据更新计划任务(可选)

```bash
curl -sSL https://raw.githubusercontent.com/caleee/mosdns/refs/heads/main/usr/local/bin/mosdns.sh -o /usr/local/bin/mosdns.sh && chmod +x /usr/local/bin/mosdns.sh
```

国内可选:

```bash
curl -sSL https://testingcf.jsdelivr.net/gh/caleee/mosdns@main/usr/local/bin/mosdns.sh -o /usr/local/bin/mosdns.sh && chmod +x /usr/local/bin/mosdns.sh
```

##### 设置Linux计划任务

```bash
# 编辑计划任务
crontab -e

# 文件下方添加以下内容后保存退出 (每天系统时区3:00执行规则数据更新)
0 3 * * * /bin/sh /usr/local/bin/mosdns.sh update-rules
```

一键设置计划任务(慎用)
```bash
(crontab -l 2>/dev/null; printf '\n# mosdns rules update\n0 3 * * * /bin/sh /usr/local/bin/mosdns.sh update-rules\n') | crontab - && crontab -l
```

### 卸载

```bash
curl -sSL https://raw.githubusercontent.com/caleee/mosdns/refs/heads/main/usr/local/bin/mosdns.sh -O && sh mosdns.sh uninstall
```

国内可选:

```bash
curl -sSL https://testingcf.jsdelivr.net/gh/caleee/mosdns@main/usr/local/bin/mosdns.sh -O && sh mosdns.sh uninstall
```

### Docker

build - [Dockerfile](https://github.com/caleee/mosdns/blob/main/Dockerfile)

> 构建需使用 BuildKit（`docker buildx build` 或 `DOCKER_BUILDKIT=1 docker build`）：基础镜像声明了 `VOLUME /etc/mosdns`，legacy builder 会丢弃该路径上的构建写入。

```bash
docker pull caleee/mosdns:latest
```

这里给出使用示例，仅供参考，不保证可用，请自行研究

镜像构建时下载并校验最新规则归档，指纹保存在 `/etc/mosdns/rule-release.sha256`；容器内每日规则更新会先比较指纹，规则未变化则跳过，有变化时校验并解压后向容器主进程发送 `SIGTERM`，由容器重启策略重新拉起以加载新规则，因此运行容器需配合重启策略（示例已带 `--restart always` / `restart: always`）。

docker command

```bash
docker run -d \
  --name mosdns \
  --restart always \
  -p 5353:5353/udp \
  -p 5353:5353/tcp \
  -v mosdns_data:/etc/mosdns \
  caleee/mosdns:latest
```

> 使用命名卷（`mosdns_data`）时，首次启动会由 Docker 从镜像初始化 `/etc/mosdns`。若改用 bind mount（如 `-v /etc/mosdns:/etc/mosdns`），空宿主目录会遮蔽镜像内自带的 `config.yaml` 与 `rule/`，请先运行安装脚本或手动放入配置与规则。

docker-compose.yml

```yaml
services:
  mosdns:
    container_name: mosdns
    image: caleee/mosdns:latest
    restart: always
    ports:
    - "5353:5353/udp"
    - "5353:5353/tcp"
    volumes:
    - mosdns_data:/etc/mosdns
volumes:
  mosdns_data:
version: '3.8'
```

k8s/k3s (修改ip端口等)

```yaml
apiVersion: v1
kind: Namespace
metadata:
  name: dns
---
apiVersion: v1
kind: Service
metadata:
  namespace: dns
  name: mosdns
spec:
  type: NodePort
  clusterIP: 10.43.43.43
  ports:
  - name: dns-tcp
    protocol: TCP
    port: 53
    targetPort: 5353
    nodePort: 30054
  - name: dns-udp
    protocol: UDP
    port: 53
    targetPort: 5353
    nodePort: 30054
  - name: api
    protocol: TCP
    port: 9091
    targetPort: 9091
    nodePort: 30091
  selector:
    app: mosdns
---
apiVersion: apps/v1
kind: Deployment
metadata:
  namespace: dns
  name: mosdns
spec:
  replicas: 1
  selector:
    matchLabels:
      app: mosdns
  strategy:
    type: RollingUpdate
  template:
    metadata:
      labels:
        app: mosdns
    spec:
      containers:
        - image: caleee/mosdns:latest
          name: mosdns
          ports:
            - containerPort: 5353
              name: dns-tcp
              protocol: TCP
            - containerPort: 5353
              name: dns-udp
              protocol: UDP
            - containerPort: 9091
              name: api
              protocol: TCP
          volumeMounts:
            - mountPath: /etc/mosdns
              name: mosdns-dir
      restartPolicy: Always
      volumes:
        - name: mosdns-dir
          hostPath:
            path: /opt/mosdns
            type: DirectoryOrCreate
```

> 上述 hostPath 挂载到 `/etc/mosdns` 会遮蔽镜像内置的配置与规则；空目录（`DirectoryOrCreate` 首次创建时）会导致启动失败。请先确保 `/opt/mosdns` 中已有 `config.yaml` 与 `rule/`，或移除该 `volumeMounts` 使用镜像内置内容。

---

### 配置说明

#### 默认配置：`etc/mosdns/config.yaml`

+ API：关闭
+ 缓存：开启
  + DNS 缓存大小：55462条
  + 乐观缓存 TTL：开启，无访问的过期时间 21600秒 (要禁用乐观缓存，需将 `lazy_cache_ttl` 设置为 0)
  + 自动保存缓存：开启，保存路径 `/etc/mosdns/cache.dump`，间隔 3600秒
  + 覆盖 TTL 值：600-86400(秒)
+ 去广告功能：开启（使用 `geosite_category-ads-all.txt` 规则）
+ Cloudflare 自选 IP：关闭
+ 日志：开启(info)，输出到 stdout（systemd 下用 `journalctl -u mosdns`，Docker 下用 `docker logs`）
+ apple相关域名国内解析(alidns)
+ 防泄漏(fallback: 远程DNS服务器)
+ DoH 连接复用（`enable_pipeline`）
+ DNS 服务器并发请求数：2

---

## 感谢

@[IrineSistiana/mosdns](https://github.com/IrineSistiana/mosdns)

@[sbwml/luci-app-mosdns](https://github.com/sbwml/luci-app-mosdns)

@[urlesistiana/v2dat](https://github.com/urlesistiana/v2dat)

@[Loyalsoldier/geoip](https://github.com/Loyalsoldier/geoip)

@[Loyalsoldier/v2ray-rules-dat](https://github.com/Loyalsoldier/v2ray-rules-dat)

---

