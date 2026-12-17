#ifndef IFP_TYPES
#define IFP_TYPES
#define IFP_VERSION "0.01.2"
#define IFP_SCHEMA "0.01.2"
#define IFP_NA "NA"
#define IFP_TICK_BLOCK 2048
#define IFP_MAX_SYMBOLS 32

enum IFPUnit { UNIT_UNKNOWN, UNIT_PERCENT, UNIT_DECIMAL, UNIT_PU, UNIT_FUTURE_PRICE, UNIT_OTHER };

struct IFPMatch
{
   string family, group, rule, hint;
   bool review, continuous;
   int year, month;
};

struct IFPMaturity
{
   string comparison, state, horizon;
   bool days_known;
   int days;
   datetime last_trading_day, last_trading_calendar, financial_date;
   string source, confidence, validation;
};

struct IFPAsset
{
   string name, description, path, exchange, kind, identity, identity_evidence;
   bool selected, custom, expired, disabled, expiry_known, expiry_read, calculation_known;
   long expiry, calculation;
   int expiry_error;
   IFPMatch match;
};

struct IFPQuote
{
   MqlTick tick;
   bool available, sync_known, synchronized, selected_known, selected;
   int tick_error;
};

struct IFPThresholds
{
   int samples, depth, book_events, book_changes, idle_seconds;
   double aggression_coverage;
};

string IFPBool(const bool value) { return value ? "1" : "0"; }
string IFPInt(const long value) { return IntegerToString(value); }
string IFPUlong(const ulong value) { return StringFormat("%I64u",value); }
string IFPNum(const double value)
{
   return MathIsValidNumber(value) ? StringFormat("%.16g",value) : IFP_NA;
}
string IFPDate(const datetime value)
{
   if(value<=0) return IFP_NA;
   MqlDateTime d;
   if(!TimeToStruct(value,d)) return IFP_NA;
   return StringFormat("%04d-%02d-%02dT%02d:%02d:%02d",d.year,d.mon,d.day,d.hour,d.min,d.sec);
}
bool IFPPrice(const double value)
{
   return MathIsValidNumber(value) && value!=EMPTY_VALUE && value!=0;
}
bool IFPRealVolume(const double value)
{
   return MathIsValidNumber(value) && value!=EMPTY_VALUE && value>0;
}
bool IFPFlag(const uint flags,const uint mask) { return (flags & mask)!=0; }
bool IFPCopyTrade(const uint flags)
{
   return IFPFlag(flags,TICK_FLAG_LAST|TICK_FLAG_VOLUME|TICK_FLAG_BUY|TICK_FLAG_SELL);
}
bool IFPCopyQuote(const uint flags) { return IFPFlag(flags,TICK_FLAG_BID|TICK_FLAG_ASK); }
bool IFPTickBid(const MqlTick &tick)
{
   return IFPPrice(tick.bid) || (tick.bid==0 && IFPPrice(tick.ask) && IFPFlag(tick.flags,TICK_FLAG_BID));
}
bool IFPTickAsk(const MqlTick &tick)
{
   return IFPPrice(tick.ask) || (tick.ask==0 && IFPPrice(tick.bid) && IFPFlag(tick.flags,TICK_FLAG_ASK));
}
bool IFPTickLast(const MqlTick &tick)
{
   return IFPPrice(tick.last) || (tick.last==0 && IFPFlag(tick.flags,TICK_FLAG_LAST) &&
          (tick.volume>0 || IFPRealVolume(tick.volume_real) ||
           IFPFlag(tick.flags,TICK_FLAG_BUY|TICK_FLAG_SELL)));
}
bool IFPSameTick(const MqlTick &a,const MqlTick &b)
{
   return a.time==b.time && a.time_msc==b.time_msc && a.flags==b.flags &&
          a.bid==b.bid && a.ask==b.ask && a.last==b.last &&
          a.volume==b.volume && a.volume_real==b.volume_real;
}
#endif

