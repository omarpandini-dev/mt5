#property version "1.06"
#property description "Testes determinísticos do fluxo e do histórico, inteiramente em memória."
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
   bool reordem=m.qualidade.reordenacoes==1 && m.qualidade.divergencias_recuperadas==1 && !m.qualidade.pendente;
   troca=f.fita[0]; f.fita[0]=f.fita[1]; f.fita[1]=troca;
   f.Adicionar(T+2,2); Ciclo(m,f,T+2); Ciclo(m,f,T+2);
   Verificar("reordenação transitória recuperada",antigos==2 && reordem && m.amostra.total==10 &&
             m.qualidade.reordenacoes==2 && m.qualidade.interrupcoes==0);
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
void Trocar(CFonteSintetica &f,int a,int b)
  {
   MqlTick tmp=f.fita[a]; f.fita[a]=f.fita[b]; f.fita[b]=tmp;
  }

void Permutacoes()
  {
   COrderFlowEngine m; CFonteSintetica f; Preparar(m,f);
   f.Adicionar(T+1,3); f.Adicionar(T+1,5); f.Adicionar(T+1,7);
   Ciclo(m,f,T+1);
   Trocar(f,0,1); Trocar(f,1,2);
   Ciclo(m,f,T+1); Ciclo(m,f,T+1);
   Verificar("permutação de três negócios no mesmo milissegundo",m.amostra.total==15 && m.Ocupacao()==3 &&
             m.qualidade.reordenacoes==1 && m.qualidade.divergencias_recuperadas==1 && !m.qualidade.pendente &&
             m.qualidade.evidencia_de==T+1 && m.qualidade.evidencia_ate==T+1);

   COrderFlowEngine d; CFonteSintetica fd; Preparar(d,fd);
   fd.Adicionar(T+1,3); fd.Adicionar(T+1,3); fd.Adicionar(T+1,7,TICK_FLAG_SELL);
   Ciclo(d,fd,T+1);
   Trocar(fd,0,2); Ciclo(d,fd,T+1);
   Verificar("reordenação conserva multiplicidade de negócios idênticos",d.amostra.vol_compra==6 && d.amostra.vol_venda==7 &&
             d.amostra.Delta()==-1 && d.Ocupacao()==3 && d.qualidade.reordenacoes==1);
   Trocar(fd,0,2); fd.Adicionar(T+1,3); Trocar(fd,0,3);
   fd.Adicionar(T+2,2);
   PosicaoConsumidor p={}; EventoFluxo eventos[]; EntregaFluxo e;
   d.Ler(p,8,eventos,e);
   for(int i=0;i<4;i++) Ciclo(d,fd,T+2);
   int novos=d.Ler(p,8,eventos,e);
   Verificar("reordenação com duplicata nova na borda e negócio no ms seguinte",d.amostra.total==18 && d.amostra.Delta()==4 &&
             d.amostra.validos==5 && d.qualidade.interrupcoes==0 && novos==2 && eventos[0].volume==3 &&
             eventos[1].volume==2 && !e.mudou_segmento && d.Ler(p,8,eventos,e)==0);

   COrderFlowEngine h; CFonteSintetica fh;
   fh.Adicionar(T,4); fh.Adicionar(T,5,TICK_FLAG_SELL); Preparar(h,fh,"WDO-TESTE",1);
   fh.Adicionar(T,4); Trocar(fh,0,1); fh.Adicionar(T+1,2);
   for(int i=0;i<8;i++) Ciclo(h,fh,T+1);
   Verificar("fronteira inicial reordenada preserva histórico e excedente ao vivo",h.historico.total==9 &&
             h.amostra.total==6 && h.Ocupacao()==4 && h.qualidade.reordenacoes==1 && h.qualidade.interrupcoes==0);
  }

void Revisoes()
  {
   COrderFlowEngine m; CFonteSintetica f; Preparar(m,f);
   f.Adicionar(T+1,20); Ciclo(m,f,T+1);
   f.fita[0].bid=5699.5; f.fita[0].ask=5700.5; Ciclo(m,f,T+1); Ciclo(m,f,T+1);
   Verificar("alteração apenas de Bid/Ask",m.amostra.total==20 && m.qualidade.metadados==1 &&
             m.qualidade.reordenacoes==0 && m.qualidade.divergencias_recuperadas==1 && m.qualidade.interrupcoes==0);
   f.fita[0].flags|=TICK_FLAG_BID|TICK_FLAG_ASK;
   f.fita[0].last+=DBL_EPSILON*5700;
   Ciclo(m,f,T+1);
   Verificar("flags de cotação e representação do mesmo preço na grade",m.qualidade.metadados==2 &&
             m.qualidade.economicas==0 && m.amostra.total==20 && m.Ocupacao()==1);
   for(int campo=0;campo<3;campo++)
     {
      MqlTick anterior=f.fita[0];
      if(campo==0) f.fita[0].last+=0.5;
      if(campo==1) f.fita[0].volume_real+=20*DBL_EPSILON;
      if(campo==2) f.fita[0].flags^=TICK_FLAG_BUY|TICK_FLAG_SELL;
      Ciclo(m,f,T+1);
      string termos[3]={"preço","volume","agressão"};
      bool detectou=m.qualidade.pendente && m.qualidade.economicas==campo+1 &&
                    StringFind(m.qualidade.motivo,termos[campo])>=0 && m.amostra.total==20 && m.Ocupacao()==1;
      f.fita[0]=anterior;
      Ciclo(m,f,T+1);
      Verificar("revisão transitória de "+termos[campo],detectou && m.qualidade.divergencias_recuperadas==3+campo &&
                m.qualidade.interrupcoes==0 && m.amostra.Delta()==20 && m.Ocupacao()==1);
     }

   f.Adicionar(T+2,2,TICK_FLAG_SELL); Ciclo(m,f,T+2);
   f.fita[0].last=5701.0; f.Adicionar(T+3,9);
   for(int i=0;i<3;i++) Ciclo(m,f,T+3);
   LacunaFluxo lacuna;
   bool registrou=m.LacunaDoSegmento(m.qualidade.segmento,lacuna);
   Verificar("revisão econômica persistente conserva os limites e a contagem observada",registrou &&
             lacuna.de==T+1 && lacuna.ate==T+2 && lacuna.evidencia_de==T+1 && lacuna.evidencia_ate==T+1 &&
             lacuna.registros==1 && StringFind(lacuna.motivo,"preço")>=0 && m.qualidade.persistentes==1 &&
             m.qualidade.interrupcoes==1 && m.amostra.total==22);
   Ciclo(m,f,T+3); Ciclo(m,f,T+3);
   Verificar("novo segmento conserva totais e publica o sufixo uma vez",m.amostra.total==31 && m.amostra.Delta()==27 &&
             m.amostra.validos==3 && m.Ocupacao()==3 && m.qualidade.interrupcoes==1);
  }

void ConsultasParciais()
  {
   COrderFlowEngine m; CFonteSintetica f; Preparar(m,f);
   f.Adicionar(T+1,4); f.Adicionar(T+1,5); f.Adicionar(T+2,6);
   Ciclo(m,f,T+2);
   MqlTick ausente=f.fita[1]; f.fita[1]=f.fita[2]; ArrayResize(f.fita,2);
   Ciclo(m,f,T+2);
   bool provisoria=m.qualidade.incompletas==1 && m.qualidade.pendente && m.qualidade.erros==0 && m.amostra.total==15;
   ArrayResize(f.fita,3); f.fita[2]=f.fita[1]; f.fita[1]=f.fita[0]; f.fita[0]=ausente;
   f.Adicionar(T+2,2); f.Adicionar(T+3,3);
   Ciclo(m,f,T+3); Ciclo(m,f,T+3); Ciclo(m,f,T+3);
   Verificar("retorno curto sem erro recuperado com reordenação e avanço",provisoria && m.amostra.total==20 &&
             m.amostra.validos==5 && m.Ocupacao()==5 && m.qualidade.recuperacoes==1 &&
             m.qualidade.interrupcoes==0 && m.qualidade.reordenacoes==1);

   COrderFlowEngine positivo; CFonteSintetica fp; Preparar(positivo,fp);
   fp.Adicionar(T+1,7); fp.Adicionar(T+1,3);
   fp.restantes=1; fp.codigo=ERR_HISTORY_TIMEOUT; Ciclo(positivo,fp,T+1);
   Trocar(fp,0,1); fp.Adicionar(T+1,2); Ciclo(positivo,fp,T+1); Ciclo(positivo,fp,T+1);
   Verificar("evidência provisória positiva aceita permutação com sufixo",positivo.amostra.total==12 && positivo.Ocupacao()==3 &&
             positivo.qualidade.incompletas==1 && positivo.qualidade.reordenacoes==1 && positivo.qualidade.interrupcoes==0);

   COrderFlowEngine antigo; CFonteSintetica fa; Preparar(antigo,fa);
   fa.Adicionar(T+1,10); Ciclo(antigo,fa,T+1);
   fa.fita[0].volume_real=100; fa.Adicionar(T+2,8); fa.restantes=1; fa.codigo=ERR_HISTORY_TIMEOUT;
   Ciclo(antigo,fa,T+2);
   fa.fita[0].volume_real=10; Ciclo(antigo,fa,T+2);
   Verificar("retorno provisório conflitante cede à borda já publicada",antigo.amostra.total==18 &&
             antigo.qualidade.recuperacoes==1 && antigo.qualidade.interrupcoes==0 && antigo.Ocupacao()==2);

   antigo.NovaAmostra(); Ciclo(antigo,fa,T+2);
   fa.Adicionar(T+2,8); Ciclo(antigo,fa,T+2);
   Verificar("RESET limpa diagnóstico e preserva apenas excedente da nova borda",antigo.amostra.total==8 &&
             antigo.qualidade.incompletas==0 && antigo.qualidade.recuperacoes==0 && antigo.qualidade.divergencias==0 &&
             antigo.qualidade.consultas==2 && antigo.qualidade.nativa.vezes==2 && antigo.Ocupacao()==1);
  }

void Duracoes()
  {
   TemposAmostraFluxo t={};
   t.Reiniciar(1000,true,false);
   t.Observar(1100,true,true);
   t.Observar(1400,false,false);
   t.Observar(1700,true,false);
   t.Observar(1800,true,true);
   t.segmento=1900;
   Verificar("durações monotônicas por estado e segmento",t.Total(2000)==1000 && t.Segmento(2000)==100 &&
             t.Ativo(2000)==500 && t.Desconectado(2000)==300);
   t.Reiniciar(2000,false,true);
   t.Observar(2080,true,true);
   Verificar("RESET de durações começa no estado atual e exclui tempo prévio",t.Total(2100)==100 &&
             t.Segmento(2100)==100 && t.Ativo(2100)==20 && t.Desconectado(2100)==80);
  }

void LimitesDeConciliacao()
  {
   COrderFlowEngine m; CFonteSintetica f; Preparar(m,f);
   f.Adicionar(T+1,4); f.Adicionar(T+3,5); Ciclo(m,f,T+3);
   f.Adicionar(T+2,99); Trocar(f,1,2); Ciclo(m,f,T+3);
   bool reteve=m.qualidade.pendente && m.qualidade.economicas==1 && m.amostra.total==9 &&
               StringFind(m.qualidade.motivo,"milissegundo já encerrado")>=0;
   Trocar(f,1,2); ArrayResize(f.fita,2); Ciclo(m,f,T+3);
   Verificar("inserção tardia em milissegundo fechado exige confirmação",reteve && m.amostra.total==9 &&
             m.qualidade.divergencias_recuperadas==1 && m.qualidade.interrupcoes==0);

   Trocar(f,0,1); Ciclo(m,f,T+3);
   reteve=m.qualidade.pendente && StringFind(m.qualidade.motivo,"ordem entre milissegundos")>=0;
   Trocar(f,0,1); Ciclo(m,f,T+3);
   Verificar("inversão entre milissegundos permanece divergência temporal",reteve && m.qualidade.reordenacoes==0 &&
             m.qualidade.incompletas==1 && m.qualidade.divergencias_recuperadas==2 && m.Ocupacao()==2);

   f.fita[1].volume_real=15;
   ulong inicio=tempo_teste+1000;
   long chamadas=m.qualidade.consultas;
   m.AtualizarCom(f,T+3,true,true,false,inicio);
   m.AtualizarCom(f,T+3,true,true,false,inicio+49);
   bool aguardou=m.qualidade.consultas==chamadas+1 && m.qualidade.interrupcoes==0;
   m.AtualizarCom(f,T+3,true,true,false,inicio+50);
   m.AtualizarCom(f,T+3,true,true,false,inicio+199);
   aguardou&=m.qualidade.consultas==chamadas+2 && m.qualidade.interrupcoes==0;
   m.AtualizarCom(f,T+3,true,true,false,inicio+200);
   Verificar("retentativas temporizadas preservam totais até a terceira leitura",aguardou &&
             m.qualidade.consultas==chamadas+3 && m.qualidade.interrupcoes==1 && m.amostra.total==9);

   COrderFlowEngine d; CFonteSintetica fd; Preparar(d,fd,"WDO-TESTE",0,1024,1024);
   for(int i=0;i<768;i++) fd.Adicionar(T+1,1+i%3);
   for(int i=0;i<12;i++) Ciclo(d,fd,T+1);
   for(int i=0;i<384;i++) Trocar(fd,i,767-i);
   fd.Adicionar(T+1,2); Ciclo(d,fd,T+1); Ciclo(d,fd,T+1);
   Verificar("grupo denso permutado conserva todas as ocorrências e um excedente",d.amostra.validos==769 &&
             d.amostra.total==1538 && d.Ocupacao()==769 && d.qualidade.reordenacoes==1 &&
             d.qualidade.interrupcoes==0 && d.qualidade.nativa.vezes==d.qualidade.consultas);
  }

class CFonteHistoricoTeste : public CFonteSintetica
  {
public:
   int chamadas,ultimo_limite;
   long inicios[OF_HIST_CHAMADAS],fins[OF_HIST_CHAMADAS];
   bool copiar_adiante,destino_dinamico;
   CFonteHistoricoTeste() { chamadas=0; ultimo_limite=0; copiar_adiante=false; destino_dinamico=false; }
   virtual int Copiar(string ativo,long de,long ate,int limite,MqlTick &saida[],int &erro,bool &sinc)
     {
      inicios[chamadas]=de; fins[chamadas++]=ate; ultimo_limite=limite;
      destino_dinamico=ArrayIsDynamic(saida);
      return CFonteSintetica::Copiar(ativo,de,copiar_adiante ? LONG_MAX : ate,limite,saida,erro,sinc);
     }
  };

void CompletarHistorico(CHistoricoFluxo &h,CFonteTicks &f,const PropriedadesFluxo &p)
  {
   for(int i=0;i<2300 && h.ativo;i++) h.PassoCom(f,p,tempo_teste+=50);
  }

void ConsultasHistoricas032()
  {
   const long de=T-60000,ate=T-1;
   ConfigFluxo c={4,4,2000,30000,16,100,0};
   PropriedadesFluxo p={}; p.nome="TESTE"; p.grade=0.5;
   CFonteIntervalo estatica;
   CFonteHistoricoTeste dinamica;
   CHistoricoFluxo h;
   MqlTick dados[];
   ConsultaFluxo resposta;
   for(int i=0;i<=4;i++) dinamica.Adicionar(de+i,1);
   dinamica.codigo=ERR_HISTORY_SMALL_BUFFER; dinamica.restantes=1;
   dinamica.Consultar(p.nome,de,ate,4,dados,resposta);
   Verificar("destino estático e insuficiência de transporte",estatica.CapacidadeNativa()==32769 && !estatica.DestinoDinamico() &&
             resposta.erro==ERR_HISTORY_SMALL_BUFFER && resposta.recebidos==5 && !resposta.Integra());

   dinamica.copiar_adiante=true;
   dinamica.Consultar(p.nome,de,de+2,4,dados,resposta);
   Verificar("array histórico dinâmico com limite nativo e recorte inclusivo",dinamica.destino_dinamico &&
             dinamica.ultimo_limite==5 && resposta.total_nativo==5 && resposta.n==3 && resposta.Integra());

   CFonteHistoricoTeste densa;
   for(int i=0;i<8;i++) densa.Adicionar(de+i*3000,1);
   h.Iniciar(T,c); CompletarHistorico(h,densa,p);
   Verificar("subdivisão progride por fronteira da sentinela",densa.inicios[0]==de && densa.fins[0]==de+29999 &&
             densa.fins[1]==de+11999 && densa.inicios[2]==de+12000 &&
             h.janelas[3].registros==8 && h.janelas[3].blocos_pendentes==0);

   CFonteHistoricoTeste estagnada;
   estagnada.codigo=ERR_HISTORY_SMALL_BUFFER; estagnada.restantes=12;
   h.Iniciar(T,c); CompletarHistorico(h,estagnada,p);
   Verificar("4407 vazio em faixas repetidas termina sem cascata",h.janelas[0].subdivisoes==0 && h.janelas[0].lacunas==2 &&
             h.janelas[0].tentativas==6 && h.janelas[0].registros==0 && estagnada.fins[0]==estagnada.fins[2]);

   CFonteHistoricoTeste um_ms;
   for(int i=0;i<6;i++) um_ms.Adicionar(de,1);
   um_ms.Adicionar(de+1,4);
   h.Iniciar(T,c); CompletarHistorico(h,um_ms,p);
   Verificar("um milissegundo saturado isola sua lacuna e preserva o próximo",um_ms.inicios[1]==de && um_ms.fins[1]==de &&
             um_ms.inicios[2]==de+1 && h.janelas[0].lacunas==1 && h.janelas[0].negocios.total==4 &&
             h.janelas[0].falha_de==de && h.janelas[0].falha_ate==de);

   CFonteHistoricoTeste temporaria;
   temporaria.codigo=ERR_HISTORY_TIMEOUT; temporaria.restantes=3;
   h.Iniciar(T,c); h.PassoCom(temporaria,p,tempo_teste+=50);
   h.PassoCom(temporaria,p,tempo_teste+249);
   bool aguardou=temporaria.chamadas==1;
   h.PassoCom(temporaria,p,tempo_teste+=250);
   h.PassoCom(temporaria,p,tempo_teste+=250);
   h.PassoCom(temporaria,p,tempo_teste+=50);
   Verificar("limite de três tentativas é próprio de cada faixa",aguardou && h.janelas[0].tentativas==3 &&
             temporaria.inicios[0]==temporaria.inicios[2] && temporaria.inicios[3]>temporaria.fins[2] &&
             h.janelas[0].lacunas==1 && h.janelas[0].blocos_ok==1);

   CFonteHistoricoTeste parcial;
   parcial.Adicionar(de,5); parcial.codigo=ERR_HISTORY_SMALL_BUFFER; parcial.restantes=1;
   h.Iniciar(T,c); h.PassoCom(parcial,p,tempo_teste+=50);
   bool retido=h.consulta.erro==ERR_HISTORY_SMALL_BUFFER && h.consulta.n==1 && h.janelas[0].registros==0;
   CompletarHistorico(h,parcial,p);
   Verificar("retorno positivo com 4407 fica provisório até confirmação",retido && h.janelas[0].provisorios==1 &&
             h.janelas[0].registros==1 && h.janelas[0].negocios.total==5 && h.janelas[0].blocos_pendentes==0);

   CFonteHistoricoTeste bordas;
   for(int i=0;i<2;i++) { bordas.Adicionar(de+29999,2); bordas.Adicionar(de+29999,2); }
   for(int i=0;i<4;i++) bordas.Adicionar(de+30000,2);
   bordas.copiar_adiante=true;
   h.Iniciar(T,c); CompletarHistorico(h,bordas,p);
   Verificar("ocorrências idênticas preservadas nos dois lados da fronteira",h.janelas[0].registros==8 &&
             h.janelas[0].negocios.total==16 && h.janelas[3].registros==8 && bordas.inicios[1]==bordas.fins[0]+1);

   COrderFlowEngine m; CFonteSintetica f;
   Preparar(m,f); f.Adicionar(T+1,8); Ciclo(m,f,T+1);
   CursorFluxo cursor=m.cursor;
   long consultas=m.qualidade.consultas,segmento=m.qualidade.segmento;
   h.Iniciar(T,c); CompletarHistorico(h,bordas,p);
   Verificar("consulta histórica preserva cursor, consultas e segmento ao vivo",m.cursor.de==cursor.de &&
             m.cursor.ate==cursor.ate && m.cursor.no_ultimo==cursor.no_ultimo &&
             m.qualidade.consultas==consultas && m.qualidade.segmento==segmento);
   f.Adicionar(T+1,8); Ciclo(m,f,T+1);
   Verificar("acumulados persistem após histórico e aceitam só o excedente novo",m.amostra.total==16 &&
             m.amostra.validos==2 && m.Ocupacao()==2 && m.historico.total==0 && h.janelas[0].negocios.total==16);
  }

void Continuidade032()
  {
   COrderFlowEngine m; CFonteSintetica f;
   Preparar(m,f); f.Adicionar(T+1,3); f.Adicionar(T+3,5); Ciclo(m,f,T+3); Ciclo(m,f,T+3);
   long segmento=m.qualidade.segmento;
   bool janela_ok=m.JanelaAtualConfirmada(T+1,T+3,segmento);
   f.Adicionar(T+2,7); Trocar(f,1,2); Ciclo(m,f,T+3);
   ContinuidadeFluxo estado;
   m.Continuidade(estado);
   Verificar("inclusão tardia expõe a faixa pendente e preserva o total",janela_ok && estado.pendente_de==T+2 &&
             !estado.confirmado && m.qualidade.inclusoes_tardias==1 && m.qualidade.correcoes_potenciais==0 &&
             m.amostra.total==8 && m.qualidade.segmento==segmento);
   Trocar(f,1,2); ArrayResize(f.fita,2); Ciclo(m,f,T+3);
   Verificar("desaparecimento do excedente recupera o episódio",m.qualidade.divergencias_recuperadas==1 &&
             m.qualidade.interrupcoes==0 && m.JanelaAtualConfirmada(T+1,T+3,segmento));

   f.fita[0].bid=5699; Ciclo(m,f,T+3);
   Verificar("metadados alterados preservam o segmento",m.qualidade.metadados==1 && m.qualidade.correcoes_potenciais==0 &&
             m.amostra.total==8 && m.qualidade.segmento==segmento);

   f.fita[0].volume_real=13;
   Ciclo(m,f,T+3); Ciclo(m,f,T+3); Ciclo(m,f,T+3);
   LacunaFluxo lacuna;
   bool tem_lacuna=m.LacunaDoSegmento(segmento+1,lacuna);
   Verificar("alteração econômica persistente distingue ausente e adicional",tem_lacuna && lacuna.ausentes==1 &&
             lacuna.incluidos==1 && m.qualidade.correcoes_potenciais==3 && m.qualidade.persistentes==1 && m.amostra.total==8);

   m.Continuidade(estado);
   Verificar("transição informa início de mercado e detecção monotônica",estado.segmento==segmento+1 &&
             estado.inicio_msc==T+4 && estado.inicio_ms==lacuna.detectada_ms && estado.lacunas_anteriores && !estado.confirmado);
   f.Adicionar(T+4,9); Ciclo(m,f,T+4); Ciclo(m,f,T+4);
   Verificar("janelas posteriores aquecem sem atravessar a lacuna",m.amostra.total==17 &&
             m.JanelaAtualConfirmada(T+4,T+4,segmento+1) && !m.JanelaAtualConfirmada(T+1,T+4,segmento+1) &&
             !m.JanelaAtualConfirmada(T+4,T+4,segmento));

   CFonteHistoricoTeste f_hist;
   f_hist.Adicionar(T-25,4); f_hist.Adicionar(T-25,4); f_hist.Adicionar(T-25,8,TICK_FLAG_SELL);
   f_hist.Adicionar(T-23,6,TICK_FLAG_VOLUME); f_hist.Adicionar(T-21,5);
   MqlTick a[],b[];
   ConsultaFluxo ra,rb;
   f_hist.Consultar("TESTE",T-25,T-20,16,a,ra);
   Trocar(f_hist,0,2);
   f_hist.fita[0].bid=5699;
   f_hist.fita[4].volume_real=10;
   f_hist.Adicionar(T-21,6);
   f_hist.Consultar("TESTE",T-25,T-20,16,b,rb);
   CConciliadorFluxo conciliador;
   ComparacaoLeiturasFluxo dif;
   bool memoria=conciliador.Preparar(17,0.5);
   CompararLeituras(conciliador,a,0,ra.n,b,0,rb.n,dif);
   Verificar("consultas idênticas a intervalo fechado comparam multiplicidade e metadados",memoria && ra.Integra() && rb.Integra() &&
             f_hist.inicios[0]==f_hist.inicios[1] && f_hist.fins[0]==f_hist.fins[1] && dif.ausentes==1 && dif.incluidos==2 &&
             dif.grupos_multiplicidade==1 && dif.grupos_economicos==1 && dif.grupos_metadados==1 && dif.metadados==1);
  }

void LimitesHistoricos032()
  {
   ConfigFluxo c={2,4,2000,1,16,100,0};
   PropriedadesFluxo p={}; p.nome="TESTE"; p.grade=0.5;
   CHistoricoFluxo h;
   CFonteHistoricoTeste f;
   long de=T-60000;
   for(int i=0;i<OF_HIST_CHAMADAS+1;i++) f.Adicionar(de+i,1);
   h.Iniciar(T,c); CompletarHistorico(h,f,p);
   Verificar("teto de consultas preserva a faixa que ficou sem verificação",!h.ativo && h.chamadas==OF_HIST_CHAMADAS &&
             h.janelas[0].blocos_ok==OF_HIST_CHAMADAS && h.janelas[0].blocos_pendentes>0 &&
             h.janelas[0].falha_de==de+OF_HIST_CHAMADAS && h.janelas[0].falha_ate==T-1);

   CFonteHistoricoTeste vazia;
   h.Iniciar(T,c); h.PassoCom(vazia,p,tempo_teste+=50);
   h.PassoCom(vazia,p,tempo_teste+=OF_HIST_DURACAO_MS);
   Verificar("teto de duração interrompe a avaliação sem nova consulta",!h.ativo && h.chamadas==1 &&
             h.janelas[0].falha_de==de+1 && StringFind(h.janelas[0].motivo_falha,"duração")>=0);

   h.Iniciar(3600000,c); h.PassoCom(vazia,p,tempo_teste+=50);
   Verificar("intervalo inválido termina sem chamar a fonte",!h.ativo && h.chamadas==0 &&
             h.janelas[3].erro_outro==ERR_INVALID_PARAMETER && h.janelas[3].blocos_pendentes>0);

   c.bloco_ms=30000; c.inicial=4;
   CFonteHistoricoTeste parcial;
   parcial.Adicionar(de,2); parcial.Adicionar(de,5); parcial.Adicionar(de,2);
   parcial.codigo=ERR_HISTORY_TIMEOUT; parcial.restantes=1;
   h.Iniciar(T,c); h.PassoCom(parcial,p,tempo_teste+=50);
   Trocar(parcial,0,1); parcial.fita[0].ask=5700.5;
   CompletarHistorico(h,parcial,p);
   Verificar("histórico recupera testemunha reordenada por multiplicidade",h.janelas[0].tentativas==1 &&
             h.janelas[0].registros==3 && h.janelas[0].negocios.total==9 && h.janelas[0].blocos_pendentes==0);

   c.inicial=2;
   CFonteHistoricoTeste denso;
   for(int i=0;i<4;i++) denso.Adicionar(de,1);
   denso.Adicionar(de+1,7);
   h.Iniciar(T,c); CompletarHistorico(h,denso,p);
   Verificar("página maior recupera grupo denso em um único milissegundo",denso.inicios[1]==de && denso.fins[1]==de &&
             denso.inicios[2]==de && denso.fins[2]==de && h.janelas[0].subdivisoes==1 &&
             h.janelas[0].registros==5 && h.janelas[0].negocios.total==11 && h.janelas[0].lacunas==0);

   MedicaoFluxo duracoes={};
   for(int i=0;i<95;i++) duracoes.Somar(130);
   for(int i=0;i<4;i++) duracoes.Somar(830);
   duracoes.Somar(1700);
   Verificar("média, pico e tetos dos percentis usam a mesma amostra",duracoes.Media()==173.7 &&
             duracoes.pico==1700 && duracoes.TetoPercentil(95)==250 && duracoes.TetoPercentil(99)==1000);
  }

void Preparar033(COrderFlowEngine &fluxo,CFonteSintetica &fonte,int espera=500,int buffer=16,int maximo=16)
  {
   ConfigFluxo cfg={8,maximo,2000,30000,buffer,100,0,espera};
   cfg.inicial=MathMin(cfg.inicial,maximo);
   PropriedadesFluxo p={}; p.nome="WDO-TESTE"; p.grade=0.5;
   fluxo.Configurar(cfg,p);
   fluxo.AtualizarCom(fonte,T,true,true,false,1000);
  }

void LerEm033(COrderFlowEngine &fluxo,CFonteSintetica &fonte,int ms,long alvo=0,bool online=true,
              bool sincronismo=true,bool fechado=false)
  {
   fluxo.AtualizarCom(fonte,alvo==0 ? T+3 : alvo,online,sincronismo,fechado,1000+ms);
  }

bool SaldoProvisorio033(const COrderFlowEngine &fluxo,long quantidade,double volume)
  {
   long n;
   double v;
   fluxo.TotaisProvisorios(n,v);
   return n==quantidade && v==volume;
  }

void Inclusoes033()
  {
   COrderFlowEngine m; CFonteSintetica f;
   Preparar033(m,f);
   f.Adicionar(T+1,2); f.Adicionar(T+3,5,TICK_FLAG_SELL);
   LerEm033(m,f,50);
   f.Adicionar(T+1,2); Trocar(f,1,2);
   LerEm033(m,f,150);
   EventoFluxo eventos[];
   InclusaoTardiaFluxo evid;
   long id=0,de,ate;
   bool perda;
   bool leu=m.ProximaInclusao(id,evid,perda);
   Verificar("inclusão idêntica antes da estabilização entra só no saldo provisório",
             m.FaixaProvisoria(de,ate) && de==T && ate==T+3 && SaldoProvisorio033(m,3,9) &&
             m.amostra.total==0 && m.estabilizacao.antes==1 && m.estabilizacao.reconciliadas==0 &&
             m.LerProvisorios(1,1,eventos)==1 && eventos[0].bruto.time_msc==T+1 && eventos[0].id==0 &&
             leu && !perda && evid.msc==T+1 && evid.de==T+1 && evid.ate==T+1 &&
             evid.adicionais==1 && evid.volume==2 && !evid.apos && evid.tem_primeiro &&
             evid.primeiro_ms==1050 && evid.identificado_ms==1150 && !evid.tem_publicacao);
   LerEm033(m,f,200);
   Verificar("reconsulta provisória preserva a multiplicidade sem repetir a inclusão",
             !m.ProximaInclusao(id,evid,perda) && m.estabilizacao.antes==1 && SaldoProvisorio033(m,3,9));
   f.Adicionar(T+1,3); Trocar(f,2,3);
   LerEm033(m,f,300);
   Verificar("múltiplas inclusões no mesmo timestamp preservam a primeira observação",
             m.ProximaInclusao(id,evid,perda) && id==2 && evid.primeiro_ms==1050 &&
             evid.identificado_ms==1300 && evid.volume==3 && m.estabilizacao.antes==2 && SaldoProvisorio033(m,4,12));
   LerEm033(m,f,549);
   bool ainda_provisorio=m.amostra.validos==0;
   LerEm033(m,f,550);
   PosicaoConsumidor pos={};
   EntregaFluxo entrega;
   int n=m.Ler(pos,16,eventos,entrega);
   Verificar("timer libera sem novos negócios e conserva agressão e IDs na ordem",
             ainda_provisorio && n==4 && !entrega.perda && eventos[0].id==1 && eventos[3].id==4 &&
             eventos[0].bruto.time_msc==T+1 && eventos[1].bruto.time_msc==T+1 &&
             eventos[3].bruto.time_msc==T+3 && eventos[3].lado==Vendedor &&
             eventos[0].observado_ms==1050 && eventos[0].publicado_ms==1550 &&
             m.amostra.vol_compra==7 && m.amostra.vol_venda==5 && SaldoProvisorio033(m,0,0) &&
             m.estabilizacao.reconciliadas==2 && m.estabilizacao.tempo_publicacao.amostras==4 &&
             m.estabilizacao.tempo_publicacao.Media()==412.5 && m.qualidade.interrupcoes==0);
   id=0;
   bool primeira_datada=m.ProximaInclusao(id,evid,perda) && evid.tem_publicacao && evid.publicado_ms==1550;
   Verificar("observações anteriores recebem o momento real da publicação enquanto retidas",
             primeira_datada && m.ProximaInclusao(id,evid,perda) && evid.tem_publicacao && evid.publicado_ms==1550 &&
             m.estabilizacao.desde_observacao.Media()==175 && m.estabilizacao.desde_publicacao.amostras==0);

   f.Adicionar(T+3,5,TICK_FLAG_SELL);
   long segmento=m.qualidade.segmento;
   LerEm033(m,f,700);
   ContinuidadeFluxo c;
   m.Continuidade(c);
   Verificar("inclusão após publicação na borda expõe evidência sem republicar nem alterar volume",
             c.pendente_de==T+3 && !c.confirmado && m.ProximaInclusao(id,evid,perda) && evid.apos &&
             evid.tem_publicacao && evid.publicado_ms==1550 && evid.identificado_ms==1700 &&
             evid.volume==5 && m.estabilizacao.desde_publicacao.Media()==150 &&
             m.amostra.total==12 && m.Ler(pos,16,eventos,entrega)==0);
   LerEm033(m,f,750); LerEm033(m,f,900);
   LacunaFluxo lacuna;
   Verificar("três releituras pós-publicação abrem um segmento com um único excedente medido",
             !m.ProximaInclusao(id,evid,perda) && m.estabilizacao.apos==1 && m.qualidade.inclusoes_tardias==3 &&
             m.LacunaDoSegmento(segmento+1,lacuna) && lacuna.ausentes==0 && lacuna.incluidos==1 &&
             lacuna.detectada_ms==1900 && m.amostra.total==12);

   COrderFlowEngine vazio; CFonteSintetica lacuna_f;
   Preparar033(vazio,lacuna_f);
   lacuna_f.Adicionar(T+1,2); lacuna_f.Adicionar(T+3,4);
   LerEm033(vazio,lacuna_f,50);
   lacuna_f.Adicionar(T+2,3); Trocar(lacuna_f,1,2);
   LerEm033(vazio,lacuna_f,400); LerEm033(vazio,lacuna_f,550);
   Verificar("timestamp novo dentro de faixa provisória aquece antes de liberar o sufixo",
             vazio.amostra.total==2 && SaldoProvisorio033(vazio,2,7) && vazio.estabilizacao.sem_medicao==1 &&
             vazio.UltimaInclusao(evid) && !evid.tem_primeiro && vazio.FaixaProvisoria(de,ate) && de==T+2);
   LerEm033(vazio,lacuna_f,900);
   Verificar("timestamp inserido em recorte antes vazio libera sem duplicar o prefixo",
             vazio.amostra.total==9 && vazio.estabilizacao.reconciliadas==1 && vazio.qualidade.interrupcoes==0);
  }

void FalhasEstabilizacao033()
  {
   COrderFlowEngine m; CFonteSintetica f;
   Preparar033(m,f);
   f.Adicionar(T+1,2); f.Adicionar(T+3,5);
   LerEm033(m,f,50);
   f.codigo=ERR_HISTORY_TIMEOUT; f.restantes=1;
   LerEm033(m,f,550);
   Verificar("timeout ao vencer a janela impede publicar negócios provisórios",m.amostra.validos==0 &&
             SaldoProvisorio033(m,2,7) && m.qualidade.incompletas==1);
   LerEm033(m,f,600);
   Verificar("consulta íntegra após timeout libera os negócios uma vez",m.amostra.total==7 &&
             m.amostra.validos==2 && m.qualidade.recuperacoes==1 && SaldoProvisorio033(m,0,0));

   COrderFlowEngine primeira; CFonteSintetica parcial_inicial;
   Preparar033(primeira,parcial_inicial);
   parcial_inicial.Adicionar(T+3,2);
   parcial_inicial.codigo=ERR_HISTORY_TIMEOUT; parcial_inicial.restantes=1;
   LerEm033(primeira,parcial_inicial,50);
   LerEm033(primeira,parcial_inicial,100);
   parcial_inicial.Adicionar(T+3,2); LerEm033(primeira,parcial_inicial,200);
   InclusaoTardiaFluxo evid;
   Verificar("primeira observação retida em retorno parcial mede o atraso sem acelerar a cobertura",
             primeira.UltimaInclusao(evid) && evid.primeiro_ms==1050 && evid.identificado_ms==1200 &&
             primeira.estabilizacao.desde_observacao.Media()==150 && primeira.amostra.total==0);

   COrderFlowEngine mudou; CFonteSintetica alteracao;
   Preparar033(mudou,alteracao); alteracao.Adicionar(T+1,2); alteracao.Adicionar(T+3,5);
   LerEm033(mudou,alteracao,50);
   alteracao.fita[1].volume_real=15;
   LerEm033(mudou,alteracao,550); LerEm033(mudou,alteracao,600); LerEm033(mudou,alteracao,750);
   LacunaFluxo lacuna;
   Verificar("substituição econômica dos provisórios invalida a faixa inteira após três consultas",
             mudou.LacunaDoSegmento(mudou.qualidade.segmento,lacuna) && lacuna.ausentes==1 &&
             lacuna.incluidos==1 && lacuna.de==T && lacuna.ate==T+3 &&
             mudou.amostra.validos==0 && SaldoProvisorio033(mudou,0,0) && mudou.estabilizacao.antes==0);

   COrderFlowEngine sumiu; CFonteSintetica ausencia;
   Preparar033(sumiu,ausencia); ausencia.Adicionar(T+1,2); ausencia.Adicionar(T+3,5);
   LerEm033(sumiu,ausencia,50);
   ArrayResize(ausencia.fita,1);
   ausencia.Adicionar(T+1,2);
   LerEm033(sumiu,ausencia,550);
   Verificar("uma ocorrência extra não mascara desaparecimento posterior com retorno sem erro",
             sumiu.qualidade.ausencias_consulta==1 && sumiu.estabilizacao.antes==0 &&
             sumiu.amostra.validos==0 && SaldoProvisorio033(sumiu,2,7));

   COrderFlowEngine rede; CFonteSintetica fonte;
   Preparar033(rede,fonte); fonte.Adicionar(T+3,4); LerEm033(rede,fonte,50);
   long segmento=rede.qualidade.segmento;
   LerEm033(rede,fonte,550,T+3,false,false);
   bool offline=rede.qualidade.estado==OFDesconectado && SaldoProvisorio033(rede,1,4) && rede.amostra.total==0;
   LerEm033(rede,fonte,600,T+3,true,false);
   bool sincronizando=rede.qualidade.estado==OFSincronizando && rede.amostra.total==0;
   LerEm033(rede,fonte,650);
   Verificar("reconexão exige consulta sincronizada e conserva o segmento quando a leitura coincide",
             offline && sincronizando && rede.amostra.total==4 && rede.qualidade.segmento==segmento);

   COrderFlowEngine fim; CFonteSintetica fonte_fim;
   Preparar033(fim,fonte_fim); fonte_fim.Adicionar(T+3,4); LerEm033(fim,fonte_fim,50);
   LerEm033(fim,fonte_fim,550,T+3,true,true,true);
   Verificar("o fechamento da sessão permite a validação final da fila",
             fim.amostra.total==4 && fim.qualidade.estado==OFFechado && SaldoProvisorio033(fim,0,0));

   COrderFlowEngine previa; CFonteSintetica parcial;
   Preparar033(previa,parcial); parcial.Adicionar(T+1,2); parcial.Adicionar(T+3,5);
   LerEm033(previa,parcial,50); LerEm033(previa,parcial,550);
   parcial.Adicionar(T+1,2); Trocar(parcial,1,2);
   LerEm033(previa,parcial,600);
   Trocar(parcial,1,2); ArrayResize(parcial.fita,2); LerEm033(previa,parcial,650);
   parcial.Adicionar(T+1,2); Trocar(parcial,1,2);
   LerEm033(previa,parcial,700);
   Verificar("uma nova divergência na mesma faixa retida não duplica a evidência do excedente",
             previa.estabilizacao.apos==1 && previa.qualidade.inclusoes_tardias==2 &&
             previa.qualidade.divergencias_recuperadas==1 && previa.amostra.total==7);
   ArrayResize(parcial.fita,2);
   LerEm033(previa,parcial,750);
   Verificar("ausência na faixa publicada tem precedência sobre excedente em timestamp anterior",
             previa.qualidade.ausencias_consulta==1 && previa.estabilizacao.apos==1);
  }

void BufferEJanelas033()
  {
   COrderFlowEngine m; CFonteSintetica f;
   Preparar033(m,f,500,3);
   f.Adicionar(T+1,1); f.Adicionar(T+2,2); f.Adicionar(T+3,3);
   LerEm033(m,f,50); LerEm033(m,f,550);
   PosicaoConsumidor em_dia={},atrasado={};
   EntregaFluxo info;
   EventoFluxo saida[];
   bool cheio_sem_perda=m.Ocupacao()==3 && m.Ler(em_dia,3,saida,info)==3 && !info.perda;
   f.Adicionar(T+4,4); f.Adicionar(T+5,5);
   LerEm033(m,f,600,T+5);
   LerEm033(m,f,650,T+5);
   LerEm033(m,f,1150,T+5);
   long primeiro,ultimo;
   m.LimitesEstabilizados(primeiro,ultimo);
   Verificar("sobrescrita conserva acumuladores, IDs, volume e reconciliação independente",
             cheio_sem_perda && primeiro==3 && ultimo==5 && m.Ocupacao()==3 && m.amostra.total==15 &&
             m.amostra.validos==5 && m.cursor.retidos==5 && m.qualidade.interrupcoes==0 &&
             m.Ler(em_dia,3,saida,info)==2 && !info.perda && saida[0].id==4 && saida[1].id==5);
   Verificar("consumidor atrasado avança a partir do primeiro ID retido e sinaliza perda uma vez",
             m.Ler(atrasado,2,saida,info)==2 && info.perda && saida[0].id==3 && saida[1].id==4 &&
             m.Ler(atrasado,2,saida,info)==1 && !info.perda && saida[0].id==5);
   Verificar("a janela retida continua elegível e a que cruza sobrescrita fica indisponível",
             m.JanelaEstabilizada(T+3,T+5,m.qualidade.segmento) &&
             !m.JanelaEstabilizada(T+2,T+5,m.qualidade.segmento));

   COrderFlowEngine janela; CFonteSintetica fita;
   Preparar033(janela,fita);
   fita.Adicionar(T+100,2);
   LerEm033(janela,fita,50,T+100); LerEm033(janela,fita,550,T+100);
   long segmento=janela.qualidade.segmento;
   fita.Adicionar(T+100,2);
   LerEm033(janela,fita,650,T+100); LerEm033(janela,fita,700,T+100); LerEm033(janela,fita,850,T+100);
   bool antes=!janela.JanelaEstabilizada(T+101,T+101,segmento+1);
   fita.Adicionar(T+101,3);
   LerEm033(janela,fita,1000,T+60100); LerEm033(janela,fita,1050,T+60100);
   LerEm033(janela,fita,1550,T+60100);
   LerEm033(janela,fita,2000,T+60100); // Nova sondagem após estabilizar no segundo anterior.
   bool todas=true;
   for(int i=0;i<ArraySize(duracoes_janela_fluxo);i++)
      todas=todas && janela.JanelaEstabilizada(T+60101-duracoes_janela_fluxo[i]*1000,T+60100,segmento+1) &&
            janela.janelas_estabilizadas.elegiveis[i]==1;
   PosicaoConsumidor pos={};
   bool primeiro_segmento=janela.Ler(pos,16,saida,info)==1 && info.segmento==segmento && saida[0].id==1;
   Verificar("seis durações se tornam elegíveis depois do aquecimento do novo segmento",
             antes && todas && janela.janelas_estabilizadas.amostras==3 && janela.amostra.total==5 &&
             !janela.JanelaEstabilizada(T+100,T+60100,segmento+1) && !janela.JanelaEstabilizada(T+101,T+60100,segmento) &&
             primeiro_segmento && janela.Ler(pos,16,saida,info)==1 && info.mudou_segmento &&
             info.segmento==segmento+1 && saida[0].id==2);

   COrderFlowEngine denso; CFonteSintetica densidade;
   Preparar033(denso,densidade,500,16,4);
   for(int i=0;i<4;i++) densidade.Adicionar(T+1,1);
   LerEm033(denso,densidade,50,T+2);
   densidade.Adicionar(T+1,1);
   LerEm033(denso,densidade,550,T+2); LerEm033(denso,densidade,600,T+2); LerEm033(denso,densidade,750,T+2);
   Verificar("grupo provisório saturado nunca é publicado parcialmente",denso.amostra.total==0 &&
             denso.qualidade.interrupcoes==1 && SaldoProvisorio033(denso,0,0));
  }

void MetricasEHistorico033()
  {
   DistribuicaoAtrasoFluxo d={};
   ulong p50,p90,p95,p99;
   d.Somar(100,94);
   bool insuficiente=!d.Percentil(99,p99);
   d.Somar(500,4); d.Somar(2001); d.Somar(6000);
   Verificar("distribuição pondera multiplicidade, informa percentis e usa média e máximo exatos",
             insuficiente && d.amostras==100 && d.Media()==194.01 && d.maximo==6000 &&
             d.Percentil(50,p50) && p50==100 && d.Percentil(90,p90) && p90==100 &&
             d.Percentil(95,p95) && p95==500 && d.Percentil(99,p99) && p99==4000);

   CFonteHistoricoTeste fonte;
   fonte.copiar_adiante=true;
   fonte.Adicionar(T-60000,1); fonte.Adicionar(T-59999,2); fonte.Adicionar(T-30001,3);
   fonte.Adicionar(T-30000,4); fonte.Adicionar(T-1,5); fonte.Adicionar(T,6);
   ConfigFluxo cfg={8,16,2000,30000,16,100,0,500};
   PropriedadesFluxo p={}; p.nome="TESTE"; p.grade=0.5;
   CHistoricoFluxo h;
   h.Iniciar(T,cfg); CompletarHistorico(h,fonte,p);
   Verificar("recortes históricos adjacentes descartam cauda nativa repetida e o limite exclusivo",
             fonte.inicios[0]==T-60000 && fonte.fins[0]==T-30001 && fonte.inicios[1]==T-30000 &&
             fonte.fins[1]==T-1 && h.janelas[0].consultas==2 && h.janelas[0].retornos==9 &&
             h.janelas[0].registros==5 && h.janelas[0].negocios.total==15 && h.janelas[0].tentativas==0);

   const int configuracoes[5]={0,250,500,1000,2000};
   for(int i=0;i<ArraySize(configuracoes);i++)
     {
      int espera=configuracoes[i];
      COrderFlowEngine modo; CFonteSintetica ticks;
      Preparar033(modo,ticks,espera);
      ticks.Adicionar(T+1,2);
      LerEm033(modo,ticks,50);
      bool prazo=modo.amostra.total==(espera==0 ? 2 : 0);
      if(espera>0)
        {
         LerEm033(modo,ticks,49+espera);
         prazo=prazo && modo.amostra.validos==0 && SaldoProvisorio033(modo,1,2);
         LerEm033(modo,ticks,50+espera);
        }
      Verificar(StringFormat("configuração de %d ms libera no prazo após reconsulta",espera),
                prazo && modo.amostra.validos==1 && modo.amostra.total==2 && SaldoProvisorio033(modo,0,0));
     }
  }

void OnStart()
  {
   Sequencias(); Classificacao(); Recuperacao(); PrecosEInstancias(); HistoricoEFinancas(); Extremos(); BordasAdicionais(); FalhasDeConsulta();
   PrintFormat("OF03 RESULTADO %d/%d",aprovados,cenarios);
   Permutacoes(); Revisoes(); ConsultasParciais(); Duracoes(); LimitesDeConciliacao();
   PrintFormat("OF03.1 RESULTADO %d/%d",aprovados,cenarios);
   ConsultasHistoricas032(); Continuidade032(); LimitesHistoricos032();
   PrintFormat("OF03.2 RESULTADO %d/%d",aprovados,cenarios);
   Inclusoes033(); FalhasEstabilizacao033(); BufferEJanelas033(); MetricasEHistorico033();
   PrintFormat("OF03.3 RESULTADO %d/%d",aprovados,cenarios);
  }

