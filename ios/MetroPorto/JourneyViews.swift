import SwiftUI

// MARK: - Cartão do próximo metro

struct NextCard: View {
    @EnvironmentObject private var store: Store
    let journey: Journey
    let now: Int?
    let accent: Color
    /// Outras partidas (mais tarde) que apanham o mesmo metro na troca.
    let alsoDeps: [Int]
    let onOpen: () -> Void

    init(journey: Journey, now: Int?, accent: Color, alsoDeps: [Int] = [], onOpen: @escaping () -> Void) {
        self.journey = journey
        self.now = now
        self.accent = accent
        self.alsoDeps = alsoDeps
        self.onOpen = onOpen
    }

    private var minutesLeft: Int? {
        guard let now else { return nil }
        let m = Int(ceil(Double(journey.dep - now) / 60))
        return m < 60 ? max(0, m) : nil
    }

    var body: some View {
        Button(action: onOpen) {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 8) {
                    ForEach(Array(journey.legs.enumerated()), id: \.offset) { _, leg in
                        LineBadge(route: store.route(leg), fallback: store.pattern(leg).route, size: 15)
                    }
                    Text(store.pattern(journey.legs[0]).headsign)
                        .font(.headline)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    Text("Próximo").font(.caption.weight(.bold)).foregroundStyle(Theme.dim)
                }

                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    if let m = minutesLeft {
                        Text(m == 0 ? "Já" : "\(m)")
                            .font(Theme.display(104))
                            .monospacedDigit()
                            .contentTransition(.numericText(value: Double(m)))
                            .animation(.snappy, value: m)
                        Text(m == 0 ? "a partir" : "min")
                            .font(Theme.display(30, .bold))
                            .foregroundStyle(Theme.dim)
                    } else {
                        TimeText(seconds: journey.dep, font: Theme.display(84))
                    }
                }
                .lineLimit(1)
                .minimumScaleFactor(0.6)

                JourneyStrip(journey: journey, showLabels: true)

                if !alsoDeps.isEmpty {
                    Label("Chegas à mesma hora se apanhares o \(store.route(journey.legs[0])?.short ?? "") das "
                          + alsoDeps.map { TimeUtil.hm($0) }.joined(separator: " · "),
                          systemImage: "clock.arrow.circlepath")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Theme.dim)
                }

                HStack(alignment: .top) {
                    stat("Parte", TimeUtil.hm(journey.dep))
                    Spacer()
                    stat("Chega", TimeUtil.hm(journey.arr))
                    Spacer()
                    stat("Duração", "\(journey.minutes) min")
                    Spacer()
                    stat("Trocas", journey.transfers == 0 ? "Direto" : "\(journey.transfers)")
                }

                HStack(spacing: 6) {
                    Image(systemName: "location.north.line.fill")
                    Text("Seguir viagem")
                }
                .font(.subheadline.weight(.bold))
                .frame(maxWidth: .infinity)
                .frame(height: 46)
                .background(Capsule().fill(Color.white))
                .foregroundStyle(Color.black)
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 30, style: .continuous)
                    .fill(LinearGradient(colors: [accent.opacity(0.42), Color.white.opacity(0.05)],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 30, style: .continuous)
                    .strokeBorder(accent.opacity(0.55), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .accessibilityHint("Abre o detalhe da viagem")
    }

    private func stat(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.caption).foregroundStyle(Theme.dim)
            Text(value).font(Theme.display(18, .bold)).monospacedDigit().lineLimit(1)
        }
    }
}

// MARK: - Diagrama da viagem (troços proporcionais ao tempo)

struct JourneyStrip: View {
    @EnvironmentObject private var store: Store
    let journey: Journey
    var showLabels = false
    var height: CGFloat = 10

    init(journey: Journey, showLabels: Bool = false, height: CGFloat = 10) {
        self.journey = journey
        self.showLabels = showLabels
        self.height = height
    }

    private struct Segment { let color: Color?; let seconds: Int }

    var body: some View {
        let segments = makeSegments()
        let total = Double(max(1, segments.reduce(0) { $0 + $1.seconds }))
        VStack(alignment: .leading, spacing: 8) {
            GeometryReader { geo in
                let gaps = CGFloat(max(0, segments.count - 1)) * 3
                HStack(spacing: 3) {
                    ForEach(Array(segments.enumerated()), id: \.offset) { _, s in
                        let w = max(6, (geo.size.width - gaps) * CGFloat(Double(s.seconds) / total))
                        if let c = s.color {
                            Capsule().fill(c).frame(width: w)
                        } else {
                            Capsule()
                                .strokeBorder(Color.white.opacity(0.45), style: StrokeStyle(lineWidth: 2, dash: [3, 3]))
                                .frame(width: w)
                        }
                    }
                }
            }
            .frame(height: height)

            if showLabels {
                HStack(spacing: 6) {
                    Text(store.name(journey.legs.first?.from ?? 0))
                    Spacer(minLength: 4)
                    if journey.legs.count > 1 {
                        Label(store.name(journey.legs[0].to), systemImage: "arrow.triangle.swap")
                            .labelStyle(.titleAndIcon)
                        Spacer(minLength: 4)
                    }
                    Text(store.name(journey.legs.last?.to ?? 0))
                }
                .font(.caption.weight(.medium))
                .foregroundStyle(Theme.dim)
                .lineLimit(1)
            }
        }
    }

    private func makeSegments() -> [Segment] {
        var out: [Segment] = []
        for (i, leg) in journey.legs.enumerated() {
            if i > 0 { out.append(Segment(color: nil, seconds: max(60, leg.dep - journey.legs[i - 1].arr))) }
            out.append(Segment(color: store.color(leg), seconds: max(60, leg.arr - leg.dep)))
        }
        return out
    }
}

// MARK: - Partidas seguintes

struct DepartureRow: View {
    @EnvironmentObject private var store: Store
    let journey: Journey
    let now: Int?
    let boxed: Bool

    init(journey: Journey, now: Int?, boxed: Bool = true) {
        self.journey = journey
        self.now = now
        self.boxed = boxed
    }

    var body: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                TimeText(seconds: journey.dep, font: Theme.display(24))
                if let now {
                    let m = Int(ceil(Double(journey.dep - now) / 60))
                    if m < 60 {
                        Text(m <= 0 ? "agora" : "\(m) min")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(store.color(journey.legs[0]))
                            .brightness(0.15)
                    }
                }
            }
            .frame(width: 82, alignment: .leading)

            VStack(alignment: .leading, spacing: 7) {
                HStack(spacing: 4) {
                    ForEach(Array(journey.legs.enumerated()), id: \.offset) { _, leg in
                        LineBadge(route: store.route(leg), fallback: store.pattern(leg).route, size: 11)
                    }
                    Text(journey.transferWait.map { "⇄ \(store.name(journey.legs[0].to)) · \($0) min" }
                         ?? store.pattern(journey.legs[0]).headsign)
                        .font(.caption)
                        .foregroundStyle(Theme.dim)
                        .lineLimit(1)
                }
                JourneyStrip(journey: journey, height: 5)
            }

            VStack(alignment: .trailing, spacing: 2) {
                TimeText(seconds: journey.arr, font: Theme.display(17))
                Text("\(journey.minutes) min").font(.caption).foregroundStyle(Theme.dim)
            }
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(boxed ? Theme.fill : Color.clear))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(boxed ? Theme.stroke : Color.clear))
        .contentShape(Rectangle())
    }
}

// MARK: - Grupo de partidas que apanham o mesmo metro

struct DepartureGroup: View {
    @EnvironmentObject private var store: Store
    let journeys: [Journey]
    let now: Int?
    let note: String?
    let onTap: (Journey) -> Void

    init(journeys: [Journey], now: Int?, note: String? = nil, onTap: @escaping (Journey) -> Void) {
        self.journeys = journeys
        self.now = now
        self.note = note
        self.onTap = onTap
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(journeys.enumerated()), id: \.element.id) { i, j in
                Button { onTap(j) } label: { DepartureRow(journey: j, now: now, boxed: false) }
                    .buttonStyle(.plain)
                if i < journeys.count - 1 {
                    Rectangle().fill(Theme.stroke).frame(height: 1).padding(.leading, 110)
                }
            }
            if journeys.count > 1, let j = journeys.first, j.legs.count > 1 {
                Label("Todos apanham o \(store.route(j.legs[1])?.short ?? "") das \(TimeUtil.hm(j.legs[1].dep)) em \(store.name(j.legs[0].to)) e chegam às \(TimeUtil.hm(j.arr))",
                      systemImage: "arrow.triangle.merge")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.dim)
                    .padding(.horizontal, 14)
                    .padding(.top, 2)
                    .padding(.bottom, note == nil ? 12 : 4)
            }
            if let note {
                Label(note, systemImage: "info.circle")
                    .font(.caption)
                    .foregroundStyle(Theme.dim)
                    .padding(.horizontal, 14)
                    .padding(.top, journeys.count > 1 ? 0 : 2)
                    .padding(.bottom, 12)
            }
        }
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Theme.fill))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Theme.stroke))
        .overlay(alignment: .leading) {
            if journeys.count > 1, let j = journeys.first {
                Capsule().fill(store.color(j.legs[0])).frame(width: 3).padding(.vertical, 16)
            }
        }
    }
}
