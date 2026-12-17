# Arquitetura da Etapa 01

| Módulo | Responsabilidade |
|---|---|
| IFP_Types e IFP_Config | Tipos comuns, formatação, parâmetros, aliases e limites de qualidade |
| IFP_SymbolDiscovery | Catálogo completo do servidor, classificação indicativa, seleção e restauração das seleções próprias |
| IFP_InterestRateUtils | Vencimento pelo código, comparação de mês, horizonte e conversão com unidade confirmada |
| IFP_TickDiagnostics | Consultas limitadas, agregação de ticks, flags, intervalos e amostra bruta opcional |
| IFP_BookDiagnostics | Inscrição própria, eventos, snapshots, métricas de preço e volume, liberação |
| IFP_TimeDiagnostics | Relógios, horários semanais informados pelo servidor e referências temporais |
| IFP_ExportPaths | Identidade compacta da corretora e do servidor, reserva de execução, validação e diagnóstico de caminhos no sandbox |
| IFP_QualityAssessment | Classificação por capacidade e geral, com critérios parametrizáveis |
| IFP_CsvExporter, IFP_Logger e IFP_ReportGenerator | Escape, registro de erros, isolamento de execução, arquivos e manifesto |
| IFP_SymbolReports | Layouts de inventário, propriedades e curva de juros compartilhados pelos programas |

Os programas em diagnostics são os pontos de entrada. Os utilitários do operador estão em src. O motor de captura multissímbolos futuro tem trabalho próprio previsto na Etapa 02.

## Descoberta e DI1

O catálogo vem de SymbolsTotal(false) e SymbolName(i,false). A correspondência usa famílias e aliases, prefixos e sufixos delimitados e códigos de vencimento. Nomes ambíguos são marcados para revisão. A classificação usa modo de cálculo, descrição e caminho como evidência e mantém a distinção entre futuro, CFD, instrumento personalizado, rendimento, índice ou ETF indicado. Os instrumentos com vencimento divulgado ganham prioridade na mesma família quando há evidência de contrato futuro. A seleção automática distribui o limite entre famílias e exclui candidatos ambíguos, personalizados, contínuos e ativos identificados como vencidos ou desabilitados.

O código de DI1 contém mês e ano, interpretado entre 2000 e 2099. O campo do servidor fornece a data usada no cálculo de dias corridos. Sem ele, um mês já passado identifica vencimento e os demais casos ficam indeterminados. Ativos marcados como indisponíveis para negociação são identificados separadamente no inventário. A divergência de mês fica registrada. A B3 especifica cotação em taxa efetiva anual de 252 dias úteis. Confirme a representação do feed para cada símbolo antes de usar os fatores 100 e 10000. A Etapa 01 preserva as cotações brutas e usa esses fatores apenas para taxas explicitamente confirmadas. [Especificação de DI1 da B3](https://b3.com.br/pt_br/produtos-e-servicos/negociacao/juros/futuro-de-taxa-media-de-depositos-interfinanceiros-de-um-dia.htm)

## Histórico, ticks e agressões

Cada janela usa COPY_TICKS_ALL, COPY_TICKS_INFO e COPY_TICKS_TRADE em consultas independentes. A sondagem com CopyTicks pede somente o último tick. O histórico usa CopyTicksRange com um buffer fixo de 2048 registros e blocos de até 15 minutos. Quando o buffer satura, o bloco se subdivide em intervalos inclusivos disjuntos. Se um milissegundo ainda ultrapassar a capacidade, a amostra disponível é registrada como parcial. Os limites de chamadas e registros marcam o prefixo examinado e também podem encerrar a consulta. O sucesso da API relata o intervalo consultado e o intervalo retornado. A presença de todos os ticks nesse intervalo segue pendente de verificação do feed. [Referência de CopyTicks](https://www.mql5.com/en/docs/series/copyticks)

Os acumuladores preservam todos os registros recebidos dentro do limite. Timestamps iguais consecutivos são contados. Dentro de cada grupo consecutivo com o mesmo timestamp, campos iguais contam como repetição. Desordem ou excesso de registros únicos no mesmo milissegundo limita essa medição e é assinalado. A média, a mediana, o P95 por posição e o máximo usam diferenças adjacentes não negativas, incluindo zero. A janela pode incluir períodos de baixa liquidez ou pausas, o que muda a distribuição. Os quantis usam todos os intervalos do trecho retornado, até o teto de registros da consulta.

A negociação é indicada por LAST, VOLUME, BUY ou SELL nos flags. BID ou ASK indicam cotação, inclusive em registros mistos. BUY e SELL são contagens inclusivas, com coluna própria para ambos. O percentual de identificação conta apenas negócios com exatamente um lado. As somas de volume consideram registros de negócio com flag VOLUME e valor positivo. A distribuição usa a máscara numérica original. Os flags de agressão preservam a convenção do feed e ainda precisam de validação econômica. As janelas e modos podem se sobrepor. Use ALL para totais do mesmo intervalo.

## Tempo real, livro e relógios

OnTimer consulta snapshots e recupera ticks por faixas pequenas, com cursor crescente e limites de processamento. O snapshot inicial estabelece a linha de base. O milissegundo inicial fica fora da recuperação e o último milissegundo observado permanece aberto até um timestamp posterior ser visto. Erros são registrados e reavaliados com espera. Atraso acima do limite gera abandono explícito do trecho antigo e lacuna contada. Eventos observados e dados recuperados têm contadores distintos e podem se referir aos mesmos ticks. O orçamento é verificado entre chamadas. A API síncrona de ticks pode bloquear uma chamada durante sincronização, inclusive em EA. O timer registra os intervalos reais e quanto tempo as chamadas consumiram. [Referência do timer](https://www.mql5.com/en/docs/eventfunctions/eventsetmillisecondtimer) · [Referência de CopyTicks](https://www.mql5.com/en/docs/series/copyticks)

OnBookEvent contabiliza eventos das inscrições atribuídas à instância. O timer consulta snapshots independentemente da contagem de eventos. Os totais distinguem inscrição, consulta, níveis válidos, eventos e alterações. A comparação de snapshots considera ordem, tipo, preço e volumes. A frequência de snapshots distintos inclui o primeiro estado. A API entrega o estado disponível no momento da consulta. A cobertura de estados intermediários depende da atividade e da cadência de leitura. Cada inscrição própria bem-sucedida recebe uma chamada de liberação. [Referência de OnBookEvent](https://www.mql5.com/en/docs/event_handlers/onbookevent) · [Referência de MarketBookGet](https://www.mql5.com/en/docs/marketinformation/marketbookget)

As amostras guardam time e time_msc originais junto da hora da última cotação conhecida pelo servidor, hora estimada do servidor, hora local, GMT e observação monotônica. O desvio servidor/GMT e a idade são aparentes. A latência de transmissão fica como NA. Janelas de pregão usam a grade semanal informada por SymbolInfoSessionTrade, incluindo sessões que atravessam a meia-noite. Uma janela com múltiplos segmentos inclui as pausas internas. A grade semanal não confirma feriados, leilões ou sessão efetivamente aberta. Idade, lacunas, sessões previstas e inatividade precisam ser interpretadas com a liquidez do símbolo. [Referência de SymbolInfoSessionTrade](https://www.mql5.com/en/docs/marketinformation/symbolinfosessiontrade)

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

