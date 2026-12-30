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
    @State private var expanded = true
    @State private var choosing = false
    @FocusState private var editing: Bool

    @Environment(\.colorScheme) private var scheme
    @State private var tint: RGB?

    // Match Rename in ProfilesPane, including the input and action row.
    private var hasExtensions: Bool { request.review.offersChoice }
    private var allSelected: Bool {
        options.allSelected(hasContainers: request.hasContainers, hasExtensions: hasExtensions)
    }
    private var palette: DialogPalette { DialogPalette(dark: scheme == .dark).tinted(by: tint) }

    var body: some View {
        let valid = ProfileCopyOptions.validName(typed, taken: taken)
        let field = RoundedRectangle(cornerRadius: Design.Radius.dialogField, style: .continuous)
        VStack(alignment: .leading, spacing: 0) {
            Text(L10n.tr("Duplicate “\(request.name)”"))
                .font(.system(size: Design.TypeSize.dialogTitle, weight: .semibold))
                .foregroundStyle(Color(palette.title)).lineLimit(2)
            TextField(L10n.tr("Profile name"), text: $typed)
                .textFieldStyle(.plain).focused($editing)
                .font(.system(size: Design.TypeSize.rowTitle))
                .foregroundStyle(Color(palette.fieldText))
                .padding(.horizontal, 12.5).frame(height: 37)
                .background(field.fill(Color(palette.fieldFill)))
                .overlay(field.strokeBorder(Color(palette.fieldEdge), lineWidth: 1).allowsHitTesting(false))
                .padding(.top, 18)
            if !available {
                warning(L10n.tr("The original Profile was removed."))
            } else if valid == nil && ProfileNames.cleaned(typed) != nil {
                warning(L10n.tr("That Profile name is taken."))
            }
            Button { expanded.toggle() } label: {
                HStack(spacing: 6) {
                    Image(systemName: expanded ? "chevron.down" : "chevron.right")
                        .font(.system(size: Design.TypeSize.badge, weight: .semibold)).frame(width: 11)
                    Text(L10n.tr("Copy options")).font(.system(size: Design.TypeSize.body, weight: .medium))
                }
                .foregroundStyle(Color(palette.body))
                .frame(height: 24).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(expanded ? L10n.tr("Expanded") : L10n.tr("Collapsed"))
            .padding(.top, 14)
            if expanded { choices.padding(.top, 10) }
            VStack(alignment: .leading, spacing: 4) {
                Text(L10n.tr("Sign-ins include cookies. Some sites may ask you to sign in again."))
                Text(L10n.tr("Passwords, sign-ins and some extensions load when Cra restarts."))
            }
            .font(.system(size: Design.TypeSize.body))
            .foregroundStyle(Color(palette.body))
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, 18)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 7) {
                    selectionButton
                    Spacer(minLength: 0)
                    actions(valid)
                }
                VStack(alignment: .trailing, spacing: 7) {
                    selectionButton.frame(maxWidth: .infinity, alignment: .leading)
                    actions(valid)
                }
            }
            .padding(.top, 30)
        }
        .padding(.horizontal, 38.5).padding(.top, 38.5).padding(.bottom, 28)
        .frame(width: 496)
        .fixedSize(horizontal: false, vertical: true)
        .modifier(DialogSurface())
        .environment(\.dialogPalette, palette)
        .presentationBackground(.clear)
        .sheet(isPresented: $choosing) {
            ProfileExtensionPicker(list: request.review, initial: options.extensionIDs, palette: palette) { result in
                if let result {
                    options.extensionIDs = result
                    options.extensions = !result.isEmpty
                }
                choosing = false
            }
        }
        .onAppear {
            guard typed.isEmpty else { return }
            tint = DialogSpaceColor.over(AppDialog.parentWindow)
            typed = ProfileCopy.suggestedName(request.name, taken: taken)
            options.containers = request.hasContainers
            options.extensionIDs = request.review.defaults
            editing = true
        }
    }

    private var choices: some View {
        VStack(alignment: .leading, spacing: 12) {
            DialogCheckbox(title: L10n.tr("Settings"), isOn: $options.settings, palette: palette)
            if request.hasContainers {
                DialogCheckbox(title: L10n.tr("Containers"), isOn: $options.containers, palette: palette)
            }
            if hasExtensions {
                HStack(spacing: 11) {
                    DialogCheckbox(title: L10n.tr("Extensions"), isOn: Binding(
                        get: { options.extensions },
                        set: { on in
                            if !on || options.extensionIDs.isEmpty { options.extensionIDs = request.review.defaults }
                            options.extensions = on && !options.extensionIDs.isEmpty
                            if on && !options.extensions { choosing = true }
                        }), palette: palette)
                    Button { choosing = true } label: {
                        Text(options.extensions && request.review.searchable
                             ? L10n.tr("Choose… (\(options.extensionIDs.count))") : L10n.tr("Choose…"))
                            .font(.system(size: Design.TypeSize.tooltip)).underline().foregroundStyle(Color(palette.body))
                    }
                    .buttonStyle(.plain)
                }
            }
            DialogCheckbox(title: L10n.tr("History"), isOn: $options.history, palette: palette)
            DialogCheckbox(title: L10n.tr("Passwords"), isOn: $options.passwords, palette: palette)
            DialogCheckbox(title: L10n.tr("Sign-ins"), isOn: $options.signIns, palette: palette)
        }
        .padding(.leading, 1)
    }

    @ViewBuilder private var selectionButton: some View {
        if expanded {
            DialogButton(title: allSelected ? L10n.tr("Select None") : L10n.tr("Select All"),
                         key: "", enabled: true, primary: false) {
                let on = !allSelected
                options.select(on, hasContainers: request.hasContainers, list: request.review)
                if on && hasExtensions && !options.extensions { choosing = true }
            }
        }
    }

    private func actions(_ valid: String?) -> some View {
        HStack(spacing: 7) {
            DialogButton(title: L10n.tr("Cancel"), key: "ESC", enabled: true, primary: false) { done(nil, options) }
                .keyboardShortcut(.cancelAction)
            DialogButton(title: L10n.tr("Duplicate"), key: "↩", enabled: valid != nil && available, style: .accent) {
                if let valid, available { done(valid, options) }
            }
            .keyboardShortcut(.defaultAction)
        }
    }

    private func warning(_ text: String) -> some View {
        Text(text).font(.system(size: Design.TypeSize.body)).foregroundStyle(.red).padding(.top, 8)
    }
}
