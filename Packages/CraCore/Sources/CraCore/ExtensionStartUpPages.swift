import Foundation

/// The pages extensions open as Cra starts, and which of them Cra drops.
///
/// Chromium counts an extension Cra loads with --load-extension (as an import leaves Dark Reader or Browsec) as
/// installed again each time a profile loads it, so one that opens a welcome page on install opens it every launch.
/// Cra drops a page an extension opens in a profile's first 10 s unless an extension is new since the last launch
/// (then each page opens once). Default loads as Cra starts; another profile loads when its space is first opened,
/// which can be minutes in, and its 10 s start then (GitHub #1558): they started at launch, and every welcome page
/// came back in those profiles after each update. A page is the person's own doing, kept, once they have used one of
/// the profile's extensions (its toolbar button, popup or shortcut) since those 10 s began, and when a page or popup
/// opened it: a toolbar click in a space just opened opens what it opens.
public struct ExtensionStartUpPages: Sendable {
    /// How long after a profile loads its extensions' pages count as start-up pages.
    public static let window: TimeInterval = 10

    public let launchedAt: Date
    /// An extension is installed that wasn't at the last launch.
    public let hasNewExtension: Bool
    /// When each profile folder ("Profile <id>") loaded after launch.
    public private(set) var profileLoads: [String: Date] = [:]
    /// When the person last used an extension in each profile folder.
    public private(set) var extensionUses: [String: Date] = [:]

    /// What the extensions asked to open when they started, before a redirect or a closed tab (#3172).
    private var seenAtStart: Set<String> = []

    public init(launchedAt: Date, hasNewExtension: Bool) {
        self.launchedAt = launchedAt
        self.hasNewExtension = hasNewExtension
    }

    public mutating func profileLoaded(_ folder: String, at date: Date) {
        profileLoads[folder] = date
    }

    /// The extension can open the tab from the space's profile or the selected tab's own container (#3175).
    public mutating func extensionUsed(profile: String, container: TabContainer? = nil, at date: Date) {
        extensionUses[profile] = date
        if let container { extensionUses[container.directoryName] = date }
    }

    private func starting(profile: String?, at now: Date) -> Bool {
        let since = profile.flatMap { profileLoads[$0] } ?? launchedAt
        guard now.timeIntervalSince(since) < Self.window else { return false }
        if let profile, let used = extensionUses[profile], used.isAtOrAfter(since) { return false }
        return true
    }

    /// Whether to drop a page an extension in `profile` (its folder, nil off the record) opens at `now`.
    public func drops(profile: String?, at now: Date, alreadyOpen: Bool) -> Bool {
        starting(profile: profile, at: now) && (!hasNewExtension || alreadyOpen)
    }

    /// A shared extension starts again in each container. Its welcome page may have moved on or closed
    /// by then. Only a container checks earlier requests, and off-the-record pages stay out of them.
    public mutating func drops(_ url: String, profile: String?, at now: Date, alreadyOpen: Bool) -> Bool {
        guard hasNewExtension, let profile else { return drops(profile: profile, at: now, alreadyOpen: alreadyOpen) }
        guard starting(profile: profile, at: now) else { return false }
        let first = seenAtStart.insert(url).inserted
        return alreadyOpen || (!first && ChromiumProfileFolder.isContainer(profile))
    }
}
