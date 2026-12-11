import SwiftUI

struct HomeView: View {
    @State private var viewModel: HomeViewModel
    @FocusState private var isAmountFocused: Bool

    init(wallet: any WalletServicing) {
        _viewModel = State(initialValue: HomeViewModel(wallet: wallet))
    }

    var body: some View {
        VStack(spacing: 25) {
            Text("Taski")
                .foregroundStyle(.white)
                .font(.system(size: 50, weight: .bold, design: .rounded))
                .frame(maxWidth: .infinity, alignment: .center)

            HStack(spacing: 15) {
                BalanceCard(title: "💳 Wallet", sol: viewModel.walletBalanceSOL, valueColor: .white)
                BalanceCard(title: "🔐 Vault", sol: viewModel.vaultBalanceSOL, valueColor: .green)
            }
            .padding(.horizontal, 35)

            depositSection
            previewSection
        }
        .onAppear { viewModel.loadPreviewTasks() }
        .alert("Solana Escrow", isPresented: $viewModel.isShowingDepositAlert) {
            Button("OK", role: .cancel) { }
        } message: {
            Text(viewModel.statusMessage)
        }
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") { isAmountFocused = false }
            }
        }
    }

    private var depositSection: some View {
        VStack(spacing: 16) {
            VStack(spacing: 5) {
                amountField
                Text("≈ \(viewModel.depositSOL, format: .number.precision(.fractionLength(4))) SOL")
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundStyle(.green.opacity(0.8))
                    .opacity(viewModel.depositUSD > 0 ? 1 : 0)
                    .padding(.top, 5)
            }

            Button {
                if viewModel.deposit() { isAmountFocused = false }
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: "arrow.up.circle.fill")
                        .font(.title3)
                    Text(viewModel.isProcessing ? "Processing..." : "Deposit to Vault")
                        .font(.system(.headline, design: .rounded))
                        .bold()
                }
                .padding(.vertical, 18)
                .frame(maxWidth: .infinity)
                .background(
                    LinearGradient(colors: [.green, Color(red: 0.0, green: 0.8, blue: 0.4)], startPoint: .leading, endPoint: .trailing)
                )
                .foregroundStyle(.black)
                .clipShape(RoundedRectangle(cornerRadius: 20))
                .shadow(color: .green.opacity(0.4), radius: 10, x: 0, y: 5)
            }
            .disabled(viewModel.isProcessing)
            .padding(.horizontal, 35)

            Text(viewModel.statusMessage)
                .font(.system(size: 11, weight: .medium, design: .rounded))
                .foregroundStyle(.white.opacity(0.5))
        }
        .padding(.horizontal, 4)
    }

    private var amountField: some View {
        HStack {
            Text("Amount (USD):")
                .font(.system(size: 14, weight: .medium, design: .rounded))
                .foregroundStyle(.white.opacity(0.7))

            HStack(spacing: 4) {
                Text("$")
                    .font(.system(size: 18, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                TextField("0.00", text: $viewModel.depositText)
                    .keyboardType(.decimalPad)
                    .focused($isAmountFocused)
                    .font(.system(size: 18, weight: .bold, design: .monospaced))
                    .foregroundStyle(.white)
                    .frame(width: 80)
            }
            .padding(.vertical, 10)
            .padding(.horizontal, 16)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12))
        }
    }

    private var previewSection: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text("Quick Preview")
                .font(.system(size: 20, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
                .padding(.horizontal, 35)

            if viewModel.previewTasks.isEmpty {
                Text("No tasks available")
                    .font(.system(.subheadline, design: .rounded))
                    .foregroundStyle(.white.opacity(0.5))
                    .padding(.horizontal, 35)
                    .padding(.bottom, 20)
            } else {
                TaskMarquee(tasks: viewModel.previewTasks)
                    .frame(height: 140)
            }
        }
        .padding(.bottom, 60)
    }
}

private struct BalanceCard: View {
    let title: String
    let sol: Decimal
    let valueColor: Color

    var body: some View {
        VStack(spacing: 8) {
            Text(title)
                .font(.system(size: 12, weight: .medium, design: .rounded))
                .foregroundStyle(.white.opacity(0.7))
            SolBalanceText(sol: sol)
                .font(.system(size: 16, weight: .bold, design: .rounded))
                .foregroundStyle(valueColor)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 16)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16))
    }
}
