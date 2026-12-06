import Foundation
import Testing

@testable import SaharaCore

@Suite("Instance lock")
struct InstanceLockTests {
    @Test func onlyOneHolderAtATime() {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("sahara-lock-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: url) }
        var first = InstanceLock.acquire(at: url)
        #expect(first != nil)
        #expect(InstanceLock.acquire(at: url) == nil)
        first = nil
        #expect(InstanceLock.acquire(at: url) != nil)
        withExtendedLifetime(first) {}
    }
}
