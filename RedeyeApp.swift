import SwiftUI

@main
struct RedeyeApp: App {
    @StateObject private var game = Game()
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            Root()
                .environmentObject(game)
                .environmentObject(game.chart)
                .preferredColorScheme(.dark)
                .onChange(of: phase) { _, now in
                    if now == .active { game.wake() } else { game.save() }
                }
        }
    }
}

/// Whichever screen the game is on, with the panels, questions and notices that can sit on top of it.
struct Root: View {
    @EnvironmentObject var game: Game

    var body: some View {
        ZStack {
            Ink.ground.ignoresSafeArea()
            if game.state != nil {
                MainScreen()
            } else if game.making {
                MakerScreen()
            } else {
                HangarScreen()
            }
            panel
            if let notice = game.notice { NoticeBar(text: notice) }
            if let question = game.question { QuestionBox(question: question) }
            if let done = game.catchUp { CatchUp(done: done) }
        }
        .font(.ui(16))
        .foregroundColor(Ink.text)
        .tint(Ink.dawn)
    }

    @ViewBuilder
    private var panel: some View {
        switch game.sheet {
        case .route(let id): RouteSheet(id: id)
        case .newRoute(let hub, let dest): NewRouteSheet(dest: dest, hub: hub).id(hub + dest)
        case .pick(let pick): PickSheet(pick: pick)
        case .airline(let id): AirlineSheet(id: id)
        case .me: MeSheet()
        case .livery:
            if let state = game.state {
                LiverySheet(livery: Binding(get: { game.state?.player.identity.paint ?? state.player.identity.paint }, set: { new in game.rename { $0.livery = new } }),
                            airline: state.player.identity.name, code: state.player.identity.code, badge: state.player.identity.badge,
                            photo: game.logo(state.id), close: { game.show(.me) })
            }
        case .away(let seconds, let profit, let passengers): AwaySheet(seconds: seconds, profit: profit, passengers: passengers)
        case nil: EmptyView()
        }
    }
}

/// A short message that shows for a moment near the bottom of the screen.
struct NoticeBar: View {
    let text: String

    var body: some View {
        VStack {
            Spacer()
            Text(text)
                .font(.ui(15, 600))
                .foregroundColor(Ink.text)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 18).padding(.vertical, 12)
                .glass(Capsule(), tint: Ink.ground.opacity(0.5))
                .padding(.horizontal, 24)
                .padding(.bottom, 96)
        }
        .transition(.opacity)
        .allowsHitTesting(false)
        .accessibilityAddTraits(.isStaticText)
    }
}

/// The game's own yes-or-no box.
struct QuestionBox: View {
    @EnvironmentObject var game: Game
    let question: Question

    var body: some View {
        ZStack {
            Color.black.opacity(0.55).ignoresSafeArea().onTapGesture { game.question = nil }
            VStack(alignment: .leading, spacing: 12) {
                Text(question.title).font(.head(25)).textCase(.uppercase)
                Text(question.detail).font(.ui(15)).foregroundColor(Ink.soft).fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 10) {
                    Button(question.yes) {
                        let action = question.action
                        game.question = nil
                        action()
                    }
                    .buttonStyle(Solid())
                    Button("Cancel") { game.question = nil }.buttonStyle(Quiet())
                }
                .padding(.top, 4)
            }
            .padding(22)
            .frame(maxWidth: 420, alignment: .leading)
            .glass(RoundedRectangle(cornerRadius: 30, style: .continuous), tint: Ink.ground.opacity(0.7))
            .padding(24)
        }
        .accessibilityAddTraits(.isModal)
    }
}

/// Shown while the game works out a long time away.
struct CatchUp: View {
    let done: Double

    var body: some View {
        ZStack {
            Ink.ground.opacity(0.94).ignoresSafeArea()
            VStack(alignment: .leading, spacing: 12) {
                Text("Catching up").font(.head(31)).textCase(.uppercase)
                Text("Working out what your airline did while you were away.").font(.ui(15)).foregroundColor(Ink.soft)
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Ink.line)
                        Capsule().fill(Ink.dawn).frame(width: max(8, geo.size.width * CGFloat(min(max(done, 0), 1))))
                    }
                }
                .frame(height: 8)
            }
            .frame(maxWidth: 360, alignment: .leading)
            .padding(30)
        }
    }
}
