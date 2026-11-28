import CoreGraphics
import Foundation
import ImageIO
import Vision

/// Analizador real: medidas y fecha con ImageIO, huella visual con Vision. Todo en local.
/// Vision analiza una miniatura (no la imagen completa) para no llenar la memoria.
public struct VisionAnalyzer: PhotoAnalyzing {
    public init() {}

    public enum Failure: Error { case unreadable, noFeaturePrint }

    public func info(for url: URL) throws -> ImageInfo {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary),
              let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = props[kCGImagePropertyPixelWidth] as? Int,
              let height = props[kCGImagePropertyPixelHeight] as? Int, width > 0, height > 0
        else { throw Failure.unreadable }
        let exif = props[kCGImagePropertyExifDictionary] as? [CFString: Any]
        let date = (exif?[kCGImagePropertyExifDateTimeOriginal] as? String).flatMap(Self.parseExifDate)
        return ImageInfo(pixelWidth: width, pixelHeight: height, captureDate: date)
    }

    public func featurePrint(for url: URL, maxPixelSize: Int) async throws -> FeaturePrintObservation {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary)
        else { throw Failure.unreadable }
        // RAW: la vista previa incrustada es mucho más rápida que revelar el RAW entero.
        let isRaw = SimilarOptions.rawExtensions.contains(url.pathExtension.lowercased())
        let options: [CFString: Any] = [
            isRaw ? kCGImageSourceCreateThumbnailFromImageIfAbsent : kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
            kCGImageSourceCreateThumbnailWithTransform: true,   // aplica la orientación EXIF
            kCGImageSourceShouldCacheImmediately: true,
        ]
        guard let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
        else { throw Failure.unreadable }
        try Task.checkCancellation()
        return try await GenerateImageFeaturePrintRequest().perform(on: thumbnail, orientation: nil)
    }

    public func distance(_ a: FeaturePrintObservation, _ b: FeaturePrintObservation) throws -> Double {
        try a.distance(to: b)
    }

    /// «2026:11:28 17:05:33», hora local de la cámara.
    static func parseExifDate(_ text: String) -> Date? {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy:MM:dd HH:mm:ss"
        return f.date(from: text)
    }
}
