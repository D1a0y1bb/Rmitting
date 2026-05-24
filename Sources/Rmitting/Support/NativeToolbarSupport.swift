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
    private static let searchMaxWidthConstraintIdentifier = "RmittingToolbarSearchMaxWidth"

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
        let searchWidth = Self.searchToolbarPreferredWidth(for: windowWidth)

        for item in toolbar.items {
            if let searchItem = item as? NSSearchToolbarItem {
                searchItem.preferredWidthForSearchField = searchWidth
                searchItem.visibilityPriority = .low
                configureSearchField(searchItem.searchField, maximumWidth: searchWidth)
                continue
            }

            if let searchField = item.view as? NSSearchField {
                item.visibilityPriority = .low
                configureSearchField(searchField, maximumWidth: searchWidth)
            }
        }
    }

    private func configureSearchField(_ searchField: NSSearchField, maximumWidth: CGFloat) {
        searchField.translatesAutoresizingMaskIntoConstraints = false

        if let constraint = searchField.constraints.first(where: {
            $0.identifier == Self.searchMaxWidthConstraintIdentifier
        }) {
            constraint.constant = maximumWidth
            return
        }

        let constraint = searchField.widthAnchor.constraint(lessThanOrEqualToConstant: maximumWidth)
        constraint.identifier = Self.searchMaxWidthConstraintIdentifier
        constraint.priority = .defaultHigh
        constraint.isActive = true
    }

    private static func searchToolbarPreferredWidth(for windowWidth: CGFloat) -> CGFloat {
        let width = windowWidth > 0 ? windowWidth : 980
        return min(360, max(260, width * 0.28))
    }

    @objc
    private func windowDidResize(_ notification: Notification) {
        configureToolbarOnNextRunLoop()
    }
}
