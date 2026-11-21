import Foundation

enum Currency {
    static let fallback = [
        "USD": 1.0, "EUR": 0.92, "GBP": 0.79, "CNY": 7.24, "JPY": 149.5,
        "CAD": 1.36, "AUD": 1.53, "KRW": 1350, "HKD": 7.82, "TWD": 32.2
    ]

    static func fallbackRates(base: String) -> [String: Double] {
        let baseRate = fallback[base] ?? 1
        return fallback.mapValues { $0 / baseRate }.merging([base: 1]) { _, new in new }
    }

    static func convert(_ amount: Double, from: String, rates: [String: Double]) -> Double {
        guard let rate = rates[from], rate > 0 else { return amount }
        return amount / rate
    }

    static func decodeRates(_ data: Data) throws -> [String: Double] {
        struct Response: Decodable {
            var result: String
            var rates: [String: Double]?
        }
        let response = try JSONDecoder().decode(Response.self, from: data)
        guard response.result == "success", let rates = response.rates, !rates.isEmpty else {
            throw URLError(.cannotParseResponse)
        }
        return rates
    }

    static func fetchRates(base: String) async throws -> [String: Double] {
        var request = URLRequest(url: URL(string: "https://open.er-api.com/v6/latest")!.appending(path: base))
        request.timeoutInterval = 15
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw URLError(.badServerResponse)
        }
        return try decodeRates(data)
    }
}
