// Dibuja el icono de Duplicados y genera Resources/AppIcon.icns.
// Uso: xcrun swift tools/make-icon.swift
import AppKit

let size: CGFloat = 1024
let out = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "Resources")

func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: r / 255, green: g / 255, blue: b / 255, alpha: a)
}

let space = CGColorSpace(name: CGColorSpace.sRGB)!

func gradient(_ colors: [NSColor], _ stops: [CGFloat]) -> CGGradient {
    CGGradient(colorsSpace: space, colors: colors.map(\.cgColor) as CFArray, locations: stops)!
}

/// Rellena un trazado con un degradado y, si se pide, sombra debajo.
func fill(_ ctx: CGContext, _ path: CGPath, _ colors: [NSColor], from: CGPoint, to: CGPoint,
          shadow: (dy: CGFloat, blur: CGFloat, color: NSColor)? = nil) {
    if let s = shadow {
        ctx.saveGState()
        // El desplazamiento de la sombra va en coordenadas del lienzo: negativo es hacia abajo.
        ctx.setShadow(offset: CGSize(width: 0, height: -s.dy), blur: s.blur, color: s.color.cgColor)
        ctx.addPath(path); ctx.setFillColor(colors[0].cgColor); ctx.fillPath()
        ctx.restoreGState()
    }
    ctx.saveGState()
    ctx.addPath(path); ctx.clip()
    let stops = colors.indices.map { CGFloat($0) / CGFloat(max(colors.count - 1, 1)) }
    ctx.drawLinearGradient(gradient(colors, stops), start: from, end: to,
                           options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    ctx.restoreGState()
}

func rounded(_ r: CGRect, _ radius: CGFloat) -> CGPath {
    CGPath(roundedRect: r, cornerWidth: radius, cornerHeight: radius, transform: nil)
}

func draw(in ctx: CGContext) {
    // Coordenadas con el origen arriba a la izquierda.
    ctx.translateBy(x: 0, y: size)
    ctx.scaleBy(x: 1, y: -1)

    // Forma estándar de icono de macOS: cuadrado redondeado de 824 px centrado en 1024.
    let tile = CGRect(x: 100, y: 100, width: 824, height: 824)
    let tilePath = rounded(tile, 185)
    fill(ctx, tilePath, [rgb(52, 162, 250), rgb(31, 104, 240), rgb(46, 52, 214)],
         from: CGPoint(x: 330, y: 100), to: CGPoint(x: 640, y: 924),
         shadow: (14, 30, rgb(0, 0, 0, 0.3)))
    // Filo claro del borde
    ctx.saveGState()
    ctx.addPath(tilePath); ctx.clip()
    ctx.addPath(rounded(tile.insetBy(dx: 3, dy: 3), 182))
    ctx.setStrokeColor(rgb(255, 255, 255, 0.18).cgColor); ctx.setLineWidth(6); ctx.strokePath()
    ctx.restoreGState()

    // Una hoja con la esquina doblada y líneas de texto.
    func sheet(center: CGPoint, angle: CGFloat, back: Bool) {
        let w: CGFloat = 360, h: CGFloat = 470, r: CGFloat = 52, fold: CGFloat = 104
        ctx.saveGState()
        ctx.translateBy(x: center.x, y: center.y)
        ctx.rotate(by: angle * .pi / 180)
        let x0 = -w / 2, x1 = w / 2, y0 = -h / 2, y1 = h / 2
        let body = CGMutablePath()
        body.move(to: CGPoint(x: x0 + r, y: y0))
        body.addLine(to: CGPoint(x: x1 - fold - 14, y: y0))
        body.addQuadCurve(to: CGPoint(x: x1 - fold + 18, y: y0 + 14), control: CGPoint(x: x1 - fold + 4, y: y0))
        body.addLine(to: CGPoint(x: x1 - 14, y: y0 + fold - 18))
        body.addQuadCurve(to: CGPoint(x: x1, y: y0 + fold + 14), control: CGPoint(x: x1, y: y0 + fold - 4))
        body.addArc(tangent1End: CGPoint(x: x1, y: y1), tangent2End: CGPoint(x: x0, y: y1), radius: r)
        body.addArc(tangent1End: CGPoint(x: x0, y: y1), tangent2End: CGPoint(x: x0, y: y0), radius: r)
        body.addArc(tangent1End: CGPoint(x: x0, y: y0), tangent2End: CGPoint(x: x1, y: y0), radius: r)
        body.closeSubpath()
        let top = back ? rgb(236, 242, 255) : rgb(255, 255, 255)
        let bottom = back ? rgb(198, 212, 246) : rgb(232, 238, 252)
        fill(ctx, body, [top, bottom], from: CGPoint(x: 0, y: y0), to: CGPoint(x: 0, y: y1),
             shadow: (16, 36, rgb(8, 18, 100, 0.38)))

        let flap = CGMutablePath()
        flap.move(to: CGPoint(x: x1 - fold - 2, y: y0 + 2))
        flap.addQuadCurve(to: CGPoint(x: x1 - 2, y: y0 + fold + 2), control: CGPoint(x: x1 - 36, y: y0 + 36))
        flap.addLine(to: CGPoint(x: x1 - fold + 34, y: y0 + fold + 2))
        flap.addQuadCurve(to: CGPoint(x: x1 - fold - 2, y: y0 + fold - 34), control: CGPoint(x: x1 - fold - 2, y: y0 + fold + 2))
        flap.closeSubpath()
        fill(ctx, flap, [rgb(255, 255, 255), rgb(196, 210, 242)],
             from: CGPoint(x: x1, y: y0), to: CGPoint(x: x1 - fold, y: y0 + fold),
             shadow: (6, 14, rgb(20, 40, 120, 0.28)))

        for (i, width) in [CGFloat(250), 262, 262, 190].enumerated() {
            ctx.addPath(rounded(CGRect(x: x0 + 52, y: y0 + 152 + CGFloat(i) * 70, width: width, height: 30), 15))
            ctx.setFillColor(rgb(184, 197, 230, back ? 0.8 : 0.9).cgColor); ctx.fillPath()
        }
        ctx.restoreGState()
    }

    sheet(center: CGPoint(x: 408, y: 441), angle: -11, back: true)   // la copia, detrás
    sheet(center: CGPoint(x: 561, y: 531), angle: 5, back: false)    // el original, delante

    // Lupa
    let lens = CGPoint(x: 432, y: 504)
    let ring: CGFloat = 148
    let dark = rgb(0, 140, 176), light = rgb(66, 228, 232)
    // Mango
    ctx.saveGState()
    ctx.translateBy(x: lens.x, y: lens.y)
    ctx.rotate(by: 133 * .pi / 180)
    fill(ctx, rounded(CGRect(x: ring - 6, y: -23, width: 80, height: 46), 12), [light, dark],
         from: CGPoint(x: 0, y: -23), to: CGPoint(x: 0, y: 23), shadow: (12, 22, rgb(5, 20, 90, 0.35)))
    fill(ctx, rounded(CGRect(x: ring + 42, y: -41, width: 178, height: 82), 41), [light, rgb(18, 190, 214), dark],
         from: CGPoint(x: 0, y: 41), to: CGPoint(x: 0, y: -41), shadow: (14, 24, rgb(5, 20, 90, 0.38)))
    ctx.restoreGState()
    // Cristal: deja ver las hojas
    let rim: CGFloat = 32
    let glass = CGRect(x: lens.x - ring + rim, y: lens.y - ring + rim, width: (ring - rim) * 2, height: (ring - rim) * 2)
    ctx.saveGState()
    ctx.addEllipse(in: glass); ctx.clip()
    ctx.drawLinearGradient(gradient([rgb(255, 255, 255, 0.72), rgb(160, 225, 255, 0.28)], [0, 1]),
                           start: CGPoint(x: glass.minX, y: glass.minY), end: CGPoint(x: glass.maxX, y: glass.maxY), options: [])
    ctx.restoreGState()
    ctx.setStrokeColor(rgb(255, 255, 255, 0.95).cgColor); ctx.setLineWidth(22); ctx.setLineCap(.round)
    ctx.addArc(center: lens, radius: ring - 62, startAngle: 195 * .pi / 180, endAngle: 258 * .pi / 180, clockwise: false)
    ctx.strokePath()
    // Aro
    let donut = CGMutablePath()
    donut.addEllipse(in: CGRect(x: lens.x - ring, y: lens.y - ring, width: ring * 2, height: ring * 2))
    donut.addEllipse(in: glass)
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -14), blur: 24, color: rgb(5, 20, 90, 0.35).cgColor)
    ctx.addPath(donut); ctx.setFillColor(rgb(18, 190, 214).cgColor); ctx.fillPath(using: .evenOdd)
    ctx.restoreGState()
    ctx.saveGState()
    ctx.addPath(donut); ctx.clip(using: .evenOdd)
    ctx.drawLinearGradient(gradient([light, rgb(18, 190, 214), dark], [0, 0.5, 1]),
                           start: CGPoint(x: lens.x - 90, y: lens.y - ring), end: CGPoint(x: lens.x + 90, y: lens.y + ring), options: [])
    ctx.restoreGState()

    // Círculo coral con papelera: lo que sobra va a la Papelera
    let c = CGPoint(x: 724, y: 712)
    let circle = CGPath(ellipseIn: CGRect(x: c.x - 134, y: c.y - 134, width: 268, height: 268), transform: nil)
    fill(ctx, circle, [rgb(255, 140, 112), rgb(238, 62, 66)],
         from: CGPoint(x: c.x - 70, y: c.y - 134), to: CGPoint(x: c.x + 60, y: c.y + 134),
         shadow: (14, 26, rgb(40, 0, 60, 0.38)))
    let white = [rgb(255, 255, 255), rgb(240, 240, 248)]
    let bin = CGMutablePath()
    bin.addPath(rounded(CGRect(x: c.x - 31, y: c.y - 88, width: 62, height: 38), 13))   // asa
    bin.addPath(rounded(CGRect(x: c.x - 82, y: c.y - 62, width: 164, height: 28), 14))  // tapa
    bin.move(to: CGPoint(x: c.x - 66, y: c.y - 22))                                     // cubo
    bin.addLine(to: CGPoint(x: c.x + 66, y: c.y - 22))
    bin.addArc(tangent1End: CGPoint(x: c.x + 55, y: c.y + 86), tangent2End: CGPoint(x: c.x - 55, y: c.y + 86), radius: 24)
    bin.addArc(tangent1End: CGPoint(x: c.x - 55, y: c.y + 86), tangent2End: CGPoint(x: c.x - 66, y: c.y - 22), radius: 24)
    bin.closeSubpath()
    fill(ctx, bin, white, from: CGPoint(x: c.x, y: c.y - 88), to: CGPoint(x: c.x, y: c.y + 86),
         shadow: (6, 10, rgb(120, 10, 30, 0.3)))
    for dx in [CGFloat(-31), 0, 31] {
        ctx.addPath(rounded(CGRect(x: c.x + dx - 8, y: c.y - 2, width: 16, height: 66), 8))
        ctx.setFillColor(rgb(242, 84, 78).cgColor); ctx.fillPath()
    }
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
