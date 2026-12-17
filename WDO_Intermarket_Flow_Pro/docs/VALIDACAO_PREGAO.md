# Roteiro de validação em pregão

1. Confirme nos dois terminais a versão do diagnóstico, o build, o servidor, o modo da conta e o estado da conexão. Desative a negociação algorítmica e anote o horário escolhido com fuso.
2. Execute o inventário na Clear e no BTG. Compare os estados de identidade, bolsa, caminho, modo de cálculo, seleção, sincronização e propriedades ausentes. Para a curva DI1, confira o código, a expiração do servidor e o calendário oficial usado para cada mês.
3. Escolha WDO, DI1 com vencimentos representativos e complementares disponíveis. Registre nomes exatos e as equivalências sustentadas pelos metadados. Use os presets de dezembro de 2026 quando corresponderem aos catálogos. Registre a fonte de confirmação da unidade por símbolo ou por corretora, servidor e família.
4. Execute o histórico em cada terminal com janelas e limites comparáveis. Compare intervalo solicitado, prefixo consultado, intervalo recebido e status de sincronização. Examine ALL, INFO e TRADE sem somar as três consultas.
5. Inicie o monitor em cada terminal no mesmo intervalo de pregão. Prefira 15 minutos a 250 ms com os mesmos limites e o registro bruto desativado na primeira rodada.
6. Compare atividade observada e recuperada. Observe cobertura dos flags, volumes, conflitos de lado, idades aparentes, lacunas e uso do orçamento.
7. Verifique no book as cinco evidências, inscrição, consulta, níveis válidos, eventos e alterações. Confira no fim a liberação das inscrições próprias.
8. Importe cada execução finalizada para reports. Vincule cada observação ao identificador da execução e ao servidor informado no manifesto.
9. Registre se o horário e a amostra são representativos. Verifique a grade informada pelo servidor com o calendário oficial, especialmente se o DI1 aparecer com sessão de 24 horas. Trate o snapshot inicial como observação pontual. Se houver mercado fechado, feriado, baixa liquidez, limite de consulta ou falha de sincronização, repita quando houver evidência suficiente.
10. Registre a aprovação final da Etapa 01 somente depois de revisar os relatórios reais dos dois feeds.

## Registro de evidência

| Item | Clear | BTG |
|---|---|---|
| Servidor, ambiente e build | | |
| Horário e fuso observado | | |
| IDs das execuções | | |
| WDO e DI1 efetivamente consultados | | |
| Unidade e fonte de confirmação dos DI1 | | |
| Capacidade de cotação, negociação, book e tempo | | |
| Limitações ou divergências | | |

O estado inicial é **validação em pregão pendente**.

