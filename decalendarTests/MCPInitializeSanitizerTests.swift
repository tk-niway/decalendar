import Foundation
import Testing
@testable import decalendar

struct MCPInitializeSanitizerTests {
    private func initialize(id: String, experimental: String?, extra: String = "") -> Data {
        let experimentalPart = experimental.map { #""experimental":\#($0),"# } ?? ""
        return Data(#"{"jsonrpc":"2.0","id":\#(id),"method":"initialize","params":{"protocolVersion":"2025-06-18","capabilities":{\#(experimentalPart)\#(extra)"roots":{"listChanged":true},"elicitation":{}},"clientInfo":{"name":"t","version":"1"}}}"#.utf8)
    }

    private func parse(_ data: Data) throws -> JSONValue {
        try JSONDecoder().decode(JSONValue.self, from: data)
    }

    @Test("オブジェクトの値を持つ experimental を取り除き、ほかは残す(整数の id)")
    func removesObjectExperimentalIntID() throws {
        let output = MCPInitializeSanitizer.sanitize(initialize(id: "7", experimental: #"{"codex/sandbox-state":{}}"#))
        let json = try parse(output)
        #expect(json["params"]?["capabilities"]?["experimental"] == nil)
        #expect(json["params"]?["capabilities"]?["roots"] == ["listChanged": true])
        #expect(json["params"]?["capabilities"]?["elicitation"] == [:])
        #expect(json["params"]?["protocolVersion"] == "2025-06-18")
        #expect(json["params"]?["clientInfo"] == ["name": "t", "version": "1"])
        #expect(json["method"] == "initialize")
        #expect(json["jsonrpc"] == "2.0")
        #expect(json["id"] == .number(7))
        // 整数のまま出力される(7.0 にならない)。
        let text = String(decoding: output, as: UTF8.self)
        #expect(text.contains(#""id":7"#) && !text.contains(#""id":7."#))
    }

    @Test("文字列の id は文字列のまま")
    func removesObjectExperimentalStringID() throws {
        let output = MCPInitializeSanitizer.sanitize(initialize(id: #""abc-1""#, experimental: #"{"a":{"b":1}}"#))
        let json = try parse(output)
        #expect(json["id"] == .string("abc-1"))
        #expect(json["params"]?["capabilities"]?["experimental"] == nil)
    }

    @Test("値が文字列でないものが 1 つでもあれば取り除く")
    func removesMixedExperimental() throws {
        let output = MCPInitializeSanitizer.sanitize(initialize(id: "1", experimental: #"{"a":"x","b":true}"#))
        #expect(try parse(output)["params"]?["capabilities"]?["experimental"] == nil)
    }

    @Test("値がすべて文字列の experimental はそのまま")
    func keepsStringExperimental() {
        let input = initialize(id: "1", experimental: #"{"a":"x","b":"y"}"#)
        #expect(MCPInitializeSanitizer.sanitize(input) == input)
    }

    @Test("experimental がなければそのまま")
    func keepsWithoutExperimental() {
        let input = initialize(id: "1", experimental: nil)
        #expect(MCPInitializeSanitizer.sanitize(input) == input)
    }

    @Test("initialize 以外は 1 バイトも変えない")
    func keepsOtherMessages() {
        let messages = [
            #"{"jsonrpc":"2.0","id":2,"method":"tools/list","params":{"capabilities":{"experimental":{"a":{}}}}}"#,
            #"{"jsonrpc":"2.0","method":"notifications/initialized"}"#,
            #"{"jsonrpc":"2.0","id":1,"result":{"experimental":{"a":{}}}}"#,
            #"[{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"capabilities":{"experimental":{"a":{}}}}}]"#,
        ]
        for message in messages {
            let input = Data(message.utf8)
            #expect(MCPInitializeSanitizer.sanitize(input) == input)
        }
    }

    @Test("不正な JSON と、params のない initialize はそのまま")
    func keepsInvalidAndParamless() {
        for message in ["not json", "", #"{"jsonrpc":"2.0","id":1,"method":"initialize"}"#] {
            let input = Data(message.utf8)
            #expect(MCPInitializeSanitizer.sanitize(input) == input)
        }
    }

    @Test("Double で正確に表せない数値の id は、バイト列をそのまま返す")
    func keepsUnrepresentableID() {
        for id in ["12345678901234567890", "1.5"] {
            let input = initialize(id: id, experimental: #"{"a":{}}"#)
            #expect(MCPInitializeSanitizer.sanitize(input) == input)
        }
    }

    @Test("experimental が null、文字列、配列なら取り除く")
    func removesNonObjectExperimental() throws {
        for value in ["null", #""x""#, "[]"] {
            let output = MCPInitializeSanitizer.sanitize(initialize(id: "1", experimental: value))
            #expect(try parse(output)["params"]?["capabilities"]?["experimental"] == nil)
        }
    }

    @Test("空のオブジェクトの experimental はそのまま")
    func keepsEmptyExperimental() {
        let input = initialize(id: "1", experimental: "{}")
        #expect(MCPInitializeSanitizer.sanitize(input) == input)
    }

    @Test("capabilities がオブジェクトでなければそのまま")
    func keepsNonObjectCapabilities() {
        let input = Data(#"{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"capabilities":"x"}}"#.utf8)
        #expect(MCPInitializeSanitizer.sanitize(input) == input)
    }

    @Test("日本語、スラッシュ、制御文字のエスケープは、再エンコード後も同じ値")
    func preservesStrings() throws {
        let input = Data(#"{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"capabilities":{"experimental":{"a":{}}},"clientInfo":{"name":"日本語/テスト\u0001\n","version":"1"}}}"#.utf8)
        let before = try parse(input)["params"]?["clientInfo"]
        let output = MCPInitializeSanitizer.sanitize(input)
        #expect(try parse(output)["params"]?["capabilities"]?["experimental"] == nil)
        #expect(try parse(output)["params"]?["clientInfo"] == before)
        #expect(before?["name"] == .string("日本語/テスト\u{01}\n"))
    }
}
