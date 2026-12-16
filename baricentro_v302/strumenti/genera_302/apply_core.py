import os
HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, '..', '..'))
import sys,re
SP=HERE + '/'
F=os.path.join(ROOT, 'Baricentro_Momentum_XAUUSD_v3_02_no_lond_integrato.mq5')
raw=open(F,'rb').read()
assert raw.startswith(b'\xef\xbb\xbf')
txt=raw[3:].decode('utf-8')
lines=txt.split('\n')   # CR preserved at line ends where present
def find(pred,start=0):
    for i in range(start,len(lines)):
        if pred(lines[i].rstrip('\r')): return i
    raise SystemExit('not found')
def rd(n): return open(SP+n).read().rstrip('\n').split('\n')
# --- section 8
a=find(lambda l:l.startswith('// 8. STATO DI RISCHIO PERSISTENTE'))-1
b=find(lambda l:l.startswith('// 9. PROFILO CONTO FTMO'),a)-1   # header '//====' line of sec 9
assert lines[a].startswith('//====') and lines[b].startswith('//====')
# keep blank line before sec9 header
lines[a:b]=rd('sec8_302.txt')+['']
# --- decision input structs
a=find(lambda l:l.startswith('struct BV3_DecisionInput'))
b=find(lambda l:l.startswith('void BV3_DecisionInputDefaults'),a)
c=find(lambda l:l=='  }',b)
lines[a:c+1]=rd('sec9_302.txt')
# --- decide .. summary
a=find(lambda l:l.startswith("// L'UNICA funzione decisionale"))
b=find(lambda l:l.startswith('string BV3_SummaryText'),a)
c=find(lambda l:l=='  }',b)
lines[a:c+1]=rd('sec9b_302.txt')
# --- remove section 10 (up to the #endif of BV3_CORE_MQH)
a=find(lambda l:l.startswith('// 10. PAGINA METRIX'))-1
assert lines[a].startswith('//====')
e=find(lambda l:l=='#endif',a)
# insert END marker before #endif
lines[a:e]=['// END_BV3_CORE','']
# BEGIN marker before #define BV3_VERSION
i=find(lambda l:l.startswith('#define BV3_VERSION'))
lines[i]='#define BV3_VERSION "3.02"'
lines.insert(i,'// BEGIN_BV3_CORE')
# --- BMX threshold/breached
s='\n'.join(lines)
old_thr='''double BmxDdThreshold(double refBalance,double pct,double flow)
  {
   return NormalizeDouble(NormalizeDouble(refBalance*(1.0-pct/100.0),2)+flow,2);
  }
bool BmxDdBreached(double equity,double threshold)
  {
   return (NormalizeDouble(equity,2)<=NormalizeDouble(threshold,2));
  }
// nuovo giorno di Roma: il blocco decade, una liquidazione incompleta resta da finire'''
new_thr='''// v3.02: un solo criterio al centesimo per modulo giornaliero, stato di rischio e decisione
double BmxDdThreshold(double refBalance,double pct,double flow)
  {
   return BV3_InternalThreshold(refBalance,pct,flow);
  }
bool BmxDdBreached(double equity,double threshold)
  {
   return BV3_InternalHit(equity,threshold);
  }
// nuovo giorno di Roma: il blocco del giorno decade (la pausa di calendario 3.02 resta nello
// stato di rischio del conto e nel record d'istanza), una liquidazione incompleta resta da finire'''
assert old_thr in s; s=s.replace(old_thr,new_thr)
# --- pause block before END_CORE
pz='\n'.join(rd('bmx_pause_302.txt'))
k=s.index('\n// END_CORE')
s=s[:k]+'\n'+pz+'\n'+s[k:]
open(F,'wb').write(b'\xef\xbb\xbf'+s.encode('utf-8'))
print('ok', s.count('\n')+1)
