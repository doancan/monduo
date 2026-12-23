import Observation

/// What was asked for outside the app: a long press on its icon, Siri or Shortcuts. It waits here
/// until a household is on the screen, because the app may still be starting.
@MainActor
@Observable
public final class QuickActions {
    public static let shared = QuickActions()

    public var pending: QuickAddKind?

    public init() {}

    /// Hands the request over once.
    func take() -> QuickAddKind? {
        defer { pending = nil }
        return pending
    }
}
