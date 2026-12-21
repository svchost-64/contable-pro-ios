import SwiftUI

struct SalesView: View {
    @Environment(AccountingStore.self) private var store
    @Environment(ExchangeRateService.self) private var fx

    enum SubTab: String, CaseIterable, Identifiable {
        case sales = "Ventas"
        case products = "Productos"
        var id: String { rawValue }
    }

    @State private var activeSubTab: SubTab = .sales
    @State private var showAddSale = false
    @State private var editingSale: Sale? = nil
    @State private var showAddProduct = false
    @State private var editingProduct: Product? = nil
    @State private var saleForAbono: Sale? = nil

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
                        if activeSubTab == .sales {
                            salesContent
                        } else {
                            productsContent
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 20)
                }
            }
            .background(AppTheme.background.ignoresSafeArea())
            .navigationTitle("Sistema de Ventas")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        if activeSubTab == .sales {
                            showAddSale = true
                        } else {
                            showAddProduct = true
                        }
                    } label: {
                        Image(systemName: "plus.circle.fill")
                            .font(.title3)
                    }
                }
            }
            .sheet(isPresented: $showAddSale) {
                AddSaleSheet()
            }
            .sheet(item: $editingSale) { sale in
                AddSaleSheet(editingSale: sale)
            }
            .sheet(isPresented: $showAddProduct) {
                ProductEditorSheet(existing: nil)
            }
            .sheet(item: $editingProduct) { product in
                ProductEditorSheet(existing: product)
            }
            .sheet(item: $saleForAbono) { sale in
                AddSaleAbonoSheet(sale: sale)
            }
        }
    }

    // MARK: - Sales Tab

    @ViewBuilder
    private var salesContent: some View {
        let rev = store.totalSalesRevenue(in: cur, fx: fx)
        let collected = store.totalSalesCollected(in: cur, fx: fx)
        let profit = store.totalSalesProfit(in: cur, fx: fx)
        let pending = store.totalSalesPending(in: cur, fx: fx)

        HStack(spacing: 12) {
            MetricMiniCard(
                title: "Total Vendido (\(cur))",
                value: AppFormatters.money(rev, currency: cur),
                subtitle: "Cobrado: \(AppFormatters.compactAmount(collected, currency: cur)) \(cur)",
                icon: "cart.fill",
                tint: AppTheme.accent
            )
            MetricMiniCard(
                title: "Ganancia Neta (\(cur))",
                value: AppFormatters.money(profit, currency: cur),
                subtitle: pending > 0 ? "Fiado: \(AppFormatters.compactAmount(pending, currency: cur)) \(cur)" : "Todo cobrado",
                icon: "chart.line.uptrend.xyaxis",
                tint: AppTheme.success
            )
        }

        if store.sales.isEmpty {
            EmptyStateCard(
                icon: "bag.badge.plus",
                title: "Sin ventas registradas",
                message: "Agrega tus productos en la pestaña Productos o registra una venta rápida con cualquier método de pago.",
                actionTitle: "Nueva Venta"
            ) {
                showAddSale = true
            }
        } else {
            ForEach(store.sales) { sale in
                SaleCardView(
                    sale: sale,
                    onEdit: { editingSale = sale },
                    onAbono: { saleForAbono = sale },
                    onDelete: { store.deleteSale(id: sale.id) }
                )
            }
        }
    }

    // MARK: - Products Tab

    @ViewBuilder
    private var productsContent: some View {
        if store.products.isEmpty {
            EmptyStateCard(
                icon: "shippingbox.fill",
                title: "Catálogo vacío",
                message: "Crea tus productos o servicios (cuentas, recargas, licencias, mods, etc.) con precio y costo para calcular tu ganancia automáticamente.",
                actionTitle: "Agregar Producto"
            ) {
                showAddProduct = true
            }
        } else {
            ForEach(store.products) { product in
                Button {
                    editingProduct = product
                } label: {
                    HStack(spacing: 14) {
                        Image(systemName: product.iconName)
                            .font(.title3)
                            .foregroundStyle(AppTheme.accent)
                            .frame(width: 44, height: 44)
                            .background(AppTheme.accent.opacity(0.16), in: RoundedRectangle(cornerRadius: 12, style: .continuous))

                        VStack(alignment: .leading, spacing: 4) {
                            Text(product.name)
                                .font(.headline)
                                .foregroundStyle(.white)
                            HStack(spacing: 8) {
                                Text(product.category)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                if !product.isDigital, let stock = product.stock {
                                    Text("• Stock: \(stock)")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(stock > 0 ? AppTheme.success : AppTheme.danger)
                                } else {
                                    Text("• Digital")
                                        .font(.caption)
                                        .foregroundStyle(AppTheme.accentPurple)
                                }
                            }
                        }

                        Spacer()

                        VStack(alignment: .trailing, spacing: 3) {
                            Text(AppFormatters.money(product.price, currency: product.currency))
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(.white)
                            if product.cost > 0 {
                                Text("Gan: +\(AppFormatters.compactAmount(product.unitProfit, currency: product.currency)) \(product.currency)")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(AppTheme.success)
                            }
                        }
                    }
                    .glassCard(padding: 14)
                }
                .buttonStyle(.plain)
            }
        }
    }
}

private struct SaleCardView: View {
    let sale: Sale
    let onEdit: () -> Void
    let onAbono: () -> Void
    let onDelete: () -> Void

    private var statusColor: Color {
        switch sale.status {
        case .paid: return AppTheme.success
        case .partial: return AppTheme.warning
        case .pending: return AppTheme.danger
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                PaymentMethodIcon(method: sale.method, size: 38)
                VStack(alignment: .leading, spacing: 2) {
                    Text(sale.customerName)
                        .font(.headline)
                        .foregroundStyle(.white)
                    Text("\(AppFormatters.fullDate(sale.date)) • \(sale.method.displayName)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                StatusChip(text: sale.status.label, tint: statusColor)
            }

            VStack(alignment: .leading, spacing: 4) {
                ForEach(sale.items) { item in
                    HStack {
                        Text("\(item.quantity)x \(item.productName)")
                            .font(.caption)
                            .foregroundStyle(.white.opacity(0.9))
                        Spacer()
                        Text(AppFormatters.money(item.lineTotal, currency: sale.currency))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .padding(10)
            .background(AppTheme.surfaceElevated, in: RoundedRectangle(cornerRadius: 12, style: .continuous))

            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Total: \(AppFormatters.money(sale.total, currency: sale.currency))")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.white)
                    if sale.remaining > 0.005 {
                        Text("Pagado: \(AppFormatters.compactAmount(sale.amountPaid, currency: sale.currency)) • Resta: \(AppFormatters.compactAmount(sale.remaining, currency: sale.currency)) \(sale.currency)")
                            .font(.caption2)
                            .foregroundStyle(AppTheme.warning)
                    } else if sale.profit > 0 {
                        Text("Ganancia: +\(AppFormatters.money(sale.profit, currency: sale.currency))")
                            .font(.caption2)
                            .foregroundStyle(AppTheme.success)
                    }
                }
                Spacer()
                if sale.remaining > 0.005 {
                    Button("Abonar", action: onAbono)
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(AppTheme.accent, in: Capsule())
                        .buttonStyle(.plain)
                }
                Button(action: onEdit) {
                    Image(systemName: "pencil")
                        .font(.caption)
                        .foregroundStyle(AppTheme.accent)
                        .padding(7)
                        .background(AppTheme.accent.opacity(0.16), in: Circle())
                }
                .buttonStyle(.plain)
                Button(role: .destructive, action: onDelete) {
                    Image(systemName: "trash")
                        .font(.caption)
                        .foregroundStyle(AppTheme.danger)
                        .padding(7)
                        .background(AppTheme.danger.opacity(0.14), in: Circle())
                }
                .buttonStyle(.plain)
            }
        }
        .glassCard()
    }
}

// MARK: - Product Editor

struct ProductEditorSheet: View {
    @Environment(AccountingStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    let existing: Product?

    @State private var name = ""
    @State private var category = "Digital"
    @State private var priceText = ""
    @State private var costText = "0"
    @State private var currency = "COP"
    @State private var iconName = "shippingbox.fill"
    @State private var isDigital = true
    @State private var stockText = "10"
    @State private var notes = ""

    private let iconOptions = [
        "shippingbox.fill", "gamecontroller.fill", "iphone", "crown.fill",
        "key.fill", "bolt.fill", "star.fill", "gift.fill", "creditcard.fill", "tag.fill"
    ]

    private var parsedPrice: Double {
        Double(priceText.replacingOccurrences(of: ",", with: ".")) ?? 0
    }

    private var parsedCost: Double {
        Double(costText.replacingOccurrences(of: ",", with: ".")) ?? 0
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Producto") {
                    TextField("Nombre del producto", text: $name)
                    TextField("Categoría (ej. Juegos, Licencias, Cuentas)", text: $category)
                    TextField("Precio de venta", text: $priceText)
                        .keyboardType(.decimalPad)
                    TextField("Costo (para calcular ganancia)", text: $costText)
                        .keyboardType(.decimalPad)
                    Picker("Moneda", selection: $currency) {
                        Text("COP").tag("COP")
                        Text("USDT").tag("USDT")
                        Text("USD").tag("USD")
                    }
                }

                Section("Inventario") {
                    Toggle("Producto Digital (sin límite de stock)", isOn: $isDigital)
                    if !isDigital {
                        TextField("Stock disponible", text: $stockText)
                            .keyboardType(.numberPad)
                    }
                }

                Section("Icono") {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 48))], spacing: 10) {
                        ForEach(iconOptions, id: \.self) { icon in
                            Button {
                                iconName = icon
                            } label: {
                                Image(systemName: icon)
                                    .font(.title3)
                                    .foregroundStyle(iconName == icon ? .white : .secondary)
                                    .frame(width: 44, height: 44)
                                    .background(
                                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                                            .fill(iconName == icon ? AppTheme.accent : AppTheme.surfaceElevated)
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 4)
                }

                Section("Notas") {
                    TextField("Descripción opcional", text: $notes)
                }

                if let existing {
                    Section {
                        Button(role: .destructive) {
                            store.deleteProduct(id: existing.id)
                            dismiss()
                        } label: {
                            Label("Eliminar Producto", systemImage: "trash")
                        }
                    }
                }
            }
            .navigationTitle(existing == nil ? "Nuevo Producto" : "Editar Producto")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Guardar") { save() }
                        .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty || parsedPrice <= 0)
                }
            }
            .onAppear {
                if let existing {
                    name = existing.name
                    category = existing.category
                    priceText = AppFormatters.compactAmount(existing.price, currency: "USDT")
                    costText = AppFormatters.compactAmount(existing.cost, currency: "USDT")
                    currency = existing.currency
                    iconName = existing.iconName
                    isDigital = existing.isDigital
                    stockText = "\(existing.stock ?? 0)"
                    notes = existing.notes
                } else {
                    currency = store.displayCurrency
                }
            }
        }
    }

    private func save() {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        let stockVal = isDigital ? nil : (Int(stockText) ?? 0)
        if var updated = existing {
            updated.name = trimmed
            updated.category = category
            updated.price = parsedPrice
            updated.cost = max(0, parsedCost)
            updated.currency = currency
            updated.iconName = iconName
            updated.isDigital = isDigital
            updated.stock = stockVal
            updated.notes = notes
            store.updateProduct(updated)
        } else {
            let created = Product(
                name: trimmed,
                category: category,
                price: parsedPrice,
                cost: max(0, parsedCost),
                currency: currency,
                iconName: iconName,
                isDigital: isDigital,
                stock: stockVal,
                notes: notes
            )
            store.addProduct(created)
        }
        dismiss()
    }
}

// MARK: - New / Edit Sale Sheet

struct AddSaleSheet: View {
    @Environment(AccountingStore.self) private var store
    @Environment(ExchangeRateService.self) private var fx
    @Environment(\.dismiss) private var dismiss

    var editingSale: Sale? = nil

    @State private var selectedClientId: UUID? = nil
    @State private var walkInName = ""
    @State private var items: [SaleItem] = []

    @State private var customItemName = ""
    @State private var customItemPrice = ""
    @State private var customItemCost = "0"
    @State private var customItemQty = 1

    @State private var discountText = "0"
    @State private var paidInFull = true
    @State private var partialPaidText = "0"
    @State private var method: PaymentMethod = .nequi
    @State private var currency = "COP"
    @State private var date = Date()
    @State private var note = ""

    private var subtotal: Double {
        AccountingMath.sum(items.map(\.lineTotal))
    }

    private var discount: Double {
        max(0, Double(discountText.replacingOccurrences(of: ",", with: ".")) ?? 0)
    }

    private var total: Double {
        AccountingMath.roundCents(max(0, subtotal - discount))
    }

    private var resolvedCustomerName: String {
        if let id = selectedClientId, let c = store.client(for: id) {
            return c.name
        }
        let trimmed = walkInName.trimmingCharacters(in: .whitespaces)
        return trimmed.isEmpty ? "Cliente General" : trimmed
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Cliente") {
                    Picker("Cliente", selection: $selectedClientId) {
                        Text("Cliente rápido / nuevo").tag(UUID?.none)
                        ForEach(store.clients) { client in
                            Text(client.name).tag(Optional(client.id))
                        }
                    }
                    .onChange(of: selectedClientId) { _, newValue in
                        if editingSale == nil, let client = store.client(for: newValue) {
                            let learned = WalletIntelligenceEngine.learnedProfile(for: client, in: store)
                            if learned.transactionCount > 0 {
                                currency = learned.preferredCurrency
                                method = learned.preferredMethod
                            }
                        }
                    }
                    if selectedClientId == nil {
                        TextField("Nombre del comprador", text: $walkInName)
                    }
                }

                if !store.products.isEmpty {
                    Section("Agregar desde Catálogo") {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(store.products) { product in
                                    Button {
                                        addProductToCart(product)
                                    } label: {
                                        VStack(alignment: .leading, spacing: 4) {
                                            Text(product.name)
                                                .font(.caption.weight(.bold))
                                                .foregroundStyle(.white)
                                                .lineLimit(1)
                                            Text("+\(AppFormatters.money(product.price, currency: product.currency))")
                                                .font(.caption2.weight(.semibold))
                                                .foregroundStyle(AppTheme.success)
                                        }
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 8)
                                        .background(AppTheme.surfaceElevated, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }
                }

                Section("Agregar Ítem Rápido") {
                    TextField("Nombre del producto / servicio", text: $customItemName)
                    HStack {
                        TextField("Precio", text: $customItemPrice)
                            .keyboardType(.decimalPad)
                        TextField("Costo (opc.)", text: $customItemCost)
                            .keyboardType(.decimalPad)
                    }
                    Stepper("Cantidad: \(customItemQty)", value: $customItemQty, in: 1...999)
                    Button("Añadir a la venta") {
                        addCustomItem()
                    }
                    .disabled(customItemName.trimmingCharacters(in: .whitespaces).isEmpty || (Double(customItemPrice.replacingOccurrences(of: ",", with: ".")) ?? 0) <= 0)
                }

                if !items.isEmpty {
                    Section("Carrito (\(items.count))") {
                        ForEach(items) { item in
                            HStack {
                                Text("\(item.quantity)x \(item.productName)")
                                Spacer()
                                Text(AppFormatters.money(item.lineTotal, currency: currency))
                                    .fontWeight(.semibold)
                            }
                        }
                        .onDelete { offsets in
                            items.remove(atOffsets: offsets)
                        }
                    }
                }

                Section("Pago") {
                    HStack {
                        Text("Descuento")
                        Spacer()
                        TextField("0", text: $discountText)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .frame(width: 90)
                    }
                    HStack {
                        Text("Total")
                            .fontWeight(.bold)
                        Spacer()
                        Text(AppFormatters.money(total, currency: currency))
                            .fontWeight(.bold)
                            .foregroundStyle(AppTheme.success)
                    }
                    Toggle("Pagado completo", isOn: $paidInFull)
                    if !paidInFull {
                        TextField("Monto abonado ahora (0 si es fiado)", text: $partialPaidText)
                            .keyboardType(.decimalPad)
                    }
                    Picker("Moneda", selection: $currency) {
                        Text("COP").tag("COP")
                        Text("USDT").tag("USDT")
                        Text("USD").tag("USD")
                    }
                    DatePicker("Fecha", selection: $date, displayedComponents: [.date])
                }

                Section("Método de Pago") {
                    PaymentMethodPickerGrid(selection: $method)
                        .padding(.vertical, 4)
                }

                Section("Nota (opcional)") {
                    TextField("Detalles de entrega...", text: $note)
                }
            }
            .navigationTitle(editingSale == nil ? "Nueva Venta" : "Editar Venta")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Guardar") { save() }
                        .disabled(items.isEmpty)
                }
            }
            .onAppear {
                if let editingSale {
                    selectedClientId = editingSale.clientId
                    walkInName = editingSale.customerName
                    items = editingSale.items
                    discountText = AppFormatters.compactAmount(editingSale.discount, currency: "USDT")
                    paidInFull = editingSale.remaining <= 0.005
                    partialPaidText = AppFormatters.compactAmount(editingSale.amountPaid, currency: "USDT")
                    method = editingSale.method
                    currency = editingSale.currency
                    date = editingSale.date
                    note = editingSale.note
                } else {
                    currency = store.displayCurrency
                }
            }
        }
    }

    private func addProductToCart(_ product: Product) {
        // If this is the first item in the cart, adopt the product's own currency so 40 USDT stays 40 USDT!
        if items.isEmpty {
            currency = product.currency
        }
        let convertedPrice = product.currency == currency
            ? product.price
            : fx.convert(product.price, from: product.currency, to: currency)
        let convertedCost = product.currency == currency
            ? product.cost
            : fx.convert(product.cost, from: product.currency, to: currency)

        if let idx = items.firstIndex(where: { $0.productId == product.id }) {
            items[idx].quantity += 1
        } else {
            items.append(SaleItem(
                productId: product.id,
                productName: product.name,
                quantity: 1,
                unitPrice: convertedPrice,
                unitCost: convertedCost
            ))
        }
    }

    private func addCustomItem() {
        let price = Double(customItemPrice.replacingOccurrences(of: ",", with: ".")) ?? 0
        let cost = max(0, Double(customItemCost.replacingOccurrences(of: ",", with: ".")) ?? 0)
        guard price > 0 else { return }
        items.append(SaleItem(
            productName: customItemName.trimmingCharacters(in: .whitespaces),
            quantity: customItemQty,
            unitPrice: price,
            unitCost: cost
        ))
        customItemName = ""
        customItemPrice = ""
        customItemCost = "0"
        customItemQty = 1
    }

    private func save() {
        let paidAmount = paidInFull
            ? total
            : min(total, max(0, Double(partialPaidText.replacingOccurrences(of: ",", with: ".")) ?? 0))

        if var updated = editingSale {
            updated.clientId = selectedClientId
            updated.customerName = resolvedCustomerName
            updated.date = date
            updated.items = items
            updated.discount = discount
            updated.amountPaid = paidAmount
            updated.currency = currency
            updated.method = method
            updated.note = note
            store.updateSale(updated)
        } else {
            let sale = Sale(
                clientId: selectedClientId,
                customerName: resolvedCustomerName,
                date: date,
                items: items,
                discount: discount,
                amountPaid: paidAmount,
                currency: currency,
                method: method,
                note: note
            )
            store.addSale(sale)
        }
        dismiss()
    }
}

private struct AddSaleAbonoSheet: View {
    @Environment(AccountingStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    let sale: Sale
    @State private var amountText = ""

    private var parsed: Double {
        Double(amountText.replacingOccurrences(of: ",", with: ".")) ?? 0
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Registrar Abono a Venta") {
                    HStack {
                        Text("Pendiente")
                        Spacer()
                        Text(AppFormatters.money(sale.remaining, currency: sale.currency))
                            .fontWeight(.bold)
                            .foregroundStyle(AppTheme.warning)
                    }
                    TextField("Cantidad a abonar", text: $amountText)
                        .keyboardType(.decimalPad)
                }
            }
            .navigationTitle("Abonar Venta")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Aplicar") {
                        store.addSaleAbono(saleId: sale.id, amount: parsed)
                        dismiss()
                    }
                    .disabled(parsed <= 0)
                }
            }
            .onAppear {
                amountText = AppFormatters.compactAmount(sale.remaining, currency: "USDT")
            }
        }
    }
}
