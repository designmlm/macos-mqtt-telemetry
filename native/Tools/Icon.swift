import AppKit

let directory = URL(fileURLWithPath: CommandLine.arguments[1])
for size in [16,32,128,256,512] {
    for scale in [1,2] {
        let n = size * scale
        let image = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: n, pixelsHigh: n, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        let context = NSGraphicsContext(bitmapImageRep: image)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        context.cgContext.scaleBy(x: CGFloat(n)/100, y: CGFloat(n)/100)
        let tile = NSBezierPath(roundedRect: NSRect(x: 6, y: 6, width: 88, height: 88), xRadius: 20, yRadius: 20)
        let base = NSColor(srgbRed: 0.06, green: 0.095, blue: 0.13, alpha: 1)
        let top = NSColor(srgbRed: 0.13, green: 0.26, blue: 0.31, alpha: 1)
        NSGradient(starting: base, ending: top)!.draw(in: tile, angle: 90)
        let path = NSBezierPath()
        path.move(to: NSPoint(x: 19, y: 49))
        for (x,y) in [(31,49),(39,68),(50,28),(61,75),(68,49),(81,49)] {
            path.line(to: NSPoint(x: x, y: y))
        }
        path.lineWidth = 6
        path.lineJoinStyle = .round
        path.lineCapStyle = .round
        NSColor(srgbRed: 0.39, green: 0.95, blue: 0.80, alpha: 1).setStroke()
        path.stroke()
        NSGraphicsContext.restoreGraphicsState()
        let suffix = scale == 1 ? "" : "@2x"
        try image.representation(using: .png, properties: [:])!.write(to: directory.appendingPathComponent("icon_\(size)x\(size)\(suffix).png"))
    }
}
