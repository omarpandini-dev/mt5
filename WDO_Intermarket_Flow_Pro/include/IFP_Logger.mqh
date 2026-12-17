#ifndef IFP_LOGGER
#define IFP_LOGGER
#include "IFP_CsvExporter.mqh"

class IFPLogger
{
private:
   int m_handle;
   int m_total;
   int m_written;
   bool m_failed;
public:
   IFPLogger() { m_handle=INVALID_HANDLE; m_total=0; m_written=0; m_failed=false; }
   void Attach(const int handle) { m_handle=handle; }
   int Total() const { return m_total; }
   void Error(const string scope,const string symbol,const int code,const string message)
   {
      m_total++;
      string line=IFPDate(TimeLocal())+" "+scope+" "+symbol+" codigo="+IFPInt(code)+" "+message;
      if(m_handle!=INVALID_HANDLE && m_written<2000)
      {
         if(IFPWriteLine(m_handle,line)) m_written++;
         else
         {
            m_failed=true;
            Print(line);
            m_handle=INVALID_HANDLE;
         }
      }
      else if(m_handle==INVALID_HANDLE && m_total<=20) Print(line);
   }
   bool Finish()
   {
      if(m_handle!=INVALID_HANDLE && m_total>m_written)
         if(!IFPWriteLine(m_handle,"Ocorrências adicionais agregadas: "+IFPInt(m_total-m_written)))
            m_failed=true;
      return !m_failed;
   }
};
#endif

