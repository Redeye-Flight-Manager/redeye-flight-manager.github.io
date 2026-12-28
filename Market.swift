import Foundation

// How many people want to fly, what they will pay, and what a flight costs.
// Until the game has aircraft, every flight is "a standard flight" with the same number of seats.

enum Market {
    static let seats = 170

    // MARK: passengers

    /// How many people a day want to fly one way between two airports, at the standard fare, across all airlines.
    /// Bigger markets and shorter trips mean more; very short hops lose people to the road.
    static func demand(_ a: Airport, _ b: Airport, km: Double) -> Double {
        if km < 120 { return 0 }
        let near = min(1, (km - 120) / 330)
        let road = near * near * (3 - 2 * near)                         // eases in between 120 and 450 km
        let far = 1 / (1 + pow(km / 2400, 1.5))
        return 0.118 * pow(a.market * b.market, 0.62) * road * far
    }

    /// The time of year at one end of a route: summer peaks away from the tropics, a winter-sun peak inside them.
    static func season(_ a: Airport, month: Int) -> Double {
        let peak: Double, swing: Double
        if a.lat > 30 { peak = 7; swing = 0.16 }
        else if a.lat < -30 { peak = 1; swing = 0.16 }
        else if a.lat >= 0 { peak = 1; swing = 0.10 }
        else { peak = 7; swing = 0.08 }
        return 1 + swing * cos(2 * .pi * (Double(month) - peak) / 12)
    }

    static func season(_ a: Airport, _ b: Airport, month: Int, on: Bool) -> Double {
        on ? (season(a, month: month) + season(b, month: month)) / 2 : 1
    }

    /// Fridays and Sundays are busy; mid-week is quiet. `day` counts days since 1970.
    static func weekday(_ day: Int) -> Double {
        [1.02, 0.93, 0.95, 1.02, 1.08, 0.94, 1.06][Clock.weekday(day: day)]
    }

    // MARK: money

    /// The going one-way price for a trip of this length.
    static func baseFare(km: Double) -> Double { 50 + 0.08 * km }

    /// What it costs to fly one leg, before counting the passengers: crew, fuel, landing fees.
    static func legCost(km: Double, service: Service) -> Double {
        (5200 + 10.5 * km) * [0.88, 1.0, 1.14][service.rawValue]
    }

    /// What each passenger costs: handling, and whatever they are fed.
    static func passengerCost(_ service: Service) -> Double { [6.0, 14.0, 30.0][service.rawValue] }

    /// How much more (or less) passengers will pay this kind of airline for the same trip.
    static func tolerance(_ service: Service) -> Double { [0.92, 1.0, 1.12][service.rawValue] }

    static func marketingCost(_ level: Int) -> Double { [0, 20_000, 60_000, 150_000][min(max(level, 0), 3)] }
    static let marketingNames = ["None", "Local", "National", "Everywhere"]

    static func routeFee(km: Double) -> Double { 200_000 + 60 * km }
    static func hubFee(_ a: Airport) -> Double { 5_000_000 + 1_500 * a.market }
    static let gateFee = 600_000.0
    static func hubUpkeep(gates: Int) -> Double { 30_000 + 5_000 * Double(gates) }
    /// What it costs a day to keep staff and a desk at the far end of a route.
    static let stationCost = 2_500.0
    /// Interest on a loan, per day.
    static let interest = 0.00035

    // MARK: time in the air

    /// Minutes from push-back to arrival. With jet streams on, eastbound flights at the windy latitudes are
    /// quicker and westbound ones slower.
    static func blockMinutes(from a: Airport, to b: Airport, jet: Bool) -> Int {
        let km = Geo.km(a.at, b.at)
        var hours = km / 830
        if jet && km > 1200 {
            let middle = abs(Geo.latLon(Geo.along(a.at, b.at, 0.5)).lat)
            if middle > 25 && middle < 62 {
                let east = sin(Geo.bearing(from: a.at, to: b.at) * .pi / 180)     // +1 due east, -1 due west
                hours *= 1 - 0.065 * east
            }
        }
        return Int((hours * 60).rounded()) + 28
    }

    /// The least time on the ground before flying home: longer trips need longer.
    static func turnMinutes(km: Double) -> Int { km < 1500 ? 45 : km < 4500 ? 70 : km < 9000 ? 95 : 120 }

    // MARK: splitting a route's passengers among the airlines on it

    struct Offer {
        let carrier: Int        // the airline's id
        let route: Int          // the route's id
        let flights: Int
        /// The fare divided by the going fare, after allowing for what this kind of airline can charge.
        let price: Double
        let appeal: Double
    }

    /// How many flights a day the rest of the world's airlines already run between two airports: enough
    /// seats for a little over half of the people who want to go.
    static func others(potential: Double) -> Double { potential * 0.55 / 140 }

    /// Passengers a day, one way, that each airline on a pair of airports carries if it has the seats.
    /// `others` is how many flights a day the unnamed airlines of the world run there, at the going fare.
    static func split(potential: Double, offers: [Offer], others: Double = 0) -> [Double] {
        var weights: [Double] = []
        var total = pow(others, 1.15), priced = total
        var flights = others
        for o in offers {
            // more flights a day win more than their share; a dearer ticket loses passengers fast
            let w = pow(Double(max(o.flights, 1)), 1.15) * exp(-2.2 * (o.price - 1)) * o.appeal
            weights.append(w)
            total += w
            priced += w * o.price
            flights += Double(o.flights)
        }
        guard total > 0 else { return offers.map { _ in 0 } }
        let price = priced / total
        // dearer tickets put people off; more flights a day catch more of those who want to go
        let market = potential * exp(-1.1 * (price - 1)) * (1 - exp(-flights / 1.5))
        return weights.map { market * $0 / total }
    }
}

/// How one route is expected to do on an ordinary day this month.
struct Outlook {
    var km = 0.0
    /// People a day wanting this trip one way, across all airlines.
    var potential = 0.0
    /// Passengers per flight going all the way between the two airports.
    var direct = 0.0
    /// Passengers per flight who change planes at the hub.
    var connecting = 0.0
    /// Of those, the ones arriving from or going on to a partner airline's flight.
    var partner = 0.0
    /// What a connecting passenger pays for this leg of their journey.
    var connectYield = 0.0
    /// Other named airlines flying between the same two airports.
    var rivals = 0
    /// The part of the route's passengers this airline wins, from 0 to 1.
    var share = 0.0
    var flights = 0
    var fare = 0.0
    var legCost = 0.0
    var passengerCost = 0.0

    var directSeated: Double { min(direct, Double(Market.seats)) }
    var connectingSeated: Double { min(connecting, Double(Market.seats) - directSeated) }
    var load: Double { (directSeated + connectingSeated) / Double(Market.seats) }
    var revenueDay: Double { Double(flights * 2) * (directSeated * fare + connectingSeated * connectYield) }
    var costDay: Double { Double(flights * 2) * (legCost + (directSeated + connectingSeated) * passengerCost) + Market.stationCost }
    var profitDay: Double { revenueDay - costDay }
}

/// The whole market worked out for one moment: every airline's every route.
final class MarketView {
    let stamp: Int
    let month: Int
    /// Whether the world's unnamed airlines are in the game.
    let crowded: Bool
    private(set) var looks: [Int: Outlook] = [:]
    private(set) var offers: [Int: [Market.Offer]] = [:]
    private(set) var stars: [Int: Double] = [:]

    static func key(_ carrier: Int, _ route: Int) -> Int { carrier * 100_000 + route }
    static func pair(_ a: Int, _ b: Int) -> Int { min(a, b) * 10_000 + max(a, b) }

    func look(_ carrier: Int, _ route: Int) -> Outlook { looks[MarketView.key(carrier, route)] ?? Outlook() }

    /// Out of five: what passengers think of an airline, from its prices, service, punctuality and marketing.
    static func rating(_ c: Carrier, world: World, today: Int) -> Double {
        var ratio = 1.0
        if !c.routes.isEmpty {
            var sum = 0.0
            for r in c.routes { sum += r.fare / Market.baseFare(km: world.km(r.hub, r.dest)) }
            ratio = sum / Double(c.routes.count)
        }
        var s = 3.0 + [-0.4, 0.0, 0.6][c.service.rawValue]
        s += max(-0.6, min(0.6, (1 - ratio) * 1.5))
        s += max(-0.6, min(0.3, (c.punctuality(before: today) - 0.82) * 3))
        s += 0.1 * Double(c.marketing)
        return max(1, min(5, s))
    }

    static func appeal(_ c: Carrier, stars: Double) -> Double {
        [0.9, 1.0, 1.1][c.service.rawValue] * [1.0, 1.05, 1.10, 1.16][min(max(c.marketing, 0), 3)] * (0.92 + 0.03 * stars)
    }

    init(state: GameState, world: World) {
        stamp = state.stamp
        month = Clock.month(state.time)
        let seasons = state.rules.seasons
        let today = Clock.day(state.time)
        crowded = state.rules.otherAirlines

        // 1. who flies between which two airports
        for c in state.carriers {
            let s = MarketView.rating(c, world: world, today: today)
            stars[c.id] = s
            let appeal = MarketView.appeal(c, stars: s)
            for r in c.routes where r.runs(month: month) {
                guard let a = world.airport(r.hub), let b = world.airport(r.dest) else { continue }
                let km = Geo.km(a.at, b.at)
                let price = r.fare / Market.baseFare(km: km) / Market.tolerance(c.service)
                offers[MarketView.pair(a.index, b.index), default: []].append(
                    Market.Offer(carrier: c.id, route: r.id, flights: r.flights, price: price, appeal: appeal))
                var look = Outlook()
                look.km = km
                look.flights = r.flights
                look.fare = r.fare
                look.legCost = Market.legCost(km: km, service: c.service)
                look.passengerCost = Market.passengerCost(c.service)
                looks[MarketView.key(c.id, r.id)] = look
            }
        }

        // 2. share out each pair's passengers
        for (pair, list) in offers {
            let a = world.airports[pair / 10_000], b = world.airports[pair % 10_000]
            let km = Geo.km(a.at, b.at)
            let potential = Market.demand(a, b, km: km) * Market.season(a, b, month: month, on: seasons)
            let shares = Market.split(potential: potential, offers: list, others: crowded ? Market.others(potential: potential) : 0)
            let airlines = Set(list.map(\.carrier)).count
            for (o, pax) in zip(list, shares) {
                let key = MarketView.key(o.carrier, o.route)
                looks[key]?.potential = potential
                looks[key]?.direct = pax / Double(max(o.flights, 1))
                looks[key]?.rivals = airlines - 1
                looks[key]?.share = potential > 0 ? min(1, pax / potential) : 0
            }
        }

        // 3. passengers who change planes: someone going A to B can fly A to hub to B on one airline,
        //    if that isn't much further than going straight there
        for c in state.carriers {
            let appeal = MarketView.appeal(c, stars: stars[c.id] ?? 3)
            var byHub: [String: [Route]] = [:]
            for r in c.routes where r.runs(month: month) { byHub[r.hub, default: []].append(r) }
            for (_, spokes) in byHub where spokes.count > 1 {
                var ends: [(route: Route, airport: Airport, km: Double)] = []
                for r in spokes {
                    if let a = world.airport(r.dest), let h = world.airport(r.hub) { ends.append((r, a, Geo.km(h.at, a.at))) }
                }
                var extra = [Double](repeating: 0, count: ends.count)
                var paid = [Double](repeating: 0, count: ends.count)
                for i in 0..<ends.count {
                    for j in (i + 1)..<ends.count {
                        let direct = Geo.km(ends[i].airport.at, ends[j].airport.at)
                        let via = ends[i].km + ends[j].km
                        if direct < 500 || via > direct * 1.45 { continue }
                        let wanting = Market.demand(ends[i].airport, ends[j].airport, km: direct)
                            * Market.season(ends[i].airport, ends[j].airport, month: month, on: seasons)
                        var people = 0.16 * wanting * appeal
                        // far fewer will change planes where somebody flies it non-stop
                        if crowded { people /= 1 + Market.others(potential: wanting) }
                        if offers[MarketView.pair(ends[i].airport.index, ends[j].airport.index)] != nil { people *= 0.3 }
                        people *= 1 - exp(-Double(min(ends[i].route.flights, ends[j].route.flights)) / 2)
                        let ticket = 0.8 * Market.baseFare(km: direct)
                        extra[i] += people
                        extra[j] += people
                        paid[i] += people * ticket * ends[i].km / via
                        paid[j] += people * ticket * ends[j].km / via
                    }
                }
                for i in 0..<ends.count where extra[i] > 0 {
                    let key = MarketView.key(c.id, ends[i].route.id)
                    looks[key]?.connecting = extra[i] / Double(max(ends[i].route.flights, 1))
                    looks[key]?.connectYield = paid[i] / extra[i]
                }
            }
        }

        // 4. partner airlines hand passengers on to each other: someone going from X to Y can fly one airline
        //    to an airport where it meets its ally or codeshare partner, and the partner the rest of the way
        if !(state.alliances ?? []).isEmpty || !(state.codeshares ?? []).isEmpty {
            struct Spoke {
                let route: Route
                let other: Airport
                let km: Double
            }
            var extra: [Int: Double] = [:], paid: [Int: Double] = [:]
            for ai in state.carriers.indices {
                for bi in state.carriers.indices where bi > ai {
                    let a = state.carriers[ai], b = state.carriers[bi]
                    let strength = state.link(a.id, b.id)
                    if strength <= 0 { continue }
                    let appeal = min(MarketView.appeal(a, stars: stars[a.id] ?? 3), MarketView.appeal(b, stars: stars[b.id] ?? 3))
                    // they meet wherever either has a hub that the other also flies to
                    var meeting = Set(a.hubs.map(\.code))
                    for h in b.hubs { meeting.insert(h.code) }
                    func spokes(_ c: Carrier, at code: String, _ place: Airport) -> [Spoke] {
                        var out: [Spoke] = []
                        for r in c.routes where r.runs(month: month) && (r.hub == code || r.dest == code) {
                            if let other = world.airport(r.hub == code ? r.dest : r.hub) { out.append(Spoke(route: r, other: other, km: Geo.km(place.at, other.at))) }
                        }
                        return out
                    }
                    for code in meeting.sorted() {
                        guard let place = world.airport(code) else { continue }
                        let mine = spokes(a, at: code, place), theirs = spokes(b, at: code, place)
                        if mine.isEmpty || theirs.isEmpty { continue }
                        for m in mine {
                            for t in theirs where t.other.index != m.other.index {
                                let direct = Geo.km(m.other.at, t.other.at)
                                let via = m.km + t.km
                                if direct < 500 || via > direct * 1.45 { continue }
                                let wanting = Market.demand(m.other, t.other, km: direct) * Market.season(m.other, t.other, month: month, on: seasons)
                                var people = strength * wanting * appeal
                                if crowded { people /= 1 + Market.others(potential: wanting) }
                                if offers[MarketView.pair(m.other.index, t.other.index)] != nil { people *= 0.3 }
                                people *= 1 - exp(-Double(min(m.route.flights, t.route.flights)) / 2)
                                let ticket = 0.8 * Market.baseFare(km: direct)
                                let ka = MarketView.key(a.id, m.route.id), kb = MarketView.key(b.id, t.route.id)
                                extra[ka, default: 0] += people
                                extra[kb, default: 0] += people
                                paid[ka, default: 0] += people * ticket * m.km / via
                                paid[kb, default: 0] += people * ticket * t.km / via
                            }
                        }
                    }
                }
            }
            for (key, people) in extra where people > 0 {
                guard var look = looks[key], look.flights > 0 else { continue }
                let perFlight = people / Double(look.flights)
                let money = look.connecting * look.connectYield + (paid[key] ?? 0) / Double(look.flights)
                look.partner = perFlight
                look.connecting += perFlight
                look.connectYield = look.connecting > 0 ? money / look.connecting : 0
                looks[key] = look
            }
        }
    }

    /// What a route would earn a day if it were flown like this. Used before opening a route, and to tune one.
    /// `skip` is the id of the airline's own existing route on that pair, left out so it isn't counted twice.
    func estimate(_ c: Carrier, hub: Airport, dest: Airport, flights: Int, fare: Double, skip: Int?, seasons: Bool, world: World) -> Outlook {
        let km = Geo.km(hub.at, dest.at)
        let appeal = MarketView.appeal(c, stars: stars[c.id] ?? 3)
        var list = (offers[MarketView.pair(hub.index, dest.index)] ?? []).filter { !($0.carrier == c.id && $0.route == skip) }
        list.append(Market.Offer(carrier: c.id, route: -1, flights: flights,
                                 price: fare / Market.baseFare(km: km) / Market.tolerance(c.service), appeal: appeal))
        var look = Outlook()
        look.km = km
        look.flights = flights
        look.fare = fare
        look.legCost = Market.legCost(km: km, service: c.service)
        look.passengerCost = Market.passengerCost(c.service)
        look.potential = Market.demand(hub, dest, km: km) * Market.season(hub, dest, month: month, on: seasons)
        let won = Market.split(potential: look.potential, offers: list, others: crowded ? Market.others(potential: look.potential) : 0).last ?? 0
        look.direct = won / Double(max(flights, 1))
        look.share = look.potential > 0 ? min(1, won / look.potential) : 0
        look.rivals = Set(list.map(\.carrier)).count - 1

        var people = 0.0, paid = 0.0
        for r in c.routes where r.hub == hub.iata && r.id != skip && r.dest != dest.iata && r.runs(month: month) {
            guard let other = world.airport(r.dest) else { continue }
            let direct = Geo.km(dest.at, other.at)
            let otherKm = Geo.km(hub.at, other.at)
            let via = km + otherKm
            if direct < 500 || via > direct * 1.45 { continue }
            let wanting = Market.demand(dest, other, km: direct) * Market.season(dest, other, month: month, on: seasons)
            var p = 0.16 * wanting * appeal
            if crowded { p /= 1 + Market.others(potential: wanting) }
            if offers[MarketView.pair(dest.index, other.index)] != nil { p *= 0.3 }
            p *= 1 - exp(-Double(min(flights, r.flights)) / 2)
            people += p
            paid += p * 0.8 * Market.baseFare(km: direct) * km / via
        }
        // whatever partner airlines already hand to this route is taken as staying the same
        if let skip {
            let now = self.look(c.id, skip)
            let handed = now.partner * Double(now.flights)
            if handed > 0 {
                paid += handed * now.connectYield
                people += handed
                look.partner = handed / Double(max(flights, 1))
            }
        }
        if people > 0 {
            look.connecting = people / Double(max(flights, 1))
            look.connectYield = paid / people
        }
        return look
    }
}

/// A route worth opening, as the route planner sees it.
struct Idea: Identifiable {
    let dest: Airport
    let km: Double
    let flights: Int
    let fare: Double
    let look: Outlook
    let fee: Double
    var id: Int { dest.index }
    /// Days of profit it takes to earn back the cost of opening it.
    var payback: Double { look.profitDay > 0 ? fee / look.profitDay : .infinity }
}

/// The automation: finds good routes, and keeps a route's fare and flights tuned.
enum Planner {
    static let fareSteps: [Double] = [0.7, 0.85, 1.0, 1.15, 1.3, 1.5]

    /// The best new routes from a hub, most profitable first. `room` is how many more departures the hub can take.
    /// With `only`, just those airports are considered.
    static func ideas(_ view: MarketView, state: GameState, world: World, carrier c: Carrier, hub: Airport, room: Int, count: Int, only: Set<String>? = nil) -> [Idea] {
        let taken = Set(c.routes.filter { $0.hub == hub.iata }.map(\.dest))
        // a quick first pass over the 900 biggest airports, then a careful look at the likeliest ninety
        var likely: [(score: Double, dest: Airport, km: Double)] = []
        for dest in world.airports.prefix(900) where dest.index != hub.index && !taken.contains(dest.iata) {
            if let only, !only.contains(dest.iata) { continue }
            let km = Geo.km(hub.at, dest.at)
            if km < 150 { continue }
            likely.append((Market.demand(hub, dest, km: km) * Market.baseFare(km: km), dest, km))
        }
        likely.sort { $0.score > $1.score }
        var found: [Idea] = []
        for (_, dest, km) in likely.prefix(90) {
            let base = Market.baseFare(km: km)
            var best: Outlook?
            for flights in [1, 2, 3, 4, 6] where flights <= max(room, 1) {
                for step in fareSteps {
                    let look = view.estimate(c, hub: hub, dest: dest, flights: flights, fare: (base * step).rounded(), skip: nil, seasons: state.rules.seasons, world: world)
                    if best == nil || look.profitDay > best!.profitDay { best = look }
                }
            }
            if let best, best.profitDay > 0 {
                found.append(Idea(dest: dest, km: km, flights: best.flights, fare: best.fare, look: best, fee: Market.routeFee(km: km)))
            }
        }
        found.sort { $0.look.profitDay > $1.look.profitDay }
        return Array(found.prefix(count))
    }

    /// The fare and number of flights that earn the most on a route as things stand. `room` is how many more
    /// departures its hub could take on top of what this route already uses.
    static func tune(_ view: MarketView, state: GameState, world: World, carrier c: Carrier, route r: Route, room: Int) -> (flights: Int, fare: Double) {
        guard let hub = world.airport(r.hub), let dest = world.airport(r.dest) else { return (r.flights, r.fare) }
        let base = Market.baseFare(km: Geo.km(hub.at, dest.at))
        var best = (flights: r.flights, fare: r.fare)
        var top = -Double.infinity
        for flights in [r.flights - 1, r.flights, r.flights + 1] where flights >= 1 && flights <= r.flights + max(room, 0) && flights <= 24 {
            var step = 0.6
            while step <= 1.9001 {
                let fare = (base * step).rounded()
                let look = view.estimate(c, hub: hub, dest: dest, flights: flights, fare: fare, skip: r.id, seasons: state.rules.seasons, world: world)
                // a small lean towards what is already there, so the plan doesn't flip back and forth
                let score = look.profitDay * (flights == r.flights ? 1.01 : 1)
                if score > top {
                    top = score
                    best = (flights, fare)
                }
                step += 0.05
            }
        }
        return best
    }
}
