# WDO Order Flow Pro

## Objetivo e ambiente

Desenvolver indicadores de fluxo de ordens para o dólar futuro da B3, com suporte a WDO (mini dólar) e DOL (dólar cheio) no MetaTrader 5 da Clear e do BTG Pactual. O processamento é local e em tempo real. O foco é scalping e day trade com operação exclusivamente manual.

O escopo funcional inclui diagnóstico de qualidade do feed, leitura incremental de negócios, agressão compradora e vendedora, volume por nível de preço, Delta por candle, Cumulative Volume Delta (CVD), absorção compradora e vendedora, score de absorção e regiões de defesa. Também inclui reposição de ofertas, possíveis icebergs, heatmap de liquidez em tempo real, bolhas proporcionais ao volume, exaustão de agressão, divergências entre preço e CVD, rompimento de regiões defendidas, confluência entre DOL e WDO, painel operacional, controles interativos e alertas sonoros e visuais.

## Restrições

- Use exclusivamente MQL5 nativo e sua biblioteca padrão. Python, DLLs externas, APIs externas e bancos de dados estão fora do escopo.
- Mantenha os dados de mercado do projeto em memória. Gravação persistente, replay e backtesting estão fora do escopo.
- Preserve a operação manual. Execução automática de ordens está fora do escopo.
- Call Wall, Put Wall, Gamma Exposure e indicadores técnicos tradicionais como RSI e MACD estão fora do escopo.
- Use apenas informações sustentadas pelo feed e avalie Clear e BTG de forma independente. Indique explicitamente a insuficiência dos dados quando ela impedir a confirmação de um sinal.
- Mantenha distintas a contagem de ticks, o volume efetivamente negociado e a quantidade disponível no livro. Ofertas do book medem liquidez observada.
- Apresente possíveis icebergs como hipóteses. Confirme sinais somente com a informação disponível no momento da confirmação, preservando a data real de cada transição.

## Arquitetura prevista

```text
WDO_OrderFlow_Pro/
├── AGENTS.md
├── PROGRESSO.md
├── WDO_OrderFlow_Pro.mq5
├── WDO_CVD_Delta.mq5
├── WDO_Diagnostico.mq5
├── OrderFlow.mqh
├── Absorption.mqh
├── MarketDepth.mqh
├── Visual.mqh
└── README.md
```

| Arquivo | Responsabilidade |
| --- | --- |
| `AGENTS.md` | Regras permanentes e convenções do projeto. |
| `PROGRESSO.md` | Cronograma, interfaces planejadas, decisões, verificações e pendências. |
| `WDO_OrderFlow_Pro.mq5` | Indicador principal. Coordena agressão, absorção, regiões de defesa, liquidez, possíveis icebergs, heatmap e confluência. |
| `WDO_CVD_Delta.mq5` | Indicador independente de Delta e CVD em subjanela. Reutiliza o motor de fluxo. |
| `WDO_Diagnostico.mq5` | Indicador independente de qualidade do feed de cada corretora e símbolo. |
| `OrderFlow.mqh` | Captura, classificação e agregação incremental de negócios. |
| `Absorption.mqh` | Detecção de absorção, score, confirmação, reteste e invalidação de regiões. |
| `MarketDepth.mqh` | Leitura do livro de ofertas, liquidez, reposição e evidências de possíveis icebergs. |
| `Visual.mqh` | Renderização, painéis, bolhas, regiões e controles gráficos. |
| `README.md` | Documentação de instalação, uso e entrega. |

## Padrões técnicos

- Priorize a confiabilidade dos dados. Separe captura, processamento, detecção e renderização. Reaproveite os motores nos indicadores para evitar lógica duplicada.
- Processe incrementalmente, com memória e trabalho limitados por atualização. Evite esperas bloqueantes nos manipuladores de eventos.
- Preserve negócios legítimos no mesmo milissegundo, inclusive quando os campos observáveis coincidirem. Proteja contra recontagem em leituras sobrepostas. Sinalize lacunas e ambiguidades que o feed não permita resolver.
- Trate desconexões, reconexões, mudanças de timeframe e trocas de vencimento. O estado de fluxo e de livro é isolado por contrato. Libere timers, recursos gráficos e subscrições do book ao encerrar a instância ou substituir o contexto correspondente.
- Consulte as propriedades do símbolo no terminal. Obtenha tick size, tamanho do contrato e vencimento efetivos. Mantenha os cálculos de DOL e WDO independentes e só compare contratos de mesmo vencimento confirmado.
- Escreva comentários e documentação em português do Brasil. Consulte prioritariamente a documentação oficial do MQL5 e use funções, estruturas e constantes documentadas.

## Identidade visual

Crie uma interface original, moderna, compacta e profissional, com inspiração funcional em Bookmap, ATAS e Quantower. Aplique a identidade visual apenas nas etapas correspondentes.

| Uso | Cor |
| --- | --- |
| Fundo principal | `#0B111C` |
| Fundo secundário | `#131D2B` |
| Bordas | `#334155` |
| Texto principal | `#F1F5F9` |
| Texto secundário | `#94A3B8` |
| Absorção compradora | `#22C55E` |
| Absorção vendedora | `#EF4444` |
| Atenção | `#FACC15` |
| Informação | `#38BDF8` |
| Possível iceberg | `#A855F7` |

## Fluxo de desenvolvimento

1. Leia `AGENTS.md` e `PROGRESSO.md` antes de iniciar uma etapa.
2. Identifique o estado atual do projeto, analise somente os arquivos necessários e execute exclusivamente a etapa solicitada.
3. Preserve funcionalidades existentes e prefira mudanças localizadas. Reescreva arquivos inteiros apenas quando necessário. Reserve funcionalidades futuras para as etapas correspondentes.
4. Execute verificações determinísticas dos algoritmos quando aplicável. Testes unitários verificam o comportamento do código. Backtesting financeiro está fora do escopo.
5. Compile os indicadores após alterações relevantes quando o MetaEditor estiver disponível. Registre apenas testes e compilações efetivamente executados.
6. Atualize `PROGRESSO.md` ao finalizar. Registre etapa, status, arquivos criados e modificados, decisões, verificações, resultado da compilação, problemas, pendências e próxima etapa.
7. Entregue um resumo objetivo da estrutura atual, dos arquivos criados, das decisões, das pendências, do encerramento e da próxima etapa prevista.
