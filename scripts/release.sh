#!/usr/bin/env bash
# decalendar のリリース用ビルドを作る。
#
#   アーカイブ → Developer ID で署名 → アプリを公証・ステープル
#   → DMG を作成・署名 → DMG を公証・ステープル → Sparkle の appcast.xml を作成
#
# 成果物は build/release/ に出る:
#   decalendar-<version>.dmg            配布する DMG(GitHub Release に添付)
#   decalendar-<version>.dmg.sha256     DMG の SHA-256(GitHub Release に添付)
#   decalendar-<version>-dSYMs.zip      クラッシュの解析用のシンボル(GitHub Release に添付)
#   appcast.xml                         自動アップデートの更新情報(GitHub Release に添付)
#
# 使い方:
#   scripts/release.sh <version>            例: scripts/release.sh 0.2.0
#   scripts/release.sh <version> --dry-run  署名・公証なしで流れだけ確認する
#
# 必要な環境変数(--dry-run では TEAM_ID と公証の設定は不要):
#   GITHUB_REPOSITORY      配布する GitHub リポジトリ(例: owner/decalendar)
#   SPARKLE_PUBLIC_ED_KEY  Sparkle の公開鍵(generate_keys が出力する文字列)
#   TEAM_ID                Apple Developer の Team ID(10 文字)
#   公証の認証情報は次のどちらか:
#     NOTARY_KEY_PATH / NOTARY_KEY_ID / NOTARY_ISSUER_ID  App Store Connect API キー(CI 用)
#     NOTARY_PROFILE       notarytool store-credentials で保存したプロファイル名(手元用)
#
# 任意の環境変数:
#   SPARKLE_PRIVATE_KEY    Sparkle の秘密鍵。未設定ならキーチェーンの鍵を使う
#   SPARKLE_KEY_ACCOUNT    キーチェーンの鍵のアカウント名(既定: decalendar)
#   BUILD_NUMBER           CFBundleVersion。未設定なら main のコミット数
#   RELEASE_NOTES          アップデート画面に出す説明(プレーンテキスト)
#   KEYCHAIN_PATH          署名証明書が入ったキーチェーン(CI 用)
set -euo pipefail

cd "$(dirname "$0")/.."

# MARK: - 引数と設定

VERSION="${1:-}"
DRY_RUN=0
[[ "${2:-}" == "--dry-run" ]] && DRY_RUN=1

if [[ ! "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
    echo "使い方: $0 <version(例: 0.2.0)> [--dry-run]" >&2
    exit 1
fi

require() {
    local name="$1"
    if [[ -z "${!name:-}" ]]; then
        echo "エラー: 環境変数 $name を設定してください。" >&2
        exit 1
    fi
}

require GITHUB_REPOSITORY
require SPARKLE_PUBLIC_ED_KEY
if [[ $DRY_RUN -eq 0 ]]; then
    require TEAM_ID
    if [[ -z "${NOTARY_PROFILE:-}" ]]; then
        require NOTARY_KEY_PATH
        require NOTARY_KEY_ID
        require NOTARY_ISSUER_ID
    fi
fi

APP_NAME="decalendar"
BUILD_NUMBER="${BUILD_NUMBER:-$(git rev-list --count HEAD)}"
MINIMUM_SYSTEM_VERSION="$(xcodebuild -showBuildSettings -project "$APP_NAME.xcodeproj" -scheme "$APP_NAME" -configuration Release 2>/dev/null \
    | awk -F' = ' '/ MACOSX_DEPLOYMENT_TARGET = / { print $2; exit }')"

# 自動アップデートは「最新リリースに添付した appcast.xml」を見に行く。
FEED_URL="https://github.com/$GITHUB_REPOSITORY/releases/latest/download/appcast.xml"
DMG_NAME="$APP_NAME-$VERSION.dmg"
DOWNLOAD_URL="https://github.com/$GITHUB_REPOSITORY/releases/download/v$VERSION/$DMG_NAME"
RELEASE_PAGE_URL="https://github.com/$GITHUB_REPOSITORY/releases/tag/v$VERSION"

OUT_DIR="build/release"
DERIVED_DATA="build/DerivedData"
ARCHIVE_PATH="$OUT_DIR/$APP_NAME.xcarchive"
APP_PATH="$OUT_DIR/$APP_NAME.app"
DMG_PATH="$OUT_DIR/$DMG_NAME"
SHA256_PATH="$DMG_PATH.sha256"
DSYMS_ZIP_PATH="$OUT_DIR/$APP_NAME-$VERSION-dSYMs.zip"
APPCAST_PATH="$OUT_DIR/appcast.xml"

log() { printf '\n==> %s\n' "$*"; }

# MARK: - 署名に使う証明書

KEYCHAIN_ARGS=()
[[ -n "${KEYCHAIN_PATH:-}" ]] && KEYCHAIN_ARGS=(--keychain "$KEYCHAIN_PATH")

if [[ $DRY_RUN -eq 1 ]]; then
    SIGN_IDENTITY="-"
    TIMESTAMP_FLAG="--timestamp=none"
else
    # 同じ Mac に複数の Developer ID があっても、TEAM_ID のものを選ぶ。
    SIGN_IDENTITY="$(security find-identity -v -p codesigning ${KEYCHAIN_PATH:+"$KEYCHAIN_PATH"} \
        | grep "Developer ID Application" | grep "($TEAM_ID)" | head -1 | awk '{ print $2 }')"
    if [[ -z "$SIGN_IDENTITY" ]]; then
        echo "エラー: Team ID $TEAM_ID の Developer ID Application 証明書が見つかりません。" >&2
        exit 1
    fi
    TIMESTAMP_FLAG="--timestamp"
fi

sign() {
    codesign --force --sign "$SIGN_IDENTITY" --options runtime "$TIMESTAMP_FLAG" \
        ${KEYCHAIN_ARGS[@]+"${KEYCHAIN_ARGS[@]}"} "$@"
}

# MARK: - 公証

# コマンドを秒数の上限つきで実行する。標準出力は $2 のファイル、標準エラーは $3 のファイルに書く。
# 上限を過ぎたら止めて 124 を返す。
run_with_timeout() {
    local seconds="$1" stdout_file="$2" stderr_file="$3"
    shift 3
    local timed_out="$stderr_file.timed-out"
    rm -f "$timed_out"
    "$@" >"$stdout_file" 2>"$stderr_file" &
    local pid=$!
    ( sleep "$seconds" && touch "$timed_out" && kill -TERM "$pid" 2>/dev/null ) >/dev/null 2>&1 &
    local watcher=$!
    local rc=0
    wait "$pid" || rc=$?
    kill "$watcher" 2>/dev/null || true
    wait "$watcher" 2>/dev/null || true
    if [[ -e "$timed_out" ]]; then
        rm -f "$timed_out"
        rc=124
    fi
    return "$rc"
}

NOTARY_UPLOAD_TIMEOUT="${NOTARY_UPLOAD_TIMEOUT:-600}"   # アップロード 1 回の上限(秒)
NOTARY_WAIT_TIMEOUT="${NOTARY_WAIT_TIMEOUT:-30m}"       # Apple の審査を待つ上限

notarize() {
    local file="$1"
    local auth=()
    if [[ -n "${NOTARY_PROFILE:-}" ]]; then
        auth=(--keychain-profile "$NOTARY_PROFILE")
    else
        auth=(--key "$NOTARY_KEY_PATH" --key-id "$NOTARY_KEY_ID" --issuer "$NOTARY_ISSUER_ID")
    fi

    local out="$OUT_DIR/notary.json" err="$OUT_DIR/notary.log"
    local id="" attempt rc

    # アップロードが途中で止まることがあるので、時間を区切って最大 3 回試す。
    # 2 回目からは S3 Transfer Acceleration を使わない経路でアップロードする。
    for attempt in 1 2 3; do
        local transfer=(--s3-acceleration)
        [[ $attempt -gt 1 ]] && transfer=(--no-s3-acceleration)
        echo "アップロード $attempt 回目: $(basename "$file") (${transfer[0]})"

        rc=0
        run_with_timeout "$NOTARY_UPLOAD_TIMEOUT" "$out" "$err" \
            xcrun notarytool submit "$file" "${auth[@]}" "${transfer[@]}" \
            --no-wait --output-format json --verbose || rc=$?

        id="$(plutil -extract id raw -o - "$out" 2>/dev/null || true)"
        [[ $rc -eq 0 && -n "$id" ]] && break

        if [[ $rc -eq 124 ]]; then
            echo "アップロードが ${NOTARY_UPLOAD_TIMEOUT} 秒以内に終わりませんでした。"
        else
            echo "アップロードに失敗しました(終了コード $rc)。"
        fi
        echo "--- notarytool のログ(末尾) ---"
        tail -30 "$err" || true
        echo "------------------------------"
        id=""
    done

    if [[ -z "$id" ]]; then
        echo "エラー: $(basename "$file") を公証サービスにアップロードできませんでした。" >&2
        exit 1
    fi

    echo "提出 ID: $id(Apple の審査を待ちます。上限 $NOTARY_WAIT_TIMEOUT)"
    xcrun notarytool wait "$id" "${auth[@]}" --timeout "$NOTARY_WAIT_TIMEOUT" --output-format json >"$out" || true
    local status
    status="$(plutil -extract status raw -o - "$out" 2>/dev/null || echo "不明")"
    echo "公証の結果: $status (id: $id)"
    if [[ "$status" != "Accepted" ]]; then
        xcrun notarytool info "$id" "${auth[@]}" || true
        xcrun notarytool log "$id" "${auth[@]}" || true
        echo "エラー: 公証が完了しませんでした(状態: $status)。" >&2
        exit 1
    fi
    rm -f "$out" "$err"
}

# MARK: - 1. アーカイブ

log "バージョン $VERSION (ビルド $BUILD_NUMBER) をビルドします"
rm -rf "$OUT_DIR"
mkdir -p "$OUT_DIR"

SIGNING_SETTINGS=(CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Manual)
if [[ $DRY_RUN -eq 0 ]]; then
    SIGNING_SETTINGS=(
        CODE_SIGN_STYLE=Manual
        CODE_SIGN_IDENTITY="Developer ID Application"
        DEVELOPMENT_TEAM="$TEAM_ID"
        OTHER_CODE_SIGN_FLAGS="--timestamp${KEYCHAIN_PATH:+ --keychain $KEYCHAIN_PATH}"
    )
fi

xcodebuild archive \
    -project "$APP_NAME.xcodeproj" \
    -scheme "$APP_NAME" \
    -configuration Release \
    -destination "generic/platform=macOS" \
    -archivePath "$ARCHIVE_PATH" \
    -derivedDataPath "$DERIVED_DATA" \
    MARKETING_VERSION="$VERSION" \
    CURRENT_PROJECT_VERSION="$BUILD_NUMBER" \
    SPARKLE_FEED_URL="$FEED_URL" \
    SPARKLE_PUBLIC_ED_KEY="$SPARKLE_PUBLIC_ED_KEY" \
    "${SIGNING_SETTINGS[@]}" \
    | (command -v xcbeautify >/dev/null && xcbeautify || cat)

cp -R "$ARCHIVE_PATH/Products/Applications/$APP_NAME.app" "$APP_PATH"

# クラッシュの解析用のシンボル(アーカイブの dSYMs)をまとめる。
ditto -c -k --keepParent "$ARCHIVE_PATH/dSYMs" "$DSYMS_ZIP_PATH"

# MARK: - 2. 署名

# Sparkle に入っている補助プログラムは配布元の署名のままなので、内側から順に署名し直す。
# (https://sparkle-project.org/documentation/sandboxing/#code-signing)
log "Developer ID で署名します"
SPARKLE="$APP_PATH/Contents/Frameworks/Sparkle.framework/Versions/B"
sign "$SPARKLE/XPCServices/Installer.xpc"
sign --preserve-metadata=entitlements "$SPARKLE/XPCServices/Downloader.xpc"
sign "$SPARKLE/Autoupdate"
sign "$SPARKLE/Updater.app"
sign "$APP_PATH/Contents/Frameworks/Sparkle.framework"
# AI 連携(F12)のヘルパーも、アプリ本体の署名の前に署名し直す(内側から順に署名する)。
HELPER_PATH="$APP_PATH/Contents/MacOS/decalendar-mcp"
if [[ ! -x "$HELPER_PATH" ]]; then
    echo "エラー: $HELPER_PATH がありません。" >&2
    exit 1
fi
sign --identifier jp.co.woube.decalendar.mcp "$HELPER_PATH"
sign --entitlements "$APP_NAME/$APP_NAME.entitlements" "$APP_PATH"

codesign --verify --deep --strict --verbose=2 "$APP_PATH"

# ヘルパーに Hardened Runtime が付いたか確かめる(付いていないと公証が通らない)。
# (パイプで grep -q につなぐと、grep が先に終わって codesign が SIGPIPE になり、pipefail で失敗扱いになるので、変数に受ける。)
HELPER_INFO="$(codesign -dv --verbose=2 "$HELPER_PATH" 2>&1)"
if ! grep -Eq 'flags=0x[0-9a-f]+\([^)]*runtime[^)]*\)' <<<"$HELPER_INFO"; then
    echo "エラー: $HELPER_PATH に Hardened Runtime が付いていません。" >&2
    printf '%s\n' "$HELPER_INFO" >&2
    exit 1
fi

# Info.plist にアップデートの設定が入ったか確かめる(空だと自動アップデートが動かない)。
for key in SUFeedURL SUPublicEDKey; do
    value="$(plutil -extract "$key" raw -o - "$APP_PATH/Contents/Info.plist")"
    if [[ -z "$value" ]]; then
        echo "エラー: Info.plist の $key が空です。" >&2
        exit 1
    fi
done

# MARK: - 3. アプリの公証とステープル

if [[ $DRY_RUN -eq 0 ]]; then
    log "アプリを公証します(数分かかります)"
    ditto -c -k --keepParent "$APP_PATH" "$OUT_DIR/$APP_NAME.zip"
    notarize "$OUT_DIR/$APP_NAME.zip"
    rm "$OUT_DIR/$APP_NAME.zip"
    xcrun stapler staple "$APP_PATH"
fi

# MARK: - 4. DMG

log "DMG を作ります"
STAGING="$OUT_DIR/dmg"
mkdir -p "$STAGING"
cp -R "$APP_PATH" "$STAGING/"
ln -s /Applications "$STAGING/Applications"
hdiutil create -volname "$APP_NAME" -srcfolder "$STAGING" -ov -format UDZO "$DMG_PATH"
rm -rf "$STAGING"

if [[ $DRY_RUN -eq 0 ]]; then
    codesign --force --sign "$SIGN_IDENTITY" --timestamp ${KEYCHAIN_ARGS[@]+"${KEYCHAIN_ARGS[@]}"} "$DMG_PATH"

    log "DMG を公証します(数分かかります)"
    notarize "$DMG_PATH"
    xcrun stapler staple "$DMG_PATH"

    log "Gatekeeper の判定を確かめます"
    spctl --assess --type open --context context:primary-signature --verbose=2 "$DMG_PATH"
    spctl --assess --type execute --verbose=2 "$APP_PATH"
fi

# MARK: - 5. appcast.xml(自動アップデートの更新情報)

log "appcast.xml を作ります"
SIGN_UPDATE="$DERIVED_DATA/SourcePackages/artifacts/sparkle/Sparkle/bin/sign_update"
if [[ -n "${SPARKLE_PRIVATE_KEY:-}" ]]; then
    ENCLOSURE_ATTRS="$(printf '%s' "$SPARKLE_PRIVATE_KEY" | "$SIGN_UPDATE" --ed-key-file - "$DMG_PATH")"
else
    ENCLOSURE_ATTRS="$("$SIGN_UPDATE" --account "${SPARKLE_KEY_ACCOUNT:-decalendar}" "$DMG_PATH")"
fi

escape_xml() {
    sed -e 's/&/\&amp;/g' -e 's/</\&lt;/g' -e 's/>/\&gt;/g'
}

NOTES="${RELEASE_NOTES:-}"
DESCRIPTION_HTML="<p>decalendar $VERSION を公開しました。</p>"
if [[ -n "$NOTES" ]]; then
    DESCRIPTION_HTML="$(printf '%s\n' "$NOTES" | escape_xml | awk 'NF { printf "<p>%s</p>", $0 }')"
fi

cat > "$APPCAST_PATH" <<EOF
<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
    <channel>
        <title>$APP_NAME</title>
        <link>https://github.com/$GITHUB_REPOSITORY</link>
        <language>ja</language>
        <item>
            <title>$VERSION</title>
            <pubDate>$(LC_ALL=C date -u "+%a, %d %b %Y %H:%M:%S +0000")</pubDate>
            <sparkle:version>$BUILD_NUMBER</sparkle:version>
            <sparkle:shortVersionString>$VERSION</sparkle:shortVersionString>
            <sparkle:minimumSystemVersion>$MINIMUM_SYSTEM_VERSION</sparkle:minimumSystemVersion>
            <sparkle:fullReleaseNotesLink>$RELEASE_PAGE_URL</sparkle:fullReleaseNotesLink>
            <description><![CDATA[$DESCRIPTION_HTML]]></description>
            <enclosure url="$DOWNLOAD_URL" type="application/octet-stream" $ENCLOSURE_ATTRS />
        </item>
    </channel>
</rss>
EOF
xmllint --noout "$APPCAST_PATH"

# DMG の SHA-256。DMG と同じフォルダーで計算し、ファイル名だけを書く(shasum -c でそのまま確かめられる)。
(cd "$OUT_DIR" && shasum -a 256 "$DMG_NAME" > "$DMG_NAME.sha256")

log "完了"
echo "  $DMG_PATH"
echo "  $SHA256_PATH"
echo "  $DSYMS_ZIP_PATH"
echo "  $APPCAST_PATH"
cat "$SHA256_PATH"
