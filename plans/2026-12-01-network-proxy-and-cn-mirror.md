# 2026-12-01 网络环境探测、代理透传、国内镜像与低速熔断计划

## 背景与问题

2026-12-01 外部用户实际装机反馈：软件下载过程经常卡顿 2–3 小时（最终能装完），且用户浏览器测试 VPN/节点均正常。排查源码确认 4 个叠加根因：

1. `winget` 默认使用系统服务 Delivery Optimization（`DoSvc`）下载，且 `ProxyCommandLineOptions` 默认禁用；当用户梯子仅开系统代理、未开 TUN 模式时，`winget` 绕过代理直接裸连海外源（如 GitHub、python.org、nodejs.org）。
2. `Invoke-WingetAction` 无任何停滞或低速熔断逻辑，低速滴流时不会失败、不会回退，导致单包卡顿数小时。
3. 直链安装（ChatGPT、CC Switch）、自举脚本、桌面端和全部 `fallback` 均指向 `github.com` / `raw.githubusercontent.com`，且下载器仅有 120s 空闲读超时，无持续低速熔断，无国内镜像候选，`.NET Framework 4.x` 默认不读取 `HTTP_PROXY` 环境变量。
4. 桌面端与命令行均无网络模式与代理状态可见性及切换入口。

## 目标与方案

### 1. 网络探测与代理透传
- 自动识别显式 `-Proxy`、`HTTP_PROXY`/`HTTPS_PROXY` 环境变量、Windows `HKCU\...\Internet Settings` 系统代理（支持 `http=...;https=...` 解析），并通过快速 TCP 探活过滤已关闭的残留代理配置。
- UAC 提权时向子进程透传 `-NetworkMode` 与 `-Proxy`。
- 所有 HTTP 请求统一使用代理感知构造器；管理员模式下检测到可用代理时，按需执行 `winget settings --enable ProxyCommandLineOptions` 并传入 `--proxy <url>`（旧版不支持时自动降级并由熔断兜底）。

### 2. 自动换源与国内镜像（零自建依赖）
- 支持 `-NetworkMode auto|direct|mirror`（默认 `auto`）：
  - `auto` 模式快速探活 `github.com`（带检测到的代理）；若通畅且延迟正常走主来源，否则自动切国内源。
  - `manifest/apps.json` 为 `git`、`nodejs`、`python` 声明 `cnMirror`（`npmmirror.com` 镜像，Node 严格过滤稳定版、Python 保持 `minimumVersion` 门禁），为 `vscode` 声明微软 PRSS 直链（绕过 `winget` DO）。
  - GitHub 资产下载支持多候选镜像前缀回退（`manifest/apps.json` 中 `network.githubMirrors` 维护默认候选列表，环回地址 `127.0.0.1`/`localhost` 跳过代理与镜像）。
  - `bootstrap-assets` 回退包支持 `fallback.sha256` 校验，`scripts/Update-BootstrapAssets.ps1` 自动同步写入 SHA256，防止公共镜像篡改或损坏。

### 3. 低速 / 停滞熔断与实时速度
- `Invoke-WingetAction`：下载阶段（未进入静默安装前）检测进度停滞（90s 无进展）或持续低速（连续 45s `< 50 KB/s`），立即终止进程并快速切换国内镜像/回退源。
- `Invoke-DownloadFile` / `Invoke-BootstrapDownloadFile`：连接超时 15s、读写超时 30s、持续低速（30s `< 50 KB/s`）自动中止并切下一个候选源；进度条显示实时下载速率。

### 4. Tauri 桌面端（0.2.4）
- `DesktopWorker.ps1`：`describe` 返回初始网络/代理探测结果；新增 `network-check` 模式；执行计划支持 `options.networkMode` / `options.proxy` 并广播 `network-status` 事件；扩展包下载复用共享下载内核。
- `desktop/src-tauri/src/main.rs`：支持 `--network-mode`、`--proxy` 启动参数，新增 `check_network` 命令。
- `desktop/src/`：软件与配置页增加紧凑网络状态条，支持切换「自动检测 / 国内镜像 / 直连优先」、可选代理地址和一键重新检测网络。

## 验证清单
- `desktop/npm test`
- `scripts/Test-Bootstrap.ps1`
- `scripts/Test-BootstrapDownloads.ps1`（含新增低速熔断、SHA256 校验、代理/镜像解析断言）
- `scripts/Test-Python.ps1`
- `scripts/Test-Desktop.ps1`（含打包后二进制 smoke test）
- `scripts/Test-DesktopComponents.ps1`
- `scripts/Build-Desktop.ps1` 本地构建 `IndieArkSetup-0.2.4.exe`
- `bootstrap.cmd -DryRun -SkipCcSwitch -Only git,nodejs` 演练验证
