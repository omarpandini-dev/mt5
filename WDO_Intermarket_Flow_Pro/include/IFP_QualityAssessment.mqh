#ifndef IFP_QUALITY
#define IFP_QUALITY
#include "IFP_TickDiagnostics.mqh"

struct IFPQuality
{
   string quote, trade, book, time, overall;
};
struct IFPBookEvidence
{
   bool attempted, subscribed, sampled;
   long events, changes, valid_snapshots, invalid_snapshots, errors;
   int depth;
};

void IFPAssess(const IFPThresholds &limits,const IFPQuote &snapshot,const IFPTickStats &stats,
               const IFPBookEvidence &book,const bool representative,const bool failed,
               IFPQuality &grade)
{
   grade.quote="U";
   grade.trade="U";
   grade.book="U";
   grade.time="U";
   bool bid=snapshot.available && IFPTickBid(snapshot.tick);
   bool ask=snapshot.available && IFPTickAsk(snapshot.tick);
   bool last=snapshot.available && IFPTickLast(snapshot.tick);
   bool enough=representative && !failed && stats.records>=limits.samples;
   if(enough)
   {
      if(bid && ask && last && stats.quotes>=limits.samples && stats.valid_last>=limits.samples) grade.quote="A";
      else if((bid && ask) || stats.quotes>=limits.samples || stats.valid_last>=limits.samples) grade.quote="B";
      else if(bid || ask || last || stats.quotes>0 || stats.valid_last>0) grade.quote="C";
      else grade.quote="D";
      if(stats.trades>=limits.samples)
      {
         double coverage=100.0*(stats.trades-stats.unidentified-stats.both)/stats.trades;
         if(stats.trade_real_records>=limits.samples && coverage>=limits.aggression_coverage) grade.trade="A";
         else if(stats.trade_real_records>0 || stats.trade_volume_records>0 ||
                 stats.trades>stats.unidentified+stats.both) grade.trade="B";
         else grade.trade="C";
      }
      else if(stats.trades>0) grade.trade="C";
      else grade.trade="D";
      if(snapshot.sync_known && snapshot.synchronized &&
         stats.timing_records==stats.records && stats.out_of_order==0)
         grade.time=stats.millisecond_resolution>0 && stats.interval_count>=limits.samples-1 &&
                    stats.maximum_ms<=(long)limits.idle_seconds*1000 ? "A" : "B";
      else if(stats.timing_records>=limits.samples) grade.time=stats.out_of_order>0 ? "C" : "B";
      else grade.time=stats.timing_records>0 ? "C" : "D";
   }
   if(book.attempted && !book.subscribed && representative) grade.book="N";
   if(book.subscribed && book.sampled && representative)
   {
      if(book.valid_snapshots>0 && book.depth>=limits.depth && book.events>=limits.book_events &&
         book.changes>=limits.book_changes && book.errors==0) grade.book="A";
      else if(book.valid_snapshots>0 && (book.changes>0 || book.events>0)) grade.book="B";
      else if(book.valid_snapshots>0) grade.book="C";
      else if(book.invalid_snapshots>=limits.book_events) grade.book="D";
   }
   grade.overall="U";
   if(grade.quote=="A" && grade.trade=="A" && grade.book=="A" && grade.time=="A") grade.overall="A";
   else if(grade.quote=="A" || grade.quote=="B") grade.overall="B";
   else if(grade.quote=="C" || grade.trade=="A" || grade.trade=="B" || grade.book=="A" || grade.book=="B")
      grade.overall="C";
   else if(enough) grade.overall="D";
}

#define IFP_QUALITY_HEADER "simbolo;origem;janela;contexto_representativo;amostra_com_falha;cotacao;negociacao;book;temporal;geral"

void IFPWriteQuality(IFPRun &run,const int file,const string symbol,const string origin,const string window,
                     const IFPQuote &quote,const IFPTickStats &stats,const IFPBookEvidence &book,
                     const bool representative,const bool failed)
{
   IFPThresholds settings;
   IFPGetThresholds(settings);
   IFPQuality quality;
   IFPAssess(settings,quote,stats,book,representative,failed,quality);
   string row=IFPCsvField(symbol);
   IFPField(row,origin);
   IFPField(row,window);
   IFPField(row,IFPBool(representative));
   IFPField(row,IFPBool(failed));
   IFPField(row,quality.quote);
   IFPField(row,quality.trade);
   IFPField(row,quality.book);
   IFPField(row,quality.time);
   IFPField(row,quality.overall);
   run.Row(file,row);
}
#endif

