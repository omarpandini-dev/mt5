#ifndef SCORE_TESTE
#property version "1.10"
#property description "Potenciais absorções a partir de negócios estabilizados."
#property indicator_chart_window
#property indicator_buffers 31
#property indicator_plots 31
#property indicator_type1 DRAW_NONE
#property indicator_type2 DRAW_NONE
#property indicator_type3 DRAW_NONE
#property indicator_type4 DRAW_NONE
#property indicator_type5 DRAW_NONE
#property indicator_type6 DRAW_NONE
#property indicator_type7 DRAW_NONE
#property indicator_type8 DRAW_NONE
#property indicator_type9 DRAW_NONE
#property indicator_type10 DRAW_NONE
#property indicator_type11 DRAW_NONE
#property indicator_type12 DRAW_NONE
#property indicator_type13 DRAW_NONE
#property indicator_type14 DRAW_NONE
#property indicator_type15 DRAW_NONE
#property indicator_type16 DRAW_NONE
#property indicator_type17 DRAW_NONE
#property indicator_type18 DRAW_NONE
#property indicator_type19 DRAW_NONE
#property indicator_type20 DRAW_NONE
#property indicator_type21 DRAW_NONE
#property indicator_type22 DRAW_NONE
#property indicator_type23 DRAW_NONE
#property indicator_type24 DRAW_NONE
#property indicator_type25 DRAW_NONE
#property indicator_type26 DRAW_NONE
#property indicator_type27 DRAW_NONE
#property indicator_type28 DRAW_NONE
#property indicator_type29 DRAW_NONE
#property indicator_type30 DRAW_NONE
#property indicator_type31 DRAW_NONE

#endif
#include "DefenseZones.mqh"

input group "Captura"
input int IntervaloCapturaMs=50;
input JanelaEstabilizacaoFluxo Estabilizacao=Estabilizar500;

input group "Detecção experimental"
input JanelaAbsorcao JanelaInicial=Abs10s;
input double VolumeRelativoMinimo=3;
input double DominanciaMinimaPct=70;
input double ConcentracaoMinimaPct=60;
input double VolumeAgressorMinimo=100;
input int QuantidadeMinimaNegocios=10;
input int TimestampsMinimosRegiao=3;
input int AmplitudeMaximaTicks=2;
input int ProgressoMaximoTicks=1;
input int NiveisMaximosRegiao=1;
input double ClassificacaoMinimaPct=95;
input int AmostrasMinimasReferencia=20;

input group "Acompanhamento experimental"
input int ObservacaoPosteriorSeg=5;
input int MovimentoContrarioTicks=2;
input int RompimentoRegiaoTicks=2;
input int LimiteEventosRetidos=500;

input group "Interface"
input int AtualizacaoVisualMs=250;
input bool ExibirPainel=true;
input bool ExibirMarcadores=true;
input int FontePainelAbs=9;
input group "Regiões de potencial defesa • experimental"
input int DistanciaTicks=1;
input int LarguraTicks=3;
input int SemReforcoSeg=120;
input int IdadeMaximaSeg=300;
input int EpisodiosMinimos=2;
input int RompimentoTicks=2;
input double ScoreCriacao=0;
input int RetencaoRegioes=500;
input group "Exibição de intensidade e regiões"
input double ScoreMinimoVisual=0;
input bool NumeroScore=false;
input bool ExibirRegioes=true;
input bool SomenteReforcadas=false;
input bool MostrarIniciais=true;
input bool MostrarEncerradas=false;
input int LimiteRegioesVisuais=40;
input int LimiteFaixasGraficas=100;
input bool DetalhesTooltip=true;

bool verExibirMarcadores;
double verScoreMinimoVisual;
bool verNumeroScore;
bool verExibirRegioes;
bool verSomenteReforcadas;
bool verMostrarIniciais;
bool verMostrarEncerradas;
int verLimiteRegioesVisuais;
bool verDetalhesTooltip;
bool filtros07=false;
long revisao_visual07;
int tipos_faixas07[500];
void DefinirVisual07()
  {
   verExibirMarcadores=ExibirMarcadores;
   verScoreMinimoVisual=ScoreMinimoVisual;
   verNumeroScore=NumeroScore;
   verExibirRegioes=ExibirRegioes;
   verSomenteReforcadas=SomenteReforcadas;
   verMostrarIniciais=MostrarIniciais;
   verMostrarEncerradas=MostrarEncerradas;
   verLimiteRegioesVisuais=LimiteRegioesVisuais;
   verDetalhesTooltip=DetalhesTooltip;
  }
SConfigDefesa op07;
CCamadaScore camada;
MedicaoFluxo tempo_regioes;
long contexto07,picos50,picos500,lista_versao=-1;
ulong aviso50,aviso500;
int lista_filtro=-1,lista_zonas[500],qtd_zonas,desenhadas,pico_objetos;
int emitir_zonas=0;
long fila_zonas[500];
datetime inicio07,inicio_contexto;
string mudanca07="Inicialização";
long ultimo_estavel07;
ulong ultimo_avanco07;
bool refazer07=true;
double bSC[];
double bSV[];
double bIC[];
double bIV[];
double bQC[];
double bQV[];
double bMinC[];
double bMaxC[];
double bMedC[];
double bZC[];
double bEC[];
double bMinV[];
double bMaxV[];
double bMedV[];
double bZV[];
double bEV[];

#define AB_BARRAS 2000
// As linhas da página são independentes da população de eventos.
#define AB_LINHAS 32
#define AB_BOTOES 24
#define AB_ITENS 48
#define AB_TEXTO 256
const string abas_abs[]={"Resumo","Score","Eventos","Regiões","Horizontes","Estatísticas","Diagnóstico"};

COrderFlowEngine origem_abs;
CAbsorptionEngine detector_abs;
PropriedadesFluxo contrato_abs;
SAbsConfig parametros;
MedicaoFluxo tempo_captura,tempo_buffers,tempo_visual,tempo_painel,tempo_marcadores,tempo_redesenho,tempo_ciclo;
double bCompra[],bVenda[],bPreco[],bVolume[],bDelta[],bDeltaPct[],bRelativo[],bConcentracao[],bAmplitude[],bEstado[],bQualidade[],bQuantidade[],bId[],bMercado[],bCobertura[];
SAbsBarra barras[AB_BARRAS];
datetime barras_publicadas[500],provas[AB_BARRAS];
int publicadas_n,provas_de,provas_n,nbar;
datetime abertura_atual;
long revisao_publicada=-1,revisao_marcadores=-1,frente_contigua,de_contiguo,frente_projetada;
long tardias_vistas,perda_evidencia_vista,perda_vista,segmento_visto,geracao_vista;
ulong ultima_captura,ultima_visual,confirma_ate;
bool indicador_abs_pronto,coletou,diminuido;
int aba,pagina,digitos,horizonte_visual=-1,filtro_visual;
int painel_largura,painel_altura,painel_dpi,origem_x_abs,origem_y_abs;
struct SRetanguloAbs { int x,y,w,h; };
SRetanguloAbs vizinhos_abs[];
int vizinhos_n,posicao_abs;
ulong checar_paineis;
long vista_primeira=-1,vista_escala=-1;
double vista_minimo,vista_maximo;
bool refazer_marcadores=true;
long assinatura_marcadores[500];
bool visibilidade_marcadores[500];
long eventos_ordenados[],revisao_lista=-1;
long selecionados[500],fila_relatorio[500];
int selecionados_n,fila_n;
long proxima_geracao_relatorio,proximo_contexto_relatorio;
int relatorio_lido,relatorio_ausentes;
string prefixo;
long ids_marcadores[500];
int largura_anterior=-1,altura_anterior=-1,linhas_anteriores=-1,botoes_anteriores=-1;
string textos_linhas[AB_LINHAS],tooltips_linhas[AB_LINHAS],textos_botoes[AB_BOTOES];

const color fundo_abs=C'11,17,28',fundo_controle=C'19,29,43',borda_abs=C'51,65,85';
const color texto_abs=C'241,245,249',secundario_abs=C'148,163,184',info_abs=C'56,189,248';
const color compra_abs=C'34,197,94',venda_abs=C'239,68,68',atencao_abs=C'250,204,21';

void IndicePainel(string funcao,string estrutura,int indice,int qtd,int capacidade,long id=0)
  {
   SAbsDados d;
   detector_abs.Dados(d);
   FalhaIndiceAbs("Indicador",funcao,estrutura,indice,qtd,capacidade,d.geracao,d.segmento,horizonte_visual,id);
  }
bool BuffersProntos(int n)
  {
   if(n<=0) return false;
   int menor=ArraySize(bCompra);
   menor=MathMin(menor,ArraySize(bVenda)); menor=MathMin(menor,ArraySize(bPreco));
   menor=MathMin(menor,ArraySize(bVolume)); menor=MathMin(menor,ArraySize(bDelta));
   menor=MathMin(menor,ArraySize(bDeltaPct)); menor=MathMin(menor,ArraySize(bRelativo));
   menor=MathMin(menor,ArraySize(bConcentracao)); menor=MathMin(menor,ArraySize(bAmplitude));
   menor=MathMin(menor,ArraySize(bEstado)); menor=MathMin(menor,ArraySize(bQualidade));
   menor=MathMin(menor,ArraySize(bQuantidade)); menor=MathMin(menor,ArraySize(bId));
   menor=MathMin(menor,ArraySize(bMercado)); menor=MathMin(menor,ArraySize(bCobertura));
   menor=MathMin(menor,ArraySize(bSC));
   menor=MathMin(menor,ArraySize(bSV));
   menor=MathMin(menor,ArraySize(bIC));
   menor=MathMin(menor,ArraySize(bIV));
   menor=MathMin(menor,ArraySize(bQC));
   menor=MathMin(menor,ArraySize(bQV));
   menor=MathMin(menor,ArraySize(bMinC));
   menor=MathMin(menor,ArraySize(bMaxC));
   menor=MathMin(menor,ArraySize(bMedC));
   menor=MathMin(menor,ArraySize(bZC));
   menor=MathMin(menor,ArraySize(bEC));
   menor=MathMin(menor,ArraySize(bMinV));
   menor=MathMin(menor,ArraySize(bMaxV));
   menor=MathMin(menor,ArraySize(bMedV));
   menor=MathMin(menor,ArraySize(bZV));
   menor=MathMin(menor,ArraySize(bEV));
   if(menor<n) { IndicePainel(__FUNCTION__,"buffers",n-1,n,menor); return false; }
   return true;
  }

string NumAbs(double v,int casas=2) { return DoubleToString(v,casas); }
string RazaoTextoAbs(const SRazaoFluxo &r,int casas=2) { return r.disponivel ? NumAbs(r.valor,casas) : "N/D"; }
string RelTextoAbs(const SVolumeRelativo &r)
  { return r.estado==RelativoDisponivel ? NumAbs(r.valor)+"x" : "N/D"; }
string EstadoRelAbs(const SVolumeRelativo &r)
  {
   switch(r.estado)
     {
      case RelativoDisponivel: return "disponível";
      case RelativoAquecendo: return "aquecendo";
      case RelativoZero: return "mediana zero";
      case RelativoSemSessao: return "sessão N/D";
      default: return "janela inelegível";
     }
  }
string HoraAbs(long msc,int formato=TIME_SECONDS)
  { return msc>0 ? TimeToString((datetime)(msc/1000),formato)+StringFormat(".%03d",(int)(msc%1000)) : "N/D"; }
string LocalAbs(datetime local)
  { return local>0 ? TimeToString(local,TIME_DATE|TIME_SECONDS) : "N/D"; }
string PrecoAbs(long p) { return p>0 ? NumAbs(PrecoDoIndice(p,contrato_abs.grade),digitos) : "N/D"; }
string ProgressoAbs(const SAbsMetricas &m)
  {
   if(m.agressor==SemAgressor || !m.tem_temporal) return "N/D";
   if(m.tem_progresso) return IntegerToString(m.progresso_max);
   return StringFormat("[%I64d–%I64d] %s",m.progresso_min,m.progresso_max,
                       (m.bloqueios&MascaraAbs(AbTemporal))!=0 ? "atravessa o limite" : "intervalo");
  }

bool LigarBuffers()
  {
   if(!SetIndexBuffer(0,bCompra,INDICATOR_DATA)) return false;
   PlotIndexSetString(0,PLOT_LABEL,"Candidato comprador");
   if(!SetIndexBuffer(1,bVenda,INDICATOR_DATA)) return false;
   PlotIndexSetString(1,PLOT_LABEL,"Candidato vendedor");
   if(!SetIndexBuffer(2,bPreco,INDICATOR_DATA)) return false;
   PlotIndexSetString(2,PLOT_LABEL,"Preço principal");
   if(!SetIndexBuffer(3,bVolume,INDICATOR_DATA)) return false;
   PlotIndexSetString(3,PLOT_LABEL,"Volume agressor");
   if(!SetIndexBuffer(4,bDelta,INDICATOR_DATA)) return false;
   PlotIndexSetString(4,PLOT_LABEL,"Delta");
   if(!SetIndexBuffer(5,bDeltaPct,INDICATOR_DATA)) return false;
   PlotIndexSetString(5,PLOT_LABEL,"Delta %");
   if(!SetIndexBuffer(6,bRelativo,INDICATOR_DATA)) return false;
   PlotIndexSetString(6,PLOT_LABEL,"Volume relativo");
   if(!SetIndexBuffer(7,bConcentracao,INDICATOR_DATA)) return false;
   PlotIndexSetString(7,PLOT_LABEL,"Concentração %");
   if(!SetIndexBuffer(8,bAmplitude,INDICATOR_DATA)) return false;
   PlotIndexSetString(8,PLOT_LABEL,"Amplitude (ticks)");
   if(!SetIndexBuffer(9,bEstado,INDICATOR_DATA)) return false;
   PlotIndexSetString(9,PLOT_LABEL,"Estado");
   if(!SetIndexBuffer(10,bQualidade,INDICATOR_DATA)) return false;
   PlotIndexSetString(10,PLOT_LABEL,"Qualidade do evento");
   if(!SetIndexBuffer(11,bQuantidade,INDICATOR_DATA)) return false;
   PlotIndexSetString(11,PLOT_LABEL,"Eventos retidos");
   if(!SetIndexBuffer(12,bId,INDICATOR_DATA)) return false;
   PlotIndexSetString(12,PLOT_LABEL,"ID do último evento");
   if(!SetIndexBuffer(13,bMercado,INDICATOR_DATA)) return false;
   PlotIndexSetString(13,PLOT_LABEL,"Disponibilidade de mercado (ms)");
   if(!SetIndexBuffer(14,bCobertura,INDICATOR_DATA)) return false;
   PlotIndexSetString(14,PLOT_LABEL,"Candle com cobertura observada");
   if(!SetIndexBuffer(15,bSC,INDICATOR_DATA)) return false;
   PlotIndexSetString(15,PLOT_LABEL,"Score inicial C");
   if(!SetIndexBuffer(16,bSV,INDICATOR_DATA)) return false;
   PlotIndexSetString(16,PLOT_LABEL,"Score inicial V");
   if(!SetIndexBuffer(17,bIC,INDICATOR_DATA)) return false;
   PlotIndexSetString(17,PLOT_LABEL,"ID candidato C");
   if(!SetIndexBuffer(18,bIV,INDICATOR_DATA)) return false;
   PlotIndexSetString(18,PLOT_LABEL,"ID candidato V");
   if(!SetIndexBuffer(19,bQC,INDICATOR_DATA)) return false;
   PlotIndexSetString(19,PLOT_LABEL,"Qualidade Score C");
   if(!SetIndexBuffer(20,bQV,INDICATOR_DATA)) return false;
   PlotIndexSetString(20,PLOT_LABEL,"Qualidade Score V");
   if(!SetIndexBuffer(21,bMinC,INDICATOR_DATA)) return false;
   PlotIndexSetString(21,PLOT_LABEL,"Inferior região C");
   if(!SetIndexBuffer(22,bMaxC,INDICATOR_DATA)) return false;
   PlotIndexSetString(22,PLOT_LABEL,"Superior região C");
   if(!SetIndexBuffer(23,bMedC,INDICATOR_DATA)) return false;
   PlotIndexSetString(23,PLOT_LABEL,"Média região C");
   if(!SetIndexBuffer(24,bZC,INDICATOR_DATA)) return false;
   PlotIndexSetString(24,PLOT_LABEL,"ID região C");
   if(!SetIndexBuffer(25,bEC,INDICATOR_DATA)) return false;
   PlotIndexSetString(25,PLOT_LABEL,"Estado região C");
   if(!SetIndexBuffer(26,bMinV,INDICATOR_DATA)) return false;
   PlotIndexSetString(26,PLOT_LABEL,"Inferior região V");
   if(!SetIndexBuffer(27,bMaxV,INDICATOR_DATA)) return false;
   PlotIndexSetString(27,PLOT_LABEL,"Superior região V");
   if(!SetIndexBuffer(28,bMedV,INDICATOR_DATA)) return false;
   PlotIndexSetString(28,PLOT_LABEL,"Média região V");
   if(!SetIndexBuffer(29,bZV,INDICATOR_DATA)) return false;
   PlotIndexSetString(29,PLOT_LABEL,"ID região V");
   if(!SetIndexBuffer(30,bEV,INDICATOR_DATA)) return false;
   PlotIndexSetString(30,PLOT_LABEL,"Estado região V");
   for(int i=0;i<31;i++) PlotIndexSetDouble(i,PLOT_EMPTY_VALUE,EMPTY_VALUE);
   return true;
  }
void LimparBuffers()
  {
   ArrayInitialize(bSC,EMPTY_VALUE);
   ArrayInitialize(bSV,EMPTY_VALUE);
   ArrayInitialize(bIC,EMPTY_VALUE);
   ArrayInitialize(bIV,EMPTY_VALUE);
   ArrayInitialize(bQC,EMPTY_VALUE);
   ArrayInitialize(bQV,EMPTY_VALUE);
   ArrayInitialize(bMinC,EMPTY_VALUE);
   ArrayInitialize(bMaxC,EMPTY_VALUE);
   ArrayInitialize(bMedC,EMPTY_VALUE);
   ArrayInitialize(bZC,EMPTY_VALUE);
   ArrayInitialize(bEC,EMPTY_VALUE);
   ArrayInitialize(bMinV,EMPTY_VALUE);
   ArrayInitialize(bMaxV,EMPTY_VALUE);
   ArrayInitialize(bMedV,EMPTY_VALUE);
   ArrayInitialize(bZV,EMPTY_VALUE);
   ArrayInitialize(bEV,EMPTY_VALUE);
   refazer07=true;
   ArrayInitialize(bCompra,EMPTY_VALUE);
   ArrayInitialize(bVenda,EMPTY_VALUE);
   ArrayInitialize(bPreco,EMPTY_VALUE);
   ArrayInitialize(bVolume,EMPTY_VALUE);
   ArrayInitialize(bDelta,EMPTY_VALUE);
   ArrayInitialize(bDeltaPct,EMPTY_VALUE);
   ArrayInitialize(bRelativo,EMPTY_VALUE);
   ArrayInitialize(bConcentracao,EMPTY_VALUE);
   ArrayInitialize(bAmplitude,EMPTY_VALUE);
   ArrayInitialize(bEstado,EMPTY_VALUE);
   ArrayInitialize(bQualidade,EMPTY_VALUE);
   ArrayInitialize(bQuantidade,EMPTY_VALUE);
   ArrayInitialize(bId,EMPTY_VALUE);
   ArrayInitialize(bMercado,EMPTY_VALUE);
   ArrayInitialize(bCobertura,EMPTY_VALUE);
  }
void LimparAdicionais(int pos)
  {
   bSC[pos]=EMPTY_VALUE;
   bSV[pos]=EMPTY_VALUE;
   bIC[pos]=EMPTY_VALUE;
   bIV[pos]=EMPTY_VALUE;
   bQC[pos]=EMPTY_VALUE;
   bQV[pos]=EMPTY_VALUE;
   bMinC[pos]=EMPTY_VALUE;
   bMaxC[pos]=EMPTY_VALUE;
   bMedC[pos]=EMPTY_VALUE;
   bZC[pos]=EMPTY_VALUE;
   bEC[pos]=EMPTY_VALUE;
   bMinV[pos]=EMPTY_VALUE;
   bMaxV[pos]=EMPTY_VALUE;
   bMedV[pos]=EMPTY_VALUE;
   bZV[pos]=EMPTY_VALUE;
   bEV[pos]=EMPTY_VALUE;
  }
void LimparBarra(int pos)
  {
   bCompra[pos]=EMPTY_VALUE; bVenda[pos]=EMPTY_VALUE; bPreco[pos]=EMPTY_VALUE;
   bVolume[pos]=EMPTY_VALUE; bDelta[pos]=EMPTY_VALUE; bDeltaPct[pos]=EMPTY_VALUE;
   bRelativo[pos]=EMPTY_VALUE; bConcentracao[pos]=EMPTY_VALUE; bAmplitude[pos]=EMPTY_VALUE;
   bEstado[pos]=EMPTY_VALUE; bQualidade[pos]=EMPTY_VALUE; bQuantidade[pos]=EMPTY_VALUE;
   bId[pos]=EMPTY_VALUE; bMercado[pos]=EMPTY_VALUE; bCobertura[pos]=EMPTY_VALUE;
  }
datetime FimBarra(datetime de)
  {
   if(_Period!=PERIOD_MN1) return de+PeriodSeconds(_Period);
   MqlDateTime data={};
   if(!TimeToStruct(de,data)) return 0;
   data.day=1;
   if(++data.mon>12) { data.mon=1; data.year++; }
   return StructToTime(data);
  }
int BarraAbs(datetime quando,bool exata=false)
  {
   if(quando<=0 || nbar<=0 || quando>=FimBarra(abertura_atual)) return -1;
   int pos=iBarShift(_Symbol,_Period,quando,exata);
   if(pos<0 || pos>=MathMin(AB_BARRAS,nbar)) return -1;
   datetime de=iTime(_Symbol,_Period,pos);
   return de>0 && quando<FimBarra(de) ? pos : -1;
  }
void TirarProvas()
  {
   for(int i=0;i<provas_n;i++)
     {
      int desloc=BarraAbs(provas[(provas_de+i)%AB_BARRAS],true);
      if(desloc<0) continue;
      int pos=nbar-1-desloc;
      bCobertura[pos]=EMPTY_VALUE;
      if(bQuantidade[pos]==0) LimparBarra(pos);
      // Os indicadores de ocorrência vazios do outro lado voltam a N/D.
      else
        {
         if(bCompra[pos]==0) bCompra[pos]=EMPTY_VALUE;
         if(bVenda[pos]==0) bVenda[pos]=EMPTY_VALUE;
        }
     }
   provas_de=0; provas_n=0;
  }
void CoberturaBuffers()
  {
   SAbsDados d;
   SAbsMetricas m;
   detector_abs.Dados(d); detector_abs.Metricas(m);
   ContinuidadeFluxo c;
   origem_abs.Continuidade(c);
   bool evidencia=d.tardias!=tardias_vistas || d.evidencias_indisponiveis!=perda_evidencia_vista ||
                  d.perdidos!=perda_vista;
   if(!BuffersProntos(nbar)) return;
   if(evidencia) TirarProvas();
   bool novo=evidencia || d.segmento!=segmento_visto || d.geracao!=geracao_vista;
   tardias_vistas=d.tardias; perda_evidencia_vista=d.evidencias_indisponiveis; perda_vista=d.perdidos;
   segmento_visto=d.segmento; geracao_vista=d.geracao;
   bool coberto=origem_abs.CoberturaEstabilizada() && d.pendentes==0 && m.janela.qualidade.VolumeElegivel() &&
                m.relativo.estado==RelativoDisponivel && m.sessao.inicio>0 &&
                (m.bloqueios&(MascaraAbs(AbSessao)|MascaraAbs(AbCorte)|MascaraAbs(AbQualidade)))==0;
   if(!coberto || novo) { de_contiguo=0; frente_contigua=0; }
   if(!coberto || d.fronteira<=0 || nbar<=0) return;
   if(de_contiguo==0 || frente_contigua<m.sessao.inicio || frente_contigua<m.janela.qualidade.de_exclusivo)
     {
      de_contiguo=d.fronteira+1; frente_contigua=d.fronteira; frente_projetada=d.fronteira;
      return;
     }
   if(d.fronteira<=frente_contigua) return;
   frente_contigua=d.fronteira;
   int desloc=BarraAbs((datetime)(frente_projetada/1000));
   if(desloc<0) { frente_projetada=d.fronteira; return; }
   for(int i=desloc; i>=0; i--)
     {
      datetime ab=iTime(_Symbol,_Period,i);
      long fim=(long)FimBarra(ab)*1000-1;
      if(fim>d.fronteira || i==0) break;
      if(fim<=frente_projetada || (long)ab*1000<de_contiguo) { frente_projetada=fim; continue; }
      int pos=nbar-1-i;
      if(provas_n==AB_BARRAS) { provas_de=(provas_de+1)%AB_BARRAS; provas_n--; }
      provas[(provas_de+provas_n)%AB_BARRAS]=ab; provas_n++;
      bCobertura[pos]=1;
      if(bQuantidade[pos]==EMPTY_VALUE) bQuantidade[pos]=0;
      if(bCompra[pos]==EMPTY_VALUE) bCompra[pos]=0;
      if(bVenda[pos]==EMPTY_VALUE) bVenda[pos]=0;
      frente_projetada=fim;
     }
  }
// Projeções adicionais são fotografias observadas no candle corrente.
// Uma revisão posterior não reescreve o estado publicado em candle fechado.
void PublicarScore()
  {
   static datetime barra=0;
   static long score=-1,zona=-1,ctx=-1;
   if(nbar<=0 || abertura_atual<=0 || (ctx==contexto07 && score==camada.versao && zona==camada.defesa.versao &&
      barra==abertura_atual && !refazer07)) return;
   if(!BuffersProntos(nbar)) return;
   int pos=nbar-1;
   long de=(long)abertura_atual*1000,ate=(long)FimBarra(abertura_atual)*1000;
   SScore melhor[2]; ZeroMemory(melhor);
   int faixa[2]={-1,-1};
   SAbsEvento e;
   for(int i=0;i<ArraySize(camada.scores) && detector_abs.Evento(i,e);i++)
     {
      if(e.disponivel<de || e.disponivel>=ate || camada.scores[i].id!=e.id) continue;
      int l=e.origem.passivo==Comprador ? 0 : 1;
      if(PreferirScore(camada.scores[i],melhor[l])) melhor[l]=camada.scores[i];
     }
   for(int k=0;k<camada.defesa.n;k++)
     {
      SDefesa z=camada.defesa.zonas[k];
      if(z.criada>=ate || z.atualizada>=ate || z.notificada>=ate || z.revisada>=ate || (!z.Aberta() && MathMax(z.notificada,z.revisada)<de)) continue;
      int l=z.lado==Comprador ? 0 : 1;
      int j=faixa[l];
      if(j<0 || z.ordem>camada.defesa.zonas[j].ordem) faixa[l]=k;
     }
   LimparAdicionais(pos);
   for(int l=0;l<2;l++)
     {
      SScore s=melhor[l];
      if(s.id>0)
        {
         if(l==0) { bSC[pos]=s.inicial.total; bIC[pos]=(double)s.id; bQC[pos]=s.qualidade; }
         else { bSV[pos]=s.inicial.total; bIV[pos]=(double)s.id; bQV[pos]=s.qualidade; }
        }
      if(faixa[l]<0) continue;
      SDefesa z=camada.defesa.zonas[faixa[l]];
      double a=PrecoDoIndice(z.baixo,contrato_abs.grade),b=PrecoDoIndice(z.alto,contrato_abs.grade);
      double media=z.qualidade==ScoreValido ? z.Media() : EMPTY_VALUE;
      if(l==0) { bMinC[pos]=a; bMaxC[pos]=b; bMedC[pos]=media; bZC[pos]=(double)z.id; bEC[pos]=z.estado; }
      else { bMinV[pos]=a; bMaxV[pos]=b; bMedV[pos]=media; bZV[pos]=(double)z.id; bEV[pos]=z.estado; }
     }
   ctx=contexto07; score=camada.versao; zona=camada.defesa.versao; barra=abertura_atual; refazer07=false;
  }

void PublicarBuffers()
  {
   if(revisao_publicada==detector_abs.Revisao() || !BuffersProntos(nbar)) return;
   ulong inicio=GetMicrosecondCount();
   for(int i=0;i<publicadas_n;i++)
     {
      int desloc=BarraAbs(barras_publicadas[i],true);
      if(desloc<0) continue;
      int pos=nbar-1-desloc;
      double prova=bCobertura[pos];
      LimparBarra(pos);
      bCobertura[pos]=prova;
      // Uma barra que já registrou candidato fica N/D quando sair da retenção.
     }
   ZeroMemory(barras);
   publicadas_n=0;
   bool aguarda=false;
   SAbsEvento e;
   for(int i=0;detector_abs.Evento(i,e);i++)
     {
      datetime disponivel=(datetime)(e.disponivel/1000);
      int desloc=BarraAbs(disponivel);
      if(desloc<0)
        {
         if(disponivel>=FimBarra(abertura_atual)) aguarda=true;
         continue;
        }
      if(barras[desloc].qtd==0)
        {
         if(publicadas_n>=ArraySize(barras_publicadas))
           { IndicePainel(__FUNCTION__,"barras",publicadas_n,publicadas_n,ArraySize(barras_publicadas),e.id); return; }
         barras_publicadas[publicadas_n++]=iTime(_Symbol,_Period,desloc);
        }
      ContarAbsBarra(barras[desloc],i,e);
     }
   for(int i=0;i<publicadas_n;i++)
     {
      int desloc=BarraAbs(barras_publicadas[i],true);
      if(desloc<0 || barras[desloc].qtd==0) continue;
      if(!detector_abs.Evento(barras[desloc].ultimo_slot,e) || e.id!=barras[desloc].ultimo_id)
        { IndicePainel(__FUNCTION__,"último do candle",barras[desloc].ultimo_slot,publicadas_n,500,barras[desloc].ultimo_id); continue; }
      int pos=nbar-1-desloc;
      double valores[15];
      ValoresAbsBarra(barras[desloc],e,bCobertura[pos]==1,valores);
      bCompra[pos]=valores[0]; bVenda[pos]=valores[1]; bPreco[pos]=valores[2]; bVolume[pos]=valores[3];
      bDelta[pos]=valores[4]; bDeltaPct[pos]=valores[5]; bRelativo[pos]=valores[6]; bConcentracao[pos]=valores[7];
      bAmplitude[pos]=valores[8]; bEstado[pos]=valores[9]; bQualidade[pos]=valores[10]; bQuantidade[pos]=valores[11];
      bId[pos]=valores[12]; bMercado[pos]=valores[13]; bCobertura[pos]=valores[14];
     }
   revisao_publicada=aguarda ? -1 : detector_abs.Revisao();
   tempo_buffers.Somar(GetMicrosecondCount()-inicio);
  }
string DetalhesEvento(const SAbsEvento &e)
  {
   SAbsMetricas m=e.origem;
   return StringFormat("#%I64d %s | %s agressor / %s passivo inferido\n%s [%s–%s] | vol. %s | Delta %s (%s%%)\nVR %s | concentração %s%% | amplitude %I64d t | progresso %s | %d horários\n%s | %s\nFim %s | disponível %s | detecção local %s",
                       e.id,TipoAbs(m.passivo),LadoAbs(m.agressor),LadoAbs(m.passivo),
                       PrecoAbs(m.principal),PrecoAbs(m.inferior),PrecoAbs(m.superior),NumAbs(m.volume_agressor),
                       NumAbs(m.janela.totais.Delta()),RazaoTextoAbs(m.janela.totais.DeltaPct()),RelTextoAbs(m.relativo),
                       RazaoTextoAbs(m.concentracao),m.amplitude,ProgressoAbs(m),m.timestamps_regiao,
                       NomeEstadoAbs(e.estado),NomeQualidadeAbs(e.qualidade),HoraAbs(m.janela.qualidade.ate),
                       HoraAbs(e.disponivel),LocalAbs(e.deteccao_local));
  }
string EstadoHorizonte(const SAbsHorizonte &h)
  { return AbsResultadoPendente(h) ? "Pendente" : NomeEstadoAbs(h.estado); }
string EstadoCurtoAbs(EstadoAbsorcao estado)
  {
   switch(estado)
     {
      case AbsRespostaContraria: return "contrária";
      case AbsContinuacao: return "continuação";
      case AbsSemDesfecho: return "sem desfecho";
      case AbsRespostaIndeterminada: return "indeterminado";
      case AbsInvalidado: return "invalidado";
      case AbsEncerrado: return "interrompido";
      default: return "pendente";
     }
  }
int HorizonteVisual(const SAbsEvento &e)
  {
   int h=horizonte_visual==-1 ? e.primario : horizonte_visual;
   int qtd=e.primario==AB_HORIZONTES ? AB_SERIES_OBSERVACAO : AB_HORIZONTES;
   if(h>=0 && h<qtd && (horizonte_visual==-1 || h<AB_HORIZONTES)) return h;
   IndicePainel(__FUNCTION__,"horizontes",h,qtd,ArraySize(e.horizontes),e.id);
   return -1;
  }
string NomeFiltroAbs()
  {
   const string nomes[]={"Todos","Compras","Vendas","Pendentes","Contrária","Continuação","Sem desfecho","Invalidados"};
   return filtro_visual>=0 && filtro_visual<ArraySize(nomes) ? nomes[filtro_visual] : "N/D";
  }
bool FiltroMarcadorAbs(const SAbsEvento &e,const SAbsHorizonte &h)
  {
   switch(filtro_visual)
     {
      case 1: return e.origem.passivo==Comprador;
      case 2: return e.origem.passivo==Vendedor;
      case 3: return AbsResultadoPendente(h);
      case 4: return h.estado==AbsRespostaContraria;
      case 5: return h.estado==AbsContinuacao;
      case 6: return h.estado==AbsSemDesfecho;
      case 7: return h.estado==AbsInvalidado || h.estado==AbsEncerrado;
     }
   return true;
  }
string SimboloMarcadorAbs(EstadoAbsorcao estado)
  {
   switch(estado)
     {
      case AbsRespostaContraria: return "●";
      case AbsContinuacao: return "×";
      case AbsSemDesfecho: return "–";
      case AbsRespostaIndeterminada: return "?";
      case AbsInvalidado: return "!";
      case AbsEncerrado: return "◇";
      default: return "○";
     }
  }
string HorizontesTextoAbs(const SAbsEvento &e)
  {
   string s="";
   for(int h=0;h<AB_HORIZONTES;h++)
      s+=(h==0 ? "" : " | ")+IntegerToString(e.horizontes[h].segundos)+"s "+EstadoCurtoAbs(e.horizontes[h].estado);
   return s;
  }
// Só se consultam as dimensões dos outros painéis desta versão. Nenhum
// objeto externo é movido ou apagado. O mesmo ordenamento vale nas instâncias.
void DividirGraficoAbs(ulong agora,int dpi,int &w,int &h)
  {
   if(agora>=checar_paineis)
     {
      checar_paineis=agora+500;
      int total=ObjectsTotal(0,0,OBJ_RECTANGLE_LABEL);
      if(total<0) return;
      if(total>ArraySize(vizinhos_abs) && ArrayResize(vizinhos_abs,total,4)!=total)
        { IndicePainel(__FUNCTION__,"painéis",total-1,total,ArraySize(vizinhos_abs)); return; }
      string proprio=prefixo+"pf";
      int n=0,ordem=0;
      for(int i=0;i<total;i++)
        {
         string nome=ObjectName(0,i,0,OBJ_RECTANGLE_LABEL);
         if(nome==proprio || StringFind(nome,"WDO.ABS.110.")!=0 || StringSubstr(nome,StringLen(nome)-3)!=".pf") continue;
         if(StringCompare(nome,proprio)<0) ordem++;
         SRetanguloAbs r={};
         r.x=(int)ObjectGetInteger(0,nome,OBJPROP_XDISTANCE);
         r.y=(int)ObjectGetInteger(0,nome,OBJPROP_YDISTANCE);
         r.w=(int)ObjectGetInteger(0,nome,OBJPROP_XSIZE);
         r.h=(int)ObjectGetInteger(0,nome,OBJPROP_YSIZE);
         if(n>=vizinhos_n || r.x!=vizinhos_abs[n].x || r.y!=vizinhos_abs[n].y ||
            r.w!=vizinhos_abs[n].w || r.h!=vizinhos_abs[n].h) refazer_marcadores=true;
         vizinhos_abs[n++]=r;
        }
      if(n!=vizinhos_n) refazer_marcadores=true;
      vizinhos_n=n; posicao_abs=ordem;
     }
   if(!ExibirPainel) return;
   int quantos=vizinhos_n+1;
   int colunas=MathMin(quantos,MathMax(1,w/(int)MathCeil(268.0*dpi/96)));
   int filas=1+(quantos-1)/colunas;
   w/=colunas; h/=filas;
   int x=(posicao_abs%colunas)*w,y=(posicao_abs/colunas)*h;
   if(x!=origem_x_abs || y!=origem_y_abs)
     { origem_x_abs=x; origem_y_abs=y; largura_anterior=-1; refazer_marcadores=true; }
  }
bool SobPainelAbs(int x,int y,int raio)
  {
   if(AbsIntersecaoPainel(x,y,raio,6+origem_x_abs,5+origem_y_abs,painel_largura,painel_altura)) return true;
   for(int i=0;i<vizinhos_n;i++)
      if(AbsIntersecaoPainel(x,y,raio,vizinhos_abs[i].x,vizinhos_abs[i].y,vizinhos_abs[i].w,vizinhos_abs[i].h)) return true;
   return false;
  }
string DescreverScore(const SScore &s)
  {
   return StringFormat("#%I64d • %s/100 • %s • %s  %s\nVolume %s/30 • Foco %s/25 • Contenção %s/30 • Persistência %s/15\n%s",
      s.id,TextoScore(s.inicial.total),Intensidade(s.inicial.total),NomeQualidadeScore(s.qualidade),s.Motivo(),
      TextoScore(s.inicial.volume),TextoScore(s.inicial.foco),TextoScore(s.inicial.contencao),TextoScore(s.inicial.persistencia),
      s.regiao==0 ? "Sem região" : StringFormat("Região #%I64d • %s",s.regiao,s.independente ? "independente" : "sem prova de independência"));
  }
bool MostrarZona(const SDefesa &z)
  {
   if((filtro_visual==1 && z.lado!=Comprador) || (filtro_visual==2 && z.lado!=Vendedor)) return false;
   if(z.Media()<verScoreMinimoVisual || (verSomenteReforcadas && z.estado!=DzReforcada)) return false;
   if(!z.Aberta()) return verMostrarEncerradas;
   return z.estado!=DzInicial || verMostrarIniciais;
  }
string LinhaDefesa(const SDefesa &z,int parte)
  {
   if(parte==0) return StringFormat("#%I64d %s %s–%s  %s%s",z.id,z.lado==Comprador ? "COMPRA" : "VENDA",
      PrecoAbs(z.baixo),PrecoAbs(z.alto),NomeDefesa(z.estado),z.conflito ? " • CONFLITO" : "");
   if(parte==1) return StringFormat("Média %s • %d eventos • %d indep. • %I64ds",
      z.qualidade==ScoreValido ? TextoScore(z.Media()) : "N/D",z.associados,z.independentes,z.Idade(camada.defesa.fronteira)/1000);
   return StringFormat("Máx %s • %d rel. • volume %s • reforço há %I64ds",TextoScore(z.maximo),z.relacionados,
      z.volume_conhecido ? NumAbs(z.volume,0) : "N/D",MathMax(0,(z.Aberta() ? camada.defesa.fronteira : z.fim)-z.reforco)/1000);
  }
string DicaDefesa(const SDefesa &z)
  {
   return LinhaDefesa(z,0)+"\n"+LinhaDefesa(z,1)+"\n"+LinhaDefesa(z,2)+"\n"+NomeQualidadeScore(z.qualidade)+
          " • "+z.causa+" "+z.revisao+"\n"+HoraAbs(z.criada)+" • "+IntegerToString(z.Largura())+" ticks";
  }
void ListaDefesas()
  {
   if(lista_versao==camada.defesa.versao && lista_filtro==filtro_visual) return;
   lista_versao=camada.defesa.versao; lista_filtro=filtro_visual;
   qtd_zonas=0;
   for(int i=0;i<camada.defesa.n;i++)
     {
      if(!MostrarZona(camada.defesa.zonas[i])) continue;
      int j=qtd_zonas++;
      while(j>0 && camada.defesa.zonas[lista_zonas[j-1]].id<camada.defesa.zonas[i].id)
        { lista_zonas[j]=lista_zonas[j-1]; j--; }
      lista_zonas[j]=i;
     }
  }
// A resolução temporal dos objetos é de um segundo. Arredonda a abertura
// para cima e o fim para baixo. A posição em preço permanece exata.
bool DesenharDefesas()
  {
   if(!verExibirRegioes || prefixo=="") return false;
   static long ultima=-1,segundo=-1,ctx=-1,visual=-1;
   static int filtro=-1;
   long fim=camada.defesa.fronteira/1000;
   if(ultima==camada.defesa.versao && segundo==fim && ctx==contexto07 && filtro==filtro_visual && visual==revisao_visual07) return false;
   visual=revisao_visual07;
   ultima=camada.defesa.versao; segundo=fim; ctx=contexto07; filtro=filtro_visual;
   ListaDefesas();
   int usados=0;
   for(int i=0;i<MathMin(qtd_zonas,verLimiteRegioesVisuais);i++)
     {
      SDefesa z=camada.defesa.zonas[lista_zonas[i]];
      for(int j=0;j<z.faixas && usados<LimiteFaixasGraficas;j++)
        {
         datetime de=(datetime)((z.faixa[j].inicio+999)/1000);
         datetime ate=(datetime)(j+1<z.faixas ? z.faixa[j+1].inicio/1000 : (z.Aberta() ? fim : z.fim/1000));
         if(!z.Aberta() && ate>(datetime)(z.fim/1000)) ate=(datetime)(z.fim/1000);
         if(ate<=de) continue;
         double a=PrecoDoIndice(z.faixa[j].baixo,contrato_abs.grade),b=PrecoDoIndice(z.faixa[j].alto,contrato_abs.grade);
         string nome=prefixo+"dz"+IntegerToString(usados++);
         ENUM_OBJECT tipo=a==b ? OBJ_TREND : OBJ_RECTANGLE;
         int slot=usados-1;
         if(slot<desenhadas && tipos_faixas07[slot]!=(int)tipo) ObjectDelete(0,nome);
         if(!ObjectCreate(0,nome,tipo,0,de,a,ate,b)) { ultima=-1; continue; }
         tipos_faixas07[slot]=(int)tipo;
         if(tipo==OBJ_TREND)
           {
            ObjectSetInteger(0,nome,OBJPROP_RAY_LEFT,false);
            ObjectSetInteger(0,nome,OBJPROP_RAY_RIGHT,false);
           }
         else ObjectSetInteger(0,nome,OBJPROP_FILL,false);
         color cor=z.lado==Comprador ? C'42,156,101' : C'192,80,83';
         if(z.estado==DzSuspensa || !z.Aberta() || z.qualidade!=ScoreValido) cor=secundario_abs;
         ObjectSetInteger(0,nome,OBJPROP_COLOR,cor);
         ObjectSetInteger(0,nome,OBJPROP_WIDTH,z.estado==DzReforcada ? 2 : 1);
         ObjectSetInteger(0,nome,OBJPROP_STYLE,z.estado==DzSuspensa ? STYLE_DASH : STYLE_SOLID);
         ObjectSetInteger(0,nome,OBJPROP_BACK,true);
         ObjectSetInteger(0,nome,OBJPROP_SELECTABLE,false);
         ObjectSetInteger(0,nome,OBJPROP_HIDDEN,true);
         ObjectSetString(0,nome,OBJPROP_TOOLTIP,verDetalhesTooltip ? DicaDefesa(z) : "\n");
        }
     }
   for(int i=usados;i<desenhadas;i++) ObjectDelete(0,prefixo+"dz"+IntegerToString(i));
   bool mudou=usados>0 || desenhadas>0;
   desenhadas=usados; pico_objetos=MathMax(pico_objetos,usados);
   return mudou;
  }

int TelaScore(string &linhas[])
  {
   SAbsEvento e;
   if(!detector_abs.Ultimo(e)) { linhas[0]="Aguardando candidato estabilizado"; return 1; }
   int i=0;
   while(i<ArraySize(camada.scores) && camada.scores[i].id!=e.id) i++;
   if(i>=ArraySize(camada.scores)) { linhas[0]="Score N/D"; return 1; }
   SScore s=camada.scores[i];
   linhas[0]=StringFormat("#%I64d  %s  •  %s / 100  •  %s",e.id,e.origem.passivo==Comprador ? "COMPRA" : "VENDA",TextoScore(s.inicial.total),Intensidade(s.inicial.total));
   linhas[1]="Qualidade  "+NomeQualidadeScore(s.qualidade)+"  "+s.Motivo();
   linhas[2]="Volume relativo                 "+TextoScore(s.inicial.volume)+" / 30";
   linhas[3]="Dominância e concentração   "+TextoScore(s.inicial.foco)+" / 25";
   linhas[4]="Contenção                       "+TextoScore(s.inicial.contencao)+" / 30";
   linhas[5]="Persistência                     "+TextoScore(s.inicial.persistencia)+" / 15";
   linhas[6]=PerfilScore(e);
   linhas[7]=StringFormat("Faixa • maior %s%% • %d horários • %d negócios agressores",RazaoTextoAbs(e.origem.maior_regiao_pct),
             e.origem.timestamps_regiao,e.origem.negocios_lado_regiao);
   linhas[8]="Eficiência "+RazaoTextoAbs(e.origem.por_tick)+" vol./tick";
   linhas[9]=s.regiao==0 ? "Sem região" : StringFormat("Região #%I64d • %s",s.regiao,s.independente ? "independente" : "sem prova de independência");
   linhas[10]="Formação "+HoraAbs(s.formacao)+" • disponível "+HoraAbs(s.publicacao);
   return 11;
  }

bool Marcadores()
  {
   if(!verExibirMarcadores || prefixo=="") return false;
   bool vista=false;
   if(!ExibirPainel)
     {
      int w=1,h=1;
      painel_dpi=(int)MathMax(96,TerminalInfoInteger(TERMINAL_SCREEN_DPI));
      DividirGraficoAbs(GetTickCount64(),painel_dpi,w,h);
     }
   if(painel_largura>0 || vizinhos_n>0)
     {
      long primeira=ChartGetInteger(0,CHART_FIRST_VISIBLE_BAR),escala=ChartGetInteger(0,CHART_SCALE);
      double minimo=ChartGetDouble(0,CHART_PRICE_MIN),maximo=ChartGetDouble(0,CHART_PRICE_MAX);
      vista=primeira!=vista_primeira || escala!=vista_escala || minimo!=vista_minimo || maximo!=vista_maximo;
      vista_primeira=primeira; vista_escala=escala; vista_minimo=minimo; vista_maximo=maximo;
     }
   long revisao_h=detector_abs.RevisaoHorizontes();
   if(!refazer_marcadores && !vista && revisao_marcadores==revisao_h) return false;
   bool alterou=false,falhou=false;
   SAbsEvento e;
   for(int i=0;detector_abs.Evento(i,e);i++)
     {
      if(i>=ArraySize(ids_marcadores)) { IndicePainel(__FUNCTION__,"marcadores",i,i+1,ArraySize(ids_marcadores),e.id); break; }
      string nome=prefixo+"ev"+IntegerToString(i);
      bool novo=ids_marcadores[i]!=e.id;
      datetime mercado=(datetime)(e.disponivel/1000);
      double preco=PrecoDoIndice(e.origem.principal,contrato_abs.grade);
      int h=HorizonteVisual(e);
      if(h<0)
        {
         if(ids_marcadores[i]!=0) { ObjectDelete(0,nome); ids_marcadores[i]=0; alterou=true; }
         continue;
        }
      SAbsHorizonte horizonte=e.horizontes[h];
      if(i>=ArraySize(camada.scores) || camada.scores[i].id!=e.id) continue;
      SScore s=camada.scores[i];
      bool visivel=FiltroMarcadorAbs(e,horizonte) && (verScoreMinimoVisual<=0 ||
                   (s.inicial.total!=EMPTY_VALUE && s.inicial.total>=verScoreMinimoVisual));
      if(visivel && (painel_largura>0 || vizinhos_n>0))
        {
         int x,y;
         int raio=(int)MathCeil((verNumeroScore ? 48.0 : 17.0)*MathMax(96,painel_dpi)/96);
         visivel=ChartTimePriceToXY(0,0,mercado,preco,x,y) &&
                 !SobPainelAbs(x,y,raio);
        }
      if(novo)
        {
         if(ids_marcadores[i]!=0) ObjectDelete(0,nome);
         ids_marcadores[i]=0;
         if(!ObjectCreate(0,nome,OBJ_TEXT,0,mercado,preco))
           { falhou=true; continue; }
         ObjectSetInteger(0,nome,OBJPROP_ANCHOR,ANCHOR_CENTER);
         ObjectSetInteger(0,nome,OBJPROP_SELECTABLE,false);
         ObjectSetInteger(0,nome,OBJPROP_HIDDEN,true);
         ObjectSetInteger(0,nome,OBJPROP_FONTSIZE,9+2*MathMax(0,ClasseScore(s.inicial.total)));
         ObjectSetString(0,nome,OBJPROP_FONT,"Segoe UI Symbol");
        }
      if(novo || visibilidade_marcadores[i]!=visivel)
        {
         ObjectSetInteger(0,nome,OBJPROP_TIMEFRAMES,visivel ? OBJ_ALL_PERIODS : OBJ_NO_PERIODS);
         visibilidade_marcadores[i]=visivel;
         alterou=true;
        }
      long assinatura=(revisao_visual07%100000)*10000000+(h+1)*1000000+horizonte.estado*100000+horizonte.qualidade*10000+e.qualidade_formacao*1000;
      for(int j=0;j<AB_HORIZONTES;j++) assinatura=assinatura*10+e.horizontes[j].estado;
      if(novo || assinatura!=assinatura_marcadores[i])
        {
         color tinta=e.origem.passivo==Comprador ? compra_abs : venda_abs;
         if(horizonte.estado==AbsInvalidado || s.qualidade!=ScoreValido) tinta=atencao_abs;
         ObjectSetInteger(0,nome,OBJPROP_COLOR,tinta);
         ObjectSetString(0,nome,OBJPROP_TEXT,(s.qualidade!=ScoreValido ? "!" : SimboloMarcadorAbs(horizonte.estado))+(verNumeroScore ? " "+TextoScore(s.inicial.total) : ""));
         ObjectSetString(0,nome,OBJPROP_TOOLTIP,!verDetalhesTooltip ? "\n" : DescreverScore(s)+"\n"+DetalhesEvento(e)+"\n"+HorizontesTextoAbs(e)+
                         "\n"+StringFormat("%ds | geração %I64d | segmento %I64d | %s\nDetalhes em Eventos → Relatório",
                                          e.configuracao.janela,e.geracao,e.origem.janela.qualidade.segmento,
                                          e.origem.bloco ? "Em bloco" : "Sem concentração em bloco"));
         assinatura_marcadores[i]=assinatura;
         alterou=true;
        }
      if(visivel && e.visual_local==0) detector_abs.Apresentado(i,e.id,TimeLocal(),GetTickCount64());
      ids_marcadores[i]=e.id;
     }
   refazer_marcadores=falhou;
   if(!falhou) revisao_marcadores=revisao_h;
   return alterou;
  }

string FalhasAbs(ulong mascara)
  {
   string texto="";
   for(int i=0;i<AB_MOTIVOS;i++)
      if((mascara&MascaraAbs(i))!=0)
         texto+=(texto=="" ? "" : " · ")+NomeMotivoAbs(i);
   return texto=="" ? "Nenhum" : texto;
  }
string SituacaoAbs(const SAbsMetricas &m,int i)
  {
   ulong bit=MascaraAbs(i);
   if((m.adiados&bit)!=0) return "Não avaliado — requisito anterior";
   if((m.sem_dado&bit)!=0) return "N/D";
   return (m.checados&bit)==0 ? "Não avaliado" : ((m.bloqueios&bit)!=0 ? "Bloqueado" : "OK");
  }
string ItemAbs(const SAbsMetricas &m,int i,string detalhe="")
  { return NomeMotivoAbs(i)+"  "+SituacaoAbs(m,i)+(detalhe=="" ? "" : "  |  "+detalhe); }

string ResumoHorizonteAbs(const SAbsEstatistica &r,int h)
  {
   return StringFormat("%ds | %I64d Ctr · %I64d Cont · %I64d Sem | %I64d pend.",AbsHorizontes[h],
                       r.estados[h][AbsRespostaContraria],r.estados[h][AbsContinuacao],
                       r.estados[h][AbsSemDesfecho],r.estados[h][AbsCandidato]);
  }
string NomePerfilAbs(int perfil)
  {
   const string nomes[]={"Comprador","Vendedor","Em bloco","Sem bloco","Persistente","Distribuído","Relacionado"};
   return perfil>=0 && perfil<ArraySize(nomes) ? nomes[perfil] : "N/D";
  }
bool OrdenarEventosAbs()
  {
   SAbsDados d;
   detector_abs.Dados(d);
   long gerados=d.candidatos_buy+d.candidatos_sell;
   if(revisao_lista==gerados && ArraySize(eventos_ordenados)==d.retidos) return true;
   revisao_lista=-1;
   if(d.retidos<0 || d.retidos>ArraySize(selecionados) ||
      ArrayResize(eventos_ordenados,d.retidos,500)!=d.retidos)
     { IndicePainel(__FUNCTION__,"ordenação",d.retidos-1,d.retidos,ArraySize(eventos_ordenados)); return false; }
   SAbsEvento e;
   for(int i=0;i<d.retidos;i++)
     {
      if(!detector_abs.Evento(i,e) || e.id<=0 || e.id>LONG_MAX/512)
        { IndicePainel(__FUNCTION__,"retidos",i,d.retidos,ArraySize(eventos_ordenados)); return false; }
      eventos_ordenados[i]=e.id*512+i;
     }
   if(d.retidos>1 && !ArraySort(eventos_ordenados))
     { IndicePainel(__FUNCTION__,"ordenação",0,d.retidos,ArraySize(eventos_ordenados)); return false; }
   revisao_lista=gerados;
   return true;
  }
bool ResolverEventoAbs(long chave,SAbsEvento &e)
  {
   int slot=(int)(chave%512);
   if(chave>=512 && detector_abs.Evento(slot,e) && e.id==chave/512) return true;
   IndicePainel(__FUNCTION__,"chave expirada",slot,ArraySize(eventos_ordenados),parametros.eventos,chave/512);
   ZeroMemory(e);
   return false;
  }

long revisao_selecao=-1;
SAbsEstatistica populacao_abs,comum_abs;
SAbsPerfis perfis_abs;
int cobertura_nd[AB_HORIZONTES];
bool SelecionarAbs()
  {
   static int filtro=-1,horizonte=-2,janela=-1;
   long revisao=detector_abs.RevisaoPerfis();
   if(revisao_selecao==revisao && filtro==filtro_visual && horizonte==horizonte_visual &&
      janela==parametros.janela) return true;
   revisao_selecao=-1; selecionados_n=0;
   if(!OrdenarEventosAbs()) return false;
   ZeroMemory(populacao_abs); ZeroMemory(comum_abs); ZeroMemory(cobertura_nd);
   SAbsEvento e;
   for(int i=ArraySize(eventos_ordenados)-1;i>=0;i--)
     {
      if(!ResolverEventoAbs(eventos_ordenados[i],e)) return false;
      int visual=HorizonteVisual(e);
      if(visual<0) return false;
      if(!FiltroMarcadorAbs(e,e.horizontes[visual])) continue;
      int slot=(int)(eventos_ordenados[i]%512);
      if(slot<0 || slot>=ArraySize(camada.scores) || camada.scores[slot].id!=e.id) continue;
      double valor=camada.scores[slot].inicial.total;
      if(verScoreMinimoVisual>0 && (valor==EMPTY_VALUE || valor<verScoreMinimoVisual)) continue;
      selecionados[selecionados_n++]=eventos_ordenados[i];
      bool buy=e.origem.passivo==Comprador,rel=e.relacao.anterior>0,maduro=true;
      populacao_abs.Candidato(buy,rel);
      for(int h=0;h<AB_HORIZONTES;h++)
        {
         SAbsHorizonte x=e.horizontes[h];
         populacao_abs.Mover(h,AbsCandidato,x.estado);
         if(x.metricas_comprometidas || x.qualidade!=AbsObservada) { cobertura_nd[h]++; maduro=false; }
         if(x.metricas_ate<x.prazo || AbsResultadoPendente(x)) maduro=false;
        }
      if(!maduro) continue;
      comum_abs.Candidato(buy,rel);
      for(int h=0;h<AB_HORIZONTES;h++) comum_abs.Mover(h,AbsCandidato,e.horizontes[h].estado);
     }
   detector_abs.Perfis(perfis_abs,parametros.janela);
   filtro=filtro_visual; horizonte=horizonte_visual; janela=parametros.janela;
   revisao_selecao=revisao;
   return true;
  }
string LinhaEventoAbs(int ordem,int partes=1,int parte=0)
  {
   if(ordem<1 || ordem>selecionados_n || ordem>ArraySize(selecionados))
     { IndicePainel(__FUNCTION__,"seleção",ordem-1,selecionados_n,ArraySize(selecionados)); return "N/D"; }
   SAbsEvento e;
   if(!ResolverEventoAbs(selecionados[ordem-1],e)) return "Evento indisponível";
   int j=HorizonteVisual(e);
   if(j<0) return "Horizonte N/D";
   SAbsHorizonte h=e.horizontes[j];
   string lado=StringFormat("#%I64d %s/%s",e.id,LadoAbs(e.origem.agressor),LadoAbs(e.origem.passivo));
   string preco=PrecoAbs(e.origem.principal),hora=HoraAbs(e.disponivel);
   string estado=EstadoCurtoAbs(h.estado),prazo=IntegerToString(h.segundos)+"s";
   if(partes==4)
     {
      if(parte==0) return lado;
      if(parte==1) return preco+" • H"+prazo;
      return parte==2 ? hora : estado;
     }
   if(partes==2) return parte==0 ? lado+"  "+preco : hora+"  "+estado+" "+prazo;
   return lado+"  "+preco+"  "+hora+"  "+estado+" ("+prazo+")";
  }
string FracaoAbs(long n,long total)
  { return IntegerToString(n)+" ("+(total>0 ? NumAbs(100.0*n/total,1)+"%" : "N/D")+")"; }
int ComparacaoAbs(string &linhas[],int i,const SAbsEstatistica &r,bool comum)
  {
   long n=r.Total();
   for(int h=0;h<AB_HORIZONTES;h++)
     {
      long ctr=r.estados[h][AbsRespostaContraria],cont=r.estados[h][AbsContinuacao],sem=r.estados[h][AbsSemDesfecho];
      long base=ctr+cont+sem;
      linhas[i++]=StringFormat("H%ds  n=%I64d  Ctr %s  Cont %s  Exp %s",AbsHorizontes[h],base,
                               FracaoAbs(ctr,base),FracaoAbs(cont,base),FracaoAbs(sem,base));
     }
   if(comum) return i;
   linhas[i++]="Demais estados / total • cobertura N/D pode se sobrepor";
   for(int h=0;h<AB_HORIZONTES;h++)
     {
      linhas[i++]=StringFormat("H%ds  Pend %s  Indet %s  Inv %s",AbsHorizontes[h],
                     FracaoAbs(r.estados[h][AbsCandidato],n),FracaoAbs(r.estados[h][AbsRespostaIndeterminada],n),
                     FracaoAbs(r.estados[h][AbsInvalidado],n));
      linhas[i++]="Interrompidos "+FracaoAbs(r.estados[h][AbsEncerrado],n)+"  |  Cobertura N/D "+FracaoAbs(cobertura_nd[h],n);
     }
   return i;
  }
string FonteAbs(const SAbsMetricas &m)
  {
   EstadoFluxo estado=origem_abs.qualidade.estado;
   if(estado==OFDesconectado || estado==OFErro) return "Fonte interrompida • "+EnumToString(estado);
   if(!origem_abs.CoberturaEstabilizada() || !m.janela.qualidade.VolumeElegivel())
      return "Cobertura insuficiente • "+EnumToString(estado);
   if(m.janela.totais.negocios==0) return "Sem negócios com cobertura • mercado possivelmente inativo";
   if(m.janela.totais.Classificado()==0) return "Sem volume classificado";
   return NomeAgregacao(m.janela.qualidade.temporal)+" • "+EnumToString(estado);
  }
string ReferenciaAbs(const SAbsMetricas &m)
  {
   if(!m.referencia.pronta) return "referência N/D";
   return m.referencia.mediana==0 ? "mediana zero" : "mediana "+NumAbs(m.referencia.mediana,1);
  }

int LinhasPainel(string &linhas[])
  {
   if(ArraySize(linhas)<AB_ITENS)
     { IndicePainel(__FUNCTION__,"itens",AB_ITENS-1,AB_ITENS,ArraySize(linhas)); return 0; }
   SAbsMetricas m;
   SAbsDados d;
   detector_abs.Metricas(m); detector_abs.Dados(d);
   SFlowTotals t=m.janela.totais;
   string volume=m.janela.qualidade.ate>0 && (t.negocios>0 || (m.janela.qualidade.VolumeElegivel() && origem_abs.CoberturaEstabilizada())) ? NumAbs(t.compra,0)+" / "+NumAbs(t.venda,0) : "N/D";
   if(aba==0)
     {
      linhas[0]=StringFormat("%s  %s  |  %ds  |  segmento %I64d",_Symbol,EnumToString(_Period),parametros.janela,d.segmento);
      linhas[1]=FonteAbs(m);
      linhas[2]="BUY / SELL "+volume+"  |  classif. "+RazaoTextoAbs(t.CoberturaVolume(),1)+"%";
      linhas[3]="Delta "+RazaoTextoAbs(m.janela.DeltaObservado())+"  |  "+RazaoTextoAbs(t.DeltaPct())+"%";
      linhas[4]=StringFormat("Volume relativo %s  |  referência %d/%d",RelTextoAbs(m.relativo),m.referencia.amostras,parametros.amostras)+" • "+ReferenciaAbs(m);
      linhas[5]="Amplitude "+(m.tem_amplitude ? IntegerToString(m.amplitude) : "N/D")+" t  |  progresso "+ProgressoAbs(m);
      linhas[6]="Preço "+PrecoAbs(m.principal)+"  |  concentração "+RazaoTextoAbs(m.concentracao)+"%";
      linhas[7]=m.tem_persistencia ? StringFormat("Agressor %s  |  %d horários na faixa%s",
                 LadoAbs(m.agressor),m.timestamps_regiao,m.bloco ? "  |  em bloco" : "") : "Persistência  N/D";
      linhas[8]="Eficiência "+RazaoTextoAbs(m.por_tick,1)+" / "+RazaoTextoAbs(m.por_progresso,1)+" vol./tick";
      linhas[9]=StringFormat("Primário pendente %d  |  perdas %I64d  |  evidências N/D %I64d",d.ativos,d.perdidos,d.evidencias_indisponiveis);
      linhas[10]="Bloqueios  "+FalhasAbs(m.bloqueios);
      SAbsEvento e;
      if(detector_abs.Ultimo(e))
         linhas[11]=StringFormat("Último #%I64d  %s/%s  |  %s",e.id,LadoAbs(e.origem.agressor),LadoAbs(e.origem.passivo),NomeEstadoAbs(e.estado));
      else linhas[11]="Nenhum candidato";
      linhas[12]=StringFormat("Acompanhamentos %d | retidos %d | sessão %s",d.acompanhamentos,d.retidos,HoraAbs(m.sessao.inicio));
      linhas[13]=StringFormat("Recusas por retenção %I64d  |  descartes %I64d",d.saturacoes,d.removidos);
      linhas[14]=StringFormat("Potencial defesa • %d abertas • %I64d recusas",camada.defesa.ativas,camada.defesa.recusas);
      if(!origem_abs.CoberturaEstabilizada()) linhas[14]+=" • cobertura pendente";
      return 15;
     }
   if(aba==1) return TelaScore(linhas);
   if(aba==3)
     {
      ListaDefesas();
      linhas[0]=StringFormat("Potencial defesa • %d visíveis / %d retidas • %I64d recusas",qtd_zonas,camada.defesa.n,camada.defesa.recusas);
      return 1+qtd_zonas;
     }
   if(aba==6)
     {
      linhas[0]=ItemAbs(m,AbJanela,NomeAgregacao(m.janela.qualidade.temporal));
      linhas[1]=ItemAbs(m,AbClassificacao,RazaoTextoAbs(t.CoberturaVolume(),1)+"% / ≥"+NumAbs(parametros.classificacao,1)+"%");
      linhas[2]=ItemAbs(m,AbReferencia,IntegerToString(m.referencia.amostras)+"/"+IntegerToString(parametros.amostras)+"  "+ReferenciaAbs(m));
      linhas[3]=ItemAbs(m,AbRelativo,RelTextoAbs(m.relativo)+" / ≥"+NumAbs(parametros.relativo,1)+"x");
      linhas[4]=ItemAbs(m,AbVolume,(m.agressor==SemAgressor ? "N/D" : NumAbs(m.volume_agressor,0))+" / ≥"+NumAbs(parametros.volume,0));
      linhas[5]=ItemAbs(m,AbDominancia,RazaoTextoAbs(m.dominancia,1)+"% / ≥"+NumAbs(parametros.dominancia,1)+"%");
      linhas[6]=ItemAbs(m,AbNegocios,(m.janela.qualidade.ate<=0 ? "N/D" : IntegerToString(t.negocios))+" / ≥"+IntegerToString(parametros.negocios));
      linhas[7]=ItemAbs(m,AbConcentracao,RazaoTextoAbs(m.concentracao,1)+"% / ≥"+NumAbs(parametros.concentracao,1)+"%");
      linhas[8]=ItemAbs(m,AbAmplitude,(m.tem_amplitude ? IntegerToString(m.amplitude) : "N/D")+" / ≤"+IntegerToString(parametros.amplitude)+" t");
      linhas[9]=ItemAbs(m,AbProgresso,ProgressoAbs(m)+" / ≤"+IntegerToString(parametros.progresso)+" t");
      linhas[10]=ItemAbs(m,AbPersistencia,(m.tem_persistencia ? IntegerToString(m.timestamps_regiao) : "N/D")+" / ≥"+IntegerToString(parametros.timestamps));
      linhas[11]=ItemAbs(m,AbSessao)+"  |  "+ItemAbs(m,AbQualidade);
      linhas[12]="Bloqueios  "+FalhasAbs(m.bloqueios);
      linhas[14]="Instância "+prefixo+" • contexto "+IntegerToString(contexto07);
      linhas[15]="Fronteira "+HoraAbs(ultimo_estavel07)+" • "+(origem_abs.CoberturaEstabilizada() ? "estabilizada" : "cobertura pendente");
      linhas[19]=ultimo_avanco07==0 ? "Último avanço N/D" : StringFormat("Sem avanço há %I64u s locais",(GetTickCount64()-ultimo_avanco07)/1000);
      linhas[16]="Cursor "+IntegerToString(d.id)+" • evidências "+IntegerToString(d.evidencia_id)+" • N/D "+IntegerToString(d.evidencias_indisponiveis);
      linhas[13]=m.bloqueios==0 && m.janela.qualidade.ate>0 ? "Filtros atendidos na janela" : "Sem novo candidato";
      linhas[17]="Regiões abertas "+IntegerToString(camada.defesa.ativas)+" • fila regional "+IntegerToString(camada.atraso);
      linhas[18]=mudanca07;
      return 20;
     }

   if(!SelecionarAbs()) { linhas[0]="Lista indisponível"; return 1; }
   if(aba==2)
     {
      linhas[0]=StringFormat("%s • %d de %d retidos • agressor/passivo",NomeFiltroAbs(),selecionados_n,d.retidos);
      return selecionados_n+1;
     }
   SAbsEstatistica estat;
   if(aba==4)
     {
      linhas[0]=StringFormat("%s • %d retidos • janelas e gerações mistas",NomeFiltroAbs(),selecionados_n);
      linhas[1]="n = contrárias + continuações + expirações";
      int i=ComparacaoAbs(linhas,2,populacao_abs,false);
      linhas[i++]=StringFormat("Coorte comum • %I64d de %d com os 4 trajetos cobertos",comum_abs.Total(),selecionados_n);
      return ComparacaoAbs(linhas,i,comum_abs,true);
     }
   detector_abs.Estatistica(CoorteInstancia,0,estat);
   linhas[0]=StringFormat("Acumulado sem filtro • %I64d candidatos • %I64d descartes",estat.Total(),d.removidos);
   detector_abs.Estatistica(CoorteJanela,parametros.janela,estat);
   linhas[1]=StringFormat("Janela %ds • %I64d avaliações • %I64d candidatos",parametros.janela,estat.avaliacoes,estat.Total());
   detector_abs.Estatistica(CoorteGeracao,d.geracao,estat);
   linhas[2]=StringFormat("Geração %I64d • %I64d avaliações • %I64d candidatos",d.geracao,estat.avaliacoes,estat.Total());
   for(int h=0;h<AB_HORIZONTES;h++) linhas[3+h]=ResumoHorizonteAbs(estat,h);
   linhas[7]=StringFormat("Retidos %ds • %d • maduros %I64d • excluídos %d",parametros.janela,perfis_abs.retidos,perfis_abs.maduros.Total(),perfis_abs.excluidos);
   for(int p=0;p<AB_PERFIS;p++) linhas[p+8]=NomePerfilAbs(p)+"  "+IntegerToString(perfis_abs.perfis[p].Total());
   linhas[15]="Perfis se sobrepõem • detalhes em Gerações e Relatório";
   int contagens[5]={},validos=0,nd=0;
   double soma=0;
   for(int i=0;i<d.retidos && i<ArraySize(camada.scores);i++)
     {
      SScore s=camada.scores[i];
      if(s.geracao!=d.geracao) continue;
      if(s.qualidade==ScoreND) nd++;
      if(s.qualidade!=ScoreValido) continue;
      int k=ClasseScore(s.inicial.total);
      if(k>=0) { contagens[k]++; soma+=s.inicial.total; validos++; }
     }
   linhas[16]=StringFormat("G%I64d • válidos %d • N/D %d • média %s",d.geracao,validos,nd,validos>0 ? TextoScore(soma/validos) : "N/D");
   linhas[17]=StringFormat("Faixas 0/20/40/60/80 • %d / %d / %d / %d / %d",contagens[0],contagens[1],contagens[2],contagens[3],contagens[4]);
   return 18;
  }

void GeometriaAbs(string nome,ENUM_OBJECT tipo,int x,int y,int w,int h)
  {
   ObjectCreate(0,nome,tipo,0,0,0);
   // Oculta o texto padrão até completar a geometria e o conteúdo.
   if(tipo!=OBJ_RECTANGLE_LABEL) ObjectSetString(0,nome,OBJPROP_TEXT," ");
   ObjectSetInteger(0,nome,OBJPROP_CORNER,CORNER_LEFT_UPPER);
   ObjectSetInteger(0,nome,OBJPROP_XDISTANCE,x+origem_x_abs);
   ObjectSetInteger(0,nome,OBJPROP_YDISTANCE,y+origem_y_abs);
   ObjectSetInteger(0,nome,OBJPROP_HIDDEN,true);
   ObjectSetInteger(0,nome,OBJPROP_SELECTABLE,false);
   if(tipo==OBJ_LABEL)
     {
      ObjectSetInteger(0,nome,OBJPROP_FONTSIZE,FontePainelAbs);
      ObjectSetString(0,nome,OBJPROP_FONT,"Segoe UI");
      return;
     }
   ObjectSetInteger(0,nome,OBJPROP_XSIZE,w);
   ObjectSetInteger(0,nome,OBJPROP_YSIZE,h);
   ObjectSetInteger(0,nome,OBJPROP_BGCOLOR,tipo==OBJ_BUTTON ? fundo_controle : fundo_abs);
   ObjectSetInteger(0,nome,OBJPROP_BORDER_COLOR,borda_abs);
   ObjectSetInteger(0,nome,OBJPROP_COLOR,tipo==OBJ_BUTTON ? texto_abs : borda_abs);
   if(tipo==OBJ_BUTTON)
     {
      ObjectSetInteger(0,nome,OBJPROP_FONTSIZE,8);
      ObjectSetInteger(0,nome,OBJPROP_ZORDER,10);
      ObjectSetString(0,nome,OBJPROP_FONT,"Segoe UI");
     }
  }
bool TextoPainelAbs(string nome,string texto,string &anterior,color c=C'241,245,249')
  {
   if(texto==anterior) return false;
   ObjectSetString(0,nome,OBJPROP_TEXT,texto);
   ObjectSetInteger(0,nome,OBJPROP_COLOR,c);
   anterior=texto;
   return true;
  }
struct SLayoutAbs
  {
   int largura,altura,passo,botao,colunas,filas,botoes,capacidade,visiveis,paginas,primeiro;
   bool direto;
  };

bool LayoutAbs(int w,int h,int dpi,int fonte,bool mini,SLayoutAbs &l)
  {
   ZeroMemory(l);
   if(w<1 || h<1 || dpi<96 || fonte<9 || fonte>12) return false;
   l.largura=MathMin(w-14,(int)MathCeil((mini ? 176 : 586)*dpi/96.0));
   l.passo=(int)MathCeil((fonte*1.45+6)*dpi/96.0);
   l.botao=(int)MathCeil(25.0*dpi/96);
   int minimo=(int)MathCeil(104.0*dpi/96);
   l.colunas=MathMin(4,(l.largura-16)/minimo);
   if(l.colunas<1) return false;
   l.direto=!mini && l.colunas==4 && h>=2*l.passo+4*l.botao+28;
   bool expandir=filtros07 && h>=2*l.passo+6*l.botao+28;
   l.botoes=mini ? 1 : (l.direto ? (expandir ? AB_BOTOES : 16) : 8);
   l.filas=(MathMin(l.botoes,8)+l.colunas-1)/l.colunas+(l.direto ? (l.botoes-8)/4 : 0);
   if(!mini && h<2*l.passo+l.filas*l.botao+28)
     {
      l.botoes=2; l.filas=(2+l.colunas-1)/l.colunas;
     }
   int livre=h-28-l.passo-l.filas*l.botao;
   if(livre<0) return false;
   l.capacidade=l.botoes<=2 ? 0 : MathMin(AB_LINHAS,livre/l.passo);
   return true;
  }
// A última página pode ter menos itens. O deslocamento usa a capacidade da página.
bool PaginarAbs(SLayoutAbs &l,int qtd,int pos)
  {
   if(qtd<0 || l.capacidade<0 || l.capacidade>AB_LINHAS) return false;
   l.paginas=l.capacidade>0 && qtd>0 ? 1+(qtd-1)/l.capacidade : 1;
   if(pos<0 || pos>=l.paginas) return false;
   l.primeiro=pos*l.capacidade;
   l.visiveis=MathMin(qtd-l.primeiro,l.capacidade);
   l.altura=14+(1+l.visiveis)*l.passo+l.filas*l.botao;
   return true;
  }
void PosicaoAbs(const SLayoutAbs &l,int i,int &x,int &y,int &w)
  {
   int coluna=i>=8 ? (i-8)%4 : i%l.colunas;
   int fila=i>=8 ? (i-8)/4 : i/l.colunas+(l.direto ? (l.botoes-8)/4 : 0);
   int n=i>=8 ? 4 : MathMin(l.colunas,MathMin(8,l.botoes)-(i-coluna));
   w=(l.largura-16)/n;
   x=14+coluna*w;
   y=12+l.passo*(1+l.visiveis)+fila*l.botao;
  }

int MedirTextoAbs(string texto,int dpi,bool medir)
  {
   uint w=0,h=0;
   if(medir && TextGetSize(texto,w,h)) return (int)w;
   return (int)MathCeil(StringLen(texto)*FontePainelAbs*1.15*dpi/96);
  }
int CorteAbs(string texto,int largura,int dpi,bool medir)
  {
   int n=StringLen(texto);
   if(MedirTextoAbs(texto,dpi,medir)<=largura) return n;
   int de=1,ate=n;
   while(de+1<ate)
     {
      int meio=(de+ate)/2;
      if(MedirTextoAbs(StringSubstr(texto,0,meio),dpi,medir)<=largura) de=meio;
      else ate=meio;
     }
   for(int k=de;k>de/2;k--) if(StringGetCharacter(texto,k)==' ') return k;
   return de;
  }
string trechos_abs[AB_TEXTO],originais_abs[AB_ITENS];
int item_abs[AB_TEXTO],trechos_n;
bool QuebrarAbs(const string &itens[],int qtd,int largura,int dpi,bool medir)
  {
   static int ultimo_n=-1,ultima_largura,ultimo_dpi;
   if(qtd<0 || qtd>ArraySize(itens) || qtd>AB_ITENS || largura<1)
     { IndicePainel(__FUNCTION__,"itens",qtd-1,qtd,ArraySize(itens)); return false; }
   bool mudou=ultimo_n!=qtd || ultima_largura!=largura || ultimo_dpi!=dpi;
   for(int i=0;!mudou && i<qtd;i++) mudou=originais_abs[i]!=itens[i];
   if(!mudou) return true;
   trechos_n=0; ultimo_n=-1;
   for(int i=0;i<qtd;i++)
     {
      string resto=itens[i];
      originais_abs[i]=resto;
      while(StringLen(resto)>0)
        {
         if(trechos_n>=AB_TEXTO)
           { IndicePainel(__FUNCTION__,"trechos",trechos_n,qtd,AB_TEXTO); return false; }
         int n=MathMin(60,CorteAbs(resto,largura,dpi,medir));
         trechos_abs[trechos_n]=StringSubstr(resto,0,n);
         item_abs[trechos_n++]=i;
         resto=StringSubstr(resto,n);
         StringTrimLeft(resto);
        }
     }
   ultimo_n=qtd; ultima_largura=largura; ultimo_dpi=dpi;
   return true;
  }
int paginas_abs=1,aba_anterior=-1;
string titulo_anterior;
bool Painel(ulong agora)
  {
   if(!ExibirPainel || prefixo=="") return false;
   int w=(int)ChartGetInteger(0,CHART_WIDTH_IN_PIXELS);
   int h=(int)ChartGetInteger(0,CHART_HEIGHT_IN_PIXELS,0);
   int dpi=(int)MathMax(96,TerminalInfoInteger(TERMINAL_SCREEN_DPI));
   SLayoutAbs l;
   DividirGraficoAbs(agora,dpi,w,h);
   if(!LayoutAbs(w,h,dpi,FontePainelAbs,diminuido,l))
     {
      if(painel_largura==0) return false;
      ObjectsDeleteAll(0,prefixo+"pl"); ObjectsDeleteAll(0,prefixo+"pb");
      ObjectDelete(0,prefixo+"pt");
      // O fundo sem área reserva a posição durante um redimensionamento.
      ObjectSetInteger(0,prefixo+"pf",OBJPROP_XSIZE,0);
      ObjectSetInteger(0,prefixo+"pf",OBJPROP_YSIZE,0);
      ObjectSetInteger(0,prefixo+"pf",OBJPROP_TIMEFRAMES,OBJ_NO_PERIODS);
      largura_anterior=-1; linhas_anteriores=0; botoes_anteriores=0;
      painel_largura=0; painel_altura=0; refazer_marcadores=true;
      return true;
     }
   abs_painel_diag=StringFormat("aba=%d página=%d mini=%d %dx%d",aba,pagina,(int)diminuido,w,h);
   if(aba<0 || aba>=ArraySize(abas_abs))
     { IndicePainel(__FUNCTION__,"aba",aba,5,ArraySize(abas_abs)); return false; }
   if(horizonte_visual< -1 || horizonte_visual>=AB_HORIZONTES)
     { IndicePainel(__FUNCTION__,"horizonte",horizonte_visual,AB_HORIZONTES,ArraySize(AbsHorizontes)); return false; }
   if(filtro_visual<0 || filtro_visual>=8)
     { IndicePainel(__FUNCTION__,"filtro",filtro_visual,8,8); return false; }
   bool medir=TextSetFont("Segoe UI",-FontePainelAbs*10);
   int largura=l.largura-30;
   string itens[AB_ITENS];
   int qtd=l.capacidade>0 ? LinhasPainel(itens) : 0;
   bool lista=(aba==2 || aba==3) && qtd>1;
   // Na lista virtual cada evento ocupa um número fixo de linhas, inclusive na tela estreita.
   int partes=1;
   if(lista && largura<MedirTextoAbs("#500000 BUY/SELL  5678.500  12:35:59.999  indeterminado (30s)",dpi,medir))
      partes=largura>=MedirTextoAbs("12:35:59.999  indeterminado 30s",dpi,medir) ? 2 : 4;
   if(aba==3) partes=3;
   if(!QuebrarAbs(itens,lista ? 1 : qtd,largura,dpi,medir)) return false;
   int total=trechos_n+(lista ? (qtd-1)*partes : 0);
   // Mudança de escala, filtro ou população pode retirar a página corrente.
   if(pagina>0 && (l.capacidade==0 || pagina>(MathMax(1,total)-1)/l.capacidade)) pagina=0;
   if(!PaginarAbs(l,total,pagina))
     {
      IndicePainel(__FUNCTION__,"página",pagina,l.paginas,l.capacidade);
      pagina=0;
      if(!PaginarAbs(l,total,0)) return false;
     }
   paginas_abs=l.paginas;
   int visiveis=l.visiveis,botoes=l.botoes;
   bool layout=l.largura!=largura_anterior || h!=altura_anterior || dpi!=painel_dpi ||
               visiveis!=linhas_anteriores || botoes!=botoes_anteriores;
   if(layout)
     {
      for(int i=visiveis;i<linhas_anteriores;i++) ObjectDelete(0,prefixo+"pl"+IntegerToString(i));
      for(int i=botoes;i<botoes_anteriores;i++) ObjectDelete(0,prefixo+"pb"+IntegerToString(i));
      painel_largura=l.largura; painel_altura=l.altura; painel_dpi=dpi;
      refazer_marcadores=true;
      GeometriaAbs(prefixo+"pf",OBJ_RECTANGLE_LABEL,6,5,painel_largura,painel_altura);
      ObjectSetInteger(0,prefixo+"pf",OBJPROP_TIMEFRAMES,OBJ_ALL_PERIODS);
      GeometriaAbs(prefixo+"pt",OBJ_LABEL,15,9,0,0);
      titulo_anterior="";
      for(int i=0;i<visiveis;i++)
        {
         GeometriaAbs(prefixo+"pl"+IntegerToString(i),OBJ_LABEL,15,10+l.passo*(i+1),0,0);
         textos_linhas[i]=""; tooltips_linhas[i]="";
        }
      for(int i=0;i<botoes;i++)
        {
         int x,y,bw; PosicaoAbs(l,i,x,y,bw);
         GeometriaAbs(prefixo+"pb"+IntegerToString(i),OBJ_BUTTON,x,y,bw-4,l.botao-3);
         textos_botoes[i]="";
        }
      largura_anterior=l.largura; altura_anterior=h; linhas_anteriores=visiveis; botoes_anteriores=botoes;
     }
   string titulo="WDO ABSORPTION SCORE 1.10  •  "+abas_abs[aba];
   if(MedirTextoAbs(titulo,dpi,medir)>largura) titulo="SCORE 1.10 • "+abas_abs[aba];
   if(MedirTextoAbs(titulo,dpi,medir)>largura) titulo=abas_abs[aba];
   if(diminuido) titulo="SCORE 1.10";
   bool mudou=layout;
   if(TextoPainelAbs(prefixo+"pt",titulo,titulo_anterior,info_abs)) mudou=true;
   string nomes[AB_BOTOES];
   nomes[0]=diminuido ? "Restaurar" : (botoes==2 ? "Relatório" : (confirma_ate>agora ? "Confirmar" : "Zerar"));
   nomes[1]=botoes==2 ? "Minimizar" : "Relatório";
   nomes[2]="Janela "+IntegerToString(parametros.janela)+"s";
   nomes[3]=l.direto ? "‹ Página" : "› "+abas_abs[(aba+1)%7];
   nomes[4]=StringFormat("%d/%d ›",pagina+1,l.paginas);
   nomes[5]="Minimizar";
   nomes[6]="Horiz. "+IntegerToString(horizonte_visual<0 ? parametros.observacao : AbsHorizontes[horizonte_visual])+"s";
   nomes[7]=NomeFiltroAbs();
   for(int i=0;i<7;i++) nomes[8+i]=abas_abs[i];
   nomes[15]=filtros07 ? "− Filtros" : "+ Filtros";
   nomes[16]="Score ≥ "+TextoScore(verScoreMinimoVisual);
   nomes[17]=verExibirMarcadores ? "Marcas ✓" : "Marcas –";
   nomes[18]=verExibirRegioes ? "Regiões ✓" : "Regiões –";
   nomes[19]=verSomenteReforcadas ? "Só reforço ✓" : "Só reforço –";
   nomes[20]=verMostrarIniciais ? "Iniciais ✓" : "Iniciais –";
   nomes[21]=verMostrarEncerradas ? "Fim ✓" : "Fim –";
   nomes[22]=verNumeroScore ? "Números ✓" : "Números –";
   nomes[23]=verDetalhesTooltip ? "Detalhes ✓" : "Detalhes –";
   if(botoes>=8 && aba==2) nomes[1]="Listar";
   if(botoes>=8 && aba==5) nomes[1]="Gerações";
   if(botoes>=8 && aba==3) nomes[1]="Listar";
   for(int i=0;i<botoes;i++)
     {
      if(aba_anterior!=aba && i>=8) textos_botoes[i]="";
      if(TextoPainelAbs(prefixo+"pb"+IntegerToString(i),nomes[i],textos_botoes[i],i==8+aba ? info_abs : texto_abs)) mudou=true;
     }
   aba_anterior=aba;
   for(int i=0;i<visiveis;i++)
     {
      int j=l.primeiro+i;
      color cor=i==0 ? info_abs : texto_abs;
      string completa,texto;
      if(j<trechos_n)
        { completa=originais_abs[item_abs[j]]; texto=trechos_abs[j]; }
      else
        {
         int k=j-trechos_n;
         if(aba==3)
           {
            int u=k/partes;
            if(u<0 || u>=qtd_zonas || lista_zonas[u]<0 || lista_zonas[u]>=camada.defesa.n) return false;
            SDefesa z=camada.defesa.zonas[lista_zonas[u]];
            completa=DicaDefesa(z); texto=LinhaDefesa(z,k%partes);
            if(k%partes==0) cor=!z.Aberta() || z.estado==DzSuspensa ? secundario_abs : (z.lado==Comprador ? compra_abs : venda_abs);
           }
         else
           {
         completa=LinhaEventoAbs(1+k/partes);
         texto=partes==1 ? completa : LinhaEventoAbs(1+k/partes,partes,k%partes);
           }
         if(StringLen(texto)>60 || MedirTextoAbs(texto,dpi,medir)>largura)
            texto=StringSubstr(texto,0,MathMin(59,MathMax(1,CorteAbs(texto,largura,dpi,medir)-2)))+"…";
        }
      string nome=prefixo+"pl"+IntegerToString(i);
      if(TextoPainelAbs(nome,texto=="" ? " " : texto,textos_linhas[i],cor)) mudou=true;
      if(!verDetalhesTooltip) completa="\n";
      if(tooltips_linhas[i]!=completa)
        { ObjectSetString(0,nome,OBJPROP_TOOLTIP,completa); tooltips_linhas[i]=completa; }
     }
   return mudou;
  }
void MedirRelatorio(string etapa,const MedicaoFluxo &medida)
  {
   PrintFormat("%s | n=%I64u média %.3f ms P50≤%.3f P95≤%.3f P99≤%.3f pico %.3f",
               etapa,medida.vezes,medida.Media()/1000,medida.TetoPercentil(50)/1000.0,
               medida.TetoPercentil(95)/1000.0,medida.TetoPercentil(99)/1000.0,medida.pico/1000.0);
  }
string PercentualAbs(long parte,long total) { return RazaoTextoAbs(RazaoFluxo(parte,total,100)); }
void RelatarCoorteAbs(string titulo,const SAbsEstatistica &r)
  {
   PrintFormat("%s | coorte %I64d (%I64d C/%I64d V) | avaliações %I64d elegíveis %I64d bloqueadas %I64d | relacionados %I64d",
               titulo,r.Total(),r.compradores,r.vendedores,r.avaliacoes,r.elegiveis,r.bloqueadas,r.relacionados);
   for(int i=0;i<AB_HORIZONTES;i++)
     {
      long contrario=r.estados[i][AbsRespostaContraria],continuacao=r.estados[i][AbsContinuacao];
      long sem=r.estados[i][AbsSemDesfecho],pendente=r.estados[i][AbsCandidato],ind=r.estados[i][AbsRespostaIndeterminada];
      long inval=r.estados[i][AbsInvalidado],interr=r.estados[i][AbsEncerrado];
      PrintFormat("  %ds | %I64d/%I64d Ctr/Cont, %I64d sem, %I64d pend, %I64d ind, %I64d inv, %I64d interr",
         AbsHorizontes[i],contrario,continuacao,sem,pendente,ind,inval,interr);
      PrintFormat("  %ds | Ctr/coorte %s%% (n=%I64d) | Ctr/direcionais %s%% (n=%I64d) | sem %s%% | ind/inv/interr %s%%",
         AbsHorizontes[i],PercentualAbs(contrario,r.Total()),r.Total(),PercentualAbs(contrario,contrario+continuacao),
         contrario+continuacao,PercentualAbs(sem,r.Total()),PercentualAbs(ind+inval+interr,r.Total()));
     }
   if(r.avaliacoes>0)
     {
      string texto="";
      for(int i=0;i<AB_MOTIVOS;i++) if(r.bloqueios[i]>0)
         texto+=(texto=="" ? "" : " | ")+NomeMotivoAbs(i)+" "+IntegerToString(r.bloqueios[i]);
      PrintFormat("  Bloqueios não exclusivos sobre %I64d avaliações | %s",r.avaliacoes,texto);
     }
  }
void RelatarEstatisticasAbs()
  {
   SAbsEstatistica r;
   if(detector_abs.Estatistica(CoorteInstancia,0,r)) RelatarCoorteAbs("Instância, janelas mistas",r);
   for(int i=0;i<AB_JANELAS_ATIVAS;i++)
      if(detector_abs.Estatistica(CoorteJanela,AbsJanelas[i],r) && r.avaliacoes>0)
         RelatarCoorteAbs("Formação "+IntegerToString(AbsJanelas[i])+"s",r);
   SAbsPerfis p;
   detector_abs.Perfis(p,parametros.janela);
   PrintFormat("Formação %ds, retidos %d | maduros %I64d incluídos e %d excluídos. Perfil e maturidade usam somente retidos.",
               parametros.janela,p.retidos,p.maduros.Total(),p.excluidos);
   RelatarCoorteAbs("Coorte madura com cobertura até os quatro prazos",p.maduros);
   for(int i=0;i<AB_PERFIS;i++)
     {
      int n=(int)p.perfis[i].Total();
      if(n==0) continue;
      RelatarCoorteAbs(NomePerfilAbs(i)+(n<20 ? " (amostra pequena)" : ""),p.perfis[i]);
     }
  }
string ParametrosAbs(const SAbsConfig &p)
  {
   return StringFormat("janela %ds VR %.2fx dom %.2f%% conc %.2f%% vol %.2f neg %d horários %d amp %d prog %d níveis %d class %.2f%% ref %d base %ds barreiras %d/%d",
                       p.janela,p.relativo,p.dominancia,p.concentracao,p.volume,p.negocios,p.timestamps,p.amplitude,
                       p.progresso,p.niveis,p.classificacao,p.amostras,p.observacao,p.contrario,p.rompimento);
  }
string DecorridoAbs(ulong de,ulong ate)
  { return de>0 && ate>=de ? IntegerToString((long)(ate-de))+" ms" : "N/D"; }
void RelatarHorizontesEvento(const SAbsEvento &e)
  {
   SAbsMetricas m=e.origem;
   SFlowTotals t=m.janela.totais;
   double maior_lado=m.agressor==Comprador ? t.maior_compra : t.maior_venda;
   double maior_regiao=m.agressor==Comprador ? m.faixa.maior_compra : m.faixa.maior_venda;
   Print("  Parâmetros originais | "+ParametrosAbs(e.configuracao)+" | complementares 5/10/15/30s");
   PrintFormat("  Formação qualidade %s | perfil %s | maior agressor %s/%s%% | maior agressor na faixa %s/%s%% | recepção→detecção %s | detecção→solicitação visual %s",
      NomeQualidadeAbs(e.qualidade_formacao),m.bloco ? "em bloco" : "sem bloco",NumAbs(maior_lado),
      RazaoTextoAbs(RazaoFluxo(maior_lado,m.volume_agressor,100)),NumAbs(maior_regiao),RazaoTextoAbs(m.maior_regiao_pct),
      DecorridoAbs(e.ultimo_recebido_ms,e.deteccao_ms),DecorridoAbs(e.deteccao_ms,e.visual_ms));
   if(e.relacao.anterior>0)
     {
      const string motivos[]={"N/D","filtros falharam","fora da faixa","mudança de contexto"};
      PrintFormat("  Episódio #%I64d | anterior #%I64d | %s | faixas %s | interseção %I64d ms, IDs %I64d–%I64d (%I64d potenciais) | rearme %s %s | bloqueios %s | novos negócios do lado na faixa %s",
         e.episodio_id,e.relacao.anterior,e.relacao.mesmo_lado ? "mesmo lado" : "lado oposto",
         e.relacao.faixas_sobrepostas ? "sobrepostas" : "separadas",e.relacao.tempo_ms,e.relacao.id_de,e.relacao.id_ate,
         e.relacao.ids_potenciais,((int)e.relacao.rearme>=0 && (int)e.relacao.rearme<ArraySize(motivos) ? motivos[(int)e.relacao.rearme] : "N/D"),HoraAbs(e.relacao.rearme_msc),
         FalhasAbs(e.relacao.filtros_rearme),e.relacao.novos_disponiveis ? IntegerToString(e.relacao.novos_regiao) : "N/D");
     }
   int qtd=e.primario==AB_HORIZONTES ? AB_SERIES_OBSERVACAO : AB_HORIZONTES;
   for(int h=0;h<qtd;h++)
     {
      SAbsHorizonte x=e.horizontes[h];
      PrintFormat("  %ds | %s | original %s | qualidade %s | primeiro toque %s preço %s grupo %I64d–%I64d | prazo %s | prova %s | fronteira fonte %s | disponível local %s (%s) | mesmo lote %s | revisão %s %s",
         x.segundos,EstadoHorizonte(x),x.resultado==AbsInativo ? "N/D" : NomeEstadoAbs(x.resultado),NomeQualidadeAbs(x.qualidade),
         HoraAbs(x.toque),x.tem_preco ? PrecoAbs(x.preco) : "N/D",x.primeiro_id,x.ultimo_id,HoraAbs(x.prazo),HoraAbs(x.fronteira),HoraAbs(x.fronteira_fonte),
         LocalAbs(x.disponibilizado_local),DecorridoAbs(e.deteccao_ms,x.disponibilizado_ms),x.mesmo_lote ? "sim" : "não",
         NomeEncerramentoAbs(x.motivo),LocalAbs(x.revisado_local));
      PrintFormat("     trajeto até %s | %s | negócios %I64d BUY %s SELL %s | contrária/favorável %I64d/%I64d t | amplitude %s t último %s | tCtr %s tCont %s | revisão trajeto %s %s",
         HoraAbs(x.metricas_ate),x.metricas_comprometidas ? "revisado/parcial" : (x.metricas_fechadas ? "coberto" : "em andamento"),
         x.negocios,NumAbs(x.compra),NumAbs(x.venda),x.exc_contraria,x.exc_favoravel,
         x.tem_periodo ? IntegerToString(x.maximo-x.minimo) : "N/D",x.tem_ultimo ? PrecoAbs(x.ultimo_preco) : "N/D",
         x.tempo_contrario>0 ? IntegerToString(x.tempo_contrario)+" ms" : "N/D",
         x.tempo_continuacao>0 ? IntegerToString(x.tempo_continuacao)+" ms" : "N/D",
         NomeEncerramentoAbs(x.motivo_metricas),LocalAbs(x.metricas_revisao_local));
     }
  }

void RelatarDetalheAbs(const SAbsEvento &ultimo)
  {
      Print(DetalhesEvento(ultimo));
      SAbsMetricas x=ultimo.origem;
      SFlowTotals t=x.janela.totais;
      PrintFormat("  %s geração %I64d segmento %I64d sessão %s | janela %ds (%s,%s] | estabilizado %s | IDs %I64d–%I64d | marcador local %s",
                  ultimo.simbolo,ultimo.geracao,x.janela.qualidade.segmento,HoraAbs(x.sessao.inicio),x.janela.segundos,
                  HoraAbs(x.janela.qualidade.de_exclusivo),HoraAbs(x.janela.qualidade.ate),HoraAbs(ultimo.estabilizada),
                  x.id_primeiro,x.id_ultimo,LocalAbs(ultimo.visual_local));
      PrintFormat("  BUY %s SELL %s total %s classificado %s sem lado %s | dominância %s%% classificação vol/neg %s/%s%% | VR BUY/SELL/freq %s/%s/%s",
                  NumAbs(t.compra),NumAbs(t.venda),NumAbs(t.Total()),NumAbs(t.Classificado()),NumAbs(t.SemClassificacao()),
                  RazaoTextoAbs(x.dominancia),RazaoTextoAbs(t.CoberturaVolume()),RazaoTextoAbs(t.CoberturaNegocios()),
                  RelTextoAbs(x.rel_buy),RelTextoAbs(x.rel_sell),RelTextoAbs(x.rel_freq));
      PrintFormat("  %d negócios / %d horários | média %s maior %s (%s%%) | picos BUY/SELL %s/%s | principal Delta %s volume %s participação %s%% negócios %d horários %d",
                  t.negocios,x.timestamps,RazaoTextoAbs(t.Media()),NumAbs(t.maior),RazaoTextoAbs(x.maior_pct),
                  PrecoAbs(x.pico_buy),PrecoAbs(x.pico_sell),NumAbs(x.nivel.Delta()),NumAbs(x.nivel.Total()),
                  RazaoTextoAbs(RazaoFluxo(x.nivel.Total(),t.Total(),100)),x.nivel.negocios,x.timestamps_principal);
      PrintFormat("  Faixa | %d nível(is) | vol. agressor %s | %d negócios (%d do lado) %d horários | duração %I64d ms | bloco %s",
                  (int)(x.superior-x.inferior+1),NumAbs(x.volume_regiao),x.negocios_regiao,x.negocios_lado_regiao,
                  x.timestamps_regiao,x.ultima_agressao-x.primeira_agressao,x.bloco ? "sim" : "não");
      PrintFormat("  Eficiência vol./tick %s / %s | líquido %s | excursão favorável [%I64d–%I64d] e contrária %s | desfecho %s em %s / %s | revisão %s %s / %s",
                  RazaoTextoAbs(x.por_tick),RazaoTextoAbs(x.por_progresso),x.tem_liquido ? IntegerToString(x.liquido) : "N/D",
                  x.exc_favoravel_min,x.exc_favoravel_max,x.tem_exc_contraria ? IntegerToString(x.exc_contraria) : "N/D",NomeEstadoAbs(ultimo.resposta),
                  HoraAbs(ultimo.desfecho_msc),LocalAbs(ultimo.desfecho_local),NomeEncerramentoAbs(ultimo.motivo),
                  HoraAbs(ultimo.qualidade_msc),LocalAbs(ultimo.qualidade_local));
   RelatarHorizontesEvento(ultimo);
  }
void RelatarDefesa(const SDefesa &z)
  {
   PrintFormat("Potencial defesa | %s | %s %s %s sessão %I64d G%I64d segmento %I64d | criada %I64d atualizada %I64d reforço %I64d fim %I64d | eventos #%I64d–#%I64d inicial %.4f média original %.4f | revisão %I64d local %s componente #%I64d",
      DicaDefesa(z),z.simbolo,z.fonte,z.instancia,z.sessao,z.geracao,z.segmento,z.criada,z.atualizada,z.reforco,z.fim,
      z.primeiro,z.ultimo,z.inicial,z.Media(),z.revisada,LocalAbs(z.revisao_local),z.afetado);
   PrintFormat("Transições #%I64d reforçada %s última suspensão %s retomada %s última publicação %s local %s",
      z.id,HoraAbs(z.reforcada_em,TIME_DATE|TIME_SECONDS),HoraAbs(z.suspensa_em,TIME_DATE|TIME_SECONDS),
      HoraAbs(z.retomada_em,TIME_DATE|TIME_SECONDS),HoraAbs(z.notificada,TIME_DATE|TIME_SECONDS),LocalAbs(z.transicao_local));
   if(z.toque>0) PrintFormat("Rompimento #%I64d | %I64d preço %s negócio %I64d limite %s distância %I64d ticks anterior %s publicação %I64d",
      z.id,z.toque,PrecoAbs(z.preco),z.negocio,PrecoAbs(z.limite),z.distancia,NomeDefesa(z.anterior),z.notificada);
  }
void RelatarScore(const SScore &s,const SAbsEvento &e)
  {
   PrintFormat("Score %s | %s | %s | formação %I64d estabilizada %I64d publicação %I64d G%I64d | revisões %d",
       s.versao,DescreverScore(s),PerfilScore(e),s.formacao,s.estabilizada,s.publicacao,s.geracao,s.revisoes);
   for(int i=MathMax(0,s.revisoes-4);i<s.revisoes;i++)
     {
      SRevisaoScore r=s.historico[i%4];
      PrintFormat("Revisão %d %s mercado %s local %s",i+1,r.motivo,HoraAbs(r.evidencia_msc),LocalAbs(r.local));
     }
  }
void Relatorio07(const SAbsDados &d,const ContinuidadeFluxo &c)
  {
   PrintFormat("Instância %s gráfico %I64d início local %s contexto %I64d desde %s | captura própria independente | contadores do contexto preservados entre gerações | tempos de ciclo por instância",
      prefixo,ChartID(),LocalAbs(inicio07),contexto07,LocalAbs(inicio_contexto));
   PrintFormat("Cursor evidências %I64d de %I64d lidas %I64d N/D %I64d último intervalo de IDs %s | cursor negócios %I64d atraso regional %I64d falhas %I64d | última mudança %s",
      d.evidencia_id,origem_abs.UltimoIdInclusao(),d.tardias+d.evidencias_pre,d.evidencias_indisponiveis,
      d.perda_evidencia_de>0 ? StringFormat("%I64d–%I64d",d.perda_evidencia_de,d.perda_evidencia_ate) : "N/D",
      d.id,camada.atraso,camada.falhas,mudanca07);
   LacunaFluxo lac;
   if(origem_abs.LacunaDoSegmento(c.segmento,lac) && lac.motivo!="")
      PrintFormat("Última lacuna %s | %I64d–%I64d | detectada %s",lac.motivo,lac.de,lac.ate,LocalAbs(lac.detectada_local));
   else Print("Última lacuna N/D");
   Print("Último avanço da fronteira | ",ultimo_avanco07==0 ? "N/D" : IntegerToString((GetTickCount64()-ultimo_avanco07)/1000)+" s locais");
   PrintFormat("Potencial defesa experimental | distância %d largura %d ticks | sem reforço %ds idade %ds | mínimo %d rompimento %d ticks criação ≥%.2f capacidade %d",
      op07.distancia,op07.largura,op07.sem_reforco,op07.idade,op07.minimo,op07.rompimento,op07.score,op07.capacidade);
   int q[8]={},compras=0,conflito=0,episodios=0,rel=0,invalidas=0;
   long soma=0,maxima=0;
   int n=camada.defesa.n;
   for(int i=0;i<n;i++)
     {
      SDefesa z=camada.defesa.zonas[i]; q[z.estado]++;
      if(z.lado==Comprador) compras++;
      if(z.conflito) conflito++;
      if(z.qualidade==ScoreInvalidado) invalidas++;
      episodios+=z.independentes; rel+=z.relacionados;
      long idade=z.Idade(camada.defesa.fronteira);
      soma+=idade; maxima=MathMax(idade,maxima);
     }
   PrintFormat("Regiões acumuladas criadas %I64d reforçadas %I64d recusas %I64d removidas %I64d | retidas %d C/V %d/%d ativas %d iniciais %d reforçadas %d suspensas %d conflito %d",
      camada.defesa.criadas,camada.defesa.reforcadas,camada.defesa.recusas,camada.defesa.removidas,n,compras,n-compras,q[1]+q[2],q[1],q[2],q[3],conflito);
   PrintFormat("Retidas rompidas %d qualidade %d expiradas %d transição %d | qualidade invalidada inclusive posteriores %d | episódios %d relacionados %d | média episódios %s duração média %s s máxima %.3f s",
      q[4],q[5],q[6],q[7],invalidas,episodios,rel,n>0 ? NumAbs((double)episodios/n) : "N/D",n>0 ? NumAbs(soma/(1000.0*n)) : "N/D",maxima/1000.0);
   ulong inicio=GetMicrosecondCount();
   camada.estatistica.Gerar(detector_abs,camada.scores);
   camada.estatisticas.Somar(GetMicrosecondCount()-inicio);
   MedirRelatorio("Score",camada.calculo); MedirRelatorio("Associação",camada.defesa.associacao);
   MedirRelatorio("Atualização regional",camada.defesa.atualizacao); MedirRelatorio("Invalidação",camada.defesa.invalidacao);
   MedirRelatorio("Estatísticas Score",camada.estatisticas); MedirRelatorio("Renderização regional",tempo_regioes);
   PrintFormat("Estimativa combinada %.2f MiB | sem heap de textos, gráficos e caches internos",
      (origem_abs.BytesBuffers()+detector_abs.Bytes()+camada.Bytes()+(long)nbar*31*sizeof(double))/1048576.0);
   PrintFormat("Camada adicional estimada %I64d B, sem strings externas ou objetos do terminal | pico faixas %d | ciclos >50 ms %I64d >500 ms %I64d | sem inferência operacional",
      camada.Bytes(),pico_objetos,picos50,picos500);
  }

void RelatorioAbs()
  {
   SAbsDados d;
   SAbsMetricas m;
   SAbsPerformance p;
   detector_abs.Dados(d); detector_abs.Metricas(m); detector_abs.Performance(p);
   ContinuidadeFluxo c;
   origem_abs.Continuidade(c);
   long provisorios;
   double volume_provisorio;
   origem_abs.TotaisProvisorios(provisorios,volume_provisorio);
   SSessaoCvd sessao;
   detector_abs.Sessao(c.estabilizado_ate,sessao);
   PrintFormat("WDO ABSORPTION SCORE 1.10 | %s | %s | %s | build %d | %s %s",
               AccountInfoString(ACCOUNT_COMPANY),AccountInfoString(ACCOUNT_SERVER),
               EnumToString((ENUM_ACCOUNT_TRADE_MODE)AccountInfoInteger(ACCOUNT_TRADE_MODE)),
               (int)TerminalInfoInteger(TERMINAL_BUILD),_Symbol,EnumToString(_Period));
   PrintFormat("Contrato | tick %s ponto %s dígitos %d lote mínimo %s passo %s tamanho %s vencimento %s",
               NumAbs(contrato_abs.grade,digitos),NumAbs(contrato_abs.ponto,digitos),digitos,NumAbs(contrato_abs.minimo,4),
               NumAbs(contrato_abs.passo,4),NumAbs(contrato_abs.contrato),LocalAbs(contrato_abs.vencimento));
   PrintFormat("Captura %d ms | estabilização %d ms | buffer %d | lidos %I64d válidos %I64d ID %I64d perdas %I64d fila %I64d provisórios %I64d (%s)",
               IntervaloCapturaMs,(int)Estabilizacao,AB_CAPTURA,d.negocios,d.validos,d.id,d.perdidos,d.pendentes,
               provisorios,NumAbs(volume_provisorio));
   PrintFormat("Continuidade %s | segmento %I64d | origem %s | primeiro observado %s | confirmado %s | estabilizado %s | janela até %s",
               EnumToString(c.estado),d.segmento,HoraAbs(c.inicio_msc),HoraAbs(d.primeiro_negocio),
               HoraAbs(c.confirmado_ate),HoraAbs(c.estabilizado_ate),HoraAbs(d.fronteira));
   PrintFormat("Grade do terminal | intervalo %s–%s | sessão inferida pela grade %s–%s | estado %s",
               HoraAbs(sessao.de,TIME_DATE|TIME_SECONDS),HoraAbs(sessao.ate,TIME_DATE|TIME_SECONDS),
               HoraAbs(sessao.inicio,TIME_DATE|TIME_SECONDS),HoraAbs(sessao.fim,TIME_DATE|TIME_SECONDS),
               NomeAgregacao(m.janela.qualidade.temporal));
   PrintFormat("Parâmetros experimentais | janela %ds relativo ≥%.2fx dominância ≥%.2f%% concentração ≥%.2f%% volume ≥%.2f negócios ≥%d horários ≥%d",
               parametros.janela,parametros.relativo,parametros.dominancia,parametros.concentracao,parametros.volume,
               parametros.negocios,parametros.timestamps);
   PrintFormat("Amplitude ≤%d progresso ≤%d ticks | faixa ≤%d níveis | classificação ≥%.2f%% | mediana anterior %d/%d (máx. %d) = %s",
               parametros.amplitude,parametros.progresso,parametros.niveis,parametros.classificacao,m.referencia.amostras,
               parametros.amostras,AB_REFERENCIAS,m.referencia.pronta ? NumAbs(m.referencia.mediana) : "N/D");
   PrintFormat("Observação %ds | contrário ≥%d t | continuação ≥%d t | retenção %d | visual %d ms | geração %I64d corte %s",
               parametros.observacao,parametros.contrario,parametros.rompimento,parametros.eventos,AtualizacaoVisualMs,d.geracao,d.aguarda_corte ? "aguardando mercado" : HoraAbs(d.corte));
   PrintFormat("Qualidade | ciclos %I64d janelas distintas %I64d elegíveis %I64d bloqueadas %I64d | pré %I64d tardias %I64d sem evento retido %I64d N/D %I64d (IDs %I64d–%I64d)",
               d.ciclos,d.avaliacoes,d.elegiveis,d.bloqueadas,d.evidencias_pre,d.tardias,d.tardias_sem_evento,
               d.evidencias_indisponiveis,d.perda_evidencia_de,d.perda_evidencia_ate);
   string motivos="";
   for(int i=0;i<AB_MOTIVOS;i++) if(d.bloqueios[i]>0)
      motivos+=(motivos=="" ? "" : " | ")+NomeMotivoAbs(i)+" "+IntegerToString(d.bloqueios[i]);
   PrintFormat("Bloqueios com sobreposição | denominador %I64d | %s",d.avaliacoes,motivos);
   PrintFormat("Transições primárias C/V %I64d/%I64d | em acompanhamento %d | resposta %I64d continuação %I64d indeterminada %I64d sem desfecho %I64d invalidado %I64d encerrado %I64d",
               d.candidatos_buy,d.candidatos_sell,d.ativos,d.respostas,d.continuacoes,d.indeterminadas,d.sem_desfecho,d.invalidados,d.encerrados);
   PrintFormat("Deduplicação | ativo %I64d | rearme %I64d | retidos %d descartes %I64d saturações %I64d descartes normais do anel auxiliar %I64d",
               d.bloqueios[AbAtivo],d.bloqueios[AbRearme],d.retidos,d.removidos,d.saturacoes,d.limite_aux);
   for(int i=0;i<FA_JANELAS;i++)
     {
      SWindowFlow janela;
      if(detector_abs.Janela(i,janela))
         PrintFormat("Janela %ds | %s | negócios %d | volume %s | Delta %s",
                     janela.segundos,NomeAgregacao(janela.qualidade.temporal),janela.totais.negocios,
                     janela.qualidade.ate>0 ? NumAbs(janela.totais.Total()) : "N/D",RazaoTextoAbs(janela.DeltaObservado()));
     }
   Relatorio07(d,c);
   RelatarEstatisticasAbs();
   MedirRelatorio("Captura",tempo_captura); MedirRelatorio("Leitura",p.leitura);
   MedirRelatorio("Agregação",p.agregacao); MedirRelatorio("Avaliação",p.avaliacao);
   MedirRelatorio("Observação por horizonte",p.eventos); MedirRelatorio("Evidências",p.evidencias);
   MedirRelatorio("Estatísticas",p.estatisticas); MedirRelatorio("Episódios",p.episodios);
   MedirRelatorio("Buffers",tempo_buffers); MedirRelatorio("Objetos/painel",tempo_visual);
   MedirRelatorio("Painel",tempo_painel); MedirRelatorio("Marcadores",tempo_marcadores);
   MedirRelatorio("Solicitação de redesenho",tempo_redesenho); MedirRelatorio("Ciclo completo",tempo_ciclo);
   PrintFormat("Memória estimada | captura %I64d B detector_abs/agregação %I64d B buffers %I64d B",
               origem_abs.BytesBuffers(),detector_abs.Bytes(),(long)nbar*31*sizeof(double));
  }

void PedirRetidosAbs()
  {
   fila_n=0;
   if(!OrdenarEventosAbs()) return;
   int n=ArraySize(eventos_ordenados);
   if(n>0 && ArrayCopy(fila_relatorio,eventos_ordenados,0,0,n)!=n)
     { IndicePainel(__FUNCTION__,"fila",n-1,n,ArraySize(fila_relatorio)); return; }
   fila_n=n;
   relatorio_lido=0; relatorio_ausentes=0;
   PrintFormat("Eventos retidos | %d IDs solicitados | emissão em lotes",fila_n);
  }
void PedirGeracoesAbs()
  {
   SAbsDados d;
   detector_abs.Dados(d);
   proxima_geracao_relatorio=d.geracao;
   proximo_contexto_relatorio=detector_abs.UltimoContexto();
   PrintFormat("Gerações e coortes de sessão/segmento | %s | descartadas %I64d gerações e %I64d coortes de sessão/segmento",
               _Symbol,d.geracoes_descartadas,d.contextos_descartados);
  }
void ProgredirRelatoriosAbs()
  {
   camada.estatistica.Emitir();
   if(emitir_zonas>0)
     {
      int i=--emitir_zonas;
      if(i<camada.defesa.n && camada.defesa.zonas[i].id==fila_zonas[i]) RelatarDefesa(camada.defesa.zonas[i]);
      else Print("Região removida após pedido #",fila_zonas[i]);
     }
   int total=fila_n;
   if(relatorio_lido<total)
     {
      long chave=fila_relatorio[total-1-relatorio_lido++];
      SAbsEvento e;
      if(detector_abs.Evento((int)(chave%512),e) && e.id==chave/512) { RelatarDetalheAbs(e); RelatarScore(camada.scores[(int)(chave%512)],e); }
      else relatorio_ausentes++;
      if(relatorio_lido==total)
        {
         PrintFormat("Eventos retidos | %d emitidos | %d saíram da retenção após o pedido",
                      total-relatorio_ausentes,relatorio_ausentes);
         fila_n=0;
        }
     }
   if(proxima_geracao_relatorio>0)
     {
      SAbsGeracao r;
      if(!detector_abs.Geracao(proxima_geracao_relatorio--,r)) proxima_geracao_relatorio=0;
      else
        {
         PrintFormat("Geração %I64d | %s | corte %s até %s | local %s até %s | %s",
                      r.id,r.motivo==AbNenhum ? "Inicialização" : NomeEncerramentoAbs(r.motivo),
                      HoraAbs(r.inicio),HoraAbs(r.fim),LocalAbs(r.inicio_local),LocalAbs(r.fim_local),ParametrosAbs(r.parametros));
         RelatarCoorteAbs("Geração "+IntegerToString(r.id),r.estatistica);
        }
     }
   else if(proximo_contexto_relatorio>0)
     {
      SAbsContexto r;
      if(!detector_abs.Contexto(proximo_contexto_relatorio--,r)) proximo_contexto_relatorio=0;
      else RelatarCoorteAbs(StringFormat("%s | geração %I64d segmento %I64d sessão %s formação %ds",
                                          _Symbol,r.geracao,r.segmento,HoraAbs(r.sessao),r.janela),r.estatistica);
     }
  }

string servidor,empresa;
long conta;
ulong checar_contexto;
ConfigFluxo config_captura;

bool MontarContexto(const PropriedadesFluxo &p)
  {
   if(!origem_abs.Configurar(config_captura,p) || !detector_abs.Configurar(parametros,p))
     { contrato_abs.nome=""; return false; }
   contrato_abs=p;
   servidor=AccountInfoString(ACCOUNT_SERVER); empresa=AccountInfoString(ACCOUNT_COMPANY); conta=AccountInfoInteger(ACCOUNT_LOGIN);
   ultimo_avanco07=0; ultimo_estavel07=0;
   contexto07++; inicio_contexto=TimeLocal(); lista_versao=-1; emitir_zonas=0;
   if(!camada.Configurar(op07,p.nome,empresa+"/"+servidor,prefixo+IntegerToString(contexto07),parametros.eventos))
     { contrato_abs.nome=""; return false; }
   if(prefixo!="") ObjectsDeleteAll(0,prefixo+"dz");
   desenhadas=0;
   detector_abs.AlinharFonte(origem_abs);
   detector_abs.CalendarioTerminal();
   digitos=(int)SymbolInfoInteger(_Symbol,SYMBOL_DIGITS);
   if(prefixo!="") ObjectsDeleteAll(0,prefixo+"ev");
   ZeroMemory(ids_marcadores); ZeroMemory(provas); ZeroMemory(barras_publicadas);
   publicadas_n=0; provas_n=0; provas_de=0; frente_contigua=0; de_contiguo=0;
   revisao_publicada=-1; revisao_marcadores=-1; revisao_lista=-1; refazer_marcadores=true;
   fila_n=0; relatorio_lido=0; selecionados_n=0; revisao_selecao=-1; confirma_ate=0; proxima_geracao_relatorio=0; proximo_contexto_relatorio=0;
   LimparBuffers();
   return true;
  }
bool AtualizarContexto()
  {
   PropriedadesFluxo p;
   p.Consultar(_Symbol);
   if(!Positivo(p.grade)) return false;
   if(p.nome==contrato_abs.nome && p.grade==contrato_abs.grade && p.contrato==contrato_abs.contrato && p.vencimento==contrato_abs.vencimento &&
      servidor==AccountInfoString(ACCOUNT_SERVER) && empresa==AccountInfoString(ACCOUNT_COMPANY) &&
      conta==AccountInfoInteger(ACCOUNT_LOGIN))
      return true;
   camada.defesa.Encerrar(camada.defesa.fronteira,"Troca de contexto");
   PrintFormat("Score %s | encerramento de contexto %I64d por mudança de contrato ou fonte",prefixo,contexto07);
   mudanca07="Novo contrato ou fonte";
   return MontarContexto(p);
  }

void CicloAbs()
  {
   if(!indicador_abs_pronto) return;
   ulong agora=GetTickCount64();
   if(coletou && agora-ultima_captura<(ulong)IntervaloCapturaMs) return;
   coletou=true; ultima_captura=agora;
   ulong inicio=GetMicrosecondCount();
   bool online=(bool)TerminalInfoInteger(TERMINAL_CONNECTED);
   bool sincronizado=online && SymbolIsSynchronized(_Symbol);
   if(sincronizado && agora>=checar_contexto)
     {
      checar_contexto=agora+1000;
      if(!AtualizarContexto()) return;
     }
   if(contrato_abs.nome=="") return;
   MqlTick cotacao;
   long alvo=sincronizado && SymbolInfoTick(_Symbol,cotacao) ? cotacao.time_msc : 0;
   ulong antes=GetMicrosecondCount();
   origem_abs.Atualizar(alvo,online,sincronizado,false,agora);
   tempo_captura.Somar(GetMicrosecondCount()-antes);
   detector_abs.Processar(origem_abs,alvo,TimeLocal(),agora);
   camada.Processar(origem_abs,detector_abs,alvo);
   ContinuidadeFluxo prova07; origem_abs.Continuidade(prova07);
   if(prova07.estabilizado_ate!=ultimo_estavel07)
     { ultimo_estavel07=prova07.estabilizado_ate; ultimo_avanco07=ultimo_estavel07>0 ? agora : 0; }
   CoberturaBuffers();
   PublicarBuffers(); PublicarScore();
   if(confirma_ate>0 && agora>=confirma_ate) { confirma_ate=0; ultima_visual=0; }
   if(agora-ultima_visual>=(ulong)AtualizacaoVisualMs && (verExibirMarcadores || ExibirPainel || verExibirRegioes))
     {
      ultima_visual=agora;
      antes=GetMicrosecondCount();
      bool mudou=Painel(agora);
      ulong inicio_marcadores=GetMicrosecondCount();
      tempo_painel.Somar(inicio_marcadores-antes);
      if(Marcadores()) mudou=true;
      tempo_marcadores.Somar(GetMicrosecondCount()-inicio_marcadores);
      ulong desenho=GetMicrosecondCount();
      if(DesenharDefesas()) mudou=true;
      tempo_regioes.Somar(GetMicrosecondCount()-desenho);
      tempo_visual.Somar(GetMicrosecondCount()-antes);
      if(mudou)
        {
         antes=GetMicrosecondCount();
         ChartRedraw(0);
         tempo_redesenho.Somar(GetMicrosecondCount()-antes);
        }
     }
   ProgredirRelatoriosAbs();
   ulong duracao=GetMicrosecondCount()-inicio;
   tempo_ciclo.Somar(duracao);
   if(duracao>50000)
     {
      picos50++; bool grave=duracao>500000;
      if(grave) picos500++;
      if(agora>=(grave ? aviso500 : aviso50))
        {
         SAbsDados d; detector_abs.Dados(d);
         PrintFormat("Pico %s %.3f ms %s G%I64d seg %I64d ID %I64d fila %I64d regiões %d tela %d",prefixo,duracao/1000.0,_Symbol,d.geracao,d.segmento,d.id,d.pendentes,camada.defesa.ativas,aba);
         if(grave) aviso500=agora+30000; else aviso50=agora+30000;
        }
     }
  }

#ifndef SCORE_TESTE
int OnInit()
  {
   inicio07=TimeLocal(); DefinirVisual07();
   prefixo=StringFormat("WDO.ABS.110.%I64u.%I64u.",GetTickCount64(),GetMicrosecondCount());
   if(ObjectFind(0,prefixo+"pf")>=0 || ObjectFind(0,prefixo+"ev0")>=0 || ObjectFind(0,prefixo+"dz0")>=0)
      prefixo=StringFormat("WDO.ABS.110.%I64u.%I64u.",GetTickCount64(),GetMicrosecondCount());
   op07.distancia=DistanciaTicks; op07.largura=LarguraTicks; op07.sem_reforco=SemReforcoSeg; op07.idade=IdadeMaximaSeg;
   op07.minimo=EpisodiosMinimos; op07.rompimento=RompimentoTicks; op07.capacidade=RetencaoRegioes; op07.score=ScoreCriacao;
   if(!op07.Valida() || ClasseScore(verScoreMinimoVisual)<0 || verLimiteRegioesVisuais<1 || verLimiteRegioesVisuais>500 ||
      LimiteFaixasGraficas<1 || LimiteFaixasGraficas>500) return INIT_PARAMETERS_INCORRECT;
   parametros.janela=(int)JanelaInicial;
   parametros.relativo=VolumeRelativoMinimo; parametros.dominancia=DominanciaMinimaPct; parametros.concentracao=ConcentracaoMinimaPct;
   parametros.volume=VolumeAgressorMinimo; parametros.negocios=QuantidadeMinimaNegocios; parametros.timestamps=TimestampsMinimosRegiao;
   parametros.amplitude=AmplitudeMaximaTicks; parametros.progresso=ProgressoMaximoTicks; parametros.niveis=NiveisMaximosRegiao;
   parametros.classificacao=ClassificacaoMinimaPct; parametros.amostras=AmostrasMinimasReferencia;
   parametros.observacao=ObservacaoPosteriorSeg; parametros.contrario=MovimentoContrarioTicks;
   parametros.rompimento=RompimentoRegiaoTicks; parametros.eventos=LimiteEventosRetidos;
   config_captura.inicial=2048; config_captura.maximo=32768; config_captura.sobreposicao_ms=2000;
   config_captura.bloco_ms=30000; config_captura.buffer=AB_CAPTURA; config_captura.orcamento_ms=10;
   config_captura.minutos=0; config_captura.estabilizacao_ms=(int)Estabilizacao;
   if(!parametros.Valida() || !config_captura.Valida() || Estabilizacao==Estabilizar0 ||
      IntervaloCapturaMs<10 || IntervaloCapturaMs>1000 || AtualizacaoVisualMs<100 || AtualizacaoVisualMs>10000 ||
      FontePainelAbs<9 || FontePainelAbs>12)
     {
      PrintFormat("WDO Absorption | configuração inválida. Captura %d ms, estabilização %d, janela %d, retenção %d, visual %d ms, fonte %d. Confira os grupos de entrada ao usar iCustom.",
                  IntervaloCapturaMs,(int)Estabilizacao,parametros.janela,parametros.eventos,AtualizacaoVisualMs,FontePainelAbs);
      return INIT_PARAMETERS_INCORRECT;
     }
   PropriedadesFluxo p;
   p.Consultar(_Symbol);
   if(!Positivo(p.grade)) { Print("WDO Absorption | tick size indisponível em ",_Symbol); return INIT_FAILED; }
   if(!LigarBuffers() || !MontarContexto(p))
     {
      Print("WDO Absorption | falha na configuração do contrato, dos buffers ou da memória.");
      return INIT_FAILED;
     }
   IndicatorSetString(INDICATOR_SHORTNAME,"WDO ABSORPTION SCORE 1.10 ("+_Symbol+")");
   IndicatorSetInteger(INDICATOR_DIGITS,digitos);
   if(!EventSetMillisecondTimer(IntervaloCapturaMs))
      Print("WDO Absorption | timer indisponível. Coleta disparada por OnCalculate.");
   indicador_abs_pronto=true;
   return INIT_SUCCEEDED;
  }
void OnDeinit(const int motivo)
  {
   indicador_abs_pronto=false;
   EventKillTimer();
   camada.defesa.Encerrar(camada.defesa.fronteira,"Desinicialização");
   PrintFormat("Score %s | fim local %s código %d contexto %I64d",prefixo,LocalAbs(TimeLocal()),motivo,contexto07);
   if(prefixo!="" && (ExibirPainel || verExibirMarcadores || verExibirRegioes))
     {
      ObjectsDeleteAll(0,prefixo);
      ChartRedraw(0);
     }
  }
void OnTimer() { CicloAbs(); }

int OnCalculate(const int rates_total,const int prev_calculated,const datetime &time[],
                const double &open[],const double &high[],const double &low[],const double &close[],
                const long &tick_volume[],const long &volume[],const int &spread[])
  {
   if(rates_total<=0 || !BuffersProntos(rates_total)) { nbar=0; return 0; }
   if(ArraySize(time)<rates_total)
     { IndicePainel(__FUNCTION__,"time",rates_total-1,rates_total,ArraySize(time)); nbar=0; return 0; }
   datetime nova=time[ArrayGetAsSeries(time) ? 0 : rates_total-1];
   if(prev_calculated<=0 || prev_calculated>rates_total || nbar==0)
     {
      LimparBuffers();
      publicadas_n=0; provas_n=0; provas_de=0; de_contiguo=0; frente_contigua=0;
      revisao_publicada=-1;
     }
   else
     {
      for(int i=prev_calculated;i<rates_total;i++) { LimparBarra(i); LimparAdicionais(i); }
      if(nova!=abertura_atual)
        {
         refazer_marcadores=true;
         LimparBarra(rates_total-1); LimparAdicionais(rates_total-1); refazer07=true;
         revisao_publicada=-1;
         // Mantém a projeção limitada também quando o total de barras do gráfico não aumenta.
         if(rates_total>AB_BARRAS) { LimparBarra(rates_total-1-AB_BARRAS); LimparAdicionais(rates_total-1-AB_BARRAS); }
        }
     }
   nbar=rates_total; abertura_atual=nova;
   CicloAbs();
   PublicarBuffers(); PublicarScore();
   return rates_total;
  }

#endif
void OnChartEvent(const int id,const long &lparam,const double &dparam,const string &sparam)
  {
   if(!indicador_abs_pronto || !ExibirPainel || prefixo=="") return;
   ulong agora=GetTickCount64();
   if(id==CHARTEVENT_CHART_CHANGE) { checar_paineis=0; ultima_visual=0; refazer_marcadores=true; return; }
   string raiz=prefixo+"pb";
   if(id!=CHARTEVENT_OBJECT_CLICK || StringFind(sparam,raiz)!=0) return;
   int botao=(int)StringToInteger(StringSubstr(sparam,StringLen(raiz)));
   if(botao<0 || botao>=botoes_anteriores || sparam!=raiz+IntegerToString(botao))
     { IndicePainel(__FUNCTION__,"botão",botao,botoes_anteriores,AB_BOTOES); return; }
   ObjectSetInteger(0,sparam,OBJPROP_STATE,false);
   bool confirmar=botao==0 && botoes_anteriores>=8 && !diminuido && confirma_ate>agora;
   if(botao!=0 || botoes_anteriores<8) confirma_ate=0;
   if(diminuido && (botao==0 || botoes_anteriores==2))
     { diminuido=false; pagina=0; }
   else if(botoes_anteriores==2)
     {
      if(botao==0) RelatorioAbs(); else diminuido=true;
     }
   else if(botao==0)
     {
      if(confirmar)
        {
         MqlTick tick;
         long corte=SymbolIsSynchronized(_Symbol) && SymbolInfoTick(_Symbol,tick) ? tick.time_msc : 0;
         detector_abs.Reset(corte,TimeLocal(),agora); mudanca07="RESET "+LocalAbs(TimeLocal()); camada.defesa.Encerrar(corte,"RESET"); confirma_ate=0;
        }
      else confirma_ate=agora+4000;
     }
   else if(botao==1)
     {
      if(aba==2) PedirRetidosAbs();
      else if(aba==5) PedirGeracoesAbs();
      else if(aba==3)
        {
         emitir_zonas=camada.defesa.n;
         for(int i=0;i<emitir_zonas;i++) fila_zonas[i]=camada.defesa.zonas[i].id;
        }
      else RelatorioAbs();
     }
   else if(botao==2)
     {
      int atual=parametros.IndiceJanela();
      if(atual<=0 || atual>ArraySize(AbsJanelas))
        { IndicePainel(__FUNCTION__,"janela",atual-1,AB_JANELAS_ATIVAS,ArraySize(AbsJanelas)); return; }
      int proximo=atual%AB_JANELAS_ATIVAS;
      MqlTick tick;
      long corte=SymbolIsSynchronized(_Symbol) && SymbolInfoTick(_Symbol,tick) ? tick.time_msc : 0;
      if(detector_abs.AlterarJanela(AbsJanelas[proximo],corte,TimeLocal(),agora))
        { detector_abs.Configuracao(parametros); mudanca07="Janela "+LocalAbs(TimeLocal()); camada.defesa.Encerrar(corte,"Janela"); pagina=0; }
     }
   else if(botao==3 && botoes_anteriores>=16) pagina=(pagina+paginas_abs-1)%paginas_abs;
   else if(botao==3) { aba=(aba+1)%7; pagina=0; }
   else if(botao==4) pagina=(pagina+1)%paginas_abs;
   else if(botao==5) { diminuido=true; pagina=0; }
   else if(botao==6)
     {
      horizonte_visual=horizonte_visual<0 ? (parametros.observacao==5 ? 1 : 0) :
                       (horizonte_visual+1==AB_HORIZONTES ? -1 : horizonte_visual+1);
      pagina=0;
      refazer_marcadores=true;
     }
   else if(botao==7) { filtro_visual=(filtro_visual+1)%8; pagina=0; refazer_marcadores=true; }
   else if(botao<15) { aba=botao-8; pagina=0; }
   else if(botao==15) filtros07=!filtros07;
   else
     {
      if(botao==16) verScoreMinimoVisual=verScoreMinimoVisual>=100 ? 0 : MathMin(100.0,20*(MathFloor(verScoreMinimoVisual/20)+1));
      if(botao==17) verExibirMarcadores=!verExibirMarcadores;
      if(botao==18) verExibirRegioes=!verExibirRegioes;
      if(botao==19) verSomenteReforcadas=!verSomenteReforcadas;
      if(botao==20) verMostrarIniciais=!verMostrarIniciais;
      if(botao==21) verMostrarEncerradas=!verMostrarEncerradas;
      if(botao==22) verNumeroScore=!verNumeroScore;
      if(botao==23) verDetalhesTooltip=!verDetalhesTooltip;
      if(!verExibirRegioes) { ObjectsDeleteAll(0,prefixo+"dz"); desenhadas=0; }
      if(!verExibirMarcadores) { ObjectsDeleteAll(0,prefixo+"ev"); ZeroMemory(ids_marcadores); }
      revisao_visual07++; lista_versao=-1; revisao_selecao=-1;
      pagina=0; refazer_marcadores=true;
     }
   ultima_visual=0;
  }

