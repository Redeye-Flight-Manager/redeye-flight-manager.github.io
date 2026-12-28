import SwiftUI

/// The map tab: the map itself edge to edge, with glass controls floating on it and a card about whatever
/// is picked.
struct MapScreen: View {
    @EnvironmentObject var game: Game
    @EnvironmentObject var chart: Chart
    @State private var layers = false

    var body: some View {
        ZStack {
            GlobeView().ignoresSafeArea()
            VStack(spacing: 8) {
                if (game.state?.carriers.count ?? 0) > 1 { airlines }
                Spacer(minLength: 0)
                HStack(alignment: .bottom, spacing: 8) {
                    if layers { layerPanel } else { layerButton }
                    Spacer(minLength: 0)
                    zoomButtons
                }
                if let state = game.state { card(state) }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 4)
        }
    }

    // MARK: whose flights

    private var airlines: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 4) {
                pick("Everyone", on: chart.only == nil, colour: Ink.text) { chart.only = nil }
                ForEach(game.state?.carriers ?? []) { c in
                    pick(c.isPlayer ? "Mine" : c.identity.code, on: chart.only == c.id, colour: game.colour(c)) { chart.only = c.id }
                }
            }
            .padding(4)
        }
        .scrollIndicators(.hidden)
        .clipShape(Capsule())
        .glass(Capsule())
    }

    private func pick(_ text: String, on: Bool, colour: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(text).font(.ui(14, 600))
                .foregroundColor(on ? Ink.dark : Ink.text)
                .padding(.horizontal, 13).padding(.vertical, 7)
                .background(on ? colour : Color.clear, in: Capsule())
        }
        .buttonStyle(Bare())
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    // MARK: how the map is drawn

    private var layerButton: some View {
        Button { withAnimation(.easeOut(duration: 0.18)) { layers = true } } label: {
            Image(systemName: "map.fill").font(.system(size: 17, weight: .semibold)).foregroundColor(Ink.text)
                .frame(width: 46, height: 46)
        }
        .buttonStyle(Bare())
        .glass(Circle())
        .accessibilityLabel("Map options")
    }

    private var layerPanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Map").font(.head(21)).textCase(.uppercase)
                Spacer()
                RoundButton(symbol: "xmark", label: "Close map options") { withAnimation(.easeOut(duration: 0.18)) { layers = false } }
            }
            option("Shape") {
                Chip(text: "Globe", on: !chart.flat) { chart.flat = false }
                Chip(text: "Flat map", on: chart.flat) { chart.flat = true }
            }
            option("Look") {
                Chip(text: "Satellite", on: chart.sat) { chart.sat = true }
                Chip(text: "Plain", on: !chart.sat) { chart.sat = false }
            }
            option("Airports") {
                Chip(text: "Major", on: chart.size == 0) { chart.size = 0 }
                Chip(text: "Large", on: chart.size == 1) { chart.size = 1 }
                Chip(text: "All", on: chart.size == 2) { chart.size = 2 }
            }
            if chart.sat && !game.earthReady {
                Text("The satellite picture is still loading.").font(.ui(12)).foregroundColor(Ink.soft)
            }
        }
        .padding(14)
        .frame(width: 262, alignment: .leading)
        .glass(RoundedRectangle(cornerRadius: 26, style: .continuous), tint: Ink.ground.opacity(0.45))
    }

    private func option<Content: View>(_ label: String, @ViewBuilder _ chips: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(label).font(.ui(12)).foregroundColor(Ink.soft)
            HStack(spacing: 6) { chips() }
        }
    }

    private var zoomButtons: some View {
        VStack(spacing: 0) {
            Button { chart.zoom = min(16, chart.zoom * 1.5) } label: { symbol("plus") }.accessibilityLabel("Zoom in")
            Button { chart.zoom = max(0.8, chart.zoom / 1.5) } label: { symbol("minus") }.accessibilityLabel("Zoom out")
            Button {
                if let hub = game.state?.player.hubs.first { game.find(hub.code) }
            } label: { symbol("house.fill") }.accessibilityLabel("Go to my hub")
        }
        .buttonStyle(Bare())
        .glass(Capsule())
    }

    private func symbol(_ name: String) -> some View {
        Image(systemName: name).font(.system(size: 16, weight: .semibold)).foregroundColor(Ink.text).frame(width: 46, height: 44)
    }

    // MARK: the card for what is picked

    @ViewBuilder
    private func card(_ state: GameState) -> some View {
        switch chart.pin {
        case .airport(let code):
            if let a = game.world.airport(code) { panel { AirportCard(airport: a, state: state) } }
        case .flight(let id):
            if let leg = game.sim.airborne(state, at: state.time).first(where: { $0.id == id }) { panel { FlightCard(leg: leg, state: state) } }
        case nil:
            EmptyView()
        }
    }

    private func panel<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) { content() }
            .padding(16)
            .frame(maxWidth: 560, alignment: .leading)
            .glass(RoundedRectangle(cornerRadius: 28, style: .continuous), tint: Ink.ground.opacity(0.45))
    }
}

/// What the map says about an airport, and what can be done there.
struct AirportCard: View {
    @EnvironmentObject var game: Game
    @EnvironmentObject var chart: Chart
    let airport: Airport
    let state: GameState

    var body: some View {
        let me = state.player
        let mine = me.routes.filter { $0.dest == airport.iata || $0.hub == airport.iata }
        HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .leading, spacing: 1) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(game.code(airport)).font(.code(28, bold: true))
                    Text("\(airport.city) \(airport.flag)").font(.ui(17, 600)).lineLimit(1)
                }
                Text("\(airport.name) \u{00B7} \(Game.sizeWord(airport))").font(.ui(13)).foregroundColor(Ink.soft).lineLimit(2)
            }
            Spacer(minLength: 4)
            RoundButton(symbol: "xmark", label: "Close") { chart.pin = nil }
        }
        if let hub = me.hub(airport.iata) {
            Text("Your hub. \(hub.gates) gates, \(me.used(at: hub.code)) of \(hub.capacity) departures a day in use.")
                .font(.ui(14)).foregroundColor(Ink.sky)
        }
        if !mine.isEmpty && me.hub(airport.iata) == nil {
            ForEach(mine) { r in
                Button { game.show(.route(r.id)) } label: {
                    HStack(spacing: 8) {
                        Text("\(game.code(r.hub)) \u{2192} \(game.code(r.dest))").font(.code(16, bold: true))
                        Text("\(r.flights) a day at \(game.fare(r.fare))").font(.ui(14)).foregroundColor(Ink.soft)
                        Spacer()
                        Text("Edit").font(.ui(14, 600)).foregroundColor(Ink.dawn)
                    }
                }
                .buttonStyle(Bare())
            }
        }
        board
        Flow(spacing: 8) {
            if me.hub(airport.iata) != nil {
                Button("Plan routes from here") {
                    game.plannerHub = airport.iata
                    game.tab = .planner
                }
                .buttonStyle(Solid(small: true))
            } else {
                if let from = flyFrom(me) {
                    Button("Fly here from \(game.code(from))") { game.show(.newRoute(hub: from, dest: airport.iata)) }
                        .buttonStyle(Solid(small: true))
                }
                Button("Open a hub \u{00B7} \(game.money(Market.hubFee(airport)))") {
                    let iata = airport.iata
                    game.ask("Open a hub at \(airport.city)?", "It costs \(game.money(Market.hubFee(airport))) now and \(game.money(Market.hubUpkeep(gates: 4))) a day to run. It comes with four gates.", yes: "Open the hub") {
                        if game.act({ sim, s in sim.openHub(&s, 0, iata) }) { game.plannerHub = iata }
                    }
                }
                .buttonStyle(Quiet(small: true))
            }
        }
    }

    /// The hub a new route here would start from: the planner's hub if it doesn't fly here yet, else any that doesn't.
    private func flyFrom(_ me: Carrier) -> String? {
        let free = me.hubs.map(\.code).filter { hub in !me.routes.contains { $0.hub == hub && $0.dest == airport.iata } }
        return free.contains(game.plannerHub) ? game.plannerHub : free.first
    }

    @ViewBuilder
    private var board: some View {
        let rows = game.sim.board(state, airport: airport.iata, count: 3)
        if !rows.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                ForEach(rows, id: \.leg.id) { row in
                    let ends = game.sim.ends(row.leg, state)
                    HStack(spacing: 10) {
                        Text(Clock.timeText(row.when)).font(.ui(13)).foregroundColor(Ink.soft).frame(width: 50, alignment: .leading)
                        Text(game.sim.flightName(row.leg, state)).font(.code(15, bold: true)).frame(width: 62, alignment: .leading)
                        Text(row.departing ? "to \(game.code(ends?.to.iata ?? ""))" : "from \(game.code(ends?.from.iata ?? ""))").font(.ui(13))
                        if row.leg.delay >= 15 { Text("late \(row.leg.delay)m").font(.ui(13)).foregroundColor(Ink.rose) }
                    }
                }
            }
            .padding(.vertical, 2)
        }
    }
}

/// What the map says about a flight in the air.
struct FlightCard: View {
    @EnvironmentObject var game: Game
    @EnvironmentObject var chart: Chart
    let leg: Leg
    let state: GameState

    var body: some View {
        let carrier = state.carriers[leg.carrier]
        let ends = game.sim.ends(leg, state)
        let done = max(0, min(1, (state.time - leg.dep) / max(leg.arr - leg.dep, 1)))
        let shared = !carrier.isPlayer && state.codeshare(state.player.id, carrier.id)
        HStack(alignment: .top, spacing: 10) {
            BadgeView(badge: carrier.identity.badge, code: carrier.identity.code, size: 40, photo: game.logo(of: carrier))
            VStack(alignment: .leading, spacing: 1) {
                Text(game.sim.flightName(leg, state)).font(.code(26, bold: true))
                Text("\(carrier.identity.name) \u{00B7} \u{201C}\(carrier.identity.callsign) \(leg.number)\u{201D}").font(.ui(13)).foregroundColor(Ink.soft).lineLimit(1)
            }
            Spacer(minLength: 4)
            RoundButton(symbol: "xmark", label: "Close") {
                chart.pin = nil
                chart.follow = false
            }
        }
        LiveryCard(identity: carrier.identity, photo: game.logo(of: carrier))
        if shared {
            Text("Codeshare: also sold as \(state.player.identity.code) \(game.sim.codeshareNumber(leg)).").font(.ui(13)).foregroundColor(Ink.sky)
        }
        if let ends {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(game.code(ends.from)).font(.code(22, bold: true))
                    Text(Clock.timeText(leg.dep)).font(.ui(13)).foregroundColor(Ink.soft)
                }
                Spacer()
                Text(status).font(.ui(14, 600)).foregroundColor(leg.delay >= 15 ? Ink.rose : leg.delay < 0 ? Ink.green : Ink.text)
                Spacer()
                VStack(alignment: .trailing, spacing: 0) {
                    Text(game.code(ends.to)).font(.code(22, bold: true))
                    Text(Clock.timeText(leg.arr)).font(.ui(13)).foregroundColor(Ink.soft)
                }
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Ink.line)
                    Capsule().fill(Ink.dawn).frame(width: max(6, geo.size.width * CGFloat(done)))
                }
            }
            .frame(height: 5)
            Text("\(Clock.span(max(1, Int((leg.arr - state.time) / 60)))) to go \u{00B7} \(Fmt.km(Geo.km(ends.from.at, ends.to.at) * (1 - done))) left")
                .font(.ui(13)).foregroundColor(Ink.soft)
        }
        HStack(spacing: 8) {
            Button(chart.follow ? "Stop following" : "Follow") { chart.follow.toggle() }
                .buttonStyle(Solid(small: true))
            if carrier.isPlayer {
                Button("Route") { game.show(.route(carrier.routes[leg.route].id)) }.buttonStyle(Quiet(small: true))
            } else {
                Button("About \(carrier.identity.code)") { game.show(.airline(carrier.id)) }.buttonStyle(Quiet(small: true))
            }
        }
    }

    private var status: String {
        leg.delay >= 15 ? "Late \(leg.delay) min" : leg.delay < 0 ? "Early \(-leg.delay) min" : "On time"
    }
}
