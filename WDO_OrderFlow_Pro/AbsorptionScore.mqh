#ifndef WDO_SCORE_MQH
#define WDO_SCORE_MQH
#include "AbsorptionEngine.mqh"

#define FORMULA_SCORE "1.10"
enum QualidadeScore { ScoreND, ScoreValido, ScoreComprometido, ScoreInvalidado };

string NomeQualidadeScore(QualidadeScore q)
  {
   if(q==ScoreValido) return "Válido";
   if(q==ScoreComprometido) return "Comprometido";
   if(q==ScoreInvalidado) return "Invalidado";
   return "Indisponível";
  }
int ClasseScore(double x)
  { return !MathIsValidNumber(x) || x<0 || x>100 ? -1 : MathMin(4,(int)(x/20)); }
string Intensidade(double x)
  {
   const string nomes[]={"Muito baixa","Baixa","Moderada","Alta","Muito alta"};
   int i=ClasseScore(x);
   return i<0 ? "N/D" : nomes[i];
  }
double ClipScore(double x) { return MathMin(1.0,MathMax(0.0,x)); }
string TextoScore(double x) { return ClasseScore(x)<0 ? "N/D" : DoubleToString(x,1); }

struct SComponentes
  {
   double volume,foco,contencao,persistencia,total;
   string motivo;
  };
// As âncoras da fórmula são fixas, mesmo se mudarem os filtros da geração.
bool CalcularScore(const SAbsMetricas &m,SComponentes &s)
  {
   s.volume=s.foco=s.contencao=s.persistencia=s.total=EMPTY_VALUE;
   double r=m.relativo.valor,d=m.dominancia.valor,c=m.concentracao.valor;
   if(m.relativo.estado!=RelativoDisponivel || !MathIsValidNumber(r) || r<=0 || r==EMPTY_VALUE)
      s.motivo="Volume relativo inválido";
   else if(!m.dominancia.disponivel || !m.concentracao.disponivel || !MathIsValidNumber(d) ||
           !MathIsValidNumber(c) || d<0 || d>100 || c<0 || c>100)
      s.motivo="Dominância/concentração ausente ou fora de 0–100%";
   else if(!m.tem_amplitude || m.amplitude<0 || !m.tem_temporal || m.progresso_min<0 ||
           m.progresso_max<m.progresso_min || m.progresso_max>m.amplitude || (m.tem_progresso && m.progresso_min!=m.progresso_max) ||
           (!m.tem_progresso && m.progresso_min==m.progresso_max))
      s.motivo="Amplitude ou intervalo de progresso inconsistente";
   else if(!m.tem_persistencia || m.timestamps_regiao<1 || m.timestamps_regiao>m.negocios_lado_regiao)
      s.motivo="Horários agressores na faixa insuficientes";
   else
     {
      s.motivo="";
      s.volume=r>=10 ? 30 : 30*ClipScore((MathLog(r)-MathLog(3.0))/MathLog(10.0/3.0));
      s.foco=12.5*(ClipScore((d-70)/30)+ClipScore((c-60)/40));
      s.contencao=12*ClipScore(1-m.amplitude/2.0)+18*ClipScore(1.0-m.progresso_max);
      s.persistencia=15*ClipScore((m.timestamps_regiao-3)/9.0);
      s.total=MathMin(100.0,MathMax(0.0,s.volume+s.foco+s.contencao+s.persistencia));
      return true;
     }
   return false;
  }

struct SRevisaoScore
  {
   QualidadeScore qualidade;
   long evidencia_msc;
   datetime local;
   string motivo;
  };
// O slot pertence ao motor. Identidade, datas, parâmetros e métricas ficam
// juntos do original durante toda a retenção, sem copiar os desfechos.
struct SScore
  {
   long id,geracao,formacao,publicacao,estabilizada,regiao;
   string versao;
   SComponentes inicial;
   QualidadeScore qualidade;
   SRevisaoScore historico[4];
   int revisoes;
   bool independente;
   void Formar(const SAbsEvento &e)
     {
      ZeroMemory(this);
      id=e.id; geracao=e.geracao; versao=FORMULA_SCORE;
      formacao=e.origem.janela.qualidade.ate; publicacao=e.disponivel; estabilizada=e.estabilizada;
      qualidade=CalcularScore(e.origem,inicial) ? ScoreValido : ScoreND;
     }
   bool Rever(const SAbsEvento &e)
     {
      if(e.id!=id || e.geracao!=geracao || e.qualidade_formacao==AbsObservada || qualidade==ScoreND) return false;
      QualidadeScore q=e.qualidade_formacao==AbsTardia ? ScoreInvalidado : ScoreComprometido;
      string causa=NomeQualidadeAbs(e.qualidade_formacao)+" / "+NomeEncerramentoAbs(e.motivo);
      int k=revisoes%4;
      if(revisoes>0 && historico[(revisoes-1)%4].motivo==causa && historico[(revisoes-1)%4].evidencia_msc==e.qualidade_msc) return false;
      historico[k].qualidade=q; historico[k].motivo=causa; historico[k].local=e.qualidade_local;
      historico[k].evidencia_msc=e.qualidade_msc; revisoes++; qualidade=q;
      return true;
     }
   string Motivo() const { return revisoes>0 ? historico[(revisoes-1)%4].motivo : inicial.motivo; }
  };

bool PreferirScore(const SScore &a,const SScore &b)
  {
   if(a.id<=0) return false;
   if(b.id<=0) return true;
   if((a.qualidade==ScoreValido)!=(b.qualidade==ScoreValido)) return a.qualidade==ScoreValido;
   if(a.qualidade==ScoreValido && a.inicial.total!=b.inicial.total) return a.inicial.total>b.inicial.total;
   return a.publicacao!=b.publicacao ? a.publicacao<b.publicacao : a.id<b.id;
  }

string PerfilScore(const SAbsEvento &e)
  {
   bool p=e.origem.timestamps_regiao>=e.configuracao.timestamps;
   return (e.origem.bloco ? "Em bloco" : "Sem bloco"+(p ? " / distribuído" : ""))+
          (p ? " / persistente" : "")+(e.relacao.anterior>0 ? " / relacionado" : "");
  }

int ExclusaoScore(const SScore &s,const SAbsEvento &e)
  {
   if(s.qualidade!=ScoreValido) return 1;
   for(int h=0;h<4;h++)
     {
      SAbsHorizonte x=e.horizontes[h];
      if(x.metricas_comprometidas || x.qualidade!=AbsObservada || x.estado==AbsEncerrado || x.estado==AbsInvalidado) return 2;
     }
   for(int h=0;h<4;h++)
      if(AbsResultadoPendente(e.horizontes[h]) || e.horizontes[h].metricas_ate<e.horizontes[h].prazo) return 3;
   return 0;
  }
string FracaoScore(int n,int d) { return d>0 ? StringFormat("%d/%d",n,d) : "N/D"; }

struct SGrupoScore
  {
   long geracao;
   string nome;
   int total,validos,nd,exclusoes[4],estados[4][9],cobertos[4],comum[4][9];
   void Somar(const SScore &s,const SAbsEvento &e,int exclusao)
     {
      total++; exclusoes[exclusao]++;
      if(s.qualidade==ScoreValido) validos++;
      if(s.qualidade==ScoreND) nd++;
      for(int h=0;h<4;h++)
        {
         SAbsHorizonte x=e.horizontes[h];
         int k=x.estado;
         if(s.qualidade==ScoreInvalidado || s.qualidade==ScoreComprometido) k=AbsInvalidado;
         else if(x.qualidade!=AbsObservada && k!=AbsEncerrado && k!=AbsCandidato) k=AbsInvalidado;
         estados[h][k]++;
         if(exclusao==0) comum[h][k]++;
         if(s.qualidade==ScoreValido && !x.metricas_comprometidas && x.metricas_ate>=x.prazo &&
            x.qualidade==AbsObservada && k>=AbsRespostaContraria && k<=AbsSemDesfecho) cobertos[h]++;
        }
     }
   string Linha(int h) const
     {
      int r=estados[h][AbsRespostaContraria],c=estados[h][AbsContinuacao];
      return StringFormat("G%I64d %s H%d n=%d vál=%d ND=%d P/R/C/E/?/Inv/Int=%d/%d/%d/%d/%d/%d/%d R/n %s R/dir %s cobertura %s | comum %d excl %d (score/qual/prazo %d/%d/%d) R/C/E/? %d/%d/%d/%d%s",
         geracao,nome,AbsHorizontes[h],total,validos,nd,estados[h][1]+estados[h][2],r,c,estados[h][6],estados[h][5],
         estados[h][7],estados[h][8],FracaoScore(r,total),FracaoScore(r,r+c),FracaoScore(cobertos[h],total),
         exclusoes[0],total-exclusoes[0],exclusoes[1],exclusoes[2],exclusoes[3],
         comum[h][3],comum[h][4],comum[h][6],comum[h][5],exclusoes[0]<30 ? " amostra pequena" : "");
     }
  };

// Fotografia sob demanda. Grupos de perfis podem se sobrepor.
class CEstatisticaScore
  {
private:
   SGrupoScore grupos[];
   int n,pos;
   void Incluir(string nome,const SScore &s,const SAbsEvento &e,int exclusao)
     {
      int i=n-1;
      while(i>=0 && (grupos[i].geracao!=e.geracao || grupos[i].nome!=nome)) i--;
      if(i<0)
        {
         if(n>=ArraySize(grupos)) return;
         i=n++; ZeroMemory(grupos[i]); grupos[i].geracao=e.geracao; grupos[i].nome=nome;
        }
      grupos[i].Somar(s,e,exclusao);
     }
public:
   void Limpar() { n=0; pos=0; ArrayFree(grupos); }
   void Gerar(const CAbsorptionEngine &motor,const SScore &scores[])
     {
      Limpar();
      SAbsDados d; motor.Dados(d);
      if(ArrayResize(grupos,12*d.retidos)!=12*d.retidos) { Print("Score | memória insuficiente"); return; }
      double valores[];
      if(ArrayResize(valores,d.retidos)!=d.retidos) return;
      int v=0,nd=0;
      double soma=0;
      for(int i=0;i<d.retidos && i<ArraySize(scores);i++)
        {
         SAbsEvento e;
         if(!motor.Evento(i,e) || scores[i].id!=e.id) continue;
         SScore s=scores[i];
         if(s.qualidade==ScoreValido) { valores[v++]=s.inicial.total; soma+=s.inicial.total; }
         if(s.qualidade==ScoreND) nd++;
         int x=ExclusaoScore(s,e);
         Incluir("Faixa "+Intensidade(s.inicial.total),s,e,x);
         Incluir("Janela "+IntegerToString(e.configuracao.janela)+"s",s,e,x);
         Incluir(TipoAbs(e.origem.passivo),s,e,x);
         Incluir(e.origem.bloco ? "Em bloco" : "Sem bloco",s,e,x);
         if(e.origem.timestamps_regiao>=e.configuracao.timestamps)
           {
            Incluir("Persistente",s,e,x);
            if(!e.origem.bloco) Incluir("Distribuído",s,e,x);
           }
         if(e.relacao.anterior>0) Incluir("Relacionado",s,e,x);
         Incluir(NomeQualidadeScore(s.qualidade),s,e,x);
         Incluir(NomeEstadoAbs(e.estado),s,e,x);
         Incluir("Região #"+IntegerToString(s.regiao),s,e,x);
         Incluir(s.regiao==0 ? "Sem região" : (s.independente ? "Independente" : "Sem prova"),s,e,x);
        }
      ArrayResize(valores,v);
      if(v>0) ArraySort(valores);
      PrintFormat("Score %s | retidos %d válidos %d N/D %d revisados fora da distribuição %d | descritiva geral média/mediana/mín/máx %s | grupos por geração %d",
         FORMULA_SCORE,d.retidos,v,nd,d.retidos-v-nd,v>0 ? StringFormat("%.3f/%.3f/%.3f/%.3f",soma/v,
         (valores[(v-1)/2]+valores[v/2])/2,valores[0],valores[v-1]) : "N/D",n);
     }
   void Emitir(int limite=4)
     {
      for(int i=0;i<limite && pos<n*4;i++,pos++) Print("Score | ",grupos[pos/4].Linha(pos%4));
      if(n>0 && pos>=n*4) Limpar();
     }
   long Bytes() const { return (long)ArraySize(grupos)*sizeof(SGrupoScore); }
  };
#endif
