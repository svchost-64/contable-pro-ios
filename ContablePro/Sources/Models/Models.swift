import Foundation

// MARK: - Payment Methods

enum PaymentMethod: String, Codable, CaseIterable, Identifiable {
    case binance
    case nequi
    case usdt
    case paypal
    case bancolombia
    case daviplata
    case zelle
    case efectivo
    case transferencia

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .binance: return "Binance"
        case .nequi: return "Nequi"
        case .usdt: return "USDT"
        case .paypal: return "PayPal"
        case .bancolombia: return "Bancolombia"
        case .daviplata: return "Daviplata"
        case .zelle: return "Zelle"
        case .efectivo: return "Efectivo"
        case .transferencia: return "Transferencia"
        }
    }

    var shortCode: String {
        switch self {
        case .binance: return "BNB"
        case .nequi: return "NEQ"
        case .usdt: return "USDT"
        case .paypal: return "PP"
        case .bancolombia: return "BCO"
        case .daviplata: return "DAV"
        case .zelle: return "ZLL"
        case .efectivo: return "CASH"
        case .transferencia: return "TRF"
        }
    }

    var defaultCurrency: String {
        switch self {
        case .binance, .usdt: return "USDT"
        case .paypal, .zelle: return "USD"
        case .nequi, .bancolombia, .daviplata, .efectivo, .transferencia: return "USDT"
        }
    }
}

// MARK: - Clients

enum ClientType: String, Codable, CaseIterable, Identifiable {
    case debtProject
    case commissionPassThrough
    case salesCustomer
    case mixed

    var id: String { rawValue }

    var label: String {
        switch self {
        case .debtProject: return "Proyectos / Deudas"
        case .commissionPassThrough: return "Comisión %"
        case .salesCustomer: return "Ventas"
        case .mixed: return "Mixto"
        }
    }

    var systemImage: String {
        switch self {
        case .debtProject: return "folder.badge.person.crop"
        case .commissionPassThrough: return "percent"
        case .salesCustomer: return "bag.fill"
        case .mixed: return "sparkles"
        }
    }
}

struct Client: Identifiable, Codable, Hashable {
    var id: UUID
    var name: String
    var alias: String
    var contact: String
    var type: ClientType
    var defaultCommissionPercent: Double
    var notes: String
    var createdAt: Date

    init(
        id: UUID = UUID(),
        name: String,
        alias: String = "",
        contact: String = "",
        type: ClientType = .mixed,
        defaultCommissionPercent: Double = 10.0,
        notes: String = "",
        createdAt: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.alias = alias
        self.contact = contact
        self.type = type
        self.defaultCommissionPercent = defaultCommissionPercent
        self.notes = notes
        self.createdAt = createdAt
    }
}

// MARK: - Debt Projects & Partial Payments

struct ProjectPayment: Identifiable, Codable, Hashable {
    var id: UUID
    var date: Date
    var amount: Double
    var currency: String
    var method: PaymentMethod
    var note: String

    init(
        id: UUID = UUID(),
        date: Date = Date(),
        amount: Double,
        currency: String = "USDT",
        method: PaymentMethod,
        note: String = ""
    ) {
        self.id = id
        self.date = date
        self.amount = amount
        self.currency = currency
        self.method = method
        self.note = note
    }
}

struct DebtProject: Identifiable, Codable, Hashable {
    var id: UUID
    var clientId: UUID
    var title: String
    var totalAmount: Double
    var currency: String
    var category: String
    var notes: String
    var createdAt: Date
    var payments: [ProjectPayment]

    init(
        id: UUID = UUID(),
        clientId: UUID,
        title: String,
        totalAmount: Double,
        currency: String = "USDT",
        category: String = "Proyecto",
        notes: String = "",
        createdAt: Date = Date(),
        payments: [ProjectPayment] = []
    ) {
        self.id = id
        self.clientId = clientId
        self.title = title
        self.totalAmount = totalAmount
        self.currency = currency
        self.category = category
        self.notes = notes
        self.createdAt = createdAt
        self.payments = payments
    }

    var totalPaid: Double {
        AccountingMath.sum(payments.map(\.amount))
    }

    var remainingAmount: Double {
        AccountingMath.remaining(total: totalAmount, paid: totalPaid)
    }

    var progress: Double {
        AccountingMath.progress(total: totalAmount, paid: totalPaid)
    }

    var isPaidOff: Bool {
        remainingAmount <= 0.005
    }
}

// MARK: - Commission Pass-Through (% Cut)

enum PayoutStatus: String, Codable, CaseIterable, Identifiable {
    case pending
    case sent

    var id: String { rawValue }

    var label: String {
        switch self {
        case .pending: return "Pendiente de Enviar"
        case .sent: return "Enviado"
        }
    }
}

struct CommissionEntry: Identifiable, Codable, Hashable {
    var id: UUID
    var clientId: UUID
    var date: Date
    var grossAmount: Double
    var currency: String
    var receivedMethod: PaymentMethod
    var commissionPercent: Double
    var payoutStatus: PayoutStatus
    var payoutMethod: PaymentMethod?
    var payoutDate: Date?
    var note: String

    init(
        id: UUID = UUID(),
        clientId: UUID,
        date: Date = Date(),
        grossAmount: Double,
        currency: String = "USDT",
        receivedMethod: PaymentMethod,
        commissionPercent: Double,
        payoutStatus: PayoutStatus = .pending,
        payoutMethod: PaymentMethod? = nil,
        payoutDate: Date? = nil,
        note: String = ""
    ) {
        self.id = id
        self.clientId = clientId
        self.date = date
        self.grossAmount = grossAmount
        self.currency = currency
        self.receivedMethod = receivedMethod
        self.commissionPercent = commissionPercent
        self.payoutStatus = payoutStatus
        self.payoutMethod = payoutMethod
        self.payoutDate = payoutDate
        self.note = note
    }

    var commissionFee: Double {
        AccountingMath.commissionFee(gross: grossAmount, percent: commissionPercent)
    }

    var netToSend: Double {
        AccountingMath.commissionNetToSend(gross: grossAmount, percent: commissionPercent)
    }
}

// MARK: - Sales & Product Catalog

struct Product: Identifiable, Codable, Hashable {
    var id: UUID
    var name: String
    var category: String
    var price: Double
    var cost: Double
    var currency: String
    var iconName: String
    var isDigital: Bool
    var stock: Int?
    var notes: String
    var isActive: Bool

    init(
        id: UUID = UUID(),
        name: String,
        category: String = "General",
        price: Double,
        cost: Double = 0,
        currency: String = "USDT",
        iconName: String = "shippingbox.fill",
        isDigital: Bool = true,
        stock: Int? = nil,
        notes: String = "",
        isActive: Bool = true
    ) {
        self.id = id
        self.name = name
        self.category = category
        self.price = price
        self.cost = cost
        self.currency = currency
        self.iconName = iconName
        self.isDigital = isDigital
        self.stock = stock
        self.notes = notes
        self.isActive = isActive
    }

    var unitProfit: Double {
        AccountingMath.roundCents(price - cost)
    }
}

struct SaleItem: Identifiable, Codable, Hashable {
    var id: UUID
    var productId: UUID?
    var productName: String
    var quantity: Int
    var unitPrice: Double
    var unitCost: Double

    init(
        id: UUID = UUID(),
        productId: UUID? = nil,
        productName: String,
        quantity: Int = 1,
        unitPrice: Double,
        unitCost: Double = 0
    ) {
        self.id = id
        self.productId = productId
        self.productName = productName
        self.quantity = max(1, quantity)
        self.unitPrice = unitPrice
        self.unitCost = unitCost
    }

    var lineTotal: Double {
        AccountingMath.roundCents(Double(quantity) * unitPrice)
    }

    var lineProfit: Double {
        AccountingMath.roundCents(Double(quantity) * (unitPrice - unitCost))
    }
}

enum SaleStatus: String, Codable, CaseIterable, Identifiable {
    case paid
    case partial
    case pending

    var id: String { rawValue }

    var label: String {
        switch self {
        case .paid: return "Pagada"
        case .partial: return "Parcial"
        case .pending: return "Pendiente"
        }
    }
}

struct Sale: Identifiable, Codable, Hashable {
    var id: UUID
    var clientId: UUID?
    var customerName: String
    var date: Date
    var items: [SaleItem]
    var discount: Double
    var amountPaid: Double
    var currency: String
    var method: PaymentMethod
    var note: String

    init(
        id: UUID = UUID(),
        clientId: UUID? = nil,
        customerName: String,
        date: Date = Date(),
        items: [SaleItem],
        discount: Double = 0,
        amountPaid: Double? = nil,
        currency: String = "USDT",
        method: PaymentMethod = .nequi,
        note: String = ""
    ) {
        self.id = id
        self.clientId = clientId
        self.customerName = customerName
        self.date = date
        self.items = items
        self.discount = max(0, discount)
        let subtotal = AccountingMath.sum(items.map(\.lineTotal))
        let computedTotal = AccountingMath.roundCents(max(0, subtotal - max(0, discount)))
        self.amountPaid = amountPaid ?? computedTotal
        self.currency = currency
        self.method = method
        self.note = note
    }

    var subtotal: Double {
        AccountingMath.sum(items.map(\.lineTotal))
    }

    var total: Double {
        AccountingMath.roundCents(max(0, subtotal - discount))
    }

    var remaining: Double {
        AccountingMath.remaining(total: total, paid: amountPaid)
    }

    var profit: Double {
        let grossProfit = AccountingMath.sum(items.map(\.lineProfit))
        return AccountingMath.roundCents(grossProfit - discount)
    }

    var status: SaleStatus {
        if remaining <= 0.005 { return .paid }
        if amountPaid > 0.005 { return .partial }
        return .pending
    }
}

// MARK: - Personal Expenses & Real Bank/Wallet Balances

enum ExpenseCategory: String, Codable, CaseIterable, Identifiable {
    case ropa
    case comida
    case transporte
    case casa
    case salud
    case entretenimiento
    case tecnologia
    case negocio
    case otro

    var id: String { rawValue }

    var label: String {
        switch self {
        case .ropa: return "Ropa"
        case .comida: return "Comida"
        case .transporte: return "Transporte"
        case .casa: return "Casa / Servicios"
        case .salud: return "Salud"
        case .entretenimiento: return "Ocio"
        case .tecnologia: return "Tecnología"
        case .negocio: return "Negocio"
        case .otro: return "Otro"
        }
    }

    var systemImage: String {
        switch self {
        case .ropa: return "tshirt.fill"
        case .comida: return "fork.knife"
        case .transporte: return "car.fill"
        case .casa: return "house.fill"
        case .salud: return "heart.fill"
        case .entretenimiento: return "gamecontroller.fill"
        case .tecnologia: return "laptopcomputer"
        case .negocio: return "briefcase.fill"
        case .otro: return "ellipsis.circle.fill"
        }
    }
}

struct PersonalExpense: Identifiable, Codable, Hashable {
    var id: UUID
    var date: Date
    var title: String
    var category: ExpenseCategory
    var amount: Double
    var currency: String
    var method: PaymentMethod
    var note: String

    init(
        id: UUID = UUID(),
        date: Date = Date(),
        title: String,
        category: ExpenseCategory = .otro,
        amount: Double,
        currency: String = "COP",
        method: PaymentMethod = .efectivo,
        note: String = ""
    ) {
        self.id = id
        self.date = date
        self.title = title
        self.category = category
        self.amount = amount
        self.currency = currency
        self.method = method
        self.note = note
    }
}

struct PersonalBankAccount: Identifiable, Codable, Hashable {
    var id: UUID
    var name: String
    var method: PaymentMethod
    var balance: Double
    var currency: String
    var updatedAt: Date
    var notes: String

    init(
        id: UUID = UUID(),
        name: String,
        method: PaymentMethod,
        balance: Double = 0,
        currency: String = "COP",
        updatedAt: Date = Date(),
        notes: String = ""
    ) {
        self.id = id
        self.name = name
        self.method = method
        self.balance = balance
        self.currency = currency
        self.updatedAt = updatedAt
        self.notes = notes
    }
}

// MARK: - Unified Activity Feed Item

enum ActivityKind: String {
    case projectPayment = "Abono Proyecto"
    case commissionIn = "Pago Comisión %"
    case commissionOut = "Envío Cliente %"
    case sale = "Venta"
    case personalExpense = "Gasto Personal"
}

struct ActivityItem: Identifiable {
    let id: String
    let date: Date
    let title: String
    let subtitle: String
    let amount: Double
    let isOutflow: Bool
    let currency: String
    let method: PaymentMethod
    let kind: ActivityKind
}

// MARK: - Backup Snapshot

struct BackupSnapshot: Codable {
    var schemaVersion: Int = 2
    var exportedAt: Date = Date()
    var clients: [Client]
    var projects: [DebtProject]
    var commissions: [CommissionEntry]
    var products: [Product]
    var sales: [Sale]
    var personalExpenses: [PersonalExpense]? = nil
    var bankAccounts: [PersonalBankAccount]? = nil
}

// MARK: - Currencies

enum CurrencyCode: String, Codable, CaseIterable, Identifiable {
    case usdt = "USDT"
    case cop = "COP"
    case usd = "USD"

    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .usdt: return "USDT"
        case .cop: return "COP"
        case .usd: return "USD"
        }
    }

    var fractionDigits: Int {
        switch self {
        case .cop: return 0
        case .usdt, .usd: return 2
        }
    }

    static func from(_ raw: String) -> CurrencyCode {
        switch raw.uppercased() {
        case "COP": return .cop
        case "USD", "$": return .usd
        default: return .usdt
        }
    }
}

// MARK: - Pure Math Helpers (Testable Without UI)

enum AccountingMath {
    static func roundCents(_ value: Double) -> Double {
        guard value.isFinite else { return 0 }
        return (value * 100.0).rounded() / 100.0
    }

    static func roundCurrency(_ value: Double, currency: CurrencyCode) -> Double {
        guard value.isFinite else { return 0 }
        switch currency {
        case .cop:
            return value.rounded()
        case .usdt, .usd:
            return roundCents(value)
        }
    }

    static func sum(_ values: [Double]) -> Double {
        let total = values.filter(\.isFinite).reduce(0.0, +)
        return roundCents(total)
    }

    static func remaining(total: Double, paid: Double) -> Double {
        roundCents(max(0, total - paid))
    }

    static func progress(total: Double, paid: Double) -> Double {
        guard total > 0, paid.isFinite else { return 0 }
        return min(1.0, max(0.0, paid / total))
    }

    static func commissionFee(gross: Double, percent: Double) -> Double {
        guard gross.isFinite, percent.isFinite else { return 0 }
        let clampedPercent = min(100.0, max(0.0, percent))
        return roundCents(gross * (clampedPercent / 100.0))
    }

    static func commissionNetToSend(gross: Double, percent: Double) -> Double {
        let fee = commissionFee(gross: gross, percent: percent)
        return roundCents(max(0, gross - fee))
    }
}
