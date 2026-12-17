# Etapa 01 · Correção da exportação 0.01.1

## Incidente de 17/12/2026

Às 19:07:25.579 (UTC−03), `WDO_IFP_Symbol_Diagnostic` no gráfico WDO$, M15, da Clear registrou `FileOpen codigo=5003 run_manifest.json`. O MetaTrader descreve 5003 como `ERR_TOO_LONG_FILENAME`. Os agentes locais dos builds 6410 e 6380 abriram arquivos com caminhos absolutos de 258 e 259 caracteres e devolveram 5003 com 260 e 261. Para o mesmo comprimento absoluto de 260, o caminho relativo tinha 163 caracteres em um agente e 165 no outro. A origem do erro é o comprimento do caminho resolvido pelo terminal. [Códigos de execução do MQL5](https://www.mql5.com/en/docs/constants/errorswarnings/errorcodes)

O gerador 0.01 acrescentava a `WDO_IFP\mercado` um componente de até 40 caracteres para cada nome e um ID com tipo, hora local, contador de inicialização do sistema, microssegundos, ID do gráfico e tentativa. Tanto a abertura inicial como a reabertura final do manifesto usavam essa composição. A corretora indicada no diário da Clear é `Clear (XP Investimentos CCTVM)` e a sessão registrada é `ClearInvestimentos-DEMO`. A abertura usava um caminho relativo com separadores simples. A sanitização antiga trocava caracteres fora do conjunto ASCII permitido por sublinhados. `InpCommonFiles` tinha padrão falso, coerente com a raiz investigada. O diário antigo não registrou o valor efetivo do parâmetro, os contadores ou o caminho entregue ao `FileOpen`.

Reconstrução representativa com os nomes do diário, o ID do gráfico WDO$ do perfil e valores estimados para os contadores:

~~~text
WDO_IFP\mercado\id_Clear__XP_Investimentos_CCTV_82F8558E\id_ClearInvestimentos-DEMO_97434184\simbolos_1797534445_129303593_1029_130652732173153958_0\run_manifest.json
~~~

O exemplo tem **166 caracteres relativos** e **261 absolutos**. A estimativa usa a raiz de 94 caracteres `C:\Users\mzo_p\AppData\Roaming\MetaQuotes\Terminal\698B86206820B42976F30D28CAC50412\MQL5\Files` e o separador até WDO_IFP. O evento original confirma a rejeição 5003. A cadeia exata e seu comprimento exato ficaram indisponíveis no registro daquela versão. [Ocorrência preservada](../logs/0.01.1/ocorrencia-original.log)

## Caminho e publicação

~~~text
WDO_IFP\mercado\CLEAR-0123456789ABCDEF\20261217_190725_0123456789ABCDEF\run_manifest.json
WDO_IFP\mercado\BTG-0123456789ABCDEF\20261217_190725_0123456789ABCDEF\run_manifest.json
~~~

Os exemplos representam **89 relativos / 184 absolutos na Clear** e **87 relativos / 182 absolutos no BTG**, considerando as raízes de 94 caracteres de cada instalação. O maior nome de arquivo atualmente exportado, `tick_history_quality.csv`, leva a 96 relativos e 191 absolutos na Clear. Os nomes completos de corretora e servidor ficam no manifesto. A pasta combina o prefixo legível e um hash do par. O identificador de execução contém a data local e um hash curto, com uma reserva exclusiva para preservar pastas já existentes. O arquivo interno `run.lock` guarda a reserva.

O validador usa o orçamento do projeto de 40 caracteres por componente e 120 no caminho relativo. A checagem absoluta usa a raiz informada pelo terminal e a faixa Win32 observada nos dois builds. Com `FILE_COMMON`, a raiz passa a ser `Terminal\Common\Files`. O exportador registra as recusas antes da abertura, captura o código imediatamente após uma falha de arquivo e publica o manifesto final depois de fechar os relatórios. O importador conserva o esquema 0.01 e aceita a estrutura 0.01.1. [FileOpen](https://www.mql5.com/en/docs/files/fileopen) · [Limites de caminho do Windows](https://learn.microsoft.com/en-us/windows/win32/fileio/maximum-file-path-limitation)

## Compilação, implantação e regressões

| Instalação | Build | Compilação dos quatro programas | EX5 implantados e verificados | Regressão MQL5 |
|---|---:|---|---|---|
| Clear | 6410 | 0 erros e 0 avisos | 4 de 4 | 168 aprovados, 0 reprovados |
| BTG | 6380 | 0 erros e 0 avisos | 4 de 4 | 168 aprovados, 0 reprovados |

- Os oito EX5 instalados correspondem aos SHA-256 do recibo da versão 0.01.1. Os oito binários anteriores foram preservados e conferidos. [Compilação](../logs/0.01.1/compilacao-ambos.csv) · [Implantação](../logs/0.01.1/implantacao.csv)
- A suíte 0.01.1 rodou em 17/12/2026 às 19:25 (UTC−03), nos agentes locais do Strategy Tester em modo matemático, com os executáveis dos dois builds e sem feed conectado. O executor chama a mesma rotina da suíte MQL5 e registra a contagem, o CSV dos testes, um pacote bem-sucedido e um pacote com falha forçada. O modo de teste permite negociação simulada. Nenhuma operação de negociação é chamada pelo executor. [Clear](../data/testes/0.01.1/clear) · [BTG](../data/testes/0.01.1/btg)
- Na Clear, a versão 0.01 produziu o resumo original com 132 aprovados e 0 reprovados às 18:56 (UTC−03). As quatro colunas das 132 verificações originais coincidem com os CSVs da 0.01.1 nos dois builds. Cada build passou também nas 36 verificações adicionais. [Baseline](../data/testes/0.01/clear) · [Comparação](../logs/0.01.1/regressao-baseline.log)
- O importador passou em sete verificações PowerShell com pacotes sintéticos, incluindo os dois layouts, o mesmo ID em corretoras diferentes, SHA-256 do CSV UTF-8, exclusão de execuções ativas ou com falha, reimportação e recusa de um pacote incompleto. [Resultado do importador](../logs/0.01.1/regressao-importador.log)

## Validação de mercado e aprovação

A publicação de manifestos e CSVs foi observada com dados sintéticos nos dois builds. A validação em pregão continua pendente para Clear e BTG. Às 19:28 (UTC−03) de 17/12/2026 a sessão normal do WDO já havia terminado. O roteiro exige uma janela comparável com os dois feeds, com os IDs e os horários nos relatórios. A Etapa 01 segue em revisão de engenharia. [Horário do WDO na B3](https://www.b3.com.br/pt_br/solucoes/plataformas/puma-trading-system/para-participantes-e-traders/horario-de-negociacao/derivativos/cambio-e-dolar-pronto/) · [Roteiro em pregão](VALIDACAO_PREGAO.md)
