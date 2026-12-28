import SwiftUI

/// The map: a globe or a flat map, as a satellite picture or drawn plain, with airports, every airline's
/// routes and the flights in the air. Drag to move it, pinch to zoom, tap an airport or a flight to pick it.
struct GlobeView: View {
    @EnvironmentObject var game: Game
    @EnvironmentObject var chart: Chart
    @State private var grabbed: (lat: Double, lon: Double)?
    @State private var pinched: Double?

    var body: some View {
        GeometryReader { geo in
            Canvas { context, size in
                guard let state = game.state else { return }
                let pr = Projector(lat: chart.lat, lon: chart.lon, zoom: chart.zoom, width: Double(size.width), height: Double(size.height), flat: chart.flat)
                var sat: CGImage?
                if chart.sat && game.earthReady {
                    // rough while the map is moving, sharp once it is still
                    let moving = grabbed != nil || pinched != nil || chart.follow || game.speed >= 600
                    sat = game.earth.picture(lat: chart.lat, lon: chart.lon, zoom: chart.zoom, flat: chart.flat, size: size,
                                             scale: moving ? 1 : 2, time: state.time)
                }
                let picture = GlobePainter.paint(state: state, world: game.world, map: game.map, sim: game.sim, pr: pr, zoom: chart.zoom,
                                                 options: options, shapes: sat == nil, code: { game.code($0) })
                MapDrawing.draw(picture, sat: sat, size: size, colours: colours(state), player: state.player.id, in: &context)
            }
            .background(Ink.deep)
            .contentShape(Rectangle())
            .gesture(drag(size: geo.size))
            .simultaneousGesture(pinch)
            .simultaneousGesture(SpatialTapGesture().onEnded { tap in pick(at: tap.location, size: geo.size) })
            .accessibilityLabel("Map showing routes and flights")
        }
    }

    private var options: MapOptions {
        var o = MapOptions(only: chart.only, size: chart.size)
        switch chart.pin {
        case .airport(let code): o.pinAirport = code
        case .flight(let id): o.pinFlight = id
        case nil: break
        }
        return o
    }

    private func colours(_ state: GameState) -> [Int: Color] {
        var out: [Int: Color] = [:]
        for c in state.carriers { out[c.id] = game.colour(c) }
        return out
    }

    // MARK: moving and zooming

    private func drag(size: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 4)
            .onChanged { value in
                let pr = Projector(lat: chart.lat, lon: chart.lon, zoom: chart.zoom, width: Double(size.width), height: Double(size.height), flat: chart.flat)
                if grabbed == nil { grabbed = (pr.flat ? pr.lat0 : chart.lat, chart.lon) }
                guard let from = grabbed else { return }
                chart.follow = false
                let limit = pr.flat ? Projector.latLimit(zoom: chart.zoom, width: Double(size.width), height: Double(size.height)) : 85
                chart.lat = max(-limit, min(limit, from.lat + Double(value.translation.height) * pr.turn))
                let squeeze = pr.flat ? 1 : max(0.35, cos(chart.lat * .pi / 180))
                chart.lon = Projector.wrap(from.lon - Double(value.translation.width) * pr.turn / squeeze)
            }
            .onEnded { _ in grabbed = nil }
    }

    private var pinch: some Gesture {
        MagnifyGesture()
            .onChanged { value in
                if pinched == nil { pinched = chart.zoom }
                chart.zoom = max(0.8, min(16, (pinched ?? 1) * Double(value.magnification)))
            }
            .onEnded { _ in pinched = nil }
    }

    private func pick(at point: CGPoint, size: CGSize) {
        guard let state = game.state else { return }
        let pr = Projector(lat: chart.lat, lon: chart.lon, zoom: chart.zoom, width: Double(size.width), height: Double(size.height), flat: chart.flat)
        let found = GlobePainter.pick(x: Double(point.x), y: Double(point.y), state: state, world: game.world, sim: game.sim, pr: pr,
                                      zoom: chart.zoom, options: options)
        chart.follow = false
        if let flight = found.flight { chart.pin = .flight(flight) } else if let airport = found.airport { chart.pin = .airport(airport) } else { chart.pin = nil }
    }
}

/// Puts a finished map picture on the screen. Shared by the game's map and the globe on the start screen.
enum MapDrawing {
    private static func path(_ lines: [[Pt]], closed: Bool = false) -> Path {
        var p = Path()
        for line in lines where line.count > 1 {
            p.move(to: CGPoint(x: line[0].x, y: line[0].y))
            for q in line.dropFirst() { p.addLine(to: CGPoint(x: q.x, y: q.y)) }
            if closed { p.closeSubpath() }
        }
        return p
    }

    private static func circle(_ at: Pt, _ radius: Double) -> CGRect {
        CGRect(x: at.x - radius, y: at.y - radius, width: radius * 2, height: radius * 2)
    }

    /// The mark for a flight: a small aeroplane seen from above, pointing right until it is turned.
    static let plane: Path = {
        var p = Path()
        p.move(to: CGPoint(x: 9, y: 0))
        p.addCurve(to: CGPoint(x: 6, y: 1.3), control1: CGPoint(x: 9, y: 0.9), control2: CGPoint(x: 7.5, y: 1.3))
        for (x, y) in [(1.8, 1.3), (-3.2, 7.6), (-5.0, 7.6), (-2.6, 1.3), (-6.2, 1.2), (-8.0, 3.6), (-9.2, 3.6), (-8.3, 0.0),
                       (-9.2, -3.6), (-8.0, -3.6), (-6.2, -1.2), (-2.6, -1.3), (-5.0, -7.6), (-3.2, -7.6), (1.8, -1.3), (6.0, -1.3)] {
            p.addLine(to: CGPoint(x: x, y: y))
        }
        p.addCurve(to: CGPoint(x: 9, y: 0), control1: CGPoint(x: 7.5, y: -1.3), control2: CGPoint(x: 9, y: -0.9))
        p.closeSubpath()
        return p
    }()

    static func draw(_ pic: Picture, sat: CGImage?, size: CGSize, colours: [Int: Color], player: Int, in context: inout GraphicsContext) {
        let disc = Path(ellipseIn: circle(Pt(x: pic.cx, y: pic.cy), pic.r))
        let whole = CGRect(origin: .zero, size: size)

        if !pic.flat {
            // a scatter of stars that never moves, then the glow of the air round the globe
            var stars = Path()
            for i in 0..<140 {
                let x = Dice.roll(i, 11) * Double(size.width), y = Dice.roll(i, 12) * Double(size.height)
                if hypot(x - pic.cx, y - pic.cy) < pic.r { continue }
                let r = 0.4 + Dice.roll(i, 13) * 0.7
                stars.addEllipse(in: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
            }
            context.fill(stars, with: .color(Color.white.opacity(0.45)))
            let halo = Gradient(stops: [.init(color: Ink.air.opacity(0), location: 0), .init(color: Ink.air.opacity(0), location: 0.90),
                                        .init(color: Ink.air.opacity(0.45), location: 0.926), .init(color: Ink.air.opacity(0), location: 1)])
            context.fill(Path(ellipseIn: circle(Pt(x: pic.cx, y: pic.cy), pic.r * 1.08)),
                         with: .radialGradient(halo, center: CGPoint(x: pic.cx, y: pic.cy), startRadius: 0, endRadius: pic.r * 1.08))
        }

        if let sat {
            context.draw(Image(decorative: sat, scale: 1), in: whole)
        } else {
            if pic.flat {
                context.fill(Path(CGRect(x: 0, y: pic.top, width: size.width, height: pic.bottom - pic.top)), with: .color(Ink.seaFlat))
            } else {
                context.fill(disc, with: .radialGradient(Gradient(colors: [Ink.seaMid, Ink.seaRim]),
                                                         center: CGPoint(x: pic.cx - pic.r * 0.16, y: pic.cy - pic.r * 0.24), startRadius: 0, endRadius: pic.r * 1.5))
            }
            context.fill(path(pic.land, closed: true), with: .color(Ink.land))
            context.stroke(path(pic.coast), with: .color(Ink.coast.opacity(0.55)), lineWidth: 0.7)
        }
        context.stroke(path(pic.borders), with: .color(Color.white.opacity(sat == nil ? 0.16 : 0.26)), style: StrokeStyle(lineWidth: 0.6, dash: [3, 2]))
        context.stroke(path(pic.grid), with: .color(Color.white.opacity(0.06)), lineWidth: 0.6)
        if sat == nil {
            let shade = GraphicsContext.Shading.color(Color(hex: "02060C").opacity(0.46))
            if pic.allNight { context.fill(disc, with: shade) } else if !pic.night.isEmpty { context.fill(path([pic.night], closed: true), with: shade) }
            // first light: a warm line where night meets day
            context.stroke(path(pic.dawn), with: .color(Ink.dawn.opacity(0.14)), lineWidth: 8)
            context.stroke(path(pic.dawn), with: .color(Ink.dawn.opacity(0.6)), lineWidth: 1.4)
        }
        if !pic.flat { context.stroke(disc, with: .color(Color.white.opacity(0.22)), lineWidth: 1) }

        for lines in pic.routes {
            let colour = colours[lines.carrier] ?? Ink.sky
            let mine = lines.carrier == player
            let flying = path(lines.flying)
            if mine { context.stroke(flying, with: .color(colour.opacity(0.16)), style: StrokeStyle(lineWidth: 5, lineCap: .round)) }
            context.stroke(flying, with: .color(colour.opacity(mine ? 0.95 : 0.5)), lineWidth: mine ? 1.6 : 0.9)
            context.stroke(path(lines.resting), with: .color(colour.opacity(0.5)), style: StrokeStyle(lineWidth: 1, dash: [2, 4]))
        }

        // airports: lights where it is night, pale dots by day
        var glow = Path(), lit = Path(), pale = Path()
        for d in pic.dots {
            if d.lit {
                glow.addEllipse(in: circle(d.at, d.radius * 1.9))
                lit.addEllipse(in: circle(d.at, d.radius * 0.72))
            } else {
                pale.addEllipse(in: circle(d.at, d.radius * 0.72))
            }
        }
        context.fill(glow, with: .color(Ink.lights.opacity(0.13)))
        context.fill(lit, with: .color(Ink.lights.opacity(0.95)))
        context.fill(pale, with: .color(Color.white.opacity(0.66)))
        for ring in pic.rings {
            let shape = Path(ellipseIn: circle(ring.at, 3.6))
            context.fill(shape, with: .color(Ink.deep))
            context.stroke(shape, with: .color(colours[ring.carrier] ?? Ink.sky), lineWidth: 1.8)
        }
        for hub in pic.hubs {
            let mine = hub.carrier == player
            let shape = Path(ellipseIn: circle(hub.at, mine ? 5.5 : 3.6))
            context.fill(shape, with: .color(colours[hub.carrier] ?? Ink.sky))
            context.stroke(shape, with: .color(mine ? Color.white : Ink.deep), lineWidth: mine ? 2 : 1)
        }
        if let pin = pic.pinned {
            context.stroke(Path(ellipseIn: circle(pin, 11)), with: .color(Ink.dawn), lineWidth: 2)
        }
        for label in pic.labels where !label.strong {
            context.draw(Text(label.text).font(.code(12)).foregroundColor(Color(hex: "C6D2E1").opacity(0.85)),
                         at: CGPoint(x: label.at.x + 6, y: label.at.y - 8), anchor: .leading)
        }

        context.stroke(path(pic.course), with: .color(Ink.dawn), style: StrokeStyle(lineWidth: 2, dash: [5, 4]))
        for p in pic.planes {
            let scale = CGFloat(p.size * 0.78)
            let placed = plane.applying(CGAffineTransform(translationX: p.at.x, y: p.at.y).rotated(by: CGFloat(p.heading)).scaledBy(x: scale, y: scale))
            if p.picked { context.stroke(Path(ellipseIn: circle(p.at, 15)), with: .color(Ink.dawn), lineWidth: 2) }
            context.fill(placed, with: .color(p.picked ? Ink.dawn : colours[p.carrier] ?? Ink.sky))
            context.stroke(placed, with: .color(Ink.deep), lineWidth: 0.9)
        }

        // the names of the airline's own airports go on last, each on a dark slip so it can be read
        for label in pic.labels where label.strong {
            let text = context.resolve(Text(label.text).font(.code(14)).foregroundColor(Color.white))
            let measured = text.measure(in: CGSize(width: 120, height: 30))
            let plate = CGRect(x: label.at.x + 7, y: label.at.y - 9 - measured.height / 2, width: measured.width + 9, height: measured.height + 2)
            context.fill(Path(roundedRect: plate, cornerRadius: 4), with: .color(Ink.deep.opacity(0.72)))
            context.draw(text, at: CGPoint(x: label.at.x + 11.5, y: label.at.y - 8), anchor: .leading)
        }
    }
}

/// The world as it is at this very moment, for the start screen: the real line between night and day,
/// with nothing flying yet.
struct HeroGlobe: View {
    @EnvironmentObject var game: Game

    var body: some View {
        TimelineView(.periodic(from: Date(), by: 60)) { moment in
            Canvas { context, size in
                let now = moment.date.timeIntervalSince1970
                let sun = Geo.latLon(Geo.sun(at: now))
                // turned so that the edge of night runs down the middle
                let lon = Projector.wrap(sun.lon - 78)
                let pr = Projector(lat: 24, lon: lon, zoom: 1.5, width: Double(size.width), height: Double(size.height))
                var sat: CGImage?
                if game.earthReady {
                    sat = game.earth.picture(lat: 24, lon: lon, zoom: 1.5, flat: false, size: size, scale: 2, time: now)
                }
                var picture = Picture()
                picture.cx = pr.cx
                picture.cy = pr.cy
                picture.r = pr.r
                if sat == nil {
                    for t in game.map.coarse.land where pr.mayShow(t) {
                        let outline = GlobePainter.clip(t.points, pr)
                        if outline.count > 2 { picture.land.append(outline) }
                    }
                }
                MapDrawing.draw(picture, sat: sat, size: size, colours: [:], player: 0, in: &context)
            }
        }
        .accessibilityHidden(true)
    }
}
