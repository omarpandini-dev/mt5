#ifndef IFP_DISCOVERY
#define IFP_DISCOVERY
#include "IFP_InterestRateUtils.mqh"
#include "IFP_Logger.mqh"

string IFPFamilyGroup(const string family)
{
   if(IFPExactIn("WDO,DOL,USDBRL,BRLUSD",family)) return "cambio_br";
   if(IFPExactIn("DI1,DDI,FRC,OC1,DAP,DIA",family)) return "juros_br";
   if(IFPExactIn("WIN,IND,IBOV",family)) return "indices_br";
   if(IFPExactIn("DXY,US02Y,US10Y,EURUSD,USDJPY,VIX,SP500,NASDAQ,TREASURY",family)) return "internacional";
   return "desconhecido";
}

string IFPBuiltinAlias(const string token)
{
   if(IFPExactIn("DXY,USDX,DOLLARINDEX",token)) return "DXY";
   if(IFPExactIn("US02Y,US2Y,UST2Y",token)) return "US02Y";
   if(IFPExactIn("US10Y,UST10Y",token)) return "US10Y";
   if(IFPExactIn("ZN,ZB,ZF,ZT,TNOTE,TNOTE10",token)) return "TREASURY";
   if(IFPExactIn("IBOV,IBOVESPA,BOVESPA",token)) return "IBOV";
   if(IFPExactIn("SP500,US500,SPX,S&P500",token)) return "SP500";
   if(IFPExactIn("NASDAQ,NAS100,US100,NDX,USTEC,NASDAQ100",token)) return "NASDAQ";
   return IFPFamilyGroup(token)!="desconhecido" ? token : "";
}

void IFPClassify(const string original,const string aliases,const string prefixes,IFPMatch &match)
{
   match.family="";
   match.group="desconhecido";
   match.rule="sem_correspondencia";
   match.hint="";
   match.review=false;
   match.continuous=false;
   match.year=0;
   match.month=0;

   string name=IFPUpper(original);
   string token=name;
   string prefix_list[];
   int count=StringSplit(prefixes,',',prefix_list);
   int longest=0;
   for(int i=0;i<count;i++)
   {
      string prefix=IFPUpper(IFPTrim(prefix_list[i]));
      if(StringLen(prefix)>longest && StringFind(name,prefix)==0)
         longest=StringLen(prefix);
   }
   if(longest>0) token=StringSubstr(name,longest);
   bool decorated=longest>0;
   for(int i=0;i<StringLen(token);i++)
   {
      string part=StringSubstr(token,i,1);
      if(StringFind("#$@._-/ :",part)<0) continue;
      match.continuous=part=="#" || part=="$" || part=="@" ||
                       IFPExactIn("CONT,CONTINUO,FUT",StringSubstr(token,i+1));
      token=StringSubstr(token,0,i);
      decorated=true;
      break;
   }
   string family=IFPUpper(IFPMapping(aliases,original));
   if(family!="")
   {
      match.rule="alias_configurado";
      if(IFPFamilyGroup(family)=="desconhecido")
      {
         match.review=true;
         match.rule="alias_invalido";
         match.hint=family;
         return;
      }
      IFPContractCode(token,family,match.year,match.month);
   }
   else
   {
      string roots[]={"DI1","WDO","DOL","WIN","IND","DDI","FRC","OC1","DAP","DIA","ZN","ZB","ZF","ZT"};
      for(int i=0;i<ArraySize(roots);i++)
      {
         if(IFPContractCode(token,roots[i],match.year,match.month))
         {
            family=IFPBuiltinAlias(roots[i]);
            match.rule="codigo_vencimento";
            break;
         }
         if(token==roots[i]+"FUT" || token==roots[i]+"CONT")
         {
            family=IFPBuiltinAlias(roots[i]);
            match.continuous=true;
            match.rule="continuo";
            break;
         }
      }
      if(family=="")
      {
         family=IFPBuiltinAlias(token);
         if(family!="") match.rule=match.continuous ? "continuo" : "alias_nativo";
      }
   }
   if(family=="")
   {
      string hints[]={"DI1","WDO","DOL","USDBRL","BRLUSD","DDI","FRC","OC1","WIN","IND","IBOV","DXY","USDX","US02Y","US2Y","US10Y","EURUSD","USDJPY","VIX","SP500","US500","NASDAQ"};
      for(int i=0;i<ArraySize(hints);i++)
      {
         if(StringFind(name,hints[i])<0) continue;
         match.hint=hints[i];
         match.review=true;
         match.rule="possivel_falso_positivo";
         break;
      }
      return;
   }
   match.family=family;
   match.group=IFPFamilyGroup(family);
   match.review=decorated || match.continuous || match.rule=="alias_configurado" ||
                family=="US02Y" || family=="US10Y" || family=="DXY" ||
                family=="NASDAQ" || family=="SP500" || family=="VIX";
}

string IFPInstrument(const long calculation,const bool calc_known,const bool custom,
                     const string descriptor,const string family)
{
   string label=IFPUpper(descriptor);
   if(custom)
      return StringFind(label,"SINT")>=0 || StringFind(label,"SYNTH")>=0 ?
             "personalizado_sintetico_indicado" : "personalizado";
   if(calc_known)
   {
      switch((ENUM_SYMBOL_CALC_MODE)calculation)
      {
         case SYMBOL_CALC_MODE_FUTURES:
         case SYMBOL_CALC_MODE_EXCH_FUTURES:
         case SYMBOL_CALC_MODE_EXCH_FUTURES_FORTS: return family=="TREASURY" ? "futuro_treasury" : "futuro";
         case SYMBOL_CALC_MODE_CFD:
         case SYMBOL_CALC_MODE_CFDINDEX:
         case SYMBOL_CALC_MODE_CFDLEVERAGE: return "CFD";
         default: break;
      }
   }
   if(StringFind(label,"ETF")>=0) return "ETF_indicado";
   if(StringFind(label,"SYNTH")>=0 || StringFind(label,"SINTET")>=0) return "sintetico_indicado";
   if((family=="US02Y" || family=="US10Y") &&
      (StringFind(label,"YIELD")>=0 || StringFind(label,"RENDIMENTO")>=0)) return "taxa_indicada";
   if(StringFind(label,"INDEX")>=0 || StringFind(label,"INDICE")>=0 || StringFind(label,"ÍNDICE")>=0)
      return "indice_indicado";
   if(calc_known)
   {
      if(calculation==SYMBOL_CALC_MODE_FOREX || calculation==SYMBOL_CALC_MODE_FOREX_NO_LEVERAGE)
         return "forex";
      if(calculation==SYMBOL_CALC_MODE_EXCH_STOCKS) return "acao_ou_fundo";
      if(calculation==SYMBOL_CALC_MODE_EXCH_BONDS) return "titulo";
   }
   return "desconhecido";
}

int IFPDiscover(IFPAsset &assets[],const datetime now,IFPLogger &log)
{
   int total=SymbolsTotal(false);
   if(total<=0) log.Error("descoberta","",0,"Catálogo vazio. Verifique a conexão e o servidor.");
   int used=0;
   for(int i=0;i<total && !IsStopped();i++)
   {
      ResetLastError();
      string name=SymbolName(i,false);
      if(name=="")
      {
         log.Error("SymbolName","",GetLastError(),"Índice "+IFPInt(i));
         continue;
      }
      IFPMatch match;
      IFPClassify(name,InpAliases,InpPrefixes,match);
      bool requested=IFPExactIn(InpSymbols,name);
      if(match.family=="" && !match.review && !requested) continue;
      if(ArrayResize(assets,used+1,128)!=used+1)
      {
         log.Error("descoberta",name,GetLastError(),"Falha ao ampliar inventário.");
         break;
      }
      assets[used].name=name;
      assets[used].match=match;
      if(requested && match.family=="") assets[used].match.review=true;
      assets[used].description=SymbolInfoString(name,SYMBOL_DESCRIPTION);
      assets[used].path=SymbolInfoString(name,SYMBOL_PATH);
      assets[used].exchange=SymbolInfoString(name,SYMBOL_EXCHANGE);
      long custom=0, selected=0, calculation=0, expiry=0, trade_mode=0;
      SymbolInfoInteger(name,SYMBOL_CUSTOM,custom);
      SymbolInfoInteger(name,SYMBOL_SELECT,selected);
      bool calculated=SymbolInfoInteger(name,SYMBOL_TRADE_CALC_MODE,calculation);
      bool expiry_known=SymbolInfoInteger(name,SYMBOL_EXPIRATION_TIME,expiry) && expiry>0;
      IFPMaturity maturity;
      IFPGetMaturity(match.year,match.month,(datetime)expiry,now,maturity);
      assets[used].expired=maturity.state=="vencido" || maturity.state=="vencido_mes_nome";
      assets[used].disabled=SymbolInfoInteger(name,SYMBOL_TRADE_MODE,trade_mode) &&
                            trade_mode==SYMBOL_TRADE_MODE_DISABLED;
      assets[used].custom=custom!=0;
      assets[used].selected=selected!=0;
      assets[used].expiry_known=expiry_known;
      assets[used].expiry=expiry;
      assets[used].kind=IFPInstrument(calculation,calculated,custom!=0,
                                      assets[used].description+" "+assets[used].path,match.family);
      if((match.family=="US02Y" || match.family=="US10Y") && assets[used].kind!="taxa_indicada")
         assets[used].match.review=true;
      used++;
   }
   if(IFPTrim(InpSymbols)!="")
   {
      string symbols[];
      int count=StringSplit(InpSymbols,',',symbols);
      for(int i=0;i<count;i++)
      {
         string name=IFPTrim(symbols[i]);
         if(name=="") continue;
         bool found=false;
         for(int j=0;j<used;j++)
            if(assets[j].name==name) { found=true; break; }
         if(!found) log.Error("descoberta",name,0,"Símbolo solicitado ausente no catálogo.");
      }
   }
   return total;
}

int IFPRank(const IFPAsset &asset)
{
   if(asset.expired || asset.disabled || asset.match.family=="" || asset.custom ||
      asset.match.continuous || asset.match.review) return 0;
   if(asset.match.year>0 && asset.expiry_known && asset.kind=="futuro") return 3;
   if(asset.match.year>0 && asset.kind=="futuro") return 2;
   return 1;
}

void IFPChoose(const IFPAsset &assets[],const int limit,int &chosen[])
{
   ArrayResize(chosen,0);
   if(IFPTrim(InpSymbols)!="")
   {
      string requested[];
      int n=StringSplit(InpSymbols,',',requested);
      for(int j=0;j<n && ArraySize(chosen)<limit;j++)
      {
         string name=IFPTrim(requested[j]);
         for(int i=0;i<ArraySize(assets);i++)
         {
            if(name!=assets[i].name) continue;
            bool duplicate=false;
            int size=ArraySize(chosen);
            for(int k=0;k<size;k++)
               if(chosen[k]==i) { duplicate=true; break; }
            if(!duplicate && ArrayResize(chosen,size+1)==size+1) chosen[size]=i;
            break;
         }
      }
      return;
   }
   // Uma referência por família na primeira passagem, seguida pelos demais contratos.
   string families[]={"WDO","DI1","DOL","WIN","USDBRL","DDI","FRC","OC1","IND","IBOV",
                      "BRLUSD","DAP","DIA","EURUSD","USDJPY","TREASURY","DXY","US02Y","US10Y",
                      "VIX","SP500","NASDAQ"};
   bool taken[];
   if(ArrayResize(taken,ArraySize(assets))!=ArraySize(assets)) return;
   for(int i=0;i<ArraySize(taken);i++) taken[i]=false;
   for(int pass=0;pass<limit && ArraySize(chosen)<limit;pass++)
   {
      int before=ArraySize(chosen);
      for(int f=0;f<ArraySize(families) && ArraySize(chosen)<limit;f++)
      {
         int best=-1, rank=0;
         for(int i=0;i<ArraySize(assets);i++)
         {
            if(taken[i] || assets[i].match.family!=families[f]) continue;
            int value=IFPRank(assets[i]);
            if(value==0 || value<rank) continue;
            if(best<0 || value>rank || (assets[i].expiry>0 && assets[i].expiry<assets[best].expiry))
            {
               best=i;
               rank=value;
            }
         }
         if(best<0) continue;
         int size=ArraySize(chosen);
         if(ArrayResize(chosen,size+1)!=size+1) return;
         chosen[size]=best;
         taken[best]=true;
      }
      if(before==ArraySize(chosen)) break;
   }
}

bool IFPSelect(const string name,bool &owned,IFPLogger &log)
{
   owned=false;
   long selected=0;
   if(SymbolInfoInteger(name,SYMBOL_SELECT,selected) && selected!=0) return true;
   ResetLastError();
   if(SymbolSelect(name,true))
   {
      owned=true;
      return true;
   }
   log.Error("SymbolSelect",name,GetLastError(),"Falha ao selecionar.");
   return false;
}

void IFPUnselect(const string name,bool &owned,IFPLogger &log)
{
   if(!owned) return;
   ResetLastError();
   if(!SymbolSelect(name,false))
      log.Error("SymbolSelect",name,GetLastError(),"Seleção mantida pelo terminal.");
   owned=false;
}

void IFPGetQuote(const string name,IFPQuote &quote)
{
   ZeroMemory(quote.tick);
   ResetLastError();
   quote.available=SymbolInfoTick(name,quote.tick) && (quote.tick.time>0 || quote.tick.time_msc>0);
   quote.tick_error=GetLastError();
   long selected=0;
   quote.sync_known=SymbolInfoInteger(name,SYMBOL_SELECT,selected) && selected!=0;
   quote.synchronized=quote.sync_known && SymbolIsSynchronized(name);
}
#endif

