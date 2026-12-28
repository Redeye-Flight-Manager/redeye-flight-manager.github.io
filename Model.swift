import Foundation

// What a saved game is made of. Everything here can be written to a file and read back.

/// The ways to play. Casual and Realism are the two kinds of relaxed game, with no rival airlines;
/// Competitive puts computer-run airlines (and friends' airlines) in the same sky.
enum Mode: String, Codable {
    /// Easy-going: every route is yours, flights run on time, plenty of money to start.
    case casual
    /// Still no rivals, but the world behaves as it does: other airlines on busy routes, delays, seasons, winds.
    case realism
    /// Everything in Realism, plus rival airlines after the same passengers and a league table.
    case competitive

    /// Games saved by the first version used two older names; they are read as the nearest new mode.
    init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        switch raw {
        case "casual", "sandbox": self = .casual
        case "realism": self = .realism
        default: self = .competitive
        }
    }

    var title: String {
        switch self {
        case .casual: return "Casual"
        case .realism: return "Realism"
        case .competitive: return "Competitive"
        }
    }

    var about: String {
        switch self {
        case .casual: return "Every route is yours alone, flights run on time and you start with plenty of money."
        case .realism: return "Other airlines already fly the busy routes. Delays, weather, seasons and winds are all on."
        case .competitive: return "Six rival airlines race you for the same passengers, on a set budget, with everything real switched on."
        }
    }
}

/// The switches chosen when a game is started. Turn the realism you like on, and leave the rest off.
struct Rules: Codable, Equatable {
    var rivals = true
    var unlimitedMoney = false
    /// Flights can run late (or a little early), and bad weather can hold up an airport for a day.
    var delays = true
    /// Demand rises and falls through the year.
    var seasons = true
    /// Flying east is quicker than flying west at the latitudes where the high winds blow.
    var jetStreams = true
    var startCash = 60_000_000.0
    /// How fast the computer-run airlines grow: 0 relaxed, 1 normal, 2 fierce.
    var rivalPace = 1
    /// The rest of the world's airlines already fly the busy routes, and passengers have to be won from them.
    /// Off, every route is yours alone until a named rival turns up.
    var otherAirlines = true

    static func standard(_ mode: Mode) -> Rules {
        var r = Rules()
        switch mode {
        case .casual:
            r.rivals = false
            r.otherAirlines = false
            r.delays = false
            r.seasons = false
            r.jetStreams = false
            r.startCash = 150_000_000
        case .realism:
            r.rivals = false
        case .competitive:
            break
        }
        return r
    }
}

/// How an airline treats its passengers. It changes what a flight costs and how keen people are to book.
enum Service: Int, Codable, CaseIterable {
    case noFrills, standard, fullService

    var title: String { ["No frills", "Standard", "Full service"][rawValue] }
    var about: String {
        ["Cheapest to run. Passengers expect low fares.",
         "A drink, a snack and a fair seat.",
         "Meals, bags and legroom. Costs more; passengers will pay more."][rawValue]
    }
}

/// The emblem of an airline: a shape, a pattern across it and three colours.
struct Badge: Codable, Equatable {
    /// 0 roundel, 1 shield, 2 square, 3 diamond
    var shape = 0
    /// 0 plain, 1 band, 2 slash, 3 chevron, 4 rising sun, 5 twin stripes, 6 quarters
    var pattern = 1
    /// Three colours as RRGGBB: field, pattern, lettering.
    var colours = ["1D4E89", "F2C14E", "FFFFFF"]
    /// Whether lettering is written on it.
    var letters = true
    /// The owner's own lettering for the badge, up to five characters. Empty or missing means the two-letter code.
    var text: String?

    /// What is written on the badge for an airline with this ticket code.
    func lettering(code: String) -> String {
        let own = (text ?? "").trimmingCharacters(in: .whitespaces)
        return own.isEmpty ? String(code.prefix(2)) : String(own.prefix(5))
    }

    static let shapeNames = ["Roundel", "Shield", "Square", "Diamond"]
    static let patternNames = ["Plain", "Band", "Slash", "Chevron", "Rising sun", "Twin stripes", "Quarters"]
}

/// Colours as plain numbers, so the rules and the map can reason about them without the screen's help.
enum Tint {
    /// Red, green and blue from six letters and digits such as "2456A6", each from 0 to 1.
    static func parts(_ hex: String) -> (r: Double, g: Double, b: Double) {
        var value: UInt32 = 0
        for ch in hex.uppercased().unicodeScalars.prefix(6) {
            let v = ch.value
            let digit: UInt32 = v >= 48 && v <= 57 ? v - 48 : v >= 65 && v <= 70 ? v - 55 : 0
            value = value * 16 + digit
        }
        return (Double((value >> 16) & 255) / 255, Double((value >> 8) & 255) / 255, Double(value & 255) / 255)
    }

    /// An airline's colour made bright enough to show on a dark map: dark colours are lifted, light ones kept.
    static func lifted(_ hex: String) -> (r: Double, g: Double, b: Double) {
        var c = parts(hex)
        let top = max(c.r, max(c.g, c.b))
        if top < 0.06 { return (0.62, 0.68, 0.76) }
        if top < 0.80 {
            let k = 0.80 / top
            c = (c.r * k, c.g * k, c.b * k)
        }
        let light = 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b
        if light < 0.48 {
            let t = min(0.5, (0.48 - light) * 1.0)
            c = (c.r + (1 - c.r) * t, c.g + (1 - c.g) * t, c.b + (1 - c.b) * t)
        }
        return c
    }

    /// How light a colour looks, from 0 (black) to 1 (white).
    static func light(_ hex: String) -> Double {
        let c = parts(hex)
        return 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b
    }

    static func hex(_ c: (r: Double, g: Double, b: Double)) -> String {
        func two(_ v: Double) -> String {
            let n = Int((min(max(v, 0), 1) * 255).rounded())
            let digits = Array("0123456789ABCDEF")
            return String([digits[n / 16], digits[n % 16]])
        }
        return two(c.r) + two(c.g) + two(c.b)
    }
}

/// Who an airline is: the part a player designs.
struct Identity: Codable, Equatable {
    var name = "New Airline"
    /// The two-character code on tickets, like the real "IATA" codes.
    var code = "NA"
    /// The three-letter code controllers use, like the real "ICAO" codes.
    var longCode = "NAL"
    /// The word spoken on the radio before the flight number.
    var callsign = "NEWAIR"
    /// A line or two about the airline, in the owner's words.
    var about = ""
    var badge = Badge()
    /// How its aircraft are painted. Missing means a livery worked out from the badge.
    var livery: Livery?

    /// The livery its aircraft wear.
    var paint: Livery { livery ?? Livery.standard(badge) }
}

/// How an airline paints its aircraft: colours, a paint scheme, the words along the side and what goes on the tail.
struct Livery: Codable, Equatable {
    /// Colours as RRGGBB.
    var body = "FFFFFF"
    var accent = "1D4E89"
    var second = "F2C14E"
    var tail = "1D4E89"
    var engine = "1D4E89"
    /// 0 plain, 1 cheatline, 2 belly, 3 sweep, 4 ribbons, 5 nose, 6 wave
    var scheme = 3
    /// The words along the side. Empty means the airline's name.
    var title = ""
    var titleOn = true
    var titleColour = "1D4E89"
    /// 0 poster capitals, 1 italic, 2 plain
    var titleFace = 0
    /// 0 small and 1 large, both above the windows; 2 billboard, right across them
    var titleSize = 1
    /// 0 front, 1 middle, 2 rear
    var titlePlace = 0
    /// 0 nothing, 1 the badge, 2 the ticket code in big letters, 3 stripes
    var tailMark = 1
    /// A name painted by the nose, such as a city. Up to 20 characters; may be empty.
    var name = ""

    static let schemeNames = ["Plain", "Cheatline", "Belly", "Sweep", "Ribbons", "Nose", "Wave"]
    static let faceNames = ["Poster", "Italic", "Plain"]
    static let sizeNames = ["Small", "Large", "Billboard"]
    static let placeNames = ["Front", "Middle", "Rear"]
    static let tailNames = ["Nothing", "Badge", "Code", "Stripes"]

    /// The words painted along the side for an airline of this name.
    func words(airline: String) -> String {
        let own = title.trimmingCharacters(in: .whitespaces)
        return String((own.isEmpty ? airline : own).prefix(24))
    }

    /// A livery worked out from a badge, so every airline has one before anyone paints it.
    static func standard(_ badge: Badge) -> Livery {
        let field = badge.colours.first ?? "1D4E89"
        let mark = badge.colours.count > 1 ? badge.colours[1] : "F2C14E"
        var made = Livery()
        // a very pale badge colour would vanish on a pale aircraft, so the two swap places
        let pale = Tint.light(field) > 0.78
        made.accent = pale ? mark : field
        made.second = pale ? field : mark
        if Tint.light(made.accent) > 0.78 { made.accent = "17233B" }
        made.tail = made.accent
        made.engine = badge.pattern % 2 == 0 ? made.accent : made.body
        made.scheme = 1 + (badge.shape * 3 + badge.pattern) % 6
        made.titleColour = Tint.light(made.accent) > 0.6 ? "17233B" : made.accent
        made.titleFace = badge.shape % 3
        // words stay clear of the paint: forward of a sweep or ribbons, aft of a painted nose
        made.titlePlace = made.scheme == 5 ? 1 : 0
        made.titleSize = 1
        return made
    }

    /// Anything read from outside is brought back inside what the painter understands.
    mutating func tidy() {
        func clean(_ hex: String) -> String {
            let h = hex.uppercased().filter { "0123456789ABCDEF".contains($0) }
            return h.count == 6 ? h : "888888"
        }
        body = clean(body); accent = clean(accent); second = clean(second)
        tail = clean(tail); engine = clean(engine); titleColour = clean(titleColour)
        scheme = min(max(scheme, 0), Livery.schemeNames.count - 1)
        titleFace = min(max(titleFace, 0), Livery.faceNames.count - 1)
        titleSize = min(max(titleSize, 0), Livery.sizeNames.count - 1)
        titlePlace = min(max(titlePlace, 0), Livery.placeNames.count - 1)
        tailMark = min(max(tailMark, 0), Livery.tailNames.count - 1)
        title = String(title.prefix(24))
        name = String(name.prefix(20))
    }
}

/// A base an airline flies from. Each gate handles six departures a day.
struct Hub: Codable, Equatable {
    var code: String
    var gates: Int
    static let departuresPerGate = 6
    var capacity: Int { gates * Hub.departuresPerGate }
}

/// A route from a hub to another airport, flown there and back a number of times a day.
struct Route: Codable, Equatable, Identifiable {
    var id: Int
    var hub: String
    var dest: String
    /// Round trips a day.
    var flights: Int
    /// One-way ticket price in dollars.
    var fare: Double
    /// When the first flight of the day leaves the hub, in minutes after midnight Zulu. Any minute will do.
    var first: Int
    /// Which months it runs, one bit per month (bit 0 is January). 4095 is all year.
    var months = 4095
    /// When on, the game keeps the fare and the number of flights tuned for the best profit.
    var auto = true
    /// The moment it was opened.
    var opened: Double

    func runs(month: Int) -> Bool { months & (1 << (month - 1)) != 0 }
    var allYear: Bool { months & 4095 == 4095 }
    /// The number its flights start from: outbound flights are even, the flights home are odd.
    var numberBase: Int { 10 + id * 50 }
}

/// One day's totals for an airline.
struct DayStat: Codable, Equatable {
    var day: Int
    var passengers = 0
    var revenue = 0.0
    var cost = 0.0
    var flights = 0
    /// Flights that arrived a quarter of an hour late or worse.
    var late = 0
    var profit: Double { revenue - cost }
}

/// An airline in the game: the player's own, or one the computer runs.
struct Carrier: Codable, Identifiable {
    var id: Int
    var identity: Identity
    var isPlayer: Bool
    var cash: Double
    var loan = 0.0
    var hubs: [Hub] = []
    var routes: [Route] = []
    var service = Service.standard
    /// 0 none, 1 local, 2 national, 3 everywhere. Costs money every day and makes people likelier to book.
    var marketing = 0
    var nextRoute = 1
    /// The last 35 days, oldest first.
    var days: [DayStat] = []
    var lifetimePassengers = 0
    var lifetimeProfit = 0.0
    /// Money put into hubs, gates and routes, counted as part of what the airline is worth.
    var invested = 0.0
    /// For computer-run airlines: when it next makes decisions, and its own stream of choices.
    var thinkAt = 0.0
    var seed = 1
    var draws = 0

    func hub(_ code: String) -> Hub? { hubs.first { $0.code == code } }
    func route(_ id: Int) -> Route? { routes.first { $0.id == id } }
    /// Departures a day already planned from a hub.
    func used(at hub: String) -> Int { routes.filter { $0.hub == hub }.reduce(0) { $0 + $1.flights } }

    /// Totals for the newest `count` whole days.
    func recent(_ count: Int) -> DayStat {
        var sum = DayStat(day: 0)
        for d in days.suffix(count) {
            sum.passengers += d.passengers
            sum.revenue += d.revenue
            sum.cost += d.cost
            sum.flights += d.flights
            sum.late += d.late
        }
        return sum
    }

    /// The share of flights that arrived on time (within a quarter of an hour) over the last seven whole days
    /// before `day`.
    func punctuality(before day: Int) -> Double {
        var flights = 0, late = 0
        for d in days where d.day < day && d.day >= day - 7 {
            flights += d.flights
            late += d.late
        }
        return flights > 0 ? 1 - Double(late) / Double(flights) : 1
    }
}

/// A group of airlines that sell seats on each other's flights and leave each other's hubs alone.
struct Alliance: Codable, Equatable, Identifiable {
    var id: Int
    var name: String
    /// Six letters and digits, for its badge and its lines on the league table.
    var colour: String
    /// The ids of the airlines in it.
    var members: [Int]
}

/// A closer deal between two airlines: each puts its own flight numbers on the other's flights.
struct Codeshare: Codable, Equatable {
    var a: Int
    var b: Int
    var since: Double

    func joins(_ x: Int, _ y: Int) -> Bool { (a == x && b == y) || (a == y && b == x) }
}

/// A line in the airline's diary.
struct LogLine: Codable, Equatable, Identifiable {
    var id: Int
    var time: Double
    var text: String
    /// 0 news, 1 good, 2 warning
    var kind = 0
}

/// A whole saved game.
struct GameState: Codable {
    var version = 1
    var id: String
    var mode: Mode
    var rules: Rules
    /// The game's clock: seconds since 1970, Zulu.
    var time: Double
    /// When the game began.
    var started: Double
    /// The real-world moment this was last saved, to work out how long the app was closed.
    var savedAt: Double
    /// The player's airline is always first.
    var carriers: [Carrier]
    var log: [LogLine] = []
    var nextLog = 1
    var goalsDone: [String] = []
    /// Alliances and codeshares. Missing in games saved before they existed.
    var alliances: [Alliance]?
    var codeshares: [Codeshare]?
    var nextAlliance: Int?
    /// Goes up every time anything about any route, hub or airline changes, so the market is worked out afresh.
    var stamp = 0

    var player: Carrier {
        get { carriers[0] }
        set { carriers[0] = newValue }
    }

    /// The alliance an airline belongs to, if any.
    func alliance(of carrier: Int) -> Alliance? { (alliances ?? []).first { $0.members.contains(carrier) } }

    func codeshare(_ x: Int, _ y: Int) -> Bool { (codeshares ?? []).contains { $0.joins(x, y) } }

    /// How closely two airlines work together: 0 not at all, more for allies, more again with a codeshare.
    /// It is the share of through-passengers they hand on to each other's flights.
    func link(_ x: Int, _ y: Int) -> Double {
        if x == y { return 0 }
        var strength = 0.0
        if let mine = alliance(of: x), mine.members.contains(y) { strength += 0.07 }
        if codeshare(x, y) { strength += 0.11 }
        return strength
    }

    mutating func note(_ text: String, kind: Int = 0) {
        log.append(LogLine(id: nextLog, time: time, text: text, kind: kind))
        nextLog += 1
        if log.count > 60 { log.removeFirst(log.count - 60) }
    }

    /// Every change gets a number no other state in the app has had, so a worked-out market is never
    /// mistaken for another game's.
    mutating func touch() {
        Stamp.last += 1
        stamp = Stamp.last
    }
}

enum Stamp {
    static var last = 0
}

/// Turns an airline's design into a line of text that can be sent to a friend, and back again.
enum Exchange {
    static let mark = "RE1."
    /// Codes made by the first version of the game are still read.
    static let oldMark = "FC1."

    static func text(for identity: Identity) -> String {
        guard let data = try? JSONEncoder().encode(identity) else { return "" }
        return mark + data.base64EncodedString()
    }

    static func identity(from text: String) -> Identity? {
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard clean.hasPrefix(mark) || clean.hasPrefix(oldMark), let data = Data(base64Encoded: String(clean.dropFirst(mark.count))) else { return nil }
        guard var made = try? JSONDecoder().decode(Identity.self, from: data) else { return nil }
        // text from outside is trimmed to sensible sizes before it is trusted
        made.name = String(made.name.prefix(40))
        made.code = String(made.code.uppercased().prefix(2))
        made.longCode = String(made.longCode.uppercased().prefix(3))
        made.callsign = String(made.callsign.uppercased().prefix(16))
        made.about = String(made.about.prefix(240))
        made.badge.shape = min(max(made.badge.shape, 0), Badge.shapeNames.count - 1)
        made.badge.pattern = min(max(made.badge.pattern, 0), Badge.patternNames.count - 1)
        made.badge.text = made.badge.text.map { String($0.prefix(5)) }
        made.badge.colours = made.badge.colours.prefix(3).map { hex in
            let h = hex.uppercased().filter { "0123456789ABCDEF".contains($0) }
            return h.count == 6 ? h : "888888"
        }
        while made.badge.colours.count < 3 { made.badge.colours.append("FFFFFF") }
        made.livery?.tidy()
        return made.name.isEmpty ? nil : made
    }
}
