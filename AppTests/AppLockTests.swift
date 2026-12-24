import Foundation
import Testing

@testable import DashboardFeature

@MainActor
@Suite("App lock")
struct AppLockTests {
    final class Clock { var now = Date(timeIntervalSince1970: 0) }

    let clock = Clock()

    func makeLock(isOn: Bool, accepts: Bool = true) throws -> AppLock {
        let defaults = try #require(UserDefaults(suiteName: UUID().uuidString))
        defaults.set(isOn, forKey: AppLock.settingKey)
        return AppLock(defaults: defaults, now: { [clock] in clock.now }) { accepts }
    }

    @Test func theAppOpensLockedOnlyWhenWanted() throws {
        #expect(try makeLock(isOn: true).isLocked)
        #expect(try !makeLock(isOn: false).isLocked)
    }

    @Test func aRefusedFaceKeepsItLocked() async throws {
        let refused = try makeLock(isOn: true, accepts: false)
        await refused.unlock()
        #expect(refused.isLocked)
        let accepted = try makeLock(isOn: true)
        await accepted.unlock()
        #expect(!accepted.isLocked)
    }

    @Test func aShortAbsenceDoesNotLockButALongOneDoes() async throws {
        let lock = try makeLock(isOn: true)
        await lock.unlock()
        lock.phaseChanged(to: .background)
        #expect(lock.isCovered)
        clock.now += 30
        lock.phaseChanged(to: .active)
        #expect(!lock.isLocked)
        #expect(!lock.isCovered)
        lock.phaseChanged(to: .background)
        clock.now += AppLock.grace
        // iOS passes through inactive on the way back.
        lock.phaseChanged(to: .inactive)
        lock.phaseChanged(to: .active)
        #expect(lock.isLocked)
    }

    /// Closing the prompt makes the app active again; asking then would never end.
    @Test func aCancelledPromptDoesNotComeBackByItself() async throws {
        let defaults = try #require(UserDefaults(suiteName: UUID().uuidString))
        defaults.set(true, forKey: AppLock.settingKey)
        var prompts = 0
        let lock = AppLock(defaults: defaults, now: { [clock] in clock.now }) {
            prompts += 1
            return false
        }
        await lock.unlockOnOpening()
        lock.phaseChanged(to: .inactive)
        lock.phaseChanged(to: .active)
        await lock.unlockOnOpening()
        #expect(prompts == 1)
        await lock.unlock()
        #expect(prompts == 2, "the button still asks")
        lock.phaseChanged(to: .background)
        lock.phaseChanged(to: .active)
        await lock.unlockOnOpening()
        #expect(prompts == 3, "coming back asks again")
    }
}
