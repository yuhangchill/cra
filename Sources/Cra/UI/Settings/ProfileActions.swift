import CraCore
import SwiftUI

struct ProfileToolbar: View {
    let name: String
    let deleteHelp: String
    let canDelete: Bool
    let hairline: Color
    let create: () -> Void
    let delete: () -> Void
    let rename: () -> Void
    let duplicate: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            button("plus", L10n.tr("Create Profile…"), width: 29, action: create)
            divider
            button("minus", deleteHelp, width: 29, action: delete).disabled(!canDelete)
            divider
            button("square.and.pencil", L10n.tr("Rename “\(name)”…"), action: rename)
            divider
            button("plus.square.on.square", L10n.tr("Duplicate Profile…"), action: duplicate)
            Spacer(minLength: 0)
        }
        .frame(height: 33)
    }

    private func button(_ symbol: String, _ label: String, width: CGFloat = 38, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: Design.TypeSize.body))
                .frame(width: width, height: 33).contentShape(Rectangle())
        }
        .buttonStyle(.plain).help(label).accessibilityLabel(label)
    }

    private var divider: some View { Rectangle().fill(hairline).frame(width: 1, height: 33) }
}

extension AppDialog {
    static func profileDeletion(_ name: String) -> AppDialog {
        AppDialog(title: L10n.tr("Delete “\(name)”?"),
                  message: L10n.tr("Deleting this Profile will permanently remove any cookies, history, preferences, and logins that belong to it."),
                  actions: [DialogAction(L10n.tr("Delete Profile"), role: .destructive), .cancel])
    }

    static func profileCopyFailure(_ failed: [String]) -> AppDialog? {
        guard !failed.isEmpty else { return nil }
        let missed = SharedExtensions.joined(failed)
        return AppDialog(title: L10n.tr("Profile created"), message: L10n.tr("Some data couldn’t be copied (\(missed))."))
    }
}
