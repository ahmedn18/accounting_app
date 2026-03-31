import SwiftUI

@main
struct AccountingApp: App {
    @State private var appState = AppState()

    var body: some Scene {
        WindowGroup {
            HomeView(appState: appState)
        }
    }
}
