<p align="center">
  <img src="docs/images/icon.png" width="256" alt="decalendar App 圖像">
</p>

<h1 align="center">decalendar</h1>

<p align="center">
  讓行事曆，直接出現在桌面上。<br>
  一款把行事曆顯示在 Mac 背景圖片上的選單列 App。
</p>

<p align="center">
  <a href="https://github.com/tk-niway/decalendar/releases/latest"><img src="https://img.shields.io/github/v/release/tk-niway/decalendar" alt="最新版本"></a>
  <img src="https://img.shields.io/badge/macOS-26%2B-blue" alt="macOS 26 或以上版本">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-see%20LICENSE-lightgrey" alt="授權"></a>
</p>

<h3 align="center"><a href="https://github.com/tk-niway/decalendar/releases/latest">下載最新版本</a></h3>

<p align="center">
  <img src="docs/images/hero.jpg" width="900" alt="decalendar 在 Mac 桌面背景圖片上顯示月視圖行事曆和近期行程列表">
</p>

<p align="center">
  <a href="README.md">English</a> | <a href="README.ja.md">日本語</a> | <a href="README.zh-Hans.md">简体中文</a> | <b>繁體中文</b>
</p>

## 功能

- **永遠在背景圖片上**：顯示月視圖或週視圖、近期行程列表和迷你行事曆。點按會直接穿透到桌面（切換月、週等的小按鈕除外），桌面上的圖像照常可用。
- **直接使用現有帳號**：顯示 macOS「行事曆」中已加入的帳號（iCloud、Google、Exchange 等）的行程，不必另外登入。
- **下一個行程顯示在選單列**：即將開始的行程一目了然（預設從開始前 30 分鐘起顯示，可在「設定」→「選單列」中更改），還可一鍵加入會議（Zoom、Google Meet、Teams、Webex）。
- **一個快速鍵即可置頂**：在任何 App 中按 ⌥⇧Space（預設快速鍵，可在「設定」→「一般」中更改）就能把行事曆顯示在最前面，再按一次就回到背景圖片上。
- **建立和修改行程**：行事曆顯示在最前面時，可以直接建立、修改和刪除行程。
- **支援 AI 用戶端**：Claude、ChatGPT 等 AI 用戶端可以透過 MCP 查看和管理行程。預設為關閉。
- **注重隱私**：行程在 Mac 內部讀取並顯示。除非你開啟 AI 整合，否則行程資料不會傳送到任何地方。
- **使用你的語言**：支援英文、日文、簡體中文和繁體中文。

## 系統需求

- macOS 26 (Tahoe) 或以上版本
- 英文、日文、簡體中文、繁體中文（可在「設定」→「一般」→「語言」中切換，預設跟隨 macOS 的語言）

## 安裝

1. 從 [Releases](https://github.com/tk-niway/decalendar/releases/latest) 下載 `decalendar-<版本>.dmg`。
2. 開啟 DMG，把 `decalendar` 拖到「應用程式」檔案夾。
3. 從「應用程式」檔案夾啟動 decalendar。
4. 當系統要求取用行事曆時，請允許。

decalendar 是常駐選單列的 App，不會顯示在 Dock 中。
透過選單列的行事曆圖像，可以把行事曆顯示在最前面，或開啟設定。

如果沒有允許取用行事曆，請在「系統設定」→「隱私權與安全性」→「行事曆」中開啟 decalendar。

<details>
<summary>驗證下載的 DMG（選用）</summary>

要確認 DMG 沒有損毀，請把同一個 Release 中的 `decalendar-<版本>.dmg.sha256` 下載到與 DMG 相同的檔案夾，然後在該檔案夾中（例如 `cd ~/Downloads`）執行：

```bash
shasum -a 256 -c decalendar-<版本>.dmg.sha256
```

要確認 DMG 是由本儲存庫的發行工作流程建置的，請使用 [GitHub CLI](https://cli.github.com/) 在 DMG 所在的檔案夾中執行。即使儲存庫是公開的，也需要先登入 GitHub（`gh auth login`）：

```bash
gh attestation verify decalendar-<版本>.dmg -R tk-niway/decalendar --signer-workflow tk-niway/decalendar/.github/workflows/release.yml
```

</details>

## 使用方式

- **在背景圖片上查看行程。** 行事曆顯示在背景圖片之上、所有 App 視窗之後。透過行事曆上的按鈕，可以切換月視圖和週視圖，以及按月、按週翻頁。
- **置頂顯示。** 按預設快速鍵 ⌥⇧Space（或在選單列選單中選擇「置頂顯示」），就能把行事曆顯示在所有視窗前面。按 ⌥⇧Space 或 Esc 即可回到背景圖片（如果正在顯示行程詳細資訊或表單，Esc 會先關閉它們）。按一下其他 App 或桌面，也會回到背景圖片。快速鍵可以在「設定」→「一般」中更改。
- **建立和修改行程。** 行事曆置頂時，按一下行程可查看詳細資訊，並可從中修改或刪除。新增行程可以連按兩下某一天的空白處、按 ⌘N，或按一下標題列中的「+」按鈕。
- **移動和調整大小。** 行事曆置頂時，拖移標題列可以移動位置，拖移邊緣或角落可以調整大小。如果想讓新的位置和大小在回到背景圖片後繼續保留，請選擇「保留此配置並返回背景圖片」。這是只在更改位置或大小之後，才會出現在 App 名稱右側的圓形圖釘按鈕（顏色為系統強調色）。
- **查看下一個行程。** 選單列會顯示下一個行程。打開選單並選擇「加入會議（行程名稱）」，就能加入該行程的 Zoom、Google Meet、Teams 或 Webex 會議。選單列顯示的內容可以在「設定」→「選單列」中選擇。
- **開啟設定。** 可透過選單列選單，或按 ⌘, 開啟。可以選擇要顯示的行事曆、調整外觀等。
- **查看使用方法。** 首次啟動時，會出現一段簡短的指南，說明如何把行事曆置頂並設定它的位置和大小。若要再次查看，請在選單列選單中選擇「使用方法…」。

<p align="center">
  <img src="docs/images/menubar.png" width="315" alt="選單列中顯示的下一個行程（Lunch in 45 min）">
</p>

## 更新

發行新版本後，App 會自動檢查並通知你。
也可以透過選單列選單中的「檢查更新項目…」手動檢查。
自動檢查和自動安裝可以在「設定」→「一般」→「更新項目」中切換。

## 與 AI 用戶端整合

只要對 Claude、ChatGPT 等 AI 用戶端說「這週有什麼行程？」「明天下午 3 點安排一個會議」，就可以查看、建立、修改和刪除行程。
decalendar 作為 MCP（Model Context Protocol）伺服器，把 macOS「行事曆」中的行程提供給 AI 用戶端。

1. 在「設定」→「AI 整合」中，開啟「啟用 AI 整合」（預設為關閉）。
2. 在「允許 AI 執行的操作」中，依操作分別允許建立、修改和刪除行程（預設都不允許）。只要 AI 整合已開啟，就一律可以讀取行程。
3. 在「註冊到 AI 用戶端」中，註冊到你使用的 AI 用戶端。
   - **Claude Code**：按一下「拷貝指令」，貼到「終端機」中執行。
   - **Claude Desktop**：按一下「加入 Claude Desktop」，會開啟擴充功能的安裝畫面。
   - **ChatGPT**：按一下「拷貝指令」，在 ChatGPT 中依序選擇「外掛程式」→「MCP」→「加入」，選擇 STDIO，輸入名稱，把指令貼到啟動指令中並儲存（適用於可以加入 MCP 伺服器的 ChatGPT 桌面 App）。

註冊時使用的是目前正在執行的 decalendar 的位置。如果移動了 App，請重新註冊。
在 decalendar 未執行時從 AI 用戶端發出操作，decalendar 會自動啟動並處理（視窗不會顯示在最前面）。

AI 用戶端可以使用以下操作：行事曆列表、行程列表（可依時間範圍和關鍵字篩選）、行程詳細資訊（備註、參與者、你的回覆、會議連結），以及行程的建立、修改和刪除。
對於重複行程，修改和刪除時可以選擇「僅此行程」或「未來所有行程」。與 App 中相同，受邀的行程和無法寫入的行事曆中的行程無法修改或刪除。

<details>
<summary>運作方式</summary>

```
AI 用戶端 ─stdio (MCP)─ decalendar-mcp ─Unix 通訊端─ decalendar ─ EventKit
```

- App 附帶的小指令 `decalendar-mcp`（位於 `decalendar.app/Contents/MacOS/`）負責與 AI 用戶端進行 MCP 通訊。
- 行程的讀寫由 decalendar 本體完成，使用的是授予 decalendar 的行事曆取用權限。
- 與 decalendar 之間的通訊，使用只有同一使用者才能存取的 Unix 通訊端（`~/Library/Application Support/decalendar/mcp.sock`）。不會開放網路埠。

</details>

## 隱私

- 行程在 Mac 內部讀取並顯示。關閉 AI 整合期間（預設狀態），不會向外部傳送任何內容。
- 開啟 AI 整合後，行程的內容會提供給 AI 用戶端。AI 用戶端可能會把這些內容傳送到 AI 服務。此外，這台 Mac 上的其他 App 也可以透過 `decalendar-mcp` 讀寫行程。建立、修改和刪除只接受你在設定中允許的操作。
- 只有在檢查更新時，才會取得 GitHub 上的更新資訊（appcast.xml）。

## 常見問題

<details>
<summary>行事曆上沒有顯示任何行程。</summary>

首先，請在「系統設定」→「隱私權與安全性」→「行事曆」中確認已允許 decalendar 取用行事曆。接著在 decalendar 的「設定」→「行事曆」中，確認想看的行事曆已在「主行事曆」（月視圖和週視圖）和「側邊欄」（近期行程列表）中勾選。

</details>

<details>
<summary>如何顯示 Google 或 Outlook 的行程？</summary>

decalendar 顯示的是 macOS 中已加入的帳號的行程。請把 Google、Microsoft Exchange 等帳號加入「行事曆」App，或加入「系統設定」的「網際網路帳號」中，它們的行事曆就會出現在 decalendar 的「設定」→「行事曆」裡。

</details>

<details>
<summary>按不了背景圖片上的行事曆。</summary>

這是刻意的設計。行事曆位於背景圖片上時，點按會穿透到桌面，所以你可以照常使用桌面上的圖像和檔案。例外是切換月、週和視圖的小按鈕，這些按鈕正下方的桌面圖像無法點按。可以在「設定」→「外觀」中，或透過選單列選單中的「在背景圖片模式下顯示按鈕」隱藏這些按鈕。需要進行其他操作時，請按 ⌥⇧Space（預設快速鍵，可在「設定」→「一般」中更改）或在選單列選單中選擇「置頂顯示」，把行事曆顯示在最前面。要返回背景圖片，請按快速鍵或 Esc（如果正在顯示行程詳細資訊或表單，Esc 會先關閉它們），或按一下其他 App 或桌面。

</details>

<details>
<summary>如何更改行事曆的位置或大小？</summary>

先把行事曆置頂，然後拖移標題列來移動，拖移邊緣或角落來調整大小。想讓新的配置在背景圖片上繼續保留，請選擇「保留此配置並返回背景圖片」。它是只在更改位置或大小之後，才會出現在 App 名稱右側的圓形圖釘按鈕（顏色為系統強調色）。如果用按 Esc 等其他方式返回，行事曆會恢復為原來的配置。

</details>

<details>
<summary>如何解除安裝 decalendar？</summary>

1. 如果在「設定」→「一般」中開啟了「登入時啟動」，請先關閉。
2. 從選單列選單中結束 decalendar，然後把「應用程式」檔案夾中的 `decalendar` 拖到垃圾桶。
3. 如果已註冊到 AI 用戶端，也請在用戶端中移除。Claude Code 請執行 `claude mcp remove --scope user decalendar`；Claude Desktop 和 ChatGPT 請在用戶端中刪除 decalendar 的項目。
4. 如果還要刪除設定和資料，請在「終端機」中執行以下指令（無法復原）：

   ```bash
   defaults delete jp.co.woube.decalendar
   rm -r ~/Library/Application\ Support/decalendar
   ```

</details>

## 開發

如需從原始碼建置或測試，請參閱 [docs/DEVELOPMENT.md](docs/DEVELOPMENT.md)（英文）。

## 安全與貢獻

請依照 [SECURITY.md](SECURITY.md) 中的方式回報安全漏洞，不要透過公開的 Issue 回報。
歡迎透過 Issue 回報問題和提出需求。目前不接受 Pull Request（[CONTRIBUTING.md](CONTRIBUTING.md)）。

## 授權

原始碼僅供參考而公開。不允許再散布，也不允許散布修改後的版本。詳情請參閱 [LICENSE](LICENSE)。
附帶的函式庫遵循各自的授權（`ThirdPartyLicenses.txt`）。
