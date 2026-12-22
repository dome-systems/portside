// Draws the app icon. Usage: make-icon <output.png> <pixels>
import AppKit

// Dome's logo colors.
let blue = NSColor(srgbRed: 0x2E / 255, green: 0x32 / 255, blue: 0x87 / 255, alpha: 1)
let red = NSColor(srgbRed: 0xDF / 255, green: 0x2A / 255, blue: 0x35 / 255, alpha: 1)

let pixels = Int(CommandLine.arguments[2])!
let context = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpace(name: CGColorSpace.sRGB)!,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
context.scaleBy(x: CGFloat(pixels) / 1024, y: CGFloat(pixels) / 1024)

NSColor.white.setFill()
NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 185, yRadius: 185).fill()

let scale: CGFloat = 38
context.translateBy(x: 512 - PortsideMark.size * scale / 2, y: 512 - PortsideMark.size * scale / 2)
context.scaleBy(x: scale, y: scale)
PortsideMark.draw(ring: blue, jack: red)

try! NSBitmapImageRep(cgImage: context.makeImage()!).representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
