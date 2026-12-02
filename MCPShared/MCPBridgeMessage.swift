import Foundation

/// ヘルパー → アプリの要求(1 行に 1 つの JSON)。
nonisolated struct MCPBridgeRequest: Codable, Hashable, Sendable {
    /// この形式の版。
    static let currentVersion = 1

    var v: Int
    var id: Int
    var tool: String
    var arguments: JSONValue?

    init(v: Int = MCPBridgeRequest.currentVersion, id: Int, tool: String, arguments: JSONValue? = nil) {
        self.v = v
        self.id = id
        self.tool = tool
        self.arguments = arguments
    }
}

/// アプリ → ヘルパーの返事。成功なら `result`、断る・失敗なら `message`。
nonisolated struct MCPBridgeResponse: Codable, Hashable, Sendable {
    var v: Int
    var id: Int
    var isError: Bool
    var result: JSONValue?
    var message: String?

    private enum CodingKeys: String, CodingKey {
        case v, id
        case isError = "is_error"
        case result, message
    }

    init(v: Int = MCPBridgeRequest.currentVersion, id: Int, isError: Bool, result: JSONValue? = nil, message: String? = nil) {
        self.v = v
        self.id = id
        self.isError = isError
        self.result = result
        self.message = message
    }

    static func success(id: Int, result: JSONValue) -> MCPBridgeResponse {
        MCPBridgeResponse(id: id, isError: false, result: result)
    }

    static func failure(id: Int, message: String) -> MCPBridgeResponse {
        MCPBridgeResponse(id: id, isError: true, message: message)
    }
}

/// 1 行ずつの JSON にする・読む。
nonisolated enum MCPBridgeCoding {
    static func line<T: Encodable>(_ value: T) -> Data? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.withoutEscapingSlashes]
        guard var data = try? encoder.encode(value) else { return nil }
        data.append(0x0A)
        return data
    }

    static func decode<T: Decodable>(_ type: T.Type, from line: Data) -> T? {
        try? JSONDecoder().decode(type, from: line)
    }
}

/// 届いたバイト列を `\n` で 1 行ずつに分ける。1 行の上限を超えたら `isOverflowed` になる。
nonisolated struct MCPLineBuffer: Sendable {
    /// 1 行の上限(4 MB)。
    static let maxLineLength = 4 * 1024 * 1024

    private var buffer = Data()
    private(set) var isOverflowed = false
    private let limit: Int

    init(limit: Int = MCPLineBuffer.maxLineLength) {
        self.limit = limit
    }

    /// データを足し、そろった行(`\n` を除く、空行を除く)を返す。
    mutating func append(_ data: Data) -> [Data] {
        guard !isOverflowed else { return [] }
        buffer.append(data)
        var lines: [Data] = []
        while let newline = buffer.firstIndex(of: 0x0A) {
            let line = buffer[buffer.startIndex..<newline]
            if line.count > limit {
                isOverflowed = true
                buffer.removeAll()
                return lines
            }
            if !line.isEmpty { lines.append(Data(line)) }
            buffer = Data(buffer[buffer.index(after: newline)...])
        }
        if buffer.count > limit {
            isOverflowed = true
            buffer.removeAll()
        }
        return lines
    }
}
