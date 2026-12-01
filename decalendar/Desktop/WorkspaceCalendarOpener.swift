import AppKit

/// `NSWorkspace` で標準のカレンダーアプリを開く実装。
/// `ical://` を既定のアプリに任せず、標準のカレンダーアプリ(`com.apple.iCal`)を指定して開く。
struct WorkspaceCalendarOpener: CalendarAppOpening {
    static let bundleIdentifier = "com.apple.iCal"

    struct AppNotFound: Error {}

    func openEvent(_ url: URL) async throws {
        let app = try appURL()
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = true
        _ = try await NSWorkspace.shared.open([url], withApplicationAt: app, configuration: configuration)
    }

    func openAppOnly() async throws {
        let app = try appURL()
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = true
        _ = try await NSWorkspace.shared.openApplication(at: app, configuration: configuration)
    }

    private func appURL() throws -> URL {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: Self.bundleIdentifier) else {
            throw AppNotFound()
        }
        return url
    }
}
