import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Imágenes sintéticas para las pruebas: una escena con formas de colores, reproducible con una semilla.
enum TestImages {
    struct RNG: RandomNumberGenerator {
        var state: UInt64
        mutating func next() -> UInt64 { state = state &* 6364136223846793005 &+ 1442695040888963407; return state }
    }

    /// `shift` desplaza una de las formas unos píxeles (ráfaga: misma escena, algo se mueve).
    static func scene(seed: UInt64, width: Int = 1200, height: Int = 900, shift: CGFloat = 0) -> CGImage {
        let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        var rng = RNG(state: seed &+ 0x9E3779B97F4A7C15)
        func r() -> CGFloat { CGFloat(Double(rng.next() % 10_000) / 10_000) }
        let w = CGFloat(width), h = CGFloat(height)
        // Cielo y suelo
        ctx.setFillColor(CGColor(srgbRed: 0.3 + 0.5 * r(), green: 0.5 + 0.4 * r(), blue: 0.7 + 0.3 * r(), alpha: 1))
        ctx.fill(CGRect(x: 0, y: h * 0.4, width: w, height: h * 0.6))
        ctx.setFillColor(CGColor(srgbRed: 0.2 * r(), green: 0.3 + 0.4 * r(), blue: 0.2 * r(), alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: w, height: h * 0.4))
        for i in 0..<14 {
            ctx.setFillColor(CGColor(srgbRed: r(), green: r(), blue: r(), alpha: 1))
            let size = 40 + r() * w * 0.2
            var rect = CGRect(x: r() * w, y: r() * h, width: size, height: size * (0.5 + r()))
            if i == 0 { rect.origin.x += shift }
            if i % 2 == 0 { ctx.fillEllipse(in: rect) } else { ctx.fill(rect) }
        }
        return ctx.makeImage()!
    }

    static func resized(_ image: CGImage, scale: CGFloat) -> CGImage {
        let w = Int(CGFloat(image.width) * scale), h = Int(CGFloat(image.height) * scale)
        let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.interpolationQuality = .high
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        return ctx.makeImage()!
    }

    @discardableResult
    static func write(_ image: CGImage, to url: URL, type: UTType = .jpeg, quality: Double = 0.9,
                      exifDate: String? = nil) throws -> URL {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        guard let dest = CGImageDestinationCreateWithURL(url as CFURL, type.identifier as CFString, 1, nil) else {
            throw CocoaError(.fileWriteUnknown)
        }
        var props: [CFString: Any] = [kCGImageDestinationLossyCompressionQuality: quality]
        if let exifDate { props[kCGImagePropertyExifDictionary] = [kCGImagePropertyExifDateTimeOriginal: exifDate] }
        CGImageDestinationAddImage(dest, image, props as CFDictionary)
        guard CGImageDestinationFinalize(dest) else { throw CocoaError(.fileWriteUnknown) }
        return url
    }
}
