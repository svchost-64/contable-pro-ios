import Foundation

struct ParsedNotificationPayment {
    var rawText: String
    var method: PaymentMethod
    var amount: Double
    var currency: String
    var senderOrConcept: String
    var isOutflow: Bool
    var confidenceLabel: String
}

/// Parses copied notifications / SMS / receipts from Binance, Nequi, Bancolombia, Daviplata, PayPal, and Zelle.
enum SmartNotificationParser {

    static func parse(_ raw: String) -> ParsedNotificationPayment {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = text.lowercased()

        // 1. Detect payment method / app
        let method: PaymentMethod
        if lower.contains("binance") || lower.contains("bpay") || lower.contains("p2p") {
            method = .binance
        } else if lower.contains("nequi") {
            method = .nequi
        } else if lower.contains("bancolombia") {
            method = .bancolombia
        } else if lower.contains("daviplata") {
            method = .daviplata
        } else if lower.contains("paypal") {
            method = .paypal
        } else if lower.contains("zelle") {
            method = .zelle
        } else if lower.contains("usdt") || lower.contains("tether") || lower.contains("trc20") {
            method = .usdt
        } else if lower.contains("efectivo") || lower.contains("cash") {
            method = .efectivo
        } else {
            method = .transferencia
        }

        // 2. Detect currency
        let currency: String
        if lower.contains("usdt") || method == .binance || method == .usdt {
            currency = "USDT"
        } else if lower.contains("usd") || method == .paypal || method == .zelle {
            currency = "USD"
        } else if lower.contains("cop") || method == .nequi || method == .bancolombia || method == .daviplata {
            currency = "COP"
        } else {
            currency = "USDT"
        }

        // 3. Detect direction (expense/sent vs received)
        let isOutflow = lower.contains("enviaste") || lower.contains("pagaste") || lower.contains("compraste")
            || lower.contains("compra") || lower.contains("retiro") || lower.contains("sent")
            || lower.contains("paid") || lower.contains("gast")

        // 4. Extract numeric amount (supports Colombian format 150.000 / 1.250.000 and US format 50.25 / 1,200.50)
        let amount = extractAmount(from: text, currency: currency)

        // 5. Extract sender or concept hint
        let sender = extractSenderOrConcept(from: text)

        let confidence = amount > 0 ? "Detectado: \(method.displayName) • \(currency)" : "Revisa el monto manualmente"

        return ParsedNotificationPayment(
            rawText: text,
            method: method,
            amount: amount,
            currency: currency,
            senderOrConcept: sender,
            isOutflow: isOutflow,
            confidenceLabel: confidence
        )
    }

    private static func extractAmount(from text: String, currency: String) -> Double {
        let pattern = #"(?:\$|COP\s*|USD\s*|USDT\s*)?([0-9]{1,3}(?:[.,][0-9]{3})+(?:[.,][0-9]{1,2})?|[0-9]+(?:[.,][0-9]{1,4})?)"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) else { return 0 }
        let nsRange = NSRange(text.startIndex..., in: text)
        let matches = regex.matches(in: text, range: nsRange)

        var candidates: [Double] = []
        for match in matches {
            guard match.numberOfRanges >= 2, let range = Range(match.range(at: 1), in: text) else { continue }
            let token = String(text[range])
            if let value = parseLocalizedNumber(token, preferThousandsDots: currency == "COP"), value > 0 {
                candidates.append(value)
            }
        }
        return candidates.max() ?? 0
    }

    private static func parseLocalizedNumber(_ token: String, preferThousandsDots: Bool) -> Double? {
        // e.g. "150.000" or "1.250.000" in COP -> 150000
        if token.contains(".") && !token.contains(",") {
            let parts = token.split(separator: ".")
            if parts.count >= 2 && parts.last?.count == 3 && (preferThousandsDots || parts.count > 2) {
                return Double(token.replacingOccurrences(of: ".", with: ""))
            }
            return Double(token)
        }
        // e.g. "150,000" -> 150000 or "18,5" -> 18.5
        if token.contains(",") && !token.contains(".") {
            let parts = token.split(separator: ",")
            if parts.count >= 2 && parts.last?.count == 3 {
                return Double(token.replacingOccurrences(of: ",", with: ""))
            }
            return Double(token.replacingOccurrences(of: ",", with: "."))
        }
        // Both "." and "," present: whichever comes last is decimal separator
        if let lastDot = token.lastIndex(of: "."), let lastComma = token.lastIndex(of: ",") {
            if lastComma > lastDot {
                let normalized = token.replacingOccurrences(of: ".", with: "").replacingOccurrences(of: ",", with: ".")
                return Double(normalized)
            } else {
                let normalized = token.replacingOccurrences(of: ",", with: "")
                return Double(normalized)
            }
        }
        return Double(token)
    }

    private static func extractSenderOrConcept(from text: String) -> String {
        let patterns = [
            #"(?:de|from|en|por)\s+([A-Za-zÁÉÍÓÚáéíóúÑñ0-9 _-]{2,28})"#,
        ]
        for p in patterns {
            if let regex = try? NSRegularExpression(pattern: p, options: .caseInsensitive),
               let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
               match.numberOfRanges >= 2,
               let range = Range(match.range(at: 1), in: text) {
                let found = String(text[range]).trimmingCharacters(in: .whitespacesAndNewlines)
                if !found.isEmpty { return found }
            }
        }
        return ""
    }
}
