# WDO Intermarket Flow Pro · 0.01.1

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

O primeiro comando grava quatro binários por build, os logs e o recibo SHA-256 em logs\0.01.1. O segundo verifica o diretório de dados e usa os hashes da compilação limpa. Ao atualizar, o comando guarda os EX5 anteriores em logs\0.01.1\anteriores antes da substituição e confere os instalados. Os scripts ficam em MQL5\Scripts\WDO_IFP e o EA em MQL5\Experts\WDO_IFP. Para uma instância portátil ou mais de um diretório por instalação, informe o diretório de dados com -ClearDados ou -BTGDados.

## Execução

Em cada terminal, deixe a negociação algorítmica desativada, atualize o **Navegador** e abra um gráfico dedicado.

1. Arraste **WDO_IFP_Symbol_Diagnostic** de **Scripts → WDO_IFP** para o gráfico. Confira o inventário, a classificação por tipo e a disponibilidade de propriedades. Registre o servidor e escolha pelos nomes exatos do catálogo.
2. Execute **WDO_IFP_History_Diagnostic** no mesmo grupo. Informe InpSymbols com os nomes separados por vírgula. O padrão consulta 5, 15 e 60 minutos, a sessão de hoje e a sessão anterior. Para histórico adicional, ajuste InpAdditionalMinutes (até 10080) e, se necessário, InpAdditionalEnd no relógio do servidor.
3. Em **Expert Advisors → WDO_IFP**, arraste **WDO_IFP_Realtime_Diagnostic**. Use a mesma lista e combine o início nos dois terminais. O padrão é timer de 250 ms, duração de 15 minutos, até 12 ativos e até 6 tentativas de book. O EA finaliza a coleta e se remove do gráfico ao completar a duração. A remoção manual grava os totais acumulados e sinaliza interrupção.
4. Para executar a suíte independente, use **Scripts → WDO_IFP → IFP_DeterministicTests**. Os resultados ficam em MQL5\Files\WDO_IFP\testes. O script não usa as cotações nem o histórico do gráfico.
5. Siga o [roteiro de validação](docs/VALIDACAO_PREGAO.md) e importe os relatórios completos.

### Parâmetros

| Parâmetro | Uso |
|---|---|
| InpSymbols | Lista exata e sensível a maiúsculas, separada por vírgulas. A seleção automática prioriza contratos identificados, com diversificação por família. Uma lista explícita também permite consultar inativos, vencidos, personalizados e candidatos sob revisão. |
| InpAliases | Mapeia símbolos exatos para famílias, por exemplo ALIAS_DI=DI1;ALIAS_INDICE=IBOV. Use após verificar as especificações. |
| InpPrefixes | Prefixos conhecidos, separados por vírgulas. O classificador também reconhece marcadores e sufixos delimitados. |
| InpConfirmedUnits e InpUnitEvidence | Associe o símbolo exato à unidade de uma fonte verificada no feed atual. Exemplo DI1F27=percentual. Também são aceitos decimal, PU, preco_futuro e outra. O campo de evidência deve identificar a fonte. |
| InpImmediateDays, InpShortDays, InpMediumDays, InpLongDays | Limites configuráveis e estritamente crescentes, em dias corridos. Padrão 92, 365, 1095, 2555. |
| InpMinSamples, InpMinAggressionPercent, InpMinBookDepth, InpMinBookEvents, InpMinBookChanges, InpIdleSeconds | Limites da classificação indicativa e identificação de inatividade. |
| InpHistorySymbols, InpMaxTicksPerQuery, InpMaxCallsPerQuery | Limites do histórico. Padrão 12 símbolos e, por janela e modo, 30 mil registros e 128 chamadas. |
| InpTimerMs, InpDurationMinutes | Timer de 50, 100, 250, 500 ou 1000 ms. Duração de 5, 15, 30 ou 60 minutos. |
| InpRealtimeSymbols, InpBookSymbols, InpTimerBudgetMs, InpTickQueriesPerTimer, InpMaxBacklogSeconds | Controle do monitor. O limite de ativos e books é 32. O orçamento é menor que o intervalo solicitado do timer. |
| InpRawTicksPerQuery, InpRawTicksPerSymbol, InpRawBookSnapshotsPerSymbol, InpRawBookLevels | Exportações opcionais e limitadas. As amostras brutas vêm desativadas. |
| InpCommonFiles | Usa Terminal\Common\Files se ativado. O padrão usa a pasta MQL5\Files do próprio terminal. |

## Relatórios e exportação

Cada execução grava relatórios em `WDO_IFP\mercado\<corretora-servidor>\<execução>` no sandbox do MT5. O primeiro diretório usa `CLEAR`, `BTG` ou `MT5` com um hash de 16 dígitos hexadecimais da corretora e do servidor. O próximo usa a data local e um sufixo de 16 dígitos, com reserva exclusiva e nova tentativa em caso de colisão. Os nomes completos ficam no manifesto. A aba **Experts** mostra o caminho absoluto ao encerrar o pacote e detalha os caminhos, os comprimentos, o escopo e o código nas falhas de arquivo.

| Execução | CSVs produzidos |
|---|---|
| Inventário | symbols_inventory, symbol_metadata, interest_rate_curve, time_diagnostics e asset_quality |
| Histórico | tick_history_quality, aggression_flags, interest_rate_curve, time_diagnostics, asset_quality e raw_ticks opcional |
| Tempo real | realtime_quality, book_quality, aggression_flags, interest_rate_curve, time_diagnostics, asset_quality, raw_ticks e raw_book opcionais |

As três execuções geram diagnostics_summary.txt, diagnostics_errors.log e run_manifest.json. CSVs usam UTF-8, ponto e vírgula, ponto decimal, aspas convencionais, NA para ausências e cabeçalhos fixos em português. Datas seguem o formato AAAA-MM-DDThh:mm:ss, no relógio indicado por cada coluna. Campos em milissegundos preservam o inteiro original. O esquema 0.01.1 é registrado no manifesto e em cada linha de mercado. O manifesto também registra `program_version` e sinaliza `falha_exportacao` se faltar um arquivo obrigatório ou ocorrer uma falha de escrita. Importe CSVs tratando timestamps e identificadores como texto quando o leitor arredondar inteiros.

Depois de finalizar os programas, copie os relatórios por terminal. Passe a pasta Files correspondente à opção de armazenamento utilizada.

~~~powershell
.\src\Importar-Relatorios-IFP.ps1 -PastaDeArquivos '<pasta de dados Clear>\MQL5\Files'
.\src\Importar-Relatorios-IFP.ps1 -PastaDeArquivos '<pasta de dados BTG>\MQL5\Files'
~~~

Com FILE_COMMON, passe a pasta Common\Files uma única vez. O importador reconhece os esquemas 0.01 e 0.01.1, valida o pacote, ignora execuções ativas e falhas de exportação e preserva execuções já importadas. A pasta de destino é D:\mt5\WDO_Intermarket_Flow_Pro\reports. Para executar a regressão do importador com dados sintéticos, use `.\tests\Testar-Importacao-IFP.ps1`.

## Solução de problemas

- **Catálogo vazio ou servidor ausente.** Confirme o servidor e a conexão. Depois execute o inventário novamente.
- **Símbolo ou propriedade ausente.** Confira o nome no catálogo e revise os aliases. Consulte o código da propriedade individual no CSV.
- **Histórico parcial ou timer atrasado.** Reduza a lista, o intervalo consultado e o número de books. Observe erros, sincronização, limite de registros e lacunas incrementais.
- **Book sem níveis.** Compare inscrição, consultas, níveis válidos, eventos e alterações em uma janela de sessão com atividade.
- **Unidade desconhecida.** Confirme a convenção de cotação com a corretora ou outra fonte documentada para o símbolo daquele feed. Preserve o valor bruto e informe a fonte nos parâmetros.
- **Grade U.** Verifique a janela, a amostra, a sincronização e a evidência de sessão. Consulte os critérios em [Arquitetura](ARCHITECTURE.md).

