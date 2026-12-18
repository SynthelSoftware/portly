import SwiftUI

/// The menu bar panel sizes itself to its content, and a bare ScrollView has no useful ideal height there.
/// This one reports its content height and only scrolls past the cap.
struct CappedScrollView<Content: View>: View {
    var maxHeight: CGFloat = 360
    @ViewBuilder let content: Content
    @State private var height: CGFloat = 0

    var body: some View {
        ScrollView {
            content
                .background {
                    GeometryReader { proxy in
                        Color.clear.preference(key: HeightKey.self, value: proxy.size.height)
                    }
                }
        }
        .frame(height: min(max(height, 1), maxHeight))
        .onPreferenceChange(HeightKey.self) { height = $0 }
    }
}

private struct HeightKey: PreferenceKey {
    static var defaultValue: CGFloat = 0

    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}
