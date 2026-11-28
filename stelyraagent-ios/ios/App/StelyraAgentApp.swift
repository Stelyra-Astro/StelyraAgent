import SwiftUI

@main
struct StelyraAgentApp: App {
    @StateObject private var model = StelyraAgentLocalModel()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(model)
                .environment(\.locale, Locale(identifier: "en"))
                .preferredColorScheme(model.appearance.colorScheme)
        }
    }
}
