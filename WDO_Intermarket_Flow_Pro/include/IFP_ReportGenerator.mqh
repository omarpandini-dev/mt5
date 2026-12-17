#ifndef IFP_REPORT
#define IFP_REPORT
#include "IFP_Config.mqh"
#include "IFP_Logger.mqh"
#include "IFP_ExportPaths.mqh"

class IFPRun
{
private:
   int m_flags, m_files[24], m_count;
   string m_names[24], m_path, m_id, m_kind, m_broker, m_server;
   int m_summary;
   datetime m_started;
   bool m_failed, m_reserved, m_synthetic;

   void ExportError(const string operation,const string filename,const int error,const string detail)
   {
      m_failed=true;
      Print(IFPFileDiagnostic(operation,filename,m_path+"\\"+filename,m_flags,error,detail));
   }

   bool Write(const int handle,const string filename,const string row)
   {
      ResetLastError();
      if(IFPWriteLine(handle,row)) return true;
      int error=GetLastError();
      ExportError("FileWrite",filename,error,"gravação incompleta");
      return false;
   }

   bool Flush(const int handle,const string filename)
   {
      ResetLastError();
      FileFlush(handle);
      int error=GetLastError();
      if(error==0) return true;
      ExportError("FileFlush",filename,error,IFPFileError(error));
      return false;
   }

   bool Manifest(const string state)
   {
      string files="[\"run_manifest.json\"";
      for(int i=0;i<m_count;i++)
         files+=","+IFPJson(m_names[i]);
      files+="]";
      string body="{\"schema_version\":"+IFPJson(IFP_SCHEMA)+",\"program_version\":"+IFPJson(IFP_VERSION)+
                  ",\"run_id\":"+IFPJson(m_id)+
                  ",\"kind\":"+IFPJson(m_kind)+",\"state\":"+IFPJson(state)+
                  ",\"broker\":"+IFPJson(m_broker)+
                  ",\"server\":"+IFPJson(m_server)+
                  ",\"account_mode\":"+IFPJson(m_synthetic || m_server=="" ? IFP_NA :
                     EnumToString((ENUM_ACCOUNT_TRADE_MODE)AccountInfoInteger(ACCOUNT_TRADE_MODE)))+
                  ",\"build\":"+IFPInt(TerminalInfoInteger(TERMINAL_BUILD))+
                  ",\"terminal_path\":"+IFPJson(TerminalInfoString(TERMINAL_PATH))+
                  ",\"data_path\":"+IFPJson(TerminalInfoString(TERMINAL_DATA_PATH))+
                  ",\"file_scope\":"+IFPJson(m_flags==0 ? "MQL5/Files" : "FILE_COMMON")+
                  ",\"relative_path\":"+IFPJson(m_path)+",\"started_local\":"+IFPJson(IFPDate(m_started))+
                  ",\"observed_local\":"+IFPJson(IFPDate(TimeLocal()))+
                  ",\"connected\":"+(TerminalInfoInteger(TERMINAL_CONNECTED) ? "true" : "false")+
                  ",\"requested_symbols\":"+IFPJson(InpSymbols)+
                  ",\"aliases\":"+IFPJson(InpAliases)+",\"prefixes\":"+IFPJson(InpPrefixes)+
                  ",\"confirmed_units\":"+IFPJson(InpConfirmedUnits)+",\"unit_evidence\":"+IFPJson(InpUnitEvidence)+
                  ",\"confirmed_family_units\":"+IFPJson(InpConfirmedFamilyUnits)+
                  ",\"di1_calendar\":"+IFPJson(InpDI1Calendar)+",\"di1_calendar_evidence\":"+IFPJson(InpDI1CalendarEvidence)+
                  ",\"min_samples\":"+IFPInt(InpMinSamples)+",\"min_depth\":"+IFPInt(InpMinBookDepth)+
                  ",\"min_book_events\":"+IFPInt(InpMinBookEvents)+",\"min_book_changes\":"+IFPInt(InpMinBookChanges)+
                  ",\"idle_seconds\":"+IFPInt(InpIdleSeconds)+
                  ",\"min_aggression_percent\":"+IFPNum(InpMinAggressionPercent)+
                  ",\"horizons_days\":["+IFPInt(InpImmediateDays)+","+IFPInt(InpShortDays)+","+
                     IFPInt(InpMediumDays)+","+IFPInt(InpLongDays)+"],\"errors\":"+IFPInt(log.Total())+
                  ",\"files\":"+files+"}";
      const string filename="run_manifest.json";
      const string temporary="manifest_tmp.json";
      string source=m_path+"\\"+temporary, destination=m_path+"\\"+filename;
      if(!IFPCheckPath(destination,filename,m_flags)) return false;
      int error=0;
      int file=IFPOpenPath(m_path,temporary,m_flags,FILE_WRITE|FILE_TXT|FILE_ANSI,error);
      if(file==INVALID_HANDLE) return false;
      bool ok=Write(file,temporary,body) && Flush(file,temporary);
      FileClose(file);
      if(!ok) return false;
      ResetLastError();
      if(FileMove(source,m_flags,destination,m_flags|FILE_REWRITE)) return true;
      error=GetLastError();
      ExportError("FileMove",filename,error,IFPFileError(error));
      return false;
   }
public:
   IFPLogger log;
   IFPRun() { m_count=0; m_flags=0; m_summary=INVALID_HANDLE; m_failed=false; m_reserved=false; }
   string RelativePath() const { return m_path; }
   string Broker() const { return m_broker; }
   string Server() const { return m_server; }
   bool ExportOK() const { return m_reserved && !m_failed; }
   int Open(const string filename,const string header="")
   {
      if(!ExportOK()) return INVALID_HANDLE;
      if(m_count>=ArraySize(m_files))
      {
         ExportError("validacao",filename,0,"limite de arquivos");
         return INVALID_HANDLE;
      }
      string key=IFPUpper(filename);
      if(key=="RUN_MANIFEST.JSON" || key=="MANIFEST_TMP.JSON" || key=="RUN.LOCK")
      {
         ExportError("validacao",filename,0,"nome reservado pelo exportador");
         return INVALID_HANDLE;
      }
      for(int i=0;i<m_count;i++)
         if(IFPUpper(m_names[i])==key)
         {
            ExportError("validacao",filename,0,"arquivo repetido");
            return INVALID_HANDLE;
         }
      int error=0;
      int file=IFPOpenPath(m_path,filename,m_flags,FILE_WRITE|FILE_TXT|FILE_ANSI|FILE_SHARE_READ,error);
      if(file==INVALID_HANDLE)
      {
         m_failed=true;
         return file;
      }
      m_files[m_count]=file;
      m_names[m_count++]=filename;
      if(header!="" && !Write(file,filename,"schema_version;run_id;"+header))
         return INVALID_HANDLE;
      return file;
   }
   bool Start(const string kind,const bool common,const bool synthetic=false)
   {
      m_kind=kind;
      m_flags=common ? FILE_COMMON : 0;
      m_synthetic=synthetic;
      m_broker=synthetic ? "Corretora de teste – cotação" : AccountInfoString(ACCOUNT_COMPANY);
      m_server=synthetic ? "Servidor de teste – juros" : AccountInfoString(ACCOUNT_SERVER);
      m_started=TimeLocal();
      string base=(synthetic ? "WDO_IFP\\testes\\" : "WDO_IFP\\mercado\\")+IFPBrokerFolder(m_broker,m_server);
      m_reserved=IFPReserveRun(base,m_started,IFPRunSeed(kind),m_flags,"tick_history_quality.csv",m_path,m_id);
      if(!m_reserved) return false;
      log.Attach(Open("diagnostics_errors.log"));
      m_summary=Open("diagnostics_summary.txt");
      Note("WDO Intermarket Flow Pro "+IFP_VERSION+" | "+kind);
      Note("Execução "+m_id);
      Note("Corretora "+m_broker+" | servidor "+m_server);
      Note("Terminal build "+IFPInt(TerminalInfoInteger(TERMINAL_BUILD)));
      if(!ExportOK() || !Manifest("em_execucao"))
      {
         m_failed=true;
         Finish("falha_exportacao");
         return false;
      }
      return true;
   }
   void Row(const int file,const string row)
   {
      if(file==INVALID_HANDLE || m_failed) return;
      ResetLastError();
      if(IFPWriteLine(file,IFP_SCHEMA+";"+m_id+";"+row)) return;
      int error=GetLastError();
      for(int i=0;i<m_count;i++)
         if(m_files[i]==file)
         {
            ExportError("FileWrite",m_names[i],error,"linha CSV não gravada");
            break;
         }
   }
   void Note(const string message)
   {
      if(m_summary!=INVALID_HANDLE) Write(m_summary,"diagnostics_summary.txt",message);
   }
   bool Finish(const string state)
   {
      if(!m_reserved) return false;
      ResetLastError();
      if(!log.Finish())
         ExportError("FileWrite","diagnostics_errors.log",GetLastError(),"registro de erros incompleto");
      Note("Estado "+(m_failed ? "falha_exportacao" : state)+" | ocorrências "+IFPInt(log.Total()));
      for(int i=0;i<m_count;i++)
      {
         Flush(m_files[i],m_names[i]);
         FileClose(m_files[i]);
      }
      string final_state=m_failed ? "falha_exportacao" : state;
      bool published=Manifest(final_state);
      string absolute=IFPSandboxRoot(m_flags)+"\\"+m_path;
      if(published && !m_failed) Print("IFP ",IFP_VERSION," | ",state," | relatórios em ",absolute);
      else Print("IFP ",IFP_VERSION," | falha_exportacao | destino ",absolute);
      m_count=0;
      m_reserved=false;
      return published && !m_failed;
   }
};
#endif

