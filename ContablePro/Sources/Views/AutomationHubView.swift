import SwiftUI
import UserNotifications

/// Unified Automation Hub: Direct Binance Read-Only API Sync + Silent Background iOS Shortcuts (AppIntents).
struct AutomationHubView: View {
    @Environment(AccountingStore.self) private var store
    @Environment(BinanceSyncService.self) private var binance
    @Environment(\.dismiss) private var dismiss

    enum Tab: String, CaseIterable, Identifiable {
        case auto = "Auto iOS (Atajos)"
        case binanceSync = "Binance API"
        var id: String { rawValue }
    }

    @State private var activeTab: Tab = .auto
    @State private var notifGranted = false
    @State private var selectedProjectId: UUID? = nil
    @State private var importFeedback: String? = nil

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                Picker("Modo", selection: $activeTab) {
                    ForEach(Tab.allCases) { tab in
                        Text(tab.rawValue).tag(tab)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 16)
                .padding(.top, 8)

                ScrollView {
                    VStack(spacing: 16) {
                        if activeTab == .auto {
                            iosShortcutsSection
                        } else {
                            binanceSyncSection
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 24)
                }
            }
            .background(AppTheme.background.ignoresSafeArea())
            .navigationTitle("Captura Automática")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cerrar") { dismiss() }
                }
            }
            .onAppear {
                selectedProjectId = store.projects.first?.id
                checkNotificationStatus()
            }
        }
    }

    // MARK: - Tab 1: Zero-Paste Automatic Capture via Native AppIntents + Apple Shortcuts

    private var iosShortcutsSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 10) {
                    Image(systemName: "bolt.badge.checkmark.fill")
                        .font(.title2)
                        .foregroundStyle(AppTheme.success)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("100% Automático sin Copiar ni Pegar")
                            .font(.headline)
                            .foregroundStyle(.white)
                        Text("Así es como las apps de iOS capturan pagos del banco en segundo plano.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                Text("ContablePro ya incluye acciones nativas de iOS (AppIntents) que se ejecutan en segundo plano sin abrir la app cuando te llega un SMS, correo de Nequi/Binance/Bancolombia o una compra de Apple Pay.")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.85))
            }
            .glassCard()

            // Notification permission button
            Button {
                requestNotificationPermission()
            } label: {
                HStack {
                    Image(systemName: notifGranted ? "bell.badge.fill" : "bell.slash.fill")
                        .foregroundStyle(notifGranted ? AppTheme.success : AppTheme.warning)
                    Text(notifGranted ? "Alertas de confirmación activas" : "Activar alerta cuando se registre un pago")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.white)
                    Spacer()
                    StatusChip(text: notifGranted ? "Listo" : "Activar", tint: notifGranted ? AppTheme.success : AppTheme.warning)
                }
                .glassCard(padding: 14)
            }
            .buttonStyle(.plain)

            // Step-by-step for SMS / Email (Nequi, Bancolombia, Daviplata, Binance)
            VStack(alignment: .leading, spacing: 10) {
                Text("Configurar en 30 segundos (Nequi / Bancolombia / Binance)")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.white)

                stepRow(num: "1", text: "Abre la app Atajos (Shortcuts) de tu iPhone → pestaña Automatización → +.")
                stepRow(num: "2", text: "Elige Correo electrónico (para Binance/Bancolombia/PayPal) o Mensaje (para SMS de Nequi/Bancolombia/Daviplata). Filtra por remitente o palabra \"Recibiste\" / \"Binance\" y marca Ejecutar inmediatamente.")
                stepRow(num: "3", text: "Agrega la acción de ContablePro: \"Registrar Pago o Gasto Automático\" y pásale el contenido del mensaje o correo. ¡Listo! Cada vez que llegue un pago, ContablePro lo guarda solo y te avisa.")
            }
            .glassCard()

            // Step-by-step for Apple Pay
            VStack(alignment: .leading, spacing: 10) {
                Text("Automático con Apple Pay (Mis Gastos)")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.white)

                stepRow(num: "1", text: "En Atajos → Automatización → + → Transacción (Wallet / Apple Pay) → Ejecutar inmediatamente.")
                stepRow(num: "2", text: "Agrega la acción \"Registrar Compra Apple Pay\" de ContablePro conectando Comercio y Monto. Cada pago con tu iPhone se anota solo en Mis Gastos y se descuenta de tu banco.")
            }
            .glassCard()
        }
    }

    private func stepRow(num: String, text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text(num)
                .font(.caption2.weight(.black))
                .foregroundStyle(.white)
                .frame(width: 22, height: 22)
                .background(AppTheme.accent, in: Circle())
            Text(text)
                .font(.caption)
                .foregroundStyle(.white.opacity(0.88))
        }
    }

    // MARK: - Tab 2: Direct Binance Read-Only API Sync

    private var binanceSyncSection: some View {
        @Bindable var binanceBindable = binance

        return VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    PaymentMethodIcon(method: .binance, size: 38)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Sincronización Directa Binance")
                            .font(.headline)
                            .foregroundStyle(.white)
                        Text("Lee tus ingresos reales de Binance Pay y Depósitos USDT (API Solo Lectura).")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }

                SecureField("Binance API Key (Solo Lectura)", text: $binanceBindable.apiKey)
                    .font(.caption)
                    .padding(10)
                    .background(AppTheme.surfaceElevated, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .foregroundStyle(.white)

                SecureField("Binance API Secret", text: $binanceBindable.apiSecret)
                    .font(.caption)
                    .padding(10)
                    .background(AppTheme.surfaceElevated, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .foregroundStyle(.white)

                if !store.projects.isEmpty {
                    Picker("Importar a proyecto", selection: $selectedProjectId) {
                        ForEach(store.projects) { p in
                            Text(p.title).tag(Optional(p.id))
                        }
                    }
                    .font(.caption)
                    .tint(AppTheme.accent)
                }

                Button {
                    Task { await binance.syncIncomingPayments() }
                } label: {
                    HStack {
                        if binance.isSyncing {
                            ProgressView().tint(.black)
                        } else {
                            Image(systemName: "arrow.triangle.2.circlepath")
                        }
                        Text(binance.isSyncing ? "Sincronizando..." : "Sincronizar Pagos de Binance")
                            .font(.subheadline.weight(.bold))
                    }
                    .foregroundStyle(.black)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(PaymentMethod.binance.brandPrimary, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)
                .disabled(binance.isSyncing)

                if let msg = binance.statusMessage {
                    Text(msg)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(AppTheme.warning)
                }

                if let fb = importFeedback {
                    Text(fb)
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(AppTheme.success)
                }
            }
            .glassCard()

            if !binance.fetchedTransactions.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Pagos Detectados en Binance (\(binance.fetchedTransactions.count))")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.white)

                    ForEach(binance.fetchedTransactions) { tx in
                        let alreadyImported = binance.importedTxIds.contains(tx.id)
                        HStack(spacing: 10) {
                            PaymentMethodIcon(method: .binance, size: 34)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("+\(AppFormatters.money(tx.amount, currency: tx.currency))")
                                    .font(.subheadline.weight(.bold))
                                    .foregroundStyle(AppTheme.success)
                                Text("\(tx.source) • \(tx.senderNote) • \(AppFormatters.shortMonthDay(tx.date))")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            if alreadyImported {
                                StatusChip(text: "Importado", tint: AppTheme.success)
                            } else {
                                Button("Importar") {
                                    importBinanceTx(tx)
                                }
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(AppTheme.accent, in: Capsule())
                                .buttonStyle(.plain)
                            }
                        }
                        .glassCard(padding: 12)
                    }
                }
            }
        }
    }

    private func importBinanceTx(_ tx: BinanceIncomingTx) {
        if let pid = selectedProjectId ?? store.projects.first?.id {
            let payment = ProjectPayment(
                date: tx.date,
                amount: tx.amount,
                currency: tx.currency,
                method: .binance,
                note: "\(tx.source): \(tx.senderNote)"
            )
            store.addPayment(payment, toProject: pid)
            binance.markImported(tx.id)
            importFeedback = "Importado +\(AppFormatters.money(tx.amount, currency: tx.currency)) desde Binance."
        }
    }

    private func checkNotificationStatus() {
        UNUserNotificationCenter.current().getNotificationSettings { settings in
            DispatchQueue.main.async {
                notifGranted = settings.authorizationStatus == .authorized
            }
        }
    }

    private func requestNotificationPermission() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { granted, _ in
            DispatchQueue.main.async {
                notifGranted = granted
            }
        }
    }
}
