#property version           "1.071"
#property description       "Diagnóstico amostral de negócios, agressão, histórico e book de WDO e DOL"
#property indicator_chart_window
#property indicator_buffers 0
#property indicator_plots   0

#include "FlowAggregation.mqh"

const string VersaoDiagnostico="1.07.1";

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
input JanelaEstabilizacaoFluxo EstabilizacaoNegocios=Estabilizar500;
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
input group "Agregação estabilizada"
input int JanelaPrincipalSeg=10;
input int Janela1Seg=1;
input int Janela2Seg=3;
input int Janela3Seg=5;
input int Janela4Seg=10;
input int Janela5Seg=15;
input int Janela6Seg=30;
input int Janela7Seg=60;
input ENUM_TIMEFRAMES TimeframeAgregacao=PERIOD_M1;
input MetodoVolumeRelativo MetodoRelativo=ReferenciaMediana;
input int AmostrasReferencia=60;
input int AquecimentoReferencia=20;
input double ClassificacaoMinVolume=95.0;
input double ClassificacaoMinNegocios=95.0;
input bool ReiniciarReferenciaAposLacuna=true;
input int CapacidadeAgregacao=50000;
input int CapacidadeNiveisAgregacao=2048;
input int LoteAgregacao=512;
input int CandlesRetidosAgregacao=256;
input int SessoesRetidasAgregacao=8;
input group "Painel"
input int NiveisAgressaoExibidos=10;
input int NiveisRankingAgressao=5;
input bool ExibirVolumeSemClassificacao=true;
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
ulong proxima_revisao, proximo_painel;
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
CFlowAggregation agregacao;
SFlowAggregationConfig config_agregacao;
int janela_agressao,janela_auditoria;
ulong proxima_auditoria;
CHistoricoFluxo cobertura;
datetime inicio_local,inicio_servidor;
TemposAmostraFluxo tempos;
MedicaoFluxo renderizacao,ciclo_indicador,referencias_nativas,cotacao_nativa,tempo_book;
enum OrigemCaptura { PeloCalculo, PeloTimer, PeloReset };
enum FaseCiclo { ConsultaFluxoCiclo,ConsultaHistCiclo,ReconciliacaoCiclo,ProcessamentoCiclo,
                  ReferenciaCiclo,CotacaoCiclo,BookCiclo,AgregacaoCiclo,RenderizacaoCiclo,DemaisCiclo,TotalFases };
const string nomes_fases[TotalFases]={"consulta ao vivo","consulta histórica","reconciliação","processamento",
                                    "referência","cotação","book","agregação","renderização","demais operações"};
const string nomes_eventos[3]={"OnCalculate","OnTimer","RESET"};
ulong fases_pico[TotalFases],geracao_medicao;
OrigemCaptura evento_pico;
int fase_pico;
long consultas_origem[3],eventos_origem[3],bloqueios_origem[3];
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
   return MathMax(0.1,MathMin((double)JanelaFrequenciaSeg,tempos.Total(agora)/1000.0));
  }

void CapturarTicks(const ulong agora,const OrigemCaptura origem)
  {
   long consultas=motor.qualidade.consultas,segmento=motor.qualidade.segmento;
   motor.Atualizar(leitura_cotacao_ok ? cotacao.time_msc : 0,conectado,sincronizado,sessao==SessaoFechada,agora);
   consultas_origem[origem]+=motor.qualidade.consultas-consultas;
   agregacao.Processar(motor,agora,conectado ? hora_servidor : 0);
   if(motor.qualidade.segmento!=segmento) tempos.segmento=agora;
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
   ulong inicio=GetMicrosecondCount();
   bool leu=SymbolInfoTick(simbolo,atual);
   erro_cotacao=GetLastError();
   cotacao_nativa.Somar(GetMicrosecondCount()-inicio);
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
      return hist.registros>0 ? HistParcial : HistIndisponivel;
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

void MedirFases(ulong &somas[])
  {
   somas[ConsultaFluxoCiclo]=motor.qualidade.nativa.soma;
   somas[ConsultaHistCiclo]=cobertura.consulta_nativa.soma;
   somas[ReconciliacaoCiclo]=motor.qualidade.reconciliacao.soma+cobertura.reconciliacao.soma;
   somas[ProcessamentoCiclo]=motor.qualidade.processamento.soma+cobertura.processamento.soma;
   somas[ReferenciaCiclo]=referencias_nativas.soma;
   somas[CotacaoCiclo]=cotacao_nativa.soma;
   somas[BookCiclo]=tempo_book.soma;
   SPerformanceAgregacao m;
   agregacao.Performance(m);
   somas[AgregacaoCiclo]=m.ciclo.soma;
   somas[RenderizacaoCiclo]=renderizacao.soma;
  }

void MedirCiclo(ulong inicio,OrigemCaptura origem,ulong geracao,const ulong &antes[])
  {
   ulong total=GetMicrosecondCount()-inicio;
   if(ciclo_indicador.vezes==0 || total>ciclo_indicador.pico)
     {
      MedirFases(fases_pico);
      ulong medido=0;
      fase_pico=DemaisCiclo; evento_pico=origem;
      for(int i=0;i<DemaisCiclo;i++)
        {
         if(geracao==geracao_medicao && fases_pico[i]>=antes[i]) fases_pico[i]-=antes[i];
         medido+=fases_pico[i];
         if(fase_pico==DemaisCiclo || fases_pico[i]>fases_pico[fase_pico]) fase_pico=i;
        }
      fases_pico[DemaisCiclo]=total>medido ? total-medido : 0;
      if(fases_pico[DemaisCiclo]>fases_pico[fase_pico]) fase_pico=DemaisCiclo;
     }
   ciclo_indicador.Somar(total);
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
   return agora>=ultimo && agora-ultimo>=(ulong)DesatualizadoSeg*1000;
  }

Capacidade CondicaoComum()
  {
   if(!conectado)
      return Desconectado;
   if(sessao==SessaoFechada)
      return Fechado;
   if(!sincronizado)
      return Sincronizando;
   if(tempos.Ativo(GetTickCount64())<(ulong)ObservacaoMinSeg*1000)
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

string TextoDeltaAmostra(const int casas=2)
  { return motor.amostra.compras+motor.amostra.vendas>0 ? Numero(motor.amostra.Delta(),casas) : "N/D"; }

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
   return Numero(agora>=instante ? (double)(agora-instante)/1000.0 : 0,1)+" s"+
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
      atual+=" · amostra com lacuna";
   return atual;
  }

string ResumoDuracoes(const ulong agora)
  {
   ulong ativo=tempos.Ativo(agora),offline=tempos.Desconectado(agora),total=tempos.Total(agora);
   return StringFormat("Duração total %.1f s · Segmento atual %.1f s · Coleta ativa %.1f s · Desconectado %.1f s · Conectado sem coleta %.1f s",
                       total/1000.0,tempos.Segmento(agora)/1000.0,ativo/1000.0,offline/1000.0,(total-ativo-offline)/1000.0);
  }

string ResumoDivergencias()
  {
   return StringFormat("Divergências detectadas %I64d · recuperadas %I64d · reordenações conciliadas %I64d · interrupções efetivas %I64d",
                       motor.qualidade.divergencias,motor.qualidade.divergencias_recuperadas,
                       motor.qualidade.reordenacoes,motor.qualidade.interrupcoes);
  }

string ResumoOcorrencias()
  {
   return StringFormat("Incompatibilidades econômicas %I64d · alterações só de metadados %I64d · consultas incompletas %I64d · falhas persistentes %I64d",
                       motor.qualidade.economicas,motor.qualidade.metadados,motor.qualidade.incompletas,motor.qualidade.persistentes);
  }

string ResumoAlteracoesEconomicas()
  {
   return StringFormat("Consultas com inclusão tardia %I64d · com ausências %I64d · com possíveis correções %I64d",
                       motor.qualidade.inclusoes_tardias,motor.qualidade.ausencias_consulta,motor.qualidade.correcoes_potenciais);
  }

string ResumoEstabilizacao()
  {
   return StringFormat("Estabilização %d ms (%s) · interrupções não recuperáveis %I64d",
                       config.estabilizacao_ms,config.estabilizacao_ms==0 ? "referência" : "experimental",
                       motor.qualidade.interrupcoes);
  }

string SaldosEstabilizacao()
  {
   long provisorios;
   double volume;
   motor.TotaisProvisorios(provisorios,volume);
   return StringFormat("Provisórios %I64d · volume %s | Estabilizados %I64d · volume %s",
                       provisorios,Numero(volume,4),motor.amostra.validos+motor.historico.validos,
                       Numero(motor.amostra.total+motor.historico.total,4));
  }

string InclusoesEstabilizacao()
  {
   return StringFormat("Ocorrências adicionais · antes %I64d · após %I64d · reconciliadas na publicação %I64d",
                       motor.estabilizacao.antes,motor.estabilizacao.apos,motor.estabilizacao.reconciliadas);
  }

string PercentilAtraso(const DistribuicaoAtrasoFluxo &d,int p)
  {
   ulong ms;
   return d.Percentil(p,ms) ? IntegerToString((long)ms) : "N/D";
  }

string ResumoAtraso(const string nome,const DistribuicaoAtrasoFluxo &d)
  {
   if(d.amostras==0) return nome+" · sem medições";
   return StringFormat("%s (ms) · N %I64u · média %.1f · mediana %s · P90 %s · P95 %s · P99 %s · máx. %I64u",
                       nome,d.amostras,d.Media(),PercentilAtraso(d,50),PercentilAtraso(d,90),
                       PercentilAtraso(d,95),PercentilAtraso(d,99),d.maximo);
  }

string ResumoJanelasEstabilizadas()
  {
   string texto=StringFormat("Janelas elegíveis · %I64u sondagens",motor.janelas_estabilizadas.amostras);
   for(int i=0;i<ArraySize(duracoes_janela_fluxo);i++)
      texto+=StringFormat(" · %ds %s",duracoes_janela_fluxo[i],
                          Razao((double)motor.janelas_estabilizadas.elegiveis[i],(double)motor.janelas_estabilizadas.amostras));
   return texto;
  }

string SpreadMT5()
  {
   bool valido=Positivo(cotacao.bid) && Positivo(cotacao.ask) && cotacao.ask>=cotacao.bid && Positivo(ponto);
   return "Spread em unidades internas do MT5 "+(valido ? Numero(PontosCotacao(cotacao.bid,cotacao.ask)/ponto,0) : "N/D");
  }

string FaixaInterrupcao(const LacunaFluxo &lacuna)
  {
   return "Faixa da interrupção (mercado) "+FormatarMsc(lacuna.de,true)+" a "+FormatarMsc(lacuna.ate,true);
  }

string EvidenciaInterrupcao(const LacunaFluxo &lacuna)
  {
   return "Evidência "+FormatarMsc(lacuna.evidencia_de,true)+" a "+FormatarMsc(lacuna.evidencia_ate,true)+
          (lacuna.registros<0 ? " · multiplicidade N/D" :
           StringFormat(" · ausentes %d · ocorrências adicionais %d · afetados %I64d",lacuna.ausentes,lacuna.incluidos,lacuna.registros));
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

enum EstiloLinha { LinhaNormal, LinhaSecao, LinhaCabecalhoBook, LinhaCompra, LinhaVenda, LinhaAgressao };
const int limite_texto_rotulo=63; // Unidades UTF-16 aceitas por OBJPROP_TEXT no OBJ_LABEL.
struct ItemPainel
  {
   EstiloLinha estilo;
   string texto;
   color cor;
   double volume, preco, proporcao;
   string colunas_agressao[5];
   double proporcao_compra,proporcao_venda;
   color cor_delta;
  };
ItemPainel itens[];
bool fonte_medida;
bool linhas_com_colunas[1024];

void GuardarLinha(const string texto,const color tinta,const EstiloLinha estilo= LinhaNormal)
  {
   if(linha>=ArraySize(itens) && ArrayResize(itens,linha+64)!=linha+64)
      return;
   itens[linha].estilo=estilo;
   itens[linha].texto=texto;
   itens[linha].cor=tinta;
   linha++;
  }

int LarguraTexto(const string texto)
  {
   uint largura,altura;
   if(fonte_medida && TextGetSize(texto,largura,altura)) return (int)largura;
   return (int)MathCeil(StringLen(texto)*TamanhoFonte*1.4*MathMax(1.0,TerminalInfoInteger(TERMINAL_SCREEN_DPI)/96.0));
  }

void Linha(const string texto,const color tinta=C'241,245,249',const EstiloLinha estilo=LinhaNormal)
  {
   int largura=painel_w-32;
   string restante=texto;
   while(StringLen(restante)>limite_texto_rotulo || (StringLen(restante)>1 && LarguraTexto(restante)>largura))
     {
      int a=1,b=MathMin(StringLen(restante)-1,limite_texto_rotulo);
      while(a<b)
        {
         int meio=(a+b+1)/2;
         if(LarguraTexto(StringSubstr(restante,0,meio))<=largura) a=meio;
         else b=meio-1;
        }
      int corte=a;
      while(corte>0 && StringGetCharacter(restante,corte)!=' ') corte--;
      if(corte==0) corte=a;
      uint unidade=StringGetCharacter(restante,corte);
      if(unidade>=0xDC00 && unidade<=0xDFFF) corte=corte>1 ? corte-1 : 2;
      GuardarLinha(StringSubstr(restante,0,corte),tinta,estilo);
      restante=StringSubstr(restante,corte);
      StringTrimLeft(restante);
     }
   GuardarLinha(restante,tinta,estilo);
  }

void Secao(const string titulo)
  {
   Linha(titulo,cor_azul,LinhaSecao);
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
         (spread_valido && grade_ok ? Numero(em_ticks) : "N/D")+" tick(s)");
   Linha(SpreadMT5());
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
   Linha("Volume total "+(motor.amostra.validos>0 ? Numero(motor.amostra.total) : "N/D")+" · Maior "+PositivoTexto(motor.amostra.maior)+
         " · Média "+(motor.amostra.validos>0 ? Numero(motor.amostra.total/(double)motor.amostra.validos) : "N/D"));
   Linha("Fonte "+FonteVolume()+" · volume_real "+Razao((double)motor.amostra.com_real,(double)motor.amostra.candidatos)+
         " · volume "+Razao((double)motor.amostra.com_inteiro,(double)motor.amostra.candidatos)+
         " · válido "+Razao((double)motor.amostra.validos,(double)motor.amostra.candidatos));
   Secao("CONTINUIDADE E DURAÇÃO");
   Linha(TextoContinuidade()+(motor.consulta.erro!=0 ? " · código "+IntegerToString(motor.consulta.erro) : ""),
         motor.qualidade.interrupcoes>0 || motor.qualidade.pendente ? cor_amarela : cor_secundaria);
   Linha(ResumoDivergencias());
   Linha(ResumoOcorrencias());
   Linha(ResumoAlteracoesEconomicas());
   LacunaFluxo lacuna;
   if(motor.LacunaDoSegmento(motor.qualidade.segmento,lacuna))
     {
      Linha(FaixaInterrupcao(lacuna),cor_amarela);
      Linha("Motivo da interrupção · "+lacuna.motivo,cor_amarela);
      Linha(EvidenciaInterrupcao(lacuna),cor_amarela);
     }
   if(motor.qualidade.reordenacoes>0)
      Linha("Multiplicidades preservadas · ordem dentro do milissegundo indeterminada",cor_secundaria);
   Linha("Início local "+FormatarHora(inicio_local,TIME_DATE|TIME_SECONDS)+" · início no servidor (estimado) "+
         FormatarHora(inicio_servidor,TIME_DATE|TIME_SECONDS),cor_secundaria);
   Linha(ResumoDuracoes(agora));
   Linha(StringFormat("Segmento %I64d · reconciliados %I64d · consultas %I64d · erros %I64d · buffer %d/%d",
                     motor.qualidade.segmento,motor.qualidade.reconciliados,motor.qualidade.consultas,
                     motor.qualidade.erros,motor.Ocupacao(),config.buffer));
   Linha(StringFormat("Ciclo médio %.3f ms · pico %.3f ms · painel %.1f atualizações/s",
                     ciclo_indicador.Media()/1000.0,ciclo_indicador.pico/1000.0,recentes.paineis/SegundosTaxas(agora)),cor_secundaria);
   Secao("ESTABILIZAÇÃO DOS NEGÓCIOS");
   Linha(ResumoEstabilizacao());
   Linha(SaldosEstabilizacao());
   Linha(InclusoesEstabilizacao());
   Linha(ResumoAtraso("Da primeira observação até a inclusão",motor.estabilizacao.desde_observacao));
   Linha(ResumoAtraso("Da publicação até a inclusão",motor.estabilizacao.desde_publicacao));
   Linha(ResumoAtraso("Da aceitação até a publicação",motor.estabilizacao.tempo_publicacao));
   Linha("Atrasos locais observados · percentis por limite superior",cor_secundaria);
   if(motor.diagnostico_excedentes_limitado)
      Linha("Limite de memória para medir excedentes publicados",cor_amarela);
   InclusaoTardiaFluxo evidencia;
   if(motor.UltimaInclusao(evidencia))
     {
      Linha(StringFormat("Última inclusão %s · %s · %d ocorrências · volume %s",
                         FormatarMsc(evidencia.msc,true),evidencia.apos ? "após publicação" : "provisória",
                         evidencia.adicionais,Numero(evidencia.volume,4)),cor_secundaria);
      Linha(StringFormat("Relógio local monotônico (ms) · primeiro %s · publicação %s · inclusão %I64u",
                         evidencia.tem_primeiro ? IntegerToString((long)evidencia.primeiro_ms) : "N/D",
                         evidencia.tem_publicacao ? IntegerToString((long)evidencia.publicado_ms) : "N/D",
                         evidencia.identificado_ms),cor_secundaria);
     }
   Linha(ResumoJanelasEstabilizadas());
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
   Linha("Delta "+TextoDeltaAmostra()+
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
      long de,ate;
      if(cobertura.FaixaEmProcessamento(de,ate))
         Linha("Faixa em processamento "+FormatarMsc(de,true)+" a "+FormatarMsc(ate,true),cor_secundaria);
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
           {
            Linha(StringFormat("Blocos OK %d · pendentes %d · subdivisões %d · consultas %d · rejeitadas %d · 4407 %d",
                              hist.blocos_ok,hist.blocos_pendentes,hist.subdivisoes,hist.consultas,hist.tentativas,hist.erros4407),cor_secundaria);
            Linha(StringFormat("Retornos nativos %I64d · registros aceitos %I64d · negócios válidos %I64d",
                              hist.retornos,hist.registros,hist.negocios.validos),cor_secundaria);
           }
         if(hist.lacunas>0)
           {
            Linha("Última faixa pendente "+FormatarMsc(hist.falha_de,true)+" a "+FormatarMsc(hist.falha_ate,true),cor_amarela);
            Linha(hist.motivo_falha,cor_amarela);
           }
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

string MedidaAgressao(const SRazaoFluxo &r,string unidade="")
  { return r.disponivel ? Numero(r.valor)+unidade : "N/D"; }

color CorDelta(const double delta)
  { return delta>0 ? cor_verde : (delta<0 ? cor_vermelha : cor_secundaria); }

string MetodoReferencia()
  {
   if(MetodoRelativo==ReferenciaMedia) return "Média";
   if(MetodoRelativo==ReferenciaPercentil) return "Percentil empírico";
   return "Mediana";
  }

string TextoVolumeRelativo(int i,SerieVolume serie,bool motivo=true)
  {
   SVolumeRelativo relativa=agregacao.VolumeRelativo(i,serie);
   switch(relativa.estado)
     {
      case RelativoDisponivel: return Numero(relativa.valor)+(MetodoRelativo==ReferenciaPercentil ? "%" : "×");
      case RelativoAquecendo: return motivo ? "N/D · referência insuficiente" : "N/D";
      case RelativoZero: return motivo ? "N/D · referência zero" : "N/D";
      case RelativoSemSessao: return motivo ? "N/D · sessão indisponível" : "N/D";
     }
   return motivo ? "N/D · janela indisponível" : "N/D";
  }

string EstadoJanelaAgressao(const SWindowFlow &j)
  { return NomeAgregacao(j.qualidade.VolumeElegivel() ? j.qualidade.agressor : j.qualidade.temporal); }

string ResumoJanelaAgressao(int i,const SWindowFlow &j)
  {
   return StringFormat("%ds  C %s  V %s  Δ %s  Rel. %s",j.segundos,Numero(j.totais.compra),Numero(j.totais.venda),
                       MedidaAgressao(j.DeltaObservado()),TextoVolumeRelativo(i,SerieTotal,false));
  }

void LinhaTabelaAgressao(const string &celulas[],const double compra,const double venda,const color delta)
  {
   bool cabe=true;
   int largura=(painel_w-24)/5-6;
   for(int i=0;i<5;i++)
      if(StringLen(celulas[i])>limite_texto_rotulo || LarguraTexto(celulas[i])>largura) cabe=false;
   if(!cabe)
     {
      if(celulas[0]=="Venda") Linha("Venda / Preço / Compra / Delta / Total",cor_secundaria);
      else
        {
         Linha("Preço "+celulas[1]+" · total "+celulas[4]);
         Linha("V "+celulas[0]+" · C "+celulas[2]+" · Δ "+celulas[3],delta);
        }
      return;
     }
   int pos=linha;
   GuardarLinha("",cor_texto,LinhaAgressao);
   if(linha==pos) return;
   for(int i=0;i<5;i++) itens[pos].colunas_agressao[i]=celulas[i];
   itens[pos].proporcao_compra=compra;
   itens[pos].proporcao_venda=venda;
   itens[pos].cor_delta=delta;
  }

string DestaqueAgressao(CriterioNivel criterio,string nome)
  {
   SPriceLevelFlow r;
   if(!agregacao.NivelNoRanking(criterio,0,r)) return nome+" N/D";
   double valor=r.totais.Total();
   SRazaoFluxo concentracao=r.concentracao_total;
   if(criterio==RankingCompra) { valor=r.totais.compra; concentracao=r.concentracao_compra; }
   if(criterio==RankingVenda) { valor=r.totais.venda; concentracao=r.concentracao_venda; }
   bool delta=criterio==RankingDeltaPositivo || criterio==RankingDeltaNegativo;
   return nome+" "+Preco(PrecoDoIndice(r.indice,tick_size))+" · "+
          (delta ? MedidaAgressao(r.totais.DeltaObservado()) : Numero(valor))+" · "+MedidaAgressao(concentracao,"%")+
          (delta ? " do volume total" : "");
  }

void PaginaAgressao()
  {
   SWindowFlow j;
   if(!agregacao.ConsultarJanela(janela_agressao,j)) return;
   SConsumidorAgregacao c;
   agregacao.Consumidor(c);
   SFlowTotals t=j.totais;
   bool elegivel=j.qualidade.VolumeElegivel();
   Secao("NEGÓCIOS ESTABILIZADOS");
   Linha(StringFormat("%s · segmento %I64d · %d ms · %ds",simbolo,j.qualidade.segmento,
                      config.estabilizacao_ms,j.segundos));
   Linha("Cobertura estabilizada do motor "+FormatarMsc(c.fronteira_engine,true));
   Linha(EstadoJanelaAgressao(j),elegivel && j.qualidade.agressor!=FAClassificacao ? cor_secundaria : cor_amarela);
   if(j.qualidade.ate>0)
      Linha("De "+FormatarMsc(j.qualidade.de_exclusivo+1,true)+" a "+FormatarMsc(j.qualidade.ate,true));
   if(c.falhas_identidade>0)
      Linha(StringFormat("%I64d divergências nas somas por preço",c.falhas_identidade),cor_amarela);
   if(c.pendentes>0)
      Linha(StringFormat("%I64d negócios pendentes de agregação",c.pendentes),cor_amarela);
   if(j.qualidade.temporal==FAPerda && c.perdidos>0)
      Linha(StringFormat("Última perda no cursor · IDs %I64d a %I64d",c.perda_de,c.perda_ate),cor_amarela);
   Linha("Compra "+Numero(t.compra),cor_verde);
   Linha("Venda "+Numero(t.venda),cor_vermelha);
   if(ExibirVolumeSemClassificacao)
      Linha("Sem lado "+Numero(t.SemClassificacao())+" · amb. "+Numero(t.ambiguo)+" · desc. "+Numero(t.desconhecido),cor_secundaria);
   Linha("Total "+Numero(t.Total())+" · "+IntegerToString(t.negocios)+" negócios");
   SRazaoFluxo delta=j.DeltaObservado();
   Linha("Delta "+MedidaAgressao(delta)+" · "+MedidaAgressao(t.DeltaPct(),"%"),CorDelta(delta.valor));
   Linha("Predominância · C "+MedidaAgressao(t.PredCompra(),"%")+" · V "+MedidaAgressao(t.PredVenda(),"%"));
   Linha("Classificação · volume "+MedidaAgressao(t.CoberturaVolume(),"%")+" · negócios "+MedidaAgressao(t.CoberturaNegocios(),"%"));
   Linha("Por segundo · "+(elegivel ? Numero(j.NegociosPorSegundo())+" negócios · "+Numero(j.VolumePorSegundo())+" volume" : "N/D"));
   Linha("Volume médio "+MedidaAgressao(t.Media())+" · maior "+(t.negocios ? Numero(t.maior) : "N/D"));
   Linha("Amplitude "+(t.negocios ? IntegerToString(j.AmplitudeTicks())+" ticks" : "N/D")+" · "+IntegerToString(j.niveis)+" níveis");
   if(t.no_primeiro>1 || t.no_ultimo>1)
      Linha("Ordem intramilissegundo indeterminada nos extremos",cor_amarela);

   agregacao.PrepararRankings(janela_agressao,MathMax(NiveisAgressaoExibidos,NiveisRankingAgressao));
   Secao("AGRESSÃO POR PREÇO");
   string colunas[5]={"Venda","Preço","Compra","Delta","Total"};
   LinhaTabelaAgressao(colunas,0,0,cor_secundaria);
   SPriceLevelFlow r;
   double max_compra=agregacao.NivelNoRanking(RankingCompra,0,r) ? r.totais.compra : 0;
   double max_venda=agregacao.NivelNoRanking(RankingVenda,0,r) ? r.totais.venda : 0;
   for(int i=0;i<NiveisAgressaoExibidos && agregacao.NivelNoRanking(RankingPreco,i,r);i++)
     {
      SRazaoFluxo delta_nivel=r.totais.DeltaObservado();
      colunas[0]=Numero(r.totais.venda); colunas[1]=Preco(PrecoDoIndice(r.indice,tick_size));
      colunas[2]=Numero(r.totais.compra); colunas[3]=MedidaAgressao(delta_nivel);
      colunas[4]=Numero(r.totais.Total());
      LinhaTabelaAgressao(colunas,RazaoFluxo(r.totais.compra,max_compra).valor,
                         RazaoFluxo(r.totais.venda,max_venda).valor,CorDelta(delta_nivel.valor));
     }

   Secao("CONCENTRAÇÃO DE VOLUME EXECUTADO");
   Linha(DestaqueAgressao(RankingCompra,"Maior compra"),cor_verde);
   Linha(DestaqueAgressao(RankingVenda,"Maior venda"),cor_vermelha);
   Linha(DestaqueAgressao(RankingTotal,"Maior volume"));
   Linha(DestaqueAgressao(RankingDeltaPositivo,"Maior delta +"),cor_verde);
   Linha(DestaqueAgressao(RankingDeltaNegativo,"Maior delta −"),cor_vermelha);
   for(int i=0;i<NiveisRankingAgressao && agregacao.NivelNoRanking(RankingTotal,i,r);i++)
      Linha(Preco(PrecoDoIndice(r.indice,tick_size))+" · "+Numero(r.totais.Total())+
            " · "+MedidaAgressao(r.concentracao_total,"%"),cor_secundaria);

   Secao("VOLUME RELATIVO");
   SVolumeBaseline ref;
   agregacao.ConsultarReferencia(janela_agressao,SerieTotal,ref);
   Linha(StringFormat("%s · %d/%d amostras para aquecer",MetodoReferencia(),ref.amostras,AquecimentoReferencia));
   if(!ref.pronta) Linha(NomeAgregacao(FAReferencia),cor_amarela);
   if(ref.amostras>0)
     {
      Linha("Média "+Numero(ref.media)+" · mediana "+Numero(ref.mediana));
      Linha("P90 "+Numero(ref.p90)+" · P95 "+Numero(ref.p95)+" · P99 "+Numero(ref.p99));
     }
   Linha("Total "+TextoVolumeRelativo(janela_agressao,SerieTotal));
   Linha("Compra "+TextoVolumeRelativo(janela_agressao,SerieCompra),cor_verde);
   Linha("Venda "+TextoVolumeRelativo(janela_agressao,SerieVenda),cor_vermelha);
   Linha("Frequência "+TextoVolumeRelativo(janela_agressao,SerieNegocios),cor_secundaria);
   Secao("COMPARAÇÃO DE JANELAS");
   for(int i=0;i<FA_JANELAS;i++)
      if(agregacao.ConsultarJanela(i,j,false))
        {
         Linha(ResumoJanelaAgressao(i,j),CorDelta(j.DeltaObservado().valor));
         Linha(EstadoJanelaAgressao(j),j.qualidade.VolumeElegivel() && j.qualidade.agressor!=FAClassificacao ?
               cor_secundaria : cor_amarela);
        }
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
           const bool ativo=false,const bool permitido=true,const string curto="")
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
   bool abreviar=curto!="" && LarguraTexto(texto)>w-8;
   ObjectSetString(0,nome,OBJPROP_TEXT,abreviar ? curto : texto);
   ObjectSetString(0,nome,OBJPROP_TOOLTIP,abreviar ? texto : "\n");
  }

void ApagarColunasAgressao(const string id)
  {
   for(int i=0;i<5;i++) ApagarObjeto(prefixo+id+".a"+IntegerToString(i));
   ApagarObjeto(prefixo+id+".ac");
   ApagarObjeto(prefixo+id+".av");
  }

void ApagarLinha(const int slot)
  {
   string id="linha."+IntegerToString(slot);
   ApagarObjeto(prefixo+id);
   ApagarObjeto(prefixo+id+".barra");
   ApagarObjeto(prefixo+id+".compra");
   ApagarObjeto(prefixo+id+".venda");
   if(slot<ArraySize(linhas_com_colunas) && linhas_com_colunas[slot])
     {
      ApagarColunasAgressao(id);
      linhas_com_colunas[slot]=false;
     }
  }

void DesenharLinha(const int slot,const int y,const ItemPainel &item)
  {
   string id="linha."+IntegerToString(slot);
   bool tinha_colunas=slot<ArraySize(linhas_com_colunas) && linhas_com_colunas[slot];
   if(item.estilo==LinhaAgressao)
     {
      if(!tinha_colunas)
        {
         ApagarObjeto(prefixo+id);
         ApagarObjeto(prefixo+id+".barra");
         ApagarObjeto(prefixo+id+".compra");
         ApagarObjeto(prefixo+id+".venda");
         if(slot<ArraySize(linhas_com_colunas)) linhas_com_colunas[slot]=true;
        }
      int largura=(painel_w-24)/5;
      for(int i=0;i<5;i++)
        {
         color tinta=i==0 ? cor_vermelha : (i==2 ? cor_verde : (i==3 ? item.cor_delta : cor_texto));
         Rotulo(id+".a"+IntegerToString(i),12+i*largura+largura/2,y,item.colunas_agressao[i],tinta,ANCHOR_UPPER);
        }
      double proporcoes[2];
      proporcoes[0]=item.proporcao_venda; proporcoes[1]=item.proporcao_compra;
      for(int i=0;i<2;i++)
        {
         string barra=id+(i==0 ? ".av" : ".ac");
         color tinta=i==0 ? cor_vermelha : cor_verde;
         int tamanho=(int)(proporcoes[i]*(largura-8));
         if(tamanho>0) Retangulo(barra,16+2*i*largura,y+altura_linha-3,tamanho,2,tinta,tinta);
         else ApagarObjeto(prefixo+barra);
        }
      return;
     }
   if(tinha_colunas)
     {
      ApagarColunasAgressao(id);
      linhas_com_colunas[slot]=false;
     }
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
   fonte_medida=TextSetFont(FontePainel,-10*TamanhoFonte,FW_NORMAL);
   uint largura_texto,altura_texto=0;
   if(fonte_medida) TextGetSize("Ágj",largura_texto,altura_texto);
   altura_linha=(int)MathMax(MathMax(16,TamanhoFonte*1.55+3),altura_texto+3);
   int topo=altura_linha+12;
   int abas=2*altura_linha+20;
   int corpo=3*altura_linha+30;
   int colunas_janelas=(painel_w-22)/MathMax(24,LarguraTexto("300s")+12);
   colunas_janelas=MathMax(1,MathMin(FA_JANELAS,colunas_janelas));
   if(pagina==3)
      corpo+=((FA_JANELAS+colunas_janelas-1)/colunas_janelas)*(altura_linha+7);
   bool compacto=minimizado || grafico_h<corpo+2*altura_linha+40;
   linha=0;
   if(!compacto)
     {
      Taxas recentes=TaxasRecentes(agora);
      switch(pagina)
        {
         case 1: PaginaBook(agora,recentes); break;
         case 2: PaginaHistorico(agora,recentes); break;
         case 3: PaginaAgressao(); break;
         default: PaginaAmostra(agora,recentes); break;
        }
      Linha("Avaliação da amostra observada · cobertura integral não verificada",cor_secundaria);
     }
   int vagas=(int)MathMax(0,(grafico_h-corpo-24)/altura_linha);
   bool paginado=!compacto && linha>vagas;
   limite_linhas=compacto ? 0 : (paginado ? MathMax(1,(grafico_h-corpo-altura_linha-32)/altura_linha) : linha);
   rolagem=MathMax(0,MathMin(rolagem,linha-limite_linhas));
   painel_h=compacto ? topo+altura_linha+12 : corpo+limite_linhas*altura_linha+12;
   if(paginado)
      painel_h+=altura_linha+8;
   bool direita=PosicaoPainel==CORNER_RIGHT_UPPER || PosicaoPainel==CORNER_RIGHT_LOWER;
   painel_x=direita ? grafico_w-painel_w-6 : 6;
   painel_y=canto_inferior ? (int)MathMax(4,grafico_h-painel_h-6) : 6;
   Retangulo("fundo",0,0,painel_w,painel_h,cor_fundo,cor_borda);
   string titulo="WDO ORDER FLOW / DIAGNÓSTICO "+VersaoDiagnostico;
   if(LarguraTexto(titulo)>painel_w-30) titulo="DIAGNÓSTICO "+VersaoDiagnostico;
   Rotulo("titulo",12,6,titulo,cor_texto);
   int largura=(painel_w-30)/4;
   Botao("reset",9,topo,largura,"RESET",false,true,"↺");
   Botao("historico",13+largura,topo,largura,"HISTÓRICO",false,ExibirDiagnosticoHistorico,"H");
   Botao("relatorio",17+largura*2,topo,largura,"RELATÓRIO",false,true,"R");
   Botao("minimizar",21+largura*3,topo,largura,minimizado ? "EXPANDIR" : "MINIMIZAR",false,true,minimizado ? "+" : "−");
   if(compacto)
     {
      ApagarObjeto(prefixo+"aba0");
      ApagarObjeto(prefixo+"aba1");
      ApagarObjeto(prefixo+"aba2");
      ApagarObjeto(prefixo+"aba3");
     }
   else
     {
      int aba_w=(painel_w-30)/4;
      Botao("aba0",9,abas,aba_w,"AMOSTRA",pagina==0,true,"A");
      Botao("aba1",13+aba_w,abas,aba_w,"BOOK",pagina==1,ExibirBook,"B");
      Botao("aba2",17+aba_w*2,abas,aba_w,"COBERTURA",pagina==2,true,"C");
      Botao("aba3",21+aba_w*3,abas,aba_w,"AGRESSÃO",pagina==3,true,"AG");
      for(int i=0;i<limite_linhas;i++)
         DesenharLinha(i,corpo+i*altura_linha,itens[rolagem+i]);
     }
   for(int i=0;i<FA_JANELAS;i++)
     {
      string id="janela."+IntegerToString(i);
      if(!compacto && pagina==3)
        {
         int passo=(painel_w-20)/colunas_janelas;
         int x=10+(i%colunas_janelas)*passo;
         int y=3*altura_linha+30+(i/colunas_janelas)*(altura_linha+7);
         Botao(id,x,y,passo-3,IntegerToString(config_agregacao.segundos[i])+"s",i==janela_agressao);
        }
      else ApagarObjeto(prefixo+id);
     }
   for(int i=limite_linhas;i<linhas_anteriores;i++)
      ApagarLinha(i);
   linhas_anteriores=limite_linhas;
   if(paginado)
     {
      int y=corpo+limite_linhas*altura_linha+2;
      Rotulo("paginacao",12,y+3,StringFormat("%d–%d/%d",rolagem+1,rolagem+limite_linhas,linha),cor_secundaria);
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

void RelatarMedicao(const string nome,const MedicaoFluxo &medicao)
  {
   if(medicao.vezes==0) { Print("Tempo | ",nome," | sem medições"); return; }
   PrintFormat("Tempo | %s | último %I64u us | média %.1f us | pico %I64u us | P95 até %I64u us | P99 até %I64u us | medições %I64u",
               nome,medicao.ultima,medicao.Media(),medicao.pico,medicao.TetoPercentil(95),medicao.TetoPercentil(99),medicao.vezes);
  }

string TextoConcentracoesAgressao()
  {
   return "Concentrações da janela selecionada | "+DestaqueAgressao(RankingCompra,"Compra")+" | "+
          DestaqueAgressao(RankingVenda,"Venda")+" | "+DestaqueAgressao(RankingTotal,"Volume")+" | "+
          DestaqueAgressao(RankingDeltaPositivo,"Delta +")+" | "+DestaqueAgressao(RankingDeltaNegativo,"Delta −");
  }

void RelatorioAgressao()
  {
   agregacao.PrepararRankings(janela_agressao,MathMax(NiveisAgressaoExibidos,NiveisRankingAgressao));
   SConsumidorAgregacao c;
   agregacao.Consumidor(c);
   PrintFormat("Agregação | %s | segmento %I64d (anterior %I64d) | estabilizado %s | consumidos %I64d, válidos %I64d, pendentes %I64d | último ID %I64d | perdas %I64d | reinícios %I64d",
               simbolo,c.segmento,c.anterior,FormatarMsc(c.fronteira_engine,true),c.consumidos,c.validos,
               c.pendentes,c.id,c.perdidos,c.reinicios);
   if(c.perdidos>0)
      PrintFormat("Agregação | última perda IDs %I64d a %I64d | faixa de mercado conhecida %s a %s",
                  c.perda_de,c.perda_ate,FormatarMsc(c.perda_msc_de,true),FormatarMsc(c.perda_msc_ate,true));
   PrintFormat("Agregação | retidos %d/%d | níveis %d/%d | excedentes por limite de registros %I64d e de níveis %I64d | memória estimada %I64d bytes | evidências pós-publicação %I64d (última ID %I64d em %s), lacunas do cursor de evidências %I64d",
               c.retidos,config_agregacao.retencao,c.niveis_ativos,config_agregacao.niveis,c.limite_retencao,
               c.limite_niveis,agregacao.Bytes(),c.evidencias,c.ultima_evidencia,FormatarMsc(c.ultimo_tardio,true),c.evidencias_perdidas);
   PrintFormat("Agregação | %d ms | janela selecionada %ds | batch %d | candles %s | %s | ref. %d mín. %d | classificação vol. %.2f%% neg. %.2f%% | reset referência em lacuna %s | sem candle %I64d, sem sessão %I64d | conferências %I64d, divergências %I64d",
               config.estabilizacao_ms,config_agregacao.segundos[janela_agressao],config_agregacao.lote,
               EnumToString(config_agregacao.timeframe),MetodoReferencia(),AmostrasReferencia,AquecimentoReferencia,
               ClassificacaoMinVolume,ClassificacaoMinNegocios,ReiniciarReferenciaAposLacuna ? "sim" : "não",
               c.sem_candle,c.sem_sessao,c.auditorias,c.falhas_identidade);
   for(int i=0;i<FA_JANELAS;i++)
     {
      SWindowFlow j;
      SVolumeBaseline ref;
      long aptas,sondas;
      if(!agregacao.ConsultarJanela(i,j)) continue;
      agregacao.ConsultarReferencia(i,SerieTotal,ref);
      agregacao.Elegibilidade(i,aptas,sondas);
      PrintFormat("Agregação | %s | %s | total %s, sem lado %s, negócios %d, níveis %d, amplitude %I64d ticks | ref. %d, mediana %s, relativo C %s V %s | elegíveis %I64d/%I64d",
                  ResumoJanelaAgressao(i,j),EstadoJanelaAgressao(j),Numero(j.totais.Total()),Numero(j.totais.SemClassificacao()),
                  j.totais.negocios,j.niveis,j.AmplitudeTicks(),ref.amostras,ref.amostras>0 ? Numero(ref.mediana) : "N/D",
                  TextoVolumeRelativo(i,SerieCompra,false),TextoVolumeRelativo(i,SerieVenda,false),aptas,sondas);
     }
   Print(TextoConcentracoesAgressao());
   string destaques="";
   SPriceLevelFlow nivel;
   for(int i=0;i<NiveisRankingAgressao && agregacao.NivelNoRanking(RankingTotal,i,nivel);i++)
      destaques+=" | "+Preco(PrecoDoIndice(nivel.indice,tick_size))+" "+MedidaAgressao(nivel.concentracao_total,"%");
   if(destaques!="") Print("Ranking de volume executado",destaques);
   SPerformanceAgregacao perf;
   agregacao.Performance(perf);
   RelatarMedicao("Consumo e atualização da agregação",perf.ciclo);
   RelatarMedicao("Expiração da agregação",perf.expiracao);
   RelatarMedicao("Referências da agregação",perf.estatistica);
   RelatarMedicao("Ranking da agregação",perf.ranking);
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
   string resumo=StringFormat("WDO Order Flow Pro "+VersaoDiagnostico+" | %s / %s | %s %s | venc. %s | %s",
                              corretora,servidor,simbolo,familia_texto,FormatarHora(vencimento,TIME_DATE),
                              EstadoAtual());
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
   RelatorioAgressao();
   Print(ResumoDuracoes(agora));
   PrintFormat("Relógio | início no servidor (estimado) %s | servidor atual (estimado) %s",
               FormatarHora(inicio_servidor,TIME_DATE|TIME_SECONDS),FormatarHora(hora_servidor,TIME_DATE|TIME_SECONDS));
   Print(ResumoDivergencias());
   Print(ResumoOcorrencias());
   Print(ResumoAlteracoesEconomicas());
   Print(ResumoEstabilizacao());
   Print(SaldosEstabilizacao());
   Print(InclusoesEstabilizacao());
   Print(ResumoAtraso("Da primeira observação até a inclusão",motor.estabilizacao.desde_observacao));
   Print(ResumoAtraso("Da publicação até a inclusão",motor.estabilizacao.desde_publicacao));
   Print(ResumoAtraso("Da aceitação até a publicação",motor.estabilizacao.tempo_publicacao));
   PrintFormat("Atrasos locais observados | percentis por limite superior | %I64d ocorrências sem primeira observação registrada",
               motor.estabilizacao.sem_medicao);
   if(motor.diagnostico_excedentes_limitado) Print("Limite de memória para medir excedentes publicados");
   Print(ResumoJanelasEstabilizadas());
   long primeiro_id,ultimo_id,provisorio_de,provisorio_ate;
   motor.LimitesEstabilizados(primeiro_id,ultimo_id);
   PrintFormat("IDs estabilizados retidos | %I64d a %I64d%s",primeiro_id,ultimo_id,
               primeiro_id>ultimo_id ? " (vazio)" : "");
   if(motor.FaixaProvisoria(provisorio_de,provisorio_ate))
      Print("Faixa provisória | ",FormatarMsc(provisorio_de,true)," a ",FormatarMsc(provisorio_ate,true));
   Print(SpreadMT5());
   ContinuidadeFluxo continuidade;
   motor.Continuidade(continuidade);
   PrintFormat("Segmento %I64d | início de mercado %s | início local %s | fronteira lida %s | estabilizada %s | continuidade confirmada %s | faixa pendente %s a %s",
               continuidade.segmento,FormatarMsc(continuidade.inicio_msc,true),
               FormatarHora(continuidade.inicio_local,TIME_DATE|TIME_SECONDS),FormatarMsc(continuidade.confirmado_ate,true),
               FormatarMsc(continuidade.estabilizado_ate,true),continuidade.confirmado ? "sim" : "não",
               FormatarMsc(continuidade.pendente_de,true),FormatarMsc(continuidade.pendente_ate,true));
   Print("Ordem cronológica dentro de um milissegundo indeterminada pelo feed");
   if(motor.qualidade.ultima_divergencia!="")
     {
      ConsultaFluxo divergente=motor.consulta_divergente;
      int ausentes,incluidos;
      motor.ContagensUltimaDivergencia(ausentes,incluidos);
      PrintFormat("Última divergência | %s | evidência %s a %s",
                  motor.qualidade.ultima_divergencia,FormatarMsc(motor.qualidade.evidencia_de,true),FormatarMsc(motor.qualidade.evidencia_ate,true));
      PrintFormat("Consulta da divergência | pedido %s a %s | retorno nativo %d (na faixa %d) | erro %d | sincronizada %s | saturada %s | ausentes %d | adicionais %d",
                  FormatarMsc(divergente.de,true),FormatarMsc(divergente.ate,true),divergente.total_nativo,divergente.n,
                  divergente.erro,divergente.sincronizado ? "sim" : "não",divergente.saturado ? "sim" : "não",ausentes,incluidos);
     }
   LacunaFluxo lacuna;
   if(motor.LacunaDoSegmento(motor.qualidade.segmento,lacuna))
     {
      PrintFormat("Última interrupção | segmento %I64d | detectada em %s (local) | %s",
                  lacuna.segmento,FormatarHora(lacuna.detectada_local,TIME_DATE|TIME_SECONDS),lacuna.motivo);
      Print(FaixaInterrupcao(lacuna)," | ",EvidenciaInterrupcao(lacuna));
     }
   if(AvaliarNegocios(agora)==Parcial) Print("Negócios parciais | ",LimiteNegocios());
   if(AvaliarAgressao(agora)==Parcial)
      PrintFormat("Critério de agressão | presença dos dois lados e identificação mínima %.1f%% dos válidos e do volume",AgressorMinPct);
   PrintFormat("Volume | %s | real %I64d | fallback %I64d | sem volume confirmado %I64d | mínimo válido %.1f%%",
               NomeCapacidade(AvaliarVolume()),motor.amostra.real_usado,motor.amostra.inteiro_usado,motor.amostra.volume_invalido,VolumeMinPct);
   PrintFormat("Taxas (%d s) | negócios/s negociação %.2f | observação local %.2f | processamento %.2f | painel %.2f atualizações/s",
               JanelaFrequenciaSeg,motor.TaxaMercado((long)hora_servidor,JanelaFrequenciaSeg),
               motor.TaxaChegada(agora,JanelaFrequenciaSeg),motor.TaxaProcessamento(agora,JanelaFrequenciaSeg),(double)recentes.paineis/segundos);
   PrintFormat("Build %d | início local %s | primeiro/último negócio %s a %s | compra %I64d / %.4f | venda %I64d / %.4f | desconhecidos %I64d / %.4f | ambíguos %I64d / %.4f | inválidos %I64d | sem lado %.4f | total %.4f | Delta %s",
               TerminalInfoInteger(TERMINAL_BUILD),FormatarHora(inicio_local,TIME_DATE|TIME_SECONDS),
               FormatarMsc(motor.amostra.primeiro,true),FormatarMsc(motor.amostra.ultimo,true),
               motor.amostra.compras,motor.amostra.vol_compra,motor.amostra.vendas,motor.amostra.vol_venda,motor.amostra.sem_lado,motor.amostra.vol_desconhecido,
               motor.amostra.ambiguos,motor.amostra.vol_ambiguo,motor.amostra.ruins,motor.amostra.vol_sem_lado,motor.amostra.total,TextoDeltaAmostra(4));
   PrintFormat("Propriedades | point %g | grade %g | valor tick %g | lucro/perda %g/%g | moeda de lucro %s | moeda do tick %s | contrato %g | lote mínimo/passo %g/%g | NORMALIZAÇÃO FINANCEIRA NÃO CONFIRMADA",
               ponto,tick_size,tick_value,motor.propriedades.lucro,motor.propriedades.perda,motor.propriedades.moeda_lucro,motor.propriedades.moeda_tick,contrato,volume_min,passo_volume);
   PrintFormat("Motor | segmento %I64d | consultas %I64d | páginas sem novidade %I64d | parciais/saturadas %I64d | erros %I64d | 4407 %I64d | retomadas %I64d | reconciliados %I64d | buffer %d/%d · estimativa %I64d bytes",
               motor.qualidade.segmento,motor.qualidade.consultas,motor.qualidade.sem_novos,motor.qualidade.parciais,
               motor.qualidade.erros,motor.qualidade.erros4407,motor.qualidade.recuperacoes,motor.qualidade.reconciliados,
               motor.Ocupacao(),config.buffer,motor.BytesBuffers()+cobertura.BytesBuffers());
   PrintFormat("Eventos / bloqueados pela cadência / consultas do motor | OnCalculate %I64d/%I64d/%I64d | OnTimer %I64d/%I64d/%I64d | RESET %I64d/%I64d/%I64d | captura %d ms",
               eventos_origem[PeloCalculo],bloqueios_origem[PeloCalculo],consultas_origem[PeloCalculo],
               eventos_origem[PeloTimer],bloqueios_origem[PeloTimer],consultas_origem[PeloTimer],
               eventos_origem[PeloReset],bloqueios_origem[PeloReset],consultas_origem[PeloReset],TimerMs);
   RelatarMedicao("CopyTicks do fluxo",motor.qualidade.nativa);
   RelatarMedicao("Reconciliação do fluxo",motor.qualidade.reconciliacao);
   RelatarMedicao("Processamento/publicação do fluxo",motor.qualidade.processamento);
   RelatarMedicao("Renderização do painel",renderizacao);
   RelatarMedicao("Ciclo do indicador (Timer, RESET e cálculos admitidos)",ciclo_indicador);
   if(ciclo_indicador.vezes>0)
     {
      string fases="";
      for(int i=0;i<TotalFases;i++)
         fases+=StringFormat(" | %s %I64u us",nomes_fases[i],fases_pico[i]);
      PrintFormat("Maior ciclo | %s | total %I64u us | fase mais longa %s%s",nomes_eventos[evento_pico],
                  ciclo_indicador.pico,nomes_fases[fase_pico],fases);
     }
   RelatarMedicao("CopyTicks limitado do histórico atual",cobertura.consulta_nativa);
   RelatarMedicao("Conferência de evidência do histórico",cobertura.reconciliacao);
   RelatarMedicao("Processamento do histórico",cobertura.processamento);
   RelatarMedicao("CopyTicks de referência",referencias_nativas);
   RelatarMedicao("SymbolInfoTick da cotação",cotacao_nativa);
   RelatarMedicao("Book (subscrição e leitura)",tempo_book);
   PrintFormat("Última consulta | faixa %s a %s | retorno %d | erro %d | ponta inicial/final %s a %s | limite %d + sentinela | símbolo sincronizado %s",
               FormatarMsc(motor.consulta.de,true),FormatarMsc(motor.consulta.ate,true),motor.consulta.total_nativo,motor.consulta.erro,
               FormatarMsc(motor.consulta.primeiro_nativo,true),FormatarMsc(motor.consulta.ultimo_nativo,true),
               motor.consulta.capacidade,motor.consulta.sincronizado ? "sim" : "não");
   PrintFormat("Início solicitado %s | histórico publicado %s a %s (%I64d) | fronteira ao vivo %s | sincronização do símbolo %s | painel %d ms",
               FormatarMsc(motor.inicio_solicitado,true),FormatarMsc(motor.historico.primeiro,true),FormatarMsc(motor.historico.ultimo,true),
               motor.historico.validos,FormatarMsc(motor.transicao,true),sincronizado ? "sim" : "não",AtualizacaoPainelMs);
   if(ExibirDiagnosticoHistorico)
     {
      PrintFormat("Histórico | %d chamadas totais de %d permitidas | %d por faixa | %d níveis de subdivisão | %d s por avaliação | limite nativo de %d registros",
                  cobertura.chamadas,OF_HIST_CHAMADAS,OF_HIST_TENTATIVAS,OF_HIST_PROFUNDIDADE,OF_HIST_DURACAO_MS/1000,config.maximo+1);
      long de,ate;
      if(cobertura.FaixaEmProcessamento(de,ate))
         Print("Histórico | faixa em processamento ",FormatarMsc(de,true)," a ",FormatarMsc(ate,true));
      for(int i=0;i<4;i++)
        {
         Historico h=cobertura.janelas[i];
         PrintFormat("Cobertura %d min | %s | observada %s a %s | OK %d | pendentes %d | subdivisões %d | consultas %d | rejeitadas %d | 4407 %d | retornos nativos %I64d | registros aceitos %I64d | negócios válidos %I64d | provisórios na faixa %I64d",
                     minutos_hist[i],NomeHistorico(StatusHistorico(h)),FormatarMsc(h.primeiro,true),FormatarMsc(h.ultimo,true),
                     h.blocos_ok,h.blocos_pendentes,h.subdivisoes,h.consultas,h.tentativas,h.erros4407,h.retornos,
                     h.registros,h.negocios.validos,h.provisorios);
         if(h.lacunas>0)
            PrintFormat("Cobertura %d min | última faixa sem confirmação %s a %s | %s",minutos_hist[i],
                        FormatarMsc(h.falha_de,true),FormatarMsc(h.falha_ate,true),h.motivo_falha);
        }
     }
  }

void ReiniciarContadoresDiagnostico(const ulong agora)
  {
   tempos.Reiniciar(agora,conectado,false);
   inicio_local=TimeLocal();
   inicio_servidor=conectado ? TimeTradeServer() : 0;
   ZeroMemory(consultas_origem); ZeroMemory(eventos_origem); ZeroMemory(bloqueios_origem);
   ZeroMemory(renderizacao); ZeroMemory(ciclo_indicador); ZeroMemory(referencias_nativas); ZeroMemory(cotacao_nativa);
   ZeroMemory(tempo_book); ZeroMemory(fases_pico); geracao_medicao++;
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
   agregacao.Reiniciar(motor);
   janela_auditoria=0;
   proxima_auditoria=0;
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
   agregacao.Reiniciar(motor,true);
   janela_auditoria=0;
   proxima_auditoria=0;
   SolicitarHistorico();
  }

bool AtualizarConexao()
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
   return conectado!=antes_conectado || sincronizado!=antes_sincronizado;
  }

void AtualizarAmbiente(const ulong agora)
  {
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
      ulong inicio=GetMicrosecondCount();
      int n=CopyTicks(simbolo,recentes,COPY_TICKS_INFO,0,32);
      int erro_info=GetLastError();
      referencias_nativas.Somar(GetMicrosecondCount()-inicio);
      if(n>0 && erro_info==0 && TemFlag(recentes[n-1],TICK_FLAG_BID | TICK_FLAG_ASK))
         ultima_cotacao_msc=recentes[n-1].time_msc;
     }
   if(tem_negocio)
      return;
   EventoFluxo referencia;
   ulong nativo_us;
   bool encontrou=motor.UltimaReferencia(referencia,nativo_us);
   referencias_nativas.Somar(nativo_us);
   if(encontrou)
     {
      ultimo_volume=referencia.volume;
      fonte_ultimo_volume=referencia.fonte==VolumeReal ? "volume_real (referência)" : "volume (referência)";
      ultimo_negocio=referencia.bruto;
      tem_negocio=true;
     }
  }

bool AtualizarAmostra(const ulong agora,const OrigemCaptura origem)
  {
   if(agora<proxima_amostra)
     {
      eventos_origem[origem]++; bloqueios_origem[origem]++;
      return false;
     }
   proxima_amostra=agora+(ulong)TimerMs;
   bool mudou_conexao=AtualizarConexao();
   if(mudou_conexao || agora>=proxima_revisao)
     {
      AtualizarAmbiente(agora);
      proxima_revisao=agora+1000;
     }
   eventos_origem[origem]++;
   if(conectado && (sessao!=SessaoFechada || !cotacao_disponivel))
      LerCotacao(agora);
   tempos.Observar(agora,conectado,sincronizado && sessao!=SessaoFechada && leitura_cotacao_ok);
   CapturarTicks(agora,origem);
   ulong antes_book=GetMicrosecondCount();
   SubscreverBook(agora);
   LerBook(agora);
   tempo_book.Somar(GetMicrosecondCount()-antes_book);
   return true;
  }

bool ConfigurarAgressao()
  {
   config_agregacao.Padrao();
   config_agregacao.segundos[0]=Janela1Seg; config_agregacao.segundos[1]=Janela2Seg;
   config_agregacao.segundos[2]=Janela3Seg; config_agregacao.segundos[3]=Janela4Seg;
   config_agregacao.segundos[4]=Janela5Seg; config_agregacao.segundos[5]=Janela6Seg;
   config_agregacao.segundos[6]=Janela7Seg;
   config_agregacao.timeframe=TimeframeAgregacao;
   config_agregacao.metodo=MetodoRelativo;
   config_agregacao.referencias=AmostrasReferencia; config_agregacao.aquecimento=AquecimentoReferencia;
   config_agregacao.min_volume_pct=ClassificacaoMinVolume;
   config_agregacao.min_negocios_pct=ClassificacaoMinNegocios;
   config_agregacao.reiniciar_referencia=ReiniciarReferenciaAposLacuna;
   config_agregacao.retencao=CapacidadeAgregacao; config_agregacao.niveis=CapacidadeNiveisAgregacao;
   config_agregacao.lote=LoteAgregacao;
   config_agregacao.candles=CandlesRetidosAgregacao; config_agregacao.sessoes=SessoesRetidasAgregacao;
   janela_agressao=-1;
   for(int i=0;i<FA_JANELAS;i++)
      if(config_agregacao.segundos[i]==JanelaPrincipalSeg) janela_agressao=i;
   return config_agregacao.Valida() && janela_agressao>=0 &&
          NiveisAgressaoExibidos>=1 && NiveisAgressaoExibidos<=FA_MAX_RANKING &&
          NiveisRankingAgressao>=1 && NiveisRankingAgressao<=FA_MAX_RANKING;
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
   if(!InputsValidos() || !ConfigurarAgressao())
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
   config.estabilizacao_ms=(int)EstabilizacaoNegocios;
   if(!config.Valida()) return INIT_PARAMETERS_INCORRECT;
   AtualizarConexao();
   ReiniciarContadoresDiagnostico(GetTickCount64());
   PropriedadesFluxo propriedades_iniciais=motor.propriedades;
   if(!motor.Configurar(config,propriedades_iniciais)) return INIT_FAILED;
   if(!agregacao.Configurar(config_agregacao,propriedades_iniciais))
     {
      Print("WDO Diagnóstico: falha ao alocar a agregação.");
      return INIT_FAILED;
     }
   agregacao.Reiniciar(motor,true);
   janela_auditoria=0;
   proxima_auditoria=0;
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
     {
      ulong inicio=GetMicrosecondCount();
      ulong antes[TotalFases],geracao=geracao_medicao;
      MedirFases(antes);
      if(AtualizarAmostra(GetTickCount64(),PeloCalculo))
         MedirCiclo(inicio,PeloCalculo,geracao,antes);
     }
   return rates_total;
  }

void OnTimer()
  {
   if(!inicializado)
      return;
   ulong agora=GetTickCount64();
   ulong inicio=GetMicrosecondCount(),prazo_us=inicio+(ulong)OrcamentoMs*1000;
   ulong antes[TotalFases],geracao=geracao_medicao;
   MedirFases(antes);
   AtualizarAmostra(agora,PeloTimer);
   ProcessarHistorico(agora,prazo_us);
   if(GetMicrosecondCount()<prazo_us) BuscarUltimos(agora);
   if(agora>=proxima_auditoria && GetMicrosecondCount()<prazo_us)
     {
      agregacao.AuditarJanela(janela_auditoria);
      janela_auditoria=(janela_auditoria+1)%FA_JANELAS;
      proxima_auditoria=agora+1000;
     }
   if(agora>=proximo_painel)
     {
      ulong desenhar=GetMicrosecondCount();
      DesenharPainel(agora);
      renderizacao.Somar(GetMicrosecondCount()-desenhar);
      RegistrarTaxa(agora,1,0,0,0);
      proximo_painel=agora+(ulong)AtualizacaoPainelMs;
     }
   MedirCiclo(inicio,PeloTimer,geracao,antes);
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
      ulong inicio=GetMicrosecondCount();
      if(AtualizarConexao()) AtualizarAmbiente(agora);
      ResetarAmostra(agora);
      ulong antes[TotalFases],geracao=geracao_medicao;
      MedirFases(antes);
      if(conectado && sincronizado) LerCotacao(agora);
      tempos.Observar(agora,conectado,sincronizado && sessao!=SessaoFechada && leitura_cotacao_ok);
      eventos_origem[PeloReset]++;
      CapturarTicks(agora,PeloReset);
      proxima_amostra=agora+(ulong)TimerMs;
      MedirCiclo(inicio,PeloReset,geracao,antes);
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
   else if(comando=="aba0" || comando=="aba1" || comando=="aba2" || comando=="aba3")
     {
      pagina=(int)StringToInteger(StringSubstr(comando,3));
      rolagem=0;
     }
   else if(pagina==3 && StringFind(comando,"janela.")==0)
     {
      int selecionada=(int)StringToInteger(StringSubstr(comando,7));
      if(selecionada>=0 && selecionada<FA_JANELAS)
        { janela_agressao=selecionada; rolagem=0; }
     }
   else if(comando=="subir")
      rolagem=MathMax(0,rolagem-MathMax(1,limite_linhas-1));
   else if(comando=="descer")
      rolagem=MathMin(linha-limite_linhas,rolagem+MathMax(1,limite_linhas-1));
   proximo_painel=0;
  }
