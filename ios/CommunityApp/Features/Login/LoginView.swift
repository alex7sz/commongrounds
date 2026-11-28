import SwiftUI
import AuthenticationServices

struct LoginView: View {
    @Environment(AuthStore.self) private var auth
    @Environment(Store.self) private var store
    @Environment(\.colorScheme) private var colorScheme
    @State private var loading = false
    @State private var showEmail = false
    @State private var errorMessage: String?

    var body: some View {
        ZStack {
            Palette.cream.ignoresSafeArea()
            VStack(spacing: 0) {
                brand.padding(.top, 14)
                collage.padding(.horizontal, 20).padding(.top, 22)
                VStack(spacing: 8) {
                    Text("Find your people nearby.")
                        .font(.app(30, .bold)).tracking(-0.8).foregroundStyle(Palette.ink)
                        .multilineTextAlignment(.center)
                    Text("Join events, share things and help out in your neighborhood.")
                        .font(.app(16)).foregroundStyle(Palette.muted).multilineTextAlignment(.center)
                        .padding(.horizontal, 36)
                }
                .padding(.top, 28)
                Spacer(minLength: 16)
                VStack(spacing: 12) {
                    appleButton
                    emailButton
                    if let errorMessage {
                        Text(errorMessage).font(.app(13)).foregroundStyle(.red).multilineTextAlignment(.center)
                    }
                    Text("By continuing you agree to our Terms and Privacy Policy.")
                        .font(.app(12)).foregroundStyle(Palette.muted).multilineTextAlignment(.center)
                        .padding(.top, 4)
                }
                .padding(.horizontal, 20).padding(.bottom, 12)
            }
            if loading {
                Color.black.opacity(0.25).ignoresSafeArea()
                ProgressView().controlSize(.large).tint(Palette.primary)
                    .padding(28).background(Palette.surface, in: RoundedRectangle(cornerRadius: 20))
            }
        }
        .sheet(isPresented: $showEmail) {
            EmailAuthView { emailPreviewSignIn() }
        }
    }

    // MARK: Pieces

    private var brand: some View {
        HStack(spacing: 8) {
            Image("LogoMark").resizable().scaledToFit().frame(width: 30, height: 30)
            Text("common ground").font(.app(26, .bold)).tracking(-0.8).foregroundStyle(Palette.ink)
                .baselineOffset(1.5)
        }
    }

    private var collage: some View {
        HStack(spacing: 10) {
            VStack(spacing: 10) {
                tile("ev-cleanup-2", height: 170)
                tile("comm-freimann", height: 120)
            }
            VStack(spacing: 10) {
                tile("ev-sport-0", height: 118)
                tile("ev-garden-0", height: 172)
            }
        }
        .frame(height: 300)
    }

    private func tile(_ name: String, height: CGFloat) -> some View {
        Color.clear
            .frame(height: height)
            .overlay { Image(name).resizable().scaledToFill() }
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    /// The real Sign in with Apple flow (the identity token is exchanged with the backend by `AuthStore`).
    private var appleButton: some View {
        SignInWithAppleButton(.continue) { request in
            request.requestedScopes = [.fullName]
        } onCompletion: { result in
            handle(result)
        }
        .signInWithAppleButtonStyle(colorScheme == .dark ? .white : .black)
        .frame(height: 54)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private var emailButton: some View {
        Button { showEmail = true } label: {
            HStack(spacing: 8) {
                Image(systemName: "envelope").font(.system(size: 17, weight: .semibold))
                Text("Continue with email").font(.app(17, .semibold))
            }
            .frame(maxWidth: .infinity).frame(height: 54)
            .foregroundStyle(Palette.ink)
            .background(Palette.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Palette.ink, lineWidth: 1.5))
        }
        .buttonStyle(.plain)
    }

    // MARK: Actions

    private func handle(_ result: Result<ASAuthorization, Error>) {
        switch result {
        case .failure(let error):
            // The user closing the Apple sheet is not an error worth showing.
            if (error as? ASAuthorizationError)?.code != .canceled { errorMessage = error.localizedDescription }
        case .success(let authorization):
            guard let credential = authorization.credential as? ASAuthorizationAppleIDCredential,
                  let tokenData = credential.identityToken,
                  let token = String(data: tokenData, encoding: .utf8) else {
                errorMessage = "Apple did not return an identity token."
                return
            }
            let name = [credential.fullName?.givenName, credential.fullName?.familyName]
                .compactMap { $0 }.joined(separator: " ")
            errorMessage = nil
            loading = true
            Task {
                defer { loading = false }
                do {
                    try await auth.signIn(identityToken: token, name: name.isEmpty ? nil : name)
                } catch let error as URLError {
                    errorMessage = "Can't reach the server at \(AppConfig.baseURL.absoluteString) (\(error.localizedDescription)). Is the backend running and is the phone on the same Wi-Fi?"
                } catch {
                    errorMessage = "Sign in failed: \(error.localizedDescription)"
                }
            }
        }
    }

    /// TODO(backend): the email form is UI only for now and just opens the app with mock data.
    private func emailPreviewSignIn() {
        showEmail = false
        loading = true
        Task {
            try? await Task.sleep(for: .seconds(0.9))
            loading = false
            store.emailPreviewSession = true
        }
    }
}

// MARK: - Email log in / sign up (UI only)

struct EmailAuthView: View {
    @Environment(\.dismiss) private var dismiss
    let onDone: () -> Void
    @State private var signUp = false
    @State private var name = ""
    @State private var email = ""
    @State private var password = ""

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Picker("Mode", selection: $signUp) {
                        Text("Log in").tag(false)
                        Text("Sign up").tag(true)
                    }
                    .pickerStyle(.segmented)

                    Text(signUp ? "Create your account" : "Welcome back")
                        .font(.app(26, .bold)).tracking(-0.5).foregroundStyle(Palette.ink).padding(.top, 6)

                    if signUp {
                        TextField("Name", text: $name).textContentType(.name).fieldStyle()
                    }
                    TextField("Email", text: $email)
                        .textContentType(.emailAddress).keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never).autocorrectionDisabled().fieldStyle()
                    SecureField("Password", text: $password).textContentType(signUp ? .newPassword : .password).fieldStyle()

                    PrimaryButton(title: signUp ? "Create account" : "Log in") { onDone() }
                        .padding(.top, 6)
                }
                .padding(20)
            }
            .background(Palette.cream)
            .navigationTitle("").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
        .presentationDetents([.large])
    }
}
