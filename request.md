# LanDrop 需求与变更追踪 (Request & Changelog)

> 本文件作为 **LanDrop** 功能新建、优化与变更的唯一需求入口，采用「编号 + 状态流转 + 设计方案 + 变更追溯」的流程化管理。

## 流程与状态说明

- **状态流转**：`Draft (待构思)` → `Proposed (待确认)` → `Approved (已确认)` → `In Progress (开发中)` → `Verified (已验证)` → `Done (已归档)`
- **新增需求规范**：在下方按 `REQ-XXX` 递增编号追加需求描述；确认方案后将状态更新为 `Approved` 再进入代码实现，完成后记录关联文件与验证结果。

---

## 需求索引

- **REQ-001**：自定义用户名（设备昵称）修改功能 — `Verified (已验证)`
- **REQ-002**：个人聊天与群聊功能 — `Verified (已验证)`
- **REQ-003**：手机端二级界面系统返回键/手势直接退回桌面问题修复 — `Verified (已验证)`
- **REQ-004**：定制简约分享主题应用图标（Windows & Android 全端替换） — `Verified (已验证)`
- **REQ-005**：Android 前台保活服务（避免切后台断联） — `Verified (已验证)`
- **REQ-006**：支持用户设置上线和下线，下线后不会出现在附近的设备中 — `Verified (已验证)`
- **REQ-007**：创建 Windows 平台引导安装程序脚本，支持用户通过引导安装该应用，把这些文件统一输出到文件夹 — `Verified (已验证)`
- **REQ-008**：复制的图片可直接粘贴到聊天输入框预览，支持删除或发送 — `Verified (已验证)`
- **REQ-009**：聊天记录中的图片支持复制并粘贴到其他应用 — `Verified (已验证)`
- **REQ-010**：参考 Gemini App 新增设置界面（收敛重命名、在线状态与主题切换）、引入渐变色视觉与全局交互动画 — `Verified (已验证)`
- **REQ-011**：Windows 平台增加区域截图与截图后 OCR 识别文字功能 — `Verified (已验证)`
- **REQ-012**：Windows 平台区域/全屏录屏（支持暂停/继续、实时录音开关、光标录制、悬浮控制条、默认视频目录保存与改路径、一键发送） — `Verified (已验证)`
- **REQ-013**：局域网远程桌面产品级可用性重构与 GPU 硬件 H.264 60 FPS 视频流（Phase 1 + Phase 2） — `Verified (已验证)`

---

## REQ-001：自定义用户名（设备昵称）修改功能

- **当前状态**：`Verified (已验证)`
- **提出时间**：2026-11-24
- **原始需求**：增加用户名修改功能，因为有编号相同的首字母或者数字。

### 1. 问题与痛点
多台同品牌/同型号设备（或前缀相同的设备名，如多台 `Xiaomi`、`DESKTOP-xxx`）在设备列表与聊天气泡中首字母一致，仅靠首字母头像和默认主机名难以快速分辨具体设备。

### 2. 产品与交互设计
1. **极简触发入口**：首页顶部「本机头像与名称」区域支持点击（或在右侧提供极简编辑轻按钮），弹出圆角改名弹窗。
2. **输入与兜底**：
   - 输入框预填当前名称，限制长度 `1~24` 字符，自动去除首尾空白。
   - 提供「恢复默认」轻按钮，可一键还原为系统设备型号/主机名。
3. **头像区分度优化**：头像莫兰迪色系哈希种子改为使用唯一的 `deviceId`（而非 `deviceName`），即便设备首字母相同，也能通过不同背景色快速区分。
4. **本地持久化与实时同步**：
   - 使用 `QSettings` 持久化存储自定义名称与稳定的 `deviceId`。
   - 修改确认后，立即更新 `DeviceDiscovery` 广播内容并主动发送一次心跳；同时向所有已连接的 `PeerSession` 推送 `DeviceInfoUpdate` 控制帧，对方列表与聊天顶栏实时刷新，无需断开重连。

### 3. 验收标准
- [x] 修改用户名后，本地顶部与重启应用后均保持新名称。
- [x] 修改用户名后，局域网内其他设备的「附近设备列表」及已打开的「聊天顶栏」在 2 秒内自动刷新为新名称。
- [x] 点击「恢复默认」可正确还原系统原始设备名称。

### 4. 变更追溯
- 已实现模块：[main.cpp](file:///e:/projects/qt_projects/SimpleTrans/src/main.cpp)、[Protocol.h](file:///e:/projects/qt_projects/SimpleTrans/src/core/Protocol.h)、[DeviceDiscovery.h](file:///e:/projects/qt_projects/SimpleTrans/src/core/DeviceDiscovery.h)/[cpp](file:///e:/projects/qt_projects/SimpleTrans/src/core/DeviceDiscovery.cpp)、[TransferSession.h](file:///e:/projects/qt_projects/SimpleTrans/src/core/TransferSession.h)/[cpp](file:///e:/projects/qt_projects/SimpleTrans/src/core/TransferSession.cpp)、[DeviceListPane.qml](file:///e:/projects/qt_projects/SimpleTrans/qml/DeviceListPane.qml)
- 自动化验证：`LanDropTests::testLiveDeviceRenameSync` 通过。

---

## REQ-002：个人聊天与群聊功能（支持新建群聊与设备加入）

- **当前状态**：`Verified (已验证)`
- **提出时间**：2026-11-24
- **原始需求**：增加群聊功能和个人聊天功能，可以新建群聊，其他设备可以加入。

### 1. 产品定位与核心价值
当前版本已具备 1v1 个人直连传输能力。增加**局域网群聊**后，可覆盖「会议室资料群发」、「多设备协同讨论」、「教室/工作室文件分发」等一对多高频场景，同时保持 LanDrop「无服务器、零配置、即开即用」的极简体验。

### 2. 架构选型：去中心化 Host-Relay（群主中继）模式
在无中心服务器的纯局域网环境下，不建议采用全网状 Mesh 直连（$N$ 台设备需维护 $N(N-1)/2$ 条连接，极易出现部分成员收到、部分漏收的状态分裂），推荐采用 **群主中继（Host-Relay）** 架构：
- **群主（Group Host）**：创建群聊的设备自动成为该群的中心节点，负责维护群成员列表、分配全局递增消息序号 `seqId`、以及消息广播转发。
- **成员（Group Member）**：其他设备只需与群主保持 **1 条 TCP 长连接** 即可完成入群、接收全员消息与发言，移动端省电且消息顺序绝对一致。
- **大文件传输带宽优化（混合模式）**：
  - **文字 / 小图片**：直接由发送方发给群主，群主广播给群内其余成员，实时性高。
  - **大文件 / 视频**：群主仅在群内广播轻量元数据 `GroupFileAnnounce`（含 `fileName`、`fileSize`、`senderIp`、`senderPort`、`transferId`），群聊界面展示统一文件卡片，成员**按需点击下载**时直接向发送方建立点对点流式拉取（或提供“自动接收小文件”选项），避免群主手机上行带宽被大文件打满。

### 3. 核心业务流程设计

```mermaid
flowchart LR
    A["设备 A 点击「新建群聊」\n设置群名 / 可选 4 位口令"] --> B["UDP 45454 心跳附带\n公开群摘要 groups[]"]
    B --> C["附近设备首页「群组」区\n实时展示可加入的群卡片"]
    C --> D["设备 B 点击群卡片\n输入口令（如有）发起入群"]
    D --> E["群主 A 确认或自动放行\n下发当前成员列表"]
    E --> F["全员收到系统提示：\n「设备 B 加入了群聊」"]
```

1. **群组发现与加入（融入现有 UDP 体系）**：
   - 群主在现有 `45454` UDP 心跳包中轻量附带 `groups` 数组（仅含 `groupId`、`groupName`、`memberCount`、`hasPin`）。
   - 首页列表自然划分为两个克制区块：**`群组`**（含右上角 `+ 新建群聊` 轻按钮）与 **`附近设备`**（即 1v1 个人聊天）。
   - **主动加入**：点击附近群卡片，若设置了 4 位数字口令则输入验证，否则群主弹出轻确认框（或群主创建时勾选“免确认直接加入”）。
   - **群主邀请**：群主可在群聊右上角点击「成员/邀请」，直接勾选在线设备发送 `GroupInvite` 邀请弹窗。
2. **个人聊天 vs 群聊的 UI 差异化**：
   - **1v1 个人聊天**：延续当前极简双人对话流，气泡旁仅显示头像，不重复显示昵称。
   - **群聊对话流**：
     - 他人消息气泡上方增加一行 `11px` 次要文字显示**发送者昵称**（同一人连续发言时自动合并隐藏重复昵称）。
     - 成员进出群聊时，消息流居中插入极简浅灰系统提示（如 `Xiaomi 14 加入了群聊`）。
     - 群聊顶部栏显示：`群名称` + `在线人数（如 4人）`，右侧提供「成员」抽屉/弹窗（查看成员 IP、邀请成员、退出/解散群聊）。
3. **边界与异常闭环**：
   - **群主退出/离线**：一期采用清晰可控的「群主退出即解散群聊」策略，所有成员收到 `GroupDisbanded` 提示并保留本地只读历史记录；二期可演进为群主离线自动移交（Host Migration）。
   - **重复加入与断线重连**：以 `deviceId` 为成员唯一键，若某成员短时断线重连，自动替换旧连接并同步当前最新成员列表。

### 4. 分阶段实施建议（Roadmap）
- **Phase 1（群聊基础闭环）**：实现新建群聊、UDP 群广播、免密/口令加入、群文字消息中继、成员进出提示与解散群聊。
- **Phase 2（群媒体与文件按需拉取）**：支持群聊图片发送（自动预览）及大文件元数据广播 + 成员按需流式下载。
- **Phase 3（体验增强）**：群内 `@成员` 提醒、群聊名称修改、群主权限移交。

### 5. 变更追溯
- 已实现模块：[GroupSession.h](file:///e:/projects/qt_projects/SimpleTrans/src/core/GroupSession.h)/[cpp](file:///e:/projects/qt_projects/SimpleTrans/src/core/GroupSession.cpp)、[CMakeLists.txt](file:///e:/projects/qt_projects/SimpleTrans/CMakeLists.txt)、[Protocol.h](file:///e:/projects/qt_projects/SimpleTrans/src/core/Protocol.h)、[DeviceDiscovery.h](file:///e:/projects/qt_projects/SimpleTrans/src/core/DeviceDiscovery.h)/[cpp](file:///e:/projects/qt_projects/SimpleTrans/src/core/DeviceDiscovery.cpp)、[TransferSession.h](file:///e:/projects/qt_projects/SimpleTrans/src/core/TransferSession.h)/[cpp](file:///e:/projects/qt_projects/SimpleTrans/src/core/TransferSession.cpp)、[Main.qml](file:///e:/projects/qt_projects/SimpleTrans/qml/Main.qml)、[DeviceListPane.qml](file:///e:/projects/qt_projects/SimpleTrans/qml/DeviceListPane.qml)、[ChatPane.qml](file:///e:/projects/qt_projects/SimpleTrans/qml/ChatPane.qml)
- 自动化验证：`LanDropTests::testGroupChatHostRelayAndDirectFileFetch` 通过（9/9 全部通过）。

---

## REQ-003：移动端二级界面返回上一级直接退回桌面修复

- **当前状态**：`Verified (已验证)`
- **提出时间**：2026-11-24
- **原始需求**：手机应用进入二级界面后，返回上一级直接退回到桌面了，改一下这个问题。

### 1. 问题原因
在移动端窄屏模式下进入聊天二级界面（`StackView` 深度为 2）时，`ApplicationWindow` 未拦截系统返回键（`Key_Back` / `closing` 信号），导致侧滑返回或点击系统返回键时直接关闭了主窗口并退回手机桌面。

### 2. 实现方案与变更追溯
- 在 [Main.qml](file:///e:/projects/qt_projects/SimpleTrans/qml/Main.qml) 添加 `onClosing` 拦截与 `StandardKey.Back` / `Back` 快捷键处理：二级页面下自动弹出 `StackView` 并清理当前会话选中状态，回到设备与群聊列表首页；弹窗开启时阻止误退出。
- 在 [ChatPane.qml](file:///e:/projects/qt_projects/SimpleTrans/qml/ChatPane.qml) 为全屏图片查看器 `imageViewer` 与 `membersDialog` 开启 `focus: true`，确保按系统返回键时优先关闭浮层弹窗。

---

## REQ-004：简约分享主题应用图标定制与全端替换

- **当前状态**：`Verified (已验证)`
- **提出时间**：2026-11-24
- **原始需求**：目前应用图标还是默认的，生成一张icon图片，内容重在分享，图标简约突出工具内容，修改一下icon图标。

### 1. 设计方案
- **视觉创意**：晴空蓝（`#3B82F6` → `#60A5FA`）柔和渐变圆角矩形底色，居中纯白极简双向传输箭头与双层无线电波弧线，无文字堆砌，小尺寸下依然清晰辨识。

### 2. 变更追溯
- 图标资源生成：[landrop.png](file:///e:/projects/qt_projects/SimpleTrans/resources/icons/landrop.png)（512×512 透明圆角）、[landrop.ico](file:///e:/projects/qt_projects/SimpleTrans/resources/icons/landrop.ico)（多分辨率 Windows 图标）、`android/res/mipmap-{mdpi,hdpi,xhdpi,xxhdpi,xxxhdpi}/ic_launcher.png`。
- 工程配置：[landrop.rc](file:///e:/projects/qt_projects/SimpleTrans/resources/landrop.rc)、[CMakeLists.txt](file:///e:/projects/qt_projects/SimpleTrans/CMakeLists.txt)、[main.cpp](file:///e:/projects/qt_projects/SimpleTrans/src/main.cpp)（设置应用窗口图标）、[AndroidManifest.xml](file:///e:/projects/qt_projects/SimpleTrans/android/AndroidManifest.xml)（`android:icon="@mipmap/ic_launcher"`）。

---

## REQ-005：Android 切后台防断联（前台保活服务）

- **当前状态**：`Verified (已验证)`
- **提出时间**：2026-11-24
- **原始需求**：Android 应用切换到后台后直接断联，增加后台保活措施避免断联。

### 1. 实现方案与变更追溯
- 新增纯 Android SDK 前台保活服务 [LanDropKeepAliveService.java](file:///e:/projects/qt_projects/SimpleTrans/android/src/org/landrop/app/LanDropKeepAliveService.java)（低优先级静默通知、点击返回主界面、划掉任务自动停止清理）。
- 在 [AndroidManifest.xml](file:///e:/projects/qt_projects/SimpleTrans/android/AndroidManifest.xml) 声明 `FOREGROUND_SERVICE`、`FOREGROUND_SERVICE_DATA_SYNC`、`POST_NOTIFICATIONS` 及 `dataSync` 类型 `<service>`。
- 在 [AndroidNetworkBridge.cpp](file:///e:/projects/qt_projects/SimpleTrans/src/platform/AndroidNetworkBridge.cpp)、[AndroidHelper.cpp](file:///e:/projects/qt_projects/SimpleTrans/src/platform/AndroidHelper.cpp) 与 [main.cpp](file:///e:/projects/qt_projects/SimpleTrans/src/main.cpp) 接入前台保活启停、通知权限申请及应用退出自动停止。

---

## REQ-006：支持用户手动设置上线与下线（下线后隐藏本机）

- **当前状态**：`Verified (已验证)`
- **提出时间**：2026-11-24
- **原始需求**：支持用户设置上线和下线，下线后不会出现在附近的设备中。

### 1. 设计方案
- **协议与发现层**：在 [DeviceDiscovery.h](file:///e:/projects/qt_projects/SimpleTrans/src/core/DeviceDiscovery.h) / [DeviceDiscovery.cpp](file:///e:/projects/qt_projects/SimpleTrans/src/core/DeviceDiscovery.cpp) 新增 `discoverable` 属性（`setDiscoverable(bool)`）：
  - 切换为下线（`false`）时立即停止 UDP 心跳定时器，并向局域网广播 `{"magic":"LDRP","type":"offline","deviceId":"..."}` 主动通知对端立即将本机从附近设备列表中移除（无需等待 5 秒超时）。
  - 切换为上线（`true`）时立即恢复 UDP 广播定时器并发送一次心跳包。
  - `isOnline()` 综合反映网络可达性与用户可见状态（`m_online && m_discoverable`）。
- **UI 交互层**：在 [DeviceListPane.qml](file:///e:/projects/qt_projects/SimpleTrans/qml/DeviceListPane.qml) 顶部本机信息右侧增加极简胶囊状态切换按钮（`在线` / `已下线`），点击直接切换在线可见性且不误触发改名弹窗。

### 2. 变更追溯与验证
- 关联文件：[DeviceDiscovery.h](file:///e:/projects/qt_projects/SimpleTrans/src/core/DeviceDiscovery.h)、[DeviceDiscovery.cpp](file:///e:/projects/qt_projects/SimpleTrans/src/core/DeviceDiscovery.cpp)、[DeviceListPane.qml](file:///e:/projects/qt_projects/SimpleTrans/qml/DeviceListPane.qml)、[test_landrop.cpp](file:///e:/projects/qt_projects/SimpleTrans/tests/test_landrop.cpp)
- 自动化验证：`LanDropTests::testDeviceOnlineOfflineToggle` 通过（全量 10/10 单元测试通过）。

---

## REQ-007：Windows 平台引导安装程序与统一输出目录

- **当前状态**：`Verified (已验证)`
- **提出时间**：2026-11-24
- **原始需求**：创建 Windows 平台引导安装程序脚本，支持用户通过引导安装该应用，把这些文件统一输出到文件夹。

### 1. 设计方案
- **一键打包脚本**：[build_installer.ps1](file:///e:/projects/qt_projects/SimpleTrans/installer/build_installer.ps1) 自动执行 Release 构建、调用 `windeployqt` 收集 Qt6/QML 依赖与 MinGW 运行时 DLL，并封装为单文件图形化安装程序，统一输出至 `installer/output/LanDrop-Setup-1.0.0.exe`。
- **原生单文件图形化安装向导（零外部依赖）**：
  - 按职责拆分为 [Program.cs](file:///e:/projects/qt_projects/SimpleTrans/installer/setup_src/Program.cs)（DPI 适配与入口）、[InstallEngine.cs](file:///e:/projects/qt_projects/SimpleTrans/installer/setup_src/InstallEngine.cs)（内嵌压缩包流式解压、桌面/开始菜单快捷方式创建、Windows「应用和功能」卸载项注册与 `Uninstall.cmd` 生成）和 [InstallerForm.cs](file:///e:/projects/qt_projects/SimpleTrans/installer/setup_src/InstallerForm.cs)（现代中文引导安装界面与异步进度条），内嵌应用图标 `landrop.ico`。
  - 同时保留 [LanDrop.iss](file:///e:/projects/qt_projects/SimpleTrans/installer/LanDrop.iss)（若本机安装 Inno Setup 6 时自动优先使用）。
- **说明文档与版本控制**：新增 [installer/README.md](file:///e:/projects/qt_projects/SimpleTrans/installer/README.md)，并在 [.gitignore](file:///e:/projects/qt_projects/SimpleTrans/.gitignore) 中忽略 `installer/dist/` 与 `installer/output/` 构建产物。

### 2. 变更追溯与验证
- 关联文件：[build_installer.ps1](file:///e:/projects/qt_projects/SimpleTrans/installer/build_installer.ps1)、[Program.cs](file:///e:/projects/qt_projects/SimpleTrans/installer/setup_src/Program.cs)、[InstallEngine.cs](file:///e:/projects/qt_projects/SimpleTrans/installer/setup_src/InstallEngine.cs)、[InstallerForm.cs](file:///e:/projects/qt_projects/SimpleTrans/installer/setup_src/InstallerForm.cs)、[LanDrop.iss](file:///e:/projects/qt_projects/SimpleTrans/installer/LanDrop.iss)、[installer/README.md](file:///e:/projects/qt_projects/SimpleTrans/installer/README.md)、[.gitignore](file:///e:/projects/qt_projects/SimpleTrans/.gitignore)
- 端到端验证：执行 `.\installer\build_installer.ps1` 成功编译 Release 版本并在 `installer/output/` 直接生成单文件图形化安装程序 `LanDrop-Setup-1.0.0.exe`（34.82 MB）。

---

## REQ-008：剪贴板图片粘贴到输入框预览（支持删除或发送）

- **当前状态**：`Verified (已验证)`
- **提出时间**：2026-12-01
- **原始需求**：拷贝图片后能直接复制到输入框，用户可以选择删除或者发送。

### 1. 分层设计
- **Platform 层**：新增独立剪贴板桥接模块 [ClipboardBridge.h](file:///e:/projects/qt_projects/SimpleTrans/src/platform/ClipboardBridge.h) / [ClipboardBridge.cpp](file:///e:/projects/qt_projects/SimpleTrans/src/platform/ClipboardBridge.cpp)，并在 [AndroidHelper.h](file:///e:/projects/qt_projects/SimpleTrans/src/platform/AndroidHelper.h) / [cpp](file:///e:/projects/qt_projects/SimpleTrans/src/platform/AndroidHelper.cpp) 暴露 `hasClipboardImage()` 与 `saveClipboardImagesToTemp()`，同时兼容「截图/位图」与「资源管理器复制的图片文件 URL」。
- **UI 组件层**：
  - 拆分独立预览条组件 [PendingImagePreview.qml](file:///e:/projects/qt_projects/SimpleTrans/qml/components/PendingImagePreview.qml)，支持单张/多张圆角缩略图展示及逐张删除（`×`）或清空。
  - 在 [ChatInputBar.qml](file:///e:/projects/qt_projects/SimpleTrans/qml/components/ChatInputBar.qml) 中拦截 `Ctrl+V`（`StandardKey.Paste`）与输入栏悬浮「粘贴」操作：若剪贴板包含图片则自动加入待发送预览区；点击发送（或按 `Enter`）即可同时发送待发送图片与文字。
  - 在 [ChatPane.qml](file:///e:/projects/qt_projects/SimpleTrans/qml/ChatPane.qml) 将待发送图片无缝路由至 1v1 `transferManager.sendFiles` 或群聊 `groupManager.sendFiles`。

### 2. 变更追溯与验证
- 关联文件：[ClipboardBridge.h](file:///e:/projects/qt_projects/SimpleTrans/src/platform/ClipboardBridge.h)、[ClipboardBridge.cpp](file:///e:/projects/qt_projects/SimpleTrans/src/platform/ClipboardBridge.cpp)、[PendingImagePreview.qml](file:///e:/projects/qt_projects/SimpleTrans/qml/components/PendingImagePreview.qml)、[ChatInputBar.qml](file:///e:/projects/qt_projects/SimpleTrans/qml/components/ChatInputBar.qml)、[ChatPane.qml](file:///e:/projects/qt_projects/SimpleTrans/qml/ChatPane.qml)、[CMakeLists.txt](file:///e:/projects/qt_projects/SimpleTrans/CMakeLists.txt)
- 自动化验证：`LanDropTests::testClipboardImageCopyAndPaste` 通过（全量 11/11 单元测试通过）。

---

## REQ-010：Gemini 风格设置界面、渐变色视觉与全局交互动画

- **当前状态**：`Verified (已验证)`
- **提出时间**：2026-12-02
- **原始需求**：参考 Gemini App 设置，增加设置界面并收纳重命名、在线状态等设置，增加渐变色视觉与弹框/输入法/界面跳转交互动画。

### 1. 分层与界面设计
- **主题与持久化**：在 [AndroidHelper.h](file:///e:/projects/qt_projects/SimpleTrans/src/platform/AndroidHelper.h) / [cpp](file:///e:/projects/qt_projects/SimpleTrans/src/platform/AndroidHelper.cpp) 新增 `themeMode`（`system` / `light` / `dark`）持久化属性；升级 [Theme.qml](file:///e:/projects/qt_projects/SimpleTrans/qml/Theme.qml) 引入蓝紫-天蓝-青紫多段渐变色板与柔和深浅色底色层次。
- **独立设置页与主页减负**：
  - 新增 [SettingsPane.qml](file:///e:/projects/qt_projects/SimpleTrans/qml/SettingsPane.qml) 与 [SettingsIdentityCard.qml](file:///e:/projects/qt_projects/SimpleTrans/qml/components/SettingsIdentityCard.qml)，收纳「设备重命名」、「允许附近设备发现（上下线开关）」、「局域网地址展示」与「外观主题切换（跟随系统/浅色/深色）」。
  - 精简 [DeviceListPane.qml](file:///e:/projects/qt_projects/SimpleTrans/qml/DeviceListPane.qml) 顶部本机卡片，仅保留头像/状态点、设备名、地址摘要与右侧「设置」入口按钮。
- **全局交互动画**：
  - **页面跳转**：[Main.qml](file:///e:/projects/qt_projects/SimpleTrans/qml/Main.qml) 移动端 `StackView` 升级为视差滑动+淡入淡出过渡，桌面端设置页采用右侧滑入+淡入过渡，并支持系统返回键关闭设置页。
  - **弹框与浮层**：6 个业务弹窗及 [ImageLightbox.qml](file:///e:/projects/qt_projects/SimpleTrans/qml/components/ImageLightbox.qml) 统一添加缩放+淡入/淡出 `Transition`。
  - **输入法与输入栏**：[ChatPane.qml](file:///e:/projects/qt_projects/SimpleTrans/qml/ChatPane.qml) 监听 `Qt.inputMethod.visible` 与列表高度变化自动滚底；[ChatInputBar.qml](file:///e:/projects/qt_projects/SimpleTrans/qml/components/ChatInputBar.qml) 与 [DeviceListCard.qml](file:///e:/projects/qt_projects/SimpleTrans/qml/components/DeviceListCard.qml) 增加高度平滑过渡、渐变按钮与按压缩放反馈。

### 2. 变更追溯与验证
- 关联文件：[Theme.qml](file:///e:/projects/qt_projects/SimpleTrans/qml/Theme.qml)、[SettingsPane.qml](file:///e:/projects/qt_projects/SimpleTrans/qml/SettingsPane.qml)、[SettingsIdentityCard.qml](file:///e:/projects/qt_projects/SimpleTrans/qml/components/SettingsIdentityCard.qml)、[DeviceListPane.qml](file:///e:/projects/qt_projects/SimpleTrans/qml/DeviceListPane.qml)、[Main.qml](file:///e:/projects/qt_projects/SimpleTrans/qml/Main.qml)、[ChatPane.qml](file:///e:/projects/qt_projects/SimpleTrans/qml/ChatPane.qml)、[ChatInputBar.qml](file:///e:/projects/qt_projects/SimpleTrans/qml/components/ChatInputBar.qml)、[DeviceListCard.qml](file:///e:/projects/qt_projects/SimpleTrans/qml/components/DeviceListCard.qml)、[ImageLightbox.qml](file:///e:/projects/qt_projects/SimpleTrans/qml/components/ImageLightbox.qml)、[AndroidHelper.cpp](file:///e:/projects/qt_projects/SimpleTrans/src/platform/AndroidHelper.cpp)、[CMakeLists.txt](file:///e:/projects/qt_projects/SimpleTrans/CMakeLists.txt)
- 编译与测试：`LanDrop` 全量 QML 缓存编译零错误，`LanDropTests.exe` 11/11 全部通过。

---

## REQ-011：Windows 平台区域截图与截图 OCR 识字

- **当前状态**：`Verified (已验证)`
- **提出时间**：2026-12-02
- **原始需求**：Windows 平台增加截图和截图后 OCR 获取文字功能。

### 1. 分层与实现方案
- **Platform 层**：新增 [WindowsScreenCapture.h](file:///e:/projects/qt_projects/SimpleTrans/src/platform/WindowsScreenCapture.h) / [WindowsScreenCapture.cpp](file:///e:/projects/qt_projects/SimpleTrans/src/platform/WindowsScreenCapture.cpp)，并通过 [AndroidHelper.h](file:///e:/projects/qt_projects/SimpleTrans/src/platform/AndroidHelper.h) / [cpp](file:///e:/projects/qt_projects/SimpleTrans/src/platform/AndroidHelper.cpp) 暴露给 QML：
  - `captureDesktopSnapshot()`：抓取当前鼠标所在屏幕全屏快照并记录逻辑尺寸与 DPI 比例。
  - `cropAndSave()`：按 DPI 比例精确裁剪选区并输出临时 PNG。
  - `recognizeTextAsync()`：通过 `QProcess` 异步调用 Windows 内置 WinRT `Windows.Media.Ocr.OcrEngine`（自动将位图转为 `Bgra8`，UTF-8 输出识别文本），零外部依赖且不阻塞 UI。
- **UI 交互层**：
  - 在 [ChatInputBar.qml](file:///e:/projects/qt_projects/SimpleTrans/qml/components/ChatInputBar.qml)（同时拆分 [ChatInputActionMenu.qml](file:///e:/projects/qt_projects/SimpleTrans/qml/components/ChatInputActionMenu.qml) 保持单文件简洁）左侧新增 Windows 专属「截图 / OCR 识字」按钮。
  - 新增全屏置顶截图遮罩 [ScreenshotOverlay.qml](file:///e:/projects/qt_projects/SimpleTrans/qml/components/ScreenshotOverlay.qml)（抓屏前自动短暂隐藏主窗口、聚光灯暗色遮罩、实时像素尺寸标注、拖拽框选），框选后支持**「放入输入框」**、**「OCR 识字」**、**「复制图片」**与**「取消」**。
  - 新增 OCR 结果弹窗 [OcrResultDialog.qml](file:///e:/projects/qt_projects/SimpleTrans/qml/dialogs/OcrResultDialog.qml)，支持结果编辑、一键**「复制文字」**或**「填入输入框」**。

### 2. 变更追溯与验证
- 关联文件：[WindowsScreenCapture.h](file:///e:/projects/qt_projects/SimpleTrans/src/platform/WindowsScreenCapture.h)、[WindowsScreenCapture.cpp](file:///e:/projects/qt_projects/SimpleTrans/src/platform/WindowsScreenCapture.cpp)、[ScreenshotOverlay.qml](file:///e:/projects/qt_projects/SimpleTrans/qml/components/ScreenshotOverlay.qml)、[OcrResultDialog.qml](file:///e:/projects/qt_projects/SimpleTrans/qml/dialogs/OcrResultDialog.qml)、[ChatInputActionMenu.qml](file:///e:/projects/qt_projects/SimpleTrans/qml/components/ChatInputActionMenu.qml)、[ChatInputBar.qml](file:///e:/projects/qt_projects/SimpleTrans/qml/components/ChatInputBar.qml)、[ChatPane.qml](file:///e:/projects/qt_projects/SimpleTrans/qml/ChatPane.qml)、[Main.qml](file:///e:/projects/qt_projects/SimpleTrans/qml/Main.qml)、[CMakeLists.txt](file:///e:/projects/qt_projects/SimpleTrans/CMakeLists.txt)、[test_landrop.cpp](file:///e:/projects/qt_projects/SimpleTrans/tests/test_landrop.cpp)
- 自动化验证：`LanDropTests::testWindowsScreenCropAndOcr` 通过（全量 12/12 单元测试通过）。

---

## REQ-012：Windows 平台区域/全屏录屏（含录音、悬浮控制条与保存/快传闭环）

- **当前状态**：`Verified (已验证)`
- **提出时间**：2026-12-03
- **原始需求**：Windows 端增加录屏功能，支持选区、暂停/继续、开关录音、实时时长、默认保存至视频文件夹并在结束时让用户确认保存或修改保存地址。

### 1. 产品体验与分层设计
- **Platform 录屏引擎（Windows 专属 YUV 4:4:4 清晰文字管线）**：新增 [FfmpegPipeEncoder.h](file:///e:/projects/qt_projects/SimpleTrans/src/platform/FfmpegPipeEncoder.h) / [FfmpegPipeEncoder.cpp](file:///e:/projects/qt_projects/SimpleTrans/src/platform/FfmpegPipeEncoder.cpp)、[ScreenRecordUtils.h](file:///e:/projects/qt_projects/SimpleTrans/src/platform/ScreenRecordUtils.h) / [ScreenRecordUtils.cpp](file:///e:/projects/qt_projects/SimpleTrans/src/platform/ScreenRecordUtils.cpp) 与 [WindowsScreenRecorder.h](file:///e:/projects/qt_projects/SimpleTrans/src/platform/WindowsScreenRecorder.h) / [WindowsScreenRecorder.cpp](file:///e:/projects/qt_projects/SimpleTrans/src/platform/WindowsScreenRecorder.cpp)：
  - 优先使用本机 `ffmpeg.exe`（`libx264 -pix_fmt yuv444p -crf 15 -preset veryfast`）直接接收原始 BGRA 帧，彻底避免 `NV12`（YUV 4:2:0）色度二次采样造成的桌面文字/ClearType 彩边模糊，并按墙钟节奏补帧确保音画与真实时长一致；若未检测到 `ffmpeg.exe` 则自动降级为 Qt Multimedia `QMediaRecorder`（高码率 8/16/28 Mbps）兜底。
  - 支持 `QAudioSource` 麦克风 PCM 采集与停止时自动 AAC 混流、自动偶数分辨率对齐、鼠标光标叠加录制、暂停/继续无缝时长衔接、默认保存至系统「视频/LanDrop」并记忆上次保存目录，Android 构建完全隔离。
- **完整交互闭环（UI 层组件化）**：
  - **双入口**：首页新增「屏幕录制」快捷卡片（无连接设备时也可随时录屏），聊天输入栏新增录屏按钮（录完可一键发送）。
  - **选区与录前配置**：[ScreenRecordSelector.qml](file:///e:/projects/qt_projects/SimpleTrans/qml/components/ScreenRecordSelector.qml) 支持自由拖拽选区或一键「全屏录制」，并提供 `24/30 FPS` 与麦克风录音开关。
  - **录中无干扰体验**：[RecordingBorderWindow.qml](file:///e:/projects/qt_projects/SimpleTrans/qml/components/RecordingBorderWindow.qml) 在选区外侧提供鼠标穿透边界框（不入画、不挡点击）；[RecordingControlBar.qml](file:///e:/projects/qt_projects/SimpleTrans/qml/components/RecordingControlBar.qml) 提供可拖拽置顶磨砂胶囊（呼吸红点、实时时长、暂停/继续、实时开麦/静音、结束、放弃）。
  - **录后保存与快传闭环**：[RecordingSaveDialog.qml](file:///e:/projects/qt_projects/SimpleTrans/qml/dialogs/RecordingSaveDialog.qml) 展示时长/分辨率/文件大小，支持重命名、修改保存目录、放弃清理、「保存并打开」以及已连接会话时的「保存并发送」；整体生命周期由 [ScreenRecordCoordinator.qml](file:///e:/projects/qt_projects/SimpleTrans/qml/components/ScreenRecordCoordinator.qml) 协调。

### 2. 变更追溯与验证
- 关联文件：[FfmpegPipeEncoder.h](file:///e:/projects/qt_projects/SimpleTrans/src/platform/FfmpegPipeEncoder.h)、[FfmpegPipeEncoder.cpp](file:///e:/projects/qt_projects/SimpleTrans/src/platform/FfmpegPipeEncoder.cpp)、[ScreenRecordUtils.h](file:///e:/projects/qt_projects/SimpleTrans/src/platform/ScreenRecordUtils.h)、[ScreenRecordUtils.cpp](file:///e:/projects/qt_projects/SimpleTrans/src/platform/ScreenRecordUtils.cpp)、[WindowsScreenRecorder.h](file:///e:/projects/qt_projects/SimpleTrans/src/platform/WindowsScreenRecorder.h)、[WindowsScreenRecorder.cpp](file:///e:/projects/qt_projects/SimpleTrans/src/platform/WindowsScreenRecorder.cpp)、[ScreenRecordSelector.qml](file:///e:/projects/qt_projects/SimpleTrans/qml/components/ScreenRecordSelector.qml)、[RecordingBorderWindow.qml](file:///e:/projects/qt_projects/SimpleTrans/qml/components/RecordingBorderWindow.qml)、[RecordingControlBar.qml](file:///e:/projects/qt_projects/SimpleTrans/qml/components/RecordingControlBar.qml)、[ScreenRecordCoordinator.qml](file:///e:/projects/qt_projects/SimpleTrans/qml/components/ScreenRecordCoordinator.qml)、[RecordingSaveDialog.qml](file:///e:/projects/qt_projects/SimpleTrans/qml/dialogs/RecordingSaveDialog.qml)、[CMakeLists.txt](file:///e:/projects/qt_projects/SimpleTrans/CMakeLists.txt)、[main.cpp](file:///e:/projects/qt_projects/SimpleTrans/src/main.cpp)、[test_landrop.cpp](file:///e:/projects/qt_projects/SimpleTrans/tests/test_landrop.cpp)
- 自动化验证：`LanDropTests::testWindowsScreenRecorderLifecycle`（含 `ffmpeg_yuv444p` 无麦 `2560x1600` 与有麦 `640x480` 完整录屏/暂停/继续/停止/导出）通过，MinGW 全量 13/13 单元测试通过，MSVC2022 Debug 同步验证通过。

---

## REQ-013：局域网远程桌面产品级可用性重构与 GPU 硬件 H.264 视频流

- **当前状态**：`Verified (已验证)`
- **提出时间**：2026-12-16
- **原始需求**：全面重构远程桌面可用性（被控端同意后自动最小化并显示独立置顶停止条、控制端顶部悬浮栏可自动隐藏/收起/拖动、Windows 一键全屏、快捷组合键、Android 双指缩放与快捷键、30s 请求超时、剪贴板发送），并将视频内核升级为 GPU 硬件 H.264 低延迟 60 FPS 流（兼容旧版 JPEG 自动降级）。

### 1. 分层与模块拆分设计
- **UI 层组件化（单文件 < 350 行）**：
  - `qml/components/RemoteHostFloatingBar.qml`：被控端独立置顶、无边框、不抢焦点、可拖拽迷你停止胶囊；同意控制后主窗口自动最小化。
  - `qml/components/RemoteToolbar.qml`：控制端可自动隐藏/一键折叠成顶部极细拉环的悬浮工具栏，支持左右拖动、图钉固定、全屏切换、快捷组合键菜单、剪贴板发送、流畅/原画切换与编解码模式徽标。
  - `qml/components/RemoteKeyboardBar.qml`：底部文字发送栏 + 常用快捷键条（`Esc / Tab / 退格 / Ctrl+C / Ctrl+V / Win / Alt+Tab / 方向键`）。
  - `qml/RemoteDesktopView.qml`：精简为顶层画布骨架，增加 Android 双指捏合缩放（1x~3x）与平移视口、双指滚动与一键重置视角。
- **Core / 协议层**：
  - `src/core/remote/RemoteProtocol.h`：利用 `flags` 第 4 位（`0x10`）标识 Annex-B H.264 帧，17 字节包头零改动；握手 `RemoteControlReq` 携带 `codecs: ["h264", "jpeg"]` 协商，旧端无缝降级。
  - `src/core/remote/RemoteDesktopController.h/.cpp`：增加 30 秒请求超时定时器、组合键发送 `sendKeyCombo()`、剪贴板发送与 H.264/JPEG 能力协商及当前编码器显示。
  - `src/core/remote/RemoteVideoDecoder.h/.cpp`：后台解码线程按包标志自动路由到硬件 H.264 解码器或 JPEG/PNG 解码器，直接输出 `NV12` / `BGRA8888` `QVideoFrame`。
- **Platform 硬件编解码层**：
  - `src/platform/WindowsH264Encoder.h/.cpp`：自动探测 `h264_nvenc → h264_qsv → h264_amf → h264_mf → libx264` 低延迟无 B 帧 Annex-B H.264 编码器，独立读线程切分完整 AU（合并 SPS/PPS + IDR）。
  - `src/platform/WindowsH264Decoder.h/.cpp`：Windows 原生 MediaFoundation `CLSID_CMSH264DecoderMFT` 低延迟硬件解码器，直接输出 NV12。
  - `src/platform/AndroidH264Decoder.h/.cpp`：Android NDK `AMediaCodec` 硬件 H.264 解码器（非 Android 平台空实现隔离）。

---

## REQ-009：聊天记录中的图片支持复制并粘贴到其他应用

- **当前状态**：`Verified (已验证)`
- **提出时间**：2026-12-01
- **原始需求**：聊天记录里的图片可以选择复制，拷贝到其他地方。

### 1. 分层设计
- **Platform 层**：在 [ClipboardBridge.cpp](file:///e:/projects/qt_projects/SimpleTrans/src/platform/ClipboardBridge.cpp) 实现 `copyImageToClipboard(pathOrUrl)`，兼容本地路径、`file://` URL 及 Android `content://` URI，加载为 `QImage` 后写入系统剪贴板。
- **UI 交互层**：
  - **聊天图片气泡右键/长按菜单**：在 [MediaCard.qml](file:///e:/projects/qt_projects/SimpleTrans/qml/components/MediaCard.qml) 与 [MessageRow.qml](file:///e:/projects/qt_projects/SimpleTrans/qml/components/MessageRow.qml) 增加右键与长按事件透传，在 [ChatPane.qml](file:///e:/projects/qt_projects/SimpleTrans/qml/ChatPane.qml) 弹出包含「复制图片」与「查看大图」的快捷菜单。
  - **大图灯箱操作栏**：在 [ImageLightbox.qml](file:///e:/projects/qt_projects/SimpleTrans/qml/components/ImageLightbox.qml) 底部新增「复制图片」按钮，点击即可一键复制并弹出 Toast 提示。

### 2. 变更追溯与验证
- 关联文件：[ClipboardBridge.cpp](file:///e:/projects/qt_projects/SimpleTrans/src/platform/ClipboardBridge.cpp)、[MediaCard.qml](file:///e:/projects/qt_projects/SimpleTrans/qml/components/MediaCard.qml)、[MessageRow.qml](file:///e:/projects/qt_projects/SimpleTrans/qml/components/MessageRow.qml)、[ImageLightbox.qml](file:///e:/projects/qt_projects/SimpleTrans/qml/components/ImageLightbox.qml)、[ChatPane.qml](file:///e:/projects/qt_projects/SimpleTrans/qml/ChatPane.qml)
- 自动化验证：`LanDropTests::testClipboardImageCopyAndPaste` 通过（全量 11/11 单元测试通过）。

---

## REQ-010：Gemini 风格设置界面、渐变色视觉与全局交互动画

- **当前状态**：`Verified (已验证)`
- **提出时间**：2026-12-02
- **原始需求**：参考 Gemini App 设置，增加设置界面并收纳重命名、在线状态等设置，增加渐变色视觉与弹框/输入法/界面跳转交互动画。

### 1. 分层与界面设计
- **主题与持久化**：在 [AndroidHelper.h](file:///e:/projects/qt_projects/SimpleTrans/src/platform/AndroidHelper.h) / [cpp](file:///e:/projects/qt_projects/SimpleTrans/src/platform/AndroidHelper.cpp) 新增 `themeMode`（`system` / `light` / `dark`）持久化属性；升级 [Theme.qml](file:///e:/projects/qt_projects/SimpleTrans/qml/Theme.qml) 引入蓝紫-天蓝-青紫多段渐变色板与柔和深浅色底色层次。
- **独立设置页与主页减负**：
  - 新增 [SettingsPane.qml](file:///e:/projects/qt_projects/SimpleTrans/qml/SettingsPane.qml) 与 [SettingsIdentityCard.qml](file:///e:/projects/qt_projects/SimpleTrans/qml/components/SettingsIdentityCard.qml)，收纳「设备重命名」、「允许附近设备发现（上下线开关）」、「局域网地址展示」与「外观主题切换（跟随系统/浅色/深色）」。
  - 精简 [DeviceListPane.qml](file:///e:/projects/qt_projects/SimpleTrans/qml/DeviceListPane.qml) 顶部本机卡片，仅保留头像/状态点、设备名、地址摘要与右侧「设置」入口按钮。
- **全局交互动画**：
  - **页面跳转**：[Main.qml](file:///e:/projects/qt_projects/SimpleTrans/qml/Main.qml) 移动端 `StackView` 升级为视差滑动+淡入淡出过渡，桌面端设置页采用右侧滑入+淡入过渡，并支持系统返回键关闭设置页。
  - **弹框与浮层**：6 个业务弹窗及 [ImageLightbox.qml](file:///e:/projects/qt_projects/SimpleTrans/qml/components/ImageLightbox.qml) 统一添加缩放+淡入/淡出 `Transition`。
  - **输入法与输入栏**：[ChatPane.qml](file:///e:/projects/qt_projects/SimpleTrans/qml/ChatPane.qml) 监听 `Qt.inputMethod.visible` 与列表高度变化自动滚底；[ChatInputBar.qml](file:///e:/projects/qt_projects/SimpleTrans/qml/components/ChatInputBar.qml) 与 [DeviceListCard.qml](file:///e:/projects/qt_projects/SimpleTrans/qml/components/DeviceListCard.qml) 增加高度平滑过渡、渐变按钮与按压缩放反馈。

### 2. 变更追溯与验证
- 关联文件：[Theme.qml](file:///e:/projects/qt_projects/SimpleTrans/qml/Theme.qml)、[SettingsPane.qml](file:///e:/projects/qt_projects/SimpleTrans/qml/SettingsPane.qml)、[SettingsIdentityCard.qml](file:///e:/projects/qt_projects/SimpleTrans/qml/components/SettingsIdentityCard.qml)、[DeviceListPane.qml](file:///e:/projects/qt_projects/SimpleTrans/qml/DeviceListPane.qml)、[Main.qml](file:///e:/projects/qt_projects/SimpleTrans/qml/Main.qml)、[ChatPane.qml](file:///e:/projects/qt_projects/SimpleTrans/qml/ChatPane.qml)、[ChatInputBar.qml](file:///e:/projects/qt_projects/SimpleTrans/qml/components/ChatInputBar.qml)、[DeviceListCard.qml](file:///e:/projects/qt_projects/SimpleTrans/qml/components/DeviceListCard.qml)、[ImageLightbox.qml](file:///e:/projects/qt_projects/SimpleTrans/qml/components/ImageLightbox.qml)、[AndroidHelper.cpp](file:///e:/projects/qt_projects/SimpleTrans/src/platform/AndroidHelper.cpp)、[CMakeLists.txt](file:///e:/projects/qt_projects/SimpleTrans/CMakeLists.txt)
- 编译与测试：`LanDrop` 全量 QML 缓存编译零错误，`LanDropTests.exe` 11/11 全部通过。

---

## REQ-011：Windows 平台区域截图与截图 OCR 识字

- **当前状态**：`Verified (已验证)`
- **提出时间**：2026-12-02
- **原始需求**：Windows 平台增加截图和截图后 OCR 获取文字功能。

### 1. 分层与实现方案
- **Platform 层**：新增 [WindowsScreenCapture.h](file:///e:/projects/qt_projects/SimpleTrans/src/platform/WindowsScreenCapture.h) / [WindowsScreenCapture.cpp](file:///e:/projects/qt_projects/SimpleTrans/src/platform/WindowsScreenCapture.cpp)，并通过 [AndroidHelper.h](file:///e:/projects/qt_projects/SimpleTrans/src/platform/AndroidHelper.h) / [cpp](file:///e:/projects/qt_projects/SimpleTrans/src/platform/AndroidHelper.cpp) 暴露给 QML：
  - `captureDesktopSnapshot()`：抓取当前鼠标所在屏幕全屏快照并记录逻辑尺寸与 DPI 比例。
  - `cropAndSave()`：按 DPI 比例精确裁剪选区并输出临时 PNG。
  - `recognizeTextAsync()`：通过 `QProcess` 异步调用 Windows 内置 WinRT `Windows.Media.Ocr.OcrEngine`（自动将位图转为 `Bgra8`，UTF-8 输出识别文本），零外部依赖且不阻塞 UI。
- **UI 交互层**：
  - 在 [ChatInputBar.qml](file:///e:/projects/qt_projects/SimpleTrans/qml/components/ChatInputBar.qml)（同时拆分 [ChatInputActionMenu.qml](file:///e:/projects/qt_projects/SimpleTrans/qml/components/ChatInputActionMenu.qml) 保持单文件简洁）左侧新增 Windows 专属「截图 / OCR 识字」按钮。
  - 新增全屏置顶截图遮罩 [ScreenshotOverlay.qml](file:///e:/projects/qt_projects/SimpleTrans/qml/components/ScreenshotOverlay.qml)（抓屏前自动短暂隐藏主窗口、聚光灯暗色遮罩、实时像素尺寸标注、拖拽框选），框选后支持**「放入输入框」**、**「OCR 识字」**、**「复制图片」**与**「取消」**。
  - 新增 OCR 结果弹窗 [OcrResultDialog.qml](file:///e:/projects/qt_projects/SimpleTrans/qml/dialogs/OcrResultDialog.qml)，支持结果编辑、一键**「复制文字」**或**「填入输入框」**。

### 2. 变更追溯与验证
- 关联文件：[WindowsScreenCapture.h](file:///e:/projects/qt_projects/SimpleTrans/src/platform/WindowsScreenCapture.h)、[WindowsScreenCapture.cpp](file:///e:/projects/qt_projects/SimpleTrans/src/platform/WindowsScreenCapture.cpp)、[ScreenshotOverlay.qml](file:///e:/projects/qt_projects/SimpleTrans/qml/components/ScreenshotOverlay.qml)、[OcrResultDialog.qml](file:///e:/projects/qt_projects/SimpleTrans/qml/dialogs/OcrResultDialog.qml)、[ChatInputActionMenu.qml](file:///e:/projects/qt_projects/SimpleTrans/qml/components/ChatInputActionMenu.qml)、[ChatInputBar.qml](file:///e:/projects/qt_projects/SimpleTrans/qml/components/ChatInputBar.qml)、[ChatPane.qml](file:///e:/projects/qt_projects/SimpleTrans/qml/ChatPane.qml)、[Main.qml](file:///e:/projects/qt_projects/SimpleTrans/qml/Main.qml)、[CMakeLists.txt](file:///e:/projects/qt_projects/SimpleTrans/CMakeLists.txt)、[test_landrop.cpp](file:///e:/projects/qt_projects/SimpleTrans/tests/test_landrop.cpp)
- 自动化验证：`LanDropTests::testWindowsScreenCropAndOcr` 通过（全量 12/12 单元测试通过）。

---

## REQ-012：Windows 平台区域/全屏录屏（含录音、悬浮控制条与保存/快传闭环）

- **当前状态**：`Verified (已验证)`
- **提出时间**：2026-12-03
- **原始需求**：Windows 端增加录屏功能，支持选区、暂停/继续、开关录音、实时时长、默认保存至视频文件夹并在结束时让用户确认保存或修改保存地址。

### 1. 产品体验与分层设计
- **Platform 录屏引擎（Windows 专属 YUV 4:4:4 清晰文字管线）**：新增 [FfmpegPipeEncoder.h](file:///e:/projects/qt_projects/SimpleTrans/src/platform/FfmpegPipeEncoder.h) / [FfmpegPipeEncoder.cpp](file:///e:/projects/qt_projects/SimpleTrans/src/platform/FfmpegPipeEncoder.cpp)、[ScreenRecordUtils.h](file:///e:/projects/qt_projects/SimpleTrans/src/platform/ScreenRecordUtils.h) / [ScreenRecordUtils.cpp](file:///e:/projects/qt_projects/SimpleTrans/src/platform/ScreenRecordUtils.cpp) 与 [WindowsScreenRecorder.h](file:///e:/projects/qt_projects/SimpleTrans/src/platform/WindowsScreenRecorder.h) / [WindowsScreenRecorder.cpp](file:///e:/projects/qt_projects/SimpleTrans/src/platform/WindowsScreenRecorder.cpp)：
  - 优先使用本机 `ffmpeg.exe`（`libx264 -pix_fmt yuv444p -crf 15 -preset veryfast`）直接接收原始 BGRA 帧，彻底避免 `NV12`（YUV 4:2:0）色度二次采样造成的桌面文字/ClearType 彩边模糊，并按墙钟节奏补帧确保音画与真实时长一致；若未检测到 `ffmpeg.exe` 则自动降级为 Qt Multimedia `QMediaRecorder`（高码率 8/16/28 Mbps）兜底。
  - 支持 `QAudioSource` 麦克风 PCM 采集与停止时自动 AAC 混流、自动偶数分辨率对齐、鼠标光标叠加录制、暂停/继续无缝时长衔接、默认保存至系统「视频/LanDrop」并记忆上次保存目录，Android 构建完全隔离。
- **完整交互闭环（UI 层组件化）**：
  - **双入口**：首页新增「屏幕录制」快捷卡片（无连接设备时也可随时录屏），聊天输入栏新增录屏按钮（录完可一键发送）。
  - **选区与录前配置**：[ScreenRecordSelector.qml](file:///e:/projects/qt_projects/SimpleTrans/qml/components/ScreenRecordSelector.qml) 支持自由拖拽选区或一键「全屏录制」，并提供 `24/30 FPS` 与麦克风录音开关。
  - **录中无干扰体验**：[RecordingBorderWindow.qml](file:///e:/projects/qt_projects/SimpleTrans/qml/components/RecordingBorderWindow.qml) 在选区外侧提供鼠标穿透边界框（不入画、不挡点击）；[RecordingControlBar.qml](file:///e:/projects/qt_projects/SimpleTrans/qml/components/RecordingControlBar.qml) 提供可拖拽置顶磨砂胶囊（呼吸红点、实时时长、暂停/继续、实时开麦/静音、结束、放弃）。
  - **录后保存与快传闭环**：[RecordingSaveDialog.qml](file:///e:/projects/qt_projects/SimpleTrans/qml/dialogs/RecordingSaveDialog.qml) 展示时长/分辨率/文件大小，支持重命名、修改保存目录、放弃清理、「保存并打开」以及已连接会话时的「保存并发送」；整体生命周期由 [ScreenRecordCoordinator.qml](file:///e:/projects/qt_projects/SimpleTrans/qml/components/ScreenRecordCoordinator.qml) 协调。

### 2. 变更追溯与验证
- 关联文件：[FfmpegPipeEncoder.h](file:///e:/projects/qt_projects/SimpleTrans/src/platform/FfmpegPipeEncoder.h)、[FfmpegPipeEncoder.cpp](file:///e:/projects/qt_projects/SimpleTrans/src/platform/FfmpegPipeEncoder.cpp)、[ScreenRecordUtils.h](file:///e:/projects/qt_projects/SimpleTrans/src/platform/ScreenRecordUtils.h)、[ScreenRecordUtils.cpp](file:///e:/projects/qt_projects/SimpleTrans/src/platform/ScreenRecordUtils.cpp)、[WindowsScreenRecorder.h](file:///e:/projects/qt_projects/SimpleTrans/src/platform/WindowsScreenRecorder.h)、[WindowsScreenRecorder.cpp](file:///e:/projects/qt_projects/SimpleTrans/src/platform/WindowsScreenRecorder.cpp)、[ScreenRecordSelector.qml](file:///e:/projects/qt_projects/SimpleTrans/qml/components/ScreenRecordSelector.qml)、[RecordingBorderWindow.qml](file:///e:/projects/qt_projects/SimpleTrans/qml/components/RecordingBorderWindow.qml)、[RecordingControlBar.qml](file:///e:/projects/qt_projects/SimpleTrans/qml/components/RecordingControlBar.qml)、[ScreenRecordCoordinator.qml](file:///e:/projects/qt_projects/SimpleTrans/qml/components/ScreenRecordCoordinator.qml)、[RecordingSaveDialog.qml](file:///e:/projects/qt_projects/SimpleTrans/qml/dialogs/RecordingSaveDialog.qml)、[CMakeLists.txt](file:///e:/projects/qt_projects/SimpleTrans/CMakeLists.txt)、[main.cpp](file:///e:/projects/qt_projects/SimpleTrans/src/main.cpp)、[test_landrop.cpp](file:///e:/projects/qt_projects/SimpleTrans/tests/test_landrop.cpp)
- 自动化验证：`LanDropTests::testWindowsScreenRecorderLifecycle`（含 `ffmpeg_yuv444p` 无麦 `2560x1600` 与有麦 `640x480` 完整录屏/暂停/继续/停止/导出）通过，MinGW 全量 13/13 单元测试通过，MSVC2022 Debug 同步验证通过。

---

## REQ-013：局域网远程桌面产品级可用性重构与 GPU 硬件 H.264 视频流

- **当前状态**：`Verified (已验证)`
- **提出时间**：2026-12-16
- **原始需求**：全面重构远程桌面可用性（被控端同意后自动最小化并显示独立置顶停止条、控制端顶部悬浮栏可自动隐藏/收起/拖动、Windows 一键全屏、快捷组合键、Android 双指缩放与快捷键、30s 请求超时、剪贴板发送），并将视频内核升级为 GPU 硬件 H.264 低延迟 60 FPS 流（兼容旧版 JPEG 自动降级）。

### 1. 分层与模块拆分设计
- **UI 层组件化（单文件 < 350 行）**：
  - `qml/components/RemoteHostFloatingBar.qml`：被控端独立置顶、无边框、不抢焦点、可拖拽迷你停止胶囊；同意控制后主窗口自动最小化。
  - `qml/components/RemoteToolbar.qml`：控制端可自动隐藏/一键折叠成顶部极细拉环的悬浮工具栏，支持左右拖动、图钉固定、全屏切换、快捷组合键菜单、剪贴板发送、流畅/原画切换与编解码模式徽标。
  - `qml/components/RemoteKeyboardBar.qml`：底部文字发送栏 + 常用快捷键条（`Esc / Tab / 退格 / Ctrl+C / Ctrl+V / Win / Alt+Tab / 方向键`）。
  - `qml/RemoteDesktopView.qml`：精简为顶层画布骨架，增加 Android 双指捏合缩放（1x~3x）与平移视口、双指滚动与一键重置视角。
- **Core / 协议层**：
  - `src/core/remote/RemoteProtocol.h`：利用 `flags` 第 4 位（`0x10`）标识 Annex-B H.264 帧，17 字节包头零改动；握手 `RemoteControlReq` 携带 `codecs: ["h264", "jpeg"]` 协商，旧端无缝降级。
  - `src/core/remote/RemoteDesktopController.h/.cpp`：增加 30 秒请求超时定时器、组合键发送 `sendKeyCombo()`、剪贴板发送与 H.264/JPEG 能力协商及当前编码器显示。
  - `src/core/remote/RemoteVideoDecoder.h/.cpp`：后台解码线程按包标志自动路由到硬件 H.264 解码器或 JPEG/PNG 解码器，直接输出 `NV12` / `BGRA8888` `QVideoFrame`。
- **Platform 硬件编解码层**：
  - `src/platform/WindowsH264Encoder.h/.cpp`：自动探测 `h264_nvenc → h264_qsv → h264_amf → h264_mf → libx264` 低延迟无 B 帧 Annex-B H.264 编码器，独立读线程切分完整 AU（合并 SPS/PPS + IDR）。
  - `src/platform/WindowsH264Decoder.h/.cpp`：Windows 原生 MediaFoundation `CLSID_CMSH264DecoderMFT` 低延迟硬件解码器，直接输出 NV12。
  - `src/platform/AndroidH264Decoder.h/.cpp`：Android NDK `AMediaCodec` 硬件 H.264 解码器（非 Android 平台空实现隔离）。
