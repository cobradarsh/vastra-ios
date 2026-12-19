import SwiftUI
import UIKit

/// The app's own line icons, drawn on a 24-point grid: a mirror, a hanger, the four kinds of piece, a sparkle.
enum Glyph: String, CaseIterable {
    case mirror, hanger, sparkle, shirt, trousers, shoe, watch

    static func of(_ c: Category) -> Glyph {
        switch c {
        case .upper: return .shirt
        case .lower: return .trousers
        case .footwear: return .shoe
        case .accessory: return .watch
        }
    }

    func path(in rect: CGRect) -> Path {
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: rect.minX + x / 24 * rect.width, y: rect.minY + y / 24 * rect.height)
        }
        var path = Path()
        switch self {
        case .mirror:
            path.move(to: p(6, 20.5))
            path.addLine(to: p(6, 9))
            path.addCurve(to: p(12, 3), control1: p(6, 5.6), control2: p(8.7, 3))
            path.addCurve(to: p(18, 9), control1: p(15.3, 3), control2: p(18, 5.6))
            path.addLine(to: p(18, 20.5))
            path.closeSubpath()
            path.move(to: p(3.8, 20.5))
            path.addLine(to: p(20.2, 20.5))
            path.move(to: p(9.2, 12.6))
            path.addLine(to: p(13.4, 7.4))
            path.move(to: p(9.2, 16.2))
            path.addLine(to: p(11.2, 13.8))
        case .hanger:
            path.move(to: p(12, 8.6))
            path.addLine(to: p(12, 7.3))
            path.addCurve(to: p(14.1, 4.9), control1: p(13.3, 7.0), control2: p(14.1, 6.1))
            path.addCurve(to: p(12, 2.8), control1: p(14.1, 3.7), control2: p(13.2, 2.8))
            path.addCurve(to: p(9.9, 4.6), control1: p(10.8, 2.8), control2: p(9.9, 3.6))
            path.move(to: p(12, 8.6))
            path.addLine(to: p(2.6, 16.2))
            path.addQuadCurve(to: p(3.6, 18), control: p(2.0, 18))
            path.addLine(to: p(20.4, 18))
            path.addQuadCurve(to: p(21.4, 16.2), control: p(22.0, 18))
            path.closeSubpath()
        case .sparkle:
            path.move(to: p(11, 3))
            path.addQuadCurve(to: p(19, 11), control: p(12.1, 9.9))
            path.addQuadCurve(to: p(11, 19), control: p(12.1, 12.1))
            path.addQuadCurve(to: p(3, 11), control: p(9.9, 12.1))
            path.addQuadCurve(to: p(11, 3), control: p(9.9, 9.9))
            path.closeSubpath()
            path.move(to: p(18.5, 15.5))
            path.addQuadCurve(to: p(21.5, 18.5), control: p(18.9, 18.1))
            path.addQuadCurve(to: p(18.5, 21.5), control: p(18.9, 18.9))
            path.addQuadCurve(to: p(15.5, 18.5), control: p(18.1, 18.9))
            path.addQuadCurve(to: p(18.5, 15.5), control: p(18.1, 18.1))
            path.closeSubpath()
        case .shirt:
            path.move(to: p(9, 3.6))
            path.addQuadCurve(to: p(15, 3.6), control: p(12, 6.6))
            path.addLine(to: p(20.8, 6.8))
            path.addLine(to: p(19.2, 11.4))
            path.addLine(to: p(16.9, 10.5))
            path.addLine(to: p(16.9, 20.6))
            path.addLine(to: p(7.1, 20.6))
            path.addLine(to: p(7.1, 10.5))
            path.addLine(to: p(4.8, 11.4))
            path.addLine(to: p(3.2, 6.8))
            path.closeSubpath()
        case .trousers:
            path.move(to: p(6.4, 3.4))
            path.addLine(to: p(17.6, 3.4))
            path.addLine(to: p(19.2, 20.8))
            path.addLine(to: p(14.6, 20.8))
            path.addLine(to: p(12, 9.4))
            path.addLine(to: p(9.4, 20.8))
            path.addLine(to: p(4.8, 20.8))
            path.closeSubpath()
            path.move(to: p(6.2, 5.9))
            path.addLine(to: p(17.8, 5.9))
        case .shoe:
            path.move(to: p(2.6, 18.2))
            path.addLine(to: p(2.6, 8.8))
            path.addLine(to: p(7.6, 8.8))
            path.addQuadCurve(to: p(11.2, 11.4), control: p(8.6, 11.6))
            path.addLine(to: p(15.2, 12.6))
            path.addCurve(to: p(21.4, 15.8), control1: p(18.8, 13.3), control2: p(21.4, 14.0))
            path.addLine(to: p(21.4, 18.2))
            path.closeSubpath()
            path.move(to: p(2.6, 15.6))
            path.addLine(to: p(21.4, 15.6))
            path.move(to: p(12.4, 11.8))
            path.addLine(to: p(13.4, 9.9))
        case .watch:
            path.addEllipse(in: CGRect(origin: p(6.5, 6.5), size: CGSize(width: 11 / 24 * rect.width, height: 11 / 24 * rect.height)))
            path.move(to: p(9.2, 6.9))
            path.addLine(to: p(9.8, 2.6))
            path.addLine(to: p(14.2, 2.6))
            path.addLine(to: p(14.8, 6.9))
            path.move(to: p(9.2, 17.1))
            path.addLine(to: p(9.8, 21.4))
            path.addLine(to: p(14.2, 21.4))
            path.addLine(to: p(14.8, 17.1))
            path.move(to: p(12, 12))
            path.addLine(to: p(12, 9.4))
            path.move(to: p(12, 12))
            path.addLine(to: p(13.9, 13.1))
        }
        return path
    }

    /// The icon as a template picture (for the tab bar, which tints it).
    func image(size: CGFloat = 26, line: CGFloat = 1.7) -> UIImage {
        let r = UIGraphicsImageRenderer(size: CGSize(width: size, height: size))
        let img = r.image { ctx in
            let cg = ctx.cgContext
            let inset = line / 2 + 0.5
            cg.addPath(path(in: CGRect(x: inset, y: inset, width: size - inset * 2, height: size - inset * 2)).cgPath)
            cg.setStrokeColor(UIColor.black.cgColor)
            cg.setLineWidth(line)
            cg.setLineCap(.round)
            cg.setLineJoin(.round)
            cg.strokePath()
        }
        return img.withRenderingMode(.alwaysTemplate)
    }
}

/// A line icon in the current colour.
struct GlyphView: View {
    let glyph: Glyph
    var line: CGFloat = 1.6

    var body: some View {
        GeometryReader { g in
            let side = min(g.size.width, g.size.height)
            let s = line * side / 24
            glyph.path(in: CGRect(x: (g.size.width - side) / 2 + s / 2, y: (g.size.height - side) / 2 + s / 2,
                                  width: side - s, height: side - s))
                .stroke(style: StrokeStyle(lineWidth: s, lineCap: .round, lineJoin: .round))
        }
        .aspectRatio(1, contentMode: .fit)
    }
}
