import SwiftUI

/// The money tab: what the airline has, what it earned lately, its loan, and the two dials that change how
/// passengers see it: service and marketing.
struct MoneyScreen: View {
    @EnvironmentObject var game: Game
    @State private var picked: Int?

    var body: some View {
        if let state = game.state {
            let me = state.player
            Page {
                totals(me, state)
                chart(me, state)
                costs(me, state)
                if !state.rules.unlimitedMoney { loan(me) }
                service(me)
                marketing(me)
            }
        }
    }

    private func totals(_ me: Carrier, _ state: GameState) -> some View {
        let week = me.recent(7)
        return Card {
            VStack(alignment: .leading, spacing: 0) {
                Text("Cash").font(.ui(13)).foregroundColor(Ink.soft)
                Text(state.rules.unlimitedMoney ? "No limit" : game.money(me.cash)).font(.head(48))
                    .foregroundColor(me.cash < 0 && !state.rules.unlimitedMoney ? Ink.rose : Ink.text)
            }
            HStack(alignment: .top) {
                Fact(label: "Airline worth", value: game.money(game.sim.value(me)))
                Fact(label: "Owed", value: game.money(me.loan), colour: me.loan > 0 ? Ink.gold : Ink.text)
                Fact(label: "On time", value: Fmt.percent(me.punctuality(before: Clock.day(state.time))))
            }
            HStack(alignment: .top) {
                Fact(label: "Profit, 7 days", value: game.money(week.profit), colour: week.profit >= 0 ? Ink.green : Ink.rose)
                Fact(label: "Passengers, 7 days", value: Fmt.grouped(week.passengers))
                Fact(label: "Flights, 7 days", value: Fmt.grouped(week.flights))
            }
        }
    }

    /// Profit for each of the last fourteen days as bars above and below a line. Tap a bar for its figures.
    private func chart(_ me: Carrier, _ state: GameState) -> some View {
        let days = Array(me.days.suffix(14))
        let peak = max(days.map { abs($0.profit) }.max() ?? 1, 1)
        let shown = days.first { $0.day == picked } ?? days.last
        let losses = days.contains { $0.profit < 0 }
        return VStack(alignment: .leading, spacing: 10) {
            Heading(text: "Profit by day", note: shown.map { "\(Clock.dateText(Double($0.day) * 86400)): \(game.money($0.profit))" } ?? "")
            if days.isEmpty {
                Text("The first day's figures appear once flights start landing.").font(.ui(14)).foregroundColor(Ink.soft)
            } else {
                HStack(alignment: .center, spacing: 4) {
                    ForEach(days, id: \.day) { d in
                        let tall = CGFloat(abs(d.profit) / peak) * 56
                        let on = d.day == shown?.day
                        Button { picked = d.day } label: {
                            VStack(spacing: 2) {
                                RoundedRectangle(cornerRadius: 4, style: .continuous).fill(d.profit >= 0 ? (on ? Ink.dawn : Ink.sky) : Color.clear)
                                    .frame(height: d.profit >= 0 ? max(tall, 2) : 0)
                                    .frame(height: 58, alignment: .bottom)
                                RoundedRectangle(cornerRadius: 4, style: .continuous).fill(d.profit < 0 ? Ink.rose : Color.clear)
                                    .frame(height: d.profit < 0 ? max(tall, 2) : 0)
                                    .frame(height: losses ? 58 : 0, alignment: .top)
                                Text(String(Clock.dayNames[Clock.weekday(day: d.day)].prefix(1)))
                                    .font(.ui(11, on ? 700 : 400)).foregroundColor(on ? Ink.text : Ink.soft)
                            }
                            .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(Bare())
                        .accessibilityLabel("\(Clock.dateText(Double(d.day) * 86400)), profit \(game.money(d.profit))")
                    }
                }
                if let shown {
                    Text("Took \(game.money(shown.revenue)), spent \(game.money(shown.cost)). \(Fmt.grouped(shown.passengers)) passengers on \(shown.flights) flights, \(shown.late) of them late.")
                        .font(.ui(13)).foregroundColor(Ink.soft).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private func costs(_ me: Carrier, _ state: GameState) -> some View {
        let month = Clock.month(state.time)
        let hubs = me.hubs.reduce(0) { $0 + Market.hubUpkeep(gates: $1.gates) }
        let stations = Market.stationCost * Double(me.routes.filter { $0.runs(month: month) }.count)
        return VStack(alignment: .leading, spacing: 9) {
            Heading(text: "Paid every day, flights or not")
            line("Hubs and gates", hubs)
            line("Staff at \(me.routes.count) destinations", stations)
            line("Marketing", Market.marketingCost(me.marketing))
            line("Interest on the loan", me.loan * Market.interest)
        }
    }

    private func line(_ label: String, _ amount: Double) -> some View {
        HStack {
            Text(label).font(.ui(15))
            Spacer()
            Text(game.money(amount)).font(.ui(15, 600))
        }
        .foregroundColor(Ink.text)
    }

    private func loan(_ me: Carrier) -> some View {
        let limit = game.sim.loanLimit(me)
        return VStack(alignment: .leading, spacing: 8) {
            Heading(text: "Bank loan", note: "limit \(game.money(limit))")
            Text("Interest is \(Fmt.fixed(Market.interest * 100, 3))% a day on what is owed. The limit rises as the airline earns more.")
                .font(.ui(14)).foregroundColor(Ink.soft).fixedSize(horizontal: false, vertical: true)
            Flow(spacing: 8) {
                Button("Borrow \(game.money(5_000_000))") { game.act { sim, s in sim.borrow(&s, 0, 5_000_000) } }.buttonStyle(Quiet(small: true))
                Button("Repay \(game.money(5_000_000))") { game.act { sim, s in sim.repay(&s, 0, 5_000_000) } }.buttonStyle(Quiet(small: true))
                if me.loan > 0 {
                    Button("Repay all") { game.act { sim, s in sim.repay(&s, 0, me.loan) } }.buttonStyle(Quiet(small: true))
                }
            }
        }
    }

    private func service(_ me: Carrier) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Heading(text: "Service")
            HStack(spacing: 6) {
                ForEach(Service.allCases, id: \.rawValue) { style in
                    Chip(text: style.title, on: me.service == style) {
                        game.act { sim, s in
                            sim.setService(&s, 0, style)
                            return nil
                        }
                    }
                }
            }
            Text(me.service.about).font(.ui(14)).foregroundColor(Ink.soft).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func marketing(_ me: Carrier) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Heading(text: "Marketing", note: "\(game.money(Market.marketingCost(me.marketing))) a day")
            Flow {
                ForEach(0..<4, id: \.self) { level in
                    Chip(text: Market.marketingNames[level], on: me.marketing == level) {
                        game.act { sim, s in
                            sim.setMarketing(&s, 0, level)
                            return nil
                        }
                    }
                }
            }
            Text("More marketing means more people pick you over another airline at the same price.")
                .font(.ui(14)).foregroundColor(Ink.soft).fixedSize(horizontal: false, vertical: true)
        }
    }
}
