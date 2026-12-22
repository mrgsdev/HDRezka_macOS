import SwiftUI

extension FocusedValues {
    /// The player window in front, for the Playback menu.
    @Entry var playerSession: PlayerSession?
}

/// «Воспроизведение» in the menu bar: everything the player's controls do, for the keyboard and
/// VoiceOver, acting on the player window in front. Greyed out while no player is in front.
struct PlayerCommands: Commands {
    @FocusedValue(\.playerSession) private var session

    var body: some Commands {
        CommandMenu("Воспроизведение") {
            let controller = session?.controller
            Button((controller?.isPlaying == true ? "Пауза" : "Воспроизвести") as LocalizedStringKey) { controller?.togglePlayPause() }
                .disabled(controller == nil)
            Button("Назад на 10 секунд") { controller?.seek(by: -10) }
                .disabled(controller == nil)
            Button("Вперёд на 10 секунд") { controller?.seek(by: 10) }
                .disabled(controller == nil)
            Button("Следующая серия") { controller?.playNext() }
                .keyboardShortcut("n", modifiers: [.command, .shift])
                .disabled(controller?.nextEpisode == nil)

            Divider()

            Menu("Озвучка") {
                ForEach(controller?.translators ?? []) { translator in
                    let isLocked = translator.isPremium && !AuthSession.shared.isPremium
                    Toggle(translator.isPremium ? translator.name + " · Premium" : translator.name, isOn: Binding(
                        get: { controller?.request.translator.id == translator.id },
                        set: { _ in controller?.switchTranslator(translator) }
                    ))
                    .disabled(controller?.translatorsWithoutEpisode.contains(translator.id) == true
                        || (isLocked && controller?.request.translator.id != translator.id))
                }
            }
            .disabled((controller?.translators.count ?? 0) < 2)
            Menu("Субтитры") {
                Toggle("Выключены", isOn: Binding(
                    get: { controller?.subtitle == nil },
                    set: { _ in controller?.selectSubtitle(nil) }
                ))
                ForEach(controller?.menuSubtitleTracks ?? []) { track in
                    Toggle(track.title, isOn: Binding(
                        get: { controller?.subtitle == track },
                        set: { _ in controller?.selectSubtitle(track) }
                    ))
                }
                Divider()
                SubtitleLookMenus(controller: controller, hasShortcuts: true)
            }
            .disabled(controller?.menuSubtitleTracks.isEmpty ?? true)
            Menu("Качество") {
                ForEach(controller?.sortedQualities ?? []) { quality in
                    Toggle(quality.isPremium ? quality.label + " · Premium" : quality.label, isOn: Binding(
                        get: { controller?.quality == quality },
                        set: { _ in controller?.switchQuality(quality) }
                    ))
                    .disabled(controller?.isLocked(quality) == true)
                }
            }
            .disabled(controller?.stream == nil)
            Menu("Скорость") {
                ForEach(PlayerController.speedOptions, id: \.self) { rate in
                    Toggle(PlayerController.speedLabel(rate), isOn: Binding(
                        get: { controller?.speed == rate },
                        set: { _ in controller?.setSpeed(rate) }
                    ))
                }
            }
            .disabled(controller == nil)

            Divider()

            Button("Громче") { controller?.changeVolume(by: 0.1) }
                .disabled(controller == nil)
            Button("Тише") { controller?.changeVolume(by: -0.1) }
                .disabled(controller == nil)
            Button((controller?.isMuted == true ? "Включить звук" : "Выключить звук") as LocalizedStringKey) { controller?.setMuted(!(controller?.isMuted ?? false)) }
                .disabled(controller == nil)

            Divider()

            Button("Изменить масштаб") { session?.toggleScale() }
                .disabled(session == nil)

            let pip = session?.pictureInPicture
            Button((pip?.isActive == true ? "Вернуть видео в окно" : "Картинка в картинке") as LocalizedStringKey) { pip?.toggle() }
                .disabled(pip == nil || (pip?.isPossible == false && pip?.isActive == false))
        }
    }
}
