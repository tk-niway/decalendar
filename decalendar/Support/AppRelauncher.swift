import Foundation

/// アプリの終了を待ってから開き直す、小さなシェルを起動する(言語の変更の再起動)。
///
/// シェルはアプリのプロセスが終わるのを待ち、`open -F` で開き直す(ウインドウを復元しない)。
/// 前のプロセスが終わってから開くので、2 つのアプリが同時に動かず、AI 連携のソケット、ホットキー、
/// メニューバーの項目がぶつからない。Sparkle が終了時に入れるアップデートを持っているときは、
/// 入れ終わる(`CFBundleVersion` が新しい版になる)のを待ってから開く。
enum AppRelauncher {
    /// 待って開くスクリプト。引数は、アプリの PID、アプリのパス、`open` のコマンド、待つ版(なければ空)。
    static let script = """
    pid="$1"; app="$2"; open_cmd="$3"; version="$4"
    i=0
    while kill -0 "$pid" 2>/dev/null; do
      i=$((i+1)); [ "$i" -ge 300 ] && exit 1
      sleep 0.1
    done
    if [ -n "$version" ]; then
      j=0
      until [ "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$app/Contents/Info.plist" 2>/dev/null)" = "$version" ]; do
        j=$((j+1)); [ "$j" -ge 600 ] && break
        sleep 0.1
      done
    fi
    n=0
    until "$open_cmd" -F "$app"; do
      n=$((n+1)); [ "$n" -ge 5 ] && exit 1
      sleep 1
    done
    """

    /// `/bin/sh -c script sh <pid> <appPath> <openCommand> <waitForVersion>` を起動する。
    /// `waitForVersion` は、終了時に入るアップデートの版(なければ nil)。テストでは `openCommand` を差し替える。
    /// 起動できなければ投げる(呼ぶ側は、アプリを終了しない)。
    static func spawn(
        pid: Int32 = ProcessInfo.processInfo.processIdentifier,
        appPath: String = Bundle.main.bundlePath,
        openCommand: String = "/usr/bin/open",
        waitForVersion: String? = nil
    ) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = ["-c", script, "sh", String(pid), appPath, openCommand, waitForVersion ?? ""]
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
    }
}
