import SwiftUI

struct StationPicker: View {
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var location: LocationHelper
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""

    let title: String
    let selected: Int
    let onPick: (Int) -> Void

    init(title: String, selected: Int, onPick: @escaping (Int) -> Void) {
        self.title = title
        self.selected = selected
        self.onPick = onPick
    }

    private func fold(_ s: String) -> String {
        s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "pt_PT"))
    }

    private var filtered: [Int] {
        let q = fold(query.trimmingCharacters(in: .whitespaces))
        guard !q.isEmpty else { return store.sortedStops }
        return store.sortedStops.filter { fold(store.name($0)).contains(q) }
    }

    private var nearby: [Int] {
        guard query.isEmpty, let loc = location.location else { return [] }
        let lat = loc.coordinate.latitude, lon = loc.coordinate.longitude
        return Array(store.data.stops.indices
            .sorted { store.distance(to: $0, lat: lat, lon: lon) < store.distance(to: $1, lat: lat, lon: lon) }
            .prefix(3))
    }

    var body: some View {
        NavigationStack {
            List {
                if !nearby.isEmpty, let loc = location.location {
                    Section("Perto de ti") {
                        ForEach(nearby, id: \.self) { i in
                            row(i, distance: store.distance(to: i, lat: loc.coordinate.latitude, lon: loc.coordinate.longitude))
                        }
                    }
                } else if query.isEmpty && !location.denied {
                    Section {
                        Button {
                            location.request()
                        } label: {
                            Label("Mostrar estações perto de mim", systemImage: "location")
                        }
                    }
                }
                Section(query.isEmpty ? "Todas as estações" : "Resultados") {
                    ForEach(filtered, id: \.self) { i in row(i, distance: nil) }
                }
            }
            .listStyle(.insetGrouped)
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Procurar estação")
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Fechar") { dismiss() } }
            }
        }
    }

    private func row(_ i: Int, distance: Double?) -> some View {
        Button {
            onPick(i)
            dismiss()
        } label: {
            HStack(spacing: 10) {
                Text(store.name(i)).foregroundStyle(.primary)
                if i == selected {
                    Image(systemName: "checkmark").foregroundStyle(Color.accentColor).font(.footnote.weight(.bold))
                }
                Spacer()
                if let distance {
                    Text(distance < 1000 ? "\(Int(distance / 10) * 10) m" : String(format: "%.1f km", distance / 1000))
                        .font(.caption).foregroundStyle(.secondary).monospacedDigit()
                }
                HStack(spacing: 3) {
                    ForEach(i < store.linesAtStop.count ? store.linesAtStop[i] : [], id: \.self) { r in
                        LineBadge(route: store.data.routes[r], fallback: r, size: 11)
                    }
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct LinkSheet: View {
    @EnvironmentObject private var store: Store
    @Environment(\.dismiss) private var dismiss

    init() {}

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("https://…/google_transit.zip", text: $store.gtfsURL)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                } header: {
                    Text("Link do GTFS")
                } footer: {
                    Text("Cola o link direto para o ficheiro .zip publicado pela Metro do Porto. Fica guardado para as próximas atualizações.")
                }
                Section {
                    Button {
                        store.downloadGTFS()
                        dismiss()
                    } label: {
                        Label("Descarregar e atualizar", systemImage: "arrow.down.circle")
                    }
                    .disabled(store.gtfsURL.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .navigationTitle("Atualizar horários")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Fechar") { dismiss() } }
            }
        }
    }
}
