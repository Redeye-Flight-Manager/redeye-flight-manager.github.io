import SwiftUI

/// The game once an airline is open. The top bar and the tab bar are glass and float over whatever is
/// underneath: the map, or a page that scrolls beneath them. On a wide screen the map stays on the left
/// and the other tabs open beside it.
struct MainScreen: View {
    @EnvironmentObject var game: Game

    var body: some View {
        GeometryReader { geo in
            let wide = geo.size.width >= 900
            if wide && game.tab != .map {
                HStack(spacing: 0) {
                    MapScreen()
                    page
                        .frame(width: min(480, geo.size.width * 0.42))
                        .background(Ink.ground.ignoresSafeArea())
                        .overlay(Rectangle().fill(Ink.line).frame(width: 1).ignoresSafeArea(), alignment: .leading)
                }
            } else {
                page
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            TopBar().padding(.horizontal, 12).padding(.top, 2).padding(.bottom, 6)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            TabBar().padding(.horizontal, 18).padding(.top, 6).padding(.bottom, 2)
        }
        .background(Ink.ground.ignoresSafeArea())
    }

    @ViewBuilder
    private var page: some View {
        switch game.tab {
        case .map: MapScreen()
        case .routes: RoutesScreen()
        case .planner: PlannerScreen()
        case .money: MoneyScreen()
        case .league: LeagueScreen()
        }
    }
}

/// The airline's badge and name, the date and time, the cash in hand and the speed of the clock.
struct TopBar: View {
    @EnvironmentObject var game: Game

    var body: some View {
        if let state = game.state {
            HStack(spacing: 10) {
                Button { game.show(.me) } label: {
                    HStack(spacing: 9) {
                        BadgeView(badge: state.player.identity.badge, code: state.player.identity.code, size: 36, photo: game.logo(of: state.player))
                        VStack(alignment: .leading, spacing: 0) {
                            Text(state.player.identity.name).font(.ui(16, 600)).foregroundColor(Ink.text).lineLimit(1)
                            Text("\(Clock.dateText(state.time)) \u{00B7} \(Clock.timeText(state.time))").font(.ui(12)).foregroundColor(Ink.soft).lineLimit(1)
                        }
                    }
                }
                .buttonStyle(Bare())
                .accessibilityLabel("Airline and settings")
                Spacer(minLength: 4)
                Text(state.rules.unlimitedMoney ? "No limit" : game.money(state.player.cash))
                    .font(.head(20))
                    .foregroundColor(state.player.cash < 0 && !state.rules.unlimitedMoney ? Ink.rose : Ink.text)
                    .lineLimit(1)
                Button { game.nextSpeed() } label: {
                    Text("\(game.speed)\u{00D7}")
                        .font(.ui(14, 700))
                        .foregroundColor(game.speed > 1 ? Ink.dark : Ink.text)
                        .frame(minWidth: 44)
                        .padding(.vertical, 8)
                        .padding(.horizontal, 4)
                        .background(game.speed > 1 ? Ink.dawn : Ink.raised, in: Capsule())
                }
                .buttonStyle(Bare())
                .accessibilityLabel("Clock speed \(game.speed) times. Tap to change.")
            }
            .padding(.leading, 8)
            .padding(.trailing, 8)
            .padding(.vertical, 7)
            .glass(Capsule())
        }
    }
}

/// The game's row of tabs: a glass bar floating at the bottom.
struct TabBar: View {
    @EnvironmentObject var game: Game

    var body: some View {
        let rivals = game.state?.rules.rivals ?? true
        HStack(spacing: 2) {
            ForEach(Tab.allCases, id: \.rawValue) { tab in
                let on = game.tab == tab
                Button { game.tab = tab } label: {
                    VStack(spacing: 3) {
                        Image(systemName: tab == .league && !rivals ? "checklist" : tab.symbol).font(.system(size: 18, weight: .semibold))
                        Text(tab == .league && !rivals ? "Goals" : tab.title).font(.ui(11, 600))
                    }
                    .foregroundColor(on ? Ink.dawn : Ink.text.opacity(0.78))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 7)
                    .background(on ? Ink.raised : Color.clear, in: Capsule())
                }
                .buttonStyle(Bare())
                .accessibilityLabel(tab.title)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(5)
        .glass(Capsule())
    }
}

/// A page of the game that scrolls: a column of cards, kept to a readable width.
struct Page<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) { content }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .frame(maxWidth: 640, alignment: .leading)
                .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .overlay(alignment: .top) { Page.fade(up: true) }
        .overlay(alignment: .bottom) { Page.fade(up: false) }
    }

    /// What scrolls under the glass bars fades into the page colour, so the bars stay easy to read.
    static func fade(up: Bool) -> some View {
        LinearGradient(stops: [.init(color: Ink.ground, location: 0), .init(color: Ink.ground.opacity(0.8), location: 0.45), .init(color: Ink.ground.opacity(0), location: 1)],
                       startPoint: up ? .top : .bottom, endPoint: up ? .bottom : .top)
            .frame(height: 14)
            .ignoresSafeArea(edges: up ? .top : .bottom)
            .allowsHitTesting(false)
    }
}
