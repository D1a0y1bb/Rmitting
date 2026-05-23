import AppKit
import SwiftUI

struct MainWindowLayoutPolicy {
    enum SidebarAction: Equatable {
        case keep
        case collapse
        case restore
    }

    var collapseWidth: CGFloat = 820
    var restoreWidth: CGFloat = 940

    func sidebarAction(
        windowWidth: CGFloat,
        sidebarCollapsed: Bool,
        autoCollapsedSidebar: Bool
    ) -> SidebarAction {
        guard windowWidth > 0 else {
            return .keep
        }

        if windowWidth <= collapseWidth, !sidebarCollapsed {
            return .collapse
        }

        if windowWidth >= restoreWidth, sidebarCollapsed, autoCollapsedSidebar {
            return .restore
        }

        return .keep
    }
}

struct WindowWidthObserver: NSViewRepresentable {
    let onChange: (CGFloat) -> Void

    func makeNSView(context: Context) -> WindowWidthObserverView {
        let view = WindowWidthObserverView()
        view.onChange = onChange
        return view
    }

    func updateNSView(_ nsView: WindowWidthObserverView, context: Context) {
        nsView.onChange = onChange
        nsView.publishWindowWidth()
    }
}

@MainActor
final class WindowWidthObserverView: NSView {
    var onChange: (CGFloat) -> Void = { _ in }

    private weak var observedWindow: NSWindow?
    private var lastPublishedWidth: CGFloat = 0
    private var pendingWidth: CGFloat?
    private var publishScheduled = false

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        observe(window)
        publishWindowWidth()
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    func publishWindowWidth() {
        guard let window else {
            return
        }

        let width = window.frame.width
        guard width > 0 else {
            return
        }

        pendingWidth = width
        guard !publishScheduled else {
            return
        }

        publishScheduled = true
        DispatchQueue.main.async { [weak self] in
            guard let self else {
                return
            }

            self.publishScheduled = false
            guard let width = self.pendingWidth else {
                return
            }
            self.pendingWidth = nil

            guard abs(width - self.lastPublishedWidth) >= 1 else {
                return
            }

            self.lastPublishedWidth = width
            self.onChange(width)
        }
    }

    private func observe(_ window: NSWindow?) {
        guard observedWindow !== window else {
            return
        }

        NotificationCenter.default.removeObserver(
            self,
            name: NSWindow.didResizeNotification,
            object: observedWindow
        )
        observedWindow = window

        guard let window else {
            return
        }

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(windowDidResize(_:)),
            name: NSWindow.didResizeNotification,
            object: window
        )
    }

    @objc
    private func windowDidResize(_ notification: Notification) {
        publishWindowWidth()
    }
}
