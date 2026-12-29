import AppKit

/// Every way of closing, on every kind of screen, under each delay, against what the next open shows.
@main
@MainActor
struct PaletteReopenTests {
    static var failures = 0
    static var passes = 0

    static func expect(_ condition: Bool, _ message: String) {
        if condition {
            passes += 1
        } else {
            failures += 1
            print("FAIL: \(message)")
        }
    }

    static func main() async {
        closingTable()
        paletteShortcut()
        screenShortcut()
        openingWhileUp()
        extensionScreens()
        hiddenErrands()
        await fileSearchReturns()
        await delayEnds()
        await signIn()
        closeOptions()
        print("\(passes) passed, \(failures) failed")
        if failures > 0 { exit(1) }
    }

    // MARK: - The table

    /// The user's own gestures, named as the docs name them; the reason is what each call site passes.
    enum Close: CaseIterable {
        case escape, commandW, action, copy, paste, dragOut, back
        case clickAway, oncastShortcut, sequentialPaste
        case extensionDefault, extensionImmediate, extensionSuspended

        enum Leaves { case root, delay, screen }

        var leaves: Leaves {
            switch self {
            case .escape, .commandW, .action, .copy, .paste, .dragOut, .back, .extensionImmediate: .root
            case .clickAway, .oncastShortcut, .sequentialPaste, .extensionDefault: .delay
            case .extensionSuspended: .screen
            }
        }

        @MainActor func perform(on world: World) {
            let coordinator = world.coordinator
            switch self {
            case .escape, .commandW: coordinator.hidePalette()
            case .action, .copy: coordinator.hidePalette(restoreFocus: false)
            case .paste: _ = coordinator.dismissForPaste()
            case .dragOut: coordinator.dragLanded()
            case .back: coordinator.leaveScreen()
            case .clickAway: coordinator.hidePalette(.setAside, restoreFocus: false)
            case .oncastShortcut: coordinator.togglePalette()
            case .sequentialPaste: coordinator.hidePalette(.setAside)
            case .extensionDefault: _ = coordinator.dismissForPaste(.setAside)
            case .extensionImmediate: coordinator.hidePalette(.finished, restoreFocus: false)
            case .extensionSuspended: coordinator.hidePalette(.held, restoreFocus: false)
            }
        }
    }

    static func closingTable() {
        let screens: [PaletteMode] = [
            .launcher, .clipboard, .emoji, .fileSearch, .quicklinks, .snippets, .schedule, .dictionary,
            .calculatorHistory, .ai, .extensionCommand
        ]
        for close in Close.allCases {
            for mode in screens {
                for timeout in PopToRootTimeout.allCases {
                    for past in [false, true] {
                        let world = World(timeout: timeout)
                        world.open(mode)
                        close.perform(on: world)
                        let name = "\(close) on \(mode), \(timeout)\(past ? ", after the delay" : "")"
                        expect(!world.window.isVisible, "\(name): closes")
                        world.clock.advance(by: past ? .seconds(timeout.interval + 1) : .milliseconds(1))
                        world.coordinator.showPalette(mode: .launcher, restoreAnyMode: true)
                        let kept =
                            switch close.leaves {
                            case .root: false
                            case .delay: timeout != .immediately && !past
                            case .screen: true
                            }
                        expect(
                            kept ? world.isAsLeft(mode) : world.isBlankRoot,
                            "\(name): \(kept ? "returns as it was left" : "opens an empty root search")")
                    }
                }
            }
        }
    }

    // MARK: - Shortcuts

    static func paletteShortcut() {
        for mode in [PaletteMode.launcher, .clipboard, .fileSearch, .extensionCommand] {
            let world = World()
            world.open(mode)
            world.coordinator.togglePalette()
            expect(!world.window.isVisible, "the Oncast shortcut closes \(mode)")
            world.coordinator.togglePalette()
            expect(world.window.isVisible && world.isAsLeft(mode), "and pressed again brings \(mode) back")
            expect(world.window.selectedQuery, "\(mode) comes back with its query selected")
        }
        let stacked = World()
        stacked.open(.launcher)
        stacked.coordinator.showPalette(mode: .clipboard)
        stacked.palette.query = "invoice"
        stacked.coordinator.togglePalette()
        stacked.coordinator.togglePalette()
        expect(
            stacked.palette.mode == .clipboard && stacked.palette.canGoBack,
            "a screen comes back with the search it was opened from still under it")
    }

    static func screenShortcut() {
        let world = World()
        world.coordinator.togglePalette(mode: .clipboard)
        world.leaveMarks()
        world.coordinator.togglePalette(mode: .clipboard)
        expect(!world.window.isVisible, "a screen's own shortcut closes it")
        world.coordinator.togglePalette(mode: .clipboard)
        expect(world.isAsLeft(.clipboard), "and brings it back as it was left")
        world.coordinator.togglePalette(mode: .clipboard)
        world.coordinator.togglePalette(mode: .emoji)
        expect(
            world.palette.mode == .emoji && world.palette.query.isEmpty && !world.palette.canGoBack,
            "another screen's shortcut opens that one fresh")
        world.coordinator.hidePalette()
        world.coordinator.togglePalette(mode: .emoji)
        expect(world.palette.query.isEmpty && world.palette.mode == .emoji, "a finished screen opens fresh")
        world.coordinator.togglePalette(mode: .emoji)
        world.coordinator.togglePalette(mode: .emoji, seeding: "cat")
        expect(world.palette.query == "cat", "a carried query always opens fresh")
    }

    static func openingWhileUp() {
        let world = World()
        world.open(.extensionCommand)
        world.coordinator.showPalette(mode: .extensionCommand, restoreAnyMode: true)
        expect(world.isAsLeft(.extensionCommand), "a sign-in landing on its own open screen keeps it")
        world.coordinator.showPalette(mode: .launcher, restoreAnyMode: true)
        expect(world.isAsLeft(.extensionCommand), "Open Oncast keeps the screen already up")
        world.open(.clipboard)
        world.coordinator.showPalette(mode: .extensionCommand, restoreAnyMode: true)
        expect(world.palette.mode == .extensionCommand, "a sign-in returns to its command from elsewhere")
    }

    // MARK: - Extensions

    static func extensionScreens() {
        let world = World()
        world.open(.extensionCommand)
        world.coordinator.leaveScreen()
        expect(world.isBlankRoot, "leaving a command opened by its shortcut leaves no dead screen")

        let hidden = World()
        hidden.open(.extensionCommand)
        hidden.coordinator.hidePalette(.setAside)
        hidden.coordinator.leaveScreen()
        hidden.coordinator.togglePalette()
        expect(hidden.isBlankRoot, "nor does one that finishes stopping after the palette closed")

        let launched = World()
        launched.open(.launcher)
        launched.coordinator.showPalette(mode: .extensionCommand)
        launched.coordinator.leaveScreen()
        expect(
            launched.window.isVisible && launched.palette.mode == .launcher
                && launched.palette.query == World.query,
            "a command run from a search steps back to it")

        let cleared = World()
        cleared.open(.launcher)
        cleared.coordinator.showPalette(mode: .extensionCommand)
        cleared.palette.query = "inside"
        cleared.palette.clearRootSearch()
        expect(cleared.palette.query == "inside", "clearing the root search leaves the command's own")
        expect(cleared.palette.pop() && cleared.palette.query.isEmpty, "and empties the one under it")

        let late = World(timeout: .immediately)
        late.open(.extensionCommand)
        late.coordinator.hidePalette(.held)
        late.coordinator.settle(.finished)
        late.coordinator.togglePalette()
        expect(late.isBlankRoot, "a later wish replaces the one a hidden command stated first")
    }

    // MARK: - Hidden

    static func hiddenErrands() {
        let world = World()
        world.open(.clipboard)
        world.coordinator.togglePalette()
        let hides = world.window.hides
        world.clock.advance(by: .seconds(40))
        world.coordinator.hidePalette(restoreFocus: false)
        expect(world.window.hides == hides, "an errand run while hidden hides nothing twice")
        world.clock.advance(by: .seconds(40))
        world.coordinator.togglePalette()
        expect(world.isAsLeft(.clipboard), "and leaves the screen set aside alone")

        world.coordinator.togglePalette()
        world.clock.advance(by: .seconds(89))
        world.coordinator.hidePalette(restoreFocus: false)
        world.clock.advance(by: .seconds(2))
        world.coordinator.togglePalette()
        expect(world.isBlankRoot, "nor does it restart the delay")
    }

    // MARK: - File Search

    static func fileSearchReturns() async {
        let world = World()
        world.coordinator.showPalette(mode: .fileSearch)
        world.palette.fileSearchFilter = .folders
        world.palette.query = "report"
        world.fileSearch.search("report", filter: .folders)
        await world.settleSearch()
        world.palette.selection = 7
        let rows = world.fileSearch.results
        world.palette.pickedRowID = { AnyHashable(rows[7].id) }
        let searches = await world.probe.calls.count
        world.coordinator.togglePalette()
        expect(world.fileSearch.results == rows, "the rows stay while the screen is set aside")
        world.coordinator.togglePalette()
        await world.settleSearch()
        let after = await world.probe.calls
        expect(after.last == "report/\(FileSearchFilter.folders)", "the filter still narrows the search")
        expect(after.count == searches, "and coming back runs no search of its own")
        expect(world.fileSearch.results == rows, "so the same rows are listed")
        expect(world.palette.selection == 7, "with the same one picked")

        world.coordinator.togglePalette()
        let token = world.palette.restoreToken
        world.coordinator.togglePalette()
        expect(world.palette.restoreToken != token, "the list is told to find the picked row")
        world.palette.restorePickedRow(in: ["new"] + rows.map { AnyHashable($0.id) })
        expect(world.palette.selection == 8, "a row that moved is still the one picked")
        world.palette.restorePickedRow(in: rows.map { AnyHashable($0.id) })
        expect(world.palette.selection == 8, "and it is looked for once")

        world.coordinator.hidePalette()
        expect(world.fileSearch.results.isEmpty, "a finished search drops its rows")
    }

    // MARK: - The delay

    static func delayEnds() async {
        let world = World(timeout: .afterFive, realTime: true)
        world.open(.clipboard)
        world.coordinator.togglePalette()
        try? await Task.sleep(for: .milliseconds(100))
        expect(world.palette.mode == .clipboard, "the screen waits out the delay")
        try? await Task.sleep(for: .milliseconds(700))
        expect(world.isBlankRoot, "and is reset when it ends, with nobody asking")

        // The advanced clock is a Mac that slept: no timer fired, yet the delay is over.
        let slept = World()
        slept.open(.fileSearch)
        slept.coordinator.togglePalette()
        slept.clock.advance(by: .seconds(8 * 3600))
        slept.coordinator.togglePalette()
        expect(slept.isBlankRoot, "a delay that passed in sleep has passed")
    }

    static func signIn() async {
        for timeout in PopToRootTimeout.allCases {
            for close in [PaletteDismissal.setAside, .finished] {
                let world = World(timeout: timeout)
                world.isSigningIn = true
                world.open(.extensionCommand)
                world.coordinator.hidePalette(close, restoreFocus: false)
                world.clock.advance(by: .seconds(240))
                world.coordinator.togglePalette()
                expect(
                    world.isAsLeft(.extensionCommand),
                    "a browser sign-in keeps its command through \(close), \(timeout)")
            }
        }
        let world = World(timeout: .afterFive, realTime: true)
        world.isSigningIn = true
        world.open(.extensionCommand)
        world.coordinator.hidePalette(.setAside)
        world.clock.advance(by: .seconds(600))
        try? await Task.sleep(for: .milliseconds(700))
        world.isSigningIn = false
        world.coordinator.togglePalette()
        expect(world.isBlankRoot, "a sign-in that ended without returning keeps nothing past the delay")

        let begun = World()
        begun.open(.extensionCommand)
        begun.coordinator.hidePalette(.setAside)
        begun.isSigningIn = true
        begun.clock.advance(by: .seconds(100))
        begun.isSigningIn = false
        begun.clock.advance(by: .seconds(100))
        begun.coordinator.togglePalette()
        expect(begun.isBlankRoot, "nor does one the delay ran out on")
    }

    // MARK: - closeMainWindow and showHUD

    static func closeOptions() {
        typealias Options = ExtensionCloseOptions
        expect(Options(nil) == Options(), "no options follow the setting")
        expect(Options(.object([:])) == Options(), "nor do empty ones")
        for (raw, type) in [
            ("default", Options.PopToRoot.default), ("immediate", .immediate), ("suspended", .suspended)
        ] {
            expect(
                Options(.object(["popToRootType": .string(raw), "clearRootSearch": .bool(true)]))
                    == Options(popToRoot: type, clearsRootSearch: true), "\(raw) is read as sent")
        }
        expect(
            Options(.object(["popToRootType": .string("later")])).popToRoot == .default,
            "an unknown type follows the setting")
        expect(Options.stated(in: .object([:])) == nil, "a plain showHUD leaves the window up")
        expect(
            Options.stated(in: .object(["popToRootType": .string("immediate")]))?.popToRoot == .immediate,
            "one that says how to close does close it")
    }
}

// MARK: - Fixture

/// The shipped coordinator, state and file-search session over a window that only counts.
@MainActor
final class World {
    static let query = "kept"
    let palette = PaletteState()
    let settings: AppSettings
    let window = PaletteWindowController()
    let clock = TestClock()
    let probe = SearchProbe()
    let fileSearch: FileSearchSession
    var isSigningIn = false
    private(set) lazy var coordinator = PaletteCoordinator(
        palette: palette, settings: settings, appIndex: AppIndex(), fileSearch: fileSearch,
        menuSearch: MenuSearchSession(), windowSwitch: WindowSwitchSession(), windowController: window,
        now: { [clock] in clock.now })

    init(timeout: PopToRootTimeout = .afterNinety, realTime: Bool = false) {
        settings = AppSettings(timeout: realTime ? .brief : timeout)
        let probe = probe
        fileSearch = FileSearchSession { await probe.search($0, $1) }
        coordinator.isAwaitingSignIn = { [unowned self] in isSigningIn }
    }

    func open(_ mode: PaletteMode) {
        coordinator.showPalette(mode: mode)
        leaveMarks()
    }

    func leaveMarks() {
        palette.query = Self.query
        palette.selection = 3
        palette.clipboardFilter = .image
        palette.fileSearchFilter = .folders
    }

    func isAsLeft(_ mode: PaletteMode) -> Bool {
        palette.mode == mode && palette.query == Self.query && palette.selection == 3
            && palette.clipboardFilter == .image && palette.fileSearchFilter == .folders
    }

    var isBlankRoot: Bool {
        palette.mode == .launcher && palette.query.isEmpty && palette.selection == 0
            && palette.clipboardFilter == .all && palette.fileSearchFilter == .all && !palette.canGoBack
    }

    func settleSearch() async {
        for _ in 0..<200 where fileSearch.state != .ready { try? await Task.sleep(for: .milliseconds(5)) }
        try? await Task.sleep(for: .milliseconds(20))
    }
}

@MainActor
final class TestClock {
    private(set) var now = ContinuousClock.now
    func advance(by duration: Duration) { now += duration }
}

actor SearchProbe {
    private(set) var calls: [String] = []
    func search(_ query: String, _ filter: FileSearchFilter) -> [FileSearchResult] {
        calls.append("\(query)/\(filter)")
        let home = URL(fileURLWithPath: "/Users/test")
        return (0..<20).map {
            FileSearchResult(url: home.appending(path: "\(query)-\($0)"), isDirectory: true, homeDirectory: home)
        }
    }
}

@MainActor
final class PaletteWindowController {
    var isVisible = false
    var hides = 0
    var selectedQuery = false
    var previousApp: NSRunningApplication? { nil }
    var previousTarget: InjectionTarget? { nil }
    var previousOwnWindow: NSWindow? { nil }
    var visibleFrame: CGRect? { nil }
    var anchorView: NSView? { nil }
    func show(selectingQuery: Bool = false) {
        isVisible = true
        selectedQuery = selectingQuery
    }
    func hide(restoreFocus: Bool) {
        isVisible = false
        hides += 1
    }
    func focus() {}
    func applyCollapsed(_ collapsed: Bool) {}
    func beginDrag() {}
    func endDrag() {}
}

enum PopToRootTimeout: Double, CaseIterable {
    case immediately = 0
    case afterFive = 5
    case afterNinety = 90
    /// Real time, for the two cases that wait on the timer itself; never part of the table.
    case brief = 0.4
    static let allCases: [Self] = [.immediately, .afterFive, .afterNinety]
    var interval: TimeInterval { rawValue }
}

@MainActor
final class AppSettings {
    let popToRootTimeout: PopToRootTimeout
    let compactMode = false
    init(timeout: PopToRootTimeout) { popToRootTimeout = timeout }
}

final class AppIndex: Sendable {
    func refresh() async {}
}

@MainActor
final class MenuSearchSession {
    func reset() {}
    func filter(_ query: String) {}
}

@MainActor
final class WindowSwitchSession {
    func reset() {}
    func filter(_ query: String) {}
}

enum InjectionTarget {
    case external(NSRunningApplication)
    var ownEditor: NSTextView? { nil }
    var externalApp: NSRunningApplication? { nil }
    static func current() -> Self? { nil }
}

enum ExtensionRuntime {
    static func jsonArray(from json: String) -> [Any] { [] }
}
struct AppEntry {
    let id: String
    let name: String
}
