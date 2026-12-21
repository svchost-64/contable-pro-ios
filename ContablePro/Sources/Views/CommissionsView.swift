import SwiftUI

struct CommissionsView: View {
    @Environment(AccountingStore.self) private var store

    @State private var filterStatus: FilterMode = .all
    @State private var showAddCommission = false
    @State private var entryToMarkSent: CommissionEntry? = nil

    enum FilterMode: String, CaseIterable, Identifiable {
        case all = "Todos"
        case pending = "Pendientes"
        case sent = "Enviados"
        var id: String { rawValue }
    }

    private var filteredEntries: [CommissionEntry] {
        switch filterStatus {
        case .all:
            return store.commissions
        case .pending:
            return store.commissions.filter { $0.payoutStatus == .pending }
        case .sent:
            return store.commissions.filter { $0.payoutStatus == .sent }
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    summaryCards

                    Picker("Filtro", selection: $filterStatus) {
                        ForEach(FilterMode.allCases) { mode in
                            Text(mode.rawValue).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)

                    if filteredEntries.isEmpty {
                        EmptyStateCard(
                            icon: "percent",
                            title: "Sin pagos por comisión",
                            message: "Registra pagos de clientes a los que les retienes un % y les envías el resto. La app calcula tu ganancia y cuánto te falta enviarles.",
                            actionTitle: "Registrar Pago %"
                        ) {
                            showAddCommission = true
                        }
                    } else {
                        ForEach(filteredEntries) { entry in
                            CommissionEntryCard(
                                entry: entry,
                                clientName: store.clientName(for: entry.clientId, fallback: "Cliente %"),
                                onMarkSent: { entryToMarkSent = entry },
                                onRevertPending: { store.markCommissionPending(id: entry.id) },
                                onDelete: { store.deleteCommission(id: entry.id) }
                            )
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
            .background(AppTheme.background.ignoresSafeArea())
            .navigationTitle("Comisiones %")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showAddCommission = true
                    } label: {
                        Image(systemName: "plus.circle.fill")
                            .font(.title3)
                    }
                }
            }
            .sheet(isPresented: $showAddCommission) {
                AddCommissionSheet()
            }
            .sheet(item: $entryToMarkSent) { entry in
                MarkCommissionSentSheet(entry: entry)
            }
        }
    }

    private var summaryCards: some View {
        HStack(spacing: 12) {
            MetricMiniCard(
                title: "Tu Ganancia (%)",
                value: AppFormatters.money(store.totalCommissionEarned),
                subtitle: "Bruto: \(AppFormatters.compactAmount(store.totalCommissionGross))$",
                icon: "sparkles",
                tint: AppTheme.success
            )
            MetricMiniCard(
                title: "Por Enviar",
                value: AppFormatters.money(store.totalCommissionPendingToSend),
                subtitle: "Enviado: \(AppFormatters.compactAmount(store.totalCommissionSent))$",
                icon: "paperplane.fill",
                tint: store.totalCommissionPendingToSend > 0 ? AppTheme.danger : AppTheme.accent
            )
        }
    }
}

private struct CommissionEntryCard: View {
    let entry: CommissionEntry
    let clientName: String
    let onMarkSent: () -> Void
    let onRevertPending: () -> Void
    let onDelete: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                PaymentMethodIcon(method: entry.receivedMethod, size: 40)
                VStack(alignment: .leading, spacing: 3) {
                    Text(clientName)
                        .font(.headline)
                        .foregroundStyle(.white)
                    Text("\(AppFormatters.fullDate(entry.date)) • Recibido por \(entry.receivedMethod.displayName)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                StatusChip(
                    text: entry.payoutStatus == .sent ? "Enviado" : "Pendiente",
                    tint: entry.payoutStatus == .sent ? AppTheme.success : AppTheme.warning
                )
            }

            HStack(spacing: 8) {
                breakdownBox(title: "Recibido", value: AppFormatters.money(entry.grossAmount, currency: entry.currency), tint: .white)
                breakdownBox(title: "Tu \(AppFormatters.percent(entry.commissionPercent))", value: AppFormatters.money(entry.commissionFee, currency: entry.currency), tint: AppTheme.success)
                breakdownBox(title: "A Enviar", value: AppFormatters.money(entry.netToSend, currency: entry.currency), tint: AppTheme.accentPurple)
            }

            if !entry.note.isEmpty {
                Text(entry.note)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 10) {
                if entry.payoutStatus == .pending {
                    Button(action: onMarkSent) {
                        Label("Marcar Enviado", systemImage: "paperplane.circle.fill")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 9)
                            .background(AppTheme.success, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(.plain)
                } else {
                    HStack(spacing: 6) {
                        if let outMethod = entry.payoutMethod {
                            PaymentMethodIcon(method: outMethod, size: 22)
                            Text("Enviado por \(outMethod.displayName)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("Deshacer", action: onRevertPending)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(AppTheme.warning)
                    }
                }

                Button(role: .destructive, action: onDelete) {
                    Image(systemName: "trash")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(AppTheme.danger)
                        .padding(9)
                        .background(AppTheme.danger.opacity(0.14), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
        .glassCard()
    }

    private func breakdownBox(title: String, value: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.caption2)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.caption.weight(.bold))
                .foregroundStyle(tint)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(9)
        .background(AppTheme.surfaceElevated, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

struct AddCommissionSheet: View {
    @Environment(AccountingStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var selectedClientId: UUID? = nil
    @State private var newClientName: String = ""
    @State private var grossAmountText: String = ""
    @State private var commissionPercentText: String = "10"
    @State private var currency: String = "USDT"
    @State private var receivedMethod: PaymentMethod = .binance
    @State private var date: Date = Date()
    @State private var note: String = ""

    private var gross: Double {
        Double(grossAmountText.replacingOccurrences(of: ",", with: ".")) ?? 0
    }

    private var percent: Double {
        Double(commissionPercentText.replacingOccurrences(of: ",", with: ".")) ?? 0
    }

    private var fee: Double {
        AccountingMath.commissionFee(gross: gross, percent: percent)
    }

    private var netToSend: Double {
        AccountingMath.commissionNetToSend(gross: gross, percent: percent)
    }

    private var canSave: Bool {
        let hasClient = selectedClientId != nil || !newClientName.trimmingCharacters(in: .whitespaces).isEmpty
        return hasClient && gross > 0 && percent >= 0 && percent <= 100
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Cliente") {
                    Picker("Seleccionar cliente", selection: $selectedClientId) {
                        Text("Crear nuevo cliente %...").tag(UUID?.none)
                        ForEach(store.clients) { client in
                            Text(client.name).tag(Optional(client.id))
                        }
                    }
                    .onChange(of: selectedClientId) { _, newValue in
                        if let client = store.client(for: newValue), client.defaultCommissionPercent > 0 {
                            commissionPercentText = AppFormatters.compactAmount(client.defaultCommissionPercent)
                        }
                    }

                    if selectedClientId == nil {
                        TextField("Nombre del cliente", text: $newClientName)
                    }
                }

                Section("Cálculo de Comisión") {
                    TextField("Monto recibido (ej. 100)", text: $grossAmountText)
                        .keyboardType(.decimalPad)
                    HStack {
                        Text("Tu porcentaje (%)")
                        Spacer()
                        TextField("10", text: $commissionPercentText)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .frame(width: 80)
                    }
                    Picker("Moneda", selection: $currency) {
                        Text("USDT").tag("USDT")
                        Text("USD").tag("USD")
                        Text("COP").tag("COP")
                    }
                    DatePicker("Fecha", selection: $date, displayedComponents: [.date])

                    if gross > 0 {
                        VStack(spacing: 8) {
                            HStack {
                                Text("Tu ganancia (\(AppFormatters.percent(percent)))")
                                    .foregroundStyle(.secondary)
                                Spacer()
                                Text(AppFormatters.money(fee, currency: currency))
                                    .fontWeight(.bold)
                                    .foregroundStyle(AppTheme.success)
                            }
                            HStack {
                                Text("Debes enviarle")
                                    .foregroundStyle(.secondary)
                                Spacer()
                                Text(AppFormatters.money(netToSend, currency: currency))
                                    .fontWeight(.bold)
                                    .foregroundStyle(AppTheme.accentPurple)
                            }
                        }
                        .font(.subheadline)
                    }
                }

                Section("Método por el que recibiste") {
                    PaymentMethodPickerGrid(selection: $receivedMethod)
                        .padding(.vertical, 4)
                }

                Section("Nota (opcional)") {
                    TextField("Concepto o referencia...", text: $note)
                }
            }
            .navigationTitle("Nuevo Pago %")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Guardar") { save() }
                        .disabled(!canSave)
                }
            }
        }
    }

    private func save() {
        let finalClientId: UUID
        if let selectedClientId {
            finalClientId = selectedClientId
        } else {
            let created = Client(
                name: newClientName.trimmingCharacters(in: .whitespaces),
                type: .commissionPassThrough,
                defaultCommissionPercent: percent
            )
            store.addClient(created)
            finalClientId = created.id
        }

        let entry = CommissionEntry(
            clientId: finalClientId,
            date: date,
            grossAmount: gross,
            currency: currency,
            receivedMethod: receivedMethod,
            commissionPercent: percent,
            payoutStatus: .pending,
            note: note
        )
        store.addCommission(entry)
        dismiss()
    }
}

private struct MarkCommissionSentSheet: View {
    @Environment(AccountingStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    let entry: CommissionEntry
    @State private var payoutMethod: PaymentMethod = .binance
    @State private var payoutDate: Date = Date()

    var body: some View {
        NavigationStack {
            Form {
                Section("Confirmar Envío") {
                    HStack {
                        Text("Monto a enviar")
                        Spacer()
                        Text(AppFormatters.money(entry.netToSend, currency: entry.currency))
                            .fontWeight(.bold)
                            .foregroundStyle(AppTheme.accentPurple)
                    }
                    DatePicker("Fecha de envío", selection: $payoutDate, displayedComponents: [.date])
                }

                Section("Método usado para enviarle") {
                    PaymentMethodPickerGrid(selection: $payoutMethod)
                        .padding(.vertical, 4)
                }
            }
            .navigationTitle("Marcar como Enviado")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Confirmar") {
                        store.markCommissionSent(id: entry.id, payoutMethod: payoutMethod, payoutDate: payoutDate)
                        dismiss()
                    }
                }
            }
            .onAppear {
                payoutMethod = entry.receivedMethod
            }
        }
    }
}
