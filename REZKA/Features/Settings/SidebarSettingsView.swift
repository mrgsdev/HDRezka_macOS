import SwiftUI

/// Settings → Боковое меню: the sidebar's items in their groups, to reorder and hide.
struct SidebarSettingsView: View {
    @State private var layout = SidebarLayout.shared

    var body: some View {
        Form {
            ForEach(SidebarGroup.allCases) { group in
                if let title = group.title {
                    Section(title) { SidebarGroupRows(group: group, style: .switches) }
                } else {
                    Section { SidebarGroupRows(group: group, style: .switches) }
                }
            }

            Section {
                Button("Вернуть как было") { layout.reset() }
                    .disabled(!layout.isCustomized)
            } footer: {
                Text(SidebarEditor.hint)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        // Every item and the button in view without scrolling.
        .frame(width: 560, height: 660)
    }
}
