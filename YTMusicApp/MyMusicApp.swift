import SwiftUI

@main
@MainActor
struct MyMusicApp: App {
    @StateObject private var library: Library
    @StateObject private var player: Player
    @StateObject private var downloader: Downloader

    init() {
        let library = Library()
        _library = StateObject(wrappedValue: library)
        _player = StateObject(wrappedValue: Player())
        _downloader = StateObject(wrappedValue: Downloader(library: library))
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(library)
                .environmentObject(player)
                .environmentObject(downloader)
        }
    }
}
