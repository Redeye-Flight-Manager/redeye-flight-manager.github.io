import Foundation

/// One step of an outline.
enum Seg {
    case move(Double, Double)
    case line(Double, Double)
    /// A curve with one control point: control, then end.
    case quad(Double, Double, Double, Double)
    /// A curve with two control points: first control, second control, then end.
    case curve(Double, Double, Double, Double, Double, Double)
    case close
}

/// A filled or stroked shape in the aircraft picture.
struct Patch {
    var path: [Seg]
    var colour: String
    var alpha = 1.0
    /// 0 drawn freely, 1 kept inside the fuselage, 2 inside the fin, 3 inside the engine.
    var clip = 0
    /// Drawn as a line of this width instead of filled, when above zero.
    var line = 0.0
    /// A fade down the picture, from `alpha` at `fadeFrom` to `fadeAlpha` at `fadeTo`. Not used when both are zero.
    var fadeFrom = 0.0
    var fadeTo = 0.0
    var fadeAlpha = 0.0
}

/// Lettering on the aircraft.
struct Words {
    var text: String
    var x: Double
    /// The line the letters stand on.
    var y: Double
    var size: Double
    var colour: String
    /// 0 poster capitals, 1 italic, 2 plain
    var face: Int
    /// 0 starts at x, 1 centred on x, 2 ends at x
    var anchor: Int
    var clip: Int
}

/// Everything needed to draw one aircraft in one livery, as plain shapes in a box 1000 wide and 250 high.
/// The nose points left. The screen and the picture tool both draw from this, so they cannot disagree.
struct LiveryPicture {
    static let width = 1000.0
    static let height = 250.0

    /// Outlines to keep paint inside: index 1 the fuselage, 2 the fin, 3 the engine. Index 0 is empty.
    var clips: [[Seg]] = []
    /// Drawn first: fin, fuselage and their paint.
    var under: [Patch] = []
    /// Lettering, drawn over the paint and under the windows.
    var words: [Words] = []
    /// Drawn last: shading, windows, doors, wing and engine.
    var over: [Patch] = []
    /// 0 nothing, 1 the badge goes in the box below.
    var badgeOnTail = false
    var tailX = 838.0
    var tailY = 72.0
    var tailSize = 58.0
}

/// The game's one aircraft, drawn from the side. It is the game's own design, not a real type: a twin-engined
/// airliner for the standard 170-seat flight.
enum AircraftArt {
    // MARK: the outlines

    static let fuselage: [Seg] = [
        .move(36, 170),
        .curve(44, 148, 84, 124, 128, 113),
        .curve(150, 108, 170, 106, 192, 106),
        .line(690, 106),
        .curve(790, 106, 900, 116, 966, 138),
        .quad(973, 141, 966, 146),
        .curve(880, 172, 780, 194, 650, 194),
        .line(160, 194),
        .curve(100, 194, 50, 188, 36, 170),
        .close,
    ]

    static let fin: [Seg] = [
        .move(694, 120),
        .line(694, 107),
        .quad(742, 104, 762, 86),
        .line(846, 18),
        .quad(852, 13, 862, 13),
        .line(904, 13),
        .quad(913, 13, 912, 22),
        .line(900, 124),
        .close,
    ]

    static let tailplane: [Seg] = [
        .move(812, 141),
        .line(905, 132),
        .quad(948, 129, 956, 134),
        .quad(958, 139, 950, 140),
        .line(852, 151),
        .close,
    ]

    static let wing: [Seg] = [
        .move(386, 186),
        .line(618, 154),
        .line(654, 157),
        .line(594, 198),
        .quad(480, 202, 386, 186),
        .close,
    ]

    static let winglet: [Seg] = [
        .move(618, 154),
        .line(654, 157),
        .line(673, 121),
        .quad(669, 117, 663, 119),
        .close,
    ]

    static let fairing: [Seg] = [
        .move(360, 193),
        .quad(500, 212, 640, 193),
        .close,
    ]

    static let engine: [Seg] = [
        .move(322, 196),
        .curve(322, 186, 330, 182, 344, 182),
        .line(416, 182),
        .curve(436, 183, 448, 190, 454, 199),
        .line(454, 209),
        .curve(446, 220, 434, 228, 414, 228),
        .line(344, 228),
        .curve(330, 228, 322, 224, 322, 214),
        .close,
    ]

    static let exhaust: [Seg] = [.move(452, 197), .line(480, 203), .line(452, 211), .close]
    static let pylon: [Seg] = [.move(394, 184), .line(452, 184), .line(470, 178), .line(416, 174), .close]
    static let glass: [Seg] = [.move(94, 136), .line(126, 119), .line(154, 115), .line(158, 131), .line(114, 138), .close]

    private static func box(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ r: Double = 0) -> [Seg] {
        if r <= 0 { return [.move(x, y), .line(x + w, y), .line(x + w, y + h), .line(x, y + h), .close] }
        return [.move(x + r, y), .line(x + w - r, y), .quad(x + w, y, x + w, y + r), .line(x + w, y + h - r),
                .quad(x + w, y + h, x + w - r, y + h), .line(x + r, y + h), .quad(x, y + h, x, y + h - r),
                .line(x, y + r), .quad(x, y, x + r, y), .close]
    }

    /// Where the doors are, so windows leave room for them: left edge and width.
    private static let doors: [(x: Double, w: Double, tall: Bool)] = [(186, 20, true), (452, 11, false), (474, 11, false), (712, 19, true)]

    // MARK: the paint

    /// The shapes of a paint scheme, to be kept inside the fuselage.
    private static func scheme(_ l: Livery) -> [Patch] {
        switch l.scheme {
        case 1:                                                             // a band through the windows, a pinstripe under it
            return [Patch(path: box(0, 131.5, 1000, 21), colour: l.accent, clip: 1),
                    Patch(path: box(0, 156.5, 1000, 4), colour: l.second, clip: 1)]
        case 2:                                                             // the belly, with a pinstripe above it
            return [Patch(path: box(0, 170, 1000, 60), colour: l.accent, clip: 1),
                    Patch(path: box(0, 163, 1000, 4), colour: l.second, clip: 1)]
        case 3:                                                             // a sweep from the belly up to the tail
            return [Patch(path: [.move(300, 206), .curve(500, 198, 660, 172, 772, 96), .line(1000, 96), .line(1000, 260), .line(300, 260), .close], colour: l.accent, clip: 1),
                    Patch(path: [.move(262, 206), .curve(474, 198, 632, 172, 742, 96)], colour: l.second, clip: 1, line: 7)]
        case 4:                                                             // two ribbons leaning with the fin
            return [Patch(path: [.move(634, 96), .line(706, 96), .line(622, 206), .line(550, 206), .close], colour: l.accent, clip: 1),
                    Patch(path: [.move(724, 96), .line(752, 96), .line(668, 206), .line(640, 206), .close], colour: l.second, clip: 1)]
        case 5:                                                             // a painted nose with a leaning edge
            return [Patch(path: [.move(0, 96), .line(262, 96), .line(202, 206), .line(0, 206), .close], colour: l.accent, clip: 1),
                    Patch(path: [.move(276, 96), .line(292, 96), .line(232, 206), .line(216, 206), .close], colour: l.second, clip: 1)]
        case 6:                                                             // a wave along the lower half
            return [Patch(path: [.move(0, 260), .line(0, 174), .curve(150, 154, 300, 190, 480, 172), .curve(640, 156, 780, 178, 1000, 154), .line(1000, 260), .close], colour: l.accent, clip: 1),
                    Patch(path: [.move(0, 165), .curve(150, 145, 300, 181, 480, 163), .curve(640, 147, 780, 169, 1000, 145)], colour: l.second, clip: 1, line: 4)]
        default:
            return []
        }
    }

    // MARK: the whole picture

    /// The aircraft in a livery. `airline` is the name used when the livery has no words of its own, and
    /// `code` is the ticket code, for a tail that carries it.
    static func picture(_ l: Livery, airline: String, code: String) -> LiveryPicture {
        var pic = LiveryPicture()
        pic.clips = [[], fuselage, fin, engine]
        let ink = "0B1524"
        let metal = "C3CAD4"

        // the fin, behind the fuselage
        pic.under.append(Patch(path: fin, colour: l.tail))
        if l.tailMark == 3 {
            pic.under.append(Patch(path: box(680, 46, 260, 18), colour: l.second, clip: 2))
            pic.under.append(Patch(path: box(680, 70, 260, 8), colour: l.body, clip: 2))
        }
        pic.under.append(Patch(path: [.move(866, 15), .line(858, 122)], colour: ink, alpha: 0.2, line: 1.2))            // the rudder's hinge
        pic.under.append(Patch(path: fin, colour: ink, alpha: 0.55, line: 1.4))

        // the fuselage and its paint
        pic.under.append(Patch(path: fuselage, colour: l.body))
        pic.under.append(contentsOf: scheme(l))

        // lettering
        if l.titleOn {
            let text = l.words(airline: airline)
            if !text.isEmpty {
                let step = min(max(l.titleSize, 0), 2), place = min(max(l.titlePlace, 0), 2)
                pic.words.append(Words(text: text, x: [222.0, 452.0, 700.0][place], y: [128.0, 129.5, 171.0][step], size: [20.0, 30.0, 58.0][step],
                                       colour: l.titleColour, face: l.titleFace, anchor: place, clip: 1))
            }
        }
        let name = l.name.trimmingCharacters(in: .whitespaces)
        if !name.isEmpty {
            pic.words.append(Words(text: name, x: 98, y: 159, size: 11, colour: l.titleColour, face: 1, anchor: 0, clip: 1))
        }
        if l.tailMark == 2, !code.isEmpty {
            let onTail = Tint.light(l.tail) > 0.6 ? l.accent : (Tint.light(l.second) > 0.45 ? l.second : "FFFFFF")
            pic.words.append(Words(text: String(code.prefix(3)), x: 836, y: 94, size: 58, colour: onTail, face: 0, anchor: 1, clip: 2))
        }
        pic.badgeOnTail = l.tailMark == 1

        // light from above, shade underneath
        pic.over.append(Patch(path: box(0, 96, 1000, 44), colour: "FFFFFF", alpha: 0.22, clip: 1, fadeFrom: 106, fadeTo: 132, fadeAlpha: 0))
        pic.over.append(Patch(path: box(0, 150, 1000, 70), colour: "000000", alpha: 0, clip: 1, fadeFrom: 158, fadeTo: 196, fadeAlpha: 0.28))

        // windows, skipping the doors
        var x = 216.0
        while x < 704 {
            let blocked = doors.contains { x + 6 > $0.x - 3 && x < $0.x + $0.w + 3 }
            if !blocked {
                pic.over.append(Patch(path: box(x, 134, 6, 10.5, 2.4), colour: "16202E"))
                pic.over.append(Patch(path: box(x, 134, 6, 10.5, 2.4), colour: "FFFFFF", alpha: 0.28, line: 0.7))
            }
            x += 12.6
        }
        for d in doors {
            pic.over.append(Patch(path: d.tall ? box(d.x, 124, d.w, 54, 4) : box(d.x, 129, d.w, 21, 3), colour: ink, alpha: 0.38, line: 1.1))
        }
        pic.over.append(Patch(path: glass, colour: "121C29"))
        pic.over.append(Patch(path: [.move(126, 119), .line(131, 136)], colour: "FFFFFF", alpha: 0.3, line: 1))
        pic.over.append(Patch(path: [.move(98, 135.5), .line(126, 120.5)], colour: "FFFFFF", alpha: 0.22, line: 1))
        pic.over.append(Patch(path: fuselage, colour: ink, alpha: 0.6, line: 1.5))

        // the near tailplane, then the belly fairing, wing and engine in front
        pic.over.append(Patch(path: tailplane, colour: metal))
        pic.over.append(Patch(path: tailplane, colour: ink, alpha: 0.5, line: 1.2))
        pic.over.append(Patch(path: fairing, colour: "AEB6C2"))
        pic.over.append(Patch(path: pylon, colour: "9AA3B0"))
        pic.over.append(Patch(path: wing, colour: metal))
        pic.over.append(Patch(path: [.move(386, 186), .quad(480, 202, 594, 198), .line(654, 157)], colour: ink, alpha: 0.32, line: 3))   // the wing's shaded lower edge
        pic.over.append(Patch(path: wing, colour: ink, alpha: 0.5, line: 1.2))
        pic.over.append(Patch(path: winglet, colour: l.accent))
        pic.over.append(Patch(path: winglet, colour: ink, alpha: 0.5, line: 1.2))
        pic.over.append(Patch(path: exhaust, colour: "6E7784"))
        pic.over.append(Patch(path: engine, colour: l.engine))
        pic.over.append(Patch(path: box(314, 176, 18, 60), colour: "DDE2E8", clip: 3))                                    // the bright lip of the intake
        pic.over.append(Patch(path: [.move(372, 182), .line(372, 228)], colour: ink, alpha: 0.18, clip: 3, line: 1))          // a panel line
        pic.over.append(Patch(path: box(300, 176, 200, 60), colour: "FFFFFF", alpha: 0.2, clip: 3, fadeFrom: 182, fadeTo: 198, fadeAlpha: 0))
        pic.over.append(Patch(path: box(300, 176, 200, 60), colour: "000000", alpha: 0, clip: 3, fadeFrom: 204, fadeTo: 228, fadeAlpha: 0.3))
        pic.over.append(Patch(path: engine, colour: ink, alpha: 0.6, line: 1.4))
        return pic
    }
}
