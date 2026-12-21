import Foundation
import Observation

@Observable
final class AccountingStore {
    var clients: [Client] = []
    var projects: [DebtProject] = []
    var commissions: [CommissionEntry] = []
    var products: [Product] = []
    var sales: [Sale] = []
    var lastError: String?

    private let storageURL: URL

    init(storageURL: URL? = nil, seedIfEmpty: Bool = true) {
        if let storageURL {
            self.storageURL = storageURL
        } else {
            let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
                ?? URL(fileURLWithPath: NSTemporaryDirectory())
            self.storageURL = docs.appendingPathComponent("contable_pro_data_v1.json")
        }

        if !loadFromDisk() && seedIfEmpty {
            seedInitialUserLedger()
            saveToDisk()
        }
    }

    // MARK: - Persistence

    @discardableResult
    func loadFromDisk() -> Bool {
        guard FileManager.default.fileExists(atPath: storageURL.path) else { return false }
        do {
            let data = try Data(contentsOf: storageURL)
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            let snapshot = try decoder.decode(BackupSnapshot.self, from: data)
            self.clients = snapshot.clients
            self.projects = snapshot.projects
            self.commissions = snapshot.commissions
            self.products = snapshot.products
            self.sales = snapshot.sales
            self.lastError = nil
            return true
        } catch {
            self.lastError = "No se pudo leer el archivo local: \(error.localizedDescription)"
            return false
        }
    }

    func saveToDisk() {
        do {
            let data = try exportJSONData()
            try data.write(to: storageURL, options: [.atomic, .completeFileProtection])
            self.lastError = nil
        } catch {
            self.lastError = "No se pudo guardar localmente: \(error.localizedDescription)"
        }
    }

    func exportJSONData() throws -> Data {
        let snapshot = BackupSnapshot(
            schemaVersion: 1,
            exportedAt: Date(),
            clients: clients,
            projects: projects,
            commissions: commissions,
            products: products,
            sales: sales
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(snapshot)
    }

    func importJSONData(_ data: Data) throws {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let snapshot = try decoder.decode(BackupSnapshot.self, from: data)
        self.clients = snapshot.clients
        self.projects = snapshot.projects
        self.commissions = snapshot.commissions
        self.products = snapshot.products
        self.sales = snapshot.sales
        saveToDisk()
    }

    func resetToInitialSeed() {
        seedInitialUserLedger()
        saveToDisk()
    }

    // MARK: - Initial Seed (User's Real Current Balance)

    private func seedInitialUserLedger() {
        let principalClientId = UUID()
        let principalClient = Client(
            id: principalClientId,
            name: "Cliente Principal",
            alias: "Proyectos iOS / Juegos",
            contact: "",
            type: .debtProject,
            defaultCommissionPercent: 0,
            notes: "Saldo inicial cargado con proyectos Brawl Stars y 8BP IOS.",
            createdAt: Self.makeDate(year: 2026, month: 11, day: 30)
        )

        let brawlStars = DebtProject(
            clientId: principalClientId,
            title: "Brawl Stars",
            totalAmount: 300.0,
            currency: "USDT",
            category: "Proyecto",
            notes: "",
            createdAt: Self.makeDate(year: 2026, month: 11, day: 30),
            payments: [
                ProjectPayment(date: Self.makeDate(year: 2026, month: 11, day: 30), amount: 50.0, currency: "USDT", method: .binance),
                ProjectPayment(date: Self.makeDate(year: 2026, month: 12, day: 12), amount: 5.0, currency: "USDT", method: .nequi),
                ProjectPayment(date: Self.makeDate(year: 2026, month: 12, day: 13), amount: 3.6, currency: "USDT", method: .nequi),
                ProjectPayment(date: Self.makeDate(year: 2026, month: 12, day: 15), amount: 5.2, currency: "USDT", method: .nequi)
            ]
        )

        let eightBallPool = DebtProject(
            clientId: principalClientId,
            title: "8BP IOS",
            totalAmount: 350.0,
            currency: "USDT",
            category: "Proyecto iOS",
            notes: "",
            createdAt: Self.makeDate(year: 2026, month: 12, day: 17),
            payments: [
                ProjectPayment(date: Self.makeDate(year: 2026, month: 12, day: 17), amount: 7.0, currency: "USDT", method: .nequi),
                ProjectPayment(date: Self.makeDate(year: 2026, month: 12, day: 17), amount: 200.0, currency: "USDT", method: .binance),
                ProjectPayment(date: Self.makeDate(year: 2026, month: 12, day: 18), amount: 7.0, currency: "USDT", method: .nequi),
                ProjectPayment(date: Self.makeDate(year: 2026, month: 12, day: 20), amount: 5.5, currency: "USDT", method: .nequi),
                ProjectPayment(date: Self.makeDate(year: 2026, month: 12, day: 20), amount: 18.0, currency: "USDT", method: .nequi)
            ]
        )

        self.clients = [principalClient]
        self.projects = [brawlStars, eightBallPool]
        self.commissions = []
        self.products = []
        self.sales = []
    }

    static func makeDate(year: Int, month: Int, day: Int) -> Date {
        var components = DateComponents()
        components.year = year
        components.month = month
        components.day = day
        components.hour = 12
        return Calendar.current.date(from: components) ?? Date()
    }

    // MARK: - Client Operations

    func client(for id: UUID?) -> Client? {
        guard let id else { return nil }
        return clients.first { $0.id == id }
    }

    func clientName(for id: UUID?, fallback: String = "Sin cliente") -> String {
        client(for: id)?.name ?? fallback
    }

    func addClient(_ client: Client) {
        clients.append(client)
        saveToDisk()
    }

    func updateClient(_ client: Client) {
        if let idx = clients.firstIndex(where: { $0.id == client.id }) {
            clients[idx] = client
            saveToDisk()
        }
    }

    func deleteClient(id: UUID) {
        clients.removeAll { $0.id == id }
        projects.removeAll { $0.clientId == id }
        commissions.removeAll { $0.clientId == id }
        saveToDisk()
    }

    // MARK: - Project & Debt Payment Operations

    func addProject(_ project: DebtProject) {
        projects.insert(project, at: 0)
        saveToDisk()
    }

    func updateProject(_ project: DebtProject) {
        if let idx = projects.firstIndex(where: { $0.id == project.id }) {
            projects[idx] = project
            saveToDisk()
        }
    }

    func deleteProject(id: UUID) {
        projects.removeAll { $0.id == id }
        saveToDisk()
    }

    func addPayment(_ payment: ProjectPayment, toProject projectId: UUID) {
        guard let idx = projects.firstIndex(where: { $0.id == projectId }) else { return }
        projects[idx].payments.append(payment)
        projects[idx].payments.sort { $0.date < $1.date }
        saveToDisk()
    }

    func deletePayment(paymentId: UUID, fromProject projectId: UUID) {
        guard let idx = projects.firstIndex(where: { $0.id == projectId }) else { return }
        projects[idx].payments.removeAll { $0.id == paymentId }
        saveToDisk()
    }

    // MARK: - Commission Operations

    func addCommission(_ entry: CommissionEntry) {
        commissions.insert(entry, at: 0)
        saveToDisk()
    }

    func markCommissionSent(id: UUID, payoutMethod: PaymentMethod, payoutDate: Date = Date()) {
        guard let idx = commissions.firstIndex(where: { $0.id == id }) else { return }
        commissions[idx].payoutStatus = .sent
        commissions[idx].payoutMethod = payoutMethod
        commissions[idx].payoutDate = payoutDate
        saveToDisk()
    }

    func markCommissionPending(id: UUID) {
        guard let idx = commissions.firstIndex(where: { $0.id == id }) else { return }
        commissions[idx].payoutStatus = .pending
        commissions[idx].payoutDate = nil
        saveToDisk()
    }

    func deleteCommission(id: UUID) {
        commissions.removeAll { $0.id == id }
        saveToDisk()
    }

    // MARK: - Product & Sales Operations

    func addProduct(_ product: Product) {
        products.insert(product, at: 0)
        saveToDisk()
    }

    func updateProduct(_ product: Product) {
        if let idx = products.firstIndex(where: { $0.id == product.id }) {
            products[idx] = product
            saveToDisk()
        }
    }

    func deleteProduct(id: UUID) {
        products.removeAll { $0.id == id }
        saveToDisk()
    }

    func addSale(_ sale: Sale) {
        sales.insert(sale, at: 0)
        for item in sale.items {
            if let pid = item.productId,
               let idx = products.firstIndex(where: { $0.id == pid }),
               !products[idx].isDigital,
               let currentStock = products[idx].stock {
                products[idx].stock = max(0, currentStock - item.quantity)
            }
        }
        saveToDisk()
    }

    func addSaleAbono(saleId: UUID, amount: Double) {
        guard let idx = sales.firstIndex(where: { $0.id == saleId }), amount > 0 else { return }
        let updated = min(sales[idx].total, AccountingMath.roundCents(sales[idx].amountPaid + amount))
        sales[idx].amountPaid = updated
        saveToDisk()
    }

    func deleteSale(id: UUID) {
        sales.removeAll { $0.id == id }
        saveToDisk()
    }

    // MARK: - Aggregated Financial Metrics

    var totalProjectsValue: Double {
        AccountingMath.sum(projects.map(\.totalAmount))
    }

    var totalProjectsPaid: Double {
        AccountingMath.sum(projects.map(\.totalPaid))
    }

    var totalProjectsRemaining: Double {
        AccountingMath.sum(projects.map(\.remainingAmount))
    }

    var totalCommissionGross: Double {
        AccountingMath.sum(commissions.map(\.grossAmount))
    }

    var totalCommissionEarned: Double {
        AccountingMath.sum(commissions.map(\.commissionFee))
    }

    var totalCommissionPendingToSend: Double {
        AccountingMath.sum(commissions.filter { $0.payoutStatus == .pending }.map(\.netToSend))
    }

    var totalCommissionSent: Double {
        AccountingMath.sum(commissions.filter { $0.payoutStatus == .sent }.map(\.netToSend))
    }

    var totalSalesRevenue: Double {
        AccountingMath.sum(sales.map(\.total))
    }

    var totalSalesCollected: Double {
        AccountingMath.sum(sales.map(\.amountPaid))
    }

    var totalSalesPending: Double {
        AccountingMath.sum(sales.map(\.remaining))
    }

    var totalSalesProfit: Double {
        AccountingMath.sum(sales.map(\.profit))
    }

    /// Net own earnings across project payments, commission cuts, and collected sales.
    var totalOwnInflow: Double {
        AccountingMath.roundCents(totalProjectsPaid + totalCommissionEarned + totalSalesCollected)
    }

    /// Total cash currently held in accounts (includes commission funds not yet forwarded).
    var totalNetCashInAccounts: Double {
        AccountingMath.roundCents(
            totalProjectsPaid
            + totalSalesCollected
            + totalCommissionGross
            - totalCommissionSent
        )
    }

    struct MethodSummary: Identifiable {
        let method: PaymentMethod
        let inflow: Double
        let outflow: Double
        let txCount: Int

        var id: PaymentMethod { method }
        var net: Double { AccountingMath.roundCents(inflow - outflow) }
    }

    func methodSummaries() -> [MethodSummary] {
        var inflowMap: [PaymentMethod: Double] = [:]
        var outflowMap: [PaymentMethod: Double] = [:]
        var countMap: [PaymentMethod: Int] = [:]

        for project in projects {
            for payment in project.payments {
                inflowMap[payment.method, default: 0] += payment.amount
                countMap[payment.method, default: 0] += 1
            }
        }

        for entry in commissions {
            inflowMap[entry.receivedMethod, default: 0] += entry.grossAmount
            countMap[entry.receivedMethod, default: 0] += 1
            if entry.payoutStatus == .sent {
                let outMethod = entry.payoutMethod ?? entry.receivedMethod
                outflowMap[outMethod, default: 0] += entry.netToSend
                countMap[outMethod, default: 0] += 1
            }
        }

        for sale in sales where sale.amountPaid > 0 {
            inflowMap[sale.method, default: 0] += sale.amountPaid
            countMap[sale.method, default: 0] += 1
        }

        return PaymentMethod.allCases.map { method in
            MethodSummary(
                method: method,
                inflow: AccountingMath.roundCents(inflowMap[method, default: 0]),
                outflow: AccountingMath.roundCents(outflowMap[method, default: 0]),
                txCount: countMap[method, default: 0]
            )
        }
        .sorted { lhs, rhs in
            if lhs.txCount != rhs.txCount { return lhs.net > rhs.net }
            return lhs.inflow > rhs.inflow
        }
    }

    var recentActivity: [ActivityItem] {
        var items: [ActivityItem] = []

        for project in projects {
            let owner = clientName(for: project.clientId, fallback: "Cliente")
            for payment in project.payments {
                items.append(ActivityItem(
                    id: "proj-\(payment.id.uuidString)",
                    date: payment.date,
                    title: project.title,
                    subtitle: "\(owner) • Abono proyecto",
                    amount: payment.amount,
                    isOutflow: false,
                    currency: payment.currency,
                    method: payment.method,
                    kind: .projectPayment
                ))
            }
        }

        for entry in commissions {
            let owner = clientName(for: entry.clientId, fallback: "Cliente %")
            items.append(ActivityItem(
                id: "comm-in-\(entry.id.uuidString)",
                date: entry.date,
                title: "\(owner) (\(AppFormatters.percent(entry.commissionPercent)))",
                subtitle: "Ganancia: \(AppFormatters.money(entry.commissionFee)) • A enviar: \(AppFormatters.money(entry.netToSend))",
                amount: entry.grossAmount,
                isOutflow: false,
                currency: entry.currency,
                method: entry.receivedMethod,
                kind: .commissionIn
            ))

            if entry.payoutStatus == .sent, let payoutDate = entry.payoutDate {
                items.append(ActivityItem(
                    id: "comm-out-\(entry.id.uuidString)",
                    date: payoutDate,
                    title: "Envío a \(owner)",
                    subtitle: "Liquidación de pago recibido",
                    amount: entry.netToSend,
                    isOutflow: true,
                    currency: entry.currency,
                    method: entry.payoutMethod ?? entry.receivedMethod,
                    kind: .commissionOut
                ))
            }
        }

        for sale in sales {
            let summary = sale.items.map { "\($0.quantity)x \($0.productName)" }.joined(separator: ", ")
            items.append(ActivityItem(
                id: "sale-\(sale.id.uuidString)",
                date: sale.date,
                title: "Venta • \(sale.customerName)",
                subtitle: summary.isEmpty ? sale.status.label : summary,
                amount: sale.amountPaid,
                isOutflow: false,
                currency: sale.currency,
                method: sale.method,
                kind: .sale
            ))
        }

        return items.sorted { $0.date > $1.date }
    }

    // MARK: - WhatsApp / Telegram Statement Formatter

    func formattedStatement(forClient clientId: UUID) -> String {
        let clientProjects = projects.filter { $0.clientId == clientId }
        guard !clientProjects.isEmpty else { return "Sin proyectos registrados." }

        var lines: [String] = []
        let name = clientName(for: clientId, fallback: "Cliente")
        lines.append("📊 Estado de Cuenta — \(name)")
        lines.append("")

        var grandTotal = 0.0
        var grandPaid = 0.0

        for project in clientProjects {
            grandTotal += project.totalAmount
            grandPaid += project.totalPaid
            lines.append("\(AppFormatters.compactAmount(project.totalAmount))$ \(project.title)")
            for payment in project.payments.sorted(by: { $0.date < $1.date }) {
                let d = AppFormatters.shortMonthDay(payment.date)
                let amt = AppFormatters.compactAmount(payment.amount)
                lines.append("- \(d) - \(amt) \(payment.currency) - \(payment.method.displayName)")
            }
            lines.append("  Pagado: \(AppFormatters.money(project.totalPaid)) | Resta: \(AppFormatters.money(project.remainingAmount))")
            lines.append("")
        }

        let grandRemaining = AccountingMath.remaining(total: grandTotal, paid: grandPaid)
        lines.append("Total Proyectos: \(AppFormatters.money(grandTotal))")
        lines.append("Total Pagado: \(AppFormatters.money(grandPaid))")
        lines.append("Saldo Pendiente: \(AppFormatters.money(grandRemaining))")
        return lines.joined(separator: "\n")
    }
}
