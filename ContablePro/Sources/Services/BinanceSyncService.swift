import Foundation
import CryptoKit
import Observation

struct BinanceIncomingTx: Identifiable, Hashable {
    let id: String
    let date: Date
    let amount: Double
    let currency: String
    let source: String // "Binance Pay" or "Depósito Spot"
    let senderNote: String
}

/// Official read-only Binance API client (HMAC-SHA256 via CryptoKit) to fetch real incoming Binance Pay & USDT deposits.
@Observable
final class BinanceSyncService {
    var apiKey: String {
        didSet { UserDefaults.standard.set(apiKey, forKey: "contablepro_binance_api_key") }
    }
    var apiSecret: String {
        didSet { UserDefaults.standard.set(apiSecret, forKey: "contablepro_binance_api_secret") }
    }
    var importedTxIds: Set<String> {
        didSet {
            UserDefaults.standard.set(Array(importedTxIds), forKey: "contablepro_binance_imported_ids")
        }
    }

    var fetchedTransactions: [BinanceIncomingTx] = []
    var isSyncing = false
    var statusMessage: String? = nil

    init() {
        self.apiKey = UserDefaults.standard.string(forKey: "contablepro_binance_api_key") ?? ""
        self.apiSecret = UserDefaults.standard.string(forKey: "contablepro_binance_api_secret") ?? ""
        let savedIds = UserDefaults.standard.stringArray(forKey: "contablepro_binance_imported_ids") ?? []
        self.importedTxIds = Set(savedIds)
    }

    var isConfigured: Bool {
        !apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !apiSecret.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    @MainActor
    func syncIncomingPayments() async {
        guard isConfigured else {
            statusMessage = "Agrega tu Binance API Key y Secret (solo lectura) primero."
            return
        }
        isSyncing = true
        statusMessage = nil
        defer { isSyncing = false }

        var results: [BinanceIncomingTx] = []
        var errors: [String] = []

        // 1. Binance Pay incoming transactions
        do {
            let payTxs = try await fetchBinancePayTransactions()
            results.append(contentsOf: payTxs)
        } catch {
            errors.append("Pay: \(error.localizedDescription)")
        }

        // 2. Spot USDT deposits
        do {
            let depositTxs = try await fetchSpotDeposits()
            results.append(contentsOf: depositTxs)
        } catch {
            errors.append("Depósitos: \(error.localizedDescription)")
        }

        self.fetchedTransactions = results.sorted { $0.date > $1.date }
        if !results.isEmpty {
            let newCount = results.filter { !importedTxIds.contains($0.id) }.count
            statusMessage = "Sincronizado: \(results.count) pago(s) encontrados (\(newCount) nuevos)."
        } else if !errors.isEmpty {
            statusMessage = "Error Binance API — \(errors.joined(separator: " | "))"
        } else {
            statusMessage = "Conectado a Binance. Sin ingresos recientes."
        }
    }

    func markImported(_ txId: String) {
        importedTxIds.insert(txId)
    }

    private func fetchBinancePayTransactions() async throws -> [BinanceIncomingTx] {
        let data = try await signedGet(path: "/sapi/v1/pay/transactions", extraQuery: "limit=30")
        struct PayResponse: Decodable {
            struct PayItem: Decodable {
                let orderId: String?
                let transactionId: String?
                let transactionTime: Int64?
                let amount: String?
                let currency: String?
                let payerInfo: Payer?
                struct Payer: Decodable {
                    let name: String?
                    let binanceId: Int64?
                }
            }
            let data: [PayItem]?
        }

        let decoded = try JSONDecoder().decode(PayResponse.self, from: data)
        return (decoded.data ?? []).compactMap { item -> BinanceIncomingTx? in
            guard let rawAmt = item.amount, let amount = Double(rawAmt), amount > 0 else { return nil }
            let txId = item.transactionId ?? item.orderId ?? UUID().uuidString
            let ms = Double(item.transactionTime ?? Int64(Date().timeIntervalSince1970 * 1000))
            let cur = (item.currency ?? "USDT").uppercased()
            let payer = item.payerInfo?.name ?? "Binance Pay"
            return BinanceIncomingTx(
                id: "bpay-\(txId)",
                date: Date(timeIntervalSince1970: ms / 1000.0),
                amount: amount,
                currency: cur,
                source: "Binance Pay",
                senderNote: payer
            )
        }
    }

    private func fetchSpotDeposits() async throws -> [BinanceIncomingTx] {
        let data = try await signedGet(path: "/sapi/v1/capital/deposit/hisrec", extraQuery: "status=1&limit=30")
        struct DepositItem: Decodable {
            let id: String?
            let txId: String?
            let amount: String?
            let coin: String?
            let network: String?
            let insertTime: Int64?
        }

        let decoded = try JSONDecoder().decode([DepositItem].self, from: data)
        return decoded.compactMap { item -> BinanceIncomingTx? in
            guard let rawAmt = item.amount, let amount = Double(rawAmt), amount > 0 else { return nil }
            let id = item.id ?? item.txId ?? UUID().uuidString
            let ms = Double(item.insertTime ?? Int64(Date().timeIntervalSince1970 * 1000))
            let coin = (item.coin ?? "USDT").uppercased()
            let net = item.network ?? "Spot"
            return BinanceIncomingTx(
                id: "bdep-\(id)",
                date: Date(timeIntervalSince1970: ms / 1000.0),
                amount: amount,
                currency: coin == "USDT" || coin == "USDC" ? "USDT" : coin,
                source: "Depósito \(net)",
                senderNote: "Depósito \(coin) (\(net))"
            )
        }
    }

    private func signedGet(path: String, extraQuery: String) async throws -> Data {
        let timestamp = Int64(Date().timeIntervalSince1970 * 1000)
        let query = extraQuery.isEmpty ? "timestamp=\(timestamp)" : "\(extraQuery)&timestamp=\(timestamp)"
        let signature = hmacSHA256Hex(message: query, secret: apiSecret.trimmingCharacters(in: .whitespacesAndNewlines))
        guard let url = URL(string: "https://api.binance.com\(path)?\(query)&signature=\(signature)") else {
            throw URLError(.badURL)
        }

        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue(apiKey.trimmingCharacters(in: .whitespacesAndNewlines), forHTTPHeaderField: "X-MBX-APIKEY")
        request.timeoutInterval = 15

        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? -1
        guard status == 200 else {
            struct BinanceErr: Decodable { let msg: String? }
            let msg = (try? JSONDecoder().decode(BinanceErr.self, from: data))?.msg ?? "HTTP \(status)"
            throw NSError(domain: "BinanceSync", code: status, userInfo: [NSLocalizedDescriptionKey: msg])
        }
        return data
    }

    private func hmacSHA256Hex(message: String, secret: String) -> String {
        let key = SymmetricKey(data: Data(secret.utf8))
        let mac = HMAC<SHA256>.authenticationCode(for: Data(message.utf8), using: key)
        return mac.map { String(format: "%02x", $0) }.joined()
    }
}
