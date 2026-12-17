#ifndef WDO_DELTA_CVD_MQH
#define WDO_DELTA_CVD_MQH

#include "FlowAggregation.mqh"

#define CVD_LOTE 512
#define CVD_DIA 86400000
#define CVD_INTERVALOS 32
#define CVD_ANCORAS 3

enum ModoDeltaCvd { DELTA_HISTOGRAMA, CVD_LINHA, AGRESSAO_VOLUME, DELTA_PERCENTUAL };
enum AncoraDeltaCvd { POR_SEGMENTO, POR_SESSAO, DESDE_RESET };
enum CoberturaCvd { CvdNaoObservado, CvdAquecendo, CvdCoberto, CvdParcial, CvdLacuna, CvdVazio, CvdIndisponivel };
enum ClassificacaoCvd { CvdClasseND, CvdClasseSuficiente, CvdClasseInsuficiente };
enum EstadoCandleCvd { CvdCandleND, CvdAberto, CvdAguardando, CvdEstabilizado };
enum FonteSessaoCvd { CvdSessaoND, CvdSessaoTerminal, CvdSessaoManual };

bool TimeframeCvd(ENUM_TIMEFRAMES tf)
  {
   return tf==PERIOD_M1 || tf==PERIOD_M2 || tf==PERIOD_M3 || tf==PERIOD_M5 ||
          tf==PERIOD_M15 || tf==PERIOD_M30 || tf==PERIOD_H1;
  }

struct SSessaoCvd
  {
   long inicio,fim,de,ate;
   FonteSessaoCvd fonte;
   bool negociando,excecao;
  };

struct SHorariosCvd
  {
   int quantidade;
   int de[CVD_INTERVALOS],ate[CVD_INTERVALOS];
   bool Adicionar(int inicio,int fim)
     {
      if(inicio<0 || inicio>=86400 || fim<0 || fim>inicio+86400 || quantidade>=CVD_INTERVALOS) return false;
      if(fim<=inicio) fim+=86400;
      int i=quantidade;
      while(i>0 && de[i-1]>inicio) { de[i]=de[i-1]; ate[i]=ate[i-1]; i--; }
      de[i]=inicio; ate[i]=fim; quantidade++;
      return true;
     }
  };

// Identidade pelo primeiro intervalo do dia de abertura, em horário do servidor.
// Um intervalo da véspera que cruza meia-noite conserva a identidade da véspera.
class CSessoesCvd
  {
private:
   SHorariosCvd dias[7],especial;
   long data_especial,vencimento,cache_de,cache_ate;
   FonteSessaoCvd fonte;
   SSessaoCvd cache;
   long Limite(long t) const { return vencimento>0 ? MathMin(t,vencimento) : t; }
   bool LocalizarDia(long base,long ms,bool somente_aberta,const SHorariosCvd &h,SSessaoCvd &s) const
     {
      if(h.quantidade==0) return false;
      long inicio=base+(long)h.de[0]*1000;
      long fim=inicio;
      for(int i=0;i<h.quantidade;)
        {
         long de=base+(long)h.de[i]*1000;
         long ate=Limite(base+(long)h.ate[i]*1000);
         i++;
         while(i<h.quantidade && base+(long)h.de[i]*1000<=ate)
           {
            ate=MathMax(ate,Limite(base+(long)h.ate[i]*1000));
            i++;
           }
         fim=MathMax(fim,ate);
         if(ms>=de && ms<ate) { s.negociando=true; s.de=de; s.ate=ate; }
        }
      if(ms<inicio || (somente_aberta && !s.negociando) || inicio>=fim) return false;
      s.inicio=inicio; s.fim=fim; s.excecao=base==data_especial;
      s.fonte=s.excecao ? CvdSessaoManual : fonte;
      return true;
     }
   bool Dia(long base,int dia,long ms,bool somente_aberta,SSessaoCvd &s) const
     {
      if(base==data_especial) return LocalizarDia(base,ms,somente_aberta,especial,s);
      return LocalizarDia(base,ms,somente_aberta,dias[dia],s);
     }
   long ProximaAbertura(long base,int dia,long ms) const
     {
      SHorariosCvd h=base==data_especial ? especial : dias[dia];
      for(int i=0;i<h.quantidade;i++)
        {
         long abertura=base+(long)h.de[i]*1000;
         if(abertura>ms) return abertura;
        }
      return 0;
     }
public:
   void Limpar(datetime expiracao,FonteSessaoCvd origem)
     {
      ZeroMemory(dias); ZeroMemory(especial);
      vencimento=(long)expiracao*1000; fonte=origem; data_especial=-1; cache_ate=0;
     }
   bool Intervalo(int dia,int de,int ate)
     {
      cache_ate=0;
      return dia>=0 && dia<7 && dias[dia].Adicionar(de,ate);
     }
   bool Excecao(datetime data,int de,int ate)
     {
      cache_ate=0;
      long base=((long)data*1000/CVD_DIA)*CVD_DIA;
      if(base!=data_especial) ZeroMemory(especial);
      data_especial=base;
      return de<0 || especial.Adicionar(de,ate);
     }
   bool IntervaloTerminal(int dia,datetime de,datetime ate)
     {
      long base=(long)de/86400*86400;
      return ate!=de && Intervalo(dia,(int)((long)de-base),(int)((long)ate-base));
     }
   void Terminal(const PropriedadesFluxo &p)
     {
      Limpar(p.vencimento,CvdSessaoTerminal);
      for(int dia=0;dia<7;dia++)
         for(uint i=0;i<CVD_INTERVALOS;i++)
           {
            datetime de,ate;
            if(!SymbolInfoSessionTrade(p.nome,(ENUM_DAY_OF_WEEK)dia,i,de,ate)) break;
            IntervaloTerminal(dia,de,ate);
           }
     }
   bool Resolver(long ms,bool somente_aberta,SSessaoCvd &s) const
     {
      ZeroMemory(s);
      if(ms<=0 || (vencimento>0 && ms>=vencimento)) return false;
      long base=(ms/CVD_DIA)*CVD_DIA;
      // 1/1/1970 foi quinta-feira no calendário civil.
      int dia=(int)((base/CVD_DIA+4)%7);
      SSessaoCvd anterior={};
      bool hoje=Dia(base,dia,ms,true,s);
      bool vespera=Dia(base-CVD_DIA,(dia+6)%7,ms,true,anterior);
      if(hoje && vespera) { ZeroMemory(s); return false; }
      if(hoje) return true;
      if(vespera) { s=anterior; return true; }
      return !somente_aberta && Dia(base,dia,ms,false,s);
     }
   bool Negociacao(long ms,SSessaoCvd &s)
     {
      if(ms>=cache_de && ms<cache_ate) { s=cache; return true; }
      if(!Resolver(ms,true,s)) return false;
      cache=s; cache_de=ms;
      // A meia-noite pode introduzir um intervalo do dia seguinte com precedência.
      long base=(ms/CVD_DIA)*CVD_DIA;
      cache_ate=MathMin(s.ate,base+CVD_DIA);
      if(s.inicio<base)
        {
         long abertura=ProximaAbertura(base,(int)((base/CVD_DIA+4)%7),ms);
         if(abertura>ms) cache_ate=MathMin(cache_ate,abertura);
        }
      return true;
     }
  };

// Fotografia limitada das aberturas reais fornecidas por OnCalculate.
class CSerieCvd
  {
private:
   datetime aberturas[];
   long duracao;
public:
   bool Definir(const datetime &tempos[],int n,int capacidade,ENUM_TIMEFRAMES tf)
     {
      int guardar=MathMin(n,capacidade);
      duracao=(long)PeriodSeconds(tf)*1000;
      if(ArrayResize(aberturas,guardar)!=guardar) return false;
      bool inversa=ArrayGetAsSeries(tempos);
      for(int i=0;i<guardar;i++) aberturas[i]=tempos[inversa ? guardar-1-i : n-guardar+i];
      return guardar>0;
     }
   int Quantidade() const { return ArraySize(aberturas); }
   int PrimeiroApos(long ms) const
     {
      int de=0,ate=Quantidade();
      while(de<ate)
        {
         int meio=de+(ate-de)/2;
         if((long)aberturas[meio]*1000<=ms) de=meio+1; else ate=meio;
        }
      return de;
     }
   bool Intervalo(int i,SIntervaloFluxo &r) const
     {
      if(i<0 || i>=Quantidade()) return false;
      r.inicio=(long)aberturas[i]*1000;
      r.fim=r.inicio+duracao;
      if(i+1<Quantidade()) r.fim=MathMin(r.fim,(long)aberturas[i+1]*1000);
      return true;
     }
   bool Candle(long ms,SIntervaloFluxo &r) const
     { return Intervalo(PrimeiroApos(ms)-1,r) && ms<r.fim; }
   int Shift(long inicio) const
     {
      int i=PrimeiroApos(inicio)-1;
      if(i<0 || (long)aberturas[i]*1000!=inicio) return -1;
      return Quantidade()-1-i;
     }
   long Bytes() const { return (long)Quantidade()*sizeof(datetime); }
  };

struct SSaldoCvd
  {
   long id,inicio,primeiro;
   double valor,volume,classificado;
   long negocios,negocios_classificados;
   bool disponivel,parcial;
   void Abrir(long chave,long de,bool insuficiente)
     {
      ZeroMemory(this);
      id=chave; inicio=de; parcial=insuficiente;
     }
   void Somar(const SFlowTotals &t,long ms)
     {
      if(primeiro==0) primeiro=ms;
      valor+=t.Delta(); disponivel|=t.Classificado()>0;
      volume+=t.Total(); classificado+=t.Classificado();
      negocios+=t.negocios; negocios_classificados+=t.compras+t.vendas;
      parcial|=t.invalidos>0;
     }
  };

struct SPontoCvd
  {
   long ancora,inicio;
   double abertura,fechamento;
   bool abriu,fechou,parcial,zero_coberto;
  };

struct SCandleCvd
  {
   long numero,inicio,fim,sessao,segmento,ultimo_segmento,estabilizado_ate;
   SFlowTotals totais;
   SPontoCvd cvd[CVD_ANCORAS];
   bool lacuna,revisao,quebra,parcial,sem_sessao,ponta_dividida,consumo_pendente,reset_dividido,reset_quebra,revisao_indeterminada;
   long grupo_ms,reset_anterior,reset_anterior_inicio;
   double grupo_delta,grupo_saldo,maxima_segmento,minima_segmento;
   bool extremos,extremos_validos;
   CoberturaCvd cobertura;
   ClassificacaoCvd classificacao;
   EstadoCandleCvd estado;
   SRazaoFluxo Delta() const { return totais.DeltaObservado(cobertura==CvdVazio); }
  };

struct SDadosCvd
  {
   long geracao,id,segmento,segmento_anterior,primeiro,ultimo,origem,fronteira,fonte,pendentes;
   long processados,perdidos,sem_candle,sem_sessao,antes_reset,interrupcoes;
   long da_base,inclusoes,evidencias_perdidas,excluidos_sessao,marco_reset,ultimo_sem_sessao;
   long validos,invalidos,trocas_segmento,entregas_incompativeis,primeiro_valido;
   long perda_id_de,perda_id_ate,lacuna_de,lacuna_ate;
   long vistos_sessao;
   bool aguardando_reset,reset_manual;
   long reset_id;
   EstadoFluxo estado;
  };

struct SDadosEvidenciasCvd
  {
   long base,produzidas,disponiveis,consumidas,antes_publicacao,pendentes;
   long ultimo_fonte,ultimo_consumido,proximo,indisponiveis,ocorrencias,id_de,id_ate;
   long potencial_de,potencial_ate,sem_candle,sem_faixa,qualidade_sem_mapeamento;
   long candle,sessao,segmento,geracao;
   bool retido,saldo_sessao,saldo_segmento,saldo_reset;
  };

struct SMedicoesCvd
  {
   MedicaoFluxo leitura,candles,delta,cvd,sessao,segmento,lote,evidencias;
  };

// Consumidor único dos IDs publicados. As somas e razões seguem a agregação existente.
class CDeltaCVD
  {
private:
   PropriedadesFluxo prop;
   ENUM_TIMEFRAMES periodo;
   CArvoreFluxo somador;
   SCandleCvd candles[];
   EventoFluxo lote[];
   SSaldoCvd saldos[CVD_ANCORAS];
   SDadosCvd d;
   SMedicoesCvd medicao;
   PosicaoConsumidor cursor;
   InclusaoTardiaFluxo evidencia;
   SDadosEvidenciasCvd revisoes;
   InclusaoTardiaFluxo aguardam_candle[OF_INCLUSOES];
   int n_aguardam;
   LacunaFluxo lacuna_fonte;
   long cursor_evidencia,numero,sujo,ultimo_candle,prova_de,perda_ate,perda_de,observado,varrido,ultimo_examinado;
   bool quebra_pendente,reset_de_amostra,reset_quebra_pendente;
   int quantidade;
   double minimo_volume,minimo_negocios;

   int Indice(long n) const { return (int)((n-1)%ArraySize(candles)); }
   void Sujar(long n) { if(sujo==0 || n<sujo) sujo=n; }
   bool Classificado(const SFlowTotals &t) const
     {
      return t.Classificado()>0 && t.CoberturaVolume().valor>=minimo_volume &&
             t.CoberturaNegocios().valor>=minimo_negocios;
     }
   bool SaldoParcial(const SSaldoCvd &s) const
     {
      return s.parcial || (s.negocios>0 &&
             (Percentual(s.classificado,s.volume)<minimo_volume ||
              Percentual((double)s.negocios_classificados,(double)s.negocios)<minimo_negocios));
     }
   void Qualidade(SCandleCvd &c) const
     {
      bool vazio=c.totais.negocios==0 && c.totais.invalidos==0;
      bool confirmado=c.estabilizado_ate>=c.fim-1;
      c.estado=confirmado ? CvdEstabilizado : (observado>=c.fim ? CvdAguardando : CvdAberto);
      if(c.lacuna) c.cobertura=CvdLacuna;
      else if(c.parcial || c.revisao || c.totais.invalidos>0 || c.consumo_pendente) c.cobertura=CvdParcial;
      else if(vazio && confirmado) c.cobertura=CvdVazio;
      else if(c.estabilizado_ate>=c.inicio) c.cobertura=CvdCoberto;
      else c.cobertura=vazio ? CvdAquecendo : CvdParcial;
      c.classificacao=vazio ? CvdClasseND : (Classificado(c.totais) ? CvdClasseSuficiente : CvdClasseInsuficiente);
     }
   void Fotografar(SCandleCvd &c,bool abertura)
     {
      for(int a=0;a<CVD_ANCORAS;a++)
        {
         SSaldoCvd s=saldos[a];
         if(a==POR_SESSAO && (c.sessao==0 || c.sessao!=s.id)) continue;
         if(a==DESDE_RESET && d.reset_manual && (d.aguardando_reset || c.fim-1<=d.marco_reset)) continue;
         if(a==DESDE_RESET && d.reset_manual && !reset_de_amostra && !s.disponivel && c.cvd[a].ancora!=s.id) continue;
         if(abertura || c.cvd[a].ancora!=s.id)
           {
            if(a==DESDE_RESET && s.disponivel && reset_quebra_pendente)
              {
               c.reset_quebra=true;
               reset_quebra_pendente=false;
              }
            c.cvd[a].ancora=s.id; c.cvd[a].inicio=s.inicio;
            c.cvd[a].abertura=s.valor;
            c.cvd[a].abriu=s.id>0 && s.inicio>0 && s.inicio<=c.inicio;
           }
         c.cvd[a].fechamento=s.valor;
         c.cvd[a].fechou=s.disponivel;
         c.cvd[a].zero_coberto=s.disponivel && s.primeiro==0;
         c.cvd[a].parcial=SaldoParcial(s) || c.parcial || c.lacuna || c.revisao || c.consumo_pendente || c.totais.invalidos>0 ||
                          (c.totais.negocios>0 && !Classificado(c.totais)) ||
                          (a==POR_SESSAO && c.sem_sessao) || (a==DESDE_RESET && c.reset_dividido);
        }
     }
   void FecharGrupo(SCandleCvd &c,long ate)
     {
      if(c.grupo_ms==0 || c.grupo_ms>ate || !c.extremos_validos) return;
      c.grupo_saldo+=c.grupo_delta;
      c.maxima_segmento=MathMax(c.maxima_segmento,c.grupo_saldo);
      c.minima_segmento=MathMin(c.minima_segmento,c.grupo_saldo);
      c.grupo_ms=0; c.grupo_delta=0; c.extremos=true;
     }
   void AbrirSessao(const SSessaoCvd &s)
     {
      if(s.inicio<=0 || s.inicio==saldos[POR_SESSAO].id) return;
      ulong inicio=GetMicrosecondCount();
      d.excluidos_sessao=d.processados>0 ? d.processados-1 : 0;
      d.vistos_sessao=0;
      saldos[POR_SESSAO].Abrir(s.inicio,s.inicio,prova_de==0 || prova_de>s.inicio ||
                             d.ultimo_sem_sessao>=s.inicio || IncertezaSobrepoe(s.inicio,s.fim-1));
      medicao.sessao.Somar(GetMicrosecondCount()-inicio);
     }
   bool IncertezaSobrepoe(long de,long ate) const
     { return revisoes.potencial_de>0 && revisoes.potencial_de<=ate && revisoes.potencial_ate>=de; }
   void Marcar(long de,long ate,long segmento,bool revisao,bool todos=false,long sessao_afetada=0)
     {
      if(ate<de || de<=0) return;
      for(long n=numero;n>numero-quantidade;n--)
        {
         int i=Indice(n);
         SCandleCvd c=candles[i];
         if(c.fim<=de) break;
         bool atingido=c.inicio<=ate;
         if(atingido)
           {
            c.lacuna|=!revisao; c.revisao|=revisao; c.extremos_validos=false;
            c.revisao_indeterminada|=revisao && todos;
            Qualidade(c);
           }
         bool mudou=atingido;
         for(int a=0;a<CVD_ANCORAS;a++)
           {
            SPontoCvd p=c.cvd[a];
            if(p.ancora<=0 || p.inicio>ate) continue;
            if(a==POR_SEGMENTO && !todos && p.ancora!=segmento) continue;
            if(a==POR_SESSAO && sessao_afetada>0 && p.ancora!=sessao_afetada && !todos) continue;
            if(!p.parcial) { c.cvd[a].parcial=true; mudou=true; }
            if(p.fechou && p.zero_coberto) { c.cvd[a].fechou=false; mudou=true; }
           }
         if(!mudou) continue;
         candles[i]=c;
         Sujar(n);
        }
     }
   void RegistrarLacuna(long de,long ate)
     {
      if(de<=0) de=MathMax(1,MathMax(d.origem,d.ultimo));
      ate=MathMax(de,ate);
      d.lacuna_de=de; d.lacuna_ate=ate; d.interrupcoes++;
      Marcar(de,ate,d.segmento,false,true,saldos[POR_SESSAO].id);
      quebra_pendente=true; perda_de=de; perda_ate=ate;
      for(int a=0;a<CVD_ANCORAS;a++) if(saldos[a].id>0) ComprometerSaldo(a);
     }
   void MudarSegmento(long novo,long de,const LacunaFluxo &lacuna)
     {
      if(novo<=0 || novo==d.segmento) return;
      ulong inicio=GetMicrosecondCount();
      d.segmento_anterior=d.segmento;
      if(d.segmento>0)
        {
         d.trocas_segmento++;
         long borda=d.fronteira>0 ? d.fronteira+1 : d.ultimo;
         if(lacuna.segmento==novo && lacuna.de>0)
            RegistrarLacuna(lacuna.de,lacuna.ate);
         else
            RegistrarLacuna(borda,de>0 ? de-1 : borda);
        }
      d.segmento=novo; d.fronteira=0; prova_de=MathMax(de,perda_ate>0 ? perda_ate+1 : 0);
      if(lacuna.segmento==novo) lacuna_fonte=lacuna;
      saldos[POR_SEGMENTO].Abrir(novo,prova_de,IncertezaSobrepoe(prova_de,LONG_MAX));
      medicao.segmento.Somar(GetMicrosecondCount()-inicio);
     }
   int Criar(const SIntervaloFluxo &r,const SSessaoCvd &s,long ate)
     {
      bool separacao=false;
      if(numero>0)
        {
         int anterior=Indice(numero);
         separacao=candles[anterior].fim<r.inicio || candles[anterior].sessao!=s.inicio;
        }
      if(quantidade<ArraySize(candles)) quantidade++;
      int i=Indice(++numero);
      ZeroMemory(candles[i]);
      candles[i].numero=numero; candles[i].inicio=r.inicio; candles[i].fim=r.fim;
      candles[i].segmento=d.segmento; candles[i].ultimo_segmento=d.segmento;
      candles[i].sessao=s.inicio; candles[i].sem_sessao=!s.negociando || r.inicio<s.de || r.fim>s.ate;
      candles[i].lacuna=perda_de>0 && perda_de<r.fim && perda_ate>=r.inicio;
      candles[i].revisao_indeterminada=IncertezaSobrepoe(r.inicio,r.fim-1);
      candles[i].revisao=candles[i].revisao_indeterminada;
      for(int j=n_aguardam-1;j>=0;j--)
        {
         InclusaoTardiaFluxo e=aguardam_candle[j];
         if(e.de<r.fim && e.ate>=r.inicio) candles[i].revisao=true;
         if(e.ate<r.fim) aguardam_candle[j]=aguardam_candle[--n_aguardam];
        }
      candles[i].quebra=quebra_pendente || candles[i].lacuna || separacao;
      candles[i].parcial=prova_de==0 || r.inicio<prova_de || candles[i].sem_sessao;
      candles[i].extremos_validos=!candles[i].parcial && !candles[i].lacuna && !candles[i].revisao;
      candles[i].grupo_saldo=saldos[POR_SEGMENTO].valor;
      candles[i].maxima_segmento=saldos[POR_SEGMENTO].valor;
      candles[i].minima_segmento=saldos[POR_SEGMENTO].valor;
      if(d.reset_manual && d.marco_reset>=r.inicio && d.marco_reset<r.fim-1)
         candles[i].reset_dividido=true;
      Fotografar(candles[i],true);
      AtualizarCandle(candles[i],ate);
      ultimo_candle=r.inicio; Sujar(numero);
      return i;
     }
   void AtualizarCandle(SCandleCvd &c,long ate)
     {
      c.estabilizado_ate=MathMax(c.estabilizado_ate,MathMin(ate,c.fim-1));
      FecharGrupo(c,ate);
      Qualidade(c);
      Sujar(c.numero);
     }
   // Só visita aberturas existentes e a fronteira confirmada pelo motor/consumidor.
   void Completar(long ate,CSerieCvd &serie,CSessoesCvd &cal)
     {
      if(ate<=0 || prova_de<=0) return;
      for(long n=numero;n>=Primeiro();n--)
        {
         int i=Indice(n);
         if(candles[i].ultimo_segmento!=d.segmento) break;
         if(candles[i].fim-1<=varrido && varrido>0) break;
         if(candles[i].estabilizado_ate<MathMin(ate,candles[i].fim-1) ||
            (candles[i].estado==CvdAberto && observado>=candles[i].fim))
            AtualizarCandle(candles[i],ate);
        }
      long piso=MathMin(prova_de,perda_de>0 ? perda_de : prova_de)-1;
      SIntervaloFluxo r;
      if(serie.Candle(piso+1,r)) piso=r.inicio-1;
      int j=serie.PrimeiroApos(MathMax(piso,MathMax(ultimo_candle,ultimo_examinado)));
      while(serie.Intervalo(j++,r) && r.fim-1<=ate)
        {
         ultimo_examinado=r.inicio;
         SSessaoCvd s;
         bool negociando=cal.Negociacao(r.inicio,s) && r.fim<=s.ate;
         bool falta=perda_de>0 && perda_de<r.fim && perda_ate>=r.inicio;
         bool cobre=negociando && r.inicio>=prova_de;
         if(!falta && !cobre && !(r.inicio<prova_de && prova_de<r.fim && cal.Negociacao(prova_de,s))) continue;
         negociando=s.negociando;
         if(negociando && saldos[POR_SESSAO].id!=s.inicio)
           {
            AbrirSessao(s);
            d.excluidos_sessao=d.processados;
           }
         if(cobre && !falta && !IncertezaSobrepoe(r.inicio,r.fim-1))
            for(int a=0;a<CVD_ANCORAS;a++)
               if(saldos[a].id>0 && saldos[a].primeiro==0 && !saldos[a].parcial &&
                  (a!=DESDE_RESET || (!d.aguardando_reset && saldos[a].inicio<=r.inicio)))
                  saldos[a].disponivel=true;
         int i=Criar(r,s,ate);
         if(!falta) quebra_pendente=false;
         else candles[i].extremos_validos=false;
        }
      varrido=MathMax(varrido,ate);
     }
   void Ingerir(const EventoFluxo &e,CSerieCvd &serie,CSessoesCvd &cal,long limite)
     {
      if(e.id<=d.id) return;
      long ms=e.bruto.time_msc;
      if(e.id>d.id+1) Perda(d.id+1,e.id-1,ms);
      d.id=e.id;
      if(e.simbolo!=prop.nome || ms<=0 || (d.ultimo>0 && ms<d.ultimo))
        {
         d.entregas_incompativeis++;
         Perda(e.id,e.id,MathMax(ms,d.ultimo));
         return;
        }
      bool soma_reset=!d.aguardando_reset && e.id>d.reset_id && (d.marco_reset==0 || ms>d.marco_reset);
      if(!soma_reset && reset_de_amostra)
        { d.antes_reset++; return; }

      ulong inicio=GetMicrosecondCount();
      SIntervaloFluxo r={};
      int i=numero>0 ? Indice(numero) : -1;
      bool mesmo=i>=0 && ms>=candles[i].inicio && ms<candles[i].fim;
      bool existe=mesmo || serie.Candle(ms,r);
      if(!mesmo) Completar(MathMin(limite,ms-1),serie,cal);
      medicao.candles.Somar(GetMicrosecondCount()-inicio);

      d.processados++;
      if(d.primeiro==0) d.primeiro=ms;
      d.ultimo=ms;
      if(e.historico) d.da_base++;
      SSessaoCvd s;
      bool em_sessao=cal.Negociacao(ms,s);
      if(em_sessao)
        {
         AbrirSessao(s);
         d.vistos_sessao++;
        }
      else
        {
         d.sem_sessao++; d.ultimo_sem_sessao=ms;
         SSessaoCvd selecao;
         if(cal.Resolver(ms,false,selecao) && selecao.inicio==saldos[POR_SESSAO].id && ms<selecao.fim)
            saldos[POR_SESSAO].parcial=true;
        }

      if(existe && !mesmo)
         i=Criar(r,s,MathMin(limite,ms-1));
      if(existe && mesmo)
        {
         if(candles[i].estado==CvdEstabilizado && ms<=candles[i].estabilizado_ate)
           { candles[i].revisao=true; candles[i].extremos_validos=false; }
         if(soma_reset && d.reset_manual && candles[i].cvd[DESDE_RESET].ancora!=d.geracao &&
            ms>candles[i].inicio && d.marco_reset>=candles[i].inicio)
           {
            candles[i].reset_anterior=candles[i].cvd[DESDE_RESET].ancora;
            candles[i].reset_anterior_inicio=candles[i].cvd[DESDE_RESET].inicio;
            candles[i].reset_dividido=true;
           }
         if(candles[i].sessao!=s.inicio)
           {
            candles[i].ponta_dividida=true; candles[i].sem_sessao=true;
            candles[i].sessao=s.inicio;
            ZeroMemory(candles[i].cvd[POR_SESSAO]);
           }
         if(candles[i].ultimo_segmento!=d.segmento)
           {
            candles[i].lacuna=true; candles[i].quebra=true;
            candles[i].extremos_validos=false;
            candles[i].ultimo_segmento=d.segmento;
           }
        }

      inicio=GetMicrosecondCount();
      SRegistroAgregado reg={};
      reg.msc=ms; reg.lado=e.lado; reg.volume=e.volume;
      reg.valido=e.valido && Positivo(e.volume) && IndiceDoPreco(e.bruto.last,prop.grade,reg.indice);
      SFlowTotals t;
      somador.Negocio(reg,t);
      if(reg.valido)
        {
         if(d.primeiro_valido==0) d.primeiro_valido=ms;
         d.validos++;
        }
      else d.invalidos++;
      if(existe)
        {
         candles[i].totais.Adicionar(t);
         if(t.invalidos>0) candles[i].extremos_validos=false;
        }
      medicao.delta.Somar(GetMicrosecondCount()-inicio);

      inicio=GetMicrosecondCount();
      saldos[POR_SEGMENTO].Somar(t,ms);
      if(soma_reset) saldos[DESDE_RESET].Somar(t,ms);
      else d.antes_reset++;
      if(em_sessao) saldos[POR_SESSAO].Somar(t,ms);
      if(existe)
        {
         FecharGrupo(candles[i],ms-1);
         candles[i].grupo_ms=ms; candles[i].grupo_delta+=t.Delta();
         if(quebra_pendente) candles[i].quebra=true;
         Fotografar(candles[i],false);
         AtualizarCandle(candles[i],MathMin(limite,ms-1));
         quebra_pendente=false;
        }
      else
        {
         d.sem_candle++;
         quebra_pendente=true;
        }
      medicao.cvd.Somar(GetMicrosecondCount()-inicio);
     }
public:
   CDeltaCVD() { ZeroMemory(d); }
   bool Configurar(const PropriedadesFluxo &p,ENUM_TIMEFRAMES tf,int capacidade,double vol=95,double neg=95)
     {
      if(!TimeframeCvd(tf) || capacidade<1 || capacidade>10000 || !(vol>=0 && vol<=100) || !(neg>=0 && neg<=100) ||
         ArrayResize(candles,capacidade)!=capacidade) return false;
      prop=p; periodo=tf; minimo_volume=vol; minimo_negocios=neg; somador.Grade(p.grade);
      Reiniciar(0,0,0);
      return true;
     }
   void Reiniciar(long ultimo_id,long ultima_evidencia,long marco,bool aguardar=false)
     {
      long geracao=d.geracao+1;
      ZeroMemory(d); ZeroMemory(cursor); ZeroMemory(evidencia); ZeroMemory(lacuna_fonte); ZeroMemory(revisoes);
      ZeroMemory(saldos); ZeroMemory(medicao);
      d.geracao=geracao; d.id=ultimo_id; cursor.id=ultimo_id; cursor_evidencia=ultima_evidencia;
      revisoes.base=ultima_evidencia; revisoes.ultimo_fonte=ultima_evidencia; revisoes.proximo=ultima_evidencia+1;
      d.marco_reset=marco; d.aguardando_reset=aguardar;
      d.reset_manual=marco>0 || aguardar; d.reset_id=ultimo_id;
      reset_de_amostra=d.reset_manual; reset_quebra_pendente=false; n_aguardam=0;
      quantidade=0; numero=0; sujo=0; ultimo_candle=0; prova_de=0; perda_ate=0; perda_de=0;
      observado=0; varrido=0; ultimo_examinado=0;
      quebra_pendente=false;
      saldos[DESDE_RESET].Abrir(d.geracao,marco>0 ? marco+1 : 0,false);
     }
   // O corte usa o último ID publicado e exclui todo o milissegundo da cotação.
   // Os registros anteriores ao corte ainda alimentam candle, sessão e segmento.
   void ZerarAcumulador(long ultimo_publicado,long marco)
     {
      d.geracao++;
      d.reset_manual=true; d.reset_id=MathMax(d.id,ultimo_publicado);
      d.marco_reset=marco; d.aguardando_reset=marco<=0; d.antes_reset=0;
      reset_de_amostra=false; reset_quebra_pendente=true;
      saldos[DESDE_RESET].Abrir(d.geracao,marco>0 ? marco+1 : 0,
                              marco>0 && IncertezaSobrepoe(marco+1,LONG_MAX));
     }
   void FixarReset(long ms)
     {
      if(d.aguardando_reset && ms>0)
        {
         d.aguardando_reset=false; d.marco_reset=MathMax(ms,MathMax(d.ultimo,d.fonte));
         saldos[DESDE_RESET].inicio=d.marco_reset+1;
         saldos[DESDE_RESET].parcial|=IncertezaSobrepoe(saldos[DESDE_RESET].inicio,LONG_MAX);
        }
     }
   void Perda(long de,long ate,long ms)
     {
      if(ate<de) return;
      d.perdidos+=ate-de+1; d.perda_id_de=de; d.perda_id_ate=ate;
      RegistrarLacuna(d.fronteira>0 ? MathMin(d.fronteira+1,d.ultimo) : d.ultimo,ms);
      prova_de=perda_ate+1;
     }
   void MarcarIncerteza(long limite)
     {
      long inicio=MathMax(1,d.origem),fim=limite>=inicio ? limite : LONG_MAX;
      revisoes.potencial_de=revisoes.potencial_de>0 ? MathMin(revisoes.potencial_de,inicio) : inicio;
      revisoes.potencial_ate=MathMax(revisoes.potencial_ate,fim);
      Marcar(inicio,fim,0,true,true);
      for(int a=0;a<CVD_ANCORAS;a++)
         if(saldos[a].id>0 && saldos[a].inicio<=fim) ComprometerSaldo(a);
     }
   void ComprometerSaldo(int a)
     {
      saldos[a].parcial=true;
      if(saldos[a].primeiro==0) saldos[a].disponivel=false;
     }
   void EvidenciasIndisponiveis(long de,long ate,long limite)
     {
      if(de>0 && ate<de) return;
      revisoes.ocorrencias++;
      if(de>0)
        {
         revisoes.indisponiveis+=ate-de+1;
         revisoes.id_de=de; revisoes.id_ate=ate;
        }
      d.evidencias_perdidas+=de>0 ? ate-de+1 : 1;
      MarcarIncerteza(limite);
     }
   void Evidencia(const InclusaoTardiaFluxo &e,bool perdeu=false,long sessao_afetada=0,long abertura=0,long limite=0)
     {
      if(perdeu) EvidenciasIndisponiveis(0,0,MathMax(d.fronteira,d.ultimo));
      if(e.id<=cursor_evidencia) return;
      if(e.id>cursor_evidencia+1) EvidenciasIndisponiveis(cursor_evidencia+1,e.id-1,limite);
      cursor_evidencia=e.id;
      revisoes.ultimo_fonte=MathMax(revisoes.ultimo_fonte,e.id);
      revisoes.produzidas=revisoes.ultimo_fonte-revisoes.base;
      revisoes.ultimo_consumido=e.id; revisoes.proximo=e.id+1; revisoes.consumidas++;
      if(!e.apos) { revisoes.antes_publicacao++; return; }
      evidencia=e; d.inclusoes++;
      if(e.de<=0 || e.ate<e.de)
        {
         revisoes.candle=0; revisoes.sessao=0; revisoes.segmento=0; revisoes.geracao=0; revisoes.retido=false;
         revisoes.sem_faixa++;
         MarcarIncerteza(limite);
         revisoes.saldo_sessao=saldos[POR_SESSAO].id>0;
         revisoes.saldo_segmento=saldos[POR_SEGMENTO].id>0;
         revisoes.saldo_reset=saldos[DESDE_RESET].id>0;
         return;
        }
      SCandleCvd c;
      revisoes.retido=abertura>0 && PorAbertura(abertura,c) && e.msc>=c.inicio && e.msc<c.fim;
      if(!revisoes.retido) revisoes.retido=PorInstante(e.msc,c);
      revisoes.candle=revisoes.retido ? c.inicio : abertura;
      revisoes.sessao=sessao_afetada>0 ? sessao_afetada : (revisoes.retido && !c.ponta_dividida ? c.sessao : 0);
      revisoes.segmento=revisoes.retido && c.segmento==c.ultimo_segmento ? c.segmento : 0;
      revisoes.geracao=0;
      if(revisoes.retido)
        {
         if(e.msc>=c.cvd[DESDE_RESET].inicio) revisoes.geracao=c.cvd[DESDE_RESET].ancora;
         else if(e.msc>=c.reset_anterior_inicio) revisoes.geracao=c.reset_anterior;
        }
      else
        {
         revisoes.sem_candle++;
         if(e.ate>d.ultimo && (numero==0 || e.ate>=candles[Indice(numero)].fim))
           {
            if(n_aguardam<OF_INCLUSOES) aguardam_candle[n_aguardam++]=e;
            else { revisoes.qualidade_sem_mapeamento++; MarcarIncerteza(limite); }
           }
        }
      long segmento=revisoes.segmento>0 ? revisoes.segmento : e.segmento;
      if(revisoes.potencial_de==0 || e.de<revisoes.potencial_de || e.ate>revisoes.potencial_ate)
         Marcar(e.de,e.ate,segmento,true,false,revisoes.sessao);
      revisoes.saldo_reset=!d.aguardando_reset && e.ate>=saldos[DESDE_RESET].inicio;
      revisoes.saldo_segmento=segmento==d.segmento && d.segmento>0 && e.ate>=saldos[POR_SEGMENTO].inicio;
      revisoes.saldo_sessao=saldos[POR_SESSAO].id>0 && (saldos[POR_SESSAO].id==revisoes.sessao ||
                           (revisoes.sessao==0 && e.ate>=saldos[POR_SESSAO].inicio));
      if(revisoes.saldo_reset) ComprometerSaldo(DESDE_RESET);
      if(revisoes.saldo_segmento) ComprometerSaldo(POR_SEGMENTO);
      if(revisoes.saldo_sessao) ComprometerSaldo(POR_SESSAO);
     }
   // A fonte de produção chama este ponto após Ler. Testes entregam lotes sintéticos publicados.
   void ProcessarLote(const EventoFluxo &entrada[],int n,long ultimo_id,const ContinuidadeFluxo &c,
                     bool confirmada,const LacunaFluxo &lacuna,CSerieCvd &serie,CSessoesCvd &cal,long relogio=0)
     {
      ulong inicio=GetMicrosecondCount();
      long segmento=n>0 ? entrada[0].segmento : c.segmento;
      long de=segmento==c.segmento ? c.inicio_msc : (lacuna.ate>0 ? lacuna.ate+1 : 0);
      if(reset_de_amostra && d.marco_reset>0) de=MathMax(de,d.marco_reset+1);
      if(d.origem==0 && de>0) d.origem=de;
      MudarSegmento(segmento,de,lacuna);
      if(prova_de==0 && de>0) prova_de=de;
      if(saldos[POR_SEGMENTO].inicio==0) saldos[POR_SEGMENTO].inicio=prova_de;
      if(saldos[DESDE_RESET].inicio==0 && !d.aguardando_reset) saldos[DESDE_RESET].inicio=prova_de;
      d.estado=c.estado; d.fonte=c.estabilizado_ate;
      observado=MathMax(relogio,c.confirmado_ate);
      long limite=confirmada && c.segmento==segmento ? c.estabilizado_ate : d.fronteira;
      if(numero>0 && candles[Indice(numero)].consumo_pendente)
        {
         int i=Indice(numero);
         candles[i].consumo_pendente=false;
         if(candles[i].ultimo_segmento==d.segmento) Fotografar(candles[i],false);
         AtualizarCandle(candles[i],0);
        }
      if(!d.aguardando_reset || !reset_de_amostra)
         for(int i=0;i<n;i++) Ingerir(entrada[i],serie,cal,limite);
      d.pendentes=MathMax(0,ultimo_id-d.id);
      if(d.pendentes>0)
        {
         limite=MathMin(limite,d.ultimo-1);
         if(numero>0 && candles[Indice(numero)].fim>d.ultimo)
           {
            int i=Indice(numero);
            candles[i].consumo_pendente=true;
            Fotografar(candles[i],false);
            AtualizarCandle(candles[i],0);
           }
        }
      if(d.aguardando_reset && reset_de_amostra) limite=0;
      d.fronteira=MathMax(d.fronteira,limite);
      Completar(d.fronteira,serie,cal);
      if(numero>0 && candles[Indice(numero)].estado==CvdAberto && observado>=candles[Indice(numero)].fim)
         AtualizarCandle(candles[Indice(numero)],0);
      medicao.lote.Somar(GetMicrosecondCount()-inicio);
     }
   void LerEvidencias(COrderFlowEngine &motor,CSerieCvd &serie,CSessoesCvd &cal,long alvo=0)
     {
      long ultimo=motor.UltimoIdInclusao();
      if(ultimo<=cursor_evidencia) return;
      ulong inicio=GetMicrosecondCount();
      long janela_de,janela_ate;
      long teto=MathMax(alvo,MathMax(motor.cursor.ate,d.ultimo));
      if(motor.FaixaProvisoria(janela_de,janela_ate)) teto=MathMax(teto,janela_ate);
      revisoes.ultimo_fonte=ultimo; revisoes.produzidas=ultimo-revisoes.base;
      revisoes.disponiveis=0;
      long posicao=cursor_evidencia;
      InclusaoTardiaFluxo e;
      bool perdeu;
      while(motor.ProximaInclusao(posicao,e,perdeu))
        {
         revisoes.disponiveis++;
         SSessaoCvd s={};
         SIntervaloFluxo r={};
         if(e.apos)
           {
            cal.Resolver(e.msc,true,s);
            if(!serie.Candle(e.msc,r)) ZeroMemory(r);
           }
         Evidencia(e,false,s.inicio,r.inicio,teto);
        }
      if(posicao>cursor_evidencia)
        {
         EvidenciasIndisponiveis(cursor_evidencia+1,posicao,teto);
         cursor_evidencia=posicao; revisoes.proximo=posicao+1;
        }
      revisoes.pendentes=MathMax(0,ultimo-cursor_evidencia);
      medicao.evidencias.Somar(GetMicrosecondCount()-inicio);
     }
   void Processar(COrderFlowEngine &motor,CSerieCvd &serie,CSessoesCvd &cal,long relogio,long alvo=0)
     {
      ulong inicio=GetMicrosecondCount();
      long primeiro,ultimo;
      ContinuidadeFluxo c;
      motor.Continuidade(c);
      motor.LimitesEstabilizados(primeiro,ultimo);
      EntregaFluxo entrega;
      int n=motor.Ler(cursor,CVD_LOTE,lote,entrega);
      LacunaFluxo lacuna={};
      motor.LacunaDoSegmento(n>0 ? entrega.segmento : c.segmento,lacuna);
      medicao.leitura.Somar(GetMicrosecondCount()-inicio);
      if(n<0)
        {
         d.pendentes=MathMax(0,ultimo-d.id);
         LerEvidencias(motor,serie,cal,alvo);
         return;
        }
      if(entrega.perda && n==0 && primeiro>d.id+1)
        {
         Perda(d.id+1,primeiro-1,c.inicio_msc);
         d.id=primeiro-1;
        }
      ProcessarLote(lote,n,ultimo,c,motor.CoberturaEstabilizada(),lacuna,serie,cal,relogio);
      LerEvidencias(motor,serie,cal,alvo);
     }
   long Primeiro() const { return numero-quantidade+1; }
   long Ultimo() const { return numero; }
   long Sujo() const { return sujo; }
   void Publicado() { sujo=0; }
   bool Consultar(long n,SCandleCvd &c) const
     {
      if(n<Primeiro() || n>numero) return false;
      c=candles[Indice(n)];
      return true;
     }
   bool PorAbertura(long abertura,SCandleCvd &c) const
     {
      long de=Primeiro(),ate=numero+1;
      while(de<ate)
        {
         long meio=de+(ate-de)/2;
         if(candles[Indice(meio)].inicio<abertura) de=meio+1; else ate=meio;
        }
      return Consultar(de,c) && c.inicio==abertura;
     }
   bool PorInstante(long ms,SCandleCvd &c) const
     {
      long de=Primeiro(),ate=numero+1;
      while(de<ate)
        {
         long meio=de+(ate-de)/2;
         if(candles[Indice(meio)].inicio<=ms) de=meio+1; else ate=meio;
        }
      return Consultar(de-1,c) && ms<c.fim;
     }
   string Simbolo() const { return prop.nome; }
   ENUM_TIMEFRAMES Timeframe() const { return periodo; }
   void Dados(SDadosCvd &r) const { r=d; }
   void DadosEvidencias(SDadosEvidenciasCvd &r) const { r=revisoes; }
   void Medicoes(SMedicoesCvd &m) const { m=medicao; }
   void UltimaEvidencia(InclusaoTardiaFluxo &e) const { e=evidencia; }
   void UltimaLacuna(LacunaFluxo &r) const { r=lacuna_fonte; }
   void Saldo(AncoraDeltaCvd a,SSaldoCvd &s) const
     {
      s=saldos[a];
      s.parcial=SaldoParcial(s);
      if(a==DESDE_RESET && (d.origem==0 || d.aguardando_reset)) s.disponivel=false;
     }
   long Bytes() const
     {
      return (long)ArraySize(candles)*sizeof(SCandleCvd)+(long)CVD_LOTE*sizeof(EventoFluxo)+
             sizeof(saldos)+sizeof(d)+sizeof(medicao)+sizeof(revisoes)+sizeof(aguardam_candle);
     }
  };

bool MostrarLinhaCvd(const SCandleCvd &c,AncoraDeltaCvd modo,bool parciais)
  {
   if(!c.cvd[modo].fechou || c.lacuna || c.revisao || c.quebra || c.totais.invalidos>0 || c.consumo_pendente ||
      c.cobertura==CvdAquecendo || c.cobertura==CvdIndisponivel || c.cobertura==CvdNaoObservado ||
      (modo==POR_SESSAO && c.sem_sessao) || (modo==DESDE_RESET && (c.reset_dividido || c.reset_quebra))) return false;
   return parciais || (!c.cvd[modo].parcial && c.cobertura!=CvdParcial);
  }

#endif

