#property version "1.071"
#property description "Regressão do Delta no diagnóstico com dados sintéticos em memória."

#define OnStart ExecutarSuiteAgregacao
#include "FlowAggregationTestes.mq5"
#undef OnStart
#define OnInit IniciarDiagnostico
#define OnDeinit EncerrarDiagnostico
#define OnTimer AtualizarDiagnostico
#define OnCalculate CalcularDiagnostico
#define OnChartEvent EventoDiagnostico
#include "..\WDO_Diagnostico.mq5"
#undef OnInit
#undef OnDeinit
#undef OnTimer
#undef OnCalculate
#undef OnChartEvent

int delta_testes,delta_aprovados;

void ChecarDelta(string caso,bool ok)
  {
   delta_testes++;
   if(ok) delta_aprovados++;
   PrintFormat("OF04.1 %02d %s | %s",delta_testes,ok ? "OK" : "FALHOU",caso);
  }

void FotografarDelta(CFixtureFA &x,long fim)
  {
   simbolo=x.p.nome; tick_size=x.p.grade; digitos=3; janela_agressao=3;
   ConfigurarAgressao();
   agregacao.Configurar(config_agregacao,x.p);
   x.c.estabilizado_ate=fim;
   x.c.confirmado_ate=fim;
   int quantidade=ArraySize(x.entrada);
   agregacao.ProcessarLote(x.entrada,quantidade,x.c,true,x.lacuna,x.calendario,1000,quantidade);
  }

bool LinhaDeltaContem(string trecho)
  {
   for(int i=0;i<linha;i++)
      if(StringFind(itens[i].texto,trecho)>=0) return true;
   return false;
  }

void DesenharDelta(int largura)
  {
   painel_w=largura;
   linha=0;
   fonte_medida=TextSetFont(FontePainel,-10*TamanhoFonte,FW_NORMAL);
   PaginaAgressao();
  }

void ExemplosClearDelta()
  {
   CFixtureFA x;
   x.Preparar();
   const long fim=(long)D'2026.12.11 12:55:28'*1000+95;
   x.c.inicio_msc=fim-59999;
   x.Negocio(fim-51000,1033,Comprador,5751);
   x.Negocio(fim-50000,1634,Vendedor,5752);
   for(int i=0;i<7;i++) x.Negocio(fim-9000,14,Comprador,5754.5);
   for(int i=0;i<5;i++) x.Negocio(fim-8500,9,Comprador,5754);
   for(int i=0;i<3;i++) x.Negocio(fim-8000,9,Vendedor,5754);
   for(int i=0;i<6;i++) x.Negocio(fim-4500,9,Comprador,5754);
   for(int i=0;i<9;i++) x.Negocio(fim-4000,i==0 ? 11 : 8,Vendedor,5753.5);
   x.Negocio(fim,3,Vendedor,5754);
   FotografarDelta(x,fim);

   SWindowFlow j;
   agregacao.ConsultarJanela(3,j);
   SRazaoFluxo d=j.DeltaObservado(), classificado=j.totais.CoberturaVolume();
   ChecarDelta("Clear 10 s na fronteira 12:55:28.095 | 31 negócios, 302 de volume, Delta +92 e 100% classificado",
               j.qualidade.ate==fim && j.segundos==10 && j.qualidade.VolumeElegivel() &&
               j.totais.compra==197 && j.totais.venda==105 && j.totais.Total()==302 &&
               j.totais.negocios==31 && d.disponivel && d.valor==92 && classificado.disponivel && classificado.valor==100);

   double precos[3]={5754.500,5754.000,5753.500};
   double compras[3]={98,99,0}, vendas[3]={0,30,75}, deltas[3]={98,69,-75};
   double soma=0;
   bool niveis_ok=j.niveis==3;
   for(int i=0;i<3;i++)
     {
      SPriceLevelFlow nivel;
      if(!agregacao.ConsultarNivel(3,(long)(precos[i]/tick_size),nivel)) { niveis_ok=false; continue; }
      SRazaoFluxo saldo=nivel.totais.DeltaObservado();
      niveis_ok=niveis_ok && nivel.totais.compra==compras[i] && nivel.totais.venda==vendas[i] &&
                saldo.disponivel && saldo.valor==deltas[i] && saldo.valor==nivel.totais.compra-nivel.totais.venda;
      soma+=saldo.valor;
     }
   ChecarDelta("Clear por preço | +98, +69, -75, nível sem compras e nível sem vendas",niveis_ok);
   SPriceRangeFlow faixa;
   ChecarDelta("Delta da janela é compra menos venda, soma dos níveis e saldo da faixa",
               soma==d.valor && soma==j.totais.compra-j.totais.venda && agregacao.AuditarJanela(3) &&
               agregacao.ConsultarFaixaPreco(3,5753.5,5754.5,faixa) && faixa.DeltaObservado().disponivel &&
               faixa.DeltaObservado().valor==soma);

   string textos[FA_JANELAS]={"-3.00","-3.00","-24.00","92.00","92.00","92.00","-509.00"};
   double compras_janelas[FA_JANELAS]={0,0,54,197,197,197,1230};
   double vendas_janelas[FA_JANELAS]={3,3,78,105,105,105,1739};
   bool janelas_ok=true;
   for(int i=0;i<FA_JANELAS;i++)
     {
      agregacao.ConsultarJanela(i,j,false);
      d=j.DeltaObservado();
      janelas_ok=janelas_ok && j.qualidade.VolumeElegivel() && d.disponivel && j.totais.compra==compras_janelas[i] &&
                 j.totais.venda==vendas_janelas[i] && d.valor==compras_janelas[i]-vendas_janelas[i] &&
                 StringFind(ResumoJanelaAgressao(i,j),"Δ "+textos[i]+"  Rel.")>=0 && agregacao.AuditarJanela(i);
     }
   ChecarDelta("comparação das sete janelas preserva -3 (1 s), -24 (5 s) e -509 (60 s)",janelas_ok);

   DesenharDelta(680);
   bool tabela=false;
   for(int i=0;i<linha;i++)
      if(itens[i].estilo==LinhaAgressao && itens[i].colunas_agressao[1]=="5753.500")
         tabela=itens[i].colunas_agressao[0]=="75.00" && itens[i].colunas_agressao[2]=="0.00" &&
                itens[i].colunas_agressao[3]=="-75.00" && itens[i].cor_delta==cor_vermelha;
   ChecarDelta("painel de 10 s | Delta positivo, célula negativa e maior Delta negativo",
               tabela && LinhaDeltaContem("Delta 92.00 · 30.46%") &&
               LinhaDeltaContem("Maior delta − 5753.500 · -75.00"));
   DesenharDelta(308);
   ChecarDelta("tabela compacta mantém o Delta -75.00",LinhaDeltaContem("Δ -75.00"));

   Print("OF04.1 INÍCIO RELATÓRIO CLEAR");
   RelatorioAgressao();
   Print("OF04.1 FIM RELATÓRIO CLEAR");
   string concentracoes=TextoConcentracoesAgressao();
   ChecarDelta("texto das concentrações no relatório preserva +98 e -75",
               StringFind(concentracoes,"Delta + 5754.500 · 98.00")>=0 &&
               StringFind(concentracoes,"Delta − 5753.500 · -75.00")>=0);

   CFixtureFA segunda;
   segunda.Preparar();
   segunda.Negocio(fim-100,2,Comprador);
   segunda.Negocio(fim,14,Vendedor);
   segunda.c.inicio_msc=fim-999;
   FotografarDelta(segunda,fim);
   janela_agressao=0;
   agregacao.ConsultarJanela(0,j);
   DesenharDelta(680);
   ChecarDelta("segunda captura de 1 s | C 2, V 14, Delta -12, percentual -75%",
               j.DeltaObservado().disponivel && j.DeltaObservado().valor==-12 &&
               j.totais.DeltaPct().disponivel && j.totais.DeltaPct().valor==-75 &&
               LinhaDeltaContem("Delta -12.00 · -75.00%") &&
               StringFind(ResumoJanelaAgressao(0,j),"C 2.00  V 14.00  Δ -12.00")>=0);
   Print("OF04.1 INÍCIO RELATÓRIO SEGUNDA");
   RelatorioAgressao();
   Print("OF04.1 FIM RELATÓRIO SEGUNDA");
   concentracoes=TextoConcentracoesAgressao();
   ChecarDelta("relatório da segunda captura distingue Delta positivo indisponível de Delta negativo -12",
               StringFind(concentracoes,"Delta + N/D | Delta − 5750.000 · -12.00")>=0);
  }

void DisponibilidadeERankingDelta()
  {
   const long b=FA_TESTE_INICIO;
   CFixtureFA x;
   x.Preparar();
   x.Negocio(b+10,30,Comprador,5750);
   x.Negocio(b+11,30,Vendedor,5750);
   x.Negocio(b+12,80,Vendedor,5751);
   x.Negocio(b+13,60,Comprador,5751);
   x.Negocio(b+14,45,Vendedor,5752);
   x.Negocio(b+15,45,Vendedor,5753);
   x.Negocio(b+16,50,SemAgressor,5754);
   x.Fechar(b+999);
   SPriceLevelFlow nivel;
   ChecarDelta("nível equilibrado tem Delta e percentual zero válidos",
               x.fluxo.ConsultarNivel(0,11500,nivel) && nivel.totais.DeltaObservado().disponivel &&
               MedidaAgressao(nivel.totais.DeltaObservado())=="0.00" && MedidaAgressao(nivel.totais.DeltaPct(),"%")=="0.00%");
   ChecarDelta("nível só com agressor desconhecido tem Delta e percentual N/D",
               x.fluxo.ConsultarNivel(0,11508,nivel) && MedidaAgressao(nivel.totais.DeltaObservado())=="N/D" &&
               MedidaAgressao(nivel.totais.DeltaPct(),"%")=="N/D" && !x.fluxo.ConsultarNivel(0,11510,nivel));
   x.fluxo.PrepararRankings(0,5);
   ChecarDelta("ranking usa menor Delta assinado, desempata pelo índice e exclui zero",
               x.fluxo.NivelNoRanking(RankingDeltaNegativo,0,nivel) && nivel.indice==11504 && nivel.totais.Delta()==-45 &&
               x.fluxo.NivelNoRanking(RankingDeltaNegativo,1,nivel) && nivel.indice==11506 && nivel.totais.Delta()==-45 &&
               x.fluxo.NivelNoRanking(RankingDeltaNegativo,2,nivel) && nivel.indice==11502 && nivel.totais.Delta()==-20 &&
               !x.fluxo.NivelNoRanking(RankingDeltaNegativo,3,nivel));

   SWindowFlow parcial=x.Janela(1);
   SWindowFlow inexistente;
   ChecarDelta("consulta inválida falha e janela parcial com negócios preserva o saldo observado e a qualidade",
               !x.fluxo.ConsultarJanela(-1,inexistente) && !parcial.qualidade.VolumeElegivel() &&
               parcial.DeltaObservado().disponivel && parcial.DeltaObservado().valor==-110);

   CFixtureFA vazio;
   vazio.Preparar();
   SWindowFlow pendente=vazio.Janela();
   vazio.Fechar(b+999);
   SWindowFlow completo=vazio.Janela(), incompleto=vazio.Janela(1);
   ChecarDelta("janela coberta sem negócios tem Delta zero e percentual N/D",
               completo.qualidade.temporal==FASemNegocios && completo.totais.negocios==0 &&
               MedidaAgressao(completo.DeltaObservado())=="0.00" && MedidaAgressao(completo.totais.DeltaPct(),"%")=="N/D");
   ChecarDelta("janela sem fronteira ou cobertura suficiente e sem negócios tem Delta N/D",
               !pendente.qualidade.VolumeElegivel() && !incompleto.qualidade.VolumeElegivel() &&
               MedidaAgressao(pendente.DeltaObservado())=="N/D" && MedidaAgressao(incompleto.DeltaObservado())=="N/D");

   ZeroMemory(motor.amostra);
   bool indisponivel=TextoDeltaAmostra(4)=="N/D";
   motor.amostra.vendas=1; motor.amostra.vol_venda=12;
   ChecarDelta("amostra do relatório usa quatro casas, preserva o sinal e informa N/D sem classificação",
               indisponivel && TextoDeltaAmostra(4)=="-12.0000");
  }

void OnStart()
  {
   delta_testes=0; delta_aprovados=0;
   ExemplosClearDelta();
   DisponibilidadeERankingDelta();
   PrintFormat("OF04.1 RESULTADO %d/%d",delta_aprovados,delta_testes);
  }
