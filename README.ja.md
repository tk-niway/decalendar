<p align="center">
  <img src="docs/images/icon.png" width="256" alt="decalendar のアプリアイコン">
</p>

<h1 align="center">decalendar</h1>

<p align="center">
  カレンダーを、デスクトップの壁紙の上に。<br>
  Mac の壁紙の上にカレンダーを表示する、メニューバーアプリです。
</p>

<p align="center">
  <a href="https://github.com/tk-niway/decalendar/releases/latest"><img src="https://img.shields.io/github/v/release/tk-niway/decalendar" alt="最新のリリース"></a>
  <img src="https://img.shields.io/badge/macOS-26%2B-blue" alt="macOS 26 以降">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-see%20LICENSE-lightgrey" alt="ライセンス"></a>
</p>

<h3 align="center"><a href="https://github.com/tk-niway/decalendar/releases/latest">最新版をダウンロード</a></h3>

<p align="center">
  <img src="docs/images/hero.jpg" width="900" alt="Mac のデスクトップの壁紙の上に、月表示のカレンダーと今後の予定の一覧を表示した decalendar">
</p>

<p align="center">
  <a href="README.md">English</a> | <b>日本語</b> | <a href="README.zh-Hans.md">简体中文</a> | <a href="README.zh-Hant.md">繁體中文</a>
</p>

## 特長

- **いつも壁紙の上に**: 月表示・週表示、今後の予定の一覧、ミニカレンダーを表示します。クリックはそのままデスクトップに届く(月・週の送りなどの小さなボタンを除く)ので、アイコンも普段どおり使えます。
- **いまのアカウントをそのまま**: macOS のカレンダーに登録済みのアカウント(iCloud、Google、Exchange など)の予定を表示します。新しくサインインする必要はありません。
- **次の予定をメニューバーに**: 次の予定がひと目で分かり(既定では開始の 30 分前から表示。設定の「メニューバー」で変えられます)、会議(Zoom、Google Meet、Teams、Webex)にはワンクリックで参加できます。
- **ホットキーで最前面に**: どのアプリからでも ⌥⇧Space(既定。設定の「一般」で変えられます)でカレンダーを手前に出し、もう一度押すと壁紙に戻ります。
- **予定の作成・変更**: 最前面に出している間は、その場で予定の作成・変更・削除ができます。
- **AI クライアントと連携**: Claude や ChatGPT などの AI クライアントから、MCP で予定を確かめたり操作したりできます。初期状態ではオフです。
- **プライバシーに配慮**: 予定は Mac の中で読み取って表示します。AI 連携をオンにしない限り、予定のデータを外へ送りません。
- **自分の言語で**: 日本語、英語、簡体字中国語、繁体字中国語に対応しています。

## 動作環境

- macOS 26 (Tahoe) 以降
- 日本語、英語、簡体字中国語、繁体字中国語(設定の「一般」→「言語」で切り替え。既定は macOS の言語)

## インストール

1. [Releases](https://github.com/tk-niway/decalendar/releases/latest) から `decalendar-<バージョン>.dmg` をダウンロードします。
2. DMG を開き、`decalendar` を「アプリケーション」フォルダへドラッグします。
3. アプリケーションフォルダから decalendar を起動します。
4. カレンダーへのアクセスを求められたら、許可してください。

decalendar はメニューバーに常駐するアプリなので、Dock には表示されません。
メニューバーのカレンダーのアイコンから、カレンダーを最前面に表示したり、設定を開いたりできます。

カレンダーへのアクセスを許可しなかった場合は、「システム設定」→「プライバシーとセキュリティ」→「カレンダー」で decalendar をオンにしてください。

<details>
<summary>ダウンロードした DMG を確かめる(任意)</summary>

DMG が壊れていないことを確かめるには、同じ Release の `decalendar-<バージョン>.dmg.sha256` を DMG と同じフォルダーにダウンロードして、そのフォルダーで(例: `cd ~/Downloads`)次を実行します。

```bash
shasum -a 256 -c decalendar-<バージョン>.dmg.sha256
```

DMG がこのリポジトリのリリースのワークフローで作られたことを確かめるには、[GitHub CLI](https://cli.github.com/) で、DMG のあるフォルダーから次を実行します。公開リポジトリでも、GitHub へのログイン(`gh auth login`)が要ります。

```bash
gh attestation verify decalendar-<バージョン>.dmg -R tk-niway/decalendar --signer-workflow tk-niway/decalendar/.github/workflows/release.yml
```

</details>

## 使い方

- **壁紙の上で予定を見る。** カレンダーは、壁紙のすぐ上、すべてのアプリのウインドウの背後に表示されます。月表示と週表示の切り替え、月や週の移動は、カレンダー上のボタンで行います。
- **最前面に出す。** 既定のホットキー ⌥⇧Space(またはメニューバーのメニューの「最前面に表示」)で、カレンダーをウインドウの手前に出します。⌥⇧Space か Esc で壁紙に戻ります(予定の詳細やフォームを開いている間の Esc は、先にそれを閉じます)。ほかのアプリやデスクトップをクリックしても戻ります。ホットキーは、設定の「一般」で変えられます。
- **予定を作る・直す。** 最前面にしている間は、予定をクリックすると詳細が開き、そこから変更や削除ができます。新しい予定は、日付のマスの空いた所のダブルクリック、⌘N、タイトルバーの「+」ボタンのどれかで作ります。
- **位置とサイズを変える。** 最前面にしている間は、タイトルバーをドラッグして動かし、辺や角をドラッグして大きさを変えます。変えた位置とサイズのまま壁紙に戻したいときは、「この配置で壁紙に戻す」を選びます。位置か大きさを変えた後にだけ、赤い閉じるボタンの隣に出る、ピンの付いた丸いボタン(色はシステムのアクセントカラー)です。
- **次の予定を確かめる。** メニューバーに次の予定が出ます。メニューを開いて「会議に参加(予定名)」を選ぶと、その予定の Zoom、Google Meet、Teams、Webex の会議に参加できます。メニューバーに出す内容は、設定の「メニューバー」で選べます。
- **設定を開く。** メニューバーのメニュー、または ⌘, から開きます。表示するカレンダーの選択や、見た目の調整などができます。

<p align="center">
  <img src="docs/images/menubar.png" width="315" alt="メニューバーに表示した次の予定(Lunch in 45 min)">
</p>

## アップデート

新しいバージョンが公開されると、アプリが自動で確認してお知らせします。
メニューバーのメニューの「アップデートを確認…」から、手動で確認することもできます。
自動確認と自動インストールは、設定の「一般」→「アップデート」で切り替えられます。

## AI クライアントとの連携

Claude や ChatGPT などの AI クライアントに「今週の予定は?」「明日 15 時に打ち合わせを入れて」と頼むだけで、予定を確かめたり、作成・変更・削除したりできます。
decalendar が MCP(Model Context Protocol)のサーバーとして、macOS のカレンダーの予定を AI クライアントに渡します。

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

<details>
<summary>仕組み</summary>

```
AI クライアント ─stdio(MCP)─ decalendar-mcp ─Unix ソケット─ decalendar ─ EventKit
```

- アプリに同梱した小さなコマンド `decalendar-mcp`(`decalendar.app/Contents/MacOS/`)が、AI クライアントと MCP の通信をします。
- 予定の読み書きは、decalendar 本体が行います。カレンダーへのアクセス許可は、decalendar のものを使います。
- decalendar とのやり取りは、同じユーザーだけが使える Unix ソケット(`~/Library/Application Support/decalendar/mcp.sock`)で行います。ネットワークのポートは開きません。

</details>

## プライバシー

- カレンダーの予定は Mac の中で読み取って表示します。AI 連携をオフにしている間(初期状態)は、外部へ送信しません。
- AI 連携をオンにすると、AI クライアントに予定の内容を渡します。AI クライアントは、それを AI のサービスに送ることがあります。また、この Mac のほかのアプリも、`decalendar-mcp` を通じて予定を読み書きできるようになります。作成・変更・削除は、設定で許可した操作だけ受け付けます。
- アップデートの確認のときだけ、GitHub にある更新情報(appcast.xml)を取得します。

## よくある質問

<details>
<summary>カレンダーに予定が表示されません。</summary>

まず、decalendar がカレンダーを使えるように許可されているかを、「システム設定」→「プライバシーとセキュリティ」→「カレンダー」で確かめてください。そのうえで、decalendar の設定の「カレンダー」で、見たいカレンダーが「メイン」(月表示・週表示)と「サブ」(今後の予定の一覧)でオンになっているかを確かめてください。

</details>

<details>
<summary>Google カレンダーや Outlook の予定を表示するには?</summary>

decalendar は、macOS に登録済みのアカウントの予定を表示します。Google や Microsoft Exchange などのアカウントを、カレンダーアプリか「システム設定」の「インターネットアカウント」に追加すると、そのカレンダーが decalendar の設定の「カレンダー」に出てきます。

</details>

<details>
<summary>壁紙の上のカレンダーをクリックできません。</summary>

仕様です。壁紙の上にある間は、クリックをデスクトップに通すので、アイコンやファイルを普段どおり使えます。例外は、月・週の送りと表示の切り替えの小さなボタンで、そのボタンの真下のデスクトップのアイコンはクリックできません。ボタンは、設定の「外観」か、メニューバーのメニューの「壁紙表示でボタンを表示」で消せます。そのほかの操作をしたいときは、ホットキー ⌥⇧Space(既定。設定の「一般」で変えられます)かメニューバーのメニューの「最前面に表示」で、カレンダーを最前面に出してください。戻すには、ホットキーか Esc を押します(予定の詳細やフォームを開いている間の Esc は、先にそれを閉じます)。ほかのアプリやデスクトップをクリックしても戻ります。

</details>

<details>
<summary>カレンダーの位置や大きさを変えるには?</summary>

カレンダーを最前面に出し、タイトルバーをドラッグして動かし、辺や角をドラッグして大きさを変えます。変えた配置を壁紙の上でも使いたいときは、「この配置で壁紙に戻す」を選びます。これは、位置か大きさを変えた後にだけ、赤い閉じるボタンの隣に出る、ピンの付いた丸いボタン(色はシステムのアクセントカラー)です。Esc など、ほかの方法で戻したときは、元の配置に戻ります。

</details>

<details>
<summary>decalendar をアンインストールするには?</summary>

1. 設定の「一般」で「ログイン時に起動」をオンにしていた場合は、先にオフにします。
2. メニューバーのメニューから decalendar を終了し、「アプリケーション」フォルダーの `decalendar` をゴミ箱へ移します。
3. AI クライアントに登録している場合は、そちらの登録も外します。Claude Code では `claude mcp remove --scope user decalendar` を実行します。Claude Desktop と ChatGPT では、クライアントの設定から decalendar を削除します。
4. 設定とデータも消すときは、ターミナルで次を実行します(元に戻せません)。

   ```bash
   defaults delete jp.co.woube.decalendar
   rm -r ~/Library/Application\ Support/decalendar
   ```

</details>

## 開発

ソースからのビルドやテストについては、[docs/DEVELOPMENT.md](docs/DEVELOPMENT.md)(英語)を見てください。

## セキュリティと貢献

脆弱性は、公開の Issue ではなく [SECURITY.md](SECURITY.md) の方法で知らせてください。
不具合の報告と要望は Issue で受け付けます。Pull Request はいま受け付けていません([CONTRIBUTING.md](CONTRIBUTING.md))。

## ライセンス

ソースコードは参照のために公開しています。再配布と、改変したものの配布はできません。詳しくは [LICENSE](LICENSE) を見てください。
同梱しているライブラリは、それぞれのライセンスに従います(`ThirdPartyLicenses.txt`)。
