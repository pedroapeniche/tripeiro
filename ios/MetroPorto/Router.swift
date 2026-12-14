import Foundation

/// Planeamento de viagens com o Connection Scan Algorithm (CSA).
/// Usa os horários de ontem (viagens depois da meia-noite), hoje e amanhã.
final class Router {
    private struct Connection {
        let from: Int, to: Int, dep: Int, arr: Int, trip: Int, seq: Int
    }
    private struct TripInstance {
        let pattern: Int, start: Int
    }
    private final class Network {
        let byDep: [Connection]
        let byArr: [Connection]
        let trips: [TripInstance]
        init(byDep: [Connection], byArr: [Connection], trips: [TripInstance]) {
            self.byDep = byDep; self.byArr = byArr; self.trips = trips
        }
    }

    let data: MetroData
    let minTransfer = 120 // segundos
    private var cache: [String: Network] = [:]

    init(data: MetroData) { self.data = data }

    func services(on date: Date) -> Set<String> {
        let key = TimeUtil.ymd(date)
        let weekday = (TimeUtil.calendar.component(.weekday, from: date) + 5) % 7 // segunda = 0
        var active = Set<String>()
        for (sv, c) in data.calendar where key >= c.start && key <= c.end && weekday < c.days.count && c.days[weekday] == 1 {
            active.insert(sv)
        }
        for e in data.dates[key] ?? [] {
            if e.type == 1 { active.insert(e.service) } else { active.remove(e.service) }
        }
        // No GTFS da Metro o expresso B não é retirado nos feriados; acompanha o serviço normal da linha B.
        if data.trips["BexpU"] != nil && !active.contains("BU") { active.remove("BexpU") }
        return active
    }

    private func network(for base: Date) -> Network {
        let key = TimeUtil.ymd(base)
        if let n = cache[key] { return n }
        var trips: [TripInstance] = []
        var conns: [Connection] = []
        for off in -1...1 {
            guard let day = TimeUtil.calendar.date(byAdding: .day, value: off, to: base) else { continue }
            for sv in services(on: day) {
                for t in data.trips[sv] ?? [] where t.count == 2 && t[0] < data.patterns.count {
                    let p = data.patterns[t[0]]
                    let start = t[1] * 60 + off * 86400
                    let id = trips.count
                    trips.append(TripInstance(pattern: t[0], start: start))
                    for i in stride(from: 0, to: p.stops.count - 1, by: 1) {
                        conns.append(Connection(from: p.stops[i], to: p.stops[i + 1],
                                                dep: start + (p.arr[i] + p.dwell[i]) * 60,
                                                arr: start + p.arr[i + 1] * 60,
                                                trip: id, seq: i))
                    }
                }
            }
        }
        let byDep = conns.sorted { $0.dep != $1.dep ? $0.dep < $1.dep : $0.arr < $1.arr }
        let byArr = conns.sorted { $0.arr != $1.arr ? $0.arr > $1.arr : $0.dep > $1.dep }
        let n = Network(byDep: byDep, byArr: byArr, trips: trips)
        if cache.count > 4 { cache.removeAll() }
        cache[key] = n
        return n
    }

    /// Hora de chegada mais cedo ao destino saindo da origem a partir de t0.
    private func earliestArrival(_ n: Network, from o: Int, to t: Int, at t0: Int) -> Int? {
        let C = n.byDep
        var S = [Int](repeating: Int.max, count: data.stops.count)
        var boarded = Set<Int>()
        S[o] = t0
        var lo = 0, hi = C.count
        while lo < hi { let m = (lo + hi) / 2; if C[m].dep < t0 { lo = m + 1 } else { hi = m } }
        let limit = t0 + 20 * 3600
        var i = lo
        while i < C.count {
            let c = C[i]
            if c.dep > S[t] || c.dep > limit { break }
            let reachable = S[c.from] != Int.max && S[c.from] + (c.from == o ? 0 : minTransfer) <= c.dep
            if boarded.contains(c.trip) || reachable {
                boarded.insert(c.trip)
                if c.arr < S[c.to] { S[c.to] = c.arr }
            }
            i += 1
        }
        return S[t] == Int.max ? nil : S[t]
    }

    /// Viagem que chega até A com o MENOR número de troços (trocas) e, entre essas,
    /// a partida mais tardia. Funciona por rondas: ronda k = no máximo k metros.
    private func latestDeparture(_ n: Network, from o: Int, to t: Int, arriveBy A: Int, notBefore t0: Int) -> [Leg]? {
        struct Hop { let enter: Connection; let exit: Connection; let round: Int }
        let C = n.byArr
        let count = data.stops.count
        var prevL = [Int](repeating: Int.min, count: count)
        prevL[t] = A
        var rounds: [[Int: Hop]] = [[:]]

        var lo = 0, hi = C.count
        while lo < hi { let m = (lo + hi) / 2; if C[m].arr > A { lo = m + 1 } else { hi = m } }

        for k in 1...5 {
            var L = prevL
            var hops = rounds[k - 1]
            var exitOf = [Int: Connection]()
            var i = lo
            while i < C.count {
                let c = C[i]
                if c.arr < t0 { break }
                i += 1
                if c.dep < t0 { continue }
                let ok = prevL[c.to] != Int.min && c.arr + (c.to == t ? 0 : minTransfer) <= prevL[c.to]
                if exitOf[c.trip] != nil || ok {
                    if exitOf[c.trip] == nil { exitOf[c.trip] = c }
                    if c.dep > L[c.from], let ex = exitOf[c.trip] {
                        L[c.from] = c.dep
                        hops[c.from] = Hop(enter: c, exit: ex, round: k)
                    }
                }
            }
            rounds.append(hops)

            if L[o] != Int.min && L[o] >= t0 {
                var legs: [Leg] = []
                var s = o
                var r = k
                while s != t && r > 0 {
                    guard let h = rounds[r][s] else { return nil }
                    let trip = n.trips[h.enter.trip]
                    legs.append(Leg(tripStart: trip.start, pattern: trip.pattern, from: h.enter.from, to: h.exit.to,
                                    dep: h.enter.dep, arr: h.exit.arr, firstSeq: h.enter.seq, lastSeq: h.exit.seq + 1))
                    s = h.exit.to
                    r = h.round - 1
                }
                return s == t ? legs : nil
            }
            prevL = L
        }
        return nil
    }

    /// Metros que saem da origem mais cedo que `legs[0]` e ainda apanham o mesmo 2.º troço
    /// (ex.: vários D para o mesmo B na Trindade). Devolve o 1.º troço alternativo de cada um.
    private func earlierFirstLegs(_ n: Network, from o: Int, legs: [Leg], notBefore q: Int) -> [Leg] {
        guard legs.count >= 2 else { return [] }
        let f = legs[0], s = legs[1]
        let C = n.byDep
        var lo = 0, hi = C.count
        while lo < hi { let m = (lo + hi) / 2; if C[m].dep < q { lo = m + 1 } else { hi = m } }
        var seen = Set<Int>()
        var out: [Leg] = []
        var i = lo
        while i < C.count && C[i].dep < f.dep {
            let c = C[i]
            i += 1
            guard c.from == o, !seen.contains(c.trip) else { continue }
            seen.insert(c.trip)
            let trip = n.trips[c.trip]
            let p = data.patterns[trip.pattern]
            var k = c.seq + 1
            while k < p.stops.count {
                if p.stops[k] == f.to {
                    let arr = trip.start + p.arr[k] * 60
                    if arr + minTransfer <= s.dep {
                        out.append(Leg(tripStart: trip.start, pattern: trip.pattern, from: o, to: f.to,
                                       dep: c.dep, arr: arr, firstSeq: c.seq, lastSeq: k))
                    }
                    break
                }
                k += 1
            }
        }
        return out
    }

    /// Próximas viagens de `o` para `t`, a partir de t0 segundos depois da meia-noite de `base`.
    func plan(from o: Int, to t: Int, base: Date, t0: Int, limit: Int = 7) -> [Journey] {
        guard o != t, o < data.stops.count, t < data.stops.count else { return [] }
        let n = network(for: base)
        var out: [Journey] = []
        var q = t0
        var group = 0
        // Troca com mais de 1 h de espera = só de manhã (rede fechada à noite): não é opção.
        func sane(_ legs: [Leg]) -> Bool {
            legs.indices.dropFirst().allSatisfy { legs[$0].dep - legs[$0 - 1].arr <= 3600 }
        }
        for _ in 0..<(limit * 3) where group < limit {
            guard let A = earliestArrival(n, from: o, to: t, at: q),
                  let legs = latestDeparture(n, from: o, to: t, arriveBy: A, notBefore: q),
                  let first = legs.first else { break }
            let from = q
            q = first.dep + 1
            guard sane(legs) else { continue }
            // Cada partida da origem tem a sua linha; as que apanham o mesmo metro partilham o grupo.
            for alt in earlierFirstLegs(n, from: o, legs: legs, notBefore: from) {
                var variant = legs
                variant[0] = alt
                if sane(variant) { out.append(Journey(legs: variant, group: group)) }
            }
            out.append(Journey(legs: legs, group: group))
            group += 1
        }
        return out
    }

    /// Paragens de um troço, com a hora em cada uma.
    func stops(of leg: Leg) -> [(stop: Int, time: Int)] {
        let p = data.patterns[leg.pattern]
        guard leg.firstSeq <= leg.lastSeq, leg.lastSeq < p.stops.count else { return [] }
        return (leg.firstSeq...leg.lastSeq).map { s -> (stop: Int, time: Int) in
            let minutes = s == leg.firstSeq ? p.arr[s] + p.dwell[s] : p.arr[s]
            return (stop: p.stops[s], time: leg.tripStart + minutes * 60)
        }
    }
}
