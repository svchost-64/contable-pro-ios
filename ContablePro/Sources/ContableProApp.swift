import SwiftUI

@main
struct ContableProApp: App {
    @State private var store = AccountingStore()

    var body: some Scene {
        WindowGroup {
            MainTabView()
                .environment(store)
                .preferredColorScheme(.dark)
        }
    }
}
