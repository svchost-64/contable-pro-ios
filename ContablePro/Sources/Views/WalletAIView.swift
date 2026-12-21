import SwiftUI

struct WalletAIView: View {
    @Environment(AccountingStore.self) private var store
    @Environment(ExchangeRateService.self) private var fx
    @Environment(\.dismiss) private var dismiss

    struct ChatMessage: Identifiable {
        let id = UUID()
        let isUser: Bool
        let text: String
        var actionsExecuted: [String] = []
    }

    @State private var convAmountText = "100"
    @State private var convFrom: CurrencyCode = .usdt
    @State private var convTo: CurrencyCode = .cop
    @State private var manualRateText = ""

    @State private var promptText = ""
    @State private var messages: [ChatMessage] = []
    @State private var isThinking = false
    @State private var showAISettings = false
    @State private var receiptClientId: UUID? = nil
    @State private var connectionTestStatus: String? = nil

    private var convertedAmount: Double {
        let raw = Double(convAmountText.replacingOccurrences(of: ",", with: ".")) ?? 0
        return fx.convert(raw, from: convFrom.rawValue, to: convTo.rawValue)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    liveConverterCard
                    learnedHabitsSection
                    insightsSection
                    chatSection
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
            .background(AppTheme.background.ignoresSafeArea())
            .navigationTitle("IA Wallet & Binance FX")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cerrar") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showAISettings = true
                    } label: {
                        Image(systemName: "gearshape.fill")
                    }
                }
            }
            .sheet(isPresented: $showAISettings) {
                aiSettingsSheet
            }
            .sheet(isPresented: Binding(get: { receiptClientId != nil }, set: { if !$0 { receiptClientId = nil } })) {
                if let cid = receiptClientId {
                    ClientStatementSheet(clientId: cid)
                }
            }
        }
    }

    // MARK: - Live Binance Converter

    private var liveConverterCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Conversor Real (Binance / FX)")
                        .font(.headline)
                        .foregroundStyle(.white)
                    Text("1 USDT = \(AppFormatters.money(fx.effectiveUsdtToCop, currency: "COP")) • \(fx.manualUsdtCopOverride != nil ? "Manual" : fx.sourceName)")
                        .font(.caption2)
                        .foregroundStyle(AppTheme.warning)
                }
                Spacer()
                Button {
                    Task { await fx.refreshRates() }
                } label: {
                    if fx.isLoading {
                        ProgressView().scaleEffect(0.8)
                    } else {
                        Image(systemName: "arrow.triangle.2.circlepath")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(AppTheme.accent)
                            .padding(8)
                            .background(AppTheme.accent.opacity(0.16), in: Circle())
                    }
                }
            }

            HStack(spacing: 10) {
                TextField("Monto", text: $convAmountText)
                    .keyboardType(.decimalPad)
                    .padding(10)
                    .background(AppTheme.surfaceElevated, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .foregroundStyle(.white)

                Picker("De", selection: $convFrom) {
                    ForEach(CurrencyCode.allCases) { c in
                        Text(c.rawValue).tag(c)
                    }
                }
                .pickerStyle(.menu)

                Button {
                    let tmp = convFrom
                    convFrom = convTo
                    convTo = tmp
                } label: {
                    Image(systemName: "arrow.left.arrow.right")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.white)
                        .padding(8)
                        .background(AppTheme.accent, in: Circle())
                }

                Picker("A", selection: $convTo) {
                    ForEach(CurrencyCode.allCases) { c in
                        Text(c.rawValue).tag(c)
                    }
                }
                .pickerStyle(.menu)
            }

            HStack {
                Text("Resultado:")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Text(AppFormatters.money(convertedAmount, currency: convTo.rawValue))
                    .font(.title3.weight(.bold))
                    .foregroundStyle(AppTheme.success)
            }
        }
        .glassCard()
    }

    // MARK: - Learned Client Profiles

    private var learnedHabitsSection: some View {
        let profiles = store.clients.map { WalletIntelligenceEngine.learnedProfile(for: $0, in: store) }
        return VStack(alignment: .leading, spacing: 10) {
            Text("Lo que la IA aprendió de tus clientes")
                .font(.headline)
                .foregroundStyle(.white)

            if profiles.isEmpty {
                Text("Agrega clientes y movimientos para que la IA aprenda sus monedas y métodos favoritos.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .glassCard()
            } else {
                ForEach(profiles) { profile in
                    HStack(spacing: 12) {
                        PaymentMethodIcon(method: profile.preferredMethod, size: 38)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(profile.clientName)
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(.white)
                            Text("Moneda top: \(profile.preferredCurrency) • Método top: \(profile.preferredMethod.displayName)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            if let pct = profile.averageCommissionPercent {
                                Text("Comisión habitual: \(AppFormatters.percent(pct))")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(AppTheme.accentPurple)
                            }
                        }
                        Spacer()
                        StatusChip(text: "\(profile.transactionCount) mov.", tint: AppTheme.accent)
                    }
                    .glassCard(padding: 12)
                }
            }
        }
    }

    // MARK: - Insights

    private var insightsSection: some View {
        let insights = WalletIntelligenceEngine.generateInsights(store: store, fx: fx)
        return VStack(alignment: .leading, spacing: 10) {
            Text("Alertas e Insights Inteligentes")
                .font(.headline)
                .foregroundStyle(.white)

            ForEach(insights) { insight in
                let tint: Color = switch insight.tone {
                case .positive: AppTheme.success
                case .warning: AppTheme.warning
                case .info: AppTheme.accent
                }

                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: insight.icon)
                        .foregroundStyle(tint)
                        .font(.subheadline.weight(.bold))
                        .padding(8)
                        .background(tint.opacity(0.16), in: Circle())

                    VStack(alignment: .leading, spacing: 3) {
                        Text(insight.title)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)
                        Text(insight.detail)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                }
                .glassCard(padding: 12)
            }
        }
    }

    // MARK: - Chat Section

    private var chatSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Chat Inteligente con tu Wallet")
                    .font(.headline)
                    .foregroundStyle(.white)
                Spacer()
                StatusChip(
                    text: store.geminiApiKey.isEmpty ? "IA Local" : "Gemini Conectado",
                    tint: store.geminiApiKey.isEmpty ? AppTheme.accent : AppTheme.success
                )
            }

            VStack(alignment: .leading, spacing: 10) {
                ForEach(messages) { msg in
                    VStack(alignment: msg.isUser ? .trailing : .leading, spacing: 6) {
                        HStack {
                            if msg.isUser { Spacer(minLength: 32) }
                            Text(msg.text)
                                .font(.caption)
                                .foregroundStyle(.white)
                                .padding(10)
                                .background(
                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                        .fill(msg.isUser ? AppTheme.accent : AppTheme.surfaceElevated)
                                )
                            if !msg.isUser { Spacer(minLength: 32) }
                        }

                        ForEach(msg.actionsExecuted, id: \.self) { actionText in
                            HStack(spacing: 6) {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundStyle(AppTheme.success)
                                Text(actionText)
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(AppTheme.success)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(AppTheme.success.opacity(0.14), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        }
                    }
                }

                if isThinking {
                    HStack(spacing: 6) {
                        ProgressView().scaleEffect(0.75)
                        Text("Pensando...")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }

                HStack(spacing: 8) {
                    TextField("Ej: Registra 50000 COP de Juan al 10% por Nequi", text: $promptText)
                        .font(.caption)
                        .padding(10)
                        .background(AppTheme.surfaceElevated, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .foregroundStyle(.white)

                    Button {
                        sendMessage()
                    } label: {
                        Image(systemName: "arrow.up.circle.fill")
                            .font(.title2)
                            .foregroundStyle(AppTheme.accent)
                    }
                    .disabled(promptText.trimmingCharacters(in: .whitespaces).isEmpty || isThinking)
                }
            }
            .glassCard(padding: 14)
        }
    }

    // MARK: - AI & Rate Settings Sheet

    private var aiSettingsSheet: some View {
        NavigationStack {
            Form {
                Section("Tasa USDT / COP") {
                    HStack {
                        Text("Tasa actual")
                        Spacer()
                        Text(AppFormatters.money(fx.effectiveUsdtToCop, currency: "COP"))
                            .foregroundStyle(AppTheme.warning)
                    }
                    TextField("Fijar tasa manual (vacío = Binance auto)", text: $manualRateText)
                        .keyboardType(.decimalPad)
                    Button("Guardar tasa manual / auto") {
                        let parsed = Double(manualRateText.replacingOccurrences(of: ",", with: "."))
                        fx.setManualRate(parsed)
                    }
                    Button("Actualizar desde Binance ahora") {
                        fx.setManualRate(nil)
                        manualRateText = ""
                        Task { await fx.refreshRates() }
                    }
                }

                Section("Gemini API Key (Opcional)") {
                    SecureField("Pega tu Gemini API Key aquí", text: Binding(
                        get: { store.geminiApiKey },
                        set: { store.geminiApiKey = $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                    ))
                    TextField("Modelo (vacío = auto-detectar el mejor)", text: Binding(
                        get: { store.preferredGeminiModel },
                        set: { store.preferredGeminiModel = $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                    ))
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)

                    Button("Auto-detectar modelo compatible") {
                        connectionTestStatus = "Buscando modelos disponibles..."
                        Task {
                            let found = await WalletIntelligenceEngine.discoverAvailableModels(apiKey: store.geminiApiKey)
                            if let first = found.first {
                                store.preferredGeminiModel = first
                                connectionTestStatus = "Conectado: \(first) (\(found.count) modelos disponibles)"
                            } else {
                                store.preferredGeminiModel = ""
                                connectionTestStatus = "No se listaron modelos. Se probarán automáticamente al chatear."
                            }
                        }
                    }
                    .disabled(store.geminiApiKey.isEmpty)

                    if let status = connectionTestStatus {
                        Text(status)
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(AppTheme.success)
                    }

                    Text("Deja el campo Modelo vacío para que la app detecte automáticamente el modelo activo en tu API key.")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Ajustes IA y Tasas")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Listo") { showAISettings = false }
                }
            }
            .onAppear {
                if let manual = fx.manualUsdtCopOverride {
                    manualRateText = AppFormatters.compactAmount(manual, currency: "USDT")
                }
            }
        }
    }

    private func sendMessage() {
        let q = promptText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return }
        let priorHistory = messages.map { AIChatTurn(isUser: $0.isUser, text: $0.text) }
        promptText = ""
        messages.append(ChatMessage(isUser: true, text: q))

        let apiKey = store.geminiApiKey
        if apiKey.isEmpty {
            let reply = WalletIntelligenceEngine.answerLocally(question: q, store: store, fx: fx)
            messages.append(ChatMessage(isUser: false, text: reply))
        } else {
            isThinking = true
            Task {
                defer { isThinking = false }
                do {
                    let outcome = try await WalletIntelligenceEngine.askCloudGemini(
                        question: q,
                        history: priorHistory,
                        apiKey: apiKey,
                        store: store,
                        fx: fx
                    )
                    messages.append(ChatMessage(
                        isUser: false,
                        text: outcome.replyText,
                        actionsExecuted: outcome.executedSummaries
                    ))
                    if let cid = outcome.receiptClientId {
                        receiptClientId = cid
                    }
                } catch {
                    let fallback = WalletIntelligenceEngine.answerLocally(question: q, store: store, fx: fx)
                    messages.append(ChatMessage(isUser: false, text: "\(fallback)\n\n(Modo local — detalle API: \(error.localizedDescription))"))
                }
            }
        }
    }
}
