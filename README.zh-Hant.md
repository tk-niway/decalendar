# decalendar

[English](README.md) | [日本語](README.ja.md) | [简体中文](README.zh-Hans.md) | **繁體中文**

decalendar 是一款 Mac 選單列 App，會把行事曆一直顯示在桌面（背景圖片）上。
不必開啟「行事曆」App，看一眼背景圖片就能確認行程。

- 顯示已加入 macOS「行事曆」的帳號（iCloud、Google、Exchange 等）的行程
- 月檢視、週檢視、即將到來的行程列表和迷你行事曆
- 在選單列顯示下一個行程，並可一鍵加入會議連結（Zoom、Google Meet、Teams、Webex）
- 透過快速鍵把行事曆顯示在最前面
- 行事曆顯示在最前面時，可以建立、修改和刪除行程
- 可以透過 AI 用戶端（Claude Code、Claude Desktop、ChatGPT 等）查看、建立、修改和刪除行程（MCP）。預設為關閉

## 系統需求

- macOS 26 (Tahoe) 或以上版本
- 日文、英文、簡體中文、繁體中文（可在設定中切換，預設跟隨 macOS 的語言）

## 安裝

1. 從 [Releases](../../releases/latest) 下載 `decalendar-<版本>.dmg`。
2. 開啟 DMG，把 `decalendar` 拖到「應用程式」檔案夾。
3. 從「應用程式」檔案夾啟動 decalendar。
4. 當系統要求取用行事曆時，選擇「允許」。

decalendar 是常駐選單列的 App，不會顯示在 Dock 中。
透過選單列的行事曆圖像，可以把行事曆顯示在最前面，或開啟設定。

### 如果沒有允許取用行事曆

請在「系統設定」→「隱私權與安全性」→「行事曆」中開啟 decalendar。

### 驗證下載的 DMG（選用）

要確認 DMG 沒有損毀，請把同一個 Release 中的 `decalendar-<版本>.dmg.sha256` 下載到與 DMG 相同的檔案夾，然後在該檔案夾中（例如 `cd ~/Downloads`）執行：

```bash
shasum -a 256 -c decalendar-<版本>.dmg.sha256
```

要確認 DMG 是由此儲存庫的發行工作流程建置的，請使用 [GitHub CLI](https://cli.github.com/) 在 DMG 所在的檔案夾中執行。即使儲存庫是公開的，也需要先登入 GitHub（`gh auth login`）：

```bash
gh attestation verify decalendar-<版本>.dmg -R tk-niway/decalendar --signer-workflow tk-niway/decalendar/.github/workflows/release.yml
```

## 更新

發佈新版本後，App 會自動檢查並通知你。
也可以透過選單列選單中的「檢查更新項目…」手動檢查。
自動檢查和自動安裝可以在「設定」→「一般」→「更新項目」中切換。

## 與 AI 用戶端連動

只要對 Claude、ChatGPT 等 AI 用戶端說「這週有什麼行程？」「明天下午 3 點安排一場會議」，就可以查看、建立、修改和刪除行程。
decalendar 作為 MCP（Model Context Protocol）伺服器，把 macOS「行事曆」中的行程提供給 AI 用戶端。

### 使用方式

1. 在「設定」→「AI 整合」中，開啟「啟用 AI 整合」（預設為關閉）。
2. 在「允許 AI 執行的操作」中，依操作分別允許建立、修改和刪除行程（預設都不允許）。只要 AI 整合已開啟，就一律可以讀取行程。
3. 在「註冊到 AI 用戶端」中，註冊到你使用的 AI 用戶端。
   - **Claude Code**：按一下「拷貝指令」，貼到終端機中執行。
   - **Claude Desktop**：按一下「加入 Claude Desktop」，會開啟擴充功能的安裝畫面。
   - **ChatGPT**：按一下「拷貝指令」，在 ChatGPT 中依序選擇「外掛程式」→「MCP」→「新增」，選擇 STDIO，輸入名稱，把指令貼到啟動指令中並儲存（適用於可以新增 MCP 伺服器的 ChatGPT 桌面 App）。

註冊時使用的是目前正在執行的 decalendar 的位置。如果移動了 App，請重新註冊。
在 decalendar 未執行時從 AI 用戶端發出操作，decalendar 會自動啟動並處理（視窗不會顯示在最前面）。

AI 用戶端可以使用以下操作：行事曆列表、行程列表（可依時間範圍和關鍵字篩選）、行程詳細資料（備註、參加者、你的回覆、會議連結），以及行程的建立、修改和刪除。
對於重複行程，修改和刪除時可以選擇「僅此行程」或「未來所有行程」。與 App 中相同，受邀的行程和無法寫入的行事曆中的行程無法修改或刪除。

### 運作方式

```
AI 用戶端 ─stdio (MCP)─ decalendar-mcp ─Unix 通訊端─ decalendar ─ EventKit
```

- App 附帶的小指令 `decalendar-mcp`（位於 `decalendar.app/Contents/MacOS/`）負責與 AI 用戶端進行 MCP 通訊。
- 行程的讀寫由 decalendar 本體完成，使用的是授予 decalendar 的行事曆取用權限。
- 與 decalendar 之間的通訊，使用只有同一位使用者才能存取的 Unix 通訊端（`~/Library/Application Support/decalendar/mcp.sock`）。不會開放網路埠。

## 隱私權

- 行程在 Mac 內部讀取並顯示。關閉 AI 整合期間（預設狀態），不會向外部傳送任何內容。
- 開啟 AI 整合後，行程的內容會提供給 AI 用戶端。AI 用戶端可能會把這些內容傳送到 AI 服務。此外，這台 Mac 上的其他 App 也可以透過 `decalendar-mcp` 讀寫行程。建立、修改和刪除只接受你在設定中允許的操作。
- 只有在檢查更新時，才會取得 GitHub 上的更新資訊（appcast.xml）。

## 開發

- 使用 Xcode 26 或以上版本開啟 `decalendar.xcodeproj` 並建置。
- 相依的函式庫透過 Swift Package Manager 取得。它們的授權文字彙整在 App 的 `Contents/Resources/ThirdPartyLicenses.txt` 中（升級版本時，請連同本文件一起檢查）。

  | 函式庫 | 用途 | 授權 |
  |---|---|---|
  | [Sparkle](https://sparkle-project.org/) | 自動更新 | MIT |
  | [MCP Swift SDK](https://github.com/modelcontextprotocol/swift-sdk) | AI 整合（MCP）的通訊。僅由輔助程式 `decalendar-mcp` 使用 | Apache-2.0（部分為 MIT） |
  | [swift-system](https://github.com/apple/swift-system) | MCP Swift SDK 的相依項目 | Apache-2.0 |
  | [swift-log](https://github.com/apple/swift-log) | MCP Swift SDK 的相依項目 | Apache-2.0 |
  | [EventSource](https://github.com/mattt/eventsource) | MCP Swift SDK 的相依項目 | MIT |

- App 目標 `decalendar` 中附帶了 AI 整合的輔助程式 `decalendar-mcp`（指令列工具）。與 App 共用的程式碼位於 `MCPShared/`。
- 發佈步驟請參閱 [docs/RELEASING.md](docs/RELEASING.md)（日文）。
- 單元測試位於 `decalendarTests/`（Swift Testing）。可以在 Xcode 中透過 Product → Test（⌘U）執行，或使用以下指令執行：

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

  測試在 Release 設定下執行，因此需要加上 `@testable import` 所需的 `ENABLE_TESTABILITY=YES` 和測試用的條件 `DECALENDAR_TEST_HOOKS`。

- 測試在日本時間（`Asia/Tokyo`）下執行。它由 scheme 的 Test 中的環境變數 `TZ` 固定，因此結果不受執行測試的 Mac 的時區影響。
- 對於 Pull Request，GitHub Actions（Build）會以 Release 設定建置並執行測試。

## 授權

原始碼僅供參考而公開。不允許再散布，也不允許散布修改後的版本。詳情請參閱 [LICENSE](LICENSE)。
附帶的函式庫遵循各自的授權（`ThirdPartyLicenses.txt`）。

## 安全性與貢獻

請依照 [SECURITY.md](SECURITY.md) 中的方式回報安全性弱點，不要透過公開的 Issue 回報。
歡迎透過 Issue 回報問題和提出需求。目前不接受 Pull Request（[CONTRIBUTING.md](CONTRIBUTING.md)）。
