import SwiftUI

@main
struct ZCHMusicApp: App {
    @StateObject private var store = PlayerStore()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(store)
                .onPlayPauseCommand {
                    store.toggle()
                }
        }
    }
}
