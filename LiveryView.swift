import SwiftUI
import UIKit

/// The game's aircraft in an airline's livery, seen from the side with the nose to the left.
/// It replays the plain shapes worked out by `AircraftArt`, so what is drawn here is what was checked.
struct LiveryView: View {
    let livery: Livery
    let airline: String
    let code: String
    let badge: Badge
    /// The owner's own logo, used on the tail in place of the drawn badge.
    var photo: UIImage?

    var body: some View {
        Canvas { context, size in
            let pic = AircraftArt.picture(livery, airline: airline, code: code)
            let k = min(size.width / CGFloat(LiveryPicture.width), size.height / CGFloat(LiveryPicture.height))
            let ox = (size.width - CGFloat(LiveryPicture.width) * k) / 2
            let oy = (size.height - CGFloat(LiveryPicture.height) * k) / 2
            func at(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: ox + CGFloat(x) * k, y: oy + CGFloat(y) * k) }
            func outline(_ segs: [Seg]) -> Path {
                var p = Path()
                for seg in segs {
                    switch seg {
                    case .move(let x, let y): p.move(to: at(x, y))
                    case .line(let x, let y): p.addLine(to: at(x, y))
                    case .quad(let cx, let cy, let x, let y): p.addQuadCurve(to: at(x, y), control: at(cx, cy))
                    case .curve(let ax, let ay, let bx, let by, let x, let y): p.addCurve(to: at(x, y), control1: at(ax, ay), control2: at(bx, by))
                    case .close: p.closeSubpath()
                    }
                }
                return p
            }
            let clips = pic.clips.map { outline($0) }
            func paint(_ patch: Patch) {
                var layer = context
                if patch.clip > 0 && patch.clip < clips.count { layer.clip(to: clips[patch.clip]) }
                let colour = Color(hex: patch.colour)
                let shading: GraphicsContext.Shading
                if patch.fadeFrom != 0 || patch.fadeTo != 0 {
                    shading = .linearGradient(Gradient(colors: [colour.opacity(patch.alpha), colour.opacity(patch.fadeAlpha)]),
                                              startPoint: at(0, patch.fadeFrom), endPoint: at(0, patch.fadeTo))
                } else {
                    shading = .color(colour.opacity(patch.alpha))
                }
                if patch.line > 0 {
                    layer.stroke(outline(patch.path), with: shading, style: StrokeStyle(lineWidth: CGFloat(patch.line) * k, lineJoin: .round))
                } else {
                    layer.fill(outline(patch.path), with: shading)
                }
            }

            for patch in pic.under { paint(patch) }
            for words in pic.words {
                var layer = context
                if words.clip > 0 && words.clip < clips.count { layer.clip(to: clips[words.clip]) }
                let shown = words.face == 0 ? words.text.uppercased() : words.text
                let text = layer.resolve(Text(shown).font(.paint(words.face, CGFloat(words.size) * k)).foregroundColor(Color(hex: words.colour)))
                let room = CGSize(width: 4000, height: 400)
                let rise = text.firstBaseline(in: room)
                let start = at(words.x, words.y)
                // the letters stand on their line; where they start depends on which end is pinned
                layer.draw(text, at: CGPoint(x: start.x, y: start.y - rise), anchor: words.anchor == 1 ? .top : words.anchor == 2 ? .topTrailing : .topLeading)
            }
            for patch in pic.over { paint(patch) }

            if pic.badgeOnTail {
                let side = CGFloat(pic.tailSize) * k
                let centre = at(pic.tailX, pic.tailY)
                let box = CGRect(x: centre.x - side / 2, y: centre.y - side / 2, width: side, height: side)
                let shape = BadgeShape(kind: badge.shape).path(in: box)
                var inside = context
                inside.clip(to: shape)
                if let photo {
                    inside.draw(Image(uiImage: photo), in: box)
                } else {
                    inside.fill(shape, with: .color(Color(hex: badge.colours.first ?? "1D4E89")))
                    inside.fill(BadgeView.pattern(badge.pattern, in: box), with: .color(Color(hex: badge.colours.count > 1 ? badge.colours[1] : "F2C14E")))
                }
                context.stroke(shape, with: .color(Color.white.opacity(0.28)), lineWidth: max(0.5, k))
                let letters = badge.lettering(code: code)
                if badge.letters && !letters.isEmpty && photo == nil {
                    let size = side * min(0.44, 1.05 / CGFloat(max(letters.count, 2)))
                    context.draw(Text(letters).font(.paint(0, size)).foregroundColor(Color(hex: badge.colours.count > 2 ? badge.colours[2] : "FFFFFF")), at: centre, anchor: .center)
                }
            }
        }
        .aspectRatio(CGFloat(LiveryPicture.width / LiveryPicture.height), contentMode: .fit)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("An aircraft in the colours of \(airline)"))
    }
}
