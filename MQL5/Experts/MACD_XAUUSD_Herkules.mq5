//+------------------------------------------------------------------+
//|                                        MACD_XAUUSD_Herkules.mq5  |
//|  Expert Advisor per MetaTrader 5                                 |
//|  Segnale: passaggio per lo zero della linea principale MACD M30  |
//+------------------------------------------------------------------+
//  Il file e' volutamente in ASCII puro (nessuna lettera accentata):
//  MetaEditor lo legge correttamente con qualunque code page.
//
//  Struttura del sorgente
//  1. HRK_PURE  : logica pura (calendario, fusi orari, stato del
//                 segnale, livelli SL/TP, validazioni, autotest).
//                 Non usa funzioni di terminale o di trading: lo stesso
//                 testo viene compilato anche fuori da MetaTrader dai
//                 test in MQL5/tests (vedi README).
//  2. input e variabili globali.
//  3. HRK_FUSI  : unica sezione che legge gli input dei fusi orari.
//                 Produce solo testo per il log: segnali, ordini e
//                 prezzi non dipendono da questa sezione.
//  4. segnale, ordini, log dei deal, pannello, eventi MQL5.
//+------------------------------------------------------------------+
#property copyright   "MACD_XAUUSD_Herkules"
#property version     "1.00"
#property description "Incrocio dello zero della linea MACD principale (buffer 0) su M30, XAUUSD."
#property description "Una entrata per incrocio, al massimo una posizione per simbolo, uscite solo TP/SL."
#property description "Ogni evento e' registrato con orario server, UTC, Roma e New York."

#include <Trade\Trade.mqh>

//==================== HRK_PURE_BEGIN ================================
// Logica pura: niente chiamate al terminale. Usata dall'EA e dai test.

#define HRK_EPS_ZERO 1e-10   // |MACD| sotto questa soglia vale zero (solo rumore numerico)

enum ENUM_UNITA_DISTANZA
  {
   PUNTI_MT5 = 0, // PUNTI_MT5: valore x SYMBOL_POINT
   PREZZO    = 1  // PREZZO: valore come variazione diretta della quotazione
  };

enum ENUM_PROFILO_BROKER
  {
   PROFILO_AUTO_LIVE  = 0, // AUTO live: tick fresco confrontato con TimeGMT() (N/D nel tester)
   PROFILO_FISSO      = 1, // FISSO: offset UTC costante (OffsetFissoMinuti)
   PROFILO_STAGIONALE = 2, // STAGIONALE: offset inverno/estate + calendario del broker
   PROFILO_NESSUNO    = 3  // NESSUNO: solo orario server, conversione N/D
  };

enum ENUM_CALENDARIO_BROKER
  {
   CAL_USA = 0, // USA: 2a dom. marzo 07:00 UTC - 1a dom. novembre 06:00 UTC
   CAL_UE  = 1  // UE: ultima dom. marzo 01:00 UTC - ultima dom. ottobre 01:00 UTC
  };

enum ENUM_HRK_CONV
  {
   CONV_OK             = 0,
   CONV_ND_PROFILO     = 1,
   CONV_ND_AMBIGUA     = 2,
   CONV_ND_INESISTENTE = 3
  };

enum ENUM_HRK_CITTA
  {
   CITTA_ROMA     = 0,
   CITTA_NEW_YORK = 1
  };

//--- calendario gregoriano senza dipendenze (algoritmo days-from-civil)
long HrkGiorniDaCivile(const int anno, const int mese, const int giorno)
  {
   long y   = anno - ((mese <= 2) ? 1 : 0);
   long era = ((y >= 0) ? y : y - 399) / 400;
   long yoe = y - era * 400;
   long mp  = (mese > 2) ? mese - 3 : mese + 9;
   long doy = (153 * mp + 2) / 5 + giorno - 1;
   long doe = yoe * 365 + yoe / 4 - yoe / 100 + doy;
   return era * 146097 + doe - 719468;
  }

void HrkCivileDaGiorni(const long giorni, int &anno, int &mese, int &giorno)
  {
   long z   = giorni + 719468;
   long era = ((z >= 0) ? z : z - 146096) / 146097;
   long doe = z - era * 146097;
   long yoe = (doe - doe / 1460 + doe / 36524 - doe / 146096) / 365;
   long doy = doe - (365 * yoe + yoe / 4 - yoe / 100);
   long mp  = (5 * doy + 2) / 153;
   giorno   = (int)(doy - (153 * mp + 2) / 5 + 1);
   mese     = (int)((mp < 10) ? mp + 3 : mp - 9);
   anno     = (int)(yoe + era * 400 + ((mese <= 2) ? 1 : 0));
  }

datetime HrkDataUtc(const int anno, const int mese, const int giorno,
                    const int ora, const int minuti, const int secondi)
  {
   long g = HrkGiorniDaCivile(anno, mese, giorno);
   return (datetime)(g * 86400 + ora * 3600 + minuti * 60 + secondi);
  }

long HrkGiorniEpoca(const datetime t)
  {
   long s = (long)t;
   long g = s / 86400;
   if(s % 86400 < 0)
      g--;
   return g;
  }

// 0 = domenica ... 6 = sabato (1 gennaio 1970 era giovedi')
int HrkGiornoSettimana(const datetime t)
  {
   long g = HrkGiorniEpoca(t);
   return (int)(((g % 7) + 11) % 7);
  }

void HrkScomponi(const datetime t, int &anno, int &mese, int &giorno,
                 int &ora, int &minuti, int &secondi, int &gsett)
  {
   long g   = HrkGiorniEpoca(t);
   long sec = (long)t - g * 86400;
   HrkCivileDaGiorni(g, anno, mese, giorno);
   ora     = (int)(sec / 3600);
   minuti  = (int)((sec % 3600) / 60);
   secondi = (int)(sec % 60);
   gsett   = (int)(((g % 7) + 11) % 7);
  }

int HrkAnno(const datetime t)
  {
   int a = 0, m = 0, g = 0, h = 0, mi = 0, s = 0, gs = 0;
   HrkScomponi(t, a, m, g, h, mi, s, gs);
   return a;
  }

// n-esima domenica del mese, ore 00:00 (scala UTC)
datetime HrkDomenicaN(const int anno, const int mese, const int n)
  {
   datetime primo = HrkDataUtc(anno, mese, 1, 0, 0, 0);
   int gs = HrkGiornoSettimana(primo);
   int giorno = 1 + ((7 - gs) % 7) + 7 * (n - 1);
   return HrkDataUtc(anno, mese, giorno, 0, 0, 0);
  }

// ultima domenica del mese, ore 00:00 (scala UTC)
datetime HrkUltimaDomenica(const int anno, const int mese)
  {
   datetime primoSucc = (mese == 12) ? HrkDataUtc(anno + 1, 1, 1, 0, 0, 0)
                                     : HrkDataUtc(anno, mese + 1, 1, 0, 0, 0);
   datetime ultimo = (datetime)(primoSucc - 86400);
   int gs = HrkGiornoSettimana(ultimo);
   return (datetime)(ultimo - gs * 86400);
  }

//--- ora legale: intervalli [inizio, fine) in UTC, calcolati per l'anno dell'evento
// Roma (regole UE attuali): ultima dom. marzo 01:00 UTC - ultima dom. ottobre 01:00 UTC
datetime HrkInizioLegaleRoma(const int anno) { return (datetime)(HrkUltimaDomenica(anno, 3) + 3600); }
datetime HrkFineLegaleRoma(const int anno)   { return (datetime)(HrkUltimaDomenica(anno, 10) + 3600); }

// New York: dal 2007 2a dom. marzo 07:00 UTC - 1a dom. novembre 06:00 UTC;
// 1987-2006: 1a dom. aprile 07:00 UTC - ultima dom. ottobre 06:00 UTC
datetime HrkInizioLegaleNY(const int anno)
  {
   if(anno >= 2007)
      return (datetime)(HrkDomenicaN(anno, 3, 2) + 7 * 3600);
   return (datetime)(HrkDomenicaN(anno, 4, 1) + 7 * 3600);
  }

datetime HrkFineLegaleNY(const int anno)
  {
   if(anno >= 2007)
      return (datetime)(HrkDomenicaN(anno, 11, 1) + 6 * 3600);
   return (datetime)(HrkUltimaDomenica(anno, 10) + 6 * 3600);
  }

bool HrkRomaLegale(const datetime utc)
  {
   int anno = HrkAnno(utc);
   return (utc >= HrkInizioLegaleRoma(anno) && utc < HrkFineLegaleRoma(anno));
  }

bool HrkNewYorkLegale(const datetime utc)
  {
   int anno = HrkAnno(utc);
   return (utc >= HrkInizioLegaleNY(anno) && utc < HrkFineLegaleNY(anno));
  }

bool HrkCittaLegale(const int citta, const datetime utc)
  {
   if(citta == CITTA_ROMA)
      return HrkRomaLegale(utc);
   return HrkNewYorkLegale(utc);
  }

// Offset della citta' (secondi, locale = UTC + offset). valido=false se l'anno
// e' fuori dalle regole implementate (Roma dal 1996, New York dal 1987).
int HrkOffsetCittaSec(const int citta, const datetime utc, bool &valido, string &sigla)
  {
   int anno = HrkAnno(utc);
   valido = true;
   if(citta == CITTA_ROMA)
     {
      if(anno < 1996)
        {
         valido = false;
         sigla = "";
         return 0;
        }
      if(HrkRomaLegale(utc))
        {
         sigla = "CEST";
         return 7200;
        }
      sigla = "CET";
      return 3600;
     }
   if(anno < 1987)
     {
      valido = false;
      sigla = "";
      return 0;
     }
   if(HrkNewYorkLegale(utc))
     {
      sigla = "EDT";
      return -14400;
     }
   sigla = "EST";
   return -18000;
  }

// Ora locale della citta' (orologio a muro) -> UTC. Gestisce l'ora ripetuta
// (AMBIGUA) e l'ora saltata (INESISTENTE) dei cambi d'ora.
int HrkLocaleCittaAUtc(const int citta, const datetime locale, datetime &utc)
  {
   int offStd = (citta == CITTA_ROMA) ? 3600 : -18000;
   int offDst = (citta == CITTA_ROMA) ? 7200 : -14400;
   datetime u1 = (datetime)(locale - offStd);
   datetime u2 = (datetime)(locale - offDst);
   bool v1 = !HrkCittaLegale(citta, u1);
   bool v2 =  HrkCittaLegale(citta, u2);
   utc = 0;
   if(v1 && v2)
      return CONV_ND_AMBIGUA;
   if(!v1 && !v2)
      return CONV_ND_INESISTENTE;
   utc = v1 ? u1 : u2;
   return CONV_OK;
  }

bool HrkBrokerLegale(const datetime utc, const int calendario)
  {
   if(calendario == CAL_UE)
      return HrkRomaLegale(utc);
   return HrkNewYorkLegale(utc);
  }

// Orario server -> UTC secondo un profilo esplicito (FISSO o STAGIONALE).
// Il profilo AUTO viene risolto dal chiamante (offset rilevato live).
int HrkServerAUtc(const datetime server, const int tipo, const int offFissoMin,
                  const int offInvMin, const int offEstMin, const int calendario,
                  datetime &utc, int &offSec)
  {
   utc = 0;
   offSec = 0;
   if(tipo == PROFILO_FISSO)
     {
      offSec = offFissoMin * 60;
      utc = (datetime)(server - offSec);
      return CONV_OK;
     }
   if(tipo == PROFILO_STAGIONALE)
     {
      int oInv = offInvMin * 60;
      int oEst = offEstMin * 60;
      if(oInv == oEst)
        {
         offSec = oInv;
         utc = (datetime)(server - oInv);
         return CONV_OK;
        }
      datetime u1 = (datetime)(server - oInv);
      datetime u2 = (datetime)(server - oEst);
      bool v1 = !HrkBrokerLegale(u1, calendario);
      bool v2 =  HrkBrokerLegale(u2, calendario);
      if(v1 && v2)
         return CONV_ND_AMBIGUA;
      if(!v1 && !v2)
         return CONV_ND_INESISTENTE;
      if(v1)
        {
         utc = u1;
         offSec = oInv;
        }
      else
        {
         utc = u2;
         offSec = oEst;
        }
      return CONV_OK;
     }
   return CONV_ND_PROFILO;
  }

string HrkTestoEsitoConv(const int esito)
  {
   if(esito == CONV_ND_PROFILO)
      return "profilo broker mancante";
   if(esito == CONV_ND_AMBIGUA)
      return "ora server ripetuta al cambio d'ora del broker (ambigua)";
   if(esito == CONV_ND_INESISTENTE)
      return "ora server inesistente per il profilo indicato (verificare il profilo)";
   return "";
  }

//--- formattazione
string HrkFmtOffset(const int sec)
  {
   string segno = (sec < 0) ? "-" : "+";
   int a = (sec < 0) ? -sec : sec;
   return segno + IntegerToString(a / 3600, 2, '0') + ":" + IntegerToString((a % 3600) / 60, 2, '0');
  }

// "lun 09/03/2026 15:30:00" (+ ".123" se ms >= 0)
string HrkFmtDataOra(const datetime t, const int ms)
  {
   int a = 0, m = 0, g = 0, h = 0, mi = 0, s = 0, gs = 0;
   HrkScomponi(t, a, m, g, h, mi, s, gs);
   string giorni[7] = {"dom", "lun", "mar", "mer", "gio", "ven", "sab"};
   string r = giorni[gs] + " " + IntegerToString(g, 2, '0') + "/" + IntegerToString(m, 2, '0') + "/" +
              IntegerToString(a, 4, '0') + " " + IntegerToString(h, 2, '0') + ":" +
              IntegerToString(mi, 2, '0') + ":" + IntegerToString(s, 2, '0');
   if(ms >= 0)
      r = r + "." + IntegerToString(ms, 3, '0');
   return r;
  }

// Identificativo della barra = ora di apertura, "2026.03.09 15:00"
string HrkIdBarra(const datetime apertura)
  {
   int a = 0, m = 0, g = 0, h = 0, mi = 0, s = 0, gs = 0;
   HrkScomponi(apertura, a, m, g, h, mi, s, gs);
   return IntegerToString(a, 4, '0') + "." + IntegerToString(m, 2, '0') + "." + IntegerToString(g, 2, '0') +
          " " + IntegerToString(h, 2, '0') + ":" + IntegerToString(mi, 2, '0');
  }

string HrkFmtCitta(const int citta, const datetime utc, const int ms)
  {
   bool valido = false;
   string sigla = "";
   int off = HrkOffsetCittaSec(citta, utc, valido, sigla);
   if(!valido)
      return "N/D (regole ora legale non disponibili per l'anno)";
   return HrkFmtDataOra((datetime)(utc + off), ms) + " " + sigla + " (" + HrkFmtOffset(off) + ")";
  }

// Blocco orari di un evento: server, UTC, Roma, New York (data, ora, offset)
string HrkFmtBlocco(const datetime server, const int ms, const int esito,
                    const datetime utc, const int offServer, const string motivo)
  {
   string r = "server " + HrkFmtDataOra(server, ms);
   if(esito != CONV_OK)
      return r + " (offset N/D) | UTC N/D | Roma N/D | New York N/D | conversione N/D: " + motivo;
   r = r + " (" + HrkFmtOffset(offServer) + ") | UTC " + HrkFmtDataOra(utc, ms);
   r = r + " | Roma " + HrkFmtCitta(CITTA_ROMA, utc, ms);
   r = r + " | New York " + HrkFmtCitta(CITTA_NEW_YORK, utc, ms);
   return r;
  }

//--- stato del segnale MACD (solo barre chiuse)
int HrkSegno(const double v)
  {
   if(v > HRK_EPS_ZERO)
      return 1;
   if(v < -HRK_EPS_ZERO)
      return -1;
   return 0;
  }

string HrkFmtMacd(const double v, const int decimali)
  {
   if(HrkSegno(v) == 0)
      return "0";
   string segno = (v > 0.0) ? "+" : "";
   return segno + DoubleToString(v, decimali);
  }

struct HrkStatoSegnale
  {
   bool              pronto;               // stato ricostruito dallo storico
   int               ultimoSegno;          // -1, +1; 0 = ancora ignoto
   double            ultimoValoreNonZero;  // ultimo MACD chiuso diverso da zero
   datetime          barraUltimoNonZero;   // sua ora di apertura
   datetime          ultimaBarraElaborata; // ora di apertura dell'ultima barra chiusa consumata
   int               zeriConsecutivi;      // barre a zero dopo l'ultimo valore non nullo
  };

void HrkStatoReset(HrkStatoSegnale &st)
  {
   st.pronto = false;
   st.ultimoSegno = 0;
   st.ultimoValoreNonZero = 0.0;
   st.barraUltimoNonZero = 0;
   st.ultimaBarraElaborata = 0;
   st.zeriConsecutivi = 0;
  }

// Ricostruzione dallo storico: aggiorna lo stato senza generare segnali.
void HrkStatoAlimenta(HrkStatoSegnale &st, const datetime barra, const double valore)
  {
   if(barra <= st.ultimaBarraElaborata)
      return;
   st.ultimaBarraElaborata = barra;
   int s = HrkSegno(valore);
   if(s == 0)
     {
      st.zeriConsecutivi++;
      return;
     }
   st.ultimoSegno = s;
   st.ultimoValoreNonZero = valore;
   st.barraUltimoNonZero = barra;
   st.zeriConsecutivi = 0;
  }

// Barra appena chiusa: +1 = BUY (da negativo a positivo), -1 = SELL (da positivo
// a negativo), 0 = nessun segnale. Uno zero conserva l'ultimo segno noto. Una
// barra gia' elaborata (tick ripetuti, riavvio) non produce mai un secondo segnale.
int HrkElaboraBarra(HrkStatoSegnale &st, const datetime barra, const double valore,
                    double &valorePrec, datetime &barraPrec, int &zeriIntermedi)
  {
   valorePrec = st.ultimoValoreNonZero;
   barraPrec = st.barraUltimoNonZero;
   zeriIntermedi = st.zeriConsecutivi;
   if(!st.pronto || barra <= st.ultimaBarraElaborata)
      return 0;
   st.ultimaBarraElaborata = barra;
   int s = HrkSegno(valore);
   if(s == 0)
     {
      st.zeriConsecutivi++;
      return 0;
     }
   int segnale = 0;
   if(st.ultimoSegno < 0 && s > 0)
      segnale = 1;
   else
      if(st.ultimoSegno > 0 && s < 0)
         segnale = -1;
   st.ultimoSegno = s;
   st.ultimoValoreNonZero = valore;
   st.barraUltimoNonZero = barra;
   st.zeriConsecutivi = 0;
   return segnale;
  }

//--- posizione unica della strategia
string HrkMotivoPosizione(const bool hedging, const int posStrategia, const int posSimbolo,
                          const int ordiniStrategia)
  {
   if(ordiniStrategia > 0)
      return "ordine della strategia ancora in attesa";
   if(hedging)
     {
      if(posStrategia > 0)
         return "posizione aperta";
      return "";
     }
   if(posSimbolo > 0)
      return "posizione aperta sul simbolo (conto netting)";
   return "";
  }

//--- prezzi, volumi e livelli
long HrkPunti(const double differenza, const double point)
  {
   return (long)MathRound(differenza / point);
  }

bool HrkSuGriglia(const double prezzo, const double passo)
  {
   double k = prezzo / passo;
   return (MathAbs(k - MathRound(k)) <= 1e-6);
  }

double HrkAllineaGriglia(const double prezzo, const double passo, const int digits)
  {
   return NormalizeDouble(MathRound(prezzo / passo) * passo, digits);
  }

string HrkValidaQuotazione(const double bid, const double ask, const double point,
                           const int spreadMaxPunti, int &spreadPunti)
  {
   spreadPunti = 0;
   if(bid <= 0.0 || ask <= 0.0)
      return "quotazione non valida (Bid o Ask nulli)";
   if(ask < bid)
      return "quotazione non valida (Ask minore del Bid)";
   spreadPunti = (int)HrkPunti(ask - bid, point);
   if(spreadMaxPunti > 0 && spreadPunti > spreadMaxPunti)
      return "spread troppo alto";
   return "";
  }

string HrkValidaVolume(const double volume, const double vmin, const double vmax,
                       const double vstep, const double vlimite)
  {
   if(volume <= 0.0)
      return "volume non positivo";
   if(vmin > 0.0 && volume < vmin - 1e-9)
      return "volume sotto il minimo del simbolo";
   if(vmax > 0.0 && volume > vmax + 1e-9)
      return "volume sopra il massimo del simbolo";
   if(vstep > 0.0)
     {
      double k = volume / vstep;
      if(MathAbs(k - MathRound(k)) > 1e-7)
         return "volume non multiplo dello step del simbolo";
     }
   if(vlimite > 0.0 && volume > vlimite + 1e-9)
      return "volume oltre il limite complessivo del simbolo";
   return "";
  }

// Calcola SL/TP dalla quotazione di riferimento (Ask per BUY, Bid per SELL).
// Non arrotonda mai in silenzio: se un livello non cade sulla griglia del tick
// il segnale va saltato (nessun allargamento automatico delle distanze).
string HrkPreparaLivelli(const int dir, const double riferimento, const double valoreSL,
                         const double valoreTP, const int unita, const double point,
                         const double tickSize, const int digits,
                         double &sl, double &tp, string &dettagli)
  {
   sl = 0.0;
   tp = 0.0;
   double passo = (tickSize > 0.0) ? tickSize : point;
   double dSL = (unita == PUNTI_MT5) ? valoreSL * point : valoreSL;
   double dTP = (unita == PUNTI_MT5) ? valoreTP * point : valoreTP;
   double slGrezzo = (dir > 0) ? riferimento - dSL : riferimento + dSL;
   double tpGrezzo = (dir > 0) ? riferimento + dTP : riferimento - dTP;
   dettagli = "riferimento " + DoubleToString(riferimento, digits) +
              ", distanza SL " + DoubleToString(dSL, digits + 2) +
              ", distanza TP " + DoubleToString(dTP, digits + 2) +
              ", SL calcolato " + DoubleToString(slGrezzo, digits + 3) +
              ", TP calcolato " + DoubleToString(tpGrezzo, digits + 3) +
              ", tick size " + DoubleToString(passo, digits + 2);
   if(dSL <= 0.0 || dTP <= 0.0)
      return "distanze SL/TP non positive";
   if(slGrezzo <= 0.0 || tpGrezzo <= 0.0)
      return "livelli SL/TP non positivi";
   if(!HrkSuGriglia(slGrezzo, passo))
      return "SL fuori dalla griglia del tick";
   if(!HrkSuGriglia(tpGrezzo, passo))
      return "TP fuori dalla griglia del tick";
   sl = HrkAllineaGriglia(slGrezzo, passo, digits);
   tp = HrkAllineaGriglia(tpGrezzo, passo, digits);
   return "";
  }

// Valida SL/TP sia sul lato di riferimento sia sul lato di chiusura del mercato
// (Bid per BUY, Ask per SELL) con la distanza minima SYMBOL_TRADE_STOPS_LEVEL.
string HrkValidaStop(const int dir, const double sl, const double tp, const double bid,
                     const double ask, const int stopsLevelPunti, const double point,
                     const int digits, string &dettagli)
  {
   int minimo = (stopsLevelPunti > 1) ? stopsLevelPunti : 1;
   long slRif = 0, tpRif = 0, slChi = 0, tpChi = 0;
   if(dir > 0)
     {
      slRif = HrkPunti(ask - sl, point);
      tpRif = HrkPunti(tp - ask, point);
      slChi = HrkPunti(bid - sl, point);
      tpChi = HrkPunti(tp - bid, point);
      dettagli = "Ask " + DoubleToString(ask, digits) + ", Bid " + DoubleToString(bid, digits) +
                 ", SL " + DoubleToString(sl, digits) + " (" + IntegerToString(slChi) + " pt dal Bid)" +
                 ", TP " + DoubleToString(tp, digits) + " (" + IntegerToString(tpChi) + " pt dal Bid)" +
                 ", minimo " + IntegerToString(minimo) + " pt (stops level " + IntegerToString(stopsLevelPunti) + " pt)";
      if(slRif < 1)
         return "SL non sotto l'Ask";
      if(tpRif < 1)
         return "TP non sopra l'Ask";
      if(slChi < minimo)
         return "SL troppo vicino al Bid";
      if(tpChi < minimo)
         return "TP troppo vicino al Bid";
      return "";
     }
   slRif = HrkPunti(sl - bid, point);
   tpRif = HrkPunti(bid - tp, point);
   slChi = HrkPunti(sl - ask, point);
   tpChi = HrkPunti(ask - tp, point);
   dettagli = "Bid " + DoubleToString(bid, digits) + ", Ask " + DoubleToString(ask, digits) +
              ", SL " + DoubleToString(sl, digits) + " (" + IntegerToString(slChi) + " pt dall'Ask)" +
              ", TP " + DoubleToString(tp, digits) + " (" + IntegerToString(tpChi) + " pt dall'Ask)" +
              ", minimo " + IntegerToString(minimo) + " pt (stops level " + IntegerToString(stopsLevelPunti) + " pt)";
   if(slRif < 1)
      return "SL non sopra il Bid";
   if(tpRif < 1)
      return "TP non sotto il Bid";
   if(slChi < minimo)
      return "SL troppo vicino all'Ask";
   if(tpChi < minimo)
      return "TP troppo vicino all'Ask";
   return "";
  }

//--- autotest (eseguito in OnInit e dai test esterni)
void HrkVerifica(const bool condizione, const string nome, int &passati, int &falliti)
  {
   if(condizione)
     {
      passati++;
      return;
     }
   falliti++;
   HrkLog("[AUTOTEST] FALLITO: " + nome);
  }

void HrkVerificaTesto(const string ottenuto, const string atteso, const string nome,
                      int &passati, int &falliti)
  {
   if(ottenuto == atteso)
     {
      passati++;
      return;
     }
   falliti++;
   HrkLog("[AUTOTEST] FALLITO: " + nome + " | atteso '" + atteso + "' | ottenuto '" + ottenuto + "'");
  }

// Data di partenza a New York -> Roma
void HrkCasoNYRoma(const int a, const int m, const int g, const int h, const int mi,
                   const string attesoNY, const string attesoRoma, int &p, int &f)
  {
   datetime utc = 0;
   int esito = HrkLocaleCittaAUtc(CITTA_NEW_YORK, HrkDataUtc(a, m, g, h, mi, 0), utc);
   string nome = "New York " + attesoNY;
   HrkVerifica(esito == CONV_OK, nome + ": conversione univoca", p, f);
   HrkVerificaTesto(HrkFmtCitta(CITTA_NEW_YORK, utc, -1), attesoNY, nome + " -> New York", p, f);
   HrkVerificaTesto(HrkFmtCitta(CITTA_ROMA, utc, -1), attesoRoma, nome + " -> Roma", p, f);
  }

void HrkCasoUtc(const int citta, const int a, const int m, const int g, const int h,
                const int mi, const int s, const string atteso, int &p, int &f)
  {
   datetime utc = HrkDataUtc(a, m, g, h, mi, s);
   string nomeCitta = (citta == CITTA_ROMA) ? "Roma" : "New York";
   HrkVerificaTesto(HrkFmtCitta(citta, utc, -1), atteso, "UTC " + HrkFmtDataOra(utc, -1) + " -> " + nomeCitta, p, f);
  }

void HrkCasoLocale(const int citta, const int a, const int m, const int g, const int h,
                   const int mi, const int esitoAtteso, const string nome, int &p, int &f)
  {
   datetime utc = 0;
   int esito = HrkLocaleCittaAUtc(citta, HrkDataUtc(a, m, g, h, mi, 0), utc);
   HrkVerifica(esito == esitoAtteso, nome, p, f);
  }

void HrkCasoServer(const int tipo, const int offFisso, const int offInv, const int offEst,
                   const int cal, const datetime server, const int esitoAtteso,
                   const datetime utcAtteso, const int offAtteso, const string nome, int &p, int &f)
  {
   datetime utc = 0;
   int off = 0;
   int esito = HrkServerAUtc(server, tipo, offFisso, offInv, offEst, cal, utc, off);
   bool ok = (esito == esitoAtteso);
   if(ok && esito == CONV_OK)
      ok = (utc == utcAtteso && off == offAtteso);
   HrkVerifica(ok, nome, p, f);
  }

// Esiti di una sequenza di chiusure M30: "B" = BUY, "S" = SELL, "." = niente
string HrkEsitiSequenza(const int n, const double v0, const double v1, const double v2,
                        const double v3, const double v4)
  {
   HrkStatoSegnale st;
   HrkStatoReset(st);
   st.pronto = true;
   double valori[5];
   valori[0] = v0;
   valori[1] = v1;
   valori[2] = v2;
   valori[3] = v3;
   valori[4] = v4;
   datetime base = HrkDataUtc(2026, 3, 9, 13, 0, 0);
   string esiti = "";
   for(int i = 0; i < n && i < 5; i++)
     {
      double vp = 0.0;
      datetime bp = 0;
      int zi = 0;
      int s = HrkElaboraBarra(st, (datetime)(base + i * 1800), valori[i], vp, bp, zi);
      if(s > 0)
         esiti = esiti + "B";
      else
         if(s < 0)
            esiti = esiti + "S";
         else
            esiti = esiti + ".";
     }
   return esiti;
  }

void HrkCasoLivelli(const int dir, const int unita, const string attesoSL, const string attesoTP,
                    const string nome, int &p, int &f)
  {
   double sl = 0.0, tp = 0.0;
   string det = "";
   string motivo = HrkPreparaLivelli(dir, 3000.00, 15, 15, unita, 0.01, 0.01, 2, sl, tp, det);
   HrkVerificaTesto(motivo, "", nome + ": livelli accettabili", p, f);
   HrkVerificaTesto(DoubleToString(sl, 2), attesoSL, nome + ": SL", p, f);
   HrkVerificaTesto(DoubleToString(tp, 2), attesoTP, nome + ": TP", p, f);
  }

bool HrkAutotest(int &passati, int &falliti)
  {
   passati = 0;
   falliti = 0;
   int p = 0, f = 0;

//--- casi orari con data di partenza a New York
   HrkCasoNYRoma(2026, 3, 6, 9, 30, "ven 06/03/2026 09:30:00 EST (-05:00)", "ven 06/03/2026 15:30:00 CET (+01:00)", p, f);
   HrkCasoNYRoma(2026, 3, 9, 9, 30, "lun 09/03/2026 09:30:00 EDT (-04:00)", "lun 09/03/2026 14:30:00 CET (+01:00)", p, f);
   HrkCasoNYRoma(2026, 3, 30, 9, 30, "lun 30/03/2026 09:30:00 EDT (-04:00)", "lun 30/03/2026 15:30:00 CEST (+02:00)", p, f);
   HrkCasoNYRoma(2026, 10, 26, 9, 30, "lun 26/10/2026 09:30:00 EDT (-04:00)", "lun 26/10/2026 14:30:00 CET (+01:00)", p, f);
   HrkCasoNYRoma(2026, 11, 2, 9, 30, "lun 02/11/2026 09:30:00 EST (-05:00)", "lun 02/11/2026 15:30:00 CET (+01:00)", p, f);
   HrkCasoNYRoma(2026, 7, 15, 20, 30, "mer 15/07/2026 20:30:00 EDT (-04:00)", "gio 16/07/2026 02:30:00 CEST (+02:00)", p, f);

//--- un secondo prima / esattamente alla transizione (inizio incluso, fine esclusa)
   HrkCasoUtc(CITTA_ROMA, 2026, 3, 29, 0, 59, 59, "dom 29/03/2026 01:59:59 CET (+01:00)", p, f);
   HrkCasoUtc(CITTA_ROMA, 2026, 3, 29, 1, 0, 0, "dom 29/03/2026 03:00:00 CEST (+02:00)", p, f);
   HrkCasoUtc(CITTA_ROMA, 2026, 10, 25, 0, 59, 59, "dom 25/10/2026 02:59:59 CEST (+02:00)", p, f);
   HrkCasoUtc(CITTA_ROMA, 2026, 10, 25, 1, 0, 0, "dom 25/10/2026 02:00:00 CET (+01:00)", p, f);
   HrkCasoUtc(CITTA_NEW_YORK, 2026, 3, 8, 6, 59, 59, "dom 08/03/2026 01:59:59 EST (-05:00)", p, f);
   HrkCasoUtc(CITTA_NEW_YORK, 2026, 3, 8, 7, 0, 0, "dom 08/03/2026 03:00:00 EDT (-04:00)", p, f);
   HrkCasoUtc(CITTA_NEW_YORK, 2026, 11, 1, 5, 59, 59, "dom 01/11/2026 01:59:59 EDT (-04:00)", p, f);
   HrkCasoUtc(CITTA_NEW_YORK, 2026, 11, 1, 6, 0, 0, "dom 01/11/2026 01:00:00 EST (-05:00)", p, f);
   HrkCasoUtc(CITTA_ROMA, 2027, 3, 28, 0, 59, 59, "dom 28/03/2027 01:59:59 CET (+01:00)", p, f);
   HrkCasoUtc(CITTA_ROMA, 2027, 3, 28, 1, 0, 0, "dom 28/03/2027 03:00:00 CEST (+02:00)", p, f);
   HrkCasoUtc(CITTA_NEW_YORK, 2027, 3, 14, 6, 59, 59, "dom 14/03/2027 01:59:59 EST (-05:00)", p, f);
   HrkCasoUtc(CITTA_NEW_YORK, 2027, 3, 14, 7, 0, 0, "dom 14/03/2027 03:00:00 EDT (-04:00)", p, f);
   HrkCasoUtc(CITTA_NEW_YORK, 2026, 12, 31, 23, 30, 0, "gio 31/12/2026 18:30:00 EST (-05:00)", p, f);
   HrkCasoUtc(CITTA_ROMA, 2026, 12, 31, 23, 30, 0, "ven 01/01/2027 00:30:00 CET (+01:00)", p, f);

//--- ore locali ripetute o saltate
   HrkCasoLocale(CITTA_NEW_YORK, 2026, 11, 1, 1, 30, CONV_ND_AMBIGUA, "New York 01/11/2026 01:30 ambigua", p, f);
   HrkCasoLocale(CITTA_NEW_YORK, 2026, 3, 8, 2, 30, CONV_ND_INESISTENTE, "New York 08/03/2026 02:30 inesistente", p, f);
   HrkCasoLocale(CITTA_ROMA, 2026, 10, 25, 2, 30, CONV_ND_AMBIGUA, "Roma 25/10/2026 02:30 ambigua", p, f);
   HrkCasoLocale(CITTA_ROMA, 2026, 3, 29, 2, 30, CONV_ND_INESISTENTE, "Roma 29/03/2026 02:30 inesistente", p, f);

//--- profili broker
   datetime s0930 = HrkDataUtc(2026, 3, 9, 15, 30, 0);
   HrkCasoServer(PROFILO_FISSO, 120, 0, 0, CAL_USA, s0930, CONV_OK, HrkDataUtc(2026, 3, 9, 13, 30, 0), 7200, "FISSO +120: server 15:30 -> UTC 13:30", p, f);
   HrkCasoServer(PROFILO_STAGIONALE, 0, 120, 180, CAL_USA, HrkDataUtc(2026, 3, 9, 16, 30, 0), CONV_OK, HrkDataUtc(2026, 3, 9, 13, 30, 0), 10800, "STAGIONALE USA estate", p, f);
   HrkCasoServer(PROFILO_STAGIONALE, 0, 120, 180, CAL_USA, HrkDataUtc(2026, 3, 6, 16, 30, 0), CONV_OK, HrkDataUtc(2026, 3, 6, 14, 30, 0), 7200, "STAGIONALE USA inverno", p, f);
   HrkCasoServer(PROFILO_STAGIONALE, 0, 120, 180, CAL_USA, HrkDataUtc(2026, 3, 8, 8, 59, 59), CONV_OK, HrkDataUtc(2026, 3, 8, 6, 59, 59), 7200, "STAGIONALE USA prima del cambio di marzo", p, f);
   HrkCasoServer(PROFILO_STAGIONALE, 0, 120, 180, CAL_USA, HrkDataUtc(2026, 3, 8, 9, 30, 0), CONV_ND_INESISTENTE, 0, 0, "STAGIONALE USA ora saltata", p, f);
   HrkCasoServer(PROFILO_STAGIONALE, 0, 120, 180, CAL_USA, HrkDataUtc(2026, 3, 8, 10, 0, 0), CONV_OK, HrkDataUtc(2026, 3, 8, 7, 0, 0), 10800, "STAGIONALE USA dopo il cambio di marzo", p, f);
   HrkCasoServer(PROFILO_STAGIONALE, 0, 120, 180, CAL_USA, HrkDataUtc(2026, 11, 1, 7, 59, 59), CONV_OK, HrkDataUtc(2026, 11, 1, 4, 59, 59), 10800, "STAGIONALE USA prima del cambio di novembre", p, f);
   HrkCasoServer(PROFILO_STAGIONALE, 0, 120, 180, CAL_USA, HrkDataUtc(2026, 11, 1, 8, 30, 0), CONV_ND_AMBIGUA, 0, 0, "STAGIONALE USA ora ripetuta", p, f);
   HrkCasoServer(PROFILO_STAGIONALE, 0, 120, 180, CAL_USA, HrkDataUtc(2026, 11, 1, 9, 0, 0), CONV_OK, HrkDataUtc(2026, 11, 1, 7, 0, 0), 7200, "STAGIONALE USA dopo il cambio di novembre", p, f);
   HrkCasoServer(PROFILO_STAGIONALE, 0, 120, 180, CAL_UE, HrkDataUtc(2026, 3, 29, 3, 30, 0), CONV_ND_INESISTENTE, 0, 0, "STAGIONALE UE ora saltata", p, f);
   HrkCasoServer(PROFILO_STAGIONALE, 0, 120, 180, CAL_UE, HrkDataUtc(2026, 10, 25, 3, 30, 0), CONV_ND_AMBIGUA, 0, 0, "STAGIONALE UE ora ripetuta", p, f);
   HrkCasoServer(PROFILO_STAGIONALE, 0, 120, 180, CAL_UE, HrkDataUtc(2026, 7, 15, 12, 0, 0), CONV_OK, HrkDataUtc(2026, 7, 15, 9, 0, 0), 10800, "STAGIONALE UE estate", p, f);
   HrkCasoServer(PROFILO_NESSUNO, 0, 0, 0, CAL_USA, s0930, CONV_ND_PROFILO, 0, 0, "profilo NESSUNO -> N/D", p, f);
   HrkCasoServer(PROFILO_AUTO_LIVE, 0, 0, 0, CAL_USA, s0930, CONV_ND_PROFILO, 0, 0, "profilo AUTO non risolto -> N/D", p, f);

//--- riga di log dell'esempio (server UTC+2, 9 marzo 2026)
   HrkVerificaTesto(HrkFmtBlocco(s0930, -1, CONV_OK, HrkDataUtc(2026, 3, 9, 13, 30, 0), 7200, ""),
                    "server lun 09/03/2026 15:30:00 (+02:00) | UTC lun 09/03/2026 13:30:00 | Roma lun 09/03/2026 14:30:00 CET (+01:00) | New York lun 09/03/2026 09:30:00 EDT (-04:00)",
                    "blocco orari chiusura M30 dell'esempio", p, f);
   HrkVerificaTesto(HrkFmtBlocco(HrkDataUtc(2026, 3, 9, 15, 30, 2), 0, CONV_OK, HrkDataUtc(2026, 3, 9, 13, 30, 2), 7200, ""),
                    "server lun 09/03/2026 15:30:02.000 (+02:00) | UTC lun 09/03/2026 13:30:02.000 | Roma lun 09/03/2026 14:30:02.000 CET (+01:00) | New York lun 09/03/2026 09:30:02.000 EDT (-04:00)",
                    "blocco orari deal 2 secondi dopo", p, f);
   HrkVerificaTesto(HrkFmtBlocco(s0930, -1, CONV_ND_PROFILO, 0, 0, HrkTestoEsitoConv(CONV_ND_PROFILO)),
                    "server lun 09/03/2026 15:30:00 (offset N/D) | UTC N/D | Roma N/D | New York N/D | conversione N/D: profilo broker mancante",
                    "blocco orari con conversione N/D", p, f);
   HrkVerificaTesto(HrkIdBarra(HrkDataUtc(2026, 3, 9, 15, 0, 0)), "2026.03.09 15:00", "identificativo barra", p, f);
   HrkVerificaTesto(HrkFmtOffset(-16200), "-04:30", "offset con mezz'ora", p, f);

//--- segnale MACD su chiusure successive
   HrkVerificaTesto(HrkEsitiSequenza(2, -0.12, 0.03, 0, 0, 0), ".B", "-0.12 -> +0.03 apre BUY", p, f);
   HrkVerificaTesto(HrkEsitiSequenza(3, 0.08, 0.0, -0.02, 0, 0), "..S", "+0.08 -> 0 -> -0.02 apre SELL", p, f);
   HrkVerificaTesto(HrkEsitiSequenza(3, -0.05, 0.0, -0.01, 0, 0), "...", "-0.05 -> 0 -> -0.01 nessun ordine", p, f);
   HrkVerificaTesto(HrkEsitiSequenza(5, 0.10, 0.0, 0.0, 0.0, -0.10), "....S", "zeri consecutivi conservano l'ultimo segno", p, f);
   HrkVerificaTesto(HrkEsitiSequenza(4, 0.0, 0.0, 0.04, -0.01, 0), "...S", "segno iniziale ignoto: il primo valore non apre ordini", p, f);
   HrkVerificaTesto(HrkEsitiSequenza(5, -0.2, 0.1, -0.1, 0.1, 0.2), ".BSB.", "incroci alternati", p, f);
   HrkVerificaTesto(HrkFmtMacd(-0.12, 2) + " " + HrkFmtMacd(0.03, 2) + " " + HrkFmtMacd(0.0, 2), "-0.12 +0.03 0", "formato valori MACD", p, f);

//--- tick ripetuti e riavvio sulla stessa barra
   HrkStatoSegnale a;
   HrkStatoReset(a);
   a.pronto = true;
   datetime t1 = HrkDataUtc(2026, 3, 9, 14, 30, 0);
   datetime t2 = (datetime)(t1 + 1800);
   datetime t3 = (datetime)(t2 + 1800);
   datetime t4 = (datetime)(t3 + 1800);
   double vp = 0.0;
   datetime bp = 0;
   int zi = 0;
   HrkElaboraBarra(a, t1, -0.12, vp, bp, zi);
   HrkVerifica(HrkElaboraBarra(a, t2, 0.03, vp, bp, zi) == 1, "BUY sulla barra di conferma", p, f);
   HrkVerifica(vp == -0.12 && bp == t1 && zi == 0, "valore precedente riportato nel log", p, f);
   HrkVerifica(HrkElaboraBarra(a, t2, 0.03, vp, bp, zi) == 0, "tick ripetuto sulla stessa barra: nessun secondo segnale", p, f);
   HrkStatoSegnale b;
   HrkStatoReset(b);
   HrkStatoAlimenta(b, t1, -0.12);
   HrkStatoAlimenta(b, t2, 0.03);
   b.pronto = true;
   HrkVerifica(b.ultimoSegno == 1 && b.ultimaBarraElaborata == t2, "ricostruzione dello stato dallo storico", p, f);
   HrkVerifica(HrkElaboraBarra(b, t2, 0.03, vp, bp, zi) == 0, "riavvio a meta' candela: nessun ordine duplicato", p, f);
   HrkVerifica(HrkElaboraBarra(b, t3, 0.05, vp, bp, zi) == 0, "dopo il riavvio: stesso segno, nessun segnale", p, f);
   HrkVerifica(HrkElaboraBarra(b, t4, -0.01, vp, bp, zi) == -1, "dopo il riavvio: nuovo incrocio SELL", p, f);
   HrkStatoSegnale c;
   HrkStatoReset(c);
   HrkStatoAlimenta(c, t1, 0.08);
   HrkStatoAlimenta(c, t2, 0.0);
   HrkStatoAlimenta(c, t3, 0.0);
   c.pronto = true;
   HrkVerifica(c.ultimoSegno == 1 && c.zeriConsecutivi == 2, "ricostruzione con zeri finali conserva il segno", p, f);
   HrkVerifica(HrkElaboraBarra(c, t4, -0.02, vp, bp, zi) == -1 && zi == 2, "SELL dopo due zeri, zeri intermedi riportati", p, f);
   HrkStatoSegnale d;
   HrkStatoReset(d);
   HrkVerifica(HrkElaboraBarra(d, t1, 0.05, vp, bp, zi) == 0, "stato non pronto: nessun segnale", p, f);

//--- una posizione della strategia
   HrkVerificaTesto(HrkMotivoPosizione(true, 1, 1, 0), "posizione aperta", "hedging: posizione della strategia aperta", p, f);
   HrkVerificaTesto(HrkMotivoPosizione(true, 0, 3, 0), "", "hedging: posizioni di altri magic non bloccano", p, f);
   HrkVerificaTesto(HrkMotivoPosizione(false, 0, 1, 0), "posizione aperta sul simbolo (conto netting)", "netting: posizione esistente sul simbolo", p, f);
   HrkVerificaTesto(HrkMotivoPosizione(false, 0, 0, 1), "ordine della strategia ancora in attesa", "ordine in attesa", p, f);
   HrkVerificaTesto(HrkMotivoPosizione(false, 0, 0, 0), "", "netting: nessuna posizione", p, f);

//--- livelli SL/TP (entrata di riferimento 3000.00, point e tick size 0.01)
   HrkCasoLivelli(1, PUNTI_MT5, "2999.85", "3000.15", "BUY PUNTI_MT5", p, f);
   HrkCasoLivelli(-1, PUNTI_MT5, "3000.15", "2999.85", "SELL PUNTI_MT5", p, f);
   HrkCasoLivelli(1, PREZZO, "2985.00", "3015.00", "BUY PREZZO", p, f);
   HrkCasoLivelli(-1, PREZZO, "3015.00", "2985.00", "SELL PREZZO", p, f);
   double sl = 0.0, tp = 0.0;
   string det = "";
   HrkVerificaTesto(HrkPreparaLivelli(1, 3000.00, 15, 15, PUNTI_MT5, 0.01, 0.10, 2, sl, tp, det),
                    "SL fuori dalla griglia del tick", "griglia tick 0.10: 15 punti rifiutati", p, f);
   HrkVerificaTesto(HrkPreparaLivelli(1, 3000.00, 20, 30, PUNTI_MT5, 0.01, 0.10, 2, sl, tp, det),
                    "", "griglia tick 0.10: 20/30 punti accettati", p, f);

//--- stop troppo vicini e lato di chiusura
   string dv = "";
   HrkVerificaTesto(HrkValidaStop(1, 2999.85, 3000.15, 2999.80, 3000.00, 0, 0.01, 2, dv), "SL troppo vicino al Bid", "BUY con spread 20 pt: SL sopra il Bid", p, f);
   HrkVerificaTesto(HrkValidaStop(1, 2999.85, 3000.15, 2999.95, 3000.00, 0, 0.01, 2, dv), "", "BUY con spread 5 pt e stops level 0", p, f);
   HrkVerificaTesto(HrkValidaStop(1, 2999.85, 3000.15, 2999.95, 3000.00, 20, 0.01, 2, dv), "SL troppo vicino al Bid", "BUY con stops level 20 pt", p, f);
   HrkVerificaTesto(HrkValidaStop(-1, 3000.15, 2999.85, 3000.00, 3000.20, 0, 0.01, 2, dv), "SL troppo vicino all'Ask", "SELL con spread 20 pt: SL sotto l'Ask", p, f);
   HrkVerificaTesto(HrkValidaStop(-1, 3015.00, 2985.00, 3000.00, 3000.20, 50, 0.01, 2, dv), "", "SELL PREZZO con stops level 50 pt", p, f);
   HrkVerificaTesto(HrkValidaStop(-1, 3015.00, 3000.10, 3000.00, 3000.20, 0, 0.01, 2, dv), "TP non sotto il Bid", "SELL con TP sopra il Bid", p, f);

//--- quotazione e volume
   int spr = 0;
   HrkVerificaTesto(HrkValidaQuotazione(2999.80, 3000.00, 0.01, 0, spr), "", "spread senza limite", p, f);
   HrkVerifica(spr == 20, "spread calcolato in punti", p, f);
   HrkVerificaTesto(HrkValidaQuotazione(2999.80, 3000.00, 0.01, 10, spr), "spread troppo alto", "spread oltre il massimo", p, f);
   HrkVerificaTesto(HrkValidaQuotazione(0.0, 3000.00, 0.01, 0, spr), "quotazione non valida (Bid o Ask nulli)", "Bid nullo", p, f);
   HrkVerificaTesto(HrkValidaVolume(0.50, 0.01, 100.0, 0.01, 0.0), "", "volume 0.50 valido", p, f);
   HrkVerificaTesto(HrkValidaVolume(0.50, 1.00, 100.0, 0.01, 0.0), "volume sotto il minimo del simbolo", "volume sotto il minimo", p, f);
   HrkVerificaTesto(HrkValidaVolume(0.50, 0.01, 0.20, 0.01, 0.0), "volume sopra il massimo del simbolo", "volume sopra il massimo", p, f);
   HrkVerificaTesto(HrkValidaVolume(0.55, 0.10, 100.0, 0.10, 0.0), "volume non multiplo dello step del simbolo", "volume fuori step", p, f);
   HrkVerificaTesto(HrkValidaVolume(0.50, 0.01, 100.0, 0.01, 0.30), "volume oltre il limite complessivo del simbolo", "volume oltre il limite", p, f);

   passati = p;
   falliti = f;
   return (f == 0);
  }
//==================== HRK_PURE_END ==================================

//+------------------------------------------------------------------+
//| Input                                                            |
//+------------------------------------------------------------------+
input group "Strategia MACD (calcolo sempre su PERIOD_M30)"
input int                    MacdVeloce          = 12;          // MacdVeloce: periodo EMA veloce
input int                    MacdLento           = 26;          // MacdLento: periodo EMA lenta
input int                    MacdSegnale         = 9;           // MacdSegnale: periodo linea segnale (non usata per entrare)
input ENUM_APPLIED_PRICE     MacdPrezzo          = PRICE_CLOSE; // MacdPrezzo: prezzo applicato

input group "Ordini"
input double                 VolumeLotti         = 0.50;        // VolumeLotti: volume fisso (non scala con il saldo)
input ulong                  MagicNumber         = 20260309;    // MagicNumber
input double                 TakeProfit          = 15;          // TakeProfit (unita' scelta in UnitaDistanza)
input double                 StopLoss            = 15;          // StopLoss (unita' scelta in UnitaDistanza)
input ENUM_UNITA_DISTANZA    UnitaDistanza       = PUNTI_MT5;   // UnitaDistanza
input int                    DeviazionePunti     = 30;          // DeviazionePunti: slippage massimo richiesto (punti MT5)
input int                    SpreadMaxPunti      = 0;           // SpreadMaxPunti: spread massimo (0 = nessun limite)

input group "Fusi orari (solo log: non cambiano segnali, ordini ne' prezzi)"
input ENUM_PROFILO_BROKER    ProfiloBroker       = PROFILO_AUTO_LIVE; // ProfiloBroker
input int                    OffsetFissoMinuti   = 120;         // OffsetFissoMinuti (profilo FISSO, es. 120 = UTC+2)
input int                    OffsetInvernoMinuti = 120;         // OffsetInvernoMinuti (profilo STAGIONALE)
input int                    OffsetEstateMinuti  = 180;         // OffsetEstateMinuti (profilo STAGIONALE)
input ENUM_CALENDARIO_BROKER CalendarioBroker    = CAL_USA;     // CalendarioBroker (profilo STAGIONALE)
input bool                   VerificaProfiloLive = true;        // VerificaProfiloLive: in live confronta il profilo con l'offset rilevato

input group "Diagnostica"
input bool                   LogOgniBarra        = false;       // LogOgniBarra: registra il MACD di ogni barra M30 chiusa
input bool                   Autotest            = true;        // Autotest: verifiche interne in OnInit (se fallisce l'EA non parte)
input bool                   Pannello            = true;        // Pannello: commento sul grafico con stato e orari
input bool                   Marcatori           = true;        // Marcatori: frecce sulle candele M30 di conferma

//+------------------------------------------------------------------+
//| Costanti e variabili globali                                     |
//+------------------------------------------------------------------+
#define HRK_TF            PERIOD_M30
#define HRK_MAX_STORICO   5000   // barre M30 chiuse lette per ricostruire lo stato
#define HRK_TOLL_OFFSET   90     // s: scarto massimo tra tick fresco e TimeGMT() arrotondato
#define HRK_FINESTRA_AUTO 43200  // s: un offset rilevato live vale per eventi entro 12 ore

CTrade                  g_trade;
int                     g_hMacd = INVALID_HANDLE;
HrkStatoSegnale         g_stato;
bool                    g_tester = false;
bool                    g_hedging = true;
ENUM_ORDER_TYPE_FILLING g_filling = ORDER_FILLING_FOK;
string                  g_nomeFilling = "FOK";
double                  g_point = 0.0;
double                  g_tickSize = 0.0;
int                     g_digits = 2;
int                     g_decimaliMacd = 5;

datetime                g_barraCorrente = 0;     // apertura della barra M30 in corso
bool                    g_barraValutata = false; // la barra appena chiusa e' stata consumata
bool                    g_attesaLoggata = false;

// offset del broker rilevato live (sezione HRK_FUSI)
bool                    g_profiloValido = true;
bool                    g_offLiveValido = false;
int                     g_offLiveSec = 0;
datetime                g_offLiveServer = 0;
datetime                g_offAvvisoServer = 0;
datetime                g_offAvvisoProfilo = 0;
bool                    g_offProfiloConfermato = false;

// ordine in corso e posizione della strategia
string                  g_idBarraOrdine = "";
double                  g_quotaOrdine = 0.0;
double                  g_slRichiesto = 0.0;
double                  g_tpRichiesto = 0.0;
ulong                   g_dealIngressoLoggato = 0;
ulong                   g_dealUscitaLoggato = 0;
ulong                   g_posizioneCorrente = 0;
string                  g_idBarraPosizione = "";
ulong                   g_posSLTPDaLeggere = 0;
int                     g_dirSLTPDaLeggere = 0;
double                  g_prezzoSLTPDaLeggere = 0.0;
bool                    g_protezioneTentata = false;

string                  g_ultimoEvento = "nessuno";
ulong                   g_ultimoPannello = 0;

string NomeEA()
  {
   return "MACD_XAUUSD_Herkules";
  }

void HrkLog(string testo)
  {
   Print(testo);
  }

//==================== HRK_FUSI_BEGIN ================================
// Unica sezione che legge gli input dei fusi orari. Restituisce solo testo
// per log e pannello: nessuna decisione di trading passa da qui.

bool ProfiloParametriValidi(string &motivo)
  {
   motivo = "";
   if(ProfiloBroker == PROFILO_FISSO)
     {
      if(OffsetFissoMinuti < -720 || OffsetFissoMinuti > 840 || OffsetFissoMinuti % 15 != 0)
         motivo = "OffsetFissoMinuti deve essere tra -720 e +840 e multiplo di 15";
     }
   if(ProfiloBroker == PROFILO_STAGIONALE)
     {
      if(OffsetInvernoMinuti < -720 || OffsetInvernoMinuti > 840 || OffsetInvernoMinuti % 15 != 0 ||
         OffsetEstateMinuti < -720 || OffsetEstateMinuti > 840 || OffsetEstateMinuti % 15 != 0)
         motivo = "OffsetInvernoMinuti/OffsetEstateMinuti devono essere tra -720 e +840 e multipli di 15";
     }
   return (motivo == "");
  }

int ConvertiServerUtc(const datetime server, datetime &utc, int &offSec, string &motivo)
  {
   motivo = "";
   utc = 0;
   offSec = 0;
   if(!g_profiloValido)
     {
      motivo = "parametri del profilo broker non validi";
      return CONV_ND_PROFILO;
     }
   if(ProfiloBroker == PROFILO_AUTO_LIVE)
     {
      if(g_tester)
        {
         motivo = "profilo AUTO non disponibile nello Strategy Tester (impostare FISSO o STAGIONALE)";
         return CONV_ND_PROFILO;
        }
      if(!g_offLiveValido)
        {
         motivo = "offset del broker non ancora rilevato su un tick fresco";
         return CONV_ND_PROFILO;
        }
      long distanza = (long)server - (long)g_offLiveServer;
      if(distanza < 0)
         distanza = -distanza;
      if(distanza > HRK_FINESTRA_AUTO)
        {
         motivo = "evento a oltre 12 ore dal rilevamento live (possibile cambio d'ora nel mezzo)";
         return CONV_ND_PROFILO;
        }
      offSec = g_offLiveSec;
      utc = (datetime)(server - offSec);
      return CONV_OK;
     }
   int esito = HrkServerAUtc(server, (int)ProfiloBroker, OffsetFissoMinuti, OffsetInvernoMinuti,
                             OffsetEstateMinuti, (int)CalendarioBroker, utc, offSec);
   if(esito != CONV_OK)
      motivo = HrkTestoEsitoConv(esito);
   return esito;
  }

string BloccoOrari(const datetime server, const int ms)
  {
   datetime utc = 0;
   int off = 0;
   string motivo = "";
   int esito = ConvertiServerUtc(server, utc, off, motivo);
   return HrkFmtBlocco(server, ms, esito, utc, off, motivo);
  }

string DescrizioneProfilo()
  {
   if(!g_profiloValido)
      return "profilo non valido: conversione N/D";
   if(ProfiloBroker == PROFILO_FISSO)
      return "FISSO UTC" + HrkFmtOffset(OffsetFissoMinuti * 60);
   if(ProfiloBroker == PROFILO_STAGIONALE)
      return "STAGIONALE inverno UTC" + HrkFmtOffset(OffsetInvernoMinuti * 60) + " / estate UTC" +
             HrkFmtOffset(OffsetEstateMinuti * 60) + ", calendario " + ((CalendarioBroker == CAL_UE) ? "UE" : "USA");
   if(ProfiloBroker == PROFILO_NESSUNO)
      return "NESSUNO: solo orario server";
   if(g_tester)
      return "AUTO: N/D nello Strategy Tester";
   if(!g_offLiveValido)
      return "AUTO live: in attesa di un tick fresco";
   return "AUTO live: UTC" + HrkFmtOffset(g_offLiveSec) + " rilevato alle " + HrkFmtDataOra(g_offLiveServer, -1) + " server";
  }

void LogProfiloAvvio()
  {
   string motivo = "";
   g_profiloValido = ProfiloParametriValidi(motivo);
   if(!g_profiloValido)
      Print("[AVVISO] " + motivo + ": conversione oraria N/D, i segnali vengono comunque valutati");
   Print("[AVVIO] fusi orari | profilo broker: " + DescrizioneProfilo() +
         " | Italia = Europe/Rome (CET UTC+1 / CEST UTC+2) | USA = America/New_York (EST UTC-5 / EDT UTC-4)");
   if(g_tester && ProfiloBroker == PROFILO_AUTO_LIVE)
      Print("[AVVISO] Strategy Tester: TimeGMT() coincide con l'ora server simulata, quindi il profilo AUTO non puo' rilevare l'offset. Gli orari saranno 'conversione N/D'. Impostare ProfiloBroker = FISSO o STAGIONALE.");
  }

// Rilevamento dell'offset del broker su un tick fresco confrontato con TimeGMT().
// Richiede l'orologio del computer/VPS sincronizzato. Mai nello Strategy Tester.
void AggiornaOffsetLive(const MqlTick &tick)
  {
   if(g_tester)
      return;
   if(ProfiloBroker != PROFILO_AUTO_LIVE && !(VerificaProfiloLive && ProfiloBroker != PROFILO_NESSUNO))
      return;
   datetime gmt = TimeGMT();
   if(tick.time <= 0 || gmt <= 0)
      return;
   long ritardo = (long)TimeCurrent() - (long)tick.time;
   if(ritardo > 60)
      return; // tick non fresco
   long diff = (long)tick.time - (long)gmt;
   long arrotondato = (long)MathRound((double)diff / 900.0) * 900;
   long residuo = diff - arrotondato;
   if(residuo < 0)
      residuo = -residuo;
   if(residuo > HRK_TOLL_OFFSET || arrotondato > 14 * 3600 || arrotondato < -12 * 3600)
     {
      long trascorso = (long)tick.time - (long)g_offAvvisoServer;
      if(g_offAvvisoServer == 0 || trascorso > 600)
        {
         g_offAvvisoServer = tick.time;
         Print("[OFFSET] rilevamento non affidabile: tick server " + HrkFmtDataOra(tick.time, (int)(tick.time_msc % 1000)) +
               ", TimeGMT() " + HrkFmtDataOra(gmt, -1) + ", differenza " + IntegerToString(diff) +
               " s, scarto dal quarto d'ora " + IntegerToString(residuo) +
               " s. Sincronizzare l'orologio del computer/VPS oppure impostare il profilo manualmente.");
        }
      return;
     }
   int nuovo = (int)arrotondato;
   if(!g_offLiveValido || nuovo != g_offLiveSec)
      Print("[OFFSET] offset del broker rilevato live: UTC" + HrkFmtOffset(nuovo) + " | tick server " +
            HrkFmtDataOra(tick.time, (int)(tick.time_msc % 1000)) + " | TimeGMT() " + HrkFmtDataOra(gmt, -1) +
            " | scarto " + IntegerToString(residuo) + " s");
   g_offLiveValido = true;
   g_offLiveSec = nuovo;
   g_offLiveServer = tick.time;

   if(VerificaProfiloLive && (ProfiloBroker == PROFILO_FISSO || ProfiloBroker == PROFILO_STAGIONALE) && g_profiloValido)
     {
      datetime utc = 0;
      int off = 0;
      int esito = HrkServerAUtc(tick.time, (int)ProfiloBroker, OffsetFissoMinuti, OffsetInvernoMinuti,
                                OffsetEstateMinuti, (int)CalendarioBroker, utc, off);
      if(esito != CONV_OK)
         return;
      if(off != nuovo)
        {
         long trascorso = (long)tick.time - (long)g_offAvvisoProfilo;
         if(g_offAvvisoProfilo == 0 || trascorso > 3600)
           {
            g_offAvvisoProfilo = tick.time;
            Print("[AVVISO] il profilo broker indica UTC" + HrkFmtOffset(off) + " ma il tick fresco indica UTC" +
                  HrkFmtOffset(nuovo) + ": controllare il profilo (gli orari nel log seguono il profilo impostato)");
           }
        }
      else
         if(!g_offProfiloConfermato)
           {
            g_offProfiloConfermato = true;
            Print("[OFFSET] profilo broker confermato dal tick fresco: UTC" + HrkFmtOffset(off));
           }
     }
  }
//==================== HRK_FUSI_END ==================================

//+------------------------------------------------------------------+
//| Utilita'                                                         |
//+------------------------------------------------------------------+
string FmtPrezzo(const double v)
  {
   return DoubleToString(v, g_digits);
  }

string FmtPunti(const long punti)
  {
   string segno = (punti > 0) ? "+" : "";
   return segno + IntegerToString(punti) + " pt";
  }

string Lato(const int dir)
  {
   return (dir > 0) ? "BUY" : "SELL";
  }

void Marcatore(const datetime barra, const int dir, const string testo, const color colore)
  {
   if(!Marcatori)
      return;
   string nome = "HRK_" + HrkIdBarra(barra);
   int shift = iBarShift(_Symbol, HRK_TF, barra, true);
   double prezzo = 0.0;
   if(shift >= 0)
      prezzo = (dir > 0) ? iLow(_Symbol, HRK_TF, shift) : iHigh(_Symbol, HRK_TF, shift);
   if(prezzo <= 0.0)
      return;
   ObjectDelete(0, nome);
   if(!ObjectCreate(0, nome, OBJ_ARROW, 0, barra, prezzo))
      return;
   ObjectSetInteger(0, nome, OBJPROP_ARROWCODE, (dir > 0) ? 233 : 234);
   ObjectSetInteger(0, nome, OBJPROP_ANCHOR, (dir > 0) ? ANCHOR_TOP : ANCHOR_BOTTOM);
   ObjectSetInteger(0, nome, OBJPROP_COLOR, colore);
   ObjectSetInteger(0, nome, OBJPROP_WIDTH, 2);
   ObjectSetInteger(0, nome, OBJPROP_SELECTABLE, false);
   ObjectSetString(0, nome, OBJPROP_TOOLTIP, Lato(dir) + " | conferma barra M30 " + HrkIdBarra(barra) + " | " + testo);
  }

//+------------------------------------------------------------------+
//| Indicatore e stato del segnale                                   |
//+------------------------------------------------------------------+
bool IndicatorePronto(string &perche)
  {
   if(!SeriesInfoInteger(_Symbol, HRK_TF, SERIES_SYNCHRONIZED))
     {
      perche = "serie M30 non ancora sincronizzata";
      return false;
     }
   int barre = Bars(_Symbol, HRK_TF);
   int calcolate = BarsCalculated(g_hMacd);
   int minimo = MacdLento + MacdSegnale + 2;
   if(barre < minimo)
     {
      perche = "storico M30 insufficiente (" + IntegerToString(barre) + " barre)";
      return false;
     }
   if(calcolate < barre)
     {
      perche = "MACD non ancora calcolato (BarsCalculated " + IntegerToString(calcolate) + " su " +
               IntegerToString(barre) + " barre)";
      return false;
     }
   return true;
  }

bool LeggiMacdChiusa(const datetime barra, double &valore, string &perche)
  {
   double buf[];
   datetime tempi[];
   ResetLastError();
   if(CopyBuffer(g_hMacd, 0, 1, 1, buf) != 1)
     {
      perche = "CopyBuffer MAIN_LINE non riuscita (errore " + IntegerToString(GetLastError()) + ")";
      return false;
     }
   if(CopyTime(_Symbol, HRK_TF, 1, 1, tempi) != 1 || tempi[0] != barra)
     {
      perche = "CopyTime non allineata alla barra appena chiusa";
      return false;
     }
   if(buf[0] == EMPTY_VALUE || !MathIsValidNumber(buf[0]))
     {
      perche = "valore MACD non valido";
      return false;
     }
   valore = buf[0];
   return true;
  }

// All'avvio o dopo barre perse: stato dalle barre chiuse, nessun ordine.
bool RicostruisciStato(const string motivo)
  {
   int calcolate = BarsCalculated(g_hMacd);
   int n = calcolate - 1;
   if(n > HRK_MAX_STORICO)
      n = HRK_MAX_STORICO;
   if(n < 1)
      return false;
   double valori[];
   datetime tempi[];
   ResetLastError();
   int nv = CopyBuffer(g_hMacd, 0, 1, n, valori);
   int nt = CopyTime(_Symbol, HRK_TF, 1, n, tempi);
   if(nv != n || nt != n)
     {
      Print("[STATO] ricostruzione rinviata: copiati " + IntegerToString(nv) + " valori e " + IntegerToString(nt) +
            " orari su " + IntegerToString(n) + " (errore " + IntegerToString(GetLastError()) + ")");
      return false;
     }
   HrkStatoSegnale nuovo;
   HrkStatoReset(nuovo);
   int validi = 0;
   int segnoPrimaUltima = 0;
   for(int i = 0; i < n; i++)
     {
      if(valori[i] == EMPTY_VALUE || !MathIsValidNumber(valori[i]))
         continue;
      if(i == n - 1)
         segnoPrimaUltima = nuovo.ultimoSegno;
      HrkStatoAlimenta(nuovo, tempi[i], valori[i]);
      validi++;
     }
   if(validi == 0)
      return false;
   nuovo.ultimaBarraElaborata = tempi[n - 1];
   nuovo.pronto = true;
   g_stato = nuovo;
   g_barraCorrente = iTime(_Symbol, HRK_TF, 0);

   string segno = (g_stato.ultimoSegno > 0) ? "positivo" : ((g_stato.ultimoSegno < 0) ? "negativo" : "ignoto");
   string testo = "[STATO] ricostruito (" + motivo + ") da " + IntegerToString(validi) + " barre M30 chiuse" +
                  " | ultima barra chiusa " + HrkIdBarra(tempi[n - 1]) + " MACD " + HrkFmtMacd(valori[n - 1], g_decimaliMacd) +
                  " | ultimo segno noto " + segno;
   if(g_stato.barraUltimoNonZero > 0)
      testo = testo + " (barra " + HrkIdBarra(g_stato.barraUltimoNonZero) + " " +
              HrkFmtMacd(g_stato.ultimoValoreNonZero, g_decimaliMacd) + ")";
   int segnoUltima = HrkSegno(valori[n - 1]);
   if(segnoPrimaUltima != 0 && segnoUltima != 0 && segnoUltima != segnoPrimaUltima)
      testo = testo + " | l'incrocio sulla barra " + HrkIdBarra(tempi[n - 1]) +
              " e' precedente all'avvio: non viene eseguito";
   Print(testo + " | nessun ordine: attendo un nuovo incrocio");
   g_ultimoEvento = "stato ricostruito (" + motivo + ")";
   return true;
  }

void LogBarra(const datetime barra, const double valore)
  {
   string nota = "";
   if(HrkSegno(valore) == 0)
     {
      string segno = "ignoto";
      if(g_stato.ultimoSegno > 0)
         segno = "+";
      if(g_stato.ultimoSegno < 0)
         segno = "-";
      nota = " | zero: conservato l'ultimo segno noto (" + segno + ")";
     }
   Print("[BARRA] barra " + HrkIdBarra(barra) + " | chiusura M30 | " +
         BloccoOrari((datetime)(barra + PeriodSeconds(HRK_TF)), -1) + " | MACD " + HrkFmtMacd(valore, g_decimaliMacd) + nota);
  }

void ProcessaBarreM30(const MqlTick &tick)
  {
   datetime t0 = iTime(_Symbol, HRK_TF, 0);
   if(t0 <= 0)
      return;
   if(t0 != g_barraCorrente)
     {
      g_barraCorrente = t0;
      g_barraValutata = false;
      g_attesaLoggata = false;
     }
   if(g_barraValutata)
      return;

   string perche = "";
   if(!IndicatorePronto(perche))
     {
      if(!g_attesaLoggata)
        {
         Print("[ATTESA DATI] barra M30 " + HrkIdBarra(t0) + ": " + perche + "; nuovo tentativo ai tick successivi");
         g_attesaLoggata = true;
        }
      return;
     }

   if(!g_stato.pronto)
     {
      if(RicostruisciStato("avvio"))
         g_barraValutata = true;
      return;
     }

   datetime t1 = iTime(_Symbol, HRK_TF, 1);
   if(t1 <= 0)
      return;
   if(t1 <= g_stato.ultimaBarraElaborata)
     {
      g_barraValutata = true;
      return;
     }

   int shiftUltima = iBarShift(_Symbol, HRK_TF, g_stato.ultimaBarraElaborata, true);
   if(shiftUltima != 2)
     {
      Print("[STATO] continuita' persa: ultima barra elaborata " + HrkIdBarra(g_stato.ultimaBarraElaborata) +
            " (shift " + IntegerToString(shiftUltima) + "), barra appena chiusa " + HrkIdBarra(t1) +
            ". Barre perse (disconnessione o dati in ritardo): ricostruisco lo stato e attendo un nuovo incrocio");
      if(RicostruisciStato("barre perse"))
         g_barraValutata = true;
      return;
     }

   double v1 = 0.0;
   if(!LeggiMacdChiusa(t1, v1, perche))
     {
      if(!g_attesaLoggata)
        {
         Print("[ATTESA DATI] barra M30 " + HrkIdBarra(t1) + ": " + perche + "; nuovo tentativo ai tick successivi");
         g_attesaLoggata = true;
        }
      return;
     }

   double vPrec = 0.0;
   datetime bPrec = 0;
   int zeri = 0;
   int segnale = HrkElaboraBarra(g_stato, t1, v1, vPrec, bPrec, zeri);
   g_barraValutata = true;

   if(LogOgniBarra)
      LogBarra(t1, v1);
   if(segnale == 0)
      return;
   GestisciSegnale(segnale, t1, vPrec, bPrec, zeri, v1, tick);
  }

//+------------------------------------------------------------------+
//| Ordini                                                           |
//+------------------------------------------------------------------+
void ContaPosizioni(int &posStrategia, int &posSimbolo, int &ordiniStrategia)
  {
   posStrategia = 0;
   posSimbolo = 0;
   ordiniStrategia = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0 || PositionGetString(POSITION_SYMBOL) != _Symbol)
         continue;
      posSimbolo++;
      if((ulong)PositionGetInteger(POSITION_MAGIC) == MagicNumber)
         posStrategia++;
     }
   for(int i = OrdersTotal() - 1; i >= 0; i--)
     {
      ulong ticket = OrderGetTicket(i);
      if(ticket == 0 || OrderGetString(ORDER_SYMBOL) != _Symbol)
         continue;
      if((ulong)OrderGetInteger(ORDER_MAGIC) == MagicNumber)
         ordiniStrategia++;
     }
  }

string MotivoPermessi(const int dir)
  {
   if(!TerminalInfoInteger(TERMINAL_TRADE_ALLOWED))
      return "trading algoritmico disabilitato nel terminale (pulsante Algo Trading)";
   if(!MQLInfoInteger(MQL_TRADE_ALLOWED))
      return "trading algoritmico non consentito nelle proprieta' dell'EA";
   if(!AccountInfoInteger(ACCOUNT_TRADE_ALLOWED))
      return "trading non consentito sul conto";
   if(!AccountInfoInteger(ACCOUNT_TRADE_EXPERT))
      return "trading tramite Expert Advisor non consentito dal broker";
   long modo = SymbolInfoInteger(_Symbol, SYMBOL_TRADE_MODE);
   if(modo == SYMBOL_TRADE_MODE_DISABLED)
      return "simbolo non negoziabile";
   if(modo == SYMBOL_TRADE_MODE_CLOSEONLY)
      return "simbolo in sola chiusura";
   if(dir > 0 && modo == SYMBOL_TRADE_MODE_SHORTONLY)
      return "simbolo negoziabile solo in SELL";
   if(dir < 0 && modo == SYMBOL_TRADE_MODE_LONGONLY)
      return "simbolo negoziabile solo in BUY";
   long ordini = SymbolInfoInteger(_Symbol, SYMBOL_ORDER_MODE);
   if((ordini & SYMBOL_ORDER_MARKET) == 0)
      return "ordini a mercato non consentiti sul simbolo";
   if((ordini & SYMBOL_ORDER_SL) == 0)
      return "Stop Loss non consentito sul simbolo";
   if((ordini & SYMBOL_ORDER_TP) == 0)
      return "Take Profit non consentito sul simbolo";
   return "";
  }

// Sessioni di trading del broker (orario server). Nessun filtro orario della
// strategia: si escludono solo i momenti in cui il simbolo non e' negoziabile.
string MotivoSessione(const datetime oraServer)
  {
   MqlDateTime dt;
   TimeToStruct(oraServer, dt);
   long secGiorno = dt.hour * 3600 + dt.min * 60 + dt.sec;
   bool definite = false;
   for(int g = 0; g < 7 && !definite; g++)
     {
      datetime da = 0, a = 0;
      if(SymbolInfoSessionTrade(_Symbol, (ENUM_DAY_OF_WEEK)g, 0, da, a))
         definite = true;
     }
   if(!definite)
      return ""; // specifica sessioni assente: decide il server
   for(uint i = 0; i < 32; i++)
     {
      datetime da = 0, a = 0;
      if(!SymbolInfoSessionTrade(_Symbol, (ENUM_DAY_OF_WEEK)dt.day_of_week, i, da, a))
         break;
      if(secGiorno >= (long)da && secGiorno < (long)a)
         return "";
     }
   return "fuori dalle sessioni di trading del simbolo";
  }

void SegnaleSaltato(const string id, const datetime barra, const int dir, const string motivo, const string valori)
  {
   string testo = "[SEGNALE SALTATO] barra " + id + " | " + Lato(dir) + " | motivo: " + motivo;
   if(valori != "")
      testo = testo + " | valori: " + valori;
   Print(testo + " | segnale consumato, attendo il prossimo incrocio");
   g_ultimoEvento = Lato(dir) + " saltato (barra " + id + "): " + motivo;
   Marcatore(barra, dir, "saltato: " + motivo, clrGray);
  }

void GestisciSegnale(const int dir, const datetime barra, const double valPrec, const datetime barraPrec,
                     const int zeri, const double valore, const MqlTick &tickDecisione)
  {
   string id = HrkIdBarra(barra);
   string lato = Lato(dir);

//--- 1) chiusura prevista della candela di conferma e tick di decisione (righe separate)
   string macd = "MACD " + HrkFmtMacd(valPrec, g_decimaliMacd) + " (barra " + HrkIdBarra(barraPrec) + ")";
   if(zeri > 0)
      macd = macd + " -> 0 x" + IntegerToString(zeri);
   macd = macd + " -> " + HrkFmtMacd(valore, g_decimaliMacd);
   Print("[SEGNALE] barra " + id + " | chiusura M30 | " +
         BloccoOrari((datetime)(barra + PeriodSeconds(HRK_TF)), -1) + " | " + macd + " | " + lato);
   Print("[SEGNALE] barra " + id + " | tick decisione | " +
         BloccoOrari(tickDecisione.time, (int)(tickDecisione.time_msc % 1000)) +
         " | Bid " + FmtPrezzo(tickDecisione.bid) + " Ask " + FmtPrezzo(tickDecisione.ask));
   g_ultimoEvento = lato + " segnale (barra " + id + ")";

//--- 2) una sola posizione della strategia
   int posStrategia = 0, posSimbolo = 0, ordiniStrategia = 0;
   ContaPosizioni(posStrategia, posSimbolo, ordiniStrategia);
   string motivo = HrkMotivoPosizione(g_hedging, posStrategia, posSimbolo, ordiniStrategia);
   if(motivo != "")
     {
      SegnaleSaltato(id, barra, dir, motivo, "posizioni strategia " + IntegerToString(posStrategia) +
                     ", posizioni sul simbolo " + IntegerToString(posSimbolo) + ", conto " + (g_hedging ? "hedging" : "netting"));
      return;
     }

//--- 3) permessi e sessione
   motivo = MotivoPermessi(dir);
   if(motivo != "")
     {
      SegnaleSaltato(id, barra, dir, motivo, "");
      return;
     }
   motivo = MotivoSessione(tickDecisione.time);
   if(motivo != "")
     {
      SegnaleSaltato(id, barra, dir, motivo, "ora server " + HrkFmtDataOra(tickDecisione.time, -1));
      return;
     }

//--- 4) quotazione corrente e spread
   MqlTick q;
   if(!SymbolInfoTick(_Symbol, q))
     {
      SegnaleSaltato(id, barra, dir, "quotazione corrente non disponibile", "");
      return;
     }
   int spread = 0;
   motivo = HrkValidaQuotazione(q.bid, q.ask, g_point, SpreadMaxPunti, spread);
   if(motivo != "")
     {
      SegnaleSaltato(id, barra, dir, motivo, "Bid " + FmtPrezzo(q.bid) + ", Ask " + FmtPrezzo(q.ask) +
                     ", spread " + IntegerToString(spread) + " pt, massimo " + IntegerToString(SpreadMaxPunti) + " pt");
      return;
     }

//--- 5) volume
   double vmin = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double vmax = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   double vstep = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   double vlim = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_LIMIT);
   motivo = HrkValidaVolume(VolumeLotti, vmin, vmax, vstep, vlim);
   if(motivo != "")
     {
      SegnaleSaltato(id, barra, dir, motivo, "volume " + DoubleToString(VolumeLotti, 2) + ", min " + DoubleToString(vmin, 2) +
                     ", max " + DoubleToString(vmax, 2) + ", step " + DoubleToString(vstep, 2) + ", limite " + DoubleToString(vlim, 2));
      return;
     }

//--- 6) livelli SL/TP dalla quotazione di riferimento e validazione
   double riferimento = (dir > 0) ? q.ask : q.bid;
   double sl = 0.0, tp = 0.0;
   string dettagli = "";
   motivo = HrkPreparaLivelli(dir, riferimento, StopLoss, TakeProfit, (int)UnitaDistanza, g_point, g_tickSize,
                              g_digits, sl, tp, dettagli);
   if(motivo != "")
     {
      SegnaleSaltato(id, barra, dir, motivo, dettagli);
      return;
     }
   int stopsLevel = (int)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL);
   motivo = HrkValidaStop(dir, sl, tp, q.bid, q.ask, stopsLevel, g_point, g_digits, dettagli);
   if(motivo != "")
     {
      SegnaleSaltato(id, barra, dir, motivo, dettagli + ", spread " + IntegerToString(spread) + " pt");
      return;
     }

//--- 7) margine
   double margine = 0.0;
   ENUM_ORDER_TYPE tipo = (dir > 0) ? ORDER_TYPE_BUY : ORDER_TYPE_SELL;
   if(OrderCalcMargin(tipo, _Symbol, VolumeLotti, riferimento, margine))
     {
      double libero = AccountInfoDouble(ACCOUNT_MARGIN_FREE);
      if(margine > libero)
        {
         SegnaleSaltato(id, barra, dir, "margine insufficiente", "margine richiesto " + DoubleToString(margine, 2) +
                        ", margine libero " + DoubleToString(libero, 2));
         return;
        }
     }

//--- 8) invio con SL e TP nell'ordine
   g_idBarraOrdine = id;
   g_quotaOrdine = riferimento;
   g_slRichiesto = sl;
   g_tpRichiesto = tp;
   string quota = (dir > 0) ? "Ask " : "Bid ";
   string commento = "HRK " + id;
   Print("[ORDINE INVIATO] barra " + id + " | " + lato + " " + DoubleToString(VolumeLotti, 2) + " lotti | quotazione usata " +
         quota + FmtPrezzo(riferimento) + " (Bid " + FmtPrezzo(q.bid) + ", Ask " + FmtPrezzo(q.ask) + ", spread " +
         IntegerToString(spread) + " pt) | SL " + FmtPrezzo(sl) + " | TP " + FmtPrezzo(tp) + " | " +
         EnumToString(UnitaDistanza) + " SL " + DoubleToString(StopLoss, 2) + " TP " + DoubleToString(TakeProfit, 2) +
         " | deviazione " + IntegerToString(DeviazionePunti) + " pt | filling " + g_nomeFilling + " | commento '" + commento + "'");

   ResetLastError();
   bool inviato = (dir > 0) ? g_trade.Buy(VolumeLotti, _Symbol, riferimento, sl, tp, commento)
                            : g_trade.Sell(VolumeLotti, _Symbol, riferimento, sl, tp, commento);
   int errore = GetLastError();
   uint rc = g_trade.ResultRetcode();
   bool accettato = inviato && (rc == TRADE_RETCODE_DONE || rc == TRADE_RETCODE_DONE_PARTIAL || rc == TRADE_RETCODE_PLACED);
   if(!accettato)
     {
      Print("[ORDINE RIFIUTATO] barra " + id + " | " + lato + " | retcode " + IntegerToString(rc) + " (" +
            g_trade.ResultRetcodeDescription() + ") | errore terminale " + IntegerToString(errore) +
            " | commento server '" + g_trade.ResultComment() + "' | quotazione usata " + quota + FmtPrezzo(riferimento) +
            " | SL " + FmtPrezzo(sl) + " | TP " + FmtPrezzo(tp) + " | nessun nuovo tentativo: incrocio consumato");
      g_ultimoEvento = lato + " rifiutato (barra " + id + "): retcode " + IntegerToString(rc);
      Marcatore(barra, dir, "ordine rifiutato: retcode " + IntegerToString(rc), clrOrange);
      g_idBarraOrdine = "";
      return;
     }

   ulong deal = g_trade.ResultDeal();
   string etichetta = (rc == TRADE_RETCODE_PLACED) ? "[ORDINE ACCETTATO]" : "[ORDINE ESEGUITO]";
   string testo = etichetta + " barra " + id + " | " + lato + " | retcode " + IntegerToString(rc) + " (" +
                  g_trade.ResultRetcodeDescription() + ") | ordine #" + IntegerToString((long)g_trade.ResultOrder()) +
                  " | deal #" + IntegerToString((long)deal) + " | volume eseguito " + DoubleToString(g_trade.ResultVolume(), 2);
   if(g_trade.ResultPrice() > 0.0)
      testo = testo + " | prezzo confermato dal server " + FmtPrezzo(g_trade.ResultPrice());
   if(rc == TRADE_RETCODE_PLACED)
      testo = testo + " | in attesa del deal";
   if(rc == TRADE_RETCODE_DONE_PARTIAL)
      testo = testo + " | esecuzione parziale";
   Print(testo);
   g_ultimoEvento = lato + " eseguito (barra " + id + ")";
   Marcatore(barra, dir, "ordine eseguito", (dir > 0) ? clrLime : clrRed);
   if(deal > 0)
      LogDealIngresso(deal); // se lo storico non e' ancora aggiornato lo fa OnTradeTransaction
  }

//+------------------------------------------------------------------+
//| Log dei deal (istante e prezzo effettivi)                        |
//+------------------------------------------------------------------+
string TestoSLTPAccettati(const ulong posizione, const int dir, const double prezzo, bool &letti)
  {
   letti = false;
   if(!PositionSelectByTicket(posizione))
      return "SL/TP accettati: posizione non ancora leggibile, verranno registrati al prossimo tick";
   letti = true;
   double slA = PositionGetDouble(POSITION_SL);
   double tpA = PositionGetDouble(POSITION_TP);
   string testo = "SL richiesto " + FmtPrezzo(g_slRichiesto) + " accettato " + FmtPrezzo(slA) +
                  " | TP richiesto " + FmtPrezzo(g_tpRichiesto) + " accettato " + FmtPrezzo(tpA);
   if(slA > 0.0 && tpA > 0.0)
     {
      long dSL = (dir > 0) ? HrkPunti(prezzo - slA, g_point) : HrkPunti(slA - prezzo, g_point);
      long dTP = (dir > 0) ? HrkPunti(tpA - prezzo, g_point) : HrkPunti(prezzo - tpA, g_point);
      testo = testo + " | distanza effettiva dal prezzo eseguito: SL " + IntegerToString(dSL) + " pt (" +
              DoubleToString((double)dSL * g_point, g_digits) + "), TP " + IntegerToString(dTP) + " pt (" +
              DoubleToString((double)dTP * g_point, g_digits) + ")";
     }
   if(slA == 0.0 || tpA == 0.0)
     {
      testo = testo + " | ATTENZIONE: il broker non ha applicato SL e/o TP";
      ProteggiPosizione(posizione, dir, slA, tpA);
     }
   else
      if(HrkPunti(slA - g_slRichiesto, g_point) != 0 || HrkPunti(tpA - g_tpRichiesto, g_point) != 0)
         testo = testo + " | ATTENZIONE: SL/TP accettati diversi dai richiesti";
   return testo;
  }

// Solo se il broker ha aperto la posizione senza SL/TP: un tentativo di
// impostare gli stessi livelli richiesti (mai distanze piu' larghe).
void ProteggiPosizione(const ulong posizione, const int dir, const double slA, const double tpA)
  {
   if(g_protezioneTentata)
      return;
   g_protezioneTentata = true;
   MqlTick q;
   if(!SymbolInfoTick(_Symbol, q))
      return;
   double slN = (slA > 0.0) ? slA : g_slRichiesto;
   double tpN = (tpA > 0.0) ? tpA : g_tpRichiesto;
   string det = "";
   int stopsLevel = (int)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL);
   string motivo = HrkValidaStop(dir, slN, tpN, q.bid, q.ask, stopsLevel, g_point, g_digits, det);
   if(motivo != "")
     {
      Print("[AVVISO] posizione #" + IntegerToString((long)posizione) + " senza protezione completa: livelli richiesti non piu' validi (" +
            motivo + "; " + det + "). Intervenire manualmente.");
      return;
     }
   bool ok = g_trade.PositionModify(posizione, slN, tpN);
   Print("[AVVISO] posizione #" + IntegerToString((long)posizione) + ": impostazione SL " + FmtPrezzo(slN) + " / TP " +
         FmtPrezzo(tpN) + (ok ? " riuscita" : " non riuscita") + " (retcode " + IntegerToString(g_trade.ResultRetcode()) +
         " " + g_trade.ResultRetcodeDescription() + ")");
  }

bool LogDealIngresso(const ulong deal)
  {
   if(deal == 0 || deal == g_dealIngressoLoggato)
      return true;
   if(!HistoryDealSelect(deal))
      return false;
   long msc = HistoryDealGetInteger(deal, DEAL_TIME_MSC);
   double prezzo = HistoryDealGetDouble(deal, DEAL_PRICE);
   double volume = HistoryDealGetDouble(deal, DEAL_VOLUME);
   ulong posizione = (ulong)HistoryDealGetInteger(deal, DEAL_POSITION_ID);
   int dir = (HistoryDealGetInteger(deal, DEAL_TYPE) == DEAL_TYPE_BUY) ? 1 : -1;
   g_dealIngressoLoggato = deal;
   g_posizioneCorrente = posizione;
   g_idBarraPosizione = (g_idBarraOrdine != "") ? g_idBarraOrdine : "n/d";
   g_protezioneTentata = false;

   string slippage = "n/d";
   if(g_quotaOrdine > 0.0)
     {
      long pt = (dir > 0) ? HrkPunti(prezzo - g_quotaOrdine, g_point) : HrkPunti(g_quotaOrdine - prezzo, g_point);
      slippage = FmtPunti(pt) + ((pt > 0) ? " (sfavorevole)" : ((pt < 0) ? " (favorevole)" : ""));
     }
   bool letti = false;
   string sltp = TestoSLTPAccettati(posizione, dir, prezzo, letti);
   if(!letti)
     {
      g_posSLTPDaLeggere = posizione;
      g_dirSLTPDaLeggere = dir;
      g_prezzoSLTPDaLeggere = prezzo;
     }
   Print("[DEAL INGRESSO] barra " + g_idBarraPosizione + " | deal | " +
         BloccoOrari((datetime)(msc / 1000), (int)(msc % 1000)) + " | deal #" + IntegerToString((long)deal) +
         " posizione #" + IntegerToString((long)posizione) + " | " + Lato(dir) + " " + DoubleToString(volume, 2) +
         " | quotazione usata " + ((dir > 0) ? "Ask " : "Bid ") + FmtPrezzo(g_quotaOrdine) + " | prezzo eseguito " +
         FmtPrezzo(prezzo) + " | slippage " + slippage + " | " + sltp);
   g_idBarraOrdine = "";
   return true;
  }

void RegistraSLTPInSospeso()
  {
   if(g_posSLTPDaLeggere == 0)
      return;
   bool letti = false;
   string sltp = TestoSLTPAccettati(g_posSLTPDaLeggere, g_dirSLTPDaLeggere, g_prezzoSLTPDaLeggere, letti);
   if(!letti)
      return;
   Print("[DEAL INGRESSO] barra " + g_idBarraPosizione + " | posizione #" + IntegerToString((long)g_posSLTPDaLeggere) + " | " + sltp);
   g_posSLTPDaLeggere = 0;
  }

void LogDealUscita(const ulong deal)
  {
   if(deal == 0 || deal == g_dealUscitaLoggato)
      return;
   g_dealUscitaLoggato = deal;
   long msc = HistoryDealGetInteger(deal, DEAL_TIME_MSC);
   long ragione = HistoryDealGetInteger(deal, DEAL_REASON);
   ulong posizione = (ulong)HistoryDealGetInteger(deal, DEAL_POSITION_ID);
   string motivo = "altro (" + IntegerToString(ragione) + ")";
   if(ragione == DEAL_REASON_TP)
      motivo = "TP";
   else
      if(ragione == DEAL_REASON_SL)
         motivo = "SL";
      else
         if(ragione == DEAL_REASON_SO)
            motivo = "stop out";
   string id = (posizione == g_posizioneCorrente && g_idBarraPosizione != "") ? g_idBarraPosizione : "n/d";
   Print("[DEAL USCITA] barra " + id + " | deal | " + BloccoOrari((datetime)(msc / 1000), (int)(msc % 1000)) +
         " | deal #" + IntegerToString((long)deal) + " posizione #" + IntegerToString((long)posizione) +
         " | motivo " + motivo + " | prezzo " + FmtPrezzo(HistoryDealGetDouble(deal, DEAL_PRICE)) +
         " | volume " + DoubleToString(HistoryDealGetDouble(deal, DEAL_VOLUME), 2) +
         " | profitto " + DoubleToString(HistoryDealGetDouble(deal, DEAL_PROFIT), 2) +
         " swap " + DoubleToString(HistoryDealGetDouble(deal, DEAL_SWAP), 2) +
         " commissione " + DoubleToString(HistoryDealGetDouble(deal, DEAL_COMMISSION), 2) +
         " | posizione chiusa: attendo il prossimo incrocio");
   g_ultimoEvento = "posizione #" + IntegerToString((long)posizione) + " chiusa (" + motivo + ")";
   if(posizione == g_posSLTPDaLeggere)
      g_posSLTPDaLeggere = 0;
   if(posizione == g_posizioneCorrente)
     {
      g_posizioneCorrente = 0;
      g_idBarraPosizione = "";
     }
  }

//+------------------------------------------------------------------+
//| Pannello                                                         |
//+------------------------------------------------------------------+
void AggiornaPannello(const MqlTick &tick)
  {
   if(!Pannello)
      return;
   if(g_tester && !MQLInfoInteger(MQL_VISUAL_MODE))
      return;
   ulong adesso = GetTickCount64();
   if(adesso - g_ultimoPannello < 1000)
      return;
   g_ultimoPannello = adesso;
   int posStrategia = 0, posSimbolo = 0, ordiniStrategia = 0;
   ContaPosizioni(posStrategia, posSimbolo, ordiniStrategia);
   string segno = "ignoto";
   if(g_stato.ultimoSegno > 0)
      segno = "positivo";
   if(g_stato.ultimoSegno < 0)
      segno = "negativo";
   string orari = BloccoOrari(tick.time, -1);
   StringReplace(orari, " | ", "\n   ");
   string s = NomeEA() + " | " + _Symbol + " | calcolo M30 | magic " + IntegerToString((long)MagicNumber) +
              "\nUltimo segno MACD (barre chiuse): " + segno +
              (g_stato.barraUltimoNonZero > 0 ? " (barra " + HrkIdBarra(g_stato.barraUltimoNonZero) + ")" : "") +
              "\nPosizioni strategia: " + IntegerToString(posStrategia) + " | conto " + (g_hedging ? "hedging" : "netting") +
              "\nProfilo broker: " + DescrizioneProfilo() +
              "\nUltimo tick:\n   " + orari +
              "\nUltimo evento: " + g_ultimoEvento;
   Comment(s);
  }

//+------------------------------------------------------------------+
//| Eventi                                                           |
//+------------------------------------------------------------------+
void AzzeraStato()
  {
   HrkStatoReset(g_stato);
   g_barraCorrente = 0;
   g_barraValutata = false;
   g_attesaLoggata = false;
   g_profiloValido = true;
   g_offLiveValido = false;
   g_offLiveSec = 0;
   g_offLiveServer = 0;
   g_offAvvisoServer = 0;
   g_offAvvisoProfilo = 0;
   g_offProfiloConfermato = false;
   g_idBarraOrdine = "";
   g_quotaOrdine = 0.0;
   g_slRichiesto = 0.0;
   g_tpRichiesto = 0.0;
   g_dealIngressoLoggato = 0;
   g_dealUscitaLoggato = 0;
   g_posizioneCorrente = 0;
   g_idBarraPosizione = "";
   g_posSLTPDaLeggere = 0;
   g_protezioneTentata = false;
   g_ultimoEvento = "nessuno";
   g_ultimoPannello = 0;
  }

int OnInit()
  {
   AzzeraStato(); // al cambio di timeframe/parametri le globali non vengono reinizializzate
   g_tester = (MQLInfoInteger(MQL_TESTER) != 0);

//--- strumento: XAUUSD con eventuali prefissi/suffissi del broker
   string simbolo = _Symbol;
   StringToUpper(simbolo);
   if(StringFind(simbolo, "XAUUSD") < 0)
     {
      Print("[AVVIO] simbolo " + _Symbol + " non e' XAUUSD: collegare l'EA a un grafico XAUUSD (anche con suffisso, es. XAUUSD.a)");
      return INIT_PARAMETERS_INCORRECT;
     }
   if(MacdVeloce <= 0 || MacdLento <= 0 || MacdSegnale <= 0 || MacdVeloce >= MacdLento)
     {
      Print("[AVVIO] periodi MACD non validi: servono valori positivi e MacdVeloce < MacdLento");
      return INIT_PARAMETERS_INCORRECT;
     }
   if(VolumeLotti <= 0.0 || TakeProfit <= 0.0 || StopLoss <= 0.0 || DeviazionePunti < 0 || SpreadMaxPunti < 0)
     {
      Print("[AVVIO] parametri ordine non validi: VolumeLotti, TakeProfit e StopLoss devono essere positivi");
      return INIT_PARAMETERS_INCORRECT;
     }

//--- autotest della logica pura
   if(Autotest)
     {
      int passati = 0, falliti = 0;
      bool ok = HrkAutotest(passati, falliti);
      string esito = ok ? "superato" : "NON superato";
      Print("[AUTOTEST] " + esito + ": " + IntegerToString(passati) + " verifiche riuscite, " +
            IntegerToString(falliti) + " fallite");
      if(!ok)
         return INIT_FAILED;
     }

//--- proprieta' del simbolo
   SymbolSelect(_Symbol, true);
   g_point = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
   g_tickSize = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   g_digits = (int)SymbolInfoInteger(_Symbol, SYMBOL_DIGITS);
   if(g_point <= 0.0)
     {
      Print("[AVVIO] SYMBOL_POINT non disponibile per " + _Symbol);
      return INIT_FAILED;
     }
   if(g_tickSize <= 0.0)
      g_tickSize = g_point;
   g_decimaliMacd = g_digits + 3;

//--- conto e modalita' di riempimento compatibile col simbolo
   g_hedging = (AccountInfoInteger(ACCOUNT_MARGIN_MODE) == ACCOUNT_MARGIN_MODE_RETAIL_HEDGING);
   long riempimento = SymbolInfoInteger(_Symbol, SYMBOL_FILLING_MODE);
   if((riempimento & SYMBOL_FILLING_FOK) == SYMBOL_FILLING_FOK)
     {
      g_filling = ORDER_FILLING_FOK;
      g_nomeFilling = "FOK";
     }
   else
      if((riempimento & SYMBOL_FILLING_IOC) == SYMBOL_FILLING_IOC)
        {
         g_filling = ORDER_FILLING_IOC;
         g_nomeFilling = "IOC";
        }
      else
        {
         g_filling = ORDER_FILLING_RETURN;
         g_nomeFilling = "RETURN";
        }
   g_trade.SetExpertMagicNumber(MagicNumber);
   g_trade.SetDeviationInPoints((ulong)DeviazionePunti);
   g_trade.SetTypeFilling(g_filling);
   g_trade.SetMarginMode();
   g_trade.SetAsyncMode(false);
   g_trade.LogLevel(LOG_LEVEL_ERRORS);

//--- indicatore MACD sempre su M30
   g_hMacd = iMACD(_Symbol, HRK_TF, MacdVeloce, MacdLento, MacdSegnale, MacdPrezzo);
   if(g_hMacd == INVALID_HANDLE)
     {
      Print("[AVVIO] impossibile creare iMACD su M30 (errore " + IntegerToString(GetLastError()) + ")");
      return INIT_FAILED;
     }

   string unita = (UnitaDistanza == PUNTI_MT5) ? "PUNTI_MT5" : "PREZZO";
   double dSL = (UnitaDistanza == PUNTI_MT5) ? StopLoss * g_point : StopLoss;
   double dTP = (UnitaDistanza == PUNTI_MT5) ? TakeProfit * g_point : TakeProfit;
   Print("[AVVIO] " + NomeEA() + " | simbolo " + _Symbol + " | calcolo PERIOD_M30 (grafico " + EnumToString((ENUM_TIMEFRAMES)_Period) +
         ") | MACD " + IntegerToString(MacdVeloce) + "/" + IntegerToString(MacdLento) + "/" + IntegerToString(MacdSegnale) + " " +
         EnumToString(MacdPrezzo) + ", segnale = linea principale (buffer 0) attraverso lo zero | volume fisso " +
         DoubleToString(VolumeLotti, 2) + " | magic " + IntegerToString((long)MagicNumber) + " | TP " + DoubleToString(TakeProfit, 2) +
         " SL " + DoubleToString(StopLoss, 2) + " " + unita + " (= " + DoubleToString(dTP, g_digits + 1) + " / " +
         DoubleToString(dSL, g_digits + 1) + " di prezzo) | deviazione " + IntegerToString(DeviazionePunti) + " pt");
   Print("[AVVIO] simbolo: point " + DoubleToString(g_point, g_digits) + " | tick size " + DoubleToString(g_tickSize, g_digits) +
         " | digits " + IntegerToString(g_digits) + " | volume min " + DoubleToString(SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN), 2) +
         " max " + DoubleToString(SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX), 2) + " step " +
         DoubleToString(SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP), 2) + " | stops level " +
         IntegerToString(SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL)) + " pt | freeze level " +
         IntegerToString(SymbolInfoInteger(_Symbol, SYMBOL_TRADE_FREEZE_LEVEL)) + " pt | filling " + g_nomeFilling +
         " | esecuzione " + EnumToString((ENUM_SYMBOL_TRADE_EXECUTION)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_EXEMODE)) +
         " | conto " + (g_hedging ? "hedging" : "netting"));
   LogProfiloAvvio();

//--- posizione della strategia gia' aperta (riavvio)
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0 || PositionGetString(POSITION_SYMBOL) != _Symbol || (ulong)PositionGetInteger(POSITION_MAGIC) != MagicNumber)
         continue;
      g_posizioneCorrente = (ulong)PositionGetInteger(POSITION_IDENTIFIER);
      g_idBarraPosizione = PositionGetString(POSITION_COMMENT);
      if(StringFind(g_idBarraPosizione, "HRK ") == 0)
         g_idBarraPosizione = StringSubstr(g_idBarraPosizione, 4);
      else
         g_idBarraPosizione = "n/d";
      Print("[AVVIO] posizione della strategia gia' aperta: #" + IntegerToString((long)ticket) + " " +
            ((PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY) ? "BUY" : "SELL") + " " +
            DoubleToString(PositionGetDouble(POSITION_VOLUME), 2) + " | SL " + FmtPrezzo(PositionGetDouble(POSITION_SL)) +
            " | TP " + FmtPrezzo(PositionGetDouble(POSITION_TP)) + " | i nuovi segnali saranno consumati finche' resta aperta");
     }

//--- ricostruzione immediata se i dati sono pronti (altrimenti al primo tick)
   string perche = "";
   if(IndicatorePronto(perche))
     {
      if(RicostruisciStato("avvio"))
         g_barraValutata = true;
     }
   else
      Print("[ATTESA DATI] " + perche + ": lo stato verra' ricostruito ai prossimi tick");
   return INIT_SUCCEEDED;
  }

void OnDeinit(const int reason)
  {
   if(g_hMacd != INVALID_HANDLE)
     {
      IndicatorRelease(g_hMacd);
      g_hMacd = INVALID_HANDLE;
     }
   Comment("");
   Print("[ARRESTO] " + NomeEA() + " fermato (motivo " + IntegerToString(reason) + ")");
  }

void OnTick()
  {
   if(g_hMacd == INVALID_HANDLE)
      return;
   MqlTick tick;
   if(!SymbolInfoTick(_Symbol, tick))
      return;
   AggiornaOffsetLive(tick);
   RegistraSLTPInSospeso();
   ProcessaBarreM30(tick);
   AggiornaPannello(tick);
  }

void OnTradeTransaction(const MqlTradeTransaction &trans, const MqlTradeRequest &request, const MqlTradeResult &result)
  {
   if(trans.type != TRADE_TRANSACTION_DEAL_ADD || trans.symbol != _Symbol || trans.deal == 0)
      return;
   if(!HistoryDealSelect(trans.deal))
     {
      HistorySelect(TimeCurrent() - 30 * 86400, TimeCurrent() + 86400);
      if(!HistoryDealSelect(trans.deal))
        {
         Print("[DEAL] deal #" + IntegerToString((long)trans.deal) + " non ancora disponibile nello storico");
         return;
        }
     }
   long magic = HistoryDealGetInteger(trans.deal, DEAL_MAGIC);
   long entrata = HistoryDealGetInteger(trans.deal, DEAL_ENTRY);
   ulong posizione = (ulong)HistoryDealGetInteger(trans.deal, DEAL_POSITION_ID);
   bool nostra = ((ulong)magic == MagicNumber) || (g_posizioneCorrente != 0 && posizione == g_posizioneCorrente);
   if(!nostra)
      return;
   if(entrata == DEAL_ENTRY_IN)
      LogDealIngresso(trans.deal);
   else
      if(entrata == DEAL_ENTRY_OUT || entrata == DEAL_ENTRY_OUT_BY || entrata == DEAL_ENTRY_INOUT)
         LogDealUscita(trans.deal);
  }
//+------------------------------------------------------------------+
