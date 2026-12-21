import SwiftUI
import Charts

struct StatisticsView: View {
    @Environment(AccountingStore.self) private var store
    @Environment(ExchangeRateService.self) private var fx
    @Environment(\.dismiss) private var dismiss

    private var cur: String { store.displayCurrency }

    struct ModuleMetric: Identifiable {
        let id = UUID()
        let name: String
        let collected: Double
        let pending: Double
        let color: Color
    }

    struct ClientRanking: Identifiable {
        let id: UUID
        let name: String
        let totalVolume: Double
        let txCount: Int
        let topMethod: PaymentMethod
    }

    private var moduleMetrics: [ModuleMetric] {
        [
            ModuleMetric(
                name: "Proyectos",
                collected: store.totalProjectsPaid(in: cur, fx: fx),
                pending: store.totalProjectsRemaining(in: cur, fx: fx),
                color: AppTheme.warning
            ),
            ModuleMetric(
                name: "Comisiones",
                collected: store.totalCommissionEarned(in: cur, fx: fx),
                pending: store.totalCommissionPendingToSend(in: cur, fx: fx),
                color: AppTheme.accentPurple
            ),
            ModuleMetric(
                name: "Ventas",
                collected: store.totalSalesCollected(in: cur, fx: fx),
                pending: store.totalSalesPending(in: cur, fx: fx),
                color: AppTheme.accent
            )
        ]
    }

    private var topClients: [ClientRanking] {
        store.clients.map { client in
            let projPaid = store.projects
                .filter { $0.clientId == client.id }
                .flatMap(\.payments)
                .reduce(0.0) { $0 + fx.convert($1.amount, from: $1.currency, to: cur) }

            let commGross = store.commissions
                .filter { $0.clientId == client.id }
                .reduce(0.0) { $0 + fx.convert($1.grossAmount, from: $1.currency, to: cur) }

            let salesPaid = store.sales
                .filter { $0.clientId == client.id || $0.customerName.localizedCaseInsensitiveCompare(client.name) == .orderedSame }
                .reduce(0.0) { $0 + fx.convert($1.amountPaid, from: $1.currency, to: cur) }

            let profile = WalletIntelligenceEngine.learnedProfile(for: client, in: store)
            let total = AccountingMath.roundCurrency(projPaid + commGross + salesPaid, currency: CurrencyCode.from(cur))
            return ClientRanking(
                id: client.id,
                name: client.name,
                totalVolume: total,
                txCount: profile.transactionCount,
                topMethod: profile.preferredMethod
            )
        }
        .sorted { $0.totalVolume > $1.totalVolume }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    chartCard
                    moduleTableCard
                    paymentMethodsTableCard
                    clientsTableCard
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
            .background(AppTheme.background.ignoresSafeArea())
            .navigationTitle("Estadísticas (\(cur))")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cerrar") { dismiss() }
                }
            }
        }
    }

    private var chartCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Ingresos Recibidos por Módulo")
                .font(.headline)
                .foregroundStyle(.white)

            Chart(moduleMetrics) { item in
                BarMark(
                    x: .value("Módulo", item.name),
                    y: .value("Monto", item.collected)
                )
                .foregroundStyle(item.color.gradient)
                .cornerRadius(8)
            }
            .frame(height: 190)
            .chartYAxis {
                AxisMarks(position: .leading)
            }
        }
        .glassCard()
    }

    private var moduleTableCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Tabla Resumen por Módulo")
                .font(.headline)
                .foregroundStyle(.white)

            HStack {
                Text("Módulo").frame(maxWidth: .infinity, alignment: .leading)
                Text("Recibido").frame(maxWidth: .infinity, alignment: .trailing)
                Text("Pendiente").frame(maxWidth: .infinity, alignment: .trailing)
            }
            .font(.caption2.weight(.bold))
            .foregroundStyle(.secondary)

            Divider().overlay(AppTheme.border)

            ForEach(moduleMetrics) { row in
                HStack {
                    HStack(spacing: 6) {
                        Circle().fill(row.color).frame(width: 8, height: 8)
                        Text(row.name)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.white)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    Text(AppFormatters.money(row.collected, currency: cur))
                        .font(.caption.weight(.bold))
                        .foregroundStyle(AppTheme.success)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .frame(maxWidth: .infinity, alignment: .trailing)

                    Text(AppFormatters.money(row.pending, currency: cur))
                        .font(.caption.weight(.bold))
                        .foregroundStyle(row.pending > 0.01 ? AppTheme.warning : .secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
                .padding(.vertical, 4)
            }
        }
        .glassCard()
    }

    private var paymentMethodsTableCard: some View {
        let active = store.methodSummaries(in: cur, fx: fx).filter { $0.txCount > 0 }
        let totalInflow = max(0.01, active.reduce(0.0) { $0 + $1.inflow })

        return VStack(alignment: .leading, spacing: 10) {
            Text("Participación por Método de Pago")
                .font(.headline)
                .foregroundStyle(.white)

            if active.isEmpty {
                Text("Sin movimientos registrados.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(active) { item in
                    let pct = min(1.0, max(0.0, item.inflow / totalInflow))
                    VStack(spacing: 6) {
                        HStack(spacing: 10) {
                            PaymentMethodIcon(method: item.method, size: 28)
                            Text(item.method.displayName)
                                .font(.caption.weight(.bold))
                                .foregroundStyle(.white)
                            Spacer()
                            Text("\(Int((pct * 100).rounded()))%")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(item.method.brandPrimary)
                            Text(AppFormatters.money(item.net, currency: cur))
                                .font(.caption.weight(.bold))
                                .foregroundStyle(.white)
                        }
                        StyledProgressBar(progress: pct, tint: item.method.brandPrimary, height: 6)
                    }
                    .padding(.vertical, 3)
                }
            }
        }
        .glassCard()
    }

    private var clientsTableCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Ranking de Clientes")
                .font(.headline)
                .foregroundStyle(.white)

            if topClients.isEmpty {
                Text("Sin clientes aún.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(topClients) { row in
                    HStack(spacing: 10) {
                        PaymentMethodIcon(method: row.topMethod, size: 30)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(row.name)
                                .font(.caption.weight(.bold))
                                .foregroundStyle(.white)
                            Text("\(row.txCount) mov. • Top: \(row.topMethod.displayName)")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text(AppFormatters.money(row.totalVolume, currency: cur))
                            .font(.caption.weight(.bold))
                            .foregroundStyle(AppTheme.success)
                    }
                    .padding(.vertical, 3)
                }
            }
        }
        .glassCard()
    }
}
