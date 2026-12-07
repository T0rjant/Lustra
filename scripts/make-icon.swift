// Genere Resources/AppIcon.icns. Usage: swift scripts/make-icon.swift <dossier-sortie>
import AppKit

let out = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : ".")
let iconset = out.appendingPathComponent("AppIcon.iconset")
try? FileManager.default.removeItem(at: iconset)
try! FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)

func render(_ px: Int) -> Data {
    let size = CGFloat(px)
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

    // Grille macOS: carre arrondi de 824/1024 centre.
    let inset = size * 100 / 1024
    let rect = NSRect(x: inset, y: inset, width: size - inset * 2, height: size - inset * 2)
    let path = NSBezierPath(roundedRect: rect, xRadius: rect.width * 0.225, yRadius: rect.width * 0.225)

    let shadow = NSShadow()
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.25)
    shadow.shadowBlurRadius = size * 0.02
    shadow.shadowOffset = NSSize(width: 0, height: -size * 0.01)
    NSGraphicsContext.saveGraphicsState()
    shadow.set()
    NSColor.black.setFill()
    path.fill()
    NSGraphicsContext.restoreGraphicsState()

    let gradient = NSGradient(colors: [
        NSColor(red: 0.13, green: 0.78, blue: 0.76, alpha: 1),
        NSColor(red: 0.25, green: 0.40, blue: 0.93, alpha: 1),
        NSColor(red: 0.42, green: 0.25, blue: 0.85, alpha: 1),
    ])!
    gradient.draw(in: path, angle: -60)

    // Reflet doux en haut.
    NSGraphicsContext.saveGraphicsState()
    path.addClip()
    let gloss = NSBezierPath(ovalIn: NSRect(x: rect.minX - rect.width * 0.2, y: rect.midY + rect.height * 0.05,
                                            width: rect.width * 1.4, height: rect.height))
    NSColor.white.withAlphaComponent(0.10).setFill()
    gloss.fill()
    NSGraphicsContext.restoreGraphicsState()

    // Etincelles dessinees a la main (meme geometrie que SparkleShape dans l'app et docs/logo.svg).
    // Repere AppKit: y vers le haut, d'ou le "1 - cy".
    func sparkle(_ cx: CGFloat, _ cy: CGFloat, _ r: CGFloat) -> NSBezierPath {
        let box = rect.insetBy(dx: rect.width * 0.16, dy: rect.height * 0.16)
        let c = NSPoint(x: box.minX + cx * box.width, y: box.minY + (1 - cy) * box.height)
        let rx = r * box.width, ry = r * box.height
        // Courbes quadratiques (comme SparkleShape) converties en cubiques: controle decale du centre de k.
        let k: CGFloat = 0.16
        let p = NSBezierPath()
        func quad(_ from: NSPoint, _ to: NSPoint, _ q: NSPoint) {
            p.curve(to: to, controlPoint1: NSPoint(x: from.x + 2 / 3 * (q.x - from.x), y: from.y + 2 / 3 * (q.y - from.y)),
                    controlPoint2: NSPoint(x: to.x + 2 / 3 * (q.x - to.x), y: to.y + 2 / 3 * (q.y - to.y)))
        }
        let top = NSPoint(x: c.x, y: c.y + ry), right = NSPoint(x: c.x + rx, y: c.y)
        let bottom = NSPoint(x: c.x, y: c.y - ry), left = NSPoint(x: c.x - rx, y: c.y)
        p.move(to: top)
        quad(top, right, NSPoint(x: c.x + k * rx, y: c.y + k * ry))
        quad(right, bottom, NSPoint(x: c.x + k * rx, y: c.y - k * ry))
        quad(bottom, left, NSPoint(x: c.x - k * rx, y: c.y - k * ry))
        quad(left, top, NSPoint(x: c.x - k * rx, y: c.y + k * ry))
        p.close()
        return p
    }
    let glow = NSShadow()
    glow.shadowColor = NSColor.white.withAlphaComponent(0.45)
    glow.shadowBlurRadius = size * 0.04
    NSGraphicsContext.saveGraphicsState()
    glow.set()
    NSColor.white.setFill()
    sparkle(0.42, 0.56, 0.40).fill()
    sparkle(0.78, 0.22, 0.17).fill()
    NSGraphicsContext.restoreGraphicsState()

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

for base in [16, 32, 128, 256, 512] {
    try! render(base).write(to: iconset.appendingPathComponent("icon_\(base)x\(base).png"))
    try! render(base * 2).write(to: iconset.appendingPathComponent("icon_\(base)x\(base)@2x.png"))
}
print(iconset.path)
