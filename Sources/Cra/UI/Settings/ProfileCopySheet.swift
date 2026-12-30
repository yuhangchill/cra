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
    @FocusState private var editing: Bool

    @Environment(\.colorScheme) private var scheme
    @State private var tint: RGB?

    // Match Rename in ProfilesPane, including the input and action row.
    private var hasExtensions: Bool { !request.review.items.isEmpty }
    private var allSelected: Bool {
        options.history && (!hasExtensions || options.extensions) && (!request.hasContainers || options.containers)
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
            Text(hasExtensions
                ? L10n.tr("Passwords and sign-ins aren’t copied. You’ll need to reinstall extensions.")
                : L10n.tr("Passwords and sign-ins aren’t copied."))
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
        .onAppear {
            tint = DialogSpaceColor.over(AppDialog.parentWindow)
            typed = ProfileCopy.suggestedName(request.name, taken: taken)
            options.containers = request.hasContainers
            editing = true
        }
    }

    private var choices: some View {
        VStack(alignment: .leading, spacing: 12) {
            DialogCheckbox(title: L10n.tr("Settings"), isOn: .constant(true), palette: palette)
                .disabled(true).opacity(0.55)
            if request.hasContainers {
                DialogCheckbox(title: L10n.tr("Containers"), isOn: $options.containers, palette: palette)
            }
            if hasExtensions {
                DialogCheckbox(title: L10n.tr("Extensions"), isOn: $options.extensions, palette: palette)
            }
            DialogCheckbox(title: L10n.tr("History"), isOn: $options.history, palette: palette)
        }
        .padding(.leading, 1)
    }

    @ViewBuilder private var selectionButton: some View {
        if expanded && (hasExtensions || request.hasContainers) {
            DialogButton(title: allSelected ? L10n.tr("Select None") : L10n.tr("Select All"),
                         key: "", enabled: true, primary: false) {
                let on = !allSelected
                options.containers = request.hasContainers && on
                options.extensions = hasExtensions && on
                options.history = on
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
