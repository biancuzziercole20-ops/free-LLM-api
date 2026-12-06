// Test della logica pura di MACD_XAUUSD_Herkules fuori da MetaTrader.
//
// run_tests.sh estrae dal sorgente .mq5 il blocco HRK_PURE_BEGIN..HRK_PURE_END
// in hrk_pure.inc: qui viene compilato lo stesso testo usato dall'EA.
//
// Verifiche:
//  1. HrkAutotest() (le stesse verifiche che l'EA esegue in OnInit);
//  2. calendario contro gmtime_r();
//  3. offset/sigle di Roma e New York contro il database IANA del sistema
//     (Europe/Rome dal 1996, America/New_York dal 1987) ogni 15 minuti e
//     un secondo prima di ogni transizione;
//  4. ora locale -> UTC (ore ripetute e saltate) contro IANA;
//  5. profili broker STAGIONALE USA e UE: conversione server -> UTC;
//  6. i casi orari della specifica ricalcolati con mktime() di IANA.
#include "mql5_shim.h"

#include <cstdlib>
#include <cstring>
#include <ctime>

#include "hrk_pure.inc"

static long g_pass = 0;
static long g_fail = 0;

void HrkLog(string testo) { std::printf("%s\n", testo.c_str()); }

static void check(bool ok, const std::string &name)
{
    if (ok) {
        g_pass++;
        return;
    }
    g_fail++;
    if (g_fail <= 40)
        std::printf("FALLITO: %s\n", name.c_str());
}

static void setTz(const char *tz)
{
    setenv("TZ", tz, 1);
    tzset();
}

struct Tz {
    long off;
    std::string abbr;
    bool dst;
};

static Tz tzAt(long t)
{
    time_t tt = (time_t)t;
    struct tm r;
    localtime_r(&tt, &r);
    return Tz{r.tm_gmtoff, r.tm_zone ? r.tm_zone : "", r.tm_isdst > 0};
}

static std::string fmtUtc(long t)
{
    return HrkFmtDataOra((datetime)t, -1);
}

// --- 2. calendario
static void testCalendario()
{
    long passi = 0;
    for (long t = -86400L * 365 * 2; t < 4102444800L; t += 86400L * 3 + 3607) {
        time_t tt = (time_t)t;
        struct tm g;
        gmtime_r(&tt, &g);
        int a, m, d, h, mi, s, gs;
        HrkScomponi((datetime)t, a, m, d, h, mi, s, gs);
        bool ok = a == g.tm_year + 1900 && m == g.tm_mon + 1 && d == g.tm_mday && h == g.tm_hour &&
                  mi == g.tm_min && s == g.tm_sec && gs == g.tm_wday;
        ok = ok && HrkDataUtc(a, m, d, h, mi, s) == (datetime)t;
        check(ok, "calendario " + std::to_string(t));
        passi++;
    }
    std::printf("calendario: %ld istanti confrontati con gmtime_r\n", passi);
}

// --- 3. offset delle citta' contro IANA
static void testCitta(int citta, const char *tz, int annoDa, int annoA)
{
    setTz(tz);
    long da = (long)HrkDataUtc(annoDa, 1, 1, 0, 0, 0);
    long a = (long)HrkDataUtc(annoA, 1, 1, 0, 0, 0);
    long confronti = 0, transizioni = 0;
    long offPrec = tzAt(da).off;
    for (long t = da; t < a; t += 900) {
        Tz atteso = tzAt(t);
        if (atteso.off != offPrec) {
            // un secondo prima e all'istante della transizione
            transizioni++;
            Tz prima = tzAt(t - 1);
            bool v = false;
            string sigla;
            int off = HrkOffsetCittaSec(citta, (datetime)(t - 1), v, sigla);
            check(v && off == prima.off && sigla == prima.abbr, std::string(tz) + " 1 s prima di " + fmtUtc(t));
            offPrec = atteso.off;
        }
        bool v = false;
        string sigla;
        int off = HrkOffsetCittaSec(citta, (datetime)t, v, sigla);
        check(v && off == atteso.off && sigla == atteso.abbr, std::string(tz) + " a " + fmtUtc(t));
        confronti++;
    }
    std::printf("%s: %ld istanti (ogni 15 min, %d-%d) e %ld transizioni confrontati con IANA\n", tz, confronti,
                annoDa, annoA - 1, transizioni);
}

// --- 4. ora locale -> UTC
static void testLocaleAUtc(int citta, const char *tz, long offStd, long offDst)
{
    setTz(tz);
    long da = (long)HrkDataUtc(2000, 1, 1, 0, 0, 0);
    long a = (long)HrkDataUtc(2038, 1, 1, 0, 0, 0);
    long ok = 0, ambigue = 0;
    for (long t = da; t < a; t += 600) {
        long locale = t + tzAt(t).off;
        datetime utc = 0;
        int esito = HrkLocaleCittaAUtc(citta, (datetime)locale, utc);
        if (esito == CONV_OK) {
            check(utc == (datetime)t, std::string(tz) + " locale->UTC " + fmtUtc(t));
            ok++;
        } else if (esito == CONV_ND_AMBIGUA) {
            // deve esistere davvero due volte
            bool doppia = tzAt(locale - offStd).off == offStd && tzAt(locale - offDst).off == offDst;
            check(doppia, std::string(tz) + " ambigua non reale " + fmtUtc(t));
            ambigue++;
        } else {
            check(false, std::string(tz) + " ora reale giudicata inesistente " + fmtUtc(t));
        }
    }
    std::printf("%s: ora locale -> UTC su %ld istanti (%ld in ore ripetute) coerente con IANA\n", tz, ok + ambigue, ambigue);
}

// --- 5. profili broker stagionali
static void testProfiloStagionale(int calendario, const char *tzRiferimento)
{
    setTz(tzRiferimento);
    long da = (long)HrkDataUtc(2007, 1, 1, 0, 0, 0);
    long a = (long)HrkDataUtc(2038, 1, 1, 0, 0, 0);
    long ok = 0, ambigue = 0;
    for (long t = da; t < a; t += 900) {
        long off = tzAt(t).dst ? 10800 : 7200;
        long server = t + off;
        datetime utc = 0;
        int offSec = 0;
        int esito = HrkServerAUtc((datetime)server, PROFILO_STAGIONALE, 0, 120, 180, calendario, utc, offSec);
        if (esito == CONV_OK) {
            check(utc == (datetime)t && offSec == off, std::string("profilo ") + tzRiferimento + " " + fmtUtc(t));
            ok++;
        } else if (esito == CONV_ND_AMBIGUA) {
            bool doppia = !tzAt(server - 7200).dst && tzAt(server - 10800).dst;
            check(doppia, std::string("profilo ambiguo non reale ") + fmtUtc(t));
            ambigue++;
        } else {
            check(false, std::string("profilo: ora server reale giudicata inesistente ") + fmtUtc(t));
        }
    }
    std::printf("profilo STAGIONALE +2/+3 calendario %s: %ld ore server (%ld ripetute -> N/D) coerenti\n",
                calendario == CAL_UE ? "UE" : "USA", ok + ambigue, ambigue);
}

// --- 6. casi della specifica ricalcolati con mktime() IANA
static long nyLocaleAUtc(int a, int m, int g, int h, int mi)
{
    setTz("America/New_York");
    struct tm r;
    std::memset(&r, 0, sizeof r);
    r.tm_year = a - 1900;
    r.tm_mon = m - 1;
    r.tm_mday = g;
    r.tm_hour = h;
    r.tm_min = mi;
    r.tm_isdst = -1;
    return (long)mktime(&r);
}

static void testCasiSpecifica()
{
    struct Caso {
        int a, m, g, h, mi;
        const char *roma;
    } casi[] = {
        {2026, 3, 6, 9, 30, "ven 06/03/2026 15:30:00 CET (+01:00)"},
        {2026, 3, 9, 9, 30, "lun 09/03/2026 14:30:00 CET (+01:00)"},
        {2026, 3, 30, 9, 30, "lun 30/03/2026 15:30:00 CEST (+02:00)"},
        {2026, 10, 26, 9, 30, "lun 26/10/2026 14:30:00 CET (+01:00)"},
        {2026, 11, 2, 9, 30, "lun 02/11/2026 15:30:00 CET (+01:00)"},
        {2026, 7, 15, 20, 30, "gio 16/07/2026 02:30:00 CEST (+02:00)"},
    };
    for (const Caso &c : casi) {
        long utc = nyLocaleAUtc(c.a, c.m, c.g, c.h, c.mi);
        setTz("Europe/Rome");
        time_t tt = (time_t)utc;
        struct tm r;
        localtime_r(&tt, &r);
        char buf[64];
        std::snprintf(buf, sizeof buf, "%02d/%02d/%04d %02d:%02d:%02d %s", r.tm_mday, r.tm_mon + 1, r.tm_year + 1900,
                      r.tm_hour, r.tm_min, r.tm_sec, r.tm_zone);
        std::string iana = buf;
        std::string ea = HrkFmtCitta(CITTA_ROMA, (datetime)utc, -1);
        check(ea.find(iana) == 4 && ea == c.roma, "caso specifica Roma " + ea + " / IANA " + iana);
        datetime utcEa = 0;
        int esito = HrkLocaleCittaAUtc(CITTA_NEW_YORK, HrkDataUtc(c.a, c.m, c.g, c.h, c.mi, 0), utcEa);
        check(esito == CONV_OK && (long)utcEa == utc, "caso specifica New York -> UTC " + ea);
        std::printf("  New York %02d/%02d/%04d %02d:%02d -> UTC %s -> Roma %s (IANA %s)\n", c.g, c.m, c.a, c.h, c.mi,
                    fmtUtc(utc).c_str(), ea.c_str(), iana.c_str());
    }
}

int main()
{
    int passati = 0, falliti = 0;
    bool ok = HrkAutotest(passati, falliti);
    std::printf("HrkAutotest: %s (%d riuscite, %d fallite)\n", ok ? "superato" : "NON superato", passati, falliti);
    check(ok, "HrkAutotest");

    testCalendario();
    testCitta(CITTA_ROMA, "Europe/Rome", 1996, 2038);
    testCitta(CITTA_NEW_YORK, "America/New_York", 1987, 2038);
    testLocaleAUtc(CITTA_ROMA, "Europe/Rome", 3600, 7200);
    testLocaleAUtc(CITTA_NEW_YORK, "America/New_York", -18000, -14400);
    testProfiloStagionale(CAL_USA, "America/New_York");
    testProfiloStagionale(CAL_UE, "Europe/Rome");
    std::printf("casi orari della specifica (data di partenza a New York):\n");
    testCasiSpecifica();

    std::printf("\nTOTALE: %ld verifiche riuscite, %ld fallite\n", g_pass, g_fail);
    return g_fail == 0 ? 0 : 1;
}
