import Foundation
import SwiftUI
import CryptoKit

@MainActor
final class Store: ObservableObject {
    @Published private(set) var data: MetroData
    @Published private(set) var router: Router
    @Published var origin: Int { didSet { persistSelection() } }
    @Published var destination: Int { didSet { persistSelection() } }
    @Published var favorites: [String] { didSet { UserDefaults.standard.set(favorites, forKey: Keys.favorites) } }
    @Published var importing = false
    @Published var importMessage: String?
    @Published var checkingUpdates = false
    @Published private(set) var lastCheck: Date? = UserDefaults.standard.object(forKey: "lastCheck") as? Date
    @Published private(set) var dataUpdatedAt: Date? = UserDefaults.standard.object(forKey: "dataUpdatedAt") as? Date

    /// Página da Metro com o link "GTFS Horários (para aplicações)".
    static let gtfsPage = URL(string: "https://www.metrodoporto.pt/pages/337")!
    static let gtfsFallback = URL(string: "https://www.metrodoporto.pt/metrodoporto/uploads/document/file/794/google_transit.zip")!
    /// SHA-256 do google_transit.zip incluído na app.
    static let bundledHash = "a80b753a9f462984f56ff25c7d165f42d5bda7ff38a3ddec1f1c95c1efcfa528"
    private var dataHash: String {
        get { UserDefaults.standard.string(forKey: Keys.dataHash) ?? Store.bundledHash }
        set { UserDefaults.standard.set(newValue, forKey: Keys.dataHash) }
    }

    /// Ordem alfabética das estações (índices em `data.stops`).
    @Published private(set) var sortedStops: [Int] = []
    /// Linhas que servem cada estação.
    @Published private(set) var linesAtStop: [[String]] = []

    private enum Keys {
        static let origin = "origin", destination = "destination", favorites = "favorites"
        static let gtfsURL = "gtfsURL"
        static let dataHash = "dataHash", dataUpdatedAt = "dataUpdatedAt", lastCheck = "lastCheck"
    }

    var gtfsURL: String {
        get { UserDefaults.standard.string(forKey: Keys.gtfsURL) ?? "" }
        set { UserDefaults.standard.set(newValue, forKey: Keys.gtfsURL); objectWillChange.send() }
    }

    init() {
        let d = Store.loadData()
        data = d
        router = Router(data: d)
        favorites = UserDefaults.standard.stringArray(forKey: Keys.favorites) ?? []
        let o = Store.index(of: UserDefaults.standard.string(forKey: Keys.origin), in: d) ?? Store.index(of: "Trindade", in: d) ?? 0
        let t = Store.index(of: UserDefaults.standard.string(forKey: Keys.destination), in: d) ?? Store.index(of: "Aeroporto", in: d) ?? min(1, d.stops.count - 1)
        origin = o
        destination = t
        rebuildIndexes()
    }

    // MARK: Dados

    private static var savedURL: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("metro.json")
    }

    private static func loadData() -> MetroData {
        let decoder = JSONDecoder()
        var bundled: MetroData?
        if let url = Bundle.main.url(forResource: "metro", withExtension: "json"),
           let raw = try? Data(contentsOf: url) {
            bundled = try? decoder.decode(MetroData.self, from: raw)
        }
        if let raw = try? Data(contentsOf: savedURL),
           let saved = try? decoder.decode(MetroData.self, from: raw),
           saved.feedEnd >= (bundled?.feedEnd ?? "") {
            return saved
        }
        if let b = bundled { return b }
        return MetroData(stops: [], routes: [:], patterns: [], trips: [:], calendar: [:], dates: [:],
                         fares: [:], fareRules: [:], feedStart: "", feedEnd: "")
    }

    private static func index(of name: String?, in d: MetroData) -> Int? {
        guard let name else { return nil }
        return d.stops.firstIndex { $0.name == name }
    }

    private func rebuildIndexes() {
        sortedStops = data.stops.indices.sorted {
            data.stops[$0].name.localizedStandardCompare(data.stops[$1].name) == .orderedAscending
        }
        var lines = [Set<String>](repeating: [], count: data.stops.count)
        for p in data.patterns { for s in p.stops where s < lines.count { lines[s].insert(p.route) } }
        linesAtStop = lines.map { set in
            set.sorted { (data.routes[$0]?.short ?? $0) < (data.routes[$1]?.short ?? $1) }
                .filter { !($0.hasPrefix("Bexp") && set.contains("B")) }
        }
    }

    private func persistSelection() {
        guard origin < data.stops.count, destination < data.stops.count else { return }
        UserDefaults.standard.set(data.stops[origin].name, forKey: Keys.origin)
        UserDefaults.standard.set(data.stops[destination].name, forKey: Keys.destination)
    }

    func name(_ i: Int) -> String { i < data.stops.count ? data.stops[i].name : "—" }

    // MARK: Viagens

    struct Result {
        var journeys: [Journey] = []
        var message: String?
    }

    func journeys(at date: Date) -> Result {
        guard !data.stops.isEmpty else { return Result(message: "Sem horários carregados.") }
        guard origin != destination else { return Result(message: "Escolhe estações diferentes.") }
        let key = TimeUtil.ymd(date)
        if key < data.feedStart || key > data.feedEnd {
            return Result(message: "Não há horários para \(TimeUtil.displayDate(key)). Os horários carregados vão de \(TimeUtil.displayDate(data.feedStart)) a \(TimeUtil.displayDate(data.feedEnd)). Importa um GTFS mais recente no menu ⋯.")
        }
        let base = TimeUtil.startOfDay(date)
        let list = router.plan(from: origin, to: destination, base: base, t0: TimeUtil.secondsSinceMidnight(date))
        return Result(journeys: list, message: list.isEmpty ? "Não há mais metros para este trajeto nas próximas horas." : nil)
    }

    /// "Horário de dia útil / sábado / domingo / feriado" para a data indicada.
    func dayTypeLabel(_ date: Date) -> String {
        let key = TimeUtil.ymd(date)
        let weekday = (TimeUtil.calendar.component(.weekday, from: date) + 5) % 7 // segunda = 0
        if weekday < 6, (data.dates[key] ?? []).contains(where: { $0.type == 1 }) {
            return "Horário de feriado (igual ao domingo)"
        }
        if weekday == 5 { return "Horário de sábado" }
        if weekday == 6 { return "Horário de domingo e feriados" }
        return "Horário de dia útil"
    }

    var fareText: String? {
        guard origin < data.stops.count, destination < data.stops.count else { return nil }
        let a = data.stops[origin].zone, b = data.stops[destination].zone
        guard let z = data.fareRules["\(a)|\(b)"] ?? data.fareRules["\(b)|\(a)"], let price = data.fares[z] else { return nil }
        return "Andante \(z) · " + String(format: "%.2f €", price).replacingOccurrences(of: ".", with: ",")
    }

    func swap() { let o = origin; origin = destination; destination = o }

    // MARK: Favoritos

    var currentPair: String { "\(name(origin))→\(name(destination))" }
    var isFavorite: Bool { favorites.contains(currentPair) }

    func toggleFavorite() {
        if isFavorite { favorites.removeAll { $0 == currentPair } } else { favorites.append(currentPair) }
    }

    func apply(favorite: String) {
        let parts = favorite.components(separatedBy: "→")
        guard parts.count == 2,
              let o = Store.index(of: parts[0], in: data),
              let t = Store.index(of: parts[1], in: data) else { return }
        origin = o; destination = t
    }

    // MARK: Estação mais perto

    func nearestStop(lat: Double, lon: Double) -> Int? {
        func dist(_ s: Stop) -> Double {
            let dLat = (s.lat - lat) * 111_320
            let dLon = (s.lon - lon) * 111_320 * cos(lat * .pi / 180)
            return dLat * dLat + dLon * dLon
        }
        return data.stops.indices.min { dist(data.stops[$0]) < dist(data.stops[$1]) }
    }

    func distance(to i: Int, lat: Double, lon: Double) -> Double {
        let s = data.stops[i]
        let dLat = (s.lat - lat) * 111_320
        let dLon = (s.lon - lon) * 111_320 * cos(lat * .pi / 180)
        return (dLat * dLat + dLon * dLon).squareRoot()
    }

    // MARK: Importar GTFS

    func importGTFS(fileURL: URL) {
        let scoped = fileURL.startAccessingSecurityScopedResource()
        defer { if scoped { fileURL.stopAccessingSecurityScopedResource() } }
        do {
            let raw = try Data(contentsOf: fileURL)
            process(raw)
        } catch {
            importMessage = "Não consegui abrir o ficheiro: \(error.localizedDescription)"
        }
    }

    func downloadGTFS() {
        guard let url = URL(string: gtfsURL.trimmingCharacters(in: .whitespaces)), url.scheme?.hasPrefix("http") == true else {
            importMessage = "Indica primeiro o link do GTFS (.zip)."
            return
        }
        importing = true
        importMessage = nil
        Task {
            do {
                let (raw, _) = try await URLSession.shared.data(from: url)
                process(raw)
            } catch {
                importing = false
                importMessage = "Falhou o download: \(error.localizedDescription)"
            }
        }
    }

    private func process(_ raw: Data, auto: Bool = false) {
        importing = !auto
        importMessage = nil
        let hash = Store.sha256(raw)
        Task.detached(priority: .userInitiated) {
            do {
                let new = try GTFSImporter.importZip(raw)
                let encoded = try JSONEncoder().encode(new)
                await MainActor.run {
                    try? encoded.write(to: Store.savedURL, options: .atomic)
                    self.install(new)
                    self.dataHash = hash
                    self.dataUpdatedAt = Date()
                    UserDefaults.standard.set(self.dataUpdatedAt, forKey: Keys.dataUpdatedAt)
                    self.importing = false
                    self.importMessage = "Horários atualizados: \(TimeUtil.displayDate(new.feedStart)) a \(TimeUtil.displayDate(new.feedEnd))."
                }
            } catch {
                await MainActor.run {
                    self.importing = false
                    if !auto { self.importMessage = error.localizedDescription }
                }
            }
        }
    }

    // MARK: Atualização automática a partir do site da Metro

    static func sha256(_ d: Data) -> String {
        SHA256.hash(data: d).map { String(format: "%02x", $0) }.joined()
    }

    /// Procura o link do GTFS na página da Metro (o número do ficheiro pode mudar).
    private static func findZipURL() async -> URL? {
        var req = URLRequest(url: gtfsPage)
        req.cachePolicy = .reloadIgnoringLocalCacheData
        req.timeoutInterval = 20
        guard let result = try? await URLSession.shared.data(for: req) else { return nil }
        let d = result.0
        guard let html = String(data: d, encoding: .utf8) ?? String(data: d, encoding: .isoLatin1),
              let re = try? NSRegularExpression(pattern: #"href=["']([^"']*google_transit[^"']*\.zip)["']"#, options: [.caseInsensitive]),
              let m = re.firstMatch(in: html, range: NSRange(html.startIndex..., in: html)),
              let r = Range(m.range(at: 1), in: html) else { return nil }
        let href = String(html[r]).replacingOccurrences(of: "&amp;", with: "&")
        return URL(string: href, relativeTo: gtfsPage)?.absoluteURL
    }

    /// Verifica se a Metro publicou horários novos. Sem `force`, só verifica de 12 em 12 horas.
    func checkForUpdates(force: Bool = false) async {
        // Tarefa independente: o "puxar para atualizar" do SwiftUI cancela a sua própria
        // tarefa quando o ecrã se redesenha, o que interrompia o download.
        await Task { await self.performCheck(force: force) }.value
    }

    private func performCheck(force: Bool) async {
        if checkingUpdates { return }
        if !force, let last = lastCheck, Date().timeIntervalSince(last) < 12 * 3600 { return }
        checkingUpdates = true
        defer { checkingUpdates = false }
        let zipURL = await Store.findZipURL() ?? Store.gtfsFallback
        do {
            var req = URLRequest(url: zipURL)
            req.cachePolicy = .reloadIgnoringLocalCacheData
            req.timeoutInterval = 60
            let (raw, resp) = try await URLSession.shared.data(for: req)
            guard (resp as? HTTPURLResponse)?.statusCode == 200, raw.count > 1000 else {
                if force { importMessage = "O site da Metro não respondeu como esperado. Tenta mais tarde." }
                return
            }
            lastCheck = Date()
            UserDefaults.standard.set(lastCheck, forKey: Keys.lastCheck)
            if Store.sha256(raw) == dataHash {
                if force { importMessage = "Já tens os horários mais recentes." }
                return
            }
            process(raw, auto: !force)
        } catch {
            if (error as? URLError)?.code == .cancelled { return }
            if force { importMessage = "Sem ligação ao site da Metro: \(error.localizedDescription)" }
        }
    }

    /// Texto do rodapé: "atualizados em … · verificado …".
    var updateStatus: String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "pt_PT")
        f.timeZone = TimeUtil.calendar.timeZone
        f.dateFormat = "d/MM/yyyy"
        var parts: [String] = []
        if let u = dataUpdatedAt { parts.append("Atualizados em \(f.string(from: u))") } else { parts.append("Horários incluídos na app") }
        if let c = lastCheck {
            f.dateFormat = TimeUtil.ymd(c) == TimeUtil.ymd(Date()) ? "'hoje às' HH:mm" : "d/MM 'às' HH:mm"
            parts.append("verificado \(f.string(from: c))")
        }
        return parts.joined(separator: " · ")
    }

    private func install(_ new: MetroData) {
        let o = name(origin), t = name(destination)
        data = new
        router = Router(data: new)
        origin = Store.index(of: o, in: new) ?? 0
        destination = Store.index(of: t, in: new) ?? min(1, new.stops.count - 1)
        rebuildIndexes()
    }
}
