import Foundation

/// A store install, an opt-in share and an extension already in new profiles have different defaults.
public struct ProfileExtensionList: Equatable {
    public enum Kind: CaseIterable, Sendable {
        case separate, shared, automatic
    }

    public struct Item: Identifiable, Equatable {
        public let id: String
        public let name: String
        public let kind: Kind

        public init(id: String, name: String, kind: Kind) {
            self.id = id
            self.name = name
            self.kind = kind
        }
    }

    public static func kind(id: String, source: String, shares: SharedExtensions, global: Bool) -> Kind? {
        guard let share = shares.shared[id] else { return global ? .automatic : .separate }
        guard let members = share.included else { return .automatic }
        return members.contains(source) ? .shared : nil
    }

    public let items: [Item]
    public let pins: [String]

    public init(candidates: [Item], pinned: [String]) {
        var seen = Set<String>()
        items = candidates.filter { !$0.id.isEmpty && seen.insert($0.id).inserted }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        pins = pinned.filter { seen.remove($0) != nil }
    }

    public var offersChoice: Bool { items.contains { $0.kind != .automatic } }
    public var defaults: Set<String> { Set(items.lazy.filter { $0.kind == .separate }.map(\.id)) }
    public var searchable: Bool { items.count >= 10 }

    public func matches(_ query: String) -> [Kind: [Item]] {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return Dictionary(grouping: items.filter { text.isEmpty || $0.name.localizedStandardContains(text) }, by: \.kind)
    }

    /// Filtering or toggling a group must leave every other checkmark alone.
    public static func toggle(_ rows: [Item], in selection: inout Set<String>) {
        let ids = Set(rows.filter { $0.kind != .automatic }.map(\.id))
        if ids.isSubset(of: selection) { selection.subtract(ids) } else { selection.formUnion(ids) }
    }

    /// A share can change while the dialog is open. Never turn a separate copy into a shared login.
    public func confirmed(_ selection: Set<String>, current: Self) -> [Item] {
        let live = Dictionary(uniqueKeysWithValues: current.items.map { ($0.id, $0.kind) })
        return items.filter { selection.contains($0.id) && $0.kind != .automatic && live[$0.id] == $0.kind }
    }

    public func listHeight(available: CGFloat) -> CGFloat {
        let groups = Set(items.map(\.kind)).count
        let content = CGFloat((items.count + groups) * 28 + max(0, groups - 1) * 8)
        return max(0, min(available, 292, content))
    }
}
