"""Writes Stonks/Facts.lua from ForeverDB (https://github.com/foreverfraddons/forever-db, GPL-3.0): what drops, what can be gathered or
skinned, what vendors sell and what recipes need. Run it again when ForeverDB has a newer release.
Usage: python build_facts.py tables.zip items.json      items.json is any https://umbralmarket.com/api/forever/v1/items answer; it only
decides which drops sell often enough to be worth listing."""
import collections, json, re, statistics, sys, zipfile
from pathlib import Path
Z = zipfile.ZipFile(sys.argv[1]); T = lambda n: json.loads(Z.read(f'tables/{n}.json'))
OUT = Path(__file__).resolve().parent.parent/'Stonks/Facts.lua'
MATS = {0, 5, 7, 9, 15}
HOME = {'A': {1426, 1429, 1432, 1433, 1436, 1438, 1439, 1453, 1455, 1457}, 'H': {1411, 1412, 1413, 1420, 1421, 1454, 1456, 1458}}
SKIP = {263384}      # Mister Graphed sells rare goods far below the auction house: probably limited or not for gold
CITY = {1453, 1455, 1457, 1454, 1456, 1458}; FOE = {'A': HOME['H'], 'H': HOME['A']}

M = json.load(open(sys.argv[2], encoding='utf8')); sells = {}
for r in M['rows']:
    r = dict(zip(M['fields'], r)); sells[r['id']] = max(sells.get(r['id'], 0), r['sold_per_day'] or 0)
item = {int(i): v for i, v in T('item').items()}; info = T('iinfo'); npc = {int(i): v for i, v in T('npc').items()}; friendly = T('nfac'); umap = T('umap')
free = lambda i: i in item and item[i][0] and (info.get(str(i)) or [0])[0] in (0, 2)          # can be sold on to another player
zones = {int(m) for m, v in umap.items() if v[2] == 3}
def place(pts):
    n = {int(m): len(p)//2 for m, p in pts.items() if int(m) in zones}; return max(n, key=n.get) if n else None, sum(n.values())
where = {int(k[1:]): place(v) for k, v in T('spz').items() if k[0] == 'c'}
for k, v in T('spm').items():
    if k[0] == 'c' and not (where.get(int(k[1:])) or (0,))[0]: where[int(k[1:])] = place(v)
lv = collections.defaultdict(list)
for n, (m, _) in where.items():
    if m and n in npc and str(n) not in friendly and npc[n][2]: lv[m].append(npc[n][2])
zlevel = {m: 1 if m in CITY else int(statistics.quantiles(v, n=4)[0]) if len(v) > 3 else 60 for m, v in lv.items()}; zlevel.update({m: 1 for m in CITY}); zlevel[1416] = 30
pairs = lambda r: list(zip(r[::2], r[1::2])) if r and not isinstance(r[0], list) else [tuple(x) for x in r]
seen = T('seen')
def ladder(rows):                                          # by level: keep a monster only if its chance beats every easier one
    out, best = [], 0
    for g in sorted(rows, key=lambda g: (g[1], -g[2])):
        if g[2] >= best*1.1 and g[2] > best: out.append(g); best = g[2]
    return out

drops = []
for i, r in T('drop').items():
    i = int(i)
    if not free(i) or item[i][4] not in MATS or sells.get(i, 0) < 20: continue
    got = []
    for n, pc in pairs(r):
        m, k = where.get(n, (None, 0)); x = npc.get(n); s = (seen.get(f'c{n}') or {}).get(str(i))
        if not m or k < 6 or not x or x[4] or str(n) in friendly or not x[3] or pc < 500 or not s or s[1] < 20: continue      # real kills by players, at least 20
        got.append((i, int(x[3]), round(min(1000, 1000*s[0]/s[1])), m, x[0]))
    keep = {g for side in 'AH' for g in ladder([g for g in got if g[3] not in FOE[side]])}
    drops += sorted(keep)
skin = []
for i, r in T('skin').items():
    i = int(i); band = collections.defaultdict(list)
    if not free(i): continue
    for n, pc in pairs(r):
        m, k = where.get(n, (None, 0)); x = npc.get(n)
        if m and k >= 4 and x and not x[4]: band[(int(x[3])+4)//5*5].append((pc//10, m))
    for side in 'AH':                                      # beasts of about the same level together: single ones have too few counts
        got = []
        for l, z in band.items():
            z = [g for g in z if g[1] not in FOE[side]]
            if len(z) >= 3 and (pc := int(statistics.median(g[0] for g in z))) >= 150: got.append((i, l, min(1000, pc), collections.Counter(g[1] for g in z).most_common(1)[0][0]))
        for i_, l, pc, m in ladder(got): skin.append((i_, 393, l*5 if l > 20 else max(1, (l-10)*10), pc, m, l))
skin = sorted(set(skin))
obj = T('obj'); name = {v[0].lower(): i for i, v in item.items() if v[0] and (v[4] == 7 or v[4] == 0 or v[4] == 5)}; node = {}
for o, g in T('gnode').items():
    if g['k'] not in 'hm' or not g.get('sk'): continue
    n = obj.get(o); n = (n[0] if isinstance(n, list) else n.get('n')) if n else None
    if not isinstance(n, str): continue
    n = n.lower(); want = n if g['k'] == 'h' else re.sub(r'^(ooze covered|rich|small|hakkari) ', '', n); want = want if g['k'] == 'h' else re.sub(r' (mineral vein|vein|deposit)$', ' ore', want)
    i = name.get(want)
    if not i or i not in g['i'] or not free(i): continue
    a = node.setdefault(i, [182 if g['k'] == 'h' else 186, g['sk'], collections.Counter()]); a[1] = min(a[1], g['sk'])
    for m, k in (g.get('z') or {}).items():
        if int(m) in zones: a[2][int(m)] += k
gather = [(i, line, sk, *[(sorted((c for c in z.items() if c[0] not in FOE[s]), key=lambda c: -c[1])+[(0, 0)]*2)[k][0] for s in 'AH' for k in (0, 1)]) for i, (line, sk, z) in node.items()]

price = {int(i): max(1, round(v[0]/(v[2] if len(v) > 2 and v[2] else 1))) for i, v in T('iprice').items() if v[0]}
limit = T('vlim'); shop = T('vendx'); vend, basic = [], {}
for i, ns in T('vend').items():
    i = int(i)
    if i not in price or i not in item: continue
    can = []
    for n in ns:
        m, _ = where.get(n, (None, 0)); x = npc.get(n); s = (shop.get(str(n)) or {}).get(str(i)) or {}
        if n in SKIP or not m or not x or str(n) not in friendly or s.get('r'): continue
        fair = 'Darkmoon' in str(x[1]) or n == 14860          # these only stand somewhere while the Faire is open
        if fair: m = 0
        few = str(i) in (limit.get(str(n)) or {}) or 'n' in s; can.append((few, fair, m not in CITY, 1 if fair else zlevel.get(m, 60), n, m, x[0], friendly[str(n)], s.get('p') and round(s['p']/(s.get('s') or 1))))
    if not can: continue
    if any(not c[0] and not c[1] for c in can): basic[i] = price[i]
    if item[i][4] in MATS | {1} and free(i) and sells.get(i, 0) >= 1:
        for s in 'AH':
            c = min((c for c in can if s in c[7] and c[5] not in FOE[s]), default=None)
            if c: vend.append((i, max(price[i], c[8] or 0), c[6], c[5], int(c[0] or item[i][4] == 9), c[3], s))

spell = T('spell'); craft = []
for s, r in T('recipe').items():
    if not r.get('m') or not r.get('re') or not free(r['m']): continue
    x = spell.get(s) or {}; cd = max(x.get('cd') or 0, x.get('ccd') or 0) >= 3600000
    craft.append((int(s), r['s'], r['m'], int(cd), ' '.join(f'{a} {n}' for a, n in r['re'].items())))
need = {int(a) for c in craft for a in c[4].split()[::2]}
q = lambda v: '"'+v.replace('\\', '\\\\').replace('"', '\\"').encode('ascii', 'ignore').decode()+'"' if isinstance(v, str) else str(v)
rows = lambda z: '{\n'+',\n'.join('{'+','.join(map(q, r))+'}' for r in z)+'}'
s = f'''-- Made by tools/build_facts.py. Uses data from ForeverDB (https://github.com/foreverfraddons/forever-db), the open World of Warcraft:
-- Forever database, GPL-3.0. Its loot and skinning counts come from Drop Tables contributors (https://github.com/valcheffnet/DropTables),
-- CC BY-SA 4.0, and others; see CREDITS.md. Game facts belong to Blizzard Entertainment.
local _, ns = ...
ns.Facts = {{
home={{Alliance={{{','.join(f'[{m}]=1' for m in sorted(HOME['A']))}}},Horde={{{','.join(f'[{m}]=1' for m in sorted(HOME['H']))}}}}},
-- item, skill line, skill, then two maps for the Alliance and two for the Horde
gather={rows(gather)},
-- item, 393, skill, chance in 1000, map, level of the beast
skin={rows(skin)},
-- item, level, chance in 1000, map, monster
drops={rows(drops)},
-- item, price, vendor, map (0 = the Darkmoon Faire), 1 if the stock is limited, level of the area, side
vend={rows(vend)},
-- what every vendor always has, for the cost of crafting
basic={{{','.join(f'[{i}]={p}' for i, p in sorted(basic.items()) if i in need)}}},
-- spell = "skill line, item made, 1 if it has a long cooldown : reagents and how many"
craft={{
{(','+chr(10)).join(f'[{c[0]}]="{c[1]} {c[2]} {c[3]}:{c[4]}"' for c in craft)}}}
}}
'''
OUT.write_text(s, encoding='utf8', newline='\n')
print({k: len(v) for k, v in dict(gather=gather, skin=skin, drops=drops, vend=vend, craft=craft).items()}, len(s))
if '-v' in sys.argv:
    nm = lambda i: item[i][0]; zn = lambda m: (umap.get(str(m)) or ['-'])[0]
    for g in gather[:60]: print(nm(g[0]), g[1:3], [zn(m) for m in g[3:]])
    for g in skin[:12]: print(nm(g[0]), g[2:4], zn(g[4]), g[5])
    for g in drops[::60]: print(nm(g[0]), g[1:3], zn(g[3]), g[4])
    for g in vend[::60]: print(nm(g[0]), g[1:3], zn(g[3]), g[4:])
    print('cooldowns', [spell[str(c[0])]['n'] for c in craft if c[3]][:40]); print({zn(m): l for m, l in zlevel.items()})
