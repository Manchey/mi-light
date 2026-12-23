# Mi Light

<img src="App/Assets.xcassets/AppIcon.appiconset/icon_128x128@2x.png" width="112" height="112" alt="Mi Light logo">

[![macOS Build and Release](https://github.com/Manchey/mi-light/actions/workflows/macos.yml/badge.svg)](https://github.com/Manchey/mi-light/actions/workflows/macos.yml)

**Mac 上的米家智能家居控制面板。**

无需部署 Home Assistant，使用米家 App 扫码即可同步家庭、房间和设备。通过原生 macOS 菜单栏、独立窗口、桌面与通知中心小组件，以及系统控制中心，随手开关灯光、空调和其他兼容设备。

`Swift 6` · `SwiftUI` · `AppKit` · `WidgetKit` · `App Intents` · `MIT`

[English](README.en.md) · [功能介绍](#主要功能) · [安装](#构建与安装) · [设备支持](#设备支持) · [隐私与协议](#隐私与协议)

> Mi Light 是面向学习与技术交流的非官方开源项目，当前采用社区维护的米家云端接口。项目独立于小米和 Apple，未取得其官方授权或认证。云端接口和设备兼容性可能发生变化，使用前请了解[米家软件许可及服务协议](https://g.home.mi.com/views/user-terms.html?locale=zh-CN&type=userLicense)。

## 界面预览

以下截图均由实际 SwiftUI 界面配合模拟设备生成，方便了解功能和视觉效果。

### 独立设备面板

<img src="docs/screenshots/standalone-panel.png" width="900" alt="Mi Light 浅色独立设备面板，侧栏包含房间和筛选，设备卡片直接显示控制属性">

原生侧边栏支持按房间、收藏和开启状态查看设备。设备卡片采用等高对齐，橙色开关突出开启状态，常用参数直接调整，无需进入详情页。

### 菜单栏快速控制、桌面与通知中心小组件

<table>
<tr>
<td align="center"><strong>菜单栏控制面板</strong></td>
<td align="center"><strong>WidgetKit 交互小组件</strong></td>
</tr>
<tr>
<td valign="top"><img src="docs/screenshots/menu-panel.png" width="360" alt="菜单栏收藏设备和房间筛选"></td>
<td valign="top"><img src="docs/screenshots/widget.png" width="340" alt="中号设备小组件，显示电源和开启状态"><br><img src="docs/screenshots/widget-single.png" width="158" alt="自选单设备小组件"><br><br>直接在系统桌面或通知中心操作电源，操作完成后请求更新状态。</td>
</tr>
</table>

### 家庭环境与自定义组合场景

<img src="docs/screenshots/environment.png" width="760" alt="使用模拟数据展示温度、湿度与 PM2.5 的历史趋势">

<img src="docs/screenshots/scene-editor.png" width="440" alt="自定义组合场景编辑器，为跨房间设备分别指定电源状态">

### 深色模式与自定义图标

<img src="docs/screenshots/standalone-panel-dark.png" width="900" alt="Mi Light 深色设备面板">

<img src="docs/screenshots/device-icons.png" width="540" alt="设备图标选择界面，支持 SF Symbols 预设和搜索">

## 主要功能

- **扫码登录** — 选择米家服务器地区，通过手机确认登录，自动同步家庭、房间和设备。房间归属每分钟刷新，完整设备列表每五分钟同步。
- **独立窗口** — 可调整大小，按房间自动排列，支持收藏、开启中筛选及原生工具栏搜索，可自定义跨房间的设备组合场景。
- **菜单栏** — 房间分组、收藏优先排序、紧凑显示、原地展开控制，可隐藏应用图标、选择彩色或黑白样式，或设置点击直接打开独立窗口。彩色图标在有设备开启时点亮橙色。macOS 26 上采用原生 Regular Liquid Glass 磨砂浮窗及系统控件。
- **电视控制** — 根据设备 MIoT 能力显示音量、静音、输入源和关机。
- **场景** — 在独立窗口或菜单栏自定义跨房间设备组合，为每台指定开或关，也可以同步执行米家手动场景。
- **环境数据** — 显示可读取的温度、湿度、PM2.5 等数值，每分钟刷新，每五分钟记录本地历史，查看近 24 小时趋势。
- **交互小组件** — 支持收藏设备和独立自选设备两种组件，可分别配置每个桌面或通知中心组件，直接后台控制。
- **控制中心（macOS 26+）** — 将单个设备添加到系统控制中心或菜单栏，显示其电源状态并直接切换。
- **统一设备图标** — 内置 102 种 SF Symbols 预设，也支持输入系统符号名称，设定后跨面板、小组件及控制中心使用。
- **快捷指令** — 通过 App Intents 切换或设置设备电源。

## 设备支持

| 设备类型 | 当前可用能力 |
| --- | --- |
| 灯具、台灯、屏幕挂灯 | 电源、亮度、色温 |
| 空调 | 电源、设定温度、模式、风速 |
| 空气净化器 | 电源、模式、风速、PM2.5 读数 |
| 智能插座及兼容开关 | 电源、设备提供的功率读数 |

实际控制项目根据设备声明的 MIoT Spec 属性、读写权限、型号和固件动态生成。当前优先通过云端控制。局域网直连、场景执行、多账号和更多设备类型仍需进一步适配。

## 构建与安装

### 直接下载

前往 [GitHub Releases](https://github.com/Manchey/mi-light/releases/latest) 下载 `MiLight-版本号-universal.dmg`。打开镜像并将 `MiLight.app` 拖入「应用程序」即可，无需安装器或额外运行时。通用包支持 Apple Silicon 和 Intel Mac。

当前发布包采用临时签名，尚未完成 Apple 公证。首次打开时 macOS 可能会要求在「系统设置 → 隐私与安全性」中确认打开。请先核对 Releases 附带的 SHA-256 校验文件。

### 从源码构建

| 项目 | 要求 |
| --- | --- |
| macOS | 14 (Sonoma) 或更新版本 |
| 控制中心 | macOS 26 (Tahoe) 或更新版本 |
| Xcode | 26 或更新版本，Swift 6 |

克隆或下载本仓库后，在项目目录运行：

```bash
xcodebuild -project MiLight.xcodeproj -scheme MiLight -configuration Debug -derivedDataPath build build
mkdir -p ~/Applications
ditto build/Build/Products/Debug/MiLight.app ~/Applications/MiLight.app
open ~/Applications/MiLight.app
```

如需从 `project.yml` 重新生成工程，可先安装 XcodeGen 并执行 `xcodegen generate`。运行时无需 Python、Home Assistant 或独立后台服务器。

本地开发包采用临时签名。面向其他 Mac 的正式安装包需配置 Developer ID 签名、App Group 及扩展授权，并完成 Apple 公证。Homebrew Cask 尚在规划中。

## 快速上手

1. 打开 Mi Light，选择服务器地区，使用手机米家 App 扫码确认。
2. 在侧边栏选择家庭或房间，直接通过设备卡片调整属性。
3. 点击星标将常用设备加入收藏，点击设备图标可自定义显示符号。
4. 在 macOS 通知中心或桌面执行「编辑小组件」，搜索 Mi Light。选择「收藏设备」自动显示星标设备，或添加「自选设备」并在组件编辑菜单中选择设备。小号组件选择一台设备可显示独立的大图标与开关。
5. macOS 26 及之后，在控制中心选择「编辑控制」，搜索 **Mi Light · 米家设备开关**，添加后从设备列表选定设备，名称和图标自动同步主界面设置。小号圆形控件显示图标，中号或大号可显示设备名称。
6. 在独立窗口「账号与设置」中管理登录、菜单栏可见性和打开方式。可使用 ⌘, 直接打开设置，⌘F 搜索设备。设备卡片支持亮度、色温连续滑动调节及右键收藏置顶。隐藏图标后，可通过 Finder 或 Spotlight 再次打开 Mi Light。

如果控件图库暂未刷新，可先打开并关闭一次「编辑小组件」，然后重新进入「编辑控制」。小组件的定期刷新由 macOS 调度，执行控制后应用会主动请求刷新。

## 隐私与协议

- 使用 macOS Keychain 保存登录会话，应用需要这些会话向米家云端发起用户授权的设备请求。
- 设备名称、房间、状态和自定义图标等信息保存在本地 App Group 快照中，供 WidgetKit 与后台控制使用。快照不包括账号认证 Token。
- 文档截图及测试使用模拟数据。提交代码、日志或截图前应移除实际账号、设备 ID、家庭信息、Token 和签名材料。
- 设备能力依据[小米 MIoT Spec 规范](https://iot.mi.com/v2/new/doc/introduction/knowledge/spec)解析，属性写入采用服务/属性标识和规格声明的访问权限。当前云端登录和设备请求使用社区实现的非公开客户端接口，MIoT Spec 的公开文档并不授予这些云端接口的访问或发布授权。
- 小米的[软件许可及服务协议](https://g.home.mi.com/views/user-terms/user_license/zh/user_license.md)包含对未经授权的第三方客户端及其发布传播的限制。请了解适用条款。MIT 许可证授予本项目代码的使用权，第三方网络服务、商标和协议的权限由其各自权利人决定。

## 本地诊断

在独立窗口「账号与设置」中打开诊断日志文件夹。日志记录应用启动、界面切换、设备刷新、场景操作、WidgetKit 请求和执行结果。主线程长时间无响应时会尝试生成线程采样文件。日志按应用和扩展分别滚动保留，诊断文件仅保存在本机，结构化日志不写入米家凭据、Token、设备名称或设备 ID。

## 开发与测试

GitHub Actions 在推送 `main` 或提交 Pull Request 后自动在 Apple Silicon 和 Intel runner 上运行测试，并构建通用 DMG。每次成功构建都提供 Actions Artifact；`main` 上出现新的应用版本号时，会自动创建对应的 GitHub Release 及 SHA-256 校验文件。已发布版本保留原有安装包。发布新版本时更新 `project.yml` 中主应用和两个扩展的版本及构建号，执行 `xcodegen generate`，提交并推送生成的工程和 plist。

本地打包可执行 `scripts/build-dmg.sh`，DMG 输出到 `dist/`。

```bash
xcodebuild -project MiLight.xcodeproj -scheme MiLight -configuration Debug -derivedDataPath build test
```

测试涵盖模拟扫码登录、设备状态序列化、图标选择、收藏顺序、后台控制请求及结果回执。开发者可选择运行独立的真实二维码票据测试；该测试不访问用户账号。

| 目录 | 职责 |
| --- | --- |
| `App/` | SwiftUI / AppKit 控制面板、设置、扫码登录和设备控制 |
| `Shared/` | 设备模型、状态快照、App Intents 和后台请求 |
| `Widget/` | WidgetKit 桌面及通知中心组件 |
| `Controls/` | macOS 26 控制中心扩展 |
| `Vendor/MijiaCore/` | 固定版本的社区米家协议核心 |
| `Tests/` | 模型、控制和登录测试 |

## 致谢与许可证

Mi Light 使用 [MIT License](LICENSE)。项目复用 [MenuBarHome（原 MenuBarMijia）](https://github.com/jryang2026-code/MenuBarHome) 的 MijiaCore 模块，保留原作者版权及 MIT 许可证。感谢其扫码登录和 MIoT 设备适配工作，以及相关智能家居开源项目的技术探索。

详细代码来源、固定版本和许可证见 [第三方声明](THIRD_PARTY_NOTICES.md)。

### 权利人联系

项目旨在促进技术学习和交流，尊重第三方的知识产权及服务规则。如权利人认为本项目中的内容涉及其合法权益，请通过 GitHub Issues 联系维护者，说明相关内容及依据。维护者将及时核实，并在确认问题后立即移除相关内容或采取必要的下架措施。
