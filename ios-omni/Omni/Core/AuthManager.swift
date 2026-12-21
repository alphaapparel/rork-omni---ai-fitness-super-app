import SwiftUI
import AuthenticationServices
import CryptoKit

@Observable
class AuthManager {
    var user: User?
    var isLoading = true
    var isSigningIn = false
    var showError = false
    var errorMessage = ""

    private let authURL = Config.EXPO_PUBLIC_RORK_AUTH_URL
    private let appKey = Config.EXPO_PUBLIC_RORK_APP_KEY
    private let projectID = Config.EXPO_PUBLIC_PROJECT_ID
    // Rork keeps a sign-in start for 5 minutes; an older verifier is never reused.
    private let pendingSignInLifetime: TimeInterval = 5 * 60
    private var pendingSignIn: (verifier: String, startedAt: Date)?
    private var exchangedCodes = Set<String>()
    private var webAuthSession: ASWebAuthenticationSession?
    private var refreshTask: Task<String?, Never>?
    private var retryRefreshAfter = Date.distantPast
    // Goes up on every sign-in and sign-out, so a refresh can tell that the session it asked for is gone.
    private var sessionGeneration = 0
    // `timeoutIntervalForResource` is a total deadline: a refresh that takes longer counts as not answered.
    private let refreshSession: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForResource = 15
        return URLSession(configuration: configuration)
    }()
    // Injected by Rork into UserDefaults at install time on the iOS Simulator
    // only. Tells the backend which developer's browser tab should receive the
    // OAuth popup. Absent on real devices and in non-Rork environments — that
    // case falls back to ASWebAuthenticationSession in-app.
    //
    // Computed (not stored / not lazy): the simctl write that puts this key
    // into UserDefaults runs *after* installApp has already launched the
    // fresh app process. If we cached the value via `lazy var`, an early
    // Sign In tap (before the simctl write lands) would freeze `nil` for
    // the rest of the session even after the hint becomes available. Reading
    // UserDefaults on every access means the next tap picks up the value.
    private var developerHint: String? {
        UserDefaults.standard.string(forKey: "RORK_DEVELOPER_HINT")
    }

    struct User: Codable {
        let id: String
        let email: String
        let name: String?
        let picture: String?
    }

    init() {
        Task { await checkAuth() }
    }

    private func generateCodeVerifier() -> String {
        var bytes = [UInt8](repeating: 0, count: 32)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        return Data(bytes).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    private func generateCodeChallenge(from verifier: String) -> String {
        let data = Data(verifier.utf8)
        let hash = SHA256.hash(data: data)
        return Data(hash).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    private var authEnv: String {
        #if targetEnvironment(simulator)
        return "simulator"
        #else
        return "native"
        #endif
    }

    /// Decode the JWT payload to extract user info. A token that has expired, or will within a
    /// minute, gives nil, unless `allowExpired` asks who the stored session belongs to.
    /// We trust the token we stored locally — signature was verified by Rork when issued.
    private func userFromToken(_ token: String, allowExpired: Bool = false) -> User? {
        let parts = token.split(separator: ".")
        guard parts.count == 3 else { return nil }

        var base64 = String(parts[1])
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        while base64.count % 4 != 0 { base64.append("=") }

        guard let data = Data(base64Encoded: base64) else { return nil }

        struct JWTPayload: Codable {
            let sub: String
            let email: String?
            let name: String?
            let picture: String?
            let exp: TimeInterval?
        }

        guard let payload = try? JSONDecoder().decode(JWTPayload.self, from: data) else { return nil }

        // The minute's margin means a request never leaves with a token about to die.
        if !allowExpired, let exp = payload.exp, Date(timeIntervalSince1970: exp) < Date().addingTimeInterval(60) {
            return nil
        }

        return User(id: payload.sub, email: payload.email ?? "", name: payload.name, picture: payload.picture)
    }

    /// The session's refresh token lives in the Keychain. On the iOS Simulator, Rork can also put
    /// a developer's token in UserDefaults (`RORK_AUTH_REFRESH_TOKEN`). That token is taken once,
    /// into the Keychain, and only when the app has no session of its own: a token the app
    /// already took, or signed out past, is never read again.
    private func getRefreshToken() -> String? {
        if let stored = KeychainHelper.get("refresh_token") {
            return stored
        }
        #if targetEnvironment(simulator)
        if let injected = UserDefaults.standard.string(forKey: "RORK_AUTH_REFRESH_TOKEN"),
           !isUsedInjectedToken(injected) {
            // Marked used only once the Keychain holds it, so a failed write cannot lose it.
            if KeychainHelper.set("refresh_token", value: injected) {
                markInjectedTokenUsed(injected)
            }
            return injected
        }
        #endif
        return nil
    }

    private func injectedTokenFingerprint(_ token: String) -> String {
        SHA256.hash(data: Data(token.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    private func isUsedInjectedToken(_ token: String) -> Bool {
        UserDefaults.standard.string(forKey: "RORK_AUTH_USED_INJECTED_TOKEN") == injectedTokenFingerprint(token)
    }

    private func markInjectedTokenUsed(_ token: String) {
        UserDefaults.standard.set(injectedTokenFingerprint(token), forKey: "RORK_AUTH_USED_INJECTED_TOKEN")
    }

    @MainActor
    func checkAuth() async {
        defer { isLoading = false }

        if let accessToken = KeychainHelper.get("access_token"),
           let user = userFromToken(accessToken) {
            self.user = user
            return
        }

        // Token missing or expired — try refresh
        await refreshToken()
    }

    /// A valid access token for a request to your backend, refreshed first when it has expired or
    /// is about to. Pass `rejected`, the token your backend just answered 401 for, to get a new one.
    /// Nil when signed out, or when Rork cannot be reached right now.
    @MainActor
    func accessToken(rejected: String? = nil) async -> String? {
        let token: String?
        if let stored = KeychainHelper.get("access_token"), stored != rejected, userFromToken(stored) != nil {
            token = stored
        } else {
            token = await refreshToken()
        }

        // A request is only retried for the user it was made for: after an account switch there
        // is no new token for it.
        if let token, let rejected,
           userFromToken(token)?.id != userFromToken(rejected, allowExpired: true)?.id {
            return nil
        }
        return token
    }

    @MainActor
    func signIn(provider: String) async {
        isSigningIn = true
        defer { isSigningIn = false }
        do {
            // Reuse a sign-in that is still pending: a second tap would otherwise replace its
            // verifier, and the code that comes back from the first one is then refused with
            // "Invalid code_verifier". A failed or closed start keeps it for the next tap.
            let now = Date()
            if let pending = pendingSignIn,
               !(0..<pendingSignInLifetime).contains(now.timeIntervalSince(pending.startedAt)) {
                pendingSignIn = nil
            }
            let started = pendingSignIn ?? (verifier: generateCodeVerifier(), startedAt: now)
            pendingSignIn = started
            let challenge = generateCodeChallenge(from: started.verifier)

            guard let url = URL(string: "\(authURL)/oauth/initiate") else {
                setError("Invalid URL")
                return
            }

            var request = URLRequest(url: url)
            request.httpMethod = "POST"
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            var initiateBody: [String: String] = [
                "app_key": appKey,
                "provider": provider,
                "code_challenge": challenge,
                "target": "swift",
                "env": authEnv,
            ]
            if authEnv == "simulator", let hint = developerHint {
                initiateBody["developer_hint"] = hint
            }
            request.httpBody = try JSONEncoder().encode(initiateBody)

            let (data, response) = try await URLSession.shared.data(for: request)
            guard let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode == 200 else {
                let statusCode = (response as? HTTPURLResponse)?.statusCode ?? -1
                if let errorResponse = try? JSONDecoder().decode(ErrorResponse.self, from: data) {
                    setError(errorResponse.error)
                } else {
                    setError("Sign in failed (\(statusCode))")
                }
                return
            }
            let initiateResponse = try JSONDecoder().decode(InitiateResponse.self, from: data)

            let code: String
            if initiateResponse.flow == "popup" {
                // The OAuth UI is being shown in the developer's host browser via a
                // websocket-dispatched popup. Poll until the callback writes the
                // rork_code into Redis keyed by `state`.
                do {
                    code = try await pollForCode(state: initiateResponse.state)
                } catch AuthError.cancelledByUser {
                    // Developer clicked "Use simulator instead" on the host-
                    // browser toast. The backend has already flipped
                    // popupFlow=false on this state, so /oauth/callback will
                    // 302 to the custom scheme — exactly what
                    // ASWebAuthenticationSession needs. Reuse the same
                    // auth_url; no second /oauth/initiate.
                    code = try await runWebAuthSession(authURL: initiateResponse.auth_url)
                }
            } else {
                code = try await runWebAuthSession(authURL: initiateResponse.auth_url)
            }

            await exchangeCode(code)
        } catch let error as ASWebAuthenticationSessionError where error.code == .canceledLogin {
            return
        } catch {
            setError(error.localizedDescription)
        }
    }

    /// Poll /oauth/poll-code until the host-browser popup completes the OAuth
    /// callback or the 5-min state TTL elapses. Used only when the backend
    /// returned `flow: "popup"` from /oauth/initiate.
    ///
    /// Throws `AuthError.cancelledByUser` when the developer hit "Use
    /// simulator instead" on the host-browser toast — the caller then
    /// falls back to ASWebAuthenticationSession with the same auth_url.
    private func pollForCode(state: String) async throws -> String {
        guard let url = URL(string: "\(authURL)/oauth/poll-code") else {
            throw AuthError.invalidURL
        }

        let deadline = Date().addingTimeInterval(5 * 60)
        while Date() < deadline {
            try await Task.sleep(nanoseconds: 1_500_000_000)

            var request = URLRequest(url: url)
            request.httpMethod = "POST"
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONEncoder().encode(["app_key": appKey, "state": state])

            let (data, response) = try await URLSession.shared.data(for: request)
            guard (response as? HTTPURLResponse)?.statusCode == 200 else { continue }

            guard let pollResponse = try? JSONDecoder().decode(PollCodeResponse.self, from: data) else { continue }

            if pollResponse.status == "cancelled" {
                throw AuthError.cancelledByUser
            }

            if pollResponse.status == "ready", let code = pollResponse.code {
                return code
            }
        }

        throw AuthError.popupTimeout
    }

    /// Open the OAuth authorize URL inside ASWebAuthenticationSession and
    /// resolve to the auth code captured from the rork-{projectID}:// callback.
    /// Used both for the native real-device path and as the in-sim fallback
    /// when the developer declined the host-browser popup.
    private func runWebAuthSession(authURL authURLString: String) async throws -> String {
        let callbackScheme = "rork-\(projectID)"
        return try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<String, Error>) in
            guard let url = URL(string: authURLString) else {
                continuation.resume(throwing: AuthError.invalidURL)
                return
            }

            let session = ASWebAuthenticationSession(
                url: url,
                callbackURLScheme: callbackScheme
            ) { [weak self] callbackURL, error in
                self?.webAuthSession = nil

                if let error {
                    continuation.resume(throwing: error)
                    return
                }

                guard let url = callbackURL,
                      let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
                      let code = components.queryItems?.first(where: { $0.name == "code" })?.value else {
                    continuation.resume(throwing: AuthError.noCode)
                    return
                }

                continuation.resume(returning: code)
            }

            self.webAuthSession = session
            session.presentationContextProvider = WebAuthPresentationContext.shared
            session.prefersEphemeralWebBrowserSession = false
            session.start()
        }
    }

    @MainActor
    private func exchangeCode(_ code: String) async {
        // A code works only once, so the same code is never exchanged twice.
        guard !exchangedCodes.contains(code), let started = pendingSignIn else { return }
        exchangedCodes.insert(code)

        guard let url = URL(string: "\(authURL)/oauth/token") else { return }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try? JSONEncoder().encode([
            "app_key": appKey,
            "code": code,
            "code_verifier": started.verifier,
        ])

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode == 200 else {
                let statusCode = (response as? HTTPURLResponse)?.statusCode ?? -1
                if let errorResponse = try? JSONDecoder().decode(ErrorResponse.self, from: data) {
                    setError(errorResponse.error)
                } else {
                    setError("Sign in failed (\(statusCode))")
                }
                return
            }
            let tokenResponse = try JSONDecoder().decode(TokenResponse.self, from: data)
            if pendingSignIn?.verifier == started.verifier {
                pendingSignIn = nil
            }
            showError = false

            KeychainHelper.set("access_token", value: tokenResponse.access_token)
            KeychainHelper.set("refresh_token", value: tokenResponse.refresh_token)
            // A refresh still running belongs to the session before this one: nothing may join it.
            sessionGeneration += 1
            refreshTask = nil

            user = tokenResponse.user
        } catch {
            setError("Sign in failed: \(error.localizedDescription)")
        }
    }

    /// Views that load together share one refresh instead of each sending the refresh token.
    @MainActor
    @discardableResult
    private func refreshToken() async -> String? {
        if let refreshTask {
            return await refreshTask.value
        }
        let task = Task { @MainActor in await requestRefresh() }
        refreshTask = task
        let token = await task.value
        // Only the task that is still the current one is cleared: a sign-in or sign-out meanwhile
        // detached it, and a newer refresh may have taken its place.
        if refreshTask == task {
            refreshTask = nil
        }
        return token
    }

    @MainActor
    private func requestRefresh() async -> String? {
        guard let storedRefreshToken = getRefreshToken() else {
            user = nil
            return nil
        }
        guard Date() >= retryRefreshAfter, let url = URL(string: "\(authURL)/oauth/refresh") else { return nil }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try? JSONEncoder().encode([
            "app_key": appKey,
            "refresh_token": storedRefreshToken,
        ])

        let generation = sessionGeneration
        let result = try? await refreshSession.data(for: request)
        let statusCode = (result?.1 as? HTTPURLResponse)?.statusCode

        // The user signed out, or signed in again, while Rork was answering: this answer is for a
        // session that is gone, so it must not sign anyone out or back in.
        guard generation == sessionGeneration else { return nil }

        // Only a 401 says the session is over. Sign out, so the app stops sending a dead token.
        if statusCode == 401 {
            await signOut()
            return nil
        }

        // No network, a 429 or a 5xx says nothing about the session: keep both tokens, stay
        // signed in as the stored user, and wait before asking again.
        guard statusCode == 200, let data = result?.0,
              let refreshResponse = try? JSONDecoder().decode(RefreshResponse.self, from: data)
        else {
            retryRefreshAfter = Date().addingTimeInterval(30)
            if let stored = KeychainHelper.get("access_token") {
                user = userFromToken(stored, allowExpired: true)
            }
            return nil
        }

        KeychainHelper.set("access_token", value: refreshResponse.access_token)
        user = userFromToken(refreshResponse.access_token)
        return refreshResponse.access_token
    }

    @MainActor
    func signOut() async {
        // A refresh still running belongs to the session that ends here: nothing may join it.
        sessionGeneration += 1
        refreshTask = nil
        // The token in use is the Keychain's; a token Rork put in UserDefaults and the app never
        // took must not sign the user back in after this.
        let storedRefreshToken = KeychainHelper.get("refresh_token")
        if let injected = UserDefaults.standard.string(forKey: "RORK_AUTH_REFRESH_TOKEN") {
            markInjectedTokenUsed(injected)
        }
        KeychainHelper.delete("access_token")
        KeychainHelper.delete("refresh_token")
        UserDefaults.standard.removeObject(forKey: "RORK_AUTH_REFRESH_TOKEN")
        user = nil

        // End the session on Rork too. Sign-out never waits for it or fails because of it.
        guard let storedRefreshToken, let url = URL(string: "\(authURL)/oauth/revoke") else { return }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try? JSONEncoder().encode([
            "app_key": appKey,
            "refresh_token": storedRefreshToken,
        ])
        Task { _ = try? await URLSession.shared.data(for: request) }
    }

    private func setError(_ message: String) {
        errorMessage = message
        showError = true
    }
}

// MARK: - Response Types

private struct InitiateResponse: Codable {
    let auth_url: String
    let state: String
    let flow: String?
}

private struct PollCodeResponse: Codable {
    let status: String
    let code: String?
}

private struct TokenResponse: Codable {
    let access_token: String
    let refresh_token: String
    let user: AuthManager.User
}

private struct RefreshResponse: Codable {
    let access_token: String
    let expires_in: Int
}

private struct ErrorResponse: Codable {
    let error: String
}

enum AuthError: LocalizedError {
    case noCode
    case invalidURL
    case serverError(statusCode: Int)
    case popupTimeout
    case cancelledByUser
    case notSignedIn

    var errorDescription: String? {
        switch self {
        case .noCode: return "No authorization code received"
        case .invalidURL: return "Invalid URL"
        case .serverError(let code): return "Server error (\(code))"
        case .popupTimeout: return "Sign-in timed out — please try again"
        case .cancelledByUser: return "Sign-in cancelled by user"
        case .notSignedIn: return "Not signed in"
        }
    }
}

// MARK: - ASWebAuthenticationSession Helper

class WebAuthPresentationContext: NSObject, ASWebAuthenticationPresentationContextProviding {
    static let shared = WebAuthPresentationContext()

    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap { $0.windows }
            .first { $0.isKeyWindow } ?? ASPresentationAnchor()
    }
}
