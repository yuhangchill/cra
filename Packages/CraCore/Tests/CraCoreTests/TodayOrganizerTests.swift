import CraCore
import Testing

struct TodayOrganizerTests {
    @Test func aFolderWhenTidyIsOffOrUnavailable() {
        for (enabled, available) in [(false, false), (false, true), (true, false)] {
            for count in [1, 5, 6, 100] {
                let action = TodayOrganizer.action(standalone: false, tidying: false, tidyEnabled: enabled,
                                                   modelAvailable: available, canTidy: true, folderItems: count, cards: false)
                #expect(action == .folder(items: count, cards: false))
            }
        }
        #expect(TodayOrganizer.action(standalone: false, tidying: false, tidyEnabled: false, modelAvailable: true,
                                      canTidy: false, folderItems: 2, cards: true) == .folder(items: 2, cards: true))
    }

    @Test func keepTidysThresholdAndNeverSwitchActionsDuringARun() {
        for canTidy in [true, false] {
            let action = TodayOrganizer.action(standalone: false, tidying: false, tidyEnabled: true, modelAvailable: true,
                                               canTidy: canTidy, folderItems: 5, cards: false)
            #expect(action == (canTidy ? .tidy : .none))
        }
        #expect(TodayOrganizer.action(standalone: false, tidying: true, tidyEnabled: false, modelAvailable: false,
                                      canTidy: false, folderItems: 9, cards: false) == .running)
    }

    @Test func noFolderInAStandaloneWindowOrWithoutTabs() {
        #expect(TodayOrganizer.action(standalone: true, tidying: false, tidyEnabled: false, modelAvailable: false,
                                      canTidy: true, folderItems: 6, cards: false) == .none)
        #expect(TodayOrganizer.action(standalone: false, tidying: false, tidyEnabled: false, modelAvailable: false,
                                      canTidy: false, folderItems: 0, cards: false) == .none)
    }
}
