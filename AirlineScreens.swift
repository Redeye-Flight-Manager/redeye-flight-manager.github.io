import SwiftUI
import UIKit
import PhotosUI
import UniformTypeIdentifiers

/// Designing an airline's badge: its shape, a pattern and colours or your own logo picture, and the text on it.
struct BadgeEditor: View {
    @Binding var badge: Badge
    let code: String
    /// The owner's own logo, if one has been chosen.
    let photo: UIImage?
    /// Called with a new picture's data, or nil to take the logo away.
    let setPhoto: (Data?) -> Void
    @State private var chosen: PhotosPickerItem?
    @State private var filing = false

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            BadgeView(badge: badge, code: code, size: 92, photo: photo)
            VStack(alignment: .leading, spacing: 8) {
                Flow {
                    ForEach(Badge.shapeNames.indices, id: \.self) { i in
                        Chip(text: Badge.shapeNames[i], on: badge.shape == i) { badge.shape = i }
                    }
                }
                if photo == nil {
                    Flow {
                        ForEach(Badge.patternNames.indices, id: \.self) { i in
                            Chip(text: Badge.patternNames[i], on: badge.pattern == i, colour: Ink.sky) { badge.pattern = i }
                        }
                    }
                }
            }
        }
        logo
        lettering
        if photo == nil {
            swatches("Field", 0)
            swatches("Pattern", 1)
        }
        if badge.letters { swatches("Text colour", 2) }
    }

    private var logo: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Your own logo").font(.ui(16, 500))
            Text("Use a picture as the badge. It is cut to the shape you pick and stays on this device.")
                .font(.ui(13)).foregroundColor(Ink.soft).fixedSize(horizontal: false, vertical: true)
            Flow(spacing: 8) {
                PhotosPicker(selection: $chosen, matching: .images) {
                    Text(photo == nil ? "Choose a photo" : "Change photo").font(.head(17)).textCase(.uppercase).foregroundColor(Ink.dark)
                        .padding(.horizontal, 14).padding(.vertical, 8).background(Ink.dawn, in: Capsule())
                }
                Button("Choose a file") { filing = true }.buttonStyle(Quiet(small: true))
                if photo != nil {
                    Button("Remove logo") { setPhoto(nil) }.buttonStyle(Quiet(colour: Ink.rose, small: true))
                }
            }
        }
        .onChange(of: chosen) { _, item in
            guard let item else { return }
            Task { @MainActor in
                if let data = try? await item.loadTransferable(type: Data.self) { setPhoto(data) }
                chosen = nil
            }
        }
        .fileImporter(isPresented: $filing, allowedContentTypes: [UTType.image]) { result in
            guard case .success(let url) = result else { return }
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            if let data = try? Data(contentsOf: url) { setPhoto(data) }
        }
    }

    private var lettering: some View {
        VStack(alignment: .leading, spacing: 8) {
            Lever(title: "Text on the badge", on: badge.letters) { badge.letters.toggle() }
            if badge.letters {
                TypeLine(hint: "Up to five characters. Empty uses \(code.isEmpty ? "your code" : code)", text: Binding(
                    get: { badge.text ?? "" },
                    set: { badge.text = $0.isEmpty ? nil : String($0.uppercased().prefix(5)) }), code: true, capitals: true)
            }
        }
    }

    private func swatches(_ label: String, _ slot: Int) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label).font(.ui(13)).foregroundColor(Ink.soft)
            Flow(spacing: 6) {
                ForEach(Ink.swatches, id: \.self) { hex in
                    Swatch(hex: hex, on: badge.colours.count > slot && badge.colours[slot] == hex) {
                        while badge.colours.count <= slot { badge.colours.append("FFFFFF") }
                        badge.colours[slot] = hex
                    }
                }
            }
        }
    }
}

/// One dot of colour to choose.
struct Swatch: View {
    let hex: String
    let on: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Circle().fill(Color(hex: hex)).frame(width: 28, height: 28)
                .overlay(Circle().stroke(Color.white.opacity(0.25), lineWidth: 1))
                .padding(3)
                .overlay(Circle().stroke(on ? Ink.dawn : Color.clear, lineWidth: 2))
        }
        .buttonStyle(Bare())
        .accessibilityLabel("Colour \(hex)")
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// The names and codes of an airline, as boxes to type in.
struct IdentityFields: View {
    @Binding var identity: Identity

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            field("Name") { TypeLine(hint: "Airline name", text: limited(\.name, 40, upper: false)) }
            HStack(alignment: .top, spacing: 10) {
                field("Ticket code") { TypeLine(hint: "AB", text: limited(\.code, 2, upper: true), code: true, capitals: true) }.frame(width: 82)
                field("Radio code") { TypeLine(hint: "ABC", text: limited(\.longCode, 3, upper: true), code: true, capitals: true) }.frame(width: 86)
                field("Callsign") { TypeLine(hint: "SPOKEN NAME", text: limited(\.callsign, 16, upper: true), code: true, capitals: true) }
            }
            field("About it, in a line or two") { TypeLine(hint: "Optional", text: limited(\.about, 240, upper: false)) }
        }
    }

    private func field<Content: View>(_ label: String, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(label).font(.ui(13)).foregroundColor(Ink.soft)
            content()
        }
    }

    private func limited(_ path: WritableKeyPath<Identity, String>, _ count: Int, upper: Bool) -> Binding<String> {
        Binding(get: { identity[keyPath: path] },
                set: { identity[keyPath: path] = String((upper ? $0.uppercased() : $0).prefix(count)) })
    }
}

/// The airline's own page: its name and badge, its code to share, and the game's settings.
struct MeSheet: View {
    @EnvironmentObject var game: Game

    var body: some View {
        if let state = game.state {
            let identity = Binding(get: { game.state?.player.identity ?? state.player.identity }, set: { new in game.rename { $0 = new } })
            Slip(title: "Airline and settings", close: { game.show(nil) }) {
                IdentityFields(identity: identity)
                Heading(text: "Badge")
                BadgeEditor(badge: Binding(get: { identity.wrappedValue.badge }, set: { new in game.rename { $0.badge = new } }),
                            code: state.player.identity.code, photo: game.logo(state.id), setPhoto: { game.setLogo($0, for: state.id) })
                Heading(text: "Livery", note: "how your aircraft are painted")
                LiveryCard(identity: state.player.identity, photo: game.logo(state.id))
                Button("Paint the aircraft") { game.show(.livery) }.buttonStyle(Solid(small: true))
                share(state)
                display
                realism(state)
                Heading(text: "The clock")
                Text("One second is one second: a five-hour flight takes five hours, and the airline keeps flying while the app is closed. The button at the top right speeds the clock up while you watch: 60\u{00D7} is an hour a minute, 3600\u{00D7} is a day in 24 seconds.")
                    .font(.ui(14)).foregroundColor(Ink.soft).fixedSize(horizontal: false, vertical: true)
                Button("Back to the hangar") { game.leave() }.buttonStyle(Quiet())
                credits
            }
        }
    }

    private func share(_ state: GameState) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Heading(text: "Share")
            Text("Your airline's design fits in a line of text. Send it to a friend and they can fly against it, or paste it to start the same airline on another device. The livery travels with it; an uploaded logo does not.")
                .font(.ui(14)).foregroundColor(Ink.soft).fixedSize(horizontal: false, vertical: true)
            Flow(spacing: 8) {
                Button("Copy airline code") {
                    UIPasteboard.general.string = Exchange.text(for: state.player.identity)
                    game.say("Airline code copied.")
                }
                .buttonStyle(Solid(small: true))
                Button("Copy timetable for a spreadsheet") {
                    UIPasteboard.general.string = game.sim.csv(state, 0)
                    game.say("Timetable copied. Paste it into a spreadsheet.")
                }
                .buttonStyle(Quiet(small: true))
            }
        }
    }

    private var display: some View {
        VStack(alignment: .leading, spacing: 8) {
            Heading(text: "Money shown in")
            Flow {
                ForEach(Currency.all, id: \.code) { c in
                    Chip(text: c.code, on: game.currency == c) { game.currency = c }
                }
            }
            Text("The game counts in US dollars. Other currencies use fixed rates that are not kept up to date.")
                .font(.ui(13)).foregroundColor(Ink.soft).fixedSize(horizontal: false, vertical: true)
            Heading(text: "Airport codes")
            Flow {
                Chip(text: "Three letters (IATA)", on: !game.longCodes) { game.longCodes = false }
                Chip(text: "Four letters (ICAO)", on: game.longCodes) { game.longCodes = true }
            }
            Heading(text: "Your routes on the map")
            Flow(spacing: 6) {
                Chip(text: "Airline colour", on: game.lineHex.isEmpty) { game.lineHex = "" }
                ForEach(Ink.swatches.prefix(16), id: \.self) { hex in
                    Swatch(hex: hex, on: game.lineHex == hex) { game.lineHex = hex }
                }
            }
        }
    }

    private func realism(_ state: GameState) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Heading(text: "Realism", note: state.mode.title + " game")
            Lever(title: "Delays and weather", note: "Flights can run late or a little early, and a bad-weather day holds up an airport.", on: state.rules.delays) {
                game.rule { $0.delays.toggle() }
            }
            Lever(title: "Seasons", note: "More people fly in summer, and to the sun in winter.", on: state.rules.seasons) {
                game.rule { $0.seasons.toggle() }
            }
            Lever(title: "Jet streams", note: "Flying east is quicker than flying west.", on: state.rules.jetStreams) {
                game.rule { $0.jetStreams.toggle() }
            }
            Lever(title: "The world's other airlines", note: "Busy routes are already flown, and you have to win passengers. Off, every route is yours alone.", on: state.rules.otherAirlines) {
                game.rule { $0.otherAirlines.toggle() }
            }
            if state.rules.rivals {
                VStack(alignment: .leading, spacing: 6) {
                    Text("How fast rivals grow").font(.ui(16, 500))
                    HStack(spacing: 6) {
                        Chip(text: "Relaxed", on: state.rules.rivalPace == 0) { game.rule { $0.rivalPace = 0 } }
                        Chip(text: "Normal", on: state.rules.rivalPace == 1) { game.rule { $0.rivalPace = 1 } }
                        Chip(text: "Fierce", on: state.rules.rivalPace == 2) { game.rule { $0.rivalPace = 2 } }
                    }
                }
            }
        }
    }

    private var credits: some View {
        Text("Satellite pictures: NASA Earth Observatory (Blue Marble and Earth at Night). Airports: OurAirports. Land shapes: Natural Earth. City sizes: GeoNames (CC BY 4.0). Lettering: Anton, Bodoni Moda and Schibsted Grotesk, under the SIL Open Font Licence.")
            .font(.ui(12)).foregroundColor(Ink.soft).fixedSize(horizontal: false, vertical: true)
    }
}

/// What happened while the app was closed.
struct AwaySheet: View {
    @EnvironmentObject var game: Game
    let seconds: Double
    let profit: Double
    let passengers: Int

    var body: some View {
        Slip(title: "While you were away", close: { game.show(nil) }) {
            Text("The airline kept flying for \(span).").font(.ui(16))
            Card {
                HStack(alignment: .top) {
                    Fact(label: "Passengers carried", value: Fmt.grouped(passengers))
                    Fact(label: profit >= 0 ? "Money made" : "Money lost", value: game.money(abs(profit)), colour: profit >= 0 ? Ink.green : Ink.rose)
                }
            }
            Button("Carry on") { game.show(nil) }.buttonStyle(Solid())
        }
    }

    private var span: String {
        let hours = Int(seconds / 3600)
        if hours >= 48 { return "\(hours / 24) days and \(hours % 24) hours" }
        if hours >= 1 { return "\(hours) hour\(hours == 1 ? "" : "s") and \(Int(seconds / 60) % 60) minutes" }
        return "\(Int(seconds / 60)) minutes"
    }
}
