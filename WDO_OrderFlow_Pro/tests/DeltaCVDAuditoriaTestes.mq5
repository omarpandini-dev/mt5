#property version "1.081"
#property description "Auditoria determinística da versão 1.08.1 com amostras em memória."

#define OnStart ExecutarRegressaoCvd
#include "DeltaCVDTestes.mq5"
#undef OnStart

int auditoria_total,auditoria_ok,auditoria_cargas;

void Verificar051(string caso,bool ok)
  {
   auditoria_total++;
   if(ok) auditoria_ok++;
   PrintFormat("OF05.1 %02d %s | %s",auditoria_total,ok ? "OK" : "FALHOU",caso);
  }

void Incluir051(CEnsaioCvd &x,long id,long ms,long segmento,bool apos=true,long teto=0)
  {
   InclusaoTardiaFluxo e={};
   e.id=id; e.msc=ms; e.de=ms; e.ate=ms; e.segmento=segmento; e.apos=apos;
   e.adicionais=1; e.volume=1000;
   SSessaoCvd s;
   x.horarios.Resolver(ms,true,s);
   SIntervaloFluxo r={};
   bool tem=x.grafico.Candle(ms,r);
   x.fluxo.Evidencia(e,false,s.inicio,tem ? r.inicio : 0,teto);
  }

void AuditarEvidencias051()
  {
   CEnsaioCvd x;
   SCandleCvd a,b;
   SDadosEvidenciasCvd rev;
   SDadosCvd d;
   x.Preparar();
   x.Delta(CVD_T+5,10); x.Entregar(CVD_T+59999);
   x.Delta(CVD_T+60005,-6); x.Entregar(CVD_T+60010);
   Incluir051(x,1,CVD_T+5,1,false);
   Incluir051(x,2,CVD_T+5,1);
   Incluir051(x,2,CVD_T+5,1);
   Incluir051(x,3,CVD_T+5,1);
   x.fluxo.DadosEvidencias(rev);
   x.fluxo.Dados(d);
   Verificar051("Cursor independente, repetição, sequência e dois IDs da revisão no mesmo ms",
                rev.produzidas==3 && rev.consumidas==3 && rev.antes_publicacao==1 &&
                rev.ultimo_consumido==3 && rev.proximo==4 && rev.indisponiveis==0 && d.id==2 && d.inclusoes==2);
   Verificar051("Revisão do candle encerrado preserva Delta e três acumuladores",
                x.Candle(0,a) && a.revisao && a.estado==CvdEstabilizado && a.Delta().valor==10 &&
                SaldoEh(x,POR_SESSAO,4,true) && SaldoEh(x,POR_SEGMENTO,4,true) && SaldoEh(x,DESDE_RESET,4,true));
   Incluir051(x,4,CVD_T+60005,1);
   x.Entregar(CVD_T+60015);
   Verificar051("Revisão do candle aberto mantém qualidade parcial em nova consulta",
                x.Candle(1,b) && b.revisao && b.estado==CvdAberto && b.cobertura==CvdParcial && b.Delta().valor==-6);
   x.Delta(CVD_T+60005,2);
   x.Entregar(CVD_T+60020,true,0,0,false);
   x.Entregar(CVD_T+60020);
   Verificar051("Novo ID publicado no mesmo ms soma uma vez; a evidência isolada altera qualidade",
                DeltaEh(x,1,-4) && SaldoEh(x,DESDE_RESET,6,true));

   Incluir051(x,8,CVD_T+60005,1,true,CVD_T+61000);
   x.fluxo.DadosEvidencias(rev);
   x.fluxo.Dados(d);
   Verificar051("Salto de três IDs de evidência detectado sem perda de ID de negócio",
                d.perdidos==0 && d.evidencias_perdidas==3 && rev.id_de==5 && rev.id_ate==7 &&
                rev.produzidas==8 && rev.consumidas==5 && rev.ocorrencias==1 &&
                rev.potencial_de==CVD_T && rev.potencial_ate==CVD_T+61000);
   Verificar051("Incerteza preserva números e marca a região de cobertura",x.Candle(0,a) && a.revisao_indeterminada &&
                DeltaEh(x,0,10) && DeltaEh(x,1,-4));
   Incluir051(x,9,0,1);
   x.fluxo.DadosEvidencias(rev);
   Verificar051("Evidência presente sem timestamp conhecido mantém independência das perdas",
                rev.sem_faixa==1 && rev.indisponiveis==3 && rev.potencial_ate==LONG_MAX && rev.candle==0);

   x.Preparar(1);
   x.Delta(CVD_T+5,10); x.Entregar(CVD_T+59999);
   x.Delta(CVD_T+60005,7); x.Entregar(CVD_T+119999);
   Incluir051(x,1,CVD_T+5,1);
   x.fluxo.DadosEvidencias(rev);
   Verificar051("Candle expulso preserva sua abertura registrada e influencia apenas qualidade do saldo",
                !x.Candle(0,a) && rev.candle==CVD_T && !rev.retido && rev.sem_candle==1 && SaldoEh(x,DESDE_RESET,17,true));

   x.Preparar();
   x.Delta(CVD_T+5,9); x.Entregar(CVD_T+59999);
   Incluir051(x,1,CVD_T+60003,1);
   x.Delta(CVD_T+60003,-2); x.Entregar(CVD_T+119999);
   Verificar051("Evidência chega antes do consumo do candle e a revisão se mantém ao criá-lo",
                x.Candle(1,b) && b.revisao && b.Delta().valor==-2);

   x.Preparar();
   x.Entregar(CVD_T+59999);
   Verificar051("Ausência confirmada produz zero válido e percentual N/D",
                x.Candle(0,a) && a.cobertura==CvdVazio && a.Delta().disponivel && !a.totais.DeltaPct().disponivel);
   Incluir051(x,1,CVD_T+5,1);
   SSaldoCvd s;
   x.fluxo.Saldo(POR_SEGMENTO,s);
   Verificar051("Revisão invalida zero derivado só de ausência",x.Candle(0,a) && !a.Delta().disponivel &&
                !a.cvd[POR_SEGMENTO].fechou && !s.disponivel);
  }

void SaturacaoFonte051()
  {
   CEnsaioCvd x;
   x.Preparar();
   CFonteCvdTeste fonte;
   COrderFlowEngine motor;
   ConfigFluxo op={1024,1024,2000,30000,128,10,0,500};
   motor.Configurar(op,x.p);
   fonte.Negocio(CVD_T,1);
   motor.AtualizarCom(fonte,CVD_T,true,true,false,1000);
   for(int i=1;i<=70;i++) fonte.Negocio(CVD_T+i,1);
   motor.AtualizarCom(fonte,CVD_T+1000,true,true,false,1100);
   motor.AtualizarCom(fonte,CVD_T+1000,true,true,false,1700);
   x.fluxo.Processar(motor,x.grafico,x.horarios,CVD_T+1000,CVD_T+1000);
   ArrayResize(fonte.origem,0);
   fonte.Negocio(CVD_T,1);
   for(int i=1;i<=70;i++)
     {
      fonte.Negocio(CVD_T+i,1);
      fonte.Negocio(CVD_T+i,1);
     }
   motor.AtualizarCom(fonte,CVD_T+1001,true,true,false,1800);
   x.fluxo.Processar(motor,x.grafico,x.horarios,CVD_T+1001,CVD_T+1001);
   x.fluxo.Processar(motor,x.grafico,x.horarios,CVD_T+1001,CVD_T+1001);
   SDadosEvidenciasCvd rev;
   SDadosCvd d;
   x.fluxo.DadosEvidencias(rev); x.fluxo.Dados(d);
   PrintFormat("OF05.1 FONTE | registros %I64d | produzidas %I64d | consumidas %I64d | salto %I64d [%I64d,%I64d] | negócios perdidos %I64d",
               d.processados,rev.produzidas,rev.consumidas,rev.indisponiveis,rev.id_de,rev.id_ate,d.perdidos);
   Verificar051("Fonte real satura anel de 64: 70 produzidas, 64 entregues e seis IDs indisponíveis",
                rev.produzidas==70 && rev.disponiveis==64 && rev.consumidas==64 && rev.indisponiveis==6 &&
                rev.id_de==1 && rev.id_ate==6 && rev.pendentes==0 && rev.proximo==71);
   Verificar051("Excedentes pós-publicação sinalizados pela fonte sem republicar os negócios",d.processados==70 &&
                d.perdidos==0 && SaldoEh(x,POR_SEGMENTO,70,true));
   motor.NovaAmostra();
   CEnsaioCvd sem_base;
   sem_base.Preparar();
   sem_base.fluxo.LerEvidencias(motor,sem_base.grafico,sem_base.horarios,CVD_T+1001);
   sem_base.fluxo.DadosEvidencias(rev);
   Verificar051("Piso de NovaAmostra sem rebase produz salto mesmo com anel vazio",
                rev.indisponiveis==70 && rev.consumidas==0 && rev.proximo==71 && rev.ocorrencias==1);
   sem_base.fluxo.Reiniciar(70,motor.UltimoIdInclusao(),0);
   sem_base.fluxo.LerEvidencias(motor,sem_base.grafico,sem_base.horarios);
   sem_base.fluxo.DadosEvidencias(rev);
   Verificar051("Contexto novo usa base explícita e preserva o prefixo da amostra anterior",
                rev.base==70 && rev.produzidas==0 && rev.indisponiveis==0 && rev.proximo==71);
  }

void AuditarSessoes051()
  {
   const long dia=(long)D'2026.12.16 00:00'*1000;
   const long primeiro=dia+9*3600000+48622;
   CEnsaioCvd x;
   SSessaoCvd s;
   SDadosCvd d;
   SCandleCvd c;
   SSaldoCvd saldo;
   x.Preparar(32,8,D'2026.12.16 09:00');
   x.horarios.Limpar(0,CvdSessaoTerminal);
   x.horarios.IntervaloTerminal(2,(datetime)0,(datetime)86400);
   x.horarios.IntervaloTerminal(3,(datetime)0,(datetime)86400);
   x.horarios.IntervaloTerminal(4,(datetime)0,(datetime)86400);
   Verificar051("Grade da corretora de 00:00 até a meia-noite seguinte",
                x.horarios.Resolver(primeiro,true,s) && s.inicio==dia && s.fim==dia+CVD_DIA && s.fonte==CvdSessaoTerminal);
   x.cont.inicio_msc=dia-12863652;
   x.Delta(primeiro,142); x.Entregar(dia+9*3600000+59999);
   x.fluxo.Dados(d); x.fluxo.Saldo(POR_SESSAO,saldo);
   Verificar051("Primeiro negócio às 09:00:48.622 com cobertura de véspera e sessão independente",
                d.primeiro==primeiro && d.origem==dia-12863652 && saldo.primeiro==primeiro && saldo.valor==142 &&
                saldo.id==dia && !saldo.parcial);
   x.Preparar(32,8,D'2026.12.16 09:00');
   x.horarios.Limpar(0,CvdSessaoTerminal);
   x.horarios.IntervaloTerminal(3,(datetime)0,(datetime)86400);
   x.horarios.IntervaloTerminal(4,(datetime)0,(datetime)86400);
   x.cont.inicio_msc=primeiro+100;
   x.Delta(primeiro+101,-20); x.Entregar(primeiro+120);
   Verificar051("Coleta posterior à referência observada deixa sessão e primeiro candle parciais",
                SaldoEh(x,POR_SESSAO,-20,true) && x.fluxo.PorAbertura(dia+9*3600000,c) &&
                c.cobertura==CvdParcial && c.Delta().valor==-20);
   x.Delta(dia+CVD_DIA+150,4); x.Entregar(dia+CVD_DIA+300);
   Incluir051(x,1,primeiro+101,1);
   Verificar051("Revisão da sessão anterior deixa saldo da nova sessão independente",
                SaldoEh(x,POR_SESSAO,4) && x.fluxo.PorAbertura(dia+9*3600000,c) && c.revisao);
   int de,ate;
   bool valida=LerIntervalo("21:00-02:00",de,ate);
   x.horarios.Limpar(0,CvdSessaoManual);
   if(valida) x.horarios.Intervalo(3,de,ate);
   Verificar051("Manual válido atravessa meia-noite e conserva a data da abertura",
                valida && x.horarios.Resolver(dia+CVD_DIA+3600000,true,s) && s.inicio==dia+21*3600000 && s.fonte==CvdSessaoManual);
   Verificar051("Horários inválidos rejeitados e dia sem grade fica fora de sessão",
                !LerIntervalo("24:00-02:00",de,ate) && !LerIntervalo("09:60-12:00",de,ate) &&
                !x.horarios.Resolver(dia+3600000,true,s));
   x.horarios.Excecao(D'2026.12.16',3600,7200);
   Verificar051("Exceção por data substitui a configuração manual e informa a fonte",
                x.horarios.Resolver(dia+3600001,true,s) && s.excecao &&
                !x.horarios.Resolver(dia+21*3600000,true,s));
  }

void AuditarReset051()
  {
   CEnsaioCvd x;
   SCandleCvd a,b;
   SDadosCvd d,antes;
   SDadosEvidenciasCvd rev;
   SSaldoCvd saldo;
   x.Preparar();
   x.fluxo.Reiniciar(0,0,0);
   x.fluxo.Dados(antes);
   Verificar051("Geração inicial 2 identifica coleta observada com corte N/D",
                antes.geracao==2 && !antes.reset_manual && antes.marco_reset==0);
   x.Delta(CVD_T+5,8); x.Entregar(CVD_T+59999);
   x.Delta(CVD_T+60005,1); x.Entregar(CVD_T+60010);
   x.fluxo.ZerarAcumulador(3,CVD_T+60100);
   x.fluxo.Dados(d); x.fluxo.Saldo(DESDE_RESET,saldo);
   Verificar051("RESET manual sem novos negócios usa corte duplo e mantém sessão e histórico",
                d.geracao==antes.geracao+1 && d.reset_id==3 && d.marco_reset==CVD_T+60100 &&
                d.id==2 && !saldo.disponivel && DeltaEh(x,0,8) && SaldoEh(x,POR_SESSAO,9));
   x.Delta(CVD_T+60099,2);
   x.Delta(CVD_T+60100,3);
   x.Delta(CVD_T+60100,4);
   x.Delta(CVD_T+60101,-5);
   x.Delta(CVD_T+60101,1);
   x.Entregar(CVD_T+119999);
   x.fluxo.Dados(d);
   Verificar051("Corte exclui anterior e igual apenas do RESET; IDs distintos pós-corte preservados",
                d.antes_reset==3 && d.id==7 && DeltaEh(x,1,6) && SaldoEh(x,DESDE_RESET,-4) &&
                SaldoEh(x,POR_SESSAO,14) && SaldoEh(x,POR_SEGMENTO,14));
   Verificar051("Candle do RESET conserva Delta completo e identifica o saldo da geração parcial",
                x.Candle(0,a) && x.Candle(1,b) && a.cvd[DESDE_RESET].fechamento==8 &&
                b.reset_dividido && b.cvd[DESDE_RESET].parcial && !MostrarLinhaCvd(b,DESDE_RESET,true));
   Incluir051(x,1,CVD_T+60005,1);
   x.fluxo.DadosEvidencias(rev);
   Verificar051("Evidência pré-corte marca candle e geração anterior e preserva o RESET ativo",
                rev.geracao==antes.geracao && !rev.saldo_reset && SaldoEh(x,DESDE_RESET,-4) &&
                x.Candle(1,b) && b.revisao && SaldoEh(x,POR_SESSAO,14,true));
   Incluir051(x,2,CVD_T+60101,1);
   x.fluxo.DadosEvidencias(rev);
   Verificar051("Evidência pós-corte torna parcial apenas a qualidade da geração vigente",
                rev.geracao==d.geracao && rev.saldo_reset && SaldoEh(x,DESDE_RESET,-4,true));
   x.fluxo.ZerarAcumulador(d.id,0);
   x.fluxo.ZerarAcumulador(d.id,0);
   x.fluxo.Dados(d);
   Verificar051("Dois RESETs seguidos sem cotação mantêm os cursores e aguardam corte",
                d.aguardando_reset && d.geracao==antes.geracao+3 && d.id==7 && d.inclusoes==2);
   x.fluxo.FixarReset(CVD_T+120000);
   x.Segmento(CVD_T+120001,CVD_T+120500);
   x.Delta(CVD_T+120501,6);
   x.Entregar(CVD_T+120600);
   Verificar051("RESET seguido de lacuna preserva marca no RESET e inicia segmento independente",
                SaldoEh(x,DESDE_RESET,6,true) && SaldoEh(x,POR_SEGMENTO,6));

   x.Preparar();
   CFonteCvdTeste fonte;
   COrderFlowEngine motor;
   ConfigFluxo op={16,16,2000,30000,64,10,0,500};
   motor.Configurar(op,x.p);
   fonte.Negocio(CVD_T,1); motor.AtualizarCom(fonte,CVD_T,true,true,false,1000);
   fonte.Negocio(CVD_T+100,4); motor.AtualizarCom(fonte,CVD_T+100,true,true,false,1100);
   x.fluxo.Processar(motor,x.grafico,x.horarios,CVD_T+100);
   x.fluxo.ZerarAcumulador(0,CVD_T+100);
   fonte.Negocio(CVD_T+101,7);
   motor.AtualizarCom(fonte,CVD_T+101,true,true,false,1200);
   motor.AtualizarCom(fonte,CVD_T+101,true,true,false,1800);
   x.fluxo.Processar(motor,x.grafico,x.horarios,CVD_T+101);
   Verificar051("Provisório real estabilizado depois do clique alimenta o candle sem entrar no RESET",
                DeltaEh(x,0,11) && SaldoEh(x,DESDE_RESET,7) && SaldoEh(x,POR_SEGMENTO,11));

   x.Preparar();
   x.Delta(CVD_T+2,4); x.Entregar(CVD_T+500);
   x.fluxo.Dados(d);
   x.fluxo.ZerarAcumulador(d.id,CVD_T+500);
   x.Delta(CVD_T+CVD_DIA+1,-11); x.Entregar(CVD_T+CVD_DIA+2);
   Verificar051("RESET seguido de novo pregão mantém sessão independente e saldo da referência",
                SaldoEh(x,POR_SESSAO,-11) && SaldoEh(x,DESDE_RESET,-11));
  }

void Continuidade051()
  {
   const long t=(long)D'2026.12.16 12:05'*1000;
   CEnsaioCvd x;
   x.Preparar(32,7,D'2026.12.16 12:05');
   x.Delta(t+10,3); x.Delta(t+70000,4); x.Entregar(t+93663);
   x.Segmento(t+93664,t+125663);
   x.lacuna.detectada_local=D'2026.12.16 12:14:37';
   x.lacuna.motivo="Divergência persistente após três consultas. Consulta incompleta, código 4401.";
   x.lacuna.registros=-1;
   x.Delta(t+126000,-2); x.Delta(t+180002,2); x.Delta(t+240003,1); x.Entregar(t+299999);
   SCandleCvd a,b,c,d,e;
   LacunaFluxo l;
   x.fluxo.UltimaLacuna(l);
   bool candles=x.fluxo.PorAbertura(t,a) && x.fluxo.PorAbertura(t+60000,b) && x.fluxo.PorAbertura(t+120000,c) &&
                x.fluxo.PorAbertura(t+180000,d) && x.fluxo.PorAbertura(t+240000,e);
   Verificar051("Lacuna real de referência cruza dois candles e preserva horário local da detecção",
                candles && l.de==t+93664 && l.ate==t+125663 && l.detectada_local==D'2026.12.16 12:14:37' && l.registros==-1 &&
                !a.lacuna && b.lacuna && c.lacuna && c.segmento==2 && !d.lacuna && e.Delta().valor==1);
   for(int i=0;i<CVD_ANCORAS;i++)
     {
      AncoraDeltaCvd modo=(AncoraDeltaCvd)i;
      Verificar051("Quebra e retomada da linha "+AncorasCvd[i],candles && MostrarLinhaCvd(a,modo,true) &&
                   !MostrarLinhaCvd(b,modo,true) && !MostrarLinhaCvd(c,modo,true) && MostrarLinhaCvd(d,modo,true) &&
                   MostrarLinhaCvd(e,modo,true));
     }
   Incluir051(x,1,t+70000,2);
   SDadosEvidenciasCvd rev;
   x.fluxo.DadosEvidencias(rev);
   Verificar051("Segmento do candle anterior pode diferir do segmento na detecção da evidência",
                rev.segmento==1 && !rev.saldo_segmento && SaldoEh(x,POR_SEGMENTO,1));
  }

void MatematicaEBuffers051()
  {
   CEnsaioCvd x;
   x.Preparar();
   long compra[5]={1422,1510,21,436,1211727};
   long venda[5]={1280,1691,1,403,1177088};
   string deltas[5]={"+142","-181","+20","+33","+34639"};
   string pct[4]={"+5,26%","-5,65%","+90,91%","+3,93%"};
   long acumulado=0;
   for(int i=0;i<5;i++)
     {
      long ms=CVD_T+60000*i+1;
      x.Negocio(ms,compra[i],Comprador); x.Negocio(ms,venda[i],Vendedor);
      if(i==4) x.Negocio(ms,1551,Ambiguo);
      x.Entregar(ms+59998);
      SCandleCvd c;
      bool achou=x.Candle(i,c);
      acumulado+=compra[i]-venda[i];
      bool ok=achou && MedidaCvd(c.Delta(),"",true)==deltas[i] && c.cvd[DESDE_RESET].fechamento==acumulado;
      if(i<4) ok=ok && MedidaCvd(c.totais.DeltaPct(),"%",true)==pct[i];
      else ok=ok && c.totais.Total()==2390366 && c.totais.SemClassificacao()==1551;
      Verificar051("Amostra fornecida "+StringSubstr("ABCDE",i,1),ok);
     }
   SCandleCvd c;
   x.Candle(1,c); Preencher(0,c,true);
   Verificar051("Buffers 0–8 mantêm valores, sinais e unidades",
                b_delta[0]==-181 && PertoCvd(b_pct[0],-18100.0/3201) && b_compra[0]==1510 && b_venda[0]==1691 &&
                b_sem[0]==0 && b_total[0]==3201 && b_sessao[0]==-39 && b_segmento[0]==-39 && b_reset[0]==-39);
   Verificar051("Buffers 9–18 mantêm códigos de estado, identidade da sessão e do segmento",
                b_id[0]==1 && b_cobertura[0]==2 && b_classe[0]==1 && b_estado[0]==3 && b_interrupcao[0]==0 &&
                b_sessao_parcial[0]==0 && b_segmento_parcial[0]==0 && b_reset_parcial[0]==0 &&
                b_sessao_id[0]==CVD_T && b_revisao[0]==0);
   LimparBarra(0);
   Verificar051("Indisponibilidade em todos os 19 buffers",
                b_delta[0]==EMPTY_VALUE && b_pct[0]==EMPTY_VALUE && b_compra[0]==EMPTY_VALUE &&
                b_venda[0]==EMPTY_VALUE && b_sem[0]==EMPTY_VALUE && b_total[0]==EMPTY_VALUE &&
                b_sessao[0]==EMPTY_VALUE && b_segmento[0]==EMPTY_VALUE && b_reset[0]==EMPTY_VALUE &&
                b_id[0]==EMPTY_VALUE && b_cobertura[0]==EMPTY_VALUE && b_classe[0]==EMPTY_VALUE &&
                b_estado[0]==EMPTY_VALUE && b_interrupcao[0]==EMPTY_VALUE && b_sessao_parcial[0]==EMPTY_VALUE &&
                b_segmento_parcial[0]==EMPTY_VALUE && b_reset_parcial[0]==EMPTY_VALUE &&
                b_sessao_id[0]==EMPTY_VALUE && b_revisao[0]==EMPTY_VALUE);
   x.Preparar();
   x.Delta(CVD_T+1,5000000000.75); x.Delta(CVD_T+2,-5000000000.5); x.Entregar(CVD_T+300);
   Verificar051("Volume fracionário e grande mantém Delta observado",DeltaEh(x,0,0.25) && SaldoEh(x,DESDE_RESET,0.25));
  }

void AuditarPainel051()
  {
   int larguras[5]={280,308,360,420,600};
   int fontes[3]={9,11,12};
   int dpi=(int)TerminalInfoInteger(TERMINAL_SCREEN_DPI);
   for(int f=0;f<3;f++)
      for(int l=0;l<5;l++)
        {
         SLayoutPainelCvd a,b,c,d;
         CalcularLayoutPainelCvd(larguras[l],480,fontes[f],dpi,false,a);
         CalcularLayoutPainelCvd(larguras[l],150,fontes[f],dpi,false,b);
         CalcularLayoutPainelCvd(larguras[l],150,fontes[f],dpi,true,c);
         CalcularLayoutPainelCvd(larguras[l],40,fontes[f],dpi,false,d);
         TextSetFont("Segoe UI",-10*fontes[f],FW_NORMAL);
         string texto="Interrupção detectada depois do fechamento: -2508000.77, 0 e N/D; sessão parcial; evidência indisponível";
         string curto=CortarPainel(texto,a.largura-14);
         uint w,h;
         bool cabe=curto!="" && TextGetSize(curto,w,h) && (int)w<=a.largura-14 && (int)h<a.altura_linha && StringLen(curto)<=62;
         Verificar051(StringFormat("Layout em memória %d px, %d pt, quatro alturas/modos",larguras[l],fontes[f]),
                      a.botoes==5 && a.linhas==CVD_LINHAS_PAINEL && a.altura+5<=480 &&
                      b.botoes==6 && b.linhas>0 && b.linhas*b.paginas>=CVD_LINHAS_PAINEL && b.altura+5<=150 &&
                      c.botoes==5 && c.linhas==0 && c.altura+5<=150 && d.botoes==1 && d.altura+5<=40 &&
                      a.largura_botao*a.colunas+10<=a.largura && cabe);
        }
   confirmar_reset_ate=0;
   bool expirou=!ConfirmarResetCvd(100) && !ConfirmarResetCvd(100+ConfirmacaoResetMs);
   bool confirmou=ConfirmarResetCvd(101+ConfirmacaoResetMs);
   Verificar051("Confirmação não bloqueante expira e requer segundo clique no prazo",expirou && confirmou && confirmar_reset_ate==0);
   SDadosCvd antes,depois;
   cvd.Dados(antes);
   MudarModoCvd(false);
   MudarModoCvd(true);
   cvd.Dados(depois);
   Verificar051("Seletores visuais não zeram amostra nem acumulador",antes.geracao==depois.geracao &&
                antes.id==depois.id && antes.marco_reset==depois.marco_reset);
  }

bool Carga051(int n)
  {
   CEnsaioCvd x;
   x.Preparar(32,1600);
   ulong inicio=GetMicrosecondCount(),pico=0;
   long eid=0,evidencias=0,perdas_e=n>=50000 ? 3 : 0,perdas_n=0;
   double saldo=0;
   for(int i=0;i<n;i++)
     {
      if(i==n/2 && n>=50000) { x.id+=2; perdas_n=2; }
      long ms=CVD_T+(long)(i/2)*1750;
      double delta=i%2==0 ? 2.25 : -1.75;
      x.Delta(ms,delta); saldo+=delta;
      if(i%256!=255 && i!=n-1) continue;
      ulong etapa=GetMicrosecondCount();
      x.Entregar(ms,true,0,ms,false);
      x.Entregar(ms);
      if(evidencias==2) eid+=perdas_e;
      Incluir051(x,++eid,ms,1,true,ms);
      Incluir051(x,eid,ms,1,true,ms);
      evidencias++;
      pico=MathMax(pico,GetMicrosecondCount()-etapa);
     }
   SDadosCvd d;
   SDadosEvidenciasCvd r;
   x.fluxo.Dados(d); x.fluxo.DadosEvidencias(r);
   bool ok=d.id==n+perdas_n && d.processados==n && d.pendentes==0 && d.perdidos==perdas_n &&
           r.produzidas==eid && r.consumidas==evidencias && r.indisponiveis==perdas_e &&
           SaldoEh(x,DESDE_RESET,saldo,true) && x.fluxo.Ultimo()-x.fluxo.Primeiro()+1<=32;
   PrintFormat("OF05.1 CARGA %d %s | negócios ids %I64d, consumidos %I64d, perdas %I64d | evidências produzidas %I64d, consumidas %I64d, indisponíveis %I64d | duplicatas injetadas %I64d negócios e %I64d evidências | saldo %.2f | total %.3f ms | pico %.3f ms | memória %I64d B",
               n,ok ? "OK" : "FALHOU",d.id,d.processados,d.perdidos,r.produzidas,r.consumidas,r.indisponiveis,
               (long)n,evidencias,saldo,(GetMicrosecondCount()-inicio)/1000.0,pico/1000.0,x.fluxo.Bytes());
   return ok;
  }

void ExecutarAuditoria051()
  {
   auditoria_total=0; auditoria_ok=0; auditoria_cargas=0;
   AuditarEvidencias051(); SaturacaoFonte051(); AuditarSessoes051(); AuditarReset051();
   Continuidade051(); MatematicaEBuffers051(); AuditarPainel051();
   int tamanhos[4]={1000,10000,50000,100000};
   for(int i=0;i<4;i++) if(Carga051(tamanhos[i])) auditoria_cargas++;
   CEnsaioCvd memoria;
   memoria.Preparar(2000,2004);
   PrintFormat("OF05.1 MEMÓRIA | CVD %I64d B a 2.000 candles | série %I64d B a 2.004 aberturas | registro candle %d B",
               memoria.fluxo.Bytes(),memoria.grafico.Bytes(),sizeof(SCandleCvd));
   PrintFormat("OF05.1 RESULTADO %d/%d",auditoria_ok,auditoria_total);
   PrintFormat("OF05.1 CARGAS %d/4",auditoria_cargas);
  }

#ifndef CVD_AUDITORIA_ADAPTADOR
void OnStart()
  {
   ExecutarRegressaoCvd();
   ExecutarAuditoria051();
  }
#endif
