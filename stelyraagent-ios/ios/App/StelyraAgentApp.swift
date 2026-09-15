import SwiftUI

@main
struct StelyraAgentApp: App {
    @StateObject private var model = StelyraAgentLocalModel()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(model)
                .preferredColorScheme(model.appearance.colorScheme)
        }
    }
}
