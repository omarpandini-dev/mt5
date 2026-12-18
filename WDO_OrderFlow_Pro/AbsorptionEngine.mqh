#ifndef WDO_ABSORPTION_ENGINE_MQH
#define WDO_ABSORPTION_ENGINE_MQH

#include "FlowAggregation.mqh"
#include "DeltaCVD.mqh"

#define AB_CAPTURA 50000
#define AB_LOTE 512
#define AB_REFERENCIAS 60
#define AB_MAX_AMPLITUDE 128
#define AB_JANELAS_ATIVAS 6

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
   return nomes[(int)qualidade];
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
   return nomes[(int)motivo];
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
   ulong bloqueios,checados;
  };
struct SAbsEvento
  {
   long id,geracao;
   string simbolo;
   SAbsMetricas origem;
   EstadoAbsorcao estado,resposta;
   QualidadeAbsorcao qualidade;
   EncerramentoAbsorcao motivo;
   bool episodio,finalizado,tardia,evidencia_nd;
   long estabilizada,disponivel,observado_ate,prazo,desfecho_msc,qualidade_msc;
   datetime deteccao_local,desfecho_local,qualidade_local,visual_local;
   ulong deteccao_ms,desfecho_ms,qualidade_ms;
  };
struct SAbsDados
  {
   long ciclos,avaliacoes,elegiveis,bloqueadas,negocios,validos,perdidos,id,pendentes,segmento;
   long limite_aux,ultimo_negocio,primeiro_negocio,saturacoes,removidos,transicoes;
   long candidatos_buy,candidatos_sell,respostas,continuacoes,indeterminadas,sem_desfecho,invalidados,encerrados;
   long tardias,evidencias_indisponiveis,evidencias_pre,evidencia_id,perda_evidencia_de,perda_evidencia_ate;
   long tardias_sem_evento,perdas_sem_faixa,fronteira,corte,geracao;
   long bloqueios[AB_MOTIVOS];
   int retidos,ativos;
   bool aguarda_corte;
  };
struct SAbsPerformance { MedicaoFluxo ciclo,leitura,agregacao,avaliacao,eventos,evidencias; };
struct SAbsRegistro { long msc,id,indice,grupo; LadoNegocio lado; bool valido; };
struct SAbsGrupo { long msc,minimo,maximo; bool invalido,valido; };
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
         grupo_fim++;
        }
      r.grupo=grupo_fim-1;
      int g=(int)(r.grupo%AB_CAPTURA);
      if(r.valido)
        {
         grupos[g].minimo=grupos[g].valido ? MathMin(grupos[g].minimo,r.indice) : r.indice;
         grupos[g].maximo=grupos[g].valido ? MathMax(grupos[g].maximo,r.indice) : r.indice;
         grupos[g].valido=true;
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
         long fim=Pendente(eventos[i]) ? eventos[i].prazo : eventos[i].observado_ate;
         SAbsMetricas origem=eventos[i].origem;
         bool referencia=(motivo==AbInclusao || motivo==AbSaltoEvidencias) &&
            SobrepoeAbs(origem.referencia.primeiro_fim-(long)origem.janela.segundos*1000+1,
                        origem.referencia.ultimo_fim,de,ate);
         if(!referencia && !SobrepoeAbs(origem.janela.qualidade.de_exclusivo+1,
                         MathMax(eventos[i].origem.janela.qualidade.ate,fim),de,ate)) continue;
         Invalidar(eventos[i],qualidade,motivo,msc,local,agora);
         afetados++;
        }
      return afetados;
     }
   void Interromper(EncerramentoAbsorcao motivo,datetime local,ulong agora)
     {
      for(int i=0;i<dados.retidos;i++)
         if(Pendente(eventos[i]))
            Invalidar(eventos[i],AbsInterrompida,motivo,0,local,agora);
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

   void Responder(const ContinuidadeFluxo &c,bool confirmada,datetime local,ulong agora)
     {
      if(dados.ativos==0 || !confirmada || dados.pendentes>0 || c.segmento!=dados.segmento) return;
      ulong inicio=GetMicrosecondCount();
      for(int i=0;i<dados.retidos;i++)
        {
         if(!Pendente(eventos[i])) continue;
         long ate=MathMin(c.estabilizado_ate,MathMin(eventos[i].prazo,eventos[i].origem.sessao.fim-1));
         long de=eventos[i].observado_ate;
         if(ate>de)
           {
            if(de+1<c.inicio_msc || de<descartado_ate)
              {
               Invalidar(eventos[i],AbsInterrompida,AbBuffer,de+1,local,agora);
               continue;
              }
            long a=Depois(de),b=Depois(ate);
            if(a<b)
              {
               long g0=registros[(int)(a%AB_CAPTURA)].grupo,g1=registros[(int)((b-1)%AB_CAPTURA)].grupo;
               for(long g=g0;g<=g1;g++)
                 {
                  SAbsGrupo x=grupos[(int)(g%AB_CAPTURA)];
                  if(x.invalido || !x.valido)
                    {
                     Invalidar(eventos[i],AbsInterrompida,AbRegistroInvalido,x.msc,local,agora);
                     break;
                    }
                  bool buy=eventos[i].origem.agressor==Comprador;
                  long inferior=eventos[i].origem.inferior,superior=eventos[i].origem.superior;
                  bool contrario=buy ? x.minimo<=inferior-cfg.contrario : x.maximo>=superior+cfg.contrario;
                  bool continuou=buy ? x.maximo>=superior+cfg.rompimento : x.minimo<=inferior-cfg.rompimento;
                  if(contrario || continuou)
                    {
                     eventos[i].observado_ate=x.msc;
                     Desfecho(eventos[i],contrario && continuou ? AbsRespostaIndeterminada :
                              (contrario ? AbsRespostaContraria : AbsContinuacao),x.msc,local,agora);
                     break;
                    }
                 }
              }
            if(Pendente(eventos[i])) eventos[i].observado_ate=ate;
           }
         if(!Pendente(eventos[i])) continue;
         if(ate>=eventos[i].prazo) Desfecho(eventos[i],AbsSemDesfecho,eventos[i].prazo,local,agora);
         else if(c.estabilizado_ate>=eventos[i].origem.sessao.fim)
            Invalidar(eventos[i],AbsInterrompida,AbMudancaSessao,0,local,agora);
         else if(eventos[i].estado==AbsCandidato)
           { eventos[i].estado=AbsEmObservacao; revisao++; dados.transicoes++; }
        }
      desempenho.eventos.Somar(GetMicrosecondCount()-inicio);
     }

   int Slot()
     {
      if(dados.retidos<ArraySize(eventos)) return dados.retidos++;
      int escolhido=-1;
      for(int i=0;i<dados.retidos;i++)
         if(eventos[i].finalizado && !eventos[i].episodio &&
            (escolhido<0 || eventos[i].id<eventos[escolhido].id)) escolhido=i;
      if(escolhido>=0) dados.removidos++;
      return escolhido;
     }
   void Detectar(SAbsMetricas &m,const ContinuidadeFluxo &c,long alvo,datetime local,ulong agora)
     {
      for(int i=0;i<dados.retidos;i++)
        {
         if(!eventos[i].episodio || Pendente(eventos[i])) continue;
         SAbsMetricas origem=eventos[i].origem;
         bool mesmo=eventos[i].geracao==dados.geracao && origem.janela.qualidade.segmento==c.segmento &&
                    origem.sessao.inicio==m.sessao.inicio && origem.janela.segundos==m.janela.segundos;
         bool fora_da_regiao=m.tem_amplitude && !
                       SobrepoeAbs(origem.inferior,origem.superior,m.janela.totais.minimo,m.janela.totais.maximo);
         bool recorte_observado=(m.bloqueios&(MascaraAbs(AbQualidade)|MascaraAbs(AbSessao)))==0;
         if((m.sessao.inicio>0 && !mesmo) || (recorte_observado && (m.bloqueios!=0 || fora_da_regiao)))
            eventos[i].episodio=false;
        }
      if(m.bloqueios!=0) return;
      ulong duplicado=0;
      for(int i=0;i<dados.retidos;i++)
         if(eventos[i].episodio && eventos[i].geracao==dados.geracao &&
            eventos[i].origem.sessao.inicio==m.sessao.inicio && eventos[i].origem.janela.qualidade.segmento==c.segmento &&
            eventos[i].origem.passivo==m.passivo &&
            SobrepoeAbs(eventos[i].origem.inferior,eventos[i].origem.superior,m.inferior,m.superior))
            duplicado|=MascaraAbs(Pendente(eventos[i]) ? AbAtivo : AbRearme);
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
      e.estado=AbsCandidato; e.qualidade=AbsObservada; e.episodio=true;
      e.estabilizada=c.estabilizado_ate;
      e.disponivel=MathMax(m.janela.qualidade.ate,MathMax(alvo,c.confirmado_ate));
      e.deteccao_local=local; e.deteccao_ms=agora;
      e.observado_ate=m.janela.qualidade.ate;
      e.prazo=e.observado_ate+(long)cfg.observacao*1000;
      eventos[slot]=e;
      if(e.origem.passivo==Comprador) dados.candidatos_buy++; else dados.candidatos_sell++;
      dados.ativos++; revisao++; dados.transicoes++;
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
      bool completo=m.tem_faixa && m.tem_persistencia && m.tem_temporal && m.tem_amplitude;
      if(!completo && m.bloqueios==0) CriterioAbs(m,AbTemporal,false);
      if(avanco)
        {
         janela_avaliada=q.ate; segmento_avaliado=q.segmento;
         dados.avaliacoes++;
         if(elegivel && sessao) dados.elegiveis++;
         Detectar(m,c,alvo,local,agora);
         if(m.bloqueios!=0) dados.bloqueadas++;
         for(int i=0;i<AB_MOTIVOS;i++) if((m.bloqueios&MascaraAbs(i))!=0) dados.bloqueios[i]++;
        }
      atual=m;
      desempenho.avaliacao.Somar(GetMicrosecondCount()-inicio);
     }

   void ProcessarLote(const EventoFluxo &entrada[],int n,ContinuidadeFluxo &c,bool confirmada,
                      const LacunaFluxo &lacuna,long ultimo,long primeiro,long alvo,datetime local,ulong agora)
     {
      dados.ciclos++;
      if(dados.aguarda_corte && alvo>0)
        {
         dados.corte=MathMax(dados.corte,alvo);
         dados.aguarda_corte=false;
         alteracao_qualidade=true;
        }
      if(reancorar_agregacao)
        {
         agregacao.Limpar(ultimo_publicado,dados.evidencia_id,false);
         reancorar_agregacao=false;
        }
      long segmento=n>0 ? entrada[0].segmento : c.segmento;
      if(segmento!=dados.segmento)
        {
         if(lacuna.de>0 && lacuna.ate>=lacuna.de)
            RevisarFaixa(lacuna.de,lacuna.ate,AbsInterrompida,AbMudancaSegmento,lacuna.de,local,agora);
         Interromper(AbMudancaSegmento,local,agora);
         for(int i=0;i<dados.retidos;i++) eventos[i].episodio=false;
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
      if(!c.Valida() || !Positivo(p.grade) || p.nome=="") return false;
      cfg=c; propriedades=p;
      SFlowAggregationConfig ag;
      ag.Padrao();
      ag.aquecimento=c.amostras; ag.min_volume_pct=c.classificacao; ag.min_negocios_pct=c.classificacao;
      if(!agregacao.Configurar(ag,p) || ArrayResize(registros,AB_CAPTURA)!=AB_CAPTURA ||
         ArrayResize(grupos,AB_CAPTURA)!=AB_CAPTURA || ArrayResize(eventos,c.eventos)!=c.eventos ||
         ArrayResize(correspondencias,AB_CAPTURA)!=AB_CAPTURA) return false;
      ZeroMemory(cursor); ZeroMemory(dados); ZeroMemory(desempenho); ZeroMemory(atual);
      calendario.operacional.Limpar(p.vencimento,CvdSessaoND);
      dados.geracao=1;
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
      if(e.id<=dados.evidencia_id) return;
      long anterior=dados.evidencia_id;
      dados.evidencia_id=e.id;
      if(e.id>anterior+1) SaltoEvidencias(anterior+1,e.id-1,0,c,local,agora);
      ProcessarEvidencia(e,c,local,agora);
     }
   void Reset(long mercado,datetime local,ulong agora,EncerramentoAbsorcao motivo=AbReset)
     {
      dados.corte=MathMax(dados.corte,MathMax(mercado,MathMax(dados.fronteira,dados.ultimo_negocio)));
      dados.aguarda_corte=mercado<=0;
      dados.geracao++;
      for(int i=0;i<dados.retidos;i++)
        {
         if(Pendente(eventos[i])) Desfecho(eventos[i],AbsEncerrado,0,local,agora,motivo);
         eventos[i].episodio=false;
        }
      alteracao_qualidade=true;
     }
   bool AlterarJanela(int segundos,long mercado,datetime local,ulong agora)
     {
      SAbsConfig opcoes=cfg;
      opcoes.janela=segundos;
      if(!opcoes.Valida()) return false;
      if(cfg.janela!=segundos)
        {
         Reset(mercado,local,agora,AbConfiguracao);
         cfg=opcoes;
         reg_cache=false;
        }
      return true;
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
      if(slot<0 || slot>=dados.retidos) return false;
      r=eventos[slot]; return true;
     }
   bool Ultimo(SAbsEvento &r) const
     {
      for(int i=0;i<dados.retidos;i++)
         if(eventos[i].id==proximo_evento) { r=eventos[i]; return true; }
      return false;
     }
   void Apresentado(int slot,long id,datetime local)
     {
      if(slot>=0 && slot<dados.retidos && eventos[slot].id==id && eventos[slot].visual_local==0)
         eventos[slot].visual_local=local;
     }
   long Bytes() const
     {
      return agregacao.Bytes()+(long)ArraySize(registros)*sizeof(SAbsRegistro)+
             (long)ArraySize(grupos)*sizeof(SAbsGrupo)+(long)ArraySize(correspondencias)*sizeof(SAbsOcorrencia)+
             (long)ArraySize(eventos)*sizeof(SAbsEvento)+(long)AB_LOTE*sizeof(EventoFluxo);
     }
  };

#endif
