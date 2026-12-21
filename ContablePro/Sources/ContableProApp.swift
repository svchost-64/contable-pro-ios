import SwiftUI

@main
struct ContableProApp: App {
    @State private var store = AccountingStore()
    @State private var fxService = ExchangeRateService()
    @State private var binanceSync = BinanceSyncService()

    var body: some Scene {
        WindowGroup {
            MainTabView()
                .environment(store)
                .environment(fxService)
                .environment(binanceSync)
                .preferredColorScheme(.dark)
                .task {
                    await fxService.refreshRates()
                }
                .onOpenURL { url in
                    handleIncomingURL(url)
                }
        }
    }

    /// Supports iOS Shortcuts automation: `contablepro://capture?text=Nequi%20recibiste%2050000`
    private func handleIncomingURL(_ url: URL) {
        guard url.scheme?.lowercased() == "contablepro" else { return }
        if let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
           let text = components.queryItems?.first(where: { $0.name == "text" })?.value,
           !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            store.incomingCaptureText = text
        }
    }
}
