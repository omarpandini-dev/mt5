#property version "1.08"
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

const string VersaoCvd="1.08";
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
CSessoesCvd calendario;
ConfigFluxo captura;
PropriedadesFluxo contrato;
MedicaoFluxo medida_captura,medida_buffers,medida_painel,medida_ciclo,medida_serie;
string prefixo,titulo,servidor,empresa;
long sessao_agora_ms;
ulong proximo_visual,proximo_ambiente,proxima_captura;
datetime inicio_local;
int barras,tamanho_serie,subjanela_cvd=-1;
long primeira_publicada;
datetime barra_recente;
bool indicador_pronto,redesenhar_tudo,refazer_painel,minimizado,serie_pronta,terminal_online,sincronizado;
ModoDeltaCvd modo_visual;
AncoraDeltaCvd ancora_visual;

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
   for(int i=0;i<26;i++)
     {
      PlotIndexSetDouble(i,PLOT_EMPTY_VALUE,EMPTY_VALUE);
      if(i>=19) PlotIndexSetInteger(i,PLOT_SHOW_DATA,false);
     }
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

   bool parcial=ParcialCvd(c);
   if(modo_visual==CVD_LINHA)
     {
      SPontoCvd p=c.cvd[ancora_visual];
      if(fonte_atual && MostrarLinhaCvd(c,ancora_visual,ExibirParciais) && !(ancora_visual==POR_SESSAO && c.ponta_dividida))
        {
         long faixa=ancora_visual==POR_SESSAO ? c.segmento+(c.sessao/CVD_DIA) : c.segmento;
         if(faixa%2==0) g_cvd_a[i]=p.fechamento; else g_cvd_b[i]=p.fechamento;
         if(ExibirParciais && p.parcial) g_marca[i]=p.fechamento;
        }
      else if(p.fechou && ExibirInterrupcoes && (c.quebra || c.lacuna || c.revisao || c.ponta_dividida))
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

void Publicar()
  {
   if(!serie_pronta || barras<=0 || ArraySize(b_delta)!=barras) return;
   ulong inicio=GetMicrosecondCount();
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
   SDadosCvd d;
   cvd.Dados(d);
   bool fonte_ok=d.estado!=OFDesconectado && d.estado!=OFSincronizando && d.estado!=OFDesatualizado &&
                 d.estado!=OFNaoConfirmado && d.estado!=OFRecuperando && d.estado!=OFErro;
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
   if(SessaoManual)
     {
      int de1,ate1,de2,ate2;
      if(DiasManuais<1 || DiasManuais>127 || !LerIntervalo(IntervaloManual1,de1,ate1) || de1<0 ||
         !LerIntervalo(IntervaloManual2,de2,ate2)) return false;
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
      if(!LerIntervalo(IntervaloEspecial1,de1,ate1) || !LerIntervalo(IntervaloEspecial2,de2,ate2)) return false;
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

string MedidaCvd(const SRazaoFluxo &valor,string unidade="")
  { return valor.disponivel ? DoubleToString(valor.valor,2)+unidade : "N/D"; }

string FonteSessaoTexto(const SSessaoCvd &s)
  {
   if(s.fonte==CvdSessaoManual) return "manual";
   if(s.fonte==CvdSessaoTerminal) return "grade semanal do terminal";
   return "indisponível";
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

void ObjetoPainel(string sufixo,ENUM_OBJECT tipo,int x,int y,int w,int h,string texto,color tinta)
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
      ObjectSetInteger(0,nome,OBJPROP_FONTSIZE,tipo==OBJ_BUTTON ? 8 : 9);
      ObjectSetInteger(0,nome,OBJPROP_ZORDER,tipo==OBJ_BUTTON ? 2 : 0);
     }
   ObjectSetInteger(0,nome,OBJPROP_XDISTANCE,x);
   ObjectSetInteger(0,nome,OBJPROP_YDISTANCE,y);
   if(tipo!=OBJ_LABEL)
     {
      ObjectSetInteger(0,nome,OBJPROP_XSIZE,w);
      ObjectSetInteger(0,nome,OBJPROP_YSIZE,h);
     }
   ObjectSetInteger(0,nome,OBJPROP_COLOR,tinta);
   if(tipo!=OBJ_RECTANGLE_LABEL) ObjectSetString(0,nome,OBJPROP_TEXT,texto);
  }

string CortarPainel(string s,int largura)
  {
   uint w=0,h=0;
   if(TextGetSize(s,w,h) && (int)w<=largura && StringLen(s)<=62) return s;
   int n=MathMin(StringLen(s),62);
   while(n>1)
     {
      string t=StringSubstr(s,0,--n)+"…";
      if(!TextGetSize(t,w,h) || (int)w<=largura) return t;
     }
   return "";
  }

void DesenharPainelCvd()
  {
   if(!ExibirPainel || ChartID()==0) return;
   int destino=ChartWindowFind(0,titulo);
   if(destino<1) return;
   ulong inicio=GetMicrosecondCount();
   if(subjanela_cvd!=destino) { subjanela_cvd=destino; refazer_painel=true; }
   int w=LarguraPainelCvd((int)ChartGetInteger(0,CHART_WIDTH_IN_PIXELS));
   int h=(int)ChartGetInteger(0,CHART_HEIGHT_IN_PIXELS,subjanela_cvd);
   bool compacto=w<370;
   int colunas=MathMax(1,MathMin(5,(w-8)/61));
   int altura_botoes=((5+colunas-1)/colunas)*20;
   int linhas=minimizado ? 0 : MathMax(0,MathMin(8,(h-53-altura_botoes)/16));
   int topo=31+altura_botoes;
   ObjetoPainel("fundo",OBJ_RECTANGLE_LABEL,6,5,w,topo+linhas*16-4,"",C'11,17,28');
   TextSetFont("Segoe UI",-90,FW_NORMAL);
   ObjetoPainel("titulo",OBJ_LABEL,12,8,0,0,CortarPainel(NomeCvd+" "+VersaoCvd+"  "+_Symbol+" "+EnumToString(_Period),w-12),C'241,245,249');
   string chaves[5]={"reset","relatorio","modo","ancora","minimizar"};
   string textos[5]={"RESET",colunas==5 ? "RELATÓRIO" : "REL.",ModosCvd[modo_visual],AncorasCvd[ancora_visual],minimizado ? "Expandir" : (w>=420 ? "Minimizar" : "Min.")};
   int bw=MathMax(1,(w-10)/colunas);
   for(int i=0;i<5;i++)
     {
      ObjetoPainel(chaves[i],OBJ_BUTTON,11+(i%colunas)*bw,26+(i/colunas)*20,bw-2,18,textos[i],C'241,245,249');
     }

   SDadosCvd d;
   SCandleCvd c;
   SSessaoCvd s;
   SSaldoCvd saldo;
   cvd.Dados(d);
   CandleAtual(c);
   SelecionarSessao(s,saldo);
   if(ancora_visual!=POR_SESSAO) cvd.Saldo(ancora_visual,saldo);
   string rotulos[8];
   rotulos[0]=(compacto ? "Δ " : "Delta ")+MedidaCvd(c.Delta())+"  ·  "+MedidaCvd(c.totais.DeltaPct(),"%")+"  ·  CVD "+SaldoTexto(saldo);
   rotulos[1]="C "+(c.totais.negocios>0 || c.cobertura==CvdVazio ? DoubleToString(c.totais.compra,2)+"  V "+DoubleToString(c.totais.venda,2)+"  sem lado "+DoubleToString(c.totais.SemClassificacao(),2) : "N/D  V N/D  sem lado N/D");
   rotulos[2]=EstadosCvd[c.estado]+"  ·  "+CoberturasCvd[c.cobertura]+"  ·  classe "+MedidaCvd(c.totais.CoberturaVolume(),"%");
   rotulos[3]="Sessão "+HoraCvd(s.inicio)+(s.inicio>0 ? (s.negociando ? "  aberta" : "  fora do intervalo") : "");
   rotulos[4]="Segmento "+(string)d.segmento+"  ·  "+(string)(int)Estabilizacao+" ms  ·  perdas "+(string)d.perdidos;
   rotulos[5]="Dados "+HoraCvd(d.primeiro)+"  ·  estabilizado "+HoraCvd(d.fronteira);
   rotulos[6]=NomeFluxo(d.estado);
   rotulos[7]="Pendentes "+(string)d.pendentes+"  ·  interrupções "+(string)d.interrupcoes+"  ·  revisões "+(string)d.inclusoes;
   if(s.inicio==0) rotulos[3]="Sessão N/D · confira a grade do contrato";
   if(!serie_pronta) rotulos[6]="SÉRIE DO GRÁFICO INDISPONÍVEL";
   if(d.aguardando_reset) rotulos[6]="RESET · aguardando timestamp de mercado";
   for(int i=0;i<8;i++)
     {
      string nome="linha"+(string)i;
      if(i<linhas)
         ObjetoPainel(nome,OBJ_LABEL,12,topo+i*16-1,0,0,CortarPainel(rotulos[i],w-12),
                     (i==2 && ParcialCvd(c)) ? C'250,204,21' : (i==0 ? C'241,245,249' : C'148,163,184'));
      else if(refazer_painel) ObjectDelete(0,prefixo+nome);
     }
   refazer_painel=false;
   medida_painel.Somar(GetMicrosecondCount()-inicio);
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
   SSessaoCvd s;
   SSaldoCvd ss,segmento,reset;
   SelecionarSessao(s,ss);
   cvd.Saldo(POR_SEGMENTO,segmento);
   cvd.Saldo(DESDE_RESET,reset);
   int validos=0,parciais=0,indisponiveis=0;
   SCandleCvd linha;
   for(long i=cvd.Primeiro();i<=cvd.Ultimo();i++)
      if(cvd.Consultar(i,linha))
        {
         if(!Compativel(linha) || linha.cobertura==CvdAquecendo) indisponiveis++;
         else if(ParcialCvd(linha) || linha.estado!=CvdEstabilizado) parciais++;
         else validos++;
        }
   int fora_da_retencao=MathMax(0,tamanho_serie-validos-parciais-indisponiveis);
   PrintFormat("%s %s | %s · %s | %s / %s | %s | MT5 %d | %s/%s",NomeCvd,VersaoCvd,_Symbol,
               EnumToString(_Period),empresa,servidor,EnumToString((ENUM_ACCOUNT_TRADE_MODE)AccountInfoInteger(ACCOUNT_TRADE_MODE)),
               (int)TerminalInfoInteger(TERMINAL_BUILD),ModosCvd[modo_visual],AncorasCvd[ancora_visual]);
   PrintFormat("CVD | sessão %s (%s) até %s | estado %s | excluídos anteriores %s | sem sessão %I64d | primeiro da sessão %s | registros da sessão %s",
               TextoMscCvd(s.inicio),FonteSessaoTexto(s),TextoMscCvd(s.fim),s.negociando ? "em intervalo" : "fora do intervalo ou N/D",
               s.inicio>0 ? (string)(ss.id==s.inicio ? d.excluidos_sessao : d.processados) : "N/D",d.sem_sessao,
               TextoMscCvd(ss.primeiro),ss.id>0 ? (string)d.vistos_sessao : "N/D");
   PrintFormat("CVD | coleta local %s | modo observado, histórico separado indisponível | base do motor %s | primeiro %s | último %s | da fronteira de base %I64d | RESET geração %I64d, corte %s, excluídos %I64d",
               TimeToString(inicio_local,TIME_DATE|TIME_SECONDS),TextoMscCvd(motor_captura.transicao),TextoMscCvd(d.primeiro),
               TextoMscCvd(d.ultimo),d.da_base,d.geracao,TextoMscCvd(d.marco_reset),d.antes_reset);
   PrintFormat("CVD | origem de cobertura %s | fronteira captura %s / consumo %s | %s | segmento %I64d | anterior %I64d | ID %I64d | processados %I64d | pendentes %I64d | perdas %I64d [%I64d,%I64d] | sem candle %I64d",
               TextoMscCvd(d.origem),TextoMscCvd(d.fonte),TextoMscCvd(d.fronteira),NomeFluxo(d.estado),d.segmento,
               d.segmento_anterior,d.id,d.processados,d.pendentes,d.perdidos,d.perda_id_de,d.perda_id_ate,d.sem_candle);
   PrintFormat("CVD | registros válidos %I64d | inválidos %I64d | tick size %g | tamanho do contrato %g | vencimento %s",
               d.validos,d.invalidos,contrato.grade,contrato.contrato,TextoMscCvd((long)contrato.vencimento*1000));
   bool tem_total=c.totais.negocios>0 || c.cobertura==CvdVazio;
   PrintFormat("CVD | candle %s | %s · %s · classificação %s (%s do volume) | Δ %s · %s | compra %s | venda %s | sem lado %s | negócios %s",
               TextoMscCvd(c.inicio),EstadosCvd[c.estado],CoberturasCvd[c.cobertura],ClassesCvd[c.classificacao],
               MedidaCvd(c.totais.CoberturaVolume(),"%"),MedidaCvd(c.Delta()),MedidaCvd(c.totais.DeltaPct(),"%"),
               tem_total ? DoubleToString(c.totais.compra,2) : "N/D",tem_total ? DoubleToString(c.totais.venda,2) : "N/D",
               tem_total ? DoubleToString(c.totais.SemClassificacao(),2) : "N/D",tem_total ? (string)c.totais.negocios : "N/D");
   PrintFormat("CVD | sessão %s | segmento %s | RESET %s | válidos %d | parciais/em formação %d | N/D retidos %d | sem registro na série limitada %d",
               SaldoTexto(ss,true),SaldoTexto(segmento),SaldoTexto(reset),validos,parciais,indisponiveis,fora_da_retencao);
   InclusaoTardiaFluxo e;
   LacunaFluxo lacuna;
   cvd.UltimaEvidencia(e);
   cvd.UltimaLacuna(lacuna);
   PrintFormat("CVD | interrupções %I64d | faixa %s a %s | última interrupção da fonte no segmento %I64d · %s · detectada local %s | evidências tardias %I64d | perdidas %I64d",
               d.interrupcoes,TextoMscCvd(d.lacuna_de),TextoMscCvd(d.lacuna_ate),lacuna.segmento,lacuna.motivo,
               lacuna.detectada_local>0 ? TimeToString(lacuna.detectada_local,TIME_DATE|TIME_SECONDS) : "N/D",d.inclusoes,d.evidencias_perdidas);
   if(e.id>0)
     {
      SSessaoCvd origem;
      calendario.Resolver(e.msc,true,origem);
      SIntervaloFluxo afetado={};
      bool tem_candle=serie_grafico.Candle(e.msc,afetado);
      PrintFormat("CVD | evidência %I64d · segmento %I64d | negócio %s | faixa %s a %s | candle %s | sessão %s | geração RESET %I64d",
                  e.id,e.segmento,TextoMscCvd(e.msc),TextoMscCvd(e.de),TextoMscCvd(e.ate),
                  TextoMscCvd(tem_candle ? afetado.inicio : 0),TextoMscCvd(origem.inicio),d.geracao);
     }
   SMedicoesCvd m;
   cvd.Medicoes(m);
   RelatarTempoCvd("captura",medida_captura); RelatarTempoCvd("leitura do consumidor",m.leitura);
   RelatarTempoCvd("associação aos candles",m.candles); RelatarTempoCvd("Delta",m.delta);
   RelatarTempoCvd("acumuladores CVD",m.cvd); RelatarTempoCvd("troca de sessão",m.sessao);
   RelatarTempoCvd("troca de segmento",m.segmento); RelatarTempoCvd("lote",m.lote);
   RelatarTempoCvd("série do gráfico",medida_serie); RelatarTempoCvd("buffers",medida_buffers);
   RelatarTempoCvd("painel",medida_painel); RelatarTempoCvd("ciclo do timer",medida_ciclo);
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
      AncoraInicial>=CVD_ANCORAS) return INIT_PARAMETERS_INCORRECT;
   captura.inicial=2048; captura.maximo=32768; captura.sobreposicao_ms=2000; captura.bloco_ms=30000;
   captura.buffer=BufferNegocios; captura.orcamento_ms=10; captura.estabilizacao_ms=(int)Estabilizacao;
   captura.minutos=0;
   contrato.Consultar(_Symbol);
   if(!MontarSessao() || !captura.Valida()) return INIT_PARAMETERS_INCORRECT;
   if(!ConfigurarPlots() || !motor_captura.Configurar(captura,contrato) ||
      !cvd.Configurar(contrato,_Period,MaxCandles,MinClassificadoVolume,MinClassificadoNegocios))
      return INIT_FAILED;
   if(InicializacaoHistorica)
      Print("WDO CVD DELTA PRO | histórico inicial indisponível pela interface auditada. Coleta observada ativa.");
   servidor=AccountInfoString(ACCOUNT_SERVER); empresa=AccountInfoString(ACCOUNT_COMPANY);
   modo_visual=ModoInicial; ancora_visual=AncoraInicial;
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
   titulo=NomeCvd+" "+VersaoCvd+" ("+_Symbol+") "+StringSubstr(prefixo,8);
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
      cvd.Processar(motor_captura,serie_grafico,calendario,relogio);
   if(agora>=proximo_visual)
     {
      Publicar();
      DesenharPainelCvd();
      ChartRedraw();
      proximo_visual=agora+(ulong)AtualizacaoVisualMs;
     }
   medida_ciclo.Somar(GetMicrosecondCount()-inicio);
  }

void OnChartEvent(const int id,const long &lparam,const double &dparam,const string &sparam)
  {
   if(!indicador_pronto || !ExibirPainel) return;
   if(id==CHARTEVENT_CHART_CHANGE)
     { refazer_painel=true; proximo_visual=0; return; }
   if(id!=CHARTEVENT_OBJECT_CLICK || StringFind(sparam,prefixo)!=0) return;
   string acao=StringSubstr(sparam,StringLen(prefixo));
   ObjectSetInteger(0,sparam,OBJPROP_STATE,false);
   if(acao=="reset")
     {
      MqlTick t;
      SDadosCvd d;
      cvd.Dados(d);
      long corte=terminal_online && sincronizado && SymbolInfoTick(_Symbol,t) ? t.time_msc : 0;
      if(corte>0) corte=MathMax(corte,MathMax(d.ultimo,d.fonte));
      ReiniciarLeitura(corte,corte<=0);
     }
   else if(acao=="relatorio") RelatorioCvd();
   else if(acao=="modo") { modo_visual=(ModoDeltaCvd)(((int)modo_visual+1)%4); redesenhar_tudo=true; }
   else if(acao=="ancora") { ancora_visual=(AncoraDeltaCvd)(((int)ancora_visual+1)%CVD_ANCORAS); redesenhar_tudo=true; }
   else if(acao=="minimizar") { minimizado=!minimizado; refazer_painel=true; }
   Publicar();
   DesenharPainelCvd();
   ChartRedraw();
  }

