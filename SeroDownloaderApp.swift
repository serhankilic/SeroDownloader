import SwiftUI

@main
struct SeroDownloaderApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
                .frame(minWidth: 520, minHeight: 600)
        }
        .windowResizability(.contentMinSize)
        .defaultSize(width: 520, height: 600)
        .windowStyle(.hiddenTitleBar)
        .windowToolbarStyle(.unified)
    }
}
