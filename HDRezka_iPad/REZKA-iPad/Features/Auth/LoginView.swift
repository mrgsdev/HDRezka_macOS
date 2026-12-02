import SwiftUI

struct LoginView: View {
    @Environment(AuthSession.self) private var auth

    @State private var email = ""
    @State private var password = ""
    @State private var mirror = Mirror.current.absoluteString
    @State private var isLoading = false
    @State private var errorText: String?
    @State private var backdrop = Int.random(in: 0..<LoginView.backdrops.count)
    @FocusState private var focus: Field?

    private enum Field {
        case email, password, mirror
    }

    private static let backdrops = ["LoginBackdrop1", "LoginBackdrop2", "LoginBackdrop3"]

    var body: some View {
        GeometryReader { proxy in
            ScrollView {
                // In the middle of the screen; scrolls once the keyboard leaves it too little room.
                form
                    .frame(width: 340)
                    .padding(32)
                    .frame(maxWidth: .infinity, minHeight: proxy.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollDismissesKeyboard(.interactively)
        }
        .background { Backdrop(name: Self.backdrops[backdrop]) }
        // Another photo every so often, crossfading.
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(12))
                withAnimation(.easeInOut(duration: 1.6)) { backdrop = (backdrop + 1) % Self.backdrops.count }
            }
        }
    }

    private var form: some View {
        VStack(spacing: 0) {
            Image("Logo")
                .resizable()
                .scaledToFit()
                .frame(width: 220)

            Text("Войдите в свой аккаунт HDrezka, чтобы смотреть фильмы и сериалы на iPad.")
                .font(.body)
                .foregroundStyle(.white.opacity(0.6))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 18)

            VStack(spacing: 12) {
                TextField("Email", text: $email)
                    .textContentType(.username)
                    .keyboardType(.emailAddress)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.next)
                    .focused($focus, equals: .email)
                    .onSubmit { focus = .password }
                    .loginField()
                SecureField("Пароль", text: $password)
                    .textContentType(.password)
                    .submitLabel(.go)
                    .focused($focus, equals: .password)
                    .onSubmit { Task { await signIn() } }
                    .loginField()

                Button {
                    Task { await signIn() }
                } label: {
                    HStack(spacing: 10) {
                        if isLoading {
                            // Dark on the white button.
                            ProgressView().tint(.black)
                        }
                        Text(isLoading ? "Входим…" : "Войти")
                    }
                }
                .buttonStyle(PrimaryLoginButtonStyle())
                .disabled(isLoading || email.isEmpty || password.isEmpty)
                .padding(.top, 10)

                if let errorText {
                    Text(errorText)
                        .font(.callout)
                        .foregroundStyle(.red)
                        .multilineTextAlignment(.center)
                }
            }
            .padding(.top, 36)

            HStack(spacing: 12) {
                line
                Text("Зеркало сайта").font(.caption).foregroundStyle(.white.opacity(0.45))
                line
            }
            .padding(.top, 36)

            TextField("https://rezka.fi", text: $mirror)
                .keyboardType(.URL)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.done)
                .focused($focus, equals: .mirror)
                .onSubmit(applyMirror)
                .loginField()
                .padding(.top, 14)

            Text(SettingsView.mirrorHint)
                .font(.caption)
                .foregroundStyle(.white.opacity(0.45))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 14)
        }
    }

    private var line: some View {
        Rectangle().fill(.white.opacity(0.12)).frame(height: 1)
    }

    private func applyMirror() {
        if let url = Mirror.normalize(mirror) {
            Mirror.current = url
            mirror = url.absoluteString
            errorText = nil
            auth.refresh()
        } else {
            errorText = String(localized: "Некорректный адрес зеркала")
        }
    }

    private func signIn() async {
        guard !isLoading, !email.isEmpty, !password.isEmpty else { return }
        applyMirror()
        focus = nil
        isLoading = true
        errorText = nil
        do {
            try await auth.login(email: email.trimmingCharacters(in: .whitespaces), password: password)
            password = ""
        } catch {
            errorText = error.localizedDescription
        }
        isLoading = false
    }
}

/// A photo filling the screen behind the form, darkened enough for the form to read over it:
/// most of all in the middle, where the form stands.
private struct Backdrop: View {
    let name: String

    var body: some View {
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

private extension View {
    /// A dark, borderless field like the rest of the form.
    func loginField() -> some View {
        textFieldStyle(.plain)
            .font(.body)
            .padding(.horizontal, 18)
            .frame(height: 46)
            .background(.black.opacity(0.5), in: Capsule())
            .overlay(Capsule().strokeBorder(.white.opacity(0.12)))
    }
}

/// The form's button: a white pill giving off a soft white glow, which it loses while it can't be pressed.
private struct PrimaryLoginButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.title3.weight(.semibold))
            .foregroundStyle(.black.opacity(isEnabled ? 1 : 0.55))
            .frame(maxWidth: .infinity)
            // The fields' height, so the form reads as one column.
            .frame(height: 46)
            .background {
                Capsule()
                    .fill(.white.opacity(isEnabled ? 1 : 0.4))
                    .shadow(color: .white.opacity(isEnabled ? 0.45 : 0), radius: 14)
                    .shadow(color: .white.opacity(isEnabled ? 0.2 : 0), radius: 40)
            }
            .contentShape(Capsule())
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .brightness(configuration.isPressed ? -0.06 : 0)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
            .animation(.easeOut(duration: 0.25), value: isEnabled)
    }
}
