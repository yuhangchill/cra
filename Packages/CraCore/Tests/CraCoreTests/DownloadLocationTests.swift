import CraCore
import Foundation
import Testing

/// Arc's per-profile Download location (#190) and the name a download is saved as.
struct DownloadLocationTests {
    let downloads = URL(fileURLWithPath: "/Users/me/Downloads", isDirectory: true)

    @Test(.bug("https://github.com/crabrowser/cra/issues/190")) func profilesWithoutAChoiceUseDownloadsWithoutAsking() {
        let s = AppSettings()
        #expect(s.downloadLocation(profileID: nil) == DownloadLocation())
        #expect(s.downloadLocation(profileID: UUID()).folderURL(downloads: downloads) { _ in true } == downloads)
    }

    @Test(.bug("https://github.com/crabrowser/cra/issues/190")) func eachProfileKeepsItsOwn() throws {
        var s = AppSettings()
        let work = UUID()
        s.setDownloadLocation(DownloadLocation(folder: "/Volumes/Work", askWhereToSave: false), profileID: work)
        s.setDownloadLocation(DownloadLocation(askWhereToSave: true), profileID: nil)
        #expect(s.downloadLocation(profileID: work).folder == "/Volumes/Work")
        #expect(s.downloadLocation(profileID: nil).askWhereToSave)
        #expect(s.downloadLocation(profileID: UUID()) == DownloadLocation())
        // Saved and loaded again.
        let back = try JSONDecoder().decode(AppSettings.self, from: JSONEncoder().encode(s))
        #expect(back.downloadLocations == s.downloadLocations)
        #expect(Set(back.downloadLocations.keys) == [work.uuidString, "Default"])
    }

    @Test(.bug("https://github.com/crabrowser/cra/issues/190")) func goingBackToTheDefaultDropsTheEntry() {
        var s = AppSettings()
        s.setDownloadLocation(DownloadLocation(askWhereToSave: true), profileID: nil)
        s.setDownloadLocation(DownloadLocation(), profileID: nil)
        #expect(s.downloadLocations.isEmpty)
    }

    /// Test runs (scripts/scenario.sh) name a Downloads folder of their own, so a test copy never saves into the real
    /// ~/Downloads (away.bin and here.bin landed there, 9 Dec 2026). Anything but an absolute path is ignored.
    @Test func aTestRunsDownloadsFolderReplacesTheUsers() {
        let key = DownloadsFolder.environmentKey
        #expect(key == "CRA_TEST_DOWNLOADS_DIR")
        #expect(DownloadsFolder.url(environment: [:], system: downloads) == downloads)
        #expect(DownloadsFolder.url(environment: [key: "/private/tmp/run/home/Downloads"], system: downloads).path == "/private/tmp/run/home/Downloads")
        #expect(DownloadsFolder.url(environment: [key: ""], system: downloads) == downloads)
        #expect(DownloadsFolder.url(environment: [key: "relative/Downloads"], system: downloads) == downloads)
        // A profile without a folder of its own saves there.
        let run = DownloadsFolder.url(environment: [key: "/private/tmp/run/home/Downloads"], system: downloads)
        #expect(DownloadLocation().folderURL(downloads: run) { _ in true } == run)
        // This process's reads its own environment.
        let system = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask)[0]
        #expect(DownloadsFolder.current == DownloadsFolder.url(environment: ProcessInfo.processInfo.environment, system: system))
    }

    @Test(.bug("https://github.com/crabrowser/cra/issues/190")) func aMissingFolderFallsBackToDownloads() {
        let l = DownloadLocation(folder: "/Volumes/Unplugged")
        #expect(l.folderURL(downloads: downloads) { _ in false } == downloads)
        #expect(l.folderURL(downloads: downloads) { _ in true }.path == "/Volumes/Unplugged")
    }

    /// Chrome and Arc open the save panel where the last download was saved (#1091): batch
    /// downloads for one project land together without browsing back each time.
    @Test(.bug("https://github.com/crabrowser/cra/issues/1091")) func theSavePanelOpensWhereTheLastFileWasSaved() throws {
        var s = AppSettings()
        let work = UUID()
        s.setDownloadLocation(DownloadLocation(folder: "/Volumes/Work", askWhereToSave: true), profileID: work)
        // Nothing saved yet: the profile's folder.
        #expect(s.downloadLocation(profileID: work).savePanelFolder(downloads: downloads) { _ in true }.path == "/Volumes/Work")
        s.rememberSave(URL(fileURLWithPath: "/Users/me/Projects/Acme/invoice.pdf"), profileID: work)
        #expect(s.downloadLocation(profileID: work).savePanelFolder(downloads: downloads) { _ in true }.path == "/Users/me/Projects/Acme")
        // Each profile remembers its own; the profile's download folder itself is unchanged.
        #expect(s.downloadLocation(profileID: nil).savePanelFolder(downloads: downloads) { _ in true } == downloads)
        #expect(s.downloadLocation(profileID: work).folder == "/Volumes/Work")
        // Kept across launches.
        let back = try JSONDecoder().decode(AppSettings.self, from: JSONEncoder().encode(s))
        #expect(back.downloadLocation(profileID: work).savePanelFolder(downloads: downloads) { _ in true }.path == "/Users/me/Projects/Acme")
    }

    @Test(.bug("https://github.com/crabrowser/cra/issues/1091")) func aRemovedLastFolderFallsBackToTheProfilesFolder() {
        var l = DownloadLocation(folder: "/Volumes/Work", askWhereToSave: true)
        l.lastSaveFolder = "/Volumes/Unplugged/Acme"
        #expect(l.savePanelFolder(downloads: downloads) { $0 == "/Volumes/Work" }.path == "/Volumes/Work")
        #expect(l.savePanelFolder(downloads: downloads) { _ in false } == downloads)
    }

    @Test(.bug("https://github.com/crabrowser/cra/issues/1091")) func aFileWithoutALastFolderSavesAsBefore() throws {
        // settings.json from before #1091 loads the same and is written back without the new key.
        let old = #"{"folder":"/Volumes/Work","askWhereToSave":true}"#
        let l = try JSONDecoder().decode(DownloadLocation.self, from: Data(old.utf8))
        #expect(l.lastSaveFolder == nil)
        #expect(!String(decoding: try JSONEncoder().encode(l), as: UTF8.self).contains("lastSaveFolder"))
        // A relative path in the file is not a folder to open.
        let relative = try JSONDecoder().decode(DownloadLocation.self, from: Data(#"{"askWhereToSave":true,"lastSaveFolder":"Acme"}"#.utf8))
        #expect(relative.lastSaveFolder == nil)
    }

    @Test func aRelativeFolderInTheFileIsIgnored() throws {
        let json = #"{"downloadLocations": {"Default": {"folder": "../etc", "askWhereToSave": true}, "x": 3}}"#
        let s = try JSONDecoder().decode(AppSettings.self, from: Data(json.utf8))
        // A bad entry drops the whole map rather than the settings file.
        #expect(s.downloadLocations.isEmpty)
        let one = try JSONDecoder().decode(DownloadLocation.self, from: Data(#"{"folder": "../etc"}"#.utf8))
        #expect(one.folder == nil && !one.askWhereToSave)
    }

    @Test(arguments: [
        ("report.pdf", "report.pdf"),
        ("../../.ssh/config", "-..-.ssh-config"),
        (".hidden", "hidden"),
        ("a:b/c.txt", "a-b-c.txt"),
        ("   ", "download"),
        ("", "download"),
    ])
    func names(suggested: String, saved: String) {
        let url = DownloadFileName.unique(suggested, in: downloads) { _ in false }
        #expect(url.lastPathComponent == saved)
        #expect(url.deletingLastPathComponent().path == downloads.path)
    }

    /// An extension's chrome.downloads.download({ filename: "Folder/Sub/file.jpg" }) is "a file path relative to the
    /// Downloads directory": Chrome, Arc, Dia and Brave save it in those folders, making them (#1982). Cra saved
    /// file.jpg in the download folder. Nothing leaves the folder: "..", "." and empty parts are dropped, and each folder's
    /// name is cleaned as a file's is (no leading dot, ":" as "-").
    @Test(.bug("https://github.com/crabrowser/cra/issues/1982"), arguments: [
        ("Pinterest Pins/ui animation 2026-12-18/01_pin.jpg", "Pinterest Pins/ui animation 2026-12-18/01_pin.jpg"),
        ("report.pdf", "report.pdf"),
        ("../../.ssh/config", "ssh/config"),
        ("a/../../b.txt", "a/b.txt"),
        ("/abs//./x.png", "abs/x.png"),
        (".git/a:b/.c.txt", "git/a-b/c.txt"),
        ("folder/", "folder/download"),
        ("", "download"),
    ])
    func extensionFolders(suggested: String, saved: String) {
        let url = DownloadFileName.unique(relative: suggested, in: downloads) { _ in false }
        #expect(url.path == downloads.appendingPathComponent(saved).path)
        #expect(url.path.hasPrefix(downloads.path + "/"))
    }

    /// A name taken in the subfolder gets its number there, as in the download folder.
    @Test(.bug("https://github.com/crabrowser/cra/issues/1982"))
    func extensionFolderNamesGetANumber() {
        let taken: Set = ["/Users/me/Downloads/Pins/01.jpg"]
        #expect(DownloadFileName.unique(relative: "Pins/01.jpg", in: downloads) { taken.contains($0) }.path == "/Users/me/Downloads/Pins/01 (1).jpg")
    }

    /// GitHub #2321: Save Image As… saved the image straight to Downloads. A download the page's menu asks a place for
    /// (Save Image As…, Save Link As…, Save Video As…, an extension's saveAs: true) opens the save panel, as in Chrome
    /// and Arc, whatever the profile's Download location says; any other download asks only when the profile does.
    @Test(.bug("https://github.com/crabrowser/cra/issues/2321"))
    func saveAsAsksEvenWhenTheProfileDoesNot() {
        let folder = DownloadLocation(folder: "/Users/me/Desktop")
        #expect(folder.asksWhereToSave(saveAs: true))
        #expect(!folder.asksWhereToSave(saveAs: false))
        let asking = DownloadLocation(askWhereToSave: true)
        #expect(asking.asksWhereToSave(saveAs: true))
        #expect(asking.asksWhereToSave(saveAs: false))
    }

    @Test(.bug("https://github.com/crabrowser/cra/issues/3162"))
    func aNumberFitsInALongDownloadName() {
        let base = String(repeating: "x", count: 251)
        let name = base + ".bin"
        #expect(DownloadFileName.unique(name, in: downloads) { _ in false }.lastPathComponent == name)
        let taken = Set([name] + (1...9).map { "\(base.prefix(247)) (\($0)).bin" })
        let tenth = DownloadFileName.unique(name, in: downloads) { taken.contains(($0 as NSString).lastPathComponent) }
        #expect(tenth.lastPathComponent == "\(base.prefix(246)) (10).bin")
        #expect(tenth.deletingLastPathComponent() == downloads)
    }

    @Test(.bug("https://github.com/crabrowser/cra/issues/3162"))
    func aDownloadNumberKeepsWholeCharacters() {
        for (name, numbered) in [
            (String(repeating: "e\u{301}", count: 125) + ".txt", String(repeating: "é", count: 123) + " (1).txt"),
            (String(repeating: "💼", count: 127), String(repeating: "💼", count: 125) + " (1)"),
            (String(repeating: "a", count: 246) + "👩‍💻.pdf", String(repeating: "a", count: 246) + " (1).pdf"),
            ("a." + String(repeating: "b", count: 253), "a." + String(repeating: "b", count: 249) + " (1)"),
        ] {
            let file = DownloadFileName.unique(name, in: downloads) { $0 == downloads.appendingPathComponent(name).path }
            #expect(file.lastPathComponent == numbered)
        }
    }

    @Test(.bug("https://github.com/crabrowser/cra/issues/3162"))
    func anOversizedSuggestionChecksTheNameThatFits() {
        let long = String(repeating: "a", count: 280)
        let first = DownloadFileName.unique(long + ".pdf", in: downloads) { _ in false }
        #expect(first.lastPathComponent == "\(long.prefix(251)).pdf")
        let second = DownloadFileName.unique(long + ".pdf", in: downloads) { $0 == first.path }
        #expect(second.lastPathComponent == "\(long.prefix(247)) (1).pdf")
        let oneCharacter = "e" + String(repeating: "\u{301}", count: 260)
        let fallback = DownloadFileName.unique(oneCharacter + ".pdf", in: downloads) { _ in false }
        #expect(fallback.lastPathComponent == "download.pdf")
    }

    @Test func takenNamesGetANumber() {
        let taken: Set = ["/Users/me/Downloads/a.zip", "/Users/me/Downloads/a (1).zip", "/Users/me/Downloads/README"]
        #expect(DownloadFileName.unique("a.zip", in: downloads) { taken.contains($0) }.lastPathComponent == "a (2).zip")
        #expect(DownloadFileName.unique("README", in: downloads) { taken.contains($0) }.lastPathComponent == "README (1)")
    }

    private func live(_ path: String) -> DownloadList.Live {
        let now = Date(timeIntervalSince1970: 0)
        return DownloadList.Live(id: 1, name: "a.zip", path: path, started: now, received: 1, total: 10, percent: 10, updated: now)
    }

    /// Chromium cancels a download given the path another one is being saved as, ignoring case.
    @Test(.bug("https://github.com/crabrowser/cra/issues/3121")) func aRunningDownloadHoldsItsName() {
        let given = DownloadNamesGiven(), running = [live("/Users/me/Downloads/a.zip")]
        #expect(given.holds("/Users/me/Downloads/a.zip", live: running))
        #expect(given.holds("/Users/me/Downloads/A.ZIP", live: running))
        #expect(!given.holds("/Users/me/Downloads/b.zip", live: running))
        #expect(!given.holds("/Users/me/Desktop/a.zip", live: running))
        #expect(DownloadFileName.unique("a.zip", in: downloads) { given.holds($0, live: running) }.lastPathComponent == "a (1).zip")
    }

    @Test(.bug("https://github.com/crabrowser/cra/issues/3121")) func aDownloadThatEndedLetsItsNameGo() {
        var cancelled = live("/Users/me/Downloads/a.zip"), failed = cancelled, paused = cancelled
        cancelled.cancelled = true
        failed.failed = true
        paused.paused = true
        let given = DownloadNamesGiven()
        #expect(!given.holds("/Users/me/Downloads/a.zip", live: [cancelled, failed]))
        #expect(given.holds("/Users/me/Downloads/a.zip", live: [paused]))
    }

    @Test(.bug("https://github.com/crabrowser/cra/issues/3121")) func aNameJustGivenIsHeldUntilReleased() {
        var given = DownloadNamesGiven()
        given.give("/Users/me/Downloads/a.zip")
        #expect(given.holds("/Users/me/Downloads/A.zip", live: []))
        given.release("/Users/me/Downloads/a.zip")
        #expect(!given.holds("/Users/me/Downloads/a.zip", live: []))
    }

    /// Held for Keep or Discard (#3051), a download runs no more, but Chromium keeps its place until it is answered.
    @Test(.bug("https://github.com/crabrowser/cra/issues/3121")) func aHeldDownloadHoldsItsName() {
        for hold in [DownloadHold.insecure, .dangerous] {
            var held = live("/Users/me/Downloads/a.zip")
            held.hold = hold
            #expect(!held.running)
            #expect(DownloadNamesGiven().holds("/Users/me/Downloads/a.zip", live: [held]))
        }
    }
}
