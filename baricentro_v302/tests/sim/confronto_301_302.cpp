// confronto_301_302.cpp — stessa sequenza di mercato per la 3.01 e la 3.02, senza scatti dello stop:
// le richieste di trading (aperture, chiusure, SL/TP, inversioni) devono coincidere. Non e' un backtest
// di redditivita': il prezzo e' sintetico e serve solo a esercitare la logica di ingresso e uscita.
// Uso: ./confronto_301_302 [giorni]   (default 26 giorni dal 02/06/2025)
#define EA_V302
#define EA_SRC "sim_302.cpp"
#define EA_WITH_301
#define EA301_SRC "sim_301.cpp"
#define WITH_301
#include "scen_common.h"
#include <fstream>

struct RunOut
  {
   std::vector<std::string> sends;     // richieste di trading e eventi SL/TP
   int scatti = 0;
   int opensInLondon = 0;
   int opens = 0, closes = 0;
   double balance = 0;
   std::vector<std::string> fridayLiq;
  };

static RunOut RunOne(bool old301, datetime from, datetime to)
  {
   sim::Config c; sim::Reset(c, from);
   Host h; EaInputs in;
   EA *e = h.Start(1, in, old301);
   h.Run(to);
   h.Stop(e);
   RunOut r;
   r.sends = sim::sendLog;
   r.scatti = LogsMatching(1, "SCATTO");
   for(auto &s : sim::sendLog)
     {
      if(Has(s, " OPEN ")) r.opens++;
      if(Has(s, " CLOSE")) r.closes++;
      if(!Has(s, " OPEN ")) continue;
      int y, mo, d, hh, mi, se;
      if(std::sscanf(s.c_str(), "%d.%d.%d %d:%d:%d", &y, &mo, &d, &hh, &mi, &se) != 6) continue;
      datetime rome = sim::RomeFromSrv(sim::MkTime(y, mo, d, hh, mi, se));
      int sod = (int)(rome % 86400);
      if(sod >= 8 * 3600 && sod < 15 * 3600 + 1800) r.opensInLondon++;
     }
   for(auto &l : sim::logs) if(Has(l.second, "LIQUIDAZIONE]") && Has(l.second, "chiusa a")) r.fridayLiq.push_back(l.second.substr(l.second.find(" | ") + 3));
   r.balance = sim::balance;
   return r;
  }

int main(int argc, char **argv)
  {
   int days = argc > 1 ? std::atoi(argv[1]) : 26;
   datetime from = sim::MkTime(2025, 6, 2, 0, 30), to = from + (datetime)days * 86400;
   RunOut a = RunOne(true, from, to);
   RunOut b = RunOne(false, from, to);
   size_t n = std::max(a.sends.size(), b.sends.size()), diff = 0, firstDiff = (size_t)-1;
   for(size_t i = 0; i < n; i++)
     {
      std::string x = i < a.sends.size() ? a.sends[i] : "(assente)", y = i < b.sends.size() ? b.sends[i] : "(assente)";
      if(x != y) { diff++; if(firstDiff == (size_t)-1) firstDiff = i; }
     }
   std::ofstream md("build/confronto_301_302.md");
   md << "# Confronto 3.01 / 3.02 senza scatti dello stop\n\n";
   md << "Periodo simulato (ora server): " << sim::Fmt(from) << " -> " << sim::Fmt(to) << " (" << days << " giorni), prezzo sintetico deterministico, stessi input.\n\n";
   md << "| Grandezza | 3.01 | 3.02 |\n|---|---|---|\n";
   md << "| Richieste ed eventi di trading | " << a.sends.size() << " | " << b.sends.size() << " |\n";
   md << "| Aperture | " << a.opens << " | " << b.opens << " |\n";
   md << "| Chiusure inviate | " << a.closes << " | " << b.closes << " |\n";
   md << "| Aperture in [08:00, 15:30) Roma | " << a.opensInLondon << " | " << b.opensInLondon << " |\n";
   md << "| Messaggi di scatto dello stop | " << a.scatti << " | " << b.scatti << " |\n";
   md << "| Chiusure della procedura del venerdi' | " << a.fridayLiq.size() << " | " << b.fridayLiq.size() << " |\n";
   md << "| Saldo finale (USD) | " << std::fixed << a.balance << " | " << b.balance << " |\n\n";
   md << "Righe diverse nella sequenza delle richieste: " << diff << "\n";
   if(firstDiff != (size_t)-1)
     {
      md << "\nPrima differenza (riga " << firstDiff << "):\n\n```\n3.01: " << (firstDiff < a.sends.size() ? a.sends[firstDiff] : "(assente)")
         << "\n3.02: " << (firstDiff < b.sends.size() ? b.sends[firstDiff] : "(assente)") << "\n```\n";
     }
   md.close();
   std::cout << "CONFRONTO | C.01 | sequenze di richieste identiche (" << a.sends.size() << " vs " << b.sends.size() << ") | 0 | " << diff << " | " << (diff == 0 ? "OK" : "FALLITO") << "\n";
   std::cout << "CONFRONTO | C.02 | nessuno scatto nel periodo (confronto valido) | 0/0 | " << a.scatti << "/" << b.scatti << " | " << ((a.scatti == 0 && b.scatti == 0) ? "OK" : "FALLITO") << "\n";
   std::cout << "CONFRONTO | C.03 | nessuna apertura in [08:00, 15:30) Roma | 0/0 | " << a.opensInLondon << "/" << b.opensInLondon << " | " << ((a.opensInLondon == 0 && b.opensInLondon == 0) ? "OK" : "FALLITO") << "\n";
   std::cout << "CONFRONTO | C.04 | procedura del venerdi' invariata | " << a.fridayLiq.size() << " | " << b.fridayLiq.size() << " | " << (a.fridayLiq == b.fridayLiq ? "OK" : "FALLITO") << "\n";
   std::cout << "CONFRONTO | C.05 | il periodo contiene aperture | >0 | " << b.opens << " | " << (b.opens > 0 ? "OK" : "FALLITO") << "\n";
   if(firstDiff != (size_t)-1)
      std::cerr << "prima differenza " << firstDiff << "\n3.01: " << (firstDiff < a.sends.size() ? a.sends[firstDiff] : "-") << "\n3.02: " << (firstDiff < b.sends.size() ? b.sends[firstDiff] : "-") << "\n";
   return (diff == 0 && a.scatti == 0 && b.scatti == 0 && a.opensInLondon == 0 && b.opensInLondon == 0 && a.fridayLiq == b.fridayLiq) ? 0 : 1;
  }
