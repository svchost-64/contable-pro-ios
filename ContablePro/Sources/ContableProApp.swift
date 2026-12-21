import SwiftUI

@main
struct ContableProApp: App {
    @State private var store = AccountingStore()
    @State private var fxService = ExchangeRateService()

    var body: some Scene {
        WindowGroup {
            MainTabView()
                .environment(store)
                .environment(fxService)
                .preferredColorScheme(.dark)
                .task {
                    await fxService.refreshRates()
                }
        }
    }
}
