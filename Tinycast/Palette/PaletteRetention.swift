import Foundation

/// Why the palette leaves the screen, which alone decides what the next open shows.
enum PaletteDismissal: Equatable, CaseIterable {
    /// The errand is done, so the next open is an empty root search.
    case finished
    /// Put down for a moment, so the screen waits out the Pop to Root Search delay.
    case setAside
    /// An extension asked to keep its screen, however short the delay is.
    case held
}

/// How long a hidden palette keeps the screen it was closed on.
enum PaletteRetention: Equatable {
    case until(ContinuousClock.Instant)
    case untilShown

    /// A sign-in that outlasts the delay is looked at again this often.
    static let signInRecheck = Duration.seconds(5)

    /// Nil resets the screen at once.
    static func keeping(
        _ dismissal: PaletteDismissal, delay: Duration, isAwaitingSignIn: Bool,
        now: ContinuousClock.Instant
    ) -> Self? {
        if dismissal == .held { return .untilShown }
        if isAwaitingSignIn { return .until(now + max(delay, signInRecheck)) }
        guard dismissal == .setAside, delay > .zero else { return nil }
        return .until(now + delay)
    }

    /// Asked on the next open too: a timer is late when the Mac slept through the delay.
    func isLive(at now: ContinuousClock.Instant) -> Bool {
        switch self {
        case .until(let deadline): now < deadline
        case .untilShown: true
        }
    }
}
