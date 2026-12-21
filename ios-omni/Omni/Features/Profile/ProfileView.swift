import SwiftUI
import UserNotifications

// MARK: - Sheet shell

struct ProfileSheetShell<Content: View>: View {
    @Environment(OmniStore.self) private var store
    @Environment(\.palette) private var p
    @Environment(\.dismiss) private var dismiss
    let title: String
    @ViewBuilder var content: Content

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    HStack {
                        Text(title).font(.sora(26, .heavy)).foregroundStyle(p.text)
                        Spacer()
                        Button { dismiss() } label: {
                            Image(systemName: "xmark").font(.system(size: 14, weight: .bold))
                                .foregroundStyle(p.muted).frame(width: 38, height: 38)
                                .background(p.card, in: .circle)
                                .overlay(Circle().strokeBorder(p.border, lineWidth: 1))
                        }.buttonStyle(.bounce).accessibilityLabel("Close")
                    }
                    content
                    Spacer(minLength: 12)
                }.padding(20)
            }
        }
        .environment(store).environment(\.palette, store.palette)
    }
}

// MARK: - Reminders engine

enum ProfileReminders {
    static let foodID = "omni.reminder.food"
    static let eveningID = "omni.reminder.evening"
    static let streakID = "omni.reminder.streak"

    static var center: UNUserNotificationCenter { .current() }

    static func requestAuthorization() async -> Bool {
        (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
    }

    static func cancelAll() {
        center.removePendingNotificationRequests(withIdentifiers: [foodID, eveningID, streakID])
    }

    private static func schedule(id: String, hour: Int, minute: Int, title: String, body: String) {
        center.removePendingNotificationRequests(withIdentifiers: [id])
        var comps = DateComponents(); comps.hour = hour; comps.minute = minute
        let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: true)
        let content = UNMutableNotificationContent()
        content.title = title; content.body = body; content.sound = .default
        center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
    }

    /// Schedules the enabled reminders (max 3/day). The streak reminder is only
    /// scheduled when nothing has been logged yet today — logging food/workouts
    /// and reopening Profile cancels it for the rest of the day.
    @MainActor
    static func reschedule(store: OmniStore, foodOn: Bool, food: (Int, Int), eveningOn: Bool, evening: (Int, Int), streakOn: Bool, streak: (Int, Int)) {
        cancelAll()
        let coach = store.profile.coach
        if foodOn {
            let body: String
            switch coach {
            case .hype: body = "Lunch check-in! Log that meal and keep the streak alive 🔥"
            case .calm: body = "A gentle nudge to log lunch when you're ready."
            case .friendly: body = "Hey friend — quick lunch check-in when you can 💜"
            case .tough: body = "Lunch. Log it. No guessing later."
            }
            schedule(id: foodID, hour: food.0, minute: food.1, title: "Food check-in", body: body)
        }
        if eveningOn {
            let body: String
            switch coach {
            case .hype: body = "Evening summary time — see how today landed!"
            case .calm: body = "Your evening summary is ready whenever you are."
            case .friendly: body = "Wrap up the day with your evening summary, friend 💜"
            case .tough: body = "Evening summary. See where you landed."
            }
            schedule(id: eveningID, hour: evening.0, minute: evening.1, title: "Evening summary", body: body)
        }
        if streakOn {
            let loggedToday = store.data.foods.contains { $0.day == DayKey.today } || store.data.workouts.contains { $0.day == DayKey.today }
            if !loggedToday {
                let body: String
                switch coach {
                case .hype: body = "Nothing logged yet — quick log keeps your 🔥 alive!"
                case .calm: body = "Nothing logged yet today. A small log keeps your streak."
                case .friendly: body = "You haven't logged yet — a quick one keeps your 🔥 going 💜"
                case .tough: body = "Nothing logged. Break the zero today."
                }
                schedule(id: streakID, hour: streak.0, minute: streak.1, title: "Keep your streak", body: body)
            }
        }
    }
}

// MARK: - Main

enum ProfileTab: String, PillTabItem {
    case friends, me, settings

    var title: String {
        switch self {
        case .friends: return "Friends"
        case .me: return "Me"
        case .settings: return "Settings"
        }
    }
}

struct ProfileView: View {
    @Environment(OmniStore.self) private var store
    @Environment(OmniData.self) private var data
    @Environment(AuthManager.self) private var auth
    @Environment(\.palette) private var p

    @RememberedTab("profile") private var tab: ProfileTab = .friends

    @State private var showAllFeed = false
    @State private var showAllBadges = false

    private var profile: UserProfile { store.profile }

    private var displayName: String {
        let trimmed = profile.name.trimmingCharacters(in: .whitespaces)
        return trimmed.isEmpty ? "Omni member" : trimmed
    }

    private var initials: String {
        let parts = profile.name.split(separator: " ").compactMap { $0.first }
        let s = parts.prefix(2).map(String.init).joined().uppercased()
        return s.isEmpty ? "O" : s
    }

    var body: some View {
        MainScreen {
            VStack(alignment: .leading, spacing: Space.section) {
                header
                if auth.user == nil && !auth.isLoading { AccountSignInCard() }
            }
        } tabs: {
            PillTabs(selection: $tab)
        } content: {
            switch tab {
            case .friends: friendsTab
            case .me: meTab
            case .settings: ProfileSettingsTab()
            }
        }
        .sheet(isPresented: $showAllFeed) {
            OmniSheet(title: "Activity") {
                ListCard {
                    ForEach(data.feed) { item in
                        feedRow(item)
                    }
                }
            }
        }
        .sheet(isPresented: $showAllBadges) {
            OmniSheet(title: "Badges") {
                badgesGrid(Badge.all)
            }
        }
    }

    // MARK: Header

    private var header: some View {
        HStack(spacing: 16) {
            InitialsAvatar(initials: initials, size: 64)
            VStack(alignment: .leading, spacing: 3) {
                Text(displayName)
                    .font(.sora(26, .bold))
                    .tracking(-0.8)
                    .foregroundStyle(p.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Text(profile.isPremium ? "Omni Pro" : "Free plan")
                    .font(.outfit(14, .medium))
                    .foregroundStyle(p.muted)
                    .lineLimit(1)
                Text("🔥 \(store.streak)-day streak")
                    .font(.outfit(14, .medium))
                    .foregroundStyle(p.muted)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Friends tab

    private func firstName(_ name: String) -> String {
        name.split(separator: " ").first.map(String.init) ?? name
    }

    private func relativeTime(_ date: Date) -> String {
        let fmt = RelativeDateTimeFormatter()
        fmt.unitsStyle = .abbreviated
        return fmt.localizedString(for: date, relativeTo: .now)
    }

    @ViewBuilder
    private func feedRow(_ item: FeedItem) -> some View {
        HStack(spacing: 12) {
            InitialsAvatar(initials: item.friend.initials, size: 38, hue: item.friend.hue)
            VStack(alignment: .leading, spacing: 2) {
                Text("\(firstName(item.friend.name)) · \(item.title)")
                    .font(.outfit(15, .semibold))
                    .foregroundStyle(p.text)
                    .lineLimit(2)
                Text(relativeTime(item.date))
                    .font(.outfit(13))
                    .foregroundStyle(p.muted)
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            Button {
                Haptics.tap()
                data.togglePlusOne(item)
            } label: {
                Text("+1 \(item.plusOnes)")
                    .font(.outfit(13, .bold))
                    .foregroundStyle(item.plusOnedByMe ? Color.white : p.text)
                    .padding(.horizontal, 12)
                    .frame(minHeight: 44)
                    .background {
                        if item.plusOnedByMe {
                            Capsule().fill(p.primary)
                        } else {
                            Capsule().fill(p.card).overlay(Capsule().strokeBorder(p.border, lineWidth: 1))
                        }
                    }
            }
            .buttonStyle(.bounce)
            .accessibilityLabel(item.plusOnedByMe ? "Remove your +1 from \(firstName(item.friend.name)) for \(item.title)" : "Give \(firstName(item.friend.name)) a +1 for \(item.title)")
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(.rect)
    }

    private var friendsTab: some View {
        VStack(alignment: .leading, spacing: Space.section) {
            VStack(alignment: .leading, spacing: 12) {
                SectionLabel(
                    title: "Activity",
                    sample: data.isSample,
                    seeAll: data.feed.count > 5 ? { showAllFeed = true } : nil
                )
                if data.feed.isEmpty {
                    FlatCard {
                        EmptyNote(icon: "person.2.fill", text: "No friend activity yet. When your friends log, it will show up here.")
                    }
                } else {
                    ListCard {
                        ForEach(Array(data.feed.prefix(5))) { item in
                            feedRow(item)
                        }
                    }
                }
                if data.privacy.activity == .onlyMe {
                    EmptyNote(icon: "eye.slash.fill", text: "Your activity is hidden from friends — only you can see it.")
                }
            }
            .riseIn(0)

            SecondaryButton(title: "Add friends", icon: "person.badge.plus") {
                store.showToast("Adding friends arrives in the next update")
            }
            .riseIn(0.05)
        }
    }

    // MARK: Me tab

    private var shareText: String {
        var text = "🔥 \(store.streak)-day streak · \(store.data.workouts.count) workouts · \(store.data.badges.count) badges earned on Omni"
        if data.privacy.shareGoalWeight, let goalKg = profile.targetWeightKg {
            text += " · Goal weight \(UnitFormat.weight(goalKg, store.units))"
        }
        return text
    }

    private func badgeCell(_ badge: Badge) -> some View {
        let record = store.data.badges.first { $0.id == badge.id }
        let earned = record != nil
        return VStack(spacing: 7) {
            Text(badge.emoji).font(.system(size: 28))
                .opacity(earned ? 1 : 0.3)
                .grayscale(earned ? 0 : 1)
                .frame(width: 56, height: 56)
                .background(Circle().fill(earned ? p.primary.opacity(0.14) : p.border.opacity(0.3)))
            Text(badge.title).font(.outfit(12, .semibold)).foregroundStyle(earned ? p.text : p.muted)
                .multilineTextAlignment(.center).lineLimit(2)
            if let record {
                Text(record.earnedAt.formatted(.dateTime.month(.abbreviated).day()))
                    .font(.outfit(11)).foregroundStyle(p.primary)
            } else {
                Text("Locked").font(.outfit(11)).foregroundStyle(p.muted)
            }
        }
        .frame(maxWidth: .infinity).padding(.vertical, 6)
        .accessibilityLabel("\(badge.title), \(earned ? "earned" : "locked")")
    }

    @ViewBuilder
    private func badgesGrid(_ badges: [Badge]) -> some View {
        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
            ForEach(badges) { badge in
                badgeCell(badge)
            }
        }
    }

    private var meTab: some View {
        VStack(alignment: .leading, spacing: Space.section) {
            FlatCard {
                HStack(spacing: 16) {
                    StatColumn(value: "\(store.data.workouts.count)", label: "Workouts")
                    StatColumn(value: "\(store.data.badges.count)/\(Badge.all.count)", label: "Badges")
                    StatColumn(value: "\(data.friends.count)", label: "Friends")
                }
            }
            .riseIn(0)

            VStack(alignment: .leading, spacing: 12) {
                SectionLabel(
                    title: "Badges",
                    seeAll: Badge.all.count > 6 ? { showAllBadges = true } : nil
                )
                FlatCard {
                    badgesGrid(Array(Badge.all.prefix(6)))
                }
            }
            .riseIn(0.05)

            ShareLink(item: shareText) {
                HStack(spacing: 8) {
                    Image(systemName: "square.and.arrow.up").font(.system(size: 16, weight: .bold))
                    Text("Share my progress").font(.sora(16, .semibold))
                }
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .frame(height: 54)
                .background(p.primary, in: .capsule)
            }
            .buttonStyle(.bounce)
            .riseIn(0.09)
        }
    }
}
