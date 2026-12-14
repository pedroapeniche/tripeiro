import SwiftUI

enum AppInfo {
    /// Endereço do repositório público (atualizar depois de criar o repositório no GitHub).
    static let repoURL = URL(string: "https://github.com/pedroapeniche/tripeiro")!
    static let dataPage = URL(string: "https://www.metrodoporto.pt/pages/337")!
    static var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
    }
}

/// Aviso legal, fonte dos dados e privacidade.
struct AboutView: View {
    @Environment(\.dismiss) private var dismiss

    init() {}

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(alignment: .lastTextBaseline, spacing: 0) {
                            Image("LogoT").resizable().scaledToFit().frame(height: 24).padding(.trailing, 1)
                            Text("rip").foregroundStyle(Color.white)
                            Text("(eiro)").foregroundStyle(Color.white)
                        }
                        .font(Theme.display(28))
                        Text("Versão \(AppInfo.version) · desenvolvido por Pedro Peniche").font(.footnote).foregroundStyle(Theme.dim)
                    }
                    .padding(.vertical, 4)
                }

                Section("App não oficial") {
                    Text("O Trip(eiro) é um projeto independente. Não é a app oficial da Metro do Porto e não tem qualquer ligação, patrocínio ou aprovação da Metro do Porto, S.A., da ViaPorto, da TMP / Andante ou de outra entidade de transportes.")
                    Text("\"Metro do Porto\", \"Andante\" e os nomes das linhas e estações pertencem aos respetivos titulares e são usados apenas para identificar o serviço. A app não usa logótipos oficiais.")
                }

                Section("Dados") {
                    Text("Os horários vêm do ficheiro GTFS público \"GTFS Horários (para aplicações)\" que a Metro do Porto disponibiliza no seu site. Dados: Metro do Porto, S.A.")
                    Link(destination: AppInfo.dataPage) { Label("Página de dados da Metro do Porto", systemImage: "link") }
                    Text("São horários planeados: não incluem atrasos, perturbações, obras ou alterações de última hora. Para informação oficial e em tempo real, consulta sempre os canais da Metro do Porto.")
                    Text("Os preços Andante mostrados são indicativos e vêm do mesmo ficheiro.")
                }

                Section("Privacidade") {
                    Text("A app não tem contas, não recolhe nem envia dados pessoais e não tem publicidade nem rastreamento.")
                    Text("A localização só é usada no teu telemóvel, quando tocas em \"Perto\", para escolher a estação mais próxima. Nunca sai do dispositivo.")
                    Text("Os trajetos favoritos ficam guardados apenas no telemóvel. A única ligação à internet é ao site da Metro do Porto, para descarregar horários novos.")
                }

                Section("Sem garantias") {
                    Text("A app é fornecida \"tal como está\", sem garantias de exatidão ou disponibilidade. Usa-a como apoio e confirma a informação nos canais oficiais antes de viagens importantes.")
                }

                Section("Código aberto") {
                    Text("O código é aberto (licença MIT). Sugestões ou pedidos: abre uma issue no repositório.")
                    Link(destination: AppInfo.repoURL) { Label("Repositório no GitHub", systemImage: "chevron.left.forwardslash.chevron.right") }
                }
            }
            .listStyle(.insetGrouped)
            .font(.subheadline)
            .navigationTitle("Sobre")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Fechar") { dismiss() } }
            }
        }
    }
}
