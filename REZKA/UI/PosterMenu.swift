import SwiftUI

/// What a list of posters is, as far as their right-click menu cares.
enum PosterMenuPlace {
    case list
    /// "В ожидании" and "Анонсы": titles still to come out, which can be reminded of.
    case awaited
    /// A bookmark folder, whose posters have "Перенести в…" and "Убрать из…" of their own.
    case bookmarks
}

extension EnvironmentValues {
    @Entry var posterMenuPlace = PosterMenuPlace.list
}

extension View {
    /// The right-click menu of a title: bookmark it, be reminded of it, copy its link, then the entries
    /// only this list has, such as "Убрать из «Продолжить просмотр»".
    func posterMenu(_ item: MediaItem, actions: [CardAction] = []) -> some View {
        modifier(PosterMenuModifier(item: item, actions: actions))
    }

    /// The menu's alerts and the line saying what it did; once, over the window's pages.
    func posterMenuResults() -> some View {
        modifier(PosterMenuResults())
    }
}

private struct PosterMenuModifier: ViewModifier {
    let item: MediaItem
    let actions: [CardAction]

    @Environment(\.posterMenuPlace) private var place

    func body(content: Content) -> some View {
        content.contextMenu { PosterMenu(item: item, actions: actions, place: place) }
    }
}

private struct PosterMenu: View {
    let item: MediaItem
    let actions: [CardAction]
    let place: PosterMenuPlace

    private let model = PosterMenuModel.shared

    var body: some View {
        if place != .bookmarks {
            Menu {
                folders
            } label: {
                Label("В закладки", systemImage: "bookmark")
            }
        }
        if ReleaseReminders.shared.contains(item.path) {
            Button {
                model.stopReminding(item)
            } label: {
                Label("Не напоминать о выходе", systemImage: "bell.slash")
            }
        } else if place == .awaited {
            Button {
                Task { await model.remind(item) }
            } label: {
                Label("Напомнить о выходе", systemImage: "bell")
            }
        }
        Button {
            model.copyLink(item)
        } label: {
            Label("Скопировать ссылку", systemImage: "link")
        }
        if !actions.isEmpty {
            Divider()
            ForEach(actions) { action in
                Button(role: action.isDestructive ? .destructive : nil, action: action.perform) {
                    Label(action.title, systemImage: action.systemImage)
                }
            }
        }
    }

    @ViewBuilder
    private var folders: some View {
        if let folders = model.folders {
            ForEach(folders) { folder in
                Button {
                    Task { await model.add(item, to: folder) }
                } label: {
                    Text(verbatim: folder.name)
                }
            }
            if !folders.isEmpty { Divider() }
            Button {
                model.itemForNewFolder = item
            } label: {
                Label("Новая папка…", systemImage: "folder.badge.plus")
            }
        } else {
            Button("Загружаем папки…") {}
                .disabled(true)
                .onAppear { Task { await model.loadFoldersIfNeeded() } }
        }
    }
}

private struct PosterMenuResults: ViewModifier {
    @State private var model = PosterMenuModel.shared
    @State private var folderName = ""

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .bottom) {
                ZStack {
                    if let notice = model.notice {
                        NoticeLine(notice: notice)
                            .id(notice.id)
                            .onTapGesture { model.hideNotice() }
                            .transition(.opacity)
                    }
                }
                .animation(DesignVersion.isClassicLayout ? nil : Motion.fade, value: model.notice)
            }
            .onChange(of: model.itemForNewFolder) { folderName = "" }
            .alert("Новая папка закладок", isPresented: Binding(
                get: { model.itemForNewFolder != nil },
                set: { if !$0 { model.itemForNewFolder = nil } }
            ), presenting: model.itemForNewFolder) { item in
                TextField("Название", text: $folderName)
                Button("Создать и добавить") {
                    let name = folderName
                    Task { await model.add(item, toNewFolder: name) }
                }
                Button("Отмена", role: .cancel) {}
            }
            .alert("Не получилось", isPresented: Binding(
                get: { model.error != nil },
                set: { if !$0 { model.error = nil } }
            )) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(model.error ?? "")
            }
    }
}

private struct NoticeLine: View {
    let notice: PosterMenuModel.Notice

    var body: some View {
        Label {
            Text(verbatim: notice.text)
                .lineLimit(1)
        } icon: {
            Image(systemName: notice.systemImage)
                .foregroundStyle(Brand.rose)
        }
        .font(.system(size: 13, weight: .semibold))
        .padding(.horizontal, 18)
        .frame(height: 40)
        // «Эко» and «Минимум» show it on an opaque fill, with nothing blurred behind it.
        .background(DesignVersion.isStill ? AnyShapeStyle(Color(nsColor: .windowBackgroundColor)) : AnyShapeStyle(.regularMaterial), in: Capsule())
        .overlay(Capsule().strokeBorder(Brand.stroke))
        .shadowUnlessEco(color: .black.opacity(0.25), radius: 14, y: 5)
        .padding(.horizontal, 24)
        .padding(.bottom, 24)
    }
}
