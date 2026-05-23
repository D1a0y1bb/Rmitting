import AppKit
import SwiftUI

struct WindowHost: NSViewRepresentable {
    var isPinned: Bool
    var savedFrame: WindowFrame?
    var onFrameChange: (WindowFrame) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(
            isPinned: isPinned,
            savedFrame: savedFrame,
            onFrameChange: onFrameChange
        )
    }

    func makeNSView(context: Context) -> NSView {
        let view = NSView(frame: .zero)
        DispatchQueue.main.async {
            context.coordinator.attach(to: view.window)
        }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        context.coordinator.isPinned = isPinned
        context.coordinator.savedFrame = savedFrame
        context.coordinator.onFrameChange = onFrameChange

        DispatchQueue.main.async {
            context.coordinator.attach(to: nsView.window)
            context.coordinator.applyWindowState()
        }
    }

    @MainActor
    final class Coordinator: NSObject, NSWindowDelegate {
        var isPinned: Bool
        var savedFrame: WindowFrame?
        var onFrameChange: (WindowFrame) -> Void

        private weak var window: NSWindow?
        private var didRestoreFrame = false
        private var isRestoringFrame = false
        private var lastReportedFrame: WindowFrame?
        private var chromeRefreshTask: Task<Void, Never>?
        private let minimumSize = NSSize(width: 720, height: 520)
        private let frameSaveDelay: TimeInterval = 0.25

        init(
            isPinned: Bool,
            savedFrame: WindowFrame?,
            onFrameChange: @escaping (WindowFrame) -> Void
        ) {
            self.isPinned = isPinned
            self.savedFrame = savedFrame
            self.onFrameChange = onFrameChange
        }

        deinit {
            chromeRefreshTask?.cancel()
            NSObject.cancelPreviousPerformRequests(withTarget: self)
        }

        func attach(to window: NSWindow?) {
            guard let window else { return }

            if self.window !== window {
                self.window = window
                window.delegate = self
                window.identifier = NSUserInterfaceItemIdentifier(AppIdentity.windowIdentifier)
                window.isReleasedWhenClosed = false
                window.tabbingMode = .disallowed
                window.minSize = minimumSize
                window.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
            }

            applyWindowChrome()
            scheduleWindowChromeRefresh()
            restoreFrameIfNeeded()
            applyWindowState()
        }

        private func applyWindowChrome() {
            guard let window else { return }

            window.title = AppIdentity.displayName
            window.titleVisibility = .visible
            window.titlebarSeparatorStyle = .none
            window.toolbarStyle = .automatic
        }

        private func scheduleWindowChromeRefresh() {
            chromeRefreshTask?.cancel()
            chromeRefreshTask = Task { @MainActor [weak self] in
                for delay in [80_000_000, 260_000_000, 700_000_000] {
                    try? await Task.sleep(nanoseconds: UInt64(delay))
                    guard !Task.isCancelled else { return }
                    self?.applyWindowChrome()
                }
            }
        }

        func applyWindowState() {
            guard let window else { return }

            let targetLevel: NSWindow.Level = isPinned ? .floating : .normal
            if window.level != targetLevel {
                window.level = targetLevel
            }

            var behavior = window.collectionBehavior
            behavior.remove(.canJoinAllSpaces)
            behavior.remove(.stationary)
            if window.collectionBehavior != behavior {
                window.collectionBehavior = behavior
            }
        }

        func windowDidMove(_ notification: Notification) {
            guard window?.inLiveResize == false else { return }
            scheduleFrameSave()
        }

        func windowDidResize(_ notification: Notification) {
            guard window?.inLiveResize == false else { return }
            scheduleFrameSave()
        }

        func windowDidEndLiveResize(_ notification: Notification) {
            saveFrameImmediately()
        }

        func windowWillClose(_ notification: Notification) {
            saveFrameImmediately()
        }

        private func restoreFrameIfNeeded() {
            guard !didRestoreFrame,
                  let window,
                  let savedFrame else { return }

            let rect = NSRect(
                x: savedFrame.x,
                y: savedFrame.y,
                width: max(savedFrame.width, minimumSize.width),
                height: max(savedFrame.height, minimumSize.height)
            )

            let restoredRect = frameFittingVisibleScreen(rect)
            isRestoringFrame = true
            window.setFrame(restoredRect, display: true)
            isRestoringFrame = false
            didRestoreFrame = true

            if restoredRect.isApproximatelyEqual(to: rect) {
                lastReportedFrame = windowFrame(from: window.frame)
            } else {
                saveFrameImmediately(force: true)
            }
        }

        private func scheduleFrameSave() {
            guard !isRestoringFrame else { return }

            NSObject.cancelPreviousPerformRequests(
                withTarget: self,
                selector: #selector(flushScheduledFrameSave),
                object: nil
            )
            perform(#selector(flushScheduledFrameSave), with: nil, afterDelay: frameSaveDelay)
        }

        private func saveFrameImmediately(force: Bool = false) {
            guard !isRestoringFrame else { return }

            NSObject.cancelPreviousPerformRequests(
                withTarget: self,
                selector: #selector(flushScheduledFrameSave),
                object: nil
            )
            emitFrameChangeIfNeeded(force: force)
        }

        @objc private func flushScheduledFrameSave() {
            emitFrameChangeIfNeeded()
        }

        private func emitFrameChangeIfNeeded(force: Bool = false) {
            guard let window else { return }

            let frame = windowFrame(from: window.frame)
            guard force || lastReportedFrame?.isApproximatelyEqual(to: frame) != true else {
                return
            }

            lastReportedFrame = frame
            onFrameChange(frame)
        }

        private func windowFrame(from rect: NSRect) -> WindowFrame {
            WindowFrame(
                x: rect.origin.x,
                y: rect.origin.y,
                width: rect.size.width,
                height: rect.size.height
            )
        }

        private func frameFittingVisibleScreen(_ frame: NSRect) -> NSRect {
            guard let visibleFrame = bestVisibleFrame(for: frame) else {
                return frame
            }

            let width = min(
                max(frame.width, minimumSize.width),
                max(visibleFrame.width, minimumSize.width)
            )
            let height = min(
                max(frame.height, minimumSize.height),
                max(visibleFrame.height, minimumSize.height)
            )
            let x = clampedOrigin(
                frame.minX,
                length: width,
                visibleMin: visibleFrame.minX,
                visibleMax: visibleFrame.maxX
            )
            let y = clampedOrigin(
                frame.minY,
                length: height,
                visibleMin: visibleFrame.minY,
                visibleMax: visibleFrame.maxY
            )

            return NSRect(x: x, y: y, width: width, height: height)
        }

        private func bestVisibleFrame(for frame: NSRect) -> NSRect? {
            let visibleFrames = NSScreen.screens.map(\.visibleFrame).filter { !$0.isEmpty }
            guard !visibleFrames.isEmpty else {
                return NSScreen.main?.visibleFrame
            }

            let center = NSPoint(x: frame.midX, y: frame.midY)
            if let containingFrame = visibleFrames.first(where: { $0.contains(center) }) {
                return containingFrame
            }

            if let intersectingFrame = visibleFrames.max(
                by: { intersectionArea($0, frame) < intersectionArea($1, frame) }
            ),
               intersectionArea(intersectingFrame, frame) > 0 {
                return intersectingFrame
            }

            return NSScreen.main?.visibleFrame ?? visibleFrames.first
        }

        private func clampedOrigin(
            _ origin: CGFloat,
            length: CGFloat,
            visibleMin: CGFloat,
            visibleMax: CGFloat
        ) -> CGFloat {
            guard length < visibleMax - visibleMin else {
                return visibleMin
            }

            return min(max(origin, visibleMin), visibleMax - length)
        }

        private func intersectionArea(_ lhs: NSRect, _ rhs: NSRect) -> CGFloat {
            let intersection = lhs.intersection(rhs)
            guard !intersection.isNull, !intersection.isEmpty else {
                return 0
            }

            return intersection.width * intersection.height
        }
    }
}

private extension WindowFrame {
    func isApproximatelyEqual(to other: WindowFrame, epsilon: Double = 0.5) -> Bool {
        abs(x - other.x) <= epsilon &&
            abs(y - other.y) <= epsilon &&
            abs(width - other.width) <= epsilon &&
            abs(height - other.height) <= epsilon
    }
}

private extension NSRect {
    func isApproximatelyEqual(to other: NSRect, epsilon: CGFloat = 0.5) -> Bool {
        abs(minX - other.minX) <= epsilon &&
            abs(minY - other.minY) <= epsilon &&
            abs(width - other.width) <= epsilon &&
            abs(height - other.height) <= epsilon
    }
}
