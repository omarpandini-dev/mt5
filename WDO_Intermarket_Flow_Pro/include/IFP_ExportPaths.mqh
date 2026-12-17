#ifndef IFP_EXPORT_PATHS
#define IFP_EXPORT_PATHS
#include "IFP_Types.mqh"

// Project budgets. The absolute budget uses the legacy Win32 path envelope.
#define IFP_COMPONENT_BUDGET 40
#define IFP_RELATIVE_BUDGET 120
#define IFP_WINDOWS_PATH_BUDGET 259
#define IFP_RESERVATION_ATTEMPTS 16

bool IFPPathLetterOrDigit(const ushort c)
{
   return (c>='a' && c<='z') || (c>='A' && c<='Z') || (c>='0' && c<='9');
}

string IFPPathPart(const string value)
{
   ulong hash=0xCBF29CE484222325;
   for(int i=0;i<StringLen(value);i++)
      hash=(hash ^ StringGetCharacter(value,i))*0x100000001B3;
   return StringFormat("%016I64X",hash);
}

string IFPBrokerFolder(const string broker,const string server)
{
   string label=broker+" "+server;
   StringToUpper(label);
   string prefix="MT5";
   if(StringFind(label,"CLEAR")>=0) prefix="CLEAR";
   else if(StringFind(label,"BTG")>=0) prefix="BTG";
   return prefix+"-"+IFPPathPart(IFPInt(StringLen(broker))+":"+broker+server);
}

string IFPRunId(const datetime run_time,const string seed,const int attempt)
{
   string stamp=run_time>0 ? IFPDate(run_time) : "1970-01-01T00:00:00";
   StringReplace(stamp,"-","");
   StringReplace(stamp,":","");
   StringReplace(stamp,"T","_");
   return stamp+"_"+IFPPathPart(seed+"/"+IFPInt(attempt));
}

string IFPSandboxRoot(const int flags)
{
   string root=(flags & FILE_COMMON)!=0 ?
      TerminalInfoString(TERMINAL_COMMONDATA_PATH)+"\\Files" :
      TerminalInfoString(TERMINAL_DATA_PATH)+"\\MQL5\\Files";
   StringReplace(root,"/","\\");
   return root;
}

string IFPValidatePath(string &relative,const string root,const bool file=true)
{
   StringReplace(relative,"/","\\");
   if(StringLen(relative)>IFP_RELATIVE_BUDGET) return "orçamento relativo excedido";
   string parts[];
   int count=StringSplit(relative,'\\',parts);
   if(count<2 || parts[0]!="WDO_IFP" || StringFind(relative,"\\\\")>=0 ||
      StringGetCharacter(relative,StringLen(relative)-1)=='\\')
      return "caminho fora da raiz de exportação ou separador final";
   for(int i=0;i<count;i++)
   {
      string part=parts[i];
      int length=StringLen(part);
      if(length==0 || length>IFP_COMPONENT_BUDGET || !IFPPathLetterOrDigit(StringGetCharacter(part,0)))
         return "componente vazio, inválido ou extenso";
      int dot=StringFind(part,".");
      if(dot>=0 && (!file || i!=count-1 || dot==length-1 || StringFind(part,".",dot+1)>=0))
         return "extensão inválida ou navegação entre diretórios";
      for(int j=0;j<length;j++)
      {
         ushort c=StringGetCharacter(part,j);
         if(!IFPPathLetterOrDigit(c) && c!='_' && c!='-' && j!=dot)
            return "caractere inválido";
      }
      string name=dot<0 ? part : StringSubstr(part,0,dot);
      StringToUpper(name);
      if(name=="CON" || name=="PRN" || name=="AUX" || name=="NUL" ||
         (StringLen(name)==4 && (StringFind(name,"COM")==0 || StringFind(name,"LPT")==0) &&
          StringGetCharacter(name,3)>='0' && StringGetCharacter(name,3)<='9'))
         return "nome reservado pelo Windows";
   }
   if(StringLen(root)+1+StringLen(relative)>IFP_WINDOWS_PATH_BUDGET)
      return "orçamento absoluto do Windows excedido";
   return "";
}

string IFPFileError(const int code)
{
   switch(code)
   {
      case 5001: return "muitos arquivos abertos";
      case 5002: return "nome de arquivo inválido";
      case 5003: return "ERR_TOO_LONG_FILENAME (nome ou caminho longo demais)";
      case 5004: return "ERR_CANNOT_OPEN_FILE (não foi possível abrir o arquivo)";
      case 5005: return "memória insuficiente para o buffer";
      case 5006: return "falha ao excluir o arquivo";
      case 5007: return "handle de arquivo inválido ou fechado";
      case 5008: return "handle de arquivo incorreto";
      case 5009: return "arquivo não aberto para gravação";
      case 5010: return "arquivo não aberto para leitura";
      case 5014: return "arquivo não aberto no modo CSV";
      case 5015: return "falha ao ler o arquivo";
      case 5018: return "o caminho aponta para um diretório";
      case 5019: return "arquivo inexistente";
      case 5020: return "o arquivo não pode ser substituído";
      case 5021: return "nome do diretório inválido";
      case 5022: return "diretório inexistente";
      case 5023: return "o caminho aponta para um arquivo";
      case 5026: return "falha ao gravar o arquivo";
      default: return "consulte os códigos de execução MQL5";
   }
}

string IFPFileDiagnostic(const string operation,const string filename,const string relative,
                         const int flags,const int code,const string description)
{
   string absolute=IFPSandboxRoot(flags)+"\\"+relative;
   int slash=-1;
   for(int i=StringLen(absolute)-1;i>=0;i--)
      if(StringGetCharacter(absolute,i)=='\\') { slash=i; break; }
   return StringFormat("IFP %s | programa=%s | arquivo=%s | relativo=%s | comprimento_relativo=%d | "
                       "FILE_COMMON=%s | codigo=%d | descricao=%s | destino=%s | absoluto=%s | comprimento_absoluto_estimado=%d",
                       operation,MQLInfoString(MQL_PROGRAM_NAME),filename,relative,StringLen(relative),
                       (flags & FILE_COMMON)!=0 ? "true" : "false",code,description,
                       StringSubstr(absolute,0,slash),absolute,StringLen(absolute));
}

bool IFPCheckPath(string &relative,const string filename,const int flags,const bool file=true)
{
   string problem=IFPValidatePath(relative,IFPSandboxRoot(flags),file);
   if(problem=="") return true;
   Print(IFPFileDiagnostic("validacao",filename,relative,flags,0,problem));
   return false;
}

int IFPOpenPath(const string folder,const string filename,const int flags,const int access,int &error)
{
   string relative=folder+"\\"+filename;
   error=0;
   if(StringFind(filename,"/")>=0 || StringFind(filename,"\\")>=0)
   {
      Print(IFPFileDiagnostic("validacao",filename,relative,flags,0,"nome deve ser um componente"));
      return INVALID_HANDLE;
   }
   if(!IFPCheckPath(relative,filename,flags)) return INVALID_HANDLE;
   ResetLastError();
   int handle=FileOpen(relative,access|flags,0,CP_UTF8);
   if(handle==INVALID_HANDLE)
   {
      error=GetLastError();
      Print(IFPFileDiagnostic("FileOpen",filename,relative,flags,error,IFPFileError(error)));
   }
   return handle;
}

bool IFPReserveRun(const string base,const datetime run_time,const string seed,const int flags,
                   const string longest_filename,string &folder,string &id)
{
   for(int attempt=0;attempt<IFP_RESERVATION_ATTEMPTS;attempt++)
   {
      id=IFPRunId(run_time,seed,attempt);
      folder=base+"\\"+id;
      string target=folder+"\\"+longest_filename;
      if(!IFPCheckPath(target,longest_filename,flags) || !IFPCheckPath(folder,id,flags,false))
         return false;
      ResetLastError();
      bool exists=FileIsExist(folder,flags);
      int status=GetLastError();
      if(exists || status==ERR_FILE_IS_DIRECTORY) continue;
      ResetLastError();
      if(!FolderCreate(folder,flags))
      {
         int error=GetLastError();
         ResetLastError();
         bool occupied=FileIsExist(folder,flags);
         int directory_status=GetLastError();
         if(occupied || directory_status==ERR_FILE_IS_DIRECTORY) continue;
         Print(IFPFileDiagnostic("FolderCreate",id,folder,flags,error,IFPFileError(error)));
         return false;
      }
      // FILE_READ|FILE_WRITE preserves an existing claim. No sharing permits one claimant.
      int error=0;
      int claim=IFPOpenPath(folder,"run.lock",flags,FILE_BIN|FILE_READ|FILE_WRITE,error);
      if(claim==INVALID_HANDLE)
      {
         if(FileIsExist(folder+"\\run.lock",flags)) continue;
         return false;
      }
      if(FileSize(claim)>0)
      {
         FileClose(claim);
         continue;
      }
      ResetLastError();
      uint written=FileWriteInteger(claim,1,CHAR_VALUE);
      error=GetLastError();
      FileClose(claim);
      if(written==1) return true;
      Print(IFPFileDiagnostic("FileWrite","run.lock",folder+"\\run.lock",flags,error,"falha na reserva da execução"));
      return false;
   }
   Print(IFPFileDiagnostic("reserva",id,folder,flags,0,"tentativas de identificador esgotadas"));
   return false;
}

string IFPRunSeed(const string kind)
{
   return kind+"|"+TerminalInfoString(TERMINAL_DATA_PATH)+"|"+IFPInt(ChartID())+"|"+
          IFPUlong(GetTickCount64())+"|"+IFPUlong(GetMicrosecondCount());
}
#endif
