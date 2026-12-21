import SwiftUI
import UniformTypeIdentifiers
import UIKit

struct AccountsAndClientsView: View {
    @Environment(AccountingStore.self) private var store
    @Environment(ExchangeRateService.self) private var fx

    @State private var showAddClient = false
    @State private var editingClient: Client? = nil
    @State private var statementClientId: UUID? = nil
    @State private var showImporter = false
    @State private var showPasteImport = false
    @State private var pastedJSONText = ""
    @State private var showResetConfirm = false
    @State private var alertMessage: String? = nil

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    paymentAccountsSection
                    clientsSection
                    backupSection
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
            .background(AppTheme.background.ignoresSafeArea())
            .navigationTitle("Cuentas y Clientes")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showAddClient = true
                    } label: {
                        Image(systemName: "person.badge.plus")
                            .font(.title3)
                    }
                }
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
                NavigationStack {
                    VStack(spacing: 12) {
                        Text("Pega aquí el texto JSON que copiaste antes o el contenido de ContablePro_Backup.json:")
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

    private var paymentAccountsSection: some View {
        let cur = store.displayCurrency
        let summaries = store.methodSummaries(in: cur, fx: fx)
        return VStack(alignment: .leading, spacing: 10) {
            Text("Métodos de Pago y Saldos (\(cur))")
                .font(.headline)
                .foregroundStyle(.white)

            VStack(spacing: 10) {
                ForEach(summaries) { item in
                    HStack(spacing: 12) {
                        PaymentMethodIcon(method: item.method, size: 42)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(item.method.displayName)
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(.white)
                            Text("Entradas: \(AppFormatters.compactAmount(item.inflow, currency: item.currency)) • Salidas: \(AppFormatters.compactAmount(item.outflow, currency: item.currency)) \(item.currency)")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        VStack(alignment: .trailing, spacing: 2) {
                            Text(AppFormatters.money(item.net, currency: item.currency))
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(item.net > 0 ? AppTheme.success : .secondary)
                            Text("\(item.txCount) mov.")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 4)
                    if item.id != summaries.last?.id {
                        Divider().overlay(AppTheme.border)
                    }
                }
            }
            .glassCard(padding: 14)
        }
    }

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
                    Text("Auto-respaldo activo en Keychain + app Archivos (En mi iPhone → ContablePro → ContablePro_AutoBackup.json). Cuando actualices el IPA en ESign, instala encima sin desinstalar para conservar todo.")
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
                            alertMessage = "Respaldo JSON copiado al portapapeles. Puedes guardarlo en Notas o WhatsApp."
                        } else {
                            alertMessage = "No se pudo generar el JSON."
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
                alertMessage = "Respaldo importado: \(store.clients.count) clientes, \(store.projects.count) proyectos, \(store.commissions.count) comisiones, \(store.sales.count) ventas."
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
            alertMessage = "Respaldo restaurado: \(store.clients.count) clientes, \(store.projects.count) proyectos, \(store.commissions.count) comisiones, \(store.sales.count) ventas."
        } catch {
            alertMessage = "JSON inválido: \(error.localizedDescription)"
        }
    }
}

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
