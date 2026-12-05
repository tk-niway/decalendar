import Foundation
import MCP

/// MCP の `tools/list` と `tools/call` を、`MCPToolCatalog` とアプリへの要求に結びつける(F12)。
struct ToolCallForwarder: Sendable {
    let client: MCPBridgeClient
    /// 文を引く Bundle。文を作るたびに呼ぶ(アプリが再起動して言語が変わっても追いつくため)。
    let messageBundle: @Sendable () -> Bundle

    init(client: MCPBridgeClient, messageBundle: @escaping @Sendable () -> Bundle = { .main }) {
        self.client = client
        self.messageBundle = messageBundle
    }

    /// ツールの定義を SDK の `Tool` にする。
    static var sdkTools: [Tool] {
        MCPToolCatalog.tools.map { definition in
            Tool(
                name: definition.name.rawValue,
                title: definition.title,
                description: definition.description,
                inputSchema: value(from: definition.inputSchema),
                annotations: Tool.Annotations(
                    readOnlyHint: definition.readOnlyHint,
                    destructiveHint: definition.destructiveHint,
                    idempotentHint: definition.idempotentHint,
                    openWorldHint: definition.openWorldHint
                )
            )
        }
    }

    /// `JSONValue` を SDK の `Value` に直す(JSON を経由する)。
    static func value(from json: JSONValue) -> Value {
        guard let data = try? JSONEncoder().encode(json),
              let value = try? JSONDecoder().decode(Value.self, from: data)
        else { return .null }
        return value
    }

    static func json(from arguments: [String: Value]?) -> JSONValue? {
        guard let arguments,
              let data = try? JSONEncoder().encode(arguments),
              let json = try? JSONDecoder().decode(JSONValue.self, from: data)
        else { return nil }
        return json
    }

    func call(_ parameters: CallTool.Parameters) async -> CallTool.Result {
        guard let tool = MCPToolName(rawValue: parameters.name) else {
            return Self.failure(MCPMessages.unknownTool(parameters.name, bundle: messageBundle()))
        }
        do {
            let response = try await client.call(tool: tool.rawValue, arguments: Self.json(from: parameters.arguments))
            if response.isError {
                return Self.failure(response.message ?? MCPMessages.malformedRequest(bundle: messageBundle()))
            }
            // 結果は 1 行の JSON の文字だけで返す(structuredContent は付けない)。
            let text = (response.result ?? .object([:])).compactString()
            return CallTool.Result(content: [.text(text: text, annotations: nil, _meta: nil)], isError: false)
        } catch MCPBridgeClientError.launchFailed {
            return Self.failure(MCPMessages.launchFailed(bundle: messageBundle()))
        } catch MCPBridgeClientError.connectFailed(let detail) {
            return Self.failure(MCPMessages.connectFailed(detail, bundle: messageBundle()))
        } catch MCPBridgeClientError.timedOut {
            return Self.failure(MCPMessages.noResponse(isWrite: tool.isWrite, bundle: messageBundle()))
        } catch {
            return Self.failure(MCPMessages.disconnected(isWrite: tool.isWrite, bundle: messageBundle()))
        }
    }

    private static func failure(_ message: String) -> CallTool.Result {
        CallTool.Result(content: [.text(text: message, annotations: nil, _meta: nil)], isError: true)
    }
}
