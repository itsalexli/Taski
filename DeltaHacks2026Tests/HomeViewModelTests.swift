import XCTest
@testable import DeltaHacks2026

@MainActor
final class HomeViewModelTests: XCTestCase {
    private var wallet: MockWallet!
    private var store: InMemoryTaskStore!
    private var viewModel: HomeViewModel!

    override func setUp() async throws {
        wallet = MockWallet()
        store = InMemoryTaskStore()
        viewModel = HomeViewModel(wallet: wallet, store: store)
    }

    func testDepositConvertsUSDToLamportsAndClearsInput() async {
        viewModel.depositText = "18.90"

        let started = viewModel.deposit()
        await waitUntil { !wallet.depositCalls.isEmpty }

        XCTAssertTrue(started)
        XCTAssertEqual(wallet.depositCalls, [.init(lamports: 100_000_000, teamID: AppConfig.teamID)])
        XCTAssertEqual(viewModel.depositText, "")
        XCTAssertTrue(viewModel.isShowingDepositAlert)
    }

    func testDepositWithEmptyInputDoesNothing() async {
        viewModel.depositText = ""

        let started = viewModel.deposit()
        await Task.yield()

        XCTAssertFalse(started)
        XCTAssertTrue(wallet.depositCalls.isEmpty)
        XCTAssertFalse(viewModel.isShowingDepositAlert)
    }

    func testDepositWithZeroOrInvalidAmountDoesNothing() async {
        for text in ["0", "0.00", "abc", "1.2.3"] {
            viewModel.depositText = text

            let started = viewModel.deposit()

            XCTAssertFalse(started, "Expected no deposit for \(text)")
        }
        await Task.yield()
        XCTAssertTrue(wallet.depositCalls.isEmpty)
    }

    func testSecondDepositWhileOneIsInFlightIsIgnored() async {
        wallet.holdsDeposits = true
        viewModel.depositText = "10"
        viewModel.deposit()
        await waitUntil { wallet.depositCalls.count == 1 }

        viewModel.depositText = "20"
        let secondStarted = viewModel.deposit()
        wallet.releaseHeldDeposit()
        await Task.yield()

        XCTAssertFalse(secondStarted)
        XCTAssertEqual(wallet.depositCalls.count, 1)
        XCTAssertEqual(viewModel.depositText, "20")
    }

    func testDepositIsAllowedAgainAfterThePreviousOneFinishes() async {
        wallet.holdsDeposits = true
        viewModel.depositText = "10"
        viewModel.deposit()
        await waitUntil { wallet.depositCalls.count == 1 }
        wallet.releaseHeldDeposit()
        wallet.holdsDeposits = false

        viewModel.depositText = "20"
        var secondStarted = false
        for _ in 0..<50 where !secondStarted {
            await Task.yield()
            secondStarted = viewModel.deposit()
        }

        XCTAssertTrue(secondStarted)
    }

    func testDepositSOLConvertsAtFixedRate() {
        viewModel.depositText = "189"

        XCTAssertEqual(viewModel.depositSOL, 1)
    }

    func testLoadPreviewTasksReadsMarketplace() {
        let task = makeTask()
        store.marketplace = [task]

        viewModel.loadPreviewTasks()

        XCTAssertEqual(viewModel.previewTasks, [task])
    }

    func testLoadPreviewTasksWithNothingSavedLeavesListEmpty() {
        viewModel.loadPreviewTasks()

        XCTAssertTrue(viewModel.previewTasks.isEmpty)
        XCTAssertEqual(store.marketplaceSaveCount, 0)
    }

    func testBalancesComeFromWalletLamports() {
        wallet.balanceLamports = 1_500_000_000
        wallet.vaultBalanceLamports = 250_000_000

        XCTAssertEqual(viewModel.walletBalanceSOL, dec(text: "1.5"))
        XCTAssertEqual(viewModel.vaultBalanceSOL, dec(text: "0.25"))
    }
}
