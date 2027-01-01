# 盯播 3.0 · iOS

直播结束，叫醒你。

用 iOS 系统屏幕广播拿到直播间画面 → 本机 Vision 文字识别 → **核心识别「直播已结束」这些字样（顶部大字横幅优先）** → 稳定命中后循环响铃 + 振动 + 通知 + 全屏提醒。

- 界面：简约科技风，配色参考支付宝蓝（`#1677FF`）；**浅色 / 深色 / 跟随系统** 三态，默认跟随系统
- 8 屏高保真预览：[`preview/index.html`](preview/index.html)（浏览器打开，右上角可切浅色 / 深色 / 跟随系统）
- 识别：`Shared/DetectionEngine.swift`，纯逻辑可跑测试
- 版本：3.0.2（Build 5）· 最低 iOS 17 · 仅 iPhone 竖屏

---

## 为什么重写识别

旧版（2.0）必须先 OCR 到「N 人看过 / 观看了直播」才算见过直播，之后才允许触发下播；而抖音下播页的「直播已结束」在**屏幕顶部**、字号最大，其他信号又小又容易被弹幕干扰。结果就是：进房时主播刚好下播、或从头到尾没读到「直播中」，旧版永远不提醒。

3.0 以「直播已结束」等字样为核心，分两档：

| 信号 | 条件 | 复核门槛（默认设置：2 次 / 2 秒） |
|---|---|---|
| **强信号** `strongEnded` | 下播文案出现在**顶部 26% 横幅区**、字高 ≥ 屏高 1.8%、整行 ≤ 24 字 | 连续 2 次 且 持续 2 秒（跟随设置） |
| **普通信号** `ended` | 画面其他地方出现下播文案（整屏兜底） | 3 次 且 持续 3.5 秒（多复核 1 次、多等 1.5 秒） |
| 直播中 `live` | `1.2万人看过 / 观看了直播 / 正在看…` | 仅用于状态展示与开播提示 |
| 未开播 `notLive` | `N 人想看` | 撤销正在进行的复核 |

要点：

1. **不再要求先看到直播中**——用户点「开始盯播」即布防，进房时页面已经是结束页也会提醒。
2. **评论区不误报**：含「吗 / ？ / 没 / 什么时候 / 是不是…」的句子不当作下播；整屏拼接兜底会处理 OCR 把「直播已结 / 束了」拆成两行的情况。
3. **「1人看过」+「直播已结束」同在时**，下播优先；「多人想看」不会撤销已命中的结束横幅。
4. 复核期间画面持续读不到字超过阈值（所需时长 + 2.5 秒）自动撤销复核；`N 人想看` 也会撤销。

规则与状态机在 `ios/Shared/DetectionEngine.swift`，`ios/Tests/main.swift` 有 40+ 条断言，CI 用 `swiftc` 直接编译运行，不依赖模拟器（`swiftc Shared/DetectionEngine.swift DingBo/Services/LinkParser.swift Tests/main.swift -o /tmp/check && /tmp/check`）。

---

## 界面（简约科技 · 支付宝蓝）

- **配色**：主色支付宝蓝 `#1677FF`（深色模式亮蓝 `#4A96FF`）；功能色只用于状态——布防=蓝、直播中=青、复核=橙、已下播=红。浅色是雾白底 + 纯白卡片 + 轻投影；深色是深空蓝黑 + 抬升卡片 + 细描边。
- **外观**：设置 → 外观，可选「跟随系统 / 浅色 / 深色」，**默认跟随系统**；`ThemeMode` 存本机，切换即时生效。
- **首页四件事**：状态圆环（状态 / 计时 / 扫描次数）→ 开始或停止 → 打开直播间 → 最近盯过。安卓遗留的「悬浮窗已开 / 选择本机 App / 最近信号长列表」全部移除。
- **打开直播间**：粘贴整段分享文案或链接，自动识别平台；**打开前只显示平台，用链接打开过之后才显示主播昵称**（从历史记录回查），解析不到昵称时列表显示「直播间 · 房间短码」。平台覆盖：抖音 / 快手 / 小红书 / 淘宝 / **视频号**（原天猫已换成视频号，通过微信打开）/ 哔哩哔哩。
- **最近盯过**：平台头像 + 昵称（或备注）+ 平台 + 上次打开时间；支持打开、修改备注、复制链接、移除、查看全部。
- **本机应用**：2 列卡片，URL Scheme + `LSApplicationQueriesSchemes` 检测是否安装（视频号用 `weixin://`，未安装跳 App Store 搜「微信」）。
- **设置**：外观 + 下播提醒（循环响铃 / 提醒铃声 / 振动 / 全屏闹钟）+ 识别（确认次数 1–5、确认时长 0–8 秒、开播确认提醒、保持屏幕常亮）+ 工具（识别自检、测试下播提醒、识别记录、清空最近链接、恢复默认）。
- **提醒铃声**：来电铃声（默认）/ 经典电话铃 / 警笛 / 自定义。
  - **来电铃声**：通知使用 **系统默认来电铃声**（`UNNotificationSound.defaultRingtone`），App 内循环播放新合成的 4 秒来电铃音 `alarm_ring.wav`；经典电话铃 / 警笛同理（通知用同名内置音频，`alarm_classic.wav` / `alarm_siren.wav`）。
  - 说明：iOS 不开放系统来电铃声文件给第三方 App 循环播放，所以「通知」响声是系统来电铃声，「App 内循环」是内置的来电风格铃音，两者一起响到滑动停止。
  - 自定义：通过系统文件选择器选 `.audio`（m4a / mp3 / wav / caf / aiff，≤ 25 MB），复制到 App Support 并校验可播放；wav / caf / aiff 会同步到 `Library/Sounds` 供通知当铃声播放，其它格式的通知回退系统来电铃声。
- **全屏下播提醒**：红橙渐变 + 呼吸光环 + 响铃计时，底部为**滑动停止**——白色圆形滑块从最左拖到最右（≥ 80%）松手才停，未到终点自动回弹；停止后自动结束本轮盯播。3.0.1 修复了装饰光晕把内容撑到 520pt 宽、导致两侧被屏幕裁切的问题（光晕已移入 background，内容严格按屏幕宽度居中）。
- **识别自检**：相册选图（PhotosPicker）/ 内置样例图 / 输入文字模拟 OCR，给出判定、命中位置、顶部文字与全部识别文字；只判定不响铃、不存图。
- **App 图标**（支付宝蓝科技风）、**铃声**、**静音保活音频**、**自检样例图** 都由 `tools/gen_assets.py` 生成。

---

## 跨进程通信：为什么之前「点了没反应 / 录屏停不掉」（3.0.2 根治）

**根因**：宿主和屏幕广播扩展之间靠 Darwin 通知通信，旧代码是「注册一个不带名字的观察者 + 把 base64 JSON 塞进通知名」。
但 Core Foundation 文档写得很清楚：`CFNotificationCenterAddObserver` 的 `name` 参数**在 Darwin 通知中心下不能为 NULL**（传 nil 只会静默失败，一个回调都收不到）。
所以从 2.0 起宿主就从未收到过扩展的任何事件：

- 收不到 `ready` → 点「开始盯播」后一直停在「等待开始屏幕识别」；
- 收不到 `scan / live / ended` → 不扫描、不提醒；
- 扩展也收不到 `stop` → 即使界面/闹钟里点了停止，录屏也不会结束，状态栏一直红点（就是「还占用了手机录屏」）。

**3.0.2 的改法**：换成**固定名协议**——只使用双方预先约定的有限个通知名，负载不进通知名：

| 方向 | 通知名 | 含义 |
| --- | --- | --- |
| 扩展 → 宿主 | `gdb3.ready` | 广播真正启动（宿主结束等待引导） |
| | `gdb3.scan` | 完成一帧扫描（宿主靠条数计数） |
| | `gdb3.live` | 确认看到直播画面 |
| | `gdb3.rv.top` / `gdb3.rv.full` | 命中下播信号（顶部横幅 / 整屏兜底），每命中一次发一条 |
| | `gdb3.rv.cancel` | 复核撤销 |
| | `gdb3.end.top` / `gdb3.end.full` | 确认下播，**每 2 秒重发**直到宿主下达停止 |
| | `gdb3.paused` / `gdb3.resumed` / `gdb3.stopped` | 暂停 / 恢复 / 结束 |
| | `gdb3.cfgreq` | 扩展启动后请求宿主下发设置 |
| 宿主 → 扩展 | `gdb3.cmd.stop` | 结束屏幕广播（止血 / 停止响铃后自动调用） |
| | `gdb3.cfg.cnt.1…5` / `gdb3.cfg.sec.0…8` | 确认次数 / 确认时长（取值范围与设置页一致，扩展逐个注册） |

宿主侧的阶段、扫描次数、命中次数由自己根据收到的事件还原（阶段文案与 `WatchEngine.statusLabel` 一致）；下播命中文本用固定文案「直播已结束」（关键词正则本来也只匹配这一族文案），所以界面上看到的内容与之前一致。

**仍然保留的排障手段**：底部等待引导卡、「重新打开系统弹窗」、超过 4.5 秒的补充提示、设置 → 工具 → 屏幕识别诊断（主 App / 扩展 Bundle ID 与前缀是否匹配）。

> 若系统「直播屏幕」弹窗里列了多个 App（抖音 / ChatGPT 等），仍需手动选中「盯播」再点「开始直播」——这是系统行为，`preferredExtension` 只是尽量替你预选。

---

## 架构

```
DingBo.app
 ├── Shared/（App 与扩展共用，纯 Foundation / Vision）
 │   ├── DetectionEngine.swift   OCRLine / DetectionRules / WatchEngine 状态机
 │   ├── OcrEngine.swift         Vision 文字识别，返回带位置的 OCRLine
 │   └── DarwinBus.swift         Darwin 通知总线（固定名协议：事件名约定 + 宿主侧计数，不依赖 App Group）
 └── PlugIns/DingBoBroadcast.appex
     └── BroadcastSampleHandler.swift  约 0.9s 一帧 → 缩到 1080 → OCR → 状态机 → 回传
```

宿主 `AppStore` 收到事件后更新界面、记录日志、触发提醒；切到直播 App 后靠循环播放 `silence.wav`（`.playback` + `.mixWithOthers`）保活；确认下播时切换为 `.playback` 播放铃声（静音键下也响；系统默认 / 自定义 / 内置统一走 `AlarmPlayer.startTone`）+ 每秒振动 + `timeSensitive` 本地通知。前台由 `AlarmView` 全屏展示，后台点通知回到 App 即见全屏提醒。

事件字段（`BusEvent`）：`t`（ready / cfgReq / scan / live / ended / stopped / paused / resumed / cfg / stop）、`phase`、`label`、`snippet`、`matched`、`zone`（top / full）、`scans`、`hits`、`need`、`count`、`seconds`。

### 文件索引

| 路径 | 内容 |
|---|---|
| `ios/project.yml` | XcodeGen 工程：`DingBo` + `DingBoBroadcast` 两个 target |
| `ios/Shared/*` | 识别规则、状态机、Vision OCR、进程间总线 |
| `ios/DingBoBroadcast/*` | 屏幕广播扩展 |
| `ios/DingBo/State/AppStore.swift` | 宿主状态机：扩展事件、提醒、外观模式、链接、历史、设置、自定义铃声 |
| `ios/DingBo/Services/LinkParser.swift` | 链接 / 昵称解析、平台定义（含视频号）、RoomLink |
| `ios/DingBo/Services/AlarmPlayer.swift` | 后台保活、铃声（来电 / 经典 / 警笛 / 自定义）、振动、试听、`RingtoneStore`（App Support + Library/Sounds） |
| `ios/DingBo/Views/*` | 首页、本机应用、设置（含屏幕识别诊断）、自检、识别记录、使用说明、全屏提醒（`SlideToStop`）、开始盯播引导遮罩 |
| `ios/DingBo/Models/Models.swift` | 设置、外观模式 `ThemeMode`、铃声 `Ringtone`、日志 |
| `ios/DingBo/Theme/Theme.swift` | 动态配色（浅 / 深）、卡片、按钮、开关 / 步进行等设计系统 |
| `ios/DingBo/Resources/*` | `alarm_ring.wav` `alarm_classic.wav` `alarm_siren.wav` `silence.wav` `sample_ended.png` |
| `ios/Tests/main.swift` | 识别规则 + 状态机 + 链接解析 / 视频号自检 |
| `tools/gen_assets.py` | 重新生成图标 / 铃声 / 样例图 |
| `preview/index.html` | 8 屏高保真 UI 预览（含开始盯播引导遮罩），支持浅色 / 深色 / 跟随系统切换（自包含，无外链） |

---

## 构建与安装

推送 `main` 即触发 GitHub Actions（`.github/workflows/build-ipa.yml`，`macos-15` + Xcode 26）：

1. `swiftc` 跑引擎与链接解析自检（失败直接停止）
2. `xcodegen generate` → `xcodebuild build`（无签名，Release，iphoneos）
3. 打包 `DingBo-3.0.2-unsigned.ipa` 并上传 artifact

本仓库最近一次成功构建的 IPA 同时放在 `dist/DingBo-3.0.2-unsigned.ipa`。

安装：Windows 用 Sideloadly + 自己的 Apple ID 自签后装到 iPhone（或在 Mac 用 Xcode 打开 `ios/DingBo.xcodeproj` 选个人团队真机运行）。免费账号 7 天过期，重新签名即可；本 App 数据都在本机 UserDefaults / Application Support，重新签名覆盖安装不丢设置、最近链接和自定义铃声。

> Bundle ID 沿用 `com.example.dingbo` / `com.example.dingbo.broadcast`，会直接覆盖旧版 2.0。设置、历史、外观与自定义铃声使用 `v3` 键名，旧数据不会串。想与旧版共存，把 `project.yml` 里两个 Bundle ID 和 `AppConfig.broadcastExtensionID`、`Config/DingBo-Info.plist` 的 scheme 一起改掉即可。

---

## 怎么用

1. 粘贴分享文案 → 此时只显示平台（不提前显示主播昵称）→ 点「用抖音打开」进入直播间；打开后昵称才会出现在最近列表、状态卡和提醒里。也可以在「本机应用」里直接打开 App 手动进房（不关联昵称）。
2. 确认画面已经播出 → 回到盯播点「我已进房，开始盯播」→ 底部出现等待引导卡，同时弹出系统选择器：**确认选中「盯播」**→「开始直播」。没弹出来可点引导卡上的「重新打开系统弹窗」，或展开首页的「用系统按钮启动」。
3. 切回直播 App，保持亮屏。首页圆环显示「盯播中 / 直播中 / 复核中 / 已下播」；复核到确认后响铃 + 振动 + 通知。
4. 全屏提醒里**把滑块滑到最右**停止响铃，随后自动结束屏幕广播。首次使用建议先到「自检」用内置样例图或相册截图试一次。

---

## 已知限制（iOS 系统约束）

1. 每次盯播都要手动确认系统屏幕广播；停止录屏或锁屏后检测结束。
2. 没有跨 App 悬浮窗；离开 App 后状态在通知、灵动岛录屏计时里。
3. 响铃音量 = 媒体音量，App 无法替用户调大；静音键不影响。
4. 「全屏闹钟」只在 App 处于前台时显示；在直播 App 里是响铃 + 振动 + 通知，点通知回到全屏提醒。
5. iOS 不开放系统来电铃声文件给第三方 App：通知使用系统默认来电铃声（`defaultRingtone`），App 内循环的是内置来电风格铃音；「自定义」可导入自己的音频（受系统文件选择器与音频解码支持限制，wav / caf / aiff 才能同时用于通知）。
6. 系统「直播屏幕」选择器若列出多个 App，必须手动选中「盯播」；若列表里没有「盯播」，属于扩展未注册成功（签名 / 缓存问题）：先看设置 → 工具 → 屏幕识别诊断，再重启手机或用 Sideloadly 重装（不要改 Bundle ID、不要勾选 Remove Extensions）。
7. 竖屏识别对位置最敏感；横屏直播帧只走整屏兜底规则。
8. 自签（免费 Apple ID）7 天过期，过期后重新签名安装即可。

---

## 版本

- **3.0.2**（Build 5）— 2027-01-01：**根治跨进程通信**——Darwin 通知改固定名协议（原先匿名观察者永远收不到回调），修复「一直停在等待开始」以及「停止后录屏还在占用」；扩展确认下播后每 2 秒重发提醒防止漏收；宿主收到画面可自动接管已在运行的扩展。
- **3.0.1**（Build 4）— 2027-01-01：开始盯播时显示等待引导卡、动态匹配扩展 Bundle ID、设置里新增「屏幕识别诊断」；铃声改为**来电铃声（通知用系统默认来电铃声）/ 经典电话铃 / 警笛 / 自定义**；修复全屏提醒因装饰光晕撑开导致界面两侧被裁切；扩展显示名改为「盯播」。
- **3.0.0**（Build 3）— 2027-01-01：SwiftUI 重写 + 引擎重写（顶部「直播已结束」横幅优先 + 整屏兜底、不再依赖先看到直播中）；**简约科技 / 支付宝蓝**、**浅色 / 深色 / 跟随系统**、天猫 → **视频号**、提醒改为**滑动停止**、**链接打开后才显示主播昵称**。
- 2.0.0 — 旧版：ReplayKit + Vision OCR 首版，安卓风格界面。
