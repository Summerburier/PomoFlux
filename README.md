# PomoFlux

[![Desktop builds](https://github.com/Summerburier/PomoFlux/actions/workflows/desktop.yml/badge.svg)](https://github.com/Summerburier/PomoFlux/actions/workflows/desktop.yml)

Flutter 与 Rust 驱动的桌面专注计时器，支持任务管理、Todoist 同步和专注统计。

Windows 下解压整个 PomoFlux 文件夹，双击 pomoflux.exe，保留旁边的 DLL 和 data 目录。默认跟随系统主题，字体优先使用系统 MiSans。底部导航依次为任务、统计、专注、氛围和设置。可点击标签或在页面内水平拖动切换。氛围页提供九种效果预览和明暗选择，设置页可调整界面字号。点击数字可以调整时长，点击任务名可以选择任务。应用未签名。

## 开始使用

- 点选任务卡片即可关联，再点一次切换到自由专注。左侧圆圈用于完成或重新打开任务。设置中可移除首次启动的四条本地示例。
- 番茄钟默认 25 分钟，短休息 5 分钟，每四轮完整倒计时可长休息 15 分钟。正计时不限时。方形停止键保存满 1 秒的记录，垃圾桶按钮经确认后放弃。计时结束不会修改任务状态。
- 右上角画中画按钮进入置顶迷你模式。
- 统计按本机时区拆分跨日记录，CSV 导出当前筛选结果。编辑时长将整条记录改为从开始时间起连续计算。统计分组中的多标签任务分别计入各标签。
- 设置中的 Todoist 可输入个人 API Token，保存在系统安全存储中。连接后每五分钟刷新，也可以点击标题栏的同步状态。远端任务的完成和重新打开会实际修改 Todoist。本地新增不会上传。断开时将清除缓存和待提交队列，保留历史。
- Windows 本地数据在 %LOCALAPPDATA%\PomoFlux\data.sqlite，备份前从托盘退出并复制整个数据目录。运行中约每 3 秒保存一次，检测到超过 5 秒的更新中断会暂停，异常退出后按上次保存点恢复。

## 管理项目

在任务页左侧右键单击或长按项目，可打开管理菜单。长名称在侧栏单行渐隐。本地项目可改名和删除。删除本地项目会一并移除其中的本地任务，专注记录和历史快照保留。项目由任务自动形成，新建本地任务时填写项目名即可。

无任务的 Todoist 项目会隐藏。Todoist 项目按远端 ID 区分，首次升级需联网同步一次。重命名会写回 Todoist。确认「从 Todoist 删除」后，将实际删除远端项目和其中的任务，并可能影响协作者及子项目。收件箱不可编辑，权限与网络错误会在界面提示。项目写入需要在线且待同步队列为空。项目管理操作已做隔离测试，未在用户真实项目上执行删除。

## 自动构建

推送到 main 或提交指向 main 的拉取请求时，三个平台分别测试、编译、校验随包 Rust 库，并上传 14 天保留的构建产物（Workflow Artifacts）。推送 `v*` 版本标签（或在 [Desktop builds](https://github.com/Summerburier/PomoFlux/actions/workflows/desktop.yml) 手动触发时填写 `release_tag`，如 `v0.8.0`）时，会自动生成各平台安装包与 `SHA256SUMS.txt`，直接发布到仓库 **GitHub Releases**。

| 平台 | 分发产物 | 安装与启动方式 |
| --- | --- | --- |
| Windows x64 | `PomoFlux-Windows-x64-Setup.exe` / `PomoFlux-Windows-x64-Portable.zip` | 推荐使用单文件安装包 `Setup.exe` 直接安装；便携版需完整解压后保留 DLL 与 `data` 目录并运行 `pomoflux.exe` |
| macOS | `PomoFlux-macOS.dmg` | 打开镜像后将 `PomoFlux.app` 拖入 `Applications`，未进行 Developer ID 签名和公证，首次运行若被拦截可执行 `xattr -dr com.apple.quarantine /Applications/PomoFlux.app` |
| Linux x64 | `PomoFlux-Linux-x64.deb` / `PomoFlux-Linux-x64.tar.gz` | Ubuntu / Debian 推荐执行 `sudo apt install ./PomoFlux-Linux-x64.deb` 自动补齐依赖并注册桌面图标；便携包解压后执行 `./pomoflux`，建议使用 Ubuntu 22.04 及以上桌面环境 |

macOS 在应用沙箱的 Library/Application Support/PomoFlux 下保存数据。Linux 使用 $XDG_DATA_HOME/PomoFlux，默认路径为 ~/.local/share/PomoFlux。Linux 的凭据存储依赖桌面 Secret Service，托盘依赖 AppIndicator 支持，运行时需系统已安装 `libgtk-3-0`、`libayatana-appindicator3-1`、`libsecret-1-0`、`libjsoncpp25`、`libnotify4` 等桌面运行库（Rust 网络层已使用 `rustls`，不依赖系统 OpenSSL）。

## 本地构建

使用 Flutter 3.41.1 和 Rust stable，在各自目标系统上执行构建。Windows 需要 Visual Studio C++ 桌面组件和开发人员模式。macOS 需要 Xcode、CocoaPods，并执行 `rustup target add aarch64-apple-darwin x86_64-apple-darwin`。Linux 的系统依赖见 [工作流](.github/workflows/desktop.yml)。

```sh
flutter pub get --enforce-lockfile
dart analyze lib test
cargo test --locked --release --manifest-path rust/Cargo.toml
flutter test --no-pub
# 按当前系统选择一条命令
flutter build windows --release --no-pub
flutter build macos --release --no-pub
flutter build linux --release --no-pub
```

Windows 和 Linux 通过 CMake 构建原生库，macOS 在 Xcode 嵌入阶段按目标架构构建并合并 Rust 库。CI 仅执行本地测试，不需要 Todoist 令牌。

## 实现边界

Flutter Material 3、自绘计时盘和统计图，Dart FFI 传输 JSON。Rust 管理计时、SQLite 状态快照和 Todoist 网络访问，Dart 负责统计聚合及界面状态。项目暂未使用 Riverpod、flutter_rust_bridge 或分表迁移。大规模历史的性能尚未验证。

Todoist 使用 https://developer.todoist.com/api/v1/ 。读取活动任务及相关项目和分区，保留已缓存任务的完成状态，未导入完整已完成列表。已在真实账户上通过 Rust DLL 与隔离数据库验证普通任务的新建拉取、改名拉取、双向完成和重开、远端删除。重复任务、删除冲突、限流与重试需进一步测试。通知依赖 Windows 设置。尚无自定义统计时区或安装向导。


## 真实账户复测

在包含 dist/PomoFlux 的工作目录中使用装有 requests 的 Python 运行 python tools/todoist_live.py。脚本交互读取 Token，在临时数据库中加载发布包的 Rust 核心，创建一条独立测试任务并在 finally 中尝试删除。仅用于明确授权的真实账户测试。网络中断时请查看 Todoist 中是否有名称以 PomoFlux sync check 开头的残留项。不要将令牌写入源码。
