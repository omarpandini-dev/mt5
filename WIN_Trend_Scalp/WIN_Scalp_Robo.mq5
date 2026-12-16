#property version "1.04"

#include "WIN_Scalp_Comum.mqh"

input double InpVolume = 1.0;                     // Volume em contratos no WIN
input string InpInicioEntradas = WIN_INICIO_PADRAO; // Início das entradas em Brasília (HH:MM)
input string InpFimEntradas = WIN_FIM_PADRAO;       // Fim exclusivo em Brasília (HH:MM)
input int InpServidorMenosBrasiliaMin = 0;          // Hora do servidor menos Brasília, em minutos
input double InpDistancia = WIN_DISTANCIA_PADRAO;   // Distância da abertura em pontos do índice
input double InpAlvo = 50.0;                       // Alvo em pontos do índice
input double InpStop = 400.0;                      // Stop em pontos do índice
input ulong InpMagicNumber = 950200;               // Magic Number da estratégia
input string InpHoraZeragem = "17:00";              // Encerramento a mercado em Brasília (HH:MM)

input group "Dias de entrada (Brasília)"
input bool InpOperarSegunda = true;                // Operar na segunda-feira
input bool InpOperarTerca = true;                  // Operar na terça-feira
input bool InpOperarQuarta = true;                 // Operar na quarta-feira
input bool InpOperarQuinta = true;                 // Operar na quinta-feira
input bool InpOperarSexta = true;                  // Operar na sexta-feira
input bool InpOperarSabado = false;                // Operar no sábado
input bool InpOperarDomingo = false;               // Operar no domingo

input group "Limites diários (moeda da conta)"
input double InpLimiteGanhoDiario = 0.0;           // Limite de ganho diário (0 desativa)
input double InpLimitePerdaDiaria = 0.0;           // Limite de perda diária (0 desativa)

const string PREFIXO_ORDEM = "WINScalp:";
const string COMENTARIO_ZERAGEM = "WINScalp-Zeragem";
WinSessao Sessao;
WinEmas Emas = {INVALID_HANDLE, INVALID_HANDLE, INVALID_HANDLE};
double TickPreco;
int HoraZeragem;
bool Netting;
bool Bolsa;
bool GraficoPorUltimo;
datetime BarraConcluida;
datetime DiaAbertura;
double PrecoAbertura;
datetime ReverCancelamento;
datetime ReverProtecao;
datetime ReverZeragem;
string ArquivoEnvio;
string ChaveLimiteDiario;
datetime DiaLimiteAtingido;
bool LimiteDiarioPorSalvar;
datetime ReverGravacaoLimite;
datetime DiaResultadoRealizado;
datetime ReverResultadoRealizado;
bool ResultadoRealizadoDisponivel;
double ResultadoRealizado;

bool DiaDeEntradaHabilitado(const datetime servidor)
  {
   MqlDateTime brasilia;
   if(!TimeToStruct(servidor - Sessao.servidor_menos_brasilia, brasilia))
      return false;

   switch(brasilia.day_of_week)
     {
      case SUNDAY:    return InpOperarDomingo;
      case MONDAY:    return InpOperarSegunda;
      case TUESDAY:   return InpOperarTerca;
      case WEDNESDAY: return InpOperarQuarta;
      case THURSDAY:  return InpOperarQuinta;
      case FRIDAY:    return InpOperarSexta;
      case SATURDAY:  return InpOperarSabado;
     }
   return false;
  }

bool Enviada(const uint codigo)
  {
   return codigo == TRADE_RETCODE_PLACED || codigo == TRADE_RETCODE_DONE ||
          codigo == TRADE_RETCODE_DONE_PARTIAL;
  }

bool Solicitar(MqlTradeRequest &pedido, MqlTradeResult &resultado, const string operacao, const bool checar)
  {
   ResetLastError();
   if(checar)
     {
      MqlTradeCheckResult verificacao = {};
      if(!OrderCheck(pedido, verificacao))
        {
         resultado.retcode = verificacao.retcode;
         PrintFormat("WIN Scalp | %s rejeitada em OrderCheck | código %u, erro %d, %s",
                     operacao, verificacao.retcode, GetLastError(), verificacao.comment);
         return false;
        }
      ResetLastError();
     }

   const bool enviada = OrderSend(pedido, resultado);
   if(enviada && Enviada(resultado.retcode))
      return true;
   PrintFormat("WIN Scalp | %s rejeitada em OrderSend | código %u, externo %d, erro %d, %s",
               operacao, resultado.retcode, resultado.retcode_external, GetLastError(), resultado.comment);
   return false;
  }

bool VolumeValido()
  {
   const double minimo = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   const double maximo = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   const double passo = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   if(!MathIsValidNumber(InpVolume) || passo <= 0)
      return false;
   const double tolerancia = passo * 1e-7;
   const double alinhado = MathRound(InpVolume / passo) * passo;
   return InpVolume >= minimo - tolerancia && InpVolume <= maximo + tolerancia &&
          MathAbs(InpVolume - alinhado) <= tolerancia;
  }

bool OrdemDaEstrategia()
  {
   return OrderGetString(ORDER_SYMBOL) == _Symbol && (ulong)OrderGetInteger(ORDER_MAGIC) == InpMagicNumber;
  }

bool PosicaoDaEstrategia()
  {
   return PositionGetString(POSITION_SYMBOL) == _Symbol &&
          (ulong)PositionGetInteger(POSITION_MAGIC) == InpMagicNumber;
  }

bool ExisteBloqueio()
  {
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      if(PositionGetTicket(i) != 0 && PositionGetString(POSITION_SYMBOL) == _Symbol &&
         (Netting || PosicaoDaEstrategia()))
         return true;
     }
   for(int i = OrdersTotal() - 1; i >= 0; i--)
     {
      if(OrderGetTicket(i) != 0 && OrderGetString(ORDER_SYMBOL) == _Symbol &&
         (Netting || OrdemDaEstrategia()))
         return true;
     }
   return false;
  }

double PrecoDeValidacao(const MqlTick &cotacao, const bool comprar)
  {
   if(Bolsa && cotacao.last > 0)
      return cotacao.last;
   return comprar ? cotacao.ask : cotacao.bid;
  }

bool ProtecaoDistante(const WinDirecao direcao, const double preco, const double sl, const double tp,
                      const double minimo)
  {
   const double risco = direcao * (preco - sl);
   const double ganho = direcao * (tp - preco);
   const double tolerancia = TickPreco * 1e-7;
   return preco > 0 && sl > 0 && tp > 0 && risco > 0 && ganho > 0 &&
          risco + tolerancia >= minimo && ganho + tolerancia >= minimo;
  }

datetime FimRegistrado(const string comentario)
  {
   if(StringFind(comentario, PREFIXO_ORDEM) != 0)
      return 0;
   return (datetime)StringToInteger(StringSubstr(comentario, StringLen(PREFIXO_ORDEM)));
  }

datetime FimOrdemSelecionada()
  {
   const datetime registrado = FimRegistrado(OrderGetString(ORDER_COMMENT));
   const datetime criada = (datetime)OrderGetInteger(ORDER_TIME_SETUP);
   // O prazo gravado no envio identifica o candle original, inclusive após reinício.
   const datetime referencia = registrado > 0 ? registrado - 1 : criada;
   const datetime barra = referencia - referencia % WIN_M5_SEGUNDOS;
   datetime fim = referencia > 0 ? WinFimGatilho(Sessao, barra) : 0;
   if(registrado > 0 && registrado < fim)
      fim = registrado;

   // Somente SPECIFIED representa um instante exato. Os modos diários ficam
   // sujeitos à validade do pregão no servidor e ao prazo do candle no EA.
   if(OrderGetInteger(ORDER_TYPE_TIME) == ORDER_TIME_SPECIFIED)
     {
      const datetime servidor = (datetime)OrderGetInteger(ORDER_TIME_EXPIRATION);
      if(servidor > 0 && (fim == 0 || servidor < fim))
         fim = servidor;
     }
   return fim;
  }

void CancelarPendencia(const ulong ticket, const string motivo)
  {
   MqlTradeRequest pedido = {};
   MqlTradeResult resultado = {};
   pedido.action = TRADE_ACTION_REMOVE;
   pedido.symbol = _Symbol;
   pedido.magic = InpMagicNumber;
   pedido.order = ticket;
   if(!Solicitar(pedido, resultado, StringFormat("remoção da pendente #%I64u", ticket), false))
      return;
   PrintFormat("WIN Scalp | pendente #%I64u removida | %s", ticket, motivo);
  }

bool EntradasExclusivasDaEstrategia(const ulong identificador)
  {
   if(!HistorySelectByPosition(identificador))
      return false;
   bool entrada_propria = false;
   for(int i = HistoryDealsTotal() - 1; i >= 0; i--)
     {
      const ulong negocio = HistoryDealGetTicket(i);
      if(negocio == 0)
         return false;
      const ENUM_DEAL_ENTRY entrada = (ENUM_DEAL_ENTRY)HistoryDealGetInteger(negocio, DEAL_ENTRY);
      if(entrada != DEAL_ENTRY_IN && entrada != DEAL_ENTRY_INOUT)
         continue;
      const ENUM_DEAL_TYPE tipo = (ENUM_DEAL_TYPE)HistoryDealGetInteger(negocio, DEAL_TYPE);
      if(tipo != DEAL_TYPE_BUY && tipo != DEAL_TYPE_SELL)
         continue;
      if((ulong)HistoryDealGetInteger(negocio, DEAL_MAGIC) != InpMagicNumber)
         return false;
      entrada_propria = true;
     }
   return entrada_propria;
  }

bool LimitesDiariosConfigurados()
  {
   return InpLimiteGanhoDiario > 0 || InpLimitePerdaDiaria > 0;
  }

datetime DataBrasilia(const datetime agora)
  {
   return WinDia(agora, Sessao) - Sessao.servidor_menos_brasilia;
  }

bool LimiteDiarioAtingido(const datetime agora)
  {
   const datetime dia = DataBrasilia(agora);
   if(DiaLimiteAtingido == dia)
      return true;
   double dia_gravado;
   if(ChaveLimiteDiario != "" && GlobalVariableGet(ChaveLimiteDiario, dia_gravado) && dia_gravado == (double)dia)
     {
      DiaLimiteAtingido = dia;
      LimiteDiarioPorSalvar = false;
      return true;
     }
   return false;
  }

void SalvarLimiteDiario(const datetime agora)
  {
   if(!LimiteDiarioPorSalvar || agora < ReverGravacaoLimite)
      return;
   ResetLastError();
   if(GlobalVariableSet(ChaveLimiteDiario, (double)DiaLimiteAtingido) == 0)
     {
      ReverGravacaoLimite = agora + 5;
      Print("WIN Scalp | falha ao salvar o bloqueio diário no terminal. Erro ", GetLastError());
      return;
     }
   GlobalVariablesFlush();
   LimiteDiarioPorSalvar = false;
  }

struct SaidaExterna
  {
   ulong posicao;
   double resultado;
  };

bool CalcularResultadoRealizado(const datetime dia, const datetime agora, double &resultado)
  {
   if(!HistorySelect(dia, (datetime)MathMax(agora, TimeCurrent())))
      return false;

   resultado = 0.0;
   SaidaExterna saidas[];
   const int total = HistoryDealsTotal();
   for(int i = 0; i < total; i++)
     {
      const ulong negocio = HistoryDealGetTicket(i);
      if(negocio == 0)
         return false;
      if(HistoryDealGetString(negocio, DEAL_SYMBOL) != _Symbol)
         continue;

      const double valor = HistoryDealGetDouble(negocio, DEAL_PROFIT) +
                           HistoryDealGetDouble(negocio, DEAL_SWAP) +
                           HistoryDealGetDouble(negocio, DEAL_COMMISSION) +
                           HistoryDealGetDouble(negocio, DEAL_FEE);
      if((ulong)HistoryDealGetInteger(negocio, DEAL_MAGIC) == InpMagicNumber)
         resultado += valor;
      else if(valor != 0.0)
        {
         const ulong posicao = (ulong)HistoryDealGetInteger(negocio, DEAL_POSITION_ID);
         const ENUM_DEAL_ENTRY entrada = (ENUM_DEAL_ENTRY)HistoryDealGetInteger(negocio, DEAL_ENTRY);
         if(posicao == 0 || (entrada != DEAL_ENTRY_OUT && entrada != DEAL_ENTRY_OUT_BY))
            continue;
         const int indice = ArraySize(saidas);
         if(ArrayResize(saidas, indice + 1, 16) != indice + 1)
            return false;
         saidas[indice].posicao = posicao;
         saidas[indice].resultado = valor;
        }
     }

   // HistorySelectByPosition altera a lista de negócios. Consulte as saídas manuais após percorrer o dia.
   for(int i = 0; i < ArraySize(saidas); i++)
      if(EntradasExclusivasDaEstrategia(saidas[i].posicao))
         resultado += saidas[i].resultado;
   return MathIsValidNumber(resultado);
  }

bool AtualizarLimiteDiario(const datetime agora)
  {
   if(LimiteDiarioAtingido(agora))
     {
      SalvarLimiteDiario(agora);
      return true;
     }
   if(!LimitesDiariosConfigurados())
      return false;

   const datetime dia = WinDia(agora, Sessao);
   if(DiaResultadoRealizado != dia || agora >= ReverResultadoRealizado)
     {
      DiaResultadoRealizado = dia;
      ResultadoRealizadoDisponivel = CalcularResultadoRealizado(dia, agora, ResultadoRealizado);
      ReverResultadoRealizado = agora + (ResultadoRealizadoDisponivel ? 5 : 1);
     }
   if(!ResultadoRealizadoDisponivel)
      return false;

   double resultado = ResultadoRealizado;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      if(PositionGetTicket(i) == 0 || !PosicaoDaEstrategia())
         continue;
      if(Netting && !EntradasExclusivasDaEstrategia((ulong)PositionGetInteger(POSITION_IDENTIFIER)))
         continue;
      resultado += PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP);
     }
   const int casas = (int)AccountInfoInteger(ACCOUNT_CURRENCY_DIGITS);
   resultado = NormalizeDouble(resultado, casas);
   const bool atingiu_ganho = InpLimiteGanhoDiario > 0 && resultado >= InpLimiteGanhoDiario;
   const bool atingiu_perda = InpLimitePerdaDiaria > 0 && resultado <= -InpLimitePerdaDiaria;
   if(!atingiu_ganho && !atingiu_perda)
      return false;

   DiaLimiteAtingido = DataBrasilia(agora);
   LimiteDiarioPorSalvar = ChaveLimiteDiario != "";
   ReverGravacaoLimite = 0;
   SalvarLimiteDiario(agora);
   PrintFormat("WIN Scalp | limite diário de %s atingido | resultado %.*f %s | novas entradas bloqueadas até o próximo dia em Brasília",
               atingiu_ganho ? "ganho" : "perda", casas, resultado, AccountInfoString(ACCOUNT_CURRENCY));
   return true;
  }

void ConferirProtecao(const ulong ticket, const datetime agora)
  {
   const WinDirecao direcao = PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY ? WIN_COMPRA : WIN_VENDA;
   const double entrada = PositionGetDouble(POSITION_PRICE_OPEN);
   double sl, tp;
   WinProtecao(entrada, direcao, InpAlvo, InpStop, TickPreco, _Digits, sl, tp);
   if(MathAbs(PositionGetDouble(POSITION_SL) - sl) < TickPreco * 1e-7 &&
      MathAbs(PositionGetDouble(POSITION_TP) - tp) < TickPreco * 1e-7)
      return;

   if(agora < ReverProtecao)
      return;
   ReverProtecao = agora + 5;
   const ulong id = (ulong)PositionGetInteger(POSITION_IDENTIFIER);
   const long atualizacao = PositionGetInteger(POSITION_TIME_UPDATE_MSC);
   if(Netting && !EntradasExclusivasDaEstrategia(id))
     {
      PrintFormat("WIN Scalp | posição #%I64u sem ajuste: histórico netting indisponível ou com entrada de outro Magic", ticket);
      return;
     }

   MqlTick cotacao;
   if(!SymbolInfoTick(_Symbol, cotacao))
      return;
   const double referencia = PrecoDeValidacao(cotacao, direcao == WIN_VENDA);
   const long stops = SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL);
   const long freeze = SymbolInfoInteger(_Symbol, SYMBOL_TRADE_FREEZE_LEVEL);
   if(!ProtecaoDistante(direcao, referencia, sl, tp, MathMax(stops, freeze) * _Point))
     {
      PrintFormat("WIN Scalp | posição #%I64u | ajuste aguardando distância válida | entrada %.*f, SL %.*f, TP %.*f",
                  ticket, _Digits, entrada, _Digits, sl, _Digits, tp);
      return;
     }

   // Releitura evita enviar a proteção calculada para uma posição que mudou durante a consulta.
   if(!PositionSelectByTicket(ticket) || !PosicaoDaEstrategia() ||
      PositionGetInteger(POSITION_TIME_UPDATE_MSC) != atualizacao)
      return;
   MqlTradeRequest pedido = {};
   MqlTradeResult resultado = {};
   pedido.action = TRADE_ACTION_SLTP;
   pedido.symbol = _Symbol;
   pedido.magic = InpMagicNumber;
   pedido.position = ticket;
   pedido.sl = sl;
   pedido.tp = tp;
   if(Solicitar(pedido, resultado, StringFormat("proteção da posição #%I64u", ticket), false))
      PrintFormat("WIN Scalp | posição #%I64u ajustada pela execução %.*f | SL %.*f | TP %.*f",
                  ticket, _Digits, entrada, _Digits, sl, _Digits, tp);
  }

bool ZeragemEmCurso(const ulong identificador)
  {
   for(int i = OrdersTotal() - 1; i >= 0; i--)
     {
      if(OrderGetTicket(i) == 0 || !OrdemDaEstrategia())
         continue;
      const ENUM_ORDER_TYPE tipo = (ENUM_ORDER_TYPE)OrderGetInteger(ORDER_TYPE);
      const ulong id = (ulong)OrderGetInteger(ORDER_POSITION_ID);
      if((tipo == ORDER_TYPE_BUY || tipo == ORDER_TYPE_SELL) && (id == 0 || id == identificador))
         return true;
     }
   return false;
  }

void ZerarPosicao(const ulong ticket)
  {
   const ulong id = (ulong)PositionGetInteger(POSITION_IDENTIFIER);
   const long atualizacao = PositionGetInteger(POSITION_TIME_UPDATE_MSC);
   if(ZeragemEmCurso(id))
      return;
   if(Netting && !EntradasExclusivasDaEstrategia(id))
     {
      PrintFormat("WIN Scalp | zeragem da posição #%I64u aguardando confirmação de posição exclusiva no netting.", ticket);
      return;
     }
   if(!PositionSelectByTicket(ticket) || !PosicaoDaEstrategia() ||
      PositionGetInteger(POSITION_TIME_UPDATE_MSC) != atualizacao)
      return;

   MqlTradeRequest pedido = {};
   MqlTradeResult resultado = {};
   pedido.action = TRADE_ACTION_DEAL;
   pedido.symbol = _Symbol;
   pedido.magic = InpMagicNumber;
   pedido.position = ticket;
   pedido.type = PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY ? ORDER_TYPE_SELL : ORDER_TYPE_BUY;
   pedido.volume = MathMin(PositionGetDouble(POSITION_VOLUME), SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX));
   pedido.comment = COMENTARIO_ZERAGEM;

   const ENUM_SYMBOL_TRADE_EXECUTION modo = (ENUM_SYMBOL_TRADE_EXECUTION)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_EXEMODE);
   pedido.type_filling = ORDER_FILLING_FOK;
   if(modo == SYMBOL_TRADE_EXECUTION_INSTANT || modo == SYMBOL_TRADE_EXECUTION_REQUEST)
     {
      MqlTick cotacao;
      if(!SymbolInfoTick(_Symbol, cotacao))
         return;
      pedido.price = pedido.type == ORDER_TYPE_BUY ? cotacao.ask : cotacao.bid;
      if(pedido.price <= 0)
         return;
      pedido.deviation = (ulong)MathCeil(TickPreco / _Point);
     }
   else
     {
      const long execucoes = SymbolInfoInteger(_Symbol, SYMBOL_FILLING_MODE);
      if((execucoes & SYMBOL_FILLING_IOC) != 0)
         pedido.type_filling = ORDER_FILLING_IOC;
      else if((execucoes & SYMBOL_FILLING_FOK) == 0 && modo == SYMBOL_TRADE_EXECUTION_EXCHANGE)
         pedido.type_filling = ORDER_FILLING_RETURN;
     }

   if(Solicitar(pedido, resultado, StringFormat("zeragem a mercado da posição #%I64u", ticket), false))
      PrintFormat("WIN Scalp | zeragem a mercado solicitada para a posição #%I64u | ordem #%I64u | volume %.8f",
                  ticket, resultado.order, pedido.volume);
  }

void ReconciliarPendencias(const datetime agora, const bool ha_posicao, const bool limite_diario)
  {
   if(agora < ReverCancelamento)
      return;
   const bool dia_habilitado = DiaDeEntradaHabilitado(agora);
   for(int i = OrdersTotal() - 1; i >= 0; i--)
     {
      const ulong ticket = OrderGetTicket(i);
      if(ticket == 0 || !OrdemDaEstrategia())
         continue;
      const ENUM_ORDER_TYPE tipo = (ENUM_ORDER_TYPE)OrderGetInteger(ORDER_TYPE);
      if(tipo != ORDER_TYPE_BUY_STOP && tipo != ORDER_TYPE_SELL_STOP)
         continue;

      string motivo;
      if(limite_diario)
         motivo = "limite diário atingido";
      else if(ha_posicao)
         motivo = "posição existente no símbolo";
      else if(!dia_habilitado)
         motivo = "dia da semana desabilitado";
      else
        {
         const datetime fim = FimOrdemSelecionada();
         if(agora < fim)
            continue;
         motivo = fim > 0 ? "fim da validade às " + TimeToString(fim, TIME_DATE | TIME_SECONDS) + " (servidor)"
                          : "prazo indisponível na ordem";
        }
      CancelarPendencia(ticket, motivo);
      ReverCancelamento = agora + 1;
     }
  }

void Reconciliar(const datetime agora)
  {
   if(agora <= 0)
      return;
   const bool limite_diario = AtualizarLimiteDiario(agora);
   if(limite_diario)
      ReconciliarPendencias(agora, false, true);

   bool ha_posicao = false;
   const bool pode_tentar_zeragem = agora >= ReverZeragem;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      const ulong ticket = PositionGetTicket(i);
      if(ticket == 0 || PositionGetString(POSITION_SYMBOL) != _Symbol)
         continue;
      if(PosicaoDaEstrategia())
        {
         ha_posicao = true;
         const datetime abertura = (datetime)PositionGetInteger(POSITION_TIME);
         // O prazo do pregão da abertura continua vencido após a virada do dia.
         if(!limite_diario && agora < WinDia(abertura, Sessao) + HoraZeragem)
            ConferirProtecao(ticket, agora);
         else if(pode_tentar_zeragem)
           {
            ReverZeragem = agora + 5;
            ZerarPosicao(ticket);
           }
        }
      else if(Netting)
         ha_posicao = true;
     }

   if(!limite_diario)
      ReconciliarPendencias(agora, ha_posicao, false);
  }

bool EnviarPendente(const WinGatilho &gatilho, const MqlTick &cotacao)
  {
   const bool compra = gatilho.direcao == WIN_COMPRA;
   const long modos = SymbolInfoInteger(_Symbol, SYMBOL_ORDER_MODE);
   const ENUM_SYMBOL_TRADE_MODE negociacao = (ENUM_SYMBOL_TRADE_MODE)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_MODE);
   if((modos & SYMBOL_ORDER_STOP) == 0 || (modos & SYMBOL_ORDER_SL) == 0 || (modos & SYMBOL_ORDER_TP) == 0 ||
      (negociacao != SYMBOL_TRADE_MODE_FULL &&
       negociacao != (compra ? SYMBOL_TRADE_MODE_LONGONLY : SYMBOL_TRADE_MODE_SHORTONLY)))
     {
      Print("WIN Scalp | pendente rejeitada: o símbolo não aceita ordem stop com SL/TP nesta direção.");
      return false;
     }

   const double referencia = PrecoDeValidacao(cotacao, compra);
   const double minimo = SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL) * _Point;
   const double distancia_mercado = gatilho.direcao * (gatilho.nivel - referencia);
   const double piso = SymbolInfoDouble(_Symbol, SYMBOL_SESSION_PRICE_LIMIT_MIN);
   const double teto = SymbolInfoDouble(_Symbol, SYMBOL_SESSION_PRICE_LIMIT_MAX);
   if(referencia <= 0 || distancia_mercado <= 0 || distancia_mercado + TickPreco * 1e-7 < minimo ||
      (piso > 0 && gatilho.nivel < piso) || (teto > 0 && gatilho.nivel > teto))
     {
      PrintFormat("WIN Scalp | pendente rejeitada: nível %.*f inválido para a cotação %.*f, distância mínima %.*f ou limite da sessão.",
                  _Digits, gatilho.nivel, _Digits, referencia, _Digits, minimo);
      return false;
     }

   MqlTradeRequest pedido = {};
   pedido.action = TRADE_ACTION_PENDING;
   pedido.symbol = _Symbol;
   pedido.magic = InpMagicNumber;
   pedido.type = compra ? ORDER_TYPE_BUY_STOP : ORDER_TYPE_SELL_STOP;
   pedido.type_filling = ORDER_FILLING_RETURN;
   pedido.volume = InpVolume;
   pedido.price = gatilho.nivel;
   WinProtecao(pedido.price, gatilho.direcao, InpAlvo, InpStop, TickPreco, _Digits, pedido.sl, pedido.tp);
   if(!ProtecaoDistante(gatilho.direcao, pedido.price, pedido.sl, pedido.tp, minimo))
     {
      PrintFormat("WIN Scalp | pendente rejeitada: SL/TP iniciais fora do lado ou da distância mínima (%.*f).",
                  _Digits, minimo);
      return false;
     }

   const long expiracoes = SymbolInfoInteger(_Symbol, SYMBOL_EXPIRATION_MODE);
   const string operacao = StringFormat("pendente %s no nível %.*f", EnumToString(pedido.type), _Digits, pedido.price);
   pedido.comment = PREFIXO_ORDEM + IntegerToString(gatilho.fim);
   MqlTradeResult resultado = {};
   bool enviada = false;
   const datetime agora = WinAgora();
   if(agora >= gatilho.fim || LimiteDiarioAtingido(agora))
      return false;
   if((expiracoes & SYMBOL_EXPIRATION_SPECIFIED) != 0)
     {
      pedido.type_time = ORDER_TIME_SPECIFIED;
      pedido.expiration = gatilho.fim;
      enviada = Solicitar(pedido, resultado, operacao, true);
      if(!enviada && resultado.retcode != TRADE_RETCODE_INVALID_EXPIRATION)
         return false;
     }

   if(!enviada)
     {
      pedido.expiration = 0;
      if((expiracoes & SYMBOL_EXPIRATION_GTC) != 0)
         pedido.type_time = ORDER_TIME_GTC;
      else if((expiracoes & SYMBOL_EXPIRATION_DAY) != 0)
         pedido.type_time = ORDER_TIME_DAY;
      else if((expiracoes & SYMBOL_EXPIRATION_SPECIFIED_DAY) != 0)
        {
         pedido.type_time = ORDER_TIME_SPECIFIED_DAY;
         pedido.expiration = gatilho.fim;
        }
      else
        {
         Print("WIN Scalp | pendente rejeitada: sem modo de expiração alternativo aceito pelo símbolo.");
         return false;
        }
      const datetime reenvio = WinAgora();
      if(reenvio >= gatilho.fim || LimiteDiarioAtingido(reenvio) || !Solicitar(pedido, resultado, operacao, true))
         return false;
     }

   PrintFormat("WIN Scalp | %s #%I64u | válida até %s (servidor) | %s%s",
               operacao, resultado.order, TimeToString(gatilho.fim, TIME_DATE | TIME_SECONDS),
               EnumToString(pedido.type_time), pedido.type_time == ORDER_TIME_SPECIFIED ? "" : " + relógio do EA");
   return true;
  }

void EnviarUmaVez(const datetime barra, const WinGatilho &gatilho, const MqlTick &cotacao)
  {
   if(MQLInfoInteger(MQL_TESTER))
     {
      EnviarPendente(gatilho, cotacao);
      return;
     }

   // A abertura exclusiva coordena instâncias com o mesmo símbolo e Magic neste terminal.
   ResetLastError();
   const int arquivo = FileOpen(ArquivoEnvio, FILE_READ | FILE_WRITE | FILE_BIN);
   if(arquivo == INVALID_HANDLE)
     {
      Print("WIN Scalp | envio bloqueado pelo registro de deduplicação. Erro ", GetLastError());
      return;
     }
   const datetime ultimo = FileSize(arquivo) >= 8 ? (datetime)FileReadLong(arquivo) : 0;
   if(ultimo < barra && !ExisteBloqueio())
     {
      FileSeek(arquivo, 0, SEEK_SET);
      if(FileWriteLong(arquivo, (long)barra) == 8)
        {
         FileFlush(arquivo);
         EnviarPendente(gatilho, cotacao);
        }
      else
         Print("WIN Scalp | envio bloqueado: falha ao registrar o candle. Erro ", GetLastError());
     }
   FileClose(arquivo);
  }

void AvaliarEntrada()
  {
   const datetime agora = TimeCurrent();
   if(agora <= 0 || LimiteDiarioAtingido(agora) ||
      (LimitesDiariosConfigurados() && (!ResultadoRealizadoDisponivel || DiaResultadoRealizado != WinDia(agora, Sessao))))
      return;
   if(agora < BarraConcluida + WIN_M5_SEGUNDOS)
      return;
   MqlRates barras[3];
   if(CopyRates(_Symbol, PERIOD_M5, 0, 3, barras) != 3)
      return;
   const datetime barra = barras[2].time;
   if(BarraConcluida == 0)
     {
      BarraConcluida = barra;
      return;
     }
   if(barra <= BarraConcluida)
      return;
   datetime inicio, fim;
   if(!DiaDeEntradaHabilitado(barra) ||
      !WinJanelaGatilho(Sessao, barras[1].time, barra, inicio, fim) || agora >= fim)
     {
      BarraConcluida = barra;
      return;
     }
   if(agora < inicio)
      return;
   if(ExisteBloqueio() || barras[1].time < WinDia(barra, Sessao) + WIN_ABERTURA_SEGUNDOS)
     {
      BarraConcluida = barra;
      return;
     }

   const datetime dia = WinDia(barra, Sessao);
   if(DiaAbertura != dia)
     {
      MqlRates abertura;
      if(!WinLerAbertura(dia, barras[1].time, abertura))
         return;
      DiaAbertura = dia;
      PrecoAbertura = abertura.open;
     }

   double rapida[1], media[1], lenta[1];
   if(BarsCalculated(Emas.lenta) <= WIN_EMA_LENTA ||
      CopyBuffer(Emas.rapida, 0, 1, 1, rapida) != 1 ||
      CopyBuffer(Emas.media, 0, 1, 1, media) != 1 ||
      CopyBuffer(Emas.lenta, 0, 1, 1, lenta) != 1)
      return;
   WinGatilho gatilho;
   BarraConcluida = barra;
   if(WinPrepararGatilho(Sessao, barras[1].time, barra, barras[1].close, barras[1].high, barras[1].low,
                         barras[0].high, barras[0].low, rapida[0], media[0], lenta[0], PrecoAbertura,
                         TickPreco, _Digits, gatilho) == WIN_SEM_SINAL)
      return;

   MqlTick cotacao;
   if(!SymbolInfoTick(_Symbol, cotacao) || cotacao.time < inicio || cotacao.time >= fim)
      return;
   if(WinTocou(gatilho, barras[2].high, barras[2].low) &&
      (inicio == barra || WinTocouNosTicks(gatilho, cotacao.time_msc, GraficoPorUltimo)))
     {
      PrintFormat("WIN Scalp | pendente descartada: o gráfico já tocou o nível %.*f no candle de entrada.",
                  _Digits, gatilho.nivel);
      return;
     }
   EnviarUmaVez(barra, gatilho, cotacao);
  }

int OnInit()
  {
   if(_Period != PERIOD_M5)
     {
      Print("WIN Scalp Robô: use um gráfico M5.");
      return INIT_FAILED;
     }
   if(!WinConfigurarSessao(InpInicioEntradas, InpFimEntradas, InpServidorMenosBrasiliaMin, InpDistancia, Sessao) ||
      !MathIsValidNumber(InpAlvo) || InpAlvo <= 0 || !MathIsValidNumber(InpStop) || InpStop <= 0 ||
      InpMagicNumber == 0)
     {
      Print("WIN Scalp Robô: revise os horários HH:MM, o fuso em minutos, as distâncias e o Magic maior que zero. ",
            "O início é a partir de 09:00 e o fim é no mesmo dia.");
      return INIT_PARAMETERS_INCORRECT;
     }
   if(!MathIsValidNumber(InpLimiteGanhoDiario) || InpLimiteGanhoDiario < 0 ||
      !MathIsValidNumber(InpLimitePerdaDiaria) || InpLimitePerdaDiaria < 0)
     {
      Print("WIN Scalp Robô: informe limites diários positivos ou use 0 para desativar cada limite.");
      return INIT_PARAMETERS_INCORRECT;
     }
   HoraZeragem = WinHoraEmSegundos(InpHoraZeragem);
   if(HoraZeragem <= Sessao.inicio)
     {
      Print("WIN Scalp Robô: informe a zeragem em HH:MM, após o início das entradas, no mesmo dia.");
      return INIT_PARAMETERS_INCORRECT;
     }
   Sessao.fim = MathMin(Sessao.fim, HoraZeragem);
   if(!VolumeValido())
     {
      PrintFormat("WIN Scalp Robô: volume %.8f inválido para %s (mínimo %.8f, máximo %.8f, passo %.8f).",
                  InpVolume, _Symbol, SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN),
                  SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX), SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP));
      return INIT_PARAMETERS_INCORRECT;
     }

   TickPreco = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   const ENUM_SYMBOL_CALC_MODE calculo = (ENUM_SYMBOL_CALC_MODE)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_CALC_MODE);
   Bolsa = calculo == SYMBOL_CALC_MODE_EXCH_FUTURES || calculo == SYMBOL_CALC_MODE_EXCH_FUTURES_FORTS ||
           calculo == SYMBOL_CALC_MODE_EXCH_STOCKS || calculo == SYMBOL_CALC_MODE_EXCH_STOCKS_MOEX ||
           SymbolInfoInteger(_Symbol, SYMBOL_TRADE_EXEMODE) == SYMBOL_TRADE_EXECUTION_EXCHANGE;
   GraficoPorUltimo = SymbolInfoInteger(_Symbol, SYMBOL_CHART_MODE) == SYMBOL_CHART_MODE_LAST;
   Netting = AccountInfoInteger(ACCOUNT_MARGIN_MODE) != ACCOUNT_MARGIN_MODE_RETAIL_HEDGING;
   if(TickPreco <= 0 || !Emas.Criar())
     {
      Print("WIN Scalp Robô: não foi possível carregar o tamanho de tick ou as EMAs.");
      return INIT_FAILED;
     }

   ArquivoEnvio = StringFormat("WINScalp_%s_%I64d_%s_%I64u.bin", AccountInfoString(ACCOUNT_SERVER),
                              AccountInfoInteger(ACCOUNT_LOGIN), _Symbol, InpMagicNumber);
   if(!MQLInfoInteger(MQL_TESTER))
     {
      // Usa a mesma identificação por conta, servidor, símbolo e Magic do registro de envio.
      // O hash mantém o nome dentro do limite das variáveis globais do terminal.
      ulong chave = 14695981039346656037;
      for(int i = 0; i < StringLen(ArquivoEnvio); i++)
        {
         chave ^= StringGetCharacter(ArquivoEnvio, i);
         chave *= 1099511628211;
        }
      ChaveLimiteDiario = StringFormat("WINScalp.LimiteDiario.%I64u", chave);
     }
   // Ao conectar ou reiniciar, mantém as ordens existentes e espera um candle novo para enviar.
   BarraConcluida = iTime(_Symbol, PERIOD_M5, 0);
   if(!EventSetTimer(1))
     {
      Print("WIN Scalp Robô: falha ao iniciar o relógio de contingência. Erro ", GetLastError());
      return INIT_FAILED;
     }
   Reconciliar(WinAgora());
   return INIT_SUCCEEDED;
  }

void OnDeinit(const int motivo)
  {
   EventKillTimer();
   Emas.Liberar();
  }

void OnTick()
  {
   Reconciliar(WinAgora());
   AvaliarEntrada();
  }

void OnTimer()
  {
   Reconciliar(WinAgora());
  }

void OnTrade()
  {
   if(LimitesDiariosConfigurados())
      Reconciliar(WinAgora());
  }

void OnTradeTransaction(const MqlTradeTransaction &transacao, const MqlTradeRequest &pedido,
                        const MqlTradeResult &resultado)
  {
   if(transacao.type == TRADE_TRANSACTION_DEAL_ADD || transacao.type == TRADE_TRANSACTION_DEAL_UPDATE ||
      transacao.type == TRADE_TRANSACTION_DEAL_DELETE)
      ReverResultadoRealizado = 0;

   if(transacao.type == TRADE_TRANSACTION_HISTORY_ADD && transacao.symbol == _Symbol &&
      transacao.order_state == ORDER_STATE_REJECTED && HistoryOrderSelect(transacao.order) &&
      (ulong)HistoryOrderGetInteger(transacao.order, ORDER_MAGIC) == InpMagicNumber)
      PrintFormat("WIN Scalp | ordem #%I64u rejeitada na ativação pelo servidor.", transacao.order);

   if(transacao.type != TRADE_TRANSACTION_DEAL_ADD || transacao.symbol != _Symbol ||
      !HistoryDealSelect(transacao.deal) ||
      (ulong)HistoryDealGetInteger(transacao.deal, DEAL_MAGIC) != InpMagicNumber)
      return;
   const ENUM_DEAL_ENTRY entrada = (ENUM_DEAL_ENTRY)HistoryDealGetInteger(transacao.deal, DEAL_ENTRY);
   if(entrada == DEAL_ENTRY_OUT && HistoryOrderSelect(transacao.order) &&
      HistoryOrderGetString(transacao.order, ORDER_COMMENT) == COMENTARIO_ZERAGEM)
      PrintFormat("WIN Scalp | zeragem executada da posição #%I64u | preço %.*f | volume %.8f",
                  transacao.position, _Digits, transacao.price, transacao.volume);
   if(entrada != DEAL_ENTRY_IN && entrada != DEAL_ENTRY_INOUT)
      return;

   PrintFormat("WIN Scalp | execução #%I64u da ordem #%I64u | preço %.*f | volume %.8f",
               transacao.deal, transacao.order, _Digits, transacao.price, transacao.volume);
   const datetime executada = (datetime)HistoryDealGetInteger(transacao.deal, DEAL_TIME);
   if(HistoryOrderSelect(transacao.order))
     {
      const datetime fim = FimRegistrado(HistoryOrderGetString(transacao.order, ORDER_COMMENT));
      if(fim > 0 && executada >= fim)
         PrintFormat("WIN Scalp | execução #%I64u chegou após o fim da validade local.", transacao.deal);
     }
   ReverProtecao = 0;
   ReverCancelamento = 0;
   Reconciliar(WinAgora());
  }
