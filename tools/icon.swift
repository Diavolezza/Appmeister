// Zeichnet das App-Symbol: swift tools/icon.swift App/Assets.xcassets/AppIcon.appiconset
import AppKit

let folder = CommandLine.arguments[1]
try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
func color(_ hex: Int, _ alpha: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: alpha)
}

func tile(_ x: CGFloat, _ y: CGFloat, _ size: CGFloat, _ radius: CGFloat) -> NSBezierPath {
    NSBezierPath(roundedRect: NSRect(x: x, y: y, width: size, height: size), xRadius: radius, yRadius: radius)
}

/// Raster aus Apps, eine davon mit Update. Gezeichnet wird auf einer Fläche von 112 x 112, Ursprung unten links.
func draw(pixels: CGFloat) {
    // Rand nach Apples Vorgabe: 824 von 1024 Punkten
    let transform = NSAffineTransform()
    transform.scale(by: pixels / 1024)
    transform.translateX(by: 100, yBy: 100)
    transform.scale(by: 824.0 / 112)
    transform.concat()

    // In kleinen Größen sind die Kacheln größer und heller, sonst verschwimmen sie.
    let small = pixels <= 32
    NSGradient(starting: color(0x6A5CFF), ending: color(0x2B1A8F))!.draw(in: tile(0, 0, 112, 25), angle: -45)
    color(0xFFFFFF, small ? 0.42 : 0.26).set()
    let size: CGFloat = small ? 26 : 22
    let steps: [CGFloat] = small ? [11, 43, 75] : [18, 45, 72]
    for (column, row) in [(0, 0), (1, 0), (2, 0), (0, 1), (0, 2)] { tile(steps[column], steps[row], size, 6).fill() }

    let big: CGFloat = small ? 62 : 54
    let x: CGFloat = small ? 43 : 46, y: CGFloat = small ? 43 : 49
    if !small {
        color(0x1A0F5C, 0.35).set()
        tile(x, y - 3, big, 14).fill()
    }
    NSGradient(starting: color(0xFFD35C), ending: color(0xFF8A1F))!.draw(in: tile(x, y, big, 14), angle: -90)
    let middle = NSPoint(x: x + big / 2, y: y + big / 2)
    let arrow = NSBezierPath()
    arrow.lineWidth = small ? 10 : 7
    arrow.lineCapStyle = .round
    arrow.lineJoinStyle = .round
    arrow.move(to: NSPoint(x: middle.x, y: middle.y - 14)); arrow.line(to: NSPoint(x: middle.x, y: middle.y + 13))
    arrow.move(to: NSPoint(x: middle.x - 12, y: middle.y + 1)); arrow.line(to: NSPoint(x: middle.x, y: middle.y + 13)); arrow.line(to: NSPoint(x: middle.x + 12, y: middle.y + 1))
    NSColor.white.set()
    arrow.stroke()
}

var images: [[String: String]] = []

for (points, scale) in [16, 32, 128, 256, 512].flatMap({ p in [1, 2].map { (p, $0) } }) {
    let pixels = points * scale
    let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8,
                                  samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                  colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
    draw(pixels: CGFloat(pixels))
    let name = "icon_\(points)@\(scale)x.png"
    try bitmap.representation(using: .png, properties: [:])!.write(to: URL(filePath: folder + "/" + name))
    images.append(["idiom": "mac", "size": "\(points)x\(points)", "scale": "\(scale)x", "filename": name])
}
let contents: [String: Any] = ["images": images, "info": ["author": "xcode", "version": 1]]
try JSONSerialization.data(withJSONObject: contents, options: [.prettyPrinted, .sortedKeys]).write(to: URL(filePath: folder + "/Contents.json"))
