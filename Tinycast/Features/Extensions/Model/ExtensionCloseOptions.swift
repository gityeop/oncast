import Foundation

/// What an extension says about the screen it leaves when it closes the window itself.
struct ExtensionCloseOptions: Equatable, Sendable {
    /// `PopToRootType`'s wire values; `default` follows the Pop to Root Search setting.
    enum PopToRoot: String, Sendable {
        case `default`
        case immediate
        case suspended
    }

    var popToRoot = PopToRoot.default
    var clearsRootSearch = false

    init(popToRoot: PopToRoot = .default, clearsRootSearch: Bool = false) {
        self.popToRoot = popToRoot
        self.clearsRootSearch = clearsRootSearch
    }

    init(_ value: RenderValue?) {
        let options = value?.objectValue ?? [:]
        popToRoot = options["popToRootType"]?.stringValue.flatMap(PopToRoot.init) ?? .default
        clearsRootSearch = options["clearRootSearch"]?.boolValue ?? false
    }

    /// `showHUD` leaves the window up unless the call says what closing it should do.
    static func stated(in value: RenderValue?) -> Self? {
        let options = value?.objectValue ?? [:]
        guard options["popToRootType"] != nil || options["clearRootSearch"] != nil else { return nil }
        return Self(value)
    }
}
