import Foundation

/// Learned habits for a single client derived automatically from their transaction history.
struct ClientLearnedProfile: Identifiable {
    let clientId: UUID
    let clientName: String
    let preferredCurrency: String
    let preferredMethod: PaymentMethod
    let averageCommissionPercent: Double?
    let averagePaymentAmount: Double
    let transactionCount: Int
    let lastActivityDate: Date?

    var id: UUID { clientId }
}

struct WalletInsight: Identifiable {
    let id = UUID()
    let icon: String
    let title: String
    let detail: String
    let tone: InsightTone

    enum InsightTone {
        case positive, warning, info
    }
}

/// On-device learning engine + optional Gemini/OpenAI-compatible cloud AI analyst.
enum WalletIntelligenceEngine {

    /// Learns each client's most used currency, payment method, and average commission % from history.
    static func learnedProfile(for client: Client, in store: AccountingStore) -> ClientLearnedProfile {
        var currencyCounts: [String: Int] = [:]
        var methodCounts: [PaymentMethod: Int] = [:]
        var amounts: [Double] = []
        var commissionPercents: [Double] = []
        var dates: [Date] = []

        for project in store.projects where project.clientId == client.id {
            for payment in project.payments {
                currencyCounts[payment.currency, default: 0] += 1
                methodCounts[payment.method, default: 0] += 1
                amounts.append(payment.amount)
                dates.append(payment.date)
            }
        }

        for entry in store.commissions where entry.clientId == client.id {
            currencyCounts[entry.currency, default: 0] += 1
            methodCounts[entry.receivedMethod, default: 0] += 1
            amounts.append(entry.grossAmount)
            commissionPercents.append(entry.commissionPercent)
            dates.append(entry.date)
        }

        for sale in store.sales where sale.clientId == client.id {
            currencyCounts[sale.currency, default: 0] += 1
            methodCounts[sale.method, default: 0] += 1
            amounts.append(sale.total)
            dates.append(sale.date)
        }

        let topCurrency = currencyCounts.max(by: { $0.value < $1.value })?.key ?? store.displayCurrency
        let topMethod = methodCounts.max(by: { $0.value < $1.value })?.key ?? .nequi
        let avgPercent: Double? = commissionPercents.isEmpty
            ? (client.defaultCommissionPercent > 0 ? client.defaultCommissionPercent : nil)
            : AccountingMath.roundCents(commissionPercents.reduce(0, +) / Double(commissionPercents.count))
        let avgAmount = amounts.isEmpty ? 0 : AccountingMath.roundCents(amounts.reduce(0, +) / Double(amounts.count))

        return ClientLearnedProfile(
            clientId: client.id,
            clientName: client.name,
            preferredCurrency: topCurrency,
            preferredMethod: topMethod,
            averageCommissionPercent: avgPercent,
            averagePaymentAmount: avgAmount,
            transactionCount: dates.count,
            lastActivityDate: dates.max()
        )
    }

    static func generateInsights(store: AccountingStore, fx: ExchangeRateService) -> [WalletInsight] {
        var insights: [WalletInsight] = []
        let target = store.displayCurrency

        let pendingToSend = store.totalCommissionPendingToSend(in: target, fx: fx)
        if pendingToSend > 0.01 {
            insights.append(WalletInsight(
                icon: "exclamationmark.triangle.fill",
                title: "Tienes dinero por enviar a clientes %",
                detail: "Hay \(AppFormatters.money(pendingToSend, currency: target)) pendientes por liquidar en Comisiones. No los mezcles con tu ganancia propia.",
                tone: .warning
            ))
        }

        let pendingProjects = store.totalProjectsRemaining(in: target, fx: fx)
        if pendingProjects > 0.01 {
            insights.append(WalletInsight(
                icon: "folder.fill",
                title: "Saldo por cobrar en proyectos",
                detail: "Te deben \(AppFormatters.money(pendingProjects, currency: target)) entre \(store.projects.filter { !$0.isPaidOff }.count) proyecto(s) activos.",
                tone: .info
            ))
        }

        for client in store.clients {
            let profile = learnedProfile(for: client, in: store)
            if profile.transactionCount >= 2 {
                var desc = "\(client.name) suele pagar en \(profile.preferredCurrency) por \(profile.preferredMethod.displayName) (\(profile.transactionCount) mov.)."
                if let pct = profile.averageCommissionPercent {
                    desc += " Comisión habitual: \(AppFormatters.percent(pct))."
                }
                insights.append(WalletInsight(
                    icon: "brain.head.profile",
                    title: "Hábito aprendido: \(client.name)",
                    detail: desc,
                    tone: .positive
                ))
            }
        }

        insights.append(WalletInsight(
            icon: "arrow.triangle.2.circlepath.circle.fill",
            title: "Tasa activa USDT / COP",
            detail: "1 USDT = \(AppFormatters.money(fx.effectiveUsdtToCop, currency: "COP")) (\(fx.manualUsdtCopOverride != nil ? "Tasa manual" : fx.sourceName)).",
            tone: .info
        ))

        return insights
    }

    /// Fast local natural-language answering for common wallet questions & conversions.
    static func answerLocally(question: String, store: AccountingStore, fx: ExchangeRateService) -> String {
        let q = question.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        let target = store.displayCurrency

        // Check if asking for conversion like "500000 cop a usdt" or "100 usdt a cop"
        if let converted = tryParseConversion(q, fx: fx) {
            return converted
        }

        if q.contains("enviar") || q.contains("comisi") {
            let pending = store.totalCommissionPendingToSend(in: target, fx: fx)
            let earned = store.totalCommissionEarned(in: target, fx: fx)
            return "En Comisiones % has ganado \(AppFormatters.money(earned, currency: target)) y tienes \(AppFormatters.money(pending, currency: target)) pendientes por enviar a tus clientes."
        }

        if q.contains("debe") || q.contains("proyecto") || q.contains("cobrar") {
            let remaining = store.totalProjectsRemaining(in: target, fx: fx)
            let paid = store.totalProjectsPaid(in: target, fx: fx)
            let lines = store.projects.map {
                "• \($0.title): pagado \(AppFormatters.money($0.totalPaid, currency: $0.currency)), resta \(AppFormatters.money($0.remainingAmount, currency: $0.currency))"
            }.joined(separator: "\n")
            return "En Proyectos te han pagado \(AppFormatters.money(paid, currency: target)) y te deben \(AppFormatters.money(remaining, currency: target)):\n\(lines)"
        }

        if q.contains("venta") || q.contains("ganancia") || q.contains("producto") {
            let rev = store.totalSalesRevenue(in: target, fx: fx)
            let profit = store.totalSalesProfit(in: target, fx: fx)
            return "Tus ventas suman \(AppFormatters.money(rev, currency: target)) con una ganancia neta de \(AppFormatters.money(profit, currency: target)) en \(store.sales.count) venta(s)."
        }

        if q.contains("tasa") || q.contains("dolar") || q.contains("usdt") || q.contains("cop") || q.contains("binance") {
            return "Tasa actual: 1 USDT = \(AppFormatters.money(fx.effectiveUsdtToCop, currency: "COP")) y 1 USD = \(AppFormatters.money(fx.effectiveUsdToCop, currency: "COP")) (fuente: \(fx.sourceName))."
        }

        // Default full wallet summary
        let own = store.totalOwnInflow(in: target, fx: fx)
        let cash = store.totalNetCashInAccounts(in: target, fx: fx)
        let pending = store.totalProjectsRemaining(in: target, fx: fx)
        let toSend = store.totalCommissionPendingToSend(in: target, fx: fx)
        return """
        Resumen actual de tu Wallet (\(target)):
        • Ingresos propios: \(AppFormatters.money(own, currency: target))
        • Efectivo total en cuentas: \(AppFormatters.money(cash, currency: target))
        • Por cobrar (proyectos): \(AppFormatters.money(pending, currency: target))
        • Por enviar (comisiones %): \(AppFormatters.money(toSend, currency: target))
        • Tasa: 1 USDT = \(AppFormatters.money(fx.effectiveUsdtToCop, currency: "COP"))

        Tip: También puedes escribir cosas como "500000 cop a usdt" o "50 usdt a cop", o conectar tu Gemini API Key en Ajustes IA para chat avanzado.
        """
    }

    private static func tryParseConversion(_ text: String, fx: ExchangeRateService) -> String? {
        let pattern = #"([0-9]+(?:[.,][0-9]+)?)\s*(cop|usdt|usd)\s*(?:a|to|en)\s*(cop|usdt|usd)"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              match.numberOfRanges == 4,
              let amtRange = Range(match.range(at: 1), in: text),
              let fromRange = Range(match.range(at: 2), in: text),
              let toRange = Range(match.range(at: 3), in: text) else {
            return nil
        }

        let cleanNum = String(text[amtRange]).replacingOccurrences(of: ",", with: ".")
        guard let amount = Double(cleanNum) else { return nil }
        let fromCur = String(text[fromRange]).uppercased()
        let toCur = String(text[toRange]).uppercased()
        let converted = fx.convert(amount, from: fromCur, to: toCur)
        return "Conversión (\(fx.sourceName)): \(AppFormatters.money(amount, currency: fromCur)) = \(AppFormatters.money(converted, currency: toCur))"
    }

    enum CloudAIError: LocalizedError {
        case invalidURL
        case httpError(Int, String)
        case emptyResponse

        var errorDescription: String? {
            switch self {
            case .invalidURL:
                return "URL inválida"
            case .httpError(let code, let detail):
                return "HTTP \(code): \(detail)"
            case .emptyResponse:
                return "Respuesta vacía de Gemini"
            }
        }
    }

    /// Optional cloud AI call supporting both Google AI Studio keys (`AIza...`) and Vertex AI Express keys (`AQ....`).
    static func askCloudGemini(
        question: String,
        apiKey: String,
        store: AccountingStore,
        fx: ExchangeRateService
    ) async throws -> String {
        let trimmedKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        let encodedKey = trimmedKey.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? trimmedKey

        let endpoints: [String]
        if trimmedKey.hasPrefix("AQ.") {
            // Vertex AI Express Mode key format
            endpoints = [
                "https://aiplatform.googleapis.com/v1/publishers/google/models/gemini-3.5-flash-lite:generateContent?key=\(encodedKey)",
                "https://aiplatform.googleapis.com/v1/publishers/google/models/gemini-3.5-flash:generateContent?key=\(encodedKey)",
                "https://generativelanguage.googleapis.com/v1beta/models/gemini-3.5-flash-lite:generateContent?key=\(encodedKey)",
                "https://generativelanguage.googleapis.com/v1beta/models/gemini-3.5-flash:generateContent?key=\(encodedKey)"
            ]
        } else {
            // Standard Google AI Studio key format (AIza...)
            endpoints = [
                "https://generativelanguage.googleapis.com/v1beta/models/gemini-3.5-flash-lite:generateContent?key=\(encodedKey)",
                "https://generativelanguage.googleapis.com/v1beta/models/gemini-3.5-flash:generateContent?key=\(encodedKey)",
                "https://aiplatform.googleapis.com/v1/publishers/google/models/gemini-3.5-flash-lite:generateContent?key=\(encodedKey)"
            ]
        }

        let target = store.displayCurrency
        let learnedSummaries = store.clients.map { client -> String in
            let p = learnedProfile(for: client, in: store)
            return "- \(client.name): moneda más usada \(p.preferredCurrency), método más usado \(p.preferredMethod.displayName), movimientos \(p.transactionCount)"
        }.joined(separator: "\n")

        let context = """
        Eres el asistente financiero inteligente integrado en la app ContablePro del usuario. Responde en español, breve y claro.
        Tasa actual: 1 USDT = \(fx.effectiveUsdtToCop) COP, 1 USD = \(fx.effectiveUsdToCop) COP (fuente: \(fx.sourceName)).
        Moneda principal seleccionada: \(target).
        Ingresos propios: \(AppFormatters.money(store.totalOwnInflow(in: target, fx: fx), currency: target)).
        Por cobrar en proyectos: \(AppFormatters.money(store.totalProjectsRemaining(in: target, fx: fx), currency: target)).
        Ganancia comisiones: \(AppFormatters.money(store.totalCommissionEarned(in: target, fx: fx), currency: target)).
        Pendiente por enviar a clientes %: \(AppFormatters.money(store.totalCommissionPendingToSend(in: target, fx: fx), currency: target)).
        Ventas totales: \(AppFormatters.money(store.totalSalesRevenue(in: target, fx: fx), currency: target)).
        Hábitos aprendidos de clientes:
        \(learnedSummaries)

        Pregunta del usuario: \(question)
        """

        let body: [String: Any] = [
            "contents": [
                [
                    "role": "user",
                    "parts": [["text": context]]
                ]
            ]
        ]
        let payload = try JSONSerialization.data(withJSONObject: body)

        struct GeminiResponse: Decodable {
            struct Candidate: Decodable {
                struct Content: Decodable {
                    struct Part: Decodable { let text: String? }
                    let parts: [Part]
                }
                let content: Content
            }
            let candidates: [Candidate]?
        }

        struct GoogleErrorEnvelope: Decodable {
            struct ErrDetail: Decodable { let message: String? }
            let error: ErrDetail?
        }

        var lastError: Error = CloudAIError.emptyResponse

        for endpoint in endpoints {
            guard let url = URL(string: endpoint) else { continue }
            var request = URLRequest(url: url)
            request.httpMethod = "POST"
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.timeoutInterval = 18
            request.httpBody = payload

            do {
                let (data, response) = try await URLSession.shared.data(for: request)
                let statusCode = (response as? HTTPURLResponse)?.statusCode ?? -1
                if statusCode == 200 {
                    let decoded = try JSONDecoder().decode(GeminiResponse.self, from: data)
                    if let text = decoded.candidates?.first?.content.parts.compactMap(\.text).joined(separator: "\n"), !text.isEmpty {
                        return text
                    }
                    lastError = CloudAIError.emptyResponse
                } else {
                    let apiMsg = (try? JSONDecoder().decode(GoogleErrorEnvelope.self, from: data))?.error?.message
                        ?? String(data: data.prefix(160), encoding: .utf8)
                        ?? "Error desconocido"
                    lastError = CloudAIError.httpError(statusCode, apiMsg)
                }
            } catch {
                lastError = error
            }
        }

        throw lastError
    }
}
