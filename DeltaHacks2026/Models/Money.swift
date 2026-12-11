import Foundation

/// Conversions between USD, SOL and lamports. All money math uses `Decimal`.
enum Money {
    /// Fixed demo exchange rate. The app never fetched a live price.
    static let solPriceUSD: Decimal = 189
    static let lamportsPerSOL: Decimal = 1_000_000_000

    static func sol(usd: Decimal) -> Decimal {
        usd / solPriceUSD
    }

    static func usd(sol: Decimal) -> Decimal {
        sol * solPriceUSD
    }

    static func sol(lamports: UInt64) -> Decimal {
        Decimal(lamports) / lamportsPerSOL
    }

    /// Rounds down to a whole lamport, matching the old `UInt64(double)` truncation.
    static func lamports(sol: Decimal) -> UInt64 {
        guard sol > 0 else { return 0 }
        var exact = sol * lamportsPerSOL
        var rounded = Decimal()
        NSDecimalRound(&rounded, &exact, 0, .down)
        return NSDecimalNumber(decimal: rounded).uint64Value
    }

    /// Parses a plain decimal string such as `"12"`, `"12."`, `".5"` or `"12.50"`.
    /// Returns nil for anything else (empty, letters, two dots).
    static func parse(text: String) -> Decimal? {
        guard text.wholeMatch(of: /\d+\.?\d*|\.\d+/) != nil else { return nil }
        return Decimal(string: text, locale: Locale(identifier: "en_US_POSIX"))
    }

    /// Keeps digits and one dot, with at most two digits after the dot. Anything from a
    /// second dot on is dropped. Idempotent, so it is safe to run on every change.
    static func filterAmountInput(text: String) -> String {
        let filtered = text.filter { "0123456789.".contains($0) }
        let parts = filtered.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count > 1 else { return filtered }
        return parts[0] + "." + parts[1].prefix(maxFractionDigits)
    }

    private static let maxFractionDigits = 2
}

// SwiftUI's Text(_:format:) swaps in the environment locale, so views format these to a
// String first. That keeps "$1,234.56" and "0.05" in every region, as the app always did.

extension FormatStyle where Self == Decimal.FormatStyle.Currency {
    static var usd: Decimal.FormatStyle.Currency {
        .currency(code: "USD").locale(Locale(identifier: "en_US"))
    }
}

extension FormatStyle where Self == Decimal.FormatStyle {
    /// SOL amounts with a fixed digit count and a "." decimal separator.
    static func sol(fractionDigits: Int) -> Decimal.FormatStyle {
        .number.precision(.fractionLength(fractionDigits)).locale(Locale(identifier: "en_US"))
    }
}

extension Decimal {
    /// Exactly `units` × 10^-`scale`, e.g. `Decimal(units: 5, scale: 2)` is 0.05.
    /// Float literals are converted through `Double` and are not guaranteed exact.
    init(units: Int, scale: Int) {
        self.init(sign: units < 0 ? .minus : .plus, exponent: -scale, significand: Decimal(abs(units)))
    }
}
