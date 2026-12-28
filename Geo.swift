import Foundation

// The round-earth maths, the clock and calendar, and a few small tools the whole game leans on.
// Nothing in the Core folder draws anything: it is the rules of the game, kept apart so they can be tested.

/// A direction from the centre of the earth, or any point in space. Every airport is one of these.
struct Vec3: Equatable {
    var x: Double
    var y: Double
    var z: Double

    static func + (a: Vec3, b: Vec3) -> Vec3 { Vec3(x: a.x + b.x, y: a.y + b.y, z: a.z + b.z) }
    static func - (a: Vec3, b: Vec3) -> Vec3 { Vec3(x: a.x - b.x, y: a.y - b.y, z: a.z - b.z) }
    static func * (a: Vec3, k: Double) -> Vec3 { Vec3(x: a.x * k, y: a.y * k, z: a.z * k) }
    func dot(_ b: Vec3) -> Double { x * b.x + y * b.y + z * b.z }
    func cross(_ b: Vec3) -> Vec3 { Vec3(x: y * b.z - z * b.y, y: z * b.x - x * b.z, z: x * b.y - y * b.x) }
    var length: Double { sqrt(dot(self)) }
    var unit: Vec3 {
        let l = length
        return l > 0 ? self * (1 / l) : Vec3(x: 1, y: 0, z: 0)
    }
}

enum Geo {
    static let earthKm = 6371.0

    /// The point on a ball of radius 1 for a place given in degrees. North pole is z = 1.
    static func unit(lat: Double, lon: Double) -> Vec3 {
        let p = lat * .pi / 180, l = lon * .pi / 180
        return Vec3(x: cos(p) * cos(l), y: cos(p) * sin(l), z: sin(p))
    }

    static func latLon(_ v: Vec3) -> (lat: Double, lon: Double) {
        (asin(max(-1, min(1, v.z))) * 180 / .pi, atan2(v.y, v.x) * 180 / .pi)
    }

    /// The angle between two places, seen from the centre of the earth, in radians.
    static func angle(_ a: Vec3, _ b: Vec3) -> Double {
        atan2(a.cross(b).length, a.dot(b))
    }

    /// The shortest way over the ground between two places.
    static func km(_ a: Vec3, _ b: Vec3) -> Double { angle(a, b) * earthKm }

    /// A point part-way along the shortest path from a to b (t = 0 is a, t = 1 is b).
    static func along(_ a: Vec3, _ b: Vec3, _ t: Double) -> Vec3 {
        let w = angle(a, b)
        if w < 1e-9 { return a }
        let s = sin(w)
        return (a * (sin((1 - t) * w) / s) + b * (sin(t * w) / s)).unit
    }

    /// The compass direction to set off in from a towards b: 0 north, 90 east.
    static func bearing(from a: Vec3, to b: Vec3) -> Double {
        let north = Vec3(x: 0, y: 0, z: 1)
        let east = north.cross(a)
        if east.length < 1e-9 { return 0 }
        let e = east.unit
        let n = a.cross(e)
        let d = b - a * a.dot(b)
        let deg = atan2(d.dot(e), d.dot(n)) * 180 / .pi
        return deg < 0 ? deg + 360 : deg
    }

    /// Where on earth the sun is straight overhead at a moment, for drawing day and night.
    static func sun(at time: Double) -> Vec3 {
        let day = Clock.dayOfYear(time)
        let tilt = -23.44 * cos(2 * .pi * (Double(day) + 10) / 365.0)
        let seconds = time - floor(time / 86400) * 86400
        return unit(lat: tilt, lon: 180 - seconds / 240)        // noon at Greenwich when the day is half gone
    }
}

/// The game's clock is ordinary world time ("Zulu", as pilots say): seconds counted from 1 January 1970.
enum Clock {
    static func day(_ time: Double) -> Int { Int(floor(time / 86400)) }
    static func minuteOfDay(_ time: Double) -> Int { Int((time - floor(time / 86400) * 86400) / 60) }

    /// Year, month (1 to 12) and day of the month for a count of days since 1970.
    static func date(day: Int) -> (year: Int, month: Int, day: Int) {
        let z = day + 719468
        let era = (z >= 0 ? z : z - 146096) / 146097
        let doe = z - era * 146097
        let yoe = (doe - doe / 1460 + doe / 36524 - doe / 146096) / 365
        let doy = doe - (365 * yoe + yoe / 4 - yoe / 100)
        let mp = (5 * doy + 2) / 153
        let d = doy - (153 * mp + 2) / 5 + 1
        let m = mp < 10 ? mp + 3 : mp - 9
        return (yoe + era * 400 + (m <= 2 ? 1 : 0), m, d)
    }

    static func month(_ time: Double) -> Int { date(day: day(time)).month }

    /// 0 is Monday, 6 is Sunday.
    static func weekday(day: Int) -> Int { ((day % 7) + 10) % 7 }

    static func dayOfYear(_ time: Double) -> Int {
        let d = day(time)
        let now = date(day: d)
        var first = d
        while date(day: first - 1).year == now.year { first -= 1 }
        return d - first + 1
    }

    static let monthNames = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
    static let dayNames = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]

    /// "Sun 27 Dec 2026"
    static func dateText(_ time: Double) -> String {
        let d = day(time)
        let c = date(day: d)
        return "\(dayNames[weekday(day: d)]) \(c.day) \(monthNames[c.month - 1]) \(c.year)"
    }

    /// "14:05Z"
    static func timeText(_ time: Double) -> String { hhmm(minuteOfDay(time)) + "Z" }

    /// Minutes after midnight as 07:41. Wraps past midnight.
    static func hhmm(_ minutes: Int) -> String {
        let m = ((minutes % 1440) + 1440) % 1440
        return two(m / 60) + ":" + two(m % 60)
    }

    static func two(_ n: Int) -> String { n < 10 ? "0\(n)" : "\(n)" }

    /// 135 minutes reads "2h 15m".
    static func span(_ minutes: Int) -> String {
        minutes < 60 ? "\(minutes)m" : "\(minutes / 60)h \(two(minutes % 60))m"
    }
}

/// Numbers that look random but always come out the same for the same inputs, so the game can work out
/// what happened while it was closed and get the same answer every time.
enum Dice {
    static func mix(_ value: UInt64) -> UInt64 {
        var z = value &+ 0x9E37_79B9_7F4A_7C15
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    /// A number from 0 up to (not including) 1, decided only by the numbers passed in.
    static func roll(_ parts: Int...) -> Double {
        var h: UInt64 = 0x51_7CC1_B727_220A
        for p in parts { h = mix(h ^ UInt64(bitPattern: Int64(p))) }
        return Double(h >> 11) / 9_007_199_254_740_992.0
    }
}

/// A stream of such numbers, for the computer-run airlines' choices.
struct Stream {
    let seed: Int
    /// How many numbers have been drawn so far.
    var count: Int
    mutating func next() -> Double {
        count += 1
        return Dice.roll(seed, count, 7)
    }
    mutating func pick(_ count: Int) -> Int { min(count - 1, Int(next() * Double(count))) }
}

/// Which money amounts are shown in. The game counts in US dollars; other currencies are for show,
/// at fixed rates that are not kept up to date.
struct Currency: Equatable {
    let code: String
    let symbol: String
    let perDollar: Double

    static let all: [Currency] = [
        Currency(code: "USD", symbol: "$", perDollar: 1),
        Currency(code: "EUR", symbol: "\u{20AC}", perDollar: 0.92),
        Currency(code: "GBP", symbol: "\u{00A3}", perDollar: 0.79),
        Currency(code: "INR", symbol: "\u{20B9}", perDollar: 84),
        Currency(code: "JPY", symbol: "\u{00A5}", perDollar: 150),
        Currency(code: "CAD", symbol: "C$", perDollar: 1.37),
        Currency(code: "AUD", symbol: "A$", perDollar: 1.52),
        Currency(code: "CNY", symbol: "CN\u{00A5}", perDollar: 7.2),
        Currency(code: "AED", symbol: "AED ", perDollar: 3.67),
        Currency(code: "CHF", symbol: "CHF ", perDollar: 0.88)
    ]

    static func named(_ code: String) -> Currency { all.first { $0.code == code } ?? all[0] }

    /// 1,234,567 dollars reads "$1.23M"; small amounts keep their digits.
    func short(_ dollars: Double) -> String {
        if !dollars.isFinite { return "\u{221E}" }
        let v = dollars * perDollar
        let a = abs(v)
        let sign = v < 0 ? "-" : ""
        // round amounts drop their noughts: "$5M", not "$5.00M"
        func trim(_ value: Double, _ places: Int, _ unit: String) -> String {
            let text = Fmt.fixed(value, places)
            let whole = Fmt.fixed(value, 0)
            return sign + symbol + (Double(text) == Double(whole) ? whole : text) + unit
        }
        if a >= 1e12 { return trim(a / 1e12, 2, "T") }
        if a >= 1e9 { return trim(a / 1e9, 2, "B") }
        if a >= 1e6 { return trim(a / 1e6, a >= 1e8 ? 1 : 2, "M") }
        if a >= 1e4 { return trim(a / 1e3, a >= 1e5 ? 0 : 1, "K") }
        return sign + symbol + Fmt.grouped(Int(a.rounded()))
    }

    /// A ticket price: whole units.
    func fare(_ dollars: Double) -> String { symbol + Fmt.grouped(Int((dollars * perDollar).rounded())) }
}

enum Fmt {
    /// 12345678 reads "12,345,678".
    static func grouped(_ n: Int) -> String {
        let digits = String(abs(n))
        var out = ""
        for (i, ch) in digits.enumerated() {
            if i > 0 && (digits.count - i) % 3 == 0 { out.append(",") }
            out.append(ch)
        }
        return (n < 0 ? "-" : "") + out
    }

    /// 3.14159 with 2 places reads "3.14".
    static func fixed(_ v: Double, _ places: Int) -> String {
        var scale = 1.0
        for _ in 0..<places { scale *= 10 }
        let whole = Int((abs(v) * scale).rounded())
        let head = whole / Int(scale), tail = whole % Int(scale)
        if places == 0 { return (v < 0 ? "-" : "") + "\(head)" }
        var frac = String(tail)
        while frac.count < places { frac = "0" + frac }
        return (v < 0 ? "-" : "") + "\(head).\(frac)"
    }

    /// 0.834 reads "83%".
    static func percent(_ v: Double) -> String { "\(Int((v * 100).rounded()))%" }

    /// 12345 km reads "12,345 km".
    static func km(_ v: Double) -> String { grouped(Int(v.rounded())) + " km" }
}
