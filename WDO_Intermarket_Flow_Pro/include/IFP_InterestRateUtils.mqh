#ifndef IFP_INTEREST
#define IFP_INTEREST
#include "IFP_Config.mqh"

bool IFPContractCode(const string token,const string root,int &year,int &month)
{
   year=0;
   month=0;
   int length=StringLen(root);
   if(StringLen(token)!=length+3 || StringSubstr(token,0,length)!=root) return false;
   int position=StringFind("FGHJKMNQUVXZ",StringSubstr(token,length,1));
   int a=(int)StringGetCharacter(token,length+1)-48;
   int b=(int)StringGetCharacter(token,length+2)-48;
   if(position<0 || a<0 || a>9 || b<0 || b>9) return false;
   month=position+1;
   year=2000+a*10+b;
   return true;
}

datetime IFPDay(const datetime value)
{
   if(value<=0) return 0;
   return value-value%86400;
}

bool IFPValidContractMonth(const int year,const int month)
{
   return year>=2000 && year<2100 && month>=1 && month<=12;
}

bool IFPValidContractDate(const long value)
{
   // Codes encode 2000–2099. Reject the signed 32-bit limit and dates outside this domain.
   return value>=D'2000.01.01' && value<D'2100.01.01' && value!=2147483647;
}

string IFPDateOnly(const datetime value)
{
   return value>0 ? StringSubstr(IFPDate(value),0,10) : IFP_NA;
}

string IFPHorizon(const int days,const int immediate,const int short_term,const int medium,const int long_term)
{
   if(days<0) return "vencido";
   if(days<=immediate) return "imediato";
   if(days<=short_term) return "curto";
   if(days<=medium) return "medio";
   if(days<=long_term) return "longo";
   return "muito_longo";
}

void IFPGetMaturity(const int year,const int month,const datetime expiry,const datetime now,
                    IFPMaturity &result)
{
   result.comparison="indisponivel";
   result.state="indeterminado";
   result.horizon=IFP_NA;
   result.days_known=false;
   result.days=0;
   result.last_trading_day=0;
   result.last_trading_calendar=0;
   result.financial_date=0;
   result.source=IFP_NA;
   result.confidence="indeterminada";
   result.validation="data_indisponivel";
   MqlDateTime date, today;
   bool named=IFPValidContractMonth(year,month);
   bool valid=IFPValidContractDate(expiry);
   if(valid && named && TimeToStruct(expiry,date))
      result.comparison=date.year==year && date.mon==month ? "mes_coincide" : "divergente";
   if(now<=0) return;
   if(valid)
   {
      result.days_known=true;
      result.days=(int)((IFPDay(expiry)-IFPDay(now))/86400);
      result.state=expiry<=now ? "vencido" : "nao_vencido";
      result.horizon=result.state=="vencido" ? "vencido" :
                     IFPHorizon(result.days,InpImmediateDays,InpShortDays,InpMediumDays,InpLongDays);
   }
   else if(named && TimeToStruct(now,today) && year*12+month<today.year*12+today.mon)
      result.state="vencido_mes_nome";
}

datetime IFPParseCalendarDate(const string text)
{
   if(StringLen(text)!=10 || StringGetCharacter(text,4)!='-' || StringGetCharacter(text,7)!='-') return 0;
   string date=text;
   StringReplace(date,"-",".");
   datetime value=StringToTime(date);
   return IFPValidContractDate(value) && IFPDateOnly(value)==text ? value : 0;
}

void IFPGetDI1Maturity(const int year,const int month,const bool read,const long raw,const datetime now,
                       const string calendar,const string evidence,IFPMaturity &result)
{
   // The code can identify a past month. Only the official calendar can establish the financial day.
   IFPGetMaturity(year,month,0,now,result);
   if(!IFPValidContractMonth(year,month)) { result.validation="codigo_indisponivel"; return; }
   bool valid=read && IFPValidContractDate(raw);
   if(valid)
   {
      MqlDateTime date;
      TimeToStruct((datetime)raw,date);
      int difference=year*12+month-date.year*12-date.mon;
      result.comparison=difference==0 ? "mes_coincide" : (difference==1 ? "mes_anterior" : "divergente");
      result.validation=difference==0 ? "mes_codigo_sem_calendario" : "servidor_diverge_mes_codigo";
      if(difference==1)
      {
         result.last_trading_day=IFPDay((datetime)raw);
         result.source="SYMBOL_EXPIRATION_TIME";
         result.confidence="potencial";
         result.validation="potencial_ultimo_dia_negociacao";
      }
   }
   else if(read && raw!=0)
      result.validation="data_servidor_invalida";

   string key=StringFormat("%04d-%02d",year,month);
   string entry=IFPMapping(calendar,key);
   if(entry=="" || IFPTrim(evidence)=="") return;
   string dates[];
   if(StringSplit(entry,'|',dates)!=2)
   {
      result.validation="calendario_configurado_invalido";
      return;
   }
   datetime last_trade=IFPParseCalendarDate(IFPTrim(dates[0]));
   datetime financial=IFPParseCalendarDate(IFPTrim(dates[1]));
   if(last_trade<=0 || last_trade>=financial || StringSubstr(IFPDateOnly(financial),0,7)!=key ||
      financial-last_trade>31*86400)
   {
      result.validation="calendario_configurado_invalido";
      return;
   }
   result.last_trading_calendar=last_trade;
   result.financial_date=financial;
   result.source=evidence;
   result.confidence="calendario_oficial_declarado";
   datetime server_day=valid ? IFPDay((datetime)raw) : 0;
   if(!valid) result.validation="calendario_validado_servidor_indisponivel";
   else if(server_day==last_trade) result.validation="servidor_coincide_ultimo_dia";
   else if(server_day==financial) result.validation="servidor_coincide_vencimento_financeiro";
   else result.validation="servidor_diverge_calendario";
   if(now<=0) return;
   result.days_known=true;
   result.days=(int)((financial-IFPDay(now))/86400);
   result.state=result.days<0 ? "vencido" : (result.days==0 ? "vencimento_hoje" : "nao_vencido");
   result.horizon=IFPHorizon(result.days,InpImmediateDays,InpShortDays,InpMediumDays,InpLongDays);
}

IFPUnit IFPParseUnit(const string name)
{
   string token=IFPUpper(IFPTrim(name));
   if(token=="PERCENTUAL" || token=="RATE_PERCENT") return UNIT_PERCENT;
   if(token=="DECIMAL" || token=="RATE_DECIMAL") return UNIT_DECIMAL;
   if(token=="PU") return UNIT_PU;
   if(token=="PRECO_FUTURO") return UNIT_FUTURE_PRICE;
   if(token=="OUTRA") return UNIT_OTHER;
   return UNIT_UNKNOWN;
}

string IFPUnitCode(const IFPUnit unit)
{
   if(unit==UNIT_PERCENT) return "RATE_PERCENT";
   if(unit==UNIT_DECIMAL) return "RATE_DECIMAL";
   return unit==UNIT_UNKNOWN ? IFP_NA : IFPUnitName(unit);
}

IFPUnit IFPConfirmedUnit(const string symbol,const string family,const string broker,const string server,
                         const string symbols,const string families,const string evidence,string &configuration)
{
   configuration=IFP_NA;
   if(IFPTrim(evidence)=="") return UNIT_UNKNOWN;
   string exact=IFPMapping(symbols,symbol);
   if(exact!="")
   {
      IFPUnit unit=IFPParseUnit(exact);
      if(unit!=UNIT_UNKNOWN) configuration="simbolo_exato";
      return unit;
   }
   if(broker=="" || server=="" || family=="") return UNIT_UNKNOWN;
   IFPUnit unit=IFPParseUnit(IFPMapping(families,broker+"|"+server+"|"+family));
   if(unit!=UNIT_UNKNOWN) configuration="corretora_servidor_familia";
   return unit;
}

IFPUnit IFPProbableUnit(const string family,const bool confirmed_identity,const long digits,
                        const double tick_size,const double last)
{
   if(family!="DI1" || !confirmed_identity || digits!=3 || !IFPPrice(last) || last<=0 || last>=100)
      return UNIT_UNKNOWN;
   return MathAbs(tick_size-0.001)<1e-9 || MathAbs(tick_size-0.005)<1e-9 ? UNIT_PERCENT : UNIT_UNKNOWN;
}
string IFPUnitName(const IFPUnit unit)
{
   switch(unit)
   {
      case UNIT_PERCENT: return "taxa_percentual_anual";
      case UNIT_DECIMAL: return "taxa_decimal";
      case UNIT_PU: return "PU";
      case UNIT_FUTURE_PRICE: return "preco_futuro";
      case UNIT_OTHER: return "outra";
      default: return "desconhecida";
   }
}
double IFPBpsScale(const IFPUnit unit)
{
   if(unit==UNIT_PERCENT) return 100;
   if(unit==UNIT_DECIMAL) return 10000;
   return 0;
}
bool IFPDeltaBps(const double previous,const double current,const IFPUnit unit,double &result)
{
   double scale=IFPBpsScale(unit);
   if(scale==0 || !MathIsValidNumber(previous) || !MathIsValidNumber(current) ||
      previous==EMPTY_VALUE || current==EMPTY_VALUE) return false;
   result=(current-previous)*scale;
   return MathIsValidNumber(result);
}
#endif

