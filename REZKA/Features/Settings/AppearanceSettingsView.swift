import SwiftUI

/// Settings → Оформление: the theme and the interface language.
struct AppearanceSettingsView: View {
    @State private var appearance = AppearancePreference.current
    @State private var language = AppLanguage.current

    /// The language the app runs in; another choice takes a relaunch.
    private static let launchLanguage = AppLanguage.current

    var body: some View {
        Form {
            Section {
                Picker("Тема", selection: $appearance) {
                    ForEach(AppearancePreference.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .onChange(of: appearance) { _, value in AppearancePreference.current = value }
                Picker("Язык", selection: $language) {
                    ForEach(AppLanguage.allCases) { Text($0.title).tag($0) }
                }
                .onChange(of: language) { _, value in AppLanguage.current = value }
                if language != Self.launchLanguage {
                    HStack {
                        Text("Язык сменится после перезапуска.")
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button("Перезапустить") { try? AppRelaunch.relaunch() }
                    }
                }
            }
        }
        .formStyle(.grouped)
        // Room for the relaunch row too, so the window keeps its size when it shows.
        .frame(width: 560, height: 190)
    }
}
