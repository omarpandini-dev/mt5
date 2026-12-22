#ifndef WDO_ABSORPTION_ENGINE_MQH
#define WDO_ABSORPTION_ENGINE_MQH

#include "FlowAggregation.mqh"
#include "DeltaCVD.mqh"

#define AB_CAPTURA 50000
#define AB_LOTE 512
#define AB_REFERENCIAS 60
#define AB_MAX_AMPLITUDE 128
#define AB_JANELAS_ATIVAS 6

// Contexto da instância. Os consumidores sem painel usam "N/D".
string abs_painel_diag="N/D";
void FalhaIndiceAbs(string modulo,string funcao,string estrutura,int indice,int qtd,int capacidade,
                    long geracao=0,long segmento=0,int horizonte=-1,long id=0)
  {
   // Limita apenas a repetição da mesma falha. Mantém o primeiro registro de cada tipo.
   static string chaves[16];
   static ulong tempos[16];
   static int suprimidos[16],proximo=0;
   string chave=modulo+funcao+estrutura+IntegerToString(geracao)+"/"+IntegerToString(segmento);
   ulong agora=GetTickCount64();
   int k=0;
   while(k<16 && chaves[k]!=chave) k++;
   if(k==16)
     {
      k=proximo; proximo=(proximo+1)%16;
      chaves[k]=chave; suprimidos[k]=0;
     }
   else if(agora-tempos[k]<5000) { suprimidos[k]++; return; }
   PrintFormat("ABS 1.09.2 | %s %s | %s índice=%d qtd=%d capacidade=%d geração=%I64d segmento=%I64d horizonte=%d ID=%I64d painel=%s repetidas=%d",
               modulo,funcao,estrutura,indice,qtd,capacidade,geracao,segmento,horizonte,id,abs_painel_diag,suprimidos[k]);
   tempos[k]=agora; suprimidos[k]=0;
  }

enum JanelaAbsorcao { Abs3s=3, Abs5s=5, Abs10s=10, Abs15s=15, Abs30s=30, Abs60s=60 };
const int AbsJanelas[AB_JANELAS_ATIVAS]={3,5,10,15,30,60};

enum EstadoAbsorcao
  {
   AbsInativo, AbsCandidato, AbsEmObservacao, AbsRespostaContraria, AbsContinuacao,
   AbsRespostaIndeterminada, AbsSemDesfecho, AbsInvalidado, AbsEncerrado
  };
enum QualidadeAbsorcao { AbsQualidadeND, AbsObservada, AbsInterrompida, AbsTardia, AbsEvidenciaND };
enum MotivoAbsorcao
  {
   AbJanela, AbSessao, AbLacuna, AbPerda, AbClassificacao, AbReferencia, AbRelativo, AbVolume,
   AbDominancia, AbNegocios, AbConcentracao, AbAmplitude, AbProgresso, AbPersistencia, AbTemporal,
   AbQualidade, AbAtivo, AbRearme, AbCorte, AbSaturacao, AB_MOTIVOS
  };
enum EncerramentoAbsorcao
  {
   AbNenhum, AbMudancaSegmento, AbMudancaSessao, AbFluxo, AbBuffer, AbInclusao,
   AbSaltoEvidencias, AbReset, AbConfiguracao, AbRegistroInvalido
  };

string NomeEstadoAbs(EstadoAbsorcao estado)
  {
   switch(estado)
     {
      case AbsCandidato: return "Candidato";
      case AbsEmObservacao: return "Em observação";
      case AbsRespostaContraria: return "Resposta contrária observada";
      case AbsContinuacao: return "Continuação da agressão";
      case AbsRespostaIndeterminada: return "Resposta indeterminada";
      case AbsSemDesfecho: return "Sem desfecho no prazo";
      case AbsInvalidado: return "Invalidado por qualidade";
      case AbsEncerrado: return "Observação encerrada";
      default: return "Sem candidato";
     }
  }
string NomeQualidadeAbs(QualidadeAbsorcao qualidade)
  {
   const string nomes[]={"N/D","Observada","Interrompida","Evidência tardia","Evidência indisponível"};
   return (int)qualidade>=0 && (int)qualidade<ArraySize(nomes) ? nomes[(int)qualidade] : "N/D";
  }
string NomeMotivoAbs(int i)
  {
   const string nomes[AB_MOTIVOS]={"Janela","Sessão","Lacuna","Perda no consumidor","Classificação",
     "Referência","Volume relativo","Volume agressor","Dominância","Negócios","Concentração","Amplitude",
     "Progresso","Persistência","Ordem temporal","Qualidade da amostra","Episódio ativo","Rearme",
     "Fronteira de configuração/RESET","Retenção saturada"};
   return i>=0 && i<AB_MOTIVOS ? nomes[i] : "N/D";
  }
string NomeEncerramentoAbs(EncerramentoAbsorcao motivo)
  {
   const string nomes[]={"", "Segmento", "Sessão", "Fluxo interrompido", "Buffer", "Inclusão tardia",
                         "Salto de evidências", "RESET", "Configuração", "Registro inválido"};
   return (int)motivo>=0 && (int)motivo<ArraySize(nomes) ? nomes[(int)motivo] : "N/D";
  }
string LadoAbs(LadoNegocio lado)
  { return lado==Comprador ? "BUY" : (lado==Vendedor ? "SELL" : "N/D"); }
string TipoAbs(LadoNegocio passivo)
  { return passivo==Comprador ? "Potencial absorção compradora" : "Potencial absorção vendedora"; }

struct SAbsConfig
  {
   int janela,negocios,timestamps,amplitude,progresso,niveis,amostras,observacao,contrario,rompimento,eventos;
   double relativo,dominancia,concentracao,volume,classificacao;
   void Padrao()
     {
      janela=10; relativo=3; dominancia=70; concentracao=60; volume=100;
      negocios=10; timestamps=3; amplitude=2; progresso=1; niveis=1; classificacao=95;
      amostras=20; observacao=5; contrario=2; rompimento=2; eventos=500;
     }
   int IndiceJanela() const
     {
      for(int i=0;i<AB_JANELAS_ATIVAS;i++) if(AbsJanelas[i]==janela) return i+1;
      return -1;
     }
   bool Valida() const
     {
      return IndiceJanela()>0 && Positivo(relativo) && MathIsValidNumber(dominancia) && dominancia>50 && dominancia<=100 &&
             Positivo(concentracao) && concentracao<=100 && Positivo(volume) && negocios>=1 && negocios<=AB_CAPTURA &&
             timestamps>=2 && timestamps<=AB_CAPTURA && amplitude>=0 && amplitude<=AB_MAX_AMPLITUDE &&
             progresso>=0 && progresso<=AB_MAX_AMPLITUDE && niveis>=1 && niveis<=3 &&
             Positivo(classificacao) && classificacao<=100 && amostras>=20 && amostras<=AB_REFERENCIAS &&
             observacao>=1 && observacao<=60 && contrario>=1 && contrario<=10000 &&
             rompimento>=1 && rompimento<=10000 && eventos>=1 && eventos<=500;
     }
  };

struct SAbsMetricas
  {
   SWindowFlow janela;
   SVolumeBaseline referencia;
   SVolumeRelativo relativo,rel_buy,rel_sell,rel_freq;
   SIntervaloFluxo sessao;
   LadoNegocio agressor,passivo;
   long id_primeiro,id_ultimo,principal,inferior,superior,pico_buy,pico_sell;
   long amplitude,progresso_min,progresso_max,liquido,exc_favoravel_min,exc_favoravel_max,exc_contraria;
   int timestamps,negocios_regiao,negocios_lado_regiao,timestamps_regiao,timestamps_principal;
   long primeira_agressao,ultima_agressao;
   double volume_agressor,volume_regiao;
   SFlowTotals faixa,nivel;
   SRazaoFluxo dominancia,concentracao,maior_pct,maior_regiao_pct,por_tick,por_progresso;
   bool tem_faixa,tem_amplitude,tem_temporal,tem_liquido,tem_progresso,tem_exc_contraria,tem_persistencia,bloco;
   ulong bloqueios,checados,adiados,sem_dado;
  };
struct SAbsDados
  {
   long ciclos,avaliacoes,elegiveis,bloqueadas,negocios,validos,perdidos,id,pendentes,segmento;
   long limite_aux,ultimo_negocio,primeiro_negocio,saturacoes,removidos,transicoes;
   long candidatos_buy,candidatos_sell,respostas,continuacoes,indeterminadas,sem_desfecho,invalidados,encerrados;
   long tardias,evidencias_indisponiveis,evidencias_pre,evidencia_id,perda_evidencia_de,perda_evidencia_ate;
   long tardias_sem_evento,perdas_sem_faixa,fronteira,corte,geracao;
   long geracoes_descartadas,contextos_descartados,revisados,relacionados;
   long bloqueios[AB_MOTIVOS];
   int retidos,ativos,acompanhamentos;
   bool aguarda_corte;
  };
struct SAbsPerformance { MedicaoFluxo ciclo,leitura,agregacao,avaliacao,eventos,evidencias,estatisticas,episodios; };
struct SAbsRegistro { long msc,id,indice,grupo; LadoNegocio lado; bool valido; };
struct SAbsGrupo
  {
   long msc,minimo,maximo,id_de,id_ate,ciclo;
   ulong recebido_ms;
   int negocios;
   double compra,venda;
   bool invalido,valido;
  };
enum MarcaOcorrenciaAbs { AbAgressaoRegiao=1, AbHoraRegiao=2, AbHoraPrincipal=4 };
struct SAbsOcorrencia { long pos; int marcas; };

// A grade reutilizada do CVD fornece o intervalo negociável. Uma pausa separa amostras.
class CCalendarioAbs : public CCalendarioAgregacao
  {
public:
   CSessoesCvd operacional;
   virtual bool Sessao(const PropriedadesFluxo &p,long ms,SIntervaloFluxo &r)
     {
      SSessaoCvd s;
      if(!operacional.Negociacao(ms,s)) return false;
      r.inicio=s.de; r.fim=s.ate;
      return true;
     }
  };

ulong MascaraAbs(int motivo) { return (ulong)1<<motivo; }
void CriterioAbs(SAbsMetricas &m,int motivo,bool passou)
  {
   m.checados|=MascaraAbs(motivo);
   if(!passou) m.bloqueios|=MascaraAbs(motivo);
  }
double VolumeLadoAbs(const SFlowTotals &t,LadoNegocio lado)
  { return lado==Comprador ? t.compra : (lado==Vendedor ? t.venda : 0); }
bool SobrepoeAbs(long a,long b,long c,long d) { return a<=d && c<=b && a<=b && c<=d; }

void MetricasTotaisAbs(SAbsMetricas &m)
  {
   SFlowTotals t=m.janela.totais;
   m.maior_pct=RazaoFluxo(t.maior,t.Total(),100);
   m.tem_amplitude=t.negocios>0;
   if(!m.tem_amplitude) return;
   m.amplitude=m.janela.AmplitudeTicks();
   if(t.Delta()==0) return;
   m.agressor=t.Delta()>0 ? Comprador : Vendedor;
   m.passivo=m.agressor==Comprador ? Vendedor : Comprador;
   m.volume_agressor=VolumeLadoAbs(t,m.agressor);
   m.dominancia=RazaoFluxo(m.volume_agressor,t.Classificado(),100);
   m.por_tick=RazaoFluxo(m.volume_agressor,MathMax(1,m.amplitude));
  }

// Os extremos do primeiro grupo delimitam as excursões sem presumir a ordem dos negócios.
void MetricasGruposAbs(SAbsMetricas &m,const SAbsGrupo &primeiro,const SAbsGrupo &ultimo)
  {
   m.tem_liquido=primeiro.minimo==primeiro.maximo && ultimo.minimo==ultimo.maximo;
   if(m.tem_liquido) m.liquido=ultimo.minimo-primeiro.minimo;
   if(m.agressor==SemAgressor) return;
   SFlowTotals t=m.janela.totais;
   bool buy=m.agressor==Comprador;
   m.progresso_min=buy ? MathMax(0,ultimo.minimo-primeiro.maximo) : MathMax(0,primeiro.minimo-ultimo.maximo);
   m.progresso_max=buy ? MathMax(0,ultimo.maximo-primeiro.minimo) : MathMax(0,primeiro.maximo-ultimo.minimo);
   m.tem_progresso=m.progresso_min==m.progresso_max;
   m.exc_favoravel_min=buy ? MathMax(0,t.maximo-primeiro.maximo) : MathMax(0,primeiro.minimo-t.minimo);
   m.exc_favoravel_max=buy ? MathMax(0,t.maximo-primeiro.minimo) : MathMax(0,primeiro.maximo-t.minimo);
   m.tem_exc_contraria=primeiro.minimo==primeiro.maximo;
   if(m.tem_exc_contraria) m.exc_contraria=buy ? primeiro.minimo-t.minimo : t.maximo-primeiro.maximo;
   if(m.tem_progresso) m.por_progresso=RazaoFluxo(m.volume_agressor,MathMax(1,m.progresso_max));
  }

#include "AbsorptionAudit.mqh"

struct SAbsEvento
  {
   long id,geracao;
   string simbolo;
   SAbsMetricas origem;
   SAbsConfig configuracao;
   SAbsHorizonte horizontes[AB_SERIES_OBSERVACAO];
   SAbsSobreposicao relacao;
   long coorte,episodio_id,acompanhado_ate,lote_deteccao,rearme_msc;
   ulong filtros_rearme,visual_ms,ultimo_recebido_ms;
   AbRearmeMotivo rearme;
   QualidadeAbsorcao qualidade_formacao;
   int primario;
   EstadoAbsorcao estado,resposta;
   QualidadeAbsorcao qualidade;
   EncerramentoAbsorcao motivo;
   bool episodio,finalizado,tardia,evidencia_nd,teve_revisao;
   long estabilizada,disponivel,observado_ate,prazo,desfecho_msc,qualidade_msc;
   datetime deteccao_local,desfecho_local,qualidade_local,visual_local;
   ulong deteccao_ms,desfecho_ms,qualidade_ms;
  };
struct SAbsBarra
  {
   int qtd,ultimo_slot;
   long ultimo_id;
   bool buy,sell;
  };
void ContarAbsBarra(SAbsBarra &b,int slot,const SAbsEvento &e)
  {
   b.qtd++;
   if(e.origem.passivo==Comprador) b.buy=true; else b.sell=true;
   if(e.id>b.ultimo_id) { b.ultimo_id=e.id; b.ultimo_slot=slot; }
  }
void ValoresAbsBarra(const SAbsBarra &b,const SAbsEvento &e,bool cobertura,double &valores[])
  {
   if(ArraySize(valores)<15 || b.qtd<=0 || e.id<=0 || b.ultimo_id!=e.id)
     {
      ArrayInitialize(valores,EMPTY_VALUE);
      FalhaIndiceAbs("Motor",__FUNCTION__,"valores/barra",14,b.qtd,ArraySize(valores),e.geracao,e.origem.janela.qualidade.segmento,e.primario,e.id);
      return;
     }
   SAbsMetricas m=e.origem;
   double zero=cobertura ? 0 : EMPTY_VALUE;
   valores[0]=b.buy ? 1 : zero;
   valores[1]=b.sell ? 1 : zero;
   valores[2]=PrecoDoIndice(m.principal,m.janela.grade);
   valores[3]=m.volume_agressor;
   valores[4]=m.janela.totais.Delta(); valores[5]=m.janela.totais.DeltaPct().valor;
   valores[6]=m.relativo.valor; valores[7]=m.concentracao.valor;
   valores[8]=(double)m.amplitude; valores[9]=e.estado; valores[10]=e.qualidade;
   valores[11]=b.qtd; valores[12]=(double)e.id; valores[13]=(double)e.disponivel;
   valores[14]=cobertura ? 1 : EMPTY_VALUE;
  }

class CAbsorptionEngine
  {
private:
   SAbsConfig cfg;
   PropriedadesFluxo propriedades;
   CFlowAggregation agregacao;
   CCalendarioAbs calendario;
   PosicaoConsumidor cursor;
   EventoFluxo lote[];
   SAbsRegistro registros[];
   SAbsGrupo grupos[];
   SAbsEvento eventos[];
   int acompanhando[500],episodios[500],quant_acomp,quant_episodios;
   SAbsEstatistica geral,por_janela[AB_JANELAS_ATIVAS];
   SAbsGeracao geracoes[AB_GERACOES];
   SAbsContexto contextos[AB_CONTEXTOS];
   long contexto_atual,revisao_horizontes,revisao_trajetos;
   SAbsOcorrencia correspondencias[];
   long registro_de,registro_fim,grupo_fim,descartado_ate,protegido_ate,protegido_segmento;
   long janela_avaliada,segmento_avaliado,proximo_evento,revisao,ultimo_publicado;
   long reg_proximo,reg_de,reg_fim,reg_inferior,reg_superior,reg_principal;
   long reg_primeira,reg_ultima,reg_hora,principal_hora;
   int reg_negocios,reg_timestamps,principal_timestamps;
   bool configurado,reg_cache,confirmacao_anterior,alteracao_qualidade,reancorar_agregacao;
   EstadoAgregacao temporal_anterior;
   LadoNegocio reg_lado;
   SAbsDados dados;
   SAbsMetricas atual;
   SAbsPerformance desempenho;

   void LimparAux()
     {
      registro_de=0; registro_fim=0; grupo_fim=0; descartado_ate=0; reg_cache=false;
     }
   long Depois(long msc) const
     {
      long a=registro_de,b=registro_fim;
      while(a<b)
        {
         long meio=a+(b-a)/2;
         if(registros[(int)(meio%AB_CAPTURA)].msc<=msc) a=meio+1;
         else b=meio;
        }
      return a;
     }
   void Auxiliar(const EventoFluxo &e)
     {
      long ms=e.bruto.time_msc;
      SAbsRegistro r={};
      r.id=e.id; r.msc=ms; r.lado=e.lado; r.indice=e.indice;
      r.valido=e.valido && Positivo(e.volume) && e.indice>0;
      if(registro_fim==registro_de || ms!=registros[(int)((registro_fim-1)%AB_CAPTURA)].msc)
        {
         int novo=(int)(grupo_fim%AB_CAPTURA);
         ZeroMemory(grupos[novo]);
         grupos[novo].msc=ms;
         grupos[novo].id_de=e.id;
         grupo_fim++;
        }
      r.grupo=grupo_fim-1;
      int g=(int)(r.grupo%AB_CAPTURA);
      grupos[g].id_ate=e.id; grupos[g].ciclo=dados.ciclos;
      grupos[g].recebido_ms=MathMax(grupos[g].recebido_ms,e.observado_ms);
      if(r.valido)
        {
         grupos[g].minimo=grupos[g].valido ? MathMin(grupos[g].minimo,r.indice) : r.indice;
         grupos[g].maximo=grupos[g].valido ? MathMax(grupos[g].maximo,r.indice) : r.indice;
         grupos[g].valido=true;
         grupos[g].negocios++;
         if(r.lado==Comprador) grupos[g].compra+=e.volume;
         if(r.lado==Vendedor) grupos[g].venda+=e.volume;
        }
      else grupos[g].invalido=true;
      if(registro_fim-registro_de==AB_CAPTURA)
        {
         descartado_ate=registros[(int)(registro_de%AB_CAPTURA)].msc;
         dados.limite_aux++;
         registro_de++;
        }
      registros[(int)(registro_fim%AB_CAPTURA)]=r;
      registro_fim++;
     }
   void Persistencia(SAbsMetricas &m,long a,long b)
     {
      if(!reg_cache || reg_inferior!=m.inferior || reg_superior!=m.superior ||
         reg_principal!=m.principal || reg_lado!=m.agressor || b<reg_proximo)
        {
         reg_de=0; reg_fim=0; reg_proximo=a;
         reg_negocios=0; reg_timestamps=0; principal_timestamps=0; reg_primeira=0;
         reg_hora=0; principal_hora=0; reg_ultima=0;
         reg_inferior=m.inferior; reg_superior=m.superior; reg_principal=m.principal;
         reg_lado=m.agressor; reg_cache=true;
        }
      while(reg_de<reg_fim && correspondencias[(int)(reg_de%AB_CAPTURA)].pos<a)
        {
         int marcas=correspondencias[(int)(reg_de%AB_CAPTURA)].marcas;
         if((marcas&AbAgressaoRegiao)!=0) reg_negocios--;
         if((marcas&AbHoraRegiao)!=0) reg_timestamps--;
         if((marcas&AbHoraPrincipal)!=0) principal_timestamps--;
         reg_de++;
        }
      for(long i=MathMax(a,reg_proximo);i<b;i++)
        {
         SAbsRegistro r=registros[(int)(i%AB_CAPTURA)];
         if(!r.valido) continue;
         int marcas=0;
         if(r.lado==reg_lado && r.indice>=reg_inferior && r.indice<=reg_superior)
           {
            marcas|=AbAgressaoRegiao;
            reg_negocios++;
            reg_ultima=r.msc;
            if(r.msc!=reg_hora) { marcas|=AbHoraRegiao; reg_timestamps++; reg_hora=r.msc; }
           }
         if(r.indice==reg_principal && r.msc!=principal_hora)
           {
            marcas|=AbHoraPrincipal;
            principal_timestamps++;
            principal_hora=r.msc;
           }
         if(marcas==0) continue;
         int k=(int)(reg_fim%AB_CAPTURA);
         correspondencias[k].pos=i;
         correspondencias[k].marcas=marcas;
         reg_fim++;
        }
      reg_proximo=b;
      m.tem_persistencia=true;
      m.negocios_regiao=m.faixa.negocios;
      m.negocios_lado_regiao=reg_negocios;
      m.timestamps_regiao=reg_timestamps;
      m.timestamps_principal=principal_timestamps;
      m.maior_regiao_pct=RazaoFluxo(m.agressor==Comprador ? m.faixa.maior_compra : m.faixa.maior_venda,m.volume_regiao,100);
      m.bloco=m.maior_regiao_pct.disponivel && m.maior_regiao_pct.valor>50;
      if(reg_negocios==0) return;
      for(long i=MathMax(reg_de,reg_primeira);i<reg_fim;i++)
        {
         SAbsOcorrencia x=correspondencias[(int)(i%AB_CAPTURA)];
         if((x.marcas&AbAgressaoRegiao)==0) continue;
         reg_primeira=i;
         m.primeira_agressao=registros[(int)(x.pos%AB_CAPTURA)].msc;
         break;
        }
      m.ultima_agressao=reg_ultima;
     }

   void Concentracao(SAbsMetricas &m,int j)
     {
      long inicio=m.janela.totais.minimo,fim=m.janela.totais.maximo;
      SFlowTotals niveis[AB_MAX_AMPLITUDE+1];
      if(inicio<=0 || fim<inicio || fim-inicio>=ArraySize(niveis) || fim==LONG_MAX)
        {
         FalhaIndiceAbs("Motor",__FUNCTION__,"níveis",(int)(fim-inicio),m.janela.totais.negocios,ArraySize(niveis),dados.geracao,dados.segmento);
         return;
        }
      ZeroMemory(niveis);
      double pico_buy=0,pico_sell=0,melhor=0;
      for(long p=inicio;p<=fim;p++)
        {
         SPriceLevelFlow nivel;
         if(!agregacao.ConsultarNivel(j,p,nivel)) continue;
         niveis[(int)(p-inicio)]=nivel.totais;
         if(nivel.totais.compra>pico_buy) { pico_buy=nivel.totais.compra; m.pico_buy=p; }
         if(nivel.totais.venda>pico_sell) { pico_sell=nivel.totais.venda; m.pico_sell=p; }
        }
      for(long p=inicio;p<=fim;p++)
        {
         SFlowTotals faixa={};
         double principal=0;
         long preco=0;
         for(long q=p;q<=fim && q-p<cfg.niveis;q++)
           {
            int k=(int)(q-inicio);
            if(niveis[k].negocios==0) break;
            faixa.Adicionar(niveis[k]);
            double vol=VolumeLadoAbs(niveis[k],m.agressor);
            if(vol>principal) { principal=vol; preco=q; }
            double total=VolumeLadoAbs(faixa,m.agressor);
            long largura=q-p,anterior=m.superior-m.inferior;
            if(total>melhor || (total==melhor && total>0 &&
               (largura<anterior || (largura==anterior && p<m.inferior))))
              {
               melhor=total; m.inferior=p; m.superior=q; m.principal=preco; m.faixa=faixa;
              }
           }
        }
      if(melhor<=0) return;
      m.tem_faixa=true;
      m.nivel=niveis[(int)(m.principal-inicio)];
      m.volume_regiao=melhor;
      m.concentracao=RazaoFluxo(melhor,m.volume_agressor,100);
     }

   int IndiceEstatistica() const { return cfg.IndiceJanela()-1; }

   void AbrirGeracao(EncerramentoAbsorcao motivo,long msc,datetime local)
     {
      int i=(int)(dados.geracao%AB_GERACOES);
      if(geracoes[i].id>0) dados.geracoes_descartadas++;
      ZeroMemory(geracoes[i]);
      geracoes[i].id=dados.geracao; geracoes[i].motivo=motivo;
      geracoes[i].inicio=msc; geracoes[i].inicio_local=local;
      geracoes[i].parametros=cfg;
     }
   long ContextoEstatistico(const SAbsMetricas &m)
     {
      long sessao=m.sessao.inicio;
      long segmento=m.janela.qualidade.segmento;
      int i=(int)(contexto_atual%AB_CONTEXTOS);
      if(contextos[i].id==0 || contextos[i].geracao!=dados.geracao ||
         contextos[i].sessao!=sessao || contextos[i].segmento!=segmento)
        {
         i=(int)(++contexto_atual%AB_CONTEXTOS);
         if(contextos[i].id>0) dados.contextos_descartados++;
         ZeroMemory(contextos[i]);
         contextos[i].id=contexto_atual; contextos[i].geracao=dados.geracao;
         contextos[i].sessao=sessao; contextos[i].segmento=segmento; contextos[i].janela=cfg.janela;
        }
      return contexto_atual;
     }
   void RegistrarAvaliacao(long coorte,ulong motivos,bool elegivel)
     {
      ulong antes=GetMicrosecondCount();
      geral.Avaliar(elegivel,motivos);
      por_janela[IndiceEstatistica()].Avaliar(elegivel,motivos);
      geracoes[(int)(dados.geracao%AB_GERACOES)].estatistica.Avaliar(elegivel,motivos);
      contextos[(int)(coorte%AB_CONTEXTOS)].estatistica.Avaliar(elegivel,motivos);
      desempenho.estatisticas.Somar(GetMicrosecondCount()-antes);
     }
   void RegistrarCandidato(const SAbsEvento &e)
     {
      ulong antes=GetMicrosecondCount();
      bool buy=e.origem.passivo==Comprador,rel=e.relacao.anterior>0;
      geral.Candidato(buy,rel); por_janela[e.configuracao.IndiceJanela()-1].Candidato(buy,rel);
      geracoes[(int)(e.geracao%AB_GERACOES)].estatistica.Candidato(buy,rel);
      contextos[(int)(e.coorte%AB_CONTEXTOS)].estatistica.Candidato(buy,rel);
      desempenho.estatisticas.Somar(GetMicrosecondCount()-antes);
     }
   void AlterarContagem(const SAbsEvento &e,int h,EstadoAbsorcao de,EstadoAbsorcao para)
     {
      if(h>=AB_HORIZONTES || de==para) return;
      ulong antes=GetMicrosecondCount();
      geral.Mover(h,de,para); por_janela[e.configuracao.IndiceJanela()-1].Mover(h,de,para);
      int i=(int)(e.geracao%AB_GERACOES),j=(int)(e.coorte%AB_CONTEXTOS);
      if(geracoes[i].id==e.geracao) geracoes[i].estatistica.Mover(h,de,para);
      if(contextos[j].id==e.coorte) contextos[j].estatistica.Mover(h,de,para);
      desempenho.estatisticas.Somar(GetMicrosecondCount()-antes);
     }
   int QuantHorizontes(const SAbsEvento &e) const
     { return e.primario==AB_HORIZONTES ? AB_SERIES_OBSERVACAO : AB_HORIZONTES; }
   void IniciarHorizontes(SAbsEvento &e)
     {
      e.primario=e.configuracao.observacao==AbsHorizontes[0] ? 0 : AB_HORIZONTES;
      for(int h=0;h<QuantHorizontes(e);h++)
        {
         int segundos=h<AB_HORIZONTES ? AbsHorizontes[h] : e.configuracao.observacao;
         e.horizontes[h].segundos=segundos;
         e.horizontes[h].inicio=e.origem.janela.qualidade.ate;
         e.horizontes[h].prazo=e.horizontes[h].inicio+(long)segundos*1000;
         e.horizontes[h].metricas_ate=e.horizontes[h].inicio;
         e.horizontes[h].estado=AbsCandidato;
         e.horizontes[h].qualidade=AbsObservada;
         e.horizontes[h].qualidade_metricas=AbsObservada;
        }
      e.acompanhado_ate=e.origem.janela.qualidade.ate;
     }
   void FixarResultado(SAbsEvento &e,int h,EstadoAbsorcao estado,long msc,datetime local,ulong agora)
     {
      if(!AbsResultadoPendente(e.horizontes[h])) return;
      AlterarContagem(e,h,e.horizontes[h].estado,estado);
      e.horizontes[h].estado=estado; e.horizontes[h].resultado=estado;
      e.horizontes[h].fronteira=msc;
      e.horizontes[h].decorrido_ms=msc>0 ? msc-e.horizontes[h].inicio : 0;
      e.horizontes[h].disponibilizado_local=local; e.horizontes[h].disponibilizado_ms=agora;
      revisao_horizontes++;
     }
   void ReverHorizonte(SAbsEvento &e,int h,QualidadeAbsorcao q,EncerramentoAbsorcao motivo,
                       long msc,datetime local,ulong agora,bool resultado,bool formacao=false)
     {
      e.horizontes[h].metricas_fechadas=true; revisao_trajetos++;
      e.horizontes[h].metricas_comprometidas=true;
      if(e.horizontes[h].qualidade_metricas!=AbsEvidenciaND || q==AbsEvidenciaND)
        { e.horizontes[h].qualidade_metricas=q; e.horizontes[h].motivo_metricas=motivo; }
      e.horizontes[h].metricas_revisao_msc=msc; e.horizontes[h].metricas_revisao_local=local;
      if(!resultado) return;
      if(motivo==AbInclusao) e.horizontes[h].tardia=true;
      if(q==AbsEvidenciaND) e.horizontes[h].evidencia_nd=true;
      bool pendente=AbsResultadoPendente(e.horizontes[h]);
      EstadoAbsorcao estado=(q==AbsInterrompida && pendente && !formacao) ? AbsEncerrado : AbsInvalidado;
      if(q==AbsInterrompida && e.horizontes[h].estado==AbsEncerrado) estado=AbsEncerrado;
      if(pendente) FixarResultado(e,h,estado,0,local,agora);
      else
        {
         AlterarContagem(e,h,e.horizontes[h].estado,estado);
         e.horizontes[h].estado=estado;
        }
      if(e.horizontes[h].qualidade!=AbsEvidenciaND || q==AbsEvidenciaND)
        { e.horizontes[h].qualidade=q; e.horizontes[h].motivo=motivo; }
      e.horizontes[h].qualidade_msc=msc; e.horizontes[h].revisado_local=local;
      e.horizontes[h].revisado_ms=agora;
      revisao_horizontes++;
     }
   bool PrecisaAcompanhar(const SAbsEvento &e) const
     {
      for(int h=0;h<QuantHorizontes(e);h++)
         if(!e.horizontes[h].metricas_fechadas) return true;
      return false;
     }
   bool ResultadoPendente(const SAbsEvento &e) const
     {
      for(int h=0;h<QuantHorizontes(e);h++)
         if(AbsResultadoPendente(e.horizontes[h])) return true;
      return false;
     }
   void CompactarAcompanhamentos()
     {
      for(int i=quant_acomp-1;i>=0;i--)
         if(!PrecisaAcompanhar(eventos[acompanhando[i]]))
            acompanhando[i]=acompanhando[--quant_acomp];
      dados.acompanhamentos=quant_acomp;
     }
   void LiberarEpisodio(int pos,AbRearmeMotivo motivo,long msc,ulong filtros=0)
     {
      int slot=episodios[pos];
      eventos[slot].episodio=false; eventos[slot].rearme=motivo;
      eventos[slot].rearme_msc=msc; eventos[slot].filtros_rearme=filtros;
      episodios[pos]=episodios[--quant_episodios];
     }
   void Relacionar(SAbsEvento &e)
     {
      ulong antes=GetMicrosecondCount();
      int escolhido=-1;
      long ultimo=e.origem.id_ultimo;
      SAbsSobreposicao melhor={};
      for(int i=0;i<dados.retidos;i++)
        {
         if(eventos[i].id==0 || eventos[i].simbolo!=e.simbolo ||
            eventos[i].origem.sessao.inicio!=e.origem.sessao.inicio ||
            eventos[i].origem.janela.qualidade.segmento!=e.origem.janela.qualidade.segmento) continue;
         SAbsSobreposicao r={};
         AbsIntersecao(eventos[i].origem,e.origem,r);
         if(r.tempo_ms<=0 || (!r.faixas_sobrepostas && r.ids_potenciais==0)) continue;
         if(escolhido<0 || (r.faixas_sobrepostas&&!melhor.faixas_sobrepostas) ||
            (r.faixas_sobrepostas==melhor.faixas_sobrepostas && eventos[i].id>eventos[escolhido].id))
           { escolhido=i; melhor=r; }
        }
      e.episodio_id=e.id;
      if(escolhido>=0)
        {
         SAbsEvento anterior=eventos[escolhido];
         melhor.anterior=anterior.id; melhor.episodio=anterior.episodio_id;
         melhor.rearme=anterior.rearme; melhor.rearme_msc=anterior.rearme_msc;
         melhor.filtros_rearme=anterior.filtros_rearme;
         if(melhor.faixas_sobrepostas && melhor.mesmo_lado) e.episodio_id=melhor.episodio;
         long a=Depois(e.origem.janela.qualidade.de_exclusivo),b=Depois(e.origem.janela.qualidade.ate);
         melhor.novos_disponiveis=b-a==e.origem.janela.totais.negocios && ultimo>0;
         if(melhor.novos_disponiveis)
            for(long k=b-1;k>=a;k--)
              {
               SAbsRegistro r=registros[(int)(k%AB_CAPTURA)];
               if(r.id<=anterior.origem.id_ultimo) break;
               if(r.valido && r.lado==e.origem.agressor && r.indice>=e.origem.inferior && r.indice<=e.origem.superior)
                  melhor.novos_regiao++;
              }
         e.relacao=melhor;
         dados.relacionados++;
        }
      desempenho.episodios.Somar(GetMicrosecondCount()-antes);
     }

   bool Pendente(const SAbsEvento &e) const { return e.id>0 && !e.finalizado; }
   void Desfecho(SAbsEvento &e,EstadoAbsorcao estado,long mercado,datetime local,ulong agora,
                 EncerramentoAbsorcao motivo=AbNenhum)
     {
      e.estado=estado; e.resposta=estado; e.finalizado=true; e.motivo=motivo;
      e.desfecho_msc=mercado; e.desfecho_local=local; e.desfecho_ms=agora;
      if(estado==AbsRespostaContraria) dados.respostas++;
      if(estado==AbsContinuacao) dados.continuacoes++;
      if(estado==AbsRespostaIndeterminada) dados.indeterminadas++;
      if(estado==AbsSemDesfecho) dados.sem_desfecho++;
      if(estado==AbsEncerrado) dados.encerrados++;
      dados.ativos--; revisao++; dados.transicoes++;
     }
   void Invalidar(SAbsEvento &e,QualidadeAbsorcao qualidade,EncerramentoAbsorcao motivo,
                 long msc,datetime local,ulong agora)
     {
      if(motivo==AbInclusao) e.tardia=true;
      if(qualidade==AbsEvidenciaND) e.evidencia_nd=true;
      if(e.estado==AbsInvalidado && e.qualidade==qualidade && e.motivo==motivo) return;
      if(Pendente(e)) Desfecho(e,AbsInvalidado,0,local,agora,motivo);
      if(e.qualidade==AbsObservada) dados.invalidados++;
      e.estado=AbsInvalidado;
      // Uma evidência localizada não elimina a incerteza de evidências indisponíveis.
      if(e.qualidade!=AbsEvidenciaND || qualidade==AbsEvidenciaND)
        { e.qualidade=qualidade; e.motivo=motivo; }
      e.qualidade_msc=msc; e.qualidade_local=local; e.qualidade_ms=agora;
      revisao++; dados.transicoes++;
     }
   int RevisarFaixa(long de,long ate,QualidadeAbsorcao qualidade,EncerramentoAbsorcao motivo,
                   long msc,datetime local,ulong agora)
     {
      int afetados=0;
      for(int i=0;i<dados.retidos;i++)
        {
         SAbsMetricas origem=eventos[i].origem;
         long inicio=origem.janela.qualidade.de_exclusivo+1,fim=origem.janela.qualidade.ate;
         bool formacao=SobrepoeAbs(inicio,fim,de,ate);
         if(motivo==AbInclusao || motivo==AbSaltoEvidencias)
            formacao|=SobrepoeAbs(origem.referencia.primeiro_fim-(long)origem.janela.segundos*1000+1,
                                 origem.referencia.ultimo_fim,de,ate);
         if(formacao && (eventos[i].qualidade_formacao!=AbsEvidenciaND || qualidade==AbsEvidenciaND))
            eventos[i].qualidade_formacao=qualidade;
         bool afetado=false;
         for(int h=0;h<QuantHorizontes(eventos[i]);h++)
           {
            SAbsHorizonte horizonte=eventos[i].horizontes[h];
            long prova=AbsResultadoPendente(horizonte) ? horizonte.prazo : horizonte.fronteira;
            bool resultado=formacao || SobrepoeAbs(fim+1,prova,de,ate);
            long metricas=horizonte.metricas_fechadas ? horizonte.metricas_ate : horizonte.prazo;
            if(!resultado && !SobrepoeAbs(fim+1,metricas,de,ate)) continue;
            ReverHorizonte(eventos[i],h,qualidade,motivo,msc,local,agora,resultado,formacao);
            if(resultado && h==eventos[i].primario) Invalidar(eventos[i],qualidade,motivo,msc,local,agora);
            afetado=true;
           }
         if(afetado)
           {
            if(!eventos[i].teve_revisao) dados.revisados++;
            eventos[i].teve_revisao=true;
            afetados++;
           }
        }
      if(afetados>0) CompactarAcompanhamentos();
      return afetados;
     }
   void InterromperEvento(SAbsEvento &e,EncerramentoAbsorcao motivo,long msc,datetime local,ulong agora)
     {
      for(int h=0;h<QuantHorizontes(e);h++)
         if(!e.horizontes[h].metricas_fechadas)
            ReverHorizonte(e,h,AbsInterrompida,motivo,msc,local,agora,AbsResultadoPendente(e.horizontes[h]));
      if(Pendente(e)) Invalidar(e,AbsInterrompida,motivo,msc,local,agora);
     }
   void Interromper(EncerramentoAbsorcao motivo,datetime local,ulong agora)
     {
      for(int i=0;i<quant_acomp;i++) InterromperEvento(eventos[acompanhando[i]],motivo,0,local,agora);
      CompactarAcompanhamentos();
     }

   void Reancorar(long segmento,long ate)
     {
      alteracao_qualidade=true;
      if(protegido_segmento!=segmento) protegido_ate=0;
      protegido_segmento=segmento;
      protegido_ate=MathMax(protegido_ate,ate);
      reancorar_agregacao=true;
     }
   void ProcessarEvidencia(const InclusaoTardiaFluxo &e,const ContinuidadeFluxo &c,datetime local,ulong agora)
     {
      if(!e.apos) { dados.evidencias_pre++; return; }
      dados.tardias++;
      long de=e.de>0 ? e.de : e.msc,ate=MathMax(e.ate,e.msc);
      if(de<=0 || ate<de)
        {
         dados.perdas_sem_faixa++;
         RevisarFaixa(1,LONG_MAX,AbsEvidenciaND,AbInclusao,0,local,agora);
         Reancorar(c.segmento,MathMax(c.estabilizado_ate,c.confirmado_ate));
         return;
        }
      if(RevisarFaixa(de,ate,AbsTardia,AbInclusao,e.msc,local,agora)==0) dados.tardias_sem_evento++;
      // A API de lote não retira blocos individuais da mediana. Reconstrói a
      // referência a partir de cobertura posterior ao trecho potencialmente afetado.
      if(c.inicio_msc>0 && ate>=c.inicio_msc && ate>=dados.fronteira-(AB_REFERENCIAS+2)*60000)
         Reancorar(c.segmento,MathMax(ate,MathMax(dados.ultimo_negocio,dados.fronteira)));
     }
   void SaltoEvidencias(long de,long ate,long limite,const ContinuidadeFluxo &c,datetime local,ulong agora)
     {
      dados.evidencias_indisponiveis+=ate-de+1;
      dados.perda_evidencia_de=de; dados.perda_evidencia_ate=ate;
      limite=MathMax(limite,MathMax(c.pendente_ate,MathMax(c.confirmado_ate,c.estabilizado_ate)));
      if(limite<=0) dados.perdas_sem_faixa++;
      RevisarFaixa(1,limite>0 ? limite : LONG_MAX,AbsEvidenciaND,AbSaltoEvidencias,0,local,agora);
      Reancorar(c.segmento,MathMax(limite,MathMax(dados.ultimo_negocio,dados.fronteira)));
     }
   void Evidencias(COrderFlowEngine &captura,const ContinuidadeFluxo &c,long alvo,datetime local,ulong agora)
     {
      ulong inicio=GetMicrosecondCount();
      long cursor_e=dados.evidencia_id;
      for(int i=0;i<=OF_INCLUSOES;i++)
        {
         long anterior=cursor_e;
         InclusaoTardiaFluxo e;
         bool salto;
         bool leu=captura.ProximaInclusao(cursor_e,e,salto);
         dados.evidencia_id=cursor_e;
         if(salto) SaltoEvidencias(anterior+1,leu ? cursor_e-1 : cursor_e,alvo,c,local,agora);
         if(!leu) break;
         ProcessarEvidencia(e,c,local,agora);
        }
      desempenho.evidencias.Somar(GetMicrosecondCount()-inicio);
     }

   void CobrirHorizontes(SAbsEvento &e,long ate,datetime local,ulong agora)
     {
      for(int h=0;h<QuantHorizontes(e);h++)
        {
         if(e.horizontes[h].metricas_fechadas) continue;
         long limite=MathMin(ate,e.horizontes[h].prazo);
         e.horizontes[h].metricas_ate=MathMax(e.horizontes[h].metricas_ate,limite);
         if(h==e.primario && Pendente(e)) e.observado_ate=e.horizontes[h].metricas_ate;
         if(limite<e.horizontes[h].prazo) continue;
         e.horizontes[h].metricas_fechadas=true; revisao_trajetos++;
         if(AbsResultadoPendente(e.horizontes[h]))
           {
            FixarResultado(e,h,AbsSemDesfecho,limite,local,agora);
            if(h==e.primario) Desfecho(e,AbsSemDesfecho,limite,local,agora);
           }
        }
     }
   void SomarGrupo(SAbsHorizonte &h,const SAbsGrupo &g,bool buy,long inferior,long superior,
                   bool contrario,bool continuou)
     {
      h.minimo=h.tem_periodo ? MathMin(h.minimo,g.minimo) : g.minimo;
      h.maximo=h.tem_periodo ? MathMax(h.maximo,g.maximo) : g.maximo;
      h.tem_periodo=true; h.tem_ultimo=g.minimo==g.maximo; h.ultimo_preco=h.tem_ultimo ? g.minimo : 0;
      h.negocios+=g.negocios; h.compra+=g.compra; h.venda+=g.venda;
      h.exc_contraria=buy ? MathMax(0,inferior-h.minimo) : MathMax(0,h.maximo-superior);
      h.exc_favoravel=buy ? MathMax(0,h.maximo-superior) : MathMax(0,inferior-h.minimo);
      if(contrario && h.tempo_contrario==0) h.tempo_contrario=g.msc-h.inicio;
      if(continuou && h.tempo_continuacao==0) h.tempo_continuacao=g.msc-h.inicio;
     }
   void ObservarGrupo(SAbsEvento &e,const SAbsGrupo &g,datetime local,ulong agora)
     {
      bool buy=e.origem.agressor==Comprador;
      long inferior=e.origem.inferior,superior=e.origem.superior;
      long limite_contrario=buy ? inferior-e.configuracao.contrario : superior+e.configuracao.contrario;
      long limite_continuacao=buy ? superior+e.configuracao.rompimento : inferior-e.configuracao.rompimento;
      bool contrario=buy ? g.minimo<=limite_contrario : g.maximo>=limite_contrario;
      bool continuou=buy ? g.maximo>=limite_continuacao : g.minimo<=limite_continuacao;
      EstadoAbsorcao desfecho=contrario && continuou ? AbsRespostaIndeterminada :
                              (contrario ? AbsRespostaContraria : AbsContinuacao);
      long extremo=(contrario==buy) ? g.minimo : g.maximo;
      long limite=contrario ? limite_contrario : limite_continuacao;
      for(int h=0;h<QuantHorizontes(e);h++)
        {
         if(e.horizontes[h].metricas_fechadas) continue;
         SomarGrupo(e.horizontes[h],g,buy,inferior,superior,contrario,continuou);
         if(!AbsResultadoPendente(e.horizontes[h]) || (!contrario && !continuou)) continue;
         FixarResultado(e,h,desfecho,g.msc,local,agora);
         e.horizontes[h].toque=g.msc; e.horizontes[h].primeiro_id=g.id_de; e.horizontes[h].ultimo_id=g.id_ate;
         e.horizontes[h].mesmo_lote=g.ciclo==e.lote_deteccao;
         e.horizontes[h].tem_preco=desfecho!=AbsRespostaIndeterminada && (g.minimo==g.maximo || extremo==limite);
         if(e.horizontes[h].tem_preco) e.horizontes[h].preco=extremo;
         if(h==e.primario)
           {
            e.observado_ate=g.msc;
            Desfecho(e,desfecho,g.msc,local,agora);
           }
        }
     }
   void AcompanharEvento(SAbsEvento &e,const ContinuidadeFluxo &c,datetime local,ulong agora)
     {
      long de=e.acompanhado_ate,maior_prazo=MathMax(e.prazo,e.horizontes[AB_HORIZONTES-1].prazo);
      long ate=MathMin(c.estabilizado_ate,MathMin(maior_prazo,e.origem.sessao.fim-1));
      if(ate>de)
        {
         if(de+1<c.inicio_msc || de<descartado_ate)
           {
            InterromperEvento(e,AbBuffer,de+1,local,agora);
            return;
           }
         long a=Depois(de),b=Depois(ate);
         if(a<b)
           {
            long g0=registros[(int)(a%AB_CAPTURA)].grupo,g1=registros[(int)((b-1)%AB_CAPTURA)].grupo;
            for(long g=g0;g<=g1;g++)
              {
               SAbsGrupo x=grupos[(int)(g%AB_CAPTURA)];
               // Consolida prazos anteriores ao grupo. O grupo no prazo ainda faz parte do horizonte.
               CobrirHorizontes(e,x.msc-1,local,agora);
               if(x.invalido || !x.valido)
                 {
                  InterromperEvento(e,AbRegistroInvalido,x.msc,local,agora);
                  return;
                 }
               ObservarGrupo(e,x,local,agora);
              }
           }
         CobrirHorizontes(e,ate,local,agora);
         e.acompanhado_ate=ate;
        }
      if(c.estabilizado_ate>=e.origem.sessao.fim)
         InterromperEvento(e,AbMudancaSessao,0,local,agora);
      else if(e.estado==AbsCandidato)
        { e.estado=AbsEmObservacao; revisao++; dados.transicoes++; }
     }
   void Responder(const ContinuidadeFluxo &c,bool confirmada,datetime local,ulong agora)
     {
      if(quant_acomp==0 || !confirmada || dados.pendentes>0 || c.segmento!=dados.segmento) return;
      ulong inicio=GetMicrosecondCount();
      for(int i=0;i<quant_acomp;i++)
        {
         int slot=acompanhando[i];
         if(c.estabilizado_ate>eventos[slot].acompanhado_ate || eventos[slot].estado==AbsCandidato)
           {
            AcompanharEvento(eventos[slot],c,local,agora);
            for(int h=0;h<QuantHorizontes(eventos[slot]);h++)
               if(eventos[slot].horizontes[h].disponibilizado_ms==agora && eventos[slot].horizontes[h].fronteira_fonte==0)
                  eventos[slot].horizontes[h].fronteira_fonte=c.estabilizado_ate;
           }
        }
      CompactarAcompanhamentos();
      desempenho.eventos.Somar(GetMicrosecondCount()-inicio);
     }

   int Slot()
     {
      if(dados.retidos<ArraySize(eventos))
        {
         int livre=dados.retidos++;
         ZeroMemory(eventos[livre]);
         return livre;
        }
      int escolhido=-1;
      for(int i=0;i<dados.retidos;i++)
         if(eventos[i].finalizado && !eventos[i].episodio && !ResultadoPendente(eventos[i]) &&
            (escolhido<0 || eventos[i].id<eventos[escolhido].id)) escolhido=i;
      if(escolhido>=0)
        {
         dados.removidos++;
         for(int i=0;i<quant_acomp;i++) if(acompanhando[i]==escolhido)
           { acompanhando[i]=acompanhando[--quant_acomp]; break; }
        }
      return escolhido;
     }
   void Detectar(SAbsMetricas &m,const ContinuidadeFluxo &c,long coorte,long alvo,datetime local,ulong agora)
     {
      ulong antes=GetMicrosecondCount();
      for(int i=quant_episodios-1;i>=0;i--)
        {
         int slot=episodios[i];
         if(Pendente(eventos[slot])) continue;
         SAbsMetricas origem=eventos[slot].origem;
         bool mesmo=eventos[slot].geracao==dados.geracao && origem.janela.qualidade.segmento==c.segmento &&
                    origem.sessao.inicio==m.sessao.inicio && origem.janela.segundos==m.janela.segundos;
         bool fora=m.tem_amplitude &&
                   !SobrepoeAbs(origem.inferior,origem.superior,m.janela.totais.minimo,m.janela.totais.maximo);
         bool observado=(m.bloqueios&(MascaraAbs(AbQualidade)|MascaraAbs(AbSessao)))==0;
         if(m.sessao.inicio>0 && !mesmo) LiberarEpisodio(i,RearmeContexto,m.janela.qualidade.ate);
         else if(observado && (m.bloqueios!=0 || fora))
            LiberarEpisodio(i,m.bloqueios!=0 ? RearmeFiltros : RearmeForaDaFaixa,m.janela.qualidade.ate,m.bloqueios);
        }
      if(m.bloqueios!=0) { desempenho.episodios.Somar(GetMicrosecondCount()-antes); return; }
      ulong duplicado=0;
      for(int i=0;i<quant_episodios;i++)
        {
         int slot=episodios[i];
         if(eventos[slot].geracao==dados.geracao &&
            eventos[slot].origem.sessao.inicio==m.sessao.inicio && eventos[slot].origem.janela.qualidade.segmento==c.segmento &&
            eventos[slot].origem.passivo==m.passivo &&
            SobrepoeAbs(eventos[slot].origem.inferior,eventos[slot].origem.superior,m.inferior,m.superior))
            duplicado|=MascaraAbs(Pendente(eventos[slot]) ? AbAtivo : AbRearme);
        }
      desempenho.episodios.Somar(GetMicrosecondCount()-antes);
      if(duplicado!=0) { m.bloqueios|=duplicado; return; }
      int slot=Slot();
      if(slot<0)
        {
         dados.saturacoes++;
         m.bloqueios|=MascaraAbs(AbSaturacao);
         return;
        }
      SAbsEvento e={};
      e.id=++proximo_evento; e.geracao=dados.geracao; e.simbolo=propriedades.nome; e.origem=m;
      e.configuracao=cfg; e.coorte=coorte; e.lote_deteccao=dados.ciclos;
      e.estado=AbsCandidato; e.qualidade=AbsObservada; e.qualidade_formacao=AbsObservada; e.episodio=true;
      e.estabilizada=c.estabilizado_ate;
      e.disponivel=MathMax(m.janela.qualidade.ate,MathMax(alvo,c.confirmado_ate));
      e.deteccao_local=local; e.deteccao_ms=agora;
      e.observado_ate=m.janela.qualidade.ate;
      e.prazo=e.observado_ate+(long)cfg.observacao*1000;
      long ultimo_grupo=Depois(e.observado_ate);
      if(ultimo_grupo>registro_de)
        {
         long g=registros[(int)((ultimo_grupo-1)%AB_CAPTURA)].grupo;
         e.ultimo_recebido_ms=grupos[(int)(g%AB_CAPTURA)].recebido_ms;
        }
      Relacionar(e);
      IniciarHorizontes(e);
      eventos[slot]=e;
      episodios[quant_episodios++]=slot; acompanhando[quant_acomp++]=slot;
      dados.acompanhamentos=quant_acomp;
      RegistrarCandidato(e);
      if(e.origem.passivo==Comprador) dados.candidatos_buy++; else dados.candidatos_sell++;
      dados.ativos++; revisao++; revisao_horizontes++; dados.transicoes++;
     }

   void Avaliar(const ContinuidadeFluxo &c,bool confirmada,long alvo,datetime local,ulong agora)
     {
      int j=cfg.IndiceJanela();
      SAbsMetricas m={};
      agregacao.ConsultarJanela(j,m.janela,false);
      SWindowQuality q=m.janela.qualidade;
      dados.fronteira=q.ate;
      bool avanco=q.ate>0 && dados.pendentes==0 && (q.ate>janela_avaliada || q.segmento!=segmento_avaliado);
      if(!avanco && q.temporal==temporal_anterior && confirmada==confirmacao_anterior && !alteracao_qualidade) return;
      ulong inicio=GetMicrosecondCount();
      temporal_anterior=q.temporal; confirmacao_anterior=confirmada; alteracao_qualidade=false;

      bool sessao=q.ate>0 && calendario.Sessao(propriedades,q.ate,m.sessao) && q.de_exclusivo+1>=m.sessao.inicio;
      bool elegivel=confirmada && c.segmento==q.segmento && q.VolumeElegivel() &&
                    q.de_exclusivo+1>=c.inicio_msc && dados.pendentes==0;
      CriterioAbs(m,AbJanela,elegivel && q.temporal==FAElegivel);
      CriterioAbs(m,AbSessao,sessao);
      CriterioAbs(m,AbLacuna,q.temporal!=FALacuna);
      CriterioAbs(m,AbPerda,q.temporal!=FAPerda);
      CriterioAbs(m,AbCorte,!dados.aguarda_corte && (dados.corte==0 || q.de_exclusivo>=dados.corte));
      MetricasTotaisAbs(m);
      if(q.ate>0)
        {
         agregacao.ConsultarReferencia(j,SerieTotal,m.referencia);
         m.relativo=agregacao.VolumeRelativo(j,SerieTotal);
         m.rel_buy=agregacao.VolumeRelativo(j,SerieCompra);
         m.rel_sell=agregacao.VolumeRelativo(j,SerieVenda);
         m.rel_freq=agregacao.VolumeRelativo(j,SerieNegocios);
        }
      else m.relativo.estado=RelativoJanelaInvalida;
      if(q.ate>0 && m.janela.totais.negocios>0) CriterioAbs(m,AbClassificacao,q.agressor==FAElegivel);
      if(elegivel) CriterioAbs(m,AbReferencia,m.relativo.estado==RelativoDisponivel && m.referencia.amostras>=cfg.amostras);
      if(m.relativo.estado==RelativoDisponivel) CriterioAbs(m,AbRelativo,m.relativo.valor>=cfg.relativo);
      if(elegivel || m.janela.totais.negocios>0)
        {
         CriterioAbs(m,AbNegocios,m.janela.totais.negocios>=cfg.negocios);
         CriterioAbs(m,AbVolume,m.volume_agressor>=cfg.volume);
         CriterioAbs(m,AbDominancia,m.dominancia.disponivel && m.dominancia.valor>=cfg.dominancia);
        }
      if(m.tem_amplitude) CriterioAbs(m,AbAmplitude,m.amplitude<=cfg.amplitude);
      if(m.janela.totais.negocios>0 && elegivel)
        {
         long a=Depois(q.de_exclusivo),b=Depois(q.ate);
         bool aux=b-a==m.janela.totais.negocios && a<b;
         if(aux)
           {
            SAbsRegistro r=registros[(int)(a%AB_CAPTURA)],s=registros[(int)((b-1)%AB_CAPTURA)];
            m.tem_temporal=true; m.timestamps=(int)(s.grupo-r.grupo+1);
            m.id_primeiro=r.id; m.id_ultimo=s.id;
            MetricasGruposAbs(m,grupos[(int)(r.grupo%AB_CAPTURA)],grupos[(int)(s.grupo%AB_CAPTURA)]);
            if(m.agressor!=SemAgressor)
              {
               bool indeterminado=m.progresso_min<=cfg.progresso && m.progresso_max>cfg.progresso;
               CriterioAbs(m,AbTemporal,!indeterminado);
               CriterioAbs(m,AbProgresso,m.progresso_max<=cfg.progresso);
              }
           }
         else CriterioAbs(m,AbTemporal,false);
         if(m.agressor!=SemAgressor && m.amplitude<=AB_MAX_AMPLITUDE)
           {
            Concentracao(m,j);
            CriterioAbs(m,AbConcentracao,m.concentracao.disponivel && m.concentracao.valor>=cfg.concentracao);
            if(m.tem_faixa && aux && m.amplitude<=cfg.amplitude)
              {
               Persistencia(m,a,b);
               CriterioAbs(m,AbPersistencia,m.timestamps_regiao>=cfg.timestamps);
              }
           }
        }
      CriterioAbs(m,AbQualidade,elegivel && m.janela.totais.invalidos==0 &&
                  (protegido_segmento!=c.segmento || q.de_exclusivo>=protegido_ate));
      if(q.ate<=0) m.sem_dado|=MascaraAbs(AbJanela)|MascaraAbs(AbReferencia);
      if(m.relativo.estado!=RelativoDisponivel) m.sem_dado|=MascaraAbs(AbRelativo);
      if(!m.tem_amplitude) m.sem_dado|=MascaraAbs(AbAmplitude);
      if(!m.tem_temporal) m.sem_dado|=MascaraAbs(AbProgresso)|MascaraAbs(AbTemporal);
      if(!m.tem_persistencia)
        {
         if(m.tem_amplitude && (m.amplitude>cfg.amplitude || (elegivel && m.agressor==SemAgressor)))
            m.adiados|=MascaraAbs(AbPersistencia);
         else if(elegivel) m.sem_dado|=MascaraAbs(AbPersistencia);
        }
      if(m.tem_amplitude && m.amplitude>AB_MAX_AMPLITUDE) m.adiados|=MascaraAbs(AbConcentracao);
      bool completo=m.tem_faixa && m.tem_persistencia && m.tem_temporal && m.tem_amplitude;
      if(!completo && m.bloqueios==0) CriterioAbs(m,AbTemporal,false);
      if(avanco)
        {
         janela_avaliada=q.ate; segmento_avaliado=q.segmento;
         dados.avaliacoes++;
         if(elegivel && sessao) dados.elegiveis++;
         long coorte=ContextoEstatistico(m);
         Detectar(m,c,coorte,alvo,local,agora);
         RegistrarAvaliacao(coorte,m.bloqueios,elegivel && sessao);
         if(m.bloqueios!=0) dados.bloqueadas++;
         for(int i=0;i<AB_MOTIVOS;i++) if((m.bloqueios&MascaraAbs(i))!=0) dados.bloqueios[i]++;
        }
      atual=m;
      desempenho.avaliacao.Somar(GetMicrosecondCount()-inicio);
     }

   void ProcessarLote(const EventoFluxo &entrada[],int n,ContinuidadeFluxo &c,bool confirmada,
                      const LacunaFluxo &lacuna,long ultimo,long primeiro,long alvo,datetime local,ulong agora)
     {
      if(n<0 || n>ArraySize(entrada))
        {
         FalhaIndiceAbs("Motor",__FUNCTION__,"entrada",n-1,n,ArraySize(entrada),dados.geracao,dados.segmento);
         return;
        }
      dados.ciclos++;
      if(dados.aguarda_corte && alvo>0)
        {
         dados.corte=MathMax(dados.corte,alvo);
         dados.aguarda_corte=false;
         geracoes[(int)(dados.geracao%AB_GERACOES)].inicio=dados.corte;
         alteracao_qualidade=true;
        }
      if(reancorar_agregacao)
        {
         agregacao.Limpar(ultimo_publicado,dados.evidencia_id,false);
         reancorar_agregacao=false;
        }
      if(dados.geracao==1 && geracoes[1].inicio==0 && c.inicio_msc>0)
        { geracoes[1].inicio=c.inicio_msc; geracoes[1].inicio_local=local; }
      long segmento=n>0 ? entrada[0].segmento : c.segmento;
      if(segmento!=dados.segmento)
        {
         if(lacuna.de>0 && lacuna.ate>=lacuna.de)
            RevisarFaixa(lacuna.de,lacuna.ate,AbsInterrompida,AbMudancaSegmento,lacuna.de,local,agora);
         Interromper(AbMudancaSegmento,local,agora);
         while(quant_episodios>0) LiberarEpisodio(quant_episodios-1,RearmeContexto,c.inicio_msc);
         LimparAux(); dados.segmento=segmento; dados.ultimo_negocio=0; dados.primeiro_negocio=0;
        }
      bool perdeu=primeiro>ultimo_publicado+1 && ultimo>=primeiro-1;
      if(perdeu)
        {
         dados.perdidos+=primeiro-1-ultimo_publicado;
         long fim=n>0 ? entrada[0].bruto.time_msc : MathMax(c.estabilizado_ate,alvo);
         long de=dados.ultimo_negocio>0 ? dados.ultimo_negocio : c.inicio_msc;
         RevisarFaixa(MathMax(1,de),fim>0 ? fim : LONG_MAX,AbsInterrompida,AbBuffer,0,local,agora);
         Interromper(AbBuffer,local,agora);
         LimparAux();
         ultimo_publicado=primeiro-1;
        }
      for(int i=0;i<n;i++)
        {
         if(entrada[i].id<=ultimo_publicado) continue;
         long ms=entrada[i].bruto.time_msc;
         if(entrada[i].id>ultimo_publicado+1 || ms<dados.ultimo_negocio ||
            entrada[i].simbolo!=propriedades.nome || entrada[i].segmento!=segmento || ms<=0)
           {
            dados.perdidos+=entrada[i].id-ultimo_publicado-1;
            RevisarFaixa(MathMax(1,MathMin(dados.ultimo_negocio,ms)),MathMax(dados.ultimo_negocio,ms),
                         AbsInterrompida,AbBuffer,0,local,agora);
            Interromper(AbBuffer,local,agora);
            LimparAux(); alteracao_qualidade=true;
           }
         if(ms>0 && ms>=dados.ultimo_negocio && entrada[i].simbolo==propriedades.nome && entrada[i].segmento==segmento)
           {
            if(dados.primeiro_negocio==0) dados.primeiro_negocio=ms;
            dados.ultimo_negocio=ms;
            Auxiliar(entrada[i]);
            if(entrada[i].valido) dados.validos++;
           }
         dados.negocios++; ultimo_publicado=entrada[i].id;
        }
      dados.id=ultimo_publicado; dados.pendentes=MathMax(0,ultimo-ultimo_publicado);
      ulong inicio=GetMicrosecondCount();
      if(protegido_segmento==c.segmento && protegido_ate>0)
        {
         ContinuidadeFluxo protegida=c;
         protegida.inicio_msc=MathMax(c.inicio_msc,protegido_ate+1);
         agregacao.ProcessarLote(entrada,n,protegida,confirmada,lacuna,calendario,agora,ultimo,perdeu,primeiro);
        }
      else agregacao.ProcessarLote(entrada,n,c,confirmada,lacuna,calendario,agora,ultimo,perdeu,primeiro);
      desempenho.agregacao.Somar(GetMicrosecondCount()-inicio);
      if(c.estado==OFDesconectado || c.estado==OFDesatualizado || c.estado==OFFechado || c.estado==OFErro)
         Interromper(AbFluxo,local,agora);
      Responder(c,confirmada,local,agora);
      Avaliar(c,confirmada,alvo,local,agora);
     }

public:
   CAbsorptionEngine() { configurado=false; }
   bool Configurar(const SAbsConfig &c,const PropriedadesFluxo &p)
     {
      configurado=false;
      ZeroMemory(dados); ZeroMemory(atual);
      quant_acomp=0; quant_episodios=0;
      if(!c.Valida() || !Positivo(p.grade) || p.nome=="") return false;
      cfg=c; propriedades=p;
      SFlowAggregationConfig ag;
      ag.Padrao();
      ag.aquecimento=c.amostras; ag.min_volume_pct=c.classificacao; ag.min_negocios_pct=c.classificacao;
      if(!agregacao.Configurar(ag,p) || ArrayResize(registros,AB_CAPTURA)!=AB_CAPTURA ||
         ArrayResize(grupos,AB_CAPTURA)!=AB_CAPTURA || ArrayResize(eventos,c.eventos)!=c.eventos ||
         ArrayResize(correspondencias,AB_CAPTURA)!=AB_CAPTURA) return false;
      ZeroMemory(cursor); ZeroMemory(desempenho);
      calendario.operacional.Limpar(p.vencimento,CvdSessaoND);
      ZeroMemory(geral); ZeroMemory(por_janela); ZeroMemory(geracoes); ZeroMemory(contextos);
      quant_acomp=0; quant_episodios=0; contexto_atual=0; revisao_horizontes=0; revisao_trajetos=0;
      dados.geracao=1;
      AbrirGeracao(AbNenhum,0,0);
      janela_avaliada=0; segmento_avaliado=0; proximo_evento=0; revisao=0; ultimo_publicado=0;
      protegido_ate=0; protegido_segmento=0;
      alteracao_qualidade=true; reancorar_agregacao=false; confirmacao_anterior=false; temporal_anterior=FAAquecendo;
      LimparAux();
      configurado=true;
      return true;
     }
   void AlinharFonte(const COrderFlowEngine &fonte_fluxo)
     {
      if(!configurado || dados.ciclos!=0 || fonte_fluxo.propriedades.nome!=propriedades.nome) return;
      long primeiro,ultimo;
      fonte_fluxo.LimitesEstabilizados(primeiro,ultimo);
      cursor.id=ultimo; ultimo_publicado=ultimo; dados.id=ultimo;
      dados.evidencia_id=fonte_fluxo.UltimoIdInclusao();
      agregacao.Limpar(ultimo,dados.evidencia_id,true);
     }
   void CalendarioTerminal() { calendario.operacional.Terminal(propriedades); }
   bool IntervaloSessao(int dia,int de,int ate) { return calendario.operacional.Intervalo(dia,de,ate); }
   void Sessao(long ms,SSessaoCvd &s) const { calendario.operacional.Resolver(ms,false,s); }
   void Processar(COrderFlowEngine &captura,long alvo,datetime local,ulong agora)
     {
      if(!configurado || captura.propriedades.nome!=propriedades.nome) return;
      ulong ciclo=GetMicrosecondCount();
      ContinuidadeFluxo c;
      captura.Continuidade(c);
      Evidencias(captura,c,alvo,local,agora);
      long primeiro,ultimo;
      captura.LimitesEstabilizados(primeiro,ultimo);
      EntregaFluxo entrega;
      ulong inicio=GetMicrosecondCount();
      int n=captura.Ler(cursor,AB_LOTE,lote,entrega);
      desempenho.leitura.Somar(GetMicrosecondCount()-inicio);
      LacunaFluxo lacuna={};
      captura.LacunaDoSegmento(entrega.segmento,lacuna);
      if(n>=0)
         ProcessarLote(lote,n,c,captura.CoberturaEstabilizada(),lacuna,ultimo,primeiro,alvo,local,agora);
      else
        {
         dados.ciclos++;
         dados.pendentes=MathMax(0,ultimo-ultimo_publicado);
         Avaliar(c,false,alvo,local,agora);
        }
      desempenho.ciclo.Somar(GetMicrosecondCount()-ciclo);
     }
   // Adaptador determinístico. O chamador entrega o mesmo contrato público de lote.
   void ProcessarPublicado(const EventoFluxo &entrada[],int n,const ContinuidadeFluxo &continuidade,bool confirmada,
                           const LacunaFluxo &lacuna,long ultimo,long primeiro,long alvo,datetime local,ulong agora)
     {
      if(!configurado) return;
      ContinuidadeFluxo c=continuidade;
      ProcessarLote(entrada,n,c,confirmada,lacuna,ultimo,primeiro,alvo,local,agora);
     }
   void EvidenciaPublicada(const InclusaoTardiaFluxo &e,const ContinuidadeFluxo &c,datetime local,ulong agora)
     {
      if(!configurado || e.id<=dados.evidencia_id) return;
      long anterior=dados.evidencia_id;
      dados.evidencia_id=e.id;
      if(e.id>anterior+1) SaltoEvidencias(anterior+1,e.id-1,0,c,local,agora);
      ProcessarEvidencia(e,c,local,agora);
     }
   void Reset(long mercado,datetime local,ulong agora,EncerramentoAbsorcao motivo=AbReset)
     {
      if(!configurado) return;
      dados.corte=MathMax(dados.corte,MathMax(mercado,MathMax(dados.fronteira,dados.ultimo_negocio)));
      dados.aguarda_corte=mercado<=0;
      int i=(int)(dados.geracao%AB_GERACOES);
      geracoes[i].fim=dados.aguarda_corte ? 0 : dados.corte;
      geracoes[i].fim_local=local;
      dados.geracao++;
      AbrirGeracao(motivo,dados.aguarda_corte ? 0 : dados.corte,local);
      for(int k=0;k<quant_acomp;k++)
        {
         int slot=acompanhando[k],primario=eventos[slot].primario;
         for(int h=0;h<QuantHorizontes(eventos[slot]);h++)
           {
            if(eventos[slot].horizontes[h].metricas_fechadas ||
               (motivo==AbConfiguracao && (h!=primario || !Pendente(eventos[slot])))) continue;
            if(AbsResultadoPendente(eventos[slot].horizontes[h]))
               FixarResultado(eventos[slot],h,AbsEncerrado,0,local,agora);
            eventos[slot].horizontes[h].motivo_metricas=motivo;
            eventos[slot].horizontes[h].motivo=motivo;
            eventos[slot].horizontes[h].metricas_fechadas=true; revisao_trajetos++;
            eventos[slot].horizontes[h].metricas_comprometidas=true;
           }
         if(Pendente(eventos[slot])) Desfecho(eventos[slot],AbsEncerrado,0,local,agora,motivo);
        }
      CompactarAcompanhamentos();
      while(quant_episodios>0) LiberarEpisodio(quant_episodios-1,RearmeContexto,dados.corte);
      alteracao_qualidade=true;
     }
   bool AlterarJanela(int segundos,long mercado,datetime local,ulong agora)
     {
      if(!configurado) return false;
      SAbsConfig opcoes=cfg;
      opcoes.janela=segundos;
      if(!opcoes.Valida()) return false;
      if(cfg.janela!=segundos)
        {
         cfg=opcoes;
         Reset(mercado,local,agora,AbConfiguracao);
         reg_cache=false;
        }
      return true;
     }
   bool Estatistica(AbCoorte tipo,long chave,SAbsEstatistica &r) const
     {
      ZeroMemory(r);
      if(tipo==CoorteInstancia) { r=geral; return true; }
      if(tipo==CoorteJanela)
        {
         for(int i=0;i<AB_JANELAS_ATIVAS;i++) if(AbsJanelas[i]==chave) { r=por_janela[i]; return true; }
         return false;
        }
      if(tipo==CoorteGeracao)
        {
         SAbsGeracao g;
         if(!Geracao(chave,g)) return false;
         r=g.estatistica; return true;
        }
      SAbsContexto c;
      if(!Contexto(chave,c)) return false;
      r=c.estatistica;
      return true;
     }
   bool Geracao(long id,SAbsGeracao &r) const
     {
      if(id<=0 || geracoes[(int)(id%AB_GERACOES)].id!=id) return false;
      r=geracoes[(int)(id%AB_GERACOES)];
      return true;
     }
   bool Contexto(long id,SAbsContexto &r) const
     {
      if(id<=0 || contextos[(int)(id%AB_CONTEXTOS)].id!=id) return false;
      r=contextos[(int)(id%AB_CONTEXTOS)];
      return true;
     }
   long UltimoContexto() const { return contexto_atual; }
   // A coorte comum também muda ao fechar o trajeto de um toque já consolidado.
   long RevisaoPerfis() const { return revisao_horizontes+revisao_trajetos; }
   long RevisaoHorizontes() const { return revisao_horizontes; }
   void Perfis(SAbsPerfis &r,int janela=0,long geracao=0) const
     {
      ZeroMemory(r);
      for(int i=0;i<dados.retidos;i++)
        {
         SAbsEvento e=eventos[i];
         if((janela>0 && e.configuracao.janela!=janela) || (geracao>0 && e.geracao!=geracao)) continue;
         r.retidos++;
         bool buy=e.origem.passivo==Comprador,rel=e.relacao.anterior>0;
         bool perfil[AB_PERFIS];
         perfil[PerfilBuy]=buy; perfil[PerfilSell]=!buy;
         perfil[PerfilBloco]=e.origem.bloco; perfil[PerfilSemBloco]=!e.origem.bloco;
         perfil[PerfilPersistente]=e.origem.timestamps_regiao>=e.configuracao.timestamps;
         perfil[PerfilDistribuido]=perfil[PerfilPersistente] && !e.origem.bloco;
         perfil[PerfilRelacionado]=rel;
         for(int p=0;p<AB_PERFIS;p++)
           {
            if(!perfil[p]) continue;
            r.perfis[p].Candidato(buy,rel);
            for(int h=0;h<AB_HORIZONTES;h++) r.perfis[p].Mover(h,AbsCandidato,e.horizontes[h].estado);
           }
         bool maduro=true;
         for(int h=0;h<AB_HORIZONTES;h++)
            if(e.horizontes[h].metricas_comprometidas || e.horizontes[h].metricas_ate<e.horizontes[h].prazo ||
               e.horizontes[h].qualidade!=AbsObservada || AbsResultadoPendente(e.horizontes[h]))
               maduro=false;
         if(!maduro) { r.excluidos++; continue; }
         r.maduros.Candidato(buy,rel);
         for(int h=0;h<AB_HORIZONTES;h++) r.maduros.Mover(h,AbsCandidato,e.horizontes[h].estado);
        }
     }

   void Metricas(SAbsMetricas &m) const { m=atual; }
   void Dados(SAbsDados &r) const { r=dados; }
   void Configuracao(SAbsConfig &r) const { r=cfg; }
   void Performance(SAbsPerformance &r) const { r=desempenho; }
   bool Janela(int i,SWindowFlow &r) const { return agregacao.ConsultarJanela(i,r,false); }
   void Acumulados(SAcumuladosAgregacao &r) const { agregacao.Acumulados(r); }
   long Revisao() const { return revisao; }
   bool Evento(int slot,SAbsEvento &r) const
     {
      if(!configurado || slot<0 || slot>=dados.retidos || slot>=ArraySize(eventos))
        {
         // slot==retidos também é a sentinela normal dos iteradores da API.
         if(slot!=dados.retidos || dados.retidos>ArraySize(eventos))
            FalhaIndiceAbs("Motor",__FUNCTION__,"eventos",slot,dados.retidos,ArraySize(eventos),dados.geracao,dados.segmento);
         ZeroMemory(r);
         return false;
        }
      r=eventos[slot]; return true;
     }
   bool Ultimo(SAbsEvento &r) const
     {
      for(int i=0;i<dados.retidos;i++)
         if(eventos[i].id==proximo_evento) { r=eventos[i]; return true; }
      return false;
     }
   void Apresentado(int slot,long id,datetime local,ulong agora=0)
     {
      if(slot<0 || slot>=dados.retidos || slot>=ArraySize(eventos) || eventos[slot].id!=id)
        {
         FalhaIndiceAbs("Motor",__FUNCTION__,"marcador",slot,dados.retidos,ArraySize(eventos),dados.geracao,dados.segmento,-1,id);
         return;
        }
      if(eventos[slot].visual_local==0)
        { eventos[slot].visual_local=local; eventos[slot].visual_ms=agora; }
     }
   long Bytes() const
     {
      return agregacao.Bytes()+(long)ArraySize(registros)*sizeof(SAbsRegistro)+
             (long)ArraySize(grupos)*sizeof(SAbsGrupo)+(long)ArraySize(correspondencias)*sizeof(SAbsOcorrencia)+
             (long)ArraySize(eventos)*sizeof(SAbsEvento)+(long)AB_LOTE*sizeof(EventoFluxo)+
             sizeof(geral)+sizeof(por_janela)+sizeof(geracoes)+sizeof(contextos)+sizeof(episodios)+sizeof(acompanhando);
     }
  };

#endif
