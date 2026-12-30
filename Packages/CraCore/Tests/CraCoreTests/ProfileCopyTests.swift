import Foundation
import Testing
@testable import CraCore

struct ProfileCopyTests {
    private let work = BrowserProfile(id: UUID(), name: "Work")

    @Test func defaultWithCustomNameAndContainers() throws {
        var settings = AppSettings()
        settings.setAutoArchive(.never, profileID: nil, otherProfiles: [])
        settings.setAskToCleanUpTabs(.onceAWeek, profileID: nil)
        settings.setNewDocumentApp(.notionPage, profileID: nil)
        var location = DownloadLocation(folder: "/Project", askWhereToSave: true)
        location.lastSaveFolder = "/Recent"
        settings.setDownloadLocation(location, profileID: nil)
        let originals = TabContainer.starters()
        let copy = try #require(ProfileCopy(source: nil, name: "  Study  ", profiles: [work], defaultName: "Home",
                                            settings: settings, containers: originals))
        let id = copy.profile.id
        copy.apply(to: &settings)
        #expect(copy.profile.name == "Study")
        #expect(copy.containers.map(\.name) == originals.map(\.name))
        #expect(copy.containers.map(\.color) == originals.map(\.color))
        #expect(copy.containers.allSatisfy { $0.profileID == id })
        #expect(Set(copy.containers.map(\.id)).isDisjoint(with: originals.map(\.id)))
        #expect(settings.autoArchive(profileID: id) == .never)
        #expect(settings.askToCleanUpTabs(profileID: id) == .onceAWeek)
        #expect(settings.newDocumentApp(profileID: id) == .notionPage)
        #expect(settings.downloadLocation(profileID: id) == DownloadLocation(folder: "/Project", askWhereToSave: true))
        #expect(settings.downloadLocation(profileID: nil) == location)
        settings.setNewDocumentApp(.wordDoc, profileID: id)
        #expect(settings.newDocumentApp(profileID: nil) == .notionPage)
    }

    @Test func namedProfileIsAnIndependentSnapshot() throws {
        var settings = AppSettings()
        let own = TabContainer(name: "Studio", color: .blue, profileID: work.id)
        let copy = try #require(ProfileCopy(source: work.id, name: "Other", profiles: [work], defaultName: "Home",
                                            settings: settings, containers: TabContainer.starters() + [own]))
        #expect(copy.profile.directoryName != work.directoryName)
        #expect(copy.containers.map(\.name) == ["Studio"])
        #expect(copy.containers.first?.directoryName != own.directoryName)
        let before = settings.autoArchive(profileID: work.id)
        settings.setAutoArchive(.never, profileID: work.id, otherProfiles: [])
        settings.setNewDocumentApp(.googleDoc, profileID: work.id)
        copy.apply(to: &settings)
        #expect(settings.autoArchive(profileID: copy.profile.id) == before)
        #expect(settings.autoArchive(profileID: work.id) == .never)
        #expect(settings.newDocumentApp(profileID: copy.profile.id) == nil)
    }

    @Test func guardsAgainstStaleSourceAndNameCollisions() {
        func attempt(_ source: UUID?, _ name: String) -> ProfileCopy? {
            ProfileCopy(source: source, name: name, profiles: [work], defaultName: "Home",
                        settings: AppSettings(), containers: [])
        }
        #expect(attempt(UUID(), "Study") == nil)
        #expect(attempt(nil, "  ") == nil)
        #expect(attempt(nil, "work") == nil)
        #expect(attempt(work.id, " HOME ") == nil)
        #expect(ProfileCopy.suggestedName("Work", taken: ["work 2", "Work 3"]) == "Work 4")
        #expect(attempt(nil, "Study")?.containers.isEmpty == true)
    }
}

extension ProfileCopyTests {
    @Test func startupChoicesOnlyUseLanguageCodesAndKnownProviders() throws {
        let choices = InitialProfileChoices(languages: ["en-US", "en-us", "zh-CN", "https://example.org"],
                                            spelling: false, search: .duckduckgo)
        #expect(choices.selectedLanguages == "\"en-US,zh-CN\"")
        let data = try JSONEncoder().encode(choices)
        let restored = try JSONDecoder().decode(InitialProfileChoices.self, from: data)
        #expect(restored == choices)
        #expect(InitialProfileChoices(languages: [], spelling: true, search: nil).selectedLanguages == nil)
        #expect(InitialProfileChoices.key(UUID()) != InitialProfileChoices.key(UUID()))
    }
}

extension ProfileCopyTests {
    @Test func sensitiveExtrasStartOffAndNamesMatchTheStore() {
        let defaults = ProfileCopyOptions()
        #expect(defaults.containers)
        #expect(!defaults.extensions)
        #expect(!defaults.history)
        #expect(ProfileCopyOptions.validName("  ", taken: []) == nil)
        #expect(ProfileCopyOptions.validName(" personal ", taken: ["Personal"]) == nil)
        #expect(ProfileCopyOptions.validName(" Studio ", taken: ["Personal"]) == "Studio")
    }

    @Test func historyHasANewDestinationAndNeverFallsBackToDefault() throws {
        let copy = try #require(ProfileCopy(source: work.id, name: "Lab", profiles: [work], defaultName: "Home",
                                            settings: AppSettings(), containers: []))
        let job = WholeHistoryImport.Job(profile: copy.profile.id)
        let live = WholeHistoryImport.jobs(fileNames: [job.fileName], knownProfiles: [work.id, copy.profile.id])
        #expect(live.run == [job])
        #expect(live.run.first?.profile == copy.profile.id)
        let deleted = WholeHistoryImport.jobs(fileNames: [job.fileName], knownProfiles: [work.id])
        #expect(deleted.run.isEmpty)
        #expect(deleted.drop == [job.fileName])
    }
}
