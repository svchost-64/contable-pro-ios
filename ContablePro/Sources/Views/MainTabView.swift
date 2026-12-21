import SwiftUI

enum MainTab: Hashable {
    case dashboard
    case projects
    case commissions
    case sales
    case accounts
}

struct MainTabView: View {
    @State private var selectedTab: MainTab = .dashboard

    var body: some View {
        TabView(selection: $selectedTab) {
            DashboardView(selectedTab: $selectedTab)
                .tabItem {
                    Label("Inicio", systemImage: "chart.pie.fill")
                }
                .tag(MainTab.dashboard)

            ProjectsView()
                .tabItem {
                    Label("Proyectos", systemImage: "folder.fill")
                }
                .tag(MainTab.projects)

            CommissionsView()
                .tabItem {
                    Label("Comisiones", systemImage: "percent")
                }
                .tag(MainTab.commissions)

            SalesView()
                .tabItem {
                    Label("Ventas", systemImage: "bag.fill")
                }
                .tag(MainTab.sales)

            AccountsAndClientsView()
                .tabItem {
                    Label("Cuentas", systemImage: "creditcard.fill")
                }
                .tag(MainTab.accounts)
        }
        .tint(AppTheme.accent)
    }
}
