import os
HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, '..', '..'))
F=os.path.join(ROOT, 'Baricentro_Momentum_XAUUSD_v3_02_no_lond_integrato.mq5')
raw=open(F,'rb').read(); s=raw[3:].decode('utf-8')
def rep(old,new,cnt=1):
    global s
    n=s.count(old)
    assert n==cnt,(n,old[:80])
    s=s.replace(old,new)
rep('''   long     legacyTripId;        // ultimo scatto 3.01 esaminato in migrazione (0 = nessuno)
''','''   long     legacyTripId;        // ultimo scatto 3.01 esaminato in migrazione (0 = nessuno)
   bool     legacyDone;          // migrazione dalla 3.01 già esaminata almeno una volta
''')
rep('''   r.ftmoBlocked = false; r.ftmoBlockedWhy = ""; r.legacyTripId = 0;
''','''   r.ftmoBlocked = false; r.ftmoBlockedWhy = ""; r.legacyTripId = 0; r.legacyDone = false;
''')
old_id=s[s.index('// Identificativo per uno scatto alla data di Roma romeDay'):s.index('// Registra lo scatto. Un solo evento per data di Roma')]
rep(old_id,'''// Identificativo dello scatto: AAAAMMGG * 100000 + secondi dalla mezzanotte di Roma. È unico per
// conto, cresce con la data e porta con sé D0: basta il latch GlobalVariable per ricostruire la data.
long BV3_MakeTripId(int romeDay, int secOfDay)
  {
   if(secOfDay < 0) secOfDay = 0;
   if(secOfDay > 86399) secOfDay = 86399;
   return (long)romeDay * 100000 + secOfDay;
  }
int  BV3_TripIdDay(long id) { return (id > 0) ? (int)(id / 100000) : 0; }
bool BV3_TripIdValid(long id)
  {
   if(id <= 0) return false;
   int d = BV3_TripIdDay(id);
   int m = (d / 100) % 100, g = d % 100;
   return (d >= 19900101 && d <= 21001231 && m >= 1 && m <= 12 && g >= 1 && g <= 31 && id % 100000 < 86400);
  }
// Id per uno scatto alla data di Roma romeDay, dato il latch atomico del conto (ultimo id registrato).
// Latch della stessa data o di una data successiva = evento già registrato (sameEvent): tick, timer
// e altre istanze non creano una seconda pausa. Altrimenti id nuovo, maggiore del latch.
long BV3_TripIdFor(long latch, int romeDay, int secOfDay, bool &sameEvent)
  {
   if(!BV3_TripIdValid(latch)) latch = 0;
   sameEvent = (latch > 0 && BV3_TripIdDay(latch) >= romeDay);
   if(sameEvent) return latch;
   return BV3_MakeTripId(romeDay, secOfDay);
  }

''')
rep('''        {
         bool mMissing = BV3_TripDetailsMissing(m);
         if(d.tripId < m.tripId) { m.tripId = d.tripId; m.tripUtc = d.tripUtc; }
         if(mMissing && !BV3_TripDetailsMissing(d)) BV3_CopyTripDetails(m, d);
        }''','''        {
         bool mMissing = BV3_TripDetailsMissing(m);
         if(d.tripId < m.tripId) { m.tripId = d.tripId; if(d.tripUtc > 0) m.tripUtc = d.tripUtc; }
         else if(m.tripUtc <= 0 && d.tripUtc > 0) m.tripUtc = d.tripUtc;
         if(mMissing && !BV3_TripDetailsMissing(d)) BV3_CopyTripDetails(m, d);
        }''')
rep('''   if(d.legacyTripId > m.legacyTripId) m.legacyTripId = d.legacyTripId;
''','''   if(d.legacyTripId > m.legacyTripId) m.legacyTripId = d.legacyTripId;
   if(d.legacyDone) m.legacyDone = true;
''')
old_latch=s[s.index('// Latch GlobalVariable del conto (id dell'):s.index('// Mezzanotte di Roma: nuovo riferimento contabile.')]
rep(old_latch,'''// Latch GlobalVariable del conto (id dell'ultimo scatto, D0 dentro l'id): uno scatto più recente
// prevale; a parità di data l'id minore è quello canonico. Ora e dettagli restano nel file comune.
void BV3_RiskAdoptLatch(BV3_RiskState &r, long gvTrip)
  {
   if(!BV3_TripIdValid(gvTrip)) return;
   int gvDay = BV3_TripIdDay(gvTrip);
   if(!BV3_HasTrip(r) || gvDay > r.tripDay)
     {
      r.tripId = gvTrip; r.tripUtc = 0; r.tripDay = gvDay;
      r.tripStartBalance = 0; r.tripFlows = 0; r.tripThreshold = 0; r.tripEquity = 0;
      r.tripSource = "latch del conto (dettagli non ancora letti dal file comune)";
     }
   else if(gvDay == r.tripDay && gvTrip < r.tripId) r.tripId = gvTrip;
  }
''')
rep('''   s += BV3_KvPut("legacyTripId", IntegerToString(r.legacyTripId));
''','''   s += BV3_KvPut("legacyTripId", IntegerToString(r.legacyTripId));
   s += BV3_KvPut("legacyDone", r.legacyDone ? "1" : "0");
''')
rep('''   t.legacyTripId = BV3_KvL(b, "legacyTripId", 0);
''','''   t.legacyTripId = BV3_KvL(b, "legacyTripId", 0);
   t.legacyDone = BV3_KvL(b, "legacyDone", 0) != 0;
''')
rep('''   if(t.tripId < 0 || (t.tripId > 0 && t.tripDay < 19900101)) return BV3_RD_CORRUPT;''',
'''   if(t.tripId < 0 || (t.tripId > 0 && (!BV3_TripIdValid(t.tripId) || BV3_TripIdDay(t.tripId) != t.tripDay))) return BV3_RD_CORRUPT;
   if(t.resumeD0 < 0 || t.resumeD0 > t.tripDay) return BV3_RD_CORRUPT;''')
old_v=s[s.index('// Verdetto di migrazione. d0 = data'):s.index('// Importa uno scatto 3.01 attivo')]
rep(old_v,'''// Verdetto di migrazione. d0 = data di Roma dello scatto da mettere in pausa (solo ACTIVE).
// examinedId: ultimo scatto 3.01 già esaminato (mai trattato di nuovo); examined: migrazione già fatta.
// Date del file e dell'ora discordanti: si usa la più tarda (scelta prudente) e lo si segnala.
int BV3_LegacyVerdict(const BV3_Legacy301 &l, bool anyLatch, long examinedId, bool examined, int &d0, string &why)
  {
   d0 = 0; why = "";
   if(l.tripId <= 0)
     {
      if(l.fileExists && !l.fileOk && !anyLatch)
        {
         if(examined) { why = "dati 3.01 non verificabili già gestiti con un blocco prudenziale"; return BV3_LEG_NONE; }
         why = "file di rischio 3.01 illeggibile o di un altro conto e nessun latch 3.01";
         return BV3_LEG_UNVERIFIABLE;
        }
      why = l.fileExists ? "nessuno scatto 3.01 registrato" : "nessun dato 3.01";
      return BV3_LEG_NONE;
     }
   if(l.tripId <= examinedId) { why = "scatto 3.01 #" + IntegerToString(l.tripId) + " già esaminato"; return BV3_LEG_NONE; }
   if(l.confirmedTripId == l.tripId)
     { why = "scatto 3.01 #" + IntegerToString(l.tripId) + " già confermato con la 3.01: risolto, nessuna pausa"; return BV3_LEG_RESOLVED; }
   int idDay = BV3_DayKey(BV3_UtcToRome(l.tripUtc > 0 ? l.tripUtc : (datetime)l.tripId));
   d0 = idDay;
   if(l.tripDay > 0 && l.tripDay != idDay)
     {
      d0 = (l.tripDay > idDay) ? l.tripDay : idDay;
      why = "date dello scatto 3.01 discordanti (file " + IntegerToString(l.tripDay) + ", ora " + IntegerToString(idDay) +
            "): si usa la più tarda " + IntegerToString(d0) + "; ";
     }
   why += "scatto 3.01 #" + IntegerToString(l.tripId) + " non confermato: pausa 3.02 calcolata dal " + IntegerToString(d0);
   return BV3_LEG_ACTIVE;
  }
''')
old_a=s[s.index('// Importa uno scatto 3.01 attivo'):s.index('//====================================================================\n// 9. PROFILO CONTO FTMO')]
rep(old_a,'''// Importa uno scatto 3.01 attivo (o un blocco prudenziale non verificabile) con un id 3.02 (newId)
// senza mai trattare come nuovo un evento già noto: se la 3.02 ha già uno scatto della stessa data
// o più recente, non crea nulla (ritorna false). legacyId resta come riferimento informativo.
bool BV3_LegacyApply(BV3_RiskState &r, long newId, long legacyId, datetime legacyUtc, int d0, double startBalance, double flows,
                     double threshold, double equity, string source)
  {
   if(legacyId > r.legacyTripId) r.legacyTripId = legacyId;
   return BV3_RegisterTrip(r, newId, legacyUtc, d0, startBalance, flows, threshold, equity, source);
  }

''')
open(F,'wb').write(raw[:3]+s.encode('utf-8'))
print('ok')
