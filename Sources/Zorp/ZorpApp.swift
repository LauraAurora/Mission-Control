import AppKit
import SwiftUI

@main
enum ZorpApp {
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        app.run()
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var panelController: ZorpPanelController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        panelController = ZorpPanelController()
        panelController?.show()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }
}

@MainActor
final class ZorpPanelController: NSObject, NSWindowDelegate {
    private let model = PetModel()
    private let panel: ZorpPanel
    private var sizeObserver: NSObjectProtocol?
    private var compactFrameBeforeExpansion: NSRect?

    override init() {
        panel = ZorpPanel(
            contentRect: NSRect(origin: .zero, size: PetWindowMetrics.compactSize),
            styleMask: [.borderless, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        super.init()

        panel.contentView = NSHostingView(rootView: ZorpRootView(model: model))
        panel.delegate = self
        panel.isOpaque = false
        panel.backgroundColor = .clear
        // A system NSPanel shadow follows the rectangular window frame and
        // appears as a clear extra border beneath the rounded SwiftUI board.
        // The board draws its own shape-aware shadow instead.
        panel.hasShadow = false
        panel.level = .floating
        panel.isMovableByWindowBackground = true
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [
            .canJoinAllSpaces,
            .fullScreenAuxiliary,
            .transient
        ]

        sizeObserver = NotificationCenter.default.addObserver(
            forName: .zorpPanelVisibilityChanged,
            object: model,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.resizeForCurrentState()
            }
        }
    }

    deinit {
        if let sizeObserver {
            NotificationCenter.default.removeObserver(sizeObserver)
        }
    }

    func show() {
        positionAtLowerRight()
        panel.orderFrontRegardless()
    }

    private func positionAtLowerRight() {
        guard let screen = NSScreen.main else { return }
        let visible = screen.visibleFrame
        panel.setFrameOrigin(
            NSPoint(
                x: visible.maxX - panel.frame.width - 22,
                y: visible.minY + 22
            )
        )
    }

    private func resizeForCurrentState() {
        if model.isMissionPanelVisible {
            let compactFrame = compactFrameBeforeExpansion ?? panel.frame
            compactFrameBeforeExpansion = compactFrame
            let visibleFrame = screenVisibleFrame(for: compactFrame)
            let expandedFrame = PetWindowMetrics.expandedFrame(
                from: compactFrame,
                within: visibleFrame
            )
            panel.setFrame(expandedFrame, display: true, animate: true)
            return
        }

        let desiredFrame = compactFrameBeforeExpansion
            ?? PetWindowMetrics.compactFrame(
                from: panel.frame,
                within: screenVisibleFrame(for: panel.frame)
            )
        let visibleFrame = screenVisibleFrame(for: desiredFrame)
        let compactFrame = PetWindowMetrics.clampedCompactFrame(
            desiredFrame,
            within: visibleFrame
        )
        compactFrameBeforeExpansion = nil
        panel.setFrame(compactFrame, display: true, animate: true)
    }

    private func screenVisibleFrame(for frame: NSRect) -> NSRect {
        let screen = NSScreen.screens.max { first, second in
            first.frame.intersection(frame).area
                < second.frame.intersection(frame).area
        }
        return (screen ?? panel.screen ?? NSScreen.main)?.visibleFrame
            ?? frame
    }
}

final class ZorpPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

enum PetWindowMetrics {
    static let compactSize = NSSize(width: 220, height: 220)
    static let expandedSize = NSSize(width: 410, height: 640)
    static let screenPadding: CGFloat = 8

    static func expandedFrame(
        from compactFrame: NSRect,
        within visibleFrame: NSRect
    ) -> NSRect {
        let safeFrame = visibleFrame.insetBy(
            dx: screenPadding,
            dy: screenPadding
        )
        let targetSize = NSSize(
            width: min(expandedSize.width, safeFrame.width),
            height: min(expandedSize.height, safeFrame.height)
        )
        let growsRight = compactFrame.midX <= safeFrame.midX
        let growsUp = compactFrame.midY <= safeFrame.midY
        let candidate = NSRect(
            x: growsRight
                ? compactFrame.minX
                : compactFrame.maxX - targetSize.width,
            y: growsUp
                ? compactFrame.minY
                : compactFrame.maxY - targetSize.height,
            width: targetSize.width,
            height: targetSize.height
        )
        return candidate.clamped(within: safeFrame)
    }

    static func compactFrame(
        from expandedFrame: NSRect,
        within visibleFrame: NSRect
    ) -> NSRect {
        let safeFrame = visibleFrame.insetBy(
            dx: screenPadding,
            dy: screenPadding
        )
        let sitsOnRight = expandedFrame.midX > safeFrame.midX
        let sitsOnTop = expandedFrame.midY > safeFrame.midY
        let candidate = NSRect(
            x: sitsOnRight
                ? expandedFrame.maxX - compactSize.width
                : expandedFrame.minX,
            y: sitsOnTop
                ? expandedFrame.maxY - compactSize.height
                : expandedFrame.minY,
            width: compactSize.width,
            height: compactSize.height
        )
        return candidate.clamped(within: safeFrame)
    }

    static func clampedCompactFrame(
        _ frame: NSRect,
        within visibleFrame: NSRect
    ) -> NSRect {
        let safeFrame = visibleFrame.insetBy(
            dx: screenPadding,
            dy: screenPadding
        )
        return NSRect(origin: frame.origin, size: compactSize)
            .clamped(within: safeFrame)
    }
}

private extension NSRect {
    var area: CGFloat {
        isNull ? 0 : width * height
    }

    func clamped(within bounds: NSRect) -> NSRect {
        var result = self
        result.origin.x = min(
            max(minX, bounds.minX),
            max(bounds.minX, bounds.maxX - width)
        )
        result.origin.y = min(
            max(minY, bounds.minY),
            max(bounds.minY, bounds.maxY - height)
        )
        return result
    }
}

extension Notification.Name {
    static let zorpPanelVisibilityChanged = Notification.Name(
        "com.zorp.panelVisibilityChanged"
    )
}
