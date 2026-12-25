#property description "Etapa 07 • intensidade heurística e qualidade"
#define AB_ADAPTADOR_TESTES
#include "AbsorptionEngineTestes.mq5"
#include "../AbsorptionScore.mqh"

int total07,ok07;
void Testar07(string titulo,bool passou)
  {
   total07++; if(passou) ok07++;
   PrintFormat("OF07S %d %s | %s",total07,passou ? "OK" : "FALHOU",titulo);
  }
void OnStart()
  {
   SAbsMetricas m={};
   m.tem_progresso=m.tem_temporal=m.tem_amplitude=m.tem_persistencia=true;
   m.relativo.estado=RelativoDisponivel; m.relativo.valor=3;
   m.dominancia=RazaoFluxo(70,1); m.concentracao=RazaoFluxo(60,1);
   m.amplitude=2; m.progresso_min=m.progresso_max=1;
   m.timestamps_regiao=3; m.negocios_lado_regiao=20;
   SComponentes s;
   Testar07("A = 0 válido",CalcularScore(m,s) && s.total==0 && s.motivo=="");
   m.relativo.valor=10; m.dominancia.valor=m.concentracao.valor=100;
   m.amplitude=m.progresso_min=m.progresso_max=0; m.timestamps_regiao=12;
   Testar07("B = 100 amplitude zero",CalcularScore(m,s) && PertoAbs(s.total,100));
   Testar07("Pesos",PertoAbs(s.volume,30) && s.foco==25 && s.contencao==30 && s.persistencia==15);
   for(int i=0;i<5;i++)
      Testar07("Classe "+IntegerToString(i),ClasseScore(i*20)==i && ClasseScore(i*20+19.99999)==i);
   Testar07("Bordas",ClasseScore(100)==4 && ClasseScore(-0.01)<0 && ClasseScore(100.01)<0);
   m.relativo.valor=1e280;
   Testar07("Extremo",CalcularScore(m,s) && s.volume==30);
   m.relativo.valor=-1;
   Testar07("C negativo",!CalcularScore(m,s) && s.total==EMPTY_VALUE && s.motivo!="");
   m.relativo.valor=MathArcsin(2.0);
   Testar07("C NaN",!CalcularScore(m,s));
   m.relativo.valor=MathExp(1000);
   Testar07("C infinito",!CalcularScore(m,s));
   m.relativo.valor=0;
   Testar07("Zero relativo",!CalcularScore(m,s));
   m.relativo.valor=EMPTY_VALUE;
   Testar07("Sentinela",!CalcularScore(m,s));
   m.relativo.valor=5.477225575051661; m.dominancia.valor=85; m.concentracao.valor=80;
   m.amplitude=1; m.timestamps_regiao=6;
   Testar07("Média geométrica 15 + 12,5 + 24 + 5",CalcularScore(m,s) && PertoAbs(s.total,56.5));
   m.tem_progresso=false; m.progresso_max=1;
   Testar07("Intervalo 0–1 conservador",CalcularScore(m,s) && PertoAbs(s.total,38.5));
   m.tem_temporal=false;
   Testar07("Progresso ausente",!CalcularScore(m,s));
   m.tem_temporal=true; m.tem_amplitude=false;
   Testar07("Amplitude ausente",!CalcularScore(m,s));
   m.tem_amplitude=true; m.timestamps_regiao=1;
   Testar07("20 registros no mesmo ms",CalcularScore(m,s) && s.persistencia==0);
   m.concentracao.disponivel=false;
   Testar07("Concentração N/D",!CalcularScore(m,s));
   m.concentracao.disponivel=true; m.concentracao.valor=101;
   Testar07("Percentual incoerente",!CalcularScore(m,s));
   bool ok=true; double anterior=-1;
   for(int i=0;i<101;i++)
     {
      m.relativo.valor=3+0.07*i; m.dominancia.valor=70+0.30*i; m.concentracao.valor=60+0.4*i;
      m.timestamps_regiao=3+i/11;
      if(!CalcularScore(m,s) || s.total<anterior || s.total>100) ok=false;
      anterior=s.total;
     }
   Testar07("Monotonicidade",ok);
   CEnsaioAbs a; a.Padrao(); a.Aquecer(); a.Amostra(ComprasTeste);
   SAbsEvento e;
   if(!a.detector.Ultimo(e)) { Testar07("Motor",false); return; }
   SScore r; r.Formar(e);
   Testar07("Publicação estabilizada, agressão BUY",r.formacao<=r.estabilizada && r.estabilizada<=r.publicacao &&
            e.origem.passivo==Vendedor && r.qualidade==ScoreValido);
   double valor=r.inicial.total;
   PrintFormat("OF07S formação motor %.9f",valor);
   for(int i=0;i<4;i++)
     {
      a.Avancar(a.fim_candidato+AbsHorizontes[i]*1000); a.detector.Ultimo(e);
      Testar07("H"+IntegerToString(i)+" imutável",!r.Rever(e) && r.inicial.total==valor && r.qualidade==ScoreValido);
     }
   InclusaoTardiaFluxo ev={}; ev.id=1; ev.apos=true; ev.msc=a.fim_candidato;
   a.detector.EvidenciaPublicada(ev,a.c,TimeLocal(),a.agora); a.detector.Ultimo(e);
   Testar07("Tardia na formação",r.Rever(e) && r.qualidade==ScoreInvalidado && r.inicial.total==valor && r.Motivo()!="");
   Testar07("Idempotência",!r.Rever(e) && r.revisoes==1 && ExclusaoScore(r,e)==1);
   e.geracao++;
   Testar07("Outra geração",!r.Rever(e) && r.geracao==1);
   SScore b=r; b.id=2; b.inicial.total=0; b.qualidade=ScoreValido;
   Testar07("Filtro e seleção de zero sobre inválido",PreferirScore(b,r) && b.inicial.total==0 && r.inicial.total==valor);
   r=b; r.id++; r.publicacao++;
   Testar07("Desempate por disponibilidade",PreferirScore(b,r));
   PrintFormat("OF07S RESULTADO %d/%d",ok07,total07);
  }
