import SwiftUI

// MARK: - Large title

/// 32pt Sora title with tight tracking, optional trailing accessory.
struct LargeTitle<Trailing: View>: View {
    @Environment(\.palette) private var p
    let title: String
    var subtitle: String? = nil
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.sora(32, .bold))
                    .tracking(-1.1)
                    .foregroundStyle(p.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                if let subtitle {
                    Text(subtitle)
                        .font(.outfit(15))
                        .foregroundStyle(p.muted)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 8)
            trailing
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

extension LargeTitle where Trailing == EmptyView {
    init(title: String, subtitle: String? = nil) {
        self.init(title: title, subtitle: subtitle) { EmptyView() }
    }
}

// MARK: - Pill tabs

/// Any type that can be shown as one pill in a `PillTabs` row.
protocol PillTabItem: Hashable, CaseIterable, RawRepresentable where RawValue == String, AllCases: RandomAccessCollection {
    var title: String { get }
}

/// One full-width row of pill tabs: #121017 track with 4pt padding, 44pt pills,
/// the selected pill near-white with dark text.
struct PillTabs<Item: PillTabItem>: View {
    @Environment(\.palette) private var p
    @Binding var selection: Item
    /// Optional per-tab suffix, e.g. "3/5" for Habits.
    var badge: (Item) -> String? = { _ in nil }
    @Namespace private var ns

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(Item.allCases), id: \.self) { item in
                let active = item == selection
                Button {
                    guard !active else { return }
                    Haptics.tap()
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) { selection = item }
                } label: {
                    HStack(spacing: 4) {
                        Text(item.title)
                        if let b = badge(item) {
                            Text(b).monospacedDigit().opacity(0.6)
                        }
                    }
                    .font(.outfit(14, active ? .semibold : .medium))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .foregroundStyle(active ? p.pillSelectedText : p.muted)
                    .frame(maxWidth: .infinity)
                    .frame(height: 44)
                    .background {
                        if active {
                            Capsule().fill(p.pillSelected)
                                .matchedGeometryEffect(id: "pill", in: ns)
                        }
                    }
                    .contentShape(.capsule)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(active ? .isSelected : [])
            }
        }
        .padding(4)
        .background(p.pillTrack, in: .capsule)
    }
}

/// Reads and writes the last selected pill tab of a screen (UserDefaults — the
/// app's equivalent of the web app's localStorage). Unknown stored values fall back.
@propertyWrapper
struct RememberedTab<Item: PillTabItem>: DynamicProperty {
    @AppStorage private var raw: String
    private let fallback: Item

    init(wrappedValue: Item, _ key: String) {
        _raw = AppStorage(wrappedValue: wrappedValue.rawValue, "tabs.\(key)")
        fallback = wrappedValue
    }

    var wrappedValue: Item {
        get { Item(rawValue: raw) ?? fallback }
        nonmutating set { raw = newValue.rawValue }
    }

    var projectedValue: Binding<Item> {
        Binding(get: { wrappedValue }, set: { wrappedValue = $0 })
    }
}

// MARK: - Screen scaffold

/// Every main screen: large title, one pill-tab row, then the selected tab's content.
struct MainScreen<Header: View, Tabs: View, Content: View>: View {
    @ViewBuilder var header: Header
    @ViewBuilder var tabs: Tabs
    @ViewBuilder var content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.section) {
                VStack(alignment: .leading, spacing: 16) {
                    header
                    tabs
                }
                content
            }
            .padding(.horizontal, Space.screen)
            .padding(.top, 12)
            .padding(.bottom, Space.tabBarClearance)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
    }
}

// MARK: - List card

/// One borderless card holding rows separated by faint hairlines.
struct ListCard<Content: View>: View {
    @Environment(\.palette) private var p
    @ViewBuilder var content: Content

    var body: some View {
        VStack(spacing: 0) {
            Group(subviews: content) { subviews in
                ForEach(Array(subviews.enumerated()), id: \.offset) { index, sub in
                    sub
                    if index < subviews.count - 1 {
                        Rectangle().fill(p.divider).frame(height: 1)
                            .padding(.leading, 20)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(p.card, in: .rect(cornerRadius: Radius.card, style: .continuous))
    }
}

/// A list row: optional icon or emoji, title + subtitle, trailing view. 16pt vertical padding.
struct ListRow<Trailing: View>: View {
    @Environment(\.palette) private var p
    var icon: String? = nil
    var emoji: String? = nil
    var iconTint: Color? = nil
    let title: String
    var subtitle: String? = nil
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(spacing: 14) {
            if let emoji {
                Text(emoji).font(.system(size: 20))
                    .frame(width: 38, height: 38)
                    .background(p.text.opacity(0.05), in: .circle)
            } else if let icon {
                Image(systemName: icon)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(iconTint ?? p.accentText)
                    .frame(width: 38, height: 38)
                    .background((iconTint ?? p.primary).opacity(0.14), in: .circle)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.outfit(16, .semibold)).foregroundStyle(p.text).lineLimit(1)
                if let subtitle {
                    Text(subtitle).font(.outfit(13)).foregroundStyle(p.muted).lineLimit(2)
                }
            }
            Spacer(minLength: 8)
            trailing
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(.rect)
    }
}

extension ListRow where Trailing == EmptyView {
    init(icon: String? = nil, emoji: String? = nil, iconTint: Color? = nil, title: String, subtitle: String? = nil) {
        self.init(icon: icon, emoji: emoji, iconTint: iconTint, title: title, subtitle: subtitle) { EmptyView() }
    }
}

/// A tappable row with a chevron.
struct NavListRow: View {
    @Environment(\.palette) private var p
    var icon: String? = nil
    var emoji: String? = nil
    var iconTint: Color? = nil
    let title: String
    var subtitle: String? = nil
    var value: String? = nil
    var external = false
    let action: () -> Void

    var body: some View {
        Button {
            Haptics.tap(); action()
        } label: {
            ListRow(icon: icon, emoji: emoji, iconTint: iconTint, title: title, subtitle: subtitle) {
                HStack(spacing: 6) {
                    if let value {
                        Text(value).font(.outfit(14, .medium)).foregroundStyle(p.muted).lineLimit(1)
                    }
                    Image(systemName: external ? "arrow.up.right" : "chevron.right")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(p.muted.opacity(0.7))
                }
            }
        }
        .buttonStyle(.plain)
    }
}

/// Round checkbox used in habit rows.
struct RoundCheck: View {
    @Environment(\.palette) private var p
    let checked: Bool

    var body: some View {
        ZStack {
            Circle().strokeBorder(checked ? .clear : p.muted.opacity(0.45), lineWidth: 2)
            if checked {
                Circle().fill(p.primary)
                Image(systemName: "checkmark").font(.system(size: 12, weight: .heavy)).foregroundStyle(.white)
                    .transition(.scale.combined(with: .opacity))
            }
        }
        .frame(width: 28, height: 28)
        .animation(.spring(response: 0.3, dampingFraction: 0.6), value: checked)
    }
}

// MARK: - Small pieces

/// Big number + caption, used in stat rows.
struct StatColumn: View {
    @Environment(\.palette) private var p
    let value: String
    let label: String
    var tint: Color? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(value)
                .font(.sora(22, .bold))
                .foregroundStyle(tint ?? p.text)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(label).font(.outfit(13, .medium)).foregroundStyle(p.muted).lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Small "Sample data" marker on sections not yet wired to the real backend.
struct SampleTag: View {
    @Environment(\.palette) private var p
    var body: some View {
        Text("Sample")
            .font(.outfit(11, .semibold))
            .foregroundStyle(p.muted)
            .padding(.horizontal, 8).padding(.vertical, 3)
            .background(p.text.opacity(0.07), in: .capsule)
            .accessibilityLabel("Sample data")
    }
}

/// Section label above a card, with optional "See all".
struct SectionLabel: View {
    @Environment(\.palette) private var p
    let title: String
    var sample = false
    var seeAll: (() -> Void)? = nil

    var body: some View {
        HStack(spacing: 8) {
            Text(title).font(.sora(17, .semibold)).foregroundStyle(p.text)
            if sample { SampleTag() }
            Spacer()
            if let seeAll {
                Button("See all") { Haptics.tap(); seeAll() }
                    .font(.outfit(14, .semibold))
                    .foregroundStyle(p.accentText)
                    .buttonStyle(.bounce)
                    .frame(minHeight: 44).padding(.leading, 10)
                    .contentShape(.rect)
            }
        }
    }
}

/// Plain empty-state text inside a card.
struct EmptyNote: View {
    @Environment(\.palette) private var p
    let icon: String
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon).font(.system(size: 15, weight: .semibold)).foregroundStyle(p.accentText)
            Text(text).font(.outfit(14)).foregroundStyle(p.muted).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Circle avatar with initials.
struct InitialsAvatar: View {
    @Environment(\.palette) private var p
    let initials: String
    var size: CGFloat = 38
    var hue: Double = 0.78

    var body: some View {
        Text(initials)
            .font(.sora(size * 0.36, .bold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(Color(hue: hue, saturation: 0.55, brightness: 0.62), in: .circle)
    }
}

/// Sheet chrome: title row with Done, scrolling content.
struct OmniSheet<Content: View>: View {
    @Environment(\.palette) private var p
    @Environment(\.dismiss) private var dismiss
    let title: String
    @ViewBuilder var content: Content

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Space.section) { content }
                    .padding(.horizontal, Space.screen)
                    .padding(.top, 8)
                    .padding(.bottom, 40)
            }
            .scrollIndicators(.hidden)
            .background(p.background.ignoresSafeArea())
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbarColorScheme(p.isNight ? .dark : .light, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }.fontWeight(.semibold).tint(p.accentText)
                }
            }
        }
        .presentationBackground(p.background)
    }
}
