# PomoFlux · Windows x64 0.8

解压整个 PomoFlux 文件夹，双击 pomoflux.exe，保留旁边的 DLL 和 data 目录。默认跟随系统主题，字体优先使用系统 MiSans。底部导航依次为任务、统计、专注、氛围和设置。可点击标签或在页面内水平拖动切换。氛围页提供九种效果预览和明暗选择，设置页可调整界面字号。点击数字可以调整时长，点击任务名可以选择任务。应用未签名。

## 开始使用

- 点选任务卡片即可关联，再点一次切换到自由专注。左侧圆圈用于完成或重新打开任务。设置中可移除首次启动的四条本地示例。
- 番茄钟默认 25 分钟，短休息 5 分钟，每四轮完整倒计时可长休息 15 分钟。正计时不限时。方形停止键保存满 1 秒的记录，垃圾桶按钮经确认后放弃。计时结束不会修改任务状态。
- 右上角画中画按钮进入置顶迷你模式。
- 统计按本机时区拆分跨日记录，CSV 导出当前筛选结果。编辑时长将整条记录改为从开始时间起连续计算。统计分组中的多标签任务分别计入各标签。
- 设置中的 Todoist 可输入个人 API Token，保存在系统安全存储中。连接后每五分钟刷新，也可以点击标题栏的同步状态。远端任务的完成和重新打开会实际修改 Todoist。本地新增不会上传。断开时将清除缓存和待提交队列，保留历史。
- 本地数据在 %LOCALAPPDATA%\PomoFlux\data.sqlite，备份前从托盘退出并复制整个数据目录。运行中约每 3 秒保存一次，检测到超过 5 秒的更新中断会暂停，异常退出后按上次保存点恢复。

## 管理项目

在任务页左侧右键单击或长按项目，可打开管理菜单。长名称在侧栏单行渐隐。本地项目可改名和删除。删除本地项目会一并移除其中的本地任务，专注记录和历史快照保留。项目由任务自动形成，新建本地任务时填写项目名即可。

无任务的 Todoist 项目会隐藏。Todoist 项目按远端 ID 区分，首次升级需联网同步一次。重命名会写回 Todoist。确认「从 Todoist 删除」后，将实际删除远端项目和其中的任务，并可能影响协作者及子项目。收件箱不可编辑，权限与网络错误会在界面提示。项目写入需要在线且待同步队列为空。项目管理操作已做隔离测试，未在用户真实项目上执行删除。

## 构建

本机使用 Flutter 3.41.1、Rust stable x86_64-pc-windows-msvc、Visual Studio C++ 桌面组件。启用 Windows 开发人员模式以支持插件链接。

```powershell
flutter pub get
cargo test --release --manifest-path rust/Cargo.toml
flutter test
flutter build windows --release
```

CMake 自动编译并打包 Rust DLL。构建产物在 build/windows/x64/runner/Release。便携分发时附带 Visual C++ 运行库或在目标机安装对应的 x64 运行库。

## 实现边界

Flutter Material 3、自绘计时盘和统计图，Dart FFI 传输 JSON。Rust 管理计时、SQLite 状态快照和 Todoist 网络访问，Dart 负责统计聚合及界面状态。项目暂未使用 Riverpod、flutter_rust_bridge 或分表迁移。大规模历史的性能尚未验证。

Todoist 使用 https://developer.todoist.com/api/v1/ 。读取活动任务及相关项目和分区，保留已缓存任务的完成状态，未导入完整已完成列表。已在真实账户上通过 Rust DLL 与隔离数据库验证普通任务的新建拉取、改名拉取、双向完成和重开、远端删除。重复任务、删除冲突、限流与重试需进一步测试。通知依赖 Windows 设置。尚无自定义统计时区或安装向导。


## 真实账户复测

在包含 dist/PomoFlux 的工作目录中使用装有 requests 的 Python 运行 python tools/todoist_live.py。脚本交互读取 Token，在临时数据库中加载发布包的 Rust 核心，创建一条独立测试任务并在 finally 中尝试删除。仅用于明确授权的真实账户测试。网络中断时请查看 Todoist 中是否有名称以 PomoFlux sync check 开头的残留项。不要将令牌写入源码。
