import Foundation
import ImageIO
import UniformTypeIdentifiers

/// A favicon a local server sent, made safe to keep: decoded by ImageIO as a bitmap, checked for size, and
/// re-encoded as a small PNG, so the bytes the server sent are never kept or drawn as they came.
public enum Favicon {
    /// The most bytes fetched for an icon.
    public static let byteLimit = 64 * 1024
    /// The widest or tallest source image decoded, in pixels.
    public static let sourceLimit = 512
    /// The side of the PNG kept, in pixels (twice a 16 pt chip glyph).
    public static let side = 32

    /// A PNG at most `side` pixels wide, or nil when `data` is not a plain bitmap within the limits.
    public static func sanitized(_ data: Data) -> Data? {
        guard data.count > 0, data.count <= byteLimit else { return nil }
        let options: [CFString: Any] = [kCGImageSourceShouldCache: false, kCGImageSourceShouldAllowFloat: false]
        guard let source = CGImageSourceCreateWithData(data as CFData, options as CFDictionary),
              CGImageSourceGetCount(source) > 0, CGImageSourceGetCount(source) <= 32,
              let type = CGImageSourceGetType(source).flatMap({ UTType($0 as String) }),
              type.conforms(to: .png) || type.conforms(to: .jpeg) || type.conforms(to: .gif)
              || type.conforms(to: .ico) || type.conforms(to: .bmp)
        else { return nil }
        // The largest frame of an ICO, within the limit.
        var best = 0
        var bestSide = 0
        for index in 0 ..< CGImageSourceGetCount(source) {
            guard let properties = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any],
                  let width = properties[kCGImagePropertyPixelWidth] as? Int,
                  let height = properties[kCGImagePropertyPixelHeight] as? Int,
                  width > 0, height > 0, width <= sourceLimit, height <= sourceLimit
            else { continue }
            if max(width, height) > bestSide {
                best = index
                bestSide = max(width, height)
            }
        }
        guard bestSide > 0 else { return nil }
        let thumbnail: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: side, kCGImageSourceShouldCache: false,
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, best, thumbnail as CFDictionary)
        else { return nil }
        let output = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(output, UTType.png.identifier as CFString, 1, nil)
        else { return nil }
        CGImageDestinationAddImage(destination, image, nil)
        return CGImageDestinationFinalize(destination) ? output as Data : nil
    }
}
