import SwiftUI

struct RootView: View {
    @EnvironmentObject private var model: StelyraAgentLocalModel

    var body: some View {
        StelyraAgentChatView()
            .dynamicTypeSize(model.fontSize.dynamicTypeSize)
    }
}

struct ScreenBackground: View {
    var body: some View {
        AppTheme.background.ignoresSafeArea()
    }
}
