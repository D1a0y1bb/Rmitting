import AppKit
import SwiftUI

struct ToolbarCustomizationDisabler: NSViewRepresentable {
    func makeNSView(context: Context) -> ToolbarCustomizationView {
        ToolbarCustomizationView()
    }

    func updateNSView(_ nsView: ToolbarCustomizationView, context: Context) {
        nsView.configureToolbar()
        nsView.configureToolbarOnNextRunLoop()
    }
}

@MainActor
final class ToolbarCustomizationView: NSView {
    private static let searchWidthConstraintIdentifier = "RmittingToolbarSearchWidth"

    private weak var observedWindow: NSWindow?

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        observe(window)
        configureToolbar()
        configureToolbarOnNextRunLoop()
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    func configureToolbar() {
        guard let window,
              let toolbar = window.toolbar else { return }

        toolbar.allowsUserCustomization = false
        toolbar.autosavesConfiguration = false
        configureSearchItems(in: toolbar, windowWidth: window.frame.width)
    }

    func configureToolbarOnNextRunLoop() {
        DispatchQueue.main.async { [weak self] in
            self?.configureToolbar()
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

    private func configureSearchItems(in toolbar: NSToolbar, windowWidth: CGFloat) {
        let searchWidth = Self.searchToolbarWidth(for: windowWidth)

        for item in toolbar.items {
            if let searchItem = item as? NSSearchToolbarItem {
                configureSearchField(searchItem.searchField, width: searchWidth)
                continue
            }

            if let searchField = item.view as? NSSearchField {
                configureSearchField(searchField, width: searchWidth)
            }
        }
    }

    private func configureSearchField(_ searchField: NSSearchField, width: CGFloat) {
        searchField.translatesAutoresizingMaskIntoConstraints = false

        if let constraint = searchField.constraints.first(where: {
            $0.identifier == Self.searchWidthConstraintIdentifier
        }) {
            constraint.constant = width
            return
        }

        let constraint = searchField.widthAnchor.constraint(equalToConstant: width)
        constraint.identifier = Self.searchWidthConstraintIdentifier
        constraint.priority = .defaultHigh
        constraint.isActive = true
    }

    private static func searchToolbarWidth(for windowWidth: CGFloat) -> CGFloat {
        let width = windowWidth > 0 ? windowWidth : 980
        return min(360, max(180, width * 0.32 - 40))
    }

    @objc
    private func windowDidResize(_ notification: Notification) {
        configureToolbarOnNextRunLoop()
    }
}
