import Foundation
import AppKit

/// Full-screen overlay for drawing a capture rectangle. One borderless window
/// per display, dimmed, crosshair cursor; Esc or a click without drag cancels.
final class RegionSelector {
    static let shared = RegionSelector()
    private var windows: [SelectionWindow] = []
    private var completion: ((CGRect?) -> Void)?

    /// Presents the overlay. Completion receives the selected rect in AppKit
    /// screen coordinates (points), or nil if cancelled. The overlay is fully
    /// dismissed before completion fires so it can't appear in the capture.
    func begin(completion: @escaping (CGRect?) -> Void) {
        guard windows.isEmpty else { return } // already active
        self.completion = completion
        for screen in NSScreen.screens {
            let window = SelectionWindow(screen: screen) { [weak self] rect in
                self?.finish(with: rect)
            }
            windows.append(window)
            window.makeKeyAndOrderFront(nil)
        }
        NSApp.activate(ignoringOtherApps: true)
    }

    private func finish(with rect: CGRect?) {
        let done = completion
        completion = nil
        for w in windows { w.orderOut(nil) }
        windows.removeAll()
        // Give WindowServer a beat to remove the overlay before capture.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
            done?(rect != nil && rect!.width > 4 && rect!.height > 4 ? rect : nil)
        }
    }
}

private final class SelectionWindow: NSWindow {
    init(screen: NSScreen, onSelect: @escaping (CGRect?) -> Void) {
        super.init(contentRect: screen.frame, styleMask: .borderless,
                   backing: .buffered, defer: false)
        level = .screenSaver
        backgroundColor = .clear
        isOpaque = false
        ignoresMouseEvents = false
        acceptsMouseMovedEvents = true
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        contentView = SelectionView(frame: screen.frame, onSelect: onSelect)
    }

    override var canBecomeKey: Bool { true }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { // Esc
            (contentView as? SelectionView)?.cancel()
        }
    }
}

private final class SelectionView: NSView {
    private let onSelect: (CGRect?) -> Void
    private var startPoint: NSPoint?
    private var currentRect: NSRect = .zero

    init(frame: NSRect, onSelect: @escaping (CGRect?) -> Void) {
        self.onSelect = onSelect
        super.init(frame: frame)
    }

    required init?(coder: NSCoder) { fatalError() }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        window?.invalidateCursorRects(for: self)
        NSCursor.crosshair.set()
    }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .crosshair)
    }

    func cancel() {
        onSelect(nil)
    }

    override func mouseDown(with event: NSEvent) {
        startPoint = convert(event.locationInWindow, from: nil)
        currentRect = .zero
    }

    override func mouseDragged(with event: NSEvent) {
        guard let start = startPoint else { return }
        let p = convert(event.locationInWindow, from: nil)
        currentRect = NSRect(x: min(start.x, p.x), y: min(start.y, p.y),
                             width: abs(p.x - start.x), height: abs(p.y - start.y))
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        guard startPoint != nil, currentRect.width > 4, currentRect.height > 4,
              let window else {
            onSelect(nil)
            return
        }
        // View coords -> screen coords (window covers the whole screen).
        let screenRect = NSRect(
            x: currentRect.origin.x + window.frame.origin.x,
            y: currentRect.origin.y + window.frame.origin.y,
            width: currentRect.width, height: currentRect.height)
        onSelect(screenRect)
    }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.black.withAlphaComponent(0.35).setFill()
        bounds.fill()

        if currentRect.width > 0 {
            // Punch out the selection.
            NSColor.clear.setFill()
            currentRect.fill(using: .copy)
            NSColor.controlAccentColor.setStroke()
            let path = NSBezierPath(rect: currentRect)
            path.lineWidth = 2
            path.stroke()

            // Size badge.
            let label = "\(Int(currentRect.width)) × \(Int(currentRect.height))"
            let attrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .medium),
                .foregroundColor: NSColor.white,
            ]
            let size = label.size(withAttributes: attrs)
            let badgeOrigin = NSPoint(x: currentRect.maxX - size.width - 8,
                                      y: max(currentRect.minY - size.height - 8, 4))
            let badgeRect = NSRect(origin: badgeOrigin, size: size).insetBy(dx: -5, dy: -3)
            NSColor.black.withAlphaComponent(0.7).setFill()
            NSBezierPath(roundedRect: badgeRect, xRadius: 4, yRadius: 4).fill()
            label.draw(at: badgeOrigin, withAttributes: attrs)
        } else {
            let hint = "Drag to select an area to read — Esc to cancel"
            let attrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: 15, weight: .medium),
                .foregroundColor: NSColor.white.withAlphaComponent(0.9),
            ]
            let size = hint.size(withAttributes: attrs)
            let origin = NSPoint(x: bounds.midX - size.width / 2, y: bounds.maxY - 120)
            let bg = NSRect(origin: origin, size: size).insetBy(dx: -12, dy: -8)
            NSColor.black.withAlphaComponent(0.6).setFill()
            NSBezierPath(roundedRect: bg, xRadius: 8, yRadius: 8).fill()
            hint.draw(at: origin, withAttributes: attrs)
        }
    }
}
