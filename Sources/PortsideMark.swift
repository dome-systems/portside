import AppKit

/// The Portside mark: a network jack seen through a ship's porthole.
enum PortsideMark {
    /// A jack with its clip notch at the bottom, filling `rect`.
    static func jack(in rect: NSRect, pins: Bool) -> NSBezierPath {
        func point(_ x: CGFloat, _ y: CGFloat) -> NSPoint {
            NSPoint(x: rect.minX + x * rect.width, y: rect.minY + y * rect.height)
        }
        let path = NSBezierPath()
        path.windingRule = .evenOdd
        path.move(to: point(0, 1))
        for (x, y) in [(1, 1), (1, 0.34), (0.8, 0.34), (0.8, 0.17), (0.64, 0.17), (0.64, 0),
                       (0.36, 0), (0.36, 0.17), (0.2, 0.17), (0.2, 0.34), (0, 0.34)] {
            path.line(to: point(x, y))
        }
        path.close()
        if pins {
            for x in [0.17, 0.36, 0.55, 0.74] {
                path.appendRect(NSRect(origin: point(x, 0.68), size: NSSize(width: 0.09 * rect.width, height: 0.32 * rect.height)))
            }
        }
        return path
    }

    /// One-color version for the menu bar, which macOS tints to match.
    static func menuBarImage() -> NSImage {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { _ in
            NSColor.black.set()
            let ring = NSBezierPath(ovalIn: NSRect(x: 1.75, y: 1.75, width: 14.5, height: 14.5))
            ring.lineWidth = 1.5
            ring.stroke()
            jack(in: NSRect(x: 5.5, y: 5.5, width: 7, height: 6.5), pins: false).fill()
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "Portside"
        return image
    }
}
