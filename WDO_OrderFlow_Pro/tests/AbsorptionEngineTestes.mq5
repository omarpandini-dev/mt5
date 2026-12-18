#property description "Ensaios determinísticos do motor de potenciais absorções."

#include "../AbsorptionEngine.mqh"

enum LoteAbsTeste { ComprasTeste, VendasTeste, EquilibradoTeste, BlocoTeste, AvancoTeste,
                    RetornoTeste, AmbiguoTeste, GradeTeste, DoisTeste, TresTeste, SaltoTeste, OrdemTeste };

const long inicio_abs_teste=(long)D'2026.12.16 12:00:00'*1000;
const long centro_abs_teste=11561;
int casos_abs_teste,aprovados_abs_teste,cargas_abs_teste,cargas_ok_abs_teste;

void ChecarAbs(string nome,bool passou)
  {
   casos_abs_teste++;
   if(passou) aprovados_abs_teste++;
   PrintFormat("OF06 %02d %s | %s",casos_abs_teste,passou ? "OK" : "FALHOU",nome);
  }
bool PertoAbs(double a,double b) { return MathAbs(a-b)<1e-7; }

class CEnsaioAbs
  {
public:
   CAbsorptionEngine detector;
   PropriedadesFluxo contrato;
   SAbsConfig cfg;
   ContinuidadeFluxo c;
   LacunaFluxo lacuna;
   EventoFluxo lote[];
   long id,agora,fim_candidato;

   bool Preparar(const SAbsConfig &opcoes)
     {
      cfg=opcoes;
      ZeroMemory(c); ZeroMemory(lacuna); ZeroMemory(contrato);
      contrato.nome="WDO.TESTE"; contrato.grade=0.5;
      id=0; agora=1; fim_candidato=inicio_abs_teste+210000-1;
      c.estado=OFConsistente; c.segmento=1; c.inicio_msc=inicio_abs_teste;
      c.confirmado=true;
      ArrayResize(lote,0);
      if(!detector.Configurar(cfg,contrato)) return false;
      for(int i=0;i<7;i++) if(!detector.IntervaloSessao(i,0,86400)) return false;
      return true;
     }
   bool Padrao()
     {
      SAbsConfig opcoes;
      opcoes.Padrao();
      return Preparar(opcoes);
     }
   void Registro(EventoFluxo &e,long ms,long preco,double volume,LadoNegocio lado,bool valida=true)
     {
      MqlTick tick={};
      tick.last=PrecoDoIndice(preco,contrato.grade)+(valida ? 0.0 : 0.25);
      tick.time_msc=ms; tick.time=(datetime)(ms/1000);
      tick.volume_real=volume;
      tick.flags=TICK_FLAG_LAST|TICK_FLAG_VOLUME;
      if(lado==Comprador || lado==Ambiguo) tick.flags|=TICK_FLAG_BUY;
      if(lado==Vendedor || lado==Ambiguo) tick.flags|=TICK_FLAG_SELL;
      Normalizar(tick,contrato,e);
      e.id=++id; e.segmento=c.segmento;
     }
   void Adicionar(long ms,long preco,double volume,LadoNegocio lado,bool valida=true)
     {
      int i=ArraySize(lote);
      ArrayResize(lote,i+1,AB_LOTE);
      Registro(lote[i],ms,preco,volume,lado,valida);
     }
   void Entregar(long fim,bool confirma=true,long primeiro=1,long ultimo=-1)
     {
      c.estabilizado_ate=fim; c.confirmado_ate=fim+500; c.confirmado=confirma;
      agora+=50;
      detector.ProcessarPublicado(lote,ArraySize(lote),c,confirma,lacuna,ultimo<0 ? id : ultimo,
                                  primeiro,fim+500,(datetime)(fim/1000+7),agora);
     }
   void Avancar(long fim,bool confirma=true)
     {
      ArrayResize(lote,0);
      Entregar(fim,confirma);
     }
   void Aquecer(int n=20,double volume=20,bool alternar=false)
     {
      long bloco=cfg.janela*1000;
      for(int i=0;i<n;i++)
         if(volume>0) Adicionar(inicio_abs_teste+i*bloco+bloco/2,centro_abs_teste,volume+(alternar ? i%2 : 0),Comprador);
      Entregar(inicio_abs_teste+n*bloco-1);
      fim_candidato=inicio_abs_teste+(n+1)*bloco-1;
      ArrayResize(lote,0);
     }
   void Amostra(LoteAbsTeste tipo,long centro=0,long fim=0)
     {
      if(fim==0) fim=fim_candidato;
      if(centro==0) centro=centro_abs_teste;
      long origem=fim-2000;
      for(int i=0;i<10;i++)
        {
         LadoNegocio lado=tipo==VendasTeste ? Vendedor : Comprador;
         if(tipo==EquilibradoTeste && i>=5) lado=Vendedor;
         if(tipo==AmbiguoTeste && i>=6) lado=Ambiguo;
         long p=centro,ms=origem+i*100;
         if(tipo==AvancoTeste) p+=i;
         if(tipo==RetornoTeste && i==8) p+=9;
         if(tipo==DoisTeste) p+=i%2;
         if(tipo==TresTeste) p+=i%3;
         if(tipo==SaltoTeste) p+=2*(i%2);
         if(tipo==OrdemTeste && i==0) { p-=2; ms=origem; }
         if(tipo==OrdemTeste && i==1) ms=origem;
         if(tipo==BlocoTeste) ms=origem;
         Adicionar(ms,p,20,lado,tipo!=GradeTeste || i!=4);
        }
      Entregar(fim);
     }
   bool Ultimo(EstadoAbsorcao estado)
     {
      SAbsEvento e;
      return detector.Ultimo(e) && e.estado==estado;
     }
   bool Bloqueio(int motivo)
     {
      SAbsMetricas m;
      detector.Metricas(m);
      return (m.bloqueios&MascaraAbs(motivo))!=0;
     }
  };

void DeteccaoAbsTeste()
  {
   CEnsaioAbs a;
   SAbsMetricas m;
   SAbsEvento e;
   SAbsDados d;
   ChecarAbs("Configuração padrão válida",a.Padrao());
   a.Aquecer();
   a.Amostra(ComprasTeste);
   a.detector.Metricas(m);
   ChecarAbs("BUY forte com preço parado infere SELL passivo",a.detector.Ultimo(e) &&
             e.origem.agressor==Comprador && e.origem.passivo==Vendedor && e.origem.amplitude==0);
   ChecarAbs("Amplitude e progresso válidos em zero, eficiência com denominador convencional",
             m.tem_progresso && m.progresso_max==0 && m.por_tick.valor==200 && m.por_progresso.valor==200);
   ChecarAbs("Referência anterior, aquecida, com medidas laterais e de frequência",m.referencia.amostras==20 &&
             m.referencia.ultimo_fim<=m.janela.qualidade.de_exclusivo && PertoAbs(m.relativo.valor,10) &&
             m.rel_buy.estado==RelativoDisponivel && m.rel_sell.estado==RelativoZero && m.rel_freq.estado==RelativoDisponivel);
   ChecarAbs("Região de um nível, quantidade por lado e persistência",m.inferior==centro_abs_teste &&
             m.superior==m.inferior && m.concentracao.valor==100 && m.negocios_lado_regiao==10 &&
             m.timestamps_regiao==10 && m.ultima_agressao-m.primeira_agressao==900);
   a.Entregar(a.fim_candidato);
   a.detector.Dados(d);
   ChecarAbs("Reentrega não reconta negócios, janela ou evento",d.negocios==30 && d.avaliacoes==2 && d.candidatos_sell==1);
   a.Avancar(a.fim_candidato+1);
   a.detector.Dados(d);
   ChecarAbs("Janela sobreposta conserva evento e conta duplicata evitada",d.candidatos_sell==1 && d.bloqueios[AbAtivo]==1);

   a.Padrao(); a.Aquecer(); a.Amostra(VendasTeste);
   ChecarAbs("SELL forte com preço parado infere BUY passivo e Delta simétrico",a.detector.Ultimo(e) &&
             e.origem.agressor==Vendedor && e.origem.passivo==Comprador && e.origem.janela.totais.Delta()==-200);

   a.Padrao(); a.Aquecer(); a.Amostra(AvancoTeste);
   ChecarAbs("Forte compra que avança bloqueia amplitude e progresso",a.Bloqueio(AbAmplitude) && a.Bloqueio(AbProgresso));
   a.Padrao(); a.Aquecer();
   for(int i=0;i<10;i++) a.Adicionar(a.fim_candidato-1000+i*10,centro_abs_teste-i,20,Vendedor);
   a.Entregar(a.fim_candidato);
   ChecarAbs("Forte venda que avança também bloqueia",a.Bloqueio(AbAmplitude) && a.Bloqueio(AbProgresso));

   a.Padrao(); a.Aquecer(); a.Amostra(RetornoTeste);
   a.detector.Metricas(m);
   ChecarAbs("Preço retorna, mas a amplitude e a excursão registram a trajetória",a.Bloqueio(AbAmplitude) &&
             m.tem_liquido && m.liquido==0 && m.exc_favoravel_max==9);

   a.Padrao(); a.Aquecer(); a.Amostra(EquilibradoTeste); a.detector.Metricas(m);
   ChecarAbs("Delta válido zero com volume alto e ausência de dominância",a.Bloqueio(AbDominancia) &&
             m.janela.DeltaObservado().disponivel && m.janela.DeltaObservado().valor==0);

   a.Padrao(); a.Aquecer();
   for(int i=0;i<10;i++) a.Adicionar(a.fim_candidato-200+i,centro_abs_teste,2,Comprador);
   a.Entregar(a.fim_candidato);
   ChecarAbs("Dominância extrema e volume absoluto/relativo baixos",a.Bloqueio(AbVolume) && a.Bloqueio(AbRelativo));

   a.Padrao(); a.Aquecer(); a.Amostra(DoisTeste);
   ChecarAbs("Concentração insuficiente em um único nível",a.Bloqueio(AbConcentracao));
   SAbsConfig cfg;
   cfg.Padrao(); cfg.niveis=2;
   a.Preparar(cfg); a.Aquecer(); a.Amostra(DoisTeste);
   ChecarAbs("Dois níveis contíguos e desempate pelo principal de menor preço",a.detector.Ultimo(e) &&
             e.origem.superior-e.origem.inferior==1 && e.origem.principal==centro_abs_teste && e.origem.volume_regiao==200 && e.origem.timestamps_principal==5 && e.origem.timestamps_regiao==10);

   cfg.niveis=3; cfg.progresso=2;
   a.Preparar(cfg); a.Aquecer(); a.Amostra(TresTeste);
   ChecarAbs("Três níveis contíguos na grade real",a.detector.Ultimo(e) && e.origem.superior-e.origem.inferior==2 &&
             e.origem.faixa.negocios==10 && e.origem.janela.AmplitudePontos()==1);
   a.Preparar(cfg); a.Aquecer(); a.Amostra(SaltoTeste);
   ChecarAbs("Níveis separados por preço sem negócios não formam faixa",a.Bloqueio(AbConcentracao));

   a.Padrao(); a.Aquecer();
   a.Adicionar(a.fim_candidato-1,centro_abs_teste,200,Comprador); a.Entregar(a.fim_candidato);
   a.detector.Metricas(m);
   ChecarAbs("Negócio único grande é bloco e não tem persistência",m.bloco && m.timestamps_regiao==1 &&
             a.Bloqueio(AbPersistencia) && a.Bloqueio(AbNegocios));
   a.Padrao(); a.Aquecer(); a.Amostra(BlocoTeste); a.detector.Metricas(m);
   ChecarAbs("Dez negócios idênticos legítimos no mesmo milissegundo mantêm volume e um horário",
             m.janela.totais.negocios==10 && m.janela.totais.compra==200 && m.timestamps==1 &&
             m.timestamps_regiao==1 && a.Bloqueio(AbPersistencia));

   a.Padrao(); a.Aquecer(19); a.Amostra(ComprasTeste); a.detector.Metricas(m);
   ChecarAbs("Referência com 19 amostras e volume relativo indisponível",m.referencia.amostras==19 &&
             !m.referencia.pronta && m.relativo.estado==RelativoAquecendo && a.Bloqueio(AbReferencia));
   a.Padrao(); a.Aquecer(20,0); a.Amostra(ComprasTeste); a.detector.Metricas(m);
   ChecarAbs("Referência aquecida com mediana zero bloqueia divisão",m.referencia.pronta && m.referencia.mediana==0 &&
             m.relativo.estado==RelativoZero && a.Bloqueio(AbReferencia));

   a.Padrao(); a.Aquecer(); a.Amostra(AmbiguoTeste); a.detector.Metricas(m);
   ChecarAbs("Ambiguidade preserva volume total e bloqueia classificação",m.janela.totais.ambiguo==80 &&
             m.janela.totais.Classificado()==120 && a.Bloqueio(AbClassificacao));
   a.Padrao(); a.Aquecer();
   for(int i=0;i<10;i++) a.Adicionar(a.fim_candidato-200+i,centro_abs_teste,20,i==0 ? SemAgressor : Comprador);
   a.Entregar(a.fim_candidato); a.detector.Metricas(m);
   ChecarAbs("Sem lado separado do volume classificado",m.janela.totais.desconhecido==20 && a.Bloqueio(AbClassificacao));
   a.Padrao(); a.Aquecer(); a.Amostra(GradeTeste); a.detector.Metricas(m);
   ChecarAbs("Preço fora da grade invalida a janela",m.janela.totais.invalidos==1 && a.Bloqueio(AbQualidade) && !a.detector.Ultimo(e));

   a.Padrao(); a.Aquecer(); a.Amostra(OrdemTeste); a.detector.Metricas(m);
   ChecarAbs("Grupo inicial com dois preços pode tornar o progresso indeterminado",
             !m.tem_progresso && m.progresso_min==0 && m.progresso_max==2 && a.Bloqueio(AbTemporal));
   a.Padrao(); a.Aquecer();
   for(int i=0;i<10;i++)
     {
      long ms=a.fim_candidato-2000+MathMax(0,i-1)*100;
      a.Adicionar(ms,centro_abs_teste-(i==1 ? 2 : 0),20,Comprador);
     }
   a.Entregar(a.fim_candidato); a.detector.Metricas(m);
   ChecarAbs("Permutar os preços no grupo inicial conserva o bloqueio",m.progresso_max==2 && a.Bloqueio(AbTemporal));

   cfg.Padrao(); cfg.volume=105; cfg.amplitude=1; cfg.progresso=1; cfg.classificacao=100;
   a.Preparar(cfg); a.Aquecer(20,50);
   for(int i=0;i<3;i++) a.Adicionar(a.fim_candidato-1000+i,centro_abs_teste,21,Comprador);
   for(int i=0;i<4;i++) a.Adicionar(a.fim_candidato-800+i,centro_abs_teste,i==0 ? 12 : 11,Vendedor);
   for(int i=0;i<3;i++) a.Adicionar(a.fim_candidato-700+i,centro_abs_teste+1,14,Comprador);
   a.Entregar(a.fim_candidato); a.detector.Metricas(m);
   ChecarAbs("Igualdade nos limiares é aceita com fonte e classificação verificadas",
             PertoAbs(m.relativo.valor,3) && PertoAbs(m.dominancia.valor,70) &&
             PertoAbs(m.concentracao.valor,60) && a.Ultimo(AbsCandidato));
   cfg.Padrao(); cfg.dominancia=50;
   ChecarAbs("Configuração inválida tem rejeição explícita",!a.Preparar(cfg));
  }
void ReferenciasReaisAbsTeste()
  {
   CEnsaioAbs a;
   SAbsMetricas m;
   SAbsEvento e;

   // Os totais reproduzem a amostra observada. A partição em horários é sintética.
   a.Padrao(); a.Aquecer(20,171,true);
   long ms=a.fim_candidato-3000;
   a.Adicionar(ms++,centro_abs_teste,922,Comprador);
   for(int i=0;i<19;i++) a.Adicionar(ms++,centro_abs_teste,14,Comprador);
   for(int i=0;i<5;i++) a.Adicionar(ms++,centro_abs_teste+1,i<3 ? 27 : 28,Comprador);
   for(int i=0;i<8;i++) a.Adicionar(ms++,centro_abs_teste,12,Vendedor);
   a.Adicionar(ms,centro_abs_teste-1,16,Vendedor);
   a.Entregar(a.fim_candidato); a.detector.Metricas(m);
   ChecarAbs("16/12 BUY: compra 1325, venda 112, total 1437, Delta 1213, maior 922 e 34 negócios",
             m.janela.totais.compra==1325 && m.janela.totais.venda==112 && m.janela.totais.Total()==1437 &&
             m.janela.totais.Delta()==1213 && m.janela.totais.maior==922 && m.janela.totais.negocios==34);
   ChecarAbs("16/12 BUY: concentração 89,66%, participação 89,35%, nível Delta 1092 e VR 8,38x",
             PertoAbs(m.concentracao.valor,1188.0/1325*100) && PertoAbs(m.nivel.Total()/1437*100,1284.0/1437*100) &&
             m.nivel.Delta()==1092 && PertoAbs(m.relativo.valor,1437.0/171.5) && m.amplitude==2 &&
             PertoAbs(m.janela.totais.DeltaPct().valor,1213.0/1437*100));
   ChecarAbs("Sequência sintética compatível pode formar candidato vendedor",a.Ultimo(AbsCandidato));
   a.Padrao(); a.Aquecer(20,171,true); ms=a.fim_candidato-3000;
   a.Adicionar(ms,centro_abs_teste,922,Comprador);
   for(int i=0;i<19;i++) a.Adicionar(ms,centro_abs_teste,14,Comprador);
   for(int i=0;i<5;i++) a.Adicionar(ms+1,centro_abs_teste+1,i<3 ? 27 : 28,Comprador);
   for(int i=0;i<8;i++) a.Adicionar(ms+2,centro_abs_teste,12,Vendedor);
   a.Adicionar(ms+3,centro_abs_teste-1,16,Vendedor);
   a.Entregar(a.fim_candidato);
   ChecarAbs("Mesmos agregados BUY em sequência sintética de um horário na região são insuficientes",
             a.Bloqueio(AbPersistencia) && !a.detector.Ultimo(e));

   a.Padrao(); a.Aquecer(20,171,true); ms=a.fim_candidato-3000;
   a.Adicionar(ms,centro_abs_teste-1,937,Vendedor);
   a.Adicionar(ms+1,centro_abs_teste,39,Vendedor);
   a.Adicionar(ms+2,centro_abs_teste,102,Comprador);
   a.Entregar(a.fim_candidato); a.detector.Metricas(m);
   ChecarAbs("16/12 SELL: venda 976, compra 102, total 1078, Delta −874, VR 6,29x e faixa 96,00%",
             m.janela.totais.compra==102 && m.janela.totais.venda==976 && m.janela.totais.Total()==1078 &&
             m.janela.totais.Delta()==-874 && PertoAbs(m.relativo.valor,1078.0/171.5) &&
             PertoAbs(m.concentracao.valor,937.0/976*100) && m.volume_regiao==937 && !a.detector.Ultimo(e));
  }

void ContinuidadeAbsTeste()
  {
   CEnsaioAbs a;
   SAbsMetricas m;
   SAbsDados d,antes;
   SAbsEvento e;
   a.Padrao(); a.Aquecer(1);
   ChecarAbs("Primeira janela com referência em aquecimento",a.Bloqueio(AbReferencia));
   a.Padrao(); a.Avancar(inicio_abs_teste+999);
   ChecarAbs("Janela temporal ainda incompleta",a.Bloqueio(AbJanela) && !a.detector.Ultimo(e));
   a.Padrao(); a.Aquecer();
   a.c.estado=OFNaoConfirmado;
   a.Avancar(a.fim_candidato,false);
   ChecarAbs("Fonte provisória ou não confirmada não autoriza candidato",a.Bloqueio(AbQualidade));
   a.c.estado=OFConsistente;
   a.Avancar(a.fim_candidato);
   a.detector.Metricas(m);
   ChecarAbs("Mercado vazio com cobertura e Delta zero válido",m.janela.qualidade.temporal==FASemNegocios &&
             m.janela.DeltaObservado().disponivel && m.janela.DeltaObservado().valor==0);
   a.detector.Dados(antes);
   for(int i=0;i<30;i++) a.Avancar(a.fim_candidato);
   a.detector.Dados(d);
   ChecarAbs("Timers sem avanço não distorcem denominador",d.ciclos==antes.ciclos+30 && d.avaliacoes==antes.avaliacoes);

   a.Padrao(); a.Aquecer(); a.Amostra(ComprasTeste); a.c.segmento++;
   a.lacuna.de=a.fim_candidato+1; a.lacuna.ate=a.fim_candidato+2000;
   a.c.inicio_msc=a.lacuna.ate+1;
   a.Avancar(a.fim_candidato+2001);
   ChecarAbs("Lacuna e troca de segmento invalidam observação pendente",a.Ultimo(AbsInvalidado) && a.Bloqueio(AbLacuna));
   long nova_base=inicio_abs_teste+220000;
   for(int i=0;i<20;i++) a.Adicionar(nova_base+i*10000+5000,centro_abs_teste,20,Comprador);
   a.Entregar(nova_base+200000-1); ArrayResize(a.lote,0);
   a.Amostra(ComprasTeste,centro_abs_teste,nova_base+210000-1);
   ChecarAbs("Novo segmento volta a produzir candidato após reconexão e aquecimento",a.detector.Ultimo(e) &&
             e.id==2 && e.origem.janela.qualidade.segmento==2 && e.origem.referencia.primeiro_segmento==2);

   a.Padrao(); a.Aquecer(); a.Amostra(ComprasTeste);
   a.id+=2;
   long primeiro=a.id+1;
   ArrayResize(a.lote,0);
   a.Adicionar(a.fim_candidato+1000,centro_abs_teste,20,Comprador);
   a.Entregar(a.fim_candidato+1000,true,primeiro);
   a.detector.Dados(d);
   ChecarAbs("Salto de buffer perde dois IDs, sinaliza janela e invalida observação",
             d.perdidos==2 && a.Bloqueio(AbPerda) && a.Ultimo(AbsInvalidado));

   a.Padrao(); a.Aquecer(); a.Amostra(ComprasTeste);
   a.c.estado=OFDesconectado;
   a.Avancar(a.fim_candidato,false);
   ChecarAbs("Desconexão interrompe observação sem fabricar expiração",a.detector.Ultimo(e) &&
             e.estado==AbsInvalidado && e.motivo==AbFluxo && e.desfecho_msc==0);

   a.Padrao(); a.Aquecer(); a.Amostra(ComprasTeste);
   SAbsEvento original;
   a.detector.Ultimo(original);
   InclusaoTardiaFluxo tardia={};
   tardia.id=1; tardia.apos=true; tardia.msc=a.fim_candidato-200; tardia.de=tardia.msc; tardia.ate=tardia.msc;
   a.detector.EvidenciaPublicada(tardia,a.c,D'2026.12.16 13:00',999);
   a.detector.EvidenciaPublicada(tardia,a.c,D'2026.12.16 13:00',1000);
   a.detector.Dados(d);
   ChecarAbs("Inclusão tardia na formação invalida e conserva o registro original",a.detector.Ultimo(e) &&
             e.qualidade==AbsTardia && e.tardia && e.deteccao_local==original.deteccao_local &&
             e.origem.janela.totais.Delta()==original.origem.janela.totais.Delta() &&
             e.disponivel==original.disponivel && d.tardias==1 && d.negocios==30);
   a.Avancar(a.fim_candidato+1);
   ChecarAbs("Referência potencialmente afetada entra em novo aquecimento",a.Bloqueio(AbQualidade) || a.Bloqueio(AbReferencia));

   a.Padrao(); a.Aquecer(); a.Amostra(ComprasTeste); ArrayResize(a.lote,0);
   a.Adicionar(a.fim_candidato+100,centro_abs_teste-2,10,Vendedor);
   a.Entregar(a.fim_candidato+100);
   tardia.msc=a.fim_candidato+100; tardia.de=tardia.msc; tardia.ate=tardia.msc;
   a.detector.EvidenciaPublicada(tardia,a.c,D'2026.12.16 13:00',999);
   ChecarAbs("Evidência posterior invalida resposta, preservando a transição observada",a.detector.Ultimo(e) &&
             e.estado==AbsInvalidado && e.resposta==AbsRespostaContraria && e.desfecho_msc==tardia.msc &&
             e.qualidade_local==D'2026.12.16 13:00');

   a.Padrao(); a.Aquecer(); a.Amostra(ComprasTeste);
   tardia.id=4; tardia.apos=false;
   a.detector.EvidenciaPublicada(tardia,a.c,D'2026.12.16 13:00',999); a.detector.Dados(d);
   ChecarAbs("Salto de três evidências mantém zero perda de negócios e qualidade indeterminada",d.evidencias_indisponiveis==3 &&
             d.perdidos==0 && a.detector.Ultimo(e) && e.evidencia_nd && e.qualidade==AbsEvidenciaND);
   a.Padrao(); a.Aquecer(); a.Amostra(ComprasTeste);
   a.detector.Ultimo(original);
   tardia.id=1; tardia.apos=true; tardia.msc=inicio_abs_teste-86400000; tardia.de=tardia.msc; tardia.ate=tardia.msc;
   a.detector.EvidenciaPublicada(tardia,a.c,D'2026.12.16 13:00',999); a.detector.Dados(d);
   ChecarAbs("Evidência da sessão anterior não invalida evento atual e contabiliza ausência no retido",
             d.tardias_sem_evento==1 && a.Ultimo(AbsCandidato));
   tardia.id=2; tardia.msc=original.origem.referencia.primeiro_fim; tardia.de=tardia.msc; tardia.ate=tardia.msc;
   a.detector.EvidenciaPublicada(tardia,a.c,D'2026.12.16 13:00',1000);
   ChecarAbs("Evidência na mediana original compromete o candidato",a.Ultimo(AbsInvalidado));
  }

void CicloAbsTeste()
  {
   CEnsaioAbs a;
   SAbsEvento e,original;
   SAbsDados d;
   a.Padrao(); a.Aquecer(); a.Amostra(ComprasTeste); a.detector.Ultimo(original);
   ArrayResize(a.lote,0);
   a.Adicionar(a.fim_candidato+1,centro_abs_teste-2,10,Vendedor);
   a.Entregar(a.fim_candidato+1,true,1,a.id+1);
   ChecarAbs("Desfecho espera lote completo, sem consultar preço futuro",a.Ultimo(AbsCandidato) &&
             original.estado==AbsCandidato && original.observado_ate==a.fim_candidato);
   ArrayResize(a.lote,0);
   a.Adicionar(a.fim_candidato+1,centro_abs_teste+2,10,Comprador);
   a.Entregar(a.fim_candidato+1);
   ChecarAbs("Barreiras opostas no mesmo milissegundo têm ordem indeterminada",a.detector.Ultimo(e) &&
             e.estado==AbsRespostaIndeterminada && original.deteccao_ms<e.desfecho_ms && original.disponivel==e.disponivel);

   a.Padrao(); a.Aquecer(); a.Amostra(VendasTeste); ArrayResize(a.lote,0);
   a.Adicionar(a.fim_candidato+1,centro_abs_teste-2,10,Vendedor); a.Entregar(a.fim_candidato+1);
   ChecarAbs("Continuação agressora é desfecho preservado",a.Ultimo(AbsContinuacao));
   a.Padrao(); a.Aquecer(); a.Amostra(ComprasTeste); a.Avancar(a.fim_candidato+5000);
   ChecarAbs("Expiração só com cobertura conhecida até o prazo",a.detector.Ultimo(e) && e.estado==AbsSemDesfecho &&
             e.desfecho_msc==a.fim_candidato+5000);
   a.Padrao(); a.Aquecer(); a.Amostra(ComprasTeste); a.Avancar(a.fim_candidato+10000,false);
   ChecarAbs("Cobertura parada deixa observação sem desfecho inferido",a.Ultimo(AbsCandidato));
   a.detector.Reset(a.fim_candidato+2000,D'2026.12.16 13:00',800);
   ChecarAbs("RESET encerra observação por política e preserva evento e fronteira de corte",a.detector.Ultimo(e) &&
             e.estado==AbsEncerrado && e.motivo==AbReset && e.id==1);
   a.Avancar(a.fim_candidato+3000); a.detector.Dados(d);
   ChecarAbs("RESET preserva negócios e bloqueia a janela sobreposta ao corte",a.Bloqueio(AbCorte) && d.negocios==30 && d.geracao==2);
   a.Padrao(); a.Aquecer(); a.Amostra(ComprasTeste);
   ChecarAbs("Troca interativa encerra observação sem reinterpretar janela original",
             a.detector.AlterarJanela(5,a.fim_candidato+1000,D'2026.12.16 13:00',900) && a.detector.Ultimo(e) &&
             e.estado==AbsEncerrado && e.motivo==AbConfiguracao && e.origem.janela.segundos==10);
   a.Padrao(); a.Aquecer(); a.Amostra(ComprasTeste); a.Avancar(a.fim_candidato+5000);
   a.Avancar(a.fim_candidato+12000);
   a.Amostra(VendasTeste,centro_abs_teste,a.fim_candidato+15000);
   ChecarAbs("Novo episódio do lado oposto no mesmo M1 preserva os dois IDs",a.detector.Ultimo(e) &&
             e.id==2 && e.origem.passivo==Comprador && e.disponivel/60000==(a.fim_candidato+500)/60000);
   a.Padrao(); a.Aquecer(); a.Amostra(ComprasTeste); a.Avancar(a.fim_candidato+5000);
   a.Avancar(a.fim_candidato+12000);
   a.Amostra(ComprasTeste,centro_abs_teste+4,a.fim_candidato+15000);
   ChecarAbs("Episódio independente após falha dos filtros pode usar outra região",a.detector.Ultimo(e) &&
             e.id==2 && e.origem.principal==centro_abs_teste+4);

   SAbsConfig opcoes;
   opcoes.Padrao(); opcoes.eventos=1; opcoes.observacao=60; opcoes.contrario=100; opcoes.rompimento=100;
   a.Preparar(opcoes); a.Aquecer(); a.Amostra(ComprasTeste); a.Avancar(a.fim_candidato+12000);
   a.Amostra(VendasTeste,centro_abs_teste+4,a.fim_candidato+15000); a.detector.Dados(d);
   ChecarAbs("Retenção cheia protege candidato ativo e registra saturação",d.saturacoes==1 && d.retidos==1 && d.ativos==1);
   a.detector.Reset(a.fim_candidato+16000,D'2026.12.16 13:00',1234);
   a.Avancar(a.fim_candidato+27000);
   a.Amostra(VendasTeste,centro_abs_teste,a.fim_candidato+30000); a.detector.Dados(d);
   ChecarAbs("Evento finalizado mais antigo pode ser descartado com contadores preservados",
             d.retidos==1 && d.removidos==1 && d.candidatos_buy==1 && d.candidatos_sell==1);

   a.Padrao(); a.Aquecer(); a.Amostra(ComprasTeste);
   a.Avancar((inicio_abs_teste/86400000+1)*86400000);
   ChecarAbs("Mudança de sessão impede formar janela cruzada",a.Bloqueio(AbSessao));
  }
bool CargaAbsTeste(int n,bool muitos_niveis=false,bool alternar_segmento=false)
  {
   CEnsaioAbs a;
   if(!a.Padrao()) return false;
   a.Aquecer();
   a.Amostra(ComprasTeste);
   double compra=600,venda=0;
   long inicio_ms=a.fim_candidato+1;
   long primeiro_disponivel=1;
   ulong inicio=GetMicrosecondCount();
   MedicaoFluxo ciclo={};
   for(int pos=0;pos<n;)
     {
      int qtd=MathMin(AB_LOTE,n-pos);
      ArrayResize(a.lote,qtd);
      if(alternar_segmento && pos>0 && (pos/AB_LOTE)%50==0)
        {
         a.c.segmento++;
         a.lacuna.de=inicio_ms+pos/8-2; a.lacuna.ate=a.lacuna.de+1;
         a.c.inicio_msc=a.lacuna.ate+1;
        }
      if(alternar_segmento && pos==AB_LOTE*2)
        {
         a.id+=2;
         primeiro_disponivel=a.id+1;
        }
      for(int i=0;i<qtd;i++)
        {
         int k=pos+i;
         long preco=centro_abs_teste+(muitos_niveis ? k%511 : 0);
         a.Registro(a.lote[i],inicio_ms+k/8,preco,2,k%16<8 ? Comprador : Vendedor);
         if(k%16<8) compra+=2; else venda+=2;
        }
      long fim=inicio_ms+(pos+qtd-1)/8;
      ulong antes=GetMicrosecondCount();
      a.Entregar(fim,true,primeiro_disponivel);
      if(alternar_segmento && pos==AB_LOTE*4)
        {
         InclusaoTardiaFluxo e={};
         e.id=5; e.apos=true; e.msc=fim-4; e.de=e.msc; e.ate=e.msc;
         a.detector.EvidenciaPublicada(e,a.c,D'2026.12.16 13:00',800);
         a.detector.EvidenciaPublicada(e,a.c,D'2026.12.16 13:00',801);
        }
      a.Entregar(fim,true,primeiro_disponivel);
      ciclo.Somar(GetMicrosecondCount()-antes);
      pos+=qtd;
     }
   SAcumuladosAgregacao acum;
   SAbsDados d;
   a.detector.Dados(d); a.detector.Acumulados(acum);
   bool passou=d.negocios==n+30 && acum.desde_inicio.negocios==n+30 &&
               PertoAbs(acum.desde_inicio.compra,compra) && PertoAbs(acum.desde_inicio.venda,venda) &&
               PertoAbs(acum.desde_inicio.Delta(),compra-venda) && d.retidos<=500 &&
               d.candidatos_sell==1 && d.candidatos_buy==0 && d.perdidos==(alternar_segmento ? 2 : 0) &&
               d.evidencias_indisponiveis==(alternar_segmento ? 4 : 0) && d.tardias==(alternar_segmento ? 1 : 0) &&
               (n<50000 || muitos_niveis || d.limite_aux>0);
   PrintFormat("OF06 CARGA %d %s | %s | compra %.2f venda %.2f Delta %.2f | ID %I64d perdas %I64d sobrescritas %I64d eventos %d | total %.3f ms média %.3f ms pico %.3f ms P95≤%.3f P99≤%.3f | motor %I64d B",
               n,muitos_niveis ? "níveis variados" : "preço único",passou ? "OK" : "FALHOU",
               acum.desde_inicio.compra,acum.desde_inicio.venda,acum.desde_inicio.Delta(),d.id,d.perdidos,
               d.limite_aux,d.retidos,(GetMicrosecondCount()-inicio)/1000.0,ciclo.Media()/1000,ciclo.pico/1000.0,
               ciclo.TetoPercentil(95)/1000.0,ciclo.TetoPercentil(99)/1000.0,a.detector.Bytes());
   return passou;
  }

class CFonteAbsTeste : public CFonteTicks
  {
public:
   MqlTick ticks[];
   void Negocio(long ms,double volume)
     {
      int n=ArraySize(ticks);
      ArrayResize(ticks,n+1,128);
      ticks[n].time=(datetime)(ms/1000); ticks[n].time_msc=ms; ticks[n].last=5780.5;
      ticks[n].flags=TICK_FLAG_VOLUME|TICK_FLAG_BUY; ticks[n].volume_real=volume;
     }
   virtual int Copiar(string simbolo,long de,long ate,int limite,MqlTick &saida[],int &erro,bool &sinc)
     {
      erro=0; sinc=true;
      ArrayResize(saida,limite);
      int n=0;
      for(int i=0;i<ArraySize(ticks) && n<limite;i++)
         if(ticks[i].time_msc>=de && ticks[i].time_msc<=ate) saida[n++]=ticks[i];
      return n;
     }
  };

void FonteAbsTeste()
  {
   CEnsaioAbs a;
   a.Padrao();
   COrderFlowEngine fonte_fluxo;
   CFonteAbsTeste fonte;
   ConfigFluxo cfg={128,256,2000,30000,128,10,0,500};
   fonte_fluxo.Configurar(cfg,a.contrato);
   a.detector.AlinharFonte(fonte_fluxo);
   long base=inicio_abs_teste;
   fonte.Negocio(base,1);
   fonte_fluxo.AtualizarCom(fonte,base,true,true,false,1000);
   fonte.Negocio(base+10,12);
   fonte.Negocio(base+10,12);
   fonte_fluxo.AtualizarCom(fonte,base+1000,true,true,false,1100);
   a.detector.Processar(fonte_fluxo,base+1000,D'2026.12.16 12:00:01',1100);
   SAbsDados d;
   a.detector.Dados(d);
   ChecarAbs("Origem real pela interface pública retém negócios durante estabilização",d.negocios==0);
   fonte_fluxo.AtualizarCom(fonte,base+1000,true,true,false,1700);
   a.detector.Processar(fonte_fluxo,base+1000,D'2026.12.16 12:00:02',1700);
   SAcumuladosAgregacao soma;
   a.detector.Dados(d); a.detector.Acumulados(soma);
   ChecarAbs("Origem real publica a multiplicidade idêntica uma única vez",d.negocios==2 && soma.desde_inicio.compra==24);
   ArrayResize(fonte.ticks,0);
   fonte.Negocio(base,1);
   fonte.Negocio(base+10,12); fonte.Negocio(base+10,12); fonte.Negocio(base+10,12);
   fonte_fluxo.AtualizarCom(fonte,base+1001,true,true,false,1800);
   a.detector.Processar(fonte_fluxo,base+1001,D'2026.12.16 12:00:03',1800);
   a.detector.Dados(d); a.detector.Acumulados(soma);
   ChecarAbs("Origem real entrega evidência tardia sem publicar volume adicional",d.tardias==1 && d.negocios==2 &&
             d.perdidos==0 && soma.desde_inicio.compra==24);

   a.Padrao();
   fonte_fluxo.NovaAmostra();
   a.detector.AlinharFonte(fonte_fluxo);
   a.detector.Processar(fonte_fluxo,0,D'2026.12.16 12:00:04',1900);
   a.detector.Dados(d);
   ChecarAbs("Novo contexto alinha os pisos do produtor sem declarar perda anterior",
             d.negocios==0 && d.perdidos==0 && d.evidencias_indisponiveis==0 && d.id==2);
  }

bool CargaEpisodiosAbsTeste()
  {
   CEnsaioAbs a;
   SAbsConfig cfg;
   cfg.Padrao(); cfg.eventos=50;
   if(!a.Preparar(cfg)) return false;
   a.Aquecer();
   ulong antes=GetMicrosecondCount();
   MedicaoFluxo tempo={};
   for(int i=0;i<120;i++)
     {
      long fim=a.fim_candidato+(long)i*30000;
      if(i>0)
        {
         ArrayResize(a.lote,0);
         a.Adicionar(fim-25000,centro_abs_teste,20,Comprador);
         a.Adicionar(fim-15000,centro_abs_teste,20,Comprador);
         a.Entregar(fim-10000);
         ArrayResize(a.lote,0);
        }
      ulong ciclo=GetMicrosecondCount();
      a.Amostra(i%2==0 ? ComprasTeste : VendasTeste,centro_abs_teste+i%3,fim);
      a.Entregar(fim);
      a.Avancar(fim+1);
      a.Avancar(fim+5000);
      tempo.Somar(GetMicrosecondCount()-ciclo);
     }
   SAbsDados d;
   SAbsEvento e;
   a.detector.Dados(d);
   bool ok=d.retidos==50 && d.removidos==70 && d.ativos==0 && d.sem_desfecho==120 && d.candidatos_buy==60 &&
           d.candidatos_sell==60 && d.bloqueios[AbAtivo]==120 && d.negocios==1458 && a.detector.Ultimo(e) && e.id==120;
   PrintFormat("OF06 CARGA episódios %s | %I64d C / %I64d V | retidos %d removidos %I64d expirados %I64d | total %.3f ms média %.3f ms pico %.3f ms | %I64d B",
               ok ? "OK" : "FALHOU",d.candidatos_buy,d.candidatos_sell,d.retidos,d.removidos,d.sem_desfecho,
               (GetMicrosecondCount()-antes)/1000.0,tempo.Media()/1000,tempo.pico/1000.0,a.detector.Bytes());
   return ok;
  }

void ExecutarAbs06()
  {
   casos_abs_teste=0; aprovados_abs_teste=0; cargas_abs_teste=0; cargas_ok_abs_teste=0;
   DeteccaoAbsTeste();
   ReferenciasReaisAbsTeste();
   ContinuidadeAbsTeste();
   CicloAbsTeste();
   FonteAbsTeste();
   const int tamanhos[]={1000,10000,50000,100000};
   for(int i=0;i<ArraySize(tamanhos);i++)
     {
      cargas_abs_teste++;
      if(CargaAbsTeste(tamanhos[i],i==1 || i==3,i==3)) cargas_ok_abs_teste++;
     }
   cargas_abs_teste++;
   if(CargaEpisodiosAbsTeste()) cargas_ok_abs_teste++;
   PrintFormat("OF06 RESULTADO %d/%d",aprovados_abs_teste,casos_abs_teste);
   PrintFormat("OF06 CARGAS %d/%d",cargas_ok_abs_teste,cargas_abs_teste);
  }

#ifndef AB_ADAPTADOR_TESTES
void OnStart() { ExecutarAbs06(); }
#endif
