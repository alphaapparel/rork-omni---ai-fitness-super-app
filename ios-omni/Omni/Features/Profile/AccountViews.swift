import SwiftUI

extension AuthManager {
    /// Deletes the account's data and retires the Rork account (edge function), then signs out.
    /// False when anything failed, so callers never claim a deletion that did not happen.
    func deleteAccount() async -> Bool {
        guard let token = await accessToken(),
              let url = URL(string: "\(Config.EXPO_PUBLIC_SUPABASE_URL)/functions/v1/delete-account") else { return false }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = 30
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        req.setValue(Config.EXPO_PUBLIC_SUPABASE_ANON_KEY, forHTTPHeaderField: "apikey")
        guard let (_, response) = try? await URLSession.shared.data(for: req),
              (response as? HTTPURLResponse)?.statusCode == 200 else { return false }
        await signOut()
        return true
    }
}

/// Shown while signed out: sign in to keep habits, goals and friends in your account.
struct AccountSignInCard: View {
    @Environment(AuthManager.self) private var auth
    @Environment(\.palette) private var p

    var body: some View {
        @Bindable var auth = auth
        FlatCard {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Sync your account")
                        .font(.sora(18, .bold)).tracking(-0.4).foregroundStyle(p.text)
                    Text("Sign in to keep habits, goals and runs saved to your account. Until then they're sample data on this phone.")
                        .font(.outfit(14)).foregroundStyle(p.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                PrimaryButton(title: "Continue with Apple", icon: "apple.logo", isLoading: auth.isSigningIn, disabled: auth.isSigningIn) {
                    Task { await auth.signIn(provider: "apple") }
                }
                SecondaryButton(title: "Continue with Google", icon: "globe") {
                    Task { await auth.signIn(provider: "google") }
                }
                .disabled(auth.isSigningIn)
            }
        }
        .alert("Couldn't sign in", isPresented: $auth.showError) {
            Button("OK") {}
        } message: { Text(auth.errorMessage) }
    }
}

/// Signed-in state for Settings: who you are, and sign out.
struct AccountSettingsSection: View {
    @Environment(AuthManager.self) private var auth
    @Environment(OmniStore.self) private var store
    @Environment(\.palette) private var p

    var body: some View {
        if let user = auth.user {
            VStack(alignment: .leading, spacing: 12) {
                SectionLabel(title: "Sync")
                ListCard {
                    ListRow(icon: "person.crop.circle.fill", title: user.name ?? "Signed in",
                            subtitle: user.email.isEmpty ? "Your data is saved to your account" : user.email) { EmptyView() }
                    ListRow(icon: "rectangle.portrait.and.arrow.right", title: "Sign out") {
                        Button("Sign out") {
                            Haptics.tap()
                            Task { await auth.signOut(); store.showToast("Signed out.") }
                        }
                        .font(.outfit(13, .semibold)).foregroundStyle(p.primary).buttonStyle(.bounce)
                    }
                }
            }
        }
    }
}
