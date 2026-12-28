import Foundation

/// One airport. The list comes from OurAirports; "market" says how many flyers it has in reach.
struct Airport {
    let index: Int
    let iata: String
    let icao: String
    let name: String
    let city: String
    let country: String
    let lat: Double
    let lon: Double
    /// Thousands of people in reach, scaled by how much that country flies. The game's measure of an airport's size.
    let market: Double
    let big: Bool
    let at: Vec3

    /// The country's flag as an emoji, made from its two-letter code.
    var flag: String {
        var out = ""
        for u in country.uppercased().unicodeScalars {
            guard u.value >= 65, u.value <= 90, let f = Unicode.Scalar(127_397 + u.value) else { return "" }
            out.unicodeScalars.append(f)
        }
        return out
    }
}

/// Every airport in the game.
final class World: @unchecked Sendable {
    let airports: [Airport]
    private let byCode: [String: Int]

    private struct Raw: Decodable {
        let i: String, c: String, n: String, t: String, k: String
        let a: Double, o: Double, b: Int, p: Double
    }

    /// Reads the airports file that ships inside the app. The list is already sorted, biggest market first.
    init(json: Data) {
        let raw = (try? JSONDecoder().decode([Raw].self, from: json)) ?? []
        var list: [Airport] = []
        var codes: [String: Int] = [:]
        list.reserveCapacity(raw.count)
        for r in raw where codes[r.i] == nil {
            codes[r.i] = list.count
            if !r.c.isEmpty && codes[r.c] == nil { codes[r.c] = list.count }
            list.append(Airport(index: list.count, iata: r.i, icao: r.c, name: r.n, city: r.t, country: r.k,
                                lat: r.a, lon: r.o, market: r.p, big: r.b == 1, at: Geo.unit(lat: r.a, lon: r.o)))
        }
        airports = list
        byCode = codes
    }

    /// Finds an airport by its three-letter or four-letter code.
    func airport(_ code: String) -> Airport? {
        guard let i = byCode[code.uppercased()] else { return nil }
        return airports[i]
    }

    func km(_ a: String, _ b: String) -> Double {
        guard let x = airport(a), let y = airport(b) else { return 0 }
        return Geo.km(x.at, y.at)
    }

    /// Airports whose code, city or name matches some typed letters, biggest first, exact codes at the top.
    func search(_ text: String, limit: Int = 40) -> [Airport] {
        let q = text.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return Array(airports.prefix(limit)) }
        var exact: [Airport] = [], starts: [Airport] = [], inside: [Airport] = []
        for a in airports {
            let iata = a.iata.lowercased(), icao = a.icao.lowercased(), city = a.city.lowercased()
            if iata == q || icao == q { exact.append(a) }
            else if city.hasPrefix(q) || iata.hasPrefix(q) { starts.append(a) }
            else if city.contains(q) || a.name.lowercased().contains(q) { inside.append(a) }
            if exact.count + starts.count >= limit { break }
        }
        return Array((exact + starts + inside).prefix(limit))
    }
}
