import SwiftUI

struct HomeView: View {
    let model: HomeModel

    var body: some View {
        ScrollView(.vertical) {
            LazyVStack(alignment: .leading, spacing: DesignVersion.isClassicLayout ? 30 : Metrics.sectionSpacing - 16) {
                ForEach(model.shelves) { shelf in
                    if shelf.isContinue {
                        MediaRow(title: shelf.title, items: shelf.items) { item in
                            [CardAction(title: "Убрать из «Продолжить просмотр»", systemImage: "trash", isDestructive: true) {
                                Task { await model.removeFromContinue(item) }
                            }]
                        }
                    } else if shelf.isNewest {
                        MediaRow(items: shelf.items, keepsTitle: true) {
                            NewestTitle(model: model)
                        }
                    } else {
                        MediaRow(title: shelf.title, items: shelf.items)
                    }
                }
            }
            .padding(.vertical, DesignVersion.isClassicLayout ? 24 : 12)
        }
        .overlay {
            if model.shelves.isEmpty {
                if let error = model.error {
                    ErrorStateView(error: error) { await model.load() }
                } else if DesignVersion.isClassicLayout {
                    ProgressView()
                } else {
                    // The page's own shape while it loads, so the shelves arrive where they were promised.
                    SkeletonShelves()
                }
            } else if ParentalControl.shared.isOn, !model.shelves.contains(where: { $0.items.contains(where: ParentalControl.shared.allows) }) {
                KidModeEmptyView()
            }
        }
        .animation(DesignVersion.isClassicLayout ? nil : Motion.fade, value: model.shelves.isEmpty)
        .navigationTitle("Главная")
        .toolbar {
            ToolbarItem {
                Button {
                    Task { await model.load() }
                } label: {
                    Label("Обновить", systemImage: "arrow.clockwise")
                }
                .keyboardShortcut("r")
                .help("Обновить (⌘R)")
            }
        }
        .task { await model.loadIfNeeded() }
        .onReceive(NotificationCenter.default.publisher(for: .watchHistoryChanged)) { _ in
            Task { await model.refreshContinue() }
        }
        .alert("Не удалось убрать", isPresented: Binding(
            get: { model.removalError != nil },
            set: { if !$0 { model.removalError = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(model.removalError ?? "")
        }
    }
}

/// "Новые фильмы, сериалы, мультфильмы и аниме" as on the site: a word shows only that section,
/// the one shown is plain text, and "(все новинки)" brings the mix back.
private struct NewestTitle: View {
    let model: HomeModel

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            Text("Новые ")
            word(.films)
            Text(", ")
            word(.series)
            Text(", ")
            word(.cartoons)
            Text(" и ")
            word(.anime)
            if model.newestSection != .all {
                Button {
                    Task { await model.showNewest(.all) }
                } label: {
                    Text("(\(NewestSection.all.word))")
                        .underline(DesignVersion.isClassicLayout, pattern: .dot)
                        .foregroundStyle(Brand.rose)
                }
                .buttonStyle(.plain)
                .font(DesignVersion.isClassicLayout ? .title3 : .title3.weight(.medium))
                .padding(.leading, 10)
                .transition(.opacity)
            }
            if model.isLoadingNewest {
                SpinnerRing(size: 16, lineWidth: 2.5)
                    .padding(.leading, 10)
                    .transition(.opacity)
            }
        }
        .animation(Motion.fade, value: model.isLoadingNewest)
        .animation(Motion.fade, value: model.newestSection)
    }

    @ViewBuilder
    private func word(_ section: NewestSection) -> some View {
        if section == model.newestSection {
            Text(section.word)
                .foregroundStyle(.secondary)
        } else {
            NewestWord(word: section.word) {
                Task { await model.showNewest(section) }
            }
        }
    }
}

/// A section's name in the newest shelf's title: rose, underlined under the pointer like a link.
private struct NewestWord: View {
    let word: String
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            if DesignVersion.isClassicLayout {
                // The first design's dotted link, as on the site.
                Text(word)
                    .underline(pattern: .dot)
                    .foregroundStyle(Color.accentColor)
            } else {
                Text(word)
                    .foregroundStyle(Brand.rose)
                    .underline(isHovered, color: Brand.rose.opacity(0.6))
            }
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .help("Только \(word)")
    }
}
