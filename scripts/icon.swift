import AppKit

let folder = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
func color(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: r, green: g, blue: b, alpha: a)
}

func draw() {
    let bg = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824),
                          xRadius: 190, yRadius: 190)
    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowBlurRadius = 26
    shadow.shadowOffset = NSSize(width: 0, height: -18)
    shadow.shadowColor = color(0.04,0.07,0.19,0.35)
    shadow.set()
    color(0.07,0.10,0.25).setFill()
    bg.fill()
    NSGraphicsContext.restoreGraphicsState()
    NSGradient(colors: [color(0.24,0.34,0.71),color(0.12,0.15,0.37),color(0.055,0.07,0.19)])!
        .draw(in: bg, angle: -68)
    let moon = NSBezierPath()
    moon.move(to: NSPoint(x: 678, y: 805))
    moon.curve(to: NSPoint(x: 823,y: 619), controlPoint1: NSPoint(x: 468,y: 737),
               controlPoint2: NSPoint(x: 636,y: 491))
    moon.curve(to: NSPoint(x: 678,y: 805), controlPoint1: NSPoint(x: 691,y: 589),
               controlPoint2: NSPoint(x: 627,y: 718))
    moon.close()
    color(0.49,0.95,0.92).setFill()
    moon.fill()
    let mouse = NSBezierPath(roundedRect: NSRect(x: 273, y: 223, width: 354, height: 503),
                             xRadius: 177, yRadius: 177)
    NSGradient(starting: color(1,1,1), ending: color(0.72,0.81,1))!.draw(in: mouse, angle: -88)
    color(0.14,0.18,0.42).setFill()
    NSBezierPath(roundedRect: NSRect(x: 427,y: 536,width: 46,height: 114),
                 xRadius: 23,yRadius: 23).fill()
}

for size in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let pixels = size * scale
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        let ratio = CGFloat(pixels) / 1024
        NSGraphicsContext.current!.cgContext.scaleBy(x: ratio, y: ratio)
        draw()
        NSGraphicsContext.restoreGraphicsState()
        let name = "icon_\(size)x\(size)" + (scale == 1 ? "" : "@2x") + ".png"
        try rep.representation(using: .png, properties: [:])!.write(to: folder.appendingPathComponent(name))
    }
}
