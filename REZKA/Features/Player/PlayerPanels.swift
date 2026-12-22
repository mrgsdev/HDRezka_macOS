import SwiftUI

/// One choice in a panel, such as a dub or a speed.
struct PanelOption: Identifiable {
    let id: String
    let title: String
    var detail: String?
    /// The detail is «★ Premium», in gold.
    var isPremium = false
    var isSelected = false
    var isEnabled = true
    /// The choice is on its way, such as a dub whose episodes are being looked up.
    var isBusy = false
    /// In the checkmark's place, for a row that does something rather than being chosen.
    var symbol: String?
    var help: String?
    let action: () -> Void
}

/// A column of a panel: its small heading and its choices.
struct PanelColumn: Identifiable {
    let id: String
    let title: LocalizedStringKey
    let options: [PanelOption]
    /// Shown in place of the choices when there are none, such as «Нет субтитров».
    var emptyText: LocalizedStringKey?
    var minWidth: CGFloat = 190
}

extension PlayerPanel {
    var title: LocalizedStringKey {
        switch self {
        case .audio: "Озвучка и субтитры"
        case .subtitles: "Вид субтитров"
        case .settings: "Качество и скорость"
        }
    }

    @MainActor
    func columns(for controller: PlayerController, chrome: PlayerChrome) -> [PanelColumn] {
        switch self {
        case .audio:
            [dubs(controller), subtitles(controller, chrome)]
        case .subtitles:
            [subtitleSizes(), subtitleBackdrops(), subtitleShift(controller)]
        case .settings:
            [qualities(controller), speeds(controller)]
        }
    }

    @MainActor
    private func dubs(_ controller: PlayerController) -> PanelColumn {
        let current = controller.request.translator
        let options = controller.translators.map { translator in
            let lacksEpisode = controller.translatorsWithoutEpisode.contains(translator.id)
            // Without Premium a premium dub plays a teaser of a minute, then the window closes.
            let isLocked = translator.isPremium && !AuthSession.shared.isPremium && translator.id != current.id
            return PanelOption(
                id: "dub-\(translator.id)",
                title: translator.name,
                detail: lacksEpisode ? String(localized: "нет этой серии") : translator.isPremium ? "★ Premium" : nil,
                isPremium: translator.isPremium && !lacksEpisode,
                isSelected: translator.id == current.id,
                isEnabled: !lacksEpisode && !isLocked,
                isBusy: controller.pendingTranslator?.id == translator.id,
                help: isLocked ? String(localized: "Только для HDrezka Premium")
                    : lacksEpisode ? String(localized: "В этой озвучке нет серии, которая сейчас идёт") : nil
            ) {
                controller.switchTranslator(translator)
            }
        }
        return PanelColumn(id: "dubs", title: "Озвучка", options: options)
    }

    @MainActor
    private func subtitles(_ controller: PlayerController, _ chrome: PlayerChrome) -> PanelColumn {
        let tracks = controller.stream?.subtitles ?? []
        guard !tracks.isEmpty else {
            return PanelColumn(id: "subtitles", title: "Субтитры", options: [], emptyText: "Нет субтитров")
        }
        let off = PanelOption(id: "sub-off", title: String(localized: "Выключены"), isSelected: controller.subtitle == nil) {
            controller.selectSubtitle(nil)
        }
        let options = tracks.map { track in
            PanelOption(id: "sub-\(track.id)", title: track.label, isSelected: track == controller.subtitle) {
                controller.selectSubtitle(track)
            }
        }
        let look = PanelOption(id: "sub-look", title: String(localized: "Вид и сдвиг…"), symbol: "textformat.size") {
            chrome.open(.subtitles, for: controller, fromKeyboard: chrome.highlightFromKeyboard)
        }
        return PanelColumn(id: "subtitles", title: "Субтитры", options: [off] + options + [look])
    }

    @MainActor
    private func subtitleSizes() -> PanelColumn {
        let look = SubtitleLook.shared
        let options = SubtitleLook.Size.allCases.map { size in
            PanelOption(id: "sub-size-\(size.id)", title: size.title, isSelected: size == look.size) { look.size = size }
        }
        return PanelColumn(id: "subtitle-sizes", title: "Размер", options: options, minWidth: 150)
    }

    @MainActor
    private func subtitleBackdrops() -> PanelColumn {
        let look = SubtitleLook.shared
        let options = SubtitleLook.Backdrop.allCases.map { backdrop in
            PanelOption(id: "sub-backdrop-\(backdrop.id)", title: backdrop.title, isSelected: backdrop == look.backdrop) { look.backdrop = backdrop }
        }
        return PanelColumn(id: "subtitle-backdrops", title: "Фон", options: options, minWidth: 150)
    }

    /// How far the subtitles are moved is in the heading, so the rows stay put while they are pressed.
    @MainActor
    private func subtitleShift(_ controller: PlayerController) -> PanelColumn {
        let shift = controller.subtitleShift
        let step = SubtitleLook.number(SubtitleLook.shiftStep)
        let isEnabled = controller.canShiftSubtitles
        let help = isEnabled ? nil : String(localized: "Сначала включите субтитры")
        return PanelColumn(id: "subtitle-shift", title: SubtitleLook.shiftTitle(shift), options: [
            PanelOption(id: "sub-shift-none", title: String(localized: "Без сдвига"), isSelected: shift == 0, isEnabled: isEnabled, help: help) {
                controller.resetSubtitleShift(showsNotice: false)
            },
            PanelOption(id: "sub-shift-earlier", title: String(localized: "Раньше на \(step) с"), isEnabled: isEnabled, symbol: "minus", help: help) {
                controller.shiftSubtitles(by: -SubtitleLook.shiftStep, showsNotice: false)
            },
            PanelOption(id: "sub-shift-later", title: String(localized: "Позже на \(step) с"), isEnabled: isEnabled, symbol: "plus", help: help) {
                controller.shiftSubtitles(by: SubtitleLook.shiftStep, showsNotice: false)
            },
        ], minWidth: 210)
    }

    @MainActor
    private func qualities(_ controller: PlayerController) -> PanelColumn {
        let options = controller.sortedQualities.map { quality in
            let isLocked = controller.isLocked(quality)
            return PanelOption(
                id: "quality-\(quality.id)",
                title: quality.label,
                detail: quality.isPremium ? "★ Premium" : nil,
                isPremium: quality.isPremium,
                isSelected: quality == controller.quality,
                isEnabled: !isLocked,
                help: isLocked ? String(localized: "Только для HDrezka Premium") : nil
            ) {
                controller.switchQuality(quality)
            }
        }
        return PanelColumn(id: "qualities", title: "Качество", options: options)
    }

    @MainActor
    private func speeds(_ controller: PlayerController) -> PanelColumn {
        let options = PlayerController.speedOptions.map { rate in
            PanelOption(id: "speed-\(rate)", title: PlayerController.speedLabel(rate), isSelected: rate == controller.speed) {
                controller.setSpeed(rate)
            }
        }
        return PanelColumn(id: "speeds", title: "Скорость", options: options)
    }
}

extension PlayerChrome {
    /// Opened from the keyboard, the arrows start at what is chosen.
    func open(_ panel: PlayerPanel, for controller: PlayerController, fromKeyboard: Bool) {
        self.panel = panel
        guard fromKeyboard else { return }
        highlight = startingSpot(in: panel.columns(for: controller, chrome: self))
        highlightFromKeyboard = true
    }

    /// Where the arrows start in a panel just opened: the chosen row of its first column.
    func startingSpot(in columns: [PanelColumn]) -> PanelSpot {
        let row = columns.first?.options.firstIndex(where: \.isSelected) ?? 0
        return PanelSpot(column: 0, row: row)
    }

    /// ↑ ↓ move within a column past the rows that can't be chosen, ← → to the other column's chosen
    /// row, Return chooses, and so does Space after the arrows; Esc closes. Returns whether the key
    /// was used.
    func handlePanelKey(_ key: PlayerKey, columns: [PanelColumn]) -> Bool {
        guard !columns.isEmpty else { return false }
        if [.up, .down, .left, .right].contains(key) { highlightFromKeyboard = true }
        switch key {
        case .escape:
            panel = nil
            return true
        case .up, .down:
            guard let spot = highlight else {
                highlight = startingSpot(in: columns)
                return true
            }
            let options = columns[spot.column].options
            let step = key == .up ? -1 : 1
            var row = spot.row + step
            while options.indices.contains(row), !options[row].isEnabled { row += step }
            if options.indices.contains(row) { highlight = PanelSpot(column: spot.column, row: row) }
            return true
        case .left, .right:
            let current = highlight ?? startingSpot(in: columns)
            let column = current.column + (key == .left ? -1 : 1)
            guard columns.indices.contains(column), !columns[column].options.isEmpty else { return true }
            let options = columns[column].options
            highlight = PanelSpot(column: column, row: options.firstIndex(where: \.isSelected) ?? min(current.row, options.count - 1))
            return true
        case .enter, .space:
            guard key == .enter || highlightFromKeyboard,
                  let spot = highlight, columns.indices.contains(spot.column),
                  columns[spot.column].options.indices.contains(spot.row)
            else { return false }
            let option = columns[spot.column].options[spot.row]
            if option.isEnabled { option.action() }
            return true
        default:
            return false
        }
    }
}

/// The open panel over the controls: two columns side by side, a checkmark at what is chosen.
struct PlayerPanelView: View {
    let panel: PlayerPanel
    let controller: PlayerController
    let chrome: PlayerChrome
    let look: PlayerLook
    /// A row focused with full keyboard access takes Space and Return itself.
    var focus: FocusState<PlayerControl?>.Binding

    var body: some View {
        let columns = panel.columns(for: controller, chrome: chrome)
        HStack(alignment: .top, spacing: 17) {
            ForEach(Array(columns.enumerated()), id: \.element.id) { index, column in
                PanelColumnView(column: column, index: index, chrome: chrome, look: look, focus: focus)
                    // A hairline between the columns, as tall as the one it stands beside.
                    .overlay(alignment: .leading) {
                        if index > 0 {
                            Rectangle()
                                .fill(.white.opacity(0.1))
                                .frame(width: 1)
                                .padding(.vertical, 4)
                                .offset(x: -9)
                        }
                    }
            }
        }
        .fixedSize(horizontal: true, vertical: false)
        .padding(10)
        .playerPanelBackground(look)
        .environment(\.colorScheme, .dark)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(panel.title)
    }
}

private struct PanelColumnView: View {
    let column: PanelColumn
    let index: Int
    let chrome: PlayerChrome
    let look: PlayerLook
    var focus: FocusState<PlayerControl?>.Binding

    /// VoiceOver goes to what is chosen in the first column as the panel opens, rather than staying
    /// on the button that opened it.
    @AccessibilityFocusState private var voiceOverRow: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(column.title)
                .textCase(.uppercase)
                .font(.system(size: 11, weight: .semibold))
                .kerning(0.6)
                .foregroundStyle(.white.opacity(0.5))
                .padding(.horizontal, 10)
                .padding(.top, 4)
                .padding(.bottom, 2)
                .accessibilityAddTraits(.isHeader)
            if column.options.isEmpty, let empty = column.emptyText {
                Text(empty)
                    .font(.system(size: 13))
                    .foregroundStyle(.white.opacity(0.45))
                    .padding(.horizontal, 10)
                    .frame(height: 30)
            } else {
                // A long list of dubs scrolls; a short one takes only the room it needs.
                ViewThatFits(in: .vertical) {
                    rows(scrollTo: nil)
                    ScrollViewReader { proxy in
                        ScrollView {
                            rows(scrollTo: proxy)
                        }
                        .scrollIndicators(.automatic)
                        .onAppear {
                            if let selected = column.options.first(where: \.isSelected) { proxy.scrollTo(selected.id, anchor: .center) }
                        }
                    }
                }
            }
        }
        .frame(minWidth: column.minWidth, alignment: .leading)
    }

    private func rows(scrollTo proxy: ScrollViewProxy?) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            ForEach(Array(column.options.enumerated()), id: \.element.id) { row, option in
                let spot = PanelSpot(column: index, row: row)
                PanelRow(option: option, isHighlighted: chrome.highlight == spot, look: look) { hovering in
                    guard hovering, option.isEnabled else { return }
                    chrome.highlight = spot
                    chrome.highlightFromKeyboard = false
                }
                .focused(focus, equals: .panelOption)
                .id(option.id)
                .accessibilityFocused($voiceOverRow, equals: option.id)
            }
        }
        .onAppear {
            guard index == 0 else { return }
            voiceOverRow = column.options.first(where: \.isSelected)?.id
        }
        .onChange(of: chrome.highlight) { _, spot in
            guard let proxy, let spot, spot.column == index, column.options.indices.contains(spot.row) else { return }
            proxy.scrollTo(column.options[spot.row].id)
        }
    }
}

private struct PanelRow: View {
    let option: PanelOption
    let isHighlighted: Bool
    let look: PlayerLook
    let onHover: (Bool) -> Void

    var body: some View {
        Button(action: option.action) {
            HStack(spacing: 8) {
                ZStack {
                    if option.isBusy {
                        ProgressView().controlSize(.mini)
                    } else if let symbol = option.symbol {
                        Image(systemName: symbol)
                            .font(.system(size: 12, weight: .semibold))
                            .opacity(0.7)
                    } else {
                        Image(systemName: "checkmark")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(look.accent)
                            .opacity(option.isSelected ? 1 : 0)
                    }
                }
                .frame(width: 14)
                .accessibilityHidden(true)
                Text(verbatim: option.title)
                    .font(.system(size: 14, weight: option.isSelected ? .semibold : .regular))
                    .lineLimit(1)
                    .truncationMode(.tail)
                if let detail = option.detail {
                    Text(verbatim: detail)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(option.isPremium ? AnyShapeStyle(Brand.gold) : AnyShapeStyle(.white.opacity(0.45)))
                        .lineLimit(1)
                        .fixedSize()
                }
                Spacer(minLength: 0)
            }
            .foregroundStyle(.white.opacity(option.isEnabled ? 1 : 0.35))
            .padding(.horizontal, 10)
            .frame(height: 30)
            .frame(maxWidth: 300, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 8, style: look.cornerStyle).fill(.white.opacity(isHighlighted ? 0.12 : 0)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!option.isEnabled)
        .onHover(perform: onHover)
        .help(option.help ?? option.title)
        .accessibilityAddTraits(option.isSelected ? .isSelected : [])
        .accessibilityHint(option.help.map { Text(verbatim: $0) } ?? Text(verbatim: ""))
    }
}
