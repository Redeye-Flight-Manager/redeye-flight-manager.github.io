import SwiftUI
import UIKit

/// The outline of a badge: roundel, shield, square or diamond.
struct BadgeShape: Shape {
    let kind: Int

    func path(in r: CGRect) -> Path {
        var p = Path()
        switch kind {
        case 1:                                                             // shield
            p.move(to: CGPoint(x: r.minX, y: r.minY + r.height * 0.06))
            p.addQuadCurve(to: CGPoint(x: r.minX + r.width * 0.06, y: r.minY), control: CGPoint(x: r.minX, y: r.minY))
            p.addLine(to: CGPoint(x: r.maxX - r.width * 0.06, y: r.minY))
            p.addQuadCurve(to: CGPoint(x: r.maxX, y: r.minY + r.height * 0.06), control: CGPoint(x: r.maxX, y: r.minY))
            p.addLine(to: CGPoint(x: r.maxX, y: r.minY + r.height * 0.55))
            p.addQuadCurve(to: CGPoint(x: r.midX, y: r.maxY), control: CGPoint(x: r.maxX, y: r.minY + r.height * 0.88))
            p.addQuadCurve(to: CGPoint(x: r.minX, y: r.minY + r.height * 0.55), control: CGPoint(x: r.minX, y: r.minY + r.height * 0.88))
            p.closeSubpath()
        case 2:                                                             // square, corners eased
            p.addRoundedRect(in: r.insetBy(dx: r.width * 0.03, dy: r.height * 0.03), cornerSize: CGSize(width: r.width * 0.22, height: r.height * 0.22))
        case 3:                                                             // diamond
            p.move(to: CGPoint(x: r.midX, y: r.minY))
            p.addLine(to: CGPoint(x: r.maxX, y: r.midY))
            p.addLine(to: CGPoint(x: r.midX, y: r.maxY))
            p.addLine(to: CGPoint(x: r.minX, y: r.midY))
            p.closeSubpath()
        default:                                                            // roundel
            p.addEllipse(in: r)
        }
        return p
    }
}

/// An airline's emblem: a shape with a pattern across it, or the owner's own picture cut to that shape, and
/// lettering on top if wanted.
struct BadgeView: View {
    let badge: Badge
    let code: String
    var size: CGFloat = 40
    /// The owner's own logo, if they have given one.
    var photo: UIImage?

    var body: some View {
        let outline = BadgeShape(kind: badge.shape)
        let words = badge.lettering(code: code)
        ZStack {
            if let photo {
                Image(uiImage: photo).resizable().scaledToFill().frame(width: size, height: size).clipShape(outline)
            } else {
                outline.fill(Color(hex: badge.colours.first ?? "1D4E89"))
                BadgeView.pattern(badge.pattern, in: CGRect(x: 0, y: 0, width: size, height: size))
                    .fill(Color(hex: badge.colours.count > 1 ? badge.colours[1] : "F2C14E"))
                    .clipShape(outline)
            }
            outline.stroke(Color.white.opacity(0.28), lineWidth: 1)
            if badge.letters && !words.isEmpty {
                Text(words)
                    .font(.code(size * min(0.44, 1.05 / CGFloat(max(words.count, 2))), bold: true))
                    .foregroundColor(Color(hex: badge.colours.count > 2 ? badge.colours[2] : "FFFFFF"))
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .shadow(color: Color.black.opacity(photo == nil ? 0.35 : 0.55), radius: photo == nil ? 1 : 2, y: 0.5)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    static func pattern(_ pattern: Int, in r: CGRect) -> Path {
        var p = Path()
        let w = r.width, h = r.height
        func at(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: r.minX + w * x, y: r.minY + h * y) }
        switch pattern {
        case 1:                                                             // band
            p.addRect(CGRect(x: r.minX, y: r.minY + h * 0.70, width: w, height: h * 0.14))
        case 2:                                                             // slash
            p.move(to: at(0.62, 0))
            p.addLine(to: at(0.84, 0))
            p.addLine(to: at(0.38, 1))
            p.addLine(to: at(0.16, 1))
            p.closeSubpath()
        case 3:                                                             // chevron
            p.move(to: at(0, 0.62))
            p.addLine(to: at(0.5, 0.80))
            p.addLine(to: at(1, 0.62))
            p.addLine(to: at(1, 0.80))
            p.addLine(to: at(0.5, 0.98))
            p.addLine(to: at(0, 0.80))
            p.closeSubpath()
        case 4:                                                             // rising sun
            p.addEllipse(in: CGRect(x: r.minX + w * 0.2, y: r.minY + h * 0.62, width: w * 0.6, height: w * 0.6))
        case 5:                                                             // twin stripes
            p.addRect(CGRect(x: r.minX, y: r.minY + h * 0.16, width: w, height: h * 0.08))
            p.addRect(CGRect(x: r.minX, y: r.minY + h * 0.76, width: w, height: h * 0.08))
        case 6:                                                             // quarters
            p.addRect(CGRect(x: r.minX, y: r.minY, width: w / 2, height: h / 2))
            p.addRect(CGRect(x: r.midX, y: r.midY, width: w / 2, height: h / 2))
        default:
            break
        }
        return p
    }
}
