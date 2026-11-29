# v2bx_rev

## 一键安装

适用 Debian / Ubuntu / CentOS / Alpine / Arch 等主流 Linux（需 root）。脚本自动识别系统与架构（x86_64 / aarch64 / s390x），从 Releases 下载对应二进制，安装为 systemd 或 OpenRC 服务：

``` bash
bash <(curl -Ls https://raw.githubusercontent.com/w243420707/v2bx_rev/main/scripts/install.sh)
```

安装后可用 `V2bX` 管理命令（安装于 `/usr/bin/V2bX`，兼容 `v2bx` 小写）：

| 命令 | 作用 |
|------|------|
| `V2bX` | 显示管理菜单 |
| `V2bX start` / `stop` / `restart` | 启动 / 停止 / 重启 |
| `V2bX status` | 查看运行状态 |
| `V2bX log` | 查看日志 |
| `V2bX update` / `update x.x.x` | 更新到最新 / 指定版本 |
| `V2bX install` / `uninstall` | 安装 / 卸载 |
| `V2bX x25519` | 生成 x25519 密钥 |
| `V2bX generate` | 生成配置文件 |
| `V2bX chain` | singbox 链式代理（开关 / 定时 / 列表源） |
| `V2bX chain-sync` | 立即同步一次链式代理（供 cron 调用） |

首次安装时脚本会询问是否自动生成配置文件，也可随时用 `V2bX generate` 重新生成。配置文件位于 `/etc/V2bX/config.json`。

## 链式代理

菜单 17（或 `V2bX chain`）可以开启「singbox 链式代理」：按设定周期从代理列表源拉取代理，转成 sing-box 出站写进 `/etc/V2bX/sing_origin.json`，把 sing 核所有节点的出站流量转给代理组，随后重启 V2bX 生效。

* 只影响 `sing` 核；`xray` 核走 `custom_outbound.json` / `route.json`，不受影响。
* 写入的 tag 固定为 `chain-<序号>` / `chain-auto` / `chain-udp`，前缀为系统保留，请勿自建同名出站。
* 关闭会删掉这些出站和对应的路由规则，其余键原样保留。
* 用 `V2bX generate` 重新生成配置会覆盖 `sing_origin.json`，脚本会自动重新注入一次。
* 需要 `python3`（缺失时脚本会尝试自动安装）；定时依赖 `cron`。
* **安全提醒**：开启后全部客户流量经第三方代理转发，代理方可以看到明文流量、注入内容或记录访问，只建议自用或测试环境开启。

## Changelog

### v0.3.1 (2026-11-29)

* 修复 v0.3.0 导致 V2bX 启动失败的问题：域名出站曾被硬编码为 `domain_resolver: "local"`，而服务端 `sing_origin.json` 的 `dns.servers` 里没有 `local` 这个标签，sing-box 直接报 `domain resolver not found: local` 并退出。
* 现在每次同步会从你现有的 `dns.servers` 里自动挑一个真实存在的标签来用（优先 `local` 类型，否则取第一个带 `tag` 的）；配置里没有 DNS 段时不写该字段，交给 sing-box 用默认解析器。
* 以后你换了 DNS 配置也不用改脚本，它会自己跟上。
* 升级：`V2bX update_shell`（或菜单 14），不需要重装二进制。

**已在 v0.3.0 出问题的机器，先执行这条救活：**

```bash
sed -i 's/"domain_resolver": "local"/"domain_resolver": "cf"/g' /etc/V2bX/sing_origin.json && V2bX restart
```

### v0.3.0 (2026-11-29)

* 链式代理（菜单 17）升级为**全协议解析**：除原有 http / https / socks4 / socks4a / socks5 与裸 `ip:port` 外，新增识别 vmess / vless / ss / trojan / hysteria2（含 `hy2` 别名）/ tuic / anytls 分享链接，并支持整段 base64 订阅与混排文本。共 13 类协议。
* 明确跳过 6 类写进配置会让 V2bX 启动失败的协议（ssr / naive / wireguard / ssh / tor / shadowtls），按类型聚合一行写进日志说明原因，不静默丢弃。
* 修掉配额饥饿：旧逻辑按列表顺序取前 45 条，免费列表里 socks4 占绝大多数时新协议一条都分不到。改为按协议分桶、跨桶轮转取，总量 90 / 每类 10，保证每种协议都分得到名额。
* 出站字段按 sing-box 1.13 的 option 白名单生成，未知字段写入前挡掉；`flow` 白名单、`alter_id` 归零、残缺 reality 块丢弃、域名出站补 `domain_resolver`；hy2 / tuic / anytls 缺必填凭据的链接跳过而不是写残缺出站。
* `chain-udp` 组只收明确支持 UDP 的协议，QUIC 类不混入；解析器每次写入后做语法自检，失败保留上一版。
* 重启校验由 6 秒单窗口改为 3/6/10 秒三轮复查；启动失败回滚时打印实际报错，不再掩盖根因。
* 只对 sing 核生效；升级执行 `V2bX update_shell`（或菜单 14）即可，不需要重装二进制。

### v0.2.0 (2026-11-28)

* 新增「singbox 链式代理」（菜单 17 / `V2bX chain`）：支持开启关闭、定时周期（30 分钟 ~ 每天）、代理列表源地址，定时拉取后写入 `sing_origin.json` 并重启 V2bX。
* 支持 http / https / socks4 / socks4a / socks5 与裸 `ip:port` 列表，自动丢弃私网、回环、端口越界的脏行；同端口多协议时保留能力最强的那个。
* 出站按 `chain-auto`（tcp，全部代理）与 `chain-udp`（udp，仅 socks5）两个 urltest 组自动选优，`chain-udp` 在这批没有 socks5 时不生成。
* 写入前备份、临时文件原子替换、重启后两次状态复查，启动失败自动回滚上一份配置；内容没变化时跳过重启。
* 卸载时会一并清理 crontab 里的同步任务。

### v0.1.7 (2026-10-27)

* 整理 README：清除其余全部内容，只保留一键安装与 Changelog 两部分。

### v0.1.6 (2026-10-27)

* 清理仓库分支：关闭并删除 5 个 Dependabot 自动升级 PR 及其分支，仓库只保留 `main` 主分支。
* 彻底移除 `.github/dependabot.yml`（Dependabot 自动依赖更新是这些分支的来源），不再自动创建升级 PR/分支，依赖升级改为手动。

### v0.1.5 (2026-10-27)

* 依赖保险：编译命脉的三个上游个人仓库已 fork 到本账号并接入——`w243420707/xray-core`（替换 xray 内核）、`w243420707/sing-box_mod`（替换 sing-box 内核）、`w243420707/sing-vmess`（vmess 扩展，含 module 路径修正）。`go.mod` 两条 `replace` 与兜底 replace 全部指向 fork，`go.sum` 不再引用 wyx2685。
* 意义：即使上游 `wyx2685` 删库/停更，本仓库依赖链仍完全独立可编译。已在本地验证干净缓存从零下载零错误 + linux/amd64 全内核完整编译通过；CI 全平台构建作最终确认。

### v0.1.4 (2026-10-27)

* 一键安装改用上游原版脚本（`scripts/install.sh` + `V2bX.sh` + `initconfig.sh`），仅替换仓库地址为 `w243420707/v2bx_rev`，其余逻辑保持原版：安装路径 `/usr/local/V2bX/`、systemd/OpenRC 双支持、x86_64/aarch64/s390x 架构识别、安装后附带 `V2bX` 管理命令与首次配置生成向导。
* ARM 架构支持与原版完全一致：CI 构建矩阵（linux arm5/6/7、arm64、darwin arm64、android arm64、freebsd arm、windows arm7）未做任何改动，安装脚本从 Releases 拉取对应架构资产。

### v0.1.3 (2026-10-27)

* 恢复被过度清理的原有功能：还原 CodeQL 安全扫描工作流、Issue 模板，恢复 push/PR 自动构建触发（`master` / `dev_new` / `main` 分支），README 恢复 TODO、手动安装教程、使用教程链接与 Thanks 致谢。
* 保留必要修复：Release/Docker 工作流的 `permissions` 权限声明（缺失会导致资产上传与镜像推送失败）。

### v0.1.2 (2026-10-27)

* 新增 `scripts/install.sh` 一键安装/更新/卸载脚本：自动识别架构下载对应 Release 资产，安装为 systemd 服务，支持交互菜单与 `install/update/uninstall` 非交互参数。

### v0.1.1 (2026-10-27)

* 修复 CI 权限：Release 工作流补充 `contents: write`，Docker 工作流补充 `packages: write`，解决上传资产/推送镜像时报 `Resource not accessible by integration`。
* 发布触发精简：去掉 tag 推送触发，统一由「创建 Release」或手动触发，避免重复构建。
* 实测：多平台二进制构建 23/23 通过，v0.1.1 为第一个带资产的正式版。

### v0.1.0 (2026-10-27)

* 首次发布：基于上游 V2bX 源码整理，清理上游社区标识（徽章、群链接、赞助、星图）。
* 移除空子模块声明（`.gitmodules`），依赖走 Go Modules `replace` 远程拉取，编译不受影响。
* CI 精简：构建/发版改为手动触发或 tag/release 触发，移除 push 宽触发与 CodeQL 模板。
* 新增本仓库发布流程：tag 推送后自动构建多平台二进制与 Docker 镜像。
