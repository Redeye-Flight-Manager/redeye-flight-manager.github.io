import SwiftUI
import UIKit

/// The first screen: the world as it is right now, the airlines saved on this device, and the way to start a new one.
struct HangarScreen: View {
    @EnvironmentObject var game: Game

    var body: some View {
        ZStack(alignment: .top) {
            Ink.deep.ignoresSafeArea()
            HeroGlobe().frame(height: 470).ignoresSafeArea(edges: .top)
            LinearGradient(colors: [Ink.deep.opacity(0), Ink.deep.opacity(0), Ink.deep], startPoint: .top, endPoint: .bottom)
                .frame(height: 470).ignoresSafeArea(edges: .top).allowsHitTesting(false)
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: -14) {
                        Wordmark()
                        Text("Your airline flies through the night.").font(.accent(20)).foregroundColor(Ink.text.opacity(0.88))
                    }
                    .padding(.top, 250)
                    Button("Start a new airline") { game.making = true }.buttonStyle(Solid())
                    if !game.saves.isEmpty {
                        Heading(text: "Your airlines", note: "saved on this device")
                        VStack(spacing: 8) {
                            ForEach(game.saves) { save in row(save) }
                        }
                    }
                }
                .padding(.horizontal, 18)
                .padding(.bottom, 30)
                .frame(maxWidth: 640, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
            .scrollIndicators(.hidden)
        }
    }

    private func row(_ save: SaveInfo) -> some View {
        HStack(spacing: 0) {
            Button { game.open(save.id) } label: {
                HStack(spacing: 12) {
                    BadgeView(badge: save.identity.badge, code: save.identity.code, size: 46, photo: game.logo(save.id))
                    VStack(alignment: .leading, spacing: 1) {
                        Text(save.identity.name).font(.ui(17, 600)).foregroundColor(Ink.text).lineLimit(1)
                        Text("\(save.mode.title) \u{00B7} \(save.routes) routes \u{00B7} \(save.hubs) hub\(save.hubs == 1 ? "" : "s")")
                            .font(.ui(13)).foregroundColor(Ink.soft).lineLimit(1)
                        Text("Last flown \(ago(save.savedAt))").font(.ui(12)).foregroundColor(Ink.soft)
                    }
                    Spacer(minLength: 4)
                }
                .padding(.leading, 12).padding(.vertical, 10)
            }
            .buttonStyle(Bare())
            RoundButton(symbol: "trash", label: "Delete \(save.identity.name)") {
                game.ask("Delete \(save.identity.name)?", "The airline and everything it has built are removed from this device. This cannot be undone.", yes: "Delete it") {
                    game.delete(save.id)
                }
            }
            .padding(.horizontal, 12)
        }
        .glass(RoundedRectangle(cornerRadius: 22, style: .continuous), tint: Ink.ground.opacity(0.4))
    }

    private func ago(_ time: Double) -> String {
        let s = max(0, Date().timeIntervalSince1970 - time)
        if s < 90 { return "just now" }
        if s < 5400 { return "\(Int(s / 60)) minutes ago" }
        if s < 172_800 { return "\(Int(s / 3600)) hours ago" }
        return "\(Int(s / 86400)) days ago"
    }
}

/// Making a new airline: name it, paint it, choose how to play and where to start.
struct MakerScreen: View {
    @EnvironmentObject var game: Game
    @State private var identity = Identity(name: "", code: "", longCode: "", callsign: "")
    @State private var codesTyped = false
    @State private var mode = Mode.casual
    @State private var rules = Rules.standard(.casual)
    @State private var hub = ""
    @State private var search = ""
    @State private var pasted = ""
    @State private var guests: [Identity] = []
    @State private var logoData: Data?
    @State private var logoImage: UIImage?
    @State private var fine = false
    @State private var painting = false

    var body: some View {
        Page {
            HStack {
                Text("A new airline").font(.head(35)).textCase(.uppercase)
                Spacer()
                RoundButton(symbol: "xmark", label: "Back") { game.making = false }
            }
            .padding(.top, 8)
            Heading(text: "Name it")
            IdentityFields(identity: named)
            Heading(text: "Paint it")
            BadgeEditor(badge: $identity.badge, code: identity.code, photo: logoImage, setPhoto: { data in
                logoData = data
                logoImage = data.flatMap { Game.trimmed($0) }
                if data != nil && logoImage == nil { game.say("That picture could not be read.") }
            })
            Heading(text: "Livery", note: identity.livery == nil ? "follows your badge" : "your own")
            LiveryCard(identity: identity, photo: logoImage)
            Button("Paint the aircraft") { painting = true }.buttonStyle(Quiet(small: true))
            Heading(text: "How to play")
            modes
            switches
            friends
            Heading(text: "Where it starts", note: hub.isEmpty ? "choose a hub" : game.code(hub))
            hubPicker
            Button("Start flying") { begin() }
                .buttonStyle(Solid(off: !ready))
                .disabled(!ready)
            if !ready {
                Text("It needs a name and a first hub.").font(.ui(13)).foregroundColor(Ink.soft)
            }
        }
        .overlay {
            if painting {
                LiverySheet(livery: Binding(get: { identity.paint }, set: { identity.livery = $0 }), airline: identity.name, code: identity.code,
                            badge: identity.badge, photo: logoImage, close: { painting = false })
            }
        }
    }

    private var ready: Bool { !identity.name.trimmingCharacters(in: .whitespaces).isEmpty && !hub.isEmpty }

    /// While the codes have not been typed by hand, they follow the name.
    private var named: Binding<Identity> {
        Binding(get: { identity }, set: { new in
            var next = new
            if new.code != identity.code || new.longCode != identity.longCode || new.callsign != identity.callsign { codesTyped = true }
            if !codesTyped && new.name != identity.name {
                let words = new.name.uppercased().split(separator: " ").map { $0.filter { $0.isLetter } }.filter { !$0.isEmpty }
                let letters = words.joined()
                next.code = words.count >= 2 ? String(words[0].prefix(1) + words[1].prefix(1)) : String(letters.prefix(2))
                next.longCode = words.count >= 3 ? words.prefix(3).map { String($0.prefix(1)) }.joined() : String(letters.prefix(3))
                next.callsign = String((words.first ?? "").prefix(12))
            }
            identity = next
        })
    }

    // MARK: the mode

    private func set(_ value: Mode) {
        mode = value
        rules = Rules.standard(value)
    }

    private var modes: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                choice("Casual", "Build at your own pace. No rival airlines.", on: mode != .competitive) { set(mode == .competitive ? .casual : mode) }
                choice("Competitive", "Race six rival airlines for the same passengers.", on: mode == .competitive) { set(.competitive) }
            }
            if mode != .competitive {
                HStack(spacing: 6) {
                    Chip(text: "Casual", on: mode == .casual) { set(.casual) }
                    Chip(text: "Realism", on: mode == .realism) { set(.realism) }
                }
            }
            Text(mode.about).font(.ui(14)).foregroundColor(Ink.soft).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func choice(_ title: String, _ about: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.head(23)).textCase(.uppercase).foregroundColor(on ? Ink.dawn : Ink.text)
                Text(about).font(.ui(13)).foregroundColor(Ink.soft).fixedSize(horizontal: false, vertical: true)
            }
            .padding(14)
            .frame(maxWidth: .infinity, minHeight: 96, alignment: .topLeading)
            .plate(on: on, radius: 20)
        }
        .buttonStyle(Bare())
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private var switches: some View {
        VStack(alignment: .leading, spacing: 14) {
            Lever(title: "Change the rules one by one", on: fine) { fine.toggle() }
            if fine {
                if mode != .competitive {
                    Lever(title: "Money without limit", note: "Nothing costs anything. A sandbox.", on: rules.unlimitedMoney) { rules.unlimitedMoney.toggle() }
                }
                if !rules.unlimitedMoney {
                    HStack(spacing: 6) {
                        Text("Start with").font(.ui(16, 500))
                        ForEach([30.0, 60.0, 150.0], id: \.self) { m in
                            Chip(text: "$\(Int(m))M", on: rules.startCash == m * 1_000_000) { rules.startCash = m * 1_000_000 }
                        }
                    }
                }
                Lever(title: "The world's other airlines", note: "Busy routes are already flown, and you have to win passengers.", on: rules.otherAirlines) { rules.otherAirlines.toggle() }
                Lever(title: "Delays and weather", on: rules.delays) { rules.delays.toggle() }
                Lever(title: "Seasons", on: rules.seasons) { rules.seasons.toggle() }
                Lever(title: "Jet streams", on: rules.jetStreams) { rules.jetStreams.toggle() }
            }
        }
    }

    private var friends: some View {
        VStack(alignment: .leading, spacing: 8) {
            Heading(text: "Got an airline code?")
            Text("Paste a code a friend sent you. Use it as your own airline, or have the computer fly it against you in a Competitive game.")
                .font(.ui(14)).foregroundColor(Ink.soft).fixedSize(horizontal: false, vertical: true)
            TypeLine(hint: "RE1\u{2026}", text: $pasted, code: true)
            HStack(spacing: 8) {
                Button("Use as mine") {
                    if let made = Exchange.identity(from: pasted) {
                        identity = made
                        codesTyped = true
                        pasted = ""
                    } else { game.say("That doesn't look like an airline code.") }
                }
                .buttonStyle(Quiet(small: true))
                Button("Add as a rival") {
                    if let made = Exchange.identity(from: pasted) {
                        if guests.count < 6 { guests.append(made) }
                        set(.competitive)
                        pasted = ""
                    } else { game.say("That doesn't look like an airline code.") }
                }
                .buttonStyle(Quiet(small: true))
            }
            ForEach(Array(guests.enumerated()), id: \.offset) { i, g in
                HStack(spacing: 10) {
                    BadgeView(badge: g.badge, code: g.code, size: 32)
                    Text(g.name).font(.ui(15, 600))
                    Spacer()
                    RoundButton(symbol: "xmark", label: "Remove \(g.name)") { guests.remove(at: i) }
                }
            }
        }
    }

    private var hubPicker: some View {
        VStack(alignment: .leading, spacing: 8) {
            TypeLine(hint: "City, airport or code", text: $search)
            ForEach(game.world.search(search, limit: 8), id: \.index) { a in
                Button { hub = a.iata } label: { AirportRow(airport: a, on: hub == a.iata, detail: "") }.buttonStyle(Bare())
            }
            Text("A bigger city has more passengers and, in Competitive, more rivals. Your first hub is free.")
                .font(.ui(13)).foregroundColor(Ink.soft).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func begin() {
        var made = identity
        made.name = made.name.trimmingCharacters(in: .whitespaces)
        if made.code.isEmpty { made.code = String(made.name.uppercased().filter { $0.isLetter }.prefix(2)) }
        if made.longCode.isEmpty { made.longCode = String(made.name.uppercased().filter { $0.isLetter }.prefix(3)) }
        if made.callsign.isEmpty { made.callsign = made.name.uppercased() }
        game.start(mode: mode, rules: rules, identity: made, hub: hub, guests: mode == .competitive ? guests : [], logo: logoData)
    }
}
