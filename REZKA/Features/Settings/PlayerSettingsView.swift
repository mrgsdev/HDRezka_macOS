import SwiftUI

/// Settings → Плеер: the app's own player or the system's, and how videos play in either.
struct PlayerSettingsView: View {
    @State private var style = PlayerStyle.current
    @State private var quality = QualityPreference.current
    @AppStorage(VideoFormat.key) private var format = VideoFormat.mp4
    @AppStorage(FrozenVideoRecovery.key) private var recoversFrozenVideo = false
    @State private var subtitles = SubtitleLook.shared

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
                Text("Выбор действует со следующего видео, открытый плеер останется как есть. Прогресс, озвучка, меню «Воспроизведение» и горячие клавиши работают в обоих.")
                    .foregroundStyle(.secondary)
            }

            Section {
                Picker("Качество по умолчанию", selection: $quality) {
                    ForEach(QualityPreference.options, id: \.self) { Text(LocalizedStringKey($0)).tag($0) }
                }
                .onChange(of: quality) { _, value in QualityPreference.current = value }
                Picker("Формат видео", selection: $format) {
                    ForEach(VideoFormat.allCases) { Text(verbatim: $0.title).tag($0) }
                }
            } header: {
                Text("Воспроизведение")
            } footer: {
                Text("HLS загружает видео короткими частями. Если оно не откроется или зависнет, плеер сам включит MP4. Выбор действует со следующего видео.")
                    .foregroundStyle(.secondary)
            }

            Section {
                Toggle("Восстанавливать застывшее видео", isOn: $recoversFrozenVideo)
            } footer: {
                Text("Бывает, сервер не отдаёт часть видео: картинка застывает, а звук идёт дальше. Тогда плеер сам загрузит это место заново, в том же окне, со скоростью, озвучкой и субтитрами.")
                    .foregroundStyle(.secondary)
            }

            Section {
                SubtitleText(text: String(localized: "Так выглядят субтитры"), fontSize: 18)
                    .frame(maxWidth: .infinity)
                    .frame(height: 68)
                    // A bright picture, where they are hardest to read.
                    .background(LinearGradient(colors: [Color(red: 0.55, green: 0.7, blue: 0.82), Color(red: 0.93, green: 0.85, blue: 0.7)], startPoint: .top, endPoint: .bottom),
                                in: RoundedRectangle(cornerRadius: 8))
                Picker("Размер", selection: $subtitles.size) {
                    ForEach(SubtitleLook.Size.allCases) { Text(verbatim: $0.title).tag($0) }
                }
                Picker("Фон", selection: $subtitles.backdrop) {
                    ForEach(SubtitleLook.Backdrop.allCases) { Text(verbatim: $0.title).tag($0) }
                }
            } header: {
                Text("Субтитры")
            } footer: {
                Text("Если субтитры спешат или отстают, сдвиньте их в самом плеере: кнопкой субтитров или клавишами ⌥⌘← и ⌥⌘→. Сдвиг запомнится для этого фильма или сериала.")
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(width: 560, height: 660)
        // The quality may have changed in a player since the tab was last open.
        .onAppear { quality = QualityPreference.current }
    }
}
