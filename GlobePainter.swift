import Foundation

// Works out everything the map shows, as plain points and lines. Nothing here draws: the map screen takes
// the finished picture and puts it on the screen. Kept this way so the geometry can be run and checked.
// The map can be a globe seen from space or a flat map of the whole world.

/// A point on the screen.
struct Pt {
    var x: Double
    var y: Double
}

/// Turns places on the earth into points on the screen, for one position of the map.
struct Projector {
    /// A flat map rather than a globe.
    let flat: Bool
    let f: Vec3, e: Vec3, n: Vec3
    let cx: Double, cy: Double
    /// The globe's radius on the screen.
    let r: Double
    let width: Double, height: Double
    /// Globe: how far round from its centre the screen can see, in radians.
    let reach: Double
    /// Flat map: the place at the middle of the screen, and how many points of screen make one degree.
    let lat0: Double, lon0: Double
    let k: Double

    init(lat: Double, lon: Double, zoom: Double, width: Double, height: Double, flat: Bool = false) {
        self.flat = flat
        self.width = width
        self.height = height
        cx = width / 2
        cy = height / 2
        r = min(width, height) * 0.46 * zoom
        k = max(zoom * height / 180, width / 360)
        let limit = Projector.latLimit(zoom: zoom, width: width, height: height)
        lat0 = flat ? max(-limit, min(limit, lat)) : lat
        lon0 = lon
        f = Geo.unit(lat: lat, lon: lon)
        let l = lon * .pi / 180
        e = Vec3(x: -sin(l), y: cos(l), z: 0)
        n = f.cross(e)
        let corner = sqrt(cx * cx + cy * cy)
        reach = corner >= r ? .pi / 2 : asin(corner / r)
    }

    /// Flat map: how far north or south the middle of the screen may go before the map would leave a gap.
    static func latLimit(zoom: Double, width: Double, height: Double) -> Double {
        let k = max(zoom * height / 180, width / 360)
        return max(0, 90 - height / 2 / k)
    }

    static func wrap(_ degrees: Double) -> Double {
        var d = degrees
        while d > 180 { d -= 360 }
        while d < -180 { d += 360 }
        return d
    }

    func visible(_ p: Vec3) -> Bool { flat || p.dot(f) > 0 }

    func point(_ p: Vec3) -> Pt {
        if flat {
            let g = Geo.latLon(p)
            return Pt(x: cx + Projector.wrap(g.lon - lon0) * k, y: cy - (g.lat - lat0) * k)
        }
        return Pt(x: cx + r * p.dot(e), y: cy - r * p.dot(n))
    }

    /// The place on the earth under a point on the screen, if there is one.
    func place(x: Double, y: Double) -> Vec3? {
        if flat {
            let lat = lat0 - (y - cy) / k
            guard abs(lat) <= 90 else { return nil }
            return Geo.unit(lat: lat, lon: lon0 + (x - cx) / k)
        }
        let u = (x - cx) / r, v = (cy - y) / r
        let d = u * u + v * v
        guard d <= 1 else { return nil }
        return e * u + n * v + f * sqrt(1 - d)
    }

    /// How many degrees the map moves for one point of finger travel.
    var turn: Double { flat ? 1 / k : 180 / .pi / r }

    /// Globe: whether anything of a shape can be on screen.
    func mayShow(_ t: Trace) -> Bool { Geo.angle(t.centre, f) - t.reach < reach + 0.02 }

    func onScreen(_ p: Pt, margin: Double = 12) -> Bool {
        p.x > -margin && p.x < width + margin && p.y > -margin && p.y < height + margin
    }
}

/// The choices that change what the map shows.
struct MapOptions {
    /// Which airline's routes and flights are drawn. Nil is every airline.
    var only: Int?
    /// 0 the biggest airports, 1 big and middling, 2 every airport.
    var size = 1
    var pinAirport: String?
    var pinFlight: Int64?
}

/// Everything on the map at one moment, already placed on the screen.
struct Picture {
    struct Lines {
        var carrier: Int
        var flying: [[Pt]] = []
        var resting: [[Pt]] = []
    }
    struct Dot {
        var at: Pt
        var radius: Double
        /// It is night there, so the airport shows as a light.
        var lit: Bool
    }
    struct Mark {
        var at: Pt
        var carrier: Int
    }
    struct Label {
        var at: Pt
        var text: String
        var strong: Bool
    }
    struct Plane {
        var id: Int64
        var at: Pt
        /// The way it points on the screen, in radians, clockwise from pointing right.
        var heading: Double
        var size: Double
        var carrier: Int
        var picked: Bool
    }

    var flat = false
    var cx = 0.0, cy = 0.0, r = 0.0
    /// Flat map: the top and bottom edges of the world on the screen.
    var top = 0.0, bottom = 0.0
    var land: [[Pt]] = []
    var coast: [[Pt]] = []
    var borders: [[Pt]] = []
    var grid: [[Pt]] = []
    var night: [Pt] = []
    var allNight = false
    /// The line where night meets day.
    var dawn: [[Pt]] = []
    var routes: [Lines] = []
    var dots: [Dot] = []
    var rings: [Mark] = []
    var hubs: [Mark] = []
    var pinned: Pt?
    var labels: [Label] = []
    var planes: [Plane] = []
    var course: [[Pt]] = []
}

enum GlobePainter {
    /// How many airports of the list (biggest first) are worth drawing at this zoom and filter.
    static func airportCount(_ world: World, size: Int, zoom: Double) -> Int {
        let all = world.airports.count
        switch size {
        case 0: return min(all, 170)
        case 1: return min(all, zoom > 3 ? 1100 : 560)
        default: return zoom > 2.2 ? all : min(all, 1400)
        }
    }

    private static func shows(_ c: Carrier, _ options: MapOptions) -> Bool { options.only == nil || options.only == c.id }

    /// Follows a run of places and adds it to the lines. On the globe a new line starts each time the run
    /// comes back from behind; on the flat map the run is drawn again a whole world to the left or right
    /// wherever that copy is on screen.
    private static func trace(_ places: [Vec3], _ pr: Projector, into lines: inout [[Pt]]) {
        if pr.flat {
            var run: [Pt] = []
            run.reserveCapacity(places.count)
            var lon = 0.0, last = 0.0
            var low = Double.infinity, high = -Double.infinity
            for (i, p) in places.enumerated() {
                let g = Geo.latLon(p)
                lon = i == 0 ? pr.lon0 + Projector.wrap(g.lon - pr.lon0) : lon + Projector.wrap(g.lon - last)
                last = g.lon
                let x = pr.cx + (lon - pr.lon0) * pr.k
                low = min(low, x)
                high = max(high, x)
                run.append(Pt(x: x, y: pr.cy - (g.lat - pr.lat0) * pr.k))
            }
            guard run.count > 1 else { return }
            for shift in [-360.0, 0, 360] {
                let dx = shift * pr.k
                if high + dx < 0 || low + dx > pr.width { continue }
                lines.append(dx == 0 ? run : run.map { Pt(x: $0.x + dx, y: $0.y) })
            }
            return
        }
        var run: [Pt] = []
        for p in places {
            if pr.visible(p) { run.append(pr.point(p)) } else {
                if run.count > 1 { lines.append(run) }
                run.removeAll(keepingCapacity: true)
            }
        }
        if run.count > 1 { lines.append(run) }
    }

    /// Flat map: an outline given in degrees, drawn wherever a copy of the world is on screen.
    private static func lay(_ t: Trace, _ pr: Projector, closed: Bool, into lines: inout [[Pt]]) {
        for shift in [-360.0, 0, 360] {
            let left = pr.cx + (t.west - pr.lon0 + shift) * pr.k, right = pr.cx + (t.east - pr.lon0 + shift) * pr.k
            if right < 0 || left > pr.width { continue }
            var run: [Pt] = []
            run.reserveCapacity(t.flat.count + 1)
            for p in t.flat { run.append(Pt(x: pr.cx + (p.x - pr.lon0 + shift) * pr.k, y: pr.cy - (p.y - pr.lat0) * pr.k)) }
            if closed, let first = run.first { run.append(first) }
            if run.count > 1 { lines.append(run) }
        }
    }

    /// The part of a closed outline that faces the eye. Where the outline dips behind the globe, the gap is
    /// closed by following the rim the short way round, which is right for anything smaller than half the world.
    static func clip(_ points: [Vec3], _ pr: Projector) -> [Pt] {
        let n = points.count
        guard n > 2 else { return [] }
        let depth = points.map { $0.dot(pr.f) }
        guard let start = (0..<n).first(where: { depth[$0] <= 0 && depth[($0 + 1) % n] > 0 }) else {
            return depth[0] > 0 ? points.map { pr.point($0) } : []
        }
        var out: [Pt] = []
        out.reserveCapacity(n + 16)
        var leftAt: Double?                       // the angle round the rim where the outline last went behind
        var firstAt = 0.0
        func crossing(_ i: Int, _ j: Int) -> Double {
            let t = depth[i] / (depth[i] - depth[j])
            let c = points[i] + (points[j] - points[i]) * t
            return atan2(c.dot(pr.n), c.dot(pr.e))
        }
        func onRim(_ a: Double) -> Pt { Pt(x: pr.cx + pr.r * cos(a), y: pr.cy - pr.r * sin(a)) }
        func along(_ from: Double, _ to: Double) {
            var turn = to - from
            while turn > .pi { turn -= 2 * .pi }
            while turn < -.pi { turn += 2 * .pi }
            let steps = Int(abs(turn) / 0.05)
            if steps > 1 {
                for s in 1..<steps { out.append(onRim(from + turn * Double(s) / Double(steps))) }
            }
        }
        for k in 0..<n {
            let i = (start + k) % n, j = (i + 1) % n
            if depth[i] <= 0 && depth[j] > 0 {
                let a = crossing(i, j)
                if let left = leftAt { along(left, a) } else { firstAt = a }
                out.append(onRim(a))
            }
            if depth[j] > 0 { out.append(pr.point(points[j])) }
            if depth[i] > 0 && depth[j] <= 0 {
                let a = crossing(i, j)
                out.append(onRim(a))
                leftAt = a
            }
        }
        if let left = leftAt { along(left, firstAt) }
        return out
    }

    /// The shortest path between two places as a run of points, from part-way along if wanted.
    private static func arc(_ a: Vec3, _ b: Vec3, from start: Double = 0) -> [Vec3] {
        let steps = max(2, Int(Geo.angle(a, b) / 0.045))
        return (0...steps).map { Geo.along(a, b, start + (1 - start) * Double($0) / Double(steps)) }
    }

    /// `shapes` false leaves out land, borders and the night shading, for when a satellite picture is underneath.
    static func paint(state: GameState, world: World, map: MapData, sim: Sim, pr: Projector, zoom: Double,
                      options: MapOptions, shapes wanted: Bool = true, code: (Airport) -> String) -> Picture {
        var pic = Picture()
        pic.flat = pr.flat
        pic.cx = pr.cx
        pic.cy = pr.cy
        pic.r = pr.r
        pic.top = pr.cy - (90 - pr.lat0) * pr.k
        pic.bottom = pr.cy + (90 + pr.lat0) * pr.k
        let sun = Geo.sun(at: state.time)

        let shapes = zoom > 2.4 ? map.fine : map.coarse
        if pr.flat {
            if wanted {
                for t in shapes.land {
                    lay(t, pr, closed: true, into: &pic.land)
                }
                pic.coast = pic.land
            }
            for t in shapes.borders { lay(t, pr, closed: false, into: &pic.borders) }
            // lines of latitude and longitude every thirty degrees
            var lon = (((pr.lon0 - pr.cx / pr.k) / 30).rounded(.down)) * 30
            while pr.cx + (lon - pr.lon0) * pr.k <= pr.width {
                let x = pr.cx + (lon - pr.lon0) * pr.k
                pic.grid.append([Pt(x: x, y: max(pic.top, 0)), Pt(x: x, y: min(pic.bottom, pr.height))])
                lon += 30
            }
            for lat in stride(from: -60.0, through: 60.0, by: 30) {
                let y = pr.cy - (lat - pr.lat0) * pr.k
                pic.grid.append([Pt(x: 0, y: y), Pt(x: pr.width, y: y)])
            }
            flatNight(sun, pr, into: &pic, shade: wanted)
        } else {
            // land: each outline is cut off where it goes behind the globe and closed along the rim
            for t in shapes.land where wanted && pr.mayShow(t) {
                let outline = clip(t.points, pr)
                if outline.count > 2 { pic.land.append(outline) }
                trace(t.points + [t.points[0]], pr, into: &pic.coast)
            }
            for t in shapes.borders where pr.mayShow(t) { trace(t.points, pr, into: &pic.borders) }
            for lon in stride(from: -180.0, to: 180.0, by: 30) {
                trace(stride(from: -84.0, through: 84.0, by: 4).map { Geo.unit(lat: $0, lon: lon) }, pr, into: &pic.grid)
            }
            for lat in stride(from: -60.0, through: 60.0, by: 30) {
                trace(stride(from: -180.0, through: 180.0, by: 4).map { Geo.unit(lat: lat, lon: $0) }, pr, into: &pic.grid)
            }
            globeNight(sun, pr, into: &pic, shade: wanted)
        }

        // routes
        let month = Clock.month(state.time)
        for c in state.carriers.reversed() where shows(c, options) {
            var lines = Picture.Lines(carrier: c.id)
            for r in c.routes {
                guard let a = world.airport(r.hub), let b = world.airport(r.dest) else { continue }
                if r.runs(month: month) { trace(arc(a.at, b.at), pr, into: &lines.flying) } else { trace(arc(a.at, b.at), pr, into: &lines.resting) }
            }
            pic.routes.append(lines)
        }

        // airports
        let scale = min(1.7, 0.8 + zoom * 0.14)
        for a in world.airports.prefix(airportCount(world, size: options.size, zoom: zoom)) where pr.visible(a.at) {
            let at = pr.point(a.at)
            guard pr.onScreen(at) else { continue }
            pic.dots.append(Picture.Dot(at: at, radius: (a.market > 2000 ? 2.6 : a.market > 500 ? 2.0 : 1.4) * scale, lit: a.at.dot(sun) < 0))
            if (a.market > 2000 && zoom > 2.0) || (a.market > 500 && zoom > 4.5) || zoom > 9 {
                if pic.labels.count < 70 { pic.labels.append(Picture.Label(at: at, text: code(a), strong: false)) }
            }
        }
        for c in state.carriers.reversed() where shows(c, options) {
            if c.isPlayer {
                for r in c.routes {
                    guard let a = world.airport(r.dest), pr.visible(a.at) else { continue }
                    let at = pr.point(a.at)
                    guard pr.onScreen(at) else { continue }
                    pic.rings.append(Picture.Mark(at: at, carrier: c.id))
                    pic.labels.append(Picture.Label(at: at, text: code(a), strong: true))
                }
            }
            for h in c.hubs {
                guard let a = world.airport(h.code), pr.visible(a.at) else { continue }
                let at = pr.point(a.at)
                guard pr.onScreen(at) else { continue }
                pic.hubs.append(Picture.Mark(at: at, carrier: c.id))
                if c.isPlayer || zoom > 1.5 { pic.labels.append(Picture.Label(at: at, text: code(a), strong: true)) }
            }
        }
        if let pin = options.pinAirport, let a = world.airport(pin), pr.visible(a.at) {
            pic.pinned = pr.point(a.at)
            pic.labels.append(Picture.Label(at: pr.point(a.at), text: code(a), strong: true))
        }
        // one label per airport, the strongest kept, and none printed over another
        var seen = Set<String>()
        var boxes: [(x: Double, y: Double, w: Double)] = []
        var kept: [Picture.Label] = []
        for label in pic.labels.reversed().sorted(by: { $0.strong && !$1.strong }) where seen.insert(label.text).inserted {
            let w = Double(label.text.count) * (label.strong ? 7.2 : 5.8) + 10
            if boxes.contains(where: { abs($0.y - label.at.y) < 14 && label.at.x < $0.x + $0.w && $0.x < label.at.x + w }) { continue }
            boxes.append((label.at.x, label.at.y, w))
            kept.append(label)
        }
        pic.labels = kept

        // flights in the air
        for leg in sim.airborne(state, at: state.time) {
            let c = state.carriers[leg.carrier]
            let picked = leg.id == options.pinFlight
            guard shows(c, options) || picked, let p = sim.position(leg, state, at: state.time), pr.visible(p.at) else { continue }
            let at = pr.point(p.at)
            guard pr.onScreen(at) else { continue }
            let ahead = pr.point(Geo.along(p.from.at, p.to.at, min(1, p.done + 0.01)))
            var heading = atan2(ahead.y - at.y, ahead.x - at.x)
            if abs(ahead.x - at.x) > pr.width / 2 { heading = atan2(ahead.y - at.y, at.x - ahead.x) }       // flat map: the next point wrapped round
            pic.planes.append(Picture.Plane(id: leg.id, at: at, heading: heading,
                                            size: picked ? 1.5 : min(1.25, 0.5 + zoom * 0.16) * (c.isPlayer ? 1 : 0.82), carrier: c.id, picked: picked))
            if picked { trace(arc(p.from.at, p.to.at, from: p.done), pr, into: &pic.course) }
        }
        return pic
    }

    /// Globe: the half of the world where it is night, as one outline: along the day-night line where it
    /// faces the eye, then back round the dark side of the rim.
    private static func globeNight(_ sun: Vec3, _ pr: Projector, into pic: inout Picture, shade: Bool) {
        let side = pr.f.cross(sun)
        if side.length < 1e-6 {
            pic.allNight = shade && pr.f.dot(sun) < 0
            return
        }
        let edge = side.unit
        let facing = (pr.f - sun * pr.f.dot(sun)).unit             // the point on the day-night line nearest the eye
        let dark = (sun * -1 + pr.f * sun.dot(pr.f)).unit          // the point on the rim deepest into the night
        let steps = 48
        var line: [Pt] = []
        for i in 0...steps {
            let t = Double(i) / Double(steps) * .pi
            line.append(pr.point(edge * cos(t) + facing * sin(t)))
        }
        pic.dawn = [line]
        guard shade else { return }
        pic.night = line
        for i in 0...steps {
            let t = Double(i) / Double(steps) * .pi
            pic.night.append(pr.point(edge * -cos(t) + dark * sin(t)))
        }
    }

    /// Flat map: the day-night line is a wave across the map; night is the side away from the sun's latitude.
    private static func flatNight(_ sun: Vec3, _ pr: Projector, into pic: inout Picture, shade: Bool) {
        let s = Geo.latLon(sun)
        var tilt = s.lat * .pi / 180
        if abs(tilt) < 0.004 { tilt = tilt < 0 ? -0.004 : 0.004 }
        var line: [Pt] = []
        var x = -8.0
        while x <= pr.width + 8 {
            let lon = pr.lon0 + (x - pr.cx) / pr.k
            let lat = atan(-cos((lon - s.lon) * .pi / 180) / tan(tilt)) * 180 / .pi
            line.append(Pt(x: x, y: pr.cy - (lat - pr.lat0) * pr.k))
            x += 6
        }
        pic.dawn = [line]
        guard shade, let first = line.first, let last = line.last else { return }
        let far = tilt > 0 ? pic.bottom : pic.top                  // night lies south of the line in the northern summer
        pic.night = line + [Pt(x: last.x, y: far), Pt(x: first.x, y: far)]
    }

    /// What is under a tap: the nearest flight if one is close, otherwise the nearest airport.
    static func pick(x: Double, y: Double, state: GameState, world: World, sim: Sim, pr: Projector, zoom: Double,
                     options: MapOptions) -> (airport: String?, flight: Int64?) {
        var best = Double.infinity
        var flight: Int64?
        for leg in sim.airborne(state, at: state.time) where shows(state.carriers[leg.carrier], options) {
            guard let p = sim.position(leg, state, at: state.time), pr.visible(p.at) else { continue }
            let at = pr.point(p.at)
            let d = hypot(at.x - x, at.y - y)
            if d < 22 && d < best {
                best = d
                flight = leg.id
            }
        }
        if flight != nil { return (nil, flight) }

        var airport: String?
        func offer(_ a: Airport, within: Double) {
            guard pr.visible(a.at) else { return }
            let at = pr.point(a.at)
            let d = hypot(at.x - x, at.y - y)
            if d < within && d < best {
                best = d
                airport = a.iata
            }
        }
        for a in world.airports.prefix(airportCount(world, size: options.size, zoom: zoom)) { offer(a, within: 20) }
        for c in state.carriers where shows(c, options) {
            for h in c.hubs { if let a = world.airport(h.code) { offer(a, within: 24) } }
            for r in c.routes { if let a = world.airport(r.dest) { offer(a, within: 24) } }
        }
        return (airport, nil)
    }
}
