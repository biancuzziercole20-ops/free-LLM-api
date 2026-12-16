//+------------------------------------------------------------------+
//| Baricentro_Momentum_XAUUSD_v3_01_no_lond_integrato.mq5           |
//| Baricentro Momentum XAUUSD M15 — versione 3.01, variante         |
//| v3_no_lond: SESSIONE LONDRA ESCLUSA 08:00-15:30 ROMA.            |
//| Zero ingressi in [08:00,15:30) Roma (controllo alla chiusura M15 |
//| e all'invio), nessun filtro WT/ER. Incroci in entrambi gli ordini.|
//| Corpo comune: MQL5\Include\BaricentroV3\BV3_EA_Body.mqh         |
//+------------------------------------------------------------------+
#property copyright   "Baricentro Momentum XAUUSD"
#property version     "3.01"
#property description "Baricentro Momentum XAUUSD v3.01 — variante v3_no_lond."
#property description "SESSIONE LONDRA ESCLUSA 08:00-15:30 ROMA: nessun ingresso nella finestra."
#property description "Baricentro (SMA 10 HL2) + conferma Alligator, M15 chiuse, SL/TP 100/150 pip."
#property description "Stop -4% persistente fino alla conferma del reset FTMO (servizio MetriX separato)."

#define BV3_NO_LOND
#define BV3_VARIANT_NAME "v3_no_lond"
// BV3_EA_Body.mqh
//+------------------------------------------------------------------+
//| BV3_EA_Body.mqh — Baricentro Momentum XAUUSD v3.00               |
//| Corpo comune delle due varianti v3 (principale e _no_lond).      |
//| Derivato da Baricentro_Momentum_XAUUSD_v1.03.mq5 (SHA-256        |
//| 9106f64670d2b0c6b7b16aeb4bcfe3d5425166f47400abda942632644d823a2b)|
//| con le stesse regole di segnale, Alligator, M15, inversioni,     |
//| venerdi, size e limite giornaliero della 1.03. Aggiunte v3:      |
//|  - profilo SL/TP fissato all'invio e conservato per posizione    |
//|  - Londra [08:00,15:30) Roma: max 2 ingressi effettivi, TP 100,  |
//|    ER + HOLD e WaveTrend 10/21/4 (solo variante principale)      |
//|  - variante _no_lond: zero ingressi in [08:00,15:30) Roma        |
//|  - stop -4% persistente per conto fino alla conferma del reset   |
//|    FTMO (Account MetriX, servizio separato), anche al riavvio    |
//|  - decisione unica pre-ingresso (pannello = log = invio)         |
//| Incluso da MQL5\Experts\Baricentro_Momentum_XAUUSD_v3*.mq5.      |
//+------------------------------------------------------------------+
#ifndef BV3_EA_BODY_MQH
#define BV3_EA_BODY_MQH

#ifdef BV3_NO_LOND
   #define BV3_VARIANT      BV3_VARIANT_NO_LOND
   #ifndef BV3_VARIANT_NAME
      #define BV3_VARIANT_NAME "v3_no_lond"
   #endif
#else
   #define BV3_VARIANT      BV3_VARIANT_MAIN
   #ifndef BV3_VARIANT_NAME
      #define BV3_VARIANT_NAME "v3"
   #endif
#endif

// BV3_Mt5.mqh
//+------------------------------------------------------------------+
//| BV3_Mt5.mqh — Baricentro Momentum XAUUSD v3.00                   |
//| Adattatore MT5 del core v3: persistenza (Common\Files + latch    |
//| GlobalVariable), ricostruzione quota Londra da ordini/deal,      |
//| esposizione dell'intero conto con OrderCalcProfit, rischio della |
//| nuova gamba, giorni di trading FTMO, snapshot MetriX, log once.  |
//| Non contiene logica di segnale: quella resta della base 1.03.    |
//| La conversione server -> Roma è quella della 1.03, passata qui   |
//| come puntatore a funzione (BV3_ServerToRomeFn).                  |
//+------------------------------------------------------------------+
#ifndef BV3_MT5_MQH
#define BV3_MT5_MQH

// BV3_Core.mqh
//+------------------------------------------------------------------+
//| BV3_Core.mqh — Baricentro Momentum XAUUSD v3.00                  |
//| Logica pura della v3 (nessuna chiamata di trading):              |
//|  - finestra Londra [08:00,15:30) Europe/Rome, variante no_lond   |
//|  - quota di due ingressi effettivi Londra (ledger idempotente)   |
//|  - profili SL/TP Londra / ordinario in pip strategia (0.10)      |
//|  - filtro ER + HOLD (solo Londra)                                |
//|  - WaveTrend 10/21/4 (solo Londra, variante principale)          |
//|  - stop interno -4% persistente + attesa reset FTMO              |
//|  - soglie FTMO 2-Step, decisione unica pre-ingresso, Summary     |
//|  - parsing della pagina MetriX condivisa e verifica del reset    |
//| Compila in MQL5 e in g++ (test host) grazie a BV3_Compat.mqh.    |
//+------------------------------------------------------------------+
#ifndef BV3_CORE_MQH
#define BV3_CORE_MQH

#ifndef BV3_HOST_TEST
// BV3_Compat.mqh
//+------------------------------------------------------------------+
//| BV3_Compat.mqh — Baricentro Momentum XAUUSD v3.00                |
//| Macro di compatibilità: lo stesso sorgente del core compila in   |
//| MetaEditor (MQL5) e, per i test logici, in g++ (BV3_HOST_TEST).  |
//+------------------------------------------------------------------+
#ifndef BV3_COMPAT_MQH
#define BV3_COMPAT_MQH

#ifdef BV3_HOST_TEST
   // Le definizioni host arrivano da tests/mql_shim.h
#else
   #define BV3_ARR(T,n)  T n[]
   #define BV3_CARR(T,n) const T &n[]
   #define BV3_RARR(T,n) T &n[]
#endif

#endif


#endif

#define BV3_VERSION "3.01"
#define BV3_EPS     0.0000001

//--- varianti, versi, profili ----------------------------------------
#define BV3_VARIANT_MAIN     0
#define BV3_VARIANT_NO_LOND  1

#define BV3_NONE   0
#define BV3_BUY    1
#define BV3_SELL  -1

#define BV3_PROFILE_ORDINARY 0
#define BV3_PROFILE_LONDON   1
#define BV3_PROFILE_LEGACY   2   // posizione 1.03 aperta prima del passaggio alla v3

// LondonWTMode (input enum dell'EA)
enum ENUM_BV3_LONDON_WT_MODE
  {
   DIREZIONE = 0,               // BUY: WT1[1] > WT2[1]; SELL: WT1[1] < WT2[1]
   INCROCIO_STESSA_BARRA = 1    // in più WT1[2] <= WT2[2] (BUY) / WT1[2] >= WT2[2] (SELL)
  };

// esito della decisione unica pre-ingresso
#define BV3_V_PUO_APRIRE        0
#define BV3_V_ATTESA_SEGNALE    1
#define BV3_V_BLOCCATO          2
#define BV3_V_NON_VERIFICABILE  3

string BV3_SideName(int side) { return side == BV3_BUY ? "BUY" : (side == BV3_SELL ? "SELL" : "-"); }
string BV3_ProfileName(int p)
  {
   if(p == BV3_PROFILE_LONDON) return "LONDRA";
   if(p == BV3_PROFILE_LEGACY) return "1.03";
   return "ORDINARIO";
  }
string BV3_VerdictName(int v)
  {
   if(v == BV3_V_PUO_APRIRE) return "PUÒ APRIRE";
   if(v == BV3_V_ATTESA_SEGNALE) return "ATTESA SEGNALE";
   if(v == BV3_V_BLOCCATO) return "BLOCCATO";
   return "NON VERIFICABILE";
  }

//====================================================================
// 1. TEMPO — Europe/Rome (regola UE), modello server FTMO, finestre
//====================================================================
// Ultima domenica del mese (00:00 della data), tempo "naive".
datetime BV3_LastSunday(int year, int month)
  {
   MqlDateTime s; s.year = year; s.mon = month + 1; s.day = 1; s.hour = 0; s.min = 0; s.sec = 0;
   if(month == 12) { s.year = year + 1; s.mon = 1; }
   s.day_of_week = 0; s.day_of_year = 0;
   datetime firstNext = StructToTime(s);
   datetime d = firstNext - 86400;
   MqlDateTime t; TimeToStruct(d, t);
   return d - t.day_of_week * 86400;
  }
// n-esima domenica del mese (n>=1), 00:00
datetime BV3_NthSunday(int year, int month, int n)
  {
   MqlDateTime s; s.year = year; s.mon = month; s.day = 1; s.hour = 0; s.min = 0; s.sec = 0; s.day_of_week = 0; s.day_of_year = 0;
   datetime first = StructToTime(s);
   MqlDateTime t; TimeToStruct(first, t);
   int add = (7 - t.day_of_week) % 7;
   return first + (add + 7 * (n - 1)) * 86400;
  }
// Ora legale UE: dall'ultima domenica di marzo 01:00 UTC all'ultima di ottobre 01:00 UTC.
bool BV3_IsEuDstUtc(datetime utc)
  {
   MqlDateTime s; TimeToStruct(utc, s);
   datetime a = BV3_LastSunday(s.year, 3) + 3600;
   datetime b = BV3_LastSunday(s.year, 10) + 3600;
   return utc >= a && utc < b;
  }
// Riferimento UTC -> Europe/Rome (= CE(S)T, stesso calendario di FTMO/Praga).
datetime BV3_UtcToRome(datetime utc) { return utc + (BV3_IsEuDstUtc(utc) ? 7200 : 3600); }
// Modello server FTMO osservato (tabella UTCtoServerTime della pagina MetriX):
// GMT+3 dalla 2a domenica di marzo 07:00 UTC alla 1a di novembre 06:00 UTC, altrimenti GMT+2.
bool BV3_IsUsDstUtc(datetime utc)
  {
   MqlDateTime s; TimeToStruct(utc, s);
   datetime a = BV3_NthSunday(s.year, 3, 2) + 7 * 3600;
   datetime b = BV3_NthSunday(s.year, 11, 1) + 6 * 3600;
   return utc >= a && utc < b;
  }
datetime BV3_FtmoServerToUtc(datetime server)
  {
   datetime u3 = server - 3 * 3600;
   if(BV3_IsUsDstUtc(u3)) return u3;
   return server - 2 * 3600;
  }
datetime BV3_UtcToFtmoServer(datetime utc) { return utc + (BV3_IsUsDstUtc(utc) ? 3 * 3600 : 2 * 3600); }

int BV3_SecOfDay(datetime t) { MqlDateTime s; TimeToStruct(t, s); return s.hour * 3600 + s.min * 60 + s.sec; }
int BV3_DayKey(datetime t)   { MqlDateTime s; TimeToStruct(t, s); return s.year * 10000 + s.mon * 100 + s.day; }
// finestra [startSec, endSec) sull'ora di Roma
bool BV3_InWindow(datetime rome, int startSec, int endSec)
  {
   int x = BV3_SecOfDay(rome);
   return x >= startSec && x < endSec;
  }
#define BV3_LONDON_START_SEC (8 * 3600)
#define BV3_LONDON_END_SEC   (15 * 3600 + 30 * 60)
bool BV3_InLondon(datetime rome) { return BV3_InWindow(rome, BV3_LONDON_START_SEC, BV3_LONDON_END_SEC); }

string BV3_Two(int x) { return (x < 10 ? "0" : "") + IntegerToString(x); }
string BV3_FmtTime(datetime t)
  {
   MqlDateTime s; TimeToStruct(t, s);
   return IntegerToString(s.year) + "-" + BV3_Two(s.mon) + "-" + BV3_Two(s.day) + " " +
          BV3_Two(s.hour) + ":" + BV3_Two(s.min) + ":" + BV3_Two(s.sec);
  }
string BV3_FmtMoney(double x) { return DoubleToString(x, 2); }

// ISO-8601 "2026-12-09T23:00:03Z" / "...+01:00" -> UTC. Ritorna 0 se non valido.
datetime BV3_ParseIso8601(string s)
  {
   if(StringLen(s) < 19) return 0;
   MqlDateTime t;
   t.year = (int)StringToInteger(StringSubstr(s, 0, 4));
   t.mon  = (int)StringToInteger(StringSubstr(s, 5, 2));
   t.day  = (int)StringToInteger(StringSubstr(s, 8, 2));
   t.hour = (int)StringToInteger(StringSubstr(s, 11, 2));
   t.min  = (int)StringToInteger(StringSubstr(s, 14, 2));
   t.sec  = (int)StringToInteger(StringSubstr(s, 17, 2));
   t.day_of_week = 0; t.day_of_year = 0;
   if(t.year < 2000 || t.mon < 1 || t.mon > 12 || t.day < 1 || t.day > 31) return 0;
   datetime v = StructToTime(t);
   int i = 19;
   if(i < StringLen(s) && StringGetCharacter(s, i) == '.')
      while(i < StringLen(s) && StringGetCharacter(s, i) != 'Z' && StringGetCharacter(s, i) != '+' && StringGetCharacter(s, i) != '-') i++;
   if(i >= StringLen(s)) return 0;               // senza fuso: non attribuibile
   int c = StringGetCharacter(s, i);
   if(c == 'Z') return v;
   if(c == '+' || c == '-')
     {
      int hh = (int)StringToInteger(StringSubstr(s, i + 1, 2));
      int mm = (int)StringToInteger(StringSubstr(s, i + 4, 2));
      int off = hh * 3600 + mm * 60;
      return c == '+' ? v - off : v + off;
     }
   return 0;
  }

//====================================================================
// 2. INDICATORI DI RIFERIMENTO (per test e verifica incrociata 1.03)
//    Serie cronologiche: indice 0 = barra più vecchia.
//====================================================================
// Baricentro = SMA(HL2, period) sulla barra i (nessuno spostamento)
double BV3_SmaHl2(BV3_CARR(double, h), BV3_CARR(double, l), int i, int period)
  {
   if(i - period + 1 < 0) return 0.0;
   double s = 0.0;
   for(int k = i - period + 1; k <= i; k++) s += (h[k] + l[k]) / 2.0;
   return s / period;
  }
// SMMA(HL2, period) calcolata su ogni barra: seme = SMA dei primi 'period' valori.
void BV3_SmmaHl2(BV3_CARR(double, h), BV3_CARR(double, l), int period, BV3_RARR(double, out))
  {
   int n = ArraySize(h);
   ArrayResize(out, n);
   for(int i = 0; i < n; i++)
     {
      double p = (h[i] + l[i]) / 2.0;
      if(i < period - 1) { out[i] = 0.0; continue; }
      if(i == period - 1) { out[i] = BV3_SmaHl2(h, l, i, period); continue; }
      out[i] = (out[i - 1] * (period - 1) + p) / period;
     }
  }
// Livello Alligator visibile sulla barra i con spostamento +shift: valore calcolato
// sulla barra i-shift (spostamento applicato una sola volta, nessun dato futuro).
double BV3_AlligatorLevelAt(BV3_CARR(double, smma), int i, int shift, int period)
  {
   int j = i - shift;
   if(j < period - 1) return 0.0;
   return smma[j];
  }
// Setup Baricentro: BUY se Open < B < Close, SELL se Close < B < Open (contatto esatto = nessun setup)
int BV3_BaricentroSetup(double open, double close, double bari)
  {
   if(open < bari && bari < close) return BV3_BUY;
   if(close < bari && bari < open) return BV3_SELL;
   return BV3_NONE;
  }
// Attraversamento del corpo su una linea Alligator (stessa regola del corpo)
int BV3_BodyCross(double open, double close, double line)
  {
   if(line <= 0.0) return BV3_NONE;
   return BV3_BaricentroSetup(open, close, line);
  }

// Modello di riferimento della base: setup valido solo se Baricentro e conferma Alligator
// hanno lo stesso verso (frattali, AO/AC e altre etichette Profitunity non sono input).
int BV3_CombineSetup(int bariSide, int alligatorConfirmSide)
  {
   if(bariSide != BV3_NONE && bariSide == alligatorConfirmSide) return bariSide;
   return BV3_NONE;
  }

//====================================================================
// 3. FILTRO ER + HOLD (solo Londra)
//====================================================================
// ER = |C[1]-C[13]| / sum_{i=1..12} |C[i]-C[i+1]| con serie cronologica:
// C[1] = closes[idx], C[13] = closes[idx-12]. Denominatore zero -> ER = 0.
double BV3_EfficiencyRatio(BV3_CARR(double, c), int idx, int len)
  {
   if(idx - len < 0) return -1.0;
   double num = MathAbs(c[idx] - c[idx - len]);
   double den = 0.0;
   for(int k = idx; k > idx - len; k--) den += MathAbs(c[k] - c[k - 1]);
   if(den <= 0.0) return 0.0;
   return num / den;
  }

class CBV3ErRegime
  {
private:
   int      m_len;
   double   m_enter, m_exit;
   int      m_need;
   bool     m_ready;
   bool     m_lateral;
   int      m_streak;
   datetime m_unlockBar;
   datetime m_lastBar;
   double   m_lastEr;
public:
            CBV3ErRegime() { Init(12, 0.25, 0.40, 2); }
   void     Init(int len, double enterLe, double exitGe, int need)
     {
      m_len = len; m_enter = enterLe; m_exit = exitGe; m_need = need;
      m_ready = false; m_lateral = false; m_streak = 0; m_unlockBar = 0; m_lastBar = 0; m_lastEr = -1.0;
     }
   int      Len() const { return m_len; }
   bool     Ready() const { return m_ready; }
   bool     Lateral() const { return m_lateral; }
   int      Streak() const { return m_streak; }
   datetime UnlockBar() const { return m_unlockBar; }
   datetime LastBar() const { return m_lastBar; }
   double   LastEr() const { return m_lastEr; }
   // Una chiusura M15 (in ordine cronologico, mai la candela aperta)
   void     OnBarClose(datetime barTime, double er)
     {
      if(er < 0.0) return;
      if(barTime <= m_lastBar && m_lastBar != 0) return;   // idempotente
      m_lastBar = barTime; m_lastEr = er; m_ready = true;
      if(!m_lateral)
        {
         if(er <= m_enter) { m_lateral = true; m_streak = 0; }
        }
      else
        {
         if(er >= m_exit)
           {
            m_streak++;
            if(m_streak >= m_need) { m_lateral = false; m_unlockBar = barTime; m_streak = 0; }
           }
         else m_streak = 0;
        }
     }
   // Ricostruzione cronologica completa da barre chiuse (anche prima delle 08:00)
   void     Rebuild(BV3_CARR(datetime, t), BV3_CARR(double, c))
     {
      Init(m_len, m_enter, m_exit, m_need);
      int n = ArraySize(c);
      for(int i = m_len; i < n; i++) OnBarClose(t[i], BV3_EfficiencyRatio(c, i, m_len));
     }
   string   RegimeName() const { if(!m_ready) return "ER n/d"; return m_lateral ? "LATERALE" : "OPERATIVO"; }
  };

//====================================================================
// 4. WAVETREND 10/21/4 (solo Londra, variante principale)
//====================================================================
// AP=(H+L+C)/3, ESA=EMA(AP,n1), D=EMA(|AP-ESA|,n1), CI=(AP-ESA)/(0.015*D) (D=0 -> CI=0),
// WT1=EMA(CI,n2), WT2=SMA(WT1,n3). EMA con seme = primo valore; valid[] = false nel riscaldamento.
void BV3_ComputeWaveTrend(BV3_CARR(double, h), BV3_CARR(double, l), BV3_CARR(double, c),
                          int n1, int n2, int n3, int warmup,
                          BV3_RARR(double, wt1), BV3_RARR(double, wt2), BV3_RARR(bool, valid))
  {
   int n = ArraySize(c);
   ArrayResize(wt1, n); ArrayResize(wt2, n); ArrayResize(valid, n);
   double a1 = 2.0 / (n1 + 1.0), a2 = 2.0 / (n2 + 1.0);
   double esa = 0.0, d = 0.0, tci = 0.0;
   for(int i = 0; i < n; i++)
     {
      double ap = (h[i] + l[i] + c[i]) / 3.0;
      if(i == 0) esa = ap; else esa = a1 * ap + (1.0 - a1) * esa;
      double dev = MathAbs(ap - esa);
      if(i == 0) d = dev; else d = a1 * dev + (1.0 - a1) * d;
      double ci = (d > 0.0) ? (ap - esa) / (0.015 * d) : 0.0;
      if(!MathIsValidNumber(ci)) ci = 0.0;
      if(i == 0) tci = ci; else tci = a2 * ci + (1.0 - a2) * tci;
      wt1[i] = tci;
      if(i >= n3 - 1)
        {
         double s = 0.0;
         for(int k = i - n3 + 1; k <= i; k++) s += wt1[k];
         wt2[i] = s / n3;
        }
      else wt2[i] = 0.0;
      valid[i] = (i >= warmup && i >= n3 - 1 && MathIsValidNumber(wt1[i]) && MathIsValidNumber(wt2[i]));
     }
  }

struct BV3_WtCheck
  {
   bool   valid;       // dati sufficienti e numerici
   double wt1_1, wt2_1, wt1_2, wt2_2;
   int    mode;
   int    side;
   bool   pass;
   string why;
  };
// valori congelati sulla barra del setup ([1]) e sulla precedente ([2])
void BV3_WtDecide(int side, int mode, bool valid, double wt1_1, double wt2_1, double wt1_2, double wt2_2, BV3_WtCheck &o)
  {
   o.valid = valid; o.wt1_1 = wt1_1; o.wt2_1 = wt2_1; o.wt1_2 = wt1_2; o.wt2_2 = wt2_2;
   o.mode = mode; o.side = side; o.pass = false; o.why = "";
   if(!valid) { o.why = "WT dati non validi"; return; }
   if(side == BV3_BUY)
     {
      if(!(wt1_1 > wt2_1)) { o.why = (wt1_1 == wt2_1) ? "WT neutro (WT1=WT2)" : "WT contrario (WT1<WT2)"; return; }
      if(mode == INCROCIO_STESSA_BARRA && !(wt1_2 <= wt2_2)) { o.why = "WT senza incrocio sulla barra"; return; }
      o.pass = true; o.why = "WT concorde"; return;
     }
   if(side == BV3_SELL)
     {
      if(!(wt1_1 < wt2_1)) { o.why = (wt1_1 == wt2_1) ? "WT neutro (WT1=WT2)" : "WT contrario (WT1>WT2)"; return; }
      if(mode == INCROCIO_STESSA_BARRA && !(wt1_2 >= wt2_2)) { o.why = "WT senza incrocio sulla barra"; return; }
      o.pass = true; o.why = "WT concorde"; return;
     }
   o.why = "verso assente";
  }

//====================================================================
// 5. LIVELLI SL/TP E PROFILO (pip strategia, NON _Point)
//====================================================================
double BV3_RoundToTick(double price, double tick)
  {
   if(tick <= 0.0) return price;
   return MathRound(price / tick) * tick;
  }
void BV3_Levels(int side, double price, double pipSize, double slPips, double tpPips, double tick, double &sl, double &tp)
  {
   double sd = slPips * pipSize, td = tpPips * pipSize;
   if(side == BV3_BUY)  { sl = price - sd; tp = price + td; }
   else                 { sl = price + sd; tp = price - td; }
   if(slPips <= 0.0) sl = 0.0; else sl = BV3_RoundToTick(sl, tick);
   if(tpPips <= 0.0) tp = 0.0; else tp = BV3_RoundToTick(tp, tick);
  }
// Distanze di una posizione: dipendono SOLO dal profilo fissato all'ingresso (mai dall'ora corrente)
double BV3_ProfileTpPips(int profile, double londonTp, double ordinaryTp, double legacyTp)
  {
   if(profile == BV3_PROFILE_LONDON) return londonTp;
   if(profile == BV3_PROFILE_LEGACY) return legacyTp;
   return ordinaryTp;
  }
double BV3_ProfileSlPips(int profile, double londonSl, double ordinarySl, double legacySl)
  {
   if(profile == BV3_PROFILE_LONDON) return londonSl;
   if(profile == BV3_PROFILE_LEGACY) return legacySl;
   return ordinarySl;
  }
// Profilo fissato all'invio: Londra se l'istante di invio (Roma) cade nella finestra
// e la variante è la principale. La no_lond non invia mai in finestra.
int BV3_ProfileAtSend(int variant, datetime romeSend)
  {
   if(variant == BV3_VARIANT_MAIN && BV3_InLondon(romeSend)) return BV3_PROFILE_LONDON;
   return BV3_PROFILE_ORDINARY;
  }
// Commento d'ingresso v3: "<prefisso> <B|S> <chiusura M15 del segnale> <L|O>" (<= 31 caratteri).
// I primi tre campi sono la chiave idempotente della 1.03 (SignalKey); il quarto fissa il profilo.
string BV3_EntryComment(string prefix, int side, datetime signalClose, int profile)
  {
   string t = prefix;
   t += (side == BV3_BUY) ? " B " : " S ";
   t += IntegerToString((long)signalClose);
   t += (profile == BV3_PROFILE_LONDON) ? " L" : " O";
   return t;
  }
// Identificatore stabile della richiesta (una per chiave di segnale)
long BV3_ReqId(int side, datetime signalClose) { return (long)signalClose * 10 + (side == BV3_BUY ? 1 : 2); }
int  BV3_ReqSide(long reqId) { return (reqId % 10 == 1) ? BV3_BUY : BV3_SELL; }
datetime BV3_ReqClose(long reqId) { return (datetime)(reqId / 10); }
// Profilo dal commento: LONDON/ORDINARY per ingressi v3, LEGACY per il formato 1.03
// "<prefisso> <B|S> <chiusura>" (o suffisso alterato), -1 se non è un ingresso dell'EA.
int BV3_ParseEntryComment(string c, string prefix, int &side, datetime &signalClose)
  {
   side = BV3_NONE; signalClose = 0;
   string p = prefix + " ";
   if(StringLen(prefix) == 0 || StringFind(c, p) != 0) return -1;
   string rest = StringSubstr(c, StringLen(p));
   if(StringLen(rest) < 3) return -1;
   int sc = StringGetCharacter(rest, 0);
   if((sc != 'B' && sc != 'S') || StringGetCharacter(rest, 1) != ' ') return -1;
   rest = StringSubstr(rest, 2);
   int sp = StringFind(rest, " ");
   string num = (sp < 0) ? rest : StringSubstr(rest, 0, sp);
   if(StringLen(num) == 0) return -1;
   for(int i = 0; i < StringLen(num); i++)
     {
      int ch = StringGetCharacter(num, i);
      if(ch < '0' || ch > '9') return -1;
     }
   side = (sc == 'B') ? BV3_BUY : BV3_SELL;
   signalClose = (datetime)StringToInteger(num);
   if(sp < 0) return BV3_PROFILE_LEGACY;
   string suf = StringSubstr(rest, sp + 1);
   int f = StringGetCharacter(suf, 0);
   bool alone = (StringLen(suf) == 1 || StringGetCharacter(suf, 1) == ' ');
   if(f == 'L' && alone) return BV3_PROFILE_LONDON;
   if(f == 'O' && alone) return BV3_PROFILE_ORDINARY;
   return BV3_PROFILE_LEGACY;    // suffisso sconosciuto: livelli esistenti conservati
  }

//====================================================================
// 6. VARIANTI: gate di sessione al segnale e all'invio
//====================================================================
// La no_lond scarta segnali con chiusura M15 in [08:00,15:30) e qualunque invio in finestra.
bool BV3_SessionAllowsSignal(int variant, datetime romeBarClose, string &why)
  {
   why = "";
   if(variant == BV3_VARIANT_NO_LOND && BV3_InLondon(romeBarClose))
     { why = "SESSIONE LONDRA ESCLUSA 08:00–15:30 ROMA"; return false; }
   return true;
  }
bool BV3_SessionAllowsSend(int variant, datetime romeSend, string &why)
  {
   why = "";
   if(variant == BV3_VARIANT_NO_LOND && BV3_InLondon(romeSend))
     { why = "SESSIONE LONDRA ESCLUSA 08:00–15:30 ROMA"; return false; }
   return true;
  }
// Richiesta ancora da trasmettere quando cambia la finestra:
//  0 = invia con profilo invariato, 1 = rivaluta con regole Londra, 2 = scarta
int BV3_PendingOnWindowChange(int variant, int profileAtCreation, datetime romeNow)
  {
   int now = BV3_ProfileAtSend(variant, romeNow);
   if(variant == BV3_VARIANT_NO_LOND && BV3_InLondon(romeNow)) return 2;
   if(profileAtCreation == BV3_PROFILE_LONDON && now == BV3_PROFILE_ORDINARY) return 2;
   if(profileAtCreation == BV3_PROFILE_ORDINARY && now == BV3_PROFILE_LONDON) return 1;
   return 0;
  }

//====================================================================
// 7. QUOTA LONDRA — ledger idempotente per (conto, simbolo, magic, giorno Roma)
//====================================================================
#define BV3_Q_RESERVED  1   // richiesta in volo (slot riservato)
#define BV3_Q_FILLED    2   // ingresso eseguito (anche parziale)
#define BV3_Q_UNCERTAIN 3   // esito ignoto: blocca nuovi invii Londra

struct BV3_QuotaEntry
  {
   long     reqId;
   long     orderTicket;
   long     positionId;
   int      state;
   datetime sendRome;
  };

class CBV3LondonQuota
  {
private:
   long     m_login;
   string   m_symbol;
   long     m_magic;
   int      m_day;
   int      m_cap;
   bool     m_reconciled;
   BV3_ARR(BV3_QuotaEntry, m_e);
   int      Find(long reqId, long orderTicket) const
     {
      for(int i = 0; i < ArraySize(m_e); i++)
        {
         if(reqId != 0 && m_e[i].reqId == reqId) return i;
         if(orderTicket != 0 && m_e[i].orderTicket == orderTicket) return i;
        }
      return -1;
     }
   void     RemoveAt(int k)
     {
      int n = ArraySize(m_e);
      for(int i = k; i < n - 1; i++) m_e[i] = m_e[i + 1];
      ArrayResize(m_e, n - 1);
     }
public:
            CBV3LondonQuota() { m_login = 0; m_symbol = ""; m_magic = 0; m_day = 0; m_cap = 2; m_reconciled = false; ArrayResize(m_e, 0); }
   void     Setup(long login, string symbol, long magic, int cap)
     { m_login = login; m_symbol = symbol; m_magic = magic; m_cap = cap; }
   string   Key() const { return IntegerToString(m_login) + "_" + m_symbol + "_" + IntegerToString(m_magic) + "_" + IntegerToString(m_day); }
   int      Day() const { return m_day; }
   int      Cap() const { return m_cap; }
   // nuovo giorno di Roma: azzera (le richieste incerte del giorno prima restano da riconciliare a parte)
   void     StartDay(int dayKey) { if(dayKey != m_day) { m_day = dayKey; ArrayResize(m_e, 0); m_reconciled = false; } }
   void     SetReconciled(bool r) { m_reconciled = r; }
   bool     Reconciled() const { return m_reconciled; }
   int      Used() const { return ArraySize(m_e); }       // eseguiti + in volo + incerti
   int      Filled() const { int k = 0; for(int i = 0; i < ArraySize(m_e); i++) if(m_e[i].state == BV3_Q_FILLED) k++; return k; }
   bool     HasUncertain() const { for(int i = 0; i < ArraySize(m_e); i++) if(m_e[i].state == BV3_Q_UNCERTAIN) return true; return false; }
   bool     HasInFlight() const { for(int i = 0; i < ArraySize(m_e); i++) if(m_e[i].state == BV3_Q_RESERVED) return true; return false; }
   // disponibilità da verificare PRIMA di chiudere una posizione da invertire
   bool     CanSend(string &why) const
     {
      if(!m_reconciled) { why = "quota Londra non riconciliata"; return false; }
      if(HasUncertain()) { why = "quota Londra: esito d'ordine incerto"; return false; }
      if(HasInFlight()) { why = "quota Londra: richiesta già in volo"; return false; }
      if(Used() >= m_cap) { why = "quota Londra " + IntegerToString(Used()) + "/" + IntegerToString(m_cap); return false; }
      why = ""; return true;
     }
   bool     Reserve(long reqId, datetime sendRome)
     {
      string w; if(!CanSend(w)) return false;
      int n = ArraySize(m_e); ArrayResize(m_e, n + 1);
      m_e[n].reqId = reqId; m_e[n].orderTicket = 0; m_e[n].positionId = 0; m_e[n].state = BV3_Q_RESERVED; m_e[n].sendRome = sendRome;
      return true;
     }
   void     OnOrderTicket(long reqId, long orderTicket) { int i = Find(reqId, 0); if(i >= 0) m_e[i].orderTicket = orderTicket; }
   // deal d'ingresso (anche parziale o duplicato): una sola unità per ordine
   void     OnEntryDeal(long reqId, long orderTicket, long positionId)
     {
      int i = Find(reqId, orderTicket);
      if(i < 0) return;     // ordine non Londra o non di questo ledger
      m_e[i].state = BV3_Q_FILLED;
      if(orderTicket != 0) m_e[i].orderTicket = orderTicket;
      if(positionId != 0) m_e[i].positionId = positionId;
     }
   // rifiuto o cancellazione senza alcun fill: libera lo slot
   void     OnNoFill(long reqId, long orderTicket)
     {
      int i = Find(reqId, orderTicket);
      if(i >= 0 && m_e[i].state != BV3_Q_FILLED) RemoveAt(i);
     }
   void     OnUncertain(long reqId) { int i = Find(reqId, 0); if(i >= 0 && m_e[i].state != BV3_Q_FILLED) m_e[i].state = BV3_Q_UNCERTAIN; }
   // aggiunta da ricostruzione storica (ordini/deal identificabili dello stesso EA)
   void     AddFromHistory(long reqId, long orderTicket, long positionId, bool filled, datetime sendRome)
     {
      int i = Find(reqId, orderTicket);
      if(i >= 0) { if(filled) m_e[i].state = BV3_Q_FILLED; return; }
      int n = ArraySize(m_e); ArrayResize(m_e, n + 1);
      m_e[n].reqId = reqId; m_e[n].orderTicket = orderTicket; m_e[n].positionId = positionId;
      m_e[n].state = filled ? BV3_Q_FILLED : BV3_Q_RESERVED; m_e[n].sendRome = sendRome;
     }
   // persistenza delle sole voci non ricostruibili dalla storia (in volo / incerte)
   string   Serialize() const
     {
      string s = "day=" + IntegerToString(m_day) + "\n";
      for(int i = 0; i < ArraySize(m_e); i++)
         if(m_e[i].state != BV3_Q_FILLED)
            s += "q=" + IntegerToString(m_e[i].reqId) + "," + IntegerToString(m_e[i].orderTicket) + "," +
                 IntegerToString(m_e[i].state) + "," + IntegerToString((long)m_e[i].sendRome) + "\n";
      return s;
     }
   int      PendingCount() const { int k = 0; for(int i = 0; i < ArraySize(m_e); i++) if(m_e[i].state != BV3_Q_FILLED) k++; return k; }
   void     RestorePending(long reqId, long orderTicket, int state, datetime sendRome)
     {
      if(Find(reqId, orderTicket) >= 0) return;
      int n = ArraySize(m_e); ArrayResize(m_e, n + 1);
      m_e[n].reqId = reqId; m_e[n].orderTicket = orderTicket; m_e[n].positionId = 0;
      m_e[n].state = (state == BV3_Q_RESERVED) ? BV3_Q_UNCERTAIN : state;   // in volo al riavvio = incerto
      m_e[n].sendRome = sendRome;
     }
   string   Text() const { return IntegerToString(Used()) + "/" + IntegerToString(m_cap); }
   int      Count() const { return ArraySize(m_e); }
   bool     EntryAt(int i, BV3_QuotaEntry &e) const { if(i < 0 || i >= ArraySize(m_e)) return false; e = m_e[i]; return true; }
   // risoluzione esplicita di una voce incerta dopo la riconciliazione con ordini/deal
   void     ResolveUncertain(long reqId, bool filled, long orderTicket, long positionId)
     {
      int i = Find(reqId, 0); if(i < 0) return;
      if(filled) { m_e[i].state = BV3_Q_FILLED; if(orderTicket != 0) m_e[i].orderTicket = orderTicket; if(positionId != 0) m_e[i].positionId = positionId; }
      else RemoveAt(i);
     }
  };

//====================================================================
// 8. STATO DI RISCHIO PERSISTENTE (per conto: condiviso dalle due varianti)
//====================================================================
struct BV3_RiskState
  {
   long     login;
   int      day;                 // giorno di Roma del riferimento corrente
   double   dayStartBalance;     // balance alle 00:00 Roma (fonte: modulo 1.03)
   double   netFlows;            // flussi esterni netti neutralizzati (fonte: modulo 1.03)
   bool     tripped;             // stop interno scattato (persistente)
   long     tripId;
   datetime tripUtc;
   int      tripDay;             // giorno FTMO (CE(S)T) dello scatto
   double   tripEquity;
   double   tripThreshold;
   bool     awaitingFtmo;        // ATTESA RESET FTMO
   long     confirmedTripId;     // conferma legata al singolo scatto
   int      verifiedFtmoDay;
   datetime lastFtmoCheckUtc;
   string   lastFtmoResult;
   bool     liquidationPending;
   bool     ftmoBlocked;         // stato ufficiale non operativo / violazione accertata
   string   ftmoBlockedWhy;
   double   worstEquityDay;      // peggior equity osservata oggi (solo osservata)
   bool     pathUnknown;         // percorso di equity del giorno non ricostruibile
   datetime heartbeatUtc;
  };

void BV3_RiskInit(BV3_RiskState &r, long login)
  {
   r.login = login; r.day = 0; r.dayStartBalance = 0; r.netFlows = 0;
   r.tripped = false; r.tripId = 0; r.tripUtc = 0; r.tripDay = 0; r.tripEquity = 0; r.tripThreshold = 0;
   r.awaitingFtmo = false; r.confirmedTripId = 0; r.verifiedFtmoDay = 0; r.lastFtmoCheckUtc = 0; r.lastFtmoResult = "";
   r.liquidationPending = false; r.ftmoBlocked = false; r.ftmoBlockedWhy = "";
   r.worstEquityDay = 0; r.pathUnknown = false; r.heartbeatUtc = 0;
  }

// Soglia interna = balance inizio giorno x (1 - pct) + flussi esterni netti
double BV3_InternalThreshold(double dayStartBalance, double pct, double netFlows)
  {
   return dayStartBalance - dayStartBalance * pct / 100.0 + netFlows;
  }
// true se l'equity è <= soglia (scatto). Tolleranza solo numerica (1e-7), nessun arrotondamento.
bool BV3_InternalHit(double equity, double threshold) { return equity <= threshold + BV3_EPS; }

// Registra uno scatto: nuovo identificativo (mai riusato), blocco + attesa reset FTMO + liquidazione.
void BV3_RegisterTrip(BV3_RiskState &r, datetime nowUtc, int ftmoDay, double equity, double threshold)
  {
   long id = (long)nowUtc; if(id <= r.tripId) id = r.tripId + 1;
   r.tripped = true; r.tripId = id; r.tripUtc = nowUtc; r.tripDay = ftmoDay;
   r.tripEquity = equity; r.tripThreshold = threshold;
   r.awaitingFtmo = true; r.liquidationPending = true;
   r.lastFtmoResult = "in attesa del nuovo giorno FTMO";
  }
// Controllo su tick/timer: ritorna true SOLO al momento dello scatto (per log una tantum).
bool BV3_CheckDailyStop(BV3_RiskState &r, double equity, double pct, datetime nowUtc, int ftmoDay)
  {
   if(r.worstEquityDay == 0 || equity < r.worstEquityDay) r.worstEquityDay = equity;
   if(r.tripped) return false;
   if(r.dayStartBalance <= 0) return false;
   double thr = BV3_InternalThreshold(r.dayStartBalance, pct, r.netFlows);
   if(!BV3_InternalHit(equity, thr)) return false;
   BV3_RegisterTrip(r, nowUtc, ftmoDay, equity, thr);
   return true;
  }
// Unisce lo stato scritto da un'altra istanza/variante sullo stesso conto (file comune).
// Uno scatto più recente prevale sempre; una conferma FTMO vale solo per lo stesso scatto;
// una violazione FTMO accertata non si cancella.
void BV3_RiskMerge(BV3_RiskState &m, const BV3_RiskState &d)
  {
   if(d.login != m.login) return;
   if(d.tripId > m.tripId)
     {
      m.tripId = d.tripId; m.tripUtc = d.tripUtc; m.tripDay = d.tripDay;
      m.tripEquity = d.tripEquity; m.tripThreshold = d.tripThreshold;
      m.confirmedTripId = d.confirmedTripId; m.verifiedFtmoDay = d.verifiedFtmoDay;
      if(d.confirmedTripId == d.tripId) { m.tripped = false; m.awaitingFtmo = false; }
      else { m.tripped = true; m.awaitingFtmo = true; }
      m.lastFtmoCheckUtc = d.lastFtmoCheckUtc; m.lastFtmoResult = d.lastFtmoResult;
     }
   else if(m.tripId > 0 && d.tripId == m.tripId && d.confirmedTripId == m.tripId && m.confirmedTripId != m.tripId)
     {
      m.confirmedTripId = d.confirmedTripId; m.verifiedFtmoDay = d.verifiedFtmoDay;
      m.awaitingFtmo = false; m.tripped = false;
      m.lastFtmoCheckUtc = d.lastFtmoCheckUtc; m.lastFtmoResult = d.lastFtmoResult;
     }
   else if(d.tripId == m.tripId && d.lastFtmoCheckUtc > m.lastFtmoCheckUtc)
     { m.lastFtmoCheckUtc = d.lastFtmoCheckUtc; m.lastFtmoResult = d.lastFtmoResult; }
   if(d.ftmoBlocked && !m.ftmoBlocked) { m.ftmoBlocked = true; m.ftmoBlockedWhy = d.ftmoBlockedWhy; }
   if(d.heartbeatUtc > m.heartbeatUtc) m.heartbeatUtc = d.heartbeatUtc;
  }
// Latch GlobalVariable (ultimo scatto / ultima conferma, aggiornati atomicamente prima del file)
void BV3_RiskAdoptLatch(BV3_RiskState &r, long gvTrip, long gvConf)
  {
   if(gvTrip <= r.tripId) return;
   r.tripId = gvTrip; r.tripUtc = (datetime)gvTrip; r.tripDay = BV3_DayKey(BV3_UtcToRome(r.tripUtc));
   if(gvConf == gvTrip) { r.confirmedTripId = gvConf; r.tripped = false; r.awaitingFtmo = false; }
   else { r.tripped = true; r.awaitingFtmo = true; r.lastFtmoResult = "scatto registrato da un'altra istanza"; }
  }
// Mezzanotte di Roma: nuovo riferimento contabile, il blocco resta finché FTMO non conferma.
void BV3_RiskRollover(BV3_RiskState &r, int newDay, double newStartBalance, double newNetFlows)
  {
   if(newDay == r.day) return;
   r.day = newDay; r.dayStartBalance = newStartBalance; r.netFlows = newNetFlows;
   r.worstEquityDay = 0;
   r.pathUnknown = false;
   if(r.tripped && !r.awaitingFtmo) r.tripped = false;   // scatto già confermato da FTMO: giorno nuovo pulito
  }
// Conferma FTMO valida per QUESTO scatto + liquidazione completata -> sblocco
bool BV3_ApplyFtmoConfirmation(BV3_RiskState &r, long tripId, int verifiedDay)
  {
   if(!r.awaitingFtmo || tripId != r.tripId || r.liquidationPending) return false;
   r.confirmedTripId = tripId; r.verifiedFtmoDay = verifiedDay; r.awaitingFtmo = false;
   r.tripped = false;
   return true;
  }

string BV3_KvPut(string k, string v) { return k + "=" + v + "\n"; }
bool BV3_KvGet(const string &blob, string key, string &val)
  {
   string b = "\n" + blob;
   string needle = "\n" + key + "=";
   int p = StringFind(b, needle);
   if(p < 0) return false;
   int s = p + StringLen(needle);
   int e = StringFind(b, "\n", s);
   val = (e < 0) ? StringSubstr(b, s) : StringSubstr(b, s, e - s);
   return true;
  }
double BV3_KvD(const string &b, string k, double d) { string v; return BV3_KvGet(b, k, v) ? StringToDouble(v) : d; }
long   BV3_KvL(const string &b, string k, long d)   { string v; return BV3_KvGet(b, k, v) ? (long)StringToInteger(v) : d; }
string BV3_KvS(const string &b, string k)            { string v; return BV3_KvGet(b, k, v) ? v : ""; }

string BV3_RiskSerialize(const BV3_RiskState &r)
  {
   string s = "";
   s += BV3_KvPut("v", BV3_VERSION);
   s += BV3_KvPut("login", IntegerToString(r.login));
   s += BV3_KvPut("day", IntegerToString(r.day));
   s += BV3_KvPut("dayStartBalance", DoubleToString(r.dayStartBalance, 8));
   s += BV3_KvPut("netFlows", DoubleToString(r.netFlows, 8));
   s += BV3_KvPut("tripped", r.tripped ? "1" : "0");
   s += BV3_KvPut("tripId", IntegerToString(r.tripId));
   s += BV3_KvPut("tripUtc", IntegerToString((long)r.tripUtc));
   s += BV3_KvPut("tripDay", IntegerToString(r.tripDay));
   s += BV3_KvPut("tripEquity", DoubleToString(r.tripEquity, 8));
   s += BV3_KvPut("tripThreshold", DoubleToString(r.tripThreshold, 8));
   s += BV3_KvPut("awaitingFtmo", r.awaitingFtmo ? "1" : "0");
   s += BV3_KvPut("confirmedTripId", IntegerToString(r.confirmedTripId));
   s += BV3_KvPut("verifiedFtmoDay", IntegerToString(r.verifiedFtmoDay));
   s += BV3_KvPut("lastFtmoCheckUtc", IntegerToString((long)r.lastFtmoCheckUtc));
   s += BV3_KvPut("lastFtmoResult", r.lastFtmoResult);
   s += BV3_KvPut("liquidationPending", r.liquidationPending ? "1" : "0");
   s += BV3_KvPut("ftmoBlocked", r.ftmoBlocked ? "1" : "0");
   s += BV3_KvPut("ftmoBlockedWhy", r.ftmoBlockedWhy);
   s += BV3_KvPut("worstEquityDay", DoubleToString(r.worstEquityDay, 8));
   s += BV3_KvPut("pathUnknown", r.pathUnknown ? "1" : "0");
   s += BV3_KvPut("heartbeatUtc", IntegerToString((long)r.heartbeatUtc));
   return s;
  }
// Ritorna false se il blob non è leggibile o appartiene a un altro conto.
bool BV3_RiskDeserialize(const string &b, long login, BV3_RiskState &r)
  {
   BV3_RiskInit(r, login);
   if(BV3_KvL(b, "login", -1) != login) return false;
   r.day = (int)BV3_KvL(b, "day", 0);
   r.dayStartBalance = BV3_KvD(b, "dayStartBalance", 0);
   r.netFlows = BV3_KvD(b, "netFlows", 0);
   r.tripped = BV3_KvL(b, "tripped", 0) != 0;
   r.tripId = BV3_KvL(b, "tripId", 0);
   r.tripUtc = (datetime)BV3_KvL(b, "tripUtc", 0);
   r.tripDay = (int)BV3_KvL(b, "tripDay", 0);
   r.tripEquity = BV3_KvD(b, "tripEquity", 0);
   r.tripThreshold = BV3_KvD(b, "tripThreshold", 0);
   r.awaitingFtmo = BV3_KvL(b, "awaitingFtmo", 0) != 0;
   r.confirmedTripId = BV3_KvL(b, "confirmedTripId", 0);
   r.verifiedFtmoDay = (int)BV3_KvL(b, "verifiedFtmoDay", 0);
   r.lastFtmoCheckUtc = (datetime)BV3_KvL(b, "lastFtmoCheckUtc", 0);
   r.lastFtmoResult = BV3_KvS(b, "lastFtmoResult");
   r.liquidationPending = BV3_KvL(b, "liquidationPending", 0) != 0;
   r.ftmoBlocked = BV3_KvL(b, "ftmoBlocked", 0) != 0;
   r.ftmoBlockedWhy = BV3_KvS(b, "ftmoBlockedWhy");
   r.worstEquityDay = BV3_KvD(b, "worstEquityDay", 0);
   r.pathUnknown = BV3_KvL(b, "pathUnknown", 0) != 0;
   r.heartbeatUtc = (datetime)BV3_KvL(b, "heartbeatUtc", 0);
   return true;
  }

//====================================================================
// 9. PROFILO CONTO FTMO, SOGLIE, DECISIONE UNICA, SUMMARY
//====================================================================
struct BV3_AccountProfile
  {
   long   login;            // login vincolato (0 = nessun profilo: NON VERIFICABILE)
   bool   simulated;        // profilo simulato esplicito (solo Strategy Tester)
   string plan;             // "2-Step"
   string phase;            // "Verification"
   string currency;         // "USD"
   double initialCapital;   // 10000
   double dailyLossPct;     // 5  (500 USD)
   double maxLossPct;       // 10 (1000 USD)
   double targetPct;        // 5  (500 USD, Verification)
   int    minDays;          // 4
   int    phaseStartDay;    // YYYYMMDD CE(S)T del primo giorno (giorno 1 usa il capitale iniziale)
  };
void BV3_Profile10kVerification(BV3_AccountProfile &p, long login)
  {
   p.login = login; p.simulated = false; p.plan = "2-Step"; p.phase = "Verification"; p.currency = "USD";
   p.initialCapital = 10000.0; p.dailyLossPct = 5.0; p.maxLossPct = 10.0; p.targetPct = 5.0; p.minDays = 4; p.phaseStartDay = 0;
  }
double BV3_FtmoDailyThreshold(const BV3_AccountProfile &p, double midnightBalance, bool firstDay)
  {
   double base = firstDay ? p.initialCapital : midnightBalance;
   return base - p.initialCapital * p.dailyLossPct / 100.0;
  }
double BV3_FtmoTotalThreshold(const BV3_AccountProfile &p) { return p.initialCapital - p.initialCapital * p.maxLossPct / 100.0; }

struct BV3_DecisionInput
  {
   // identità e contesto
   int      variant;
   bool     isTester;
   long     accountLogin;
   string   accountCurrency;
   datetime romeNow;
   // dati conto MT5 (intero conto)
   bool     accountDataOk;         // quotazioni/equity aggiornate
   double   equity;
   double   balance;
   // stop interno
   double   internalPct;
   double   dayStartBalance;
   double   netFlows;
   bool     flowsUnreconciled;     // rettifiche del broker non riconciliabili
   // FTMO
   bool     ftmoFirstDay;
   double   ftmoMidnightBalance;
   // blocchi persistenti
   bool     internalTripped;
   bool     awaitingFtmo;
   bool     tripToday;             // scatto avvenuto nel giorno FTMO corrente
   string   awaitingFtmoWhy;       // ultimo esito della verifica sul sito
   bool     ftmoResetConfirmed;    // "RESET FTMO CONFERMATO" per l'ultimo scatto
   bool     liquidationPending;
   bool     ftmoBlocked;
   string   ftmoBlockedWhy;
   bool     equityPathUnknown;
   bool     profileMismatch;       // stato ufficiale MetriX incoerente col profilo locale
   string   profileMismatchWhy;
   // esposizione dell'intero conto
   bool     exposureWithoutSL;
   bool     costUnknown;
   double   openAddLoss;           // perdita aggiuntiva posizioni aperte fino agli SL (esclusa quella da invertire)
   double   pendingLoss;           // ordini pendenti / in volo
   // segnale
   int      side;                  // BV3_NONE se nessun setup valido Baricentro+Alligator
   double   lot;
   bool     isReversal;
   double   newLegLoss;            // dal prezzo eseguibile allo SL effettivo, costi inclusi
   double   closeLegCost;          // costi di chiusura della gamba invertita (commissione residua ecc.)
   double   slippageMargin;
   double   reserve;               // riserva configurata in valuta
   // gate Londra (variante principale)
   bool     quotaCanSend;
   string   quotaWhy;
   string   quotaText;
   bool     erEnabled;
   bool     erReady;
   bool     erLateral;
   bool     erConfirmAfterUnlock;  // conferma Alligator dalla barra di sblocco in poi
   bool     wtRequired;
   BV3_WtCheck wt;
   // limite 1.03 (tre aperture fuori fascia) e altri gate della base
   bool     baseGateOk;
   string   baseGateWhy;
   // margini letti dal sito dopo un reset confermato (se esposti)
   bool     siteDailyKnown;
   double   siteDailyMargin;       // "Today's permitted loss"
   bool     siteTotalKnown;
   double   siteTotalMargin;       // "Max permitted loss"
   // vicinanza alla mezzanotte CE(S)T con posizione che può restare aperta
   bool     nearRollover;
   // obiettivi (non bloccanti)
   int      tradingDays;
   double   realizedResult;        // balance - capitale iniziale (posizioni chiuse)
   bool     phaseCompletedFlat;    // fase completata e conto flat
  };

struct BV3_Decision
  {
   int    verdict;
   string cause;
   string reevaluate;
   int    profile;
   double thrInternal, thrDaily, thrTotal, thrMax;
   double mInternal, mDaily, mTotal;
   double totalRisk;
   double projected;
   double budget;          // rischio spendibile ora (0 se bloccato)
   bool   monetaryChecked;
   string finalLine;
  };

void BV3_DecisionInputDefaults(BV3_DecisionInput &d)
  {
   d.variant = BV3_VARIANT_MAIN; d.isTester = false; d.accountLogin = 0; d.accountCurrency = "USD"; d.romeNow = 0;
   d.accountDataOk = true; d.equity = 0; d.balance = 0;
   d.internalPct = 4.0; d.dayStartBalance = 0; d.netFlows = 0; d.flowsUnreconciled = false;
   d.ftmoFirstDay = false; d.ftmoMidnightBalance = 0;
   d.internalTripped = false; d.awaitingFtmo = false; d.tripToday = false; d.awaitingFtmoWhy = ""; d.ftmoResetConfirmed = false;
   d.liquidationPending = false; d.ftmoBlocked = false; d.ftmoBlockedWhy = ""; d.equityPathUnknown = false;
   d.profileMismatch = false; d.profileMismatchWhy = "";
   d.exposureWithoutSL = false; d.costUnknown = false; d.openAddLoss = 0; d.pendingLoss = 0;
   d.side = BV3_NONE; d.lot = 0; d.isReversal = false; d.newLegLoss = 0; d.closeLegCost = 0; d.slippageMargin = 0; d.reserve = 0;
   d.quotaCanSend = true; d.quotaWhy = ""; d.quotaText = "0/2";
   d.erEnabled = true; d.erReady = true; d.erLateral = false; d.erConfirmAfterUnlock = true;
   d.wtRequired = true;
   BV3_WtDecide(BV3_NONE, DIREZIONE, false, 0, 0, 0, 0, d.wt);
   d.baseGateOk = true; d.baseGateWhy = "";
   d.siteDailyKnown = false; d.siteDailyMargin = 0; d.siteTotalKnown = false; d.siteTotalMargin = 0;
   d.nearRollover = false; d.tradingDays = 0; d.realizedResult = 0; d.phaseCompletedFlat = false;
  }

// Vicino al rollover: se la posizione può restare aperta, a mezzanotte la soglia giornaliera si
// ricalcola sul balance (il flottante negativo diventa perdita del giorno nuovo).
bool BV3_RolloverSafe(double balance, double equity, double totalRisk, double reserve, double dailyAmount, double internalPct, string &why)
  {
   double floatingLoss = MathMax(0.0, balance - equity);
   double lossTomorrow = floatingLoss + totalRisk + reserve;
   double internalAmount = balance * internalPct / 100.0;
   double cap = MathMin(dailyAmount, internalAmount);
   if(lossTomorrow < cap) { why = ""; return true; }
   why = "rollover: perdita potenziale " + BV3_FmtMoney(lossTomorrow) + " >= budget del giorno nuovo " + BV3_FmtMoney(cap);
   return false;
  }

void BV3_SetVerdict(BV3_Decision &o, int v, string cause, string reeval)
  {
   o.verdict = v; o.cause = cause; o.reevaluate = reeval;
  }

// L'UNICA funzione decisionale: pannello, log e invio usano questo risultato.
void BV3_Decide(const BV3_AccountProfile &p, const BV3_DecisionInput &in, BV3_Decision &o)
  {
   o.verdict = BV3_V_ATTESA_SEGNALE; o.cause = ""; o.reevaluate = ""; o.budget = 0; o.monetaryChecked = false;
   o.totalRisk = 0; o.projected = 0;
   o.profile = BV3_ProfileAtSend(in.variant, in.romeNow);
   o.thrInternal = BV3_InternalThreshold(in.dayStartBalance, in.internalPct, in.netFlows);
   o.thrDaily = BV3_FtmoDailyThreshold(p, in.ftmoMidnightBalance, in.ftmoFirstDay);
   o.thrTotal = BV3_FtmoTotalThreshold(p);
   o.thrMax = MathMax(o.thrInternal, MathMax(o.thrDaily, o.thrTotal));
   o.mInternal = in.equity - o.thrInternal; o.mDaily = in.equity - o.thrDaily; o.mTotal = in.equity - o.thrTotal;

   //--- 1) blocchi certi e persistenti (mostrati anche senza segnale)
   if(p.login == 0 || (p.login != in.accountLogin && !(in.isTester && p.simulated)))
     { BV3_SetVerdict(o, BV3_V_BLOCCATO, "profilo conto non vincolato a questo login", "riconciliazione del profilo"); }
   else if(p.simulated && !in.isTester)
     { BV3_SetVerdict(o, BV3_V_BLOCCATO, "profilo simulato fuori dallo Strategy Tester", "profilo reale esplicito"); }
   else if(in.accountCurrency != p.currency)
     { BV3_SetVerdict(o, BV3_V_BLOCCATO, "valuta conto diversa dal profilo", "riconciliazione del profilo"); }
   else if(in.ftmoBlocked)
     { BV3_SetVerdict(o, BV3_V_BLOCCATO, "STATO FTMO: " + in.ftmoBlockedWhy, "nuova fase / nuovo conto"); }
   else if(in.internalTripped || in.awaitingFtmo)
     {
      string w = "";
      if(in.tripToday) w = "STOP INTERNO 4% (budget operativo di oggi: 0)";
      else
        {
         w = "ATTESA RESET FTMO";
         if(in.awaitingFtmoWhy != "") w += " — " + in.awaitingFtmoWhy;
        }
      if(in.liquidationPending) w += " — liquidazione in corso";
      BV3_SetVerdict(o, BV3_V_BLOCCATO, w, "conferma del nuovo giorno dal sito FTMO dopo il -4%");
     }
   else if(in.liquidationPending)
     { BV3_SetVerdict(o, BV3_V_BLOCCATO, "liquidazione pendente", "liquidazione completata"); }
   if(o.verdict == BV3_V_BLOCCATO) { o.finalLine = "BLOCCATO [" + o.cause + "]"; return; }

   //--- 2) variante no_lond in finestra esclusa
   string sw;
   if(!BV3_SessionAllowsSend(in.variant, in.romeNow, sw))
     { BV3_SetVerdict(o, BV3_V_BLOCCATO, sw, "chiusura M15 delle 15:30 Roma o successiva"); o.finalLine = "BLOCCATO [" + o.cause + "]"; return; }

   //--- 3) limiti già raggiunti con dati certi (blocco mostrato anche senza segnale)
   if(in.accountDataOk && in.equity <= o.thrTotal + BV3_EPS)
     { BV3_SetVerdict(o, BV3_V_BLOCCATO, "MAX LOSS FTMO raggiunto", "nuova fase"); o.finalLine = "BLOCCATO [" + o.cause + "]"; return; }
   if(in.accountDataOk && (in.ftmoFirstDay || in.ftmoMidnightBalance > 0) && in.equity <= o.thrDaily + BV3_EPS)
     { BV3_SetVerdict(o, BV3_V_BLOCCATO, "MAX DAILY LOSS FTMO raggiunto", "nuovo giorno confermato"); o.finalLine = "BLOCCATO [" + o.cause + "]"; return; }
   if(in.accountDataOk && in.dayStartBalance > 0 && in.equity <= o.thrInternal + BV3_EPS)
     { BV3_SetVerdict(o, BV3_V_BLOCCATO, "STOP INTERNO 4% (budget operativo di oggi: 0)", "conferma del nuovo giorno dal sito FTMO"); o.finalLine = "BLOCCATO [" + o.cause + "]"; return; }
   if(in.phaseCompletedFlat)
     { BV3_SetVerdict(o, BV3_V_BLOCCATO, "fase completata: nessun ingresso nella fase chiusa", "nuova fase"); o.finalLine = "BLOCCATO [" + o.cause + "]"; return; }

   //--- 4) dati insufficienti -> mai verde
   string miss = "";
   if(!in.accountDataOk) miss += "quotazioni/equity obsolete; ";
   if(in.dayStartBalance <= 0) miss += "balance di inizio giorno; ";
   if(!in.ftmoFirstDay && in.ftmoMidnightBalance <= 0) miss += "balance FTMO 00:00 CE(S)T; ";
   if(in.equityPathUnknown) miss += "percorso equity di oggi non ricostruibile (verifica richiesta); ";
   if(in.flowsUnreconciled) miss += "rettifiche broker non riconciliate; ";
   if(in.exposureWithoutSL) miss += "esposizione senza SL; ";
   if(in.costUnknown) miss += "costo determinante sconosciuto; ";
   if(in.profileMismatch) miss += "profilo da riconciliare (" + in.profileMismatchWhy + "); ";
   if(miss != "")
     { BV3_SetVerdict(o, BV3_V_NON_VERIFICABILE, miss, "riconciliazione dei dati mancanti"); o.finalLine = "NON VERIFICABILE [" + miss + "]"; return; }

   o.budget = (in.equity - o.thrMax) - in.reserve - in.openAddLoss - in.pendingLoss;
   if(o.budget < 0) o.budget = 0;

   //--- 5) segnale
   if(in.side == BV3_NONE)
     {
      // blocco certo per il resto della sessione: mostrato anche senza segnale
      if(o.profile == BV3_PROFILE_LONDON && !in.quotaCanSend)
        { BV3_SetVerdict(o, BV3_V_BLOCCATO, in.quotaWhy, "15:30 Roma o nuovo giorno"); o.finalLine = "BLOCCATO [" + o.cause + "]"; return; }
      BV3_SetVerdict(o, BV3_V_ATTESA_SEGNALE, "", "nuovo setup Baricentro + Alligator"); o.finalLine = "ATTESA SEGNALE"; return;
     }

   //--- 6) gate Londra (solo variante principale, profilo all'invio)
   if(o.profile == BV3_PROFILE_LONDON)
     {
      if(!in.quotaCanSend)
        { BV3_SetVerdict(o, BV3_V_BLOCCATO, in.quotaWhy, "15:30 Roma o nuovo giorno"); o.finalLine = "BLOCCATO [" + o.cause + "]"; return; }
      if(in.erEnabled)
        {
         if(!in.erReady) { BV3_SetVerdict(o, BV3_V_BLOCCATO, "ER non inizializzato", "barre chiuse sufficienti"); o.finalLine = "BLOCCATO [" + o.cause + "]"; return; }
         if(in.erLateral) { BV3_SetVerdict(o, BV3_V_BLOCCATO, "HOLD: regime ER laterale", "due chiusure con ER >= 0.40 e nuovo setup"); o.finalLine = "BLOCCATO [" + o.cause + "]"; return; }
         if(!in.erConfirmAfterUnlock) { BV3_SetVerdict(o, BV3_V_BLOCCATO, "conferma Alligator precedente allo sblocco ER", "nuovo setup dopo lo sblocco"); o.finalLine = "BLOCCATO [" + o.cause + "]"; return; }
        }
      if(in.wtRequired && !in.wt.pass)
        { BV3_SetVerdict(o, BV3_V_BLOCCATO, in.wt.why, "nuovo setup Baricentro + Alligator"); o.finalLine = "BLOCCATO [" + o.cause + "]"; return; }
     }
   if(!in.baseGateOk)
     { BV3_SetVerdict(o, BV3_V_BLOCCATO, in.baseGateWhy, "nuovo setup"); o.finalLine = "BLOCCATO [" + o.cause + "]"; return; }

   //--- 7) controllo monetario prudenziale fino agli SL
   o.monetaryChecked = true;
   o.totalRisk = in.openAddLoss + in.pendingLoss + in.newLegLoss + in.closeLegCost + in.slippageMargin;
   o.projected = in.equity - o.totalRisk;
   if(!(o.projected > o.thrMax + in.reserve))
     {
      string lim = (o.thrMax == o.thrTotal) ? "MAX LOSS FTMO" : ((o.thrMax == o.thrDaily) ? "MAX DAILY LOSS FTMO" : "STOP INTERNO 4%");
      BV3_SetVerdict(o, BV3_V_BLOCCATO, "rischio insufficiente: proiezione " + BV3_FmtMoney(o.projected) +
                     " <= soglia " + lim + " " + BV3_FmtMoney(o.thrMax) + " + riserva " + BV3_FmtMoney(in.reserve),
                     "recupero del budget prima dell'invio / nuovo setup");
      o.finalLine = "BLOCCATO [" + o.cause + "]"; return;
     }
   if(in.siteDailyKnown || in.siteTotalKnown)
     {
      double cap = o.mInternal;
      if(in.siteDailyKnown) cap = MathMin(cap, in.siteDailyMargin);
      cap = MathMin(cap, in.siteTotalKnown ? in.siteTotalMargin : o.mTotal);
      if(!(o.totalRisk + in.reserve < cap))
        {
         BV3_SetVerdict(o, BV3_V_BLOCCATO, "rischio " + BV3_FmtMoney(o.totalRisk) + " + riserva oltre il margine minimo " + BV3_FmtMoney(cap),
                        "recupero del budget / nuovo setup");
         o.finalLine = "BLOCCATO [" + o.cause + "]"; return;
        }
     }
   if(in.nearRollover)
     {
      string rw;
      if(!BV3_RolloverSafe(in.balance, in.equity, o.totalRisk, in.reserve, p.initialCapital * p.dailyLossPct / 100.0, in.internalPct, rw))
        { BV3_SetVerdict(o, BV3_V_BLOCCATO, rw, "dopo la mezzanotte CE(S)T"); o.finalLine = "BLOCCATO [" + o.cause + "]"; return; }
     }
   BV3_SetVerdict(o, BV3_V_PUO_APRIRE, "", "");
   o.finalLine = "PUÒ APRIRE [" + BV3_SideName(in.side) + ", " + DoubleToString(in.lot, 2) + "]";
  }

bool BV3_DecisionAllowsSend(const BV3_Decision &o) { return o.verdict == BV3_V_PUO_APRIRE; }

// Righe del pannello "Summary" (stessa decisione dell'invio)
string BV3_SummaryText(string variantName, const BV3_AccountProfile &p, const BV3_DecisionInput &in,
                       const BV3_Decision &o, string sessionLine, string ftmoLine, string resetLine)
  {
   string s = "Baricentro Momentum XAUUSD v";
   s += BV3_VERSION;
   s += " " + variantName + "\n";
   s += "Roma " + BV3_FmtTime(in.romeNow) + " | profilo " + BV3_ProfileName(o.profile) + " | fonte: MT5\n";
   s += "Conto " + p.plan + " " + p.phase + " " + DoubleToString(p.initialCapital, 0) + " " + p.currency + (p.simulated ? " (SIMULATO)" : "") + "\n";
   if(in.tradingDays < 0) s += "Giorni di trading: n/d (inizio fase non impostato) IN CORSO\n";
   else s += "Giorni di trading: " + IntegerToString(in.tradingDays) + "/" + IntegerToString(p.minDays) +
             (in.tradingDays >= p.minDays ? " RAGGIUNTO" : " IN CORSO") + "\n";
   double target = p.initialCapital * p.targetPct / 100.0;
   s += "Profit Target: +" + BV3_FmtMoney(target) + " | risultato " + BV3_FmtMoney(in.realizedResult) +
        (in.realizedResult >= target ? " RAGGIUNTO" : " IN CORSO") + "\n";
   s += "Max Daily Loss FTMO: soglia " + BV3_FmtMoney(o.thrDaily) + " | margine " + BV3_FmtMoney(o.mDaily) + (o.mDaily > 0 ? " OK" : " VIOLATO") + "\n";
   s += "Max Loss FTMO: soglia " + BV3_FmtMoney(o.thrTotal) + " | margine " + BV3_FmtMoney(o.mTotal) + (o.mTotal > 0 ? " OK" : " VIOLATO") + "\n";
   s += "Stop interno " + DoubleToString(in.internalPct, 1) + "%: soglia " + BV3_FmtMoney(o.thrInternal) + " | margine " + BV3_FmtMoney(o.mInternal) +
        (in.internalTripped || in.awaitingFtmo ? " SCATTATO (budget oggi 0)" : (o.mInternal > 0 ? " OK" : " RAGGIUNTO")) + "\n";
   s += "Rischio prossimo ingresso: " + (o.monetaryChecked ? BV3_FmtMoney(o.totalRisk) + " -> equity proiettata " + BV3_FmtMoney(o.projected) : "n/d") +
        " | budget " + BV3_FmtMoney(o.budget) + "\n";
   s += "Sessione: " + sessionLine + "\n";
   if(ftmoLine != "") s += "MetriX: " + ftmoLine + "\n";
   if(resetLine != "") s += "Reset FTMO: " + resetLine + "\n";
   s += o.finalLine + (o.reevaluate != "" ? "  (rivaluta: " + o.reevaluate + ")" : "") + "\n";
   s += "Nota: gap, slippage e operazioni esterne possono superare qualsiasi stima.";
   return s;
  }

//====================================================================
// 10. PAGINA METRIX CONDIVISA: parsing + verifica del reset
//====================================================================
struct BV3_FtmoSnapshot
  {
   bool     fetched;            // risposta HTTP 200 ottenuta
   datetime fetchedUtc;
   bool     parsed;             // blocco metrixData trovato
   long     login;
   string   stage;              // accountStageType
   string   productLine;        // two_step
   string   status;             // accountStatus
   datetime dataUtc;            // "timestamp" dei dati (0 = non datato)
   bool     hasTpl;             // "Today's permitted loss" letto dall'etichetta
   double   tpl;
   string   tplCcy;
   bool     hasMpl;             // "Max permitted loss"
   double   mpl;
   bool     hasTodayProfit;     // "Today's profit"
   double   todayProfit;
   bool     hasEquity;
   double   equity;
   bool     hasMinTodayEq;      // campo dati minTodaysEquityLimit (non è l'etichetta)
   double   minTodayEq;
   bool     hasMinAccEq;        // minAccountEquityLimit
   double   minAccEq;
   bool     hasInitial;
   double   initial;
   bool     hasMdlResult;       // "Result" storico Max Daily Loss (peggior valore, NON l'equity attuale)
   double   mdlResult;
   bool     hasMlResult;        // "Result" storico Max Loss
   double   mlResult;
   bool     objectivesGreen;    // ignorato di proposito dalla verifica
  };

void BV3_SnapshotInit(BV3_FtmoSnapshot &s)
  {
   s.fetched = false; s.fetchedUtc = 0; s.parsed = false; s.login = 0; s.stage = ""; s.productLine = ""; s.status = "";
   s.dataUtc = 0; s.hasTpl = false; s.tpl = 0; s.tplCcy = ""; s.hasMpl = false; s.mpl = 0;
   s.hasTodayProfit = false; s.todayProfit = 0; s.hasEquity = false; s.equity = 0;
   s.hasMinTodayEq = false; s.minTodayEq = 0; s.hasMinAccEq = false; s.minAccEq = 0; s.hasInitial = false; s.initial = 0;
   s.hasMdlResult = false; s.mdlResult = 0; s.hasMlResult = false; s.mlResult = 0;
   s.objectivesGreen = false;
  }

// "key":"value" dopo 'from'
bool BV3_JsonStr(const string &h, string key, int from, string &val)
  {
   string k = "\"" + key + "\":\"";
   int p = StringFind(h, k, from); if(p < 0) return false;
   int s = p + StringLen(k); int e = StringFind(h, "\"", s); if(e < 0) return false;
   val = StringSubstr(h, s, e - s); return true;
  }
bool BV3_JsonNum(const string &h, string key, int from, string &val)
  {
   string k = "\"" + key + "\":";
   int p = StringFind(h, k, from); if(p < 0) return false;
   int s = p + StringLen(k), e = s;
   while(e < StringLen(h)) { int c = StringGetCharacter(h, e); if((c >= '0' && c <= '9') || c == '-' || c == '.') e++; else break; }
   if(e == s) return false;
   val = StringSubstr(h, s, e - s); return true;
  }
// {"value":847265,"decimal":2,"currency":"USD"}
bool BV3_JsonMoney(const string &h, string key, int from, double &val, string &ccy)
  {
   string k = "\"" + key + "\":{";
   int p = StringFind(h, k, from); if(p < 0) return false;
   int end = StringFind(h, "}", p); if(end < 0) return false;
   string obj = StringSubstr(h, p, end - p + 1);
   string v, d;
   if(!BV3_JsonNum(obj, "value", 0, v) || !BV3_JsonNum(obj, "decimal", 0, d)) return false;
   long iv = (long)StringToInteger(v); int dec = (int)StringToInteger(d);
   val = (double)iv / MathPow(10.0, dec);
   if(!BV3_JsonStr(obj, "currency", 0, ccy)) ccy = "";
   return true;
  }
// Importo dopo un'etichetta visibile ("Today's permitted loss" ecc.). Ignora le stringhe
// del dizionario di traduzione (racchiuse tra virgolette) per evitare falsi positivi.
bool BV3_LabelAmount(const string &h, string label, double &val, string &ccy)
  {
   int from = 0;
   while(true)
     {
      int p = StringFind(h, label, from);
      if(p < 0) return false;
      from = p + 1;
      int before = (p > 0) ? StringGetCharacter(h, p - 1) : 0;
      int after = StringGetCharacter(h, p + StringLen(label));
      if(before != '>' || after != '<') continue;          // solo testo di un elemento HTML
      string tail = StringSubstr(h, p + StringLen(label), 400);
      // rimuovi i tag e cerca il primo importo "$x,xxx.xx" o "-$x" o "x USD"
      string txt = ""; bool inTag = false;
      for(int i = 0; i < StringLen(tail); i++)
        {
         int c = StringGetCharacter(tail, i);
         if(c == '<') { inTag = true; continue; }
         if(c == '>') { inTag = false; txt += " "; continue; }
         if(!inTag) txt += StringSubstr(tail, i, 1);
        }
      int d = StringFind(txt, "$"); if(d < 0) continue;
      bool neg = (d > 0 && StringGetCharacter(txt, d - 1) == '-');
      string num = ""; int i2 = d + 1;
      while(i2 < StringLen(txt)) { int c = StringGetCharacter(txt, i2); if((c >= '0' && c <= '9') || c == '.' ) num += StringSubstr(txt, i2, 1); else if(c != ',') break; i2++; }
      if(num == "") continue;
      val = StringToDouble(num) * (neg ? -1.0 : 1.0); ccy = "USD";
      return true;
     }
   return false;
  }
bool BV3_LabelAmountAny(const string &h, string labelA, string labelB, string labelC, double &val, string &ccy)
  {
   return BV3_LabelAmount(h, labelA, val, ccy) || BV3_LabelAmount(h, labelB, val, ccy) || BV3_LabelAmount(h, labelC, val, ccy);
  }

void BV3_ParseMetrixHtml(const string &h, datetime fetchedUtc, BV3_FtmoSnapshot &s)
  {
   BV3_SnapshotInit(s);
   s.fetched = true; s.fetchedUtc = fetchedUtc;
   int m = StringFind(h, "\"metrixData\":{");
   if(m < 0) return;
   s.parsed = true;
   string v, ccy;
   if(BV3_JsonNum(h, "login", m, v)) s.login = (long)StringToInteger(v);
   BV3_JsonStr(h, "accountStageType", m, s.stage);
   BV3_JsonStr(h, "productLine", m, s.productLine);
   BV3_JsonStr(h, "accountStatus", m, s.status);
   string ts; if(BV3_JsonStr(h, "timestamp", m, ts)) s.dataUtc = BV3_ParseIso8601(ts);
   s.hasInitial = BV3_JsonMoney(h, "initialBalance", m, s.initial, ccy);
   s.hasMinTodayEq = BV3_JsonMoney(h, "minTodaysEquityLimit", m, s.minTodayEq, ccy);
   s.hasMinAccEq = BV3_JsonMoney(h, "minAccountEquityLimit", m, s.minAccEq, ccy);
   s.hasTodayProfit = BV3_JsonMoney(h, "todaysProfit", m, s.todayProfit, ccy);
   int st = StringFind(h, "\"statistics\":{", m);
   if(st >= 0) s.hasEquity = BV3_JsonMoney(h, "equity", st, s.equity, ccy);
   int ob = StringFind(h, "\"objectives\":{", m);
   if(ob >= 0)
     {
      int a = StringFind(h, "\"maxDailyLoss\":{", ob);
      if(a >= 0) s.hasMdlResult = BV3_JsonMoney(h, "result", a, s.mdlResult, ccy);
      int b = StringFind(h, "\"maxLoss\":{", ob);
      if(b >= 0) s.hasMlResult = BV3_JsonMoney(h, "result", b, s.mlResult, ccy);
     }
   // etichette visibili (vista del titolare); apostrofo diritto, tipografico o in entità HTML
   s.hasTpl = BV3_LabelAmountAny(h, "Today's permitted loss", "Today&#x27;s permitted loss", "Today’s permitted loss", s.tpl, s.tplCcy);
   s.hasMpl = BV3_LabelAmount(h, "Max permitted loss", s.mpl, ccy);
   double tp; string c2;
   if(BV3_LabelAmountAny(h, "Today's profit", "Today&#x27;s profit", "Today’s profit", tp, c2)) { s.hasTodayProfit = true; s.todayProfit = tp; }
  }

struct BV3_ResetInput
  {
   long     expectedLogin;
   string   expectedStage;        // "verification"
   long     tripId;
   datetime tripUtc;
   int      tripFtmoDay;
   datetime nowUtc;
   int      maxAgeSec;            // età massima del dato rispetto al download
   double   mt5MidnightBalance;   // riferimento MT5 del nuovo giorno
   double   mt5Equity;
   bool     mt5Flat;
   double   initialCapital;
   double   dailyLossPct;
   double   tolerance;            // precisione di visualizzazione (0.01)
   bool     acceptDerived;        // ammette Today's permitted loss = equity - minTodaysEquityLimit (default false)
   bool     liquidationDone;
  };
struct BV3_ResetResult
  {
   bool   confirmed;
   bool   permanentBlock;
   int    verifiedDay;
   double tplUsed;
   string why;
  };

void BV3_CheckFtmoReset(const BV3_FtmoSnapshot &s, const BV3_ResetInput &in, BV3_ResetResult &r)
  {
   r.confirmed = false; r.permanentBlock = false; r.verifiedDay = 0; r.tplUsed = 0; r.why = "";
   if(!s.fetched) { r.why = "sito non raggiungibile"; return; }
   if(!s.parsed) { r.why = "pagina senza dati MetriX leggibili"; return; }
   if(s.login != in.expectedLogin) { r.why = "conto errato nella pagina"; return; }
   if(s.stage != in.expectedStage) { r.why = "fase diversa (" + s.stage + ")"; return; }
   if(s.status != "active")
     {
      r.why = "stato ufficiale " + (s.status == "" ? "ignoto" : s.status);
      if(s.status == "ended" || s.status == "failed" || s.status == "passed" || s.status == "completed") r.permanentBlock = true;
      return;
     }
   if(s.dataUtc == 0) { r.why = "dati non datati"; return; }
   if(s.dataUtc <= in.tripUtc) { r.why = "dati precedenti allo scatto"; return; }
   if(in.maxAgeSec > 0 && s.fetchedUtc - s.dataUtc > in.maxAgeSec) { r.why = "dati vecchi"; return; }
   int dataDay = BV3_DayKey(BV3_UtcToRome(s.dataUtc));
   int nowDay = BV3_DayKey(BV3_UtcToRome(in.nowUtc));
   if(dataDay <= in.tripFtmoDay) { r.why = "sito ancora sul giorno dello scatto"; return; }
   if(dataDay != nowDay) { r.why = "dati di un giorno FTMO diverso da oggi"; return; }
   double tpl = 0; bool have = false;
   if(s.hasTpl) { tpl = s.tpl; have = true; }
   else if(in.acceptDerived && s.hasMinTodayEq && s.hasEquity) { tpl = s.equity - s.minTodayEq; have = true; }
   if(!have) { r.why = "Today's permitted loss non disponibile"; return; }
   // coerenza con il budget FTMO giornaliero ricalcolato e lo stato MT5
   double dailyAmount = in.initialCapital * in.dailyLossPct / 100.0;
   double eqRef = 0; bool eqOk = false;
   if(s.hasEquity) { eqRef = s.equity; eqOk = true; }
   else if(in.mt5Flat) { eqRef = in.mt5Equity; eqOk = true; }
   if(!eqOk) { r.why = "equity del dato non confrontabile con MT5"; return; }
   double expected = eqRef - (in.mt5MidnightBalance - dailyAmount);
   if(MathAbs(tpl - expected) > in.tolerance + BV3_EPS)
     { r.why = "Today's permitted loss " + BV3_FmtMoney(tpl) + " incoerente con MT5 (" + BV3_FmtMoney(expected) + ")"; return; }
   if(s.hasEquity && in.mt5Flat && MathAbs(s.equity - in.mt5Equity) > in.tolerance + BV3_EPS)
     { r.why = "equity del sito diversa da MT5 a conto flat"; return; }
   if(!in.liquidationDone) { r.why = "liquidazione non completata"; return; }
   r.confirmed = true; r.verifiedDay = dataDay; r.tplUsed = tpl;
   r.why = "RESET FTMO CONFERMATO (giorno " + IntegerToString(dataDay) + ", Today's permitted loss " + BV3_FmtMoney(tpl) + ")";
  }


// Snapshot <-> file (scritto dal servizio, letto dagli EA). Il link non viene mai salvato.
string BV3_B(bool b) { return b ? "1" : "0"; }
string BV3_SnapshotSerialize(const BV3_FtmoSnapshot &s)
  {
   string o = "";
   o += BV3_KvPut("fetched", BV3_B(s.fetched));
   o += BV3_KvPut("fetchedUtc", IntegerToString((long)s.fetchedUtc));
   o += BV3_KvPut("parsed", BV3_B(s.parsed));
   o += BV3_KvPut("login", IntegerToString(s.login));
   o += BV3_KvPut("stage", s.stage);
   o += BV3_KvPut("productLine", s.productLine);
   o += BV3_KvPut("status", s.status);
   o += BV3_KvPut("dataUtc", IntegerToString((long)s.dataUtc));
   o += BV3_KvPut("hasTpl", BV3_B(s.hasTpl));               o += BV3_KvPut("tpl", DoubleToString(s.tpl, 2));
   o += BV3_KvPut("tplCcy", s.tplCcy);
   o += BV3_KvPut("hasMpl", BV3_B(s.hasMpl));               o += BV3_KvPut("mpl", DoubleToString(s.mpl, 2));
   o += BV3_KvPut("hasTodayProfit", BV3_B(s.hasTodayProfit)); o += BV3_KvPut("todayProfit", DoubleToString(s.todayProfit, 8));
   o += BV3_KvPut("hasEquity", BV3_B(s.hasEquity));         o += BV3_KvPut("equity", DoubleToString(s.equity, 2));
   o += BV3_KvPut("hasMinTodayEq", BV3_B(s.hasMinTodayEq)); o += BV3_KvPut("minTodayEq", DoubleToString(s.minTodayEq, 2));
   o += BV3_KvPut("hasMinAccEq", BV3_B(s.hasMinAccEq));     o += BV3_KvPut("minAccEq", DoubleToString(s.minAccEq, 2));
   o += BV3_KvPut("hasInitial", BV3_B(s.hasInitial));       o += BV3_KvPut("initial", DoubleToString(s.initial, 2));
   o += BV3_KvPut("hasMdlResult", BV3_B(s.hasMdlResult));   o += BV3_KvPut("mdlResult", DoubleToString(s.mdlResult, 2));
   o += BV3_KvPut("hasMlResult", BV3_B(s.hasMlResult));     o += BV3_KvPut("mlResult", DoubleToString(s.mlResult, 2));
   return o;
  }
void BV3_SnapshotDeserialize(const string &b, BV3_FtmoSnapshot &s)
  {
   BV3_SnapshotInit(s);
   s.fetched = BV3_KvL(b, "fetched", 0) != 0; s.fetchedUtc = (datetime)BV3_KvL(b, "fetchedUtc", 0);
   s.parsed = BV3_KvL(b, "parsed", 0) != 0; s.login = BV3_KvL(b, "login", 0);
   s.stage = BV3_KvS(b, "stage"); s.productLine = BV3_KvS(b, "productLine"); s.status = BV3_KvS(b, "status");
   s.dataUtc = (datetime)BV3_KvL(b, "dataUtc", 0);
   s.hasTpl = BV3_KvL(b, "hasTpl", 0) != 0; s.tpl = BV3_KvD(b, "tpl", 0); s.tplCcy = BV3_KvS(b, "tplCcy");
   s.hasMpl = BV3_KvL(b, "hasMpl", 0) != 0; s.mpl = BV3_KvD(b, "mpl", 0);
   s.hasTodayProfit = BV3_KvL(b, "hasTodayProfit", 0) != 0; s.todayProfit = BV3_KvD(b, "todayProfit", 0);
   s.hasEquity = BV3_KvL(b, "hasEquity", 0) != 0; s.equity = BV3_KvD(b, "equity", 0);
   s.hasMinTodayEq = BV3_KvL(b, "hasMinTodayEq", 0) != 0; s.minTodayEq = BV3_KvD(b, "minTodayEq", 0);
   s.hasMinAccEq = BV3_KvL(b, "hasMinAccEq", 0) != 0; s.minAccEq = BV3_KvD(b, "minAccEq", 0);
   s.hasInitial = BV3_KvL(b, "hasInitial", 0) != 0; s.initial = BV3_KvD(b, "initial", 0);
   s.hasMdlResult = BV3_KvL(b, "hasMdlResult", 0) != 0; s.mdlResult = BV3_KvD(b, "mdlResult", 0);
   s.hasMlResult = BV3_KvL(b, "hasMlResult", 0) != 0; s.mlResult = BV3_KvD(b, "mlResult", 0);
  }
// Stato ufficiale vs profilo locale. 0 = coerente/attivo, 1 = stato non operativo (blocco della fase),
// 2 = incoerenza materiale (riconciliazione richiesta), 3 = snapshot non applicabile (altro conto / non letto).
int BV3_SnapshotVsProfile(const BV3_FtmoSnapshot &s, const BV3_AccountProfile &p, string &why)
  {
   why = "";
   if(!s.fetched || !s.parsed) { why = "MetriX non letto"; return 3; }
   if(s.login != p.login) { why = "MetriX di un altro conto"; return 3; }
   if(s.status == "ended" || s.status == "failed" || s.status == "passed" || s.status == "completed")
     { why = "accountStatus " + s.status; return 1; }
   string ph = (p.phase == "Verification") ? "verification" : ((p.phase == "Challenge") ? "challenge" : p.phase);
   if(s.stage != "" && s.stage != ph) { why = "fase ufficiale " + s.stage + " diversa dal profilo " + p.phase; return 2; }
   if(s.productLine != "" && s.productLine != "two_step" && p.plan == "2-Step") { why = "piano ufficiale " + s.productLine; return 2; }
   if(s.hasInitial && MathAbs(s.initial - p.initialCapital) > 0.005) { why = "capitale ufficiale " + BV3_FmtMoney(s.initial) + " diverso dal profilo"; return 2; }
   return 0;
  }

#endif



typedef datetime (*BV3_ServerToRomeFn)(datetime);

//====================================================================
// File in Common\Files (condivisi tra le due varianti sullo stesso conto)
//====================================================================
bool BV3_ReadCommon(const string name, string &text)
  {
   if(!FileIsExist(name, FILE_COMMON)) return false;
   int h = FileOpen(name, FILE_READ | FILE_BIN | FILE_COMMON | FILE_SHARE_READ);
   if(h == INVALID_HANDLE) return false;
   uchar buf[];
   uint n = FileReadArray(h, buf);
   FileClose(h);
   text = CharArrayToString(buf, 0, (int)n, CP_UTF8);
   return true;
  }
bool BV3_WriteCommon(const string name, const string text)
  {
   string tmp = name + ".tmp";
   int h = FileOpen(tmp, FILE_WRITE | FILE_BIN | FILE_COMMON);
   if(h == INVALID_HANDLE) return false;
   uchar buf[];
   int n = StringToCharArray(text, buf, 0, WHOLE_ARRAY, CP_UTF8);
   if(n > 0) n--;
   uint w = FileWriteArray(h, buf, 0, n);
   FileClose(h);
   if((int)w != n) return false;
   return FileMove(tmp, FILE_COMMON, name, FILE_COMMON | FILE_REWRITE);
  }
// scope = login (operatività reale) oppure "T<login>" nello Strategy Tester (mai mescolati)
string BV3_RiskFile(const string scope)     { return "BV3_risk_" + scope + ".txt"; }
string BV3_SnapshotFile(long login)         { return "BV3_ftmo_snapshot_" + IntegerToString(login) + ".txt"; }
string BV3_QuotaFile(const string scope, const string sym, long magic)
  { return "BV3_quota_" + scope + "_" + sym + "_" + IntegerToString(magic) + ".txt"; }

//--- latch atomici per lo scatto (visibili subito all'altra variante)
string BV3_GvTrip(const string scope) { return "BV3_TRIP_" + scope; }
string BV3_GvConf(const string scope) { return "BV3_CONF_" + scope; }
string BV3_GvFtmoBlock(const string scope) { return "BV3_FTMOV_" + scope; }   // violazione/stato FTMO non operativo (mai azzerato)

void BV3_ReadLatch(const string scope, long &gvTrip, long &gvConf)
  {
   gvTrip = GlobalVariableCheck(BV3_GvTrip(scope)) ? (long)GlobalVariableGet(BV3_GvTrip(scope)) : 0;
   gvConf = GlobalVariableCheck(BV3_GvConf(scope)) ? (long)GlobalVariableGet(BV3_GvConf(scope)) : 0;
  }
// Stato FTMO non operativo registrato da qualunque istanza (sopravvive alla perdita del file comune)
void BV3_AdoptFtmoLatch(const string scope, BV3_RiskState &r)
  {
   if(r.ftmoBlocked || !GlobalVariableCheck(BV3_GvFtmoBlock(scope)) || GlobalVariableGet(BV3_GvFtmoBlock(scope)) <= 0.0) return;
   r.ftmoBlocked = true;
   r.ftmoBlockedWhy = "violazione/stato FTMO non operativo registrato in precedenza (latch GlobalVariable)";
  }
// Legge il file comune (false se assente, illeggibile o di un altro conto)
bool BV3_ReadRisk(const string scope, long login, BV3_RiskState &r)
  {
   string b;
   if(!BV3_ReadCommon(BV3_RiskFile(scope), b)) { BV3_RiskInit(r, login); return false; }
   return BV3_RiskDeserialize(b, login, r);
  }
// Caricamento all'avvio: file comune + latch GlobalVariable (scatto più recente prevale)
bool BV3_LoadRisk(const string scope, long login, BV3_RiskState &r)
  {
   bool ok = BV3_ReadRisk(scope, login, r);
   if(!ok) BV3_RiskInit(r, login);
   long t, c; BV3_ReadLatch(scope, t, c);
   BV3_RiskAdoptLatch(r, t, c);
   BV3_AdoptFtmoLatch(scope, r);
   return ok;
  }
// Scrittura: prima i latch (atomici), poi il file comune (scrittura su .tmp + rinomina)
bool BV3_SaveRisk(const string scope, const BV3_RiskState &r)
  {
   if(r.tripId > 0)
     {
      double cur = GlobalVariableCheck(BV3_GvTrip(scope)) ? GlobalVariableGet(BV3_GvTrip(scope)) : 0.0;
      if((double)r.tripId > cur) GlobalVariableSet(BV3_GvTrip(scope), (double)r.tripId);
     }
   if(r.confirmedTripId > 0 && r.confirmedTripId == r.tripId)
     {
      double cc = GlobalVariableCheck(BV3_GvConf(scope)) ? GlobalVariableGet(BV3_GvConf(scope)) : 0.0;
      if((double)r.confirmedTripId > cc) GlobalVariableSet(BV3_GvConf(scope), (double)r.confirmedTripId);
     }
   if(r.ftmoBlocked && !GlobalVariableCheck(BV3_GvFtmoBlock(scope))) GlobalVariableSet(BV3_GvFtmoBlock(scope), 1.0);
   GlobalVariablesFlush();
   return BV3_WriteCommon(BV3_RiskFile(scope), BV3_RiskSerialize(r));
  }
bool BV3_LoadSnapshot(long login, BV3_FtmoSnapshot &s)
  {
   string b;
   BV3_SnapshotInit(s);
   if(!BV3_ReadCommon(BV3_SnapshotFile(login), b)) return false;
   BV3_SnapshotDeserialize(b, s);
   return true;
  }

//====================================================================
// Log senza ripetizioni su ogni tick
//====================================================================
string g_bv3LogKeys[];
string g_bv3LogMsgs[];
void BV3_LogOnce(const string key, const string msg)
  {
   int n = ArraySize(g_bv3LogKeys);
   for(int i = 0; i < n; i++)
      if(g_bv3LogKeys[i] == key)
        {
         if(g_bv3LogMsgs[i] == msg) return;
         g_bv3LogMsgs[i] = msg; Print(msg); return;
        }
   ArrayResize(g_bv3LogKeys, n + 1); ArrayResize(g_bv3LogMsgs, n + 1);
   g_bv3LogKeys[n] = key; g_bv3LogMsgs[n] = msg; Print(msg);
  }

//====================================================================
// Dati di mercato aggiornati
//====================================================================
bool BV3_QuoteFresh(const string sym, int maxAgeSec)
  {
   if(MQLInfoInteger(MQL_TESTER)) return true;
   if(!TerminalInfoInteger(TERMINAL_CONNECTED)) return false;
   MqlTick t;
   if(!SymbolInfoTick(sym, t)) return false;
   if(t.bid <= 0 || t.ask <= 0) return false;
   return (TimeTradeServer() - t.time) <= maxAgeSec;
  }

//====================================================================
// Balance a mezzanotte e flussi esterni da storico (modello di riferimento;
// all'integrazione prevale il modulo di perdita giornaliera della 1.03)
//====================================================================
struct BV3_DayLedger
  {
   double startBalance;
   double netFlows;
   bool   unreconciled;
   int    entriesToday;    // aperture effettive dell'intero conto (giorni di trading)
  };
bool BV3_DayLedgerFromHistory(datetime serverDayStart, BV3_DayLedger &d)
  {
   d.startBalance = 0; d.netFlows = 0; d.unreconciled = false; d.entriesToday = 0;
   if(!HistorySelect(serverDayStart, TimeTradeServer() + 86400)) return false;
   double sumBalance = 0.0;
   int n = HistoryDealsTotal();
   for(int i = 0; i < n; i++)
     {
      ulong t = HistoryDealGetTicket(i);
      if(t == 0) continue;
      if((datetime)HistoryDealGetInteger(t, DEAL_TIME) < serverDayStart) continue;
      long type = HistoryDealGetInteger(t, DEAL_TYPE);
      double amt = HistoryDealGetDouble(t, DEAL_PROFIT) + HistoryDealGetDouble(t, DEAL_SWAP) +
                   HistoryDealGetDouble(t, DEAL_COMMISSION) + HistoryDealGetDouble(t, DEAL_FEE);
      if(type == DEAL_TYPE_CREDIT) { d.netFlows += amt; continue; }   // il credito tocca l'equity, non il balance
      sumBalance += amt;
      if(type == DEAL_TYPE_BALANCE || type == DEAL_TYPE_BONUS) d.netFlows += amt;
      else if(type == DEAL_TYPE_CORRECTION) { d.netFlows += amt; d.unreconciled = true; }
      long entry = HistoryDealGetInteger(t, DEAL_ENTRY);
      if((type == DEAL_TYPE_BUY || type == DEAL_TYPE_SELL) && (entry == DEAL_ENTRY_IN || entry == DEAL_ENTRY_INOUT)) d.entriesToday++;
     }
   d.startBalance = AccountInfoDouble(ACCOUNT_BALANCE) - sumBalance;
   return true;
  }

// Giorni FTMO (CE(S)T = Roma) con almeno un'apertura effettiva sull'intero conto nella fase
int BV3_TradingDays(datetime serverPhaseStart, BV3_ServerToRomeFn toRome)
  {
   if(!HistorySelect(serverPhaseStart, TimeTradeServer() + 86400)) return -1;
   int days[]; int nd = 0;
   int n = HistoryDealsTotal();
   for(int i = 0; i < n; i++)
     {
      ulong t = HistoryDealGetTicket(i);
      if(t == 0) continue;
      long type = HistoryDealGetInteger(t, DEAL_TYPE), entry = HistoryDealGetInteger(t, DEAL_ENTRY);
      if(!((type == DEAL_TYPE_BUY || type == DEAL_TYPE_SELL) && (entry == DEAL_ENTRY_IN || entry == DEAL_ENTRY_INOUT))) continue;
      int k = BV3_DayKey(toRome((datetime)HistoryDealGetInteger(t, DEAL_TIME)));
      bool seen = false;
      for(int j = 0; j < nd; j++) if(days[j] == k) { seen = true; break; }
      if(!seen) { ArrayResize(days, nd + 1); days[nd++] = k; }
     }
   return nd;
  }

//====================================================================
// Quota Londra: ricostruzione da ordini, deal e identificatori stabili
//====================================================================
// Ricerca dell'ordine d'ingresso Londra della richiesta reqId (commento d'ingresso v3).
// 1 = eseguito (almeno un deal), 0 = chiuso senza fill, 2 = ancora attivo, -1 = nessuna traccia.
// Richiede HistorySelect già eseguito sull'intervallo del giorno.
int BV3_FindTaggedOrder(long reqId, const string prefix, ulong &orderTicket, long &positionId)
  {
   orderTicket = 0; positionId = 0;
   string tag = BV3_EntryComment(prefix, BV3_ReqSide(reqId), BV3_ReqClose(reqId), BV3_PROFILE_LONDON);
   int n = HistoryOrdersTotal();
   for(int i = 0; i < n; i++)
     {
      ulong o = HistoryOrderGetTicket(i);
      if(o == 0) continue;
      if(HistoryOrderGetString(o, ORDER_COMMENT) != tag) continue;
      orderTicket = o;
      positionId = HistoryOrderGetInteger(o, ORDER_POSITION_ID);
      long st = HistoryOrderGetInteger(o, ORDER_STATE);
      double filled = HistoryOrderGetDouble(o, ORDER_VOLUME_INITIAL) - HistoryOrderGetDouble(o, ORDER_VOLUME_CURRENT);
      if(st == ORDER_STATE_FILLED || st == ORDER_STATE_PARTIAL || filled > 0.0) return 1;
      return 0;
     }
   for(int i = 0; i < OrdersTotal(); i++)
     {
      ulong o = OrderGetTicket(i);
      if(o != 0 && OrderGetString(ORDER_COMMENT) == tag) { orderTicket = o; return 2; }
     }
   return -1;
  }

// Ricostruzione della quota del giorno di Roma da deal d'ingresso (sym+magic), ordini e commenti.
// Ingressi v3: profilo dal commento ("L" = Londra). Ingressi 1.03 senza profilo: imputati alla
// finestra se l'ordine è stato inviato in [08:00,15:30) Roma. Voci in volo/incerte del file:
// risolte con l'ordine taggato; senza traccia dopo uncertainResolveSec si considerano senza fill.
// Ritorna false se resta almeno un esito incerto (nuovi invii Londra sospesi).
bool BV3_RebuildLondonQuota(CBV3LondonQuota &q, const string sym, long magic, const string prefix,
                            datetime serverDayStart, datetime serverNow, BV3_ServerToRomeFn toRome,
                            int uncertainResolveSec, datetime nowRome)
  {
   q.SetReconciled(false);
   if(!HistorySelect(serverDayStart - 86400, serverNow + 86400)) return false;
   int n = HistoryDealsTotal();
   for(int i = 0; i < n; i++)
     {
      ulong d = HistoryDealGetTicket(i);
      if(d == 0) continue;
      if((datetime)HistoryDealGetInteger(d, DEAL_TIME) < serverDayStart) continue;
      if(HistoryDealGetString(d, DEAL_SYMBOL) != sym || HistoryDealGetInteger(d, DEAL_MAGIC) != magic) continue;
      long type = HistoryDealGetInteger(d, DEAL_TYPE), entry = HistoryDealGetInteger(d, DEAL_ENTRY);
      if(!((type == DEAL_TYPE_BUY || type == DEAL_TYPE_SELL) && (entry == DEAL_ENTRY_IN || entry == DEAL_ENTRY_INOUT))) continue;
      ulong ord = (ulong)HistoryDealGetInteger(d, DEAL_ORDER);
      long pos = HistoryDealGetInteger(d, DEAL_POSITION_ID);
      string cm = HistoryDealGetString(d, DEAL_COMMENT);
      datetime setup = (datetime)HistoryDealGetInteger(d, DEAL_TIME);
      // ordine già nella selezione di HistorySelect (nessun HistoryOrderSelect dentro il ciclo sui deal)
      datetime ts = (datetime)HistoryOrderGetInteger(ord, ORDER_TIME_SETUP);
      if(ts > 0)
        {
         string oc = HistoryOrderGetString(ord, ORDER_COMMENT);
         if(oc != "") cm = oc;
         setup = ts;
        }
      int sd = 0; datetime cl = 0;
      int prof = BV3_ParseEntryComment(cm, prefix, sd, cl);
      datetime rome = toRome(setup);
      long rq = (prof >= 0) ? BV3_ReqId(sd, cl) : -(long)ord;
      bool london = (prof == BV3_PROFILE_LONDON) || ((prof == BV3_PROFILE_LEGACY || prof < 0) && BV3_InLondon(rome));
      if(london) q.AddFromHistory(rq, (long)ord, pos, true, rome);
     }
   bool certain = true;
   for(int k = q.Count() - 1; k >= 0; k--)
     {
      BV3_QuotaEntry e;
      if(!q.EntryAt(k, e) || e.state == BV3_Q_FILLED) continue;
      ulong ot; long pid;
      int f = BV3_FindTaggedOrder(e.reqId, prefix, ot, pid);
      if(f == 1) q.ResolveUncertain(e.reqId, true, (long)ot, pid);
      else if(f == 0) q.ResolveUncertain(e.reqId, false, 0, 0);
      else if(f == -1 && nowRome - e.sendRome > uncertainResolveSec) q.ResolveUncertain(e.reqId, false, 0, 0);
      else certain = false;
     }
   q.SetReconciled(true);
   return certain;
  }
bool BV3_SaveQuota(const CBV3LondonQuota &q, const string scope, const string sym, long magic)
  { return BV3_WriteCommon(BV3_QuotaFile(scope, sym, magic), q.Serialize()); }
void BV3_LoadQuotaPending(CBV3LondonQuota &q, const string scope, const string sym, long magic)
  {
   string b;
   if(!BV3_ReadCommon(BV3_QuotaFile(scope, sym, magic), b)) return;
   if((int)BV3_KvL(b, "day", 0) != q.Day()) return;
   int from = 0;
   while(true)
     {
      int p = StringFind(b, "q=", from);
      if(p < 0) break;
      int e = StringFind(b, "\n", p); if(e < 0) e = StringLen(b);
      string row = StringSubstr(b, p + 2, e - p - 2);
      string f[];
      if(StringSplit(row, ',', f) == 4)
         q.RestorePending(StringToInteger(f[0]), StringToInteger(f[1]), (int)StringToInteger(f[2]), (datetime)StringToInteger(f[3]));
      from = e;
     }
  }

//====================================================================
// Esposizione dell'intero conto fino agli SL (posizioni + ordini)
//====================================================================
// commissione per lotto e per lato osservata sull'ultimo ingresso del simbolo (-1 se ignota)
string   g_bv3CommSym[];
double   g_bv3CommVal[];
datetime g_bv3CommAt[];
double BV3_CommissionScan(const string sym)
  {
   if(!HistorySelect(TimeTradeServer() - 60 * 86400, TimeTradeServer() + 86400)) return -1.0;
   for(int i = HistoryDealsTotal() - 1; i >= 0; i--)
     {
      ulong t = HistoryDealGetTicket(i);
      if(t == 0 || HistoryDealGetString(t, DEAL_SYMBOL) != sym) continue;
      long entry = HistoryDealGetInteger(t, DEAL_ENTRY);
      double v = HistoryDealGetDouble(t, DEAL_VOLUME);
      if((entry == DEAL_ENTRY_IN || entry == DEAL_ENTRY_INOUT) && v > 0.0)
         return MathAbs(HistoryDealGetDouble(t, DEAL_COMMISSION)) / v;
     }
   return -1.0;
  }
// cache di 120 s per simbolo (chiamata dal pannello a ogni secondo)
double BV3_CommissionPerLotSide(const string sym, double overrideValue)
  {
   if(overrideValue >= 0.0) return overrideValue;
   datetime now = TimeTradeServer();
   int n = ArraySize(g_bv3CommSym);
   for(int i = 0; i < n; i++)
      if(g_bv3CommSym[i] == sym)
        {
         if(now - g_bv3CommAt[i] < 120) return g_bv3CommVal[i];
         g_bv3CommVal[i] = BV3_CommissionScan(sym); g_bv3CommAt[i] = now;
         return g_bv3CommVal[i];
        }
   ArrayResize(g_bv3CommSym, n + 1); ArrayResize(g_bv3CommVal, n + 1); ArrayResize(g_bv3CommAt, n + 1);
   g_bv3CommSym[n] = sym; g_bv3CommVal[n] = BV3_CommissionScan(sym); g_bv3CommAt[n] = now;
   return g_bv3CommVal[n];
  }
void BV3_CommissionCacheReset() { ArrayResize(g_bv3CommSym, 0); ArrayResize(g_bv3CommVal, 0); ArrayResize(g_bv3CommAt, 0); }
// swap di una notte in valuta conto (solo modalità a punti; -1 se non stimabile)
double BV3_SwapCost(const string sym, bool isBuy, double vol)
  {
   long mode = SymbolInfoInteger(sym, SYMBOL_SWAP_MODE);
   if(mode == SYMBOL_SWAP_MODE_DISABLED) return 0.0;
   if(mode != SYMBOL_SWAP_MODE_POINTS) return -1.0;
   double pts = SymbolInfoDouble(sym, isBuy ? SYMBOL_SWAP_LONG : SYMBOL_SWAP_SHORT);
   double tv = SymbolInfoDouble(sym, SYMBOL_TRADE_TICK_VALUE), ts = SymbolInfoDouble(sym, SYMBOL_TRADE_TICK_SIZE);
   double pt = SymbolInfoDouble(sym, SYMBOL_POINT);
   if(ts <= 0.0) return -1.0;
   double money = pts * pt / ts * tv * vol;
   MqlDateTime s; TimeToStruct(TimeTradeServer(), s);
   if(s.day_of_week == (int)SymbolInfoInteger(sym, SYMBOL_SWAP_ROLLOVER3DAYS)) money *= 3.0;
   return MathMax(0.0, -money);
  }

struct BV3_Exposure
  {
   double openAddLoss;
   double pendingLoss;
   bool   missingSL;
   bool   costUnknown;
   string what;
   int    positions;
   int    orders;
  };
void BV3_ComputeExposure(BV3_Exposure &e, ulong excludePosition, const string eaSymbol, double eaCommOverride, bool nearRollover)
  {
   e.openAddLoss = 0; e.pendingLoss = 0; e.missingSL = false; e.costUnknown = false; e.what = ""; e.positions = 0; e.orders = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong tk = PositionGetTicket(i);
      if(tk == 0 || tk == excludePosition) continue;
      string sym = PositionGetString(POSITION_SYMBOL);
      bool buy = PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY;
      double vol = PositionGetDouble(POSITION_VOLUME), sl = PositionGetDouble(POSITION_SL), cur = PositionGetDouble(POSITION_PRICE_CURRENT);
      e.positions++;
      if(sl <= 0.0) { e.missingSL = true; e.what += sym + " #" + IntegerToString((long)tk) + " senza SL; "; continue; }
      double p = 0.0;
      if(!OrderCalcProfit(buy ? ORDER_TYPE_BUY : ORDER_TYPE_SELL, sym, vol, cur, sl, p)) { e.costUnknown = true; e.what += sym + " OrderCalcProfit; "; continue; }
      double add = MathMax(0.0, -p);
      double c = BV3_CommissionPerLotSide(sym, sym == eaSymbol ? eaCommOverride : -1.0);
      if(c < 0.0) { e.costUnknown = true; e.what += sym + " commissione; "; }
      else add += c * vol;
      if(nearRollover)
        {
         double sw = BV3_SwapCost(sym, buy, vol);
         if(sw < 0.0) { e.costUnknown = true; e.what += sym + " swap; "; } else add += sw;
        }
      e.openAddLoss += add;
     }
   for(int i = OrdersTotal() - 1; i >= 0; i--)
     {
      ulong tk = OrderGetTicket(i);
      if(tk == 0) continue;
      string sym = OrderGetString(ORDER_SYMBOL);
      long type = OrderGetInteger(ORDER_TYPE);
      bool buy = (type == ORDER_TYPE_BUY || type == ORDER_TYPE_BUY_LIMIT || type == ORDER_TYPE_BUY_STOP || type == ORDER_TYPE_BUY_STOP_LIMIT);
      double vol = OrderGetDouble(ORDER_VOLUME_CURRENT), sl = OrderGetDouble(ORDER_SL), op = OrderGetDouble(ORDER_PRICE_OPEN);
      if(type == ORDER_TYPE_BUY || type == ORDER_TYPE_SELL)
        {
         MqlTick t; if(SymbolInfoTick(sym, t)) op = buy ? t.ask : t.bid;
        }
      e.orders++;
      if(sl <= 0.0) { e.missingSL = true; e.what += sym + " ordine #" + IntegerToString((long)tk) + " senza SL; "; continue; }
      double p = 0.0;
      if(!OrderCalcProfit(buy ? ORDER_TYPE_BUY : ORDER_TYPE_SELL, sym, vol, op, sl, p)) { e.costUnknown = true; continue; }
      double c = BV3_CommissionPerLotSide(sym, sym == eaSymbol ? eaCommOverride : -1.0);
      if(c < 0.0) { e.costUnknown = true; e.what += sym + " commissione; "; c = 0.0; }
      e.pendingLoss += MathMax(0.0, -p) + 2.0 * c * vol;
     }
  }

// Rischio della nuova gamba dal prezzo eseguibile allo SL effettivo, più commissioni
// di apertura e chiusura e un margine esplicito di slippage sullo stop.
bool BV3_NewLegLoss(int side, const string sym, double lot, double pipSize, double slPips, double slipPips,
                    double commSide, double &loss, double &execPrice, double &slPrice)
  {
   MqlTick t;
   if(!SymbolInfoTick(sym, t)) return false;
   double tick = SymbolInfoDouble(sym, SYMBOL_TRADE_TICK_SIZE);
   execPrice = (side == BV3_BUY) ? t.ask : t.bid;
   double tpDummy;
   BV3_Levels(side, execPrice, pipSize, slPips, 0, tick, slPrice, tpDummy);
   ENUM_ORDER_TYPE ot = (side == BV3_BUY) ? ORDER_TYPE_BUY : ORDER_TYPE_SELL;
   double p = 0.0, ps = 0.0;
   if(!OrderCalcProfit(ot, sym, lot, execPrice, slPrice, p)) return false;
   double slipPrice = (side == BV3_BUY) ? slPrice - slipPips * pipSize : slPrice + slipPips * pipSize;
   if(!OrderCalcProfit(ot, sym, lot, slPrice, slipPrice, ps)) return false;
   if(commSide < 0.0) return false;
   loss = MathMax(0.0, -p) + MathMax(0.0, -ps) + 2.0 * commSide * lot;
   return true;
  }

//====================================================================
// Percorso di equity del giorno ricostruibile?
//====================================================================
// Noto se l'EA (o l'altra variante) ha registrato un battito oggi con buco <= maxGapSec,
// oppure se nel buco il conto è rimasto flat (equity = balance noto dai deal),
// oppure se l'utente ha confermato la verifica su MetriX per oggi (ackDay = YYYYMMDD).
bool BV3_EquityPathKnown(const BV3_RiskState &r, int todayKey, datetime serverDayStart, datetime nowUtc,
                         datetime nowServer, int maxGapSec, int ackDay)
  {
   if(ackDay == todayKey) return true;
   datetime gapStartServer = serverDayStart;
   if(r.day == todayKey && r.heartbeatUtc > 0)
     {
      if(nowUtc - r.heartbeatUtc <= maxGapSec) return true;
      datetime hbServer = nowServer - (nowUtc - r.heartbeatUtc);
      gapStartServer = (hbServer > serverDayStart) ? hbServer : serverDayStart;
     }
   // posizioni aperte ora: l'equity del buco non è nota
   for(int i = PositionsTotal() - 1; i >= 0; i--)
      if(PositionGetTicket(i) != 0) return false;
   if(!HistorySelect(gapStartServer, nowServer + 60)) return false;
   for(int i = 0; i < HistoryDealsTotal(); i++)
     {
      ulong t = HistoryDealGetTicket(i);
      if(t == 0) continue;
      if((datetime)HistoryDealGetInteger(t, DEAL_TIME) < gapStartServer) continue;
      long type = HistoryDealGetInteger(t, DEAL_TYPE);
      if(type == DEAL_TYPE_BUY || type == DEAL_TYPE_SELL) return false;   // operatività nel buco
     }
   return true;
  }

#endif



//+------------------------------------------------------------------+
//| Enumerazioni degli input                                         |
//+------------------------------------------------------------------+
enum ENUM_BMX_SERVER_TZ
  {
   BMX_TZ_NY_CLOSE = 0, // FTMO: GMT+2 / GMT+3 con regole USA (New York + 7h)
   BMX_TZ_EU_DST   = 1, // GMT+2 / GMT+3 con regole UE
   BMX_TZ_FIXED    = 2  // Offset fisso, nessuna ora legale
  };

enum ENUM_BMX_FILLING
  {
   BMX_FILL_AUTO   = 0, // Automatico dai flag del simbolo
   BMX_FILL_FOK    = 1, // Fill or Kill
   BMX_FILL_IOC    = 2, // Immediate or Cancel
   BMX_FILL_RETURN = 3  // Return
  };

//+------------------------------------------------------------------+
//| Input                                                            |
//+------------------------------------------------------------------+
input group "1) Simbolo e segnali"
input string          InpSymbol            = "";         // Simbolo (vuoto = simbolo del grafico, suffisso incluso)
input ENUM_TIMEFRAMES InpSignalTF          = PERIOD_M15; // Timeframe dei segnali
input int             InpBaricentroPeriod  = 10;         // Baricentro: periodo SMA su HL2 (spostamento 0)
input int             InpJawPeriod         = 13;         // Jaw: periodo SMMA su HL2
input int             InpJawShift          = 8;          // Jaw: spostamento in avanti (barre)
input int             InpTeethPeriod       = 8;          // Teeth: periodo SMMA su HL2
input int             InpTeethShift        = 5;          // Teeth: spostamento in avanti (barre)
input int             InpLipsPeriod        = 5;          // Lips: periodo SMMA su HL2
input int             InpLipsShift         = 3;          // Lips: spostamento in avanti (barre)
input int             InpWarmupBars        = 600;        // Barre di inizializzazione delle medie
input int             InpMaxSignalDelayMin = 0;          // Ritardo max d'invio dopo la chiusura M15 (min, 0 = primo tick negoziabile)
input bool            InpWaitBarAfterReconnect = true;   // Dopo una riconnessione opera solo da una nuova M15 chiusa

input group "2) Conferme Alligator"
input int             MaxBarreTraConfermaEBaricentro = -1;   // Barre max tra conferma e baricentro (-1 illimitate, 0 stessa candela)
input bool            ConsumaConfermaAlFill          = true; // Consuma la conferma al primo riempimento
input int             InpReplayBars                  = 3000; // Barre M15 rilette dallo storico all'avvio
input bool            InpPersistInTester             = false;// Usa il file di stato anche nel Tester

input group "3) Esposizione e inversioni"
input long            InpMagic                 = 26112701; // Magic Number
input bool            InpAllowReversal         = true;     // Consenti l'inversione su segnale opposto completo
input int             InpMinBarsBeforeReversal = 1;        // Barre M15 minime tra chiusura candela d'ingresso e d'inversione
input bool            InpInstanceLock          = true;     // Blocca istanze duplicate (stesso conto/simbolo/magic)
input string          InpCommentPrefix         = "BMX";    // Prefisso dei commenti ordine

input group "4) Rischio, lotti e ordini"
input double          InpLotBase           = 1.00;  // Lotto base
input double          InpLotAfterSLStreak  = 1.50;  // Lotto dopo la serie di SL (massimo)
input int             InpSLStreakForBoost  = 3;     // SL consecutivi per usare il lotto maggiorato
input double          InpPipSize           = 0.10;  // Valore di 1 pip in prezzo
input double          InpSLPips            = 100;   // Stop Loss (pip)
input double          InpTPPips            = 150;   // Take Profit (pip)
input double          MaxDailyLossPercent  = 4.0;   // Limite perdita giornaliera: % del balance a inizio giorno di Roma (equity del conto)
input int             InpDeviationPoints   = 50;    // Slippage massimo (punti)
input int             InpSendRetries       = 2;     // Ritenti tecnici immediati (requote / prezzo cambiato)
input ENUM_BMX_FILLING InpFilling          = BMX_FILL_AUTO; // Modalita' di riempimento
input int             InpModifyRetrySec    = 2;     // Intervallo ritenti per adeguare SL/TP al fill (s)
input int             InpMaxModifyTries    = 60;    // Tentativi massimi di adeguamento SL/TP per posizione
input int             InpHistoryDays       = 120;   // Giorni di storico per i contatori
input int             InpMaxTickAgeSec     = 60;    // Eta' massima del tick per considerarlo negoziabile (s)

input group "5) Sessioni (ora di Roma, inizio incluso, fine esclusa)"
input string          InpFreeWindows       = "12:00-20:00,23:00-07:00"; // Fasce senza tetto di aperture
input string          InpLimitedWindows    = "07:00-12:00,20:00-23:00"; // Fasce fuori fascia (con tetto giornaliero)
input int             InpMaxLimitedOpens   = 3;     // Max aperture fuori fascia per giorno civile di Roma

input group "6) Fusi orari"
input ENUM_BMX_SERVER_TZ InpServerTz       = BMX_TZ_NY_CLOSE; // Profilo dell'ora server
input int             InpServerBaseOffsetMin = 120; // Offset server in ora solare (minuti da UTC)
input int             InpServerDstExtraMin   = 60;  // Minuti aggiunti in ora legale
input string          InpServerTzExceptions  = "";  // Eccezioni: AAAA.MM.GG HH:MM-AAAA.MM.GG HH:MM=+HH:MM;...
input bool            InpCheckLiveOffset     = true;// Confronta l'offset live (TimeTradeServer-TimeGMT)

input group "7) Weekend"
input bool            InpWeekendLiquidation  = true;    // Liquidazione del venerdi attiva
input string          InpFridayCutoffRome    = "22:45"; // Orario limite del venerdi (Roma)
input int             InpMinutesBeforeClose  = 15;      // Minuti prima dell'ultima chiusura negoziabile
input string          InpSessionExceptions   = "2026.11.27,XAUUSD,CLOSE,21:45;2026.12.25,XAU*,CLOSED;2027.01.01,XAU*,CLOSED"; // Eccezioni sessioni (ora server)
input int             InpLiquidationRetrySec = 3;       // Intervallo ritenti delle chiusure (s)

input group "8) Log"
input bool            InpVerboseLog = false; // Log di ogni barra M15 (valori delle linee)
input bool            InpCsvLog     = true;  // Registro CSV in MQL5\Files

#ifndef BV3_NO_LOND
input group "9) Londra 08:00-15:30 Roma (solo v3 principale)"
input bool            InpLondonQuotaOn     = true;  // Tetto di ingressi effettivi Londra attivo
input int             InpLondonMaxEntries  = 2;     // Ingressi effettivi max per giorno (BUY+SELL insieme)
input double          InpLondonSLPips      = 100;   // Stop Loss Londra (pip strategia)
input double          InpLondonTPPips      = 100;   // Take Profit Londra (pip strategia)
input bool            InpLondonER          = true;  // Filtro ER + HOLD attivo (solo Londra)
input int             InpErLength          = 12;    // ER: numero di variazioni (12 = 13 chiusure)
input double          InpErEnterLateral    = 0.25;  // ER: entra in laterale con ER <= soglia
input double          InpErExitLateral     = 0.40;  // ER: torna operativo con ER >= soglia ...
input int             InpErUnlockBars      = 2;     // ... per N chiusure consecutive
input ENUM_BV3_LONDON_WT_MODE LondonWTMode = DIREZIONE; // WaveTrend: DIREZIONE o INCROCIO_STESSA_BARRA
input int             InpWtChannel         = 10;    // WaveTrend: periodo canale (ESA, D)
input int             InpWtAverage         = 21;    // WaveTrend: periodo WT1
input int             InpWtSignal          = 4;     // WaveTrend: SMA di WT1 (WT2)
input int             InpWtWarmupBars      = 200;   // WaveTrend: barre di riscaldamento
input int             InpQuotaUncertainSec = 120;   // Esito incerto senza traccia: secondi prima di liberare lo slot
#else
// variante _no_lond: nessun parametro Londra (la finestra e' esclusa)
const bool            InpLondonQuotaOn     = false;
const int             InpLondonMaxEntries  = 0;
const double          InpLondonSLPips      = 100;
const double          InpLondonTPPips      = 100;
const bool            InpLondonER          = false;
const int             InpErLength          = 12;
const double          InpErEnterLateral    = 0.25;
const double          InpErExitLateral     = 0.40;
const int             InpErUnlockBars      = 2;
const ENUM_BV3_LONDON_WT_MODE LondonWTMode = DIREZIONE;
const int             InpWtChannel         = 10;
const int             InpWtAverage         = 21;
const int             InpWtSignal          = 4;
const int             InpWtWarmupBars      = 200;
const int             InpQuotaUncertainSec = 120;
#endif

input group "10) Profilo conto FTMO (vincolato al login)"
input long            InpProfileLogin          = 0;            // Login del profilo (0 = nessun profilo: ingressi bloccati)
input bool            InpProfileSimulated      = false;        // Profilo simulato esplicito (solo Strategy Tester)
input string          InpProfilePlan           = "2-Step";     // Piano
input string          InpProfilePhase          = "Verification"; // Fase (Challenge / Verification)
input string          InpProfileCurrency       = "USD";        // Valuta del conto
input double          InpProfileInitialCapital = 10000.0;      // Capitale iniziale
input double          InpProfileDailyLossPct   = 5.0;          // Max Daily Loss (% del capitale iniziale)
input double          InpProfileMaxLossPct     = 10.0;         // Max Loss (% del capitale iniziale)
input double          InpProfileTargetPct      = 5.0;          // Profit Target (% del capitale iniziale)
input int             InpProfileMinDays        = 4;            // Giorni di trading minimi
input string          InpProfilePhaseStart     = "";           // Primo giorno della fase AAAA.MM.GG (CE(S)T)

input group "11) Controllo monetario pre-ingresso (intero conto)"
input double          InpRiskReserve           = 0.0;   // Riserva in valuta conto
input double          InpSlippagePips          = 5.0;   // Margine di slittamento sullo SL (pip strategia)
input double          InpCommissionPerLotSide  = -1.0;  // Commissione per lotto e lato (-1 = dallo storico)
input int             InpRolloverGuardMin      = 60;    // Minuti prima della mezzanotte CE(S)T con verifica rollover
input int             InpEquityGapMaxSec       = 300;   // Buco massimo di monitoraggio dell'equity con esposizione (s)
input int             InpEquityPathAckDay      = 0;     // Verifica manuale su MetriX del percorso equity: giorno AAAAMMGG

input group "12) Reset FTMO dopo lo stop -4% (Account MetriX)"
input int             InpFtmoCheckSec          = 60;    // Lettura dello snapshot del servizio ogni (s)
input int             InpFtmoMaxDataAgeMin     = 360;   // Eta' massima del dato MetriX al download (min)
input double          InpFtmoTolerance         = 0.01;  // Tolleranza di visualizzazione (valuta)
input bool            FtmoAcceptDerivedPermittedLoss = false; // Ammetti Today's permitted loss derivato (equity - minTodaysEquityLimit)
input bool            InpTesterSimulateFtmo    = true;  // Solo Tester con profilo simulato: dati FTMO simulati per il reset
input bool            InpShowPanel             = true;  // Pannello Summary sul grafico

// BEGIN_CORE
//==================================================================
// CORE PORTABILE: logica pura (tempo, sessioni, segnali, contatori,
// vincoli d'ingresso). Non usa API di trading ed e' compilato anche
// dall'harness di test C++ (tests/), che estrae questa sezione.
//==================================================================
#define BMX_LINE_JAW      1
#define BMX_LINE_TEETH    2
#define BMX_LINE_LIPS     4

#define BMX_SESS_NONE     0
#define BMX_SESS_FREE     1
#define BMX_SESS_LIMITED  2

#define BMX_CK_OPEN       0
#define BMX_CK_SL         1
#define BMX_CK_TP         2
#define BMX_CK_REVERSAL   3
#define BMX_CK_WEEKEND    4
#define BMX_CK_OTHER      5
#define BMX_CK_DAILYDD    6

#define BMX_SRV_NY_CLOSE  0
#define BMX_SRV_EU        1
#define BMX_SRV_FIXED     2

#define BMX_DX_CLOSED     1
#define BMX_DX_CLOSE      2
#define BMX_DX_OPEN       3
#define BMX_DX_SESSION    4

#define BMX_GATE_BLOCK    0
#define BMX_GATE_OPEN     1
#define BMX_GATE_REVERSE  2

#define BMX_MAX_PERIOD    64
#define BMX_MAX_WIN       16
#define BMX_MAX_TZEX      32
#define BMX_MAX_DAYEX     64
#define BMX_MAX_SESS      10
#define BMX_WS_SIZE       70
#define BMX_MAX_IV        40
#define BMX_MAX_REC       2048
#define BMX_MAX_IDS       64

//------------------------------------------------------------------
// Calendario
//------------------------------------------------------------------
datetime BmxMakeTime(int y,int mo,int d,int h,int mi,int s)
  {
   MqlDateTime t;
   t.year=y; t.mon=mo; t.day=d; t.hour=h; t.min=mi; t.sec=s;
   t.day_of_week=0; t.day_of_year=0;
   return StructToTime(t);
  }
int BmxDow(datetime t)         { MqlDateTime s; TimeToStruct(t,s); return s.day_of_week; }
int BmxYear(datetime t)        { MqlDateTime s; TimeToStruct(t,s); return s.year; }
int BmxYmd(datetime t)         { MqlDateTime s; TimeToStruct(t,s); return s.year*10000+s.mon*100+s.day; }
int BmxMinuteOfDay(datetime t) { MqlDateTime s; TimeToStruct(t,s); return s.hour*60+s.min; }
datetime BmxDayStart(datetime t) { return (datetime)(((long)t/86400)*86400); }

datetime BmxNthSunday(int y,int mo,int n)
  {
   datetime first=BmxMakeTime(y,mo,1,0,0,0);
   int dow=BmxDow(first);
   int add=(7-dow)%7;
   return first+(add+7*(n-1))*86400;
  }
datetime BmxLastSunday(int y,int mo)
  {
   int ny=y,nm=mo+1;
   if(nm>12) { nm=1; ny++; }
   datetime last=BmxMakeTime(ny,nm,1,0,0,0)-86400;
   return last-BmxDow(last)*86400;
  }

//------------------------------------------------------------------
// Ora legale: USA (New York) ed Europa (Roma), istanti in UTC
//------------------------------------------------------------------
bool BmxUsDstUtc(datetime u)
  {
   int y=BmxYear(u);
   datetime st=0,en=0;
   if(y>=2007)      { st=BmxNthSunday(y,3,2)+7*3600; en=BmxNthSunday(y,11,1)+6*3600; }
   else if(y>=1987) { st=BmxNthSunday(y,4,1)+7*3600; en=BmxLastSunday(y,10)+6*3600; }
   else return false;
   return (u>=st && u<en);
  }
bool BmxEuDstUtc(datetime u)
  {
   int y=BmxYear(u);
   if(y<1981) return false;
   datetime st=BmxLastSunday(y,3)+3600;
   datetime en=(y>=1996) ? BmxLastSunday(y,10)+3600 : BmxLastSunday(y,9)+3600;
   return (u>=st && u<en);
  }

//------------------------------------------------------------------
// Profilo dell'ora server (configurato dalla parte MQL5 / dai test)
//------------------------------------------------------------------
int      g_tzProfile=BMX_SRV_NY_CLOSE;
int      g_tzBaseMin=120;
int      g_tzDstMin=60;
int      g_tzExN=0;
datetime g_tzExFrom[BMX_MAX_TZEX];   // ora server
datetime g_tzExTo[BMX_MAX_TZEX];     // ora server (esclusa)
int      g_tzExOffMin[BMX_MAX_TZEX];

void BmxTzConfigure(int profile,int baseMin,int dstMin)
  {
   g_tzProfile=profile; g_tzBaseMin=baseMin; g_tzDstMin=dstMin; g_tzExN=0;
  }
int BmxServerRuleOffsetSec(datetime u)
  {
   int off=g_tzBaseMin;
   if(g_tzProfile==BMX_SRV_NY_CLOSE && BmxUsDstUtc(u)) off+=g_tzDstMin;
   if(g_tzProfile==BMX_SRV_EU && BmxEuDstUtc(u))       off+=g_tzDstMin;
   return off*60;
  }
int BmxServerOffsetSec(datetime u)
  {
   for(int i=0;i<g_tzExN;i++)
     {
      datetime s=u+g_tzExOffMin[i]*60;
      if(s>=g_tzExFrom[i] && s<g_tzExTo[i]) return g_tzExOffMin[i]*60;
     }
   return BmxServerRuleOffsetSec(u);
  }
datetime BmxUtcToServer(datetime u) { return u+BmxServerOffsetSec(u); }
datetime BmxServerToUtc(datetime s)
  {
   for(int i=0;i<g_tzExN;i++)
      if(s>=g_tzExFrom[i] && s<g_tzExTo[i]) return s-g_tzExOffMin[i]*60;
   int o1=g_tzBaseMin*60;
   int o2=(g_tzBaseMin+g_tzDstMin)*60;
   if(g_tzProfile!=BMX_SRV_FIXED && o2!=o1)
     {
      datetime u2=s-o2;
      if(BmxServerRuleOffsetSec(u2)==o2) return u2;   // ora legale (in sovrapposizione prevale la prima)
     }
   return s-o1;
  }

//------------------------------------------------------------------
// Europe/Rome: CET (UTC+1) / CEST (UTC+2), regole UE
//------------------------------------------------------------------
int      BmxRomeOffsetSec(datetime u) { return BmxEuDstUtc(u) ? 7200 : 3600; }
datetime BmxUtcToRome(datetime u)     { return u+BmxRomeOffsetSec(u); }
datetime BmxRomeToUtc(datetime r)
  {
   datetime u2=r-7200;
   if(BmxEuDstUtc(u2)) return u2;
   return r-3600;
  }
datetime BmxServerToRome(datetime s) { return BmxUtcToRome(BmxServerToUtc(s)); }
datetime BmxRomeToServer(datetime r) { return BmxUtcToServer(BmxRomeToUtc(r)); }

//------------------------------------------------------------------
// Utilita' stringhe
//------------------------------------------------------------------
bool BmxIsSpace(ushort c) { return (c==' ' || c=='\t' || c=='\r' || c=='\n'); }
string BmxTrim(string s)
  {
   int n=StringLen(s);
   int a=0,b=n-1;
   while(a<n && BmxIsSpace(StringGetCharacter(s,a))) a++;
   while(b>=a && BmxIsSpace(StringGetCharacter(s,b))) b--;
   if(b<a) return "";
   return StringSubstr(s,a,b-a+1);
  }
bool BmxIsDigits(string s)
  {
   int n=StringLen(s);
   if(n==0) return false;
   for(int i=0;i<n;i++)
     {
      ushort c=StringGetCharacter(s,i);
      if(c<'0' || c>'9') return false;
     }
   return true;
  }
// token successivo separato da 'sep' (restituisce false a fine stringa)
bool BmxNextToken(string s,int &pos,ushort sep,string &tok)
  {
   int n=StringLen(s);
   if(pos>n) return false;
   int i=pos;
   while(i<n && StringGetCharacter(s,i)!=sep) i++;
   if(i>pos) tok=StringSubstr(s,pos,i-pos);
   else      tok="";
   pos=i+1;
   return true;
  }
// "HH:MM" -> minuti (0..1440), -1 se non valido
int BmxParseHHMM(string s)
  {
   s=BmxTrim(s);
   int p=StringFind(s,":");
   if(p<1) return -1;
   string hs=StringSubstr(s,0,p);
   string ms=StringSubstr(s,p+1);
   if(!BmxIsDigits(hs) || !BmxIsDigits(ms) || StringLen(ms)!=2) return -1;
   int h=(int)StringToInteger(hs);
   int m=(int)StringToInteger(ms);
   if(h<0 || h>24 || m<0 || m>59 || (h==24 && m!=0)) return -1;
   return h*60+m;
  }
// "AAAA.MM.GG"
bool BmxParseDate(string s,int &y,int &m,int &d)
  {
   s=BmxTrim(s);
   if(StringLen(s)!=10) return false;
   if(StringGetCharacter(s,4)!='.' || StringGetCharacter(s,7)!='.') return false;
   string ys=StringSubstr(s,0,4), ms=StringSubstr(s,5,2), ds=StringSubstr(s,8,2);
   if(!BmxIsDigits(ys) || !BmxIsDigits(ms) || !BmxIsDigits(ds)) return false;
   y=(int)StringToInteger(ys); m=(int)StringToInteger(ms); d=(int)StringToInteger(ds);
   if(y<1990 || y>2100 || m<1 || m>12 || d<1 || d>31) return false;
   return true;
  }
// "AAAA.MM.GG HH:MM"
bool BmxParseDateTime(string s,datetime &t)
  {
   s=BmxTrim(s);
   int sp=StringFind(s," ");
   if(sp<0) return false;
   int y=0,m=0,d=0;
   if(!BmxParseDate(StringSubstr(s,0,sp),y,m,d)) return false;
   int hm=BmxParseHHMM(StringSubstr(s,sp+1));
   if(hm<0) return false;
   t=BmxMakeTime(y,m,d,0,0,0)+hm*60;
   return true;
  }
// "+HH:MM", "-HH:MM", "+H"
bool BmxParseOffset(string s,int &minutes)
  {
   s=BmxTrim(s);
   if(StringLen(s)==0) return false;
   int sign=1;
   ushort c=StringGetCharacter(s,0);
   if(c=='+')      s=StringSubstr(s,1);
   else if(c=='-') { sign=-1; s=StringSubstr(s,1); }
   if(StringFind(s,":")>=0)
     {
      int hm=BmxParseHHMM(s);
      if(hm<0) return false;
      minutes=sign*hm;
      return true;
     }
   if(!BmxIsDigits(s)) return false;
   minutes=sign*(int)StringToInteger(s)*60;
   return true;
  }
bool BmxSymbolMatch(string pat,string sym)
  {
   pat=BmxTrim(pat);
   StringToUpper(pat);
   StringToUpper(sym);
   if(pat=="" || pat=="*") return true;
   int lp=StringLen(pat);
   if(StringGetCharacter(pat,lp-1)=='*')
      return (StringFind(sym,StringSubstr(pat,0,lp-1))==0);
   if(sym==pat) return true;
   return (StringFind(sym,pat)==0);   // tollera i suffissi del broker (XAUUSD.r, XAUUSDm, ...)
  }

//------------------------------------------------------------------
// Eccezioni storiche dell'offset server
// formato: "AAAA.MM.GG HH:MM-AAAA.MM.GG HH:MM=+HH:MM;..." (ora server)
//------------------------------------------------------------------
bool BmxParseTzExceptions(string spec,string &err)
  {
   g_tzExN=0;
   int pos=0;
   string tok="";
   while(BmxNextToken(spec,pos,';',tok))
     {
      tok=BmxTrim(tok);
      if(tok=="") continue;
      int eq=StringFind(tok,"=");
      if(eq<0) { err="eccezione fuso senza '=': "+tok; return false; }
      string rng=BmxTrim(StringSubstr(tok,0,eq));
      string off=BmxTrim(StringSubstr(tok,eq+1));
      int dash=StringFind(rng,"-");
      if(dash<0) { err="eccezione fuso senza intervallo: "+tok; return false; }
      datetime a=0,b=0;
      if(!BmxParseDateTime(StringSubstr(rng,0,dash),a) || !BmxParseDateTime(StringSubstr(rng,dash+1),b) || b<=a)
        { err="intervallo non valido: "+tok; return false; }
      int om=0;
      if(!BmxParseOffset(off,om)) { err="offset non valido: "+tok; return false; }
      if(g_tzExN>=BMX_MAX_TZEX) { err="troppe eccezioni di fuso"; return false; }
      g_tzExFrom[g_tzExN]=a; g_tzExTo[g_tzExN]=b; g_tzExOffMin[g_tzExN]=om; g_tzExN++;
     }
   return true;
  }

//------------------------------------------------------------------
// Fasce orarie (minuti del giorno di Roma)
//------------------------------------------------------------------
struct BmxWindows
  {
   int               n;
   int               st[BMX_MAX_WIN];
   int               en[BMX_MAX_WIN];
   void              Clear() { n=0; for(int i=0;i<BMX_MAX_WIN;i++) { st[i]=0; en[i]=0; } }
  };
bool BmxParseWindows(string spec,BmxWindows &w,string &err)
  {
   w.Clear();
   int pos=0;
   string tok="";
   while(BmxNextToken(spec,pos,',',tok))
     {
      tok=BmxTrim(tok);
      if(tok=="") continue;
      int dash=StringFind(tok,"-");
      if(dash<0) { err="fascia senza '-': "+tok; return false; }
      int a=BmxParseHHMM(StringSubstr(tok,0,dash));
      int b=BmxParseHHMM(StringSubstr(tok,dash+1));
      if(a<0 || b<0 || a==b || a>=1440) { err="fascia non valida: "+tok; return false; }
      if(w.n>=BMX_MAX_WIN) { err="troppe fasce"; return false; }
      w.st[w.n]=a; w.en[w.n]=b; w.n++;
     }
   return true;
  }
bool BmxInWindows(BmxWindows &w,int mod)
  {
   for(int i=0;i<w.n;i++)
     {
      int a=w.st[i],b=w.en[i];
      if(a<b) { if(mod>=a && mod<b) return true; }
      else    { if(mod>=a || mod<b) return true; }   // attraversa la mezzanotte
     }
   return false;
  }
// la fascia limitata prevale in caso di sovrapposizione
int BmxClassifyRomeMinute(BmxWindows &freeW,BmxWindows &limW,int mod)
  {
   if(BmxInWindows(limW,mod))  return BMX_SESS_LIMITED;
   if(BmxInWindows(freeW,mod)) return BMX_SESS_FREE;
   return BMX_SESS_NONE;
  }

//------------------------------------------------------------------
// Sessioni di trading (modello settimanale + eccezioni per data)
//------------------------------------------------------------------
struct BmxWeekSessions
  {
   int               n[7];
   int               from[BMX_WS_SIZE];   // secondi dalla mezzanotte server
   int               to[BMX_WS_SIZE];
   void              Clear() { for(int d=0;d<7;d++) n[d]=0; for(int i=0;i<BMX_WS_SIZE;i++) { from[i]=0; to[i]=0; } }
   bool              Add(int dow,int f,int t)
     {
      if(dow<0 || dow>6 || n[dow]>=BMX_MAX_SESS) return false;
      from[dow*BMX_MAX_SESS+n[dow]]=f;
      to[dow*BMX_MAX_SESS+n[dow]]=t;
      n[dow]++;
      return true;
     }
   int               Total() { int t=0; for(int d=0;d<7;d++) t+=n[d]; return t; }
  };
struct BmxIntervals
  {
   int               n;
   datetime          a[BMX_MAX_IV];
   datetime          b[BMX_MAX_IV];
   void              Clear() { n=0; }
   void              Add(datetime x,datetime y) { if(n<BMX_MAX_IV && y>x) { a[n]=x; b[n]=y; n++; } }
  };

int      g_dxN=0;
int      g_dxYmd[BMX_MAX_DAYEX];
string   g_dxPat[BMX_MAX_DAYEX];
int      g_dxKind[BMX_MAX_DAYEX];
datetime g_dxA[BMX_MAX_DAYEX];     // ora server assoluta
datetime g_dxB[BMX_MAX_DAYEX];

// "AAAA.MM.GG,SIMBOLO,AZIONE[,ARG][,ROME]" separati da ';'
// AZIONE: CLOSED | CLOSE,HH:MM | OPEN,HH:MM | SESSION,HH:MM-HH:MM
// Orari in ora server; con ROME/ROMA l'orario e' in ora di Roma.
bool BmxParseDayExceptions(string spec,string &err)
  {
   g_dxN=0;
   int pos=0;
   string ent="";
   while(BmxNextToken(spec,pos,';',ent))
     {
      ent=BmxTrim(ent);
      if(ent=="") continue;
      string f[6];
      int nf=0,p2=0;
      string t="";
      while(nf<6 && BmxNextToken(ent,p2,',',t)) { f[nf]=BmxTrim(t); nf++; }
      if(nf<3) { err="eccezione sessione incompleta: "+ent; return false; }
      int y=0,m=0,d=0;
      if(!BmxParseDate(f[0],y,m,d)) { err="data non valida: "+ent; return false; }
      string act=f[2];
      StringToUpper(act);
      bool rome=false;
      for(int k=3;k<nf;k++) { string u=f[k]; StringToUpper(u); if(u=="ROME" || u=="ROMA") rome=true; }
      datetime day=BmxMakeTime(y,m,d,0,0,0);
      int kind=0;
      datetime A=0,B=0;
      if(act=="CLOSED") kind=BMX_DX_CLOSED;
      else if(act=="CLOSE" || act=="OPEN")
        {
         if(nf<4) { err="orario mancante: "+ent; return false; }
         int mm=BmxParseHHMM(f[3]);
         if(mm<0) { err="orario non valido: "+ent; return false; }
         kind=(act=="CLOSE") ? BMX_DX_CLOSE : BMX_DX_OPEN;
         A=day+mm*60;
         if(rome) A=BmxRomeToServer(A);
        }
      else if(act=="SESSION")
        {
         if(nf<4) { err="sessione mancante: "+ent; return false; }
         int dash=StringFind(f[3],"-");
         if(dash<0) { err="sessione non valida: "+ent; return false; }
         int a=BmxParseHHMM(StringSubstr(f[3],0,dash));
         int b=BmxParseHHMM(StringSubstr(f[3],dash+1));
         if(a<0 || b<0 || a==b) { err="sessione non valida: "+ent; return false; }
         kind=BMX_DX_SESSION;
         A=day+a*60; B=day+b*60;
         if(b<a) B+=86400;                     // oltre la mezzanotte
         if(rome) { A=BmxRomeToServer(A); B=BmxRomeToServer(B); }
        }
      else { err="azione sconosciuta: "+ent; return false; }
      if(g_dxN>=BMX_MAX_DAYEX) { err="troppe eccezioni di sessione"; return false; }
      string pat=f[1];
      StringToUpper(pat);
      if(pat=="") pat="*";
      g_dxYmd[g_dxN]=y*10000+m*100+d; g_dxPat[g_dxN]=pat; g_dxKind[g_dxN]=kind;
      g_dxA[g_dxN]=A; g_dxB[g_dxN]=B; g_dxN++;
     }
   return true;
  }

// intervalli negoziabili effettivi (ora server) della data server 'day'
void BmxDayIntervals(BmxWeekSessions &ws,string sym,datetime day,BmxIntervals &out)
  {
   out.Clear();
   int ymd=BmxYmd(day);
   bool closed=false,hasSess=false;
   for(int i=0;i<g_dxN;i++)
     {
      if(g_dxYmd[i]!=ymd || !BmxSymbolMatch(g_dxPat[i],sym)) continue;
      if(g_dxKind[i]==BMX_DX_CLOSED)  closed=true;
      if(g_dxKind[i]==BMX_DX_SESSION) hasSess=true;
     }
   if(closed) return;
   if(hasSess)
     {
      for(int i=0;i<g_dxN;i++)
         if(g_dxYmd[i]==ymd && g_dxKind[i]==BMX_DX_SESSION && BmxSymbolMatch(g_dxPat[i],sym))
            out.Add(g_dxA[i],g_dxB[i]);
     }
   else
     {
      int dow=BmxDow(day);
      for(int k=0;k<ws.n[dow];k++)
        {
         int f=ws.from[dow*BMX_MAX_SESS+k];
         int t=ws.to[dow*BMX_MAX_SESS+k];
         datetime A=day+f,B=day+t;
         if(t<=f) B+=86400;                    // sessione oltre la mezzanotte
         out.Add(A,B);
        }
     }
   for(int i=0;i<g_dxN;i++)
     {
      if(g_dxYmd[i]!=ymd || !BmxSymbolMatch(g_dxPat[i],sym)) continue;
      datetime T=g_dxA[i];
      for(int j=0;j<out.n;j++)
        {
         if(g_dxKind[i]==BMX_DX_CLOSE)
           {
            if(out.a[j]>=T) out.b[j]=out.a[j];
            else if(out.b[j]>T) out.b[j]=T;
           }
         if(g_dxKind[i]==BMX_DX_OPEN)
           {
            if(out.b[j]<=T) out.b[j]=out.a[j];
            else if(out.a[j]<T) out.a[j]=T;
           }
        }
     }
   int k2=0;
   for(int j=0;j<out.n;j++)
      if(out.b[j]>out.a[j]) { out.a[k2]=out.a[j]; out.b[k2]=out.b[j]; k2++; }
   out.n=k2;
  }
bool BmxSessionOpenAt(BmxWeekSessions &ws,string sym,datetime srv)
  {
   datetime day=BmxDayStart(srv);
   BmxIntervals iv;
   for(int k=0;k<2;k++)
     {
      BmxDayIntervals(ws,sym,day-k*86400,iv);
      for(int j=0;j<iv.n;j++)
         if(srv>=iv.a[j] && srv<iv.b[j]) return true;
     }
   return false;
  }

//------------------------------------------------------------------
// Liquidazione del venerdi
//------------------------------------------------------------------
struct BmxWeekendInfo
  {
   bool              valid;
   bool              continuous;   // negoziato anche nel weekend
   datetime          friday;       // data del venerdi (calendario di Roma)
   datetime          cutoffUtc;
   datetime          reopenUtc;
   datetime          lastCloseSrv; // 0 = nessuna sessione nella settimana
   int               source;       // 1 = orario di Roma del venerdi, 2 = ultima chiusura - minuti
   void              Clear() { valid=false; continuous=false; friday=0; cutoffUtc=0; reopenUtc=0; lastCloseSrv=0; source=0; }
  };
// venerdi della settimana di trading corrente (sabato/domenica -> venerdi appena passato)
datetime BmxFridayOf(datetime romeLocal)
  {
   datetime day=BmxDayStart(romeLocal);
   int dow=BmxDow(day);
   int delta=0;
   if(dow==6)      delta=-1;
   else if(dow==0) delta=-2;
   else            delta=5-dow;
   return day+delta*86400;
  }
void BmxComputeWeekend(BmxWeekSessions &ws,string sym,datetime friday,int romeCutMin,int minutesBefore,BmxWeekendInfo &wi)
  {
   wi.Clear();
   wi.friday=friday;
   datetime cutA=BmxRomeToUtc(friday+romeCutMin*60);
   BmxIntervals iv;
   BmxDayIntervals(ws,sym,friday+86400,iv);          // sabato
   if(iv.n>0)
     {
      wi.continuous=true;
      wi.cutoffUtc=cutA;
      wi.source=1;
      wi.reopenUtc=BmxRomeToUtc(friday+3*86400);     // lunedi 00:00 di Roma
      wi.valid=true;
      return;
     }
   datetime last=0;
   for(int k=4;k>=0;k--)
     {
      BmxDayIntervals(ws,sym,friday-k*86400,iv);
      for(int j=0;j<iv.n;j++) if(iv.b[j]>last) last=iv.b[j];
     }
   wi.lastCloseSrv=last;
   wi.cutoffUtc=cutA;
   wi.source=1;
   if(last>0)
     {
      datetime cutB=BmxServerToUtc(last)-minutesBefore*60;
      if(cutB<cutA) { wi.cutoffUtc=cutB; wi.source=2; }
     }
   datetime ref=(last>0) ? last : friday+86400;
   datetime reopen=0;
   for(int k=1;k<=10 && reopen==0;k++)
     {
      BmxDayIntervals(ws,sym,friday+k*86400,iv);
      for(int j=0;j<iv.n;j++)
         if(iv.a[j]>=ref && (reopen==0 || iv.a[j]<reopen)) reopen=iv.a[j];
     }
   wi.reopenUtc=(reopen>0) ? BmxServerToUtc(reopen) : wi.cutoffUtc+3*86400;
   if(wi.reopenUtc<=wi.cutoffUtc) wi.reopenUtc=wi.cutoffUtc+60;
   wi.valid=true;
  }
bool BmxInWeekendWindow(BmxWeekendInfo &wi,datetime nowUtc)
  {
   return (wi.valid && nowUtc>=wi.cutoffUtc && nowUtc<wi.reopenUtc);
  }

//------------------------------------------------------------------
// Medie: SMA, SMMA e spostamento in avanti (una sola volta)
//------------------------------------------------------------------
struct BmxSma
  {
   int               period;
   int               count;
   int               pos;
   double            buf[BMX_MAX_PERIOD];
   void              Init(int p) { period=p; count=0; pos=0; for(int i=0;i<BMX_MAX_PERIOD;i++) buf[i]=0.0; }
   bool              Ready() { return (count>=period); }
   double            Update(double v)
     {
      buf[pos]=v;
      pos=(pos+1)%period;
      if(count<period) count++;
      if(count<period) return 0.0;
      double s=0.0;
      for(int i=0;i<period;i++) s+=buf[(pos+i)%period];   // dalla piu' vecchia alla piu' recente
      return s/period;
     }
  };
struct BmxSmma
  {
   int               period;
   int               count;
   double            sum;
   double            value;
   void              Init(int p) { period=p; count=0; sum=0.0; value=0.0; }
   bool              Ready() { return (count>=period); }
   double            Update(double v)
     {
      if(count<period)
        {
         sum+=v; count++;
         if(count==period) value=sum/period;   // primo valore = SMA
         return value;
        }
      value=(value*(period-1)+v)/period;
      return value;
     }
  };
// buffer: il valore visibile sulla barra c e' il valore grezzo della barra c-shift
struct BmxShift
  {
   int               shift;
   int               count;
   int               pos;
   double            buf[BMX_MAX_PERIOD+1];
   bool              ok[BMX_MAX_PERIOD+1];
   void              Init(int s) { shift=s; count=0; pos=0; for(int i=0;i<=BMX_MAX_PERIOD;i++) { buf[i]=0.0; ok[i]=false; } }
   bool              Push(double raw,bool rawOk,double &vis)
     {
      int L=shift+1;
      buf[pos]=raw; ok[pos]=rawOk;
      int idx=(pos+1)%L;                     // scritto 'shift' barre fa
      pos=(pos+1)%L;
      count++;
      if(count<=shift) { vis=0.0; return false; }
      vis=buf[idx];
      return ok[idx];
     }
  };
struct BmxLines
  {
   BmxSma            bar;
   BmxSmma           jaw;
   BmxSmma           teeth;
   BmxSmma           lips;
   BmxShift          jawS;
   BmxShift          teethS;
   BmxShift          lipsS;
   void              Init(int bp,int jp,int js,int tp,int ts,int lp,int ls)
     {
      bar.Init(bp); jaw.Init(jp); teeth.Init(tp); lips.Init(lp);
      jawS.Init(js); teethS.Init(ts); lipsS.Init(ls);
     }
   // hl2 della barra corrente (cronologica) -> valori visibili su questa barra
   bool              Update(double hl2,double &B,double &J,double &T,double &L)
     {
      double b=bar.Update(hl2);
      double j=jaw.Update(hl2);
      double t=teeth.Update(hl2);
      double l=lips.Update(hl2);
      bool vj=jawS.Push(j,jaw.Ready(),J);
      bool vt=teethS.Push(t,teeth.Ready(),T);
      bool vl=lipsS.Push(l,lips.Ready(),L);
      B=NormalizeDouble(b,8);
      J=NormalizeDouble(J,8);
      T=NormalizeDouble(T,8);
      L=NormalizeDouble(L,8);
      return (bar.Ready() && vj && vt && vl);
     }
  };

//------------------------------------------------------------------
// Regola d'ingresso: corpo che attraversa (disuguaglianze strette)
//------------------------------------------------------------------
bool BmxCrossUp(double o,double c,double x)   { return (o<x && c>x); }
bool BmxCrossDown(double o,double c,double x) { return (o>x && c<x); }
string BmxLinesToStr(int mask)
  {
   string s="";
   if((mask&BMX_LINE_JAW)!=0)   { s+="Jaw"; }
   if((mask&BMX_LINE_TEETH)!=0) { if(s!="") s+="+"; s+="Teeth"; }
   if((mask&BMX_LINE_LIPS)!=0)  { if(s!="") s+="+"; s+="Lips"; }
   if(s=="") s="-";
   return s;
  }

struct BmxConf
  {
   bool              active;
   bool              consumed;
   datetime          barTime;    // apertura della candela che ha registrato la conferma
   long              seq;        // indice di barra (ricalcolato a ogni elaborazione)
   int               lineMask;
   void              Clear() { active=false; consumed=false; barTime=0; seq=0; lineMask=0; }
  };
struct BmxBarResult
  {
   int               signal;        // +1 BUY, -1 SELL, 0 nessuno
   int               buyMask;       // linee attraversate verso l'alto su questa candela
   int               sellMask;      // linee attraversate verso il basso
   bool              barUp;         // corpo attraverso il baricentro verso l'alto
   bool              barDown;
   datetime          firstBTime;    // apertura della prima barra, solo per Baricentro -> Alligator
   int               expiredDir;    // baricentro attraversato senza conferma valida
   int               expiredWhy;    // 1 nessuna, 2 consumata, 3 troppo vecchia
   datetime          confTime;
   int               confMask;
   long              barsFromConf;
   void              Clear() { signal=0; buyMask=0; sellMask=0; barUp=false; barDown=false; firstBTime=0; expiredDir=0; expiredWhy=0; confTime=0; confMask=0; barsFromConf=0; }
  };
struct BmxEngine
  {
   BmxConf           buy;
   BmxConf           sell;
   // Una sola attesa, separata dai segnali completi che possono passare all'invio.
   int               waitDir;
   datetime          waitTime;
   long              waitSeq;
   void              ClearWait() { waitDir=0; waitTime=0; waitSeq=0; }
   int               maxBars;
   bool              consumeOnFill;
   long              ids[BMX_MAX_IDS];   // posizioni il cui primo fill e' gia' stato contabilizzato
   int               idsN;
   void              Init(int mb,bool consume) { maxBars=mb; consumeOnFill=consume; Reset(); }
   void              Reset() { buy.Clear(); sell.Clear(); ClearWait(); idsN=0; for(int i=0;i<BMX_MAX_IDS;i++) ids[i]=0; }
   bool              HasId(long id) { for(int i=0;i<idsN;i++) if(ids[i]==id) return true; return false; }
   void              AddId(long id)
     {
      if(HasId(id)) return;
      if(idsN>=BMX_MAX_IDS) { for(int i=1;i<BMX_MAX_IDS;i++) ids[i-1]=ids[i]; idsN=BMX_MAX_IDS-1; }
      ids[idsN]=id; idsN++;
     }
   // 0 valida, 1 assente, 2 consumata, 3 troppo vecchia
   int               Status(BmxConf &c,long seq)
     {
      if(!c.active) return 1;
      if(c.consumed) return 2;
      if(maxBars>=0 && seq-c.seq>maxBars) return 3;
      return 0;
     }
   void              ProcessBar(datetime t,long seq,double o,double cl,double B,double J,double T,double L,BmxBarResult &r,bool allowBFirst=true)
     {
      r.Clear();
      // A. conferma Alligator (registrata per prima)
      int up=0,dn=0;
      if(BmxCrossUp(o,cl,J))   up|=BMX_LINE_JAW;
      if(BmxCrossUp(o,cl,T))   up|=BMX_LINE_TEETH;
      if(BmxCrossUp(o,cl,L))   up|=BMX_LINE_LIPS;
      if(BmxCrossDown(o,cl,J)) dn|=BMX_LINE_JAW;
      if(BmxCrossDown(o,cl,T)) dn|=BMX_LINE_TEETH;
      if(BmxCrossDown(o,cl,L)) dn|=BMX_LINE_LIPS;
      if(up!=0) { buy.active=true;  buy.consumed=false;  buy.barTime=t;  buy.seq=seq;  buy.lineMask=up; }
      if(dn!=0) { sell.active=true; sell.consumed=false; sell.barTime=t; sell.seq=seq; sell.lineMask=dn; }
      r.buyMask=up; r.sellMask=dn;
      // B. baricentro sulla stessa candela
      r.barUp=BmxCrossUp(o,cl,B);
      r.barDown=BmxCrossDown(o,cl,B);
      if(r.barUp)
        {
         int st=Status(buy,seq);
         if(st==0) { r.signal=1; r.confTime=buy.barTime; r.confMask=buy.lineMask; r.barsFromConf=seq-buy.seq; }
         else      { r.expiredDir=1; r.expiredWhy=st; }
        }
      if(r.barDown)
        {
         int st=Status(sell,seq);
         if(st==0) { r.signal=-1; r.confTime=sell.barTime; r.confMask=sell.lineMask; r.barsFromConf=seq-sell.seq; }
         else      { r.expiredDir=-1; r.expiredWhy=st; }
        }

      // C. Se manca la conferma, il nuovo incrocio del Baricentro sostituisce
      // l'attesa precedente. Il percorso A/B ha priorita', anche sulla stessa M15.
      if(!allowBFirst || maxBars==0) { ClearWait(); return; }
      if(r.barUp || r.barDown)
        {
         ClearWait();
         if(r.expiredDir!=0) { waitDir=r.expiredDir; waitTime=t; waitSeq=seq; }
         return;
        }
      if(waitDir==0) return;
      if(maxBars>=0 && seq-waitSeq>maxBars) { ClearWait(); return; }
      if(t<=waitTime || seq<=waitSeq) return;
      // Serve un attraversamento Alligator nuovo, nel verso del Baricentro.
      int mask=(waitDir>0 ? up : dn);
      if(mask==0) return;
      r.signal=waitDir;
      r.firstBTime=waitTime;
      r.confTime=t;
      r.confMask=mask;
      ClearWait();  // una sola valutazione, anche se il controllo di rischio nega l'ingresso
     }
   // primo riempimento di una posizione: consuma solo la conferma del verso usato
   bool              OnFill(long posId,int dir)
     {
      if(posId>0 && HasId(posId)) return false;
      if(posId>0) AddId(posId);
      if(waitDir==dir) ClearWait();
      if(!consumeOnFill) return false;
      if(dir>0 && buy.active && !buy.consumed)   { buy.consumed=true;  return true; }
      if(dir<0 && sell.active && !sell.consumed) { sell.consumed=true; return true; }
      return false;
     }
  };

string BmxConfToStr(BmxConf &c)
  {
   string s=(c.active ? "1" : "0");
   s+=",";
   s+=(c.consumed ? "1" : "0");
   s+=",";
   s+=IntegerToString((long)c.barTime);
   s+=",";
   s+=IntegerToString(c.lineMask);
   return s;
  }
bool BmxConfFromStr(string s,BmxConf &c)
  {
   c.Clear();
   string f[4];
   int n=0,pos=0;
   string t="";
   while(n<4 && BmxNextToken(s,pos,',',t)) { f[n]=BmxTrim(t); n++; }
   if(n<4) return false;
   c.active=(f[0]=="1");
   c.consumed=(f[1]=="1");
   c.barTime=(datetime)StringToInteger(f[2]);
   c.lineMask=(int)StringToInteger(f[3]);
   if(c.barTime<=0) c.active=false;
   return true;
  }
// "<buy>;<sell>;<id>/<id>/...[;<verso>;<barra B>]" (coda opzionale dalla v3.01)
string BmxEngineToStr(BmxEngine &e)
  {
   string s=BmxConfToStr(e.buy);
   s+=";";
   s+=BmxConfToStr(e.sell);
   s+=";";
   for(int i=0;i<e.idsN;i++) { if(i>0) s+="/"; s+=IntegerToString(e.ids[i]); }
   if(e.waitDir!=0)
      s+=";"+IntegerToString(e.waitDir)+";"+IntegerToString((long)e.waitTime);
   return s;
  }
bool BmxEngineFromStr(string s,BmxEngine &e)
  {
   int mb=e.maxBars;
   bool co=e.consumeOnFill;
   e.Init(mb,co);
   string f[5];
   int n=0,pos=0;
   string t="";
   while(n<5 && BmxNextToken(s,pos,';',t)) { f[n]=t; n++; }
   if(n<2) return false;
   if(!BmxConfFromStr(f[0],e.buy) || !BmxConfFromStr(f[1],e.sell)) { e.Reset(); return false; }
   if(n==5 && mb!=0 && (f[3]=="1" || f[3]=="-1") && BmxIsDigits(f[4]))
     {
      datetime bt=(datetime)StringToInteger(f[4]);
      if(bt>0) { e.waitDir=(int)StringToInteger(f[3]); e.waitTime=bt; }
     }
   if(n>=3)
     {
      int p2=0;
      string id="";
      while(BmxNextToken(f[2],p2,'/',id)) { id=BmxTrim(id); if(BmxIsDigits(id)) e.AddId(StringToInteger(id)); }
     }
   return true;
  }

//------------------------------------------------------------------
// Registro posizioni chiuse e contatori (deal attribuiti per posizione)
//------------------------------------------------------------------
long     g_recPos[BMX_MAX_REC];
datetime g_recOpen[BMX_MAX_REC];      // primo deal d'ingresso (ora server)
datetime g_recClose[BMX_MAX_REC];     // ultimo deal d'uscita (ora server)
int      g_recKind[BMX_MAX_REC];      // causa dell'ultima uscita
double   g_recIn[BMX_MAX_REC];
double   g_recOut[BMX_MAX_REC];
bool     g_recOpenNow[BMX_MAX_REC];
int      g_recN=0;

void BmxRecClear() { g_recN=0; }
int  BmxRecFind(long pos) { for(int i=0;i<g_recN;i++) if(g_recPos[i]==pos) return i; return -1; }
int  BmxRecGet(long pos)
  {
   int i=BmxRecFind(pos);
   if(i>=0) return i;
   if(g_recN>=BMX_MAX_REC) return -1;
   i=g_recN; g_recN++;
   g_recPos[i]=pos; g_recOpen[i]=0; g_recClose[i]=0; g_recKind[i]=BMX_CK_OPEN;
   g_recIn[i]=0.0; g_recOut[i]=0.0; g_recOpenNow[i]=false;
   return i;
  }
void BmxRecDealIn(long pos,datetime t,double vol)
  {
   int i=BmxRecGet(pos);
   if(i<0) return;
   if(g_recOpen[i]==0 || t<g_recOpen[i]) g_recOpen[i]=t;
   g_recIn[i]+=vol;
  }
void BmxRecDealOut(long pos,datetime t,double vol,int kind)
  {
   int i=BmxRecFind(pos);
   if(i<0) return;
   g_recOut[i]+=vol;
   if(t>=g_recClose[i]) { g_recClose[i]=t; g_recKind[i]=kind; }
  }
void BmxRecMarkOpen(long pos) { int i=BmxRecFind(pos); if(i>=0) g_recOpenNow[i]=true; }
bool BmxRecIsClosed(int i)
  {
   return (!g_recOpenNow[i] && g_recOut[i]>0.0 && g_recOut[i]>=g_recIn[i]-1e-8 && g_recClose[i]>0);
  }

int BmxStreakAfter(int streak,int kind)
  {
   if(kind==BMX_CK_SL) return streak+1;
   if(kind==BMX_CK_TP || kind==BMX_CK_REVERSAL) return 0;
   return streak;                          // weekend, manuale, altro: serie invariata
  }
double BmxLotForStreak(int streak,double base,double boosted,int threshold)
  {
   return (streak>=threshold) ? boosted : base;
  }

struct BmxCounters
  {
   int               dailySL;       // SL di oggi per data di chiusura a Roma
   int               streak;        // serie di SL per la size
   int               limitedOpens;  // aperture fuori fascia di oggi
   int               freeOpens;
   int               opensToday;
   int               closedCount;
   int               lastKind;
   datetime          lastClose;
   void              Clear() { dailySL=0; streak=0; limitedOpens=0; freeOpens=0; opensToday=0; closedCount=0; lastKind=BMX_CK_OPEN; lastClose=0; }
  };
void BmxComputeCounters(datetime nowSrv,BmxWindows &freeW,BmxWindows &limW,BmxCounters &c)
  {
   c.Clear();
   int today=BmxYmd(BmxServerToRome(nowSrv));
   int idx[BMX_MAX_REC];
   int m=0;
   for(int i=0;i<g_recN;i++)
     {
      if(g_recOpen[i]>0)
        {
         datetime ro=BmxServerToRome(g_recOpen[i]);
         if(BmxYmd(ro)==today)
           {
            c.opensToday++;
            int cls=BmxClassifyRomeMinute(freeW,limW,BmxMinuteOfDay(ro));
            if(cls==BMX_SESS_LIMITED) c.limitedOpens++;
            if(cls==BMX_SESS_FREE)    c.freeOpens++;
           }
        }
      if(BmxRecIsClosed(i))
        {
         int j=m;
         while(j>0 && (g_recClose[idx[j-1]]>g_recClose[i] ||
                       (g_recClose[idx[j-1]]==g_recClose[i] && g_recPos[idx[j-1]]>g_recPos[i])))
           { idx[j]=idx[j-1]; j--; }
         idx[j]=i; m++;
        }
     }
   int s=0;
   for(int k=0;k<m;k++)
     {
      int i=idx[k];
      s=BmxStreakAfter(s,g_recKind[i]);
      if(g_recKind[i]==BMX_CK_SL && BmxYmd(BmxServerToRome(g_recClose[i]))==today) c.dailySL++;
     }
   c.streak=s;
   c.closedCount=m;
   if(m>0) { c.lastKind=g_recKind[idx[m-1]]; c.lastClose=g_recClose[idx[m-1]]; }
  }

//------------------------------------------------------------------
// Prezzi, volumi, livelli
//------------------------------------------------------------------
int BmxStepDigits(double step)
  {
   int d=0;
   double s=step;
   while(d<8 && MathAbs(s-MathRound(s))>1e-9) { s*=10.0; d++; }
   return d;
  }
double BmxNormalizeVolume(double v,double vmin,double vmax,double step)
  {
   if(step<=0.0) step=(vmin>0.0) ? vmin : 0.01;
   double k=MathFloor(v/step+1e-7);
   double r=NormalizeDouble(k*step,BmxStepDigits(step));
   if(vmax>0.0 && r>vmax) r=NormalizeDouble(MathFloor(vmax/step+1e-7)*step,BmxStepDigits(step));
   if(r<vmin-1e-9 || r<=0.0) return 0.0;
   return r;
  }
double BmxRoundToTick(double p,double tick,int digits)
  {
   if(tick<=0.0) return NormalizeDouble(p,digits);
   return NormalizeDouble(MathRound(p/tick)*tick,digits);
  }
void BmxLevels(int dir,double fill,double slDist,double tpDist,double tick,int digits,double &sl,double &tp)
  {
   if(dir>0) { sl=BmxRoundToTick(fill-slDist,tick,digits); tp=BmxRoundToTick(fill+tpDist,tick,digits); }
   else      { sl=BmxRoundToTick(fill+slDist,tick,digits); tp=BmxRoundToTick(fill-tpDist,tick,digits); }
  }
// distanza minima (stop level) rispetto al prezzo di chiusura della posizione
bool BmxStopsOk(int dir,double bid,double ask,double sl,double tp,double minDist)
  {
   double eps=1e-9;
   if(dir>0)
     {
      if(sl>0.0 && bid-sl<minDist-eps) return false;
      if(tp>0.0 && tp-bid<minDist-eps) return false;
     }
   else
     {
      if(sl>0.0 && sl-ask<minDist-eps) return false;
      if(tp>0.0 && ask-tp<minDist-eps) return false;
     }
   return true;
  }
// livelli esistenti modificabili solo fuori dal freeze level
bool BmxFreezeOk(int dir,double bid,double ask,double sl,double tp,double freezeDist)
  {
   if(freezeDist<=0.0) return true;
   if(dir>0)
     {
      if(sl>0.0 && bid-sl<=freezeDist) return false;
      if(tp>0.0 && tp-bid<=freezeDist) return false;
     }
   else
     {
      if(sl>0.0 && sl-ask<=freezeDist) return false;
      if(tp>0.0 && ask-tp<=freezeDist) return false;
     }
   return true;
  }
bool BmxReversalBarsOk(datetime entrySignalClose,datetime revSignalClose,int minBars,int periodSec)
  {
   if(minBars<=0) return (revSignalClose>entrySignalClose);
   return ((long)(revSignalClose-entrySignalClose)>=(long)minBars*periodSec);
  }

//------------------------------------------------------------------
// Vincoli d'ingresso / inversione (verificati PRIMA di chiudere)
//------------------------------------------------------------------
struct BmxGateIn
  {
   int               dir;
   int               ourCount;
   int               ourDir;
   datetime          entrySignalClose;
   datetime          signalClose;
   int               periodSec;
   int               minBarsReversal;
   bool              allowReversal;
   bool              weekendFreeze;
   bool              signalBarInWeekend;
   int               romeMinute;
   int               limitedOpens;
   int               maxLimited;
   bool              nettingConflict;
   bool              ordersInFlight;
   bool              tradeModeOk;
   bool              volumeOk;
   bool              stopsOk;
   bool              marginOk;
   int               streak;
   double            lotBase;
   double            lotBoost;
   int               streakThreshold;
   bool              dailyLossBlocked;   // protezione perdita giornaliera attiva (blocco o riferimento mancante)
   void              Clear()
     {
      dailyLossBlocked=false;
      dir=0; ourCount=0; ourDir=0; entrySignalClose=0; signalClose=0; periodSec=900; minBarsReversal=1;
      allowReversal=true; weekendFreeze=false; signalBarInWeekend=false;
      romeMinute=0; limitedOpens=0; maxLimited=3; nettingConflict=false; ordersInFlight=false;
      tradeModeOk=true; volumeOk=true; stopsOk=true; marginOk=true; streak=0;
      lotBase=1.0; lotBoost=1.5; streakThreshold=3;
     }
  };
struct BmxGateOut
  {
   int               action;
   double            lot;
   int               sessionClass;
   bool              reversal;
   string            why;
  };
bool BmxIsReversal(BmxGateIn &gi) { return (gi.ourCount==1 && gi.ourDir!=0 && gi.ourDir!=gi.dir); }
// lotto della nuova gamba: dopo un'inversione la serie e' azzerata
double BmxPlannedLot(BmxGateIn &gi)
  {
   int s=BmxIsReversal(gi) ? 0 : gi.streak;
   return BmxLotForStreak(s,gi.lotBase,gi.lotBoost,gi.streakThreshold);
  }
int BmxEntryGate(BmxGateIn &gi,BmxWindows &freeW,BmxWindows &limW,BmxGateOut &out)
  {
   out.action=BMX_GATE_BLOCK; out.lot=0.0; out.why=""; out.reversal=false;
   out.sessionClass=BmxClassifyRomeMinute(freeW,limW,gi.romeMinute);
   // primo controllo: con la protezione giornaliera attiva nessun percorso apre o inverte (nessuna chiusura per inversione)
   if(gi.dailyLossBlocked) { out.why="protezione perdita giornaliera attiva: nessun nuovo ingresso ne' inversione"; return out.action; }
   if(gi.ourCount>1) { out.why="piu' posizioni del bot aperte: nessuna nuova apertura"; return out.action; }
   if(gi.ourCount==1 && gi.ourDir==gi.dir) { out.why="posizione nello stesso verso gia' aperta"; return out.action; }
   out.reversal=BmxIsReversal(gi);
   if(out.reversal)
     {
      if(!gi.allowReversal) { out.why="inversione disabilitata dagli input"; return out.action; }
      if(!BmxReversalBarsOk(gi.entrySignalClose,gi.signalClose,gi.minBarsReversal,gi.periodSec))
        { out.why="inversione troppo vicina alla candela d'ingresso"; return out.action; }
     }
   if(gi.weekendFreeze)      { out.why="blocco weekend attivo fino alla riapertura dello strumento"; return out.action; }
   if(gi.signalBarInWeekend) { out.why="candela del segnale chiusa nella finestra del weekend"; return out.action; }
   if(out.sessionClass==BMX_SESS_NONE) { out.why="orario di Roma fuori da tutte le fasce configurate"; return out.action; }
   if(out.sessionClass==BMX_SESS_LIMITED && gi.limitedOpens>=gi.maxLimited)
     { out.why="tetto fuori fascia raggiunto ("+IntegerToString(gi.limitedOpens)+" aperture oggi)"; return out.action; }
   if(gi.nettingConflict) { out.why="conflitto netting: esposizione esterna sullo stesso simbolo mantenuta"; return out.action; }
   if(gi.ordersInFlight)  { out.why="ordine del bot gia' in elaborazione"; return out.action; }
   if(!gi.tradeModeOk)    { out.why="modalita' di trading del simbolo non consente il verso"; return out.action; }
   if(!gi.volumeOk)       { out.why="volume non valido per il simbolo"; return out.action; }
   if(!gi.stopsOk)        { out.why="SL/TP piu' vicini dello stop level del broker"; return out.action; }
   if(!gi.marginOk)       { out.why="margine libero insufficiente"; return out.action; }
   out.lot=BmxPlannedLot(gi);
   out.action=out.reversal ? BMX_GATE_REVERSE : BMX_GATE_OPEN;
   return out.action;
  }
//------------------------------------------------------------------
// Limite di perdita giornaliera sull'equity del conto.
// Riferimento: BALANCE all'inizio del giorno di Roma (00:00-24:00 Europe/Rome).
// soglia = riferimento x (1 - pct/100) + flussi netti del giorno (depositi,
// prelievi, crediti: neutralizzati). Scatto: equity <= soglia.
//------------------------------------------------------------------
#define BMX_MAX_BD        4096
#define BMX_DDSRC_HISTORY 1
#define BMX_DDSRC_STATE   2

struct BmxDdState
  {
   int               ymd;            // giorno di Roma (AAAAMMGG) dello stato
   bool              refValid;       // riferimento disponibile
   double            refBalance;     // balance all'inizio del giorno di Roma
   int               refSource;      // 1 storico del conto, 2 stato persistente
   double            flow;           // depositi/prelievi/crediti netti del giorno
   bool              locked;         // limite scattato nel giorno ymd
   datetime          lockSrv;        // ora server dello scatto
   double            lockEquity;
   double            lockThreshold;
   bool              liqPending;     // liquidazione non ancora completata
   void              Clear()
     {
      ymd=0; refValid=false; refBalance=0.0; refSource=0; flow=0.0;
      locked=false; lockSrv=0; lockEquity=0.0; lockThreshold=0.0; liqPending=false;
     }
  };
// 00:00 di Roma del giorno ymd espresso in ora server
datetime BmxRomeDayStartSrv(int ymd) { return BmxRomeToServer(BmxMakeTime(ymd/10000,(ymd/100)%100,ymd%100,0,0,0)); }
double BmxDdThreshold(double refBalance,double pct,double flow)
  {
   return NormalizeDouble(NormalizeDouble(refBalance*(1.0-pct/100.0),2)+flow,2);
  }
bool BmxDdBreached(double equity,double threshold)
  {
   return (NormalizeDouble(equity,2)<=NormalizeDouble(threshold,2));
  }
// nuovo giorno di Roma: il blocco decade, una liquidazione incompleta resta da finire
bool BmxDdRoll(BmxDdState &st,int todayYmd)
  {
   if(st.ymd==todayYmd) return false;
   bool pend=st.liqPending;
   st.Clear();
   st.ymd=todayYmd;
   st.liqPending=pend;
   return true;
  }
void BmxDdSetRef(BmxDdState &st,double refBalance,double flow,int source)
  {
   st.refBalance=NormalizeDouble(refBalance,2);
   st.flow=NormalizeDouble(flow,2);
   st.refSource=source;
   st.refValid=(st.refBalance>0.0);
  }
// true se il limite scatta adesso (una sola volta al giorno; il blocco non si annulla se l'equity risale)
bool BmxDdEvaluate(BmxDdState &st,double pct,double equity,datetime nowSrv)
  {
   if(!st.refValid || st.locked) return false;
   double thr=BmxDdThreshold(st.refBalance,pct,st.flow);
   if(!BmxDdBreached(equity,thr)) return false;
   st.locked=true;
   st.lockSrv=nowSrv;
   st.lockEquity=NormalizeDouble(equity,2);
   st.lockThreshold=thr;
   st.liqPending=true;
   return true;
  }
// esposizione del bot (posizioni/ordini con il suo magic sul simbolo): true se la liquidazione si e' appena completata
bool BmxDdExposure(BmxDdState &st,bool ourExposure)
  {
   if(st.locked && ourExposure) st.liqPending=true;   // anche un ordine eseguito dopo lo scatto va chiuso
   if(st.liqPending && !ourExposure) { st.liqPending=false; return true; }
   return false;
  }
bool   BmxDdEntriesAllowed(BmxDdState &st) { return (st.refValid && !st.locked && !st.liqPending); }
double BmxDdLoss(BmxDdState &st,double equity) { return NormalizeDouble(st.refBalance+st.flow-equity,2); }
// la liquidazione riguarda solo le posizioni del bot: stesso simbolo e stesso magic
bool   BmxDdOwns(string posSym,long posMagic,string sym,long magic) { return (posSym==sym && posMagic==magic); }

// movimenti del conto (ora server): effetto sul balance e flussi da neutralizzare
int      g_bdN=0;
datetime g_bdTime[BMX_MAX_BD];
double   g_bdBal[BMX_MAX_BD];
double   g_bdFlow[BMX_MAX_BD];
void BmxBdClear() { g_bdN=0; }
bool BmxBdAdd(datetime t,double balanceEffect,double flowAmount)
  {
   if(g_bdN>=BMX_MAX_BD) return false;
   g_bdTime[g_bdN]=t; g_bdBal[g_bdN]=balanceEffect; g_bdFlow[g_bdN]=flowAmount; g_bdN++;
   return true;
  }
// balance a inizio giorno = balance attuale - effetto dei deal dalla mezzanotte di Roma
bool BmxDdFromHistory(double balanceNow,datetime dayStartSrv,double &ref,double &flow)
  {
   double after=0.0,fl=0.0;
   for(int i=0;i<g_bdN;i++)
      if(g_bdTime[i]>=dayStartSrv) { after+=g_bdBal[i]; fl+=g_bdFlow[i]; }
   ref=NormalizeDouble(balanceNow-after,2);
   flow=NormalizeDouble(fl,2);
   return (ref>0.0);
  }
string BmxDdToStr(BmxDdState &st)
  {
   string s=IntegerToString(st.ymd);
   s+=";"; s+=(st.refValid ? "1" : "0");
   s+=";"; s+=DoubleToString(st.refBalance,2);
   s+=";"; s+=IntegerToString(st.refSource);
   s+=";"; s+=DoubleToString(st.flow,2);
   s+=";"; s+=(st.locked ? "1" : "0");
   s+=";"; s+=IntegerToString((long)st.lockSrv);
   s+=";"; s+=DoubleToString(st.lockEquity,2);
   s+=";"; s+=DoubleToString(st.lockThreshold,2);
   s+=";"; s+=(st.liqPending ? "1" : "0");
   return s;
  }
bool BmxDdFromStr(string s,BmxDdState &st)
  {
   st.Clear();
   string f[10];
   int n=0,pos=0;
   string t="";
   while(n<10 && BmxNextToken(s,pos,';',t)) { f[n]=BmxTrim(t); n++; }
   if(n<10 || !BmxIsDigits(f[0])) return false;
   st.ymd=(int)StringToInteger(f[0]);
   st.refValid=(f[1]=="1");
   st.refBalance=StringToDouble(f[2]);
   st.refSource=(int)StringToInteger(f[3]);
   st.flow=StringToDouble(f[4]);
   st.locked=(f[5]=="1");
   st.lockSrv=(datetime)StringToInteger(f[6]);
   st.lockEquity=StringToDouble(f[7]);
   st.lockThreshold=StringToDouble(f[8]);
   st.liqPending=(f[9]=="1");
   if(st.refBalance<=0.0) st.refValid=false;
   return (st.ymd>19900101);
  }
// END_CORE

//==================================================================
// PARTE MQL5: dati, trading, persistenza, registro
//==================================================================
string          g_sym="";
ENUM_TIMEFRAMES g_tf=PERIOD_M15;
int             g_periodSec=900;
bool            g_isTester=false;
bool            g_hedging=true;
long            g_login=0;
int             g_digits=2;
double          g_point=0.01;
double          g_tick=0.01;
double          g_slDist=10.0;
double          g_tpDist=15.0;
int             g_romeCutMin=22*60+45;
string          g_cmtEntry="BMX";
string          g_cmtRev="BMX REV";
string          g_cmtWkd="BMX WKD";
string          g_cmtProt="BMX PROT";

BmxWindows      g_freeW;
BmxWindows      g_limW;
BmxEngine       g_eng;
BmxCounters     g_cnt;

bool            g_ready=false;          // ricostruzione completata
bool            g_stateLoaded=false;
datetime        g_stLastBar=0;
datetime        g_lastProcessedBar=0;   // apertura dell'ultima M15 chiusa elaborata
datetime        g_lastBar0=0;
datetime        g_initTime=0;
datetime        g_tradeFrom=0;          // si opera solo su M15 chiuse dopo questo istante (avvio/riconnessione)
bool            g_wasDisconnected=false;
string          g_lastDataMsg="";

long            g_revPos[];             // posizioni chiuse per inversione
long            g_wkdPos[];             // posizioni del bot chiuse dalla liquidazione weekend
long            g_ourIds[];             // posizioni del bot note
long            g_liqPending[];         // ticket in liquidazione
string          g_liqWhy[];
datetime        g_liqLastTry=0;

bool            g_pendActive=false;     // segnale in attesa di invio
int             g_pendDir=0;
datetime        g_pendBarTime=0;
int             g_pendConfMask=0;
datetime        g_pendConfTime=0;
int             g_pendBarMask=0;
long            g_pendBarsFromConf=0;
double          g_pendB=0.0;
string          g_pendWait="";

long            g_lvlTicket[];
datetime        g_lvlLast[];
int             g_lvlTries[];

string          g_wkSym[];
datetime        g_wkCalc[];
datetime        g_wkFri[];
datetime        g_wkCutC[];
datetime        g_wkReoC[];
datetime        g_wkCutP[];
datetime        g_wkReoP[];
bool            g_weekendFreeze=false;

string          g_lockName="";
string          g_liqLockName="";
double          g_instanceId=0.0;
bool            g_isLeader=true;

BmxDdState      g_dd;                   // limite di perdita giornaliera (stato del giorno di Roma)
string          g_cmtDD="BMX DD";
string          g_ddCause="DAILY_DD_4PCT";
long            g_ddPos[];              // posizioni del bot chiuse dal limite giornaliero
string          g_ddLastWhy="";         // ultimo motivo di riferimento mancante (anti-ripetizione)
datetime        g_ddLastRefTry=0;
datetime        g_ddLastFlowCalc=0;
datetime        g_ddLiqLastTry=0;
long            g_ddWaitTk[];           // anti-ripetizione dei messaggi di liquidazione per ticket
string          g_ddWaitWhy[];
bool            g_ddCorrection=false;   // rettifiche del broker (DEAL_TYPE_CORRECTION) nel giorno: non riconciliabili

//--- v3: variante, profilo conto, stato di rischio per conto, quota, ER, WT
int                 g_variant=BV3_VARIANT;
BV3_AccountProfile  g_prof;
BV3_RiskState       g_risk;                 // per conto: condiviso tra varianti/istanze (Common\Files + latch GV)
CBV3LondonQuota     g_quota;                // per conto/simbolo/magic/giorno di Roma
CBV3ErRegime        g_er;
double              g_wt1[];
double              g_wt2[];
bool                g_wtv[];
long                g_profPid[];            // profilo fissato all'ingresso per posizione
int                 g_profVal[];
int                 g_pendProfile=BV3_PROFILE_ORDINARY;  // profilo alla creazione del segnale in attesa
BV3_WtCheck         g_pendWt;               // valori WT congelati per la chiave del segnale
bool                g_pendErReady=false;
bool                g_pendErLateral=false;
bool                g_pendErAfterUnlock=true;
double              g_pendEr=-1.0;
bool                g_sendActive=false;     // contesto della richiesta d'ingresso in corso
int                 g_sendDir=0;
double              g_sendLot=0.0;
int                 g_sendProfile=BV3_PROFILE_ORDINARY;
bool                g_sendQuotaOwned=false;
datetime            g_riskLastRefresh=0;
datetime            g_ftmoLastCheck=0;
datetime            g_quotaLastRec=0;
string              g_quotaLastMsg="";
datetime            g_panelLast=0;
datetime            g_hbLastSave=0;
string              g_lastFinal="";
BV3_FtmoSnapshot    g_snap;
bool                g_snapHave=false;
bool                g_profMismatch=false;
string              g_profMismatchWhy="";
int                 g_tradingDays=-1;
datetime            g_tdAt=0;
bool                g_commTesterWarned=false;

//--- dichiarazioni anticipate (funzioni v3 definite dopo il modulo giornaliero)
bool   V3RiskBlocked(string &why);
bool   V3RiskAwaiting();
void   V3OnInternalTrip(double eq,double thr);
void   V3RiskSyncDay();
void   V3RiskSyncLiq();
bool   V3RecheckSend(string &why);
int    V3PositionProfile(long pid,string comment);
void   V3SetPosProfile(long pid,int prof);
double V3SlDist(int prof);
double V3TpDist(int prof);
string V3ProfilesToStr();
void   V3ProfilesFromStr(string s);

//+------------------------------------------------------------------+
//| Tempo e registro                                                 |
//+------------------------------------------------------------------+
datetime NowServer()
  {
   datetime t=TimeTradeServer();
   datetime c=TimeCurrent();
   if(t<c) t=c;
   return t;
  }
string FmtT(datetime t)  { return TimeToString(t,TIME_DATE|TIME_SECONDS); }
string FmtTm(datetime t) { return TimeToString(t,TIME_DATE|TIME_MINUTES); }
string FmtSrvRome(datetime srv) { return FmtTm(srv)+" srv / "+FmtTm(BmxServerToRome(srv))+" Roma"; }
string FmtUtcSrvRome(datetime u)  { return FmtTm(BmxUtcToServer(u))+" srv / "+FmtTm(BmxUtcToRome(u))+" Roma"; }
string DirStr(int dir) { return (dir>0) ? "BUY" : "SELL"; }
string Px(double p)    { return DoubleToString(p,g_digits); }
string Ln(double v)    { return DoubleToString(v,g_digits+3); }
string SanitizeName(string s)
  {
   string r="";
   for(int i=0;i<StringLen(s);i++)
     {
      ushort c=StringGetCharacter(s,i);
      bool ok=((c>='A' && c<='Z') || (c>='a' && c<='z') || (c>='0' && c<='9') || c=='_' || c=='-');
      r+=ok ? ShortToString(c) : "_";
     }
   return r;
  }
string CsvName() { return "BMX_"+BV3_VARIANT_NAME+"_"+IntegerToString(g_login)+"_"+SanitizeName(g_sym)+"_"+IntegerToString(InpMagic)+"_log.csv"; }
void CsvAppend(datetime srv,datetime rome,string tag,string msg)
  {
   int h=FileOpen(CsvName(),FILE_READ|FILE_WRITE|FILE_CSV|FILE_ANSI|FILE_SHARE_READ,';');
   if(h==INVALID_HANDLE) return;
   if(FileSize(h)==0) FileWrite(h,"ora_server","ora_roma","evento","dettaglio");
   FileSeek(h,0,SEEK_END);
   StringReplace(msg,";",",");
   FileWrite(h,FmtT(srv),FmtT(rome),tag,msg);
   FileClose(h);
  }
void Log(string tag,string msg)
  {
   datetime s=NowServer();
   datetime r=BmxServerToRome(s);
   Print("[BMX ",BV3_VARIANT_NAME," ",tag,"] srv=",FmtT(s)," roma=",FmtT(r)," | ",msg);
   if(InpCsvLog) CsvAppend(s,r,tag,msg);
  }
string RetcodeText(uint rc)
  {
   string d="";
   switch(rc)
     {
      case TRADE_RETCODE_REQUOTE:          d="requote"; break;
      case TRADE_RETCODE_REJECT:           d="rifiutato"; break;
      case TRADE_RETCODE_CANCEL:           d="annullato"; break;
      case TRADE_RETCODE_PLACED:           d="piazzato"; break;
      case TRADE_RETCODE_DONE:             d="eseguito"; break;
      case TRADE_RETCODE_DONE_PARTIAL:     d="eseguito parzialmente"; break;
      case TRADE_RETCODE_ERROR:            d="errore"; break;
      case TRADE_RETCODE_TIMEOUT:          d="timeout"; break;
      case TRADE_RETCODE_INVALID:          d="richiesta non valida"; break;
      case TRADE_RETCODE_INVALID_VOLUME:   d="volume non valido"; break;
      case TRADE_RETCODE_INVALID_PRICE:    d="prezzo non valido"; break;
      case TRADE_RETCODE_INVALID_STOPS:    d="stop non validi"; break;
      case TRADE_RETCODE_TRADE_DISABLED:   d="trading disabilitato"; break;
      case TRADE_RETCODE_MARKET_CLOSED:    d="mercato chiuso"; break;
      case TRADE_RETCODE_NO_MONEY:         d="fondi insufficienti"; break;
      case TRADE_RETCODE_PRICE_CHANGED:    d="prezzo cambiato"; break;
      case TRADE_RETCODE_PRICE_OFF:        d="nessuna quotazione"; break;
      case TRADE_RETCODE_TOO_MANY_REQUESTS:d="troppe richieste"; break;
      case TRADE_RETCODE_LOCKED:           d="bloccato"; break;
      case TRADE_RETCODE_FROZEN:           d="freeze level"; break;
      case TRADE_RETCODE_INVALID_FILL:     d="riempimento non supportato"; break;
      case TRADE_RETCODE_CONNECTION:       d="nessuna connessione"; break;
      case 10036:                          d="posizione gia' chiusa"; break;
      case 10040:                          d="limite posizioni"; break;
      case 10042:                          d="solo long"; break;
      case 10043:                          d="solo short"; break;
      case 10044:                          d="solo chiusura"; break;
      default:                             d="codice"; break;
     }
   return IntegerToString((long)rc)+" ("+d+")";
  }

//+------------------------------------------------------------------+
//| Liste di interi persistenti                                      |
//+------------------------------------------------------------------+
bool ListHas(const long &a[],long v) { for(int i=0;i<ArraySize(a);i++) if(a[i]==v) return true; return false; }
void ListAdd(long &a[],long v,int cap)
  {
   if(ListHas(a,v)) return;
   int n=ArraySize(a);
   if(n>=cap) { ArrayRemove(a,0,n-cap+1); n=ArraySize(a); }
   ArrayResize(a,n+1);
   a[n]=v;
  }
void ListRemove(long &a[],long v) { for(int i=ArraySize(a)-1;i>=0;i--) if(a[i]==v) ArrayRemove(a,i,1); }
string ListToStr(const long &a[])
  {
   string s="";
   for(int i=0;i<ArraySize(a);i++) { if(i>0) s+=","; s+=IntegerToString(a[i]); }
   return s;
  }
void ListFromStr(string s,long &a[])
  {
   ArrayResize(a,0);
   string parts[];
   int n=StringSplit(s,',',parts);
   for(int i=0;i<n;i++)
     {
      string p=BmxTrim(parts[i]);
      if(p!="" && BmxIsDigits(p)) ListAdd(a,StringToInteger(p),1000);
     }
  }

//+------------------------------------------------------------------+
//| Stato persistente                                                |
//+------------------------------------------------------------------+
string StateFileName() { return "BMX_"+IntegerToString(g_login)+"_"+SanitizeName(g_sym)+"_"+IntegerToString(InpMagic)+".state"; }
string ParamsSig()
  {
   return IntegerToString((int)g_tf)+"|"+IntegerToString(InpBaricentroPeriod)+"|"+
          IntegerToString(InpJawPeriod)+","+IntegerToString(InpJawShift)+"|"+
          IntegerToString(InpTeethPeriod)+","+IntegerToString(InpTeethShift)+"|"+
          IntegerToString(InpLipsPeriod)+","+IntegerToString(InpLipsShift)+"|"+
          IntegerToString(MaxBarreTraConfermaEBaricentro)+"|"+(ConsumaConfermaAlFill ? "1" : "0");
  }
bool PersistEnabled() { return (!g_isTester || InpPersistInTester); }
void SaveState()
  {
   if(!PersistEnabled() || !g_ready) return;
   string fn=StateFileName();
   string tmp=fn+".tmp";
   int h=FileOpen(tmp,FILE_WRITE|FILE_TXT|FILE_ANSI);
   if(h==INVALID_HANDLE) { Print("[BMX STATO] impossibile scrivere ",tmp," err=",GetLastError()); return; }
   FileWriteString(h,"version=1\r\n");
   FileWriteString(h,"login="+IntegerToString(g_login)+"\r\n");
   FileWriteString(h,"symbol="+g_sym+"\r\n");
   FileWriteString(h,"magic="+IntegerToString(InpMagic)+"\r\n");
   FileWriteString(h,"params="+ParamsSig()+"\r\n");
   FileWriteString(h,"lastBar="+IntegerToString((long)g_lastProcessedBar)+"\r\n");
   FileWriteString(h,"engine="+BmxEngineToStr(g_eng)+"\r\n");
   FileWriteString(h,"reversal="+ListToStr(g_revPos)+"\r\n");
   FileWriteString(h,"weekend="+ListToStr(g_wkdPos)+"\r\n");
   FileWriteString(h,"liquidation="+ListToStr(g_liqPending)+"\r\n");
   FileWriteString(h,"dailydd="+ListToStr(g_ddPos)+"\r\n");
   FileWriteString(h,"profiles="+V3ProfilesToStr()+"\r\n");
   FileWriteString(h,"saved="+FmtT(NowServer())+"\r\n");
   FileClose(h);
   if(!FileMove(tmp,0,fn,FILE_REWRITE)) Print("[BMX STATO] rinomina fallita err=",GetLastError());
  }
void LoadState()
  {
   g_stateLoaded=false;
   g_stLastBar=0;
   if(!PersistEnabled()) return;
   string fn=StateFileName();
   if(!FileIsExist(fn)) { Log("STATO","nessun file di stato: ricostruzione completa dallo storico"); return; }
   int h=FileOpen(fn,FILE_READ|FILE_TXT|FILE_ANSI);
   if(h==INVALID_HANDLE) { Log("STATO","file di stato non leggibile: ricostruzione dallo storico"); return; }
   string ver="",login="",sym="",magic="",params="",last="",eng="",rev="",wkd="",liq="",ddp="",prf="";
   while(!FileIsEnding(h))
     {
      string line=FileReadString(h);
      int eq=StringFind(line,"=");
      if(eq<=0) continue;
      string k=StringSubstr(line,0,eq);
      string v=BmxTrim(StringSubstr(line,eq+1));
      if(k=="version") ver=v;
      else if(k=="login") login=v;
      else if(k=="symbol") sym=v;
      else if(k=="magic") magic=v;
      else if(k=="params") params=v;
      else if(k=="lastBar") last=v;
      else if(k=="engine") eng=v;
      else if(k=="reversal") rev=v;
      else if(k=="weekend") wkd=v;
      else if(k=="liquidation") liq=v;
      else if(k=="dailydd") ddp=v;
      else if(k=="profiles") prf=v;
     }
   FileClose(h);
   if(ver!="1" || login!=IntegerToString(g_login) || sym!=g_sym || magic!=IntegerToString(InpMagic))
     { Log("STATO","file di stato di un altro conto/simbolo/magic: ignorato"); return; }
   ListFromStr(rev,g_revPos);
   ListFromStr(wkd,g_wkdPos);
   ListFromStr(ddp,g_ddPos);
   V3ProfilesFromStr(prf);                   // profili SL/TP fissati all'ingresso (v3)
   ListFromStr(liq,g_liqPending);
   ArrayResize(g_liqWhy,ArraySize(g_liqPending));
   for(int i=0;i<ArraySize(g_liqWhy);i++) g_liqWhy[i]="";
   if(params!=ParamsSig()) { Log("STATO","parametri dei segnali cambiati: conferme ricostruite dallo storico"); return; }
   if(!BmxEngineFromStr(eng,g_eng)) { Log("STATO","conferme nel file non valide: ricostruzione dallo storico"); g_eng.Reset(); return; }
   g_stLastBar=(datetime)StringToInteger(last);
   g_stateLoaded=(g_stLastBar>0);
   Log("STATO","stato caricato: ultima barra elaborata "+FmtSrvRome(g_stLastBar)+", conferme "+BmxEngineToStr(g_eng));
  }

//+------------------------------------------------------------------+
//| Blocco istanze (GlobalVariable con heartbeat)                    |
//+------------------------------------------------------------------+
bool IsLockOwner(string name)
  {
   if(g_isTester || !InpInstanceLock) return true;
   string hb=name+"_hb";
   if(!GlobalVariableCheck(name)) GlobalVariableTemp(name);
   if(!GlobalVariableCheck(hb))   GlobalVariableTemp(hb);
   double owner=GlobalVariableGet(name);
   datetime now=TimeLocal();
   if(owner==g_instanceId) { GlobalVariableSet(hb,(double)now); return true; }
   bool stale=(now-(datetime)GlobalVariableGet(hb)>15);
   if(owner==0.0 || stale)
     {
      if(GlobalVariableSetOnCondition(name,g_instanceId,owner))
        {
         GlobalVariableSet(hb,(double)now);
         Log("LOCK","lock acquisito: "+name);
         return true;
        }
     }
   return false;
  }
void ReleaseLock(string name)
  {
   if(g_isTester || !InpInstanceLock || name=="") return;
   if(GlobalVariableCheck(name) && GlobalVariableGet(name)==g_instanceId)
      GlobalVariableSetOnCondition(name,0.0,g_instanceId);
  }

//+------------------------------------------------------------------+
//| Simbolo, sessioni, prontezza tecnica                             |
//+------------------------------------------------------------------+
void LoadWeekSessions(string sym,BmxWeekSessions &ws)
  {
   ws.Clear();
   for(int d=0;d<7;d++)
      for(uint i=0;i<BMX_MAX_SESS;i++)
        {
         datetime f=0,t=0;
         if(!SymbolInfoSessionTrade(sym,(ENUM_DAY_OF_WEEK)d,i,f,t)) break;
         long fs=(long)f%86400;
         long ts=(long)t;
         if(ts>86400) ts=ts%86400;                  // 86400 = 24:00
         ws.Add(d,(int)fs,(int)ts);
        }
   if(ws.Total()==0)
      for(int d=0;d<7;d++) ws.Add(d,0,86400);   // simbolo senza sessioni dichiarate: sempre aperto
  }
bool TradeTechReady(string sym,bool forClose,string &why)
  {
   if(!g_isTester)
     {
      if(!TerminalInfoInteger(TERMINAL_CONNECTED))     { why="terminale non connesso"; return false; }
      if(!TerminalInfoInteger(TERMINAL_TRADE_ALLOWED)) { why="AutoTrading disattivato nel terminale"; return false; }
      if(!MQLInfoInteger(MQL_TRADE_ALLOWED))           { why="trading non consentito all'EA"; return false; }
      if(!AccountInfoInteger(ACCOUNT_TRADE_ALLOWED))   { why="trading non consentito sul conto"; return false; }
      if(!AccountInfoInteger(ACCOUNT_TRADE_EXPERT))    { why="trading automatico non consentito sul conto"; return false; }
     }
   long tm=SymbolInfoInteger(sym,SYMBOL_TRADE_MODE);
   if(tm==SYMBOL_TRADE_MODE_DISABLED) { why="simbolo non negoziabile"; return false; }
   MqlTick tk;
   if(!SymbolInfoTick(sym,tk) || tk.bid<=0.0 || tk.ask<=0.0) { why="nessun tick disponibile"; return false; }
   datetime now=NowServer();
   if(!g_isTester && now-tk.time>InpMaxTickAgeSec) { why="ultimo tick non recente"; return false; }
   BmxWeekSessions ws;
   LoadWeekSessions(sym,ws);
   if(!BmxSessionOpenAt(ws,sym,now)) { why="sessione di trading chiusa"; return false; }
   return true;
  }
double NormalizeLot(double v)
  {
   return BmxNormalizeVolume(v,SymbolInfoDouble(g_sym,SYMBOL_VOLUME_MIN),
                             SymbolInfoDouble(g_sym,SYMBOL_VOLUME_MAX),
                             SymbolInfoDouble(g_sym,SYMBOL_VOLUME_STEP));
  }
bool FillingFor(string sym,int idx,ENUM_ORDER_TYPE_FILLING &out)
  {
   ENUM_ORDER_TYPE_FILLING list[3];
   int n=0;
   if(InpFilling==BMX_FILL_FOK)         { list[n]=ORDER_FILLING_FOK; n++; }
   else if(InpFilling==BMX_FILL_IOC)    { list[n]=ORDER_FILLING_IOC; n++; }
   else if(InpFilling==BMX_FILL_RETURN) { list[n]=ORDER_FILLING_RETURN; n++; }
   else
     {
      long fm=SymbolInfoInteger(sym,SYMBOL_FILLING_MODE);
      long ex=SymbolInfoInteger(sym,SYMBOL_TRADE_EXEMODE);
      if((fm&SYMBOL_FILLING_FOK)!=0) { list[n]=ORDER_FILLING_FOK; n++; }
      if((fm&SYMBOL_FILLING_IOC)!=0) { list[n]=ORDER_FILLING_IOC; n++; }
      if(ex!=SYMBOL_TRADE_EXECUTION_MARKET || n==0) { list[n]=ORDER_FILLING_RETURN; n++; }
     }
   if(idx<0 || idx>=n) return false;
   out=list[idx];
   return true;
  }

//+------------------------------------------------------------------+
//| Invio deal a mercato. Esito: 1 eseguito, 0 rifiutato, -1 incerto |
//| slDist/tpDist > 0: SL/TP provvisori dal prezzo corrente, poi     |
//| adeguati al prezzo realmente eseguito (protezione sempre attiva) |
//+------------------------------------------------------------------+
bool DdOpeningAllowed(string &why);
int SendDeal(string sym,ENUM_ORDER_TYPE type,double vol,double slDist,double tpDist,ulong posTicket,
             string comment,MqlTradeResult &res,string &info)
  {
   int digits=(int)SymbolInfoInteger(sym,SYMBOL_DIGITS);
   double tick=SymbolInfoDouble(sym,SYMBOL_TRADE_TICK_SIZE);
   if(tick<=0.0) tick=SymbolInfoDouble(sym,SYMBOL_POINT);
   int fillIdx=0,priceRetries=0;
   int maxPriceRetries=(InpSendRetries>0) ? InpSendRetries : 0;
   for(int guard=0;guard<12;guard++)
     {
      if(posTicket==0)                           // ordine che apre esposizione: limite giornaliero ricontrollato a ogni tentativo
        {
         string ddWhy="";
         if(!DdOpeningAllowed(ddWhy)) { info=ddWhy; return 0; }
         if(g_sendActive)                        // v3: sessione, profilo e decisione unica ricontrollati a ogni tentativo
           {
            string vw="";
            if(!V3RecheckSend(vw)) { info=vw; return 0; }
           }
        }
      MqlTick tk;
      if(!SymbolInfoTick(sym,tk)) { info="tick non disponibile"; return 0; }
      MqlTradeRequest rq;
      MqlTradeCheckResult ck;
      ZeroMemory(rq);
      ZeroMemory(ck);
      ZeroMemory(res);
      ENUM_ORDER_TYPE_FILLING fm=ORDER_FILLING_FOK;
      if(!FillingFor(sym,fillIdx,fm)) { info="nessuna modalita' di riempimento accettata"; return 0; }
      rq.action=TRADE_ACTION_DEAL;
      rq.symbol=sym;
      rq.volume=vol;
      rq.type=type;
      rq.price=(type==ORDER_TYPE_BUY) ? tk.ask : tk.bid;
      rq.deviation=(ulong)((InpDeviationPoints>0) ? InpDeviationPoints : 0);
      rq.magic=(ulong)InpMagic;
      rq.comment=comment;
      rq.type_time=ORDER_TIME_GTC;
      rq.type_filling=fm;
      rq.position=posTicket;
      if(slDist>0.0 || tpDist>0.0)
        {
         double sl=0.0,tp=0.0;
         BmxLevels((type==ORDER_TYPE_BUY) ? 1 : -1,rq.price,slDist,tpDist,tick,digits,sl,tp);
         rq.sl=sl;
         rq.tp=tp;
        }
      if(!OrderCheck(rq,ck))
        {
         if(ck.retcode==TRADE_RETCODE_INVALID_FILL) { fillIdx++; continue; }
         info="verifica preliminare: "+RetcodeText(ck.retcode)+" "+ck.comment;
         return 0;
        }
      ResetLastError();
      bool sent=OrderSend(rq,res);
      uint rc=res.retcode;
      if(rc==TRADE_RETCODE_DONE || rc==TRADE_RETCODE_DONE_PARTIAL) { info=RetcodeText(rc); return 1; }
      if(rc==TRADE_RETCODE_INVALID_FILL) { fillIdx++; continue; }
      if(rc==TRADE_RETCODE_REQUOTE || rc==TRADE_RETCODE_PRICE_CHANGED ||
         rc==TRADE_RETCODE_PRICE_OFF || rc==TRADE_RETCODE_TOO_MANY_REQUESTS)
        {
         if(priceRetries<maxPriceRetries) { priceRetries++; if(!g_isTester) Sleep(250); continue; }
         info=RetcodeText(rc)+", ritenti tecnici esauriti";
         return 0;
        }
      if(rc==TRADE_RETCODE_PLACED || rc==TRADE_RETCODE_TIMEOUT || rc==TRADE_RETCODE_CONNECTION || (!sent && rc==0))
        {
         info=RetcodeText(rc)+" err="+IntegerToString(GetLastError());
         return -1;
        }
      info=RetcodeText(rc)+" "+res.comment;
      return 0;
     }
   info="troppi tentativi";
   return 0;
  }

//+------------------------------------------------------------------+
//| Posizioni                                                        |
//+------------------------------------------------------------------+
int CollectOurPositions(long &tickets[])
  {
   ArrayResize(tickets,0);
   for(int i=PositionsTotal()-1;i>=0;i--)
     {
      ulong tk=PositionGetTicket(i);
      if(tk==0) continue;
      if(PositionGetString(POSITION_SYMBOL)!=g_sym) continue;
      if(PositionGetInteger(POSITION_MAGIC)!=InpMagic) continue;
      int n=ArraySize(tickets);
      ArrayResize(tickets,n+1);
      tickets[n]=(long)tk;
     }
   return ArraySize(tickets);
  }
bool ExternalExposure()
  {
   for(int i=PositionsTotal()-1;i>=0;i--)
     {
      ulong tk=PositionGetTicket(i);
      if(tk==0) continue;
      if(PositionGetString(POSITION_SYMBOL)==g_sym && PositionGetInteger(POSITION_MAGIC)!=InpMagic) return true;
     }
   return false;
  }
bool OurOrdersInFlight()
  {
   for(int i=OrdersTotal()-1;i>=0;i--)
     {
      ulong tk=OrderGetTicket(i);
      if(tk==0) continue;
      if(OrderGetString(ORDER_SYMBOL)==g_sym && OrderGetInteger(ORDER_MAGIC)==InpMagic) return true;
     }
   return false;
  }
bool PositionOpenById(long pid)
  {
   for(int i=PositionsTotal()-1;i>=0;i--)
     {
      ulong tk=PositionGetTicket(i);
      if(tk==0) continue;
      if(PositionGetInteger(POSITION_IDENTIFIER)==pid) return true;
     }
   return false;
  }
ulong TicketById(long pid)
  {
   for(int i=PositionsTotal()-1;i>=0;i--)
     {
      ulong tk=PositionGetTicket(i);
      if(tk==0) continue;
      if(PositionGetInteger(POSITION_IDENTIFIER)==pid) return tk;
     }
   return 0;
  }
bool IsOurPositionId(long pid)
  {
   if(ListHas(g_ourIds,pid)) return true;
   for(int i=PositionsTotal()-1;i>=0;i--)
     {
      ulong tk=PositionGetTicket(i);
      if(tk==0) continue;
      if(PositionGetInteger(POSITION_IDENTIFIER)==pid && PositionGetInteger(POSITION_MAGIC)==InpMagic &&
         PositionGetString(POSITION_SYMBOL)==g_sym) return true;
     }
   // posizione non in cache: si guarda il primo deal d'ingresso (il deal d'uscita resta selezionabile)
   if(HistorySelectByPosition(pid))
      for(int i=0;i<HistoryDealsTotal();i++)
        {
         ulong d=HistoryDealGetTicket(i);
         if(d==0 || HistoryDealGetInteger(d,DEAL_ENTRY)!=DEAL_ENTRY_IN) continue;
         if(HistoryDealGetInteger(d,DEAL_MAGIC)==InpMagic && HistoryDealGetString(d,DEAL_SYMBOL)==g_sym)
           { ListAdd(g_ourIds,pid,BMX_MAX_REC); return true; }
        }
   return false;
  }
// chiave idempotente del segnale: prefisso + verso + chiusura della candela che completa il segnale
string SignalKey(int dir,datetime signalClose) { return g_cmtEntry+" "+(dir>0 ? "B" : "S")+" "+IntegerToString((long)signalClose); }
// v3: il commento d'ingresso e' la chiave seguita dal profilo (" L" / " O")
bool CommentHasKey(string c,string key) { return (c==key || StringFind(c,key+" ")==0); }
datetime EntrySignalCloseOf(ulong ticket)
  {
   if(!PositionSelectByTicket(ticket)) return 0;
   string c=PositionGetString(POSITION_COMMENT);
   string parts[];
   int n=StringSplit(c,' ',parts);
   if(n>=3 && parts[0]==g_cmtEntry && (parts[1]=="B" || parts[1]=="S") && BmxIsDigits(parts[2]))
      return (datetime)StringToInteger(parts[2]);
   datetime pt=(datetime)PositionGetInteger(POSITION_TIME);
   return (datetime)(((long)pt/g_periodSec)*g_periodSec);   // apertura arrotondata alla chiusura M15
  }
bool SignalAlreadyExecuted(string key)
  {
   for(int i=PositionsTotal()-1;i>=0;i--)
     {
      ulong tk=PositionGetTicket(i);
      if(tk==0) continue;
      if(PositionGetString(POSITION_SYMBOL)==g_sym && PositionGetInteger(POSITION_MAGIC)==InpMagic &&
         CommentHasKey(PositionGetString(POSITION_COMMENT),key)) return true;
     }
   datetime now=NowServer();
   if(!HistorySelect(now-3*86400,now+86400)) return false;
   for(int i=HistoryDealsTotal()-1;i>=0;i--)
     {
      ulong d=HistoryDealGetTicket(i);
      if(d==0) continue;
      if(HistoryDealGetString(d,DEAL_SYMBOL)==g_sym && HistoryDealGetInteger(d,DEAL_MAGIC)==InpMagic &&
         HistoryDealGetInteger(d,DEAL_ENTRY)==DEAL_ENTRY_IN && CommentHasKey(HistoryDealGetString(d,DEAL_COMMENT),key)) return true;
     }
   return false;
  }
long PositionIdAfterSend(MqlTradeResult &res,string key)
  {
   if(res.deal>0 && HistoryDealSelect(res.deal))
     {
      long pid=HistoryDealGetInteger(res.deal,DEAL_POSITION_ID);
      if(pid>0) return pid;
     }
   for(int i=PositionsTotal()-1;i>=0;i--)
     {
      ulong tk=PositionGetTicket(i);
      if(tk==0) continue;
      if(PositionGetString(POSITION_SYMBOL)==g_sym && PositionGetInteger(POSITION_MAGIC)==InpMagic &&
         (CommentHasKey(PositionGetString(POSITION_COMMENT),key) || tk==res.order))
         return PositionGetInteger(POSITION_IDENTIFIER);
     }
   return 0;
  }
double PositionMargin(ulong ticket)
  {
   if(!PositionSelectByTicket(ticket)) return 0.0;
   ENUM_ORDER_TYPE ot=(PositionGetInteger(POSITION_TYPE)==POSITION_TYPE_BUY) ? ORDER_TYPE_BUY : ORDER_TYPE_SELL;
   double m=0.0;
   if(!OrderCalcMargin(ot,PositionGetString(POSITION_SYMBOL),PositionGetDouble(POSITION_VOLUME),
                       PositionGetDouble(POSITION_PRICE_CURRENT),m)) return 0.0;
   return m;
  }

//+------------------------------------------------------------------+
//| Contatori dallo storico (DEAL_POSITION_ID, causa effettiva)      |
//+------------------------------------------------------------------+
int ClassifyExitDeal(ulong d,long pid)
  {
   long reason=HistoryDealGetInteger(d,DEAL_REASON);
   if(reason==DEAL_REASON_SL) return BMX_CK_SL;
   if(reason==DEAL_REASON_TP) return BMX_CK_TP;
   string c=HistoryDealGetString(d,DEAL_COMMENT);
   if(StringFind(c,g_cmtDD)==0)  return BMX_CK_DAILYDD;     // prima il commento effettivo della chiusura
   if(StringFind(c,g_cmtRev)==0) return BMX_CK_REVERSAL;
   if(StringFind(c,g_cmtWkd)==0) return BMX_CK_WEEKEND;
   if(ListHas(g_ddPos,pid))      return BMX_CK_DAILYDD;     // poi i registri persistenti (commento alterato dal broker)
   if(ListHas(g_revPos,pid))     return BMX_CK_REVERSAL;
   if(ListHas(g_wkdPos,pid))     return BMX_CK_WEEKEND;
   return BMX_CK_OTHER;
  }
string KindStr(int k)
  {
   switch(k)
     {
      case BMX_CK_SL:       return "STOP LOSS";
      case BMX_CK_TP:       return "TAKE PROFIT";
      case BMX_CK_REVERSAL: return "INVERSIONE";
      case BMX_CK_WEEKEND:  return "LIQUIDAZIONE WEEKEND";
      case BMX_CK_OTHER:    return "ALTRA CHIUSURA";
      case BMX_CK_DAILYDD:  return g_ddCause;
     }
   return "APERTA";
  }
void RecalcCounters()
  {
   datetime now=NowServer();
   BmxRecClear();
   ArrayResize(g_ourIds,0);
   datetime from=now-(datetime)((long)InpHistoryDays*86400);
   if(HistorySelect(from,now+86400))
     {
      int total=HistoryDealsTotal();
      for(int i=0;i<total;i++)
        {
         ulong d=HistoryDealGetTicket(i);
         if(d==0) continue;
         if(HistoryDealGetString(d,DEAL_SYMBOL)!=g_sym) continue;
         if(HistoryDealGetInteger(d,DEAL_ENTRY)!=DEAL_ENTRY_IN) continue;
         if(HistoryDealGetInteger(d,DEAL_MAGIC)!=InpMagic) continue;
         long pid=HistoryDealGetInteger(d,DEAL_POSITION_ID);
         BmxRecDealIn(pid,(datetime)HistoryDealGetInteger(d,DEAL_TIME),HistoryDealGetDouble(d,DEAL_VOLUME));
         ListAdd(g_ourIds,pid,BMX_MAX_REC);
        }
      for(int i=0;i<total;i++)
        {
         ulong d=HistoryDealGetTicket(i);
         if(d==0) continue;
         long entry=HistoryDealGetInteger(d,DEAL_ENTRY);
         if(entry!=DEAL_ENTRY_OUT && entry!=DEAL_ENTRY_OUT_BY && entry!=DEAL_ENTRY_INOUT) continue;
         long pid=HistoryDealGetInteger(d,DEAL_POSITION_ID);
         if(!ListHas(g_ourIds,pid)) continue;
         BmxRecDealOut(pid,(datetime)HistoryDealGetInteger(d,DEAL_TIME),HistoryDealGetDouble(d,DEAL_VOLUME),ClassifyExitDeal(d,pid));
        }
     }
   for(int i=PositionsTotal()-1;i>=0;i--)
     {
      ulong tk=PositionGetTicket(i);
      if(tk==0) continue;
      if(PositionGetString(POSITION_SYMBOL)!=g_sym || PositionGetInteger(POSITION_MAGIC)!=InpMagic) continue;
      long pid=PositionGetInteger(POSITION_IDENTIFIER);
      if(!ListHas(g_ourIds,pid))
        {
         BmxRecDealIn(pid,(datetime)PositionGetInteger(POSITION_TIME),PositionGetDouble(POSITION_VOLUME));
         ListAdd(g_ourIds,pid,BMX_MAX_REC);
        }
      BmxRecMarkOpen(pid);
     }
   BmxComputeCounters(now,g_freeW,g_limW,g_cnt);
  }
string CountersStr()
  {
   double next=BmxLotForStreak(g_cnt.streak,InpLotBase,InpLotAfterSLStreak,InpSLStreakForBoost);
   return "SL oggi="+IntegerToString(g_cnt.dailySL)+
          ", serie SL="+IntegerToString(g_cnt.streak)+
          ", prossimo lotto="+DoubleToString(next,2)+
          ", aperture fuori fascia oggi="+IntegerToString(g_cnt.limitedOpens)+"/"+IntegerToString(InpMaxLimitedOpens);
  }

//+------------------------------------------------------------------+
//| Weekend: finestre per simbolo (cache)                            |
//+------------------------------------------------------------------+
void ComputeWeekendFor(string sym,datetime srv,BmxWeekendInfo &cur,BmxWeekendInfo &prev)
  {
   BmxWeekSessions ws;
   LoadWeekSessions(sym,ws);
   datetime fri=BmxFridayOf(BmxServerToRome(srv));
   BmxComputeWeekend(ws,sym,fri,g_romeCutMin,InpMinutesBeforeClose,cur);
   BmxComputeWeekend(ws,sym,fri-7*86400,g_romeCutMin,InpMinutesBeforeClose,prev);
  }
int WkIndex(string sym)
  {
   for(int i=0;i<ArraySize(g_wkSym);i++) if(g_wkSym[i]==sym) return i;
   int n=ArraySize(g_wkSym);
   ArrayResize(g_wkSym,n+1); ArrayResize(g_wkCalc,n+1); ArrayResize(g_wkFri,n+1);
   ArrayResize(g_wkCutC,n+1); ArrayResize(g_wkReoC,n+1); ArrayResize(g_wkCutP,n+1); ArrayResize(g_wkReoP,n+1);
   g_wkSym[n]=sym; g_wkCalc[n]=0; g_wkFri[n]=0;
   g_wkCutC[n]=0; g_wkReoC[n]=0; g_wkCutP[n]=0; g_wkReoP[n]=0;
   return n;
  }
// true se 'srv' cade tra cutoff e riapertura del simbolo
bool InWeekendWindow(string sym,datetime srv,datetime &cutUtc,datetime &reoUtc)
  {
   int k=WkIndex(sym);
   datetime fri=BmxFridayOf(BmxServerToRome(srv));
   if(g_wkCalc[k]==0 || g_wkFri[k]!=fri || MathAbs((double)(srv-g_wkCalc[k]))>600.0)
     {
      BmxWeekendInfo cur,prev;
      ComputeWeekendFor(sym,srv,cur,prev);
      g_wkCalc[k]=srv; g_wkFri[k]=fri;
      g_wkCutC[k]=cur.cutoffUtc;  g_wkReoC[k]=cur.reopenUtc;
      g_wkCutP[k]=prev.cutoffUtc; g_wkReoP[k]=prev.reopenUtc;
     }
   datetime u=BmxServerToUtc(srv);
   if(u>=g_wkCutC[k] && u<g_wkReoC[k]) { cutUtc=g_wkCutC[k]; reoUtc=g_wkReoC[k]; return true; }
   if(u>=g_wkCutP[k] && u<g_wkReoP[k]) { cutUtc=g_wkCutP[k]; reoUtc=g_wkReoP[k]; return true; }
   cutUtc=g_wkCutC[k]; reoUtc=g_wkReoC[k];
   return false;
  }
bool InWeekendWindowNoCache(string sym,datetime srv)
  {
   BmxWeekendInfo cur,prev;
   ComputeWeekendFor(sym,srv,cur,prev);
   datetime u=BmxServerToUtc(srv);
   return (BmxInWeekendWindow(cur,u) || BmxInWeekendWindow(prev,u));
  }
void LogWeekendPlan()
  {
   BmxWeekendInfo cur,prev;
   ComputeWeekendFor(g_sym,NowServer(),cur,prev);
   string src=(cur.source==2) ? "ultima chiusura "+FmtSrvRome(cur.lastCloseSrv)+" - "+IntegerToString(InpMinutesBeforeClose)+" min"
                              : "orario di Roma "+InpFridayCutoffRome;
   if(cur.continuous) src+=" (negoziato nel weekend)";
   Log("WEEKEND",g_sym+" venerdi "+TimeToString(cur.friday,TIME_DATE)+": cutoff "+FmtUtcSrvRome(cur.cutoffUtc)+
       " ["+src+"], riapertura "+FmtUtcSrvRome(cur.reopenUtc));
  }

//+------------------------------------------------------------------+
//| Gestione SL/TP sul prezzo realmente eseguito                     |
//+------------------------------------------------------------------+
int LvlIndex(ulong ticket)
  {
   for(int i=0;i<ArraySize(g_lvlTicket);i++) if(g_lvlTicket[i]==(long)ticket) return i;
   int n=ArraySize(g_lvlTicket);
   ArrayResize(g_lvlTicket,n+1); ArrayResize(g_lvlLast,n+1); ArrayResize(g_lvlTries,n+1);
   g_lvlTicket[n]=(long)ticket; g_lvlLast[n]=0; g_lvlTries[n]=0;
   return n;
  }
void LvlForget(ulong ticket)
  {
   for(int i=ArraySize(g_lvlTicket)-1;i>=0;i--)
      if(g_lvlTicket[i]==(long)ticket)
        { ArrayRemove(g_lvlTicket,i,1); ArrayRemove(g_lvlLast,i,1); ArrayRemove(g_lvlTries,i,1); }
  }
int ClosePositionTicket(ulong ticket,string comment,MqlTradeResult &res,string &info)
  {
   if(!PositionSelectByTicket(ticket)) { info="posizione non trovata"; return 1; }
   string sym=PositionGetString(POSITION_SYMBOL);
   double vol=PositionGetDouble(POSITION_VOLUME);
   ENUM_ORDER_TYPE type=(PositionGetInteger(POSITION_TYPE)==POSITION_TYPE_BUY) ? ORDER_TYPE_SELL : ORDER_TYPE_BUY;
   return SendDeal(sym,type,vol,0.0,0.0,ticket,comment,res,info);
  }
// attende che la posizione sparisca (conferma della chiusura)
bool WaitPositionGone(ulong ticket)
  {
   if(!PositionSelectByTicket(ticket)) return true;
   if(g_isTester) return false;
   for(int i=0;i<30;i++)
     {
      Sleep(100);
      if(!PositionSelectByTicket(ticket)) return true;
     }
   return false;
  }
// esito: 1 chiusa dalla nostra richiesta, 0 non chiusa, 2 gia' chiusa da altri (SL/TP/manuale) prima dell'invio
int CloseFullyEx(ulong ticket,string comment,string &info)
  {
   bool sent=false;
   for(int a=0;a<3;a++)
     {
      if(!PositionSelectByTicket(ticket)) return sent ? 1 : 2;
      MqlTradeResult res;
      int rc=ClosePositionTicket(ticket,comment,res,info);
      if(rc==0) return 0;
      sent=true;
      if(WaitPositionGone(ticket)) return 1;
      if(PositionSelectByTicket(ticket))
         Log("CHIUSURA","#"+IntegerToString((long)ticket)+" ancora aperta dopo il tentativo "+IntegerToString(a+1)+
             " (volume residuo "+DoubleToString(PositionGetDouble(POSITION_VOLUME),2)+", "+info+")");
     }
   return PositionSelectByTicket(ticket) ? 0 : 1;
  }
bool CloseFully(ulong ticket,string comment,string &info) { return (CloseFullyEx(ticket,comment,info)!=0); }
void EnsureLevels(ulong ticket,bool force)
  {
   if(!PositionSelectByTicket(ticket)) { LvlForget(ticket); return; }
   int dir=(PositionGetInteger(POSITION_TYPE)==POSITION_TYPE_BUY) ? 1 : -1;
   double open=PositionGetDouble(POSITION_PRICE_OPEN);
   double sl=PositionGetDouble(POSITION_SL);
   double tp=PositionGetDouble(POSITION_TP);
   double xsl=0.0,xtp=0.0;
   // v3: distanze del profilo fissato all'ingresso (mai dall'ora corrente)
   int prof=V3PositionProfile(PositionGetInteger(POSITION_IDENTIFIER),PositionGetString(POSITION_COMMENT));
   if(prof==BV3_PROFILE_LEGACY)
     {
      // posizione 1.03 (o commento non riconoscibile): livelli esistenti conservati,
      // si completa soltanto una protezione mancante con le distanze originarie della 1.03
      if(sl>0.0 && tp>0.0) { LvlForget(ticket); return; }
      BmxLevels(dir,open,g_slDist,g_tpDist,g_tick,g_digits,xsl,xtp);
      if(sl>0.0) xsl=sl;
      if(tp>0.0) xtp=tp;
     }
   else BmxLevels(dir,open,V3SlDist(prof),V3TpDist(prof),g_tick,g_digits,xsl,xtp);
   double half=g_tick*0.5;
   if(MathAbs(sl-xsl)<half && MathAbs(tp-xtp)<half) { LvlForget(ticket); return; }
   int k=LvlIndex(ticket);
   datetime now=NowServer();
   if(!force && now-g_lvlLast[k]<InpModifyRetrySec) return;
   if(g_lvlTries[k]>=InpMaxModifyTries)
     {
      if(g_lvlTries[k]==InpMaxModifyTries)
        {
         Log("LIVELLI","#"+IntegerToString((long)ticket)+": tentativi di adeguamento esauriti, restano SL "+Px(sl)+" TP "+Px(tp));
         g_lvlTries[k]++;
        }
      return;
     }
   g_lvlLast[k]=now;
   g_lvlTries[k]++;
   MqlTick tk;
   if(!SymbolInfoTick(g_sym,tk)) return;
   double stopsDist=(double)SymbolInfoInteger(g_sym,SYMBOL_TRADE_STOPS_LEVEL)*g_point;
   double freezeDist=(double)SymbolInfoInteger(g_sym,SYMBOL_TRADE_FREEZE_LEVEL)*g_point;
   if(!BmxFreezeOk(dir,tk.bid,tk.ask,sl,tp,freezeDist)) return;   // livelli congelati: riprova
   double nsl=xsl,ntp=xtp;
   if(!BmxStopsOk(dir,tk.bid,tk.ask,nsl,0.0,stopsDist))
     {
      bool beyond=(dir>0) ? (tk.bid<=xsl) : (tk.ask>=xsl);
      if(sl==0.0 && beyond)
        {
         string info="";
         Log("PROTEZIONE","#"+IntegerToString((long)ticket)+" senza SL e prezzo oltre lo SL esatto "+Px(xsl)+": chiusura immediata");
         CloseFully(ticket,g_cmtProt,info);
         return;
        }
      nsl=sl;                                  // mantiene la protezione esistente
     }
   if(!BmxStopsOk(dir,tk.bid,tk.ask,0.0,ntp,stopsDist)) ntp=tp;
   if(MathAbs(nsl-sl)<half && MathAbs(ntp-tp)<half) return;
   MqlTradeRequest rq;
   MqlTradeResult rs;
   ZeroMemory(rq);
   ZeroMemory(rs);
   rq.action=TRADE_ACTION_SLTP;
   rq.position=ticket;
   rq.symbol=g_sym;
   rq.sl=nsl;
   rq.tp=ntp;
   rq.magic=(ulong)InpMagic;
   bool ok=OrderSend(rq,rs);
   if(ok && (rs.retcode==TRADE_RETCODE_DONE || rs.retcode==TRADE_RETCODE_NO_CHANGES))
      Log("LIVELLI","#"+IntegerToString((long)ticket)+" prezzo eseguito "+Px(open)+" -> SL "+Px(nsl)+" TP "+Px(ntp));
   else
      Log("LIVELLI","#"+IntegerToString((long)ticket)+" adeguamento non riuscito "+RetcodeText(rs.retcode)+
          ": restano SL "+Px(sl)+" TP "+Px(tp)+", nuovo tentativo");
  }
void OnOurFill(long pid,int dir,string src);
void ManageOurPositions()
  {
   long t[];
   int n=CollectOurPositions(t);
   for(int i=0;i<n;i++)
     {
      ulong tk=(ulong)t[i];
      if(g_ready && PositionSelectByTicket(tk))
        {
         long pid=PositionGetInteger(POSITION_IDENTIFIER);
         if(!g_eng.HasId(pid) && (datetime)PositionGetInteger(POSITION_TIME)>=g_initTime)
            OnOurFill(pid,(PositionGetInteger(POSITION_TYPE)==POSITION_TYPE_BUY) ? 1 : -1,"posizione rilevata");
        }
      EnsureLevels(tk,false);
     }
  }

//+------------------------------------------------------------------+
//| Limite di perdita giornaliera (equity dell'intero conto)         |
//+------------------------------------------------------------------+
string DdPctStr()
  {
   string s=DoubleToString(MaxDailyLossPercent,2);
   while(StringLen(s)>1 && StringGetCharacter(s,StringLen(s)-1)=='0') s=StringSubstr(s,0,StringLen(s)-1);
   if(StringLen(s)>1 && StringGetCharacter(s,StringLen(s)-1)=='.') s=StringSubstr(s,0,StringLen(s)-1);
   return s;
  }
string DdYmdStr(int ymd) { return StringFormat("%04d.%02d.%02d",ymd/10000,(ymd/100)%100,ymd%100); }
string DdSourceStr() { return (g_dd.refSource==BMX_DDSRC_STATE) ? "stato persistente" : "storico del conto"; }
string DdFileName()
  {
   return "BMX_DD_"+SanitizeName(AccountInfoString(ACCOUNT_SERVER))+"_"+IntegerToString(g_login)+"_"+
          SanitizeName(g_sym)+"_"+IntegerToString(InpMagic)+".state";
  }
// stato del limite nella cartella comune dei terminali, distinto per server, conto, simbolo e magic
void DdSave()
  {
   if(!PersistEnabled() || g_login<=0 || g_dd.ymd==0) return;
   string fn=DdFileName();
   string tmp=fn+".tmp";
   int h=FileOpen(tmp,FILE_WRITE|FILE_TXT|FILE_ANSI|FILE_COMMON);
   if(h==INVALID_HANDLE) { Print("[BMX LIMITE_GIORNO] impossibile scrivere ",tmp," err=",GetLastError()); return; }
   FileWriteString(h,"version=1\r\n");
   FileWriteString(h,"server="+AccountInfoString(ACCOUNT_SERVER)+"\r\n");
   FileWriteString(h,"login="+IntegerToString(g_login)+"\r\n");
   FileWriteString(h,"symbol="+g_sym+"\r\n");
   FileWriteString(h,"magic="+IntegerToString(InpMagic)+"\r\n");
   FileWriteString(h,"pct="+DoubleToString(MaxDailyLossPercent,2)+"\r\n");
   FileWriteString(h,"dd="+BmxDdToStr(g_dd)+"\r\n");
   FileWriteString(h,"saved="+FmtT(NowServer())+"\r\n");
   FileClose(h);
   if(!FileMove(tmp,FILE_COMMON,fn,FILE_REWRITE|FILE_COMMON))
      Print("[BMX LIMITE_GIORNO] rinomina fallita err=",GetLastError());
  }
bool DdLoad()
  {
   if(!PersistEnabled() || g_login<=0) return false;
   string fn=DdFileName();
   if(!FileIsExist(fn,FILE_COMMON)) return false;
   int h=FileOpen(fn,FILE_READ|FILE_TXT|FILE_ANSI|FILE_COMMON);
   if(h==INVALID_HANDLE) { Log("LIMITE_GIORNO","file di stato del limite giornaliero non leggibile: "+fn); return false; }
   string server="",login="",sym="",magic="",dd="";
   while(!FileIsEnding(h))
     {
      string line=FileReadString(h);
      int eq=StringFind(line,"=");
      if(eq<=0) continue;
      string k=StringSubstr(line,0,eq);
      string v=BmxTrim(StringSubstr(line,eq+1));
      if(k=="server") server=v;
      else if(k=="login") login=v;
      else if(k=="symbol") sym=v;
      else if(k=="magic") magic=v;
      else if(k=="dd") dd=v;
     }
   FileClose(h);
   if(server!=AccountInfoString(ACCOUNT_SERVER) || login!=IntegerToString(g_login) || sym!=g_sym || magic!=IntegerToString(InpMagic))
     { Log("LIMITE_GIORNO","file di stato del limite di un altro server/conto/simbolo/magic: ignorato"); return false; }
   if(!BmxDdFromStr(dd,g_dd)) { g_dd.Clear(); Log("LIMITE_GIORNO","file di stato del limite giornaliero non valido: ignorato"); return false; }
   return true;
  }
// movimenti del conto dalla mezzanotte di Roma: effetto sul balance e flussi non di trading
bool DdLoadAccountMoves(datetime fromSrv,string &why)
  {
   BmxBdClear();
   g_ddCorrection=false;
   if(!HistorySelect(fromSrv,NowServer()+86400)) { why="storico del conto non disponibile"; return false; }
   int total=HistoryDealsTotal();
   for(int i=0;i<total;i++)
     {
      ulong d=HistoryDealGetTicket(i);
      if(d==0) continue;
      datetime t=(datetime)HistoryDealGetInteger(d,DEAL_TIME);
      long type=HistoryDealGetInteger(d,DEAL_TYPE);
      double profit=HistoryDealGetDouble(d,DEAL_PROFIT);
      double eff=profit+HistoryDealGetDouble(d,DEAL_COMMISSION)+HistoryDealGetDouble(d,DEAL_SWAP)+HistoryDealGetDouble(d,DEAL_FEE);
      double flow=0.0;
      if(type==DEAL_TYPE_CREDIT) { eff=0.0; flow=profit; }                       // il credito cambia l'equity, non il balance
      else if(type==DEAL_TYPE_BALANCE || type==DEAL_TYPE_BONUS) flow=profit;     // depositi/prelievi: non sono trading
      if(type==DEAL_TYPE_CORRECTION && t>=fromSrv) g_ddCorrection=true;          // v3: rettifica del broker da segnalare
      if(!BmxBdAdd(t,eff,flow)) { why="troppi movimenti nel giorno per la ricostruzione"; return false; }
     }
   return true;
  }
string DdStatusStr()
  {
   string st=g_dd.locked ? "ATTIVO (scattato "+FmtSrvRome(g_dd.lockSrv)+")" : (g_dd.refValid ? "inattivo" : "INGRESSI SOSPESI (riferimento mancante)");
   if(g_dd.liqPending) st+=", liquidazione in corso";
   string s="data Roma "+DdYmdStr(g_dd.ymd)+", ";
   if(g_dd.refValid)
     {
      s+="balance di riferimento "+DoubleToString(g_dd.refBalance,2)+" ("+DdSourceStr()+"), limite "+DdPctStr()+"%, soglia "+
         DoubleToString(BmxDdThreshold(g_dd.refBalance,MaxDailyLossPercent,g_dd.flow),2);
      if(MathAbs(g_dd.flow)>=0.005) s+=" (inclusi depositi/prelievi del giorno "+DoubleToString(g_dd.flow,2)+")";
     }
   else s+="balance di riferimento non disponibile, limite "+DdPctStr()+"%";
   return s+", blocco: "+st;
  }
void DdLogStatus(string ctx) { Log("LIMITE_GIORNO",ctx+": "+DdStatusStr()); }
string DdBlockReason()
  {
   if(g_dd.locked)     return "limite di perdita giornaliera "+DdPctStr()+"% scattato "+FmtSrvRome(g_dd.lockSrv)+": nessun nuovo ingresso fino alla conferma del reset FTMO";
   if(g_dd.liqPending) return "liquidazione per limite giornaliero ancora incompleta: ingressi bloccati finche' non termina";
   if(!g_dd.refValid)  return "riferimento di inizio giorno non disponibile ("+(g_ddLastWhy=="" ? "in ricostruzione" : g_ddLastWhy)+"): ingressi sospesi";
   string vw="";
   if(V3RiskBlocked(vw)) return vw;             // v3: blocco per conto oltre la mezzanotte, fino alla conferma FTMO
   return "";
  }
bool DdEnsureRef(bool force)
  {
   if(g_dd.refValid) return true;
   datetime now=NowServer();
   if(!force && g_ddLastRefTry>0 && now-g_ddLastRefTry<10) return false;
   g_ddLastRefTry=now;
   string why="";
   double ref=0.0,flow=0.0;
   if(g_login<=0) why="conto non identificato";
   else if(!g_isTester && !TerminalInfoInteger(TERMINAL_CONNECTED)) why="terminale non connesso: storico del conto non verificabile";
   else
     {
      datetime ds=BmxRomeDayStartSrv(g_dd.ymd);
      if(DdLoadAccountMoves(ds,why))
        {
         if(BmxDdFromHistory(AccountInfoDouble(ACCOUNT_BALANCE),ds,ref,flow))
           {
            BmxDdSetRef(g_dd,ref,flow,BMX_DDSRC_HISTORY);
            g_ddLastWhy="";
            g_ddLastFlowCalc=now;
            DdSave();
            DdLogStatus("riferimento giornaliero dallo storico (mezzanotte di Roma = "+FmtTm(ds)+" srv)");
            return true;
           }
         why="balance di inizio giorno ricostruito non valido ("+DoubleToString(ref,2)+")";
        }
     }
   if(why!=g_ddLastWhy)
     {
      g_ddLastWhy=why;
      Log("LIMITE_GIORNO","riferimento di inizio giorno "+DdYmdStr(g_dd.ymd)+" non disponibile: "+why+
          ". Nuovi ingressi SOSPESI, nuovo tentativo ogni 10 s");
     }
   return false;
  }
// depositi/prelievi/crediti del giorno: neutralizzati nella soglia
void DdRefreshFlow(bool force)
  {
   if(!g_dd.refValid) return;
   datetime now=NowServer();
   if(!force && now-g_ddLastFlowCalc<60) return;
   g_ddLastFlowCalc=now;
   string why="";
   datetime ds=BmxRomeDayStartSrv(g_dd.ymd);
   if(!DdLoadAccountMoves(ds,why)) return;
   double ref=0.0,flow=0.0;
   BmxDdFromHistory(AccountInfoDouble(ACCOUNT_BALANCE),ds,ref,flow);
   if(MathAbs(flow-g_dd.flow)<0.005) return;
   double old=g_dd.flow;
   g_dd.flow=flow;
   DdSave();
   Log("LIMITE_GIORNO","depositi/prelievi/crediti del giorno "+DoubleToString(flow,2)+" (prima "+DoubleToString(old,2)+
       ") neutralizzati: nuova soglia "+DoubleToString(BmxDdThreshold(g_dd.refBalance,MaxDailyLossPercent,g_dd.flow),2));
  }
bool OurExposure()
  {
   long t[];
   if(CollectOurPositions(t)>0) return true;
   return OurOrdersInFlight();                 // ordini del bot sul simbolo (a mercato in transito o pendenti)
  }
string OurTicketsStr()
  {
   long t[];
   int n=CollectOurPositions(t);
   string s="";
   for(int i=0;i<n;i++)
     {
      if(!PositionSelectByTicket((ulong)t[i])) continue;
      if(s!="") s+=", ";
      s+="#"+IntegerToString(t[i])+((PositionGetInteger(POSITION_TYPE)==POSITION_TYPE_BUY) ? " BUY " : " SELL ")+
         DoubleToString(PositionGetDouble(POSITION_VOLUME),2)+" lotti (flottante "+DoubleToString(PositionGetDouble(POSITION_PROFIT),2)+")";
     }
   for(int i=OrdersTotal()-1;i>=0;i--)
     {
      ulong o=OrderGetTicket(i);
      if(o==0 || OrderGetString(ORDER_SYMBOL)!=g_sym || OrderGetInteger(ORDER_MAGIC)!=InpMagic) continue;
      if(s!="") s+=", ";
      s+="ordine #"+IntegerToString((long)o);
     }
   return (s=="") ? "nessuna posizione del bot" : s;
  }
bool CloseOrderInFlight(long pid)
  {
   for(int i=OrdersTotal()-1;i>=0;i--)
     {
      ulong o=OrderGetTicket(i);
      if(o==0) continue;
      if(OrderGetInteger(ORDER_POSITION_ID)==pid) return true;
     }
   return false;
  }
void DdWaitLog(ulong tk,string why)
  {
   for(int i=0;i<ArraySize(g_ddWaitTk);i++)
      if(g_ddWaitTk[i]==(long)tk)
        {
         if(g_ddWaitWhy[i]==why) return;
         g_ddWaitWhy[i]=why;
         Log("LIQUIDAZIONE_DD","#"+IntegerToString((long)tk)+": "+why);
         return;
        }
   int n=ArraySize(g_ddWaitTk);
   ArrayResize(g_ddWaitTk,n+1);
   ArrayResize(g_ddWaitWhy,n+1);
   g_ddWaitTk[n]=(long)tk;
   g_ddWaitWhy[n]=why;
   Log("LIQUIDAZIONE_DD","#"+IntegerToString((long)tk)+": "+why);
  }
// chiude per ticket SOLO le posizioni del bot (simbolo + magic); manuali e altri EA restano intatti
void DailyLossLiquidate(bool force)
  {
   if(!g_isLeader) return;                     // con piu' istanze chiude solo quella che detiene il lock
   datetime now=NowServer();
   if(!force && g_ddLiqLastTry>0 && now-g_ddLiqLastTry<InpLiquidationRetrySec) return;
   g_ddLiqLastTry=now;
   long t[];
   int n=CollectOurPositions(t);
   bool changed=false;
   for(int i=0;i<n;i++)
     {
      ulong tk=(ulong)t[i];
      if(!PositionSelectByTicket(tk)) continue;
      long pid=PositionGetInteger(POSITION_IDENTIFIER);
      double vol=PositionGetDouble(POSITION_VOLUME);
      if(!ListHas(g_ddPos,pid)) { ListAdd(g_ddPos,pid,500); changed=true; }
      if(CloseOrderInFlight(pid)) { DdWaitLog(tk,"chiusura gia' in transito: attendo l'esito senza duplicare la richiesta"); continue; }
      string why="";
      if(!TradeTechReady(g_sym,true,why)) { DdWaitLog(tk,"in attesa: "+why+" (ritento appena possibile)"); continue; }
      MqlTradeResult res;
      string info="";
      int rc=ClosePositionTicket(tk,g_cmtDD,res,info);
      if(rc==1)
        {
         if(!PositionSelectByTicket(tk))
            Log("LIQUIDAZIONE_DD","#"+IntegerToString((long)tk)+" "+DoubleToString(vol,2)+" lotti chiusa a "+Px(res.price)+
                " ("+info+", causa "+g_ddCause+")");
         else if(PositionGetDouble(POSITION_VOLUME)<vol-1e-8)
            DdWaitLog(tk,"chiusura parziale: eseguiti "+DoubleToString(res.volume,2)+", residuo "+
                      DoubleToString(PositionGetDouble(POSITION_VOLUME),2)+" lotti, ritento");
         else
            DdWaitLog(tk,"chiusura inviata ("+info+"), in attesa di conferma");
        }
      else if(rc==-1) DdWaitLog(tk,"esito incerto ("+info+"): verifico al prossimo ciclo");
      else            DdWaitLog(tk,"chiusura rifiutata: "+info+" (ritento tra "+IntegerToString(InpLiquidationRetrySec)+" s)");
     }
   // ordini pendenti del bot: cancellati (gli ordini a mercato in transito si prendono in carico quando eseguiti)
   for(int i=OrdersTotal()-1;i>=0;i--)
     {
      ulong o=OrderGetTicket(i);
      if(o==0) continue;
      if(OrderGetString(ORDER_SYMBOL)!=g_sym || OrderGetInteger(ORDER_MAGIC)!=InpMagic) continue;
      long ot=OrderGetInteger(ORDER_TYPE);
      if(ot==ORDER_TYPE_BUY || ot==ORDER_TYPE_SELL) continue;
      MqlTradeRequest rq;
      MqlTradeResult rs;
      ZeroMemory(rq);
      ZeroMemory(rs);
      rq.action=TRADE_ACTION_REMOVE;
      rq.order=o;
      bool ok=OrderSend(rq,rs);
      if(ok && rs.retcode==TRADE_RETCODE_DONE) Log("LIQUIDAZIONE_DD","ordine pendente #"+IntegerToString((long)o)+" cancellato (causa "+g_ddCause+")");
      else DdWaitLog(o,"cancellazione dell'ordine pendente non riuscita: "+RetcodeText(rs.retcode)+" (ritento)");
     }
   if(changed) SaveState();
  }
// controllo completo: cambio giorno, riferimento, scatto, liquidazione. Chiamato da avvio, tick, timer,
// transazioni e subito prima di ogni invio che apre esposizione.
void DailyLossModule()
  {
   datetime now=NowServer();
   int today=BmxYmd(BmxServerToRome(now));
   bool hadBlock=(g_dd.locked || g_dd.liqPending);
   if(BmxDdRoll(g_dd,today))
     {
      g_ddLastWhy="";
      g_ddLastRefTry=0;
      g_ddLiqLastTry=0;
      ArrayResize(g_ddWaitTk,0);
      ArrayResize(g_ddWaitWhy,0);
      bool v3Await=V3RiskAwaiting();
      if(hadBlock || v3Await)
        {
         g_tradeFrom=now;                        // si riparte soltanto da segnali nuovi
         if(g_pendActive) { Log("LIMITE_GIORNO","segnale "+DirStr(g_pendDir)+" in attesa scartato al cambio giorno"); g_pendActive=false; }
        }
      string rollMsg="";
      if(v3Await) rollMsg=": nuovo riferimento contabile; blocco MANTENUTO — ATTESA RESET FTMO (scatto #"+IntegerToString(g_risk.tripId)+" del "+DdYmdStr(g_risk.tripDay)+")";
      else if(hadBlock) rollMsg=": blocco del giorno precedente rimosso";
      Log("LIMITE_GIORNO","nuovo giorno di Roma "+DdYmdStr(today)+rollMsg+
          (g_dd.liqPending ? "; liquidazione precedente ancora incompleta: ingressi bloccati finche' non termina" : ""));
      DdSave();
      DdEnsureRef(true);
     }
   else if(!g_dd.refValid) DdEnsureRef(false);
   if(g_dd.refValid) DdRefreshFlow(false);
   V3RiskSyncDay();                            // v3: nuovo riferimento a mezzanotte senza togliere il blocco
   double eq=AccountInfoDouble(ACCOUNT_EQUITY);
   bool dataOk=(eq>0.0 && (g_isTester || (bool)TerminalInfoInteger(TERMINAL_CONNECTED)));
   if(dataOk && BmxDdEvaluate(g_dd,MaxDailyLossPercent,eq,now))
     {
      DdSave();                                  // il blocco e' persistito PRIMA di inviare qualsiasi chiusura
      V3OnInternalTrip(eq,g_dd.lockThreshold);   // v3: blocco per conto (file comune + latch GV) fino alla conferma FTMO
      if(g_pendActive) { Log("LIMITE_GIORNO","segnale "+DirStr(g_pendDir)+" in attesa invalidato dal limite giornaliero"); g_pendActive=false; }
      double loss=BmxDdLoss(g_dd,eq);
      double lossPct=(g_dd.refBalance>0.0) ? loss/g_dd.refBalance*100.0 : 0.0;
      Log("LIMITE_GIORNO","SCATTO "+g_ddCause+": equity "+DoubleToString(eq,2)+" <= soglia "+DoubleToString(g_dd.lockThreshold,2)+
          " (balance di riferimento "+DoubleToString(g_dd.refBalance,2)+", flussi "+DoubleToString(g_dd.flow,2)+
          "); perdita giornaliera "+DoubleToString(loss,2)+" = "+DoubleToString(lossPct,2)+
          "%. Blocco ingressi fino alla conferma del reset FTMO (Account MetriX), anche dopo mezzanotte o riavvio. Da chiudere: "+OurTicketsStr());
      DailyLossLiquidate(true);
     }
   bool exp=OurExposure();
   bool v3Blk=V3RiskAwaiting();
   if((g_dd.locked || v3Blk) && exp && !g_dd.liqPending)
     {
      Log("LIMITE_GIORNO","esposizione del bot comparsa durante il blocco: "+OurTicketsStr()+" -> presa in carico per la chiusura");
      g_dd.liqPending=true;                      // v3: vale anche dopo mezzanotte finche' si attende il reset FTMO
      DdSave();
     }
   bool wasPending=g_dd.liqPending;
   if(BmxDdExposure(g_dd,exp))
     {
      Log("LIMITE_GIORNO","liquidazione "+g_ddCause+" completata: nessuna posizione o ordine del bot su "+g_sym+
          ((g_dd.locked || v3Blk) ? "; nuovi ingressi bloccati fino alla conferma del reset FTMO" : "; ingressi di nuovo consentiti, solo da segnali nuovi"));
      if(!g_dd.locked && !v3Blk) g_tradeFrom=now;
      DdSave();
      SaveState();
     }
   else if(g_dd.liqPending!=wasPending) DdSave();
   V3RiskSyncLiq();
   if(g_dd.liqPending && exp) DailyLossLiquidate(false);
  }
bool DdOpeningAllowed(string &why)
  {
   DailyLossModule();                          // controllo fresco subito prima dell'invio
   if(BmxDdEntriesAllowed(g_dd) && !V3RiskBlocked(why)) return true;
   why=DdBlockReason();
   return false;
  }
// avvio/riavvio: stato persistente del conto, altrimenti ricostruzione dallo storico
void DdInit()
  {
   g_dd.Clear();
   g_ddLastWhy="";
   g_ddLastRefTry=0;
   g_ddLastFlowCalc=0;
   g_ddLiqLastTry=0;
   ArrayResize(g_ddWaitTk,0);
   ArrayResize(g_ddWaitWhy,0);
   datetime now=NowServer();
   int today=BmxYmd(BmxServerToRome(now));
   bool loaded=DdLoad();
   if(loaded && g_dd.ymd!=today)
     {
      Log("LIMITE_GIORNO","stato del "+DdYmdStr(g_dd.ymd)+" ricaricato: giorno concluso"+
          (g_dd.liqPending ? ", liquidazione ancora incompleta da completare prima di nuovi ingressi" : ""));
      BmxDdRoll(g_dd,today);
     }
   if(!loaded) g_dd.ymd=today;
   if(loaded && g_dd.refValid)
     {
      g_dd.refSource=BMX_DDSRC_STATE;
      string why="";
      double ref=0.0,flow=0.0;
      datetime ds=BmxRomeDayStartSrv(g_dd.ymd);
      if((g_isTester || (bool)TerminalInfoInteger(TERMINAL_CONNECTED)) && DdLoadAccountMoves(ds,why) &&
         BmxDdFromHistory(AccountInfoDouble(ACCOUNT_BALANCE),ds,ref,flow))
        {
         g_dd.flow=flow;
         g_ddLastFlowCalc=now;
         if(MathAbs(ref-g_dd.refBalance)>=0.01)
            Log("LIMITE_GIORNO","ATTENZIONE: riferimento salvato "+DoubleToString(g_dd.refBalance,2)+" diverso da quello dello storico "+
                DoubleToString(ref,2)+": si mantiene il valore salvato");
        }
      DdLogStatus("avvio, riferimento ripreso dallo stato persistente");
      return;
     }
   if(!DdEnsureRef(true)) DdLogStatus("avvio");
  }

//+------------------------------------------------------------------+
//| v3: moduli integrati nella base 1.03                             |
//| profilo SL/TP per posizione, quota Londra, ER/HOLD, WaveTrend,   |
//| blocco -4% per conto fino al reset FTMO, decisione unica,        |
//| pannello Summary. La logica di segnale resta quella della 1.03.  |
//+------------------------------------------------------------------+
double V3SlPips(int prof) { return (prof==BV3_PROFILE_LONDON) ? InpLondonSLPips : InpSLPips; }
double V3TpPips(int prof) { return (prof==BV3_PROFILE_LONDON) ? InpLondonTPPips : InpTPPips; }
double V3SlDist(int prof) { return (prof==BV3_PROFILE_LONDON) ? InpLondonSLPips*InpPipSize : g_slDist; }
double V3TpDist(int prof) { return (prof==BV3_PROFILE_LONDON) ? InpLondonTPPips*InpPipSize : g_tpDist; }

datetime V3NowUtc()    { return BmxServerToUtc(NowServer()); }
datetime V3RomeNow()   { return BmxServerToRome(NowServer()); }
int      V3TodayRome() { return BmxYmd(V3RomeNow()); }
bool     V3Persist()   { return (!g_isTester || InpPersistInTester); }
string   V3Scope()     { return (g_isTester ? "T" : "")+IntegerToString(g_login); }
string   V3YmdStr(int ymd) { return (ymd<=0) ? "-" : DdYmdStr(ymd); }
string   V3UtcRomeStr(datetime u) { return (u<=0) ? "-" : BV3_FmtTime(BmxUtcToRome(u))+" Roma"; }
string   V3Money(double v) { return DoubleToString(v,2); }

int V3ParseYmd(string s)
  {
   s=BmxTrim(s);
   if(StringLen(s)!=10) return 0;
   datetime t=StringToTime(s);
   if(t<=0) return 0;
   int y=BmxYmd(t);
   string back=StringFormat("%04d.%02d.%02d",y/10000,(y/100)%100,y%100);
   return (back==s) ? y : 0;
  }

//--- profilo SL/TP fissato all'ingresso (immutabile per tutta la vita della posizione)
int V3ProfIndex(long pid)
  {
   for(int i=0;i<ArraySize(g_profPid);i++) if(g_profPid[i]==pid) return i;
   return -1;
  }
void V3SetPosProfile(long pid,int prof)
  {
   if(pid<=0 || prof<BV3_PROFILE_ORDINARY || prof>BV3_PROFILE_LEGACY) return;
   if(V3ProfIndex(pid)>=0) return;                 // prima registrazione: non si modifica piu'
   int n=ArraySize(g_profPid);
   if(n>=500) { ArrayRemove(g_profPid,0,1); ArrayRemove(g_profVal,0,1); n=ArraySize(g_profPid); }
   ArrayResize(g_profPid,n+1);
   ArrayResize(g_profVal,n+1);
   g_profPid[n]=pid;
   g_profVal[n]=prof;
   SaveState();
  }
int V3PositionProfile(long pid,string comment)
  {
   int i=V3ProfIndex(pid);
   if(i>=0) return g_profVal[i];
   int sd=0;
   datetime cl=0;
   int p=BV3_ParseEntryComment(comment,g_cmtEntry,sd,cl);
   if(p<0) p=BV3_PROFILE_LEGACY;                   // commento non riconoscibile: livelli esistenti conservati
   V3SetPosProfile(pid,p);
   return p;
  }
string V3ProfilesToStr()
  {
   string s="";
   for(int i=0;i<ArraySize(g_profPid);i++)
     {
      if(i>0) s+=",";
      s+=IntegerToString(g_profPid[i])+":"+IntegerToString(g_profVal[i]);
     }
   return s;
  }
void V3ProfilesFromStr(string s)
  {
   ArrayResize(g_profPid,0);
   ArrayResize(g_profVal,0);
   if(BmxTrim(s)=="") return;
   string it[];
   int n=StringSplit(s,',',it);
   for(int i=0;i<n;i++)
     {
      string kv[];
      if(StringSplit(it[i],':',kv)!=2) continue;
      long pid=StringToInteger(kv[0]);
      int pv=(int)StringToInteger(kv[1]);
      if(pid<=0 || pv<BV3_PROFILE_ORDINARY || pv>BV3_PROFILE_LEGACY || V3ProfIndex(pid)>=0) continue;
      int k=ArraySize(g_profPid);
      ArrayResize(g_profPid,k+1);
      ArrayResize(g_profVal,k+1);
      g_profPid[k]=pid;
      g_profVal[k]=pv;
     }
  }

//--- profilo del conto FTMO
string V3StageName()
  {
   string ph=InpProfilePhase;
   StringToLower(ph);
   return ph;
  }
void V3BuildProfile()
  {
   g_prof.login=InpProfileLogin;
   g_prof.simulated=InpProfileSimulated;
   if(g_isTester && InpProfileSimulated) g_prof.login=g_login;   // profilo simulato: vale per il conto del Tester
   g_prof.plan=InpProfilePlan;
   g_prof.phase=InpProfilePhase;
   g_prof.currency=InpProfileCurrency;
   g_prof.initialCapital=InpProfileInitialCapital;
   g_prof.dailyLossPct=InpProfileDailyLossPct;
   g_prof.maxLossPct=InpProfileMaxLossPct;
   g_prof.targetPct=InpProfileTargetPct;
   g_prof.minDays=InpProfileMinDays;
   g_prof.phaseStartDay=V3ParseYmd(InpProfilePhaseStart);
  }
string V3ProfileStr()
  {
   if(g_prof.login<=0) return "NON IMPOSTATO (InpProfileLogin=0): ingressi bloccati";
   string s=g_prof.plan+" "+g_prof.phase+" "+DoubleToString(g_prof.initialCapital,0)+" "+g_prof.currency+
            " (MDL "+DoubleToString(g_prof.dailyLossPct,1)+"%, ML "+DoubleToString(g_prof.maxLossPct,1)+"%, target "+
            DoubleToString(g_prof.targetPct,1)+"%, giorni "+IntegerToString(g_prof.minDays)+")";
   if(g_prof.simulated) s+=" SIMULATO";
   if(g_prof.login!=g_login && !(g_isTester && g_prof.simulated)) s+=" — login del profilo diverso dal conto: ingressi bloccati";
   return s;
  }

//--- stato di rischio per conto (Common\Files + latch GlobalVariable)
bool V3RiskAwaiting() { return (g_risk.tripped || g_risk.awaitingFtmo); }
void V3DropPending(string why)
  {
   if(!g_pendActive) return;
   Log("BLOCCO","segnale "+DirStr(g_pendDir)+" della barra "+FmtSrvRome(g_pendBarTime)+" scartato: "+why);
   g_pendActive=false;
  }
void V3RiskMergeExternal(bool logChange)
  {
   if(!V3Persist()) return;
   long before=g_risk.tripId;
   bool wasAwait=V3RiskAwaiting();
   BV3_RiskState d;
   if(BV3_ReadRisk(V3Scope(),g_login,d)) BV3_RiskMerge(g_risk,d);
   long gt=0,gc=0;
   BV3_ReadLatch(V3Scope(),gt,gc);
   BV3_RiskAdoptLatch(g_risk,gt,gc);
   BV3_AdoptFtmoLatch(V3Scope(),g_risk);
   if(!logChange) return;
   if(g_risk.tripId>before && V3RiskAwaiting())
     {
      Log("STOP_V3","scatto #"+IntegerToString(g_risk.tripId)+" del "+V3YmdStr(g_risk.tripDay)+
          " registrato da un'altra istanza sullo stesso conto: ingressi bloccati fino alla conferma del reset FTMO");
      V3DropPending("scatto -4% registrato da un'altra istanza");
     }
   else if(wasAwait && !V3RiskAwaiting())
      Log("RESET_FTMO","conferma del reset per lo scatto #"+IntegerToString(g_risk.tripId)+" registrata da un'altra istanza: "+g_risk.lastFtmoResult);
  }
void V3RiskSave()
  {
   if(!V3Persist()) return;
   V3RiskMergeExternal(false);                     // mai sovrascrivere uno scatto piu' recente di un'altra istanza
   if(!BV3_SaveRisk(V3Scope(),g_risk))
      BV3_LogOnce("v3risksave","[BMX "+BV3_VARIANT_NAME+"] ATTENZIONE: file di rischio non scritto in Common\\Files (err "+
                  IntegerToString(GetLastError())+"); latch GlobalVariable aggiornati");
  }
void V3RiskLoad()
  {
   BV3_RiskInit(g_risk,g_login);
   if(!V3Persist()) { Log("STOP_V3","Strategy Tester senza persistenza: stato di rischio della sola sessione di test"); return; }
   bool ok=BV3_LoadRisk(V3Scope(),g_login,g_risk);
   Log("STOP_V3",ok ? "stato di rischio del conto ripreso da Common\\Files (file + latch GV)"
                    : "nessun file di rischio del conto: latch GV "+(g_risk.tripId>0 ? "presenti (scatto #"+IntegerToString(g_risk.tripId)+")" : "assenti"));
  }
void V3RiskRefresh()
  {
   datetime now=NowServer();
   if(g_riskLastRefresh>0 && now-g_riskLastRefresh<2) return;
   g_riskLastRefresh=now;
   V3RiskMergeExternal(true);
  }
bool V3RiskBlocked(string &why)
  {
   why="";
   if(g_risk.ftmoBlocked)
     {
      why="STATO FTMO non operativo: "+g_risk.ftmoBlockedWhy+" (nessun ingresso nella fase)";
      return true;
     }
   if(V3RiskAwaiting())
     {
      why="stop -"+DdPctStr()+"% del "+V3YmdStr(g_risk.tripDay)+" (scatto #"+IntegerToString(g_risk.tripId)+"): ATTESA RESET FTMO"+
          (g_risk.lastFtmoResult!="" ? " — "+g_risk.lastFtmoResult : "");
      return true;
     }
   return false;
  }
// Scatto del modulo 1.03 (autorita' dello stop interno): blocco per conto, persistito PRIMA della liquidazione
void V3OnInternalTrip(double eq,double thr)
  {
   V3RiskMergeExternal(false);
   int today=V3TodayRome();
   if(V3RiskAwaiting() && g_risk.tripDay==today)
     {
      g_risk.liquidationPending=true;
      V3RiskSave();
      Log("STOP_V3","scatto del "+V3YmdStr(today)+" gia' registrato sul conto (#"+IntegerToString(g_risk.tripId)+"): blocco confermato");
      return;
     }
   BV3_RegisterTrip(g_risk,V3NowUtc(),today,eq,thr);
   if(g_dd.refValid) { g_risk.day=g_dd.ymd; g_risk.dayStartBalance=g_dd.refBalance; g_risk.netFlows=g_dd.flow; }
   V3RiskSave();
   Log("STOP_V3","scatto #"+IntegerToString(g_risk.tripId)+" registrato per il conto (equity "+V3Money(eq)+" <= soglia "+V3Money(thr)+
       "): blocco persistente (Common\\Files + latch GV) mantenuto a riavvio, mezzanotte e recupero dell'equity, "+
       "fino alla conferma del reset FTMO (Today's permitted loss da Account MetriX)");
  }
// stato 1.03 del giorno gia' bloccato ma nessuno scatto v3 registrato (passaggio 1.03 -> v3 a meta' giornata)
void V3AdoptDdLock()
  {
   int today=V3TodayRome();
   if(!g_dd.locked || g_dd.ymd!=today) return;
   if(V3RiskAwaiting() && g_risk.tripDay==today) return;
   datetime lockUtc=BmxServerToUtc((g_dd.lockSrv>0) ? g_dd.lockSrv : NowServer());
   BV3_RegisterTrip(g_risk,lockUtc,today,g_dd.lockEquity,g_dd.lockThreshold);
   g_risk.liquidationPending=(g_dd.liqPending || OurExposure());
   if(g_dd.refValid) { g_risk.day=g_dd.ymd; g_risk.dayStartBalance=g_dd.refBalance; g_risk.netFlows=g_dd.flow; }
   V3RiskSave();
   Log("STOP_V3","limite giornaliero gia' scattato oggi nello stato 1.03 ("+FmtSrvRome(g_dd.lockSrv)+"): registrato come scatto #"+
       IntegerToString(g_risk.tripId)+", blocco fino alla conferma del reset FTMO");
  }
void V3EvalEquityPath()
  {
   int today=V3TodayRome();
   if(g_isTester) { g_risk.pathUnknown=false; return; }
   if(InpEquityPathAckDay>0 && InpEquityPathAckDay==today)
     {
      if(g_risk.pathUnknown) Log("EQUITY","percorso di equity di oggi dichiarato verificato su MetriX (InpEquityPathAckDay)");
      g_risk.pathUnknown=false;
      return;
     }
   if(g_risk.pathUnknown) return;                   // persistente per il giorno
   if(!BV3_EquityPathKnown(g_risk,today,BmxRomeDayStartSrv(today),V3NowUtc(),NowServer(),InpEquityGapMaxSec,InpEquityPathAckDay))
     {
      g_risk.pathUnknown=true;
      Log("EQUITY","percorso di equity di oggi non ricostruibile (EA non attivo con esposizione o operativita' durante il buco): "+
          "NON VERIFICABILE fino a verifica su MetriX (InpEquityPathAckDay="+IntegerToString(today)+") o al nuovo giorno");
      V3RiskSave();
     }
  }
// mezzanotte di Roma: nuovo riferimento contabile, il blocco resta finche' FTMO non conferma
void V3RiskSyncDay()
  {
   if(!g_dd.refValid) return;
   if(g_risk.day!=g_dd.ymd)
     {
      bool aw=V3RiskAwaiting();
      BV3_RiskRollover(g_risk,g_dd.ymd,g_dd.refBalance,g_dd.flow);
      V3EvalEquityPath();
      V3RiskSave();
      if(aw)
         Log("STOP_V3","giorno "+V3YmdStr(g_dd.ymd)+": nuovo riferimento "+V3Money(g_dd.refBalance)+", blocco dello scatto #"+
             IntegerToString(g_risk.tripId)+" del "+V3YmdStr(g_risk.tripDay)+" MANTENUTO fino alla conferma del reset FTMO");
      return;
     }
   g_risk.dayStartBalance=g_dd.refBalance;
   g_risk.netFlows=g_dd.flow;
  }
void V3RiskSyncLiq()
  {
   if(!V3RiskAwaiting()) return;
   bool want=(g_dd.liqPending || OurExposure());
   if(g_risk.liquidationPending==want) return;
   g_risk.liquidationPending=want;
   V3RiskSave();
   if(!want) Log("STOP_V3","liquidazione del bot completata: per lo sblocco serve la conferma del reset FTMO");
  }

//--- verifica del reset FTMO (snapshot scritto dal servizio; mai sul percorso del tick)
bool V3TesterSnapshot(BV3_FtmoSnapshot &s)
  {
   BV3_SnapshotInit(s);
   if(!(g_isTester && g_prof.simulated && InpTesterSimulateFtmo)) return false;
   datetime nu=V3NowUtc();
   double eq=AccountInfoDouble(ACCOUNT_EQUITY);
   s.fetched=true; s.fetchedUtc=nu; s.parsed=true; s.login=g_prof.login;
   s.stage=V3StageName(); s.productLine=(g_prof.plan=="2-Step") ? "two_step" : ""; s.status="active"; s.dataUtc=nu;
   s.hasEquity=true; s.equity=eq;
   s.hasInitial=true; s.initial=g_prof.initialCapital;
   if(g_dd.refValid && g_dd.ymd==V3TodayRome())
     {
      double lvl=g_dd.refBalance-g_prof.initialCapital*g_prof.dailyLossPct/100.0;
      s.hasTpl=true; s.tpl=NormalizeDouble(eq-lvl,2); s.tplCcy=g_prof.currency;
      s.hasMinTodayEq=true; s.minTodayEq=lvl;
     }
   double tot=BV3_FtmoTotalThreshold(g_prof);
   s.hasMpl=true; s.mpl=NormalizeDouble(eq-tot,2);
   s.hasMinAccEq=true; s.minAccEq=tot;
   return true;
  }
void V3ResetResultInit(BV3_ResetResult &rr,string why)
  {
   rr.confirmed=false; rr.permanentBlock=false; rr.verifiedDay=0; rr.tplUsed=0.0; rr.why=why;
  }
void V3FtmoCheck(bool force)
  {
   datetime nu=V3NowUtc();
   if(!force && g_ftmoLastCheck>0 && nu-g_ftmoLastCheck<InpFtmoCheckSec) return;
   g_ftmoLastCheck=nu;
   BV3_FtmoSnapshot s;
   bool have=false;
   if(g_isTester) have=V3TesterSnapshot(s);
   else if(g_prof.login>0) have=BV3_LoadSnapshot(g_prof.login,s);
   if(!have) BV3_SnapshotInit(s);
   g_snap=s;
   g_snapHave=have;
   //--- stato ufficiale vs profilo locale (solo dati recenti dello stesso conto)
   bool fresh=(have && s.fetched && s.parsed && (InpFtmoMaxDataAgeMin<=0 || nu-s.fetchedUtc<=(long)InpFtmoMaxDataAgeMin*60));
   string sw="";
   int sv=have ? BV3_SnapshotVsProfile(s,g_prof,sw) : 3;
   if(fresh && sv==1 && !g_risk.ftmoBlocked)
     {
      g_risk.ftmoBlocked=true;
      g_risk.ftmoBlockedWhy=sw;
      V3RiskSave();
      Log("STATO_FTMO","stato ufficiale non operativo ("+sw+"): nessun ingresso nella fase");
     }
   bool mm=(fresh && sv==2);
   string mmWhy=mm ? sw : "";
   if(mm!=g_profMismatch || mmWhy!=g_profMismatchWhy)
     {
      g_profMismatch=mm;
      g_profMismatchWhy=mmWhy;
      Log("STATO_FTMO",mm ? "profilo locale incoerente con MetriX: "+mmWhy+" -> NON VERIFICABILE" : "profilo locale coerente con i dati MetriX");
     }
   if(!V3RiskAwaiting()) return;
   //--- reset dopo lo stop -4%: solo dati dello stesso conto/fase, successivi allo scatto, del giorno FTMO corrente
   int today=V3TodayRome();
   bool refOk=(g_dd.refValid && g_dd.ymd==today);
   BV3_ResetInput in;
   in.expectedLogin=g_prof.login;
   in.expectedStage=V3StageName();
   in.tripId=g_risk.tripId;
   in.tripUtc=g_risk.tripUtc;
   in.tripFtmoDay=g_risk.tripDay;
   in.nowUtc=nu;
   in.maxAgeSec=InpFtmoMaxDataAgeMin*60;
   in.mt5MidnightBalance=refOk ? g_dd.refBalance : 0.0;
   in.mt5Equity=AccountInfoDouble(ACCOUNT_EQUITY);
   in.mt5Flat=(PositionsTotal()==0 && OrdersTotal()==0);
   in.initialCapital=g_prof.initialCapital;
   in.dailyLossPct=g_prof.dailyLossPct;
   in.tolerance=InpFtmoTolerance;
   in.acceptDerived=FtmoAcceptDerivedPermittedLoss;
   in.liquidationDone=(!g_dd.liqPending && !OurExposure());
   BV3_ResetResult rr;
   if(g_prof.login<=0) V3ResetResultInit(rr,"profilo conto non impostato");
   else if(!have) V3ResetResultInit(rr,g_isTester ? "Tester: dati FTMO simulati non abilitati (InpProfileSimulated/InpTesterSimulateFtmo)"
                                                  : "snapshot MetriX assente (servizio di lettura non attivo)");
   else if(!refOk) V3ResetResultInit(rr,"riferimento MT5 del giorno corrente non disponibile");
   else BV3_CheckFtmoReset(s,in,rr);
   string prev=g_risk.lastFtmoResult;
   g_risk.lastFtmoCheckUtc=nu;
   g_risk.lastFtmoResult=rr.why;
   if(rr.permanentBlock && !g_risk.ftmoBlocked) { g_risk.ftmoBlocked=true; g_risk.ftmoBlockedWhy=rr.why; }
   if(rr.confirmed)
     {
      g_risk.liquidationPending=false;
      if(BV3_ApplyFtmoConfirmation(g_risk,g_risk.tripId,rr.verifiedDay))
        {
         g_tradeFrom=NowServer();                    // si riparte soltanto da segnali nuovi
         Log("RESET_FTMO",rr.why+" per lo scatto #"+IntegerToString(g_risk.tripId)+" del "+V3YmdStr(g_risk.tripDay)+
             (g_isTester ? " [DATI FTMO SIMULATI - Strategy Tester]" : "")+": ingressi di nuovo consentiti, solo da segnali nuovi");
        }
     }
   else if(rr.why!=prev)
      Log("RESET_FTMO","verifica per lo scatto #"+IntegerToString(g_risk.tripId)+" (stop del "+V3YmdStr(g_risk.tripDay)+"): "+rr.why+" -> blocco mantenuto");
   V3RiskSave();
  }
// violazione osservata in MT5 (equity <= soglia FTMO): blocco persistente della fase
void V3CheckFtmoViolation()
  {
   if(g_risk.ftmoBlocked || g_prof.login<=0) return;
   if(!(g_prof.login==g_login || (g_isTester && g_prof.simulated))) return;
   if(!BV3_QuoteFresh(g_sym,InpMaxTickAgeSec)) return;
   double eq=AccountInfoDouble(ACCOUNT_EQUITY);
   if(g_risk.worstEquityDay==0.0 || eq<g_risk.worstEquityDay) g_risk.worstEquityDay=eq;
   int today=V3TodayRome();
   bool first=(g_prof.phaseStartDay>0 && today==g_prof.phaseStartDay);
   bool refOk=(g_dd.refValid && g_dd.ymd==today);
   double tot=BV3_FtmoTotalThreshold(g_prof);
   string why="";
   if(eq<=tot+BV3_EPS) why="equity "+V3Money(eq)+" <= soglia Max Loss "+V3Money(tot);
   else if(refOk || first)
     {
      double dl=BV3_FtmoDailyThreshold(g_prof,refOk ? g_dd.refBalance : 0.0,first);
      if(eq<=dl+BV3_EPS) why="equity "+V3Money(eq)+" <= soglia Max Daily Loss "+V3Money(dl);
     }
   if(why=="") return;
   g_risk.ftmoBlocked=true;
   g_risk.ftmoBlockedWhy="violazione osservata in MT5: "+why;
   V3RiskSave();
   Log("STATO_FTMO","VIOLAZIONE FTMO osservata ("+why+"): nessun ingresso nella fase");
  }

//--- quota Londra (per conto/simbolo/magic/giorno di Roma)
void V3QuotaSave()
  {
   if(g_variant!=BV3_VARIANT_MAIN || !V3Persist()) return;
   BV3_SaveQuota(g_quota,V3Scope(),g_sym,InpMagic);
  }
void V3QuotaReconcile(bool force)
  {
   if(g_variant!=BV3_VARIANT_MAIN) return;
   datetime now=NowServer();
   if(!force && g_quotaLastRec>0 && now-g_quotaLastRec<30) return;
   g_quotaLastRec=now;
   int today=V3TodayRome();
   if(g_quota.Day()!=today)
     {
      g_quota.StartDay(today);
      if(V3Persist()) BV3_LoadQuotaPending(g_quota,V3Scope(),g_sym,InpMagic);
     }
   bool certain=BV3_RebuildLondonQuota(g_quota,g_sym,InpMagic,g_cmtEntry,BmxRomeDayStartSrv(today),now,BmxServerToRome,
                                       InpQuotaUncertainSec,BmxServerToRome(now));
   string m="quota Londra del "+V3YmdStr(today)+": "+g_quota.Text()+
            (g_quota.Reconciled() ? "" : " (storico non disponibile: invii Londra sospesi)")+
            (certain ? "" : " — esito d'ordine incerto: invii Londra sospesi fino alla riconciliazione");
   if(m!=g_quotaLastMsg) { Log("QUOTA",m); g_quotaLastMsg=m; }
   V3QuotaSave();
  }
void V3OnEntryDealTx(ulong d,long pid)
  {
   string cm=HistoryDealGetString(d,DEAL_COMMENT);
   ulong ord=(ulong)HistoryDealGetInteger(d,DEAL_ORDER);
   datetime t=(datetime)HistoryDealGetInteger(d,DEAL_TIME);
   if(ord>0 && HistoryOrderSelect(ord))
     {
      string oc=HistoryOrderGetString(ord,ORDER_COMMENT);
      if(oc!="") cm=oc;
      datetime ts=(datetime)HistoryOrderGetInteger(ord,ORDER_TIME_SETUP);
      if(ts>0) t=ts;
     }
   int sd=0;
   datetime cl=0;
   int pf=BV3_ParseEntryComment(cm,g_cmtEntry,sd,cl);
   if(pf>=0) V3SetPosProfile(pid,pf);
   if(g_variant!=BV3_VARIANT_MAIN || !InpLondonQuotaOn) return;
   datetime rome=BmxServerToRome(t);
   bool london=(pf==BV3_PROFILE_LONDON) || ((pf==BV3_PROFILE_LEGACY || pf<0) && BV3_InLondon(rome));
   if(!london || BmxYmd(rome)!=g_quota.Day()) return;
   long rq=(pf>=0) ? BV3_ReqId(sd,cl) : -(long)ord;
   int before=g_quota.Filled();
   g_quota.AddFromHistory(rq,(long)ord,pid,true,rome);   // fill parziali/duplicati: una sola unita' per ordine
   if(g_quota.Filled()!=before)
      Log("QUOTA","ingresso Londra eseguito (ordine #"+IntegerToString((long)ord)+", posizione #"+IntegerToString(pid)+"): quota "+g_quota.Text());
   V3QuotaSave();
  }

//--- ER + HOLD (solo Londra, variante principale) e WaveTrend 10/21/4
void V3ErInit() { g_er.Init(InpErLength,InpErEnterLateral,InpErExitLateral,InpErUnlockBars); }
void V3ErFeed(const MqlRates &r[],int c,bool live)
  {
   if(g_variant!=BV3_VARIANT_MAIN || c<InpErLength) return;
   double cl[];
   ArrayResize(cl,InpErLength+1);
   for(int k=0;k<=InpErLength;k++) cl[k]=r[c-InpErLength+k].close;
   bool was=g_er.Lateral();
   bool rd=g_er.Ready();
   g_er.OnBarClose(r[c].time,BV3_EfficiencyRatio(cl,InpErLength,InpErLength));
   if(!live || !InpLondonER || !rd) return;
   if(!was && g_er.Lateral())
      Log("ER","regime LATERALE: ER "+DoubleToString(g_er.LastEr(),3)+" <= "+DoubleToString(InpErEnterLateral,2)+
          " alla chiusura "+FmtSrvRome(r[c].time+g_periodSec)+" (HOLD applicato solo in Londra)");
   else if(was && !g_er.Lateral())
      Log("ER","regime OPERATIVO: "+IntegerToString(InpErUnlockBars)+" chiusure consecutive con ER >= "+DoubleToString(InpErExitLateral,2)+
          "; sblocco alla barra "+FmtSrvRome(r[c].time)+": in Londra valgono solo conferme da questa barra in poi");
  }
void V3ErFeedRange(const MqlRates &r[],int from,int to)
  {
   for(int c=from;c<=to;c++) V3ErFeed(r,c,false);
  }
void V3ComputeWt(const MqlRates &r[],int n)
  {
   if(g_variant!=BV3_VARIANT_MAIN) return;
   double h[];
   double l[];
   double c[];
   ArrayResize(h,n); ArrayResize(l,n); ArrayResize(c,n);
   for(int i=0;i<n;i++) { h[i]=r[i].high; l[i]=r[i].low; c[i]=r[i].close; }
   BV3_ComputeWaveTrend(h,l,c,InpWtChannel,InpWtAverage,InpWtSignal,InpWtWarmupBars,g_wt1,g_wt2,g_wtv);
  }
// setup Baricentro + Alligator alla chiusura M15: gate di sessione (no_lond) e valori congelati per la chiave
bool V3OnSetup(const MqlRates &r[],int c,int dir,datetime confTime)
  {
   datetime closeSrv=r[c].time+g_periodSec;
   datetime romeClose=BmxServerToRome(closeSrv);
   string sw="";
   if(!BV3_SessionAllowsSignal(g_variant,romeClose,sw))
     {
      Log("SESSIONE","segnale "+DirStr(dir)+" della M15 chiusa "+FmtSrvRome(closeSrv)+" scartato: "+sw+" (nessun invio, nessuna coda)");
      return false;
     }
   g_pendProfile=BV3_ProfileAtSend(g_variant,romeClose);
   int side=(dir>0) ? BV3_BUY : BV3_SELL;
   bool v=(g_variant==BV3_VARIANT_MAIN && c>=1 && c<ArraySize(g_wtv) && g_wtv[c] && g_wtv[c-1]);
   if(v) BV3_WtDecide(side,LondonWTMode,true,g_wt1[c],g_wt2[c],g_wt1[c-1],g_wt2[c-1],g_pendWt);
   else  BV3_WtDecide(side,LondonWTMode,false,0.0,0.0,0.0,0.0,g_pendWt);
   g_pendErReady=g_er.Ready();
   g_pendErLateral=g_er.Lateral();
   g_pendEr=g_er.LastEr();
   g_pendErAfterUnlock=(g_er.UnlockBar()==0 || confTime>=g_er.UnlockBar());
   if(g_variant==BV3_VARIANT_MAIN && g_pendProfile==BV3_PROFILE_LONDON)
      Log("LONDRA","setup "+DirStr(dir)+" in Londra: WT1[1]="+DoubleToString(g_pendWt.wt1_1,4)+" WT2[1]="+DoubleToString(g_pendWt.wt2_1,4)+
          " WT1[2]="+DoubleToString(g_pendWt.wt1_2,4)+" WT2[2]="+DoubleToString(g_pendWt.wt2_2,4)+" ("+EnumToString(LondonWTMode)+": "+g_pendWt.why+
          "); ER="+(g_pendErReady ? DoubleToString(g_pendEr,3) : "n/d")+" regime "+g_er.RegimeName()+
          (g_pendErAfterUnlock ? "" : ", conferma precedente allo sblocco ER")+"; quota "+g_quota.Text());
   return true;
  }

//--- costi
double V3Commission()
  {
   double c=BV3_CommissionPerLotSide(g_sym,InpCommissionPerLotSide);
   if(c<0.0 && g_isTester)
     {
      if(!g_commTesterWarned)
        {
         Log("COSTI","Strategy Tester: commissione per lotto non ricavabile dallo storico: si assume 0 (impostare InpCommissionPerLotSide per il valore reale)");
         g_commTesterWarned=true;
        }
      return 0.0;
     }
   return c;
  }
int V3TradingDays()
  {
   if(g_prof.phaseStartDay<=0) return -1;
   datetime now=NowServer();
   if(g_tdAt>0 && now-g_tdAt<60) return g_tradingDays;
   g_tdAt=now;
   g_tradingDays=BV3_TradingDays(BmxRomeDayStartSrv(g_prof.phaseStartDay),BmxServerToRome);
   return g_tradingDays;
  }

//--- decisione unica: pannello, log e invio usano gli stessi ingressi e la stessa funzione (BV3_Decide)
void V3BuildInput(int dir,double lot,bool isReversal,ulong revTicket,bool baseOk,string baseWhy,
                  bool quotaReserved,bool useFrozen,BV3_DecisionInput &in)
  {
   BV3_DecisionInputDefaults(in);
   datetime now=NowServer();
   datetime rome=BmxServerToRome(now);
   int today=BmxYmd(rome);
   in.variant=g_variant;
   in.isTester=g_isTester;
   in.accountLogin=g_login;
   in.accountCurrency=AccountInfoString(ACCOUNT_CURRENCY);
   in.romeNow=rome;
   in.accountDataOk=BV3_QuoteFresh(g_sym,InpMaxTickAgeSec);
   in.equity=AccountInfoDouble(ACCOUNT_EQUITY);
   in.balance=AccountInfoDouble(ACCOUNT_BALANCE);
   //--- stop interno (modulo 1.03) e riferimenti FTMO del giorno
   bool refOk=(g_dd.refValid && g_dd.ymd==today);
   in.internalPct=MaxDailyLossPercent;
   in.dayStartBalance=refOk ? g_dd.refBalance : 0.0;
   in.netFlows=refOk ? g_dd.flow : 0.0;
   in.flowsUnreconciled=g_ddCorrection;
   in.ftmoFirstDay=(g_prof.phaseStartDay>0 && today==g_prof.phaseStartDay);
   in.ftmoMidnightBalance=refOk ? g_dd.refBalance : 0.0;
   //--- blocchi persistenti
   in.internalTripped=(g_risk.tripped || g_dd.locked);
   in.awaitingFtmo=g_risk.awaitingFtmo;
   in.tripToday=(g_dd.locked || (V3RiskAwaiting() && g_risk.tripDay==today));
   in.awaitingFtmoWhy=g_risk.lastFtmoResult;
   in.ftmoResetConfirmed=(g_risk.tripId>0 && g_risk.confirmedTripId==g_risk.tripId);
   in.liquidationPending=(g_dd.liqPending || (V3RiskAwaiting() && g_risk.liquidationPending));
   in.ftmoBlocked=g_risk.ftmoBlocked;
   in.ftmoBlockedWhy=g_risk.ftmoBlockedWhy;
   in.equityPathUnknown=g_risk.pathUnknown;
   in.profileMismatch=g_profMismatch;
   in.profileMismatchWhy=g_profMismatchWhy;
   //--- esposizione dell'intero conto fino agli SL
   int mod=BmxMinuteOfDay(rome);
   in.nearRollover=(InpRolloverGuardMin>0 && mod>=24*60-InpRolloverGuardMin);
   double comm=V3Commission();
   BV3_Exposure e;
   BV3_ComputeExposure(e,isReversal ? revTicket : (ulong)0,g_sym,comm,in.nearRollover);
   in.exposureWithoutSL=e.missingSL;
   in.costUnknown=e.costUnknown;
   in.openAddLoss=e.openAddLoss;
   in.pendingLoss=e.pendingLoss;
   in.reserve=InpRiskReserve;
   in.slippageMargin=0.0;                        // lo slittamento sullo SL e' gia' nella perdita della nuova gamba
   //--- segnale
   int prof=BV3_ProfileAtSend(g_variant,rome);
   if(dir!=0)
     {
      in.side=(dir>0) ? BV3_BUY : BV3_SELL;
      in.lot=lot;
      in.isReversal=isReversal;
      double loss=0.0,px=0.0,slp=0.0;
      if(comm<0.0 || !BV3_NewLegLoss(in.side,g_sym,lot,InpPipSize,V3SlPips(prof),InpSlippagePips,comm,loss,px,slp))
         in.costUnknown=true;
      else in.newLegLoss=loss;
      if(isReversal && revTicket>0 && PositionSelectByTicket(revTicket))
        {
         if(comm<0.0) in.costUnknown=true;
         else in.closeLegCost=comm*PositionGetDouble(POSITION_VOLUME);
        }
     }
   //--- gate Londra (variante principale): valori congelati alla chiave del segnale
   if(g_variant==BV3_VARIANT_MAIN)
     {
      if(InpLondonQuotaOn && !quotaReserved) in.quotaCanSend=g_quota.CanSend(in.quotaWhy);
      else { in.quotaCanSend=true; in.quotaWhy=""; }
      in.quotaText=InpLondonQuotaOn ? g_quota.Text() : "off";
      in.erEnabled=InpLondonER;
      if(dir!=0 && useFrozen)
        {
         in.erReady=g_pendErReady;
         in.erLateral=g_pendErLateral;
         in.erConfirmAfterUnlock=g_pendErAfterUnlock;
         in.wt=g_pendWt;
        }
      else
        {
         in.erReady=g_er.Ready();
         in.erLateral=g_er.Lateral();
         in.erConfirmAfterUnlock=true;
        }
      in.wtRequired=true;
     }
   else
     {
      in.quotaCanSend=true; in.quotaWhy=""; in.quotaText="-";
      in.erEnabled=false;
      in.wtRequired=false;
     }
   in.baseGateOk=baseOk;
   in.baseGateWhy=baseWhy;
   //--- margini del sito solo dopo un reset confermato oggi, riallineati all'equity MT5 attuale
   if(g_snapHave && in.ftmoResetConfirmed && g_risk.verifiedFtmoDay==today && g_snap.fetched && g_snap.parsed &&
      g_snap.login==g_prof.login && g_snap.hasEquity && g_snap.dataUtc>0 && BmxYmd(BmxUtcToRome(g_snap.dataUtc))==today)
     {
      double dq=g_snap.equity-in.equity;
      if(g_snap.hasTpl) { in.siteDailyKnown=true; in.siteDailyMargin=g_snap.tpl-dq; }
      if(g_snap.hasMpl) { in.siteTotalKnown=true; in.siteTotalMargin=g_snap.mpl-dq; }
     }
   //--- obiettivi (non bloccanti, salvo fase completata a conto flat)
   in.tradingDays=V3TradingDays();
   in.realizedResult=in.balance-g_prof.initialCapital;
   in.phaseCompletedFlat=(g_prof.login>0 && in.tradingDays>=g_prof.minDays &&
                          in.realizedResult>=g_prof.initialCapital*g_prof.targetPct/100.0 &&
                          PositionsTotal()==0 && OrdersTotal()==0);
  }
void V3Evaluate(int dir,double lot,bool isReversal,ulong revTicket,bool baseOk,string baseWhy,bool quotaReserved,
                BV3_DecisionInput &in,BV3_Decision &o)
  {
   V3BuildInput(dir,lot,isReversal,revTicket,baseOk,baseWhy,quotaReserved,true,in);
   BV3_Decide(g_prof,in,o);
  }
void V3LogDecision(int dir,BV3_DecisionInput &in,BV3_Decision &o)
  {
   string s=DirStr(dir)+" "+DoubleToString(in.lot,2)+" lotti, profilo "+BV3_ProfileName(o.profile)+
            (in.isReversal ? " (inversione)" : "")+": "+o.finalLine;
   if(o.monetaryChecked)
      s+=" | rischio fino agli SL "+V3Money(o.totalRisk)+", equity proiettata "+V3Money(o.projected)+
         " vs soglia max "+V3Money(o.thrMax)+" + riserva "+V3Money(in.reserve);
   Log("DECISIONE",s);
  }
// ricontrollo a ogni tentativo d'invio (dentro SendDeal): sessione, profilo, blocchi e decisione unica
bool V3RecheckSend(string &why)
  {
   why="";
   datetime rome=V3RomeNow();
   string sw="";
   if(!BV3_SessionAllowsSend(g_variant,rome,sw)) { why=sw; return false; }
   int prof=BV3_ProfileAtSend(g_variant,rome);
   if(prof!=g_sendProfile)
     {
      why="finestra cambiata durante l'invio (profilo "+BV3_ProfileName(g_sendProfile)+" -> "+BV3_ProfileName(prof)+")";
      return false;
     }
   if(V3RiskBlocked(why)) return false;
   BV3_DecisionInput in;
   BV3_Decision o;
   V3Evaluate(g_sendDir,g_sendLot,false,0,true,"",g_sendQuotaOwned,in,o);
   if(!BV3_DecisionAllowsSend(o)) { why="decisione unica all'invio: "+o.finalLine; return false; }
   return true;
  }

//--- attivita' periodiche (timer/tick) e pannello Summary
void V3Periodic()
  {
   datetime nu=V3NowUtc();
   int today=V3TodayRome();
   bool conn=(g_isTester || (bool)TerminalInfoInteger(TERMINAL_CONNECTED));
   if(conn)
     {
      if(g_risk.day==today && g_risk.heartbeatUtc>0 && nu-g_risk.heartbeatUtc>InpEquityGapMaxSec) V3EvalEquityPath();
      g_risk.heartbeatUtc=nu;
      if(g_hbLastSave==0 || nu-g_hbLastSave>=30) { g_hbLastSave=nu; V3RiskSave(); }
     }
   V3CheckFtmoViolation();
   V3QuotaReconcile(false);
  }
string V3SessionLine(datetime rome)
  {
   bool inL=BV3_InLondon(rome);
   string ord="profilo ORDINARIO SL/TP "+DoubleToString(InpSLPips,0)+"/"+DoubleToString(InpTPPips,0)+" pip";
   string s="";
   if(g_variant==BV3_VARIANT_NO_LOND)
      s="SESSIONE LONDRA ESCLUSA 08:00–15:30 ROMA"+(inL ? " (in corso: nessun ingresso)" : " | ora fuori finestra: "+ord);
   else if(inL)
      s="LONDRA 08:00–15:30 Roma: profilo LONDRA SL/TP "+DoubleToString(InpLondonSLPips,0)+"/"+DoubleToString(InpLondonTPPips,0)+
        " pip | quota "+(InpLondonQuotaOn ? g_quota.Text() : "off")+
        " | ER "+(InpLondonER ? g_er.RegimeName()+" "+(g_er.Ready() ? DoubleToString(g_er.LastEr(),3) : "n/d") : "off")+
        " | WT "+EnumToString(LondonWTMode);
   else
      s="fuori Londra: "+ord+" | quota Londra di oggi "+(InpLondonQuotaOn ? g_quota.Text() : "off");
   s+=" | fuori fascia 1.03 oggi "+IntegerToString(g_cnt.limitedOpens)+"/"+IntegerToString(InpMaxLimitedOpens);
   return s;
  }
string V3FtmoLine()
  {
   if(g_isTester) return g_snapHave ? "DATI FTMO SIMULATI (Strategy Tester)" : "Tester: nessun dato FTMO (profilo simulato non attivo)";
   if(!g_snapHave) return "snapshot assente (servizio di lettura MetriX non attivo)";
   if(!g_snap.fetched) return "ultimo download non riuscito";
   if(!g_snap.parsed) return "pagina senza dati MetriX leggibili";
   string s="dato "+(g_snap.dataUtc>0 ? V3UtcRomeStr(g_snap.dataUtc) : "non datato")+" | stato "+g_snap.status+" | fase "+g_snap.stage;
   if(g_snap.hasTpl) s+=" | Today's permitted loss "+V3Money(g_snap.tpl);
   if(g_snap.hasMpl) s+=" | Max permitted loss "+V3Money(g_snap.mpl);
   if(g_profMismatch) s+=" | INCOERENTE: "+g_profMismatchWhy;
   return s;
  }
string V3ResetLine()
  {
   if(g_risk.tripId<=0) return "";
   bool conf=(g_risk.confirmedTripId==g_risk.tripId);
   string s="stop del "+V3YmdStr(g_risk.tripDay)+" (#"+IntegerToString(g_risk.tripId)+")";
   s+=" | ultimo controllo "+V3UtcRomeStr(g_risk.lastFtmoCheckUtc);
   s+=" | giorno FTMO verificato "+(conf ? V3YmdStr(g_risk.verifiedFtmoDay) : "-");
   s+=" | esito "+(conf ? "RESET FTMO CONFERMATO" : "ATTESA RESET FTMO");
   if(g_risk.lastFtmoResult!="") s+=" | motivo: "+g_risk.lastFtmoResult;
   return s;
  }
void V3Panel(bool force)
  {
   if(g_isTester && !(bool)MQLInfoInteger(MQL_VISUAL_MODE)) return;   // Tester veloce: solo log delle decisioni
   datetime now=NowServer();
   if(!force && g_panelLast>0 && now-g_panelLast<1) return;
   g_panelLast=now;
   BV3_DecisionInput in;
   BV3_Decision o;
   V3BuildInput(0,0.0,false,0,true,"",false,false,in);
   BV3_Decide(g_prof,in,o);
   if(o.finalLine!=g_lastFinal)
     {
      g_lastFinal=o.finalLine;
      Log("SUMMARY",o.finalLine+(o.reevaluate!="" ? " (rivaluta: "+o.reevaluate+")" : ""));
     }
   if(InpShowPanel) Comment(BV3_SummaryText(BV3_VARIANT_NAME,g_prof,in,o,V3SessionLine(in.romeNow),V3FtmoLine(),V3ResetLine()));
  }
bool V3ValidateInputs(string &err)
  {
   err="";
   string pfx=BmxTrim(InpCommentPrefix);
   if(pfx=="") pfx="BMX";
   if(StringLen(pfx)>16) { err="InpCommentPrefix oltre 16 caratteri: il commento d'ingresso v3 supererebbe i 31 caratteri"; return false; }
   if(StringFind(pfx," ")>=0) { err="InpCommentPrefix non deve contenere spazi"; return false; }
   if(g_variant==BV3_VARIANT_MAIN)
     {
      if(InpLondonMaxEntries<0) { err="InpLondonMaxEntries deve essere >= 0"; return false; }
      if(InpLondonSLPips<=0.0 || InpLondonTPPips<=0.0) { err="SL/TP Londra devono essere > 0"; return false; }
      if(InpErLength<2 || InpErUnlockBars<1 || !(InpErEnterLateral>0.0 && InpErEnterLateral<InpErExitLateral && InpErExitLateral<=1.0))
        { err="parametri ER non validi (lunghezza >= 2, 0 < ingresso < uscita <= 1, chiusure >= 1)"; return false; }
      if(InpWtChannel<1 || InpWtAverage<1 || InpWtSignal<1 || InpWtWarmupBars<0 || InpWtWarmupBars>=InpWarmupBars)
        { err="parametri WaveTrend non validi (periodi >= 1, riscaldamento < InpWarmupBars)"; return false; }
      if(InpQuotaUncertainSec<0) { err="InpQuotaUncertainSec deve essere >= 0"; return false; }
     }
   if(InpProfileInitialCapital<=0.0 || InpProfileDailyLossPct<=0.0 || InpProfileMaxLossPct<=0.0 ||
      InpProfileTargetPct<0.0 || InpProfileMinDays<0)
     { err="profilo conto non valido (capitale e percentuali > 0)"; return false; }
   if(BmxTrim(InpProfilePhaseStart)!="" && V3ParseYmd(InpProfilePhaseStart)<=0)
     { err="InpProfilePhaseStart non valido (formato AAAA.MM.GG)"; return false; }
   if(InpRiskReserve<0.0 || InpSlippagePips<0.0 || InpFtmoCheckSec<1 || InpFtmoMaxDataAgeMin<0 ||
      InpFtmoTolerance<0.0 || InpEquityGapMaxSec<1 || InpRolloverGuardMin<0)
     { err="parametri del controllo monetario o del reset FTMO non validi"; return false; }
   return true;
  }
void V3LogStatus(string ctx)
  {
   string w="";
   string s=V3RiskBlocked(w) ? "BLOCCO ATTIVO: "+w : "nessun blocco di rischio per conto";
   if(g_risk.tripId>0) s+=" | "+V3ResetLine();
   Log("STOP_V3",ctx+": "+s);
  }

//+------------------------------------------------------------------+
//| Consumo conferma al primo riempimento                            |
//+------------------------------------------------------------------+
void OnOurFill(long pid,int dir,string src)
  {
   if(pid<=0) return;
   ListAdd(g_ourIds,pid,BMX_MAX_REC);
   if(g_eng.OnFill(pid,dir))
      Log("CONSUMO","conferma "+DirStr(dir)+" consumata al primo riempimento della posizione #"+IntegerToString(pid)+" ("+src+")");
   SaveState();
  }

//+------------------------------------------------------------------+
//| Dati M15 e linee                                                 |
//+------------------------------------------------------------------+
int FetchRates(int count,MqlRates &r[])
  {
   ArraySetAsSeries(r,false);
   ResetLastError();
   int got=CopyRates(g_sym,g_tf,0,count,r);
   return (got>0) ? got : 0;
  }
void ComputeLines(const MqlRates &r[],int n,double &B[],double &J[],double &T[],double &L[],bool &ok[])
  {
   ArrayResize(B,n); ArrayResize(J,n); ArrayResize(T,n); ArrayResize(L,n); ArrayResize(ok,n);
   BmxLines lines;
   lines.Init(InpBaricentroPeriod,InpJawPeriod,InpJawShift,InpTeethPeriod,InpTeethShift,InpLipsPeriod,InpLipsShift);
   for(int c=0;c<n;c++)
     {
      double hl2=(r[c].high+r[c].low)/2.0;
      double b=0.0,j=0.0,t=0.0,l=0.0;
      bool rd=lines.Update(hl2,b,j,t,l);
      B[c]=b; J[c]=j; T[c]=t; L[c]=l;
      ok[c]=(rd && c>=InpWarmupBars);
     }
  }
int FindBarIndex(const MqlRates &r[],int n,datetime t)
  {
   int lo=0,hi=n-1;
   while(lo<=hi)
     {
      int mid=(lo+hi)/2;
      if(r[mid].time==t) return mid;
      if(r[mid].time<t) lo=mid+1; else hi=mid-1;
     }
   return -1;
  }
long SeqOfTime(const MqlRates &r[],int n,datetime t)
  {
   if(t<=0) return -100000000;
   int i=FindBarIndex(r,n,t);
   if(i>=0) return i;
   if(t<r[0].time)
     {
      int b=Bars(g_sym,g_tf,t,r[0].time);
      if(b<=0) return -100000000;
      return -(long)(b-1);
     }
   for(int k=0;k<n;k++) if(r[k].time>t) return k;
   return n;
  }
void RebaseEngine(const MqlRates &r[],int n)
  {
   if(g_eng.buy.active)  g_eng.buy.seq=SeqOfTime(r,n,g_eng.buy.barTime);
   if(g_eng.sell.active) g_eng.sell.seq=SeqOfTime(r,n,g_eng.sell.barTime);
   if(g_eng.waitDir!=0) g_eng.waitSeq=SeqOfTime(r,n,g_eng.waitTime);
  }
string ExpiredWhy(int w)
  {
   if(w==1) return "nessuna conferma Alligator memorizzata";
   if(w==2) return "conferma gia' consumata da un fill";
   if(w==3) return "conferma oltre MaxBarreTraConfermaEBaricentro";
   return "-";
  }
void HandleBar(const MqlRates &r[],int c,double B,double J,double T,double L,bool live,bool canTrade)
  {
   BmxBarResult res;
   double o=NormalizeDouble(r[c].open,g_digits);
   double cl=NormalizeDouble(r[c].close,g_digits);
   // Anche nel replay: nessuna attesa dal periodo escluso o attraverso la pausa.
   datetime romeClose=BmxServerToRome(r[c].time+g_periodSec);
   bool allowBFirst=(g_variant==BV3_VARIANT_NO_LOND && !BV3_InLondon(romeClose));
   if(g_eng.waitDir!=0 && allowBFirst)
     {
      datetime firstClose=BmxServerToRome(g_eng.waitTime+g_periodSec);
      if(BV3_DayKey(firstClose-BV3_LONDON_END_SEC)!=BV3_DayKey(romeClose-BV3_LONDON_END_SEC))
         g_eng.ClearWait();
     }
   g_eng.ProcessBar(r[c].time,c,o,cl,B,J,T,L,res,allowBFirst);
   if(!live) return;
   string bar="M15 "+FmtSrvRome(r[c].time)+" (chiusa "+FmtTm(r[c].time+g_periodSec)+" srv)";
   if(InpVerboseLog)
      Log("BARRA",bar+" O="+Px(o)+" C="+Px(cl)+" B="+Ln(B)+" Jaw="+Ln(J)+" Teeth="+Ln(T)+" Lips="+Ln(L));
   if(res.buyMask!=0)
      Log("CONFERMA","BUY registrata: corpo "+Px(o)+"->"+Px(cl)+" attraversa verso l'alto "+BmxLinesToStr(res.buyMask)+" su "+bar);
   if(res.sellMask!=0)
      Log("CONFERMA","SELL registrata: corpo "+Px(o)+"->"+Px(cl)+" attraversa verso il basso "+BmxLinesToStr(res.sellMask)+" su "+bar);
   if(res.expiredDir!=0)
     {
      string detail=DirStr(res.expiredDir)+" su "+bar+", B="+Ln(B)+" ("+ExpiredWhy(res.expiredWhy)+")";
      if(g_eng.waitDir!=0) Log("ATTESA",detail+": attendo incrocio Alligator nello stesso verso");
      else Log("SCADUTO",detail+(allowBFirst ? ": richiesta stessa candela" : ": sessione esclusa"));
     }
   if(res.signal!=0)
     {
      if(res.firstBTime>0)
         Log("SEGNALE",DirStr(res.signal)+": Baricentro "+FmtSrvRome(res.firstBTime)+
             " -> Alligator "+BmxLinesToStr(res.confMask)+" su "+bar);
      else
         Log("SEGNALE",DirStr(res.signal)+": barra del baricentro "+bar+", corpo "+Px(o)+"->"+Px(cl)+" su B="+Ln(B)+
             "; conferma Alligator "+BmxLinesToStr(res.confMask)+" della barra "+FmtSrvRome(res.confTime)+
             " ("+IntegerToString(res.barsFromConf)+" barre prima)");
      if(canTrade && V3OnSetup(r,c,res.signal,res.confTime))   // v3: no_lond scarta in finestra; profilo/WT/ER congelati
        {
         if(g_pendActive) Log("SEGNALE","segnale precedente non inviato sostituito");
         g_pendActive=true;
         g_pendDir=res.signal;
         g_pendBarTime=r[c].time;   // sempre la barra che completa il segnale
         g_pendConfMask=res.confMask;
         g_pendConfTime=res.confTime;
         g_pendBarMask=(res.signal>0) ? res.buyMask : res.sellMask;
         g_pendBarsFromConf=res.barsFromConf;
         g_pendB=B;
         g_pendWait="";
        }
      else Log("SEGNALE","non operato: candela chiusa prima dell'avvio/riconnessione o recuperata in ritardo; attendo una nuova M15 chiusa");
     }
  }

string ConfStr(BmxConf &c)
  {
   if(!c.active) return "assente";
   return BmxLinesToStr(c.lineMask)+" barra "+FmtSrvRome(c.barTime)+(c.consumed ? " (consumata)" : " (valida)");
  }
//+------------------------------------------------------------------+
//| Ricostruzione all'avvio (storico + stato persistente)            |
//+------------------------------------------------------------------+
bool TryRebuild()
  {
   int need=InpWarmupBars+InpReplayBars+2;
   MqlRates r[];
   int got=FetchRates(need,r);
   if(got<InpWarmupBars+2)
     {
      string m="storico M15 insufficiente ("+IntegerToString(got)+" barre, servono almeno "+IntegerToString(InpWarmupBars+2)+"): attendo";
      if(m!=g_lastDataMsg) { Log("DATI",m); g_lastDataMsg=m; }
      return false;
     }
   double B[];
   double J[];
   double T[];
   double L[];
   bool ok[];
   ComputeLines(r,got,B,J,T,L,ok);
   int lastClosed=got-2;
   V3ErInit();                                   // v3: regime ER ricostruito in ordine cronologico (anche prima delle 08:00)
   V3ErFeedRange(r,0,lastClosed);
   int start=InpWarmupBars;
   bool fromState=false;
   if(g_stateLoaded)
     {
      int si=FindBarIndex(r,got,g_stLastBar);
      if(si>=0 && si<=lastClosed) { fromState=true; start=si+1; }
      else Log("STATO","ultima barra salvata fuori dalla finestra di storico: ricostruzione completa");
     }
   if(!fromState) g_eng.Init(MaxBarreTraConfermaEBaricentro,ConsumaConfermaAlFill);
   RebaseEngine(r,got);
   // ingressi del bot nello storico (primo deal di ogni posizione)
   long fPid[];
   datetime fTime[];
   int fDir[];
   ArrayResize(fPid,0); ArrayResize(fTime,0); ArrayResize(fDir,0);
   if(HistorySelect(r[0].time,NowServer()+86400))
     {
      for(int i=0;i<HistoryDealsTotal();i++)
        {
         ulong d=HistoryDealGetTicket(i);
         if(d==0) continue;
         if(HistoryDealGetString(d,DEAL_SYMBOL)!=g_sym || HistoryDealGetInteger(d,DEAL_MAGIC)!=InpMagic) continue;
         if(HistoryDealGetInteger(d,DEAL_ENTRY)!=DEAL_ENTRY_IN) continue;
         long pid=HistoryDealGetInteger(d,DEAL_POSITION_ID);
         if(ListHas(fPid,pid)) continue;
         int n=ArraySize(fPid);
         ArrayResize(fPid,n+1); ArrayResize(fTime,n+1); ArrayResize(fDir,n+1);
         fPid[n]=pid;
         fTime[n]=(datetime)HistoryDealGetInteger(d,DEAL_TIME);
         fDir[n]=(HistoryDealGetInteger(d,DEAL_TYPE)==DEAL_TYPE_BUY) ? 1 : -1;
        }
     }
   int processed=0,applied=0;
   int fillFrom=(fromState && start>0) ? start-1 : start;   // fill subito dopo l'ultima barra salvata
   for(int c=fillFrom;c<=lastClosed;c++)
     {
      if(c>=start && ok[c]) { HandleBar(r,c,B[c],J[c],T[c],L[c],false,false); processed++; }
      datetime closeT=r[c].time+g_periodSec;
      datetime nextClose=(c<lastClosed) ? (datetime)(r[c+1].time+g_periodSec) : D'3000.01.01';
      for(int f=0;f<ArraySize(fPid);f++)
         if(fTime[f]>=closeT && fTime[f]<nextClose)
            if(g_eng.OnFill(fPid[f],fDir[f])) applied++;
     }
   g_lastProcessedBar=r[lastClosed].time;
   g_lastBar0=r[got-1].time;
   g_tradeFrom=NowServer();
   g_ready=true;
   RecalcCounters();
   Log("AVVIO","ricostruzione "+(fromState ? "da stato + storico" : "completa dallo storico")+": "+IntegerToString(processed)+
       " barre rilette, "+IntegerToString(applied)+" consumi riapplicati; ultima M15 chiusa "+FmtSrvRome(g_lastProcessedBar)+
       ". Conferma BUY: "+ConfStr(g_eng.buy)+" | SELL: "+ConfStr(g_eng.sell));
   Log("AVVIO","contatori: "+CountersStr()+". Si opera dalla prossima M15 chiusa.");
   if(g_variant==BV3_VARIANT_MAIN)
      Log("AVVIO","ER: regime "+g_er.RegimeName()+(g_er.Ready() ? " (ultimo ER "+DoubleToString(g_er.LastEr(),3)+")" : "")+
          (g_er.UnlockBar()>0 ? ", ultimo sblocco alla barra "+FmtSrvRome(g_er.UnlockBar()) : "")+"; filtro "+(InpLondonER ? "attivo solo in Londra" : "disattivato"));
   SaveState();
   return true;
  }

//+------------------------------------------------------------------+
//| Nuova M15 chiusa                                                 |
//+------------------------------------------------------------------+
void CheckNewBar()
  {
   datetime t0=iTime(g_sym,g_tf,0);
   if(t0==0 || t0==g_lastBar0) return;
   MqlRates r[];
   int got=FetchRates(InpWarmupBars+60,r);
   if(got<InpWarmupBars+2 || r[got-1].time!=t0) return;   // dati non ancora sincronizzati: riprova
   g_lastBar0=t0;
   int lastClosed=got-2;
   int idxLast=FindBarIndex(r,got,g_lastProcessedBar);
   int start=lastClosed+1;
   if(idxLast>=0) start=idxLast+1;
   else
      for(int k=0;k<=lastClosed;k++) if(r[k].time>g_lastProcessedBar) { start=k; break; }
   if(start>lastClosed) return;
   if(g_pendActive)
     {
      Log("BLOCCO","segnale "+DirStr(g_pendDir)+" della barra "+FmtSrvRome(g_pendBarTime)+" non inviato entro la chiusura successiva: scaduto");
      g_pendActive=false;
     }
   double B[];
   double J[];
   double T[];
   double L[];
   bool ok[];
   ComputeLines(r,got,B,J,T,L,ok);
   RebaseEngine(r,got);
   V3ComputeWt(r,got);                           // v3: WaveTrend sulle M15 chiuse (valori [1]/[2] congelati al segnale)
   for(int c=start;c<=lastClosed;c++)
     {
      V3ErFeed(r,c,true);                        // v3: ER aggiornato a ogni chiusura, dentro e fuori Londra
      if(!ok[c]) continue;
      HandleBar(r,c,B[c],J[c],T[c],L[c],true,(c==lastClosed && r[c].time+g_periodSec>g_tradeFrom));
     }
   g_lastProcessedBar=r[lastClosed].time;
   SaveState();
  }

//+------------------------------------------------------------------+
//| Vincoli: raccolta degli input del gate                           |
//+------------------------------------------------------------------+
bool FillGate(int dir,BmxGateIn &gi,double releasedMargin,ulong &ourTicket,bool streakReset,int prof)
  {
   gi.Clear();
   datetime now=NowServer();
   gi.dir=dir;
   long t[];
   gi.ourCount=CollectOurPositions(t);
   ourTicket=0;
   if(gi.ourCount==1)
     {
      ourTicket=(ulong)t[0];
      if(PositionSelectByTicket(ourTicket))
         gi.ourDir=(PositionGetInteger(POSITION_TYPE)==POSITION_TYPE_BUY) ? 1 : -1;
      gi.entrySignalClose=EntrySignalCloseOf(ourTicket);
     }
   gi.signalClose=g_pendBarTime+g_periodSec;
   gi.periodSec=g_periodSec;
   gi.minBarsReversal=InpMinBarsBeforeReversal;
   gi.allowReversal=InpAllowReversal;
   gi.weekendFreeze=(InpWeekendLiquidation && g_weekendFreeze);
   gi.signalBarInWeekend=(InpWeekendLiquidation && InWeekendWindowNoCache(g_sym,gi.signalClose));
   gi.romeMinute=BmxMinuteOfDay(BmxServerToRome(now));
   gi.limitedOpens=g_cnt.limitedOpens;
   gi.maxLimited=InpMaxLimitedOpens;
   gi.nettingConflict=(!g_hedging && ExternalExposure());
   gi.ordersInFlight=OurOrdersInFlight();
   string v3w="";
   gi.dailyLossBlocked=(!BmxDdEntriesAllowed(g_dd) || V3RiskBlocked(v3w));   // v3: blocco per conto fino al reset FTMO
   gi.streak=streakReset ? 0 : g_cnt.streak;   // dopo una chiusura per inversione la serie e' azzerata
   gi.lotBase=InpLotBase;
   gi.lotBoost=InpLotAfterSLStreak;
   gi.streakThreshold=InpSLStreakForBoost;
   long tm=SymbolInfoInteger(g_sym,SYMBOL_TRADE_MODE);
   gi.tradeModeOk=(tm==SYMBOL_TRADE_MODE_FULL || (dir>0 && tm==SYMBOL_TRADE_MODE_LONGONLY) || (dir<0 && tm==SYMBOL_TRADE_MODE_SHORTONLY));
   double lot=NormalizeLot(BmxPlannedLot(gi));
   double vlim=SymbolInfoDouble(g_sym,SYMBOL_VOLUME_LIMIT);
   gi.volumeOk=(lot>0.0 && MathAbs(lot-BmxPlannedLot(gi))<1e-8 && (vlim<=0.0 || lot<=vlim));
   double stopsDist=(double)SymbolInfoInteger(g_sym,SYMBOL_TRADE_STOPS_LEVEL)*g_point;
   gi.stopsOk=(V3SlDist(prof)>=stopsDist && V3TpDist(prof)>=stopsDist);   // v3: distanze del profilo all'invio
   gi.marginOk=false;
   MqlTick tk;
   if(lot>0.0 && SymbolInfoTick(g_sym,tk))
     {
      double need=0.0;
      ENUM_ORDER_TYPE ot=(dir>0) ? ORDER_TYPE_BUY : ORDER_TYPE_SELL;
      if(OrderCalcMargin(ot,g_sym,lot,(dir>0) ? tk.ask : tk.bid,need))
         gi.marginOk=(need<=AccountInfoDouble(ACCOUNT_MARGIN_FREE)+releasedMargin);
     }
   return true;
  }

//+------------------------------------------------------------------+
//| Apertura di una gamba                                            |
//+------------------------------------------------------------------+
bool OpenLeg(int dir,double lot,string key,bool isReversal,int sessClass,int prof)
  {
   ENUM_ORDER_TYPE type=(dir>0) ? ORDER_TYPE_BUY : ORDER_TYPE_SELL;
   MqlTradeResult res;
   ZeroMemory(res);
   string info="";
   int side=(dir>0) ? BV3_BUY : BV3_SELL;
   datetime sigClose=g_pendBarTime+g_periodSec;
   string cmt=BV3_EntryComment(g_cmtEntry,side,sigClose,prof);   // chiave 1.03 + profilo (" L" / " O")
   long rq=BV3_ReqId(side,sigClose);
   bool qOwned=false;
   if(prof==BV3_PROFILE_LONDON && InpLondonQuotaOn)
     {
      string qw="";
      if(!g_quota.CanSend(qw) || !g_quota.Reserve(rq,V3RomeNow()))
        {
         if(qw=="") qw="quota Londra non disponibile";
         Log("BLOCCO",DirStr(dir)+" non aperto: "+qw+" (verifica prima dell'invio)");
         return false;
        }
      qOwned=true;
      V3QuotaSave();                             // slot riservato e persistito prima dell'invio
     }
   g_sendActive=true;
   g_sendDir=dir;
   g_sendLot=lot;
   g_sendProfile=prof;
   g_sendQuotaOwned=qOwned;
   int rc=SendDeal(g_sym,type,lot,V3SlDist(prof),V3TpDist(prof),0,cmt,res,info);
   g_sendActive=false;
   string ctx=(isReversal ? "inversione, " : "")+"profilo "+BV3_ProfileName(prof)+" SL/TP "+DoubleToString(V3SlPips(prof),0)+"/"+
              DoubleToString(V3TpPips(prof),0)+" pip, fascia "+(sessClass==BMX_SESS_LIMITED ? "FUORI FASCIA" : "libera")+
              ", conferma "+BmxLinesToStr(g_pendConfMask)+" del "+FmtSrvRome(g_pendConfTime)+
              ", barra segnale "+FmtSrvRome(g_pendBarTime);
   if(rc==1)
     {
      long pid=PositionIdAfterSend(res,key);
      V3SetPosProfile(pid,prof);                 // profilo fissato all'invio per tutta la vita della posizione
      if(qOwned)
        {
         g_quota.OnOrderTicket(rq,(long)res.order);
         g_quota.OnEntryDeal(rq,(long)res.order,pid);
         V3QuotaSave();
         ctx+=", quota Londra "+g_quota.Text();
        }
      double fillPx=res.price;
      ulong ptk=TicketById(pid);
      if(ptk>0 && PositionSelectByTicket(ptk)) fillPx=PositionGetDouble(POSITION_PRICE_OPEN);
      Log("INGRESSO",DirStr(dir)+" "+DoubleToString(res.volume,2)+"/"+DoubleToString(lot,2)+" lotti eseguito a "+Px(fillPx)+
          " (posizione #"+IntegerToString(pid)+", "+info+"; "+ctx+")");
      if(res.volume>0.0 && res.volume<lot-1e-8)
         Log("FILL_PARZIALE","eseguiti "+DoubleToString(res.volume,2)+" su "+DoubleToString(lot,2)+
             " lotti: nessun ordine integrativo (una sola posizione per segnale; vale 1 ingresso)");
      OnOurFill(pid,dir,"esito invio");
      if(ptk>0) EnsureLevels(ptk,true);
      RecalcCounters();
      Log("CONTATORI",CountersStr());
      return true;
     }
   if(rc==-1)
     {
      if(qOwned) { g_quota.OnOrderTicket(rq,(long)res.order); g_quota.OnUncertain(rq); V3QuotaSave(); }
      Log("INCERTO",DirStr(dir)+" esito non confermato ("+info+"): nessun nuovo invio, verifico posizioni e storico"+
          (qOwned ? "; slot Londra bloccato fino alla riconciliazione" : ""));
      return false;
     }
   if(qOwned) { g_quota.OnNoFill(rq,(long)res.order); V3QuotaSave(); }
   Log("RIFIUTATO",DirStr(dir)+" "+DoubleToString(lot,2)+" lotti rifiutato: "+info+
       ". Conferma "+DirStr(dir)+" conservata; per riprovare serve un nuovo attraversamento del baricentro");
   return false;
  }

//+------------------------------------------------------------------+
//| Esecuzione del segnale (ingresso o inversione)                   |
//+------------------------------------------------------------------+
void ExecuteSignal(int dir)
  {
   string key=SignalKey(dir,g_pendBarTime+g_periodSec);
   DailyLossModule();
   RecalcCounters();
   if(SignalAlreadyExecuted(key)) { Log("BLOCCO","segnale gia' eseguito (chiave '"+key+"'): nessun duplicato"); return; }
   int prof=BV3_ProfileAtSend(g_variant,V3RomeNow());   // v3: profilo dell'istante d'invio
   BmxGateIn gi;
   BmxGateOut out;
   ulong ourTicket=0;
   FillGate(dir,gi,0.0,ourTicket,false,prof);
   double released=0.0;
   if(BmxIsReversal(gi) && ourTicket>0)
     {
      released=PositionMargin(ourTicket);
      FillGate(dir,gi,released,ourTicket,false,prof);
     }
   int act=BmxEntryGate(gi,g_freeW,g_limW,out);
   if(act==BMX_GATE_BLOCK && gi.dailyLossBlocked)
     {
      string kept=(gi.ourCount==1 && !g_dd.locked && !g_dd.liqPending) ? " Posizione #"+IntegerToString((long)ourTicket)+" mantenuta con i suoi SL/TP." : "";
      Log("BLOCCO",DirStr(dir)+" non aperto: "+DdBlockReason()+". Conferma conservata."+kept);
      return;
     }
   // v3: decisione unica (la stessa del pannello) PRIMA di qualsiasi chiusura per inversione:
   // quota Londra, ER/HOLD, WaveTrend, blocchi persistenti e controllo monetario fino agli SL
   bool rev=(act==BMX_GATE_REVERSE);
   double lot=NormalizeLot((act==BMX_GATE_BLOCK) ? BmxPlannedLot(gi) : out.lot);
   BV3_DecisionInput din;
   BV3_Decision dec;
   V3Evaluate(dir,lot,rev,rev ? ourTicket : (ulong)0,act!=BMX_GATE_BLOCK,out.why,false,din,dec);
   V3LogDecision(dir,din,dec);
   if(!BV3_DecisionAllowsSend(dec))
     {
      string keep=(gi.ourCount==1) ? " Posizione #"+IntegerToString((long)ourTicket)+" mantenuta con i suoi SL/TP"+
                  (rev ? " (inversione scartata prima della chiusura)" : "")+"." : "";
      Log("BLOCCO",DirStr(dir)+" non aperto: "+dec.finalLine+". Conferma conservata."+keep+" ("+CountersStr()+")");
      return;
     }
   if(act==BMX_GATE_OPEN) { OpenLeg(dir,lot,key,false,out.sessionClass,prof); return; }
   // inversione: vincoli gia' verificati, ora chiusura del ticket esistente
   if(!PositionSelectByTicket(ourTicket)) { Log("INVERSIONE","posizione da invertire non trovata"); return; }
   long oldId=PositionGetInteger(POSITION_IDENTIFIER);
   double oldOpen=PositionGetDouble(POSITION_PRICE_OPEN);
   ListAdd(g_revPos,oldId,500);
   SaveState();
   string info="";
   string rcmt=g_cmtRev+" "+IntegerToString((long)(g_pendBarTime+g_periodSec));
   int cr=CloseFullyEx(ourTicket,rcmt,info);
   if(cr==2)
     {
      ListRemove(g_revPos,oldId);
      SaveState();
      Log("INVERSIONE","#"+IntegerToString((long)ourTicket)+" chiusa dal broker (SL/TP o altro) prima della chiusura per inversione: "+
          "nessuna nuova apertura, conferma "+DirStr(dir)+" conservata, contatori aggiornati dalla chiusura effettiva");
      RecalcCounters();
      return;
     }
   if(cr==0)
     {
      ListRemove(g_revPos,oldId);
      SaveState();
      Log("INVERSIONE","chiusura di #"+IntegerToString((long)ourTicket)+" non riuscita ("+info+"): posizione mantenuta, nessuna nuova apertura");
      return;
     }
   Log("INVERSIONE","#"+IntegerToString((long)ourTicket)+" ("+DirStr(-dir)+" da "+Px(oldOpen)+") chiusa per inversione: serie SL azzerata");
   RecalcCounters();
   prof=BV3_ProfileAtSend(g_variant,V3RomeNow());
   FillGate(dir,gi,0.0,ourTicket,true,prof);
   act=BmxEntryGate(gi,g_freeW,g_limW,out);
   if(act!=BMX_GATE_OPEN)
     {
      Log("INVERSIONE","chiusura eseguita ma nuova gamba "+DirStr(dir)+" bloccata al ricontrollo: "+out.why+". Resto flat.");
      return;
     }
   lot=NormalizeLot(out.lot);
   V3Evaluate(dir,lot,false,0,true,"",false,din,dec);
   V3LogDecision(dir,din,dec);
   if(!BV3_DecisionAllowsSend(dec))
     {
      Log("INVERSIONE","chiusura eseguita ma nuova gamba "+DirStr(dir)+" bloccata dalla decisione unica: "+dec.finalLine+". Resto flat.");
      return;
     }
   if(!OpenLeg(dir,lot,key,true,out.sessionClass,prof))
      Log("INVERSIONE","chiusura eseguita, apertura "+DirStr(dir)+" non riuscita: resto flat");
  }
void TryExecutePending()
  {
   if(!g_pendActive) return;
   datetime now=NowServer();
   datetime closeT=g_pendBarTime+g_periodSec;
   if(InpMaxSignalDelayMin>0 && now-closeT>(long)InpMaxSignalDelayMin*60)
     {
      Log("BLOCCO","segnale "+DirStr(g_pendDir)+" scaduto: oltre "+IntegerToString(InpMaxSignalDelayMin)+" min dalla chiusura M15");
      g_pendActive=false;
      return;
     }
   if(!BmxDdEntriesAllowed(g_dd))
     {
      Log("BLOCCO","segnale "+DirStr(g_pendDir)+" della barra "+FmtSrvRome(g_pendBarTime)+" invalidato: "+DdBlockReason());
      g_pendActive=false;
      return;
     }
   string vbw="";
   if(V3RiskBlocked(vbw))
     {
      Log("BLOCCO","segnale "+DirStr(g_pendDir)+" della barra "+FmtSrvRome(g_pendBarTime)+" invalidato: "+vbw);
      g_pendActive=false;
      return;
     }
   if(!g_isLeader)
     {
      Log("BLOCCO","segnale "+DirStr(g_pendDir)+" lasciato all'istanza che detiene il lock "+g_lockName);
      g_pendActive=false;
      return;
     }
   int wc=BV3_PendingOnWindowChange(g_variant,g_pendProfile,V3RomeNow());   // v3: cambio di finestra prima dell'invio
   if(wc==2)
     {
      Log("SESSIONE","segnale "+DirStr(g_pendDir)+" della barra "+FmtSrvRome(g_pendBarTime)+" scartato: "+
          (g_variant==BV3_VARIANT_NO_LOND ? "SESSIONE LONDRA ESCLUSA 08:00–15:30 ROMA all'istante d'invio"
                                         : "creato in Londra, invio fuori finestra (profilo non piu' valido)"));
      g_pendActive=false;
      return;
     }
   if(wc==1)
     {
      Log("SESSIONE","segnale "+DirStr(g_pendDir)+" creato fuori Londra, invio in finestra: rivalutato con le regole Londra (quota, ER/HOLD, WT congelati)");
      g_pendProfile=BV3_PROFILE_LONDON;
     }
   string why="";
   if(!TradeTechReady(g_sym,false,why))
     {
      if(why!=g_pendWait) { Log("ATTESA","segnale "+DirStr(g_pendDir)+" in attesa del primo tick negoziabile: "+why); g_pendWait=why; }
      return;
     }
   g_pendActive=false;                       // un solo invio per segnale
   ExecuteSignal(g_pendDir);
  }

//+------------------------------------------------------------------+
//| Liquidazione del venerdi                                         |
//+------------------------------------------------------------------+
void LiqAdd(ulong tk)
  {
   if(ListHas(g_liqPending,(long)tk)) return;
   int n=ArraySize(g_liqPending);
   ArrayResize(g_liqPending,n+1); ArrayResize(g_liqWhy,n+1);
   g_liqPending[n]=(long)tk; g_liqWhy[n]="";
  }
void LiqRemoveAt(int i) { ArrayRemove(g_liqPending,i,1); ArrayRemove(g_liqWhy,i,1); }
void WeekendModule()
  {
   if(!InpWeekendLiquidation) { g_weekendFreeze=false; return; }
   datetime now=NowServer();
   datetime cut=0,reo=0;
   bool fr=InWeekendWindow(g_sym,now,cut,reo);
   if(fr!=g_weekendFreeze)
     {
      if(fr) Log("WEEKEND","cutoff "+g_sym+" "+FmtUtcSrvRome(cut)+": nuovi ingressi bloccati fino alla riapertura "+FmtUtcSrvRome(reo));
      else   Log("WEEKEND","fine blocco weekend: "+g_sym+" riaperto");
      g_weekendFreeze=fr;
     }
   if(!IsLockOwner(g_liqLockName)) return;
   bool changed=false;
   for(int i=PositionsTotal()-1;i>=0;i--)
     {
      ulong tk=PositionGetTicket(i);
      if(tk==0 || ListHas(g_liqPending,(long)tk)) continue;
      string s=PositionGetString(POSITION_SYMBOL);
      long mg=PositionGetInteger(POSITION_MAGIC);
      long pid=PositionGetInteger(POSITION_IDENTIFIER);
      datetime c2=0,r2=0;
      if(!InWeekendWindow(s,now,c2,r2)) continue;
      LiqAdd(tk);
      if(s==g_sym && mg==InpMagic) ListAdd(g_wkdPos,pid,500);
      Log("LIQUIDAZIONE","#"+IntegerToString((long)tk)+" "+s+" magic "+IntegerToString(mg)+" da chiudere (cutoff "+FmtUtcSrvRome(c2)+")");
      changed=true;
     }
   if(ArraySize(g_liqPending)>0 && now-g_liqLastTry>=InpLiquidationRetrySec)
     {
      g_liqLastTry=now;
      for(int j=ArraySize(g_liqPending)-1;j>=0;j--)
        {
         ulong tk=(ulong)g_liqPending[j];
         if(!PositionSelectByTicket(tk))
           {
            Log("LIQUIDAZIONE","#"+IntegerToString((long)tk)+" non piu' aperta: esito verificato");
            LiqRemoveAt(j);
            changed=true;
            continue;
           }
         string s=PositionGetString(POSITION_SYMBOL);
         double vol=PositionGetDouble(POSITION_VOLUME);
         string why="";
         if(!TradeTechReady(s,true,why))
           {
            if(g_liqWhy[j]!=why) { Log("LIQUIDAZIONE","#"+IntegerToString((long)tk)+" "+s+" in attesa: "+why+" (ritento appena possibile)"); g_liqWhy[j]=why; }
            continue;
           }
         MqlTradeResult res;
         string info="";
         int rc=ClosePositionTicket(tk,g_cmtWkd,res,info);
         if(rc==1 && WaitPositionGone(tk))
           {
            Log("LIQUIDAZIONE","#"+IntegerToString((long)tk)+" "+s+" "+DoubleToString(vol,2)+" lotti chiusa a "+
                DoubleToString(res.price,(int)SymbolInfoInteger(s,SYMBOL_DIGITS))+" ("+info+")");
            LiqRemoveAt(j);
            changed=true;
           }
         else
           {
            string w=(rc==1) ? "chiusura parziale o non ancora confermata" : info;
            if(g_liqWhy[j]!=w) { Log("LIQUIDAZIONE","#"+IntegerToString((long)tk)+" "+s+" non chiusa: "+w+" (ritento)"); g_liqWhy[j]=w; }
           }
        }
     }
   if(changed) SaveState();
  }

//+------------------------------------------------------------------+
//| Ciclo principale                                                 |
//+------------------------------------------------------------------+
void Heartbeat()
  {
   g_isLeader=IsLockOwner(g_lockName);        // mantiene vivo l'heartbeat del lock
   DailyLossModule();                          // limite di perdita giornaliera: anche a meta' candela
   WeekendModule();                            // liquidazione: non dipende dallo storico M15
   ManageOurPositions();                       // protezione SL/TP: idem
   V3Periodic();                               // v3: battito, violazioni FTMO osservate, quota Londra
   if(!g_ready && !TryRebuild()) return;
   if(!g_isTester && InpWaitBarAfterReconnect)
     {
      bool conn=(bool)TerminalInfoInteger(TERMINAL_CONNECTED);
      if(!conn) g_wasDisconnected=true;
      else if(g_wasDisconnected)
        {
         g_wasDisconnected=false;
         g_tradeFrom=NowServer();
         if(g_pendActive) { Log("RICONNESSIONE","segnale "+DirStr(g_pendDir)+" non inviato prima della disconnessione: scartato"); g_pendActive=false; }
         Log("RICONNESSIONE","connessione ripristinata: conferme aggiornate dallo storico, si opera dalla prossima M15 chiusa");
        }
     }
   CheckNewBar();
   TryExecutePending();
   DailyLossModule();                          // scatto causato dall'ultima operazione: liquidazione immediata
  }

int OnInit()
  {
   g_isTester=(bool)MQLInfoInteger(MQL_TESTER);
   g_initTime=NowServer();
   g_sym=(BmxTrim(InpSymbol)=="") ? _Symbol : BmxTrim(InpSymbol);
   if(!SymbolSelect(g_sym,true)) { Print("[BMX] simbolo non disponibile: ",g_sym); return INIT_PARAMETERS_INCORRECT; }
   g_tf=InpSignalTF;
   g_periodSec=PeriodSeconds(g_tf);
   if(g_periodSec<=0) { Print("[BMX] timeframe non valido"); return INIT_PARAMETERS_INCORRECT; }
   if(InpBaricentroPeriod<1 || InpBaricentroPeriod>BMX_MAX_PERIOD || InpJawPeriod<1 || InpJawPeriod>BMX_MAX_PERIOD ||
      InpTeethPeriod<1 || InpTeethPeriod>BMX_MAX_PERIOD || InpLipsPeriod<1 || InpLipsPeriod>BMX_MAX_PERIOD ||
      InpJawShift<0 || InpJawShift>=BMX_MAX_PERIOD || InpTeethShift<0 || InpTeethShift>=BMX_MAX_PERIOD ||
      InpLipsShift<0 || InpLipsShift>=BMX_MAX_PERIOD)
     { Print("[BMX] periodi/spostamenti fuori intervallo (1..",BMX_MAX_PERIOD,")"); return INIT_PARAMETERS_INCORRECT; }
   if(InpWarmupBars<100 || InpReplayBars<0 || MaxBarreTraConfermaEBaricentro<-1)
     { Print("[BMX] barre di inizializzazione/replay o MaxBarreTraConfermaEBaricentro non validi"); return INIT_PARAMETERS_INCORRECT; }
   if(InpLotBase<=0.0 || InpLotAfterSLStreak<=0.0 || InpSLStreakForBoost<1 || InpPipSize<=0.0 ||
      InpSLPips<=0.0 || InpTPPips<=0.0 || InpMaxLimitedOpens<0 || InpMinutesBeforeClose<0)
     { Print("[BMX] parametri di rischio non validi"); return INIT_PARAMETERS_INCORRECT; }
   if(!(MaxDailyLossPercent>0.0 && MaxDailyLossPercent<100.0))
     { Print("[BMX] MaxDailyLossPercent deve essere > 0 e < 100 (valore: ",MaxDailyLossPercent,")"); return INIT_PARAMETERS_INCORRECT; }
   string v3err="";
   if(!V3ValidateInputs(v3err)) { Print("[BMX ",BV3_VARIANT_NAME,"] ",v3err); return INIT_PARAMETERS_INCORRECT; }
   string err="";
   if(!BmxParseWindows(InpFreeWindows,g_freeW,err))   { Print("[BMX] fasce libere: ",err); return INIT_PARAMETERS_INCORRECT; }
   if(!BmxParseWindows(InpLimitedWindows,g_limW,err)) { Print("[BMX] fasce fuori fascia: ",err); return INIT_PARAMETERS_INCORRECT; }
   g_romeCutMin=BmxParseHHMM(InpFridayCutoffRome);
   if(g_romeCutMin<0) { Print("[BMX] orario limite del venerdi non valido"); return INIT_PARAMETERS_INCORRECT; }
   int prof=BMX_SRV_NY_CLOSE;
   if(InpServerTz==BMX_TZ_EU_DST) prof=BMX_SRV_EU;
   if(InpServerTz==BMX_TZ_FIXED)  prof=BMX_SRV_FIXED;
   BmxTzConfigure(prof,InpServerBaseOffsetMin,InpServerDstExtraMin);
   if(!BmxParseTzExceptions(InpServerTzExceptions,err)) { Print("[BMX] eccezioni fuso: ",err); return INIT_PARAMETERS_INCORRECT; }
   if(!BmxParseDayExceptions(InpSessionExceptions,err)) { Print("[BMX] eccezioni sessioni: ",err); return INIT_PARAMETERS_INCORRECT; }

   g_digits=(int)SymbolInfoInteger(g_sym,SYMBOL_DIGITS);
   g_point=SymbolInfoDouble(g_sym,SYMBOL_POINT);
   g_tick=SymbolInfoDouble(g_sym,SYMBOL_TRADE_TICK_SIZE);
   if(g_tick<=0.0) g_tick=g_point;
   g_slDist=InpSLPips*InpPipSize;
   g_tpDist=InpTPPips*InpPipSize;
   g_hedging=(AccountInfoInteger(ACCOUNT_MARGIN_MODE)==ACCOUNT_MARGIN_MODE_RETAIL_HEDGING);
   g_login=AccountInfoInteger(ACCOUNT_LOGIN);
   g_cmtEntry=BmxTrim(InpCommentPrefix);
   if(g_cmtEntry=="") g_cmtEntry="BMX";
   g_cmtRev=g_cmtEntry+" REV";
   g_cmtWkd=g_cmtEntry+" WKD";
   g_cmtProt=g_cmtEntry+" PROT";
   g_cmtDD=g_cmtEntry+" DD";
   g_ddCause="DAILY_DD_"+DdPctStr()+"PCT";
   g_instanceId=(double)((ChartID() & 0x1FFFFFFFFFFFFF)+1);
   g_lockName="BMX_L_"+IntegerToString(g_login)+"_"+SanitizeName(g_sym)+"_"+IntegerToString(InpMagic);
   g_liqLockName="BMX_LIQ_"+IntegerToString(g_login);

   // su cambio di grafico/input l'EA non viene ricaricato: le variabili globali vanno azzerate qui
   ArrayResize(g_wkSym,0); ArrayResize(g_wkCalc,0); ArrayResize(g_wkFri,0);
   ArrayResize(g_wkCutC,0); ArrayResize(g_wkReoC,0); ArrayResize(g_wkCutP,0); ArrayResize(g_wkReoP,0);
   ArrayResize(g_lvlTicket,0); ArrayResize(g_lvlLast,0); ArrayResize(g_lvlTries,0);
   ArrayResize(g_liqPending,0); ArrayResize(g_liqWhy,0);
   ArrayResize(g_revPos,0); ArrayResize(g_wkdPos,0); ArrayResize(g_ourIds,0); ArrayResize(g_ddPos,0);
   g_liqLastTry=0;
   g_weekendFreeze=false;
   g_wasDisconnected=false;
   g_isLeader=true;
   g_lastDataMsg="";
   g_eng.Init(MaxBarreTraConfermaEBaricentro,ConsumaConfermaAlFill);
   g_ready=false;
   g_pendActive=false;
   g_lastProcessedBar=0;
   g_lastBar0=0;
   //--- v3: stato del modulo azzerato (l'EA non viene ricaricato al cambio di input)
   V3BuildProfile();
   V3ErInit();
   g_quota.StartDay(0);
   g_quota.Setup(g_login,g_sym,InpMagic,InpLondonMaxEntries);
   ArrayResize(g_profPid,0); ArrayResize(g_profVal,0);
   ArrayResize(g_wt1,0); ArrayResize(g_wt2,0); ArrayResize(g_wtv,0);
   g_sendActive=false; g_sendQuotaOwned=false; g_pendProfile=BV3_PROFILE_ORDINARY;
   g_lastFinal=""; g_quotaLastMsg=""; g_panelLast=0; g_ftmoLastCheck=0; g_quotaLastRec=0; g_riskLastRefresh=0; g_hbLastSave=0;
   g_tdAt=0; g_tradingDays=-1; g_snapHave=false; g_profMismatch=false; g_profMismatchWhy=""; g_commTesterWarned=false; g_ddCorrection=false;
   BV3_CommissionCacheReset();
   LoadState();
   V3RiskLoad();                               // blocco per conto caricato PRIMA del modulo giornaliero

   Log("AVVIO","Baricentro_Momentum_XAUUSD v"+BV3_VERSION+" "+BV3_VARIANT_NAME+" su "+g_sym+" "+EnumToString(g_tf)+", conto "+IntegerToString(g_login)+
       (g_hedging ? " (hedging)" : " (netting)")+", magic "+IntegerToString(InpMagic)+
       ", SL "+DoubleToString(g_slDist,2)+" TP "+DoubleToString(g_tpDist,2)+", lotti "+DoubleToString(InpLotBase,2)+"/"+DoubleToString(InpLotAfterSLStreak,2)+
       ", MaxBarreTraConfermaEBaricentro="+IntegerToString(MaxBarreTraConfermaEBaricentro)+
       ", ConsumaConfermaAlFill="+(ConsumaConfermaAlFill ? "true" : "false"));
   if(g_variant==BV3_VARIANT_NO_LOND)
      Log("AVVIO","variante v3_no_lond: SESSIONE LONDRA ESCLUSA 08:00–15:30 ROMA (controllo alla chiusura M15 e all'invio); nessun filtro WT/ER");
   else
      Log("AVVIO","variante v3: Londra 08:00–15:30 Roma con SL/TP "+DoubleToString(InpLondonSLPips,0)+"/"+DoubleToString(InpLondonTPPips,0)+
          " pip, quota "+(InpLondonQuotaOn ? IntegerToString(InpLondonMaxEntries)+" ingressi effettivi/giorno" : "off")+
          ", ER+HOLD "+(InpLondonER ? "attivo" : "off")+", WaveTrend "+IntegerToString(InpWtChannel)+"/"+IntegerToString(InpWtAverage)+"/"+
          IntegerToString(InpWtSignal)+" "+EnumToString(LondonWTMode)+"; fuori Londra SL/TP "+DoubleToString(InpSLPips,0)+"/"+DoubleToString(InpTPPips,0)+" pip");
   Log("AVVIO","profilo conto: "+V3ProfileStr());
   if(!g_isTester && InpCheckLiveOffset)
     {
      datetime gmt=TimeGMT();
      long live=(long)MathRound((double)(TimeTradeServer()-gmt)/900.0)*900;
      long rule=BmxServerOffsetSec(gmt);
      if(live!=rule)
         Log("FUSO","ATTENZIONE: offset live server-UTC "+DoubleToString(live/3600.0,2)+"h diverso dal profilo "+
             DoubleToString(rule/3600.0,2)+"h: verificare profilo/eccezioni (si usa il profilo configurato)");
      else Log("FUSO","offset server-UTC coerente con il profilo: "+DoubleToString(rule/3600.0,2)+"h");
     }
   g_isLeader=IsLockOwner(g_lockName);
   DdInit();                                   // limite giornaliero: stato del conto o storico
   DailyLossModule();                          // controllo all'avvio (puo' gia' scattare)
   V3AdoptDdLock();                            // v3: scatto del giorno nello stato 1.03 -> blocco per conto
   V3RiskSyncDay();
   V3EvalEquityPath();
   V3RiskSave();
   V3QuotaReconcile(true);
   V3FtmoCheck(true);
   V3LogStatus("avvio");
   if(InpWeekendLiquidation) LogWeekendPlan();
   if(!TryRebuild()) Log("AVVIO","ricostruzione rinviata: storico non ancora disponibile");
   if(!EventSetTimer(1)) Log("AVVIO","ATTENZIONE: timer non avviato, i controlli girano solo sui tick");
   return INIT_SUCCEEDED;
  }

void OnDeinit(const int reason)
  {
   EventKillTimer();
   SaveState();
   DdSave();
   V3RiskSave();
   V3QuotaSave();
   Comment("");
   ReleaseLock(g_lockName);
   ReleaseLock(g_liqLockName);
   Log("STOP","EA fermato (motivo "+IntegerToString(reason)+"), stato salvato");
  }

void OnTick()  { V3RiskRefresh(); Heartbeat(); V3Panel(false); }
void OnTimer() { V3RiskRefresh(); Heartbeat(); V3FtmoCheck(false); V3Panel(false); }   // lettura MetriX solo sul timer

void OnTradeTransaction(const MqlTradeTransaction &trans,const MqlTradeRequest &request,const MqlTradeResult &result)
  {
   if(trans.type!=TRADE_TRANSACTION_DEAL_ADD || trans.deal==0) return;
   if(!HistoryDealSelect(trans.deal)) return;
   ulong d=trans.deal;
   long dtype=HistoryDealGetInteger(d,DEAL_TYPE);
   if(dtype==DEAL_TYPE_BALANCE || dtype==DEAL_TYPE_CREDIT || dtype==DEAL_TYPE_BONUS)
     { DdRefreshFlow(true); return; }           // deposito/prelievo: neutralizzato nel limite giornaliero
   if(HistoryDealGetString(d,DEAL_SYMBOL)!=g_sym) return;
   long entry=HistoryDealGetInteger(d,DEAL_ENTRY);
   long pid=HistoryDealGetInteger(d,DEAL_POSITION_ID);
   long mg=HistoryDealGetInteger(d,DEAL_MAGIC);
   double px=HistoryDealGetDouble(d,DEAL_PRICE);
   double vol=HistoryDealGetDouble(d,DEAL_VOLUME);
   if(entry==DEAL_ENTRY_IN && mg==InpMagic)
     {
      int dir=(HistoryDealGetInteger(d,DEAL_TYPE)==DEAL_TYPE_BUY) ? 1 : -1;
      Log("FILL","deal #"+IntegerToString((long)d)+" "+DirStr(dir)+" "+DoubleToString(vol,2)+" lotti a "+Px(px)+" (posizione #"+IntegerToString(pid)+")");
      V3OnEntryDealTx(d,pid);                    // v3: profilo della posizione e quota Londra (fill tardivi inclusi)
      OnOurFill(pid,dir,"transazione");
      if(g_dd.locked || g_dd.liqPending || V3RiskAwaiting())
        {
         Log("LIMITE_GIORNO","ordine del bot eseguito dopo lo scatto (deal #"+IntegerToString((long)d)+", posizione #"+IntegerToString(pid)+
             "): presa in carico per la chiusura "+g_ddCause);
         g_dd.liqPending=true;
         DdSave();
         DailyLossLiquidate(true);
        }
      return;
     }
   if(entry!=DEAL_ENTRY_OUT && entry!=DEAL_ENTRY_OUT_BY && entry!=DEAL_ENTRY_INOUT) return;
   if(!IsOurPositionId(pid)) return;
   if(!HistoryDealSelect(d)) return;
   int kind=ClassifyExitDeal(d,pid);
   bool stillOpen=PositionOpenById(pid);
   Log("USCITA","posizione #"+IntegerToString(pid)+" deal #"+IntegerToString((long)d)+" "+DoubleToString(vol,2)+" lotti a "+Px(px)+
       " causa "+KindStr(kind)+(stillOpen ? " (parziale, posizione ancora aperta)" : "")+
       ", profitto "+DoubleToString(HistoryDealGetDouble(d,DEAL_PROFIT),2));
   if(!stillOpen)
     {
      RecalcCounters();
      Log("CONTATORI","chiusura #"+IntegerToString(pid)+" registrata come "+KindStr(kind)+": "+CountersStr());
     }
  }
//+------------------------------------------------------------------+

#endif // BV3_EA_BODY_MQH


