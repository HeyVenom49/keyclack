// Draws the KeyClack app icon (1024×1024 PNG). Usage: swift scripts/make-icon.swift out.png
// A cream mechanical keycap on a dark ink tile, with blue "click" sound waves.
import AppKit

let size: CGFloat = 1024
let out = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "icon.png"
let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size), pixelsHigh: Int(size), bitsPerSample: 8,
                           samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                           bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
let ctx = NSGraphicsContext.current!.cgContext
func c(_ hex: UInt32, _ a: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: CGFloat((hex >> 16) & 0xff) / 255, green: CGFloat((hex >> 8) & 0xff) / 255, blue: CGFloat(hex & 0xff) / 255, alpha: a)
}

// 1. Tile: macOS-style rounded square with a dark ink gradient and soft drop shadow.
let tile = NSRect(x: 100, y: 100, width: 824, height: 824)
let tilePath = NSBezierPath(roundedRect: tile, xRadius: 185, yRadius: 185)
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -14), blur: 36, color: c(0x000000, 0.45).cgColor)
c(0x151a24).setFill(); tilePath.fill()
ctx.restoreGState()
NSGradient(colors: [c(0x2a3242), c(0x10141c)])!.draw(in: tilePath, angle: -90)

// 2. Keycap: darker skirt (sides) + lighter dished top, seen slightly from above.
let skirt = NSRect(x: 196, y: 262, width: 440, height: 440)
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -22), blur: 40, color: c(0x000000, 0.55).cgColor)
let skirtPath = NSBezierPath(roundedRect: skirt, xRadius: 70, yRadius: 70)
c(0xcdbd9c).setFill(); skirtPath.fill()
ctx.restoreGState()
NSGradient(colors: [c(0xd9caa9), c(0xb9a682)])!.draw(in: skirtPath, angle: -90)

let top = NSRect(x: 244, y: 344, width: 344, height: 324)
let topPath = NSBezierPath(roundedRect: top, xRadius: 52, yRadius: 52)
NSGradient(colors: [c(0xfbf5e8), c(0xeadfc8)])!.draw(in: topPath, angle: -90)
// Dish highlight: a soft lighter oval suggests the concave top.
NSGradient(colors: [c(0xffffff, 0.55), c(0xffffff, 0)])!
    .draw(in: NSBezierPath(ovalIn: top.insetBy(dx: 40, dy: 50).offsetBy(dx: 0, dy: 30)), relativeCenterPosition: .zero)
c(0x8f7f62, 0.35).setStroke(); topPath.lineWidth = 3; topPath.stroke()

// 3. Legend: a small blue bar, like the homing bump on F/J.
let bump = NSBezierPath(roundedRect: NSRect(x: 376, y: 430, width: 80, height: 16), xRadius: 8, yRadius: 8)
c(0x3d8bff).setFill(); bump.fill()

// 4. Sound waves: three blue arcs coming out of the keycap's right side, like a speaker.
let center = CGPoint(x: 600, y: 500)
for (i, r) in [CGFloat(92), 152, 212].enumerated() {
    let arc = NSBezierPath()
    arc.appendArc(withCenter: center, radius: r, startAngle: -38, endAngle: 38)
    arc.lineWidth = 30; arc.lineCapStyle = .round
    c(0x3d8bff, 1 - CGFloat(i) * 0.28).setStroke(); arc.stroke()
}

NSGraphicsContext.current = nil
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))
