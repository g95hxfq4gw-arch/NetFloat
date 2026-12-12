import AppKit
for size in [16,32,128,256,512] {
    for scale in [1,2] {
        let n = size * scale
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: n, pixelsHigh: n,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        let transform = NSAffineTransform()
        transform.scale(by: CGFloat(n) / 100)
        transform.concat()
        NSColor(srgbRed: 0.08, green: 0.12, blue: 0.18, alpha: 1).setFill()
        NSBezierPath(roundedRect: NSRect(x: 5, y: 5, width: 90, height: 90), xRadius: 21, yRadius: 21).fill()
        for i in 0...1 {
            let x: CGFloat = i == 0 ? 33 : 67
            let y: CGFloat = i == 0 ? 28 : 72
            let dy: CGFloat = i == 0 ? 12 : -12
            let path = NSBezierPath()
            path.move(to: NSPoint(x: x, y: 100-y)); path.line(to: NSPoint(x: x, y: y))
            path.move(to: NSPoint(x: x-11, y: y+dy)); path.line(to: NSPoint(x: x, y: y))
            path.line(to: NSPoint(x: x+11, y: y+dy))
            (i == 0 ? NSColor(srgbRed: 0.32, green: 0.9, blue: 0.78, alpha: 1)
                    : NSColor(srgbRed: 0.7, green: 0.63, blue: 1, alpha: 1)).setStroke()
            path.lineJoinStyle = .round; path.lineCapStyle = .round; path.lineWidth = 6
            path.stroke()
        }
        NSGraphicsContext.restoreGraphicsState()
        let file = "build/NetFloat.iconset/icon_\(size)x\(size)" + (scale == 2 ? "@2x" : "") + ".png"
        try rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: file))
    }
}
