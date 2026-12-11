import SwiftUI

/// Task card with status tags, price badge and a live countdown.
struct TaskRow: View {
    let task: TaskItem

    private let refreshInterval: TimeInterval = 1

    var body: some View {
        TimelineView(.periodic(from: .now, by: refreshInterval)) { context in
            VStack(spacing: 0) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(task.title)
                            .font(.system(size: 18, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)
                            .lineLimit(2)
                        statusTags(now: context.date)
                    }
                    Spacer()
                    TaskPriceBadge(price: task.price)
                }
                .padding(15)

                Divider().background(.white.opacity(0.1))

                countdown(now: context.date)
            }
        }
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 24))
        .overlay(
            RoundedRectangle(cornerRadius: 24)
                .stroke(
                    LinearGradient(colors: [.white.opacity(0.3), .white.opacity(0.05)], startPoint: .topLeading, endPoint: .bottomTrailing),
                    lineWidth: 1
                )
        )
        .shadow(color: .black.opacity(0.2), radius: 10, x: 0, y: 5)
    }

    private func statusTags(now: Date) -> some View {
        HStack(spacing: 6) {
            if task.isExpired(at: now) && !task.isUserLastBidder {
                StatusTag(text: "Closed", foreground: .gray, background: .gray.opacity(0.2))
            } else {
                StatusTag(text: task.isExpired(at: now) ? "Won" : "Bid Open",
                          foreground: .green.opacity(0.8), background: .green.opacity(0.15))
            }

            if task.isUserLastBidder {
                Text("Highest Bidder")
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .foregroundStyle(.yellow)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 4)
                    .background(.yellow.opacity(0.2), in: RoundedRectangle(cornerRadius: 6))
                    .overlay(RoundedRectangle(cornerRadius: 6).stroke(.yellow.opacity(0.5), lineWidth: 1))
            }
        }
    }

    private func countdown(now: Date) -> some View {
        HStack {
            Label {
                Text(Countdown.text(from: now, to: task.dueDate))
                    .font(.system(size: 14, weight: .medium, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.9))
            } icon: {
                Image(systemName: "timer")
                    .foregroundStyle(.orange)
            }
            Spacer()
            Text("Ends \(task.dueDate.formatted(.dateTime.day().month()))")
                .font(.caption)
                .foregroundStyle(.white.opacity(0.5))
        }
        .padding(15)
        .background(.black.opacity(0.2))
    }
}

private struct StatusTag: View {
    let text: String
    let foreground: Color
    let background: Color

    var body: some View {
        Text(text)
            .font(.system(size: 12, weight: .medium, design: .rounded))
            .foregroundStyle(foreground)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(background, in: RoundedRectangle(cornerRadius: 6))
    }
}

/// Green "$9.45 (0.05 SOL)" badge.
struct TaskPriceBadge: View {
    let price: TaskPrice

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 3) {
            Text(price.usdAmount, format: .currency(code: "USD"))
                .font(.system(size: 16, weight: .heavy, design: .rounded))
                .foregroundStyle(.black)
            TaskPriceSOLText(price: price)
                .font(.system(size: 11, weight: .regular, design: .rounded))
                .foregroundStyle(.black.opacity(0.6))
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 12)
        .background(.green, in: RoundedRectangle(cornerRadius: 12))
        .shadow(color: .green.opacity(0.5), radius: 5, x: 0, y: 2)
    }
}

/// "(0.0159 SOL)" with the digit count the price kind calls for.
struct TaskPriceSOLText: View {
    let price: TaskPrice

    var body: some View {
        Text("(\(price.solAmount, format: .number.precision(.fractionLength(price.solFractionDigits))) SOL)")
    }
}
