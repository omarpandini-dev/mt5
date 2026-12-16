#property version   "1.00"
#property indicator_chart_window
#property indicator_buffers 6
#property indicator_plots   5

#property indicator_label1  "EMA 9"
#property indicator_type1   DRAW_LINE
#property indicator_color1  clrDeepSkyBlue
#property indicator_label2  "EMA 50"
#property indicator_type2   DRAW_LINE
#property indicator_color2  clrOrange
#property indicator_label3  "EMA 200"
#property indicator_type3   DRAW_LINE
#property indicator_color3  clrMediumOrchid
#property indicator_label4  "Compra teórica"
#property indicator_type4   DRAW_ARROW
#property indicator_color4  clrLimeGreen
#property indicator_width4  2
#property indicator_label5  "Venda teórica"
#property indicator_type5   DRAW_ARROW
#property indicator_color5  clrRed
#property indicator_width5  2

#include "WIN_Scalp_Comum.mqh"

input string InpInicioEntradas = WIN_INICIO_PADRAO; // Início das entradas em Brasília (HH:MM)
input string InpFimEntradas = WIN_FIM_PADRAO;       // Fim exclusivo em Brasília (HH:MM)
input int InpServidorMenosBrasiliaMin = 0;          // Hora do servidor menos Brasília, em minutos
input double InpDistancia = WIN_DISTANCIA_PADRAO;   // Distância da abertura em pontos do índice

const string PREFIXO_REFERENCIAS = "WIN_Scalp_Indicador.Ref.";

WinSessao Sessao;
WinEmas Emas = {INVALID_HANDLE, INVALID_HANDLE, INVALID_HANDLE};
double TickPreco;
bool GraficoPorUltimo;
datetime DiaConsultado;
bool ReferenciasProntas;
bool Inicializado;

double LinhaRapida[], LinhaMedia[], LinhaLenta[];
double SetasCompra[], SetasVenda[], AberturaDaBarra[];
double ValoresRapida[], ValoresMedia[], ValoresLenta[];

void RemoverReferenciasAntigas(const string manter)
  {
   for(int i = ObjectsTotal(0, 0, OBJ_TREND) - 1; i >= 0; i--)
     {
      const string nome = ObjectName(0, i, 0, OBJ_TREND);
      if(StringFind(nome, PREFIXO_REFERENCIAS) == 0 &&
         (manter == "" || StringFind(nome, manter) != 0))
         ObjectDelete(0, nome);
     }
  }

bool Referencia(const string nome, const string legenda, const datetime inicio, const datetime fim,
                const double preco, const color cor)
  {
   if(ObjectFind(0, nome) < 0)
     {
      if(!ObjectCreate(0, nome, OBJ_TREND, 0, inicio, preco, fim, preco))
         return false;
     }
   else if(!ObjectMove(0, nome, 0, inicio, preco) || !ObjectMove(0, nome, 1, fim, preco))
      return false;

   ObjectSetInteger(0, nome, OBJPROP_RAY_LEFT, false);
   ObjectSetInteger(0, nome, OBJPROP_RAY_RIGHT, false);
   ObjectSetInteger(0, nome, OBJPROP_COLOR, cor);
   ObjectSetInteger(0, nome, OBJPROP_STYLE, STYLE_DASH);
   ObjectSetInteger(0, nome, OBJPROP_SELECTABLE, false);
   ObjectSetString(0, nome, OBJPROP_TOOLTIP, legenda + "  " + DoubleToString(preco, _Digits));
   return true;
  }

void AtualizarReferencias()
  {
   const datetime agora = WinAgora();
   if(agora <= 0)
      return;
   const datetime dia = WinDia(agora, Sessao);
   if(dia == DiaConsultado && ReferenciasProntas)
      return;

   const string prefixo_dia = PREFIXO_REFERENCIAS + IntegerToString(dia) + ".";
   if(dia != DiaConsultado)
     {
      DiaConsultado = dia;
      ReferenciasProntas = false;
      RemoverReferenciasAntigas(prefixo_dia);
      ChartRedraw(0);
     }

   MqlRates abertura;
   if(!WinLerAbertura(dia, agora, abertura))
      return;
   const datetime fim = dia + WIN_DIA_SEGUNDOS - 1;
   const string distancia = DoubleToString(Sessao.distancia, _Digits);
   const bool base = Referencia(prefixo_dia + "A", "Abertura", abertura.time, fim, abertura.open, clrSilver);
   const bool acima = Referencia(prefixo_dia + "C", "Abertura + " + distancia, abertura.time, fim,
                                  abertura.open + Sessao.distancia, clrSeaGreen);
   const bool abaixo = Referencia(prefixo_dia + "V", "Abertura - " + distancia, abertura.time, fim,
                                   abertura.open - Sessao.distancia, clrTomato);
   ReferenciasProntas = base && acima && abaixo;
   ChartRedraw(0);
  }

bool TocouNaJanela(const WinGatilho &gatilho, const datetime barra, const double maxima, const double minima,
                  const bool barra_atual)
  {
   if(!WinTocou(gatilho, maxima, minima))
      return false;
   if(gatilho.inicio == barra && gatilho.fim == barra + WIN_M5_SEGUNDOS)
      return true;

   // Horários personalizados podem cortar o candle. Seu OHLC não informa a hora do toque.
   long ate = (long)gatilho.fim * 1000 - 1;
   if(barra_atual)
     {
      MqlTick cotacao;
      if(!SymbolInfoTick(_Symbol, cotacao))
         return false;
      ate = cotacao.time_msc;
     }
   return WinTocouNosTicks(gatilho, ate, GraficoPorUltimo);
  }

int OnInit()
  {
   if(_Period != PERIOD_M5)
     {
      Print("WIN Scalp Indicador: use um gráfico M5.");
      return INIT_FAILED;
     }
   if(!WinConfigurarSessao(InpInicioEntradas, InpFimEntradas, InpServidorMenosBrasiliaMin, InpDistancia, Sessao))
     {
      Print("WIN Scalp Indicador: revise os horários HH:MM, o fuso em minutos e a distância positiva. ",
            "O início é a partir de 09:00 e o fim é no mesmo dia.");
      return INIT_PARAMETERS_INCORRECT;
     }

   TickPreco = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   GraficoPorUltimo = SymbolInfoInteger(_Symbol, SYMBOL_CHART_MODE) == SYMBOL_CHART_MODE_LAST;
   if(TickPreco <= 0 || !Emas.Criar())
     {
      Print("WIN Scalp Indicador: não foi possível carregar o tamanho de tick ou as EMAs.");
      return INIT_FAILED;
     }

   SetIndexBuffer(0, LinhaRapida, INDICATOR_DATA);
   SetIndexBuffer(1, LinhaMedia, INDICATOR_DATA);
   SetIndexBuffer(2, LinhaLenta, INDICATOR_DATA);
   SetIndexBuffer(3, SetasCompra, INDICATOR_DATA);
   SetIndexBuffer(4, SetasVenda, INDICATOR_DATA);
   SetIndexBuffer(5, AberturaDaBarra, INDICATOR_CALCULATIONS);
   PlotIndexSetInteger(0, PLOT_DRAW_BEGIN, WIN_EMA_RAPIDA - 1);
   PlotIndexSetInteger(1, PLOT_DRAW_BEGIN, WIN_EMA_MEDIA - 1);
   PlotIndexSetInteger(2, PLOT_DRAW_BEGIN, WIN_EMA_LENTA - 1);
   PlotIndexSetInteger(3, PLOT_ARROW, 233);
   PlotIndexSetInteger(4, PLOT_ARROW, 234);
   PlotIndexSetDouble(3, PLOT_EMPTY_VALUE, EMPTY_VALUE);
   PlotIndexSetDouble(4, PLOT_EMPTY_VALUE, EMPTY_VALUE);
   IndicatorSetString(INDICATOR_SHORTNAME, "WIN Scalp");
   IndicatorSetInteger(INDICATOR_DIGITS, _Digits);

   if(!EventSetTimer(1))
     {
      Print("WIN Scalp Indicador: falha ao iniciar o relógio das referências. Erro ", GetLastError());
      return INIT_FAILED;
     }
   Inicializado = true;
   AtualizarReferencias();
   return INIT_SUCCEEDED;
  }

void OnDeinit(const int motivo)
  {
   EventKillTimer();
   if(Inicializado)
      RemoverReferenciasAntigas("");
   Emas.Liberar();
  }

void OnTimer()
  {
   AtualizarReferencias();
  }

int OnCalculate(const int total, const int calculados, const datetime &tempo[],
                const double &abertura[], const double &maxima[], const double &minima[],
                const double &fechamento[], const long &ticks[], const long &volume[], const int &spread[])
  {
   if(total == 0)
      return 0;
   ArraySetAsSeries(tempo, false);
   ArraySetAsSeries(abertura, false);
   ArraySetAsSeries(maxima, false);
   ArraySetAsSeries(minima, false);
   ArraySetAsSeries(fechamento, false);

   const int primeiro = calculados > 0 && calculados <= total ? calculados - 1 : 0;
   const int copiar = total - primeiro;
   if(BarsCalculated(Emas.rapida) < total || BarsCalculated(Emas.media) < total ||
      BarsCalculated(Emas.lenta) < total ||
      CopyBuffer(Emas.rapida, 0, 0, copiar, ValoresRapida) != copiar ||
      CopyBuffer(Emas.media, 0, 0, copiar, ValoresMedia) != copiar ||
      CopyBuffer(Emas.lenta, 0, 0, copiar, ValoresLenta) != copiar)
      return calculados;

   if(primeiro == 0)
      ReferenciasProntas = false;
   AtualizarReferencias();

   for(int i = primeiro; i < total; i++)
     {
      LinhaRapida[i] = ValoresRapida[i - primeiro];
      LinhaMedia[i] = ValoresMedia[i - primeiro];
      LinhaLenta[i] = ValoresLenta[i - primeiro];
      const datetime anterior = i > 0 ? tempo[i - 1] : 0;
      const double abertura_anterior = i > 0 ? AberturaDaBarra[i - 1] : 0.0;
      AberturaDaBarra[i] = WinAberturaHistorica(Sessao, tempo[i], abertura[i], anterior, abertura_anterior);
      SetasCompra[i] = EMPTY_VALUE;
      SetasVenda[i] = EMPTY_VALUE;

      const int sinal = i - 1;
      if(sinal < WIN_EMA_LENTA - 1)
         continue;
      WinGatilho gatilho;
      if(WinPrepararGatilho(Sessao, tempo[sinal], tempo[i], fechamento[sinal], maxima[sinal], minima[sinal],
                            maxima[sinal - 1], minima[sinal - 1],
                            LinhaRapida[sinal], LinhaMedia[sinal], LinhaLenta[sinal], AberturaDaBarra[sinal],
                            TickPreco, _Digits, gatilho) == WIN_SEM_SINAL ||
         !TocouNaJanela(gatilho, tempo[i], maxima[i], minima[i], i == total - 1))
         continue;

      // A seta marca o nível teórico da entrada no candle do toque. O EA registra a execução.
      if(gatilho.direcao == WIN_COMPRA)
         SetasCompra[i] = gatilho.nivel;
      else
         SetasVenda[i] = gatilho.nivel;
     }
   return total;
  }
