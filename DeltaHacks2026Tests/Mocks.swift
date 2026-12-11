import Foundation
import XCTest
@testable import DeltaHacks2026

@MainActor
final class MockWallet: WalletServicing {
    struct TransferCall: Equatable { let lamports: UInt64; let teamID: UInt64 }
    struct BidCall: Equatable { let lamports: UInt64; let taskID: UInt64; let teamID: UInt64 }
    struct CreateCall: Equatable { let taskID: UInt64; let rewardLamports: UInt64; let teamID: UInt64 }

    var balanceLamports: UInt64 = 0
    var vaultBalanceLamports: UInt64 = 0
    var isProcessing = false
    var statusMessage = "Ready"
    var createTaskResult = true
    /// When true, deposits wait until `releaseHeldDeposit()` so a test can act mid-flight.
    var holdsDeposits = false

    private(set) var depositCalls: [TransferCall] = []
    private(set) var payoutCalls: [TransferCall] = []
    private(set) var bidCalls: [BidCall] = []
    private(set) var createCalls: [CreateCall] = []
    private(set) var airdropCalls: [UInt64] = []
    private(set) var refreshCount = 0
    private var heldDeposit: CheckedContinuation<Void, Never>?

    func connect() async {}

    func refreshBalances() async {
        refreshCount += 1
    }

    func requestAirdrop(lamports: UInt64) async {
        airdropCalls.append(lamports)
    }

    func deposit(lamports: UInt64, teamID: UInt64) async {
        depositCalls.append(TransferCall(lamports: lamports, teamID: teamID))
        guard holdsDeposits else { return }
        await withCheckedContinuation { continuation in heldDeposit = continuation }
    }

    func releaseHeldDeposit() {
        heldDeposit?.resume()
        heldDeposit = nil
    }

    func payout(lamports: UInt64, teamID: UInt64) async {
        payoutCalls.append(TransferCall(lamports: lamports, teamID: teamID))
    }

    func placeBid(lamports: UInt64, taskID: UInt64, teamID: UInt64) async {
        bidCalls.append(BidCall(lamports: lamports, taskID: taskID, teamID: teamID))
    }

    func createTask(taskID: UInt64, rewardLamports: UInt64, teamID: UInt64) async -> Bool {
        createCalls.append(CreateCall(taskID: taskID, rewardLamports: rewardLamports, teamID: teamID))
        return createTaskResult
    }
}

/// Returns scripted results in order. Optionally holds each call until released.
final class MockVerifier: TaskVerifying, @unchecked Sendable {
    var results: [Result<Bool, Error>]
    var holdsCalls = false
    private(set) var verifiedTitles: [String] = []
    private var held: CheckedContinuation<Void, Never>?

    init(results: [Result<Bool, Error>]) {
        self.results = results
    }

    func verify(taskTitle: String, photoJPEG: Data) async throws -> Bool {
        verifiedTitles.append(taskTitle)
        if holdsCalls {
            await withCheckedContinuation { continuation in held = continuation }
        }
        return try results.removeFirst().get()
    }

    func releaseHeldCall() {
        held?.resume()
        held = nil
    }
}

final class InMemoryTaskStore: TaskStoring {
    var marketplace: [TaskItem]?
    var myTasks: [TaskItem]?
    private(set) var marketplaceSaveCount = 0
    private(set) var myTasksSaveCount = 0

    init(marketplace: [TaskItem]? = nil, myTasks: [TaskItem]? = nil) {
        self.marketplace = marketplace
        self.myTasks = myTasks
    }

    func loadMarketplaceTasks() -> [TaskItem]? { marketplace }
    func loadMyTasks() -> [TaskItem]? { myTasks }

    func saveMarketplaceTasks(tasks: [TaskItem]) {
        marketplace = tasks
        marketplaceSaveCount += 1
    }

    func saveMyTasks(tasks: [TaskItem]) {
        myTasks = tasks
        myTasksSaveCount += 1
    }
}

/// Replies with scripted status codes and bodies, in order, and records each request.
final class MockHTTPClient: HTTPClient, @unchecked Sendable {
    private var responses: [(statusCode: Int, body: String)]
    private(set) var requests: [URLRequest] = []

    init(responses: [(statusCode: Int, body: String)]) {
        self.responses = responses
    }

    func send(request: URLRequest) async throws -> (Data, URLResponse) {
        requests.append(request)
        let next = responses.removeFirst()
        let response = HTTPURLResponse(url: request.url!, statusCode: next.statusCode, httpVersion: nil, headerFields: nil)!
        return (Data(next.body.utf8), response)
    }
}

enum TestError: Error {
    case offline
}

/// Lets queued main-actor work (tasks the ViewModel launched) run until `condition` holds.
@MainActor
func waitUntil(condition: () -> Bool, file: StaticString = #filePath, line: UInt = #line) async {
    for _ in 0..<200 where !condition() {
        await Task.yield()
    }
    XCTAssertTrue(condition(), "Condition never became true", file: file, line: line)
}

func makeTask(title: String = "Clean garage", price: TaskPrice = .usd(dec(text: "18.90")),
              dueIn seconds: TimeInterval = 3600, from now: Date = Date(),
              isUserLastBidder: Bool = false, onChainTaskID: UInt64? = 42) -> TaskItem {
    TaskItem(title: title, price: price, dueDate: now.addingTimeInterval(seconds),
             isUserLastBidder: isUserLastBidder, onChainTaskID: onChainTaskID)
}

/// Exact Decimal from text; float literals pass through Double.
func dec(text: String) -> Decimal {
    Decimal(string: text, locale: Locale(identifier: "en_US_POSIX")) ?? .nan
}
