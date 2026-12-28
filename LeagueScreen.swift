import SwiftUI

/// The league tab: every airline in the game ranked by what it is worth, the alliances, the goals and the diary.
struct LeagueScreen: View {
    @EnvironmentObject var game: Game
    @State private var naming = false
    @State private var newName = ""

    var body: some View {
        if let state = game.state {
            let ranked = state.carriers.sorted { game.sim.value($0) > game.sim.value($1) }
            let stars = game.sim.view(state).stars
            Page {
                if state.rules.rivals {
                    Heading(text: "League", note: "by worth")
                    VStack(spacing: 8) {
                        ForEach(Array(ranked.enumerated()), id: \.element.id) { place, c in
                            row(place + 1, c, stars[c.id] ?? 3, state)
                        }
                    }
                    alliances(state)
                } else {
                    Heading(text: "Your airline")
                    VStack(spacing: 8) {
                        ForEach(ranked) { c in row(1, c, stars[c.id] ?? 3, state) }
                    }
                    Text("There are no rival airlines in this game. Start a Competitive game to race the computer's airlines, join alliances and sign codeshares.")
                        .font(.ui(14)).foregroundColor(Ink.soft).fixedSize(horizontal: false, vertical: true)
                }
                goals(state)
                diary(state)
            }
        }
    }

    private func row(_ place: Int, _ c: Carrier, _ stars: Double, _ state: GameState) -> some View {
        let group = state.alliance(of: c.id)
        let shared = !c.isPlayer && state.codeshare(state.player.id, c.id)
        return Button { game.show(.airline(c.id)) } label: {
            HStack(spacing: 12) {
                Text("\(place)").font(.head(20)).foregroundColor(Ink.soft).frame(width: 18, alignment: .trailing)
                BadgeView(badge: c.identity.badge, code: c.identity.code, size: 38, photo: game.logo(of: c))
                VStack(alignment: .leading, spacing: 1) {
                    Text(c.identity.name).font(.ui(16, 600)).lineLimit(1)
                    HStack(spacing: 5) {
                        if let group {
                            Circle().fill(Color(hex: group.colour)).frame(width: 7, height: 7)
                            Text(group.name).font(.ui(12)).foregroundColor(Ink.soft)
                            Text("\u{00B7}").font(.ui(12)).foregroundColor(Ink.soft)
                        }
                        Text("\(c.routes.count) routes \u{00B7} \(Fmt.fixed(stars, 1)) of 5" + (shared ? " \u{00B7} codeshare" : "")).font(.ui(12)).foregroundColor(Ink.soft).lineLimit(1)
                    }
                }
                Spacer(minLength: 4)
                Text(game.money(game.sim.value(c))).font(.head(19))
            }
            .foregroundColor(Ink.text)
            .padding(.horizontal, 14).padding(.vertical, 10)
            .plate(on: c.isPlayer)
        }
        .buttonStyle(Bare())
    }

    // MARK: alliances

    @ViewBuilder
    private func alliances(_ state: GameState) -> some View {
        let mine = state.alliance(of: state.player.id)
        let groups = (state.alliances ?? []).sorted { game.sim.value($0, state) > game.sim.value($1, state) }
        Heading(text: "Alliances", note: mine.map { "you are in \($0.name)" } ?? "you are in none")
        Text("Allies sell seats on each other's flights, so routes into a partner's hub carry more passengers, and allies leave each other's airports alone.")
            .font(.ui(14)).foregroundColor(Ink.soft).fixedSize(horizontal: false, vertical: true)
        ForEach(groups) { group in
            Card {
                HStack(spacing: 8) {
                    Circle().fill(Color(hex: group.colour)).frame(width: 10, height: 10)
                    Text(group.name).font(.head(22)).textCase(.uppercase)
                    Spacer()
                    Text(game.money(game.sim.value(group, state))).font(.head(18)).foregroundColor(Ink.soft)
                }
                HStack(spacing: 8) {
                    ForEach(group.members, id: \.self) { id in
                        if let c = state.carriers.first(where: { $0.id == id }) {
                            BadgeView(badge: c.identity.badge, code: c.identity.code, size: 34, photo: game.logo(of: c))
                        }
                    }
                    Spacer(minLength: 0)
                    if mine?.id == group.id {
                        Button("Leave") {
                            game.ask("Leave \(group.name)?", "Its members stop handing passengers on to your flights, and may go after your airports again.", yes: "Leave") {
                                game.act { sim, s in
                                    sim.leaveAlliance(&s)
                                    return nil
                                }
                            }
                        }
                        .buttonStyle(Quiet(colour: Ink.rose, small: true))
                    } else if mine == nil {
                        Button("Join") {
                            let id = group.id
                            game.act { sim, s in sim.joinAlliance(&s, id) }
                        }
                        .buttonStyle(Solid(small: true))
                    }
                }
            }
        }
        if mine == nil {
            if naming {
                TypeLine(hint: "Name of your alliance", text: $newName)
                HStack(spacing: 8) {
                    Button("Found it \u{00B7} \(game.money(Sim.allianceFee))") {
                        let wanted = newName
                        if game.act({ sim, s in sim.foundAlliance(&s, name: wanted) }) {
                            naming = false
                            newName = ""
                        }
                    }
                    .buttonStyle(Solid(small: true))
                    Button("Cancel") { naming = false }.buttonStyle(Quiet(small: true))
                }
            } else {
                Button("Found your own alliance") { naming = true }.buttonStyle(Quiet(small: true))
            }
        } else {
            Text("To bring an airline into your alliance, open it from the league and invite it.")
                .font(.ui(13)).foregroundColor(Ink.soft).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func goals(_ state: GameState) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            Heading(text: "Goals", note: "\(state.goalsDone.count) of \(Sim.goals.count)")
            ForEach(Sim.goals) { goal in
                let done = state.goalsDone.contains(goal.id)
                HStack(spacing: 10) {
                    ZStack {
                        Circle().fill(done ? Ink.green : Color.clear).frame(width: 20, height: 20)
                        Circle().stroke(done ? Ink.green : Ink.edge, lineWidth: 1.5).frame(width: 20, height: 20)
                        if done { Image(systemName: "checkmark").font(.system(size: 10, weight: .bold)).foregroundColor(Ink.dark) }
                    }
                    Text(goal.title).font(.ui(15)).foregroundColor(done ? Ink.soft : Ink.text)
                    Spacer(minLength: 4)
                    if !state.rules.unlimitedMoney { Text(game.money(goal.reward)).font(.ui(14, 600)).foregroundColor(done ? Ink.soft : Ink.text) }
                }
            }
        }
    }

    private func diary(_ state: GameState) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Heading(text: "Diary")
            ForEach(Array(state.log.suffix(24).reversed())) { entry in
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(stamp(entry.time)).font(.ui(12)).foregroundColor(Ink.soft).frame(width: 84, alignment: .leading)
                    Text(entry.text).font(.ui(14)).foregroundColor(entry.kind == 2 ? Ink.rose : entry.kind == 1 ? Ink.sky : Ink.text)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private func stamp(_ time: Double) -> String {
        let d = Clock.date(day: Clock.day(time))
        return "\(d.day) \(Clock.monthNames[d.month - 1]) \(Clock.hhmm(Clock.minuteOfDay(time)))"
    }
}

/// A closer look at one airline: who it is, where it flies, what its passengers say, and the deals to be done with it.
struct AirlineSheet: View {
    @EnvironmentObject var game: Game
    @EnvironmentObject var chart: Chart
    let id: Int

    var body: some View {
        if let state = game.state, let c = state.carriers.first(where: { $0.id == id }) {
            let week = c.recent(7)
            Slip(title: c.identity.name, close: { game.show(nil) }) {
                HStack(alignment: .top, spacing: 14) {
                    BadgeView(badge: c.identity.badge, code: c.identity.code, size: 68, photo: game.logo(of: c))
                    VStack(alignment: .leading, spacing: 3) {
                        Text("\(c.identity.code) \u{00B7} \(c.identity.longCode) \u{00B7} \u{201C}\(c.identity.callsign)\u{201D}").font(.code(17, bold: true))
                        Text(c.isPlayer ? "Your airline" : "Run by the computer").font(.ui(14)).foregroundColor(Ink.soft)
                        Text("Service: \(c.service.title)").font(.ui(14)).foregroundColor(Ink.soft)
                    }
                }
                LiveryCard(identity: c.identity, photo: game.logo(of: c))
                if !c.identity.about.isEmpty {
                    Text(c.identity.about).font(.ui(15)).fixedSize(horizontal: false, vertical: true)
                }
                Card {
                    HStack(alignment: .top) {
                        Fact(label: "Worth", value: game.money(game.sim.value(c)))
                        Fact(label: "Routes", value: "\(c.routes.count)")
                        Fact(label: "Rating", value: "\(Fmt.fixed(game.sim.view(state).stars[c.id] ?? 3, 1)) of 5")
                    }
                    HStack(alignment: .top) {
                        Fact(label: "Passengers, 7 days", value: Fmt.grouped(week.passengers))
                        Fact(label: "Profit, 7 days", value: game.money(week.profit), colour: week.profit >= 0 ? Ink.green : Ink.rose)
                        Fact(label: "On time", value: Fmt.percent(c.punctuality(before: Clock.day(state.time))))
                    }
                }
                if !c.isPlayer { deals(c, state) }
                Heading(text: "Hubs")
                Flow {
                    ForEach(c.hubs, id: \.code) { h in
                        Chip(text: "\(game.code(h.code)) \(game.world.airport(h.code)?.city ?? "")", on: false) {
                            game.show(nil)
                            game.find(h.code)
                        }
                    }
                }
                Heading(text: "What passengers say")
                ForEach(game.sim.voices(c, state), id: \.self) { line in
                    Text("\u{201C}\(line)\u{201D}").font(.accent(17)).foregroundColor(Ink.text.opacity(0.92)).fixedSize(horizontal: false, vertical: true)
                }
                Button("Show only this airline on the map") {
                    chart.only = c.id
                    game.show(nil)
                    if let h = c.hubs.first { game.find(h.code) }
                }
                .buttonStyle(Quiet(small: true))
            }
        }
    }

    /// Codeshares and alliance invitations with a computer-run airline.
    @ViewBuilder
    private func deals(_ c: Carrier, _ state: GameState) -> some View {
        let shared = state.codeshare(state.player.id, c.id)
        let theirs = state.alliance(of: c.id)
        let mine = state.alliance(of: state.player.id)
        Heading(text: "Work together", note: theirs.map { "in \($0.name)" } ?? "in no alliance")
        Text(shared ? "You codeshare with \(c.identity.name): your flight numbers ride on their flights and theirs on yours, and passengers change between you wherever your routes meet at a hub."
                    : "A codeshare puts your flight numbers on their flights and theirs on yours. Passengers then change between the two airlines wherever your routes meet at a hub.")
            .font(.ui(14)).foregroundColor(Ink.soft).fixedSize(horizontal: false, vertical: true)
        Flow(spacing: 8) {
            if shared {
                Button("End the codeshare") {
                    let other = c.id
                    game.act { sim, s in
                        sim.endCodeshare(&s, with: other)
                        return nil
                    }
                }
                .buttonStyle(Quiet(colour: Ink.rose, small: true))
            } else {
                Button("Offer a codeshare \u{00B7} \(game.money(Sim.codeshareFee))") {
                    let other = c.id
                    game.act { sim, s in sim.offerCodeshare(&s, with: other) }
                }
                .buttonStyle(Solid(small: true))
            }
            if let mine, theirs == nil {
                Button("Invite to \(mine.name)") {
                    let other = c.id
                    game.act { sim, s in sim.invite(&s, other) }
                }
                .buttonStyle(Quiet(small: true))
            }
        }
    }
}
