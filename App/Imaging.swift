import CoreImage
import UIKit
import Vision

/// Photo work that needs UIKit or Vision: faces, cut-outs, the main subject, and the pictures the app keeps.
enum Imaging {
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
            guard let cg = CIContext(options: nil).createCGImage(ci, from: ci.extent) else { return nil }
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

/// The pictures the app keeps, by path inside its folder ("items/<id>.jpg"). The demo data has a folder of its own.
extension Notification.Name {
    /// A picture was saved or removed (object: its path), so views showing it load it again.
    static let vsImageChanged = Notification.Name("vs.imageChanged")
}

final class ImageStore {
    var root: URL
    private let cache = NSCache<NSString, UIImage>()

    init(root: URL) {
        self.root = root
        cache.countLimit = 300
    }

    func url(_ rel: String) -> URL { root.appendingPathComponent(rel) }
    func exists(_ rel: String) -> Bool { !rel.isEmpty && FileManager.default.fileExists(atPath: url(rel).path) }
    func data(_ rel: String) -> Data? { rel.isEmpty ? nil : try? Data(contentsOf: url(rel)) }

    func write(_ data: Data, _ rel: String) {
        let u = url(rel)
        try? FileManager.default.createDirectory(at: u.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: u, options: [.atomic])
        for k in ["", "@s", "@m", "@l"] { cache.removeObject(forKey: (rel + k) as NSString) }
        changed(rel)
    }

    func remove(_ rel: String) {
        guard !rel.isEmpty else { return }
        try? FileManager.default.removeItem(at: url(rel))
        for k in ["", "@s", "@m", "@l"] { cache.removeObject(forKey: (rel + k) as NSString) }
        changed(rel)
    }

    /// Tells the screens (a screen can open before its picture is saved, as a new mirror check does).
    private func changed(_ rel: String) {
        DispatchQueue.main.async { NotificationCenter.default.post(name: .vsImageChanged, object: rel) }
    }

    func clearCache() { cache.removeAllObjects() }

    /// A picture scaled for the screen (decoded off the main thread, kept for next time).
    func image(_ rel: String, maxEdge: Int) async -> UIImage? {
        let key = (rel + (maxEdge <= 400 ? "@s" : maxEdge <= 1000 ? "@m" : "@l")) as NSString
        if let hit = cache.object(forKey: key) { return hit }
        let u = url(rel)
        let img: UIImage? = await Task.detached(priority: .userInitiated) {
            guard let d = try? Data(contentsOf: u), let cg = ImageOps.upright(d, maxEdge: maxEdge) else { return nil }
            return UIImage(cgImage: cg)
        }.value
        if let i = img { cache.setObject(i, forKey: key) }
        return img
    }

    func cached(_ rel: String, maxEdge: Int) -> UIImage? {
        cache.object(forKey: (rel + (maxEdge <= 400 ? "@s" : maxEdge <= 1000 ? "@m" : "@l")) as NSString)
    }
}
