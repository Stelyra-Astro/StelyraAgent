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
        LinearGradient(
            colors: [
                Color(red: 0.027, green: 0.031, blue: 0.055),
                Color(red: 0.018, green: 0.022, blue: 0.039),
                Color(red: 0.012, green: 0.014, blue: 0.024),
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
        .ignoresSafeArea()
    }
}
