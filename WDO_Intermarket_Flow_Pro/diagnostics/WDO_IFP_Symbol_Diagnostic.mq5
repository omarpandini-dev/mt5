#property strict
#property script_show_inputs
#property description "WDO Intermarket Flow Pro 0.01.2"
#property description "Inventário e metadados dos ativos intermercado."

#include "../include/IFP_SymbolReports.mqh"

input int InpSyncWaitMs=1500;

void OnStart()
{
   if(!IFPConfigOK() || InpSyncWaitMs<0 || InpSyncWaitMs>10000)
   {
      Print("IFP: parâmetros inválidos.");
      return;
   }
   IFPRun run;
   if(!run.Start("simbolos",InpCommonFiles)) return;
   int inventory=run.Open("symbols_inventory.csv",IFP_INVENTORY_HEADER);
   int metadata=run.Open("symbol_metadata.csv",IFP_METADATA_HEADER);
   int curve=run.Open("interest_rate_curve.csv",IFP_CURVE_HEADER);
   int time=run.Open("time_diagnostics.csv",IFP_TIME_HEADER);
   int quality=run.Open("asset_quality.csv",IFP_QUALITY_HEADER);
   if(!run.ExportOK())
   {
      run.Finish("falha_exportacao");
      return;
   }
   IFPClock clock;
   IFPReadClock(clock);
   IFPAsset assets[];
   int total=IFPDiscover(assets,IFPServerReference(clock),run.log);
   int size=ArraySize(assets);
   bool owned[], selected_for_sampling[];
   if(ArrayResize(owned,size)!=size || ArrayResize(selected_for_sampling,size)!=size)
   {
      run.Finish("falha_alocacao");
      return;
   }
   ArrayInitialize(owned,false);
   ArrayInitialize(selected_for_sampling,false);
   for(int i=0;i<size && !IsStopped();i++)
      if(IFPExactIn(InpSymbols,assets[i].name) ||
         (!assets[i].expired && assets[i].match.family!="" && assets[i].identity!="falso_positivo"))
         selected_for_sampling[i]=IFPSelect(assets[i].name,owned[i],run.log);

   ulong waiting=GetTickCount64();
   while(!IsStopped() && GetTickCount64()-waiting<(ulong)InpSyncWaitMs)
   {
      bool pending=false;
      for(int i=0;i<size;i++)
         if(selected_for_sampling[i] && !SymbolIsSynchronized(assets[i].name)) { pending=true; break; }
      if(!pending) break;
      Sleep(50);
   }
   IFPTickStats empty_ticks={};
   IFPBookEvidence empty_book={};
   int confirmed=0, review=0, false_positives=0, continuous=0, curve_points=0;
   for(int i=0;i<size && !IsStopped();i++)
   {
      if(assets[i].identity=="confirmado") confirmed++;
      else if(assets[i].identity=="continuo") continuous++;
      else if(assets[i].identity=="falso_positivo") false_positives++;
      else review++;
      if(IFPCurveEligible(assets[i])) curve_points++;
      IFPQuote quote;
      IFPWriteInventory(run,inventory,assets[i]);
      IFPWriteMetadata(run,metadata,assets[i],quote);
      IFPReadClock(clock);
      IFPWriteTime(run,time,assets[i],"snapshot",quote,clock);
      IFPWriteCurve(run,curve,assets[i],quote,IFPServerReference(clock),"inventario","snapshot",empty_ticks,false,0);
      IFPWriteQuality(run,quality,assets[i].name,"inventario","snapshot",quote,empty_ticks,empty_book,false,false);
   }
   for(int i=0;i<size;i++) IFPUnselect(assets[i].name,owned[i],run.log);
   run.Note("Símbolos no catálogo "+IFPInt(total)+" | candidatos e símbolos solicitados "+IFPInt(size));
   run.Note("Identidade | confirmados "+IFPInt(confirmed)+" | revisão "+IFPInt(review)+
            " | falsos positivos "+IFPInt(false_positives)+" | contínuos "+IFPInt(continuous));
   run.Note("Contratos DI1 na curva "+IFPInt(curve_points)+" | qualidade do snapshot inconclusiva");
   run.Finish(IsStopped() ? "interrompido" : "finalizado");
}

