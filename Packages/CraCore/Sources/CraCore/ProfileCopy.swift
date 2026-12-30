import Foundation

/// A one-time copy of the choices in Settings. The source's storage and Space assignments stay put.
public struct ProfileCopy {
    public let profile: BrowserProfile
    public let containers: [TabContainer]
    private let archive: AutoArchiveChoice
    private let ask: CleanUpTabsAsk
    private let documents: NewDocumentApp?
    private let downloads: DownloadLocation

    public static func suggestedName(_ name: String, taken: [String]) -> String {
        var n = 2
        while taken.contains(where: { $0.caseInsensitiveCompare("\(name) \(n)") == .orderedSame }) { n += 1 }
        return "\(name) \(n)"
    }

    public init?(source: UUID?, name: String, profiles: [BrowserProfile], defaultName: String,
                 settings: AppSettings, containers: [TabContainer]) {
        guard source == nil || profiles.contains(where: { $0.id == source }),
              let name = ProfileNames.cleaned(name),
              defaultName.caseInsensitiveCompare(name) != .orderedSame,
              !profiles.contains(where: { $0.name.caseInsensitiveCompare(name) == .orderedSame }) else { return nil }
        let target = UUID()
        profile = BrowserProfile(id: target, name: name)
        archive = settings.autoArchive(profileID: source)
        ask = settings.askToCleanUpTabs(profileID: source)
        documents = settings.newDocumentApp(profileID: source)
        let location = settings.downloadLocation(profileID: source)
        // The last Save As folder is recent activity, even when it differs from the chosen folder.
        downloads = DownloadLocation(folder: location.folder, askWhereToSave: location.askWhereToSave)
        self.containers = SpaceContainerRule.containers(forProfile: source, in: containers).map {
            TabContainer(name: $0.name, color: $0.color, profileID: target)
        }
    }

    public func apply(to settings: inout AppSettings) {
        settings.setAutoArchive(archive, profileID: profile.id, otherProfiles: [])
        settings.setAskToCleanUpTabs(ask, profileID: profile.id)
        settings.setNewDocumentApp(documents, profileID: profile.id)
        settings.setDownloadLocation(downloads, profileID: profile.id)
    }
}

/// Chromium can accept these choices only once a page has loaded the new profile.
public struct InitialProfileChoices: Codable, Equatable {
    public let languages: [String]
    public let spelling: Bool
    public let search: SearchEngine?

    public init(languages: [String], spelling: Bool, search: SearchEngine?) {
        self.languages = BrowserLanguages.codes(languages.joined(separator: ","))
        self.spelling = spelling
        self.search = search
    }

    public static func key(_ id: UUID) -> String { "profile-initial-choices." + id.uuidString }

    public var selectedLanguages: String? {
        let codes = BrowserLanguages.codes(languages.joined(separator: ","))
        guard !codes.isEmpty, let json = try? JSONEncoder().encode(codes.joined(separator: ",")) else { return nil }
        return String(decoding: json, as: UTF8.self)
    }
}

public struct ProfileCopyOptions: Equatable {
    public var settings = true
    public var containers = true
    public var extensions = false
    public var extensionIDs: Set<String> = []
    public var history = false
    public var passwords = false
    public var signIns = false

    public func allSelected(hasContainers: Bool, hasExtensions: Bool) -> Bool {
        settings && (!hasContainers || containers) && (!hasExtensions || extensions) && history && passwords && signIns
    }

    public mutating func select(_ on: Bool, hasContainers: Bool, list: ProfileExtensionList) {
        settings = on
        containers = on && hasContainers
        history = on
        passwords = on
        signIns = on
        if !on || extensionIDs.isEmpty { extensionIDs = list.defaults }
        extensions = on && !extensionIDs.isEmpty
    }

    public init() {}

    public static func validName(_ typed: String, taken: [String]) -> String? {
        guard let name = ProfileNames.cleaned(typed),
              !taken.contains(where: { $0.caseInsensitiveCompare(name) == .orderedSame }) else { return nil }
        return name
    }
}
