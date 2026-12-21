import SwiftUI

struct CommissionsView: View {
    @Environment(AccountingStore.self) private var store
    @Environment(ExchangeRateService.self) private var fx

    @State private var filterStatus: FilterMode = .all
    @State private var showAddCommission = false

    enum FilterMode: String, CaseIterable, Identifiable {
        case all = "Todos"
        case pending = "Pendientes"
        case sent = "Enviados"
        var id: String { rawValue }
    }

    struct ClientCommissionGroup: Identifiable {
        let clientId: UUID
        let clientName: String
        let entries: [CommissionEntry]
        let primaryCurrency: String
        let totalGross: Double
        let totalFee: Double
        let totalPendingToSend: Double
        let pendingCount: Int

        var id: UUID { clientId }
    }

    private var cur: String { store.displayCurrency }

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

    /// Groups all commission movements by client so the list stays clean and never repeats cards for the same client.
    private var groupedByClient: [ClientCommissionGroup] {
        let grouped = Dictionary(grouping: filteredEntries, by: \.clientId)
        return grouped.map { clientId, entries in
            let name = store.clientName(for: clientId, fallback: "Cliente %")
            // Determine dominant currency for this client's commissions
            let currencyCounts = Dictionary(grouping: entries, by: \.currency).mapValues(\.count)
            let primaryCurrency = currencyCounts.max(by: { $0.value < $1.value })?.key ?? cur
            let code = CurrencyCode.from(primaryCurrency)

            let gross = AccountingMath.roundCurrency(
                entries.reduce(0.0) { $0 + fx.convert($1.grossAmount, from: $1.currency, to: primaryCurrency) },
                currency: code
            )
            let fee = AccountingMath.roundCurrency(
                entries.reduce(0.0) { $0 + fx.convert($1.commissionFee, from: $1.currency, to: primaryCurrency) },
                currency: code
            )
            let pendingEntries = entries.filter { $0.payoutStatus == .pending }
            let pendingToSend = AccountingMath.roundCurrency(
                pendingEntries.reduce(0.0) { $0 + fx.convert($1.netToSend, from: $1.currency, to: primaryCurrency) },
                currency: code
            )

            return ClientCommissionGroup(
                clientId: clientId,
                clientName: name,
                entries: entries.sorted { $0.date > $1.date },
                primaryCurrency: primaryCurrency,
                totalGross: gross,
                totalFee: fee,
                totalPendingToSend: pendingToSend,
                pendingCount: pendingEntries.count
            )
        }
        .sorted { lhs, rhs in
            if lhs.pendingCount != rhs.pendingCount { return lhs.pendingCount > rhs.pendingCount }
            return (lhs.entries.first?.date ?? .distantPast) > (rhs.entries.first?.date ?? .distantPast)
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

                    if groupedByClient.isEmpty {
                        EmptyStateCard(
                            icon: "percent",
                            title: "Sin pagos por comisión",
                            message: "Registra pagos de clientes a los que les retienes un % y les envías el resto. Todos los pagos del mismo cliente se agrupan automáticamente.",
                            actionTitle: "Registrar Pago %"
                        ) {
                            showAddCommission = true
                        }
                    } else {
                        ForEach(groupedByClient) { group in
                            NavigationLink {
                                ClientCommissionsDetailView(clientId: group.clientId, filterStatus: filterStatus)
                            } label: {
                                ClientCommissionGroupCard(group: group)
                            }
                            .buttonStyle(.plain)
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
        }
    }

    private var summaryCards: some View {
        HStack(spacing: 12) {
            MetricMiniCard(
                title: "Tu Ganancia (\(cur))",
                value: AppFormatters.money(store.totalCommissionEarned(in: cur, fx: fx), currency: cur),
                subtitle: "Bruto: \(AppFormatters.compactAmount(store.totalCommissionGross(in: cur, fx: fx), currency: cur)) \(cur)",
                icon: "sparkles",
                tint: AppTheme.success
            )
            MetricMiniCard(
                title: "Por Enviar (\(cur))",
                value: AppFormatters.money(store.totalCommissionPendingToSend(in: cur, fx: fx), currency: cur),
                subtitle: "Enviado: \(AppFormatters.compactAmount(store.totalCommissionSent(in: cur, fx: fx), currency: cur)) \(cur)",
                icon: "paperplane.fill",
                tint: store.totalCommissionPendingToSend(in: cur, fx: fx) > 0 ? AppTheme.danger : AppTheme.accent
            )
        }
    }
}

private struct ClientCommissionGroupCard: View {
    let group: CommissionsView.ClientCommissionGroup

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                ZStack {
                    Circle()
                        .fill(AppTheme.accentPurple.opacity(0.20))
                        .frame(width: 44, height: 44)
                    Text(String(group.clientName.prefix(2)).uppercased())
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(AppTheme.accentPurple)
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text(group.clientName)
                        .font(.headline)
                        .foregroundStyle(.white)
                    Text("\(group.entries.count) pago(s) • Moneda principal: \(group.primaryCurrency)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                if group.pendingCount > 0 {
                    StatusChip(text: "\(group.pendingCount) pend.", tint: AppTheme.warning)
                } else {
                    StatusChip(text: "Al día", tint: AppTheme.success)
                }
            }

            HStack(spacing: 8) {
                miniStat(title: "Recibido", value: AppFormatters.money(group.totalGross, currency: group.primaryCurrency), tint: .white)
                miniStat(title: "Tu Ganancia", value: AppFormatters.money(group.totalFee, currency: group.primaryCurrency), tint: AppTheme.success)
                miniStat(title: "Por Enviar", value: AppFormatters.money(group.totalPendingToSend, currency: group.primaryCurrency), tint: group.totalPendingToSend > 0 ? AppTheme.warning : .secondary)
            }

            let methods = Array(Set(group.entries.map(\.receivedMethod))).sorted { $0.rawValue < $1.rawValue }
            HStack(spacing: 6) {
                ForEach(methods.prefix(3)) { m in
                    PaymentMethodPill(method: m)
                }
                Spacer()
                Label("Ver detalle", systemImage: "chevron.right")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
        }
        .glassCard()
    }

    private func miniStat(title: String, value: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.caption2)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.caption.weight(.bold))
                .foregroundStyle(tint)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(9)
        .background(AppTheme.surfaceElevated, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

// MARK: - Client Commissions Detail View (All movements for 1 client + Edit / Mark Sent / Delete)

struct ClientCommissionsDetailView: View {
    @Environment(AccountingStore.self) private var store
    @Environment(ExchangeRateService.self) private var fx

    let clientId: UUID
    let filterStatus: CommissionsView.FilterMode

    @State private var showAddForClient = false
    @State private var entryToEdit: CommissionEntry? = nil
    @State private var entryToMarkSent: CommissionEntry? = nil

    private var clientName: String {
        store.clientName(for: clientId, fallback: "Cliente %")
    }

    private var entries: [CommissionEntry] {
        let mine = store.commissions.filter { $0.clientId == clientId }
        switch filterStatus {
        case .all: return mine.sorted { $0.date > $1.date }
        case .pending: return mine.filter { $0.payoutStatus == .pending }.sorted { $0.date > $1.date }
        case .sent: return mine.filter { $0.payoutStatus == .sent }.sorted { $0.date > $1.date }
        }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                if entries.isEmpty {
                    EmptyStateCard(
                        icon: "checkmark.circle.fill",
                        title: "Sin movimientos en este filtro",
                        message: "Agrega un nuevo pago para \(clientName) con el botón +."
                    )
                } else {
                    ForEach(entries) { entry in
                        CommissionEntryCard(
                            entry: entry,
                            onEdit: { entryToEdit = entry },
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
        .navigationTitle(clientName)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showAddForClient = true
                } label: {
                    Image(systemName: "plus.circle.fill")
                        .font(.title3)
                }
            }
        }
        .sheet(isPresented: $showAddForClient) {
            AddCommissionSheet(preselectedClientId: clientId)
        }
        .sheet(item: $entryToEdit) { entry in
            AddCommissionSheet(editingEntry: entry)
        }
        .sheet(item: $entryToMarkSent) { entry in
            MarkCommissionSentSheet(entry: entry)
        }
    }
}

private struct CommissionEntryCard: View {
    let entry: CommissionEntry
    let onEdit: () -> Void
    let onMarkSent: () -> Void
    let onRevertPending: () -> Void
    let onDelete: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                PaymentMethodIcon(method: entry.receivedMethod, size: 40)
                VStack(alignment: .leading, spacing: 3) {
                    Text(AppFormatters.fullDate(entry.date))
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.white)
                    Text("Recibido por \(entry.receivedMethod.displayName) • \(entry.currency)")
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

            HStack(spacing: 8) {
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

                Button(action: onEdit) {
                    Image(systemName: "pencil")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(AppTheme.accent)
                        .padding(9)
                        .background(AppTheme.accent.opacity(0.16), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(.plain)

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
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(9)
        .background(AppTheme.surfaceElevated, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

struct AddCommissionSheet: View {
    @Environment(AccountingStore.self) private var store
    @Environment(ExchangeRateService.self) private var fx
    @Environment(\.dismiss) private var dismiss

    var preselectedClientId: UUID? = nil
    var editingEntry: CommissionEntry? = nil

    @State private var selectedClientId: UUID? = nil
    @State private var newClientName: String = ""
    @State private var grossAmountText: String = ""
    @State private var commissionPercentText: String = "10"
    @State private var currency: String = "COP"
    @State private var receivedMethod: PaymentMethod = .nequi
    @State private var date: Date = Date()
    @State private var note: String = ""
    @State private var aiHint: String? = nil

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
                        if editingEntry == nil, let client = store.client(for: newValue) {
                            applyLearnedDefaults(for: client)
                        }
                    }

                    if selectedClientId == nil {
                        TextField("Nombre del cliente", text: $newClientName)
                    }

                    if let aiHint {
                        Label(aiHint, systemImage: "sparkles")
                            .font(.caption)
                            .foregroundStyle(AppTheme.accentPurple)
                    }
                }

                Section("Cálculo de Comisión") {
                    TextField("Monto recibido (ej. 500000 o 100)", text: $grossAmountText)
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
                        Text("COP").tag("COP")
                        Text("USDT").tag("USDT")
                        Text("USD").tag("USD")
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
                            if currency == "COP" {
                                HStack {
                                    Text("Equivalente en USDT")
                                        .foregroundStyle(.secondary)
                                    Spacer()
                                    Text(AppFormatters.money(fx.convert(gross, from: "COP", to: "USDT"), currency: "USDT"))
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(AppTheme.warning)
                                }
                            } else {
                                HStack {
                                    Text("Equivalente en COP")
                                        .foregroundStyle(.secondary)
                                    Spacer()
                                    Text(AppFormatters.money(fx.convert(gross, from: currency, to: "COP"), currency: "COP"))
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(AppTheme.warning)
                                }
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
            .navigationTitle(editingEntry == nil ? "Nuevo Pago %" : "Editar Pago %")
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
            .onAppear {
                if let editingEntry {
                    selectedClientId = editingEntry.clientId
                    grossAmountText = AppFormatters.compactAmount(editingEntry.grossAmount, currency: "USDT")
                    commissionPercentText = AppFormatters.compactAmount(editingEntry.commissionPercent)
                    currency = editingEntry.currency
                    receivedMethod = editingEntry.receivedMethod
                    date = editingEntry.date
                    note = editingEntry.note
                } else if let preselectedClientId {
                    selectedClientId = preselectedClientId
                    if let client = store.client(for: preselectedClientId) {
                        applyLearnedDefaults(for: client)
                    }
                } else {
                    currency = store.displayCurrency
                }
            }
        }
    }

    private func applyLearnedDefaults(for client: Client) {
        let profile = WalletIntelligenceEngine.learnedProfile(for: client, in: store)
        if profile.transactionCount > 0 {
            currency = profile.preferredCurrency
            receivedMethod = profile.preferredMethod
            if let pct = profile.averageCommissionPercent {
                commissionPercentText = AppFormatters.compactAmount(pct)
            }
            aiHint = "IA sugirió: \(profile.preferredCurrency) • \(profile.preferredMethod.displayName)"
        } else if client.defaultCommissionPercent > 0 {
            commissionPercentText = AppFormatters.compactAmount(client.defaultCommissionPercent)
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

        if var updated = editingEntry {
            updated.clientId = finalClientId
            updated.date = date
            updated.grossAmount = gross
            updated.currency = currency
            updated.receivedMethod = receivedMethod
            updated.commissionPercent = percent
            updated.note = note
            store.updateCommission(updated)
        } else {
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
        }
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
