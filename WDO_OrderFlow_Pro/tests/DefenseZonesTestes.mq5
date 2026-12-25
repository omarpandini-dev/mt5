#property description "Etapa 07 • testes sintéticos. Usar em gráfico isolado."
#define BASE062
#define ADAPTADOR062
#include "AbsorptionEstabilidadeTestes.mq5"
#define SCORE_TESTE
#include "../WDO_AbsorptionScore.mq5"

int casos07,aprovados07;
const long base07=(long)D'2026.12.16 12:15:00'*1000;
SAbsEvento molde07;
void Verificar07(string nome,bool ok)
  {
   casos07++;
   if(ok) aprovados07++;
   PrintFormat("OF07Z %03d %s | %s",casos07,ok ? "OK" : "FALHOU",nome);
  }
void Preparar07(CDefenseZones &z,int capacidade=500,int idade=300)
  {
   SConfigDefesa op; op.Padrao(); op.capacidade=capacidade; op.idade=idade;
   z.Configurar(op,"WDO.TESTE","Sintética","Instância A");
  }
SAbsEvento Formacao07(long id,long nivel,long seg=0,LadoNegocio lado=Comprador,int largura=0)
  {
   SAbsEvento e=molde07;
   e.id=id; e.episodio_id=id; e.disponivel=base07+1000*seg; e.estabilizada=e.disponivel-500;
   e.origem.janela.qualidade.ate=e.estabilizada;
   e.origem.janela.qualidade.de_exclusivo=e.estabilizada-10000;
   e.origem.inferior=nivel; e.origem.superior=nivel+largura; e.origem.principal=nivel;
   e.origem.passivo=lado; e.origem.agressor=lado==Comprador ? Vendedor : Comprador;
   e.origem.id_primeiro=id*10; e.origem.id_ultimo=id*10+9;
   return e;
  }
bool Entrar07(CDefenseZones &z,const SAbsEvento &e)
  {
   SScore s; s.Formar(e);
   return z.Associar(e,s);
  }
void Testes07()
  {
   CDefenseZones z;
   Preparar07(z);
   Verificar07("Zero regiões",z.n==0 && z.ativas==0);
   SAbsEvento a=Formacao07(1,100);
   Verificar07("Compradora",Entrar07(z,a) && z.n==1 && z.zonas[0].lado==Comprador && z.zonas[0].criada==a.disponivel);
   if(z.n==0) return;
   Verificar07("Reentrega",!Entrar07(z,a) && z.zonas[0].associados==1);
   double v=z.zonas[0].volume;
   long prazo=z.zonas[0].prazo;
   Verificar07("Sobreposição temporal",Entrar07(z,Formacao07(2,101,5)) && z.zonas[0].relacionados==1);
   a=Formacao07(3,101,18); a.origem.id_primeiro=25;
   Verificar07("IDs sobrepostos",Entrar07(z,a) && z.zonas[0].relacionados==2);
   a=Formacao07(4,101,30); a.relacao.anterior=3;
   Verificar07("Relacionado explícito",Entrar07(z,a) && z.zonas[0].relacionados==3);
   a=Formacao07(5,101,45); a.episodio_id=1;
   Verificar07("Episódio comum",Entrar07(z,a) && z.zonas[0].independentes==1);
   Verificar07("Volume e validade preservados",z.zonas[0].volume==v && z.zonas[0].prazo==prazo);
   Verificar07("Reforço a 1 tick e janelas disjuntas",Entrar07(z,Formacao07(6,102,55)) && z.zonas[0].estado==DzReforcada &&
      z.zonas[0].independentes==2 && z.zonas[0].volume==2*v);
   Verificar07("Limite de largura",Entrar07(z,Formacao07(7,103,70)) && z.zonas[0].Largura()==3 &&
      PertoAbs(PrecoDoIndice(z.zonas[0].alto,0.5)-PrecoDoIndice(z.zonas[0].baixo,0.5),1.5));
   Verificar07("Sem cadeia transitiva",Entrar07(z,Formacao07(8,104,90)) && z.n==2);
   Verificar07("Fora da distância",Entrar07(z,Formacao07(9,110,91)) && z.n==3);
   Verificar07("Vendedora em conflito",Entrar07(z,Formacao07(10,100,92,Vendedor)) && z.n==4 &&
      z.zonas[3].lado==Vendedor && z.zonas[0].conflito && z.zonas[3].conflito);
   EventoFluxo t={}; t.simbolo="WDO.TESTE"; t.segmento=1; t.id=120; t.valido=true;
   t.bruto.time_msc=base07+93000; t.indice=98;
   z.Negocio(t,t.bruto.time_msc-1);
   Verificar07("Provisório não rompe",z.zonas[0].estado==DzReforcada);
   z.Negocio(t,t.bruto.time_msc);
   Verificar07("Toque comprador",z.zonas[0].estado==DzRompida && z.zonas[0].limite==100 && z.zonas[0].distancia==2 &&
      z.zonas[0].anterior==DzReforcada && z.zonas[0].negocio==120 && !z.zonas[3].conflito);
   t.id++; t.indice=102; t.bruto.time_msc++;
   z.Negocio(t,t.bruto.time_msc);
   Verificar07("Toque vendedor",z.zonas[3].estado==DzRompida && z.zonas[3].negocio==121 && z.zonas[0].negocio==120);
   z.Revisar(1,1,0,0,base07+95000,"Tardia");
   Verificar07("Revisão após fim",z.zonas[0].estado==DzRompida && z.zonas[0].qualidade==ScoreInvalidado);
   Preparar07(z);
   Entrar07(z,Formacao07(1,100)); Entrar07(z,Formacao07(2,102,1)); Entrar07(z,Formacao07(3,101,2));
   Verificar07("Duas elegíveis, mais recente",z.n==2 && z.zonas[1].ultimo==3);
   Verificar07("Empate final e interseção",MelhorDefesa(0,1,1,1,0,1,1,2) && MelhorDefesa(0,2,1,2,0,1,2,1));
   a=Formacao07(4,100,20); a.origem.id_primeiro=0;
   Verificar07("Sem prova",Entrar07(z,a) && z.zonas[0].independentes==1);
   z.Suspender(true,base07+21000); z.Avancar(base07+400000);
   Verificar07("Suspensão impede expiração",z.zonas[0].estado==DzSuspensa);
   z.Suspender(false,base07+30000); z.Avancar(base07+120000);
   Verificar07("Expiração sem reforço",z.zonas[0].estado==DzExpirada && z.zonas[1].Aberta());
   Verificar07("Após prazo, novo ID",Entrar07(z,Formacao07(5,100,130)) && z.n==3 && z.zonas[2].id==3);
   z.Revisar(0,0,base07+125000,base07+125000,base07+140000,"Tardia");
   Verificar07("Evidência tardia",z.zonas[2].estado==DzQualidade && z.zonas[0].qualidade==ScoreValido);
   Preparar07(z,2,60);
   Entrar07(z,Formacao07(1,100)); Entrar07(z,Formacao07(2,100,30));
   z.Avancar(base07+60000);
   Verificar07("Idade máxima",z.zonas[0].estado==DzExpirada && z.zonas[0].fim==base07+60000);
   for(int j=0;j<4;j++)
     {
      Preparar07(z); Entrar07(z,Formacao07(1,100));
      a=Formacao07(2,100,20);
      if(j==0) a.origem.sessao.inicio++;
      if(j==1) a.origem.janela.qualidade.segmento++;
      if(j==2) a.geracao++;
      if(j==3) z.Encerrar(base07+10000,"RESET");
      Verificar07("Isolamento sessão/segmento/geração/RESET "+IntegerToString(j),
         Entrar07(z,a) && z.n==2 && z.zonas[1].id!=z.zonas[0].id && (j!=3 || z.zonas[0].estado==DzEncerrada));
     }
   z.Encerrar(base07+21000,"Lacuna",true);
   Verificar07("Lacuna",z.zonas[1].estado==DzQualidade && z.ativas==0);
   Preparar07(z);
   Entrar07(z,Formacao07(1,100)); t.indice=98; t.bruto.time_msc=base07-1;
   z.Negocio(t,base07+10000);
   Verificar07("Sem antecipação",z.zonas[0].estado==DzInicial);
   a=Formacao07(2,101,5); a.simbolo="DOL.TESTE";
   Verificar07("Contrato isolado",!Entrar07(z,a) && z.n==1);
   Entrar07(z,Formacao07(2,99,10)); t.bruto.time_msc=base07+9900; z.Negocio(t,base07+10000);
   Verificar07("Não desloca limite anterior",z.zonas[0].estado==DzRompida && z.zonas[0].limite==100);
   Verificar07("Reforço posterior ao toque marcado",z.zonas[0].qualidade==ScoreComprometido && z.zonas[0].anterior==DzInicial);
   Preparar07(z);
   for(int i=1;i<=500;i++) Entrar07(z,Formacao07(i,100+3*i));
   Verificar07("Capacidade máxima",z.n==500 && z.ativas==500);
   Verificar07("Saturação protegida",!Entrar07(z,Formacao07(501,1900)) && z.recusas==1 && z.zonas[0].id==1);
   z.Revisar(1,1,0,0,base07+1000,"Evidência N/D");
   Verificar07("Reutilização sem troca de ID",Entrar07(z,Formacao07(502,1900,2)) && z.n==500 && z.zonas[0].id==501);
   z.Revisar(1,1,0,0,base07+3000,"Revisão antiga");
   Verificar07("ID removido",z.zonas[0].estado==DzInicial);
   Preparar07(z);
   a=Formacao07(1,100); a.qualidade_formacao=AbsEvidenciaND;
   Verificar07("Qualidade impede criação",!Entrar07(z,a) && z.n==0);
   Preparar07(z);
   for(int i=0;i<1000;i++) Entrar07(z,Formacao07(i+1,100,i/10));
   Verificar07("Mil sobreposições",z.n==1 && z.zonas[0].associados==1000 && z.zonas[0].independentes==1 && z.zonas[0].volume==v);
  }

long cursor07;
void Iniciar07(CEnsaioAbs &a)
  {
   SConfigDefesa cfg; cfg.Padrao();
   camada.Configurar(cfg,a.contrato.nome,"Ensaio","07");
   cursor07=0;
  }
void Camada07(CEnsaioAbs &a)
  {
   SAbsDados d; a.detector.Dados(d);
   for(int j=0;j<ArraySize(a.lote);j++)
     {
      if(a.lote[j].id<=cursor07) continue;
      camada.defesa.Negocio(a.lote[j],a.c.estabilizado_ate);
      cursor07=a.lote[j].id;
     }
   camada.defesa.Avancar(a.c.estabilizado_ate);
   camada.Sincronizar(a.detector,d,a.c.confirmado_ate,d.evidencia_id>0);
  }
void Medir07(string nome,ulong inicio,const MedicaoFluxo &tempo,CEnsaioAbs &a,int maximo,bool ok)
  {
   PrintFormat("OF07 MED %s total %.3f média %.4f P50<=%.3f P95<=%.3f P99<=%.3f pico %.3f ms | %I64d B | máx eventos %d regiões %d objetos 0 recusas %I64d falha %d",
      nome,(GetMicrosecondCount()-inicio)/1000.0,tempo.Media()/1000,tempo.TetoPercentil(50)/1000.0,
      tempo.TetoPercentil(95)/1000.0,tempo.TetoPercentil(99)/1000.0,tempo.pico/1000.0,
      a.detector.Bytes()+camada.Bytes(),maximo,camada.defesa.n,camada.defesa.recusas,(int)!ok);
  }
void Episodios07()
  {
   CEnsaioAbs a;
   a.Padrao(); a.Aquecer(); Iniciar07(a);
   MedicaoFluxo tempo={};
   ulong inicio=GetMicrosecondCount();
   for(int i=0;i<1100;i++)
     {
      ulong antes=GetMicrosecondCount();
      Episodio62(a,i);
      Camada07(a);
      tempo.Somar(GetMicrosecondCount()-antes);
     }
   SAbsDados d; a.detector.Dados(d);
   bool ok=d.retidos==500 && d.removidos==600 && camada.falhas==0 && camada.defesa.criadas>1;
   Medir07("1100 episódios",inicio,tempo,a,d.retidos,ok);
   Verificar07("Retenção rotativa",ok);
  }

void Carga07(int n)
  {
   CEnsaioAbs a;
   a.Padrao(); a.Aquecer(); a.Amostra(ComprasTeste);
   SAbsDados d={};
   int maximo=1; Iniciar07(a); Camada07(a);
   MedicaoFluxo ciclos={};
   ulong inicio=GetMicrosecondCount();
   for(int pos=0;pos<n;)
     {
      int qtd=MathMin(AB_LOTE,n-pos);
      if(ArrayResize(a.lote,qtd,AB_LOTE)!=qtd) { Verificar07("Carga memória",false); return; }
      long ms=a.fim_candidato+1+pos/64;
      for(int j=0;j<qtd;j++) a.Registro(a.lote[j],ms+j/64,centro_abs_teste+j%3,2,j%2==0 ? Comprador : Vendedor);
      ulong antes=GetMicrosecondCount();
      a.Entregar(ms+(qtd-1)/64);
      Camada07(a);
      ciclos.Somar(GetMicrosecondCount()-antes);
      pos+=qtd;
      a.detector.Dados(d); maximo=MathMax(maximo,d.retidos);
     }
   SAcumuladosAgregacao ac;
   a.detector.Acumulados(ac);
   bool ok=d.negocios==n+30 && d.validos==n+30 && d.id==n+30 && d.perdidos==0 && d.retidos==1 &&
           ac.desde_inicio.negocios==n+30 && ac.desde_inicio.compra==n+600 && ac.desde_inicio.venda==n;
   Medir07(IntegerToString(n),inicio,ciclos,a,maximo,ok);
   Verificar07("Carga rajadas de 64 negócios/ms "+IntegerToString(n),ok);
  }

void Comparar07()
  {
   CEnsaioAbs a;
   a.Padrao(); a.Aquecer(); Iniciar07(a);
   for(int i=0;i<12;i++)
     {
      Episodio62(a,i,true); Camada07(a);
      long fim=a.fim_candidato+i*30000;
      if(i%4!=3)
        {
         long ms=fim+6000+(i%4)*5000;
         a.Adicionar(ms,centro_abs_teste+i%3+(i%3==0 ? -2 : 2),10,Comprador);
         a.Entregar(ms); Camada07(a);
        }
     }
   a.Avancar(a.fim_candidato+360000);
   Tardia62(a,a.fim_candidato+7000); Camada07(a);
   Verificar07("12 scores após sequência pareada",camada.scores[11].id==12 && camada.falhas==0);
   SAbsEvento e;
   SAbsDados d={}; a.detector.Dados(d);
   for(int i=0;i<d.retidos;i++)
     {
      if(!a.detector.Evento(i,e)) { Verificar07("H leitura",false); return; }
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
   Verificar07("H integridade da amostra pareada e revisão",d.retidos==12 && d.perdidos==0 && d.revisados>0 && Identidade061(r));
  }
void Sessao07()
  {
   CEnsaioAbs a;
   a.Padrao(); Iniciar07(a);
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
         camada.defesa.Encerrar(ms,"RESET");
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
      Camada07(a);
      tempo.Somar(GetMicrosecondCount()-antes);
      a.detector.Dados(d); maximo=MathMax(maximo,d.retidos);
     }
   a.Avancar((long)D'2026.12.21 09:00'*1000,false);
   a.detector.Dados(d);
   bool ok=d.retidos==0 && d.perdidos==0 && d.negocios==10800 && d.segmento==3 && d.geracao==25;
   Medir07("12h simuladas + salto de fim de semana",inicio,tempo,a,maximo,ok);
   Verificar07("F 12h, 12 RESETs, seis janelas, três segmentos, inatividade",ok);
  }

bool Grade07(int dpi,int fonte)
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
void Buffers07()
  {
   ArrayResize(bCompra,2);
   ArrayResize(bVenda,2);
   ArrayResize(bPreco,2);
   ArrayResize(bVolume,2);
   ArrayResize(bDelta,2);
   ArrayResize(bDeltaPct,2);
   ArrayResize(bRelativo,2);
   ArrayResize(bConcentracao,2);
   ArrayResize(bAmplitude,2);
   ArrayResize(bEstado,2);
   ArrayResize(bQualidade,2);
   ArrayResize(bQuantidade,2);
   ArrayResize(bId,2);
   ArrayResize(bMercado,2);
   ArrayResize(bCobertura,2);
   ArrayResize(bSC,2);
   ArrayResize(bSV,2);
   ArrayResize(bIC,2);
   ArrayResize(bIV,2);
   ArrayResize(bQC,2);
   ArrayResize(bQV,2);
   ArrayResize(bMinC,2);
   ArrayResize(bMaxC,2);
   ArrayResize(bMedC,2);
   ArrayResize(bZC,2);
   ArrayResize(bEC,2);
   ArrayResize(bMinV,2);
   ArrayResize(bMaxV,2);
   ArrayResize(bMedV,2);
   ArrayResize(bZV,2);
   ArrayResize(bEV,2);
   nbar=2; LimparBuffers();
   SAbsEvento e; detector_abs.Ultimo(e);
   abertura_atual=(datetime)(e.disponivel/1000-31);
   PublicarScore();
   Verificar07("15–20 ambos os lados",bSC[1]!=EMPTY_VALUE && bSV[1]!=EMPTY_VALUE && bIC[1]==500 && bIV[1]==501 &&
      bQC[1]==ScoreValido && bQV[1]==ScoreValido);
   Verificar07("21–30 faixas e estados",bMinC[1]==bMaxC[1] && bMinV[1]==bMaxV[1] && bMedC[1]<=100 && bMedV[1]<=100 &&
      bZC[1]!=bZV[1] && bEC[1]>=1 && bEC[1]<=7 && bEV[1]>=1 && bEV[1]<=7);
   Verificar07("Candle anterior intacto",bSV[0]==EMPTY_VALUE && bIV[0]==EMPTY_VALUE && bZC[0]==EMPTY_VALUE);
   abertura_atual-=120; PublicarScore();
   Verificar07("Disponibilidade futura excluída",bIV[1]!=501 && bIC[1]!=500);
   nbar=0;
  }
void Clique07(int b)
  {
   long x=0; double y=0;
   string nome=prefixo+"pb"+IntegerToString(b);
   OnChartEvent(CHARTEVENT_OBJECT_CLICK,x,y,nome);
  }
void Interface07()
  {
   CEnsaioAbs a;
   a.Padrao(); Iniciar07(a); DefinirVisual07(); digitos=1; parametros=a.cfg; contrato_abs=a.contrato;
   detector_abs.Configurar(parametros,contrato_abs);
   for(int i=0;i<7;i++) detector_abs.IntervaloSessao(i,0,86400);
   SAbsEvento e;
   SLayoutAbs l;
   string itens[AB_ITENS];
   Verificar07("A vazio, negativo e índice igual ao tamanho",!detector_abs.Evento(-1,e) && !detector_abs.Evento(0,e) &&
          LinhaEventoAbs(0)=="N/D" && LinhaEventoAbs(1)=="N/D");
   detector_abs.ProcessarPublicado(a.lote,1,a.c,true,a.lacuna,1,1,0,0,0);
   detector_abs.ProcessarPublicado(a.lote,-1,a.c,true,a.lacuna,1,1,0,0,0);
   SAbsDados d={}; detector_abs.Dados(d);
   Verificar07("A lote inválido rejeitado sem mutação",d.ciclos==0 && d.id==0);
   Verificar07("A reprodução 652, 15 linhas a 120 DPI",LayoutAbs(514,720,120,9,false,l) && PaginarAbs(l,15,0) &&
          l.visiveis==15 && l.visiveis<=ArraySize(textos_linhas) && l.visiveis<=ArraySize(tooltips_linhas));
   for(int i=0;i<l.visiveis;i++) { textos_linhas[i]=""; tooltips_linhas[i]=""; }
   Verificar07("A página negativa e além do total",!PaginarAbs(l,15,-1) && !PaginarAbs(l,15,1));
   string curto[1];
   Verificar07("A vetor de texto curto",LinhasPainel(curto)==0);
   bool ok=true;
   for(int i=0;i<7;i++) { aba=i; ok=ok && LinhasPainel(itens)>0; }
   Verificar07("E sete telas sem eventos",ok && selecionados_n==0);
   for(int dpi=96;dpi<=144;dpi+=24)
      for(int f=9;f<=12;f++)
         Verificar07(StringFormat("E geometria, páginas e botões DPI %d fonte %d",dpi,f),Grade07(dpi,f));
   Verificar07("E interseção sem modificar ancoragem",AbsIntersecaoPainel(9,9,12,6,5,580,400) &&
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
      detector_abs.Dados(d); camada.defesa.Avancar(fim); camada.Sincronizar(detector_abs,d,fim+500);
     }

   long rev=detector_abs.Revisao(),versao=camada.versao;
   ok=true;
   for(int h=0;h<4;h++) for(int f=0;f<8;f++)
     {
      horizonte_visual=h; filtro_visual=f;
      ok=ok && SelecionarAbs() && Identidade061(populacao_abs) && populacao_abs.Total()==selecionados_n &&
         comum_abs.Total()<=selecionados_n && (f!=1 || selecionados_n==250);
     }
   filtro_visual=0; horizonte_visual=-1;
   Verificar07("Filtros visuais",ok && rev==detector_abs.Revisao() && versao==camada.versao);
   for(int i=0;i<7;i++) { aba=i; ok=ok && LinhasPainel(itens)>0; }
   Verificar07("Sete telas e retenção cheia",ok && camada.defesa.n>0 && selecionados_n==500);
   ab61_total=0; ab61_ok=0; Buffers061();
   Verificar07("Compatibilidade 0 a 14",ab61_ok==2 && ab61_total==2);
   if(_Period==PERIOD_M1) Buffers07();
   ulong inicio_est=GetMicrosecondCount();
   camada.estatistica.Gerar(detector_abs,camada.scores);
   PrintFormat("OF07 estatísticas 500 retidos %.3f ms %I64d B", (GetMicrosecondCount()-inicio_est)/1000.0,camada.Bytes());
   camada.estatistica.Emitir(); camada.estatistica.Limpar();
   int antes=ObjectsTotal(0);
   prefixo=StringFormat("WDO.ABS.110.teste.%I64u.",GetMicrosecondCount());
   indicador_abs_pronto=true;
   aba=0; Painel(GetTickCount64());
   if(botoes_anteriores>=16)
     {
      bool navegou=true;
      for(int i=0;i<7;i++)
        {
         Clique07(8+i); Painel(GetTickCount64()); navegou=navegou && aba==i;
#ifdef CAPTURA07
         ChartRedraw(0);
         ChartScreenShot(0,"Score07-"+IntegerToString(i)+".png",1280,720,ALIGN_LEFT);
         Sleep(150);
#endif
        }
      Verificar07("Navegação direta",navegou);
      Clique07(15); Painel(GetTickCount64());
      if(botoes_anteriores==24)
        {
         for(int i=16;i<24;i++) { Clique07(i); Painel(GetTickCount64()); }
         Verificar07("Controles apenas visuais",verScoreMinimoVisual==20 && !verExibirMarcadores && !verExibirRegioes &&
            verNumeroScore && !verDetalhesTooltip && rev==detector_abs.Revisao() && versao==camada.versao);
         DefinirVisual07(); lista_versao=-1; revisao_visual07++; revisao_selecao=-1;
        }
      Clique07(15); Clique07(5); Painel(GetTickCount64()); Clique07(0); Painel(GetTickCount64());
      Verificar07("Minimização e restauração",!diminuido && botoes_anteriores>=16);
     }
   int pico=0; ulong inicio=GetMicrosecondCount();
   MedicaoFluxo tempo={};
   for(int i=0;i<35;i++)
     {
      ulong de=GetMicrosecondCount();
      aba=i%7; pagina=i%3; filtro_visual=i%8; refazer_marcadores=true;
      Painel(GetTickCount64()); Marcadores(); DesenharDefesas();
      ChartRedraw(0); pico=MathMax(pico,ObjectsTotal(0)-antes);
      tempo.Somar(GetMicrosecondCount()-de);
     }
   PrintFormat("OF07 MED visual 35 interações %.3f média %.4f P50<=%.3f P95<=%.3f P99<=%.3f pico %.3f ms | %I64d B | regiões %d faixas %d objetos %d recusas %I64d",
      (GetMicrosecondCount()-inicio)/1000.0,tempo.Media()/1000,tempo.TetoPercentil(50)/1000.0,
      tempo.TetoPercentil(95)/1000.0,tempo.TetoPercentil(99)/1000.0,tempo.pico/1000.0,
      detector_abs.Bytes()+camada.Bytes(),camada.defesa.n,pico_objetos,pico,camada.defesa.recusas);
   ObjectsDeleteAll(0,prefixo);
   Verificar07("Objetos limitados e removidos",pico>=500 && pico<=500+AB_LINHAS+AB_BOTOES+2+LimiteFaixasGraficas && ObjectsTotal(0)==antes);
   indicador_abs_pronto=false;
  }
void Ler07(ENUM_TIMEFRAMES tf)
  {
   ResetLastError();
   PrintFormat("OF07 externo início %s %s",_Symbol,EnumToString(tf));
   // O build 6380 inclui os quatro títulos de grupo na lista posicional.
   int handle=iCustom(_Symbol,tf,"WDO_AbsorptionScore","Captura",50,Estabilizar500,"Detecção experimental",Abs10s,3.0,70.0,60.0,100.0,
                      10,3,2,1,1,95.0,20,"Acompanhamento experimental",5,2,2,500,"Interface",250,false,false,9);
   if(handle==INVALID_HANDLE) { Verificar07("Handle "+IntegerToString(GetLastError()),false); return; }
   for(int i=0;i<100 && !IsStopped() && BarsCalculated(handle)<3;i++) Sleep(25);
   ResetLastError();
   int calculadas=BarsCalculated(handle),lidos=0;
   PrintFormat("OF07 BarsCalculated=%d erro=%d",calculadas,GetLastError());
   if(calculadas>=3)
      for(int i=0;i<31 && !IsStopped();i++)
        {
         double v[3],parcial[1];
         ResetLastError();
         int n=CopyBuffer(handle,i,0,3,v),p=CopyBuffer(handle,i,1,1,parcial);
         if(n==3 && p==1 && v[1]==parcial[0] && v[1]==EMPTY_VALUE) lidos++;
         PrintFormat("OF07 externo índice %d n=%d p=%d erro=%d anterior=%s",i,n,p,GetLastError(),
                     p!=1 ? "N/D" : (parcial[0]==EMPTY_VALUE ? "EMPTY_VALUE" : DoubleToString(parcial[0],6)));
        }
   PrintFormat("OF07 externo %s %d/31 leituras integrais e parciais",EnumToString(tf),lidos);
   IndicatorRelease(handle);
   Verificar07("31 buffers "+EnumToString(tf),lidos==31);
  }

// Exercita o mesmo caminho da produção, com a fonte sintética da Etapa 06.
void Passo07(CEnsaioAbs &a,COrderFlowEngine &origem,CFonteAbsTeste &f,long alvo,ulong ms)
  {
   origem.AtualizarCom(f,alvo,true,true,false,ms);
   a.detector.Processar(origem,alvo,(datetime)(alvo/1000),ms);
   camada.Processar(origem,a.detector,alvo);
  }
void Integracao07()
  {
   CEnsaioAbs a; a.Padrao(); Iniciar07(a);
   COrderFlowEngine origem;
   CFonteAbsTeste f;
   ConfigFluxo cfg={128,256,2000,30000,50000,10,0,500};
   origem.Configurar(cfg,a.contrato); a.detector.AlinharFonte(origem);
   long base=inicio_abs_teste;
   f.Negocio(base,1);
   Passo07(a,origem,f,base,1000);
   for(int i=0;i<23;i++) f.Negocio(base+5000+10000*i,20);
   for(int i=0;i<10;i++) f.Negocio(base+238000+100*i,20);
   for(int i=1;i<=240;i++)
     {
      Passo07(a,origem,f,base+i*1000,1000+i*1000);
      Passo07(a,origem,f,base+i*1000,1600+i*1000);
     }
   SAbsDados d; a.detector.Dados(d);
   PrintFormat("OF07 fluxo único %I64d negócios retidos %d regiões %d fronteira %I64d",d.negocios,d.retidos,camada.defesa.n,d.fronteira);
   Verificar07("Cadeia pública e aquecimento",d.negocios==33 && d.retidos==1 && camada.defesa.n==1 && camada.scores[0].qualidade==ScoreValido);
   if(camada.defesa.n!=1) return;
   long ms=base+240500;
   f.Negocio(ms,1); f.ticks[ArraySize(f.ticks)-1].last=5781.5;
   Passo07(a,origem,f,ms,242000);
   Verificar07("Mesmo anel aguarda estabilização",camada.defesa.zonas[0].Aberta());
   Passo07(a,origem,f,ms,242600);
   Verificar07("Mesmo anel rompe uma vez",camada.defesa.zonas[0].estado==DzRompida && camada.defesa.zonas[0].negocio==34);
   double score=camada.scores[0].inicial.total;
   int n=ArraySize(f.ticks);
   ArrayResize(f.ticks,n+1);
   f.ticks[n]=f.ticks[n-1]; f.ticks[n-1]=f.ticks[n-2];
   Passo07(a,origem,f,ms+1,242700);
   a.detector.Dados(d);
   PrintFormat("OF07 revisão pública tardias %I64d qualidade %d regiões %d",d.tardias,camada.scores[0].qualidade,camada.defesa.zonas[0].qualidade);
   Verificar07("Tardia pública preserva score e toque",d.tardias==1 && camada.scores[0].qualidade==ScoreInvalidado &&
      camada.scores[0].inicial.total==score && camada.defesa.zonas[0].qualidade==ScoreInvalidado &&
      camada.defesa.zonas[0].negocio==34 && d.perdidos==0);
  }

void OnStart()
  {
   PrintFormat("OF07 início build %d DPI %d",TerminalInfoInteger(TERMINAL_BUILD),TerminalInfoInteger(TERMINAL_SCREEN_DPI));
   CEnsaioAbs a; a.Padrao(); a.Aquecer(); a.Amostra(VendasTeste);
   if(!a.detector.Ultimo(molde07)) { Verificar07("Molde",false); return; }
   Testes07(); Integracao07(); Comparar07(); Episodios07(); Sessao07();
   Carga07(100000); Carga07(500000); Carga07(1000000);
   Interface07(); Ler07(PERIOD_M1); Ler07(PERIOD_M5); Ler07(PERIOD_M1);
   PrintFormat("OF07Z RESULTADO %d/%d",aprovados07,casos07);
  }
