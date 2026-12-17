#ifndef IFP_TICKS
#define IFP_TICKS
#include "IFP_TimeDiagnostics.mqh"

struct IFPTickStats
{
   long records, quotes, trades, valid_last, valid_volume, valid_real, repeats, identical, out_of_order;
   long buys, sells, both, unidentified, bid_flags, ask_flags, last_flags, volume_flags;
   long trade_volume_records, trade_real_records;
   double trade_volume, trade_real_volume;
   long first_msc, last_msc, last_trade_msc, timing_records, interval_count, maximum_ms, millisecond_resolution;
   double interval_sum;
   bool duplicate_limited;
};
struct IFPFlagBin
{
   uint flags;
   long count;
};

class IFPTicks
{
private:
   MqlTick m_same_time[];
   long m_intervals[];
   IFPFlagBin m_flags[];
   int m_same_count,m_interval_count,m_flag_count;
   long m_previous;
   bool m_have_previous;

   void CountFlags(const uint flags)
   {
      for(int i=0;i<m_flag_count;i++)
      {
         if(m_flags[i].flags==flags)
         {
            m_flags[i].count++;
            return;
         }
      }
      if(m_flag_count>=256 || ArrayResize(m_flags,m_flag_count+1,64)!=m_flag_count+1)
      {
         other_flags++;
         return;
      }
      m_flags[m_flag_count].flags=flags;
      m_flags[m_flag_count++].count=1;
   }
public:
   IFPTickStats s;
   long other_flags;

   IFPTicks() { Reset(0); }
   void Reset(const int interval_limit)
   {
      ZeroMemory(s);
      m_same_count=0;
      m_interval_count=0;
      m_flag_count=0;
      m_previous=0;
      m_have_previous=false;
      other_flags=0;
      ArrayResize(m_intervals,interval_limit);
   }
   void Add(const MqlTick &tick)
   {
      s.records++;
      bool trade=IFPCopyTrade(tick.flags), quote=IFPCopyQuote(tick.flags);
      bool last=IFPTickLast(tick), volume=tick.volume>0, real=IFPRealVolume(tick.volume_real);
      bool bid=IFPFlag(tick.flags,TICK_FLAG_BID), ask=IFPFlag(tick.flags,TICK_FLAG_ASK);
      bool flag_last=IFPFlag(tick.flags,TICK_FLAG_LAST), flag_volume=IFPFlag(tick.flags,TICK_FLAG_VOLUME);
      if(bid) s.bid_flags++;
      if(ask) s.ask_flags++;
      if(flag_last) s.last_flags++;
      if(flag_volume) s.volume_flags++;
      if(quote) s.quotes++;
      if(last) s.valid_last++;
      if(volume) s.valid_volume++;
      if(real) s.valid_real++;
      if(trade)
      {
         s.trades++;
         bool buy=IFPFlag(tick.flags,TICK_FLAG_BUY), sell=IFPFlag(tick.flags,TICK_FLAG_SELL);
         if(buy) s.buys++;
         if(sell) s.sells++;
         if(buy && sell) s.both++;
         if(!buy && !sell) s.unidentified++;
         if(flag_volume && volume)
         {
            s.trade_volume_records++;
            s.trade_volume+=(double)tick.volume;
         }
         if(flag_volume && real)
         {
            s.trade_real_records++;
            s.trade_real_volume+=tick.volume_real;
         }
         if(tick.time_msc>s.last_trade_msc) s.last_trade_msc=tick.time_msc;
      }
      CountFlags(tick.flags);
      if(tick.time_msc<=0)
      {
         m_have_previous=false;
         m_same_count=0;
         return;
      }
      if(s.timing_records==0) s.first_msc=tick.time_msc;
      s.last_msc=tick.time_msc;
      s.timing_records++;
      if(tick.time_msc%1000!=0) s.millisecond_resolution++;
      if(m_have_previous)
      {
         long delta=tick.time_msc-m_previous;
         if(delta<0)
         {
            s.out_of_order++;
            s.duplicate_limited=true;
         }
         else
         {
            s.interval_count++;
            s.interval_sum+=(double)delta;
            if(delta>s.maximum_ms) s.maximum_ms=delta;
            if(m_interval_count<ArraySize(m_intervals)) m_intervals[m_interval_count++]=delta;
         }
         if(delta==0) s.repeats++;
         else m_same_count=0;
      }
      for(int i=0;i<m_same_count;i++)
      {
         if(!IFPSameTick(tick,m_same_time[i])) continue;
         s.identical++;
         m_previous=tick.time_msc;
         m_have_previous=true;
         return;
      }
      if(m_same_count<IFP_TICK_BLOCK)
      {
         if(m_same_count<ArraySize(m_same_time) ||
            ArrayResize(m_same_time,m_same_count+1,64)==m_same_count+1)
            m_same_time[m_same_count++]=tick;
         else s.duplicate_limited=true;
      }
      else s.duplicate_limited=true;
      m_previous=tick.time_msc;
      m_have_previous=true;
   }
   string Distribution() const
   {
      if(s.records==0) return IFP_NA;
      string result="";
      for(int i=0;i<m_flag_count;i++)
      {
         if(i>0) result+=",";
         result+=IFPInt(m_flags[i].flags)+":"+IFPInt(m_flags[i].count);
      }
      if(other_flags>0) result+=",outros:"+IFPInt(other_flags);
      return result;
   }
   bool Quantiles(double &median,long &p95)
   {
      if(m_interval_count==0 || m_interval_count!=s.interval_count) return false;
      if(ArrayResize(m_intervals,m_interval_count)!=m_interval_count) return false;
      if(!ArraySort(m_intervals)) return false;
      median=((double)m_intervals[(m_interval_count-1)/2]+(double)m_intervals[m_interval_count/2])/2;
      p95=m_intervals[(int)MathCeil(0.95*m_interval_count)-1];
      return true;
   }
};

struct IFPQuery
{
   int calls, rows, error_count, first_error, last_error;
   int budget, limit;
   bool partial, sync_start, sync_end;
   long fetched_from, fetched_to;
   ulong reached_to;
};

string IFPQueryStatus(const bool requested,const bool partial,const long records)
{
   if(!requested) return "indisponivel";
   if(partial) return records>0 ? "parcial" : "inconclusivo";
   return records>0 ? "consulta_concluida_sem_erro" : "sem_registros_retornados";
}

#define IFP_RAW_HEADER "simbolo;origem;janela;modo;time_original;time_msc_original;bid;ask;last;volume;volume_real;flags"

void IFPWriteRaw(IFPRun &run,const int file,const string symbol,const string source,
                 const string window,const string mode,const MqlTick &tick)
{
   string row=IFPCsvField(symbol);
   IFPField(row,source);
   IFPField(row,window);
   IFPField(row,mode);
   IFPField(row,IFPDate(tick.time));
   IFPField(row,IFPInt(tick.time_msc));
   IFPField(row,IFPNum(tick.bid));
   IFPField(row,IFPNum(tick.ask));
   IFPField(row,IFPNum(tick.last));
   IFPField(row,IFPUlong(tick.volume));
   IFPField(row,IFPNum(tick.volume_real));
   IFPField(row,IFPInt(tick.flags));
   run.Row(file,row);
}

string IFPMode(const uint mode)
{
   if(mode==COPY_TICKS_TRADE) return "TRADE";
   if(mode==COPY_TICKS_INFO) return "INFO";
   return "ALL";
}

bool IFPHistoryBlock(const string symbol,const uint mode,const ulong from,const ulong to,
                     IFPQuery &query,IFPTicks &stats,IFPRun &run,const int raw,const string label,int &raw_left)
{
   if(IsStopped() || query.calls>=query.budget || query.rows>=query.limit)
   {
      query.partial=true;
      return false;
   }
   MqlTick ticks[IFP_TICK_BLOCK];
   ResetLastError();
   int copied=CopyTicksRange(symbol,ticks,mode,from,to);
   int error=GetLastError();
   query.calls++;
   bool saturated=error==ERR_HISTORY_SMALL_BUFFER || copied>=IFP_TICK_BLOCK;
   if(saturated && from<to)
   {
      ulong middle=from+(to-from)/2;
      if(!IFPHistoryBlock(symbol,mode,from,middle,query,stats,run,raw,label,raw_left)) return false;
      return IFPHistoryBlock(symbol,mode,middle+1,to,query,stats,run,raw,label,raw_left);
   }
   if(error!=0 || copied<0 || saturated)
   {
      query.partial=true;
      if(query.error_count++==0) query.first_error=error;
      query.last_error=error;
      run.log.Error("CopyTicksRange",symbol,error,label+" "+IFPMode(mode)+" "+IFPUlong(from)+".."+IFPUlong(to));
   }
   int take=copied;
   if(take>IFP_TICK_BLOCK) take=IFP_TICK_BLOCK;
   if(take>query.limit-query.rows)
   {
      take=query.limit-query.rows;
      query.partial=true;
   }
   for(int i=0;i<take;i++)
   {
      if(query.rows==0) query.fetched_from=ticks[i].time_msc;
      query.fetched_to=ticks[i].time_msc;
      stats.Add(ticks[i]);
      query.rows++;
      if(raw_left>0 && raw!=INVALID_HANDLE)
      {
         IFPWriteRaw(run,raw,symbol,"historico_recuperado",label,IFPMode(mode),ticks[i]);
         raw_left--;
      }
   }
   if(!query.partial) query.reached_to=to;
   // Preserve the evaluated prefix and stop on actual API failure or on the record limit.
   return !query.partial;
}

void IFPHistory(const string symbol,const uint mode,const IFPWindow &window,const int limit,const int budget,
                IFPQuery &query,IFPTicks &stats,IFPRun &run,const int raw,int &raw_left)
{
   ZeroMemory(query);
   stats.Reset(limit);
   if(!window.available || window.from>window.to || window.from==0) return;
   query.limit=limit;
   query.budget=budget;
   query.sync_start=SymbolIsSynchronized(symbol);
   if(!query.sync_start)
   {
      query.partial=true;
      run.log.Error("historico",symbol,0,"Símbolo sem sincronização inicial.");
      return;
   }
   ulong cursor=window.from;
   while(cursor<=window.to)
   {
      ulong end=cursor+899999;
      if(end>window.to) end=window.to;
      if(!IFPHistoryBlock(symbol,mode,cursor,end,query,stats,run,raw,window.label,raw_left)) break;
      cursor=end+1;
   }
   query.sync_end=SymbolIsSynchronized(symbol);
   if(!query.sync_end) query.partial=true;
}

#define IFP_AGGRESSION_HEADER "simbolo;origem;janela;modo;estado;registros;negocios;flag_buy;flag_sell;ambos;sem_lado;identificacao_univoca_pct;volume_positivo;volume_real_positivo;negocios_flag_volume_com_volume;negocios_flag_volume_com_volume_real;flag_bid;flag_ask;flag_last;flag_volume;combinacoes_mask_contagem"

void IFPWriteAggression(IFPRun &run,const int file,const string symbol,const string source,
                        const string window,const string mode,const string status,IFPTicks &stats,
                        const bool observed)
{
   string row=IFPCsvField(symbol);
   IFPField(row,source);
   IFPField(row,window);
   IFPField(row,mode);
   IFPField(row,status);
   IFPField(row,observed ? IFPInt(stats.s.records) : IFP_NA);
   IFPField(row,observed ? IFPInt(stats.s.trades) : IFP_NA);
   IFPField(row,observed ? IFPInt(stats.s.buys) : IFP_NA);
   IFPField(row,observed ? IFPInt(stats.s.sells) : IFP_NA);
   IFPField(row,observed ? IFPInt(stats.s.both) : IFP_NA);
   IFPField(row,observed ? IFPInt(stats.s.unidentified) : IFP_NA);
   IFPField(row,stats.s.trades>0 ? IFPNum(100.0*(stats.s.trades-stats.s.unidentified-stats.s.both)/stats.s.trades) : IFP_NA);
   IFPField(row,observed ? IFPInt(stats.s.valid_volume) : IFP_NA);
   IFPField(row,observed ? IFPInt(stats.s.valid_real) : IFP_NA);
   IFPField(row,observed ? IFPInt(stats.s.trade_volume_records) : IFP_NA);
   IFPField(row,observed ? IFPInt(stats.s.trade_real_records) : IFP_NA);
   IFPField(row,observed ? IFPInt(stats.s.bid_flags) : IFP_NA);
   IFPField(row,observed ? IFPInt(stats.s.ask_flags) : IFP_NA);
   IFPField(row,observed ? IFPInt(stats.s.last_flags) : IFP_NA);
   IFPField(row,observed ? IFPInt(stats.s.volume_flags) : IFP_NA);
   IFPField(row,stats.Distribution());
   run.Row(file,row);
}
#endif

