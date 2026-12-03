import Foundation

/// 受け取った `initialize` 要求から、読めない `capabilities.experimental` を取り除く。
///
/// Swift SDK(0.12.1)は `Client.Capabilities.experimental` を `[String: String]` として読む。
/// しかし MCP の仕様では値はオブジェクトで、ChatGPT は `{"codex/sandbox-state": {}}` のように送る。
/// そのままだと読み込みに失敗し、`initialize` がエラーになる
/// (modelcontextprotocol/swift-sdk の issue #262、#287)。
/// ヘルパーはクライアントの capabilities を使わないので、読めない `experimental` は捨ててよい。
/// それ以外のメッセージと、値がすべて文字列の `experimental` は、1 バイトも変えずに返す。
nonisolated enum MCPInitializeSanitizer {
    static func sanitize(_ message: Data) -> Data {
        guard case .object(var root)? = try? JSONDecoder().decode(JSONValue.self, from: message),
              root["method"] == .string("initialize"),
              case .object(var params)? = root["params"],
              case .object(var capabilities)? = params["capabilities"],
              let experimental = capabilities["experimental"] else {
            return message
        }
        if case .object(let entries) = experimental, entries.values.allSatisfy({ $0.stringValue != nil }) {
            return message
        }
        // 再エンコードで精度が落ちる数値の id(整数でない、または 2^53 より大きい)は、手を付けずに返す。
        if case .number(let id)? = root["id"], id != id.rounded() || abs(id) > 9_007_199_254_740_992 {
            return message
        }
        capabilities["experimental"] = nil
        params["capabilities"] = .object(capabilities)
        root["params"] = .object(params)
        return (try? JSONEncoder().encode(JSONValue.object(root))) ?? message
    }
}
