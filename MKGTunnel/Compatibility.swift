import SwiftUI

/// iOS 15-compatible replacement for SwiftUI's iOS 16 `NavigationStack`.
/// Keeps stack navigation on both iPhone and iPad.
struct AppNavigationStack<Content: View>: View {
    private let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        NavigationView {
            content
        }
        .navigationViewStyle(StackNavigationViewStyle())
    }
}

/// iOS 15-compatible label/value row (SwiftUI `LabeledContent` is iOS 16+).
struct MKGLabeledContent: View {
    let title: String
    let value: String

    init(_ title: String, value: String) {
        self.title = title
        self.value = value
    }

    var body: some View {
        HStack(spacing: 10) {
            Text(title)
            Spacer(minLength: 8)
            Text(value)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.trailing)
        }
    }
}

extension View {
    /// SwiftUI `scrollContentBackground(.hidden)` is iOS 16+; no-op on iOS 15.
    @ViewBuilder
    func mkgScrollContentBackgroundHidden() -> some View {
        if #available(iOS 16.0, *) {
            self.scrollContentBackground(.hidden)
        } else {
            self
        }
    }
}
