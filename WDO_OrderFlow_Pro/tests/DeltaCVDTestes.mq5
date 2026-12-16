#property version "1.08"
#property description "Verificações determinísticas de Delta e CVD com negócios sintéticos em memória."

#define OnInit IniciarIndicadorCvd
#define OnDeinit EncerrarIndicadorCvd
#define OnCalculate CalcularIndicadorCvd
#define OnTimer TemporizarIndicadorCvd
#define OnChartEvent EventoIndicadorCvd
#include "..\WDO_CVD_Delta.mq5"
#undef OnInit
#undef OnDeinit
#undef OnCalculate
#undef OnTimer
#undef OnChartEvent

const datetime CVD_TESTE=D'2026.12.15 09:00';
const long CVD_T=(long)CVD_TESTE*1000;
int testes_cvd,aprovados_cvd,cargas_cvd;

void ConfereCvd(string caso,bool ok)
  {
   testes_cvd++;
   if(ok) aprovados_cvd++;
   PrintFormat("OF05 %02d %s | %s",testes_cvd,ok ? "OK" : "FALHOU",caso);
  }

class CEnsaioCvd
  {
public:
   CDeltaCVD fluxo;
   CSerieCvd grafico;
   CSessoesCvd horarios;
   PropriedadesFluxo p;
   ContinuidadeFluxo cont;
   LacunaFluxo lacuna;
   EventoFluxo eventos[];
   long id;
   void Preparar(int capacidade=32,int n=14,datetime inicio=D'2026.12.15 09:00',ENUM_TIMEFRAMES tf=PERIOD_M1)
     {
      p.nome="WDO-TESTE"; p.grade=0.5; p.vencimento=0;
      fluxo.Configurar(p,tf,capacidade);
      horarios.Limpar(0,CvdSessaoManual);
      for(int i=0;i<7;i++) horarios.Intervalo(i,9*3600,19*3600);
      datetime tempos[];
      ArrayResize(tempos,n);
      for(int i=0;i<n;i++) tempos[i]=inicio+i*PeriodSeconds(tf);
      grafico.Definir(tempos,n,n,tf);
      ZeroMemory(cont); ZeroMemory(lacuna); id=0; ArrayResize(eventos,0);
      cont.segmento=1; cont.inicio_msc=(long)inicio*1000; cont.estado=OFConsistente;
     }
   void Negocio(long ms,double volume,LadoNegocio lado,bool historico=false,bool valido=true,double preco=5808)
     {
      int n=ArraySize(eventos);
      ArrayResize(eventos,n+1,128);
      ZeroMemory(eventos[n]);
      eventos[n].id=++id; eventos[n].segmento=cont.segmento; eventos[n].simbolo=p.nome;
      eventos[n].bruto.time=(datetime)(ms/1000); eventos[n].bruto.time_msc=ms; eventos[n].bruto.last=preco;
      eventos[n].lado=lado; eventos[n].volume=volume; eventos[n].valido=valido; eventos[n].historico=historico;
     }
   void Delta(long ms,double valor)
     { if(valor>=0) Negocio(ms,valor,Comprador); else Negocio(ms,-valor,Vendedor); }
   void Entregar(long ate,bool confirmada=true,long pendentes=0,long relogio=0,bool limpar=true)
     {
      cont.estabilizado_ate=ate; cont.confirmado_ate=ate; cont.confirmado=confirmada;
      fluxo.ProcessarLote(eventos,ArraySize(eventos),id+pendentes,cont,confirmada,lacuna,grafico,horarios,relogio);
      if(limpar) ArrayResize(eventos,0);
     }
   bool Candle(int indice,SCandleCvd &c)
     { return fluxo.PorAbertura(CVD_T+60000*indice,c); }
   void Segmento(long de,long ate)
     {
      cont.segmento++; cont.inicio_msc=ate+1;
      lacuna.segmento=cont.segmento; lacuna.de=de; lacuna.ate=ate;
     }
  };

bool PertoCvd(double a,double b) { return MathAbs(a-b)<1e-8; }

bool DeltaEh(CEnsaioCvd &x,int indice,double esperado)
  {
   SCandleCvd c;
   return x.Candle(indice,c) && c.Delta().disponivel && c.Delta().valor==esperado;
  }

bool SaldoEh(CEnsaioCvd &x,AncoraDeltaCvd a,double esperado,bool parcial=false)
  {
   SSaldoCvd s;
   x.fluxo.Saldo(a,s);
   return s.disponivel && s.valor==esperado && s.parcial==parcial;
  }

void TestesMatematicaCvd()
  {
   CEnsaioCvd x;
   x.Preparar();
   x.Negocio(CVD_T+5,150,Comprador);
   x.Negocio(CVD_T+5,50,Vendedor);
   x.Negocio(CVD_T+60005,50,Comprador);
   x.Negocio(CVD_T+60005,150,Vendedor);
   x.Negocio(CVD_T+120005,100,Comprador);
   x.Negocio(CVD_T+120005,100,Vendedor);
   x.Negocio(CVD_T+180005,100,Comprador);
   x.Negocio(CVD_T+180005,80,Vendedor);
   x.Negocio(CVD_T+180005,20,Ambiguo);
   x.Negocio(CVD_T+180005,10,SemAgressor);
   x.Entregar(CVD_T+299999);
   SCandleCvd c;
   ConfereCvd("Delta positivo e percentual",DeltaEh(x,0,100) && x.Candle(0,c) &&
              c.totais.DeltaPct().valor==50 && c.totais.Classificado()==200);
   ConfereCvd("Delta negativo e percentual",DeltaEh(x,1,-100) && x.Candle(1,c) &&
              c.totais.DeltaPct().valor==-50 && c.cvd[POR_SEGMENTO].fechamento==0);
   ConfereCvd("Delta neutro e percentual zero válido",DeltaEh(x,2,0) && x.Candle(2,c) &&
              c.totais.DeltaPct().disponivel && c.totais.DeltaPct().valor==0);
   ConfereCvd("Ambíguo e desconhecido são mantidos separados e a classificação é insuficiente",
              DeltaEh(x,3,20) && x.Candle(3,c) && c.totais.Total()==210 &&
              c.totais.Classificado()==180 && c.totais.ambiguo==20 && c.totais.desconhecido==10 &&
              PertoCvd(c.totais.CoberturaVolume().valor,85.7142857142857) &&
              PertoCvd(c.totais.DeltaPct().valor,11.1111111111111) && c.classificacao==CvdClasseInsuficiente);
   ConfereCvd("Sem negócios com cobertura, Delta zero e CVD anterior",DeltaEh(x,4,0) && x.Candle(4,c) &&
              c.cobertura==CvdVazio && !c.totais.DeltaPct().disponivel && c.cvd[POR_SEGMENTO].fechamento==20);
   ConfereCvd("Sem cobertura, sem zero artificial",!x.Candle(5,c));

   CEnsaioCvd y;
   y.Preparar(3);
   double deltas[4]={100,-40,70,-20}, esperados[4]={100,60,130,110};
   bool acumula=true,equacao=true;
   for(int i=0;i<4;i++)
     {
      y.Delta(CVD_T+i*60000+1,deltas[i]);
      y.Entregar(CVD_T+i*60000+31000);
      bool existe=y.Candle(i,c);
      acumula&=existe && c.cvd[POR_SEGMENTO].fechamento==esperados[i] && SaldoEh(y,POR_SEGMENTO,esperados[i]);
      equacao&=existe && c.cvd[POR_SEGMENTO].fechamento-c.cvd[POR_SEGMENTO].abertura==c.Delta().valor;
     }
   ConfereCvd("Acumulados +100, +60, +130 e +110",acumula && equacao);
   ConfereCvd("Retenção descarta candle, preserva acumulado",!y.Candle(0,c) && SaldoEh(y,POR_SEGMENTO,110));
   y.Delta(CVD_T+181000,-220); y.Entregar(CVD_T+220000);
   ConfereCvd("Atualização intrabar usa só os IDs novos",DeltaEh(y,3,-240) && SaldoEh(y,POR_SEGMENTO,-110));

   y.Preparar();
   double negativos[3]={-100,30,-50}, acumulado[3]={-100,-70,-120};
   bool negativos_ok=true;
   for(int i=0;i<3;i++)
     {
      y.Delta(CVD_T+60000*i+1,negativos[i]); y.Entregar(CVD_T+60000*i+2);
      negativos_ok&=SaldoEh(y,POR_SEGMENTO,acumulado[i]);
     }
   ConfereCvd("CVD assinado -100, -70, -120",negativos_ok);
   y.Delta(CVD_T+120003,120); y.Entregar(CVD_T+179999);
   ConfereCvd("Retorno do CVD a zero válido",SaldoEh(y,POR_SEGMENTO,0));

   y.Preparar();
   y.Negocio(CVD_T+1,25,Ambiguo);
   y.Negocio(CVD_T+2,20,SemAgressor);
   y.Entregar(CVD_T+59999);
   ConfereCvd("Sem agressor classificado, Delta e percentual indisponíveis",y.Candle(0,c) &&
              !c.Delta().disponivel && !c.totais.DeltaPct().disponivel && c.totais.Total()==45);
  }

void TestesTempoCvd()
  {
   CEnsaioCvd x;
   x.Preparar();
   x.cont.inicio_msc=CVD_T-2000;
   x.Delta(CVD_T-1,13);
   x.Delta(CVD_T,40);
   x.Delta(CVD_T+59900,-30);
   x.Delta(CVD_T+60000,9);
   x.Delta(CVD_T+60000,9);
   x.Entregar(CVD_T+60100,true,0,CVD_T+60450,false);
   SCandleCvd c;
   SDadosCvd d;
   x.fluxo.Dados(d);
   ConfereCvd("Antes da abertura sem candle e abertura inclusiva",d.sem_candle==1 && DeltaEh(x,0,10));
   ConfereCvd("Fim exclusivo e publicação atrasada pertencem ao candle de execução",
              x.Candle(0,c) && c.totais.ultimo==CVD_T+59900 && c.estado==CvdEstabilizado &&
              DeltaEh(x,1,18));
   ConfereCvd("IDs distintos preservam dois negócios idênticos no mesmo milissegundo",
              x.Candle(1,c) && c.totais.negocios==2 && c.totais.no_primeiro==2 && c.totais.no_ultimo==2);
   x.Entregar(CVD_T+61000);
   ConfereCvd("Sobreposição de IDs ignora duplicatas",DeltaEh(x,0,10) && DeltaEh(x,1,18) && SaldoEh(x,POR_SEGMENTO,41));

   x.Preparar();
   x.Delta(CVD_T+50,100); x.Delta(CVD_T+50,-80); x.Delta(CVD_T+55,-40);
   x.Entregar(CVD_T+650);
   ConfereCvd("Extremos por grupo de timestamp, sem inventar pico intramilissegundo",
              x.Candle(0,c) && c.extremos && c.extremos_validos && c.maxima_segmento==20 && c.minima_segmento==-20);
   CEnsaioCvd y;
   y.Preparar();
   y.Delta(CVD_T+50,-80); y.Delta(CVD_T+50,100); y.Delta(CVD_T+55,-40);
   y.Entregar(CVD_T+650);
   SCandleCvd repeticao;
   ConfereCvd("Reordenação intramilissegundo conserva volumes, CVD e extremos",
              y.Candle(0,repeticao) && repeticao.maxima_segmento==c.maxima_segmento &&
              repeticao.minima_segmento==c.minima_segmento && repeticao.Delta().valor==c.Delta().valor);

   x.Preparar(32,3,CVD_TESTE,PERIOD_M2);
   x.Delta(CVD_T+119999,-5); x.Delta(CVD_T+120000,7); x.Entregar(CVD_T+121000);
   ConfereCvd("Mudança de timeframe usa a nova série, exclui o fim e reinicia a amostra",
              x.fluxo.Timeframe()==PERIOD_M2 && DeltaEh(x,0,-5) && !x.Candle(1,c) && DeltaEh(x,2,7));
   ConfereCvd("M1/M2/M3/M5/M15/M30/H1 suportados, H2 indisponível",
              TimeframeCvd(PERIOD_M1) && TimeframeCvd(PERIOD_M2) && TimeframeCvd(PERIOD_M3) &&
              TimeframeCvd(PERIOD_M5) && TimeframeCvd(PERIOD_M15) && TimeframeCvd(PERIOD_M30) &&
              TimeframeCvd(PERIOD_H1) && !TimeframeCvd(PERIOD_H2));

   x.Preparar();
   datetime esparso[]={CVD_TESTE,CVD_TESTE+120,CVD_TESTE+180};
   x.grafico.Definir(esparso,3,8,PERIOD_M1);
   x.Delta(CVD_T+1,4); x.Delta(CVD_T+60001,6); x.Delta(CVD_T+120001,10);
   x.Entregar(CVD_T+180010);
   ConfereCvd("Sem candle na série, sem candle artificial e saldo por ID preservado",
              !x.Candle(1,c) && DeltaEh(x,2,10) && SaldoEh(x,POR_SEGMENTO,20));
   datetime reparado[]={CVD_TESTE,CVD_TESTE+60,CVD_TESTE+120,CVD_TESTE+180};
   x.grafico.Definir(reparado,4,8,PERIOD_M1);
   x.Entregar(CVD_T+190000);
   ConfereCvd("Carga posterior da série remapeia por abertura sem recontar negócios",
              x.grafico.Shift(CVD_T)==3 && DeltaEh(x,2,10) && !x.Candle(1,c) && SaldoEh(x,POR_SEGMENTO,20));
  }

void TestesSessaoCvd()
  {
   CEnsaioCvd x;
   x.Preparar();
   SSessaoCvd s;
   ConfereCvd("Pré-abertura não escolhe o pregão anterior",!x.horarios.Resolver(CVD_T-1000,false,s));
   datetime anteriores[]={D'2026.12.14 18:28',CVD_TESTE,CVD_TESTE+60};
   x.grafico.Definir(anteriores,3,32,PERIOD_M1);
   x.cont.inicio_msc=(long)D'2026.12.14 18:28:00'*1000;
   x.Negocio((long)D'2026.12.14 18:28:07'*1000+695,500,Comprador,true);
   x.Negocio(CVD_T+10,80,Vendedor);
   x.Entregar(CVD_T+119999);
   SDadosCvd d;
   x.fluxo.Dados(d);
   ConfereCvd("15/12 às 07:11:40: negócios da véspera de 18:28:07.695 excluídos da sessão de 15/12",
              SaldoEh(x,POR_SESSAO,-80) && SaldoEh(x,POR_SEGMENTO,420) && d.excluidos_sessao==1 && d.da_base==1);
   SCandleCvd anterior,atual;
   ConfereCvd("Primeira barra de nova sessão separa as linhas inclusive com segmento inalterado",
              x.fluxo.PorAbertura((long)anteriores[0]*1000,anterior) && x.Candle(0,atual) &&
              atual.segmento==anterior.segmento && atual.quebra && !MostrarLinhaCvd(atual,POR_SESSAO,true));

   x.Preparar();
   x.cont.inicio_msc=CVD_T+30000;
   x.Delta(CVD_T+31500,80); x.Entregar(CVD_T+59999);
   SCandleCvd c;
   ConfereCvd("Inicialização após abertura, primeiro timestamp e saldo parcial",
              SaldoEh(x,POR_SESSAO,80,true) && x.Candle(0,c) && c.cobertura==CvdParcial && c.totais.primeiro==CVD_T+31500);
   ConfereCvd("Fim exclusivo preserva a sessão selecionada para consulta após o fechamento",
              !x.horarios.Resolver(CVD_T+10*3600000,true,s) && x.horarios.Resolver(CVD_T+10*3600000,false,s) && !s.negociando);

   x.horarios.Limpar(0,CvdSessaoManual);
   x.horarios.Intervalo(2,22*3600,2*3600);
   long noite=(long)D'2026.12.15 22:00'*1000, madrugada=(long)D'2026.12.16 01:00'*1000;
   ConfereCvd("Sessão cruzando meia-noite conserva ID da data de abertura",
              x.horarios.Resolver(madrugada,true,s) && s.inicio==noite && s.fim==noite+4*3600000);
   ConfereCvd("Horários usam o relógio do mercado, sem aplicar fuso local",
              !x.horarios.Resolver(noite-3*3600000,true,s) && x.horarios.Resolver(noite,true,s));
   x.horarios.Intervalo(3,1*3600,5*3600);
   ConfereCvd("Janelas concorrentes de dias diferentes tornam a sessão indisponível",
              x.horarios.Negociacao(madrugada-1000,s) && !x.horarios.Negociacao(madrugada,s));

   x.horarios.Limpar(0,CvdSessaoTerminal);
   x.horarios.Intervalo(2,9*3600,12*3600);
   x.horarios.Intervalo(2,13*3600,18*3600);
   ConfereCvd("Intervalo intradiário preserva a âncora entre os dois turnos",
              x.horarios.Resolver(CVD_T+4*3600000,true,s) && s.inicio==CVD_T && s.de==CVD_T+4*3600000 &&
              x.horarios.Resolver(CVD_T+3*3600000,false,s) && !s.negociando && s.inicio==CVD_T);
   x.horarios.Excecao(CVD_TESTE,11*3600,14*3600);
   ConfereCvd("Horário especial substitui o calendário semanal na data informada",
              !x.horarios.Resolver(CVD_T,true,s) && x.horarios.Resolver(CVD_T+2*3600000,true,s) &&
              s.inicio==CVD_T+2*3600000 && s.fonte==CvdSessaoManual);
   x.horarios.Limpar(0,CvdSessaoTerminal);
   ConfereCvd("Sessão automática indisponível sem grade",!x.horarios.Resolver(CVD_T,true,s));
   x.horarios.Excecao(CVD_TESTE,-1,-1);
   ConfereCvd("Exceção de fechamento informada pelo usuário",!x.horarios.Resolver(CVD_T+3600000,false,s));
   x.horarios.Limpar(CVD_TESTE+60,CvdSessaoManual);
   x.horarios.Intervalo(2,9*3600,19*3600);
   ConfereCvd("Vencimento efetivo limita a janela da sessão",
              x.horarios.Resolver(CVD_T+59999,true,s) && s.fim==CVD_T+60000 && !x.horarios.Resolver(CVD_T+60000,true,s));
  }

void TestesContinuosCvd()
  {
   CEnsaioCvd x;
   x.Preparar();
   x.Delta(CVD_T+5,100); x.Delta(CVD_T+60010,-40); x.Delta(CVD_T+120010,20);
   x.Entregar(CVD_T+120020);
   x.Segmento(CVD_T+120021,CVD_T+179999);
   x.Delta(CVD_T+180010,-30); x.Entregar(CVD_T+239999);
   SCandleCvd a,b,c,d;
   ConfereCvd("CVD anterior preservado e novo segmento inicia em -30",
              x.Candle(0,a) && x.Candle(1,b) && x.Candle(2,c) && x.Candle(3,d) &&
              a.cvd[POR_SEGMENTO].fechamento==100 && b.cvd[POR_SEGMENTO].fechamento==60 &&
              c.lacuna && c.cobertura==CvdLacuna && d.cvd[POR_SEGMENTO].fechamento==-30 && d.quebra);
   ConfereCvd("Sessão e RESET retêm saldo observado parcial após interrupção",
              SaldoEh(x,POR_SESSAO,50,true) && SaldoEh(x,DESDE_RESET,50,true) && SaldoEh(x,POR_SEGMENTO,-30));
   ConfereCvd("Linha interrompida na faixa afetada e na primeira barra recuperada",
              MostrarLinhaCvd(b,POR_SEGMENTO,true) && !MostrarLinhaCvd(c,POR_SEGMENTO,true) && !MostrarLinhaCvd(d,POR_SEGMENTO,true));

   x.Segmento(CVD_T+240000,CVD_T+240005); x.Delta(CVD_T+240010,15); x.Entregar(CVD_T+240080);
   x.Segmento(CVD_T+240081,CVD_T+240090); x.Delta(CVD_T+240091,-6); x.Entregar(CVD_T+299999);
   ConfereCvd("Interrupções consecutivas e dois segmentos no mesmo candle",
              x.Candle(4,c) && c.segmento==3 && c.ultimo_segmento==4 && c.lacuna &&
              c.Delta().valor==9 && !MostrarLinhaCvd(c,POR_SEGMENTO,true) && SaldoEh(x,POR_SEGMENTO,-6));

   x.Preparar();
   x.Delta(CVD_T+1,5); x.Entregar(CVD_T+59999);
   x.Delta(CVD_T+60001,7); x.Entregar(CVD_T+119999);
   InclusaoTardiaFluxo e={};
   e.id=1; e.segmento=1; e.msc=CVD_T+1; e.de=e.msc; e.ate=e.msc; e.volume=99;
   x.fluxo.Evidencia(e);
   ConfereCvd("Evidência anterior à publicação não revisa o candle",
              x.Candle(0,c) && !c.revisao && SaldoEh(x,POR_SEGMENTO,12));
   e.apos=true; e.id=2;
   x.fluxo.Evidencia(e); x.fluxo.Evidencia(e);
   SDadosCvd estado;
   x.fluxo.Dados(estado);
   ConfereCvd("Evidência tardia repetida revisa qualidade, preserva o saldo e marca o sufixo dependente",
              estado.inclusoes==1 && x.Candle(0,c) && c.revisao && c.Delta().valor==5 &&
              x.Candle(1,d) && d.cvd[POR_SEGMENTO].parcial && !MostrarLinhaCvd(c,POR_SEGMENTO,true) &&
              SaldoEh(x,POR_SEGMENTO,12,true));
   x.fluxo.Evidencia(e,true);
   x.fluxo.Dados(estado);
   ConfereCvd("Perda de evidências invalida a qualidade da faixa potencialmente atingida",
              estado.evidencias_perdidas==1 && x.Candle(1,d) && d.revisao && DeltaEh(x,1,7));

   x.Preparar();
   x.Delta(CVD_T+500,8); x.Entregar(CVD_T+59999,true,1,CVD_T+61200);
   x.fluxo.Dados(estado);
   ConfereCvd("Consumidor atrasado limita fronteira antes do grupo e sinaliza leitura parcial",
              estado.pendentes==1 && estado.fronteira==CVD_T+499 && x.Candle(0,c) &&
              c.estado==CvdAguardando && c.cobertura==CvdParcial);
   x.Delta(CVD_T+500,-2); x.Entregar(CVD_T+60000);
   ConfereCvd("Último ID recuperado finaliza o candle sem recontar",x.Candle(0,c) && c.estado==CvdEstabilizado &&
              c.cobertura==CvdCoberto && c.Delta().valor==6 && SaldoEh(x,POR_SEGMENTO,6));
   x.id+=4;
   x.Delta(CVD_T+60009,-9); x.Entregar(CVD_T+119999);
   x.fluxo.Dados(estado);
   ConfereCvd("Perda efetiva por lacuna de IDs informa a faixa e retém saldo observado",
              estado.perdidos==4 && estado.perda_id_de==3 && estado.perda_id_ate==6 &&
              SaldoEh(x,POR_SEGMENTO,-3,true) && x.Candle(1,c) && c.lacuna);

   x.Preparar();
   x.Delta(CVD_T+1,500); x.Entregar(CVD_T+59999);
   x.fluxo.Reiniciar(x.id,0,CVD_T+60000);
   x.Segmento(CVD_T+59999,CVD_T+60000);
   x.Delta(CVD_T+60000,200); x.Delta(CVD_T+60001,-50); x.Entregar(CVD_T+120000);
   x.fluxo.Dados(estado);
   ConfereCvd("RESET exclui ID anterior e publicação tardia na borda temporal",
              estado.antes_reset==1 && !x.Candle(0,c) && DeltaEh(x,1,-50) && SaldoEh(x,DESDE_RESET,-50));

   x.cont.estado=OFDesconectado;
   x.Entregar(CVD_T+240000,false);
   x.fluxo.Dados(estado);
   ConfereCvd("Desconexão não avança fronteira pelo relógio nem cria zero",
              estado.estado==OFDesconectado && estado.fronteira==CVD_T+120000 && !x.Candle(2,c));
   x.cont.estado=OFConsistente;
   x.Entregar(CVD_T+179999);
   ConfereCvd("Reconexão e ausência confirmada preservam o saldo e liberam zero",
              x.Candle(2,c) && c.cobertura==CvdVazio && c.Delta().valor==0 && SaldoEh(x,DESDE_RESET,-50));
  }

class CFonteCvdTeste : public CFonteTicks
  {
public:
   MqlTick origem[];
   void Negocio(long ms,double qtd)
     {
      int n=ArraySize(origem);
      ArrayResize(origem,n+1,16);
      ZeroMemory(origem[n]);
      origem[n].time=(datetime)(ms/1000); origem[n].time_msc=ms; origem[n].last=5808;
      origem[n].flags=TICK_FLAG_VOLUME|TICK_FLAG_BUY; origem[n].volume_real=qtd;
     }
   virtual int Copiar(string ativo,long de,long ate,int limite,MqlTick &saida[],int &erro,bool &sinc)
     {
      erro=0; sinc=true;
      int n=0;
      ArrayResize(saida,limite);
      for(int i=0;i<ArraySize(origem) && n<limite;i++)
         if(origem[i].time_msc>=de && origem[i].time_msc<=ate)
            saida[n++]=origem[i];
      return n;
     }
  };

void TesteMotorCvd()
  {
   CEnsaioCvd x;
   x.Preparar();
   CFonteCvdTeste fonte;
   COrderFlowEngine captura_teste;
   ConfigFluxo op={16,16,2000,30000,2,10,0,500};
   captura_teste.Configurar(op,x.p);
   fonte.Negocio(CVD_T,1);
   captura_teste.AtualizarCom(fonte,CVD_T,true,true,false,1000);
   fonte.Negocio(CVD_T+200,5);
   captura_teste.AtualizarCom(fonte,CVD_T+200,true,true,false,1100);
   x.fluxo.Processar(captura_teste,x.grafico,x.horarios,CVD_T+200);
   SSaldoCvd saldo;
   x.fluxo.Saldo(POR_SEGMENTO,saldo);
   ConfereCvd("Motor real do teste publica apenas depois da estabilização",!saldo.disponivel);
   fonte.Negocio(CVD_T+200,5);
   captura_teste.AtualizarCom(fonte,CVD_T+200,true,true,false,1300);
   captura_teste.AtualizarCom(fonte,CVD_T+200,true,true,false,1850);
   x.fluxo.Processar(captura_teste,x.grafico,x.horarios,CVD_T+850);
   SDadosCvd dados_teste;
   x.fluxo.Dados(dados_teste);
   ConfereCvd("Inclusão anterior à publicação mantém multiplicidade e buffer cheio sem perda",
              captura_teste.Ocupacao()==2 && dados_teste.processados==2 && dados_teste.perdidos==0 &&
              SaldoEh(x,POR_SEGMENTO,10));
   for(int i=1;i<=4;i++) fonte.Negocio(CVD_T+200+10*i,i);
   captura_teste.AtualizarCom(fonte,CVD_T+300,true,true,false,1900);
   captura_teste.AtualizarCom(fonte,CVD_T+300,true,true,false,2500);
   x.fluxo.Processar(captura_teste,x.grafico,x.horarios,CVD_T+1500);
   x.fluxo.Dados(dados_teste);
   ConfereCvd("Sobrescrita real, sem atribuir aos IDs já consumidos",
              dados_teste.perdidos==2 && dados_teste.perda_id_de==3 && dados_teste.perda_id_ate==4 &&
              SaldoEh(x,POR_SEGMENTO,17,true));

   fonte.Negocio(CVD_T+400,9);
   captura_teste.AtualizarCom(fonte,CVD_T+400,true,true,false,2600);
   long antes=0; double vol=0;
   captura_teste.TotaisProvisorios(antes,vol);
   long primeiro_id,ultimo_id;
   captura_teste.NovaAmostra();
   captura_teste.LimitesEstabilizados(primeiro_id,ultimo_id);
   x.fluxo.Reiniciar(ultimo_id,captura_teste.UltimoIdInclusao(),CVD_T+400);
   captura_teste.AtualizarCom(fonte,CVD_T+400,true,true,false,2700);
   fonte.Negocio(CVD_T+500,11);
   captura_teste.AtualizarCom(fonte,CVD_T+500,true,true,false,2800);
   captura_teste.AtualizarCom(fonte,CVD_T+500,true,true,false,3500);
   x.fluxo.Processar(captura_teste,x.grafico,x.horarios,CVD_T+1500);
   ConfereCvd("RESET descarta provisórios da geração anterior na captura real",antes>0 && SaldoEh(x,DESDE_RESET,11));
  }

void TestesApresentacaoCvd()
  {
   ArrayResize(b_delta,3);
   ArrayResize(b_pct,3);
   ArrayResize(b_compra,3);
   ArrayResize(b_venda,3);
   ArrayResize(b_sem,3);
   ArrayResize(b_total,3);
   ArrayResize(b_sessao,3);
   ArrayResize(b_segmento,3);
   ArrayResize(b_reset,3);
   ArrayResize(b_id,3);
   ArrayResize(b_cobertura,3);
   ArrayResize(b_classe,3);
   ArrayResize(b_estado,3);
   ArrayResize(b_interrupcao,3);
   ArrayResize(b_sessao_parcial,3);
   ArrayResize(b_segmento_parcial,3);
   ArrayResize(b_reset_parcial,3);
   ArrayResize(b_sessao_id,3);
   ArrayResize(b_revisao,3);
   ArrayResize(g_hist,3);
   ArrayResize(g_cor,3);
   ArrayResize(g_cvd_a,3);
   ArrayResize(g_cvd_b,3);
   ArrayResize(g_venda,3);
   ArrayResize(g_sem,3);
   ArrayResize(g_marca,3);
   ArrayResize(g_zero,3);
   CEnsaioCvd x;
   x.Preparar();
   x.Delta(CVD_T+1,25); x.Delta(CVD_T+60001,-35);
   x.Negocio(CVD_T+120001,4,Comprador); x.Negocio(CVD_T+120001,4,Vendedor);
   x.Entregar(CVD_T+179999);
   SCandleCvd c;
   modo_visual=DELTA_HISTOGRAMA;
   x.Candle(0,c); Preencher(0,c,true);
   x.Candle(1,c); Preencher(1,c,true);
   x.Candle(2,c); Preencher(2,c,true);
   ConfereCvd("Buffers preservam histograma positivo, negativo e marcador de Delta zero",
              g_hist[0]==25 && g_cor[0]==0 && g_hist[1]==-35 && g_cor[1]==1 && b_delta[2]==0 && g_zero[2]==0);
   modo_visual=CVD_LINHA; ancora_visual=POR_SEGMENTO;
   x.Candle(1,c); Preencher(1,c,true);
   ConfereCvd("Linha e buffer público preservam CVD negativo",
              b_segmento[1]==-10 && (g_cvd_a[1]==-10 || g_cvd_b[1]==-10));
   c.quebra=true; Preencher(1,c,true);
   ConfereCvd("Ponto de ruptura marcado com ambas as linhas vazias",
              b_interrupcao[1]==1 && g_marca[1]==-10 && g_cvd_a[1]==EMPTY_VALUE && g_cvd_b[1]==EMPTY_VALUE);
   c.quebra=false; c.cvd[POR_SEGMENTO].fechamento=0; Preencher(1,c,true);
   ConfereCvd("CVD zero continua válido e ausência usa EMPTY_VALUE",
              b_segmento[1]==0 && (g_cvd_a[1]==0 || g_cvd_b[1]==0));
   LimparBarra(2);
   ConfereCvd("Reposição dos buffers após reinicialização gráfica preserva diferença entre zero e N/D",
              b_delta[2]==EMPTY_VALUE && b_segmento[2]==EMPTY_VALUE && b_segmento[1]==0);
   modo_visual=AGRESSAO_VOLUME;
   x.Candle(1,c); Preencher(1,c,true);
   ConfereCvd("Venda em magnitude positiva para consumidores, eixo gráfico abaixo de zero",
              b_venda[1]==35 && g_venda[1]==-35);
   modo_visual=DELTA_PERCENTUAL;
   Preencher(1,c,true);
   ConfereCvd("Percentual preservado na escala entre -100 e +100",g_hist[1]==-100 && b_pct[1]==-100);

   CEnsaioCvd independente;
   independente.Preparar();
   independente.Delta(CVD_T+1,17); independente.Entregar(CVD_T+1000);
   x.fluxo.Reiniciar(x.id,0,CVD_T+179999);
   ConfereCvd("Instâncias têm cursores, RESET e saldos independentes",SaldoEh(independente,POR_SEGMENTO,17) &&
              !x.Candle(0,c) && LarguraPainelCvd(168)==156 && LarguraPainelCvd(680)==530);

   x.Preparar();
   cvd.Configurar(x.p,PERIOD_M1,3);
   datetime tempos[]={CVD_TESTE,CVD_TESTE+60,CVD_TESTE+120};
   double precos[3]={};
   long volumes[3]={};
   int spreads[3]={};
   modo_visual=DELTA_HISTOGRAMA;
   CalcularIndicadorCvd(3,0,tempos,precos,precos,precos,precos,volumes,volumes,spreads);
   x.Delta(CVD_T+1,4); x.Delta(CVD_T+60001,-12);
   x.cont.estabilizado_ate=CVD_T+119999;
   cvd.ProcessarLote(x.eventos,2,2,x.cont,true,x.lacuna,serie_grafico,x.horarios);
   CalcularIndicadorCvd(3,0,tempos,precos,precos,precos,precos,volumes,volumes,spreads);
   SDadosCvd fotografia;
   cvd.Dados(fotografia);
   ConfereCvd("prev_calculated zero repinta por abertura e preserva o cursor da captura",
              b_delta[2]==4 && b_delta[1]==-12 && b_delta[0]==EMPTY_VALUE &&
              fotografia.id==2 && fotografia.processados==2);
  }

void ConferirAmostrasCvd()
  {
   CEnsaioCvd x;
   x.Preparar();
   x.Negocio(CVD_T+10000,27,Comprador,false,true,5808.5);
   x.Negocio(CVD_T+11000,375,Comprador);
   x.Negocio(CVD_T+12000,1236,Vendedor);
   x.Negocio(CVD_T+13000,9,Vendedor,false,true,5807.5);
   x.Entregar(CVD_T+20000);
   SCandleCvd c;
   ConfereCvd("Amostra real de 10s agregada em faixa equivalente: 402, 1245, 1647, -843 e -51,18397%",
              x.Candle(0,c) && c.totais.compra==402 && c.totais.venda==1245 && c.totais.Total()==1647 &&
              c.Delta().valor==-843 && PertoCvd(c.totais.DeltaPct().valor,-100.0*843/1647));
   x.Preparar();
   x.cont.inicio_msc=CVD_T+1;
   x.Negocio(CVD_T+1000,722806,Comprador); x.Negocio(CVD_T+2000,697546,Vendedor);
   x.Negocio(CVD_T+3000,2440,Ambiguo);
   x.Entregar(CVD_T+59999);
   ConfereCvd("Saldo longo +25260 é observado, com sessão explicitamente parcial",
              SaldoEh(x,POR_SESSAO,25260,true) && DeltaEh(x,0,25260));
  }

bool CargaCvd(int n)
  {
   CEnsaioCvd x;
   x.Preparar(32,1600);
   double esperado=0;
   ulong inicio=GetMicrosecondCount(),pico=0;
   long t=CVD_T,puladas=0;
   for(int i=0;i<n;i++)
     {
      t=CVD_T+(long)(i/2)*1750;
      if(i>0 && i%10000==0)
        {
         x.Entregar(t-1751);
         x.Segmento(t-1750,t-1);
         if(i%20000==0)
           {
            x.id+=2; puladas+=2;
            InclusaoTardiaFluxo e={};
            e.id=i; e.apos=true; e.segmento=x.cont.segmento-1; e.msc=t-1800; e.de=e.msc; e.ate=e.msc;
            x.fluxo.Evidencia(e);
           }
        }
      double v=i%3==0 ? -3 : 2;
      x.Delta(t,v); esperado+=v;
      if(i%256==255 || i==n-1)
        {
         ulong antes=GetMicrosecondCount();
         x.Entregar(t,true,0,t);
         pico=MathMax(pico,GetMicrosecondCount()-antes);
        }
     }
   ulong total=GetMicrosecondCount()-inicio;
   SDadosCvd d;
   SSaldoCvd s;
   SMedicoesCvd m;
   x.fluxo.Dados(d); x.fluxo.Saldo(DESDE_RESET,s); x.fluxo.Medicoes(m);
   int retidos=(int)(x.fluxo.Ultimo()-x.fluxo.Primeiro()+1);
   bool identidades=true;
   SCandleCvd c;
   for(long i=x.fluxo.Primeiro();i<=x.fluxo.Ultimo();i++)
      if(x.fluxo.Consultar(i,c))
         identidades&=c.totais.compra+c.totais.venda+c.totais.SemClassificacao()==c.totais.Total() &&
                      (!c.totais.DeltaPct().disponivel || MathAbs(c.totais.DeltaPct().valor)<=100);
   bool ok=d.processados==n && d.perdidos==puladas && d.pendentes==0 && s.disponivel &&
           s.valor==esperado && retidos<=32 && (n<10000 || x.fluxo.Primeiro()>1) && identidades;
   PrintFormat("OF05 CARGA %d %s | total %.3f ms | %.3f us/negócio | pico incremental %.3f ms | lote médio %.3f ms | memória CVD %I64d B | retidos %d | perdas %I64d",
               n,ok ? "OK" : "FALHOU",total/1000.0,(double)total/n,pico/1000.0,m.lote.Media()/1000.0,
               x.fluxo.Bytes(),retidos,d.perdidos);
   return ok;
  }

void OnStart()
  {
   testes_cvd=0; aprovados_cvd=0; cargas_cvd=0;
   TestesMatematicaCvd(); TestesTempoCvd(); TestesSessaoCvd(); TestesContinuosCvd();
   TesteMotorCvd(); TestesApresentacaoCvd(); ConferirAmostrasCvd();
   int tamanhos[4]={1000,10000,50000,100000};
   for(int i=0;i<4;i++) if(CargaCvd(tamanhos[i])) cargas_cvd++;
   PrintFormat("OF05 RESULTADO %d/%d",aprovados_cvd,testes_cvd);
   PrintFormat("OF05 CARGAS %d/4",cargas_cvd);
  }

