# Arquitetura da Etapa 01

| Módulo | Responsabilidade |
|---|---|
| IFP_Types e IFP_Config | Tipos comuns, formatação, parâmetros, aliases e limites de qualidade |
| IFP_SymbolDiscovery | Catálogo completo do servidor, classificação indicativa, seleção e restauração das seleções próprias |
| IFP_InterestRateUtils | Mês pelo código, validade do timestamp do servidor, calendário financeiro e conversão com unidade confirmada |
| IFP_TickDiagnostics | Consultas limitadas, agregação de ticks, flags, intervalos e amostra bruta opcional |
| IFP_BookDiagnostics | Inscrição própria, eventos, snapshots, métricas de preço e volume, liberação |
| IFP_TimeDiagnostics | Relógios, horários semanais informados pelo servidor e referências temporais |
| IFP_ExportPaths | Identidade compacta da corretora e do servidor, reserva de execução, validação e diagnóstico de caminhos no sandbox |
| IFP_QualityAssessment | Classificação por capacidade e geral, com critérios parametrizáveis |
| IFP_CsvExporter, IFP_Logger e IFP_ReportGenerator | Escape, registro de erros, isolamento de execução, arquivos e manifesto |
| IFP_SymbolReports | Layouts de inventário, propriedades e curva de juros compartilhados pelos programas |

Os programas em diagnostics são os pontos de entrada. Os utilitários do operador estão em src. O motor de captura multissímbolos futuro tem trabalho próprio previsto na Etapa 02.

## Descoberta e DI1

O catálogo vem de SymbolsTotal(false) e SymbolName(i,false). Nomes e descrições com correspondências parciais fornecem indícios para auditoria. O inventário registra a classe da identidade e a evidência. DI1 exige código canônico com mês válido ou alias exato que preserve ou declare esse código, corroborado por um futuro de bolsa brasileira. O modo à vista, as séries contínuas e as ambiguidades mantêm suas classificações no inventário e ficam fora da curva. A seleção automática distribui o limite entre famílias e exclui candidatos sob revisão, personalizados, contínuos e ativos identificados como vencidos ou desabilitados.

O código de DI1 contém mês e ano, interpretado entre 2000 e 2099. A amostra guarda a expiração original do servidor e valida o valor nessa faixa antes de usá-lo. O mês imediatamente anterior fornece uma hipótese para o último dia de negociação. O cálculo de dias corridos e do horizonte financeiro usa somente o vencimento informado por um calendário oficial declarado. A expiração do MT5 continua disponível para diagnosticar o encerramento da negociação do instrumento. [Especificação de DI1 da B3](https://b3.com.br/pt_br/produtos-e-servicos/negociacao/juros/futuro-de-taxa-media-de-depositos-interfinanceiros-de-um-dia.htm) · [Propriedades de símbolos MQL5](https://www.mql5.com/en/docs/constants/environment_state/marketinfoconstants)

Para DI1 confirmado, três casas, tick size compatível e LAST plausível qualificam a unidade como provavelmente percentual. A configuração validada por símbolo ou pela combinação de corretora, servidor e família controla o cálculo em bps. Os valores brutos ficam disponíveis, e a hipótese do DI1 fica restrita a essa família.

## Histórico, ticks e agressões

Cada janela usa COPY_TICKS_ALL, COPY_TICKS_INFO e COPY_TICKS_TRADE em consultas independentes. A sondagem com CopyTicks pede somente o último tick. O histórico usa CopyTicksRange com um buffer fixo de 2048 registros e blocos de até 15 minutos. Quando o buffer satura, o bloco se subdivide em intervalos inclusivos disjuntos. Se um milissegundo ainda ultrapassar a capacidade, a amostra disponível é registrada como parcial. Os limites de chamadas e registros marcam o prefixo examinado e também podem encerrar a consulta. O sucesso da API relata o intervalo consultado e o intervalo retornado. A presença de todos os ticks nesse intervalo segue pendente de verificação do feed. [Referência de CopyTicks](https://www.mql5.com/en/docs/series/copyticks)

Os acumuladores preservam todos os registros recebidos dentro do limite. Timestamps iguais consecutivos são contados. Dentro de cada grupo consecutivo com o mesmo timestamp, campos iguais contam como repetição. Desordem ou excesso de registros únicos no mesmo milissegundo limita essa medição e é assinalado. A média, a mediana, o P95 por posição e o máximo usam diferenças adjacentes não negativas, incluindo zero. A janela pode incluir períodos de baixa liquidez ou pausas, o que muda a distribuição. Os quantis usam todos os intervalos do trecho retornado, até o teto de registros da consulta.

A negociação é indicada por LAST, VOLUME, BUY ou SELL nos flags. BID ou ASK indicam cotação, inclusive em registros mistos. BUY e SELL são contagens inclusivas, com coluna própria para ambos. O percentual de identificação conta apenas negócios com exatamente um lado. As somas de volume consideram registros de negócio com flag VOLUME e valor positivo. A distribuição usa a máscara numérica original. Os flags de agressão preservam a convenção do feed e ainda precisam de validação econômica. As janelas e modos podem se sobrepor. Use ALL para totais do mesmo intervalo.

## Tempo real, livro e relógios

OnTimer consulta snapshots e recupera ticks por faixas pequenas, com cursor crescente e limites de processamento. O snapshot inicial estabelece a linha de base. O milissegundo inicial fica fora da recuperação e o último milissegundo observado permanece aberto até um timestamp posterior ser visto. Erros são registrados e reavaliados com espera. Atraso acima do limite gera abandono explícito do trecho antigo e lacuna contada. Eventos observados e dados recuperados têm contadores distintos e podem se referir aos mesmos ticks. O orçamento é verificado entre chamadas. A API síncrona de ticks pode bloquear uma chamada durante sincronização, inclusive em EA. O timer registra os intervalos reais e quanto tempo as chamadas consumiram. [Referência do timer](https://www.mql5.com/en/docs/eventfunctions/eventsetmillisecondtimer) · [Referência de CopyTicks](https://www.mql5.com/en/docs/series/copyticks)

OnBookEvent contabiliza eventos das inscrições atribuídas à instância. O timer consulta snapshots independentemente da contagem de eventos. Os totais distinguem inscrição, consulta, níveis válidos, eventos e alterações. A comparação de snapshots considera ordem, tipo, preço e volumes. A frequência de snapshots distintos inclui o primeiro estado. A API entrega o estado disponível no momento da consulta. A cobertura de estados intermediários depende da atividade e da cadência de leitura. Cada inscrição própria bem-sucedida recebe uma chamada de liberação. [Referência de OnBookEvent](https://www.mql5.com/en/docs/event_handlers/onbookevent) · [Referência de MarketBookGet](https://www.mql5.com/en/docs/marketinformation/marketbookget)

As amostras guardam time e time_msc originais, relógios de referência e o estado da consulta. Um snapshot preserva a última atualização disponível. Seleção, sincronização e ausência de último tick têm estados próprios. O desvio servidor/GMT e a idade são aparentes, e a latência de transmissão fica como NA. A grade semanal conserva sessões que cruzam a meia-noite. Um par bruto 0/0 é ambíguo. Uma grade DI1 de 00h a 24h fica inconclusiva e mantém os horários exportados. As janelas móveis seguem disponíveis, enquanto a avaliação de pregão exige contexto representativo. [Referência de SymbolInfoSessionTrade](https://www.mql5.com/en/docs/marketinformation/symbolinfosessiontrade) · [Sessões que cruzam a meia-noite](https://www.mql5.com/en/book/automation/symbols/symbols_sessions)

## Classificação e evolução

| Grau | Interpretação |
|---|---|
| A | Evidência completa nas capacidades exigidas |
| B | Evidência suficiente para parte das análises |
| C | Evidência limitada |
| D | Evidência insuficiente em janela representativa |
| N | Capacidade indisponível na tentativa, usada para inscrição de book falha em janela representativa |
| U | Sem evidência suficiente, fora do horário previsto ou análise pendente |

A quantidade mínima padrão é 30 registros, com ativos observados em horário semanal previsto e sem falhas de amostra que comprometam a avaliação. Cotação A exige BID, ASK e LAST no snapshot e evidência mínima de cotações e LAST no histórico. Negociação A requer a amostra mínima de negócios e registros com volume real associados a VOLUME, além da cobertura unívoca parametrizada, padrão 80%. Book A exige níveis válidos, profundidade mínima, eventos, alterações e ausência de falhas. A qualidade temporal A requer sincronização, timestamps válidos e ordenados, resolução de milissegundos observada e intervalos dentro do limite configurável. A classificação geral A exige A nas quatro capacidades. Dados de cotação A ou B podem sustentar classificação geral B mesmo quando book ou negociação ficam abaixo desse grau. A classificação é uma evidência da amostra e deve ser revisada com os relatórios reais.

As próximas etapas podem evoluir o agendamento das consultas, o calendário, a normalização e as análises de curva, após aprovação do diagnóstico desta etapa.

