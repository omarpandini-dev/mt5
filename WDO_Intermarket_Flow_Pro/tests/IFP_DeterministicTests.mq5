#property strict
#property description "Testes determinísticos do IFP. Exportação isolada de diagnósticos de mercado."
#property description "WDO Intermarket Flow Pro 0.01.2"

#include "../include/IFP_SymbolReports.mqh"
#include "../include/IFP_BookDiagnostics.mqh"

int executed=0, failures=0;
int results=INVALID_HANDLE;
string test_path;
bool results_ok=true;

void Check(const string name,const string expected,const string actual)
{
   bool passed=expected==actual;
   executed++;
   if(!passed)
   {
      failures++;
      Print("IFP teste reprovado ",name," | esperado ",expected," | obtido ",actual);
   }
   string row=IFPCsvField(name);
   IFPField(row,expected);
   IFPField(row,actual);
   IFPField(row,passed ? "aprovado" : "reprovado");
   if(!IFPWriteLine(results,row))
   {
      results_ok=false;
      Print("IFP erro ao registrar teste ",name);
   }
}
void Yes(const string name,const bool expected,const bool actual)
{
   Check(name,IFPBool(expected),IFPBool(actual));
}
void N(const string name,const long expected,const long actual)
{
   Check(name,IFPInt(expected),IFPInt(actual));
}

void DiscoveryTests()
{
   IFPMatch m;
   IFPClassify("WDOZ26","","",m);
   Check("WDO contrato","WDO",m.family);
   N("WDO dezembro",12,m.month);
   IFPClassify("B3.DI1F27.r","","B3.",m);
   Check("DI1 prefixo e sufixo","DI1",m.family);
   N("DI1 janeiro",1,m.month);
   N("DI1 ano",2027,m.year);
   Yes("Sufixo exige revisão",true,m.review);
   IFPClassify("juros27","juros27=DI1","",m);
   Check("Alias configurado","DI1",m.family);
   N("Alias sem vencimento por nome",0,m.year);
   IFPClassify("juros27","juros27=invalido","",m);
   Check("Alias inválido","alias_invalido",m.rule);
   IFPClassify("WDO$N","","",m);
   Yes("Contínuo dólar com marcador",true,m.continuous);
   IFPClassify("DI1FUT","","",m);
   Yes("Contínuo DI com FUT",true,m.continuous);
   IFPClassify("WIN.CONT","","",m);
   Yes("Contínuo WIN sufixado",true,m.continuous);
   IFPClassify("MINDEX","","",m);
   Check("IND falso positivo","possivel_falso_positivo",m.rule);
   Check("IND falso positivo sem família","",m.family);
   IFPClassify("MEU_ATIVO","","",m);
   Check("Desconhecido","desconhecido",m.group);
   IFPClassify("USDX","","",m);
   Check("Alias de índice dólar","DXY",m.family);
   IFPClassify("BMF:ZNZ26","","BMF:",m);
   Check("Tesouro futuro sem equivalência com rendimento","TREASURY",m.family);
   Check("Futuro Treasury prevalece no cálculo","futuro_treasury",
         IFPInstrument(SYMBOL_CALC_MODE_EXCH_FUTURES,true,false,"US Treasury Yield",m.family));
   Check("Rendimento declarado","taxa_indicada",IFPInstrument(0,false,false,"10 Year Yield","US10Y"));
   Check("CFD de índice","CFD",IFPInstrument(SYMBOL_CALC_MODE_CFDINDEX,true,false,"Index","NASDAQ"));
   Check("ETF indicado","ETF_indicado",IFPInstrument(SYMBOL_CALC_MODE_EXCH_STOCKS,true,false,"ETF","IBOV"));
   Check("Sintético personalizado","personalizado_sintetico_indicado",IFPInstrument(0,false,true,"SYNTH","DI1"));
   IFPClassify("DI1F2A","","",m);
   Yes("Vencimento malformado segue para revisão",true,m.review);
   N("Vencimento malformado sem mês",0,m.month);
   IFPClassify("DDIF28","","",m);
   Check("Família DDI","DDI",m.family);
   IFPClassify("OC1H29","","",m);
   Check("Família OC1","OC1",m.family);
   IFPClassify("FRCF27","","",m);
   Check("Família FRC","FRC",m.family);
   IFPAsset ranked={};
   ranked.match.family="DI1";
   ranked.match.year=2027;
   ranked.kind="futuro";
   ranked.expiry_known=true;
   N("Futuro com vencimento tem prioridade máxima",3,IFPRank(ranked));
   ranked.expired=true;
   N("Vencido fica fora da seleção automática",0,IFPRank(ranked));
}

void InterestTests()
{
   string codes="FGHJKMNQUVXZ";
   int year,month;
   for(int i=0;i<StringLen(codes);i++)
   {
      string code=StringSubstr(codes,i,1);
      bool ok=IFPContractCode("DI1"+code+"28","DI1",year,month);
      N("Mês de vencimento "+code,i+1,ok ? month : 0);
   }
   Yes("Mês I inexistente",false,IFPContractCode("DI1I28","DI1",year,month));
   Yes("Ano incompleto",false,IFPContractCode("DI1F2","DI1",year,month));
   IFPMaturity maturity;
   IFPGetMaturity(2027,1,D'2027.01.04 10:00',D'2027.01.03 23:00',maturity);
   Check("Mês coincide","mes_coincide",maturity.comparison);
   N("Calendário por data, não por 24 horas",1,maturity.days);
   Check("Contrato ainda não vencido","nao_vencido",maturity.state);
   IFPGetMaturity(2027,1,D'2027.02.01 10:00',D'2027.02.01 10:00',maturity);
   Check("Divergência de mês","divergente",maturity.comparison);
   Check("Vencido no instante informado","vencido",maturity.state);
   IFPGetMaturity(2027,1,0,D'2027.02.01',maturity);
   Check("Mês passado no código","vencido_mes_nome",maturity.state);
   Yes("Dia exato indisponível",false,maturity.days_known);
   IFPGetMaturity(2027,1,0,D'2027.01.25',maturity);
   Check("Sem dia de vencimento no mês atual","indeterminado",maturity.state);
   Check("Limite imediato","imediato",IFPHorizon(92,92,365,1095,2555));
   Check("Início curto","curto",IFPHorizon(93,92,365,1095,2555));
   Check("Limite curto","curto",IFPHorizon(365,92,365,1095,2555));
   Check("Início médio","medio",IFPHorizon(366,92,365,1095,2555));
   Check("Início longo","longo",IFPHorizon(1096,92,365,1095,2555));
   Check("Início muito longo","muito_longo",IFPHorizon(2556,92,365,1095,2555));
   double bps=0;
   Yes("Bps em percentual",true,IFPDeltaBps(13.250,13.300,UNIT_PERCENT,bps) && MathAbs(bps-5)<1e-9);
   Yes("Bps em decimal",true,IFPDeltaBps(0.13250,0.13300,UNIT_DECIMAL,bps) && MathAbs(bps-5)<1e-9);
   Yes("Taxa zero válida se confirmada",true,IFPDeltaBps(0.0,0.01,UNIT_PERCENT,bps) && MathAbs(bps-1)<1e-9);
   Yes("Unidade desconhecida bloqueia bps",false,IFPDeltaBps(13.250,13.300,UNIT_UNKNOWN,bps));
   Yes("PU bloqueia bps",false,IFPDeltaBps(13.250,13.300,UNIT_PU,bps));
   Yes("EMPTY_VALUE bloqueia bps",false,IFPDeltaBps(EMPTY_VALUE,13.300,UNIT_PERCENT,bps));
   N("Unidade reconhecida",UNIT_DECIMAL,IFPParseUnit(" decimal "));
   N("Unidade não reconhecida",UNIT_UNKNOWN,IFPParseUnit("inferida"));
}

void TickTests()
{
   Yes("BID bitwise",true,IFPFlag(TICK_FLAG_BID|TICK_FLAG_LAST,TICK_FLAG_BID));
   Yes("ASK ausente",false,IFPFlag(TICK_FLAG_BID|TICK_FLAG_LAST,TICK_FLAG_ASK));
   Yes("Cotação pura não é negócio",false,IFPCopyTrade(TICK_FLAG_BID|TICK_FLAG_ASK));
   Yes("Negócio sem agressor pelo LAST",true,IFPCopyTrade(TICK_FLAG_LAST));
   Yes("Negócio SELL conta mesmo sem alteração de LAST",true,IFPCopyTrade(TICK_FLAG_SELL));
   Yes("Flag reservada não é negócio",false,IFPCopyTrade(128));
   Yes("Preço negativo pode ser observável",true,IFPPrice(-5.0));
   Yes("Sentinela de preço indisponível",false,IFPPrice(EMPTY_VALUE));
   MqlTick zero={};
   zero.flags=TICK_FLAG_BID|TICK_FLAG_ASK;
   Yes("BID zero em esvaziamento",false,IFPTickBid(zero));
   Yes("ASK zero em esvaziamento",false,IFPTickAsk(zero));
   zero.ask=1;
   Yes("BID zero com alteração e lado oposto",true,IFPTickBid(zero));
   zero.flags=TICK_FLAG_LAST|TICK_FLAG_SELL;
   Yes("LAST zero com evidência de negócio",true,IFPTickLast(zero));
   IFPTicks ticks;
   ticks.Reset(16);
   double median=0;
   long p95=0;
   Yes("Quantil vazio",false,ticks.Quantiles(median,p95));
   Check("Distribuição vazia",IFP_NA,ticks.Distribution());
   MqlTick tick={};
   tick.time=1;
   tick.time_msc=1000;
   tick.flags=TICK_FLAG_BID;
   tick.bid=10;
   tick.last=10;
   tick.volume=10;
   ticks.Add(tick);
   ticks.Add(tick);
   tick.flags=TICK_FLAG_LAST|TICK_FLAG_VOLUME|TICK_FLAG_BUY;
   tick.volume_real=3.5;
   ticks.Add(tick);
   tick.time_msc=1020;
   tick.flags=TICK_FLAG_SELL|TICK_FLAG_BUY;
   ticks.Add(tick);
   tick.time_msc=1060;
   tick.flags=TICK_FLAG_LAST;
   ticks.Add(tick);
   tick.time_msc=1050;
   ticks.Add(tick);
   N("Todos os registros preservados",6,ticks.s.records);
   N("Cotações",2,ticks.s.quotes);
   N("Negócios com indicador da API",4,ticks.s.trades);
   N("Negócios sem lado",2,ticks.s.unidentified);
   N("Ambos os lados",1,ticks.s.both);
   N("BUY inclusivo",2,ticks.s.buys);
   N("SELL inclusivo",1,ticks.s.sells);
   N("Alterações com volume real",1,ticks.s.trade_real_records);
   N("Timestamps iguais preservados",2,ticks.s.repeats);
   N("Registros iguais preservados",1,ticks.s.identical);
   N("Timestamp fora de ordem",1,ticks.s.out_of_order);
   Yes("Desordem limita medição de duplicidades",true,ticks.s.duplicate_limited);
   Yes("Quantis completos",true,ticks.Quantiles(median,p95));
   Check("Mediana de intervalos 0,0,20,40","10",IFPNum(median));
   N("P95 nearest rank",40,p95);
   N("Intervalo máximo",40,ticks.s.maximum_ms);
   Check("Histórico parcialmente recuperado","parcial",IFPQueryStatus(true,true,9));
   Check("Histórico sem transferência","inconclusivo",IFPQueryStatus(true,true,0));
   Check("Histórico sem registros retornados","sem_registros_retornados",IFPQueryStatus(true,false,0));
   Check("Janela indisponível","indisponivel",IFPQueryStatus(false,false,0));
}

void BookAndQualityTests()
{
   MqlBookInfo levels[], different[];
   IFPBookSnapshot view;
   Yes("Book vazio",false,IFPBookLevels(levels,view));
   N("Book vazio sem níveis",0,view.count);
   ArrayResize(levels,2);
   levels[0].type=BOOK_TYPE_BUY;
   levels[0].price=0;
   levels[0].volume=3;
   levels[0].volume_real=1.5;
   levels[1].type=BOOK_TYPE_SELL_MARKET;
   levels[1].price=0;
   levels[1].volume=8;
   levels[1].volume_real=0;
   Yes("Book inválido e ordem a mercado sem preço",false,IFPBookLevels(levels,view));
   N("Preço inválido contado",1,view.invalid_price);
   N("Ordem a mercado contada",1,view.ask_market);
   levels[0].price=10;
   levels[1].type=BOOK_TYPE_SELL;
   levels[1].price=11;
   Yes("Book válido",true,IFPBookLevels(levels,view));
   Check("Spread do book","1",IFPNum(view.ask-view.bid));
   ArrayCopy(different,levels);
   Yes("Snapshot igual",true,IFPSameBook(levels,different));
   different[1].volume+=1;
   Yes("Alteração somente de volume",false,IFPSameBook(levels,different));
   IFPThresholds limits;
   limits.samples=30;
   limits.aggression_coverage=80;
   limits.depth=2;
   limits.book_events=10;
   limits.book_changes=3;
   limits.idle_seconds=60;
   IFPQuality quality;
   IFPQuote quote={};
   IFPTickStats stats={};
   IFPBookEvidence book={};
   IFPAssess(limits,quote,stats,book,false,false,quality);
   Check("Sem dados conclusivos","U",quality.overall);
   quote.available=true;
   quote.sync_known=true;
   quote.synchronized=true;
   quote.tick.bid=10;
   quote.tick.ask=11;
   quote.tick.last=10;
   stats.records=30;
   stats.quotes=30;
   stats.valid_last=30;
   stats.timing_records=30;
   stats.interval_count=29;
   stats.millisecond_resolution=20;
   stats.maximum_ms=100;
   IFPAssess(limits,quote,stats,book,true,false,quality);
   Check("Cotação completa","A",quality.quote);
   Check("Cotação sem agressões mantém qualidade geral parcial","B",quality.overall);
   Check("Sem negócios em amostra representativa","D",quality.trade);
   stats.trades=30;
   stats.trade_real_records=30;
   book.attempted=true;
   IFPAssess(limits,quote,stats,book,true,false,quality);
   Check("Inscrição indisponível","N",quality.book);
   book.subscribed=true;
   book.sampled=true;
   book.valid_snapshots=15;
   book.depth=4;
   book.events=15;
   book.changes=5;
   IFPAssess(limits,quote,stats,book,true,false,quality);
   Check("Quatro capacidades completas","A",quality.overall);
   IFPAssess(limits,quote,stats,book,false,false,quality);
   Check("Fora do horário, apesar dos dados","U",quality.overall);
   IFPAssess(limits,quote,stats,book,true,true,quality);
   Check("Falha na amostra limita classificação histórica","U",quality.quote);
}

void ExportTests()
{
   Check("CSV sem escape","normal",IFPCsvField("normal"));
   Check("CSV ponto e vírgula","\"a;b\"",IFPCsvField("a;b"));
   Check("CSV aspas duplicadas","\"a\"\"b\"",IFPCsvField("a\"b"));
   Check("CSV quebra de linha","\"a\r\nb\"",IFPCsvField("a\r\nb"));
   Check("Decimal com ponto","13.25",IFPNum(13.25));
   Check("Datas determinísticas","2026-12-17T13:45:01",IFPDate(D'2026.12.17 13:45:01'));
   Check("Data indisponível",IFP_NA,IFPDate(0));
   Check("JSON caracteres de controle","\"a\\u000ab\\\"c\"",IFPJson("a\nb\"c"));
   Yes("Identidade da corretora preserva distinção após sanitizar",true,IFPPathPart("A/B")!=IFPPathPart("A:B"));
   Yes("Caminho sem separador injetado",true,StringFind(IFPPathPart("../A\\B"),"\\")<0);
   Yes("Resultados sintéticos isolados",true,StringFind(test_path,"WDO_IFP\\testes\\")==0);
   int error=0;
   int fixture_handle=IFPOpenPath(test_path,"fixture.csv",0,FILE_WRITE|FILE_TXT|FILE_ANSI,error);
   Yes("Arquivo de exportação aberto",true,fixture_handle!=INVALID_HANDLE);
   bool written=false;
   string content=IFP_NA;
   if(fixture_handle!=INVALID_HANDLE)
   {
      written=IFPWriteLine(fixture_handle,IFPCsvField("cotação;juros"));
      FileClose(fixture_handle);
      int read=IFPOpenPath(test_path,"fixture.csv",0,FILE_READ|FILE_TXT|FILE_ANSI,error);
      if(read!=INVALID_HANDLE)
      {
         content=FileReadString(read);
         FileClose(read);
      }
   }
   Yes("Escrita UTF-8",true,written);
   Check("Leitura UTF-8 round trip","\"cotação;juros\"",content);
   int missing=IFPOpenPath(test_path,"arquivo_ausente.txt",0,FILE_READ|FILE_TXT|FILE_ANSI,error);
   Yes("Arquivo ausente não obtém handle",true,missing==INVALID_HANDLE);
   Yes("Código de erro preservado",true,error!=0);
   if(missing!=INVALID_HANDLE) FileClose(missing);
   string path=test_path+"\\arquivo_ausente.txt";
   string detail=IFPFileDiagnostic("FileOpen","arquivo_ausente.txt",path,0,error,IFPFileError(error));
   Yes("Log FileOpen contém programa, caminho e comprimento",true,
       StringFind(detail,"programa="+MQLInfoString(MQL_PROGRAM_NAME)+" |")>=0 &&
       StringFind(detail,"arquivo=arquivo_ausente.txt | relativo="+path+" | comprimento_relativo="+IFPInt(StringLen(path)))>=0);
   Yes("Log FileOpen contém escopo, código, descrição e destino",true,
       StringFind(detail,"FILE_COMMON=false | codigo="+IFPInt(error)+" | descricao="+IFPFileError(error))>=0 &&
       StringFind(detail,"destino="+IFPSandboxRoot(0)+"\\"+test_path)>=0 &&
       StringFind(detail,"comprimento_absoluto_estimado=")>=0);
}

string ReadExport(const string path,const string name,const int flags=0,const int skip=0)
{
   if(path=="") return "";
   int error=0;
   int handle=IFPOpenPath(path,name,flags,FILE_READ|FILE_TXT|FILE_ANSI,error);
   if(handle==INVALID_HANDLE) return "";
   for(int i=0;i<skip && !FileIsEnding(handle);i++) FileReadString(handle);
   string line=FileReadString(handle);
   FileClose(handle);
   return line;
}

void ExportPathTests()
{
   const datetime stamp=D'2026.12.17 19:07:25';
   string long_name="";
   StringInit(long_name,400,'A');
   const string clear=IFPBrokerFolder("Clear Investimentos","ClearInvestimentos-DEMO");
   const string btg=IFPBrokerFolder("Banco BTG Pactual","BancoBTGPactual-PRD");
   N("Corretora longa tem diretório compacto",20,StringLen(IFPBrokerFolder(long_name,"Servidor")));
   N("Servidor longo tem diretório compacto",20,StringLen(IFPBrokerFolder("Corretora",long_name)));
   Yes("Corretora distinta após prefixo longo",true,IFPBrokerFolder(long_name+"X","S")!=IFPBrokerFolder(long_name+"Y","S"));
   Yes("Servidor distinto após prefixo longo",true,IFPBrokerFolder("C",long_name+"X")!=IFPBrokerFolder("C",long_name+"Y"));
   N("Identificador longo tem saída compacta",32,StringLen(IFPRunId(stamp,long_name,0)));
   Yes("Identificador sem relógio mantém formato",true,StringFind(IFPRunId(0,"semente",0),"19700101_000000_")==0);
   Yes("Sufixo longo ainda distingue execuções",true,IFPRunId(stamp,long_name+"X",0)!=IFPRunId(stamp,long_name+"Y",0));
   Yes("Isolamento Clear e BTG",true,StringFind(clear,"CLEAR-")==0 && StringFind(btg,"BTG-")==0 && clear!=btg);
   Yes("Servidores Clear ficam separados",true,clear!=IFPBrokerFolder("Clear Investimentos","ClearInvestimentos-PRD"));
   Yes("Chave da corretora e do servidor não é ambígua",true,IFPBrokerFolder("AB","C")!=IFPBrokerFolder("A","BC"));
   Yes("Identidade com caracteres inválidos é compactada",true,
       StringFind(IFPBrokerFolder("C<>:\"/\\|?*","../S"),"MT5-")==0);
   string relative="WDO_IFP/testes/relatorio.csv";
   Check("Normalização de separadores","",IFPValidatePath(relative,IFPSandboxRoot(0)));
   Check("Separadores normalizados","WDO_IFP\\testes\\relatorio.csv",relative);
   relative="WDO_IFP\\testes\\..\\fora.csv";
   Yes("Rejeita navegação para fora",true,IFPValidatePath(relative,IFPSandboxRoot(0))!="");
   relative="WDO_IFP\\testes\\\\relatorio.csv";
   Yes("Rejeita separadores duplicados",true,IFPValidatePath(relative,IFPSandboxRoot(0))!="");
   relative="WDO_IFP\\testes\\invalido?.csv";
   Yes("Rejeita nome de arquivo inválido",true,IFPValidatePath(relative,IFPSandboxRoot(0))!="");
   relative="WDO_IFP\\testes\\COM1.csv";
   Yes("Rejeita dispositivo reservado",true,IFPValidatePath(relative,IFPSandboxRoot(0))!="");
   relative="WDO_IFP\\"+StringSubstr(long_name,0,IFP_COMPONENT_BUDGET+1)+"\\relatorio.csv";
   Check("Valida limite por componente","componente vazio, inválido ou extenso",IFPValidatePath(relative,IFPSandboxRoot(0)));
   relative="WDO_IFP\\"+StringSubstr(long_name,0,IFP_RELATIVE_BUDGET)+"\\relatorio.csv";
   Check("Valida caminho relativo excessivo","orçamento relativo excedido",IFPValidatePath(relative,IFPSandboxRoot(0)));
   relative="WDO_IFP\\testes\\relatorio.csv";
   Check("Valida comprimento absoluto incluindo raiz","orçamento absoluto do Windows excedido",
         IFPValidatePath(relative,"C:\\"+StringSubstr(long_name,0,IFP_WINDOWS_PATH_BUDGET)));
   Yes("Raiz FILE_COMMON e escopo registrados",true,
       IFPSandboxRoot(FILE_COMMON)==TerminalInfoString(TERMINAL_COMMONDATA_PATH)+"\\Files" &&
       StringFind(IFPFileDiagnostic("FileOpen","relatorio.csv",relative,FILE_COMMON,5004,IFPFileError(5004)),
                  "FILE_COMMON=true | codigo=5004")>=0);
   int error=12345;
   int invalid=IFPOpenPath(test_path,"../fora.csv",0,FILE_WRITE|FILE_TXT|FILE_ANSI,error);
   Yes("Bloqueia FileOpen antes de usar caminho inválido",true,invalid==INVALID_HANDLE && error==0);
   if(invalid!=INVALID_HANDLE) FileClose(invalid);

   string base=test_path+"\\colisao";
   string first, first_id, second, second_id;
   bool reserved=IFPReserveRun(base,stamp,"semente",0,"prova.csv",first,first_id);
   bool retried=IFPReserveRun(base,stamp,"semente",0,"prova.csv",second,second_id);
   Yes("Cria diretórios aninhados e reserva execução",true,reserved &&
       FileIsExist(first+"\\run.lock") && first_id==IFPRunId(stamp,"semente",0));
   Yes("Colisão reserva o próximo identificador",true,retried && first!=second && second_id==IFPRunId(stamp,"semente",1));
   for(int i=2;i<IFP_RESERVATION_ATTEMPTS;i++)
      FolderCreate(base+"\\"+IFPRunId(stamp,"semente",i));
   Yes("Colisões esgotadas não reutilizam relatórios",false,
       IFPReserveRun(base,stamp,"semente",0,"prova.csv",second,second_id));

   IFPRun export_run;
   bool started=export_run.Start("teste",false,true);
   Yes("Cria manifesto inicial",true,started &&
        StringFind(ReadExport(export_run.RelativePath(),"run_manifest.json"),"\"state\":\"em_execucao\"")>=0);
   int csv=export_run.Open("prova.csv","legenda");
   Yes("Abre CSV de execução",true,csv!=INVALID_HANDLE);
   export_run.Row(csv,IFPCsvField("cotação;juros"));
   Yes("Finaliza pacote de relatórios",true,export_run.Finish("finalizado"));
   string manifest=ReadExport(export_run.RelativePath(),"run_manifest.json");
   Yes("Publica manifesto final UTF-8 com lista e versão",true,
       StringFind(manifest,"\"state\":\"finalizado\"")>=0 && StringFind(manifest,"\"prova.csv\"")>=0 &&
       StringFind(manifest,"\"program_version\":\""+IFP_VERSION+"\"")>=0 &&
       StringFind(manifest,"Corretora de teste – cotação")>=0 && StringFind(manifest,"Servidor de teste – juros")>=0);
   Check("Cabeçalho CSV preservado","schema_version;run_id;legenda",ReadExport(export_run.RelativePath(),"prova.csv"));
   string line=ReadExport(export_run.RelativePath(),"prova.csv",0,1);
   Yes("Linha CSV preserva esquema, ID e UTF-8",true,StringFind(line,IFP_SCHEMA+";")==0 &&
       StringFind(line,";\"cotação;juros\"")>0);

   IFPRun failed_run;
   bool failure_started=failed_run.Start("teste_falha",false,true);
   Yes("Simula destino de CSV obrigatório indisponível",true,failure_started &&
       FolderCreate(failed_run.RelativePath()+"\\bloqueado.csv"));
   Yes("Falha FileOpen impede sucesso de exportação",true,
       failed_run.Open("bloqueado.csv","legenda")==INVALID_HANDLE && !failed_run.ExportOK() &&
       !failed_run.Finish("finalizado"));
   Yes("Manifesto marca falha de exportação",true,
       StringFind(ReadExport(failed_run.RelativePath(),"run_manifest.json"),"\"state\":\"falha_exportacao\"")>=0);
}

void IdentifyFixture(IFPAsset &asset,const string name,const string description,const string path,
                     const string exchange,const ENUM_SYMBOL_CALC_MODE calculation,const string aliases="")
{
   ZeroMemory(asset);
   asset.name=name;
   asset.description=description;
   asset.path=path;
   asset.exchange=exchange;
   asset.calculation_known=true;
   asset.calculation=calculation;
   IFPClassify(name,aliases,"B3.",asset.match);
   IFPApplyDescriptionHint(description,asset.match);
   asset.kind=IFPInstrument(calculation,true,false,description,asset.match.family);
   IFPResolveIdentity(asset);
}

void InventoryRegressionTests()
{
   IFPAsset asset;
   string funds[]={"KNDI11","LRDI11","GLDI11","BODI11","CPDI11"};
   for(int i=0;i<ArraySize(funds);i++)
   {
      IdentifyFixture(asset,funds[i],"Fundo listado","BOVESPA\\A VISTA\\"+funds[i],"BVMF",SYMBOL_CALC_MODE_EXCH_STOCKS);
      Yes(funds[i]+" auditado fora da curva",true,asset.identity=="falso_positivo" &&
          asset.match.family=="" && !IFPCurveEligible(asset));
   }
   IdentifyFixture(asset,"FUNDO11","ETF de referência IBOVESPA","BOVESPA\\A VISTA","BVMF",SYMBOL_CALC_MODE_EXCH_STOCKS);
   Yes("Descrição com IBOV gera apenas indício",true,asset.identity=="revisao" && asset.match.hint=="IBOV" &&
       asset.match.family=="");
   IdentifyFixture(asset,"DI1F27","DI DE 1 DIA","BMF\\DI1F27","BVMF",SYMBOL_CALC_MODE_EXCH_FUTURES);
   Yes("Código DI1 e metadados confirmam contrato para a curva",true,IFPCurveEligible(asset));
   IFPAsset valid=asset;
   IdentifyFixture(asset,"DI1F27","Ativo à vista","BOVESPA\\A VISTA","BVMF",SYMBOL_CALC_MODE_EXCH_STOCKS);
   Yes("Código exato e modo à vista conflitantes",true,asset.identity=="falso_positivo" && !IFPCurveEligible(asset));
   IdentifyFixture(asset,"DI1F27","Future","CME\\DI1F27","CME",SYMBOL_CALC_MODE_EXCH_FUTURES);
   Yes("Mesmo código em outra bolsa exige revisão",true,asset.identity=="revisao" && !IFPCurveEligible(asset));
   IdentifyFixture(asset,"DI1F2A","DI DE 1 DIA","BMF","BVMF",SYMBOL_CALC_MODE_EXCH_FUTURES);
   Yes("Código de DI incompleto fica fora da curva",true,asset.identity=="revisao" && !IFPCurveEligible(asset));
   IdentifyFixture(asset,"DI1@N","DI DE 1 DIA","BMF\\SERIES CONTINUAS","BVMF",SYMBOL_CALC_MODE_EXCH_FUTURES);
   Yes("DI contínuo tem classificação própria",true,asset.identity=="continuo" && !IFPCurveEligible(asset));
   IdentifyFixture(asset,"DI1F27","DI DE 1 DIA","BMF\\SERIES CONTINUAS","BVMF",SYMBOL_CALC_MODE_EXCH_FUTURES);
   Yes("Caminho de série contínua prevalece sobre o código",true,asset.identity=="continuo" && !IFPCurveEligible(asset));
   IFPAsset rejected=asset;
   IdentifyFixture(asset,"B3.DI1F27.r","DI DE 1 DIA","BMF","BVMF",SYMBOL_CALC_MODE_EXCH_FUTURES);
   Yes("Sufixo novo exige revisão",true,asset.identity=="revisao" && !IFPCurveEligible(asset));
   IdentifyFixture(asset,"B3.DI1F27.r","DI DE 1 DIA","BMF","BVMF",SYMBOL_CALC_MODE_EXCH_FUTURES,"B3.DI1F27.r=DI1");
   Yes("Alias exato valida o sufixo com metadados",true,IFPCurveEligible(asset));
   IdentifyFixture(asset,"JUROSJAN","DI DE 1 DIA","BMF","BVMF",SYMBOL_CALC_MODE_EXCH_FUTURES,"JUROSJAN=DI1F27");
   Yes("Alias pode declarar o código DI1 completo",true,IFPCurveEligible(asset) && asset.match.year==2027);
   IdentifyFixture(asset,"JUROSJAN","DI DE 1 DIA","BMF","BVMF",SYMBOL_CALC_MODE_EXCH_FUTURES,"JUROSJAN=DI1");
   Yes("Alias sem mês não vira ponto da curva",true,!IFPCurveEligible(asset));

   const datetime now=D'2026.12.17 19:34';
   const datetime raw=D'2026.12.30 21:10:59';
   IFPMaturity maturity;
   IFPGetMaturity(0,0,0,now,maturity);
   Yes("Ativo sem vencimento fica sem prazo e horizonte",true,!maturity.days_known && maturity.horizon==IFP_NA);
   long sentinels[]={253402300799,LONG_MAX,LONG_MIN,2147483647,D'3000.12.31 23:59:59',D'2100.01.01'};
   for(int i=0;i<ArraySize(sentinels);i++)
   {
      IFPGetMaturity(2027,1,(datetime)sentinels[i],now,maturity);
      Yes("Sentinela ou data fora da faixa "+IFPInt(sentinels[i]),true,
          !IFPValidContractDate(sentinels[i]) && !maturity.days_known && maturity.horizon==IFP_NA);
   }
   IFPGetDI1Maturity(2027,1,true,raw,now,"","",maturity);
   Yes("Mês anterior sugere apenas último dia de negociação",true,
       maturity.validation=="potencial_ultimo_dia_negociacao" && maturity.last_trading_day==D'2026.12.30' &&
       maturity.comparison=="mes_anterior" && maturity.financial_date==0 && !maturity.days_known);
   IFPGetDI1Maturity(2027,1,false,raw,now,"","",maturity);
   Yes("Consulta de vencimento indisponível ignora valor residual",true,
       maturity.last_trading_day==0 && maturity.financial_date==0 && maturity.validation=="data_indisponivel");
   IFPGetDI1Maturity(2027,1,true,D'2027.01.04 10:30',now,"","",maturity);
   Yes("Mês coincidente não supre calendário financeiro",true,
       maturity.comparison=="mes_coincide" && !maturity.days_known && maturity.financial_date==0);
   IFPGetDI1Maturity(2027,1,true,D'2026.11.30',now,"","",maturity);
   Yes("Mês fora da convenção vira divergência real",true,maturity.validation=="servidor_diverge_mes_codigo" &&
       !maturity.days_known && maturity.last_trading_day==0);
   const string dates="2027-01=2026-12-30|2027-01-04";
   IFPGetDI1Maturity(2027,1,true,raw,now,dates,"",maturity);
   Yes("Datas sem fonte ficam sem validação financeira",true,maturity.financial_date==0 && !maturity.days_known);
   IFPGetDI1Maturity(2027,1,true,raw,now,dates,"Calendário sintético",maturity);
   Yes("Calendário distingue última negociação e vencimento financeiro",true,
       maturity.financial_date==D'2027.01.04' && maturity.last_trading_calendar==D'2026.12.30' &&
       maturity.validation=="servidor_coincide_ultimo_dia" && maturity.days_known && maturity.days==18);
   IFPGetDI1Maturity(2027,1,true,D'2027.01.04 20:00',now,dates,"Calendário sintético",maturity);
   Check("Timestamp pode coincidir com o próprio vencimento financeiro",
         "servidor_coincide_vencimento_financeiro",maturity.validation);
   IFPGetDI1Maturity(2027,1,true,D'2026.12.29 21:10',now,dates,"Calendário sintético",maturity);
   Yes("Divergência oficial preserva os dois últimos dias",true,maturity.validation=="servidor_diverge_calendario" &&
       maturity.last_trading_day==D'2026.12.29' && maturity.last_trading_calendar==D'2026.12.30');
   IFPGetDI1Maturity(2027,1,true,raw,now,"2027-01=2026-12-30|2027-02-30","Calendário sintético",maturity);
   Yes("Data de calendário inválida permanece NA",true,maturity.validation=="calendario_configurado_invalido" &&
       !maturity.days_known && maturity.financial_date==0);

   const string mapping="Clear|Servidor A|DI1=RATE_PERCENT;BTG|Servidor B|DI1=RATE_DECIMAL";
   string configuration;
   IFPUnit unit=IFPConfirmedUnit("DI1F27","DI1","Clear","Servidor A","",mapping,"Fonte sintética",configuration);
   Yes("Unidade configurada por corretora, servidor e família",true,unit==UNIT_PERCENT &&
       IFPBpsScale(unit)==100 && configuration=="corretora_servidor_familia");
   N("Servidor distinto não herda configuração",UNIT_UNKNOWN,
     IFPConfirmedUnit("DI1F27","DI1","Clear","Servidor B","",mapping,"Fonte sintética",configuration));
   N("Corretora distinta não herda configuração",UNIT_UNKNOWN,
     IFPConfirmedUnit("DI1F27","DI1","BTG","Servidor A","",mapping,"Fonte sintética",configuration));
   N("Corretora pode confirmar escala diferente",UNIT_DECIMAL,
     IFPConfirmedUnit("DI1F27","DI1","BTG","Servidor B","",mapping,"Fonte sintética",configuration));
   unit=IFPConfirmedUnit("DI1F27","DI1","Clear","Servidor A","DI1F27=PU",mapping,"Fonte sintética",configuration);
   Yes("Unidade de símbolo conserva precedência",true,unit==UNIT_PU && configuration=="simbolo_exato");
   N("Configuração de unidade sem fonte não confirma",UNIT_UNKNOWN,
     IFPConfirmedUnit("DI1F27","DI1","Clear","Servidor A","",mapping,"",configuration));
   N("Perfil LAST e tick size do DI1 indicam unidade provável",UNIT_PERCENT,IFPProbableUnit("DI1",true,3,0.005,13.652));
   N("Perfil incompatível mantém unidade provável indisponível",UNIT_UNKNOWN,IFPProbableUnit("DI1",true,2,0.05,13.652));
   string other[]={"DDI","DAP","FRC","OC1"};
   for(int i=0;i<ArraySize(other);i++)
      Yes("DI1 não determina a unidade de "+other[i],true,
          IFPProbableUnit(other[i],true,3,0.001,13.652)==UNIT_UNKNOWN &&
          IFPConfirmedUnit(other[i]+"F27",other[i],"Clear","Servidor A","",mapping,"Fonte sintética",configuration)==UNIT_UNKNOWN);

   IFPQuote quote={};
   quote.selected_known=true;
   Check("Snapshot de símbolo não selecionado","nao_selecionado",IFPQuoteStatus(quote));
   quote.selected=true;
   quote.sync_known=true;
   Check("Snapshot selecionado sem sincronização","nao_sincronizado",IFPQuoteStatus(quote));
   quote.tick_error=4304;
   Check("4304 indica último tick desconhecido","ultimo_tick_desconhecido",IFPQuoteStatus(quote));
   quote.tick_error=4303;
   Check("Falha de consulta é identificada separadamente","falha_consulta_tick",IFPQuoteStatus(quote));
   datetime day=D'2026.12.17', from=0, to=0;
   Yes("00:00 até 00:00 sem avanço é ambíguo",false,IFPSessionInterval(day,0,0,from,to));
   Yes("Grade de 24 horas preserva o avanço de dia",true,
       IFPSessionInterval(day,0,86400,from,to) && IFPFullDaySession(from,to));
   Yes("Sessão que cruza a meia-noite mantém limites",true,
       IFPSessionInterval(day,75600,28800,from,to) && to==day+115200 && !IFPFullDaySession(from,to));

   IFPRun run;
   bool started=run.Start("teste_inventario",false,true);
   int curve=run.Open("interest_rate_curve.csv",IFP_CURVE_HEADER);
   valid.expiry=raw;
   valid.expiry_known=true;
   valid.expiry_read=true;
   IFPTickStats stats={};
   ZeroMemory(quote);
   quote.available=true;
   quote.tick.last=13.652;
   IFPWriteCurve(run,curve,rejected,quote,now,"inventario","snapshot",stats,false,0);
   IFPWriteCurve(run,curve,valid,quote,now,"inventario","snapshot",stats,false,0);
   Yes("Exporta curva da regressão de inventário",true,started && curve!=INVALID_HANDLE && run.Finish("finalizado"));
   string row=ReadExport(run.RelativePath(),"interest_rate_curve.csv",0,1);
   Yes("Somente o contrato elegível é exportado",true,StringFind(row,";DI1F27;inventario;snapshot;")>0 &&
       ReadExport(run.RelativePath(),"interest_rate_curve.csv",0,2)=="");
   Yes("CSV conserva LAST e data do servidor com prazo financeiro NA",true,
       StringFind(row,";2026-12-30T21:10:59;mes_anterior;indeterminado;NA;NA;0;0;13.652;")>0);
}

void OnStart()
{
   string id;
   int error=0;
   if(!IFPReserveRun("WDO_IFP\\testes",TimeLocal(),IFPRunSeed("suite"),0,"deterministic_tests.csv",test_path,id))
      return;
   results=IFPOpenPath(test_path,"deterministic_tests.csv",0,FILE_WRITE|FILE_TXT|FILE_ANSI,error);
   if(results==INVALID_HANDLE) return;
   results_ok=IFPWriteLine(results,"teste;esperado;obtido;status");
   DiscoveryTests();
   InterestTests();
   TickTests();
   BookAndQualityTests();
   ExportTests();
   ExportPathTests();
   InventoryRegressionTests();
   string summary="executados="+IFPInt(executed)+";aprovados="+IFPInt(executed-failures)+";reprovados="+IFPInt(failures);
   ResetLastError();
   FileFlush(results);
   int flush_error=GetLastError();
   FileClose(results);
   if(!results_ok || flush_error!=0)
   {
      Print(IFPFileDiagnostic("gravação","deterministic_tests.csv",test_path+"\\deterministic_tests.csv",0,flush_error,
                              "relatório de testes incompleto"));
      return;
   }
   int file=IFPOpenPath(test_path,"test_summary.txt",0,FILE_WRITE|FILE_TXT|FILE_ANSI,error);
   if(file!=INVALID_HANDLE)
   {
      ResetLastError();
      bool written=IFPWriteLine(file,summary);
      error=GetLastError();
      FileClose(file);
      if(written)
         Print("IFP ",IFP_VERSION," testes determinísticos ",summary," | ",IFPSandboxRoot(0),"\\",test_path);
      else
         Print(IFPFileDiagnostic("FileWrite","test_summary.txt",test_path+"\\test_summary.txt",0,error,
                                 "resumo de testes incompleto"));
   }
}

