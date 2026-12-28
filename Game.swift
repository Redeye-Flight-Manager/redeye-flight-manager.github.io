import SwiftUI
import UIKit

/// What the start screen shows for each saved airline.
struct SaveInfo: Identifiable {
    let id: String
    let identity: Identity
    let mode: Mode
    let routes: Int
    let hubs: Int
    let cash: Double
    let time: Double
    let savedAt: Double
}

enum Tab: Int, CaseIterable {
    case map, routes, planner, money, league

    var title: String { ["Map", "Routes", "Planner", "Money", "League"][rawValue] }
    var symbol: String { ["globe.americas.fill", "airplane", "wand.and.stars", "chart.bar.fill", "trophy.fill"][rawValue] }
}

/// What an airport is being chosen for.
enum Pick: Equatable {
    case destination(hub: String)
    case hub
}

/// The panels that can slide up over the game.
enum Sheet: Equatable {
    case route(Int)
    case newRoute(hub: String, dest: String)
    case pick(Pick)
    case airline(Int)
    case me
    case livery
    case away(seconds: Double, profit: Double, passengers: Int)
}

/// A yes-or-no question put to the player before something that can't be undone.
struct Question {
    let title: String
    let detail: String
    let yes: String
    let action: () -> Void
}

/// Where the map is turned to, how it is drawn, and what is picked out on it. Kept apart from the game so
/// that moving the map redraws the map and nothing else.
final class Chart: ObservableObject {
    enum Pin: Equatable {
        case airport(String)
        case flight(Int64)
    }

    @Published var lat = 28.0
    @Published var lon = -30.0
    @Published var zoom = 1.0
    @Published var pin: Pin?
    @Published var follow = false
    /// Which airline's routes and flights are drawn. Nil is every airline.
    @Published var only: Int?
    /// 0 the biggest airports, 1 big and middling, 2 every airport.
    @Published var size = 1
    /// A flat map of the world instead of a globe.
    @Published var flat: Bool { didSet { UserDefaults.standard.set(flat, forKey: "mapFlat") } }
    /// The satellite picture instead of the plain drawn map.
    @Published var sat: Bool { didSet { UserDefaults.standard.set(!sat, forKey: "mapPlain") } }

    init() {
        flat = UserDefaults.standard.bool(forKey: "mapFlat")
        sat = !UserDefaults.standard.bool(forKey: "mapPlain")
    }

    func look(at place: Vec3, zoom wanted: Double? = nil) {
        let p = Geo.latLon(place)
        lat = max(-85, min(85, p.lat))
        lon = p.lon
        if let wanted { zoom = wanted }
    }
}

/// The game as the screens see it: the airline being played, the saved ones, and everything a player can do.
@MainActor
final class Game: ObservableObject {
    /// The game's name, in one place.
    static let name = "Redeye"

    let world: World
    let sim: Sim
    let map: MapData
    let chart = Chart()
    let earth = EarthLayer()

    @Published var state: GameState?
    @Published var saves: [SaveInfo] = []
    @Published var making = false
    /// How many seconds of game time pass each real second.
    @Published var speed = 1
    /// From 0 to 1 while the game works out what happened during a long time away.
    @Published var catchUp: Double?
    @Published var tab = Tab.map
    @Published var sheet: Sheet?
    @Published var question: Question?
    @Published var notice: String?
    @Published var plannerHub = ""
    /// Becomes true once the satellite pictures have been read in.
    @Published var earthReady = false
    /// Goes up whenever a logo is added or removed, so badges are drawn afresh.
    @Published var logoStamp = 0
    @Published var currency: Currency { didSet { UserDefaults.standard.set(currency.code, forKey: "currency") } }
    /// Show four-letter airport codes instead of three-letter ones.
    @Published var longCodes: Bool { didSet { UserDefaults.standard.set(longCodes, forKey: "longCodes") } }
    /// The colour the player's routes are drawn in on the map. Empty means the airline's own colour.
    @Published var lineHex: String { didSet { UserDefaults.standard.set(lineHex, forKey: "lineHex") } }

    static let speeds = [1, 60, 600, 3600]

    private var loop: Task<Void, Never>?
    private var lastTick = Date().timeIntervalSince1970
    private var lastSave = Date().timeIntervalSince1970
    private var noticeCount = 0
    private var ideaKey = ""
    private var ideaList: [Idea] = []
    private var logos: [String: UIImage] = [:]
    private var noLogo: Set<String> = []

    init() {
        // the data files sit at the top of the app's bundle; the folder name is tried too, in case a build keeps it
        func file(_ name: String, _ kind: String) -> Data {
            let url = Bundle.main.url(forResource: name, withExtension: kind) ?? Bundle.main.url(forResource: name, withExtension: kind, subdirectory: "Data")
            return url.flatMap { try? Data(contentsOf: $0) } ?? Data()
        }
        world = World(json: file("airports", "json"))
        sim = Sim(world: world)
        map = MapData(coarse: file("world110", "bin"), fine: file("world50", "bin"))
        currency = Currency.named(UserDefaults.standard.string(forKey: "currency") ?? "USD")
        longCodes = UserDefaults.standard.bool(forKey: "longCodes")
        lineHex = UserDefaults.standard.string(forKey: "lineHex") ?? ""
        refreshSaves()
        run()
        loadEarth()
    }

    /// Reads the satellite pictures in, off to the side so the app opens at once.
    private func loadEarth() {
        Task.detached(priority: .userInitiated) { [self] in
            let day = EarthLayer.texture("earth-day")
            let night = EarthLayer.texture("earth-night")
            await self.gotEarth(day, night)
        }
    }

    private func gotEarth(_ day: EarthTexture?, _ night: EarthTexture?) {
        earth.set(day: day, night: night)
        earthReady = earth.ready
    }

    // MARK: words and numbers for the screens

    func money(_ dollars: Double) -> String { currency.short(dollars) }
    func fare(_ dollars: Double) -> String { currency.fare(dollars) }

    /// An airport's code in the style the player has chosen.
    func code(_ a: Airport) -> String { longCodes && !a.icao.isEmpty ? a.icao : a.iata }
    func code(_ iata: String) -> String { world.airport(iata).map { code($0) } ?? iata }

    static func sizeWord(_ a: Airport) -> String {
        a.market > 6000 ? "World city" : a.market > 2000 ? "Major" : a.market > 500 ? "Large" : a.market > 100 ? "Regional" : "Small"
    }

    /// The colour an airline is drawn in on the map, bright enough to show on dark.
    func colour(_ c: Carrier) -> Color {
        if c.isPlayer && !lineHex.isEmpty { return Ink.lifted(lineHex) }
        return Ink.lifted(c.identity.badge.colours.first ?? "2456A6")
    }

    func say(_ text: String) {
        noticeCount += 1
        let mine = noticeCount
        withAnimation(.easeOut(duration: 0.2)) { notice = text }
        Task { [weak self] in
            try? await Task.sleep(nanoseconds: 2_800_000_000)
            guard let self, self.noticeCount == mine else { return }
            withAnimation(.easeIn(duration: 0.2)) { self.notice = nil }
        }
    }

    func show(_ sheet: Sheet?) {
        withAnimation(.easeOut(duration: 0.24)) { self.sheet = sheet }
    }

    func ask(_ title: String, _ detail: String, yes: String, action: @escaping () -> Void) {
        question = Question(title: title, detail: detail, yes: yes, action: action)
    }

    // MARK: logos

    private func logoFile(_ id: String) -> URL { folder.appendingPathComponent(id + "-logo.png") }

    /// The picture a player has given an airline for its badge, if any.
    func logo(_ id: String) -> UIImage? {
        if let known = logos[id] { return known }
        if noLogo.contains(id) { return nil }
        if let image = UIImage(contentsOfFile: logoFile(id).path) {
            logos[id] = image
            return image
        }
        noLogo.insert(id)
        return nil
    }

    /// Squares a picture off and shrinks it to badge size.
    static func trimmed(_ data: Data) -> UIImage? {
        guard let picture = UIImage(data: data), picture.size.width > 0, picture.size.height > 0 else { return nil }
        let side: CGFloat = 320
        let fill = max(side / picture.size.width, side / picture.size.height)
        let w = picture.size.width * fill, h = picture.size.height * fill
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { _ in
            picture.draw(in: CGRect(x: (side - w) / 2, y: (side - h) / 2, width: w, height: h))
        }
    }

    /// Gives an airline a logo from a picture's data, or takes it away with nil.
    func setLogo(_ data: Data?, for id: String) {
        logos[id] = nil
        noLogo.remove(id)
        if let data, let small = Game.trimmed(data), let png = small.pngData() {
            try? png.write(to: logoFile(id), options: .atomic)
            logos[id] = small
        } else {
            try? FileManager.default.removeItem(at: logoFile(id))
            noLogo.insert(id)
            if data != nil { say("That picture could not be read.") }
        }
        logoStamp += 1
    }

    /// The logo to draw on an airline's badge in the game being played: only the player's own airline has one.
    func logo(of c: Carrier) -> UIImage? {
        guard c.isPlayer, let id = state?.id else { return nil }
        return logo(id)
    }

    // MARK: the clock

    private func run() {
        loop?.cancel()
        loop = Task { [weak self] in
            while !Task.isCancelled {
                let fast = (self?.speed ?? 1) > 1
                try? await Task.sleep(nanoseconds: fast ? 66_000_000 : 500_000_000)
                self?.tick()
            }
        }
    }

    private func tick() {
        let now = Date().timeIntervalSince1970
        let passed = now - lastTick
        lastTick = now
        guard let current = state, catchUp == nil else { return }
        if passed > 5 {
            // the app was asleep: carry on from where real time has got to
            settle(current, gap: max(0, now - current.savedAt))
            return
        }
        let target = current.time + max(passed, 0) * Double(speed)
        sim.advance(&state!, to: target)
        state!.savedAt = now
        trackFlight()
        if now - lastSave > 20 { save() }
    }

    /// Keeps the map centred on the flight being followed, and lets go when it lands.
    private func trackFlight() {
        guard let s = state, case .flight(let id) = chart.pin else { return }
        guard let leg = sim.airborne(s, at: s.time).first(where: { $0.id == id }) else {
            chart.pin = nil
            chart.follow = false
            return
        }
        if chart.follow, let p = sim.position(leg, s, at: s.time) { chart.look(at: p.at) }
    }

    func nextSpeed() {
        let i = Game.speeds.firstIndex(of: speed) ?? 0
        speed = Game.speeds[(i + 1) % Game.speeds.count]
    }

    /// Called when the app comes back to the front: the game carries on from where real time has got to.
    func wake() {
        let now = Date().timeIntervalSince1970
        lastTick = now
        guard let s = state, catchUp == nil else { return }
        let gap = now - s.savedAt
        if gap > 5 { settle(s, gap: gap) }
    }

    /// Works out everything that happened while the app was closed. Short gaps are done on the spot; long ones
    /// are done off to the side, a day at a time, with a progress bar.
    private func settle(_ loaded: GameState, gap: Double) {
        var s = loaded
        let target = s.time + gap
        let profit = s.player.lifetimeProfit, passengers = s.player.lifetimePassengers
        if gap < 6 * 3600 {
            sim.advance(&s, to: target)
            land(s, gap: gap, profit: profit, passengers: passengers)
            return
        }
        catchUp = 0
        let world = self.world
        let begun = s
        Task.detached(priority: .userInitiated) { [self] in
            let worker = Sim(world: world)
            var working = begun
            let start = working.time
            while working.time < target {
                worker.advance(&working, to: min(target, working.time + 86400))
                await self.progress((working.time - start) / max(target - start, 1))
            }
            await self.land(working, gap: gap, profit: profit, passengers: passengers)
        }
    }

    private func progress(_ done: Double) { catchUp = done }

    private func land(_ settled: GameState, gap: Double, profit: Double, passengers: Int) {
        var s = settled
        s.savedAt = Date().timeIntervalSince1970
        s.touch()
        state = s
        catchUp = nil
        lastTick = s.savedAt
        if plannerHub.isEmpty || s.player.hub(plannerHub) == nil { plannerHub = s.player.hubs.first?.code ?? "" }
        save()
        if gap > 900 {
            show(.away(seconds: gap, profit: s.player.lifetimeProfit - profit, passengers: s.player.lifetimePassengers - passengers))
        }
    }

    // MARK: saved airlines

    private var folder: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first ?? FileManager.default.temporaryDirectory
        let dir = base.appendingPathComponent("Airlines", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    func save() {
        lastSave = Date().timeIntervalSince1970
        guard let s = state, let data = try? JSONEncoder().encode(s) else { return }
        try? data.write(to: folder.appendingPathComponent(s.id + ".json"), options: .atomic)
    }

    func refreshSaves() {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        var found: [SaveInfo] = []
        for file in files where file.pathExtension == "json" {
            guard let data = try? Data(contentsOf: file), let s = try? JSONDecoder().decode(GameState.self, from: data), !s.carriers.isEmpty else { continue }
            found.append(SaveInfo(id: s.id, identity: s.player.identity, mode: s.mode, routes: s.player.routes.count,
                                  hubs: s.player.hubs.count, cash: s.player.cash, time: s.time, savedAt: s.savedAt))
        }
        saves = found.sorted { $0.savedAt > $1.savedAt }
    }

    func open(_ id: String) {
        guard let data = try? Data(contentsOf: folder.appendingPathComponent(id + ".json")),
              var s = try? JSONDecoder().decode(GameState.self, from: data), !s.carriers.isEmpty else {
            say("That airline's file could not be read.")
            return
        }
        s.touch()
        speed = 1
        tab = .map
        chart.pin = nil
        chart.follow = false
        chart.only = nil
        if let hub = s.player.hubs.first.flatMap({ world.airport($0.code) }) { chart.look(at: hub.at, zoom: 1.6) }
        state = s
        settle(s, gap: max(0, Date().timeIntervalSince1970 - s.savedAt))
    }

    /// Back to the start screen. The airline is saved and keeps flying while it waits.
    func leave() {
        save()
        state = nil
        sheet = nil
        question = nil
        speed = 1
        refreshSaves()
    }

    func delete(_ id: String) {
        try? FileManager.default.removeItem(at: folder.appendingPathComponent(id + ".json"))
        try? FileManager.default.removeItem(at: logoFile(id))
        logos[id] = nil
        refreshSaves()
    }

    func start(mode: Mode, rules: Rules, identity: Identity, hub: String, guests: [Identity], logo: Data?) {
        let now = Date().timeIntervalSince1970
        let s = sim.newGame(mode: mode, rules: rules, identity: identity, hub: hub, now: now, guests: guests)
        state = s
        making = false
        speed = 1
        tab = .map
        plannerHub = hub
        chart.pin = .airport(hub)
        chart.follow = false
        chart.only = nil
        if let a = world.airport(hub) { chart.look(at: a.at, zoom: 1.8) }
        lastTick = now
        if let logo { setLogo(logo, for: s.id) }
        save()
    }

    // MARK: what the player does

    /// Runs one of the airline's actions. If it can't be done, the reason is shown and false comes back.
    @discardableResult
    func act(_ work: (Sim, inout GameState) -> String?) -> Bool {
        guard state != nil else { return false }
        if let problem = work(sim, &state!) {
            say(problem)
            return false
        }
        return true
    }

    /// Changes one of the game's rule switches.
    func rule(_ change: (inout Rules) -> Void) {
        guard state != nil else { return }
        change(&state!.rules)
        state!.touch()
    }

    func rename(_ change: (inout Identity) -> Void) {
        guard state != nil else { return }
        change(&state!.carriers[0].identity)
        state!.touch()
    }

    /// The planner's best new routes from a hub, worked out afresh only when something has changed.
    func ideas(hub: String) -> [Idea] {
        guard let s = state, let a = world.airport(hub), let base = s.player.hub(hub) else { return [] }
        let key = "\(hub) \(s.stamp)"
        if key != ideaKey {
            ideaKey = key
            ideaList = Planner.ideas(sim.view(s), state: s, world: world, carrier: s.player, hub: a,
                                     room: max(1, base.capacity - s.player.used(at: hub)), count: 14)
        }
        return ideaList
    }

    /// Turns the map to an airport and picks it out.
    func find(_ iata: String) {
        guard let a = world.airport(iata) else { return }
        chart.follow = false
        chart.pin = .airport(a.iata)
        chart.look(at: a.at, zoom: max(chart.zoom, 1.8))
        tab = .map
    }
}
