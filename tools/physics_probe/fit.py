import json, glob, os, statistics as st, math, itertools
D = r"C:\Users\pooper\AppData\Local\BeamNG\BeamNG.drive\current\temp\gms_probe"
g = 9.81
def pts(pat, vmax=12):
    out = []
    for f in sorted(glob.glob(os.path.join(D, pat + '.json'))):
        d = json.load(open(f)); o = d['opts']
        w = [r for r in d['samples'] if r[0] > o.get('accelT', 0.5)]
        v = st.mean(r[2] for r in w); mu = st.mean(r[1] for r in w) / (d['mass'] * g)
        if v <= vmax: out.append((v, mu))
    return out
sets = {'A2': (1.5, 0.5, 3, pts('tow_A2_*')), 'E2': (1.5, 0.5, 5, pts('tow_E2_*')), 'B': (1.5, 0.5, 8, pts('tow_B_*', 12))}
import sys
extra = sys.argv[1:] 
def model(form, s, k, vs, v, c, dl, sc):
    x = v / (c * vs)
    if form == 'exp': b = math.exp(-x ** dl)
    elif form == 'rat': b = 1 / (1 + x ** dl)
    return sc * (k + (s - k) * b)
for form in ['exp', 'rat']:
    best = None
    for c in [0.9 + 0.005 * i for i in range(60)]:
        for dl in [1.5 + 0.02 * i for i in range(40)]:
            for sc in [0.985, 0.99, 0.995, 1.0]:
                e = sum((model(form, s, k, vs, v, c, dl, sc) - mu) ** 2 for s, k, vs, P in sets.values() for v, mu in P)
                if best is None or e < best[0]: best = (e, c, dl, sc)
    e, c, dl, sc = best
    n = sum(len(P) for *_, P in sets.values())
    print(form, 'rms=%.4f c=%.3f delta=%.2f scale=%.3f' % (math.sqrt(e / n), c, dl, sc))
    for key, (s, k, vs, P) in sets.items():
        print('  ', key, ' '.join('%.1f:%+.3f' % (v, model(form, s, k, vs, v, c, dl, sc) - mu) for v, mu in P))
# baseline: our current model
e = sum((model('exp', s, k, vs, v, 1, 1.75, 1) - mu) ** 2 for s, k, vs, P in sets.values() for v, mu in P)
print('current graph model rms=%.4f' % math.sqrt(e / sum(len(P) for *_, P in sets.values())))
