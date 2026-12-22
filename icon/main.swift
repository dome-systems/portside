// Draws the app icon. Usage: make-icon <output.png> <pixels>
import AppKit

func color(_ hex: Int) -> NSColor {
    NSColor(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: 1)
}
func circle(_ radius: CGFloat, at center: NSPoint = NSPoint(x: 512, y: 512)) -> NSBezierPath {
    NSBezierPath(ovalIn: NSRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
}

let pixels = Int(CommandLine.arguments[2])!
let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8,
                              samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                              bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
NSGraphicsContext.current!.cgContext.scaleBy(x: CGFloat(pixels) / 1024, y: CGFloat(pixels) / 1024)

let tile = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 185, yRadius: 185)
NSGradient(starting: color(0x24527A), ending: color(0x0E2438))!.draw(in: tile, angle: -90)
color(0xF3EEE3).setFill()
circle(312).fill()
color(0x0B1B2B).setFill()
circle(238).fill()
color(0xF3EEE3).setFill()
PortsideMark.jack(in: NSRect(x: 382, y: 384, width: 260, height: 240), pins: true).fill()
// Red marks the port side of a ship, which is the left.
color(0xE5383B).setFill()
circle(30, at: NSPoint(x: 512 - 275, y: 512)).fill()

try! bitmap.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
