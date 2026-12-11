import SwiftUI

/// "$189.00 (1.00 SOL)": a SOL amount with its USD value first.
struct SolBalanceText: View {
    let sol: Decimal

    var body: some View {
        Text("\(Money.usd(sol: sol), format: .currency(code: "USD")) (\(sol, format: .number.precision(.fractionLength(2))) SOL)")
            .monospacedDigit()
    }
}
