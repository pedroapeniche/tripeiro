import SwiftUI
import UserNotifications

/// Vista "Seguir viagem": linha do tempo das paragens com a posição prevista pelo horário.
struct RideView: View {
    @EnvironmentObject private var store: Store
    @Environment(\.dismiss) private var dismiss
    let journey: Journey
    let base: Date
    @State private var notice: String?
    @State private var noticeTick = 0

    init(journey: Journey, base: Date) {
        self.journey = journey
        self.base = base
    }

    var body: some View {
        NavigationStack {
            TimelineView(.periodic(from: .now, by: 5)) { ctx in
                let nowS = Int(ctx.date.timeIntervalSince(base))
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        status(nowS)
                        JourneyStrip(journey: journey, showLabels: true, height: 12)

                        ForEach(Array(journey.legs.enumerated()), id: \.offset) { i, leg in
                            legBlock(leg, nowS: nowS)
                            if i < journey.legs.count - 1 {
                                transferBlock(from: leg, to: journey.legs[i + 1])
                            }
                        }

                        Button { scheduleAlerts() } label: {
                            HStack(spacing: 8) {
                                Image(systemName: "bell.badge.fill")
                                Text("Avisa-me para sair e trocar")
                            }
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .frame(height: 52)
                            .background(Capsule().fill(Color.white))
                            .foregroundStyle(Color.black)
                        }
                        .buttonStyle(.plain)
                        .sensoryFeedback(.success, trigger: noticeTick)

                        if let notice {
                            Text(notice).font(.footnote).foregroundStyle(Theme.dim)
                        }
                    }
                    .padding(20)
                }
                .scrollIndicators(.hidden)
                .background(Theme.bg.ignoresSafeArea())
            }
            .navigationTitle("\(store.name(journey.legs.first?.from ?? 0)) → \(store.name(journey.legs.last?.to ?? 0))")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: { Image(systemName: "xmark") }
                        .accessibilityLabel("Fechar")
                }
            }
        }
        .presentationDragIndicator(.visible)
    }

    // MARK: Estado

    private func status(_ nowS: Int) -> some View {
        let (title, subtitle): (String, String) = {
            if nowS < journey.dep {
                let m = Int(ceil(Double(journey.dep - nowS) / 60))
                return (m <= 1 ? "A partir" : (m < 90 ? "Parte em \(m) min" : "Parte às \(TimeUtil.hm(journey.dep))"),
                        "Às \(TimeUtil.hm(journey.dep)) em \(store.name(journey.legs[0].from)) · chegas às \(TimeUtil.hm(journey.arr))")
            } else if nowS < journey.arr {
                let m = Int(ceil(Double(journey.arr - nowS) / 60))
                return ("Chegas em \(m) min", "Chegada prevista às \(TimeUtil.hm(journey.arr)) em \(store.name(journey.legs.last!.to))")
            } else {
                return ("Chegaste", "Chegada prevista às \(TimeUtil.hm(journey.arr))")
            }
        }()
        return VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(Theme.display(40))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .contentTransition(.numericText())
                .animation(.snappy, value: title)
            Text(subtitle).font(.subheadline).foregroundStyle(Theme.dim)
        }
    }

    // MARK: Troço

    private func legBlock(_ leg: Leg, nowS: Int) -> some View {
        let color = store.color(leg)
        let stops = store.router.stops(of: leg)
        let nextIdx = stops.firstIndex { $0.time > nowS }
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                LineBadge(route: store.route(leg), fallback: store.pattern(leg).route, size: 15)
                Text("direção \(store.pattern(leg).headsign)").font(.headline)
                Spacer()
                Text("\(max(0, stops.count - 1)) paragens").font(.caption).foregroundStyle(Theme.dim)
            }
            VStack(spacing: 0) {
                ForEach(Array(stops.enumerated()), id: \.offset) { k, s in
                    let passed = s.time <= nowS
                    let edge = k == 0 || k == stops.count - 1
                    let isNext = k == nextIdx && nowS >= leg.dep - 60
                    HStack(spacing: 12) {
                        ZStack {
                            VStack(spacing: 0) {
                                Rectangle().fill(k == 0 ? Color.clear : color.opacity(passed ? 0.35 : 1)).frame(width: 4)
                                Rectangle().fill(k == stops.count - 1 ? Color.clear : color.opacity(passed && k + 1 < stops.count && stops[k + 1].time <= nowS ? 0.35 : 1)).frame(width: 4)
                            }
                            Circle()
                                .fill(passed ? color : Theme.bg)
                                .frame(width: edge ? 16 : 11, height: edge ? 16 : 11)
                                .overlay(Circle().strokeBorder(color, lineWidth: 3))
                            if isNext {
                                Circle().strokeBorder(Color.white, lineWidth: 2).frame(width: 24, height: 24)
                            }
                        }
                        .frame(width: 26)

                        Text(store.name(s.stop))
                            .font(edge || isNext ? .headline : .subheadline)
                            .foregroundStyle(passed && !edge ? Theme.dim : Color.white)
                            .lineLimit(1)
                        Spacer()
                        Text(TimeUtil.hm(s.time))
                            .font(.subheadline.weight(edge || isNext ? .bold : .regular))
                            .monospacedDigit()
                            .foregroundStyle(passed && !edge ? Theme.dim : Color.white)
                    }
                    .frame(height: 36)
                }
            }
        }
        .glassCard(padding: 16, radius: 24)
    }

    private func transferBlock(from a: Leg, to b: Leg) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "arrow.triangle.swap").font(.headline)
            Text("Troca em \(store.name(a.to)) para a linha \(store.route(b)?.short ?? "") · \(max(0, (b.dep - a.arr) / 60)) min de espera")
                .font(.subheadline.weight(.semibold))
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(store.color(b).opacity(0.22)))
    }

    // MARK: Avisos

    private func scheduleAlerts() {
        var items: [Notifier.Reminder] = []
        let first = journey.legs[0]
        items.append(.init(at: base.addingTimeInterval(TimeInterval(first.dep - 180)),
                           title: "Metro às \(TimeUtil.hm(first.dep)) em \(store.name(first.from))",
                           body: "Linha \(store.route(first)?.short ?? "") direção \(store.pattern(first).headsign). Sai daqui a 3 min."))
        for (i, leg) in journey.legs.enumerated() where i < journey.legs.count - 1 {
            let next = journey.legs[i + 1]
            items.append(.init(at: base.addingTimeInterval(TimeInterval(leg.arr - 90)),
                               title: "Prepara-te para trocar em \(store.name(leg.to))",
                               body: "Apanha a linha \(store.route(next)?.short ?? "") direção \(store.pattern(next).headsign) às \(TimeUtil.hm(next.dep))."))
        }
        let last = journey.legs[journey.legs.count - 1]
        items.append(.init(at: base.addingTimeInterval(TimeInterval(last.arr - 120)),
                           title: "Estás quase em \(store.name(last.to))",
                           body: "Chegada prevista às \(TimeUtil.hm(last.arr)). Prepara-te para sair."))
        Task { @MainActor in
            let n = await Notifier.schedule(items)
            if let n {
                notice = n == 0 ? "Os avisos desta viagem já passaram." : "Combinado: \(n) aviso\(n > 1 ? "s" : "") agendado\(n > 1 ? "s" : ""), mesmo com a app fechada."
                noticeTick += 1
            } else {
                notice = "As notificações estão desligadas. Ativa-as em Definições › Trip(eiro)."
            }
        }
    }
}

enum Notifier {
    struct Reminder {
        let at: Date
        let title: String
        let body: String
    }

    /// Devolve o número de avisos agendados, ou nil se não houver autorização.
    static func schedule(_ items: [Reminder]) async -> Int? {
        let center = UNUserNotificationCenter.current()
        let granted = (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
        guard granted else { return nil }
        center.removeAllPendingNotificationRequests()
        var count = 0
        for (i, item) in items.enumerated() {
            let interval = item.at.timeIntervalSinceNow
            guard interval > 1 else { continue }
            let content = UNMutableNotificationContent()
            content.title = item.title
            content.body = item.body
            content.sound = .default
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: false)
            let request = UNNotificationRequest(identifier: "ride.\(i)", content: content, trigger: trigger)
            if (try? await center.add(request)) != nil { count += 1 }
        }
        return count
    }
}
