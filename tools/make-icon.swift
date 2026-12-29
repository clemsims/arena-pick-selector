import AppKit

let size = 1024
let rep = NSBitmapImageRep(
    bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size,
    bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
    isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
NSGraphicsContext.current?.imageInterpolation = .high

func rounded(_ rect: CGRect, _ radius: CGFloat, _ color: NSColor) {
    let path = NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius)
    color.setFill()
    path.fill()
}

func card(_ rect: CGRect, rotation: CGFloat, fill: NSColor, accent: NSColor) {
    NSGraphicsContext.saveGraphicsState()
    let context = NSGraphicsContext.current!.cgContext
    context.translateBy(x: rect.midX, y: rect.midY)
    context.rotate(by: rotation * .pi / 180)
    let local = CGRect(x: -rect.width / 2, y: -rect.height / 2,
                       width: rect.width, height: rect.height)
    rounded(local, 42, fill)
    let border = NSBezierPath(roundedRect: local.insetBy(dx: 4, dy: 4), xRadius: 38, yRadius: 38)
    accent.withAlphaComponent(0.65).setStroke()
    border.lineWidth = 9
    border.stroke()
    rounded(CGRect(x: local.minX + 27, y: local.maxY - 112, width: rect.width - 54, height: 23),
            10, accent.withAlphaComponent(0.82))
    rounded(CGRect(x: local.minX + 60, y: local.minY + 36, width: 62, height: 62),
            20, accent.withAlphaComponent(0.34))
    NSGraphicsContext.restoreGraphicsState()
}

rounded(CGRect(x: 18, y: 18, width: 988, height: 988), 220, NSColor(calibratedRed: 0.035, green: 0.13, blue: 0.18, alpha: 1))
let glow = NSBezierPath(ovalIn: CGRect(x: 185, y: 130, width: 660, height: 710))
NSColor(calibratedRed: 0.04, green: 0.49, blue: 0.43, alpha: 0.20).setFill()
glow.fill()
card(CGRect(x: 172, y: 278, width: 354, height: 500), rotation: -13,
     fill: NSColor(calibratedRed: 0.15, green: 0.39, blue: 0.41, alpha: 1),
     accent: NSColor(calibratedRed: 0.48, green: 0.87, blue: 0.75, alpha: 1))
card(CGRect(x: 495, y: 278, width: 354, height: 500), rotation: 13,
     fill: NSColor(calibratedRed: 0.26, green: 0.34, blue: 0.43, alpha: 1),
     accent: NSColor(calibratedRed: 0.72, green: 0.80, blue: 0.93, alpha: 1))
card(CGRect(x: 319, y: 196, width: 386, height: 566), rotation: 0,
     fill: NSColor(calibratedRed: 0.94, green: 0.90, blue: 0.79, alpha: 1),
     accent: NSColor(calibratedRed: 0.88, green: 0.58, blue: 0.20, alpha: 1))

let starCenter = CGPoint(x: 512, y: 533)
let star = NSBezierPath()
for point in 0..<10 {
    let angle = CGFloat(point) * .pi / 5 - .pi / 2
    let radius: CGFloat = point.isMultiple(of: 2) ? 148 : 66
    let p = CGPoint(x: starCenter.x + cos(angle) * radius,
                    y: starCenter.y + sin(angle) * radius)
    if point == 0 { star.move(to: p) } else { star.line(to: p) }
}
star.close()
NSColor(calibratedRed: 0.93, green: 0.59, blue: 0.19, alpha: 1).setFill()
star.fill()
NSColor(calibratedRed: 1, green: 0.96, blue: 0.84, alpha: 1).setStroke()
star.lineWidth = 17
star.stroke()

NSGraphicsContext.current?.flushGraphics()
let png = rep.representation(using: .png, properties: [:])!
let output = CommandLine.arguments.dropFirst().first ?? "Assets/AppIcon.png"
try FileManager.default.createDirectory(at: URL(fileURLWithPath: output).deletingLastPathComponent(),
                                        withIntermediateDirectories: true)
try png.write(to: URL(fileURLWithPath: output))
NSGraphicsContext.restoreGraphicsState()
