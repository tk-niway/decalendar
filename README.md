# decalendar

Mac のデスクトップ(壁紙の上)にカレンダーを常に表示するメニューバーアプリです。
カレンダーアプリを開かなくても、壁紙を見るだけで予定を確認できます。

- macOS のカレンダーに登録済みのアカウント(iCloud、Google、Exchange など)の予定を表示します
- 月表示・週表示、今後の予定一覧、ミニカレンダー
- メニューバーに次の予定を表示し、会議 URL(Zoom、Google Meet、Teams、Webex)にワンクリックで参加
- ホットキーでカレンダーを最前面に表示
- 最前面に表示している間は、予定の作成・変更・削除ができます

## 動作環境

- macOS 26 (Tahoe) 以降
- 日本語のみ

## インストール

1. [Releases](../../releases/latest) から `decalendar-<バージョン>.dmg` をダウンロードします。
2. DMG を開き、`decalendar` を「アプリケーション」フォルダへドラッグします。
3. アプリケーションフォルダから decalendar を起動します。
4. カレンダーへのアクセスを求められたら「許可」を選びます。

decalendar はメニューバーに常駐するアプリなので、Dock には表示されません。
メニューバーのカレンダーのアイコンから、表示の切り替えや設定を開けます。

### カレンダーへのアクセスを許可しなかった場合

「システム設定」→「プライバシーとセキュリティ」→「カレンダー」で decalendar をオンにしてください。

## アップデート

新しいバージョンが公開されると、アプリが自動で確認してお知らせします。
メニューバーのメニューの「アップデートを確認…」から、手動で確認することもできます。
自動確認と自動インストールは、設定の「一般」→「アップデート」で切り替えられます。

## プライバシー

- カレンダーの予定は Mac の中で読み取って表示するだけで、外部へ送信しません。
- アップデートの確認のときだけ、GitHub にある更新情報(appcast.xml)を取得します。

## 開発

- Xcode 26 以降で `decalendar.xcodeproj` を開いてビルドします。
- 依存ライブラリは Swift Package Manager で取得します([Sparkle](https://sparkle-project.org/):自動アップデート)。
- リリースの手順は [docs/RELEASING.md](docs/RELEASING.md) を参照してください。
- ユニットテストは `decalendarTests/` にあります(Swift Testing)。Xcode の Product → Test(⌘U)、または次のコマンドで実行します。

  ```bash
  xcodebuild test -project decalendar.xcodeproj -scheme decalendar -destination "platform=macOS,arch=$(uname -m)"
  ```

- テストは日本時間(`Asia/Tokyo`)で実行します。スキームの Test の環境変数 `TZ` で固定しているので、実行する Mac のタイムゾーンによって結果は変わりません。
- Pull Request と main への push で、GitHub Actions(Build)がビルドに続けてテストを実行します。
