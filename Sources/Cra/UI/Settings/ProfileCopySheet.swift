import CraCore
import SwiftUI

struct ProfileCopyRequest: Identifiable {
    let id = UUID()
    let source: UUID?
    let name: String
    let review: ProfileExtensionList
    let hasContainers: Bool
}

struct ProfileCopySheet: View {
    let request: ProfileCopyRequest
    let taken: [String]
    let available: Bool
    let done: (String?, ProfileCopyOptions) -> Void
    @State private var typed = ""
    @State private var options = ProfileCopyOptions()
    @State private var expanded = false
    @FocusState private var editing: Bool

    var body: some View {
        let valid = ProfileCopyOptions.validName(typed, taken: taken)
        VStack(alignment: .leading, spacing: 12) {
            Text(L10n.tr("Duplicate “\(request.name)”")).font(.headline).lineLimit(2)
            TextField(L10n.tr("Profile name"), text: $typed).focused($editing)
            if !available {
                Text(L10n.tr("The original Profile was removed.")).foregroundStyle(.red)
            } else if valid == nil && ProfileNames.cleaned(typed) != nil {
                Text(L10n.tr("That Profile name is taken.")).foregroundStyle(.red)
            }
            Text(L10n.tr("Settings are copied once. Spaces stay where they are. Sign in separately in the new Profile."))
                .font(.system(size: Design.TypeSize.tooltip)).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            DisclosureGroup(isExpanded: $expanded) {
                VStack(alignment: .leading, spacing: 8) {
                    if request.hasContainers {
                        Toggle(L10n.tr("Tab container names and colors"), isOn: $options.containers)
                    }
                    if !request.review.items.isEmpty {
                        Toggle(L10n.tr("Extension list and toolbar pins"), isOn: $options.extensions)
                        if options.extensions {
                            Text(L10n.tr("Review and reinstall extensions in the new Profile."))
                                .font(.system(size: Design.TypeSize.caption)).foregroundStyle(.secondary)
                        }
                    }
                    Toggle(L10n.tr("Browsing history"), isOn: $options.history)
                    if options.history {
                        Text(L10n.tr("Saved visits copy in the background."))
                            .font(.system(size: Design.TypeSize.caption)).foregroundStyle(.secondary)
                    }
                }
                .toggleStyle(.checkbox).frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 6)
            } label: {
                Text(L10n.tr("Copy options"))
            }
            HStack {
                Spacer()
                Button(L10n.tr("Cancel"), role: .cancel) { done(nil, options) }.keyboardShortcut(.cancelAction)
                Button(L10n.tr("Duplicate")) { if let valid, available { done(valid, options) } }
                    .keyboardShortcut(.defaultAction).disabled(valid == nil || !available)
            }
        }
        .padding(20).frame(width: 380)
        .onAppear {
            typed = ProfileCopy.suggestedName(request.name, taken: taken)
            editing = true
        }
    }
}
