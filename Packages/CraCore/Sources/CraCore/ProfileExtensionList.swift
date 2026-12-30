import Foundation

/// Local checklist only. It conveys no permission to install an extension.
public struct ProfileExtensionList: Codable, Equatable {
    public struct Item: Codable, Equatable, Identifiable {
        public let id: String
        public let name: String

        public init(id: String, name: String) {
            self.id = id
            self.name = name
        }

        public var storeURL: String? {
            guard id.utf8.count == 32, id.utf8.allSatisfy({ (97...112).contains($0) }) else { return nil }
            return "https://chromewebstore.google.com/detail/\(id)"
        }
    }

    public let items: [Item]
    public let pins: [String]

    public init(candidates: [Item], pinned: [String]) {
        var seen = Set<String>()
        items = candidates.filter { $0.storeURL != nil && seen.insert($0.id).inserted }
        pins = pinned.filter { seen.remove($0) != nil }
    }

    public func remaining(installed: Set<String>) -> [Item] {
        items.filter { $0.storeURL != nil && !installed.contains($0.id) }
    }

    public static func key(_ id: UUID) -> String { "profile-extension-review." + id.uuidString }
}
