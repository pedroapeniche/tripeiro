<p align="center"><img src="docs/icons/icon-192.png" width="96" alt="Ícone do Trip(eiro)"></p>

# Trip(eiro)

**As próximas partidas do Metro do Porto, as trocas e a hora a que chegas, num relance.**
Web app gratuita, instalável no ecrã principal, que funciona offline, sem publicidade e sem recolha de dados.

> ⚠️ **App não oficial.** Projeto pessoal e independente, **sem qualquer ligação à Metro do Porto, S.A.**, à ViaPorto ou à TMP / Andante. Dados: Metro do Porto, S.A. (GTFS público). Ver [NOTICE.md](NOTICE.md).

**▶︎ Web app:** https://pedroapeniche.github.io/tripeiro/ — o botão **📲 Instalar no telemóvel** explica, passo a passo, como pôr a app no ecrã principal do iPhone ou do Android.

## O que faz

- Escolhes **De** e **Para** e vês as **próximas partidas** com contagem decrescente e **hora de chegada**.
- **Trocas automáticas**, por exemplo D até à Trindade e depois B. Dá prioridade a menos trocas e conta 2 min mínimos para mudar de cais.
- **Todas as partidas da tua estação:** se vários D apanham o mesmo B na Trindade, aparecem todos, agrupados, com a **espera** de cada um.
- **Seguir viagem:** todas as paragens com as horas e o progresso previsto.
- Horários de **dia útil, sábado, domingo e feriados**, com a indicação de qual está a ser usado.
- **Favoritos**, estação **mais perto** (GPS no dispositivo) e preço **Andante** indicativo.
- **Funciona offline.** Os horários são **atualizados automaticamente** a partir do site da Metro.

## Estrutura

| Pasta | Conteúdo |
|---|---|
| `ios/` | App iOS nativa **experimental** (SwiftUI), sem manutenção ativa |
| `docs/` | Web app (PWA) servida pelo GitHub Pages |
| `docs/data/` | Horários convertidos (`metro.json`) e metadados (`meta.json`) |
| `tools/update_gtfs.py` | Descarrega o GTFS da Metro e converte para `metro.json` |
| `.github/workflows/` | Atualização diária dos horários |

## Como funciona o cálculo

1. **Connection Scan Algorithm** para encontrar a chegada mais cedo.
2. **Procura por rondas** (1 metro, 2 metros…) para escolher a viagem com **menos trocas** e, entre essas, a partida mais tardia.
3. Junta as partidas anteriores da origem que ainda apanham a mesma ligação.

## Atualização dos horários

O workflow `update-gtfs.yml` corre todos os dias. Procura o link "GTFS Horários (para aplicações)" em <https://www.metrodoporto.pt/pages/337>, compara o ficheiro (SHA-256) e, se mudou, regenera `docs/data/metro.json` e faz commit. O GitHub Pages publica a versão nova sozinho.

Manualmente: `python3 tools/update_gtfs.py` (ou `python3 tools/update_gtfs.py ficheiro.zip`).

## App iOS (experimental)

A versão principal é a **web app**. A pasta `ios/` tem uma versão nativa em SwiftUI, que fica como experiência e sem manutenção ativa. Acrescenta avisos locais ("sai na próxima / troca agora"). Para a usar:

1. Abre `ios/MetroPorto.xcodeproj` no Xcode 16 ou superior.
2. Compila sem assinatura:
   ```bash
   cd ios
   xcodebuild -project MetroPorto.xcodeproj -scheme MetroPorto -configuration Release -sdk iphoneos \
     -derivedDataPath build CODE_SIGNING_ALLOWED=NO CODE_SIGN_IDENTITY=""
   mkdir -p Payload && cp -R build/Build/Products/Release-iphoneos/MetroPorto.app Payload/ && zip -qr Tripeiro.ipa Payload
   ```
3. Instala o `Tripeiro.ipa` com AltStore ou SideStore. A app é assinada com **a tua própria Apple ID gratuita** e tem de ser renovada de 7 em 7 dias.

## Proteções e transparência

- Aviso de **app não oficial** no primeiro arranque, no rodapé e no ecrã "Sobre".
- **Fonte e data/hora da última atualização dos dados** sempre visíveis, como prevê o Reg. Delegado (UE) 2017/1926 (art. 8.º, n.º 3).
- Link permanente para a **informação oficial** (metrodoporto.pt) e indicação de que os horários são planeados.
- **Sem logótipos oficiais**: nome, ícone e design são originais.
- [Termos de utilização](TERMOS.md), [Privacidade](PRIVACY.md) e [aviso sobre dados e marcas](NOTICE.md).
- Botão **Reportar erro**, que abre uma issue já preenchida.

## Autor

Criado e desenvolvido por **Pedro Peniche** ([@pedroapeniche](https://github.com/pedroapeniche)), como projeto pessoal, com a ajuda do [Claude](https://claude.ai) (Anthropic).

## Apoiar

A app é e vai continuar grátis e sem anúncios. Se te dá jeito, podes [pagar-me um café ☕](https://revolut.me/pedroa9xti). Os donativos ajudam a pagar a conta de programador da Apple e a levar o Trip(eiro) à App Store.

## Licenças

- **Código:** [MIT](LICENSE).
- **Dados de horários:** pertencem à **Metro do Porto, S.A.** e não estão cobertos pela licença MIT. Ver [NOTICE.md](NOTICE.md).
- **Privacidade:** [PRIVACY.md](PRIVACY.md). Não há recolha de dados.
- **Termos de utilização:** [TERMOS.md](TERMOS.md).

Sugestões ou pedidos: abre uma issue.
