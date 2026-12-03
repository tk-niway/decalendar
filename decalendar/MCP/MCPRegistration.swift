import Foundation

/// AI クライアントへの登録に使う文字列やファイルの中身(F12)。純粋な関数だけを置く。
enum MCPRegistration {
    /// Claude Desktop の拡張機能の `homepage`。
    static let homepageURL = "https://github.com/tk-niway/decalendar"
    /// 拡張機能の作者名。
    static let authorName = "woube"

    // MARK: - Claude Code

    /// 単一引用符で囲む。パスの中の `'` は `'\''` にする。
    static func shellQuote(_ text: String) -> String {
        "'" + text.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    /// Claude Code に登録するコマンド。同じ名前の登録を先に消すので、何度実行しても失敗しない(アプリを移した後の登録し直しにも使える)。
    static func claudeCodeCommand(helperPath: String) -> String {
        "claude mcp remove --scope user decalendar >/dev/null 2>&1; claude mcp add --scope user decalendar -- \(shellQuote(helperPath))"
    }

    // MARK: - ChatGPT

    /// ChatGPT の入力欄に貼る文字列。ヘルパーのパスそのもの(引用符なし)。
    static func chatGPTCommand(helperPath: String) -> String {
        helperPath
    }

    // MARK: - Claude Desktop(.mcpb)

    /// 拡張機能の中のシェルスクリプト。インストール済みのアプリの中のヘルパーを呼ぶだけ。
    static func launcherScript(helperPath: String) -> String {
        "#!/bin/sh\nexec \(shellQuote(helperPath)) \"$@\"\n"
    }

    /// 拡張機能の `manifest.json` の内容。
    static func manifest(version: String, helperPath: String, includesIcon: Bool) -> JSONValue {
        func tool(_ name: String, _ description: String) -> JSONValue {
            ["name": .string(name), "description": .string(description)]
        }
        var object: [String: JSONValue] = [
            "manifest_version": "0.3",
            "name": "decalendar",
            "display_name": .string(MCPAppName.display),
            "version": .string(version),
            "description": .string("Mac のカレンダーの予定を、\(MCPAppName.display) を通して確かめ、作成・変更・削除します。"),
            "author": ["name": .string(authorName)],
            "homepage": .string(homepageURL),
            "server": [
                "type": "binary",
                "entry_point": "server/decalendar-mcp",
                "mcp_config": ["command": .string(helperPath), "args": []],
            ],
            "tools": [
                tool("list_calendars", "カレンダーの一覧"),
                tool("list_events", "期間を指定して予定の一覧を得る"),
                tool("get_event", "予定の詳細を得る"),
                tool("create_event", "予定を作る(設定で許可したときだけ)"),
                tool("update_event", "予定を変える(設定で許可したときだけ)"),
                tool("delete_event", "予定を削除する(設定で許可したときだけ)"),
            ],
            "tools_generated": false,
            "compatibility": ["platforms": ["darwin"]],
        ]
        if includesIcon { object["icon"] = "icon.png" }
        return .object(object)
    }

    static func manifestData(version: String, helperPath: String, includesIcon: Bool) -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return (try? encoder.encode(manifest(version: version, helperPath: helperPath, includesIcon: includesIcon))) ?? Data()
    }

    // MARK: - アプリの場所

    /// アプリが一時的な場所で動いているか。`/AppTranslocation/` の下、または読み取り専用のボリューム(DMG から直接起動)。
    /// その場所は次の起動で使えなくなるので、登録しても使えなくなる。
    static func isTemporaryLocation(appPath: String, volumeIsReadOnly: Bool) -> Bool {
        appPath.contains("/AppTranslocation/") || volumeIsReadOnly
    }

    static func isTemporaryLocation(appURL: URL) -> Bool {
        let readOnly = (try? appURL.resourceValues(forKeys: [.volumeIsReadOnlyKey]).volumeIsReadOnly) ?? false
        return isTemporaryLocation(appPath: appURL.path, volumeIsReadOnly: readOnly)
    }
}
