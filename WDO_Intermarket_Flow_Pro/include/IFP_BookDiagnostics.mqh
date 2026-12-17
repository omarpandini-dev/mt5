#ifndef IFP_BOOK
#define IFP_BOOK
#include "IFP_QualityAssessment.mqh"

struct IFPBookSnapshot
{
   int count, bids, asks, bid_market, ask_market, unknown, invalid_price, int_levels, real_levels;
   double bid, ask, volume, volume_real;
};

bool IFPBookLevels(MqlBookInfo &levels[],IFPBookSnapshot &view)
{
   ZeroMemory(view);
   view.count=ArraySize(levels);
   for(int i=0;i<view.count;i++)
   {
      double price=levels[i].price;
      bool bid=levels[i].type==BOOK_TYPE_BUY, ask=levels[i].type==BOOK_TYPE_SELL;
      if(levels[i].volume>0) { view.int_levels++; view.volume+=(double)levels[i].volume; }
      if(IFPRealVolume(levels[i].volume_real)) { view.real_levels++; view.volume_real+=levels[i].volume_real; }
      if(bid || ask)
      {
         if(!IFPPrice(price))
         {
            view.invalid_price++;
            continue;
         }
         if(bid)
         {
            if(view.bids==0 || price>view.bid) view.bid=price;
            view.bids++;
         }
         else
         {
            if(view.asks==0 || price<view.ask) view.ask=price;
            view.asks++;
         }
      }
      else if(levels[i].type==BOOK_TYPE_BUY_MARKET) view.bid_market++;
      else if(levels[i].type==BOOK_TYPE_SELL_MARKET) view.ask_market++;
      else view.unknown++;
   }
   return view.bids+view.asks>0;
}

bool IFPSameBook(MqlBookInfo &a[],MqlBookInfo &b[])
{
   int count=ArraySize(a);
   if(count!=ArraySize(b)) return false;
   for(int i=0;i<count;i++)
      if(a[i].type!=b[i].type || a[i].price!=b[i].price ||
         a[i].volume!=b[i].volume || a[i].volume_real!=b[i].volume_real) return false;
   return true;
}

#define IFP_BOOK_HEADER "simbolo;inscricao_tentada;inscricao_ok;erro_inscricao;eventos;eventos_hz;intervalo_medio_evento_ms;consultas_ok;erros_consulta;ultimo_erro;vazios;invalidos;com_niveis_validos;distintos_inclui_primeiro;alteracoes;distintos_hz;profundidade_maxima_valida;ultimo_total;ultimo_bid_niveis;ultimo_ask_niveis;ultimo_buy_market;ultimo_sell_market;ultimo_tipos_desconhecidos;ultimo_precos_invalidos;melhor_bid;melhor_ask;spread_bruto;ultimo_volume_pos_niveis;ultimo_volume_real_pos_niveis;ultimo_volume_somado;ultimo_volume_real_somado;liberacao_ok;erro_liberacao;snapshots_gravados"
#define IFP_BOOK_RAW_HEADER "simbolo;snapshot;hora_local_observacao;monotonico_ms;nivel;tipo;preco_original;volume_original;volume_real_original"

class IFPBook
{
private:
   MqlBookInfo m_previous[],m_buffer[];
   IFPBookSnapshot m_last;
   bool m_has_snapshot,m_owned,m_release_ok;
   int m_sub_error,m_get_error,m_release_error;
   long m_calls_ok,m_empty,m_distinct,m_saved;
   ulong m_first_event,m_last_event,m_event_delta_sum;
public:
   IFPBookEvidence evidence;
   IFPBook()
   {
      ZeroMemory(evidence);
      ZeroMemory(m_last);
      m_has_snapshot=false;
      m_owned=false;
      m_release_ok=false;
      m_sub_error=0;
      m_get_error=0;
      m_release_error=0;
      m_calls_ok=0;
      m_empty=0;
      m_distinct=0;
      m_saved=0;
      m_first_event=0;
      m_last_event=0;
      m_event_delta_sum=0;
   }
   bool Owned() const { return m_owned; }
   void Subscribe(const string symbol,IFPLogger &log)
   {
      if(evidence.attempted) return;
      evidence.attempted=true;
      ResetLastError();
      m_owned=MarketBookAdd(symbol);
      evidence.subscribed=m_owned;
      if(!m_owned)
      {
         m_sub_error=GetLastError();
         log.Error("MarketBookAdd",symbol,m_sub_error,"Inscrição indisponível.");
      }
   }
   void Event(const ulong observed)
   {
      if(!m_owned) return;
      if(evidence.events==0) m_first_event=observed;
      else m_event_delta_sum+=observed-m_last_event;
      m_last_event=observed;
      evidence.events++;
   }
   void Sample(const string symbol,IFPRun &run,const int raw,const int max_saved,const int max_levels)
   {
      if(!m_owned) return;
      ResetLastError();
      if(!MarketBookGet(symbol,m_buffer))
      {
         m_get_error=GetLastError();
         evidence.errors++;
         if(evidence.errors<=3)
            run.log.Error("MarketBookGet",symbol,m_get_error,"Snapshot indisponível.");
         return;
      }
      m_calls_ok++;
      evidence.sampled=true;
      if(IFPBookLevels(m_buffer,m_last))
      {
         evidence.valid_snapshots++;
         int depth=m_last.bids+m_last.asks;
         if(depth>evidence.depth) evidence.depth=depth;
      }
      else
      {
         evidence.invalid_snapshots++;
         if(m_last.count==0) m_empty++;
      }
      if(m_has_snapshot && IFPSameBook(m_buffer,m_previous)) return;
      if(m_has_snapshot) evidence.changes++;
      m_distinct++;
      if(ArrayCopy(m_previous,m_buffer)!=ArraySize(m_buffer) ||
         ArrayResize(m_previous,ArraySize(m_buffer))!=ArraySize(m_buffer))
      {
         m_has_snapshot=false;
         evidence.errors++;
         run.log.Error("book_snapshot",symbol,GetLastError(),"Falha ao preservar snapshot anterior.");
      }
      else m_has_snapshot=true;
      if(raw==INVALID_HANDLE || m_saved>=max_saved) return;
      m_saved++;
      string observed=IFPDate(TimeLocal()), mono=IFPUlong(GetTickCount64());
      if(m_last.count==0)
      {
         string row=IFPCsvField(symbol);
         IFPField(row,IFPInt(m_distinct));
         IFPField(row,observed);
         IFPField(row,mono);
         for(int i=0;i<5;i++) IFPField(row,IFP_NA);
         run.Row(raw,row);
      }
      for(int i=0;i<m_last.count && i<max_levels;i++)
      {
         string row=IFPCsvField(symbol);
         IFPField(row,IFPInt(m_distinct));
         IFPField(row,observed);
         IFPField(row,mono);
         IFPField(row,IFPInt(i));
         IFPField(row,EnumToString(m_buffer[i].type));
         IFPField(row,IFPNum(m_buffer[i].price));
         IFPField(row,IFPInt(m_buffer[i].volume));
         IFPField(row,IFPNum(m_buffer[i].volume_real));
         run.Row(raw,row);
      }
   }
   void Release(const string symbol,IFPLogger &log)
   {
      if(!m_owned) return;
      ResetLastError();
      m_release_ok=MarketBookRelease(symbol);
      if(!m_release_ok)
      {
         m_release_error=GetLastError();
         log.Error("MarketBookRelease",symbol,m_release_error,"Falha ao liberar inscrição própria.");
      }
      m_owned=false;
   }
   void Write(IFPRun &run,const int file,const string symbol,const double seconds)
   {
      string row=IFPCsvField(symbol);
      bool attempted=evidence.attempted, subscribed=evidence.subscribed, sampled=evidence.sampled;
      IFPField(row,IFPBool(attempted));
      IFPField(row,attempted ? IFPBool(subscribed) : IFP_NA);
      IFPField(row,attempted && !subscribed ? IFPInt(m_sub_error) : IFP_NA);
      IFPField(row,subscribed ? IFPInt(evidence.events) : IFP_NA);
      IFPField(row,subscribed && seconds>0 ? IFPNum(evidence.events/seconds) : IFP_NA);
      IFPField(row,evidence.events>1 ? IFPNum((double)m_event_delta_sum/(evidence.events-1)) : IFP_NA);
      IFPField(row,subscribed ? IFPInt(m_calls_ok) : IFP_NA);
      IFPField(row,subscribed ? IFPInt(evidence.errors) : IFP_NA);
      IFPField(row,m_get_error!=0 ? IFPInt(m_get_error) : IFP_NA);
      IFPField(row,sampled ? IFPInt(m_empty) : IFP_NA);
      IFPField(row,sampled ? IFPInt(evidence.invalid_snapshots) : IFP_NA);
      IFPField(row,sampled ? IFPInt(evidence.valid_snapshots) : IFP_NA);
      IFPField(row,sampled ? IFPInt(m_distinct) : IFP_NA);
      IFPField(row,sampled ? IFPInt(evidence.changes) : IFP_NA);
      IFPField(row,sampled && seconds>0 ? IFPNum(m_distinct/seconds) : IFP_NA);
      IFPField(row,sampled ? IFPInt(evidence.depth) : IFP_NA);
      IFPField(row,sampled ? IFPInt(m_last.count) : IFP_NA);
      IFPField(row,sampled ? IFPInt(m_last.bids) : IFP_NA);
      IFPField(row,sampled ? IFPInt(m_last.asks) : IFP_NA);
      IFPField(row,sampled ? IFPInt(m_last.bid_market) : IFP_NA);
      IFPField(row,sampled ? IFPInt(m_last.ask_market) : IFP_NA);
      IFPField(row,sampled ? IFPInt(m_last.unknown) : IFP_NA);
      IFPField(row,sampled ? IFPInt(m_last.invalid_price) : IFP_NA);
      IFPField(row,m_last.bids>0 ? IFPNum(m_last.bid) : IFP_NA);
      IFPField(row,m_last.asks>0 ? IFPNum(m_last.ask) : IFP_NA);
      IFPField(row,m_last.bids>0 && m_last.asks>0 ? IFPNum(m_last.ask-m_last.bid) : IFP_NA);
      IFPField(row,sampled ? IFPInt(m_last.int_levels) : IFP_NA);
      IFPField(row,sampled ? IFPInt(m_last.real_levels) : IFP_NA);
      IFPField(row,m_last.int_levels>0 ? IFPNum(m_last.volume) : IFP_NA);
      IFPField(row,m_last.real_levels>0 ? IFPNum(m_last.volume_real) : IFP_NA);
      IFPField(row,subscribed ? IFPBool(m_release_ok) : IFP_NA);
      IFPField(row,m_release_error!=0 ? IFPInt(m_release_error) : IFP_NA);
      IFPField(row,subscribed ? IFPInt(m_saved) : IFP_NA);
      run.Row(file,row);
   }
};
#endif

