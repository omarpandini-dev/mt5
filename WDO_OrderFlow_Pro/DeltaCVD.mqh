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
   bool negociando;
  };

struct SHorariosCvd
  {
   int quantidade;
   int de[CVD_INTERVALOS],ate[CVD_INTERVALOS];
   bool Adicionar(int inicio,int fim)
     {
      if(inicio<0 || inicio>=86400 || fim<0 || fim>86400 || quantidade>=CVD_INTERVALOS) return false;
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
      int intervalo=-1;
      for(int i=0;i<h.quantidade;i++)
        {
         long de=base+(long)h.de[i]*1000;
         long ate=Limite(base+(long)h.ate[i]*1000);
         fim=MathMax(fim,ate);
         if(ms>=de && ms<ate) intervalo=i;
        }
      if(ms<inicio || (somente_aberta && intervalo<0) || inicio>=fim) return false;
      s.inicio=inicio; s.fim=fim; s.fonte=base==data_especial ? CvdSessaoManual : fonte;
      s.negociando=intervalo>=0;
      if(s.negociando)
        {
         s.de=base+(long)h.de[intervalo]*1000;
         s.ate=Limite(base+(long)h.ate[intervalo]*1000);
        }
      return true;
     }
   bool Dia(long base,int dia,long ms,bool somente_aberta,SSessaoCvd &s) const
     {
      if(base==data_especial) return LocalizarDia(base,ms,somente_aberta,especial,s);
      return LocalizarDia(base,ms,somente_aberta,dias[dia],s);
     }
   long AberturaDia(long base,int dia) const
     {
      if(base==data_especial) return especial.quantidade>0 ? base+(long)especial.de[0]*1000 : 0;
      return dias[dia].quantidade>0 ? base+(long)dias[dia].de[0]*1000 : 0;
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
      data_especial=((long)data*1000/CVD_DIA)*CVD_DIA;
      return de<0 || especial.Adicionar(de,ate);
     }
   void Terminal(const PropriedadesFluxo &p)
     {
      Limpar(p.vencimento,CvdSessaoTerminal);
      for(int dia=0;dia<7;dia++)
         for(uint i=0;i<CVD_INTERVALOS;i++)
           {
            datetime de,ate;
            if(!SymbolInfoSessionTrade(p.nome,(ENUM_DAY_OF_WEEK)dia,i,de,ate)) break;
            if(ate==de) continue;
            Intervalo(dia,(int)((long)de%86400),(int)((long)ate%86400));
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
         long abertura=AberturaDia(base,(int)((base/CVD_DIA+4)%7));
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
   long ancora;
   double abertura,fechamento;
   bool abriu,fechou,parcial;
  };

struct SCandleCvd
  {
   long numero,inicio,fim,sessao,segmento,ultimo_segmento,estabilizado_ate;
   SFlowTotals totais;
   SPontoCvd cvd[CVD_ANCORAS];
   bool lacuna,revisao,quebra,parcial,sem_sessao,ponta_dividida,consumo_pendente;
   long grupo_ms;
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
   long validos,invalidos;
   long perda_id_de,perda_id_ate,lacuna_de,lacuna_ate;
   long vistos_sessao;
   bool aguardando_reset;
   EstadoFluxo estado;
  };

struct SMedicoesCvd
  {
   MedicaoFluxo leitura,candles,delta,cvd,sessao,segmento,lote;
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
   LacunaFluxo lacuna_fonte;
   long cursor_evidencia,numero,sujo,ultimo_candle,prova_de,perda_ate,perda_de,observado,varrido,ultimo_examinado;
   bool quebra_pendente;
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
         if(abertura || c.cvd[a].ancora!=s.id)
           {
            c.cvd[a].ancora=s.id;
            c.cvd[a].abertura=s.valor;
            c.cvd[a].abriu=s.id>0 && s.inicio>0 && s.inicio<=c.inicio;
           }
         c.cvd[a].fechamento=s.valor;
         c.cvd[a].fechou=s.disponivel;
         c.cvd[a].parcial=SaldoParcial(s) || c.parcial || c.lacuna || c.revisao || c.consumo_pendente || c.totais.invalidos>0 ||
                          (c.totais.negocios>0 && !Classificado(c.totais)) ||
                          (a==POR_SESSAO && c.sem_sessao);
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
      saldos[POR_SESSAO].Abrir(s.inicio,s.inicio,prova_de==0 || prova_de>s.inicio || d.ultimo_sem_sessao>=s.inicio);
      medicao.sessao.Somar(GetMicrosecondCount()-inicio);
     }
   void Marcar(long de,long ate,long segmento,bool revisao,bool todos=false,long sessao_afetada=0)
     {
      if(ate<de || de<=0) return;
      for(long n=numero;n>numero-quantidade;n--)
        {
         int i=Indice(n);
         SCandleCvd c=candles[i];
         if(c.fim<=de) break;
         bool atingido=todos || (segmento>=c.segmento && segmento<=c.ultimo_segmento);
         if(c.inicio<=ate && atingido)
           {
            c.lacuna|=!revisao; c.revisao|=revisao; c.extremos_validos=false;
            Qualidade(c);
            Sujar(n);
           }
         // A revisão modifica a qualidade dos saldos dependentes, com o valor observado preservado.
         if(c.cvd[DESDE_RESET].ancora>0) c.cvd[DESDE_RESET].parcial=true;
         if(atingido) c.cvd[POR_SEGMENTO].parcial=true;
         if(c.sessao>0 && (c.sessao==sessao_afetada || (c.inicio<=ate && atingido)))
            c.cvd[POR_SESSAO].parcial=true;
         Sujar(n);
         candles[i]=c;
        }
     }
   void RegistrarLacuna(long de,long ate)
     {
      if(de<=0) de=MathMax(1,MathMax(d.origem,d.ultimo));
      ate=MathMax(de,ate);
      d.lacuna_de=de; d.lacuna_ate=ate; d.interrupcoes++;
      Marcar(de,ate,d.segmento,false,true,saldos[POR_SESSAO].id);
      quebra_pendente=true; perda_de=de; perda_ate=ate;
      for(int a=0;a<CVD_ANCORAS;a++) if(saldos[a].id>0) saldos[a].parcial=true;
     }
   void MudarSegmento(long novo,long de,const LacunaFluxo &lacuna)
     {
      if(novo<=0 || novo==d.segmento) return;
      ulong inicio=GetMicrosecondCount();
      d.segmento_anterior=d.segmento;
      if(d.segmento>0)
        {
         long borda=d.fronteira>0 ? d.fronteira+1 : d.ultimo;
         if(lacuna.de>0 && borda>0) borda=MathMin(borda,lacuna.de);
         RegistrarLacuna(borda,MathMax(lacuna.ate,de>0 ? de-1 : 0));
        }
      d.segmento=novo; d.fronteira=0; prova_de=MathMax(de,perda_ate>0 ? perda_ate+1 : 0);
      if(lacuna.segmento==novo) lacuna_fonte=lacuna;
      saldos[POR_SEGMENTO].Abrir(novo,prova_de,false);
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
      candles[i].quebra=quebra_pendente || candles[i].lacuna || separacao;
      candles[i].parcial=prova_de==0 || r.inicio<prova_de || candles[i].sem_sessao;
      candles[i].extremos_validos=!candles[i].parcial && !candles[i].lacuna;
      candles[i].grupo_saldo=saldos[POR_SEGMENTO].valor;
      candles[i].maxima_segmento=saldos[POR_SEGMENTO].valor;
      candles[i].minima_segmento=saldos[POR_SEGMENTO].valor;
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
      int j=serie.PrimeiroApos(MathMax(piso,MathMax(ultimo_candle,ultimo_examinado)));
      SIntervaloFluxo r;
      while(serie.Intervalo(j++,r) && r.fim-1<=ate)
        {
         ultimo_examinado=r.inicio;
         SSessaoCvd s;
         bool negociando=cal.Negociacao(r.inicio,s) && r.fim<=s.ate;
         bool falta=perda_de>0 && perda_de<r.fim && perda_ate>=r.inicio;
         if(!falta && (!negociando || r.inicio<prova_de)) continue;
         if(negociando && saldos[POR_SESSAO].id!=s.inicio)
           {
            AbrirSessao(s);
            d.excluidos_sessao=d.processados;
           }
         if(!falta)
            for(int a=0;a<CVD_ANCORAS;a++)
               if(saldos[a].id>0 && saldos[a].primeiro==0) saldos[a].disponivel=true;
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
         Perda(e.id,e.id,MathMax(ms,d.ultimo));
         return;
        }
      if(d.aguardando_reset || (d.marco_reset>0 && ms<=d.marco_reset))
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
      if(reg.valido) d.validos++; else d.invalidos++;
      if(existe)
        {
         candles[i].totais.Adicionar(t);
         if(t.invalidos>0) candles[i].extremos_validos=false;
        }
      medicao.delta.Somar(GetMicrosecondCount()-inicio);

      inicio=GetMicrosecondCount();
      saldos[POR_SEGMENTO].Somar(t,ms);
      saldos[DESDE_RESET].Somar(t,ms);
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
      ZeroMemory(d); ZeroMemory(cursor); ZeroMemory(evidencia); ZeroMemory(lacuna_fonte);
      ZeroMemory(saldos); ZeroMemory(medicao);
      d.geracao=geracao; d.id=ultimo_id; cursor.id=ultimo_id; cursor_evidencia=ultima_evidencia;
      d.marco_reset=marco; d.aguardando_reset=aguardar;
      quantidade=0; numero=0; sujo=0; ultimo_candle=0; prova_de=0; perda_ate=0; perda_de=0;
      observado=0; varrido=0; ultimo_examinado=0;
      quebra_pendente=false;
      saldos[DESDE_RESET].Abrir(d.geracao,marco>0 ? marco+1 : 0,false);
     }
   void FixarReset(long ms)
     {
      if(d.aguardando_reset && ms>0)
        {
         d.aguardando_reset=false; d.marco_reset=ms; saldos[DESDE_RESET].inicio=ms+1;
        }
     }
   void Perda(long de,long ate,long ms)
     {
      if(ate<de) return;
      d.perdidos+=ate-de+1; d.perda_id_de=de; d.perda_id_ate=ate;
      RegistrarLacuna(d.fronteira>0 ? MathMin(d.fronteira+1,d.ultimo) : d.ultimo,ms);
      prova_de=perda_ate+1;
     }
   void Evidencia(const InclusaoTardiaFluxo &e,bool perdeu=false,long sessao_afetada=0)
     {
      if(e.id<=evidencia.id && !perdeu) return;
      if(perdeu)
        {
         d.evidencias_perdidas++;
         Marcar(MathMax(1,d.origem),MathMax(d.fronteira,d.ultimo),d.segmento,true,true);
         quebra_pendente=true;
         for(int a=0;a<CVD_ANCORAS;a++) if(saldos[a].id>0) saldos[a].parcial=true;
        }
      if(e.id<=evidencia.id || !e.apos || (d.marco_reset>0 && e.ate<=d.marco_reset)) return;
      evidencia=e; d.inclusoes++;
      Marcar(e.de,e.ate,e.segmento,true,false,sessao_afetada);
      saldos[DESDE_RESET].parcial=true;
      if(e.segmento==d.segmento) saldos[POR_SEGMENTO].parcial=true;
      if(saldos[POR_SESSAO].id>0 && (saldos[POR_SESSAO].id==sessao_afetada ||
         (sessao_afetada==0 && e.ate>=saldos[POR_SESSAO].inicio))) saldos[POR_SESSAO].parcial=true;
     }
   // A fonte de produção chama este ponto após Ler. Testes entregam lotes sintéticos publicados.
   void ProcessarLote(const EventoFluxo &entrada[],int n,long ultimo_id,const ContinuidadeFluxo &c,
                     bool confirmada,const LacunaFluxo &lacuna,CSerieCvd &serie,CSessoesCvd &cal,long relogio=0)
     {
      ulong inicio=GetMicrosecondCount();
      long segmento=n>0 ? entrada[0].segmento : c.segmento;
      long de=segmento==c.segmento ? c.inicio_msc : (lacuna.ate>0 ? lacuna.ate+1 : 0);
      if(d.marco_reset>0) de=MathMax(de,d.marco_reset+1);
      if(d.origem==0 && de>0) d.origem=de;
      MudarSegmento(segmento,de,lacuna);
      if(prova_de==0 && de>0) prova_de=de;
      if(saldos[POR_SEGMENTO].inicio==0) saldos[POR_SEGMENTO].inicio=prova_de;
      if(saldos[DESDE_RESET].inicio==0) saldos[DESDE_RESET].inicio=prova_de;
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
      if(!d.aguardando_reset)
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
      if(d.aguardando_reset) limite=0;
      d.fronteira=MathMax(d.fronteira,limite);
      Completar(d.fronteira,serie,cal);
      if(numero>0 && candles[Indice(numero)].estado==CvdAberto && observado>=candles[Indice(numero)].fim)
         AtualizarCandle(candles[Indice(numero)],0);
      medicao.lote.Somar(GetMicrosecondCount()-inicio);
     }
   void Processar(COrderFlowEngine &motor,CSerieCvd &serie,CSessoesCvd &cal,long relogio)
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
      if(n<0) { d.pendentes=MathMax(0,ultimo-d.id); return; }
      if(entrega.perda && n==0 && primeiro>d.id+1)
        {
         Perda(d.id+1,primeiro-1,c.inicio_msc);
         d.id=primeiro-1;
        }
      ProcessarLote(lote,n,ultimo,c,motor.CoberturaEstabilizada(),lacuna,serie,cal,relogio);
      InclusaoTardiaFluxo e;
      bool perdeu;
      while(motor.ProximaInclusao(cursor_evidencia,e,perdeu))
        {
         SSessaoCvd s={};
         if(e.apos) cal.Resolver(e.msc,true,s);
         Evidencia(e,perdeu,s.inicio);
        }
      if(perdeu) { ZeroMemory(e); Evidencia(e,true); }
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
   string Simbolo() const { return prop.nome; }
   ENUM_TIMEFRAMES Timeframe() const { return periodo; }
   void Dados(SDadosCvd &r) const { r=d; }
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
             sizeof(saldos)+sizeof(d)+sizeof(medicao);
     }
  };

bool MostrarLinhaCvd(const SCandleCvd &c,AncoraDeltaCvd modo,bool parciais)
  {
   if(!c.cvd[modo].fechou || c.lacuna || c.revisao || c.quebra || c.totais.invalidos>0 || c.consumo_pendente ||
      c.cobertura==CvdAquecendo || c.cobertura==CvdIndisponivel || c.cobertura==CvdNaoObservado ||
      (modo==POR_SESSAO && c.sem_sessao)) return false;
   return parciais || (!c.cvd[modo].parcial && c.cobertura!=CvdParcial);
  }

#endif

