// Standalone test for which stored bindings survive launch: only a library that loaded may prune.
import Foundation

enum AppLauncher {
    static func toggle(bundleID: String) {}
    static func openSettingsPane(bundleID: String) {}
}

enum Permissions {
    static func isAccessibilityTrusted() -> Bool { false }
}

@main
@MainActor
struct HotKeyPruneTests {
    static var failures = 0

    static func expect(_ condition: Bool, _ message: String) {
        print("\(condition ? "PASS" : "FAIL")  \(message)")
        if !condition { failures += 1 }
    }

    static func main() {
        // The process name is this harness's own defaults domain, so no app's bindings are read.
        let domain = ProcessInfo.processInfo.processName
        UserDefaults.standard.removePersistentDomain(forName: domain)

        let link = UUID()
        let action = UUID()
        store([link], key: "boundQuicklinkIDs") { .quicklink(id: $0) }
        store([action], key: "boundQuickActionIDs") { .quickAction(id: $0) }

        let unread = start(quicklinkIDs: nil, quickActionIDs: nil)
        expect(
            unread.binding(for: .quicklink(id: link)) != nil,
            "a quicklink library that would not read keeps its shortcuts")
        expect(
            unread.binding(for: .quickAction(id: action)) != nil,
            "a Quick Action file that would not read keeps its shortcuts")

        let read = start(quicklinkIDs: [], quickActionIDs: [action])
        expect(
            read.binding(for: .quicklink(id: link)) == nil && read.boundQuicklinkIDs.isEmpty,
            "a quicklink deleted while the app was closed loses its shortcut")
        expect(
            read.binding(for: .quickAction(id: action)) != nil,
            "an action still in its library keeps its shortcut")

        print(failures == 0 ? "\nALL PASSED" : "\n\(failures) FAILED")
        eraseDomain(domain)
        exit(failures == 0 ? 0 : 1)
    }

    /// `removePersistentDomain` only empties the domain; cfprefsd still leaves the plist on disk.
    private static func eraseDomain(_ domain: String) {
        UserDefaults.standard.removePersistentDomain(forName: domain)
        UserDefaults.standard.synchronize()
        try? FileManager.default.removeItem(
            at: URL.libraryDirectory.appending(path: "Preferences/\(domain).plist"))
    }

    private static func store(_ ids: [UUID], key: String, action: (UUID) -> HotKeyAction) {
        UserDefaults.standard.set(ids.map { $0.uuidString.lowercased() }, forKey: key)
        let shortcut = KeyShortcut(carbonKeyCode: 0, carbonModifiers: 0x1F00)
        guard let data = try? JSONEncoder().encode(HotKeyBinding.combo(shortcut)) else { return }
        for id in ids {
            UserDefaults.standard.set(
                String(decoding: data, as: UTF8.self), forKey: action(id).defaultsKey)
        }
    }

    /// Refusing every action keeps the harness from claiming a real system-wide chord.
    private static func start(
        quicklinkIDs: Set<UUID>?, quickActionIDs: Set<UUID>?
    ) -> HotKeyManager {
        let manager = HotKeyManager()
        manager.allowsAction = { _ in false }
        manager.start(
            customCommandIDs: [], quicklinkIDs: quicklinkIDs, windowLayoutIDs: [], windowRoomIDs: [],
            customWindowSizeIDs: [], quickActionIDs: quickActionIDs)
        return manager
    }
}
