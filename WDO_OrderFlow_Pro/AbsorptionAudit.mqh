#ifndef WDO_ABSORPTION_AUDIT_MQH
#define WDO_ABSORPTION_AUDIT_MQH

#define AB_HORIZONTES 4
#define AB_SERIES_OBSERVACAO 5
#define AB_GERACOES 64
#define AB_CONTEXTOS 128
#define AB_PERFIS 7

const int AbsHorizontes[AB_HORIZONTES]={5,10,15,30};
enum AbRearmeMotivo { RearmeND, RearmeFiltros, RearmeForaDaFaixa, RearmeContexto };
enum AbCoorte { CoorteInstancia, CoorteJanela, CoorteGeracao, CoorteContexto };
enum AbPerfil { PerfilBuy, PerfilSell, PerfilBloco, PerfilSemBloco, PerfilPersistente, PerfilDistribuido, PerfilRelacionado };

struct SAbsHorizonte
  {
   int segundos;
   long inicio,prazo,fronteira,toque,preco,primeiro_id,ultimo_id,decorrido_ms;
   long metricas_ate,minimo,maximo,ultimo_preco,negocios,tempo_contrario,tempo_continuacao;
   long exc_contraria,exc_favoravel,qualidade_msc,fronteira_fonte,metricas_revisao_msc;
   ulong disponibilizado_ms,revisado_ms;
   datetime disponibilizado_local,revisado_local,metricas_revisao_local;
   double compra,venda;
   EstadoAbsorcao estado,resultado;
   QualidadeAbsorcao qualidade,qualidade_metricas;
   EncerramentoAbsorcao motivo,motivo_metricas;
   bool tem_preco,tem_periodo,tem_ultimo,metricas_fechadas,metricas_comprometidas,
        mesmo_lote,tardia,evidencia_nd;
  };
struct SAbsSobreposicao
  {
   long anterior,episodio,tempo_ms,id_de,id_ate,ids_potenciais;
   long rearme_msc,novos_regiao;
   ulong filtros_rearme;
   AbRearmeMotivo rearme;
   bool mesmo_lado,faixas_sobrepostas,novos_disponiveis;
  };
struct SAbsEstatistica
  {
   long avaliacoes,elegiveis,bloqueadas,compradores,vendedores,relacionados;
   long bloqueios[AB_MOTIVOS];
   long estados[AB_HORIZONTES][9];
   long Total() const { return compradores+vendedores; }
   void Mover(int h,EstadoAbsorcao anterior,EstadoAbsorcao atual)
     {
      estados[h][anterior]--;
      estados[h][atual]++;
     }
   void Candidato(bool buy,bool relacionado)
     {
      if(buy) compradores++; else vendedores++;
      if(relacionado) relacionados++;
      for(int h=0;h<AB_HORIZONTES;h++) estados[h][AbsCandidato]++;
     }
   void Avaliar(bool elegivel,ulong motivos)
     {
      avaliacoes++;
      if(elegivel) elegiveis++;
      if(motivos!=0) bloqueadas++;
      for(int i=0;i<AB_MOTIVOS;i++) if((motivos&MascaraAbs(i))!=0) bloqueios[i]++;
     }
  };
struct SAbsGeracao
  {
   long id,inicio,fim;
   datetime inicio_local,fim_local;
   EncerramentoAbsorcao motivo;
   SAbsConfig parametros;
   SAbsEstatistica estatistica;
  };
struct SAbsContexto
  {
   long id,geracao,sessao,segmento;
   int janela;
   SAbsEstatistica estatistica;
  };
struct SAbsPerfis
  {
   SAbsEstatistica perfis[AB_PERFIS],maduros;
   int retidos,excluidos;
  };

bool AbsResultadoPendente(const SAbsHorizonte &h) { return h.estado==AbsCandidato; }

void AbsIntersecao(const SAbsMetricas &anterior,const SAbsMetricas &atual,SAbsSobreposicao &relacao)
  {
   ZeroMemory(relacao);
   long de=MathMax(anterior.janela.qualidade.de_exclusivo,atual.janela.qualidade.de_exclusivo);
   long ate=MathMin(anterior.janela.qualidade.ate,atual.janela.qualidade.ate);
   relacao.tempo_ms=MathMax(0,ate-de);
   long primeiro=MathMax(anterior.id_primeiro,atual.id_primeiro);
   long ultimo=MathMin(anterior.id_ultimo,atual.id_ultimo);
   if(primeiro>0 && ultimo>=primeiro)
     {
      relacao.id_de=primeiro; relacao.id_ate=ultimo;
      relacao.ids_potenciais=ultimo-primeiro+1;
     }
   relacao.mesmo_lado=anterior.passivo==atual.passivo;
   relacao.faixas_sobrepostas=SobrepoeAbs(anterior.inferior,anterior.superior,atual.inferior,atual.superior);
  }

bool AbsIntersecaoPainel(int x,int y,int raio,int esquerda,int topo,int largura,int altura)
  {
   return largura>0 && altura>0 && x+raio>=esquerda && x-raio<esquerda+largura &&
          y+raio>=topo && y-raio<topo+altura;
  }

#endif
