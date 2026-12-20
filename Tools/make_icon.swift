// TrackFeel app icon (no SF Symbols): trackpad surface with a touch point and soft rings.
import AppKit
let out = CommandLine.arguments[1]
func draw(_ s: CGFloat) {
    let bg = NSBezierPath(roundedRect: NSRect(x: s*0.09, y: s*0.09, width: s*0.82, height: s*0.82), xRadius: s*0.19, yRadius: s*0.19)
    NSGradient(colors: [NSColor(red: 0.42, green: 0.36, blue: 0.95, alpha: 1), NSColor(red: 0.27, green: 0.20, blue: 0.62, alpha: 1)])!.draw(in: bg, angle: -90)
    // Trackpad surface
    let pad = NSRect(x: s*0.22, y: s*0.27, width: s*0.56, height: s*0.44)
    NSColor(white: 1, alpha: 0.13).setFill()
    NSBezierPath(roundedRect: pad, xRadius: s*0.06, yRadius: s*0.06).fill()
    NSColor(white: 1, alpha: 0.35).setStroke()
    let border = NSBezierPath(roundedRect: pad, xRadius: s*0.06, yRadius: s*0.06); border.lineWidth = s*0.012; border.stroke()
    // Rings around the touch point
    let c = NSPoint(x: s*0.5, y: s*0.49)
    for (i, r) in [0.10, 0.155, 0.21].enumerated() {
        let ring = NSBezierPath(); ring.appendArc(withCenter: c, radius: s*r, startAngle: 0, endAngle: 360)
        ring.lineWidth = s*0.018; NSColor(white: 1, alpha: 0.75 - Double(i)*0.25).setStroke(); ring.stroke()
    }
    // Touch point
    NSColor.white.setFill()
    NSBezierPath(ovalIn: NSRect(x: c.x - s*0.05, y: c.y - s*0.05, width: s*0.1, height: s*0.1)).fill()
}
for (px, name) in [(16,"16x16"),(32,"16x16@2x"),(32,"32x32"),(64,"32x32@2x"),(128,"128x128"),(256,"128x128@2x"),(256,"256x256"),(512,"256x256@2x"),(512,"512x512"),(1024,"512x512@2x")] {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState(); NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    draw(CGFloat(px)); NSGraphicsContext.restoreGraphicsState()
    try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "\(out)/icon_\(name).png"))
}
