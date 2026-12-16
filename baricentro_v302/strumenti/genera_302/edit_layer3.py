# edit_layer3.py — correzioni emerse dagli scenari d'integrazione (runtime MT5 simulato).
# 1) Attribuzione ambigua: il segnale si ricalcola anche quando la posizione ambigua non c'e' piu'
#    (chiusa a mano o dallo SL). Prima restava attivo e bloccava la ripresa fino al riavvio.
# 2) Log CONFERMA: una conferma su una M15 chiusa entro il confine dei segnali (scatto/ripresa)
#    viene scartata subito dal motore; il log ora lo dice invece di riportarla come "registrata".
import os
HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, '..', '..'))
F = os.path.join(ROOT, 'Baricentro_Momentum_XAUUSD_v3_02_no_lond_integrato.mq5')
raw = open(F, 'rb').read()
assert raw.startswith(b'\xef\xbb\xbf')
s = raw[3:].decode('utf-8')


def rep(old, new):
    global s
    n = s.count(old)
    assert n == 1, (n, old[:80])
    s = s.replace(old, new)


# 1) ricalcolo dell'attribuzione ambigua
rep('''   else if(g_dd.liqPending!=wasPending) DdSave();
   if(g_dd.liqPending && exp) DailyLossLiquidate(false);
  }''',
    '''   else if(g_dd.liqPending!=wasPending) DdSave();
   // v3.02: anche con un'attribuzione ambigua segnalata (la posizione puo' essere stata chiusa a mano
   // o dallo SL): il ricalcolo toglie la segnalazione quando la posizione non c'e' piu'
   if((g_dd.liqPending && exp) || g_ambiguous) DailyLossLiquidate(false);
  }''')

# 2) log della conferma entro il confine dei segnali
rep('''   if(res.buyMask!=0)
      Log("CONFERMA","BUY registrata: corpo "+Px(o)+"->"+Px(cl)+" attraversa verso l'alto "+BmxLinesToStr(res.buyMask)+" su "+bar);
   if(res.sellMask!=0)
      Log("CONFERMA","SELL registrata: corpo "+Px(o)+"->"+Px(cl)+" attraversa verso il basso "+BmxLinesToStr(res.sellMask)+" su "+bar);''',
    '''   // v3.02: conferma su una M15 chiusa entro il confine dei segnali: scartata subito dal motore
   bool cfOld=(g_pause.sigFrom>0 && r[c].time+g_periodSec<=g_pause.sigFrom);
   string cfTag=cfOld ? " (entro il confine dei segnali "+FmtSrvRome(g_pause.sigFrom)+": scartata, non usata per segnali)" : "";
   if(res.buyMask!=0)
      Log("CONFERMA","BUY "+(cfOld ? "rilevata" : "registrata")+": corpo "+Px(o)+"->"+Px(cl)+" attraversa verso l'alto "+BmxLinesToStr(res.buyMask)+" su "+bar+cfTag);
   if(res.sellMask!=0)
      Log("CONFERMA","SELL "+(cfOld ? "rilevata" : "registrata")+": corpo "+Px(o)+"->"+Px(cl)+" attraversa verso il basso "+BmxLinesToStr(res.sellMask)+" su "+bar+cfTag);''')

open(F, 'wb').write(raw[:3] + s.encode('utf-8'))
print('parte 3 ok')
