import SwiftUI

/// Empty space at the end of a scroll view so the last item clears the tab bar.
struct TabBarSpacer: View {
    private let height: CGFloat = 80

    var body: some View {
        Color.clear.frame(height: height)
    }
}
