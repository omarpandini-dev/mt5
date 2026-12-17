#property version "1.081"
#property description "Delta e CVD de negócios estabilizados para WDO e DOL."
#property indicator_separate_window
#property indicator_buffers 27
#property indicator_plots 26
#property indicator_label1 "Delta"
#property indicator_type1 DRAW_NONE
#property indicator_label2 "Delta %"
#property indicator_type2 DRAW_NONE
#property indicator_label3 "Volume comprador"
#property indicator_type3 DRAW_NONE
#property indicator_label4 "Volume vendedor"
#property indicator_type4 DRAW_NONE
#property indicator_label5 "Volume sem classificação"
#property indicator_type5 DRAW_NONE
#property indicator_label6 "Volume total"
#property indicator_type6 DRAW_NONE
#property indicator_label7 "CVD sessão observado"
#property indicator_type7 DRAW_NONE
#property indicator_label8 "CVD segmento observado"
#property indicator_type8 DRAW_NONE
#property indicator_label9 "CVD RESET observado"
#property indicator_type9 DRAW_NONE
#property indicator_label10 "Segmento"
#property indicator_type10 DRAW_NONE
#property indicator_label11 "Cobertura"
#property indicator_type11 DRAW_NONE
#property indicator_label12 "Classificação"
#property indicator_type12 DRAW_NONE
#property indicator_label13 "Estado do candle"
#property indicator_type13 DRAW_NONE
#property indicator_label14 "Interrupção"
#property indicator_type14 DRAW_NONE
#property indicator_label15 "CVD sessão parcial"
#property indicator_type15 DRAW_NONE
#property indicator_label16 "CVD segmento parcial"
#property indicator_type16 DRAW_NONE
#property indicator_label17 "CVD RESET parcial"
#property indicator_type17 DRAW_NONE
#property indicator_label18 "Sessão (abertura ms)"
#property indicator_type18 DRAW_NONE
#property indicator_label19 "Revisão"
#property indicator_type19 DRAW_NONE
#property indicator_label20 "Histograma"
#property indicator_type20 DRAW_COLOR_HISTOGRAM
#property indicator_label21 "CVD trecho A"
#property indicator_type21 DRAW_LINE
#property indicator_label22 "CVD trecho B"
#property indicator_type22 DRAW_LINE
#property indicator_label23 "Volume vendedor gráfico"
#property indicator_type23 DRAW_HISTOGRAM
#property indicator_label24 "Volume sem classificação gráfico"
#property indicator_type24 DRAW_ARROW
#property indicator_label25 "Marcador de continuidade"
#property indicator_type25 DRAW_ARROW
#property indicator_label26 "Delta zero"
#property indicator_type26 DRAW_ARROW

#include "DeltaCVD.mqh"

input group "Captura"
input int IntervaloCapturaMs=50;
input JanelaEstabilizacaoFluxo Estabilizacao=Estabilizar500;
input int BufferNegocios=50000;
input group "Visualização"
input ModoDeltaCvd ModoInicial=DELTA_HISTOGRAMA;
input AncoraDeltaCvd AncoraInicial=POR_SEGMENTO;
input int AtualizacaoVisualMs=250;
input bool ExibirZero=true;
input bool ExibirPainel=true;
input bool ExibirParciais=true;
input bool ExibirInterrupcoes=true;
input color CorCompra=C'34,197,94';
input color CorVenda=C'239,68,68';
input color CorCvd=C'56,189,248';
input color CorParcial=C'213,150,16';
input color CorNeutra=C'128,142,162';
input group "Sessão no horário do servidor"
input bool SessaoAutomatica=true;
input bool SessaoManual=false;
input string IntervaloManual1="";
input string IntervaloManual2="";
input int DiasManuais=62; // Máscara semanal, domingo no bit 0. 62 equivale a segunda a sexta.
input datetime DataEspecial=0;
input string IntervaloEspecial1="";
input string IntervaloEspecial2="";
input group "Qualidade e memória"
input double MinClassificadoVolume=95;
input double MinClassificadoNegocios=95;
input int MaxCandles=2000;
input bool InicializacaoHistorica=false;
input int FontePainelCvd=9;
input int ConfirmacaoResetMs=4000;

const string VersaoCvd="1.08.1";
const string NomeCvd="WDO CVD DELTA PRO";
const string ModosCvd[4]={"Delta","CVD","Agressão","Delta %"};
const string AncorasCvd[3]={"Segmento","Sessão","RESET"};
const string CoberturasCvd[7]={"não observado","aquecendo","observada","parcial","lacuna","vazio coberto","N/D"};
const string EstadosCvd[4]={"N/D","aberto","aguarda estabilização","estabilizado"};
const string ClassesCvd[3]={"N/D","suficiente","insuficiente"};

double b_delta[];
double b_pct[];
double b_compra[];
double b_venda[];
double b_sem[];
double b_total[];
double b_sessao[];
double b_segmento[];
double b_reset[];
double b_id[];
double b_cobertura[];
double b_classe[];
double b_estado[];
double b_interrupcao[];
double b_sessao_parcial[];
double b_segmento_parcial[];
double b_reset_parcial[];
double b_sessao_id[];
double b_revisao[];
double g_hist[];
double g_cor[];
double g_cvd_a[];
double g_cvd_b[];
double g_venda[];
double g_sem[];
double g_marca[];
double g_zero[];

COrderFlowEngine motor_captura;
CDeltaCVD cvd;
CSerieCvd serie_grafico;
CSessoesCvd calendario,grade_corretora;
ConfigFluxo captura;
PropriedadesFluxo contrato;
MedicaoFluxo medida_captura,medida_buffers,medida_painel,medida_ciclo,medida_serie,medida_layout,medida_redraw,medida_reset;
string prefixo,titulo,servidor,empresa;
long sessao_agora_ms;
ulong proximo_visual,proximo_ambiente,proxima_captura,confirmar_reset_ate;
datetime inicio_local;
int barras,tamanho_serie,subjanela_cvd=-1;
long primeira_publicada;
datetime barra_recente;
bool indicador_pronto,redesenhar_tudo,refazer_painel,minimizado,serie_pronta,terminal_online,sincronizado,ultima_fonte_ok;
ModoDeltaCvd modo_visual;
AncoraDeltaCvd ancora_visual;

void MostrarDadosNativos()
  {
   for(int i=0;i<26;i++)
     {
      bool mostrar=(modo_visual==DELTA_HISTOGRAMA && i==0) ||
                   (modo_visual==DELTA_PERCENTUAL && i==1) ||
                   (modo_visual==AGRESSAO_VOLUME && i>=2 && i<=4) ||
                   (modo_visual==CVD_LINHA && i==(ancora_visual==POR_SESSAO ? 6 : (ancora_visual==POR_SEGMENTO ? 7 : 8)));
      PlotIndexSetInteger(i,PLOT_SHOW_DATA,mostrar);
     }
  }

bool LigarBuffer(int i,double &v[],ENUM_INDEXBUFFER_TYPE tipo=INDICATOR_DATA)
  {
   return SetIndexBuffer(i,v,tipo) && ArraySetAsSeries(v,true);
  }

bool ConfigurarPlots()
  {
   bool ligados=
      LigarBuffer(0,b_delta) &&
      LigarBuffer(1,b_pct) &&
      LigarBuffer(2,b_compra) &&
      LigarBuffer(3,b_venda) &&
      LigarBuffer(4,b_sem) &&
      LigarBuffer(5,b_total) &&
      LigarBuffer(6,b_sessao) &&
      LigarBuffer(7,b_segmento) &&
      LigarBuffer(8,b_reset) &&
      LigarBuffer(9,b_id) &&
      LigarBuffer(10,b_cobertura) &&
      LigarBuffer(11,b_classe) &&
      LigarBuffer(12,b_estado) &&
      LigarBuffer(13,b_interrupcao) &&
      LigarBuffer(14,b_sessao_parcial) &&
      LigarBuffer(15,b_segmento_parcial) &&
      LigarBuffer(16,b_reset_parcial) &&
      LigarBuffer(17,b_sessao_id) &&
      LigarBuffer(18,b_revisao) &&
      LigarBuffer(19,g_hist) &&
      LigarBuffer(20,g_cor,INDICATOR_COLOR_INDEX) &&
      LigarBuffer(21,g_cvd_a) &&
      LigarBuffer(22,g_cvd_b) &&
      LigarBuffer(23,g_venda) &&
      LigarBuffer(24,g_sem) &&
      LigarBuffer(25,g_marca) &&
      LigarBuffer(26,g_zero);
   if(!ligados) return false;
   for(int i=0;i<26;i++) PlotIndexSetDouble(i,PLOT_EMPTY_VALUE,EMPTY_VALUE);
   MostrarDadosNativos();
   PlotIndexSetInteger(19,PLOT_COLOR_INDEXES,5);
   PlotIndexSetInteger(19,PLOT_LINE_COLOR,0,CorCompra);
   PlotIndexSetInteger(19,PLOT_LINE_COLOR,1,CorVenda);
   PlotIndexSetInteger(19,PLOT_LINE_COLOR,2,CorNeutra);
   PlotIndexSetInteger(19,PLOT_LINE_COLOR,3,CorParcial);
   PlotIndexSetInteger(19,PLOT_LINE_COLOR,4,CorParcial);
   PlotIndexSetInteger(19,PLOT_LINE_WIDTH,3);
   PlotIndexSetInteger(20,PLOT_LINE_COLOR,CorCvd);
   PlotIndexSetInteger(21,PLOT_LINE_COLOR,CorCvd);
   PlotIndexSetInteger(20,PLOT_LINE_WIDTH,2);
   PlotIndexSetInteger(21,PLOT_LINE_WIDTH,2);
   PlotIndexSetInteger(22,PLOT_LINE_COLOR,CorVenda);
   PlotIndexSetInteger(22,PLOT_LINE_WIDTH,3);
   PlotIndexSetInteger(23,PLOT_LINE_COLOR,CorNeutra);
   PlotIndexSetInteger(23,PLOT_ARROW,159);
   PlotIndexSetInteger(24,PLOT_LINE_COLOR,CorParcial);
   PlotIndexSetInteger(24,PLOT_ARROW,158);
   PlotIndexSetInteger(25,PLOT_LINE_COLOR,CorNeutra);
   PlotIndexSetInteger(25,PLOT_ARROW,159);
   IndicatorSetInteger(INDICATOR_DIGITS,2);
   IndicatorSetInteger(INDICATOR_LEVELS,ExibirZero ? 1 : 0);
   if(ExibirZero)
     {
      IndicatorSetDouble(INDICATOR_LEVELVALUE,0,0.0);
      IndicatorSetInteger(INDICATOR_LEVELCOLOR,0,CorNeutra);
      IndicatorSetInteger(INDICATOR_LEVELSTYLE,0,STYLE_DOT);
     }
   return true;
  }

void LimparBuffers()
  {
   ArrayInitialize(b_delta,EMPTY_VALUE);
   ArrayInitialize(b_pct,EMPTY_VALUE);
   ArrayInitialize(b_compra,EMPTY_VALUE);
   ArrayInitialize(b_venda,EMPTY_VALUE);
   ArrayInitialize(b_sem,EMPTY_VALUE);
   ArrayInitialize(b_total,EMPTY_VALUE);
   ArrayInitialize(b_sessao,EMPTY_VALUE);
   ArrayInitialize(b_segmento,EMPTY_VALUE);
   ArrayInitialize(b_reset,EMPTY_VALUE);
   ArrayInitialize(b_id,EMPTY_VALUE);
   ArrayInitialize(b_cobertura,EMPTY_VALUE);
   ArrayInitialize(b_classe,EMPTY_VALUE);
   ArrayInitialize(b_estado,EMPTY_VALUE);
   ArrayInitialize(b_interrupcao,EMPTY_VALUE);
   ArrayInitialize(b_sessao_parcial,EMPTY_VALUE);
   ArrayInitialize(b_segmento_parcial,EMPTY_VALUE);
   ArrayInitialize(b_reset_parcial,EMPTY_VALUE);
   ArrayInitialize(b_sessao_id,EMPTY_VALUE);
   ArrayInitialize(b_revisao,EMPTY_VALUE);
   ArrayInitialize(g_hist,EMPTY_VALUE);
   ArrayInitialize(g_cor,0);
   ArrayInitialize(g_cvd_a,EMPTY_VALUE);
   ArrayInitialize(g_cvd_b,EMPTY_VALUE);
   ArrayInitialize(g_venda,EMPTY_VALUE);
   ArrayInitialize(g_sem,EMPTY_VALUE);
   ArrayInitialize(g_marca,EMPTY_VALUE);
   ArrayInitialize(g_zero,EMPTY_VALUE);
  }

void LimparBarra(int i)
  {
   b_delta[i]=EMPTY_VALUE;
   b_pct[i]=EMPTY_VALUE;
   b_compra[i]=EMPTY_VALUE;
   b_venda[i]=EMPTY_VALUE;
   b_sem[i]=EMPTY_VALUE;
   b_total[i]=EMPTY_VALUE;
   b_sessao[i]=EMPTY_VALUE;
   b_segmento[i]=EMPTY_VALUE;
   b_reset[i]=EMPTY_VALUE;
   b_id[i]=EMPTY_VALUE;
   b_cobertura[i]=EMPTY_VALUE;
   b_classe[i]=EMPTY_VALUE;
   b_estado[i]=EMPTY_VALUE;
   b_interrupcao[i]=EMPTY_VALUE;
   b_sessao_parcial[i]=EMPTY_VALUE;
   b_segmento_parcial[i]=EMPTY_VALUE;
   b_reset_parcial[i]=EMPTY_VALUE;
   b_sessao_id[i]=EMPTY_VALUE;
   b_revisao[i]=EMPTY_VALUE;
   g_hist[i]=EMPTY_VALUE;
   g_cor[i]=0;
   g_cvd_a[i]=EMPTY_VALUE;
   g_cvd_b[i]=EMPTY_VALUE;
   g_venda[i]=EMPTY_VALUE;
   g_sem[i]=EMPTY_VALUE;
   g_marca[i]=EMPTY_VALUE;
   g_zero[i]=EMPTY_VALUE;
  }

double Disponivel(const SRazaoFluxo &r) { return r.disponivel ? r.valor : EMPTY_VALUE; }

bool ParcialCvd(const SCandleCvd &c)
  { return c.cobertura==CvdParcial || c.cobertura==CvdLacuna || c.classificacao==CvdClasseInsuficiente; }

int CorHistograma(double valor,bool parcial)
  {
   if(valor==0) return parcial ? 3 : 2;
   return parcial ? (valor>0 ? 3 : 4) : (valor>0 ? 0 : 1);
  }

void Preencher(int i,const SCandleCvd &c,bool fonte_atual)
  {
   LimparBarra(i);
   b_delta[i]=Disponivel(c.Delta());
   b_pct[i]=Disponivel(c.totais.DeltaPct());
   bool tem_volume=c.totais.negocios>0 || c.cobertura==CvdVazio;
   if(tem_volume)
     {
      b_compra[i]=c.totais.compra; b_venda[i]=c.totais.venda;
      b_sem[i]=c.totais.SemClassificacao(); b_total[i]=c.totais.Total();
     }
   if(c.cvd[POR_SESSAO].fechou)
     { b_sessao[i]=c.cvd[POR_SESSAO].fechamento; b_sessao_parcial[i]=(double)c.cvd[POR_SESSAO].parcial; }
   if(c.cvd[POR_SEGMENTO].fechou)
     { b_segmento[i]=c.cvd[POR_SEGMENTO].fechamento; b_segmento_parcial[i]=(double)c.cvd[POR_SEGMENTO].parcial; }
   if(c.cvd[DESDE_RESET].fechou)
     { b_reset[i]=c.cvd[DESDE_RESET].fechamento; b_reset_parcial[i]=(double)c.cvd[DESDE_RESET].parcial; }
   if(c.segmento>0) b_id[i]=(double)c.segmento;
   if(c.sessao>0) b_sessao_id[i]=(double)c.sessao;
   b_cobertura[i]=c.cobertura; b_classe[i]=c.classificacao; b_estado[i]=c.estado;
   b_interrupcao[i]=(double)(c.lacuna || c.quebra || c.ponta_dividida);
   b_revisao[i]=(double)c.revisao;

   bool parcial=ParcialCvd(c) || c.estado!=CvdEstabilizado;
   if(modo_visual==CVD_LINHA)
     {
      SPontoCvd p=c.cvd[ancora_visual];
      if(fonte_atual && MostrarLinhaCvd(c,ancora_visual,ExibirParciais) && !(ancora_visual==POR_SESSAO && c.ponta_dividida))
        {
         long faixa=ancora_visual==POR_SESSAO ? c.segmento+(c.sessao/CVD_DIA) : c.segmento;
         if(faixa%2==0) g_cvd_a[i]=p.fechamento; else g_cvd_b[i]=p.fechamento;
         if(ExibirParciais && p.parcial) g_marca[i]=p.fechamento;
        }
      else if(p.fechou && ExibirInterrupcoes && (c.quebra || c.lacuna || c.revisao || c.ponta_dividida ||
              (ancora_visual==DESDE_RESET && (c.reset_dividido || c.reset_quebra))))
         g_marca[i]=p.fechamento;
      return;
     }
   if(modo_visual==AGRESSAO_VOLUME)
     {
      if(tem_volume && (!parcial || ExibirParciais))
        {
         if(c.totais.compra>0) { g_hist[i]=c.totais.compra; g_cor[i]=CorHistograma(g_hist[i],parcial); }
         if(c.totais.venda>0) g_venda[i]=-c.totais.venda;
         if(c.totais.SemClassificacao()>0) g_sem[i]=c.totais.compra+c.totais.SemClassificacao();
         if(c.cobertura==CvdVazio) g_zero[i]=0.0;
         if(parcial) g_marca[i]=0.0;
        }
     }
   else
     {
      double v=modo_visual==DELTA_PERCENTUAL ? b_pct[i] : b_delta[i];
      if(v!=EMPTY_VALUE && (!parcial || ExibirParciais))
        {
         if(v==0) { if(parcial) g_marca[i]=0; else g_zero[i]=0; }
         else { g_hist[i]=v; g_cor[i]=CorHistograma(v,parcial); }
        }
     }
   if(ExibirInterrupcoes && (c.quebra || c.lacuna || c.revisao)) g_marca[i]=0;
  }

bool Compativel(const SCandleCvd &c)
  {
   SIntervaloFluxo r;
   return serie_grafico.Candle(c.inicio,r) && r.inicio==c.inicio && r.fim==c.fim;
  }

bool Publicar()
  {
   if(!serie_pronta || barras<=0 || ArraySize(b_delta)!=barras) return false;
   ulong inicio=GetMicrosecondCount();
   SDadosCvd d;
   cvd.Dados(d);
   bool fonte_ok=d.estado!=OFDesconectado && d.estado!=OFSincronizando && d.estado!=OFDesatualizado &&
                 d.estado!=OFNaoConfirmado && d.estado!=OFRecuperando && d.estado!=OFErro;
   if(!redesenhar_tudo && cvd.Sujo()==0 && fonte_ok==ultima_fonte_ok) return false;
   ultima_fonte_ok=fonte_ok;
   if(redesenhar_tudo)
     {
      LimparBuffers();
      primeira_publicada=0;
     }
   SCandleCvd c;
   long primeiro=cvd.Primeiro();
   if(cvd.Consultar(primeiro,c) && primeira_publicada>0 && primeira_publicada<c.inicio)
     {
      int limite=serie_grafico.Shift(primeira_publicada);
      int de=serie_grafico.Shift(c.inicio)+1;
      for(int i=MathMax(de,0);i<=limite;i++) LimparBarra(i);
     }
   primeira_publicada=cvd.Consultar(primeiro,c) ? c.inicio : 0;
   long de=redesenhar_tudo ? primeiro : cvd.Sujo();
   if(de==0 && !redesenhar_tudo)
     {
      if(cvd.Consultar(cvd.Ultimo(),c))
        {
         int i=serie_grafico.Shift(c.inicio);
         if(i>=0 && Compativel(c)) Preencher(i,c,fonte_ok || c.estado==CvdEstabilizado);
        }
     }
   else
      for(long n=MathMax(primeiro,de);n<=cvd.Ultimo() && !IsStopped();n++)
         if(cvd.Consultar(n,c))
           {
            int i=serie_grafico.Shift(c.inicio);
            if(i>=0)
              {
               if(Compativel(c)) Preencher(i,c,fonte_ok || c.estado==CvdEstabilizado);
               else LimparBarra(i);
              }
           }
   redesenhar_tudo=false;
   cvd.Publicado();
   medida_buffers.Somar(GetMicrosecondCount()-inicio);
   return true;
  }

bool LerHora(const string s,int &segundos)
  {
   if(StringLen(s)!=5 || StringGetCharacter(s,2)!=':') return false;
   for(int i=0;i<5;i++)
      if(i!=2 && (StringGetCharacter(s,i)<'0' || StringGetCharacter(s,i)>'9')) return false;
   int h=(int)StringToInteger(StringSubstr(s,0,2)),m=(int)StringToInteger(StringSubstr(s,3,2));
   if(h>24 || m>=60 || (h==24 && m!=0)) return false;
   segundos=h*3600+m*60;
   return true;
  }

bool LerIntervalo(const string s,int &de,int &ate)
  {
   if(s=="") { de=-1; ate=-1; return true; }
   return StringLen(s)==11 && StringGetCharacter(s,5)=='-' &&
          LerHora(StringSubstr(s,0,5),de) && LerHora(StringSubstr(s,6),ate) && de<86400 && de!=ate;
  }

bool MontarSessao()
  {
   grade_corretora.Terminal(contrato);
   if(SessaoManual)
     {
      int de1,ate1,de2,ate2;
      if(DiasManuais<1 || DiasManuais>127 || !LerIntervalo(IntervaloManual1,de1,ate1) || de1<0 ||
         !LerIntervalo(IntervaloManual2,de2,ate2))
        { Print("CVD | sessão manual inválida: confira a máscara e os intervalos HH:MM-HH:MM."); return false; }
      calendario.Limpar(contrato.vencimento,CvdSessaoManual);
      for(int i=0;i<7;i++)
         if((DiasManuais & (1<<i))!=0)
           {
            calendario.Intervalo(i,de1,ate1);
            if(de2>=0) calendario.Intervalo(i,de2,ate2);
           }
     }
   else if(SessaoAutomatica)
      calendario.Terminal(contrato);
   else
      calendario.Limpar(contrato.vencimento,CvdSessaoND);
   if(DataEspecial>0)
     {
      int de1,ate1,de2,ate2;
      if(!LerIntervalo(IntervaloEspecial1,de1,ate1) || !LerIntervalo(IntervaloEspecial2,de2,ate2))
        { Print("CVD | exceção por data inválida: confira os intervalos HH:MM-HH:MM."); return false; }
      return calendario.Excecao(DataEspecial,de1,ate1) && calendario.Excecao(DataEspecial,de2,ate2);
     }
   return true;
  }

string TextoMscCvd(long ms)
  {
   if(ms<=0) return "N/D";
   return StringFormat("%s.%03d",TimeToString((datetime)(ms/1000),TIME_DATE|TIME_SECONDS),(int)(ms%1000));
  }

string HoraCvd(long ms)
  { return ms>0 ? TimeToString((datetime)(ms/1000),TIME_MINUTES|TIME_SECONDS) : "N/D"; }

string IdCvd(long id) { return id>0 ? (string)id : "N/D"; }

string MedidaCvd(const SRazaoFluxo &valor,string unidade="",bool sinal=false)
  {
   if(!valor.disponivel) return "N/D";
   int casas=(sinal && unidade=="" && valor.valor==MathRound(valor.valor)) ? 0 : 2;
   string texto=DoubleToString(valor.valor,casas);
   StringReplace(texto,".",",");
   return (sinal && valor.valor>0 ? "+" : "")+texto+unidade;
  }

string FonteSessaoTexto(const SSessaoCvd &s)
  {
   if(s.excecao) return "exceção por data";
   if(s.fonte==CvdSessaoManual) return "manual";
   if(s.fonte==CvdSessaoTerminal) return "grade semanal do terminal";
   return "indisponível";
  }

string EstadoSessaoCvd(const SSessaoCvd &s,long agora)
  {
   if(s.inicio<=0) return "sem sessão selecionada";
   if(s.negociando) return "em intervalo";
   return agora>=s.fim ? "encerrada" : "em pausa";
  }

void SelecionarSessao(SSessaoCvd &s,SSaldoCvd &saldo)
  {
   calendario.Resolver(sessao_agora_ms,false,s);
   cvd.Saldo(POR_SESSAO,saldo);
   if(s.inicio<=0 || saldo.id!=s.inicio) ZeroMemory(saldo);
  }

string SaldoTexto(const SSaldoCvd &s,bool sessao=false)
  {
   if(!s.disponivel) return "N/D";
   return DoubleToString(s.valor,2)+(s.parcial ? " parcial" : (sessao ? " observado até a fronteira" : " observado"));
  }

bool CandleAtual(SCandleCvd &c)
  {
   if(barra_recente>0 && cvd.PorAbertura((long)barra_recente*1000,c) && Compativel(c)) return true;
   ZeroMemory(c);
   return false;
  }

int LarguraPainelCvd(int largura) { return MathMax(1,MathMin(largura-12,530)); }

#define CVD_LINHAS_PAINEL 14
struct SLayoutPainelCvd
  {
   int largura,altura,altura_linha,altura_botao,largura_botao,colunas,linhas,topo,paginas,botoes;
  };

SLayoutPainelCvd painel;
string textos_painel[CVD_LINHAS_PAINEL+8];
color tintas_painel[CVD_LINHAS_PAINEL+8];
int pagina_painel;
bool painel_alterado;

void ObjetoPainel(int slot,string sufixo,ENUM_OBJECT tipo,int x,int y,int w,int h,string texto,color tinta)
  {
   string nome=prefixo+sufixo;
   if(refazer_painel)
     {
      ObjectCreate(0,nome,tipo,subjanela_cvd,0,0);
      ObjectSetInteger(0,nome,OBJPROP_CORNER,CORNER_LEFT_UPPER);
      ObjectSetInteger(0,nome,OBJPROP_HIDDEN,true);
      ObjectSetInteger(0,nome,OBJPROP_SELECTABLE,false);
      ObjectSetInteger(0,nome,OBJPROP_BORDER_COLOR,C'51,65,85');
      ObjectSetInteger(0,nome,OBJPROP_BGCOLOR,tipo==OBJ_BUTTON ? C'19,29,43' : C'11,17,28');
      ObjectSetString(0,nome,OBJPROP_FONT,"Segoe UI");
      ObjectSetInteger(0,nome,OBJPROP_FONTSIZE,tipo==OBJ_BUTTON ? 8 : FontePainelCvd);
      ObjectSetInteger(0,nome,OBJPROP_ZORDER,tipo==OBJ_BUTTON ? 2 : 0);
      ObjectSetInteger(0,nome,OBJPROP_XDISTANCE,x);
      ObjectSetInteger(0,nome,OBJPROP_YDISTANCE,y);
      if(tipo!=OBJ_LABEL)
        {
         ObjectSetInteger(0,nome,OBJPROP_XSIZE,w);
         ObjectSetInteger(0,nome,OBJPROP_YSIZE,h);
        }
      painel_alterado=true;
     }
   if(refazer_painel || tintas_painel[slot]!=tinta)
     {
      tintas_painel[slot]=tinta;
      ObjectSetInteger(0,nome,OBJPROP_COLOR,tinta);
      painel_alterado=true;
     }
   if(tipo==OBJ_RECTANGLE_LABEL || (!refazer_painel && textos_painel[slot]==texto)) return;
   textos_painel[slot]=texto;
   // Texto recortado só quando muda, com o limite conservador dos objetos MT5.
   TextSetFont("Segoe UI",tipo==OBJ_BUTTON ? -80 : -10*FontePainelCvd,FW_NORMAL);
   int largura=tipo==OBJ_BUTTON ? w-6 : painel.largura-14;
   texto=CortarPainel(texto,largura);
   ObjectSetString(0,nome,OBJPROP_TEXT,texto=="" ? " " : texto);
   painel_alterado=true;
  }

string CortarPainel(string s,int largura)
  {
   if(largura<=0 || s=="") return "";
   uint w=0,h=0;
   int n=StringLen(s);
   if(TextGetSize(s,w,h) && (int)w<=largura && n<=62) return s;
   int de=0,ate=MathMin(n-1,61);
   while(de<ate)
     {
      int meio=de+(ate-de+1)/2;
      string trecho=StringSubstr(s,0,meio)+"…";
      if(TextGetSize(trecho,w,h) && (int)w<=largura) de=meio;
      else ate=meio-1;
     }
   return de>0 ? StringSubstr(s,0,de)+"…" : "";
  }

void CalcularLayoutPainelCvd(int largura,int altura,int fonte,int dpi,bool recolhido,SLayoutPainelCvd &p)
  {
   ZeroMemory(p);
   p.paginas=1;
   p.largura=LarguraPainelCvd(largura);
   if(p.largura<36) return;
   uint w=0,h=0;
   double escala=MathMax(1.0,dpi/96.0);
   TextSetFont("Segoe UI",-10*fonte,FW_NORMAL);
   TextGetSize("Ágj",w,h);
   p.altura_linha=MathMax((int)MathCeil((fonte+4)*escala),(int)h)+4;
   TextSetFont("Segoe UI",-80,FW_NORMAL);
   TextGetSize("CVD Segmento",w,h);
   int minimo=MathMax((int)MathCeil(70*escala),(int)w+14);
   uint wb=0,hb=0;
   TextGetSize("Confirmar",wb,hb);
   p.altura_botao=MathMax((int)MathCeil(16*escala),(int)MathMax(h,hb)+6);
   p.colunas=MathMax(1,MathMin(6,(p.largura-10)/minimo));
   p.largura_botao=(p.largura-10)/p.colunas;
   int passo=p.altura_botao+3;
   p.topo=p.altura_linha+5+(5+p.colunas-1)/p.colunas*passo;
   p.botoes=5;
   if(altura>=p.topo+10 && !recolhido)
     {
      p.linhas=MathMin(CVD_LINHAS_PAINEL,(altura-p.topo-10)/p.altura_linha);
      if(p.linhas>0 && p.linhas<CVD_LINHAS_PAINEL)
        {
         int topo=p.altura_linha+5+(6+p.colunas-1)/p.colunas*passo;
         if(altura>=topo+p.altura_linha+10)
           {
            p.botoes=6; p.topo=topo;
            p.linhas=MathMin(CVD_LINHAS_PAINEL,(altura-p.topo-10)/p.altura_linha);
           }
         else p.linhas=0;
        }
     }
   if(altura<p.topo+10)
     {
      p.linhas=0; p.botoes=1; p.colunas=1; p.largura_botao=p.largura-10;
      p.topo=altura>=p.altura_linha+passo+15 ? p.altura_linha+5+passo : passo;
      if(altura<p.topo+10) p.botoes=0;
     }
   p.paginas=p.linhas>0 ? (CVD_LINHAS_PAINEL+p.linhas-1)/p.linhas : 1;
   p.altura=p.botoes>0 ? p.topo+p.linhas*p.altura_linha+4 : 0;
  }

void DesenharPainelCvd()
  {
   if(!ExibirPainel || ChartID()==0) return;
   ulong inicio=GetMicrosecondCount();
   if(refazer_painel)
     {
      int destino=ChartWindowFind();
      if(destino<1) return;
      if(subjanela_cvd>=0 && subjanela_cvd!=destino)
        {
         ObjectsDeleteAll(0,prefixo,subjanela_cvd);
         painel_alterado=true;
        }
      subjanela_cvd=destino;
      CalcularLayoutPainelCvd((int)ChartGetInteger(0,CHART_WIDTH_IN_PIXELS),
                             (int)ChartGetInteger(0,CHART_HEIGHT_IN_PIXELS,destino),
                             FontePainelCvd,(int)TerminalInfoInteger(TERMINAL_SCREEN_DPI),minimizado,painel);
      pagina_painel=MathMin(pagina_painel,painel.paginas-1);
      medida_layout.Somar(GetMicrosecondCount()-inicio);
     }
   string chaves[6]={"reset","relatorio","modo","ancora","minimizar","pagina"};
   string textos[6]={confirmar_reset_ate>0 ? "Confirmar" : "Zerar","Relatório","Modo "+ModosCvd[modo_visual],
                     "CVD "+AncorasCvd[ancora_visual],minimizado ? "Restaurar" : "Minimizar",
                     StringFormat("%d / %d",pagina_painel+1,painel.paginas)};
   bool titulo_visivel=painel.botoes>1 || painel.topo>painel.altura_botao+3;
   if(painel.botoes>0)
      ObjetoPainel(0,"fundo",OBJ_RECTANGLE_LABEL,6,5,painel.largura,painel.altura,"",C'11,17,28');
   else if(refazer_painel) ObjectDelete(0,prefixo+"fundo");
   if(titulo_visivel)
      ObjetoPainel(1,"titulo",OBJ_LABEL,12,7,0,0,NomeCvd+" "+VersaoCvd+"  "+_Symbol+" "+EnumToString(_Period),C'241,245,249');
   else if(refazer_painel) ObjectDelete(0,prefixo+"titulo");
   for(int i=0;i<6;i++)
     {
      bool visivel=painel.botoes>1 ? i<painel.botoes : (painel.botoes==1 && i==1);
      if(!visivel)
        {
         if(refazer_painel) ObjectDelete(0,prefixo+chaves[i]);
         continue;
        }
      int j=painel.botoes>1 ? i : 0;
      int y=titulo_visivel ? painel.altura_linha+9 : 6;
      ObjetoPainel(i+2,chaves[i],OBJ_BUTTON,11+(j%painel.colunas)*painel.largura_botao,
                   y+(j/painel.colunas)*(painel.altura_botao+3),painel.largura_botao-2,painel.altura_botao,
                   textos[i],i==0 && confirmar_reset_ate>0 ? C'250,204,21' : C'241,245,249');
     }

   string rotulos[CVD_LINHAS_PAINEL];
   color cores[CVD_LINHAS_PAINEL];
   if(painel.linhas>0)
     {
      SDadosCvd d;
      SCandleCvd c;
      SSessaoCvd s,grade;
      SSaldoCvd saldo;
      cvd.Dados(d);
      CandleAtual(c);
      SelecionarSessao(s,saldo);
      string qualidade_sessao=saldo.disponivel ? (saldo.parcial ? "parcial" : "observada") : "N/D";
      grade_corretora.Resolver(sessao_agora_ms,false,grade);
      if(ancora_visual!=POR_SESSAO) cvd.Saldo(ancora_visual,saldo);
      bool volume=c.totais.negocios>0 || c.cobertura==CvdVazio;
      rotulos[0]="Δ "+MedidaCvd(c.Delta(),"",true)+"  "+MedidaCvd(c.totais.DeltaPct(),"%",true);
      rotulos[1]="CVD "+SaldoTexto(saldo);
      rotulos[2]="Compra "+(volume ? DoubleToString(c.totais.compra,2) : "N/D")+
                 "  Venda "+(volume ? DoubleToString(c.totais.venda,2) : "N/D");
      rotulos[3]="Sem lado "+(volume ? DoubleToString(c.totais.SemClassificacao(),2) : "N/D")+
                 "  Classe "+MedidaCvd(c.totais.CoberturaVolume(),"%");
      rotulos[4]=EstadosCvd[c.estado]+" · "+CoberturasCvd[c.cobertura];
      rotulos[5]="Segmento "+(string)d.segmento+" · "+(string)(int)Estabilizacao+" ms · "+NomeFluxo(d.estado);
      rotulos[6]="Perdas de negócios "+(string)d.perdidos+" · fila "+(string)d.pendentes;
      rotulos[7]="Evidências indisponíveis "+(string)d.evidencias_perdidas+" · lacunas "+(string)d.interrupcoes;
      rotulos[8]="Grade "+HoraCvd(grade.inicio)+"–"+HoraCvd(grade.fim);
      string fonte=s.fonte==CvdSessaoTerminal ? "terminal" : FonteSessaoTexto(s);
      rotulos[9]="Sessão "+HoraCvd(s.inicio)+" "+fonte+" · "+qualidade_sessao;
      rotulos[10]=EstadoSessaoCvd(s,sessao_agora_ms)+" · origem "+HoraCvd(d.origem);
      rotulos[11]="Primeiro "+HoraCvd(d.primeiro_valido)+" · último "+HoraCvd(d.ultimo);
      rotulos[12]="Início local "+HoraCvd((long)inicio_local*1000);
      rotulos[13]=d.reset_manual ? "RESET "+(string)d.geracao+" · corte "+HoraCvd(d.marco_reset) : "Base RESET · início da coleta";
      if(!serie_pronta) rotulos[4]="Série do gráfico indisponível";
      if(d.aguardando_reset) rotulos[1]="CVD RESET aguardando corte";
      ArrayInitialize(cores,C'148,163,184');
      cores[0]=C'241,245,249'; cores[2]=C'241,245,249';
      SRazaoFluxo delta=c.Delta();
      if(delta.disponivel && delta.valor!=0)
         cores[0]=ParcialCvd(c) || c.estado!=CvdEstabilizado ? C'250,204,21' : (delta.valor>0 ? CorCompra : CorVenda);
      if(saldo.parcial) cores[1]=C'250,204,21';
      if(ParcialCvd(c) || c.estado==CvdAguardando) cores[4]=C'250,204,21';
      if(d.perdidos>0) cores[6]=C'250,204,21';
      if(d.evidencias_perdidas>0 || d.interrupcoes>0) cores[7]=C'250,204,21';
     }
   for(int i=0;i<CVD_LINHAS_PAINEL;i++)
     {
      string nome="linha"+(string)i;
      if(i<painel.linhas)
        {
         int j=pagina_painel*painel.linhas+i;
         ObjetoPainel(i+8,nome,OBJ_LABEL,12,painel.topo+5+i*painel.altura_linha,0,0,
                      j<CVD_LINHAS_PAINEL ? rotulos[j] : "",j<CVD_LINHAS_PAINEL ? cores[j] : clrNONE);
        }
      else if(refazer_painel) ObjectDelete(0,prefixo+nome);
     }
   if(refazer_painel) painel_alterado=true;
   refazer_painel=false;
   medida_painel.Somar(GetMicrosecondCount()-inicio);
  }

void AtualizarGraficoCvd()
  {
   ulong inicio=GetMicrosecondCount();
   ChartRedraw();
   medida_redraw.Somar(GetMicrosecondCount()-inicio);
   painel_alterado=false;
  }

void RelatarTempoCvd(string nome,const MedicaoFluxo &m)
  {
   PrintFormat("CVD | %s | n %I64u | média %.3f ms | máximo %.3f ms | P95 ≤ %.3f ms | P99 ≤ %.3f ms",
               nome,m.vezes,m.Media()/1000.0,m.pico/1000.0,m.TetoPercentil(95)/1000.0,m.TetoPercentil(99)/1000.0);
  }

void RelatorioCvd()
  {
   SDadosCvd d;
   cvd.Dados(d);
   SCandleCvd c;
   CandleAtual(c);
   SSessaoCvd s,grade;
   SSaldoCvd ss,segmento,reset;
   SelecionarSessao(s,ss);
   grade_corretora.Resolver(sessao_agora_ms,false,grade);
   cvd.Saldo(POR_SEGMENTO,segmento);
   cvd.Saldo(DESDE_RESET,reset);
   int validos=0,parciais=0,indisponiveis=0,associados=0,incompativeis=0,revisados=0,indeterminados=0;
   SCandleCvd linha;
   for(long i=cvd.Primeiro();i<=cvd.Ultimo();i++)
      if(cvd.Consultar(i,linha))
        {
         if(!Compativel(linha)) { incompativeis++; continue; }
         associados++;
         if(linha.revisao) revisados++;
         if(linha.revisao_indeterminada) indeterminados++;
         if(linha.cobertura==CvdAquecendo || linha.cobertura==CvdIndisponivel) indisponiveis++;
         else if(ParcialCvd(linha) || linha.estado!=CvdEstabilizado) parciais++;
         else validos++;
        }
   int sem_registro=MathMax(0,tamanho_serie-associados);
   PrintFormat("%s %s | %s · %s | %s / %s | %s | MT5 %d | %s/%s",NomeCvd,VersaoCvd,_Symbol,
               EnumToString(_Period),empresa,servidor,EnumToString((ENUM_ACCOUNT_TRADE_MODE)AccountInfoInteger(ACCOUNT_TRADE_MODE)),
               (int)TerminalInfoInteger(TERMINAL_BUILD),ModosCvd[modo_visual],AncorasCvd[ancora_visual]);
   PrintFormat("CVD | grade semanal da corretora %s até %s | intervalo em vigor %s até %s",
               TextoMscCvd(grade.inicio),TextoMscCvd(grade.fim),TextoMscCvd(grade.de),TextoMscCvd(grade.ate));
   PrintFormat("CVD | sessão operacional %s até %s | fonte %s | intervalo %s a %s | %s | cobertura %s",
               TextoMscCvd(s.inicio),TextoMscCvd(s.fim),FonteSessaoTexto(s),TextoMscCvd(s.de),TextoMscCvd(s.ate),
               EstadoSessaoCvd(s,sessao_agora_ms),SaldoTexto(ss,true));
   PrintFormat("CVD | excluídos anteriores à seleção %s | sem sessão %I64d | primeiro observado na sessão %s | registros da sessão %s",
               s.inicio>0 ? (string)(ss.id==s.inicio ? d.excluidos_sessao : d.processados) : "N/D",d.sem_sessao,
               TextoMscCvd(ss.primeiro),ss.id>0 ? (string)d.vistos_sessao : "N/D");
   PrintFormat("CVD | coleta local %s | modo observado | base do motor %s | primeiro observado %s | último consumido %s | da fronteira de base %I64d",
               TimeToString(inicio_local,TIME_DATE|TIME_SECONDS),TextoMscCvd(motor_captura.transicao),TextoMscCvd(d.primeiro_valido),
               TextoMscCvd(d.ultimo),d.da_base);
   PrintFormat("CVD | referência RESET %s | geração %I64d | ID publicado no corte %s | corte de mercado %s | excluídos da âncora %I64d",
               d.reset_manual ? (d.aguardando_reset ? "manual aguardando corte" : "manual") : "início da coleta",
               d.geracao,d.reset_manual ? (string)d.reset_id : "N/D",TextoMscCvd(d.marco_reset),d.antes_reset);
   EventoFluxo ultimo_fonte=motor_captura.ultimo;
   PrintFormat("CVD | último negócio estabilizado da fonte %s | origem de cobertura observada %s | fronteira captura %s / consumo %s",
               TextoMscCvd(ultimo_fonte.id>0 ? ultimo_fonte.bruto.time_msc : 0),TextoMscCvd(d.origem),
               TextoMscCvd(d.fonte),TextoMscCvd(d.fronteira));
   PrintFormat("CVD | continuidade %s | segmento %I64d desde %s | anterior %I64d | trocas %I64d",
               NomeFluxo(d.estado),d.segmento,
               TextoMscCvd(segmento.inicio),d.segmento_anterior,d.trocas_segmento);
   PrintFormat("CVD | ID negócio %I64d | processados %I64d | pendentes %I64d | perdas de negócios do consumidor %I64d [%s,%s] | entregas incompatíveis incluídas %I64d | sem candle %I64d",
               d.id,d.processados,d.pendentes,d.perdidos,IdCvd(d.perda_id_de),IdCvd(d.perda_id_ate),d.entregas_incompativeis,d.sem_candle);
   PrintFormat("CVD | registros válidos %I64d | inválidos %I64d | tick size %g | tamanho do contrato %g | vencimento %s",
               d.validos,d.invalidos,contrato.grade,contrato.contrato,TextoMscCvd((long)contrato.vencimento*1000));
   bool tem_total=c.totais.negocios>0 || c.cobertura==CvdVazio;
   PrintFormat("CVD | candle %s | %s · %s · classificação %s (%s do volume) | Δ %s · %s | compra %s | venda %s | sem lado %s | negócios %s",
               TextoMscCvd(c.inicio),EstadosCvd[c.estado],CoberturasCvd[c.cobertura],ClassesCvd[c.classificacao],
               MedidaCvd(c.totais.CoberturaVolume(),"%"),MedidaCvd(c.Delta(),"",true),MedidaCvd(c.totais.DeltaPct(),"%",true),
               tem_total ? DoubleToString(c.totais.compra,2) : "N/D",tem_total ? DoubleToString(c.totais.venda,2) : "N/D",
               tem_total ? DoubleToString(c.totais.SemClassificacao(),2) : "N/D",tem_total ? (string)c.totais.negocios : "N/D");
   PrintFormat("CVD | sessão %s | segmento %s | RESET %s",SaldoTexto(ss,true),SaldoTexto(segmento),SaldoTexto(reset));
   PrintFormat("CVD | série limitada %d: %d associados (%d válidos, %d parciais/em formação, %d N/D), %d sem registro compatível | retidos fora da série compatível %d",
               tamanho_serie,associados,validos,parciais,indisponiveis,sem_registro,incompativeis);
   PrintFormat("CVD | candles da série sinalizados por evidência %d | deles, qualidade indeterminada por evidência indisponível %d",
               revisados,indeterminados);
   InclusaoTardiaFluxo e;
   LacunaFluxo lacuna;
   SDadosEvidenciasCvd rev;
   cvd.DadosEvidencias(rev);
   cvd.UltimaEvidencia(e);
   cvd.UltimaLacuna(lacuna);
   PrintFormat("CVD | interrupções %I64d | última faixa marcada %s a %s",d.interrupcoes,TextoMscCvd(d.lacuna_de),TextoMscCvd(d.lacuna_ate));
   PrintFormat("CVD | última interrupção da fonte %s a %s | segmento anterior %s → %s | incompatíveis %s | %s | detectada local %s",
               TextoMscCvd(lacuna.de),TextoMscCvd(lacuna.ate),IdCvd(lacuna.segmento-1),IdCvd(lacuna.segmento),
               lacuna.segmento>0 && lacuna.registros>=0 ? (string)lacuna.registros : "N/D",lacuna.motivo,
               lacuna.detectada_local>0 ? TimeToString(lacuna.detectada_local,TIME_DATE|TIME_SECONDS) : "N/D");
   long ultimo_e=motor_captura.UltimoIdInclusao(),proximo=rev.proximo-1;
   InclusaoTardiaFluxo primeira;
   bool houve_salto;
   long disponiveis=motor_captura.ProximaInclusao(proximo,primeira,houve_salto) ? ultimo_e-primeira.id+1 : 0;
   PrintFormat("CVD | evidências produzidas %I64d | disponíveis agora %I64d | consumidas %I64d (pré-publicação %I64d, pós %I64d) | não consumidas na fila %I64d | indisponíveis %I64d em %I64d saltos",
               ultimo_e-rev.base,disponiveis,rev.consumidas,rev.antes_publicacao,d.inclusoes,ultimo_e-(rev.proximo-1),
               rev.indisponiveis,rev.ocorrencias);
   PrintFormat("CVD | último ID evidência na fonte %s | último consumido %s | próximo %I64d | última faixa indisponível %s a %s | sem faixa %I64d | ocorrência sem candle retido %I64d | limite de mapeamento %I64d",
               IdCvd(ultimo_e),IdCvd(rev.ultimo_consumido),rev.proximo,IdCvd(rev.id_de),IdCvd(rev.id_ate),
               rev.sem_faixa,rev.sem_candle,rev.qualidade_sem_mapeamento);
   if(rev.potencial_de>0)
      PrintFormat("CVD | qualidade indeterminada: timestamp exato N/D | região de proteção %s a %s | saldos afetados marcados como parciais",
                  TextoMscCvd(rev.potencial_de>1 ? rev.potencial_de : 0),TextoMscCvd(rev.potencial_ate<LONG_MAX ? rev.potencial_ate : 0));
   if(rev.indisponiveis>0)
      Print("CVD | IDs indisponíveis fora da retenção ou do piso da fonte. Motivo individual N/D.");
   if(e.id>0)
     {
      PrintFormat("CVD | última revisão %I64d | segmento na detecção %s | faixa %s a %s | candle %s (%s) | sessão %s | segmento afetado %s | geração RESET afetada %s",
                  e.id,IdCvd(e.segmento),TextoMscCvd(e.de),TextoMscCvd(e.ate),TextoMscCvd(rev.candle),
                  rev.retido ? "retido" : "sem registro no consumo",TextoMscCvd(rev.sessao),IdCvd(rev.segmento),IdCvd(rev.geracao));
      PrintFormat("CVD | impacto da revisão na qualidade dos saldos atuais | sessão %s | segmento %s | RESET %s",
                  rev.saldo_sessao ? "sim" : "não",rev.saldo_segmento ? "sim" : "não",rev.saldo_reset ? "sim" : "não");
     }
   SMedicoesCvd m;
   cvd.Medicoes(m);
   RelatarTempoCvd("captura",medida_captura); RelatarTempoCvd("leitura do consumidor",m.leitura);
   RelatarTempoCvd("associação aos candles",m.candles); RelatarTempoCvd("Delta",m.delta);
   RelatarTempoCvd("acumuladores CVD",m.cvd); RelatarTempoCvd("troca de sessão",m.sessao);
   RelatarTempoCvd("troca de segmento",m.segmento); RelatarTempoCvd("lote",m.lote);
   RelatarTempoCvd("leitura e qualidade das evidências",m.evidencias);
   RelatarTempoCvd("série do gráfico",medida_serie); RelatarTempoCvd("buffers",medida_buffers);
   RelatarTempoCvd("painel",medida_painel); RelatarTempoCvd("ciclo do timer",medida_ciclo);
   RelatarTempoCvd("layout",medida_layout); RelatarTempoCvd("redesenho solicitado",medida_redraw); RelatarTempoCvd("RESET",medida_reset);
   PrintFormat("CVD | memória estimada em bytes: captura %I64d + CVD %I64d + série %I64d + buffers do terminal %I64d | retidos %I64d/%d",
               motor_captura.BytesBuffers(),cvd.Bytes(),serie_grafico.Bytes(),(long)barras*27*sizeof(double),cvd.Ultimo()-cvd.Primeiro()+1,MaxCandles);
  }

bool NomeContratoCvd()
  {
   if(SymbolInfoInteger(_Symbol,SYMBOL_CUSTOM)) return false;
   string ativo=_Symbol;
   StringToUpper(ativo);
   for(int i=0;i+6<=StringLen(ativo);i++)
     {
      string raiz=StringSubstr(ativo,i,3);
      if(raiz!="WDO" && raiz!="DOL") continue;
      ushort dezena=StringGetCharacter(ativo,i+4),unidade=StringGetCharacter(ativo,i+5);
      if(StringFind("FGHJKMNQUVXZ",StringSubstr(ativo,i+3,1))>=0 &&
         dezena>='0' && dezena<='9' && unidade>='0' && unidade<='9') return true;
     }
   return false;
  }

void ReiniciarLeitura(long corte,bool aguardando=false)
  {
   motor_captura.NovaAmostra();
   long primeiro,ultimo;
   motor_captura.LimitesEstabilizados(primeiro,ultimo);
   cvd.Reiniciar(ultimo,motor_captura.UltimoIdInclusao(),corte,aguardando);
   inicio_local=TimeLocal();
   redesenhar_tudo=true;
  }

bool AtualizarContexto()
  {
   PropriedadesFluxo atual;
   atual.Consultar(_Symbol);
   string novo_servidor=AccountInfoString(ACCOUNT_SERVER),nova_empresa=AccountInfoString(ACCOUNT_COMPANY);
   if(!Positivo(atual.grade)) return false;
   if(novo_servidor!=servidor || nova_empresa!=empresa || contrato.grade!=atual.grade ||
      contrato.vencimento!=atual.vencimento || contrato.contrato!=atual.contrato)
     {
      contrato=atual;
      servidor=novo_servidor; empresa=nova_empresa;
      if(!motor_captura.Configurar(captura,contrato) || !cvd.Configurar(contrato,_Period,MaxCandles,MinClassificadoVolume,MinClassificadoNegocios) ||
         !MontarSessao()) return false;
      ReiniciarLeitura(0);
     }
   return true;
  }

int OnInit()
  {
   if(!TimeframeCvd(_Period) || !NomeContratoCvd())
     {
      Print("WDO CVD DELTA PRO | use WDO/DOL em M1, M2, M3, M5, M15, M30 ou H1.");
      return INIT_PARAMETERS_INCORRECT;
     }
   if(IntervaloCapturaMs<10 || IntervaloCapturaMs>1000 || AtualizacaoVisualMs<100 || AtualizacaoVisualMs>10000 ||
      AncoraInicial>=CVD_ANCORAS || FontePainelCvd<8 || FontePainelCvd>16 ||
      ConfirmacaoResetMs<1000 || ConfirmacaoResetMs>15000) return INIT_PARAMETERS_INCORRECT;
   captura.inicial=2048; captura.maximo=32768; captura.sobreposicao_ms=2000; captura.bloco_ms=30000;
   captura.buffer=BufferNegocios; captura.orcamento_ms=10; captura.estabilizacao_ms=(int)Estabilizacao;
   captura.minutos=0;
   contrato.Consultar(_Symbol);
   if(!MontarSessao() || !captura.Valida()) return INIT_PARAMETERS_INCORRECT;
   modo_visual=ModoInicial; ancora_visual=AncoraInicial;
   if(!ConfigurarPlots() || !motor_captura.Configurar(captura,contrato) ||
      !cvd.Configurar(contrato,_Period,MaxCandles,MinClassificadoVolume,MinClassificadoNegocios))
      return INIT_FAILED;
   if(InicializacaoHistorica)
      Print("WDO CVD DELTA PRO | histórico inicial indisponível pela interface auditada. Coleta observada ativa.");
   servidor=AccountInfoString(ACCOUNT_SERVER); empresa=AccountInfoString(ACCOUNT_COMPANY);
   string base="WDO.CVD."+(string)GetTickCount64()+"."+(string)GetMicrosecondCount()+".";
   for(int i=0;i<100;i++)
     {
      string candidato=base+(string)i+".";
      if(ObjectFind(0,candidato+"instancia")>=0) continue;
      if(ObjectCreate(0,candidato+"instancia",OBJ_LABEL,0,0,0))
        { prefixo=candidato; break; }
     }
   if(prefixo=="") return INIT_FAILED;
   ObjectSetInteger(0,prefixo+"instancia",OBJPROP_HIDDEN,true);
   ObjectSetInteger(0,prefixo+"instancia",OBJPROP_SELECTABLE,false);
   ObjectSetInteger(0,prefixo+"instancia",OBJPROP_TIMEFRAMES,OBJ_NO_PERIODS);
   titulo=NomeCvd+" "+VersaoCvd+" ("+_Symbol+")";
   IndicatorSetString(INDICATOR_SHORTNAME,titulo);
   refazer_painel=true;
   ReiniciarLeitura(0);
   indicador_pronto=EventSetMillisecondTimer(IntervaloCapturaMs);
   return indicador_pronto ? INIT_SUCCEEDED : INIT_FAILED;
  }

void OnDeinit(const int motivo)
  {
   EventKillTimer();
   if(prefixo!="") ObjectsDeleteAll(0,prefixo);
   ChartRedraw();
  }

int OnCalculate(const int rates_total,const int prev_calculated,const datetime &tempo[],
                const double &abertura[],const double &maxima[],const double &minima[],const double &fechamento[],
                const long &ticks[],const long &volume[],const int &spread[])
  {
   if(rates_total<=0) return 0;
   datetime recente=tempo[ArrayGetAsSeries(tempo) ? 0 : rates_total-1];
   if(prev_calculated==0 || recente!=barra_recente || rates_total!=barras || !serie_pronta)
     {
      ulong inicio=GetMicrosecondCount();
      datetime anterior=barra_recente;
      barra_recente=recente; barras=rates_total;
      serie_pronta=serie_grafico.Definir(tempo,barras,MaxCandles+4,_Period);
      tamanho_serie=serie_grafico.Quantidade();
      if(prev_calculated==0 || anterior<=0 || rates_total<prev_calculated) redesenhar_tudo=true;
      else
        {
         int novas=serie_grafico.Shift((long)anterior*1000);
         if(novas<0) redesenhar_tudo=true;
         else
           {
            // Uma barra pode sair da fotografia antes de sair da série do terminal.
            int borda=tamanho_serie-novas;
            for(int i=0;i<novas;i++) LimparBarra(i);
            for(int i=MathMax(0,borda);i<MathMin(barras,tamanho_serie+novas);i++) LimparBarra(i);
           }
        }
      Publicar();
      medida_serie.Somar(GetMicrosecondCount()-inicio);
     }
   return rates_total;
  }

void OnTimer()
  {
   if(!indicador_pronto) return;
   ulong inicio=GetMicrosecondCount(),agora=GetTickCount64();
   if(agora<proxima_captura) return;
   proxima_captura=agora+(ulong)IntervaloCapturaMs;
   terminal_online=(bool)TerminalInfoInteger(TERMINAL_CONNECTED);
   sincronizado=terminal_online && SymbolIsSynchronized(_Symbol);
   if(sincronizado && agora>=proximo_ambiente)
     {
      if(!AtualizarContexto()) return;
      proximo_ambiente=agora+1000;
     }
   long relogio=terminal_online ? (long)TimeTradeServer()*1000 : 0;
   if(relogio>0) sessao_agora_ms=relogio;
   MqlTick t;
   long alvo=sincronizado && SymbolInfoTick(_Symbol,t) ? t.time_msc : 0;
   cvd.FixarReset(alvo);
   ulong antes=GetMicrosecondCount();
   motor_captura.Atualizar(alvo,terminal_online,sincronizado,false,agora);
   medida_captura.Somar(GetMicrosecondCount()-antes);
   if(serie_pronta && (bool)SeriesInfoInteger(_Symbol,_Period,SERIES_SYNCHRONIZED))
      cvd.Processar(motor_captura,serie_grafico,calendario,relogio,alvo);
   else
      cvd.LerEvidencias(motor_captura,serie_grafico,calendario,alvo);
   if(confirmar_reset_ate>0 && agora>=confirmar_reset_ate)
     { confirmar_reset_ate=0; proximo_visual=0; }
   if(agora>=proximo_visual)
     {
      bool mudou=Publicar();
      DesenharPainelCvd();
      if(mudou || painel_alterado) AtualizarGraficoCvd();
      proximo_visual=agora+(ulong)AtualizacaoVisualMs;
     }
   medida_ciclo.Somar(GetMicrosecondCount()-inicio);
  }

bool ConfirmarResetCvd(ulong agora)
  {
   if(confirmar_reset_ate>agora) { confirmar_reset_ate=0; return true; }
   confirmar_reset_ate=agora+(ulong)ConfirmacaoResetMs;
   return false;
  }

void ZerarCvd()
  {
   ulong inicio=GetMicrosecondCount();
   MqlTick t;
   SDadosCvd d;
   cvd.Dados(d);
   long primeiro,ultimo;
   motor_captura.LimitesEstabilizados(primeiro,ultimo);
   long corte=TerminalInfoInteger(TERMINAL_CONNECTED) && SymbolIsSynchronized(_Symbol) &&
              SymbolInfoTick(_Symbol,t) ? t.time_msc : 0;
   if(corte>0) corte=MathMax(corte,MathMax(d.ultimo,d.fonte));
   cvd.ZerarAcumulador(ultimo,corte);
   medida_reset.Somar(GetMicrosecondCount()-inicio);
  }

void MudarModoCvd(bool ancora)
  {
   if(ancora) ancora_visual=(AncoraDeltaCvd)(((int)ancora_visual+1)%CVD_ANCORAS);
   else modo_visual=(ModoDeltaCvd)(((int)modo_visual+1)%4);
   MostrarDadosNativos();
   redesenhar_tudo=true;
  }

void OnChartEvent(const int id,const long &lparam,const double &dparam,const string &sparam)
  {
   if(!indicador_pronto || !ExibirPainel) return;
   if(id==CHARTEVENT_CHART_CHANGE)
     { refazer_painel=true; proximo_visual=0; return; }
   if(id!=CHARTEVENT_OBJECT_CLICK || StringFind(sparam,prefixo)!=0) return;
   string acao=StringSubstr(sparam,StringLen(prefixo));
   ObjectSetInteger(0,sparam,OBJPROP_STATE,false);
   if(acao!="reset") confirmar_reset_ate=0;
   if(acao=="reset")
     {
      if(ConfirmarResetCvd(GetTickCount64())) ZerarCvd();
     }
   else if(acao=="relatorio") RelatorioCvd();
   else if(acao=="modo") MudarModoCvd(false);
   else if(acao=="ancora") MudarModoCvd(true);
   else if(acao=="minimizar") { minimizado=!minimizado; refazer_painel=true; }
   else if(acao=="pagina" && painel.paginas>1) pagina_painel=(pagina_painel+1)%painel.paginas;
   Publicar();
   DesenharPainelCvd();
   AtualizarGraficoCvd();
  }

