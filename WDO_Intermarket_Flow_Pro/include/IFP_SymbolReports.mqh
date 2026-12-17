#ifndef IFP_SYMBOL_REPORTS
#define IFP_SYMBOL_REPORTS
#include "IFP_QualityAssessment.mqh"

#define IFP_INVENTORY_HEADER "simbolo;descricao;grupo;familia;tipo_indicado;caminho;bolsa;regra;revisao_manual;indicio_falso_positivo;continuo;personalizado;selecionado_inicial;vencido_identificado;negociacao_desabilitada_reportada;ano_codigo;mes_codigo;prioridade;classificacao_identidade;evidencia_identidade;modo_calculo"
#define IFP_METADATA_HEADER "simbolo;propriedade;valor;disponivel;erro;origem"
#define IFP_CURVE_HEADER "simbolo;origem;janela;tipo_indicado;continuo;personalizado;ano_codigo;mes_codigo;vencimento_servidor;comparacao_mes;estado_vencimento;dias_corridos;horizonte;bid_original;ask_original;last_original;bid_disponivel;ask_disponivel;last_disponivel;spread_original;unidade_feed;fonte_unidade;escala_para_delta_bps;confianca_unidade;validacao_manual;spread_bps;negocios_amostra;volume_flag_volume;volume_real_flag_volume;frequencia_atualizacoes_amostra_hz;ultimo_negocio_amostra_msc;vencimento_codigo;expiration_time_servidor;expiration_time_servidor_raw;ultimo_dia_negociacao_estimado;ultimo_dia_negociacao_calendario;vencimento_financeiro;fonte_vencimento;confianca_vencimento;status_validacao_vencimento;unidade_provavel;fonte_unidade_provavel;unidade_confirmada;configuracao_manual_validada;origem_configuracao_unidade"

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
   IFPField(row,asset.identity);
   IFPField(row,asset.identity_evidence);
   IFPField(row,asset.calculation_known ? EnumToString((ENUM_SYMBOL_CALC_MODE)asset.calculation) : IFP_NA);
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

IFPUnit IFPAssetConfirmedUnit(IFPRun &run,const IFPAsset &asset,string &configuration)
{
   string family=asset.identity=="confirmado" ? asset.match.family : "";
   return IFPConfirmedUnit(asset.name,family,run.Broker(),run.Server(),InpConfirmedUnits,InpConfirmedFamilyUnits,
                           InpUnitEvidence,configuration);
}

void IFPWriteMetadata(IFPRun &run,const int file,const IFPAsset &asset,IFPQuote &quote)
{
   string name=asset.name;
   IFPGetQuote(name,quote);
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
      ENUM_SYMBOL_INFO_INTEGER property=integers[i];
      string key=EnumToString(property);
      if(property==SYMBOL_EXPIRATION_TIME)
      {
         IFPProperty(run,file,name,key,asset.expiry_known ? IFPDate((datetime)asset.expiry) : IFP_NA,
                     asset.expiry_known,asset.expiry_error,"SymbolInfoInteger");
         IFPProperty(run,file,name,"SYMBOL_EXPIRATION_TIME_RAW",IFPInt(asset.expiry),asset.expiry_read,
                     asset.expiry_error,"SymbolInfoInteger");
         continue;
      }
      if(quote.selected_known && !quote.selected &&
         (property==SYMBOL_SPREAD || property==SYMBOL_TIME || property==SYMBOL_TIME_MSC))
      {
         IFPProperty(run,file,name,key,IFP_NA,false,0,"nao_consultado_simbolo_nao_selecionado");
         continue;
      }
      long value=0;
      ResetLastError();
      bool ok=SymbolInfoInteger(name,integers[i],value);
      int error=GetLastError();
      string formatted=IFPInt(value);
      switch(integers[i])
      {
         case SYMBOL_START_TIME: ok=ok && IFPValidContractDate(value); formatted=ok ? IFPDate((datetime)value) : IFP_NA; break;
         case SYMBOL_TIME: formatted=IFPDate((datetime)value); ok=ok && formatted!=IFP_NA; break;
         case SYMBOL_TIME_MSC: ok=ok && value>0; break;
         case SYMBOL_TRADE_MODE: formatted=EnumToString((ENUM_SYMBOL_TRADE_MODE)value); break;
         case SYMBOL_TRADE_CALC_MODE: formatted=EnumToString((ENUM_SYMBOL_CALC_MODE)value); break;
         default: break;
      }
      IFPProperty(run,file,name,key,formatted,ok,error,"SymbolInfoInteger");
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
   int error=quote.tick_error;
   string origin=quote.selected_known && !quote.selected ? "nao_consultado_simbolo_nao_selecionado" : "SymbolInfoTick";
   IFPProperty(run,file,name,"snapshot",IFPBool(quote.available),quote.available,error,origin);
   IFPProperty(run,file,name,"bid",IFPNum(quote.tick.bid),quote.available && IFPTickBid(quote.tick),0,origin);
   IFPProperty(run,file,name,"ask",IFPNum(quote.tick.ask),quote.available && IFPTickAsk(quote.tick),0,origin);
   IFPProperty(run,file,name,"last",IFPNum(quote.tick.last),quote.available && IFPTickLast(quote.tick),0,origin);
   IFPProperty(run,file,name,"volume",IFPUlong(quote.tick.volume),quote.available && quote.tick.volume>0,0,origin);
   IFPProperty(run,file,name,"volume_real",IFPNum(quote.tick.volume_real),
               quote.available && IFPRealVolume(quote.tick.volume_real),0,origin);
   IFPProperty(run,file,name,"sincronizado",IFPBool(quote.synchronized),quote.sync_known,0,"SymbolIsSynchronized");
   IFPProperty(run,file,name,"estado_snapshot",IFPQuoteStatus(quote),true,0,"diagnostico");
   IFPProperty(run,file,name,"tipo_indicado",asset.kind,asset.kind!="desconhecido",0,"classificacao");
   string configuration;
   IFPUnit unit=IFPAssetConfirmedUnit(run,asset,configuration);
   IFPProperty(run,file,name,"unidade_confirmada",IFPUnitCode(unit),unit!=UNIT_UNKNOWN,0,configuration);
   IFPProperty(run,file,name,"fonte_unidade_confirmada",InpUnitEvidence,unit!=UNIT_UNKNOWN,0,configuration);
   double scale=IFPBpsScale(unit);
   IFPProperty(run,file,name,"escala_unidade_para_bps",IFPNum(scale),scale>0,0,configuration);
}

void IFPWriteCurve(IFPRun &run,const int file,const IFPAsset &asset,const IFPQuote &quote,
                   const datetime now,const string origin,const string window,const IFPTickStats &stats,
                   const bool queried,const double duration)
{
   if(!IFPCurveEligible(asset)) return;
   IFPMaturity maturity;
   IFPGetDI1Maturity(asset.match.year,asset.match.month,asset.expiry_read,asset.expiry,now,
                     InpDI1Calendar,InpDI1CalendarEvidence,maturity);
   string configuration;
   IFPUnit unit=IFPAssetConfirmedUnit(run,asset,configuration);
   bool confirmed=unit!=UNIT_UNKNOWN;
   double delta=0;
   bool bid=quote.available && IFPTickBid(quote.tick);
   bool ask=quote.available && IFPTickAsk(quote.tick);
   bool last=quote.available && IFPTickLast(quote.tick);
   long digits=0;
   double tick_size=0;
   IFPUnit probable=UNIT_UNKNOWN;
   if(last && SymbolInfoInteger(asset.name,SYMBOL_DIGITS,digits) &&
      SymbolInfoDouble(asset.name,SYMBOL_TRADE_TICK_SIZE,tick_size))
      probable=IFPProbableUnit(asset.match.family,true,digits,tick_size,quote.tick.last);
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
   IFPField(row,confirmed ? "confirmacao_declarada" : (probable!=UNIT_UNKNOWN ? "provavel" : "indeterminada"));
   IFPField(row,IFPBool(!confirmed || maturity.financial_date==0 || maturity.validation=="servidor_diverge_calendario"));
   IFPField(row,bps ? IFPNum(delta) : IFP_NA);
   IFPField(row,queried ? IFPInt(stats.trades) : IFP_NA);
   IFPField(row,queried && stats.trade_volume_records>0 ? IFPNum(stats.trade_volume) : IFP_NA);
   IFPField(row,queried && stats.trade_real_records>0 ? IFPNum(stats.trade_real_volume) : IFP_NA);
   IFPField(row,queried && duration>0 ? IFPNum(stats.records/duration) : IFP_NA);
   IFPField(row,queried && stats.last_trade_msc>0 ? IFPInt(stats.last_trade_msc) : IFP_NA);
   IFPField(row,StringFormat("%04d-%02d",asset.match.year,asset.match.month));
   IFPField(row,asset.expiry_known ? IFPDate((datetime)asset.expiry) : IFP_NA);
   IFPField(row,asset.expiry_read ? IFPInt(asset.expiry) : IFP_NA);
   IFPField(row,IFPDateOnly(maturity.last_trading_day));
   IFPField(row,IFPDateOnly(maturity.last_trading_calendar));
   IFPField(row,IFPDateOnly(maturity.financial_date));
   IFPField(row,maturity.source);
   IFPField(row,maturity.confidence);
   IFPField(row,maturity.validation);
   IFPField(row,IFPUnitCode(probable));
   IFPField(row,probable!=UNIT_UNKNOWN ? "especificacao_B3_e_snapshot_MT5" : IFP_NA);
   IFPField(row,IFPUnitCode(unit));
   IFPField(row,IFPBool(confirmed));
   IFPField(row,configuration);
   run.Row(file,row);
   if(origin=="inventario" && (maturity.validation=="servidor_diverge_calendario" ||
      maturity.validation=="servidor_diverge_mes_codigo" || maturity.validation=="calendario_configurado_invalido" ||
      maturity.validation=="data_servidor_invalida"))
      run.log.Error("vencimento_DI1",asset.name,0,maturity.validation);
}
#endif

