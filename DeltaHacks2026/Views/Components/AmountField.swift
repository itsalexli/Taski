import SwiftUI

/// "$" followed by a decimal-pad text field, used for bids and new task prices.
struct AmountField: View {
    @Binding var text: String
    let fontSize: CGFloat

    var body: some View {
        HStack(spacing: 4) {
            Text("$")
                .font(.system(size: fontSize, weight: .bold, design: .rounded))
                .foregroundStyle(.white.opacity(0.8))
            TextField("0.00", text: $text)
                .keyboardType(.decimalPad)
                .font(.system(size: fontSize, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
        }
    }
}
