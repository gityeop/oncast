import AppKit

/// Owns summoning the palette and what a dismissal leaves; where and how big is the controller's.
@MainActor
final class PaletteCoordinator {
    private let palette: PaletteState
    private let settings: AppSettings
    private let appIndex: AppIndex
    private let fileSearch: FileSearchSession
    private let menuSearch: MenuSearchSession
    private let windowSwitch: WindowSwitchSession
    private let windowController: PaletteWindowController
    /// Features whose launcher rows are read from outside Tinycast re-read them on each open.
    var onLauncherShown: (() -> Void)?
    /// Screens that snapshot other apps re-read them on every open, a restored one included.
    var onScreenOpening: ((PaletteMode) -> Void)?
    /// A browser sign-in outlives any dismissal: a reset would stop the command waiting for it.
    var isAwaitingSignIn: () -> Bool = { false }
    private let now: () -> ContinuousClock.Instant
    /// The screen a hidden palette still holds, or nil when the next open starts fresh.
    private var retention: PaletteRetention?
    private var expiry: Task<Void, Never>?
    /// Set by a pop to root while hidden and spent by the next show: that screen is already fresh.
    private var isPoppedToRoot = false

    init(
        palette: PaletteState,
        settings: AppSettings,
        appIndex: AppIndex,
        fileSearch: FileSearchSession,
        menuSearch: MenuSearchSession,
        windowSwitch: WindowSwitchSession,
        windowController: PaletteWindowController,
        now: @escaping () -> ContinuousClock.Instant = { ContinuousClock.now }
    ) {
        self.palette = palette
        self.settings = settings
        self.appIndex = appIndex
        self.fileSearch = fileSearch
        self.menuSearch = menuSearch
        self.windowSwitch = windowSwitch
        self.windowController = windowController
        self.now = now
    }

    // MARK: - Palette control

    var isVisible: Bool { windowController.isVisible }

    func focusPalette() {
        windowController.focus()
    }

    var panelFrame: CGRect? { windowController.visibleFrame }

    /// The palette's own view, for AppKit UI anchored to it — a sharing picker, say.
    var anchorView: NSView? { windowController.anchorView }

    /// The app an action acts on: the one displaced, else what a hotkey found frontmost.
    var targetApp: NSRunningApplication? {
        windowController.isVisible
            ? windowController.previousApp : NSWorkspace.shared.frontmostApplication
    }

    var pasteTarget: InjectionTarget? {
        if isVisible { return windowController.previousTarget }
        return InjectionTarget.current() ?? targetApp.map(InjectionTarget.external)
    }

    func dismissForPaste(_ dismissal: PaletteDismissal = .finished) -> InjectionTarget? {
        guard isVisible else { return pasteTarget }
        var target = windowController.previousTarget
        // A field in one of our own windows takes ⌘V through its responder chain, as when typed.
        if target == nil, previousOwnWindow?.isVisible == true { target = .external(.current) }
        let isOwn = target?.ownEditor != nil || target?.externalApp == .current
        hidePalette(dismissal, restoreFocus: isOwn)
        return target
    }

    /// The own window the palette covered, for anything acting on it after the palette hides.
    var previousOwnWindow: NSWindow? { windowController.previousOwnWindow }

    /// Up and pointed at `mode`, which is the state a mode command's second invocation closes.
    func isShowing(_ mode: PaletteMode) -> Bool {
        windowController.isVisible && palette.mode == mode
    }

    /// The shortcut closes whatever is up and brings it back; ⌘⎋ is the way to the root search.
    func togglePalette() {
        if isVisible {
            hidePalette(.setAside)
        } else {
            showPalette(mode: .launcher, restoreAnyMode: true)
        }
    }

    /// A carried query always opens: it is new input, not the second press that would close.
    func togglePalette(mode: PaletteMode, seeding query: String? = nil) {
        if isShowing(mode), query == nil {
            hidePalette(.setAside)
        } else {
            showPalette(mode: mode, seeding: query)
        }
    }

    /// Navigating keeps the screen under as the back step; the launcher is the root and never has one.
    func navigate(to mode: PaletteMode) {
        if windowController.isVisible, palette.mode != mode, mode != .launcher {
            palette.push(mode: mode)
        } else {
            palette.prepare(mode: mode)
        }
    }

    /// Honors Pop to Root Search. See docs/features/palette.md#closing-and-reopening.
    func showPalette(
        mode: PaletteMode, restoreAnyMode: Bool = false, seeding query: String? = nil
    ) {
        let preserved = consumeRetention()
        // Opening Oncast itself keeps whatever is up; opening a screen by name keeps only that one.
        let isUp = isVisible && restoreAnyMode && (mode == .launcher || palette.mode == mode)
        let restoring = isUp || preserved && (restoreAnyMode || palette.mode == mode)
        // Resetting a screen the pop to root already reset would only re-render the whole palette.
        let alreadyFresh = isPoppedToRoot && palette.mode == mode
        isPoppedToRoot = false
        // A carried query always opens the screen fresh: restoring the previous one would drop it.
        if query != nil || !(restoring || alreadyFresh) {
            navigate(to: mode)
        } else if preserved {
            palette.noteRestored()
        }
        if let query { palette.query = query }
        // Before the show: `targetApp` must still name the app in front, and no row may pop in.
        onScreenOpening?(palette.mode)
        windowController.show(selectingQuery: preserved)
        if palette.mode == .fileSearch {
            fileSearch.search(palette.query, filter: palette.fileSearchFilter)
        }
        if palette.mode == .menuSearch { menuSearch.filter(palette.query) }
        if palette.mode == .switchWindows { windowSwitch.filter(palette.query) }
        // Re-scan on open so an app uninstalled since the last scan drops out of the launcher.
        if palette.mode == .launcher {
            Task { await appIndex.refresh() }
            onLauncherShown?()
        }
    }

    /// Root search onto `entry` alone, as Raycast opens a command whose shortcut lacks values.
    func showArguments(of entry: AppEntry, values: [String: String]) {
        showPalette(mode: .launcher, seeding: entry.name)
        // After the show: `prepare` runs inside it and would clear everything set beforehand.
        palette.argumentEntryID = entry.id
        for (field, value) in values {
            palette.commandArguments[PaletteState.argumentKey(entry.id, field)] = value
        }
        palette.pendingArgumentEntryID = entry.id
    }

    /// Every close goes through here, and its reason is all that decides what the next open shows.
    func hidePalette(_ dismissal: PaletteDismissal = .finished, restoreFocus: Bool = true) {
        // An errand run by shortcut finds the palette hidden, and that screen is not its to reset.
        guard isVisible else { return }
        if dismissal != .finished { palette.noteSetAside() }
        menuSearch.reset()
        windowSwitch.reset()
        windowController.hide(restoreFocus: restoreFocus)
        settle(dismissal)
    }

    /// The current screen is over: back to the one under it, or out, even while already hidden.
    func leaveScreen(preservingSelection: Bool = false) {
        if palette.pop(preservingSelection: preservingSelection) { return }
        if isVisible { hidePalette() } else { popToRoot() }
    }

    /// A row dragged out and landed is a finished errand, so the palette leaves as after a paste.
    func dragLanded() {
        hidePalette(restoreFocus: false)
    }

    // MARK: - Pop to Root Search

    /// Applies a dismissal to a hidden palette. See docs/features/palette.md#closing-and-reopening.
    func settle(_ dismissal: PaletteDismissal) {
        guard !isVisible else { return }
        expiry?.cancel()
        retention = PaletteRetention.keeping(
            dismissal, delay: .seconds(settings.popToRootTimeout.interval),
            isAwaitingSignIn: isAwaitingSignIn(), now: now())
        switch retention {
        case nil: popToRoot()
        case .until(let deadline): expire(at: deadline)
        case .untilShown: break
        }
    }

    private func expire(at deadline: ContinuousClock.Instant) {
        expiry = Task { [weak self] in
            try? await Task.sleep(until: deadline, clock: .continuous)
            guard !Task.isCancelled, let self else { return }
            if isAwaitingSignIn() {
                expire(at: ContinuousClock.now + PaletteRetention.signInRecheck)
            } else {
                popToRoot()
            }
        }
    }

    /// The screen only: a conversation is not a typed query, and `Opens To` decides its lifetime.
    private func popToRoot() {
        expiry?.cancel()
        expiry = nil
        retention = nil
        fileSearch.cancel()
        palette.prepare(mode: .launcher)
        isPoppedToRoot = true
    }

    /// True when the hidden screen is still to be kept, which showing it spends.
    private func consumeRetention() -> Bool {
        guard let retention else { return false }
        guard retention.isLive(at: now()) || isAwaitingSignIn() else {
            popToRoot()
            return false
        }
        expiry?.cancel()
        expiry = nil
        self.retention = nil
        return true
    }

    /// True for the slim compact bar: compact on, launcher root, empty, not overflowed.
    var paletteIsCollapsed: Bool {
        settings.compactMode
            && !palette.forceExpanded
            && palette.mode == .launcher
            && palette.query.trimmingCharacters(in: .whitespaces).isEmpty
    }

    /// The compact bar's overflow: expand into the full launcher without typing.
    func expandFromCompact() {
        palette.forceExpanded = true
    }

    /// Resize the panel to the current collapsed state, when it flips while open.
    func syncPaletteSize() {
        windowController.applyCollapsed(paletteIsCollapsed)
    }

    // MARK: - Dragging

    /// Bracket one drag gesture; the handle tracks it from mouse-down to mouse-up itself.
    func beginPaletteDrag() {
        windowController.beginDrag()
    }

    func endPaletteDrag() {
        windowController.endDrag()
    }
}
