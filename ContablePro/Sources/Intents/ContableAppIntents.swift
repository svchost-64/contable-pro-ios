import AppIntents
import Foundation
import UserNotifications

/// Runs SILENTLY in the background from Apple Shortcuts (SMS / Email / Bank alerts) without opening the app or pasting.
struct RegistrarNotificacionPagoIntent: AppIntent {
    static var title: LocalizedStringResource = "Registrar Pago o Gasto Automático"
    static var description = IntentDescription("Analiza automáticamente un SMS o correo de Nequi, Binance, Bancolombia, Daviplata o PayPal y lo guarda en ContablePro en segundo plano.")
    static var openAppWhenRun: Bool = false

    @Parameter(title: "Texto del mensaje o correo")
    var texto: String

    @Parameter(title: "Destino (auto, abono, comision, venta, gasto)", default: "auto")
    var destino: String?

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let parsed = SmartNotificationParser.parse(texto)
        guard parsed.amount > 0 else {
            return .result(dialog: "No se detectó un monto válido en el mensaje.")
        }

        let store = AccountingStore()
        let mode = (destino ?? "auto").lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        let summary: String

        if mode == "gasto" || (mode == "auto" && parsed.isOutflow) {
            let title = parsed.senderOrConcept.isEmpty ? "Pago \(parsed.method.displayName)" : parsed.senderOrConcept
            let expense = PersonalExpense(
                date: Date(),
                title: title,
                category: .otro,
                amount: parsed.amount,
                currency: parsed.currency,
                method: parsed.method,
                note: "Auto-capturado: \(parsed.rawText.prefix(120))"
            )
            store.addPersonalExpense(expense, deductFromBank: true)
            summary = "Gasto automático: -\(AppFormatters.money(parsed.amount, currency: parsed.currency)) (\(parsed.method.displayName))"
        } else if mode == "comision" {
            let matchedClient = store.clients.first {
                !parsed.senderOrConcept.isEmpty && $0.name.localizedCaseInsensitiveContains(parsed.senderOrConcept)
            } ?? store.clients.first(where: { $0.type == .commissionPassThrough }) ?? store.clients.first

            let clientId: UUID
            let pct: Double
            if let existing = matchedClient {
                clientId = existing.id
                pct = existing.defaultCommissionPercent > 0 ? existing.defaultCommissionPercent : 10
            } else {
                let created = Client(name: parsed.senderOrConcept.isEmpty ? "Cliente %" : parsed.senderOrConcept, type: .commissionPassThrough, defaultCommissionPercent: 10)
                store.addClient(created)
                clientId = created.id
                pct = 10
            }

            let entry = CommissionEntry(
                clientId: clientId,
                date: Date(),
                grossAmount: parsed.amount,
                currency: parsed.currency,
                receivedMethod: parsed.method,
                commissionPercent: pct,
                payoutStatus: .pending,
                note: "Auto-capturado: \(parsed.rawText.prefix(120))"
            )
            store.addCommission(entry)
            summary = "Comisión automática: +\(AppFormatters.money(parsed.amount, currency: parsed.currency)) (\(parsed.method.displayName))"
        } else if mode == "venta" {
            let customer = parsed.senderOrConcept.isEmpty ? "Cliente Automático" : parsed.senderOrConcept
            let item = SaleItem(productName: "Pago recibido", quantity: 1, unitPrice: parsed.amount, unitCost: 0)
            let sale = Sale(
                customerName: customer,
                date: Date(),
                items: [item],
                amountPaid: parsed.amount,
                currency: parsed.currency,
                method: parsed.method,
                note: "Auto-capturado: \(parsed.rawText.prefix(120))"
            )
            store.addSale(sale)
            summary = "Venta automática: +\(AppFormatters.money(parsed.amount, currency: parsed.currency)) (\(parsed.method.displayName))"
        } else {
            // Default for incoming money: apply to first active project, or log as Sale if no projects exist
            if let activeProject = store.projects.first(where: { !$0.isPaidOff }) ?? store.projects.first {
                let payment = ProjectPayment(
                    date: Date(),
                    amount: parsed.amount,
                    currency: parsed.currency,
                    method: parsed.method,
                    note: "Auto: \(parsed.senderOrConcept.isEmpty ? parsed.method.displayName : parsed.senderOrConcept)"
                )
                store.addPayment(payment, toProject: activeProject.id)
                summary = "Abono automático en \(activeProject.title): +\(AppFormatters.money(parsed.amount, currency: parsed.currency)) (\(parsed.method.displayName))"
            } else {
                let item = SaleItem(productName: "Ingreso \(parsed.method.displayName)", quantity: 1, unitPrice: parsed.amount, unitCost: 0)
                let sale = Sale(customerName: parsed.senderOrConcept.isEmpty ? "Ingreso" : parsed.senderOrConcept, date: Date(), items: [item], amountPaid: parsed.amount, currency: parsed.currency, method: parsed.method)
                store.addSale(sale)
                summary = "Ingreso automático: +\(AppFormatters.money(parsed.amount, currency: parsed.currency))"
            }
        }

        await Self.sendLocalConfirmation(body: summary)
        return .result(dialog: IntentDialog(stringLiteral: summary))
    }

    private static func sendLocalConfirmation(body: String) async {
        let content = UNMutableNotificationContent()
        content.title = "SvServices • ContablePro"
        content.body = body
        content.sound = .default
        let request = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        try? await UNUserNotificationCenter.current().add(request)
    }
}

/// Runs SILENTLY in the background from Apple Shortcuts "Transacción" (Apple Pay) automation.
struct RegistrarApplePayGastoIntent: AppIntent {
    static var title: LocalizedStringResource = "Registrar Compra Apple Pay"
    static var description = IntentDescription("Guarda automáticamente una compra de Apple Pay en Mis Gastos sin abrir la app.")
    static var openAppWhenRun: Bool = false

    @Parameter(title: "Comercio")
    var comercio: String

    @Parameter(title: "Monto")
    var monto: Double

    @Parameter(title: "Moneda", default: "COP")
    var moneda: String?

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard monto > 0 else {
            return .result(dialog: "Monto inválido.")
        }
        let store = AccountingStore()
        let cur = CurrencyCode.from(moneda ?? "COP").rawValue
        let exp = PersonalExpense(
            date: Date(),
            title: comercio.isEmpty ? "Compra Apple Pay" : comercio,
            category: .otro,
            amount: monto,
            currency: cur,
            method: .bancolombia,
            note: "Auto-capturado desde Apple Pay"
        )
        store.addPersonalExpense(exp, deductFromBank: true)
        let msg = "Gasto Apple Pay registrado: \(exp.title) (-\(AppFormatters.money(monto, currency: cur)))"
        return .result(dialog: IntentDialog(stringLiteral: msg))
    }
}

struct ContableShortcutsProvider: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: RegistrarNotificacionPagoIntent(),
            phrases: [
                "Registrar pago en \(.applicationName)",
                "Capturar notificación en \(.applicationName)"
            ],
            shortTitle: "Registrar Pago Automático",
            systemImageName: "bolt.badge.checkmark.fill"
        )
        AppShortcut(
            intent: RegistrarApplePayGastoIntent(),
            phrases: [
                "Registrar compra en \(.applicationName)"
            ],
            shortTitle: "Registrar Apple Pay",
            systemImageName: "creditcard.fill"
        )
    }
}
