import AppKit
import SwiftUI

struct MainWindowLayoutPolicy {
    enum SidebarAction: Equatable {
        case keep
        case collapse
        case restore
    }

    var collapseWidth: CGFloat = 680
    var restoreWidth: CGFloat = 720

    func sidebarAction(
        windowWidth: CGFloat,
        sidebarCollapsed: Bool,
        autoCollapsedSidebar: Bool,
        manuallyExpandedSidebarInCompactWidth: Bool = false
    ) -> SidebarAction {
        guard windowWidth > 0 else {
            return .keep
        }

        if manuallyExpandedSidebarInCompactWidth, windowWidth < restoreWidth {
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
    let onChange: (CGFloat, Bool) -> Void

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
    var onChange: (CGFloat, Bool) -> Void = { _, _ in }

    private weak var observedWindow: NSWindow?
    private var lastPublishedWidth: CGFloat = 0
    private var pendingWidth: CGFloat?
    private var pendingLiveResize = false
    private var pendingForcePublish = false
    private var publishScheduled = false

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        observe(window)
        publishWindowWidth()
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    func publishWindowWidth(force: Bool = false) {
        guard let window else {
            return
        }

        let width = window.frame.width
        guard width > 0 else {
            return
        }

        pendingWidth = width
        pendingLiveResize = window.inLiveResize
        pendingForcePublish = pendingForcePublish || force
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
            let isLiveResize = self.pendingLiveResize
            let forcePublish = self.pendingForcePublish
            self.pendingWidth = nil
            self.pendingLiveResize = false
            self.pendingForcePublish = false

            guard forcePublish || abs(width - self.lastPublishedWidth) >= 1 else {
                return
            }

            self.lastPublishedWidth = width
            self.onChange(width, isLiveResize)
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
        NotificationCenter.default.removeObserver(
            self,
            name: NSWindow.didEndLiveResizeNotification,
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
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(windowDidEndLiveResize(_:)),
            name: NSWindow.didEndLiveResizeNotification,
            object: window
        )
    }

    @objc
    private func windowDidResize(_ notification: Notification) {
        publishWindowWidth()
    }

    @objc
    private func windowDidEndLiveResize(_ notification: Notification) {
        publishWindowWidth(force: true)
    }
}
