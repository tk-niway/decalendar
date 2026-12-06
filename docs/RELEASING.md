# リリースの手順

decalendar は GitHub Releases で DMG を配布し、[Sparkle](https://sparkle-project.org/) で自動アップデートします。
`v1.2.3` の形のタグを push すると、GitHub Actions([.github/workflows/release.yml](../.github/workflows/release.yml))が次の処理を行います。

0. タグが main の本線(first-parent)のコミットにあることと、テストが通ることを確かめる(`verify`。署名の前。権限と Secrets は使わない)。通らなければ、何も公開せずに止まる
1. Release 構成でアーカイブする(バージョンはタグから、ビルド番号はコミット数から決める)
2. Developer ID で署名し、アプリを公証してステープルする
3. DMG を作成して署名し、DMG も公証してステープルする
4. DMG に Sparkle の署名を付け、`appcast.xml`(更新情報)を作る
5. DMG のビルドの証明(build provenance attestation)を作る。作れなければ、次に進まず、何も公開しない
6. GitHub Release を作成し、DMG、`appcast.xml`、DMG の SHA-256、dSYM を添付する

1〜6 は `release` ジョブで行い、`verify` が通ったときだけ始まります。署名・公証・Sparkle の Secrets は、Environment `release` の中だけにあり、このジョブだけが読めます。
ビルドの証明に要る権限(`id-token: write`、`attestations: write`)も、このジョブにだけ付けています(`verify` とワークフローの全体には付けません)。

配布済みのアプリは `https://github.com/<owner>/<repo>/releases/latest/download/appcast.xml` を確認し、
新しいバージョンがあればダウンロードしてインストールします。

---

## 最初に一度だけやること

### 1. Developer ID Application 証明書を作る

1. Xcode → Settings → Accounts でチームを選び、「Manage Certificates…」を開く。
2. 左下の「+」→「Developer ID Application」を選ぶ。
   - 組織のアカウントでは、作れるのは Account Holder だけです。
3. 「キーチェーンアクセス」→「ログイン」→「自分の証明書」で
   「Developer ID Application: (チーム名) (TEAM_ID)」を右クリック →「書き出す…」で
   `.p12` 形式で保存する。このときパスワードを設定する。

Team ID(10 文字)は [Apple Developer の Membership details](https://developer.apple.com/account#MembershipDetailsCard) で確認できます。

### 2. 公証用の App Store Connect API キーを作る

1. [App Store Connect](https://appstoreconnect.apple.com/access/integrations/api) →「ユーザとアクセス」→「統合」→「App Store Connect API」→「チームキー」で「+」を押す。
2. 名前は `decalendar notarization` など、アクセスは「Developer」で作る。
3. `.p8` ファイルをダウンロードする(**一度しかダウンロードできません**)。
4. 「キー ID」と、ページ上部の「Issuer ID」を控える。

### 3. Sparkle の署名鍵を作る

アップデートの改ざんを防ぐための鍵です。Xcode で一度ビルドしてから(Sparkle のツールが取得されます)、次を実行します。

```bash
SPARKLE_BIN="$(find ~/Library/Developer/Xcode/DerivedData build/DerivedData -path '*artifacts/sparkle/Sparkle/bin' -type d 2>/dev/null | head -1)"
"$SPARKLE_BIN/generate_keys" --account decalendar
```

- 鍵はログインキーチェーンに保存され、**公開鍵**が表示されます(手順 5 で使います)。
- 秘密鍵をファイルに書き出します(手順 5 で GitHub に登録したら、ファイルは削除してください)。

```bash
"$SPARKLE_BIN/generate_keys" --account decalendar -x sparkle_private_key.txt
```

> **秘密鍵をなくすと、配布済みのアプリにアップデートを届けられなくなります。**
> パスワードマネージャーなどにも保管してください。

### 4. GitHub リポジトリを作って push する

- 自動アップデートと DMG のダウンロードはログインなしで取得するため、**公開(Public)リポジトリ**にします。
- リポジトリには `LICENSE`(All rights reserved)があります。

### 5. Secrets と Variables を登録する

Secrets は、リポジトリではなく Environment `release` に登録します。
Environment は Settings → Environments で作り、「Deployment branches and tags」を「Selected branches and tags」にして、タグの規則 `v*` だけを足します(`release` ジョブは `v*` のタグからだけ Secrets を読めます)。
`SPARKLE_PUBLIC_ED_KEY` は公開鍵なので、Variable のまま、リポジトリの Settings → Secrets and variables → Actions → Variables に置きます。
[GitHub CLI](https://cli.github.com/) を使う場合は、リポジトリのフォルダで次を実行します(値が画面や履歴に残りにくい形にしています)。

| 名前 | 種類 | 内容 |
|---|---|---|
| `DEVELOPER_ID_CERT_P12_BASE64` | Secret(Environment `release`) | 手順 1 の `.p12` を base64 にしたもの |
| `DEVELOPER_ID_CERT_PASSWORD` | Secret(Environment `release`) | `.p12` のパスワード |
| `APPLE_TEAM_ID` | Secret(Environment `release`) | Team ID |
| `NOTARY_API_KEY_P8_BASE64` | Secret(Environment `release`) | 手順 2 の `.p8` を base64 にしたもの |
| `NOTARY_API_KEY_ID` | Secret(Environment `release`) | キー ID |
| `NOTARY_API_ISSUER_ID` | Secret(Environment `release`) | Issuer ID |
| `SPARKLE_PRIVATE_KEY` | Secret(Environment `release`) | 手順 3 で書き出した秘密鍵 |
| `SPARKLE_PUBLIC_ED_KEY` | **Variable** | 手順 3 で表示された公開鍵 |

```bash
base64 -i DeveloperID.p12 | gh secret set DEVELOPER_ID_CERT_P12_BASE64 --env release
gh secret set DEVELOPER_ID_CERT_PASSWORD --env release        # 入力を求められるのでパスワードを貼り付ける
gh secret set APPLE_TEAM_ID --env release                      # Team ID を貼り付ける
base64 -i AuthKey_XXXXXXXXXX.p8 | gh secret set NOTARY_API_KEY_P8_BASE64 --env release
gh secret set NOTARY_API_KEY_ID --env release                  # キー ID を貼り付ける
gh secret set NOTARY_API_ISSUER_ID --env release               # Issuer ID を貼り付ける
gh secret set SPARKLE_PRIVATE_KEY --env release < sparkle_private_key.txt
gh variable set SPARKLE_PUBLIC_ED_KEY --body "$("$SPARKLE_BIN/generate_keys" --account decalendar -p)"
```

リポジトリの Secrets(Environment ではなく)に同じ名前の古い値が残っていれば、消します(`gh secret delete <名前>`)。

登録が終わったら、`.p12`、`.p8`、`sparkle_private_key.txt` は安全な場所に保管するか削除してください(リポジトリには入れないこと)。

---

## リリースのたびにやること

```bash
git switch main && git pull
git tag -a v0.2.0 -m "メニューに「アップデートを確認」を追加"
git push origin v0.2.0
```

- タグは、main の first-parent の上のコミット(PR のマージコミットなど、main の履歴の本線)に付けます。main にないコミットや、マージで入ったブランチの途中のコミットのタグでは、`verify` が失敗し、何も公開されません。
- `v*` のタグは削除も付け替えもできません(タグの保護)。同じ版の番号では出し直せないので、直すときは次のパッチ版を出します。
- 公開した後も、リリースに添付したファイルを消すこと、リリースを消すことはできます(リリースの書き換えの禁止は使っていません)。
- タグのメッセージは、アップデートの画面と GitHub Release の説明に表示されます。複数行も書けます。
- Actions の「Release」が終わると(先にテストを走らせるので、そのぶん長くなります。Mac のランナーや公証が混んでいると、さらに長くなります)、GitHub Release が公開されます。
- 添付されるもの: `decalendar-<version>.dmg`、`decalendar-<version>.dmg.sha256`、`decalendar-<version>-dSYMs.zip`、`appcast.xml`。
  利用者は、DMG のあるフォルダーで `shasum -a 256 -c decalendar-<version>.dmg.sha256` を実行すると、DMG が壊れていないか確かめられます。
- DMG のビルドの証明は、GitHub の Attestations に保存されます。DMG が、このリポジトリのこのワークフローで作られたことを、DMG のあるフォルダーで次のコマンドを実行すると確かめられます([GitHub CLI](https://cli.github.com/) が要ります。公開リポジトリでも、GitHub へのログイン(`gh auth login`)が要ります)。

  ```bash
  gh attestation verify decalendar-<version>.dmg -R <owner>/<repo> --signer-workflow <owner>/<repo>/.github/workflows/release.yml
  ```

  公開した後に DMG を差し替えると、差し替えたファイルは、この検証に通りません。
- 失敗したとき: 署名・公証など一時的な失敗は、Actions で失敗したジョブを再実行します。中身を直す必要があるときは、main を直してから、版を上げた新しいタグを付けます(同じ版のタグは付け直せません)。
- プロジェクトの `MARKETING_VERSION` を書き換える必要はありません(タグのバージョンを使います)。
- バージョンは前回より大きくしてください。
- ビルド番号(`CFBundleVersion`)は main のコミット数から自動で決まります。
  自動アップデートはビルド番号で新旧を比べるので、**前回のリリースから main に 1 つ以上コミットを増やしてから**タグを付けてください。
  同じコミットにタグを付けると、ビルド番号が同じになり、アップデートとして検出されません。

### 最初のリリースのあとに確認すること

1. Release の DMG をブラウザでダウンロードし、警告なしで開けてインストールできること。
2. 次のバージョン(例: `v0.1.1`)をリリースし、インストール済みのアプリで
   「アップデートを確認…」から更新できること。

---

## 手元でリリース用のビルドを作る(任意)

CI を使わずに作るときは、公証の認証情報をキーチェーンに保存しておきます。

```bash
xcrun notarytool store-credentials decalendar-notary \
  --key AuthKey_XXXXXXXXXX.p8 --key-id <キー ID> --issuer <Issuer ID>
```

```bash
GITHUB_REPOSITORY=<owner>/decalendar \
TEAM_ID=<Team ID> \
NOTARY_PROFILE=decalendar-notary \
SPARKLE_PUBLIC_ED_KEY="$("$SPARKLE_BIN/generate_keys" --account decalendar -p)" \
scripts/release.sh 0.2.0
```

Sparkle の秘密鍵は、`SPARKLE_PRIVATE_KEY` を指定しなければキーチェーンのものを使います。
署名や公証をせずに流れだけ確かめるときは、末尾に `--dry-run` を付けます。

## うまくいかないとき

- **`verify` が失敗する(タグが main にない、テストの失敗)**: ログに「is not on the first-parent line of main」と出たときは、タグのコミットが main の本線(first-parent)にありません。タグは付け替えられないので、main に入れてから、版を上げた新しいタグを付けます。テストの失敗のときは、main を直してから、版を上げた新しいタグを付けます。`release` ジョブは始まらないので、何も公開されていません。
- **公証に失敗する**: Actions のログに `notarytool log` の内容が出ます。署名されていないファイルや Hardened Runtime の不足が書かれています。アプリに同梱している AI 連携のヘルパー(`Contents/MacOS/decalendar-mcp`)の署名が原因のときは、`scripts/release.sh` の「署名」の段で、ヘルパーが `sign` されたか、`codesign -dv --verbose=2` で `flags` に `runtime` が付いたかを確かめてください。
- **証明書が見つからない**: `.p12` に秘密鍵が含まれているか(「自分の証明書」から書き出したか)を確認してください。
- **ランナーが見つからない / Xcode が古い**: ワークフローの `runs-on: macos-26` を、GitHub が提供している新しい macOS のラベルに変えてください。
- **アップデートが届かない**: `releases/latest/download/appcast.xml` が開けるか、Release が「Latest」になっているか(プレリリースや下書きは対象外)を確認してください。
