import XCTest
@testable import DeltaHacks2026

final class MoneyTests: XCTestCase {
    func testLamportsRoundDownToWholeLamport() {
        XCTAssertEqual(Money.lamports(sol: dec(text: "0.0000000019")), 1)
        XCTAssertEqual(Money.lamports(sol: Money.sol(usd: 1)), 5_291_005)
    }

    func testLamportsOfZeroOrNegativeIsZero() {
        XCTAssertEqual(Money.lamports(sol: 0), 0)
        XCTAssertEqual(Money.lamports(sol: -1), 0)
    }

    func testParseAcceptsPlainDecimals() {
        XCTAssertEqual(Money.parse(text: "12"), 12)
        XCTAssertEqual(Money.parse(text: "12."), 12)
        XCTAssertEqual(Money.parse(text: ".5"), dec(text: "0.5"))
        XCTAssertEqual(Money.parse(text: "3.25"), dec(text: "3.25"))
    }

    func testParseRejectsAnythingElse() {
        for text in ["", ".", "1.2.3", "abc", "-1", "1,5", " 1"] {
            XCTAssertNil(Money.parse(text: text), "Expected nil for \(text)")
        }
    }

    func testExactDecimalFromUnits() {
        XCTAssertEqual(Decimal(units: 5, scale: 2), dec(text: "0.05"))
        XCTAssertEqual(Decimal(units: -145_075, scale: 2), dec(text: "-1450.75"))
    }
}

final class TaskPriceTests: XCTestCase {
    func testStoredTextMatchesLegacyFormats() {
        XCTAssertEqual(TaskPrice.usd(3).storedText, "$3.00")
        XCTAssertEqual(TaskPrice.usd(dec(text: "1234.5")).storedText, "$1234.50")
        XCTAssertEqual(TaskPrice.sol(dec(text: "0.05")).storedText, "0.05 SOL")
    }

    func testParsesLegacyStrings() {
        XCTAssertEqual(TaskPrice(storedText: "$3.00"), .usd(3))
        XCTAssertEqual(TaskPrice(storedText: "0.05 SOL"), .sol(dec(text: "0.05")))
        XCTAssertNil(TaskPrice(storedText: "free"))
    }

    func testConvertsBetweenCurrencies() {
        XCTAssertEqual(TaskPrice.sol(dec(text: "0.05")).usdAmount, dec(text: "9.45"))
        XCTAssertEqual(TaskPrice.usd(189).solAmount, 1)
    }

    func testSOLDigitsDependOnPriceKind() {
        XCTAssertEqual(TaskPrice.sol(1).solFractionDigits, 2)
        XCTAssertEqual(TaskPrice.usd(1).solFractionDigits, 4)
    }
}

final class TaskItemCodingTests: XCTestCase {
    func testDecodesLegacySaveWithoutBidderFlagAndWithBiddingDate() throws {
        let json = """
        [{"id":"6F9619FF-8B86-D011-B42D-00C04FC964FF","title":"Mow","price":"0.02 SOL",
          "biddingDate":0,"dueDate":100}]
        """

        let tasks = try JSONDecoder().decode([TaskItem].self, from: Data(json.utf8))

        XCTAssertEqual(tasks.first?.price, .sol(dec(text: "0.02")))
        XCTAssertEqual(tasks.first?.isUserLastBidder, false)
        XCTAssertNil(tasks.first?.onChainTaskID)
    }

    func testRoundTripKeepsOnChainIDUnderLegacyKey() throws {
        let task = makeTask(price: .usd(dec(text: "4.50")), isUserLastBidder: true, onChainTaskID: 9)

        let data = try JSONEncoder().encode(task)
        let decoded = try JSONDecoder().decode(TaskItem.self, from: data)

        XCTAssertEqual(decoded, task)
        XCTAssertTrue(String(decoding: data, as: UTF8.self).contains("\"onChainTaskId\":9"))
        XCTAssertTrue(String(decoding: data, as: UTF8.self).contains("$4.50"))
    }
}

final class CountdownTests: XCTestCase {
    func testFormatsDaysHoursMinutesSeconds() {
        let start = Date(timeIntervalSince1970: 0)
        let end = start.addingTimeInterval(86_400 + 3_600 * 4 + 60 * 9 + 30)

        XCTAssertEqual(Countdown.text(from: start, to: end), "01d : 04h : 09m : 30s")
    }

    func testPastEndShowsZeros() {
        let start = Date(timeIntervalSince1970: 100)

        XCTAssertEqual(Countdown.text(from: start, to: start.addingTimeInterval(-5)), "00d : 00h : 00m : 00s")
    }
}

final class SolanaRPCClientTests: XCTestCase {
    func testGetBalanceReturnsValueAndPostsJSONRPC() async throws {
        let http = MockHTTPClient(responses: [(200, #"{"result":{"value":1500}}"#)])
        let client = SolanaRPCClient(endpoint: "https://rpc.test", client: http)

        let balance = try await client.getBalance(account: "abc")

        XCTAssertEqual(balance, 1500)
        XCTAssertEqual(http.requests.first?.httpMethod, "POST")
        let body = try XCTUnwrap(http.requests.first?.httpBody)
        XCTAssertTrue(String(decoding: body, as: UTF8.self).contains("\"getBalance\""))
    }

    func testServerErrorStatusThrowsBadStatus() async {
        let http = MockHTTPClient(responses: [(500, "oops")])
        let client = SolanaRPCClient(endpoint: "https://rpc.test", client: http)

        do {
            _ = try await client.getBalance(account: "abc")
            XCTFail("Expected badStatus")
        } catch {
            XCTAssertEqual(error as? SolanaRPCError, .badStatus)
        }
    }

    func testRPCErrorBodyThrowsItsMessage() async {
        let http = MockHTTPClient(responses: [(200, #"{"error":{"message":"airdrop limit"}}"#)])
        let client = SolanaRPCClient(endpoint: "https://rpc.test", client: http)

        do {
            _ = try await client.requestAirdrop(account: "abc", lamports: 1)
            XCTFail("Expected rpc error")
        } catch {
            XCTAssertEqual(error as? SolanaRPCError, .rpc("airdrop limit"))
        }
    }

    func testUnexpectedShapeThrowsInvalidResponse() async {
        let http = MockHTTPClient(responses: [(200, #"{"result":{"nope":1}}"#)])
        let client = SolanaRPCClient(endpoint: "https://rpc.test", client: http)

        do {
            _ = try await client.getLatestBlockhash()
            XCTFail("Expected invalidResponse")
        } catch {
            XCTAssertEqual(error as? SolanaRPCError, .invalidResponse("Invalid blockhash response"))
        }
    }
}

final class GeminiVerifierTests: XCTestCase {
    private func makeVerifier(status: Int, body: String) -> (GeminiVerifier, MockHTTPClient) {
        let http = MockHTTPClient(responses: [(status, body)])
        return (GeminiVerifier(client: http, apiKey: "test-key"), http)
    }

    private func answer(text: String) -> String {
        #"{"candidates":[{"content":{"parts":[{"text":"\#(text)"}]}}]}"#
    }

    func testYesAnswerVerifies() async throws {
        let (verifier, http) = makeVerifier(status: 200, body: answer(text: " yes\\n"))

        let verified = try await verifier.verify(taskTitle: "Dishes", photoJPEG: Data([1, 2]))

        XCTAssertTrue(verified)
        let body = String(decoding: try XCTUnwrap(http.requests.first?.httpBody), as: UTF8.self)
        XCTAssertTrue(body.contains("\"inline_data\""))
        XCTAssertTrue(body.contains("\"mime_type\":\"image\\/jpeg\""))
        XCTAssertTrue(http.requests.first?.url?.absoluteString.hasSuffix("?key=test-key") ?? false)
    }

    func testNoAnswerDoesNotVerify() async throws {
        let (verifier, _) = makeVerifier(status: 200, body: answer(text: "NO"))

        let verified = try await verifier.verify(taskTitle: "Dishes", photoJPEG: Data())

        XCTAssertFalse(verified)
    }

    func testErrorStatusWithMessageThrowsAPIError() async {
        let (verifier, _) = makeVerifier(status: 400, body: #"{"error":{"message":"bad key"}}"#)

        do {
            _ = try await verifier.verify(taskTitle: "Dishes", photoJPEG: Data())
            XCTFail("Expected apiError")
        } catch {
            XCTAssertEqual(error as? VerificationError, .apiError("bad key"))
        }
    }

    func testErrorStatusWithoutMessageThrowsInvalidResponse() async {
        let (verifier, _) = makeVerifier(status: 503, body: "")

        do {
            _ = try await verifier.verify(taskTitle: "Dishes", photoJPEG: Data())
            XCTFail("Expected invalidResponse")
        } catch {
            XCTAssertEqual(error as? VerificationError, .invalidResponse)
        }
    }

    func testSuccessWithoutCandidatesThrowsInvalidResponse() async {
        let (verifier, _) = makeVerifier(status: 200, body: #"{"candidates":[]}"#)

        do {
            _ = try await verifier.verify(taskTitle: "Dishes", photoJPEG: Data())
            XCTFail("Expected invalidResponse")
        } catch {
            XCTAssertEqual(error as? VerificationError, .invalidResponse)
        }
    }
}

final class UserDefaultsTaskStoreTests: XCTestCase {
    private var defaults: UserDefaults!
    private let suiteName = "UserDefaultsTaskStoreTests"

    override func setUp() {
        defaults = UserDefaults(suiteName: suiteName)
        defaults.removePersistentDomain(forName: suiteName)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
    }

    func testListsAreSavedUnderSeparateKeys() {
        let store = UserDefaultsTaskStore(defaults: defaults)
        let market = [makeTask(title: "A")]
        let mine = [makeTask(title: "B")]

        store.saveMarketplaceTasks(tasks: market)
        store.saveMyTasks(tasks: mine)

        XCTAssertEqual(store.loadMarketplaceTasks(), market)
        XCTAssertEqual(store.loadMyTasks(), mine)
        XCTAssertNotNil(defaults.data(forKey: "savedTasks"))
        XCTAssertNotNil(defaults.data(forKey: "myTasks"))
    }

    func testNothingSavedLoadsNil() {
        let store = UserDefaultsTaskStore(defaults: defaults)

        XCTAssertNil(store.loadMarketplaceTasks())
        XCTAssertNil(store.loadMyTasks())
    }
}

final class AmountInputFilterTests: XCTestCase {
    func testFilterIsIdempotent() {
        for text in ["1.2.3", "12.345", "a1b.2c", "..", "7"] {
            let once = Money.filterAmountInput(text: text)

            XCTAssertEqual(Money.filterAmountInput(text: once), once, "Not stable for \(text)")
        }
    }
}
