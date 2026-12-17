#property strict
#property description "Executor da suíte IFP no Strategy Tester local, em modo matemático."

#define OnStart RunDeterministic
#include "IFP_DeterministicTests.mq5"
#undef OnStart

int OnInit()
{
   if(!MQLInfoInteger(MQL_TESTER)) return INIT_FAILED;
   Print("IFP ambiente de regressão | build=",TerminalInfoInteger(TERMINAL_BUILD),
         " | negociacao_algoritmica=",TerminalInfoInteger(TERMINAL_TRADE_ALLOWED),
         " | data_path=",TerminalInfoString(TERMINAL_DATA_PATH));
   RunDeterministic();
   if(test_path=="") return INIT_FAILED;

   // Probe the terminal itself with a short existing parent and an ASCII filename.
   // The test bypasses the project budget and records the runtime boundary.
   int prefix=StringLen(IFPSandboxRoot(0))+StringLen(test_path)+2;
   for(int length=258;length<=261;length++)
   {
      string name;
      StringInit(name,length-prefix-4,'a');
      string relative=test_path+"\\"+name+".log";
      ResetLastError();
      int handle=FileOpen(relative,FILE_WRITE|FILE_TXT|FILE_ANSI,0,CP_UTF8);
      int error=GetLastError();
      Print("IFP sondagem FileOpen | relativo=",StringLen(relative)," | absoluto=",length,
            " | codigo=",error," | ",relative);
      if(handle!=INVALID_HANDLE)
      {
         FileClose(handle);
         FileDelete(relative);
      }
   }
   return INIT_SUCCEEDED;
}

double OnTester()
{
   return results_ok ? (double)failures : -1.0;
}
