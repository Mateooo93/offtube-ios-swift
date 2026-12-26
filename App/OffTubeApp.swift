import SwiftUI

@main
struct OffTubeApp: App {
    @StateObject private var store = VaultStore()
    @StateObject private var player = PlayerManager()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(store)
                .environmentObject(player)
                .onAppear {
                    store.attach(player: player)
                    player.attach(store: store)
                    store.start()
                }
                .onChange(of: scenePhase) { phase in
                    if phase == .background || phase == .inactive {
                        player.saveProgress(force: true)
                    }
                }
        }
    }
}
