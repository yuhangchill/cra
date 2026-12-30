/// The action beside Clear on the Today divider. Keep Tidy's own threshold when it is on:
/// crossing six tabs must not turn a click that pins tabs into one that sorts them.
public enum TodayOrganizer: Equatable, Sendable {
    case none, tidy, running
    case folder(items: Int, cards: Bool)

    /// Only inspect the rows needed by the chosen action. The sidebar asks on every rebuild.
    public static func action(standalone: Bool, tidying: Bool, tidyEnabled: Bool, modelAvailable: Bool,
                              canTidy: @autoclosure () -> Bool, folderItems: @autoclosure () -> Int, cards: Bool) -> Self {
        guard !standalone else { return .none }
        if tidying { return .running }
        if tidyEnabled && modelAvailable { return canTidy() ? .tidy : .none }
        let count = folderItems()
        return count > 0 ? .folder(items: count, cards: cards) : .none
    }
}
