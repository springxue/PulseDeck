# PulseDeck · 真实毛玻璃桌面性能仪

> 一个原生 macOS 桌面小组件：用真正的 behind-window 毛玻璃材质实时模糊窗口后面的桌面与其它应用，再覆上一层克制的钴蓝釉色，查看 CPU、内存、硬盘、实时网络上下行，以及当前最耗资源的应用。

![PulseDeck 实机截图：窗口后方是当前工作桌面](docs/preview.png)

> 上图是 v1.3.0 从真实显示器截取的原生像素，不是离屏合成或壁纸模拟。数据为运行时真实采样。

![PulseDeck 在鲜明测试色卡上的透景效果](docs/frosted-color-test.png)

> 同一份程序、同一套材质，仅在窗口后方临时放了一张高饱和测试色卡：卡片会跟着背后的颜色染上暖橙、粉紫、青绿等环境光，模糊后的明暗轮廓也会透出来。**真实桌面截图中的颜色由你当时的壁纸和窗口决定，没有内置的固定背景图。**

## 功能

- **真·毛玻璃（v1.2.0 重做）**：彻底移除了 v1.1 的固定极光背景绘制。窗口完全透明，底层使用 macOS 原生 `NSVisualEffectView(material: .hudWindow, blendingMode: .behindWindow, state: .active)` 持续采样并模糊窗口后面的真实桌面内容（壁纸、浏览器、文档或其它窗口）。在彩色背景上能看到颜色与明暗透进玻璃；在白色窗口上则更接近清透的雾面蓝紫。边缘高光、圆角遮罩与半透明卡片叠加均为原生合成。
- **实时网速（v1.3.0 新增）**：顶部摘要下方新增一条独立的毛玻璃「网络」状态条，青蓝色向下箭头显示 **下行**，粉紫色向上箭头显示 **上行**；数值以 `B/s` 自动进位到 `KB/s`、`MB/s`、`GB/s`，约每秒刷新，暂停更新时一起冻结。默认跟随承载主要 IPv4 路由的网卡（本机为 `en0`）。
- **处理器**：整机 CPU 占用率、Apple Silicon 芯片名、渐变迷你走势；点击「CPU」排序可同时观察各应用占用。
- **核心脉搏**：每个核心独立环形仪表。本机 M3 Pro 的 5 个性能核（P1–P5，青色）与 6 个能效核（E1–E6，淡紫）分组显示，其它核心数自动换行适配。
- **内存**：总占用率、已用/总量/可用、渐变进度条；「内存构成」细分应用内存、联动内存、压缩内存，以及交换空间占用。
- **存储**：系统卷容量环形仪表、已用/总量/可用空间，以及实时读取/写入速率（由 IOKit 磁盘字节计数器差分并平滑得到）。
- **CPU 活动**：最近 30 秒的逐秒柱状走势、平均值、当前值和峰值，纵轴会随峰值自动缩放。
- **高耗应用**：合并同一应用的多个辅助进程后给出 Top 3，可切换「综合 / CPU / 内存」排序；每行有单独的正常退出按钮。
- **一键关闭**：向当前榜单前 3 个应用发送正常退出请求；带冷却与重复点击保护，并显示「已发送 / 退出中 / 退出失败」等即时反馈。
- **原生悬浮小组件**：无边框、透明圆角、跨桌面显示、可拖动并记忆位置。菜单栏波形图标实时显示 `CPU% · 内存%`，悬停小组件可暂停、置顶或隐藏。
- **完全本地、无第三方依赖**：不联网、不上传数据、不读取应用内容；只使用 macOS 自带框架。

## 立即使用

打包好的应用在 [dist/PulseDeck.app](dist/PulseDeck.app)，也可使用压缩包 [dist/PulseDeck-1.3.0.zip](dist/PulseDeck-1.3.0.zip)。

```bash
# 在项目目录中启动（-g 表示不抢当前前台焦点）
open -g dist/PulseDeck.app
```

也可以双击 `dist/PulseDeck.app`。应用为菜单栏常驻（不占 Dock），首次打开会在当前鼠标所在屏幕的右上角显示。要安装到「应用程序」，把 `PulseDeck.app` 拖入 `/Applications` 即可。

> 本应用使用本机临时签名（ad-hoc）。在本机直接构建、打开没有问题；如果拷贝到另一台 Mac 被 Gatekeeper 拦截，请右键选择「打开」，或在源码目录重新执行构建脚本。

### 操作方式

| 操作 | 效果 |
| --- | --- |
| 按住卡片空白处拖动 | 移动小组件，松手后自动保存位置 |
| 鼠标移到小组件上，右上角出现工具条 | 暂停/继续、置顶/取消置顶、隐藏 |
| 右键点击小组件 | 快速暂停、置顶、隐藏、退出 |
| 点击「高耗应用」的 **综合 / CPU / 内存** | 切换 Top 3 排名依据 |
| 点击 **一键关闭** | 正常退出当前榜单里的前 3 个应用 |
| 点击某行右侧的电源按钮 | 只正常退出这一个应用 |
| 点击菜单栏波形图标 | 显示完整菜单：显示/隐藏、置顶、暂停、更新频率（1/2/5 秒）、重置位置、退出 |

## 「最耗资源应用」的计算口径

数据来自 Darwin 的 `libproc`：`proc_listpids` + `proc_pidpath` 找到进程，`proc_pid_rusage(RUSAGE_INFO_V4)` 读取累计 CPU 时间与物理内存足迹（`ri_phys_footprint`）。

1. **助手进程归并到主应用**：例如路径在 `Microsoft Edge.app/Contents/Frameworks/…/Helper.app` 下的标签页渲染进程，会计入 `Microsoft Edge.app`；Chrome、Electron 类应用同样处理。一个应用可拥有多个主实例（例如打开了多个 Edge 实例），会分别记录并合并展示。
2. **只列普通用户应用**：只保留 `NSRunningApplication.activationPolicy == .regular` 的非系统应用，并排除 PulseDeck 自身。系统守护进程、内核任务、输入法、无界面的后台服务，以及当前账户无权读取的进程不会出现。因此整机 CPU 可能高于所有上榜应用之和（例如 WindowServer 等系统任务不在榜单里）。
3. **CPU%**：每秒累计 CPU 时间的增量 ÷ 墙钟时间，满一个逻辑核心记为 100%，多核任务可超过 100%。刚启动的新进程从下一个采样周期开始统计 CPU，避免把整个生命周期均值误当作瞬时值。
4. **内存**：应用本人及全部助手进程的 `phys_footprint` 之和。共享页可能被重复计入，所以它是「应用组资源足迹」，可能与活动监视器逐进程显示的数值或整机已用内存口径略有差异。
5. **综合分** `= CPU% + 内存(GiB) × 8`。1 GiB 内存约等于一个满载核心的 8 个 CPU 百分点；这样既不会只挑出吃内存的浏览器，也能让多核计算型应用上榜。想只看单项时点击 CPU 或内存排序即可。

采样频率改变时历史与基线会重置；暂停期间榜单不再更新。

## 一键关闭的安全边界

- **正常退出，不强制杀进程**：调用 `NSRunningApplication.terminate()`，等价于向应用发送系统的「退出」请求。应用有机会自动保存，或弹出自己的保存确认框。
- **只操作普通用户应用**：排除 PulseDeck、`/System`、`/usr`、`/bin`、`/sbin` 等系统路径及非 `.regular` 的进程。发送前会再次验证 PID 对应的 Bundle ID、路径与激活策略，防止列表过期或 PID 复用造成误伤。
- **软件层面的防连点**：发送后按钮进入冷却，正在等待退出的条目显示沙漏；同一进程不会被重复请求。超过等待窗口仍未退出的应用不会自动升级为强杀。
- **macOS 首次授权**：从其它应用发送退出 Apple Event 属于 macOS 的「自动化」权限范围。第一次点击时系统会询问是否允许 PulseDeck 控制对应应用，请选择「允许」。如果首次批量选择三个应用，系统可能逐个询问。拒绝授权或应用拒绝退出时，应用会保持运行；可在「系统设置 → 隐私与安全性 → 自动化」中调整。
- **未保存内容**：若应用弹出保存提示，请在应用自己的对话框中处理，直到它真正退出。PulseDeck 不会替你选择丢弃更改。
- **测试范围**：自动化测试只在隔离的、自建的测试应用上验证了应用识别、身份校验、请求冷却与反馈；没有在真实工作应用上实际执行退出，避免打断你的工作。在本自动化会话中系统锁屏/未授予自动化权限，因此真实应用的最终退出需要你在首次授权后确认。

## 网速口径

- 先用 SystemConfiguration 的 `State:/Network/Global/IPv4 → PrimaryInterface` 找出当前主网卡，再从路由表的 `NET_RT_IFLIST2` 消息里读取该接口 `if_data64` 的 64 位 `ifi_ibytes`（下行累计字节）与 `ifi_obytes`（上行累计字节）。
- 每秒对两个方向分别取增量 ÷ 实际耗时，再做 `72% 新值 + 28% 上次值` 的轻量指数平滑：既跟得上突发流量，又避免数字每秒乱跳。首次采样、切换主网卡或重连只建立新基线，不会把旧接口的历史累计误算成瞬时速度。
- **下行** = 网卡接收速率，**上行** = 网卡发送速率；单位采用十进制（1 KB/s = 1000 B/s）。计数只取主接口，不再叠加回环 `lo0`、AirDrop/无线直连或 VPN 隧道接口，避免双重计算。VPN/代理流量以实际离开或进入主网卡的数据为准。
- 若当前没有主 IPv4 路由或接口暂时不可读，两条速度会显示 `0 KB/s`，恢复联网后自动重新测量。`--telemetry` 的文本与 JSON 中也会同时给出接口名、实时速率和本次开机以来的累计收发字节数。

## 数据来源

| 指标 | 系统接口 | 说明 |
| --- | --- | --- |
| CPU 整机 / 每核 | `host_processor_info(PROCESSOR_CPU_LOAD_INFO)` | 两次采样 tick 差分；P/E 核数量来自 `hw.perflevel0/1` |
| 内存占用 / 构成 | `host_statistics64(HOST_VM_INFO64)`、`sysctl vm.swapusage` | Activity Monitor 风格：已用 = 应用 + 联动 + 压缩；内存采用 1024 进制 |
| 存储容量 | `statfs("/")`、`URLResourceKeys` | 十进制单位，和 Finder/硬盘厂商标称一致 |
| 磁盘读写速率 | IOKit `IOBlockStorageDriver` 的 `Bytes (Read/Write)` | 选取累计吞吐最大的物理驱动做差分，指数平滑，约 1 秒粒度 |
| 网络下行 / 上行 | SystemConfiguration 主接口、`sysctl NET_RT_IFLIST2`、`if_data64` | 读取主接口 64 位收发字节计数器，按实际间隔差分并平滑 |
| 应用 CPU / 内存 | `libproc` 的 `proc_pid_rusage` | 助手进程归并，按应用聚合 |

单位差异是有意为之：内存显示 `18 GB`（18 × 1024³ 字节，符合 macOS 对内存的标法）；硬盘显示 `995 GB`（十进制十亿字节，符合 Finder 标法）。

## 从源码构建

环境要求：macOS 14 或更新版本、Xcode Command Line Tools（Swift 5.9+ 语法，实际在 Swift 6.4.4 工具链测试）。不需要 Xcode 工程，也不需要 CocoaPods/npm。

```bash
cd PulseDeck
./scripts/build.sh
```

脚本会：

1. 自动挑选本机可用的 macOS SDK（兼容 CLT 中 SDK 比 swiftc 新的情况，也可用 `PULSEDECK_SDK=/path/to/MacOSX.sdk` 指定）。
2. 用 `swiftc -O` 编译 `Sources/*.swift`，产出通用原生可执行文件（面向当前架构的 macOS 14+）。
3. 组装 `.app` 包、复制图标与 `Info.plist`，做本机 ad-hoc 签名。
4. 输出 `dist/PulseDeck.app` 以及 `dist/PulseDeck-1.3.0.zip`。

重新绘制应用图标（需要 Pillow、numpy 和 `iconutil`）：

```bash
python3 scripts/make_icon.py
```

## 命令行诊断

应用包内同一个可执行文件也可在不打开窗口的情况下采样，便于核对读数：

```bash
BIN="dist/PulseDeck.app/Contents/MacOS/PulseDeck"

# 人类可读：硬件、逐核 CPU、内存构成、磁盘读写、网络上下行、Top 5 高耗应用
"$BIN" --telemetry --count 3 --interval 1

# JSON，便于接入脚本或监控
"$BIN" --telemetry --count 1 --json

# 启动选项
"$BIN" --help
```

## 项目结构

```
PulseDeck/
├── Sources/
│   ├── PulseDeckMain.swift      程序入口与命令行分流
│   ├── AppDelegate.swift        NSPanel、菜单栏状态项、窗口位置/菜单事件
│   ├── Models.swift             快照模型、核心类型与单位格式化
│   ├── SystemMetrics.swift      CPU、内存、磁盘容量与 IOKit 吞吐采集
│   ├── NetworkMetrics.swift    主接口定位、64 位收发计数器解析、网速差分与平滑
│   ├── ProcessMetrics.swift     libproc 应用聚合与排序
│   ├── SystemMonitor.swift      后台串行采样队列、30 秒历史、图标缓存
│   ├── AppQuitController.swift  正常退出、身份校验、冷却与反馈
│   ├── FrostedGlass.swift       原生 behind-window 毛玻璃容器、透明圆角遮罩、钴蓝釉色
│   ├── Theme.swift              钴蓝配色、半透明玻璃卡片、迷你走势
│   ├── HeroCards.swift          CPU / 内存主卡片
│   ├── ResourceAppsCard.swift   高耗应用 Top 3、排序切换、关闭按钮
│   ├── CoreCards.swift          每核环形负载仪表
│   ├── StorageCards.swift       内存构成、磁盘容量环与读写速度
│   ├── CPUHistoryCard.swift     自适应纵轴的 CPU 活动柱状图
│   ├── NetworkSpeedCard.swift   网络上下行毛玻璃状态条
│   ├── WidgetView.swift         布局、悬停工具条、菜单与设置
│   └── Diagnostics.swift        --telemetry / --help 文本与 JSON
├── Resources/
│   ├── Info.plist               应用元数据、自动化权限说明
│   └── AppIcon.icns             多尺寸图标
├── scripts/
│   ├── build.sh                 编译、打包、签名
│   └── make_icon.py             图标生成
├── docs/
│   ├── preview.png              当前真实桌面上的原生截图
│   └── frosted-color-test.png   高饱和测试色卡上的透景演示
├── dist/                        可直接运行的 .app 与 zip
└── README.md
```

## 已知边界

- 这是一个独立的原生悬浮桌面面板，不是 WidgetKit 扩展，所以不会出现在 macOS 通知中心的小组件图库中；它始终以自己的玻璃面板形态显示在桌面上。
- 毛玻璃采样的是**窗口正后方实际可见的合成画面**：如果背后是纯白网页，透出的主要是雾面亮度差，颜色偏清透蓝紫；如果背后是彩色壁纸或图片，暖色、冷色与模糊后的明暗块会明显染进卡片。系统会在背景切换后短暂过渡再稳定。没有固定的背景图片或远景形状。
- 网速按主 IPv4 路由所在网卡统计，单位是字节每秒（B/s，界面自动显示 KB/s、MB/s、GB/s），不是运营商宣传的比特每秒（Mbps）；8 Mbps ≈ 1 MB/s。纯 IPv6 或无主 IPv4 路由的网络环境不会据此统计。
- `phys_footprint` 聚合是资源占用估算，不是内核对共享页的精确去重统计。
- 正常退出依赖应用响应系统退出事件；无响应、拒绝退出或未获自动化授权的应用不会被强制结束。
- 采样粒度为 1 秒，瞬时短于该粒度的尖峰可能被平滑或平均。
- 未实现开机自启与公证分发；这是本地自用版本。
