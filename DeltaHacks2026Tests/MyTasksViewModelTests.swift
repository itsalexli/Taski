import XCTest
@testable import DeltaHacks2026

@MainActor
final class MyTasksViewModelTests: XCTestCase {
    private var wallet: MockWallet!
    private var store: InMemoryTaskStore!
    private let photo = Data([0xFF, 0xD8])

    override func setUp() async throws {
        wallet = MockWallet()
        store = InMemoryTaskStore()
    }

    private func makeViewModel(results: [Result<Bool, Error>]) -> (MyTasksViewModel, MockVerifier) {
        let verifier = MockVerifier(results: results)
        return (MyTasksViewModel(wallet: wallet, verifier: verifier, store: store), verifier)
    }

    // MARK: - Loading

    func testLoadWithNothingSavedSeedsAndSavesDemoTask() {
        let (viewModel, _) = makeViewModel(results: [])

        viewModel.loadTasks()

        XCTAssertEqual(viewModel.tasks.count, 1)
        XCTAssertEqual(viewModel.tasks.first?.onChainTaskID, 3)
        XCTAssertEqual(viewModel.tasks.first?.price, .sol(dec(text: "0.001")))
        XCTAssertEqual(store.myTasks, viewModel.tasks)
    }

    func testLoadWithEmptySavedListSeedsDemoTask() {
        store.myTasks = []
        let (viewModel, _) = makeViewModel(results: [])

        viewModel.loadTasks()

        XCTAssertEqual(viewModel.tasks.count, 1)
    }

    func testLoadUsesSavedTasks() {
        let saved = [makeTask(title: "Wash car")]
        store.myTasks = saved
        let (viewModel, _) = makeViewModel(results: [])

        viewModel.loadTasks()

        XCTAssertEqual(viewModel.tasks, saved)
        XCTAssertEqual(store.myTasksSaveCount, 0)
    }

    // MARK: - Verification

    func testVerifiedPhotoRemovesTaskAndPaysOutItsReward() async {
        let task = makeTask(price: .usd(dec(text: "18.90")))
        store.myTasks = [task]
        let (viewModel, verifier) = makeViewModel(results: [.success(true)])
        viewModel.loadTasks()
        viewModel.select(task: task)

        viewModel.verifySelectedTask(photoJPEG: photo)
        await waitUntil { !wallet.payoutCalls.isEmpty }

        XCTAssertEqual(verifier.verifiedTitles, [task.title])
        XCTAssertEqual(wallet.payoutCalls, [.init(lamports: 100_000_000, teamID: AppConfig.teamID)])
        XCTAssertTrue(viewModel.tasks.isEmpty)
        XCTAssertEqual(store.myTasks, [])
        XCTAssertNil(viewModel.selectedTask)
        XCTAssertEqual(viewModel.verificationStatus, .idle)
    }

    func testRejectedPhotoKeepsTaskAndExplainsWhy() async {
        let task = makeTask(title: "Mow the lawn")
        store.myTasks = [task]
        let (viewModel, _) = makeViewModel(results: [.success(false)])
        viewModel.loadTasks()
        viewModel.select(task: task)

        viewModel.verifySelectedTask(photoJPEG: photo)
        await waitUntil { viewModel.verificationFailureMessage != nil }

        XCTAssertEqual(viewModel.tasks, [task])
        XCTAssertEqual(viewModel.selectedTask, task)
        XCTAssertTrue(wallet.payoutCalls.isEmpty)
        XCTAssertTrue(viewModel.verificationFailureMessage?.contains("DOES NOT verify the task: \"Mow the lawn\"") ?? false)
    }

    func testVerifierErrorShowsConnectionFailureAndChangesNothing() async {
        let task = makeTask()
        store.myTasks = [task]
        let (viewModel, _) = makeViewModel(results: [.failure(VerificationError.apiError("quota"))])
        viewModel.loadTasks()
        viewModel.select(task: task)

        viewModel.verifySelectedTask(photoJPEG: photo)
        await waitUntil { viewModel.verificationFailureMessage != nil }

        XCTAssertEqual(viewModel.verificationFailureMessage, "Error connecting to AI verification: AI Error: quota")
        XCTAssertEqual(viewModel.tasks, [task])
        XCTAssertTrue(wallet.payoutCalls.isEmpty)
    }

    func testMissingPhotoFailsWithoutCallingVerifier() {
        let task = makeTask()
        let (viewModel, verifier) = makeViewModel(results: [])
        viewModel.select(task: task)

        viewModel.verifySelectedTask(photoJPEG: nil)

        XCTAssertTrue(verifier.verifiedTitles.isEmpty)
        XCTAssertEqual(viewModel.verificationFailureMessage, "Error connecting to AI verification: Could not encode image.")
    }

    func testVerifyWithoutSelectionDoesNothing() async {
        let (viewModel, verifier) = makeViewModel(results: [.success(true)])

        viewModel.verifySelectedTask(photoJPEG: photo)
        await Task.yield()

        XCTAssertTrue(verifier.verifiedTitles.isEmpty)
        XCTAssertEqual(viewModel.verificationStatus, .idle)
    }

    func testSecondVerificationWhileOneIsInFlightIsIgnored() async {
        let task = makeTask()
        store.myTasks = [task]
        let (viewModel, verifier) = makeViewModel(results: [.success(true), .success(true)])
        verifier.holdsCalls = true
        viewModel.loadTasks()
        viewModel.select(task: task)
        viewModel.verifySelectedTask(photoJPEG: photo)
        await waitUntil { verifier.verifiedTitles.count == 1 }

        viewModel.verifySelectedTask(photoJPEG: photo)
        verifier.releaseHeldCall()
        await waitUntil { !wallet.payoutCalls.isEmpty }

        XCTAssertEqual(verifier.verifiedTitles.count, 1)
        XCTAssertEqual(wallet.payoutCalls.count, 1)
    }

    func testPopupCannotCloseOrDiscardWhileVerifying() async {
        let task = makeTask()
        store.myTasks = [task]
        let (viewModel, verifier) = makeViewModel(results: [.success(false)])
        verifier.holdsCalls = true
        viewModel.loadTasks()
        viewModel.select(task: task)
        viewModel.verifySelectedTask(photoJPEG: photo)
        await waitUntil { verifier.verifiedTitles.count == 1 }

        viewModel.closeSelection()
        viewModel.discardSelectedTask()

        XCTAssertTrue(viewModel.isVerifying)
        XCTAssertEqual(viewModel.selectedTask, task)
        XCTAssertEqual(viewModel.tasks, [task])
        verifier.releaseHeldCall()
        await waitUntil { !viewModel.isVerifying }
    }

    func testPayoutAboveFiveSOLFallsBackToOneHundredthSOL() async {
        let task = makeTask(price: .sol(6))
        store.myTasks = [task]
        let (viewModel, _) = makeViewModel(results: [.success(true)])
        viewModel.loadTasks()
        viewModel.select(task: task)

        viewModel.verifySelectedTask(photoJPEG: photo)
        await waitUntil { !wallet.payoutCalls.isEmpty }

        XCTAssertEqual(wallet.payoutCalls.first?.lamports, 10_000_000)
    }

    func testPayoutOfExactlyFiveSOLIsPaidInFull() async {
        let task = makeTask(price: .sol(5))
        store.myTasks = [task]
        let (viewModel, _) = makeViewModel(results: [.success(true)])
        viewModel.loadTasks()
        viewModel.select(task: task)

        viewModel.verifySelectedTask(photoJPEG: photo)
        await waitUntil { !wallet.payoutCalls.isEmpty }

        XCTAssertEqual(wallet.payoutCalls.first?.lamports, 5_000_000_000)
    }

    func testDismissVerificationFailureReturnsToIdle() {
        let (viewModel, _) = makeViewModel(results: [])
        viewModel.select(task: makeTask())
        viewModel.verifySelectedTask(photoJPEG: nil)

        viewModel.dismissVerificationFailure()

        XCTAssertEqual(viewModel.verificationStatus, .idle)
        XCTAssertNil(viewModel.verificationFailureMessage)
    }

    // MARK: - Discard

    func testDiscardMovesTaskToMarketplaceAndClearsWinnerFlag() {
        let task = makeTask(dueIn: -60, isUserLastBidder: true)
        let other = makeTask(title: "Other")
        store.myTasks = [task]
        store.marketplace = [other]
        let (viewModel, _) = makeViewModel(results: [])
        viewModel.loadTasks()
        viewModel.select(task: task)

        viewModel.discardSelectedTask()

        XCTAssertTrue(viewModel.tasks.isEmpty)
        XCTAssertEqual(store.myTasks, [])
        XCTAssertEqual(store.marketplace?.map(\.id), [other.id, task.id])
        XCTAssertEqual(store.marketplace?.last?.isUserLastBidder, false)
        XCTAssertNil(viewModel.selectedTask)
    }

    func testDiscardedTaskIsNotMovedBackByMarketplaceExpiry() {
        let now = Date()
        let task = makeTask(dueIn: -60, from: now, isUserLastBidder: true)
        store.myTasks = [task]
        let (viewModel, _) = makeViewModel(results: [])
        viewModel.loadTasks()
        viewModel.select(task: task)
        viewModel.discardSelectedTask()
        let marketplace = MarketplaceViewModel(wallet: wallet, store: store)
        marketplace.loadTasks()

        marketplace.removeExpiredTasks(now: now)

        XCTAssertEqual(store.myTasks, [])
        XCTAssertEqual(store.marketplace, [])
    }

    func testRefreshBalancesAsksWallet() async {
        let (viewModel, _) = makeViewModel(results: [])

        await viewModel.refreshBalances()

        XCTAssertEqual(wallet.refreshCount, 1)
    }
}
