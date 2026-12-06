# decalendar

**English** | [日本語](README.ja.md) | [简体中文](README.zh-Hans.md) | [繁體中文](README.zh-Hant.md)

decalendar is a menu bar app for Mac that always shows your calendar on the desktop, on top of your wallpaper.
You can check your events just by looking at the wallpaper, without opening the Calendar app.

- Shows events from the accounts already set up in macOS Calendar (iCloud, Google, Exchange, and more)
- Month view and week view, an upcoming events list, and a mini calendar
- Shows your next event in the menu bar, and joins meeting URLs (Zoom, Google Meet, Teams, Webex) with one click
- Brings the calendar to the front with a hotkey
- While the calendar is in front, you can create, edit, and delete events
- AI clients (Claude Code, Claude Desktop, ChatGPT, and others) can check, create, edit, and delete events through MCP. This is off by default

## Requirements

- macOS 26 (Tahoe) or later
- English, Japanese, Simplified Chinese, and Traditional Chinese (switch in Settings; the default follows your macOS language)

## Installation

1. Download `decalendar-<version>.dmg` from [Releases](../../releases/latest).
2. Open the DMG and drag `decalendar` into the Applications folder.
3. Launch decalendar from the Applications folder.
4. When it asks for access to your calendars, choose "Allow".

decalendar lives in the menu bar, so it does not appear in the Dock.
From the calendar icon in the menu bar, you can bring the calendar to the front or open Settings.

### If you did not allow access to your calendars

Turn on decalendar in System Settings → Privacy & Security → Calendars.

### Verifying the download (optional)

To check that the DMG is intact, download `decalendar-<version>.dmg.sha256` from the same release into the same folder as the DMG, then run the following in that folder (for example, `cd ~/Downloads`):

```bash
shasum -a 256 -c decalendar-<version>.dmg.sha256
```

To check that the DMG was built by this repository's release workflow, run the following in the folder that contains the DMG, using the [GitHub CLI](https://cli.github.com/). It requires you to be logged in to GitHub (`gh auth login`), even though the repository is public:

```bash
gh attestation verify decalendar-<version>.dmg -R tk-niway/decalendar --signer-workflow tk-niway/decalendar/.github/workflows/release.yml
```

## Updates

When a new version is released, the app checks for it automatically and lets you know.
You can also check manually with "Check for Updates…" in the menu bar menu.
Automatic checking and automatic installation can be switched in Settings → General → Updates.

## Working with AI clients

Just ask an AI client such as Claude or ChatGPT, "What's on my calendar this week?" or "Add a meeting tomorrow at 3 PM", and it can check, create, edit, and delete events.
decalendar acts as an MCP (Model Context Protocol) server and gives the events in macOS Calendar to the AI client.

### How to use

1. In Settings → AI Integration, turn on "Enable AI Integration" (it is off by default).
2. Allow creating, editing, and deleting events one action at a time, in "Allowed AI Actions" (none are allowed by default). Reading events is always allowed while AI Integration is on.
3. In "Register with AI Clients", register with the AI client you use.
   - **Claude Code**: Click "Copy Command", paste it into a terminal, and run it.
   - **Claude Desktop**: Click "Add to Claude Desktop" to open the extension installation screen.
   - **ChatGPT**: Click "Copy Command", then in ChatGPT go to Plugins → MCP → Add, choose STDIO, enter a name, paste the command into the launch command field, and save. (This applies to the ChatGPT desktop app, which can add MCP servers.)

The registration uses the location of the decalendar that is running now. If you move the app, register again.
If an AI client sends a request while decalendar is not running, decalendar launches and handles it (its window does not come to the front).

AI clients can use these operations: list calendars, list events (filtered by period and keyword), get event details (notes, attendees, your response, meeting URL), and create, edit, and delete events.
For recurring events, you can choose "This Event" or "Future Events" when editing or deleting. As in the app, you cannot edit or delete events you were invited to, or events in calendars you cannot write to.

### How it works

```
AI client ─stdio (MCP)─ decalendar-mcp ─Unix socket─ decalendar ─ EventKit
```

- A small command bundled with the app, `decalendar-mcp` (in `decalendar.app/Contents/MacOS/`), talks MCP with the AI client.
- decalendar itself reads and writes the events, using the calendar access permission granted to decalendar.
- decalendar and `decalendar-mcp` talk over a Unix socket that only the same user can use (`~/Library/Application Support/decalendar/mcp.sock`). No network port is opened.

## Privacy

- Events are read and shown inside your Mac. While AI Integration is off (the default), nothing is sent outside.
- When you turn on AI Integration, the contents of your events are given to the AI client. The AI client may send them to its AI service. Other apps on this Mac can also read and write events through `decalendar-mcp`. Creating, editing, and deleting are accepted only for the actions you allowed in Settings.
- The app fetches the update information on GitHub (appcast.xml) only when it checks for updates.

## Development

- Open `decalendar.xcodeproj` in Xcode 26 or later and build it.
- Dependencies are fetched with Swift Package Manager. Their licenses are collected in the app's `Contents/Resources/ThirdPartyLicenses.txt` (review this document together with it when you update a version).

  | Library | Purpose | License |
  |---|---|---|
  | [Sparkle](https://sparkle-project.org/) | Automatic updates | MIT |
  | [MCP Swift SDK](https://github.com/modelcontextprotocol/swift-sdk) | AI integration (MCP) communication. Used only by the helper `decalendar-mcp` | Apache-2.0 (partly MIT) |
  | [swift-system](https://github.com/apple/swift-system) | Dependency of the MCP Swift SDK | Apache-2.0 |
  | [swift-log](https://github.com/apple/swift-log) | Dependency of the MCP Swift SDK | Apache-2.0 |
  | [EventSource](https://github.com/mattt/eventsource) | Dependency of the MCP Swift SDK | MIT |

- The app target `decalendar` bundles the AI integration helper `decalendar-mcp` (a command line tool). The code shared with the app is in `MCPShared/`.
- For the release procedure, see [docs/RELEASING.md](docs/RELEASING.md) (written in Japanese).
- Unit tests are in `decalendarTests/` (Swift Testing). Run them with Product → Test (⌘U) in Xcode, or with the following command:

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

  The tests run in the Release configuration, so `ENABLE_TESTABILITY=YES`, which `@testable import` needs, and the test condition `DECALENDAR_TEST_HOOKS` are added.

- The tests run in Japan time (`Asia/Tokyo`). It is fixed by the `TZ` environment variable in the scheme's Test action, so the results do not depend on the time zone of the Mac running them.
- On pull requests, GitHub Actions (Build) builds in the Release configuration and runs the tests.

## License

The source code is published for reference. Redistribution, and distribution of modified versions, are not allowed. See [LICENSE](LICENSE) for details.
The bundled libraries follow their own licenses (`ThirdPartyLicenses.txt`).

## Security and contributing

Please report security vulnerabilities as described in [SECURITY.md](SECURITY.md), not through public issues.
Bug reports and feature requests are welcome as issues. Pull requests are not accepted at this time ([CONTRIBUTING.md](CONTRIBUTING.md)).
