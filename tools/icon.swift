// Zeichnet das App-Symbol: swift tools/icon.swift App/Assets.xcassets/AppIcon.appiconset
import AppKit

let folder = CommandLine.arguments[1]
try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
var images: [[String: String]] = []

for (points, scale) in [16, 32, 128, 256, 512].flatMap({ p in [1, 2].map { (p, $0) } }) {
    let pixels = points * scale
    let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8,
                                  samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                  colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
    let s = CGFloat(pixels) / 1024
    let plate = NSBezierPath(roundedRect: NSRect(x: 100 * s, y: 100 * s, width: 824 * s, height: 824 * s), xRadius: 185 * s, yRadius: 185 * s)
    NSGradient(starting: NSColor(red: 0.16, green: 0.62, blue: 0.56, alpha: 1),
               ending: NSColor(red: 0.07, green: 0.30, blue: 0.42, alpha: 1))!.draw(in: plate, angle: -90)
    NSColor.white.set()
    let arrow = NSBezierPath()
    arrow.lineWidth = 84 * s
    arrow.lineCapStyle = .round
    arrow.lineJoinStyle = .round
    arrow.move(to: NSPoint(x: 512 * s, y: 760 * s)); arrow.line(to: NSPoint(x: 512 * s, y: 420 * s))
    arrow.move(to: NSPoint(x: 360 * s, y: 560 * s)); arrow.line(to: NSPoint(x: 512 * s, y: 408 * s)); arrow.line(to: NSPoint(x: 664 * s, y: 560 * s))
    arrow.move(to: NSPoint(x: 320 * s, y: 280 * s)); arrow.line(to: NSPoint(x: 704 * s, y: 280 * s))
    arrow.stroke()
    let name = "icon_\(points)@\(scale)x.png"
    try bitmap.representation(using: .png, properties: [:])!.write(to: URL(filePath: folder + "/" + name))
    images.append(["idiom": "mac", "size": "\(points)x\(points)", "scale": "\(scale)x", "filename": name])
}
let contents: [String: Any] = ["images": images, "info": ["author": "xcode", "version": 1]]
try JSONSerialization.data(withJSONObject: contents, options: [.prettyPrinted, .sortedKeys]).write(to: URL(filePath: folder + "/Contents.json"))
