#property version "1.06"
#property description "Compara consultas repetidas a um intervalo fechado de negócios."
#property script_show_inputs
#include "OrderFlow.mqh"

input datetime Inicio=0; // Horário do servidor, inclusive
input int InicioMs=0;
input datetime Fim=0; // Horário do servidor, inclusive
input int FimMs=999;
input int Consultas=3;

string DataMsc(long ms)
  {
   return ms>0 ? StringFormat("%s.%03d",TimeToString((datetime)(ms/1000),TIME_DATE|TIME_SECONDS),(int)(ms%1000)) : "N/D";
  }

void OnStart()
  {
   long de=(long)Inicio*1000+InicioMs,ate=(long)Fim*1000+FimMs;
   datetime servidor=TimeTradeServer();
   if(Inicio<=0 || Fim<=0 || InicioMs<0 || InicioMs>999 || FimMs<0 || FimMs>999 ||
      ate<de || ate-de>=120000 || Consultas<2 || Consultas>6 || servidor<=0 || ate>=(long)servidor*1000)
     {
      Print("Histórico repetido | informe uma faixa já encerrada no relógio do servidor, de até 120 s, e 2 a 6 consultas.");
      return;
     }
   PropriedadesFluxo p;
   p.Consultar(_Symbol);
   if(!Positivo(p.grade))
     {
      Print("Histórico repetido | grade do símbolo indisponível.");
      return;
     }
   CFonteIntervalo fonte;
   CConciliadorFluxo conciliador;
   MqlTick anteriores[],atuais[];
   int capacidade=fonte.CapacidadeNativa();
   if(!conciliador.Preparar(capacidade,p.grade))
     {
      Print("Histórico repetido | memória insuficiente para comparar as consultas.");
      return;
     }
   PrintFormat("Histórico repetido | %s / %s | COPY_TICKS_TRADE | %s a %s inclusive | destino %d registros | comparação da base do terminal",
               AccountInfoString(ACCOUNT_SERVER),_Symbol,DataMsc(de),DataMsc(ate),capacidade);
   int referencia=0,n_anterior=0,comparadas=0,divergentes=0,provisorias=0;
   for(int i=1;i<=Consultas && !IsStopped();i++)
     {
      ConsultaFluxo r;
      fonte.Consultar(_Symbol,de,ate,capacidade,atuais,r);
      if(!r.Integra())
        {
         provisorias++;
         PrintFormat("Histórico repetido | consulta %d provisória | retorno %d | erro %d | sincronizada %s | duração %.3f ms",
                     i,r.total_nativo,r.erro,r.sincronizado ? "sim" : "não",r.nativo_us/1000.0);
         continue;
        }
      Negocios n={};
      for(int j=0;j<r.n;j++)
        {
         EventoFluxo e;
         Normalizar(atuais[j],p,e);
         AcumularEvento(e,n);
        }
      PrintFormat("Histórico repetido | consulta %d | registros %d | negócios válidos %I64d | volume total %.10g | compra %.10g | venda %.10g | desconhecido %.10g | ambíguo %.10g | Delta %.10g | duração %.3f ms",
                  i,r.n,n.validos,n.total,n.vol_compra,n.vol_venda,n.vol_desconhecido,n.vol_ambiguo,n.Delta(),r.nativo_us/1000.0);
      if(referencia>0)
        {
         ComparacaoLeiturasFluxo d;
         CompararLeituras(conciliador,anteriores,0,n_anterior,atuais,0,r.n,d);
         comparadas++;
         if(d.primeiro_diferente>0) divergentes++;
         PrintFormat("Histórico repetido | %d → %d | ocorrências ausentes %I64d | novas %I64d | ms com multiplicidade distinta %I64d | ms com diferença econômica %I64d | ms com alteração só de metadados %I64d | pares com metadados distintos %I64d | evidência %s a %s",
                     referencia,i,d.ausentes,d.incluidos,d.grupos_multiplicidade,d.grupos_economicos,d.grupos_metadados,d.metadados,
                     DataMsc(d.primeiro_diferente),DataMsc(d.ultimo_diferente));
        }
      if(!ArraySwap(anteriores,atuais))
        {
         Print("Histórico repetido | falha ao guardar a consulta de referência.");
         return;
        }
      referencia=i; n_anterior=r.n;
     }
   PrintFormat("Histórico repetido | pares comparados %d | pares divergentes %d | consultas provisórias %d | cobertura da B3 não aferida",comparadas,divergentes,provisorias);
  }
