<div align="center">
  <img src="macos/Runner/Assets.xcassets/AppIcon.appiconset/app_icon_128.png" width="84" height="84" alt="PomoFlux" />
  <h1>PomoFlux</h1>
  <p>Flutter 与 Rust 驱动的跨平台桌面专注计时器，集番茄计时、任务管理、Todoist 同步与专注统计于一体。</p>

  <p>
    <a href="https://github.com/Summerburier/PomoFlux/actions/workflows/desktop.yml">
      <img src="https://github.com/Summerburier/PomoFlux/actions/workflows/desktop.yml/badge.svg" alt="Desktop builds" />
    </a>
    <a href="https://github.com/Summerburier/PomoFlux/releases/latest">
      <img src="https://img.shields.io/github/v/release/Summerburier/PomoFlux?display_name=tag&label=Release" alt="Latest Release" />
    </a>
    <img src="https://img.shields.io/badge/Platform-Windows%20%C2%B7%20macOS%20%C2%B7%20Linux-4a78e6" alt="Platform: Windows, macOS, Linux" />
  </p>

  <p>
    <a href="#核心特性">核心特性</a> ·
    <a href="#下载与安装">下载与安装</a> ·
    <a href="#使用指南">使用指南</a> ·
    <a href="#数据存储与备份">数据与备份</a> ·
    <a href="#从源码构建与发布">从源码构建</a>
  </p>
</div>

---

## 核心特性

- **双模专注计时与置顶迷你窗**：默认提供 25 分钟番茄专注、5 分钟短休息与每四轮 15 分钟长休息，同时支持不限时的正计时模式；右上角画中画按钮可切换至置顶迷你窗。运行中约每 3 秒持久化一次进度，休眠或超过 5 秒卡顿自动暂停，异常退出后可按上次保存点恢复。
- **9 种实时视觉氛围与自适应排版**：内置**流沙、极光、月晕、脉冲、星尘、萤火、潮汐、星轨、极简**九种动效，支持深浅色跟随系统或独立明暗切换，优先加载系统 `MiSans` 字体并支持 `85%`–`125%` 界面字号实时缩放。
- **本地任务与项目侧栏管理**：支持任务检索、按项目/日期筛选与左侧栏右键/长按管理项目；提供开箱即用的四条本地示例任务（可在设置中一键清理）。
- **Todoist 双向同步**：支持接入 Todoist 个人 API Token（[API v1](https://developer.todoist.com/api/v1/)），Token 保存在系统安全凭据存储中；连接后每 5 分钟自动同步或点击标题栏同步状态手动触发，支持远端任务完成/重开与项目改名/删除同步，并自动隐藏无任务的远端空项目。
- **精细化专注统计与 CSV 导出**：按本机时区精确拆分跨日有效专注片段（自动剔除暂停间隙），提供趋势、每日次数、时段热力与星期分布图表、单条记录时长编辑及当前筛选结果 CSV 导出。
- **原生轻量架构**：界面基于 Flutter 桌面端自绘与 Material 3 质感交互，核心状态机、SQLite 持久化与 `rustls` 网络请求由 Rust FFI 驱动，本地离线功能开箱可用。

## 下载与安装

前往 [**GitHub Releases**](https://github.com/Summerburier/PomoFlux/releases/latest) 下载对应系统的安装包，所有发布产物均附带 `SHA256SUMS.txt` 校验文件。

| 平台 | 推荐安装包 | 便携版 / 归档 | 适用说明 |
| --- | --- | --- | --- |
| **Windows x64** | `PomoFlux-Windows-x64-Setup.exe` | `PomoFlux-Windows-x64-Portable.zip` | 兼容 x64 与支持 x64 模拟的 ARM64 Windows |
| **macOS** | `PomoFlux-macOS.dmg` | — | Universal 通用包（原生支持 Apple Silicon 与 Intel） |
| **Linux x64** | `PomoFlux-Linux-x64.deb` | `PomoFlux-Linux-x64.tar.gz` | 基于 Ubuntu 22.04 构建，适配主流 Debian/Ubuntu 桌面 |

### 各平台首次启动说明

- **Windows**：
  - **推荐安装版**：直接双击运行 `PomoFlux-Windows-x64-Setup.exe`，按向导完成安装（默认免管理员权限安装，并自动保留旧版数据）。
  - **便携版**：完整解压 `PomoFlux-Windows-x64-Portable.zip` 后运行 `pomoflux.exe`（请勿将 `.exe` 单独移出，需保留同目录 `.dll` 与 `data/` 文件夹）。
  - 当前安装包未购买商业代码签名，若触发 Windows SmartScreen 拦截提示，点击 **「更多信息」→「仍要运行」** 即可。
- **macOS**：
  - 打开 `PomoFlux-macOS.dmg`，将 `PomoFlux.app` 拖入 `Applications` 目录。
  - 当前应用仅做临时签名（未经过 Apple Developer ID 签名与公证），首次打开若被系统拦截，请在终端执行放行命令：
    ```sh
    xattr -dr com.apple.quarantine /Applications/PomoFlux.app
    ```
- **Linux**：
  - **Ubuntu / Debian 系（推荐）**：直接通过包管理器安装，会自动补齐 GTK、系统托盘与凭据存储等依赖并注册桌面快捷方式：
    ```sh
    sudo apt install ./PomoFlux-Linux-x64.deb
    ```
  - **便携压缩包**：解压 `PomoFlux-Linux-x64.tar.gz` 后执行 `./pomoflux`。需宿主机具备桌面环境及 `libgtk-3-0`（或 `libgtk-3-0t64`）、`libayatana-appindicator3-1`、`libsecret-1-0`、`libnotify4` 运行库（已随包内置 `libjsoncpp`，且 Rust 网络层使用 `rustls`，不依赖系统 OpenSSL）；凭据持久化依赖 Secret Service（如 `gnome-keyring`）。

## 使用指南

- **页面切换**：底部导航栏依次为**任务、统计、专注、氛围、设置**，支持点击标签或在页面区域水平滑动切换。
- **开始专注**：点击任务卡片即可关联当前专注目标，再次点击取消关联并进入自由专注；在专注页点击计时数字可快速调整时长，点击任务标题可直接切换任务。
- **记录结算**：停止键会保存满 **1 秒** 的有效记录；垃圾桶按钮经确认后放弃当前计时。计时结束不会自动勾选任务完成，可在任务列表左侧圆圈手动完成或重开。
- **项目管理**：在任务页左侧栏右键单击或长按项目名称即可重命名或删除（长名称自动单行渐隐）。
  - 删除本地项目会一并清理其中的本地任务，已记录的专注历史与快照完整保留；
  - 对 Todoist 项目执行改名或「从 Todoist 删除」会同步修改远端，其中收件箱不可编辑，且写入操作要求在线且待同步队列为空。
- **Todoist 范围说明**：远端拉取活动任务、关联项目与分区（不导入完整已完成列表）；本地新建任务不会上传至 Todoist；断开连接时会清空远端缓存与待同步队列，本地专注历史不受影响。

## 数据存储与备份

应用所有本地任务、设置与专注记录均保存在单文件 SQLite 数据库 `data.sqlite` 中：

| 平台 | 数据目录路径 |
| --- | --- |
| **Windows** | `%LOCALAPPDATA%\PomoFlux\data.sqlite` |
| **macOS** | `~/Library/Containers/<BundleID>/Data/Library/Application Support/PomoFlux/data.sqlite`（应用沙箱目录） |
| **Linux** | `$XDG_DATA_HOME/PomoFlux/data.sqlite`（默认 `~/.local/share/PomoFlux/data.sqlite`） |

> 建议备份或迁移数据前，先从系统托盘退出 PomoFlux，再复制整个 `PomoFlux` 数据目录。

## 从源码构建与发布

### 环境要求

- **通用**：Flutter `3.41.1`（stable）、Rust `stable` 工具链
- **Windows**：Visual Studio C++ 桌面开发组件（MSVC），并开启 Windows 开发人员模式
- **macOS**：Xcode、CocoaPods，并安装双架构 Rust 目标：
  ```sh
  rustup target add aarch64-apple-darwin x86_64-apple-darwin
  ```
- **Linux**：参考 [Desktop builds 工作流](.github/workflows/desktop.yml) 安装 `clang`、`cmake`、`ninja-build`、`pkg-config`、`libgtk-3-dev`、`libsecret-1-dev`、`libjsoncpp-dev`、`libnotify-dev`、`libayatana-appindicator3-dev`

### 测试与构建

```sh
flutter pub get --enforce-lockfile
dart analyze lib test
cargo test --locked --release --manifest-path rust/Cargo.toml
flutter test --no-pub

# 按当前平台执行对应 Release 构建
flutter build windows --release --no-pub
flutter build macos --release --no-pub
flutter build linux --release --no-pub
```

### 自动打包与发布流程

- **触发方式**：仅在推送 `v*` 格式标签或于 GitHub Actions 手动运行 `Desktop builds` 时触发编译（日常向 `main` 提交代码或 PR 不会自动跑构建）。
- **构建与发布**：流水线会完成三端测试与核心隔离库校验（`tools/check_core.py`），并自动构建 Windows Inno Setup 安装包与便携包、macOS `.dmg`、Linux `.deb` 与 `.tar.gz`；在 `v*` 标签或填写了 `release_tag` 的手动触发下，会生成 `SHA256SUMS.txt` 并发布至 **GitHub Releases**：
  ```sh
  git tag v0.8.0
  git push origin v0.8.0
  ```

### 技术栈概览

- **UI 与统计渲染**：Flutter 桌面端 + CustomPainter 自绘计时盘、动效引擎与统计图表
- **核心引擎**：Rust（`pomoflux_core`，通过 Dart FFI 交换 JSON），集成 `rusqlite`（SQLite WAL 持久化）与 `reqwest`（`rustls-tls` 访问 Todoist API v1）
