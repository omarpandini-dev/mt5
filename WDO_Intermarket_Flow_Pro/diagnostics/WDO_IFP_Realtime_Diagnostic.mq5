#property strict
#property description "Monitor diagnóstico multissímbolos sem negociação."

#property description "WDO Intermarket Flow Pro 0.01.2"
#include "../include/IFP_SymbolReports.mqh"
#include "../include/IFP_BookDiagnostics.mqh"

input int InpTimerMs=250;
input int InpDurationMinutes=15;
input int InpRealtimeSymbols=12;
input int InpBookSymbols=6;
input int InpTimerBudgetMs=35;
input int InpTickQueriesPerTimer=2;
input int InpMaxBacklogSeconds=30;
input int InpRawTicksPerSymbol=0;
input int InpRawBookSnapshotsPerSymbol=0;
input int InpRawBookLevels=32;

#define IFP_REALTIME_HEADER "simbolo;duracao_s;timer_alvo_ms;timer_chamadas;timer_intervalo_media_ms;timer_intervalo_max_ms;timer_intervalos_longos;processamento_medio_us;processamento_max_us;timers_orcamento_atingido;visitas_ativo;falhas_snapshot;falhas_sincronizacao;snapshots_atualizados;alteracoes_bid_ask_observadas;negocios_com_flags_em_snapshots_observados;intervalos_snapshot;media_intervalo_snapshot_ms;max_intervalo_snapshot_ms;fora_de_ordem_snapshot;consultas_incrementais;falhas_incrementais;subdivisoes_incrementais;lacunas_incrementais;ms_descartados_por_atraso;ticks_recuperados;negocios_recuperados;cotacoes_recuperadas;negocios_recuperados_flag_volume;negocios_recuperados_flag_volume_real;volume_recuperado;volume_real_recuperado;frequencia_ticks_recuperados_hz;media_intervalos_ticks_recuperados_ms;max_intervalo_ticks_recuperados_ms;fora_de_ordem_recuperado;ociosidade_atual_ms;ociosidade_max_ms;ociosidade_acima_limite;ultimo_snapshot_msc;cursor_incremental_msc;fim_aberto_msc;sessao_inicial_prevista;sessao_final_prevista;estado"

class IFPMonitor
{
public:
   IFPAsset asset;
   IFPQuote quote;
   IFPTicks observed,recovered;
   IFPBook book;
   string first_session;
   bool owns_selection, baseline;
   int raw_left;
   long visits, snapshot_failures, sync_failures, quote_changes, calls, failures, subdivisions, gaps;
   ulong next_ms, last_seen, idle_max, lost_ms, retry_after, span;
   long last_watermark;

   IFPMonitor()
   {
      owns_selection=false;
      baseline=false;
      quote.available=false;
      quote.sync_known=false;
      quote.synchronized=false;
      raw_left=0;
      visits=0;
      snapshot_failures=0;
      sync_failures=0;
      quote_changes=0;
      calls=0;
      failures=0;
      subdivisions=0;
      gaps=0;
      next_ms=0;
      last_seen=0;
      idle_max=0;
      lost_ms=0;
      retry_after=0;
      span=1000;
      last_watermark=0;
   }

   void Snapshot(const ulong now)
   {
      visits++;
      IFPQuote current;
      IFPGetQuote(asset.name,current);
      if(!current.synchronized) sync_failures++;
      if(!current.available)
      {
         snapshot_failures++;
         quote.sync_known=current.sync_known;
         quote.synchronized=current.synchronized;
         return;
      }
      if(current.tick.time_msc>last_watermark) last_watermark=current.tick.time_msc;
      if(!baseline)
      {
         baseline=true;
         last_seen=now;
      }
      else if(!IFPSameTick(quote.tick,current.tick))
      {
         observed.Add(current.tick);
         if(quote.tick.bid!=current.tick.bid || quote.tick.ask!=current.tick.ask) quote_changes++;
         if(now-last_seen>idle_max) idle_max=now-last_seen;
         last_seen=now;
      }
      quote=current;
      if(next_ms==0 && current.tick.time_msc>0)
      {
         // The first snapshot establishes the baseline; its millisecond is excluded.
         next_ms=(ulong)current.tick.time_msc+1;
      }
   }

   bool Recover(IFPRun &run,const int raw,const ulong now)
   {
      if(!quote.synchronized || !quote.available || next_ms==0 || last_watermark<=0 ||
         next_ms>=(ulong)last_watermark || now<retry_after) return false;
      ulong upper=(ulong)last_watermark-1;
      ulong backlog=(ulong)InpMaxBacklogSeconds*1000;
      if(upper-next_ms>=backlog)
      {
         ulong first=upper-backlog+1;
         lost_ms+=first-next_ms;
         next_ms=first;
         gaps++;
      }
      ulong end=next_ms+span-1;
      if(end>upper) end=upper;
      MqlTick ticks[IFP_TICK_BLOCK];
      ResetLastError();
      int copied=CopyTicksRange(asset.name,ticks,COPY_TICKS_ALL,next_ms,end);
      int error=GetLastError();
      calls++;
      bool saturated=error==ERR_HISTORY_SMALL_BUFFER || copied>=IFP_TICK_BLOCK;
      if(saturated && next_ms<end)
      {
         span=(end-next_ms+1)/2;
         subdivisions++;
         return true;
      }
      if((error!=0 || copied<0) && !saturated)
      {
         failures++;
         retry_after=GetTickCount64()+1000;
         if(failures<=3)
            run.log.Error("incremental",asset.name,error,"Intervalo será reavaliado antes de avançar o cursor.");
         return true;
      }
      if(saturated)
      {
         gaps++;
         run.log.Error("incremental",asset.name,error,"Capacidade atingida em um milissegundo; amostra incompleta.");
      }
      for(int i=0;i<copied && i<IFP_TICK_BLOCK;i++)
      {
         recovered.Add(ticks[i]);
         if(raw_left>0 && raw!=INVALID_HANDLE)
         {
            IFPWriteRaw(run,raw,asset.name,"incremental_recuperado","tempo_real","ALL",ticks[i]);
            raw_left--;
         }
      }
      next_ms=end+1;
      if(span<1000) span*=2;
      if(span>1000) span=1000;
      return true;
   }
};

IFPRun report;
IFPMonitor monitors[IFP_MAX_SYMBOLS];
int monitor_count=0, round_robin=0;
int realtime_csv=INVALID_HANDLE, book_csv=INVALID_HANDLE, time_csv=INVALID_HANDLE;
int raw_ticks=INVALID_HANDLE, raw_book=INVALID_HANDLE, aggression_csv=INVALID_HANDLE;
int curve_csv=INVALID_HANDLE, quality_csv=INVALID_HANDLE;
bool opened=false, active=false;
ulong started=0, previous_timer=0, timer_count=0, interval_sum=0, interval_max=0;
ulong elapsed_sum=0, elapsed_max=0, late_timers=0, budget_hits=0;

void WriteRealtime(IFPMonitor &monitor,const ulong finished,const string state)
{
   double seconds=(finished-started)/1000.0;
   IFPTickStats seen=monitor.observed.s, from_history=monitor.recovered.s;
   ulong idle=monitor.last_seen>0 ? finished-monitor.last_seen : finished-started;
   ulong idle_max=idle>monitor.idle_max ? idle : monitor.idle_max;
   IFPClock clock;
   IFPQuote final_quote;
   IFPGetQuote(monitor.asset.name,final_quote);
   IFPReadClock(clock);
   datetime reference=IFPServerReference(clock);
   IFPSession session;
   IFPFindSession(monitor.asset.name,reference,false,session,monitor.asset.match.family=="DI1");
   string name=monitor.asset.name;
   string row=IFPCsvField(name);
   IFPField(row,IFPNum(seconds));
   IFPField(row,IFPInt(InpTimerMs));
   IFPField(row,IFPUlong(timer_count));
   IFPField(row,timer_count>1 ? IFPNum((double)interval_sum/(timer_count-1)) : IFP_NA);
   IFPField(row,timer_count>1 ? IFPUlong(interval_max) : IFP_NA);
   IFPField(row,IFPUlong(late_timers));
   IFPField(row,timer_count>0 ? IFPNum((double)elapsed_sum/timer_count) : IFP_NA);
   IFPField(row,timer_count>0 ? IFPUlong(elapsed_max) : IFP_NA);
   IFPField(row,IFPUlong(budget_hits));
   IFPField(row,IFPInt(monitor.visits));
   IFPField(row,IFPInt(monitor.snapshot_failures));
   IFPField(row,IFPInt(monitor.sync_failures));
   IFPField(row,IFPInt(seen.records));
   IFPField(row,IFPInt(monitor.quote_changes));
   IFPField(row,IFPInt(seen.trades));
   IFPField(row,IFPInt(seen.interval_count));
   IFPField(row,seen.interval_count>0 ? IFPNum(seen.interval_sum/seen.interval_count) : IFP_NA);
   IFPField(row,seen.interval_count>0 ? IFPInt(seen.maximum_ms) : IFP_NA);
   IFPField(row,IFPInt(seen.out_of_order));
   IFPField(row,IFPInt(monitor.calls));
   IFPField(row,IFPInt(monitor.failures));
   IFPField(row,IFPInt(monitor.subdivisions));
   IFPField(row,IFPInt(monitor.gaps));
   IFPField(row,IFPUlong(monitor.lost_ms));
   IFPField(row,monitor.calls>0 ? IFPInt(from_history.records) : IFP_NA);
   IFPField(row,monitor.calls>0 ? IFPInt(from_history.trades) : IFP_NA);
   IFPField(row,monitor.calls>0 ? IFPInt(from_history.quotes) : IFP_NA);
   IFPField(row,monitor.calls>0 ? IFPInt(from_history.trade_volume_records) : IFP_NA);
   IFPField(row,monitor.calls>0 ? IFPInt(from_history.trade_real_records) : IFP_NA);
   IFPField(row,from_history.trade_volume_records>0 ? IFPNum(from_history.trade_volume) : IFP_NA);
   IFPField(row,from_history.trade_real_records>0 ? IFPNum(from_history.trade_real_volume) : IFP_NA);
   IFPField(row,monitor.calls>0 && seconds>0 ? IFPNum(from_history.records/seconds) : IFP_NA);
   IFPField(row,from_history.interval_count>0 ? IFPNum(from_history.interval_sum/from_history.interval_count) : IFP_NA);
   IFPField(row,from_history.interval_count>0 ? IFPInt(from_history.maximum_ms) : IFP_NA);
   IFPField(row,monitor.calls>0 ? IFPInt(from_history.out_of_order) : IFP_NA);
   IFPField(row,IFPUlong(idle));
   IFPField(row,IFPUlong(idle_max));
   IFPField(row,IFPBool(idle_max>=(ulong)InpIdleSeconds*1000));
   IFPField(row,monitor.baseline && monitor.quote.tick.time_msc>0 ? IFPInt(monitor.quote.tick.time_msc) : IFP_NA);
   IFPField(row,monitor.next_ms>0 ? IFPUlong(monitor.next_ms) : IFP_NA);
   IFPField(row,monitor.last_watermark>0 ? IFPInt(monitor.last_watermark) : IFP_NA);
   IFPField(row,monitor.first_session);
   IFPField(row,session.status);
   IFPField(row,state);
   report.Row(realtime_csv,row);
   IFPWriteTime(report,time_csv,monitor.asset,"snapshot_final",final_quote,clock);
   monitor.book.Write(report,book_csv,name,seconds);
   bool incomplete=monitor.gaps>0 || monitor.failures>0 || monitor.sync_failures>0 ||
                   monitor.snapshot_failures>0 || monitor.next_ms<(ulong)monitor.last_watermark ||
                   state!="finalizado" || monitor.calls==0;
   bool representative=state=="finalizado" && monitor.first_session=="dentro_horario_previsto" &&
                       session.status=="dentro_horario_previsto" && session.segments==1 &&
                       session.from>0 && reference>0 && reference-seconds>=session.from;
   IFPWriteQuality(report,quality_csv,name,"incremental_recuperado","tempo_real",final_quote,from_history,
                   monitor.book.evidence,representative,incomplete);
   IFPWriteAggression(report,aggression_csv,name,"snapshot_observado","tempo_real","snapshot",
                      monitor.baseline ? "observacao_pontual" : "indisponivel",monitor.observed,monitor.baseline);
   IFPWriteAggression(report,aggression_csv,name,"incremental_recuperado","tempo_real","ALL",
                      IFPQueryStatus(monitor.calls>0,incomplete,from_history.records),monitor.recovered,
                      monitor.calls>monitor.failures+monitor.subdivisions);
   IFPWriteCurve(report,curve_csv,monitor.asset,final_quote,reference,"incremental_recuperado","tempo_real",
                 from_history,monitor.calls>0,incomplete ? 0 : seconds);
}

void Finish(const string state)
{
   if(!opened) return;
   active=false;
   EventKillTimer();
   ulong finished=GetTickCount64();
   for(int i=0;i<monitor_count;i++)
      monitors[i].book.Release(monitors[i].asset.name,report.log);
   for(int i=0;i<monitor_count;i++)
   {
      WriteRealtime(monitors[i],finished,state);
      IFPUnselect(monitors[i].asset.name,monitors[i].owns_selection,report.log);
   }
   report.Note("Símbolos "+IFPInt(monitor_count)+" | limite de books "+IFPInt(InpBookSymbols)+
               " | duração alvo "+IFPInt(InpDurationMinutes)+" min | timer "+IFPInt(InpTimerMs)+" ms");
   report.Note("Orçamento "+IFPInt(InpTimerBudgetMs)+" ms | chamadas de ticks por timer "+
               IFPInt(InpTickQueriesPerTimer)+" | atraso máximo "+IFPInt(InpMaxBacklogSeconds)+" s");
   report.Note("Snapshots observados e registros recuperados podem descrever os mesmos eventos. O último milissegundo permanece aberto.");
   report.Finish(state);
   opened=false;
}

int OnInit()
{
   bool timer=InpTimerMs==50 || InpTimerMs==100 || InpTimerMs==250 || InpTimerMs==500 || InpTimerMs==1000;
   bool duration=InpDurationMinutes==5 || InpDurationMinutes==15 || InpDurationMinutes==30 || InpDurationMinutes==60;
   if(!IFPConfigOK() || !timer || !duration || InpRealtimeSymbols<1 || InpRealtimeSymbols>IFP_MAX_SYMBOLS ||
      InpBookSymbols<0 || InpBookSymbols>IFP_MAX_SYMBOLS || InpTimerBudgetMs<1 || InpTimerBudgetMs>=InpTimerMs ||
      InpTickQueriesPerTimer<1 || InpTickQueriesPerTimer>8 || InpMaxBacklogSeconds<1 ||
      InpMaxBacklogSeconds>300 || InpRawTicksPerSymbol<0 || InpRawTicksPerSymbol>5000 ||
      InpRawBookSnapshotsPerSymbol<0 || InpRawBookSnapshotsPerSymbol>100 || InpRawBookLevels<1 || InpRawBookLevels>256)
   {
      Print("IFP: parâmetros inválidos.");
      return INIT_PARAMETERS_INCORRECT;
   }
   if(!report.Start("tempo_real",InpCommonFiles)) return INIT_FAILED;
   opened=true;
   realtime_csv=report.Open("realtime_quality.csv",IFP_REALTIME_HEADER);
   book_csv=report.Open("book_quality.csv",IFP_BOOK_HEADER);
   time_csv=report.Open("time_diagnostics.csv",IFP_TIME_HEADER);
   aggression_csv=report.Open("aggression_flags.csv",IFP_AGGRESSION_HEADER);
   curve_csv=report.Open("interest_rate_curve.csv",IFP_CURVE_HEADER);
   quality_csv=report.Open("asset_quality.csv",IFP_QUALITY_HEADER);
   if(InpRawTicksPerSymbol>0) raw_ticks=report.Open("raw_ticks.csv",IFP_RAW_HEADER);
   if(InpRawBookSnapshotsPerSymbol>0) raw_book=report.Open("raw_book.csv",IFP_BOOK_RAW_HEADER);
   if(!report.ExportOK())
   {
      report.Finish("falha_exportacao");
      opened=false;
      return INIT_FAILED;
   }
   IFPClock clock;
   IFPReadClock(clock);
   IFPAsset assets[];
   IFPDiscover(assets,IFPServerReference(clock),report.log);
   int chosen[];
   IFPChoose(assets,InpRealtimeSymbols,chosen);
   started=GetTickCount64();
   int book_candidates=0;
   for(int i=0;i<ArraySize(chosen);i++)
   {
      int index=monitor_count++;
      monitors[index].asset=assets[chosen[i]];
      string name=monitors[index].asset.name;
      bool selected=IFPSelect(name,monitors[index].owns_selection,report.log);
      monitors[index].raw_left=InpRawTicksPerSymbol;
      if(selected && book_candidates<InpBookSymbols)
      {
         monitors[index].book.Subscribe(name,report.log);
         book_candidates++;
      }
      monitors[index].Snapshot(GetTickCount64());
      IFPSession session;
      IFPFindSession(name,IFPServerReference(clock),false,session,monitors[index].asset.match.family=="DI1");
      monitors[index].first_session=session.status;
      IFPReadClock(clock);
      IFPWriteTime(report,time_csv,monitors[index].asset,"snapshot_inicial",monitors[index].quote,clock);
   }
   ResetLastError();
   if(monitor_count==0 || !EventSetMillisecondTimer(InpTimerMs))
   {
      report.log.Error("OnInit","",GetLastError(),"Sem símbolos selecionados ou falha ao iniciar o timer.");
      Finish("falha_inicializacao");
      return INIT_FAILED;
   }
   active=true;
   return INIT_SUCCEEDED;
}

void OnTimer()
{
   if(!active) return;
   ulong now=GetTickCount64(), begin=GetMicrosecondCount();
   if(now-started>=(ulong)InpDurationMinutes*60000)
   {
      Finish("finalizado");
      ExpertRemove();
      return;
   }
   if(previous_timer>0)
   {
      ulong delta=now-previous_timer;
      interval_sum+=delta;
      if(delta>interval_max) interval_max=delta;
      if(delta>(ulong)InpTimerMs*3/2) late_timers++;
   }
   previous_timer=now;
   timer_count++;
   int queries=0;
   ulong budget=(ulong)InpTimerBudgetMs*1000;
   int visited=0;
   for(;visited<monitor_count;visited++)
   {
      int index=round_robin;
      round_robin=(round_robin+1)%monitor_count;
      monitors[index].Snapshot(GetTickCount64());
      if(GetMicrosecondCount()-begin<budget)
         monitors[index].book.Sample(monitors[index].asset.name,report,raw_book,
                                     InpRawBookSnapshotsPerSymbol,InpRawBookLevels);
      if(queries<InpTickQueriesPerTimer && GetMicrosecondCount()-begin<budget &&
         monitors[index].Recover(report,raw_ticks,GetTickCount64())) queries++;
      if(GetMicrosecondCount()-begin>=budget)
      {
         budget_hits++;
         break;
      }
   }
   // On a full pass, rotate which symbols get the first incremental calls.
   if(visited==monitor_count) round_robin=(round_robin+1)%monitor_count;
   ulong elapsed=GetMicrosecondCount()-begin;
   elapsed_sum+=elapsed;
   if(elapsed>elapsed_max) elapsed_max=elapsed;
}

void OnBookEvent(const string &symbol)
{
   if(!active) return;
   for(int i=0;i<monitor_count;i++)
   {
      if(monitors[i].asset.name!=symbol) continue;
      monitors[i].book.Event(GetTickCount64());
      break;
   }
}

void OnDeinit(const int reason)
{
   Finish("interrompido_"+IFPInt(reason));
}

