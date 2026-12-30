# 上游版本验证记录

本仓库不锁定上游版本，持续跟随最新 release；由 GitHub Actions 工作流 [upstream_smoke.yml](.github/workflows/upstream_smoke.yml) 验证「最新 mosdns 二进制 + 本仓库 `etc/mosdns/config.yaml` + 最新 `mosdns-rule.tar.gz`」的兼容性。

## 验证策略

- 触发：`push` 到 `main`、`pull_request`、每日定时（`0 4 * * *` UTC）及手动 `workflow_dispatch`
- 部署模拟：下载上游最新 Linux amd64 二进制与最新 `mosdns-rule.tar.gz`，解压到 `/etc/mosdns/rule` 并覆盖仓库当前静态规则与 `etc/mosdns/config.yaml`，以真实部署路径启动 mosdns
- 内容（`.github/scripts/smoke_test.sh`）：
  - 依赖审计：校验 `config.yaml` 引用的全部 `/etc/mosdns/...` 文件存在、缓存目录可写；并做一次缺少规则文件时审计应失败的负向自检
  - 启动检查：全部插件加载成功
  - 功能检测：hosts、geosite_cn/本地转发、geosite_no_cn/远程转发、whitelist、apple、prefer_ipv4、fallback、TTL 覆盖、去广告拦截、qtype 65 拦截、本地 PTR 拦截、缓存落盘
  - 夹具轮：向空的 `blocklist.txt`/`whitelist.txt`/`redirect.txt`/`ddnslist.txt` 追加测试规则并重启，验证 blocklist、whitelist 优先级、redirect、ddns TTL=5，结束后恢复
- 失败处理：若上游更新导致配置加载或查询失败，需修复本仓库配置/脚本（或在工作流中显式适配）后再更新本记录

## 发布周期

- 规则归档：每周一 00:00 UTC（`auto_v2dat.yml`）生成并发布 `vYYYYMMDD` Release
- Docker 镜像：每日 03:00 UTC（`auto_image.yml`）检查上游 mosdns 最新 Release；若尚未发布对应 `mosdns-<tag>` 镜像则立即构建并发布 `latest`、递增版本号与 `mosdns-<tag>` 标签

## 已验证版本

| 验证日期 | mosdns 二进制 | 规则 Release | v2dat 上游提交 | Docker 基镜像 | 结果 |
|---|---|---|---|---|---|
| 2026-12-30 | v5.3.4（2026-01-11） | v20261229 | `47b8ee5`（最后提交 2022-12-15，构建时取 HEAD） | `irinesistiana/mosdns:latest`（v5.3.4，Docker Hub 更新 2026-01-11） | 本地 v5.3.4 实测通过：配置加载、全部插件启动、本地解析查询正常；GitHub Actions 首次运行待合并后触发 |

> 上游发布新版本或工作流验证通过后，在此表追加/更新一行。
