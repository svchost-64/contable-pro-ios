import XCTest
@testable import ContablePro

final class AccountingMathTests: XCTestCase {

    func testInitialPrincipalClientSeedBalances() {
        let tempURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("test_store_\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: tempURL) }

        let store = AccountingStore(storageURL: tempURL, seedIfEmpty: true, useKeychainMirror: false)

        XCTAssertEqual(store.clients.count, 1)
        XCTAssertEqual(store.projects.count, 2)

        let brawl = try? XCTUnwrap(store.projects.first { $0.title == "Brawl Stars" })
        XCTAssertEqual(brawl?.totalAmount, 300.0)
        XCTAssertEqual(brawl?.totalPaid, 63.80)
        XCTAssertEqual(brawl?.remainingAmount, 236.20)

        let pool = try? XCTUnwrap(store.projects.first { $0.title == "8BP IOS" })
        XCTAssertEqual(pool?.totalAmount, 350.0)
        XCTAssertEqual(pool?.totalPaid, 237.50)
        XCTAssertEqual(pool?.remainingAmount, 112.50)

        XCTAssertEqual(store.totalProjectsValue, 650.0)
        XCTAssertEqual(store.totalProjectsPaid, 301.30)
        XCTAssertEqual(store.totalProjectsRemaining, 348.70)

        let summaries = Dictionary(uniqueKeysWithValues: store.methodSummaries().map { ($0.method, $0.net) })
        XCTAssertEqual(summaries[.binance], 250.0)
        XCTAssertEqual(summaries[.nequi], 51.30)
    }

    func testCommissionCalculations() {
        XCTAssertEqual(AccountingMath.commissionFee(gross: 100.0, percent: 15.0), 15.0)
        XCTAssertEqual(AccountingMath.commissionNetToSend(gross: 100.0, percent: 15.0), 85.0)
        XCTAssertEqual(AccountingMath.commissionFee(gross: 500000.0, percent: 10.0), 50000.0)
        XCTAssertEqual(AccountingMath.commissionNetToSend(gross: 500000.0, percent: 10.0), 450000.0)
    }

    func testExchangeRateConversionAndDenominations() {
        let fx = ExchangeRateService()
        fx.setManualRate(4000.0)
        XCTAssertEqual(fx.convert(400000.0, from: "COP", to: "USDT"), 100.0)
        XCTAssertEqual(fx.convert(50.0, from: "USDT", to: "COP"), 200000.0)
        XCTAssertTrue(AppFormatters.money(400000.0, currency: "COP").contains("COP"))
        XCTAssertTrue(AppFormatters.money(50.0, currency: "USDT").contains("USDT"))
    }

    func testSaleProfitAndRemaining() {
        let items = [
            SaleItem(productName: "Licencia VIP", quantity: 2, unitPrice: 25.0, unitCost: 10.0)
        ]
        let sale = Sale(
            customerName: "Test Buyer",
            items: items,
            discount: 5.0,
            amountPaid: 20.0,
            method: .binance
        )
        XCTAssertEqual(sale.subtotal, 50.0)
        XCTAssertEqual(sale.total, 45.0)
        XCTAssertEqual(sale.remaining, 25.0)
        XCTAssertEqual(sale.profit, 25.0)
        XCTAssertEqual(sale.status, .partial)
    }
}
