// The door between the web page and the game. The page is HTML and JavaScript; everything that decides what
// happens in the game (the rules, the map's geometry, the satellite picture, the aircraft drawing) is the same
// Swift the iPhone app runs, built for the browser. This file only passes things in and out.
import Foundation

typealias J = [String: Any]

enum Web {
    static var world: World!
    static var map: MapData!
    static var sim: Sim!
    static var state: GameState?
    static var day: EarthTexture?
    static var night: EarthTexture?
    static var currency = Currency.all[0]
    static var longCodes = false
    static var lineHex = ""
    static var pinAirport: String?
    static var pinFlight: Int64?
    static var ideaKey = ""
    static var ideaList: [Idea] = []
    static var svgCount = 0

    // what goes back to the page
    static var out: UnsafeMutablePointer<UInt8>?
    static var outRoom = 0
    static var outCount = 0
    static var floats: [Float] = []
    static var floatStore: UnsafeMutablePointer<Float>?
    static var floatRoom = 0
    static var pixels: UnsafeMutablePointer<UInt8>?
    static var pixelRoom = 0
    static var satKey = ""
    static var satW = 0
    static var satH = 0

    static func send(_ bytes: [UInt8]) -> Int32 {
        if bytes.count + 1 > outRoom {
            free(out)
            outRoom = bytes.count + 4096
            out = malloc(outRoom)?.assumingMemoryBound(to: UInt8.self)
        }
        bytes.withUnsafeBufferPointer { b in
            if let base = b.baseAddress, let out { out.update(from: base, count: bytes.count) }
        }
        outCount = bytes.count
        return Int32(bytes.count)
    }

    static func send(_ text: String) -> Int32 { send(Array(text.utf8)) }

    static func sendFloats() -> Int32 {
        if floats.count + 1 > floatRoom {
            free(floatStore)
            floatRoom = floats.count + 8192
            floatStore = malloc(floatRoom * MemoryLayout<Float>.stride)?.assumingMemoryBound(to: Float.self)
        }
        floats.withUnsafeBufferPointer { b in
            if let base = b.baseAddress, let floatStore { floatStore.update(from: base, count: floats.count) }
        }
        return Int32(floats.count)
    }
}

// MARK: memory the page can write into

@_cdecl("rd_alloc") public func rd_alloc(_ n: Int32) -> UnsafeMutableRawPointer? { malloc(Int(max(n, 1))) }
@_cdecl("rd_free") public func rd_free(_ p: UnsafeMutableRawPointer?) { free(p) }
@_cdecl("rd_out") public func rd_out() -> UnsafeMutablePointer<UInt8>? { Web.out }
@_cdecl("rd_out_len") public func rd_out_len() -> Int32 { Int32(Web.outCount) }
@_cdecl("rd_floats") public func rd_floats() -> UnsafeMutablePointer<Float>? { Web.floatStore }
@_cdecl("rd_sat_ptr") public func rd_sat_ptr() -> UnsafeMutablePointer<UInt8>? { Web.pixels }
@_cdecl("rd_sat_w") public func rd_sat_w() -> Int32 { Int32(Web.satW) }
@_cdecl("rd_sat_h") public func rd_sat_h() -> Int32 { Int32(Web.satH) }

// MARK: the data files

/// Hands over the airports and the two files of land shapes. Returns how many airports were read.
@_cdecl("rd_boot")
public func rd_boot(_ a: UnsafePointer<UInt8>?, _ an: Int32, _ c: UnsafePointer<UInt8>?, _ cn: Int32, _ f: UnsafePointer<UInt8>?, _ fn: Int32) -> Int32 {
    guard let a, let c, let f else { return 0 }
    Web.world = World(json: Data(bytes: a, count: Int(an)))
    Web.sim = Sim(world: Web.world)
    Web.map = MapData(coarse: Data(bytes: c, count: Int(cn)), fine: Data(bytes: f, count: Int(fn)))
    return Int32(Web.world.airports.count)
}

/// Hands over one of the two pictures of the whole world, as four bytes a dot. 0 is day, 1 is night.
@_cdecl("rd_texture")
public func rd_texture(_ which: Int32, _ p: UnsafePointer<UInt8>?, _ w: Int32, _ h: Int32) {
    guard let p, w > 0, h > 0 else { return }
    let t = EarthTexture(width: Int(w), height: Int(h), rgba: Array(UnsafeBufferPointer(start: p, count: Int(w) * Int(h) * 4)))
    if which == 0 { Web.day = t } else { Web.night = t }
    Web.satKey = ""
}

// MARK: the satellite picture

/// Paints the satellite layer for one position of the map. Returns 1 when a new picture was made, 0 when the
/// last one still stands, and -1 when it can't be done yet.
@_cdecl("rd_sat")
public func rd_sat(_ lat: Double, _ lon: Double, _ zoom: Double, _ w: Double, _ h: Double, _ flat: Int32, _ scale: Double, _ time: Double) -> Int32 {
    guard let day = Web.day, w > 4, h > 4 else { return -1 }
    let sun = Geo.sun(at: time)
    let at = Geo.latLon(sun)
    // the sun is taken as standing still until it has moved half a degree
    let key = "\(flat) \(Int(lat * 200)) \(Int(lon * 200)) \(Int(zoom * 500)) \(Int(w)) \(Int(h)) \(scale) \(Int(at.lat * 2)) \(Int(at.lon * 2))"
    if key == Web.satKey { return 0 }
    let pw = Int(w * scale), ph = Int(h * scale)
    guard pw > 0, ph > 0 else { return -1 }
    let need = pw * ph * 4
    if need > Web.pixelRoom {
        free(Web.pixels)
        Web.pixelRoom = need
        Web.pixels = malloc(need)?.assumingMemoryBound(to: UInt8.self)
    }
    guard let px = Web.pixels else { return -1 }
    memset(px, 0, need)
    let pr = Projector(lat: lat, lon: lon, zoom: zoom, width: w, height: h, flat: flat != 0)
    EarthRaster.paint(day: day, night: Web.night, sun: sun, pr: pr, scale: scale, pixels: px, width: pw, height: ph, rows: 0..<ph)
    // the browser wants colours without the see-through multiplied in
    var i = 3
    while i < need {
        let alpha = Int(px[i])
        if alpha > 0 && alpha < 255 {
            px[i - 3] = UInt8(min(255, Int(px[i - 3]) * 255 / alpha))
            px[i - 2] = UInt8(min(255, Int(px[i - 2]) * 255 / alpha))
            px[i - 1] = UInt8(min(255, Int(px[i - 1]) * 255 / alpha))
        }
        i += 4
    }
    Web.satW = pw
    Web.satH = ph
    Web.satKey = key
    return 1
}

// MARK: the map, as numbers

private func put(_ lines: [[Pt]]) {
    Web.floats.append(Float(lines.count))
    for line in lines { put(line) }
}

private func put(_ line: [Pt]) {
    Web.floats.append(Float(line.count))
    for p in line {
        Web.floats.append(Float(p.x))
        Web.floats.append(Float(p.y))
    }
}

/// Writes a finished map picture as a run of numbers, in the order the page reads them back. The names on
/// the map go out as text, one to a line.
private func write(_ pic: Picture) -> Int32 {
    Web.floats.removeAll(keepingCapacity: true)
    Web.floats.append(pic.flat ? 1 : 0)
    Web.floats.append(Float(pic.cx))
    Web.floats.append(Float(pic.cy))
    Web.floats.append(Float(pic.r))
    Web.floats.append(Float(pic.top))
    Web.floats.append(Float(pic.bottom))
    Web.floats.append(pic.allNight ? 1 : 0)
    put(pic.land)
    put(pic.coast)
    put(pic.borders)
    put(pic.grid)
    put(pic.night)
    put(pic.dawn)
    Web.floats.append(Float(pic.routes.count))
    for lines in pic.routes {
        Web.floats.append(Float(lines.carrier))
        put(lines.flying)
        put(lines.resting)
    }
    Web.floats.append(Float(pic.dots.count))
    for d in pic.dots {
        Web.floats.append(Float(d.at.x))
        Web.floats.append(Float(d.at.y))
        Web.floats.append(Float(d.radius))
        Web.floats.append(d.lit ? 1 : 0)
    }
    Web.floats.append(Float(pic.rings.count))
    for m in pic.rings {
        Web.floats.append(Float(m.at.x))
        Web.floats.append(Float(m.at.y))
        Web.floats.append(Float(m.carrier))
    }
    Web.floats.append(Float(pic.hubs.count))
    for m in pic.hubs {
        Web.floats.append(Float(m.at.x))
        Web.floats.append(Float(m.at.y))
        Web.floats.append(Float(m.carrier))
    }
    if let pin = pic.pinned {
        Web.floats.append(1)
        Web.floats.append(Float(pin.x))
        Web.floats.append(Float(pin.y))
    } else {
        Web.floats.append(0)
        Web.floats.append(0)
        Web.floats.append(0)
    }
    Web.floats.append(Float(pic.labels.count))
    var names: [String] = []
    for l in pic.labels {
        Web.floats.append(Float(l.at.x))
        Web.floats.append(Float(l.at.y))
        Web.floats.append(l.strong ? 1 : 0)
        names.append(l.text)
    }
    Web.floats.append(Float(pic.planes.count))
    for p in pic.planes {
        Web.floats.append(Float(p.at.x))
        Web.floats.append(Float(p.at.y))
        Web.floats.append(Float(p.heading))
        Web.floats.append(Float(p.size))
        Web.floats.append(Float(p.carrier))
        Web.floats.append(p.picked ? 1 : 0)
    }
    put(pic.course)
    _ = Web.send(names.joined(separator: "\n"))
    return Web.sendFloats()
}

private func options(_ only: Int32, _ size: Int32) -> MapOptions {
    var o = MapOptions(only: only < 0 ? nil : Int(only), size: Int(size))
    o.pinAirport = Web.pinAirport
    o.pinFlight = Web.pinFlight
    return o
}

/// The game's map for one position: routes, airports, flights, the edge of night. `shapes` is 0 when the
/// satellite picture is underneath and the land need not be drawn. Returns how many numbers were written.
@_cdecl("rd_map")
public func rd_map(_ lat: Double, _ lon: Double, _ zoom: Double, _ w: Double, _ h: Double, _ flat: Int32, _ only: Int32, _ size: Int32, _ shapes: Int32) -> Int32 {
    guard let state = Web.state, w > 4, h > 4 else { return 0 }
    let pr = Projector(lat: lat, lon: lon, zoom: zoom, width: w, height: h, flat: flat != 0)
    let pic = GlobePainter.paint(state: state, world: Web.world, map: Web.map, sim: Web.sim, pr: pr, zoom: zoom,
                                 options: options(only, size), shapes: shapes != 0, code: { code($0) })
    return write(pic)
}

/// The globe on the start screen: land only, nothing flying.
@_cdecl("rd_hero")
public func rd_hero(_ lat: Double, _ lon: Double, _ zoom: Double, _ w: Double, _ h: Double, _ shapes: Int32) -> Int32 {
    guard Web.map != nil, w > 4, h > 4 else { return 0 }
    let pr = Projector(lat: lat, lon: lon, zoom: zoom, width: w, height: h)
    var pic = Picture()
    pic.cx = pr.cx
    pic.cy = pr.cy
    pic.r = pr.r
    if shapes != 0 {
        for t in Web.map.coarse.land where pr.mayShow(t) {
            let outline = GlobePainter.clip(t.points, pr)
            if outline.count > 2 { pic.land.append(outline) }
        }
    }
    return write(pic)
}

/// Where the sun stands, for turning the start screen's globe: longitude in degrees.
@_cdecl("rd_sun_lon")
public func rd_sun_lon(_ time: Double) -> Double { Geo.latLon(Geo.sun(at: time)).lon }

/// A tap on the map. Picks out the airport or flight under it, or nothing. 0 nothing, 1 an airport, 2 a flight.
@_cdecl("rd_pick")
public func rd_pick(_ x: Double, _ y: Double, _ lat: Double, _ lon: Double, _ zoom: Double, _ w: Double, _ h: Double, _ flat: Int32, _ only: Int32, _ size: Int32) -> Int32 {
    guard let state = Web.state else { return 0 }
    let pr = Projector(lat: lat, lon: lon, zoom: zoom, width: w, height: h, flat: flat != 0)
    let found = GlobePainter.pick(x: x, y: y, state: state, world: Web.world, sim: Web.sim, pr: pr, zoom: zoom, options: options(only, size))
    Web.pinAirport = nil
    Web.pinFlight = nil
    if let flight = found.flight {
        Web.pinFlight = flight
        return 2
    }
    if let airport = found.airport {
        Web.pinAirport = airport
        return 1
    }
    return 0
}

/// How far a finger has to move to turn the map: degrees for one point of travel, and the flat map's limits.
@_cdecl("rd_turn")
public func rd_turn(_ lat: Double, _ lon: Double, _ zoom: Double, _ w: Double, _ h: Double, _ flat: Int32, _ what: Int32) -> Double {
    let pr = Projector(lat: lat, lon: lon, zoom: zoom, width: w, height: h, flat: flat != 0)
    switch what {
    case 0: return pr.turn
    case 1: return pr.flat ? pr.lat0 : lat
    default: return pr.flat ? Projector.latLimit(zoom: zoom, width: w, height: h) : 85
    }
}

// MARK: saved games

/// The whole game as text, for the page to keep.
@_cdecl("rd_dump")
public func rd_dump() -> Int32 {
    guard let s = Web.state, let data = try? JSONEncoder().encode(s) else { return 0 }
    return Web.send([UInt8](data))
}

/// Opens a game from text the page kept. Returns 1 when it could be read.
@_cdecl("rd_load")
public func rd_load(_ p: UnsafePointer<UInt8>?, _ n: Int32) -> Int32 {
    guard let p, n > 0, let s = try? JSONDecoder().decode(GameState.self, from: Data(bytes: p, count: Int(n))), !s.carriers.isEmpty else { return 0 }
    Web.state = s
    Web.pinAirport = nil
    Web.pinFlight = nil
    Web.ideaKey = ""
    return 1
}

// MARK: everything else goes through here, as JSON in and JSON out

@_cdecl("rd_call")
public func rd_call(_ p: UnsafePointer<UInt8>?, _ n: Int32) -> Int32 {
    guard let p, n > 0, let asked = (try? JSONSerialization.jsonObject(with: Data(bytes: p, count: Int(n)))) as? J else {
        return Web.send("{\"error\":\"not understood\"}")
    }
    let reply = answer(asked)
    guard let data = try? JSONSerialization.data(withJSONObject: reply) else { return Web.send("{\"error\":\"no answer\"}") }
    return Web.send([UInt8](data))
}
