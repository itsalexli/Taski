import SwiftUI

/// "$189.00 (1.00 SOL)": a SOL amount with its USD value first.
struct SolBalanceText: View {
    let sol: Decimal

    var body: some View {
        Text("\(Money.usd(sol: sol).formatted(.usd)) (\(sol.formatted(.sol(fractionDigits: 2))) SOL)")
            .monospacedDigit()
    }
}
