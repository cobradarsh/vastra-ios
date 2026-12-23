import Foundation
import ImageIO
import CoreGraphics

/// Picture handling that needs only ImageIO and Core Graphics (so the tests can run it on a Mac too).
enum ImageOps {
    /// Decodes a picture, turns it upright (EXIF orientation) and scales it so the long edge is at most `maxEdge`.
    static func upright(_ data: Data, maxEdge: Int) -> CGImage? {
        guard let src = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let opts: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: max(16, maxEdge),
            kCGImageSourceShouldCacheImmediately: true,
        ]
        return CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary)
    }

    /// The upright pixel size of a picture, without decoding it.
    static func size(_ data: Data) -> (w: Int, h: Int)? {
        guard let src = CGImageSourceCreateWithData(data as CFData, nil),
              let p = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any] else { return nil }
        let w = J.int(p[kCGImagePropertyPixelWidth]) ?? 0
        let h = J.int(p[kCGImagePropertyPixelHeight]) ?? 0
        guard w > 0, h > 0 else { return nil }
        let o = J.int(p[kCGImagePropertyOrientation]) ?? 1
        return o >= 5 ? (h, w) : (w, h)
    }

    /// When a photo was taken, from its EXIF data (nil for screenshots and saved web pictures).
    static func taken(_ data: Data) -> Date? {
        guard let src = CGImageSourceCreateWithData(data as CFData, nil),
              let p = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any],
              let exif = p[kCGImagePropertyExifDictionary] as? [CFString: Any] else { return nil }
        let raw = J.str(exif[kCGImagePropertyExifDateTimeOriginal])
        guard !raw.isEmpty else { return nil }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        let offset = J.str(exif["OffsetTimeOriginal" as CFString])
        if !offset.isEmpty {
            f.dateFormat = "yyyy:MM:dd HH:mm:ssZZZZZ"
            if let d = f.date(from: raw + offset) { return d }
        }
        f.timeZone = .current
        f.dateFormat = "yyyy:MM:dd HH:mm:ss"
        return f.date(from: raw)
    }

    static func encode(_ image: CGImage, type: String, quality: Double = 0.85) -> Data? {
        let out = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(out, type as CFString, 1, nil) else { return nil }
        let props: [CFString: Any] = type == "public.jpeg" ? [kCGImageDestinationLossyCompressionQuality: quality] : [:]
        CGImageDestinationAddImage(dest, image, props as CFDictionary)
        guard CGImageDestinationFinalize(dest) else { return nil }
        return out as Data
    }

    /// A JPEG in sRGB (see `srgb`), on light grey when the picture has transparency.
    static func jpeg(_ image: CGImage, quality: Double = 0.85) -> Data? {
        encode(hasAlpha(image) ? (flattened(image) ?? image) : srgb(image), type: "public.jpeg", quality: quality)
    }

    static func png(_ image: CGImage) -> Data? { encode(image, type: "public.png") }

    /// A JPEG copy for sending: upright, long edge at most `maxEdge`.
    static func prepared(_ data: Data, maxEdge: Int, quality: Double = 0.85) -> Data? {
        guard let img = upright(data, maxEdge: maxEdge) else { return nil }
        return jpeg(img, quality: quality)
    }

    static func hasAlpha(_ image: CGImage) -> Bool {
        switch image.alphaInfo {
        case .none, .noneSkipFirst, .noneSkipLast: return false
        default: return true
        }
    }

    static let sRGB = CGColorSpace(name: CGColorSpace.sRGB)!

    static func context(width: Int, height: Int, opaque: Bool = false) -> CGContext? {
        CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4, space: sRGB,
                  bitmapInfo: (opaque ? CGImageAlphaInfo.noneSkipLast : CGImageAlphaInfo.premultipliedLast).rawValue)
    }

    /// The same picture in sRGB. iPhones take photos in Display P3, and a reader that passes over the colour profile
    /// then sees duller colours than were there: no way to judge skin or fabric.
    static func srgb(_ image: CGImage) -> CGImage {
        if let name = image.colorSpace?.name, (name as String) == (CGColorSpace.sRGB as String) { return image }
        guard let ctx = context(width: image.width, height: image.height, opaque: !hasAlpha(image)) else { return image }
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        return ctx.makeImage() ?? image
    }

    /// Draws a picture with transparency onto a flat background (a cut-out on light grey, the way Claude sees it).
    static func flattened(_ image: CGImage, background: RGB = RGB(r: 0.92, g: 0.92, b: 0.91), padding: Double = 0) -> CGImage? {
        let pad = Int(Double(max(image.width, image.height)) * padding)
        let w = image.width + pad * 2, h = image.height + pad * 2
        guard let ctx = context(width: w, height: h, opaque: true) else { return nil }
        ctx.setFillColor(red: background.r, green: background.g, blue: background.b, alpha: 1)
        ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
        ctx.interpolationQuality = .high
        ctx.draw(image, in: CGRect(x: pad, y: pad, width: image.width, height: image.height))
        return ctx.makeImage()
    }

    /// A rectangle of a picture, in pixels from the top-left corner, kept inside the picture.
    static func crop(_ image: CGImage, _ rect: CGRect) -> CGImage? {
        let bounds = CGRect(x: 0, y: 0, width: image.width, height: image.height)
        let r = rect.integral.intersection(bounds)
        guard r.width >= 8, r.height >= 8 else { return nil }
        return image.cropping(to: r)
    }

    /// Scales a picture so the long edge is at most `maxEdge`.
    static func scaled(_ image: CGImage, maxEdge: Int) -> CGImage? {
        let long = max(image.width, image.height)
        guard long > maxEdge else { return image }
        let s = Double(maxEdge) / Double(long)
        let w = max(1, Int((Double(image.width) * s).rounded())), h = max(1, Int((Double(image.height) * s).rounded()))
        guard let ctx = context(width: w, height: h, opaque: !hasAlpha(image)) else { return nil }
        ctx.interpolationQuality = .high
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        return ctx.makeImage()
    }

    /// The RGBA bytes of a small copy of a picture (for reading its colours).
    static func pixels(_ image: CGImage, maxEdge: Int = 64) -> (bytes: [UInt8], w: Int, h: Int)? {
        let long = max(image.width, image.height)
        let s = long > maxEdge ? Double(maxEdge) / Double(long) : 1
        let w = max(1, Int(Double(image.width) * s)), h = max(1, Int(Double(image.height) * s))
        var bytes = [UInt8](repeating: 0, count: w * h * 4)
        let ok: Bool = bytes.withUnsafeMutableBytes { buf in
            guard let ctx = CGContext(data: buf.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                      space: sRGB, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            ctx.interpolationQuality = .medium
            ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        guard ok else { return nil }
        // Undo the premultiplied alpha so a half-transparent edge keeps its colour.
        for i in stride(from: 0, to: bytes.count, by: 4) {
            let a = Int(bytes[i + 3])
            if a > 0 && a < 255 {
                bytes[i] = UInt8(min(255, Int(bytes[i]) * 255 / a))
                bytes[i + 1] = UInt8(min(255, Int(bytes[i + 1]) * 255 / a))
                bytes[i + 2] = UInt8(min(255, Int(bytes[i + 2]) * 255 / a))
            }
        }
        return (bytes, w, h)
    }

    /// The main colours of a picture.
    static func colors(_ image: CGImage, count: Int = 3) -> [NamedColor] {
        guard let p = pixels(image) else { return [] }
        return ColorName.dominant(rgba: p.bytes, width: p.w, height: p.h, count: count)
    }

    /// The bounding box of the visible (non-transparent) pixels, in pixels from the top-left corner.
    static func opaqueBounds(_ image: CGImage) -> CGRect? {
        guard let p = pixels(image, maxEdge: 256) else { return nil }
        var minX = p.w, minY = p.h, maxX = -1, maxY = -1
        for y in 0..<p.h {
            for x in 0..<p.w where p.bytes[(y * p.w + x) * 4 + 3] > 24 {
                minX = min(minX, x); maxX = max(maxX, x); minY = min(minY, y); maxY = max(maxY, y)
            }
        }
        guard maxX >= minX, maxY >= minY else { return nil }
        let sx = Double(image.width) / Double(p.w), sy = Double(image.height) / Double(p.h)
        return CGRect(x: Double(minX) * sx, y: Double(minY) * sy,
                      width: Double(maxX - minX + 1) * sx, height: Double(maxY - minY + 1) * sy)
    }
}
