import SwiftUI
import UIKit

/// Smart capture sheet for pasted or Shortcuts-forwarded Binance/Nequi/Bancolombia/Daviplata notifications.
struct SmartCaptureSheet: View {
    @Environment(AccountingStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    var initialText: String = ""

    enum DestinationKind: String, CaseIterable, Identifiable {
        case projectPayment = "Abono Proyecto"
        case commission = "Comisión %"
        case sale = "Venta"
        case personalExpense = "Gasto Personal"
        var id: String { rawValue }
    }

    @State private var rawText: String = ""
    @State private var destination: DestinationKind = .projectPayment
    @State private var amountText: String = ""
    @State private var currency: String = "COP"
    @State private var method: PaymentMethod = .nequi
    @State private var conceptText: String = ""
    @State private var selectedProjectId: UUID? = nil
    @State private var selectedClientId: UUID? = nil
    @State private var commissionPercentText: String = "10"
    @State private var expenseCategory: ExpenseCategory = .otro
    @State private var deductFromBank: Bool = true
    @State private var detectedLabel: String = ""

    private var parsedAmount: Double {
        Double(amountText.replacingOccurrences(of: ",", with: ".")) ?? 0
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Notificación de Nequi, Binance, Bancolombia...") {
                    TextEditor(text: $rawText)
                        .frame(minHeight: 74)
                        .font(.caption)

                    HStack(spacing: 10) {
                        Button {
                            if let clip = UIPasteboard.general.string {
                                rawText = clip
                                runParser(clip)
                            }
                        } label: {
                            Label("Pegar del Portapapeles", systemImage: "doc.on.clipboard")
                                .font(.caption.weight(.bold))
                        }

                        Spacer()

                        Button("Analizar") {
                            runParser(rawText)
                        }
                        .font(.caption.weight(.bold))
                        .foregroundStyle(AppTheme.accent)
                    }

                    if !detectedLabel.isEmpty {
                        Label(detectedLabel, systemImage: "sparkles")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(AppTheme.success)
                    }
                }

                Section("¿Cómo quieres registrarlo?") {
                    Picker("Destino", selection: $destination) {
                        ForEach(DestinationKind.allCases) { kind in
                            Text(kind.rawValue).tag(kind)
                        }
                    }

                    TextField("Monto", text: $amountText)
                        .keyboardType(.decimalPad)

                    Picker("Moneda", selection: $currency) {
                        Text("COP").tag("COP")
                        Text("USDT").tag("USDT")
                        Text("USD").tag("USD")
                    }

                    PaymentMethodPickerGrid(selection: $method)
                        .padding(.vertical, 4)
                }

                Section("Detalles") {
                    switch destination {
                    case .projectPayment:
                        if !store.projects.isEmpty {
                            Picker("Proyecto", selection: $selectedProjectId) {
                                ForEach(store.projects) { p in
                                    Text(p.title).tag(Optional(p.id))
                                }
                            }
                        }
                        TextField("Nota / remitente", text: $conceptText)

                    case .commission:
                        Picker("Cliente %", selection: $selectedClientId) {
                            Text("Nuevo / \(conceptText.isEmpty ? "Cliente %" : conceptText)").tag(UUID?.none)
                            ForEach(store.clients) { c in
                                Text(c.name).tag(Optional(c.id))
                            }
                        }
                        TextField("Tu % comisión", text: $commissionPercentText)
                            .keyboardType(.decimalPad)
                        TextField("Nombre / nota", text: $conceptText)

                    case .sale:
                        TextField("Comprador / producto", text: $conceptText)

                    case .personalExpense:
                        TextField("¿En qué gastaste? (ej. Ropa, Almuerzo)", text: $conceptText)
                        Picker("Categoría", selection: $expenseCategory) {
                            ForEach(ExpenseCategory.allCases) { cat in
                                Label(cat.label, systemImage: cat.systemImage).tag(cat)
                            }
                        }
                        Toggle("Descontar de mi saldo en \(method.displayName)", isOn: $deductFromBank)
                    }
                }

                Section("Automatizar con Atajos de iOS (Opcional)") {
                    Text("En iOS ninguna app puede leer notificaciones de otras apps en segundo plano, pero puedes abrir Atajos → Automatización → al recibir SMS/correo de Nequi o Binance → Abrir URL:\ncontablepro://capture?text=[Mensaje]")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Captura Inteligente")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Guardar") { save() }
                        .disabled(parsedAmount <= 0)
                }
            }
            .onAppear {
                selectedProjectId = store.projects.first?.id
                selectedClientId = store.clients.first?.id
                if !initialText.isEmpty {
                    rawText = initialText
                    runParser(initialText)
                }
            }
        }
    }

    private func runParser(_ text: String) {
        let parsed = SmartNotificationParser.parse(text)
        method = parsed.method
        currency = parsed.currency
        if parsed.amount > 0 {
            amountText = AppFormatters.compactAmount(parsed.amount, currency: "USDT")
        }
        if !parsed.senderOrConcept.isEmpty {
            conceptText = parsed.senderOrConcept
        }
        if parsed.isOutflow {
            destination = .personalExpense
        }
        detectedLabel = parsed.confidenceLabel
    }

    private func save() {
        switch destination {
        case .projectPayment:
            guard let pid = selectedProjectId ?? store.projects.first?.id else { return }
            let payment = ProjectPayment(date: Date(), amount: parsedAmount, currency: currency, method: method, note: conceptText)
            store.addPayment(payment, toProject: pid)

        case .commission:
            let pct = Double(commissionPercentText.replacingOccurrences(of: ",", with: ".")) ?? 10
            let cid: UUID
            if let existing = selectedClientId {
                cid = existing
            } else {
                let c = Client(name: conceptText.isEmpty ? "Cliente %" : conceptText, type: .commissionPassThrough, defaultCommissionPercent: pct)
                store.addClient(c)
                cid = c.id
            }
            let entry = CommissionEntry(
                clientId: cid,
                date: Date(),
                grossAmount: parsedAmount,
                currency: currency,
                receivedMethod: method,
                commissionPercent: pct,
                payoutStatus: .pending,
                note: rawText
            )
            store.addCommission(entry)

        case .sale:
            let name = conceptText.isEmpty ? "Venta Rápida" : conceptText
            let item = SaleItem(productName: name, quantity: 1, unitPrice: parsedAmount, unitCost: 0)
            let sale = Sale(customerName: name, date: Date(), items: [item], amountPaid: parsedAmount, currency: currency, method: method, note: rawText)
            store.addSale(sale)

        case .personalExpense:
            let title = conceptText.isEmpty ? expenseCategory.label : conceptText
            let exp = PersonalExpense(date: Date(), title: title, category: expenseCategory, amount: parsedAmount, currency: currency, method: method, note: rawText)
            store.addPersonalExpense(exp, deductFromBank: deductFromBank)
        }
        dismiss()
    }
}
