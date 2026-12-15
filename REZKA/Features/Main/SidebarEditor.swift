import SwiftUI

/// "Настроить боковое меню…": every item with a checkbox, hidden ones too, so they can come back.
/// Rows are dragged to reorder, within their group as in the sidebar.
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

/// One group's items with checkboxes; dragging a row reorders the group.
struct SidebarGroupRows: View {
    let group: SidebarGroup
    @State private var layout = SidebarLayout.shared

    var body: some View {
        ForEach(layout.items(in: group, includingHidden: true), id: \.self) { row($0) }
            .onMove { layout.move(in: group, from: $0, to: $1, includingHidden: true) }
    }

    private func row(_ item: SidebarItem) -> some View {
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
