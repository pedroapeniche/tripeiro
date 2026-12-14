import Foundation

// Formato compacto dos horários (gerado a partir do GTFS da Metro do Porto).

struct Stop: Codable, Hashable {
    let name: String
    let lat: Double
    let lon: Double
    let zone: String
}

struct Route: Codable, Hashable {
    let short: String
    let color: String
    let text: String
}

/// Sequência de paragens com tempos relativos (minutos desde a partida da 1.ª paragem).
struct Pattern: Codable, Hashable {
    let route: String
    let headsign: String
    let stops: [Int]
    let arr: [Int]
    let dwell: [Int]
}

struct ServiceCalendar: Codable, Hashable {
    let days: [Int]      // segunda ... domingo
    let start: String    // yyyymmdd
    let end: String
}

struct DateException: Codable, Hashable {
    let service: String
    let type: Int        // 1 = acrescenta, 2 = remove
}

struct MetroData: Codable {
    var stops: [Stop]
    var routes: [String: Route]
    var patterns: [Pattern]
    /// service_id -> [[índice do padrão, minuto de partida]]
    var trips: [String: [[Int]]]
    var calendar: [String: ServiceCalendar]
    var dates: [String: [DateException]]
    var fares: [String: Double]
    var fareRules: [String: String]
    var feedStart: String
    var feedEnd: String
}

// MARK: - Viagens calculadas

struct Leg: Hashable {
    let tripStart: Int       // segundos desde a meia-noite do dia de referência
    let pattern: Int
    let from: Int
    let to: Int
    let dep: Int
    let arr: Int
    let firstSeq: Int        // índice da paragem de entrada no padrão
    let lastSeq: Int         // índice da paragem de saída no padrão
}

struct Journey: Identifiable, Hashable {
    let legs: [Leg]
    /// Viagens com o mesmo `group` apanham o mesmo metro na troca e chegam à mesma hora.
    var group: Int = 0
    var dep: Int { legs.first?.dep ?? 0 }
    var arr: Int { legs.last?.arr ?? 0 }
    var minutes: Int { (arr - dep + 30) / 60 }
    var transfers: Int { max(0, legs.count - 1) }
    /// Minutos de espera na primeira troca (nil se a viagem é direta).
    var transferWait: Int? { legs.count > 1 ? max(0, (legs[1].dep - legs[0].arr) / 60) : nil }
    var id: String { "\(dep)-" + legs.map { "\($0.pattern)" }.joined(separator: "-") }
}

// MARK: - Utilidades de datas e horas

enum TimeUtil {
    static var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/Lisbon") ?? .current
        return c
    }

    static func ymd(_ date: Date) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d%02d%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    static func startOfDay(_ date: Date) -> Date { calendar.startOfDay(for: date) }

    static func secondsSinceMidnight(_ date: Date) -> Int {
        Int(date.timeIntervalSince(startOfDay(date)))
    }

    /// "08:05" ou "00:15 +1"
    static func hm(_ s: Int) -> String {
        let day = Int(floor(Double(s) / 86400))
        let r = ((s % 86400) + 86400) % 86400
        let base = String(format: "%02d:%02d", r / 3600, (r % 3600) / 60)
        return day > 0 ? base + " +1" : base
    }

    static func displayDate(_ ymd: String) -> String {
        guard ymd.count == 8 else { return ymd }
        let a = Array(ymd)
        return "\(String(a[6...7]))/\(String(a[4...5]))/\(String(a[0...3]))"
    }

    static func countdown(_ seconds: Int) -> String {
        let m = Int(ceil(Double(seconds) / 60))
        if m <= 0 { return "a partir" }
        if m < 60 { return "daqui a \(m) min" }
        return String(format: "daqui a %d h %02d", m / 60, m % 60)
    }
}
