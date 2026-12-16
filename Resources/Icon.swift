import AppKit

let dir = URL(fileURLWithPath: CommandLine.arguments[1])
for size in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let n = size * scale
        let bitmap = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: n, pixelsHigh: n, bitsPerSample: 8, samplesPerPixel: 4,
            hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.saveGraphicsState()
        let ctx = NSGraphicsContext(bitmapImageRep: bitmap)!
        NSGraphicsContext.current = ctx
        ctx.cgContext.scaleBy(x: CGFloat(n) / 1024, y: CGFloat(n) / 1024)
        func color(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat) -> NSColor {
            NSColor(srgbRed: r / 255, green: g / 255, blue: b / 255, alpha: 1)
        }
        let base = NSBezierPath(
            roundedRect: NSRect(x: 94, y: 94, width: 836, height: 836), xRadius: 192, yRadius: 192)
        NSGradient(starting: color(18, 134, 115), ending: color(5, 63, 61))!.draw(in: base, angle: -75)
        ctx.cgContext.translateBy(x: 512, y: 512)
        ctx.cgContext.rotate(by: 0.14)
        color(111, 208, 175).setFill()
        NSBezierPath(roundedRect: NSRect(x: -284, y: -206, width: 534, height: 435), xRadius: 62, yRadius: 62)
            .fill()
        ctx.cgContext.rotate(by: -0.23)
        let card = NSBezierPath(
            roundedRect: NSRect(x: -245, y: -234, width: 538, height: 430), xRadius: 57, yRadius: 57)
        color(250, 248, 229).setFill()
        card.fill()
        let clip = NSBezierPath(
            roundedRect: NSRect(x: -202, y: -165, width: 452, height: 317), xRadius: 27, yRadius: 27)
        color(202, 235, 219).setFill()
        clip.fill()
        clip.addClip()
        color(247, 164, 54).setFill()
        NSBezierPath(ovalIn: NSRect(x: 72, y: 13, width: 104, height: 104)).fill()
        let hills = NSBezierPath()
        hills.move(to: .init(x: -212, y: -84))
        hills.line(to: .init(x: -66, y: 65))
        hills.line(to: .init(x: 65, y: -67))
        hills.line(to: .init(x: 129, y: -13))
        hills.line(to: .init(x: 264, y: -135))
        hills.line(to: .init(x: 264, y: -190))
        hills.line(to: .init(x: -212, y: -190))
        hills.close()
        color(8, 108, 95).setFill()
        hills.fill()
        NSGraphicsContext.restoreGraphicsState()
        try bitmap.representation(using: .png, properties: [:])!.write(
            to: dir.appendingPathComponent("icon_\(size)x\(size)\(scale==2 ? "@2x" : "").png"))
    }
}
