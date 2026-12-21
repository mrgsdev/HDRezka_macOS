import SwiftUI

struct LoginView: View {
    @Environment(AuthSession.self) private var auth
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var email = ""
    @State private var password = ""
    @State private var mirror = Mirror.name(of: Mirror.current)
    @State private var isLoading = false
    /// Why the last sign-in failed, under the password.
    @State private var errorText: String?
    @State private var mirrorError: String?
    @FocusState private var focus: Field?
    @State private var showsPassword = false
    /// Where to write about a forgotten password, over the form.
    @State private var showsPasswordHelp = false
    /// The mirror is one line under the form until it has to be changed.
    @State private var isEditingMirror = false
    /// The fields the last attempt went wrong in, framed red until they are changed.
    @State private var invalid: Set<Field> = []
    /// Once per launch, before the form: the wordmark folding into the «Войти» button and a shutter that
    /// opens on the screen's photo and grows over the window. Not in «Эко» or «Минимум», nor with Reduce
    /// Motion on: five seconds and more of things in flight.
    @State private var showsIntro = !LoginView.introShown && !DesignVersion.isStill
        && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    /// Any of the photos to start with; the intro's shutter opens on the same one.
    @State private var backdrop = Int.random(in: 0..<Self.backdrops.count)

    private static let backdrops = ["LoginBackdrop3", "LoginBackdrop1", "LoginBackdrop2"]
    @MainActor private static var introShown = false

    private enum Field: Hashable {
        case email, password, mirror
    }

    var body: some View {
        GeometryReader { proxy in
            form(in: proxy.size.height)
                .frame(width: 340)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        // Gone while the window is over it, so no half of a line shows from under its edge, and out of
        // reach of the mouse, Tab and VoiceOver.
        .opacity(showsPasswordHelp ? 0 : 1)
        .disabled(showsPasswordHelp)
        .accessibilityHidden(showsPasswordHelp)
        .overlay {
            if showsPasswordHelp {
                Color.black.opacity(0.35)
                    .ignoresSafeArea()
                    .onTapGesture(perform: closePasswordHelp)
                    .accessibilityHidden(true)
                    .transition(.opacity)
                PasswordHelp(close: closePasswordHelp)
                    .transition(reduceMotion || DesignVersion.isStill ? .opacity : .opacity.combined(with: .scale(scale: 0.96)))
            }
        }
        .animation(.easeOut(duration: 0.18), value: showsPasswordHelp)
        .background { Backdrop(name: Self.backdrops[backdrop]) }
        .overlay {
            if showsIntro {
                LoginIntro(still: Self.backdrops[backdrop]) {
                    withAnimation(.easeOut(duration: 0.8)) { showsIntro = false }
                    focusFirstField()
                }
                .transition(.opacity)
            }
        }
        .onAppear {
            Self.introShown = true
            if !showsIntro { focusFirstField() }
        }
        // A changed field is no longer the wrong one.
        .onChange(of: email) { clearSignInError() }
        .onChange(of: password) { clearSignInError() }
        .onChange(of: mirror) {
            mirror = Mirror.droppingHTTPS(mirror)
            invalid.remove(.mirror)
            mirrorError = nil
        }
        // The photos are dark whatever the app's theme, and run up under the title bar.
        .environment(\.colorScheme, .dark)
        .toolbar(removing: .title)
        .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
        // Another photo every so often, crossfading.
        .task {
            while !Task.isCancelled {
                // «Эко» and «Минимум» keep one photo: no timer waking the app to change it.
                guard !DesignVersion.isStill else { return }
                try? await Task.sleep(for: .seconds(12))
                guard !Task.isCancelled else { return }
                withAnimation(.easeInOut(duration: 1.6)) { backdrop = (backdrop + 1) % Self.backdrops.count }
            }
        }
    }

    // MARK: Form

    private func form(in height: CGFloat) -> some View {
        VStack(spacing: 0) {
            // In the middle of the window, and at one height: an error under the fields moves only what
            // is below it. In a low window the space gives way first.
            Spacer(minLength: 0)
                .frame(maxHeight: max(height / 2 - 196, 0))

            Image("Logo")
                .resizable()
                .scaledToFit()
                .frame(width: 220)
                .unfold(0, shown: !showsIntro)

            Text("Войдите в свой аккаунт HDrezka, чтобы смотреть фильмы и сериалы на Mac.")
                .font(.body)
                .foregroundStyle(.white.opacity(0.7))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(width: 300)
                .padding(.top, 16)
                .unfold(1, shown: !showsIntro)

            credentials
                .padding(.top, 28)
                .unfold(2, shown: !showsIntro)

            if let errorText {
                FormError(text: errorText)
                    .padding(.top, 12)
            }

            signInButton
                .padding(.top, 12)
                .unfold(3, shown: !showsIntro)

            forgotPassword
                .padding(.top, 14)
                .unfold(4, shown: !showsIntro)

            mirrorLine
                .padding(.top, 36)
                .unfold(5, shown: !showsIntro)

            Spacer(minLength: 0)
        }
        .padding(.bottom, 16)
        .animation(.easeOut(duration: 0.2), value: errorText)
        .animation(.easeOut(duration: 0.2), value: mirrorError)
        .animation(.easeOut(duration: 0.2), value: isEditingMirror)
    }

    /// The email and the password in one box, as they are given together and turned down together.
    private var credentials: some View {
        VStack(spacing: 0) {
            LoginField(label: "Email", isFocused: focus == .email, isInvalid: invalid.contains(.email), edges: .top) {
                focus = .email
            } field: {
                TextField("Email", text: $email, prompt: Text(verbatim: "name@example.com").foregroundStyle(.white.opacity(0.28)))
                    .textContentType(.username)
                    .autocorrectionDisabled()
                    .focused($focus, equals: .email)
                    .onSubmit { focus = .password }
            }
            LoginField(label: "Пароль", isFocused: focus == .password, isInvalid: invalid.contains(.password), edges: .bottom) {
                focus = .password
            } field: {
                HStack(spacing: 6) {
                    Group {
                        if showsPassword {
                            TextField("Пароль", text: $password, prompt: Text(verbatim: ""))
                        } else {
                            SecureField("Пароль", text: $password, prompt: Text(verbatim: ""))
                        }
                    }
                    .textContentType(.password)
                    .autocorrectionDisabled()
                    .focused($focus, equals: .password)
                    .onSubmit { Task { await signIn() } }
                    PasswordReveal(isShown: showsPassword, toggle: togglePassword)
                }
            }
        }
    }

    private var signInButton: some View {
        Button {
            Task { await signIn() }
        } label: {
            HStack(spacing: 9) {
                if isLoading {
                    ProgressView()
                        .controlSize(.small)
                        .environment(\.colorScheme, .light)
                }
                Text(isLoading ? "Входим…" : "Войти")
            }
        }
        .buttonStyle(LoginButtonStyle(isBusy: isLoading))
        .keyboardShortcut(.defaultAction)
        .disabled(isLoading || email.isEmpty || password.isEmpty)
    }

    /// HDrezka restores passwords by mail: the address to write to.
    private var forgotPassword: some View {
        QuietLink(title: "Забыли пароль?") { showsPasswordHelp = true }
    }

    /// Which address of the site the app goes to: a line with «Изменить», or the field to change it in.
    @ViewBuilder
    private var mirrorLine: some View {
        if isEditingMirror {
            VStack(alignment: .leading, spacing: 0) {
                LoginField(label: "Зеркало сайта", isFocused: focus == .mirror, isInvalid: invalid.contains(.mirror)) {
                    focus = .mirror
                } field: {
                    HStack(alignment: .firstTextBaseline, spacing: 0) {
                        // Only the site's name is typed: this stands before it, unless another scheme does.
                        if !mirror.contains("://") {
                            Text(verbatim: "https://")
                                .foregroundStyle(.white.opacity(0.45))
                                .accessibilityHidden(true)
                        }
                        TextField("Зеркало сайта", text: $mirror, prompt: Text(verbatim: "rezka.fi").foregroundStyle(.white.opacity(0.28)))
                            .autocorrectionDisabled()
                            .focused($focus, equals: .mirror)
                            .onSubmit(finishMirror)
                        Spacer(minLength: 12)
                        QuietLink(title: "Готово", action: finishMirror)
                    }
                }
                if let mirrorError {
                    FormError(text: mirrorError)
                        .padding(.top, 10)
                }
                Text(GeneralSettingsView.mirrorHint)
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.5))
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 10)
            }
            .transition(.opacity)
        } else {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("Зеркало сайта")
                    .foregroundStyle(.white.opacity(0.5))
                Text(verbatim: mirror)
                    .foregroundStyle(.white.opacity(0.85))
                    .lineLimit(1)
                    .truncationMode(.middle)
                QuietLink(title: "Изменить", action: editMirror)
                    .padding(.leading, 6)
            }
            .font(.system(size: 12))
            .transition(.opacity)
        }
    }

    // MARK: Actions

    /// The email, or the password when the email is filled in already.
    private func focusFirstField() {
        Task { focus = email.isEmpty ? .email : .password }
    }

    private func closePasswordHelp() {
        showsPasswordHelp = false
        // The fields give the cursor up while they are out of reach.
        focusFirstField()
    }

    /// Shows or hides the password, keeping the cursor in it if it was there.
    private func togglePassword() {
        let wasFocused = focus == .password
        showsPassword.toggle()
        // The field is swapped for another, which has to be focused anew.
        if wasFocused {
            focus = nil
            Task { focus = .password }
        }
    }

    private func clearSignInError() {
        guard errorText != nil || !invalid.isDisjoint(with: [.email, .password]) else { return }
        invalid.subtract([.email, .password])
        errorText = nil
    }

    private func editMirror() {
        isEditingMirror = true
        // The field is there only after this.
        Task { focus = .mirror }
    }

    private func finishMirror() {
        guard applyMirror() else { return }
        isEditingMirror = false
        focusFirstField()
    }

    /// Returns whether the address can be used; if not, says so under its field.
    @discardableResult
    private func applyMirror() -> Bool {
        if let url = Mirror.normalize(mirror) {
            Mirror.current = url
            mirror = Mirror.name(of: url)
            mirrorError = nil
            invalid.remove(.mirror)
            auth.refresh()
            return true
        }
        let message = String(localized: "Некорректный адрес зеркала")
        mirrorError = message
        invalid.insert(.mirror)
        AccessibilityNotification.Announcement(message).post()
        return false
    }

    private func signIn() async {
        guard !isLoading, !email.isEmpty, !password.isEmpty else { return }
        // What the last attempt said is about the last attempt.
        clearSignInError()
        // The password goes to the address in the field or nowhere, not to the mirror from before.
        guard applyMirror() else {
            editMirror()
            return
        }
        isLoading = true
        errorText = nil
        do {
            try await auth.login(email: email.trimmingCharacters(in: .whitespaces), password: password)
            password = ""
        } catch {
            errorText = error.localizedDescription
            if case RezkaError.site = error {
                // The site turned the email and password down: back to the password to try again.
                invalid.formUnion([.email, .password])
                focus = .password
            } else {
                // It didn't answer at all, as a blocked mirror doesn't: the address is at hand to change.
                isEditingMirror = true
            }
            AccessibilityNotification.Announcement(error.localizedDescription).post()
        }
        isLoading = false
    }
}

/// A photo filling the window behind the form, darkened enough for the form to read over it:
/// most of all in the middle, where the form stands.
private struct Backdrop: View {
    let name: String

    var body: some View {
        // Over a color, which is the window's size whatever the photo's shape: the photo on its own came
        // out a little short of the window in some.
        Color.black
            .overlay {
                Image(name)
                    .resizable()
                    .scaledToFill()
                    .id(name)
                    .transition(.opacity)
            }
            .clipped()
            .overlay(Color.black.opacity(0.45))
            .overlay(
                RadialGradient(
                    colors: [.black.opacity(0.55), .black.opacity(0)],
                    center: .center, startRadius: 0, endRadius: 520
                )
            )
            .ignoresSafeArea()
    }
}

// MARK: Controls

enum LoginControl {
    /// The corner of the fields and of the button, the intro's too.
    static let corner: CGFloat = 8
    /// Red that reads on the dark photos.
    static let error = Color(red: 1, green: 0.42, blue: 0.4)
}

/// One of the form's fields: its name small at the top of the box, the text under it. The whole box
/// takes the click; the one with the cursor gets a white edge, and one that was turned down a red one.
private struct LoginField<Field: View>: View {
    let label: LocalizedStringKey
    let isFocused: Bool
    let isInvalid: Bool
    /// Which of the box's edges are rounded: the first and the last of a column share the inner one.
    var edges: Edge.Set = .vertical
    let focus: () -> Void
    @ViewBuilder let field: Field

    @State private var isHovered = false
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(label)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(isInvalid ? LoginControl.error : .white.opacity(isFocused ? 0.75 : 0.5))
                // The field carries the same name.
                .accessibilityHidden(true)
            field
                .textFieldStyle(.plain)
                .font(.system(size: 14))
                .frame(height: 18)
        }
        .padding(.horizontal, 12)
        .frame(height: 48)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            // Dark glass, so the text reads over whatever part of the photo is behind it. «Эко» and
            // «Минимум» have no blur anywhere: just the dark.
            ZStack {
                if !DesignVersion.isStill { shape.fill(.ultraThinMaterial) }
                shape.fill(.black.opacity(DesignVersion.isStill ? 0.6 : 0.3))
                shape.fill(.white.opacity(isFocused ? 0.08 : isHovered ? 0.05 : 0))
            }
            .contentShape(Rectangle())
            .onTapGesture(perform: focus)
        }
        .overlay {
            shape
                .strokeBorder(edge, lineWidth: isFocused || isInvalid ? 1.5 : 1)
                .allowsHitTesting(false)
        }
        // Its edge over the neighbour's where the two boxes meet.
        .zIndex(isFocused ? 2 : isInvalid ? 1 : 0)
        .padding(.top, edges == .bottom ? -1 : 0)
        .onHover { isHovered = $0 }
        .animation(.easeOut(duration: 0.15), value: isFocused)
        .animation(.easeOut(duration: 0.15), value: isHovered)
        .animation(.easeOut(duration: 0.2), value: isInvalid)
    }

    private var shape: UnevenRoundedRectangle {
        let top = edges.contains(.top) ? LoginControl.corner : 0, bottom = edges.contains(.bottom) ? LoginControl.corner : 0
        return UnevenRoundedRectangle(topLeadingRadius: top, bottomLeadingRadius: bottom, bottomTrailingRadius: bottom, topTrailingRadius: top, style: .continuous)
    }

    private var edge: Color {
        if isInvalid { return LoginControl.error }
        if isFocused { return .white }
        return .white.opacity(contrast == .increased ? 0.6 : 0.22)
    }
}

/// «Войти»: a solid block in the wordmark's pink, the one bright thing on the screen; white in
/// «Версия 1» and the designs laid out like it, as theirs has always been. It lights up under the
/// pointer, and is a dim outline until there is something to send.
private struct LoginButtonStyle: ButtonStyle {
    /// Signing in: it can't be pressed, but it is not idle either.
    let isBusy: Bool

    func makeBody(configuration: Configuration) -> some View {
        Appearance(configuration: configuration, isBusy: isBusy)
    }

    private struct Appearance: View {
        let configuration: Configuration
        let isBusy: Bool
        @Environment(\.isEnabled) private var isEnabled
        @State private var isHovered = false

        var body: some View {
            let shape = RoundedRectangle(cornerRadius: LoginControl.corner, style: .continuous)
            let isLit = isEnabled || isBusy
            configuration.label
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(isLit ? Color(white: 0.07) : .white.opacity(0.5))
                .frame(maxWidth: .infinity)
                .frame(height: 40)
                .background(isLit ? (isHovered && isEnabled || DesignVersion.isClassicLayout ? .white : Brand.pink) : .white.opacity(0.1), in: shape)
                .overlay(shape.strokeBorder(.white.opacity(isLit ? 0 : 0.14)))
                .contentShape(shape)
                .scaleEffect(configuration.isPressed ? 0.985 : 1)
                .opacity(configuration.isPressed ? 0.85 : 1)
                .onHover { isHovered = $0 }
                .animation(.easeOut(duration: 0.1), value: configuration.isPressed)
                .animation(.easeOut(duration: 0.15), value: isHovered)
                .animation(.easeOut(duration: 0.25), value: isLit)
        }
    }
}

/// A small window over the form: the address HDrezka restores passwords from, and a button to copy it.
/// Return copies, Esc or a click beside it closes.
private struct PasswordHelp: View {
    let close: () -> Void

    @State private var isCopied = false
    private static let address = "pswd@hdrezka.org"

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text("Забыли пароль?")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(.white)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 12)
                CloseButton(action: close)
            }
            Text("Напишите на эту почту, чтобы восстановить пароль.")
                .font(.system(size: 13))
                .foregroundStyle(.white.opacity(0.7))
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 6)
            Text(verbatim: Self.address)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(.white)
                .textSelection(.enabled)
                .padding(.horizontal, 12)
                .frame(maxWidth: .infinity, minHeight: 40, alignment: .leading)
                .background(.white.opacity(0.06), in: box)
                .overlay(box.strokeBorder(.white.opacity(0.16)))
                .padding(.top, 18)
            Button(action: copy) {
                HStack(spacing: 7) {
                    Image(systemName: isCopied ? "checkmark" : "doc.on.doc")
                        .font(.system(size: 12, weight: .semibold))
                        .contentTransition(.symbolEffect(.replace))
                    Text(isCopied ? "Скопировано" : "Скопировать")
                }
            }
            .buttonStyle(LoginButtonStyle(isBusy: false))
            .keyboardShortcut(.defaultAction)
            .padding(.top, 10)
        }
        .padding(20)
        .frame(width: 340)
        .background(Color(white: 0.1), in: card)
        .overlay(card.strokeBorder(.white.opacity(0.14)))
        .shadow(color: .black.opacity(0.5), radius: 30, y: 12)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        // «Скопировано» for a moment, and the button is ready again.
        .task(id: isCopied) {
            guard isCopied else { return }
            try? await Task.sleep(for: .seconds(2))
            if !Task.isCancelled { isCopied = false }
        }
    }

    private var box: RoundedRectangle { RoundedRectangle(cornerRadius: LoginControl.corner, style: .continuous) }
    private var card: RoundedRectangle { RoundedRectangle(cornerRadius: 14, style: .continuous) }

    private func copy() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(Self.address, forType: .string)
        isCopied = true
        AccessibilityNotification.Announcement(String(localized: "Скопировано")).post()
    }
}

private struct CloseButton: View {
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark")
                .font(.system(size: 11, weight: .bold))
                .frame(width: 22, height: 22)
                .background(.white.opacity(isHovered ? 0.12 : 0), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(.white.opacity(isHovered ? 0.95 : 0.55))
        .onHover { isHovered = $0 }
        .keyboardShortcut(.cancelAction)
        .help("Закрыть")
        .accessibilityLabel("Закрыть")
    }
}

/// The eye at the end of the password field, showing what was typed so a slip can be seen.
private struct PasswordReveal: View {
    let isShown: Bool
    let toggle: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: toggle) {
            Image(systemName: isShown ? "eye.slash" : "eye")
                .font(.system(size: 13, weight: .medium))
                .frame(width: 22, height: 22)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(.white.opacity(isHovered ? 0.95 : 0.55))
        .onHover { isHovered = $0 }
        .help(isShown ? "Скрыть пароль" : "Показать пароль")
        .accessibilityLabel(isShown ? "Скрыть пароль" : "Показать пароль")
    }
}

/// A link in small grey text that brightens and underlines under the pointer.
private struct QuietLink: View {
    let title: LocalizedStringKey
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12, weight: .medium))
                .underline(isHovered)
                .foregroundStyle(.white.opacity(isHovered ? 1 : 0.75))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .animation(.easeOut(duration: 0.15), value: isHovered)
    }
}

/// What went wrong, under the field it is about, with a sign so it doesn't rest on the red alone.
private struct FormError: View {
    let text: String

    var body: some View {
        Label {
            Text(text)
        } icon: {
            Image(systemName: "exclamationmark.circle.fill")
        }
        .font(.system(size: 12))
        .foregroundStyle(LoginControl.error)
        .frame(maxWidth: .infinity, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
        .transition(.opacity.combined(with: .offset(y: -4)))
    }
}

private extension View {
    /// Hidden while the intro plays, then rising into place a beat after the part above it, so the
    /// form opens top to bottom.
    func unfold(_ order: Int, shown: Bool) -> some View {
        opacity(shown ? 1 : 0)
            .offset(y: shown ? 0 : 14)
            .animation(.smooth(duration: 0.55).delay(0.1 + 0.06 * Double(order)), value: shown)
    }
}
