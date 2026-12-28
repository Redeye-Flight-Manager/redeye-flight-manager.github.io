import SwiftUI
import UIKit

/// The livery editor: the aircraft stays put at the top while the choices scroll under it.
struct LiverySheet: View {
    @Binding var livery: Livery
    let airline: String
    let code: String
    let badge: Badge
    var photo: UIImage?
    let close: () -> Void

    var body: some View {
        ZStack(alignment: .bottom) {
            Color.black.opacity(0.5).ignoresSafeArea().onTapGesture(perform: close)
            VStack(spacing: 0) {
                HStack(alignment: .center) {
                    Text("Livery").font(.head(27)).textCase(.uppercase).foregroundColor(Ink.text)
                    Spacer(minLength: 8)
                    Button("Done", action: close).buttonStyle(Solid(small: true))
                }
                .padding(.horizontal, 20).padding(.top, 18).padding(.bottom, 10)
                LiveryView(livery: livery, airline: airline, code: code, badge: badge, photo: photo)
                    .padding(.horizontal, 10).padding(.vertical, 6)
                    .background(Ink.deep.opacity(0.6), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .padding(.horizontal, 12)
                ScrollView {
                    LiveryControls(livery: $livery, airline: airline, badge: badge)
                        .padding(.horizontal, 20)
                        .padding(.top, 14)
                        .padding(.bottom, 44)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .scrollIndicators(.hidden)
                .scrollDismissesKeyboard(.interactively)
            }
            .frame(maxWidth: 620)
            .glass(UnevenRoundedRectangle(topLeadingRadius: 32, topTrailingRadius: 32, style: .continuous), tint: Ink.ground.opacity(0.74))
            .padding(.top, 56)
            .ignoresSafeArea(edges: .bottom)
        }
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }
}

/// Every choice in a livery: the paint scheme and its colours, the words along the side, the tail, and a name by the nose.
struct LiveryControls: View {
    @Binding var livery: Livery
    let airline: String
    let badge: Badge

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Heading(text: "Paint scheme")
            Flow {
                ForEach(Livery.schemeNames.indices, id: \.self) { i in
                    Chip(text: Livery.schemeNames[i], on: livery.scheme == i) { livery.scheme = i }
                }
            }
            colours("Body", \.body)
            if livery.scheme != 0 {
                colours("Scheme colour", \.accent)
                colours("Second colour", \.second)
            } else {
                colours("Winglets", \.accent)
            }
            colours("Tail", \.tail)
            colours("Engines", \.engine)

            Heading(text: "Words on the side")
            Lever(title: "Show words", on: livery.titleOn) { livery.titleOn.toggle() }
            if livery.titleOn {
                TypeLine(hint: airline.isEmpty ? "Your airline's name" : "Empty uses \(airline)", text: Binding(
                    get: { livery.title },
                    set: { livery.title = String($0.prefix(24)) }))
                choice("Lettering", Livery.faceNames, livery.titleFace) { livery.titleFace = $0 }
                choice("Size", Livery.sizeNames, livery.titleSize) { livery.titleSize = $0 }
                choice("Where", Livery.placeNames, livery.titlePlace) { livery.titlePlace = $0 }
                colours("Colour of the words", \.titleColour)
            }

            Heading(text: "Tail")
            choice("On the tail", Livery.tailNames, livery.tailMark) { livery.tailMark = $0 }
            Text("Badge puts your badge on the tail, or your own logo if you have chosen one.")
                .font(.ui(13)).foregroundColor(Ink.soft).fixedSize(horizontal: false, vertical: true)

            Heading(text: "Name by the nose", note: "if you like")
            TypeLine(hint: "City of Houston", text: Binding(
                get: { livery.name },
                set: { livery.name = String($0.prefix(20)) }))

            Button("Start again from the badge") { livery = Livery.standard(badge) }.buttonStyle(Quiet(small: true))
        }
    }

    /// The colours to pick one from, all in view so the one in use is never hidden.
    private func colours(_ label: String, _ path: WritableKeyPath<Livery, String>) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(label).font(.ui(13)).foregroundColor(Ink.soft)
            Flow(spacing: 4) {
                ForEach(Ink.swatches, id: \.self) { hex in
                    Swatch(hex: hex, on: livery[keyPath: path] == hex) { livery[keyPath: path] = hex }
                }
            }
        }
    }

    private func choice(_ label: String, _ names: [String], _ picked: Int, _ set: @escaping (Int) -> Void) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(label).font(.ui(13)).foregroundColor(Ink.soft)
            Flow {
                ForEach(names.indices, id: \.self) { i in
                    Chip(text: names[i], on: picked == i) { set(i) }
                }
            }
        }
    }
}

/// The aircraft on a dark card, for showing a livery among other things.
struct LiveryCard: View {
    let identity: Identity
    var photo: UIImage?

    var body: some View {
        LiveryView(livery: identity.paint, airline: identity.name, code: identity.code, badge: identity.badge, photo: photo)
            .padding(.horizontal, 8).padding(.vertical, 4)
            .frame(maxWidth: .infinity)
            .background(Ink.deep.opacity(0.6), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}
