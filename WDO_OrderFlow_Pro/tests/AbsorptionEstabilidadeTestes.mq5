#property description "Etapa 06.2 • estabilidade da absorção • dados sintéticos em memória"
#define AB061_ADAPTADOR
#include "AbsorptionAuditoriaTestes.mq5"
#ifndef BASE062
#define AB062_TESTE
#include "../WDO_Absorption.mq5"
#endif

int n62,ok62;
void Caso62(string nome,bool ok)
  {
   n62++;
   if(ok) ok62++;
   PrintFormat("OF062 %03d %s | %s",n62,ok ? "OK" : "FALHOU",nome);
  }
void Tardia62(CEnsaioAbs &a,long ms)
  {
   InclusaoTardiaFluxo ev={};
   ev.id=1; ev.apos=true; ev.de=ms; ev.ate=ms; ev.msc=ms;
   a.detector.EvidenciaPublicada(ev,a.c,D'2026.12.16 15:00',a.agora);
  }

void SemDados62()
  {
   CEnsaioAbs a;
   SAbsDados d={};
   SAbsEvento e;
   SAbsMetricas m;
   Caso62("B início sem histórico",a.Padrao() && !a.detector.Ultimo(e));
   a.Avancar(0,false);
   a.detector.Metricas(m);
   Caso62("B sem cobertura nem níveis",!m.tem_faixa && !m.tem_amplitude && m.relativo.estado!=RelativoDisponivel);
   a.Avancar(inicio_abs_teste+9999);
   a.detector.Metricas(m);
   Caso62("B janela vazia coberta, referência insuficiente",m.janela.qualidade.temporal==FASemNegocios &&
          !m.referencia.pronta && !m.concentracao.disponivel);
   for(int i=2;i<=65;i++) a.Avancar(inicio_abs_teste+i*10000-1);
   a.detector.Metricas(m); a.detector.Dados(d);
   Caso62("B 60/20, mediana zero, preço N/D e sem perdas",m.referencia.amostras==60 && m.referencia.mediana==0 &&
          m.relativo.estado!=RelativoDisponivel && d.retidos==0 && d.perdidos==0 && !m.tem_faixa && m.principal==0);
   long base=inicio_abs_teste+650000;
   a.Adicionar(base+1,centro_abs_teste,100,Ambiguo);
   a.Entregar(base+9999); a.detector.Metricas(m);
   Caso62("B sem volume classificado",m.janela.totais.Classificado()==0 && !m.tem_faixa && !a.detector.Ultimo(e));
   for(int i=1;i<=40;i++)
     {
      ArrayResize(a.lote,0);
      a.Adicionar(base+i*10000+1,centro_abs_teste,20,Comprador);
      a.Entregar(base+(i+1)*10000-1);
     }
   ArrayResize(a.lote,0); a.Amostra(VendasTeste,0,base+420000-1);
   Caso62("B retomada sem reinicialização",a.detector.Ultimo(e) && e.id==1 && e.origem.passivo==Comprador);
   a.Padrao(); a.detector.Reset(0,0,1); a.detector.Dados(d);
   Caso62("F RESET sem mercado aguarda corte",d.aguarda_corte && d.geracao==2 && d.retidos==0);
   a.Aquecer(4);
   a.detector.Reset(a.c.estabilizado_ate,0,2); a.detector.Dados(d);
   Caso62("F RESET em aquecimento preserva IDs",d.geracao==3 && d.id==4 && d.retidos==0);
   NovoCandidato061(a);
   a.agora+=259200000; a.Avancar(a.fim_candidato,false);
   Caso62("F fim de semana local não expira",Estado061(a,0,AbsCandidato) && Estado061(a,3,AbsCandidato));
   a.Avancar(a.fim_candidato+40000,false);
   Caso62("D salto sem prova não produz toque ou expiração",Estado061(a,0,AbsCandidato) && Estado061(a,3,AbsCandidato));
   a.c.estado=OFDesconectado; a.Avancar(a.fim_candidato+40001,false);
   Caso62("F interrupção identificada encerra pendentes",Estado061(a,3,AbsEncerrado));
   a.c.estado=OFConsistente; a.c.segmento++; a.c.inicio_msc=a.fim_candidato+40002;
   a.Avancar(a.c.inicio_msc+10000); a.detector.Dados(d);
   Caso62("F reconexão não fabrica perda",d.segmento==2 && d.retidos==1 && d.perdidos==0);
   a.Avancar((inicio_abs_teste/86400000+1)*86400000);
   Caso62("F data e sessão novas bloqueiam janela cruzada",a.Bloqueio(AbSessao));
   a.detector.Reset(a.c.estabilizado_ate,0,a.agora); a.detector.Dados(d);
   Caso62("F RESET na virada mantém retidos",d.retidos==1 && d.geracao==2);
   NovoCandidato061(a);
   a.c.segmento++; a.c.inicio_msc=a.fim_candidato+3001;
   a.lacuna.de=a.fim_candidato+1; a.lacuna.ate=a.fim_candidato+3000;
   a.Avancar(a.fim_candidato+4000);
   Caso62("D lacuna antes do primeiro toque",Estado061(a,0,AbsEncerrado) && Estado061(a,3,AbsEncerrado));
   NovoCandidato061(a);
   CDeltaCVD cvd;
   SDadosCvd antes,depois;
   bool pronto=cvd.Configurar(a.contrato,PERIOD_M1,2000);
   cvd.ZerarAcumulador(30,a.fim_candidato); cvd.Dados(antes);
   Caso62("F RESET do CVD não interfere na absorção",pronto && Estado061(a,3,AbsCandidato));
   a.detector.Reset(a.fim_candidato,0,3000); cvd.Dados(depois);
   Caso62("F RESET da absorção preserva CVD e encerra os quatro",antes.geracao==depois.geracao &&
          antes.marco_reset==depois.marco_reset && Estado061(a,0,AbsEncerrado) && Estado061(a,3,AbsEncerrado));
  }

void Horizontes62()
  {
   CEnsaioAbs a;
   int momentos[]={3000,8000,12000,22000};
   for(int sentido=-1;sentido<=1;sentido+=2)
      for(int i=0;i<4;i++)
        {
         NovoCandidato061(a);
         long t=a.fim_candidato+momentos[i];
         a.Adicionar(t,centro_abs_teste+sentido*2,15,Comprador);
         a.Entregar(t); a.Avancar(a.fim_candidato+30000);
         bool ok=true;
         for(int h=0;h<4;h++)
            ok=ok && Estado061(a,h,h<i ? AbsSemDesfecho : (sentido<0 ? AbsRespostaContraria : AbsContinuacao));
         Caso62(StringFormat("D primeiro toque %d ms, direção %d",momentos[i],sentido),ok);
        }
   NovoCandidato061(a);
   for(int i=0;i<4;i++)
     {
      a.Avancar(a.fim_candidato+AbsHorizontes[i]*1000);
      Caso62("D prazo independente H"+IntegerToString(AbsHorizontes[i]),Estado061(a,i,AbsSemDesfecho) &&
             (i==3 || Estado061(a,i+1,AbsCandidato)));
     }
   NovoCandidato061(a);
   a.Adicionar(a.fim_candidato+5000,centro_abs_teste-2,10,Vendedor);
   a.Adicionar(a.fim_candidato+5000,centro_abs_teste+2,10,Comprador);
   a.Entregar(a.fim_candidato+5000);
   Caso62("D duplo toque no prazo",Estado061(a,0,AbsRespostaIndeterminada) && Estado061(a,3,AbsRespostaIndeterminada));
   Tardia62(a,a.fim_candidato+100);
   SAbsEvento e;
   a.detector.Ultimo(e);
   Caso62("D revisão mantém original e instante",e.horizontes[0].resultado==AbsRespostaIndeterminada &&
          e.horizontes[0].estado==AbsInvalidado && e.horizontes[0].toque==a.fim_candidato+5000);
   a.detector.Reset(a.fim_candidato+6000,0,4000);
   Caso62("F RESET não apaga revisão",Estado061(a,0,AbsInvalidado));
  }

// Três blocos por episódio. A reentrega usa exatamente os mesmos IDs.
void Episodio62(CEnsaioAbs &a,int i,bool trajeto=false)
  {
   long fim=a.fim_candidato+(long)i*30000;
   if(i>0)
     {
      ArrayResize(a.lote,0);
      // Após um toque até +16 s, o próximo lote começa em +17 s.
      a.Adicionar(fim-(trajeto ? 13000 : 24000),centro_abs_teste,20,Comprador);
      a.Adicionar(fim-(trajeto ? 11000 : 15000),centro_abs_teste,20,Comprador);
      a.Entregar(fim-10000);
      ArrayResize(a.lote,0);
     }
   a.Amostra(i%2==0 ? ComprasTeste : VendasTeste,centro_abs_teste+i%3,fim);
   a.Entregar(fim);
   a.Avancar(fim+1); a.Avancar(fim+5000);
  }
void Medir62(string nome,ulong inicio,const MedicaoFluxo &ciclo,CEnsaioAbs &a,int maximo,bool ok)
  {
   SAbsDados d={}; a.detector.Dados(d);
   PrintFormat("OF062 MED %s | total %.3f média %.4f P50<=%.3f P95<=%.3f P99<=%.3f pico %.3f ms | %I64d B | máx %d recusas %I64d falha %d | objetos N/D",
      nome,(GetMicrosecondCount()-inicio)/1000.0,ciclo.Media()/1000,ciclo.TetoPercentil(50)/1000.0,
      ciclo.TetoPercentil(95)/1000.0,ciclo.TetoPercentil(99)/1000.0,ciclo.pico/1000.0,a.detector.Bytes(),maximo,d.saturacoes,(int)!ok);
  }
void Retencao62()
  {
   CEnsaioAbs a;
   SAbsDados d={};
   SAbsEvento e;
   a.Padrao(); a.Aquecer(); a.detector.Dados(d);
   Caso62("C sem retidos",d.retidos==0);
   ulong inicio=GetMicrosecondCount();
   MedicaoFluxo ciclos={};
   int maximo=0;
   for(int i=0;i<1100;i++)
     {
      ulong antes=GetMicrosecondCount();
      Episodio62(a,i);
      ciclos.Somar(GetMicrosecondCount()-antes);
      a.detector.Dados(d); maximo=MathMax(maximo,d.retidos);
      if(i==0 || i==498 || i==499 || i==500)
         Caso62("C admissão "+IntegerToString(i+1),d.retidos==MathMin(i+1,500) &&
                d.removidos==MathMax(i+1-500,0) && a.detector.Ultimo(e) && e.id==i+1);
     }
   SAbsEstatistica r;
   a.detector.Estatistica(CoorteInstancia,0,r);
   bool ok=d.retidos==500 && d.removidos==600 && d.perdidos==0 && d.saturacoes==0 && Identidade061(r) &&
           r.Total()==1100 && d.bloqueios[AbAtivo]==1100 && d.sem_desfecho==1100;
   Medir62("1100 episódios / 9h10",inicio,ciclos,a,maximo,ok);
   Caso62("C voltas, reentrega, episódios ativos e totais acumulados",ok);
   Tardia62(a,a.fim_candidato);
   a.detector.Dados(d);
   Caso62("C revisão de removido não atinge substituto",d.tardias_sem_evento==1 && d.revisados==0 &&
          a.detector.Evento(0,e) && e.id!=1 && !e.teve_revisao);
   a.detector.Reset(a.c.estabilizado_ate,0,a.agora); a.detector.Dados(d);
   Caso62("F RESET em retenção cheia",d.retidos==500 && d.acompanhamentos==0 && d.geracao==2);
   SAbsConfig cfg;
   cfg.Padrao(); cfg.eventos=1;
   a.Preparar(cfg); a.Aquecer(); a.Amostra(ComprasTeste); a.Avancar(a.fim_candidato+12000);
   a.Amostra(VendasTeste,centro_abs_teste,a.fim_candidato+15000); a.detector.Dados(d);
   Caso62("C todos os slots protegidos, recusa explícita",d.saturacoes==1 && d.retidos==1 && a.detector.Ultimo(e) &&
          e.id==1 && e.horizontes[3].estado==AbsCandidato);
  }
#ifdef INTERNO062
// Somente na cópia temporária com Detectar exposto. Força a fronteira de admissão
// de slots sem tentar fabricar 500 formações de mercado simultâneas.
void SaturacaoFisica62()
  {
   CEnsaioAbs a;
   NovoCandidato061(a);
   SAbsEvento e;
   if(!a.detector.Ultimo(e)) { Caso62("C montagem da saturação",false); return; }
   for(int i=1;i<=500;i++)
     {
      SAbsMetricas m=e.origem;
      m.principal+=i; m.inferior=m.principal; m.superior=m.principal;
      a.detector.Detectar(m,a.c,e.coorte,a.c.confirmado_ate,0,a.agora);
     }
   SAbsDados d;
   a.detector.Dados(d);
   bool ok=d.retidos==500 && d.saturacoes==1 && d.removidos==0 && d.ativos==500 && d.acompanhamentos==500;
   for(int i=0;i<500;i++)
      ok=ok && a.detector.Evento(i,e) && e.id==i+1 && e.horizontes[3].estado==AbsCandidato;
   Caso62("C 501º recusado com 500 pendentes",ok);
   a.detector.Reset(a.fim_candidato+1,0,999);
   a.detector.Dados(d);
   Caso62("C RESET simultâneo dos 500 protegidos",d.encerrados==500 && d.ativos==0 && d.acompanhamentos==0 && d.retidos==500);
  }
#endif
void Carga62(int n)
  {
   CEnsaioAbs a;
   a.Padrao(); a.Aquecer(); a.Amostra(ComprasTeste);
   SAbsDados d={};
   int maximo=1;
   MedicaoFluxo ciclos={};
   ulong inicio=GetMicrosecondCount();
   for(int pos=0;pos<n;)
     {
      int qtd=MathMin(AB_LOTE,n-pos);
      if(ArrayResize(a.lote,qtd,AB_LOTE)!=qtd) { Caso62("Carga memória",false); return; }
      long ms=a.fim_candidato+1+pos/64;
      for(int j=0;j<qtd;j++) a.Registro(a.lote[j],ms+j/64,centro_abs_teste+j%3,2,j%2==0 ? Comprador : Vendedor);
      ulong antes=GetMicrosecondCount();
      a.Entregar(ms+(qtd-1)/64);
      ciclos.Somar(GetMicrosecondCount()-antes);
      pos+=qtd;
      a.detector.Dados(d); maximo=MathMax(maximo,d.retidos);
     }
   SAcumuladosAgregacao ac;
   a.detector.Acumulados(ac);
   bool ok=d.negocios==n+30 && d.validos==n+30 && d.id==n+30 && d.perdidos==0 && d.retidos==1 &&
           ac.desde_inicio.negocios==n+30 && ac.desde_inicio.compra==n+600 && ac.desde_inicio.venda==n;
   Medir62(IntegerToString(n),inicio,ciclos,a,maximo,ok);
   Caso62("Carga rajadas de 64 negócios/ms "+IntegerToString(n),ok);
  }

void Comparar62()
  {
   CEnsaioAbs a;
   a.Padrao(); a.Aquecer();
   for(int i=0;i<12;i++)
     {
      Episodio62(a,i,true);
      long fim=a.fim_candidato+i*30000;
      if(i%4!=3)
        {
         long ms=fim+6000+(i%4)*5000;
         a.Adicionar(ms,centro_abs_teste+i%3+(i%3==0 ? -2 : 2),10,Comprador);
         a.Entregar(ms);
        }
     }
   a.Avancar(a.fim_candidato+360000);
   Tardia62(a,a.fim_candidato+7000);
   SAbsEvento e;
   SAbsDados d={}; a.detector.Dados(d);
   for(int i=0;i<d.retidos;i++)
     {
      if(!a.detector.Evento(i,e)) { Caso62("H leitura",false); return; }
      SAbsMetricas m=e.origem;
      PrintFormat("OF062 COMP F %I64d|%I64d|%I64d|%I64d|%d|%d|%I64d|%I64d|%I64d|%.8f|%.8f|%.8f|%.8f|%.8f|%I64d|%I64d|%d|%d|%d|%I64d",
         e.id,e.geracao,e.disponivel,m.janela.qualidade.ate,m.agressor,m.passivo,m.principal,m.inferior,m.superior,
         m.janela.totais.compra,m.janela.totais.venda,m.volume_agressor,m.relativo.valor,m.concentracao.valor,m.amplitude,
         m.progresso_max,m.timestamps_regiao,e.estado,e.qualidade_formacao,e.episodio_id);
      for(int h=0;h<4;h++)
        {
         SAbsHorizonte x=e.horizontes[h];
         PrintFormat("OF062 COMP H %I64d|%d|%d|%d|%d|%I64d|%I64d|%I64d|%I64d|%d|%d|%I64d|%I64d",
            e.id,x.segundos,x.estado,x.resultado,x.qualidade,x.toque,x.preco,x.prazo,x.fronteira,x.qualidade_metricas,
            (int)x.metricas_comprometidas,x.qualidade_msc,x.metricas_revisao_msc);
        }
     }
   SAbsEstatistica r;
   a.detector.Estatistica(CoorteInstancia,0,r);
   for(int h=0;h<4;h++)
     {
      string linha="";
      for(int j=0;j<9;j++) linha+="|"+IntegerToString(r.estados[h][j]);
      PrintFormat("OF062 COMP S %d|%I64d|%I64d|%I64d|%I64d|%I64d|%I64d%s",h,r.compradores,r.vendedores,r.avaliacoes,
                  r.bloqueadas,d.bloqueios[AbAtivo],d.revisados,linha);
     }
   Caso62("H integridade da amostra pareada e revisão",d.retidos==12 && d.perdidos==0 && d.revisados>0 && Identidade061(r));
  }
void Sessao62()
  {
   CEnsaioAbs a;
   a.Padrao();
   long base=(long)D'2026.12.18 08:00'*1000;
   MedicaoFluxo tempo={};
   ulong inicio=GetMicrosecondCount();
   SAbsDados d={};
   int maximo=0;
   a.c.inicio_msc=base;
   for(int i=0;i<43200;i++)
     {
      long ms=base+i*1000;
      ulong antes=GetMicrosecondCount();
      if(i%3600==0)
        {
         a.detector.Reset(ms,0,a.agora);
         a.detector.AlterarJanela(AbsJanelas[(i/3600)%6],ms,0,a.agora);
        }
      if(i>0 && i%14400==0) { a.c.segmento++; a.c.inicio_msc=ms; }
      if(i%3600<900)
        {
         ArrayResize(a.lote,0);
         a.Adicionar(ms,centro_abs_teste,2,Comprador);
         a.Entregar(ms);
        }
      else a.Avancar(ms);
      tempo.Somar(GetMicrosecondCount()-antes);
      a.detector.Dados(d); maximo=MathMax(maximo,d.retidos);
     }
   a.Avancar((long)D'2026.12.21 09:00'*1000,false);
   a.detector.Dados(d);
   bool ok=d.retidos==0 && d.perdidos==0 && d.negocios==10800 && d.segmento==3 && d.geracao==25;
   Medir62("12h simuladas + salto de fim de semana",inicio,tempo,a,maximo,ok);
   Caso62("F 12h, 12 RESETs, seis janelas, três segmentos, inatividade",ok);
  }

#ifndef BASE062
bool Grade62(int dpi,int fonte)
  {
   int larguras[]={280,360,540,820,1200},alturas[]={80,260,460,720,1600};
   for(int a=0;a<5;a++) for(int b=0;b<5;b++) for(int mini=0;mini<2;mini++)
     {
      SLayoutAbs l;
      int w=larguras[a],h=alturas[b];
      if(!LayoutAbs(w,h,dpi,fonte,mini==1,l))
        { if(h>=460) return false; continue; }
      if(!PaginarAbs(l,501,0) || l.altura+5>h || l.largura+6>w || l.visiveis>ArraySize(textos_linhas)) return false;
      int vistos=0;
      for(int p=0;p<l.paginas;p++)
        {
         if(!PaginarAbs(l,501,p) || l.primeiro!=vistos || l.visiveis>AB_LINHAS) return false;
         vistos+=l.visiveis;
        }
      if(l.capacidade>0 && vistos!=501) return false;
      for(int i=0;i<l.botoes;i++)
        {
         int x,y,bw; PosicaoAbs(l,i,x,y,bw);
         if(x<6 || x+bw>l.largura+6 || y<10+(l.visiveis+1)*l.passo || y+l.botao>5+l.altura) return false;
         for(int j=0;j<i;j++)
           {
            int xx,yy,ww; PosicaoAbs(l,j,xx,yy,ww);
            if(MathAbs(yy-y)<l.botao && xx<x+bw && x<xx+ww) return false;
           }
        }
     }
   return true;
  }
void Interface62()
  {
   CEnsaioAbs a;
   a.Padrao(); parametros=a.cfg; contrato_abs=a.contrato;
   detector_abs.Configurar(parametros,contrato_abs);
   for(int i=0;i<7;i++) detector_abs.IntervaloSessao(i,0,86400);
   SAbsEvento e;
   SLayoutAbs l;
   string itens[AB_ITENS];
   Caso62("A vazio, negativo e índice igual ao tamanho",!detector_abs.Evento(-1,e) && !detector_abs.Evento(0,e) &&
          LinhaEventoAbs(0)=="N/D" && LinhaEventoAbs(1)=="N/D");
   detector_abs.ProcessarPublicado(a.lote,1,a.c,true,a.lacuna,1,1,0,0,0);
   detector_abs.ProcessarPublicado(a.lote,-1,a.c,true,a.lacuna,1,1,0,0,0);
   SAbsDados d={}; detector_abs.Dados(d);
   Caso62("A lote inválido rejeitado sem mutação",d.ciclos==0 && d.id==0);
   Caso62("A reprodução 652, 15 linhas a 120 DPI",LayoutAbs(514,720,120,9,false,l) && PaginarAbs(l,15,0) &&
          l.visiveis==15 && l.visiveis<=ArraySize(textos_linhas) && l.visiveis<=ArraySize(tooltips_linhas));
   for(int i=0;i<l.visiveis;i++) { textos_linhas[i]=""; tooltips_linhas[i]=""; }
   Caso62("A página negativa e além do total",!PaginarAbs(l,15,-1) && !PaginarAbs(l,15,1));
   string curto[1];
   Caso62("A vetor de texto curto",LinhasPainel(curto)==0);
   bool ok=true;
   for(int i=0;i<5;i++) { aba=i; ok=ok && LinhasPainel(itens)>0; }
   Caso62("E cinco telas sem eventos",ok && selecionados_n==0);
   for(int dpi=96;dpi<=144;dpi+=24)
      for(int f=9;f<=12;f++)
         Caso62(StringFormat("E geometria, páginas e botões DPI %d fonte %d",dpi,f),Grade62(dpi,f));
   Caso62("E interseção sem modificar ancoragem",AbsIntersecaoPainel(9,9,12,6,5,580,400) &&
          !AbsIntersecaoPainel(630,9,12,6,5,580,400));
   // Mesmo lote para a instância visual, sem conexão, ordens ou relógio do terminal.
   a.Aquecer();
   ArrayResize(a.lote,0); a.id=0;
   for(int i=0;i<20;i++) a.Adicionar(inicio_abs_teste+i*10000+5000,centro_abs_teste,20,Comprador);
   detector_abs.ProcessarPublicado(a.lote,20,a.c,true,a.lacuna,a.id,1,a.c.confirmado_ate,0,1);
   for(int i=0;i<501;i++)
     {
      long fim=a.fim_candidato+i*30000;
      ArrayResize(a.lote,0);
      if(i>0)
        {
         a.Adicionar(fim-25000,centro_abs_teste,20,Comprador);
         a.Adicionar(fim-15000,centro_abs_teste,20,Comprador);
         a.c.estabilizado_ate=fim-10000; a.c.confirmado_ate=fim-9500;
         detector_abs.ProcessarPublicado(a.lote,2,a.c,true,a.lacuna,a.id,1,fim-9500,0,2+i*2);
         ArrayResize(a.lote,0);
        }
      for(int k=0;k<10;k++) a.Adicionar(fim-2000+k*100,centro_abs_teste,20,i%2==0 ? Comprador : Vendedor);
      a.c.estabilizado_ate=fim; a.c.confirmado_ate=fim+500;
      detector_abs.ProcessarPublicado(a.lote,10,a.c,true,a.lacuna,a.id,1,fim+500,0,3+i*2);
      if(i==499) PedirRetidosAbs();
     }
   aba=2;
   Caso62("E 500 retidos e página virtual",LinhasPainel(itens)==501 && selecionados_n==500 &&
          StringFind(LinhaEventoAbs(1),"#501 ")==0 && StringFind(LinhaEventoAbs(500),"#2 ")==0);
   Caso62("A chave removida não herda ID do slot",fila_n==500 && !ResolverEventoAbs(fila_relatorio[0],e) &&
          !detector_abs.Evento(500,e));
   long rev=detector_abs.Revisao();
   ok=true;
   for(int h=0;h<4;h++) for(int f=0;f<8;f++)
     {
      horizonte_visual=h; filtro_visual=f;
      ok=ok && SelecionarAbs() && Identidade061(populacao_abs) && populacao_abs.Total()==selecionados_n &&
         comum_abs.Total()<=selecionados_n && (f!=1 || selecionados_n==250);
     }
   Caso62("E filtros e horizontes imutáveis",ok && rev==detector_abs.Revisao());
   filtro_visual=0; horizonte_visual=-1;
   ok=true;
   for(int i=0;i<5;i++) { aba=i; ok=ok && LinhasPainel(itens)>0; }
   Caso62("E cinco telas com retenção cheia e coorte comum",ok && comum_abs.Total()==499 && populacao_abs.Total()==500);
   SAbsBarra barra={};
   double v[15],pequeno[14];
   detector_abs.Ultimo(e); ContarAbsBarra(barra,0,e);
   ValoresAbsBarra(barra,e,false,pequeno); ValoresAbsBarra(barra,e,false,v);
   Caso62("G saída curta e associação ao candle de disponibilidade",pequeno[0]==EMPTY_VALUE &&
          v[12]==501 && v[13]==e.disponivel && v[14]==EMPTY_VALUE && v[0]==EMPTY_VALUE && v[1]==1);
   Caso62("G buffers sem histórico",!BuffersProntos(1) && BarraAbs(0)==-1);
   ab61_total=0; ab61_ok=0; Buffers061();
   Caso62("G 15 índices, múltiplos eventos e EMPTY_VALUE",ab61_ok==2 && ab61_total==2);
  }
#endif

void Executar62()
  {
   PrintFormat("OF062 início build=%d DPI=%d",TerminalInfoInteger(TERMINAL_BUILD),TerminalInfoInteger(TERMINAL_SCREEN_DPI));
#ifdef INTERNO062
   SaturacaoFisica62();
#endif
   SemDados62(); Horizontes62(); Retencao62(); Comparar62(); Sessao62();
   Carga62(100000); Carga62(500000); Carga62(1000000);
#ifndef BASE062
   Interface62();
#endif
   PrintFormat("OF062 RESULTADO %d/%d",ok62,n62);
  }
#ifndef ADAPTADOR062
input bool LeituraExterna062=false;
input bool ObjetosGrafico062=false;
void Clique62(string nome)
  {
   long x=0; double y=0;
   OnChartEvent(CHARTEVENT_OBJECT_CLICK,x,y,nome);
  }
void Objetos62()
  {
   Interface62();
   prefixo=StringFormat("WDO.teste062.%I64u.%I64u.",GetTickCount64(),GetMicrosecondCount());
   indicador_abs_pronto=true;
   int inicial=ObjectsTotal(0),pico=inicial;
   string testemunha="WDO.outro."+prefixo;
   if(!ObjectCreate(0,testemunha,OBJ_LABEL,0,0,0)) { Caso62("E objeto de controle",false); return; }
   ObjectSetInteger(0,testemunha,OBJPROP_TIMEFRAMES,OBJ_NO_PERIODS);
   bool ok=true;
   int amostra=0;
   for(int i=0;i<30 && !IsStopped();i++)
     {
      aba=i%5; pagina=0; diminuido=i%10==9;
      Painel(GetTickCount64()); Marcadores(); ChartRedraw();
      int n=ObjectsTotal(0);
      pico=MathMax(n,pico);
      if(i==0) amostra=n;
      if(i%10==0 && n!=amostra) ok=false;
      if(n-inicial-1!=500+linhas_anteriores+botoes_anteriores+2) ok=false;
      for(int j=0;j<linhas_anteriores;j++)
        {
         string nome=prefixo+"pl"+IntegerToString(j);
         if(ObjectFind(0,nome)<0 || ObjectGetInteger(0,nome,OBJPROP_XDISTANCE)+ObjectGetInteger(0,nome,OBJPROP_XSIZE)>painel_largura+6 ||
            ObjectGetInteger(0,nome,OBJPROP_YDISTANCE)+ObjectGetInteger(0,nome,OBJPROP_YSIZE)>ObjectGetInteger(0,prefixo+"pb0",OBJPROP_YDISTANCE))
            ok=false;
        }
     }
   diminuido=false; aba=0; pagina=0;
   Painel(GetTickCount64());
   int botoes=botoes_anteriores;
   SAbsDados de,ate;
   detector_abs.Dados(de);
   if(botoes>=8)
     {
      for(int i=0;i<5;i++)
        {
         int botao=botoes==AB_BOTOES ? i+8 : 3;
         Clique62(prefixo+"pb"+IntegerToString(botao));
         Painel(GetTickCount64());
         ok=ok && aba==(botoes==AB_BOTOES ? i : (i+1)%5);
        }
      Clique62(prefixo+"pb6");
      Clique62(prefixo+"pb7");
      Clique62(prefixo+"pb5");
      Painel(GetTickCount64());
      bool mini=diminuido && botoes_anteriores==1;
      Clique62(prefixo+"pb0");
      Painel(GetTickCount64()); Marcadores();
      detector_abs.Dados(ate);
      Caso62("E navegação, filtros, H10, minimizar e restaurar sem RESET",
             mini && !diminuido && horizonte_visual==1 && filtro_visual==1 && de.geracao==ate.geracao && de.retidos==ate.retidos);
      Clique62(prefixo+"pb2");
      Painel(GetTickCount64());
      detector_abs.Dados(ate);
      Caso62("E troca para 15s mantém eventos",parametros.janela==15 && ate.geracao==de.geracao+1 && ate.retidos==de.retidos);
      Clique62(prefixo+"pb0");
      Painel(GetTickCount64()); detector_abs.Dados(de);
      Clique62(prefixo+"pb0");
      detector_abs.Dados(ate);
      Caso62("F dois cliques confirmam RESET apenas uma vez",de.geracao==2 && ate.geracao==3 && ate.retidos==500);
     }
   else ok=false;
   ObjectsDeleteAll(0,prefixo); ChartRedraw();
   ok=ok && ObjectFind(0,testemunha)>=0;
   ObjectDelete(0,testemunha);
   indicador_abs_pronto=false;
   int fim=ObjectsTotal(0);
   PrintFormat("OF062 objetos inicial=%d pico=%d final=%d",inicial,pico,fim);
   Caso62("E objetos reais, limites e remoção",ok && inicial==fim && pico>inicial && !IsStopped());
  }
input string Indicador062="WDO_Absorption";
void Ler62(ENUM_TIMEFRAMES tf)
  {
   ResetLastError();
   PrintFormat("OF062 externo início %s %s",_Symbol,EnumToString(tf));
   // O build 6380 inclui os quatro títulos de grupo na lista posicional.
   int handle=iCustom(_Symbol,tf,Indicador062,"Captura",50,Estabilizar500,"Detecção experimental",Abs10s,3.0,70.0,60.0,100.0,
                      10,3,2,1,1,95.0,20,"Acompanhamento experimental",5,2,2,500,"Interface",250,false,false,9);
   if(handle==INVALID_HANDLE) { PrintFormat("OF062 handle inválido %d",GetLastError()); return; }
   for(int i=0;i<100 && !IsStopped() && BarsCalculated(handle)<3;i++) Sleep(25);
   ResetLastError();
   int calculadas=BarsCalculated(handle),lidos=0;
   PrintFormat("OF062 BarsCalculated=%d erro=%d",calculadas,GetLastError());
   if(calculadas>=3)
      for(int i=0;i<15 && !IsStopped();i++)
        {
         double v[3],parcial[1];
         ResetLastError();
         int n=CopyBuffer(handle,i,0,3,v),p=CopyBuffer(handle,i,1,1,parcial);
         if(n==3 && p==1 && v[1]==parcial[0]) lidos++;
         PrintFormat("OF062 externo índice %d n=%d p=%d erro=%d anterior=%s",i,n,p,GetLastError(),
                     p!=1 ? "N/D" : (parcial[0]==EMPTY_VALUE ? "EMPTY_VALUE" : DoubleToString(parcial[0],6)));
        }
   PrintFormat("OF062 externo %s %d/15 leituras integrais e parciais",EnumToString(tf),lidos);
   IndicatorRelease(handle);
  }
void OnStart()
  {
   if(ObjetosGrafico062) Objetos62();
   if(LeituraExterna062) { Ler62(PERIOD_M1); Ler62(PERIOD_M5); Ler62(PERIOD_M1); }
   else if(!ObjetosGrafico062) Executar62();
  }
#endif
