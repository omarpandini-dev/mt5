#ifndef WDO_ORDER_FLOW_MQH
#define WDO_ORDER_FLOW_MQH

enum LadoNegocio { SemAgressor, Comprador, Vendedor, Ambiguo };
enum MetodoAgressao { Nativa, Estimada };
enum FonteNegociada { SemVolume, VolumeReal, VolumeInteiro };
enum EstadoFluxo { OFInicializando, OFSincronizando, OFEsperando, OFConsistente, OFParcial,
                   OFNaoConfirmado, OFRecuperando, OFDesatualizado, OFFechado, OFDesconectado, OFErro };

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
   bool Valida() const
     {
      return inicial>=1 && inicial<=maximo && maximo<=32768 && sobreposicao_ms>=1 &&
             sobreposicao_ms<=60000 && bloco_ms>=1 && bloco_ms<=120000 &&
             buffer>=1 && buffer<=200000 && orcamento_ms>=1 && orcamento_ms<=100 &&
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
   ulong observado_ms;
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
   bool Integra() const { return recebidos>=0 && erro==0 && sincronizado && !saturado && ordenado; }
  };
class CFonteTicks
  {
protected:
   int total_bruto;
   long primeiro_bruto,ultimo_bruto;
public:
   virtual int Copiar(string ativo,long de,long ate,int limite,MqlTick &saida[],int &erro,bool &sinc)
     {
      ResetLastError();
      int n=CopyTicks(ativo,saida,COPY_TICKS_TRADE,(ulong)de,(uint)limite);
      erro=GetLastError();
      sinc=SymbolIsSynchronized(ativo);
      return n;
     }
   void Consultar(string ativo,long de,long ate,int capacidade,MqlTick &saida[],ConsultaFluxo &r)
     {
      ZeroMemory(r);
      r.de=de; r.ate=ate; r.capacidade=capacidade;
      total_bruto=-2; primeiro_bruto=0; ultimo_bruto=0;
      r.recebidos=Copiar(ativo,de,ate,capacidade+1,saida,r.erro,r.sincronizado);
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

// CopyTicksRange não recebe count. O único destino fixo é a barreira de memória
// na chamada nativa. A página de trabalho e as filas dos consumidores são dinâmicas.
class CFonteIntervalo : public CFonteTicks
  {
private:
   MqlTick recepcao[32769];
public:
   virtual int Copiar(string ativo,long de,long ate,int limite,MqlTick &saida[],int &erro,bool &sinc)
     {
      ResetLastError();
      int n=CopyTicksRange(ativo,recepcao,COPY_TICKS_TRADE,(ulong)de,(ulong)ate);
      erro=GetLastError();
      sinc=SymbolIsSynchronized(ativo);
      total_bruto=n;
      if(n<=0) return n;
      primeiro_bruto=recepcao[0].time_msc; ultimo_bruto=recepcao[n-1].time_msc;
      int copiar=MathMin(n,limite);
      if(ArrayResize(saida,copiar)!=copiar || ArrayCopy(saida,recepcao,0,0,copiar)!=copiar)
        { erro=ERR_NOT_ENOUGH_MEMORY; return -1; }
      return copiar;
     }
  };

struct QualidadeFluxo
  {
   EstadoFluxo estado;
   long consultas,parciais,erros,erros4407,reconciliados,repetidos,divergencias,recuperacoes,interrupcoes;
   long segmento,lacuna_de,lacuna_ate;
   string motivo,ultima_lacuna;
   bool pendente,verificou;
   ulong ciclo_us,pico_us;
  };
struct LacunaFluxo { long segmento,de,ate; datetime detectada_local; string motivo; };
struct CursorFluxo
  {
   long de,ate,ultimo_msc;
   int retidos,no_ultimo;
  };
struct PosicaoConsumidor { long id,segmento; };
struct EntregaFluxo { bool perda,mudou_segmento; long segmento; };
struct FrequenciaFluxo { long segundo,quantidade; };

class COrderFlowEngine
  {
private:
   ConfigFluxo cfg;
   CFonteTicks nativa;
   MqlTick lote[],janela[],base[],provisorios[];
   int quantidade_provisoria;
   long de_provisorio;
   EventoFluxo anel[];
   LacunaFluxo lacunas[64];
   FrequenciaFluxo mercado[301],chegada[301],processamento[301];
   int base_n,capacidade,tentativas,publicar,fim_lote,inicio_novo;
   long numero_id,piso_id,alvo_fixo,fim_aceito;
   bool precisa_base,base_incerta,em_lote,retomando;
   ulong proxima,observado;
   datetime relogio_local;
   void FrequenciaSomar(FrequenciaFluxo &f[],long segundo)
     {
      int i=(int)(segundo%301);
      if(f[i].segundo>segundo) return;
      if(f[i].segundo!=segundo) { f[i].segundo=segundo; f[i].quantidade=0; }
      f[i].quantidade++;
     }
   void RegistrarLacuna(string motivo,long de,long ate)
     {
      qualidade.interrupcoes++; qualidade.segmento++;
      qualidade.lacuna_de=de; qualidade.lacuna_ate=ate; qualidade.ultima_lacuna=motivo;
      qualidade.verificou=false; qualidade.estado=OFNaoConfirmado;
      qualidade.pendente=true; qualidade.motivo=motivo;
      int i=(int)(qualidade.segmento%64);
      lacunas[i].segmento=qualidade.segmento;
      lacunas[i].de=de; lacunas[i].ate=ate; lacunas[i].motivo=motivo; lacunas[i].detectada_local=TimeLocal();
     }
   void Interromper(string motivo,long de,long ate)
     {
      RegistrarLacuna(motivo,de,ate);
      quantidade_provisoria=0;
      ZeroMemory(cursor);
      cursor.de=ate+1; cursor.ate=ate;
      alvo_fixo=0; tentativas=0; retomando=false; em_lote=false;
      capacidade=cfg.inicial;
     }
   void Falha(string motivo,bool divergente,long fim_afetado)
     {
      qualidade.motivo=motivo; qualidade.pendente=true; qualidade.verificou=false;
      qualidade.estado=OFRecuperando;
      if(divergente) qualidade.divergencias++;
      retomando=true; proxima=observado+250;
      if(++tentativas>=3)
        {
         long de=precisa_base ? inicio_solicitado : consulta.de;
         if(precisa_base) { precisa_base=false; base_n=0; }
         Interromper(motivo,de,MathMax(cursor.ate,fim_afetado));
        }
     }
   string Divergencia(int i)
     {
      if(i>=consulta.n) return "ausência de registros anteriormente observados";
      if(lote[i].time_msc!=janela[i].time_msc) return "divergência temporal no prefixo";
      // Uma permuta adjacente é demonstrável. Outras trocas não têm ID de bolsa para desambiguar.
      if(i+1<cursor.retidos && i+1<consulta.n && MesmoTick(lote[i],janela[i+1]) &&
         MesmoTick(lote[i+1],janela[i])) return "reordenação observada";
      return "conteúdo anterior alterado ou reordenado";
     }
   void Emitir(int i,ulong agora)
     {
      EventoFluxo e;
      Normalizar(lote[i],propriedades,e);
      e.segmento=qualidade.segmento;
      e.historico=lote[i].time_msc<transicao || (lote[i].time_msc==transicao && indice_base>=0 &&
                   i>=indice_base && i-indice_base<base_n);
      e.observado_ms=observado; e.observado_local=relogio_local;
      if(e.historico) AcumularEvento(e,historico);
      else AcumularEvento(e,amostra);
      if(!Candidato(e.bruto)) return;
      e.id=++numero_id;
      anel[(int)((e.id-1)%cfg.buffer)]=e;
      if(e.valido && !e.historico)
        {
         ultimo=e;
         FrequenciaSomar(mercado,e.bruto.time_msc/1000);
         FrequenciaSomar(chegada,(long)(observado/1000));
         FrequenciaSomar(processamento,(long)(agora/1000));
        }
     }
   int indice_base;
   void Finalizar()
     {
      cursor.ate=fim_aceito;
      long desde=MathMax(cursor.de,cursor.ate-cfg.sobreposicao_ms+1);
      int j=0;
      while(j<fim_lote && lote[j].time_msc<desde) j++;
      // Em alta densidade mantenha grupos inteiros e espaço para progresso na próxima página.
      int meio=fim_lote-cfg.maximo/2;
      if(meio>j && meio<fim_lote)
        {
         long grupo=lote[meio].time_msc;
         while(j<meio && lote[j].time_msc<grupo) j++;
         if(j>0) desde=MathMax(desde,lote[j-1].time_msc+1);
        }
      bool mesma_janela=(j==0 && inicio_novo==fim_lote && cursor.retidos==fim_lote);
      cursor.de=desde; cursor.retidos=fim_lote-j;
      if(cursor.retidos>0 && !mesma_janela) ArrayCopy(janela,lote,0,j,cursor.retidos);
      if(fim_lote>0)
        {
         cursor.ultimo_msc=lote[fim_lote-1].time_msc;
         int k=fim_lote-1;
         while(k>=0 && lote[k].time_msc==cursor.ultimo_msc) k--;
         cursor.no_ultimo=fim_lote-1-k;
        }
      if(retomando && (qualidade.verificou || inicio_novo<fim_lote)) qualidade.recuperacoes++;
      retomando=false; tentativas=0; alvo_fixo=0; em_lote=false; proxima=0;
      if(cursor.ate>transicao) ArrayFree(base);
     }
   void Rodar(CFonteTicks &fonte,long alvo,ulong agora,ulong inicio)
     {
      if(inicio_solicitado==0)
        {
         transicao=alvo;
         inicio_solicitado=MathMax(1,transicao-(long)cfg.minutos*60000);
         cursor.de=inicio_solicitado; cursor.ate=cursor.de-1;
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
         qualidade.consultas++;
         if(consulta.erro!=0 || consulta.recebidos<0) qualidade.erros++;
         if(consulta.erro==ERR_HISTORY_SMALL_BUFFER) qualidade.erros4407++;
         if(!consulta.Integra())
           { qualidade.parciais++; if(precisa_base) base_incerta=true; }
         if(!consulta.ordenado)
           { Falha("ordem ou retorno incompatível com o intervalo",true,alvo_fixo); return; }
         bool limite=consulta.saturado || consulta.erro==ERR_HISTORY_SMALL_BUFFER || consulta.erro==ERR_NOT_ENOUGH_MEMORY;
         if(consulta.ordenado && (consulta.erro!=0 || !consulta.sincronizado) && consulta.n>0 && quantidade_provisoria==0)
           {
            int reter=MathMin(consulta.n,cfg.maximo);
            if(ArrayCopy(provisorios,lote,0,0,reter)==reter)
              { quantidade_provisoria=reter; de_provisorio=de; }
            else { Falha("memória insuficiente para resposta provisória",false,alvo_fixo); return; }
           }
         if(limite && capacidade<cfg.maximo)
           {
            capacidade=MathMin(cfg.maximo,capacidade*2);
            qualidade.estado=OFParcial; qualidade.motivo="ampliando lote"; qualidade.pendente=true;
            return;
           }
         if(consulta.erro!=0 || consulta.recebidos<0 || !consulta.sincronizado)
           {
            if(limite && alvo_fixo>MathMax(cursor.ate,de))
              {
               alvo_fixo=MathMax(cursor.ate,de)+(alvo_fixo-MathMax(cursor.ate,de))/2;
               qualidade.estado=OFParcial; qualidade.pendente=true; qualidade.motivo="reduzindo intervalo"; return;
              }
            if(!consulta.sincronizado)
              {
               retomando=true; proxima=agora+250; qualidade.pendente=true;
               qualidade.estado=OFSincronizando; qualidade.motivo="aguardando sincronização da consulta"; return;
              }
            Falha("consulta incompleta, código "+IntegerToString(consulta.erro),false,alvo_fixo);
            if(tentativas>0 && (!consulta.sincronizado || consulta.erro==ERR_HISTORY_TIMEOUT)) qualidade.estado=OFSincronizando;
            return;
           }
         fim_aceito=alvo_fixo; fim_lote=consulta.n;
         if(consulta.saturado)
           {
            // Só o prefixo anterior ao timestamp da sentinela está integralmente delimitado.
            long corte=lote[capacidade].time_msc;
            if(corte==de) { Falha("limite de memória em um milissegundo",false,corte); return; }
            fim_aceito=corte-1;
            while(fim_lote>0 && lote[fim_lote-1].time_msc>=corte) fim_lote--;
           }
         if(quantidade_provisoria>0 && de>=de_provisorio)
           {
            int primeiro=0;
            while(primeiro<quantidade_provisoria && provisorios[primeiro].time_msc<de) primeiro++;
            int vistos=primeiro;
            while(vistos<quantidade_provisoria && provisorios[vistos].time_msc<=fim_aceito)
              {
               if(vistos-primeiro>=fim_lote || !MesmoTick(provisorios[vistos],lote[vistos-primeiro]))
                 { Falha("resposta provisória divergente",true,fim_aceito); return; }
               vistos++;
              }
            if(vistos==quantidade_provisoria) quantidade_provisoria=0;
           }
         if(precisa_base)
           {
            base_n=fim_lote;
            if(base_n>0 && ArrayCopy(base,lote,0,0,base_n)!=base_n)
              { qualidade.estado=OFErro; qualidade.motivo="memória da fronteira"; return; }
            if(base_incerta)
               RegistrarLacuna("fronteira inicial obtida após nova consulta",transicao,transicao);
            precisa_base=false; alvo_fixo=0;
            if(cfg.minutos==0)
              {
               cursor.retidos=base_n;
               if(base_n>0) ArrayCopy(janela,base,0,0,base_n);
               cursor.ate=transicao;
               if(base_n>0) {cursor.ultimo_msc=transicao; cursor.no_ultimo=base_n;}
              }
            return;
           }
         int conferir=0;
         while(conferir<cursor.retidos && janela[conferir].time_msc<=fim_aceito)
           {
            if(conferir>=fim_lote || !MesmoTick(janela[conferir],lote[conferir]))
              { Falha(Divergencia(conferir),true,cursor.ate); return; }
            conferir++;
           }
         if(consulta.saturado && fim_aceito<=cursor.ate && (conferir==fim_lote || conferir<cursor.retidos))
           {
            // O timestamp seguinte foi testemunhado. Retira só grupos integralmente conferidos.
            if(conferir!=fim_lote) { Falha("inserção retroativa",true,cursor.ate); return; }
            int sobra=cursor.retidos-conferir;
            for(int j=0;j<sobra;j++) janela[j]=janela[conferir+j];
            cursor.retidos=sobra; cursor.de=fim_aceito+1;
            qualidade.reconciliados+=conferir; qualidade.repetidos+=conferir;
            qualidade.pendente=true; qualidade.estado=OFParcial;
            return;
           }
         indice_base=-1;
         if(de<=transicao && fim_aceito>=transicao && ArraySize(base)>0)
           {
            indice_base=0;
            while(indice_base<fim_lote && lote[indice_base].time_msc<transicao) indice_base++;
            for(int j=0;j<base_n;j++)
               if(indice_base+j>=fim_lote || !MesmoTick(base[j],lote[indice_base+j]))
                 { Falha("fronteira de inicialização alterada",true,fim_aceito); return; }
           }
         qualidade.reconciliados+=conferir; qualidade.repetidos+=conferir;
         if(conferir>0) qualidade.verificou=true;
         publicar=conferir; inicio_novo=conferir; em_lote=true;
        }
      while(publicar<fim_lote)
        {
         if((publicar-inicio_novo)%32==0 && GetMicrosecondCount()-inicio>=(ulong)cfg.orcamento_ms*1000) return;
         Emitir(publicar++,agora);
        }
      Finalizar();
      qualidade.pendente=cursor.ate<alvo;
      qualidade.estado=qualidade.pendente ? OFParcial : (qualidade.verificou ? OFConsistente :
                        (amostra.validos>0 ? OFNaoConfirmado : OFEsperando));
      qualidade.motivo=qualidade.pendente ? "lotes pendentes" : "";
     }
public:
   COrderFlowEngine()
     {
      numero_id=0; piso_id=1;
      ZeroMemory(qualidade);
     }
   PropriedadesFluxo propriedades;
   Negocios amostra,historico;
   EventoFluxo ultimo;
   CursorFluxo cursor;
   QualidadeFluxo qualidade;
   ConsultaFluxo consulta;
   long inicio_solicitado,transicao;
   bool Configurar(const ConfigFluxo &c,const PropriedadesFluxo &p)
     {
      if(!c.Valida() || p.nome=="") return false;
      cfg=c; propriedades=p;
      if(ArrayResize(anel,c.buffer)!=c.buffer || ArrayResize(janela,c.maximo)!=c.maximo) return false;
      NovaAmostra(c.minutos);
      return true;
     }
   void NovaAmostra(int minutos=0)
     {
      cfg.minutos=minutos; piso_id=numero_id+1;
      long anterior=qualidade.segmento;
      ZeroMemory(qualidade); qualidade.segmento=anterior+1;
      ZeroMemory(lacunas); ZeroMemory(cursor); ZeroMemory(consulta); ZeroMemory(amostra); ZeroMemory(historico); ZeroMemory(ultimo);
      ZeroMemory(mercado); ZeroMemory(chegada); ZeroMemory(processamento);
      quantidade_provisoria=0;
      inicio_solicitado=0; transicao=0; proxima=0; alvo_fixo=0; tentativas=0;
      capacidade=cfg.inicial; em_lote=false; precisa_base=true; base_incerta=false; base_n=0; ArrayFree(base);
      retomando=false; qualidade.pendente=true;
     }
   void Ressincronizar(string motivo)
     {
      if(inicio_solicitado==0) return;
      if(em_lote)
        {
         // Reconstrói a borda só até a última ocorrência já entregue antes da pausa.
         if(publicar>inicio_novo)
           {
            fim_lote=publicar; fim_aceito=lote[publicar-1].time_msc; Finalizar();
           }
         em_lote=false; alvo_fixo=0;
        }
      retomando=true; qualidade.pendente=true; qualidade.verificou=false;
      qualidade.estado=OFRecuperando; qualidade.motivo=motivo; proxima=0;
     }
   void AtualizarCom(CFonteTicks &fonte,long alvo,bool online,bool sincronismo,bool fechado,ulong agora)
     {
      bool fechado_em_dia=fechado && !precisa_base && !em_lote && cursor.ate>=alvo;
      if(!online || !sincronismo || fechado_em_dia || alvo<=0 || !Positivo(propriedades.grade))
        {
         if(!online || !sincronismo) Ressincronizar("verificar intervalo após retomada");
         qualidade.estado=!online ? OFDesconectado : (!sincronismo ? OFSincronizando :
                          (fechado ? OFFechado : OFDesatualizado));
         return;
        }
      ulong inicio=GetMicrosecondCount();
      Rodar(fonte,alvo,agora,inicio);
      if(em_lote) { qualidade.pendente=true; qualidade.estado=OFParcial; qualidade.motivo="processamento pendente"; }
      if(fechado) qualidade.estado=OFFechado;
      qualidade.ciclo_us=GetMicrosecondCount()-inicio;
      qualidade.pico_us=MathMax(qualidade.pico_us,qualidade.ciclo_us);
     }
   void Atualizar(long alvo,bool online,bool sincronismo,bool fechado,ulong agora)
     { AtualizarCom(nativa,alvo,online,sincronismo,fechado,agora); }
   bool LacunaDoSegmento(long segmento,LacunaFluxo &resultado) const
     {
      if(segmento<=0) return false;
      int i=(int)(segmento%64);
      if(lacunas[i].segmento!=segmento) return false;
      resultado=lacunas[i]; return true;
     }
   // Referência para um gráfico recém-aberto (inclusive fora de sessão). Não entra na fila nem nos totais.
   bool UltimaReferencia(EventoFluxo &referencia)
     {
      MqlTick recentes[];
      int erro; bool sinc;
      int n=nativa.Copiar(propriedades.nome,0,0,256,recentes,erro,sinc);
      if(erro!=0 || !sinc) return false;
      for(int i=n-1;i>=0;i--)
        {
         Normalizar(recentes[i],propriedades,referencia);
         if(referencia.valido) { referencia.historico=true; return true; }
        }
      return false;
     }
   int Ocupacao() const { return (int)MathMin(cfg.buffer,numero_id-piso_id+1); }
   long BytesBuffers() const
     { return (long)ArraySize(anel)*sizeof(EventoFluxo)+(long)(ArraySize(janela)+ArraySize(lote)+ArraySize(base)+ArraySize(provisorios))*sizeof(MqlTick); }
   int Ler(PosicaoConsumidor &pos,int limite,EventoFluxo &saida[],EntregaFluxo &info)
     {
      ZeroMemory(info);
      long primeiro=numero_id-Ocupacao()+1;
      info.perda=pos.id+1<primeiro;
      long de=MathMax(primeiro,pos.id+1);
      int n=(int)MathMax(0,MathMin(limite,numero_id-de+1));
      if(ArrayResize(saida,n)!=n) return -1;
      for(int i=0;i<n;i++) saida[i]=anel[(int)((de+i-1)%cfg.buffer)];
      info.segmento=n>0 ? saida[0].segmento : qualidade.segmento;
      info.mudou_segmento=pos.segmento!=info.segmento;
      int usados=0;
      while(usados<n && saida[usados].segmento==info.segmento) usados++;
      if(usados<n) ArrayResize(saida,usados);
      if(usados>0) pos.id=saida[usados-1].id;
      pos.segmento=info.segmento;
      return usados;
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
   int blocos_ok,blocos_pendentes,subdivisoes,erros4407,tentativas,lacunas;
   string motivo_falha;
   Negocios negocios;
  };
struct BlocoFluxo { long de,ate; int janela,profundidade; };

class CHistoricoFluxo
  {
private:
   CFonteIntervalo nativa;
   ConfigFluxo cfg;
   BlocoFluxo pilha[64];
   int topo,limite,retries,indice;
   long largura;
   bool acumulando;
   MqlTick dados[],evidencia[];
   int n_evidencia;
   long fim_evidencia;
   ulong proxima;
   bool ConfereProvisorios(const BlocoFluxo &b)
     {
      // Uma resposta parcial pode ser uma subsequência. Exige ordem e multiplicidade.
      int pos=0;
      for(int i=0;i<n_evidencia;i++)
        {
         if(evidencia[i].time_msc<b.de) continue;
         if(evidencia[i].time_msc>b.ate) break;
         while(pos<consulta.n && !MesmoTick(evidencia[i],dados[pos])) pos++;
         if(pos==consulta.n) return false;
         pos++;
        }
      return true;
     }
   void Dividir(long corte,bool recuperacao=true)
     {
      BlocoFluxo original=pilha[topo];
      pilha[topo].de=corte+1;
      pilha[topo].profundidade++;
      topo++;
      pilha[topo]=original; pilha[topo].ate=corte; pilha[topo].profundidade++;
      for(int k=original.janela;k<4;k++) { if(recuperacao) janelas[k].subdivisoes++; janelas[k].blocos_pendentes++; }
      retries=0;
     }
   void Encerrar(bool ok)
     {
      BlocoFluxo b=pilha[topo--];
      for(int k=b.janela;k<4;k++)
        {
         if(ok) { janelas[k].blocos_ok++; janelas[k].blocos_pendentes--; }
         else
           {
            janelas[k].lacunas++;
            janelas[k].motivo_falha=consulta.saturado ? "saturação no limite de memória" :
                                  (!consulta.ordenado ? "ordem ou evidência anterior divergente" :
                                   (!consulta.sincronizado ? "sincronização pendente" : "erro de consulta "+IntegerToString(consulta.erro)));
            janelas[k].falha_de=b.de; janelas[k].falha_ate=b.ate;
            if(consulta.erro==ERR_HISTORY_NOT_FOUND) janelas[k].erro_ausencia=consulta.erro;
            else if(consulta.erro==ERR_HISTORY_TIMEOUT || !consulta.sincronizado)
               janelas[k].erro_sinc=consulta.erro==0 ? -1 : consulta.erro;
            else if(consulta.saturado || consulta.erro==ERR_HISTORY_SMALL_BUFFER)
               janelas[k].erro_parcial=consulta.erro==0 ? -1 : consulta.erro;
            else janelas[k].erro_outro=consulta.erro==0 ? -1 : consulta.erro;
           }
        }
      if(n_evidencia>0 && b.de<=fim_evidencia && b.ate>=fim_evidencia) n_evidencia=0;
      retries=0; limite=cfg.inicial; acumulando=false; ativo=topo>=0;
     }
public:
   Historico janelas[4];
   ConsultaFluxo consulta;
   bool ativo,iniciado;
   int chamadas;
   long ancora;
   void Limpar()
     {
      ZeroMemory(janelas); ZeroMemory(consulta); ativo=false; iniciado=false;
      acumulando=false; n_evidencia=0; chamadas=0; proxima=0; ancora=0;
     }
   void Iniciar(long fim_exclusivo,const ConfigFluxo &opcoes)
     {
      Limpar(); cfg=opcoes; ancora=fim_exclusivo;
      const int minutos[4]={1,5,15,60};
      topo=3;
      for(int k=0;k<4;k++)
        {
         pilha[3-k].de=ancora-minutos[k]*60000;
         pilha[3-k].ate=ancora-1-(k==0 ? 0 : minutos[k-1]*60000);
         pilha[3-k].janela=k; pilha[3-k].profundidade=0;
         janelas[k].blocos_pendentes=k+1;
        }
      retries=0; largura=cfg.bloco_ms; limite=cfg.inicial; ativo=true; iniciado=true;
     }
   void PassoCom(CFonteTicks &fonte,const PropriedadesFluxo &p,ulong agora,ulong prazo_us=0)
     {
      if(!ativo || agora<proxima) return;
      ulong inicio=GetMicrosecondCount();
      if(prazo_us==0) prazo_us=inicio+(ulong)cfg.orcamento_ms*1000;
      if(inicio>=prazo_us) return;
      BlocoFluxo b=pilha[topo];
      if(!acumulando)
        {
         if(b.ate-b.de+1>largura)
           {
            Dividir(b.de+largura-1,false); b=pilha[topo];
            // O restante agendado é adjacente e mantém a profundidade de recuperação original.
            pilha[topo-1].profundidade--; pilha[topo].profundidade--;
           }
         fonte.Consultar(p.nome,b.de,b.ate,limite,dados,consulta);
         chamadas++;
         for(int k=b.janela;k<4;k++)
           {
            janelas[k].retornos+=MathMax(0,consulta.total_nativo);
            if(consulta.erro==ERR_HISTORY_SMALL_BUFFER) janelas[k].erros4407++;
           }
         if(consulta.Integra() && !ConfereProvisorios(b)) consulta.ordenado=false;
         if(!consulta.Integra())
           {
            if(n_evidencia==0 && consulta.n>0 && consulta.ordenado && (consulta.erro!=0 || !consulta.sincronizado))
              {
               int guardar=MathMin(consulta.n,cfg.maximo);
               if(ArrayCopy(evidencia,dados,0,0,guardar)==guardar)
                 { n_evidencia=guardar; fim_evidencia=b.ate; }
               else consulta.erro=ERR_NOT_ENOUGH_MEMORY;
              }
            for(int k=b.janela;k<4;k++)
              { janelas[k].provisorios+=consulta.n; janelas[k].tentativas++; }
            bool cheio=consulta.saturado || consulta.erro==ERR_HISTORY_SMALL_BUFFER || consulta.erro==ERR_NOT_ENOUGH_MEMORY;
            bool timeout=consulta.erro==ERR_HISTORY_TIMEOUT;
            if(chamadas<4096 && topo<62 && b.ate>b.de && (cheio || (timeout && retries>0 && b.profundidade<3)))
              {
               largura=MathMax(1,(b.ate-b.de+1)/2);
               Dividir(b.de+largura-1); return;
              }
            if(cheio && b.ate==b.de && limite<cfg.maximo)
              { limite=MathMin(cfg.maximo,2*limite); return; }
            if(++retries<3 && chamadas<4096) { proxima=agora+250; return; }
            Encerrar(false);
            if(chamadas>=4096) ativo=false;
            largura=cfg.bloco_ms;
            return;
           }
         indice=0; acumulando=true;
        }
      while(indice<consulta.n)
        {
         if(indice%32==0 && GetMicrosecondCount()>=prazo_us) return;
         EventoFluxo e;
         Normalizar(dados[indice++],p,e);
         for(int k=b.janela;k<4;k++)
           {
            janelas[k].registros++;
            if(janelas[k].primeiro==0 || e.bruto.time_msc<janelas[k].primeiro) janelas[k].primeiro=e.bruto.time_msc;
            janelas[k].ultimo=MathMax(janelas[k].ultimo,e.bruto.time_msc);
            AcumularEvento(e,janelas[k].negocios);
           }
        }
      Encerrar(true);
      if(consulta.n<limite/2) largura=MathMin(120000,largura*2);
      if(chamadas>=4096) ativo=false;
     }
   long BytesBuffers() const
     { return (long)(32769+ArraySize(dados)+ArraySize(evidencia))*sizeof(MqlTick); }
   void Passo(const PropriedadesFluxo &p,ulong agora,ulong prazo_us) { PassoCom(nativa,p,agora,prazo_us); }
  };

#endif

