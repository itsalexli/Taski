import SwiftUI

/// Caption over a large title, with optional trailing controls. Shared by the tab screens.
struct ScreenHeader<Trailing: View>: View {
    let caption: String
    let title: String
    let trailing: Trailing

    init(caption: String, title: String, @ViewBuilder trailing: () -> Trailing) {
        self.caption = caption
        self.title = title
        self.trailing = trailing()
    }

    var body: some View {
        HStack {
            VStack(alignment: .leading) {
                Text(caption)
                    .font(.system(size: 14, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.7))
                Text(title)
                    .font(.system(size: 28, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
            }
            Spacer()
            trailing
        }
        .padding(.horizontal, 25)
        .padding(.top, 10)
        .padding(.bottom, 20)
    }
}

extension ScreenHeader where Trailing == EmptyView {
    init(caption: String, title: String) {
        self.init(caption: caption, title: title) { EmptyView() }
    }
}
