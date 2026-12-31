import Foundation

extension ExtensionStore {
    func profileCopyList(source: String) -> ProfileExtensionList {
        let scopes = Self.loadProfiles()
        let candidates = entries(inProfile: source).compactMap { entry -> ProfileExtensionList.Item? in
            let global = !entry.managedByChrome && scopes.profiles(ofFolder: entry.id) == nil
            guard let kind = ProfileExtensionList.kind(id: entry.extensionID, source: source, shares: shares, global: global)
            else { return nil }
            return .init(id: entry.extensionID, name: entry.name, kind: kind)
        }
        return ProfileExtensionList(candidates: candidates, pinned: pinnedIDs(inProfile: source))
    }

    /// Recheck membership at confirmation. Only an explicit opt-in may link the new profile to a share.
    func prepareCopy(source: String, target: String, list: ProfileExtensionList, selection: Set<String>) -> ProfileCopyImport {
        let picked = list.confirmed(selection, current: profileCopyList(source: source))
        var plan = ProfileCopyImport(source: source, target: target)
        plan.incomplete = picked.count != selection.count
        let enabled = Dictionary(entries(inProfile: source).map { ($0.extensionID, $0) }, uniquingKeysWith: { first, _ in first })
        for item in picked {
            guard let entry = enabled[item.id] else {
                plan.incomplete = true
                continue
            }
            switch item.kind {
            case .shared:
                setShared(entry, profile: target, included: true)
            case .separate:
                if entry.managedByChrome { plan.installs.insert(item.id) }
                else { plan.folders[item.id] = entry.id }
            case .automatic: break
            }
        }
        let ids = Set(picked.map(\.id))
        seedPinned(list.pins.filter(ids.contains), inProfile: target)
        return plan
    }
}

/// One existing Chromium profile is the entire source. No sidebar, Space or tab import.
struct ProfileCopyImport: Sendable {
    let source: String
    let target: String
    var installs = Set<String>()
    var folders: [String: String] = [:]
    var incomplete = false

    func run(passwords: Bool, signIns: Bool) -> [String] {
        let root = AppPaths.chromiumCache
        let map = ImportProfileMap(folders: [source: target])
        let dir = root.appendingPathComponent(source, isDirectory: true)
        var failed = [String]()
        let profile = ChromiumProfile(id: source, name: source, dir: dir)
        // An unreadable database must not hide a failure or prevent copying the other category.
        if passwords {
            do { _ = try ChromiumImporter.stageProfileCopy(profile, into: map, passwords: true, signIns: false) }
            catch { failed.append(L10n.tr("Passwords")) }
        }
        if signIns {
            do { _ = try ChromiumImporter.stageProfileCopy(profile, into: map, passwords: false, signIns: true) }
            catch { failed.append(L10n.tr("Sign-ins")) }
        }
        var missed = incomplete
        if !installs.isEmpty || !folders.isEmpty {
            let available: [ImportableExtension] = installs.isEmpty ? [] : ExtensionImporter.extensions(
                settings: ExtensionImporter.settings(inProfile: dir), inProfile: dir, also: ExternalInstalls.locations)
            for id in installs.union(folders.keys) {
                do {
                    let outcome = try copyExtension(id, available: available, root: root, map: map)
                    if outcome == .failed { missed = true }
                } catch { missed = true }
            }
        }
        if missed { failed.append(L10n.tr("Extensions")) }
        return failed
    }

    private func copyExtension(_ id: String, available: [ImportableExtension], root: URL,
                               map: ImportProfileMap) throws -> ExtensionDataImport.Outcome {
        let folder = folders[id] ?? id
        if ExtensionStore.isInstalled(id: folder) {
            try ExtensionStore.addProfiles([target], to: folder, existed: true)
            return ExtensionDataImport.stage(sourceID: id, targetID: id, profiles: [source: true],
                                             userData: root, map: map, loadsIn: [target])
        }
        guard var ext = available.first(where: { $0.id == id && $0.isEnabled }) else {
            throw CocoaError(.fileReadNoSuchFile)
        }
        ext.profiles = [source: true]
        return try ExtensionStore.importExtension(ext, profiles: [target], from: root, map: map)
    }
}
