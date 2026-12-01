import SwiftUI

@main
struct HikariApp: App {
    @StateObject private var library = LibraryStore.shared
    @StateObject private var downloads = DownloadManager.shared

    var body: some Scene {
        WindowGroup {
            RootTabView()
                .environmentObject(library)
                .environmentObject(downloads)
                .preferredColorScheme(.dark)
                .task {
                    await library.autoSyncRepositoriesOnLaunch()
                }
        }
    }
}
