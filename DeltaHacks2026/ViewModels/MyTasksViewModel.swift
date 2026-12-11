import Foundation
import Observation

enum VerificationStatus: Equatable {
    case idle
    case verifying
    case failed(String)
}

@MainActor
@Observable
final class MyTasksViewModel {
    private(set) var tasks: [TaskItem] = []
    private(set) var selectedTask: TaskItem?
    private(set) var verificationStatus = VerificationStatus.idle

    private let wallet: any WalletServicing
    private let verifier: TaskVerifying
    private let store: TaskStoring
    private var verificationTask: Task<Void, Never>?

    /// Payouts above this are treated as a pricing bug and replaced by the fallback.
    private let maxPayoutSOL: Decimal = 5
    private let fallbackPayoutSOL = Decimal(units: 1, scale: 2)
    /// Task #3 exists on-chain with a 0.001 SOL reward, so the demo can pay out for real.
    private let demoOnChainTaskID: UInt64 = 3
    private let demoTaskAge: TimeInterval = 86_400

    init(wallet: any WalletServicing, verifier: TaskVerifying = GeminiVerifier(), store: TaskStoring = UserDefaultsTaskStore()) {
        self.wallet = wallet
        self.verifier = verifier
        self.store = store
    }

    var walletBalanceSOL: Decimal { wallet.balanceSOL }
    var isProcessing: Bool { wallet.isProcessing }
    var statusMessage: String { wallet.statusMessage }
    var isVerifying: Bool { verificationStatus == .verifying }

    var verificationFailureMessage: String? {
        guard case .failed(let message) = verificationStatus else { return nil }
        return message
    }

    /// Loads saved tasks. An empty list is replaced by the on-chain demo task.
    func loadTasks() {
        if let saved = store.loadMyTasks(), !saved.isEmpty {
            tasks = saved
            return
        }
        tasks = [TaskItem(title: "Blockchain Demo Task", price: .sol(Decimal(units: 1, scale: 3)),
                          dueDate: Date().addingTimeInterval(-demoTaskAge), onChainTaskID: demoOnChainTaskID)]
        store.saveMyTasks(tasks: tasks)
    }

    func refreshBalances() async {
        await wallet.refreshBalances()
    }

    func select(task: TaskItem) {
        selectedTask = task
    }

    func closeSelection() {
        guard !isVerifying else { return }
        selectedTask = nil
    }

    /// Gives the selected task back to the marketplace.
    func discardSelectedTask() {
        guard let task = selectedTask, !isVerifying else { return }
        removeFromMyTasks(taskID: task.id)

        // The user gave the task up, so they are no longer its winner. Without this the
        // marketplace's expiry check would move it straight back into My Tasks.
        var released = task
        released.isUserLastBidder = false
        var marketplace = store.loadMarketplaceTasks() ?? []
        marketplace.append(released)
        store.saveMarketplaceTasks(tasks: marketplace)

        selectedTask = nil
    }

    /// Sends the photo to the verifier; on success the task is completed and paid out.
    func verifySelectedTask(photoJPEG: Data?) {
        guard let task = selectedTask, verificationTask == nil else { return }
        guard let photoJPEG else {
            verificationStatus = .failed(connectionFailureMessage(error: VerificationError.imageEncodingFailed))
            return
        }

        verificationStatus = .verifying
        verificationTask = Task {
            await runVerification(task: task, photoJPEG: photoJPEG)
            verificationTask = nil
        }
    }

    func dismissVerificationFailure() {
        verificationStatus = .idle
    }

    // MARK: - Private

    private func runVerification(task: TaskItem, photoJPEG: Data) async {
        do {
            let isVerified = try await verifier.verify(taskTitle: task.title, photoJPEG: photoJPEG)
            guard !Task.isCancelled else { return }
            guard isVerified else {
                verificationStatus = .failed(rejectionMessage(taskTitle: task.title))
                return
            }
            verificationStatus = .idle
            await complete(task: task)
        } catch {
            guard !Task.isCancelled else { return }
            verificationStatus = .failed(connectionFailureMessage(error: error))
        }
    }

    private func complete(task: TaskItem) async {
        removeFromMyTasks(taskID: task.id)
        selectedTask = nil
        await wallet.payout(lamports: Money.lamports(sol: payoutSOL(price: task.price)), teamID: AppConfig.teamID)
    }

    private func payoutSOL(price: TaskPrice) -> Decimal {
        price.solAmount > maxPayoutSOL ? fallbackPayoutSOL : price.solAmount
    }

    private func removeFromMyTasks(taskID: UUID) {
        guard let index = tasks.firstIndex(where: { $0.id == taskID }) else { return }
        tasks.remove(at: index)
        store.saveMyTasks(tasks: tasks)
    }

    private func rejectionMessage(taskTitle: String) -> String {
        "Gemini AI analyzed your photo and determined it DOES NOT verify the task: \"\(taskTitle)\".\n\nPlease try again with a clearer photo or manually verify with an admin."
    }

    private func connectionFailureMessage(error: Error) -> String {
        "Error connecting to AI verification: \(error.localizedDescription)"
    }
}
