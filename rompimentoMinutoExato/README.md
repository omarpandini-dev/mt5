# Rompimento do candle de horário exato — MetaTrader 5

O expert aguarda o fechamento do candle do horário escolhido e opera somente a favor do corpo desse candle:

- **Positivo (fechamento > abertura):** envia somente Buy Stop, um tick acima da máxima.
- **Negativo (fechamento < abertura):** envia somente Sell Stop, um tick abaixo da mínima.
- **Doji (fechamento = abertura):** não envia ordens naquele dia.

A pendente só abre posição quando o preço alcança o nível de rompimento. O indicador marca somente o nível correspondente à direção permitida; doji não mostra nível. Quando detecta a primeira execução, inclusive parcial, o expert cancela qualquer saldo pendente do setup. Não rearma após stop ou alvo. **Às 17:00 do servidor, por padrão, cancela as pendentes e solicita o fechamento a mercado das posições do próprio símbolo/magic.** Depois desse horário, bloqueia novas entradas no dia.

## Arquivos e instalação

- `RompimentoMinutoExato_Expert.ex5`: copie para `MQL5/Experts/rompimentoMinutoExato`.
- `RompimentoMinutoExato_Indicador.ex5`: copie para `MQL5/Indicators/rompimentoMinutoExato`.
- Os `.mq5` são os fontes. Para recompilá-los com F7, mantenha `RompimentoMinutoExato_Comum.mqh` na mesma pasta de cada fonte.

Encontre a pasta do terminal em **Arquivo > Abrir Pasta de Dados**. Atualize o Navegador e anexe o expert ao gráfico do ativo. Ative a negociação algorítmica. O indicador é opcional: o expert calcula seus próprios níveis e funciona sozinho. Configure os mesmos dias, horário e período em ambos.

## Parâmetros

| Parâmetro | Padrão | Significado |
|---|---|---|
| `PeriodoCandle` | `PERIOD_M1` | Período do candle de referência; independente do gráfico. `PERIOD_CURRENT` usa o período do gráfico. |
| `HoraCandle` | `10` | Hora de abertura do candle no servidor da corretora. |
| `MinutoCandle` | `15` | Minuto de abertura do candle no servidor da corretora. |
| `NegociarSegunda` … `NegociarSexta` | `true` | Permite ou impede novas ordens em cada dia. Sábado e domingo ficam desabilitados. |
| `Lotes` | `1.0` | Volume, respeitando mínimo, máximo e passo do símbolo. |
| `StopPontos` | `500.0` | Distância do stop em relação à entrada solicitada. |
| `AlvoPontos` | `50.0` | Distância do alvo em relação à entrada solicitada. |
| `UnidadePontos` | `RME_PONTOS_PRECO` | Distância direta na cotação: 500 = diferença de preço de 500. `RME_PONTOS_MT5` multiplica por `_Point`. |
| `NumeroMagico` | `2026112201` | Identificador das ordens do expert. |
| `HoraZeragem` | `17` | Somente no expert: hora da zeragem diária no servidor da corretora. |
| `MinutoZeragem` | `0` | Somente no expert: minuto da zeragem diária. |
| `HistoricoDias` | `60` | Somente no indicador: dias corridos de níveis exibidos. |

O deslocamento das entradas é sempre **um tick negociável** (`SYMBOL_TRADE_TICK_SIZE`), independentemente de `UnidadePontos`. Stops e alvos são arredondados para fora até o tick válido. O desvio efetivo depende desse arredondamento e do preço executado pela corretora; SL e TP são enviados junto com as pendentes e calculados a partir do preço solicitado.

## Exemplo

Com M1, hora 10 e minuto 15, o expert acompanha o candle iniciado às 10:15 e aguarda 10:16. Com máxima 130.000, mínima 129.900 e tick de 5:

- Se fechar positivo: somente compra em 130.005, stop 129.505 e alvo 130.055.
- Se fechar negativo: somente venda em 129.895, stop 130.395 e alvo 129.845.
- Se fechar doji: nenhuma ordem.

O exemplo usa os padrões de 500/50 **pontos do preço**. Com `_Point=0,01`, a opção de pontos MT5 transforma 500 em distância de 5 e 50 em distância de 0,50.

## Funcionamento diário

- O horário segue o servidor, sem conversão automática para Brasília. Use período intradiário e um horário que exista no histórico desse período. Em M5, por exemplo, 10:15 normalmente existe; 10:16 normalmente não. Um candle vizinho nunca substitui o escolhido.
- Mantenha o expert ligado **antes de o candle fechar**. O envio ocorre no primeiro tick válido disponível na barra imediatamente seguinte. Se anexado depois do fechamento, se essa janela passar ou se o nível da direção escolhida já tiver sido rompido antes do envio, o dia é ignorado. O rompimento do lado oposto não impede a entrada permitida. Em gaps, não envia uma entrada a mercado para perseguir o preço.
- Há no máximo **uma tentativa de enviar uma única pendente por dia, conta, servidor, símbolo e magic**. Essa reserva é persistida antes do envio. Doji também reserva o dia, sem enviar ordem. Rejeição, falta de margem, timeout ou cancelamento manual não geram nova tentativa naquele dia. A execução da ordem consome a operação diária, mesmo que a posição encerre logo depois.
- Histórico de ordens/negócios e variável global do terminal bloqueiam reentrada após reinício. Sem acesso ao histórico, não abre novas ordens. Uma única pendente pode ser recuperada após reconexão se corresponder à direção e ao preço do candle fechado e tiver sido criada após seu fechamento. Pares da versão anterior, ordens incompatíveis ou sem candle confirmado são cancelados; o dia não é rearmado.
- Antes de armar, bloqueia o setup se houver qualquer ordem ou posição no símbolo, inclusive manual ou de outro robô. Só cancela ordens do próprio símbolo/magic. Use uma única instância por símbolo/magic e mantenha o identificador estável; a reserva não coordena terminais ou computadores diferentes.
- As pendentes expiram no horário de zeragem (17:00 por padrão) quando `SPECIFIED` estiver disponível; caso contrário, usam validade `DAY` e o expert solicita o cancelamento na zeragem. A validade diária pode terminar antes conforme a sessão. Se o símbolo só aceitar GTC, o setup não é enviado. Ordens antigas também são canceladas na manutenção.
- No horário da zeragem e depois dele, cancela todas as pendentes do próprio símbolo/magic e fecha suas posições a mercado, tanto compradas quanto vendidas, identificando cada ticket. Não fecha posições manuais ou de outros robôs. Não envia novas entradas após o limite, inclusive se o candle de referência fechar nesse horário ou depois dele.
- A checagem da zeragem ocorre nos ticks, na inicialização e no timer de um segundo. No timer, usa o horário estimado do servidor (`TimeTradeServer`), permitindo detectar o limite mesmo sem tick novo do ativo. A execução depende de o terminal estar ativo/conectado, negociação permitida e mercado disponível; o preço de fechamento será o executado pelo servidor, sem garantia de execução exatamente às 17:00:00. Com validade `DAY`, o cancelamento às 17:00 também depende do expert ativo.
- Rejeições na zeragem são tentadas novamente a partir do segundo seguinte. Resultado incerto, timeout ou solicitação aceita ainda sem execução impõem espera de 30 segundos antes de reavaliar; uma ordem de fechamento ainda ativa impede solicitação duplicada para a mesma posição. Fechamento parcial mantém a tentativa sobre o saldo. Posições vencidas de dias anteriores também são fechadas após reconexão, mesmo antes das 17:00 do novo dia e em dias sem novas operações habilitadas.
- Falhas de cancelamento são repetidas nos próximos ticks e a cada segundo. Respostas tardias após timeout também são limpas enquanto o expert continuar ativo.
- Ao remover, recompilar ou alterar parâmetros do expert, ele tenta cancelar suas pendentes. A remoção não fecha posições abertas; para a zeragem diária funcionar, o expert precisa continuar ativo. Uma posição remanescente bloqueia o próximo setup. Em símbolos cuja regra diária apague SL/TP, essa regra da corretora também se aplica às posições.
- A distância mínima da corretora e a validade da solicitação da direção escolhida são verificadas antes do envio. O robô ignora o dia se as distâncias forem incompatíveis; não afasta a entrada de um tick para fazer a corretora aceitá-la.

**Execução parcial:** ao detectar execução, o expert tenta cancelar o saldo pendente. Esse cancelamento exige terminal conectado e negociação permitida; o saldo ainda pode executar antes de o cancelamento ser confirmado. O expert não desfaz execuções já ocorridas.

O indicador mostra apenas o nível teórico da direção permitida depois do fechamento, até terminar o dia, inclusive após o expert operar ou ignorar o setup. Não mostra nível para doji, não lê posições e não envia ordens. Prefira o gráfico no mesmo período do candle; em gráficos maiores, o desenho começa na primeira barra cuja abertura seja posterior ou igual ao fechamento da referência.

## Validação

Os dois programas foram compilados no MetaEditor instalado com **0 erros e 0 avisos**. Os arquivos `.compile.log` registram o resultado.

Execute os testes locais com Node.js:

```powershell
node .\rompimentoMinutoExato\tests\smoke.mjs
```

São 62 cenários sobre corpos de funções extraídos dos fontes de produção, com adaptação de declarações e referências para JavaScript e APIs MT5 simuladas. Cobrem direção do candle, doji, rompimento somente do lado escolhido, calendário, preço/tick, SL/TP, expiração, volume, horário de envio, falhas, execução parcial, histórico, recuperação de pendente única, limpeza de pares antigos, persistência e virada de dia. Incluem zeragem no limite das 17:00, compra/venda, múltiplos tickets, proteção de posições externas, timer sem tick novo, bloqueio de entrada tardia, reconexão, rejeição, timeout, fechamento parcial e prevenção de pedidos duplicados enquanto há fechamento ativo. Eles não enviam ordens reais e não substituem o Testador de Estratégias.

Recompile usando:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\rompimentoMinutoExato\tools\compile.ps1
# Ou informe outra instalacao:
powershell -NoProfile -ExecutionPolicy Bypass -File .\rompimentoMinutoExato\tools\compile.ps1 -MetaEditor 'C:\caminho\MetaEditor64.exe'
```

O Strategy Tester e a execução em demo **não foram executados nesta entrega**. Para validar a integração da corretora, escolha **Cada tick baseado em ticks reais**, o contrato correto e datas com histórico disponível. Confira:

1. Nenhuma pendente antes de fechar o candle escolhido; depois, somente Buy Stop em candle positivo ou Sell Stop em candle negativo, exatamente um tick fora da máxima/mínima. Doji sem ordem.
2. Compra e venda em dias distintos, sempre a favor do candle; rompimento oposto sem entrada e ausência de reentrada após SL/TP.
3. Dias desabilitados, horário sem candle e inicialização tardia sem entrada.
4. Stops/alvos de 500/50 na unidade escolhida e símbolos com ticks diferentes.
5. Expiração sem execução, rejeição da ordem única, execução parcial, reconexão com pendente válida e cancelamento de pares antigos.
6. Indicador e expert com parâmetros iguais, conferindo os preços na Janela de Dados e no diário.
7. Às 17:00 do servidor: cancelamento de pendente no book e fechamento de posição aberta, sem novas entradas; repetir com posição comprada, vendida e reconexão após o horário.
