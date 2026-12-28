import Foundation

// The running of the game: timetables, flights in the air, the daily books, the computer-run airlines,
// and everything a player can do to an airline.

/// One flight in one direction on one day.
struct Leg: Identifiable {
    /// A number no other flight shares.
    let id: Int64
    let carrier: Int            // place in the game's list of airlines
    let route: Int              // place in that airline's list of routes
    let outbound: Bool          // hub to destination, or the flight home
    let number: Int
    /// When it is due to leave and arrive.
    let due: Double
    let dueIn: Double
    /// Minutes late (or early, when negative).
    let delay: Int

    static func id(carrier: Int, route: Int, slot: Int, day: Int) -> Int64 {
        let line = (Int64(carrier) * 100_000 + Int64(route % 100_000)) * 100 + Int64(slot % 100)
        return line * 100_000 + Int64(((day % 100_000) + 100_000) % 100_000)
    }

    /// When it really leaves and arrives.
    var dep: Double { due + Double(max(delay, 0)) * 60 }
    var arr: Double { dueIn + Double(delay) * 60 }
}

/// One line of a route's timetable, in minutes after midnight Zulu. Times past 1440 are on the next day.
struct Rotation {
    let number: Int
    let out: Int, outIn: Int
    let back: Int, backIn: Int
}

/// Something to aim for. Reaching it pays a bonus when money is limited.
struct Goal: Identifiable {
    let id: String
    let title: String
    let reward: Double
}

final class Sim {
    let world: World
    private var cached: MarketView?

    init(world: World) { self.world = world }

    /// The market as it stands, worked out afresh only when something has changed.
    func view(_ state: GameState) -> MarketView {
        if let v = cached, v.stamp == state.stamp, v.month == Clock.month(state.time) { return v }
        let v = MarketView(state: state, world: world)
        cached = v
        return v
    }

    // MARK: timetables

    /// The day's flights on a route. The game writes these itself from "how many a day" and "first one at".
    func timetable(_ r: Route, rules: Rules) -> [Rotation] {
        guard let hub = world.airport(r.hub), let dest = world.airport(r.dest) else { return [] }
        let km = Geo.km(hub.at, dest.at)
        let out = Market.blockMinutes(from: hub, to: dest, jet: rules.jetStreams)
        let back = Market.blockMinutes(from: dest, to: hub, jet: rules.jetStreams)
        let turn = Market.turnMinutes(km: km)
        let gap = r.flights > 1 ? max(20, 1080 / r.flights) : 0            // spread across an 18-hour day
        return (0..<r.flights).map { k in
            let leave = r.first + k * gap
            let home = leave + out + turn
            return Rotation(number: r.numberBase + 2 * k, out: leave, outIn: leave + out, back: home, backIn: home + back)
        }
    }

    /// How late a flight runs. Mostly on time, sometimes a little early, now and then badly late; and an
    /// airport can have a bad-weather day that holds up everything through it.
    func delay(day: Int, carrier: Int, route: Int, number: Int, from a: Airport, to b: Airport, rules: Rules) -> Int {
        guard rules.delays else { return 0 }
        let u = Dice.roll(day, carrier, route, number, 1)
        let v = Dice.roll(day, carrier, route, number, 2)
        var d = 0
        if u < 0.25 { d = -(2 + Int(v * 10)) }
        else if u < 0.80 { d = 0 }
        else if u < 0.96 { d = 5 + Int(v * 25) }
        else { d = 45 + Int(v * 105) }
        for airport in [a, b] where Sim.badWeather(day: day, airport: airport) {
            d = max(d, 0) + 30 + Int(Dice.roll(day, airport.index, 98) * 60)
        }
        return d
    }

    static func badWeather(day: Int, airport: Airport) -> Bool { Dice.roll(day, airport.index, 99) < 0.025 }

    /// Every flight a route sends out on one day (both directions), if it runs that day.
    func legs(_ state: GameState, carrier ci: Int, route ri: Int, day: Int) -> [Leg] {
        let c = state.carriers[ci]
        let r = c.routes[ri]
        let start = Double(day) * 86400
        guard r.runs(month: Clock.date(day: day).month),
              let hub = world.airport(r.hub), let dest = world.airport(r.dest) else { return [] }
        var out: [Leg] = []
        for (k, t) in timetable(r, rules: state.rules).enumerated() {
            let leave = start + Double(t.out) * 60
            if leave < r.opened { continue }                              // not flying yet
            out.append(Leg(id: Leg.id(carrier: c.id, route: r.id, slot: 2 * k, day: day), carrier: ci, route: ri, outbound: true,
                           number: t.number, due: leave, dueIn: start + Double(t.outIn) * 60,
                           delay: delay(day: day, carrier: c.id, route: r.id, number: t.number, from: hub, to: dest, rules: state.rules)))
            out.append(Leg(id: Leg.id(carrier: c.id, route: r.id, slot: 2 * k + 1, day: day), carrier: ci, route: ri, outbound: false,
                           number: t.number + 1, due: start + Double(t.back) * 60, dueIn: start + Double(t.backIn) * 60,
                           delay: delay(day: day, carrier: c.id, route: r.id, number: t.number + 1, from: dest, to: hub, rules: state.rules)))
        }
        return out
    }

    private var legStamp = -1
    private var legDays: [Int: [Leg]] = [:]

    /// Every airline's flights for one day. Worked out once and kept until something about a route changes.
    func dayLegs(_ state: GameState, day: Int) -> [Leg] {
        if legStamp != state.stamp {
            legStamp = state.stamp
            legDays.removeAll()
        }
        if let known = legDays[day] { return known }
        var all: [Leg] = []
        for ci in state.carriers.indices {
            for ri in state.carriers[ci].routes.indices { all += legs(state, carrier: ci, route: ri, day: day) }
        }
        if legDays.count > 8 { legDays.removeAll() }
        legDays[day] = all
        return all
    }

    /// Every flight in the air at a moment, for the map.
    func airborne(_ state: GameState, at time: Double) -> [Leg] {
        let today = Clock.day(time)
        var found: [Leg] = []
        for day in (today - 2)...today {
            for leg in dayLegs(state, day: day) where leg.dep <= time && leg.arr > time { found.append(leg) }
        }
        return found
    }

    /// The two ends of a flight, in the order it flies them.
    func ends(_ leg: Leg, _ state: GameState) -> (from: Airport, to: Airport)? {
        let r = state.carriers[leg.carrier].routes[leg.route]
        guard let hub = world.airport(r.hub), let dest = world.airport(r.dest) else { return nil }
        return leg.outbound ? (hub, dest) : (dest, hub)
    }

    /// "TA 142", the name of a flight as it appears on a board.
    func flightName(_ leg: Leg, _ state: GameState) -> String {
        "\(state.carriers[leg.carrier].identity.code) \(leg.number)"
    }

    /// The next flights leaving or arriving at an airport, soonest first, across every airline.
    func board(_ state: GameState, airport code: String, count: Int) -> [(leg: Leg, departing: Bool, when: Double)] {
        let today = Clock.day(state.time)
        var rows: [(leg: Leg, departing: Bool, when: Double)] = []
        for day in (today - 2)...(today + 1) {
            for leg in dayLegs(state, day: day) {
                let r = state.carriers[leg.carrier].routes[leg.route]
                let leaves = leg.outbound ? r.hub : r.dest, lands = leg.outbound ? r.dest : r.hub
                if leaves == code && leg.dep > state.time { rows.append((leg, true, leg.dep)) }
                if lands == code && leg.arr > state.time { rows.append((leg, false, leg.arr)) }
            }
        }
        rows.sort { $0.when < $1.when }
        return Array(rows.prefix(count))
    }

    /// An airline's whole timetable as text for a spreadsheet: one line per flight, times in Zulu.
    func csv(_ state: GameState, _ ci: Int) -> String {
        let c = state.carriers[ci]
        var lines = ["Flight,From,To,Departs (Z),Arrives (Z),Minutes,Distance km,Fare USD,Months"]
        for r in c.routes.sorted(by: { ($0.hub, $0.dest) < ($1.hub, $1.dest) }) {
            let months = r.allYear ? "All year" : (1...12).filter { r.runs(month: $0) }.map { Clock.monthNames[$0 - 1] }.joined(separator: " ")
            let km = Int(world.km(r.hub, r.dest).rounded())
            for t in timetable(r, rules: state.rules) {
                lines.append("\(c.identity.code)\(t.number),\(r.hub),\(r.dest),\(Clock.hhmm(t.out)),\(Clock.hhmm(t.outIn)),\(t.outIn - t.out),\(km),\(Int(r.fare)),\(months)")
                lines.append("\(c.identity.code)\(t.number + 1),\(r.dest),\(r.hub),\(Clock.hhmm(t.back)),\(Clock.hhmm(t.backIn)),\(t.backIn - t.back),\(km),\(Int(r.fare)),\(months)")
            }
        }
        return lines.joined(separator: "\n")
    }

    /// Where a flight is right now, and which way it is heading.
    func position(_ leg: Leg, _ state: GameState, at time: Double) -> (at: Vec3, from: Airport, to: Airport, done: Double)? {
        let r = state.carriers[leg.carrier].routes[leg.route]
        guard let hub = world.airport(r.hub), let dest = world.airport(r.dest) else { return nil }
        let from = leg.outbound ? hub : dest, to = leg.outbound ? dest : hub
        let done = max(0, min(1, (time - leg.dep) / max(leg.arr - leg.dep, 1)))
        return (Geo.along(from.at, to.at, done), from, to, done)
    }

    // MARK: moving time on

    /// Moves the game's clock forward to `target`, doing everything that happened on the way: flights landing
    /// and paying in, days ending, the computer-run airlines making their moves. However long the gap, and
    /// however it is cut into steps, the result is the same.
    func advance(_ state: inout GameState, to target: Double) {
        var turns = 0
        while state.time < target && turns < 500_000 {
            turns += 1
            let midnight = (floor(state.time / 86400) + 1) * 86400
            var next = min(target, midnight)
            var thinker: Int?
            for (i, c) in state.carriers.enumerated() where !c.isPlayer && c.thinkAt <= next {
                if thinker == nil || c.thinkAt < next {
                    next = max(c.thinkAt, state.time)
                    thinker = i
                }
            }
            book(&state, from: state.time, to: next)
            state.time = next
            if let thinker { think(&state, thinker) }
            if next == midnight { closeDay(&state, day: Int(midnight / 86400) - 1) }
        }
    }

    private func stat(_ c: inout Carrier, day: Int) -> Int {
        if let i = c.days.lastIndex(where: { $0.day == day }) { return i }
        c.days.append(DayStat(day: day))
        c.days.sort { $0.day < $1.day }
        if c.days.count > 35 { c.days.removeFirst(c.days.count - 35) }
        return c.days.lastIndex(where: { $0.day == day }) ?? 0
    }

    /// Books every flight that landed after `from` and no later than `to`.
    private func book(_ state: inout GameState, from: Double, to: Double) {
        guard to > from else { return }
        let view = self.view(state)
        for day in (Clock.day(from) - 2)...Clock.day(to) {
            for leg in dayLegs(state, day: day) where leg.arr > from && leg.arr <= to {
                let ci = leg.carrier
                let r = state.carriers[ci].routes[leg.route]
                let look = view.look(state.carriers[ci].id, r.id)
                if look.flights == 0 { continue }                             // not running this month
                // each day is a little busier or quieter than the last
                let swing = Market.weekday(day) * (0.92 + 0.16 * Dice.roll(day, state.carriers[ci].id, r.id, leg.outbound ? 1 : 2))
                let direct = min(Double(Market.seats), (look.direct * swing).rounded())
                let connecting = min(Double(Market.seats) - direct, (look.connecting * swing).rounded())
                var revenue = direct * r.fare + connecting * look.connectYield
                let cost = look.legCost + (direct + connecting) * look.passengerCost
                if leg.delay >= 60 { revenue -= (direct + connecting) * 30 }          // sorry-vouchers for a long delay
                let i = stat(&state.carriers[ci], day: Clock.day(leg.arr))
                state.carriers[ci].days[i].passengers += Int(direct + connecting)
                state.carriers[ci].days[i].revenue += revenue
                state.carriers[ci].days[i].cost += cost
                state.carriers[ci].days[i].flights += 1
                if leg.delay >= 15 { state.carriers[ci].days[i].late += 1 }
                state.carriers[ci].cash += revenue - cost
                state.carriers[ci].lifetimePassengers += Int(direct + connecting)
                state.carriers[ci].lifetimeProfit += revenue - cost
            }
        }
    }

    /// The end of a day: standing costs, interest, the autopilot's adjustments, goals.
    private func closeDay(_ state: inout GameState, day: Int) {
        for ci in state.carriers.indices {
            var upkeep = Market.marketingCost(state.carriers[ci].marketing)
            for h in state.carriers[ci].hubs { upkeep += Market.hubUpkeep(gates: h.gates) }
            let month = Clock.date(day: day).month
            upkeep += Market.stationCost * Double(state.carriers[ci].routes.filter { $0.runs(month: month) }.count)
            upkeep += state.carriers[ci].loan * Market.interest
            let i = stat(&state.carriers[ci], day: day)
            state.carriers[ci].days[i].cost += upkeep
            state.carriers[ci].cash -= upkeep
            state.carriers[ci].lifetimeProfit -= upkeep
        }
        // a new day: yesterday's punctuality now counts, so the market is worked out afresh
        state.touch()
        // the player's autopilot looks at a third of its routes each night, so every route is tuned every three days
        var changed = false
        let view = self.view(state)
        for ri in state.carriers[0].routes.indices where state.carriers[0].routes[ri].auto && (state.carriers[0].routes[ri].id + day) % 3 == 0 {
            changed = retune(&state, 0, ri, view) || changed
        }
        if changed { state.touch() }
        checkGoals(&state)
        if !state.rules.unlimitedMoney && state.player.cash < 0 && day % 5 == 0 {
            state.note("The airline is out of cash. Close loss-making routes, raise fares or take a loan.", kind: 2)
        }
    }

    private func retune(_ state: inout GameState, _ ci: Int, _ ri: Int, _ view: MarketView) -> Bool {
        let c = state.carriers[ci]
        let r = c.routes[ri]
        let room = (c.hub(r.hub)?.capacity ?? 0) - c.used(at: r.hub)
        let best = Planner.tune(view, state: state, world: world, carrier: c, route: r, room: room)
        if best.flights == r.flights && abs(best.fare - r.fare) < 0.5 { return false }
        state.carriers[ci].routes[ri].flights = best.flights
        state.carriers[ci].routes[ri].fare = best.fare
        return true
    }

    // MARK: what an airline can do. Each returns nil when it worked, or a sentence saying why it didn't.

    private func pay(_ state: inout GameState, _ ci: Int, _ amount: Double, invest: Bool = true) -> String? {
        if !state.rules.unlimitedMoney || !state.carriers[ci].isPlayer {
            if state.carriers[ci].cash < amount { return "That costs \(Currency.all[0].short(amount)) and the airline doesn't have it." }
            state.carriers[ci].cash -= amount
        }
        if invest { state.carriers[ci].invested += amount }
        return nil
    }

    func openHub(_ state: inout GameState, _ ci: Int, _ code: String, free: Bool = false) -> String? {
        guard let a = world.airport(code) else { return "No such airport." }
        if state.carriers[ci].hub(a.iata) != nil { return "\(a.iata) is already a hub." }
        if !free, let problem = pay(&state, ci, Market.hubFee(a)) { return problem }
        state.carriers[ci].hubs.append(Hub(code: a.iata, gates: 4))
        state.touch()
        if state.carriers[ci].isPlayer { state.note("Opened a hub at \(a.city) (\(a.iata)).", kind: 1) }
        return nil
    }

    func buyGate(_ state: inout GameState, _ ci: Int, hub code: String) -> String? {
        guard let i = state.carriers[ci].hubs.firstIndex(where: { $0.code == code }) else { return "Not a hub." }
        if state.carriers[ci].hubs[i].gates >= 80 { return "That hub is as big as it can get." }
        if let problem = pay(&state, ci, Market.gateFee) { return problem }
        state.carriers[ci].hubs[i].gates += 1
        return nil
    }

    /// Opens a route. With no fare given, the going fare is used; with `first` nil a sensible morning time is picked.
    func openRoute(_ state: inout GameState, _ ci: Int, hub: String, dest: String, flights: Int, fare: Double? = nil, first: Int? = nil, auto: Bool = true, free: Bool = false) -> String? {
        guard let h = world.airport(hub), let d = world.airport(dest), h.index != d.index else { return "Pick two different airports." }
        guard let base = state.carriers[ci].hub(h.iata) else { return "Routes start from one of your hubs." }
        if state.carriers[ci].routes.contains(where: { $0.hub == h.iata && $0.dest == d.iata }) { return "You already fly \(h.iata) to \(d.iata)." }
        let km = Geo.km(h.at, d.at)
        if km < 120 { return "\(d.iata) is too close to fly to." }
        let wanted = max(1, min(flights, 24))
        if state.carriers[ci].used(at: h.iata) + wanted > base.capacity {
            return "\(h.iata) has no free gates for \(wanted) more departures a day. Buy a gate first."
        }
        if !free, let problem = pay(&state, ci, Market.routeFee(km: km)) { return problem }
        let id = state.carriers[ci].nextRoute
        state.carriers[ci].nextRoute += 1
        let morning = 300 + Int(Dice.roll(state.carriers[ci].id, id, 5) * 36) * 5              // between 05:00 and 08:00
        state.carriers[ci].routes.append(Route(id: id, hub: h.iata, dest: d.iata, flights: wanted,
                                               fare: (fare ?? Market.baseFare(km: km)).rounded(), first: first ?? morning,
                                               auto: auto, opened: state.time))
        state.touch()
        if state.carriers[ci].isPlayer { state.note("New route: \(h.iata) to \(d.iata), \(wanted) a day.", kind: 1) }
        return nil
    }

    func closeRoute(_ state: inout GameState, _ ci: Int, id: Int) {
        state.carriers[ci].routes.removeAll { $0.id == id }
        state.touch()
    }

    /// Changes a route. Anything left nil stays as it is.
    func edit(_ state: inout GameState, _ ci: Int, id: Int, flights: Int? = nil, fare: Double? = nil, first: Int? = nil, months: Int? = nil, auto: Bool? = nil) -> String? {
        guard let ri = state.carriers[ci].routes.firstIndex(where: { $0.id == id }) else { return "That route has been closed." }
        var r = state.carriers[ci].routes[ri]
        if let flights {
            let wanted = max(1, min(flights, 24))
            let free = (state.carriers[ci].hub(r.hub)?.capacity ?? 0) - state.carriers[ci].used(at: r.hub) + r.flights
            if wanted > free { return "\(r.hub) has gates for only \(free) departures a day on this route. Buy a gate first." }
            r.flights = wanted
        }
        if let fare { r.fare = max(10, min(fare, 20_000)).rounded() }
        if let first { r.first = ((first % 1440) + 1440) % 1440 }
        if let months { r.months = months & 4095 == 0 ? 4095 : months & 4095 }
        if let auto { r.auto = auto }
        state.carriers[ci].routes[ri] = r
        state.touch()
        return nil
    }

    /// Sets a route's fare and flights to what earns most right now.
    func tuneNow(_ state: inout GameState, _ ci: Int, id: Int) {
        guard let ri = state.carriers[ci].routes.firstIndex(where: { $0.id == id }) else { return }
        if retune(&state, ci, ri, view(state)) { state.touch() }
    }

    func setService(_ state: inout GameState, _ ci: Int, _ service: Service) {
        state.carriers[ci].service = service
        state.touch()
    }

    func setMarketing(_ state: inout GameState, _ ci: Int, _ level: Int) {
        state.carriers[ci].marketing = min(max(level, 0), 3)
        state.touch()
    }

    /// The most the bank will lend: a base amount, and more for an airline that earns well.
    func loanLimit(_ c: Carrier) -> Double {
        let weekly = max(0, c.recent(7).profit)
        return (20_000_000 + weekly * 8).rounded()
    }

    func borrow(_ state: inout GameState, _ ci: Int, _ amount: Double) -> String? {
        if state.rules.unlimitedMoney { return "Money is unlimited in this game." }
        if state.carriers[ci].loan + amount > loanLimit(state.carriers[ci]) { return "The bank won't lend that much yet." }
        state.carriers[ci].loan += amount
        state.carriers[ci].cash += amount
        return nil
    }

    func repay(_ state: inout GameState, _ ci: Int, _ amount: Double) -> String? {
        let pay = min(amount, state.carriers[ci].loan)
        if pay <= 0 { return "Nothing is owed." }
        if state.carriers[ci].cash < pay { return "Not enough cash to repay that." }
        state.carriers[ci].loan -= pay
        state.carriers[ci].cash -= pay
        return nil
    }

    // MARK: alliances and codeshares

    /// Made-up alliance names. None is a real alliance.
    static let allianceNames = ["Crosswind", "Longitude", "Blue Arc", "Meridian Six", "Tailwind Pact"]
    static let allianceColours = ["5BC8E6", "F2C14E", "9B8CF0", "5ADB93", "FF8A7A"]
    static let codeshareFee = 1_500_000.0
    static let allianceFee = 5_000_000.0
    static let codeshareLimit = 3

    private func carrierIndex(_ state: GameState, _ id: Int) -> Int? { state.carriers.firstIndex { $0.id == id } }

    private func stars(_ state: GameState, _ id: Int) -> Double { view(state).stars[id] ?? 3 }

    /// What every member of an alliance is worth, added up.
    func value(_ alliance: Alliance, _ state: GameState) -> Double {
        alliance.members.reduce(0) { sum, id in sum + (carrierIndex(state, id).map { value(state.carriers[$0]) } ?? 0) }
    }

    /// Asks another airline for a codeshare. It says yes to an airline that is established and not much worse
    /// thought of than itself.
    func offerCodeshare(_ state: inout GameState, with id: Int) -> String? {
        let me = state.player
        guard let ti = carrierIndex(state, id), id != me.id else { return "No such airline." }
        let them = state.carriers[ti]
        if state.codeshare(me.id, id) { return "You already codeshare with \(them.identity.name)." }
        if (state.codeshares ?? []).filter({ $0.a == me.id || $0.b == me.id }).count >= Sim.codeshareLimit { return "An airline can hold \(Sim.codeshareLimit) codeshares. End one first." }
        if me.routes.count < 3 { return "\(them.identity.name) wants a partner with at least three routes." }
        let mine = stars(state, me.id), theirs = stars(state, id)
        if mine < theirs - 0.6 { return "\(them.identity.name) turned it down. Your rating is \(Fmt.fixed(mine, 1)); they want \(Fmt.fixed(theirs - 0.6, 1)) or better." }
        if let problem = pay(&state, 0, Sim.codeshareFee, invest: false) { return problem }
        state.codeshares = (state.codeshares ?? []) + [Codeshare(a: me.id, b: id, since: state.time)]
        state.touch()
        state.note("Codeshare signed with \(them.identity.name). Your flight numbers now ride on their flights, and theirs on yours.", kind: 1)
        return nil
    }

    func endCodeshare(_ state: inout GameState, with id: Int) {
        let me = state.player.id
        state.codeshares = (state.codeshares ?? []).filter { !$0.joins(me, id) }
        state.touch()
    }

    /// Joins an existing alliance. Its members want an airline of some size and standing.
    func joinAlliance(_ state: inout GameState, _ allianceID: Int) -> String? {
        let me = state.player
        guard let i = (state.alliances ?? []).firstIndex(where: { $0.id == allianceID }) else { return "No such alliance." }
        if state.alliance(of: me.id) != nil { return "Leave your present alliance first." }
        if me.routes.count < 5 { return "\(state.alliances![i].name) takes airlines with at least five routes." }
        let mine = stars(state, me.id)
        if mine < 2.6 { return "\(state.alliances![i].name) wants a rating of 2.6 or better. Yours is \(Fmt.fixed(mine, 1))." }
        state.alliances![i].members.append(me.id)
        state.touch()
        state.note("You joined the \(state.alliances![i].name) alliance.", kind: 1)
        return nil
    }

    func leaveAlliance(_ state: inout GameState) {
        let me = state.player.id
        guard var all = state.alliances else { return }
        for i in all.indices { all[i].members.removeAll { $0 == me } }
        state.alliances = all.filter { !$0.members.isEmpty }
        state.touch()
    }

    /// Starts a new alliance with the player as its first member.
    func foundAlliance(_ state: inout GameState, name: String) -> String? {
        let me = state.player
        if state.alliance(of: me.id) != nil { return "Leave your present alliance first." }
        let wanted = String(name.trimmingCharacters(in: .whitespaces).prefix(24))
        if wanted.isEmpty { return "Give the alliance a name." }
        if (state.alliances ?? []).contains(where: { $0.name.lowercased() == wanted.lowercased() }) { return "There is already an alliance called \(wanted)." }
        if let problem = pay(&state, 0, Sim.allianceFee, invest: false) { return problem }
        let id = state.nextAlliance ?? ((state.alliances ?? []).map(\.id).max() ?? 0) + 1
        state.nextAlliance = id + 1
        state.alliances = (state.alliances ?? []) + [Alliance(id: id, name: wanted, colour: Sim.allianceColours[id % Sim.allianceColours.count], members: [me.id])]
        state.touch()
        state.note("You founded the \(wanted) alliance.", kind: 1)
        return nil
    }

    /// Invites an airline that is in no alliance into the player's. It comes if the player's airline is worth
    /// at least half of what it is.
    func invite(_ state: inout GameState, _ id: Int) -> String? {
        let me = state.player
        guard let mine = state.alliance(of: me.id), let ai = (state.alliances ?? []).firstIndex(where: { $0.id == mine.id }) else { return "Join or found an alliance first." }
        guard let ti = carrierIndex(state, id), id != me.id else { return "No such airline." }
        let them = state.carriers[ti]
        if let theirs = state.alliance(of: id) { return "\(them.identity.name) is already in \(theirs.name)." }
        if mine.members.count >= 5 { return "An alliance holds five airlines." }
        if value(me) < value(them) * 0.5 { return "\(them.identity.name) will not join an alliance led by an airline less than half its size." }
        state.alliances![ai].members.append(id)
        state.touch()
        state.note("\(them.identity.name) joined \(mine.name).", kind: 1)
        return nil
    }

    /// The number the player's ticket code carries on a partner's flight, as on a departure board.
    func codeshareNumber(_ leg: Leg) -> Int { 5000 + leg.number % 4000 }

    /// What an airline is worth: its cash less its debts, part of what it has built, and a month of its profits.
    func value(_ c: Carrier) -> Double {
        let days = max(1, min(7, c.days.count))
        return c.cash - c.loan + c.invested * 0.6 + max(0, c.recent(7).profit) / Double(days) * 30
    }

    /// Opens many routes from a hub in one go: the planner picks the best ones, the game writes their timetables.
    /// Returns how many were opened.
    func autoExpand(_ state: inout GameState, _ ci: Int, hub code: String, count: Int) -> Int {
        guard let hub = world.airport(code), let base = state.carriers[ci].hub(hub.iata) else { return 0 }
        let room = base.capacity - state.carriers[ci].used(at: hub.iata)
        if room < 1 { return 0 }
        var opened = 0
        for idea in Planner.ideas(view(state), state: state, world: world, carrier: state.carriers[ci], hub: hub, room: room, count: count) {
            let left = (state.carriers[ci].hub(hub.iata)?.capacity ?? 0) - state.carriers[ci].used(at: hub.iata)
            if left < 1 { break }
            if openRoute(&state, ci, hub: hub.iata, dest: idea.dest.iata, flights: min(idea.flights, left), fare: idea.fare) == nil { opened += 1 }
        }
        return opened
    }

    // MARK: starting a game

    /// The made-up airlines the computer runs. None is a real airline.
    static let rivalCast: [(name: String, code: String, long: String, call: String, colours: [String], pattern: Int, shape: Int, service: Service)] = [
        ("Vessant", "VS", "VSN", "VESSANT", ["7A1F3D", "F3E9D2", "FFFFFF"], 2, 0, .fullService),
        ("Tarnwick Air", "TW", "TNW", "TARNWICK", ["1F5F4A", "E8D36B", "FFFFFF"], 3, 1, .standard),
        ("Okeya Pacific", "OK", "OKY", "OKEYA", ["0F3B63", "F28C38", "FFFFFF"], 4, 0, .standard),
        ("Sundrum", "SD", "SDM", "SUNDRUM", ["E0A21B", "2B2B2B", "2B2B2B"], 5, 2, .noFrills),
        ("Halcyard", "HY", "HCY", "HALCYARD", ["33415C", "9FD3C7", "FFFFFF"], 1, 3, .fullService),
        ("Pellam Express", "PX", "PLM", "PELLAM", ["C0392B", "FFFFFF", "FFFFFF"], 6, 2, .noFrills)
    ]

    func newGame(mode: Mode, rules: Rules, identity: Identity, hub: String, now: Double, guests: [Identity] = []) -> GameState {
        var seedSource = Stream(seed: Int(max(now, 0)) % 1_000_000_007, count: 0)
        let player = Carrier(id: 1, identity: identity, isPlayer: true, cash: rules.unlimitedMoney ? 0 : rules.startCash)
        var state = GameState(id: "g\(Int(now))\(seedSource.pick(100_000))", mode: mode, rules: rules, time: now, started: now, savedAt: now, carriers: [player])
        _ = openHub(&state, 0, hub, free: true)
        state.log.removeAll()
        state.note("\(identity.name) is open for business at \(hub).", kind: 1)

        if rules.rivals {
            // friends' airlines come first, then the house cast, each at a big airport well away from the others
            var cast: [(Identity, Service)] = guests.map { ($0, .standard) }
            for r in Sim.rivalCast {
                var id = Identity(name: r.name, code: r.code, longCode: r.long, callsign: r.call)
                id.badge = Badge(shape: r.shape, pattern: r.pattern, colours: r.colours, letters: true)
                cast.append((id, r.service))
            }
            var homes: [Airport] = world.airport(hub).map { [$0] } ?? []
            for (n, member) in cast.prefix(6).enumerated() {
                var home: Airport?
                for _ in 0..<200 {
                    let pick = world.airports[seedSource.pick(min(90, world.airports.count))]
                    if homes.allSatisfy({ Geo.km($0.at, pick.at) > 2200 }) {
                        home = pick
                        break
                    }
                }
                guard let home else { continue }
                homes.append(home)
                var c = Carrier(id: n + 2, identity: member.0, isPlayer: false, cash: 45_000_000)
                c.service = member.1
                c.seed = 1 + seedSource.pick(1_000_000_000)
                c.thinkAt = now + 86400 * (1 + 0.6 * Double(n))
                state.carriers.append(c)
                let ci = state.carriers.count - 1
                _ = openHub(&state, ci, home.iata, free: true)
                for idea in Planner.ideas(view(state), state: state, world: world, carrier: state.carriers[ci], hub: home, room: 24, count: 4) {
                    _ = openRoute(&state, ci, hub: home.iata, dest: idea.dest.iata, flights: min(idea.flights, 3), fare: idea.fare, free: true)
                }
            }
            // the computer's airlines pair off into two alliances; the rest stay on their own
            let others = state.carriers.dropFirst().map(\.id)
            var groups: [Alliance] = []
            if others.count >= 4 {
                groups.append(Alliance(id: 1, name: Sim.allianceNames[0], colour: Sim.allianceColours[0], members: [others[0], others[2]]))
                groups.append(Alliance(id: 2, name: Sim.allianceNames[1], colour: Sim.allianceColours[1], members: [others[1], others[3]]))
            }
            state.alliances = groups
            state.codeshares = []
            state.nextAlliance = 3
            state.touch()
        }
        return state
    }

    // MARK: the computer-run airlines

    /// One round of decisions for a computer-run airline: tune what it has, then grow if it can afford to.
    private func think(_ state: inout GameState, _ ci: Int) {
        var rng = Stream(seed: state.carriers[ci].seed, count: state.carriers[ci].draws)
        var changed = false
        var view = self.view(state)

        // tune a handful of routes
        let count = state.carriers[ci].routes.count
        if count > 0 {
            let start = rng.pick(count)
            for step in 0..<min(6, count) {
                changed = retune(&state, ci, (start + step) % count, view) || changed
            }
        }
        // drop a route that keeps losing money
        if count > 4, let worst = state.carriers[ci].routes.min(by: { view.look(state.carriers[ci].id, $0.id).profitDay < view.look(state.carriers[ci].id, $1.id).profitDay }),
           view.look(state.carriers[ci].id, worst.id).profitDay < -4000, state.time - worst.opened > 14 * 86400 {
            closeRoute(&state, ci, id: worst.id)
            changed = true
        }
        if changed {
            state.touch()
            view = self.view(state)
        }

        // open one new route from one of its hubs
        if !state.carriers[ci].hubs.isEmpty {
            let hubCode = state.carriers[ci].hubs[rng.pick(state.carriers[ci].hubs.count)].code
            if let hub = world.airport(hubCode) {
                var room = (state.carriers[ci].hub(hubCode)?.capacity ?? 0) - state.carriers[ci].used(at: hubCode)
                if room < 3 && state.carriers[ci].cash > Market.gateFee * 3 {
                    _ = buyGate(&state, ci, hub: hubCode)
                    room += Hub.departuresPerGate
                }
                // now and then it goes after the player's own airports instead of the best route on offer
                var yours: Set<String>?
                if rng.next() < 0.3 && state.link(state.carriers[ci].id, state.player.id) == 0 {
                    var places = Set(state.player.hubs.map(\.code))
                    for r in state.player.routes { places.insert(r.dest) }
                    if !places.isEmpty { yours = places }
                }
                var ideas = Planner.ideas(view, state: state, world: world, carrier: state.carriers[ci], hub: hub, room: room, count: 3, only: yours)
                if ideas.isEmpty && yours != nil {
                    yours = nil
                    ideas = Planner.ideas(view, state: state, world: world, carrier: state.carriers[ci], hub: hub, room: room, count: 3)
                }
                if !ideas.isEmpty {
                    let idea = ideas[min(ideas.count - 1, rng.next() < 0.6 ? 0 : rng.pick(ideas.count))]
                    if idea.payback < 150 && idea.fee < state.carriers[ci].cash * 0.6 {
                        if openRoute(&state, ci, hub: hubCode, dest: idea.dest.iata, flights: idea.flights, fare: idea.fare) == nil {
                            let name = state.carriers[ci].identity.name
                            if state.player.hub(idea.dest.iata) != nil {
                                state.note("\(name) has started flying into your hub at \(idea.dest.iata), from \(hubCode).", kind: 2)
                            } else {
                                state.note("\(name) now flies \(hubCode) to \(idea.dest.iata).")
                            }
                        }
                    }
                }
            }
        }

        // a second or third base, once the first is busy and there is money to spare
        let c = state.carriers[ci]
        if c.hubs.count < 4 && c.routes.count >= 10 * c.hubs.count {
            let homes = c.hubs.compactMap { world.airport($0.code) }
            for _ in 0..<30 {
                let pick = world.airports[rng.pick(min(140, world.airports.count))]
                if homes.allSatisfy({ Geo.km($0.at, pick.at) > 1500 }) && Market.hubFee(pick) < c.cash * 0.5 {
                    if openHub(&state, ci, pick.iata) == nil {
                        state.note("\(c.identity.name) has opened a hub at \(pick.city).")
                    }
                    break
                }
            }
        }

        let pace = [1.7, 1.0, 0.6][min(max(state.rules.rivalPace, 0), 2)]
        state.carriers[ci].thinkAt = state.time + 86400 * (2.5 + rng.next()) * pace
        state.carriers[ci].draws = rng.count
    }

    // MARK: goals

    static let goals: [Goal] = [
        Goal(id: "route1", title: "Open your first route", reward: 1_000_000),
        Goal(id: "route5", title: "Fly five routes", reward: 2_000_000),
        Goal(id: "route15", title: "Fly fifteen routes", reward: 5_000_000),
        Goal(id: "pax1k", title: "Carry 1,000 passengers in a day", reward: 2_000_000),
        Goal(id: "pax10k", title: "Carry 10,000 passengers in a day", reward: 8_000_000),
        Goal(id: "week", title: "Make a profit over seven days", reward: 3_000_000),
        Goal(id: "hub2", title: "Open a second hub", reward: 5_000_000),
        Goal(id: "connect", title: "Fill 30 seats a flight with connecting passengers", reward: 4_000_000),
        Goal(id: "million", title: "Carry a million passengers", reward: 15_000_000),
        Goal(id: "top", title: "Be worth more than every rival, two months in", reward: 20_000_000)
    ]

    private func reached(_ id: String, _ state: GameState) -> Bool {
        let p = state.player
        switch id {
        case "route1": return p.routes.count >= 1
        case "route5": return p.routes.count >= 5
        case "route15": return p.routes.count >= 15
        case "pax1k": return p.days.contains { $0.passengers >= 1_000 }
        case "pax10k": return p.days.contains { $0.passengers >= 10_000 }
        case "week": return p.days.count >= 7 && p.recent(7).profit > 0
        case "hub2": return p.hubs.count >= 2
        case "connect":
            let v = view(state)
            return p.routes.contains { v.look(p.id, $0.id).connectingSeated >= 30 }
        case "million": return p.lifetimePassengers >= 1_000_000
        case "top":
            guard state.carriers.count > 1, state.time - state.started > 60 * 86400 else { return false }
            let mine = value(p)
            return state.carriers.dropFirst().allSatisfy { value($0) < mine }
        default: return false
        }
    }

    func checkGoals(_ state: inout GameState) {
        for goal in Sim.goals where !state.goalsDone.contains(goal.id) && reached(goal.id, state) {
            state.goalsDone.append(goal.id)
            if state.rules.unlimitedMoney {
                state.note("Goal reached: \(goal.title).", kind: 1)
            } else {
                state.carriers[0].cash += goal.reward
                state.note("Goal reached: \(goal.title). Bonus \(Currency.all[0].short(goal.reward)).", kind: 1)
            }
        }
    }

    // MARK: what passengers say

    /// A few things passengers are saying about an airline, drawn from how it is really being run.
    func voices(_ c: Carrier, _ state: GameState) -> [String] {
        guard !c.routes.isEmpty else { return ["Never heard of them."] }
        let v = view(state)
        var ratio = 0.0, load = 0.0, connecting = 0.0
        for r in c.routes {
            let look = v.look(c.id, r.id)
            ratio += r.fare / max(Market.baseFare(km: world.km(r.hub, r.dest)), 1)
            load += look.load
            connecting = max(connecting, look.connectingSeated)
        }
        ratio /= Double(c.routes.count)
        load /= Double(c.routes.count)
        var said: [String] = []
        if ratio < 0.9 { said.append("Couldn't believe the price. Booked two more trips.") }
        if ratio > 1.25 { said.append("Lovely flight, but my wallet is still recovering.") }
        if load > 0.93 { said.append("Every single seat was taken. Elbows everywhere.") }
        if load < 0.5 { said.append("Had a whole row to myself. Is this airline all right?") }
        let onTime = c.punctuality(before: Clock.day(state.time))
        if c.days.count >= 2 && onTime > 0.9 { said.append("Left on the minute and landed early.") }
        if c.days.count >= 2 && onTime < 0.75 { said.append("Two hours late and nobody told us why.") }
        if c.service == .noFrills { said.append("They charged me for water. Water.") }
        if c.service == .fullService { said.append("Hot meal, real cutlery, and they smiled.") }
        if connecting >= 20, let hub = c.hubs.first { said.append("Changed planes at \(hub.code) in forty minutes. Smooth.") }
        if c.routes.count >= 20 { said.append("They fly everywhere now. I barely check other airlines.") }
        if said.isEmpty { said.append("Fine. Got me there. Would fly again.") }
        return Array(said.prefix(4))
    }
}
