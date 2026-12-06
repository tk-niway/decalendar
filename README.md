<p align="center">
  <img src="docs/images/icon.png" width="256" alt="decalendar app icon">
</p>

<h1 align="center">decalendar</h1>

<p align="center">
  Your calendar, right on your desktop.<br>
  A menu bar app for Mac that shows your calendar on top of your wallpaper.
</p>

<p align="center">
  <a href="https://github.com/tk-niway/decalendar/releases/latest"><img src="https://img.shields.io/github/v/release/tk-niway/decalendar" alt="Latest release"></a>
  <img src="https://img.shields.io/badge/macOS-26%2B-blue" alt="macOS 26 or later">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-see%20LICENSE-lightgrey" alt="License"></a>
</p>

<h3 align="center"><a href="https://github.com/tk-niway/decalendar/releases/latest">Download the latest version</a></h3>

<p align="center">
  <img src="docs/images/hero.jpg" width="900" alt="decalendar showing a month calendar with an upcoming events list on a Mac desktop wallpaper">
</p>

<p align="center">
  <b>English</b> | <a href="README.ja.md">日本語</a> | <a href="README.zh-Hans.md">简体中文</a> | <a href="README.zh-Hant.md">繁體中文</a>
</p>

## Features

- **Always on your wallpaper**: a month or week view, an upcoming events list, and a mini calendar. Clicks go straight through to your desktop (except on a few small navigation buttons), so your icons keep working.
- **Your accounts, already set up**: shows events from the accounts in macOS Calendar (iCloud, Google, Exchange, and more). There is nothing to sign in to.
- **Next event in the menu bar**: see what is coming up (by default from 30 minutes before it starts; change this in Settings → Menu Bar), and join a meeting (Zoom, Google Meet, Teams, Webex) with one click.
- **One hotkey to bring it forward**: press ⌥⇧Space (the default; you can change it in Settings → General) from any app to put the calendar in front, and press it again to send it back to the wallpaper.
- **Create and edit events**: while the calendar is in front, add, change, and delete events right there.
- **Ready for AI clients**: Claude, ChatGPT, and other AI clients can check and manage your events through MCP. It is off by default.
- **Private by design**: events are read and shown on your Mac, and your event data is not sent anywhere unless you turn on AI integration.
- **In your language**: English, Japanese, Simplified Chinese, and Traditional Chinese.

## Requirements

- macOS 26 (Tahoe) or later
- English, Japanese, Simplified Chinese, and Traditional Chinese (switch in Settings → General → Language; the default follows your macOS language)

## Installation

1. Download `decalendar-<version>.dmg` from [Releases](https://github.com/tk-niway/decalendar/releases/latest).
2. Open the DMG and drag `decalendar` into the Applications folder.
3. Launch decalendar from the Applications folder.
4. When it asks for access to your calendars, allow it.

decalendar lives in the menu bar, so it does not appear in the Dock.
From the calendar icon in the menu bar, you can bring the calendar to the front or open Settings.

If you did not allow access to your calendars, turn on decalendar in System Settings → Privacy & Security → Calendars.

<details>
<summary>Verifying the download (optional)</summary>

To check that the DMG is intact, download `decalendar-<version>.dmg.sha256` from the same release into the same folder as the DMG, then run the following in that folder (for example, `cd ~/Downloads`):

```bash
shasum -a 256 -c decalendar-<version>.dmg.sha256
```

To check that the DMG was built by this repository's release workflow, run the following in the folder that contains the DMG, using the [GitHub CLI](https://cli.github.com/). It requires you to be logged in to GitHub (`gh auth login`), even though the repository is public:

```bash
gh attestation verify decalendar-<version>.dmg -R tk-niway/decalendar --signer-workflow tk-niway/decalendar/.github/workflows/release.yml
```

</details>

## Usage

- **See your events on the wallpaper.** The calendar sits just above your wallpaper and behind every app window. You can switch between month and week view, and move between months and weeks, with the buttons on the calendar.
- **Bring it to the front.** Press ⌥⇧Space, the default hotkey (or choose "Bring to Front" in the menu bar menu), to put the calendar in front of your windows. Press ⌥⇧Space or Esc to send it back to the wallpaper (if event details or a form are open, Esc closes them first). Clicking another app or the desktop also sends it back. You can change the hotkey in Settings → General.
- **Create and edit events.** With the calendar in front, click an event to see its details and edit or delete it. To create one, double-click an empty spot in a day, press ⌘N, or click the "+" button in the title bar.
- **Move and resize it.** With the calendar in front, drag the title bar to move it and drag an edge or corner to resize it. Choose "Keep Layout and Back to Wallpaper" to keep the new position and size when it goes back to the wallpaper. This is the round button with a pin, in your system accent color, that appears to the right of the app name only after you change the position or size.
- **Check your next event.** The menu bar shows your next event. Open the menu and choose "Join Meeting (event name)" to join its Zoom, Google Meet, Teams, or Webex meeting. You can choose what the menu bar shows in Settings → Menu Bar.
- **Open Settings** from the menu bar menu or with ⌘, to choose which calendars to show, change the appearance, and more.
- **See how to use it.** The first time you launch decalendar, a short guide shows how to bring the calendar to the front and set its position and size. To see it again, choose "How to Use…" in the menu bar menu.

<p align="center">
  <img src="docs/images/menubar.png" width="315" alt="The menu bar showing the next event: Lunch in 45 min">
</p>

## Updates

When a new version is released, the app checks for it automatically and lets you know.
You can also check manually with "Check for Updates…" in the menu bar menu.
Automatic checking and automatic installation can be switched in Settings → General → Updates.

## Working with AI clients

Just ask an AI client such as Claude or ChatGPT, "What's on my calendar this week?" or "Add a meeting tomorrow at 3 PM", and it can check, create, edit, and delete events.
decalendar acts as an MCP (Model Context Protocol) server and gives the events in macOS Calendar to the AI client.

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

<details>
<summary>How it works</summary>

```
AI client ─stdio (MCP)─ decalendar-mcp ─Unix socket─ decalendar ─ EventKit
```

- A small command bundled with the app, `decalendar-mcp` (in `decalendar.app/Contents/MacOS/`), talks MCP with the AI client.
- decalendar itself reads and writes the events, using the calendar access permission granted to decalendar.
- decalendar and `decalendar-mcp` talk over a Unix socket that only the same user can use (`~/Library/Application Support/decalendar/mcp.sock`). No network port is opened.

</details>

## Privacy

- Events are read and shown inside your Mac. While AI Integration is off (the default), nothing is sent outside.
- When you turn on AI Integration, the contents of your events are given to the AI client. The AI client may send them to its AI service. Other apps on this Mac can also read and write events through `decalendar-mcp`. Creating, editing, and deleting are accepted only for the actions you allowed in Settings.
- The app fetches the update information on GitHub (appcast.xml) only when it checks for updates.

## FAQ

<details>
<summary>No events are shown on the calendar.</summary>

First, check that decalendar is allowed to use your calendars: System Settings → Privacy & Security → Calendars. Then, in decalendar's Settings → Calendars, check that the calendars you want are ticked under "Main" (the month and week view) and "Sidebar" (the upcoming events list).

</details>

<details>
<summary>How do I show my Google or Outlook calendar?</summary>

decalendar shows the accounts already set up in macOS. Add your Google, Microsoft Exchange, or other account to the Calendar app or to Internet Accounts in System Settings, and its calendars appear in decalendar's Settings → Calendars.

</details>

<details>
<summary>I can't click the calendar on my wallpaper.</summary>

That is on purpose. While the calendar is on the wallpaper, clicks pass through to the desktop, so you can keep using your icons and files. The exception is the small buttons for switching months, weeks, and views; the desktop icons right beneath those buttons can't be clicked. You can hide the buttons in Settings → Appearance or with "Show Buttons in Wallpaper Mode" in the menu bar menu. To click and edit the rest, bring the calendar to the front with ⌥⇧Space (the default hotkey, changeable in Settings → General) or "Bring to Front" in the menu bar menu. To go back, press the hotkey or Esc (if event details or a form are open, Esc closes them first), or click another app or the desktop.

</details>

<details>
<summary>How do I change the position or size of the calendar?</summary>

Bring the calendar to the front, then drag the title bar to move it and drag an edge or corner to resize it. Choose "Keep Layout and Back to Wallpaper" to keep the new layout on the wallpaper. It is the round button with a pin, in your system accent color, to the right of the app name, and it appears only after you change the position or size. If you go back some other way, such as pressing Esc, the calendar returns to its previous layout.

</details>

<details>
<summary>How do I uninstall decalendar?</summary>

1. If you turned on "Launch at Login" in Settings → General, turn it off first.
2. Quit decalendar from the menu bar menu, then drag `decalendar` from the Applications folder to the Trash.
3. If you registered it with an AI client, remove it there too. For Claude Code, run `claude mcp remove --scope user decalendar`. For Claude Desktop and ChatGPT, remove the decalendar entry in the client.
4. To also delete its settings and data, run the following in a terminal (this cannot be undone):

   ```bash
   defaults delete jp.co.woube.decalendar
   rm -r ~/Library/Application\ Support/decalendar
   ```

</details>

## Development

To build or test decalendar from source, see [docs/DEVELOPMENT.md](docs/DEVELOPMENT.md).

## Security and contributing

Please report security vulnerabilities as described in [SECURITY.md](SECURITY.md), not through public issues.
Bug reports and feature requests are welcome as issues. Pull requests are not accepted at this time ([CONTRIBUTING.md](CONTRIBUTING.md)).

## License

The source code is published for reference. Redistribution, and distribution of modified versions, are not allowed. See [LICENSE](LICENSE) for details.
The bundled libraries follow their own licenses (`ThirdPartyLicenses.txt`).
