import SwiftUI

struct DashboardView: View {
    @Environment(AccountingStore.self) private var store
    @Binding var selectedTab: MainTab

    @State private var showQuickPaymentSheet = false
    @State private var showQuickCommissionSheet = false
    @State private var showQuickSaleSheet = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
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
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        selectedTab = .accounts
                    } label: {
                        Image(systemName: "person.2.circle.fill")
                            .font(.title3)
                            .foregroundStyle(AppTheme.accent)
                    }
                }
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
        }
    }

    private var heroBalanceCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Ingresos Propios Recibidos")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.white.opacity(0.72))
                    Text(AppFormatters.money(store.totalOwnInflow))
                        .font(.system(size: 32, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                        .minimumScaleFactor(0.7)
                        .lineLimit(1)
                }
                Spacer()
                Image(systemName: "sparkles")
                    .font(.title2)
                    .foregroundStyle(AppTheme.accent)
                    .padding(10)
                    .background(Color.white.opacity(0.08), in: Circle())
            }

            Divider().overlay(Color.white.opacity(0.12))

            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("En Cuentas")
                        .font(.caption2)
                        .foregroundStyle(.white.opacity(0.65))
                    Text(AppFormatters.money(store.totalNetCashInAccounts))
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.white)
                }
                Spacer()
                VStack(alignment: .leading, spacing: 3) {
                    Text("Por Cobrar")
                        .font(.caption2)
                        .foregroundStyle(.white.opacity(0.65))
                    Text(AppFormatters.money(store.totalProjectsRemaining + store.totalSalesPending))
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(AppTheme.warning)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 3) {
                    Text("Por Enviar (%)")
                        .font(.caption2)
                        .foregroundStyle(.white.opacity(0.65))
                    Text(AppFormatters.money(store.totalCommissionPendingToSend))
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(store.totalCommissionPendingToSend > 0 ? AppTheme.danger : AppTheme.success)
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
        HStack(spacing: 10) {
            quickActionButton(title: "Abono", icon: "plus.circle.fill", tint: AppTheme.success) {
                showQuickPaymentSheet = true
            }
            quickActionButton(title: "Comisión %", icon: "percent", tint: AppTheme.accentPurple) {
                showQuickCommissionSheet = true
            }
            quickActionButton(title: "Venta", icon: "cart.badge.plus", tint: AppTheme.accent) {
                showQuickSaleSheet = true
            }
        }
    }

    private func quickActionButton(title: String, icon: String, tint: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(tint)
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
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
                    title: "Proyectos Activos",
                    value: AppFormatters.money(store.totalProjectsRemaining),
                    subtitle: "Pagado: \(AppFormatters.compactAmount(store.totalProjectsPaid))$ / \(AppFormatters.compactAmount(store.totalProjectsValue))$",
                    icon: "folder.fill",
                    tint: AppTheme.warning
                )
            }
            .buttonStyle(.plain)

            Button { selectedTab = .commissions } label: {
                MetricMiniCard(
                    title: "Ganancia Comisiones",
                    value: AppFormatters.money(store.totalCommissionEarned),
                    subtitle: "Por enviar: \(AppFormatters.compactAmount(store.totalCommissionPendingToSend))$",
                    icon: "percent",
                    tint: AppTheme.accentPurple
                )
            }
            .buttonStyle(.plain)

            Button { selectedTab = .sales } label: {
                MetricMiniCard(
                    title: "Ventas Totales",
                    value: AppFormatters.money(store.totalSalesRevenue),
                    subtitle: "Ganancia: \(AppFormatters.compactAmount(store.totalSalesProfit))$",
                    icon: "bag.fill",
                    tint: AppTheme.accent
                )
            }
            .buttonStyle(.plain)

            Button { selectedTab = .accounts } label: {
                MetricMiniCard(
                    title: "Clientes & Productos",
                    value: "\(store.clients.count) Clientes",
                    subtitle: "\(store.products.count) productos en catálogo",
                    icon: "person.2.fill",
                    tint: AppTheme.success
                )
            }
            .buttonStyle(.plain)
        }
    }

    private var paymentMethodsStrip: some View {
        let activeMethods = store.methodSummaries().filter { $0.txCount > 0 }
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Saldos por Método de Pago")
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
                                    Text(AppFormatters.money(item.net))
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
