#property strict
#property script_show_inputs
#property description "WDO Intermarket Flow Pro 0.01.2"
#property description "Diagnóstico histórico limitado por registros e por consultas."

#include "../include/IFP_SymbolReports.mqh"

input int InpHistorySymbols=12;
input bool InpLast5=true;
input bool InpLast15=true;
input bool InpLast60=true;
input bool InpCurrentSession=true;
input bool InpPreviousSession=true;
input int InpAdditionalMinutes=0; // até 10080 minutos
input datetime InpAdditionalEnd=0; // 0 usa a referência de servidor
input int InpMaxTicksPerQuery=30000;
input int InpMaxCallsPerQuery=128;
input int InpRawTicksPerQuery=0;
input int InpHistorySyncWaitMs=2500;

#define IFP_HISTORY_HEADER "simbolo;janela;base_janela;modo;inicio_pedido_msc;fim_pedido_msc;primeiro_recebido_msc;ultimo_recebido_msc;prefixo_consultado_ate_msc;registros;cotacao;negociacao;last_valido;volume_positivo;volume_real_positivo;timestamps_repetidos_adjacentes;registros_iguais_mesmo_timestamp;duplicidade_medicao_limitada;fora_de_ordem;intervalos;media_ms;mediana_ms;p95_ms;maximo_ms;consultas;erros;primeiro_erro;ultimo_erro;status;sync_inicio;sync_fim;probe_copyticks;erro_probe"

void WriteHistory(IFPRun &run,const int file,const string symbol,const IFPWindow &window,const uint mode,
                  const IFPQuery &q,IFPTicks &stats,const string state,const int probe,const int probe_error)
{
   string row=IFPCsvField(symbol);
   IFPField(row,window.label);
   IFPField(row,window.basis);
   IFPField(row,IFPMode(mode));
   IFPField(row,window.available ? IFPUlong(window.from) : IFP_NA);
   IFPField(row,window.available ? IFPUlong(window.to) : IFP_NA);
   IFPField(row,q.fetched_from>0 ? IFPInt(q.fetched_from) : IFP_NA);
   IFPField(row,q.fetched_to>0 ? IFPInt(q.fetched_to) : IFP_NA);
   IFPField(row,q.reached_to>0 ? IFPUlong(q.reached_to) : IFP_NA);
   bool attempted=q.calls>0;
   IFPField(row,attempted ? IFPInt(stats.s.records) : IFP_NA);
   IFPField(row,attempted ? IFPInt(stats.s.quotes) : IFP_NA);
   IFPField(row,attempted ? IFPInt(stats.s.trades) : IFP_NA);
   IFPField(row,attempted ? IFPInt(stats.s.valid_last) : IFP_NA);
   IFPField(row,attempted ? IFPInt(stats.s.valid_volume) : IFP_NA);
   IFPField(row,attempted ? IFPInt(stats.s.valid_real) : IFP_NA);
   IFPField(row,attempted ? IFPInt(stats.s.repeats) : IFP_NA);
   IFPField(row,attempted ? IFPInt(stats.s.identical) : IFP_NA);
   IFPField(row,attempted ? IFPBool(stats.s.duplicate_limited) : IFP_NA);
   IFPField(row,attempted ? IFPInt(stats.s.out_of_order) : IFP_NA);
   IFPField(row,attempted ? IFPInt(stats.s.interval_count) : IFP_NA);
   bool intervals=stats.s.interval_count>0;
   double median=0;
   long p95=0;
   bool quantiles=stats.Quantiles(median,p95);
   IFPField(row,intervals ? IFPNum(stats.s.interval_sum/stats.s.interval_count) : IFP_NA);
   IFPField(row,quantiles ? IFPNum(median) : IFP_NA);
   IFPField(row,quantiles ? IFPInt(p95) : IFP_NA);
   IFPField(row,intervals ? IFPInt(stats.s.maximum_ms) : IFP_NA);
   IFPField(row,IFPInt(q.calls));
   IFPField(row,IFPInt(q.error_count));
   IFPField(row,q.error_count>0 ? IFPInt(q.first_error) : IFP_NA);
   IFPField(row,q.error_count>0 ? IFPInt(q.last_error) : IFP_NA);
   IFPField(row,state);
   IFPField(row,window.available ? IFPBool(q.sync_start) : IFP_NA);
   IFPField(row,attempted ? IFPBool(q.sync_end) : IFP_NA);
   IFPField(row,probe>=0 || probe_error!=0 ? IFPInt(probe) : IFP_NA);
   IFPField(row,probe_error!=0 ? IFPInt(probe_error) : IFP_NA);
   run.Row(file,row);
}

void OnStart()
{
   if(!IFPConfigOK() || InpHistorySymbols<1 || InpHistorySymbols>IFP_MAX_SYMBOLS ||
      InpAdditionalMinutes<0 || InpAdditionalMinutes>10080 || InpMaxTicksPerQuery<1 ||
      InpMaxTicksPerQuery>200000 || InpMaxCallsPerQuery<1 || InpMaxCallsPerQuery>1024 ||
      InpRawTicksPerQuery<0 || InpRawTicksPerQuery>5000 || InpHistorySyncWaitMs<0 || InpHistorySyncWaitMs>10000)
   {
      Print("IFP: parâmetros inválidos.");
      return;
   }
   IFPRun run;
   if(!run.Start("historico",InpCommonFiles)) return;
   int history=run.Open("tick_history_quality.csv",IFP_HISTORY_HEADER);
   int aggressions=run.Open("aggression_flags.csv",IFP_AGGRESSION_HEADER);
   int curve=run.Open("interest_rate_curve.csv",IFP_CURVE_HEADER);
   int time=run.Open("time_diagnostics.csv",IFP_TIME_HEADER);
   int quality=run.Open("asset_quality.csv",IFP_QUALITY_HEADER);
   int raw=InpRawTicksPerQuery>0 ? run.Open("raw_ticks.csv",IFP_RAW_HEADER) : INVALID_HANDLE;
   if(!run.ExportOK())
   {
      run.Finish("falha_exportacao");
      return;
   }
   IFPClock clock;
   IFPReadClock(clock);
   datetime reference=IFPServerReference(clock);
   IFPAsset assets[];
   IFPDiscover(assets,reference,run.log);
   int chosen[];
   IFPChoose(assets,InpHistorySymbols,chosen);
   bool owned[IFP_MAX_SYMBOLS];
   ArrayInitialize(owned,false);
   int selected=ArraySize(chosen);
   for(int i=0;i<selected && !IsStopped();i++)
      IFPSelect(assets[chosen[i]].name,owned[i],run.log);
   if(selected==0) run.log.Error("historico","",0,"Nenhum símbolo elegível selecionado.");
   if(selected>0 && InpHistorySyncWaitMs>0) Sleep(InpHistorySyncWaitMs);
   IFPTicks stats;
   IFPBookEvidence no_book={};
   for(int i=0;i<selected && !IsStopped();i++)
   {
      IFPAsset asset=assets[chosen[i]];
      IFPQuote quote;
      IFPGetQuote(asset.name,quote);
      IFPQuote snapshot=quote;
      IFPReadClock(clock);
      IFPWriteTime(run,time,asset,"snapshot_antes_historico",snapshot,clock);
      bool di1=asset.match.family=="DI1";
      IFPWindow windows[6];
      int count=0;
      if(InpLast5) IFPTimeWindow("ultimos_5_min",reference,5,windows[count++]);
      if(InpLast15) IFPTimeWindow("ultimos_15_min",reference,15,windows[count++]);
      if(InpLast60) IFPTimeWindow("ultimos_60_min",reference,60,windows[count++]);
      if(InpCurrentSession) IFPSessionWindow(asset.name,reference,false,windows[count++],di1);
      if(InpPreviousSession) IFPSessionWindow(asset.name,reference,true,windows[count++],di1);
      if(InpAdditionalMinutes>0)
         IFPTimeWindow("adicional",InpAdditionalEnd>0 ? InpAdditionalEnd : reference,InpAdditionalMinutes,windows[count++]);
      int probe=-1, probe_error=0;
      if(quote.synchronized && count>0)
      {
         MqlTick latest[1];
         ResetLastError();
         probe=CopyTicks(asset.name,latest,COPY_TICKS_ALL,0,1);
         probe_error=GetLastError();
         if(probe<=0 || probe_error!=0)
            run.log.Error("CopyTicks",asset.name,probe_error,"Sondagem do último tick.");
      }
      IFPSession session;
      IFPFindSession(asset.name,reference,false,session,di1);
      uint modes[]={COPY_TICKS_ALL,COPY_TICKS_INFO,COPY_TICKS_TRADE};
      for(int w=0;w<count && !IsStopped();w++)
      {
         for(int m=0;m<ArraySize(modes) && !IsStopped();m++)
         {
            IFPQuery query;
            int raw_left=InpRawTicksPerQuery;
            IFPHistory(asset.name,modes[m],windows[w],InpMaxTicksPerQuery,InpMaxCallsPerQuery,
                       query,stats,run,raw,raw_left);
            string state=IFPQueryStatus(windows[w].available,query.partial,stats.s.records);
            WriteHistory(run,history,asset.name,windows[w],modes[m],query,stats,state,probe,probe_error);
            IFPWriteAggression(run,aggressions,asset.name,"historico_recuperado",windows[w].label,
                               IFPMode(modes[m]),state,stats,query.calls>0 && (!query.partial || query.rows>0));
            if(m!=0) continue;
            bool representative=!asset.expired && !asset.disabled &&
                                session.status=="dentro_horario_previsto" && windows[w].available &&
                                windows[w].from>=(ulong)session.from*1000 && session.segments==1 &&
                                windows[w].to<=(ulong)session.to*1000;
            double duration=!query.partial && windows[w].available ?
                            (windows[w].to-windows[w].from+1)/1000.0 : 0;
            IFPWriteCurve(run,curve,asset,quote,reference,"historico_recuperado",windows[w].label,stats.s,
                          query.calls>0,duration);
            IFPWriteQuality(run,quality,asset.name,"historico_recuperado",windows[w].label,
                            quote,stats.s,no_book,representative,query.partial || query.calls==0);
         }
      }
   }
   for(int i=0;i<selected;i++) IFPUnselect(assets[chosen[i]].name,owned[i],run.log);
   run.Note("Símbolos consultados "+IFPInt(selected)+" | limite por consulta "+IFPInt(InpMaxTicksPerQuery)+
            " registros e "+IFPInt(InpMaxCallsPerQuery)+" chamadas");
   run.Note("As janelas podem se sobrepor. O calendário semanal do servidor é indicativo e não confirma feriados.");
   run.Finish(IsStopped() ? "interrompido" : "finalizado");
}

