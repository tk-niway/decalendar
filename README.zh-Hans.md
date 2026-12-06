<p align="center">
  <img src="docs/images/icon.png" width="256" alt="decalendar 应用图标">
</p>

<h1 align="center">decalendar</h1>

<p align="center">
  让日历，直接出现在桌面上。<br>
  一款把日历显示在 Mac 墙纸上的菜单栏应用。
</p>

<p align="center">
  <a href="https://github.com/tk-niway/decalendar/releases/latest"><img src="https://img.shields.io/github/v/release/tk-niway/decalendar" alt="最新版本"></a>
  <img src="https://img.shields.io/badge/macOS-26%2B-blue" alt="macOS 26 或更高版本">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-see%20LICENSE-lightgrey" alt="许可"></a>
</p>

<h3 align="center"><a href="https://github.com/tk-niway/decalendar/releases/latest">下载最新版本</a></h3>

<p align="center">
  <img src="docs/images/hero.jpg" width="900" alt="decalendar 在 Mac 桌面墙纸上显示月视图日历和近期日程列表">
</p>

<p align="center">
  <a href="README.md">English</a> | <a href="README.ja.md">日本語</a> | <b>简体中文</b> | <a href="README.zh-Hant.md">繁體中文</a>
</p>

## 功能

- **始终在墙纸上**：显示月视图或周视图、近期日程列表和迷你日历。点按会直接穿透到桌面（切换月、周等的小按钮除外），桌面图标照常可用。
- **直接使用现有账户**：显示 macOS“日历”中已添加的账户（iCloud、Google、Exchange 等）的日程，无需另外登录。
- **下一个日程显示在菜单栏**：即将开始的日程一目了然（默认从开始前 30 分钟起显示，可在“设置”→“菜单栏”中更改），还可一键加入会议（Zoom、Google Meet、Teams、Webex）。
- **一个快捷键即可置顶**：在任何应用中按 ⌥⇧Space（默认快捷键，可在“设置”→“通用”中更改）就能把日历显示在最前面，再按一次就回到墙纸上。
- **创建和修改日程**：日历显示在最前面时，可以直接创建、修改和删除日程。
- **支持 AI 客户端**：Claude、ChatGPT 等 AI 客户端可以通过 MCP 查看和管理日程。默认关闭。
- **注重隐私**：日程在 Mac 内部读取并显示。除非你开启 AI 集成，否则日程数据不会发送到任何地方。
- **使用你的语言**：支持英语、日语、简体中文和繁体中文。

## 运行环境

- macOS 26 (Tahoe) 或更高版本
- 英语、日语、简体中文、繁体中文（可在“设置”→“通用”→“语言”中切换，默认跟随 macOS 的语言）

## 安装

1. 从 [Releases](https://github.com/tk-niway/decalendar/releases/latest) 下载 `decalendar-<版本>.dmg`。
2. 打开 DMG，把 `decalendar` 拖到“应用程序”文件夹。
3. 从“应用程序”文件夹启动 decalendar。
4. 当系统请求访问日历时，请允许。

decalendar 是常驻菜单栏的应用，不会显示在 Dock 中。
通过菜单栏的日历图标，可以把日历显示在最前面，或打开设置。

如果没有允许访问日历，请在“系统设置”→“隐私与安全性”→“日历”中打开 decalendar。

<details>
<summary>验证下载的 DMG（可选）</summary>

要确认 DMG 没有损坏，请把同一个 Release 中的 `decalendar-<版本>.dmg.sha256` 下载到与 DMG 相同的文件夹，然后在该文件夹中（例如 `cd ~/Downloads`）运行：

```bash
shasum -a 256 -c decalendar-<版本>.dmg.sha256
```

要确认 DMG 是由本仓库的发布工作流构建的，请使用 [GitHub CLI](https://cli.github.com/) 在 DMG 所在的文件夹中运行。即使仓库是公开的，也需要先登录 GitHub（`gh auth login`）：

```bash
gh attestation verify decalendar-<版本>.dmg -R tk-niway/decalendar --signer-workflow tk-niway/decalendar/.github/workflows/release.yml
```

</details>

## 使用方法

- **在墙纸上查看日程。** 日历显示在墙纸之上、所有应用窗口之后。通过日历上的按钮，可以切换月视图和周视图，以及按月、按周翻页。
- **置顶显示。** 按默认快捷键 ⌥⇧Space（或在菜单栏菜单中选择“置顶显示”），就能把日历显示在所有窗口前面。按 ⌥⇧Space 或 Esc 即可回到墙纸（如果正在显示日程详情或表单，Esc 会先关闭它们）。点按其他应用或桌面，也会回到墙纸。快捷键可以在“设置”→“通用”中更改。
- **创建和修改日程。** 日历置顶时，点按日程可查看详情，并可从中修改或删除。新建日程可以双击某一天的空白处、按 ⌘N，或点按标题栏中的“+”按钮。
- **移动和调整大小。** 日历置顶时，拖移标题栏可以移动位置，拖移边缘或角可以调整大小。如果想让新的位置和大小在回到墙纸后继续保留，请选择“保留此布局并返回墙纸”。这是只在更改位置或大小之后，才会出现在应用名称右侧的圆形图钉按钮（颜色为系统强调色）。
- **查看下一个日程。** 菜单栏会显示下一个日程。打开菜单并选择“加入会议（日程名称）”，就能加入该日程的 Zoom、Google Meet、Teams 或 Webex 会议。菜单栏显示的内容可以在“设置”→“菜单栏”中选择。
- **打开设置。** 可通过菜单栏菜单，或按 ⌘, 打开。可以选择要显示的日历、调整外观等。
- **查看使用方法。** 首次启动时，会出现一段简短的指南，介绍如何把日历置顶并设置它的位置和大小。若要再次查看，请在菜单栏菜单中选择“使用方法…”。

<p align="center">
  <img src="docs/images/menubar.png" width="315" alt="菜单栏中显示的下一个日程（Lunch in 45 min）">
</p>

## 更新

发布新版本后，应用会自动检查并通知你。
也可以通过菜单栏菜单中的“检查更新…”手动检查。
自动检查和自动安装可以在“设置”→“通用”→“更新”中切换。

## 与 AI 客户端联动

只要对 Claude、ChatGPT 等 AI 客户端说“这周有什么日程？”“明天下午 3 点安排一个会议”，就可以查看、创建、修改和删除日程。
decalendar 作为 MCP（Model Context Protocol）服务器，把 macOS“日历”中的日程提供给 AI 客户端。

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

<details>
<summary>工作原理</summary>

```
AI 客户端 ─stdio (MCP)─ decalendar-mcp ─Unix 套接字─ decalendar ─ EventKit
```

- 应用附带的小命令 `decalendar-mcp`（位于 `decalendar.app/Contents/MacOS/`）负责与 AI 客户端进行 MCP 通信。
- 日程的读写由 decalendar 本体完成，使用的是授予 decalendar 的日历访问权限。
- 与 decalendar 之间的通信，使用只有同一用户才能访问的 Unix 套接字（`~/Library/Application Support/decalendar/mcp.sock`）。不会开放网络端口。

</details>

## 隐私

- 日程在 Mac 内部读取并显示。关闭 AI 集成期间（默认状态），不会向外部发送任何内容。
- 开启 AI 集成后，日程的内容会提供给 AI 客户端。AI 客户端可能会把这些内容发送到 AI 服务。此外，这台 Mac 上的其他应用也可以通过 `decalendar-mcp` 读写日程。创建、修改和删除只接受你在设置中允许的操作。
- 只有在检查更新时，才会获取 GitHub 上的更新信息（appcast.xml）。

## 常见问题

<details>
<summary>日历上没有显示任何日程。</summary>

首先，请在“系统设置”→“隐私与安全性”→“日历”中确认已允许 decalendar 访问日历。然后在 decalendar 的“设置”→“日历”中，确认想看的日历已在“主日历”（月视图和周视图）和“侧边栏”（近期日程列表）中勾选。

</details>

<details>
<summary>如何显示 Google 或 Outlook 的日程？</summary>

decalendar 显示的是 macOS 中已添加的账户的日程。请把 Google、Microsoft Exchange 等账户添加到“日历”应用，或添加到“系统设置”的“互联网账户”中，它们的日历就会出现在 decalendar 的“设置”→“日历”里。

</details>

<details>
<summary>点按不了墙纸上的日历。</summary>

这是有意的设计。日历位于墙纸上时，点按会穿透到桌面，所以你可以照常使用桌面上的图标和文件。例外是切换月、周和视图的小按钮，这些按钮正下方的桌面图标无法点按。可以在“设置”→“外观”中，或通过菜单栏菜单中的“在墙纸模式下显示按钮”隐藏这些按钮。需要进行其他操作时，请按 ⌥⇧Space（默认快捷键，可在“设置”→“通用”中更改）或在菜单栏菜单中选择“置顶显示”，把日历显示在最前面。要返回墙纸，请按快捷键或 Esc（如果正在显示日程详情或表单，Esc 会先关闭它们），或点按其他应用或桌面。

</details>

<details>
<summary>如何更改日历的位置或大小？</summary>

先把日历置顶，然后拖移标题栏来移动，拖移边缘或角来调整大小。想让新的布局在墙纸上继续保留，请选择“保留此布局并返回墙纸”。它是只在更改位置或大小之后，才会出现在应用名称右侧的圆形图钉按钮（颜色为系统强调色）。如果用按 Esc 等其他方式返回，日历会恢复为原来的布局。

</details>

<details>
<summary>如何卸载 decalendar？</summary>

1. 如果在“设置”→“通用”中打开了“登录时启动”，请先关闭。
2. 从菜单栏菜单中退出 decalendar，然后把“应用程序”文件夹中的 `decalendar` 拖到废纸篓。
3. 如果已注册到 AI 客户端，也请在客户端中移除。Claude Code 请运行 `claude mcp remove --scope user decalendar`；Claude Desktop 和 ChatGPT 请在客户端中删除 decalendar 的条目。
4. 如果还要删除设置和数据，请在终端中运行以下命令（无法撤销）：

   ```bash
   defaults delete jp.co.woube.decalendar
   rm -r ~/Library/Application\ Support/decalendar
   ```

</details>

## 开发

如需从源代码构建或测试，请参阅 [docs/DEVELOPMENT.md](docs/DEVELOPMENT.md)（英文）。

## 安全与贡献

请按照 [SECURITY.md](SECURITY.md) 中的方式报告安全漏洞，不要通过公开的 Issue 报告。
欢迎通过 Issue 报告问题和提出需求。目前不接受 Pull Request（[CONTRIBUTING.md](CONTRIBUTING.md)）。

## 许可

源代码仅供参考而公开。不允许再分发，也不允许分发修改后的版本。详情请参阅 [LICENSE](LICENSE)。
附带的库遵循各自的许可（`ThirdPartyLicenses.txt`）。
