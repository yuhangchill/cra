import Foundation

/// Pure decision for whether the sweep before a page tool closes a sidebar tab's upload copies.
public enum MCPTransferSweep {
    /// Stale unless the tab is still in the store and its runtime holds the browser the transfer was made for.
    public static func isStale(tabInStore: Bool, transferBrowser: AnyObject?, runtimeBrowser: AnyObject?) -> Bool {
        guard tabInStore, let transferBrowser else { return true }
        return transferBrowser !== runtimeBrowser
    }
}
