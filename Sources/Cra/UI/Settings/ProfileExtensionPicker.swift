import CraCore
import SwiftUI

struct ProfileExtensionPicker: View {
    private typealias Kind = ProfileExtensionList.Kind
    private typealias Item = ProfileExtensionList.Item
    let list: ProfileExtensionList
    let palette: DialogPalette
    let done: (Set<String>?) -> Void
    @State private var selection: Set<String>
    @State private var query = ""
    @FocusState private var focus: String?
    @State private var cursor: String?
    private static let searchID = "search-field"

    init(list: ProfileExtensionList, initial: Set<String>, palette: DialogPalette, done: @escaping (Set<String>?) -> Void) {
        self.list = list
        self.palette = palette
        self.done = done
        _selection = State(initialValue: initial)
    }

    // The title, warning and buttons stay put even when a search finds just one match.
    private var height: CGFloat {
        let window = AppDialog.parentWindow
        let screen = window?.screen ?? NSScreen.main
        let room = min(window?.frame.height ?? 800, screen?.visibleFrame.height ?? 800)
        return list.listHeight(available: max(72, room - (list.searchable ? 268 : 220)))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(L10n.tr("Choose Extensions"))
                    .font(.system(size: Design.TypeSize.dialogTitle, weight: .semibold))
                    .foregroundStyle(Color(palette.title))
                Spacer()
                if list.searchable {
                    Text(L10n.tr("\(selection.count) selected")).monospacedDigit()
                        .font(.system(size: Design.TypeSize.tooltip)).foregroundStyle(Color(palette.body))
                }
            }
            if list.searchable { search.padding(.top, 16) }
            results.padding(.top, 12)
            Text(list.items.contains(where: { $0.kind == .shared })
                 ? L10n.tr("Shared extensions use the same settings and sign-in across Profiles.")
                 : L10n.tr("Extensions available in all Profiles are already included."))
                .font(.system(size: Design.TypeSize.body)).foregroundStyle(Color(palette.body))
                .fixedSize(horizontal: false, vertical: true).padding(.top, 15)
            HStack(spacing: 7) {
                Spacer()
                DialogButton(title: L10n.tr("Cancel"), key: "", enabled: true, primary: false) {
                    done(nil)
                }
                .keyboardShortcut(.cancelAction)
                DialogButton(title: L10n.tr("Done"), key: "", enabled: true, style: .accent) { done(selection) }
                    .keyboardShortcut(.defaultAction)
            }
            .padding(.top, 21)
        }
        .padding(.horizontal, 28).padding(.top, 26).padding(.bottom, 24)
        .frame(width: 420).fixedSize(horizontal: false, vertical: true)
        .modifier(DialogSurface())
        .environment(\.dialogPalette, palette)
        .presentationBackground(.clear)
        .onAppear { if list.searchable { focus = Self.searchID } }
        .onKeyPress(.escape) {
            guard !query.isEmpty else { return .ignored }
            clearSearch()
            return .handled
        }
        .onKeyPress(.downArrow) { move(1) }
        .onKeyPress(.upArrow) { move(-1) }
    }

    private var search: some View {
        HStack(spacing: 7) {
            Image(systemName: "magnifyingglass").foregroundStyle(Color(palette.body))
            TextField(L10n.tr("Search extensions"), text: $query)
                .textFieldStyle(.plain).focused($focus, equals: Self.searchID)
                .foregroundStyle(Color(palette.fieldText))
            if !query.isEmpty {
                Button(action: clearSearch) { Image(systemName: "xmark.circle.fill") }
                    .buttonStyle(.plain).accessibilityLabel(L10n.tr("Clear search"))
            }
        }
        .font(.system(size: Design.TypeSize.body)).padding(.horizontal, 9).frame(height: 32)
        .background(RoundedRectangle(cornerRadius: Design.Radius.dialogField).fill(Color(palette.fieldFill)))
        .overlay(RoundedRectangle(cornerRadius: Design.Radius.dialogField)
            .strokeBorder(focus == Self.searchID ? Color.accentColor : Color(palette.fieldEdge)))
    }

    private func clearSearch() {
        query = ""
        focus = Self.searchID
    }

    private func move(_ delta: Int) -> KeyPress.Result {
        let matches = list.matches(query)
        let rows = (matches[.separate] ?? []) + (matches[.shared] ?? [])
        guard !rows.isEmpty else { return .ignored }
        let index = rows.firstIndex { $0.id == focus } ?? (delta > 0 ? -1 : rows.count)
        cursor = rows[min(rows.count - 1, max(0, index + delta))].id
        return .handled
    }

    private var results: some View {
        let matches = list.matches(query)
        let fades = list.listHeight(available: .greatestFiniteMagnitude) > height ||
            matches.values.reduce(0) { $0 + $1.count + 1 } * 28 > Int(height)
        return ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0, pinnedViews: [.sectionHeaders]) {
                    ForEach(Kind.allCases, id: \.self) { kind in
                        if let rows = matches[kind] {
                            Section {
                                ForEach(rows) { item in row(item).id(item.id) }
                            } header: {
                                header(kind, rows: rows)
                            }
                        }
                    }
                }
                .padding(.vertical, fades ? 16 : 0)
            }
            .id(query)
            .frame(height: height)
            .mask { if fades { ScrollFade() } else { Color.white } }
            .overlay {
                if matches.isEmpty { Text(L10n.tr("No extensions found")).foregroundStyle(Color(palette.body)) }
            }
            .onChange(of: cursor) { _, id in
                guard let id else { return }
                proxy.scrollTo(id, anchor: .center)
                DispatchQueue.main.async { focus = id; cursor = nil }
            }
        }
    }

    private func row(_ item: Item) -> some View {
        let automatic = item.kind == .automatic
        let checked = Binding(get: { automatic || selection.contains(item.id) },
                              set: { _ in ProfileExtensionList.toggle([item], in: &selection) })
        return DialogCheckbox(title: item.name, isOn: checked, palette: palette)
            .lineLimit(1).help(item.name)
            .frame(maxWidth: .infinity, minHeight: 28, alignment: .leading)
            .disabled(automatic).opacity(automatic ? 0.55 : 1)
            .focused($focus, equals: item.id)
    }

    private func header(_ kind: Kind, rows: [Item]) -> some View {
        let all = rows.allSatisfy { selection.contains($0.id) }
        return HStack {
            Text(title(kind)).fontWeight(.medium)
            Spacer()
            if list.searchable && kind != .automatic && rows.count > 1 {
                Button {
                    ProfileExtensionList.toggle(rows, in: &selection)
                } label: {
                    Text(query.isEmpty ? (all ? L10n.tr("Deselect All") : L10n.tr("Select All"))
                         : (all ? L10n.tr("Deselect Results") : L10n.tr("Select Results")))
                }
                .buttonStyle(.plain)
            }
        }
        .font(.system(size: Design.TypeSize.tooltip)).foregroundStyle(Color(palette.body))
        .frame(height: 28).background(Color(palette.card))
    }

    private func title(_ kind: Kind) -> String {
        switch kind {
        case .separate: return L10n.tr("Copy separately")
        case .shared: return L10n.tr("Share with this Profile")
        case .automatic: return L10n.tr("Available in all Profiles")
        }
    }
}
