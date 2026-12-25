# Progresso do WDO Order Flow Pro

## Cronograma

| Etapa | Escopo | Status |
| --- | --- | --- |
| 01 | Arquitetura e preparação | Concluída |
| 02 | Diagnóstico do feed Clear e BTG | Implementação concluída / validação do feed pendente |
| 03 | Motor de leitura de ticks | Implementação concluída / validação do feed pendente |
| 03.1 | Correção da continuidade dos negócios | Implementação concluída / revalidação em pregão pendente |
| 03.2 | Cobertura histórica e divergências persistentes | Implementação concluída / validação em pregão pendente |
| 03.3 | Estabilização e medição de inclusões tardias | Implementação concluída / amostra WDO Clear validada pelo usuário / DOL e BTG pendentes |
| 04 | Agressão e volume por preço | Amostra WDOF27 da Clear validada pelo usuário / DOL e BTG pendentes |
| 04.1 | Correção da exibição do Delta negativo | Implementação e testes concluídos / validação visual em pregão pendente |
| 05 | Delta e CVD | WDOF27 M1 Clear avaliado pelo usuário em 16/12/2026 |
| 05.1 | Auditoria e ajustes do Delta e CVD | Entrega 1.08.1 / validação em pregão pendente |
| 06 | Motor de absorção | 1.09 avaliada preliminarmente no WDO da Clear em 18/12/2026 |
| 06.1 | Auditoria e refinamento da absorção | Entrega 1.09.1 / validação em pregão pendente |
| 06.2 | Estabilidade e casos extremos da absorção | Implementação 1.09.2 concluída / validação em pregão pendente |
| 07 | Score e regiões de potencial defesa | Implementação 1.10 concluída / validação em pregão pendente |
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

## Etapa 03.1 — Correção da continuidade dos negócios

**Encerramento em 07/12/2026.** Diagnóstico **1.04**. Foram modificados `OrderFlow.mqh`, `WDO_Diagnostico.mq5`, `tests/OrderFlowTestes.mq5`, os dois EX5 e `PROGRESSO.md`. Foi criado `tests/verificacao-etapa031.log`. A etapa termina com a correção do motor e a revalidação em pregão pendente. A Etapa 04 continua prevista após essa validação.

### Auditoria da amostra da Clear

A amostra válida para esta auditoria é a coleta de 07/12/2026 no **WDOF27**, build **6380**, com 14.419 negócios válidos, volume total 187.953, volume real válido de 100%, 40.882 consultas, 480.556 registros reconciliados, nove divergências e zero erros exibidos. A última referência da lacuna era **2026.12.07 14:08:09.457**. O histórico retornou 224, 1.571, 3.935 e 21.792 registros nas janelas de 1, 5, 15 e 60 min, sem pendências. O book mostrou 10/10 níveis, 2,9 snapshots válidos/s e 7.370 mudanças observadas.

- **Mecanismo confirmado na 1.03.** A função `Divergencia` retornava `conteúdo anterior alterado ou reordenado` no primeiro par incompatível do mesmo milissegundo, quando a resposta ainda tinha um registro naquela posição e a função não reconhecia a permuta adjacente exata. A comparação posicional exigia igualdade de `time`, `time_msc`, flags, Bid, Ask, Last, `volume` e `volume_real`. Permutações mais longas, metadados diferentes, representação de `double` e revisões de preço, volume ou agressão podiam cair na mesma mensagem. Depois de três falhas de confirmação, o motor mantinha o acumulado anterior e abria um segmento. Uma mudança somente na ordem já era suficiente para iniciar esse caminho.
- **Ocorrência em pregão.** O resumo não contém as consultas comparadas. A causa das nove divergências permanece indeterminada. Retornos parciais sem erro e sincronização tardia continuam hipóteses. O MT5 pode devolver os ticks disponíveis antes de concluir a sincronização de sua base de ticks em indicadores. O estado conectado e sincronizado observado no print não caracteriza cada consulta anterior. [CopyTicks](https://www.mql5.com/en/docs/series/copyticks)
- **Duração e frequência.** A 1.03 exibia `TimeLocal()` no início, `TimeTradeServer()` no relógio do servidor e somava tempo ativo apenas enquanto conectado, sincronizado e com sessão diferente de fechada. A distância nominal dos horários 13:26:56 e 14:11:37 é 44 min 41 s, mas a subtração usa relógios distintos. A coleta não permite decompor os 268 s exibidos. `OnCalculate` e `OnTimer` compartilhavam `proxima_amostra`, com 50 ms por padrão entre capturas ordinárias. Logo, os eventos podiam disputar a mesma oportunidade de captura e o segundo ficava bloqueado. A sobreposição ainda era consultada mesmo com a referência de mercado inalterada. A taxa efetiva e a configuração da amostra precisam ser conferidas no terminal.

### Comportamento da 1.04

- A sobreposição é conferida por grupo de milissegundo. A chave econômica preserva preço na grade, volume utilizado, fonte e presença do campo inteiro, flags de negócio e agressão nativa. Bid, Ask, flags de cotação e diferenças de representação do mesmo preço na grade podem ser classificados como metadados. O volume negociado é comparado sem tolerância. O primeiro caminho continua linear para sequência idêntica. Grupos divergentes usam ordenação limitada de índices e correspondência por multiplicidade, priorizando registros brutos iguais quando distinguíveis. Uma repetição concilia uma ocorrência. Um excedente compatível só é publicado na borda aberta ou após ela. Uma inserção dentro de um milissegundo já verificado requer confirmação. A ordem retornada orienta a entrega. O feed não prova a cronologia dentro do grupo. [Campos de MqlTick](https://www.mql5.com/en/docs/constants/structures/mqltick)
- A recuperação preserva o cursor publicado e a faixa pendente. A primeira releitura fica disponível após 50 ms e a segunda após mais 150 ms, ajustadas aos eventos efetivamente entregues. A perda de sincronismo mantém a leitura em espera. Três tentativas malsucedidas encerram o segmento, preservam os acumuladores e retomam pela faixa posterior. A evidência provisória positiva é conciliada por multiplicidade. Na borda já publicada ela só é retida como testemunha se contém as ocorrências publicadas, e o trecho mais antigo privilegia a testemunha aceita. Durante uma pausa, um lote já conciliado fica em memória para terminar a entrega antes de verificar sua borda na retomada.
- O painel e **RELATÓRIO** distinguem tentativas divergentes, recuperações de episódios, reordenações, alterações de metadados, incompatibilidades econômicas, consultas incompletas, falhas persistentes e interrupções. Uma mesma consulta pode contribuir para mais de uma categoria. O relatório conserva os limites e o retorno da última consulta divergente. Os detalhes da interrupção indicam o intervalo sem cobertura confirmada e o recorte da evidência com quantidade de ocorrências incompatíveis ou ausentes, quando determinável. Essa quantidade é observada na comparação e não permite inferir quantos negócios a bolsa publicou. A quebra horizontal mede o texto em pixels, com paginação vertical e motivo completo no relatório.
- Duração total, do segmento, coleta ativa e tempo desconectado usam `GetTickCount64()`. O tempo conectado sem coleta fecha a soma com a coleta ativa e o tempo desconectado. Coleta ativa corresponde ao último estado observado conectado, sincronizado, sem indicação de sessão fechada e com cotação utilizável. Os relógios local e do servidor são exibidos separadamente. A cadência normal continua configurável e compartilhada. O relatório mede consultas por evento, bloqueios pela cadência, páginas sem novidade, média, último valor e pico de `CopyTicks`, reconciliação, processamento, renderização e ciclo integral. `CopyTicksRange`, consultas de referência e cotação têm medições próprias. [GetTickCount64](https://www.mql5.com/en/docs/common/gettickcount64) [TextGetSize](https://www.mql5.com/en/docs/objects/textgetsize)

### Verificações e pendências

- **49/49 cenários aprovados**, incluindo os 28 anteriores e 21 novos. O cenário 22 conserva o mesmo estímulo da suíte anterior e agora exige conciliação imediata da permutação. Os novos cenários incluem grupos densos com duplicatas, preço na grade e revisão de um valor de volume, consulta incompleta com e sem erro, ordem inválida entre milissegundos, inserção tardia, nova fronteira, ausência de republicação, durações e RESET. A execução ocorreu no MT5 portátil da Clear build 6380 em cálculo matemático, com fonte sintética em memória. Um adaptador temporário verificou também a quebra do texto com `TextGetSize` a 168, 308 e 680 px. As três larguras preservaram a mensagem de teste dentro da largura disponível. [Registro das verificações](tests/verificacao-etapa031.log) [Modo de cálculo matemático do MT5](https://www.mql5.com/en/book/automation/tester/tester_math_calc)
- **MetaEditors Clear e BTG 5.0.0.6380.** O indicador e o script de testes compilaram em ambos com **0 erros e 0 avisos**. As compilações usaram cópias dos fontes em diretório temporário. Os EX5 entregues na pasta do projeto correspondem à compilação Clear. Para repetir no terminal, instale `tests/OrderFlowTestes.ex5` em `MQL5\Scripts` e procure `OF03.1 RESULTADO 49/49` na aba **Experts**.
- A inspeção e os cenários sintéticos cobrem preservação da classificação nativa de agressão, do spread, das quatro janelas históricas, da paginação de ticks e do fluxo de RESET. O funcionamento com o feed, a interface gráfica, as assinaturas do book e o custo em pregão ainda precisam ser conferidos. A janela retida limita a auditoria retroativa. A sincronização do símbolo e uma consulta bem-sucedida não comprovam completude perante a bolsa.

### Roteiro em pregão

1. Em cada pasta de dados, copie `WDO_Diagnostico.mq5` e `OrderFlow.mqh` juntos para `MQL5\Indicators\WDO_OrderFlow_Pro` e compile com F7, ou instale o EX5 entregue. Confirme a versão **1.04** no painel. Na Clear, carregue no **WDOF27**, verifique o vencimento e comece com **RESET**. Observe ao menos 15 minutos de pregão movimentado com a configuração padrão.
2. Abra **AMOSTRA**, percorra **CONTINUIDADE E DURAÇÃO** com as setas e clique em **RELATÓRIO**. Em **Caixa de Ferramentas → Experts**, confira as categorias de divergência, a faixa afetada e o motivo integral. Compare a soma dos três estados com o total monotônico. Compare as consultas atribuídas a `OnCalculate`, `OnTimer` e RESET, páginas sem novidade e médias e picos de cada fase.
3. Abra **HISTÓRICO** e **BOOK**. Confira o término das quatro janelas, pendências, profundidade, cadência e spread em pontos de cotação, ticks e unidades MT5. Compare contagem e volume com outra fonte confiável do mesmo contrato e de um intervalo fechado, quando disponível. Repita em gráfico estreito para conferir a leitura e a paginação do motivo.
4. Em ambiente demonstrativo sem posições, repita com uma reconexão e depois RESET. Confira retomada, preservação do acumulado publicado e indicação de lacuna quando a faixa continuar sem confirmação. Repita separadamente em DOL e no BTG e guarde um relatório agregado por símbolo e corretora.

## ETAPA 03.2 — IMPLEMENTAÇÃO CONCLUÍDA / VALIDAÇÃO EM PREGÃO PENDENTE

**Encerramento em 08/12/2026.** Diagnóstico e scripts **1.05**. Foram modificados `OrderFlow.mqh`, `WDO_Diagnostico.mq5`, `tests/OrderFlowTestes.mq5`, seus EX5 e este cronograma. Foram criados `WDO_Historico_Repetido.mq5`, seu EX5 e o [registro das verificações](tests/verificacao-etapa032.log). A Etapa 04 está pendente, após a validação em pregão.

### Diagnóstico da amostra de 08/12 na Clear

- **4407 na versão 1.04.** A chamada nativa era `CopyTicksRange(ativo,recepcao,COPY_TICKS_TRADE,(ulong)de,(ulong)ate)`. O destino fixo `MqlTick recepcao[32769]` tem 32.769 posições, inclusive no teste executado no build 6380. A função recebe os dois extremos inclusivos e não recebe quantidade máxima. O limite configurável de 2.048 a 32.768 da página só afetava a cópia do destino nativo para o array de trabalho. `ResetLastError()` era chamado antes da consulta, e `GetLastError()` imediatamente depois. Pela referência do MQL5, 4407 informa insuficiência do destino estático. Um retorno positivo com esse erro é provisório. Para aquele pregão ficaram registrados 7.801 registros aceitos em 15 e 60 minutos, todos provenientes das faixas de até 15 minutos segundo os contadores informados. Faltam os limites e retornos nativos por chamada para identificar a causa de cada rejeição ou verificar eventual sincronização incompleta. [CopyTicksRange](https://www.mql5.com/en/docs/series/copyticksrange)
- **Escalada de trabalho.** A 1.04 subdividia a faixa sempre que recebia 4407 e havia espaço na pilha, mesmo sem registros ou prova de densidade. A largura global encolhia junto com o subintervalo e podia fragmentar o restante em faixas minúsculas. Cada divisão reiniciava as tentativas. Em 1 ms, o código ampliava a página de trabalho sem ampliar o destino nativo. Os blocos de 1, 5, 15 e 60 minutos eram avaliados do anel mais recente para o mais antigo, com a metade temporal anterior primeiro em cada subdivisão. O desenho explica como o trabalho podia crescer sem confirmar os 45 minutos anteriores. No código auditado, `chamadas` conta as invocações da fonte e `tentativas` conta respostas rejeitadas por janela. Uma faixa que entra nas quatro janelas contribui para cada contador correspondente. Os 4.090 rejeitados e os nove blocos concluídos exigiriam ao menos 4.099 chamadas se fossem da mesma execução desse código, acima de seu teto nominal de 4.096. O resumo fornecido não permite reconciliar esses contadores nem atribuir as 521 subdivisões a retornos específicos.
- **Continuidade.** A mensagem de milissegundo encerrado vem de uma ocorrência econômica adicional em um timestamp estritamente anterior à fronteira publicada, dentro da sobreposição retida, com três falhas na recuperação. Uma ocorrência que sobra indica inclusão tardia observada. A falta de uma ocorrência compatível indica ausência naquela consulta. Falta e sobra no mesmo grupo sustentam uma possível correção ou substituição. A 1.05 registra essas evidências, a multiplicidade, os limites, o código de erro e o estado da consulta. Reordenação e mudanças apenas de metadados continuam conciliáveis quando a multiplicidade econômica é preservada. O relato de 12:54:00.570 não inclui os registros comparados. A publicação tardia, a sincronização incompleta e respostas inconsistentes da base do terminal continuam hipóteses para o episódio real. Os contadores podem se sobrepor.
- **Pico de 225,297 ms.** O resumo da 1.04 não identifica a fase desse ciclo. A 1.05 registra o evento e a distribuição do maior ciclo entre consulta ao vivo, consulta histórica, reconciliação, processamento, referência, cotação, book, renderização e demais operações. O painel e o relatório mantêm a cadência padrão de 50 ms. O relatório traz máximos, médias e limites superiores aproximados para P95 e P99 por fase. A medição de desempenho efetivo depende de nova coleta.
- **Cortes no painel.** A quebra da 1.04 usava apenas a largura em pixels e o painel guardava até 256 linhas. O MT5 armazena até 63 unidades UTF-16 em `OBJPROP_TEXT` dos rótulos, mesmo quando há largura disponível. A 1.05 aplica os dois limites, aloca linhas conforme a paginação e mantém a faixa, o motivo, as recuperações, os tempos e as unidades do spread no relatório. [Limite dos rótulos no MQL5](https://www.mql5.com/en/articles/25236)

### Histórico e continuidade na 1.05

- O botão **HISTÓRICO** usa sua própria fonte e array dinâmico em `CopyTicks` com `COPY_TICKS_TRADE`, início da faixa e `count` explícito. A página normal pede `LoteInicial+1` registros, 2.049 por padrão. Um milissegundo isolado e saturado pode usar `LoteMaximo+1`, limitado a 32.769 posições. O recorte lógico começa com 1 a 120 s e descarta registros posteriores ao limite inclusivo. Uma sentinela ainda na faixa indica saturação. A divisão usa a fronteira anterior à sentinela ou isola o primeiro milissegundo se a sentinela coincidir com ele. Os filhos são adjacentes, sem sobreposição. Retornos com erro ficam fora dos totais. A recuperação confere as ocorrências provisórias da faixa por multiplicidade econômica antes da aceitação. O script de comparação exata continua com `CopyTicksRange` e destino estático para impor um teto à alocação. Pré-dimensionar um array dinâmico para `CopyTicksRange` deixaria o terminal livre para ampliá-lo. [CopyTicks](https://www.mql5.com/en/docs/series/copyticks) [CopyTicksRange](https://www.mql5.com/en/docs/series/copyticksrange)
- A avaliação trabalha com uma chamada por evento, até três consultas por faixa, 18 níveis de subdivisão, 512 chamadas no total e 120 s monotônicos. Uma resposta lenta adia a próxima consulta histórica em 250 ms. Um 4407 positivo sem evidência de saturação permite uma divisão exploratória por ramo. Um 4407 vazio repete a faixa limitada e termina com motivo explícito. As testemunhas de retorno parcial ficam limitadas a 16 recortes e a três páginas de registros por bloco. O limite de trabalho orienta a publicação em fatias e a captura corrente tem prioridade. A chamada nativa e a conferência de uma página têm duração própria e podem ultrapassar o orçamento de um evento. O MT5 pode compartilhar a sincronização e o cache do símbolo entre consultas. O cursor publicado, os segmentos, os lotes e os acumuladores continuam separados em memória.
- `Continuidade` expõe o identificador do segmento, seu início de mercado e de observação, qualidade atual, fronteira lida e faixa pendente. `LacunaDoSegmento` informa a interrupção que originou um segmento, para até 64 transições recentes. `JanelaAtualConfirmada` verifica se um recorte está dentro da parte confirmada do segmento corrente. O consumidor usa `Ler` e `mudou_segmento` para reiniciar aquecimento. Se a 03.2 detectar uma lacuna, o acumulado publicado continua disponível com sua indicação de cobertura parcial. Janelas posteriores voltam a ser elegíveis dentro do novo segmento após a reconciliação.
- `WDO_Historico_Repetido` compara de duas a seis consultas exatas para o símbolo do gráfico, com intervalo encerrado de até 120 s no relógio do servidor. As leituras íntegras são comparadas em memória, com quantidade de negócios válidos, volumes total, comprador, vendedor, desconhecido e ambíguo, Delta e diferenças de multiplicidade, economia e metadados. Respostas provisórias aparecem à parte. O diário de programas MQL5 recebe somente resumos. Os resultados descrevem a base do terminal.

### Verificações executadas

- **72/72 cenários determinísticos aprovados**, com os 49 anteriores e 23 adicionais. A execução ocorreu em MQL5 no MT5 portátil da Clear 6380, em modo de cálculo matemático com fonte sintética em memória. A capacidade do destino estático foi medida no código e os erros de transporte foram injetados nos testes. O adaptador temporário conferiu a quebra integral em painéis de 168, 308, 680 e 1.500 px, com limite de 63 unidades por rótulo. Essa verificação mediu textos e paginação em memória. O desenho no gráfico, os botões e o desempenho ao vivo aguardam pregão. [Registro das verificações](tests/verificacao-etapa032.log)
- **Clear e BTG, MetaEditor 5.0.0.6380.** O indicador, o script de comparação e a suíte de testes compilaram em cada editor com **0 erros e 0 avisos**. Os três EX5 entregues são da compilação da Clear. Os arquivos instalados dos dois terminais permaneceram intactos. Para repetir a suíte, execute `OrderFlowTestes.ex5` e procure `OF03.2 RESULTADO 72/72` em **Experts**.

### Roteiro de validação em pregão

1. Instale os EX5 da versão 1.05 na pasta de dados do terminal, com `WDO_Diagnostico.ex5` em **Indicators** e `WDO_Historico_Repetido.ex5` e `OrderFlowTestes.ex5` em **Scripts**. Se compilar os fontes no terminal, coloque `OrderFlow.mqh` ao lado de cada fonte de produção e mantenha a estrutura de diretórios para o script em `tests`.
2. Na Clear, confira símbolo e vencimento de **WDOF27**, use **RESET** e observe pelo menos 15 minutos de pregão. Em **HISTÓRICO**, confira se a janela de 60 min obteve cobertura além da de 15 min. Gere **RELATÓRIO** e confira consultas, rejeições, subdivisões, 4407, intervalos pendentes, motivo, fase dominante do maior ciclo e spread em unidades internas do MT5. Em um gráfico estreito, percorra as setas e confira faixa, motivo, recuperações e durações.
3. Quando houver divergência, anote o recorte incluindo milissegundos e execute **WDO_Historico_Repetido** no mesmo contrato. Use início e fim do servidor e escolha três consultas. Confira os resumos no diário de programas MQL5, em **Caixa de Ferramentas → Experts**. Se uma consulta ficar provisória, registre o erro e repita posteriormente no mesmo intervalo. Compare também com outra fonte confiável de Times & Trades quando disponível.
4. Confira os níveis, volumes e frequência do **BOOK**, o total de compras, vendas e volumes sem lado, o Delta e a retomada após lacunas. Repita em DOL e no BTG de forma independente, com os contratos e vencimentos informados por cada terminal. Compare os resultados com a amostra de 08/12. A validação real da cobertura, da continuidade, do desempenho e do painel continua pendente.

## ETAPA 03.3 — IMPLEMENTAÇÃO CONCLUÍDA / VALIDAÇÃO EM PREGÃO PENDENTE

**09/12/2026 · Versão 1.06.** Alterados `OrderFlow.mqh`, `WDO_Diagnostico.mq5`, `tests/OrderFlowTestes.mq5` e seus EX5. O script `WDO_Historico_Repetido.mq5` recebeu a versão 1.06 e foi recompilado. Registro criado em `tests/verificacao-etapa033.log`. A próxima etapa prevista é a 04, após a validação em pregão.

### Evidência da 1.05

A amostra informada da Clear no WDOF27, build 6380, durou cerca de 7.867,7 s e contou 70.461 negócios, com 100% de volume real válido. Houve 115 divergências, 28 recuperações, 87 incompatibilidades econômicas, 28 alterações apenas de metadados, 87 inclusões tardias observadas, duas consultas incompletas, 30 interrupções e 29 falhas persistentes. Foram informados zero registros ausentes e zero possíveis correções históricas. O segmento final era 31 e o buffer estava em 50.000/50.000. O ciclo médio foi 0,419 ms e o pico foi 43,713 ms. As categorias se sobrepõem. A evidência de 10:56:14.793 registrou uma ocorrência adicional, zero ausentes e uma ocorrência afetada, após três consultas. O resumo caracteriza esse episódio. A origem das demais interrupções depende das evidências de cada faixa.

### Estabilização e continuidade

- `EstabilizacaoNegocios` aceita 0, 250, 500, 1.000 e 2.000 ms. O padrão é 500 ms experimental. A captura padrão continua em 50 ms. Em 0 ms, a borda aberta mantém a entrega imediata de novos negócios do último milissegundo, com a regra de reconciliação da versão anterior. Com janela positiva, a fronteira lida pode avançar enquanto a de publicação aguarda.
- O motor usa a primeira observação do grupo e a idade da cobertura da faixa. Uma consulta consistente pode adicionar multiplicidades aos provisórios. Um timestamp até então vazio aquece a partir da primeira observação conhecida. A publicação respeita a ordem de mercado entre grupos e ocorre no timer mesmo com o alvo parado. Respostas parciais ou incompatíveis mantêm a faixa em recuperação. A reconexão exige nova leitura antes de publicar provisórios. A ordem econômica dentro de um milissegundo permanece indeterminada pelo feed.
- Um excedente em faixa já publicada é identificado após verificar multiplicidade e presença das ocorrências anteriores consultadas. As consultas divergentes e as ocorrências adicionais têm contadores próprios. A evidência guarda a maior multiplicidade por chave enquanto houver testemunha retida, inclusive através de tentativas e episódios transitórios. Ausências e substituições continuam visíveis. Após três tentativas malsucedidas, o motor registra lacuna, encerra o segmento e mantém o acumulado já publicado. O volume da ocorrência persistente fica na evidência. A interface oferece evidências por ID com faixa e volume, sem um mecanismo de aplicação retroativa a negócios ou sinais.

### Medição e interfaces

- A evidência em memória registra timestamp de mercado, primeira observação retida do timestamp, publicação original do grupo e identificação do excedente em consulta consistente, além de quantidade e volume válido adicional. Usa-se `GetTickCount64()` na chegada da resposta e ao liberar o grupo. As diferenças entre os relógios monotônicos medem observação local. O timestamp de mercado delimita a faixa. Primeira observação anterior e publicação do grupo ficam indisponíveis quando falta a testemunha correspondente. Uma evidência anterior à estabilização recebe o horário original ao publicar o grupo, enquanto seu ID estiver retido. Uma testemunha de resposta parcial pode fornecer o primeiro horário, e a idade da cobertura começa em consulta aceita. [Relógio monotônico do MQL5](https://www.mql5.com/en/docs/common/gettickcount64)
- O painel e o **RELATÓRIO** exibem três distribuições em ms. Da primeira observação até o excedente, da publicação até o excedente e da aceitação de cada negócio válido até sua publicação. Inclusões são ponderadas pela quantidade adicional. Média e máximo usam todas as observações mensuráveis. Mediana, P90, P95 e P99 usam o menor teto de faixa que alcança seu posto, com passos de 10 ms até 2 s e tetos dobrados acima de 2 s. Exigem respectivamente 2, 10, 20 e 100 observações. As evidências por timestamp são limitadas a 64; o relatório registra resumos agregados. A soma estabilizada abrange a amostra corrente e a inicialização opcional do motor.
- `LerProvisorios` fornece um instantâneo cujo deslocamento só vale para a consulta atual. `Ler` fornece o fluxo estabilizado em ordem, com IDs sequenciais, perdas por consumidor e entregas de um segmento por vez. `Continuidade`, `FaixaProvisoria`, `LacunaDoSegmento`, `ProximaInclusao` e `InclusaoPorId` expõem as fronteiras e evidências. `JanelaEstabilizada` verifica segmento corrente, faixa coberta, estado sincronizado, retenção e candidatos inválidos. A porcentagem de elegibilidade para 3, 5, 10, 15, 30 e 60 s usa o último limite estabilizado como fim inclusivo. O motor sonda no máximo uma vez por segundo monotônico desde o início da leitura e inclui aquecimento e períodos indisponíveis no denominador. Uma cotação parada pode repetir o mesmo fim de mercado em mais de uma sondagem.
- O buffer de eventos mantém a capacidade padrão de 50.000. O preenchimento em si mantém a continuidade. Ao sobrescrever, o ID mais antigo disponível avança. Um consumidor recebe perda se o próximo ID que esperava preceder esse limite. O intervalo que inclui o milissegundo sobrescrito já não é reconstruível pelo buffer. Os acumuladores preservam os negócios publicados. As testemunhas de reconciliação ficam em memória independente do buffer de eventos e conservam os provisórios. A sobreposição publicada fica limitada pelo tempo, pela densidade da página e pelo teto de memória.

### Contadores históricos da amostra

| Janela | Chamadas | Retornos nativos | Registros aceitos | Diferença |
| --- | ---: | ---: | ---: | ---: |
| 1 min | 2 | 213 | 155 | 58 |
| 5 min | 4 | 1.952 | 1.011 | 941 |
| 15 min | 9 | 11.561 | 3.830 | 7.731 |
| 60 min | 32 | 58.688 | 26.577 | 32.111 |

O **HISTÓRICO** percorre anéis de 1, 4, 10 e 45 minutos, em blocos adjacentes. Se `A` é a âncora exclusiva, os anéis são `[A−60.000,A−1]`, `[A−300.000,A−60.001]`, `[A−900.000,A−300.001]` e `[A−3.600.000,A−900.001]`, em ms. Cada bloco aceito alimenta a sua janela e as maiores. Os registros aceitos por anel na amostra foram 155, 856, 2.819 e 22.747. Os retornos nativos por anel somaram 213, 1.739, 9.609 e 47.127. Para cada consulta, `CopyTicks` recebe início inclusivo e limite em quantidade. O código retém o prefixo até o fim inclusivo do bloco. Registros posteriores podem reaparecer no retorno bruto de outras chamadas. Com zero rejeições, pendências e subdivisões informadas, as diferenças acima correspondem à soma dessas caudas em cada janela, sob os limites verificados no código. A amostra encerrou em 12:27:53.999 e usou 32 chamadas do teto de 512. O número de negócios válidos também aplica a validação de flags, preço, volume e timestamp aos registros aceitos. O algoritmo de `CHistoricoFluxo` ficou igual ao da 1.05. [Referência de CopyTicks](https://www.mql5.com/en/docs/series/copyticks)

### Verificações executadas

- **102/102 cenários determinísticos aprovados** no MT5 portátil da Clear 6380, em cálculo matemático com fonte sintética em memória. A suíte preserva os 72 cenários anteriores e acrescenta 30 casos de estabilização, métricas, continuidade, buffer e contagem histórica. A quebra dos textos foi verificada a 168, 308, 680 e 1.500 px, respeitando o limite de 63 unidades por rótulo. O desenho ao vivo permanece pendente. [Registro das verificações](tests/verificacao-etapa033.log)
- **Clear e BTG, MetaEditor 5.0.0.6380.** O diagnóstico, o script histórico e a suíte compilaram em cada editor com **0 erros e 0 avisos**. Os EX5 do projeto são da compilação da Clear. Para repetir a suíte em um terminal, execute `OrderFlowTestes.ex5` em **Scripts** e procure `OF03.3 RESULTADO 102/102` em **Experts**.

### Validação em pregão

1. Instale o `WDO_Diagnostico.ex5` 1.06 em **Indicators** ou compile o fonte junto ao `OrderFlow.mqh`. Na Clear, confira o WDOF27 e o vencimento. Use 50 ms de captura e mantenha os demais parâmetros iguais. Faça coletas com **RESET** em 0 ms e 500 ms em intervalos comparáveis do mesmo contrato, com pelo menos 15 minutos de pregão ativo por configuração.
2. Em **AMOSTRA → ESTABILIZAÇÃO DOS NEGÓCIOS**, confira a separação dos volumes, a redução da fila em baixa atividade, as inclusões antes e após publicação, as reconciliadas e as interrupções. Gere **RELATÓRIO** após cada coleta. Compare taxas por tempo ativo, caudas dos atrasos, tempo de publicação, elegibilidade de 3 a 60 s e picos de ciclo. Estenda a coleta até haver amostra para os percentis de interesse. Use 250, 1.000 e 2.000 ms para avaliar o custo da espera e a frequência dos excedentes após publicação.
3. Confira a faixa e o motivo de cada interrupção observada. Compare volume e contagem estabilizados em intervalos fechados com uma fonte confiável do mesmo contrato, quando disponível. Em **HISTÓRICO**, confira o horizonte de 60 min, consultas, rejeições, 4407 e pendências. Use **WDO_Historico_Repetido** em faixas suspeitas já encerradas.
4. Em conta demonstrativa, verifique uma desconexão e reconexão e percorra o painel em gráfico estreito. Repita a coleta para DOL e na BTG, com relatórios e conclusões próprios por corretora, símbolo e vencimento. A escolha da janela, o desempenho ao vivo e a frequência real de interrupções continuam pendentes.

## ETAPA 04 — IMPLEMENTAÇÃO CONCLUÍDA / VALIDAÇÃO EM PREGÃO PENDENTE

**10/12/2026 · Diagnóstico 1.07.** A agregação em memória alimenta a aba **AGRESSÃO**, a seção correspondente de **RELATÓRIO** e as interfaces para os próximos indicadores. Foram criados `FlowAggregation.mqh`, `tests/FlowAggregationTestes.mq5`, seu EX5 e o registro em `tests/verificacao-etapa04.log`. Foram atualizados `WDO_Diagnostico.mq5`, seu EX5, `OrderFlow.mqh`, o EX5 da suíte de regressão e este documento. A versão 1.06 está em [backup-1.06.zip](backup-1.06.zip), com fontes, binários e registros locais conferidos por SHA-256 antes das alterações. A linha base continha mudanças locais que também foram preservadas.

Na validação informada pelo usuário para a 1.06 em 10/12, na Clear, no WDOF27 e no build 6380, aproximadamente 4.398,6 s de coleta tiveram 20 divergências recuperadas de metadados, uma interrupção efetiva e zero incompatibilidades econômicas ou falhas persistentes. Na fotografia posterior da agressão, 53.687 negócios somaram 610.726 de volume negociado, com 99,0% de volume classificado e Delta +16.310. O ciclo médio observado foi 0,328 ms e o pico, 49,539 ms. Os registros de inclusão e os percentis representam medições locais de coletas distintas. A diferença de interrupções por hora em relação à 1.05 é observacional, com pregões diferentes. Os números orientam a comparação posterior em condições semelhantes.

### Captura, continuidade e janelas

- `OrderFlow.mqh` recebeu duas consultas de leitura, `CoberturaEstabilizada` e `UltimoIdInclusao`. A primeira expõe a confirmação da fonte sem aplicar o limite de retenção do anel da captura. O consumidor verifica sua própria perda e retenção. A segunda permite iniciar o cursor de evidências na fronteira de um RESET. Os algoritmos de captura e estabilização, os acumuladores e sondagens da 1.06, o histórico com tratamento de 4407 e as rotinas do book foram preservados. A cadência continua em 50 ms, a estabilização padrão em 500 ms e o anel da captura em 50.000.
- `CFlowAggregation.Processar` lê `Ler` em lotes de até 512 por evento admitido por padrão. IDs repetidos são ignorados. IDs distintos preservam multiplicidade, inclusive para negócios indistinguíveis no mesmo ms. Se o consumidor ficar para trás, a fronteira usada nos cálculos é limitada à anterior ao último milissegundo entregue e as janelas ficam parciais. A fronteira da captura aparece separadamente. Em perda real, o motor registra a faixa de IDs e os limites conhecidos de mercado, reinicia a retenção, as referências e o acumulador do segmento, e exige cobertura após o primeiro milissegundo retido para recuperar a elegibilidade.
- As janelas padrão são de 1, 3, 5, 10, 15, 30 e 60 s, configuráveis em ordem crescente de 1 a 300 s. Para fronteira de mercado estabilizada `T` e duração `W`, a janela é `(T−W,T]` ou `[T−W+1,T]` em ms. Negócios são posicionados pelo timestamp de mercado. A cobertura só avança com confirmação do motor, inclusive quando a leitura confirmada avança sem negócio. Em baixa atividade, o recorte pode permanecer estacionário. A aba informa a fronteira, a faixa usada nos cálculos, o saldo pendente e a qualidade. A elegibilidade anterior da 1.06 conserva suas seis durações e critérios. A nova série de elegibilidade, de sete durações, sonda a cobertura temporal a cada segundo monotônico de captura e inclui aquecimento no denominador.
- A qualidade temporal, a classificação do agressor e a disponibilidade da referência são independentes. O volume válido observado pode ser mostrado em janelas parciais. Uma janela vazia só é considerada coberta mediante evidência. Os limites iniciais de classificação são 95% por volume e por negócios. Uma lacuna separa os segmentos, marca as janelas que ainda a atravessam e encerra ou limita os períodos atingidos. Evidências após publicação usam um cursor independente, preservam o ID e timestamp e limitam janelas e referências afetadas. O volume de uma evidência nunca é somado como negócio. Os fragmentos por candle e sessão mantêm identificação explícita do segmento.
- **RESET** usa a fronteira de `NovaAmostra` da 1.06. A agregação guarda o último ID já publicado e a posição do cursor de inclusões, limpa os recortes, os candles, as sessões e as referências da amostra e começa a coleta após a nova leitura de base. Os provisórios da amostra anterior seguem a política de reinicialização da captura. A multiplicidade adicional confirmada na nova fronteira é recebida pelo cursor. `Acumulados` distingue inicialização opcional, desde o início do contexto, desde o último RESET e segmento corrente, com marcação de parcialidade. Um novo feed, contrato ou grade exige outro contexto. O RESET manual preserva a subscrição do book.

### Estatísticas, retenção e interfaces

- O anel da agregação guarda um registro compacto por negócio. Duas árvores AVL usam os mesmos índices do anel. Uma consulta por timestamp reúne somas, contagens e extremos; a outra organiza uma árvore por índice de preço, acessada por tabela de dispersão. O processamento insere na extremidade cronológica e expira registros da esquerda. A ordenação por preço usa `IndiceDoPreco` e o tick size efetivo. Níveis deixam a estrutura quando seu último registro é retirado. O recorte exclui negócios vencidos mesmo durante uma expiração física em lotes. A retenção conserva até duas vezes a maior janela para permitir fechar os blocos da referência. Os tetos iniciais são 50.000 registros, 2.048 níveis retidos, 256 fragmentos de candles e oito fragmentos de sessões. Saturação de registros ou níveis é registrada e reduz a elegibilidade dos intervalos afetados. O orçamento de memória também inclui as duas árvores, o lote, os rankings e as referências.
- `SFlowTotals` separa compra, venda, ambíguo e desconhecido. Volume classificado é compra mais venda. Volume sem classe é ambíguo mais desconhecido. O total é a soma das quatro categorias. Delta é compra menos venda. Delta percentual e predominância dividem pelo volume classificado. A cobertura divide a parte classificada pelo total de volume ou de negócios. Médias usam somente os negócios válidos da categoria. O preço médio ponderado usa soma de preço vezes volume, dividida pelo volume válido. Amplitude usa os extremos efetivamente negociados. Volume classificado e volumes por lado por tick de amplitude usam `max(1, amplitude em ticks)`. São medidas descritivas. Os timestamps de borda carregam suas multiplicidades. Havendo mais de um negócio em um ms de borda, os preços guardados são representantes determinísticos e o deslocamento líquido fica indisponível. O ranking usa menor índice no empate e a tabela mostra preço decrescente; a intensidade do ranking usa volume classificado por segundo ou volume do lado por segundo.
- A verificação periódica alterna as sete durações e a preparação do ranking também confere as identidades. A contagem é exata. Os volumes usam tolerância relativa de `1e−9` com piso de uma unidade na escala de comparação. A soma de deltas é comparada em relação ao volume total devido ao cancelamento entre lados. Os acumuladores não subtraem volumes em ponto flutuante na expiração. Falhas de identidade são expostas.
- As referências são independentes por símbolo, sessão e duração. Usam blocos fechados com fronteiras exclusivas à esquerda, ancorados no ms anterior ao início da sessão. Só são usados na comparação os blocos cujo fim seja menor ou igual ao limite esquerdo exclusivo da candidata. Isso mantém o último bloco parcialmente sobreposto fora da referência. O padrão guarda até 60 amostras, mais dois espaços para blocos recentes ainda indisponíveis para a candidata, e exige 20 válidas. Janelas com volume válido e classificação insuficiente alimentam as séries de volume total e negócios. Séries dos lados e suas intensidades exigem classificação suficiente. Uma amostra vazia confirmada contribui com zero. O primeiro uso demanda pelo menos 20 durações de amostra mais uma duração para a janela candidata. Para 3 s, 10 s e 60 s, são no mínimo cerca de 63 s, 3 min 30 s e 21 min após o começo do primeiro bloco utilizável, respectivamente. Alinhamento, lacunas e baixa cobertura podem prolongar o aquecimento.
- Média e desvio amostral usam atualização de Welford. P50, P75, P90, P95 e P99 interpolam o posto `(n−1)×p` dos valores ordenados. O cache só reordena após mudança das amostras elegíveis. Volume relativo divide pela mediana por padrão. O modo média divide pela média. O modo percentil informa a posição empírica, como percentual de amostras com valor menor ou igual ao atual. Denominador zero, sessão indisponível, falta de amostras e janela inválida têm motivos de N/D. Referências são reiniciadas por padrão após lacuna. A opção de preservação usa apenas blocos completos, mantém o segmento de origem, descarta faixas afetadas por evidência e reinicia na troca de sessão.
- A associação de candles usa a abertura da série do símbolo via `iBarShift` e `CopyTime`, com o fim exclusivo dado pelo período em M1, M2, M3, M5 ou M15. Só há um registro de candle acumulado quando há negócio associado, com motivo de parcialidade ou contagem de negócios sem associação quando a série não estiver pronta. O horário estimado do servidor pode marcar espera por estabilização. O encerramento com dados completos exige a fronteira confirmada até o último ms. As sessões usam horários do terminal e vencimento do contrato no horário de servidor, inclusive intervalos que cruzam meia-noite. Sem uma sessão identificável na fronteira da janela, o volume relativo fica indisponível e as saídas temporais observáveis continuam acessíveis. O calendário semanal do terminal, sozinho, não confirma feriados nem cobertura integral da sessão. [iBarShift](https://www.mql5.com/en/docs/series/ibarshift) [CopyTime](https://www.mql5.com/en/docs/series/copytime) [SymbolInfoSessionTrade](https://www.mql5.com/en/docs/marketinformation/symbolinfosessiontrade)

| Interface | Resultado |
| --- | --- |
| `Configurar`, `Processar`, `Reiniciar` | Prepara, atualiza e reinicia uma instância ligada a um contrato. `ProcessarLote` integra lotes de um único segmento e sua prova de cobertura em fontes controladas. |
| `ConsultarJanela`, `ConsultarNivel`, `ConsultarFaixa`, `ConsultarFaixaPreco` | Resumos do recorte, nível e faixa inclusiva em índices ou preços. Incluem contagens, volume, Delta, extremos e qualidade do recorte nas estruturas correspondentes. |
| `PrepararRankings`, `NivelNoRanking` | Prepara os principais 5, 10, 20 ou um limite intermediário. Retorna cópias dos níveis e suas concentrações da mesma fotografia. |
| `ConsultarReferencia`, `VolumeRelativo`, `Elegibilidade` | Entrega estatísticas por duração e série, motivos de indisponibilidade e contadores de cobertura temporal. |
| `ConsultarCandle`, `ConsultarSessao`, `Acumulados`, `Consumidor`, `Performance`, `Bytes` | Resumos de período, contadores desde o início e RESET, estado do cursor, tempos locais e memória estimada. |

As consultas usam cópias de estruturas simples de saída, pertencentes ao chamador. Elas não consomem o cursor. A fotografia dos rankings deixa de valer quando a janela, a fronteira, o segmento ou o ID consumido muda. Os envelopes de qualidade acompanham os resultados a cada nova consulta. A associação de candle e sessão não altera a data de mercado do negócio. Diferentes instâncias de WDO e DOL preservam as unidades brutas e operam sem dependência entre si.

### Verificações executadas

- **Clear e BTG, MetaEditor 5.0.0.6380.** O diagnóstico, os dois scripts de testes e o histórico repetido compilaram nos dois editores com **0 erros e 0 avisos**. Os EX5 do diagnóstico e dos testes no projeto são da Clear. O EX5 existente do histórico foi preservado. As instalações não foram alteradas.
- **MT5 Clear portátil 6380.** Executadas as suítes em MQL5 em cálculo matemático, com fontes sintéticas em memória. Regressão **102/102**, agregação **51/51**, cargas **4/4**. A checagem dos textos da aba **AGRESSÃO** passou a 168, 308, 680 e 1.500 px, com tabela nas duas larguras maiores e linhas compactas nas menores. A prova de layout foi em memória. Os botões e o desenho no gráfico aguardam validação em pregão. O log reúne resultados efetivamente executados e hashes. [Registro da Etapa 04](tests/verificacao-etapa04.log)
- **Carga local.** Os totais incluem geração sintética, atualização e rankings periódicos. A coluna de pico mede a chamada do motor separadamente. A memória é estimada para as estruturas prealocadas do teste. A configuração operacional padrão estima 19.152.792 bytes para a agregação, além dos recursos da captura e do painel.

| Negócios sintéticos | Tempo total | Média por negócio | Pico da agregação | Memória estimada | Excedentes por capacidade |
| ---: | ---: | ---: | ---: | ---: | ---: |
| 1.000 | 1,097 ms | 1,097 µs | 0,462 ms | 19.091.352 B | 0 |
| 10.000 | 13,815 ms | 1,381 µs | 0,867 ms | 19.091.352 B | 0 |
| 50.000 | 76,967 ms | 1,539 µs | 1,870 ms | 19.091.352 B | 0 |
| 100.000 | 209,318 ms | 2,093 µs | 3,887 ms | 1.447.752 B | 77.600 |

A última carga usa uma capacidade deliberadamente reduzida para 3.200 registros. Confirmou saturação explícita com acumulado de segmento íntegro, memória limitada e auditorias consistentes no recorte retido. Para repetir em um terminal, coloque `tests/OrderFlowTestes.ex5` e `tests/FlowAggregationTestes.ex5` em **Scripts**. No diário **Experts**, procure `OF03.3 RESULTADO 102/102`, `OF04 RESULTADO 51/51` e `OF04 CARGAS 4/4`.

### Validação em pregão

1. Instale [WDO_Diagnostico.ex5](WDO_Diagnostico.ex5) 1.07 em **Indicators** ou compile com os dois arquivos `.mqh` ao lado do fonte. Na Clear, abra o WDO vigente em M1, ajuste a captura para 50 ms e a estabilização para 500 ms. Após sincronizar, aplique **RESET**, observe pelo menos 30 min, percorra as sete janelas da aba **AGRESSÃO** e gere **RELATÓRIO**. Confira os botões, a paginação e o layout em largura normal e estreita.
2. Em uma fotografia do relatório, confira compra, venda, volume sem lado, Delta, contagem, ranking, amplitude e identidades entre totais e níveis. A tabela mostra os níveis de maior preço dentro do limite visual. O relatório informa as divergências detectadas sobre o conjunto inteiro da janela. Verifique expiração e coerência entre recortes simultâneos. Observe referências após o aquecimento, incluindo mediana, percentis e períodos com poucos negócios.
3. Confira o novo segmento, o estado temporário, a perda de buffer quando observada, o ID de eventual inclusão após publicação e a reinicialização das referências. Compare a média e os picos da 1.06 e da 1.07 sob condições semelhantes. Avalie o tempo de agregação e o número de negócios pendentes separadamente da captura e da renderização.
4. Repita de forma independente no DOL da Clear e nos contratos WDO e DOL da BTG. Registre corretora, símbolo, vencimento, duração e condições de cada coleta. Compilar nos dois MetaEditors verifica compatibilidade de código. A validação ao vivo da cobertura, dos horários de sessão, das séries e da responsividade permanece pendente.

A Etapa 05 prevê o indicador independente de Delta e CVD.

## ETAPA 04.1 — CORREÇÃO DA EXIBIÇÃO DO DELTA NEGATIVO

**11/12/2026 · Diagnóstico 1.07.1.** O usuário validou a captura, a estabilização, o histórico, o book e a agregação da 1.07 na amostra de WDOF27 da Clear. A inspeção confirmou um defeito de apresentação. A aba **AGRESSÃO** e sua seção do **RELATÓRIO** encaminhavam o Delta para `PositivoTexto`, que exige um número finito maior que zero e devolvia `N/D` para valores negativos ou zero. O percentual já usava a disponibilidade do denominador e a conversão de `double` já aceitava sinal. O resumo da amostra já aceitava negativos.

- **Correção.** O formato da aba, da tabela por preço, da comparação das sete janelas e dos destaques do ranking usa `SRazaoFluxo.disponivel`. `DeltaObservado()` expõe o saldo assinado por totais, janela e faixa. Nas consultas de nível e ranking, o saldo vem de `nivel.totais.DeltaObservado()` após o retorno bem-sucedido da consulta. Uma janela confirmada e vazia tem saldo zero e percentual `N/D`. Um recorte parcial com volume classificado informa o Delta observado junto ao estado de cobertura. Um recorte sem volume classificado e sem evidência de vazio fica em `N/D`.
- **Auditoria.** `Delta()` já retornava compra menos venda. A verificação por nível confirmou que a soma dos Deltas corresponde ao saldo da janela. O ranking negativo já selecionava o menor Delta assinado, com desempate pelo menor índice de preço. A chave de ordenação usa a inversão do sinal apenas internamente e a consulta retorna os totais originais. Na fotografia de 10 s, `98 + 69 − 75 = 197 − 105 = 92`, com 31 negócios, volume 302 e 100% classificado. Foram conferidos também `−3` (1 s), `−24` (5 s), `−509` (60 s) e `−12` (segunda fotografia de 1 s).
- **Arquivos.** Atualizados `FlowAggregation.mqh`, `WDO_Diagnostico.mq5`, `WDO_Diagnostico.ex5`, `tests/FlowAggregationTestes.ex5` e `PROGRESSO.md`. Criados `tests/DiagnosticoDeltaTestes.mq5`, seu EX5 e o registro da verificação. A cópia recuperável da 1.07 foi criada antes das alterações e teve os 17 arquivos conferidos por SHA-256. [Backup da 1.07](backup-1.07.zip)
- **Compilação.** O indicador e os três scripts de testes compilaram nos MetaEditors Clear e BTG 5.0.0.6380 com **0 erros e 0 avisos**. A versão visível no painel e no relatório é `1.07.1`. O metadado `#property version` usa `1.071` no formato numérico aceito pelo compilador. Os binários publicados no diretório do projeto foram gerados pela Clear. [Formato de versão no MQL5](https://www.mql5.com/en/docs/constants/errorswarnings/warningscompile)
- **Verificações.** No MT5 Clear portátil 6380, em cálculo matemático com entradas sintéticas em memória, passaram **102/102** cenários da captura, **51/51** da agregação, **16/16** da correção e as **4/4** cargas de 1.000, 10.000, 50.000 e 100.000 negócios. A aba foi verificada em memória nas larguras tabular e compacta. O diário do relatório passou a conferência de 9 trechos da primeira fotografia e 2 da segunda. [Registro da Etapa 04.1](tests/verificacao-etapa041.log)

### Validação visual pendente

1. Substitua o indicador pelo [WDO_Diagnostico.ex5](WDO_Diagnostico.ex5) em **Indicators** e recarregue-o no gráfico. Confirme `DIAGNÓSTICO 1.07.1` no painel. Use o contrato WDO vigente, com 50 ms de captura e 500 ms de estabilização.
2. Na aba **AGRESSÃO**, selecione 10 s. Após cobrir o recorte, confira o Delta e o percentual do resumo, um nível com venda líquida e o destaque **Maior delta −**. Percorra as sete janelas, confira se os valores exibidos correspondem a compra menos venda e observe também o modo de tabela compacta.
3. Clique em **RELATÓRIO** na mesma janela e confira no diário **Experts** os sinais das sete janelas e do destaque negativo. Em um recorte coberto sem negócios, espere Delta `0.00` e percentual `N/D`. Após **RESET**, um recorte ainda sem cobertura nem volume classificado mostra `N/D`.

A validação visual da 1.07.1 em pregão encerra a pendência da Etapa 04.1.

## ETAPA 05 — DELTA E CVD

**15/12/2026 · ETAPA 05 — IMPLEMENTAÇÃO CONCLUÍDA / VALIDAÇÃO EM PREGÃO PENDENTE.**

- **Entrega.** A versão 1.08 oferece histograma de Delta, linha de CVD, volumes de agressão e histograma de Delta percentual em subjanela. Os padrões são Delta por candle, CVD por segmento, captura de 50 ms, estabilização de 500 ms, anel de captura de 50.000 registros, atualização visual de 250 ms e critérios de classificação de 95% por volume e por contagem. O painel acompanha o candle do gráfico e oferece RESET, relatório, minimização e troca de modo e de âncora. [Fonte do indicador](WDO_CVD_Delta.mq5) [Indicador compilado](WDO_CVD_Delta.ex5)
- **Arquivos.** Criados `DeltaCVD.mqh`, `WDO_CVD_Delta.mq5`, `WDO_CVD_Delta.ex5`, `tests/DeltaCVDTestes.mq5`, seu EX5, o registro da etapa e uma cópia recuperável da 1.07.1. `PROGRESSO.md` é o único arquivo preexistente alterado. Os 20 arquivos da cópia foram conferidos por SHA-256, incluindo os fontes, os binários e os testes da versão anterior. [Backup 1.07.1](backup-1.07.1.zip) [Registro de verificação](tests/verificacao-etapa05.log)
- **Dados de referência.** Na amostra Clear WDOF27 M1, build 6410, a 1.07.1 consumiu os 112.424 negócios estabilizados, com zero pendências e perdas do consumidor e zero divergências nas 20.928 auditorias da agregação. Foram observadas nove interrupções efetivas. Os volumes de 722.806 em compra e 697.546 em venda produzem saldo observado de +25.260 para a amostra do relatório. A amostra de 10 s fornecida separadamente soma compra 402, venda 1.245 e Delta −843, cerca de −51,18397%. A reprodução determinística compara os mesmos volumes e limites de seleção. O pico de 431,318 ms da 1.07.1 permanece com origem exata indeterminada. Os atrasos de inclusão e estabilização do relatório são medições locais.

### Captura, candles e qualidade

- O caminho por instância é `COrderFlowEngine` → `CDeltaCVD` → buffers. A produção consome até 512 IDs publicados por chamada de `Ler` e distingue pendência, sobrescrita efetiva e reentrega. Mantém multiplicidade, timestamp de mercado, volume negociado e lado nativo. `CArvoreFluxo.Negocio`, `SFlowTotals.Adicionar` e as razões de `SFlowTotals` são reutilizados. O indicador usa consumo direto porque os agregados disponíveis em `CFlowAggregation` retêm fragmentos de períodos e oferecem totais, enquanto os cortes por sessão e RESET, os grupos intramilissegundo e a pintura incremental precisam da ordem dos IDs. A instância do CVD agrega cada registro uma vez e o diagnóstico continua com a implementação de preço, janelas, referências, histórico e book da 1.07.1.
- `CSerieCvd` lê as aberturas reais de `OnCalculate`. São aceitos M1, M2, M3, M5, M15, M30 e H1, em contratos individuais WDO/DOL com código de vencimento no símbolo. O fim do intervalo é o menor entre a abertura mais a duração e a abertura seguinte, quando esta ocorre antes. O intervalo é `[abertura, fim)` em ms. Um negócio executado às 10:00:59.900 pertence ao candle de 10:00 em M1 mesmo que tenha sido publicado às 10:01:00.450. Uma abertura ausente deixa a barra indisponível e o relatório conta o negócio sem associação. Mudanças de série remapeiam os resultados retidos pelas aberturas compatíveis. Alterar timeframe, símbolo ou parâmetros no MT5 reinicializa a instância e sua cobertura.
- Compra mais venda é o volume classificado. Ambíguo mais desconhecido é o volume sem classificação. A soma forma o volume total. Delta é compra menos venda. Delta percentual e predominância de cada lado usam volume classificado como denominador. A cobertura por volume usa o volume total. A cobertura por negócios compara negócios classificados com negócios válidos. Volume e contagem ficam separados. Delta zero é válido com lados equilibrados ou num candle vazio coberto. O percentual de um candle vazio ou sem volume classificado fica em N/D. A fronteira usa a confirmação da captura e fica limitada pelo cursor quando há fila pendente. O avanço do relógio serve para sinalizar espera pelo fechamento estabilizado.
- Candidatos inválidos e classificação insuficiente têm estados próprios no registro. Um candle pode ter saldo observado e simultaneamente estar aberto, parcial ou afetado por lacuna. A evidência de inclusão tardia usa cursor próprio e marca a faixa e a qualidade das sequências dependentes. O saldo só muda pela ingestão de um ID de negócio publicado. A perda de evidências marca conservadoramente a faixa retida potencialmente atingida. A mudança de segmento guarda a faixa, os dois identificadores e, quando fornecidos pelo motor, a causa e o tempo de detecção.
- A interface gráfica usa dois buffers `DRAW_LINE` com `EMPTY_VALUE`, separados por trechos e com supressão do primeiro ponto de linha quando a conexão é ambígua. O marcador pode exibir o saldo observado dessa barra de forma isolada. Candles que atravessam dois segmentos, revisões localizadas e trocas de sessão interrompem o traço. O histograma usa cor de atenção para parciais. Os marcadores distinguem zero válido e interrupção. Em Agressão, venda aparece abaixo do zero na escala gráfica e mantém magnitude positiva no buffer público. A leitura dos buffers foi verificada em memória. A aparência efetiva, a quebra no gráfico e os temas claro e escuro aguardam conferência no terminal. [DRAW_LINE e visualização de lacunas](https://www.mql5.com/en/book/applications/indicators_make/indicators_plotindexsetinteger) [Histograma colorido](https://www.mql5.com/en/docs/customind/indicators_examples/draw_color_histogram)

### Âncoras, sessão e fronteiras de inicialização

| Âncora | Política |
| --- | --- |
| `POR_SEGMENTO` | Soma os Deltas dos negócios publicados no segmento corrente. O próximo segmento começa em zero. Uma sobrescrita constatada dentro do mesmo segmento preserva o saldo efetivamente consumido com qualidade parcial. |
| `POR_SESSAO` | Soma somente negócios de intervalos atribuídos à sessão. O identificador é o timestamp da abertura do primeiro intervalo do dia de abertura. Pausas intradiárias com a mesma data de abertura preservam a âncora. A sessão nova tem base zero. Coleta iniciada depois da abertura, lacuna, evidência de revisão ou classificação insuficiente geram indicação de saldo parcial conforme a informação disponível. |
| `DESDE_RESET` | Acumula a geração atual da amostra. O RESET descarta o cursor retido da geração anterior e exclui timestamps de mercado menores ou iguais ao corte. Sem cotação sincronizada no clique, o primeiro alvo de mercado válido define o corte. `NovaAmostra` descarta os provisórios da geração anterior. Lacunas posteriores deixam o saldo acumulado explicitamente parcial. |

- A precedência é exceção por data de abertura, configuração manual semanal e, por fim, a grade semanal de `SymbolInfoSessionTrade` disponível na montagem do contexto. O modo manual da semana substitui a grade do terminal e admite dois intervalos `HH:MM-HH:MM` por dia e uma máscara de dias. A exceção admite dois intervalos ou fechamento, deixando ambos vazios. Intervalos que atravessam meia-noite preservam a data da sua abertura até o fim. A sobreposição entre sessões de datas de abertura diferentes resulta em identificação indisponível. O vencimento efetivo limita o intervalo. Horários especiais e feriados precisam estar confirmados pela informação da corretora ou pela configuração manual. Se a grade da corretora mudar enquanto o indicador estiver carregado, recarregue a instância para adotar a nova configuração. [Horários de sessão no MQL5](https://www.mql5.com/en/docs/marketinformation/symbolinfosessiontrade)
- A inicialização padrão usa o modo observado. No motor anterior, `transicao` parte do timestamp da cotação e pode pertencer ao dia anterior em uma coleta pré-abertura. Com `minutos>0`, `inicio_solicitado` recua em tempo de mercado e pode publicar uma faixa de inicialização. Com `minutos=0`, a leitura base testemunha as ocorrências do milissegundo de transição. Ocorrências adicionais confirmadas nessa borda podem receber a marca de origem histórica. O relatório da 1.07.1 indicou coleta local às 07:11:40 de 15/12, início solicitado às 18:28:00 da véspera e primeiro negócio da amostra às 18:28:07.695. Esses horários identificam relógios e etapas diferentes. A fotografia, sozinha, não determina quais opções de inicialização ou quais ocorrências da fronteira produziram o primeiro registro. O teste com esses timestamps confirma que o CVD por sessão de 15/12 exclui o saldo da sessão anterior.
- A 1.08 configura `minutos=0` para coleta observada. `CHistoricoFluxo` e o histórico repetido fornecem estatísticas e evidências diagnósticas. Falta uma entrega pública de negócios históricos por ID com ponto de corte auditável para uni-los à coleta observada. O modo B fica indisponível. O relatório informa a base do motor, a origem de cobertura, o primeiro timestamp observado, os registros na fronteira de base e os anteriores excluídos da sessão.
- Cada instalação do indicador mantém uma captura e uma escala próprias. Para Delta e CVD lado a lado, instale duas instâncias e selecione um modo em cada uma. Os horários de início e as coberturas podem diferir e os custos de captura e memória se acumulam. O RESET e os botões operam por instância. A 1.08 usa os volumes brutos do contrato, consulta grade, tamanho e vencimento e reabre o contexto quando há mudança dessas propriedades ou de corretora/servidor. Clear e BTG devem ser avaliados independentemente.

### Interfaces e buffers

- `CDeltaCVD.Configurar`, `Reiniciar`, `FixarReset`, `Processar` e `ProcessarLote` controlam a amostra. A última interface recebe exclusivamente lotes de eventos publicados de um segmento, o último ID conhecido e a evidência de cobertura. Para reutilização no mesmo indicador futuramente, o produtor mantém um único leitor por contrato e entrega as cópias de `Consultar`, `PorAbertura`, `Saldo`, `Dados`, `UltimaEvidencia` e `UltimaLacuna` aos módulos de cálculo. `Simbolo` e `Timeframe` identificam o contexto. `SCandleCvd` entrega timestamps em ms, sessão, primeiro e último segmento, os quatro volumes, contagens e timestamps de borda, as três fotografias de abertura/fechamento do CVD, validade, qualidade e marcas de interrupção e revisão.
- Os extremos do CVD por segmento em `SCandleCvd` usam a abertura e o saldo após o Delta líquido de cada grupo de mesmo timestamp já consumido. Devem ser lidos com `extremos` e `extremos_validos`. A ordem intramilissegundo pode ser indeterminada. A máxima e a mínima são observáveis na resolução do feed. O indicador desenha histograma e linha.
- O anel de candles retém 2.000 registros por padrão e aceita até 10.000. A fotografia recente das aberturas do gráfico é limitada a esse teto configurado mais quatro barras. A expiração retira observações antigas da janela e preserva o saldo e a origem da âncora. A amostra não é persistida. `OnCalculate` atualiza ou recompõe o mapeamento gráfico após mudanças da série. Só o timer executa a captura. Candle fechado e coberto exige confirmação até o último ms exclusivo do próximo intervalo.

Os índices de `CopyBuffer` abaixo são estáveis. Os buffers públicos usam `double`, `EMPTY_VALUE` para N/D e zero quando o valor é comprovado. Horários de sessão expressam milissegundos desde a origem do `datetime` no relógio do servidor. O índice zero do gráfico representa a barra mais recente. [SetIndexBuffer](https://www.mql5.com/en/docs/customind/setindexbuffer) [CopyBuffer](https://www.mql5.com/en/docs/series/copybuffer) [OnCalculate](https://www.mql5.com/en/docs/event_handlers/oncalculate)

| Índice | Conteúdo |
| ---: | --- |
| 0 | Delta observado assinado |
| 1 | Delta percentual assinado |
| 2, 3, 4, 5 | Volume comprador, vendedor, sem classificação e total, respectivamente |
| 6, 7, 8 | CVD observado por sessão, segmento e RESET, respectivamente |
| 9 | ID do primeiro segmento que contribuiu para o candle |
| 10 | Cobertura temporal |
| 11 | Estado da classificação |
| 12 | Abertura e estabilização do candle |
| 13 | Interrupção ou quebra de conexão do traço. 0 ou 1 |
| 14, 15, 16 | Indicador de parcialidade dos saldos 6, 7 e 8. 0 ou 1 quando há saldo |
| 17 | ID e abertura da sessão em ms, atribuído ao último intervalo associado à barra quando há sessão |
| 18 | Evidência de revisão. 0 ou 1 |
| 19 a 26 | Buffers de desenho, incluindo o índice de cor. Consumidores usam os índices públicos 0 a 18 |

| Código | Cobertura (10) | Classificação (11) | Candle (12) |
| ---: | --- | --- | --- |
| 0 | Não observado | N/D | N/D |
| 1 | Aquecendo | Suficiente | Aberto |
| 2 | Observada no trecho estabilizado | Insuficiente | Fechado aguardando estabilização |
| 3 | Parcial | — | Estabilizado até o fim, com qualidade temporal avaliada no buffer 10 |
| 4 | Afetada por lacuna | — | — |
| 5 | Sem negócios com cobertura | — | — |
| 6 | Indisponível | — | — |

### Verificação operacional em pregão

1. **Delta.** Instale `WDO_CVD_Delta.ex5` em **Indicators** do MT5 Clear. Abra o WDO vigente em M1 e use 50 ms e 500 ms. Selecione Delta. Observe pelo menos 30 min e compare compra, venda, sem lado, Delta, percentual e a transição de candle em estabilização para estabilizado. Gere **RELATÓRIO**.
2. **Segmento.** Selecione CVD e Segmento no painel. Confira o saldo acumulado, a interrupção da linha se houver quebra de continuidade, o marcador isolado, a recuperação a partir de zero no segmento novo e o efeito de **RESET** somente na instância acionada.
3. **Sessão.** Confira início da sessão, primeiro negócio observado, negócios anteriores excluídos e estado parcial ao iniciar depois da abertura. Verifique a troca de pregão e, se a corretora apresentar intervalos intradiários, confira a preservação da âncora entre eles. Teste temas claro e escuro e uma janela estreita.
4. **Performance.** Use o relatório para conferir pendências, perdas, média, máximo, P95/P99 e custo por fase. Na comparação com o diagnóstico, use os mesmos limites temporais, a mesma âncora e a mesma amostra observada. Repita separadamente no DOL Clear e depois nos contratos WDO e DOL da BTG. A Etapa 06 prevista no cronograma continua pendente.

### Compilação e verificações executadas

- **Compilação.** Zero erros e zero avisos no MetaEditor Clear 6410 e no BTG 6380 para o novo indicador, sua suíte, o diagnóstico, os três scripts anteriores e o histórico repetido. Os dois EX5 novos no projeto foram produzidos pela Clear. A compilação usou cópias independentes e os 19 arquivos anteriores, além de `PROGRESSO.md`, foram conferidos contra o backup. Nenhum indicador foi instalado nos terminais de operação.
- **Execução.** Passaram **63/63** testes determinísticos novos, **4/4** cargas novas e **4/4** cargas anteriores, em um MT5 Clear portátil 6380 no modo de cálculo matemático. Os **169/169** testes anteriores passaram com fonte de 11 pt no diagnóstico, que acionou o modo compacto a 308 px. Com a fonte padrão de 9 pt e DPI 96, o teste anterior que previa modo compacto falhou e os outros 168 passaram. A inspeção em memória confirmou que o preço ocupou 45 px numa célula de 50 px e o Delta −75,00 apareceu na célula da tabela. As verificações visuais de buffers da 1.08 também foram em memória. [Suíte da Etapa 05](tests/DeltaCVDTestes.mq5) [Script compilado](tests/DeltaCVDTestes.ex5) [Diário e hashes](tests/verificacao-etapa05.log)
- **Medições novas.** A carga usou 32 candles retidos para provocar descarte, com perdas simuladas identificadas nos tamanhos maiores. Os tempos totais incluem a geração sintética. O pico incremental mede chamadas de lote durante a carga. O relatório ao vivo distingue leitura, associação, Delta, CVD, sessão, segmento, buffers, painel e ciclo total. P95 e P99 são tetos por faixas da implementação `MedicaoFluxo`. A latência da corretora e o custo visual em pregão permanecem por medir.

| Negócios | Tempo total | Tempo médio por negócio | Pico incremental | Memória CVD estimada | IDs perdidos por injeção do teste |
| ---: | ---: | ---: | ---: | ---: | ---: |
| 1.000 | 0,402 ms | 0,402 µs | 0,088 ms | 91.235 B | 0 |
| 10.000 | 3,731 ms | 0,373 µs | 0,292 ms | 91.235 B | 0 |
| 50.000 | 17,403 ms | 0,348 µs | 0,178 ms | 91.235 B | 4 |
| 100.000 | 30,856 ms | 0,309 µs | 0,168 ms | 91.235 B | 8 |



## ETAPA 05.1 — AUDITORIA E AJUSTES DO DELTA E CVD

**16/12/2026 · WDO CVD DELTA PRO 1.08.1.** Foi revisada a qualidade das evidências tardias, a apresentação da cobertura, a semântica do RESET e o custo gráfico. A configuração inicial continua em 50 ms de captura, 500 ms de estabilização, anel de 50.000 negócios e 2.000 candles. O modo observado inicia sem reconstruir o CVD histórico. A próxima etapa prevista é o motor de absorção. [Fonte do indicador](WDO_CVD_Delta.mq5) [Binário](WDO_CVD_Delta.ex5) [Consumidor](DeltaCVD.mqh) [Suíte de auditoria](tests/DeltaCVDAuditoriaTestes.mq5) [Registro de verificação](tests/verificacao-etapa051.log)

### Referência da Clear em 16/12/2026

- O usuário avaliou o WDOF27 em M1, tick size 0,5, servidor ClearInvestimentos-DEMO e MT5 6410. O diagnóstico 1.07.1 estabilizou 173.145 negócios, somou 2.390.366 contratos e obteve Delta +34.639, com classificação de 99,9% e 174 negócios ambíguos. Das 49 divergências detectadas, 44 foram recuperadas. Foram reportadas 8 interrupções, 28 consultas incompletas, 8 falhas persistentes, 2.599 inclusões individuais pré-publicação, 18 pós-publicação e 2.627 s desconectado. A elegibilidade das janelas de 3 a 60 s ficou entre 76,1% e 76,4% do recorte auditado. O recorte incluiu períodos pré-negociação e desconexões.
- A consulta de histórico repetido até 17:31:08.999 retornou 185, 583, 1.880 e 11.370 negócios válidos em 1, 5, 15 e 60 minutos. Foram feitas 2, 4, 9 e 32 consultas, com volume real e flags BUY/SELL e sem blocos pendentes, rejeições, subdivisões ou 4407. A disponibilidade é a das consultas. A completude na bolsa e uma fronteira histórica por ID para unir à coleta continuam indeterminadas.
- Às 17:32:51.443, o CVD 1.08 registrou 174.097 negócios válidos, zero inválidos, pendentes, perdas do consumidor ou negócios sem candle. O segmento passou de 9 a 10, com 9 trocas e 8 interrupções conhecidas no relatório. O CVD por sessão e desde RESET foi +33.665, parcial, e o do segmento foi +29.994, observado. Diagnóstico e CVD têm cortes, IDs e pontos de partida próprios.
- O CVD informou 400 candles válidos e 112 parciais/em formação, totalizando 512 registros retidos na amostra. Na 1.08, a rubrica “N/D retidos” também incluía registros sem abertura compatível. “Sem registro na série limitada” era o tamanho da fotografia do gráfico menos as categorias de registros do anel. Os dois universos podem divergir. Na 1.08.1 a fotografia inclui somente associações compatíveis e sua contagem fecha com o número de barras sem registro. Retidos fora da fotografia têm rubrica própria.

### Evidências e continuidade

- O motor protegido atribui um ID sequencial a cada grupo de inclusão registrado em `RegistrarInclusao`. O campo `adicionais` representa multiplicidade, e um grupo pode conter mais de um registro. `anterior_id` encadeia evidências. IDs de negócios estabilizados são outra sequência. `ProximaInclusao` lê o anel de 64 entradas e ajusta o cursor ao maior valor entre o piso da amostra e o primeiro ID ainda retido. `NovaAmostra` avança o piso mantendo o último ID produzido.
- Na 1.08, “tardias 17” representa 17 evidências pós-publicação aceitas pelo consumidor da amostra, com filtro temporal do RESET e deduplicação pelo último ID pós-publicação. “Perdidas 1” representa uma notificação de salto de `ProximaInclusao`. Um salto podia abranger vários IDs. O código admitia sobrescrita do anel ou piso da amostra acima do cursor. O caminho normal de inicialização e RESET da 1.08 alinhava o cursor ao último ID da fonte, e a transição de segmento ou sessão por si só preservava o cursor. Uma pausa no consumo pode permitir a saturação. A ocorrência do pregão carece dos IDs, do piso efetivo e do estado do anel. Sua causa e a quantidade de IDs envolvidos permanecem indeterminadas.
- O consumidor agora percorre todos os IDs disponíveis na leitura, conta também as evidências pré-publicação e informa total produzido desde a base, fila, revisão consumida, último ID da fonte e do consumidor e próxima posição esperada. Registra separadamente o total de IDs indisponíveis, os saltos e a última faixa de IDs faltantes. O motivo exibido é indisponibilidade no anel ou no piso da fonte. Para determinar a causa e o instante exato em cada ocorrência, seria necessária uma interface pública que retornasse o piso da amostra e metadados de IDs descartados ou um resumo temporal correspondente. O relatório mostra N/D quando a informação falta.
- A faixa de proteção para evidências indisponíveis é conservadora. Vai da origem do consumo ao último limite de mercado conhecido da leitura, incluindo alvo, faixa provisória e fronteira do motor quando disponíveis. Sem limite observável, a proteção fica em aberto. Faixas sucessivas podem ampliar a região e o relatório mostra a extensão acumulada. O timestamp real da evidência indisponível continua N/D. Registros publicados e a soma dos negócios observados são preservados. Zeros que dependiam exclusivamente de ausência comprovada tornam-se N/D se essa prova for comprometida.
- Uma evidência pós-publicação marca a qualidade do candle de execução e dos saldos dependentes. O segmento da evidência no motor é o da detecção. O horário e, quando inequívocos, a sessão, o segmento do candle e a geração permitem delimitar o impacto. Evidência de candle ainda não processado recebe marca quando o candle é criado, em fila limitada. Se o candle saiu da retenção, o relatório registra a ocorrência e conserva o efeito nos acumuladores que dependem da faixa. O motor 1.08 com estabilização de 500 ms registra excedentes de grupos publicados como evidência diagnóstica. Apenas um novo ID de negócio entregue pelo motor pode acrescentar volume. Um ID distinto no mesmo milissegundo é consumido normalmente. Uma entrega temporal retrocedente, incompatível com o contrato da captura, sinaliza problema de continuidade.
- A faixa da fonte `12:06:33.664–12:07:05.663` e a detecção local às `12:14:37` são registros distintos. O 4401 em consulta incompleta após três tentativas informa a falha de verificação. A quantidade incompatível é N/D se a fonte a publicou como desconhecida. A faixa marca os dois candles M1, mantém a quebra do traço nas três âncoras e permite o saldo independente do próximo segmento. Um candle aberto, um candle fechado à espera de estabilização, um fechado observado, uma revisão, uma lacuna e um dado indisponível mantêm estados próprios. Delta observado é independente do estado da cobertura.

### Grade, sessão operacional e RESET

- A grade semanal da corretora e a sessão operacional têm fotografias separadas. A exceção por data prevalece sobre a configuração manual semanal, que prevalece sobre a opção automática. O calendário usa o horário do servidor. Abertura e fim explícito no dia seguinte, pausas, dias fechados e sobreposição entre sessões de datas diferentes são tratados. Uma sobreposição entre datas deixa a sessão indeterminada. A grade pode ser mais ampla que o horário efetivo de negociação. [Sessões no MQL5 Algo Book](https://www.mql5.com/en/book/automation/symbols/symbols_sessions)
- Na fotografia de 16/12 o intervalo semanal era `00:00–00:00` do dia seguinte. O primeiro negócio observado foi às `09:00:48.622` e o último às `17:32:48.965`. A coleta local iniciou às `07:15:14`. A base da captura foi `15/12 20:25:36.347` e a origem observada `15/12 20:25:36.348`. Os timestamps representam etapas e relógios distintos. A ausência de negócios antes da primeira observação, por si só, deixa indeterminadas a hora do primeiro negócio oficial e a existência de perdas. Uma sessão nova soma somente seus negócios. Lacunas e cobertura tardia podem deixar saldo parcial mesmo com leitura atual consistente.
- A inicialização da 1.08 chamava `Configurar` e depois `ReiniciarLeitura(0)`. Cada chamada inicializava o consumidor e avançava a geração, de modo que `geração 2 | corte N/D | excluídos 0` é a assinatura esperada da referência inicial numa instância nova. Após um clique manual sem cotação sincronizada, o corte também podia ficar N/D enquanto o consumidor aguardava a primeira referência de mercado. Segmento e sessão não apagavam o corte. O novo relatório informa explicitamente o tipo de referência.
- Na 1.08, o botão descartava a amostra de captura, os provisórios e os candles. Na 1.08.1, **Zerar → Confirmar** em até 4 s por padrão reinicia só o CVD Desde RESET. Trocar de controle cancela a confirmação. O corte usa o último ID publicado e o milissegundo de mercado do clique, com espera por uma referência sincronizada quando necessário. Só entram no saldo novo IDs acima da fronteira publicada e execução depois do corte. Todo o milissegundo de corte fica excluído dessa âncora, porque a interface não oferece posição confiável de clique dentro do grupo. Os provisórios continuam na captura e contribuem para Delta, sessão e segmento quando forem publicados. O candle do corte conserva o Delta observado do intervalo e sinaliza que o saldo Desde RESET cobre uma fração dele. Candles anteriores, lacunas, cursores de negócios e de evidências sobrevivem ao clique.

### Painel, buffers e desempenho

- **Zerar** é a ação. **CVD Segmento**, **CVD Sessão** ou **CVD RESET** selecionam a âncora. **Modo**, **Relatório**, **Minimizar** e **Restaurar** mantêm funções próprias. O painel mede a fonte, deixa margem inferior e oferece paginação em altura reduzida. Se a altura permite apenas um controle, o Relatório dá acesso aos detalhes. O funcionamento gráfico, o cabeçalho e os controles ainda devem ser conferidos numa subjanela real, inclusive em DPI e temas diferentes.
- Os 19 buffers públicos mantêm índice, tipo, sinal, unidade e `EMPTY_VALUE`. O cabeçalho usa `PLOT_SHOW_DATA` para priorizar as grandezas do modo ativo. Os dados auxiliares e de qualidade continuam disponíveis pelos buffers e pelo painel/relatório. A linha de CVD conserva os dois plots `DRAW_LINE` vazios nas rupturas. [Configuração de plots no MQL5](https://www.mql5.com/en/book/applications/indicators_make/indicators_plotindexsetinteger)
- Na amostra real da 1.08, a captura mediu média de 0,012 ms e máximo de 26,094 ms. A leitura teve 0,001 ms e 1,647 ms. O painel teve 144.826 medições, média de 2,233 ms e pico de 144,353 ms. O timer teve 555.841 medições, média de 0,660 ms e pico de 148,393 ms. P95/P99 do painel e do timer ficaram no teto de 10 ms da primeira faixa. A média impressa de 0,000 ms em outras fases reflete a precisão da apresentação. Esses dados indicam onde investigar o custo. A causa dos picos individuais permanece indeterminada.
- O layout é refeito quando a subjanela muda, e o painel atualiza apenas as propriedades e textos alterados. A medição de caracteres ocorre na mudança de texto. O timer deixa de repintar buffers sem alteração e solicita redesenho se houver mudança de painel ou série publicada. Foram acrescentadas medições monotônicas de layout, solicitação de redesenho, RESET e evidências, com quantidade, média, máximo, P95 e P99. Uma comparação de ganho em pregão requer a mesma corretora, contrato, recorte e visualização.

### Roteiro em pregão

1. **Instalação.** Abra o WDO vigente da Clear em M1. Carregue a versão 1.08.1 com captura a 50 ms e estabilização a 500 ms. Confira o painel, os seletores, o cabeçalho, a minimização e a restauração. Reduza a subjanela e percorra as páginas.
2. **Sessão.** Compare grade e sessão operacional no relatório. Confira fonte, primeiro observado, início local, origem e fronteiras. Inicie durante a sessão para verificar a indicação parcial do primeiro candle e teste uma configuração manual ou exceção confirmada.
3. **Evidências e continuidade.** Observe ao menos 30 min e gere relatório. Compare IDs produzidos, consumidos, pendentes e indisponíveis. Confira perdas do consumidor, a faixa de interrupção, momento de detecção e a quebra da linha nas três âncoras.
4. **RESET.** Guarde o relatório anterior ao clique. Use **Zerar** e depois **Confirmar** durante um candle. Confira os dois limites de corte, a preservação dos outros saldos e dos candles e o avanço da geração. Gere outro relatório e mude de modo e de âncora. A geração deve permanecer a mesma após a troca visual.
5. **Performance.** Compare a 1.08 e a 1.08.1 em recortes equivalentes. Observe média, máximo, P95/P99, painel, layout, redesenho e memória. Anote configuração, DPI, quantidade de instâncias e eventos de desconexão.
6. **Corretoras e contratos.** Identifique e registre as coletas de WDO Clear, DOL Clear, WDO BTG e DOL BTG separadamente. Reaplique os passos anteriores a cada feed.


### Verificações, compilação e integridade

| Suíte | Cenários | Aprovados | Reprovados | Não executados |
| --- | ---: | ---: | ---: | ---: |
| Captura | 102 | 102 | 0 | 0 |
| Agregação | 51 | 51 | 0 | 0 |
| Correção de Delta, fonte de 11 pt | 16 | 16 | 0 | 0 |
| Correção de Delta, conferência adicional a 9 pt | 16 | 15 | 1 | 0 |
| Delta/CVD 1.08, executada com os fontes 1.08.1 | 63 | 63 | 0 | 0 |
| Auditoria 1.08.1 | 63 | 63 | 0 | 0 |
| Cargas de regressão | 8 | 8 | 0 | 0 |
| Novas cargas com reentrega e saltos controlados | 4 | 4 | 0 | 0 |

- **Execução.** As suítes foram executadas em cálculo matemático no MT5 Clear portátil 6380, com entradas sintéticas em memória. A captura e a agregação anteriores somaram 153 casos. Com os 16 do diagnóstico a 11 pt e os 63 do CVD, os 232 casos da regressão passaram. No ensaio a 9 pt, DPI 96, o único caso reprovado esperava a tabela compacta a 308 px. O preço mediu 45 px e o Delta −75,00 apareceu na tabela normal. A 11 pt o preço mediu 59 px e o caminho compacto passou. Os testes anteriores ficaram intactos. O primeiro ensaio da 05.1 detectou a leitura da geração antes da inicialização explícita. A inicialização foi corrigida e o teste passou na execução final.
- **Saturação.** Uma fonte sintética submetida ao motor protegido produziu 70 evidências após a publicação. O consumidor encontrou 64 e identificou o salto de seis IDs, de 1 a 6, com 70 negócios observados e zero perdas de negócios. Uma segunda leitura sem mudança não recontou nada. Um teste separado avançou o piso com `NovaAmostra` e confirmou o salto mesmo com zero evidências retidas. O teste com cursor explicitamente alinhado ao novo piso ficou sem perda.
- **Interface.** As verificações em memória cobriram os índices 0 a 18, sinais, zero e N/D, Delta percentual, códigos de qualidade e saldos. A geometria passou nas cinco larguras de 280 a 600 px e nas fontes de 9, 11 e 12 pt em DPI 96, incluindo layouts completo, paginado, minimizado e área que comporta 1 botão. O teste exercitou a lógica dos seletores e da confirmação sem captura em pregão. A aparência final, os eventos reais no gráfico e a leitura externa com `iCustom/CopyBuffer` continuam no roteiro de validação.
- **Compilação.** O indicador e as suítes Delta/CVD compilaram com 0 erros e 0 avisos nos MetaEditors Clear 6410 e BTG 6380. Diagnóstico, histórico repetido e três suítes anteriores também compilaram em cópias com 0 erros e 0 avisos. O registro informa caminhos, horários e binários produzidos. O projeto recebeu os EX5 do indicador e da nova suíte produzidos pela Clear. [Registro das compilações e testes](tests/verificacao-etapa051.log) [Nova suíte compilada](tests/DeltaCVDAuditoriaTestes.ex5)
- **Integridade.** O backup da versão 1.08 contém 26 entradas conferidas por SHA-256. Os originais de captura e agregação, o diagnóstico 1.07.1, o histórico, os testes e binários anteriores foram preservados. O SHA-256 do backup é `FE1FD2773509093FD4BA67152357DB9D6FEF68E8DEB996F8CB8B85B6316CD585`. Os motores têm os mesmos hashes antes e depois. `OrderFlow.mqh` permaneceu com `75BE6B8EC9917E1484CCF46B55D3E7DC1D69F26C06CECA220AB48544E7F42981` e `FlowAggregation.mqh` com `42D8C14E92938A2B7B5E2F47F9B64C2B532DF26614AB27F6310FC9B1AA0F8CA8`. [Backup recuperável da 1.08](backup-1.08.zip)

| Negócios | Regressão 1.08 → 1.08.1, tempo total (ms) | Carga com evidências, total / pico (ms) | Evidências produzidas / consumidas / indisponíveis | IDs de negócio perdidos por injeção |
| ---: | ---: | ---: | ---: | ---: |
| 1.000 | 0,328 → 0,232 | 0,217 / 0,058 | 4 / 4 / 0 | 0 |
| 10.000 | 2,997 → 2,068 | 2,003 / 0,050 | 40 / 40 / 0 | 0 |
| 50.000 | 13,963 → 10,252 | 10,819 / 0,071 | 199 / 196 / 3 | 2 |
| 100.000 | 26,960 → 21,754 | 22,466 / 0,089 | 394 / 391 / 3 | 2 |

A primeira coluna de tempos compara a suíte 05 sem alterações, compilada contra cada versão e executada no mesmo terminal portátil. A nova carga inclui reentregas de todos os negócios e de cada evidência consumida, sem dupla contagem. Os tempos incluem a geração da amostra e são observações de uma execução, com custo gráfico real ainda pendente. A carga com retenção de 32 candles estimou 98.632 B para o consumidor. Nas capacidades padrão, foram medidos 862.216 B estimados para o consumidor e 16.032 B para a série. Usando as estimativas de captura e buffers do recorte real da 1.08, o total comparável é 21.545.684 B, cerca de 20,55 MiB. Esse total usa a mesma quantidade de barras do recorte e não mede o heap do terminal.

**Status da etapa 05.1 — IMPLEMENTAÇÃO CONCLUÍDA / VALIDAÇÃO EM PREGÃO PENDENTE.** O roteiro acima cobre o fechamento da etapa. O motor de absorção permanece previsto para a etapa 06.

## ETAPA 06 — WDO ABSORPTION ENGINE 1.09

**18/12/2026 · IMPLEMENTAÇÃO CONCLUÍDA / VALIDAÇÃO EM PREGÃO PENDENTE.** O indicador avalia potenciais absorções a partir de negócios estabilizados do contrato em observação. O marcador representa um candidato experimental, com lado passivo inferido. A eficácia operacional ainda carece de calibração estatística e validação por feed. A próxima etapa prevista é **07 — Score e regiões de defesa**.

### Entrega e integridade

- [AbsorptionEngine.mqh](AbsorptionEngine.mqh) contém o motor independente. [WDO_Absorption.mq5](WDO_Absorption.mq5) coordena captura, painel, marcadores, relatório e buffers. [WDO_Absorption.ex5](WDO_Absorption.ex5) é o indicador compilado.
- [AbsorptionEngineTestes.mq5](tests/AbsorptionEngineTestes.mq5) e [AbsorptionEngineTestes.ex5](tests/AbsorptionEngineTestes.ex5) constituem a suíte de testes. O [registro de verificação](tests/verificacao-etapa06.log) contém os resultados, builds, datas, caminhos e medições.
- O [backup 1.08.1](backup-1.08.1.zip) contém 29 entradas, incluindo fontes, EX5, suítes, logs e documentação. Foi extraído em diretório isolado e os 29 SHA-256 conferiram com o estado inicial. O ZIP tem SHA-256 `B729FC0A24BE9F7D45F6A587BC132ED0A9E0034FA4B283B8D9B585470F62F7E6`. Os backups anteriores ficaram fora do novo arquivo.
- Os testes, históricos e EX5 anteriores foram preservados. A Etapa 06 altera este documento entre os arquivos preexistentes.

| Arquivo protegido | SHA-256 antes e depois |
| --- | --- |
| `OrderFlow.mqh` | `75BE6B8EC9917E1484CCF46B55D3E7DC1D69F26C06CECA220AB48544E7F42981` |
| `FlowAggregation.mqh` | `42D8C14E92938A2B7B5E2F47F9B64C2B532DF26614AB27F6310FC9B1AA0F8CA8` |
| `DeltaCVD.mqh` | `15170E8006064D249D27DC78019A5E5C4DCBC3A7029CB833A1162C76077843D5` |
| `WDO_Diagnostico.mq5` 1.07.1 | `1E473B5642205476F76576687A00534E01CB8EBFEE464AF183077E70C5F98132` |
| `WDO_CVD_Delta.mq5` 1.08.1 | `556698C8F8F04EBB95EE830F6E835A67E7F43D336313CBBDD3FF2B41E69C2378` |

### Captura, cálculo e parâmetros experimentais

Uma instância usa um `COrderFlowEngine` e um cursor `Ler` de até 512 negócios estabilizados por ciclo. `CFlowAggregation.ProcessarLote` recebe o mesmo lote e informa volume, Delta, níveis, sete janelas e referências relativas. A detecção usa uma janela de 3, 5, 10, 15, 30 ou 60 s. O relatório inclui a de 1 s para contexto. O timeframe do gráfico serve à apresentação. Os horários operacionais reutilizam `CSessoesCvd`. O cálculo do CVD é independente do detector.

| Campo | Padrão | Unidade ou opções |
| --- | ---: | --- |
| Captura, estabilização e anel da fonte | 50 ms / 500 ms / 50.000 | Captura de 10 a 1.000 ms, estabilização de 250, 500, 1.000 ou 2.000 ms |
| Janela ativa | 10 | 3, 5, 10, 15, 30 ou 60 s |
| Volume relativo total | ≥ 3,0 | Vezes a mediana anterior |
| Dominância agressora | ≥ 70% | % do volume classificado |
| Concentração | ≥ 60% | % do volume do lado agressor |
| Volume agressor | ≥ 100 | Unidade publicada pelo contrato |
| Negócios e timestamps na faixa | ≥ 10 / ≥ 3 | Negócios e horários distintos do lado agressor |
| Amplitude e progresso direcional | ≤ 2 / ≤ 1 | Ticks do contrato, configuráveis até 128 |
| Largura de faixa | 1 | Até 1, 2 ou 3 níveis adjacentes com negócios |
| Classificação | ≥ 95% | Mínimo para contagem de negócios e volume |
| Referência | ≥ 20 | 20 a 60 blocos válidos, sem sobreposição |
| Observação posterior | 5 | Segundos de mercado, de 1 a 60 |
| Resposta contrária e continuação | ≥ 2 / ≥ 2 | Ticks a partir da respectiva borda da faixa |
| Retenção e apresentação | 500 / 250 ms | 1 a 500 eventos. Atualização visual de 100 a 10.000 ms |

- **Lados.** Delta é BUY menos SELL. Delta percentual usa o volume classificado como denominador. A agressão SELL dominante sugere potencial absorção compradora, com BUY passivo inferido. A agressão BUY dominante sugere potencial absorção vendedora, com SELL passivo inferido. A dominância é a fração do volume classificado no lado prevalente. O Delta percentual explica a mesma assimetria.
- **Volume relativo.** Divide o volume atual pela mediana de blocos anteriores. Cada bloco usado termina antes da janela avaliada, pertence à referência válida da sessão e do segmento e ocupa uma amostra na retenção de 60. Mediana zero e amostra insuficiente têm estados distintos. O motor expõe os relativos de BUY, SELL e frequência quando disponíveis. O limiar absoluto de 100 é experimental para WDO e pode ser ajustado separadamente no DOL e em cada feed.
- **Preço.** A concentração divide o volume do lado na faixa pelo volume daquele lado na janela. A participação do nível principal divide o volume total naquele nível pelo total negociado na janela. A faixa maximiza o volume do lado agressor entre os níveis contíguos negociados. O desempate prefere a menor largura e o menor limite inferior. O preço principal é o nível com maior volume do lado dentro da faixa e, em empate, o menor preço. A largura é medida em níveis da grade real.
- **Movimento.** A amplitude é máximo menos mínimo em ticks. O deslocamento líquido usa os grupos inicial e final e fica N/D quando o preço de um extremo temporal é ambíguo. O progresso é a parte não negativa desse deslocamento na direção agressora. Seus limites inferior e superior vêm dos extremos dos grupos. Para passar, todo o intervalo possível deve ficar no limiar. As excursões usam o primeiro grupo e os extremos negociados. Maior negócio, volume médio e participação do maior são descritivos. A eficiência é volume agressor por `max(1, ticks)` de amplitude ou progresso. O zero observado continua registrado como zero.
- **Persistência.** A contagem de negócios mantém a multiplicidade por ID. Grupos de milissegundo fornecem a contagem de horários e os extremos de preço. O motor registra a quantidade de negócios no nível principal, os horários distintos nesse nível e os horários do lado agressor na faixa, incluindo primeira e última ocorrência. Um negócio com mais de metade do volume do lado na faixa recebe marca de concentração em bloco. A persistência depende do mínimo de horários configurado.
- **Custo.** A busca por faixa consulta os níveis da agregação dentro do intervalo da janela, até 128 ticks de amplitude. Acima desse limite o filtro de amplitude já bloqueia e as métricas de faixa ficam N/D. A fila temporal da região é incremental enquanto faixa, preço principal e lado são os mesmos. Uma mudança de região pode recompor a fila a partir dos registros retidos. Um anel registra negócios e outro registra grupos de milissegundo, com 50.000 posições cada, além de uma fila auxiliar de mesma capacidade.
- **Identificação e sessão.** O motor consulta as propriedades do símbolo no terminal e mantém o contexto por instância, contrato, conta e servidor. A grade semanal do terminal fornece os intervalos de negociação. Pausas e mudanças de intervalo separam a formação. A sessão operacional mostrada é uma inferência a partir da grade do servidor. A primeira execução observada informa o que o terminal entregou, e a fronteira estabilizada informa até onde a amostra observada pode ser examinada. Quando a grade não permite identificar o intervalo, o motor bloqueia candidatos. A troca de contexto reinicializa a instância em memória. [Propriedades do símbolo](https://www.mql5.com/en/docs/constants/environment_state/marketinfoconstants) [Sessões do símbolo](https://www.mql5.com/en/docs/marketinformation/symbolinfosessiontrade)

### Eventos e qualidade

A janela é `(fim estabilizado − duração, fim estabilizado]` em milissegundos do mercado. A origem do candidato guarda o símbolo, a geração, o segmento, o intervalo, os IDs inicial e final dos negócios, os filtros e os valores que sustentaram a detecção. O registro guarda separadamente a fronteira estabilizada, a disponibilidade em horário de mercado, a hora local da detecção, a hora local em que o marcador foi enviado ao gráfico e os instantes do desfecho e de revisão. O marcador usa a referência de mercado disponível no momento da detecção, com precisão gráfica de segundos.

- **Estados e observação.** O candidato passa a em observação depois da criação. Somente grupos publicados estritamente após o fim original podem resolver o episódio. Para agressão BUY, a resposta contrária ocorre abaixo do limite inferior e a continuação acima do superior. Para SELL, as direções se invertem. Duas barreiras no mesmo milissegundo produzem resposta indeterminada. A expiração exige cobertura até o prazo. Desconexão, lacuna, registro inválido ou sessão interrompida podem invalidar o acompanhamento. Uma revisão de qualidade preserva os campos da detecção, a posição do marcador e o desfecho anteriormente observado.
- **Deduplicação e rearme.** O ID cresce na instância. A deduplicação compara geração, intervalo de sessão, segmento, lado passivo e interseção inclusiva da faixa. Um episódio ativo mantém o bloqueio de sobreposição. Depois do desfecho, o mesmo episódio ainda bloqueia até uma janela coberta perder os filtros, negociar fora da faixa original ou mudar de contexto. Lado oposto e faixa independente podem formar outro evento. Se a retenção cheia contiver apenas episódios ativos ou ainda bloqueando rearme, o novo evento é recusado e a saturação é contabilizada. Caso haja espaço recuperável, sai o evento finalizado mais antigo com bloqueio já encerrado.
- **Evidências.** Evidências anteriores à publicação, inclusões pós-publicação, IDs indisponíveis e perdas de negócio têm contadores próprios. Uma inclusão tardia cruza as datas da janela, da referência relativa e da resposta. Uma revisão de referência usa a faixa temporal dos blocos retidos, pois a interface pública expõe os seus extremos, e pode ser conservadora em blocos intermediários ausentes. Se a evidência puder contaminar a referência em uso, a agregação começa novo aquecimento após o limite suspeito. A API pública de lote precisaria expor a invalidação seletiva de blocos e os timestamps descartados do anel de evidências para uma recuperação mais localizada. Evidência indisponível compromete as amostras potencialmente atingidas até o maior limite de mercado observado. Os timestamps dos IDs de evidência perdidos ficam N/D.
- **RESET e janela.** RESET local em duas etapas encerra os pendentes, conserva eventos anteriores, negócios provisórios, cursor, contadores acumulados e referência disponível. A nova geração exige uma janela inteira após o corte de mercado, incluindo exclusão do milissegundo do clique. Se o clique não tiver cotação sincronizada, o detector aguarda a primeira referência. O seletor de janela usa a mesma fronteira e cada duração continua com sua referência própria. Alterações de parâmetros do MT5 e de timeframe reinicializam a instância.
- **Diagnóstico.** O resumo mostra a qualidade temporal, os valores observados e o motivo de bloqueio. O checklist usa OK, bloqueado ou N/D por filtro. As estatísticas contam janelas distintas por segmento e fim, além dos ciclos. O denominador dos bloqueios é o total de janelas distintas avaliadas. Uma janela pode falhar em vários filtros. Os contadores de desfecho registram observações e invalidações posteriores como transições diferentes.
- **API em memória.** `Configurar`, `AlinharFonte`, `Processar`, `AlterarJanela` e `Reset` controlam a instância. `Metricas`, `Janela`, `Dados`, `Performance` e `Acumulados` retornam fotografias. `Ultimo` devolve o último candidato. `Evento` enumera os slots retidos, com `finalizado`, `estado` e `qualidade` no próprio registro. Slots podem ser reutilizados e o identificador que o consumidor deve guardar é o ID da instância.

### Interface e buffers públicos

O painel escuro tem Resumo, Critérios, Eventos, seletor de janela, Relatório, Zerar e Minimizar. Páginas acomodam alturas reduzidas. Círculos verdes representam BUY passivo inferido, vermelhos representam SELL passivo inferido e amarelos sinalizam qualidade comprometida. O tooltip mostra lado agressor, preço, volume, Delta, volume relativo, concentração, amplitude, persistência e qualidade. O diário Experts publica um relatório sob demanda, incluindo candidatos recentes e medições monotônicas. [Timer de alta resolução](https://www.mql5.com/en/book/applications/timer/timer_event_set_millisecond)

Os 15 buffers `double` têm tipo `INDICATOR_DATA` e plot `DRAW_NONE`. A chave do candle é o momento de disponibilidade de mercado. Cada candle pode conter vários candidatos. Os campos de evento usam o **maior ID retido** naquele candle, e a contagem é a dos candidatos ainda retidos. Os buffers cobrem até 2.000 candles recentes. [DRAW_NONE](https://www.mql5.com/en/docs/customind/indicators_examples/draw_none) [CopyBuffer](https://www.mql5.com/en/docs/series/copybuffer)

| Índice | Campo | Unidade e semântica |
| ---: | --- | --- |
| 0 | Candidato comprador | 1 se há BUY passivo inferido retido, 0 se o candle tem prova de cobertura e não tem ocorrência desse lado |
| 1 | Candidato vendedor | 1 se há SELL passivo inferido retido, 0 nas mesmas condições |
| 2 | Preço principal | Unidade de cotação |
| 3 | Volume agressor | Volume executado do lado dominante |
| 4 | Delta | Volume BUY − SELL, com sinal |
| 5 | Delta percentual | % do volume classificado, com sinal |
| 6 | Volume relativo | Múltiplo da mediana anterior |
| 7 | Concentração | % do volume do lado agressor |
| 8 | Amplitude | Ticks |
| 9 | Estado do evento | 0 inativo, 1 candidato, 2 em observação, 3 resposta contrária, 4 continuação, 5 indeterminada, 6 sem desfecho, 7 invalidado, 8 encerrado |
| 10 | Qualidade | 0 N/D, 1 observada, 2 interrompida, 3 tardia, 4 evidência indisponível |
| 11 | Contagem | Quantidade de candidatos retidos, ou 0 quando a ausência tem prova de cobertura |
| 12 | ID | Sequência do último candidato no candle, local à instância |
| 13 | Disponibilidade de mercado | Timestamp em milissegundos |
| 14 | Cobertura do candle | 1 quando a ausência pôde ser avaliada ao longo do candle. Demais valores ficam vazios |

`EMPTY_VALUE` representa dado indisponível ou campo sem candidato. Um candle em formação pode mostrar candidatos antes de ter prova de cobertura integral. Perdas e evidências podem retirar a prova dos zeros anteriores. Quando todos os candidatos de um candle saem da retenção, a projeção daquele episódio volta a ficar vazia. Marcadores no mesmo segundo e preço podem se sobrepor visualmente. O relógio local não preenche cobertura.

O carregamento como dependência de `iCustom` pode usar `ExibirPainel=false` e `ExibirMarcadores=false`. Nessa modalidade, o MetaTrader entrega `OnCalculate` para alimentar a leitura com a mesma limitação de cadência, e o timer é próprio da instância anexada ao gráfico. A leitura externa do indicador em gráfico real ainda precisa ser verificada. [OnTimer em indicadores dependentes](https://www.mql5.com/en/book/applications/timer/timer_ontimer) [iCustom](https://www.mql5.com/en/docs/indicators/icustom)

### Casos de 16/12/2026 e verificação

| Agressão observada | BUY | SELL | Total | Delta | Volume relativo | Concentração |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| BUY | 1.325 | 112 | 1.437 | +1.213 | 8,38× | 89,66% em 5.780,5 |
| SELL | 102 | 976 | 1.078 | −874 | 6,29× | 96,00% em 5.780,0 |

No primeiro recorte, os testes reproduzem 34 negócios, maior volume de 922, amplitude de dois ticks, mediana 171,50, Delta de +1.092 no nível e participação de 89,35% desse nível no total. Uma distribuição temporal sintética atende aos critérios e outra, com os mesmos agregados, falha por persistência. No segundo recorte, o teste reproduz os agregados disponíveis. Os recortes observados não fornecem a sequência necessária para concluir se houve candidato válido.

Os testes da Etapa 06 rodaram no MT5 portátil build 6380, em modo de cálculo matemático, com dados sintéticos em memória. Os adaptadores de teste não enviam ordens e esse modo não simula negócios do mercado. [Modo de cálculo matemático do MetaTrader](https://www.mql5.com/en/book/automation/tester/tester_math_calc)

| Suíte | Total | Aprovados | Reprovados | Não executados |
| --- | ---: | ---: | ---: | ---: |
| Captura | 102 | 102 | 0 | 0 |
| Agregação | 51 | 51 | 0 | 0 |
| Delta, regressão principal a 11 pt | 16 | 16 | 0 | 0 |
| Delta/CVD | 63 | 63 | 0 | 0 |
| Auditoria 05.1 | 63 | 54 | 9 | 0 |
| Cargas anteriores | 12 | 12 | 0 | 0 |
| Delta, rodada adicional a 9 pt | 16 | 16 | 0 | 0 |
| Absorção | 65 | 65 | 0 | 0 |
| Cargas de absorção | 5 | 5 | 0 | 0 |

O ambiente atual mediu DPI 120. As nove reprovações antigas foram expectativas de layout da auditoria CVD a 11 e 12 pt. A rodada adicional do Delta a 9 pt passou com DPI 120. A expectativa de tabela compacta a 9 pt e DPI 96 registrada na Etapa 05.1 continua documentada. Aquela combinação de DPI não foi reexecutada na Etapa 06. As suítes antigas e os motores usados para gerar os seus adaptadores de regressão conferem por SHA-256.

O indicador e a suíte compilaram no MetaEditor Clear **6410** e BTG **6380**, em ambos os casos com **0 erros e 0 avisos**. Os binários entregues são os da Clear. O relatório de verificação inclui as durações e os caminhos de compilação.

### Desempenho e limite da validação

A estimativa do motor com agregação, auxiliares e 500 eventos é **23.515.640 B** (22,43 MiB). Os buffers públicos custam `15 × 8 × número de barras` bytes, conforme a série alocada pelo terminal. A captura, o painel e os objetos têm custos adicionais. O relatório em Experts mede captura, leitura, agregação, filtros, acompanhamento, evidências, buffers, objetos, solicitação de redesenho e ciclo. Os percentis são limites de faixas de duração. O tempo de solicitação de redesenho é uma medida separada da renderização do terminal.

| Carga | Total (ms) | Média incremental (ms) | Pico incremental (ms) |
| --- | ---: | ---: | ---: |
| 1.000 negócios, preço único | 1,386 | 0,661 | 0,672 |
| 10.000 negócios, níveis variados | 12,105 | 0,587 | 0,712 |
| 50.000 negócios, preço único | 68,316 | 0,685 | 1,388 |
| 100.000 negócios, níveis variados e troca de segmento | 79,769 | 0,396 | 0,695 |
| 120 episódios | 11,143 | 0,061 | 0,281 |

As quatro cargas de negócios cobrem preço único, muitos níveis, horário idêntico, reentrega, saturação do anel auxiliar, perda de IDs, evidências e mudança de segmento. A quinta formou 120 episódios, expirou os 120 com cobertura, manteve a retenção de 50 e descartou 70 finalizados. Os valores de cada carga estão no [log](tests/verificacao-etapa06.log). A carga com 100.000 negócios inclui agregação por níveis e análise de janelas, por isso mede um trabalho diferente da referência de 21,754 ms do Delta/CVD 1.08.1. O custo com feeds e gráficos reais segue pendente.

### Roteiro de validação em pregão

1. **Instalação.** Copie o EX5 para uma subpasta de `MQL5\Indicators` da corretora. Para recompilar, mantenha `WDO_Absorption.mq5`, `AbsorptionEngine.mqh`, `OrderFlow.mqh`, `FlowAggregation.mqh` e `DeltaCVD.mqh` na mesma pasta. Anexe o indicador ao WDO vigente da Clear em M1. Confira 50 ms, 500 ms, janela de 10 s e apresentação.
2. **Aquecimento.** Verifique a grade, a origem de cobertura e a amostragem da mediana. Aguarde 20 blocos válidos e confirme que os bloqueios aparecem enquanto faltar cobertura ou referência.
3. **Candidatos.** Observe pelo menos 60 minutos após o aquecimento. Confira preços, lados, volume, Delta, amplitude, concentração, persistência e mediana. Se não houver candidato, registre os bloqueios sem reduzir automaticamente os limiares.
4. **Resposta.** Compare os horários da detecção, marcador e transição. Confira continuação, resposta contrária, expiração e deduplicação quando ocorrerem. Teste o RESET local e a troca de janela. Leia os 15 buffers via `iCustom/CopyBuffer` e confira candles com mais de um candidato e zeros cobertos.
5. **Qualidade e custo.** Compare os relatórios em períodos equivalentes. Inspecione perdas, saltos de evidência, invalidações, retorno após lacuna, layout, cliques e marcadores com o DPI e o tema em uso, bem como o custo de atualização e a memória.
6. **Outros feeds.** Repita as coletas separadamente em WDO Clear, DOL Clear, WDO BTG e DOL BTG. Compare somente as evidências de cada feed e avalie os limiares de volume por contrato.

Permanecem pendentes a leitura externa dos buffers do CVD, a validação do isolamento do seu RESET em pregão e as coletas independentes em DOL e BTG das etapas anteriores. A conferência explícita dos hashes dos motores foi concluída nesta entrega.

## ETAPA 06.1 — AUDITORIA DO WDO ABSORPTION ENGINE 1.09.1

**18/12/2026 · IMPLEMENTAÇÃO CONCLUÍDA / VALIDAÇÃO EM PREGÃO PENDENTE.** A versão 1.09.1 acompanha os candidatos da regra original em 5, 10, 15 e 30 segundos, registra a qualidade por horizonte, detalha relações entre episódios e permite inspecionar a amostra retida. O próximo escopo previsto é a Etapa 07, score e regiões de defesa.

### Integridade e arquivos

- [AbsorptionEngine.mqh](AbsorptionEngine.mqh) mantém a detecção da 1.09 e acrescenta observação, snapshots de configuração e contadores. [AbsorptionAudit.mqh](AbsorptionAudit.mqh) define contratos de horizonte, coortes, interseção e geometria. O [indicador](WDO_Absorption.mq5) e seu [EX5](WDO_Absorption.ex5) apresentam os resultados.
- [Suíte de auditoria](tests/AbsorptionAuditoriaTestes.mq5), [EX5 da suíte](tests/AbsorptionAuditoriaTestes.ex5) e [registro de verificação](tests/verificacao-etapa061.log) documentam os resultados. As suítes e binários históricos foram preservados.
- O [backup 1.09](backup-1.09.zip) inclui 35 entradas, extraídas em diretório isolado e comparadas por SHA-256 antes das alterações. SHA-256 do ZIP `97149F025F28DE94DFCF12DB52D0F0910FF9D85EA3B870D735941130E89D2909`.

| Motor ou indicador protegido | SHA-256 antes e depois |
| --- | --- |
| `OrderFlow.mqh` | `75BE6B8EC9917E1484CCF46B55D3E7DC1D69F26C06CECA220AB48544E7F42981` |
| `FlowAggregation.mqh` | `42D8C14E92938A2B7B5E2F47F9B64C2B532DF26614AB27F6310FC9B1AA0F8CA8` |
| `DeltaCVD.mqh` | `15170E8006064D249D27DC78019A5E5C4DCBC3A7029CB833A1162C76077843D5` |
| `WDO_Diagnostico.mq5` | `1E473B5642205476F76576687A00534E01CB8EBFEE464AF183077E70C5F98132` |
| `WDO_CVD_Delta.mq5` | `556698C8F8F04EBB95EE830F6E835A67E7F43D336313CBBDD3FF2B41E69C2378` |

### Relatório da 1.09 em 18/12/2026

Foi conferido o relatório original de `17:21:15.482` no diário local `MQL5/logs/20261218.log`. A Clear (XP Investimentos CCTVM) forneceu o WDOF27 em M1, servidor ClearInvestimentos-DEMO, build 6410, grade de 0,5, captura de 50 ms e estabilização de 500 ms. O primeiro negócio observado foi às 12:17:31.642 e a fronteira estabilizada foi 17:21:12.729, aproximadamente 5 h e 3 min de amostra. O segmento 1 estava `OFConsistente`. Os 60.507 negócios lidos eram válidos e o último ID era 60.507. O relatório apontou zero perdas, pendências ou provisórios, 412 evidências pré-publicação e zero evidências tardias ou indisponíveis. Os 10.507 descartes auxiliares coincidem com `60.507 − 50.000`, o descarte normal de posições antigas em um anel cheio.

Das 47.962 janelas distintas em 271.798 ciclos, 47.951 eram elegíveis (99,98% da amostra) e 47.740 foram bloqueadas. Os 222 candidatos correspondem a 96 compradores e 126 vendedores. Há 32 respostas contrárias (14,41%), 18 continuações (8,11%) e 172 expirações (77,48%). Entre os 50 desfechos direcionais, 32/50 foram respostas contrárias e 18/50 foram continuações. Trata-se de estatística descritiva de janelas e gerações misturadas. O diário não contém a sequência integral dos 222 episódios, as janelas intermediárias de cada rearme ou os negócios posteriores necessários para os horizontes complementares.

| Bloqueios observados, sobre 47.962 avaliações | Ocorrências |
| --- | ---: |
| Volume relativo, dominância, amplitude e concentração | 35.715, 16.366, 11.810 e 11.517 |
| Progresso, volume agressor e persistência | 10.938, 8.303 e 1.394 |
| Negócios, referência, ordem temporal e classificação | 876, 594, 151 e 107 |
| Janela e qualidade | 11 e 11 |
| Episódio ativo, rearme e fronteira de configuração/RESET | 1.334, 589 e 232 |

As rubricas se sobrepõem. As identidades verificadas foram `96 + 126 = 222`, `32 + 18 + 172 = 222`, `47.740 + 222 = 47.962` e `47.951 + 11 = 47.962`, com elegibilidade e bloqueio medindo propriedades diferentes. Na 1.09, a geração começa em 1 e sobe com RESET ou mudança interativa de janela. Os detalhes registram geração 13 com janela de 10 s e geração 14 com 15 s, corte 17:17:15.734. O número 14, por si só, deixa indeterminado quantos dos 13 incrementos foram RESETs manuais.

### Casos individuais e conclusões

| Registro | Verificação |
| --- | --- |
| #215 | SELL agressor de 3.020 em volume total de 3.418, Delta −2.622, VR 19,64× e SELL relativo 140,47×. O maior negócio de 3.008 representa 88,00% do total e 99,60% da agressão vendedora. A faixa de 5.672,0 concentrou 100% das vendas e recebeu agressão em 11 horários ao longo de 9.954 ms. É um caso simultaneamente em bloco e persistente por horário. |
| #217 → #218 | Ambos BUY agressor e SELL passivo inferido em 5.672,0, 10 s, geração 13, segmento 1. As formações compartilham 2.031 ms e o intervalo potencial de IDs 59.585–59.590. O prazo primário de #217 terminou às 17:10:58.838 e a janela de #218 terminou às 17:11:01.807. A repetição é compatível com rearme após o prazo, mas o diário deixa o motivo intermediário indeterminado. |
| #220 | A janela tinha Delta +420, agressão de 686, VR 4,07×, concentração 81,49% e amplitude 1 tick. O progresso pontual era N/D, com intervalo conservador [0,1]. Todo o intervalo passa pelo máximo de 1 tick. [0,2] atravessa o limite e é bloqueado. |
| #221 | O diário distingue progresso líquido direcional de 1 tick e excursão favorável de 2 ticks. A excursão mede o extremo visitado, e o progresso usa os grupos extremos no tempo. |
| #222 | Geração 14 e formação de 15 s, SELL agressor em 5.671,0. BUY 31, SELL 1.202, total 1.233, Delta −1.171, VR 3,08×, concentração 61,40%, amplitude e progresso de 1 tick e 19 horários na região. |

Os seis registros da tabela expiraram em 5 s com cobertura, conforme o diário. Os resultados de 10/15/30 s permanecem N/D para a amostra de pregão. Os testes usam distribuições sintéticas identificadas. O perfil de bloco conserva o critério estrito de maior agressão individual acima de 50% do lado na faixa. Os perfis incluem participação do maior no total, maior do lado, maior do lado na faixa, persistência em horários e distribuição experimental. O perfil distribuído exige persistência e ausência de concentração em bloco. Os perfis podem se sobrepor.

### Tempo, horizontes e qualidade

- **Formação.** Os padrões permanecem 50 ms, 500 ms e 50.000 negócios, janela 10 s, VR 3×, dominância 70%, concentração 60%, volume agressor 100, 10 negócios, 3 horários, amplitude 2 ticks, progresso 1 tick, 1 nível, classificação 95% e mediana de 20 a 60 blocos. A persistência da 1.09 ficava sem cálculo quando a amplitude já bloqueava a janela. O diagnóstico agora distingue requisito anterior, filtro pendente de avaliação e métrica N/D. Um intervalo de progresso conhecido é exibido explicitamente.
- **Acompanhamento.** Cada candidato guarda uma formação, o snapshot e quatro resultados de horizonte. Com padrão de 5 s, o horizonte de 5 s é também o primário. Instâncias com prazo primário personalizado conservam esse prazo em um resultado adicional interno. As barreiras padrão ficam a 2 ticks das bordas. Em cada horizonte, a primeira barreira estável em `(fim da formação, prazo]` decide o desfecho. Um toque aos 8 s pode resolver 10/15/30 s, enquanto o de 5 s conserva sua eventual expiração. Barreira dupla no mesmo grupo gera indeterminação. Os resultados primários continuam governando o rearme.
- **Cobertura e relógios.** A expiração exige a fronteira estabilizada até o prazo. O primeiro toque exige cobertura até o grupo correspondente. Os registros separam fim da formação, fronteira da fonte, prova exigida, mercado do toque, disponibilidade local e solicitação visual. Durações locais usam relógio monotônico. O grupo pode ser marcado como recebido no lote da detecção e só participa de desfechos com cobertura. As métricas do trajeto completo incluem excursões relativas às bordas, amplitude, volume e negócios. O último preço e o preço da primeira barreira ficam N/D se o grupo não determina um valor único.
- **Revisões.** Falha após primeiro toque pode comprometer apenas o trajeto completo. A revisão na formação ou referência original alcança todos os horizontes que dependem dela. Evidência no acompanhamento altera apenas os recortes atingidos. Primeiro resultado, timestamp e métricas de formação ficam preservados. O estado corrente e os contadores mudam para refletir a revisão. IDs de negócio perdidos, evidências indisponíveis e descarte normal têm diagnósticos distintos.
- **Configuração e retenção.** A mudança interativa de janela encerra o primário pendente conforme a 1.09 e conserva os horizontes complementares antigos com seu snapshot. RESET interrompe os acompanhamentos ainda abertos. Trocas de sessão e segmento encerram observações que não podem continuar com a cobertura antiga. A retenção é de 500 eventos. Um slot com resultado ainda pendente permanece protegido e pode bloquear uma nova admissão em saturação, com contador explícito. Um resultado concluído pode sair da retenção mesmo se houver métricas complementares de trajetória ainda em curso. A fonte e o fluxo são compartilhados.
- **Episódios.** Uma fila de episódios ativos mantém a regra da 1.09. Para cada novo candidato, o motor pode vincular o anterior relevante do mesmo segmento e intervalo de sessão, indicando lado, interseção de faixa, tempo, IDs potenciais, último rearme e negócios novos do lado agressor na faixa, quando verificáveis. O vínculo é diagnóstico e não interfere na regra. Há uma fila independente de acompanhamento para evitar varrer toda a retenção a cada avanço.

### Estatísticas, interface e compatibilidade

O relatório resumido mostra instância e janelas de formação. A opção **Gerações** detalha parâmetros, cortes, sessão e segmento, com retenção explícita de 64 gerações e 128 contextos e contadores de descarte. Cada horizonte tem contagens exclusivas de pendentes, respostas contrárias, continuações, sem desfecho, indeterminados, invalidados e interrompidos. O denominador de respostas direcionais é respostas mais continuações. A comparação adicional usa retidos com prova de cobertura integral nos quatro prazos e mostra incluídos e excluídos. Perfis e coorte madura consultam a retenção, enquanto totais da instância e das janelas sobrevivem ao descarte. No diário, as transições primárias legadas são exibidas à parte dos estados correntes por horizonte.

O painel tem Resumo, Critérios, Eventos, Horizontes e Estatísticas. **Listar** em Eventos emite detalhes retidos em lotes mediante solicitação. **Gerações** em Estatísticas usa o mesmo princípio. Um marcador por candidato mantém o preço e horário originais. Círculo vazado é pendente, círculo preenchido é resposta contrária, cruz é continuação, traço é expiração, interrogação é indeterminação, exclamação é invalidado e losango é interrompido. O seletor visual começa no primário e os filtros começam em Todos. A projeção de preço/tempo verifica a interseção em pixels com o painel e oculta o glifo quando necessário. Minimizando, redimensionando, deslocando ou alterando a escala a projeção é revista. A prioridade de clique dos botões é independente da ordem de desenho. [Coordenadas do gráfico](https://www.mql5.com/en/docs/chart_operations/charttimepricetoxy) [Prioridade de clique](https://www.mql5.com/en/book/applications/objects/objects_z_order)

Os buffers **0 a 14** preservam o contrato da Etapa 06. Incluem o estado primário, sinais, `EMPTY_VALUE`, contagem de retidos e maior ID por candle. A janela de visualização e o horizonte escolhido são independentes do cálculo. A API interna `Evento` fornece resultados individuais. A suíte inclui o modo `ConferirBuffersExternos`, que solicita os 15 índices no terminal via `iCustom/CopyBuffer` e registra quantos estão acessíveis. Leitura de índices vazios, inspeção de valores de eventos e validação gráfica são verificações diferentes. [CopyBuffer](https://www.mql5.com/en/docs/series/copybuffer)

### Verificações, compilação e desempenho

Os testes rodaram com dados sintéticos no modo de cálculo matemático do MT5 portátil 6380. Os 12 candidatos e a linha de totais da comparação determinística coincidiram entre a fonte 1.09 restaurada e a 1.09.1. Foram conferidos IDs, lados, tempos, preço, faixa, volume, Delta, volume relativo, concentração, amplitude, persistência, progresso e o desfecho primário. As diferenças previstas sob saturação são testadas isoladamente. [Registro completo](tests/verificacao-etapa061.log) [Cálculo matemático no MT5](https://www.mql5.com/en/book/automation/tester/tester_math_calc)

| Suíte | Total | Aprovados | Reprovados | Não executados |
| --- | ---: | ---: | ---: | ---: |
| Captura | 102 | 102 | 0 | 0 |
| Agregação | 51 | 51 | 0 | 0 |
| Delta a 11 pt | 16 | 16 | 0 | 0 |
| Delta/CVD | 63 | 63 | 0 | 0 |
| Auditoria anterior 05.1 | 63 | 54 | 9 | 0 |
| Absorção da Etapa 06, sobre o motor refinado | 65 | 65 | 0 | 0 |
| Cargas anteriores | 17 | 17 | 0 | 0 |
| Delta a 9 pt, rodada adicional | 16 | 16 | 0 | 0 |
| Auditoria 06.1 | 59 | 59 | 0 | 0 |
| Cargas de absorção na 06.1 | 6 | 6 | 0 | 0 |

As nove falhas repetem as expectativas de geometria do CVD a 11/12 pt em DPI 120. A rodada de 9 pt passou em DPI 120. A combinação histórica de 9 pt a DPI 96 não foi reexecutada. A geometria da 06.1 foi ensaiada em memória com DPI 96/120/144 e fontes 9/11/12. A tentativa no terminal gráfico isolado carregou o script e os parâmetros em IBOV M1, sem emissão de resultados de `CopyBuffer`. Clique, sobreposição efetiva, zoom, tooltips e leitura externa de eventos permanecem pendentes.

| Carga | 1.09 restaurada, total (ms) | 1.09.1, total (ms) | 1.09.1, média / pico incremental (ms) |
| --- | ---: | ---: | ---: |
| 1.000 negócios | 0,993 | 0,979 | 0,466 / 0,474 |
| 10.000 negócios | 8,863 | 8,505 | 0,413 / 0,640 |
| 50.000 negócios | 82,356 | 75,021 | 0,753 / 1,231 |
| 100.000 negócios | 107,342 | 137,375 | 0,682 / 1,705 |
| 120 episódios | 12,837 | 12,356 | 0,071 / 0,087 |
| Carga adicional de 160 candidatos e 8 acompanhamentos simultâneos | — | 9,369 | 0,052 / 0,087 |

Uma repetição da carga de 100.000 no mesmo terminal registrou 129,458 ms e pico de 4,322 ms com a 1.09.1. A carga adicional incluiu cinco gerações, reentregas e evidência tardia. Reteve 24 eventos e descartou 136 finalizados. Nessa carga, a observação de horizontes mediu média de 0,001 ms e pico de 0,006 ms. Nos recortes sintéticos comparados, o motor com agregação e capacidade de 500 eventos passou de 23.515.640 B para 26.989.144 B, acréscimo estimado de 3,31 MiB, além da captura e dos buffers. Nos dados reais da 1.09, o ciclo completo teve média de 0,219 ms, P95 ≤ 1 ms, P99 ≤ 5 ms e pico de 22,955 ms. O painel teve média de 0,701 ms e pico de 22,904 ms. A estimativa real total era 37,08 MiB. A 1.09.1 mede acompanhamento, episódios, estatísticas, evidências, painel, marcadores, buffers e solicitação de redesenho separadamente. Os tempos reais da versão refinada permanecem pendentes.

O indicador e a suíte compilaram com **0 erros e 0 avisos** na Clear **6410** e no BTG **6380**. Os EX5 distribuídos vieram da Clear. O título usa **1.09.1** e a propriedade numérica do MetaEditor usa **1.091**. Nenhuma instalação principal foi substituída.

### Roteiro de validação em pregão

- Instale o EX5 1.09.1 em uma subpasta de `MQL5\Indicators` e anexe ao WDO vigente da Clear em M1. Confira captura de 50 ms, estabilização de 500 ms, janela de 10 s e painel.
- Aguarde o aquecimento. Mantenha a configuração por ao menos 60 minutos e gere os relatórios resumido, por geração e de eventos retidos.
- Compare os quatro horizontes, a coorte madura e os horários dos desfechos. Inspecione episódios do mesmo preço, razões de rearme, marcadores, filtros, cliques, zoom, scroll, resize e tooltips.
- Depois de preservar o diagnóstico da coleta, mude para 15 s, gere novo relatório e confirme o tratamento dos acompanhamentos antigos. Teste RESET em duas etapas e confira o corte e a revisão dos pendentes.
- Leia os buffers externamente. Repita em amostras independentes de WDO Clear, DOL Clear, WDO BTG e DOL BTG. O diário de 18/12 descreve a 1.09 da Clear. Os resultados de preço são descritivos e a 1.09.1 aguarda avaliação de pregão e calibração estatística.

## ETAPA 06.2 — IMPLEMENTAÇÃO CONCLUÍDA / VALIDAÇÃO EM PREGÃO PENDENTE

**21/12/2026 · WDO ABSORPTION ENGINE 1.09.2** (propriedade numérica 1.092). O defeito de índice foi reproduzido e corrigido. Não há avaliação de rentabilidade. A Etapa 07 permanece pendente de aprovação explícita.

### Entrega e conferência

- Alterados [indicador](WDO_Absorption.mq5), [binário](WDO_Absorption.ex5), [motor](AbsorptionEngine.mqh) e este progresso. Criados [suíte 06.2](tests/AbsorptionEstabilidadeTestes.mq5), [EX5 da suíte](tests/AbsorptionEstabilidadeTestes.ex5), [registro detalhado](tests/verificacao-etapa062.log) e [backup integral da 1.09.1](backup-1.09.1.zip). Os demais arquivos preexistentes permaneceram intactos.
- Antes da edição, inventário de 45 arquivos com tamanhos, SHA-256 e levantamento dos includes. O ZIP inclui os backups anteriores sem os substituir. Extração em diretório isolado, **45/45** comparações por SHA-256 e segunda leitura das 45 entradas do ZIP entregue. Hash do ZIP `46DBAB2C226B49D5FD91B53710F9C5358EDC2D60F5FA98A3AE1F00812092EC6C`.
- Dependências de produção preservadas. O indicador importa `AbsorptionEngine.mqh`, que importa `FlowAggregation.mqh`, `DeltaCVD.mqh` e `AbsorptionAudit.mqh`. Delta/CVD também usa agregação, que inclui `OrderFlow.mqh`. A suíte inclui as suítes de auditoria 06.1 e motor 06 e usa o código real do painel com a inicialização de produção desativada. Os testes de diagnóstico/Delta usam seus próprios indicadores e testes de agregação. Não há novo coletor.
- As fontes e os EX5 1.09.1 no projeto, no diretório de compilação da Clear da 06.1 e em Indicators da instalação local coincidiram. O hash do EX5 também consta do registro de 18/12. A versão original foi compilada antes da correção e executada em cópia portátil. Não houve substituição de fontes ou binários nas instalações das corretoras.

| Arquivo | SHA-256 verificado |
| --- | --- |
| OrderFlow.mqh, antes e depois | `75BE6B8EC9917E1484CCF46B55D3E7DC1D69F26C06CECA220AB48544E7F42981` |
| FlowAggregation.mqh, antes e depois | `42D8C14E92938A2B7B5E2F47F9B64C2B532DF26614AB27F6310FC9B1AA0F8CA8` |
| DeltaCVD.mqh, antes e depois | `15170E8006064D249D27DC78019A5E5C4DCBC3A7029CB833A1162C76077843D5` |
| WDO_Diagnostico.mq5, antes e depois | `1E473B5642205476F76576687A00534E01CB8EBFEE464AF183077E70C5F98132` |
| WDO_CVD_Delta.mq5, antes e depois | `556698C8F8F04EBB95EE830F6E835A67E7F43D336313CBBDD3FF2B41E69C2378` |
| Fonte 1.09.1 | `B891B6EAFF1E907A2E8AC148F5E5D9614DA35E38209736FF2A2A28F2871AA97B` |
| EX5 1.09.1 | `7EDCB89E0D77077662BA9BD250963DBBA21A6003D0D23293B039C834EA9C4934` |
| Indicador 1.09.2, Clear 6410 | `CC70E66C7740902833778E1B3223AF1C761578AB71C48E7BC534651ACC875E8A` |
| Suíte 06.2, Clear 6410 | `8E6F4F3602E650C6611988A52A9704C0340C2A169DD820A559923457B8660585` |

### Diagnóstico da linha 652 e escopo da correção

O diário da Clear contém duas ocorrências no WDOF27 M1, às 12:57:54.560 e 20:36:00.126. Em `OnTimer` ou `OnCalculate` → `CicloAbs` → `Painel`, a tela Eventos devolvia **QTD = retidos + 1** em `LinhasPainel` (cabeçalho e linhas virtuais). Nas outras quatro telas o máximo era 14. O cálculo de `visiveis` usava apenas QTD e a altura livre. Na montagem do layout, a linha 651 criava o rótulo e a 652 executava `textos_linhas[i]=""; tooltips_linhas[i]="";`. O primeiro acesso, coluna 24, falhava em **i = 14**. Ambos os caches tinham 14 posições, índices 0–13. A atualização posterior repetia o risco.

**Causa confirmada em laboratório.** Com ao menos 14 eventos retidos, Eventos aberta, espaço para 15 linhas e montagem ou mudança de layout, o laço atingia o primeiro índice inválido. No adaptador temporário da versão original foram injetados aba 2, QTD 15, 500 × 720 px e DPI 120, com impressão dos tamanhos e instrução original intacta. O MT5 6380 reproduziu exatamente `array out of range in 'WDO_Absorption.mq5' (652,24)`. O acesso interrompe a execução e pode deixar o gráfico parcialmente atualizado. A janela vazia e a mediana zero não são necessárias para a falha. Com zero **retidos** a lista teria apenas o cabeçalho. A janela sem **novos negócios** pode coexistir com centenas de retidos. O diário não preservou aba, altura ou população exata de cada ocorrência. O texto vermelho é compatível com um rótulo criado antes da interrupção, mas não se identificou seu proprietário no gráfico original.

### Auditoria de índices, estados e apresentação

| Área e funções | Limites e comportamento |
| --- | --- |
| `LayoutAbs`, `PaginarAbs`, `Painel`, `QuebrarAbs`, `PosicaoAbs` | Separação entre população, 48 itens estáticos, 256 trechos de texto e página de até 32 linhas. Espaço disponível, quantidade restante e capacidade física determinam a página. A última página encolhe. Mudanças que retiram a página voltam à primeira. O paginador rejeita posições negativas ou excedentes. Os 13 controles têm geometria independente e título medido, com navegação sequencial quando faltam colunas. Quando nem a altura mínima cabe, ficam Relatório e Minimizar ou o painel é ocultado até a restauração de espaço. |
| `OrdenarEventosAbs`, `SelecionarAbs`, `ResolverEventoAbs`, `LinhaEventoAbs`, `PedirRetidosAbs` | Redimensionamento, ordenação e cópia verificados. Lista virtual por ordem, IDs distintos dos slots. A chave codifica ID e posição em base 512 para até 500 slots. A releitura exige o mesmo ID. Falha ou registro removido não redireciona a consulta. Relatórios pedidos conservam instantâneo de até 500 chaves e contabilizam ausentes. |
| `GeometriaAbs`, `TextoPainelAbs`, `Marcadores`, `OnChartEvent`, `OnDeinit` | Prefixo versionado por instância. Texto neutro na criação, remoção das sobras quando o conteúdo encolhe, atualização dos caches e descarte restrito ao prefixo atual. O código não apaga objetos antigos de autoria incerta. Nomes de botões são validados antes da ação. Marcadores usam o mesmo tempo e preço de origem, com projeção, filtro e interseção. SELL agressor indica potencial absorção compradora e BUY agressor, vendedora. |
| `OnCalculate`, `BuffersProntos`, `BarraAbs`, `CoberturaBuffers`, `PublicarBuffers`, `ValoresAbsBarra` | Validação da série de tempo e dos 15 vetores reais no cálculo e no timer, inclusive histórico vazio ou reduzido. Provas e deslocamentos limitados a 2.000 barras. Até 500 aberturas publicadas. Revalidação do maior ID do candle. Saída curta rejeitada, ausência sem prova fica em EMPTY_VALUE. O candle é o da disponibilidade de mercado. |
| `ProcessarLote`, `Configurar`, `Concentracao`, `Persistencia` | Valida n contra o lote recebido antes de ler a posição zero. Falha de configuração deixa o motor indisponível. As quatro alocações de configuração já eram verificadas. Anéis de registros, grupos e ocorrências usam sequências lógicas e módulo 50.000. A busca usa intervalos não vazios antes de ler b−1. Níveis são relativos ao mínimo e limitados a 129 entradas. Sem melhor faixa não há preço principal. |
| `Evento`, `Apresentado`, `Slot`, `Detectar`, `CompactarAcompanhamentos`, `Reset` | Conferência de posição lógica, física e identidade visual. O fim normal do iterador é indisponível. A retenção escolhe o menor ID finalizado, fora de episódio e sem resultado pendente. Antes da substituição remove a referência de acompanhamento. Filas de 500, remoção por troca e percurso reverso. Não se amplia o bloqueio do rearme pelo prazo suplementar. |
| `HorizonteVisual`, `RevisaoPerfis`, `ComparacaoAbs`, estatísticas e relatórios | 4 horizontes × 9 estados. O primário personalizado usa o quinto espaço interno, fora da matriz pública. 6 janelas válidas, 7 perfis, 64 gerações e 128 contextos com conferência do ID após a volta. A revisão dos trajetos invalida a seleção ao amadurecer um resultado já resolvido. Não recria marcadores a cada avanço de cobertura. |
| `IndicePainel`, `FalhaIndiceAbs` | Módulo, função, estrutura, índice, quantidade, capacidade, geração, segmento, horizonte, ID e painel. Primeiro aviso imediato e repetição do mesmo tipo/contexto limitada a cinco segundos, com contador e tabela circular de 16 chaves. Erros de inicialização continuam explícitos. Sem persistência automática de negócios. |

As telas Resumo e Critérios distinguem cobertura insuficiente, interrupção da fonte, janela coberta sem negócios e possível inatividade, volume sem classificação, referência indisponível e mediana zero. A ausência de negócios não determina fechamento oficial. Sem referência positiva o volume relativo permanece N/D. Não se alteraram relógios nem premissas de formação. A fronteira estabilizada decide primeiro toque e expiração. O relógio local mede disponibilidade e duração, e o timer regula captura e atualização visual.

**Uso e populações.** Os padrões e as seis janelas da 06.1 foram mantidos integralmente. Na tela larga há cinco botões de tela e navegação de páginas nos dois sentidos. Na estreita, o título identifica a tela atual e a seta indica a próxima. Janela muda a geração. Horiz. e filtro só mudam a apresentação. Eventos e Horizontes usam os retidos selecionados entre gerações e janelas. O mesmo conjunto é avaliado nos quatro prazos. Ctr, Cont e Exp usam n = contrárias + continuações + expirações. Pendentes, indeterminados, inválidos, interrompidos e cobertura N/D usam o total selecionado. Cobertura N/D inclui qualidade comprometida de resultado ou trajeto e pode se sobrepor aos estados. A coorte comum exige prova até os quatro prazos. Estatísticas identifica os acumulados sem filtro da instância, da janela e da geração, os perfis retidos da janela e suas exclusões. Listar solicita todos os retidos. Gerações e Relatório mantêm o detalhamento. Nada disso representa probabilidade de lucro.

**Zerar.** Dois cliques em até quatro segundos. Abre geração, fixa o corte ou aguarda o mercado, encerra pendências, compromete trajetos inacabados e libera episódios. Conserva candidatos retidos, IDs, resultados originais, revisões e totais acumulados. Não limpa captura, referência histórica nem CVD. Com o painel minimizado o comando disponível restaura a interface. Na troca de janela o primário pendente encerra conforme a regra anterior e os horizontes complementares continuam com a configuração original.

**Buffers 0–14.** Compra, venda, preço, volume agressor, Delta, Delta %, volume relativo, concentração %, amplitude, estado primário, qualidade, quantidade retida, maior ID, disponibilidade em ms e cobertura. Os 15 permanecem INDICATOR_DATA, DRAW_NONE. A seleção visual não altera a exportação. Referências técnicas utilizadas incluem [ArrayResize](https://www.mql5.com/en/docs/array/arrayresize), [TextSetFont](https://www.mql5.com/en/docs/objects/textsetfont), [TextGetSize](https://www.mql5.com/en/docs/objects/textgetsize), [ObjectsDeleteAll](https://www.mql5.com/en/docs/objects/objectsdeleteall) e [CopyBuffer](https://www.mql5.com/en/docs/series/copybuffer).

### Ensaios, regressão e compilação

MetaEditor Clear **6410** e BTG **6380**, em diretórios de compilação separados. Indicador e oito suítes, **0 erros e 0 avisos** nos builds finais. Entrega dos dois binários da Clear. Execução matemática local no terminal portátil 6380, modo de cálculo matemático, com adaptadores que chamam as rotinas dos scripts. Sem conta, negociação ou simulação financeira. Execução gráfica adicional nos dois builds com barras artificiais, fora das instalações de uso.

| Suíte / recorte | Total | Aprovados | Reprovados | Não executados | Observação |
| --- | ---: | ---: | ---: | ---: | --- |
| Captura | 102 | 102 | 0 | 0 | Contagem cumulativa da 03.3 |
| Agregação | 51 | 51 | 0 | 0 | Motor protegido |
| Delta 11 pt | 16 | 16 | 0 | 0 | DPI 96 |
| Delta/CVD | 63 | 63 | 0 | 0 | Motor protegido |
| Auditoria 05.1 | 63 | 63 | 0 | 0 | DPI 96 |
| Delta 9 pt adicional | 16 | 15 | 1 | 0 | Mesmo caso histórico de 308 px em DPI 96 |
| Absorção 06 | 65 | 65 | 0 | 0 | Mesma contagem na base |
| Cargas anteriores | 17 | 17 | 0 | 0 | 4 + 4 + 4 + 5 |
| Auditoria 06.1 | 59 | 59 | 0 | 0 | Mesma contagem na base |
| Cargas 06.1 | 6 | 6 | 0 | 0 | Cinco repetidas e uma adicional |
| Estabilidade 06.2 | 72 | 72 | 0 | 0 | Inclui três rajadas, sessão, geometria e associação temporal |
| Comparação na base 1.09.1 | 46 | 46 | 0 | 0 | Subconjunto comum da nova suíte |
| Saturação forçada | 2 | 2 | 0 | 0 | Fronteira de admissão e RESET |
| Gráfico 6380 | 30 | 30 | 0 | 0 | 26 verificações compartilhadas e 4 de interação/objetos |
| Gráfico 6410 | 30 | 30 | 0 | 0 | Repetição com os EX5 da Clear |
| Externo, 15 índices × 3 aberturas × 2 builds | 90 | 90 | 0 | 0 | Três posições e uma parcial coincidente por índice, sem candidatos |
| Histórico específico de CVD em DPI 120 | 9 | 0 | 0 | 9 | Nove reprovações anteriores continuam abertas |
| Pregão da 1.09.2 por contrato e corretora | 4 | 0 | 0 | 4 | WDO e DOL da Clear e do BTG |

A rodada de 9 pt confirmou o caso antigo da 05.1, preço com 45 px e Delta −75,00 presente na célula da tabela normal. O teste exigia o texto da tabela compacta. Reproduzido com instrumentação isolada, sem alterar a expectativa. As nove reprovações antigas de layout do CVD em DPI 120 são distintas. A geometria simulada da absorção cobriu 96, 120 e 144 DPI, corpos 9 a 12, larguras 280 a 1.200, alturas 80 a 1.600 e modos normal/minimizado. Não equivale a executar a interface em todos esses monitores.

Na primeira versão do novo teste H, o gerador inseria uma observação em +5 s após um toque em até +16 s. As duas versões rejeitaram a sequência. O próximo lote passou a +17 e +19 s, sem reduzir a expectativa de 12 candidatos e com verificação adicional de zero perdas. Comparação exata, excluindo tempos locais de execução, **13/13 linhas** da sequência 06.1 e **64/64 linhas** da nova (12 formações, 48 horizontes e 4 linhas de contagens). IDs, tempos, preços, lados, faixas, métricas, deduplicação e revisões conferem nos campos registrados. A versão original produziu a mesma população. Não houve diferença funcional inexplicada.

A retenção normal chegou a 1.100 admissões, 500 retidos e 600 descartados, sem recusa e sem revisar o substituto por engano. Com um slot inteiramente protegido houve recusa. Para forçar 500 pendentes simultâneos, o ensaio interno expôs `Detectar` apenas em uma cópia de laboratório e injetou formações em faixas distintas, sem relaxar filtros de produção. A 501ª foi recusada uma vez, sem remover nenhuma das 500. O RESET encerrou as 500 e preservou os registros. A injeção testa admissão e não representa frequência de formações em mercado.

**Leitura externa.** A tentativa antiga em IBOV só registrava o carregamento. O diário daquela execução é insuficiente para identificar a causa única. No laboratório foi necessário disponibilizar o cadastro do símbolo ao terminal. Com o mesmo EX5 da 1.09.1 recompilado no 6380 e símbolo fictício com tick 0,5, a passagem de argumentos da suíte antiga sem os quatro títulos de `input group` levou a configuração inválida e 0/15. Com os títulos, 15/15. A nova suíte imprime início, handle, erros e barras calculadas antes de copiar. O ensaio de tick size nulo também recusou a inicialização. Na 1.09.2, com 240 barras artificiais em OF062.GRADE, `BarsCalculated` retornou 240, 48 e 240 em M1, M5 e nova abertura M1. Cada `CopyBuffer` leu três barras e uma posição parcial. A barra anterior devolveu EMPTY_VALUE nos 15 índices. O primeiro lançamento do 6410 sem o catálogo personalizado não iniciou o script. A cópia portátil foi encerrada e o ensaio repetido com o catálogo. Nenhum dado de pregão foi gravado pela aplicação. Os casos com eventos e dois lados no mesmo candle passaram em memória. A exportação com eventos reais continua pendente.

**Objetos e navegação.** Os testes no gráfico usaram 500 candidatos sintéticos em memória, 30 alternâncias de tela, comandos enviados ao manipulador, minimização, restauração, troca de janela, RESET em duas etapas e um objeto de controle com nome independente. Nos dois builds finais o gráfico passou de 0 a 528 objetos, incluindo o controle, e terminou em 0. O controle permaneceu intacto até a remoção pelo próprio teste. A inspeção das cinco capturas da execução individual a DPI 96 não mostrou rótulos sobre Zerar ou cortes nas linhas exibidas. O ensaio de zoom e rolagem no 6380 conservou 528 objetos nas escalas 2 e 3. Os preços simulados dos marcadores estavam fora do intervalo visível desse gráfico. A interseção foi testada por coordenadas em memória. A validação de glifos, estados e tooltips com negócios visíveis ainda é necessária.

O primeiro teste com duas instâncias identificou que prefixos independentes ainda deixavam os fundos no mesmo canto. `DividirGraficoAbs` distribui os painéis desta versão por ordem de nome e tamanho disponível. `SobPainelAbs` considera os retângulos vizinhos ao projetar o marcador. Só se consultam nome e dimensões gráficas, sem compartilhar estado de fluxo. Há nova consulta a cada 500 ms ou ao mudar o gráfico. Na repetição na Clear, duas instâncias sem negócios de 10 s e 15 s ficaram em x=6 e x=989, largura 586 cada, sem interseção. O teste de remoção real registrou 54 → 27 → 0 objetos. Pode haver transição até a próxima consulta ao anexar ou retirar uma instância.

O resumo de encerramento do terminal matemático 6380 voltou a mostrar a mensagem genérica “some error after pass finished” já presente na execução anterior. A razão desse aviso de encerramento permanece indeterminada. A contagem acima usa as asserções do agente, o resultado 72 de OnTester, o registro de conclusão matemática e a finalização do diário do testador. Os únicos erros críticos do agente nesta rodada foram os do adaptador intencional da linha 652.

### Desempenho e memória

**Pregão.** Em 18/12 a 1.09 registrou 222 candidatos (96 compradores e 126 vendedores), com 32 respostas, 18 continuações e 172 expirações em 5 s entre janelas e gerações. Essa amostra descreve comportamento do preço. Na 1.09.1, os recortes de 21/12 incluíram segmento 2, 100% classificados, zero perdas e zero evidências indisponíveis informadas, com 24 e depois 34 retidos. A referência fornecida de 28.408 ciclos tem P50 ≤ 0,100 ms. A estimativa de 44,18 MiB compreende 17.280.256 B de captura, 26.989.144 B de motor/agregação e 2.053.320 B de buffers.

| Medição real, ms | 1.09 | 1.09.1 | 1.09.2 |
| --- | --- | --- | --- |
| Ciclo, média / P95 / P99 / pico | 0,219 / ≤1 / ≤5 / 22,955 | 0,345 / ≤1 / ≤10 / 29,169 | Pendente |
| Objetos e painel, média / P95 / pico | N/D | 1,156 / ≤10 / 29,087 | Pendente |
| Painel, média / P95 / pico | 0,701 / N/D / 22,904 | 0,553 / ≤5 / 25,092 | Pendente |
| Marcadores, média / P95 / pico | N/D | 0,603 / ≤5 / 21,559 | Pendente |
| Solicitação de redesenho, média / P95 / pico | N/D | 0,012 / ≤0,100 / 1,348 | Pendente |
| Memória estimada | 37,08 MiB | 44,18 MiB | Depende do histórico e dos buffers do gráfico |

**Cargas herdadas.** Totais em ms da primeira execução da bateria de cinco. A coluna 1.09 é histórica da 06.1. As outras duas foram executadas agora no mesmo MT5 isolado. Os 100 mil deste cenário incluem níveis variados, reentregas, trocas de segmento e perdas injetadas que o teste exige contabilizar.

| Ensaio | 1.09 histórica | 1.09.1 | 1.09.2 |
| --- | ---: | ---: | ---: |
| 1.000 | 0,993 | 1,144 | 1,134 |
| 10.000 | 8,863 | 10,299 | 9,574 |
| 50.000 | 82,356 | 79,964 | 84,144 |
| 100.000 | 107,342 | 106,807 | 106,526 |
| 120 episódios | 12,837 | 13,425 | 14,081 |
| 160 candidatos e 8 acompanhamentos simultâneos | N/D | 9,620 | 9,094 |

**Cargas novas.** Duas execuções sequenciais no mesmo terminal, com 64 negócios por milissegundo, três níveis e lotes de até 512. Valores em ms. Total inclui geração da entrada, média e percentis medem a entrega incremental. Na sessão a unidade é um avanço simulado e nos episódios é a sequência do episódio. P50/P95/P99 são tetos do histograma. A 1.09 não executou essas novas cargas.

| Versão | Cenário | Total | Média | P50 ≤ | P95 ≤ | P99 ≤ | Pico | Máx. retidos |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 1.09.1 | 100.000 | 221,774 | 1,1191 | 2,000 | 2,000 | 2,000 | 2,064 | 1 |
| 1.09.2 | 100.000 | 223,724 | 1,1289 | 1,972 | 1,972 | 1,972 | 1,972 | 1 |
| 1.09.1 | 500.000 | 1.414,391 | 1,4344 | 2,000 | 2,000 | 2,296 | 2,296 | 1 |
| 1.09.2 | 500.000 | 1.448,300 | 1,4689 | 2,000 | 2,798 | 2,798 | 2,798 | 1 |
| 1.09.1 | 1.000.000 | 3.103,062 | 1,5737 | 2,000 | 3,332 | 3,332 | 3,332 | 1 |
| 1.09.2 | 1.000.000 | 2.845,406 | 1,4433 | 2,000 | 2,000 | 2,783 | 2,783 | 1 |
| 1.09.1 | 1.100 episódios | 124,909 | 0,1135 | 0,250 | 0,250 | 0,250 | 0,603 | 500 |
| 1.09.2 | 1.100 episódios | 145,091 | 0,1318 | 0,250 | 0,250 | 0,250 | 0,577 | 500 |
| 1.09.1 | 12 h simuladas | 401,558 | 0,0093 | 0,100 | 0,100 | 0,100 | 0,505 | 0 |
| 1.09.2 | 12 h simuladas | 407,331 | 0,0094 | 0,100 | 0,100 | 0,100 | 0,288 | 0 |

Todas as linhas registraram zero recusas e zero falhas, motor/agregação estimados em 26.989.144 B. A estimativa do motor não abrange a memória dos objetos do terminal. Sem renderização no cálculo matemático. A sessão abrangeu 43.200 avanços de um segundo, 10.800 negócios, longos períodos vazios, 12 RESETs, seis janelas, três segmentos e salto de sexta a segunda sem prova. O ensaio de episódios durou cerca de 9h10 de mercado simulado. A duração em terminal real foi de segundos.

Em rajadas de 512 por entrega, o P95 de lote excedeu a referência de 1 ms para ciclo de pregão. A carga concentra centenas de registros no mesmo processamento e as médias de ambas as versões passaram de 1 ms. O ensaio com 1 milhão durante compilação simultânea chegou a 4.228,935 ms, pico 3,087 ms. A tabela usa a repetição sem essa concorrência. Uma rodada não estabelece ganho ou regressão de latência. A medição local não inclui captura do feed nem redesenho. Ainda faltam P95 ≤ 1 ms e P99 ≤ 10 ms do ciclo real, P95 ≤ 0,100 ms de redesenho e a comparação dos picos de painel e marcadores. Não se reduziram filtros ou cobertura para obter tempos menores.

### Roteiro de instalação e validação real

1. **Inicialização.** No MT5 da Clear, abra a pasta de dados e use uma subpasta nova em `MQL5\Indicators`, por exemplo `WDO062`. Copie o EX5 da 1.09.2, atualize o Navegador e confira o título em gráfico limpo do WDO vigente M1. Para recompilar, mantenha os cinco includes de produção junto ao MQ5 e use o MetaEditor do terminal correspondente. Confira tick size, contrato, vencimento, captura 50 ms, estabilização 500 ms, 50.000 negócios, janela 10 s, retenção 500 e visual 250 ms. Preserve os demais padrões da 06.1. Observe o aquecimento de pelo menos 20 blocos válidos, inclusive antes de abrir e ao iniciar depois do expediente.
2. **Pregão.** Depois do aquecimento, mantenha a configuração fixa por pelo menos 60 minutos. Use Relatório, Listar e Gerações. Registre por corretora, símbolo, vencimento, data e segmento a fronteira, continuidade, classificação, perdas, evidências, IDs, candidatos, recusas, resultados de H5/H10/H15/H30, coorte comum, revisões, memória, percentis e picos. Não interprete ausência de cobertura como perda confirmada.
3. **Interface.** Percorra Resumo, Critérios, Eventos, Horizontes e Estatísticas. Teste páginas, última página incompleta, filtros e minimizar/restaurar. Com Todos, alterne só Horiz. e compare IDs e contagens sem confundir novos eventos com o efeito do clique. Verifique Zerar, textos longos, cliques reais, tooltips, zoom, rolagem, altura, DPI e desaparecimento de marcadores que cruzam o painel. Confira que reaparecem no preço e tempo originais. Só depois altere Janela para 15 s e observe o corte e os acompanhamentos antigos.
4. **Inatividade.** Passe pelo final da sessão com ao menos 14 retidos quando possível. Em Eventos, deixe altura para 15 ou mais linhas. Verifique também Critérios com zero negócios e mediana zero. Teste navegação e relatório até a próxima sessão, se possível. Procure erros de índice/divisão, falsos sinais, perdas sem evidência ou expiração por hora local. Observe separadamente desconexão, retomada, segmento e virada de data.
5. **Integração.** Instale o EX5 da suíte em `MQL5\Scripts`. Use `LeituraExterna062=true` e `Indicador062=WDO062\WDO_Absorption` no campo de parâmetros para o exemplo acima. Confira 15/15 em M1, M5 e M1. A leitura cria instância própria a partir da anexação. Para conferir sinais ao vivo, acompanhe um consumidor com handle mantido durante a formação e compare o candle de disponibilidade com o relatório dessa mesma instância. Confira eventos múltiplos, série curta e recarga. Reserve `ObjetosGrafico062` para gráfico isolado, pois cria marcadores sintéticos temporários. Teste duas instâncias reais, convivência com Delta/CVD, RESET independente em ambos os sentidos, troca de timeframe e remoção. Verifique que não restou objeto da instância removida.
6. **Outras fontes.** Repita a validação separadamente para WDO e DOL da Clear e WDO e DOL do BTG. Registre build e qualidade de cada feed. Em caso de incompatibilidade do EX5 da Clear com um terminal anterior, recompile os fontes no respectivo MetaEditor. Nenhuma dessas quatro amostras reais da 1.09.2 foi coletada nesta entrega.

**Encerramento.** Ficam pendentes a estabilidade prolongada no terminal com feed, os quatro recortes reais, a inspeção dos sinais externos com negócios e a avaliação visual e de latência nas condições acima. A aprovação sintética não substitui o pregão. A Etapa 07 — Score e regiões de defesa não foi iniciada.

## ETAPA 07 — IMPLEMENTAÇÃO CONCLUÍDA / VALIDAÇÃO EM PREGÃO PENDENTE

**WDO ABSORPTION SCORE & DEFENSE ZONES 1.10**

### Auditoria anterior à implementação, 23/12/2026

O inventário e os SHA-256 anteriores estão no [diário da etapa](tests/verificacao-etapa07.log). O backup-1.09.2.zip inclui os sete ZIP anteriores. Extração isolada em WDO07v110/base com verificação de nomes, tamanhos e SHA-256 de 49/49 arquivos. Dependências da absorção 1.09.2 conferidas em OrderFlow, FlowAggregation, DeltaCVD, AbsorptionAudit e AbsorptionEngine.

Na cópia portátil Clear 6410, os EX5 originais deram 102/102 na captura, 51/51 na agregação, 15/16 em Delta 9 pt, 63/63 em CVD, 63/63 na auditoria 05.1, 65/65 em absorção, 59/59 na auditoria 06.1 e 72/72 em estabilidade. Cargas distintas 4+4+4+5+6 aprovadas. Reproduzida a falha anterior do Delta −75 na tabela compacta em DPI 96. As nove falhas históricas do CVD em DPI 120 seguem abertas, sem reexecução. Os 681/682 da entrega anterior abrangem outros recortes.

Em 1.09.2, Configurar zera os acumulados do detector e reinicia a geração em 1. MontarContexto troca a cadeia quando muda conta, empresa, servidor ou contrato. Nova anexação e reinicialização podem criar outra instância com outro prefixo. RESET e alteração de janela avançam a geração e marcam corte, preservando acumulados, candidatos retidos e cursores. Os tempos do indicador têm escopo da instância. RegistrarLacuna incrementa o segmento e registra causa e intervalo em anel de 64. O cursor de negócios avança pelo lote estabilizado, até 512 registros por entrega. O de evidências avança separadamente por ProximaInclusao, limitado pelo piso e pelas 64 inclusões retidas. SaltoEvidencias soma IDs inacessíveis e registra o último intervalo. Perdas de negócios são contabilizadas por outros saltos, no lote. O motor pode rever a referência e a formação, ou apenas os horizontes.

Os recortes de 22/12 (segmento 59, 521 evidências indisponíveis e pico de 1.139,285 ms pela manhã, contra 26, zero e 32,099 ms às 18h05min30s) não demonstram o mesmo ciclo de vida. Identidades e causa da mudança N/D. As 521 evidências não quantificam negócios perdidos. A referência da tarde é WDOF27 M1 ClearInvestimentos-DEMO 6410, 42.518 válidos, 167 candidatos e 162 na coorte comum. As diferenças de perfil são hipótese de pesquisa. Nenhuma reconstrução individual ou calibração a partir desses agregados.

### Arquitetura e método

A 1.10 usa um único produtor OrderFlow por instância. O detector protegido agrega e forma os candidatos da 1.09.2. Um cursor adicional de leitura no mesmo anel observa exclusivamente os negócios publicados até o ID consumido pelo detector. Não faz consultas adicionais ao feed. A camada considera a fronteira estabilizada e, se o cursor ficar sem prova de cobertura, suspende o acompanhamento ou invalida as regiões. A identidade de auditoria inclui prefixo da instância, gráfico, início local, fonte e número do contexto. Para comparar os dois indicadores, registre esses campos separadamente. Trocar conta, fonte ou contrato descarta o contexto anterior depois de encerrá-lo. Nova inicialização também termina a retenção em memória.

- [AbsorptionScore.mqh](AbsorptionScore.mqh) contém a fórmula, revisão, seleção e estatística. O slot do Score é pareado com o slot e o ID do evento original do motor. Ali permanecem símbolo, sessão, segmento, geração, parâmetros, janela, medidas e datas de detecção. O Score retém separadamente versão, tempos de formação, disponibilidade e fronteira, componentes e quatro revisões. Disponibilidade é a marca de mercado publicada pelo motor. A detecção local tem resolução de segundos e o relógio monotônico mede intervalos. Uma revisão de trajeto sem comprometimento da formação não reduz a intensidade inicial.
- [DefenseZones.mqh](DefenseZones.mqh) contém o agrupamento, os estados e a coordenação com o anel. A busca de rompimento usa gatilhos extremos das faixas abertas. Os prazos ficam indexados pelo próximo vencimento. A associação e a revisão reavaliam conflitos quando necessário. A detecção, deduplicação, rearmamento e os quatro horizontes pertencem integralmente ao motor anterior.
- [WDO_AbsorptionScore.mq5](WDO_AbsorptionScore.mq5) deriva a interface e a projeção legada do fonte 1.09.2 e consome os módulos acima. Os padrões da captura e do detector permanecem em 50 ms, estabilização 500 ms, anel de 50.000, janela de 10 s selecionável entre 3/5/10/15/30/60, referência 20 a 60 blocos, relativo 3×, dominância 70%, concentração 60%, agressão 100, 10 negócios, três horários, amplitude 2 e progresso 1 tick, classificação 95%, faixa de um a três níveis, resposta e continuação de 2 ticks, retenção de 500 e atualização visual 250 ms. O acompanhamento primário padrão é H5, além das leituras independentes H5/H10/H15/H30.

**Intensidade experimental 1.10.** Seja L(x) o valor limitado a [0,1]. D e C chegam em pontos percentuais. As âncoras permanecem fixas ao mudar filtros do detector.

| Componente | Pontos |
| --- | --- |
| Volume relativo R original | 30 × L(ln(R/3) / ln(10/3)) |
| Foco | 12,5 × [L((D−70)/30) + L((C−60)/40)] |
| Contenção | 12 × L(1−A/2) + 18 × L(1−P máximo) |
| Persistência | 15 × L((H−3)/9), com H horários agressores distintos na faixa |

A soma é limitada a [0,100]. O progresso agressor do motor já é não negativo. As classes começam em 0, 20, 40, 60 e 80, respectivamente muito baixa, baixa, moderada, alta e muito alta. A=(3,70,60,2,1,3) deu 0 válido. B=(10,100,100,0,0,12) deu 100. Com R=√30, D=85, C=80, A=1, P=0, H=6, foram 15 + 12,5 + 24 + 5 = 56,5. Com P entre 0 e 1 deu 38,5. Dados ausentes, não finitos ou inconsistentes produziram N/D com motivo. O perfil em bloco, a distribuição e os desfechos posteriores não conferem pontos. A intensidade descreve a formação, sem estimar retorno financeiro ou identificar participantes.

### Regiões de potencial defesa

O primeiro evento válido, inclusive Score zero, inicia uma região própria na faixa real, na disponibilidade de mercado. SELL agressor sugere defesa compradora e BUY agressor, vendedora. As distâncias usam índices da grade do contrato. A largura é a diferença dos extremos. Com tick 0,5, 5660,0–5661,5 tem 3 ticks e 4 níveis. Parâmetros experimentais alteráveis na inicialização.

| Controle | Padrão e regra |
| --- | --- |
| DistanciaTicks / LarguraTicks | 1 / 3. A união não pode exceder a largura. Limite configurável de 16 ticks, com até 17 geometrias por região. |
| SemReforcoSeg / IdadeMaximaSeg | 120 / 300. Vale o primeiro prazo atingido com cobertura. A mesma marca já não admite reforço. |
| EpisodiosMinimos / RompimentoTicks | 2 / 2. O primeiro episódio conta na média. |
| ScoreCriacao | 0. Se alterado, restringe só a criação regional. A população original do detector é preservada. |
| RetencaoRegioes | 500. Reutiliza o menor horário de encerramento e depois o menor ID. Se todos estiverem abertos, inclusive suspensos, recusa e conta. |
| Desenho | Até 40 regiões e 100 faixas por padrão, ambos ajustáveis de 1 a 500. Até 500 marcadores, limitados pela retenção. |

Uma associação exige o mesmo contexto, símbolo, lado, sessão, segmento e geração. A preferência é menor distância, mais níveis em comum, criação mais recente e menor ID. Cada candidato entra no máximo uma vez em ordem crescente de publicação do motor. Primeiro episódio é a base. Para reforçar, exigem-se novo episódio próprio, ausência de relação declarada, janela (de, até] posterior sem sobreposição e intervalo de IDs estritamente posterior ao máximo já visto. Prova incompleta impede novo crédito independente. Associação dependente admite expansão compatível sem renovar prazo, somar volume ou aumentar a média. O volume é a soma da agressão das janelas independentes dentro daquela região. Não somar entre regiões. A API não fornece uma lista exata de todos os negócios compartilhados.

Inicial passa a reforçada ao atingir o mínimo. Suspensa indica acompanhamento sem cobertura suficiente e só admite retomada explícita com cobertura. Negócio válido estabilizado em ou além do piso menos dois ticks na compra, ou teto mais dois na venda, rompe a região. Guarda o primeiro toque, ID, preço, limite, distância, estado anterior e momento de disponibilização. Cada expansão usa sua própria data. Se um toque anterior só se estabiliza depois de um reforço, a força fica comprometida. O prazo estabilizado pode expirar a região. Fim de sessão, geração ou RESET encerram. Lacuna de segmento, perda ou dependência comprometida invalidam por qualidade. Inclusões tardias também verificam conservadoramente o intervalo entre o início da referência e o fim da região, inclusive quando o candidato já saiu da retenção. Essa aproximação pode invalidar mais regiões que o estritamente necessário. Regiões encerradas mantêm o desfecho e a revisão separada. Nenhuma reativação automática após invalidação. Interseções de lados opostos exibem conflito, sem compensar os Scores.

### Interface, consulta e buffers

Há acesso direto às sete telas quando há espaço para quatro colunas. Em área estreita a navegação é sequencial, com modo mínimo em altura insuficiente. Use **+ Filtros** para alterar Score visual em passos de 20, marcas, faixas, reforçadas, iniciais, encerradas, números e detalhes. O filtro de lado e o horizonte permanecem na barra principal. Esses cliques não alteram a captura. Alterar parâmetros pela janela de propriedades do MT5 reinicializa a instância. **Janela** cria geração e **Zerar** exige segundo clique. **Listar** em Eventos e Regiões usa IDs verificados. **Gerações** fica em Estatísticas. **Relatório** nas outras telas apresenta o estado e inicia a emissão parcelada das estatísticas. O indicador usa prefixo próprio e libera objetos e timer. Regiões de um preço usam linha horizontal delimitada. Outras usam retângulos sem preenchimento. As faixas começam no segundo inteiro seguinte quando há fração e terminam no segundo completo já observado. Trechos subsegundo podem não aparecer. A cor representa o estado atual, sem reconstruir um histórico visual de todos os estados.

No relatório, os totais do detector são acumulados por contexto. As distribuições de Score e a coorte comum são fotografias dos retidos agrupadas por geração, janela, faixa, lado, perfil, qualidade, estado primário, região e independência. Perfis se sobrepõem. O código de região 0 no agrupamento significa sem associação. As letras P/R/C/E/?/Inv/Int representam pendente, contrária, continuação, expiração, indeterminado, invalidado e interrompido. As frações usam R/n, R/(R+C) e cobertura válida/n. A coorte comum exige Score válido e quatro trajetos completos com qualidade observada. A primeira razão de exclusão é Score, depois qualidade e finalmente prazo. O alerta com menos de 30 na coorte é descritivo. Não somar relatórios sucessivos.

Todos os índices são buffers double INDICATOR_DATA com DRAW_NONE. Ausência é EMPTY_VALUE. C e V designam lados passivos inferidos. Os índices 0 a 14 mantêm a regra anterior por candle de disponibilidade, com as revisões atuais do evento retido. Preços são cotação, volumes em unidades negociadas, percentuais em pontos percentuais e IDs são locais ao contexto.

| Índice | Contrato |
| --- | --- |
| 0, 1 | Presença C, V igual a 1. Zero só com cobertura integral demonstrada. |
| 2–8 | Preço principal, volume agressor, Delta, Delta %, relativo em múltiplos, concentração %, amplitude em ticks do maior ID. |
| 9 | Estado primário 0 inativo, 1 candidato, 2 em observação, 3 contrária, 4 continuação, 5 indeterminado, 6 sem desfecho, 7 invalidado, 8 encerrado. |
| 10 | Qualidade 0 N/D, 1 observada, 2 interrompida, 3 tardia, 4 evidência indisponível. |
| 11–14 | Quantidade retida, maior ID, disponibilidade de mercado em ms desde a época do terminal, cobertura comprovada igual a 1. |
| 15, 16 | Score inicial C, V em pontos 0–100. Zero válido. Falta de cálculo devolve EMPTY_VALUE. |
| 17, 18 | IDs dos candidatos selecionados C, V. |
| 19, 20 | Qualidade C, V. 0 indisponível, 1 válida, 2 comprometida, 3 invalidada. |
| 21–25 | Piso, teto, média válida dos independentes em pontos, ID e estado da região C. |
| 26–30 | Mesma sequência para V. Estados 1 inicial, 2 reforçada, 3 suspensa, 4 rompida, 5 invalidada por qualidade, 6 expirada, 7 encerrada. |

Os índices 15–30 publicam somente no candle corrente. Por lado vence o maior Score válido, depois a primeira disponibilidade e o menor ID. Sem válido, mostra o primeiro registro auditável com sua qualidade. Revisões no candle atual refazem a seleção. Para região, prevalece a mudança mais recente na ordem de processamento entre abertas ou encerradas/revisadas no candle. Média suspensa ou comprometida fica vazia. Uma barra pode omitir outras mudanças intrabar. Os candles fechados dos novos índices não são corrigidos com dados posteriores. Recarregar o histórico limpa as fotografias, sem reconstrução retroativa. A projeção é limitada a 2.000 candles. Referências técnicas consultadas em [SetIndexBuffer](https://www.mql5.com/en/docs/customind/setindexbuffer), [CopyBuffer](https://www.mql5.com/en/docs/series/copybuffer) e [ObjectCreate](https://www.mql5.com/en/docs/objects/objectcreate).

### Integridade e ensaios

O único arquivo anterior modificado foi PROGRESSO.md. Os outros 48 arquivos da extração continuam idênticos. A tabela traz o SHA-256 comum antes e depois.

| Protegido | SHA-256 |
| --- | --- |
| AbsorptionEngine.mqh | `98B72EAE36E9181793F7BE5B866C0355D8D4E4F58357E36B5B346BE9CC9DAE3C` |
| DeltaCVD.mqh | `15170E8006064D249D27DC78019A5E5C4DCBC3A7029CB833A1162C76077843D5` |
| FlowAggregation.mqh | `42D8C14E92938A2B7B5E2F47F9B64C2B532DF26614AB27F6310FC9B1AA0F8CA8` |
| OrderFlow.mqh | `75BE6B8EC9917E1484CCF46B55D3E7DC1D69F26C06CECA220AB48544E7F42981` |
| WDO_Absorption.ex5 | `CC70E66C7740902833778E1B3223AF1C761578AB71C48E7BC534651ACC875E8A` |
| WDO_Absorption.mq5 | `C974BF68C0F81F61A7AC226A76CA506B5F247E9D0D9B289BFB0378D9C4AEE863` |
| WDO_CVD_Delta.mq5 | `556698C8F8F04EBB95EE830F6E835A67E7F43D336313CBBDD3FF2B41E69C2378` |
| WDO_Diagnostico.mq5 | `1E473B5642205476F76576687A00534E01CB8EBFEE464AF183077E70C5F98132` |

**Compilação e entrega.** Os três programas finais compilaram em cópias isoladas dos MetaEditors Clear 5.0.0.6410 e Banco BTG Pactual 5.0.0.6380. Seis compilações com zero erros e zero avisos. Os EX5 entregues [indicador](WDO_AbsorptionScore.ex5), [Score](tests/AbsorptionScoreTestes.ex5) e [regiões](tests/DefenseZonesTestes.ex5) são da Clear 6410. Os testes BTG usaram as compilações próprias 6380. Para o terminal anterior, prefira recompilar os fontes no editor correspondente. Não foi verificada a execução cruzada do EX5 6410 no 6380. Nenhum arquivo instalado foi substituído. [Backup 1.09.2](backup-1.09.2.zip) com SHA-256 3382C6AE98DE663B05E4FAC6E365D060C1BB1CA649474B5507702E564BFF2A74.

| Verificação final | Clear 6410 | BTG 6380 |
| --- | --- | --- |
| [Intensidade e revisão](tests/AbsorptionScoreTestes.mq5) | 33/33 | 33/33 |
| [Defesas, integração, cargas, interface e buffers](tests/DefenseZonesTestes.mq5) | 84/84 | 84/84 |
| Linhas idênticas à base 1.09.2 da Clear | 64/64 | 64/64 |
| Leituras externas incluídas na suíte, três aberturas × 31 | 93/93 | 93/93 |

As 64 linhas incluem 12 formações, 48 horizontes e 4 somas com contagens de bloqueios e revisões. O comparador removeu o prefixo do diário e preservou a ordem. Zero perdas na sequência e nenhuma diferença inexplicada nos campos comparados. No ensaio completo com CFonteAbsTeste, 33 negócios produziram uma formação. O 34º permaneceu provisório, depois rompeu a região estabilizado. Uma inclusão tardia na formação invalidou a qualidade e conservou a intensidade e o toque. As verificações de saturação forçaram 500 regiões abertas, uma recusa e reutilização segura de um lugar invalidado. Mil associações sobrepostas na mesma faixa contabilizaram um episódio e um volume. A suíte utiliza os adaptadores determinísticos das Etapas 06, 06.1 e 06.2 e inclui o indicador em modo de teste para exercitar funções reais da interface.

**Interface.** Testes geométricos em memória para 96, 120 e 144 DPI e fontes de 9 a 12 pt. Execuções finais em gráfico sintético a 120 DPI. Também houve execuções intermediárias a 96 DPI. Sete capturas geradas sob demanda no laboratório Clear por um adaptador com CAPTURA07. [Resumo](tests/telas-etapa07/Score07-0.png), [Score](tests/telas-etapa07/Score07-1.png), [Eventos](tests/telas-etapa07/Score07-2.png), [Regiões](tests/telas-etapa07/Score07-3.png), [Horizontes](tests/telas-etapa07/Score07-4.png), [Estatísticas](tests/telas-etapa07/Score07-5.png) e [Diagnóstico](tests/telas-etapa07/Score07-6.png). Os dados injetados no painel e as barras do gráfico fictício são conjuntos independentes. As marcas de 5780,5 ficam fora da escala dessas barras. O ensaio de objetos verificou contagem e limpeza. A inspeção das faixas sobre candles em preços visíveis segue pendente. O primeiro ensaio exibiu um rótulo cortado. A captura final mostra “Muito alta” integralmente.

**Buffers.** Em OF062.GRADE, iCustom obteve handles válidos, BarsCalculated indicou 240/48/240 barras em M1/M5/M1 e CopyBuffer leu três posições e uma parcial correspondente por índice. Sem candidatos no handle externo, a posição anterior era EMPTY_VALUE. Com os dois lados presentes, a projeção foi verificada em memória, incluindo o candle anterior intacto. O [diário](tests/verificacao-etapa07.log) registra o inventário, a linha de base, as ocorrências intermediárias de compilação corrigidas, as asserções, os hashes e os resultados finais.

### Desempenho e limites

Valores em ms. P50/P95/P99 são tetos do histograma. Totais incluem geração sintética. As rajadas têm 64 negócios por ms em lotes de até 512. As cargas usam o adaptador de lotes publicados e consomem a camada adicional em memória, sem custo da consulta ao feed. O ensaio de 1.100 episódios mede sequências fechadas com reentregas. A sessão avança 43.200 segundos com 10.800 negócios, inatividade, três segmentos, 12 RESETs e seis janelas. O teste visual mede interações forçadas com redesenho e contagem síncrona de objetos. Não é o ciclo normal do timer. Cada linha é uma rodada local.

| Ambiente e carga | Total | Média | P50 ≤ | P95 ≤ | P99 ≤ | Pico | Máx. regiões / objetos |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Clear 1.09.2 100 mil | 237,126 | 1,1962 | 2,000 | 2,540 | 2,540 | 2,540 | — |
| Clear 1.09.2 500 mil | 1.385,701 | 1,4053 | 2,000 | 2,000 | 2,000 | 2,248 | — |
| Clear 1.09.2 1 milhão | 2.874,547 | 1,4579 | 2,000 | 2,000 | 5,000 | 5,360 | — |
| Clear 1.10 100 mil | 162,118 | 0,8179 | 1,000 | 1,766 | 1,766 | 1,766 | 1 / 0 |
| Clear 1.10 500 mil | 986,057 | 1,0004 | 1,998 | 1,998 | 1,998 | 1,998 | 1 / 0 |
| Clear 1.10 1 milhão | 2.032,887 | 1,0315 | 1,846 | 1,846 | 1,846 | 1,846 | 1 / 0 |
| Clear 1.10 1.100 episódios | 151,196 | 0,1374 | 0,250 | 0,250 | 0,250 | 0,718 | 366 / 0 |
| Clear 1.10 12 h simuladas | 295,180 | 0,0068 | 0,068 | 0,068 | 0,068 | 0,068 | 0 / 0 |
| Clear 1.10 35 interações | 261,301 | 7,4656 | 10,000 | 18,181 | 18,181 | 18,181 | 101 / 526 |
| BTG 1.10 100 mil | 154,988 | 0,7820 | 1,000 | 1,180 | 1,180 | 1,180 | 1 / 0 |
| BTG 1.10 500 mil | 966,395 | 0,9804 | 1,914 | 1,914 | 1,914 | 1,914 | 1 / 0 |
| BTG 1.10 1 milhão | 1.974,358 | 1,0017 | 2,000 | 2,000 | 2,000 | 2,038 | 1 / 0 |
| BTG 1.10 1.100 episódios | 150,161 | 0,1365 | 0,250 | 0,250 | 0,250 | 0,355 | 366 / 0 |
| BTG 1.10 12 h simuladas | 279,723 | 0,0065 | 0,100 | 0,100 | 0,100 | 0,205 | 0 / 0 |
| BTG 1.10 35 interações | 275,866 | 7,8815 | 10,000 | 21,034 | 21,034 | 21,034 | 101 / 526 |

Sem recusas nas cargas cronometradas. Na linha de base local, 1.100 episódios levaram 140,352 ms e 12 h simuladas 447,154 ms. A diferença entre execuções não demonstra ganho estável de velocidade. Os tetos P95 de lote nas rajadas ultrapassaram 1 ms. O teste de interação ultrapassou também 10 ms em P99. A referência real 1.09.2 de 22/12 foi ciclo médio 0,230 ms, P95 ≤ 1, P99 ≤ 5 e pico 32,099 ms. A 1.10 mede ainda Score, associação, atualização, invalidação, estatísticas e desenho regional. Conta ciclos acima de 50 e 500 ms com mensagens limitadas por gravidade a uma por 30 s. As metas reais de P95 ≤ 1 ms e P99 ≤ 10 ms continuam sem verificação.

A estimativa em memória do motor com a camada passou de 26.989.144 para 27.589.992 bytes. A fotografia de estatísticas com 500 retidos elevou a parcela adicional para 2.712.848 bytes enquanto a fila existia. Sua montagem levou 1,044 ms na Clear e 1,145 ms no BTG. Usando 17.280.256 bytes de captura e 17.111 barras apenas para dimensionamento, 31 buffers × 8 bytes por barra resultam em cerca de 46,84 MiB combinados ou 48,85 MiB com a fila. A referência real anterior de 44,28 MiB depende do histórico. Essas contas não medem o processo completo, strings dinâmicas, gráficos ou caches do terminal.

### Roteiro pendente e encerramento

1. Usar uma subpasta separada em MQL5/Indicators. Para recompilação, manter junto ao indicador os dois novos includes e as cinco dependências da 1.09.2. Registrar build, demo ou real, contrato, vencimento, grade, sessão, parâmetros e horários. Manter gráficos distintos para 1.09.2 e 1.10 com o mesmo contrato. Comparar somente cobertura, geração e período comuns. A instância anterior pode exigir identificação manual pelo gráfico e início local.
2. Depois do aquecimento, observar por ao menos 60 minutos. Conferir componentes, zero, N/D, perfis, H5/H10/H15/H30, qualidade e preservação da formação após revisões. Registrar casos reais de ambos os lados, relacionados, reforço, conflito, primeiro toque, suspensão, expiração e invalidação. Acompanhar o fechamento e a sessão seguinte se possível.
3. Testar as sete telas, páginas incompletas, filtros, zoom, troca de timeframe, minimização, redimensionamento, uso simultâneo e remoção em DPI 96/120/144. Conferir limites gráficos e as datas das transições no relatório. Registrar picos, fila e memória sem alterar parâmetros durante a amostra principal. Avaliar RESET, desconexão e retomada em recortes separados.
4. Repetir independentemente para WDO Clear, DOL Clear, WDO BTG e DOL BTG. Manter um handle externo durante formações reais e conferir iCustom, BarsCalculated e CopyBuffer pelo relatório da própria instância. Para repetir o ensaio sintético, usar os scripts em MQL5/Scripts e o indicador em MQL5/Indicators na raiz, em gráfico M1 isolado com histórico suficiente. A suíte gráfica cria objetos temporários e exige o indicador disponível.
5. Nenhuma das quatro validações reais da 1.10 foi executada. Continuam abertas as ocorrências históricas de layout do Delta e CVD. A Etapa 08 — Order Book Engine aguarda autorização.
