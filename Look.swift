import SwiftUI

// How the game looks. The map is the picture; everything else floats over it on Liquid Glass or sits on the
// night-blue ground behind. One warm colour, first light, marks what you press and what is picked.

enum Ink {
    /// The night-blue everything sits on.
    static let ground = Color(hex: "0A1422")
    /// The sky behind the globe.
    static let deep = Color(hex: "060C16")
    static let card = Color.white.opacity(0.07)
    static let row = Color.white.opacity(0.055)
    /// Things that are picked or pressed.
    static let raised = Color.white.opacity(0.14)
    static let line = Color.white.opacity(0.10)
    static let edge = Color.white.opacity(0.24)
    static let text = Color(hex: "F4F7FB")
    static let soft = Color(hex: "9FB0C6")
    /// Writing on top of a bright colour.
    static let dark = Color(hex: "0A1422")
    /// First light: the one accent.
    static let dawn = Color(hex: "FFA23A")
    /// What the game is doing for you.
    static let sky = Color(hex: "6CCBF5")
    static let green = Color(hex: "5ADB93")
    static let rose = Color(hex: "FF6480")
    static let gold = Color(hex: "FFD666")
    // the plain map
    static let seaMid = Color(hex: "15426B")
    static let seaRim = Color(hex: "0A2440")
    static let seaFlat = Color(hex: "0F3357")
    static let land = Color(hex: "2C5B55")
    static let coast = Color(hex: "69AC9F")
    static let lights = Color(hex: "FFE2A6")
    static let air = Color(hex: "6FB8FF")

    /// Colours an airline can be painted in.
    static let swatches = ["17233B", "1D4E89", "2456A6", "3A86C8", "0F6E6A", "2C7A4B", "7FA650", "E0A21B",
                           "F2C14E", "E07A1F", "C0392B", "B3267A", "7A1F3D", "5B3A8C", "8A8F98", "2B2B2B",
                           "F3E9D2", "FFFFFF"]

    /// An airline's colour made bright enough to show on the dark map.
    static func lifted(_ hex: String) -> Color {
        let c = Tint.lifted(hex)
        return Color(red: c.r, green: c.g, blue: c.b)
    }
}

extension Color {
    /// A colour from six letters and digits such as "2456A6".
    init(hex: String) {
        let c = Tint.parts(hex)
        self.init(red: c.r, green: c.g, blue: c.b)
    }
}

extension Font {
    /// Everyday text: Schibsted Grotesk. Weight 400 is regular, 500 medium, 600 semibold, 700 bold.
    /// It runs a little large for its size, so it is set slightly smaller than asked.
    /// Equal-width digits are left off on purpose: in this typeface that setting also widens every
    /// full stop, comma and colon to the width of a digit.
    static func ui(_ size: CGFloat, _ weight: Int = 400) -> Font {
        let name = weight >= 700 ? "SchibstedGrotesk-Bold" : weight >= 600 ? "SchibstedGrotesk-SemiBold" : weight >= 500 ? "SchibstedGrotesk-Medium" : "SchibstedGrotesk-Regular"
        return Font.custom(name, size: size * 0.94)
    }

    /// Headings, big figures and anything that should shout: Anton, a tall poster face.
    /// Its capitals are much taller than most, so it is set smaller than asked to sit level with other text.
    static func head(_ size: CGFloat) -> Font {
        Font.custom("Anton-Regular", size: size * 0.82)
    }

    /// Airport codes and flight numbers, as on a departure board. The same poster face.
    static func code(_ size: CGFloat, bold: Bool = false) -> Font {
        Font.custom("Anton-Regular", size: size * 0.82)
    }

    /// Lettering painted on an aircraft: 0 the poster face, 1 the italic, 2 plain bold. Unlike the other
    /// three this never grows with the reader's text-size setting, because it has to fit the paintwork.
    static func paint(_ face: Int, _ size: CGFloat) -> Font {
        switch face {
        case 1: return Font.custom(size >= 30 ? "BodoniModa-Italic" : "BodoniModa-MediumItalic", fixedSize: size * 1.06)
        case 2: return Font.custom("SchibstedGrotesk-Bold", fixedSize: size * 0.94)
        default: return Font.custom("Anton-Regular", fixedSize: size * 0.82)
        }
    }

    /// The quiet voice beside a heading, and anything said by a person: Bodoni Moda italic.
    static func accent(_ size: CGFloat) -> Font {
        Font.custom(size >= 30 ? "BodoniModa-Italic" : "BodoniModa-MediumItalic", size: size * 1.06)
    }
}

/// The game's name as it is written on the first screen: RED in the poster face, eye in italic.
struct Wordmark: View {
    var size: CGFloat = 76

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: size * 0.03) {
            Text("RED").font(.head(size)).foregroundColor(Ink.text)
            Text("eye").font(.accent(size * 0.94)).foregroundColor(Ink.dawn)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Redeye"))
    }
}

// Liquid Glass arrived with iOS 26 and Xcode 26 (Swift 6.2). With an older Xcode the glass code is left out
// and every panel is the frosted kind, so the project still builds.
#if compiler(>=6.2)
@available(iOS 26.0, *)
private func glassKind(_ tint: Color?, _ touch: Bool) -> Glass {
    var glass = Glass.regular
    if let tint { glass = glass.tint(tint) }
    if touch { glass = glass.interactive() }
    return glass
}
#endif

extension View {
    /// Liquid Glass behind the view, in the given shape. Before iOS 26 there is no Liquid Glass, so the same
    /// panel is a frosted blur instead.
    @ViewBuilder
    func glass<S: Shape>(_ shape: S, tint: Color? = nil, touch: Bool = false) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            self.glassEffect(glassKind(tint, touch), in: shape)
        } else {
            self.frosted(shape, tint: tint)
        }
        #else
        self.frosted(shape, tint: tint)
        #endif
    }

    /// The stand-in for glass: a blurred, slightly tinted panel with a faint bright edge.
    func frosted<S: Shape>(_ shape: S, tint: Color? = nil) -> some View {
        self.background(tint ?? Color.clear, in: shape)
            .background(.ultraThinMaterial, in: shape)
            .overlay(shape.stroke(Color.white.opacity(0.16), lineWidth: 1))
    }

    /// A soft filled panel for a row in a list. Picked rows are lit and ringed.
    func plate(on: Bool = false, radius: CGFloat = 16) -> some View {
        self.background(on ? Ink.raised : Ink.row, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).stroke(on ? Ink.dawn : Color.clear, lineWidth: 1.5))
    }
}

/// A panel that groups a few things together.
struct Card<Content: View>: View {
    var padding: CGFloat = 16
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) { content }
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Ink.card, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}

/// A heading for a group of things, with a short note at the far end if wanted.
struct Heading: View {
    let text: String
    var note: String = ""

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(text).font(.head(23)).textCase(.uppercase).foregroundColor(Ink.text).lineLimit(1).minimumScaleFactor(0.7)
            Spacer(minLength: 8)
            if !note.isEmpty { Text(note).font(.accent(15)).foregroundColor(Ink.soft).lineLimit(1) }
        }
        .padding(.top, 4)
    }
}

/// The main button: solid first-light. With `off`, it is greyed out.
struct Solid: ButtonStyle {
    var colour = Ink.dawn
    var small = false
    var off = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.head(small ? 17 : 20))
            .textCase(.uppercase)
            .foregroundColor(off ? Ink.soft : Ink.dark)
            .padding(.horizontal, small ? 14 : 20)
            .padding(.vertical, small ? 8 : 13)
            .background(off ? Ink.raised : colour, in: Capsule())
            .opacity(configuration.isPressed ? 0.7 : 1)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .contentShape(Capsule())
    }
}

/// The quieter button: a soft pill.
struct Quiet: ButtonStyle {
    var colour = Ink.text
    var small = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.ui(small ? 14 : 16, 600))
            .foregroundColor(colour)
            .padding(.horizontal, small ? 14 : 20)
            .padding(.vertical, small ? 8 : 13)
            .background(configuration.isPressed ? Ink.edge : Ink.raised, in: Capsule())
            .contentShape(Capsule())
    }
}

/// A plain press with no decoration, for rows and custom controls.
struct Bare: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(configuration.isPressed ? 0.55 : 1).contentShape(Rectangle())
    }
}

/// One of a row of choices.
struct Chip: View {
    let text: String
    let on: Bool
    var colour = Ink.text
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(text)
                .font(.ui(14, on ? 600 : 500))
                .foregroundColor(on ? Ink.dark : Ink.text)
                .padding(.horizontal, 13)
                .padding(.vertical, 7)
                .background(on ? colour : Ink.row, in: Capsule())
        }
        .buttonStyle(Bare())
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// An on-off switch with its label.
struct Lever: View {
    let title: String
    var note: String = ""
    let on: Bool
    let flip: () -> Void

    var body: some View {
        Button(action: flip) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.ui(16, 500)).foregroundColor(Ink.text)
                    if !note.isEmpty {
                        Text(note).font(.ui(13)).foregroundColor(Ink.soft).fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 8)
                ZStack(alignment: on ? .trailing : .leading) {
                    Capsule().fill(on ? Ink.dawn : Ink.raised).frame(width: 48, height: 28)
                    Circle().fill(Color.white).frame(width: 22, height: 22).padding(3)
                }
                .animation(.easeOut(duration: 0.15), value: on)
            }
        }
        .buttonStyle(Bare())
        .accessibilityLabel(title)
        .accessibilityValue(on ? "On" : "Off")
    }
}

/// A number with a minus on one side and a plus on the other.
struct PlusMinus<Label: View>: View {
    let down: () -> Void
    let up: () -> Void
    @ViewBuilder var label: Label

    var body: some View {
        HStack(spacing: 4) {
            Button(action: down) { knob("minus") }.buttonStyle(Bare()).accessibilityLabel("Less")
            label.frame(minWidth: 62).foregroundColor(Ink.text)
            Button(action: up) { knob("plus") }.buttonStyle(Bare()).accessibilityLabel("More")
        }
        .padding(4)
        .background(Ink.row, in: Capsule())
    }

    private func knob(_ symbol: String) -> some View {
        Image(systemName: symbol).font(.system(size: 14, weight: .bold)).foregroundColor(Ink.text)
            .frame(width: 34, height: 34)
            .background(Ink.raised, in: Circle())
    }
}

/// A box to type in.
struct TypeLine: View {
    let hint: String
    @Binding var text: String
    var code = false
    var capitals = false

    var body: some View {
        TextField(hint, text: $text)
            .font(code ? .code(19, bold: true) : .ui(17))
            .foregroundColor(Ink.text)
            .tint(Ink.dawn)
            .textInputAutocapitalization(capitals ? .characters : .words)
            .autocorrectionDisabled()
            .padding(.vertical, 11)
            .padding(.horizontal, 14)
            .background(Ink.row, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

/// How full a flight is: a short bar.
struct LoadBar: View {
    let value: Double
    var width: CGFloat = 54

    var body: some View {
        ZStack(alignment: .leading) {
            Capsule().fill(Ink.line)
            Capsule().fill(value > 0.75 ? Ink.green : value > 0.55 ? Ink.gold : Ink.rose).frame(width: max(5, width * CGFloat(min(max(value, 0), 1))))
        }
        .frame(width: width, height: 5)
        .accessibilityLabel("Load \(Fmt.percent(value))")
    }
}

/// A label over a value, for the small facts on a card.
struct Fact: View {
    let label: String
    let value: String
    var colour = Ink.text

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(label).font(.ui(12)).foregroundColor(Ink.soft).lineLimit(1)
            Text(value).font(.head(22)).foregroundColor(colour).lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// A round button with a symbol, for closing a panel and the like.
struct RoundButton: View {
    let symbol: String
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 14, weight: .bold)).foregroundColor(Ink.text)
                .frame(width: 34, height: 34)
                .background(Ink.raised, in: Circle())
        }
        .buttonStyle(Bare())
        .accessibilityLabel(label)
    }
}

/// A glass panel that slides up over the screen, with its own title and a way to close it.
struct Slip<Content: View>: View {
    let title: String
    let close: () -> Void
    @ViewBuilder var content: Content

    var body: some View {
        ZStack(alignment: .bottom) {
            Color.black.opacity(0.5).ignoresSafeArea().onTapGesture(perform: close)
            VStack(spacing: 0) {
                HStack(alignment: .center) {
                    Text(title).font(.head(27)).textCase(.uppercase).foregroundColor(Ink.text).lineLimit(1).minimumScaleFactor(0.7)
                    Spacer(minLength: 8)
                    RoundButton(symbol: "xmark", label: "Close", action: close)
                }
                .padding(.horizontal, 20).padding(.top, 18).padding(.bottom, 10)
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) { content }
                        .padding(.horizontal, 20)
                        .padding(.top, 6)
                        .padding(.bottom, 44)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .scrollIndicators(.hidden)
                .scrollDismissesKeyboard(.interactively)
            }
            .frame(maxWidth: 620)
            .glass(UnevenRoundedRectangle(topLeadingRadius: 32, topTrailingRadius: 32, style: .continuous), tint: Ink.ground.opacity(0.74))
            .padding(.top, 56)
            .ignoresSafeArea(edges: .bottom)
        }
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }
}

/// Wraps things onto as many lines as they need, like words in a paragraph.
struct Flow: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 320
        var x: CGFloat = 0, y: CGFloat = 0, line: CGFloat = 0
        for s in subviews {
            let size = s.sizeThatFits(.unspecified)
            if x > 0 && x + size.width > width {
                x = 0
                y += line + spacing
                line = 0
            }
            x += size.width + spacing
            line = max(line, size.height)
        }
        return CGSize(width: width, height: y + line)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, line: CGFloat = 0
        for s in subviews {
            let size = s.sizeThatFits(.unspecified)
            if x > bounds.minX && x + size.width > bounds.maxX {
                x = bounds.minX
                y += line + spacing
                line = 0
            }
            s.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            line = max(line, size.height)
        }
    }
}
