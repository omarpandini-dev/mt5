#property version           "1.03"
#property description       "Diagnóstico amostral de negócios, agressão, histórico e book de WDO e DOL"
#property indicator_chart_window
#property indicator_buffers 0
#property indicator_plots   0

#include "OrderFlow.mqh"

enum Familia { FamiliaAutomatica, FamiliaWDO, FamiliaDOL };
enum Sessao { SessaoDesconhecida, SessaoAberta, SessaoFechada };
enum Capacidade { Aguardando, Sincronizando, Fechado, Desconectado, Insuficiente, Parcial, Completo };
enum EstadoHistorico { HistAguardando, HistSincronizando, HistParcial, HistDisponivel, HistVazio, HistIndisponivel, HistErro };


input group "Contrato"
input string         SimboloMonitorado = "";
input Familia        FamiliaManual = FamiliaAutomatica;
input group "Motor de negócios"
input int TimerMs=50;
input int LoteInicial=2048;
input int LoteMaximo=32768;
input int SobreposicaoMs=2000;
input int BlocoHistoricoSeg=30;
input int CapacidadeEventos=50000;
input int OrcamentoMs=10;
input int InicializacaoMin=0;
input group "Amostra e critérios"
input int            JanelaFrequenciaSeg = 10;
input int            ObservacaoMinSeg = 60;
input int            NegociosMin = 100;
input double         AgressorMinPct = 95.0;
input double         VolumeMinPct = 95.0;
input int            ProfundidadeMin = 5;
input int            SnapshotsMin = 5;
input double         SnapshotsMinPorSeg = 0.1;
input int            IntervalosHistoricosMin = 4;
input int            DesatualizadoSeg = 5;
input group "Painel"
input int            AtualizacaoPainelMs = 250;
input ENUM_BASE_CORNER PosicaoPainel = CORNER_RIGHT_UPPER;
input int            LarguraPainel = 680;
input int            TamanhoFonte = 9;
input string         FontePainel = "Segoe UI";
input bool           ExibirBook = true;
input int            NiveisExibidos = 5;
input bool           ExibirDiagnosticoHistorico = true;

#define LIM_BOOK   512
#define FATIAS_TAXA 3001

const color cor_fundo = C'11,17,28', cor_sec = C'19,29,43', cor_borda = C'51,65,85';
const color cor_texto = C'241,245,249', cor_secundaria = C'148,163,184';
const color cor_verde = C'34,197,94', cor_vermelha = C'239,68,68';
const color cor_amarela = C'250,204,21', cor_azul = C'56,189,248';

struct Taxas
  {
   ulong fatia;
   long paineis, eventos, snapshots, diferentes;
  };

struct Nivel
  {
   double preco, volume;
  };

struct LadoBook
  {
   Nivel niveis[LIM_BOOK];
   int quantidade;
   double total, maior, preco_maior;
  };

string simbolo, prefixo, descricao, corretora, servidor, familia_texto;
bool inicializado, conectado, sincronizado, origem_incerta, familia_manual, timer_ativo;
bool continuo_nome;
datetime vencimento, hora_servidor;
Sessao sessao = SessaoDesconhecida;
bool sessao_informada;
int digitos = -1, erro_cotacao;
double ponto, tick_size, tick_value, contrato, volume_min, passo_volume;
long profundidade_declarada = -1;
ulong proxima_revisao, proximo_painel, inicio_amostra, uptime_amostra, ultimo_ciclo;
ulong ultima_cotacao_local, ultima_atualizacao_local, ultimo_book_local;
long ultima_cotacao_msc;
bool cotacao_disponivel, cotacao_observada, atualizacao_observada;
bool leitura_cotacao_ok;
MqlTick cotacao, ultimo_negocio;
bool tem_negocio;
double ultimo_volume;
string fonte_ultimo_volume;

ConfigFluxo config;
COrderFlowEngine motor;
CHistoricoFluxo cobertura;
datetime inicio_local;
Taxas taxas[FATIAS_TAXA];

const int minutos_hist[4] = {1,5,15,60};
bool historico_solicitado;

LadoBook book_compra, book_venda, leitura_compra, leitura_venda;
bool subscrito, tentou_subscricao, leu_book, consultou_book, book_pendente, book_tem_valido;
bool book_atual, book_limitado, book_invalido;
int erro_add, erro_book, max_niveis;
long snapshots_total, diferentes_total;
ulong proxima_subscricao, proxima_leitura_book;
ulong proxima_amostra, proximo_ultimo_negocio;

bool minimizado;
int pagina, rolagem, linha, limite_linhas, linhas_anteriores;
int painel_x, painel_y, painel_w, painel_h, altura_linha;
int grafico_w, grafico_h;
bool canto_inferior;
string objetos[1024];
int quantidade_objetos;

void RegistrarTaxa(const ulong agora,const long paineis,const long eventos,const long snapshots,const long diferentes)
  {
   ulong fatia=agora/100;
   int indice=(int)(fatia%FATIAS_TAXA);
   if(taxas[indice].fatia!=fatia)
     {
      ZeroMemory(taxas[indice]);
      taxas[indice].fatia=fatia;
     }
   taxas[indice].paineis+=paineis;
   taxas[indice].eventos+=eventos;
   taxas[indice].snapshots+=snapshots;
   taxas[indice].diferentes+=diferentes;
  }

Taxas TaxasRecentes(const ulong agora)
  {
   Taxas soma={};
   ulong fatia=agora/100;
   int quantidade=JanelaFrequenciaSeg*10;
   for(int i=0;i<quantidade && (ulong)i<=fatia;i++)
     {
      ulong esperada=fatia-(ulong)i;
      int indice=(int)(esperada%FATIAS_TAXA);
      if(taxas[indice].fatia!=esperada)
         continue;
      soma.paineis+=taxas[indice].paineis;
      soma.eventos+=taxas[indice].eventos;
      soma.snapshots+=taxas[indice].snapshots;
      soma.diferentes+=taxas[indice].diferentes;
     }
   return soma;
  }

double SegundosTaxas(const ulong agora)
  {
   return MathMax(0.1,MathMin((double)JanelaFrequenciaSeg,(double)(agora-inicio_amostra)/1000.0));
  }

void CapturarTicks(const ulong agora)
  {
   motor.Atualizar(leitura_cotacao_ok ? cotacao.time_msc : 0,conectado,sincronizado,sessao==SessaoFechada,agora);
   if(motor.ultimo.valido)
     {
      ultimo_negocio=motor.ultimo.bruto;
      ultimo_volume=motor.ultimo.volume;
      tem_negocio=true;
      fonte_ultimo_volume=motor.ultimo.fonte==VolumeReal ? "volume_real" : "volume";
     }
  }

bool CasouContrato(const string nome,const int fim_raiz)
  {
   if(StringLen(nome)<fim_raiz+3 ||
      StringFind("FGHJKMNQUVXZ",StringSubstr(nome,fim_raiz,1))<0)
      return false;
   for(int i=fim_raiz+1;i<=fim_raiz+2;i++)
     {
      ushort c=StringGetCharacter(nome,i);
      if(c<'0' || c>'9')
         return false;
     }
   return true;
  }

bool CasouContinuo(const string nome,const int fim_raiz)
  {
   string resto=StringSubstr(nome,fim_raiz);
   if(resto=="")
      return true;
   ushort c=StringGetCharacter(resto,0);
   return c=='$' || c=='@' || c=='#' || c=='!' || c=='.' || c=='_' ||
          c=='-' || StringFind(resto,"CONT")==0 || StringFind(resto,"FUT")==0;
  }

Familia DetectarFamilia(const string nome,bool &continuo)
  {
   Familia encontrada=FamiliaAutomatica;
   bool contrato_nominal=false;
   for(int i=0;i+3<=StringLen(nome);i++)
     {
      string raiz=StringSubstr(nome,i,3);
      if(raiz!="WDO" && raiz!="DOL")
         continue;
      bool contrato_no_nome=CasouContrato(nome,i+3);
      if(!contrato_no_nome && !CasouContinuo(nome,i+3))
         continue;
      Familia candidata=raiz=="WDO" ? FamiliaWDO : FamiliaDOL;
      if(encontrada!=FamiliaAutomatica && encontrada!=candidata)
         return FamiliaAutomatica;
      encontrada=candidata;
      contrato_nominal=contrato_nominal || contrato_no_nome;
     }
   continuo=encontrada!=FamiliaAutomatica && !contrato_nominal;
   return encontrada;
  }

bool IdentificarContrato()
  {
   string nome=simbolo;
   StringToUpper(nome);
   Familia automatica=DetectarFamilia(nome,continuo_nome);
   if(FamiliaManual!=FamiliaAutomatica && automatica!=FamiliaAutomatica && FamiliaManual!=automatica)
      return false;
   familia_manual=FamiliaManual!=FamiliaAutomatica && automatica==FamiliaAutomatica;
   Familia selecionada=FamiliaManual==FamiliaAutomatica ? automatica : FamiliaManual;
   if(selecionada==FamiliaAutomatica)
      return false;
   familia_texto=selecionada==FamiliaWDO ? "WDO" : "DOL";
   return true;
  }

bool LerSessoes(const int dia,const long segundo,const bool anterior,bool &tem_horario)
  {
   datetime inicio, fim;
   for(uint i=0;i<32;i++)
     {
      if(!SymbolInfoSessionTrade(simbolo,(ENUM_DAY_OF_WEEK)dia,i,inicio,fim))
         break;
      tem_horario=true;
      long de=(long)inicio%86400, ate=(long)fim%86400;
      if(de==ate)
        {
         if(!anterior && fim>inicio)
            return true;
         continue;
        }
      if(anterior)
        {
         if(ate<de && segundo<ate)
            return true;
        }
      else if(segundo>=de && (ate<de || segundo<ate))
         return true;
     }
   return false;
  }

Sessao SessaoAtual()
  {
   if(!conectado || !sincronizado || hora_servidor<=0)
      return SessaoDesconhecida;
   if(vencimento>0 && hora_servidor>=vencimento)
      return SessaoFechada;
   MqlDateTime partes={};
   if(!TimeToStruct(hora_servidor,partes))
      return SessaoDesconhecida;
   long segundo=partes.hour*3600+partes.min*60+partes.sec;
   if(LerSessoes(partes.day_of_week,segundo,false,sessao_informada) ||
      LerSessoes((partes.day_of_week+6)%7,segundo,true,sessao_informada))
      return SessaoAberta;
   if(!sessao_informada)
     {
      datetime inicio, fim;
      for(int dia=0;dia<7 && !sessao_informada;dia++)
         sessao_informada=SymbolInfoSessionTrade(simbolo,(ENUM_DAY_OF_WEEK)dia,0,inicio,fim);
     }
   return sessao_informada ? SessaoFechada : SessaoDesconhecida;
  }

void LerPropriedades()
  {
   descricao=SymbolInfoString(simbolo,SYMBOL_DESCRIPTION);
   motor.propriedades.Consultar(simbolo);
   contrato=motor.propriedades.contrato;
   ponto=motor.propriedades.ponto;
   tick_size=motor.propriedades.grade;
   tick_value=motor.propriedades.valor_tick;
   volume_min=motor.propriedades.minimo;
   passo_volume=motor.propriedades.passo;
   long propriedade;
   digitos=SymbolInfoInteger(simbolo,SYMBOL_DIGITS,propriedade) ? (int)propriedade : -1;
   profundidade_declarada=SymbolInfoInteger(simbolo,SYMBOL_TICKS_BOOKDEPTH,propriedade) ? propriedade : -1;
  }

void LerCotacao(const ulong agora)
  {
   MqlTick atual={};
   ResetLastError();
   bool leu=SymbolInfoTick(simbolo,atual);
   erro_cotacao=GetLastError();
   leitura_cotacao_ok=leu && atual.time_msc>0;
   if(!leitura_cotacao_ok)
      return;
   if(cotacao_disponivel && !MesmoTick(atual,cotacao))
     {
      if(atual.time_msc<cotacao.time_msc)
         motor.Ressincronizar("timestamp da cotação regrediu");
      atualizacao_observada=true;
      ultima_atualizacao_local=agora;
      if(TemFlag(atual,TICK_FLAG_BID | TICK_FLAG_ASK) && atual.time_msc>=ultima_cotacao_msc)
        {
         cotacao_observada=true;
         ultima_cotacao_local=agora;
         ultima_cotacao_msc=atual.time_msc;
        }
     }
   cotacao=atual;
   cotacao_disponivel=true;
  }

void SolicitarHistorico()
  {
   cobertura.Limpar();
   historico_solicitado=ExibirDiagnosticoHistorico;
  }

void ProcessarHistorico(const ulong agora,const ulong prazo_us)
  {
   if(!conectado || !sincronizado || hora_servidor<=3600) return;
   if(historico_solicitado)
     {
      cobertura.Iniciar((long)hora_servidor*1000,config);
      historico_solicitado=false;
     }
   cobertura.Passo(motor.propriedades,agora,prazo_us);
  }

EstadoHistorico StatusHistorico(const Historico &hist)
  {
   if(!cobertura.iniciado)
      return historico_solicitado ? HistSincronizando : HistAguardando;
   if(hist.blocos_pendentes>0 && cobertura.ativo)
      return !conectado ? (hist.registros>0 ? HistParcial : HistIndisponivel) : HistSincronizando;
   if(hist.erro_sinc!=0)
      return hist.registros>0 ? HistParcial : HistSincronizando;
   if(hist.erro_parcial!=0)
      return HistParcial;
   if(hist.erro_outro!=0)
      return hist.registros>0 ? HistParcial : HistErro;
   if(hist.erro_ausencia!=0)
      return hist.registros>0 ? HistParcial : HistIndisponivel;
   if(hist.blocos_pendentes>0) return HistParcial;
   if(hist.registros==0)
      return HistVazio;
   return HistDisponivel;
  }

int ErroHistorico(const Historico &hist)
  {
   if(hist.erro_outro!=0)
      return hist.erro_outro;
   if(hist.erro_parcial!=0)
      return hist.erro_parcial;
   if(hist.erro_sinc!=0)
      return hist.erro_sinc;
   return hist.erro_ausencia;
  }

void InserirNivel(LadoBook &lado,const bool compra,const double preco,const double volume)
  {
   int pos=lado.quantidade;
   // Ordenação canônica por preço, independente da ordem dos registros recebidos.
   while(pos>0)
     {
      double anterior=lado.niveis[pos-1].preco;
      if(compra ? anterior>=preco : anterior<=preco)
         break;
      pos--;
     }
   if(pos>0 && lado.niveis[pos-1].preco==preco)
     {
      lado.niveis[pos-1].volume+=volume;
      lado.total+=volume;
      return;
     }
   for(int i=lado.quantidade;i>pos;i--)
      lado.niveis[i]=lado.niveis[i-1];
   lado.niveis[pos].preco=preco;
   lado.niveis[pos].volume=volume;
   lado.quantidade++;
   lado.total+=volume;
  }

void MaiorNivel(LadoBook &lado)
  {
   for(int i=0;i<lado.quantidade;i++)
      if(lado.niveis[i].volume>lado.maior)
        {
         lado.maior=lado.niveis[i].volume;
         lado.preco_maior=lado.niveis[i].preco;
        }
  }

bool MesmoLado(const LadoBook &a,const LadoBook &b)
  {
   if(a.quantidade!=b.quantidade)
      return false;
   for(int i=0;i<a.quantidade;i++)
      if(a.niveis[i].preco!=b.niveis[i].preco || a.niveis[i].volume!=b.niveis[i].volume)
         return false;
   return true;
  }

void SubscreverBook(const ulong agora)
  {
   if(!ExibirBook || !conectado || !sincronizado || subscrito || agora<proxima_subscricao)
      return;
   ResetLastError();
   subscrito=MarketBookAdd(simbolo);
   erro_add=GetLastError();
   tentou_subscricao=true;
   book_pendente=subscrito;
   proxima_subscricao=agora+10000;
  }

void LerBook(const ulong agora)
  {
   if(!subscrito || !conectado || !sincronizado || agora<proxima_leitura_book || sessao==SessaoFechada)
      return;
   if(!book_pendente && book_atual)
      return;
   book_pendente=false;
   consultou_book=true;
   MqlBookInfo livro_bruto[];
   ResetLastError();
   leu_book=MarketBookGet(simbolo,livro_bruto);
   erro_book=GetLastError();
   book_atual=false;
   proxima_leitura_book=agora+1000;
   if(!leu_book)
      return;
   ZeroMemory(leitura_compra);
   ZeroMemory(leitura_venda);
   int recebidos=ArraySize(livro_bruto);
   int registros=MathMin(recebidos,LIM_BOOK);
   book_invalido=false;
   for(int i=0;i<registros;i++)
     {
      MqlBookInfo item=livro_bruto[i];
      if(item.price==0.0 && item.volume==0 && item.volume_real==0.0)
         continue;
      if(item.type!=BOOK_TYPE_BUY && item.type!=BOOK_TYPE_SELL)
         continue;
      // O inteiro é o fallback de quantidade exibida do MqlBookInfo.
      double volume=Positivo(item.volume_real) ? item.volume_real : (double)item.volume;
      if(!Positivo(volume) || !Positivo(item.price))
        {
         book_invalido=true;
         continue;
        }
      if(item.type==BOOK_TYPE_BUY)
         InserirNivel(leitura_compra,true,NormalizeDouble(item.price,MathMin(8,MathMax(0,digitos))),volume);
      else
         InserirNivel(leitura_venda,false,NormalizeDouble(item.price,MathMin(8,MathMax(0,digitos))),volume);
     }
   book_limitado=recebidos>LIM_BOOK;
   int niveis=leitura_compra.quantidade+leitura_venda.quantidade;
   if(niveis==0)
      return;
   // O primeiro snapshot estabelece a referência, sem contar como mudança.
   bool diferente=book_tem_valido && snapshots_total>0 &&
                  (!MesmoLado(book_compra,leitura_compra) || !MesmoLado(book_venda,leitura_venda));
   MaiorNivel(leitura_compra);
   MaiorNivel(leitura_venda);
   book_compra=leitura_compra;
   book_venda=leitura_venda;
   book_atual=true;
   book_tem_valido=true;
   max_niveis=MathMax(max_niveis,niveis);
   ultimo_book_local=agora;
   snapshots_total++;
   if(diferente)
      diferentes_total++;
   RegistrarTaxa(agora,0,0,1,diferente ? 1 : 0);
   proxima_leitura_book=agora+50;
  }

void OnBookEvent(const string &nome)
  {
   if(!inicializado || !subscrito || nome!=simbolo || !conectado)
      return;
   RegistrarTaxa(GetTickCount64(),0,1,0,0);
   book_pendente=true;
   proxima_leitura_book=0;
  }

bool DadosAntigos(const ulong agora,const ulong ultimo)
  {
   return agora-ultimo>=(ulong)DesatualizadoSeg*1000;
  }

Capacidade CondicaoComum()
  {
   if(!conectado)
      return Desconectado;
   if(sessao==SessaoFechada)
      return Fechado;
   if(!sincronizado)
      return Sincronizando;
   if(uptime_amostra<(ulong)ObservacaoMinSeg*1000)
      return Aguardando;
   return Completo; // A amostra já pode ser avaliada.
  }

Capacidade AvaliarNegocios(const ulong agora)
  {
   Capacidade condicao=CondicaoComum();
   if(condicao!=Completo)
      return condicao;
   if(motor.qualidade.pendente || motor.consulta.erro!=0)
      return motor.amostra.validos>0 ? Parcial : Sincronizando;
   if(motor.amostra.validos<NegociosMin)
      return Insuficiente;
   if(LimiteNegocios()!="")
      return Parcial;
   return Completo;
  }

Capacidade AvaliarVolume()
  {
   Capacidade ambiente=CondicaoComum();
   if(ambiente!=Completo) return ambiente;
   if(motor.amostra.validos<NegociosMin) return Insuficiente;
   return PctVolumeValido(motor.amostra)>=VolumeMinPct ? Completo : Parcial;
  }

string LimiteNegocios()
  {
   if(motor.qualidade.pendente) return "leitura pendente · "+NomeFluxo(motor.qualidade.estado);
   if(motor.qualidade.interrupcoes>0) return "amostra contém interrupção de continuidade";
   if(!motor.qualidade.verificou) return "sobreposição ainda sem testemunha comum";
   if(origem_incerta) return "origem ou vencimento sem confirmação";
   if(!leitura_cotacao_ok) return "cotação indisponível";
   if(PctVolumeValido(motor.amostra)<VolumeMinPct) return "proporção de negócios válidos abaixo do mínimo";
   return "";
  }

Capacidade AvaliarAgressao(const ulong agora)
  {
   Capacidade ambiente=CondicaoComum();
   if(ambiente!=Completo) return ambiente;
   if(motor.amostra.validos<NegociosMin || motor.amostra.compras+motor.amostra.vendas==0)
      return Insuficiente;
   double volume_classificado=Percentual(motor.amostra.vol_compra+motor.amostra.vol_venda,motor.amostra.total);
   if(motor.amostra.compras==0 || motor.amostra.vendas==0 ||
      PctAgressor(motor.amostra)<AgressorMinPct || volume_classificado<AgressorMinPct)
      return Parcial;
   return Completo;
  }

Capacidade AvaliarBook(const ulong agora,const double frequencia)
  {
   if(!ExibirBook)
      return Aguardando;
   Capacidade condicao=CondicaoComum();
   if(condicao!=Completo)
      return condicao;
   if(!subscrito || snapshots_total==0)
      return Insuficiente;
   if(!book_atual || book_limitado || book_invalido || origem_incerta ||
      book_compra.quantidade<ProfundidadeMin || book_venda.quantidade<ProfundidadeMin ||
      snapshots_total<SnapshotsMin || frequencia<SnapshotsMinPorSeg || DadosAntigos(agora,ultimo_book_local))
      return Parcial;
   return Completo;
  }

Capacidade AvaliarHistorico()
  {
   if(!ExibirDiagnosticoHistorico)
      return Aguardando;
   if(historico_solicitado || cobertura.ativo) return conectado ? Sincronizando : Desconectado;
   if(!cobertura.iniciado) return Aguardando;
   int concluidas=0;
   for(int i=0;i<4;i++)
     {
      EstadoHistorico estado=StatusHistorico(cobertura.janelas[i]);
      if(estado==HistDisponivel || estado==HistVazio) concluidas++;
     }
   if(concluidas==4) return Completo;
   return cobertura.janelas[3].registros>0 || concluidas>=IntervalosHistoricosMin ? Parcial : Insuficiente;
  }

string ResumoHistorico()
  {
   if(!ExibirDiagnosticoHistorico) return "desativado";
   if(cobertura.ativo || historico_solicitado) return "consultas pendentes";
   if(!cobertura.iniciado) return "aguardando avaliação";
   if(cobertura.janelas[3].blocos_pendentes>0)
      return "cobertura parcial · blocos sem confirmação "+IntegerToString(cobertura.janelas[3].blocos_pendentes);
   return cobertura.janelas[3].registros>0 ? "disponível · cobertura de mercado não auditada" : "consulta concluída · sem negócios no intervalo";
  }

string NomeCapacidade(const Capacidade estado)
  {
   switch(estado)
     {
      case Completo: return "COMPLETO NA AMOSTRA";
      case Parcial: return "PARCIAL";
      case Insuficiente: return "INSUFICIENTE";
      case Sincronizando: return "SINCRONIZANDO";
      case Fechado: return "MERCADO FECHADO";
      case Desconectado: return "DESCONECTADO";
      default: return "AGUARDANDO DADOS";
     }
  }

color CorCapacidade(const Capacidade estado)
  {
   if(estado==Completo)
      return cor_verde;
   if(estado==Desconectado || estado==Insuficiente)
      return cor_vermelha;
   return estado==Parcial ? cor_amarela : cor_azul;
  }

string NomeHistorico(const EstadoHistorico estado)
  {
   switch(estado)
     {
      case HistDisponivel: return "DISPONÍVEL";
      case HistParcial: return "PARCIAL";
      case HistSincronizando: return "SINCRONIZANDO";
      case HistVazio: return "SEM NEGÓCIOS NO INTERVALO";
      case HistIndisponivel: return "INDISPONÍVEL";
      case HistErro: return "ERRO";
      default: return "AGUARDANDO DADOS";
     }
  }

string NomeCompat(const Capacidade estado)
  {
   switch(estado)
     {
      case Completo: return "COMPATÍVEL NA AMOSTRA";
      case Parcial: return "COMPATIBILIDADE PARCIAL";
      case Insuficiente: return "INDISPONÍVEL";
      default: return "NÃO VERIFICADO";
     }
  }

Capacidade Combinar(const Capacidade a,const Capacidade b)
  {
   return (Capacidade)MathMin((int)a,(int)b);
  }

string FormatarMsc(const long msc,const bool data=false)
  {
   if(msc<=0)
      return "N/D";
   return TimeToString((datetime)(msc/1000),data ? TIME_DATE | TIME_SECONDS : TIME_SECONDS)+
          StringFormat(".%03d",(int)(msc%1000));
  }

string FormatarHora(const datetime hora,const int modo)
  {
   return hora>0 ? TimeToString(hora,modo) : "N/D";
  }

string Numero(const double valor,const int casas=2)
  {
   if(!MathIsValidNumber(valor))
      return "N/D";
   return DoubleToString(valor,casas);
  }

string PositivoTexto(const double valor,const int casas=2)
  {
   return Positivo(valor) ? Numero(valor,casas) : "N/D";
  }

string Preco(const double valor)
  {
   return digitos>=0 ? PositivoTexto(valor,digitos) : "N/D";
  }

string Razao(const double parte,const double denominador)
  {
   return denominador>0 ? Numero(Percentual(parte,denominador),1)+"%" : "N/D";
  }

string FlagDisponivel(const Negocios &dados)
  {
   if(dados.candidatos==0)
      return "N/D";
   if(dados.flag_compra && dados.flag_venda)
      return "BUY e SELL";
   if(dados.flag_compra)
      return "BUY";
   return dados.flag_venda ? "SELL" : "nenhuma";
  }

string FonteVolume()
  {
   if(motor.amostra.real_usado>0 && motor.amostra.inteiro_usado>0)
      return "volume_real + volume";
   if(motor.amostra.real_usado>0)
      return "volume_real";
   return motor.amostra.inteiro_usado>0 ? "volume" : "N/D";
  }

string Idade(const ulong agora,const ulong instante,const bool observou)
  {
   if(!observou)
      return "N/D (sem atualização observada)";
   return Numero((double)(agora-instante)/1000.0,1)+" s"+
          (DadosAntigos(agora,instante) ? " · desatualizado" : "");
  }

string Conta()
  {
   switch((ENUM_ACCOUNT_TRADE_MODE)AccountInfoInteger(ACCOUNT_TRADE_MODE))
     {
      case ACCOUNT_TRADE_MODE_REAL: return "Real";
      case ACCOUNT_TRADE_MODE_DEMO: return "Demonstração";
      case ACCOUNT_TRADE_MODE_CONTEST: return "Campeonato";
     }
   return "N/D";
  }

string TextoOuND(const string valor)
  {
   return valor=="" ? "N/D" : valor;
  }

string EstadoAtual()
  {
   if(!conectado)
      return "Desconectado · últimas observações";
   if(!sincronizado)
      return "Sincronizando símbolo/ticks";
   if(sessao==SessaoFechada)
      return "Mercado fechado segundo a sessão · últimas observações";
   if(sessao==SessaoAberta)
      return "Mercado aberto segundo a sessão";
   return "Sessão N/D · horário do terminal não confirmado";
  }

string TextoContinuidade()
  {
   string atual=NomeFluxo(motor.qualidade.estado);
   if(motor.qualidade.motivo!="") atual+=" · "+motor.qualidade.motivo;
   if(motor.qualidade.interrupcoes>0)
      atual+=" · amostra com lacuna "+FormatarMsc(motor.qualidade.lacuna_de,true)+" a "+
             FormatarMsc(motor.qualidade.lacuna_ate,true)+" ("+motor.qualidade.ultima_lacuna+")";
   return atual;
  }

string MotivoBook()
  {
   if(!ExibirBook)
      return "Desativado nos parâmetros";
   if(!conectado)
      return "Desconectado";
   if(!sincronizado)
      return "Símbolo em sincronização";
   if(!subscrito)
     {
      if(!tentou_subscricao)
         return "Subscrição pendente";
      string motivo=profundidade_declarada==0 ? "Símbolo declara zero níveis" : "Subscrição recusada";
      return motivo+" · código "+IntegerToString(erro_add);
     }
   if(!consultou_book)
      return "Aguardando snapshot";
   if(!leu_book)
      return "Falha em MarketBookGet ("+IntegerToString(erro_book)+")";
   if(!book_atual)
      return "Sem níveis passivos válidos no último snapshot";
   if(book_limitado)
      return "Snapshot pode estar truncado pelo limite do painel";
   if(book_invalido)
      return "Snapshot contém níveis passivos inválidos";
   if(origem_incerta) return "origem do contrato sem confirmação";
   if(book_compra.quantidade<ProfundidadeMin || book_venda.quantidade<ProfundidadeMin) return "profundidade abaixo do mínimo";
   if(snapshots_total<SnapshotsMin) return "amostra de snapshots abaixo do mínimo";
   ulong agora=GetTickCount64();
   if(DadosAntigos(agora,ultimo_book_local)) return "snapshot antigo";
   Taxas recentes=TaxasRecentes(agora);
   if(recentes.snapshots/SegundosTaxas(agora)<SnapshotsMinPorSeg) return "frequência de snapshots abaixo do mínimo";
   return "";
  }

enum EstiloLinha { LinhaNormal, LinhaSecao, LinhaCabecalhoBook, LinhaCompra, LinhaVenda };
struct ItemPainel
  {
   EstiloLinha estilo;
   string texto;
   color cor;
   double volume, preco, proporcao;
  };
ItemPainel itens[256];

void GuardarLinha(const string texto,const color tinta,const EstiloLinha estilo= LinhaNormal)
  {
   if(linha>=ArraySize(itens))
      return;
   itens[linha].estilo=estilo;
   itens[linha].texto=texto;
   itens[linha].cor=tinta;
   linha++;
  }

void Linha(const string texto,const color tinta=C'241,245,249')
  {
   int limite=(int)MathMax(20,(painel_w-24)/(0.85*TamanhoFonte));
   string restante=texto;
   while(StringLen(restante)>limite)
     {
      int corte=limite;
      while(corte>limite/2 && StringGetCharacter(restante,corte)!=' ')
         corte--;
      if(corte<=limite/2)
         corte=limite;
      GuardarLinha(StringSubstr(restante,0,corte),tinta);
      restante=StringSubstr(restante,corte);
      StringTrimLeft(restante);
     }
   GuardarLinha(restante,tinta);
  }

void Secao(const string titulo)
  {
   GuardarLinha(titulo,cor_azul,LinhaSecao);
  }

void EstadoGrupo(const string nome,const Capacidade capacidade)
  {
   Linha(nome+" · "+NomeCapacidade(capacidade),CorCapacidade(capacidade));
  }

void PaginaAmostra(const ulong agora,const Taxas &recentes)
  {
   Secao("AMBIENTE OPERACIONAL");
   Linha(TextoOuND(corretora)+" · "+TextoOuND(servidor));
   Linha("MT5 build "+IntegerToString(TerminalInfoInteger(TERMINAL_BUILD))+" · Conta "+Conta()+
         " · "+(conectado ? "Conectado" : "Desconectado"));
   Linha(EstadoAtual(),cor_secundaria);
   Linha("Relógio do servidor (estimado) "+FormatarHora(hora_servidor,TIME_DATE|TIME_SECONDS));
   Secao("INFORMAÇÕES DO ATIVO");
   Linha(simbolo+" · "+familia_texto+(familia_manual ? " (configuração manual)" : "")+" · "+TextoOuND(descricao));
   Linha("Vencimento "+FormatarHora(vencimento,TIME_DATE)+" · Contrato "+PositivoTexto(contrato)+
         " · Casas "+(digitos>=0 ? IntegerToString(digitos) : "N/D"));
   Linha("Tick size "+PositivoTexto(tick_size,MathMax(digitos,0))+" · Tick value "+PositivoTexto(tick_value,4)+
         " · Volume mín. "+PositivoTexto(volume_min,4)+" · Passo "+PositivoTexto(passo_volume,4));
   Linha("NORMALIZAÇÃO FINANCEIRA NÃO CONFIRMADA",cor_secundaria);
   if(origem_incerta)
      Linha("Origem não validada · contínuo, símbolo manual, sintético ou sem vencimento.",cor_amarela);
   Secao("COTAÇÕES");
   Linha("Bid "+Preco(cotacao.bid)+" · Ask "+Preco(cotacao.ask)+" · Last "+Preco(cotacao.last));
   bool spread_valido=Positivo(cotacao.bid) && Positivo(cotacao.ask) && cotacao.ask>=cotacao.bid;
   double spread=PontosCotacao(cotacao.bid,cotacao.ask);
   double em_ticks=0;
   bool grade_ok=DiferencaEmTicks(cotacao.bid,cotacao.ask,tick_size,em_ticks);
   Linha("Spread "+(spread_valido ? Numero(spread) : "N/D")+" ponto(s) de cotação · "+
         (spread_valido && grade_ok ? Numero(em_ticks) : "N/D")+" tick(s) · "+
         (spread_valido && Positivo(ponto) ? Numero(spread/ponto,0) : "N/D")+" unidades MT5");
   Linha("Última cotação "+FormatarMsc(ultima_cotacao_msc,true)+" · "+Idade(agora,ultima_cotacao_local,cotacao_observada));
   Linha("Último tick do símbolo "+FormatarMsc(cotacao.time_msc,true),cor_secundaria);
   Linha("Idade local da atualização "+Idade(agora,ultima_atualizacao_local,atualizacao_observada),cor_secundaria);
   if(!leitura_cotacao_ok && conectado)
      Linha("SymbolInfoTick sem dado atual · código "+IntegerToString(erro_cotacao),cor_amarela);
   Linha("Último registro de negócio "+FormatarMsc(ultimo_negocio.time_msc,true)+" · Volume "+
         PositivoTexto(ultimo_volume,4)+(tem_negocio ? " ("+fonte_ultimo_volume+")" : " (sem negócio observado)"));
   if(motor.cursor.ate>0 && (!motor.ultimo.valido || DadosAntigos(agora,motor.ultimo.observado_ms)) && sessao!=SessaoFechada)
      Linha("Sem negócio válido recente na amostra",cor_secundaria);
   Secao("TIMES & TRADES");
   EstadoGrupo("Negócios",AvaliarNegocios(agora));
   if(AvaliarNegocios(agora)==Parcial) Linha(LimiteNegocios(),cor_amarela);
   EstadoGrupo("Volume negociado",AvaliarVolume());
   Linha(StringFormat("Ticks %I64d · Válidos %I64d · Candidatos %I64d · Inconsistentes %I64d",
                     motor.amostra.ticks,motor.amostra.validos,motor.amostra.candidatos,motor.amostra.ruins));
   Linha(StringFormat("Negócios/s (%d s) · negociação %.2f · observação local %.2f · processamento %.2f",
                     JanelaFrequenciaSeg,motor.TaxaMercado((long)hora_servidor,JanelaFrequenciaSeg),
                     motor.TaxaChegada(agora,JanelaFrequenciaSeg),motor.TaxaProcessamento(agora,JanelaFrequenciaSeg)));
   Linha(StringFormat("Segmento %I64d · reconciliados %I64d · divergências %I64d · recuperações %I64d · interrupções %I64d",
                     motor.qualidade.segmento,motor.qualidade.reconciliados,motor.qualidade.divergencias,
                     motor.qualidade.recuperacoes,motor.qualidade.interrupcoes));
   Linha(StringFormat("Símbolo %s · consultas %I64d · erros %I64d · ciclo %.2f ms · buffer %d/%d",
                     sincronizado ? "sincronizado" : "em sincronização",motor.qualidade.consultas,motor.qualidade.erros,
                     motor.qualidade.ciclo_us/1000.0,motor.Ocupacao(),config.buffer));
   Linha("Painel "+Numero((double)recentes.paineis/SegundosTaxas(agora),1)+" atualizações/s",cor_secundaria);
   Linha("Nova amostra "+FormatarHora(inicio_local,TIME_DATE|TIME_SECONDS)+" (local) · observação ativa "+Numero(uptime_amostra/1000.0,1)+" s");
   Linha("Volume total "+(motor.amostra.validos>0 ? Numero(motor.amostra.total) : "N/D")+" · Maior "+PositivoTexto(motor.amostra.maior)+
         " · Média "+(motor.amostra.validos>0 ? Numero(motor.amostra.total/(double)motor.amostra.validos) : "N/D"));
   Linha("Fonte "+FonteVolume()+" · volume_real "+Razao((double)motor.amostra.com_real,(double)motor.amostra.candidatos)+
         " · volume "+Razao((double)motor.amostra.com_inteiro,(double)motor.amostra.candidatos)+
         " · válido "+Razao((double)motor.amostra.validos,(double)motor.amostra.candidatos));
   Linha(TextoContinuidade()+(motor.consulta.erro!=0 ? " · código "+IntegerToString(motor.consulta.erro) : ""),
         motor.qualidade.interrupcoes>0 || motor.qualidade.pendente ? cor_amarela : cor_secundaria);
   Secao("CLASSIFICAÇÃO DE AGRESSÃO");
   EstadoGrupo("Agressão nativa",AvaliarAgressao(agora));
   if(AvaliarAgressao(agora)==Parcial) Linha("Lados observados ou identificação abaixo do critério de "+Numero(AgressorMinPct,1)+"%",cor_amarela);
   Linha(StringFormat("Compras %I64d · Vendas %I64d · Não identificados %I64d · Ambíguos %I64d",
                     motor.amostra.compras,motor.amostra.vendas,motor.amostra.sem_lado,motor.amostra.ambiguos));
   Linha("Flags "+FlagDisponivel(motor.amostra)+" · Conflitos "+IntegerToString(motor.amostra.conflitos)+
         " · Negócios classificados "+Razao((double)(motor.amostra.compras+motor.amostra.vendas),(double)motor.amostra.validos));
   Linha("Vol. compra "+(motor.amostra.validos>0 ? Numero(motor.amostra.vol_compra) : "N/D")+
         " · venda "+(motor.amostra.validos>0 ? Numero(motor.amostra.vol_venda) : "N/D")+
         " · sem lado "+(motor.amostra.validos>0 ? Numero(motor.amostra.vol_sem_lado) : "N/D"));
   Linha("Delta "+(motor.amostra.compras+motor.amostra.vendas>0 ? Numero(motor.amostra.vol_compra-motor.amostra.vol_venda) : "N/D")+
         " · Volume classificado "+Razao(motor.amostra.vol_compra+motor.amostra.vol_venda,motor.amostra.total));
  }

void LinhaNivel(const Nivel &nivel,const bool compra,const double referencia)
  {
   if(linha>=ArraySize(itens))
      return;
   itens[linha].volume=nivel.volume;
   itens[linha].preco=nivel.preco;
   itens[linha].proporcao=referencia>0.0 ? nivel.volume/referencia : 0.0;
   GuardarLinha("",compra ? cor_verde : cor_vermelha,compra ? LinhaCompra : LinhaVenda);
  }

void PaginaBook(const ulong agora,const Taxas &recentes)
  {
   double segundos=SegundosTaxas(agora);
   Secao("PROFUNDIDADE DE MERCADO");
   EstadoGrupo("Profundidade",AvaliarBook(agora,(double)recentes.snapshots/segundos));
   string adicao=!tentou_subscricao ? "pendente" : (subscrito ? "OK" : "falha ("+IntegerToString(erro_add)+")");
   string consulta=!consultou_book ? "pendente" : (leu_book ? "OK" : "falha ("+IntegerToString(erro_book)+")");
   Linha("MarketBookAdd "+adicao+" · MarketBookGet "+consulta+
         " · Níveis declarados "+(profundidade_declarada<0 ? "N/D" : IntegerToString(profundidade_declarada)));
   Linha("Eventos/s "+(tentou_subscricao ? Numero((double)recentes.eventos/segundos,1) : "N/D")+
         " · Snapshots válidos/s "+(tentou_subscricao ? Numero((double)recentes.snapshots/segundos,1) : "N/D")+
         " · Diferentes/s "+(tentou_subscricao ? Numero((double)recentes.diferentes/segundos,1) : "N/D"));
   Linha("Último snapshot válido "+Idade(agora,ultimo_book_local,book_tem_valido)+
         " · Mudanças observadas "+IntegerToString(diferentes_total));
   if(book_tem_valido)
     {
      Linha(StringFormat("Níveis compra %d · venda %d · máximo total %d%s",book_compra.quantidade,
                        book_venda.quantidade,max_niveis,book_atual && conectado && sessao!=SessaoFechada ? "" : " · últimos dados"));
      Linha("Melhor Bid "+(book_compra.quantidade>0 ? Preco(book_compra.niveis[0].preco)+" × "+Numero(book_compra.niveis[0].volume) : "N/D")+
            " · Melhor Ask "+(book_venda.quantidade>0 ? Preco(book_venda.niveis[0].preco)+" × "+Numero(book_venda.niveis[0].volume) : "N/D"));
      Linha("Volume exibido compra "+Numero(book_compra.total)+" · venda "+Numero(book_venda.total));
      Linha("Maior compra "+PositivoTexto(book_compra.maior)+" @ "+Preco(book_compra.preco_maior)+
            " · Maior venda "+PositivoTexto(book_venda.maior)+" @ "+Preco(book_venda.preco_maior));
     }
   else
      Linha("Níveis, preços e volumes N/D · sem snapshot passivo válido",cor_secundaria);
   string motivo=MotivoBook();
   if(motivo!="")
      Linha(motivo,cor_amarela);
   Secao("LIQUIDEZ PASSIVA — BOOK");
   if(!book_atual || !conectado || !sincronizado)
     {
      Linha("Tabela N/D · "+(motivo=="" ? "sem snapshot disponível" : motivo),cor_secundaria);
      return;
     }
   if(sessao==SessaoFechada || DadosAntigos(agora,ultimo_book_local))
      Linha("Último snapshot: liquidez desatualizada",cor_amarela);
   GuardarLinha("",cor_secundaria,LinhaCabecalhoBook);
   double referencia=0.0;
   int compras=MathMin(NiveisExibidos,book_compra.quantidade);
   int vendas=MathMin(NiveisExibidos,book_venda.quantidade);
   for(int i=0;i<compras;i++)
      referencia=MathMax(referencia,book_compra.niveis[i].volume);
   for(int i=0;i<vendas;i++)
      referencia=MathMax(referencia,book_venda.niveis[i].volume);
   for(int i=vendas-1;i>=0;i--)
      LinhaNivel(book_venda.niveis[i],false,referencia);
   for(int i=0;i<compras;i++)
      LinhaNivel(book_compra.niveis[i],true,referencia);
  }

void Recurso(const string nome,const string requisito,const Capacidade estado)
  {
   Linha(nome+" · "+NomeCompat(estado),CorCapacidade(estado));
   Linha(requisito,cor_secundaria);
  }

void PaginaHistorico(const ulong agora,const Taxas &recentes)
  {
   Secao("HISTÓRICO DE NEGÓCIOS");
   if(!ExibirDiagnosticoHistorico)
      Linha("Desativado nos parâmetros",cor_secundaria);
   else
     {
      Linha("Histórico · "+ResumoHistorico(),CorCapacidade(AvaliarHistorico()));
      if(cobertura.iniciado)
         Linha("Consulta até "+FormatarMsc((long)cobertura.ancora-1,true)+" · cobertura observada",cor_secundaria);
      else
         Linha(conectado ? "Aguardando relógio e sincronização do símbolo." : "N/D · terminal desconectado",cor_secundaria);
      for(int i=0;i<4;i++)
        {
         Historico hist=cobertura.janelas[i];
         EstadoHistorico estado=StatusHistorico(hist);
         string erro=ErroHistorico(hist)!=0 ? " · código "+IntegerToString(ErroHistorico(hist)) : "";
         Linha(IntegerToString(minutos_hist[i])+" min · "+NomeHistorico(estado)+erro+
               " · Registros "+(cobertura.iniciado ? IntegerToString(hist.registros) : "N/D"),
               estado==HistDisponivel ? cor_verde : (estado==HistVazio ? cor_secundaria : cor_amarela));
         Linha(FormatarMsc(hist.primeiro)+" a "+FormatarMsc(hist.ultimo)+
               " · volume_real "+Razao((double)hist.negocios.com_real,(double)hist.negocios.candidatos)+
               " · flags "+FlagDisponivel(hist.negocios));
         if(cobertura.iniciado)
            Linha(StringFormat("Blocos OK %d · pendentes %d · subdivisões %d · tentativas %d · 4407 %d",
                              hist.blocos_ok,hist.blocos_pendentes,hist.subdivisoes,hist.tentativas,hist.erros4407),cor_secundaria);
         if(hist.lacunas>0)
            Linha("Última faixa pendente "+FormatarMsc(hist.falha_de,true)+" a "+FormatarMsc(hist.falha_ate,true)+" · "+hist.motivo_falha,cor_amarela);
        }
     }
   Secao("COMPATIBILIDADE PRELIMINAR");
   Capacidade negocios=AvaliarNegocios(agora);
   Capacidade agressao=Combinar(negocios,AvaliarAgressao(agora));
   Capacidade book=AvaliarBook(agora,(double)recentes.snapshots/SegundosTaxas(agora));
   Capacidade ambos=Combinar(agressao,book);
   Recurso("Agressão compradora e vendedora","Flags nativas de compra e venda",agressao);
   Recurso("Delta por candle","Volume classificado e timestamps dos negócios",agressao);
   Recurso("CVD","Volume classificado e continuidade temporal",agressao);
   Recurso("Volume por preço","Last e volume negociado válidos",negocios);
   Recurso("Absorção por negócios","Volume negociado, flags de agressão e continuidade",agressao);
   Recurso("Absorção com confirmação pelo book","Negócios classificados e snapshots do book",ambos);
   Recurso("Reposição de ofertas","Níveis passivos e snapshots com mudanças observadas",
           book==Completo && diferentes_total==0 ? Parcial : book);
   Recurso("Possíveis icebergs","Negócios e mudanças observadas no book · avaliação indireta",
           ambos==Completo && diferentes_total==0 ? Parcial : ambos);
   Recurso("Heatmap de liquidez","Snapshots passivos válidos",book);
   Recurso("Confluência DOL e WDO","Dois contratos avaliados e vencimento comum",Aguardando);
  }

int IndiceObjeto(const string nome)
  {
   for(int i=0;i<quantidade_objetos;i++)
      if(objetos[i]==nome)
         return i;
   return -1;
  }

void ApagarObjeto(const string nome)
  {
   int indice=IndiceObjeto(nome);
   if(indice<0)
      return;
   ObjectDelete(0,nome);
   objetos[indice]=objetos[--quantidade_objetos];
   objetos[quantidade_objetos]="";
  }

void Posicionar(const string nome,const ENUM_OBJECT tipo,const int x,const int y)
  {
   if(IndiceObjeto(nome)<0)
     {
      if(quantidade_objetos>=ArraySize(objetos) || !ObjectCreate(0,nome,tipo,0,0,0))
         return;
      objetos[quantidade_objetos++]=nome;
      ObjectSetInteger(0,nome,OBJPROP_CORNER,CORNER_LEFT_UPPER);
      ObjectSetInteger(0,nome,OBJPROP_SELECTABLE,false);
      ObjectSetInteger(0,nome,OBJPROP_HIDDEN,true);
      ObjectSetString(0,nome,OBJPROP_TOOLTIP,"\n");
     }
   ObjectSetInteger(0,nome,OBJPROP_XDISTANCE,painel_x+x);
   ObjectSetInteger(0,nome,OBJPROP_YDISTANCE,painel_y+y);
  }

void Retangulo(const string id,const int x,const int y,const int w,const int h,const color fundo,const color borda_cor)
  {
   string nome=prefixo+id;
   Posicionar(nome,OBJ_RECTANGLE_LABEL,x,y);
   ObjectSetInteger(0,nome,OBJPROP_XSIZE,w);
   ObjectSetInteger(0,nome,OBJPROP_YSIZE,h);
   ObjectSetInteger(0,nome,OBJPROP_BGCOLOR,fundo);
   ObjectSetInteger(0,nome,OBJPROP_BORDER_TYPE,BORDER_FLAT);
   ObjectSetInteger(0,nome,OBJPROP_COLOR,borda_cor);
  }

void Rotulo(const string id,const int x,const int y,const string texto,const color tinta,
            const ENUM_ANCHOR_POINT ancora=ANCHOR_LEFT_UPPER,const int acrescimo=0)
  {
   string nome=prefixo+id;
   Posicionar(nome,OBJ_LABEL,x,y);
   ObjectSetInteger(0,nome,OBJPROP_ANCHOR,ancora);
   ObjectSetInteger(0,nome,OBJPROP_FONTSIZE,TamanhoFonte+acrescimo);
   ObjectSetInteger(0,nome,OBJPROP_COLOR,tinta);
   ObjectSetString(0,nome,OBJPROP_FONT,FontePainel);
   ObjectSetString(0,nome,OBJPROP_TEXT,texto);
  }

void Botao(const string id,const int x,const int y,const int w,const string texto,
           const bool ativo=false,const bool permitido=true)
  {
   string nome=prefixo+id;
   Posicionar(nome,OBJ_BUTTON,x,y);
   ObjectSetInteger(0,nome,OBJPROP_XSIZE,w);
   ObjectSetInteger(0,nome,OBJPROP_YSIZE,altura_linha+4);
   ObjectSetInteger(0,nome,OBJPROP_COLOR,permitido ? (ativo ? cor_azul : cor_texto) : cor_secundaria);
   ObjectSetInteger(0,nome,OBJPROP_BGCOLOR,cor_sec);
   ObjectSetInteger(0,nome,OBJPROP_BORDER_COLOR,ativo ? cor_azul : cor_borda);
   ObjectSetInteger(0,nome,OBJPROP_ZORDER,10);
   ObjectSetInteger(0,nome,OBJPROP_FONTSIZE,TamanhoFonte);
   ObjectSetInteger(0,nome,OBJPROP_STATE,false);
   ObjectSetString(0,nome,OBJPROP_FONT,FontePainel);
   ObjectSetString(0,nome,OBJPROP_TEXT,texto);
  }

void ApagarLinha(const int slot)
  {
   string id="linha."+IntegerToString(slot);
   ApagarObjeto(prefixo+id);
   ApagarObjeto(prefixo+id+".barra");
   ApagarObjeto(prefixo+id+".compra");
   ApagarObjeto(prefixo+id+".venda");
  }

void DesenharLinha(const int slot,const int y,const ItemPainel &item)
  {
   string id="linha."+IntegerToString(slot);
   if(item.estilo==LinhaNormal || item.estilo==LinhaSecao)
     {
      ApagarObjeto(prefixo+id+".barra");
      ApagarObjeto(prefixo+id+".compra");
      ApagarObjeto(prefixo+id+".venda");
      Rotulo(id,12,y,item.texto,item.cor);
      return;
     }
   int centro=painel_w/2, esquerda=painel_w/6, direita=painel_w-esquerda;
   int comp=12, vend=centro+painel_w/8;
   if(item.estilo==LinhaCabecalhoBook)
     {
      ApagarObjeto(prefixo+id+".barra");
      Rotulo(id+".compra",esquerda,y,"Vol. compra",cor_verde,ANCHOR_UPPER);
      Rotulo(id,centro,y,"Preço",cor_secundaria,ANCHOR_UPPER);
      Rotulo(id+".venda",direita,y,"Vol. venda",cor_vermelha,ANCHOR_UPPER);
      return;
     }
   bool compra=item.estilo==LinhaCompra;
   int largura=(int)MathMax(1.0,item.proporcao*(painel_w/3-12));
   Retangulo(id+".barra",compra ? comp : vend,y+altura_linha-4,largura,3,item.cor,item.cor);
   Rotulo(id,centro,y,Preco(item.preco),cor_texto,ANCHOR_UPPER);
   Rotulo(id+".compra",esquerda,y,compra ? Numero(item.volume) : " ",cor_verde,ANCHOR_UPPER);
   Rotulo(id+".venda",direita,y,compra ? " " : Numero(item.volume),cor_vermelha,ANCHOR_UPPER);
  }

void DesenharPainel(const ulong agora)
  {
   grafico_w=(int)ChartGetInteger(0,CHART_WIDTH_IN_PIXELS,0);
   grafico_h=(int)ChartGetInteger(0,CHART_HEIGHT_IN_PIXELS,0);
   if(grafico_w<180 || grafico_h<55)
      return;
   painel_w=MathMin(LarguraPainel,grafico_w-12);
   altura_linha=(int)MathMax(16,TamanhoFonte*1.55+3);
   int topo=altura_linha+12;
   int abas=2*altura_linha+20;
   int corpo=3*altura_linha+30;
   linha=0;
   if(!minimizado)
     {
      Taxas recentes=TaxasRecentes(agora);
      switch(pagina)
        {
         case 1: PaginaBook(agora,recentes); break;
         case 2: PaginaHistorico(agora,recentes); break;
         default: PaginaAmostra(agora,recentes); break;
        }
      Linha("Avaliação da amostra observada · cobertura integral não verificada",cor_secundaria);
     }
   limite_linhas=minimizado ? 0 : (int)MathMax(0,(grafico_h-corpo-2*altura_linha-24)/altura_linha);
   limite_linhas=MathMin(linha,limite_linhas);
   bool paginado=linha>limite_linhas && limite_linhas>0;
   rolagem=MathMax(0,MathMin(rolagem,linha-limite_linhas));
   painel_h=minimizado ? topo+altura_linha+12 : corpo+limite_linhas*altura_linha+12;
   if(paginado)
      painel_h+=altura_linha+8;
   bool direita=PosicaoPainel==CORNER_RIGHT_UPPER || PosicaoPainel==CORNER_RIGHT_LOWER;
   painel_x=direita ? grafico_w-painel_w-6 : 6;
   painel_y=canto_inferior ? (int)MathMax(4,grafico_h-painel_h-6) : 6;
   Retangulo("fundo",0,0,painel_w,painel_h,cor_fundo,cor_borda);
   Rotulo("titulo",12,6,"WDO ORDER FLOW  /  DIAGNÓSTICO",cor_texto,ANCHOR_LEFT_UPPER,1);
   int largura=(painel_w-30)/4;
   Botao("reset",9,topo,largura,"RESET");
   Botao("historico",13+largura,topo,largura,"HISTÓRICO",false,ExibirDiagnosticoHistorico);
   Botao("relatorio",17+largura*2,topo,largura,"RELATÓRIO");
   Botao("minimizar",21+largura*3,topo,largura,minimizado ? "EXPANDIR" : "MINIMIZAR");
   if(minimizado)
     {
      ApagarObjeto(prefixo+"aba0");
      ApagarObjeto(prefixo+"aba1");
      ApagarObjeto(prefixo+"aba2");
     }
   else
     {
      int aba_w=(painel_w-26)/3;
      Botao("aba0",9,abas,aba_w,"AMOSTRA",pagina==0);
      Botao("aba1",13+aba_w,abas,aba_w,"BOOK",pagina==1,ExibirBook);
      Botao("aba2",17+aba_w*2,abas,aba_w,"COBERTURA",pagina==2);
      for(int i=0;i<limite_linhas;i++)
         DesenharLinha(i,corpo+i*altura_linha,itens[rolagem+i]);
     }
   for(int i=limite_linhas;i<linhas_anteriores;i++)
      ApagarLinha(i);
   linhas_anteriores=limite_linhas;
   if(paginado)
     {
      int y=corpo+limite_linhas*altura_linha+2;
      Rotulo("paginacao",12,y+3,StringFormat("Linhas %d–%d de %d",rolagem+1,rolagem+limite_linhas,linha),cor_secundaria);
      Botao("subir",painel_w-86,y,34,"▲",false,rolagem>0);
      Botao("descer",painel_w-46,y,34,"▼",false,rolagem+limite_linhas<linha);
     }
   else
     {
      ApagarObjeto(prefixo+"paginacao");
      ApagarObjeto(prefixo+"subir");
      ApagarObjeto(prefixo+"descer");
     }
   ChartRedraw();
  }

void Relatorio(const ulong agora)
  {
   Taxas recentes=TaxasRecentes(agora);
   double segundos=SegundosTaxas(agora);
   string historico_resumo=ExibirDiagnosticoHistorico ? "" : "desativado";
   if(ExibirDiagnosticoHistorico)
      for(int i=0;i<4;i++)
        {
         int erro=ErroHistorico(cobertura.janelas[i]);
         historico_resumo+=StringFormat(" %dm %s (%I64d registros%s)",minutos_hist[i],
                                       NomeHistorico(StatusHistorico(cobertura.janelas[i])),cobertura.janelas[i].registros,
                                       erro!=0 ? ", código "+IntegerToString(erro) : "");
        }
   string resumo=StringFormat("WDO Order Flow Pro | %s / %s | %s %s | venc. %s | %s | amostra ativa %.1f s",
                              corretora,servidor,simbolo,familia_texto,FormatarHora(vencimento,TIME_DATE),
                              EstadoAtual(),(double)uptime_amostra/1000.0);
   resumo+=" | "+TextoContinuidade()+(origem_incerta ? " | origem não validada" : "");
   resumo+=StringFormat(" | Negócios %s (%I64d válidos / %I64d ticks, volume válido %s, fonte %s)",
                        NomeCapacidade(AvaliarNegocios(agora)),motor.amostra.validos,motor.amostra.ticks,
                        Razao((double)motor.amostra.validos,(double)motor.amostra.candidatos),FonteVolume());
   resumo+=StringFormat(" | Agressão %s (flags %s, %s negócios e %s volume classificados, %I64d conflitos)",
                        NomeCapacidade(AvaliarAgressao(agora)),FlagDisponivel(motor.amostra),
                        Razao((double)(motor.amostra.compras+motor.amostra.vendas),(double)motor.amostra.validos),
                        Razao(motor.amostra.vol_compra+motor.amostra.vol_venda,motor.amostra.total),motor.amostra.conflitos);
   resumo+=StringFormat(" | Book %s (%d/%d níveis, %I64d snapshots, %.1f eventos/s, %.1f diferentes/s%s)",
                        NomeCapacidade(AvaliarBook(agora,(double)recentes.snapshots/segundos)),
                        book_compra.quantidade,book_venda.quantidade,snapshots_total,
                        (double)recentes.eventos/segundos,(double)recentes.diferentes/segundos,
                        MotivoBook()!="" ? ", "+MotivoBook() : "");
   resumo+=" | Histórico "+NomeCapacidade(AvaliarHistorico())+" · "+historico_resumo;
   Print(resumo+" | "+ResumoHistorico());
   if(AvaliarNegocios(agora)==Parcial) Print("Negócios parciais | ",LimiteNegocios());
   if(AvaliarAgressao(agora)==Parcial)
      PrintFormat("Critério de agressão | presença dos dois lados e identificação mínima %.1f%% dos válidos e do volume",AgressorMinPct);
   PrintFormat("Volume | %s | real %I64d | fallback %I64d | sem volume confirmado %I64d | mínimo válido %.1f%%",
               NomeCapacidade(AvaliarVolume()),motor.amostra.real_usado,motor.amostra.inteiro_usado,motor.amostra.volume_invalido,VolumeMinPct);
   PrintFormat("Taxas (%d s) | negócios/s negociação %.2f | observação local %.2f | processamento %.2f | painel %.2f atualizações/s",
               JanelaFrequenciaSeg,motor.TaxaMercado((long)hora_servidor,JanelaFrequenciaSeg),
               motor.TaxaChegada(agora,JanelaFrequenciaSeg),motor.TaxaProcessamento(agora,JanelaFrequenciaSeg),(double)recentes.paineis/segundos);
   PrintFormat("Build %d | início local %s | primeiro/último negócio %s a %s | compra %I64d / %.4f | venda %I64d / %.4f | desconhecidos %I64d / %.4f | ambíguos %I64d / %.4f | inválidos %I64d | sem lado %.4f | total %.4f | Delta %.4f",
               TerminalInfoInteger(TERMINAL_BUILD),FormatarHora(inicio_local,TIME_DATE|TIME_SECONDS),
               FormatarMsc(motor.amostra.primeiro,true),FormatarMsc(motor.amostra.ultimo,true),
               motor.amostra.compras,motor.amostra.vol_compra,motor.amostra.vendas,motor.amostra.vol_venda,motor.amostra.sem_lado,motor.amostra.vol_desconhecido,
               motor.amostra.ambiguos,motor.amostra.vol_ambiguo,motor.amostra.ruins,motor.amostra.vol_sem_lado,motor.amostra.total,motor.amostra.Delta());
   PrintFormat("Propriedades | point %g | grade %g | valor tick %g | lucro/perda %g/%g | moeda de lucro %s | moeda do tick %s | contrato %g | lote mínimo/passo %g/%g | NORMALIZAÇÃO FINANCEIRA NÃO CONFIRMADA",
               ponto,tick_size,tick_value,motor.propriedades.lucro,motor.propriedades.perda,motor.propriedades.moeda_lucro,motor.propriedades.moeda_tick,contrato,volume_min,passo_volume);
   PrintFormat("Motor | segmento %I64d | consultas %I64d | parciais %I64d | erros %I64d | 4407 %I64d | divergências %I64d | recuperações %I64d | interrupções %I64d | reconciliados %I64d | ciclo/pico %I64u/%I64u us | buffer %d/%d · estimativa %I64d bytes",
               motor.qualidade.segmento,motor.qualidade.consultas,motor.qualidade.parciais,motor.qualidade.erros,motor.qualidade.erros4407,motor.qualidade.divergencias,motor.qualidade.recuperacoes,
               motor.qualidade.interrupcoes,motor.qualidade.reconciliados,motor.qualidade.ciclo_us,motor.qualidade.pico_us,motor.Ocupacao(),config.buffer,motor.BytesBuffers()+cobertura.BytesBuffers());
   PrintFormat("Última consulta | faixa %s a %s | retorno %d | erro %d | ponta inicial/final %s a %s | limite %d + sentinela | símbolo sincronizado %s",
               FormatarMsc(motor.consulta.de,true),FormatarMsc(motor.consulta.ate,true),motor.consulta.total_nativo,motor.consulta.erro,
               FormatarMsc(motor.consulta.primeiro_nativo,true),FormatarMsc(motor.consulta.ultimo_nativo,true),
               motor.consulta.capacidade,motor.consulta.sincronizado ? "sim" : "não");
   PrintFormat("Início solicitado %s | histórico publicado %s a %s (%I64d) | fronteira ao vivo %s | sincronização do símbolo %s | painel %d ms",
               FormatarMsc(motor.inicio_solicitado,true),FormatarMsc(motor.historico.primeiro,true),FormatarMsc(motor.historico.ultimo,true),
               motor.historico.validos,FormatarMsc(motor.transicao,true),sincronizado ? "sim" : "não",AtualizacaoPainelMs);
   if(ExibirDiagnosticoHistorico)
      for(int i=0;i<4;i++)
        {
         Historico h=cobertura.janelas[i];
         PrintFormat("Cobertura %d min | %s | observada %s a %s | OK %d | pendentes %d | subdivisões %d | tentativas %d | 4407 %d | retornos no intervalo %I64d (provisórios %I64d) | última faixa sem confirmação %s a %s",
                     minutos_hist[i],NomeHistorico(StatusHistorico(h)),FormatarMsc(h.primeiro,true),FormatarMsc(h.ultimo,true),
                     h.blocos_ok,h.blocos_pendentes,h.subdivisoes,h.tentativas,h.erros4407,h.retornos,h.provisorios,
                     FormatarMsc(h.falha_de,true),FormatarMsc(h.falha_ate,true)+" "+h.motivo_falha);
        }
  }

void ReiniciarContadoresDiagnostico(const ulong agora)
  {
   inicio_amostra=agora;
   uptime_amostra=0;
   ultimo_ciclo=agora;
   inicio_local=TimeLocal();
   ZeroMemory(taxas);
   max_niveis=0;
   snapshots_total=0;
   diferentes_total=0;
   book_pendente=subscrito;
   proxima_leitura_book=0;
  }

void ResetarAmostra(const ulong agora)
  {
   ReiniciarContadoresDiagnostico(agora);
   motor.NovaAmostra();
  }

void ReiniciarContexto(const ulong agora)
  {
   cotacao_disponivel=false;
   cotacao_observada=false;
   atualizacao_observada=false;
   ultima_cotacao_msc=0;
   ZeroMemory(cotacao);
   tem_negocio=false;
   proximo_ultimo_negocio=0;
   ZeroMemory(ultimo_negocio);
   ultimo_volume=0;
   if(subscrito && MarketBookRelease(simbolo))
      subscrito=false;
   tentou_subscricao=subscrito;
   consultou_book=false;
   book_tem_valido=false;
   book_atual=false;
   ZeroMemory(book_compra);
   ZeroMemory(book_venda);
   sessao_informada=false;
   proxima_subscricao=0;
   ReiniciarContadoresDiagnostico(agora);
   motor.NovaAmostra(config.minutos);
   SolicitarHistorico();
  }

void AtualizarAmbiente(const ulong agora)
  {
   bool antes_conectado=conectado;
   bool antes_sincronizado=sincronizado;
   conectado=(bool)TerminalInfoInteger(TERMINAL_CONNECTED);
   sincronizado=conectado && SymbolIsSynchronized(simbolo);
   if(antes_conectado && !conectado)
     {
      book_atual=false;
      if(subscrito && MarketBookRelease(simbolo))
         subscrito=false;
     }
   if(sincronizado && !antes_sincronizado)
     {
      proxima_subscricao=0;
      book_pendente=subscrito;
     }
   if(!conectado)
      return;
   string corretora_atual=AccountInfoString(ACCOUNT_COMPANY);
   string servidor_atual=AccountInfoString(ACCOUNT_SERVER);
   bool mudou_feed=(corretora!="" && corretora_atual!="" && corretora_atual!=corretora) ||
                   (servidor!="" && servidor_atual!="" && servidor_atual!=servidor);
   if(corretora_atual!="")
      corretora=corretora_atual;
   if(servidor_atual!="")
      servidor=servidor_atual;
   hora_servidor=TimeTradeServer();
   LerPropriedades();
   if(mudou_feed)
     {
      ReiniciarContexto(agora);
      vencimento=0;
     }
   long expiracao;
   if(sincronizado && SymbolInfoInteger(simbolo,SYMBOL_EXPIRATION_TIME,expiracao) && expiracao>=0 &&
      vencimento!=(datetime)expiracao)
     {
      if(vencimento!=0 || motor.inicio_solicitado>0)
         ReiniciarContexto(agora);
      vencimento=(datetime)expiracao;
      sessao_informada=false;
     }
   origem_incerta=continuo_nome || vencimento<=0 || familia_manual ||
                  (bool)SymbolInfoInteger(simbolo,SYMBOL_CUSTOM);
   sessao=SessaoAtual();
  }

void BuscarUltimos(const ulong agora)
  {
   if((tem_negocio && ultima_cotacao_msc>0) || !cotacao_disponivel || !sincronizado ||
      agora<proximo_ultimo_negocio || (motor.qualidade.pendente && sessao!=SessaoFechada))
      return;
   proximo_ultimo_negocio=agora+30000;
   // Referência inicial separada dos contadores da amostra.
   MqlTick recentes[];
   if(ultima_cotacao_msc<=0)
     {
      ResetLastError();
      int n=CopyTicks(simbolo,recentes,COPY_TICKS_INFO,0,32);
      int erro_info=GetLastError();
      if(n>0 && erro_info==0 && TemFlag(recentes[n-1],TICK_FLAG_BID | TICK_FLAG_ASK))
         ultima_cotacao_msc=recentes[n-1].time_msc;
     }
   if(tem_negocio)
      return;
   EventoFluxo referencia;
   if(motor.UltimaReferencia(referencia))
     {
      ultimo_volume=referencia.volume;
      fonte_ultimo_volume=referencia.fonte==VolumeReal ? "volume_real (referência)" : "volume (referência)";
      ultimo_negocio=referencia.bruto;
      tem_negocio=true;
     }
  }

void AtualizarAmostra(const ulong agora)
  {
   if(agora<proxima_amostra)
      return;
   proxima_amostra=agora+(ulong)TimerMs;
   if(agora>=proxima_revisao)
     {
      AtualizarAmbiente(agora);
      proxima_revisao=agora+1000;
     }
   if(conectado && sincronizado && sessao!=SessaoFechada)
      uptime_amostra+=agora-ultimo_ciclo;
   ultimo_ciclo=agora;
   if(conectado && (sessao!=SessaoFechada || !cotacao_disponivel))
      LerCotacao(agora);
   CapturarTicks(agora);
   SubscreverBook(agora);
   LerBook(agora);
  }

bool InputsValidos()
  {
   string fonte=FontePainel;
   StringTrimLeft(fonte);
   StringTrimRight(fonte);
   bool canto_valido=PosicaoPainel==CORNER_LEFT_UPPER || PosicaoPainel==CORNER_LEFT_LOWER ||
                     PosicaoPainel==CORNER_RIGHT_UPPER || PosicaoPainel==CORNER_RIGHT_LOWER;
   return TimerMs>=10 && TimerMs<=1000 && BlocoHistoricoSeg>=1 && BlocoHistoricoSeg<=120 && JanelaFrequenciaSeg>=1 && JanelaFrequenciaSeg<=300 &&
          ObservacaoMinSeg>=1 && ObservacaoMinSeg<=86400 && NegociosMin>=1 &&
          MathIsValidNumber(AgressorMinPct) && AgressorMinPct>=0 && AgressorMinPct<=100 &&
          MathIsValidNumber(VolumeMinPct) && VolumeMinPct>=0 && VolumeMinPct<=100 &&
          ProfundidadeMin>=1 && ProfundidadeMin<=LIM_BOOK/2 && SnapshotsMin>=1 &&
          MathIsValidNumber(SnapshotsMinPorSeg) && SnapshotsMinPorSeg>0 && SnapshotsMinPorSeg<=20 &&
          IntervalosHistoricosMin>=1 && IntervalosHistoricosMin<=4 && DesatualizadoSeg>=1 &&
          AtualizacaoPainelMs>=100 && AtualizacaoPainelMs<=10000 &&
          LarguraPainel>=420 && LarguraPainel<=1600 && TamanhoFonte>=8 && TamanhoFonte<=16 &&
          StringLen(fonte)>0 && NiveisExibidos>=1 && NiveisExibidos<=20 &&
          canto_valido &&
          FamiliaManual>=FamiliaAutomatica && FamiliaManual<=FamiliaDOL;
  }

int OnInit()
  {
   if(!InputsValidos())
     {
      Print("WDO Diagnóstico: parâmetros inválidos.");
      return INIT_PARAMETERS_INCORRECT;
     }
   simbolo=SimboloMonitorado;
   StringTrimLeft(simbolo);
   StringTrimRight(simbolo);
   if(simbolo=="")
      simbolo=_Symbol;
   if(!IdentificarContrato())
     {
      Print("WDO Diagnóstico: use um contrato WDO/DOL da B3 e configure a família manualmente para nomes não padronizados.");
      return INIT_PARAMETERS_INCORRECT;
     }
   if(!SymbolSelect(simbolo,true))
     {
      Print("WDO Diagnóstico: símbolo monitorado indisponível neste terminal.");
      return INIT_FAILED;
     }
   corretora=AccountInfoString(ACCOUNT_COMPANY);
   servidor=AccountInfoString(ACCOUNT_SERVER);
   LerPropriedades();
   canto_inferior=PosicaoPainel==CORNER_LEFT_LOWER || PosicaoPainel==CORNER_RIGHT_LOWER;
   IndicatorSetString(INDICATOR_SHORTNAME,"WDO Diagnóstico ("+simbolo+")");
   config.inicial=LoteInicial; config.maximo=LoteMaximo; config.sobreposicao_ms=SobreposicaoMs;
   config.bloco_ms=BlocoHistoricoSeg*1000; config.buffer=CapacidadeEventos;
   config.orcamento_ms=OrcamentoMs; config.minutos=InicializacaoMin;
   if(!config.Valida()) return INIT_PARAMETERS_INCORRECT;
   ReiniciarContadoresDiagnostico(GetTickCount64());
   PropriedadesFluxo propriedades_iniciais=motor.propriedades;
   if(!motor.Configurar(config,propriedades_iniciais)) return INIT_FAILED;
   SolicitarHistorico();
   timer_ativo=EventSetMillisecondTimer(TimerMs);
   if(!timer_ativo)
     {
      Print("WDO Diagnóstico: falha ao iniciar o timer. Código ",GetLastError());
      return INIT_FAILED;
     }
   string namespace_base="WDOD."+IntegerToString((long)GetTickCount64())+"."+IntegerToString((long)GetMicrosecondCount());
   for(int indice=0;indice<100;indice++)
     {
      prefixo=namespace_base+"."+IntegerToString(indice)+".";
      if(ObjectFind(0,prefixo+"fundo")<0)
         break;
      prefixo="";
     }
   if(prefixo=="")
      return INIT_FAILED;
   Posicionar(prefixo+"fundo",OBJ_RECTANGLE_LABEL,0,0);
   inicializado=true;
   return INIT_SUCCEEDED;
  }

void OnDeinit(const int motivo)
  {
   inicializado=false;
   if(timer_ativo)
      EventKillTimer();
   if(subscrito)
      MarketBookRelease(simbolo);
   if(prefixo!="")
      ObjectsDeleteAll(0,prefixo,0,-1);
   ChartRedraw();
  }

int OnCalculate(const int rates_total,const int prev_calculated,const int begin,const double &price[])
  {
   if(inicializado)
      AtualizarAmostra(GetTickCount64());
   return rates_total;
  }

void OnTimer()
  {
   if(!inicializado)
      return;
   ulong agora=GetTickCount64();
   ulong prazo_us=GetMicrosecondCount()+(ulong)OrcamentoMs*1000;
   AtualizarAmostra(agora);
   if(GetMicrosecondCount()<prazo_us) ProcessarHistorico(agora,prazo_us);
   if(GetMicrosecondCount()<prazo_us) BuscarUltimos(agora);
   if(agora>=proximo_painel)
     {
      DesenharPainel(agora);
      RegistrarTaxa(agora,1,0,0,0);
      proximo_painel=agora+(ulong)AtualizacaoPainelMs;
     }
  }

void OnChartEvent(const int id,const long &lparam,const double &dparam,const string &sparam)
  {
   if(!inicializado)
      return;
   if(id==CHARTEVENT_CHART_CHANGE)
     {
      proximo_painel=0;
      return;
     }
   if(id!=CHARTEVENT_OBJECT_CLICK || StringFind(sparam,prefixo)!=0)
      return;
   string comando=StringSubstr(sparam,StringLen(prefixo));
   ulong agora=GetTickCount64();
   if(comando=="reset")
     {
      ResetarAmostra(agora);
      if(conectado && sincronizado) LerCotacao(agora);
      CapturarTicks(agora);
     }
   else if(comando=="historico" && ExibirDiagnosticoHistorico)
     {
      // Repetições de clique durante a verificação preservam a consulta em andamento.
      if(!cobertura.ativo && !historico_solicitado)
         SolicitarHistorico();
      pagina=2;
      rolagem=0;
     }
   else if(comando=="relatorio")
      Relatorio(agora);
   else if(comando=="minimizar")
      minimizado=!minimizado;
   else if(comando=="aba0" || comando=="aba1" || comando=="aba2")
     {
      pagina=(int)StringToInteger(StringSubstr(comando,3));
      rolagem=0;
     }
   else if(comando=="subir")
      rolagem=MathMax(0,rolagem-MathMax(1,limite_linhas-1));
   else if(comando=="descer")
      rolagem=MathMin(linha-limite_linhas,rolagem+MathMax(1,limite_linhas-1));
   proximo_painel=0;
  }
