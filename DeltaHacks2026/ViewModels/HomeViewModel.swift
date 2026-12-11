import Foundation
import Observation

@MainActor
@Observable
final class HomeViewModel {
    private(set) var previewTasks: [TaskItem] = []
    /// Bound to the amount field.
    var depositText = ""
    /// Bound to the deposit status alert.
    var isShowingDepositAlert = false

    private let wallet: any WalletServicing
    private let store: TaskStoring
    private var depositTask: Task<Void, Never>?

    init(wallet: any WalletServicing, store: TaskStoring = UserDefaultsTaskStore()) {
        self.wallet = wallet
        self.store = store
    }

    var walletBalanceSOL: Decimal { wallet.balanceSOL }
    var vaultBalanceSOL: Decimal { wallet.vaultBalanceSOL }
    var isProcessing: Bool { wallet.isProcessing }
    var statusMessage: String { wallet.statusMessage }

    var depositUSD: Decimal { Money.parse(text: depositText) ?? 0 }
    var depositSOL: Decimal { Money.sol(usd: depositUSD) }

    func loadPreviewTasks() {
        guard let saved = store.loadMarketplaceTasks() else { return }
        previewTasks = saved
    }

    /// Starts a vault deposit for the entered amount. Returns false when nothing was started.
    @discardableResult
    func deposit() -> Bool {
        let sol = depositSOL
        guard sol > 0, depositTask == nil else { return false }
        isShowingDepositAlert = true
        depositText = ""
        depositTask = Task {
            await wallet.deposit(lamports: Money.lamports(sol: sol), teamID: AppConfig.teamID)
            depositTask = nil
        }
        return true
    }
}
