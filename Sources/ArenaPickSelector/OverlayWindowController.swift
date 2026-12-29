import AppKit
import Combine
import SwiftUI

@MainActor
final class OverlayWindowController: ObservableObject {
    private var panel: NSPanel?
    private var livePanel: NSPanel?
    private var frameSubscription: AnyCancellable?

    func showLive(service: LiveArenaService) {
        let target: NSPanel
        if let livePanel {
            target = livePanel
        } else {
            let created = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 350, height: 280),
                                  styleMask: [.borderless, .nonactivatingPanel],
                                  backing: .buffered, defer: false)
            created.isFloatingPanel = true
            created.level = .floating
            created.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            created.isOpaque = false
            created.backgroundColor = .clear
            created.hasShadow = false
            created.ignoresMouseEvents = true
            created.contentView = NSHostingView(rootView: LiveArenaOverlay(service: service))
            livePanel = created
            target = created
            frameSubscription = service.$gameFrame.removeDuplicates().sink { [weak created] frame in
                guard let frame, let created, let screen = NSScreen.screens.first else { return }
                created.setFrame(NSRect(x: frame.minX, y: screen.frame.maxY - frame.maxY,
                                        width: frame.width, height: frame.height), display: true)
            }
        }
        if let frame = service.gameFrame, let screen = NSScreen.screens.first {
            target.setFrame(NSRect(x: frame.minX, y: screen.frame.maxY - frame.maxY,
                                   width: frame.width, height: frame.height), display: true)
        } else if let screen = NSScreen.main {
            target.setFrameTopLeftPoint(NSPoint(x: screen.visibleFrame.maxX - 365,
                                               y: screen.visibleFrame.maxY - 30))
        }
        target.orderFrontRegardless()
    }

    func show(model: PickerModel) {
        let targetPanel: NSPanel
        if let panel {
            targetPanel = panel
        } else {
            let created = NSPanel(
                contentRect: NSRect(x: 0, y: 0, width: 360, height: 300),
                styleMask: [.titled, .closable, .nonactivatingPanel],
                backing: .buffered,
                defer: false
            )
            created.title = "Arena Pick Selector"
            created.titleVisibility = .hidden
            created.titlebarAppearsTransparent = true
            created.isFloatingPanel = true
            created.level = .floating
            created.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            created.isMovableByWindowBackground = true
            created.contentView = NSHostingView(rootView: OverlayView(model: model))
            self.panel = created
            targetPanel = created
        }

        targetPanel.center()
        targetPanel.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }
}
