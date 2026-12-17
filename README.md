# Lanora — 局域网极速快传、远程桌面与本地 AI 效率助手

**Lanora** 是一款基于 **Qt 6 / QML / C++20** 开发的跨平台（**Windows** & **Android**）局域网协同与效率工具。无需连接外网、无需中心服务器、无需登录账号，同一 Wi-Fi / 局域网下的设备打开即可自动发现彼此，实现极速文件直传、双向测速、低延迟远程桌面、多人局域网群聊，以及 Windows 端的截图录屏、文档/PDF OCR 识别与本地 Ollama AI 翻译。

---

## 界面预览

### 1. 局域网快传与聊天（1v1 直传 / 双向测速 / 远程桌面入口）
![局域网快传与聊天](docs/screenshots/chat_transfer.png)

### 2. 本地 AI 翻译与代码起名（接入本地 Ollama 模型）
![本地 AI 翻译与代码起名](docs/screenshots/local_translate.png)

### 3. 文档与图片 OCR 识别（支持 PDF、表格与 LaTeX 公式导出 Markdown）
![文档与图片 OCR 识别](docs/screenshots/document_ocr.jpg)

### 4. 全局设置与 AI 引擎配置（支持全局划词翻译与截图快捷键）
![全局设置与 AI 引擎配置](docs/screenshots/settings_ai.jpg)

---

## 核心功能

### 1. 局域网自动发现与可见性控制
- **零配置自动发现**：通过局域网 UDP 广播（端口 `45454`）自动扫描并展示同一网络内的在线设备与公开群组，支持自定义绑定网卡。
- **一键上线 / 下线开关**：在设置中支持切换上线与下线状态，关闭后立即向局域网广播下线通知并从附近设备列表隐藏。
- **自定义设备昵称**：点击首页顶部本机卡片即可随时修改设备名称（实时同步至局域网其他设备与已打开的聊天窗口），并按唯一设备 ID 生成莫兰迪色系头像。

### 2. 1v1 极速传输、聊天与双向测速
- **文字与图片消息**：支持即时文字消息、聊天内图片缩略图预览及全屏灯箱查看大图（支持双指/滚轮缩放、复制图片与保存）。
- **满带宽大文件直传**：基于 13 字节二进制帧协议与 **512 KB 分块 + 4 MB TCP 缓冲**流式传输（TCP 端口 `45455` 起自适应分配），不爆内存、实时显示传输进度。
- **局域网双向测速**：聊天顶栏支持一键纯内存 32 MB 突发测速，实时测定双方上行/下行带宽（MB/s 与 Mbps）及往返延迟（RTT）。
- **桌面端快捷操作**：Windows 端支持直接**拖放文件/图片**到聊天窗口发送，也支持 `Ctrl+V` 直接粘贴剪贴板文字或截图发送。

### 3. 跨端低延迟远程桌面（Windows 被控，Windows / Android 控制）
- **GPU 硬件 H.264 + JPEG 智能兜底**：Windows 被控端采用 DXGI 桌面复制 + 硬件 H.264 编码（自动探测 `NVENC / QSV / AMF / libx264`），Windows 端使用 MediaFoundation、Android 端使用 NDK `AMediaCodec` 硬件解码，支持流畅（720p）/ 高清（1080p）/ 原画（2K 无缩放）三档切换。
- **沉浸式交互体验**：被控端同意后主窗口自动最小化并弹出独立置顶可拖动停止胶囊；控制端提供可自动隐藏/固定/拖动的极简悬浮顶栏、高级诊断浮层、快捷组合键与剪贴板文字发送。
- **移动端专项适配**：Android 进入远程桌面自动切换传感器横屏，支持双指捏合缩放（1x ~ 3.5x）、平移视口与底部快捷按键条。

### 4. 局域网群聊（Host-Relay 模式）
- **快速建群与加入**：任意设备可点击 `+ 新建群聊` 创建群组，支持设置可选 **4 位数字口令** 或 **免确认直接加入**。
- **入群审批与主动邀请**：未开启免确认的群聊由群主弹窗审批申请；群主也可在成员面板中直接勾选在线设备发起入群邀请。
- **群文件按需拉取**：群聊中的大文件由群主广播轻量化元数据，群成员按需点击下载时直接向发送方建立点对点流式拉取，避免占用群主上行带宽。

### 5. 桌面效率工具：截图、录屏、OCR 与本地翻译（Windows）
- **区域截图与录屏**：支持全局快捷键区域截图（`Alt+S`）与区域/全屏录屏（`ffmpeg yuv444p` 清晰文字编码 + 麦克风录音），支持截图后直接 OCR、翻译、复制或发送至聊天。
- **文档 / PDF OCR**：支持拖入图片或 PDF 文件批量识别，精准还原标题、表格与 LaTeX 数学公式为 Markdown 文档并自动保存。
- **本地 AI 翻译与代码起名**：接入本地 Ollama（默认 `http://127.0.0.1:11434`），支持多语言文本翻译、代码标识符/Git 分支名智能推荐、划词翻译全局快捷键（`Alt+X`）与自定义模型参数。
- **系统托盘后台常驻**：关闭主窗口默认最小化到 Windows 系统托盘，全局快捷键截图与划词翻译持续后台待命。

### 6. 移动端体验与后台保活（Android）
- **Android 后台防断联**：内置轻量级 Android 前台保活服务（`LanDropKeepAliveService`），切到后台时保持局域网连接与消息接收不中断，划掉任务卡片自动退出清理。
- **系统级文件读写**：接入 Android 原生 `ACTION_OPEN_DOCUMENT` 文件选择器与 `MediaStore` 媒体库自动去重导出，接收图片/文件后可直接查看或打开。
- **手势与返回键适配**：手机窄屏模式下进入聊天二级页面或远程桌面时，系统侧滑返回或点击返回键会平滑退回上一级，不会直接退出桌面。

---

## 安装与使用

### Windows 端
1. 获取安装包 `Lanora-Setup-1.3.0.exe`（位于 `installer/output/` 或发布页）。
2. 双击运行安装向导，选择安装目录（默认安装至 `%LOCALAPPDATA%\Lanora`，无需管理员权限），按需勾选桌面与开始菜单快捷方式即可完成安装。
3. 卸载可通过开始菜单中的「卸载 Lanora」或 Windows「设置 → 应用 → 已安装的应用」完成。

### Android 端
1. 获取安装包 `Lanora-Android-1.3.0-debug.apk` 并安装到手机。
2. 确保手机与电脑/其他手机连接在**同一局域网（同一 Wi-Fi 或同一路由器网段）**。
3. 首次启动时请允许「本地网络权限」（Android 17+ 设备必需）与「通知权限」（用于后台保活与新消息提醒）。

### 日常操作指南
- **修改设备名称**：点击首页顶部本机头像/名称区域，输入新名称确认即可。
- **开始 1v1 传输 / 测速 / 远程控制**：在「附近设备」列表中点击目标设备，进入对话页后可直接发文字、选图片/文件（Windows 支持拖入文件或 `Ctrl+V` 粘贴），或点击顶栏「测速」「远程桌面」。
- **创建或加入群聊**：在首页「群聊」区域点击 `+ 新建群聊`，或点击附近设备发布的群卡片申请加入。
- **本地 OCR 与翻译**：通过左侧导航栏切换「文档 OCR」或「本地翻译」，或在任意界面使用全局快捷键（默认 `Alt+S` 截图、`Alt+X` 划词翻译）。

---

## 项目结构

```text
SimpleTrans/
├── src/
│   ├── main.cpp                  # 应用入口、QML 上下文绑定与生命周期管理
│   ├── core/
│   │   ├── Protocol.h            # 二进制帧头定义与消息类型常量
│   │   ├── PacketCodec.*         # 13B 帧编解码与零拷贝游标粘包/半包解析
│   │   ├── DeviceDiscovery.*     # UDP 45454 局域网发现、上线下线与群摘要广播
│   │   ├── remote/               # RemoteProtocol / RemoteVideoDecoder / RemoteDesktopController
│   │   ├── model/                # MessageListModel / NearbyGroupModel / GroupMemberListModel
│   │   └── session/              # PeerSession / SpeedTest / TransferManager / GroupRoom / GroupManager
│   └── platform/                 # DXGI 抓屏、H.264 编解码、输入注入、录屏、Ollama、托盘与 Android JNI 桥接
├── qml/
│   ├── Theme.qml                 # 浅色 / 深色自适应主题与莫兰迪头像色板
│   ├── Main.qml                  # 响应式双栏（桌面）/ StackView（移动）主框架
│   ├── DeviceListPane.qml        # 本机状态栏、群聊与附近设备列表
│   ├── ChatPane.qml              # 对话消息流、输入栏、测速与成员/图片浮层调度
│   ├── RemoteDesktopView.qml     # 远程桌面画布、双指缩放与键鼠触控转发
│   ├── DocumentOcrPane.qml       # 文档 / PDF OCR 识别与 Markdown 预览导出
│   ├── TranslatePane.qml         # 本地 AI 文本翻译与代码起名工作台
│   ├── SettingsPane.qml          # 网络、录制、AI 引擎与快捷键设置
│   ├── components/               # 悬浮工具栏、设置浮层、气泡、文件卡片等独立 UI 组件
│   └── dialogs/                  # 改名、新建群聊、入群口令、远程请求、AI 高级设置等独立弹窗
├── docs/screenshots/             # README 界面预览截图
├── android/                      # AndroidManifest.xml、应用图标与 LanDropKeepAliveService.java
├── installer/                    # Windows 单文件安装向导源码与多平台一键打包脚本
├── tests/                        # QtTest 自动化单元测试套件
└── request.md                    # 需求追踪与变更日志
```

---

## 开发者构建与打包

### 环境要求
- **Qt 6.5+**（当前验证环境为 **Qt 6.12.0 MinGW 64-bit**）
- **CMake 3.21+**、**C++20** 编译器（MinGW GCC 13+）
- 如需编译 Android APK：Android SDK + NDK `27.2.12479018` + JDK 17

### 编译与运行单元测试（Windows）
```powershell
$env:Path = "F:\Qt\Tools\mingw1310_64\bin;F:\Qt\6.12.0\mingw_64\bin;F:\Qt\Tools\CMake_64\bin;" + $env:Path

cmake -S . -B build/landrop_mingw -G "MinGW Makefiles" -DCMAKE_BUILD_TYPE=Debug
cmake --build build/landrop_mingw -j 8

# 运行全量自动化单元测试
.\build\landrop_mingw\LanDropTests.exe
```

### 一键打包多平台分发产物
运行以下命令会自动完成 Release 编译、`windeployqt` 依赖收集、生成 Windows 单文件图形化安装程序，并自动搜集最新编译的 Android APK 到 `installer/output/`：

```powershell
powershell -ExecutionPolicy Bypass -File .\installer\build_installer.ps1
```

输出目录 `installer/output/` 包含：
- `Lanora-Setup-1.3.0.exe` — Windows 单文件图形化安装程序
- `Lanora-Android-1.3.0[-debug].apk` — 最新 Android APK 安装包
