import SwiftUI
import UniformTypeIdentifiers

/// "Настроить боковое меню…": every item with a checkbox, hidden ones too, so they can come back.
/// Rows are dragged to reorder, within their group as in the sidebar. Settings has the same rows.
struct SidebarEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State private var layout = SidebarLayout.shared

    static let hint = String(localized: "Перетащите раздел, чтобы поменять порядок. Скрытый раздел останется в меню «Разделы» и откроется по горячей клавише.")

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Боковое меню")
                    .font(.title2.bold())
                Text(Self.hint)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding([.horizontal, .top], 20)
            .padding(.bottom, 12)

            List {
                ForEach(SidebarGroup.allCases) { group in
                    if let title = group.title {
                        Section(title) { SidebarGroupRows(group: group) }
                    } else {
                        Section { SidebarGroupRows(group: group) }
                    }
                }
            }
            .listStyle(.inset)

            Divider()
            HStack {
                Button("Вернуть как было") { layout.reset() }
                    .disabled(!layout.isCustomized)
                Spacer()
                Button("Готово") { dismiss() }
                    .keyboardShortcut(.defaultAction)
            }
            .padding(16)
        }
        // Tall enough for every item without scrolling.
        .frame(width: 400, height: 620)
    }
}

/// One group's items with a way to hide each; dragging a row reorders the group.
struct SidebarGroupRows: View {
    enum Style {
        /// Checkbox first, like Finder's sidebar settings: for the sheet.
        case checkboxes
        /// Switch last, like the other rows of Settings.
        case switches
    }

    let group: SidebarGroup
    var style = Style.checkboxes
    @State private var layout = SidebarLayout.shared

    var body: some View {
        let items = layout.items(in: group, includingHidden: true)
        switch style {
        case .checkboxes:
            ForEach(items, id: \.self) { row($0) }
                .onMove { layout.move(in: group, from: $0, to: $1, includingHidden: true) }
        case .switches:
            // A Form ignores `onMove`, so these rows are dragged by hand.
            ForEach(items, id: \.self) { item in
                row(item)
                    .contentShape(Rectangle())
                    .onDrag {
                        SidebarDrag.item = item
                        let provider = NSItemProvider()
                        provider.registerDataRepresentation(forTypeIdentifier: UTType.sidebarItem.identifier, visibility: .ownProcess) { completion in
                            completion(Data(item.title.utf8), nil)
                            return nil
                        }
                        return provider
                    }
                    .onDrop(of: [.sidebarItem], delegate: RowDrop(target: item, group: group))
            }
        }
    }

    @ViewBuilder
    private func row(_ item: SidebarItem) -> some View {
        switch style {
        case .checkboxes:
            HStack(spacing: 10) {
                // Only the checkbox is disabled for the last item showing, so the row still drags.
                Toggle(item.title, isOn: isShown(item))
                    .labelsHidden()
                    .disabled(!layout.canHide(item))
                label(item)
                Spacer()
                handle
            }
            .padding(.vertical, 2)
            .help(lastItemHint(item))
        case .switches:
            // The Form lays the switch out itself, as in the other rows of Settings. A switch with its
            // label hidden instead is one VoiceOver cannot flip.
            Toggle(isOn: isShown(item)) {
                HStack(spacing: 10) {
                    handle
                    label(item)
                }
            }
            .disabled(!layout.canHide(item))
            .help(lastItemHint(item))
        }
    }

    private func isShown(_ item: SidebarItem) -> Binding<Bool> {
        Binding(
            get: { !layout.isHidden(item) },
            set: { layout.setHidden(item, !$0) }
        )
    }

    private func lastItemHint(_ item: SidebarItem) -> String {
        layout.canHide(item) ? "" : String(localized: "Хотя бы один раздел должен остаться в боковом меню")
    }

    private func label(_ item: SidebarItem) -> some View {
        Label(item.title, systemImage: item.systemImage)
            .foregroundStyle(layout.isHidden(item) ? .secondary : .primary)
    }

    private var handle: some View {
        Image(systemName: "line.3.horizontal")
            .foregroundStyle(.tertiary)
    }
}

extension UTType {
    /// A row dragged in Settings. The app's own type, so text dragged in from elsewhere is not taken for one.
    static let sidebarItem = UTType(exportedAs: "com.mrgsdev.hdrezkamac.sidebar-item")
}

/// The row being dragged in Settings, whatever its group. Every drag there sets it before it starts,
/// so one dropped outside the rows leaves nothing that a later drag could pick up.
@MainActor
private enum SidebarDrag {
    static var item: SidebarItem?
}

/// Moves the dragged row into the place of the row under the pointer, as it passes over it.
@MainActor
private struct RowDrop: DropDelegate {
    let target: SidebarItem
    let group: SidebarGroup

    /// Items move only within their own group, as in the sidebar.
    func validateDrop(info: DropInfo) -> Bool {
        SidebarDrag.item?.group == group
    }

    func dropEntered(info: DropInfo) {
        let layout = SidebarLayout.shared
        let items = layout.items(in: group, includingHidden: true)
        guard let dragged = SidebarDrag.item, dragged != target,
              let from = items.firstIndex(of: dragged),
              let to = items.firstIndex(of: target) else { return }
        withAnimation {
            layout.move(in: group, from: [from], to: to > from ? to + 1 : to, includingHidden: true)
        }
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        DropProposal(operation: validateDrop(info: info) ? .move : .forbidden)
    }

    func performDrop(info: DropInfo) -> Bool {
        SidebarDrag.item = nil
        return true
    }
}
