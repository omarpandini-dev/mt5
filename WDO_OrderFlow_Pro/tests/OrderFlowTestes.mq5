#property version "1.00"
#property description "Testes determinísticos da Etapa 03, inteiramente em memória."
#include "..\OrderFlow.mqh"

class CFonteSintetica : public CFonteTicks
  {
public:
   MqlTick fita[];
   int codigo,restantes;
   bool sem_sinc,retorno_negativo;
   CFonteSintetica() { codigo=0; restantes=0; sem_sinc=false; retorno_negativo=false; }
   void Adicionar(long ms,double vol,uint flags=TICK_FLAG_VOLUME|TICK_FLAG_BUY,double preco=5700.0)
     {
      MqlTick t={};
      t.time_msc=ms; t.time=(datetime)(ms/1000); t.last=preco; t.volume_real=vol; t.flags=flags;
      int n=ArraySize(fita);
      ArrayResize(fita,n+1); fita[n]=t;
     }
   virtual int Copiar(string ativo,long de,long ate,int limite,MqlTick &saida[],int &erro,bool &sinc)
     {
      int n=0;
      ArrayResize(saida,limite);
      for(int i=0;i<ArraySize(fita) && n<limite;i++)
         if(fita[i].time_msc>=de && fita[i].time_msc<=ate) saida[n++]=fita[i];
      erro=restantes>0 ? codigo : 0;
      if(restantes>0) restantes--;
      sinc=!sem_sinc;
      return retorno_negativo ? -1 : n;
     }
  };

int cenarios,aprovados;
ulong tempo_teste=100000;
const long T=10000000;
void Verificar(string caso,bool passou)
  {
   cenarios++;
   if(passou) aprovados++;
   PrintFormat("OF03 %02d %s | %s",cenarios,passou ? "OK" : "FALHOU",caso);
  }
void Ciclo(COrderFlowEngine &m,CFonteSintetica &f,long fim)
  {
   tempo_teste+=1000;
   m.AtualizarCom(f,fim,true,true,false,tempo_teste);
  }
void Preparar(COrderFlowEngine &m,CFonteSintetica &f,string nome="WDO-TESTE",int minutos=0,int buffer=16,int maximo=16)
  {
   ConfigFluxo c={4,maximo,2000,30000,buffer,100,minutos};
   PropriedadesFluxo p={};
   p.nome=nome; p.grade=0.5; p.ponto=0.001;
   m.Configurar(c,p);
   Ciclo(m,f,T);
  }
void Totais(COrderFlowEngine &m,CFonteSintetica &f,double compra,double venda,double outros)
  {
   Preparar(m,f);
   f.Adicionar(T+1,compra);
   f.Adicionar(T+2,venda,TICK_FLAG_SELL);
   f.Adicionar(T+3,outros,TICK_FLAG_VOLUME);
   Ciclo(m,f,T+3);
  }

void Sequencias()
  {
   COrderFlowEngine m;
   CFonteSintetica f;
   Preparar(m,f);
   for(int i=0;i<3;i++) f.Adicionar(T+1,10);
   Ciclo(m,f,T+1);
   Verificar("três registros idênticos",m.amostra.validos==3 && m.amostra.total==30);
   f.Adicionar(T+1,10); Ciclo(m,f,T+1);
   Verificar("quarto registro idêntico",m.amostra.validos==4 && m.amostra.total==40);
   Ciclo(m,f,T+1);
   Verificar("página repetida",m.amostra.validos==4 && m.amostra.total==40 && m.qualidade.reconciliados>=7);
   f.Adicionar(T+1,2.5); Ciclo(m,f,T+1); Ciclo(m,f,T+1);
   Verificar("nova ocorrência no último timestamp",m.cursor.no_ultimo==5 && m.amostra.total==42.5);
  }
void Classificacao()
  {
   COrderFlowEngine m; CFonteSintetica f;
   Preparar(m,f);
   f.Adicionar(T+1,100); f.Adicionar(T+1,80,TICK_FLAG_SELL);
   f.Adicionar(T+1,20,TICK_FLAG_BUY|TICK_FLAG_SELL); f.Adicionar(T+1,10,TICK_FLAG_VOLUME);
   Ciclo(m,f,T+1);
   Negocios d=m.amostra;
   Verificar("classificação nativa e identidade de volume",d.compras==1 && d.vendas==1 && d.ambiguos==1 &&
             d.sem_lado==1 && d.vol_compra==100 && d.vol_venda==80 && d.vol_sem_lado==30 &&
             d.total==210 && d.Delta()==20 && PctAgressor(d)==50 && MathAbs(d.VolumeClassificadoPct()-85.714286)<0.00001);
   f.Adicionar(T+2,999,TICK_FLAG_ASK); Ciclo(m,f,T+2); Ciclo(m,f,T+2);
   Verificar("cotação com Last e volume carregados",m.amostra.validos==4 && m.amostra.total==210 && m.amostra.ticks==5);
   COrderFlowEngine w,dol; CFonteSintetica fw,fd;
   Totais(w,fw,10230,16768,19); Totais(dol,fd,465,1250,45);
   Verificar("totais informados do WDO",w.amostra.total==27017 && w.amostra.Delta()==-6538);
   Verificar("totais informados do DOL",dol.amostra.total==1760 && dol.amostra.Delta()==-785 &&
             MathAbs(dol.amostra.VolumeClassificadoPct()-97.443182)<0.00001);
  }
void Recuperacao()
  {
   CFonteSintetica f;
   f.Adicionar(T-60000,10); f.Adicionar(T-60000,20); f.Adicionar(T-1,30);
   f.codigo=ERR_HISTORY_SMALL_BUFFER; f.restantes=1;
   ConfigFluxo c={4,16,2000,30000,16,100,0};
   PropriedadesFluxo p={}; p.nome="TESTE"; p.grade=0.5;
   CHistoricoFluxo h; h.Iniciar(T,c);
   for(int i=0;i<512 && h.ativo;i++) h.PassoCom(f,p,tempo_teste+=1000);
   Verificar("4407 com retorno positivo, subdivisão e quatro janelas",!h.ativo && h.janelas[0].erros4407==1 &&
             h.janelas[0].subdivisoes>0 && h.janelas[0].negocios.total==60 && h.janelas[3].registros==3 &&
             h.janelas[3].blocos_pendentes==0 && h.janelas[0].provisorios>0);
   COrderFlowEngine m; CFonteSintetica fm; Preparar(m,fm);
   fm.Adicionar(T+1,7); fm.codigo=ERR_HISTORY_TIMEOUT; fm.restantes=1; fm.sem_sinc=true; Ciclo(m,fm,T+1);
   bool parcial=m.qualidade.estado==OFSincronizando && m.amostra.total==0;
   fm.sem_sinc=false; fm.Adicionar(T+1,3); Ciclo(m,fm,T+1);
   Verificar("resposta parcial e recuperação",parcial && m.amostra.total==10 && m.qualidade.recuperacoes==1);
   fm.fita[0].volume_real=11; Ciclo(m,fm,T+1);
   bool aguardou=m.qualidade.estado==OFRecuperando && m.amostra.total==10;
   Ciclo(m,fm,T+1); Ciclo(m,fm,T+1);
   fm.Adicionar(T+2,5); Ciclo(m,fm,T+2);
   Verificar("alteração retroativa e segmentação",aguardou && m.qualidade.interrupcoes==1 && m.qualidade.divergencias==3 &&
             m.qualidade.lacuna_ate==T+1 && m.amostra.total==15);
  }
void PrecosEInstancias()
  {
   double ticks=0; long indice=0;
   Verificar("spread e grade",PontosCotacao(5618,5618.5)==0.5 && DiferencaEmTicks(5618,5618.5,0.5,ticks) &&
             ticks==1 && PontosCotacao(5618,5618.5)/0.001==500 && !IndiceDoPreco(5618.25,0.5,indice));
   COrderFlowEngine w,d; CFonteSintetica fw,fd;
   Preparar(w,fw); Preparar(d,fd,"DOL-TESTE");
   fw.Adicionar(T+1,4); fd.Adicionar(T+2,9); Ciclo(w,fw,T+1); Ciclo(d,fd,T+2);
   Verificar("isolamento por símbolo",w.amostra.total==4 && d.amostra.total==9 && w.cursor.ate==T+1 &&
             d.cursor.ate==T+2 && w.ultimo.simbolo=="WDO-TESTE" && d.ultimo.simbolo=="DOL-TESTE");
   COrderFlowEngine m; CFonteSintetica f; Preparar(m,f,"WDO-TESTE",0,2,4);
   for(int i=1;i<=6;i++) f.Adicionar(T+i,1);
   for(int i=0;i<8;i++) Ciclo(m,f,T+6);
   PosicaoConsumidor leitor={}; EventoFluxo eventos[]; EntregaFluxo info;
   int n=m.Ler(leitor,8,eventos,info);
   bool leu=n==2 && info.perda && info.mudou_segmento && eventos[0].id==5 && eventos[1].id==6;
   if(!leu) PrintFormat("OF03 detalhe 14 | n=%d perda=%d segmento=%d posição=%I64d ocupação=%d total=%g",n,info.perda,info.mudou_segmento,leitor.id,m.Ocupacao(),m.amostra.total);
   int proxima_leitura=m.Ler(leitor,8,eventos,info);
   Verificar("paginação e consumidor atrasado",leu && proxima_leitura==0 && m.amostra.total==6 && m.qualidade.interrupcoes==0);
   m.AtualizarCom(f,T+6,false,false,false,tempo_teste);
   bool desconectou=m.qualidade.estado==OFDesconectado;
   f.Adicionar(T+7,4); Ciclo(m,f,T+7); Ciclo(m,f,T+7);
   Verificar("retomada após desconexão",desconectou && m.amostra.total==10 && m.qualidade.interrupcoes==0 && m.qualidade.recuperacoes==1);
  }
void HistoricoEFinancas()
  {
   COrderFlowEngine m; CFonteSintetica f;
   f.Adicionar(T-20,5); f.Adicionar(T,3);
   Preparar(m,f,"WDO-TESTE",1);
   f.Adicionar(T,3); f.Adicionar(T+1,7);
   for(int i=0;i<8;i++) Ciclo(m,f,T+1);
   Verificar("fronteira histórica com nova ocorrência idêntica",m.historico.total==8 && m.amostra.total==10 &&
             m.amostra.validos==2 && m.Ocupacao()==4 && m.qualidade.interrupcoes==0);
   CFonteSintetica vazia; CHistoricoFluxo h;
   ConfigFluxo c={4,16,2000,30000,16,100,0}; h.Iniciar(T,c);
   for(int i=0;i<512 && h.ativo;i++) h.PassoCom(vazia,m.propriedades,tempo_teste+=1000);
   Verificar("intervalo legitimamente vazio",!h.ativo && h.janelas[3].blocos_ok>0 && h.janelas[3].blocos_pendentes==0 &&
             h.janelas[3].registros==0 && h.janelas[3].lacunas==0);
   PropriedadesFluxo d={},w={}; d.vencimento=100; d.grade=0.5; d.valor_tick=25; d.moeda_lucro="BRL"; d.moeda_tick="BRL";
   w=d; w.valor_tick=5; double eq=0;
   bool bloqueou=!ContratosEquivalentesWDO(d,w,2,eq);
   d.unidade_individual=true; w.unidade_individual=true;
   Verificar("equivalência depende de unidade identificada",bloqueou && ContratosEquivalentesWDO(d,w,2,eq) && eq==10);
  }
void Extremos()
  {
   COrderFlowEngine m; CFonteSintetica f; Preparar(m,f,"WDO-TESTE",0,8,4);
   for(int i=0;i<6;i++) f.Adicionar(T+1,1);
   f.Adicionar(T+2,7);
   for(int i=0;i<12;i++) Ciclo(m,f,T+2);
   Verificar("mais registros em 1 ms que a memória",m.amostra.total==7 && m.qualidade.interrupcoes==1 &&
             m.qualidade.lacuna_ate==T+1);
   m.NovaAmostra(); Ciclo(m,f,T+2); f.Adicionar(T+2,2); Ciclo(m,f,T+2);
   Verificar("reset sem republicação na mesma borda",m.amostra.total==2 && m.Ocupacao()==1);
   f.Adicionar(T+3,0,TICK_FLAG_VOLUME); f.fita[ArraySize(f.fita)-1].volume=3;
   f.Adicionar(T+4,50,TICK_FLAG_LAST); f.Adicionar(T+5,10,TICK_FLAG_VOLUME,5700.25);
   for(int i=0;i<5;i++) Ciclo(m,f,T+5);
   Verificar("fallback, Last isolado e preço fora da grade",m.amostra.total==5 && m.amostra.inteiro_usado==1 && m.amostra.ruins==2);
  }
void BordasAdicionais()
  {
   COrderFlowEngine m; CFonteSintetica f; Preparar(m,f);
   f.Adicionar(T+1,3); f.Adicionar(T+1,5);
   Ciclo(m,f,T+1); PosicaoConsumidor pos={}; EventoFluxo saida[]; EntregaFluxo info;
   int antigos=m.Ler(pos,4,saida,info);
   MqlTick troca=f.fita[0]; f.fita[0]=f.fita[1]; f.fita[1]=troca;
   Ciclo(m,f,T+1);
   bool reordem=StringFind(m.qualidade.motivo,"reordenação")>=0;
   troca=f.fita[0]; f.fita[0]=f.fita[1]; f.fita[1]=troca;
   f.Adicionar(T+2,2); Ciclo(m,f,T+2); // Reconsulta primeiro a faixa que divergiu.
   Ciclo(m,f,T+2); // Só agora alcança o negócio que chegou durante a recuperação.
   Verificar("reordenação transitória recuperada",antigos==2 && reordem && m.amostra.total==10 &&
             m.qualidade.recuperacoes==1 && m.qualidade.interrupcoes==0);
   f.fita[1].volume_real=15;
   for(int i=0;i<3;i++) Ciclo(m,f,T+2);
   f.Adicionar(T+3,7); Ciclo(m,f,T+3);
   int primeiro=m.Ler(pos,5,saida,info);
   bool lote_antigo=primeiro==1 && !info.mudou_segmento && saida[0].volume==2;
   int segundo=m.Ler(pos,5,saida,info);
   Verificar("entregas separadas por segmento",lote_antigo && segundo==1 && info.mudou_segmento && saida[0].volume==7);
   COrderFlowEngine parcial; CFonteSintetica fp; Preparar(parcial,fp);
   fp.Adicionar(T+1,10); fp.codigo=ERR_HISTORY_TIMEOUT; fp.restantes=1; Ciclo(parcial,fp,T+1);
   ArrayResize(fp.fita,0);
   for(int i=0;i<3;i++) Ciclo(parcial,fp,T+1);
   Verificar("desaparecimento de evidência provisória",parcial.qualidade.interrupcoes==1 && parcial.amostra.total==0);
   COrderFlowEngine cheio; CFonteSintetica fc; Preparar(cheio,fc,"WDO-TESTE",0,16,4);
   for(int i=0;i<3;i++) fc.Adicionar(T,0.5);
   Ciclo(cheio,fc,T); fc.Adicionar(T,0.5);
   fc.Adicionar(T+1,1); fc.Adicionar(T+2,1);
   for(int i=0;i<6;i++) Ciclo(cheio,fc,T+2);
   Verificar("borda cheia com sufixo legítimo",cheio.amostra.total==4 && cheio.amostra.validos==6 && cheio.qualidade.interrupcoes==0);
  }
void FalhasDeConsulta()
  {
   CFonteSintetica f; COrderFlowEngine m; Preparar(m,f);
   f.Adicionar(T+1,12); f.retorno_negativo=true; f.codigo=ERR_HISTORY_NOT_FOUND; f.restantes=1;
   Ciclo(m,f,T+1);
   bool segurou=m.amostra.total==0 && m.qualidade.pendente && m.qualidade.erros==1;
   f.retorno_negativo=false; Ciclo(m,f,T+1);
   Verificar("retorno negativo preserva cursor",segurou && m.amostra.total==12);
   ConfigFluxo c={4,4,2000,30000,16,100,0};
   CHistoricoFluxo h; CFonteSintetica concentrada;
   for(int i=0;i<7;i++) concentrada.Adicionar(T-60000,1);
   concentrada.Adicionar(T-59999,6); concentrada.Adicionar(T-1,4);
   h.Iniciar(T,c);
   for(int i=0;i<4097 && h.ativo;i++) h.PassoCom(concentrada,m.propriedades,tempo_teste+=1000);
   Verificar("histórico denso em 1 ms conserva a faixa pendente",!h.ativo && h.janelas[0].lacunas==1 &&
             h.janelas[0].blocos_pendentes==1 && h.janelas[0].falha_de==T-60000 && h.janelas[0].falha_ate==T-60000 &&
             h.janelas[0].negocios.total==10);
   CFonteSintetica esparsa; esparsa.Adicionar(T-60000,8);
   esparsa.codigo=ERR_HISTORY_TIMEOUT; esparsa.restantes=1;
   h.Iniciar(T,c); h.PassoCom(esparsa,m.propriedades,tempo_teste+=1000);
   ArrayResize(esparsa.fita,0);
   for(int i=0;i<512 && h.ativo;i++) h.PassoCom(esparsa,m.propriedades,tempo_teste+=1000);
   Verificar("histórico vazio após evidência positiva permanece parcial",!h.ativo && h.janelas[0].blocos_pendentes>0 &&
             h.janelas[0].registros==0 && h.janelas[0].provisorios>0);
  }
void OnStart()
  {
   Sequencias(); Classificacao(); Recuperacao(); PrecosEInstancias(); HistoricoEFinancas(); Extremos(); BordasAdicionais(); FalhasDeConsulta();
   PrintFormat("OF03 RESULTADO %d/%d",aprovados,cenarios);
  }

