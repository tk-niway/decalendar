# decalendar

[English](README.md) | [日本語](README.ja.md) | **简体中文** | [繁體中文](README.zh-Hant.md)

decalendar 是一款 Mac 菜单栏应用，会把日历一直显示在桌面（墙纸）上。
无需打开“日历”应用，看一眼墙纸就能确认日程。

- 显示已添加到 macOS“日历”中的账户（iCloud、Google、Exchange 等）的日程
- 月视图、周视图、即将到来的日程列表和迷你日历
- 在菜单栏显示下一个日程，并可一键加入会议链接（Zoom、Google Meet、Teams、Webex）
- 通过快捷键把日历显示在最前面
- 日历显示在最前面时，可以创建、修改和删除日程
- 可以通过 AI 客户端（Claude Code、Claude Desktop、ChatGPT 等）查看、创建、修改和删除日程（MCP）。默认关闭

## 运行环境

- macOS 26 (Tahoe) 或更高版本
- 日语、英语、简体中文、繁体中文（可在设置中切换，默认跟随 macOS 的语言）

## 安装

1. 从 [Releases](../../releases/latest) 下载 `decalendar-<版本>.dmg`。
2. 打开 DMG，把 `decalendar` 拖到“应用程序”文件夹。
3. 从“应用程序”文件夹启动 decalendar。
4. 当系统请求访问日历时，选择“允许”。

decalendar 是常驻菜单栏的应用，不会显示在 Dock 中。
通过菜单栏的日历图标，可以把日历显示在最前面，或打开设置。

### 如果没有允许访问日历

请在“系统设置”→“隐私与安全性”→“日历”中打开 decalendar。

### 验证下载的 DMG（可选）

要确认 DMG 没有损坏，请把同一个 Release 中的 `decalendar-<版本>.dmg.sha256` 下载到与 DMG 相同的文件夹，然后在该文件夹中（例如 `cd ~/Downloads`）运行：

```bash
shasum -a 256 -c decalendar-<版本>.dmg.sha256
```

要确认 DMG 是由本仓库的发布工作流构建的，请使用 [GitHub CLI](https://cli.github.com/) 在 DMG 所在的文件夹中运行。即使仓库是公开的，也需要先登录 GitHub（`gh auth login`）：

```bash
gh attestation verify decalendar-<版本>.dmg -R tk-niway/decalendar --signer-workflow tk-niway/decalendar/.github/workflows/release.yml
```

## 更新

发布新版本后，应用会自动检查并通知你。
也可以通过菜单栏菜单中的“检查更新…”手动检查。
自动检查和自动安装可以在“设置”→“通用”→“更新”中切换。

## 与 AI 客户端联动

只要对 Claude、ChatGPT 等 AI 客户端说“这周有什么日程？”“明天下午 3 点安排一个会议”，就可以查看、创建、修改和删除日程。
decalendar 作为 MCP（Model Context Protocol）服务器，把 macOS“日历”中的日程提供给 AI 客户端。

### 使用方法

1. 在“设置”→“AI 集成”中，打开“启用 AI 集成”（默认关闭）。
2. 在“允许 AI 执行的操作”中，按操作分别允许创建、修改和删除日程（默认都不允许）。只要 AI 集成已开启，就始终可以读取日程。
3. 在“注册到 AI 客户端”中，注册到你使用的 AI 客户端。
   - **Claude Code**：点按“拷贝命令”，粘贴到终端中运行。
   - **Claude Desktop**：点按“添加到 Claude Desktop”，会打开扩展的安装界面。
   - **ChatGPT**：点按“拷贝命令”，在 ChatGPT 中依次选择“插件”→“MCP”→“添加”，选择 STDIO，输入名称，把命令粘贴到启动命令中并保存（适用于可以添加 MCP 服务器的 ChatGPT 桌面应用）。

注册时使用的是当前正在运行的 decalendar 的位置。如果移动了应用，请重新注册。
在 decalendar 未运行时从 AI 客户端发出操作，decalendar 会自动启动并处理（窗口不会显示在最前面）。

AI 客户端可以使用以下操作：日历列表、日程列表（可按时间段和关键词筛选）、日程详情（备注、参与者、你的回复、会议链接），以及日程的创建、修改和删除。
对于重复日程，修改和删除时可以选择“仅此日程”或“此后所有日程”。与应用中相同，受邀的日程和不可写入的日历中的日程无法修改或删除。

### 工作原理

```
AI 客户端 ─stdio (MCP)─ decalendar-mcp ─Unix 套接字─ decalendar ─ EventKit
```

- 应用附带的小命令 `decalendar-mcp`（位于 `decalendar.app/Contents/MacOS/`）负责与 AI 客户端进行 MCP 通信。
- 日程的读写由 decalendar 本体完成，使用的是授予 decalendar 的日历访问权限。
- 与 decalendar 之间的通信，使用只有同一用户才能访问的 Unix 套接字（`~/Library/Application Support/decalendar/mcp.sock`）。不会开放网络端口。

## 隐私

- 日程在 Mac 内部读取并显示。关闭 AI 集成期间（默认状态），不会向外部发送任何内容。
- 开启 AI 集成后，日程的内容会提供给 AI 客户端。AI 客户端可能会把这些内容发送到 AI 服务。此外，这台 Mac 上的其他应用也可以通过 `decalendar-mcp` 读写日程。创建、修改和删除只接受你在设置中允许的操作。
- 只有在检查更新时，才会获取 GitHub 上的更新信息（appcast.xml）。

## 开发

- 使用 Xcode 26 或更高版本打开 `decalendar.xcodeproj` 并构建。
- 依赖库通过 Swift Package Manager 获取。它们的许可文本汇总在应用的 `Contents/Resources/ThirdPartyLicenses.txt` 中（升级版本时，请连同本文档一起检查）。

  | 库 | 用途 | 许可 |
  |---|---|---|
  | [Sparkle](https://sparkle-project.org/) | 自动更新 | MIT |
  | [MCP Swift SDK](https://github.com/modelcontextprotocol/swift-sdk) | AI 集成（MCP）的通信。仅由辅助程序 `decalendar-mcp` 使用 | Apache-2.0（部分为 MIT） |
  | [swift-system](https://github.com/apple/swift-system) | MCP Swift SDK 的依赖 | Apache-2.0 |
  | [swift-log](https://github.com/apple/swift-log) | MCP Swift SDK 的依赖 | Apache-2.0 |
  | [EventSource](https://github.com/mattt/eventsource) | MCP Swift SDK 的依赖 | MIT |

- 应用目标 `decalendar` 中附带了 AI 集成的辅助程序 `decalendar-mcp`（命令行工具）。与应用共用的代码位于 `MCPShared/`。
- 发布步骤请参阅 [docs/RELEASING.md](docs/RELEASING.md)（日语）。
- 单元测试位于 `decalendarTests/`（Swift Testing）。可以在 Xcode 中通过 Product → Test（⌘U）运行，或使用以下命令运行：

  ```bash
  xcodebuild test \
    -project decalendar.xcodeproj \
    -scheme decalendar \
    -configuration Release \
    -destination "platform=macOS,arch=$(uname -m)" \
    -derivedDataPath build/DerivedData \
    ONLY_ACTIVE_ARCH=NO \
    ENABLE_TESTABILITY=YES \
    SWIFT_ACTIVE_COMPILATION_CONDITIONS='$(inherited) DECALENDAR_TEST_HOOKS' \
    CODE_SIGNING_ALLOWED=NO
  ```

  测试在 Release 配置下运行，因此需要加上 `@testable import` 所需的 `ENABLE_TESTABILITY=YES` 和测试用的条件 `DECALENDAR_TEST_HOOKS`。

- 测试在日本时间（`Asia/Tokyo`）下运行。它由 scheme 的 Test 中的环境变量 `TZ` 固定，因此结果不受运行测试的 Mac 的时区影响。
- 对于 Pull Request，GitHub Actions（Build）会以 Release 配置构建并运行测试。

## 许可

源代码仅供参考而公开。不允许再分发，也不允许分发修改后的版本。详情请参阅 [LICENSE](LICENSE)。
附带的库遵循各自的许可（`ThirdPartyLicenses.txt`）。

## 安全与贡献

请按照 [SECURITY.md](SECURITY.md) 中的方式报告安全漏洞，不要通过公开的 Issue 报告。
欢迎通过 Issue 报告问题和提出需求。目前不接受 Pull Request（[CONTRIBUTING.md](CONTRIBUTING.md)）。
