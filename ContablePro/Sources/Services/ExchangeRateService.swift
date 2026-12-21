import Foundation
import Observation

/// Fetches live USDT/COP and USD/COP exchange rates from Binance public API with open.er-api fallback.
@Observable
final class ExchangeRateService {
    var usdtToCop: Double = 4150.0
    var usdToCop: Double = 4150.0
    var usdtToUsd: Double = 1.0
    var sourceName: String = "Tasa base (sin sincronizar)"
    var lastUpdated: Date? = nil
    var isLoading: Bool = false
    var lastError: String? = nil
    var manualUsdtCopOverride: Double? = nil

    private let defaultsKey = "contablepro_fx_cache_v1"

    struct CachedRates: Codable {
        var usdtToCop: Double
        var usdToCop: Double
        var usdtToUsd: Double
        var sourceName: String
        var lastUpdated: Date
        var manualUsdtCopOverride: Double?
    }

    init() {
        loadCache()
    }

    var effectiveUsdtToCop: Double {
        if let manual = manualUsdtCopOverride, manual > 0 {
            return manual
        }
        return usdtToCop > 0 ? usdtToCop : 4150.0
    }

    var effectiveUsdToCop: Double {
        if let manual = manualUsdtCopOverride, manual > 0 {
            return manual
        }
        return usdToCop > 0 ? usdToCop : effectiveUsdtToCop
    }

    /// Converts an amount between COP, USDT, and USD using live/cached rates.
    func convert(_ amount: Double, from: String, to: String) -> Double {
        guard amount.isFinite else { return 0 }
        let src = CurrencyCode.from(from)
        let dst = CurrencyCode.from(to)
        if src == dst { return AccountingMath.roundCurrency(amount, currency: dst) }

        // Normalize to USDT first
        let inUsdt: Double
        switch src {
        case .usdt:
            inUsdt = amount
        case .usd:
            inUsdt = usdtToUsd > 0 ? (amount / usdtToUsd) : amount
        case .cop:
            inUsdt = effectiveUsdtToCop > 0 ? (amount / effectiveUsdtToCop) : 0
        }

        // Convert USDT to target
        let result: Double
        switch dst {
        case .usdt:
            result = inUsdt
        case .usd:
            result = inUsdt * (usdtToUsd > 0 ? usdtToUsd : 1.0)
        case .cop:
            result = inUsdt * effectiveUsdtToCop
        }
        return AccountingMath.roundCurrency(result, currency: dst)
    }

    func setManualRate(_ rate: Double?) {
        if let rate, rate > 0 {
            manualUsdtCopOverride = rate
        } else {
            manualUsdtCopOverride = nil
        }
        saveCache()
    }

    @MainActor
    func refreshRates() async {
        guard !isLoading else { return }
        isLoading = true
        lastError = nil
        defer { isLoading = false }

        var fetchedUsdtCop: Double? = nil
        var fetchedUsdCop: Double? = nil
        var fetchedUsdtUsd: Double? = nil
        var sources: [String] = []

        // 1. Binance Spot API: USDTCOP
        if let binanceRate = await fetchBinancePrice(symbol: "USDTCOP"), binanceRate > 100 {
            fetchedUsdtCop = binanceRate
            sources.append("Binance USDTCOP")
        }

        // 2. Binance Spot API: USDTUSDC / FDUSD proxy for USDT->USD
        if let stableRate = await fetchBinancePrice(symbol: "USDCUSDT"), stableRate > 0.9, stableRate < 1.1 {
            fetchedUsdtUsd = 1.0 / stableRate
        }

        // 3. Fallback / USD->COP from open.er-api.com (no API key required)
        if let erCop = await fetchOpenExchangeRateUSDToCOP(), erCop > 100 {
            fetchedUsdCop = erCop
            if fetchedUsdtCop == nil {
                fetchedUsdtCop = erCop
                sources.append("ExchangeRate API")
            } else {
                sources.append("FX USD/COP")
            }
        }

        if let uCop = fetchedUsdtCop {
            self.usdtToCop = uCop
            self.usdToCop = fetchedUsdCop ?? uCop
            self.usdtToUsd = fetchedUsdtUsd ?? 1.0
            self.sourceName = sources.joined(separator: " + ")
            self.lastUpdated = Date()
            saveCache()
        } else {
            self.lastError = "Sin conexión a Binance/FX. Usando última tasa guardada."
        }
    }

    private func fetchBinancePrice(symbol: String) async -> Double? {
        guard let url = URL(string: "https://api.binance.com/api/v3/ticker/price?symbol=\(symbol)") else { return nil }
        var req = URLRequest(url: url)
        req.timeoutInterval = 8
        do {
            let (data, response) = try await URLSession.shared.data(for: req)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else { return nil }
            struct BinanceTicker: Decodable { let price: String }
            let decoded = try JSONDecoder().decode(BinanceTicker.self, from: data)
            return Double(decoded.price)
        } catch {
            return nil
        }
    }

    private func fetchOpenExchangeRateUSDToCOP() async -> Double? {
        guard let url = URL(string: "https://open.er-api.com/v6/latest/USD") else { return nil }
        var req = URLRequest(url: url)
        req.timeoutInterval = 8
        do {
            let (data, response) = try await URLSession.shared.data(for: req)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else { return nil }
            struct ERResponse: Decodable { let rates: [String: Double] }
            let decoded = try JSONDecoder().decode(ERResponse.self, from: data)
            return decoded.rates["COP"]
        } catch {
            return nil
        }
    }

    private func saveCache() {
        let cached = CachedRates(
            usdtToCop: usdtToCop,
            usdToCop: usdToCop,
            usdtToUsd: usdtToUsd,
            sourceName: sourceName,
            lastUpdated: lastUpdated ?? Date(),
            manualUsdtCopOverride: manualUsdtCopOverride
        )
        if let data = try? JSONEncoder().encode(cached) {
            UserDefaults.standard.set(data, forKey: defaultsKey)
        }
    }

    private func loadCache() {
        guard let data = UserDefaults.standard.data(forKey: defaultsKey),
              let cached = try? JSONDecoder().decode(CachedRates.self, from: data) else { return }
        self.usdtToCop = cached.usdtToCop
        self.usdToCop = cached.usdToCop
        self.usdtToUsd = cached.usdtToUsd
        self.sourceName = cached.sourceName
        self.lastUpdated = cached.lastUpdated
        self.manualUsdtCopOverride = cached.manualUsdtCopOverride
    }
}
