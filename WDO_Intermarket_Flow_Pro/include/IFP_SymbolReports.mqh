#ifndef IFP_SYMBOL_REPORTS
#define IFP_SYMBOL_REPORTS
#include "IFP_QualityAssessment.mqh"

#define IFP_INVENTORY_HEADER "simbolo;descricao;grupo;familia;tipo_indicado;caminho;bolsa;regra;revisao_manual;indicio_falso_positivo;continuo;personalizado;selecionado_inicial;vencido_identificado;negociacao_desabilitada_reportada;ano_codigo;mes_codigo;prioridade"
#define IFP_METADATA_HEADER "simbolo;propriedade;valor;disponivel;erro;origem"
#define IFP_CURVE_HEADER "simbolo;origem;janela;tipo_indicado;continuo;personalizado;ano_codigo;mes_codigo;vencimento_servidor;comparacao_mes;estado_vencimento;dias_corridos;horizonte;bid_original;ask_original;last_original;bid_disponivel;ask_disponivel;last_disponivel;spread_original;unidade_feed;fonte_unidade;escala_para_delta_bps;confianca_unidade;validacao_manual;spread_bps;negocios_amostra;volume_flag_volume;volume_real_flag_volume;frequencia_atualizacoes_amostra_hz;ultimo_negocio_amostra_msc"

void IFPWriteInventory(IFPRun &run,const int file,const IFPAsset &asset)
{
   string row=IFPCsvField(asset.name);
   IFPField(row,asset.description=="" ? IFP_NA : asset.description);
   IFPField(row,asset.match.group);
   IFPField(row,asset.match.family=="" ? IFP_NA : asset.match.family);
   IFPField(row,asset.kind);
   IFPField(row,asset.path=="" ? IFP_NA : asset.path);
   IFPField(row,asset.exchange=="" ? IFP_NA : asset.exchange);
   IFPField(row,asset.match.rule);
   IFPField(row,IFPBool(asset.match.review));
   IFPField(row,asset.match.hint=="" ? IFP_NA : asset.match.hint);
   IFPField(row,IFPBool(asset.match.continuous));
   IFPField(row,IFPBool(asset.custom));
   IFPField(row,IFPBool(asset.selected));
   IFPField(row,IFPBool(asset.expired));
   IFPField(row,IFPBool(asset.disabled));
   IFPField(row,asset.match.year>0 ? IFPInt(asset.match.year) : IFP_NA);
   IFPField(row,asset.match.month>0 ? IFPInt(asset.match.month) : IFP_NA);
   IFPField(row,IFPInt(IFPRank(asset)));
   run.Row(file,row);
}

void IFPProperty(IFPRun &run,const int file,const string symbol,const string key,const string value,
                 const bool available,const int error,const string origin)
{
   string row=IFPCsvField(symbol);
   IFPField(row,key);
   IFPField(row,available ? value : IFP_NA);
   IFPField(row,IFPBool(available));
   IFPField(row,error!=0 ? IFPInt(error) : IFP_NA);
   IFPField(row,origin);
   run.Row(file,row);
}

void IFPWriteMetadata(IFPRun &run,const int file,const IFPAsset &asset,IFPQuote &quote)
{
   string name=asset.name;
   ENUM_SYMBOL_INFO_STRING strings[]={SYMBOL_DESCRIPTION,SYMBOL_CATEGORY,SYMBOL_PATH,SYMBOL_EXCHANGE,
                                     SYMBOL_CURRENCY_BASE,SYMBOL_CURRENCY_PROFIT,SYMBOL_CURRENCY_MARGIN};
   for(int i=0;i<ArraySize(strings);i++)
   {
      string value="";
      ResetLastError();
      bool ok=SymbolInfoString(name,strings[i],value) && value!="";
      int error=GetLastError();
      IFPProperty(run,file,name,EnumToString(strings[i]),value,ok,error,"SymbolInfoString");
   }
   ENUM_SYMBOL_INFO_INTEGER integers[]={SYMBOL_DIGITS,SYMBOL_START_TIME,SYMBOL_EXPIRATION_TIME,
      SYMBOL_TRADE_MODE,SYMBOL_TRADE_CALC_MODE,SYMBOL_SPREAD,SYMBOL_SPREAD_FLOAT,SYMBOL_TICKS_BOOKDEPTH,
      SYMBOL_TIME,SYMBOL_TIME_MSC,SYMBOL_CUSTOM,SYMBOL_SELECT};
   for(int i=0;i<ArraySize(integers);i++)
   {
      long value=0;
      ResetLastError();
      bool ok=SymbolInfoInteger(name,integers[i],value);
      int error=GetLastError();
      string formatted=IFPInt(value);
      switch(integers[i])
      {
         case SYMBOL_START_TIME:
         case SYMBOL_EXPIRATION_TIME:
         case SYMBOL_TIME: ok=ok && value>0; formatted=IFPDate((datetime)value); break;
         case SYMBOL_TIME_MSC: ok=ok && value>0; break;
         case SYMBOL_TRADE_MODE: formatted=EnumToString((ENUM_SYMBOL_TRADE_MODE)value); break;
         case SYMBOL_TRADE_CALC_MODE: formatted=EnumToString((ENUM_SYMBOL_CALC_MODE)value); break;
         default: break;
      }
      IFPProperty(run,file,name,EnumToString(integers[i]),formatted,ok,error,"SymbolInfoInteger");
   }
   ENUM_SYMBOL_INFO_DOUBLE doubles[]={SYMBOL_POINT,SYMBOL_TRADE_TICK_SIZE,SYMBOL_TRADE_TICK_VALUE,
      SYMBOL_TRADE_CONTRACT_SIZE,SYMBOL_VOLUME_MIN,SYMBOL_VOLUME_MAX,SYMBOL_VOLUME_STEP};
   for(int i=0;i<ArraySize(doubles);i++)
   {
      double value=0;
      ResetLastError();
      bool ok=SymbolInfoDouble(name,doubles[i],value) && MathIsValidNumber(value) && value!=EMPTY_VALUE;
      int error=GetLastError();
      IFPProperty(run,file,name,EnumToString(doubles[i]),IFPNum(value),ok,error,"SymbolInfoDouble");
   }
   IFPGetQuote(name,quote);
   int error=quote.tick_error;
   IFPProperty(run,file,name,"snapshot",IFPBool(quote.available),quote.available,error,"SymbolInfoTick");
   IFPProperty(run,file,name,"bid",IFPNum(quote.tick.bid),quote.available && IFPTickBid(quote.tick),error,"SymbolInfoTick");
   IFPProperty(run,file,name,"ask",IFPNum(quote.tick.ask),quote.available && IFPTickAsk(quote.tick),error,"SymbolInfoTick");
   IFPProperty(run,file,name,"last",IFPNum(quote.tick.last),quote.available && IFPTickLast(quote.tick),error,"SymbolInfoTick");
   IFPProperty(run,file,name,"volume",IFPUlong(quote.tick.volume),quote.available && quote.tick.volume>0,error,"SymbolInfoTick");
   IFPProperty(run,file,name,"volume_real",IFPNum(quote.tick.volume_real),
               quote.available && IFPRealVolume(quote.tick.volume_real),error,"SymbolInfoTick");
   IFPProperty(run,file,name,"sincronizado",IFPBool(quote.synchronized),quote.sync_known,0,"SymbolIsSynchronized");
   IFPProperty(run,file,name,"tipo_indicado",asset.kind,asset.kind!="desconhecido",0,"classificacao");
}

void IFPWriteCurve(IFPRun &run,const int file,const IFPAsset &asset,const IFPQuote &quote,
                   const datetime now,const string origin,const string window,const IFPTickStats &stats,
                   const bool queried,const double duration)
{
   if(asset.match.family!="DI1" && asset.match.hint!="DI1") return;
   IFPMaturity maturity;
   IFPGetMaturity(asset.match.year,asset.match.month,(datetime)asset.expiry,now,maturity);
   // Confirmation is per exact symbol in the current feed, supplied with evidence.
   IFPUnit unit=UNIT_UNKNOWN;
   if(IFPTrim(InpUnitEvidence)!="") unit=IFPParseUnit(IFPMapping(InpConfirmedUnits,asset.name));
   bool confirmed=unit!=UNIT_UNKNOWN;
   double delta=0;
   bool bid=quote.available && IFPTickBid(quote.tick);
   bool ask=quote.available && IFPTickAsk(quote.tick);
   bool last=quote.available && IFPTickLast(quote.tick);
   bool bps=bid && ask && IFPDeltaBps(quote.tick.bid,quote.tick.ask,unit,delta);
   string row=IFPCsvField(asset.name);
   IFPField(row,origin);
   IFPField(row,window);
   IFPField(row,asset.kind);
   IFPField(row,IFPBool(asset.match.continuous));
   IFPField(row,IFPBool(asset.custom));
   IFPField(row,asset.match.year>0 ? IFPInt(asset.match.year) : IFP_NA);
   IFPField(row,asset.match.month>0 ? IFPInt(asset.match.month) : IFP_NA);
   IFPField(row,asset.expiry_known ? IFPDate((datetime)asset.expiry) : IFP_NA);
   IFPField(row,maturity.comparison);
   IFPField(row,maturity.state);
   IFPField(row,maturity.days_known ? IFPInt(maturity.days) : IFP_NA);
   IFPField(row,maturity.horizon);
   IFPField(row,quote.available ? IFPNum(quote.tick.bid) : IFP_NA);
   IFPField(row,quote.available ? IFPNum(quote.tick.ask) : IFP_NA);
   IFPField(row,quote.available ? IFPNum(quote.tick.last) : IFP_NA);
   IFPField(row,quote.available ? IFPBool(bid) : IFP_NA);
   IFPField(row,quote.available ? IFPBool(ask) : IFP_NA);
   IFPField(row,quote.available ? IFPBool(last) : IFP_NA);
   IFPField(row,bid && ask ? IFPNum(quote.tick.ask-quote.tick.bid) : IFP_NA);
   IFPField(row,IFPUnitName(unit));
   IFPField(row,confirmed ? InpUnitEvidence : IFP_NA);
   IFPField(row,IFPBpsScale(unit)>0 ? IFPNum(IFPBpsScale(unit)) : IFP_NA);
   IFPField(row,confirmed ? "confirmacao_declarada" : "indeterminada");
   IFPField(row,IFPBool(!confirmed || asset.match.review || maturity.comparison=="divergente"));
   IFPField(row,bps ? IFPNum(delta) : IFP_NA);
   IFPField(row,queried ? IFPInt(stats.trades) : IFP_NA);
   IFPField(row,queried && stats.trade_volume_records>0 ? IFPNum(stats.trade_volume) : IFP_NA);
   IFPField(row,queried && stats.trade_real_records>0 ? IFPNum(stats.trade_real_volume) : IFP_NA);
   IFPField(row,queried && duration>0 ? IFPNum(stats.records/duration) : IFP_NA);
   IFPField(row,queried && stats.last_trade_msc>0 ? IFPInt(stats.last_trade_msc) : IFP_NA);
   run.Row(file,row);
   if(maturity.comparison=="divergente" && origin=="inventario")
      run.log.Error("vencimento_DI1",asset.name,0,"Mês no código diverge do vencimento informado pelo servidor.");
}
#endif

