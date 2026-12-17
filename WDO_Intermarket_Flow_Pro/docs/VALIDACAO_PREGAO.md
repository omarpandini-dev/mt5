# Roteiro de validação em pregão

1. Confirme nos dois terminais a instalação, o build, o servidor, o modo da conta e o estado da conexão. Anote o horário escolhido com fuso.
2. Execute o inventário na Clear e no BTG. Compare instrumentos, bolsa, tipo, modo de cálculo, estado de negociação, vencimentos e propriedades ausentes.
3. Escolha WDO, DI1 com vencimentos representativos e complementares disponíveis. Registre nomes exatos e as equivalências sustentadas pelos metadados. Valide a unidade de cotação por símbolo e servidor.
4. Execute o histórico em cada terminal com janelas e limites comparáveis. Compare intervalo solicitado, prefixo consultado, intervalo recebido e status de sincronização. Examine ALL, INFO e TRADE sem somar as três consultas.
5. Inicie o monitor em cada terminal no mesmo intervalo de pregão. Prefira 15 minutos a 250 ms com os mesmos limites e o registro bruto desativado na primeira rodada.
6. Compare atividade observada e recuperada. Observe cobertura dos flags, volumes, conflitos de lado, idades aparentes, lacunas e uso do orçamento.
7. Verifique no book as cinco evidências, inscrição, consulta, níveis válidos, eventos e alterações. Confira no fim a liberação das inscrições próprias.
8. Importe cada execução finalizada para reports. Vincule cada observação ao identificador da execução e ao servidor informado no manifesto.
9. Registre se o horário e a amostra são representativos. Se houver mercado fechado, feriado, baixa liquidez, limite de consulta ou falha de sincronização, repita quando houver evidência suficiente.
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

