#property version "1.07"
#property description "Testes de agregação e carga com MQL5 e entradas sintéticas em memória."
#include "..\FlowAggregation.mqh"

const long FA_TESTE_INICIO=12000000;
int fa_testes,fa_aprovados;

void ChecarFA(int numero,string caso,bool ok)
  {
   fa_testes++;
   if(ok) fa_aprovados++;
   PrintFormat("OF04 %02d %s | %s",numero,ok ? "OK" : "FALHOU",caso);
  }

bool AproximadoFA(double a,double b)
  { return MathAbs(a-b)<=1e-9*MathMax(1,MathMax(MathAbs(a),MathAbs(b))); }

class CCalendarioFA : public CCalendarioAgregacao
  {
public:
   bool sem_sessao;
   long largura_sessao;
   CCalendarioFA() { sem_sessao=false; largura_sessao=3600000; }
   virtual bool Candle(const PropriedadesFluxo &p,ENUM_TIMEFRAMES tf,long ms,SIntervaloFluxo &r)
     {
      long largura=PeriodSeconds(tf)*1000;
      r.inicio=FA_TESTE_INICIO+((ms-FA_TESTE_INICIO)/largura)*largura;
      r.fim=r.inicio+largura;
      return ms>=r.inicio;
     }
   virtual bool Sessao(const PropriedadesFluxo &p,long ms,SIntervaloFluxo &r)
     {
      if(sem_sessao || ms<FA_TESTE_INICIO) return false;
      r.inicio=FA_TESTE_INICIO+((ms-FA_TESTE_INICIO)/largura_sessao)*largura_sessao;
      r.fim=r.inicio+largura_sessao;
      return true;
     }
  };

class CFixtureFA
  {
private:
   long id;
   SFlowAggregationConfig cfg;
public:
   CFlowAggregation fluxo;
   CCalendarioFA calendario;
   ContinuidadeFluxo c;
   LacunaFluxo lacuna;
   EventoFluxo entrada[];
   PropriedadesFluxo p;
   bool pronta;
   CFixtureFA() { id=0; pronta=false; }
   void Preparar(int capacidade=2048,int niveis=100,int aquecimento=5,MetodoVolumeRelativo metodo=ReferenciaMediana,
                 string nome="WDO-TESTE",bool reiniciar=true,int maximo_ref=60)
     {
      ZeroMemory(c); ZeroMemory(lacuna); ZeroMemory(p);
      ArrayResize(entrada,0);
      p.nome=nome; p.grade=0.5; c.segmento=1; c.inicio_msc=FA_TESTE_INICIO;
      c.estado=OFConsistente; c.confirmado=true;
      id=0;
      cfg.Padrao();
      cfg.retencao=capacidade; cfg.niveis=niveis; cfg.aquecimento=aquecimento;
      cfg.referencias=maximo_ref; cfg.metodo=metodo; cfg.reiniciar_referencia=reiniciar;
      pronta=fluxo.Configurar(cfg,p);
     }
   void Negocio(long ms,double volume,LadoNegocio lado=Comprador,double preco=5750,long forcar_id=0)
     {
      MqlTick t={};
      t.time_msc=ms; t.time=(datetime)(ms/1000); t.last=preco; t.volume_real=volume;
      t.flags=TICK_FLAG_VOLUME;
      if(lado==Comprador || lado==Ambiguo) t.flags|=TICK_FLAG_BUY;
      if(lado==Vendedor || lado==Ambiguo) t.flags|=TICK_FLAG_SELL;
      int n=ArraySize(entrada);
      ArrayResize(entrada,n+1,2048);
      Normalizar(t,p,entrada[n]);
      entrada[n].id=forcar_id>0 ? forcar_id : ++id;
      entrada[n].segmento=c.segmento;
      entrada[n].publicado_ms=(ulong)(ms+1500);
     }
   void Fechar(long fim,bool confirmada=true,bool limpar=true,long lido=0,long ultimo=0)
     {
      c.confirmado_ate=lido>0 ? lido : fim; c.estabilizado_ate=fim; c.confirmado=confirmada;
      fluxo.ProcessarLote(entrada,ArraySize(entrada),c,confirmada,lacuna,calendario,(ulong)fim,MathMax(ultimo,id));
      if(limpar) ArrayResize(entrada,0,2048);
     }
   void NovoSegmento(long de,long ate)
     {
      c.segmento++; c.inicio_msc=ate+1;
      lacuna.segmento=c.segmento; lacuna.de=de; lacuna.ate=ate;
     }
   void Reset()
     {
      fluxo.Limpar(id,0,false);
      c.segmento++;
      c.inicio_msc=c.estabilizado_ate+1;
      ArrayResize(entrada,0,2048);
     }
   SWindowFlow Janela(int indice=0)
     {
      SWindowFlow j={};
      if(pronta) fluxo.ConsultarJanela(indice,j);
      return j;
     }
  };

class CFonteFA : public CFonteTicks
  {
public:
   MqlTick valores[];
   void Adicionar(long ms,double volume)
     {
      MqlTick t={};
      t.time_msc=ms; t.time=(datetime)(ms/1000); t.last=5750; t.volume_real=volume;
      t.flags=TICK_FLAG_VOLUME|TICK_FLAG_BUY;
      int n=ArraySize(valores);
      ArrayResize(valores,n+1); valores[n]=t;
     }
   virtual int Copiar(string ativo,long de,long ate,int limite,MqlTick &saida[],int &erro,bool &sinc)
     {
      ArrayResize(saida,limite);
      erro=0; sinc=true;
      int n=0;
      for(int i=0;i<ArraySize(valores) && n<limite;i++)
         if(valores[i].time_msc>=de && valores[i].time_msc<=ate) saida[n++]=valores[i];
      return n;
     }
  };

void PrepararMotorFA(COrderFlowEngine &captura,CFonteFA &fonte,int buffer,int espera,CFlowAggregation &fluxo,int lote=16)
  {
   ConfigFluxo cfg={8,16,2000,30000,buffer,100,0,espera};
   PropriedadesFluxo p={};
   p.nome="WDO-TESTE"; p.grade=0.5;
   captura.Configurar(cfg,p);
   SFlowAggregationConfig config_ag;
   config_ag.Padrao(); config_ag.retencao=128; config_ag.niveis=32; config_ag.lote=lote;
   fluxo.Configurar(config_ag,p); fluxo.Reiniciar(captura,true);
   captura.AtualizarCom(fonte,FA_TESTE_INICIO,true,true,false,1000);
   fluxo.Processar(captura,1000);
  }

void CicloFA(COrderFlowEngine &captura,CFonteFA &fonte,CFlowAggregation &fluxo,long ate,ulong agora)
  {
   captura.AtualizarCom(fonte,ate,true,true,false,agora);
   fluxo.Processar(captura,agora);
  }

void TotaisEJanelasFA()
  {
   long b=FA_TESTE_INICIO;
   CFixtureFA x;
   x.Preparar();
   x.Negocio(b+50,100);
   x.Negocio(b+51,80,Vendedor);
   x.Negocio(b+52,20,Ambiguo);
   x.Negocio(b+53,10,SemAgressor);
   x.Fechar(b+999);
   SWindowFlow j=x.Janela();
   SPriceLevelFlow nivel;
   bool achou=x.fluxo.ConsultarNivel(0,11500,nivel);
   SFlowTotals t=j.totais;
   ChecarFA(1,"volumes, cobertura, predominância e Delta percentual por preço",
            achou && nivel.totais.Total()==210 && t.compra==100 && t.venda==80 && t.ambiguo==20 &&
            t.desconhecido==10 && t.SemClassificacao()==30 && t.Total()==210 && t.Delta()==20 && t.negocios==4 &&
            AproximadoFA(t.CoberturaVolume().valor,100.0*180/210) &&
            AproximadoFA(t.PredCompra().valor,100.0*100/180) &&
            AproximadoFA(t.DeltaPct().valor,100.0*20/180) && t.maior_compra==100 && t.maior_venda==80 &&
            t.MediaCompra().valor==100 && t.MediaVenda().valor==80 && t.Media().valor==52.5);

   x.Negocio(b+1000,7,Comprador,5750.5);
   x.Negocio(b+1001,9,Vendedor,5751);
   x.Fechar(b+1001);
   SPriceLevelFlow nivel2,nivel3;
   j=x.Janela();
   ChecarFA(2,"três níveis e VWAP negociado",j.niveis==3 && j.totais.Total()==226 &&
            x.fluxo.ConsultarNivel(0,11501,nivel2) && nivel2.totais.Total()==7 &&
            x.fluxo.ConsultarNivel(0,11502,nivel3) && nivel3.totais.Total()==9 &&
            AproximadoFA(j.totais.PrecoMedio().valor,(210*5750.0+7*5750.5+9*5751.0)/226));

   CFixtureFA iguais;
   iguais.Preparar();
   for(int i=0;i<3;i++) iguais.Negocio(b+5,3);
   iguais.Fechar(b+999,false,false);
   iguais.Fechar(b+999,true,false);
   ChecarFA(3,"multiplicidade de IDs legitimamente idênticos",iguais.Janela().totais.negocios==3 &&
            iguais.Janela().totais.Total()==9);
   iguais.Fechar(b+999);
   ChecarFA(4,"repetição da mesma entrega não duplica volume",iguais.Janela().totais.Total()==9);

   x.Fechar(b+1052);
   j=x.Janela();
   ChecarFA(5,"expiração retira volumes válidos de cada categoria",j.totais.negocios==3 &&
            j.totais.compra==7 && j.totais.venda==9 && j.totais.ambiguo==0 && j.totais.desconhecido==10 &&
            j.totais.Total()==26);

   CFixtureFA fronteira;
   fronteira.Preparar();
   fronteira.Negocio(b,13); fronteira.Negocio(b+1,3);
   fronteira.Negocio(b+1000,5); fronteira.Negocio(b+1001,17);
   fronteira.Fechar(b+1000,false,true,b+1001);
   fronteira.Fechar(b+1000);
   j=fronteira.Janela();
   ChecarFA(6,"limite esquerdo exclusivo, direito inclusivo e exclusão de posteriores",
            j.totais.Total()==8 && j.totais.primeiro==b+1 && j.totais.ultimo==b+1000);

   CFixtureFA sete;
   sete.Preparar();
   int duracoes[7]={1,3,5,10,15,30,60};
   for(int i=6;i>=0;i--) sete.Negocio(b+60000-duracoes[i]*1000+1,1);
   sete.Fechar(b+60000);
   bool todas=true;
   for(int i=0;i<7;i++)
     {
      j=sete.Janela(i);
      todas=todas && j.segundos==duracoes[i] && j.totais.negocios==i+1 && j.qualidade.temporal==FAElegivel;
     }
   ChecarFA(7,"as sete janelas compartilham registros sem duplicá-los internamente",todas);
  }

void EntregaFA()
  {
   long b=FA_TESTE_INICIO;
   COrderFlowEngine captura;
   CFonteFA fonte;
   CFlowAggregation fluxo;
   PrepararMotorFA(captura,fonte,16,500,fluxo);
   fonte.Adicionar(b+1,2);
   fonte.Adicionar(b+3,5);
   CicloFA(captura,fonte,fluxo,b+3,1050);
   SConsumidorAgregacao dados;
   fluxo.Consumidor(dados);
   ChecarFA(8,"provisórios ausentes da agregação oficial em integração com OrderFlow",dados.consumidos==0);
   MqlTick posterior=fonte.valores[1];
   fonte.Adicionar(b+1,2);
   fonte.valores[1]=fonte.valores[2]; fonte.valores[2]=posterior;
   CicloFA(captura,fonte,fluxo,b+3,1150);
   CicloFA(captura,fonte,fluxo,b+3,1550);
   fluxo.Consumidor(dados);
   SWindowFlow j;
   fluxo.ConsultarJanela(0,j);
   ChecarFA(9,"excedente anterior reconciliado entra apenas após publicação",dados.consumidos==3 &&
            dados.evidencias==0 && j.totais.Total()==9 && captura.estabilizacao.reconciliadas==1);
   fonte.Adicionar(b+3,50);
   CicloFA(captura,fonte,fluxo,b+3,1650);
   CicloFA(captura,fonte,fluxo,b+3,1750);
   fluxo.Consumidor(dados);
   fluxo.ConsultarJanela(0,j);
   ChecarFA(10,"evidência após publicação invalida sem somar seu volume",dados.consumidos==3 &&
            dados.evidencias==1 && dados.ultima_evidencia>0 && j.totais.Total()==9 &&
            !j.qualidade.VolumeElegivel());

   CFixtureFA seg;
   seg.Preparar();
   seg.Negocio(b+990,111); seg.Fechar(b+999);
   seg.NovoSegmento(b+1000,b+1004);
   seg.Negocio(b+1005,7); seg.Fechar(b+1005);
   j=seg.Janela();
   ChecarFA(11,"segmentos separados e janela que cruza lacuna",j.qualidade.temporal==FALacuna &&
            j.qualidade.segmento==2 && j.qualidade.anterior==1 && j.totais.Total()==7);
   seg.Fechar(b+2003);
   bool ainda=seg.Janela().qualidade.temporal==FALacuna;
   seg.Fechar(b+2004);
   bool aberta=seg.Janela().qualidade.temporal==FAElegivel && seg.Janela().totais.Total()==7;
   seg.Fechar(b+2005);
   ChecarFA(12,"primeira janela integral somente após cobrir o novo segmento",ainda &&
            aberta && seg.Janela().qualidade.temporal==FASemNegocios);

   COrderFlowEngine anel;
   CFonteFA densa;
   CFlowAggregation em_dia,atrasado;
   PrepararMotorFA(anel,densa,3,0,em_dia);
   SFlowAggregationConfig cfg;
   cfg.Padrao(); cfg.retencao=64; cfg.niveis=16;
   atrasado.Configurar(cfg,anel.propriedades); atrasado.Reiniciar(anel,true);
   densa.Adicionar(b+1,1); densa.Adicionar(b+2,2); densa.Adicionar(b+3,3);
   CicloFA(anel,densa,em_dia,b+3,1050);
   densa.Adicionar(b+4,4); densa.Adicionar(b+5,5);
   CicloFA(anel,densa,em_dia,b+5,1100);
   atrasado.Processar(anel,1100);
   atrasado.Consumidor(dados); atrasado.ConsultarJanela(0,j);
   ChecarFA(13,"sobrescrita invalida o cursor atrasado e informa IDs e faixa",
            dados.perdidos==2 && dados.perda_de==1 && dados.perda_ate==2 &&
            dados.perda_msc_ate==b+3 && dados.consumidos==3 && j.qualidade.temporal==FAPerda);
   em_dia.Consumidor(dados); em_dia.ConsultarJanela(0,j);
   ChecarFA(14,"anel de captura cheio com consumidor atualizado mantém todos os negócios",
            dados.perdidos==0 && dados.consumidos==5 && j.totais.Total()==15);
  }

void PrecosEExtremosFA()
  {
   long b=FA_TESTE_INICIO;
   CFixtureFA x;
   x.Preparar();
   x.Negocio(b+5,100,Comprador,5754); x.Negocio(b+6,90,Vendedor,5749);
   x.Negocio(b+15,7,Comprador,5750); x.Negocio(b+16,2,Vendedor,5750);
   x.Negocio(b+17,4,Comprador,5750.5); x.Negocio(b+18,3,Vendedor,5751); x.Fechar(b+1006);
   SWindowFlow j=x.Janela();
   SPriceLevelFlow nivel;
   ChecarFA(15,"novos máximos globais e por lado após expiração",j.totais.maior==7 &&
            j.totais.maior_compra==7 && j.totais.maior_venda==3 && x.fluxo.ConsultarNivel(0,11500,nivel) &&
            nivel.totais.maior==7 && nivel.totais.maior_venda==2 && nivel.totais.primeiro==b+15);
   ChecarFA(16,"extremos, amplitude e deslocamento após expiração",j.totais.minimo==11500 &&
            j.totais.maximo==11502 && j.AmplitudeTicks()==2 && j.AmplitudePontos()==1 &&
            j.totais.preco_primeiro==11500 && j.totais.preco_ultimo==11502 &&
            j.VolumeClassificadoPorTick()==8);
   SPriceRangeFlow r;
   ChecarFA(17,"faixa inclusiva de três níveis",x.fluxo.ConsultarFaixaPreco(0,5750,5751,r) &&
            r.niveis==3 && r.superior-r.inferior==2 && r.totais.Total()==16 && r.totais.Delta()==6 &&
            r.totais.primeiro==b+15 && r.totais.ultimo==b+18);
   ChecarFA(18,"índices da grade de 0,5 sem confundir adjacências",
            x.fluxo.ConsultarNivel(0,11501,nivel) && nivel.totais.Total()==4 && nivel.indice==11501 &&
            !x.fluxo.ConsultarNivel(0,11498,nivel));
   x.Negocio(b+1007,999,Comprador,5750.25); x.Fechar(b+1007);
   j=x.Janela();
   ChecarFA(19,"preço fora da grade torna cobertura parcial e preserva só o volume válido",
            j.totais.invalidos==1 && j.totais.Total()==16 && j.qualidade.temporal==FAParcial &&
            !x.fluxo.ConsultarFaixaPreco(0,5750.25,5751,r));
  }

void PreencherBaseFA(CFixtureFA &x)
  {
   long b=FA_TESTE_INICIO;
   for(int i=0;i<5;i++)
     {
      x.Negocio(b+i*1000+100,100+100*i);
      x.Fechar(b+(i+1)*1000-1);
     }
  }

void ReferenciasFA()
  {
   long b=FA_TESTE_INICIO;
   CFixtureFA x;
   x.Preparar();
   PreencherBaseFA(x);
   SVolumeBaseline ref;
   x.fluxo.ConsultarReferencia(0,SerieTotal,ref);
   ChecarFA(24,"aquecimento exige o número de amostras e exclui o bloco recém-fechado",
            ref.amostras==4 && !ref.pronta &&
            x.fluxo.VolumeRelativo(0,SerieTotal).estado==RelativoAquecendo);
   x.Negocio(b+5100,1200); x.Fechar(b+5999);
   x.fluxo.ConsultarReferencia(0,SerieTotal,ref);
   ChecarFA(20,"média dos blocos com 100, 200, 300, 400, 500",ref.pronta && ref.amostras==5 && ref.media==300);
   ChecarFA(21,"mediana, percentis interpolados, desvio amostral e máximo",ref.mediana==300 &&
            ref.p50==300 && ref.p75==400 && AproximadoFA(ref.p90,460) && AproximadoFA(ref.p95,480) &&
            AproximadoFA(ref.p99,496) && ref.maior==500 && ref.tem_desvio && AproximadoFA(ref.desvio,MathSqrt(25000)));
   SVolumeRelativo v=x.fluxo.VolumeRelativo(0,SerieTotal);
   ChecarFA(22,"volume relativo de 1.200 sobre mediana 300",v.estado==RelativoDisponivel && v.valor==4);
   v=x.fluxo.VolumeRelativo(0,SerieVenda);
   ChecarFA(23,"referência zero sinaliza N/D sem infinito",v.estado==RelativoZero);
   ChecarFA(25,"a candidata de volume 1.200 fica fora da referência",ref.maior==500 && ref.ultimo_fim==b+4999);
   x.Negocio(b+6100,700); x.Fechar(b+6500);
   x.fluxo.ConsultarReferencia(0,SerieTotal,ref);
   ChecarFA(26,"bloco cuja extremidade sobrepõe a janela móvel permanece fora",
            ref.amostras==5 && ref.ultimo_fim==b+4999 && ref.ultimo_fim<=x.Janela().qualidade.de_exclusivo);
   v=x.fluxo.VolumeRelativo(0,SerieTotal);
   x.Negocio(b+9000,40000); x.Fechar(b+6500,false); x.Fechar(b+6500);
   SVolumeRelativo depois=x.fluxo.VolumeRelativo(0,SerieTotal);
   ChecarFA(27,"registros futuros enfileirados não mudam o resultado calculado",v.estado==RelativoDisponivel &&
            v.valor==depois.valor && x.Janela().totais.Total()==700);

   CFixtureFA vazio;
   vazio.Preparar(128,16,1);
   vazio.Fechar(b+1999);
   vazio.fluxo.ConsultarReferencia(0,SerieTotal,ref);
   ChecarFA(28,"intervalo sem negócios integral e zeros na referência",vazio.Janela().qualidade.temporal==FASemNegocios &&
            vazio.Janela().totais.Total()==0 && ref.amostras==1 && ref.pronta && ref.media==0 &&
            vazio.fluxo.VolumeRelativo(0,SerieTotal).estado==RelativoZero);

   CFixtureFA incerta;
   incerta.Preparar();
   incerta.Negocio(b+10,99,Ambiguo); incerta.Negocio(b+11,1); incerta.Fechar(b+999);
   SWindowFlow j=incerta.Janela();
   ChecarFA(29,"qualidade de agressor independente da cobertura temporal",j.qualidade.temporal==FAElegivel &&
            j.qualidade.agressor==FAClassificacao && j.totais.Total()==100 &&
            incerta.fluxo.VolumeRelativo(0,SerieCompra).estado==RelativoJanelaInvalida);

   CFixtureFA media,percentil;
   media.Preparar(128,16,5,ReferenciaMedia); PreencherBaseFA(media);
   percentil.Preparar(128,16,5,ReferenciaPercentil); PreencherBaseFA(percentil);
   media.Negocio(b+5000,350); media.Fechar(b+5999);
   percentil.Negocio(b+5000,350); percentil.Fechar(b+5999);
   ChecarFA(41,"média, posição percentual empírica e frequência relativa",
            AproximadoFA(media.fluxo.VolumeRelativo(0,SerieTotal).valor,350.0/300) &&
            percentil.fluxo.VolumeRelativo(0,SerieTotal).valor==60 &&
            media.fluxo.VolumeRelativo(0,SerieNegocios).valor==1);
  }

void RankingsPeriodosFA()
  {
   long b=FA_TESTE_INICIO;
   CFixtureFA x;
   x.Preparar();
   x.Negocio(b+10,30,Comprador,5750);
   x.Negocio(b+11,30,Comprador,5750.5);
   x.Negocio(b+12,40,Vendedor,5751);
   x.Negocio(b+13,20,Ambiguo,5751); x.Fechar(b+999);
   SPriceLevelFlow r,compra;
   x.fluxo.PrepararRankings(0,5);
   bool compradores=x.fluxo.NivelNoRanking(RankingCompra,0,compra);
   ChecarFA(30,"picos de compra, venda, volume e Delta negativo",
            compradores && compra.totais.compra==30 && compra.concentracao_compra.valor==50 &&
            x.fluxo.NivelNoRanking(RankingVenda,0,r) && r.indice==11502 &&
            x.fluxo.NivelNoRanking(RankingTotal,0,r) && r.totais.Total()==60 &&
            x.fluxo.NivelNoRanking(RankingDeltaNegativo,0,r) && r.totais.Delta()==-40);
   ChecarFA(31,"empate preserva ordem crescente de índice e tabela usa preço decrescente",
            compradores && compra.indice==11500 && x.fluxo.NivelNoRanking(RankingCompra,1,r) && r.indice==11501 &&
            x.fluxo.NivelNoRanking(RankingPreco,0,r) && r.indice==11502);
   CFixtureFA dol;
   dol.Preparar(2048,100,5,ReferenciaMediana,"DOL-TESTE");
   dol.Negocio(b+10,60,Vendedor); dol.Fechar(b+999);
   ChecarFA(32,"DOL tem estado, preços e volumes independentes de WDO",dol.Janela().totais.Total()==60 &&
            x.Janela().totais.Total()==120 && dol.Janela().totais.Delta()==-60);

   CFixtureFA candles;
   candles.Preparar();
   candles.Negocio(b+59999,4);
   candles.Fechar(b+59999);
   SPeriodoFluxo p;
   ChecarFA(33,"candle é associado pelo timestamp de mercado",candles.fluxo.ConsultarCandle(0,p) &&
            p.inicio==b && p.fim==b+60000 && p.totais.ultimo==b+59999 && p.Estado()==PeriodoEstabilizado);
   candles.Negocio(b+60000,5);
   candles.Fechar(b+60000);
   SPeriodoFluxo anterior;
   ChecarFA(34,"negócio na abertura pertence ao candle seguinte",candles.fluxo.ConsultarCandle(0,p) &&
            candles.fluxo.ConsultarCandle(1,anterior) && p.inicio==b+60000 &&
            anterior.totais.Total()==4 && p.totais.Total()==5 && p.Estado()==PeriodoAberto);
   candles.NovoSegmento(b+60001,b+60020);
   candles.Negocio(b+60021,7); candles.Fechar(b+60021);
   ChecarFA(35,"fragmentos de candle separados e marcados pela lacuna",
            candles.fluxo.ConsultarCandle(0,p) && candles.fluxo.ConsultarCandle(1,anterior) &&
            p.Estado()==PeriodoLacuna && anterior.Estado()==PeriodoLacuna &&
            p.totais.Total()==7 && anterior.totais.Total()==5 && p.segmento!=anterior.segmento);

   CFixtureFA espera;
   espera.Preparar();
   espera.Negocio(b+1,3); espera.Fechar(b+50);
   espera.Fechar(b+59998,true,true,b+60000);
   bool aguardando=espera.fluxo.ConsultarCandle(0,p) && p.Estado()==PeriodoAguardando;
   espera.Fechar(b+59999,true,true,b+60000);
   ChecarFA(36,"fechamento depende da fronteira estabilizada",aguardando &&
            espera.fluxo.ConsultarCandle(0,p) && p.Estado()==PeriodoEstabilizado);

   x.Reset(); x.Fechar(b+1000);
   x.Negocio(b+1001,2); x.Fechar(b+1001);
   SAcumuladosAgregacao acum;
   x.fluxo.Acumulados(acum);
   ChecarFA(37,"RESET conserva a base de IDs e zera a amostra sem republicação",
            x.Janela().totais.Total()==2 && acum.desde_reset.Total()==2 && acum.desde_inicio.Total()==122);

   CFixtureFA parado;
   parado.Preparar();
   parado.Negocio(b+10,8); parado.Fechar(b+999);
   parado.Fechar(b+1030,false,true,b+1030);
   bool congelado=parado.Janela().totais.Total()==8;
   parado.Fechar(b+1030);
   ChecarFA(38,"janela expira sem novo negócio apenas com cobertura confirmada",congelado &&
            parado.Janela().qualidade.temporal==FASemNegocios && parado.Janela().totais.Total()==0);

   CFixtureFA t1,t2;
   t1.Preparar(); t2.Preparar();
   t1.Negocio(b+10,50,Comprador,5750); t1.Negocio(b+10,20,Vendedor,5750.5);
   t2.Negocio(b+10,20,Vendedor,5750.5); t2.Negocio(b+10,50,Comprador,5750);
   t1.Fechar(b+999); t2.Fechar(b+999);
   SWindowFlow j1=t1.Janela(),j2=t2.Janela();
   long ticks;
   double pontos;
   ChecarFA(39,"permutação intramilissegundo mantém totais e indica ordem indeterminada",
            j1.totais.Total()==j2.totais.Total() && j1.totais.Delta()==j2.totais.Delta() &&
            j1.totais.no_primeiro==2 && j2.totais.no_ultimo==2 && !j1.Deslocamento(ticks,pontos));

   CFixtureFA limite;
   limite.Preparar(4,2);
   long bytes=limite.fluxo.Bytes();
   for(int i=0;i<12;i++) limite.Negocio(b+i+1,1,Comprador,5750+(i%3)*0.5);
   limite.Fechar(b+999);
   SConsumidorAgregacao d;
   limite.fluxo.Consumidor(d);
   ChecarFA(40,"memória limitada com saturação explícita dos dois limites",d.retidos<=4 &&
            d.niveis_ativos<=2 && d.limite_retencao>0 && d.limite_niveis>0 &&
            limite.Janela().qualidade.temporal==FAPerda && limite.fluxo.Bytes()==bytes);
  }

void ComplementosFA()
  {
   long b=FA_TESTE_INICIO;
   CFixtureFA x;
   x.Preparar(256,32,1,ReferenciaMediana,"WDO-TESTE",false);
   x.calendario.largura_sessao=10000;
   x.Negocio(b+10,10); x.Fechar(b+2999);
   x.NovoSegmento(b+3000,b+3004);
   x.Negocio(b+3100,20); x.Fechar(b+4999);
   SVolumeBaseline r;
   x.fluxo.ConsultarReferencia(0,SerieTotal,r);
   ChecarFA(42,"preservação opcional de amostras válidas com origem de segmento",
            r.amostras==3 && r.primeiro_segmento==1 && r.ultimo_segmento==1);
   x.Fechar(b+6999);
   x.fluxo.ConsultarReferencia(0,SerieTotal,r);
   ChecarFA(43,"referência preservada volta a incluir apenas blocos completos do novo segmento",
            r.amostras==5 && r.primeiro_segmento==1 && r.ultimo_segmento==2);

   x.Negocio(b+10000,4); x.Fechar(b+10000);
   x.fluxo.ConsultarReferencia(0,SerieTotal,r);
   SPeriodoFluxo atual,anterior;
   ChecarFA(44,"nova sessão descarta referência e mantém fragmentos de sessão separados",
            r.amostras==0 && x.fluxo.ConsultarSessao(0,atual) && x.fluxo.ConsultarSessao(1,anterior) &&
            atual.inicio==b+10000 && atual.totais.Total()==4 && anterior.inicio==b &&
            anterior.Estado()==PeriodoLacuna);

   CFixtureFA atraso;
   atraso.Preparar();
   atraso.Negocio(b+10,10); atraso.Fechar(b+1200,true,true,0,3);
   SConsumidorAgregacao d;
   atraso.fluxo.Consumidor(d);
   ChecarFA(45,"backlog exposto e fronteira não passa pelo milissegundo incompleto",
            d.pendentes==2 && atraso.Janela().qualidade.ate==b+9 && !atraso.Janela().qualidade.VolumeElegivel());
   atraso.Negocio(b+10,4); atraso.Negocio(b+12,1); atraso.Fechar(b+1002);
   ChecarFA(46,"retomada do cursor inclui ambos os registros no mesmo milissegundo",
            atraso.Janela().totais.Total()==15 && atraso.Janela().qualidade.temporal==FAElegivel);
   atraso.c.estado=OFDesconectado; atraso.Fechar(b+2000,false);
   bool offline=atraso.Janela().qualidade.temporal==FADesconectado;
   atraso.c.estado=OFDesatualizado; atraso.Fechar(b+2100,false);
   ChecarFA(47,"desconexão e desatualização independentes do total observado",
            offline && atraso.Janela().qualidade.temporal==FADesatualizado && atraso.Janela().totais.Total()==15);

   CFixtureFA faixa;
   faixa.Preparar(256,32,1,ReferenciaMediana,"WDO-B",true);
   for(int i=0;i<25;i++) faixa.Negocio(b+50+i,0.01*(1+i),i%2==0 ? Comprador : Vendedor,5750+i*0.5);
   faixa.Fechar(b+999);
   SPriceLevelFlow nivel;
   bool top5=faixa.fluxo.PrepararRankings(0,5) &&
             faixa.fluxo.NivelNoRanking(RankingTotal,4,nivel) && !faixa.fluxo.NivelNoRanking(RankingTotal,5,nivel);
   bool top10=faixa.fluxo.PrepararRankings(0,10) &&
              faixa.fluxo.NivelNoRanking(RankingTotal,9,nivel) && !faixa.fluxo.NivelNoRanking(RankingTotal,10,nivel);
   bool top20=faixa.fluxo.PrepararRankings(0,20) &&
              faixa.fluxo.NivelNoRanking(RankingTotal,19,nivel) && nivel.indice==11505;
   faixa.fluxo.Consumidor(d);
   ChecarFA(48,"rankings 5/10/20, quantidades e identidades com volumes fracionários",
            top5 && top10 && top20 && d.auditorias==3 && d.falhas_identidade==0);

   CFixtureFA reset_base;
   reset_base.Preparar(256,32,1);
   reset_base.Negocio(b+10,8); reset_base.Fechar(b+2999);
   reset_base.NovoSegmento(b+3000,b+3001); reset_base.Fechar(b+3999);
   reset_base.fluxo.ConsultarReferencia(0,SerieTotal,r);
   ChecarFA(49,"política padrão limpa a referência após lacuna",r.amostras==0 && !r.pronta);

   CFixtureFA sem_horario;
   sem_horario.calendario.sem_sessao=true;
   sem_horario.Preparar(128,16,1);
   sem_horario.Negocio(b+10,7); sem_horario.Fechar(b+1999);
   sem_horario.fluxo.Consumidor(d);
   ChecarFA(50,"sessão indisponível mantém janelas válidas e referência N/D",
            d.sem_sessao==1 && sem_horario.Janela().qualidade.temporal==FASemNegocios &&
            sem_horario.fluxo.VolumeRelativo(0,SerieTotal).estado==RelativoSemSessao &&
            !sem_horario.fluxo.ConsultarSessao(0,atual));

   CFixtureFA salto;
   salto.Preparar();
   salto.Negocio(b+10,500);
   salto.Negocio(b+11,7,Comprador,5750,4);
   salto.Fechar(b+999,true,true,0,4);
   salto.fluxo.Consumidor(d);
   ChecarFA(51,"salto de IDs invalida e registra faixa mesmo sem flag de perda do produtor",
            d.perdidos==2 && d.perda_de==2 && d.perda_ate==3 && d.id==4 &&
            salto.Janela().totais.Total()==7 && salto.Janela().qualidade.temporal==FAPerda);
  }

bool CargaFA(int quantidade)
  {
   CFixtureFA x;
   bool pressao=quantidade==100000;
   int capacidade=pressao ? 3200 : 50000;
   x.Preparar(capacidade,512,5);
   long b=FA_TESTE_INICIO,ms=b;
   ulong inicio=GetMicrosecondCount(),pico=0;
   double total_esperado=0;
   long expirou=0;
   for(int de=0;de<quantidade;de+=512)
     {
      ulong ciclo=GetMicrosecondCount();
      int n=MathMin(512,quantidade-de);
      if(de>0 && de/512%29==0)
        {
         x.Fechar(ms+121000);
         x.NovoSegmento(ms+121001,ms+121015);
         ms+=121016;
         total_esperado=0;
         expirou++;
        }
      for(int i=0;i<n;i++)
        {
         int ordinal=de+i;
         if(ordinal%3==0) ms+=pressao ? 1 : (quantidade==1000 ? 235 : 27);
         double volume=1+(ordinal*7)%500;
         LadoNegocio lado=(LadoNegocio)((ordinal*31+ordinal/7)%4);
         double preco=5700+((ordinal%2==0 ? ordinal*37 : ordinal/23)%310)*0.5;
         x.Negocio(ms,volume,lado,preco);
         total_esperado+=volume;
        }
      x.Fechar(ms);
      if(de/512%4==0 || de+n==quantidade)
         x.fluxo.PrepararRankings(3,20);
      pico=MathMax(pico,GetMicrosecondCount()-ciclo);
     }
   SConsumidorAgregacao d;
   SPerformanceAgregacao perf;
   SAcumuladosAgregacao soma;
   x.fluxo.Consumidor(d); x.fluxo.Performance(perf); x.fluxo.Acumulados(soma);
   ulong custo=GetMicrosecondCount()-inicio;
   bool ok=x.pronta && d.consumidos==quantidade && d.pendentes==0 && d.retidos<=capacidade &&
           d.niveis_ativos<=512 && d.falhas_identidade==0 && (d.limite_retencao>0)==pressao &&
           (expirou==0 || d.expirados>0) && AproximadoFA(soma.segmento.Total(),total_esperado);
   PrintFormat("OF04 CARGA %d | %s | total %.3f ms, %.3f us/neg, maior ciclo %.3f ms, pico motor %.3f ms | memória %I64d bytes | retidos %d | expirados %I64d, segmentos %I64d, excedentes %I64d, auditorias %I64d",
               quantidade,ok ? "OK" : "FALHOU",custo/1000.0,(double)custo/quantidade,pico/1000.0,
               perf.ciclo.pico/1000.0,x.fluxo.Bytes(),d.retidos,d.expirados,d.reinicios,d.limite_retencao,d.auditorias);
   return ok;
  }

void OnStart()
  {
   fa_testes=0; fa_aprovados=0;
   TotaisEJanelasFA(); EntregaFA(); PrecosEExtremosFA(); ReferenciasFA(); RankingsPeriodosFA(); ComplementosFA();
   PrintFormat("OF04 RESULTADO %d/%d",fa_aprovados,fa_testes);
   int cargas[4]={1000,10000,50000,100000};
   int passou=0;
   for(int i=0;i<4;i++) if(CargaFA(cargas[i])) passou++;
   PrintFormat("OF04 CARGAS %d/4",passou);
  }
