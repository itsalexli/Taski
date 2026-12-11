import SwiftUI

struct MarketplaceView: View {
    @State private var viewModel: MarketplaceViewModel
    @State private var isShowingAddTask = false
    @Environment(\.scenePhase) private var scenePhase

    private let airdropSOL: Decimal = 2
    private let expiryCheckInterval: Duration = .seconds(1)

    init(wallet: any WalletServicing) {
        _viewModel = State(initialValue: MarketplaceViewModel(wallet: wallet))
    }

    var body: some View {
        ZStack {
            content
                .blur(radius: viewModel.selectedTask == nil ? 0 : 10)
                .disabled(viewModel.selectedTask != nil)

            if viewModel.isProcessing {
                ProcessingOverlay(message: viewModel.statusMessage)
            }

            if viewModel.selectedTask == nil {
                addButton
            }

            if let task = viewModel.selectedTask {
                Color.black.opacity(0.6)
                    .ignoresSafeArea()
                    .onTapGesture { closePopup() }

                BidPopup(
                    task: task,
                    balanceUSD: Money.usd(sol: viewModel.walletBalanceSOL),
                    bidText: $viewModel.bidText,
                    bidUSD: viewModel.bidUSD,
                    showsBidError: viewModel.showsBidError,
                    onCancel: closePopup,
                    onConfirm: { withAnimation(.spring()) { viewModel.placeBid() } }
                )
                .transition(.scale.combined(with: .opacity))
            }
        }
        .animation(.default, value: viewModel.showsBidError)
        .onAppear { viewModel.loadTasks() }
        .task(id: scenePhase == .active) {
            guard scenePhase == .active else { return }
            while !Task.isCancelled {
                viewModel.removeExpiredTasks(now: Date())
                try? await Task.sleep(for: expiryCheckInterval)
            }
        }
        .sheet(isPresented: $isShowingAddTask) {
            AddTaskView(viewModel: viewModel)
        }
    }

    private var content: some View {
        VStack(spacing: 0) {
            ScreenHeader(caption: "Marketplace", title: "Available Tasks") {
                WalletBadge(sol: viewModel.walletBalanceSOL) {
                    Task { await viewModel.requestAirdrop(sol: airdropSOL) }
                }
                RefreshButton { Task { await viewModel.refreshBalances() } }
            }

            ScrollView {
                VStack(spacing: 20) {
                    ForEach(viewModel.tasks) { task in
                        TaskRow(task: task)
                            .onTapGesture { viewModel.select(task: task) }
                    }
                    TabBarSpacer()
                }
                .padding(.horizontal, 25)
                .padding(.top, 10)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.horizontal, 15)
        // Keeps the list from resizing when the bid keyboard opens.
        .ignoresSafeArea(.keyboard, edges: .bottom)
    }

    private var addButton: some View {
        VStack {
            Spacer()
            HStack {
                Spacer()
                Button {
                    isShowingAddTask = true
                } label: {
                    Image(systemName: "plus")
                        .font(.title2)
                        .bold()
                        .foregroundStyle(.white)
                        .frame(width: 60, height: 60)
                        .background(
                            LinearGradient(colors: [.green, .mint], startPoint: .topLeading, endPoint: .bottomTrailing),
                            in: Circle()
                        )
                }
                .padding(.trailing, 30)
                .padding(.bottom, 25)
            }
        }
    }

    private func closePopup() {
        withAnimation(.spring()) { viewModel.closeSelection() }
    }
}

private struct BidPopup: View {
    let task: TaskItem
    let balanceUSD: Decimal
    @Binding var bidText: String
    let bidUSD: Decimal?
    let showsBidError: Bool
    let onCancel: () -> Void
    let onConfirm: () -> Void

    var body: some View {
        VStack(spacing: 25) {
            VStack(spacing: 5) {
                Text("Place Your Bid")
                    .font(.headline)
                    .foregroundStyle(.gray)
                Text(task.title)
                    .font(.title2)
                    .bold()
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
            }

            Divider().background(.white.opacity(0.2))

            HStack {
                VStack(alignment: .leading) {
                    Text("Current Price")
                        .font(.caption).foregroundStyle(.gray)
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(task.price.usdAmount, format: .currency(code: "USD"))
                            .font(.title3).bold().foregroundStyle(.green)
                        TaskPriceSOLText(price: task.price)
                            .font(.caption).foregroundStyle(.gray)
                    }
                }
                Spacer()
                VStack(alignment: .trailing) {
                    Text("Your Balance")
                        .font(.caption).foregroundStyle(.gray)
                    Text(balanceUSD, format: .currency(code: "USD"))
                        .font(.title3).bold().foregroundStyle(.white)
                        .monospacedDigit()
                }
            }

            AmountField(text: $bidText, fontSize: 30)
                .padding()
                .background(.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 15))

            if let bidUSD {
                Text("≈ \(Money.sol(usd: bidUSD), format: .number.precision(.fractionLength(4))) SOL")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.5))
            }

            if showsBidError {
                Text("Bid must be lower than current price.")
                    .foregroundStyle(.red)
                    .font(.caption)
                    .transition(.opacity)
            }

            HStack(spacing: 15) {
                Button(action: onCancel) {
                    Text("Cancel")
                        .bold()
                        .foregroundStyle(.white)
                        .padding()
                        .frame(maxWidth: .infinity)
                        .background(.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 15))
                }

                Button(action: onConfirm) {
                    Text("Confirm Bid")
                        .bold()
                        .foregroundStyle(.white)
                        .padding()
                        .frame(maxWidth: .infinity)
                        .background(LinearGradient(colors: [.green, .mint], startPoint: .leading, endPoint: .trailing),
                                    in: RoundedRectangle(cornerRadius: 15))
                        .shadow(color: .green.opacity(0.4), radius: 10, x: 0, y: 5)
                }
            }
        }
        .padding(30)
        .background(
            RoundedRectangle(cornerRadius: 30)
                .fill(.ultraThinMaterial)
                .overlay(RoundedRectangle(cornerRadius: 30).stroke(.white.opacity(0.2), lineWidth: 1))
                .shadow(color: .black.opacity(0.5), radius: 20, x: 0, y: 10)
        )
        .padding(.horizontal, 25)
    }
}

#Preview {
    MarketplaceView(wallet: SolanaService())
}
