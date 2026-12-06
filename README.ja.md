# decalendar

[English](README.md) | **日本語** | [简体中文](README.zh-Hans.md) | [繁體中文](README.zh-Hant.md)

Mac のデスクトップ(壁紙の上)にカレンダーを常に表示するメニューバーアプリです。
カレンダーアプリを開かなくても、壁紙を見るだけで予定を確認できます。

- macOS のカレンダーに登録済みのアカウント(iCloud、Google、Exchange など)の予定を表示します
- 月表示・週表示、今後の予定一覧、ミニカレンダー
- メニューバーに次の予定を表示し、会議 URL(Zoom、Google Meet、Teams、Webex)にワンクリックで参加
- ホットキーでカレンダーを最前面に表示
- 最前面に表示している間は、予定の作成・変更・削除ができます
- AI クライアント(Claude Code、Claude Desktop、ChatGPT など)から、予定を確かめたり、作成・変更・削除したりできます(MCP)。初期状態ではオフです

## 動作環境

- macOS 26 (Tahoe) 以降
- 日本語、英語、簡体字中国語、繁体字中国語(設定で切り替え。既定は macOS の言語)

## インストール

1. [Releases](../../releases/latest) から `decalendar-<バージョン>.dmg` をダウンロードします。
2. DMG を開き、`decalendar` を「アプリケーション」フォルダへドラッグします。
3. アプリケーションフォルダから decalendar を起動します。
4. カレンダーへのアクセスを求められたら「許可」を選びます。

decalendar はメニューバーに常駐するアプリなので、Dock には表示されません。
メニューバーのカレンダーのアイコンから、カレンダーを最前面に表示したり、設定を開いたりできます。

### カレンダーへのアクセスを許可しなかった場合

「システム設定」→「プライバシーとセキュリティ」→「カレンダー」で decalendar をオンにしてください。

### ダウンロードした DMG を確かめる(任意)

DMG が壊れていないことを確かめるには、同じ Release の `decalendar-<バージョン>.dmg.sha256` を DMG と同じフォルダーにダウンロードして、そのフォルダーで(例: `cd ~/Downloads`)次を実行します。

```bash
shasum -a 256 -c decalendar-<バージョン>.dmg.sha256
```

DMG がこのリポジトリのリリースのワークフローで作られたことを確かめるには、[GitHub CLI](https://cli.github.com/) で、DMG のあるフォルダーから次を実行します。公開リポジトリでも、GitHub へのログイン(`gh auth login`)が要ります。

```bash
gh attestation verify decalendar-<バージョン>.dmg -R tk-niway/decalendar --signer-workflow tk-niway/decalendar/.github/workflows/release.yml
```

## アップデート

新しいバージョンが公開されると、アプリが自動で確認してお知らせします。
メニューバーのメニューの「アップデートを確認…」から、手動で確認することもできます。
自動確認と自動インストールは、設定の「一般」→「アップデート」で切り替えられます。

## AI クライアントとの連携

Claude や ChatGPT などの AI クライアントに「今週の予定は?」「明日 15 時に打ち合わせを入れて」と頼むだけで、予定を確かめたり、作成・変更・削除したりできます。
decalendar が MCP(Model Context Protocol)のサーバーとして、macOS のカレンダーの予定を AI クライアントに渡します。

### 使い方

1. 設定の「AI 連携」で「AI 連携を有効にする」をオンにします(初期状態はオフです)。
2. 予定の作成・変更・削除は、「AI に許可する操作」で操作ごとに許可します(初期状態は、どれも許可しない設定です)。予定の読み取りは、AI 連携がオンなら常にできます。
3. 「AI クライアントに登録」の欄で、使う AI クライアントに登録します。
   - **Claude Code**: 「コマンドをコピー」を押し、ターミナルに貼り付けて実行します。
   - **Claude Desktop**: 「Claude Desktop に追加」を押すと、拡張機能のインストール画面が出ます。
   - **ChatGPT**: 「コマンドをコピー」を押し、ChatGPT のプラグイン → MCP → 追加 で STDIO を選び、名前を入れて、起動用コマンドに貼り付けて保存します(MCP サーバーを追加できる ChatGPT のデスクトップアプリが対象です)。

登録には、いま動いている decalendar の場所を使います。アプリを別の場所に移したときは、登録し直してください。
decalendar が起動していないときに AI クライアントから操作すると、decalendar が起動して処理します(画面は前面に出ません)。

AI クライアントには、次の操作が渡ります: カレンダーの一覧、予定の一覧(期間とキーワードで絞り込み)、予定の詳細(メモ、参加者、自分の出欠、会議 URL)、予定の作成・変更・削除。
繰り返しの予定は、「この予定のみ」「これ以降すべて」を選んで変更・削除できます。招待された予定と、書き込めないカレンダーの予定は、画面と同じく変更・削除できません。

### 仕組み

```
AI クライアント ─stdio(MCP)─ decalendar-mcp ─Unix ソケット─ decalendar ─ EventKit
```

- アプリに同梱した小さなコマンド `decalendar-mcp`(`decalendar.app/Contents/MacOS/`)が、AI クライアントと MCP の通信をします。
- 予定の読み書きは、decalendar 本体が行います。カレンダーへのアクセス許可は、decalendar のものを使います。
- decalendar とのやり取りは、同じユーザーだけが使える Unix ソケット(`~/Library/Application Support/decalendar/mcp.sock`)で行います。ネットワークのポートは開きません。

## プライバシー

- カレンダーの予定は Mac の中で読み取って表示します。AI 連携をオフにしている間(初期状態)は、外部へ送信しません。
- AI 連携をオンにすると、AI クライアントに予定の内容を渡します。AI クライアントは、それを AI のサービスに送ることがあります。また、この Mac のほかのアプリも、`decalendar-mcp` を通じて予定を読み書きできるようになります。作成・変更・削除は、設定で許可した操作だけ受け付けます。
- アップデートの確認のときだけ、GitHub にある更新情報(appcast.xml)を取得します。

## 開発

- Xcode 26 以降で `decalendar.xcodeproj` を開いてビルドします。
- 依存ライブラリは Swift Package Manager で取得します。許諾文は、アプリの `Contents/Resources/ThirdPartyLicenses.txt` にまとめています(版を上げたときは、この文書と合わせて見直します)。

  | ライブラリ | 用途 | 許諾 |
  |---|---|---|
  | [Sparkle](https://sparkle-project.org/) | 自動アップデート | MIT |
  | [MCP Swift SDK](https://github.com/modelcontextprotocol/swift-sdk) | AI 連携(MCP)の通信。ヘルパー `decalendar-mcp` だけが使う | Apache-2.0(一部 MIT) |
  | [swift-system](https://github.com/apple/swift-system) | MCP Swift SDK の依存 | Apache-2.0 |
  | [swift-log](https://github.com/apple/swift-log) | MCP Swift SDK の依存 | Apache-2.0 |
  | [EventSource](https://github.com/mattt/eventsource) | MCP Swift SDK の依存 | MIT |

- アプリのターゲット `decalendar` に、AI 連携のヘルパー `decalendar-mcp`(コマンドラインツール)を同梱しています。アプリと共有するコードは `MCPShared/` にあります。
- リリースの手順は [docs/RELEASING.md](docs/RELEASING.md) を参照してください。
- ユニットテストは `decalendarTests/` にあります(Swift Testing)。Xcode の Product → Test(⌘U)、または次のコマンドで実行します。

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

  テストは Release 構成で実行するので、`@testable import` に要る `ENABLE_TESTABILITY=YES` と、テスト用の条件 `DECALENDAR_TEST_HOOKS` を付けます。

- テストは日本時間(`Asia/Tokyo`)で実行します。スキームの Test の環境変数 `TZ` で固定しているので、実行する Mac のタイムゾーンによって結果は変わりません。
- Pull Request で、GitHub Actions(Build)が Release 構成のビルドとテストを実行します。

## ライセンス

ソースコードは参照のために公開しています。再配布と、改変したものの配布はできません。詳しくは [LICENSE](LICENSE) を見てください。
同梱しているライブラリは、それぞれのライセンスに従います(`ThirdPartyLicenses.txt`)。

## セキュリティと貢献

脆弱性は、公開の Issue ではなく [SECURITY.md](SECURITY.md) の方法で知らせてください。
不具合の報告と要望は Issue で受け付けます。Pull Request はいま受け付けていません([CONTRIBUTING.md](CONTRIBUTING.md))。
