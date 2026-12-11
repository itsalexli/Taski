import SwiftUI

/// Root of the app: background, the selected tab and the bottom tab bar.
struct ContentView: View {
    @State private var selectedTab = AppTab.home
    @State private var wallet = SolanaService()

    var body: some View {
        ZStack {
            Image("appbackground")
                .resizable()
                .scaledToFill()
                .ignoresSafeArea()

            VStack(spacing: 0) {
                selectedScreen
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                tabBar
            }
            // Keeps the tab bar from jumping up with the keyboard.
            .ignoresSafeArea(.keyboard, edges: .bottom)
            .ignoresSafeArea(edges: .bottom)
        }
        .task { await wallet.connect() }
    }

    @ViewBuilder
    private var selectedScreen: some View {
        switch selectedTab {
        case .home: HomeView(wallet: wallet)
        case .myTasks: MyTasksView(solanaService: wallet)
        case .marketplace: TaskScreen(solanaService: wallet)
        case .data: DataScreen()
        }
    }

    private var tabBar: some View {
        HStack {
            Spacer()
            ForEach(AppTab.allCases, id: \.self) { tab in
                tabButton(tab: tab)
                Spacer()
            }
        }
        .padding(.top, 15)
        .padding(.bottom, 35)
        .background(.ultraThinMaterial)
        .overlay(alignment: .top) {
            Rectangle().frame(height: 0.5).foregroundStyle(.white.opacity(0.2))
        }
    }

    private func tabButton(tab: AppTab) -> some View {
        let isSelected = selectedTab == tab
        return Button {
            selectedTab = tab
        } label: {
            VStack(spacing: 6) {
                Image(systemName: tab.icon)
                    .font(.system(size: 20, weight: isSelected ? .bold : .regular))
                Text(tab.label)
                    .font(.system(size: 10, weight: .medium, design: .rounded))
            }
        }
        .foregroundStyle(isSelected ? .white : .white.opacity(0.4))
    }
}

private enum AppTab: CaseIterable {
    case home, myTasks, marketplace, data

    var icon: String {
        switch self {
        case .home: return "house.fill"
        case .myTasks: return "checklist"
        case .marketplace: return "plus.circle.fill"
        case .data: return "chart.bar.fill"
        }
    }

    var label: String {
        switch self {
        case .home: return "Home"
        case .myTasks: return "My Tasks"
        case .marketplace: return "Add"
        case .data: return "Data"
        }
    }
}

#Preview {
    ContentView()
}
