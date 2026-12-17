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
   MqlDateTime date, today;
   bool named=(year>0 && month>0);
   if(expiry>0 && named && TimeToStruct(expiry,date))
      result.comparison=date.year==year && date.mon==month ? "mes_coincide" : "divergente";
   if(now<=0) return;
   if(expiry>0)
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

IFPUnit IFPParseUnit(const string name)
{
   string token=IFPUpper(IFPTrim(name));
   if(token=="PERCENTUAL") return UNIT_PERCENT;
   if(token=="DECIMAL") return UNIT_DECIMAL;
   if(token=="PU") return UNIT_PU;
   if(token=="PRECO_FUTURO") return UNIT_FUTURE_PRICE;
   if(token=="OUTRA") return UNIT_OTHER;
   return UNIT_UNKNOWN;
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

