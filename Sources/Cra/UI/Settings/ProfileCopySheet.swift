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
    @FocusState private var editing: Bool

    private var hasExtensions: Bool { !request.review.items.isEmpty }
    private var allSelected: Bool {
        options.history && (!hasExtensions || options.extensions) && (!request.hasContainers || options.containers)
    }

    // Like ShareAcrossProfilesSheet, use the system controls and show the whole checklist.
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
            VStack(alignment: .leading, spacing: 6) {
                Toggle(L10n.tr("Settings"), isOn: .constant(true)).disabled(true)
                if request.hasContainers {
                    Toggle(L10n.tr("Containers"), isOn: $options.containers)
                }
                if hasExtensions {
                    Toggle(L10n.tr("Extensions"), isOn: $options.extensions)
                }
                Toggle(L10n.tr("History"), isOn: $options.history)
            }
            .toggleStyle(.checkbox)
            Text(hasExtensions
                ? L10n.tr("Passwords and sign-ins aren’t copied. You’ll need to reinstall extensions.")
                : L10n.tr("Passwords and sign-ins aren’t copied."))
                .font(.system(size: Design.TypeSize.tooltip)).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                if hasExtensions || request.hasContainers {
                    Button(allSelected ? L10n.tr("Select None") : L10n.tr("Select All")) {
                        let on = !allSelected
                        options.containers = request.hasContainers && on
                        options.extensions = hasExtensions && on
                        options.history = on
                    }
                }
                Spacer()
                Button(L10n.tr("Cancel"), role: .cancel) { done(nil, options) }.keyboardShortcut(.cancelAction)
                Button(L10n.tr("Duplicate")) { if let valid, available { done(valid, options) } }
                    .keyboardShortcut(.defaultAction).disabled(valid == nil || !available)
            }
        }
        .padding(20)
        .frame(width: 380)
        .onAppear {
            typed = ProfileCopy.suggestedName(request.name, taken: taken)
            options.containers = request.hasContainers
            editing = true
        }
    }
}
