import SwiftUI

@main
struct ArenaPickSelectorApp: App {
    @StateObject private var overlay = OverlayWindowController()
    @StateObject private var live = LiveArenaService()

    var body: some Scene {
        WindowGroup {
            LiveArenaWindow(service: live, overlay: overlay)
                .frame(minWidth: 640, minHeight: 700)
        }
        .windowResizability(.contentSize)
    }
}
