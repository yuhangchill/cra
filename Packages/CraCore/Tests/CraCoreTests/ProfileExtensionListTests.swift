import Foundation
import Testing
@testable import CraCore

struct ProfileExtensionListTests {
    typealias List = ProfileExtensionList

    @Test func aNewProfileJoinsOnlyByChoice() {
        var shares = SharedExtensions()
        shares.share("shared", from: "Home", with: ["Home", "Work"])
        shares.share("legacy")
        #expect(List.kind(id: "shared", source: "Work", shares: shares, global: false) == .shared)
        #expect(List.kind(id: "shared", source: "Other", shares: shares, global: false) == nil)
        #expect(List.kind(id: "legacy", source: "Home", shares: shares, global: false) == .automatic)
        #expect(List.kind(id: "folder", source: "Home", shares: shares, global: true) == .automatic)
        #expect(List.kind(id: "local", source: "Home", shares: shares, global: false) == .separate)
    }

    @Test func optionsAndChangedShares() {
        let a = List.Item(id: "a", name: "Reader", kind: .separate)
        let b = List.Item(id: "b", name: "Color", kind: .shared)
        let c = List.Item(id: "c", name: "Ruler", kind: .automatic)
        let list = List(candidates: [b, c, a, b], pinned: ["d", "b", "b", "a"])
        #expect(list.offersChoice)
        #expect(list.pins == ["b", "a"])
        #expect(list.items == [b, a, c])
        #expect(list.listHeight(available: 500) == 184)
        #expect(!list.searchable)
        var choices = ProfileCopyOptions()
        #expect(choices.settings && !choices.passwords && !choices.signIns)
        choices.select(true, hasContainers: false, list: list)
        #expect(choices.allSelected(hasContainers: false, hasExtensions: true))
        #expect(choices.extensionIDs == ["a"] && !choices.containers)
        choices.select(false, hasContainers: true, list: list)
        #expect(!choices.allSelected(hasContainers: true, hasExtensions: true))
        #expect(!choices.settings && !choices.passwords && !choices.signIns && !choices.extensions)
        let changed = List(candidates: [b, c, .init(id: "a", name: "Reader", kind: .shared)], pinned: [])
        #expect(list.confirmed(["a", "b", "c"], current: changed) == [b])
        #expect(!List(candidates: [c], pinned: []).offersChoice)
    }

    @Test func searchAndBulkSelectionNeverChangeHiddenItemsOrHeight() {
        let rows = (0..<300).map { List.Item(id: "\($0)", name: "Reader \($0)", kind: .separate) }
        let list = List(candidates: rows, pinned: [])
        #expect(list.searchable)
        #expect(list.listHeight(available: 500) == 292)
        #expect(list.listHeight(available: 93) == 93)
        var ids = list.defaults
        let results = list.matches("  reader 29 ")[.separate] ?? []
        #expect(results.count == 11)
        List.toggle(results, in: &ids)
        #expect(ids.count == 289 && ids.contains("30") && !ids.contains("299"))
        #expect(list.matches("nothing here").isEmpty)
        List.toggle(results, in: &ids)
        #expect(ids == list.defaults)
        #expect(list.matches("")[.separate]?.count == 300)
    }
}
