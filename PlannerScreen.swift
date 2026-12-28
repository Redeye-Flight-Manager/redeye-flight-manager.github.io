import SwiftUI

/// The planner tab: the automation. It ranks the best new routes from a hub, opens the ones you tick with
/// timetables already written, and keeps fares and flights tuned on the routes you leave on autopilot.
struct PlannerScreen: View {
    @EnvironmentObject var game: Game
    @State private var ticked: Set<String> = []

    var body: some View {
        if let state = game.state {
            let me = state.player
            let hub = me.hub(game.plannerHub) ?? me.hubs.first
            Page {
                hubs(me)
                if let hub {
                    gates(hub, me)
                    ideas(hub, me)
                }
                autopilot(me)
                Button("Open another hub") { game.show(.pick(.hub)) }.buttonStyle(Quiet())
            }
        }
    }

    private func hubs(_ me: Carrier) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Heading(text: "Plan from")
            Flow {
                ForEach(me.hubs, id: \.code) { h in
                    Chip(text: "\(game.code(h.code)) \(game.world.airport(h.code)?.city ?? "")", on: h.code == (me.hub(game.plannerHub)?.code ?? me.hubs.first?.code)) {
                        game.plannerHub = h.code
                        ticked = []
                    }
                }
            }
        }
    }

    private func gates(_ hub: Hub, _ me: Carrier) -> some View {
        let used = me.used(at: hub.code)
        return Card {
            HStack(alignment: .top) {
                Fact(label: "Gates", value: "\(hub.gates)")
                Fact(label: "Departures a day", value: "\(used) of \(hub.capacity)", colour: used >= hub.capacity ? Ink.rose : Ink.text)
                Fact(label: "Routes", value: "\(me.routes.filter { $0.hub == hub.code }.count)")
            }
            Button("Buy a gate \u{00B7} \(game.money(Market.gateFee))") {
                let code = hub.code
                game.act { sim, s in sim.buyGate(&s, 0, hub: code) }
            }
            .buttonStyle(Quiet(small: true))
        }
    }

    @ViewBuilder
    private func ideas(_ hub: Hub, _ me: Carrier) -> some View {
        let list = game.ideas(hub: hub.code)
        let chosen = list.filter { ticked.contains($0.dest.iata) }
        let cost = chosen.reduce(0) { $0 + $1.fee }
        Heading(text: "Best new routes", note: "tick, then open")
        if list.isEmpty {
            Text("Nothing from here looks like making money just now. Try another hub, or a different service style on the Money tab.")
                .font(.ui(14)).foregroundColor(Ink.soft).fixedSize(horizontal: false, vertical: true)
        }
        VStack(spacing: 8) {
            ForEach(list) { idea in
                ideaRow(idea, on: ticked.contains(idea.dest.iata))
            }
        }
        if !list.isEmpty {
            HStack(spacing: 8) {
                Button(chosen.isEmpty ? "Open ticked routes" : "Open \(chosen.count) \u{00B7} \(game.money(cost))") { open(chosen, hub) }
                    .buttonStyle(Solid(off: chosen.isEmpty))
                    .disabled(chosen.isEmpty)
                Button("Tick the best five") { ticked = Set(list.prefix(5).map(\.dest.iata)) }.buttonStyle(Quiet())
            }
        }
    }

    private func ideaRow(_ idea: Idea, on: Bool) -> some View {
        Button {
            if on { ticked.remove(idea.dest.iata) } else { ticked.insert(idea.dest.iata) }
        } label: {
            HStack(spacing: 12) {
                ZStack {
                    Circle().fill(on ? Ink.dawn : Color.clear).frame(width: 24, height: 24)
                    Circle().stroke(on ? Ink.dawn : Ink.edge, lineWidth: 1.5).frame(width: 24, height: 24)
                    if on { Image(systemName: "checkmark").font(.system(size: 12, weight: .bold)).foregroundColor(Ink.dark) }
                }
                VStack(alignment: .leading, spacing: 0) {
                    HStack(alignment: .firstTextBaseline, spacing: 7) {
                        Text(game.code(idea.dest)).font(.code(20, bold: true))
                        Text(idea.dest.city).font(.ui(15)).lineLimit(1)
                    }
                    Text("\(Fmt.km(idea.km)) \u{00B7} \(idea.flights) a day at \(game.fare(idea.fare))" + (idea.look.rivals > 0 ? " \u{00B7} \(idea.look.rivals) rival\(idea.look.rivals == 1 ? "" : "s")" : ""))
                        .font(.ui(12)).foregroundColor(Ink.soft).lineLimit(1)
                }
                Spacer(minLength: 4)
                VStack(alignment: .trailing, spacing: 0) {
                    Text("\(game.money(idea.look.profitDay)) a day").font(.head(17)).foregroundColor(Ink.green)
                    Text("pays back in \(Int(idea.payback.rounded(.up))) days").font(.ui(12)).foregroundColor(Ink.soft)
                }
            }
            .foregroundColor(Ink.text)
            .padding(.horizontal, 14).padding(.vertical, 10)
            .plate(on: on)
        }
        .buttonStyle(Bare())
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func open(_ chosen: [Idea], _ hub: Hub) {
        var opened = 0
        for idea in chosen {
            let dest = idea.dest.iata, n = idea.flights, fare = idea.fare, code = hub.code
            if game.act({ sim, s in sim.openRoute(&s, 0, hub: code, dest: dest, flights: n, fare: fare) }) { opened += 1 } else { break }
        }
        ticked = []
        if opened > 0 { game.say(opened == 1 ? "One route opened, timetable written." : "\(opened) routes opened, timetables written.") }
    }

    private func autopilot(_ me: Carrier) -> some View {
        let on = me.routes.filter(\.auto).count
        return VStack(alignment: .leading, spacing: 8) {
            Heading(text: "Autopilot", note: "\(on) of \(me.routes.count) routes")
            Text("Routes on autopilot have their fare and number of flights looked at every three days and set to whatever earns most. Routes you set by hand are left alone.")
                .font(.ui(14)).foregroundColor(Ink.soft).fixedSize(horizontal: false, vertical: true)
            Flow(spacing: 8) {
                Button("Tune everything now") {
                    for r in me.routes where r.auto {
                        let id = r.id
                        game.act { sim, s in
                            sim.tuneNow(&s, 0, id: id)
                            return nil
                        }
                    }
                    game.say("Fares and flights tuned on \(on) routes.")
                }
                .buttonStyle(Solid(small: true))
                Button("All routes on") { setAll(true, me) }.buttonStyle(Quiet(small: true))
                Button("All routes off") { setAll(false, me) }.buttonStyle(Quiet(small: true))
            }
        }
    }

    private func setAll(_ on: Bool, _ me: Carrier) {
        for r in me.routes where r.auto != on {
            let id = r.id
            game.act { sim, s in sim.edit(&s, 0, id: id, auto: on) }
        }
    }
}
