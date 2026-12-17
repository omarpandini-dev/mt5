# Etapa 01 · Inventário 0.01.2

## Amostra real usada na investigação

A Clear Demo, build 6410, servidor `ClearInvestimentos-DEMO`, exportou com a 0.01.1 entre 19:34:18 e 19:34:20 de 17/12/2026 (UTC−03). O manifesto da execução `20261217_193418_30EA10DF7ABBF468` confirmou a gravação da versão corrigida. A amostra tinha 42.795 símbolos no catálogo, 2.142 linhas de inventário e 72.828 linhas de metadados. A coleta ocorreu após a sessão regular de DI1. [Pacote original](../reports/CLEAR-4D8BB7E2FB124B22/20261217_193418_30EA10DF7ABBF468) · [Horário de negociação de juros](https://www.b3.com.br/pt_br/solucoes/plataformas/puma-trading-system/para-participantes-e-traders/horario-de-negociacao/derivativos/taxas-de-juros/)

| Observado na Clear | Evidência e correção |
|---|---|
| 59 linhas na curva antiga | A curva aceitava a família DI1 ou um indício de substring. Havia 42 futuros com código, seis contínuos e 11 falsos positivos à vista com cálculo `SYMBOL_CALC_MODE_EXCH_STOCKS`, entre eles KNDI11, LRDI11, GLDI11, BODI11 e CPDI11. A versão 0.01.2 exige identidade e código confirmados para incluir um ponto na curva. |
| 2.912.092 dias em ativos à vista | A versão anterior aceitava qualquer inteiro positivo antes de validar a data. A diferença de 17/12/2026 até a sentinela de 31/12/9999 reproduz os 2.912.092 dias. O CSV antigo só guardou a data formatada como `NA`, de modo que o inteiro bruto original não ficou registrado. A revisão valida a faixa de datas e exporta a propriedade bruta quando o MT5 a fornece. |
| 42 ocorrências no log | Todas eram avisos de mês divergente. Nos 42 futuros, a expiração bruta era do mês imediatamente anterior ao código. A revisão registra essa origem como possível último dia de negociação. Dias corridos financeiros exigem o calendário oficial. |
| Erros 4302 e 4304 | Houve 16.641 campos com 4302, distribuídos em nove campos de cada um de 1.849 símbolos não selecionados. O 4304 surgiu em uma consulta de INDX11 e foi repetido nos seis campos do snapshot. A revisão indica quando a consulta foi dispensada por falta de seleção, preserva o erro real no campo snapshot e exporta a situação de sincronização e do último tick. |
| 42 snapshots DI1 às 19:30:00 | Os 42 estavam marcados como não sincronizados e tinham apenas dois valores de `time_msc`. A grade exportada era de 00h do dia até 00h do dia seguinte. Esses snapshots não comprovam negócios independentes. A grade DI1 de 24 horas fica inconclusiva e a qualidade do inventário continua em U. |
| LAST e passo de cotação de DI1 | O perfil com três casas decimais, tick size de 0,001 ou 0,005 e LAST compatível indica `RATE_PERCENT`. A confirmação da unidade e a escala 100 exigem configuração explícita e uma fonte de validação do feed. |

O MQL5 descreve `SYMBOL_EXPIRATION_TIME` como a data de encerramento da negociação do símbolo. A B3 distingue a última sessão de negociação da primeira sessão do mês de vencimento financeiro. Para DI1F27, DI1J27 e DI1N27, o calendário oficial de 2027 confirma os dias 30/12/2026, 31/03/2027 e 30/06/2027 como últimas sessões e os dias 04/01/2027, 01/04/2027 e 01/07/2027 como vencimentos. Os dias da expiração bruta da Clear coincidem nesses três casos. Para DI1F28, DI1F29 e outros meses sem calendário carregado, o campo financeiro fica `NA`. [Propriedades MQL5](https://www.mql5.com/en/docs/constants/environment_state/marketinfoconstants) · [Erros MQL5](https://www.mql5.com/en/docs/constants/errorswarnings/errorcodes) · [Contrato DI1](https://b3.com.br/pt_br/produtos-e-servicos/negociacao/juros/futuro-de-taxa-media-de-depositos-interfinanceiros-de-um-dia.htm) · [Calendário oficial B3](https://www.b3.com.br/pt_br/solucoes/plataformas/puma-trading-system/para-participantes-e-traders/calendario-de-negociacao/vencimentos/calendario-de-vencimentos-de-contratos-financeiros/)

## Verificação da versão 0.01.2

| Terminal | Compilação | Suite MQL5 em modo matemático |
|---|---|---|
| Clear 6410 | Quatro programas com 0 erros e 0 avisos | 222 aprovados e 0 reprovados |
| BTG 6380 | Quatro programas com 0 erros e 0 avisos | 222 aprovados e 0 reprovados |

As 168 verificações anteriores, que incluem as 132 originais, coincidem nas quatro colunas dos CSVs dos dois builds. As 54 verificações novas passaram nos dois. No importador PowerShell, oito verificações passaram para os três esquemas. Os testes sintéticos ficaram em `data/testes`, e a amostra conectada da Clear ficou em `reports`. [Compilação](../logs/0.01.2/compilacao-ambos.csv) · [Testes Clear](../data/testes/0.01.2/clear) · [Testes BTG](../data/testes/0.01.2/btg) · [Comparação das suítes](../logs/0.01.2/regressao-baseline.log) · [Importador](../logs/0.01.2/regressao-importador.log)

O agente local também reprocessou as 59 linhas da curva original da Clear com o classificador da 0.01.2 e o preset de histórico. Permaneceram 42 contratos na curva. As seis séries contínuas e os 11 ativos à vista ficaram só na auditoria. Houve 42 indicações de unidade provável e três vencimentos financeiros do calendário do preset. A reanálise em 17/12/2026 às 19:53:43 (UTC−03) usou o snapshot gravado, com os hashes de origem conferidos após a importação. [CSV reanalisado](../data/mercado/0.01.2/reanalisada-clear-20261217/clear-0.01.1-com-0.01.2.csv) · [Log da reanálise](../data/mercado/0.01.2/reanalisada-clear-20261217/execucao.log)

Em 17/12/2026 às 20:11 (UTC−03), após autorização expressa, foram implantados os quatro EX5 da 0.01.2 em cada terminal, com os binários compilados do commit `a620d44`. Os oito arquivos instalados coincidiram por SHA-256 com o recibo de compilação. Os oito backups da versão 0.01.1 também foram conferidos e preservados em `logs/0.01.2/anteriores`. Os presets de histórico e tempo real foram instalados e conferidos em `MQL5\Presets\WDO_IFP\0.01.2` nos dois terminais. [Recibo dos EX5 e backups](../logs/0.01.2/implantacao.csv) · [Recibo dos presets](../logs/0.01.2/presets-implantados.csv) · [Teste isolado de implantação](../logs/0.01.2/teste-implantacao-isolada.log)

## Validação em pregão

A validação em janela representativa permanece pendente nos dois servidores. O inventário real da Clear acima é da 0.01.1 e foi gerado após a sessão regular. A revisão da Etapa 01.2 inclui repetir o inventário e coletar histórico e tempo real nos dois feeds, com negociação algorítmica desativada. [Roteiro em pregão](VALIDACAO_PREGAO.md)

---

## Histórico · Correção da exportação 0.01.1

### Incidente de 17/12/2026

Às 19:07:25.579 (UTC−03), `WDO_IFP_Symbol_Diagnostic` no gráfico WDO$, M15, da Clear registrou `FileOpen codigo=5003 run_manifest.json`. O MetaTrader descreve 5003 como `ERR_TOO_LONG_FILENAME`. Os agentes locais dos builds 6410 e 6380 abriram arquivos com caminhos absolutos de 258 e 259 caracteres e devolveram 5003 com 260 e 261. Para o mesmo comprimento absoluto de 260, o caminho relativo tinha 163 caracteres em um agente e 165 no outro. A origem do erro é o comprimento do caminho resolvido pelo terminal. [Códigos de execução do MQL5](https://www.mql5.com/en/docs/constants/errorswarnings/errorcodes)

O gerador 0.01 acrescentava a `WDO_IFP\mercado` um componente de até 40 caracteres para cada nome e um ID com tipo, hora local, contador de inicialização do sistema, microssegundos, ID do gráfico e tentativa. Tanto a abertura inicial como a reabertura final do manifesto usavam essa composição. A corretora indicada no diário da Clear é `Clear (XP Investimentos CCTVM)` e a sessão registrada é `ClearInvestimentos-DEMO`. A abertura usava um caminho relativo com separadores simples. A sanitização antiga trocava caracteres fora do conjunto ASCII permitido por sublinhados. `InpCommonFiles` tinha padrão falso, coerente com a raiz investigada. O diário antigo não registrou o valor efetivo do parâmetro, os contadores ou o caminho entregue ao `FileOpen`.

Reconstrução representativa com os nomes do diário, o ID do gráfico WDO$ do perfil e valores estimados para os contadores:

~~~text
WDO_IFP\mercado\id_Clear__XP_Investimentos_CCTV_82F8558E\id_ClearInvestimentos-DEMO_97434184\simbolos_1797534445_129303593_1029_130652732173153958_0\run_manifest.json
~~~

O exemplo tem **166 caracteres relativos** e **261 absolutos**. A estimativa usa a raiz de 94 caracteres `C:\Users\mzo_p\AppData\Roaming\MetaQuotes\Terminal\698B86206820B42976F30D28CAC50412\MQL5\Files` e o separador até WDO_IFP. O evento original confirma a rejeição 5003. A cadeia exata e seu comprimento exato ficaram indisponíveis no registro daquela versão. [Ocorrência preservada](../logs/0.01.1/ocorrencia-original.log)

### Caminho e publicação

~~~text
WDO_IFP\mercado\CLEAR-0123456789ABCDEF\20261217_190725_0123456789ABCDEF\run_manifest.json
WDO_IFP\mercado\BTG-0123456789ABCDEF\20261217_190725_0123456789ABCDEF\run_manifest.json
~~~

Os exemplos representam **89 relativos / 184 absolutos na Clear** e **87 relativos / 182 absolutos no BTG**, considerando as raízes de 94 caracteres de cada instalação. O maior nome de arquivo atualmente exportado, `tick_history_quality.csv`, leva a 96 relativos e 191 absolutos na Clear. Os nomes completos de corretora e servidor ficam no manifesto. A pasta combina o prefixo legível e um hash do par. O identificador de execução contém a data local e um hash curto, com uma reserva exclusiva para preservar pastas já existentes. O arquivo interno `run.lock` guarda a reserva.

O validador usa o orçamento do projeto de 40 caracteres por componente e 120 no caminho relativo. A checagem absoluta usa a raiz informada pelo terminal e a faixa Win32 observada nos dois builds. Com `FILE_COMMON`, a raiz passa a ser `Terminal\Common\Files`. O exportador registra as recusas antes da abertura, captura o código imediatamente após uma falha de arquivo e publica o manifesto final depois de fechar os relatórios. O importador conserva o esquema 0.01 e aceita a estrutura 0.01.1. [FileOpen](https://www.mql5.com/en/docs/files/fileopen) · [Limites de caminho do Windows](https://learn.microsoft.com/en-us/windows/win32/fileio/maximum-file-path-limitation)

### Compilação, implantação e regressões

| Instalação | Build | Compilação dos quatro programas | EX5 implantados e verificados | Regressão MQL5 |
|---|---:|---|---|---|
| Clear | 6410 | 0 erros e 0 avisos | 4 de 4 | 168 aprovados, 0 reprovados |
| BTG | 6380 | 0 erros e 0 avisos | 4 de 4 | 168 aprovados, 0 reprovados |

- Os oito EX5 instalados correspondem aos SHA-256 do recibo da versão 0.01.1. Os oito binários anteriores foram preservados e conferidos. [Compilação](../logs/0.01.1/compilacao-ambos.csv) · [Implantação](../logs/0.01.1/implantacao.csv)
- A suíte 0.01.1 rodou em 17/12/2026 às 19:25 (UTC−03), nos agentes locais do Strategy Tester em modo matemático, com os executáveis dos dois builds e sem feed conectado. O executor chama a mesma rotina da suíte MQL5 e registra a contagem, o CSV dos testes, um pacote bem-sucedido e um pacote com falha forçada. O modo de teste permite negociação simulada. Nenhuma operação de negociação é chamada pelo executor. [Clear](../data/testes/0.01.1/clear) · [BTG](../data/testes/0.01.1/btg)
- Na Clear, a versão 0.01 produziu o resumo original com 132 aprovados e 0 reprovados às 18:56 (UTC−03). As quatro colunas das 132 verificações originais coincidem com os CSVs da 0.01.1 nos dois builds. Cada build passou também nas 36 verificações adicionais. [Baseline](../data/testes/0.01/clear) · [Comparação](../logs/0.01.1/regressao-baseline.log)
- O importador passou em sete verificações PowerShell com pacotes sintéticos, incluindo os dois layouts, o mesmo ID em corretoras diferentes, SHA-256 do CSV UTF-8, exclusão de execuções ativas ou com falha, reimportação e recusa de um pacote incompleto. [Resultado do importador](../logs/0.01.1/regressao-importador.log)

### Validação de mercado e aprovação na 0.01.1

A publicação de manifestos e CSVs foi observada com dados sintéticos nos dois builds. A validação em pregão continua pendente para Clear e BTG. Às 19:28 (UTC−03) de 17/12/2026 a sessão normal do WDO já havia terminado. O roteiro exige uma janela comparável com os dois feeds, com os IDs e os horários nos relatórios. A Etapa 01 segue em revisão de engenharia. [Horário do WDO na B3](https://www.b3.com.br/pt_br/solucoes/plataformas/puma-trading-system/para-participantes-e-traders/horario-de-negociacao/derivativos/cambio-e-dolar-pronto/) · [Roteiro em pregão](VALIDACAO_PREGAO.md)
