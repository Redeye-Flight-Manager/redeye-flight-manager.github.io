// What each screen of the web page shows, worked out here so the words and numbers are the same as the app's:
// every screen below follows the SwiftUI screen of the same name line for line. The page only lays them out.
import Foundation

// MARK: small helpers

func money(_ dollars: Double) -> String { Web.currency.short(dollars) }
func fare(_ dollars: Double) -> String { Web.currency.fare(dollars) }
func code(_ a: Airport) -> String { Web.longCodes && !a.icao.isEmpty ? a.icao : a.iata }
func code(_ iata: String) -> String { Web.world.airport(iata).map { code($0) } ?? iata }

func sizeWord(_ a: Airport) -> String {
    a.market > 6000 ? "World city" : a.market > 2000 ? "Major" : a.market > 500 ? "Large" : a.market > 100 ? "Regional" : "Small"
}

func enc<T: Encodable>(_ value: T) -> String {
    (try? JSONEncoder().encode(value)).flatMap { String(data: $0, encoding: .utf8) } ?? "null"
}

func dec<T: Decodable>(_ type: T.Type, _ text: Any?) -> T? {
    guard let text = text as? String, let data = text.data(using: .utf8) else { return nil }
    return try? JSONDecoder().decode(type, from: data)
}

extension Dictionary where Key == String, Value == Any {
    func s(_ key: String) -> String { self[key] as? String ?? "" }
    func d(_ key: String) -> Double {
        if let v = self[key] as? Double { return v }
        if let v = self[key] as? Int { return Double(v) }
        if let v = self[key] as? NSNumber { return v.doubleValue }
        return 0
    }
    func i(_ key: String) -> Int { Int(d(key).rounded()) }
    func b(_ key: String) -> Bool {
        if let v = self[key] as? Bool { return v }
        return d(key) != 0
    }
    func has(_ key: String) -> Bool { self[key] != nil && !(self[key] is NSNull) }
}

func fact(_ label: String, _ value: String, _ colour: String = "") -> J { ["l": label, "v": value, "c": colour] }

func badgeJ(_ identity: Identity) -> J {
    let b = identity.badge
    return ["shape": b.shape, "pattern": b.pattern, "colours": b.colours, "letters": b.letters, "words": b.lettering(code: identity.code)]
}

/// The colour an airline is drawn in on the map, bright enough to show on dark.
func lineColour(_ c: Carrier) -> String {
    if c.isPlayer && !Web.lineHex.isEmpty { return "#" + Tint.hex(Tint.lifted(Web.lineHex)) }
    return "#" + Tint.hex(Tint.lifted(c.identity.badge.colours.first ?? "2456A6"))
}

let swatches = ["17233B", "1D4E89", "2456A6", "3A86C8", "0F6E6A", "2C7A4B", "7FA650", "E0A21B",
                "F2C14E", "E07A1F", "C0392B", "B3267A", "7A1F3D", "5B3A8C", "8A8F98", "2B2B2B",
                "F3E9D2", "FFFFFF"]

// MARK: the aircraft, as a drawing the page can show

private func f1(_ v: Double) -> String { Fmt.fixed(v, 1) }
private func esc(_ t: String) -> String {
    t.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;").replacingOccurrences(of: ">", with: "&gt;")
}

private func pathText(_ segs: [Seg]) -> String {
    var s = ""
    for seg in segs {
        switch seg {
        case .move(let x, let y): s += "M\(f1(x)),\(f1(y))"
        case .line(let x, let y): s += "L\(f1(x)),\(f1(y))"
        case .quad(let cx, let cy, let x, let y): s += "Q\(f1(cx)),\(f1(cy)) \(f1(x)),\(f1(y))"
        case .curve(let ax, let ay, let bx, let by, let x, let y): s += "C\(f1(ax)),\(f1(ay)) \(f1(bx)),\(f1(by)) \(f1(x)),\(f1(y))"
        case .close: s += "Z"
        }
    }
    return s
}

/// The badge on the tail, as LiveryView draws it: the player's own logo when there is one, with no letters over it.
private func tailBadge(_ b: Badge, _ code: String, cx: Double, cy: Double, size w: Double, id: String, logo: Bool) -> String {
    let x0 = cx - w / 2, y0 = cy - w / 2
    func at(_ x: Double, _ y: Double) -> String { "\(f1(x0 + w * x)),\(f1(y0 + w * y))" }
    var out: String
    switch b.shape {
    case 1: out = "M\(at(0, 0.06))Q\(at(0, 0)) \(at(0.06, 0))L\(at(0.94, 0))Q\(at(1, 0)) \(at(1, 0.06))L\(at(1, 0.55))Q\(at(1, 0.88)) \(at(0.5, 1))Q\(at(0, 0.88)) \(at(0, 0.55))Z"
    case 2: out = "M\(at(0.25, 0.03))L\(at(0.75, 0.03))Q\(at(0.97, 0.03)) \(at(0.97, 0.25))L\(at(0.97, 0.75))Q\(at(0.97, 0.97)) \(at(0.75, 0.97))L\(at(0.25, 0.97))Q\(at(0.03, 0.97)) \(at(0.03, 0.75))L\(at(0.03, 0.25))Q\(at(0.03, 0.03)) \(at(0.25, 0.03))Z"
    case 3: out = "M\(at(0.5, 0))L\(at(1, 0.5))L\(at(0.5, 1))L\(at(0, 0.5))Z"
    default: out = "M\(at(0, 0.5))A\(f1(w / 2)),\(f1(w / 2)) 0 1,0 \(at(1, 0.5))A\(f1(w / 2)),\(f1(w / 2)) 0 1,0 \(at(0, 0.5))Z"
    }
    var s = "<clipPath id='\(id)'><path d='\(out)'/></clipPath>"
    if logo {
        s += "<image href='__LOGO__' x='\(f1(x0))' y='\(f1(y0))' width='\(f1(w))' height='\(f1(w))' preserveAspectRatio='xMidYMid slice' clip-path='url(#\(id))'/>"
        s += "<path d='\(out)' fill='none' stroke='#FFFFFF' stroke-opacity='0.28'/>"
        return s
    }
    var pat = ""
    switch b.pattern {
    case 1: pat = "M\(at(0, 0.70))L\(at(1, 0.70))L\(at(1, 0.84))L\(at(0, 0.84))Z"
    case 2: pat = "M\(at(0.62, 0))L\(at(0.84, 0))L\(at(0.38, 1))L\(at(0.16, 1))Z"
    case 3: pat = "M\(at(0, 0.62))L\(at(0.5, 0.80))L\(at(1, 0.62))L\(at(1, 0.80))L\(at(0.5, 0.98))L\(at(0, 0.80))Z"
    case 4: pat = "M\(at(0.2, 0.92))A\(f1(w * 0.3)),\(f1(w * 0.3)) 0 1,0 \(at(0.8, 0.92))A\(f1(w * 0.3)),\(f1(w * 0.3)) 0 1,0 \(at(0.2, 0.92))Z"
    case 5: pat = "M\(at(0, 0.16))L\(at(1, 0.16))L\(at(1, 0.24))L\(at(0, 0.24))ZM\(at(0, 0.76))L\(at(1, 0.76))L\(at(1, 0.84))L\(at(0, 0.84))Z"
    case 6: pat = "M\(at(0, 0))L\(at(0.5, 0))L\(at(0.5, 0.5))L\(at(0, 0.5))ZM\(at(0.5, 0.5))L\(at(1, 0.5))L\(at(1, 1))L\(at(0.5, 1))Z"
    default: break
    }
    let field = b.colours.first ?? "1D4E89"
    let mark = b.colours.count > 1 ? b.colours[1] : "F2C14E"
    let ink = b.colours.count > 2 ? b.colours[2] : "FFFFFF"
    let words = b.lettering(code: code)
    let fs = w * min(0.44, 1.05 / Double(max(words.count, 2))) * 0.82
    s += "<path d='\(out)' fill='#\(field)'/>"
    if !pat.isEmpty { s += "<path d='\(pat)' fill='#\(mark)' clip-path='url(#\(id))'/>" }
    s += "<path d='\(out)' fill='none' stroke='#FFFFFF' stroke-opacity='0.28'/>"
    if b.letters && !words.isEmpty {
        s += "<text x='\(f1(cx))' y='\(f1(cy + fs * 0.43))' text-anchor='middle' font-family='Anton' font-size='\(f1(fs))' fill='#\(ink)'>\(esc(words))</text>"
    }
    return s
}

/// One aircraft in an airline's paint, as an SVG picture. Where the airline has its own logo and the badge
/// goes on the tail, the page puts the picture in where `__LOGO__` stands.
func aircraftSVG(_ identity: Identity, logo: Bool) -> String {
    Web.svgCount += 1
    let key = "lv\(Web.svgCount)"
    let pic = AircraftArt.picture(identity.paint, airline: identity.name, code: identity.code)
    var s = "<svg class='livery' viewBox='0 0 \(Int(LiveryPicture.width)) \(Int(LiveryPicture.height))' role='img' aria-label='Aircraft in the airline's paint'><defs>"
    s = s.replacingOccurrences(of: "airline's", with: "airline&#39;s")
    for (i, c) in pic.clips.enumerated() where i > 0 { s += "<clipPath id='\(key)c\(i)'><path d='\(pathText(c))'/></clipPath>" }
    s += "</defs>"
    var grads = 0
    func patch(_ p: Patch) -> String {
        var paint = "#\(p.colour)"
        var opacity = p.alpha
        var defs = ""
        if p.fadeFrom != 0 || p.fadeTo != 0 {
            grads += 1
            let gid = "\(key)g\(grads)"
            defs = "<linearGradient id='\(gid)' gradientUnits='userSpaceOnUse' x1='0' y1='\(f1(p.fadeFrom))' x2='0' y2='\(f1(p.fadeTo))'><stop offset='0' stop-color='#\(p.colour)' stop-opacity='\(Fmt.fixed(p.alpha, 2))'/><stop offset='1' stop-color='#\(p.colour)' stop-opacity='\(Fmt.fixed(p.fadeAlpha, 2))'/></linearGradient>"
            paint = "url(#\(gid))"
            opacity = 1
        }
        let clip = p.clip > 0 && p.clip < pic.clips.count ? " clip-path='url(#\(key)c\(p.clip))'" : ""
        if p.line > 0 {
            return defs + "<path d='\(pathText(p.path))' fill='none' stroke='\(paint)' stroke-opacity='\(Fmt.fixed(opacity, 2))' stroke-width='\(f1(p.line))' stroke-linejoin='round'\(clip)/>"
        }
        return defs + "<path d='\(pathText(p.path))' fill='\(paint)' fill-opacity='\(Fmt.fixed(opacity, 2))'\(clip)/>"
    }
    for p in pic.under { s += patch(p) }
    for w in pic.words {
        let family = ["Anton", "Bodoni Moda", "Schibsted Grotesk"][min(max(w.face, 0), 2)]
        let size = w.size * [0.82, 1.06, 0.94][min(max(w.face, 0), 2)]
        let extra = w.face == 1 ? " font-style='italic' font-weight='\(w.size >= 30 ? 400 : 500)'" : w.face == 2 ? " font-weight='700'" : ""
        let text = w.face == 0 ? w.text.uppercased() : w.text
        let anchor = ["start", "middle", "end"][min(max(w.anchor, 0), 2)]
        let clip = w.clip > 0 && w.clip < pic.clips.count ? " clip-path='url(#\(key)c\(w.clip))'" : ""
        s += "<g\(clip)><text x='\(f1(w.x))' y='\(f1(w.y))' text-anchor='\(anchor)' font-family='\(family)' font-size='\(f1(size))'\(extra) fill='#\(w.colour)'>\(esc(text))</text></g>"
    }
    for p in pic.over { s += patch(p) }
    if pic.badgeOnTail {
        s += tailBadge(identity.badge, identity.code, cx: pic.tailX, cy: pic.tailY, size: pic.tailSize, id: "\(key)b", logo: logo)
    }
    return s + "</svg>"
}

// MARK: the top bar, and what the clock reports each tick

func status(_ s: GameState) -> J {
    let me = s.player
    var out: J = [
        "t": s.time, "stamp": s.stamp, "day": Clock.day(s.time),
        "date": "\(Clock.dateText(s.time)) \u{00B7} \(Clock.timeText(s.time))",
        "cash": s.rules.unlimitedMoney ? "No limit" : money(me.cash),
        "red": me.cash < 0 && !s.rules.unlimitedMoney,
        "logs": s.nextLog
    ]
    out["pin"] = Web.pinFlight != nil ? "flight" : Web.pinAirport != nil ? "airport" : "none"
    return out
}

func viewTop() -> J {
    guard let s = Web.state else { return [:] }
    var out = status(s)
    out["id"] = s.id
    out["name"] = s.player.identity.name
    out["badge"] = badgeJ(s.player.identity)
    out["rivals"] = s.rules.rivals
    out["hubs"] = s.player.hubs.map(\.code)
    out["carriers"] = s.carriers.map { c -> J in
        ["id": c.id, "label": c.isPlayer ? "Mine" : c.identity.code, "colour": lineColour(c), "mine": c.isPlayer]
    }
    return out
}

/// Keeps the map centred on the flight being followed, and lets go when it lands.
func track(_ s: GameState, follow: Bool, into out: inout J) {
    guard let id = Web.pinFlight else { return }
    guard let leg = Web.sim.airborne(s, at: s.time).first(where: { $0.id == id }) else {
        Web.pinFlight = nil
        out["pin"] = "none"
        out["landed"] = true
        return
    }
    if follow, let p = Web.sim.position(leg, s, at: s.time) {
        let g = Geo.latLon(p.at)
        out["look"] = [max(-85, min(85, g.lat)), g.lon]
    }
}

func place(_ iata: String) -> [Double]? {
    guard let a = Web.world.airport(iata) else { return nil }
    let g = Geo.latLon(a.at)
    return [max(-85, min(85, g.lat)), g.lon]
}

// MARK: the map's card for whatever is picked out

func viewCard(_ a: J) -> J {
    guard let s = Web.state else { return ["kind": "none"] }
    let me = s.player
    if let id = Web.pinFlight {
        guard let leg = Web.sim.airborne(s, at: s.time).first(where: { $0.id == id }) else { return ["kind": "none"] }
        let carrier = s.carriers[leg.carrier]
        let done = max(0, min(1, (s.time - leg.dep) / max(leg.arr - leg.dep, 1)))
        let shared = !carrier.isPlayer && s.codeshare(me.id, carrier.id)
        var out: J = [
            "kind": "flight", "key": "\(id)",
            "badge": badgeJ(carrier.identity), "mine": carrier.isPlayer,
            "name": Web.sim.flightName(leg, s),
            "sub": "\(carrier.identity.name) \u{00B7} \u{201C}\(carrier.identity.callsign) \(leg.number)\u{201D}",
            "status": leg.delay >= 15 ? "Late \(leg.delay) min" : leg.delay < 0 ? "Early \(-leg.delay) min" : "On time",
            "statusColour": leg.delay >= 15 ? "rose" : leg.delay < 0 ? "green" : "",
            "done": done, "carrier": carrier.id, "about": "About \(carrier.identity.code)"
        ]
        // the clock asks for this card many times a second, and the aircraft picture does not change
        if !a.b("lite") { out["livery"] = aircraftSVG(carrier.identity, logo: carrier.isPlayer && a.b("logo")) }
        if carrier.isPlayer { out["route"] = carrier.routes[leg.route].id }
        if shared { out["shared"] = "Codeshare: also sold as \(me.identity.code) \(Web.sim.codeshareNumber(leg))." }
        if let ends = Web.sim.ends(leg, s) {
            out["from"] = ["code": code(ends.from), "time": Clock.timeText(leg.dep)]
            out["to"] = ["code": code(ends.to), "time": Clock.timeText(leg.arr)]
            out["togo"] = "\(Clock.span(max(1, Int((leg.arr - s.time) / 60)))) to go \u{00B7} \(Fmt.km(Geo.km(ends.from.at, ends.to.at) * (1 - done))) left"
        }
        return out
    }
    guard let iata = Web.pinAirport, let airport = Web.world.airport(iata) else { return ["kind": "none"] }
    let mine = me.routes.filter { $0.dest == airport.iata || $0.hub == airport.iata }
    var out: J = [
        "kind": "airport", "key": iata, "iata": iata,
        "code": code(airport), "city": "\(airport.city) \(airport.flag)",
        "sub": "\(airport.name) \u{00B7} \(sizeWord(airport))",
        "isHub": me.hub(iata) != nil
    ]
    if let hub = me.hub(iata) {
        out["hubLine"] = "Your hub. \(hub.gates) gates, \(me.used(at: hub.code)) of \(hub.capacity) departures a day in use."
    }
    if !mine.isEmpty && me.hub(iata) == nil {
        out["routes"] = mine.map { r -> J in
            ["id": r.id, "pair": "\(code(r.hub)) \u{2192} \(code(r.dest))", "line": "\(r.flights) a day at \(fare(r.fare))"]
        }
    }
    let rows = Web.sim.board(s, airport: iata, count: 3)
    out["board"] = rows.map { row -> J in
        let ends = Web.sim.ends(row.leg, s)
        var line: J = [
            "time": Clock.timeText(row.when), "flight": Web.sim.flightName(row.leg, s),
            "dir": row.departing ? "to \(code(ends?.to.iata ?? ""))" : "from \(code(ends?.from.iata ?? ""))"
        ]
        if row.leg.delay >= 15 { line["late"] = "late \(row.leg.delay)m" }
        return line
    }
    if me.hub(iata) == nil {
        let planner = a.s("plannerHub")
        let free = me.hubs.map(\.code).filter { hub in !me.routes.contains { $0.hub == hub && $0.dest == iata } }
        if let from = free.contains(planner) ? planner : free.first {
            out["flyFrom"] = ["hub": from, "label": "Fly here from \(code(from))"]
        }
        out["hubLabel"] = "Open a hub \u{00B7} \(money(Market.hubFee(airport)))"
        out["ask"] = hubQuestion(airport)
    }
    return out
}

func hubQuestion(_ a: Airport) -> J {
    ["title": "Open a hub at \(a.city)?",
     "detail": "It costs \(money(Market.hubFee(a))) now and \(money(Market.hubUpkeep(gates: 4))) a day to run. It comes with four gates.",
     "yes": "Open the hub"]
}

// MARK: Routes

func viewRoutes(_ a: J) -> J {
    guard let s = Web.state else { return [:] }
    let me = s.player
    let view = Web.sim.view(s)
    let planner = a.s("plannerHub")
    let month = Clock.month(s.time)
    var hubs: [J] = []
    for hub in me.hubs {
        let used = me.used(at: hub.code)
        let routes = me.routes.filter { $0.hub == hub.code }.sorted { view.look(me.id, $0.id).profitDay > view.look(me.id, $1.id).profitDay }
        let city = Web.world.airport(hub.code)?.city ?? ""
        hubs.append([
            "iata": hub.code,
            "title": "\(code(hub.code)) \(city)", "note": "\(used) of \(hub.capacity) departures",
            "gates": "\(hub.gates) gates, \(Hub.departuresPerGate) departures a day each.",
            "gateLabel": "Buy a gate \u{00B7} \(money(Market.gateFee))",
            "routes": routes.map { r -> J in
                let look = view.look(me.id, r.id)
                return ["id": r.id, "a": code(r.hub), "b": code(r.dest), "city": Web.world.airport(r.dest)?.city ?? "",
                        "auto": r.auto, "runs": r.runs(month: month),
                        "line": "\(r.flights) a day \u{00B7} \(fare(r.fare))",
                        "load": look.load, "loadText": Fmt.percent(look.load),
                        "profit": money(look.profitDay), "good": look.profitDay >= 0]
            }
        ])
    }
    return ["startHub": me.hub(planner) != nil ? planner : (me.hubs.first?.code ?? ""), "empty": me.routes.isEmpty, "hubs": hubs]
}

func viewRoute(_ a: J) -> J {
    let id = a.i("id")
    guard let s = Web.state, let r = s.player.route(id) else { return ["gone": true] }
    let look = Web.sim.view(s).look(s.player.id, r.id)
    let km = Web.world.km(r.hub, r.dest)
    var text = "Each flight carries about \(Int(look.directSeated.rounded())) passengers going all the way"
    if look.connectingSeated >= 1 { text += " and \(Int(look.connectingSeated.rounded())) changing planes" }
    text += ", in \(Market.seats) seats."
    if look.partner >= 1 { text += " About \(Int(look.partner.rounded())) a flight come from partner airlines." }
    if look.rivals > 0 { text += look.rivals == 1 ? " One named rival flies it too." : " \(look.rivals) named rivals fly it too." }
    let airline = s.player.identity.code
    return [
        "id": id, "dest": r.dest,
        "title": "\(code(r.hub)) \u{2192} \(code(r.dest))",
        "sub": "\(Web.world.airport(r.hub)?.city ?? "") to \(Web.world.airport(r.dest)?.city ?? ""), \(Fmt.km(km)).",
        "facts": [fact("Seats filled", Fmt.percent(look.load), look.load > 0.75 ? "green" : "gold"),
                  fact("Profit a day", money(look.profitDay), look.profitDay >= 0 ? "green" : "rose"),
                  fact("Your share", Fmt.percent(look.share))],
        "passengers": text,
        "auto": r.auto, "flights": "\(r.flights)", "fare": fare(r.fare),
        "going": "Going fare \(fare(Market.baseFare(km: km)))",
        "hours": Clock.two(r.first / 60) + "h", "minutes": Clock.two(r.first % 60) + "m",
        "months": (1...12).map { m -> J in ["m": m, "letter": String(Clock.monthNames[m - 1].prefix(1)), "on": r.runs(month: m)] },
        "allYear": r.allYear, "summer": r.months == 0b0001_1111_0000, "winter": r.months == 0b1100_0000_0111,
        "timetable": Web.sim.timetable(r, rules: s.rules).map { t -> J in
            ["a": "\(airline) \(t.number)", "at": "\(Clock.hhmm(t.out)) \u{2192} \(Clock.hhmm(t.outIn))",
             "b": "\(airline) \(t.number + 1)", "bt": "\(Clock.hhmm(t.back)) \u{2192} \(Clock.hhmm(t.backIn))"]
        },
        "ask": ["title": "Close \(code(r.hub)) to \(code(r.dest))?",
                "detail": "Its flights stop at once. The money spent opening it is not returned.", "yes": "Close the route"]
    ]
}

func viewNewRoute(_ a: J) -> J {
    let hub = a.s("hub"), dest = a.s("dest")
    guard let s = Web.state, let from = Web.world.airport(hub), let to = Web.world.airport(dest) else { return ["gone": true] }
    let me = s.player
    let flights = max(1, a.i("flights"))
    let km = Geo.km(from.at, to.at)
    let going = Market.baseFare(km: km).rounded()
    let price = a.d("fare") > 0 ? a.d("fare") : going
    let look = Web.sim.view(s).estimate(me, hub: from, dest: to, flights: flights, fare: price, skip: nil, seasons: s.rules.seasons, world: Web.world)
    let room = (me.hub(hub)?.capacity ?? 0) - me.used(at: hub)
    var out: J = [
        "title": "New route to \(code(to))",
        "sub": "\(to.city) \(to.flag), \(Fmt.km(km)) from \(from.city). About \(Clock.span(Market.blockMinutes(from: from, to: to, jet: s.rules.jetStreams))) out and \(Clock.span(Market.blockMinutes(from: to, to: from, jet: s.rules.jetStreams))) back.",
        "facts": [fact("Seats filled", Fmt.percent(look.load), look.load > 0.75 ? "green" : "gold"),
                  fact("Profit a day", money(look.profitDay), look.profitDay >= 0 ? "green" : "rose"),
                  fact("Your share", Fmt.percent(look.share))],
        "want": "\(Int(look.potential.rounded())) people a day want this trip each way." + (look.rivals > 0 ? " \(look.rivals) named \(look.rivals == 1 ? "rival flies" : "rivals fly") it." : ""),
        "flights": "\(flights)", "price": price, "fare": fare(price), "going": "Going fare \(fare(going))",
        "open": "Open it \u{00B7} \(money(Market.routeFee(km: km)))"
    ]
    if me.hubs.count > 1 {
        out["hubs"] = me.hubs.map { h -> J in ["iata": h.code, "label": "From \(code(h.code))", "on": h.code == hub] }
    }
    if room < flights {
        out["room"] = "\(code(hub)) has room for \(max(room, 0)) more departures a day. Buy a gate on the Routes tab for more."
    }
    return out
}

/// The number of flights and the fare that earn most on a new route.
func bestPlan(_ a: J) -> J {
    guard let s = Web.state, let from = Web.world.airport(a.s("hub")), let to = Web.world.airport(a.s("dest")) else { return [:] }
    let view = Web.sim.view(s)
    let room = (s.player.hub(from.iata)?.capacity ?? 0) - s.player.used(at: from.iata)
    let going = Market.baseFare(km: Geo.km(from.at, to.at))
    var top = -Double.infinity
    var flights = max(1, a.i("flights")), price = a.d("fare")
    for n in 1...max(1, min(room, 12)) {
        var step = 0.6
        while step <= 1.9001 {
            let look = view.estimate(s.player, hub: from, dest: to, flights: n, fare: (going * step).rounded(), skip: nil, seasons: s.rules.seasons, world: Web.world)
            if look.profitDay > top {
                top = look.profitDay
                flights = n
                price = (going * step).rounded()
            }
            step += 0.05
        }
    }
    return ["flights": flights, "fare": price]
}

func search(_ a: J) -> J {
    let kind = a.s("for"), hub = a.s("hub")
    let found = Web.world.search(a.s("text"), limit: max(1, a.i("limit")))
    return ["list": found.map { p -> J in
        var detail = ""
        if kind == "destination" { detail = Fmt.km(Web.world.km(hub, p.iata)) }
        if kind == "hub" { detail = money(Market.hubFee(p)) }
        var row: J = ["iata": p.iata, "code": code(p), "city": "\(p.city) \(p.flag)", "plain": p.city, "name": p.name, "size": sizeWord(p), "detail": detail]
        if kind == "hub" { row["ask"] = hubQuestion(p) }
        if kind == "destination", let s = Web.state {
            if p.iata == hub { row["no"] = "That is the hub itself." }
            else if s.player.routes.contains(where: { $0.hub == hub && $0.dest == p.iata }) { row["no"] = "You already fly there from \(code(hub))." }
        }
        return row
    }, "title": kind == "destination" ? "Fly from \(code(hub)) to\u{2026}" : "Open a hub at\u{2026}"]
}

// MARK: Planner

func ideas(hub: String) -> [Idea] {
    guard let s = Web.state, let a = Web.world.airport(hub), let base = s.player.hub(hub) else { return [] }
    let key = "\(hub) \(s.stamp)"
    if key != Web.ideaKey {
        Web.ideaKey = key
        Web.ideaList = Planner.ideas(Web.sim.view(s), state: s, world: Web.world, carrier: s.player, hub: a,
                                     room: max(1, base.capacity - s.player.used(at: hub)), count: 14)
    }
    return Web.ideaList
}

func viewPlanner(_ a: J) -> J {
    guard let s = Web.state else { return [:] }
    let me = s.player
    let wanted = a.s("hub")
    let hub = me.hub(wanted) ?? me.hubs.first
    let ticked = Set((a["ticked"] as? [String]) ?? [])
    var out: J = [
        "hubs": me.hubs.map { h -> J in
            ["iata": h.code, "label": "\(code(h.code)) \(Web.world.airport(h.code)?.city ?? "")", "on": h.code == hub?.code]
        }
    ]
    if let hub {
        let used = me.used(at: hub.code)
        out["hub"] = hub.code
        out["gates"] = [fact("Gates", "\(hub.gates)"),
                        fact("Departures a day", "\(used) of \(hub.capacity)", used >= hub.capacity ? "rose" : ""),
                        fact("Routes", "\(me.routes.filter { $0.hub == hub.code }.count)")]
        out["gateLabel"] = "Buy a gate \u{00B7} \(money(Market.gateFee))"
        let list = ideas(hub: hub.code)
        let chosen = list.filter { ticked.contains($0.dest.iata) }
        let cost = chosen.reduce(0) { $0 + $1.fee }
        out["ideas"] = list.map { idea -> J in
            ["iata": idea.dest.iata, "code": code(idea.dest), "city": idea.dest.city,
             "line": "\(Fmt.km(idea.km)) \u{00B7} \(idea.flights) a day at \(fare(idea.fare))" + (idea.look.rivals > 0 ? " \u{00B7} \(idea.look.rivals) rival\(idea.look.rivals == 1 ? "" : "s")" : ""),
             "profit": "\(money(idea.look.profitDay)) a day",
             "payback": idea.payback.isFinite ? "pays back in \(Int(idea.payback.rounded(.up))) days" : "",
             "on": ticked.contains(idea.dest.iata)]
        }
        out["best"] = list.prefix(5).map(\.dest.iata)
        out["chosen"] = chosen.count
        out["openLabel"] = chosen.isEmpty ? "Open ticked routes" : "Open \(chosen.count) \u{00B7} \(money(cost))"
    }
    let on = me.routes.filter(\.auto).count
    out["autoNote"] = "\(on) of \(me.routes.count) routes"
    return out
}

// MARK: Money

func viewMoney(_ a: J) -> J {
    guard let s = Web.state else { return [:] }
    let me = s.player
    let week = me.recent(7)
    var out: J = [
        "cash": s.rules.unlimitedMoney ? "No limit" : money(me.cash),
        "red": me.cash < 0 && !s.rules.unlimitedMoney,
        "facts1": [fact("Airline worth", money(Web.sim.value(me))),
                   fact("Owed", money(me.loan), me.loan > 0 ? "gold" : ""),
                   fact("On time", Fmt.percent(me.punctuality(before: Clock.day(s.time))))],
        "facts2": [fact("Profit, 7 days", money(week.profit), week.profit >= 0 ? "green" : "rose"),
                   fact("Passengers, 7 days", Fmt.grouped(week.passengers)),
                   fact("Flights, 7 days", Fmt.grouped(week.flights))]
    ]
    let days = Array(me.days.suffix(14))
    let peak = max(days.map { abs($0.profit) }.max() ?? 1, 1)
    let picked: Int? = a.has("picked") ? a.i("picked") : nil
    let shown = days.first { $0.day == picked } ?? days.last
    out["losses"] = days.contains { $0.profit < 0 }
    out["chartNote"] = shown.map { "\(Clock.dateText(Double($0.day) * 86400)): \(money($0.profit))" } ?? ""
    out["days"] = days.map { d -> J in
        ["day": d.day, "tall": max(abs(d.profit) / peak * 56, 2), "up": d.profit >= 0, "on": d.day == shown?.day,
         "letter": String(Clock.dayNames[Clock.weekday(day: d.day)].prefix(1))]
    }
    if let shown {
        out["shown"] = "Took \(money(shown.revenue)), spent \(money(shown.cost)). \(Fmt.grouped(shown.passengers)) passengers on \(shown.flights) flights, \(shown.late) of them late."
    }
    let month = Clock.month(s.time)
    let hubs = me.hubs.reduce(0) { $0 + Market.hubUpkeep(gates: $1.gates) }
    let stations = Market.stationCost * Double(me.routes.filter { $0.runs(month: month) }.count)
    out["costs"] = [["l": "Hubs and gates", "v": money(hubs)],
                    ["l": "Staff at \(me.routes.count) destinations", "v": money(stations)],
                    ["l": "Marketing", "v": money(Market.marketingCost(me.marketing))],
                    ["l": "Interest on the loan", "v": money(me.loan * Market.interest)]]
    if !s.rules.unlimitedMoney {
        out["loan"] = ["note": "limit \(money(Web.sim.loanLimit(me)))",
                       "text": "Interest is \(Fmt.fixed(Market.interest * 100, 3))% a day on what is owed. The limit rises as the airline earns more.",
                       "borrow": "Borrow \(money(5_000_000))", "repay": "Repay \(money(5_000_000))", "all": me.loan > 0]
    }
    out["service"] = ["names": Service.allCases.map(\.title), "on": me.service.rawValue, "about": me.service.about]
    out["marketing"] = ["names": Market.marketingNames, "on": me.marketing, "note": "\(money(Market.marketingCost(me.marketing))) a day"]
    return out
}

// MARK: League

func viewLeague() -> J {
    guard let s = Web.state else { return [:] }
    let ranked = s.carriers.sorted { Web.sim.value($0) > Web.sim.value($1) }
    let stars = Web.sim.view(s).stars
    var out: J = ["rivals": s.rules.rivals]
    out["rows"] = ranked.enumerated().map { place, c -> J in
        let group = s.alliance(of: c.id)
        let shared = !c.isPlayer && s.codeshare(s.player.id, c.id)
        var row: J = [
            "place": s.rules.rivals ? place + 1 : 1, "id": c.id, "badge": badgeJ(c.identity), "mine": c.isPlayer,
            "name": c.identity.name,
            "line": "\(c.routes.count) routes \u{00B7} \(Fmt.fixed(stars[c.id] ?? 3, 1)) of 5" + (shared ? " \u{00B7} codeshare" : ""),
            "worth": money(Web.sim.value(c))
        ]
        if let group { row["group"] = ["name": group.name, "colour": group.colour] }
        return row
    }
    if s.rules.rivals {
        let mine = s.alliance(of: s.player.id)
        let groups = (s.alliances ?? []).sorted { Web.sim.value($0, s) > Web.sim.value($1, s) }
        out["allianceNote"] = mine.map { "you are in \($0.name)" } ?? "you are in none"
        out["inOne"] = mine != nil
        out["groups"] = groups.map { group -> J in
            ["id": group.id, "name": group.name, "colour": group.colour, "worth": money(Web.sim.value(group, s)),
             "members": group.members.compactMap { id in s.carriers.first(where: { $0.id == id }) }.map { c -> J in ["badge": badgeJ(c.identity), "mine": c.isPlayer] },
             "can": mine?.id == group.id ? "leave" : mine == nil ? "join" : "",
             "ask": ["title": "Leave \(group.name)?",
                     "detail": "Its members stop handing passengers on to your flights, and may go after your airports again.", "yes": "Leave"]]
        }
        out["found"] = "Found it \u{00B7} \(money(Sim.allianceFee))"
    }
    out["goalNote"] = "\(s.goalsDone.count) of \(Sim.goals.count)"
    out["goals"] = Sim.goals.map { goal -> J in
        var row: J = ["title": goal.title, "done": s.goalsDone.contains(goal.id)]
        if !s.rules.unlimitedMoney { row["reward"] = money(goal.reward) }
        return row
    }
    out["diary"] = s.log.suffix(24).reversed().map { entry -> J in
        let d = Clock.date(day: Clock.day(entry.time))
        return ["stamp": "\(d.day) \(Clock.monthNames[d.month - 1]) \(Clock.hhmm(Clock.minuteOfDay(entry.time)))",
                "text": entry.text, "colour": entry.kind == 2 ? "rose" : entry.kind == 1 ? "sky" : ""]
    }
    return out
}

func viewAirline(_ a: J) -> J {
    let id = a.i("id")
    guard let s = Web.state, let c = s.carriers.first(where: { $0.id == id }) else { return ["gone": true] }
    let week = c.recent(7)
    var out: J = [
        "id": id, "title": c.identity.name, "badge": badgeJ(c.identity), "mine": c.isPlayer,
        "codes": "\(c.identity.code) \u{00B7} \(c.identity.longCode) \u{00B7} \u{201C}\(c.identity.callsign)\u{201D}",
        "who": c.isPlayer ? "Your airline" : "Run by the computer",
        "service": "Service: \(c.service.title)",
        "livery": aircraftSVG(c.identity, logo: c.isPlayer && a.b("logo")),
        "about": c.identity.about,
        "facts1": [fact("Worth", money(Web.sim.value(c))), fact("Routes", "\(c.routes.count)"),
                   fact("Rating", "\(Fmt.fixed(Web.sim.view(s).stars[c.id] ?? 3, 1)) of 5")],
        "facts2": [fact("Passengers, 7 days", Fmt.grouped(week.passengers)),
                   fact("Profit, 7 days", money(week.profit), week.profit >= 0 ? "green" : "rose"),
                   fact("On time", Fmt.percent(c.punctuality(before: Clock.day(s.time))))],
        "hubs": c.hubs.map { h -> J in ["iata": h.code, "label": "\(code(h.code)) \(Web.world.airport(h.code)?.city ?? "")"] },
        "voices": Web.sim.voices(c, s)
    ]
    if !c.isPlayer {
        let shared = s.codeshare(s.player.id, c.id)
        let theirs = s.alliance(of: c.id)
        let mine = s.alliance(of: s.player.id)
        var deals: J = [
            "note": theirs.map { "in \($0.name)" } ?? "in no alliance",
            "shared": shared,
            "text": shared ? "You codeshare with \(c.identity.name): your flight numbers ride on their flights and theirs on yours, and passengers change between you wherever your routes meet at a hub."
                           : "A codeshare puts your flight numbers on their flights and theirs on yours. Passengers then change between the two airlines wherever your routes meet at a hub.",
            "offer": "Offer a codeshare \u{00B7} \(money(Sim.codeshareFee))"
        ]
        if let mine, theirs == nil { deals["invite"] = "Invite to \(mine.name)" }
        out["deals"] = deals
    }
    return out
}

// MARK: Airline and settings

func viewMe(_ a: J) -> J {
    guard let s = Web.state else { return [:] }
    return [
        "identity": enc(s.player.identity),
        "livery": aircraftSVG(s.player.identity, logo: a.b("logo")),
        "mode": s.mode.title + " game",
        "rules": ["delays": s.rules.delays, "seasons": s.rules.seasons, "jetStreams": s.rules.jetStreams,
                  "otherAirlines": s.rules.otherAirlines, "rivals": s.rules.rivals, "rivalPace": s.rules.rivalPace],
        "currencies": Currency.all.map(\.code), "currency": Web.currency.code,
        "longCodes": Web.longCodes, "lineHex": Web.lineHex
    ]
}

func awayText(_ a: J) -> J {
    let seconds = a.d("seconds"), profit = a.d("profit"), passengers = a.i("passengers")
    let hours = Int(seconds / 3600)
    var span = "\(Int(seconds / 60)) minutes"
    if hours >= 48 { span = "\(hours / 24) days and \(hours % 24) hours" }
    else if hours >= 1 { span = "\(hours) hour\(hours == 1 ? "" : "s") and \(Int(seconds / 60) % 60) minutes" }
    return ["line": "The airline kept flying for \(span).",
            "facts": [fact("Passengers carried", Fmt.grouped(passengers)),
                      fact(profit >= 0 ? "Money made" : "Money lost", money(abs(profit)), profit >= 0 ? "green" : "rose")]]
}

/// What the start screen needs to list a saved airline.
func info(_ s: GameState) -> J {
    ["id": s.id, "name": s.player.identity.name, "badge": badgeJ(s.player.identity),
     "line": "\(s.mode.title) \u{00B7} \(s.player.routes.count) routes \u{00B7} \(s.player.hubs.count) hub\(s.player.hubs.count == 1 ? "" : "s")",
     "savedAt": s.savedAt]
}

// MARK: what the player does

func act(_ a: J) -> J {
    guard Web.state != nil else { return ["problem": "No airline is open."] }
    var problem: String?
    var out: J = [:]
    let sim = Web.sim!
    switch a.s("kind") {
    case "openHub": problem = sim.openHub(&Web.state!, 0, a.s("code"))
    case "buyGate": problem = sim.buyGate(&Web.state!, 0, hub: a.s("hub"))
    case "openRoute":
        problem = sim.openRoute(&Web.state!, 0, hub: a.s("hub"), dest: a.s("dest"), flights: a.i("flights"), fare: a.has("fare") ? a.d("fare") : nil)
    case "closeRoute": sim.closeRoute(&Web.state!, 0, id: a.i("id"))
    case "edit":
        let id = a.i("id")
        guard let r = Web.state!.player.route(id) else { return ["problem": "That route has gone."] }
        if a.has("flights") { problem = sim.edit(&Web.state!, 0, id: id, flights: r.flights + a.i("flights"), auto: false) }
        else if a.has("fare") { problem = sim.edit(&Web.state!, 0, id: id, fare: r.fare + a.d("fare"), auto: false) }
        else if a.has("first") { problem = sim.edit(&Web.state!, 0, id: id, first: r.first + a.i("first")) }
        else if a.has("month") { problem = sim.edit(&Web.state!, 0, id: id, months: r.months ^ (1 << (a.i("month") - 1))) }
        else if a.has("months") { problem = sim.edit(&Web.state!, 0, id: id, months: a.i("months")) }
        else if a.has("auto") { problem = sim.edit(&Web.state!, 0, id: id, auto: !r.auto) }
    case "tune": sim.tuneNow(&Web.state!, 0, id: a.i("id"))
    case "tuneAll":
        let routes = Web.state!.player.routes.filter(\.auto)
        for r in routes { sim.tuneNow(&Web.state!, 0, id: r.id) }
        out["say"] = "Fares and flights tuned on \(routes.count) routes."
    case "autoAll":
        let on = a.b("on")
        for r in Web.state!.player.routes where r.auto != on {
            if let p = sim.edit(&Web.state!, 0, id: r.id, auto: on) { problem = p }
        }
    case "openIdeas":
        let hub = a.s("hub")
        let ticked = Set((a["ticked"] as? [String]) ?? [])
        let chosen = ideas(hub: hub).filter { ticked.contains($0.dest.iata) }
        var opened = 0
        for idea in chosen {
            if let p = sim.openRoute(&Web.state!, 0, hub: hub, dest: idea.dest.iata, flights: idea.flights, fare: idea.fare) {
                problem = p
                break
            }
            opened += 1
        }
        if opened > 0 { out["say"] = opened == 1 ? "One route opened, timetable written." : "\(opened) routes opened, timetables written." }
        out["opened"] = opened
    case "service": sim.setService(&Web.state!, 0, Service(rawValue: a.i("level")) ?? .standard)
    case "marketing": sim.setMarketing(&Web.state!, 0, a.i("level"))
    case "borrow": problem = sim.borrow(&Web.state!, 0, 5_000_000)
    case "repay": problem = sim.repay(&Web.state!, 0, 5_000_000)
    case "repayAll": problem = sim.repay(&Web.state!, 0, Web.state!.player.loan)
    case "offerCodeshare": problem = sim.offerCodeshare(&Web.state!, with: a.i("id"))
    case "endCodeshare": sim.endCodeshare(&Web.state!, with: a.i("id"))
    case "joinAlliance": problem = sim.joinAlliance(&Web.state!, a.i("id"))
    case "leaveAlliance": sim.leaveAlliance(&Web.state!)
    case "foundAlliance": problem = sim.foundAlliance(&Web.state!, name: a.s("name"))
    case "invite": problem = sim.invite(&Web.state!, a.i("id"))
    case "rule":
        switch a.s("key") {
        case "delays": Web.state!.rules.delays.toggle()
        case "seasons": Web.state!.rules.seasons.toggle()
        case "jetStreams": Web.state!.rules.jetStreams.toggle()
        case "otherAirlines": Web.state!.rules.otherAirlines.toggle()
        case "rivalPace": Web.state!.rules.rivalPace = a.i("value")
        default: break
        }
        Web.state!.touch()
    case "identity":
        guard let made = dec(Identity.self, a["identity"]) else { return ["problem": "That could not be read."] }
        Web.state!.carriers[0].identity = made
        Web.state!.touch()
    default: return ["problem": "Not something the game knows how to do."]
    }
    if let problem { out["problem"] = problem }
    return out
}

// MARK: the one way in

func answer(_ a: J) -> J {
    switch a.s("op") {
    case "lists":
        return [
            "shapes": Badge.shapeNames, "patterns": Badge.patternNames, "swatches": swatches,
            "schemes": Livery.schemeNames, "faces": Livery.faceNames, "sizes": Livery.sizeNames, "places": Livery.placeNames, "tails": Livery.tailNames,
            "blank": enc(Identity(name: "", code: "", longCode: "", callsign: "")),
            "modes": ["casual": Mode.casual.about, "realism": Mode.realism.about, "competitive": Mode.competitive.about],
            "rules": ["casual": enc(Rules.standard(.casual)), "realism": enc(Rules.standard(.realism)), "competitive": enc(Rules.standard(.competitive))],
            "stars": (0..<140).map { i in [Dice.roll(i, 11), Dice.roll(i, 12), Dice.roll(i, 13)] },
            "mark": Exchange.mark
        ]
    case "prefs":
        Web.currency = Currency.named(a.s("currency"))
        Web.longCodes = a.b("longCodes")
        Web.lineHex = a.s("lineHex")
        return [:]
    case "search": return search(a)
    case "livery":
        guard let identity = dec(Identity.self, a["identity"]) else { return [:] }
        return ["svg": aircraftSVG(identity, logo: a.b("logo")), "own": identity.livery != nil]
    case "paint":
        guard let identity = dec(Identity.self, a["identity"]) else { return [:] }
        return ["livery": enc(identity.paint)]
    case "standard":
        guard let badge = dec(Badge.self, a["badge"]) else { return [:] }
        return ["livery": enc(Livery.standard(badge))]
    case "badge":
        guard let identity = dec(Identity.self, a["identity"]) else { return [:] }
        return ["badge": badgeJ(identity)]
    case "exchange":
        if let identity = dec(Identity.self, a["identity"]) { return ["text": Exchange.text(for: identity)] }
        if let s = Web.state { return ["text": Exchange.text(for: s.player.identity)] }
        return [:]
    case "read":
        guard let made = Exchange.identity(from: a.s("text")) else { return [:] }
        return ["identity": enc(made), "badge": badgeJ(made), "name": made.name]
    case "csv":
        guard let s = Web.state else { return [:] }
        return ["text": Web.sim.csv(s, 0)]
    case "new":
        guard let rules = dec(Rules.self, a["rules"]), let identity = dec(Identity.self, a["identity"]) else { return ["problem": "That airline could not be read."] }
        let mode = Mode(rawValue: a.s("mode")) ?? .casual
        let guests = ((a["guests"] as? [String]) ?? []).compactMap { dec(Identity.self, $0) }
        let hub = a.s("hub")
        guard Web.world.airport(hub) != nil else { return ["problem": "Choose a first hub."] }
        Web.state = Web.sim.newGame(mode: mode, rules: rules, identity: identity, hub: hub, now: a.d("now"), guests: mode == .competitive ? guests : [])
        Web.pinAirport = hub
        Web.pinFlight = nil
        Web.ideaKey = ""
        var out = viewTop()
        if let look = place(hub) { out["look"] = look }
        return out
    case "opened":
        guard Web.state != nil else { return [:] }
        Web.state!.touch()
        var out = viewTop()
        if let hub = Web.state!.player.hubs.first, let look = place(hub.code) { out["look"] = look }
        out["gap"] = max(0, a.d("now") - Web.state!.savedAt)
        return out
    case "close":
        Web.state = nil
        Web.pinAirport = nil
        Web.pinFlight = nil
        return [:]
    case "info":
        guard let s = Web.state else { return [:] }
        return info(s)
    case "tick":
        guard Web.state != nil else { return [:] }
        let target = Web.state!.time + max(a.d("passed"), 0) * a.d("speed")
        Web.sim.advance(&Web.state!, to: target)
        Web.state!.savedAt = a.d("now")
        var out = status(Web.state!)
        track(Web.state!, follow: a.b("follow"), into: &out)
        return out
    case "before":
        guard let s = Web.state else { return [:] }
        return ["time": s.time, "savedAt": s.savedAt, "profit": s.player.lifetimeProfit, "passengers": s.player.lifetimePassengers]
    case "advance":
        guard Web.state != nil else { return [:] }
        Web.sim.advance(&Web.state!, to: a.d("to"))
        return ["time": Web.state!.time]
    case "land":
        guard Web.state != nil else { return [:] }
        Web.state!.savedAt = a.d("now")
        Web.state!.touch()
        let s = Web.state!
        var out = viewTop()
        let planner = a.s("plannerHub")
        out["plannerHub"] = planner.isEmpty || s.player.hub(planner) == nil ? (s.player.hubs.first?.code ?? "") : planner
        if a.d("gap") > 900 {
            out["away"] = awayText(["seconds": a.d("gap"), "profit": s.player.lifetimeProfit - a.d("profit"), "passengers": s.player.lifetimePassengers - a.i("passengers")])
        }
        return out
    case "pin":
        Web.pinAirport = a.has("airport") ? a.s("airport") : nil
        Web.pinFlight = nil
        if let iata = Web.pinAirport, let look = place(iata) { return ["look": look] }
        return [:]
    case "top": return viewTop()
    case "card": return viewCard(a)
    case "routes": return viewRoutes(a)
    case "route": return viewRoute(a)
    case "newRoute": return viewNewRoute(a)
    case "best": return bestPlan(a)
    case "planner": return viewPlanner(a)
    case "money": return viewMoney(a)
    case "league": return viewLeague()
    case "airline": return viewAirline(a)
    case "me": return viewMe(a)
    case "act": return act(a)
    default: return ["error": "unknown"]
    }
}
