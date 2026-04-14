import SwiftUI

@main
struct AccountingApp: App {
    @StateObject private var appState = AppState()

    var body: some Scene {
        WindowGroup {
            HomeView(appState: appState)
        }
    }
}
