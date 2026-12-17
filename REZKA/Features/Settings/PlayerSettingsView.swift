import SwiftUI

/// Settings → Плеер: the app's own player or the system's, and how videos play in either.
struct PlayerSettingsView: View {
    @State private var style = PlayerStyle.current
    @State private var quality = QualityPreference.current
    @AppStorage(FrozenVideoRecovery.key) private var recoversFrozenVideo = false

    var body: some View {
        Form {
            Section {
                Picker("Плеер", selection: $style) {
                    ForEach(PlayerStyle.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .onChange(of: style) { _, value in
                    PlayerStyle.current = value
                    // The way back to the system player is found: the note about it has nothing to add.
                    PlayerIntro.markDone()
                }

                VStack(alignment: .leading, spacing: 6) {
                    ForEach(style.highlights, id: \.self) { point in
                        HStack(alignment: .firstTextBaseline, spacing: 7) {
                            Text(verbatim: "•")
                            Text(point)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } footer: {
                Text("Выбор действует со следующего видео, открытые окна плеера останутся как есть. Прогресс, озвучка, меню «Воспроизведение» и горячие клавиши работают в обоих.")
                    .foregroundStyle(.secondary)
            }

            Section {
                Picker("Качество по умолчанию", selection: $quality) {
                    ForEach(QualityPreference.options, id: \.self) { Text(LocalizedStringKey($0)).tag($0) }
                }
                .onChange(of: quality) { _, value in QualityPreference.current = value }
                Toggle("Восстанавливать застывшее видео", isOn: $recoversFrozenVideo)
            } header: {
                Text("Воспроизведение")
            } footer: {
                Text("Бывает, сервер не отдаёт часть видео: картинка застывает, а звук идёт дальше. Тогда плеер сам загрузит это место заново, в том же окне, со скоростью, озвучкой и субтитрами.")
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(width: 560, height: 460)
        // The quality may have changed in a player since the tab was last open.
        .onAppear { quality = QualityPreference.current }
    }
}
