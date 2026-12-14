import Foundation
import Compression

enum GTFSError: LocalizedError {
    case notZip, unsupported(String), missing(String), bad(String)
    var errorDescription: String? {
        switch self {
        case .notZip: return "O ficheiro não é um .zip válido."
        case .unsupported(let s): return "Formato do zip não suportado: \(s)."
        case .missing(let f): return "Falta o ficheiro \(f) no GTFS."
        case .bad(let s): return s
        }
    }
}

/// Lê um GTFS (.zip) e converte-o para o formato compacto da app.
enum GTFSImporter {

    static func importZip(_ data: Data) throws -> MetroData {
        let files = try unzip(data)
        func table(_ name: String, required: Bool = false) throws -> [[String: String]] {
            if let bytes = files[name] { return parseCSV(bytes) }
            if required { throw GTFSError.missing(name) }
            return []
        }
        return try compact(
            stops: table("stops.txt", required: true),
            routes: table("routes.txt", required: true),
            trips: table("trips.txt", required: true),
            stopTimes: table("stop_times.txt", required: true),
            calendar: table("calendar.txt"),
            calendarDates: table("calendar_dates.txt"),
            fareAttributes: table("fare_attributes.txt"),
            fareRules: table("fare_rules.txt"),
            feedInfo: table("feed_info.txt"))
    }

    // MARK: Zip (stored + deflate, sem ZIP64)

    static func unzip(_ data: Data) throws -> [String: [UInt8]] {
        let b = [UInt8](data)
        func u16(_ o: Int) -> Int { Int(b[o]) | Int(b[o + 1]) << 8 }
        func u32(_ o: Int) -> Int { u16(o) | u16(o + 2) << 16 }
        guard b.count >= 22 else { throw GTFSError.notZip }

        var eocd = -1
        var i = b.count - 22
        let stop = max(0, b.count - 22 - 65535)
        while i >= stop {
            if b[i] == 0x50 && b[i + 1] == 0x4B && b[i + 2] == 0x05 && b[i + 3] == 0x06 { eocd = i; break }
            i -= 1
        }
        guard eocd >= 0 else { throw GTFSError.notZip }
        let count = u16(eocd + 10)
        var p = u32(eocd + 16)

        var out: [String: [UInt8]] = [:]
        for _ in 0..<count {
            guard p + 46 <= b.count, u32(p) == 0x02014B50 else { throw GTFSError.notZip }
            let method = u16(p + 10)
            let csize = u32(p + 20)
            let usize = u32(p + 24)
            let nameLen = u16(p + 28), extraLen = u16(p + 30), commentLen = u16(p + 32)
            let local = u32(p + 42)
            let rawName = String(decoding: b[(p + 46)..<(p + 46 + nameLen)], as: UTF8.self)
            p += 46 + nameLen + extraLen + commentLen

            let name = rawName.split(separator: "/").last.map(String.init) ?? rawName
            guard name.hasSuffix(".txt"), local + 30 <= b.count else { continue }
            let start = local + 30 + u16(local + 26) + u16(local + 28)
            guard start + csize <= b.count else { throw GTFSError.notZip }
            let src = Array(b[start..<(start + csize)])

            switch method {
            case 0:
                out[name] = src
            case 8:
                out[name] = try inflate(src, size: usize)
            default:
                throw GTFSError.unsupported("método \(method)")
            }
        }
        return out
    }

    private static func inflate(_ src: [UInt8], size: Int) throws -> [UInt8] {
        if size == 0 { return [] }
        guard !src.isEmpty else { throw GTFSError.notZip }
        var dst = [UInt8](repeating: 0, count: size)
        let written = src.withUnsafeBufferPointer { s in
            dst.withUnsafeMutableBufferPointer { d in
                compression_decode_buffer(d.baseAddress!, size, s.baseAddress!, s.count, nil, COMPRESSION_ZLIB)
            }
        }
        guard written == size else { throw GTFSError.bad("Não consegui descomprimir o zip.") }
        return dst
    }

    // MARK: CSV

    static func parseCSV(_ bytes: [UInt8]) -> [[String: String]] {
        var rows: [[String]] = []
        var row: [String] = []
        var field: [UInt8] = []
        var inQuotes = false
        var i = (bytes.count >= 3 && bytes[0] == 0xEF && bytes[1] == 0xBB && bytes[2] == 0xBF) ? 3 : 0
        let n = bytes.count

        func endField() {
            row.append(String(decoding: field, as: UTF8.self).trimmingCharacters(in: .whitespaces))
            field.removeAll(keepingCapacity: true)
        }
        func endRow() {
            endField()
            if !(row.count == 1 && row[0].isEmpty) { rows.append(row) }
            row = []
        }

        while i < n {
            let c = bytes[i]
            if inQuotes {
                if c == 0x22 {
                    if i + 1 < n && bytes[i + 1] == 0x22 { field.append(0x22); i += 1 } else { inQuotes = false }
                } else { field.append(c) }
            } else if c == 0x22 {
                inQuotes = true
            } else if c == 0x2C {
                endField()
            } else if c == 0x0A || c == 0x0D {
                if c == 0x0D && i + 1 < n && bytes[i + 1] == 0x0A { i += 1 }
                endRow()
            } else {
                field.append(c)
            }
            i += 1
        }
        if !field.isEmpty || !row.isEmpty { endRow() }

        guard let header = rows.first else { return [] }
        return rows.dropFirst().map { r in
            var d: [String: String] = [:]
            for (k, key) in header.enumerated() { d[key] = k < r.count ? r[k] : "" }
            return d
        }
    }

    // MARK: Conversão

    private static func seconds(_ t: String) -> Int {
        let parts = t.split(separator: ":").compactMap { Int($0) }
        guard parts.count >= 2 else { return 0 }
        return parts[0] * 3600 + parts[1] * 60 + (parts.count > 2 ? parts[2] : 0)
    }

    static func compact(stops: [[String: String]], routes: [[String: String]], trips: [[String: String]],
                        stopTimes: [[String: String]], calendar: [[String: String]],
                        calendarDates: [[String: String]], fareAttributes: [[String: String]],
                        fareRules: [[String: String]], feedInfo: [[String: String]]) throws -> MetroData {

        let usable = stops.filter { ($0["location_type"] ?? "").isEmpty || $0["location_type"] == "0" }
        let sorted = usable.sorted {
            ($0["stop_name"] ?? "").localizedStandardCompare($1["stop_name"] ?? "") == .orderedAscending
        }
        var index: [String: Int] = [:]
        var S: [Stop] = []
        for s in sorted {
            guard let id = s["stop_id"] else { continue }
            index[id] = S.count
            S.append(Stop(name: s["stop_name"] ?? id, lat: Double(s["stop_lat"] ?? "") ?? 0,
                          lon: Double(s["stop_lon"] ?? "") ?? 0, zone: s["zone_id"] ?? ""))
        }

        var R: [String: Route] = [:]
        for r in routes {
            guard let id = r["route_id"] else { continue }
            let short = (r["route_short_name"] ?? "").isEmpty ? id : r["route_short_name"]!
            let color = (r["route_color"] ?? "").isEmpty ? "888888" : r["route_color"]!
            let text = (r["route_text_color"] ?? "").isEmpty ? "FFFFFF" : r["route_text_color"]!
            R[id] = Route(short: short, color: "#" + color, text: "#" + text)
        }

        var tripInfo: [String: [String: String]] = [:]
        for t in trips { if let id = t["trip_id"] { tripInfo[id] = t } }

        var byTrip: [String: [[String: String]]] = [:]
        for r in stopTimes { if let id = r["trip_id"] { byTrip[id, default: []].append(r) } }

        var patternIndex: [String: Int] = [:]
        var P: [Pattern] = []
        var T: [String: [[Int]]] = [:]
        for (tid, rowsUnsorted) in byTrip {
            guard let t = tripInfo[tid], let route = t["route_id"], let service = t["service_id"] else { continue }
            let rows = rowsUnsorted.sorted { (Int($0["stop_sequence"] ?? "") ?? 0) < (Int($1["stop_sequence"] ?? "") ?? 0) }
            guard let first = rows.first else { continue }
            let t0 = seconds((first["departure_time"] ?? "").isEmpty ? (first["arrival_time"] ?? "") : first["departure_time"]!)
            var st: [Int] = [], arr: [Int] = [], dwell: [Int] = []
            var valid = true
            for r in rows {
                guard let sid = r["stop_id"], let si = index[sid] else { valid = false; break }
                let a = seconds((r["arrival_time"] ?? "").isEmpty ? (r["departure_time"] ?? "") : r["arrival_time"]!) - t0
                let d = seconds((r["departure_time"] ?? "").isEmpty ? (r["arrival_time"] ?? "") : r["departure_time"]!) - t0
                st.append(si); arr.append(Int((Double(a) / 60).rounded())); dwell.append(Int((Double(d - a) / 60).rounded()))
            }
            guard valid, st.count >= 2 else { continue }
            let headsign = t["trip_headsign"] ?? ""
            let key = "\(route)|\(headsign)|\(st)|\(arr)|\(dwell)"
            let pi: Int
            if let existing = patternIndex[key] { pi = existing } else {
                pi = P.count
                patternIndex[key] = pi
                P.append(Pattern(route: route, headsign: headsign, stops: st, arr: arr, dwell: dwell))
            }
            T[service, default: []].append([pi, Int((Double(t0) / 60).rounded())])
        }
        guard !P.isEmpty else { throw GTFSError.bad("O GTFS não tem viagens utilizáveis.") }

        let dayKeys = ["monday", "tuesday", "wednesday", "thursday", "friday", "saturday", "sunday"]
        var C: [String: ServiceCalendar] = [:]
        for c in calendar {
            guard let id = c["service_id"] else { continue }
            C[id] = ServiceCalendar(days: dayKeys.map { Int(c[$0] ?? "0") ?? 0 },
                                    start: c["start_date"] ?? "", end: c["end_date"] ?? "")
        }
        var CD: [String: [DateException]] = [:]
        for c in calendarDates {
            guard let d = c["date"], let s = c["service_id"] else { continue }
            CD[d, default: []].append(DateException(service: s, type: Int(c["exception_type"] ?? "") ?? 0))
        }
        var F: [String: Double] = [:]
        for f in fareAttributes { if let id = f["fare_id"] { F[id] = Double(f["price"] ?? "") ?? 0 } }
        var FR: [String: String] = [:]
        for r in fareRules {
            guard let id = r["fare_id"] else { continue }
            FR["\(r["origin_id"] ?? "")|\(r["destination_id"] ?? "")"] = id
        }

        let allDates = (C.values.flatMap { [$0.start, $0.end] } + Array(CD.keys)).filter { !$0.isEmpty }.sorted()
        let info = feedInfo.first
        let start = (info?["feed_start_date"]).flatMap { $0.isEmpty ? nil : $0 } ?? allDates.first ?? ""
        let end = (info?["feed_end_date"]).flatMap { $0.isEmpty ? nil : $0 } ?? allDates.last ?? ""

        return MetroData(stops: S, routes: R, patterns: P, trips: T, calendar: C, dates: CD,
                         fares: F, fareRules: FR, feedStart: start, feedEnd: end)
    }
}
