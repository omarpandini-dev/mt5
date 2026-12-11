#ifndef WDO_FLOW_AGGREGATION_MQH
#define WDO_FLOW_AGGREGATION_MQH

#include "OrderFlow.mqh"

#define FA_JANELAS 7
#define FA_SERIES 6

enum MetodoVolumeRelativo { ReferenciaMedia, ReferenciaMediana, ReferenciaPercentil };
enum SerieVolume { SerieTotal, SerieCompra, SerieVenda, SerieNegocios, SerieIntensidadeCompra, SerieIntensidadeVenda };
enum CriterioNivel { RankingCompra, RankingVenda, RankingTotal, RankingDeltaPositivo, RankingDeltaNegativo,
                      RankingNegocios, RankingIntensidade, RankingPreco, RankingIntensidadeCompra, RankingIntensidadeVenda };
enum EstadoAgregacao { FAAquecendo, FAElegivel, FASemNegocios, FAParcial, FALacuna, FAClassificacao,
                       FAPerda, FAReferencia, FAProvisorio, FADesconectado, FADesatualizado };
enum EstadoPeriodoFluxo { PeriodoAberto, PeriodoAguardando, PeriodoEstabilizado, PeriodoParcial, PeriodoLacuna };

string NomeAgregacao(EstadoAgregacao estado)
  {
   switch(estado)
     {
      case FAElegivel: return "ELEGÍVEL";
      case FASemNegocios: return "SEM NEGÓCIOS COM COBERTURA OBSERVADA";
      case FAParcial: return "COBERTURA PARCIAL";
      case FALacuna: return "ATRAVESSA LACUNA";
      case FAClassificacao: return "CLASSIFICAÇÃO INSUFICIENTE";
      case FAPerda: return "PERDA NO BUFFER";
      case FAReferencia: return "REFERÊNCIA ESTATÍSTICA INSUFICIENTE";
      case FAProvisorio: return "PROVISÓRIO";
      case FADesconectado: return "DESCONECTADO";
      case FADesatualizado: return "DESATUALIZADO";
     }
   return "AQUECENDO";
  }

struct SFlowAggregationConfig
  {
   int segundos[FA_JANELAS];
   int retencao,niveis,lote,referencias,aquecimento,candles,sessoes;
   double min_volume_pct,min_negocios_pct;
   bool reiniciar_referencia;
   ENUM_TIMEFRAMES timeframe;
   MetodoVolumeRelativo metodo;
   void Padrao()
     {
      segundos[0]=1; segundos[1]=3; segundos[2]=5; segundos[3]=10;
      segundos[4]=15; segundos[5]=30; segundos[6]=60;
      retencao=50000; niveis=2048; lote=512; referencias=60; aquecimento=20;
      candles=256; sessoes=8; min_volume_pct=95; min_negocios_pct=95;
      reiniciar_referencia=true; timeframe=PERIOD_M1; metodo=ReferenciaMediana;
     }
   bool Valida() const
     {
      if(segundos[0]<1 || segundos[FA_JANELAS-1]>300) return false;
      for(int i=1;i<FA_JANELAS;i++) if(segundos[i]<=segundos[i-1]) return false;
      return retencao>=1 && retencao<=200000 && niveis>=1 && niveis<=16384 &&
             lote>=1 && lote<=4096 && referencias>=1 && referencias<=300 &&
             aquecimento>=1 && aquecimento<=referencias && candles>=1 && candles<=2048 &&
             sessoes>=1 && sessoes<=64 && metodo>=ReferenciaMedia && metodo<=ReferenciaPercentil &&
             MathIsValidNumber(min_volume_pct) && min_volume_pct>=0 && min_volume_pct<=100 &&
             MathIsValidNumber(min_negocios_pct) && min_negocios_pct>=0 && min_negocios_pct<=100 &&
             (timeframe==PERIOD_M1 || timeframe==PERIOD_M2 || timeframe==PERIOD_M3 ||
              timeframe==PERIOD_M5 || timeframe==PERIOD_M15);
     }
  };

// N/D tem representação explícita. Zero pode ser um valor medido.
struct SRazaoFluxo
  {
   double valor;
   bool disponivel;
  };
SRazaoFluxo RazaoFluxo(double parte,double denominador,double escala=1.0)
  {
   SRazaoFluxo r={};
   if(denominador>0)
     {
      r.valor=(parte/denominador)*escala;
      r.disponivel=MathIsValidNumber(r.valor);
      if(!r.disponivel) r.valor=0;
     }
   return r;
  }

struct SFlowTotals
  {
   double compra,venda,ambiguo,desconhecido,maior,maior_compra,maior_venda,preco_x_volume;
   int negocios,compras,vendas,ambiguos,desconhecidos,invalidos;
   long primeiro,ultimo,preco_primeiro,preco_ultimo,minimo,maximo;
   int no_primeiro,no_ultimo;
   double Classificado() const { return compra+venda; }
   double SemClassificacao() const { return ambiguo+desconhecido; }
   double Total() const { return Classificado()+SemClassificacao(); }
   double Delta() const { return compra-venda; }
   // O saldo observado exige volume classificado ou um recorte vazio com cobertura.
   SRazaoFluxo DeltaObservado(bool vazio_coberto=false) const
     {
      SRazaoFluxo r={};
      if(Classificado()>0 || (vazio_coberto && negocios==0))
        {
         double delta=Delta();
         if(MathIsValidNumber(delta)) { r.valor=delta; r.disponivel=true; }
        }
      return r;
     }
   SRazaoFluxo DeltaPct() const { return RazaoFluxo(Delta(),Classificado(),100); }
   SRazaoFluxo PredCompra() const { return RazaoFluxo(compra,Classificado(),100); }
   SRazaoFluxo PredVenda() const { return RazaoFluxo(venda,Classificado(),100); }
   SRazaoFluxo CoberturaVolume() const { return RazaoFluxo(Classificado(),Total(),100); }
   SRazaoFluxo CoberturaNegocios() const { return RazaoFluxo(compras+vendas,negocios,100); }
   SRazaoFluxo Media() const { return RazaoFluxo(Total(),negocios); }
   SRazaoFluxo MediaCompra() const { return RazaoFluxo(compra,compras); }
   SRazaoFluxo MediaVenda() const { return RazaoFluxo(venda,vendas); }
   SRazaoFluxo PrecoMedio() const { return RazaoFluxo(preco_x_volume,Total()); }

   void Adicionar(const SFlowTotals &b)
     {
      invalidos+=b.invalidos;
      if(b.negocios==0) return;
      if(negocios==0)
        {
         int faltantes=invalidos;
         this=b;
         invalidos=faltantes;
         return;
        }
      compra+=b.compra; venda+=b.venda; ambiguo+=b.ambiguo; desconhecido+=b.desconhecido;
      maior=MathMax(maior,b.maior); maior_compra=MathMax(maior_compra,b.maior_compra);
      maior_venda=MathMax(maior_venda,b.maior_venda); preco_x_volume+=b.preco_x_volume;
      negocios+=b.negocios; compras+=b.compras; vendas+=b.vendas;
      ambiguos+=b.ambiguos; desconhecidos+=b.desconhecidos;
      minimo=MathMin(minimo,b.minimo); maximo=MathMax(maximo,b.maximo);
      if(b.primeiro<primeiro)
        { primeiro=b.primeiro; preco_primeiro=b.preco_primeiro; no_primeiro=b.no_primeiro; }
      else if(b.primeiro==primeiro)
        {
         preco_primeiro=MathMin(preco_primeiro,b.preco_primeiro);
         no_primeiro+=b.no_primeiro;
        }
      if(b.ultimo>ultimo)
        { ultimo=b.ultimo; preco_ultimo=b.preco_ultimo; no_ultimo=b.no_ultimo; }
      else if(b.ultimo==ultimo)
        {
         preco_ultimo=MathMax(preco_ultimo,b.preco_ultimo);
         no_ultimo+=b.no_ultimo;
        }
     }
  };

struct SWindowQuality
  {
   EstadoAgregacao temporal,agressor,referencia;
   long segmento,anterior,de_exclusivo,ate;
   bool VolumeElegivel() const { return temporal==FAElegivel || temporal==FASemNegocios; }
  };

struct SWindowFlow
  {
   int segundos,niveis;
   double grade;
   SFlowTotals totais;
   SWindowQuality qualidade;
   SRazaoFluxo DeltaObservado() const { return totais.DeltaObservado(qualidade.temporal==FASemNegocios); }
   double NegociosPorSegundo() const { return (double)totais.negocios/segundos; }
   double VolumePorSegundo() const { return totais.Total()/segundos; }
   double CompraPorSegundo() const { return totais.compra/segundos; }
   double VendaPorSegundo() const { return totais.venda/segundos; }
   double ComprasPorSegundo() const { return (double)totais.compras/segundos; }
   double VendasPorSegundo() const { return (double)totais.vendas/segundos; }
   long AmplitudeTicks() const { return totais.maximo-totais.minimo; }
   double AmplitudePontos() const { return PrecoDoIndice(AmplitudeTicks(),grade); }
   bool Deslocamento(long &ticks,double &pontos) const
     {
      ticks=0; pontos=0;
      if(totais.no_primeiro!=1 || totais.no_ultimo!=1) return false;
      ticks=totais.preco_ultimo-totais.preco_primeiro;
      pontos=PrecoDoIndice(ticks,grade);
      return true;
     }
   double VolumeClassificadoPorTick() const { return totais.Classificado()/MathMax(1,AmplitudeTicks()); }
   double CompraPorTick() const { return totais.compra/MathMax(1,AmplitudeTicks()); }
   double VendaPorTick() const { return totais.venda/MathMax(1,AmplitudeTicks()); }
  };

struct SPriceLevelFlow
  {
   long indice;
   SFlowTotals totais;
   SRazaoFluxo concentracao_compra,concentracao_venda,concentracao_total;
  };
struct SPriceRangeFlow
  {
   long inferior,superior;
   int niveis;
   SFlowTotals totais;
   SWindowQuality qualidade;
   SRazaoFluxo DeltaObservado() const { return totais.DeltaObservado(qualidade.temporal==FASemNegocios); }
  };

struct SVolumeBaseline
  {
   int amostras;
   long primeiro_fim,ultimo_fim,primeiro_segmento,ultimo_segmento;
   double media,mediana,desvio,p50,p75,p90,p95,p99,maior;
   bool pronta,tem_desvio;
  };
enum EstadoVolumeRelativo { RelativoDisponivel, RelativoAquecendo, RelativoZero, RelativoJanelaInvalida, RelativoSemSessao };
struct SVolumeRelativo
  {
   EstadoVolumeRelativo estado;
   double valor;
  };

struct SPeriodoFluxo
  {
   long inicio,fim,segmento,estabilizado_ate,observado_ate;
   bool parcial,lacuna;
   SFlowTotals totais;
   EstadoPeriodoFluxo Estado() const
     {
      if(lacuna) return PeriodoLacuna;
      if(parcial || totais.invalidos>0) return PeriodoParcial;
      if(estabilizado_ate>=fim-1) return PeriodoEstabilizado;
      if(observado_ate>=fim) return PeriodoAguardando;
      return PeriodoAberto;
     }
  };

struct SIntervaloFluxo { long inicio,fim; };

// Calendário em horário do servidor, com limites [início,fim).
// A implementação é substituível para testes em memória.
class CCalendarioAgregacao
  {
public:
   virtual bool Candle(const PropriedadesFluxo &p,ENUM_TIMEFRAMES tf,long ms,SIntervaloFluxo &r)
     {
      int pos=iBarShift(p.nome,tf,(datetime)(ms/1000),false);
      if(pos<0) return false;
      datetime abertura[1];
      if(CopyTime(p.nome,tf,pos,1,abertura)!=1 || abertura[0]<=0) return false;
      r.inicio=(long)abertura[0]*1000;
      r.fim=r.inicio+(long)PeriodSeconds(tf)*1000;
      return ms>=r.inicio && ms<r.fim;
     }
   virtual bool Sessao(const PropriedadesFluxo &p,long ms,SIntervaloFluxo &r)
     {
      if(ms<=0 || (p.vencimento>0 && ms>=(long)p.vencimento*1000)) return false;
      MqlDateTime data={};
      if(!TimeToStruct((datetime)(ms/1000),data)) return false;
      long meia_noite=(ms/86400000)*86400000;
      for(int anterior=0;anterior<=1;anterior++)
        {
         ENUM_DAY_OF_WEEK dia=(ENUM_DAY_OF_WEEK)((data.day_of_week+7-anterior)%7);
         long base=meia_noite-anterior*86400000;
         for(uint i=0;i<32;i++)
           {
            datetime de,ate;
            if(!SymbolInfoSessionTrade(p.nome,dia,i,de,ate)) break;
            long inicio=(long)de%86400,fim=(long)ate%86400;
            if(inicio==fim && ate<=de) continue;
            if(fim<=inicio) fim+=86400;
            r.inicio=base+inicio*1000;
            r.fim=base+fim*1000;
            if(p.vencimento>0) r.fim=MathMin(r.fim,(long)p.vencimento*1000);
            if(ms>=r.inicio && ms<r.fim) return true;
           }
        }
      return false;
     }
  };

class CPeriodosAgregados
  {
private:
   SPeriodoFluxo valores[];
   int proximo,quantidade;
   int Atual() const { return quantidade==0 ? -1 : (proximo+ArraySize(valores)-1)%ArraySize(valores); }
public:
   bool Configurar(int capacidade) { Limpar(); return ArrayResize(valores,capacidade)==capacidade; }
   void Limpar() { proximo=0; quantidade=0; }
   long Bytes() const { return (long)ArraySize(valores)*sizeof(SPeriodoFluxo); }
   void Observar(long segmento,long mercado_lido,long limite_coberto)
     {
      int i=Atual();
      if(i<0 || valores[i].segmento!=segmento) return;
      valores[i].observado_ate=MathMax(valores[i].observado_ate,mercado_lido);
      valores[i].estabilizado_ate=MathMax(valores[i].estabilizado_ate,limite_coberto);
     }
   void Marcar(long segmento,long de,long ate,bool lacuna)
     {
      for(int j=0;j<quantidade;j++)
        {
         int i=(proximo+ArraySize(valores)-1-j)%ArraySize(valores);
         if(valores[i].segmento!=segmento || valores[i].fim<=de || valores[i].inicio>ate) continue;
         valores[i].parcial=true;
         valores[i].lacuna|=lacuna;
        }
     }
   void Adicionar(const SIntervaloFluxo &intervalo,long segmento,long cobertura_de,
                  const SFlowTotals &negocio,bool parcial,bool lacuna)
     {
      int i=Atual();
      if(i<0 || valores[i].inicio!=intervalo.inicio || valores[i].fim!=intervalo.fim ||
         valores[i].segmento!=segmento)
        {
         i=proximo;
         proximo=(proximo+1)%ArraySize(valores);
         quantidade=MathMin(quantidade+1,ArraySize(valores));
         ZeroMemory(valores[i]);
         valores[i].inicio=intervalo.inicio; valores[i].fim=intervalo.fim; valores[i].segmento=segmento;
         valores[i].parcial=cobertura_de<=0 || cobertura_de>intervalo.inicio;
        }
      valores[i].parcial|=parcial;
      valores[i].lacuna|=lacuna;
      valores[i].totais.Adicionar(negocio);
     }
   bool Consultar(int deslocamento,SPeriodoFluxo &r) const
     {
      if(deslocamento<0 || deslocamento>=quantidade) return false;
      r=valores[(proximo+ArraySize(valores)-1-deslocamento)%ArraySize(valores)];
      return true;
     }
  };

// Duas árvores AVL de índices por registro do anel. Uma indexa todos os timestamps,
// a outra agrupa por preço. O registro de mercado é compartilhado entre as árvores.
struct SRegistroAgregado { long msc,indice; double volume; LadoNegocio lado; bool valido; int nivel; };
struct SNoAgregado
  {
   int esquerda,direita,altura;
   long de,ate;
   SFlowTotals soma;
  };

class CArvoreFluxo
  {
private:
   SNoAgregado nos[];
   double grade;
   int Altura(int no) const { return no<0 ? 0 : nos[no].altura; }
   void Atualizar(int no,const SRegistroAgregado &registros[])
     {
      int esq=nos[no].esquerda,dir=nos[no].direita;
      SFlowTotals soma;
      Negocio(registros[no],soma);
      nos[no].de=registros[no].msc; nos[no].ate=registros[no].msc;
      if(esq>=0)
        {
         soma.Adicionar(nos[esq].soma);
         nos[no].de=nos[esq].de;
        }
      if(dir>=0)
        {
         soma.Adicionar(nos[dir].soma);
         nos[no].ate=nos[dir].ate;
        }
      nos[no].soma=soma;
      nos[no].altura=1+MathMax(Altura(esq),Altura(dir));
     }
   int GirarEsquerda(int raiz,const SRegistroAgregado &registros[])
     {
      int nova=nos[raiz].direita;
      nos[raiz].direita=nos[nova].esquerda;
      nos[nova].esquerda=raiz;
      Atualizar(raiz,registros);
      Atualizar(nova,registros);
      return nova;
     }
   int GirarDireita(int raiz,const SRegistroAgregado &registros[])
     {
      int nova=nos[raiz].esquerda;
      nos[raiz].esquerda=nos[nova].direita;
      nos[nova].direita=raiz;
      Atualizar(raiz,registros);
      Atualizar(nova,registros);
      return nova;
     }
   int Balancear(int raiz,const SRegistroAgregado &registros[])
     {
      Atualizar(raiz,registros);
      int esq=nos[raiz].esquerda,dir=nos[raiz].direita;
      int diferenca=Altura(dir)-Altura(esq);
      if(diferenca>1)
        {
         if(Altura(nos[dir].esquerda)>Altura(nos[dir].direita))
            nos[raiz].direita=GirarDireita(dir,registros);
         return GirarEsquerda(raiz,registros);
        }
      if(diferenca<-1)
        {
         if(Altura(nos[esq].direita)>Altura(nos[esq].esquerda))
            nos[raiz].esquerda=GirarEsquerda(esq,registros);
         return GirarDireita(raiz,registros);
        }
      return raiz;
     }
public:
   bool Configurar(int capacidade,double tick)
     { grade=tick; return ArrayResize(nos,capacidade)==capacidade; }
   void Grade(double tick) { grade=tick; }
   long Bytes() const { return (long)ArraySize(nos)*sizeof(SNoAgregado); }
   void Negocio(const SRegistroAgregado &e,SFlowTotals &s) const
     {
      ZeroMemory(s);
      if(!e.valido) { s.invalidos=1; return; }
      s.negocios=1; s.maior=e.volume;
      s.preco_x_volume=PrecoDoIndice(e.indice,grade)*e.volume;
      s.primeiro=e.msc; s.ultimo=e.msc; s.no_primeiro=1; s.no_ultimo=1;
      s.minimo=e.indice; s.maximo=e.indice; s.preco_primeiro=e.indice; s.preco_ultimo=e.indice;
      switch(e.lado)
        {
         case Comprador: s.compra=e.volume; s.compras=1; s.maior_compra=e.volume; break;
         case Vendedor: s.venda=e.volume; s.vendas=1; s.maior_venda=e.volume; break;
         case Ambiguo: s.ambiguo=e.volume; s.ambiguos=1; break;
         default: s.desconhecido=e.volume; s.desconhecidos=1; break;
        }
     }
   int Inserir(int raiz,int no,const SRegistroAgregado &registros[])
     {
      if(raiz<0)
        {
         nos[no].esquerda=-1; nos[no].direita=-1;
         Atualizar(no,registros);
         return no;
        }
      nos[raiz].direita=Inserir(nos[raiz].direita,no,registros);
      return Balancear(raiz,registros);
     }
   int RetirarPrimeiro(int raiz,const SRegistroAgregado &registros[])
     {
      if(nos[raiz].esquerda<0) return nos[raiz].direita;
      nos[raiz].esquerda=RetirarPrimeiro(nos[raiz].esquerda,registros);
      return Balancear(raiz,registros);
     }
   bool Intersecta(int raiz,long de_exclusivo,long ate) const
     { return raiz>=0 && nos[raiz].ate>de_exclusivo && nos[raiz].de<=ate; }
   void Somar(int raiz,long de_exclusivo,long ate,const SRegistroAgregado &registros[],SFlowTotals &r) const
     {
      if(!Intersecta(raiz,de_exclusivo,ate)) return;
      if(nos[raiz].de>de_exclusivo && nos[raiz].ate<=ate)
        {
         r.Adicionar(nos[raiz].soma);
         return;
        }
      Somar(nos[raiz].esquerda,de_exclusivo,ate,registros,r);
      if(registros[raiz].msc>de_exclusivo && registros[raiz].msc<=ate)
        {
         SFlowTotals soma;
         Negocio(registros[raiz],soma);
         r.Adicionar(soma);
        }
      Somar(nos[raiz].direita,de_exclusivo,ate,registros,r);
     }
  };

struct SNivelAgregado { long indice; int raiz,proximo,anterior,ordem; };
struct SAmostraVolume
  {
   long fim,segmento;
   double valores[FA_SERIES];
   bool agressor,valida;
  };
struct SCacheVolume
  {
   SVolumeBaseline resumo;
   long revisao;
  };

class CReferenciaAgregada
  {
private:
   SAmostraVolume dados[];
   double ordenados[],trabalho[];
   SCacheVolume cache[FA_SERIES];
   int proximo,quantidade,capacidade,minimo;
   long revisao,ultimo_fim_incluido;
   double Percentil(int n,double p) const
     {
      double pos=(n-1)*p;
      int inferior=(int)pos;
      return trabalho[inferior]+(trabalho[MathMin(n-1,inferior+1)]-trabalho[inferior])*(pos-inferior);
     }
   bool Usa(const SAmostraVolume &a,int serie,long limite) const
     {
      return a.valida && a.fim<=limite &&
             (serie==SerieTotal || serie==SerieNegocios || a.agressor);
     }
public:
   bool Configurar(int maximo,int aquecimento)
     {
      capacidade=maximo; minimo=aquecimento;
      Limpar();
      return ArrayResize(dados,maximo+2)==maximo+2 &&
             ArrayResize(ordenados,maximo*FA_SERIES)==maximo*FA_SERIES;
     }
   void Limpar()
     {
      proximo=0; quantidade=0; ultimo_fim_incluido=0; revisao=1;
      ZeroMemory(cache);
     }
   long Bytes() const
     {
      return (long)ArraySize(dados)*sizeof(SAmostraVolume)+
             (ArraySize(ordenados)+capacidade)*sizeof(double)+sizeof(cache);
     }
   void Invalidar(long segmento,long de,long ate,int duracao)
     {
      for(int i=0;i<quantidade;i++)
        {
         int slot=(proximo+ArraySize(dados)-1-i)%ArraySize(dados);
         if(dados[slot].valida && dados[slot].segmento==segmento && dados[slot].fim>=de && dados[slot].fim-duracao<ate)
           { dados[slot].valida=false; revisao++; }
        }
     }
   void Adicionar(long fim,long segmento,const SFlowTotals &t,int segundos,bool agressor,long limite)
     {
      dados[proximo].fim=fim; dados[proximo].segmento=segmento;
      dados[proximo].agressor=agressor; dados[proximo].valida=true;
      dados[proximo].valores[SerieTotal]=t.Total();
      dados[proximo].valores[SerieCompra]=t.compra; dados[proximo].valores[SerieVenda]=t.venda;
      dados[proximo].valores[SerieNegocios]=t.negocios;
      dados[proximo].valores[SerieIntensidadeCompra]=t.compra/segundos;
      dados[proximo].valores[SerieIntensidadeVenda]=t.venda/segundos;
      if(fim<=limite || quantidade==ArraySize(dados)) revisao++;
      proximo=(proximo+1)%ArraySize(dados); quantidade=MathMin(quantidade+1,ArraySize(dados));
     }
   void Atualizar(long limite)
     {
      long ultimo=0;
      for(int j=0;j<quantidade;j++)
        {
         int i=(proximo+ArraySize(dados)-1-j)%ArraySize(dados);
         if(Usa(dados[i],SerieTotal,limite)) { ultimo=dados[i].fim; break; }
        }
      if(ultimo==ultimo_fim_incluido) return;
      ultimo_fim_incluido=ultimo;
      revisao++;
     }
   void Preparar(long limite)
     {
      for(int serie=0;serie<FA_SERIES;serie++)
        {
         if(cache[serie].revisao==revisao) continue;
         SVolumeBaseline r={};
         int n=0;
         double media=0,m2=0;
         if(ArrayResize(trabalho,capacidade,capacidade)!=capacidade) continue;
         for(int j=0;j<quantidade && n<capacidade;j++)
           {
            int i=(proximo+ArraySize(dados)-1-j)%ArraySize(dados);
            if(!Usa(dados[i],serie,limite)) continue;
            if(n==0) { r.ultimo_fim=dados[i].fim; r.ultimo_segmento=dados[i].segmento; }
            r.primeiro_fim=dados[i].fim; r.primeiro_segmento=dados[i].segmento;
            double v=dados[i].valores[serie],diferenca=v-media;
            trabalho[n++]=v;
            media+=diferenca/n;
            m2+=diferenca*(v-media);
           }
         r.amostras=n; r.pronta=n>=minimo; r.media=media;
         if(n>0)
           {
            ArrayResize(trabalho,n,capacidade);
            ArraySort(trabalho);
            int base=serie*capacidade;
            ArrayCopy(ordenados,trabalho,base,0,n);
            r.maior=trabalho[n-1]; r.mediana=Percentil(n,0.50); r.p50=r.mediana;
            r.p75=Percentil(n,0.75); r.p90=Percentil(n,0.90);
            r.p95=Percentil(n,0.95); r.p99=Percentil(n,0.99);
            r.tem_desvio=n>1;
            if(r.tem_desvio) r.desvio=MathSqrt(MathMax(0,m2/(n-1)));
           }
         cache[serie].resumo=r;
         cache[serie].revisao=revisao;
        }
     }
   void Consultar(int serie,SVolumeBaseline &r) const { r=cache[serie].resumo; }
   SVolumeRelativo Relativo(int serie,double atual,MetodoVolumeRelativo metodo,bool elegivel) const
     {
      SVolumeRelativo r={};
      SVolumeBaseline s=cache[serie].resumo;
      r.estado=RelativoJanelaInvalida;
      if(!elegivel) return r;
      r.estado=RelativoAquecendo;
      if(!s.pronta) return r;
      if(metodo==ReferenciaPercentil)
        {
         int base=serie*capacidade,de=0,ate=s.amostras;
         while(de<ate)
           {
            int meio=(de+ate)/2;
            if(ordenados[base+meio]<=atual) de=meio+1;
            else ate=meio;
           }
         r.valor=100.0*de/s.amostras;
        }
      else
        {
         SRazaoFluxo valor=RazaoFluxo(atual,metodo==ReferenciaMedia ? s.media : s.mediana);
         if(!valor.disponivel) { r.estado=RelativoZero; return r; }
         r.valor=valor.valor;
        }
      r.estado=RelativoDisponivel;
      return r;
     }
  };
struct SConsumidorAgregacao
  {
   long id,pendentes,consumidos,validos,perdidos,perda_de,perda_ate,perda_msc_de,perda_msc_ate;
   long segmento,anterior,reinicios,limite_retencao,limite_niveis,sem_candle,sem_sessao;
   long evidencias,evidencias_perdidas,ultima_evidencia,ultimo_tardio,fronteira_engine;
   long auditorias,falhas_identidade,expirados;
   int retidos,niveis_ativos;
  };
struct SPerformanceAgregacao
  {
   MedicaoFluxo ciclo,expiracao,estatistica,ranking;
  };
struct SAcumuladosAgregacao
  {
   SFlowTotals inicializacao,desde_inicio,desde_reset,segmento;
   bool inicio_parcial,reset_parcial,segmento_parcial;
  };

#define FA_RANKINGS 10
#define FA_MAX_RANKING 20

class CFlowAggregation
  {
private:
   SFlowAggregationConfig cfg;
   PropriedadesFluxo propriedades;
   CCalendarioAgregacao nativo;
   CPeriodosAgregados candles,sessoes;
   SIntervaloFluxo candle_atual,sessao_evento,sessao_referencia;
   bool serie_candle_indisponivel;
   SAcumuladosAgregacao acumulados;
   SConsumidorAgregacao dados;
   SPerformanceAgregacao medicao;
   PosicaoConsumidor cursor;
   EventoFluxo lote[];
   SRegistroAgregado registros[];
   SNivelAgregado niveis[];
   int chaves[],ativos[],livres[];
   int raiz,primeiro,retidos,ativos_n,livres_n,mascara;
   CArvoreFluxo tempo,precos;
   CReferenciaAgregada referencias[FA_JANELAS];
   long fim_amostra[FA_JANELAS];
   long elegiveis[FA_JANELAS],sondagens;
   long inicio_cobertura,fronteira,ultimo_ingresso,piso_retencao,piso_niveis,piso_perda;
   long lacuna_de,lacuna_ate,evidencia_segmento,evidencia_msc,cursor_evidencia;
   long candle_sem_de,sessao_sem_de;
   ulong segunda_sondagem;
   EstadoAgregacao estado_fonte;
   bool configurado,fonte_confirmada,referencia_tem_sessao;

   int ranking_janela,ranking_quantidade[FA_RANKINGS],ranking_limite;
   long ranking_fronteira,ranking_id,ranking_segmento;
   SPriceLevelFlow ranking[FA_RANKINGS*FA_MAX_RANKING];

   int Balde(long indice) const
     {
      ulong chave=(ulong)indice;
      chave^=chave>>16;
      chave*=0x45d9f3b;
      chave^=chave>>16;
      return (int)(chave&(ulong)mascara);
     }
   int BuscarNivel(long indice) const
     {
      for(int i=chaves[Balde(indice)];i>=0;i=niveis[i].proximo)
         if(niveis[i].indice==indice) return i;
      return -1;
     }
   int CriarNivel(long indice)
     {
      if(ativos_n==cfg.niveis) return -1;
      int i=livres_n>0 ? livres[--livres_n] : ativos_n;
      int balde=Balde(indice);
      niveis[i].indice=indice; niveis[i].raiz=-1; niveis[i].ordem=ativos_n;
      niveis[i].proximo=chaves[balde]; niveis[i].anterior=-1;
      if(chaves[balde]>=0) niveis[chaves[balde]].anterior=i;
      chaves[balde]=i;
      ativos[ativos_n++]=i;
      return i;
     }
   void RemoverNivel(int i)
     {
      int anterior=niveis[i].anterior,proximo=niveis[i].proximo;
      if(anterior>=0) niveis[anterior].proximo=proximo;
      else chaves[Balde(niveis[i].indice)]=proximo;
      if(proximo>=0) niveis[proximo].anterior=anterior;
      int pos=niveis[i].ordem,ultimo=ativos[--ativos_n];
      ativos[pos]=ultimo;
      niveis[ultimo].ordem=pos;
      livres[livres_n++]=i;
     }
   void LimparRetencao()
     {
      raiz=-1; primeiro=0; retidos=0; ativos_n=0; livres_n=0;
      ArrayInitialize(chaves,-1);
      ranking_janela=-1;
     }
   void RemoverRegistro()
     {
      int nivel=registros[primeiro].nivel;
      raiz=tempo.RetirarPrimeiro(raiz,registros);
      if(nivel>=0)
        {
         niveis[nivel].raiz=precos.RetirarPrimeiro(niveis[nivel].raiz,registros);
         if(niveis[nivel].raiz<0) RemoverNivel(nivel);
        }
      primeiro=(primeiro+1)%cfg.retencao;
      retidos--;
     }
   long CorteRetencao() const
     {
      // Um bloco de referência em formação pode começar antes da janela mais longa.
      return fronteira-(long)cfg.segundos[FA_JANELAS-1]*2000;
     }
   void Expirar(int limite)
     {
      if(retidos==0 || registros[primeiro].msc>CorteRetencao()) return;
      ulong inicio=GetMicrosecondCount();
      int n=0;
      while(retidos>0 && n<limite && registros[primeiro].msc<=CorteRetencao())
        { RemoverRegistro(); n++; }
      dados.expirados+=n;
      medicao.expiracao.Somar(GetMicrosecondCount()-inicio);
     }
   void LimparReferencias(bool descartar)
     {
      ZeroMemory(fim_amostra);
      if(descartar)
         for(int i=0;i<FA_JANELAS;i++) referencias[i].Limpar();
     }
   void MudarSegmento(long novo,const LacunaFluxo &lacuna,long inicio)
     {
      if(dados.segmento==novo)
        {
         if(inicio>0 && inicio_cobertura==0) inicio_cobertura=inicio;
         return;
        }
      if(dados.segmento>0)
        {
         dados.anterior=dados.segmento;
         dados.reinicios++;
         acumulados.inicio_parcial=true;
         acumulados.reset_parcial=true;
         SPeriodoFluxo periodo;
         if(candles.Consultar(0,periodo) && periodo.segmento==dados.segmento)
           {
            long de=lacuna.de>0 ? lacuna.de : fronteira+1;
            long ate=lacuna.ate>=de ? lacuna.ate : LONG_MAX;
            candles.Marcar(dados.segmento,de,ate,true);
           }
         long de=lacuna.de>0 ? lacuna.de : fronteira+1;
         long ate=lacuna.ate>=de ? lacuna.ate : LONG_MAX;
         sessoes.Marcar(dados.segmento,de,ate,true);
         LimparReferencias(cfg.reiniciar_referencia);
        }
      dados.segmento=novo;
      LimparRetencao();
      ZeroMemory(acumulados.segmento);
      acumulados.segmento_parcial=false;
      inicio_cobertura=inicio; fronteira=0; ultimo_ingresso=0;
      referencia_tem_sessao=false;
      lacuna_de=lacuna.de; lacuna_ate=lacuna.ate;
      piso_retencao=0; piso_niveis=0; piso_perda=0;
      candle_sem_de=0; sessao_sem_de=0;
     }
   void Perder(long de,long ate,long limite)
     {
      if(ate>=de)
        {
         dados.perdidos+=ate-de+1; dados.perda_de=de; dados.perda_ate=ate;
         dados.perda_msc_de=ultimo_ingresso>0 ? ultimo_ingresso : inicio_cobertura;
         dados.perda_msc_ate=limite;
        }
      long de_msc=ultimo_ingresso>0 ? ultimo_ingresso : MathMax(1,inicio_cobertura);
      candles.Marcar(dados.segmento,de_msc,limite,true);
      sessoes.Marcar(dados.segmento,de_msc,limite,true);
      LimparRetencao();
      LimparReferencias(true);
      ZeroMemory(acumulados.segmento);
      acumulados.inicio_parcial=true; acumulados.reset_parcial=true; acumulados.segmento_parcial=true;
      piso_perda=MathMax(limite,piso_perda);
      dados.reinicios++;
     }
   bool ClassificacaoSuficiente(const SFlowTotals &total) const
     {
      if(total.negocios==0) return total.invalidos==0;
      return total.Classificado()>0 &&
             total.CoberturaVolume().valor>=cfg.min_volume_pct &&
             total.CoberturaNegocios().valor>=cfg.min_negocios_pct;
     }
   bool ResolverSessao(CCalendarioAgregacao &cal,long ms,SIntervaloFluxo &r)
     {
      if(r.inicio>0 && ms>=r.inicio && ms<r.fim) return true;
      ZeroMemory(r);
      if(cal.Sessao(propriedades,ms,r) && r.inicio>0 && ms>=r.inicio && ms<r.fim) return true;
      ZeroMemory(r);
      return false;
     }
   bool Contem(const SIntervaloFluxo &intervalo,long ms) const
     { return ms>=intervalo.inicio && ms<intervalo.fim; }

   bool PeriodoComLacuna(const SIntervaloFluxo &intervalo) const
     {
      return (lacuna_ate>=intervalo.inicio && lacuna_de<intervalo.fim) ||
             Contem(intervalo,piso_perda);
     }

   bool PeriodoParcial(const SIntervaloFluxo &intervalo,long negocio_sem_associacao) const
     {
      return Contem(intervalo,negocio_sem_associacao) ||
             (evidencia_segmento==dados.segmento && Contem(intervalo,evidencia_msc));
     }

   void AgregarPeriodos(CCalendarioAgregacao &cal,const SRegistroAgregado &reg,const SFlowTotals &totais,
                       long observado,long coberto)
     {
      if(reg.msc<candle_atual.inicio || reg.msc>=candle_atual.fim)
        {
         candles.Observar(dados.segmento,observado,coberto);
         ZeroMemory(candle_atual);
         if(!serie_candle_indisponivel && !cal.Candle(propriedades,cfg.timeframe,reg.msc,candle_atual))
           {
            serie_candle_indisponivel=true;
            ZeroMemory(candle_atual);
           }
        }
      long inicio=MathMax(inicio_cobertura,piso_perda>0 ? piso_perda+1 : 0);
      if(candle_atual.inicio>0)
         candles.Adicionar(candle_atual,dados.segmento,inicio,totais,PeriodoParcial(candle_atual,candle_sem_de),
                           PeriodoComLacuna(candle_atual));
      else { dados.sem_candle++; candle_sem_de=reg.msc; }

      if(!Contem(sessao_evento,reg.msc)) sessoes.Observar(dados.segmento,observado,coberto);
      if(ResolverSessao(cal,reg.msc,sessao_evento))
         sessoes.Adicionar(sessao_evento,dados.segmento,inicio,totais,PeriodoParcial(sessao_evento,sessao_sem_de),
                           PeriodoComLacuna(sessao_evento));
      else { dados.sem_sessao++; sessao_sem_de=reg.msc; }
     }
   void Ingerir(const EventoFluxo &e,CCalendarioAgregacao &cal,const ContinuidadeFluxo &c,bool confirmada)
     {
      if(e.id<=dados.id) return;
      long ms=e.bruto.time_msc;
      if(e.id>dados.id+1) Perder(dados.id+1,e.id-1,ms);
      dados.id=e.id; dados.consumidos++;
      if(e.simbolo!=propriedades.nome || ms<=0 || ms<ultimo_ingresso)
        {
         long limite=MathMax(ultimo_ingresso,ms);
         Perder(e.id,e.id,limite);
         return;
        }
      ultimo_ingresso=ms;
      SRegistroAgregado reg={};
      reg.msc=ms; reg.volume=e.volume; reg.lado=e.lado; reg.nivel=-1;
      reg.valido=e.valido && Positivo(e.volume) && IndiceDoPreco(e.bruto.last,propriedades.grade,reg.indice);
      SFlowTotals negocio;
      tempo.Negocio(reg,negocio);
      if(e.historico) acumulados.inicializacao.Adicionar(negocio);
      acumulados.desde_inicio.Adicionar(negocio);
      acumulados.desde_reset.Adicionar(negocio);
      acumulados.segmento.Adicionar(negocio);
      if(reg.valido) dados.validos++;
      long observado=c.segmento==dados.segmento ? c.confirmado_ate : fronteira;
      long coberto=(confirmada && c.segmento==dados.segmento) ? MathMin(ms-1,c.estabilizado_ate) : fronteira;
      AgregarPeriodos(cal,reg,negocio,observado,coberto);

      if(retidos==cfg.retencao)
        {
         long descartado=registros[primeiro].msc;
         if(descartado>CorteRetencao())
           { piso_retencao=MathMax(piso_retencao,descartado); dados.limite_retencao++; }
         RemoverRegistro();
        }
      if(reg.valido)
        {
         int nivel=BuscarNivel(reg.indice);
         if(nivel<0) nivel=CriarNivel(reg.indice);
         if(nivel<0)
           {
            piso_niveis=ms;
            dados.limite_niveis++;
            return;
           }
         reg.nivel=nivel;
        }
      int no=(primeiro+retidos)%cfg.retencao;
      registros[no]=reg; retidos++;
      raiz=tempo.Inserir(raiz,no,registros);
      if(reg.nivel>=0) niveis[reg.nivel].raiz=precos.Inserir(niveis[reg.nivel].raiz,no,registros);
     }
   void LerEvidencias(const COrderFlowEngine &origem_fluxo)
     {
      InclusaoTardiaFluxo e;
      bool perda;
      while(origem_fluxo.ProximaInclusao(cursor_evidencia,e,perda))
        {
         if(perda)
           {
            dados.evidencias_perdidas++;
            evidencia_segmento=dados.segmento;
            evidencia_msc=MathMax(fronteira,ultimo_ingresso);
            LimparReferencias(true);
            candles.Marcar(dados.segmento,MathMax(1,inicio_cobertura),evidencia_msc,false);
            sessoes.Marcar(dados.segmento,MathMax(1,inicio_cobertura),evidencia_msc,false);
           }
         if(!e.apos) continue;
         dados.evidencias++; dados.ultima_evidencia=e.id; dados.ultimo_tardio=e.msc;
         acumulados.inicio_parcial=true; acumulados.reset_parcial=true;
         if(e.segmento==dados.segmento) acumulados.segmento_parcial=true;
         if(evidencia_segmento!=e.segmento) evidencia_msc=0;
         evidencia_segmento=e.segmento;
         evidencia_msc=MathMax(evidencia_msc,e.msc);
         for(int i=0;i<FA_JANELAS;i++) referencias[i].Invalidar(e.segmento,e.de,e.ate,cfg.segundos[i]*1000);
         candles.Marcar(e.segmento,e.de,e.ate,false);
         sessoes.Marcar(e.segmento,e.de,e.ate,false);
        }
     }
   bool TocaIncerteza(long de) const
     {
      return (piso_perda>0 && de<piso_perda) || (piso_retencao>0 && de<piso_retencao) ||
             (piso_niveis>0 && de<piso_niveis) ||
             (evidencia_segmento==dados.segmento && evidencia_msc>0 && de<evidencia_msc);
     }
   void FormarReferencias(CCalendarioAgregacao &cal,long ate)
     {
      SIntervaloFluxo intervalo=sessao_referencia;
      bool definida=ResolverSessao(cal,ate,intervalo);
      if(!definida) { referencia_tem_sessao=false; return; }
      referencia_tem_sessao=true;
      if(intervalo.inicio!=sessao_referencia.inicio || intervalo.fim!=sessao_referencia.fim)
        {
         LimparReferencias(true);
         sessao_referencia=intervalo;
        }
      ulong inicio=GetMicrosecondCount();
      for(int i=0;i<FA_JANELAS;i++)
        {
         int segundos=cfg.segundos[i];
         long duracao=segundos*1000,ancora=intervalo.inicio-1;
         long fim=ancora+((ate-ancora)/duracao)*duracao;
         long anterior=MathMax(fim_amostra[i],fim-(cfg.referencias+2)*duracao);
         if(anterior<ancora) anterior=ancora;
         for(long bloco=anterior+duracao;bloco<=fim;bloco+=duracao)
           {
            long de=bloco-duracao;
            if(inicio_cobertura<=0 || de+1<inicio_cobertura || TocaIncerteza(de)) continue;
            SFlowTotals t={};
            tempo.Somar(raiz,de,bloco,registros,t);
            if(t.invalidos==0)
               referencias[i].Adicionar(bloco,dados.segmento,t,segundos,ClassificacaoSuficiente(t),ate-duracao);
           }
         fim_amostra[i]=fim;
         referencias[i].Atualizar(ate-duracao);
         referencias[i].Preparar(ate-duracao);
        }
      medicao.estatistica.Somar(GetMicrosecondCount()-inicio);
     }
   void AtualizarFronteira(CCalendarioAgregacao &cal,const ContinuidadeFluxo &c,bool confirmada,long relogio=0,bool provisorios=false)
     {
      dados.fronteira_engine=c.estabilizado_ate;
      fonte_confirmada=confirmada && c.segmento==dados.segmento && dados.pendentes==0;
      estado_fonte=FAParcial;
      switch(c.estado)
        {
         case OFDesconectado: estado_fonte=FADesconectado; break;
         case OFDesatualizado: estado_fonte=FADesatualizado; break;
         case OFInicializando:
         case OFEsperando:
         case OFSincronizando: estado_fonte=FAAquecendo; break;
         default:
            if(c.pendente_de>c.estabilizado_ate && c.pendente_ate>=c.pendente_de)
               estado_fonte=FAProvisorio;
            break;
        }
      if(provisorios && estado_fonte!=FADesconectado && estado_fonte!=FADesatualizado) estado_fonte=FAProvisorio;
      if(c.segmento!=dados.segmento) return;
      long observado=MathMax(c.confirmado_ate,relogio);
      candles.Observar(dados.segmento,observado,0);
      sessoes.Observar(dados.segmento,observado,0);
      long limite=c.estabilizado_ate;
      if(dados.pendentes>0) limite=MathMin(limite,ultimo_ingresso-1);
      if(confirmada && limite>0)
        {
         candles.Observar(dados.segmento,c.confirmado_ate,limite);
         sessoes.Observar(dados.segmento,c.confirmado_ate,limite);
         if(limite>fronteira)
           {
            fronteira=limite;
            FormarReferencias(cal,fronteira);
           }
         else if(referencia_tem_sessao)
           for(int i=0;i<FA_JANELAS;i++) referencias[i].Preparar(fronteira-cfg.segundos[i]*1000);
        }
      Expirar(cfg.lote);
     }
   EstadoAgregacao Temporal(long de,const SFlowTotals &t) const
     {
      if(estado_fonte==FADesconectado || estado_fonte==FADesatualizado) return estado_fonte;
      if((piso_perda>0 && (fronteira==0 || de<piso_perda)) ||
         (piso_retencao>0 && de<piso_retencao)) return FAPerda;
      if(lacuna_ate>0 && (fronteira==0 || de<lacuna_ate)) return FALacuna;
      if(!fonte_confirmada && estado_fonte==FAProvisorio && fronteira==0) return FAProvisorio;
      if(inicio_cobertura==0 || fronteira==0 || de+1<inicio_cobertura) return FAAquecendo;
      if(dados.pendentes>0) return FAParcial;
      if(!fonte_confirmada) return estado_fonte;
      if(t.invalidos>0 || TocaIncerteza(de)) return FAParcial;
      return t.negocios==0 ? FASemNegocios : FAElegivel;
     }
   void JanelaBase(int i,SWindowFlow &r) const
     {
      ZeroMemory(r);
      r.segundos=cfg.segundos[i]; r.grade=propriedades.grade;
      r.qualidade.segmento=dados.segmento; r.qualidade.anterior=dados.anterior;
      r.qualidade.ate=fronteira;
      r.qualidade.de_exclusivo=fronteira-(long)r.segundos*1000;
      if(fronteira>0) tempo.Somar(raiz,r.qualidade.de_exclusivo,fronteira,registros,r.totais);
      r.qualidade.temporal=Temporal(r.qualidade.de_exclusivo,r.totais);
      r.qualidade.agressor=r.qualidade.temporal;
      if(r.qualidade.temporal==FAElegivel && !ClassificacaoSuficiente(r.totais))
         r.qualidade.agressor=FAClassificacao;
      SVolumeBaseline base;
      referencias[i].Consultar(SerieTotal,base);
      r.qualidade.referencia=(referencia_tem_sessao && base.pronta && r.qualidade.VolumeElegivel()) ?
                             FAElegivel : FAReferencia;
     }
   void MedirElegibilidade(ulong agora)
     {
      ulong segundo=agora/1000;
      if(sondagens>0 && segundo==segunda_sondagem) return;
      segunda_sondagem=segundo; sondagens++;
      for(int i=0;i<FA_JANELAS;i++)
        {
         SWindowFlow r;
         JanelaBase(i,r);
         if(r.qualidade.VolumeElegivel()) elegiveis[i]++;
        }
     }
   void Concentracao(const SFlowTotals &janela,SPriceLevelFlow &r) const
     {
      r.concentracao_compra=RazaoFluxo(r.totais.compra,janela.compra,100);
      r.concentracao_venda=RazaoFluxo(r.totais.venda,janela.venda,100);
      r.concentracao_total=RazaoFluxo(r.totais.Total(),janela.Total(),100);
     }
   double ValorRanking(const SPriceLevelFlow &r,int criterio,int segundos) const
     {
      switch(criterio)
        {
         case RankingCompra: return r.totais.compra;
         case RankingVenda: return r.totais.venda;
         case RankingDeltaPositivo: return r.totais.Delta();
         case RankingDeltaNegativo: return -r.totais.Delta();
         case RankingNegocios: return r.totais.negocios;
         case RankingIntensidade: return r.totais.Classificado()/segundos;
         case RankingIntensidadeCompra: return r.totais.compra/segundos;
         case RankingIntensidadeVenda: return r.totais.venda/segundos;
         case RankingPreco: return (double)r.indice;
        }
      return r.totais.Total();
     }
   void InserirRanking(const SPriceLevelFlow &r,int criterio,int segundos)
     {
      double valor=ValorRanking(r,criterio,segundos);
      if(valor<=0) return;
      int base=criterio*FA_MAX_RANKING,n=ranking_quantidade[criterio],de=0,ate=n;
      while(de<ate)
        {
         int meio=(de+ate)/2;
         double outro=ValorRanking(ranking[base+meio],criterio,segundos);
         if(valor>outro || (valor==outro && r.indice<ranking[base+meio].indice)) ate=meio;
         else de=meio+1;
        }
      if(de>=ranking_limite) return;
      ranking_quantidade[criterio]=MathMin(n+1,ranking_limite);
      for(int i=ranking_quantidade[criterio]-1;i>de;i--) ranking[base+i]=ranking[base+i-1];
      ranking[base+de]=r;
     }
   bool MesmoVolume(double a,double b) const
     { return MathIsValidNumber(a) && MathIsValidNumber(b) && MathAbs(a-b)<=1e-9*MathMax(1,MathMax(MathAbs(a),MathAbs(b))); }

   void VarreduraNiveis(const SWindowFlow &janela,bool guardar_ranking)
     {
      SFlowTotals soma={};
      double soma_delta=0;
      for(int j=0;j<ativos_n && fronteira>0;j++)
        {
         int nivel=ativos[j];
         SPriceLevelFlow r={};
         r.indice=niveis[nivel].indice;
         precos.Somar(niveis[nivel].raiz,janela.qualidade.de_exclusivo,fronteira,registros,r.totais);
         if(r.totais.negocios==0) continue;
         soma.Adicionar(r.totais);
         soma_delta+=r.totais.Delta();
         if(guardar_ranking)
           {
            Concentracao(janela.totais,r);
            for(int criterio=0;criterio<FA_RANKINGS;criterio++) InserirRanking(r,criterio,janela.segundos);
           }
        }
      dados.auditorias++;
      double escala=MathMax(1,janela.totais.Total());
      if(soma.negocios!=janela.totais.negocios || !MesmoVolume(soma.Total(),janela.totais.Total()) ||
         !MesmoVolume(soma.compra,janela.totais.compra) || !MesmoVolume(soma.venda,janela.totais.venda) ||
         !MesmoVolume(soma.ambiguo,janela.totais.ambiguo) || !MesmoVolume(soma.desconhecido,janela.totais.desconhecido) ||
         !MesmoVolume(soma_delta/escala,janela.totais.Delta()/escala))
         dados.falhas_identidade++;
     }

public:
   CFlowAggregation() { configurado=false; }
   bool Configurar(const SFlowAggregationConfig &c,const PropriedadesFluxo &p)
     {
      configurado=false;
      if(!c.Valida() || p.nome=="") return false;
      cfg=c; propriedades=p;
      int baldes=1;
      while(baldes<c.niveis*2) baldes*=2;
      mascara=baldes-1;
      if(ArrayResize(registros,c.retencao)!=c.retencao || ArrayResize(niveis,c.niveis)!=c.niveis ||
         ArrayResize(chaves,baldes)!=baldes || ArrayResize(ativos,c.niveis)!=c.niveis ||
         ArrayResize(livres,c.niveis)!=c.niveis || !tempo.Configurar(c.retencao,p.grade) ||
         !precos.Configurar(c.retencao,p.grade) || !candles.Configurar(c.candles) || !sessoes.Configurar(c.sessoes))
         return false;
      for(int i=0;i<FA_JANELAS;i++) if(!referencias[i].Configurar(c.referencias,c.aquecimento)) return false;
      configurado=true;
      Limpar(0,0,true);
      return true;
     }
   void Limpar(long ultimo_id,long ultima_evidencia,bool novo_contexto)
     {
      if(!configurado) return;
      long resets=novo_contexto ? 0 : dados.reinicios+1;
      SFlowTotals inicio=acumulados.desde_inicio;
      bool inicio_parcial=acumulados.inicio_parcial;
      ZeroMemory(dados); ZeroMemory(medicao); ZeroMemory(acumulados); ZeroMemory(cursor);
      if(!novo_contexto)
        { acumulados.desde_inicio=inicio; acumulados.inicio_parcial=inicio_parcial; }
      dados.id=ultimo_id; cursor.id=ultimo_id; dados.reinicios=resets;
      cursor_evidencia=ultima_evidencia;
      evidencia_segmento=0; evidencia_msc=0;
      inicio_cobertura=0; fronteira=0; ultimo_ingresso=0; lacuna_de=0; lacuna_ate=0;
      piso_perda=0; piso_retencao=0; piso_niveis=0;
      candle_sem_de=0; sessao_sem_de=0;
      estado_fonte=FAAquecendo; fonte_confirmada=false; referencia_tem_sessao=false;
      ZeroMemory(candle_atual); ZeroMemory(sessao_evento); ZeroMemory(sessao_referencia);
      candles.Limpar(); sessoes.Limpar();
      LimparRetencao(); LimparReferencias(true);
      ZeroMemory(elegiveis); sondagens=0; segunda_sondagem=0;
     }
   void AtualizarContrato(const PropriedadesFluxo &p)
     {
      propriedades=p;
      tempo.Grade(p.grade);
      precos.Grade(p.grade);
     }
   void Reiniciar(const COrderFlowEngine &origem_fluxo,bool novo_contexto=false)
     {
      long primeiro_id,ultimo_id;
      origem_fluxo.LimitesEstabilizados(primeiro_id,ultimo_id);
      Limpar(ultimo_id,origem_fluxo.UltimoIdInclusao(),novo_contexto);
      AtualizarContrato(origem_fluxo.propriedades);
     }

   // Ponto de integração para uma entrega sequencial e sua prova de cobertura.
   // A produção usa Processar. O chamador de ProcessarLote fornece exclusivamente registros publicados.
   void ProcessarLote(const EventoFluxo &entrada[],int n,const ContinuidadeFluxo &c,bool confirmada,
                     const LacunaFluxo &lacuna,CCalendarioAgregacao &cal,ulong agora,
                     long ultimo_disponivel,bool perda=false,long primeiro_disponivel=0)
     {
      if(!configurado) return;
      ulong inicio=GetMicrosecondCount();
      ProcessarRegistros(entrada,n,c,confirmada,lacuna,cal,ultimo_disponivel,perda,primeiro_disponivel);
      AtualizarFronteira(cal,c,confirmada);
      MedirElegibilidade(agora);
      medicao.ciclo.Somar(GetMicrosecondCount()-inicio);
     }
   void Processar(COrderFlowEngine &origem_fluxo,ulong agora,datetime estimativa_servidor=0)
     {
      if(!configurado || origem_fluxo.propriedades.nome!=propriedades.nome) return;
      ulong inicio=GetMicrosecondCount();
      ContinuidadeFluxo c;
      origem_fluxo.Continuidade(c);
      long primeiro_id,ultimo_id;
      origem_fluxo.LimitesEstabilizados(primeiro_id,ultimo_id);
      EntregaFluxo entrega;
      int n=origem_fluxo.Ler(cursor,cfg.lote,lote,entrega);
      LacunaFluxo lacuna={};
      origem_fluxo.LacunaDoSegmento(n>0 ? entrega.segmento : c.segmento,lacuna);
      bool confirmada=origem_fluxo.CoberturaEstabilizada();
      ProcessarRegistros(lote,MathMax(0,n),c,confirmada,lacuna,nativo,ultimo_id,entrega.perda && n>=0,primeiro_id);
      LerEvidencias(origem_fluxo);
      long de_provisorios,ate_provisorios;
      bool provisorios=origem_fluxo.FaixaProvisoria(de_provisorios,ate_provisorios);
      AtualizarFronteira(nativo,c,confirmada,(long)estimativa_servidor*1000,provisorios);
      MedirElegibilidade(agora);
      medicao.ciclo.Somar(GetMicrosecondCount()-inicio);
     }
   void Consumidor(SConsumidorAgregacao &r) const
     { r=dados; r.retidos=retidos; r.niveis_ativos=ativos_n; }
   void Performance(SPerformanceAgregacao &r) const { r=medicao; }
   void Acumulados(SAcumuladosAgregacao &r) const { r=acumulados; }
   long Bytes() const
     {
      long total=tempo.Bytes()+precos.Bytes()+candles.Bytes()+sessoes.Bytes()+
                 (long)ArraySize(registros)*sizeof(SRegistroAgregado)+(long)ArraySize(niveis)*sizeof(SNivelAgregado)+
                 (long)(ArraySize(chaves)+ArraySize(ativos)+ArraySize(livres))*sizeof(int)+
                 (long)cfg.lote*sizeof(EventoFluxo)+sizeof(ranking);
      for(int i=0;i<FA_JANELAS;i++) total+=referencias[i].Bytes();
      return total;
     }
   bool ConsultarJanela(int i,SWindowFlow &r,bool contar_niveis=true) const
     {
      if(!configurado || i<0 || i>=FA_JANELAS) return false;
      JanelaBase(i,r);
      if(contar_niveis && fronteira>0)
         for(int j=0;j<ativos_n;j++)
            if(precos.Intersecta(niveis[ativos[j]].raiz,r.qualidade.de_exclusivo,fronteira))
              {
               SFlowTotals t={};
               precos.Somar(niveis[ativos[j]].raiz,r.qualidade.de_exclusivo,fronteira,registros,t);
               if(t.negocios>0) r.niveis++;
              }
      return true;
     }
   bool ConsultarNivel(int i,long indice,SPriceLevelFlow &r) const
     {
      SWindowFlow janela;
      if(!ConsultarJanela(i,janela,false)) return false;
      int nivel=BuscarNivel(indice);
      if(nivel<0 || fronteira<=0) return false;
      ZeroMemory(r); r.indice=indice;
      precos.Somar(niveis[nivel].raiz,janela.qualidade.de_exclusivo,fronteira,registros,r.totais);
      if(r.totais.negocios==0) return false;
      Concentracao(janela.totais,r);
      return true;
     }
   bool ConsultarFaixa(int i,long inferior,long superior,SPriceRangeFlow &r) const
     {
      SWindowFlow janela;
      if(inferior>superior || !ConsultarJanela(i,janela,false)) return false;
      ZeroMemory(r);
      r.inferior=inferior; r.superior=superior; r.qualidade=janela.qualidade;
      if(fronteira<=0) return true;
      for(int j=0;j<ativos_n;j++)
        {
         int nivel=ativos[j];
         if(niveis[nivel].indice<inferior || niveis[nivel].indice>superior) continue;
         SFlowTotals t={};
         precos.Somar(niveis[nivel].raiz,janela.qualidade.de_exclusivo,fronteira,registros,t);
         if(t.negocios==0) continue;
         r.totais.Adicionar(t); r.niveis++;
        }
      if(r.qualidade.temporal==FAElegivel || r.qualidade.temporal==FASemNegocios)
        {
         r.qualidade.temporal=r.totais.negocios>0 ? FAElegivel : FASemNegocios;
         r.qualidade.agressor=ClassificacaoSuficiente(r.totais) ? r.qualidade.temporal : FAClassificacao;
        }
      return true;
     }
   bool ConsultarFaixaPreco(int i,double inferior,double superior,SPriceRangeFlow &r) const
     {
      long de,ate;
      return IndiceDoPreco(inferior,propriedades.grade,de) && IndiceDoPreco(superior,propriedades.grade,ate) &&
             ConsultarFaixa(i,de,ate,r);
     }
   // Computa todos os critérios e verifica as identidades da janela em uma travessia.
   // A leitura subsequente oferece cópias do mesmo instantâneo.
   bool PrepararRankings(int i,int limite)
     {
      if(limite<1 || limite>FA_MAX_RANKING || i<0 || i>=FA_JANELAS || !configurado) return false;
      if(ranking_janela==i && ranking_limite==limite && ranking_fronteira==fronteira &&
         ranking_id==dados.id && ranking_segmento==dados.segmento) return true;
      ulong inicio=GetMicrosecondCount();
      SWindowFlow janela;
      JanelaBase(i,janela);
      ranking_limite=limite;
      ZeroMemory(ranking_quantidade);
      VarreduraNiveis(janela,true);
      ranking_janela=i; ranking_fronteira=fronteira; ranking_id=dados.id; ranking_segmento=dados.segmento;
      medicao.ranking.Somar(GetMicrosecondCount()-inicio);
      return true;
     }
   bool AuditarJanela(int i)
     {
      SWindowFlow janela;
      if(!ConsultarJanela(i,janela,false) || fronteira<=0) return false;
      long falhas=dados.falhas_identidade;
      VarreduraNiveis(janela,false);
      return dados.falhas_identidade==falhas;
     }

   bool NivelNoRanking(CriterioNivel criterio,int posicao,SPriceLevelFlow &r) const
     {
      int k=(int)criterio;
      if(k<0 || k>=FA_RANKINGS || ranking_janela<0 || ranking_fronteira!=fronteira || ranking_id!=dados.id ||
         ranking_segmento!=dados.segmento || posicao<0 || posicao>=ranking_quantidade[k]) return false;
      r=ranking[k*FA_MAX_RANKING+posicao];
      return true;
     }
   bool ConsultarReferencia(int i,SerieVolume serie,SVolumeBaseline &r) const
     {
      ZeroMemory(r);
      if(!configurado || i<0 || i>=FA_JANELAS || serie<SerieTotal || serie>SerieIntensidadeVenda) return false;
      if(referencia_tem_sessao) referencias[i].Consultar((int)serie,r);
      return true;
     }
   SVolumeRelativo VolumeRelativo(int i,SerieVolume serie) const
     {
      SVolumeRelativo nd={};
      nd.estado=RelativoJanelaInvalida;
      SWindowFlow r;
      if(serie<SerieTotal || serie>SerieIntensidadeVenda || !ConsultarJanela(i,r,false)) return nd;
      bool total=serie==SerieTotal || serie==SerieNegocios;
      bool elegivel=total ? r.qualidade.VolumeElegivel() :
                    (r.qualidade.agressor==FAElegivel || r.qualidade.agressor==FASemNegocios);
      if(elegivel && !referencia_tem_sessao) { nd.estado=RelativoSemSessao; return nd; }
      double atual=0;
      switch(serie)
        {
         case SerieCompra: atual=r.totais.compra; break;
         case SerieVenda: atual=r.totais.venda; break;
         case SerieNegocios: atual=r.totais.negocios; break;
         case SerieIntensidadeCompra: atual=r.CompraPorSegundo(); break;
         case SerieIntensidadeVenda: atual=r.VendaPorSegundo(); break;
         default: atual=r.totais.Total(); break;
        }
      return referencias[i].Relativo((int)serie,atual,cfg.metodo,elegivel);
     }
   bool ConsultarCandle(int deslocamento,SPeriodoFluxo &r) const { return candles.Consultar(deslocamento,r); }
   bool ConsultarSessao(int deslocamento,SPeriodoFluxo &r) const { return sessoes.Consultar(deslocamento,r); }
   bool Elegibilidade(int i,long &elegivel,long &total) const
     {
      if(i<0 || i>=FA_JANELAS) return false;
      elegivel=elegiveis[i]; total=sondagens; return true;
     }

private:
   void ProcessarRegistros(const EventoFluxo &entrada[],int n,const ContinuidadeFluxo &c,bool confirmada,
                           const LacunaFluxo &lacuna,CCalendarioAgregacao &cal,long ultimo_disponivel,
                           bool perda,long primeiro_disponivel)
     {
      long segmento=n>0 ? entrada[0].segmento : c.segmento;
      if(segmento>0)
        {
         long inicio=segmento==c.segmento ? c.inicio_msc : 0;
         MudarSegmento(segmento,lacuna,inicio);
        }
      if(perda)
        {
         long piso=n>0 ? entrada[0].bruto.time_msc : c.estabilizado_ate;
         Perder(dados.id+1,primeiro_disponivel-1,MathMax(piso,MathMax(fronteira,ultimo_ingresso)));
         dados.id=MathMax(dados.id,primeiro_disponivel-1);
        }
      serie_candle_indisponivel=false;
      for(int i=0;i<n && i<ArraySize(entrada);i++)
        {
         if(entrada[i].segmento!=dados.segmento) break; // Contrato de Ler: uma entrega por segmento.
         Ingerir(entrada[i],cal,c,confirmada);
        }
      dados.pendentes=MathMax(0,ultimo_disponivel-dados.id);
     }
  };

#endif
