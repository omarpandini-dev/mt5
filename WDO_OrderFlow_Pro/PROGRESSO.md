# Progresso do WDO Order Flow Pro

## Cronograma

| Etapa | Escopo | Status |
| --- | --- | --- |
| 01 | Arquitetura e preparação | Concluída |
| 02 | Diagnóstico do feed Clear e BTG | Implementação concluída / validação do feed pendente |
| 03 | Motor de leitura de ticks | Implementação concluída / validação do feed pendente |
| 04 | Agressão e volume por preço | Pendente |
| 05 | Delta e CVD | Pendente |
| 06 | Motor de absorção | Pendente |
| 07 | Score e regiões de defesa | Pendente |
| 08 | Livro de ofertas e liquidez | Pendente |
| 09 | Possíveis icebergs | Pendente |
| 10 | Heatmap de liquidez | Pendente |
| 11 | Exaustão e divergências | Pendente |
| 12 | Confluência DOL e WDO | Pendente |
| 13 | Interface gráfica e bolhas | Pendente |
| 14 | Painel, controles e alertas | Pendente |
| 15 | Auditoria dos algoritmos | Pendente |
| 16 | Compilação e correções | Pendente |
| 17 | Documentação e entrega | Pendente |

## Etapa 01 — Arquitetura e preparação

- **Status:** concluída.
- **Arquivos criados:** `AGENTS.md` e `PROGRESSO.md`.
- **Arquivos preexistentes modificados:** nenhum.
- **Verificações realizadas:** inspeção do diretório inicialmente vazio, conferência dos arquivos entregues, do cronograma e dos contratos planejados e consulta à referência oficial do MQL5.
- **Compilação e testes de algoritmos:** inaplicáveis nesta etapa documental.
- **Problemas identificados:** nenhuma ocorrência na preparação. As capacidades dos feeds ainda aguardam medição.
- **Próxima etapa:** diagnóstico independente dos feeds da Clear e do BTG Pactual (Etapa 02).

### Decisões arquiteturais

- Os indicadores são pontos de entrada independentes. O principal coordena os módulos de domínio e a interface. O indicador de Delta e CVD usa o mesmo motor de fluxo em uma instância própria. O diagnóstico observa a disponibilidade e a qualidade dos dados por corretora e símbolo, inclusive antes da implementação do motor de leitura.
- Cada instância mantém estado transitório por símbolo e vencimento. O contexto carrega as propriedades consultadas no terminal, incluindo tamanho mínimo do tick, tamanho do contrato e vencimento. A confluência compara apenas saídas de contratos com vencimento compatível e confirmado. [Propriedades dos símbolos no MQL5](https://www.mql5.com/en/docs/constants/environment_state/marketinfoconstants)
- Ticks de negócio e instantâneos do livro seguem fluxos distintos. A classificação verifica os campos e indicadores de mudança do tick, já que uma atualização pode carregar valores anteriores. O cursor planejado precisa representar o progresso dentro de um mesmo milissegundo e preservar a multiplicidade dos registros ao reconciliar leituras sobrepostas. Quando o feed tornar a sequência ambígua, a qualidade dos agregados deve refletir essa limitação. [CopyTicks](https://www.mql5.com/en/docs/series/copyticks)
- Os manipuladores de eventos coordenam lotes limitados e atualizações incrementais. O livro é tratado como uma sequência de estados observados. O módulo filtra o símbolo dos eventos e libera cada subscrição que sua instância adquiriu. [OnBookEvent](https://www.mql5.com/en/docs/event_handlers/onbookevent) e [subscrições do livro](https://www.mql5.com/en/book/automation/marketbook/marketbook_add_release)
- Em uma desconexão, exponha a perda de cobertura. Na reconexão, retome o processamento quando a continuidade puder ser verificada. Uma mudança de timeframe exige realinhar os agregados por candle. Uma troca de contrato encerra o contexto antigo e inicia um novo estado de fluxo e livro.

### Interfaces planejadas

Os contratos abaixo descrevem dados e responsabilidades. As assinaturas MQL5 serão definidas nas etapas em que cada produtor e consumidor for implementado.

| Produtor | Entradas | Saídas e consumidores | Estado e ciclo de vida |
| --- | --- | --- | --- |
| `OrderFlow.mqh` | Contexto do contrato e timeframe, solicitações de atualização incremental. | Negócios observados com preço, horário, volume negociado e lado quando disponível. Agregados por preço e candle, Delta, CVD e estado de cobertura para o indicador principal, `Absorption.mqh` e `WDO_CVD_Delta.mq5`. | Mantém cursor, lotes e agregados limitados por contrato. Expõe sincronização, lacunas e classificação indeterminada. Realinha a agregação quando o timeframe muda. |
| `MarketDepth.mqh` | Contexto do contrato, notificações de book por símbolo e, nas etapas pertinentes, negócios observados do mesmo contrato. | Níveis de oferta por lado e preço, estado da subscrição, mudanças observadas de liquidez e evidências de reposição ou possível iceberg para o indicador principal. | Mantém subscrições próprias e uma janela limitada de estados observados. Invalida instantâneos desatualizados e libera subscrições ao encerrar o contexto. |
| `Absorption.mqh` | Agregados com cobertura conhecida, evolução do preço do mesmo contrato e parâmetros da detecção. | Eventos e estados de regiões com lado, preço ou faixa, score quando calculável, momento da transição e suficiência dos dados para o indicador principal. | Mantém regiões ativas limitadas por contrato e contexto temporal. Confirmação, reteste, rompimento e invalidação são transições datadas com base nas observações disponíveis até aquele momento. |
| `Visual.mqh` | Dados preparados pelo indicador principal, configuração visual e eventos dos controles. | Painel, bolhas, regiões e heatmap no gráfico. Ações dos controles retornam ao indicador coordenador. | Possui os objetos gráficos da instância, atualiza o que mudou e libera os recursos ao encerrar. |
| `WDO_Diagnostico.mq5` | Propriedades do símbolo e observações nativas de ticks e book em cada corretora. | Relatório independente sobre cobertura, campos observados, flags de agressão, volume negociado e disponibilidade do book. A medição orienta as etapas seguintes sem criar uma dependência de execução entre indicadores. | Mantém métricas da observação local e identifica a corretora, o símbolo e a janela avaliada. |

O indicador principal coordena a passagem dos dados entre os módulos. As saídas informam o contrato, o recorte temporal e a qualidade necessária para consumo. Valores ausentes, classificações indeterminadas e cobertura parcial são estados explícitos. Os motores de dados funcionam independentemente da renderização.

### Pendências

- Na Etapa 02, identificar os símbolos efetivamente disponibilizados em cada terminal da Clear e do BTG, incluindo WDO e DOL e seus vencimentos.
- Medir em sessão a disponibilidade e a consistência de negócios, flags de agressão, volume negociado, agrupamentos no mesmo milissegundo e profundidade do livro por corretora e símbolo.
- Usar o diagnóstico para embasar, nas etapas correspondentes, as regras de leitura sobreposta e recuperação de lacunas, a política de volume e classificação da agressão, os limites das janelas em memória e a referência de sessão do CVD.
- Confirmar a disponibilidade do MetaEditor na primeira etapa com código compilável.

## ETAPA 02 — IMPLEMENTAÇÃO CONCLUÍDA / VALIDAÇÃO DO FEED PENDENTE

- **Criado:** `WDO_Diagnostico.mq5`, indicador independente com painel, diagnóstico dos negócios, histórico, book e compatibilidade preliminar.
- **Modificado:** `PROGRESSO.md`.
- **Compilação:** MetaEditor 64 bits da Clear e do BTG, cada um com **0 erros e 0 warnings** nos logs da compilação do código final.
- **Verificações:** 30 cenários determinísticos aprovados em uma adaptação local das rotinas do código-fonte, com entradas controladas fora do terminal. Foram cobertos volume preferencial e fallback, flags e conflitos, Delta e percentuais, divisão por zero, multiplicidade no mesmo milissegundo, leituras sobrepostas, sincronização parcial, book vazio, falha de subscrição, ordenação do book, sessão, desconexão, reset e roteamento dos botões. A revisão estática também conferiu os manipuladores nativos, os caminhos de liberação de recursos e a ausência de chamadas para execução de ordens, persistência ou APIs externas.
- **Problema identificado na validação:** a cópia portátil isolada carregou o script MQL5 de teste e ficou sem registro de execução. As verificações determinísticas acima foram executadas fora do MetaTrader. O comportamento visual, os cliques no gráfico e as integrações com os feeds aguardam verificação no terminal.
- **Próxima etapa prevista:** Etapa 03, motor definitivo de leitura de ticks.

### Decisões técnicas

- O diagnóstico registra uma amostra por instância e contrato. Os ciclos de captura usam uma cadência de 50 ms e consultam `COPY_TICKS_ALL` quando há dados para ler e o símbolo está sincronizado. O painel segue um intervalo visual separado, com padrão de 250 ms. O primeiro tick conhecido delimita a amostra. O reset ou início pode excluir as ocorrências do milissegundo usado como referência. Na borda das leituras seguintes, o indicador compara o prefixo por sequência e preserva a multiplicidade de negócios idênticos. Uma divergência persistente ou saturação do lote força reancoragem adiante, com aviso de **CONTINUIDADE NÃO CONFIRMADA** na amostra. Lotes retornados com erro de sincronização aguardam nova leitura antes de alimentar as estatísticas. [CopyTicks](https://www.mql5.com/en/docs/series/copyticks)
- A classificação usa as flags nativas BUY e SELL. A ausência de ambas deixa o lado indeterminado. A presença simultânea deixa o lado ambíguo. O Delta considera os volumes dos dois lados classificados. A taxa de negócios classificados usa os negócios válidos como denominador e a de volume classificado usa o volume válido total. A cobertura de volume usa os registros candidatos, inclusive inconsistentes. O campo `volume_real` tem prioridade. O fallback `volume` requer evidência nativa de negócio ou atualização de volume. Um Last isolado conta como candidato com volume sem confirmação. A idade das atualizações usa o relógio monotônico local e mede o tempo desde a observação. [MqlTick](https://www.mql5.com/en/docs/constants/structures/mqltick)
- O histórico consulta os últimos 1, 5, 15 e 60 minutos com uma âncora comum no relógio do servidor e blocos de 30 segundos sem sobreposição. Cada consulta ocorre na abertura ou pelo botão **HISTÓRICO**, com repetição limitada por timeout. O painel indica a faixa efetivamente observada, os blocos sem erro, os campos detectados e o resultado da consulta. `DISPONÍVEL` indica retorno com dados e blocos sem erros. `SEM NEGÓCIOS NO INTERVALO` indica retorno vazio sem erro. Ambos descrevem a consulta e sua cobertura observada. [CopyTicksRange](https://www.mql5.com/en/docs/series/copyticksrange)
- O book contabiliza as notificações por símbolo e coleta instantâneos com cadência separada. O processamento se limita a 512 registros por leitura, e snapshots maiores sinalizam truncamento. A tabela agrupa níveis passivos por lado e preço e ignora ordens a mercado. A quantidade do book usa `MqlBookInfo.volume_real` com fallback no `volume` positivo. A taxa de mudanças compara instantâneos válidos consecutivos e depende dos estados que a plataforma disponibiliza no momento da leitura. Uma transição intermediária pode ocorrer entre dois instantâneos. [Eventos de book](https://www.mql5.com/en/book/automation/marketbook/marketbook_events) e [MarketBookGet](https://www.mql5.com/en/docs/marketinformation/marketbookget)
- As sessões usam os horários registrados para o símbolo no terminal e o horário estimado do servidor. Ao fechar, ficam visíveis as últimas observações disponíveis com indicação de desatualização. Um símbolo contínuo, sintético, de família declarada manualmente ou sem vencimento publicado recebe aviso de origem incerta. As nomenclaturas e capacidades efetivas de cada corretora ainda dependem da observação em pregão. [Sessões do símbolo](https://www.mql5.com/en/docs/marketinformation/symbolinfosessiontrade)

### Critérios experimentais e interpretação

Após **60 segundos de observação ativa**, cada grupo pode receber **COMPLETO NA AMOSTRA** pelos critérios abaixo. Os mínimos, a janela de frequência e a idade de referência são configuráveis.

| Grupo | Critérios iniciais de classificação completa |
| --- | --- |
| Negócios | Pelo menos 100 negócios válidos, 95% dos candidatos com Last, horário e volume válidos, origem e borda verificáveis na amostra e atualização recente de negócios. |
| Agressão | Critérios do grupo Negócios, presença das flags BUY e SELL, nenhum conflito e pelo menos 95% tanto dos negócios válidos quanto do volume válido com lado identificado. |
| Profundidade | Subscrição bem-sucedida, cinco instantâneos válidos na amostra, pelo menos 0,1 instantâneo válido/s na janela de 10 s e cinco níveis válidos por lado no último instantâneo. A observação precisa estar recente e o instantâneo livre de truncamento ou níveis inválidos. |
| Histórico | Quatro janelas com retorno de negócios e blocos sem erro. A de 60 min deve conter pelo menos 100 negócios válidos, 95% de volume válido por candidato, flags BUY e SELL sem conflito e 95% de identificação por registros válidos e por volume válido. |

**PARCIAL** indica evidência observada com alguma limitação. **INSUFICIENTE** indica que a amostra observada não atingiu os critérios mínimos. Uma sessão de baixa liquidez pode produzir esse resultado. **AGUARDANDO DADOS**, **SINCRONIZANDO**, **MERCADO FECHADO** e **DESCONECTADO** indicam o contexto da coleta. A referência inicial de desatualização é de cinco segundos.

A aba **COBERTURA** relaciona cada recurso futuro às dependências observadas. A confluência DOL/WDO permanece **NÃO VERIFICADO** neste indicador de um único contrato por instância. A comparação futura requer medir os dois contratos e confirmar vencimento comum.

### Instalação e validação em pregão

1. **Clear.** No MetaTrader 5 da Clear, abra **Arquivo → Abrir Pasta de Dados** e copie `WDO_Diagnostico.mq5` para `MQL5\Indicators` daquela instalação. Abra a cópia no MetaEditor da Clear e compile com **F7**. Atualize **Indicadores** no Navegador e carregue `WDO_Diagnostico` em um gráfico WDO. Repita em um gráfico DOL.
2. **BTG.** No MetaTrader 5 do BTG, abra a pasta de dados pelo mesmo menu. Copie o arquivo para `MQL5\Indicators` do BTG, compile com **F7** no MetaEditor do BTG, atualize o Navegador e carregue uma instância por contrato WDO e DOL. [Pastas de dados do MetaTrader 5](https://www.metatrader5.com/en/terminal/help/start_advanced/structure)
3. Em cada instância, confira símbolo, família e vencimento. Para nomes que não seguem a convenção WDO/DOL do indicador, selecione `FamiliaManual` após confirmar o contrato na corretora. Use **RESET** no início da observação. Aguarde pelo menos 60 segundos ativos e 100 negócios válidos. Abra **BOOK** e inicie **HISTÓRICO** para atualizar as janelas.
4. Clique em **RELATÓRIO**. O resumo aparece em **Caixa de Ferramentas → Experts**, o diário dos programas MQL5. O relatório contém informações agregadas da amostra. [Print no diário de programas MQL5](https://www.mql5.com/en/docs/common/print)

**Pendências de pregão:** confirmar, separadamente na Clear e no BTG, nomenclaturas e vencimentos, presença de BUY/SELL, validade do volume, continuidade dos negócios, cobertura histórica, subscrição do book, profundidade, frequência de snapshots e resposta a reconexão e virada de sessão. Conferir o painel, a tabela, os botões e o relatório em uma instância de cada corretora.

### Correção de inicialização — versão 1.01

A validação tratava a posição do painel como uma faixa numérica que excluía o canto superior direito, usado por padrão. O indicador agora aceita explicitamente os quatro cantos. A validação local confirmou os parâmetros padrão e os quatro cantos válidos, além da rejeição de cantos fora da enumeração, fonte vazia e largura inválida. A versão 1.01 compilou nos MetaEditors da Clear e do BTG com **0 erros e 0 warnings**. [Enumeração dos cantos do gráfico](https://www.mql5.com/en/docs/constants/objectconstants/enum_basecorner)

## ETAPA 03 — IMPLEMENTAÇÃO CONCLUÍDA / VALIDAÇÃO DO FEED PENDENTE

**Encerramento em 05/12/2026.** O diagnóstico versão 1.03 usa o motor compartilhado. Foram criados `OrderFlow.mqh`, `tests/OrderFlowTestes.mq5`, seu executável de teste e o [registro das verificações](tests/verificacao-etapa03.log). Foram atualizados `WDO_Diagnostico.mq5`, o binário local `WDO_Diagnostico.ex5` e este cronograma. O indicador mantém as abas AMOSTRA, BOOK e COBERTURA, a navegação, o relatório e a subscrição do livro por instância. A próxima etapa prevista é a 04, agressão e volume por preço.

### O que os dados da Etapa 02 permitem concluir

- **WDO, continuidade.** A captura anterior consultava todos os ticks em páginas de 2.048 registros e guardava como testemunha somente o último milissegundo. Depois de três divergências, deslocava a leitura até a cotação mais recente. Isso podia saltar o trecho intermediário e tornar uma divergência transitória uma lacuna permanente. O relatório de 02/12 não contém as duas sequências originais nem seus limites. A causa da primeira divergência continua indeterminada.
- **WDO, histórico.** O destino de `CopyTicksRange` tinha 8.192 posições para cada bloco de 30 s. O 4407 é compatível com a capacidade insuficiente do destino estático. O código aceitava registros parciais, decrementava os blocos pendentes e seguia em frente. A amostra informa um código agregado e 38/120 blocos sem erro. A causa de cada um dos demais blocos exige medição por consulta. [Retornos e limites de CopyTicksRange](https://www.mql5.com/en/docs/series/copyticksrange)
- **DOL, histórico.** A avaliação geral exigia ausência de conflitos, presença de BUY e SELL, percentuais mínimos de agressão, volume e tamanho mínimo da amostra. Qualquer um desses critérios podia produzir PARCIAL com quatro janelas disponíveis. O registro de 04/12 permite identificar a falha na regra, mas não qual predicado específico falhou no histórico daquela execução. Agora a avaliação histórica usa o resultado técnico e as pendências de seus blocos. Volume e agressão têm avaliações próprias.
- As duas amostras da Clear, build 6308, são observações do usuário em pregões diferentes. Não sustentam comparação de liquidez, confluência, validação da unidade financeira ou auditoria integral dos negócios. O BTG ainda requer coleta própria.

### Motor, contrato dos eventos e continuidade

`COrderFlowEngine` possui configuração, propriedades, cursor, testemunha ordenada, acumuladores de histórico e de tempo real, qualidade e fila circular próprios. O indicador seleciona o símbolo, verifica sua sincronização, consulta as propriedades no terminal e monitora mudanças de servidor e vencimento. Cada gráfico e consumidor usa o contexto do contrato correspondente. O livro permanece no diagnóstico.

1. O motor consulta `COPY_TICKS_TRADE` por início inclusivo e quantidade limitada. Uma posição extra serve de sentinela. A janela começa com 2 s. Cada leitura confere a sequência em ordem, incluindo a multiplicidade e todos os campos observáveis de `MqlTick`. Só o sufixo novo segue para normalização. Uma página que termina dentro de um grupo denso só autoriza publicar a parte delimitada antes desse milissegundo. Grupos inteiros já conferidos podem sair da janela para abrir espaço. O cursor continua aceitando acréscimos no último milissegundo. [CopyTicks](https://www.mql5.com/en/docs/series/copyticks)
2. BID/ASK isolados são cotações. LAST, VOLUME, BUY ou SELL formam um candidato. LAST isolado pode carregar volume anterior e fica com volume sem confirmação. VOLUME ou flags de direção permitem usar `volume_real` positivo e finito, com fallback para `volume` positivo. Um candidato precisa de timestamp coerente, Last positivo na grade e volume confirmado. Um preço fora da grade conserva o valor bruto e uma razão de invalidação.
3. Somente BUY classifica compra e somente SELL classifica venda. Ambas classificam um único evento ambíguo. Nenhuma deixa o lado desconhecido. Se válidos, os dois últimos grupos entram no volume sem classificação. O total soma compra, venda e volume sem classificação. O Delta subtrai venda de compra. O modo emitido é nativo. [Campos e flags de MqlTick](https://www.mql5.com/en/docs/constants/structures/mqltick)
4. Uma consulta guarda limites pedidos, retorno, erro, sincronização, extremos retornados e capacidade. Resultado positivo com erro ou sem sincronismo fica provisório. A recuperação volta à faixa pendente, compara a evidência disponível e preserva o cursor publicado. Uma permuta adjacente observável recebe motivo específico. Outras alterações de conteúdo podem admitir mais de uma explicação. A ausência de sincronização do símbolo suspende a captura. A reconexão volta à última fronteira verificável.
5. Divergência persistente por três tentativas encerra o segmento. O motor informa faixa afetada, motivo, novo segmento e número acumulado de interrupções. Uma inconsistência do prefixo isola a faixa antiga e permite ler o trecho seguinte. Um único milissegundo impossível de acomodar recebe lacuna explícita. `LacunaDoSegmento` fornece a data local da detecção e os extremos do mercado para até 64 transições recentes. A melhora do estado atual conserva a indicação acumulada de lacunas.
6. `Ler` recebe a posição de um consumidor e devolve cópias dos candidatos normalizados de um único segmento por chamada. Cada evento conserva registro original, símbolo, lado, método, fonte do volume, índice de preço, validade, origem histórica e relógios de observação. O consumidor deve verificar `valido`, `perda` e `mudou_segmento`. Perda no anel indica atraso daquele leitor. Uma descontinuidade do produtor exige reiniciar ou marcar como parcial o cálculo dependente. O ID sequencial pertence à instância. A B3 não fornece um ID exclusivo por meio de `MqlTick`.

**Inicialização e RESET.** O padrão usa a primeira borda observada como referência e conta somente o sufixo posterior. Na inicialização opcional de 1, 5, 15 ou 60 minutos, o motor fixa o último timestamp observado e seu prefixo naquele milissegundo. Processa o histórico até essa fronteira e alcança o fluxo atual nos eventos seguintes. Novas ocorrências idênticas no mesmo milissegundo entram na amostra ao vivo depois da multiplicidade inicial. Uma consulta inicial que precisa ser refeita sinaliza a incerteza da fronteira. O relatório mostra início solicitado, primeiro e último negócio histórico válido e fronteira ao vivo. A estatística histórica fica separada da aba AMOSTRA.

RESET inicia outra amostra em tempo real, zera acumuladores e taxas, estabelece uma nova referência e conserva a subscrição válida do book. A troca de contrato ou servidor reinicia o contexto de fluxo, histórico e book. Ressincronizar conserva os dados publicados e exige nova conferência da borda. Após remoção, troca de timeframe ou reinício do terminal, a nova instância começa em memória com a política de inicialização configurada.

### Histórico, unidades e limites

As quatro janelas de 1, 5, 15 e 60 minutos compartilham uma âncora e os mesmos blocos. Cada intervalo inclui os dois extremos. Uma divisão em `[de,corte]` e `[corte+1,até]` preserva a fronteira. O tamanho inicial é 30 s, com redução sob saturação ou timeout recuperável e aumento até 120 s em regiões esparsas. Erro 4407 e insuficiência de memória acionam subdivisão ou ampliação da página no caso de 1 ms. Evidência provisória é comparada antes de aceitar o bloco recuperado. Falhas definitivas mantêm blocos pendentes, faixa e motivo.

Os arrays de páginas, prefixos, evidência e eventos são dinâmicos e limitados. Há uma exceção deliberada na chamada histórica nativa. Como `CopyTicksRange` não recebe um limite de quantidade, seu destino de transporte tem 32.769 posições por instância de histórico. Um destino dinâmico nessa chamada poderia crescer dentro do terminal antes da verificação de memória. A página de trabalho respeita o lote configurado e o destino nativo fornece um 4407 observável quando necessário. A pilha iterativa tem 64 posições, com até 4.096 chamadas por avaliação histórica. Ao atingir esse teto, a cobertura exibe os blocos restantes. [Memória e erros do histórico](https://www.mql5.com/en/docs/series/copyticksrange)

DISPONÍVEL indica dados retornados em blocos concluídos. SEM NEGÓCIOS NO INTERVALO indica resposta vazia sem erro naquela janela. Os extremos mostrados são os dos registros observados. Um primeiro negócio distante do início é compatível com um intervalo esparso. A completude da bolsa permanece sem auditoria independente. O histórico separa retornos de tentativas, registros aceitos e pendências.

O spread operacional usa Ask menos Bid. A divisão pelo tamanho do tick fornece ticks e a divisão por `SYMBOL_POINT` fornece unidades internas MT5. Uma diferença de 0,5 com grade 0,5 e point 0,001 produz 1 tick e 500 unidades internas. As propriedades financeiras incluem valores de tick geral, de lucro e de perda, moeda do valor do tick, moeda de lucro, lote mínimo, passo, tamanho do contrato e vencimento. A equivalência DOL/WDO exige identificação dos dois contratos pelo chamador, unidade individual confirmada para ambos, moedas compatíveis, mesmo vencimento e razão financeira verificada. O diagnóstico mantém as unidades sem confirmação e preserva o volume bruto. [Propriedades do símbolo](https://www.mql5.com/en/docs/constants/environment_state/marketinfoconstants)

O timer padrão é 50 ms e o painel usa 250 ms. O lote começa em 2.048 registros e pode atingir 32.768, com anel padrão de 50.000 eventos. O orçamento de 10 ms orienta as fatias de trabalho e dá prioridade ao fluxo corrente. A chamada interna do terminal e a verificação de uma página limitada podem ultrapassá-lo. O relatório exibe ciclo e pico medidos do motor, ocupação do anel e estimativa dos buffers principais, excluindo o conteúdo variável de strings e a memória interna do MT5. As taxas do motor aceitam janelas de 1 a 300 s, inclusive 1, 5, 10 e 60 s, em baldes de um segundo. Negociação usa o timestamp de mercado. Observação local usa a obtenção do lote e processamento usa o ciclo de publicação. O painel mede suas próprias atualizações. A idade local de uma observação não mede latência da corretora.

### Compilação e verificações executadas

| MetaEditor | Diagnóstico | Script técnico |
| --- | --- | --- |
| Clear 5.0.0.6308 | 0 erros, 0 avisos | 0 erros, 0 avisos |
| BTG 5.0.0.6316 | 0 erros, 0 avisos | 0 erros, 0 avisos |

Os binários entregues na pasta do projeto são da compilação Clear 6308. Nenhum indicador instalado foi substituído. A tentativa de iniciar o script diretamente em um gráfico da cópia portátil registrou apenas seu carregamento. A execução comprovada ocorreu no agente local 6308 em **cálculo matemático**, por um adaptador temporário que chamou a mesma suíte MQL5. Essa modalidade executa o código sem gerar ticks de mercado. O teste usou somente a fonte sintética em memória. [Modo de cálculo matemático do MT5](https://www.mql5.com/en/book/automation/tester/tester_math_calc)

**Resultado final de 28/28 cenários aprovados.** Os casos 01–18 correspondem aos 18 itens de aceitação. Entre os resultados, 3 registros idênticos somaram 30, a quarta ocorrência elevou o total a 40 e repetir a consulta preservou 40. O caso de flags conflitantes produziu volume 210, Delta 20, um ambíguo e um desconhecido. As verificações aritméticas dos exemplos WDO e DOL produziram 27.017 / −6.538 e 1.760 / −785. Os casos 19–28 verificaram saturação extrema, RESET, fallback e preço fora da grade, reordenação recuperável, entrega por segmento, desaparecimento de evidência provisória, borda cheia com sufixo válido, retorno negativo e duas falhas de cobertura histórica. A execução identificou um contador de IDs sem inicialização explícita numa instância local. A correção está incluída nos binários finais. O registro de verificação contém o resultado de cada cenário e os hashes dos fontes.

### Roteiro de validação em pregão

1. **Instalação.** Na pasta de dados do MT5 em avaliação, colocar `WDO_Diagnostico.mq5` e `OrderFlow.mqh` juntos em `MQL5\Indicators\WDO_OrderFlow_Pro` e compilar o indicador com F7. Como alternativa, usar o EX5 do projeto em uma pasta própria de Indicators. Para repetir os cenários no terminal, copiar `tests/OrderFlowTestes.ex5` para Scripts, executá-lo em um gráfico e conferir `OF03 RESULTADO 28/28` em Caixa de Ferramentas → Experts.
2. **Clear, WDOF27.** Confirmar símbolo e vencimento, observar ao menos 15 minutos de pregão movimentado e gerar RELATÓRIO. Repetir HISTÓRICO e registrar, para 60 minutos, 4407, tentativas, subdivisões, pendências e faixa efetivamente observada. Conferir lacunas, segmentos, recuperações e custo dos ciclos.
3. **Clear, DOLF27.** Observar pelo menos 15 minutos. Conferir negociações válidas, volumes por lado, ambíguos, desconhecidos, percentuais e estado das quatro janelas. Um trecho vazio com sucesso técnico deve ser distinguível de indisponibilidade.
4. **Simultâneo e RESET.** Abrir WDO e DOL de mesmo vencimento confirmado. Conferir que um relatório identifica somente o contrato do gráfico correspondente. Gerar um relatório por instância, usar RESET em apenas uma e verificar a nova referência, os contadores, o book e a continuidade da outra.
5. **Reconexão.** Preferir ambiente demonstrativo sem posições e sem executar operações. Interromper e restabelecer a conexão. Verificar a faixa recuperada, a multiplicidade na borda, a ausência de republicação e a indicação de lacuna se faltar histórico. Quando disponível, comparar contagem e volume de um intervalo fechado com outra visualização confiável de Times & Trades, anotando a origem e os limites temporais.
6. **BTG.** Repetir separadamente com os nomes e propriedades publicados pelo seu terminal. A compilação confirma compatibilidade do código com o MetaEditor testado. A qualidade do feed, o comportamento visual, os botões, o book e o desempenho efetivo nos dois ambientes aguardam verificação em sessão.

