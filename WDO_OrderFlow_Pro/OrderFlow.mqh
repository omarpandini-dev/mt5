#ifndef WDO_ORDER_FLOW_MQH
#define WDO_ORDER_FLOW_MQH

enum LadoNegocio { SemAgressor, Comprador, Vendedor, Ambiguo };
enum MetodoAgressao { Nativa, Estimada };
enum FonteNegociada { SemVolume, VolumeReal, VolumeInteiro };
enum EstadoFluxo { OFInicializando, OFSincronizando, OFEsperando, OFConsistente, OFParcial,
                   OFNaoConfirmado, OFRecuperando, OFDesatualizado, OFFechado, OFDesconectado, OFErro };
enum JanelaEstabilizacaoFluxo
  {
   Estabilizar0=0,       // 0 ms (referência)
   Estabilizar250=250,   // 250 ms
   Estabilizar500=500,   // 500 ms (experimental)
   Estabilizar1000=1000, // 1.000 ms
   Estabilizar2000=2000  // 2.000 ms
  };

string NomeFluxo(EstadoFluxo estado)
  {
   switch(estado)
     {
      case OFInicializando: return "INICIALIZANDO";
      case OFSincronizando: return "SINCRONIZANDO";
      case OFEsperando: return "AGUARDANDO NEGÓCIOS";
      case OFConsistente: return "CONTINUIDADE CONSISTENTE NA AMOSTRA";
      case OFParcial: return "CONTINUIDADE PARCIAL";
      case OFNaoConfirmado: return "CONTINUIDADE NÃO CONFIRMADA";
      case OFRecuperando: return "RECUPERANDO";
      case OFDesatualizado: return "DESATUALIZADO";
      case OFFechado: return "MERCADO FECHADO";
      case OFDesconectado: return "DESCONECTADO";
     }
   return "ERRO";
  }

struct ConfigFluxo
  {
   int inicial,maximo,sobreposicao_ms,bloco_ms,buffer,orcamento_ms,minutos;
   int estabilizacao_ms;
   bool Valida() const
     {
      return inicial>=1 && inicial<=maximo && maximo<=32768 && sobreposicao_ms>=1 &&
             sobreposicao_ms<=60000 && bloco_ms>=1 && bloco_ms<=120000 &&
             buffer>=1 && buffer<=200000 && orcamento_ms>=1 && orcamento_ms<=100 &&
             (estabilizacao_ms==0 || estabilizacao_ms==250 || estabilizacao_ms==500 ||
              estabilizacao_ms==1000 || estabilizacao_ms==2000) &&
             (minutos==0 || minutos==1 || minutos==5 || minutos==15 || minutos==60);
     }
  };

bool Positivo(const double valor) { return MathIsValidNumber(valor) && valor>0; }
bool TemFlag(const MqlTick &t,const uint flags) { return (t.flags & flags)!=0; }
bool Candidato(const MqlTick &t) { return TemFlag(t,TICK_FLAG_LAST|TICK_FLAG_VOLUME|TICK_FLAG_BUY|TICK_FLAG_SELL); }
bool EvidenciaVolume(const MqlTick &t) { return TemFlag(t,TICK_FLAG_VOLUME|TICK_FLAG_BUY|TICK_FLAG_SELL); }
bool MesmoTick(const MqlTick &a,const MqlTick &b)
  {
   return a.time==b.time && a.time_msc==b.time_msc && a.flags==b.flags && a.bid==b.bid &&
          a.ask==b.ask && a.last==b.last && a.volume==b.volume && a.volume_real==b.volume_real;
  }
int CompararNumero(const double a,const double b)
  {
   if(a==b) return 0;
   bool va=MathIsValidNumber(a),vb=MathIsValidNumber(b);
   if(!va || !vb) return (int)va-(int)vb;
   return a<b ? -1 : 1;
  }
double Percentual(double parte,double total) { return total>0 ? 100.0*parte/total : 0; }
double PontosCotacao(double de,double ate) { return ate-de; }
double PrecoDoIndice(long indice,double grade) { return indice*grade; }
bool DiferencaEmTicks(double de,double ate,double grade,double &resultado)
  {
   resultado=0;
   if(!Positivo(grade) || !MathIsValidNumber(de) || !MathIsValidNumber(ate)) return false;
   resultado=PontosCotacao(de,ate)/grade;
   return MathIsValidNumber(resultado);
  }
bool IndiceDoPreco(double preco,double grade,long &indice)
  {
   indice=0;
   if(!Positivo(preco) || !Positivo(grade)) return false;
   double q=preco/grade;
   if(!MathIsValidNumber(q) || q>=4.5e15) return false;
   indice=(long)MathRound(q);
   return MathAbs(preco-PrecoDoIndice(indice,grade))<=MathMin(grade*1e-6,8*DBL_EPSILON*preco);
  }

struct PropriedadesFluxo
  {
   string nome,moeda_lucro,moeda_tick;
   datetime vencimento;
   double grade,ponto,valor_tick,lucro,perda,contrato,minimo,passo;
   // Somente um consumidor com confirmação externa da unidade pode habilitar a conversão.
   bool unidade_individual;
   void Consultar(string ativo)
     {
      nome=ativo;
      moeda_tick=AccountInfoString(ACCOUNT_CURRENCY);
      grade=SymbolInfoDouble(ativo,SYMBOL_TRADE_TICK_SIZE);
      ponto=SymbolInfoDouble(ativo,SYMBOL_POINT);
      valor_tick=SymbolInfoDouble(ativo,SYMBOL_TRADE_TICK_VALUE);
      lucro=SymbolInfoDouble(ativo,SYMBOL_TRADE_TICK_VALUE_PROFIT);
      perda=SymbolInfoDouble(ativo,SYMBOL_TRADE_TICK_VALUE_LOSS);
      contrato=SymbolInfoDouble(ativo,SYMBOL_TRADE_CONTRACT_SIZE);
      minimo=SymbolInfoDouble(ativo,SYMBOL_VOLUME_MIN);
      passo=SymbolInfoDouble(ativo,SYMBOL_VOLUME_STEP);
      moeda_lucro=SymbolInfoString(ativo,SYMBOL_CURRENCY_PROFIT);
      vencimento=(datetime)SymbolInfoInteger(ativo,SYMBOL_EXPIRATION_TIME);
      unidade_individual=false;
     }
  };
bool ValorMovimento(const PropriedadesFluxo &p,double variacao,double contratos,double &valor)
  {
   valor=0;
   double por_tick=variacao>=0 ? p.lucro : p.perda;
   if(!p.unidade_individual || p.moeda_tick=="" || !Positivo(contratos) || !Positivo(por_tick) || !Positivo(p.grade)) return false;
   valor=variacao/p.grade*por_tick*contratos;
   return MathIsValidNumber(valor);
  }
// Recebe propriedades dos contratos individuais DOL e WDO já identificados pelo chamador.
bool ContratosEquivalentesWDO(const PropriedadesFluxo &dol,const PropriedadesFluxo &wdo,double quantidade,double &equivalente)
  {
   equivalente=0;
   if(!dol.unidade_individual || !wdo.unidade_individual || !Positivo(quantidade) ||
      dol.vencimento<=0 || dol.vencimento!=wdo.vencimento || dol.moeda_lucro=="" ||
      dol.moeda_lucro!=wdo.moeda_lucro || dol.moeda_tick=="" || dol.moeda_tick!=wdo.moeda_tick || !Positivo(dol.grade) || !Positivo(wdo.grade) ||
      !Positivo(dol.valor_tick) || !Positivo(wdo.valor_tick)) return false;
   double razao=(dol.valor_tick/dol.grade)/(wdo.valor_tick/wdo.grade);
   if(MathAbs(razao-5)>1e-8) return false;
   equivalente=quantidade*razao;
   return MathIsValidNumber(equivalente);
  }

struct EventoFluxo
  {
   string simbolo,motivo;
   MqlTick bruto;
   long indice,id,segmento;
   double volume;
   FonteNegociada fonte;
   LadoNegocio lado;
   MetodoAgressao metodo;
   bool historico,valido;
   datetime observado_local;
   ulong observado_ms,publicado_ms;
  };
struct Negocios
  {
   long ticks,candidatos,ruins,validos,compras,vendas,sem_lado,ambiguos,conflitos;
   long com_real,com_inteiro,real_usado,inteiro_usado,volume_invalido,primeiro,ultimo;
   bool flag_compra,flag_venda;
   double vol_compra,vol_venda,vol_sem_lado,vol_ambiguo,vol_desconhecido,total,maior;
   double Delta() const { return vol_compra-vol_venda; }
   double Media() const { return validos>0 ? total/validos : 0; }
   double VolumeClassificadoPct() const { return Percentual(vol_compra+vol_venda,total); }
  };
double PctAgressor(const Negocios &d) { return Percentual((double)(d.compras+d.vendas),(double)d.validos); }
double PctVolumeValido(const Negocios &d) { return Percentual((double)d.validos,(double)d.candidatos); }

void Normalizar(const MqlTick &t,const PropriedadesFluxo &p,EventoFluxo &e)
  {
   ZeroMemory(e);
   e.simbolo=p.nome;
   e.bruto=t;
   e.metodo=Nativa;
   bool compra=TemFlag(t,TICK_FLAG_BUY), venda=TemFlag(t,TICK_FLAG_SELL);
   e.lado=compra ? (venda ? Ambiguo : Comprador) : (venda ? Vendedor : SemAgressor);
   if(EvidenciaVolume(t))
     {
      if(Positivo(t.volume_real)) { e.volume=t.volume_real; e.fonte=VolumeReal; }
      else if(t.volume>0) { e.volume=(double)t.volume; e.fonte=VolumeInteiro; }
     }
   if(!Candidato(t)) e.motivo="atualização sem evidência de negócio";
   else if(t.time_msc<=0 || t.time!=(datetime)(t.time_msc/1000)) e.motivo="timestamp inconsistente";
   else if(!Positivo(p.grade)) e.motivo="grade indisponível";
   else if(!IndiceDoPreco(t.last,p.grade,e.indice)) e.motivo="Last inválido ou fora da grade";
   else if(e.fonte==SemVolume) e.motivo="volume sem confirmação";
   else e.valido=true;
  }
void AcumularEvento(const EventoFluxo &e,Negocios &d)
  {
   d.ticks++;
   if(!Candidato(e.bruto)) return;
   d.candidatos++;
   d.flag_compra|=TemFlag(e.bruto,TICK_FLAG_BUY);
   d.flag_venda|=TemFlag(e.bruto,TICK_FLAG_SELL);
   if(e.lado==Ambiguo) d.conflitos++;
   if(e.fonte==SemVolume) d.volume_invalido++;
   if(!e.valido) { d.ruins++; return; }
   if(e.fonte==VolumeReal) { d.com_real++; d.real_usado++; }
   else d.inteiro_usado++;
   if(e.bruto.volume>0) d.com_inteiro++;
   d.validos++;
   if(d.primeiro==0 || d.primeiro>e.bruto.time_msc) d.primeiro=e.bruto.time_msc;
   d.ultimo=MathMax(d.ultimo,e.bruto.time_msc);
   d.total+=e.volume;
   d.maior=MathMax(d.maior,e.volume);
   switch(e.lado)
     {
      case Comprador: d.compras++; d.vol_compra+=e.volume; break;
      case Vendedor: d.vendas++; d.vol_venda+=e.volume; break;
      case Ambiguo: d.ambiguos++; d.vol_ambiguo+=e.volume; d.vol_sem_lado+=e.volume; break;
      default: d.sem_lado++; d.vol_desconhecido+=e.volume; d.vol_sem_lado+=e.volume;
     }
  }

// Uma sentinela permite distinguir um bloco cheio de um bloco truncado, inclusive em 1 ms.
// CopyTicksRange com destino dinâmico não oferece teto de alocação. CopyTicks(count)
// limita a própria chamada nativa. O recorte de [de,ate] descarta apenas a leitura adiante.
struct ConsultaFluxo
  {
   long de,ate,primeiro,ultimo;
   int recebidos,n,erro,capacidade,total_nativo;
   long primeiro_nativo,ultimo_nativo;
   bool sincronizado,saturado,ordenado;
   ulong nativo_us;
   bool Integra() const { return recebidos>=0 && erro==0 && sincronizado && !saturado && ordenado; }
  };
class CFonteTicks
  {
protected:
   int total_bruto;
   long primeiro_bruto,ultimo_bruto;
   ulong tempo_nativo;
public:
   virtual int Copiar(string ativo,long de,long ate,int limite,MqlTick &saida[],int &erro,bool &sinc)
     {
      ResetLastError();
      ulong inicio=GetMicrosecondCount();
      int n=CopyTicks(ativo,saida,COPY_TICKS_TRADE,(ulong)de,(uint)limite);
      erro=GetLastError();
      tempo_nativo=GetMicrosecondCount()-inicio;
      sinc=SymbolIsSynchronized(ativo);
      return n;
     }
   void Consultar(string ativo,long de,long ate,int capacidade,MqlTick &saida[],ConsultaFluxo &r)
     {
      ZeroMemory(r);
      r.de=de; r.ate=ate; r.capacidade=capacidade;
      total_bruto=-2; primeiro_bruto=0; ultimo_bruto=0; tempo_nativo=0;
      r.recebidos=Copiar(ativo,de,ate,capacidade+1,saida,r.erro,r.sincronizado);
      r.nativo_us=tempo_nativo;
      r.total_nativo=total_bruto==-2 ? r.recebidos : total_bruto;
      r.primeiro_nativo=primeiro_bruto; r.ultimo_nativo=ultimo_bruto;
      r.ordenado=r.recebidos<=ArraySize(saida) && r.recebidos<=capacidade+1;
      if(r.recebidos<=0 || !r.ordenado) return;
      r.primeiro=saida[0].time_msc;
      r.ultimo=saida[r.recebidos-1].time_msc;
      if(total_bruto==-2) { r.primeiro_nativo=r.primeiro; r.ultimo_nativo=r.ultimo; }
      if(total_bruto>=0 && (primeiro_bruto<de || ultimo_bruto>ate)) r.ordenado=false;
      long anterior=de;
      for(int i=0;i<r.recebidos;i++)
        {
         long msc=saida[i].time_msc;
         if(msc<anterior) r.ordenado=false;
         anterior=msc;
         if(msc<=ate) r.n++;
        }
      r.saturado=r.n>capacidade;
     }
  };

// Transporte para a verificação independente que precisa de CopyTicksRange exato.
// A função não recebe count, portanto o destino fixo limita a alocação nativa.
class CFonteIntervalo : public CFonteTicks
  {
private:
   MqlTick recepcao[32769];
public:
   int CapacidadeNativa() const { return ArraySize(recepcao); }
   bool DestinoDinamico() const { return ArrayIsDynamic(recepcao); }
   virtual int Copiar(string ativo,long de,long ate,int limite,MqlTick &saida[],int &erro,bool &sinc)
     {
      if(de<=0 || ate<de) { erro=ERR_INVALID_PARAMETER; sinc=false; return -1; }
      ResetLastError();
      ulong inicio=GetMicrosecondCount();
      int n=CopyTicksRange(ativo,recepcao,COPY_TICKS_TRADE,(ulong)de,(ulong)ate);
      erro=GetLastError();
      tempo_nativo=GetMicrosecondCount()-inicio;
      sinc=SymbolIsSynchronized(ativo);
      total_bruto=n;
      if(n<=0) return n;
      if(n>ArraySize(recepcao)) { erro=ERR_INVALID_ARRAY; return -1; }
      primeiro_bruto=recepcao[0].time_msc; ultimo_bruto=recepcao[n-1].time_msc;
      int copiar=MathMin(n,limite);
      if(ArrayResize(saida,copiar)!=copiar || ArrayCopy(saida,recepcao,0,0,copiar)!=copiar)
        { erro=ERR_NOT_ENOUGH_MEMORY; return -1; }
      return copiar;
     }
  };

const ulong limites_medicao_us[13]={100,250,500,1000,2000,5000,10000,25000,50000,100000,250000,500000,1000000};
struct MedicaoFluxo
  {
   ulong ultima,pico,soma,vezes;
   ulong faixas[14];
   void Somar(ulong us)
     {
      ultima=us; pico=MathMax(pico,us); soma+=us; vezes++;
      int de=0,ate=ArraySize(limites_medicao_us);
      while(de<ate)
        {
         int meio=(de+ate)/2;
         if(us<=limites_medicao_us[meio]) ate=meio;
         else de=meio+1;
        }
      faixas[de]++;
     }
   double Media() const { return vezes>0 ? (double)soma/vezes : 0; }
   ulong TetoPercentil(uint percentual) const
     {
      if(vezes==0) return 0;
      ulong alvo=(vezes*percentual+99)/100,soma_faixas=0;
      for(int i=0;i<ArraySize(limites_medicao_us);i++)
        {
         soma_faixas+=faixas[i];
         if(soma_faixas>=alvo) return MathMin(limites_medicao_us[i],pico);
        }
      return pico;
     }
  };

// Os intervalos entre observações pertencem ao último contexto conhecido.
struct TemposAmostraFluxo
  {
   ulong inicio,segmento,observacao,ativo,desconectado;
   bool coletava,offline;
   void Reiniciar(ulong agora,bool online,bool coleta)
     {
      inicio=agora; segmento=agora; observacao=agora; ativo=0; desconectado=0;
      coletava=coleta && online; offline=!online;
     }
   void Observar(ulong agora,bool online,bool coleta)
     {
      ativo=Ativo(agora); desconectado=Desconectado(agora);
      observacao=agora; coletava=coleta && online; offline=!online;
     }
   ulong Total(ulong agora) const { return agora-inicio; }
   ulong Segmento(ulong agora) const { return agora-segmento; }
   ulong Ativo(ulong agora) const { return ativo+(coletava ? agora-observacao : 0); }
   ulong Desconectado(ulong agora) const { return desconectado+(offline ? agora-observacao : 0); }
  };

struct QualidadeFluxo
  {
   EstadoFluxo estado;
   long consultas,parciais,erros,erros4407,reconciliados,repetidos,divergencias,recuperacoes,interrupcoes;
   long segmento,lacuna_de,lacuna_ate;
   long divergencias_recuperadas,reordenacoes,economicas,metadados,incompletas,persistentes,sem_novos;
   long inclusoes_tardias,ausencias_consulta,correcoes_potenciais;
   long evidencia_de,evidencia_ate,lacuna_registros;
   string motivo,ultima_lacuna,ultima_divergencia;
   bool pendente,verificou;
   MedicaoFluxo nativa,reconciliacao,processamento;
   ulong ciclo_us,pico_us;
  };
struct LacunaFluxo
  {
   long segmento,de,ate,registros,evidencia_de,evidencia_ate;
   int ausentes,incluidos;
   datetime detectada_local;
   ulong detectada_ms;
   string motivo;
  };
struct ContinuidadeFluxo
  {
   long segmento,inicio_msc,confirmado_ate,estabilizado_ate,pendente_de,pendente_ate;
   datetime inicio_local;
   ulong inicio_ms;
   EstadoFluxo estado;
   bool lacunas_anteriores,confirmado;
  };
struct CursorFluxo
  {
   long de,ate,ultimo_msc;
   int retidos,no_ultimo;
  };
struct PosicaoConsumidor { long id,segmento; };
struct EntregaFluxo { bool perda,mudou_segmento; long segmento; };
struct ObservacaoTickFluxo
  {
   ulong primeiro_ms,aceito_ms,publicado_ms;
   datetime aceito_local;
   long id_inclusao;
   bool historico,inclusao,publicado,base,grupo_publicado;
  };
struct CoberturaObservadaFluxo { long ate; ulong observada_ms; };
struct InclusaoTardiaFluxo
  {
   long id,segmento,msc,de,ate,anterior_id;
   ulong primeiro_ms,publicado_ms,identificado_ms;
   int adicionais;
   double volume;
   bool apos,tem_primeiro,tem_publicacao;
  };

// Média e máximo exatos. Percentis usam o teto de faixas de 10 ms até 2 s
// e faixas dobradas depois disso. O peso é a multiplicidade observada.
struct DistribuicaoAtrasoFluxo
  {
   ulong amostras,soma,maximo,faixas[255];
   void Somar(ulong ms,int peso=1)
     {
      amostras+=peso; soma+=ms*peso; maximo=MathMax(maximo,ms);
      int i=(int)((MathMin(ms,(ulong)2000)+9)/10);
      ulong teto=2000;
      while(ms>teto) { teto=teto>ULONG_MAX/2 ? ULONG_MAX : teto*2; i++; }
      faixas[i]+=peso;
     }
   double Media() const { return amostras>0 ? (double)soma/amostras : 0; }
   bool Percentil(int p,ulong &ms) const
     {
      ms=0;
      if(p<1 || p>=100 || amostras<(ulong)((100+99-p)/(100-p))) return false;
      ulong alvo=(amostras*p+99)/100,total=0,teto=0;
      for(int i=0;i<ArraySize(faixas);i++)
        {
         teto=i<=200 ? (ulong)i*10 : (teto>ULONG_MAX/2 ? ULONG_MAX : teto*2);
         total+=faixas[i];
         if(total>=alvo) { ms=MathMin(teto,maximo); return true; }
        }
      return false;
     }
  };
struct MedicoesEstabilizacaoFluxo
  {
   long antes,apos,reconciliadas,sem_medicao;
   DistribuicaoAtrasoFluxo desde_observacao,desde_publicacao,tempo_publicacao;
  };
const int duracoes_janela_fluxo[6]={3,5,10,15,30,60};
struct MedicaoJanelasFluxo
  {
   ulong amostras,elegiveis[6];
  };
struct FrequenciaFluxo { long segundo,quantidade; };
struct ConciliacaoFluxo
  {
   int repetidos,afetados,pares_metadados,ausentes,incluidos;
   long msc,ultimo_msc;
   bool reordenou,metadados,economica,incompleta,tardia_publicada;
   string motivo;
  };

class CConciliadorFluxo
  {
private:
   double grade;
   int ordem_antiga[],ordem_nova[],auxiliar[];
public:
   int pares[];
   bool usados[];
   bool Preparar(int capacidade,double tamanho_tick)
     {
      grade=tamanho_tick;
      if(ArraySize(pares)>=capacidade) return true;
      return ArrayResize(ordem_antiga,capacidade)==capacidade && ArrayResize(ordem_nova,capacidade)==capacidade &&
             ArrayResize(auxiliar,capacidade)==capacidade && ArrayResize(usados,capacidade)==capacidade &&
             ArrayResize(pares,capacidade)==capacidade;
     }
   long BytesBuffers() const
     {
      return (long)(ArraySize(ordem_antiga)+ArraySize(ordem_nova)+ArraySize(auxiliar)+ArraySize(pares))*sizeof(int)+
             (long)ArraySize(usados)*sizeof(bool);
     }
   int CompararEconomia(const MqlTick &a,const MqlTick &b) const
     {
      const uint relevantes=TICK_FLAG_LAST|TICK_FLAG_VOLUME|TICK_FLAG_BUY|TICK_FLAG_SELL;
      uint fa=a.flags&relevantes,fb=b.flags&relevantes;
      if(fa!=fb) return fa<fb ? -1 : 1;
      if(fa==0) return 0;
      if(a.time!=b.time) return a.time<b.time ? -1 : 1;
      if(a.last!=b.last)
        {
         long ia,ib;
         double pa=IndiceDoPreco(a.last,grade,ia) ? PrecoDoIndice(ia,grade) : a.last;
         double pb=IndiceDoPreco(b.last,grade,ib) ? PrecoDoIndice(ib,grade) : b.last;
         int preco=CompararNumero(pa,pb);
         if(preco!=0) return preco;
        }
      if(!EvidenciaVolume(a)) return 0;
      bool ra=Positivo(a.volume_real),rb=Positivo(b.volume_real);
      if(ra!=rb) return (int)ra-(int)rb;
      if(!ra && a.volume!=b.volume) return a.volume<b.volume ? -1 : 1;
      if(!ra) return 0;
      int volume=CompararNumero(a.volume_real,b.volume_real);
      if(volume!=0) return volume;
      return (int)(a.volume>0)-(int)(b.volume>0); // Preserva a métrica de presença do campo inteiro.
     }
   int CompararBruto(const MqlTick &a,const MqlTick &b) const
     {
      if(a.time!=b.time) return a.time<b.time ? -1 : 1;
      if(a.flags!=b.flags) return a.flags<b.flags ? -1 : 1;
      if(a.volume!=b.volume) return a.volume<b.volume ? -1 : 1;
      int ordem=CompararNumero(a.last,b.last);
      if(ordem==0) ordem=CompararNumero(a.volume_real,b.volume_real);
      if(ordem==0) ordem=CompararNumero(a.bid,b.bid);
      if(ordem==0) ordem=CompararNumero(a.ask,b.ask);
      return ordem;
     }
   void OrdenarGrupo(const MqlTick &dados[],int inicio,int n,int &ordem[])
     {
      for(int i=0;i<n;i++) ordem[i]=inicio+i;
      // Ordenação estável dos índices. O lote entregue mantém a ordem retornada.
      for(int largura=1;largura<n;largura*=2)
        {
         for(int de=0;de<n;de+=2*largura)
           {
            int meio=MathMin(de+largura,n),fim=MathMin(meio+largura,n),a=de,b=meio;
            for(int k=de;k<fim;k++)
              {
               bool esquerda=b>=fim;
               if(!esquerda && a<meio)
                 {
                  int c=CompararEconomia(dados[ordem[a]],dados[ordem[b]]);
                  esquerda=c<0 || (c==0 && CompararBruto(dados[ordem[a]],dados[ordem[b]])<=0);
                 }
               auxiliar[k]=esquerda ? ordem[a++] : ordem[b++];
              }
           }
         ArrayCopy(ordem,auxiliar,0,0,n);
        }
     }
   void ParearGrupo(const MqlTick &antigos[],int de,int ate,const MqlTick &lote[],int inicio,int fim,ConciliacaoFluxo &r)
     {
      int a=de,b=inicio;
      while(a<ate && b<fim && MesmoTick(antigos[a],lote[b])) { pares[b++]=++a; }
      if(a==ate || b==fim)
        {
         if(b<fim) ArrayFill(pares,b,fim-b,0);
         r.repetidos=a-de;
         return;
        }
      for(int i=inicio;i<fim;i++) pares[i]=0;
      int na=ate-de,nb=fim-inicio;
      ArrayFill(usados,0,na,false);
      OrdenarGrupo(antigos,de,na,ordem_antiga);
      OrdenarGrupo(lote,inicio,nb,ordem_nova);
      a=0; b=0;
      while(a<na && b<nb)
        {
         int oa=ordem_antiga[a],ob=ordem_nova[b];
         int c=CompararEconomia(antigos[oa],lote[ob]);
         if(c<0) { a++; continue; }
         if(c>0) { b++; continue; }
         int fa=a+1,fb=b+1;
         while(fa<na && CompararEconomia(antigos[oa],antigos[ordem_antiga[fa]])==0) fa++;
         while(fb<nb && CompararEconomia(antigos[oa],lote[ordem_nova[fb]])==0) fb++;
         // Se os metadados permitem identificar uma ocorrência, priorize a correspondência bruta.
         int ai=a,bi=b;
         while(ai<fa && bi<fb)
           {
            int ia=ordem_antiga[ai],ib=ordem_nova[bi];
            int bruto=CompararBruto(antigos[ia],lote[ib]);
            if(bruto<=0) ai++;
            if(bruto>=0) bi++;
            if(bruto==0) { usados[ia-de]=true; pares[ib]=ia+1; }
           }
         ai=a; bi=b;
         while(ai<fa && bi<fb)
           {
            int ia=ordem_antiga[ai],ib=ordem_nova[bi];
            if(usados[ia-de]) { ai++; continue; }
            if(pares[ib]!=0) { bi++; continue; }
            usados[ia-de]=true;
            pares[ib]=ia+1; ai++; bi++;
            r.metadados=true;
            r.pares_metadados++;
           }
         a=fa; b=fb;
        }
      int maior=0;
      for(int i=inicio;i<fim;i++)
        {
         if(pares[i]==0) continue;
         r.reordenou|=pares[i]<maior;
         maior=MathMax(maior,pares[i]);
         r.repetidos++;
        }
     }
  };

struct ComparacaoLeiturasFluxo
  {
   long ausentes,incluidos,metadados,grupos_economicos,grupos_multiplicidade,grupos_metadados;
   long primeiro_diferente,ultimo_diferente;
  };

// Os dois recortes já foram validados e ordenados por milissegundo.
void CompararLeituras(CConciliadorFluxo &conciliador,const MqlTick &antigos[],int a,int fim_a,
                     const MqlTick &novos[],int b,int fim_b,ComparacaoLeiturasFluxo &r)
  {
   ZeroMemory(r);
   while(a<fim_a || b<fim_b)
     {
      long anterior=a<fim_a ? antigos[a].time_msc : LONG_MAX;
      long atual=b<fim_b ? novos[b].time_msc : LONG_MAX;
      long ms=MathMin(anterior,atual);
      int fa=a,fb=b;
      while(fa<fim_a && antigos[fa].time_msc==ms) fa++;
      while(fb<fim_b && novos[fb].time_msc==ms) fb++;
      ConciliacaoFluxo grupo={};
      if(fa>a && fb>b) conciliador.ParearGrupo(antigos,a,fa,novos,b,fb,grupo);
      int ausentes=fa-a-grupo.repetidos,incluidos=fb-b-grupo.repetidos;
      r.ausentes+=ausentes; r.incluidos+=incluidos; r.metadados+=grupo.pares_metadados;
      if(ausentes!=incluidos) r.grupos_multiplicidade++;
      if(ausentes>0 || incluidos>0) r.grupos_economicos++;
      else if(grupo.metadados) r.grupos_metadados++;
      if(ausentes>0 || incluidos>0 || grupo.metadados)
        {
         if(r.primeiro_diferente==0) r.primeiro_diferente=ms;
         r.ultimo_diferente=ms;
        }
      a=fa; b=fb;
     }
  }

enum MarcacaoLoteFluxo { JaPublicado=1, DaFronteira=2, JaObservado=4 };
enum LimitesEstabilizacaoFluxo { OF_MARCOS=2001, OF_INCLUSOES=64 };

class COrderFlowEngine
  {
private:
   ConfigFluxo cfg;
   CFonteTicks nativa;
   MqlTick lote[],janela[],base[],provisorios[];
   ObservacaoTickFluxo metas[],metas_lote[];
   CoberturaObservadaFluxo marcos[OF_MARCOS];
   InclusaoTardiaFluxo inclusoes[OF_INCLUSOES];
   MqlTick excedentes[],excedentes_consulta[],excedentes_uniao[];
   int primeiro_marco,n_marcos,n_excedentes;
   long publicado_ate,cobertura_madura,limite_publicacao,id_inclusao,piso_inclusao;
   long ultimo_sobrescrito,ultimo_invalido,n_provisorios;
   double volume_provisorio;
   ulong segundo_medicao;
   bool mediu_janelas;
   int selecao[]; // As três marcas ocupam os bits baixos. Os demais guardam o índice do par mais um.
   CConciliadorFluxo conciliador;
   int quantidade_provisoria;
   EventoFluxo anel[];
   LacunaFluxo lacunas[64];
   FrequenciaFluxo mercado[301],chegada[301],processamento[301];
   int base_n,capacidade,tentativas,publicar,fim_lote,novos_lote;
   long numero_id,piso_id,alvo_fixo,fim_aceito;
   long inicio_pendencia,segmento_de,ultimo_alvo;
   bool precisa_base,base_incerta,em_lote,retomando,divergencia_pendente,rever_lote,janela_inalterada;
   ulong proxima,observado,segmento_inicio_ms,observacao_provisoria;
   datetime relogio_local,segmento_inicio_local;
   int ultima_ausencia,ultima_inclusao;
   bool ConferirFaixa(const MqlTick &antigos[],int a,int fim_antigo,int b,int fim_novo,
                       long fechado_antes,int marca,ConciliacaoFluxo &r)
     {
      while(a<fim_antigo || b<fim_novo)
        {
         long ta=a<fim_antigo ? antigos[a].time_msc : LONG_MAX;
         long tb=b<fim_novo ? lote[b].time_msc : LONG_MAX;
         if(a==fim_antigo && tb>=fechado_antes) break;
         long ms=MathMin(ta,tb);
         int fa=a,fb=b;
         while(fa<fim_antigo && antigos[fa].time_msc==ms) fa++;
         while(fb<fim_novo && lote[fb].time_msc==ms) fb++;
         ConciliacaoFluxo grupo={};
         if(fa>a && fb>b) conciliador.ParearGrupo(antigos,a,fa,lote,b,fb,grupo);
         int faltam=fa-a-grupo.repetidos,sobram=fb-b-grupo.repetidos;
         bool tardia=sobram>0 && ms<fechado_antes;
         if(faltam>0 || (tardia && marca!=JaObservado))
           {
            r.msc=ms; r.afetados=MathMax(faltam,sobram);
            r.ausentes=faltam; r.incluidos=sobram;
            r.incompleta=faltam>0 && sobram==0;
            r.economica=!r.incompleta;
            r.motivo=r.incompleta ? "registros anteriormente observados ausentes na consulta" :
                     (faltam>0 ? "possível correção histórica ou substituição de ocorrências incompatíveis" :
                                  "inclusão tardia observada em milissegundo já encerrado");
            if(faltam==1 && sobram==1)
              {
               int ia=a,ib=b;
               while(conciliador.usados[ia-a]) ia++;
               while(conciliador.pares[ib]!=0) ib++;
               const uint negocio=TICK_FLAG_LAST|TICK_FLAG_VOLUME|TICK_FLAG_BUY|TICK_FLAG_SELL;
               r.motivo="possível correção histórica · incompatibilidade de";
               if(antigos[ia].time!=lote[ib].time) r.motivo+=" timestamp";
               if((antigos[ia].flags&negocio)!=(lote[ib].flags&negocio)) r.motivo+=" flags de negócio/agressão";
               if(CompararNumero(antigos[ia].last,lote[ib].last)!=0) r.motivo+=" preço";
               if(CompararNumero(antigos[ia].volume_real,lote[ib].volume_real)!=0 || antigos[ia].volume!=lote[ib].volume)
                  r.motivo+=" volume";
              }
            return false;
           }
         // Confira o restante da faixa antes de identificar um excedente puro.
         if(tardia && !r.tardia_publicada)
           {
            r.tardia_publicada=true; r.msc=ms; r.afetados=sobram; r.incluidos=sobram;
            r.economica=true; r.motivo="inclusão tardia observada em milissegundo já encerrado";
           }
         if(marca!=0 && grupo.repetidos>0)
            for(int i=b;i<fb;i++)
               if(conciliador.pares[i]>0)
                 {
                  selecao[i]|=marca;
                  if(marca==JaObservado) selecao[i]|=conciliador.pares[i]<<3;
                 }
         r.repetidos+=grupo.repetidos;
         if(grupo.reordenou || grupo.metadados)
           {
            if(r.msc==0) r.msc=ms;
            r.ultimo_msc=ms;
           }
         r.reordenou|=grupo.reordenou; r.metadados|=grupo.metadados;
         a=fa; b=fb;
        }
      return true;
     }
   void RegistrarInclusao(long msc,int n,double volume,bool apos,const ObservacaoTickFluxo &meta,bool testemunha)
     {
      long id=++id_inclusao;
      InclusaoTardiaFluxo evento={id,qualidade.segmento,msc,msc,msc,meta.id_inclusao,meta.primeiro_ms,
                                 meta.publicado_ms,observado,n,volume,apos,testemunha,meta.grupo_publicado};
      inclusoes[(int)((id-1)%OF_INCLUSOES)]=evento;
      if(apos) estabilizacao.apos+=n;
      else estabilizacao.antes+=n;
      if(testemunha) estabilizacao.desde_observacao.Somar(observado-meta.primeiro_ms,n);
      else estabilizacao.sem_medicao+=n;
      if(meta.grupo_publicado) estabilizacao.desde_publicacao.Somar(observado-meta.publicado_ms,n);
     }
   double VolumeValido(const MqlTick &tick) const
     {
      EventoFluxo e;
      Normalizar(tick,propriedades,e);
      return e.valido ? e.volume : 0;
     }
   void RegistrarExcedentesPublicados(long fechado_antes)
     {
      // Retenha a maior multiplicidade observada por chave enquanto a faixa estiver auditável.
      int n=0;
      for(int i=0;i<fim_lote && lote[i].time_msc<fechado_antes;i++)
         if(selecao[i]==0) n++;
      if(ArrayResize(excedentes_consulta,n)!=n ||
         ArrayResize(excedentes,cfg.maximo)!=cfg.maximo ||
         ArrayResize(excedentes_uniao,cfg.maximo)!=cfg.maximo)
        { diagnostico_excedentes_limitado=true; return; }
      n=0;
      for(int i=0;i<fim_lote && lote[i].time_msc<fechado_antes;i++)
         if(selecao[i]==0) excedentes_consulta[n++]=lote[i];
      int a=0,b=0,k=0,j=0;
      while(a<n_excedentes && excedentes[a].time_msc<cursor.de) a++;
      // Se o limite for atingido, as testemunhas anteriores conservam precedência.
      while(a<n_excedentes || b<n)
        {
         long ta=a<n_excedentes ? excedentes[a].time_msc : LONG_MAX;
         long tb=b<n ? excedentes_consulta[b].time_msc : LONG_MAX;
         long ms=MathMin(ta,tb);
         int fa=a,fb=b;
         while(fa<n_excedentes && excedentes[fa].time_msc==ms) fa++;
         while(fb<n && excedentes_consulta[fb].time_msc==ms) fb++;
         if(fa>a && fb>b)
           {
            ConciliacaoFluxo grupo={};
            conciliador.ParearGrupo(excedentes,a,fa,excedentes_consulta,b,fb,grupo);
           }
         for(int i=a;i<fa;i++) excedentes_uniao[k++]=excedentes[i];
         int novos=0;
         double volume=0;
         for(int i=b;i<fb;i++)
           {
            if(fa>a && conciliador.pares[i]>0) continue;
            if(k+(n_excedentes-fa)>=cfg.maximo)
              { diagnostico_excedentes_limitado=true; break; }
            excedentes_uniao[k++]=excedentes_consulta[i]; novos++;
            volume+=VolumeValido(excedentes_consulta[i]);
           }
         while(j<cursor.retidos && janela[j].time_msc<ms) j++;
         if(novos>0)
           {
            ObservacaoTickFluxo meta={};
            bool testemunha=j<cursor.retidos && janela[j].time_msc==ms;
            if(testemunha) meta=metas[j];
            RegistrarInclusao(ms,novos,volume,true,meta,testemunha);
           }
         a=fa; b=fb;
        }
      ArraySwap(excedentes,excedentes_uniao); n_excedentes=k;
     }
   void PrepararObservacoes(long capturado_ate,bool fronteira_base)
     {
      int anterior=0,parcial=0;
      for(int i=0;i<fim_lote;)
        {
         long ms=lote[i].time_msc;
         int fim=i+1;
         while(fim<fim_lote && lote[fim].time_msc==ms) fim++;
         while(anterior<cursor.retidos && janela[anterior].time_msc<ms) anterior++;
         bool testemunha=anterior<cursor.retidos && janela[anterior].time_msc==ms;
         ObservacaoTickFluxo grupo={};
         if(testemunha) grupo=metas[anterior];
         else grupo.primeiro_ms=observado;
         while(parcial<quantidade_provisoria && provisorios[parcial].time_msc<ms) parcial++;
         bool testemunha_parcial=parcial<quantidade_provisoria && provisorios[parcial].time_msc==ms;
         if(testemunha_parcial) grupo.primeiro_ms=MathMin(grupo.primeiro_ms,observacao_provisoria);
         int novos=0;
         double volume=0;
         for(int j=i;j<fim;j++)
           {
            int par=selecao[j]>>3;
            if(par>0)
              {
               metas_lote[j]=metas[par-1];
               if(metas_lote[j].publicado || metas_lote[j].base) selecao[j]|=JaPublicado;
               continue;
              }
            ObservacaoTickFluxo meta={};
            meta.primeiro_ms=grupo.primeiro_ms; meta.aceito_ms=observado; meta.aceito_local=relogio_local;
            meta.historico=ms<transicao || (selecao[j]&DaFronteira)!=0;
            meta.base=fronteira_base;
            bool inclusao=!meta.base && ms<=capturado_ate && (ms>publicado_ate || cfg.estabilizacao_ms==0);
            double vol=0;
            if(!meta.base && (cfg.estabilizacao_ms>0 || inclusao)) vol=VolumeValido(lote[j]);
            if(inclusao) { meta.inclusao=true; novos++; volume+=vol; }
            if(cfg.estabilizacao_ms>0 && vol>0) { n_provisorios++; volume_provisorio+=vol; }
            metas_lote[j]=meta;
           }
         if(novos>0)
           {
            RegistrarInclusao(ms,novos,volume,grupo.grupo_publicado,grupo,testemunha || testemunha_parcial);
            grupo.id_inclusao=id_inclusao;
           }
         for(int j=i;j<fim;j++)
           {
            metas_lote[j].id_inclusao=grupo.id_inclusao;
            metas_lote[j].grupo_publicado=grupo.grupo_publicado;
            metas_lote[j].publicado_ms=grupo.publicado_ms;
           }
         i=fim;
        }
     }
   long LimiteMaduro(long ate,ulong agora)
     {
      ulong espera=(ulong)cfg.estabilizacao_ms;
      while(n_marcos>0 && agora-marcos[primeiro_marco].observada_ms>=espera)
        {
         cobertura_madura=marcos[primeiro_marco].ate;
         primeiro_marco=(primeiro_marco+1)%OF_MARCOS; n_marcos--;
        }
      int ultimo_marco=(primeiro_marco+n_marcos+OF_MARCOS-1)%OF_MARCOS;
      if(ate>(n_marcos>0 ? marcos[ultimo_marco].ate : cobertura_madura))
        {
         if(n_marcos>0 && marcos[ultimo_marco].observada_ms==agora) marcos[ultimo_marco].ate=ate;
         else
           {
            int i=(primeiro_marco+n_marcos)%OF_MARCOS;
            marcos[i].ate=ate; marcos[i].observada_ms=agora; n_marcos++;
           }
        }
      long limite=MathMin(ate,cobertura_madura);
      for(int i=0;i<fim_lote && lote[i].time_msc<=limite;i++)
        {
         if((selecao[i]&JaPublicado)==0 && agora-metas_lote[i].primeiro_ms<espera)
            return lote[i].time_msc-1;
        }
      return limite;
     }
   void FrequenciaSomar(FrequenciaFluxo &f[],long segundo)
     {
      int i=(int)(segundo%301);
      if(f[i].segundo>segundo) return;
      if(f[i].segundo!=segundo) { f[i].segundo=segundo; f[i].quantidade=0; }
      f[i].quantidade++;
     }
   void RegistrarLacuna(string motivo,long de,long ate,long afetados=-1,long evidencia=0,int ausentes=0,int incluidos=0)
     {
      qualidade.interrupcoes++; qualidade.segmento++;
      qualidade.lacuna_de=de; qualidade.lacuna_ate=ate; qualidade.ultima_lacuna=motivo;
      qualidade.lacuna_registros=afetados;
      qualidade.verificou=false; qualidade.estado=OFNaoConfirmado;
      qualidade.pendente=true; qualidade.motivo=motivo;
      int i=(int)(qualidade.segmento%64);
      lacunas[i].segmento=qualidade.segmento;
      lacunas[i].de=de; lacunas[i].ate=ate; lacunas[i].motivo=motivo; lacunas[i].detectada_local=TimeLocal();
      lacunas[i].detectada_ms=observado;
      lacunas[i].registros=afetados;
      lacunas[i].ausentes=ausentes; lacunas[i].incluidos=incluidos;
      lacunas[i].evidencia_de=evidencia>0 ? evidencia : de;
      lacunas[i].evidencia_ate=evidencia>0 ? evidencia : ate;
      segmento_de=ate+1; segmento_inicio_ms=observado; segmento_inicio_local=lacunas[i].detectada_local;
      publicado_ate=ate; cobertura_madura=ate; primeiro_marco=0; n_marcos=0;
      n_provisorios=0; volume_provisorio=0; n_excedentes=0;
     }
   void Interromper(string motivo,long de,long ate,long afetados,long evidencia,int ausentes,int incluidos)
     {
      RegistrarLacuna(motivo,de,ate,afetados,evidencia,ausentes,incluidos);
      quantidade_provisoria=0;
      ZeroMemory(cursor);
      cursor.de=ate+1; cursor.ate=ate;
      alvo_fixo=0; tentativas=0; inicio_pendencia=0; retomando=false; em_lote=false; divergencia_pendente=false; rever_lote=false;
      capacidade=cfg.inicial;
     }
   void Falha(string motivo,bool divergente,long fim_afetado,long evidencia=0,int afetados=-1,int ausentes=0,int incluidos=0)
     {
      qualidade.motivo=motivo; qualidade.pendente=true; qualidade.verificou=false;
      qualidade.estado=OFRecuperando;
      long inicio_falha=evidencia>0 ? MathMin(evidencia,cursor.ate+1) : consulta.de;
      inicio_pendencia=inicio_pendencia>0 ? MathMin(inicio_pendencia,inicio_falha) : inicio_falha;
      if(divergente)
        {
         qualidade.divergencias++; divergencia_pendente=true;
         qualidade.ultima_divergencia=motivo;
         qualidade.evidencia_de=evidencia>0 ? evidencia : consulta.de;
         qualidade.evidencia_ate=evidencia>0 ? evidencia : fim_afetado;
         consulta_divergente=consulta;
         ultima_ausencia=ausentes; ultima_inclusao=incluidos;
        }
      // A primeira releitura é rápida. A segunda dá tempo à sincronização assíncrona.
      retomando=true; proxima=observado+(tentativas==0 ? 50 : 150);
      if(++tentativas>=3)
        {
         long de=precisa_base ? inicio_solicitado : inicio_pendencia;
         qualidade.persistentes++;
         if(precisa_base) { precisa_base=false; base_n=0; }
         if(cfg.estabilizacao_ms>0 && cursor.ate>publicado_ate) de=MathMin(de,publicado_ate+1);
         Interromper("divergência persistente após "+IntegerToString(tentativas)+" consultas · "+motivo,
                     de,MathMax(cursor.ate,fim_afetado),afetados,evidencia,ausentes,incluidos);
        }
     }
   void FalhaConciliacao(const ConciliacaoFluxo &r,const string origem)
     {
      if(r.economica) qualidade.economicas++;
      if(r.ausentes>0 && r.incluidos>0) qualidade.correcoes_potenciais++;
      if(r.ausentes==0 && r.incluidos>0) qualidade.inclusoes_tardias++;
      if(r.ausentes>0 && r.incluidos==0) qualidade.ausencias_consulta++;
      if(r.incompleta) { qualidade.incompletas++; qualidade.parciais++; }
      Falha(origem+" · "+r.motivo,true,r.msc,r.msc,r.afetados,r.ausentes,r.incluidos);
     }
   void RegistrarConciliacao(const ConciliacaoFluxo &r)
     {
      if(r.reordenou) qualidade.reordenacoes++;
      if(r.metadados) qualidade.metadados++;
      if(r.reordenou || r.metadados)
        {
         qualidade.divergencias++;
         qualidade.divergencias_recuperadas++;
         if(!divergencia_pendente)
           {
            qualidade.ultima_divergencia=r.reordenou ? "reordenação intramilissegundo reconciliada" : "alteração apenas de metadados";
            if(r.reordenou && r.metadados) qualidade.ultima_divergencia+=" com alteração de metadados";
            qualidade.evidencia_de=r.msc; qualidade.evidencia_ate=r.ultimo_msc;
            consulta_divergente=consulta;
            ultima_ausencia=0; ultima_inclusao=0;
           }
        }
     }
   void Emitir(int i,ulong agora)
     {
      EventoFluxo e;
      Normalizar(lote[i],propriedades,e);
      e.segmento=qualidade.segmento;
      e.historico=metas_lote[i].historico;
      e.observado_ms=metas_lote[i].aceito_ms; e.observado_local=metas_lote[i].aceito_local;
      e.publicado_ms=agora; metas_lote[i].publicado=true;
      if(e.valido)
        {
         if(cfg.estabilizacao_ms>0)
           {
            n_provisorios--; volume_provisorio=n_provisorios==0 ? 0 : volume_provisorio-e.volume;
           }
         estabilizacao.tempo_publicacao.Somar(agora-e.observado_ms);
        }
      if(metas_lote[i].inclusao) estabilizacao.reconciliadas++;
      if(e.historico) AcumularEvento(e,historico);
      else AcumularEvento(e,amostra);
      if(!Candidato(e.bruto)) return;
      e.id=++numero_id;
      int slot=(int)((e.id-1)%cfg.buffer);
      if(e.id-piso_id>=cfg.buffer) ultimo_sobrescrito=anel[slot].bruto.time_msc;
      anel[slot]=e;
      if(!e.valido) ultimo_invalido=e.bruto.time_msc;
      if(e.valido && !e.historico)
        {
         ultimo=e;
         FrequenciaSomar(mercado,e.bruto.time_msc/1000);
         FrequenciaSomar(chegada,(long)(e.observado_ms/1000));
         FrequenciaSomar(processamento,(long)(agora/1000));
        }
     }
   void PublicarGrupo(int de,int ate,ulong agora)
     {
      if(!metas_lote[de].grupo_publicado)
        {
         bool emitir=false;
         for(int i=de;i<ate && !emitir;i++) emitir=(selecao[i]&JaPublicado)==0;
         if(emitir)
           {
            for(int i=de;i<ate;i++)
              {
               metas_lote[i].grupo_publicado=true;
               metas_lote[i].publicado_ms=agora;
              }
            long id=metas_lote[de].id_inclusao;
            while(id>=piso_inclusao && id>id_inclusao-OF_INCLUSOES)
              {
               int slot=(int)((id-1)%OF_INCLUSOES);
               inclusoes[slot].tem_publicacao=true;
               inclusoes[slot].publicado_ms=agora;
               id=inclusoes[slot].anterior_id;
              }
           }
        }
      for(int i=de;i<ate;i++)
         if((selecao[i]&JaPublicado)==0) Emitir(i,agora);
     }
   void Finalizar()
     {
      cursor.ate=fim_aceito;
      long piso_reconciliacao=cfg.estabilizacao_ms>0 ? publicado_ate : cursor.ate;
      long desde=MathMax(cursor.de,piso_reconciliacao-cfg.sobreposicao_ms+1);
      int j=0;
      while(j<fim_lote && lote[j].time_msc<desde) j++;
      // Em alta densidade mantenha grupos inteiros e espaço para progresso na próxima página.
      int meio=fim_lote-cfg.maximo/2;
      if(meio>j && meio<fim_lote)
        {
         long grupo=lote[meio].time_msc;
         while(j<meio && lote[j].time_msc<grupo && lote[j].time_msc<=piso_reconciliacao) j++;
         if(j>0) desde=MathMax(desde,lote[j-1].time_msc+1);
        }
      cursor.de=desde; cursor.retidos=fim_lote-j;
      if(cursor.retidos>0 && !(j==0 && janela_inalterada)) ArrayCopy(janela,lote,0,j,cursor.retidos);
      if(cursor.retidos>0) ArrayCopy(metas,metas_lote,0,j,cursor.retidos);
      if(fim_lote>0)
        {
         cursor.ultimo_msc=lote[fim_lote-1].time_msc;
         int k=fim_lote-1;
         while(k>=0 && lote[k].time_msc==cursor.ultimo_msc) k--;
         cursor.no_ultimo=fim_lote-1-k;
        }
      if(!rever_lote)
        {
         if(retomando) qualidade.recuperacoes++;
         if(divergencia_pendente) qualidade.divergencias_recuperadas++;
         retomando=false; divergencia_pendente=false;
        }
      rever_lote=false; tentativas=0; inicio_pendencia=0; alvo_fixo=0; em_lote=false; proxima=0;
      if(cursor.ate>transicao) ArrayFree(base);
     }
   bool PrepararLote(long de,ulong agora)
     {
      if(consulta.erro!=0 || consulta.recebidos<0) qualidade.erros++;
      if(consulta.erro==ERR_HISTORY_SMALL_BUFFER) qualidade.erros4407++;
      bool incompleta=consulta.erro!=0 || consulta.recebidos<0 || !consulta.sincronizado || !consulta.ordenado;
      if(!consulta.Integra()) qualidade.parciais++;
      if(incompleta)
        { qualidade.incompletas++; if(precisa_base) base_incerta=true; }
      if(!consulta.ordenado)
        { Falha("ordem entre milissegundos ou retorno incompatível com o intervalo",true,alvo_fixo); return false; }
      bool limite=consulta.saturado || consulta.erro==ERR_HISTORY_SMALL_BUFFER || consulta.erro==ERR_NOT_ENOUGH_MEMORY;
      if(incompleta && consulta.n>0 && quantidade_provisoria==0)
        {
         // A testemunha aceita tem precedência na faixa antiga. Na borda, guarde evidência
         // provisória apenas se ela contém todas as ocorrências previamente aceitas.
         int i=0,reter=MathMin(consulta.n,capacidade);
         while(i<reter && lote[i].time_msc<cursor.ate) i++;
         if(i<reter && lote[i].time_msc==cursor.ate && cursor.no_ultimo>0 && cursor.retidos>=cursor.no_ultimo &&
            cursor.ultimo_msc==cursor.ate)
           {
            int fim=i;
            while(fim<reter && lote[fim].time_msc==cursor.ate) fim++;
            ConciliacaoFluxo borda={};
            conciliador.ParearGrupo(janela,cursor.retidos-cursor.no_ultimo,cursor.retidos,lote,i,fim,borda);
            if(borda.repetidos<cursor.no_ultimo) i=fim;
           }
         if(reter>i && ArrayCopy(provisorios,lote,0,i,reter-i)!=reter-i)
           { Falha("memória insuficiente para resposta provisória",false,alvo_fixo); return false; }
         quantidade_provisoria=reter-i;
         observacao_provisoria=observado;
        }
      if(limite && capacidade<cfg.maximo)
        {
         capacidade=MathMin(cfg.maximo,capacidade*2);
         qualidade.estado=OFParcial; qualidade.motivo="ampliando lote"; qualidade.pendente=true;
         return false;
        }
      if(incompleta)
        {
         long piso=MathMax(cursor.ate,de);
         if(limite && alvo_fixo>piso)
           {
            alvo_fixo=piso+(alvo_fixo-piso)/2;
            qualidade.estado=OFParcial; qualidade.pendente=true; qualidade.motivo="reduzindo intervalo"; return false;
           }
         if(!consulta.sincronizado)
           {
            retomando=true; proxima=agora+50; qualidade.pendente=true;
            qualidade.estado=OFSincronizando; qualidade.motivo="aguardando sincronização da consulta"; return false;
           }
         Falha("consulta incompleta, código "+IntegerToString(consulta.erro),false,alvo_fixo);
         if(tentativas>0 && consulta.erro==ERR_HISTORY_TIMEOUT) qualidade.estado=OFSincronizando;
         return false;
        }
      fim_aceito=alvo_fixo; fim_lote=consulta.n;
      if(consulta.saturado)
        {
         // Só o prefixo anterior ao timestamp da sentinela está integralmente delimitado.
         long corte=lote[capacidade].time_msc;
         if(corte==de) { Falha("limite de memória em um milissegundo",false,corte,corte); return false; }
         fim_aceito=corte-1;
         while(fim_lote>0 && lote[fim_lote-1].time_msc>=corte) fim_lote--;
        }
      ArrayFill(selecao,0,fim_lote,0);
      ConciliacaoFluxo anterior={},evidencia={},fronteira={};
      int conferir=0;
      while(conferir<cursor.retidos && janela[conferir].time_msc<=fim_aceito) conferir++;
      long fechado_antes=cfg.estabilizacao_ms>0 ? publicado_ate+1 : cursor.ate;
      if(!ConferirFaixa(janela,0,conferir,0,fim_lote,fechado_antes,JaObservado,anterior))
        {
         string origem=cfg.estabilizacao_ms>0 && anterior.msc>publicado_ate ?
                       "sobreposição provisória" : "sobreposição publicada";
         FalhaConciliacao(anterior,origem); return false;
        }
      int primeiro=0,vistos=0;
      while(primeiro<quantidade_provisoria && provisorios[primeiro].time_msc<de) primeiro++;
      vistos=primeiro;
      while(vistos<quantidade_provisoria && provisorios[vistos].time_msc<=fim_aceito) vistos++;
      if(vistos>primeiro && !ConferirFaixa(provisorios,primeiro,vistos,0,fim_lote,0,0,evidencia))
        { FalhaConciliacao(evidencia,"resposta provisória divergente"); return false; }
      if(precisa_base)
        {
         base_n=fim_lote;
         if(base_n>0 && ArrayCopy(base,lote,0,0,base_n)!=base_n)
           { qualidade.estado=OFErro; qualidade.motivo="memória da fronteira"; return false; }
         RegistrarConciliacao(evidencia);
         if(base_incerta)
            RegistrarLacuna("fronteira inicial obtida após nova consulta",transicao,transicao);
         precisa_base=false; alvo_fixo=0; tentativas=0; inicio_pendencia=0;
         if(cfg.minutos==0)
           {
            PrepararObservacoes(-1,true);
            cursor.retidos=base_n;
            if(base_n>0) ArrayCopy(janela,base,0,0,base_n);
            if(base_n>0) ArrayCopy(metas,metas_lote,0,0,base_n);
            cursor.ate=transicao;
            if(base_n>0) {cursor.ultimo_msc=transicao; cursor.no_ultimo=base_n;}
           }
         if(vistos==quantidade_provisoria) quantidade_provisoria=0;
         return false;
        }
      if(cfg.minutos>0 && cursor.ate<transicao && fim_aceito>=transicao && base_n>0 &&
         !ConferirFaixa(base,0,base_n,0,fim_lote,0,DaFronteira,fronteira))
        { FalhaConciliacao(fronteira,"fronteira de inicialização"); return false; }
      if(anterior.tardia_publicada)
        {
         if(fim_aceito>=cursor.ate) RegistrarExcedentesPublicados(fechado_antes);
         FalhaConciliacao(anterior,"sobreposição publicada"); return false;
        }
      anterior.reordenou|=evidencia.reordenou || fronteira.reordenou;
      anterior.metadados|=evidencia.metadados || fronteira.metadados;
      if(anterior.msc==0) anterior.msc=evidencia.msc>0 ? evidencia.msc : fronteira.msc;
      if(evidencia.msc>0) anterior.msc=MathMin(anterior.msc,evidencia.msc);
      if(fronteira.msc>0) anterior.msc=MathMin(anterior.msc,fronteira.msc);
      anterior.ultimo_msc=MathMax(anterior.ultimo_msc,MathMax(evidencia.ultimo_msc,fronteira.ultimo_msc));
      RegistrarConciliacao(anterior);
      qualidade.reconciliados+=conferir; qualidade.repetidos+=conferir;
      if(conferir>0) qualidade.verificou=true;
      if(consulta.saturado && fim_aceito<=cursor.ate && conferir==fim_lote &&
         (cfg.estabilizacao_ms==0 || fim_aceito<=publicado_ate))
        {
         // Só retire os grupos anteriores à sentinela quando todos foram conferidos.
         int sobra=cursor.retidos-conferir;
         for(int j=0;j<sobra;j++) { janela[j]=janela[conferir+j]; metas[j]=metas[conferir+j]; }
         cursor.retidos=sobra; cursor.de=fim_aceito+1;
         qualidade.pendente=true; qualidade.estado=OFParcial; qualidade.motivo="conferindo sobreposição em páginas";
         return false;
        }
      if(cfg.estabilizacao_ms>0 && fim_aceito<cursor.ate)
        {
         Falha("limite de consulta na faixa provisória",false,alvo_fixo); return false;
        }
      novos_lote=fim_lote-conferir;
      janela_inalterada=novos_lote==0 && conferir==cursor.retidos && !anterior.reordenou && !anterior.metadados;
      PrepararObservacoes(cursor.ate,false);
      if(vistos==quantidade_provisoria) quantidade_provisoria=0;
      limite_publicacao=cfg.estabilizacao_ms>0 ? LimiteMaduro(fim_aceito,observado) : fim_aceito;
      if(cfg.estabilizacao_ms>0) qualidade.verificou=true;
      publicar=0;
      // A referência de 0 ms ainda pode aceitar excedentes na borda aberta.
      while(publicar<fim_lote && lote[publicar].time_msc<fechado_antes) publicar++;
      em_lote=true;
      return true;
     }
   void Rodar(CFonteTicks &fonte,long alvo,ulong agora,ulong inicio,bool relogio_real)
     {
      if(inicio_solicitado==0)
        {
         transicao=alvo;
         inicio_solicitado=MathMax(1,transicao-(long)cfg.minutos*60000);
         cursor.de=inicio_solicitado; cursor.ate=cursor.de-1;
         publicado_ate=cursor.ate; cobertura_madura=cursor.ate;
         segmento_de=cfg.minutos==0 ? transicao+1 : inicio_solicitado;
         segmento_inicio_ms=agora; segmento_inicio_local=TimeLocal();
        }
      if(!em_lote)
        {
         if(agora<proxima) return;
         long de=precisa_base ? transicao : cursor.de;
         if(alvo<de || alvo<cursor.ate)
           {
            qualidade.estado=alvo<cursor.ate ? OFDesatualizado : OFEsperando;
            qualidade.motivo=alvo<cursor.ate ? "timestamp anterior à faixa conciliada" : "aguardando a próxima faixa";
            qualidade.pendente=true; return;
           }
         if(alvo_fixo==0)
           {
            alvo_fixo=precisa_base ? transicao : MathMin(alvo,cursor.ate+cfg.bloco_ms);
            if(!precisa_base && cursor.ate<transicao) alvo_fixo=MathMin(alvo_fixo,transicao);
           }
         observado=agora; relogio_local=TimeLocal();
         fonte.Consultar(propriedades.nome,de,alvo_fixo,capacidade,lote,consulta);
         if(relogio_real) { observado=GetTickCount64(); relogio_local=TimeLocal(); }
         qualidade.consultas++;
         qualidade.nativa.Somar(consulta.nativo_us);
         ulong antes=GetMicrosecondCount();
         bool pronto=PrepararLote(de,observado);
         qualidade.reconciliacao.Somar(GetMicrosecondCount()-antes);
         if(!pronto) return;
        }
      ulong antes=GetMicrosecondCount();
      while(publicar<fim_lote && lote[publicar].time_msc<=limite_publicacao)
        {
         if(GetMicrosecondCount()-inicio>=(ulong)cfg.orcamento_ms*1000) break;
         long ms=lote[publicar].time_msc;
         int fim=publicar+1;
         while(fim<fim_lote && lote[fim].time_msc==ms) fim++;
         PublicarGrupo(publicar,fim,relogio_real ? GetTickCount64() : agora);
         publicado_ate=MathMax(publicado_ate,ms);
         publicar=fim;
        }
      if(publicar==fim_lote || lote[publicar].time_msc>limite_publicacao)
        {
         publicado_ate=MathMax(publicado_ate,limite_publicacao);
         if(novos_lote==0) qualidade.sem_novos++;
         Finalizar();
         qualidade.pendente=cursor.ate<alvo || retomando;
         qualidade.estado=qualidade.pendente ? OFParcial : (qualidade.verificou ? OFConsistente :
                           (amostra.validos>0 ? OFNaoConfirmado : OFEsperando));
         qualidade.motivo=qualidade.pendente ? "lotes pendentes" : "";
        }
      qualidade.processamento.Somar(GetMicrosecondCount()-antes);
     }
   void MedirJanelas(ulong agora)
     {
      ulong segundo=agora/1000;
      if(inicio_solicitado==0 || (mediu_janelas && segundo==segundo_medicao)) return;
      mediu_janelas=true; segundo_medicao=segundo;
      janelas_estabilizadas.amostras++;
      for(int i=0;i<ArraySize(duracoes_janela_fluxo);i++)
        {
         long de=publicado_ate-(long)duracoes_janela_fluxo[i]*1000+1;
         if(JanelaEstabilizada(de,publicado_ate,qualidade.segmento)) janelas_estabilizadas.elegiveis[i]++;
        }
     }
public:
   COrderFlowEngine()
     {
      numero_id=0; piso_id=1; id_inclusao=0; piso_inclusao=1;
      ZeroMemory(qualidade);
     }
   PropriedadesFluxo propriedades;
   Negocios amostra,historico;
   EventoFluxo ultimo;
   CursorFluxo cursor;
   QualidadeFluxo qualidade;
   MedicoesEstabilizacaoFluxo estabilizacao;
   MedicaoJanelasFluxo janelas_estabilizadas;
   bool diagnostico_excedentes_limitado;
   ConsultaFluxo consulta,consulta_divergente;
   long inicio_solicitado,transicao;
   bool Configurar(const ConfigFluxo &c,const PropriedadesFluxo &p)
     {
      if(!c.Valida() || p.nome=="") return false;
      cfg=c; propriedades=p;
      if(ArrayResize(anel,c.buffer)!=c.buffer || ArrayResize(janela,c.maximo)!=c.maximo ||
         ArrayResize(selecao,c.maximo)!=c.maximo || ArrayResize(metas,c.maximo)!=c.maximo ||
         ArrayResize(metas_lote,c.maximo)!=c.maximo || !conciliador.Preparar(c.maximo,p.grade)) return false;
      NovaAmostra(c.minutos);
      return true;
     }
   void NovaAmostra(int minutos=0)
     {
      cfg.minutos=minutos; piso_id=numero_id+1;
      long anterior=qualidade.segmento;
      ZeroMemory(qualidade); qualidade.segmento=anterior+1; qualidade.lacuna_registros=-1;
      ZeroMemory(lacunas); ZeroMemory(cursor); ZeroMemory(consulta); ZeroMemory(amostra); ZeroMemory(historico); ZeroMemory(ultimo);
      ZeroMemory(consulta_divergente);
      ZeroMemory(mercado); ZeroMemory(chegada); ZeroMemory(processamento);
      ZeroMemory(estabilizacao); ZeroMemory(janelas_estabilizadas);
      publicado_ate=0; cobertura_madura=0; primeiro_marco=0; n_marcos=0; n_excedentes=0;
      piso_inclusao=id_inclusao+1; diagnostico_excedentes_limitado=false;
      ultimo_sobrescrito=0; ultimo_invalido=0; n_provisorios=0; volume_provisorio=0;
      mediu_janelas=false; segundo_medicao=0;
      quantidade_provisoria=0;
      inicio_solicitado=0; transicao=0; proxima=0; alvo_fixo=0; tentativas=0; inicio_pendencia=0;
      capacidade=cfg.inicial; em_lote=false; precisa_base=true; base_incerta=false; base_n=0; ArrayFree(base);
      retomando=false; divergencia_pendente=false; rever_lote=false; qualidade.pendente=true;
      segmento_de=0; ultimo_alvo=0; segmento_inicio_ms=0; segmento_inicio_local=0;
      ultima_ausencia=0; ultima_inclusao=0;
     }
   void Ressincronizar(string motivo)
     {
      if(inicio_solicitado==0) return;
      // O lote já conciliado é imutável. Termine a entrega antes de reler sua borda.
      if(em_lote)
        {
         rever_lote=true;
         // Na janela experimental, preserve só o que já foi publicado e releia os provisórios.
         if(cfg.estabilizacao_ms>0) Finalizar();
        }
      retomando=true; qualidade.pendente=true; qualidade.verificou=false;
      qualidade.estado=OFRecuperando; qualidade.motivo=motivo; proxima=0;
     }
   void AtualizarCom(CFonteTicks &fonte,long alvo,bool online,bool sincronismo,bool fechado,ulong agora,bool relogio_real=false)
     {
      if(alvo>0) ultimo_alvo=alvo;
      bool fechado_em_dia=fechado && !precisa_base && !em_lote && cursor.ate>=alvo &&
                          (cfg.estabilizacao_ms==0 || publicado_ate>=cursor.ate);
      if(!online || !sincronismo || fechado_em_dia || alvo<=0 || !Positivo(propriedades.grade))
        {
         if(!online || !sincronismo || (cfg.estabilizacao_ms>0 && alvo<=0))
            Ressincronizar("verificar intervalo após retomada");
         qualidade.estado=!online ? OFDesconectado : (!sincronismo ? OFSincronizando :
                          (fechado ? OFFechado : OFDesatualizado));
         MedirJanelas(agora); return;
        }
      ulong inicio=GetMicrosecondCount();
      Rodar(fonte,alvo,agora,inicio,relogio_real);
      if(em_lote) { qualidade.pendente=true; qualidade.estado=OFParcial; qualidade.motivo="processamento pendente"; }
      if(fechado) qualidade.estado=OFFechado;
      qualidade.ciclo_us=GetMicrosecondCount()-inicio;
      qualidade.pico_us=MathMax(qualidade.pico_us,qualidade.ciclo_us);
      MedirJanelas(agora);
     }
   void Atualizar(long alvo,bool online,bool sincronismo,bool fechado,ulong agora)
     { AtualizarCom(nativa,alvo,online,sincronismo,fechado,agora,true); }
   bool LacunaDoSegmento(long segmento,LacunaFluxo &resultado) const
     {
      if(segmento<=0) return false;
      int i=(int)(segmento%64);
      if(lacunas[i].segmento!=segmento) return false;
      resultado=lacunas[i]; return true;
     }
   void ContagensUltimaDivergencia(int &ausentes,int &incluidos) const
     { ausentes=ultima_ausencia; incluidos=ultima_inclusao; }
   void Continuidade(ContinuidadeFluxo &c) const
     {
      ZeroMemory(c);
      c.segmento=qualidade.segmento; c.inicio_msc=segmento_de;
      c.inicio_local=segmento_inicio_local; c.inicio_ms=segmento_inicio_ms;
      c.estado=qualidade.estado; c.lacunas_anteriores=qualidade.interrupcoes>0;
      c.confirmado_ate=cursor.ate>=segmento_de && segmento_de>0 ? cursor.ate : 0;
      c.estabilizado_ate=publicado_ate>=segmento_de && segmento_de>0 ? publicado_ate : 0;
      c.confirmado=qualidade.verificou && inicio_pendencia==0 && c.confirmado_ate>0;
      if(qualidade.pendente && segmento_de>0)
        {
         c.pendente_de=inicio_pendencia>0 ? inicio_pendencia : (precisa_base ? inicio_solicitado : cursor.ate+1);
         if(inicio_pendencia==0 && retomando && !precisa_base) c.pendente_de=MathMax(segmento_de,cursor.de);
         c.pendente_ate=MathMax(c.pendente_de,MathMax(alvo_fixo,ultimo_alvo));
        }
     }
   bool JanelaAtualConfirmada(long de,long ate,long segmento) const
     {
      ContinuidadeFluxo c;
      Continuidade(c);
      return c.confirmado && segmento==c.segmento && de>=c.inicio_msc && ate>=de && ate<=c.estabilizado_ate;
     }
   // Cobertura da fonte, independente da retenção de cada consumidor.
   bool CoberturaEstabilizada() const
     {
      ContinuidadeFluxo c;
      Continuidade(c);
      return !retomando && !em_lote && (c.estado==OFConsistente || c.estado==OFParcial) &&
             c.confirmado && c.estabilizado_ate>0;
     }
   long UltimoIdInclusao() const { return id_inclusao; }
   bool JanelaEstabilizada(long de,long ate,long segmento) const
     {
      if(retomando || em_lote || (qualidade.estado!=OFConsistente && qualidade.estado!=OFParcial) ||
         !JanelaAtualConfirmada(de,ate,segmento) || de<=ultimo_sobrescrito) return false;
      if(de>ultimo_invalido) return true;
      if(ate>=ultimo_invalido) return false;
      long primeiro=numero_id-Ocupacao()+1,a=primeiro,b=numero_id+1;
      while(a<b)
        {
         long meio=a+(b-a)/2;
         if(anel[(int)((meio-1)%cfg.buffer)].bruto.time_msc<de) a=meio+1;
         else b=meio;
        }
      for(long id=a;id<=numero_id;id++)
        {
         int i=(int)((id-1)%cfg.buffer);
         if(anel[i].bruto.time_msc>ate) break;
         if(!anel[i].valido) return false;
        }
      return true;
     }
   void TotaisProvisorios(long &negocios,double &volume) const
     { negocios=n_provisorios; volume=volume_provisorio; }
   bool FaixaProvisoria(long &de,long &ate) const
     {
      de=publicado_ate+1; ate=em_lote ? fim_aceito : cursor.ate;
      return cfg.estabilizacao_ms>0 && !precisa_base && ate>=de;
     }
   int LerProvisorios(int deslocamento,int limite,EventoFluxo &saida[]) const
     {
      if(ArrayResize(saida,0)<0 || deslocamento<0 || limite<1) return 0;
      long de,ate;
      if(!FaixaProvisoria(de,ate)) return 0;
      int n=em_lote ? fim_lote : cursor.retidos,entregues=0;
      limite=MathMin(limite,n);
      if(ArrayResize(saida,limite)!=limite) return -1;
      for(int i=em_lote ? publicar : 0;i<n && entregues<limite;i++)
        {
         MqlTick bruto=em_lote ? lote[i] : janela[i];
         if(bruto.time_msc<de || !Candidato(bruto)) continue;
         ObservacaoTickFluxo meta;
         if(em_lote) meta=metas_lote[i]; else meta=metas[i];
         if(meta.base || meta.publicado) continue;
         if(deslocamento>0) { deslocamento--; continue; }
         Normalizar(bruto,propriedades,saida[entregues]);
         saida[entregues].segmento=qualidade.segmento;
         saida[entregues].historico=meta.historico;
         saida[entregues].observado_ms=meta.aceito_ms; saida[entregues].observado_local=meta.aceito_local;
         entregues++;
        }
      ArrayResize(saida,entregues);
      return entregues;
     }
   // Evidência de inclusão. O cursor é independente dos IDs de negócios.
   bool ProximaInclusao(long &id,InclusaoTardiaFluxo &evento,bool &perda) const
     {
      long primeiro=MathMax(piso_inclusao,id_inclusao-OF_INCLUSOES+1);
      perda=id<primeiro-1;
      long proximo=MathMax(primeiro,id+1);
      if(proximo>id_inclusao) { if(perda) id=primeiro-1; return false; }
      evento=inclusoes[(int)((proximo-1)%OF_INCLUSOES)]; id=proximo;
      return true;
     }
   bool UltimaInclusao(InclusaoTardiaFluxo &evento) const
     { return InclusaoPorId(id_inclusao,evento); }
   bool InclusaoPorId(long id,InclusaoTardiaFluxo &evento) const
     {
      if(id<piso_inclusao || id<=id_inclusao-OF_INCLUSOES || id>id_inclusao) return false;
      evento=inclusoes[(int)((id-1)%OF_INCLUSOES)];
      return true;
     }
   // Referência para um gráfico recém-aberto (inclusive fora de sessão). Não entra na fila nem nos totais.
   bool UltimaReferencia(EventoFluxo &referencia,ulong &nativo_us)
     {
      MqlTick recentes[];
      ConsultaFluxo r;
      nativa.Consultar(propriedades.nome,0,LONG_MAX,255,recentes,r);
      nativo_us=r.nativo_us;
      if(r.erro!=0 || !r.sincronizado || !r.ordenado) return false;
      for(int i=r.n-1;i>=0;i--)
        {
         Normalizar(recentes[i],propriedades,referencia);
         if(referencia.valido) { referencia.historico=true; return true; }
        }
      return false;
     }
   int Ocupacao() const { return (int)MathMin(cfg.buffer,numero_id-piso_id+1); }
   void LimitesEstabilizados(long &primeiro,long &ultimo_id) const
     { primeiro=numero_id-Ocupacao()+1; ultimo_id=numero_id; }
   long BytesBuffers() const
     {
      return (long)ArraySize(anel)*sizeof(EventoFluxo)+
             (long)(ArraySize(janela)+ArraySize(lote)+ArraySize(base)+ArraySize(provisorios)+
                    ArraySize(excedentes)+ArraySize(excedentes_consulta)+ArraySize(excedentes_uniao))*sizeof(MqlTick)+
             (long)(ArraySize(metas)+ArraySize(metas_lote))*sizeof(ObservacaoTickFluxo)+
             sizeof(marcos)+sizeof(inclusoes)+sizeof(estabilizacao)+
             (long)ArraySize(selecao)*sizeof(int)+conciliador.BytesBuffers();
     }
   int Ler(PosicaoConsumidor &pos,int limite,EventoFluxo &saida[],EntregaFluxo &info)
     {
      ZeroMemory(info);
      long primeiro=numero_id-Ocupacao()+1;
      info.perda=pos.id<primeiro-1;
      long de=pos.id<numero_id ? MathMax(primeiro,pos.id+1) : numero_id+1;
      int n=(int)MathMax(0,MathMin(limite,numero_id-de+1));
      info.segmento=n>0 ? anel[(int)((de-1)%cfg.buffer)].segmento : qualidade.segmento;
      info.mudou_segmento=pos.segmento!=info.segmento;
      int entregues=0;
      while(entregues<n && anel[(int)((de+entregues-1)%cfg.buffer)].segmento==info.segmento) entregues++;
      if(ArrayResize(saida,entregues)!=entregues) return -1;
      for(int i=0;i<entregues;i++) saida[i]=anel[(int)((de+i-1)%cfg.buffer)];
      if(entregues>0) pos.id=saida[entregues-1].id;
      else if(info.perda && limite>0) pos.id=primeiro-1;
      pos.segmento=info.segmento;
      return entregues;
     }
   double Taxa(const FrequenciaFluxo &serie[],long segundo,int janela_seg) const
     {
      if(janela_seg<1 || janela_seg>300) return 0;
      long soma=0;
      for(int i=0;i<janela_seg && segundo>=i;i++)
        {
         int k=(int)((segundo-i)%301);
         if(serie[k].segundo==segundo-i) soma+=serie[k].quantidade;
        }
      return (double)soma/janela_seg;
     }
   double TaxaMercado(long servidor_seg,int s) const { return Taxa(mercado,servidor_seg,s); }
   double TaxaChegada(ulong ms,int s) const { return Taxa(chegada,(long)(ms/1000),s); }
   double TaxaProcessamento(ulong ms,int s) const { return Taxa(processamento,(long)(ms/1000),s); }
  };


struct Historico
  {
   long registros,primeiro,ultimo,retornos,provisorios,falha_de,falha_ate;
   int erro_sinc,erro_parcial,erro_ausencia,erro_outro;
   int blocos_ok,blocos_pendentes,subdivisoes,erros4407,tentativas,consultas,lacunas;
   string motivo_falha;
   Negocios negocios;
  };
struct BlocoFluxo { long de,ate; int profundidade,tentativas,capacidade; bool sondou_erro; };
struct TestemunhaHistorica { int inicio,fim; };

enum LimitesHistoricoFluxo
  {
   OF_HIST_CHAMADAS=512, OF_HIST_TENTATIVAS=3, OF_HIST_PROFUNDIDADE=18, OF_HIST_DURACAO_MS=120000
  };

class CHistoricoFluxo
  {
private:
   // CopyTicks usa array dinâmico com count expresso. Consultas além de ate
   // servem apenas de sentinela e ficam fora dos agregados históricos.
   CFonteTicks nativa;
   CConciliadorFluxo conciliador;
   ConfigFluxo cfg;
   BlocoFluxo pilha[OF_HIST_PROFUNDIDADE+1];
   TestemunhaHistorica testemunhas[16];
   int topo,janela,indice,n_testemunhas,n_evidencia;
   long faixa_ate,largura;
   bool acumulando;
   MqlTick dados[],evidencia[];
   ulong proxima,inicio_ms;
   long InicioFaixa(int k) const
     {
      const int minutos[4]={1,5,15,60};
      return ancora-(long)minutos[k]*60000;
     }
   long FimFaixa(int k) const { return k==0 ? ancora-1 : InicioFaixa(k-1)-1; }

   void Agendar(long de)
     {
      faixa_ate=FimFaixa(janela);
      topo=0; ZeroMemory(pilha[0]);
      pilha[0].de=de; pilha[0].ate=MathMin(faixa_ate,de+largura-1);
      n_testemunhas=0; n_evidencia=0;
      if(pilha[0].ate<faixa_ate)
         for(int k=janela;k<4;k++) janelas[k].blocos_pendentes++;
     }
   bool GuardarEvidencia()
     {
      int limite=3*(cfg.maximo+1);
      if(n_testemunhas>=ArraySize(testemunhas) || n_evidencia+consulta.n>limite) return false;
      if(ArrayResize(evidencia,n_evidencia+consulta.n,MathMin(cfg.maximo+1,limite-n_evidencia-consulta.n))<0 ||
         ArrayCopy(evidencia,dados,n_evidencia,0,consulta.n)!=consulta.n) return false;
      testemunhas[n_testemunhas].inicio=n_evidencia;
      n_evidencia+=consulta.n;
      testemunhas[n_testemunhas++].fim=n_evidencia;
      return true;
     }
   bool ConfereProvisorios(const BlocoFluxo &b)
     {
      if(n_testemunhas==0) return true;
      for(int i=0;i<n_testemunhas;i++)
        {
         int de=testemunhas[i].inicio,ate=testemunhas[i].fim;
         while(de<ate && evidencia[de].time_msc<b.de) de++;
         int fim=de;
         while(fim<ate && evidencia[fim].time_msc<=b.ate) fim++;
         if(fim==de) continue;
         ComparacaoLeiturasFluxo r;
         CompararLeituras(conciliador,evidencia,de,fim,dados,0,consulta.n,r);
         if(r.ausentes>0) return false;
        }
      return true;
     }
   bool Dividir(long corte,bool sondagem)
     {
      BlocoFluxo b=pilha[topo];
      if(corte<b.de || corte>=b.ate || b.profundidade>=OF_HIST_PROFUNDIDADE) return false;
      b.profundidade++; b.tentativas=0; b.capacidade=0; b.sondou_erro|=sondagem;
      pilha[topo]=b;
      pilha[topo].de=corte+1;
      pilha[++topo]=b;
      pilha[topo].ate=corte;
      for(int k=janela;k<4;k++) { janelas[k].subdivisoes++; janelas[k].blocos_pendentes++; }
      return true;
     }
   void MarcarFalha(int k,long de,long ate,string motivo,int erro,bool parcial,bool sincronizou)
     {
      janelas[k].lacunas++;
      janelas[k].falha_de=de; janelas[k].falha_ate=ate;
      janelas[k].motivo_falha=motivo;
      if(erro==ERR_HISTORY_NOT_FOUND) janelas[k].erro_ausencia=erro;
      else if(erro==ERR_HISTORY_TIMEOUT || !sincronizou) janelas[k].erro_sinc=erro==0 ? -1 : erro;
      else if(parcial || erro==ERR_HISTORY_SMALL_BUFFER) janelas[k].erro_parcial=erro==0 ? -1 : erro;
      else janelas[k].erro_outro=erro==0 ? -1 : erro;
     }
   void Encerrar(string falha="")
     {
      BlocoFluxo b=pilha[topo--];
      if(falha=="")
        {
         for(int k=janela;k<4;k++) { janelas[k].blocos_ok++; janelas[k].blocos_pendentes--; }
         if(b.profundidade==0 && 2*consulta.n<cfg.inicial)
            largura=MathMin(120000,largura*2);
        }
      else
         for(int k=janela;k<4;k++)
            MarcarFalha(k,b.de,b.ate,falha,consulta.erro,consulta.saturado,consulta.sincronizado);
      acumulando=false;
      if(topo>=0) return;
      if(b.ate<faixa_ate) Agendar(b.ate+1);
      else if(++janela<4) Agendar(InicioFaixa(janela));
      else ativo=false;
     }
   void InterromperAvaliacao(string motivo)
     {
      for(int k=janela;k<4;k++)
         MarcarFalha(k,k==janela ? pilha[topo].de : InicioFaixa(k),FimFaixa(k),motivo,0,true,true);
      ativo=false;
     }
   bool PrepararBloco(CFonteTicks &fonte,const PropriedadesFluxo &p,ulong agora)
     {
      BlocoFluxo b=pilha[topo];
      int capacidade=b.capacidade>0 ? b.capacidade : cfg.inicial;
      fonte.Consultar(p.nome,b.de,b.ate,capacidade,dados,consulta);
      consulta_nativa.Somar(consulta.nativo_us);
      chamadas++;
      pilha[topo].tentativas++;
      if(consulta.nativo_us>(ulong)cfg.orcamento_ms*1000) proxima=agora+consulta.nativo_us/1000+250;
      for(int k=janela;k<4;k++)
        {
         janelas[k].consultas++;
         janelas[k].retornos+=MathMax(0,consulta.total_nativo);
         if(consulta.erro==ERR_HISTORY_SMALL_BUFFER) janelas[k].erros4407++;
        }
      bool contradiz=false;
      if(consulta.Integra())
        {
         ulong antes=GetMicrosecondCount();
         contradiz=!ConfereProvisorios(b);
         reconciliacao.Somar(GetMicrosecondCount()-antes);
         if(!contradiz) { indice=0; acumulando=true; return true; }
        }
      for(int k=janela;k<4;k++)
        { janelas[k].provisorios+=consulta.n; janelas[k].tentativas++; }

      bool erro_parcial=consulta.erro!=0 || !consulta.sincronizado;
      if(erro_parcial && consulta.n>0 && consulta.ordenado)
        {
         if(!conciliador.Preparar(cfg.maximo+1,p.grade) || !GuardarEvidencia())
           { Encerrar("limite de memória para conferir respostas provisórias"); return false; }
        }
      // Um limite atingido demonstra densidade. Um 4407 com poucos registros
      // permite só uma divisão exploratória por ramo. Vazio, timeout e
      // contradição sem evidência de densidade repetem somente a mesma faixa.
      bool denso=consulta.ordenado && consulta.sincronizado && consulta.saturado &&
                 (consulta.erro==0 || consulta.erro==ERR_HISTORY_SMALL_BUFFER);
      bool sondar=consulta.ordenado && consulta.sincronizado && consulta.n>0 &&
                  consulta.erro==ERR_HISTORY_SMALL_BUFFER && !denso && !b.sondou_erro;
      if(denso || sondar)
        {
         long corte=b.de+(b.ate-b.de)/2;
         if(denso) corte=MathMax(b.de,dados[capacidade].time_msc-1);
         if(Dividir(corte,sondar)) return false;
         if(b.de==b.ate && denso)
           {
            if(capacidade<cfg.maximo && pilha[topo].tentativas<OF_HIST_TENTATIVAS)
              { pilha[topo].capacidade=cfg.maximo; return false; }
            if(consulta.erro==0)
              { Encerrar("limite de registros em um milissegundo"); return false; }
           }
         if(b.de<b.ate && b.profundidade>=OF_HIST_PROFUNDIDADE)
           { Encerrar("limite de profundidade da subdivisão"); return false; }
        }
      if(pilha[topo].tentativas<OF_HIST_TENTATIVAS) { proxima=MathMax(proxima,agora+250); return false; }

      string motivo=contradiz ? "registros provisórios ausentes ou economicamente incompatíveis" :
                    (!consulta.ordenado ? "ordem ou retorno incompatível com a faixa" :
                     (!consulta.sincronizado ? "sincronização pendente" : "erro "+IntegerToString(consulta.erro)));
      Encerrar(motivo+" após "+IntegerToString(pilha[topo].tentativas)+" consultas na mesma faixa"+
               (b.de==b.ate ? " de um milissegundo" : ""));
      return false;
     }
public:
   Historico janelas[4];
   ConsultaFluxo consulta;
   MedicaoFluxo consulta_nativa,reconciliacao,processamento;
   bool ativo,iniciado;
   int chamadas;
   long ancora;
   void Limpar()
     {
      ZeroMemory(janelas); ZeroMemory(consulta); ZeroMemory(consulta_nativa);
      ZeroMemory(reconciliacao); ZeroMemory(processamento);
      ativo=false; iniciado=false; acumulando=false; chamadas=0; proxima=0; ancora=0; inicio_ms=0;
      ArrayFree(dados); ArrayFree(evidencia);
     }
   void Iniciar(long fim_exclusivo,const ConfigFluxo &opcoes)
     {
      Limpar(); cfg=opcoes; ancora=fim_exclusivo; iniciado=true; janela=0;
      for(int k=0;k<4;k++) janelas[k].blocos_pendentes=k+1;
      if(InicioFaixa(3)<=0 || !cfg.Valida())
        {
         for(int k=0;k<4;k++) MarcarFalha(k,InicioFaixa(k),ancora-1,"intervalo ou configuração inválida",ERR_INVALID_PARAMETER,false,true);
         return;
        }
      largura=cfg.bloco_ms; ativo=true;
      Agendar(InicioFaixa(0));
     }
   void PassoCom(CFonteTicks &fonte,const PropriedadesFluxo &p,ulong agora,ulong prazo_us=0)
     {
      if(!ativo) return;
      if(inicio_ms==0) inicio_ms=agora;
      if(!acumulando && (chamadas>=OF_HIST_CHAMADAS || agora-inicio_ms>=(ulong)OF_HIST_DURACAO_MS))
        {
         InterromperAvaliacao(chamadas>=OF_HIST_CHAMADAS ? "limite de consultas da avaliação" : "limite de duração da avaliação");
         return;
        }
      if(agora<proxima && !acumulando) return;
      ulong inicio=GetMicrosecondCount();
      if(prazo_us==0) prazo_us=inicio+(ulong)cfg.orcamento_ms*1000;
      if(inicio>=prazo_us) return;
      if(!acumulando && !PrepararBloco(fonte,p,agora)) return;

      ulong antes=GetMicrosecondCount();
      while(indice<consulta.n)
        {
         if(indice%32==0 && GetMicrosecondCount()>=prazo_us) break;
         EventoFluxo e;
         Normalizar(dados[indice++],p,e);
         for(int k=janela;k<4;k++)
           {
            janelas[k].registros++;
            if(janelas[k].primeiro==0 || e.bruto.time_msc<janelas[k].primeiro) janelas[k].primeiro=e.bruto.time_msc;
            janelas[k].ultimo=MathMax(janelas[k].ultimo,e.bruto.time_msc);
            AcumularEvento(e,janelas[k].negocios);
           }
        }
      if(indice==consulta.n) Encerrar();
      processamento.Somar(GetMicrosecondCount()-antes);
     }
   long BytesBuffers() const
     { return (long)(ArraySize(dados)+ArraySize(evidencia))*sizeof(MqlTick)+conciliador.BytesBuffers(); }
   bool FaixaEmProcessamento(long &de,long &ate) const
     {
      if(!ativo) return false;
      de=pilha[topo].de; ate=pilha[topo].ate;
      return true;
     }
   void Passo(const PropriedadesFluxo &p,ulong agora,ulong prazo_us) { PassoCom(nativa,p,agora,prazo_us); }
  };

#endif
