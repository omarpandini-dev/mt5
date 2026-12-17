# Changelog

## 0.01.2 – Etapa 01.2

- Inventário com confirmação de DI1 por código e metadados, auditoria de candidatos e falsos positivos e identificação de séries contínuas.
- Curva restrita a futuros DI1 confirmados com mês identificado. Expiração bruta do servidor, último dia de negociação e vencimento financeiro passam a ter campos próprios.
- Validação de datas e calendário explícito com fonte. Dias corridos e horizonte financeiro dependem de uma data oficial de vencimento.
- Unidade provável de DI1 com evidência do snapshot, confirmação manual por símbolo ou por corretora, servidor e família e escala em bps apenas com evidência declarada.
- Diagnóstico de seleção, sincronização, último tick e grades de sessão ambíguas. Esquema 0.01.2 com importação também dos pacotes 0.01 e 0.01.1.
- Presets de dezembro de 2026 e 54 verificações MQL5 adicionais, com preservação das 168 anteriores.

## 0.01.1 – Etapa 01

- Compactação do caminho de exportação para uma pasta estável por par corretora e servidor e uma pasta reservada por execução.
- Validação centralizada de componentes, escopo e comprimento relativo e absoluto. A aba Experts identifica o programa, arquivo, destino e erro.
- Publicação do manifesto final após a gravação dos relatórios. Falhas de exportação são registradas e ficam fora da importação.
- Esquema 0.01.1 com `program_version`, caminhos compactos e os cabeçalhos CSV existentes. Importação também compatível com pacotes 0.01.
- Regressões de caminhos, colisões, manifesto, CSV UTF-8 e importador. Compilação com recibos por versão e implantação com backup e SHA-256.

## 0.01 – Etapa 01

- Dois scripts de diagnóstico, um EA de monitoramento e uma suíte determinística independente.
- Descoberta multissímbolos, inventário, metadados e classificação indicativa de instrumentos e famílias.
- Vencimentos DI1, horizontes em dias corridos, unidades declaradas por símbolo e conversão protegida de pontos-base.
- Consultas limitadas por modo e janela, preservação dos ticks retornados, estatísticas de intervalos e flags.
- Diagnóstico de book com inscrições próprias e amostras limitadas de snapshots.
- Monitoramento por timer, recuperação incremental, métricas de relógios e classificação por capacidade.
- Relatórios UTF-8 por corretora, servidor e execução, com manifesto e registros de ocorrências.
- Procedimentos PowerShell para compilação, implantação por build e importação de relatórios.
- Roteiro de comparação em pregão e critérios para aprovação da etapa.

