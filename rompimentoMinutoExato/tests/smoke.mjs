// Executes extracted PRODUCTION bodies with simulated MT5 APIs.
// Scalar declarations/casts and output references are adapted to JavaScript.
// Does not send real orders and does not replace Strategy Tester / real ticks.
import fs from 'node:fs';
import vm from 'node:vm';
import assert from 'node:assert/strict';
const root = new URL('../', import.meta.url);
const source = ['RompimentoMinutoExato_Comum.mqh', 'RompimentoMinutoExato_Expert.mq5']
  .map(f => fs.readFileSync(new URL(f, root), 'utf8')).join('\n')
  .replace(/\/\/[^\n]*|\/\*[\s\S]*?\*\//g, '');
const c = {};
const names = source.match(/\b(?:SYMBOL|ORDER|POSITION|DEAL|TRADE|TERMINAL|MQL|ACCOUNT|PERIOD|RME_PONTOS|TIME_DATE)[A-Z_0-9]*\b/g);
for (const name of names) c[name] = name;
Object.assign(c, { SYMBOL_EXPIRATION_SPECIFIED: 4, SYMBOL_EXPIRATION_DAY: 2,
  SYMBOL_FILLING_FOK: 1, SYMBOL_FILLING_IOC: 2,
  PERIOD_M1: 60, PERIOD_M5: 300, PERIOD_CURRENT: 0,
  _Symbol: 'WIN_TEST', _Period: 60, _Point: 1, _Digits: 0,
  MathAbs: Math.abs, MathRound: Math.round, MathCeil: Math.ceil, MathFloor: Math.floor,
  NormalizeDouble: (v, n) => Number(v.toFixed(n)),
  PeriodSeconds: v => v, TimeCurrent: () => c.now, TimeTradeServer: () => c.serverNow ?? c.now,
  Print() {}, PrintFormat() {}, ResetLastError() {}, GetLastError: () => 0,
  TimeToString: String, EnumToString: String, GlobalVariablesFlush() {}, EventKillTimer() {},
});
c.TimeToStruct = (t, out) => {
  const d = new Date(t * 1000);
  Object.assign(out, { year: d.getUTCFullYear(), mon: d.getUTCMonth() + 1, day: d.getUTCDate(),
    hour: d.getUTCHours(), min: d.getUTCMinutes(), sec: d.getUTCSeconds(), day_of_week: d.getUTCDay() });
  return true;
};
c.StructToTime = d => Date.UTC(d.year, d.mon - 1, d.day, d.hour, d.min, d.sec) / 1000;
c.GlobalVariableCheck = k => c.vars.has(k);
c.GlobalVariableGet = k => c.vars.get(k) ?? 0;
c.GlobalVariableSet = (k, v) => { c.vars.set(k, v); return c.now; };
c.GlobalVariableSetOnCondition = (k, v, old) => {
  if (!c.vars.has(k) || c.vars.get(k) !== old) return false;
  c.vars.set(k, v); return true;
};
c.SymbolInfoDouble = (_, p) => c.spec[p] ?? 0;
c.SymbolInfoInteger = (_, p) => c.spec[p] ?? 0;
c.TerminalInfoInteger = c.MQLInfoInteger = c.AccountInfoInteger = () => c.enabled;
c.SymbolInfoTick = (_, out) => { Object.assign(out, c.tick); return true; };
c.iBarShift = (_, tf, date, exact) => exact && c.ref?.time === date ? 1 : -1;
c.CopyRates = (_, tf, index, count, out) => {
  const bar = index === 0 ? c.current : c.ref;
  if (!bar) return 0;
  out[0] = { ...bar }; return 1;
};
c.PositionsTotal = () => c.positions.length;
c.PositionGetTicket = i => { c.selectedPosition = c.positions[i]; return c.selectedPosition?.id ?? 0; };
c.PositionGetString = c.PositionGetInteger = p => c.selectedPosition?.[p] ?? 0;
c.PositionGetDouble = p => c.selectedPosition?.[p] ?? 0;
c.OrdersTotal = () => c.orders.length;
c.OrderGetTicket = i => { c.selectedOrder = c.orders[i]; return c.selectedOrder?.id ?? 0; };
c.OrderSelect = id => { c.selectedOrder = c.orders.find(o => o.id === id); return !!c.selectedOrder; };
c.OrderGetString = c.OrderGetInteger = c.OrderGetDouble = p => c.selectedOrder?.[p] ?? 0;
c.HistorySelect = () => c.historyReady;
c.HistoryOrdersTotal = () => c.historyOrders.length;
c.HistoryOrderGetTicket = i => c.historyOrders[i].id;
c.HistoryOrderGetInteger = c.HistoryOrderGetString = (id, p) => c.historyOrders.find(o => o.id === id)?.[p] ?? 0;
c.HistoryDealsTotal = () => c.deals.length;
c.HistoryDealGetTicket = i => c.deals[i].id;
c.HistoryDealSelect = id => c.deals.some(d => d.id === id);
c.HistoryDealGetInteger = c.HistoryDealGetString = (id, p) => c.deals.find(d => d.id === id)?.[p] ?? 0;
c.OrderCheck = () => c.checkOK;
function order(id, extra = {}) {
  return { id, ORDER_SYMBOL: c._Symbol, ORDER_MAGIC: c.NumeroMagico,
    ORDER_TYPE: c.ORDER_TYPE_BUY_STOP, ORDER_PRICE_OPEN: 100105,
    ORDER_TIME_SETUP: c.now, ORDER_STATE: c.ORDER_STATE_PLACED,
    ORDER_VOLUME_CURRENT: 1, ORDER_VOLUME_INITIAL: 1, ...extra };
}
function deal(id, extra = {}) {
  return { id, DEAL_SYMBOL: c._Symbol, DEAL_MAGIC: c.NumeroMagico, DEAL_TYPE: c.DEAL_TYPE_BUY, ...extra };
}
function position(id, extra = {}) {
  return { id, POSITION_SYMBOL: c._Symbol, POSITION_MAGIC: c.NumeroMagico,
    POSITION_IDENTIFIER: id, POSITION_TIME: c.now, POSITION_TYPE: c.POSITION_TYPE_BUY,
    POSITION_VOLUME: 1, ...extra };
}
c.OrderSend = (req, out) => {
  if (req.action === c.TRADE_ACTION_REMOVE) {
    c.cancels.push(req.order);
    out.retcode = c.cancelOK ? c.TRADE_RETCODE_DONE : 'FAILED';
    if (c.cancelOK) c.orders = c.orders.filter(o => o.id !== req.order);
    return c.cancelOK;
  }
  if (req.action === c.TRADE_ACTION_DEAL) {
    c.closes.push({ ...req }); c.events.push('close');
    out.retcode = c.closeCode;
    if (c.closeCode === c.TRADE_RETCODE_PLACED) {
      const pos = c.positions.find(p => p.id === req.position);
      c.orders.push(order(900 + c.closes.length, { ORDER_TYPE: req.type,
        ORDER_POSITION_ID: pos.POSITION_IDENTIFIER }));
    } else if (c.closeCode === c.TRADE_RETCODE_DONE || c.closeCode === c.TRADE_RETCODE_DONE_PARTIAL) {
      const pos = c.positions.find(p => p.id === req.position);
      assert(pos, 'Closing request must identify an existing position');
      pos.POSITION_VOLUME -= Math.min(req.volume, c.closeVolume);
      c.positions = c.positions.filter(p => p.POSITION_VOLUME > 0);
    }
    return c.closeCode !== c.TRADE_RETCODE_TIMEOUT;
  }
  c.sends.push({ ...req });
  if (c.failSend === c.sends.length) { out.retcode = 'TIMEOUT'; return false; }
  out.retcode = c.TRADE_RETCODE_PLACED;
  out.order = 100 + c.sends.length;
  if (c.fillFirst && c.sends.length === 1)
    c.deals.push(deal(200, { DEAL_TYPE: req.type === c.ORDER_TYPE_BUY_STOP ? c.DEAL_TYPE_BUY : c.DEAL_TYPE_SELL }));
  else c.orders.push(order(out.order, { ORDER_TYPE: req.type, ORDER_PRICE_OPEN: req.price }));
  return true;
};
vm.createContext(c);
function load(name) {
  const m = new RegExp('(?:bool|double|void|int|datetime|ENUM_TIMEFRAMES)\\s+' + name + '\\s*\\(([^)]*)\\)\\s*\\{').exec(source);
  assert(m, 'Missing function ' + name);
  const start = m.index + m[0].length;
  let end = start, depth = 1;
  while (depth) { if (source[end] === '{') depth++; if (source[end] === '}') depth--; end++; }
  const args = m[1].split(',').filter(x => x.trim()).map(x => x.trim().match(/(\w+)$/)[1]);
  let body = source.slice(start, end - 1)
    .replace(/\((?:ulong|uint|int|long|double|datetime|ENUM_[A-Z_]+)\)/g, '')
    .replace(/\bMqlRates\s+(\w+)\[1\];/g, 'let $1=[{}];')
    .replace(/\b(?:MqlDateTime|MqlRates|MqlTick)\s+(\w+);/g, 'let $1={};')
    .replace(/\b(?:const\s+)?(?:bool|double|int|long|ulong|string|datetime|ENUM_[A-Z_]+|MqlTradeRequest|MqlTradeResult|MqlTradeCheckResult)\s+(\w+)/g, 'let $1')
    .replace('candle=barras[0];', 'Object.assign(candle,barras[0]);')
    .replace('RME_Niveis(referencia,compra,venda);', '({compra,venda}=RME_Niveis(referencia));');
  if (name === 'RME_Niveis') body += '\nreturn {compra,venda};';
  vm.runInContext(`function ${name}(${args.join(',')}) {${body}}`, c, { filename: name + '.production.mq5' });
}
for (const n of ['RME_Periodo', 'RME_ParametrosValidos', 'RME_InicioDia', 'RME_HorarioCandle',
  'RME_DiaPermitido', 'RME_Tick', 'RME_Arredondar', 'RME_Direcao', 'RME_Niveis', 'RME_LerCandle',
  'RME_Agora', 'RME_HorarioZeragem', 'RME_ZeragemValida',
  'RME_OrdemPropria', 'RME_PosicaoPropria', 'RME_HaPosicaoPropria', 'RME_SimboloOcupado',
  'RME_HaFechamentoEmCurso', 'RME_FecharPosicoesVencidas',
  'RME_CancelarPendentes', 'RME_Sincronizar', 'RME_ManterPendentes', 'RME_ReservarDia',
  'RME_Validade', 'RME_PrepararPedido', 'RME_ConferirPedido', 'RME_Enviar', 'RME_VolumeValido',
  'RME_RecuperarPendente', 'OnTick', 'OnTimer', 'OnTradeTransaction']) load(n);
const day = Date.UTC(2026, 10, 23) / 1000; // Monday, server calendar simulated as UTC.
function reset() {
  Object.assign(c, { now: day + 10 * 3600 + 16 * 60, chaveDia: 'TEST', inicioExecucao: day,
    diaAtual: 0, tentativaHoje: false, executouHoje: false, historicoPronto: false,
    limpezaObrigatoria: false, abortarSetupHoje: false, ultimoLogCancelamento: 0,
    proximaTentativaZeragem: 0, serverNow: undefined, HoraZeragem: 17, MinutoZeragem: 0,
    NumeroMagico: 2026112201, Lotes: 1, StopPontos: 500, AlvoPontos: 50,
    UnidadePontos: c.RME_PONTOS_PRECO, PeriodoCandle: c.PERIOD_M1, HoraCandle: 10, MinutoCandle: 15,
    NegociarSegunda: true, NegociarTerca: true, NegociarQuarta: true, NegociarQuinta: true, NegociarSexta: true,
    enabled: true, historyReady: true, checkOK: true, cancelOK: true, fillFirst: false, failSend: 0,
    vars: new Map([['TEST', 0]]), orders: [], positions: [], deals: [], historyOrders: [], sends: [], cancels: [],
    closes: [], events: [], closeCode: c.TRADE_RETCODE_DONE, closeVolume: Infinity,
    _Point: 1, _Digits: 0,
    spec: { SYMBOL_TRADE_TICK_SIZE: 5, SYMBOL_VOLUME_MIN: 1, SYMBOL_VOLUME_MAX: 100,
      SYMBOL_VOLUME_STEP: 1, SYMBOL_EXPIRATION_MODE: 6, SYMBOL_TRADE_STOPS_LEVEL: 0,
      SYMBOL_FILLING_MODE: 3, SYMBOL_TRADE_EXEMODE: c.SYMBOL_TRADE_EXECUTION_MARKET },
    tick: { bid: 100020, ask: 100025 },
    ref: { time: day + 10 * 3600 + 15 * 60, open: 100020, close: 100050, high: 100100, low: 100000 },
    current: { time: day + 10 * 3600 + 16 * 60, high: 100050, low: 100010 },
  });
}
let passed = 0;
function test(name, fn) { reset(); fn(); passed++; console.log('PASS ' + name); }
test('weekday flags and weekends', () => {
  for (let i = 0; i < 7; i++) assert.equal(c.RME_DiaPermitido(day + i * 86400), i < 5);
  c.NegociarSegunda = false; assert.equal(c.RME_DiaPermitido(day), false);
});
test('exact server date and candle time', () => {
  assert.equal(c.RME_InicioDia(c.now), day);
  assert.equal(c.RME_HorarioCandle(c.now), c.ref.time);
});
test('invalid time, daily timeframe and candle crossing midnight', () => {
  assert(c.RME_ParametrosValidos());
  c.MinutoCandle = 60; assert(!c.RME_ParametrosValidos());
  c.MinutoCandle = 15; c.PeriodoCandle = 86400; assert(!c.RME_ParametrosValidos());
  c.PeriodoCandle = 300; c.HoraCandle = 23; c.MinutoCandle = 59; assert(!c.RME_ParametrosValidos());
});
test('exact one-tick breakout levels and outward rounding', () => {
  const levels = c.RME_Niveis(c.ref);
  assert.equal(levels.compra, 100105); assert.equal(levels.venda, 99995);
  assert.equal(c.RME_Arredondar(100102, true), 100105);
  assert.equal(c.RME_Arredondar(100102, false), 100100);
});
test('reference candle cannot be replaced by a neighboring bar', () => {
  const bar = {}; assert(c.RME_LerCandle(day, bar)); assert.equal(bar.high, 100100);
  c.ref.time--; assert(!c.RME_LerCandle(day, {}));
});
test('buy and sell SL/TP defaults', () => {
  c.diaAtual = day;
  const buy = {}, sell = {};
  assert(c.RME_PrepararPedido(true, 100105, buy)); assert(c.RME_PrepararPedido(false, 99995, sell));
  assert.equal(buy.sl, 99605); assert.equal(buy.tp, 100155);
  assert.equal(sell.sl, 100495); assert.equal(sell.tp, 99945);
  assert.equal(buy.expiration, day + 17 * 3600);
});
test('MT5 point conversion and fractional ticks', () => {
  c.diaAtual = day; c._Point = 0.01; c._Digits = 2; c.spec.SYMBOL_TRADE_TICK_SIZE = 0.05;
  c.UnidadePontos = c.RME_PONTOS_MT5;
  const req = {}; c.RME_PrepararPedido(true, 100.05, req);
  assert.equal(req.sl, 95.05); assert.equal(req.tp, 100.55);
});
test('DAY expiration fallback and rejection of GTC-only symbols', () => {
  const req = {}; c.spec.SYMBOL_EXPIRATION_MODE = 2;
  assert(c.RME_Validade(req)); assert.equal(req.type_time, c.ORDER_TIME_DAY);
  c.spec.SYMBOL_EXPIRATION_MODE = 1; assert(!c.RME_Validade({}));
});
test('volume step and bounds', () => {
  assert(c.RME_VolumeValido()); c.Lotes = 0.5; assert(!c.RME_VolumeValido());
  c.Lotes = 101; assert(!c.RME_VolumeValido());
  c.Lotes = 1.25; c.spec.SYMBOL_VOLUME_STEP = 0.25; assert(c.RME_VolumeValido());
});
test('no order before candle close', () => {
  c.now--; c.OnTick(); assert.equal(c.sends.length, 0);
});
test('positive candle submits only buy stop once at high plus one tick', () => {
  c.OnTick(); c.OnTick(); assert.equal(c.sends.length, 1);
  assert.equal(c.sends[0].type, c.ORDER_TYPE_BUY_STOP);
  assert.equal(c.sends[0].price, 100105);
  assert.equal(c.vars.get('TEST'), day);
});
test('negative candle submits only sell stop once at low minus one tick', () => {
  c.ref.open = 100050; c.ref.close = 100020;
  c.OnTick(); c.OnTick(); assert.equal(c.sends.length, 1);
  const sell = c.sends[0];
  assert.equal(sell.type, c.ORDER_TYPE_SELL_STOP); assert.equal(sell.price, 99995);
  assert.equal(sell.sl, 100495); assert.equal(sell.tp, 99945);
});
test('doji submits no orders and reserves day across restart', () => {
  c.ref.close = c.ref.open; c.OnTick(); c.OnTick();
  assert.equal(c.sends.length, 0); assert.equal(c.vars.get('TEST'), day);
  c.tentativaHoje = false; c.ref.close += 5; c.OnTick(); assert.equal(c.sends.length, 0);
});
test('direction uses candle body even with large opposite wick', () => {
  assert.equal(c.RME_Direcao({ open: 100, close: 105, high: 200, low: 99 }), 1);
  assert.equal(c.RME_Direcao({ open: 105, close: 100, high: 106, low: 0 }), -1);
  assert.equal(c.RME_Direcao({ open: 100, close: 100, high: 200, low: 0 }), 0);
});
test('disabled day never arms', () => {
  c.NegociarSegunda = false; c.OnTick(); assert.equal(c.sends.length, 0);
});
test('late attachment and stale signal never arm', () => {
  c.inicioExecucao = c.now + 1; c.now += 2; c.OnTick(); assert.equal(c.sends.length, 0);
  reset(); c.now += 60; c.OnTick(); assert.equal(c.sends.length, 0);
});
test('missing exact candle does not arm', () => {
  c.ref.time--; c.OnTick(); assert.equal(c.sends.length, 0);
});
test('breakout before submission skips the day', () => {
  c.current.high = 100105; c.OnTick(); assert.equal(c.sends.length, 0);
  c.current.high = 100050; c.OnTick(); assert.equal(c.sends.length, 0);
});
test('sell breakout before submission skips the day', () => {
  c.ref.open = 100050; c.ref.close = 100020; c.current.low = 99995;
  c.OnTick(); c.current.low = 100010; c.OnTick(); assert.equal(c.sends.length, 0);
});
test('opposite breakout does not block a buy', () => {
  c.current.low = 99995; c.OnTick();
  assert.equal(c.sends.length, 1); assert.equal(c.sends[0].type, c.ORDER_TYPE_BUY_STOP);
});
test('opposite breakout does not block a sell', () => {
  c.ref.open = 100050; c.ref.close = 100020; c.current.high = 100105; c.OnTick();
  assert.equal(c.sends.length, 1); assert.equal(c.sends[0].type, c.ORDER_TYPE_SELL_STOP);
});
test('buy validates only buy quote distance', () => {
  c.tick.bid = 99990; c.tick.ask = 100000; c.OnTick(); assert.equal(c.sends.length, 1);
});
test('sell validates only sell quote distance', () => {
  c.ref.open = 100050; c.ref.close = 100020;
  c.tick.bid = 100100; c.tick.ask = 100110; c.OnTick(); assert.equal(c.sends.length, 1);
});
test('external symbol exposure blocks setup without touching it', () => {
  c.orders.push(order(9, { ORDER_MAGIC: 999 })); c.OnTick();
  assert.equal(c.sends.length, 0); assert.equal(c.orders.length, 1);
});
test('unavailable history never releases an entry', () => {
  c.historyReady = false; c.OnTick(); assert.equal(c.sends.length, 0);
});
test('broker stop distance rejects setup without shifting levels', () => {
  c.spec.SYMBOL_TRADE_STOPS_LEVEL = 100; c.OnTick(); assert.equal(c.sends.length, 0);
});
test('OrderCheck failure does not retry on later ticks', () => {
  c.checkOK = false; c.OnTick(); c.checkOK = true; c.OnTick(); assert.equal(c.sends.length, 0);
});
test('immediate fill still submits only one request and consumes day', () => {
  c.fillFirst = true; c.OnTick(); assert.equal(c.sends.length, 1); assert(c.executouHoje);
});
test('failed single request never resends', () => {
  c.failSend = 1; c.OnTick(); assert.equal(c.orders.length, 0); assert(c.abortarSetupHoje);
  c.OnTick(); assert.equal(c.sends.length, 1);
});
test('timeout cleanup also catches a late order acknowledgement', () => {
  c.failSend = 1; c.OnTick(); assert(c.abortarSetupHoje);
  c.orders.push(order(301)); c.OnTimer(); assert.equal(c.orders.length, 0);
});
test('buy fill cancels all remaining pendings including partial remainder', () => {
  c.OnTick(); c.deals.push(deal(777));
  c.OnTradeTransaction({ type: c.TRADE_TRANSACTION_DEAL_ADD, deal: 777 }, {}, {});
  assert.equal(c.orders.length, 0); assert(c.executouHoje);
  c.OnTick(); assert.equal(c.sends.length, 1);
});
test('sell fill clears remainder and blocks reentry', () => {
  c.ref.open = 100050; c.ref.close = 100020;
  c.OnTick(); c.deals.push(deal(777, { DEAL_TYPE: c.DEAL_TYPE_SELL }));
  c.OnTradeTransaction({ type: c.TRADE_TRANSACTION_DEAL_ADD, deal: 777 }, {}, {});
  assert.equal(c.orders.length, 0);
  c.OnTick(); assert.equal(c.sends.length, 1);
});
test('cancellation rejection is retried by timer', () => {
  c.OnTick(); c.deals.push(deal(777)); c.cancelOK = false; c.OnTimer();
  assert.equal(c.orders.length, 1); c.cancelOK = true; c.OnTimer(); assert.equal(c.orders.length, 0);
});
test('partial volume is sufficient to trigger remainder cleanup', () => {
  c.orders.push(order(9, { ORDER_VOLUME_CURRENT: 0.5 })); c.OnTimer(); assert.equal(c.orders.length, 0);
});
test('persistent reservation prevents rearming after restart', () => {
  c.vars.set('TEST', day); c.OnTick(); assert.equal(c.sends.length, 0);
});
test('history prevents rearming even if terminal variable was lost', () => {
  c.historyOrders.push(order(9, { ORDER_STATE: c.ORDER_STATE_CANCELED }));
  c.OnTick(); assert.equal(c.sends.length, 0);
});
test('deal history blocks second operation even with no open position', () => {
  c.deals.push(deal(777)); c.OnTick(); assert.equal(c.sends.length, 0);
});
test('single matching buy is preserved across restart without resending', () => {
  c.orders.push(order(9)); c.RME_RecuperarPendente(); c.OnTick();
  assert.equal(c.orders.length, 1); assert.equal(c.sends.length, 0);
});
test('single matching sell is preserved across restart', () => {
  c.ref.open = 100050; c.ref.close = 100020;
  c.orders.push(order(9, { ORDER_TYPE: c.ORDER_TYPE_SELL_STOP, ORDER_PRICE_OPEN: 99995 }));
  c.RME_RecuperarPendente(); assert.equal(c.orders.length, 1);
});
test('legacy pair is canceled during restart recovery without reentry', () => {
  c.orders.push(order(9), order(10, { ORDER_TYPE: c.ORDER_TYPE_SELL_STOP }));
  c.RME_ManterPendentes(); c.RME_RecuperarPendente(); c.OnTick();
  assert.equal(c.orders.length, 0); assert.equal(c.sends.length, 0);
});
test('wrong direction, price, early order, doji or missing reference cancels recovery', () => {
  for (const mutate of [
    () => { c.orders[0].ORDER_TYPE = c.ORDER_TYPE_SELL_STOP; },
    () => { c.orders[0].ORDER_PRICE_OPEN += 5; },
    () => { c.orders[0].ORDER_TIME_SETUP = c.now - 1; },
    () => { c.ref.close = c.ref.open; },
    () => { c.ref.time--; },
    () => { c.NegociarSegunda = false; },
  ]) {
    reset(); c.orders.push(order(9)); mutate(); c.RME_RecuperarPendente();
    assert.equal(c.orders.length, 0); assert(c.abortarSetupHoje);
  }
});
test('old pendings are removed without deleting foreign orders', () => {
  c.orders.push(order(9, { ORDER_TIME_SETUP: day - 1 }), order(10, { ORDER_MAGIC: 999 }));
  c.OnTimer(); assert.equal(c.orders.length, 1); assert.equal(c.orders[0].id, 10);
});
test('new server day releases previous reservation', () => {
  c.vars.set('TEST', day); c.diaAtual = day; c.tentativaHoje = true; c.abortarSetupHoje = true;
  c.now += 86400; c.ref.time += 86400; c.current.time += 86400;
  c.OnTick(); assert.equal(c.sends.length, 1); assert(!c.abortarSetupHoje);
});
test('daily close validates time and uses configured server hour', () => {
  assert(c.RME_ZeragemValida()); assert.equal(c.RME_HorarioZeragem(c.now), day + 17 * 3600);
  for (const [h, m] of [[-1, 0], [24, 0], [17, -1], [17, 60]]) {
    c.HoraZeragem = h; c.MinutoZeragem = m; assert(!c.RME_ZeragemValida());
  }
  c.HoraZeragem = 16; c.MinutoZeragem = 45;
  assert.equal(c.RME_HorarioZeragem(c.now), day + 16 * 3600 + 45 * 60);
});
test('no liquidation before 17 and exact boundary cancels book and closes buy', () => {
  const opened = c.now;
  c.positions.push(position(501, { POSITION_TIME: opened }));
  c.now = day + 17 * 3600 - 1;
  c.OnTimer(); assert.equal(c.closes.length, 0); assert.equal(c.positions.length, 1);
  c.orders.push(order(601)); c.now++;
  c.OnTimer();
  assert.equal(c.orders.length, 0); assert.equal(c.positions.length, 0);
  assert.equal(c.closes.length, 1); assert.equal(c.closes[0].position, 501);
  assert.equal(c.closes[0].type, c.ORDER_TYPE_SELL); assert.equal(c.closes[0].price, c.tick.bid);
  assert.equal(c.closes[0].volume, 1); assert.equal(c.closes[0].type_filling, c.ORDER_FILLING_FOK);
  assert(c.tentativaHoje); assert(c.abortarSetupHoje); assert.equal(c.vars.get('TEST'), day);
  c.OnTick(); c.OnTimer(); assert.equal(c.closes.length, 1); assert.equal(c.sends.length, 0);
});
test('sell position is closed by buy at ask with its full volume', () => {
  c.positions.push(position(501, { POSITION_TYPE: c.POSITION_TYPE_SELL, POSITION_VOLUME: 3 }));
  c.now = day + 17 * 3600; c.OnTick();
  assert.equal(c.closes.length, 1); assert.equal(c.closes[0].type, c.ORDER_TYPE_BUY);
  assert.equal(c.closes[0].price, c.tick.ask); assert.equal(c.closes[0].volume, 3);
  assert.equal(c.positions.length, 0);
});
test('book-only order is canceled at 17 with no opening or closing deal', () => {
  c.OnTick(); assert.equal(c.orders.length, 1);
  c.now = day + 17 * 3600; c.OnTimer();
  assert.equal(c.orders.length, 0); assert.equal(c.closes.length, 0); assert.equal(c.sends.length, 1);
});
test('liquidation affects only own symbol and magic, including multiple hedging tickets', () => {
  c.positions.push(position(501), position(502, { POSITION_TYPE: c.POSITION_TYPE_SELL }),
    position(503, { POSITION_MAGIC: 999 }), position(504, { POSITION_SYMBOL: 'OTHER' }));
  c.orders.push(order(601), order(602, { ORDER_MAGIC: 999 }), order(603, { ORDER_SYMBOL: 'OTHER' }));
  c.now = day + 17 * 3600; c.OnTimer();
  assert.deepEqual(c.closes.map(r => r.position).sort(), [501, 502]);
  assert.deepEqual(c.positions.map(p => p.id), [503, 504]);
  assert.deepEqual(c.orders.map(o => o.id), [602, 603]);
});
test('timer clock liquidates even if symbol last tick is before 17', () => {
  c.positions.push(position(501)); c.serverNow = day + 17 * 3600;
  c.OnTimer(); assert.equal(c.positions.length, 0); assert.equal(c.closes.length, 1);
  assert(c.now < c.serverNow); c.OnTick(); assert.equal(c.sends.length, 0);
});
test('server clock falls back to last tick only when unavailable', () => {
  c.serverNow = 0; assert.equal(c.RME_Agora(), c.now);
});
test('reconnect after cutoff liquidates without history or enabled trading day', () => {
  c.positions.push(position(501)); c.orders.push(order(601));
  c.now = day + 18 * 3600; c.historyReady = false; c.NegociarSegunda = false;
  c.OnTimer(); assert.equal(c.orders.length, 0); assert.equal(c.positions.length, 0);
  assert.equal(c.sends.length, 0);
});
test('late reference candle cannot create an entry after liquidation time', () => {
  c.now = day + 17 * 3600; c.HoraCandle = 16; c.MinutoCandle = 59;
  c.ref.time = c.now - 60; c.current.time = c.now;
  c.OnTick(); assert.equal(c.sends.length, 0);
});
test('cutoff crossed during broker validation blocks the send', () => {
  const original = c.OrderCheck;
  try {
    c.OrderCheck = () => { c.serverNow = day + 17 * 3600; return true; };
    c.OnTick(); assert.equal(c.sends.length, 0);
  } finally { c.OrderCheck = original; }
});
test('late fill and pending acknowledgement after cutoff are cleaned up', () => {
  c.now = day + 17 * 3600; c.OnTimer();
  c.orders.push(order(601));
  c.OnTradeTransaction({ type: c.TRADE_TRANSACTION_ORDER_ADD, order: 601 }, {}, {});
  assert.equal(c.orders.length, 0);
  c.positions.push(position(501)); c.now++; c.OnTimer(); assert.equal(c.positions.length, 0);
});
test('rejected close and failed cancellation retry until both clear', () => {
  c.positions.push(position(501)); c.orders.push(order(601));
  c.now = day + 17 * 3600; c.closeCode = c.TRADE_RETCODE_MARKET_CLOSED; c.cancelOK = false;
  c.OnTimer(); assert.equal(c.positions.length, 1); assert.equal(c.orders.length, 1);
  c.now++; c.closeCode = c.TRADE_RETCODE_DONE; c.cancelOK = true;
  c.OnTimer(); assert.equal(c.positions.length, 0); assert.equal(c.orders.length, 0);
  assert.equal(c.closes.length, 2);
});
test('partial close retries only the remaining volume using IOC', () => {
  c.positions.push(position(501)); c.spec.SYMBOL_FILLING_MODE = 2;
  c.now = day + 17 * 3600; c.closeCode = c.TRADE_RETCODE_DONE_PARTIAL; c.closeVolume = 0.5;
  c.OnTimer(); assert.equal(c.positions[0].POSITION_VOLUME, 0.5);
  c.OnTick(); assert.equal(c.closes.length, 1);
  c.now++; c.closeCode = c.TRADE_RETCODE_DONE; c.OnTimer();
  assert.equal(c.closes[1].volume, 0.5); assert.equal(c.closes[1].type_filling, c.ORDER_FILLING_IOC);
  assert.equal(c.positions.length, 0);
});
test('timeout waits for reconciliation before repeating a close', () => {
  c.positions.push(position(501)); c.now = day + 17 * 3600; c.closeCode = c.TRADE_RETCODE_TIMEOUT;
  c.OnTimer(); c.now += 29; c.OnTimer(); assert.equal(c.closes.length, 1);
  c.closeCode = c.TRADE_RETCODE_DONE; c.now++; c.OnTimer();
  assert.equal(c.closes.length, 2); assert.equal(c.positions.length, 0);
});
test('accepted market closing order is preserved without duplicate requests', () => {
  c.positions.push(position(501)); c.now = day + 17 * 3600; c.closeCode = c.TRADE_RETCODE_PLACED;
  c.OnTimer(); assert.equal(c.orders.length, 1);
  c.now += 30; c.OnTimer(); assert.equal(c.closes.length, 1); assert.equal(c.orders.length, 1);
  assert.equal(c.cancels.length, 0);
  c.orders = []; c.closeCode = c.TRADE_RETCODE_DONE; c.now++; c.OnTimer();
  assert.equal(c.positions.length, 0); assert.equal(c.closes.length, 2);
});
test('exchange RETURN fallback and unsupported market filling are respected', () => {
  c.positions.push(position(501)); c.now = day + 17 * 3600; c.spec.SYMBOL_FILLING_MODE = 0;
  c.OnTimer(); assert.equal(c.closes.length, 0);
  c.now++; c.spec.SYMBOL_TRADE_EXEMODE = c.SYMBOL_TRADE_EXECUTION_EXCHANGE; c.OnTimer();
  assert.equal(c.closes.length, 1); assert.equal(c.closes[0].type_filling, c.ORDER_FILLING_RETURN);
});
test('disabled autotrading defers liquidation until trading is available', () => {
  c.positions.push(position(501)); c.now = day + 17 * 3600; c.enabled = false;
  c.OnTimer(); assert.equal(c.closes.length, 0);
  c.enabled = true; c.OnTimer(); assert.equal(c.positions.length, 0);
});
test('missed liquidation is retried next morning even before daily cutoff', () => {
  c.positions.push(position(501)); c.now += 86400;
  c.OnTimer(); assert.equal(c.positions.length, 0); assert.equal(c.closes.length, 1);
});
test('new day permits setup after previous day was liquidated', () => {
  c.now = day + 17 * 3600; c.OnTimer(); assert(c.abortarSetupHoje);
  c.now = day + 86400 + 10 * 3600 + 16 * 60;
  c.ref.time += 86400; c.current.time += 86400; c.OnTick();
  assert.equal(c.sends.length, 1); assert(!c.abortarSetupHoje);
});
console.log(`\n${passed} scenarios passed (simulated broker; no real orders).`);
