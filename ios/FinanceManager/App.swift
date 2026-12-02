import SwiftUI

@main
struct FinanceManagerApp: App {
    @State private var model = AppModel()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            Group {
                if model.isSignedIn {
                    RootTabs()
                } else {
                    LoginView()
                }
            }
            .environment(model)
            .environment(\.locale, Locale(identifier: "de_DE"))
            .tint(Theme.accent)
            .onChange(of: scenePhase, initial: true) {
                if scenePhase == .active { Task { await model.refresh() } }
            }
        }
    }
}
