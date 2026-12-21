import Foundation
import SwiftUI

struct FoodSearchResult: Identifiable, Hashable {
    let id = UUID()
    var item: FoodItem
    var fromUSDA: Bool
}

nonisolated private struct Lossy<T: Decodable>: Decodable {
    let value: T?
    init(from decoder: Decoder) throws { value = try? T(from: decoder) }
}

nonisolated private struct OFFSearchResponse: Decodable {
    var products: [Lossy<LogOFFResponse.Product>]?
}

/// Debounced food search (Open Food Facts, USDA as a fallback) with a result cache.
@Observable
final class FoodSearchModel {
    enum Phase { case idle, loading, results, empty, error }

    var query = "" { didSet { if query != oldValue { queryChanged() } } }
    private(set) var phase: Phase = .idle
    private(set) var results: [FoodSearchResult] = []
    private(set) var usedUSDA = false

    @ObservationIgnored private var cache: [String: ([FoodSearchResult], Bool)] = [:]
    @ObservationIgnored private var task: Task<Void, Never>?

    var trimmed: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

    private func queryChanged() {
        task?.cancel()
        let q = trimmed.lowercased()
        guard q.count >= 2 else { phase = .idle; results = []; return }
        if let hit = cache[q] { apply(hit.0, usda: hit.1); return }
        phase = .loading
        task = Task {
            try? await Task.sleep(for: .milliseconds(450))
            guard !Task.isCancelled else { return }
            await run(q)
        }
    }

    func retry() {
        task?.cancel()
        let q = trimmed.lowercased()
        guard q.count >= 2 else { return }
        cache[q] = nil
        phase = .loading
        task = Task { await run(q) }
    }

    func clear() { task?.cancel(); query = ""; results = []; phase = .idle }

    private func apply(_ list: [FoodSearchResult], usda: Bool) {
        results = list
        usedUSDA = usda
        phase = list.isEmpty ? .empty : .results
    }

    private func run(_ q: String) async {
        let outcome = await Self.fetch(q)
        guard !Task.isCancelled, trimmed.lowercased() == q else { return }
        switch outcome {
        case .failed: phase = .error; results = []
        case .done(let list, let usda):
            cache[q] = (list, usda)
            apply(list, usda: usda)
        }
    }

    private enum Outcome { case done([FoodSearchResult], Bool), failed }

    private nonisolated static func fetch(_ q: String) async -> Outcome {
        var offOK = false
        if let list = await searchOFF(q) {
            offOK = true
            if !list.isEmpty { return .done(list, false) }
        }
        if let list = await searchUSDA(q) {
            return .done(list, !list.isEmpty)
        }
        return offOK ? .done([], false) : .failed
    }

    private nonisolated static func searchOFF(_ q: String) async -> [FoodSearchResult]? {
        var c = URLComponents(string: "https://world.openfoodfacts.org/cgi/search.pl")
        c?.queryItems = [
            URLQueryItem(name: "search_terms", value: q),
            URLQueryItem(name: "search_simple", value: "1"),
            URLQueryItem(name: "action", value: "process"),
            URLQueryItem(name: "json", value: "1"),
            URLQueryItem(name: "page_size", value: "15"),
            URLQueryItem(name: "fields", value: "product_name,brands,serving_size,nutriments"),
        ]
        guard let url = c?.url else { return nil }
        var req = URLRequest(url: url)
        req.timeoutInterval = 12
        req.setValue("Omni iOS app", forHTTPHeaderField: "User-Agent")
        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              (resp as? HTTPURLResponse)?.statusCode == 200,
              let decoded = try? JSONDecoder().decode(OFFSearchResponse.self, from: data) else { return nil }
        let items: [FoodSearchResult] = (decoded.products ?? []).compactMap { $0.value }.compactMap { product in
            guard let n = product.nutriments else { return nil }
            let name = [product.product_name, product.brands]
                .compactMap { $0?.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }.joined(separator: " · ")
            let perServing = n.energyKcalServing != nil
            let kcal = n.energyKcalServing ?? n.energyKcal100g ?? 0
            guard !name.isEmpty, kcal > 0 else { return nil }
            let serving = perServing ? (product.serving_size ?? "1 serving") : "100 g"
            let item = FoodItem(
                name: name, serving: serving, calories: kcal,
                protein: perServing ? (n.proteinsServing ?? 0) : (n.proteins100g ?? 0),
                carbs: perServing ? (n.carbohydratesServing ?? 0) : (n.carbohydrates100g ?? 0),
                fat: perServing ? (n.fatServing ?? 0) : (n.fat100g ?? 0))
            return FoodSearchResult(item: item, fromUSDA: false)
        }
        return Array(items.prefix(12))
    }

    private nonisolated static func searchUSDA(_ q: String) async -> [FoodSearchResult]? {
        var c = URLComponents(string: "https://api.nal.usda.gov/fdc/v1/foods/search")
        c?.queryItems = [
            URLQueryItem(name: "query", value: q),
            URLQueryItem(name: "api_key", value: "DEMO_KEY"),
            URLQueryItem(name: "pageSize", value: "10"),
        ]
        guard let url = c?.url else { return nil }
        var req = URLRequest(url: url)
        req.timeoutInterval = 12
        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              (resp as? HTTPURLResponse)?.statusCode == 200,
              let decoded = try? JSONDecoder().decode(LogUSDAResponse.self, from: data) else { return nil }
        let items: [FoodSearchResult] = (decoded.foods ?? []).compactMap { food in
            func v(_ id: Int) -> Double { food.foodNutrients?.first { $0.nutrientId == id }?.value ?? 0 }
            let name = (food.description ?? "").trimmingCharacters(in: .whitespaces)
            guard !name.isEmpty, v(1008) > 0 else { return nil }
            let item = FoodItem(name: name.capitalized, serving: "100 g", calories: v(1008), protein: v(1003), carbs: v(1005), fat: v(1004))
            return FoodSearchResult(item: item, fromUSDA: true)
        }
        return items
    }
}
