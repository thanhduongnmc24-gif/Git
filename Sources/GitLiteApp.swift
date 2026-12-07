import SwiftUI

@main
struct GitLiteApp: App {
    @StateObject private var appState = AppState()
    @StateObject private var releaseMonitor = ReleaseMonitorService()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(appState)
                .environmentObject(releaseMonitor)
                .onAppear {
                    releaseMonitor.requestPermissionIfNeeded()
                }
                .onOpenURL { url in
                    appState.handleIncomingURL(url)
                }
                .onChange(of: scenePhase) { newPhase in
                    if newPhase == .active {
                        releaseMonitor.checkAllWatchedOnForeground(client: appState.apiClient)
                    }
                }
        }
    }
}
