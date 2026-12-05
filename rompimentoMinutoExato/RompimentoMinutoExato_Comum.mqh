#ifndef ROMPIMENTO_MINUTO_EXATO_COMUM_MQH
#define ROMPIMENTO_MINUTO_EXATO_COMUM_MQH

enum RME_UNIDADE_PONTOS
  {
   RME_PONTOS_PRECO=0, // Pontos do preco: 500 = distancia de 500 na cotacao
   RME_PONTOS_MT5=1    // Pontos MT5: 500 = 500 * SYMBOL_POINT
  };

// Parametros compartilhados pelo indicador e pelo expert.
input group "Candle de referencia (horario do servidor)"
input ENUM_TIMEFRAMES PeriodoCandle=PERIOD_M1;
input int HoraCandle=10;
input int MinutoCandle=15;
input group "Dias permitidos"
input bool NegociarSegunda=true;
input bool NegociarTerca=true;
input bool NegociarQuarta=true;
input bool NegociarQuinta=true;
input bool NegociarSexta=true;

ENUM_TIMEFRAMES RME_Periodo()
  {
   return PeriodoCandle==PERIOD_CURRENT ? (ENUM_TIMEFRAMES)_Period : PeriodoCandle;
  }

bool RME_ParametrosValidos()
  {
   const int segundos=PeriodSeconds(RME_Periodo());
   return HoraCandle>=0 && HoraCandle<=23 && MinutoCandle>=0 && MinutoCandle<=59 &&
          segundos>0 && segundos<86400 &&
          (HoraCandle*3600+MinutoCandle*60+segundos)<86400;
  }

datetime RME_InicioDia(const datetime tempo)
  {
   MqlDateTime data;
   if(!TimeToStruct(tempo,data))
      return 0;
   data.hour=0;
   data.min=0;
   data.sec=0;
   return StructToTime(data);
  }

datetime RME_HorarioCandle(const datetime dia)
  {
   return RME_InicioDia(dia)+HoraCandle*3600+MinutoCandle*60;
  }

bool RME_DiaPermitido(const datetime tempo)
  {
   MqlDateTime data;
   if(!TimeToStruct(tempo,data))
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

double RME_Tick()
  {
   const double passo=SymbolInfoDouble(_Symbol,SYMBOL_TRADE_TICK_SIZE);
   return passo>0 ? passo : _Point;
  }

double RME_Arredondar(const double preco,const bool paraCima)
  {
   const double passo=RME_Tick();
   // Tolerancia apenas para erros de representacao de ponto flutuante.
   const double unidades=preco/passo;
   return NormalizeDouble((paraCima ? MathCeil(unidades-1e-8) :
                                       MathFloor(unidades+1e-8))*passo,_Digits);
  }

int RME_Direcao(const MqlRates &candle)
  {
   if(candle.close>candle.open)
      return 1;
   if(candle.close<candle.open)
      return -1;
   return 0; // Doji: sem entrada em qualquer direcao.
  }

void RME_Niveis(const MqlRates &candle,double &compra,double &venda)
  {
   compra=RME_Arredondar(candle.high+RME_Tick(),true);
   venda=RME_Arredondar(candle.low-RME_Tick(),false);
  }

bool RME_LerCandle(const datetime dia,MqlRates &candle)
  {
   const datetime abertura=RME_HorarioCandle(dia);
   const int indice=iBarShift(_Symbol,RME_Periodo(),abertura,true);
   if(indice<0)
      return false;
   MqlRates barras[1];
   if(CopyRates(_Symbol,RME_Periodo(),indice,1,barras)!=1 || barras[0].time!=abertura)
      return false; // Nao substituir por candle vizinho se o horario nao existir.
   candle=barras[0];
   return true;
  }

#endif
