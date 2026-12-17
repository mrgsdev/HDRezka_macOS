import AppKit
import SwiftUI

/// Settings → О приложении: the version and updates, the author and how to write to them, the licenses.
struct AboutSettingsView: View {
    @Environment(\.openWindow) private var openWindow

    private static let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "—"
    private static let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "—"

    var body: some View {
        Form {
            Section {
                HStack(spacing: 14) {
                    Image(nsImage: NSApp.applicationIconImage)
                        .resizable()
                        .frame(width: 64, height: 64)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(verbatim: "REZKA")
                            .font(.title2.weight(.bold))
                        Text("Неофициальный клиент HDrezka для Mac. Проект не связан с HDrezka.")
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(.vertical, 4)
                .accessibilityElement(children: .combine)

                LabeledContent("Версия", value: "\(Self.version) (\(Self.build))")
                Button("Проверить обновления…") {
                    openWindow(id: "update")
                    Task { await Updater.shared.checkNow() }
                }
                Button("Другие версии…") { openWindow(id: "versions") }
                    .help("Вернуться к прошлой версии или поставить другую")
            }

            Section {
                LabeledContent("Разработчик") {
                    Link("github.com/mrgsdev", destination: URL(string: "https://github.com/mrgsdev")!)
                }
                LabeledContent {
                    Button {
                        AuthorContact.open()
                    } label: {
                        Label("Написать в Telegram", systemImage: "paperplane.fill")
                    }
                    .help(AuthorContact.telegram.absoluteString)
                } label: {
                    Text("Связаться с автором")
                    Text("По любому вопросу: ошибка, идея или просьба")
                }
            }

            Section {
                Button("Отказ от ответственности и лицензии…") { openWindow(id: "legal") }
            }
        }
        .formStyle(.grouped)
        .frame(width: 560, height: 440)
    }
}
