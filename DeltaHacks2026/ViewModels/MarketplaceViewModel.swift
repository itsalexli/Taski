import Foundation
import Observation

enum PublishResult: Equatable {
    case published
    case insufficientVault
    case failed
}

@MainActor
@Observable
final class MarketplaceViewModel {
    private(set) var tasks: [TaskItem] = []
    private(set) var selectedTask: TaskItem?
    private(set) var showsBidError = false
    /// Bound to the bid field. Kept to digits and one dot with at most two decimals.
    var bidText = "" {
        didSet {
            let filtered = Money.filterAmountInput(text: bidText)
            if filtered != bidText { bidText = filtered }
        }
    }

    private let wallet: any WalletServicing
    private let store: TaskStoring
    private let clock: () -> Date
    private var bidTask: Task<Void, Never>?

    private let secondsPerDay: TimeInterval = 86_400

    init(wallet: any WalletServicing, store: TaskStoring = UserDefaultsTaskStore(), clock: @escaping () -> Date = Date.init) {
        self.wallet = wallet
        self.store = store
        self.clock = clock
    }

    var walletBalanceSOL: Decimal { wallet.balanceSOL }
    var isProcessing: Bool { wallet.isProcessing }
    var statusMessage: String { wallet.statusMessage }
    var bidUSD: Decimal? { Money.parse(text: bidText) }

    /// Loads saved tasks, or seeds and saves three demo tasks on first launch.
    func loadTasks() {
        if let saved = store.loadMarketplaceTasks() {
            tasks = saved
            return
        }
        let now = clock()
        tasks = [
            TaskItem(title: "Fix broken window", price: .sol(0.05), biddingDate: now,
                     dueDate: now.addingTimeInterval(secondsPerDay * 2 + 3600)),
            TaskItem(title: "Mow the lawn", price: .sol(0.02), biddingDate: now,
                     dueDate: now.addingTimeInterval(secondsPerDay + 1800)),
            TaskItem(title: "Assemble IKEA Desk", price: .sol(0.03), biddingDate: now,
                     dueDate: now.addingTimeInterval(secondsPerDay * 5 + 7200))
        ]
        store.saveMarketplaceTasks(tasks: tasks)
    }

    func refreshBalances() async {
        await wallet.refreshBalances()
    }

    func requestAirdrop(sol: Decimal) async {
        await wallet.requestAirdrop(lamports: Money.lamports(sol: sol))
    }

    func select(task: TaskItem) {
        selectedTask = task
        bidText = ""
        showsBidError = false
    }

    func closeSelection() {
        selectedTask = nil
    }

    /// Bids must undercut the current price (a reverse auction). A valid bid updates the
    /// price, marks the user as the last bidder and closes the popup.
    func placeBid() {
        guard let task = selectedTask, let bid = bidUSD, bidTask == nil else { return }
        guard bid < task.price.usdAmount else {
            showsBidError = true
            return
        }

        if let index = tasks.firstIndex(where: { $0.id == task.id }) {
            tasks[index].price = .usd(bid)
            tasks[index].isUserLastBidder = true
        }
        store.saveMarketplaceTasks(tasks: tasks)
        selectedTask = nil

        guard let onChainTaskID = task.onChainTaskID else { return }
        let lamports = Money.lamports(sol: Money.sol(usd: bid))
        bidTask = Task {
            await wallet.placeBid(lamports: lamports, taskID: onChainTaskID, teamID: AppConfig.teamID)
            bidTask = nil
        }
    }

    /// Expired tasks leave the marketplace; the ones the user won move to My Tasks.
    func removeExpiredTasks(now: Date) {
        let expired = tasks.filter { $0.isExpired(at: now) }
        guard !expired.isEmpty else { return }

        var myTasks = store.loadMyTasks() ?? []
        let newWins = expired.filter { won in
            won.isUserLastBidder && !myTasks.contains(where: { $0.id == won.id })
        }
        myTasks.append(contentsOf: newWins)
        tasks.removeAll { $0.isExpired(at: now) }

        store.saveMarketplaceTasks(tasks: tasks)
        store.saveMyTasks(tasks: myTasks)
    }

    /// Funds a new task from the team vault and lists it.
    func publishTask(title: String, priceUSD: Decimal, dueDate: Date) async -> PublishResult {
        let rewardSOL = Money.sol(usd: priceUSD)
        guard rewardSOL <= wallet.vaultBalanceSOL else { return .insufficientVault }

        let now = clock()
        let onChainTaskID = UInt64(now.timeIntervalSince1970)
        let created = await wallet.createTask(taskID: onChainTaskID, rewardLamports: Money.lamports(sol: rewardSOL),
                                              teamID: AppConfig.teamID)
        // No cancellation check here: once the chain call succeeded the task must be
        // listed, or the funded on-chain task would be orphaned.
        guard created else { return .failed }

        tasks.append(TaskItem(title: title, price: .usd(priceUSD), biddingDate: now, dueDate: dueDate,
                              onChainTaskID: onChainTaskID))
        store.saveMarketplaceTasks(tasks: tasks)
        return .published
    }
}
