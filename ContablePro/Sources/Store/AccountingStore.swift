import Foundation
import Observation

@Observable
final class AccountingStore {
    var clients: [Client] = []
    var projects: [DebtProject] = []
    var commissions: [CommissionEntry] = []
    var products: [Product] = []
    var sales: [Sale] = []
    var personalExpenses: [PersonalExpense] = []
    var bankAccounts: [PersonalBankAccount] = []
    var lastError: String?
    var recoveredFromKeychain: Bool = false

    /// Pending text received from iOS Shortcuts URL scheme (`contablepro://capture?text=...`)
    var incomingCaptureText: String? = nil

    var displayCurrency: String {
        didSet {
            UserDefaults.standard.set(displayCurrency, forKey: "contablepro_display_currency")
        }
    }

    var geminiApiKey: String {
        didSet {
            UserDefaults.standard.set(geminiApiKey, forKey: "contablepro_gemini_api_key")
        }
    }

    var preferredGeminiModel: String {
        didSet {
            UserDefaults.standard.set(preferredGeminiModel, forKey: "contablepro_gemini_model")
        }
    }

    private let storageURL: URL
    private let autoBackupURL: URL
    private let useKeychainMirror: Bool

    init(storageURL: URL? = nil, seedIfEmpty: Bool = true, useKeychainMirror: Bool = true) {
        self.displayCurrency = UserDefaults.standard.string(forKey: "contablepro_display_currency") ?? "USDT"
        self.geminiApiKey = UserDefaults.standard.string(forKey: "contablepro_gemini_api_key") ?? ""
        self.preferredGeminiModel = UserDefaults.standard.string(forKey: "contablepro_gemini_model") ?? ""
        self.useKeychainMirror = useKeychainMirror

        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())

        if let storageURL {
            self.storageURL = storageURL
            self.autoBackupURL = storageURL.deletingLastPathComponent().appendingPathComponent("ContablePro_AutoBackup.json")
        } else {
            self.storageURL = docs.appendingPathComponent("contable_pro_data_v1.json")
            self.autoBackupURL = docs.appendingPathComponent("ContablePro_AutoBackup.json")
        }

        if loadFromDisk() {
            return
        }

        // Recover automatically from Keychain if IPA was reinstalled over the same signing team
        if useKeychainMirror, let keychainData = KeychainBackup.load(), (try? importJSONData(keychainData)) != nil {
            self.recoveredFromKeychain = true
            return
        }

        if seedIfEmpty {
            seedInitialUserLedger()
            saveToDisk()
        }
    }

    // MARK: - Persistence

    @discardableResult
    func loadFromDisk() -> Bool {
        let candidateURL = FileManager.default.fileExists(atPath: storageURL.path) ? storageURL : autoBackupURL
        guard FileManager.default.fileExists(atPath: candidateURL.path) else { return false }
        do {
            let data = try Data(contentsOf: candidateURL)
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            let snapshot = try decoder.decode(BackupSnapshot.self, from: data)
            self.clients = snapshot.clients
            self.projects = snapshot.projects
            self.commissions = snapshot.commissions
            self.products = snapshot.products
            self.sales = snapshot.sales
            self.personalExpenses = snapshot.personalExpenses ?? []
            self.bankAccounts = snapshot.bankAccounts ?? Self.defaultBankAccounts()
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
            try data.write(to: storageURL, options: [.atomic])
            // Also write a human-visible backup in Documents (accessible in iOS Files app -> En mi iPhone -> ContablePro)
            try? data.write(to: autoBackupURL, options: [.atomic])
            if useKeychainMirror {
                KeychainBackup.save(data)
            }
            self.lastError = nil
        } catch {
            self.lastError = "No se pudo guardar localmente: \(error.localizedDescription)"
        }
    }

    func exportJSONData() throws -> Data {
        let snapshot = BackupSnapshot(
            schemaVersion: 2,
            exportedAt: Date(),
            clients: clients,
            projects: projects,
            commissions: commissions,
            products: products,
            sales: sales,
            personalExpenses: personalExpenses,
            bankAccounts: bankAccounts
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
        self.personalExpenses = snapshot.personalExpenses ?? []
        self.bankAccounts = snapshot.bankAccounts ?? Self.defaultBankAccounts()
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
        self.personalExpenses = []
        self.bankAccounts = Self.defaultBankAccounts()
    }

    static func defaultBankAccounts() -> [PersonalBankAccount] {
        [
            PersonalBankAccount(name: "Binance", method: .binance, balance: 0, currency: "USDT"),
            PersonalBankAccount(name: "Nequi", method: .nequi, balance: 0, currency: "COP"),
            PersonalBankAccount(name: "Bancolombia", method: .bancolombia, balance: 0, currency: "COP"),
            PersonalBankAccount(name: "Efectivo", method: .efectivo, balance: 0, currency: "COP")
        ]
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

    func updatePayment(_ payment: ProjectPayment, inProject projectId: UUID) {
        guard let pIdx = projects.firstIndex(where: { $0.id == projectId }),
              let payIdx = projects[pIdx].payments.firstIndex(where: { $0.id == payment.id }) else { return }
        projects[pIdx].payments[payIdx] = payment
        projects[pIdx].payments.sort { $0.date < $1.date }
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

    func updateCommission(_ entry: CommissionEntry) {
        if let idx = commissions.firstIndex(where: { $0.id == entry.id }) {
            commissions[idx] = entry
            saveToDisk()
        }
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

    func updateSale(_ sale: Sale) {
        if let idx = sales.firstIndex(where: { $0.id == sale.id }) {
            sales[idx] = sale
            saveToDisk()
        }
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

    // MARK: - Personal Expenses & Real Bank Account Operations

    func addPersonalExpense(_ expense: PersonalExpense, deductFromBank: Bool = false) {
        personalExpenses.insert(expense, at: 0)
        if deductFromBank, let idx = bankAccounts.firstIndex(where: { $0.method == expense.method && $0.currency == expense.currency }) {
            bankAccounts[idx].balance = max(0, AccountingMath.roundCurrency(bankAccounts[idx].balance - expense.amount, currency: CurrencyCode.from(expense.currency)))
            bankAccounts[idx].updatedAt = Date()
        }
        saveToDisk()
    }

    func updatePersonalExpense(_ expense: PersonalExpense) {
        if let idx = personalExpenses.firstIndex(where: { $0.id == expense.id }) {
            personalExpenses[idx] = expense
            saveToDisk()
        }
    }

    func deletePersonalExpense(id: UUID) {
        personalExpenses.removeAll { $0.id == id }
        saveToDisk()
    }

    func addBankAccount(_ account: PersonalBankAccount) {
        bankAccounts.append(account)
        saveToDisk()
    }

    func updateBankAccount(_ account: PersonalBankAccount) {
        if let idx = bankAccounts.firstIndex(where: { $0.id == account.id }) {
            var copy = account
            copy.updatedAt = Date()
            bankAccounts[idx] = copy
            saveToDisk()
        }
    }

    func setBankBalance(method: PaymentMethod, balance: Double, currency: String) {
        if let idx = bankAccounts.firstIndex(where: { $0.method == method }) {
            bankAccounts[idx].balance = balance
            bankAccounts[idx].currency = currency
            bankAccounts[idx].updatedAt = Date()
        } else {
            bankAccounts.append(PersonalBankAccount(name: method.displayName, method: method, balance: balance, currency: currency))
        }
        saveToDisk()
    }

    func deleteBankAccount(id: UUID) {
        bankAccounts.removeAll { $0.id == id }
        saveToDisk()
    }

    func totalPersonalExpenses(in target: String, fx: ExchangeRateService) -> Double {
        let code = CurrencyCode.from(target)
        let sum = personalExpenses.reduce(0.0) { $0 + fx.convert($1.amount, from: $1.currency, to: target) }
        return AccountingMath.roundCurrency(sum, currency: code)
    }

    func totalRealBankBalance(in target: String, fx: ExchangeRateService) -> Double {
        let code = CurrencyCode.from(target)
        let sum = bankAccounts.reduce(0.0) { $0 + fx.convert($1.balance, from: $1.currency, to: target) }
        return AccountingMath.roundCurrency(sum, currency: code)
    }

    // MARK: - FX-Aware Multi-Currency Metrics

    func totalProjectsValue(in target: String, fx: ExchangeRateService) -> Double {
        let code = CurrencyCode.from(target)
        let sum = projects.reduce(0.0) { $0 + fx.convert($1.totalAmount, from: $1.currency, to: target) }
        return AccountingMath.roundCurrency(sum, currency: code)
    }

    func totalProjectsPaid(in target: String, fx: ExchangeRateService) -> Double {
        let code = CurrencyCode.from(target)
        let sum = projects.reduce(0.0) { acc, project in
            acc + project.payments.reduce(0.0) { $0 + fx.convert($1.amount, from: $1.currency, to: target) }
        }
        return AccountingMath.roundCurrency(sum, currency: code)
    }

    func totalProjectsRemaining(in target: String, fx: ExchangeRateService) -> Double {
        let code = CurrencyCode.from(target)
        let sum = projects.reduce(0.0) { acc, project in
            let total = fx.convert(project.totalAmount, from: project.currency, to: target)
            let paid = project.payments.reduce(0.0) { $0 + fx.convert($1.amount, from: $1.currency, to: target) }
            return acc + max(0, total - paid)
        }
        return AccountingMath.roundCurrency(sum, currency: code)
    }

    func totalCommissionGross(in target: String, fx: ExchangeRateService) -> Double {
        let code = CurrencyCode.from(target)
        let sum = commissions.reduce(0.0) { $0 + fx.convert($1.grossAmount, from: $1.currency, to: target) }
        return AccountingMath.roundCurrency(sum, currency: code)
    }

    func totalCommissionEarned(in target: String, fx: ExchangeRateService) -> Double {
        let code = CurrencyCode.from(target)
        let sum = commissions.reduce(0.0) { $0 + fx.convert($1.commissionFee, from: $1.currency, to: target) }
        return AccountingMath.roundCurrency(sum, currency: code)
    }

    func totalCommissionPendingToSend(in target: String, fx: ExchangeRateService) -> Double {
        let code = CurrencyCode.from(target)
        let sum = commissions
            .filter { $0.payoutStatus == .pending }
            .reduce(0.0) { $0 + fx.convert($1.netToSend, from: $1.currency, to: target) }
        return AccountingMath.roundCurrency(sum, currency: code)
    }

    func totalCommissionSent(in target: String, fx: ExchangeRateService) -> Double {
        let code = CurrencyCode.from(target)
        let sum = commissions
            .filter { $0.payoutStatus == .sent }
            .reduce(0.0) { $0 + fx.convert($1.netToSend, from: $1.currency, to: target) }
        return AccountingMath.roundCurrency(sum, currency: code)
    }

    func totalSalesRevenue(in target: String, fx: ExchangeRateService) -> Double {
        let code = CurrencyCode.from(target)
        let sum = sales.reduce(0.0) { $0 + fx.convert($1.total, from: $1.currency, to: target) }
        return AccountingMath.roundCurrency(sum, currency: code)
    }

    func totalSalesCollected(in target: String, fx: ExchangeRateService) -> Double {
        let code = CurrencyCode.from(target)
        let sum = sales.reduce(0.0) { $0 + fx.convert($1.amountPaid, from: $1.currency, to: target) }
        return AccountingMath.roundCurrency(sum, currency: code)
    }

    func totalSalesPending(in target: String, fx: ExchangeRateService) -> Double {
        let code = CurrencyCode.from(target)
        let sum = sales.reduce(0.0) { $0 + fx.convert($1.remaining, from: $1.currency, to: target) }
        return AccountingMath.roundCurrency(sum, currency: code)
    }

    func totalSalesProfit(in target: String, fx: ExchangeRateService) -> Double {
        let code = CurrencyCode.from(target)
        let sum = sales.reduce(0.0) { $0 + fx.convert($1.profit, from: $1.currency, to: target) }
        return AccountingMath.roundCurrency(sum, currency: code)
    }

    func totalOwnInflow(in target: String, fx: ExchangeRateService) -> Double {
        let code = CurrencyCode.from(target)
        let sum = totalProjectsPaid(in: target, fx: fx)
            + totalCommissionEarned(in: target, fx: fx)
            + totalSalesCollected(in: target, fx: fx)
        return AccountingMath.roundCurrency(sum, currency: code)
    }

    func totalNetCashInAccounts(in target: String, fx: ExchangeRateService) -> Double {
        let code = CurrencyCode.from(target)
        let sum = totalProjectsPaid(in: target, fx: fx)
            + totalSalesCollected(in: target, fx: fx)
            + totalCommissionGross(in: target, fx: fx)
            - totalCommissionSent(in: target, fx: fx)
        return AccountingMath.roundCurrency(sum, currency: code)
    }

    // Legacy raw sums (for single-currency unit tests)
    var totalProjectsValue: Double { AccountingMath.sum(projects.map(\.totalAmount)) }
    var totalProjectsPaid: Double { AccountingMath.sum(projects.map(\.totalPaid)) }
    var totalProjectsRemaining: Double { AccountingMath.sum(projects.map(\.remainingAmount)) }

    struct MethodSummary: Identifiable {
        let method: PaymentMethod
        let inflow: Double
        let outflow: Double
        let txCount: Int
        let currency: String

        var id: PaymentMethod { method }
        var net: Double {
            AccountingMath.roundCurrency(inflow - outflow, currency: CurrencyCode.from(currency))
        }
    }

    func methodSummaries(in target: String? = nil, fx: ExchangeRateService? = nil) -> [MethodSummary] {
        let targetCur = target ?? displayCurrency
        let code = CurrencyCode.from(targetCur)
        var inflowMap: [PaymentMethod: Double] = [:]
        var outflowMap: [PaymentMethod: Double] = [:]
        var countMap: [PaymentMethod: Int] = [:]

        func convertVal(_ amount: Double, from cur: String) -> Double {
            if let fx { return fx.convert(amount, from: cur, to: targetCur) }
            return amount
        }

        for project in projects {
            for payment in project.payments {
                inflowMap[payment.method, default: 0] += convertVal(payment.amount, from: payment.currency)
                countMap[payment.method, default: 0] += 1
            }
        }

        for entry in commissions {
            inflowMap[entry.receivedMethod, default: 0] += convertVal(entry.grossAmount, from: entry.currency)
            countMap[entry.receivedMethod, default: 0] += 1
            if entry.payoutStatus == .sent {
                let outMethod = entry.payoutMethod ?? entry.receivedMethod
                outflowMap[outMethod, default: 0] += convertVal(entry.netToSend, from: entry.currency)
                countMap[outMethod, default: 0] += 1
            }
        }

        for sale in sales where sale.amountPaid > 0 {
            inflowMap[sale.method, default: 0] += convertVal(sale.amountPaid, from: sale.currency)
            countMap[sale.method, default: 0] += 1
        }

        return PaymentMethod.allCases.map { method in
            MethodSummary(
                method: method,
                inflow: AccountingMath.roundCurrency(inflowMap[method, default: 0], currency: code),
                outflow: AccountingMath.roundCurrency(outflowMap[method, default: 0], currency: code),
                txCount: countMap[method, default: 0],
                currency: targetCur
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
                subtitle: "Ganancia: \(AppFormatters.money(entry.commissionFee, currency: entry.currency)) • A enviar: \(AppFormatters.money(entry.netToSend, currency: entry.currency))",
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

        for expense in personalExpenses {
            items.append(ActivityItem(
                id: "exp-\(expense.id.uuidString)",
                date: expense.date,
                title: expense.title,
                subtitle: "\(expense.category.label) • Gasto personal",
                amount: expense.amount,
                isOutflow: true,
                currency: expense.currency,
                method: expense.method,
                kind: .personalExpense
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

        for project in clientProjects {
            lines.append("\(AppFormatters.money(project.totalAmount, currency: project.currency)) — \(project.title)")
            for payment in project.payments.sorted(by: { $0.date < $1.date }) {
                let d = AppFormatters.shortMonthDay(payment.date)
                let amt = AppFormatters.money(payment.amount, currency: payment.currency)
                lines.append("- \(d) - \(amt) - \(payment.method.displayName)")
            }
            lines.append("  Pagado: \(AppFormatters.money(project.totalPaid, currency: project.currency)) | Resta: \(AppFormatters.money(project.remainingAmount, currency: project.currency))")
            lines.append("")
        }
        return lines.joined(separator: "\n")
    }
}
