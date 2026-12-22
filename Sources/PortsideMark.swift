import AppKit

/// The Portside mark: a network port seen through a ship's porthole.
enum PortsideMark {
    static let size: CGFloat = 18

    /// Draws the mark in an 18-point square. The app icon scales this up.
    static func draw(ring: NSColor, jack: NSColor) {
        let circle = NSBezierPath(ovalIn: NSRect(x: 1.75, y: 1.75, width: 14.5, height: 14.5))
        circle.lineWidth = 1.5
        ring.setStroke()
        circle.stroke()

        let bounds = NSRect(x: 5.5, y: 5.5, width: 7, height: 6.5)
        let path = NSBezierPath()
        for (index, (x, y)) in [(0, 1), (1, 1), (1, 0.34), (0.8, 0.34), (0.8, 0.17), (0.64, 0.17), (0.64, 0),
                                (0.36, 0), (0.36, 0.17), (0.2, 0.17), (0.2, 0.34), (0, 0.34)].enumerated() {
            let point = NSPoint(x: bounds.minX + x * bounds.width, y: bounds.minY + y * bounds.height)
            if index == 0 { path.move(to: point) } else { path.line(to: point) }
        }
        path.close()
        jack.setFill()
        path.fill()
    }

    /// One-color version for the menu bar, which macOS tints to match.
    static func menuBarImage() -> NSImage {
        let image = NSImage(size: NSSize(width: size, height: size), flipped: false) { _ in
            draw(ring: .black, jack: .black)
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "Portside"
        return image
    }
}
