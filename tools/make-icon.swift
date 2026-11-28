// Dibuja el icono de Duplicados y genera Resources/AppIcon.icns.
// Uso: xcrun swift tools/make-icon.swift
import AppKit

let size: CGFloat = 1024
let out = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "Resources")

func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: r / 255, green: g / 255, blue: b / 255, alpha: a)
}

func draw(in ctx: CGContext) {
    // Forma estándar de icono de macOS: cuadrado redondeado de 824 px centrado en 1024.
    let tile = CGRect(x: 100, y: 100, width: 824, height: 824)
    let tilePath = CGPath(roundedRect: tile, cornerWidth: 185, cornerHeight: 185, transform: nil)

    // Sombra del azulejo
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -12), blur: 28, color: rgb(0, 0, 0, 0.35).cgColor)
    ctx.addPath(tilePath); ctx.setFillColor(rgb(20, 60, 140).cgColor); ctx.fillPath()
    ctx.restoreGState()

    // Fondo: degradado azul profundo → turquesa
    ctx.saveGState()
    ctx.addPath(tilePath); ctx.clip()
    let bg = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                        colors: [rgb(28, 74, 190).cgColor, rgb(28, 150, 205).cgColor, rgb(64, 205, 196).cgColor] as CFArray,
                        locations: [0, 0.6, 1])!
    ctx.drawLinearGradient(bg, start: CGPoint(x: 180, y: 924), end: CGPoint(x: 860, y: 100), options: [])
    // Brillo suave arriba
    let shine = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                           colors: [rgb(255, 255, 255, 0.22).cgColor, rgb(255, 255, 255, 0).cgColor] as CFArray,
                           locations: [0, 1])!
    ctx.drawLinearGradient(shine, start: CGPoint(x: 512, y: 924), end: CGPoint(x: 512, y: 560), options: [])
    ctx.restoreGState()

    // Una «foto»: tarjeta blanca con paisaje (cielo, sol, montañas).
    func photo(center: CGPoint, angle: CGFloat, alpha: CGFloat) {
        let w: CGFloat = 430, h: CGFloat = 340
        ctx.saveGState()
        ctx.translateBy(x: center.x, y: center.y)
        ctx.rotate(by: angle * .pi / 180)
        let card = CGRect(x: -w / 2, y: -h / 2, width: w, height: h)
        ctx.setShadow(offset: CGSize(width: 0, height: -10), blur: 24, color: rgb(0, 20, 60, 0.35 * alpha).cgColor)
        ctx.addPath(CGPath(roundedRect: card, cornerWidth: 34, cornerHeight: 34, transform: nil))
        ctx.setFillColor(rgb(255, 255, 255, alpha).cgColor); ctx.fillPath()
        ctx.setShadow(offset: .zero, blur: 0, color: nil)

        let inner = card.insetBy(dx: 24, dy: 24)
        let innerPath = CGPath(roundedRect: inner, cornerWidth: 18, cornerHeight: 18, transform: nil)
        ctx.saveGState()
        ctx.addPath(innerPath); ctx.clip()
        let sky = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                             colors: [rgb(120, 200, 255, alpha).cgColor, rgb(200, 235, 255, alpha).cgColor] as CFArray,
                             locations: [0, 1])!
        ctx.drawLinearGradient(sky, start: CGPoint(x: 0, y: inner.maxY), end: CGPoint(x: 0, y: inner.minY), options: [])
        // Sol
        ctx.setFillColor(rgb(255, 200, 60, alpha).cgColor)
        ctx.fillEllipse(in: CGRect(x: inner.maxX - 120, y: inner.maxY - 120, width: 72, height: 72))
        // Montañas
        ctx.setFillColor(rgb(46, 160, 120, alpha).cgColor)
        ctx.move(to: CGPoint(x: inner.minX - 10, y: inner.minY))
        ctx.addLine(to: CGPoint(x: inner.minX + 110, y: inner.minY + 150))
        ctx.addLine(to: CGPoint(x: inner.minX + 190, y: inner.minY + 70))
        ctx.addLine(to: CGPoint(x: inner.minX + 280, y: inner.minY + 190))
        ctx.addLine(to: CGPoint(x: inner.maxX + 10, y: inner.minY + 40))
        ctx.addLine(to: CGPoint(x: inner.maxX + 10, y: inner.minY - 10))
        ctx.closePath(); ctx.fillPath()
        ctx.setFillColor(rgb(30, 125, 95, alpha).cgColor)
        ctx.move(to: CGPoint(x: inner.minX + 150, y: inner.minY))
        ctx.addLine(to: CGPoint(x: inner.minX + 280, y: inner.minY + 120))
        ctx.addLine(to: CGPoint(x: inner.maxX + 10, y: inner.minY - 10))
        ctx.closePath(); ctx.fillPath()
        ctx.restoreGState()
        ctx.restoreGState()
    }

    photo(center: CGPoint(x: 455, y: 560), angle: 9, alpha: 0.78)   // la copia, detrás
    photo(center: CGPoint(x: 545, y: 470), angle: -5, alpha: 1)     // el original, delante

    // Marca verde: «este se queda»
    let badge = CGRect(x: 640, y: 175, width: 220, height: 220)
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -8), blur: 18, color: rgb(0, 40, 20, 0.4).cgColor)
    ctx.setFillColor(rgb(255, 255, 255).cgColor); ctx.fillEllipse(in: badge)
    ctx.restoreGState()
    ctx.setFillColor(rgb(40, 190, 90).cgColor); ctx.fillEllipse(in: badge.insetBy(dx: 14, dy: 14))
    ctx.setStrokeColor(.white); ctx.setLineWidth(30); ctx.setLineCap(.round); ctx.setLineJoin(.round)
    ctx.move(to: CGPoint(x: badge.minX + 62, y: badge.midY + 2))
    ctx.addLine(to: CGPoint(x: badge.minX + 98, y: badge.midY - 36))
    ctx.addLine(to: CGPoint(x: badge.maxX - 56, y: badge.midY + 44))
    ctx.strokePath()
}

let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size), pixelsHigh: Int(size), bitsPerSample: 8,
                           samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                           bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
draw(in: NSGraphicsContext.current!.cgContext)
NSGraphicsContext.restoreGraphicsState()

let fm = FileManager.default
let iconset = fm.temporaryDirectory.appendingPathComponent("AppIcon-\(UUID().uuidString).iconset")
try fm.createDirectory(at: iconset, withIntermediateDirectories: true)
try fm.createDirectory(at: out, withIntermediateDirectories: true)
let master = out.appendingPathComponent("AppIcon-1024.png")
try rep.representation(using: .png, properties: [:])!.write(to: master)

for (name, px) in [("16x16", 16), ("16x16@2x", 32), ("32x32", 32), ("32x32@2x", 64), ("128x128", 128),
                   ("128x128@2x", 256), ("256x256", 256), ("256x256@2x", 512), ("512x512", 512), ("512x512@2x", 1024)] {
    let p = Process()
    p.executableURL = URL(fileURLWithPath: "/usr/bin/sips")
    p.arguments = ["-z", "\(px)", "\(px)", master.path, "--out", iconset.appendingPathComponent("icon_\(name).png").path]
    p.standardOutput = FileHandle.nullDevice
    try p.run(); p.waitUntilExit()
}
let ic = Process()
ic.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
ic.arguments = ["-c", "icns", iconset.path, "-o", out.appendingPathComponent("AppIcon.icns").path]
try ic.run(); ic.waitUntilExit()
try? fm.removeItem(at: iconset)
print(ic.terminationStatus == 0 ? "Icono: \(out.appendingPathComponent("AppIcon.icns").path)" : "iconutil falló")
