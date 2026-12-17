import AppKit
import SwiftUI

/// A menu bar panel with a transparent window below its independently drawn content.
final class ShelfPanel: NSPanel {
    private weak var anchor: NSView?
    private var outsideClickMonitor: Any?

    init() {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        backgroundColor = .clear
        isOpaque = false
        hasShadow = true
        isFloatingPanel = true
        level = .statusBar
        hidesOnDeactivate = false
        collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        autorecalculatesKeyViewLoop = true
        title = "SoundShelf"
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    func show(below anchor: NSView) {
        self.anchor = anchor
        guard let contentViewController else { return }
        let view = contentViewController.view
        resize(to: view.fittingSize)
        makeKeyAndOrderFront(nil)
        if outsideClickMonitor == nil {
            outsideClickMonitor = NSEvent.addGlobalMonitorForEvents(
                matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]
            ) { [weak self] _ in
                self?.orderOut(nil)
            }
        }
    }

    func resize(to size: NSSize) {
        guard size.width > 0, size.height > 0,
              let anchor, let anchorWindow = anchor.window,
              let screen = anchorWindow.screen ?? NSScreen.main else { return }
        let anchorFrame = anchorWindow.convertToScreen(anchor.convert(anchor.bounds, to: nil))
        let visible = screen.visibleFrame.insetBy(dx: 6, dy: 6)
        let x = max(visible.minX, min(anchorFrame.midX - size.width / 2, visible.maxX - size.width))
        let top = min(anchorFrame.minY - 6, visible.maxY)
        let y = max(visible.minY, top - size.height)
        let frame = NSRect(origin: NSPoint(x: x, y: y), size: size)
        if self.frame != frame { setFrame(frame, display: true) }
    }

    override func orderOut(_ sender: Any?) {
        if let outsideClickMonitor {
            NSEvent.removeMonitor(outsideClickMonitor)
            self.outsideClickMonitor = nil
        }
        super.orderOut(sender)
    }

    override func cancelOperation(_ sender: Any?) { orderOut(sender) }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown, event.charactersIgnoringModifiers == "\u{1b}" {
            cancelOperation(nil)
        } else {
            super.sendEvent(event)
        }
    }
}

final class ShelfHostingController<Content: View>: NSHostingController<Content> {
    var resizePanel: ((NSSize) -> Void)?

    override var preferredContentSize: NSSize {
        didSet {
            if oldValue != preferredContentSize { resizePanel?(preferredContentSize) }
        }
    }
}

struct ShelfBackdrop: View {
    static let transparencyKey = "shelfGlassTransparency"
    private static let cornerRadius: CGFloat = 16
    let palette: ShelfPalette
    let tint: Double?
    let transparency: Double
    let opaque: Bool

    var body: some View {
        let strength = opaque ? 1 : 1 - Self.normalizedTransparency(transparency)
        let tintOpacity = strength * palette.panelOpacity(tint)
        // Composite the tinted glass as a single background at the requested strength.
        let glassOpacity = tintOpacity == 1 ? 0 : (strength - tintOpacity) / (1 - tintOpacity)
        let shape = RoundedRectangle(cornerRadius: Self.cornerRadius, style: .circular)
        ZStack {
            if !opaque && glassOpacity > 0 {
                ShelfBlur(opacity: glassOpacity, cornerRadius: Self.cornerRadius)
            }
            palette.surface(opaque: opaque, opacity: tintOpacity)
                .clipShape(shape)
        }
        .overlay {
            shape.strokeBorder(palette.text.opacity(0.13 * strength))
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    static func normalizedTransparency(_ value: Double) -> Double {
        value.isFinite ? min(max(value, 0), 1) : 0
    }
}

private struct ShelfBlur: NSViewRepresentable {
    let opacity: Double
    let cornerRadius: CGFloat

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .popover
        view.blendingMode = .behindWindow
        view.state = .active
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {
        let inset = cornerRadius + 1
        let side = inset * 2 + 1
        let mask = NSImage(size: NSSize(width: side, height: side), flipped: false) { rect in
            NSColor(white: 1, alpha: opacity).setFill()
            NSBezierPath(roundedRect: rect, xRadius: cornerRadius, yRadius: cornerRadius).fill()
            return true
        }
        mask.capInsets = NSEdgeInsets(top: inset, left: inset, bottom: inset, right: inset)
        mask.resizingMode = .stretch
        view.maskImage = mask
    }
}
