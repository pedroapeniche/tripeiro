import SwiftUI
import UniformTypeIdentifiers

enum PickTarget: String, Identifiable {
    case origin, destination
    var id: String { rawValue }
}

struct OpenRide: Identifiable {
    let journey: Journey
    let base: Date
    var id: String { journey.id }
}

struct ContentView: View {
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var location: LocationHelper
    @State private var useNow = true
    @State private var chosenDate = Date()
    @State private var picking: PickTarget?
    @State private var showFileImporter = false
    @State private var showLinkSheet = false
    @State private var showAbout = false
    @State private var showNotice = false
    @AppStorage("noticeAccepted") private var noticeAccepted = false
    @Environment(\.scenePhase) private var scenePhase
    @State private var showTimePicker = false
    @State private var ride: OpenRide?
    @State private var swapSpin = 0.0
    @State private var swapTick = 0

    var body: some View {
        TimelineView(.periodic(from: .now, by: 10)) { context in
            let now = context.date
            let when = useNow ? now : chosenDate
            let result = store.journeys(at: when)
            let base = TimeUtil.startOfDay(when)
            let ref: Int? = useNow ? TimeUtil.secondsSinceMidnight(now) : nil
            let accent = result.journeys.first.map { store.color($0.legs[0]) } ?? Theme.red

            ZStack(alignment: .top) {
                Theme.bg.ignoresSafeArea()
                RadialGradient(colors: [accent.opacity(0.55), accent.opacity(0.12), .clear],
                               center: .topTrailing, startRadius: 20, endRadius: 560)
                    .ignoresSafeArea()
                    .animation(.easeInOut(duration: 0.9), value: accent)

                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        header(now)
                        routeCard(result.journeys.first)
                        whenBar
                        Text(store.dayTypeLabel(when))
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(Theme.dim)
                            .padding(.leading, 4)

                        if let first = result.journeys.first {
                            NextCard(journey: first, now: ref, accent: accent,
                                     alsoDeps: result.journeys.dropFirst().filter { $0.group == first.group }.map { $0.dep }) {
                                ride = OpenRide(journey: first, base: base)
                            }
                            .padding(.top, 4)

                            if result.journeys.count > 1 {
                                Text("Depois")
                                    .font(.headline)
                                    .foregroundStyle(Theme.dim)
                                    .padding(.top, 8)
                                    .padding(.leading, 4)
                                VStack(spacing: 8) {
                                    ForEach(groupRuns(Array(result.journeys.dropFirst())), id: \.self) { run in
                                        DepartureGroup(journeys: run, now: ref) { j in
                                            ride = OpenRide(journey: j, base: base)
                                        }
                                    }
                                }
                            }
                        } else if let msg = result.message {
                            Text(msg)
                                .font(.body)
                                .foregroundStyle(Theme.dim)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .glassCard(padding: 20)
                        }

                        VStack(alignment: .leading, spacing: 6) {
                            HStack(spacing: 6) {
                                if store.checkingUpdates { ProgressView().controlSize(.mini) }
                                Text(store.checkingUpdates ? "A procurar horários novos…" : store.updateStatus)
                            }
                            Text("Horários planeados de \(TimeUtil.displayDate(store.data.feedStart)) a \(TimeUtil.displayDate(store.data.feedEnd)), sem atrasos em tempo real. Transbordo com pelo menos 2 min. Puxa para baixo para procurar horários novos.")
                            Button { showAbout = true } label: {
                                Text("App não oficial, sem ligação à Metro do Porto. Sobre a app ›").underline()
                            }
                            .buttonStyle(.plain)
                        }
                            .font(.footnote)
                            .foregroundStyle(Color.white.opacity(0.4))
                            .padding(.top, 12)
                            .padding(.horizontal, 4)
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 40)
                }
                .scrollIndicators(.hidden)
                .refreshable { await store.checkForUpdates(force: true) }
            }
        }
        .preferredColorScheme(.dark)
        .task { await store.checkForUpdates() }
        .onAppear { if !noticeAccepted { showNotice = true } }
        .alert("App não oficial", isPresented: $showNotice) {
            Button("Percebi") { noticeAccepted = true }
            Button("Sobre e privacidade") { noticeAccepted = true; showAbout = true }
        } message: {
            Text("O Trip(eiro) é feito por um utilizador do metro e não tem ligação à Metro do Porto, S.A., à ViaPorto nem à TMP / Andante. Mostra os horários planeados publicados pela Metro do Porto (dados: Metro do Porto, S.A.), sem atrasos nem perturbações. Em caso de dúvida, confirma nos canais oficiais.")
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await store.checkForUpdates() } }
        }
        .sheet(item: $picking) { target in
            StationPicker(title: target == .origin ? "De onde?" : "Para onde?",
                          selected: target == .origin ? store.origin : store.destination) { idx in
                if target == .origin { store.origin = idx } else { store.destination = idx }
            }
            .environmentObject(store)
            .environmentObject(location)
            .preferredColorScheme(.dark)
        }
        .sheet(item: $ride) { r in
            RideView(journey: r.journey, base: r.base)
                .environmentObject(store)
                .preferredColorScheme(.dark)
        }
        .sheet(isPresented: $showTimePicker) { timeSheet }
        .sheet(isPresented: $showAbout) { AboutView().preferredColorScheme(.dark) }
        .sheet(isPresented: $showLinkSheet) {
            LinkSheet().environmentObject(store).preferredColorScheme(.dark)
        }
        .fileImporter(isPresented: $showFileImporter, allowedContentTypes: [.zip]) { res in
            if case .success(let url) = res { store.importGTFS(fileURL: url) }
        }
        .alert("Horários", isPresented: Binding(get: { store.importMessage != nil },
                                                set: { if !$0 { store.importMessage = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(store.importMessage ?? "")
        }
        .overlay {
            if store.importing {
                ProgressView("A processar horários…")
                    .padding(24)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18))
            }
        }
    }

    /// Junta partidas seguidas que apanham o mesmo metro (mesmo `group`).
    private func groupRuns(_ js: [Journey]) -> [[Journey]] {
        var runs: [[Journey]] = []
        for j in js {
            if let last = runs.last?.last, last.group == j.group { runs[runs.count - 1].append(j) } else { runs.append([j]) }
        }
        return runs
    }

    // MARK: Cabeçalho

    private func header(_ now: Date) -> some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .lastTextBaseline, spacing: 0) {
                    Image("LogoT").resizable().scaledToFit().frame(height: 28).padding(.trailing, 1)
                    Text("rip").foregroundStyle(Color.white)
                    Text("(eiro)").foregroundStyle(Color.white)
                }
                .font(Theme.display(32))
                .accessibilityElement(children: .combine)
                Text(store.fareText ?? "Horários offline")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Theme.dim)
            }
            Spacer()
            Text(TimeUtil.hm(TimeUtil.secondsSinceMidnight(now)))
                .font(Theme.display(20, .bold))
                .monospacedDigit()
                .foregroundStyle(Theme.dim)
            menu
        }
        .padding(.top, 10)
    }

    private var menu: some View {
        Menu {
            Button { showAbout = true } label: { Label("Sobre a app", systemImage: "info.circle") }
            Divider()
            Button { showFileImporter = true } label: { Label("Importar GTFS (ficheiro)…", systemImage: "doc.zipper") }
            Button { Task { await store.checkForUpdates(force: true) } } label: {
                Label("Procurar horários novos", systemImage: "arrow.triangle.2.circlepath")
            }
        } label: {
            Image(systemName: "ellipsis")
                .font(.headline)
                .frame(width: 40, height: 40)
                .background(Circle().fill(Theme.fill))
        }
        .accessibilityLabel("Mais opções")
    }

    // MARK: Trajeto

    private func routeCard(_ next: Journey?) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                VStack(spacing: 0) {
                    Circle().strokeBorder(Color.white, lineWidth: 3).frame(width: 14, height: 14)
                    Rectangle().fill(Color.white.opacity(0.25)).frame(width: 2).frame(maxHeight: .infinity)
                    Circle().fill(Theme.red).frame(width: 14, height: 14)
                }
                .padding(.vertical, 22)

                VStack(spacing: 0) {
                    stationButton(label: "De", index: store.origin, target: .origin,
                                  lines: next.map { [store.pattern($0.legs[0]).route] })
                    Rectangle().fill(Theme.stroke).frame(height: 1)
                    stationButton(label: "Para", index: store.destination, target: .destination,
                                  lines: next.map { [store.pattern($0.legs[$0.legs.count - 1]).route] })
                }

                Button {
                    withAnimation(.spring(response: 0.45, dampingFraction: 0.7)) {
                        swapSpin += 180
                        store.swap()
                    }
                    swapTick += 1
                } label: {
                    Image(systemName: "arrow.up.arrow.down")
                        .font(.headline.weight(.bold))
                        .frame(width: 46, height: 46)
                        .background(Circle().fill(Color.white.opacity(0.1)))
                        .rotationEffect(.degrees(swapSpin))
                }
                .buttonStyle(.plain)
                .sensoryFeedback(.impact(weight: .medium), trigger: swapTick)
                .accessibilityLabel("Trocar origem e destino")
            }
            .fixedSize(horizontal: false, vertical: true)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    Pill(title: store.isFavorite ? "Guardado" : "Guardar",
                         systemImage: store.isFavorite ? "star.fill" : "star",
                         selected: store.isFavorite) {
                        store.toggleFavorite()
                    }
                    .sensoryFeedback(.selection, trigger: store.isFavorite)
                    ForEach(store.favorites.filter { $0 != store.currentPair }, id: \.self) { f in
                        Pill(title: f.replacingOccurrences(of: "→", with: " → ")) {
                            withAnimation(.snappy) { store.apply(favorite: f) }
                        }
                        .contextMenu {
                            Button(role: .destructive) { store.favorites.removeAll { $0 == f } } label: {
                                Label("Remover dos favoritos", systemImage: "trash")
                            }
                        }
                    }
                }
            }
        }
        .glassCard(padding: 14)
    }

    private func stationButton(label: String, index: Int, target: PickTarget, lines: [String]?) -> some View {
        Button { picking = target } label: {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(label).font(.caption.weight(.semibold)).foregroundStyle(Theme.dim)
                    Text(store.name(index))
                        .font(Theme.display(21, .bold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .contentTransition(.opacity)
                }
                Spacer(minLength: 0)
                HStack(spacing: 3) {
                    ForEach(lines ?? (index < store.linesAtStop.count ? store.linesAtStop[index] : []), id: \.self) { r in
                        LineBadge(route: store.data.routes[r], fallback: r, size: lines == nil ? 10 : 13)
                    }
                }
            }
            .frame(minHeight: 58)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: Quando

    private var whenBar: some View {
        HStack(spacing: 8) {
            Pill(title: "Agora", systemImage: "clock", selected: useNow) {
                withAnimation(.snappy) { useNow = true }
            }
            Pill(title: useNow ? "Outra hora" : TimeUtil.shortDateTime(chosenDate),
                 systemImage: "calendar", selected: !useNow) {
                if useNow { chosenDate = Date() }
                useNow = false
                showTimePicker = true
            }
            Spacer(minLength: 0)
            Pill(title: "Perto", systemImage: "location.fill") {
                location.request { loc in
                    if let i = store.nearestStop(lat: loc.coordinate.latitude, lon: loc.coordinate.longitude) {
                        withAnimation(.snappy) { store.origin = i }
                    }
                }
            }
            .accessibilityLabel("Origem na estação mais perto")
        }
    }

    private var timeSheet: some View {
        NavigationStack {
            VStack(spacing: 16) {
                DatePicker("Partir a partir de", selection: $chosenDate, displayedComponents: [.date, .hourAndMinute])
                    .datePickerStyle(.graphical)
                    .environment(\.locale, Locale(identifier: "pt_PT"))
                Spacer()
            }
            .padding()
            .navigationTitle("Quando queres sair?")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Feito") { showTimePicker = false }.fontWeight(.bold)
                }
                ToolbarItem(placement: .cancellationAction) {
                    Button("Agora") { useNow = true; showTimePicker = false }
                }
            }
        }
        .presentationDetents([.large])
        .preferredColorScheme(.dark)
    }
}
