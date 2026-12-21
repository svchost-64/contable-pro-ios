import SwiftUI
import UniformTypeIdentifiers
import UIKit

/// Unified Personal Finance ("Mi Dinero") hub: Personal Expenses + Real Bank Balances + Clients & Backup.
struct AccountsAndClientsView: View {
    @Environment(AccountingStore.self) private var store
    @Environment(ExchangeRateService.self) private var fx

    enum SubTab: String, CaseIterable, Identifiable {
        case expenses = "Mis Gastos"
        case banks = "Mis Bancos"
        case clients = "Clientes"
        var id: String { rawValue }
    }

    @State private var activeSubTab: SubTab = .expenses
    @State private var showAddExpense = false
    @State private var editingExpense: PersonalExpense? = nil
    @State private var showAddBank = false
    @State private var editingBank: PersonalBankAccount? = nil
    @State private var showAddClient = false
    @State private var editingClient: Client? = nil
    @State private var statementClientId: UUID? = nil

    @State private var showImporter = false
    @State private var showPasteImport = false
    @State private var pastedJSONText = ""
    @State private var showResetConfirm = false
    @State private var alertMessage: String? = nil

    private var cur: String { store.displayCurrency }

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                Picker("Sección", selection: $activeSubTab) {
                    ForEach(SubTab.allCases) { tab in
                        Text(tab.rawValue).tag(tab)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 16)
                .padding(.top, 8)

                ScrollView {
                    VStack(spacing: 16) {
                        switch activeSubTab {
                        case .expenses:
                            personalExpensesSection
                        case .banks:
                            realBanksSection
                            paymentFlowsSection
                        case .clients:
                            clientsSection
                            backupSection
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 20)
                }
            }
            .background(AppTheme.background.ignoresSafeArea())
            .navigationTitle("Mi Dinero")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        switch activeSubTab {
                        case .expenses: showAddExpense = true
                        case .banks: showAddBank = true
                        case .clients: showAddClient = true
                        }
                    } label: {
                        Image(systemName: "plus.circle.fill")
                            .font(.title3)
                    }
                }
            }
            .sheet(isPresented: $showAddExpense) {
                PersonalExpenseEditorSheet(existing: nil)
            }
            .sheet(item: $editingExpense) { exp in
                PersonalExpenseEditorSheet(existing: exp)
            }
            .sheet(isPresented: $showAddBank) {
                BankAccountEditorSheet(existing: nil)
            }
            .sheet(item: $editingBank) { bank in
                BankAccountEditorSheet(existing: bank)
            }
            .sheet(isPresented: $showAddClient) {
                ClientEditorSheet(existing: nil)
            }
            .sheet(item: $editingClient) { client in
                ClientEditorSheet(existing: client)
            }
            .sheet(isPresented: Binding(get: { statementClientId != nil }, set: { if !$0 { statementClientId = nil } })) {
                if let cid = statementClientId {
                    ClientStatementSheet(clientId: cid)
                }
            }
            .fileImporter(
                isPresented: $showImporter,
                allowedContentTypes: [.json, .plainText, .data, .item],
                allowsMultipleSelection: false
            ) { result in
                handleImport(result)
            }
            .sheet(isPresented: $showPasteImport) {
                pasteJSONSheet
            }
            .confirmationDialog("¿Restaurar al saldo inicial (Brawl Stars + 8BP IOS)?", isPresented: $showResetConfirm, titleVisibility: .visible) {
                Button("Restaurar Saldo Inicial", role: .destructive) {
                    store.resetToInitialSeed()
                }
                Button("Cancelar", role: .cancel) {}
            }
            .alert("Respaldo", isPresented: Binding(get: { alertMessage != nil }, set: { if !$0 { alertMessage = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(alertMessage ?? "")
            }
        }
    }

    // MARK: - Tab 1: Personal Expenses

    @ViewBuilder
    private var personalExpensesSection: some View {
        let totalSpent = store.totalPersonalExpenses(in: cur, fx: fx)
        let realBanksTotal = store.totalRealBankBalance(in: cur, fx: fx)

        HStack(spacing: 12) {
            MetricMiniCard(
                title: "Mis Gastos (\(cur))",
                value: AppFormatters.money(totalSpent, currency: cur),
                subtitle: "\(store.personalExpenses.count) registro(s)",
                icon: "cart.fill.badge.minus",
                tint: AppTheme.danger
            )
            MetricMiniCard(
                title: "En Mis Bancos",
                value: AppFormatters.money(realBanksTotal, currency: cur),
                subtitle: "\(store.bankAccounts.count) cuenta(s)",
                icon: "building.columns.fill",
                tint: AppTheme.success
            )
        }

        if store.personalExpenses.isEmpty {
            EmptyStateCard(
                icon: "tshirt.fill",
                title: "Sin gastos personales",
                message: "Anota en qué gastas (ropa, comida, transporte, servicios), cómo pagaste (efectivo, Nequi, Bancolombia) y cuándo.",
                actionTitle: "Registrar Gasto"
            ) {
                showAddExpense = true
            }
        } else {
            ForEach(store.personalExpenses) { exp in
                Button {
                    editingExpense = exp
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: exp.category.systemImage)
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(AppTheme.danger)
                            .frame(width: 40, height: 40)
                            .background(AppTheme.danger.opacity(0.16), in: RoundedRectangle(cornerRadius: 12, style: .continuous))

                        VStack(alignment: .leading, spacing: 3) {
                            Text(exp.title)
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(.white)
                            Text("\(exp.category.label) • \(exp.method.displayName) • \(AppFormatters.fullDate(exp.date))")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }

                        Spacer()

                        Text("-\(AppFormatters.money(exp.amount, currency: exp.currency))")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(AppTheme.danger)
                    }
                    .glassCard(padding: 13)
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: - Tab 2: Real Bank / Wallet Balances

    @ViewBuilder
    private var realBanksSection: some View {
        let totalReal = store.totalRealBankBalance(in: cur, fx: fx)

        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Mi Dinero Real Hoy (\(cur))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(AppFormatters.money(totalReal, currency: cur))
                        .font(.title2.weight(.bold))
                        .foregroundStyle(AppTheme.success)
                }
                Spacer()
                Button("+ Cuenta") {
                    showAddBank = true
                }
                .font(.caption.weight(.bold))
                .foregroundStyle(.white)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(AppTheme.accent, in: Capsule())
            }
            .glassCard()

            Text("Toca cualquier cuenta para actualizar cuánto tienes ahora:")
                .font(.caption2)
                .foregroundStyle(.secondary)

            ForEach(store.bankAccounts) { bank in
                Button {
                    editingBank = bank
                } label: {
                    HStack(spacing: 12) {
                        PaymentMethodIcon(method: bank.method, size: 42)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(bank.name)
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(.white)
                            Text("Actualizado: \(AppFormatters.shortMonthDay(bank.updatedAt)) • \(bank.currency)")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        VStack(alignment: .trailing, spacing: 2) {
                            Text(AppFormatters.money(bank.balance, currency: bank.currency))
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(bank.balance > 0 ? AppTheme.success : .secondary)
                            if bank.currency != cur && bank.balance > 0 {
                                Text("≈ \(AppFormatters.money(fx.convert(bank.balance, from: bank.currency, to: cur), currency: cur))")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    .glassCard(padding: 13)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var paymentFlowsSection: some View {
        let summaries = store.methodSummaries(in: cur, fx: fx).filter { $0.txCount > 0 }
        return VStack(alignment: .leading, spacing: 10) {
            Text("Movimientos Acumulados del Negocio (\(cur))")
                .font(.headline)
                .foregroundStyle(.white)

            if summaries.isEmpty {
                Text("Sin movimientos registrados aún.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .glassCard()
            } else {
                VStack(spacing: 10) {
                    ForEach(summaries) { item in
                        HStack(spacing: 12) {
                            PaymentMethodIcon(method: item.method, size: 36)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.method.displayName)
                                    .font(.subheadline.weight(.bold))
                                    .foregroundStyle(.white)
                                Text("Entradas: \(AppFormatters.compactAmount(item.inflow, currency: item.currency)) • Salidas: \(AppFormatters.compactAmount(item.outflow, currency: item.currency))")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text(AppFormatters.money(item.net, currency: item.currency))
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(item.net > 0 ? AppTheme.success : .secondary)
                        }
                        if item.id != summaries.last?.id {
                            Divider().overlay(AppTheme.border)
                        }
                    }
                }
                .glassCard(padding: 14)
            }
        }
    }

    // MARK: - Tab 3: Clients & Backup

    private var clientsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Directorio de Clientes (\(store.clients.count))")
                    .font(.headline)
                    .foregroundStyle(.white)
                Spacer()
                Button("+ Agregar") {
                    showAddClient = true
                }
                .font(.caption.weight(.bold))
                .foregroundStyle(AppTheme.accent)
            }

            if store.clients.isEmpty {
                EmptyStateCard(
                    icon: "person.2.fill",
                    title: "Sin clientes",
                    message: "Agrega tus clientes de proyectos, comisiones % o ventas.",
                    actionTitle: "Nuevo Cliente"
                ) {
                    showAddClient = true
                }
            } else {
                ForEach(store.clients) { client in
                    HStack(spacing: 12) {
                        Button {
                            editingClient = client
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: client.type.systemImage)
                                    .font(.title3)
                                    .foregroundStyle(AppTheme.accent)
                                    .frame(width: 40, height: 40)
                                    .background(AppTheme.accent.opacity(0.16), in: Circle())

                                VStack(alignment: .leading, spacing: 3) {
                                    Text(client.name)
                                        .font(.subheadline.weight(.bold))
                                        .foregroundStyle(.white)
                                    Text(client.type.label + (client.defaultCommissionPercent > 0 ? " • \(AppFormatters.percent(client.defaultCommissionPercent))" : ""))
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                            }
                        }
                        .buttonStyle(.plain)

                        Button {
                            statementClientId = client.id
                        } label: {
                            Image(systemName: "photo.badge.arrow.down")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(AppTheme.accentPurple)
                                .padding(8)
                                .background(AppTheme.accentPurple.opacity(0.16), in: Circle())
                        }
                        .buttonStyle(.plain)
                    }
                    .glassCard(padding: 14)
                }
            }
        }
    }

    private var backupSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Protección Anti-Borrado y Respaldo")
                .font(.headline)
                .foregroundStyle(.white)

            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "checkmark.shield.fill")
                        .foregroundStyle(AppTheme.success)
                        .font(.title3)
                    Text("Auto-respaldo en Keychain + Archivos (En mi iPhone → ContablePro → ContablePro_AutoBackup.json). Instala el nuevo IPA encima sin desinstalar para conservar todo.")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }

                if let backupURL = temporaryBackupURL() {
                    ShareLink(item: backupURL) {
                        Label("Exportar Respaldo JSON", systemImage: "square.and.arrow.up")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(AppTheme.accent, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                }

                Button {
                    showImporter = true
                } label: {
                    Label("Importar Archivo JSON", systemImage: "square.and.arrow.down")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(AppTheme.surfaceElevated, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)

                HStack(spacing: 10) {
                    Button {
                        if let data = try? store.exportJSONData(), let text = String(data: data, encoding: .utf8) {
                            UIPasteboard.general.string = text
                            alertMessage = "Respaldo JSON copiado al portapapeles."
                        }
                    } label: {
                        Label("Copiar JSON", systemImage: "doc.on.doc")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(AppTheme.surfaceElevated, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(.plain)

                    Button {
                        pastedJSONText = ""
                        showPasteImport = true
                    } label: {
                        Label("Pegar JSON", systemImage: "doc.on.clipboard")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(AppTheme.accentPurple.opacity(0.35), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }

                Button(role: .destructive) {
                    showResetConfirm = true
                } label: {
                    Label("Restaurar Saldo Inicial", systemImage: "arrow.counterclockwise")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AppTheme.danger)
                        .padding(.top, 4)
                }
            }
            .glassCard(padding: 14)
        }
    }

    private var pasteJSONSheet: some View {
        NavigationStack {
            VStack(spacing: 12) {
                Text("Pega aquí tu respaldo JSON:")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)

                TextEditor(text: $pastedJSONText)
                    .font(.system(.caption, design: .monospaced))
                    .padding(8)
                    .background(AppTheme.surfaceElevated, in: RoundedRectangle(cornerRadius: 12, style: .continuous))

                Button {
                    if let clip = UIPasteboard.general.string {
                        pastedJSONText = clip
                    }
                } label: {
                    Label("Pegar desde Portapapeles", systemImage: "doc.on.clipboard")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(AppTheme.surfaceElevated, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
            }
            .padding(16)
            .background(AppTheme.background.ignoresSafeArea())
            .navigationTitle("Pegar Respaldo JSON")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") { showPasteImport = false }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Restaurar") {
                        importFromRawString(pastedJSONText)
                        showPasteImport = false
                    }
                    .disabled(pastedJSONText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }

    private func temporaryBackupURL() -> URL? {
        guard let data = try? store.exportJSONData() else { return nil }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("ContablePro_Backup.json")
        try? data.write(to: url, options: .atomic)
        return url
    }

    private func handleImport(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            guard let url = urls.first else { return }
            let access = url.startAccessingSecurityScopedResource()
            defer { if access { url.stopAccessingSecurityScopedResource() } }
            do {
                let data = try Data(contentsOf: url)
                try store.importJSONData(data)
                alertMessage = "Respaldo importado: \(store.clients.count) clientes, \(store.projects.count) proyectos, \(store.commissions.count) comisiones, \(store.sales.count) ventas, \(store.personalExpenses.count) gastos."
            } catch {
                alertMessage = "Error al importar archivo: \(error.localizedDescription)"
            }
        case .failure(let error):
            alertMessage = "No se pudo abrir el archivo: \(error.localizedDescription)"
        }
    }

    private func importFromRawString(_ raw: String) {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let data = trimmed.data(using: .utf8) else {
            alertMessage = "El texto pegado no es UTF-8 válido."
            return
        }
        do {
            try store.importJSONData(data)
            alertMessage = "Respaldo restaurado: \(store.clients.count) clientes, \(store.projects.count) proyectos, \(store.commissions.count) comisiones, \(store.sales.count) ventas, \(store.personalExpenses.count) gastos."
        } catch {
            alertMessage = "JSON inválido: \(error.localizedDescription)"
        }
    }
}

// MARK: - Personal Expense Editor Sheet

struct PersonalExpenseEditorSheet: View {
    @Environment(AccountingStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    let existing: PersonalExpense?

    @State private var title = ""
    @State private var category: ExpenseCategory = .ropa
    @State private var amountText = ""
    @State private var currency = "COP"
    @State private var method: PaymentMethod = .efectivo
    @State private var date = Date()
    @State private var note = ""
    @State private var deductFromBank = true

    private var parsedAmount: Double {
        Double(amountText.replacingOccurrences(of: ",", with: ".")) ?? 0
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("¿Qué compraste o pagaste?") {
                    TextField("Ej: Compré ropa, Almuerzo, Uber", text: $title)
                    Picker("Categoría", selection: $category) {
                        ForEach(ExpenseCategory.allCases) { cat in
                            Label(cat.label, systemImage: cat.systemImage).tag(cat)
                        }
                    }
                    TextField("Monto", text: $amountText)
                        .keyboardType(.decimalPad)
                    Picker("Moneda", selection: $currency) {
                        Text("COP").tag("COP")
                        Text("USDT").tag("USDT")
                        Text("USD").tag("USD")
                    }
                    DatePicker("Fecha", selection: $date, displayedComponents: [.date])
                }

                Section("¿Cómo pagaste?") {
                    PaymentMethodPickerGrid(selection: $method)
                        .padding(.vertical, 4)
                    if existing == nil {
                        Toggle("Descontar automáticamente de mi cuenta \(method.displayName)", isOn: $deductFromBank)
                    }
                }

                Section("Nota (opcional)") {
                    TextField("Detalle adicional...", text: $note)
                }

                if let existing {
                    Section {
                        Button(role: .destructive) {
                            store.deletePersonalExpense(id: existing.id)
                            dismiss()
                        } label: {
                            Label("Eliminar Gasto", systemImage: "trash")
                        }
                    }
                }
            }
            .navigationTitle(existing == nil ? "Nuevo Gasto" : "Editar Gasto")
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
                if let existing {
                    title = existing.title
                    category = existing.category
                    amountText = AppFormatters.compactAmount(existing.amount, currency: "USDT")
                    currency = existing.currency
                    method = existing.method
                    date = existing.date
                    note = existing.note
                }
            }
        }
    }

    private func save() {
        let finalTitle = title.trimmingCharacters(in: .whitespaces).isEmpty ? category.label : title.trimmingCharacters(in: .whitespaces)
        if var updated = existing {
            updated.title = finalTitle
            updated.category = category
            updated.amount = parsedAmount
            updated.currency = currency
            updated.method = method
            updated.date = date
            updated.note = note
            store.updatePersonalExpense(updated)
        } else {
            let exp = PersonalExpense(
                date: date,
                title: finalTitle,
                category: category,
                amount: parsedAmount,
                currency: currency,
                method: method,
                note: note
            )
            store.addPersonalExpense(exp, deductFromBank: deductFromBank)
        }
        dismiss()
    }
}

// MARK: - Bank Account Editor Sheet

struct BankAccountEditorSheet: View {
    @Environment(AccountingStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    let existing: PersonalBankAccount?

    @State private var name = ""
    @State private var method: PaymentMethod = .bancolombia
    @State private var balanceText = ""
    @State private var currency = "COP"
    @State private var notes = ""

    private var parsedBalance: Double {
        max(0, Double(balanceText.replacingOccurrences(of: ",", with: ".")) ?? 0)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Cuenta o Banco Real") {
                    TextField("Nombre (ej. Bancolombia Ahorros, Nequi)", text: $name)
                    TextField("Saldo actual exacto", text: $balanceText)
                        .keyboardType(.decimalPad)
                    Picker("Moneda", selection: $currency) {
                        Text("COP").tag("COP")
                        Text("USDT").tag("USDT")
                        Text("USD").tag("USD")
                    }
                }

                Section("Ícono / Plataforma") {
                    PaymentMethodPickerGrid(selection: $method)
                        .padding(.vertical, 4)
                }

                Section("Nota (opcional)") {
                    TextField("Número o etiqueta...", text: $notes)
                }

                if let existing {
                    Section {
                        Button(role: .destructive) {
                            store.deleteBankAccount(id: existing.id)
                            dismiss()
                        } label: {
                            Label("Eliminar Cuenta", systemImage: "trash")
                        }
                    }
                }
            }
            .navigationTitle(existing == nil ? "Nueva Cuenta" : "Actualizar Saldo")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Guardar") { save() }
                }
            }
            .onAppear {
                if let existing {
                    name = existing.name
                    method = existing.method
                    balanceText = AppFormatters.compactAmount(existing.balance, currency: "USDT")
                    currency = existing.currency
                    notes = existing.notes
                }
            }
        }
    }

    private func save() {
        let finalName = name.trimmingCharacters(in: .whitespaces).isEmpty ? method.displayName : name.trimmingCharacters(in: .whitespaces)
        if var updated = existing {
            updated.name = finalName
            updated.method = method
            updated.balance = parsedBalance
            updated.currency = currency
            updated.notes = notes
            store.updateBankAccount(updated)
        } else {
            let acc = PersonalBankAccount(
                name: finalName,
                method: method,
                balance: parsedBalance,
                currency: currency,
                notes: notes
            )
            store.addBankAccount(acc)
        }
        dismiss()
    }
}

// MARK: - Client Editor Sheet

struct ClientEditorSheet: View {
    @Environment(AccountingStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    let existing: Client?

    @State private var name = ""
    @State private var alias = ""
    @State private var contact = ""
    @State private var type: ClientType = .mixed
    @State private var commissionText = "10"
    @State private var notes = ""

    var body: some View {
        NavigationStack {
            Form {
                Section("Información del Cliente") {
                    TextField("Nombre", text: $name)
                    TextField("Alias / etiqueta (opcional)", text: $alias)
                    TextField("WhatsApp / Telegram (opcional)", text: $contact)
                    Picker("Tipo principal", selection: $type) {
                        ForEach(ClientType.allCases) { t in
                            Text(t.label).tag(t)
                        }
                    }
                }

                if type == .commissionPassThrough || type == .mixed {
                    Section("Comisión por defecto") {
                        HStack {
                            Text("Porcentaje (%)")
                            Spacer()
                            TextField("10", text: $commissionText)
                                .keyboardType(.decimalPad)
                                .multilineTextAlignment(.trailing)
                                .frame(width: 80)
                        }
                    }
                }

                Section("Notas") {
                    TextField("Notas internas", text: $notes)
                }

                if let existing {
                    Section {
                        Button(role: .destructive) {
                            store.deleteClient(id: existing.id)
                            dismiss()
                        } label: {
                            Label("Eliminar Cliente", systemImage: "trash")
                        }
                    }
                }
            }
            .navigationTitle(existing == nil ? "Nuevo Cliente" : "Editar Cliente")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Guardar") { save() }
                        .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .onAppear {
                guard let existing else { return }
                name = existing.name
                alias = existing.alias
                contact = existing.contact
                type = existing.type
                commissionText = AppFormatters.compactAmount(existing.defaultCommissionPercent)
                notes = existing.notes
            }
        }
    }

    private func save() {
        let pct = max(0, min(100, Double(commissionText.replacingOccurrences(of: ",", with: ".")) ?? 0))
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        if var updated = existing {
            updated.name = trimmed
            updated.alias = alias
            updated.contact = contact
            updated.type = type
            updated.defaultCommissionPercent = pct
            updated.notes = notes
            store.updateClient(updated)
        } else {
            let created = Client(
                name: trimmed,
                alias: alias,
                contact: contact,
                type: type,
                defaultCommissionPercent: pct,
                notes: notes
            )
            store.addClient(created)
        }
        dismiss()
    }
}
