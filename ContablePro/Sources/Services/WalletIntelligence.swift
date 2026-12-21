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
    var receiptClientId: UUID? = nil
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

    /// Discovers live generateContent-capable Gemini models for this API key via Google's Models List API.
    static func discoverAvailableModels(apiKey: String) async -> [String] {
        let trimmedKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        let encodedKey = trimmedKey.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? trimmedKey
        let listURLs = [
            "https://generativelanguage.googleapis.com/v1beta/models?key=\(encodedKey)",
            "https://aiplatform.googleapis.com/v1/publishers/google/models?key=\(encodedKey)"
        ]

        struct ModelsListResponse: Decodable {
            struct ModelInfo: Decodable {
                let name: String
                let supportedGenerationMethods: [String]?
            }
            let models: [ModelInfo]?
        }

        for urlStr in listURLs {
            guard let url = URL(string: urlStr) else { continue }
            var req = URLRequest(url: url)
            req.timeoutInterval = 10
            if let (data, response) = try? await URLSession.shared.data(for: req),
               let http = response as? HTTPURLResponse, http.statusCode == 200,
               let decoded = try? JSONDecoder().decode(ModelsListResponse.self, from: data),
               let models = decoded.models {
                let usable = models.compactMap { info -> String? in
                    let methods = info.supportedGenerationMethods ?? ["generateContent"]
                    guard methods.contains("generateContent") else { return nil }
                    let short = info.name.components(separatedBy: "/").last ?? info.name
                    guard short.lowercased().contains("gemini"),
                          !short.lowercased().contains("embedding"),
                          !short.lowercased().contains("tts"),
                          !short.lowercased().contains("image") else { return nil }
                    return short
                }
                if !usable.isEmpty {
                    // Prioritize newest flash models first
                    return usable.sorted { lhs, rhs in
                        let lFlash = lhs.contains("flash") ? 1 : 0
                        let rFlash = rhs.contains("flash") ? 1 : 0
                        if lFlash != rFlash { return lFlash > rFlash }
                        return lhs > rhs
                    }
                }
            }
        }
        return []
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

        // 1. Build prioritized model list: cached/preferred -> live discovered -> broad fallbacks
        var candidateModels: [String] = []
        let savedModel = store.preferredGeminiModel.trimmingCharacters(in: .whitespacesAndNewlines)
        if !savedModel.isEmpty {
            candidateModels.append(savedModel)
        }
        let discovered = await discoverAvailableModels(apiKey: trimmedKey)
        for m in discovered where !candidateModels.contains(m) {
            candidateModels.append(m)
        }
        let fallbackModels = [
            "gemini-2.5-flash",
            "gemini-2.5-flash-lite",
            "gemini-2.0-flash",
            "gemini-2.0-flash-lite",
            "gemini-3.5-flash-lite",
            "gemini-3-flash-preview",
            "gemini-1.5-flash"
        ]
        for m in fallbackModels where !candidateModels.contains(m) {
            candidateModels.append(m)
        }

        var endpoints: [(model: String, url: String)] = []
        if trimmedKey.hasPrefix("AQ.") {
            for m in candidateModels {
                endpoints.append((m, "https://aiplatform.googleapis.com/v1/publishers/google/models/\(m):generateContent?key=\(encodedKey)"))
            }
            for m in candidateModels {
                endpoints.append((m, "https://generativelanguage.googleapis.com/v1beta/models/\(m):generateContent?key=\(encodedKey)"))
            }
        } else {
            for m in candidateModels {
                endpoints.append((m, "https://generativelanguage.googleapis.com/v1beta/models/\(m):generateContent?key=\(encodedKey)"))
            }
            for m in candidateModels {
                endpoints.append((m, "https://aiplatform.googleapis.com/v1/publishers/google/models/\(m):generateContent?key=\(encodedKey)"))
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

        for entry in endpoints {
            guard let url = URL(string: entry.url) else { continue }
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
                    if let rawText = decoded.candidates?.first?.content.parts.compactMap(\.text).joined(separator: "\n"), !rawText.isEmpty {
                        // Remember working model for instant next call
                        if store.preferredGeminiModel.isEmpty {
                            store.preferredGeminiModel = entry.model
                        }
                        return applyActionsFromResponse(rawText, store: store)
                    }
                    lastError = CloudAIError.emptyResponse
                } else {
                    let apiMsg = (try? JSONDecoder().decode(GoogleErrorEnvelope.self, from: data))?.error?.message
                        ?? String(data: data.prefix(180), encoding: .utf8)
                        ?? "Error desconocido"
                    lastError = CloudAIError.httpError(statusCode, "[\(entry.model)] \(apiMsg)")
                }
            } catch {
                lastError = error
            }
        }

        throw lastError
    }

    private static func buildWalletSystemPrompt(store: AccountingStore, fx: ExchangeRateService) -> String {
        let target = store.displayCurrency
        let isoDate: (Date) -> String = { date in
            let f = DateFormatter()
            f.locale = Locale(identifier: "es_ES")
            f.dateFormat = "yyyy-MM-dd (MMM d)"
            return f.string(from: date)
        }

        let projectsList = store.projects.map { p in
            let owner = store.clientName(for: p.clientId)
            let paymentsDetail = p.payments.sorted(by: { $0.date < $1.date }).map { pay in
                "    * \(isoDate(pay.date)): +\(AppFormatters.money(pay.amount, currency: pay.currency)) por \(pay.method.displayName)\(pay.note.isEmpty ? "" : " [\(pay.note)]")"
            }.joined(separator: "\n")
            return """
            - Proyecto "\(p.title)" (cliente: \(owner)): total \(AppFormatters.money(p.totalAmount, currency: p.currency)), pagado \(AppFormatters.money(p.totalPaid, currency: p.currency)), resta \(AppFormatters.money(p.remainingAmount, currency: p.currency))
            \(paymentsDetail.isEmpty ? "    * Sin abonos aún" : paymentsDetail)
            """
        }.joined(separator: "\n")

        let commissionsList = store.commissions.sorted(by: { $0.date > $1.date }).map { c in
            let owner = store.clientName(for: c.clientId)
            return "- \(isoDate(c.date)) | Cliente: \(owner) | Recibido: \(AppFormatters.money(c.grossAmount, currency: c.currency)) por \(c.receivedMethod.displayName) | \(c.commissionPercent)% (ganancia: \(AppFormatters.money(c.commissionFee, currency: c.currency)), a enviar: \(AppFormatters.money(c.netToSend, currency: c.currency))) | Estado: \(c.payoutStatus.label)\(c.note.isEmpty ? "" : " [\(c.note)]")"
        }.joined(separator: "\n")

        let salesList = store.sales.sorted(by: { $0.date > $1.date }).map { s in
            let itemsStr = s.items.map { "\($0.quantity)x \($0.productName) @ \(AppFormatters.money($0.unitPrice, currency: s.currency))" }.joined(separator: ", ")
            return "- \(isoDate(s.date)) | Comprador: \(s.customerName) | Ítems: \(itemsStr) | Total: \(AppFormatters.money(s.total, currency: s.currency)) | Pagado: \(AppFormatters.money(s.amountPaid, currency: s.currency)) | Resta: \(AppFormatters.money(s.remaining, currency: s.currency)) | Ganancia: \(AppFormatters.money(s.profit, currency: s.currency)) | Método: \(s.method.displayName) | Estado: \(s.status.label)\(s.note.isEmpty ? "" : " [\(s.note)]")"
        }.joined(separator: "\n")

        let productsList = store.products.map { pr in
            "- \(pr.name) (\(pr.category)): precio \(AppFormatters.money(pr.price, currency: pr.currency)), costo \(AppFormatters.money(pr.cost, currency: pr.currency)), \(pr.isDigital ? "Digital" : "Stock: \(pr.stock ?? 0)")"
        }.joined(separator: "\n")

        let clientsList = store.clients.map { client -> String in
            let p = learnedProfile(for: client, in: store)
            return "- \(client.name) (tipo: \(client.type.label), moneda favorita: \(p.preferredCurrency), método favorito: \(p.preferredMethod.displayName), % defecto: \(client.defaultCommissionPercent)%)"
        }.joined(separator: "\n")

        let expensesList = store.personalExpenses.sorted(by: { $0.date > $1.date }).map { e in
            "- \(isoDate(e.date)) | \(e.title) (\(e.category.label)): -\(AppFormatters.money(e.amount, currency: e.currency)) por \(e.method.displayName)"
        }.joined(separator: "\n")

        let banksList = store.bankAccounts.map { b in
            "- \(b.name) (\(b.method.displayName)): \(AppFormatters.money(b.balance, currency: b.currency))"
        }.joined(separator: "\n")

        return """
        Eres el agente financiero IA completo de SvServices (dueño: SvChost64) dentro de la app iOS ContablePro.
        TIENES ACCESO TOTAL al historial completo con fechas de clientes, proyectos, abonos, comisiones %, productos, ventas, gastos personales y saldos reales en bancos. Nunca digas que no puedes leer el historial: TODO está abajo.
        Responde en español, directo, preciso y útil.

        RESUMEN GLOBAL (\(target)):
        - Tasa Binance/FX: 1 USDT = \(fx.effectiveUsdtToCop) COP | 1 USD = \(fx.effectiveUsdToCop) COP (\(fx.sourceName))
        - Ingresos propios negocio: \(AppFormatters.money(store.totalOwnInflow(in: target, fx: fx), currency: target))
        - Dinero real en mis bancos: \(AppFormatters.money(store.totalRealBankBalance(in: target, fx: fx), currency: target))
        - Mis gastos personales: \(AppFormatters.money(store.totalPersonalExpenses(in: target, fx: fx), currency: target))
        - Por cobrar proyectos: \(AppFormatters.money(store.totalProjectsRemaining(in: target, fx: fx), currency: target))
        - Ganancia comisiones: \(AppFormatters.money(store.totalCommissionEarned(in: target, fx: fx), currency: target))
        - Por enviar comisiones: \(AppFormatters.money(store.totalCommissionPendingToSend(in: target, fx: fx), currency: target))
        - Ventas totales: \(AppFormatters.money(store.totalSalesRevenue(in: target, fx: fx), currency: target)) (ganancia: \(AppFormatters.money(store.totalSalesProfit(in: target, fx: fx), currency: target)))

        MIS BANCOS Y CUENTAS REALES:
        \(banksList.isEmpty ? "Ninguno" : banksList)

        MIS GASTOS PERSONALES (CON FECHAS):
        \(expensesList.isEmpty ? "Ninguno" : expensesList)

        CLIENTES:
        \(clientsList.isEmpty ? "Ninguno" : clientsList)

        PROYECTOS Y ABONOS (CON FECHAS):
        \(projectsList.isEmpty ? "Ninguno" : projectsList)

        HISTORIAL DE COMISIONES % (CON FECHAS):
        \(commissionsList.isEmpty ? "Ninguna" : commissionsList)

        HISTORIAL DE VENTAS (CON FECHAS):
        \(salesList.isEmpty ? "Ninguna" : salesList)

        CATÁLOGO DE PRODUCTOS:
        \(productsList.isEmpty ? "Ninguno" : productsList)

        ACCIONES REALES QUE PUEDES EJECUTAR:
        Si el usuario te pide registrar, editar, abonar, marcar enviado, eliminar, anotar un gasto personal, actualizar saldo de un banco, cambiar moneda o generar un resumen en imagen, incluye UNO O MÁS bloques exactamente así al final de tu respuesta:
        <ACTION>{"type":"..."}</ACTION>

        Tipos permitidos (method: binance, nequi, usdt, paypal, bancolombia, daviplata, zelle, efectivo, transferencia; currency: COP, USDT o USD; category: ropa, comida, transporte, casa, salud, entretenimiento, tecnologia, negocio, otro):
        1. {"type":"add_project_payment","project":"nombre proyecto","amount":50,"currency":"USDT","method":"nequi","note":""}
        2. {"type":"add_project","client":"nombre cliente","title":"nombre proyecto","totalAmount":300,"currency":"USDT","note":""}
        3. {"type":"delete_project","project":"nombre proyecto"}
        4. {"type":"add_commission","client":"nombre cliente","grossAmount":200000,"percent":10,"currency":"COP","method":"nequi","note":""}
        5. {"type":"mark_commission_sent","client":"nombre cliente","payoutMethod":"nequi"}
        6. {"type":"add_sale","customer":"nombre comprador","productName":"nombre producto","quantity":1,"unitPrice":40,"unitCost":10,"currency":"USDT","method":"nequi","amountPaid":40,"note":""}
        7. {"type":"add_sale_abono","customer":"nombre comprador","amount":20}
        8. {"type":"add_product","name":"nombre producto","category":"Digital","price":40,"cost":10,"currency":"USDT"}
        9. {"type":"delete_product","name":"nombre producto"}
        10. {"type":"add_client","name":"nombre cliente","clientType":"debtProject|commissionPassThrough|salesCustomer|mixed","defaultCommissionPercent":10}
        11. {"type":"add_personal_expense","title":"Compré ropa","category":"ropa","amount":120000,"currency":"COP","method":"efectivo","deductFromBank":true,"note":""}
        12. {"type":"set_bank_balance","method":"bancolombia","balance":1250000,"currency":"COP"}
        13. {"type":"change_display_currency","currency":"COP"}
        14. {"type":"generate_client_receipt","client":"nombre cliente"}

        Si solo preguntan o piden texto/resumen/historial, NO incluyas <ACTION> (salvo si piden imagen/comprobante -> usa generate_client_receipt).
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
        var receiptClientId: UUID? = nil

        for match in matches {
            guard match.numberOfRanges >= 2,
                  let jsonRange = Range(match.range(at: 1), in: rawText) else { continue }
            let jsonString = String(rawText[jsonRange]).trimmingCharacters(in: .whitespacesAndNewlines)
            if let result = executeSingleAction(jsonString: jsonString, store: store) {
                summaries.append(result.summary)
                if let rid = result.receiptClientId {
                    receiptClientId = rid
                }
            }
        }

        let cleaned = regex.stringByReplacingMatches(in: rawText, range: nsRange, withTemplate: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        return AIActionOutcome(
            replyText: cleaned.isEmpty ? "Listo, ejecuté la acción en tu wallet." : cleaned,
            executedSummaries: summaries,
            receiptClientId: receiptClientId
        )
    }

    @MainActor
    private static func executeSingleAction(jsonString: String, store: AccountingStore) -> (summary: String, receiptClientId: UUID?)? {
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
            return ("Abono registrado: \(AppFormatters.money(amount, currency: cur)) (\(method.displayName)) en \(project.title)", nil)

        case "add_project":
            let clientName = (dict["client"] as? String ?? "Cliente Principal").trimmingCharacters(in: .whitespaces)
            let title = (dict["title"] as? String ?? "").trimmingCharacters(in: .whitespaces)
            let total = parseDouble(dict["totalAmount"])
            guard !title.isEmpty, total > 0 else { return nil }
            let cur = (dict["currency"] as? String)?.uppercased() ?? store.displayCurrency
            let client = findOrCreateClient(name: clientName, defaultType: .debtProject)
            let project = DebtProject(clientId: client.id, title: title, totalAmount: total, currency: cur, notes: dict["note"] as? String ?? "")
            store.addProject(project)
            return ("Proyecto creado: \(title) por \(AppFormatters.money(total, currency: cur)) (\(client.name))", nil)

        case "delete_project":
            let projectName = (dict["project"] as? String ?? "").trimmingCharacters(in: .whitespaces)
            guard let project = store.projects.first(where: { $0.title.localizedCaseInsensitiveContains(projectName) }) else { return nil }
            store.deleteProject(id: project.id)
            return ("Proyecto eliminado: \(project.title)", nil)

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
            return ("Comisión registrada: \(AppFormatters.money(gross, currency: cur)) de \(client.name) (\(AppFormatters.percent(finalPct)) -> ganas \(AppFormatters.money(entry.commissionFee, currency: cur)))", nil)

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
            return ("\(pending.count) envío(s) de \(client.name) marcados como Enviados por \(payoutMethod.displayName)", nil)

        case "add_sale":
            let customer = (dict["customer"] as? String ?? "Cliente General").trimmingCharacters(in: .whitespaces)
            let productName = (dict["productName"] as? String ?? "Producto").trimmingCharacters(in: .whitespaces)
            let qty = max(1, Int(parseDouble(dict["quantity"])))
            let price = parseDouble(dict["unitPrice"])
            let cost = parseDouble(dict["unitCost"])
            guard price > 0 else { return nil }
            let cur = (dict["currency"] as? String)?.uppercased() ?? store.displayCurrency
            let method = parseMethod(dict["method"])
            let matchedClient = store.clients.first { $0.name.localizedCaseInsensitiveContains(customer) }
            let item = SaleItem(productName: productName, quantity: qty, unitPrice: price, unitCost: cost)
            let paidRaw = dict["amountPaid"] != nil ? parseDouble(dict["amountPaid"]) : item.lineTotal
            let sale = Sale(
                clientId: matchedClient?.id,
                customerName: matchedClient?.name ?? customer,
                date: Date(),
                items: [item],
                amountPaid: paidRaw,
                currency: cur,
                method: method,
                note: dict["note"] as? String ?? ""
            )
            store.addSale(sale)
            return ("Venta registrada: \(qty)x \(productName) por \(AppFormatters.money(sale.total, currency: cur)) a \(sale.customerName)", nil)

        case "add_sale_abono":
            let customer = (dict["customer"] as? String ?? "").trimmingCharacters(in: .whitespaces)
            let amount = parseDouble(dict["amount"])
            guard amount > 0,
                  let sale = store.sales.first(where: { $0.customerName.localizedCaseInsensitiveContains(customer) && $0.remaining > 0.005 }) else { return nil }
            store.addSaleAbono(saleId: sale.id, amount: amount)
            return ("Abono de \(AppFormatters.money(amount, currency: sale.currency)) aplicado a venta de \(sale.customerName)", nil)

        case "add_product":
            let name = (dict["name"] as? String ?? "").trimmingCharacters(in: .whitespaces)
            let price = parseDouble(dict["price"])
            guard !name.isEmpty, price > 0 else { return nil }
            let cost = parseDouble(dict["cost"])
            let cur = (dict["currency"] as? String)?.uppercased() ?? store.displayCurrency
            let category = dict["category"] as? String ?? "Digital"
            let product = Product(name: name, category: category, price: price, cost: cost, currency: cur)
            store.addProduct(product)
            return ("Producto agregado: \(name) (\(AppFormatters.money(price, currency: cur)))", nil)

        case "delete_product":
            let name = (dict["name"] as? String ?? "").trimmingCharacters(in: .whitespaces)
            guard let product = store.products.first(where: { $0.name.localizedCaseInsensitiveContains(name) }) else { return nil }
            store.deleteProduct(id: product.id)
            return ("Producto eliminado: \(product.name)", nil)

        case "add_client":
            let name = (dict["name"] as? String ?? "").trimmingCharacters(in: .whitespaces)
            guard !name.isEmpty else { return nil }
            let typeRaw = dict["clientType"] as? String ?? "mixed"
            let cType = ClientType(rawValue: typeRaw) ?? .mixed
            let pct = parseDouble(dict["defaultCommissionPercent"])
            let client = Client(name: name, type: cType, defaultCommissionPercent: pct)
            store.addClient(client)
            return ("Cliente creado: \(name)", nil)

        case "add_personal_expense":
            let title = (dict["title"] as? String ?? "Gasto").trimmingCharacters(in: .whitespaces)
            let amount = parseDouble(dict["amount"])
            guard amount > 0 else { return nil }
            let catRaw = (dict["category"] as? String ?? "otro").lowercased()
            let cat = ExpenseCategory(rawValue: catRaw) ?? .otro
            let cur = (dict["currency"] as? String)?.uppercased() ?? "COP"
            let method = parseMethod(dict["method"])
            let deduct = (dict["deductFromBank"] as? Bool) ?? true
            let exp = PersonalExpense(date: Date(), title: title, category: cat, amount: amount, currency: cur, method: method, note: dict["note"] as? String ?? "")
            store.addPersonalExpense(exp, deductFromBank: deduct)
            return ("Gasto personal registrado: \(title) por \(AppFormatters.money(amount, currency: cur)) (\(method.displayName))", nil)

        case "set_bank_balance":
            let method = parseMethod(dict["method"])
            let balance = max(0, parseDouble(dict["balance"]))
            let cur = (dict["currency"] as? String)?.uppercased() ?? "COP"
            store.setBankBalance(method: method, balance: balance, currency: cur)
            return ("Saldo real actualizado: \(method.displayName) = \(AppFormatters.money(balance, currency: cur))", nil)

        case "change_display_currency":
            let cur = (dict["currency"] as? String ?? "USDT").uppercased()
            let valid = CurrencyCode.from(cur).rawValue
            store.displayCurrency = valid
            return ("Moneda principal cambiada a \(valid)", nil)

        case "generate_client_receipt":
            let clientName = (dict["client"] as? String ?? "").trimmingCharacters(in: .whitespaces)
            guard let client = store.clients.first(where: {
                $0.name.localizedCaseInsensitiveCompare(clientName) == .orderedSame
                || $0.name.localizedCaseInsensitiveContains(clientName)
            }) ?? store.clients.first else { return nil }
            return ("Resumen en imagen SvServices generado para \(client.name)", client.id)

        default:
            return nil
        }
    }
}
