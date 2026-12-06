import Foundation
import MCP

// decalendar-mcp: AI クライアントと標準入出力で MCP の通信をし、tools/call を起動中のアプリに渡す(F12)。
// 標準出力は MCP 専用。記録は標準エラーに出す。

setvbuf(stderr, nil, _IOLBF, 0)

let appURL = AppLocator.appBundleURL()
let appVersion = AppLocator.appVersion(of: appURL) ?? "unknown"

let endpoint = MCPBridgeEndpoint.standard
var socketPaths = endpoint.candidates
var launchTimeout: TimeInterval = 10
var responseTimeout: TimeInterval = 30
var allowsLaunch = true

#if DEBUG || DECALENDAR_TEST_HOOKS
// 結合テストのための切り替え(Debug ビルドと、テスト用の条件を付けたビルドだけ。配布のビルドには入らない)。
let environment = ProcessInfo.processInfo.environment
if let path = environment["DECALENDAR_MCP_SOCKET"], !path.isEmpty { socketPaths = [path] }
if environment["DECALENDAR_MCP_NO_LAUNCH"] == "1" { allowsLaunch = false }
if let text = environment["DECALENDAR_MCP_LAUNCH_TIMEOUT"], let value = TimeInterval(text) { launchTimeout = value }
if let text = environment["DECALENDAR_MCP_RESPONSE_TIMEOUT"], let value = TimeInterval(text) { responseTimeout = value }
#endif

// 文の言語は、アプリが起動のたびに書く表示の言語(`displayLanguage`)。文を作るたびに読む。
var defaultsDomain = Bundle.main.bundleIdentifier ?? LanguageDefaults.appBundleIdentifier
#if DEBUG || DECALENDAR_TEST_HOOKS
if let domain = environment["DECALENDAR_MCP_DEFAULTS_DOMAIN"], !domain.isEmpty { defaultsDomain = domain }
#endif
let preferenceReader = HelperLanguage.preferenceReader(domain: defaultsDomain)

let launchApp: (@Sendable () async throws -> Void)? = {
    guard allowsLaunch, let appURL else { return nil }
    return { try await AppLauncher.launch(appURL: appURL) }
}()

let client = MCPBridgeClient(
    configuration: .init(
        socketPaths: socketPaths,
        launchApp: launchApp,
        launchTimeout: launchTimeout,
        responseTimeout: responseTimeout,
        isUsablePath: { endpoint.isUsableForConnecting($0) }
    )
)
let forwarder = ToolCallForwarder(client: client, messageBundle: { HelperLanguage.messageBundle(read: preferenceReader) })

let server = Server(
    name: "decalendar",
    version: appVersion,
    instructions: MCPToolCatalog.instructions,
    capabilities: .init(tools: .init(listChanged: false))
)
await server.withMethodHandler(ListTools.self) { _ in
    .init(tools: ToolCallForwarder.sdkTools)
}
await server.withMethodHandler(CallTool.self) { parameters in
    await forwarder.call(parameters)
}
try await server.start(transport: SanitizingTransport())
// 標準入力が閉じたら終わる。
await server.waitUntilCompleted()
