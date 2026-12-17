#ifndef IFP_CSV
#define IFP_CSV
#include "IFP_Types.mqh"

string IFPCsvField(string value)
{
   if(StringFind(value,";")<0 && StringFind(value,"\"")<0 &&
      StringFind(value,"\r")<0 && StringFind(value,"\n")<0) return value;
   StringReplace(value,"\"","\"\"");
   return "\""+value+"\"";
}
void IFPField(string &row,const string value)
{
   row+=";"+IFPCsvField(value);
}
string IFPJson(string value)
{
   string result="\"";
   for(int i=0;i<StringLen(value);i++)
   {
      ushort c=StringGetCharacter(value,i);
      if(c==34) result+="\\\"";
      else if(c==92) result+="\\\\";
      else if(c<32) result+=StringFormat("\\u%04x",c);
      else result+=StringSubstr(value,i,1);
   }
   return result+"\"";
}
bool IFPWriteLine(const int handle,const string row)
{
   string line=row+"\r\n";
   uchar utf8[];
   int bytes=StringToCharArray(line,utf8,0,WHOLE_ARRAY,CP_UTF8)-1;
   // FileWriteString inserts CR before lone LF characters in text files.
   for(int lf=StringFind(row,"\n");lf>=0;lf=StringFind(row,"\n",lf+1))
      if(lf==0 || StringGetCharacter(row,lf-1)!='\r') bytes++;
   return bytes>0 && FileWriteString(handle,line)==(uint)bytes;
}
#endif

