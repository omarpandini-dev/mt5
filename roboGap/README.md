# RoboGap — MetaTrader 5

Expert Advisor para operar o retorno do gap de abertura do mini-índice. Use no gráfico do contrato desejado, em período intradiário (por exemplo, M5).

## Regras

- Referências: abertura do D1 atual e fechamento do último D1 concluído do mesmo símbolo, fornecidos pela corretora. Na segunda-feira, normalmente compara com sexta-feira. Não usa preço de ajuste nem outro contrato.
- Gap mínimo: diferença direta de preços, inclusive o limite. Com `GapMinimoPontos=500`, abertura 500 pontos ou mais abaixo prepara compra; 500 ou mais acima prepara venda. Gap menor não opera.
- `idAMercado=true`: envia ordem a mercado no primeiro tick disponível enquanto o primeiro candle do dia ainda está em formação. Para entrar próximo da abertura, mantenha o EA ligado antes dela. Se anexado após esse candle, não entra naquele dia.
- `idAMercado=false`: espera fechar o primeiro candle do período do gráfico. Compra quando o último negócio superar sua máxima por um tick; vende quando ficar um tick abaixo da mínima. Na ausência de Last, usa Bid. Ao detectar o rompimento, envia ordem a mercado, sem ordem pendente. Se ligado depois e o preço já estiver além do nível, pode entrar naquele momento.
- `NegociarSegunda` a `NegociarSexta`: cada parâmetro habilita entradas no respectivo dia. A referência é o dia da barra D1 da corretora. Com `false`, o robô ignora o setup daquele dia; a proteção de posições abertas continua ativa. Sábado e domingo não são negociados.
- `AlvoFechamentoAnterior=true`: TP no fechamento do último D1 concluído. Se já estiver no lado errado da entrada ou próximo demais segundo a corretora, descarta o dia.
- `AlvoFechamentoAnterior=false`: TP a `AlvoPontos` da cotação de entrada.
- SL obrigatório a `StopPontos` da cotação de entrada. Não inicializa com stop zero ou negativo. Preços são arredondados ao tick negociável, para fora da distância solicitada. O preço efetivo de execução pode diferir da cotação usada no cálculo.
- Uma tentativa de entrada por dia, símbolo e número mágico. Mesmo rejeição, timeout ou execução parcial não gera reenvio naquele dia. Histórico e variável persistente do terminal evitam repetir após reiniciar. Não troca de direção durante o dia.
- Bloqueia entrada se houver qualquer posição ou ordem ativa no símbolo, inclusive manual. Use apenas uma instância por combinação de conta, símbolo e número mágico.
- Setup de rompimento vale somente no D1 atual. Não há horário adicional de encerramento: posição permanece até SL/TP, inclusive de um dia para outro se não sair.

O primeiro candle é a primeira barra intradiária com abertura dentro do D1 atual. Horários e sessões seguem o servidor/histórico da corretora. Prefira períodos alinhados à abertura, como M1 ou M5.

## Parâmetros padrão

| Parâmetro | Padrão | Uso |
|---|---:|---|
| `Lotes` | 1 | Volume aceito pelo contrato |
| `GapMinimoPontos` | 500 | Gap mínimo em pontos do índice |
| `idAMercado` | true | Entrada imediata; false aguarda rompimento |
| `NegociarSegunda` | true | Permite entradas na segunda-feira |
| `NegociarTerca` | true | Permite entradas na terça-feira |
| `NegociarQuarta` | true | Permite entradas na quarta-feira |
| `NegociarQuinta` | true | Permite entradas na quinta-feira |
| `NegociarSexta` | true | Permite entradas na sexta-feira |
| `AlvoFechamentoAnterior` | true | TP no fechamento anterior |
| `AlvoPontos` | 500 | TP em pontos quando o parâmetro anterior for false |
| `StopPontos` | 500 | SL obrigatório em pontos do índice |
| `NumeroMagico` | 2026111201 | Identificação do robô |
| `DesvioExecucao` | 20 | Desvio solicitado, em pontos da cotação MT5 |

Exemplo: fechamento anterior 130.000 e abertura 129.400 → gap de -600 → compra. No modo a mercado, cotação de compra 129.405 → SL 128.905 e TP 130.000 no modo fechamento, ou 129.905 no modo alvo fixo de 500. Para venda, a estrutura é inversa.

## Proteção e funcionamento

O envio de entrada já inclui SL e TP. A cada segundo, o EA verifica suas posições; se detectar uma sem SL, tenta encerrá-la e registra o resultado, repetindo enquanto continuar sem SL. Essa rotina requer o terminal ligado, conectado e com negociação permitida. Não garante execução no preço do stop em gaps ou falta de liquidez. `DesvioExecucao` não é limite garantido de perda.

O gatilho de rompimento também depende do EA em execução. SL/TP aceitos são processados pelo servidor. Não altere o número mágico para tentar retomar um dia já operado.

## Instalação e teste

1. No MT5, abra **Arquivo > Abrir Pasta de Dados**.
2. Copie `RoboGap.ex5` para `MQL5/Experts/roboGap` (ou copie o `.mq5` e compile com F7 no MetaEditor).
3. Atualize o Navegador e anexe ao gráfico do mini-índice, no período desejado.
4. Confira os parâmetros e use **Cada tick baseado em ticks reais** no Testador de Estratégias.

Confira nos resultados: gap de -499 não opera; -500 compra; +500 vende; toque na máxima/mínima não entra; rompimento após fechar o primeiro candle entra; ambos os modos de alvo funcionam; stop zero impede inicialização; não há segunda tentativa no mesmo dia; no modo a mercado, anexar após o primeiro candle não entra. Confira também a referência D1 da sua corretora e a validade do contrato histórico.
