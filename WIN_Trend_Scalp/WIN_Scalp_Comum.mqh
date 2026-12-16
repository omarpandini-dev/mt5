#ifndef WIN_SCALP_COMUM_MQH
#define WIN_SCALP_COMUM_MQH

#define WIN_M5_SEGUNDOS 300
#define WIN_DIA_SEGUNDOS 86400
#define WIN_ABERTURA_SEGUNDOS 32400
#define WIN_EMA_RAPIDA 9
#define WIN_EMA_MEDIA 50
#define WIN_EMA_LENTA 200
#define WIN_INICIO_PADRAO "09:00"
#define WIN_FIM_PADRAO "14:00"
#define WIN_DISTANCIA_PADRAO 1000.0

enum WinDirecao
  {
   WIN_SEM_SINAL = 0,
   WIN_COMPRA = 1,
   WIN_VENDA = -1
  };

struct WinSessao
  {
   int servidor_menos_brasilia;
   int inicio;
   int fim;
   double distancia;
  };

struct WinGatilho
  {
   WinDirecao direcao;
   double nivel;
   datetime inicio;
   datetime fim;
  };

struct WinEmas
  {
   int rapida;
   int media;
   int lenta;

   bool Criar()
     {
      rapida = iMA(_Symbol, PERIOD_M5, WIN_EMA_RAPIDA, 0, MODE_EMA, PRICE_CLOSE);
      media = iMA(_Symbol, PERIOD_M5, WIN_EMA_MEDIA, 0, MODE_EMA, PRICE_CLOSE);
      lenta = iMA(_Symbol, PERIOD_M5, WIN_EMA_LENTA, 0, MODE_EMA, PRICE_CLOSE);
      return rapida != INVALID_HANDLE && media != INVALID_HANDLE && lenta != INVALID_HANDLE;
     }

   void Liberar()
     {
      if(rapida != INVALID_HANDLE)
         IndicatorRelease(rapida);
      if(media != INVALID_HANDLE)
         IndicatorRelease(media);
      if(lenta != INVALID_HANDLE)
         IndicatorRelease(lenta);
     }
  };

int WinHoraEmSegundos(const string horario)
  {
   if(StringLen(horario) != 5 || StringGetCharacter(horario, 2) != ':')
      return -1;
   for(int i = 0; i < 5; i++)
     {
      if(i != 2 && (StringGetCharacter(horario, i) < '0' || StringGetCharacter(horario, i) > '9'))
         return -1;
     }
   const int hora = (int)StringToInteger(StringSubstr(horario, 0, 2));
   const int minuto = (int)StringToInteger(StringSubstr(horario, 3, 2));
   if(hora > 23 || minuto > 59)
      return -1;
   return hora * 3600 + minuto * 60;
  }

bool WinConfigurarSessao(const string inicio, const string fim, const int ajuste_minutos,
                        const double distancia, WinSessao &sessao)
  {
   sessao.inicio = WinHoraEmSegundos(inicio);
   sessao.fim = WinHoraEmSegundos(fim);
   if(ajuste_minutos <= -1440 || ajuste_minutos >= 1440)
      return false;
   sessao.servidor_menos_brasilia = ajuste_minutos * 60;
   sessao.distancia = distancia;
   return sessao.inicio >= WIN_ABERTURA_SEGUNDOS && sessao.fim > sessao.inicio &&
          MathIsValidNumber(distancia) && distancia > 0;
  }

// Retorna a meia-noite de Brasília expressa na escala de tempo do servidor.
datetime WinDia(const datetime servidor, const WinSessao &sessao)
  {
   const long brasilia = (long)servidor - sessao.servidor_menos_brasilia;
   return (datetime)(brasilia - brasilia % WIN_DIA_SEGUNDOS + sessao.servidor_menos_brasilia);
  }

datetime WinAgora()
  {
   const datetime servidor = TimeTradeServer();
   return servidor > 0 ? servidor : TimeCurrent();
  }

bool WinLerAbertura(const datetime dia, const datetime ate, MqlRates &abertura)
  {
   if(ate < dia + WIN_ABERTURA_SEGUNDOS)
      return false;
   const datetime limite = (datetime)MathMin(ate, dia + WIN_DIA_SEGUNDOS - 1);
   MqlRates barras[];
   if(CopyRates(_Symbol, PERIOD_M5, dia + WIN_ABERTURA_SEGUNDOS, limite, barras) < 1)
      return false;
   abertura = barras[0];
   return true;
  }

double WinAberturaHistorica(const WinSessao &sessao, const datetime tempo, const double preco,
                            const datetime tempo_anterior, const double abertura_anterior)
  {
   const datetime dia = WinDia(tempo, sessao);
   if(tempo < dia + WIN_ABERTURA_SEGUNDOS)
      return 0.0;
   if(tempo_anterior > 0 && abertura_anterior > 0 && WinDia(tempo_anterior, sessao) == dia)
      return abertura_anterior;
   return preco;
  }

// Todas as distancias do setup sao somadas ao preco diretamente, em pontos do indice.
WinDirecao WinSinal(const double fechamento, const double maxima_anterior, const double minima_anterior,
                   const double rapida, const double media, const double lenta,
                   const double abertura, const double distancia)
  {
   if(abertura <= 0 || rapida == EMPTY_VALUE || media == EMPTY_VALUE || lenta == EMPTY_VALUE)
      return WIN_SEM_SINAL;
   if(fechamento > rapida && fechamento > media && fechamento > lenta &&
      fechamento >= abertura + distancia && fechamento > maxima_anterior)
      return WIN_COMPRA;
   if(fechamento < rapida && fechamento < media && fechamento < lenta &&
      fechamento <= abertura - distancia && fechamento < minima_anterior)
      return WIN_VENDA;
   return WIN_SEM_SINAL;
  }

datetime WinFimGatilho(const WinSessao &sessao, const datetime barra)
  {
   return (datetime)MathMin(barra + WIN_M5_SEGUNDOS, WinDia(barra, sessao) + sessao.fim);
  }

bool WinJanelaGatilho(const WinSessao &sessao, const datetime barra_sinal, const datetime barra_gatilho,
                     datetime &inicio, datetime &fim)
  {
   const datetime dia = WinDia(barra_gatilho, sessao);
   if(barra_sinal + WIN_M5_SEGUNDOS != barra_gatilho || WinDia(barra_sinal, sessao) != dia)
      return false;
   inicio = (datetime)MathMax(barra_gatilho, dia + sessao.inicio);
   fim = WinFimGatilho(sessao, barra_gatilho);
   return inicio < fim;
  }

double WinAlinharPreco(const double preco, const double tick, const int digitos)
  {
   return NormalizeDouble(MathRound(preco / tick) * tick, digitos);
  }

WinDirecao WinPrepararGatilho(const WinSessao &sessao,
                             const datetime tempo_sinal, const datetime tempo_gatilho,
                             const double fechamento, const double maxima_sinal, const double minima_sinal,
                             const double maxima_anterior, const double minima_anterior,
                             const double rapida, const double media, const double lenta, const double abertura,
                             const double tick, const int digitos, WinGatilho &gatilho)
  {
   if(!WinJanelaGatilho(sessao, tempo_sinal, tempo_gatilho, gatilho.inicio, gatilho.fim))
      return WIN_SEM_SINAL;
   gatilho.direcao = WinSinal(fechamento, maxima_anterior, minima_anterior,
                             rapida, media, lenta, abertura, sessao.distancia);
   if(gatilho.direcao != WIN_SEM_SINAL)
     {
      const double extremo = gatilho.direcao == WIN_COMPRA ? maxima_sinal : minima_sinal;
      gatilho.nivel = WinAlinharPreco(extremo, tick, digitos);
     }
   return gatilho.direcao;
  }

bool WinTocou(const WinGatilho &gatilho, const double maxima, const double minima)
  {
   return gatilho.direcao == WIN_COMPRA ? maxima >= gatilho.nivel : minima <= gatilho.nivel;
  }

bool WinTocouNosTicks(const WinGatilho &gatilho, const long ultimo_msc, const bool grafico_por_ultimo)
  {
   const long desde = (long)gatilho.inicio * 1000;
   const long ate = (long)MathMin(ultimo_msc, (long)gatilho.fim * 1000 - 1);
   if(ate < desde)
      return false;
   MqlTick ticks[];
   const uint tipo = grafico_por_ultimo ? COPY_TICKS_TRADE : COPY_TICKS_INFO;
   const int total = CopyTicksRange(_Symbol, ticks, tipo, (ulong)desde, (ulong)ate);
   for(int i = 0; i < total; i++)
     {
      const double preco = grafico_por_ultimo ? ticks[i].last : ticks[i].bid;
      if(preco > 0 && WinTocou(gatilho, preco, preco))
         return true;
     }
   return false;
  }

void WinProtecao(const double entrada, const WinDirecao direcao, const double alvo, const double stop,
                const double tick, const int digitos, double &sl, double &tp)
  {
   sl = WinAlinharPreco(entrada - direcao * stop, tick, digitos);
   tp = WinAlinharPreco(entrada + direcao * alvo, tick, digitos);
  }

#endif
