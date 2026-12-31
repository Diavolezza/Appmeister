import AppKit

/// Das App-Symbol einfarbig und ohne Hintergrund, gezeichnet auf einem Raster von 18 Punkten.
/// Während eines Scans wandert der Pfeil nach oben aus dem Kästchen und kommt unten wieder herein.
@MainActor
enum MenuBarSymbol {
    static let steps = 10
    private static var images: [Int: NSImage] = [:]

    /// Jedes Bild wird nur einmal gezeichnet. Neben der Zahl ist es rechts etwas breiter, das ergibt den Abstand.
    static func image(step: Int, besideNumber: Bool) -> NSImage {
        let key = step * 2 + (besideNumber ? 1 : 0)
        if let image = images[key] { return image }
        let image = draw(shift: 11 * CGFloat(step) / CGFloat(steps), width: besideNumber ? 21 : 18)
        images[key] = image
        return image
    }

    private static func draw(shift: CGFloat, width: CGFloat) -> NSImage {
        let image = NSImage(size: NSSize(width: width, height: 18), flipped: false) { _ in
            func box(_ x: CGFloat, _ y: CGFloat, _ size: CGFloat, radius: CGFloat) -> NSBezierPath {
                NSBezierPath(roundedRect: NSRect(x: x, y: y, width: size, height: size), xRadius: radius, yRadius: radius)
            }
            NSColor.black.setFill()
            for (x, y) in [(0.5, 0.5), (6.75, 0.5), (13, 0.5), (0.5, 6.75), (0.5, 13)] { box(x, y, 4.5, radius: 1.2).fill() }
            let large = box(6.75, 6.75, 10.75, radius: 2.8)
            large.fill()

            large.addClip()
            NSGraphicsContext.current?.compositingOperation = .destinationOut   // Der Pfeil ist ausgespart.
            for offset in shift == 0 ? [0] : [shift, shift - 11] {
                let arrow = NSBezierPath()
                arrow.lineWidth = 1.7
                arrow.lineCapStyle = .round
                arrow.lineJoinStyle = .round
                arrow.move(to: NSPoint(x: 12.125, y: 9.2 + offset))
                arrow.line(to: NSPoint(x: 12.125, y: 15 + offset))
                arrow.move(to: NSPoint(x: 9.425, y: 12.4 + offset))
                arrow.line(to: NSPoint(x: 12.125, y: 15.1 + offset))
                arrow.line(to: NSPoint(x: 14.825, y: 12.4 + offset))
                arrow.stroke()
            }
            return true
        }
        image.isTemplate = true   // passt sich hellen und dunklen Menüleisten an
        return image
    }
}
