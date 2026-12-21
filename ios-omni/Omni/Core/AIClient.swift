import Foundation
import UIKit
import ImageIO
import UniformTypeIdentifiers

// MARK: - Errors

enum ProxyError: LocalizedError {
    case authError
    case insufficientBalance
    case payloadTooLarge
    case rateLimited
    case serverError(Int)
    case clientError(Int)
    case noData
    case badJSON

    var errorDescription: String? {
        switch self {
        case .authError: "AI features are currently unavailable. Please restart the app."
        case .insufficientBalance: "AI features are temporarily unavailable. Please try again later."
        case .payloadTooLarge: "Image is too large. Please try a smaller photo."
        case .rateLimited: "Too many requests. Please wait a moment and try again."
        case .serverError, .clientError: "Something went wrong. Please try again."
        case .noData: "No response from the AI service. Please try again."
        case .badJSON: "The AI answer couldn't be read. Please try again."
        }
    }
}

nonisolated func retryAfterSeconds(from response: HTTPURLResponse) -> Double? {
    guard let value = response.value(forHTTPHeaderField: "Retry-After") else { return nil }
    if let seconds = Double(value.trimmingCharacters(in: .whitespaces)) { return max(0, seconds) }
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.timeZone = TimeZone(identifier: "GMT")
    formatter.dateFormat = "EEE, dd MMM yyyy HH:mm:ss zzz"
    if let date = formatter.date(from: value) { return max(0, date.timeIntervalSinceNow) }
    return nil
}

nonisolated func exponentialDelay(attempt: Int) -> Double {
    pow(2.0, Double(attempt)) + Double.random(in: 0...0.5)
}

/// Shared retry wrapper: max 2 retries, Retry-After first, one idempotency-key per action.
nonisolated func sendWithRetry(_ request: URLRequest, maxAttempts: Int = 3, session: URLSession = .shared) async throws -> (Data, HTTPURLResponse) {
    var req = request
    if req.value(forHTTPHeaderField: "idempotency-key") == nil {
        req.setValue(UUID().uuidString, forHTTPHeaderField: "idempotency-key")
    }
    var lastTransportError: Error?
    for attempt in 0..<maxAttempts {
        let isLast = attempt == maxAttempts - 1
        do {
            let (data, response) = try await session.data(for: req)
            guard let http = response as? HTTPURLResponse else { throw ProxyError.serverError(0) }
            switch http.statusCode {
            case 200...299: return (data, http)
            case 401: throw ProxyError.authError
            case 402: throw ProxyError.insufficientBalance
            case 413: throw ProxyError.payloadTooLarge
            case 429:
                if isLast { throw ProxyError.rateLimited }
                try await Task.sleep(for: .seconds(retryAfterSeconds(from: http) ?? exponentialDelay(attempt: attempt)))
            case 500...599:
                if isLast { throw ProxyError.serverError(http.statusCode) }
                try await Task.sleep(for: .seconds(retryAfterSeconds(from: http) ?? exponentialDelay(attempt: attempt)))
            default:
                throw ProxyError.clientError(http.statusCode)
            }
        } catch let error as ProxyError {
            throw error
        } catch {
            lastTransportError = error
            if isLast { throw error }
            try await Task.sleep(for: .seconds(exponentialDelay(attempt: attempt)))
        }
    }
    throw lastTransportError ?? ProxyError.serverError(0)
}

// MARK: - AI client

/// Calls Rork's AI gateway (OpenAI-compatible chat completions).
nonisolated enum AIClient {
    static let model = "google/gemini-3.8-flash"
    static let fallbacks = ["google/gemini-3.6-flash", "openai/gpt-4.1-mini"]

    private static var endpoint: URL? {
        URL(string: "\(Config.EXPO_PUBLIC_TOOLKIT_URL)/v2/vercel/v1/chat/completions")
    }

    private struct ChatResponse: Decodable {
        struct Choice: Decodable {
            struct Message: Decodable { let content: String? }
            let message: Message
        }
        let choices: [Choice]
    }

    /// Plain text answer.
    static func text(system: String, user: String, imageJPEG: Data? = nil, temperature: Double = 0.7) async throws -> String {
        try await complete(system: system, user: user, imageJPEG: imageJPEG, json: false, temperature: temperature)
    }

    /// Decode a JSON object answer into `T`.
    static func json<T: Decodable>(_ type: T.Type, system: String, user: String, imageJPEG: Data? = nil, temperature: Double = 0.3) async throws -> T {
        let raw = try await complete(system: system + "\nRespond with a single valid JSON object only, no markdown.", user: user, imageJPEG: imageJPEG, json: true, temperature: temperature)
        let cleaned = extractJSON(raw)
        guard let data = cleaned.data(using: .utf8) else { throw ProxyError.badJSON }
        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            throw ProxyError.badJSON
        }
    }

    private static func complete(system: String, user: String, imageJPEG: Data?, json: Bool, temperature: Double) async throws -> String {
        guard let url = endpoint, !Config.EXPO_PUBLIC_RORK_TOOLKIT_SECRET_KEY.isEmpty else { throw ProxyError.authError }

        var userContent: Any = user
        if let imageJPEG {
            userContent = [
                ["type": "text", "text": user],
                ["type": "image_url", "image_url": ["url": "data:image/jpeg;base64,\(imageJPEG.base64EncodedString())"]],
            ]
        }
        var body: [String: Any] = [
            "model": model,
            "messages": [
                ["role": "system", "content": system],
                ["role": "user", "content": userContent],
            ],
            "temperature": temperature,
            "providerOptions": ["gateway": ["models": fallbacks]],
        ]
        if json { body["response_format"] = ["type": "json_object"] }

        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("Bearer \(Config.EXPO_PUBLIC_RORK_TOOLKIT_SECRET_KEY)", forHTTPHeaderField: "Authorization")
        req.httpBody = try JSONSerialization.data(withJSONObject: body)
        req.timeoutInterval = 90

        let (data, _) = try await sendWithRetry(req)
        let decoded = try JSONDecoder().decode(ChatResponse.self, from: data)
        guard let content = decoded.choices.first?.message.content, !content.isEmpty else { throw ProxyError.noData }
        return content
    }

    private static func extractJSON(_ s: String) -> String {
        var t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.hasPrefix("```") {
            t = t.replacingOccurrences(of: "```json", with: "").replacingOccurrences(of: "```", with: "")
        }
        if let start = t.firstIndex(of: "{"), let end = t.lastIndex(of: "}") {
            return String(t[start...end])
        }
        return t
    }

    // MARK: Image prep

    /// Re-encode down the size ladder so the body stays under the 4.5 MB limit.
    static func jpegForUpload(_ image: UIImage, maxBytes: Int = 3_000_000) -> Data? {
        let ladder: [(CGFloat, CGFloat)] = [(1280, 0.82), (1024, 0.78), (832, 0.74), (640, 0.70), (512, 0.65)]
        for (edge, q) in ladder {
            let size = image.size
            let scale = min(1, edge / max(size.width, size.height))
            let target = CGSize(width: size.width * scale, height: size.height * scale)
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            let resized = UIGraphicsImageRenderer(size: target, format: format).image { _ in
                image.draw(in: CGRect(origin: .zero, size: target))
            }
            if let data = resized.jpegData(compressionQuality: q), data.count <= maxBytes { return data }
        }
        return nil
    }
}

/// Context the AI gets about the user (no names, minimal personal data).
extension OmniStore {
    var aiUserContext: String {
        let p = profile
        let t = totals(on: DayKey.today)
        return """
        User: \(p.age)y \(p.sex.rawValue), \(Int(p.weightKg))kg, \(Int(p.heightCm))cm, goal \(p.goal.rawValue), activity \(p.activity.title). \
        Units \(p.units.rawValue). Daily targets: \(Int(p.targets.calories)) kcal, P \(Int(p.targets.protein))g, C \(Int(p.targets.carbs))g, F \(Int(p.targets.fat))g. \
        Eaten today: \(Int(t.calories)) kcal, P \(Int(t.protein))g, C \(Int(t.carbs))g, F \(Int(t.fat))g. \
        Foods today: \(foods(on: DayKey.today).map(\.item.name).joined(separator: ", ")).
        """
    }
}
