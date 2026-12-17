import SwiftUI

/// Writing reviews under titles, from Settings → Основные, off until turned on: a field to write in,
/// «Ответить» under reviews, «Изменить» and «Удалить» under the account's own. The site holds most
/// reviews for its moderators before anyone sees them. Its rules are shown once, before the first
/// review, and have to be accepted, as on the site.
enum CommentWriting {
    static let key = "commentWriting"
    static let rulesKey = "commentRulesAccepted"
}

// MARK: - Composer

/// The field for a review of the title, a reply under the review it answers, or a new text for one of
/// the account's own. Until the site's rules are accepted, a click in it shows them instead.
struct CommentComposer: View {
    enum Mode: Hashable {
        case new
        /// A reply to the review with this id.
        case reply(String)
        /// A new text for the account's own review with this id.
        case edit(String)
    }

    let model: DetailsModel
    let mode: Mode
    /// The review answered or changed; nil for a review of the title.
    var comment: Comment?
    /// The reply was sent, the change saved, or either given up.
    var onClose: (() -> Void)?

    @AppStorage(CommentWriting.rulesKey) private var rulesAccepted = false
    @State private var text = ""
    @State private var selection: TextSelection?
    @State private var showsRules = false
    @State private var isSending = false
    /// The text being changed, as the site gave it; nil until it comes, or if the site refused it.
    @State private var original: String?
    @State private var isLoadingOriginal = false
    @FocusState private var isFocused: Bool

    private var trimmed: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var isEditing: Bool { if case .edit = mode { true } else { false } }
    /// The field can't be used: the text to change hasn't come, or the site wouldn't give it.
    private var isBlocked: Bool { isEditing && original == nil }

    private var canSend: Bool {
        rulesAccepted && !isSending && !isBlocked && !trimmed.isEmpty
            && (!isEditing || trimmed != original?.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if mode != .new {
                header
            }

            HStack(spacing: 6) {
                format("bold", label: "Жирный", open: "[b]", close: "[/b]")
                format("italic", label: "Курсив", open: "[i]", close: "[/i]")
                format("underline", label: "Подчёркнутый", open: "[u]", close: "[/u]")
                format("strikethrough", label: "Зачёркнутый", open: "[s]", close: "[/s]")
                Button {
                    wrap("[spoiler]", "[/spoiler]")
                } label: {
                    Text(verbatim: "SPOILER!")
                        .font(.system(size: 11, weight: .heavy))
                }
                .help("Спрятать текст под спойлер")
                .accessibilityLabel("Спойлер")
                Spacer()
                Button("Правила отзывов") { showsRules = true }
                    .linkStyleKeepingPalette()
                    .font(.callout)
            }
            .controlSize(.small)
            .disabled(isBlocked)

            field

            HStack(spacing: 12) {
                if let notice = model.commentNotice, notice.place == (mode == .new ? nil : mode) {
                    Label(notice.text, systemImage: notice.isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                        .font(.callout)
                        .foregroundStyle(notice.isError ? AnyShapeStyle(.orange) : AnyShapeStyle(.secondary))
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
                sendButton
            }
        }
        .padding(DesignVersion.isClassicLayout ? 14 : 16)
        .frame(maxWidth: 900, alignment: .leading)
        .modifier(ComposerBackground())
        .sheet(isPresented: $showsRules) {
            CommentRulesSheet(isAccepted: rulesAccepted) {
                rulesAccepted = true
                showsRules = false
                isFocused = true
            } onClose: {
                showsRules = false
            }
            .ecoStill()
        }
        // Reached with Tab before the rules were accepted: the rules come first here too.
        .onChange(of: isFocused) { _, focused in
            guard focused, !rulesAccepted else { return }
            isFocused = false
            showsRules = true
        }
        .task {
            if isEditing, let comment {
                isLoadingOriginal = true
                if let current = await model.textForEditing(comment) {
                    original = current
                    text = current
                }
                isLoadingOriginal = false
            }
            if mode != .new, rulesAccepted, !isBlocked { isFocused = true }
        }
    }

    private var header: some View {
        HStack(spacing: 6) {
            Image(systemName: isEditing ? "pencil" : "arrowshape.turn.up.left.fill")
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            if isEditing {
                Text("Изменить отзыв")
                    .font(.callout.weight(.medium))
            } else {
                Text("Ответ для \(comment?.author ?? "")")
                    .font(.callout.weight(.medium))
            }
            if isLoadingOriginal {
                ProgressView().controlSize(.small)
            }
            Spacer()
            Button {
                onClose?()
            } label: {
                Image(systemName: "xmark")
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .keyboardShortcut(.cancelAction)
            .help(isEditing ? "Не менять" : "Не отвечать")
            .accessibilityLabel(isEditing ? "Не менять" : "Не отвечать")
        }
    }

    private var field: some View {
        TextEditor(text: $text, selection: $selection)
            .focused($isFocused)
            .font(.system(size: 13.5))
            .scrollContentBackground(.hidden)
            .padding(8)
            .frame(minHeight: 76, maxHeight: 220)
            .fixedSize(horizontal: false, vertical: true)
            .background(Brand.panel, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Brand.stroke))
            .overlay(alignment: .topLeading) {
                if text.isEmpty, let placeholder {
                    Text(placeholder)
                        .font(.system(size: 13.5))
                        .foregroundStyle(.tertiary)
                        .padding(.horizontal, 13)
                        .padding(.vertical, 8)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
            // Until the rules are accepted, a click shows them rather than starting to type.
            .overlay {
                if !rulesAccepted {
                    Color.clear
                        .contentShape(Rectangle())
                        .onTapGesture { showsRules = true }
                }
            }
            .disabled(isBlocked)
            .accessibilityLabel(mode == .new ? "Отзыв" : isEditing ? "Текст отзыва" : "Ответ")
    }

    private var placeholder: LocalizedStringKey? {
        switch mode {
        case .new: "Написать отзыв…"
        case .reply: "Написать ответ…"
        case .edit: isLoadingOriginal ? "Загрузка…" : nil
        }
    }

    @ViewBuilder
    private var sendButton: some View {
        let button = Button {
            send()
        } label: {
            HStack(spacing: 7) {
                if isSending {
                    ProgressView().controlSize(.small)
                } else {
                    Image(systemName: isEditing ? "checkmark" : "paperplane.fill")
                }
                Text(isEditing ? "Сохранить" : "Отправить")
            }
        }
        .keyboardShortcut(.return, modifiers: .command)
        .disabled(!canSend)
        .help(isEditing ? "Сохранить (⌘↩)" : "Отправить (⌘↩). Отзыв появится после проверки модераторами сайта")

        if DesignVersion.isClassicLayout {
            button.buttonStyle(.borderedProminent)
        } else {
            button.buttonStyle(PrimaryButtonStyle(height: 32))
        }
    }

    private func format(_ symbol: String, label: LocalizedStringKey, open: String, close: String) -> some View {
        Button {
            wrap(open, close)
        } label: {
            Image(systemName: symbol)
        }
        .help(label)
        .accessibilityLabel(label)
    }

    /// Puts the site's tags round the selected text, or at the cursor with nothing selected.
    private func wrap(_ open: String, _ close: String) {
        guard rulesAccepted else { return showsRules = true }
        if case let .selection(range)? = selection?.indices,
           range.lowerBound >= text.startIndex, range.upperBound <= text.endIndex {
            let start = text.distance(from: text.startIndex, to: range.lowerBound)
            let inner = String(text[range])
            text.replaceSubrange(range, with: open + inner + close)
            // An empty selection is the cursor: it goes between the tags; otherwise after them.
            let offset = inner.isEmpty ? start + open.count : start + open.count + inner.count + close.count
            selection = TextSelection(insertionPoint: text.index(text.startIndex, offsetBy: offset))
        } else {
            text += open + close
            selection = TextSelection(insertionPoint: text.index(text.endIndex, offsetBy: -close.count))
        }
        isFocused = true
    }

    private func send() {
        let message = trimmed
        guard canSend else { return }
        isSending = true
        Task {
            let done: Bool
            if isEditing, let comment {
                done = await model.saveComment(comment, text: message)
            } else {
                done = await model.sendComment(message, replyTo: comment)
            }
            isSending = false
            guard done else { return }
            text = ""
            onClose?()
        }
    }
}

/// «Кинозал»'s card under the composer; a flat panel in the other designs.
private struct ComposerBackground: ViewModifier {
    func body(content: Content) -> some View {
        if DesignVersion.isClassicLayout {
            content.background(Brand.panel, in: RoundedRectangle(cornerRadius: 12))
        } else {
            content.surface(cornerRadius: Radius.panel)
        }
    }
}

// MARK: - Under a review

/// «Ответить» under a review, «Изменить» and «Удалить» under the account's own, while writing is on.
struct CommentActions: View {
    var isDeleting = false
    let reply: () -> Void
    var edit: (() -> Void)?
    var delete: (() -> Void)?

    var body: some View {
        HStack(spacing: 16) {
            Button(action: reply) {
                Label("Ответить", systemImage: "arrowshape.turn.up.left")
            }
            if let edit {
                Button(action: edit) {
                    Label("Изменить", systemImage: "pencil")
                }
            }
            if let delete {
                Button(action: delete) {
                    HStack(spacing: 5) {
                        if isDeleting {
                            ProgressView().controlSize(.mini)
                        } else {
                            Image(systemName: "trash")
                        }
                        Text("Удалить")
                    }
                }
                .disabled(isDeleting)
            }
        }
        .buttonStyle(.plain)
        .font(.callout)
        .foregroundStyle(.secondary)
        .labelStyle(.titleAndIcon)
    }
}

// MARK: - Rules

/// The site's rules for reviews, word for word, shown before the first review until accepted.
struct CommentRulesSheet: View {
    /// Shown again from «Правила отзывов» after they were accepted: only a button to close.
    let isAccepted: Bool
    let onAccept: () -> Void
    let onClose: () -> Void

    private static let rules: [LocalizedStringKey] = [
        "разжигание межнациональной розни или действий, направленных на возбуждение национальной, расовой вражды, унижение национального достоинства, а также высказывания об исключительности, превосходстве либо неполноценности пользователей по признаку их отношения к национальной принадлежности или политических взглядов;",
        "оскорбление других участников сайта, включая администрацию сайта (и даже самого себя);",
        "мат, в любом его виде (имеется ввиду сокращения, вырезание букв: звездочки, точки и тому подобное);",
        "раскрытие важных сюжетных линий - спойлеры (подобный текст берется под `[spoiler][/spoiler]` соответствующей кнопкой **SPOILER!**, которая находится над полем ввода комментария);",
        "оставлять односоставные фразы, не имеющие смысловой нагрузки;",
        "любые вопросы, связанные с датой выхода новых серий к произведению либо датой выхода самого произведения при наличии такой информации на странице с произведением;",
        "любые ссылки на сторонние ресурсы;",
        "упоминание каких либо сторонних ресурсов;",
        "любые проблемы личного характера, связанные с воспроизведением либо отображением (для этого есть соответствующая кнопка под плеером).",
    ]

    /// «Постоянная ссылка» to the rules on the mirror in use.
    private var permalink: AttributedString {
        var link = AttributedString(localized: "Постоянная ссылка")
        link.link = RezkaClient.shared.url("comments-rules.html")
        return link + AttributedString(localized: " на данные правила от 11 апреля 2016 года")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Внимание!")
                .font(.title.weight(.semibold))
                .accessibilityAddTraits(.isHeader)
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    Text("В отзывах (или комментариях) категорически **ЗАПРЕЩЕНО**:")
                    ForEach(Array(Self.rules.enumerated()), id: \.offset) { _, rule in
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text(verbatim: "•")
                                .foregroundStyle(.secondary)
                                .accessibilityHidden(true)
                            Text(rule)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    Text(permalink)
                        .foregroundStyle(.secondary)
                        .padding(.top, 6)
                }
                .font(.system(size: 13.5))
                .lineSpacing(2)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            HStack {
                Spacer()
                if isAccepted {
                    Button("Закрыть", action: onClose)
                        .keyboardShortcut(.defaultAction)
                } else {
                    Button("Отмена", role: .cancel, action: onClose)
                        .keyboardShortcut(.cancelAction)
                    Button("Принимаю данные правила", action: onAccept)
                        .keyboardShortcut(.defaultAction)
                        .buttonStyle(.borderedProminent)
                }
            }
        }
        .padding(24)
        .frame(width: 620, height: 560)
    }
}
