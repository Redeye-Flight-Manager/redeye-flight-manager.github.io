import SwiftUI

/// The routes tab: each hub with its gates, and under it the routes flown from there.
struct RoutesScreen: View {
    @EnvironmentObject var game: Game

    var body: some View {
        if let state = game.state {
            let me = state.player
            let view = game.sim.view(state)
            Page {
                HStack(spacing: 8) {
                    Button("Add a route") { game.show(.pick(.destination(hub: startHub(me)))) }.buttonStyle(Solid(small: true))
                    Button("Let the planner pick") { game.tab = .planner }.buttonStyle(Quiet(small: true))
                    Spacer(minLength: 0)
                }
                if me.routes.isEmpty {
                    Card {
                        Text("No routes yet").font(.head(22)).textCase(.uppercase)
                        Text("Tap an airport on the map and choose to fly there, or open the Planner and let it pick the best routes from your hub.")
                            .font(.ui(15)).foregroundColor(Ink.soft).fixedSize(horizontal: false, vertical: true)
                    }
                }
                ForEach(me.hubs, id: \.code) { hub in
                    hubBlock(hub, me, view, state)
                }
            }
        }
    }

    private func startHub(_ me: Carrier) -> String {
        me.hub(game.plannerHub) != nil ? game.plannerHub : (me.hubs.first?.code ?? "")
    }

    @ViewBuilder
    private func hubBlock(_ hub: Hub, _ me: Carrier, _ view: MarketView, _ state: GameState) -> some View {
        let used = me.used(at: hub.code)
        let routes = me.routes.filter { $0.hub == hub.code }.sorted { view.look(me.id, $0.id).profitDay > view.look(me.id, $1.id).profitDay }
        let city = game.world.airport(hub.code)?.city ?? ""
        Heading(text: "\(game.code(hub.code)) \(city)", note: "\(used) of \(hub.capacity) departures")
        HStack(spacing: 10) {
            Text("\(hub.gates) gates, \(Hub.departuresPerGate) departures a day each.").font(.ui(13)).foregroundColor(Ink.soft)
            Spacer(minLength: 0)
            Button("Buy a gate \u{00B7} \(game.money(Market.gateFee))") {
                let code = hub.code
                game.act { sim, s in sim.buyGate(&s, 0, hub: code) }
            }
            .buttonStyle(Quiet(small: true))
        }
        VStack(spacing: 8) {
            ForEach(routes) { r in
                RouteStrip(route: r, look: view.look(me.id, r.id), month: Clock.month(state.time))
            }
        }
    }
}

/// One route as a row: where it goes, how often, how full, and what it earns.
struct RouteStrip: View {
    @EnvironmentObject var game: Game
    let route: Route
    let look: Outlook
    let month: Int

    var body: some View {
        Button { game.show(.route(route.id)) } label: {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 6) {
                        Text(game.code(route.hub)).font(.code(20, bold: true))
                        Image(systemName: "airplane").font(.system(size: 11, weight: .semibold)).foregroundColor(route.auto ? Ink.sky : Ink.soft)
                        Text(game.code(route.dest)).font(.code(20, bold: true))
                    }
                    .foregroundColor(Ink.text)
                    Text(game.world.airport(route.dest)?.city ?? "").font(.ui(13)).foregroundColor(Ink.soft).lineLimit(1)
                }
                Spacer(minLength: 4)
                if route.runs(month: month) {
                    VStack(alignment: .trailing, spacing: 5) {
                        Text("\(route.flights) a day \u{00B7} \(game.fare(route.fare))").font(.ui(13)).foregroundColor(Ink.text)
                        HStack(spacing: 6) {
                            LoadBar(value: look.load)
                            Text(Fmt.percent(look.load)).font(.ui(12)).foregroundColor(Ink.soft).frame(width: 38, alignment: .trailing)
                        }
                    }
                    VStack(alignment: .trailing, spacing: 1) {
                        Text(game.money(look.profitDay)).font(.head(20)).foregroundColor(look.profitDay >= 0 ? Ink.green : Ink.rose)
                        Text("a day").font(.ui(12)).foregroundColor(Ink.soft)
                    }
                    .frame(width: 76, alignment: .trailing)
                } else {
                    Text("Resting this month").font(.ui(13)).foregroundColor(Ink.soft)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 11)
            .plate()
        }
        .buttonStyle(Bare())
        .accessibilityLabel("Route \(route.hub) to \(route.dest), \(route.flights) flights a day, load \(Fmt.percent(look.load))")
    }
}

/// Everything about one route, and every way to change it.
struct RouteSheet: View {
    @EnvironmentObject var game: Game
    let id: Int

    var body: some View {
        if let state = game.state, let r = state.player.route(id) {
            let look = game.sim.view(state).look(state.player.id, r.id)
            let km = game.world.km(r.hub, r.dest)
            Slip(title: "\(game.code(r.hub)) \u{2192} \(game.code(r.dest))", close: { game.show(nil) }) {
                Text("\(game.world.airport(r.hub)?.city ?? "") to \(game.world.airport(r.dest)?.city ?? ""), \(Fmt.km(km)).")
                    .font(.ui(15)).foregroundColor(Ink.soft)
                forecast(r, look)
                Lever(title: "Autopilot", note: "The game keeps the fare and the number of flights tuned for the best profit. Changing either by hand switches it off.", on: r.auto) {
                    game.act { sim, s in sim.edit(&s, 0, id: id, auto: !r.auto) }
                }
                controls(r, km)
                months(r)
                timetable(r, state)
                Flow(spacing: 8) {
                    Button("Tune it now") {
                        game.act { sim, s in
                            sim.tuneNow(&s, 0, id: id)
                            return nil
                        }
                    }
                    .buttonStyle(Solid(small: true))
                    Button("Show on map") {
                        game.show(nil)
                        game.find(r.dest)
                    }
                    .buttonStyle(Quiet(small: true))
                    Button("Close route") {
                        game.ask("Close \(game.code(r.hub)) to \(game.code(r.dest))?", "Its flights stop at once. The money spent opening it is not returned.", yes: "Close the route") {
                            game.act { sim, s in
                                sim.closeRoute(&s, 0, id: id)
                                return nil
                            }
                            game.show(nil)
                        }
                    }
                    .buttonStyle(Quiet(colour: Ink.rose, small: true))
                }
            }
        }
    }

    private func forecast(_ r: Route, _ look: Outlook) -> some View {
        Card {
            HStack(alignment: .top) {
                Fact(label: "Seats filled", value: Fmt.percent(look.load), colour: look.load > 0.75 ? Ink.green : Ink.gold)
                Fact(label: "Profit a day", value: game.money(look.profitDay), colour: look.profitDay >= 0 ? Ink.green : Ink.rose)
                Fact(label: "Your share", value: Fmt.percent(look.share))
            }
            Text(passengers(look)).font(.ui(13)).foregroundColor(Ink.soft).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func passengers(_ look: Outlook) -> String {
        var text = "Each flight carries about \(Int(look.directSeated.rounded())) passengers going all the way"
        if look.connectingSeated >= 1 { text += " and \(Int(look.connectingSeated.rounded())) changing planes" }
        text += ", in \(Market.seats) seats."
        if look.partner >= 1 { text += " About \(Int(look.partner.rounded())) a flight come from partner airlines." }
        if look.rivals > 0 { text += look.rivals == 1 ? " One named rival flies it too." : " \(look.rivals) named rivals fly it too." }
        return text
    }

    private func controls(_ r: Route, _ km: Double) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Flights a day").font(.ui(16, 500))
                Spacer()
                PlusMinus(down: { game.act { sim, s in sim.edit(&s, 0, id: id, flights: r.flights - 1, auto: false) } },
                          up: { game.act { sim, s in sim.edit(&s, 0, id: id, flights: r.flights + 1, auto: false) } }) {
                    Text("\(r.flights)").font(.head(22))
                }
            }
            HStack {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Fare, one way").font(.ui(16, 500))
                    Text("Going fare \(game.fare(Market.baseFare(km: km)))").font(.ui(12)).foregroundColor(Ink.soft)
                }
                Spacer()
                PlusMinus(down: { game.act { sim, s in sim.edit(&s, 0, id: id, fare: r.fare - 5, auto: false) } },
                          up: { game.act { sim, s in sim.edit(&s, 0, id: id, fare: r.fare + 5, auto: false) } }) {
                    Text(game.fare(r.fare)).font(.head(22))
                }
            }
            VStack(alignment: .leading, spacing: 0) {
                Text("First departure").font(.ui(16, 500))
                Text("Zulu time, to the minute. The rest of the day's flights follow from it.").font(.ui(12)).foregroundColor(Ink.soft)
            }
            HStack(spacing: 10) {
                PlusMinus(down: { game.act { sim, s in sim.edit(&s, 0, id: id, first: r.first - 60) } },
                          up: { game.act { sim, s in sim.edit(&s, 0, id: id, first: r.first + 60) } }) {
                    Text(Clock.two(r.first / 60) + "h").font(.head(22))
                }
                PlusMinus(down: { game.act { sim, s in sim.edit(&s, 0, id: id, first: r.first - 1) } },
                          up: { game.act { sim, s in sim.edit(&s, 0, id: id, first: r.first + 1) } }) {
                    Text(Clock.two(r.first % 60) + "m").font(.head(22))
                }
                Spacer(minLength: 0)
            }
        }
    }

    private func months(_ r: Route) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Heading(text: "Months it flies")
            HStack(spacing: 4) {
                ForEach(1...12, id: \.self) { m in
                    Button {
                        game.act { sim, s in sim.edit(&s, 0, id: id, months: r.months ^ (1 << (m - 1))) }
                    } label: {
                        Text(String(Clock.monthNames[m - 1].prefix(1)))
                            .font(.ui(13, 700))
                            .foregroundColor(r.runs(month: m) ? Ink.dark : Ink.soft)
                            .frame(maxWidth: .infinity, minHeight: 32)
                            .background(r.runs(month: m) ? Ink.sky : Ink.row, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                    }
                    .buttonStyle(Bare())
                    .accessibilityLabel(Clock.monthNames[m - 1])
                }
            }
            Flow {
                Chip(text: "All year", on: r.allYear) { game.act { sim, s in sim.edit(&s, 0, id: id, months: 4095) } }
                Chip(text: "May to September", on: r.months == 0b0001_1111_0000) { game.act { sim, s in sim.edit(&s, 0, id: id, months: 0b0001_1111_0000) } }
                Chip(text: "November to March", on: r.months == 0b1100_0000_0111) { game.act { sim, s in sim.edit(&s, 0, id: id, months: 0b1100_0000_0111) } }
            }
        }
    }

    private func timetable(_ r: Route, _ state: GameState) -> some View {
        let code = state.player.identity.code
        return VStack(alignment: .leading, spacing: 7) {
            Heading(text: "Timetable", note: "written by the game")
            ForEach(game.sim.timetable(r, rules: state.rules), id: \.number) { t in
                HStack(spacing: 0) {
                    Text("\(code) \(t.number)").font(.code(15, bold: true)).frame(width: 62, alignment: .leading)
                    Text("\(Clock.hhmm(t.out)) \u{2192} \(Clock.hhmm(t.outIn))")
                    Spacer(minLength: 6)
                    Text("\(code) \(t.number + 1)").font(.code(15, bold: true)).frame(width: 62, alignment: .leading)
                    Text("\(Clock.hhmm(t.back)) \u{2192} \(Clock.hhmm(t.backIn))")
                }
                .font(.ui(13))
                .foregroundColor(Ink.text)
            }
        }
    }
}

/// Opening a new route: where from, how many flights, what fare, and what it is likely to earn.
struct NewRouteSheet: View {
    @EnvironmentObject var game: Game
    let dest: String
    @State var hub: String
    @State private var flights = 2
    @State private var fare = 0.0

    var body: some View {
        if let state = game.state, let from = game.world.airport(hub), let to = game.world.airport(dest) {
            let me = state.player
            let km = Geo.km(from.at, to.at)
            let going = Market.baseFare(km: km).rounded()
            let price = fare > 0 ? fare : going
            let look = game.sim.view(state).estimate(me, hub: from, dest: to, flights: flights, fare: price, skip: nil, seasons: state.rules.seasons, world: game.world)
            let room = (me.hub(hub)?.capacity ?? 0) - me.used(at: hub)
            Slip(title: "New route to \(game.code(to))", close: { game.show(nil) }) {
                Text("\(to.city) \(to.flag), \(Fmt.km(km)) from \(from.city). About \(Clock.span(Market.blockMinutes(from: from, to: to, jet: state.rules.jetStreams))) out and \(Clock.span(Market.blockMinutes(from: to, to: from, jet: state.rules.jetStreams))) back.")
                    .font(.ui(15)).foregroundColor(Ink.soft).fixedSize(horizontal: false, vertical: true)
                if me.hubs.count > 1 {
                    Flow {
                        ForEach(me.hubs, id: \.code) { h in
                            Chip(text: "From \(game.code(h.code))", on: h.code == hub) { hub = h.code }
                        }
                    }
                }
                Card {
                    HStack(alignment: .top) {
                        Fact(label: "Seats filled", value: Fmt.percent(look.load), colour: look.load > 0.75 ? Ink.green : Ink.gold)
                        Fact(label: "Profit a day", value: game.money(look.profitDay), colour: look.profitDay >= 0 ? Ink.green : Ink.rose)
                        Fact(label: "Your share", value: Fmt.percent(look.share))
                    }
                    Text("\(Int(look.potential.rounded())) people a day want this trip each way." + (look.rivals > 0 ? " \(look.rivals) named \(look.rivals == 1 ? "rival flies" : "rivals fly") it." : ""))
                        .font(.ui(13)).foregroundColor(Ink.soft)
                }
                HStack {
                    Text("Flights a day").font(.ui(16, 500))
                    Spacer()
                    PlusMinus(down: { flights = max(1, flights - 1) }, up: { flights = min(24, flights + 1) }) {
                        Text("\(flights)").font(.head(22))
                    }
                }
                HStack {
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Fare, one way").font(.ui(16, 500))
                        Text("Going fare \(game.fare(going))").font(.ui(12)).foregroundColor(Ink.soft)
                    }
                    Spacer()
                    PlusMinus(down: { fare = max(10, price - 5) }, up: { fare = price + 5 }) {
                        Text(game.fare(price)).font(.head(22))
                    }
                }
                if room < flights {
                    Text("\(game.code(hub)) has room for \(max(room, 0)) more departures a day. Buy a gate on the Routes tab for more.")
                        .font(.ui(14)).foregroundColor(Ink.rose).fixedSize(horizontal: false, vertical: true)
                }
                HStack(spacing: 8) {
                    Button("Open it \u{00B7} \(game.money(Market.routeFee(km: km)))") {
                        let h = hub, n = flights
                        if game.act({ sim, s in sim.openRoute(&s, 0, hub: h, dest: dest, flights: n, fare: price) }) {
                            game.show(nil)
                            game.say("Route opened. First flights leave on the next timetable slot.")
                        }
                    }
                    .buttonStyle(Solid())
                    Button("Best plan") { best(state, from, to, room) }.buttonStyle(Quiet())
                }
            }
        }
    }

    /// Tries a spread of fares and flight counts and keeps the one that earns most.
    private func best(_ state: GameState, _ from: Airport, _ to: Airport, _ room: Int) {
        let view = game.sim.view(state)
        let going = Market.baseFare(km: Geo.km(from.at, to.at))
        var top = -Double.infinity
        for n in 1...max(1, min(room, 12)) {
            var step = 0.6
            while step <= 1.9001 {
                let look = view.estimate(state.player, hub: from, dest: to, flights: n, fare: (going * step).rounded(), skip: nil, seasons: state.rules.seasons, world: game.world)
                if look.profitDay > top {
                    top = look.profitDay
                    flights = n
                    fare = (going * step).rounded()
                }
                step += 0.05
            }
        }
    }
}

/// A row for one airport in a list to choose from.
struct AirportRow: View {
    @EnvironmentObject var game: Game
    let airport: Airport
    var on = false
    let detail: String

    var body: some View {
        HStack(spacing: 10) {
            Text(game.code(airport)).font(.code(20, bold: true)).frame(width: 56, alignment: .leading)
            VStack(alignment: .leading, spacing: 0) {
                Text("\(airport.city) \(airport.flag)").font(.ui(15, 600)).lineLimit(1)
                Text(airport.name).font(.ui(12)).foregroundColor(Ink.soft).lineLimit(1)
            }
            Spacer(minLength: 4)
            VStack(alignment: .trailing, spacing: 0) {
                Text(Game.sizeWord(airport)).font(.ui(13))
                if !detail.isEmpty { Text(detail).font(.ui(12)).foregroundColor(Ink.soft) }
            }
        }
        .foregroundColor(Ink.text)
        .padding(.horizontal, 14).padding(.vertical, 10)
        .plate(on: on)
    }
}

/// Choosing an airport by typing part of its name, city or code.
struct PickSheet: View {
    @EnvironmentObject var game: Game
    let pick: Pick
    @State private var text = ""

    var body: some View {
        Slip(title: title, close: { game.show(nil) }) {
            TypeLine(hint: "City, airport or code", text: $text)
            if let state = game.state {
                VStack(spacing: 8) {
                    ForEach(game.world.search(text, limit: 30), id: \.index) { a in
                        Button { choose(a, state) } label: { AirportRow(airport: a, detail: detail(a)) }.buttonStyle(Bare())
                    }
                }
            }
        }
    }

    private var title: String {
        switch pick {
        case .destination(let hub): return "Fly from \(game.code(hub)) to\u{2026}"
        case .hub: return "Open a hub at\u{2026}"
        }
    }

    private func detail(_ a: Airport) -> String {
        switch pick {
        case .destination(let hub): return Fmt.km(game.world.km(hub, a.iata))
        case .hub: return game.money(Market.hubFee(a))
        }
    }

    private func choose(_ a: Airport, _ state: GameState) {
        switch pick {
        case .destination(let hub):
            if a.iata == hub {
                game.say("That is the hub itself.")
            } else if state.player.routes.contains(where: { $0.hub == hub && $0.dest == a.iata }) {
                game.say("You already fly there from \(game.code(hub)).")
            } else {
                game.show(.newRoute(hub: hub, dest: a.iata))
            }
        case .hub:
            let iata = a.iata
            game.ask("Open a hub at \(a.city)?", "It costs \(game.money(Market.hubFee(a))) now and \(game.money(Market.hubUpkeep(gates: 4))) a day to run. It comes with four gates.", yes: "Open the hub") {
                if game.act({ sim, s in sim.openHub(&s, 0, iata) }) {
                    game.plannerHub = iata
                    game.show(nil)
                    game.find(iata)
                }
            }
        }
    }
}
