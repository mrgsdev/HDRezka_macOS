import SwiftUI

struct SettingsView: View {
    @Environment(AuthSession.self) private var auth

    @State private var mirror = Mirror.current.absoluteString
    @State private var mirrorStatus: String?
    @State private var foundMirrors: [URL] = []
    @State private var isSearchingMirrors = false
    @State private var quality = QualityPreference.current
    @State private var confirmLogout = false
    @State private var cacheSize = URLCache.shared.currentDiskUsage

    static let mirrorHint = String(localized: "Напишите на mirror@hdrezka.org, чтобы узнать актуальное зеркало, и введите его сюда.")

    private static let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "—"
    private static let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "—"

    var body: some View {
        Form {
            Section("Аккаунт") {
                LabeledContent("Ник") {
                    if let name = auth.userName {
                        Text(name).textSelection(.enabled)
                    } else {
                        ProgressView()
                    }
                }
                LabeledContent("Подписка", value: auth.isPremium ? "HDrezka Premium" : String(localized: "Обычный аккаунт"))
                Button("Выйти из аккаунта", role: .destructive) { confirmLogout = true }
            }

            Section {
                TextField("Адрес", text: $mirror, prompt: Text("https://rezka.fi"))
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .onSubmit(applyMirror)
                Button("Применить зеркало", action: applyMirror)
                Button {
                    Task { await findMirrors() }
                } label: {
                    HStack {
                        Text("Найти рабочее зеркало")
                        if isSearchingMirrors {
                            Spacer()
                            ProgressView()
                        }
                    }
                }
                .disabled(isSearchingMirrors)
                ForEach(foundMirrors, id: \.self) { url in
                    LabeledContent(url.host() ?? url.absoluteString) {
                        if url == Mirror.current {
                            Text("Текущее").foregroundStyle(.secondary)
                        } else {
                            Button("Выбрать") { apply(url) }
                        }
                    }
                }
            } header: {
                Text("Зеркало сайта")
            } footer: {
                Text(mirrorStatus ?? String(localized: "\(Self.mirrorHint) Сессия перенесётся на новое зеркало."))
            }

            Section("Воспроизведение") {
                Picker("Качество по умолчанию", selection: $quality) {
                    ForEach(QualityPreference.options, id: \.self) { Text($0).tag($0) }
                }
                .onChange(of: quality) { _, value in QualityPreference.current = value }
            }

            Section {
                LabeledContent("Кэш", value: Int64(cacheSize).formatted(.byteCount(style: .file)))
                Button("Очистить кэш", action: clearCache)
                    .disabled(cacheSize == 0)
            } header: {
                Text("Хранилище")
            } footer: {
                Text("Постеры и страницы сайта, чтобы не скачивать их заново; не больше 400 МБ. Видео не сохраняется.")
            }

            Section {
                LabeledContent("Версия", value: "\(Self.version) (\(Self.build))")
                LabeledContent("Разработчик") {
                    Link("github.com/mrgsdev", destination: URL(string: "https://github.com/mrgsdev")!)
                }
            } header: {
                Text("О приложении")
            } footer: {
                Text("Неофициальный клиент HDrezka для iPad. Проект не связан с HDrezka и не хранит видео: всё, что вы смотрите, приходит с сайта.")
            }
        }
        .scrollContentBackground(.hidden)
        .screenBackground()
        .navigationTitle("Настройки")
        // The site may have renamed the account since; the last known name shows meanwhile.
        .task { await auth.refreshUserName() }
        .confirmationDialog("Выйти из аккаунта?", isPresented: $confirmLogout, titleVisibility: .visible) {
            Button("Выйти", role: .destructive) { Task { await auth.logout() } }
        }
    }

    /// Posters and pages load again from the site after this; the session and history stay.
    private func clearCache() {
        URLCache.shared.removeAllCachedResponses()
        PosterCache.removeAll()
        cacheSize = URLCache.shared.currentDiskUsage
    }

    private func applyMirror() {
        guard let url = Mirror.normalize(mirror) else {
            mirrorStatus = String(localized: "Некорректный адрес")
            return
        }
        apply(url)
    }

    private func apply(_ url: URL) {
        Mirror.current = url
        mirror = url.absoluteString
        mirrorStatus = String(localized: "Сохранено: \(url.host() ?? url.absoluteString)")
        auth.refresh()
    }

    private func findMirrors() async {
        isSearchingMirrors = true
        mirrorStatus = nil
        foundMirrors = await Mirror.findWorking()
        isSearchingMirrors = false

        if foundMirrors.isEmpty {
            mirrorStatus = String(localized: "Рабочих зеркал не нашли. \(Self.mirrorHint)")
        } else if foundMirrors.contains(Mirror.current) {
            mirrorStatus = String(localized: "Текущее зеркало работает. Можно выбрать и другое из найденных.")
        } else {
            mirrorStatus = String(localized: "Текущее зеркало не отвечает. Выберите одно из найденных.")
        }
    }
}
