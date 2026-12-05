#!/bin/bash
# 文言のカタログ(decalendar/Localizable.xcstrings)とコードのずれを探す。手元で実行する(CI では動かさない)。
#
#   scripts/check-localization.sh           ずれがあれば、キーを出して失敗で終わる
#   scripts/check-localization.sh --write   カタログにキーを足す(ja の値は、キー自身を入れる)。stale のキーは消す
#
# アプリをビルドして、コードが使うキーを集め、カタログのコピーに同期して、元と比べる。
# ビルドの出力は一時フォルダに置き、作業ツリーには生成物を残さない。
# 毎回ビルドの出力を消すのは、消したファイルや変えた文言の古い情報が残ると、カタログの古いキー(stale)を見逃すため。
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
tmp="${TMPDIR:-/tmp}"
tmp="${tmp%/}"
derived="$tmp/decalendar-l10n"
work="$tmp/decalendar-l10n-catalog"
catalog="$root/decalendar/Localizable.xcstrings"
mode=""
if [ "${1:-}" = "--write" ]; then mode="--write"; fi

rm -rf "$derived" "$work"
mkdir -p "$work"

xcodebuild_args=(
  build
  -project "$root/decalendar.xcodeproj"
  -scheme decalendar
  -configuration Debug
  -destination "platform=macOS,arch=$(uname -m)"
  -derivedDataPath "$derived"
  CODE_SIGNING_ALLOWED=NO
)
if [ -n "${CLONED_SOURCE_PACKAGES_PATH:-}" ]; then
  xcodebuild_args+=(-clonedSourcePackagesDirPath "$CLONED_SOURCE_PACKAGES_PATH" -disableAutomaticPackageResolution)
fi
log="$work/build.log"
if ! xcodebuild "${xcodebuild_args[@]}" > "$log" 2>&1; then
  tail -30 "$log" >&2
  echo "ビルドに失敗しました" >&2
  exit 1
fi

# アプリのターゲットの .stringsdata だけを集める。
stringsdata=()
while IFS= read -r file; do
  stringsdata+=("$file")
done < <(find "$derived" -path '*decalendar.build*' -not -path '*decalendar-mcp.build*' -name '*.stringsdata' | sort)
if [ "${#stringsdata[@]}" -eq 0 ]; then
  echo ".stringsdata が見つかりません" >&2
  exit 1
fi

# ファイル名がテーブル名になるので、名前は変えずにコピーする。
cp "$catalog" "$work/Localizable.xcstrings"
sync_args=()
for file in "${stringsdata[@]}"; do sync_args+=(--stringsdata "$file"); done
xcrun xcstringstool sync "$work/Localizable.xcstrings" "${sync_args[@]}"

# shellcheck disable=SC2086
xcrun swift "$root/scripts/localization-catalog.swift" "$catalog" "$work/Localizable.xcstrings" $mode
