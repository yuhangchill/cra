import Foundation
import Testing
@testable import CraCore

struct ProfileExtensionListTests {
    @Test func onlyUniqueStoreIDsAndTheirPins() throws {
        let a = ProfileExtensionList.Item(id: String(repeating: "a", count: 32), name: "First")
        let b = ProfileExtensionList.Item(id: String(repeating: "p", count: 32), name: "Second")
        let invalid = ProfileExtensionList.Item(id: String(repeating: "q", count: 32), name: "Unknown")
        let list = ProfileExtensionList(candidates: [a, invalid, a, b, .init(id: "../", name: "Path")],
                                        pinned: [invalid.id, b.id, a.id, b.id])
        #expect(list.items == [a, b])
        #expect(list.pins == [b.id, a.id])
        #expect(b.storeURL == "https://chromewebstore.google.com/detail/" + b.id)
        let saved = try JSONEncoder().encode(list)
        let read = try JSONDecoder().decode(ProfileExtensionList.self, from: saved)
        #expect(read.remaining(installed: [a.id]) == [b])
        #expect(read.remaining(installed: [a.id, b.id]).isEmpty)
        #expect(ProfileExtensionList.key(UUID()) != ProfileExtensionList.key(UUID()))
    }
}
