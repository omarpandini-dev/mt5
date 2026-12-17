# WDO Intermarket Flow Pro · 0.01.2

A Etapa 01 mede quais dados o MetaTrader 5 disponibiliza para o mini-dólar, DI1, outros juros, índices e referências internacionais. Os programas são exclusivamente diagnósticos e podem ser usados com a negociação algorítmica desativada.

## Instalação e compilação

Os resultados da compilação e da implantação estão no [registro da etapa](docs/STATUS_ETAPA_01.md).

A raiz do projeto é D:\mt5\WDO_Intermarket_Flow_Pro. Em cada terminal, use **Arquivo → Abrir pasta de dados** para conferir o diretório correspondente à instalação. Os builds, executáveis, ambientes e diretórios identificados estão em [Ambiente local](docs/AMBIENTE_MT5.md).

Abra o PowerShell na raiz do projeto. A compilação usa o MetaEditor da corretora, prepara um diretório temporário e guarda as saídas em logs. Para executar apenas uma instalação, passe Clear ou BTG no parâmetro Terminal.

~~~powershell
.\src\Compilar-IFP.ps1 -Terminal Ambos
.\src\Implantar-IFP.ps1 -Terminal Ambos -Atualizar
~~~

Se a política local impedir a execução de scripts, use powershell.exe -NoProfile -ExecutionPolicy Bypass -File seguido do caminho do script e seus argumentos. A opção vale apenas para esse processo.

O primeiro comando grava quatro binários por build, os logs e o recibo SHA-256 em logs\0.01.2. O segundo verifica o diretório de dados e usa os hashes da compilação limpa. Ao atualizar, o comando guarda os EX5 anteriores em logs\0.01.2\anteriores e confere os instalados. Os scripts ficam em MQL5\Scripts\WDO_IFP e o EA em MQL5\Experts\WDO_IFP. Para uma instância portátil ou mais de um diretório por instalação, informe o diretório de dados com -ClearDados ou -BTGDados.

## Execução

Em cada terminal, deixe a negociação algorítmica desativada, atualize o **Navegador** e abra um gráfico dedicado.

1. Arraste **WDO_IFP_Symbol_Diagnostic** de **Scripts → WDO_IFP** para o gráfico. Mantenha `InpCommonFiles=false` para gravar nos arquivos do terminal. Deixe `InpSymbols` vazio para a seleção automática dos snapshots do inventário. Confira a aba **Experts** e abra o pacote com `program_version=0.01.2` e `state=finalizado`. Revise as classes em `symbols_inventory.csv` e os vencimentos em `interest_rate_curve.csv`.
2. Execute **WDO_IFP_History_Diagnostic** no mesmo grupo. Informe InpSymbols com os nomes separados por vírgula. O padrão consulta 5, 15 e 60 minutos, a sessão de hoje e a sessão anterior. Para histórico adicional, ajuste InpAdditionalMinutes (até 10080) e, se necessário, InpAdditionalEnd no relógio do servidor.
3. Em **Expert Advisors → WDO_IFP**, arraste **WDO_IFP_Realtime_Diagnostic**. Use a mesma lista e combine o início nos dois terminais. O padrão é timer de 250 ms, duração de 15 minutos, até 12 ativos e até 6 tentativas de book. O EA finaliza a coleta e se remove do gráfico ao completar a duração. A remoção manual grava os totais acumulados e sinaliza interrupção.
4. Para executar a suíte independente, use **Scripts → WDO_IFP → IFP_DeterministicTests**. Os resultados ficam em MQL5\Files\WDO_IFP\testes. O script não usa as cotações nem o histórico do gráfico.
5. Siga o [roteiro de validação](docs/VALIDACAO_PREGAO.md) e importe os relatórios completos.

### Parâmetros

| Parâmetro | Uso |
|---|---|
| InpSymbols | Lista exata e sensível a maiúsculas, separada por vírgulas. A seleção automática prioriza contratos identificados, com diversificação por família. Uma lista explícita também permite consultar inativos, vencidos, personalizados e candidatos sob revisão. |
| InpAliases | Mapeia símbolos exatos para famílias. Por exemplo, `B3.DI1F27.r=DI1` valida a grafia decorada quando os metadados corroboram o futuro. Use `ALIAS_JAN=DI1F27` se o alias validado também precisar declarar o mês. Separe entradas com ponto e vírgula. |
| InpPrefixes | Prefixos conhecidos, separados por vírgulas. O classificador também reconhece marcadores e sufixos delimitados. |
| InpConfirmedUnits | Unidade validada do símbolo exato, por exemplo `DI1F27=RATE_PERCENT`. Também aceita `percentual`, `decimal`, `RATE_DECIMAL`, `PU`, `preco_futuro` e `outra`. Tem precedência sobre o mapeamento da família. |
| InpConfirmedFamilyUnits e InpUnitEvidence | Use os nomes completos do manifesto em `CORRETORA\|SERVIDOR\|FAMILIA=UNIDADE` e informe a referência que valida a representação do feed. Separe pares com ponto e vírgula. A configuração requer evidência para habilitar a escala em bps. |
| InpDI1Calendar e InpDI1CalendarEvidence | Forneça pares do calendário oficial conferido no formato `AAAA-MM=AAAA-MM-DD\|AAAA-MM-DD`, com último dia de negociação e vencimento financeiro nessa ordem. Separe meses com ponto e vírgula e informe a referência. Meses sem calendário confirmado ficam com vencimento exato, dias corridos e horizonte `NA`. |
| InpImmediateDays, InpShortDays, InpMediumDays, InpLongDays | Limites configuráveis e estritamente crescentes, em dias corridos. Padrão 92, 365, 1095, 2555. |
| InpMinSamples, InpMinAggressionPercent, InpMinBookDepth, InpMinBookEvents, InpMinBookChanges, InpIdleSeconds | Limites da classificação indicativa e identificação de inatividade. |
| InpHistorySymbols, InpMaxTicksPerQuery, InpMaxCallsPerQuery | Limites do histórico. Padrão 12 símbolos e, por janela e modo, 30 mil registros e 128 chamadas. |
| InpTimerMs, InpDurationMinutes | Timer de 50, 100, 250, 500 ou 1000 ms. Duração de 5, 15, 30 ou 60 minutos. |
| InpRealtimeSymbols, InpBookSymbols, InpTimerBudgetMs, InpTickQueriesPerTimer, InpMaxBacklogSeconds | Controle do monitor. O limite de ativos e books é 32. O orçamento é menor que o intervalo solicitado do timer. |
| InpRawTicksPerQuery, InpRawTicksPerSymbol, InpRawBookSnapshotsPerSymbol, InpRawBookLevels | Exportações opcionais e limitadas. As amostras brutas vêm desativadas. |
| InpCommonFiles | Usa Terminal\Common\Files se ativado. O padrão usa a pasta MQL5\Files do próprio terminal. |

### Amostra de dezembro de 2026

No histórico e no EA, use **Carregar** na aba de parâmetros e selecione o arquivo correspondente. Os presets usam `InpHistorySymbols=12` ou `InpRealtimeSymbols=12` e a lista exata abaixo. Antes de aplicar no BTG, confira os nomes no inventário desse servidor. [Histórico](configs/0.01.2/historico-dez2026.set) · [Tempo real](configs/0.01.2/tempo-real-dez2026.set)

~~~text
InpSymbols=WDOF27,DOLF27,WING27,DI1F27,DI1J27,DI1N27,DI1F28,DI1F29,DI1F31,DI1F33,DDIJ27,FRCJ27
InpDI1Calendar=2027-01=2026-12-30|2027-01-04;2027-04=2027-03-31|2027-04-01;2027-07=2027-06-30|2027-07-01
~~~

Para usar o mesmo calendário no inventário, informe também `InpDI1CalendarEvidence` com o endereço da tabela oficial. Os três pares acima vêm da linha de futuros DI1 de 2027. O motor mantém a seleção dinâmica se `InpSymbols` ficar vazio. [Calendário B3](https://www.b3.com.br/pt_br/solucoes/plataformas/puma-trading-system/para-participantes-e-traders/calendario-de-negociacao/vencimentos/calendario-de-vencimentos-de-contratos-financeiros/)

Os presets deixam a unidade sem confirmação manual. Depois de verificar a representação do feed, o mapeamento da Clear Demo pode usar `InpConfirmedFamilyUnits=Clear (XP Investimentos CCTVM)|ClearInvestimentos-DEMO|DI1=RATE_PERCENT` e `InpUnitEvidence` com a fonte da verificação. A escala de `RATE_PERCENT` é 100 bps por ponto percentual. DDI, DAP, FRC e OC1 exigem evidência própria.

## Relatórios e exportação

Cada execução grava relatórios em `WDO_IFP\mercado\<corretora-servidor>\<execução>` no sandbox do MT5. O primeiro diretório usa `CLEAR`, `BTG` ou `MT5` com um hash de 16 dígitos hexadecimais da corretora e do servidor. O próximo usa a data local e um sufixo de 16 dígitos, com reserva exclusiva e nova tentativa em caso de colisão. Os nomes completos ficam no manifesto. A aba **Experts** mostra o caminho absoluto ao encerrar o pacote e detalha os caminhos, os comprimentos, o escopo e o código nas falhas de arquivo.

| Execução | CSVs produzidos |
|---|---|
| Inventário | symbols_inventory, symbol_metadata, interest_rate_curve, time_diagnostics e asset_quality |
| Histórico | tick_history_quality, aggression_flags, interest_rate_curve, time_diagnostics, asset_quality e raw_ticks opcional |
| Tempo real | realtime_quality, book_quality, aggression_flags, interest_rate_curve, time_diagnostics, asset_quality, raw_ticks e raw_book opcionais |

As três execuções geram diagnostics_summary.txt, diagnostics_errors.log e run_manifest.json. CSVs usam UTF-8, ponto e vírgula, ponto decimal, aspas convencionais e NA para ausências. O esquema 0.01.2 identifica no inventário os confirmados, itens em revisão, falsos positivos e contínuos. Só contratos DI1 confirmados e com mês identificado entram na curva. Ela registra separadamente o mês do código, o timestamp original do servidor, a hipótese de último dia de negociação e as datas do calendário fornecido. As colunas de snapshot distinguem disponibilidade de cotação, seleção, sincronização e erro da consulta. Campos brutos de preços e milissegundos preservam o valor original.

O manifesto também registra `program_version`, a configuração efetiva e `falha_exportacao` se faltar um arquivo obrigatório ou ocorrer uma falha de escrita. Importe CSVs tratando timestamps e identificadores como texto quando o leitor arredondar inteiros.

Depois de finalizar os programas, copie os relatórios por terminal. Passe a pasta Files correspondente à opção de armazenamento utilizada.

~~~powershell
.\src\Importar-Relatorios-IFP.ps1 -PastaDeArquivos '<pasta de dados Clear>\MQL5\Files'
.\src\Importar-Relatorios-IFP.ps1 -PastaDeArquivos '<pasta de dados BTG>\MQL5\Files'
~~~

Com FILE_COMMON, passe a pasta Common\Files uma única vez. O importador reconhece os esquemas 0.01, 0.01.1 e 0.01.2, valida o pacote, ignora execuções ativas e falhas de exportação e preserva execuções já importadas. A pasta de destino é D:\mt5\WDO_Intermarket_Flow_Pro\reports. Para executar a regressão do importador com dados sintéticos, use `.\tests\Testar-Importacao-IFP.ps1`.

## Solução de problemas

- **Catálogo vazio ou servidor ausente.** Confirme o servidor e a conexão. Depois execute o inventário novamente.
- **Símbolo ou propriedade ausente.** Confira o nome no catálogo e revise os aliases. Consulte o código da propriedade individual no CSV.
- **Histórico parcial ou timer atrasado.** Reduza a lista, o intervalo consultado e o número de books. Observe erros, sincronização, limite de registros e lacunas incrementais.
- **Book sem níveis.** Compare inscrição, consultas, níveis válidos, eventos e alterações em uma janela de sessão com atividade.
- **Unidade desconhecida.** Confirme a convenção de cotação com a corretora ou outra fonte documentada para o símbolo daquele feed. Preserve o valor bruto e informe a fonte nos parâmetros.
- **Grade U.** Verifique a janela, a amostra, a sincronização e a evidência de sessão. Consulte os critérios em [Arquitetura](ARCHITECTURE.md).

