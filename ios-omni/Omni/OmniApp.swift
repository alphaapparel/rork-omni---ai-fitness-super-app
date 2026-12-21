import SwiftUI

@main
struct OmniApp: App {
    @State private var store = OmniStore()
    /// Account-level sections. Signed out: on-device sample data. Signed in: the account's Supabase data (see `.task(id:)` below).
    @State private var data = OmniData(source: SampleDataSource())
    @State private var auth = AuthManager()
    @State private var tracker = RunTracker()

    /// Changes when the sign-in state settles or the user changes, so the data source follows it.
    private var sourceKey: String { auth.isLoading ? "loading" : (auth.user?.id ?? "signed-out") }

    init() {
        OmniFonts.register()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(store)
                .environment(data)
                .environment(auth)
                .environment(tracker)
                .task(id: sourceKey) {
                    if auth.isLoading { return }
                    if auth.user != nil {
                        await data.use(source: SupabaseDataSource(tokenProvider: { [auth] in await auth.accessToken() }))
                    } else {
                        await data.use(source: SampleDataSource())
                    }
                }
                .environment(\.palette, store.palette)
                .preferredColorScheme(store.profile.isNight ? .dark : .light)
                .tint(store.palette.primary)
        }
    }
}
