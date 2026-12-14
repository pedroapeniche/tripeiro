# Aviso: app não oficial, dados e marcas

## Não oficial

O **Trip(eiro)** é um projeto pessoal, independente e gratuito. **Não é a app oficial da Metro do Porto** e não tem qualquer ligação, parceria, patrocínio ou aprovação da Metro do Porto, S.A., da ViaPorto, da TMP / Andante ou de qualquer outra entidade de transportes.

O projeto não tem publicidade, não vende nada e não recolhe dados.

## Origem dos dados

- **Fonte:** ficheiro GTFS público "GTFS Horários (para aplicações)", disponibilizado pela Metro do Porto em <https://www.metrodoporto.pt/pages/337>.
- **Titular:** Metro do Porto, S.A. Os dados pertencem à Metro do Porto, S.A. e **não estão cobertos pela licença MIT** deste repositório.
- **Indicação da fonte e da data:** a web app e a app iOS mostram sempre a fonte dos dados e a data/hora da sua última atualização, como prevê o Regulamento Delegado (UE) 2017/1926 (art. 8.º, n.º 3) para a reutilização de dados de viagens.
- **Tratamento:** o ficheiro é convertido, sem alterar o conteúdo dos horários, num formato mais compacto (`docs/data/metro.json`) pelo script `tools/update_gtfs.py`. Uma tarefa automática verifica todos os dias se a Metro publicou uma versão nova.
- **Limitações:** são horários **planeados**. Não incluem atrasos, perturbações, obras nem alterações de última hora. Os preços Andante são indicativos. Para informação oficial e em tempo real, consulta sempre os canais da Metro do Porto.

## Marcas e nomes

"Metro do Porto", "Andante", os nomes das linhas e das estações e as cores das linhas pertencem aos respetivos titulares. São usados apenas para **identificar** o serviço a que os horários se referem (uso descritivo). O projeto **não usa logótipos oficiais** nem se apresenta como oficial. O nome e o ícone do Trip(eiro) são originais.

## Sugestões e pedidos

Sugestões, correções ou pedidos de alteração: abre uma issue neste repositório.

## Sem garantias

O software e a informação são fornecidos "tal como estão", sem garantias de exatidão, atualidade ou disponibilidade (ver `LICENSE`). Usa o Trip(eiro) como apoio e confirma a informação nos canais oficiais antes de viagens importantes.
