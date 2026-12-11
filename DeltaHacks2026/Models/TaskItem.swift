import Foundation

/// A task's price, either set in USD (by a bid or a new task) or in SOL (demo seed data).
/// Stored as the original strings `"$3.00"` / `"0.05 SOL"` so saved data still loads.
enum TaskPrice: Equatable {
    case usd(Decimal)
    case sol(Decimal)

    var usdAmount: Decimal {
        switch self {
        case .usd(let amount): return amount
        case .sol(let amount): return Money.usd(sol: amount)
        }
    }

    var solAmount: Decimal {
        switch self {
        case .usd(let amount): return Money.sol(usd: amount)
        case .sol(let amount): return amount
        }
    }

    /// SOL-priced tasks show 2 SOL digits, USD-priced tasks show 4 (the converted value is small).
    var solFractionDigits: Int {
        switch self {
        case .usd: return 4
        case .sol: return 2
        }
    }

    var storedText: String {
        switch self {
        case .usd(let amount):
            let formatted = amount.formatted(.number.precision(.fractionLength(2)).grouping(.never).locale(Self.posix))
            return "$" + formatted
        case .sol(let amount):
            return "\(amount) SOL"
        }
    }

    init?(storedText: String) {
        if storedText.hasSuffix("SOL") {
            let number = storedText.replacingOccurrences(of: "SOL", with: "").trimmingCharacters(in: .whitespaces)
            guard let amount = Money.parse(text: number) else { return nil }
            self = .sol(amount)
        } else {
            let number = storedText.replacingOccurrences(of: "$", with: "").trimmingCharacters(in: .whitespaces)
            guard let amount = Money.parse(text: number) else { return nil }
            self = .usd(amount)
        }
    }

    private static let posix = Locale(identifier: "en_US_POSIX")
}

extension TaskPrice: Codable {
    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let text = try container.decode(String.self)
        guard let price = TaskPrice(storedText: text) else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Unreadable price \(text)")
        }
        self = price
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(storedText)
    }
}

struct TaskItem: Identifiable, Codable, Equatable {
    let id: UUID
    let title: String
    var price: TaskPrice
    let biddingDate: Date
    let dueDate: Date
    var isUserLastBidder: Bool
    let onChainTaskID: UInt64?

    init(id: UUID = UUID(), title: String, price: TaskPrice, biddingDate: Date = Date(), dueDate: Date,
         isUserLastBidder: Bool = false, onChainTaskID: UInt64? = nil) {
        self.id = id
        self.title = title
        self.price = price
        self.biddingDate = biddingDate
        self.dueDate = dueDate
        self.isUserLastBidder = isUserLastBidder
        self.onChainTaskID = onChainTaskID
    }

    /// Older saves have no `isUserLastBidder`, so it defaults to false.
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        title = try container.decode(String.self, forKey: .title)
        price = try container.decode(TaskPrice.self, forKey: .price)
        biddingDate = try container.decode(Date.self, forKey: .biddingDate)
        dueDate = try container.decode(Date.self, forKey: .dueDate)
        isUserLastBidder = try container.decodeIfPresent(Bool.self, forKey: .isUserLastBidder) ?? false
        onChainTaskID = try container.decodeIfPresent(UInt64.self, forKey: .onChainTaskID)
    }

    private enum CodingKeys: String, CodingKey {
        case id, title, price, biddingDate, dueDate, isUserLastBidder
        case onChainTaskID = "onChainTaskId"
    }

    func isExpired(at date: Date) -> Bool {
        dueDate < date
    }
}

enum AppConfig {
    /// The app only knows one team; every vault call uses it.
    static let teamID: UInt64 = 1
}
