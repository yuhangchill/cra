import CraCore
import Foundation
import Testing

/// Extensions' start-up pages: dropped in a profile's first 10 s, from its own load (#1558).
struct ExtensionStartUpPagesTests {
    let launch = Date(timeIntervalSinceReferenceDate: 800_000_000)

    @Test func aWelcomePageAtLaunchIsDropped() {
        let pages = ExtensionStartUpPages(launchedAt: launch, hasNewExtension: false)
        #expect(pages.drops(profile: "Default", at: launch + 3, alreadyOpen: false))
        #expect(!pages.drops(profile: "Default", at: launch + 10, alreadyOpen: false), "a page opened later is the extension's own doing")
    }

    @Test(.bug("https://github.com/crabrowser/cra/issues/1558"))
    func aProfileThatLoadsLaterHasItsOwnTenSeconds() {
        var pages = ExtensionStartUpPages(launchedAt: launch, hasNewExtension: false)
        pages.profileLoaded("Profile B1", at: launch + 60)
        #expect(pages.drops(profile: "Profile B1", at: launch + 62, alreadyOpen: false))
        #expect(!pages.drops(profile: "Profile B1", at: launch + 71, alreadyOpen: false))
        #expect(!pages.drops(profile: "Default", at: launch + 62, alreadyOpen: false), "Default's ten seconds are the launch's")
        #expect(!pages.drops(profile: "Profile C2", at: launch + 62, alreadyOpen: false), "a profile not heard loading has the launch's")
    }

    @Test(.bug("https://github.com/crabrowser/cra/issues/1558"))
    func aNewExtensionsPageOpensOncePerAddress() {
        var pages = ExtensionStartUpPages(launchedAt: launch, hasNewExtension: true)
        pages.profileLoaded("Profile B1", at: launch + 60)
        #expect(!pages.drops(profile: "Default", at: launch + 2, alreadyOpen: false))
        #expect(pages.drops(profile: "Profile B1", at: launch + 61, alreadyOpen: true))
        #expect(!pages.drops(profile: "Profile B1", at: launch + 61, alreadyOpen: false))
    }

    @Test func offTheRecordCountsFromLaunch() {
        let pages = ExtensionStartUpPages(launchedAt: launch, hasNewExtension: false)
        #expect(pages.drops(profile: nil, at: launch + 1, alreadyOpen: false))
        #expect(!pages.drops(profile: nil, at: launch + 11, alreadyOpen: false))
    }

    @Test(.bug("https://github.com/crabrowser/cra/issues/1558"))
    func whatThePersonAsksAnExtensionForIsKept() {
        var pages = ExtensionStartUpPages(launchedAt: launch, hasNewExtension: false)
        pages.profileLoaded("Profile B1", at: launch + 60)
        pages.extensionUsed(profile: "Profile B1", at: launch + 63)
        #expect(!pages.drops(profile: "Profile B1", at: launch + 64, alreadyOpen: false), "a toolbar click right after the space opened")
        #expect(pages.drops(profile: "Default", at: launch + 2, alreadyOpen: false), "another profile's use counts for that one only")
        pages.extensionUsed(profile: "Default", at: launch + 1)
        #expect(!pages.drops(profile: "Default", at: launch + 2, alreadyOpen: false), "at launch too")
    }

    @Test(.bug("https://github.com/crabrowser/cra/issues/3175"))
    func anActionInWorkKeepsTabsFromWorkAndItsProfileOnly() {
        var pages = ExtensionStartUpPages(launchedAt: launch, hasNewExtension: false)
        let work = TabContainer.starters()[1]
        let shopping = TabContainer.starters()[3]
        pages.profileLoaded(work.directoryName, at: launch + 20)
        pages.profileLoaded(shopping.directoryName, at: launch + 20)
        pages.profileLoaded("Profile B1", at: launch + 20)
        #expect(pages.drops(profile: work.directoryName, at: launch + 21, alreadyOpen: false))
        pages.extensionUsed(profile: "Profile B1", container: work, at: launch + 22)
        #expect(!pages.drops(profile: work.directoryName, at: launch + 23, alreadyOpen: false))
        #expect(!pages.drops(profile: "Profile B1", at: launch + 23, alreadyOpen: false))
        #expect(pages.drops(profile: shopping.directoryName, at: launch + 23, alreadyOpen: false))
        pages.profileLoaded(work.directoryName, at: launch + 60)
        #expect(pages.drops(profile: work.directoryName, at: launch + 61, alreadyOpen: false))
    }

    @Test func aUseBeforeTheProfileLoadedDoesntCount() {
        var pages = ExtensionStartUpPages(launchedAt: launch, hasNewExtension: false)
        pages.extensionUsed(profile: "Profile B1", at: launch + 5)
        pages.profileLoaded("Profile B1", at: launch + 60)
        #expect(pages.drops(profile: "Profile B1", at: launch + 61, alreadyOpen: false))
    }

    @Test(.bug("https://github.com/crabrowser/cra/issues/3172"))
    func aWelcomePageThatMovedOnOrClosedDoesNotReturnInAnotherContainer() {
        var pages = ExtensionStartUpPages(launchedAt: launch, hasNewExtension: true)
        func drops(_ url: String, in folder: String?, at second: TimeInterval, open: Bool = false) -> Bool {
            pages.drops(url, profile: folder, at: launch + second, alreadyOpen: open)
        }
        let work = TabContainer.starters()[1].directoryName
        let shopping = TabContainer.starters()[3].directoryName
        let welcome = "https://example.org/welcome"
        pages.profileLoaded(work, at: launch + 20)
        #expect(!drops(welcome, in: work, at: 21))
        pages.profileLoaded(shopping, at: launch + 60)
        #expect(drops(welcome, in: shopping, at: 61))
        #expect(!drops(welcome + "/two", in: shopping, at: 61))
        pages.extensionUsed(profile: shopping, at: launch + 62)
        #expect(!drops(welcome, in: shopping, at: 63))
    }

    @Test(.bug("https://github.com/crabrowser/cra/issues/3172"))
    func aContainerOnlyRemembersAddressesAskedForAtStartupInRegularProfiles() {
        var pages = ExtensionStartUpPages(launchedAt: launch, hasNewExtension: true)
        func drops(_ url: String, in folder: String?, at second: TimeInterval, open: Bool = false) -> Bool {
            pages.drops(url, profile: folder, at: launch + second, alreadyOpen: open)
        }
        let work = TabContainer.starters()[1].directoryName
        #expect(drops("shown", in: "Default", at: 1, open: true))
        #expect(!drops("private", in: nil, at: 2))
        pages.extensionUsed(profile: "Default", at: launch + 3)
        #expect(!drops("clicked", in: "Default", at: 4))
        pages.profileLoaded(work, at: launch + 30)
        #expect(drops("shown", in: work, at: 31))
        #expect(!drops("private", in: work, at: 31))
        #expect(!drops("clicked", in: work, at: 31))
        #expect(!drops("shown", in: work, at: 40))
        pages.profileLoaded("Profile B1", at: launch + 60)
        #expect(!drops("shown", in: "Profile B1", at: 61))
    }
}
