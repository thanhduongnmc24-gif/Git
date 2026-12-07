import SwiftUI

@main
struct ChromeDeskApp: App {
    @StateObject private var viewModel = BrowserViewModel()

    var body: some Scene {
        WindowGroup {
            BrowserRootView(viewModel: viewModel)
        }
    }
}
