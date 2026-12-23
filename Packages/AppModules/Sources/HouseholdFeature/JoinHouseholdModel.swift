import Core
import Observation

/// State and actions of joining a household with an invite code.
@Observable
public final class JoinHouseholdModel {
    public enum Failure: Equatable {
        case codeNotAccepted
        case repository(RepositoryError)
    }

    public var code = "" {
        didSet { if code != oldValue { error = nil } }
    }
    public var memberName = ""
    public private(set) var isSubmitting = false
    public private(set) var error: Failure?

    private let repository: any HouseholdRepository
    private let onJoined: () async -> Void

    init(repository: any HouseholdRepository, onJoined: @escaping () async -> Void) {
        self.repository = repository
        self.onJoined = onJoined
    }

    /// Eight letters and digits, however they are grouped.
    public var canSubmit: Bool {
        code.filter { $0.isLetter || $0.isNumber }.count == 8 && !isSubmitting
    }

    public func join() async {
        guard canSubmit else { return }
        isSubmitting = true
        defer { isSubmitting = false }
        let name = try? MemberName(memberName)
        do {
            if try await repository.join(code: code, memberName: name) {
                await onJoined()
            } else {
                error = .codeNotAccepted
            }
        } catch .alreadyInHousehold {
            // Joined by an earlier attempt whose answer got lost.
            await onJoined()
        } catch {
            self.error = .repository(error)
        }
    }
}
