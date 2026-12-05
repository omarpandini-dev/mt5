// Gap de abertura: compra no gap de baixa, venda no gap de alta.
#property strict
#property version "1.00"
#include <Trade/Trade.mqh>

input double Lotes                    = 1.0;
input double GapMinimoPontos           = 500.0; // Diferenca direta entre precos do indice
input bool   idAMercado                = true;  // false: rompimento do primeiro candle
input bool   NegociarSegunda           = true;
input bool   NegociarTerca             = true;
input bool   NegociarQuarta            = true;
input bool   NegociarQuinta            = true;
input bool   NegociarSexta             = true;
input bool   AlvoFechamentoAnterior    = true;
input double AlvoPontos                = 500.0; // Usado quando AlvoFechamentoAnterior=false
input double StopPontos                = 500.0; // Obrigatorio, sempre maior que zero
input ulong  NumeroMagico              = 2026111201;
input ulong  DesvioExecucao            = 20;    // Pontos da cotacao MT5, nao do indice

CTrade trade;
datetime diaAtual=0;
bool diaFinalizado=false;
bool historicoConferido=false;
int direcao=0;
double fechamentoAnterior=0;
string chaveDia="";

double AjustarPreco(const double preco,const bool paraCima)
  {
   const double passo=SymbolInfoDouble(_Symbol,SYMBOL_TRADE_TICK_SIZE);
   return NormalizeDouble((paraCima ? MathCeil(preco/passo-1e-9)
                                    : MathFloor(preco/passo+1e-9))*passo,_Digits);
  }

bool VolumeValido()
  {
   const double passo=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_STEP);
   return MathIsValidNumber(Lotes) && passo>0 &&
          Lotes>=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_MIN) &&
          Lotes<=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_MAX) &&
          MathAbs(Lotes/passo-MathRound(Lotes/passo))<1e-7;
  }

bool DiaPermitido(const datetime dia)
  {
   MqlDateTime data;
   if(!TimeToStruct(dia,data))
      return false;
   switch(data.day_of_week)
     {
      case 1: return NegociarSegunda;
      case 2: return NegociarTerca;
      case 3: return NegociarQuarta;
      case 4: return NegociarQuinta;
      case 5: return NegociarSexta;
     }
   return false;
  }

bool ExisteExposicaoNoSimbolo()
  {
   for(int i=PositionsTotal()-1;i>=0;i--)
      if(PositionGetTicket(i)>0 && PositionGetString(POSITION_SYMBOL)==_Symbol)
         return true;
   for(int i=OrdersTotal()-1;i>=0;i--)
      if(OrderGetTicket(i)>0 && OrderGetString(ORDER_SYMBOL)==_Symbol)
         return true;
   return false;
  }

// Sem SL efetivo, tenta encerrar; nao permite manter posicao desprotegida.
void ConferirStops()
  {
   for(int i=PositionsTotal()-1;i>=0;i--)
     {
      const ulong ticket=PositionGetTicket(i);
      if(ticket==0 || PositionGetString(POSITION_SYMBOL)!=_Symbol ||
         (ulong)PositionGetInteger(POSITION_MAGIC)!=NumeroMagico ||
         PositionGetDouble(POSITION_SL)>0)
         continue;
      trade.SetTypeFillingBySymbol(_Symbol);
      trade.PositionClose(ticket,DesvioExecucao);
      PrintFormat("SEGURANCA: posicao %I64u sem SL. Fechamento: %u %s",
                  ticket,trade.ResultRetcode(),trade.ResultRetcodeDescription());
     }
  }

bool ConferirHistorico(const datetime agora)
  {
   if(!HistorySelect(diaAtual,agora))
      return false; // Nao operar sem conseguir verificar entradas anteriores.
   for(int i=HistoryOrdersTotal()-1;i>=0;i--)
     {
      const ulong ticket=HistoryOrderGetTicket(i);
      if(ticket==0 || HistoryOrderGetString(ticket,ORDER_SYMBOL)!=_Symbol ||
         (ulong)HistoryOrderGetInteger(ticket,ORDER_MAGIC)!=NumeroMagico)
         continue;
      const ENUM_ORDER_TYPE tipo=(ENUM_ORDER_TYPE)HistoryOrderGetInteger(ticket,ORDER_TYPE);
      const ENUM_ORDER_STATE estado=(ENUM_ORDER_STATE)HistoryOrderGetInteger(ticket,ORDER_STATE);
      if((tipo==ORDER_TYPE_BUY || tipo==ORDER_TYPE_SELL) &&
         (estado==ORDER_STATE_FILLED || estado==ORDER_STATE_PARTIAL))
        {
         diaFinalizado=true;
         break;
        }
     }
   historicoConferido=true;
   return true;
  }

bool CarregarDia(const datetime agora)
  {
   MqlRates dias[];
   if(CopyRates(_Symbol,PERIOD_D1,0,2,dias)!=2)
      return false;
   // CopyRates armazena o mais antigo primeiro.
   if(dias[1].time>agora || agora>=dias[1].time+86400 ||
      dias[0].close<=0 || dias[1].open<=0)
      return false;
   if(diaAtual!=dias[1].time)
     {
      diaAtual=dias[1].time;
      diaFinalizado=false;
      historicoConferido=false;
      fechamentoAnterior=dias[0].close;
      const double gap=dias[1].open-fechamentoAnterior;
      direcao=(gap<=-GapMinimoPontos ? 1 : (gap>=GapMinimoPontos ? -1 : 0));
      PrintFormat("Dia %s: abertura %.2f, fechamento anterior %.2f, gap %.2f, direcao %d",
                  TimeToString(diaAtual,TIME_DATE),dias[1].open,fechamentoAnterior,gap,direcao);
     }
   if(GlobalVariableGet(chaveDia)==(double)diaAtual)
      diaFinalizado=true;
   return historicoConferido || ConferirHistorico(agora);
  }

bool PrimeiroCandle(MqlRates &primeiro,const datetime agora)
  {
   MqlRates barras[];
   // Intervalo por datas: retorna somente barras que comecaram neste D1.
   if(CopyRates(_Symbol,_Period,diaAtual,agora,barras)<1)
      return false;
   primeiro=barras[0];
   return primeiro.time>=diaAtual;
  }

bool NiveisValidos(const bool compra,const MqlTick &tick,const double sl,const double tp)
  {
   const double distancia=(double)SymbolInfoInteger(_Symbol,SYMBOL_TRADE_STOPS_LEVEL)*_Point;
   if(sl<=0 || tp<=0)
      return false;
   if(compra)
      return sl<tick.bid && tp>tick.ask &&
             tick.bid-sl>=distancia && tp-tick.bid>=distancia;
   return sl>tick.ask && tp<tick.bid &&
          sl-tick.ask>=distancia && tick.ask-tp>=distancia;
  }

void Entrar(const MqlTick &tick)
  {
   const bool compra=(direcao==1);
   const double entrada=compra ? tick.ask : tick.bid;
   const double sl=AjustarPreco(entrada+(compra ? -StopPontos : StopPontos),!compra);
   const double tp=AjustarPreco(AlvoFechamentoAnterior ? fechamentoAnterior :
                              entrada+(compra ? AlvoPontos : -AlvoPontos),compra);
   // Se o gap ja fechou ou os niveis sao invalidos, descarta o setup do dia.
   if(!NiveisValidos(compra,tick,sl,tp))
     {
      diaFinalizado=true;
      Print("Dia descartado: alvo ja atingido ou SL/TP invalidos para o preco/distancia da corretora.");
      return;
     }
   // Reserva atomica e persistente antes do envio, inclusive em resposta incerta.
   // Uma tentativa por dia evita duplicar entrada apos timeout ou reinicio.
   const double anterior=GlobalVariableGet(chaveDia);
   if(anterior==(double)diaAtual ||
      !GlobalVariableSetOnCondition(chaveDia,(double)diaAtual,anterior))
      return;
   GlobalVariablesFlush();
   diaFinalizado=true;
   trade.SetTypeFillingBySymbol(_Symbol);
   const bool enviado=compra ? trade.Buy(Lotes,_Symbol,0,sl,tp,"Gap compra")
                            : trade.Sell(Lotes,_Symbol,0,sl,tp,"Gap venda");
   const uint resultado=trade.ResultRetcode();
   if(!enviado || (resultado!=TRADE_RETCODE_DONE &&
                  resultado!=TRADE_RETCODE_DONE_PARTIAL && resultado!=TRADE_RETCODE_PLACED))
      PrintFormat("Entrada rejeitada/nao confirmada (sem novo envio neste dia): %u %s",
                  resultado,trade.ResultRetcodeDescription());
   else
      PrintFormat("Entrada enviada: %s, SL %.2f, TP %.2f, retorno %u",
                  compra ? "COMPRA" : "VENDA",sl,tp,resultado);
  }

int OnInit()
  {
   if(!MathIsValidNumber(GapMinimoPontos) || GapMinimoPontos<=0 ||
      !MathIsValidNumber(StopPontos) || StopPontos<=0 ||
      (!AlvoFechamentoAnterior && (!MathIsValidNumber(AlvoPontos) || AlvoPontos<=0)) ||
      NumeroMagico==0 || !VolumeValido() ||
      PeriodSeconds(_Period)<=0 || PeriodSeconds(_Period)>=PeriodSeconds(PERIOD_D1) ||
      SymbolInfoDouble(_Symbol,SYMBOL_TRADE_TICK_SIZE)<=0)
     {
      Print("Parametros invalidos: gap/stop > 0; alvo fixo > 0 quando usado; volume valido; periodo intradiario.");
      return INIT_PARAMETERS_INCORRECT;
     }
   // Inclui conta/servidor/simbolo/magic; protege contra reanexar no mesmo dia.
   uint hashServidor=0;
   const string servidor=AccountInfoString(ACCOUNT_SERVER);
   for(int i=0;i<StringLen(servidor);i++)
      hashServidor=hashServidor*31+(uint)StringGetCharacter(servidor,i);
   chaveDia=StringFormat("Gap.%u.%I64d.%s.%I64u",hashServidor,
                         AccountInfoInteger(ACCOUNT_LOGIN),_Symbol,NumeroMagico);
   if(StringLen(chaveDia)>63)
      return INIT_PARAMETERS_INCORRECT;
   if(MQLInfoInteger(MQL_TESTER) || !GlobalVariableCheck(chaveDia))
      if(GlobalVariableSet(chaveDia,0)==0)
         return INIT_FAILED;
   trade.SetExpertMagicNumber(NumeroMagico);
   trade.SetDeviationInPoints(DesvioExecucao);
   trade.SetAsyncMode(false);
   if(!EventSetTimer(1))
      return INIT_FAILED;
   return INIT_SUCCEEDED;
  }

void OnDeinit(const int reason)
  {
   EventKillTimer();
  }

void OnTimer()
  {
   ConferirStops();
  }

void OnTick()
  {
   MqlTick tick;
   if(!SymbolInfoTick(_Symbol,tick) || tick.ask<=0 || tick.bid<=0 || tick.time<=0)
      return;
   if(!CarregarDia(tick.time) || !DiaPermitido(diaAtual) || diaFinalizado ||
      direcao==0 || ExisteExposicaoNoSimbolo())
      return;
   MqlRates primeiro;
   if(!PrimeiroCandle(primeiro,tick.time))
      return;
   if(idAMercado)
     {
      // Nao entrar atrasado ao anexar o EA depois do primeiro candle.
      if(tick.time>=primeiro.time+PeriodSeconds(_Period))
        {
         diaFinalizado=true;
         return;
        }
     }
   else
     {
      if(tick.time<primeiro.time+PeriodSeconds(_Period))
         return; // Maxima/minima ainda nao estao confirmadas.
      const double preco=tick.last>0 ? tick.last : tick.bid;
      // Toque na maxima/minima nao basta: exige superar por pelo menos um tick.
      const double passo=SymbolInfoDouble(_Symbol,SYMBOL_TRADE_TICK_SIZE);
      if((direcao==1 && preco<primeiro.high+passo-_Point*0.01) ||
         (direcao==-1 && preco>primeiro.low-passo+_Point*0.01))
         return;
     }
   // Sem permissao, aguarda. Nao consome tentativa antes de poder negociar.
   if(!MQLInfoInteger(MQL_TRADE_ALLOWED) || !TerminalInfoInteger(TERMINAL_TRADE_ALLOWED) ||
      !AccountInfoInteger(ACCOUNT_TRADE_ALLOWED) || !AccountInfoInteger(ACCOUNT_TRADE_EXPERT))
      return;
   Entrar(tick);
  }
