#property description "Auditoria determinística de horizontes, coortes e compatibilidade de absorção."

#define AB_ADAPTADOR_TESTES
#include "AbsorptionEngineTestes.mq5"

int ab61_total,ab61_ok,ab61_cargas,ab61_cargas_ok;

void Conferir061(string nome,bool ok)
  {
   ab61_total++;
   if(ok) ab61_ok++;
   PrintFormat("OF061 %02d %s | %s",ab61_total,ok ? "OK" : "FALHOU",nome);
  }

void CompararPadrao061()
  {
   CEnsaioAbs a;
   a.Padrao(); a.Aquecer();
   for(int i=0;i<12;i++)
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
      bool buy=i%2==0;
      a.Amostra(buy ? ComprasTeste : VendasTeste,centro_abs_teste+i%3,fim);
      ArrayResize(a.lote,0);
      if(i%3!=0)
        {
         int direcao=(buy ? 1 : -1)*(i%3==1 ? 1 : -1);
         a.Adicionar(fim+3000,centro_abs_teste+i%3+2*direcao,15,Comprador);
        }
      a.Entregar(fim+5000);
     }
   SAbsEvento e;
   for(int i=0;a.detector.Evento(i,e);i++)
     {
      SAbsMetricas m=e.origem;
      PrintFormat("OF061 COMP %I64d|%I64d|%I64d|%I64d|%d|%d|%d|%I64d|%I64d|%I64d|%I64d|%.5f|%.5f|%.5f|%.5f|%d|%I64d|%I64d|%d|%I64d",
         e.id,e.geracao,m.janela.qualidade.segmento,e.disponivel,m.janela.segundos,m.agressor,m.passivo,m.principal,
         m.inferior,m.superior,m.janela.qualidade.ate,m.janela.totais.Total(),m.janela.totais.Delta(),m.relativo.valor,
         m.concentracao.valor,m.timestamps_regiao,m.amplitude,m.progresso_max,e.estado,e.desfecho_msc);
     }
   SAbsDados d;
   a.detector.Dados(d);
   PrintFormat("OF061 COMP TOTAIS %I64d|%I64d|%I64d|%I64d|%I64d|%I64d|%I64d|%I64d",
               d.candidatos_buy,d.candidatos_sell,d.respostas,d.continuacoes,d.sem_desfecho,d.avaliacoes,d.bloqueadas,d.perdidos);
  }

#ifndef AB_BASELINE_109
void NovoCandidato061(CEnsaioAbs &a)
  {
   a.Padrao(); a.Aquecer(); a.Amostra(ComprasTeste);
   ArrayResize(a.lote,0);
  }
bool Estado061(CEnsaioAbs &a,int h,EstadoAbsorcao estado)
  {
   SAbsEvento e;
   return a.detector.Ultimo(e) && e.horizontes[h].estado==estado;
  }
bool Identidade061(const SAbsEstatistica &r)
  {
   if(r.avaliacoes>0 && r.avaliacoes!=r.bloqueadas+r.Total()) return false;
   for(int h=0;h<AB_HORIZONTES;h++)
     {
      long soma=0;
      for(int i=0;i<9;i++)
        {
         if(r.estados[h][i]<0) return false;
         soma+=r.estados[h][i];
        }
      if(soma!=r.Total()) return false;
     }
   return true;
  }

void Horizontes061()
  {
   CEnsaioAbs a;
   SAbsEvento e;
   const int toques[]={3000,8000,12000,25000,5000,30000};
   for(int i=0;i<ArraySize(toques);i++)
     {
      NovoCandidato061(a);
      long fim=a.fim_candidato;
      a.Adicionar(fim+toques[i],centro_abs_teste-2,11,Vendedor);
      a.Entregar(fim+toques[i]); a.Avancar(fim+30000);
      bool ok=a.detector.Ultimo(e) && e.id==1;
      for(int h=0;h<AB_HORIZONTES;h++)
        {
         bool tocou=toques[i]<=AbsHorizontes[h]*1000;
         ok=ok && e.horizontes[h].estado==(tocou ? AbsRespostaContraria : AbsSemDesfecho) &&
            e.horizontes[h].toque==(tocou ? fim+toques[i] : 0) && e.horizontes[h].metricas_fechadas &&
            e.horizontes[h].negocios==(tocou ? 1 : 0);
        }
      Conferir061("Primeiro toque contrário no deslocamento de "+IntegerToString(toques[i])+" ms",ok);
     }
   NovoCandidato061(a);
   long fim=a.fim_candidato;
   a.Adicionar(fim+4000,centro_abs_teste+3,12,Comprador);
   a.Adicionar(fim+12000,centro_abs_teste-4,14,Vendedor);
   a.Entregar(fim+12000); a.Avancar(fim+30000); a.detector.Ultimo(e);
   Conferir061("Continuação aos 4s permanece nos quatro horizontes após movimento contrário aos 12s",
               e.estado==AbsContinuacao && e.horizontes[3].resultado==AbsContinuacao &&
               e.horizontes[3].toque==fim+4000 && e.horizontes[3].tempo_contrario==12000 &&
               e.horizontes[3].exc_contraria==4 && e.horizontes[3].exc_favoravel==3 &&
               e.horizontes[3].negocios==2 && e.horizontes[3].compra==12 && e.horizontes[3].venda==14);
   NovoCandidato061(a); fim=a.fim_candidato;
   a.Adicionar(fim+8000,centro_abs_teste+2,11,Comprador);
   a.Entregar(fim+8000);
   Conferir061("Continuação entre 5s e 10s conserva expiração primária",a.Ultimo(AbsSemDesfecho) && Estado061(a,1,AbsContinuacao));

   NovoCandidato061(a); fim=a.fim_candidato; a.Avancar(fim+29999);
   Conferir061("Horizonte de 30s permanece pendente um milissegundo antes do prazo",Estado061(a,3,AbsCandidato));
   a.Avancar(fim+30000); a.detector.Ultimo(e);
   Conferir061("Ausência coberta expira exatamente em 30s",e.horizontes[3].estado==AbsSemDesfecho &&
               e.horizontes[3].fronteira==fim+30000 && e.horizontes[3].negocios==0 && !e.horizontes[3].tem_ultimo);

   for(int permutacao=0;permutacao<2;permutacao++)
     {
      NovoCandidato061(a); fim=a.fim_candidato;
      for(int i=0;i<2;i++) a.Adicionar(fim+3000,centro_abs_teste+((i+permutacao)%2==0 ? -2 : 2),23,Comprador);
      a.Entregar(fim+3000); a.detector.Ultimo(e);
      Conferir061("Duas barreiras no mesmo milissegundo, sem preço único de primeiro toque",e.estado==AbsRespostaIndeterminada &&
                  e.horizontes[3].estado==AbsRespostaIndeterminada && !e.horizontes[0].tem_preco &&
                  e.horizontes[0].ultimo_id-e.horizontes[0].primeiro_id==1);
     }
   NovoCandidato061(a); fim=a.fim_candidato;
   a.Adicionar(fim+3000,centro_abs_teste-2,10,Vendedor);
   a.Entregar(fim+3000,false);
   Conferir061("Um grupo sem cobertura estabilizada não decide o horizonte",Estado061(a,0,AbsCandidato));
   a.Avancar(fim+3000); a.detector.Ultimo(e);
   Conferir061("A prova de cobertura posterior disponibiliza o toque pelo seu timestamp original",e.horizontes[0].toque==fim+3000);

   a.Padrao(); a.Aquecer(); fim=a.fim_candidato;
   for(int i=0;i<10;i++) a.Adicionar(fim-2000+i*10,centro_abs_teste,20,Comprador);
   a.Adicionar(fim+3000,centro_abs_teste-2,10,Vendedor);
   a.Entregar(fim); a.detector.Ultimo(e);
   Conferir061("Um grupo além da fronteira no mesmo lote não altera formação nem antecipa desfecho",
               e.origem.janela.totais.negocios==10 && e.estado==AbsCandidato && e.horizontes[0].toque==0);
   a.Avancar(fim+3000); a.detector.Ultimo(e);
   Conferir061("Toque no lote da detecção é identificado após a prova",e.horizontes[0].mesmo_lote &&
               e.horizontes[0].disponibilizado_ms>e.deteccao_ms && e.horizontes[0].toque==fim+3000);

   SAbsConfig op;
   op.Padrao(); op.observacao=7;
   a.Preparar(op); a.Aquecer(); a.Amostra(ComprasTeste); ArrayResize(a.lote,0);
   fim=a.fim_candidato;
   a.Adicionar(fim+6000,centro_abs_teste-2,12,Vendedor); a.Entregar(fim+6000); a.detector.Ultimo(e);
   Conferir061("Prazo primário legado configurável de 7s preservado, horizonte fixo de 5s expira",
               e.primario==AB_HORIZONTES && e.estado==AbsRespostaContraria && e.horizontes[0].estado==AbsSemDesfecho);
  }

void Qualidade061()
  {
   CEnsaioAbs a;
   SAbsEvento e;
   NovoCandidato061(a);
   long fim=a.fim_candidato;
   a.Avancar(fim+40000,false);
   Conferir061("Relógio local e fronteira sem prova não produzem expiração",Estado061(a,3,AbsCandidato));
   a.c.segmento++; a.c.inicio_msc=fim+4001;
   a.lacuna.de=fim+2000; a.lacuna.ate=fim+4000;
   a.Avancar(fim+6000);
   Conferir061("Lacuna antes do toque interrompe os pendentes",a.Ultimo(AbsInvalidado) && Estado061(a,3,AbsEncerrado));

   NovoCandidato061(a); fim=a.fim_candidato;
   a.Adicionar(fim+3000,centro_abs_teste-2,10,Vendedor); a.Entregar(fim+3000); a.Avancar(fim+5000);
   a.c.segmento++; a.c.inicio_msc=fim+8001;
   a.lacuna.de=fim+7000; a.lacuna.ate=fim+8000;
   a.Avancar(fim+9000); a.detector.Ultimo(e);
   Conferir061("Lacuna depois do toque preserva o primeiro desfecho e compromete só o trajeto maior",
               e.estado==AbsRespostaContraria && e.horizontes[3].estado==AbsRespostaContraria &&
               e.horizontes[3].metricas_comprometidas && !e.horizontes[0].metricas_comprometidas);

   NovoCandidato061(a); fim=a.fim_candidato; a.Avancar(fim+5000);
   a.c.segmento++; a.c.inicio_msc=fim+8001;
   a.lacuna.de=fim+7000; a.lacuna.ate=fim+8000; a.Avancar(fim+8500);
   Conferir061("Lacuna entre horizontes conserva expiração de 5s e interrompe 10/15/30",
               Estado061(a,0,AbsSemDesfecho) && Estado061(a,1,AbsEncerrado) &&
               Estado061(a,2,AbsEncerrado) && Estado061(a,3,AbsEncerrado));

   NovoCandidato061(a); fim=a.fim_candidato; a.Avancar(fim+5000);
   a.Adicionar(fim+8000,centro_abs_teste-2,10,Vendedor); a.Entregar(fim+8000);
   InclusaoTardiaFluxo ev={};
   ev.id=1; ev.apos=true; ev.msc=fim+7000; ev.de=ev.msc; ev.ate=ev.msc;
   a.detector.EvidenciaPublicada(ev,a.c,D'2026.12.16 12:04:00',1000);
   a.detector.Ultimo(e);
   Conferir061("Evidência aos 7s corrige só resultados que dependem desse intervalo",e.estado==AbsSemDesfecho &&
               e.horizontes[1].estado==AbsInvalidado && e.horizontes[1].resultado==AbsRespostaContraria &&
               e.horizontes[3].tardia && e.qualidade_formacao==AbsObservada);
   SAbsEstatistica estat;
   a.detector.Estatistica(CoorteInstancia,0,estat);
   Conferir061("Revisão retira categoria anterior e preserva identidade da coorte",Identidade061(estat) &&
               estat.estados[1][AbsRespostaContraria]==0 && estat.estados[1][AbsInvalidado]==1);
   ev.id=2; ev.msc=fim-100; ev.de=ev.msc; ev.ate=ev.msc;
   a.detector.EvidenciaPublicada(ev,a.c,D'2026.12.16 12:04:01',1001); a.detector.Ultimo(e);
   Conferir061("Evidência na formação altera a qualidade de todos os horizontes",e.qualidade_formacao==AbsTardia &&
               e.horizontes[0].estado==AbsInvalidado && e.horizontes[3].estado==AbsInvalidado);
   ev.id=6; ev.apos=false;
   a.detector.EvidenciaPublicada(ev,a.c,D'2026.12.16 12:04:02',1002); a.detector.Ultimo(e);
   Conferir061("Evidência indisponível propaga a incerteza e conserva o desfecho original",e.horizontes[0].evidencia_nd &&
               e.horizontes[0].resultado==AbsSemDesfecho && e.horizontes[1].resultado==AbsRespostaContraria);

   SAbsConfig op;
   op.Padrao(); a.Preparar(op);
   a.detector.Configurar(op,a.contrato);
   a.detector.IntervaloSessao(3,0,12*3600+213);
   a.Aquecer(); a.Amostra(ComprasTeste); a.Avancar(a.fim_candidato+10000);
   Conferir061("Fim de sessão antes do prazo tem interrupção explícita",a.detector.Ultimo(e) &&
               e.horizontes[0].estado==AbsEncerrado && e.horizontes[3].motivo==AbMudancaSessao);

   NovoCandidato061(a); fim=a.fim_candidato;
   a.detector.AlterarJanela(15,fim+1000,D'2026.12.16 12:04:01',990);
   a.Adicionar(fim+8000,centro_abs_teste-2,10,Vendedor); a.Entregar(fim+8000); a.detector.Ultimo(e);
   Conferir061("Alterar janela fecha o primário legado e mantém complementar com snapshot de 10s",
               e.configuracao.janela==10 && e.geracao==1 && e.estado==AbsEncerrado &&
               e.horizontes[0].motivo==AbConfiguracao && e.horizontes[1].estado==AbsRespostaContraria);
   SAbsGeracao g,anterior;
   Conferir061("Nova geração tem janela de 15s e fronteira própria",a.detector.Geracao(2,g) &&
               a.detector.Geracao(1,anterior) && anterior.fim==g.inicio && g.inicio==fim+1000 &&
               g.parametros.janela==15 && g.motivo==AbConfiguracao && anterior.parametros.janela==10);
   a.detector.Reset(fim+9000,D'2026.12.16 12:04:02',999);
   Conferir061("RESET conserva desfecho conhecido e fecha observação restante",Estado061(a,1,AbsRespostaContraria) &&
               a.detector.Geracao(3,g) && g.motivo==AbReset);
  }
void Episodios061()
  {
   CEnsaioAbs a;
   SAbsEvento primeiro,segundo;
   NovoCandidato061(a);
   long fim=a.fim_candidato;
   a.Avancar(fim+5000);
   Conferir061("Expiração primária conserva bloqueio enquanto os filtros continuam válidos",a.Bloqueio(AbRearme));
   a.Adicionar(fim+5001,centro_abs_teste,150,Vendedor);
   a.Entregar(fim+5001); ArrayResize(a.lote,0);
   for(int i=0;i<10;i++) a.Adicionar(fim+6000+i,centro_abs_teste,20,Comprador);
   a.Entregar(fim+6010); a.detector.Evento(0,primeiro); a.detector.Ultimo(segundo);
   Conferir061("Novo impulso com sobreposição após rearme legítimo, apesar do horizonte longo pendente",
               primeiro.finalizado && primeiro.horizontes[3].estado==AbsCandidato && segundo.id==2 &&
               segundo.relacao.anterior==1 && segundo.relacao.episodio==1 && segundo.relacao.faixas_sobrepostas &&
               segundo.relacao.ids_potenciais==10 && segundo.relacao.novos_regiao==10 &&
               segundo.relacao.rearme==RearmeFiltros && segundo.relacao.rearme_msc==fim+5001 &&
               (segundo.relacao.filtros_rearme&MascaraAbs(AbDominancia))!=0);
   Conferir061("Ambos os candidatos permanecem individualmente identificados no mesmo candle",
               primeiro.disponivel/60000==segundo.disponivel/60000 && primeiro.id!=segundo.id);

   SAbsMetricas p={},q={};
   p.inferior=p.superior=11344; q.inferior=q.superior=11344;
   p.passivo=q.passivo=Vendedor;
   p.janela.qualidade.de_exclusivo=(long)D'2026.12.18 17:10:43'*1000+838;
   p.janela.qualidade.ate=p.janela.qualidade.de_exclusivo+10000;
   q.janela.qualidade.de_exclusivo=(long)D'2026.12.18 17:10:51'*1000+807;
   q.janela.qualidade.ate=q.janela.qualidade.de_exclusivo+10000;
   p.id_primeiro=59567; p.id_ultimo=59590; q.id_primeiro=59585; q.id_ultimo=59609;
   SAbsSobreposicao rel={};
   AbsIntersecao(p,q,rel);
   Conferir061("#217 e #218 compartilham 2031 ms e seis IDs potenciais, no mesmo lado e preço",
               rel.tempo_ms==2031 && rel.ids_potenciais==6 && rel.id_de==59585 && rel.id_ate==59590 &&
               rel.faixas_sobrepostas && rel.mesmo_lado && q.janela.qualidade.ate>p.janela.qualidade.ate+5000);
   rel.id_de=0; rel.id_ate=0; rel.ids_potenciais=0;
   q.id_primeiro=p.id_primeiro; q.id_ultimo=p.id_ultimo; q.passivo=Comprador; q.inferior=q.superior=11345;
   AbsIntersecao(p,q,rel);
   Conferir061("A interseção integral de IDs independe de lado e preço, com faixas adjacentes separadas",
               rel.ids_potenciais==24 && !rel.mesmo_lado && !rel.faixas_sobrepostas);

   SAbsConfig op;
   op.Padrao(); op.eventos=1;
   a.Preparar(op); a.Aquecer(); a.Amostra(ComprasTeste); a.Avancar(a.fim_candidato+12000);
   a.Amostra(VendasTeste,centro_abs_teste,a.fim_candidato+15000);
   SAbsDados d;
   a.detector.Dados(d);
   Conferir061("Saturação explícita preserva resultado complementar ainda pendente",d.saturacoes==1 && d.retidos==1);
   a.Avancar(a.fim_candidato+30000);
   a.Amostra(VendasTeste,centro_abs_teste+5,a.fim_candidato+42000);
   a.detector.Dados(d);
   Conferir061("Slot volta a ser reutilizável após resolver os horizontes",d.removidos==1 && d.retidos==1);
  }

void CasosReais061()
  {
   CEnsaioAbs a;
   a.Padrao();
   long p=11344;
   // Distribuições sintéticas para reproduzir as métricas, sem reconstruir o pregão.
   for(int i=0;i<20;i++)
     {
      long ms=inicio_abs_teste+i*10000+5000;
      a.Adicionar(ms,p,153-i%2,Comprador); a.Adicionar(ms+1,p,21+i%2,Vendedor);
     }
   a.Entregar(inicio_abs_teste+200000-1); ArrayResize(a.lote,0);
   long fim=a.fim_candidato,de=fim-9954;
   a.Adicionar(de,p,3008,Vendedor);
   for(int i=0;i<16;i++) a.Adicionar(de+10+MathMax(0,i-1),p+1,i<14 ? 25 : 24,Comprador);
   for(int i=1;i<=10;i++) a.Adicionar(de+i*9954/10,p,i<=2 ? 2 : 1,Vendedor);
   a.Entregar(fim);
   SAbsEvento e;
   SAbsMetricas m;
   a.detector.Metricas(m);
   Conferir061("#215 preserva VR total e vendedor, 27 negócios, 26 horários, 11 horários de SELL e bloco de 3008",
               a.detector.Ultimo(e) && m.bloco && m.janela.totais.maior==3008 &&
               m.janela.totais.venda==3020 && m.janela.totais.Total()==3418 && m.janela.totais.Delta()==-2622 &&
               m.janela.totais.negocios==27 && m.timestamps==26 && m.timestamps_regiao==11 &&
               m.ultima_agressao-m.primeira_agressao==9954 && m.amplitude==1 &&
               PertoAbs(m.relativo.valor,3418.0/174) && PertoAbs(m.rel_sell.valor,3020.0/21.5) &&
               PertoAbs(m.maior_regiao_pct.valor,3008.0/3020*100) && m.concentracao.valor==100);
   SAbsPerfis perfis;
   a.detector.Perfis(perfis);
   Conferir061("Bloco e persistência coexistem no mesmo evento",perfis.perfis[PerfilBloco].Total()==1 &&
               perfis.perfis[PerfilPersistente].Total()==1 && perfis.perfis[PerfilDistribuido].Total()==0);

   a.Padrao(); a.Aquecer(); fim=a.fim_candidato;
   for(int i=0;i<10;i++) a.Adicionar(fim-1000+MathMax(0,i-1)*10,p-(i==0 ? 1 : 0),20,Comprador);
   a.Entregar(fim); a.detector.Metricas(m);
   Conferir061("#220 aceita intervalo conservador [0,1] sem valor pontual",a.Ultimo(AbsCandidato) &&
               !m.tem_progresso && m.progresso_min==0 && m.progresso_max==1 && !a.Bloqueio(AbTemporal));
   a.Padrao(); a.Aquecer(); a.Amostra(OrdemTeste,p);
   Conferir061("Intervalo [0,2] atravessa o limiar e bloqueia aprovação",a.Bloqueio(AbTemporal) && a.Bloqueio(AbProgresso));
   a.Padrao(); a.Aquecer(); fim=a.fim_candidato;
   for(int i=0;i<10;i++) a.Adicionar(fim-1000+i*10,p+(i==4 ? 2 : (i==9 ? 1 : 0)),20,Comprador);
   a.Entregar(fim); a.detector.Metricas(m);
   Conferir061("#221 demonstra progresso de 1 tick e excursão favorável de 2 ticks",a.Ultimo(AbsCandidato) &&
               m.tem_progresso && m.progresso_max==1 && m.exc_favoravel_max==2);

   a.Padrao();
   for(int i=0;i<13;i++) a.detector.AlterarJanela(i%2==0 ? 15 : 10,inicio_abs_teste-1,D'2026.12.16 11:59:59',1);
   a.cfg.janela=15; a.Aquecer(20,400); fim=a.fim_candidato;
   a.Adicionar(fim-3000,p+1,464,Vendedor);
   a.Adicionar(fim-2500,p+1,31,Comprador);
   for(int i=0;i<19;i++) a.Adicionar(fim-2000+i*100,p,i==0 ? 54 : 38,Vendedor);
   a.Entregar(fim); a.detector.Metricas(m); a.detector.Ultimo(e);
   Conferir061("#222 reproduz geração 14, janela 15s, Delta −1171, 19 horários e concentração de 61,40%",
               e.geracao==14 && e.configuracao.janela==15 && m.janela.totais.Delta()==-1171 && m.janela.totais.Total()==1233 &&
               PertoAbs(m.relativo.valor,1233.0/400) && PertoAbs(m.concentracao.valor,738.0/1202*100) &&
               m.timestamps_regiao==19 && m.amplitude==1 && m.progresso_max==1);
  }

void Estatisticas061()
  {
   SAbsEstatistica r={};
   for(int i=0;i<222;i++)
     {
      r.Candidato(i<96,false);
      r.Mover(0,AbsCandidato,i<32 ? AbsRespostaContraria : (i<50 ? AbsContinuacao : AbsSemDesfecho));
     }
   Conferir061("Identidades dos 222 totais transcritos sem atribuir gerações aos registros reais",
               Identidade061(r) && r.Total()==222 && r.compradores==96 && r.vendedores==126 &&
               r.estados[0][AbsSemDesfecho]==172 && r.estados[0][AbsCandidato]==0);
   Conferir061("Denominadores diferenciam 14,41% sobre a coorte e 64% entre desfechos direcionais",
               DoubleToString(RazaoFluxo(r.estados[0][AbsRespostaContraria],r.Total(),100).valor,2)=="14.41" &&
               RazaoFluxo(r.estados[0][AbsRespostaContraria],r.estados[0][AbsRespostaContraria]+r.estados[0][AbsContinuacao],100).valor==64);

   CEnsaioAbs a;
   NovoCandidato061(a);
   long fim=a.fim_candidato;
   a.Avancar(fim+5000);
   SAbsPerfis p;
   a.detector.Perfis(p);
   Conferir061("Evento com desfecho primário conhecido ainda fica fora da coorte madura",p.maduros.Total()==0 && p.excluidos==1);
   a.Avancar(fim+30000); a.detector.Perfis(p);
   Conferir061("Com prova integral, o mesmo candidato entra na coorte madura comum",p.maduros.Total()==1 &&
               p.excluidos==0 && Identidade061(p.maduros));
   a.detector.AlterarJanela(15,fim+30000,D'2026.12.16 12:04:00',2000);
   a.Avancar(fim+50000);
   SAbsEstatistica j10,j15,g1,g2,contexto;
   a.detector.Estatistica(CoorteJanela,10,j10); a.detector.Estatistica(CoorteJanela,15,j15);
   a.detector.Estatistica(CoorteGeracao,1,g1); a.detector.Estatistica(CoorteGeracao,2,g2);
   a.detector.Estatistica(CoorteContexto,a.detector.UltimoContexto(),contexto);
   Conferir061("Janelas, gerações e contextos separam candidatos e avaliações",
               Identidade061(j10) && Identidade061(j15) && Identidade061(g1) && Identidade061(g2) &&
               j10.Total()==1 && g1.Total()==1 && j15.Total()==0 && g2.Total()==0 && contexto.avaliacoes==1);
   for(int i=0;i<70;i++) a.detector.Reset(fim+60000+i,D'2026.12.16 12:05:00',3000+i);
   SAbsDados d;
   SAbsGeracao g;
   a.detector.Dados(d);
   Conferir061("Retenção de gerações limitada e descarte contabilizado",d.geracao==72 && d.geracoes_descartadas==8 &&
               !a.detector.Geracao(1,g) && a.detector.Geracao(72,g));
  }

void Buffers061()
  {
   SAbsEvento a={},b={};
   a.id=41; a.origem.passivo=Vendedor;
   b.id=42; b.origem.passivo=Comprador; b.origem.agressor=Vendedor;
   b.estado=AbsSemDesfecho; b.qualidade=AbsObservada; b.disponivel=inicio_abs_teste+1250;
   b.origem.principal=11344; b.origem.janela.grade=0.5; b.origem.volume_agressor=1202;
   b.origem.janela.totais.compra=31; b.origem.janela.totais.venda=1202;
   b.origem.relativo.valor=3.08; b.origem.concentracao.valor=61.4; b.origem.amplitude=1;
   b.horizontes[1].estado=AbsRespostaContraria;
   SAbsBarra barra={};
   ContarAbsBarra(barra,2,b); ContarAbsBarra(barra,1,a);
   double v[15];
   ValoresAbsBarra(barra,b,false,v);
   Conferir061("Buffers 0–14 mantêm sinais, dois lados, contagem, maior ID e desfecho primário",
               barra.ultimo_slot==2 && v[0]==1 && v[1]==1 && v[2]==5672 && v[3]==1202 && v[4]==-1171 &&
               PertoAbs(v[5],-1171.0/1233*100) && v[6]==3.08 && v[7]==61.4 && v[8]==1 &&
               v[9]==AbsSemDesfecho && v[10]==AbsObservada && v[11]==2 && v[12]==42 &&
               (long)v[13]==b.disponivel && v[14]==EMPTY_VALUE);
   ZeroMemory(barra); ContarAbsBarra(barra,2,b);
   ValoresAbsBarra(barra,b,false,v);
   bool ausente=v[1]==EMPTY_VALUE;
   ValoresAbsBarra(barra,b,true,v);
   Conferir061("Ausência de lado exige prova de cobertura para passar de EMPTY_VALUE a zero",
               ausente && v[1]==0 && v[14]==1 && v[0]==1 && v[11]==1);
  }

bool CargaHorizontes061()
  {
   CEnsaioAbs a;
   SAbsConfig cfg;
   cfg.Padrao(); cfg.janela=3; cfg.relativo=1; cfg.eventos=24;
   if(!a.Preparar(cfg)) return false;
   a.Aquecer();
   ulong antes=GetMicrosecondCount();
   MedicaoFluxo tempo={};
   int simultaneos=0;
   SAbsDados d;
   for(int i=0;i<180;i++)
     {
      long fim=a.fim_candidato+i*4000;
      ulong ciclo=GetMicrosecondCount();
      a.Amostra(i%2==0 ? ComprasTeste : VendasTeste,centro_abs_teste,fim);
      a.Entregar(fim);
      a.detector.Dados(d);
      simultaneos=MathMax(simultaneos,d.acompanhamentos);
      a.Avancar(fim+2000);
      if(i>0 && i%41==0) a.detector.Reset(fim+2100,D'2026.12.16 12:00:00',a.agora);
      if(i==61)
        {
         InclusaoTardiaFluxo ev={};
         ev.id=1; ev.apos=true; ev.de=fim-15; ev.ate=ev.de; ev.msc=ev.de;
         a.detector.EvidenciaPublicada(ev,a.c,D'2026.12.16 12:04:00',a.agora);
        }
      tempo.Somar(GetMicrosecondCount()-ciclo);
     }
   a.Avancar(a.fim_candidato+180*4000+30000);
   a.detector.Dados(d);
   SAbsEstatistica r;
   SAbsPerformance med;
   a.detector.Estatistica(CoorteInstancia,0,r);
   a.detector.Performance(med);
   bool ok=Identidade061(r) && r.Total()>=100 && r.Total()==d.retidos+d.removidos && simultaneos>=5 &&
           d.acompanhamentos==0 && d.acompanhamentos<=24 && d.retidos<=24 && d.geracao==5 &&
           d.negocios==1820 && d.perdidos==0 && d.tardias==1;
   PrintFormat("OF061 CARGA horizontes %s | %I64d candidatos, %d simultâneos, %d retidos, %I64d descartes | %I64d gerações | total %.3f ms média %.3f ms pico %.3f ms P95≤%.3f | observação média %.3f pico %.3f | %I64d B",
               ok ? "OK" : "FALHOU",r.Total(),simultaneos,d.retidos,d.removidos,d.geracao,
               (GetMicrosecondCount()-antes)/1000.0,tempo.Media()/1000,tempo.pico/1000.0,
               tempo.TetoPercentil(95)/1000.0,med.eventos.Media()/1000,med.eventos.pico/1000.0,a.detector.Bytes());
   return ok;
  }

void Geometria061()
  {
   const int escalas[]={96,120,144},fontes[]={9,11,12};
   for(int i=0;i<3;i++)
      for(int j=0;j<3;j++)
        {
         int raio=(int)MathCeil(12.0*escalas[i]/96);
         int altura=(int)MathCeil((fontes[j]+9.0)*escalas[i]/96)*8;
         bool ok=AbsIntersecaoPainel(20,20,raio,6,5,380,altura) &&
                 AbsIntersecaoPainel(6+380+raio-1,20,raio,6,5,380,altura) &&
                 !AbsIntersecaoPainel(6+380+raio,20,raio,6,5,380,altura) &&
                 !AbsIntersecaoPainel(30,altura+6+raio,raio,6,5,380,altura) &&
                 !AbsIntersecaoPainel(20,20,raio,6,5,0,0);
         Conferir061(StringFormat("Interseção visual em memória, DPI %d, corpo %d",escalas[i],fontes[j]),ok);
        }
  }

void ExecutarAuditoria061()
  {
   ab61_total=0; ab61_ok=0; ab61_cargas=0; ab61_cargas_ok=0;
   Horizontes061(); Qualidade061(); Episodios061(); CasosReais061(); Estatisticas061(); Buffers061(); Geometria061();
   const int tamanhos[]={1000,10000,50000,100000};
   for(int i=0;i<ArraySize(tamanhos);i++)
     {
      ab61_cargas++;
      if(CargaAbsTeste(tamanhos[i],i==1 || i==3,i==3)) ab61_cargas_ok++;
     }
   ab61_cargas++;
   if(CargaEpisodiosAbsTeste()) ab61_cargas_ok++;
   ab61_cargas++;
   if(CargaHorizontes061()) ab61_cargas_ok++;
   PrintFormat("OF061 RESULTADO %d/%d",ab61_ok,ab61_total);
   PrintFormat("OF061 CARGAS %d/%d",ab61_cargas_ok,ab61_cargas);
  }

#ifndef AB061_ADAPTADOR
input bool ConferirBuffersExternos=false;
input string CaminhoIndicador="WDO_Absorption";

void LerBuffers061()
  {
   int handle=iCustom(_Symbol,_Period,CaminhoIndicador,50,Estabilizar500,Abs10s,3.0,70.0,60.0,100.0,
                      10,3,2,1,1,95.0,20,5,2,2,500,250,false,false,9);
   if(handle==INVALID_HANDLE) { PrintFormat("OF061 CopyBuffer | handle inválido, erro %d",GetLastError()); return; }
   for(int i=0;i<40 && BarsCalculated(handle)<=0 && !IsStopped();i++) Sleep(25);
   int lidos=0;
   for(int i=0;i<15;i++)
     {
      double v[1];
      ResetLastError();
      if(CopyBuffer(handle,i,0,1,v)==1) { lidos++; PrintFormat("OF061 buffer %d | %s",i,v[0]==EMPTY_VALUE ? "EMPTY_VALUE" : DoubleToString(v[0],6)); }
      else PrintFormat("OF061 buffer %d | indisponível | erro %d",i,GetLastError());
     }
   PrintFormat("OF061 CopyBuffer | %d/15 índices lidos. Conferência de valores de eventos requer amostra observada.",lidos);
   IndicatorRelease(handle);
  }
void OnStart()
  {
   if(ConferirBuffersExternos) LerBuffers061();
   else { ExecutarAuditoria061(); CompararPadrao061(); }
  }
#endif
#endif
