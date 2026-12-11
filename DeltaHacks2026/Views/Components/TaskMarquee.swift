import SwiftUI

/// Endless horizontal scroll of task cards for the home screen preview.
struct TaskMarquee: View {
    let tasks: [TaskItem]
    @State private var offset: CGFloat = 0

    private let cardWidth: CGFloat = 170
    private let spacing: CGFloat = 18
    /// Enough copies that the strip never runs out while it scrolls one set width.
    private let copies = 10
    private let secondsPerCard = 3.0

    private var singleSetWidth: CGFloat {
        CGFloat(tasks.count) * (cardWidth + spacing)
    }

    var body: some View {
        // The strip is thousands of points wide. GeometryReader takes only the space it is
        // offered, so the strip cannot widen the screen around it.
        GeometryReader { _ in
            HStack(spacing: spacing) {
                ForEach(0..<copies, id: \.self) { _ in
                    ForEach(tasks) { task in
                        TaskPreviewCard(task: task)
                            .frame(width: cardWidth)
                    }
                }
            }
            .offset(x: offset)
        }
        .onAppear {
            withAnimation(.linear(duration: Double(tasks.count) * secondsPerCard).repeatForever(autoreverses: false)) {
                offset = -singleSetWidth
            }
        }
    }
}

private struct TaskPreviewCard: View {
    let task: TaskItem

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(task.title)
                .font(.system(size: 15, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)

            Text(task.price.storedText)
                .font(.system(size: 14, weight: .heavy, design: .rounded))
                .foregroundStyle(.green)

            Spacer()
        }
        .padding(16)
        .frame(height: 120)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(.white.opacity(0.1), lineWidth: 1))
        .compositingGroup()
    }
}
