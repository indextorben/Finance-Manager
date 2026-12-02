import SwiftUI

@main
struct FinanceManagerApp: App {
    @State private var model = AppModel()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            Group {
                if model.isSignedIn {
                    TabView {
                        EntryView()
                            .tabItem { Label("Erfassen", systemImage: "plus.circle.fill") }
                        HistoryView()
                            .tabItem { Label("Verlauf", systemImage: "list.bullet") }
                            .badge(model.outbox.count)
                    }
                } else {
                    LoginView()
                }
            }
            .environment(model)
            .environment(\.locale, Locale(identifier: "de_DE"))
            .tint(.teal)
            .onChange(of: scenePhase, initial: true) {
                if scenePhase == .active { Task { await model.refresh() } }
            }
        }
    }
}
