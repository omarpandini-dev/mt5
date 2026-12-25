#ifndef WDO_DEFESAS_MQH
#define WDO_DEFESAS_MQH
#include "AbsorptionScore.mqh"

enum EstadoDefesa { DzInicial=1,DzReforcada,DzSuspensa,DzRompida,DzQualidade,DzExpirada,DzEncerrada };
string NomeDefesa(EstadoDefesa estado)
  {
   const string nomes[]={"N/D","Inicial","Reforçada","Suspensa","Rompida","Inv. qualidade","Expirada","Encerrada"};
   return estado>=DzInicial && estado<=DzEncerrada ? nomes[estado] : "N/D";
  }
struct SConfigDefesa
  {
   int distancia,largura,sem_reforco,idade,minimo,rompimento,capacidade;
   double score;
   void Padrao()
     { distancia=1; largura=3; sem_reforco=120; idade=300; minimo=2; rompimento=2; capacidade=500; score=0; }
   bool Valida() const
     {
      return distancia>=0 && distancia<=10000 && largura>=0 && largura<=16 && sem_reforco>0 && idade>0 &&
             minimo>=2 && rompimento>=1 && rompimento<=10000 && capacidade>=1 && capacidade<=500 && ClasseScore(score)>=0;
     }
  };
struct SFaixaDefesa { long inicio,baixo,alto; };
struct SDefesa
  {
   long id,sessao,fim_sessao,segmento,geracao,criada,atualizada,reforco,prazo,fim;
   string simbolo,fonte,instancia,causa;
   LadoNegocio lado;
   long baixo,alto,primeiro,ultimo,episodio,ate_id,ate_formacao,desde_referencia;
   int associados,independentes,relacionados;
   double soma,maximo,inicial,volume;
   bool volume_conhecido,conflito,prova_completa;
   EstadoDefesa estado,anterior;
   QualidadeScore qualidade;
   long reforcada_em,suspensa_em,retomada_em,notificada,ordem,toque,negocio,preco,limite,distancia,revisada,afetado;
   string revisao;
   datetime revisao_local,transicao_local;
   // Cada expansão acrescenta ao menos um tick. Largura máxima configurável 16.
   SFaixaDefesa faixa[17];
   int faixas;
   long Largura() const { return alto-baixo; }
   bool Aberta() const { return estado>=DzInicial && estado<=DzSuspensa; }
   double Media() const { return independentes>0 ? soma/independentes : EMPTY_VALUE; }
   long Idade(long fronteira) const { return MathMax(0,(Aberta() ? fronteira : fim)-criada); }
   void RegistrarFaixa(long ms)
     {
      if(faixas>=ArraySize(faixa)) return;
      faixa[faixas].inicio=ms; faixa[faixas].baixo=baixo; faixa[faixas].alto=alto; faixas++;
     }
  };
bool MelhorDefesa(long dist,long niveis,long data,long id,long d,long n,long t,long atual)
  {
   if(dist!=d) return dist<d;
   if(niveis!=n) return niveis>n;
   return data!=t ? data>t : id<atual;
  }

class CDefenseZones
  {
private:
   SConfigDefesa cfg;
   string simbolo,fonte,instancia;
   long ultimo_id,proximo_prazo,gatilho_buy,gatilho_sell;
   int abertas[500];
   bool suspenso;
   long relogio;
   void Indices()
     {
      proximo_prazo=LONG_MAX; gatilho_buy=0; gatilho_sell=LONG_MAX;
      int quantidade=0;
      for(int i=0;i<ativas;i++)
        {
         int k=abertas[i];
         if(!zonas[k].Aberta()) continue;
         abertas[quantidade++]=k;
         proximo_prazo=MathMin(proximo_prazo,MathMin(zonas[k].prazo,zonas[k].fim_sessao));
         if(zonas[k].lado==Comprador) gatilho_buy=MathMax(gatilho_buy,zonas[k].faixa[0].baixo-cfg.rompimento);
         else gatilho_sell=MathMin(gatilho_sell,zonas[k].faixa[0].alto+cfg.rompimento);
        }
      ativas=quantidade;
     }
   void Mudar(SDefesa &z,EstadoDefesa estado,long ms,string motivo)
     {
      z.anterior=z.estado; z.estado=estado; z.causa=motivo; z.atualizada=MathMax(ms,z.atualizada);
      z.transicao_local=TimeLocal(); z.notificada=MathMax(z.atualizada,relogio); z.ordem=versao+1;
      if(estado==DzSuspensa) z.suspensa_em=z.notificada;
      if(z.anterior==DzSuspensa && (estado==DzInicial || estado==DzReforcada)) z.retomada_em=z.notificada;
      if(estado==DzReforcada && z.reforcada_em==0) z.reforcada_em=z.notificada;
      if(!z.Aberta()) { z.fim=ms; z.conflito=false; }
      z.qualidade=estado==DzQualidade ? ScoreInvalidado : (estado==DzSuspensa ? ScoreComprometido : ScoreValido);
      versao++;
     }
   int Reservar()
     {
      if(n<cfg.capacidade) return n++;
      int k=-1;
      for(int i=0;i<n;i++)
         if(!zonas[i].Aberta() && (k<0 || zonas[i].fim<zonas[k].fim ||
            (zonas[i].fim==zonas[k].fim && zonas[i].id<zonas[k].id))) k=i;
      if(k<0) recusas++; else removidas++;
      return k;
     }
   int Procurar(const SAbsEvento &e)
     {
      long dist=LONG_MAX,inter=-1,recente=0,id=0;
      int k=-1;
      for(int i=0;i<ativas;i++)
        {
         int j=abertas[i];
         if(zonas[j].lado!=e.origem.passivo || zonas[j].segmento!=e.origem.janela.qualidade.segmento ||
            zonas[j].geracao!=e.geracao || zonas[j].sessao!=e.origem.sessao.inicio || zonas[j].estado==DzSuspensa ||
            e.disponivel>=zonas[j].prazo || e.disponivel<zonas[j].atualizada) continue;
         long a=e.origem.inferior,b=e.origem.superior;
         if(MathMax(b,zonas[j].alto)-MathMin(a,zonas[j].baixo)>cfg.largura) continue;
         long comum=MathMin(b,zonas[j].alto)-MathMax(a,zonas[j].baixo);
         long d=MathMax(0,-comum),p=MathMax(0,comum+1);
         if(d>cfg.distancia || !MelhorDefesa(d,p,zonas[j].criada,zonas[j].id,dist,inter,recente,id)) continue;
         dist=d; inter=p; recente=zonas[j].criada; id=zonas[j].id; k=j;
        }
      return k;
     }
   void Acrescentar(SDefesa &z,const SAbsEvento &e,SScore &s,bool nova)
     {
      SAbsMetricas m=e.origem;
      if(nova)
        {
         ZeroMemory(z);
         z.id=++criadas; z.simbolo=simbolo; z.fonte=fonte; z.instancia=instancia;
         z.lado=m.passivo; z.sessao=m.sessao.inicio; z.fim_sessao=m.sessao.fim;
         z.segmento=m.janela.qualidade.segmento; z.geracao=e.geracao; z.criada=e.disponivel;
         z.primeiro=e.id; z.inicial=s.inicial.total; z.volume_conhecido=true; z.prova_completa=true;
         z.baixo=m.inferior; z.alto=m.superior;
         z.desde_referencia=m.referencia.primeiro_fim>0 ? m.referencia.primeiro_fim-e.configuracao.janela*1000+1 : m.janela.qualidade.de_exclusivo+1;
         Mudar(z,DzInicial,e.disponivel,"Primeira formação");
        }
      bool prova=m.id_primeiro>0 && m.id_ultimo>=m.id_primeiro && m.janela.qualidade.de_exclusivo>0 &&
                 m.janela.qualidade.ate>m.janela.qualidade.de_exclusivo && e.episodio_id>0;
      s.regiao=z.id;
      z.prova_completa=z.prova_completa && prova;
      s.independente=nova || (z.prova_completa && z.ate_id>0 && z.ate_formacao>0 && z.episodio>0 &&
         e.relacao.anterior==0 && e.episodio_id==e.id && e.episodio_id!=z.episodio &&
         m.id_primeiro>z.ate_id && m.janela.qualidade.de_exclusivo>=z.ate_formacao);
      z.notificada=e.disponivel; z.ordem=versao+1;
      z.ultimo=e.id; z.associados++; z.atualizada=e.disponivel;
      z.ate_id=MathMax(z.ate_id,m.id_ultimo);
      z.ate_formacao=MathMax(z.ate_formacao,m.janela.qualidade.ate);
      if(nova || m.inferior<z.baixo || m.superior>z.alto)
        {
         z.baixo=MathMin(z.baixo,m.inferior); z.alto=MathMax(z.alto,m.superior);
         z.RegistrarFaixa(e.disponivel);
        }
      if(!s.independente) { z.relacionados++; versao++; return; }
      z.independentes++; z.episodio=e.episodio_id; z.reforco=e.disponivel;
      z.prazo=MathMin(z.criada+(long)cfg.idade*1000,z.reforco+(long)cfg.sem_reforco*1000);
      z.soma+=s.inicial.total; z.maximo=MathMax(z.maximo,s.inicial.total);
      if(Positivo(m.volume_agressor) && m.volume_agressor!=EMPTY_VALUE) z.volume+=m.volume_agressor;
      else z.volume_conhecido=false;
      if(z.independentes>=cfg.minimo && z.estado==DzInicial)
        { Mudar(z,DzReforcada,e.disponivel,"Episódios independentes"); reforcadas++; }
      versao++;
     }
public:
   SDefesa zonas[];
   int n,ativas;
   long criadas,reforcadas,recusas,removidas,versao,fronteira;
   MedicaoFluxo associacao,atualizacao,invalidacao;
   bool Configurar(const SConfigDefesa &op,string nome,string origem,string chave)
     {
      if(!op.Valida() || nome=="" || chave=="" || ArrayResize(zonas,op.capacidade)!=op.capacidade) return false;
      cfg=op; simbolo=nome; fonte=origem; instancia=chave;
      n=ativas=0; criadas=reforcadas=recusas=removidas=versao=ultimo_id=fronteira=0; suspenso=false; relogio=0;
      ZeroMemory(associacao); ZeroMemory(atualizacao); ZeroMemory(invalidacao); Indices();
      return true;
     }
   void Publicacao(long ms) { relogio=ms; }
   long Bytes() const { return (long)ArraySize(zonas)*sizeof(SDefesa)+sizeof(abertas); }
   void Conflitos()
     {
      for(int i=0;i<ativas;i++) zonas[abertas[i]].conflito=false;
      for(int i=0;i<ativas;i++)
        {
         int a=abertas[i];
         for(int j=i+1;j<ativas;j++)
           {
            int b=abertas[j];
            if(zonas[a].lado!=zonas[b].lado && zonas[a].segmento==zonas[b].segmento &&
               zonas[a].geracao==zonas[b].geracao && zonas[a].sessao==zonas[b].sessao &&
               SobrepoeAbs(zonas[a].baixo,zonas[a].alto,zonas[b].baixo,zonas[b].alto))
               zonas[a].conflito=zonas[b].conflito=true;
           }
        }
     }
   void Reindexar() { Indices(); Conflitos(); }
   bool Associar(const SAbsEvento &e,SScore &s)
     {
      if(e.id<=ultimo_id || e.id!=s.id || e.simbolo!=simbolo || s.geracao!=e.geracao) return false;
      ultimo_id=e.id;
      if(suspenso || s.qualidade!=ScoreValido || ClasseScore(s.inicial.total)<0 || e.qualidade_formacao!=AbsObservada || !e.origem.tem_faixa ||
         e.origem.inferior<=0 || e.origem.superior<e.origem.inferior || e.origem.superior-e.origem.inferior>cfg.largura ||
         e.origem.sessao.inicio<=0 || e.disponivel<e.origem.sessao.inicio || e.disponivel>=e.origem.sessao.fim || e.disponivel<e.origem.janela.qualidade.ate ||
         e.origem.janela.qualidade.segmento<=0 || e.origem.passivo==e.origem.agressor || (e.origem.passivo!=Comprador && e.origem.passivo!=Vendedor)) return false;
      ulong inicio=GetMicrosecondCount();
      int k=Procurar(e);
      bool nova=k<0;
      if(nova && s.inicial.total>=cfg.score) k=Reservar();
      if(k>=0)
        {
         if(nova) abertas[ativas++]=k;
         Acrescentar(zonas[k],e,s,nova);
         Reindexar();
        }
      associacao.Somar(GetMicrosecondCount()-inicio);
      return k>=0;
     }
   void Encerrar(long ms,string motivo,bool lacuna=false)
     {
      for(int i=0;i<ativas;i++)
        {
         int k=abertas[i];
         Mudar(zonas[k],lacuna ? DzQualidade : DzEncerrada,MathMax(ms,zonas[k].atualizada),motivo);
        }
      ativas=0; suspenso=false; Indices();
     }
   void Suspender(bool pausa,long ms)
     {
      if(suspenso==pausa) return;
      suspenso=pausa;
      for(int i=0;i<ativas;i++)
        {
         int k=abertas[i];
         Mudar(zonas[k],pausa ? DzSuspensa : (zonas[k].independentes>=cfg.minimo ? DzReforcada : DzInicial),
               MathMax(ms,zonas[k].atualizada),pausa ? "Cobertura pendente" : "Cobertura retomada");
        }
     }
   void Revisar(long id,long candidato,long de,long ate,long agora,string motivo)
     {
      ulong inicio=GetMicrosecondCount();
      bool mudou=false;
      for(int i=0;i<n;i++)
        {
         if(id>0 ? zonas[i].id!=id : !SobrepoeAbs(de,ate,zonas[i].desde_referencia,
            zonas[i].Aberta() ? MathMax(agora,zonas[i].atualizada) : zonas[i].fim)) continue;
         if(zonas[i].Aberta())
           { Mudar(zonas[i],DzQualidade,MathMax(agora,zonas[i].atualizada),motivo); mudou=true; }
         zonas[i].qualidade=ScoreInvalidado; zonas[i].revisada=agora; zonas[i].revisao_local=TimeLocal();
         zonas[i].ordem=versao+1; zonas[i].revisao=motivo; if(candidato>0) zonas[i].afetado=candidato;
         versao++;
        }
      if(mudou) Reindexar();
      invalidacao.Somar(GetMicrosecondCount()-inicio);
     }
   void Avancar(long ms)
     {
      if(suspenso || ms<=0) return;
      fronteira=MathMax(fronteira,ms);
      if(ms<proximo_prazo) return;
      for(int i=0;i<ativas;i++)
        {
         int k=abertas[i];
         long prazo=zonas[k].prazo,fim=zonas[k].fim_sessao;
         if(ms<MathMin(prazo,fim)) continue;
         if(fim<=prazo) Mudar(zonas[k],DzEncerrada,fim,"Fim da sessão");
         else Mudar(zonas[k],DzExpirada,prazo,prazo==zonas[k].criada+1000*(long)cfg.idade ? "Idade máxima" : "Sem reforço");
        }
      Reindexar();
     }
   void Negocio(const EventoFluxo &e,long estabilizada)
     {
      long ms=e.bruto.time_msc;
      if(suspenso || ms<=0 || ms>estabilizada || e.simbolo!=simbolo || e.id<=0) return;
      if(!e.valido || e.indice<=0) { Encerrar(ms,"Registro inválido",true); return; }
      Avancar(ms);
      if(e.indice>gatilho_buy && e.indice<gatilho_sell) return;
      ulong inicio=GetMicrosecondCount();
      bool mudou=false;
      for(int i=0;i<ativas;i++)
        {
         int k=abertas[i];
         if(zonas[k].segmento!=e.segmento || ms<zonas[k].criada) continue;
         int j=zonas[k].faixas-1;
         while(j>0 && zonas[k].faixa[j].inicio>ms) j--;
         bool compra=zonas[k].lado==Comprador;
         long limite=compra ? zonas[k].faixa[j].baixo : zonas[k].faixa[j].alto;
         long dist=compra ? limite-e.indice : e.indice-limite;
         if(dist<cfg.rompimento) continue;
         zonas[k].negocio=e.id; zonas[k].toque=ms; zonas[k].preco=e.indice;
         zonas[k].limite=limite; zonas[k].distancia=dist;
         Mudar(zonas[k],DzRompida,ms,"Primeiro toque adverso estabilizado");
         if(zonas[k].reforco>ms)
           {
            // O reforço já tinha sido exibido quando o toque anterior se estabilizou.
            zonas[k].qualidade=ScoreComprometido;
            zonas[k].revisada=zonas[k].notificada;
            zonas[k].revisao="Reforço posterior ao toque em estabilização";
            zonas[k].revisao_local=TimeLocal();
           }
         zonas[k].anterior=zonas[k].reforcada_em>0 && zonas[k].reforcada_em<=ms ? DzReforcada : DzInicial;
         mudou=true;
        }
      if(mudou) Reindexar();
      invalidacao.Somar(GetMicrosecondCount()-inicio);
     }
  };

// Uma única captura. O cursor regional consome apenas o anel já publicado,
// limitado pelo ID que o detector efetivamente processou.
class CCamadaScore
  {
private:
   PosicaoConsumidor cursor;
   EventoFluxo lote[];
   long eventos,perdidos,segmento,geracao,evidencia;
public:
   SScore scores[];
   CDefenseZones defesa;
   CEstatisticaScore estatistica;
   MedicaoFluxo calculo,estatisticas;
   long versao,falhas,atraso;
   bool Configurar(const SConfigDefesa &cfg,string nome,string fonte,string chave,int limite=500)
     {
      if(limite<1 || limite>500 || ArrayResize(scores,limite)!=limite || !defesa.Configurar(cfg,nome,fonte,chave)) return false;
      for(int i=0;i<limite;i++) ZeroMemory(scores[i]);
      ZeroMemory(calculo); ZeroMemory(estatisticas); ZeroMemory(cursor); estatistica.Limpar();
      eventos=perdidos=segmento=geracao=evidencia=versao=falhas=atraso=0;
      return true;
     }
   long Bytes() const
     { return defesa.Bytes()+(long)ArraySize(scores)*sizeof(SScore)+AB_LOTE*sizeof(EventoFluxo)+estatistica.Bytes(); }
   void Sincronizar(const CAbsorptionEngine &motor,const SAbsDados &d,long agora,bool conferir=false)
     {
      long total=d.candidatos_buy+d.candidatos_sell;
      if(!conferir && eventos==total) return;
      ulong inicio=GetMicrosecondCount();
      int novo=-1;
      for(int i=0;i<d.retidos && i<ArraySize(scores);i++)
        {
         SAbsEvento e;
         if(!motor.Evento(i,e)) continue;
         if(scores[i].id!=e.id) { scores[i].Formar(e); novo=i; versao++; }
         if(scores[i].Rever(e))
           {
            if(scores[i].regiao>0) defesa.Revisar(scores[i].regiao,e.id,0,0,agora,scores[i].Motivo());
            versao++;
           }
        }
      calculo.Somar(GetMicrosecondCount()-inicio);
      // O motor admite no máximo uma formação por avaliação distinta.
      if(novo>=0)
        {
         SAbsEvento e;
         if(total>eventos+1) falhas+=total-eventos-1;
         if(motor.Evento(novo,e) && e.id==scores[novo].id) defesa.Associar(e,scores[novo]);
        }
      eventos=total;
     }
   void Processar(COrderFlowEngine &origem,const CAbsorptionEngine &motor,long alvo)
     {
      ulong antes=GetMicrosecondCount();
      SAbsDados d; motor.Dados(d);
      ContinuidadeFluxo c; origem.Continuidade(c);
      long agora=MathMax(alvo,c.confirmado_ate);
      defesa.Publicacao(agora);
      bool mudou=segmento!=c.segmento || geracao!=d.geracao || perdidos!=d.perdidos;
      bool revisar=mudou || evidencia!=d.evidencia_id;
      if(mudou)
        {
         bool perda=perdidos!=d.perdidos || (segmento>0 && segmento!=c.segmento);
         defesa.Encerrar(agora,perda ? "Lacuna de segmento ou negócios" : "Geração",perda);
         segmento=c.segmento; geracao=d.geracao; perdidos=d.perdidos;
        }
      // Cobre também regiões cujos candidatos já saíram da retenção.
      for(int passo=0;passo<=OF_INCLUSOES && evidencia<d.evidencia_id;passo++)
        {
         InclusaoTardiaFluxo e;
         bool salto=false;
         bool leu=origem.ProximaInclusao(evidencia,e,salto);
         if(salto) defesa.Revisar(0,0,1,LONG_MAX,agora,"IDs de evidência indisponíveis");
         if(!leu) { evidencia=d.evidencia_id; break; }
         if(e.apos)
           {
            long de=e.de>0 ? e.de : e.msc,ate=MathMax(e.msc,e.ate);
            bool nd=de<=0 || ate<de;
            defesa.Revisar(0,0,nd ? 1 : de,nd ? LONG_MAX : ate,agora,"Inclusão tardia #"+IntegerToString(e.id));
           }
        }
      bool ok=origem.CoberturaEstabilizada() && d.segmento==c.segmento;
      defesa.Suspender(!ok,agora);
      if(defesa.ativas==0) cursor.id=d.id;
      if(ok && cursor.id<d.id)
        {
         EntregaFluxo entrega;
         int qtd=origem.Ler(cursor,(int)MathMin(AB_LOTE,d.id-cursor.id),lote,entrega);
         if(qtd<0 || entrega.perda || entrega.segmento!=segmento)
           { defesa.Encerrar(agora,"Cursor regional sem cobertura",true); falhas++; cursor.id=d.id; }
         else for(int i=0;i<qtd;i++) defesa.Negocio(lote[i],c.estabilizado_ate);
        }
      atraso=MathMax(0,d.id-cursor.id);
      if(ok && atraso==0 && d.pendentes==0) defesa.Avancar(c.estabilizado_ate);
      if(atraso>0 && d.candidatos_buy+d.candidatos_sell>eventos)
        {
         // Uma nova publicação não pode saltar registros que poderiam ter rompido as faixas.
         defesa.Encerrar(agora,"Cursor regional atrasado na publicação",true); falhas++;
         cursor.id=d.id; atraso=0;
        }
      if(atraso>0 || d.pendentes>0) defesa.Suspender(true,agora);
      defesa.atualizacao.Somar(GetMicrosecondCount()-antes);
      Sincronizar(motor,d,agora,revisar);
     }
  };
#endif
