import SwiftUI
import AuthenticationServices

struct LoginView: View {
    @Environment(AuthStore.self) private var auth
    @State private var errorMessage: String?

    var body: some View {
        VStack(spacing: 24) {
            Text("Community").font(.largeTitle.bold())
            Text("Meet the people around you.").foregroundStyle(.secondary)
            SignInWithAppleButton(.signIn) { request in
                request.requestedScopes = [.fullName]
            } onCompletion: { result in
                handle(result)
            }
            .frame(height: 50)
            .padding(.horizontal)
            if let errorMessage {
                Text(errorMessage).foregroundStyle(.red).font(.footnote)
            }
        }
        .padding()
    }

    private func handle(_ result: Result<ASAuthorization, Error>) {
        switch result {
        case .failure(let error):
            errorMessage = error.localizedDescription
        case .success(let authorization):
            guard let credential = authorization.credential as? ASAuthorizationAppleIDCredential,
                  let tokenData = credential.identityToken,
                  let token = String(data: tokenData, encoding: .utf8) else {
                errorMessage = "Apple did not return an identity token."
                return
            }
            let name = [credential.fullName?.givenName, credential.fullName?.familyName]
                .compactMap { $0 }.joined(separator: " ")
            Task {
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
}
