import CoreImage
import UIKit
import Vision

/// A photo as it reaches the app: a file's bytes (from Photos), or the camera's picture, still in memory.
enum PhotoSource {
    case file(Data)
    case camera(UIImage, Date)

    /// Decoded, upright, its long edge at most `maxEdge`. Slow for a camera photo: call it off the main thread.
    func upright(maxEdge: Int) -> CGImage? {
        switch self {
        case let .file(d): return ImageOps.upright(d, maxEdge: maxEdge)
        case let .camera(i, _): return i.upright(maxEdge: maxEdge)
        }
    }

    /// When it was taken, if that is known.
    var taken: Date? {
        switch self {
        case let .file(d): return ImageOps.taken(d)
        case let .camera(_, at): return at
        }
    }
}

extension UIImage {
    /// The picture drawn upright in sRGB, its long edge at most `maxEdge` pixels.
    func upright(maxEdge: Int) -> CGImage? {
        let w = size.width * scale, h = size.height * scale
        guard w > 0, h > 0 else { return nil }
        let k = min(1, CGFloat(maxEdge) / max(w, h))
        let target = CGSize(width: max(1, (w * k).rounded()), height: max(1, (h * k).rounded()))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        format.preferredRange = .standard
        return UIGraphicsImageRenderer(size: target, format: format).image { _ in
            draw(in: CGRect(origin: .zero, size: target))
        }.cgImage
    }
}

/// Photo work that needs UIKit or Vision: faces, cut-outs, the main subject, and the pictures the app keeps.
enum Imaging {
    /// One for the whole app: making it takes longer than most of the work it does.
    private static let renderer = CIContext(options: [.cacheIntermediates: false])

    /// The face in a photo as a square crop with room for the hair and collar; nil when there is no face.
    static func face(in image: CGImage) -> CGImage? {
        let req = VNDetectFaceRectanglesRequest()
        try? VNImageRequestHandler(cgImage: image, options: [:]).perform([req])
        guard let best = (req.results ?? []).max(by: { area($0.boundingBox) < area($1.boundingBox) }) else { return nil }
        let w = Double(image.width), h = Double(image.height)
        let b = best.boundingBox   // 0...1, origin at the bottom left
        let side = max(b.width * w, b.height * h) * 2.3
        let cx = b.midX * w, cy = (1 - b.midY) * h
        return ImageOps.crop(image, CGRect(x: cx - side / 2, y: cy - side * 0.45, width: side, height: side))
    }

    private static func area(_ r: CGRect) -> Double { Double(r.width * r.height) }

    /// The piece lifted off its background (iOS 17 and later); nil on iOS 16 or when Vision finds no subject.
    static func cutout(_ image: CGImage) -> CGImage? {
        guard #available(iOS 17.0, *) else { return nil }
        let req = VNGenerateForegroundInstanceMaskRequest()
        let handler = VNImageRequestHandler(cgImage: image, options: [:])
        do {
            try handler.perform([req])
            guard let result = req.results?.first, !result.allInstances.isEmpty else { return nil }
            let buffer = try result.generateMaskedImage(ofInstances: result.allInstances, from: handler, croppedToInstancesExtent: true)
            let ci = CIImage(cvPixelBuffer: buffer)
            guard let cg = renderer.createCGImage(ci, from: ci.extent, format: .RGBA8, colorSpace: ImageOps.sRGB) else { return nil }
            // A cut-out that kept almost nothing (or almost everything) is not a cut-out.
            guard let box = ImageOps.opaqueBounds(cg), box.width > 40, box.height > 40 else { return nil }
            return cg
        } catch {
            return nil
        }
    }

    /// The region of a photo that holds the main subject, a little padded; the whole photo when Vision is unsure.
    static func subject(_ image: CGImage) -> CGImage {
        let req = VNGenerateObjectnessBasedSaliencyImageRequest()
        try? VNImageRequestHandler(cgImage: image, options: [:]).perform([req])
        guard let obs = req.results?.first,
              let objects = obs.salientObjects, !objects.isEmpty else { return image }
        let box = objects.map { $0.boundingBox }.reduce(CGRect.null) { $0.union($1) }
        let w = Double(image.width), h = Double(image.height)
        var r = CGRect(x: box.minX * w, y: (1 - box.maxY) * h, width: box.width * w, height: box.height * h)
        guard r.width > w * 0.15, r.height > h * 0.15 else { return image }
        r = r.insetBy(dx: -r.width * 0.08, dy: -r.height * 0.08)
        return ImageOps.crop(image, r) ?? image
    }

    /// A cut-out from the pasteboard ("Copy Subject" in Photos), when there is one with a see-through background.
    static func pastedCutout() -> CGImage? {
        guard UIPasteboard.general.hasImages, let img = UIPasteboard.general.image, let cg = img.cgImage,
              ImageOps.hasAlpha(cg), let box = ImageOps.opaqueBounds(cg),
              box.width < Double(cg.width) * 0.995 || box.height < Double(cg.height) * 0.995 else { return nil }
        return ImageOps.crop(cg, box) ?? cg
    }

    static func ui(_ cg: CGImage?) -> UIImage? { cg.map { UIImage(cgImage: $0) } }
}

extension Notification.Name {
    /// A picture was saved or removed (object: its path), so views showing it load it again.
    static let vsImageChanged = Notification.Name("vs.imageChanged")
}

/// The pictures the app keeps, by path inside its folder ("items/<id>.jpg"). The demo data has a folder of its own.
final class ImageStore {
    var root: URL
    private let cache = NSCache<NSString, UIImage>()
    private var ratios: [String: CGFloat] = [:]

    init(root: URL) {
        self.root = root
        cache.totalCostLimit = (Machine.roomy ? 256 : 120) * 1_048_576
    }

    func url(_ rel: String) -> URL { root.appendingPathComponent(rel) }
    func exists(_ rel: String) -> Bool { !rel.isEmpty && FileManager.default.fileExists(atPath: url(rel).path) }
    func data(_ rel: String) -> Data? { rel.isEmpty ? nil : try? Data(contentsOf: url(rel)) }

    func write(_ data: Data, _ rel: String) {
        let u = url(rel)
        try? FileManager.default.createDirectory(at: u.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: u, options: [.atomic])
        forget(rel)
        changed(rel)
    }

    func remove(_ rel: String) {
        guard !rel.isEmpty else { return }
        try? FileManager.default.removeItem(at: url(rel))
        forget(rel)
        changed(rel)
    }

    private func forget(_ rel: String) {
        for k in ["@s", "@m", "@l"] { cache.removeObject(forKey: (rel + k) as NSString) }
        ratios[rel] = nil
    }

    /// A picture's width over its height, read from the start of its file; nil until there is one. Main thread only.
    func ratio(_ rel: String) -> CGFloat? {
        if let r = ratios[rel] { return r }
        guard !rel.isEmpty, let d = try? Data(contentsOf: url(rel), options: .mappedIfSafe), let s = ImageOps.size(d) else { return nil }
        let r = CGFloat(s.w) / CGFloat(s.h)
        ratios[rel] = r
        return r
    }

    /// Tells the screens (a screen can open before its picture is saved, as a new mirror check does).
    private func changed(_ rel: String) {
        DispatchQueue.main.async { NotificationCenter.default.post(name: .vsImageChanged, object: rel) }
    }

    func clearCache() {
        cache.removeAllObjects()
        ratios = [:]
    }

    private func slot(_ rel: String, _ maxEdge: Int) -> NSString {
        (rel + (maxEdge <= 400 ? "@s" : maxEdge <= 1000 ? "@m" : "@l")) as NSString
    }

    /// A picture scaled for the screen (decoded off the main thread, kept for next time).
    func image(_ rel: String, maxEdge: Int) async -> UIImage? {
        let key = slot(rel, maxEdge)
        if let hit = cache.object(forKey: key) { return hit }
        let u = url(rel)
        let img: UIImage? = await Task.detached(priority: .userInitiated) {
            guard let d = try? Data(contentsOf: u), let cg = ImageOps.upright(d, maxEdge: maxEdge) else { return nil }
            return UIImage(cgImage: cg)
        }.value
        if let i = img { cache.setObject(i, forKey: key, cost: (i.cgImage?.bytesPerRow ?? 0) * (i.cgImage?.height ?? 0)) }
        return img
    }

    func cached(_ rel: String, maxEdge: Int) -> UIImage? {
        cache.object(forKey: slot(rel, maxEdge))
    }
}
