import SwiftUI

struct DashboardView: View {
    @Environment(AccountingStore.self) private var store
    @Environment(ExchangeRateService.self) private var fx
    @Binding var selectedTab: MainTab

    @State private var showQuickPaymentSheet = false
    @State private var showQuickCommissionSheet = false
    @State private var showQuickSaleSheet = false
    @State private var showQuickExpenseSheet = false
    @State private var showSmartCaptureSheet = false
    @State private var showAISheet = false
    @State private var showStatsSheet = false

    private var cur: String { store.displayCurrency }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    currencyAndRateBar
                    heroBalanceCard
                    quickActionsRow
                    kpiGrid
                    paymentMethodsStrip
                    recentActivitySection
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
            .background(AppTheme.background.ignoresSafeArea())
            .navigationTitle("ContablePro")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        showAISheet = true
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "sparkles")
                            Text("IA")
                                .font(.caption.weight(.bold))
                        }
                        .foregroundStyle(.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(
                            LinearGradient(colors: [AppTheme.accentPurple, AppTheme.accent], startPoint: .leading, endPoint: .trailing),
                            in: Capsule()
                        )
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    HStack(spacing: 12) {
                        Button {
                            showStatsSheet = true
                        } label: {
                            Image(systemName: "chart.bar.xaxis")
                                .font(.body.weight(.semibold))
                                .foregroundStyle(AppTheme.success)
                        }
                        Button {
                            selectedTab = .accounts
                        } label: {
                            Image(systemName: "person.2.circle.fill")
                                .font(.title3)
                                .foregroundStyle(AppTheme.accent)
                        }
                    }
                }
            }
            .sheet(isPresented: $showAISheet) {
                WalletAIView()
            }
            .sheet(isPresented: $showStatsSheet) {
                StatisticsView()
            }
            .sheet(isPresented: $showQuickPaymentSheet) {
                if let firstProject = store.projects.first {
                    AddProjectPaymentSheet(projectId: firstProject.id, allowProjectSelection: true)
                } else {
                    AddProjectSheet()
                }
            }
            .sheet(isPresented: $showQuickCommissionSheet) {
                AddCommissionSheet()
            }
            .sheet(isPresented: $showQuickSaleSheet) {
                AddSaleSheet()
            }
            .sheet(isPresented: $showQuickExpenseSheet) {
                PersonalExpenseEditorSheet(existing: nil)
            }
            .sheet(isPresented: $showSmartCaptureSheet) {
                AutomationHubView()
            }
        }
    }

    private var currencyAndRateBar: some View {
        HStack(spacing: 10) {
            // Display currency switcher
            HStack(spacing: 4) {
                ForEach(CurrencyCode.allCases) { code in
                    let selected = store.displayCurrency == code.rawValue
                    Button {
                        store.displayCurrency = code.rawValue
                    } label: {
                        Text(code.rawValue)
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(selected ? .white : .secondary)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 5)
                            .background(selected ? AppTheme.accent : Color.clear, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(3)
            .background(AppTheme.surface, in: Capsule())

            Spacer()

            // Live Binance FX Pill
            Button {
                Task { await fx.refreshRates() }
            } label: {
                HStack(spacing: 5) {
                    if fx.isLoading {
                        ProgressView().scaleEffect(0.65)
                    } else {
                        Image(systemName: "arrow.triangle.2.circlepath")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(AppTheme.warning)
                    }
                    Text("1 USDT = \(AppFormatters.compactAmount(fx.effectiveUsdtToCop, currency: "COP")) COP")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.9))
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(
                    Capsule()
                        .fill(AppTheme.surface)
                        .overlay(Capsule().stroke(AppTheme.warning.opacity(0.4), lineWidth: 1))
                )
            }
            .buttonStyle(.plain)
        }
    }

    private var heroBalanceCard: some View {
        let ownInflow = store.totalOwnInflow(in: cur, fx: fx)
        let netCash = store.totalNetCashInAccounts(in: cur, fx: fx)
        let receivable = store.totalProjectsRemaining(in: cur, fx: fx) + store.totalSalesPending(in: cur, fx: fx)
        let toSend = store.totalCommissionPendingToSend(in: cur, fx: fx)

        return VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Ingresos Propios Recibidos (\(cur))")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.white.opacity(0.72))
                    Text(AppFormatters.money(ownInflow, currency: cur))
                        .font(.system(size: 30, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                        .minimumScaleFactor(0.65)
                        .lineLimit(1)
                }
                Spacer()
                Button {
                    showAISheet = true
                } label: {
                    Image(systemName: "sparkles")
                        .font(.title2)
                        .foregroundStyle(AppTheme.accent)
                        .padding(10)
                        .background(Color.white.opacity(0.08), in: Circle())
                }
            }

            Divider().overlay(Color.white.opacity(0.12))

            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("En Cuentas")
                        .font(.caption2)
                        .foregroundStyle(.white.opacity(0.65))
                    Text(AppFormatters.money(netCash, currency: cur))
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
                Spacer()
                VStack(alignment: .leading, spacing: 3) {
                    Text("Por Cobrar")
                        .font(.caption2)
                        .foregroundStyle(.white.opacity(0.65))
                    Text(AppFormatters.money(receivable, currency: cur))
                        .font(.caption.weight(.bold))
                        .foregroundStyle(AppTheme.warning)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 3) {
                    Text("Por Enviar (%)")
                        .font(.caption2)
                        .foregroundStyle(.white.opacity(0.65))
                    Text(AppFormatters.money(toSend, currency: cur))
                        .font(.caption.weight(.bold))
                        .foregroundStyle(toSend > 0 ? AppTheme.danger : AppTheme.success)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
            }
        }
        .padding(20)
        .background(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(AppTheme.heroGradient)
                .overlay(
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .stroke(AppTheme.accent.opacity(0.35), lineWidth: 1.2)
                )
        )
    }

    private var quickActionsRow: some View {
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                quickActionButton(title: "Abono", icon: "plus.circle.fill", tint: AppTheme.success) {
                    showQuickPaymentSheet = true
                }
                quickActionButton(title: "Comisión", icon: "percent", tint: AppTheme.accentPurple) {
                    showQuickCommissionSheet = true
                }
                quickActionButton(title: "Venta", icon: "cart.badge.plus", tint: AppTheme.accent) {
                    showQuickSaleSheet = true
                }
                quickActionButton(title: "Gasto", icon: "tshirt.fill", tint: AppTheme.danger) {
                    showQuickExpenseSheet = true
                }
            }

            Button {
                showSmartCaptureSheet = true
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "bolt.badge.checkmark.fill")
                        .foregroundStyle(AppTheme.warning)
                    Text("Captura Automática (Atajos iOS + Binance API)")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.white)
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(AppTheme.surface)
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .stroke(AppTheme.warning.opacity(0.32), lineWidth: 1)
                        )
                )
            }
            .buttonStyle(.plain)
        }
    }

    private func quickActionButton(title: String, icon: String, tint: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(tint)
                Text(title)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(AppTheme.surface)
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .stroke(tint.opacity(0.35), lineWidth: 1)
                    )
            )
        }
        .buttonStyle(.plain)
    }

    private var kpiGrid: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
            Button { selectedTab = .projects } label: {
                MetricMiniCard(
                    title: "Proyectos por Cobrar",
                    value: AppFormatters.money(store.totalProjectsRemaining(in: cur, fx: fx), currency: cur),
                    subtitle: "Pagado: \(AppFormatters.compactAmount(store.totalProjectsPaid(in: cur, fx: fx), currency: cur)) \(cur)",
                    icon: "folder.fill",
                    tint: AppTheme.warning
                )
            }
            .buttonStyle(.plain)

            Button { selectedTab = .commissions } label: {
                MetricMiniCard(
                    title: "Ganancia Comisiones",
                    value: AppFormatters.money(store.totalCommissionEarned(in: cur, fx: fx), currency: cur),
                    subtitle: "Por enviar: \(AppFormatters.compactAmount(store.totalCommissionPendingToSend(in: cur, fx: fx), currency: cur)) \(cur)",
                    icon: "percent",
                    tint: AppTheme.accentPurple
                )
            }
            .buttonStyle(.plain)

            Button { selectedTab = .sales } label: {
                MetricMiniCard(
                    title: "Ventas Totales",
                    value: AppFormatters.money(store.totalSalesRevenue(in: cur, fx: fx), currency: cur),
                    subtitle: "Ganancia: \(AppFormatters.compactAmount(store.totalSalesProfit(in: cur, fx: fx), currency: cur)) \(cur)",
                    icon: "bag.fill",
                    tint: AppTheme.accent
                )
            }
            .buttonStyle(.plain)

            Button { selectedTab = .accounts } label: {
                MetricMiniCard(
                    title: "Mis Bancos / Gastos",
                    value: AppFormatters.money(store.totalRealBankBalance(in: cur, fx: fx), currency: cur),
                    subtitle: "Gastos: \(AppFormatters.compactAmount(store.totalPersonalExpenses(in: cur, fx: fx), currency: cur)) \(cur)",
                    icon: "building.columns.fill",
                    tint: AppTheme.success
                )
            }
            .buttonStyle(.plain)
        }
    }

    private var paymentMethodsStrip: some View {
        let activeMethods = store.methodSummaries(in: cur, fx: fx).filter { $0.txCount > 0 }
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Saldos por Método (\(cur))")
                    .font(.headline)
                    .foregroundStyle(.white)
                Spacer()
                Button("Ver todos") {
                    selectedTab = .accounts
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(AppTheme.accent)
            }

            if activeMethods.isEmpty {
                Text("Aún no hay movimientos registrados.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .glassCard()
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 12) {
                        ForEach(activeMethods) { item in
                            HStack(spacing: 10) {
                                PaymentMethodIcon(method: item.method, size: 38)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.method.displayName)
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(.secondary)
                                    Text(AppFormatters.money(item.net, currency: item.currency))
                                        .font(.subheadline.weight(.bold))
                                        .foregroundStyle(.white)
                                    Text("\(item.txCount) mov.")
                                        .font(.caption2)
                                        .foregroundStyle(item.method.brandPrimary)
                                }
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 12)
                            .background(
                                RoundedRectangle(cornerRadius: 16, style: .continuous)
                                    .fill(AppTheme.surface)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                                            .stroke(item.method.brandPrimary.opacity(0.35), lineWidth: 1)
                                    )
                            )
                        }
                    }
                }
            }
        }
    }

    private var recentActivitySection: some View {
        let recent = Array(store.recentActivity.prefix(8))
        return VStack(alignment: .leading, spacing: 10) {
            Text("Movimientos Recientes")
                .font(.headline)
                .foregroundStyle(.white)

            if recent.isEmpty {
                EmptyStateCard(
                    icon: "tray",
                    title: "Sin movimientos",
                    message: "Registra un abono, una comisión o una venta para ver el historial aquí."
                )
            } else {
                VStack(spacing: 4) {
                    ForEach(recent) { item in
                        ActivityRowView(item: item)
                        if item.id != recent.last?.id {
                            Divider().overlay(AppTheme.border)
                        }
                    }
                }
                .glassCard(padding: 14)
            }
        }
    }
}
