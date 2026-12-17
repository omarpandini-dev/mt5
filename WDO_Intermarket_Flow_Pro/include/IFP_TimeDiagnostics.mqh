#ifndef IFP_TIME
#define IFP_TIME
#include "IFP_SymbolDiscovery.mqh"
#include "IFP_ReportGenerator.mqh"

struct IFPClock
{
   datetime local, gmt, server_quote, server_estimated;
   ulong monotonic;
   bool connected, tester;
};
struct IFPSession
{
   datetime from, to;
   string status;
   int segments;
};
struct IFPWindow
{
   string label, basis;
   ulong from, to;
   bool available;
};

void IFPReadClock(IFPClock &clock)
{
   clock.monotonic=GetTickCount64();
   clock.local=TimeLocal();
   clock.gmt=TimeGMT();
   clock.server_quote=TimeCurrent();
   clock.server_estimated=TimeTradeServer();
   clock.connected=TerminalInfoInteger(TERMINAL_CONNECTED)!=0;
   clock.tester=MQLInfoInteger(MQL_TESTER)!=0;
}

datetime IFPServerReference(const IFPClock &clock)
{
   if(!clock.connected) return 0;
   return clock.server_estimated>0 ? clock.server_estimated : clock.server_quote;
}

bool IFPSessionInterval(const datetime day,const datetime from,const datetime to,datetime &start,datetime &end)
{
   if(from<0 || from>=86400 || to<0 || to>172800 || from==to) return false;
   start=day+from;
   end=day+to;
   if(end<=start) end+=86400;
   return true;
}

bool IFPFullDaySession(const datetime from,const datetime to)
{
   return from%86400==0 && to-from==86400;
}

int IFPDaySessions(const string symbol,const datetime day,datetime &starts[],datetime &ends[],bool &zero_session)
{
   ArrayResize(starts,0);
   ArrayResize(ends,0);
   zero_session=false;
   MqlDateTime date;
   if(!TimeToStruct(day,date)) return 0;
   for(uint index=0;index<32;index++)
   {
      datetime from,to;
      if(!SymbolInfoSessionTrade(symbol,(ENUM_DAY_OF_WEEK)date.day_of_week,index,from,to)) break;
      if(from==0 && to==0) zero_session=true;
      datetime start,end;
      if(!IFPSessionInterval(day,from,to,start,end)) continue;
      int size=ArraySize(starts);
      if(ArrayResize(starts,size+1)!=size+1 || ArrayResize(ends,size+1)!=size+1) return size;
      starts[size]=start;
      ends[size]=end;
   }
   return ArraySize(starts);
}

void IFPFindSession(const string symbol,const datetime now,const bool previous,IFPSession &session,const bool di1=false)
{
   session.from=0;
   session.to=0;
   session.segments=0;
   session.status="horario_indisponivel";
   if(now<=0) return;
   datetime today=IFPDay(now);
   datetime starts[],ends[];
   int first=0;
   bool zero_session=false, saw_zero=false;
   if(IFPDaySessions(symbol,today-86400,starts,ends,zero_session)>0)
   {
      for(int i=0;i<ArraySize(ends);i++)
         if(ends[i]>now && starts[i]<=now) { first=1; break; }
   }
   for(int offset=first+(previous ? 1 : 0);offset<=(previous ? first+7 : first);offset++)
   {
      int n=IFPDaySessions(symbol,today-offset*86400,starts,ends,zero_session);
      saw_zero=saw_zero || zero_session;
      if(n==0) continue;
      bool inside=false, full_day=false;
      for(int i=0;i<n;i++)
      {
         if(session.from==0 || starts[i]<session.from) session.from=starts[i];
         if(ends[i]>session.to) session.to=ends[i];
         if(now>=starts[i] && now<ends[i]) inside=true;
         if(IFPFullDaySession(starts[i],ends[i])) full_day=true;
      }
      session.segments=n;
      if(di1 && full_day) session.status="grade_24h_inconclusiva";
      else session.status=previous ? "sessao_semanal_anterior" :
                          (inside ? "dentro_horario_previsto" : "fora_horario_previsto");
      return;
   }
   if(saw_zero) session.status="sessao_zero_inconclusiva";
   else session.status=previous ? "sessao_anterior_indisponivel" : "sem_sessao_prevista_ou_calendario_indisponivel";
}

void IFPTimeWindow(const string label,const datetime end,const int minutes,IFPWindow &window)
{
   window.label=label;
   window.basis="relogio_servidor";
   window.available=end>minutes*60;
   window.from=window.available ? (ulong)(end-minutes*60)*1000 : 0;
   window.to=window.available ? (ulong)end*1000 : 0;
}

void IFPSessionWindow(const string symbol,const datetime now,const bool previous,IFPWindow &window,const bool di1=false)
{
   IFPSession session;
   IFPFindSession(symbol,now,previous,session,di1);
   window.label=previous ? "pregao_anterior" : "pregao_atual";
   window.basis=session.status;
   window.available=session.status!="grade_24h_inconclusiva" &&
                    session.from>0 && session.from<now && session.to>session.from;
   window.from=window.available ? (ulong)session.from*1000 : 0;
   datetime end=session.to<now ? session.to : now;
   window.to=window.available ? (ulong)end*1000-(end==session.to ? 1 : 0) : 0;
}

#define IFP_TIME_HEADER "simbolo;origem;tick_time_original;tick_time_msc_original;hora_ultima_cotacao_servidor;hora_servidor_estimada;hora_local_observacao;hora_gmt_observacao;monotonico_observacao_ms;desvio_local_gmt_s;desvio_servidor_gmt_aparente_s;idade_aparente_cotacao_s;latencia_transmissao_ms;consistencia_relogios;sessao_prevista;inicio_sessao;fim_sessao;segmentos_sessao;sincronizado;conectado;estado_snapshot;erro_snapshot"

void IFPWriteTime(IFPRun &run,const int file,const IFPAsset &asset,const string source,const IFPQuote &quote,
                  const IFPClock &clock)
{
   datetime now=IFPServerReference(clock);
   IFPSession session;
   IFPFindSession(asset.name,now,false,session,asset.match.family=="DI1");
   bool tick_time=quote.available && quote.tick.time>0;
   bool tick_msc=quote.available && quote.tick.time_msc>0;
   bool clock_pair=tick_time && tick_msc;
   bool consistent=!clock_pair || quote.tick.time==quote.tick.time_msc/1000;
   bool comparable=tick_time && now>0 && consistent && quote.tick.time<=now+2;
   string row=IFPCsvField(asset.name);
   IFPField(row,source);
   IFPField(row,tick_time ? IFPDate(quote.tick.time) : IFP_NA);
   IFPField(row,tick_msc ? IFPInt(quote.tick.time_msc) : IFP_NA);
   IFPField(row,IFPDate(clock.server_quote));
   IFPField(row,IFPDate(clock.server_estimated));
   IFPField(row,IFPDate(clock.local));
   IFPField(row,clock.tester ? IFP_NA : IFPDate(clock.gmt));
   IFPField(row,IFPUlong(clock.monotonic));
   IFPField(row,!clock.tester && clock.local>0 && clock.gmt>0 ? IFPInt(clock.local-clock.gmt) : IFP_NA);
   IFPField(row,!clock.tester && clock.gmt>0 && now>0 ? IFPInt(now-clock.gmt) : IFP_NA);
   IFPField(row,comparable ? IFPInt(now-quote.tick.time) : IFP_NA);
   IFPField(row,IFP_NA);
   IFPField(row,!consistent ? "tick_time_divergente" :
                (!comparable && tick_time && now>0 ? "tick_adiante_da_referencia" :
                (comparable ? "compatibilidade_aparente" : "inconclusivo")));
   IFPField(row,session.status);
   IFPField(row,IFPDate(session.from));
   IFPField(row,IFPDate(session.to));
   IFPField(row,session.segments>0 ? IFPInt(session.segments) : IFP_NA);
   IFPField(row,quote.sync_known ? IFPBool(quote.synchronized) : IFP_NA);
   IFPField(row,IFPBool(clock.connected));
   IFPField(row,IFPQuoteStatus(quote));
   IFPField(row,quote.tick_error!=0 ? IFPInt(quote.tick_error) : IFP_NA);
   run.Row(file,row);
}
#endif

