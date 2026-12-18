#property version "1.09"
#property description "Potenciais absorções a partir de negócios estabilizados."
#property indicator_chart_window
#property indicator_buffers 15
#property indicator_plots 15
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

#include "AbsorptionEngine.mqh"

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

#define AB_BARRAS 2000
#define AB_LINHAS 14
#define AB_BOTOES 6

struct SAbsBarra
  {
   int qtd,ultimo_slot;
   long ultimo_id;
   bool buy,sell;
  };

COrderFlowEngine origem_abs;
CAbsorptionEngine detector_abs;
PropriedadesFluxo contrato_abs;
SAbsConfig parametros;
MedicaoFluxo tempo_captura,tempo_buffers,tempo_visual,tempo_redesenho,tempo_ciclo;
double bCompra[],bVenda[],bPreco[],bVolume[],bDelta[],bDeltaPct[],bRelativo[],bConcentracao[],bAmplitude[],bEstado[],bQualidade[],bQuantidade[],bId[],bMercado[],bCobertura[];
SAbsBarra barras[AB_BARRAS];
datetime barras_publicadas[500],provas[AB_BARRAS];
int publicadas_n,provas_de,provas_n,nbar;
datetime abertura_atual;
long revisao_publicada=-1,revisao_marcadores=-1,frente_contigua,de_contiguo,frente_projetada;
long tardias_vistas,perda_evidencia_vista,perda_vista,segmento_visto,geracao_vista;
ulong ultima_captura,ultima_visual,confirma_ate;
bool indicador_abs_pronto,coletou,diminuido;
int aba,pagina,digitos;
string prefixo;
long ids_marcadores[500];
EstadoAbsorcao estados_marcadores[500];
QualidadeAbsorcao qualidades_marcadores[500];
int largura_anterior=-1,altura_anterior=-1,linhas_anteriores=-1,botoes_anteriores=-1;
string textos_linhas[AB_LINHAS],textos_botoes[AB_BOTOES];

const color fundo_abs=C'11,17,28',fundo_controle=C'19,29,43',borda_abs=C'51,65,85';
const color texto_abs=C'241,245,249',secundario_abs=C'148,163,184',info_abs=C'56,189,248';
const color compra_abs=C'34,197,94',venda_abs=C'239,68,68',atencao_abs=C'250,204,21';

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
   return StringFormat("N/D [%I64d–%I64d]",m.progresso_min,m.progresso_max);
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
   for(int i=0;i<15;i++) PlotIndexSetDouble(i,PLOT_EMPTY_VALUE,EMPTY_VALUE);
   return true;
  }
void LimparBuffers()
  {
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
void PublicarBuffers()
  {
   if(nbar<=0 || revisao_publicada==detector_abs.Revisao()) return;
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
      if(barras[desloc].qtd++==0) barras_publicadas[publicadas_n++]=iTime(_Symbol,_Period,desloc);
      if(e.origem.passivo==Comprador) barras[desloc].buy=true; else barras[desloc].sell=true;
      if(e.id>barras[desloc].ultimo_id) { barras[desloc].ultimo_id=e.id; barras[desloc].ultimo_slot=i; }
     }
   for(int i=0;i<publicadas_n;i++)
     {
      int desloc=BarraAbs(barras_publicadas[i],true);
      if(desloc<0 || !detector_abs.Evento(barras[desloc].ultimo_slot,e)) continue;
      SAbsMetricas m=e.origem;
      int pos=nbar-1-desloc;
      double zero=bCobertura[pos]==1 ? 0 : EMPTY_VALUE;
      bCompra[pos]=barras[desloc].buy ? 1 : zero;
      bVenda[pos]=barras[desloc].sell ? 1 : zero;
      bPreco[pos]=PrecoDoIndice(m.principal,contrato_abs.grade); bVolume[pos]=m.volume_agressor;
      bDelta[pos]=m.janela.totais.Delta(); bDeltaPct[pos]=m.janela.totais.DeltaPct().valor;
      bRelativo[pos]=m.relativo.valor; bConcentracao[pos]=m.concentracao.valor; bAmplitude[pos]=(double)m.amplitude;
      bEstado[pos]=e.estado; bQualidade[pos]=e.qualidade; bQuantidade[pos]=barras[desloc].qtd;
      bId[pos]=(double)e.id; bMercado[pos]=(double)e.disponivel;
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
bool Marcadores()
  {
   if(!ExibirMarcadores || revisao_marcadores==detector_abs.Revisao()) return false;
   bool alterou=false,falhou=false;
   SAbsEvento e;
   for(int i=0;detector_abs.Evento(i,e);i++)
     {
      string nome=prefixo+"ev"+IntegerToString(i);
      bool novo=ids_marcadores[i]!=e.id;
      if(!novo && estados_marcadores[i]==e.estado && qualidades_marcadores[i]==e.qualidade) continue;
      if(novo)
        {
         if(ids_marcadores[i]!=0) ObjectDelete(0,nome);
         ids_marcadores[i]=0;
         if(!ObjectCreate(0,nome,OBJ_ARROW,0,(datetime)(e.disponivel/1000),PrecoDoIndice(e.origem.principal,contrato_abs.grade)))
           { falhou=true; continue; }
         ObjectSetInteger(0,nome,OBJPROP_ARROWCODE,159);
         ObjectSetInteger(0,nome,OBJPROP_ANCHOR,ANCHOR_CENTER);
         ObjectSetInteger(0,nome,OBJPROP_SELECTABLE,false);
         ObjectSetInteger(0,nome,OBJPROP_HIDDEN,true);
         ObjectSetInteger(0,nome,OBJPROP_WIDTH,2);
         detector_abs.Apresentado(i,e.id,TimeLocal());
        }
      ObjectSetInteger(0,nome,OBJPROP_COLOR,e.qualidade!=AbsObservada ? atencao_abs :
                       (e.origem.passivo==Comprador ? compra_abs : venda_abs));
      ObjectSetString(0,nome,OBJPROP_TOOLTIP,DetalhesEvento(e));
      ids_marcadores[i]=e.id; estados_marcadores[i]=e.estado; qualidades_marcadores[i]=e.qualidade;
      alterou=true;
     }
   if(!falhou) revisao_marcadores=detector_abs.Revisao();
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
   return (m.checados&bit)==0 ? "N/D" : ((m.bloqueios&bit)!=0 ? "Bloqueado" : "OK");
  }
string ItemAbs(const SAbsMetricas &m,int i,string detalhe="")
  { return NomeMotivoAbs(i)+"  "+SituacaoAbs(m,i)+(detalhe=="" ? "" : "  |  "+detalhe); }

int LinhasPainel(string &linhas[])
  {
   SAbsMetricas m;
   SAbsDados d;
   detector_abs.Metricas(m); detector_abs.Dados(d);
   SFlowTotals t=m.janela.totais;
   string volume=m.janela.qualidade.ate>0 ? NumAbs(t.compra,0)+" / "+NumAbs(t.venda,0) : "N/D";
   if(aba==0)
     {
      linhas[0]=StringFormat("%s  %s  |  %ds  |  segmento %I64d",_Symbol,EnumToString(_Period),parametros.janela,d.segmento);
      linhas[1]=NomeAgregacao(m.janela.qualidade.temporal)+"  |  "+EnumToString(origem_abs.qualidade.estado);
      linhas[2]="BUY / SELL "+volume+"  |  classif. "+RazaoTextoAbs(t.CoberturaVolume(),1)+"%";
      linhas[3]="Delta "+RazaoTextoAbs(m.janela.DeltaObservado())+"  |  "+RazaoTextoAbs(t.DeltaPct())+"%";
      linhas[4]=StringFormat("Volume relativo %s  |  referência %d/%d",RelTextoAbs(m.relativo),m.referencia.amostras,parametros.amostras);
      linhas[5]="Amplitude "+(m.tem_amplitude ? IntegerToString(m.amplitude) : "N/D")+" t  |  progresso "+ProgressoAbs(m);
      linhas[6]="Preço "+PrecoAbs(m.principal)+"  |  concentração "+RazaoTextoAbs(m.concentracao)+"%";
      linhas[7]=m.tem_persistencia ? StringFormat("Agressor %s  |  %d horários na faixa%s",
                 LadoAbs(m.agressor),m.timestamps_regiao,m.bloco ? "  |  em bloco" : "") : "Persistência  N/D";
      linhas[8]="Eficiência "+RazaoTextoAbs(m.por_tick,1)+" / "+RazaoTextoAbs(m.por_progresso,1)+" vol./tick";
      linhas[9]=StringFormat("Ativos %d  |  perdas %I64d  |  evidências N/D %I64d",d.ativos,d.perdidos,d.evidencias_indisponiveis);
      linhas[10]="Bloqueios  "+FalhasAbs(m.bloqueios);
      SAbsEvento e;
      if(detector_abs.Ultimo(e))
         linhas[11]=StringFormat("Último #%I64d  %s/%s  |  %s",e.id,LadoAbs(e.origem.agressor),LadoAbs(e.origem.passivo),NomeEstadoAbs(e.estado));
      else linhas[11]="Nenhum candidato";
      return 12;
     }
   if(aba==1)
     {
      linhas[0]=ItemAbs(m,AbJanela,NomeAgregacao(m.janela.qualidade.temporal));
      linhas[1]=ItemAbs(m,AbClassificacao,RazaoTextoAbs(t.CoberturaVolume(),1)+"% / ≥"+NumAbs(parametros.classificacao,1)+"%");
      linhas[2]=ItemAbs(m,AbReferencia,IntegerToString(m.referencia.amostras)+"/"+IntegerToString(parametros.amostras)+"  "+EstadoRelAbs(m.relativo));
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
      linhas[13]=m.bloqueios==0 && m.janela.qualidade.ate>0 ? "Filtros atendidos na janela" : "Sem novo candidato";
      return 14;
     }

   int n=1;
   linhas[0]=StringFormat("Ativos %d | retidos %d | gerados C/V %I64d/%I64d",d.ativos,d.retidos,d.candidatos_buy,d.candidatos_sell);
   long teto=LONG_MAX;
   while(n<AB_LINHAS)
     {
      SAbsEvento e,escolhido={};
      for(int i=0;detector_abs.Evento(i,e);i++)
         if(e.id<teto && e.id>escolhido.id) escolhido=e;
      if(escolhido.id==0) break;
      teto=escolhido.id;
      linhas[n++]=StringFormat("#%I64d %s/%s  %s  %s  %s",escolhido.id,LadoAbs(escolhido.origem.agressor),
                             LadoAbs(escolhido.origem.passivo),PrecoAbs(escolhido.origem.principal),
                             HoraAbs(escolhido.disponivel),NomeEstadoAbs(escolhido.estado));
     }
   return n;
  }

void GeometriaAbs(string nome,ENUM_OBJECT tipo,int x,int y,int w,int h)
  {
   ObjectCreate(0,nome,tipo,0,0,0);
   ObjectSetInteger(0,nome,OBJPROP_CORNER,CORNER_LEFT_UPPER);
   ObjectSetInteger(0,nome,OBJPROP_XDISTANCE,x);
   ObjectSetInteger(0,nome,OBJPROP_YDISTANCE,y);
   ObjectSetInteger(0,nome,OBJPROP_HIDDEN,true);
   ObjectSetInteger(0,nome,OBJPROP_SELECTABLE,false);
   if(tipo==OBJ_LABEL)
     {
      ObjectSetInteger(0,nome,OBJPROP_FONTSIZE,9);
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
bool Painel(ulong agora)
  {
   if(!ExibirPainel) return false;
   string linhas[AB_LINHAS];
   int quantidade=diminuido ? 0 : LinhasPainel(linhas);
   int largura=(int)MathMin(500,ChartGetInteger(0,CHART_WIDTH_IN_PIXELS)-14);
   int altura=(int)ChartGetInteger(0,CHART_HEIGHT_IN_PIXELS,0);
   int dpi=(int)MathMax(96,TerminalInfoInteger(TERMINAL_SCREEN_DPI));
   int passo=(int)MathCeil(18.0*dpi/96);
   int bt_alt=passo+3,bt_w=(int)MathCeil(74.0*dpi/96);
   bool reduzido=largura<6*bt_w+20;
   int colunas=MathMax(1,(largura-16)/bt_w);
   int botoes=diminuido ? 1 : AB_BOTOES;
   int filas=(botoes+colunas-1)/colunas;
   if(altura<2*passo+filas*bt_alt+14)
     {
      botoes=2; filas=(botoes+colunas-1)/colunas;
      quantidade=0;
     }
   if(altura<2*passo+filas*bt_alt+14 || largura<bt_w+16)
     {
      if(largura_anterior!=-1) ObjectsDeleteAll(0,prefixo+"p");
      largura_anterior=-1;
      return false;
     }
   int visiveis=MathMax(0,MathMin(quantidade,(altura-2*passo-filas*bt_alt-14)/passo));
   int paginas=visiveis>0 ? (quantidade+visiveis-1)/visiveis : 1;
   if(pagina>=paginas) pagina=0;
   bool layout=largura!=largura_anterior || altura!=altura_anterior ||
               visiveis!=linhas_anteriores || botoes!=botoes_anteriores;
   if(layout)
     {
      for(int i=visiveis;i<linhas_anteriores;i++) ObjectDelete(0,prefixo+"pl"+IntegerToString(i));
      for(int i=botoes;i<botoes_anteriores;i++) ObjectDelete(0,prefixo+"pb"+IntegerToString(i));
      GeometriaAbs(prefixo+"pf",OBJ_RECTANGLE_LABEL,6,5,largura,2*passo+visiveis*passo+filas*bt_alt+3);
      GeometriaAbs(prefixo+"pt",OBJ_LABEL,15,9,0,0);
      ObjectSetInteger(0,prefixo+"pt",OBJPROP_COLOR,info_abs);
      ObjectSetString(0,prefixo+"pt",OBJPROP_TEXT,reduzido ? "ABSORPTION 1.09" : "WDO ABSORPTION ENGINE 1.09");
      for(int i=0;i<visiveis;i++)
        {
         GeometriaAbs(prefixo+"pl"+IntegerToString(i),OBJ_LABEL,15,12+passo*(i+1),0,0);
         textos_linhas[i]="";
        }
      for(int i=0;i<botoes;i++)
        {
         GeometriaAbs(prefixo+"pb"+IntegerToString(i),OBJ_BUTTON,14+(i%colunas)*bt_w,
                       12+passo*(visiveis+1)+(i/colunas)*bt_alt,bt_w-4,bt_alt-3);
         textos_botoes[i]="";
        }
      largura_anterior=largura; altura_anterior=altura; linhas_anteriores=visiveis; botoes_anteriores=botoes;
     }
   string nomes[AB_BOTOES];
   nomes[0]=diminuido ? "Restaurar" : (botoes==2 ? "Relatório" : (confirma_ate>agora ? "Confirmar" : "Zerar"));
   nomes[1]=botoes==2 ? (diminuido ? "Restaurar" : "Minimizar") : "Relatório";
   nomes[2]="Janela "+IntegerToString(parametros.janela)+"s";
   nomes[3]=aba==0 ? "Critérios" : (aba==1 ? "Eventos" : "Resumo");
   nomes[4]=StringFormat("%d/%d",pagina+1,paginas);
   nomes[5]="Minimizar";
   bool mudou=layout;
   for(int i=0;i<botoes;i++)
      if(TextoPainelAbs(prefixo+"pb"+IntegerToString(i),nomes[i],textos_botoes[i])) mudou=true;
   for(int i=0;i<visiveis;i++)
     {
      int j=pagina*visiveis+i;
      string completa=j<quantidade ? linhas[j] : "";
      int caracteres=(int)((largura-26)/(6.9*dpi/96));
      string texto=StringLen(completa)>caracteres ? StringSubstr(completa,0,MathMax(1,caracteres-1))+"…" : completa;
      string nome=prefixo+"pl"+IntegerToString(i);
      if(TextoPainelAbs(nome,texto,textos_linhas[i],i==0 ? info_abs : texto_abs))
        { ObjectSetString(0,nome,OBJPROP_TOOLTIP,completa); mudou=true; }
     }
   return mudou;
  }
void MedirRelatorio(string etapa,const MedicaoFluxo &medida)
  {
   PrintFormat("%s | n=%I64u média %.3f ms P50≤%.3f P95≤%.3f P99≤%.3f pico %.3f",
               etapa,medida.vezes,medida.Media()/1000,medida.TetoPercentil(50)/1000.0,
               medida.TetoPercentil(95)/1000.0,medida.TetoPercentil(99)/1000.0,medida.pico/1000.0);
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
   PrintFormat("WDO ABSORPTION ENGINE 1.09 | %s | %s | %s | build %d | %s %s",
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
   PrintFormat("Eventos C/V %I64d/%I64d | em acompanhamento %d | resposta %I64d continuação %I64d indeterminada %I64d sem desfecho %I64d invalidado %I64d encerrado %I64d",
               d.candidatos_buy,d.candidatos_sell,d.ativos,d.respostas,d.continuacoes,d.indeterminadas,d.sem_desfecho,d.invalidados,d.encerrados);
   PrintFormat("Deduplicação | ativo %I64d | rearme %I64d | retidos %d descartes %I64d saturações %I64d sobrescritas auxiliares %I64d",
               d.bloqueios[AbAtivo],d.bloqueios[AbRearme],d.retidos,d.removidos,d.saturacoes,d.limite_aux);
   for(int i=0;i<FA_JANELAS;i++)
     {
      SWindowFlow janela;
      if(detector_abs.Janela(i,janela))
         PrintFormat("Janela %ds | %s | negócios %d | volume %s | Delta %s",
                     janela.segundos,NomeAgregacao(janela.qualidade.temporal),janela.totais.negocios,
                     janela.qualidade.ate>0 ? NumAbs(janela.totais.Total()) : "N/D",RazaoTextoAbs(janela.DeltaObservado()));
     }
   long teto=LONG_MAX;
   for(int n=0;n<8;n++)
     {
      SAbsEvento e,ultimo={};
      for(int i=0;detector_abs.Evento(i,e);i++) if(e.id<teto && e.id>ultimo.id) ultimo=e;
      if(ultimo.id==0) break;
      teto=ultimo.id;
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
     }
   MedirRelatorio("Captura",tempo_captura); MedirRelatorio("Leitura",p.leitura);
   MedirRelatorio("Agregação",p.agregacao); MedirRelatorio("Avaliação",p.avaliacao);
   MedirRelatorio("Eventos/observação",p.eventos); MedirRelatorio("Evidências",p.evidencias);
   MedirRelatorio("Buffers",tempo_buffers); MedirRelatorio("Objetos/painel",tempo_visual);
   MedirRelatorio("Solicitação de redesenho",tempo_redesenho); MedirRelatorio("Ciclo completo",tempo_ciclo);
   PrintFormat("Memória estimada | captura %I64d B detector_abs/agregação %I64d B buffers %I64d B",
               origem_abs.BytesBuffers(),detector_abs.Bytes(),(long)nbar*15*sizeof(double));
  }

string servidor,empresa;
long conta;
ulong checar_contexto;
ConfigFluxo config_captura;

bool MontarContexto(const PropriedadesFluxo &p)
  {
   if(!origem_abs.Configurar(config_captura,p) || !detector_abs.Configurar(parametros,p)) return false;
   contrato_abs=p;
   servidor=AccountInfoString(ACCOUNT_SERVER); empresa=AccountInfoString(ACCOUNT_COMPANY); conta=AccountInfoInteger(ACCOUNT_LOGIN);
   detector_abs.AlinharFonte(origem_abs);
   detector_abs.CalendarioTerminal();
   digitos=(int)SymbolInfoInteger(_Symbol,SYMBOL_DIGITS);
   if(prefixo!="") ObjectsDeleteAll(0,prefixo+"ev");
   ZeroMemory(ids_marcadores); ZeroMemory(provas); ZeroMemory(barras_publicadas);
   publicadas_n=0; provas_n=0; provas_de=0; frente_contigua=0; de_contiguo=0;
   revisao_publicada=-1; revisao_marcadores=-1;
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
   MqlTick cotacao;
   long alvo=sincronizado && SymbolInfoTick(_Symbol,cotacao) ? cotacao.time_msc : 0;
   ulong antes=GetMicrosecondCount();
   origem_abs.Atualizar(alvo,online,sincronizado,false,agora);
   tempo_captura.Somar(GetMicrosecondCount()-antes);
   detector_abs.Processar(origem_abs,alvo,TimeLocal(),agora);
   CoberturaBuffers();
   PublicarBuffers();
   if(confirma_ate>0 && agora>=confirma_ate) { confirma_ate=0; ultima_visual=0; }
   if(agora-ultima_visual>=(ulong)AtualizacaoVisualMs && (ExibirMarcadores || ExibirPainel))
     {
      ultima_visual=agora;
      antes=GetMicrosecondCount();
      bool mudou=Marcadores();
      if(Painel(agora)) mudou=true;
      tempo_visual.Somar(GetMicrosecondCount()-antes);
      if(mudou)
        {
         antes=GetMicrosecondCount();
         ChartRedraw(0);
         tempo_redesenho.Somar(GetMicrosecondCount()-antes);
        }
     }
   tempo_ciclo.Somar(GetMicrosecondCount()-inicio);
  }

int OnInit()
  {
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
      IntervaloCapturaMs<10 || IntervaloCapturaMs>1000 || AtualizacaoVisualMs<100 || AtualizacaoVisualMs>10000)
     {
      Print("WDO Absorption | configuração inválida. Revise janelas, limiares, estabilização e intervalos.");
      return INIT_PARAMETERS_INCORRECT;
     }
   PropriedadesFluxo p;
   p.Consultar(_Symbol);
   if(!Positivo(p.grade) || !LigarBuffers() || !MontarContexto(p))
     {
      Print("WDO Absorption | falha na configuração do contrato, dos buffers ou da memória.");
      return INIT_FAILED;
     }
   prefixo=StringFormat("WDO.ABS.%I64u.%I64u.",GetTickCount64(),GetMicrosecondCount());
   IndicatorSetString(INDICATOR_SHORTNAME,"WDO ABSORPTION ENGINE 1.09 ("+_Symbol+")");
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
   if(prefixo!="" && (ExibirPainel || ExibirMarcadores))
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
   if(rates_total<=0) return 0;
   datetime nova=time[ArrayGetAsSeries(time) ? 0 : rates_total-1];
   if(prev_calculated==0)
     {
      LimparBuffers();
      publicadas_n=0; provas_n=0; provas_de=0; de_contiguo=0; frente_contigua=0;
      revisao_publicada=-1;
     }
   else
     {
      for(int i=prev_calculated;i<rates_total;i++) LimparBarra(i);
      if(nova!=abertura_atual)
        {
         LimparBarra(rates_total-1);
         revisao_publicada=-1;
         // Mantém a projeção limitada também quando o total de barras do gráfico não aumenta.
         if(rates_total>AB_BARRAS) LimparBarra(rates_total-1-AB_BARRAS);
        }
     }
   nbar=rates_total; abertura_atual=nova;
   CicloAbs();
   PublicarBuffers();
   return rates_total;
  }

void OnChartEvent(const int id,const long &lparam,const double &dparam,const string &sparam)
  {
   if(!indicador_abs_pronto || !ExibirPainel) return;
   ulong agora=GetTickCount64();
   if(id==CHARTEVENT_CHART_CHANGE) { ultima_visual=0; return; }
   string raiz=prefixo+"pb";
   if(id!=CHARTEVENT_OBJECT_CLICK || StringFind(sparam,raiz)!=0) return;
   int botao=(int)StringToInteger(StringSubstr(sparam,StringLen(raiz)));
   ObjectSetInteger(0,sparam,OBJPROP_STATE,false);
   bool confirmar=botao==0 && botoes_anteriores==AB_BOTOES && !diminuido && confirma_ate>agora;
   if(botao!=0 || botoes_anteriores!=AB_BOTOES) confirma_ate=0;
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
         detector_abs.Reset(corte,TimeLocal(),agora); confirma_ate=0;
        }
      else confirma_ate=agora+4000;
     }
   else if(botao==1) RelatorioAbs();
   else if(botao==2)
     {
      int proximo=parametros.IndiceJanela()%AB_JANELAS_ATIVAS;
      MqlTick tick;
      long corte=SymbolIsSynchronized(_Symbol) && SymbolInfoTick(_Symbol,tick) ? tick.time_msc : 0;
      if(detector_abs.AlterarJanela(AbsJanelas[proximo],corte,TimeLocal(),agora)) detector_abs.Configuracao(parametros);
     }
   else if(botao==3) { aba=(aba+1)%3; pagina=0; }
   else if(botao==4) pagina++;
   else if(botao==5) { diminuido=true; pagina=0; }
   ultima_visual=0;
  }
