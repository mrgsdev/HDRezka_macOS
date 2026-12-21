import SwiftUI

struct LoginView: View {
    @Environment(AuthSession.self) private var auth
    @Environment(\.openURL) private var openURL

    @State private var email = ""
    @State private var password = ""
    @State private var mirror = Mirror.name(of: Mirror.current)
    @State private var isLoading = false
    /// Why the last sign-in failed, under the password.
    @State private var errorText: String?
    @State private var mirrorError: String?
    @FocusState private var focus: Field?
    @State private var showsPassword = false
    /// The fields the last attempt went wrong in, framed red until they are changed.
    @State private var invalid: Set<Field> = []
    /// Once per launch, before the form: the wordmark folding into a pill and a shutter that opens
    /// on the screen's photo and grows over the window. Not in «Эко» or «Минимум», nor with Reduce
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
        // The wordmark and the line under it in the middle, the form on one left edge below, and
        // nothing drawn round anything: the photo shows through.
        VStack(alignment: .leading, spacing: 0) {
            Image("Logo")
                .resizable()
                .scaledToFit()
                .frame(width: 220)
                .frame(maxWidth: .infinity)
                .unfold(0, shown: !showsIntro)

            Text("Войдите в свой аккаунт HDrezka, чтобы смотреть фильмы и сериалы на Mac.")
                .font(.body)
                .foregroundStyle(.white.opacity(0.6))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity)
                .padding(.top, 18)
                .unfold(1, shown: !showsIntro)

            VStack(alignment: .leading, spacing: 22) {
                LoginField(
                    label: "Email",
                    isFocused: focus == .email,
                    isInvalid: invalid.contains(.email),
                    order: 2, shown: !showsIntro
                ) {
                    focus = .email
                } field: {
                    TextField("Email", text: $email, prompt: Text(verbatim: "name@example.com"))
                        .textContentType(.username)
                        .autocorrectionDisabled()
                        .focused($focus, equals: .email)
                        .onSubmit { focus = .password }
                }
                LoginField(
                    label: "Пароль",
                    isFocused: focus == .password,
                    isInvalid: invalid.contains(.password),
                    accessory: AnyView(forgotPassword),
                    order: 3, shown: !showsIntro
                ) {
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
            .padding(.top, 40)

            if let errorText {
                FormError(text: errorText)
                    .padding(.top, 12)
            }

            Group {
                if DesignVersion.isClassicLayout {
                    signInButton.buttonStyle(ClassicLoginButtonStyle())
                } else {
                    signInButton.buttonStyle(PrimaryLoginButtonStyle())
                }
            }
            .keyboardShortcut(.defaultAction)
            .disabled(isLoading || email.isEmpty || password.isEmpty)
            .unfold(4, shown: !showsIntro)
            .padding(.top, 28)

            LoginField(
                label: "Зеркало сайта",
                isFocused: focus == .mirror,
                isInvalid: invalid.contains(.mirror),
                isSmall: true,
                order: 5, shown: !showsIntro
            ) {
                focus = .mirror
            } field: {
                HStack(alignment: .firstTextBaseline, spacing: 0) {
                    // Only the site's name is typed: this stands before it, unless another scheme does.
                    if !mirror.contains("://") {
                        Text(verbatim: "https://")
                            .foregroundStyle(.white.opacity(0.45))
                            .accessibilityHidden(true)
                    }
                    TextField("Зеркало сайта", text: $mirror, prompt: Text(verbatim: "rezka.fi"))
                        .autocorrectionDisabled()
                        .focused($focus, equals: .mirror)
                        .onSubmit { applyMirror() }
                }
            }
            .padding(.top, 56)

            if let mirrorError {
                FormError(text: mirrorError)
                    .padding(.top, 8)
            }

            Text(GeneralSettingsView.mirrorHint)
                .font(.caption)
                .foregroundStyle(.white.opacity(0.4))
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 8)
                .unfold(6, shown: !showsIntro)
        }
        .animation(.easeOut(duration: 0.2), value: errorText)
        .animation(.easeOut(duration: 0.2), value: mirrorError)
        .frame(width: 300)
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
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
                withAnimation(.easeInOut(duration: 1.6)) { backdrop = (backdrop + 1) % Self.backdrops.count }
            }
        }
    }

    private var signInButton: some View {
        Button {
            Task { await signIn() }
        } label: {
            HStack(spacing: 10) {
                if DesignVersion.isClassicLayout {
                    if isLoading {
                        // Dark on the white button.
                        ProgressView().controlSize(.small).environment(\.colorScheme, .light)
                    }
                    Text(isLoading ? "Входим…" : "Войти")
                } else {
                    Text(isLoading ? "Входим…" : "Войти")
                    // The arrow gives way to the spinner while signing in.
                    if isLoading {
                        SpinnerRing(size: 14, lineWidth: 2, track: Brand.rose.opacity(0.25), tint: Brand.rose)
                    } else {
                        Image(systemName: "arrow.right")
                    }
                }
            }
        }
    }

    /// HDrezka restores passwords by mail: a new message to its address.
    private var forgotPassword: some View {
        QuietLink(title: "Забыли пароль?") {
            openURL(URL(string: "mailto:pswd@hdrezka.org")!)
        }
        .help("Написать на pswd@hdrezka.org")
        .accessibilityHint("Написать на pswd@hdrezka.org")
    }

    /// The email, or the password when the email is filled in already.
    private func focusFirstField() {
        Task { focus = email.isEmpty ? .email : .password }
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
            focus = .mirror
            return
        }
        isLoading = true
        errorText = nil
        do {
            try await auth.login(email: email.trimmingCharacters(in: .whitespaces), password: password)
            password = ""
        } catch {
            errorText = error.localizedDescription
            // The site turned the email and password down, rather than not answering: back to the
            // password to try again.
            if case RezkaError.site = error {
                invalid.formUnion([.email, .password])
                focus = .password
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

/// The «Версия 1» button: a low rectangle with its corners just rounded.
private enum LoginControl {
    static let height: CGFloat = 34
    static let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
    /// Red that reads on the dark photos.
    static let error = Color(red: 1, green: 0.42, blue: 0.4)
}

/// One of the form's fields with nothing round it: its name above in small capitals, the text, and a
/// hairline under it. The line brightens under the pointer and, while the field has the cursor,
/// thickens and turns the app's rose with the name; it is red, the name too, while what is in the
/// field was turned down. A click anywhere over the field puts the cursor in it.
private struct LoginField<Field: View>: View {
    let label: LocalizedStringKey
    let isFocused: Bool
    let isInvalid: Bool
    /// At the end of the name's line, such as a link.
    var accessory: AnyView?
    /// For the mirror, below the form: smaller text.
    var isSmall = false
    let order: Int
    let shown: Bool
    let focus: () -> Void
    @ViewBuilder let field: Field

    @State private var isHovered = false
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        VStack(alignment: .leading, spacing: isSmall ? 2 : 4) {
            HStack(alignment: .firstTextBaseline) {
                Text(label)
                    .font(.caption.weight(.semibold))
                    .tracking(1.2)
                    .textCase(.uppercase)
                    .foregroundStyle(tint ?? .white.opacity(0.5))
                    // The field carries the same name.
                    .accessibilityHidden(true)
                if let accessory {
                    Spacer(minLength: 8)
                    accessory
                }
            }
            field
                .textFieldStyle(.plain)
                .font(.system(size: isSmall ? 13 : 17))
                .frame(height: isSmall ? 26 : 32)
        }
        .padding(.bottom, 4)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(tint ?? .white.opacity(rest))
                .frame(height: isFocused || isInvalid ? 2 : 1)
                .allowsHitTesting(false)
        }
        .background {
            Color.clear
                .contentShape(Rectangle())
                .onTapGesture(perform: focus)
        }
        .onHover { isHovered = $0 }
        .animation(.easeOut(duration: 0.15), value: isFocused)
        .animation(.easeOut(duration: 0.15), value: isHovered)
        .animation(.easeOut(duration: 0.2), value: isInvalid)
        .unfold(order, shown: shown)
    }

    /// The name and the line, while the field has the cursor or was turned down.
    private var tint: Color? {
        if isInvalid { return LoginControl.error }
        if isFocused { return Brand.rose }
        return nil
    }

    /// The line at rest: about three times as bright as the photo round it, the least an edge needs to
    /// be made out; brighter under the pointer and with Increase Contrast on.
    private var rest: Double {
        let high = contrast == .increased
        return isHovered ? (high ? 0.75 : 0.55) : (high ? 0.55 : 0.34)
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
                .frame(width: 24, height: 24)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(.white.opacity(isHovered ? 0.9 : 0.55))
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
                .font(.caption)
                .underline(isHovered)
                .foregroundStyle(.white.opacity(isHovered ? 0.85 : 0.5))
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
        .font(.callout)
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
            .blur(radius: shown ? 0 : 8)
            .offset(y: shown ? 0 : 16)
            .animation(Motion.reveal.delay(0.2 + 0.09 * Double(order)), value: shown)
    }
}

/// The form's button with nothing round it: «Войти» and an arrow in the app's rose, brightening under
/// the pointer; grey while it can't be pressed.
private struct PrimaryLoginButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        Appearance(configuration: configuration)
    }

    private struct Appearance: View {
        let configuration: Configuration
        @Environment(\.isEnabled) private var isEnabled
        @State private var isHovered = false

        var body: some View {
            configuration.label
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(isEnabled ? Brand.rose : .white.opacity(0.3))
                .brightness(isHovered && isEnabled ? 0.12 : 0)
                .frame(height: 32)
                .contentShape(Rectangle())
                .onHover { isHovered = $0 }
                .opacity(configuration.isPressed ? 0.6 : 1)
                .animation(.easeOut(duration: 0.15), value: isHovered)
                .animation(.easeOut(duration: 0.1), value: configuration.isPressed)
                .animation(.easeOut(duration: 0.25), value: isEnabled)
        }
    }
}

// MARK: - Версия 1

/// The form's button: white, giving off a soft white glow, which it loses while it can't be pressed.
private struct ClassicLoginButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.semibold))
            .foregroundStyle(.black.opacity(isEnabled ? 1 : 0.55))
            .frame(maxWidth: .infinity)
            // The fields' height, so the form reads as one column.
            .frame(height: LoginControl.height)
            .background {
                LoginControl.shape
                    .fill(.white.opacity(isEnabled ? 1 : 0.4))
                    .shadow(color: .white.opacity(isEnabled ? 0.45 : 0), radius: 14)
                    .shadow(color: .white.opacity(isEnabled ? 0.2 : 0), radius: 40)
            }
            .contentShape(LoginControl.shape)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .brightness(configuration.isPressed ? -0.06 : 0)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
            .animation(.easeOut(duration: 0.25), value: isEnabled)
    }
}
