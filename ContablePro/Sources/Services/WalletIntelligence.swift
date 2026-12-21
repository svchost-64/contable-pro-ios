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

struct AIChatTurn {
    let isUser: Bool
    let text: String
}

struct AIActionOutcome {
    let replyText: String
    let executedSummaries: [String]
}

/// On-device learning engine + Gemini 3.5 Flash Lite agentic wallet assistant.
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

    /// Fast local natural-language answering when offline or without API key.
    static func answerLocally(question: String, store: AccountingStore, fx: ExchangeRateService) -> String {
        let q = question.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        let target = store.displayCurrency

        if let converted = tryParseConversion(q, fx: fx) {
            return converted
        }

        if q.contains("enviar") || q.contains("comisi") {
            let pending = store.totalCommissionPendingToSend(in: target, fx: fx)
            let earned = store.totalCommissionEarned(in: target, fx: fx)
            return "En Comisiones % has ganado \(AppFormatters.money(earned, currency: target)) y tienes \(AppFormatters.money(pending, currency: target)) pendientes por enviar."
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
            return "Tasa actual: 1 USDT = \(AppFormatters.money(fx.effectiveUsdtToCop, currency: "COP")) y 1 USD = \(AppFormatters.money(fx.effectiveUsdToCop, currency: "COP")) (\(fx.sourceName))."
        }

        let own = store.totalOwnInflow(in: target, fx: fx)
        let cash = store.totalNetCashInAccounts(in: target, fx: fx)
        let pending = store.totalProjectsRemaining(in: target, fx: fx)
        let toSend = store.totalCommissionPendingToSend(in: target, fx: fx)
        return """
        Resumen actual (\(target)):
        • Ingresos propios: \(AppFormatters.money(own, currency: target))
        • En cuentas: \(AppFormatters.money(cash, currency: target))
        • Por cobrar: \(AppFormatters.money(pending, currency: target))
        • Por enviar (%): \(AppFormatters.money(toSend, currency: target))
        • Tasa: 1 USDT = \(AppFormatters.money(fx.effectiveUsdtToCop, currency: "COP"))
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

    // MARK: - Cloud Gemini 3.5 Flash Lite + Agentic Action Execution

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

    @MainActor
    static func askCloudGemini(
        question: String,
        history: [AIChatTurn],
        apiKey: String,
        store: AccountingStore,
        fx: ExchangeRateService
    ) async throws -> AIActionOutcome {
        let trimmedKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        let encodedKey = trimmedKey.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? trimmedKey

        // Model priority: gemini-3.5-flash-lite first (required for new keys), with fallbacks on both Vertex AI & AI Studio.
        let models = ["gemini-3.5-flash-lite", "gemini-3.5-flash", "gemini-2.5-flash-lite"]
        var endpoints: [String] = []
        if trimmedKey.hasPrefix("AQ.") {
            for m in models {
                endpoints.append("https://aiplatform.googleapis.com/v1/publishers/google/models/\(m):generateContent?key=\(encodedKey)")
            }
            for m in models {
                endpoints.append("https://generativelanguage.googleapis.com/v1beta/models/\(m):generateContent?key=\(encodedKey)")
            }
        } else {
            for m in models {
                endpoints.append("https://generativelanguage.googleapis.com/v1beta/models/\(m):generateContent?key=\(encodedKey)")
            }
            for m in models {
                endpoints.append("https://aiplatform.googleapis.com/v1/publishers/google/models/\(m):generateContent?key=\(encodedKey)")
            }
        }

        let systemPrompt = buildWalletSystemPrompt(store: store, fx: fx)

        var contents: [[String: Any]] = [
            ["role": "user", "parts": [["text": systemPrompt]]],
            ["role": "model", "parts": [["text": "Entendido. Estoy conectado a tu wallet y listo para consultar, resumir o ejecutar registros."]]]
        ]

        for turn in history.suffix(8) {
            contents.append([
                "role": turn.isUser ? "user" : "model",
                "parts": [["text": turn.text]]
            ])
        }
        contents.append([
            "role": "user",
            "parts": [["text": question]]
        ])

        let body: [String: Any] = ["contents": contents]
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
            request.timeoutInterval = 20
            request.httpBody = payload

            do {
                let (data, response) = try await URLSession.shared.data(for: request)
                let statusCode = (response as? HTTPURLResponse)?.statusCode ?? -1
                if statusCode == 200 {
                    let decoded = try JSONDecoder().decode(GeminiResponse.self, from: data)
                    if let rawText = decoded.candidates?.first?.content.parts.compactMap(\.text).joined(separator: "\n"), !rawText.isEmpty {
                        return applyActionsFromResponse(rawText, store: store)
                    }
                    lastError = CloudAIError.emptyResponse
                } else {
                    let apiMsg = (try? JSONDecoder().decode(GoogleErrorEnvelope.self, from: data))?.error?.message
                        ?? String(data: data.prefix(180), encoding: .utf8)
                        ?? "Error desconocido"
                    lastError = CloudAIError.httpError(statusCode, apiMsg)
                }
            } catch {
                lastError = error
            }
        }

        throw lastError
    }

    private static func buildWalletSystemPrompt(store: AccountingStore, fx: ExchangeRateService) -> String {
        let target = store.displayCurrency
        let projectsList = store.projects.map { p in
            let owner = store.clientName(for: p.clientId)
            return "- \(p.title) (cliente: \(owner)): total \(AppFormatters.money(p.totalAmount, currency: p.currency)), pagado \(AppFormatters.money(p.totalPaid, currency: p.currency)), resta \(AppFormatters.money(p.remainingAmount, currency: p.currency))"
        }.joined(separator: "\n")

        let commissionsList = store.commissions.map { c in
            let owner = store.clientName(for: c.clientId)
            return "- \(owner): recibido \(AppFormatters.money(c.grossAmount, currency: c.currency)) por \(c.receivedMethod.displayName), \(c.commissionPercent)%, ganancia \(AppFormatters.money(c.commissionFee, currency: c.currency)), a enviar \(AppFormatters.money(c.netToSend, currency: c.currency)), estado: \(c.payoutStatus.label)"
        }.joined(separator: "\n")

        let productsList = store.products.map { pr in
            "- \(pr.name): precio \(AppFormatters.money(pr.price, currency: pr.currency)), costo \(AppFormatters.money(pr.cost, currency: pr.currency))"
        }.joined(separator: "\n")

        let clientsList = store.clients.map { client -> String in
            let p = learnedProfile(for: client, in: store)
            return "- \(client.name) (tipo: \(client.type.label), moneda favorita: \(p.preferredCurrency), método favorito: \(p.preferredMethod.displayName), % defecto: \(client.defaultCommissionPercent)%)"
        }.joined(separator: "\n")

        return """
        Eres el agente financiero IA integrado dentro de la app iOS ContablePro. Responde en español, directo, útil y conciso.
        Puedes CONSULTAR, RESUMIR, CONVERTIR MONEDAS y también EJECUTAR ACCIONES REALES en la wallet del usuario.

        ESTADO ACTUAL DE LA WALLET:
        - Moneda principal: \(target)
        - Tasa Binance/FX: 1 USDT = \(fx.effectiveUsdtToCop) COP | 1 USD = \(fx.effectiveUsdToCop) COP (\(fx.sourceName))
        - Ingresos propios: \(AppFormatters.money(store.totalOwnInflow(in: target, fx: fx), currency: target))
        - Efectivo en cuentas: \(AppFormatters.money(store.totalNetCashInAccounts(in: target, fx: fx), currency: target))
        - Por cobrar proyectos: \(AppFormatters.money(store.totalProjectsRemaining(in: target, fx: fx), currency: target))
        - Ganancia comisiones: \(AppFormatters.money(store.totalCommissionEarned(in: target, fx: fx), currency: target))
        - Por enviar comisiones: \(AppFormatters.money(store.totalCommissionPendingToSend(in: target, fx: fx), currency: target))
        - Ventas totales: \(AppFormatters.money(store.totalSalesRevenue(in: target, fx: fx), currency: target)) (ganancia: \(AppFormatters.money(store.totalSalesProfit(in: target, fx: fx), currency: target)))

        CLIENTES:
        \(clientsList.isEmpty ? "Ninguno" : clientsList)

        PROYECTOS:
        \(projectsList.isEmpty ? "Ninguno" : projectsList)

        COMISIONES %:
        \(commissionsList.isEmpty ? "Ninguna" : commissionsList)

        PRODUCTOS:
        \(productsList.isEmpty ? "Ninguno" : productsList)

        CÓMO EJECUTAR ACCIONES REALES:
        Si el usuario te pide registrar un pago/abono, comisión, venta, proyecto, producto, cliente, marcar un envío o cambiar la moneda, incluye UNO O MÁS bloques exactamente con este formato XML + JSON válido al final de tu respuesta:
        <ACTION>{"type":"add_project_payment","project":"Brawl Stars","amount":25,"currency":"USDT","method":"binance","note":""}</ACTION>

        Tipos de acción permitidos (usa method en minúsculas: binance, nequi, usdt, paypal, bancolombia, daviplata, zelle, efectivo, transferencia; currency: COP, USDT o USD):
        1. {"type":"add_project_payment","project":"nombre proyecto","amount":50,"currency":"USDT","method":"nequi","note":""}
        2. {"type":"add_project","client":"nombre cliente","title":"nombre proyecto","totalAmount":300,"currency":"USDT","note":""}
        3. {"type":"add_commission","client":"nombre cliente","grossAmount":200000,"percent":10,"currency":"COP","method":"nequi","note":""}
        4. {"type":"mark_commission_sent","client":"nombre cliente","payoutMethod":"nequi"}
        5. {"type":"add_sale","customer":"nombre comprador","productName":"nombre producto","quantity":1,"unitPrice":50000,"unitCost":20000,"currency":"COP","method":"nequi","amountPaid":50000,"note":""}
        6. {"type":"add_product","name":"nombre producto","category":"Digital","price":50000,"cost":20000,"currency":"COP"}
        7. {"type":"add_client","name":"nombre cliente","clientType":"debtProject|commissionPassThrough|salesCustomer|mixed","defaultCommissionPercent":10}
        8. {"type":"change_display_currency","currency":"COP"}

        Si solo te piden un resumen o cálculo, NO incluyas <ACTION>.
        """
    }

    @MainActor
    private static func applyActionsFromResponse(_ rawText: String, store: AccountingStore) -> AIActionOutcome {
        let pattern = #"<ACTION>([\s\S]*?)</ACTION>"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: []) else {
            return AIActionOutcome(replyText: rawText.trimmingCharacters(in: .whitespacesAndNewlines), executedSummaries: [])
        }

        let nsRange = NSRange(rawText.startIndex..., in: rawText)
        let matches = regex.matches(in: rawText, range: nsRange)
        var summaries: [String] = []

        for match in matches {
            guard match.numberOfRanges >= 2,
                  let jsonRange = Range(match.range(at: 1), in: rawText) else { continue }
            let jsonString = String(rawText[jsonRange]).trimmingCharacters(in: .whitespacesAndNewlines)
            if let summary = executeSingleAction(jsonString: jsonString, store: store) {
                summaries.append(summary)
            }
        }

        let cleaned = regex.stringByReplacingMatches(in: rawText, range: nsRange, withTemplate: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        return AIActionOutcome(
            replyText: cleaned.isEmpty ? "Listo, ejecuté la acción en tu wallet." : cleaned,
            executedSummaries: summaries
        )
    }

    @MainActor
    private static func executeSingleAction(jsonString: String, store: AccountingStore) -> String? {
        guard let data = jsonString.data(using: .utf8),
              let dict = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let type = dict["type"] as? String else { return nil }

        func parseMethod(_ raw: Any?) -> PaymentMethod {
            let s = (raw as? String ?? "nequi").lowercased()
            return PaymentMethod(rawValue: s) ?? .nequi
        }

        func parseDouble(_ raw: Any?) -> Double {
            if let d = raw as? Double { return d }
            if let i = raw as? Int { return Double(i) }
            if let s = raw as? String { return Double(s.replacingOccurrences(of: ",", with: ".")) ?? 0 }
            return 0
        }

        func findOrCreateClient(name: String, defaultType: ClientType, defaultPct: Double = 0) -> Client {
            if let existing = store.clients.first(where: { $0.name.localizedCaseInsensitiveCompare(name) == .orderedSame }) {
                return existing
            }
            if let partial = store.clients.first(where: { $0.name.localizedCaseInsensitiveContains(name) }) {
                return partial
            }
            let created = Client(name: name, type: defaultType, defaultCommissionPercent: defaultPct)
            store.addClient(created)
            return created
        }

        switch type {
        case "add_project_payment":
            let projectName = (dict["project"] as? String ?? "").trimmingCharacters(in: .whitespaces)
            let amount = parseDouble(dict["amount"])
            guard amount > 0 else { return nil }
            guard let project = store.projects.first(where: {
                $0.title.localizedCaseInsensitiveCompare(projectName) == .orderedSame
                || $0.title.localizedCaseInsensitiveContains(projectName)
            }) ?? store.projects.first else { return nil }

            let cur = (dict["currency"] as? String)?.uppercased() ?? project.currency
            let method = parseMethod(dict["method"])
            let note = dict["note"] as? String ?? ""
            let payment = ProjectPayment(date: Date(), amount: amount, currency: cur, method: method, note: note)
            store.addPayment(payment, toProject: project.id)
            return "Abono registrado: \(AppFormatters.money(amount, currency: cur)) (\(method.displayName)) en \(project.title)"

        case "add_project":
            let clientName = (dict["client"] as? String ?? "Cliente Principal").trimmingCharacters(in: .whitespaces)
            let title = (dict["title"] as? String ?? "").trimmingCharacters(in: .whitespaces)
            let total = parseDouble(dict["totalAmount"])
            guard !title.isEmpty, total > 0 else { return nil }
            let cur = (dict["currency"] as? String)?.uppercased() ?? store.displayCurrency
            let client = findOrCreateClient(name: clientName, defaultType: .debtProject)
            let project = DebtProject(clientId: client.id, title: title, totalAmount: total, currency: cur, notes: dict["note"] as? String ?? "")
            store.addProject(project)
            return "Proyecto creado: \(title) por \(AppFormatters.money(total, currency: cur)) (\(client.name))"

        case "add_commission":
            let clientName = (dict["client"] as? String ?? "Cliente %").trimmingCharacters(in: .whitespaces)
            let gross = parseDouble(dict["grossAmount"])
            let pct = parseDouble(dict["percent"])
            guard gross > 0 else { return nil }
            let cur = (dict["currency"] as? String)?.uppercased() ?? store.displayCurrency
            let method = parseMethod(dict["method"])
            let client = findOrCreateClient(name: clientName, defaultType: .commissionPassThrough, defaultPct: pct)
            let finalPct = pct > 0 ? pct : (client.defaultCommissionPercent > 0 ? client.defaultCommissionPercent : 10)
            let entry = CommissionEntry(
                clientId: client.id,
                date: Date(),
                grossAmount: gross,
                currency: cur,
                receivedMethod: method,
                commissionPercent: finalPct,
                payoutStatus: .pending,
                note: dict["note"] as? String ?? ""
            )
            store.addCommission(entry)
            return "Comisión registrada: \(AppFormatters.money(gross, currency: cur)) de \(client.name) (\(AppFormatters.percent(finalPct)) -> ganas \(AppFormatters.money(entry.commissionFee, currency: cur)))"

        case "mark_commission_sent":
            let clientName = (dict["client"] as? String ?? "").trimmingCharacters(in: .whitespaces)
            let payoutMethod = parseMethod(dict["payoutMethod"])
            guard let client = store.clients.first(where: {
                $0.name.localizedCaseInsensitiveCompare(clientName) == .orderedSame
                || $0.name.localizedCaseInsensitiveContains(clientName)
            }) else { return nil }
            let pending = store.commissions.filter { $0.clientId == client.id && $0.payoutStatus == .pending }
            guard !pending.isEmpty else { return nil }
            for entry in pending {
                store.markCommissionSent(id: entry.id, payoutMethod: payoutMethod)
            }
            return "\(pending.count) envío(s) de \(client.name) marcados como Enviados por \(payoutMethod.displayName)"

        case "add_sale":
            let customer = (dict["customer"] as? String ?? "Cliente General").trimmingCharacters(in: .whitespaces)
            let productName = (dict["productName"] as? String ?? "Producto").trimmingCharacters(in: .whitespaces)
            let qty = max(1, Int(parseDouble(dict["quantity"])))
            let price = parseDouble(dict["unitPrice"])
            let cost = parseDouble(dict["unitCost"])
            guard price > 0 else { return nil }
            let cur = (dict["currency"] as? String)?.uppercased() ?? store.displayCurrency
            let method = parseMethod(dict["method"])
            let item = SaleItem(productName: productName, quantity: qty, unitPrice: price, unitCost: cost)
            let paidRaw = dict["amountPaid"] != nil ? parseDouble(dict["amountPaid"]) : item.lineTotal
            let sale = Sale(
                customerName: customer,
                date: Date(),
                items: [item],
                amountPaid: paidRaw,
                currency: cur,
                method: method,
                note: dict["note"] as? String ?? ""
            )
            store.addSale(sale)
            return "Venta registrada: \(qty)x \(productName) por \(AppFormatters.money(sale.total, currency: cur)) a \(customer)"

        case "add_product":
            let name = (dict["name"] as? String ?? "").trimmingCharacters(in: .whitespaces)
            let price = parseDouble(dict["price"])
            guard !name.isEmpty, price > 0 else { return nil }
            let cost = parseDouble(dict["cost"])
            let cur = (dict["currency"] as? String)?.uppercased() ?? store.displayCurrency
            let category = dict["category"] as? String ?? "Digital"
            let product = Product(name: name, category: category, price: price, cost: cost, currency: cur)
            store.addProduct(product)
            return "Producto agregado: \(name) (\(AppFormatters.money(price, currency: cur)))"

        case "add_client":
            let name = (dict["name"] as? String ?? "").trimmingCharacters(in: .whitespaces)
            guard !name.isEmpty else { return nil }
            let typeRaw = dict["clientType"] as? String ?? "mixed"
            let cType = ClientType(rawValue: typeRaw) ?? .mixed
            let pct = parseDouble(dict["defaultCommissionPercent"])
            let client = Client(name: name, type: cType, defaultCommissionPercent: pct)
            store.addClient(client)
            return "Cliente creado: \(name)"

        case "change_display_currency":
            let cur = (dict["currency"] as? String ?? "USDT").uppercased()
            let valid = CurrencyCode.from(cur).rawValue
            store.displayCurrency = valid
            return "Moneda principal cambiada a \(valid)"

        default:
            return nil
        }
    }
}
