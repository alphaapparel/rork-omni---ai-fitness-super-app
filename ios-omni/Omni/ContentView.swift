import SwiftUI

/// Gate: welcome → consent → disclaimer → onboarding → main app.
struct RootView: View {
    @Environment(OmniStore.self) private var store
    @Environment(\.palette) private var p

    private var ready: Bool {
        store.profile.onboarded && store.profile.consent.isCurrent && store.profile.disclaimerAccepted
    }

    var body: some View {
        ZStack {
            if ready {
                MainTabView()
                    .transition(.opacity)
            } else {
                WelcomeFlowView()
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.4), value: ready)
        .animation(.easeInOut(duration: 0.35), value: p.isNight)
    }
}

struct MainTabView: View {
    @Environment(OmniStore.self) private var store
    @Environment(OmniData.self) private var data
    @Environment(\.palette) private var p
    @State private var keyboardUp = false

    var body: some View {
        @Bindable var store = store
        ZStack(alignment: .bottom) {
            AuroraBackground()

            Group {
                switch store.tab {
                case .train: TrainView()
                case .progress: ProgressTabView()
                case .home: HomeView()
                case .log: LogView()
                case .profile: ProfileView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            OmniTabBar(selection: $store.tab)
                .padding(.horizontal, 16)
                .padding(.bottom, 28)
                .ignoresSafeArea(.keyboard)
                .opacity(keyboardUp ? 0 : 1)
                .offset(y: keyboardUp ? 40 : 0)
                .allowsHitTesting(!keyboardUp)
                .animation(.easeOut(duration: 0.2), value: keyboardUp)

            if let toast = store.toast {
                ToastView(text: toast)
                    .frame(maxHeight: .infinity, alignment: .top)
                    .padding(.top, 8)
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .zIndex(10)
            }
        }
        .animation(.spring(response: 0.4, dampingFraction: 0.8), value: store.tab)
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in keyboardUp = true }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in keyboardUp = false }
        .onChange(of: store.data.foods.count) { data.recordScore(store: store) }
        .onChange(of: store.data.workouts.count) { data.recordScore(store: store) }
        .sheet(item: $store.logRequest) { request in
            LogFlowView(request: request)
                .environment(store)
                .environment(data)
                .environment(\.palette, store.palette)
        }
        .sheet(item: Binding(
            get: { store.logRequest == nil ? store.limitNotice : nil },
            set: { store.limitNotice = $0 }
        )) { notice in
            LimitSheet(notice: notice)
                .environment(store)
                .environment(\.palette, store.palette)
        }
        .sheet(isPresented: $store.showPaywall) {
            PaywallView()
                .environment(store)
                .environment(data)
                .environment(\.palette, store.palette)
        }
    }
}

// MARK: - Floating tab bar

/// Floating rounded bar: 16pt from the edges, 28pt above the safe area, 68pt tall.
struct OmniTabBar: View {
    @Binding var selection: Tab
    @Environment(\.palette) private var p
    @Namespace private var ns

    var body: some View {
        HStack(spacing: 0) {
            item(.train, "Train", "dumbbell.fill")
            item(.progress, "Progress", "chart.line.uptrend.xyaxis")
            item(.home, "Home", "house.fill")
            item(.log, "Log", "fork.knife")
            item(.profile, "Profile", "person.crop.circle.fill")
        }
        .padding(.horizontal, 6)
        .frame(height: 68)
        .background(p.tabBar, in: .capsule)
        .overlay(Capsule().strokeBorder(p.isNight ? Color.white.opacity(0.06) : Color.black.opacity(0.06), lineWidth: 1))
        .shadow(color: .black.opacity(p.isNight ? 0.45 : 0.10), radius: 18, y: 8)
    }

    private func item(_ tab: Tab, _ label: String, _ icon: String) -> some View {
        let active = selection == tab
        return Button {
            guard !active else { return }
            Haptics.tap()
            selection = tab
        } label: {
            VStack(spacing: 3) {
                Image(systemName: icon)
                    .font(.system(size: 17, weight: .semibold))
                    .frame(width: 46, height: 28)
                    .background {
                        if active {
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(p.accentText.opacity(p.isNight ? 0.16 : 0.12))
                                .matchedGeometryEffect(id: "tab", in: ns)
                        }
                    }
                Text(label)
                    .font(.outfit(11, active ? .semibold : .medium))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .foregroundStyle(active ? p.accentText : p.muted)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(.rect)
        }
        .buttonStyle(.bounce)
        .animation(.spring(response: 0.35, dampingFraction: 0.8), value: selection)
        .accessibilityLabel(label)
        .accessibilityAddTraits(active ? .isSelected : [])
    }
}

// MARK: - Toast

struct ToastView: View {
    let text: String
    @Environment(\.palette) private var p

    var body: some View {
        Text(text)
            .font(.outfit(15, .semibold))
            .foregroundStyle(p.text)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
            .background(.ultraThinMaterial, in: .capsule)
            .overlay(Capsule().strokeBorder(p.primary.opacity(0.35), lineWidth: 1))
            .shadow(color: p.glow.opacity(0.35), radius: 16)
            .padding(.horizontal, 24)
    }
}
