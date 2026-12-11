import XCTest
@testable import DeltaHacks2026

@MainActor
final class MarketplaceViewModelTests: XCTestCase {
    private var wallet: MockWallet!
    private var store: InMemoryTaskStore!
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private var viewModel: MarketplaceViewModel!

    override func setUp() async throws {
        wallet = MockWallet()
        store = InMemoryTaskStore()
        let fixedNow = now
        viewModel = MarketplaceViewModel(wallet: wallet, store: store, clock: { fixedNow })
    }

    // MARK: - Loading

    func testFirstLaunchSeedsAndSavesThreeDemoTasks() {
        viewModel.loadTasks()

        XCTAssertEqual(viewModel.tasks.map(\.title), ["Fix broken window", "Mow the lawn", "Assemble IKEA Desk"])
        XCTAssertEqual(viewModel.tasks.map(\.price), [.sol(dec(text: "0.05")), .sol(dec(text: "0.02")), .sol(dec(text: "0.03"))])
        XCTAssertTrue(viewModel.tasks.allSatisfy { $0.dueDate > now })
        XCTAssertEqual(store.marketplace, viewModel.tasks)
    }

    func testSavedEmptyListIsNotReseeded() {
        store.marketplace = []

        viewModel.loadTasks()

        XCTAssertTrue(viewModel.tasks.isEmpty)
        XCTAssertEqual(store.marketplaceSaveCount, 0)
    }

    // MARK: - Bidding

    func testBidBelowPriceUpdatesPriceMarksBidderAndCallsWallet() async {
        let task = makeTask(price: .usd(dec(text: "10.00")), from: now, onChainTaskID: 7)
        store.marketplace = [task]
        viewModel.loadTasks()
        viewModel.select(task: task)
        viewModel.bidText = "9.45"

        viewModel.placeBid()
        await waitUntil { !wallet.bidCalls.isEmpty }

        XCTAssertEqual(viewModel.tasks.first?.price, .usd(dec(text: "9.45")))
        XCTAssertEqual(viewModel.tasks.first?.isUserLastBidder, true)
        XCTAssertEqual(store.marketplace, viewModel.tasks)
        XCTAssertNil(viewModel.selectedTask)
        XCTAssertEqual(wallet.bidCalls, [.init(lamports: 50_000_000, taskID: 7, teamID: AppConfig.teamID)])
    }

    func testBidOnSOLPricedTaskComparesInUSD() {
        let task = makeTask(price: .sol(dec(text: "0.05")), from: now)
        store.marketplace = [task]
        viewModel.loadTasks()
        viewModel.select(task: task)
        viewModel.bidText = "9.44"

        viewModel.placeBid()

        XCTAssertEqual(viewModel.tasks.first?.price, .usd(dec(text: "9.44")))
        XCTAssertFalse(viewModel.showsBidError)
    }

    func testBidEqualToPriceIsRejectedAndChangesNothing() async {
        let task = makeTask(price: .sol(dec(text: "0.05")), from: now)
        store.marketplace = [task]
        viewModel.loadTasks()
        viewModel.select(task: task)
        viewModel.bidText = "9.45"

        viewModel.placeBid()
        await Task.yield()

        XCTAssertTrue(viewModel.showsBidError)
        XCTAssertEqual(viewModel.tasks, [task])
        XCTAssertEqual(viewModel.selectedTask, task)
        XCTAssertEqual(store.marketplaceSaveCount, 0)
        XCTAssertTrue(wallet.bidCalls.isEmpty)
    }

    func testBidWithEmptyInputDoesNothing() {
        let task = makeTask(from: now)
        store.marketplace = [task]
        viewModel.loadTasks()
        viewModel.select(task: task)

        viewModel.placeBid()

        XCTAssertFalse(viewModel.showsBidError)
        XCTAssertEqual(viewModel.selectedTask, task)
        XCTAssertEqual(store.marketplaceSaveCount, 0)
    }

    func testBidOnTaskWithoutChainIDUpdatesLocallyOnly() async {
        let task = makeTask(price: .usd(10), from: now, onChainTaskID: nil)
        store.marketplace = [task]
        viewModel.loadTasks()
        viewModel.select(task: task)
        viewModel.bidText = "5"

        viewModel.placeBid()
        await Task.yield()

        XCTAssertEqual(viewModel.tasks.first?.price, .usd(5))
        XCTAssertTrue(wallet.bidCalls.isEmpty)
    }

    func testSelectingTaskResetsBidInputAndError() {
        let task = makeTask(price: .usd(1), from: now)
        store.marketplace = [task]
        viewModel.loadTasks()
        viewModel.select(task: task)
        viewModel.bidText = "5"
        viewModel.placeBid()

        viewModel.select(task: task)

        XCTAssertEqual(viewModel.bidText, "")
        XCTAssertFalse(viewModel.showsBidError)
    }

    func testBidTextKeepsDigitsAndTwoDecimals() {
        let cases = ["12.345": "12.34", "1a2": "12", "1.2.3": "1.2", "12.3.45": "12.3", ".5": ".5", "$7": "7"]
        for (typed, expected) in cases {
            viewModel.bidText = typed

            XCTAssertEqual(viewModel.bidText, expected, "Typed \(typed)")
        }
    }

    // MARK: - Expiry

    func testExpiredWonTaskMovesToMyTasksAndLostTaskIsDropped() {
        let won = makeTask(title: "Won", dueIn: -1, from: now, isUserLastBidder: true)
        let lost = makeTask(title: "Lost", dueIn: -1, from: now)
        let open = makeTask(title: "Open", dueIn: 60, from: now)
        store.marketplace = [won, lost, open]
        store.myTasks = []
        viewModel.loadTasks()

        viewModel.removeExpiredTasks(now: now)

        XCTAssertEqual(viewModel.tasks, [open])
        XCTAssertEqual(store.marketplace, [open])
        XCTAssertEqual(store.myTasks, [won])
    }

    func testExpiredWinAlreadyInMyTasksIsNotDuplicated() {
        let won = makeTask(dueIn: -1, from: now, isUserLastBidder: true)
        store.marketplace = [won]
        store.myTasks = [won]
        viewModel.loadTasks()

        viewModel.removeExpiredTasks(now: now)

        XCTAssertEqual(store.myTasks, [won])
    }

    func testNothingExpiredSavesNothing() {
        store.marketplace = [makeTask(dueIn: 60, from: now)]
        viewModel.loadTasks()

        viewModel.removeExpiredTasks(now: now)

        XCTAssertEqual(store.marketplaceSaveCount, 0)
        XCTAssertEqual(store.myTasksSaveCount, 0)
    }

    func testTaskDueExactlyNowIsNotExpired() {
        let task = makeTask(dueIn: 0, from: now)
        store.marketplace = [task]
        viewModel.loadTasks()

        viewModel.removeExpiredTasks(now: now)

        XCTAssertEqual(viewModel.tasks, [task])
    }

    // MARK: - Publishing

    func testPublishWithinVaultCreatesOnChainAndListsTask() async {
        wallet.vaultBalanceLamports = 1_000_000_000
        store.marketplace = []
        viewModel.loadTasks()
        let due = now.addingTimeInterval(3600)

        let result = await viewModel.publishTask(title: "Paint fence", priceUSD: dec(text: "18.90"), dueDate: due)

        XCTAssertEqual(result, .published)
        let expectedID = UInt64(now.timeIntervalSince1970)
        XCTAssertEqual(wallet.createCalls, [.init(taskID: expectedID, rewardLamports: 100_000_000, teamID: AppConfig.teamID)])
        XCTAssertEqual(viewModel.tasks.count, 1)
        XCTAssertEqual(viewModel.tasks.first?.title, "Paint fence")
        XCTAssertEqual(viewModel.tasks.first?.price, .usd(dec(text: "18.90")))
        XCTAssertEqual(viewModel.tasks.first?.dueDate, due)
        XCTAssertEqual(viewModel.tasks.first?.onChainTaskID, expectedID)
        XCTAssertEqual(store.marketplace, viewModel.tasks)
    }

    func testPublishAboveVaultBalanceIsRejectedWithoutCallingWallet() async {
        wallet.vaultBalanceLamports = 99_999_999
        store.marketplace = []
        viewModel.loadTasks()

        let result = await viewModel.publishTask(title: "Paint fence", priceUSD: dec(text: "18.90"), dueDate: now)

        XCTAssertEqual(result, .insufficientVault)
        XCTAssertTrue(wallet.createCalls.isEmpty)
        XCTAssertTrue(viewModel.tasks.isEmpty)
    }

    func testPublishCostingExactlyTheVaultBalanceIsAllowed() async {
        wallet.vaultBalanceLamports = 100_000_000
        store.marketplace = []
        viewModel.loadTasks()

        let result = await viewModel.publishTask(title: "Paint fence", priceUSD: dec(text: "18.90"), dueDate: now)

        XCTAssertEqual(result, .published)
    }

    func testFailedOnChainCreateDoesNotListTask() async {
        wallet.vaultBalanceLamports = 1_000_000_000
        wallet.createTaskResult = false
        store.marketplace = []
        viewModel.loadTasks()

        let result = await viewModel.publishTask(title: "Paint fence", priceUSD: 1, dueDate: now)

        XCTAssertEqual(result, .failed)
        XCTAssertTrue(viewModel.tasks.isEmpty)
        XCTAssertEqual(store.marketplaceSaveCount, 0)
    }

    // MARK: - Wallet actions

    func testAirdropConvertsSOLToLamports() async {
        await viewModel.requestAirdrop(sol: 2)

        XCTAssertEqual(wallet.airdropCalls, [2_000_000_000])
    }
}
