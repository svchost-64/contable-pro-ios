import SwiftUI
import UIKit

/// High-resolution branded statement card rendered to PNG via ImageRenderer for sharing with clients.
struct ClientStatementCard: View {
    let client: Client
    let projects: [DebtProject]
    let commissions: [CommissionEntry]
    let sales: [Sale]
    let fx: ExchangeRateService
    let displayCurrency: String
    let generatedAt: Date

    private var totalProjectsPaid: Double {
        let sum = projects.reduce(0.0) { acc, p in
            acc + p.payments.reduce(0.0) { $0 + fx.convert($1.amount, from: $1.currency, to: displayCurrency) }
        }
        return AccountingMath.roundCurrency(sum, currency: CurrencyCode.from(displayCurrency))
    }

    private var totalProjectsRemaining: Double {
        let sum = projects.reduce(0.0) { acc, p in
            let tot = fx.convert(p.totalAmount, from: p.currency, to: displayCurrency)
            let paid = p.payments.reduce(0.0) { $0 + fx.convert($1.amount, from: $1.currency, to: displayCurrency) }
            return acc + max(0, tot - paid)
        }
        return AccountingMath.roundCurrency(sum, currency: CurrencyCode.from(displayCurrency))
    }

    private var totalCommissionsGross: Double {
        let sum = commissions.reduce(0.0) { $0 + fx.convert($1.grossAmount, from: $1.currency, to: displayCurrency) }
        return AccountingMath.roundCurrency(sum, currency: CurrencyCode.from(displayCurrency))
    }

    private var totalCommissionsPending: Double {
        let sum = commissions.filter { $0.payoutStatus == .pending }
            .reduce(0.0) { $0 + fx.convert($1.netToSend, from: $1.currency, to: displayCurrency) }
        return AccountingMath.roundCurrency(sum, currency: CurrencyCode.from(displayCurrency))
    }

    private var totalSalesPaid: Double {
        let sum = sales.reduce(0.0) { $0 + fx.convert($1.amountPaid, from: $1.currency, to: displayCurrency) }
        return AccountingMath.roundCurrency(sum, currency: CurrencyCode.from(displayCurrency))
    }

    private var totalSalesRemaining: Double {
        let sum = sales.reduce(0.0) { $0 + fx.convert($1.remaining, from: $1.currency, to: displayCurrency) }
        return AccountingMath.roundCurrency(sum, currency: CurrencyCode.from(displayCurrency))
    }

    var body: some View {
        ZStack {
            // Deep obsidian fintech background
            LinearGradient(
                colors: [
                    Color(red: 0.05, green: 0.06, blue: 0.11),
                    Color(red: 0.08, green: 0.09, blue: 0.16),
                    Color(red: 0.04, green: 0.05, blue: 0.09)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            // Diagonal subtle watermark layer: SvChost64
            watermarkOverlay

            VStack(alignment: .leading, spacing: 16) {
                // Brand Header: SvServices
                HStack(alignment: .center) {
                    HStack(spacing: 10) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(
                                    LinearGradient(
                                        colors: [AppTheme.accent, AppTheme.accentPurple],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    )
                                )
                                .frame(width: 42, height: 42)
                            Text("Sv")
                                .font(.system(size: 18, weight: .black, design: .rounded))
                                .foregroundStyle(.white)
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            Text("SvServices")
                                .font(.system(size: 20, weight: .black, design: .rounded))
                                .foregroundStyle(.white)
                            Text("ESTADO DE CUENTA OFICIAL")
                                .font(.system(size: 9, weight: .bold))
                                .tracking(1.6)
                                .foregroundStyle(AppTheme.accent)
                        }
                    }

                    Spacer()

                    VStack(alignment: .trailing, spacing: 2) {
                        Text(AppFormatters.fullDate(generatedAt))
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.white.opacity(0.8))
                        Text("by SvChost64")
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .foregroundStyle(AppTheme.accentPurple)
                    }
                }

                // Client Banner
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("CLIENTE")
                            .font(.system(size: 9, weight: .bold))
                            .tracking(1.2)
                            .foregroundStyle(.white.opacity(0.55))
                        Text(client.name)
                            .font(.title3.weight(.bold))
                            .foregroundStyle(.white)
                    }
                    Spacer()
                    Text(client.type.label)
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(AppTheme.accent)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(AppTheme.accent.opacity(0.16), in: Capsule())
                }
                .padding(14)
                .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Color.white.opacity(0.10), lineWidth: 1))

                // Projects Section
                if !projects.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        sectionLabel("PROYECTOS Y ABONOS")

                        ForEach(projects) { project in
                            VStack(alignment: .leading, spacing: 8) {
                                HStack {
                                    Text(project.title)
                                        .font(.subheadline.weight(.bold))
                                        .foregroundStyle(.white)
                                    Spacer()
                                    Text("Total: \(AppFormatters.money(project.totalAmount, currency: project.currency))")
                                        .font(.caption.weight(.bold))
                                        .foregroundStyle(.white.opacity(0.85))
                                }

                                StyledProgressBar(
                                    progress: project.progress,
                                    tint: project.isPaidOff ? AppTheme.success : AppTheme.accent,
                                    height: 6
                                )

                                ForEach(project.payments.sorted(by: { $0.date < $1.date })) { payment in
                                    HStack(spacing: 8) {
                                        PaymentMethodIcon(method: payment.method, size: 22)
                                        Text(AppFormatters.shortMonthDay(payment.date))
                                            .font(.caption2.weight(.semibold))
                                            .foregroundStyle(.white.opacity(0.75))
                                            .frame(width: 48, alignment: .leading)
                                        Text(payment.method.displayName)
                                            .font(.caption2)
                                            .foregroundStyle(.white.opacity(0.65))
                                        Spacer()
                                        Text("+\(AppFormatters.money(payment.amount, currency: payment.currency))")
                                            .font(.caption2.weight(.bold))
                                            .foregroundStyle(AppTheme.success)
                                    }
                                }

                                Divider().overlay(Color.white.opacity(0.10))

                                HStack {
                                    Text("Pagado: \(AppFormatters.money(project.totalPaid, currency: project.currency))")
                                        .font(.caption2.weight(.bold))
                                        .foregroundStyle(AppTheme.success)
                                    Spacer()
                                    Text("Resta: \(AppFormatters.money(project.remainingAmount, currency: project.currency))")
                                        .font(.caption2.weight(.bold))
                                        .foregroundStyle(project.isPaidOff ? AppTheme.success : AppTheme.warning)
                                }
                            }
                            .padding(12)
                            .background(Color.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color.white.opacity(0.08), lineWidth: 1))
                        }
                    }
                }

                // Commissions Section
                if !commissions.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        sectionLabel("MOVIMIENTOS POR COMISIÓN %")

                        VStack(spacing: 8) {
                            ForEach(commissions.sorted(by: { $0.date > $1.date })) { entry in
                                HStack(spacing: 8) {
                                    PaymentMethodIcon(method: entry.receivedMethod, size: 24)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text("\(AppFormatters.shortMonthDay(entry.date)) • \(entry.receivedMethod.displayName) (\(AppFormatters.percent(entry.commissionPercent)))")
                                            .font(.caption2.weight(.semibold))
                                            .foregroundStyle(.white)
                                        Text("Recibido: \(AppFormatters.money(entry.grossAmount, currency: entry.currency)) • A enviar: \(AppFormatters.money(entry.netToSend, currency: entry.currency))")
                                            .font(.system(size: 10))
                                            .foregroundStyle(.white.opacity(0.65))
                                    }
                                    Spacer()
                                    Text(entry.payoutStatus == .sent ? "Enviado" : "Pend.")
                                        .font(.system(size: 9, weight: .bold))
                                        .foregroundStyle(entry.payoutStatus == .sent ? AppTheme.success : AppTheme.warning)
                                        .padding(.horizontal, 7)
                                        .padding(.vertical, 3)
                                        .background((entry.payoutStatus == .sent ? AppTheme.success : AppTheme.warning).opacity(0.18), in: Capsule())
                                }
                            }
                        }
                        .padding(12)
                        .background(Color.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                }

                // Sales Section
                if !sales.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        sectionLabel("HISTORIAL DE VENTAS")

                        VStack(spacing: 8) {
                            ForEach(sales.sorted(by: { $0.date > $1.date })) { sale in
                                HStack(spacing: 8) {
                                    PaymentMethodIcon(method: sale.method, size: 24)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text("\(AppFormatters.shortMonthDay(sale.date)) • \(sale.items.map { "\($0.quantity)x \($0.productName)" }.joined(separator: ", "))")
                                            .font(.caption2.weight(.semibold))
                                            .foregroundStyle(.white)
                                            .lineLimit(2)
                                        Text("Pagado: \(AppFormatters.money(sale.amountPaid, currency: sale.currency)) • \(sale.status.label)")
                                            .font(.system(size: 10))
                                            .foregroundStyle(.white.opacity(0.65))
                                    }
                                    Spacer()
                                    Text(AppFormatters.money(sale.total, currency: sale.currency))
                                        .font(.caption2.weight(.bold))
                                        .foregroundStyle(AppTheme.accent)
                                }
                            }
                        }
                        .padding(12)
                        .background(Color.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                }

                // Grand Totals Summary Box
                HStack(spacing: 10) {
                    if !projects.isEmpty || !sales.isEmpty {
                        summaryBox(
                            title: "Total Enviado",
                            value: AppFormatters.money(totalProjectsPaid + totalSalesPaid, currency: displayCurrency),
                            tint: AppTheme.success
                        )
                        summaryBox(
                            title: "Saldo Pendiente",
                            value: AppFormatters.money(totalProjectsRemaining + totalSalesRemaining, currency: displayCurrency),
                            tint: (totalProjectsRemaining + totalSalesRemaining) > 0.01 ? AppTheme.warning : AppTheme.success
                        )
                    }
                    if !commissions.isEmpty {
                        summaryBox(
                            title: "Comisión Recibida",
                            value: AppFormatters.money(totalCommissionsGross, currency: displayCurrency),
                            tint: AppTheme.accent
                        )
                        summaryBox(
                            title: "Por Liquidar",
                            value: AppFormatters.money(totalCommissionsPending, currency: displayCurrency),
                            tint: totalCommissionsPending > 0.01 ? AppTheme.warning : AppTheme.success
                        )
                    }
                }

                // Footer Stamp
                HStack {
                    Text("SvServices • Sistema Contable")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.45))
                    Spacer()
                    Text("Marca verificada: SvChost64")
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.55))
                }
                .padding(.top, 4)
            }
            .padding(20)
        }
        .frame(width: 400)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(
                    LinearGradient(
                        colors: [AppTheme.accent.opacity(0.55), AppTheme.accentPurple.opacity(0.35)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1.5
                )
        )
    }

    private var watermarkOverlay: some View {
        VStack(spacing: 48) {
            ForEach(0..<6, id: \.self) { row in
                HStack(spacing: 36) {
                    ForEach(0..<3, id: \.self) { _ in
                        Text(row % 2 == 0 ? "SvChost64" : "SvServices")
                            .font(.system(size: 20, weight: .black, design: .monospaced))
                            .foregroundStyle(Color.white.opacity(0.045))
                            .rotationEffect(.degrees(-24))
                    }
                }
            }
        }
        .allowsHitTesting(false)
    }

    private func sectionLabel(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 10, weight: .bold))
            .tracking(1.2)
            .foregroundStyle(AppTheme.accent)
    }

    private func summaryBox(title: String, value: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(.white.opacity(0.6))
            Text(value)
                .font(.caption.weight(.bold))
                .foregroundStyle(tint)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

/// Interactive preview & 1-tap Share / Copy PNG sheet for any client's branded statement.
struct ClientStatementSheet: View {
    @Environment(AccountingStore.self) private var store
    @Environment(ExchangeRateService.self) private var fx
    @Environment(\.dismiss) private var dismiss

    let clientId: UUID

    @State private var renderedImage: UIImage? = nil
    @State private var shareURL: URL? = nil
    @State private var copiedNotice = false

    private var client: Client {
        store.client(for: clientId) ?? Client(name: "Cliente")
    }

    private var clientProjects: [DebtProject] {
        store.projects.filter { $0.clientId == clientId }
    }

    private var clientCommissions: [CommissionEntry] {
        store.commissions.filter { $0.clientId == clientId }
    }

    private var clientSales: [Sale] {
        store.sales.filter {
            $0.clientId == clientId || $0.customerName.localizedCaseInsensitiveCompare(client.name) == .orderedSame
        }
    }

    private var statementCard: ClientStatementCard {
        ClientStatementCard(
            client: client,
            projects: clientProjects,
            commissions: clientCommissions,
            sales: clientSales,
            fx: fx,
            displayCurrency: store.displayCurrency,
            generatedAt: Date()
        )
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    statementCard
                        .scaleEffect(0.92)
                        .frame(maxWidth: .infinity)

                    VStack(spacing: 10) {
                        if let shareURL {
                            ShareLink(item: shareURL) {
                                Label("Compartir Imagen (WhatsApp / Telegram / Fotos)", systemImage: "square.and.arrow.up.fill")
                                    .font(.subheadline.weight(.bold))
                                    .foregroundStyle(.white)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 13)
                                    .background(
                                        LinearGradient(colors: [AppTheme.accent, AppTheme.accentPurple], startPoint: .leading, endPoint: .trailing),
                                        in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    )
                            }
                        }

                        HStack(spacing: 10) {
                            Button {
                                if let img = renderedImage {
                                    UIPasteboard.general.image = img
                                    flashCopied()
                                }
                            } label: {
                                Label("Copiar Imagen", systemImage: "photo.on.rectangle")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(.white)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 11)
                                    .background(AppTheme.surfaceElevated, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            }
                            .buttonStyle(.plain)

                            Button {
                                UIPasteboard.general.string = store.formattedStatement(forClient: clientId)
                                flashCopied()
                            } label: {
                                Label("Copiar Texto", systemImage: "doc.on.doc")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(.white)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 11)
                                    .background(AppTheme.surfaceElevated, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 16)
                }
                .padding(.vertical, 12)
            }
            .background(AppTheme.background.ignoresSafeArea())
            .navigationTitle("Resumen SvServices")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cerrar") { dismiss() }
                }
            }
            .overlay(alignment: .top) {
                if copiedNotice {
                    Text("¡Copiado al portapapeles!")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(AppTheme.success, in: Capsule())
                        .padding(.top, 8)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }
            }
            .onAppear {
                renderToPNG()
            }
        }
    }

    @MainActor
    private func renderToPNG() {
        let renderer = ImageRenderer(content: statementCard)
        renderer.scale = 3.0
        if let image = renderer.uiImage {
            self.renderedImage = image
            if let data = image.pngData() {
                let safeName = client.name.replacingOccurrences(of: " ", with: "_")
                let url = FileManager.default.temporaryDirectory
                    .appendingPathComponent("SvServices_\(safeName)_Resumen.png")
                try? data.write(to: url, options: .atomic)
                self.shareURL = url
            }
        }
    }

    private func flashCopied() {
        withAnimation { copiedNotice = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
            withAnimation { copiedNotice = false }
        }
    }
}
