import SwiftUI
import HealthKit

struct LimitNotice: Identifiable, Equatable {
    let id = UUID()
    let message: String
}

enum LimitKind { case photo, aiEdit, text, barcode, savedMeal }

extension OmniStore {
    static let freePhotoScans = 3
    static let premiumPhotoPerDay = 10

    /// Photo scans the person has left (free: 3 in total, Premium: 10 a day).
    var photoScansLeft: Int {
        if profile.isPremium { return max(0, Self.premiumPhotoPerDay - usage("photo")) }
        return max(0, Self.freePhotoScans - data.usage.photoScansLifetime)
    }

    func limitMessage(_ kind: LimitKind) -> String? {
        let premium = profile.isPremium
        switch kind {
        case .photo:
            if premium {
                return usage("photo") >= Self.premiumPhotoPerDay ? "You've used your 10 photo scans for today. They reset at midnight." : nil
            }
            return data.usage.photoScansLifetime >= Self.freePhotoScans
                ? "You've used your 3 free photo scans. Upgrade to Premium for 10 scans a day." : nil
        case .aiEdit:
            return !premium && usage("aiEdit") >= 3 ? "You've used your 3 free AI edits today. They reset at midnight, or upgrade to Premium for more." : nil
        case .text:
            return !premium && usage("text") >= 5 ? "You've used your 5 free Type it entries today. They reset at midnight, or upgrade to Premium for more." : nil
        case .barcode:
            return !premium && usage("barcode") >= 10 ? "You've used your 10 free barcode scans today. They reset at midnight, or upgrade to Premium for more." : nil
        case .savedMeal:
            return !premium && data.savedMeals.count >= 5 ? "Free plans can save 5 meals. Premium saves as many as you like." : nil
        }
    }

    /// True when the action is allowed; otherwise shows the limit sheet.
    func allow(_ kind: LimitKind) -> Bool {
        guard let message = limitMessage(kind) else { return true }
        Haptics.warning()
        limitNotice = LimitNotice(message: message)
        return false
    }
}

struct LimitSheet: View {
    @Environment(OmniStore.self) private var store
    @Environment(\.palette) private var p
    @Environment(\.dismiss) private var dismiss
    let notice: LimitNotice

    var body: some View {
        VStack(spacing: 18) {
            Image(systemName: "sparkles")
                .font(.system(size: 26, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 60, height: 60)
                .background(p.gradient, in: .circle)
                .accessibilityHidden(true)
            Text("You've hit a free limit").font(.sora(20, .bold)).foregroundStyle(p.text)
            Text(notice.message)
                .font(.outfit(16)).foregroundStyle(p.muted)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            PrimaryButton(title: "See Premium", icon: "crown.fill") {
                dismiss()
                Task {
                    try? await Task.sleep(for: .milliseconds(450))
                    store.logRequest = nil
                    try? await Task.sleep(for: .milliseconds(450))
                    store.showPaywall = true
                }
            }
            Button("Not now") { dismiss() }
                .font(.outfit(15, .semibold)).foregroundStyle(p.muted)
                .buttonStyle(.bounce)
        }
        .padding(24)
        .frame(maxWidth: .infinity)
        .background(p.background.ignoresSafeArea())
        .presentationDetents([.height(380)])
    }
}

/// Optional Apple Health writes for water and sleep. Off unless the person turns it on.
enum NutritionHealth {
    static let key = "health.logWaterSleep"
    static var isOn: Bool { UserDefaults.standard.bool(forKey: key) }

    private static var types: Set<HKSampleType> {
        [HKQuantityType(.dietaryWater), HKCategoryType(.sleepAnalysis)]
    }

    static func requestAuthorization() async -> Bool {
        guard HKHealthStore.isHealthDataAvailable() else { return false }
        let hk = HKHealthStore()
        do { try await hk.requestAuthorization(toShare: types, read: []) } catch { return false }
        return hk.authorizationStatus(for: HKQuantityType(.dietaryWater)) == .sharingAuthorized
    }

    static func saveWater(ml: Double, date: Date) async {
        let hk = HKHealthStore()
        let type = HKQuantityType(.dietaryWater)
        guard hk.authorizationStatus(for: type) == .sharingAuthorized else { return }
        let sample = HKQuantitySample(type: type, quantity: HKQuantity(unit: .literUnit(with: .milli), doubleValue: ml), start: date, end: date)
        try? await hk.save(sample)
    }

    static func saveSleep(start: Date, end: Date) async {
        let hk = HKHealthStore()
        let type = HKCategoryType(.sleepAnalysis)
        guard hk.authorizationStatus(for: type) == .sharingAuthorized, end > start else { return }
        let sample = HKCategorySample(type: type, value: HKCategoryValueSleepAnalysis.asleepUnspecified.rawValue, start: start, end: end)
        try? await hk.save(sample)
    }
}

/// Settings row: save water and sleep to Apple Health (default off).
struct HealthWaterSleepRow: View {
    @Environment(OmniStore.self) private var store
    @Environment(\.palette) private var p
    @State private var on = NutritionHealth.isOn

    var body: some View {
        ListRow(icon: "heart.fill", title: "Save water & sleep to Health", subtitle: "Off by default") {
            Toggle("Save water and sleep to Apple Health", isOn: Binding(
                get: { on },
                set: { newValue in
                    if newValue {
                        Task {
                            let ok = await NutritionHealth.requestAuthorization()
                            on = ok
                            UserDefaults.standard.set(ok, forKey: NutritionHealth.key)
                            if !ok { store.showToast("Apple Health access wasn't allowed. You can change it in the Health app.") }
                        }
                    } else {
                        on = false
                        UserDefaults.standard.set(false, forKey: NutritionHealth.key)
                    }
                }
            ))
            .labelsHidden()
            .tint(p.primary)
        }
    }
}
