#property version "1.02"
#property description "Opera a correcao apos uma sequencia de candles fechados no WIN."

#include <Trade/Trade.mqh>

input int    CandlesSeguidos  = 3;
input double GainPontos      = 150.0;
input double LossPontos      = 100.0;
input double BarraMinPontos  = 50.0;
input bool   ExigirMartelo   = false;
input int    Contratos       = 1;
input ulong  NumeroMagico    = 26012101;
input int    MaxOperacoesDia = 1;
input double DistanciaAberturaPontos = 0.0;
input int    FusoServidorNoTesterMinutos = -180; // Diferenca entre o servidor historico e UTC

const int FusoBrasiliaMinutos = -180;
const int MinutoDaZeragem = 17 * 60 + 30;
const int IntervaloTentativaZeragemSegundos = 5;

CTrade trade;
datetime ultimaAbertura = 0;
datetime proximaTentativaZeragem = 0;
double tamanhoTick = 0.0;
double toleranciaPreco = 0.0;

bool MultiploDoPasso(const double valor, const double passo)
{
   return MathAbs(valor - MathRound(valor / passo) * passo) <= passo * 1e-6;
}

int OnInit()
{
   const long maxBarras = TerminalInfoInteger(TERMINAL_MAXBARS);
   if(CandlesSeguidos < 1 || (long)CandlesSeguidos + 2 > maxBarras ||
      !MathIsValidNumber(BarraMinPontos) || BarraMinPontos < 0.0 ||
      !MathIsValidNumber(GainPontos) || GainPontos <= 0.0 ||
      !MathIsValidNumber(LossPontos) || LossPontos <= 0.0 || Contratos < 1)
   {
      Print("Confira os parametros de candles, contratos, tamanho minimo, gain e loss.");
      return INIT_PARAMETERS_INCORRECT;
   }

   if(MaxOperacoesDia < 1 || !MathIsValidNumber(DistanciaAberturaPontos) || DistanciaAberturaPontos < 0.0)
   {
      Print("Informe pelo menos uma operacao por dia e uma distancia da abertura maior ou igual a zero.");
      return INIT_PARAMETERS_INCORRECT;
   }

   if(MQLInfoInteger(MQL_TESTER) && (FusoServidorNoTesterMinutos < -720 || FusoServidorNoTesterMinutos > 840))
   {
      Print("O fuso do servidor no testador deve estar entre -720 e 840 minutos em relacao ao UTC.");
      return INIT_PARAMETERS_INCORRECT;
   }

   tamanhoTick = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   const double passoVolume = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   if(tamanhoTick <= 0.0 || passoVolume <= 0.0)
   {
      Print("Nao foi possivel obter os incrementos de preco e volume de ", _Symbol);
      return INIT_FAILED;
   }

   toleranciaPreco = tamanhoTick * 1e-6;
   if(!MultiploDoPasso(GainPontos, tamanhoTick) || !MultiploDoPasso(LossPontos, tamanhoTick))
   {
      Print("Gain e loss precisam ser multiplos de ", tamanhoTick, " pontos neste simbolo.");
      return INIT_PARAMETERS_INCORRECT;
   }

   if(Contratos < SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN) ||
      Contratos > SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX) ||
      !MultiploDoPasso(Contratos, passoVolume))
   {
      Print("Quantidade de contratos incompativel com o volume permitido em ", _Symbol);
      return INIT_PARAMETERS_INCORRECT;
   }

   trade.SetExpertMagicNumber(NumeroMagico);
   if(!trade.SetTypeFillingBySymbol(_Symbol))
   {
      if(SymbolInfoInteger(_Symbol, SYMBOL_TRADE_EXEMODE) == SYMBOL_TRADE_EXECUTION_MARKET)
      {
         Print("Nao foi possivel definir a politica de preenchimento para ", _Symbol);
         return INIT_FAILED;
      }
      trade.SetTypeFilling(ORDER_FILLING_RETURN);
   }

   ultimaAbertura = iTime(_Symbol, _Period, 0);
   if(!EventSetTimer(1))
   {
      PrintFormat("Nao foi possivel iniciar o timer da zeragem. Erro: %d", GetLastError());
      return INIT_FAILED;
   }
   return INIT_SUCCEEDED;
}

void OnDeinit(const int motivo)
{
   EventKillTimer();
}

int DirecaoDaBarra(const MqlRates &barra, const MqlRates &dia)
{
   if(DistanciaAberturaPontos > 0.0 &&
      (barra.time < dia.time || MathAbs(barra.open - dia.open) + toleranciaPreco < DistanciaAberturaPontos))
      return 0;

   const double corpo = barra.close - barra.open;
   if(barra.high - barra.low + toleranciaPreco < BarraMinPontos ||
      MathAbs(corpo) <= toleranciaPreco)
      return 0;

   return corpo > 0.0 ? 1 : -1;
}

bool TemPavioDeRejeicao(const MqlRates &barra, const int direcao)
{
   const double corpo = MathAbs(barra.close - barra.open);
   const double pavioSuperior = barra.high - MathMax(barra.open, barra.close);
   const double pavioInferior = MathMin(barra.open, barra.close) - barra.low;
   const double pavioPrincipal = direcao > 0 ? pavioSuperior : pavioInferior;
   const double pavioOposto = direcao > 0 ? pavioInferior : pavioSuperior;

   return pavioPrincipal + toleranciaPreco >= 2.0 * corpo &&
          pavioOposto <= corpo + toleranciaPreco;
}

int DirecaoDaSequencia(const MqlRates &barras[], const MqlRates &dia)
{
   const int direcao = DirecaoDaBarra(barras[1], dia);
   if(direcao == 0 || DirecaoDaBarra(barras[CandlesSeguidos + 1], dia) == direcao)
      return 0;

   for(int indice = 2; indice <= CandlesSeguidos; indice++)
      if(DirecaoDaBarra(barras[indice], dia) != direcao)
         return 0;

   if(ExigirMartelo && !TemPavioDeRejeicao(barras[1], direcao))
      return 0;

   return direcao;
}

bool TemOperacaoNoSimbolo()
{
   if(PositionSelect(_Symbol))
      return true;

   for(int indice = OrdersTotal() - 1; indice >= 0; indice--)
      if(OrderGetTicket(indice) != 0 && OrderGetString(ORDER_SYMBOL) == _Symbol)
         return true;

   return false;
}

bool PodeOperarHoje(const datetime inicioDia)
{
   if(!HistorySelect(inicioDia, TimeCurrent()))
   {
      Print("Sinal ignorado: nao foi possivel consultar o historico de operacoes do dia.");
      return false;
   }

   ulong ordensContadas[];
   for(int indice = HistoryDealsTotal() - 1; indice >= 0; indice--)
   {
      const ulong negocio = HistoryDealGetTicket(indice);
      if(negocio == 0)
      {
         Print("Sinal ignorado: nao foi possivel ler um negocio do historico.");
         return false;
      }

      if((ulong)HistoryDealGetInteger(negocio, DEAL_MAGIC) != NumeroMagico ||
         HistoryDealGetString(negocio, DEAL_SYMBOL) != _Symbol)
         continue;

      const long tipo = HistoryDealGetInteger(negocio, DEAL_TYPE);
      const long entrada = HistoryDealGetInteger(negocio, DEAL_ENTRY);
      if((tipo != DEAL_TYPE_BUY && tipo != DEAL_TYPE_SELL) ||
         (entrada != DEAL_ENTRY_IN && entrada != DEAL_ENTRY_INOUT) ||
         HistoryDealGetInteger(negocio, DEAL_REASON) != DEAL_REASON_EXPERT)
         continue;

      // Uma ordem pode gerar mais de um negocio em preenchimentos parciais.
      const ulong ordem = (ulong)HistoryDealGetInteger(negocio, DEAL_ORDER);
      const int total = ArraySize(ordensContadas);
      int indiceOrdem = 0;
      while(indiceOrdem < total && ordensContadas[indiceOrdem] != ordem)
         indiceOrdem++;
      if(indiceOrdem < total)
         continue;

      if(total + 1 >= MaxOperacoesDia)
      {
         PrintFormat("Sinal ignorado: limite de %d operacao(oes) no dia atingido em %s.", MaxOperacoesDia, _Symbol);
         return false;
      }

      if(ArrayResize(ordensContadas, total + 1, 16) != total + 1)
      {
         Print("Sinal ignorado: nao foi possivel guardar a contagem de ordens do dia.");
         return false;
      }
      ordensContadas[total] = ordem;
   }

   return true;
}

datetime AgoraEmBrasilia()
{
   const datetime relogio = TimeGMT();
   if(relogio == 0)
      return 0;

   // No testador, TimeGMT devolve o horario historico do servidor.
   const int fusoRelogio = MQLInfoInteger(MQL_TESTER) ? FusoServidorNoTesterMinutos : 0;
   return relogio + (FusoBrasiliaMinutos - fusoRelogio) * 60;
}

bool HorarioDaZeragemAtingido(const datetime agora)
{
   const int minutoDoDia = (int)(agora % 86400) / 60;
   return minutoDoDia >= MinutoDaZeragem;
}

bool OrdemAceita(const bool enviada, const uint retorno)
{
   return enviada && (retorno == TRADE_RETCODE_DONE || retorno == TRADE_RETCODE_DONE_PARTIAL ||
                      retorno == TRADE_RETCODE_PLACED);
}

bool TemOrdemDeZeragem(const long tipoPosicao)
{
   const ENUM_ORDER_TYPE tipoSaida = tipoPosicao == POSITION_TYPE_BUY ? ORDER_TYPE_SELL : ORDER_TYPE_BUY;
   for(int indice = OrdersTotal() - 1; indice >= 0; indice--)
   {
      if(OrderGetTicket(indice) != 0 && OrderGetString(ORDER_SYMBOL) == _Symbol &&
         (ulong)OrderGetInteger(ORDER_MAGIC) == NumeroMagico && OrderGetInteger(ORDER_TYPE) == tipoSaida)
         return true;
   }
   return false;
}

void OnTimer()
{
   const datetime agora = AgoraEmBrasilia();
   const int total = PositionsTotal();
   if(agora == 0 || agora < proximaTentativaZeragem || total == 0 ||
      (!MQLInfoInteger(MQL_TESTER) && !TerminalInfoInteger(TERMINAL_CONNECTED)))
      return;

   const bool passouDoHorario = HorarioDaZeragemAtingido(agora);
   const datetime inicioDia = passouDoHorario ? 0 : iTime(_Symbol, PERIOD_D1, 0);
   for(int indice = total - 1; indice >= 0; indice--)
   {
      const ulong ticket = PositionGetTicket(indice);
      if(ticket == 0 || PositionGetString(POSITION_SYMBOL) != _Symbol ||
         (ulong)PositionGetInteger(POSITION_MAGIC) != NumeroMagico ||
         PositionGetInteger(POSITION_REASON) != POSITION_REASON_EXPERT)
         continue;

      // Uma posicao que atravessou o pregão deve zerar assim que puder no dia seguinte.
      if(!passouDoHorario && (inicioDia == 0 || PositionGetInteger(POSITION_TIME) >= inicioDia))
         continue;

      if(TemOrdemDeZeragem(PositionGetInteger(POSITION_TYPE)))
         continue;

      proximaTentativaZeragem = agora + IntervaloTentativaZeragemSegundos;
      const bool enviada = trade.PositionClose(ticket);
      const uint retorno = trade.ResultRetcode();
      if(OrdemAceita(enviada, retorno))
         PrintFormat("Zeragem das 17h30, posicao %I64u em %s: %s", ticket, _Symbol, trade.ResultRetcodeDescription());
      else
         PrintFormat("Zeragem das 17h30 falhou na posicao %I64u em %s: %u (%s). %s", ticket, _Symbol,
                     retorno, trade.ResultRetcodeDescription(), trade.ResultComment());
   }
}

void EnviarOrdem(const int direcaoSequencia)
{
   MqlTick cotacao;
   if(!SymbolInfoTick(_Symbol, cotacao) || cotacao.ask <= 0.0 || cotacao.bid <= 0.0)
   {
      Print("Sinal ignorado: cotacao indisponivel para ", _Symbol);
      return;
   }

   const bool compra = direcaoSequencia < 0;
   const double referencia = compra ? cotacao.ask : cotacao.bid;
   const double sentido = compra ? 1.0 : -1.0;
   const double stop = NormalizeDouble(MathRound((referencia - sentido * LossPontos) / tamanhoTick) * tamanhoTick, _Digits);
   const double alvo = NormalizeDouble(MathRound((referencia + sentido * GainPontos) / tamanhoTick) * tamanhoTick, _Digits);
   if(stop <= 0.0 || alvo <= 0.0)
   {
      Print("Sinal ignorado: stop ou alvo resultou em preco invalido.");
      return;
   }

   const datetime agora = AgoraEmBrasilia();
   if(agora == 0 || HorarioDaZeragemAtingido(agora))
      return;

   const bool enviada = compra ? trade.Buy(Contratos, _Symbol, 0.0, stop, alvo, "WIN Sequencia")
                              : trade.Sell(Contratos, _Symbol, 0.0, stop, alvo, "WIN Sequencia");
   const uint retorno = trade.ResultRetcode();
   if(!OrdemAceita(enviada, retorno))
   {
      PrintFormat("%s falhou em %s: %u (%s). %s", compra ? "Compra" : "Venda", _Symbol,
                  retorno, trade.ResultRetcodeDescription(), trade.ResultComment());
      return;
   }

   PrintFormat("%s em %s: %s | SL %s | TP %s", compra ? "Compra" : "Venda", _Symbol,
               trade.ResultRetcodeDescription(), DoubleToString(stop, _Digits), DoubleToString(alvo, _Digits));
}

void OnTick()
{
   const datetime abertura = iTime(_Symbol, _Period, 0);
   if(abertura == 0 || abertura == ultimaAbertura)
      return;

   const bool historicoInicializado = ultimaAbertura != 0;
   ultimaAbertura = abertura;
   const datetime agora = AgoraEmBrasilia();
   if(!historicoInicializado || agora == 0 || HorarioDaZeragemAtingido(agora) || TemOperacaoNoSimbolo())
      return;

   MqlRates barras[];
   ArraySetAsSeries(barras, true);
   const int necessarias = CandlesSeguidos + 2;
   if(CopyRates(_Symbol, _Period, 0, necessarias, barras) != necessarias || barras[0].time != abertura)
   {
      Print("Sinal ignorado: historico incompleto ou abertura da barra alterada.");
      return;
   }

   MqlRates dia[1];
   if(CopyRates(_Symbol, PERIOD_D1, 0, 1, dia) != 1)
   {
      Print("Sinal ignorado: abertura do candle diario indisponivel.");
      return;
   }

   const int direcao = DirecaoDaSequencia(barras, dia[0]);
   if(direcao != 0 && PodeOperarHoje(dia[0].time))
      EnviarOrdem(direcao);
}
