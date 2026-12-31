import SwiftUI

/// Tracks whether the dashboard window is really visible (open and not fully covered), and shows
/// the Dock icon only while it is open. Lives in a @StateObject, so it survives SwiftUI view swaps.
final class WindowState: ObservableObject {
    @Published var visible = true
    private weak var window: NSWindow?
    private var observers: [NSObjectProtocol] = []

    func attach(_ window: NSWindow) {
        guard window !== self.window else { return }
        observers.forEach(NotificationCenter.default.removeObserver)
        observers = []
        self.window = window

        let nc = NotificationCenter.default
        for name in [NSWindow.didChangeOcclusionStateNotification, NSWindow.didBecomeKeyNotification,
                     NSWindow.didBecomeMainNotification, NSWindow.didDeminiaturizeNotification] {
            observers.append(nc.addObserver(forName: name, object: window, queue: .main) { [weak self] _ in
                self?.refresh()
            })
        }
        observers.append(nc.addObserver(forName: NSWindow.willCloseNotification, object: window,
                                        queue: .main) { [weak self] _ in
            NSApp.setActivationPolicy(.accessory)
            self?.visible = false
        })
        refresh()
    }

    private func refresh() {
        #if !RENDER // there the window is never on screen
        guard let window else { return }
        let nowVisible = window.isVisible && (window.isKeyWindow || window.occlusionState.contains(.visible))
        if nowVisible, NSApp.activationPolicy() != .regular {
            NSApp.setActivationPolicy(.regular)
        }
        if nowVisible != visible { visible = nowVisible }
        #endif
    }

    deinit {
        observers.forEach(NotificationCenter.default.removeObserver)
    }
}

/// Hands over the NSWindow that hosts the dashboard.
struct WindowAccessor: NSViewRepresentable {
    let onWindow: (NSWindow) -> Void

    func makeNSView(context: Context) -> AccessorView {
        let view = AccessorView()
        view.onWindow = onWindow
        return view
    }

    func updateNSView(_ nsView: AccessorView, context: Context) {}

    final class AccessorView: NSView {
        var onWindow: ((NSWindow) -> Void)?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard let window else { return }
            DispatchQueue.main.async { [weak self] in self?.onWindow?(window) }
        }
    }
}
