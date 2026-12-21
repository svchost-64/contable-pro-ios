import SwiftUI
import UIKit

struct ProjectsView: View {
    @Environment(AccountingStore.self) private var store
    @Environment(ExchangeRateService.self) private var fx

    @State private var selectedClientId: UUID? = nil
    @State private var showAddProject = false
    @State private var copiedBanner = false

    private var cur: String { store.displayCurrency }

    private var filteredProjects: [DebtProject] {
        guard let selectedClientId else { return store.projects }
        return store.projects.filter { $0.clientId == selectedClientId }
    }

    private var filteredTotal: Double {
        let sum = filteredProjects.reduce(0.0) { $0 + fx.convert($1.totalAmount, from: $1.currency, to: cur) }
        return AccountingMath.roundCurrency(sum, currency: CurrencyCode.from(cur))
    }

    private var filteredPaid: Double {
        let sum = filteredProjects.reduce(0.0) { acc, p in
            acc + p.payments.reduce(0.0) { $0 + fx.convert($1.amount, from: $1.currency, to: cur) }
        }
        return AccountingMath.roundCurrency(sum, currency: CurrencyCode.from(cur))
    }

    private var filteredRemaining: Double {
        AccountingMath.roundCurrency(max(0, filteredTotal - filteredPaid), currency: CurrencyCode.from(cur))
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    clientFilterBar
                    summaryHeaderCard

                    if filteredProjects.isEmpty {
                        EmptyStateCard(
                            icon: "folder.badge.plus",
                            title: "Sin proyectos",
                            message: "Crea un proyecto o deuda para empezar a registrar abonos por Binance, Nequi u otros métodos.",
                            actionTitle: "Nuevo Proyecto"
                        ) {
                            showAddProject = true
                        }
                    } else {
                        ForEach(filteredProjects) { project in
                            NavigationLink {
                                ProjectDetailView(projectId: project.id)
                            } label: {
                                ProjectCardView(
                                    project: project,
                                    clientName: store.clientName(for: project.clientId)
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
            .background(AppTheme.background.ignoresSafeArea())
            .navigationTitle("Proyectos y Deudas")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if let targetClientId = selectedClientId ?? store.clients.first?.id {
                        Button {
                            let text = store.formattedStatement(forClient: targetClientId)
                            UIPasteboard.general.string = text
                            withAnimation { copiedBanner = true }
                            DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                                withAnimation { copiedBanner = false }
                            }
                        } label: {
                            Label("Copiar Resumen", systemImage: "doc.on.doc")
                                .font(.caption.weight(.semibold))
                        }
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showAddProject = true
                    } label: {
                        Image(systemName: "plus.circle.fill")
                            .font(.title3)
                    }
                }
            }
            .overlay(alignment: .top) {
                if copiedBanner {
                    Text("Resumen copiado al portapapeles")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(AppTheme.success, in: Capsule())
                        .padding(.top, 8)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }
            }
            .sheet(isPresented: $showAddProject) {
                AddProjectSheet(preselectedClientId: selectedClientId)
            }
        }
    }

    private var clientFilterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                filterChip(title: "Todos", isSelected: selectedClientId == nil) {
                    selectedClientId = nil
                }
                ForEach(store.clients) { client in
                    filterChip(title: client.name, isSelected: selectedClientId == client.id) {
                        selectedClientId = client.id
                    }
                }
            }
        }
    }

    private func filterChip(title: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(isSelected ? .white : .secondary)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(
                    Capsule()
                        .fill(isSelected ? AppTheme.accent : AppTheme.surface)
                        .overlay(Capsule().stroke(AppTheme.border, lineWidth: 1))
                )
        }
        .buttonStyle(.plain)
    }

    private var summaryHeaderCard: some View {
        VStack(spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Saldo Pendiente (\(cur))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(AppFormatters.money(filteredRemaining, currency: cur))
                        .font(.title2.weight(.bold))
                        .foregroundStyle(filteredRemaining > 0 ? AppTheme.warning : AppTheme.success)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 4) {
                    Text("Pagado / Total")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text("\(AppFormatters.compactAmount(filteredPaid, currency: cur)) / \(AppFormatters.compactAmount(filteredTotal, currency: cur)) \(cur)")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.white)
                }
            }

            StyledProgressBar(
                progress: AccountingMath.progress(total: filteredTotal, paid: filteredPaid),
                tint: AppTheme.success,
                height: 9
            )
        }
        .glassCard()
    }
}

private struct ProjectCardView: View {
    let project: DebtProject
    let clientName: String

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(project.title)
                        .font(.headline)
                        .foregroundStyle(.white)
                    Text("\(clientName) • \(project.payments.count) abonos")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                StatusChip(
                    text: project.isPaidOff ? "Pagado" : "Resta \(AppFormatters.compactAmount(project.remainingAmount, currency: project.currency)) \(project.currency)",
                    tint: project.isPaidOff ? AppTheme.success : AppTheme.warning
                )
            }

            StyledProgressBar(
                progress: project.progress,
                tint: project.isPaidOff ? AppTheme.success : AppTheme.accent,
                height: 8
            )

            HStack {
                Text("Pagado: \(AppFormatters.money(project.totalPaid, currency: project.currency))")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AppTheme.success)
                Spacer()
                Text("Total: \(AppFormatters.money(project.totalAmount, currency: project.currency))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if !project.payments.isEmpty {
                let uniqueMethods = Array(Set(project.payments.map(\.method))).sorted { $0.rawValue < $1.rawValue }
                HStack(spacing: 6) {
                    ForEach(uniqueMethods) { method in
                        PaymentMethodPill(method: method)
                    }
                    Spacer()
                    Text("\(Int((project.progress * 100).rounded()))%")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.secondary)
                }
            }
        }
        .glassCard()
    }
}

// MARK: - Project Detail (With Full Edit for Project & Every Payment)

struct ProjectDetailView: View {
    @Environment(AccountingStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    let projectId: UUID
    @State private var showAddPayment = false
    @State private var showEditProject = false
    @State private var editingPayment: ProjectPayment? = nil
    @State private var showDeleteConfirm = false

    private var project: DebtProject? {
        store.projects.first { $0.id == projectId }
    }

    var body: some View {
        Group {
            if let project {
                List {
                    Section {
                        VStack(alignment: .leading, spacing: 14) {
                            HStack {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(store.clientName(for: project.clientId))
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(AppTheme.accent)
                                    Text(AppFormatters.money(project.remainingAmount, currency: project.currency))
                                        .font(.system(size: 28, weight: .bold, design: .rounded))
                                        .foregroundStyle(project.isPaidOff ? AppTheme.success : AppTheme.warning)
                                    Text("Pendiente de \(AppFormatters.money(project.totalAmount, currency: project.currency))")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                VStack(alignment: .trailing, spacing: 4) {
                                    Text("\(Int((project.progress * 100).rounded()))%")
                                        .font(.title2.weight(.bold))
                                        .foregroundStyle(.white)
                                    Text("Pagado: \(AppFormatters.compactAmount(project.totalPaid, currency: project.currency))")
                                        .font(.caption)
                                        .foregroundStyle(AppTheme.success)
                                }
                            }

                            StyledProgressBar(progress: project.progress, tint: AppTheme.success, height: 10)

                            Button {
                                showAddPayment = true
                            } label: {
                                Label("Registrar Abono", systemImage: "plus.circle.fill")
                                    .font(.subheadline.weight(.bold))
                                    .foregroundStyle(.white)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 12)
                                    .background(AppTheme.accent, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            }
                            .buttonStyle(.plain)
                        }
                        .listRowBackground(AppTheme.surface)
                    }

                    Section("Historial de Abonos (\(project.payments.count)) • Toca para editar") {
                        if project.payments.isEmpty {
                            Text("Todavía no hay abonos registrados.")
                                .foregroundStyle(.secondary)
                                .listRowBackground(AppTheme.surface)
                        } else {
                            ForEach(project.payments.sorted(by: { $0.date > $1.date })) { payment in
                                Button {
                                    editingPayment = payment
                                } label: {
                                    HStack(spacing: 12) {
                                        PaymentMethodIcon(method: payment.method, size: 38)
                                        VStack(alignment: .leading, spacing: 3) {
                                            Text(payment.method.displayName)
                                                .font(.subheadline.weight(.semibold))
                                                .foregroundStyle(.white)
                                            Text(AppFormatters.fullDate(payment.date))
                                                .font(.caption)
                                                .foregroundStyle(.secondary)
                                            if !payment.note.isEmpty {
                                                Text(payment.note)
                                                    .font(.caption2)
                                                    .foregroundStyle(AppTheme.accent)
                                            }
                                        }
                                        Spacer()
                                        Text("+\(AppFormatters.money(payment.amount, currency: payment.currency))")
                                            .font(.subheadline.weight(.bold))
                                            .foregroundStyle(AppTheme.success)
                                    }
                                }
                                .buttonStyle(.plain)
                                .listRowBackground(AppTheme.surface)
                                .swipeActions(edge: .trailing) {
                                    Button(role: .destructive) {
                                        store.deletePayment(paymentId: payment.id, fromProject: project.id)
                                    } label: {
                                        Label("Borrar", systemImage: "trash")
                                    }
                                }
                            }
                        }
                    }

                    Section {
                        Button(role: .destructive) {
                            showDeleteConfirm = true
                        } label: {
                            Label("Eliminar Proyecto", systemImage: "trash")
                        }
                        .listRowBackground(AppTheme.surface)
                    }
                }
                .scrollContentBackground(.hidden)
                .background(AppTheme.background.ignoresSafeArea())
                .navigationTitle(project.title)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Editar") {
                            showEditProject = true
                        }
                    }
                }
                .sheet(isPresented: $showAddPayment) {
                    AddProjectPaymentSheet(projectId: project.id, allowProjectSelection: false)
                }
                .sheet(isPresented: $showEditProject) {
                    AddProjectSheet(editingProject: project)
                }
                .sheet(item: $editingPayment) { payment in
                    AddProjectPaymentSheet(projectId: project.id, allowProjectSelection: false, editingPayment: payment)
                }
                .confirmationDialog("¿Eliminar este proyecto y todos sus abonos?", isPresented: $showDeleteConfirm, titleVisibility: .visible) {
                    Button("Eliminar Proyecto", role: .destructive) {
                        store.deleteProject(id: project.id)
                        dismiss()
                    }
                    Button("Cancelar", role: .cancel) {}
                }
            } else {
                Text("Proyecto no encontrado.")
                    .foregroundStyle(.secondary)
            }
        }
    }
}

// MARK: - Add / Edit Project Sheet

struct AddProjectSheet: View {
    @Environment(AccountingStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    var preselectedClientId: UUID? = nil
    var editingProject: DebtProject? = nil

    @State private var selectedClientId: UUID? = nil
    @State private var newClientName: String = ""
    @State private var title: String = ""
    @State private var totalAmountText: String = ""
    @State private var currency: String = "USDT"
    @State private var category: String = "Proyecto"
    @State private var notes: String = ""

    var body: some View {
        NavigationStack {
            Form {
                Section("Cliente") {
                    if !store.clients.isEmpty {
                        Picker("Seleccionar cliente", selection: $selectedClientId) {
                            Text("Crear nuevo cliente...").tag(UUID?.none)
                            ForEach(store.clients) { client in
                                Text(client.name).tag(Optional(client.id))
                            }
                        }
                    }
                    if selectedClientId == nil {
                        TextField("Nombre del nuevo cliente", text: $newClientName)
                    }
                }

                Section("Detalles del Proyecto") {
                    TextField("Nombre (ej. Brawl Stars, 8BP IOS)", text: $title)
                    TextField("Monto Total (ej. 350)", text: $totalAmountText)
                        .keyboardType(.decimalPad)
                    Picker("Moneda", selection: $currency) {
                        Text("USDT").tag("USDT")
                        Text("COP").tag("COP")
                        Text("USD").tag("USD")
                    }
                    TextField("Categoría (opcional)", text: $category)
                    TextField("Notas (opcional)", text: $notes)
                }
            }
            .navigationTitle(editingProject == nil ? "Nuevo Proyecto" : "Editar Proyecto")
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
                if let editingProject {
                    selectedClientId = editingProject.clientId
                    title = editingProject.title
                    totalAmountText = AppFormatters.compactAmount(editingProject.totalAmount, currency: "USDT")
                    currency = editingProject.currency
                    category = editingProject.category
                    notes = editingProject.notes
                } else {
                    selectedClientId = preselectedClientId ?? store.clients.first?.id
                    currency = store.displayCurrency
                }
            }
        }
    }

    private var parsedAmount: Double {
        Double(totalAmountText.replacingOccurrences(of: ",", with: ".")) ?? 0
    }

    private var canSave: Bool {
        let hasClient = selectedClientId != nil || !newClientName.trimmingCharacters(in: .whitespaces).isEmpty
        return hasClient && !title.trimmingCharacters(in: .whitespaces).isEmpty && parsedAmount > 0
    }

    private func save() {
        let finalClientId: UUID
        if let selectedClientId {
            finalClientId = selectedClientId
        } else {
            let created = Client(name: newClientName.trimmingCharacters(in: .whitespaces), type: .debtProject)
            store.addClient(created)
            finalClientId = created.id
        }

        if var updated = editingProject {
            updated.clientId = finalClientId
            updated.title = title.trimmingCharacters(in: .whitespaces)
            updated.totalAmount = parsedAmount
            updated.currency = currency
            updated.category = category
            updated.notes = notes
            store.updateProject(updated)
        } else {
            let project = DebtProject(
                clientId: finalClientId,
                title: title.trimmingCharacters(in: .whitespaces),
                totalAmount: parsedAmount,
                currency: currency,
                category: category,
                notes: notes
            )
            store.addProject(project)
        }
        dismiss()
    }
}

// MARK: - Add / Edit Project Payment Sheet

struct AddProjectPaymentSheet: View {
    @Environment(AccountingStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State var projectId: UUID
    var allowProjectSelection: Bool = false
    var editingPayment: ProjectPayment? = nil

    @State private var amountText: String = ""
    @State private var method: PaymentMethod = .nequi
    @State private var currency: String = "USDT"
    @State private var date: Date = Date()
    @State private var note: String = ""

    var body: some View {
        NavigationStack {
            Form {
                if allowProjectSelection && !store.projects.isEmpty {
                    Section("Proyecto") {
                        Picker("Aplicar abono a", selection: $projectId) {
                            ForEach(store.projects) { project in
                                Text("\(project.title) (Resta \(AppFormatters.money(project.remainingAmount, currency: project.currency)))").tag(project.id)
                            }
                        }
                    }
                }

                Section("Monto y Fecha") {
                    TextField("Cantidad recibida (ej. 18.5)", text: $amountText)
                        .keyboardType(.decimalPad)
                    Picker("Moneda", selection: $currency) {
                        Text("USDT").tag("USDT")
                        Text("COP").tag("COP")
                        Text("USD").tag("USD")
                    }
                    DatePicker("Fecha del pago", selection: $date, displayedComponents: [.date])
                }

                Section("Método de Pago") {
                    PaymentMethodPickerGrid(selection: $method)
                        .padding(.vertical, 4)
                }

                Section("Nota (opcional)") {
                    TextField("Referencia, comprobante...", text: $note)
                }
            }
            .navigationTitle(editingPayment == nil ? "Registrar Abono" : "Editar Abono")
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
                if let editingPayment {
                    amountText = AppFormatters.compactAmount(editingPayment.amount, currency: "USDT")
                    method = editingPayment.method
                    currency = editingPayment.currency
                    date = editingPayment.date
                    note = editingPayment.note
                } else if let project = store.projects.first(where: { $0.id == projectId }) {
                    currency = project.currency
                    if let client = store.client(for: project.clientId) {
                        let learned = WalletIntelligenceEngine.learnedProfile(for: client, in: store)
                        if learned.transactionCount > 0 {
                            method = learned.preferredMethod
                        }
                    }
                }
            }
        }
    }

    private var parsedAmount: Double {
        Double(amountText.replacingOccurrences(of: ",", with: ".")) ?? 0
    }

    private func save() {
        if var updated = editingPayment {
            updated.date = date
            updated.amount = parsedAmount
            updated.currency = currency
            updated.method = method
            updated.note = note
            store.updatePayment(updated, inProject: projectId)
        } else {
            let payment = ProjectPayment(
                date: date,
                amount: parsedAmount,
                currency: currency,
                method: method,
                note: note
            )
            store.addPayment(payment, toProject: projectId)
        }
        dismiss()
    }
}
