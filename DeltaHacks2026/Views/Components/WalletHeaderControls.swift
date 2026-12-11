import SwiftUI

/// Wallet balance pill. Tapping it runs `onTap` when one is given.
struct WalletBadge: View {
    let sol: Decimal
    var onTap: (() -> Void)?

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "wallet.pass.fill")
                .foregroundStyle(.green)
                .font(.caption)
            SolBalanceText(sol: sol)
                .font(.system(size: 10, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
        }
        .padding(.vertical, 6)
        .padding(.horizontal, 10)
        .background(.ultraThinMaterial, in: Capsule())
        .overlay(Capsule().stroke(.green.opacity(0.3), lineWidth: 1))
        .onTapGesture { onTap?() }
    }
}

struct RefreshButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "arrow.clockwise")
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(.white.opacity(0.8))
                .padding(8)
                .background(.ultraThinMaterial, in: Circle())
                .overlay(Circle().stroke(.white.opacity(0.1), lineWidth: 1))
        }
    }
}

/// Dims the screen with a spinner while a blockchain action runs.
struct ProcessingOverlay: View {
    let message: String

    var body: some View {
        ZStack {
            Color.black.opacity(0.4).ignoresSafeArea()
            VStack(spacing: 16) {
                ProgressView()
                    .scaleEffect(1.5)
                    .tint(.white)
                Text(message)
                    .font(.headline)
                    .foregroundStyle(.white)
            }
            .padding(30)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 20))
        }
        .zIndex(1)
    }
}
