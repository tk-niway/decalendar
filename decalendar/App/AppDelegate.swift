import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    let model = AppModel()
    let updater = AppUpdater()

    func applicationDidFinishLaunching(_ notification: Notification) {
        model.start()
    }
}
