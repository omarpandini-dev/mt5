#property copyright ""
#property version "1.20"
#property description "Rompimento a favor do candle: positivo compra, negativo venda, doji sem entrada."

#include "RompimentoMinutoExato_Comum.mqh"

input group "Ordens e protecoes"
input double Lotes=1.0;
input double StopPontos=500.0;
input double AlvoPontos=50.0;
input RME_UNIDADE_PONTOS UnidadePontos=RME_PONTOS_PRECO;
input ulong NumeroMagico=2026112201;
input group "Zeragem diaria (horario do servidor)"
input int HoraZeragem=17;
input int MinutoZeragem=0;

string chaveDia="";
datetime inicioExecucao=0;
datetime diaAtual=0;
bool tentativaHoje=false;
bool executouHoje=false;
bool historicoPronto=false;
bool limpezaObrigatoria=false;
bool abortarSetupHoje=false;
datetime ultimoLogCancelamento=0;
datetime proximaTentativaZeragem=0;

datetime RME_Agora()
  {
   // O relogio estimado do servidor avanca no timer mesmo sem tick do ativo.
   const datetime servidor=TimeTradeServer();
   return servidor>0 ? servidor : TimeCurrent();
  }

datetime RME_HorarioZeragem(const datetime dia)
  {
   return RME_InicioDia(dia)+HoraZeragem*3600+MinutoZeragem*60;
  }

bool RME_ZeragemValida()
  {
   return HoraZeragem>=0 && HoraZeragem<=23 && MinutoZeragem>=0 && MinutoZeragem<=59;
  }

bool RME_OrdemPropria()
  {
   return OrderGetString(ORDER_SYMBOL)==_Symbol &&
          (ulong)OrderGetInteger(ORDER_MAGIC)==NumeroMagico;
  }

bool RME_PosicaoPropria()
  {
   return PositionGetString(POSITION_SYMBOL)==_Symbol &&
          (ulong)PositionGetInteger(POSITION_MAGIC)==NumeroMagico;
  }

bool RME_HaPosicaoPropria()
  {
   for(int i=PositionsTotal()-1;i>=0;i--)
      if(PositionGetTicket(i)>0 && RME_PosicaoPropria())
         return true;
   return false;
  }

bool RME_SimboloOcupado()
  {
   // Evita misturar o setup com posicoes manuais ou de outros robos em netting.
   for(int i=PositionsTotal()-1;i>=0;i--)
      if(PositionGetTicket(i)>0 && PositionGetString(POSITION_SYMBOL)==_Symbol)
         return true;
   for(int i=OrdersTotal()-1;i>=0;i--)
      if(OrderGetTicket(i)>0 && OrderGetString(ORDER_SYMBOL)==_Symbol)
         return true;
   return false;
  }

bool RME_CancelarPendentes(const bool todas,const datetime dia)
  {
   bool sucesso=true;
   for(int i=OrdersTotal()-1;i>=0;i--)
     {
      const ulong ticket=OrderGetTicket(i);
      if(ticket==0 || !RME_OrdemPropria())
         continue;
      const ENUM_ORDER_TYPE tipo=(ENUM_ORDER_TYPE)OrderGetInteger(ORDER_TYPE);
      if(tipo==ORDER_TYPE_BUY || tipo==ORDER_TYPE_SELL)
         continue; // Nao cancelar uma solicitacao de fechamento ainda em execucao.
      const datetime criada=(datetime)OrderGetInteger(ORDER_TIME_SETUP);
      if(!todas && RME_InicioDia(criada)==dia)
         continue;
      MqlTradeRequest pedido={};
      MqlTradeResult resultado={};
      pedido.action=TRADE_ACTION_REMOVE;
      pedido.order=ticket;
      pedido.symbol=_Symbol;
      pedido.magic=NumeroMagico;
      if(!OrderSend(pedido,resultado) || resultado.retcode!=TRADE_RETCODE_DONE)
        {
         sucesso=false;
         if(TimeCurrent()-ultimoLogCancelamento>=5)
           {
            PrintFormat("Falha ao cancelar %I64u: %u %s. Nova tentativa no timer/tick.",
                        ticket,resultado.retcode,resultado.comment);
            ultimoLogCancelamento=TimeCurrent();
           }
        }
     }
   return sucesso;
  }

// Retorna false quando o historico nao esta disponivel: nunca liberar entrada nesse caso.
bool RME_Sincronizar(const datetime agora)
  {
   const datetime dia=RME_InicioDia(agora);
   if(dia!=diaAtual)
     {
      diaAtual=dia;
      tentativaHoje=false;
      executouHoje=false;
      abortarSetupHoje=false;
     }
   if(GlobalVariableCheck(chaveDia) && GlobalVariableGet(chaveDia)>=(double)dia)
      tentativaHoje=true;
   historicoPronto=HistorySelect(dia,agora);
   if(historicoPronto)
     {
      for(int i=HistoryOrdersTotal()-1;i>=0;i--)
        {
         const ulong ticket=HistoryOrderGetTicket(i);
         if(ticket==0 || HistoryOrderGetString(ticket,ORDER_SYMBOL)!=_Symbol ||
            (ulong)HistoryOrderGetInteger(ticket,ORDER_MAGIC)!=NumeroMagico)
            continue;
         if((datetime)HistoryOrderGetInteger(ticket,ORDER_TIME_SETUP)>=dia)
            tentativaHoje=true;
         const ENUM_ORDER_STATE estado=(ENUM_ORDER_STATE)HistoryOrderGetInteger(ticket,ORDER_STATE);
         if(estado==ORDER_STATE_FILLED || estado==ORDER_STATE_PARTIAL)
            executouHoje=true;
        }
      for(int i=HistoryDealsTotal()-1;i>=0;i--)
        {
         const ulong ticket=HistoryDealGetTicket(i);
         if(ticket==0 || HistoryDealGetString(ticket,DEAL_SYMBOL)!=_Symbol ||
            (ulong)HistoryDealGetInteger(ticket,DEAL_MAGIC)!=NumeroMagico)
            continue;
         const ENUM_DEAL_TYPE tipo=(ENUM_DEAL_TYPE)HistoryDealGetInteger(ticket,DEAL_TYPE);
         // Inclui OUT: uma saida tambem consome a operacao diaria.
         if(tipo==DEAL_TYPE_BUY || tipo==DEAL_TYPE_SELL)
           {
            executouHoje=true;
            tentativaHoje=true;
           }
        }
     }
   for(int i=OrdersTotal()-1;i>=0;i--)
     {
      if(OrderGetTicket(i)==0 || !RME_OrdemPropria())
         continue;
      if((datetime)OrderGetInteger(ORDER_TIME_SETUP)>=dia)
         tentativaHoje=true;
      if(OrderGetInteger(ORDER_STATE)==ORDER_STATE_PARTIAL ||
         OrderGetDouble(ORDER_VOLUME_CURRENT)<OrderGetDouble(ORDER_VOLUME_INITIAL)-1e-8)
         executouHoje=true;
     }
   if(RME_HaPosicaoPropria())
     {
      // Tambem limpa qualquer pendente caso exista posicao de dia anterior.
      limpezaObrigatoria=true;
     }
   if(executouHoje)
     {
      tentativaHoje=true;
      GlobalVariableSet(chaveDia,(double)dia);
     }
   return historicoPronto;
  }

bool RME_HaFechamentoEmCurso(const long identificador)
  {
   for(int i=OrdersTotal()-1;i>=0;i--)
     {
      if(OrderGetTicket(i)==0 || !RME_OrdemPropria())
         continue;
      const ENUM_ORDER_TYPE tipo=(ENUM_ORDER_TYPE)OrderGetInteger(ORDER_TYPE);
      if((tipo==ORDER_TYPE_BUY || tipo==ORDER_TYPE_SELL) &&
         OrderGetInteger(ORDER_POSITION_ID)==identificador)
         return true;
     }
   return false;
  }

void RME_FecharPosicoesVencidas(const datetime agora)
  {
   if(agora<proximaTentativaZeragem)
      return;
   if(!TerminalInfoInteger(TERMINAL_TRADE_ALLOWED) || !MQLInfoInteger(MQL_TRADE_ALLOWED) ||
      !AccountInfoInteger(ACCOUNT_TRADE_EXPERT))
      return;
   proximaTentativaZeragem=agora+1;
   for(int i=PositionsTotal()-1;i>=0;i--)
     {
      const ulong ticket=PositionGetTicket(i);
      if(ticket==0 || !RME_PosicaoPropria())
         continue;
      const datetime abertura=(datetime)PositionGetInteger(POSITION_TIME);
      if(agora<RME_HorarioZeragem(abertura))
         continue;
      const long identificador=PositionGetInteger(POSITION_IDENTIFIER);
      if(RME_HaFechamentoEmCurso(identificador))
         continue;
      MqlTick tick;
      if(!SymbolInfoTick(_Symbol,tick) || tick.bid<=0 || tick.ask<=0)
         continue;
      const bool comprada=PositionGetInteger(POSITION_TYPE)==POSITION_TYPE_BUY;
      MqlTradeRequest pedido={};
      MqlTradeResult resultado={};
      pedido.action=TRADE_ACTION_DEAL;
      pedido.position=ticket; // Fecha o ticket em netting e hedging.
      pedido.symbol=_Symbol;
      pedido.magic=NumeroMagico;
      pedido.volume=PositionGetDouble(POSITION_VOLUME);
      pedido.type=comprada ? ORDER_TYPE_SELL : ORDER_TYPE_BUY;
      pedido.price=comprada ? tick.bid : tick.ask;
      pedido.deviation=20;
      pedido.comment="RME zeragem diaria";
      const long modos=SymbolInfoInteger(_Symbol,SYMBOL_FILLING_MODE);
      if((modos & SYMBOL_FILLING_FOK)!=0)
         pedido.type_filling=ORDER_FILLING_FOK;
      else if((modos & SYMBOL_FILLING_IOC)!=0)
         pedido.type_filling=ORDER_FILLING_IOC;
      else if(SymbolInfoInteger(_Symbol,SYMBOL_TRADE_EXEMODE)!=SYMBOL_TRADE_EXECUTION_MARKET)
         pedido.type_filling=ORDER_FILLING_RETURN;
      else
        {
         PrintFormat("Zeragem pendente para %I64u: simbolo sem modo de preenchimento valido.",ticket);
         continue;
        }
      ResetLastError();
      const bool enviado=OrderSend(pedido,resultado);
      if(!enviado || (resultado.retcode!=TRADE_RETCODE_DONE &&
                     resultado.retcode!=TRADE_RETCODE_DONE_PARTIAL &&
                     resultado.retcode!=TRADE_RETCODE_PLACED))
         PrintFormat("Falha/resultado incerto na zeragem %I64u: %u %s (erro %d). Nova tentativa automatica.",
                     ticket,resultado.retcode,resultado.comment,GetLastError());
      else
         PrintFormat("Zeragem solicitada %I64u, volume %.8f, retorno %u.",
                     ticket,pedido.volume,resultado.retcode);
      // Evita repetir imediatamente uma solicitacao cujo resultado ainda e incerto.
      if(resultado.retcode==TRADE_RETCODE_TIMEOUT || resultado.retcode==TRADE_RETCODE_CONNECTION ||
         resultado.retcode==TRADE_RETCODE_PLACED || !enviado)
         proximaTentativaZeragem=agora+30;
     }
  }

void RME_ManterPendentes()
  {
   const datetime agora=RME_Agora();
   if(agora<=0)
      return;
   RME_Sincronizar(agora);
   const bool zerar=agora>=RME_HorarioZeragem(agora);
   if(zerar)
     {
      tentativaHoje=true;
      abortarSetupHoje=true;
      if(GlobalVariableGet(chaveDia)<(double)diaAtual)
        {
         GlobalVariableSet(chaveDia,(double)diaAtual);
         GlobalVariablesFlush();
        }
     }
   const bool todas=executouHoje || limpezaObrigatoria || abortarSetupHoje;
   if(RME_CancelarPendentes(todas,RME_InicioDia(agora)) && limpezaObrigatoria)
      limpezaObrigatoria=false;
   // Inclui posicoes vencidas de dias anteriores apos reconexao/reinicio.
   RME_FecharPosicoesVencidas(agora);
  }

bool RME_ReservarDia()
  {
   tentativaHoje=true;
   const double anterior=GlobalVariableGet(chaveDia);
   if(anterior>=(double)diaAtual)
      return false;
   // Compare-and-swap impede duas instancias do mesmo terminal de armarem o dia.
   if(!GlobalVariableSetOnCondition(chaveDia,(double)diaAtual,anterior))
      return false;
   GlobalVariablesFlush(); // Persistir ANTES do primeiro envio, inclusive em timeout.
   return true;
  }

bool RME_Validade(MqlTradeRequest &pedido)
  {
   const long modos=SymbolInfoInteger(_Symbol,SYMBOL_EXPIRATION_MODE);
   if((modos & SYMBOL_EXPIRATION_SPECIFIED)!=0)
     {
      pedido.type_time=ORDER_TIME_SPECIFIED;
      pedido.expiration=RME_HorarioZeragem(diaAtual);
      return true;
     }
   if((modos & SYMBOL_EXPIRATION_DAY)!=0)
     {
      pedido.type_time=ORDER_TIME_DAY;
      return true;
     }
   // Sem fallback GTC: uma pendente nao deve sobreviver ao dia com o EA desligado.
   Print("Dia ignorado: simbolo nao aceita expiracao SPECIFIED nem DAY.");
   return false;
  }

bool RME_PrepararPedido(const bool compra,const double entrada,MqlTradeRequest &pedido)
  {
   const double unidade=UnidadePontos==RME_PONTOS_MT5 ? _Point : 1.0;
   pedido.action=TRADE_ACTION_PENDING;
   pedido.magic=NumeroMagico;
   pedido.symbol=_Symbol;
   pedido.volume=Lotes;
   pedido.type=compra ? ORDER_TYPE_BUY_STOP : ORDER_TYPE_SELL_STOP;
   pedido.price=entrada;
   pedido.sl=RME_Arredondar(entrada+(compra ? -1 : 1)*StopPontos*unidade,!compra);
   pedido.tp=RME_Arredondar(entrada+(compra ? 1 : -1)*AlvoPontos*unidade,compra);
   pedido.type_filling=ORDER_FILLING_RETURN;
   pedido.comment="RME "+TimeToString(diaAtual,TIME_DATE);
   return RME_Validade(pedido);
  }

bool RME_ConferirPedido(const MqlTradeRequest &pedido,const MqlTick &tick)
  {
   const double minimo=(double)SymbolInfoInteger(_Symbol,SYMBOL_TRADE_STOPS_LEVEL)*_Point;
   const double tolerancia=RME_Tick()*1e-6;
   const bool compra=pedido.type==ORDER_TYPE_BUY_STOP;
   const double distancia=compra ? pedido.price-tick.ask : tick.bid-pedido.price;
   if(distancia<=tolerancia || distancia+tolerancia<minimo ||
      MathAbs(pedido.price-pedido.sl)+tolerancia<minimo ||
      MathAbs(pedido.price-pedido.tp)+tolerancia<minimo)
     {
      Print("Dia ignorado: nivel ja ultrapassado ou distancia minima da corretora nao atendida. Niveis nao foram deslocados.");
      return false;
     }
   MqlTradeCheckResult conferido={};
   ResetLastError();
   if(!OrderCheck(pedido,conferido))
     {
      PrintFormat("OrderCheck recusou %s: %u %s (erro %d).",
                  EnumToString(pedido.type),conferido.retcode,conferido.comment,GetLastError());
      return false;
     }
   return true;
  }

bool RME_Enviar(const MqlTradeRequest &pedido)
  {
   MqlTradeResult resultado={};
   ResetLastError();
   if(!OrderSend(pedido,resultado) ||
      (resultado.retcode!=TRADE_RETCODE_DONE && resultado.retcode!=TRADE_RETCODE_PLACED))
     {
      PrintFormat("Falha/resultado incerto em %s: %u %s (erro %d). Sem reenvio hoje.",
                  EnumToString(pedido.type),resultado.retcode,resultado.comment,GetLastError());
      return false;
     }
   PrintFormat("%s ticket %I64u, entrada %.*f SL %.*f TP %.*f.",
               EnumToString(pedido.type),resultado.order,_Digits,pedido.price,
               _Digits,pedido.sl,_Digits,pedido.tp);
   return true;
  }

bool RME_VolumeValido()
  {
   const double minimo=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_MIN);
   const double maximo=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_MAX);
   const double passo=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_STEP);
   return passo>0 && Lotes>=minimo && Lotes<=maximo &&
          MathAbs(Lotes/passo-MathRound(Lotes/passo))<1e-7;
  }

void RME_RecuperarPendente()
  {
   // Uma unica pendente coerente com o candle pode sobreviver a reconexao.
   // Pares da versao anterior e ordens na direcao oposta sao cancelados.
   int pendentes=0;
   bool coerente=false;
   MqlRates referencia;
   const datetime agora=TimeCurrent();
   const datetime fechamento=RME_HorarioCandle(agora)+PeriodSeconds(RME_Periodo());
   if(agora>=fechamento && RME_DiaPermitido(agora) && RME_LerCandle(RME_InicioDia(agora),referencia))
     {
      const int direcao=RME_Direcao(referencia);
      double compra,venda;
      RME_Niveis(referencia,compra,venda);
      for(int i=OrdersTotal()-1;i>=0;i--)
        {
         if(OrderGetTicket(i)==0 || !RME_OrdemPropria())
            continue;
         pendentes++;
         const bool tipoValido=(direcao>0 && OrderGetInteger(ORDER_TYPE)==ORDER_TYPE_BUY_STOP) ||
                               (direcao<0 && OrderGetInteger(ORDER_TYPE)==ORDER_TYPE_SELL_STOP);
         const double entrada=direcao>0 ? compra : venda;
         coerente=tipoValido && (datetime)OrderGetInteger(ORDER_TIME_SETUP)>=fechamento &&
                  MathAbs(OrderGetDouble(ORDER_PRICE_OPEN)-entrada)<RME_Tick()*1e-6;
        }
     }
   else
     {
      // Sem confirmar o candle fechado, nao conservar ordens existentes.
      for(int i=OrdersTotal()-1;i>=0;i--)
         if(OrderGetTicket(i)>0 && RME_OrdemPropria())
            pendentes++;
     }
   if(pendentes>0 && (pendentes!=1 || !coerente))
     {
      abortarSetupHoje=true;
      RME_CancelarPendentes(true,RME_InicioDia(TimeCurrent()));
     }
  }

int OnInit()
  {
   if(!RME_ParametrosValidos() || !RME_ZeragemValida() || !RME_VolumeValido() || StopPontos<=0 ||
      AlvoPontos<=0 || NumeroMagico==0)
     {
      Print("Parametros invalidos: confira horarios do candle/zeragem, periodo intradiario, volume, stop, alvo e magic.");
      return INIT_PARAMETERS_INCORRECT;
     }
   // Hash conserva o nome abaixo dos 63 caracteres permitidos, incluindo servidor.
   uint hash=2166136261;
   const string identidade=AccountInfoString(ACCOUNT_SERVER)+"|"+_Symbol;
   for(int i=0;i<StringLen(identidade);i++)
      hash=(hash^(uint)StringGetCharacter(identidade,i))*16777619;
   chaveDia=StringFormat("RME1.%I64d.%I64u.%u",AccountInfoInteger(ACCOUNT_LOGIN),NumeroMagico,hash);
   if(MQLInfoInteger(MQL_TESTER))
     {
      // Variaveis do testador nao devem carregar reservas de outro passe.
      chaveDia="T."+chaveDia;
      GlobalVariableSet(chaveDia,0);
     }
   else if(!GlobalVariableCheck(chaveDia))
      GlobalVariableSet(chaveDia,0);
   if(!GlobalVariableCheck(chaveDia))
      return INIT_FAILED;
   inicioExecucao=TimeCurrent();
   if(!EventSetTimer(1))
      return INIT_FAILED;
   RME_ManterPendentes();
   RME_RecuperarPendente();
   return INIT_SUCCEEDED;
  }

void OnDeinit(const int reason)
  {
   EventKillTimer();
   // Remove pendentes ao retirar o EA, mudar parametros ou recompilar.
   RME_CancelarPendentes(true,RME_InicioDia(TimeCurrent()));
  }

void OnTimer()
  {
   RME_ManterPendentes();
  }

void OnTick()
  {
   RME_ManterPendentes();
   const datetime agora=TimeCurrent();
   if(!historicoPronto || tentativaHoje || !RME_DiaPermitido(agora) ||
      RME_Agora()>=RME_HorarioZeragem(agora))
      return;
   const datetime abertura=RME_HorarioCandle(agora);
   const int duracao=PeriodSeconds(RME_Periodo());
   const datetime fechamento=abertura+duracao;
   if(agora<fechamento)
      return;
   if(inicioExecucao>fechamento || agora>=fechamento+duracao)
     {
      tentativaHoje=true; // Nao armar sinal antigo ao anexar ou reconectar tarde.
      return;
     }
   if(!TerminalInfoInteger(TERMINAL_TRADE_ALLOWED) || !MQLInfoInteger(MQL_TRADE_ALLOWED) ||
      !AccountInfoInteger(ACCOUNT_TRADE_EXPERT))
      return;
   MqlRates referencia;
   if(!RME_LerCandle(diaAtual,referencia))
      return; // Repetir leitura, sem enviar nada, enquanto a janela ainda estiver aberta.
   const int direcao=RME_Direcao(referencia);
   if(direcao==0)
     {
      RME_ReservarDia();
      Print("Dia ignorado: candle de referencia doji (abertura igual ao fechamento).");
      return;
     }
   const bool comprar=direcao>0;
   double compra,venda;
   RME_Niveis(referencia,compra,venda);
   MqlTick tick;
   if(!SymbolInfoTick(_Symbol,tick) || tick.ask<=0 || tick.bid<=0)
      return;
   if(!RME_ReservarDia())
      return;
   if(RME_SimboloOcupado())
     {
      Print("Dia ignorado: ja existe posicao ou ordem neste simbolo.");
      return;
     }
   // Se houve rompimento na barra seguinte durante uma desconexao, nao perseguir sinal.
   MqlRates atual[1];
   if(CopyRates(_Symbol,RME_Periodo(),0,1,atual)!=1 ||
       atual[0].time!=fechamento || (comprar ? atual[0].high>=compra : atual[0].low<=venda))
     {
      Print("Dia ignorado: candle seguinte ausente ou rompimento ja ocorrido antes do envio.");
      return;
     }
    MqlTradeRequest pedido={};
    if(!RME_PrepararPedido(comprar,comprar ? compra : venda,pedido) ||
       !RME_ConferirPedido(pedido,tick))
      return;
    if(RME_Agora()>=RME_HorarioZeragem(agora))
      {
       RME_ManterPendentes();
       return;
      }
    if(!RME_Enviar(pedido))
       abortarSetupHoje=true; // Inclui limpeza de confirmacao tardia apos timeout.
    RME_ManterPendentes();
  }

void OnTradeTransaction(const MqlTradeTransaction &trans,
                        const MqlTradeRequest &request,const MqlTradeResult &result)
  {
   if(trans.type==TRADE_TRANSACTION_DEAL_ADD && trans.deal>0 && HistoryDealSelect(trans.deal))
     {
      const ENUM_DEAL_TYPE tipo=(ENUM_DEAL_TYPE)HistoryDealGetInteger(trans.deal,DEAL_TYPE);
      if(HistoryDealGetString(trans.deal,DEAL_SYMBOL)==_Symbol &&
         (ulong)HistoryDealGetInteger(trans.deal,DEAL_MAGIC)==NumeroMagico &&
         (tipo==DEAL_TYPE_BUY || tipo==DEAL_TYPE_SELL))
        {
         executouHoje=true;
         tentativaHoje=true;
         limpezaObrigatoria=true;
         GlobalVariableSet(chaveDia,(double)RME_InicioDia(TimeCurrent()));
         GlobalVariablesFlush();
         RME_CancelarPendentes(true,RME_InicioDia(TimeCurrent()));
        }
     }
   // Solicita limpeza tambem em chegada tardia de resposta apos timeout.
   if(trans.type==TRADE_TRANSACTION_ORDER_ADD && trans.order>0 && OrderSelect(trans.order) &&
      RME_OrdemPropria() && (executouHoje || limpezaObrigatoria || abortarSetupHoje ||
                            RME_Agora()>=RME_HorarioZeragem(RME_Agora())))
      RME_CancelarPendentes(true,RME_InicioDia(TimeCurrent()));
  }
