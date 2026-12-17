#ifndef IFP_CONFIG
#define IFP_CONFIG
#include "IFP_Types.mqh"

input group "Configuração comum"
input bool InpCommonFiles=false;
input string InpAliases=""; // ALIAS=FAMILIA ou ALIAS=DI1F27, separado por ;
input string InpPrefixes="B3.,BMFBOVESPA.,BMF.,B3:,BMF:,#,@";
input string InpSymbols=""; // nomes exatos, separados por vírgula
input string InpConfirmedUnits=""; // SIMBOLO=percentual|decimal|PU|preco_futuro|outra
input string InpUnitEvidence=""; // referência de validação deste feed
input string InpConfirmedFamilyUnits=""; // CORRETORA|SERVIDOR|FAMILIA=RATE_PERCENT
input string InpDI1Calendar=""; // AAAA-MM=AAAA-MM-DD|AAAA-MM-DD (última negociação e vencimento)
input string InpDI1CalendarEvidence=""; // referência do calendário oficial conferido
input int InpImmediateDays=92;
input int InpShortDays=365;
input int InpMediumDays=1095;
input int InpLongDays=2555;
input int InpMinSamples=30;
input double InpMinAggressionPercent=80.0;
input int InpMinBookDepth=2;
input int InpMinBookEvents=10;
input int InpMinBookChanges=3;
input int InpIdleSeconds=60;

string IFPTrim(string value) { StringTrimLeft(value); StringTrimRight(value); return value; }
string IFPUpper(string value) { StringToUpper(value); return value; }

bool IFPExactIn(const string list,const string target)
{
   string fields[];
   int count=StringSplit(list,',',fields);
   for(int i=0;i<count;i++)
      if(IFPTrim(fields[i])==target) return true;
   return false;
}

string IFPMapping(const string list,const string key,const bool case_sensitive=true)
{
   string entries[];
   int count=StringSplit(list,';',entries);
   for(int i=0;i<count;i++)
   {
      int equal=StringFind(entries[i],"=");
      if(equal<=0) continue;
      string name=IFPTrim(StringSubstr(entries[i],0,equal));
      if(name==key || (!case_sensitive && IFPUpper(name)==IFPUpper(key)))
         return IFPTrim(StringSubstr(entries[i],equal+1));
   }
   return "";
}

void IFPGetThresholds(IFPThresholds &settings)
{
   settings.samples=InpMinSamples;
   settings.depth=InpMinBookDepth;
   settings.book_events=InpMinBookEvents;
   settings.book_changes=InpMinBookChanges;
   settings.idle_seconds=InpIdleSeconds;
   settings.aggression_coverage=InpMinAggressionPercent;
}

bool IFPConfigOK()
{
   return InpImmediateDays>0 && InpShortDays>InpImmediateDays &&
          InpMediumDays>InpShortDays && InpLongDays>InpMediumDays && InpLongDays<=36500 &&
          InpMinSamples>=2 && InpMinBookDepth>=1 && InpMinBookEvents>=1 && InpMinBookChanges>=1 &&
          InpIdleSeconds>0 && InpMinAggressionPercent>=0 && InpMinAggressionPercent<=100;
}
#endif

