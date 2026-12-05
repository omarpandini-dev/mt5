#property copyright ""
#property version "1.10"
#property description "Nivel de rompimento a favor do candle fechado; doji sem nivel."
#property indicator_chart_window
#property indicator_buffers 2
#property indicator_plots 2
#property indicator_label1 "Compra: maxima + 1 tick"
#property indicator_type1 DRAW_LINE
#property indicator_color1 clrLimeGreen
#property indicator_width1 2
#property indicator_label2 "Venda: minima - 1 tick"
#property indicator_type2 DRAW_LINE
#property indicator_color2 clrTomato
#property indicator_width2 2

#include "RompimentoMinutoExato_Comum.mqh"

input group "Visualizacao"
input int HistoricoDias=60;

double CompraBuffer[],VendaBuffer[];
datetime ultimaBarra=0;

int OnInit()
  {
   if(!RME_ParametrosValidos() || HistoricoDias<1)
      return INIT_PARAMETERS_INCORRECT;
   SetIndexBuffer(0,CompraBuffer,INDICATOR_DATA);
   SetIndexBuffer(1,VendaBuffer,INDICATOR_DATA);
   ArraySetAsSeries(CompraBuffer,false);
   ArraySetAsSeries(VendaBuffer,false);
   PlotIndexSetDouble(0,PLOT_EMPTY_VALUE,EMPTY_VALUE);
   PlotIndexSetDouble(1,PLOT_EMPTY_VALUE,EMPTY_VALUE);
   IndicatorSetInteger(INDICATOR_DIGITS,_Digits);
   IndicatorSetString(INDICATOR_SHORTNAME,
                     StringFormat("Rompimento %02d:%02d (%s)",HoraCandle,MinutoCandle,
                                  EnumToString(RME_Periodo())));
   return INIT_SUCCEEDED;
  }

int OnCalculate(const int rates_total,const int prev_calculated,
                const datetime &time[],const double &open[],const double &high[],
                const double &low[],const double &close[],const long &tick_volume[],
                const long &volume[],const int &spread[])
  {
   if(rates_total<1)
      return 0;
   ArraySetAsSeries(time,false);
   // Recalcula no primeiro tick de cada barra ou apos recarregar historico.
   if(prev_calculated==rates_total && ultimaBarra==time[rates_total-1])
      return rates_total;
   ArrayInitialize(CompraBuffer,EMPTY_VALUE);
   ArrayInitialize(VendaBuffer,EMPTY_VALUE);
   const datetime agora=TimeCurrent();
   const datetime limite=RME_InicioDia(agora)-(HistoricoDias-1)*86400;
   datetime diaAnterior=0;
   bool disponivel=false;
   bool historicoPendente=false;
   double compra=0,venda=0;
   int direcao=0;
   datetime fechamento=0;
   for(int i=0;i<rates_total;i++)
     {
      if(time[i]<limite)
         continue;
      const datetime dia=RME_InicioDia(time[i]);
      if(dia!=diaAnterior)
        {
         diaAnterior=dia;
         fechamento=RME_HorarioCandle(dia)+PeriodSeconds(RME_Periodo());
         disponivel=false;
         direcao=0;
         if(RME_DiaPermitido(dia) && agora>=fechamento)
           {
            MqlRates referencia;
            disponivel=RME_LerCandle(dia,referencia);
            if(disponivel)
              {
               RME_Niveis(referencia,compra,venda);
               direcao=RME_Direcao(referencia);
              }
            else if(!SeriesInfoInteger(_Symbol,RME_Periodo(),SERIES_SYNCHRONIZED))
               historicoPendente=true;
           }
        }
      // Usa a abertura das barras do grafico para nao desenhar antes do fechamento.
      if(disponivel && time[i]>=fechamento)
        {
         if(direcao>0)
            CompraBuffer[i]=compra;
         else if(direcao<0)
            VendaBuffer[i]=venda;
        }
     }
   ultimaBarra=historicoPendente ? 0 : time[rates_total-1];
   return rates_total;
  }
