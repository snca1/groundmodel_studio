"""Check the wheel-in-fluid model against the vehicle runs (development only).

python wheelcheck.py

For every run: the model's fluid force on all four wheels, with sinkage from the model
(buoyancy + lift carry each wheel's static load, capped at the hard ground), against the
measured force. Neutral runs on the hard-ground-capable depth (0.1) subtract the hard
baseline at the same speed; floating runs with ground friction 0 use the pull directly.
"""
import json
import os
import statistics as st
import sys

sys.path.insert(0, os.path.dirname(__file__))
import wheelfluid as wf  # noqa: E402
from vehtow import D, summary  # noqa: E402

SAND = dict(depth=0.1, rho=25000, K=6700, n=0.25, a=0.5)
VEH = {  # radius, tread width, hub radius, static wheel loads (N, from vehdump)
    'tt': (0.508, 0.295, 0.235, [6097, 6092, 7814, 8006]),
    'utv': (0.405, 0.195, 0.205, [1086, 1505, 2423, 2804]),
}
# Old vehicle tow runs (neutral): settings key -> groundmodel changes from SAND.
OLD = {'S': {}, 'Sa0': {'a': 0}, 'Sa1': {'a': 1}, 'SK2': {'K': 13400}, 'Srho1k': {'rho': 1000}, 'Sd03': {'depth': 0.3}}


def old_model(p, s, v, r, w):
    """Model in the graphs before these tests: normal speed only, step anisotropy, tread only."""
    import math
    if s <= 0:
        return 0.0, 0.0
    lim = math.acos(min(max(1 - s / r, -1), 1))
    n = 72
    dth = 2 * lim / n
    drag = lift = 0.0
    for i in range(n):
        th = -lim + (i + 0.5) * dth
        vn = abs(v * math.sin(th))
        stress = p['K'] * vn ** p['n'] * ((1 - p['a']) if th < 0 else 1)
        dA = w * r * dth
        drag += stress * abs(math.sin(th)) * dA
        lift += (-1 if th < 0 else 1) * stress * math.cos(th) * dA
    return drag, lift


def old_sink(p, load, v, r, w, depth):
    lo, hi = 0.0, depth

    def up(s):
        return p['rho'] * wf.G * w * wf.seg_area(r, s) + old_model(p, s, v, r, w)[1]
    if up(depth) < load:
        return depth
    for _ in range(40):
        mid = (lo + hi) / 2
        lo, hi = (lo, mid) if up(mid) >= load else (mid, hi)
    return hi


def predict(p, veh, v, vw_list=None, c=0.35, mode='blend'):
    r, w, rh, loads = VEH[veh]
    total_new = total_old = 0.0
    for i, load in enumerate(loads):
        vw = vw_list[i] if vw_list else v
        kw = dict(rh=r * 0 + rh, mode=mode)
        s, _ = wf.sink_for_load(p, load, v, vw, r, w, p['depth'], sidewalls=False, **kw)
        tread = wf.wheel_forces(p, s, v, vw, r, w, sidewalls=False, **kw)[0]
        both = wf.wheel_forces(p, s, v, vw, r, w, sidewalls=True, **kw)[0]
        total_new += tread + c * (both - tread)
        if not vw_list:
            total_old -= old_model(p, old_sink(p, load, v, r, w, p['depth']), v, r, w)[0]
    return total_new, total_old


def rows():
    out = []
    for veh in ('tt', 'utv'):
        base = {}
        for f in os.listdir(D):
            if f.startswith(f'vt_{veh}_H_') and f.endswith('.json'):
                s = summary(os.path.join(D, f))
                if s:
                    base[round(s['vT'])] = s['F']
        for key, over in OLD.items():
            p = dict(SAND, **over)
            for f in sorted(os.listdir(D)):
                if not (f.startswith(f'vt_{veh}_{key}_') and f.endswith('.json')):
                    continue
                s = summary(os.path.join(D, f))
                if not s or s['vT'] < 1 or s['lat'] > 0.3 or round(s['vT']) not in base:
                    continue
                out.append((f'{veh} {key} {round(s["vT"])} m/s neutral', p, veh, s['v'], None, -(s['F'] - base[round(s['vT'])])))
    # New floating runs, ground friction 0, depth 0.3 (no hard-ground contact, no subtraction).
    p03 = dict(SAND, depth=0.3)
    for name, over in (('fa_neu50', {}), ('fb_neu5_a0', {'a': 0}), ('fb_neu5_a1', {'a': 1})):
        s = summary(os.path.join(D, name + '.json'))
        out.append((f'utv floating {name} 5 m/s neutral', dict(p03, **over), 'utv', s['v'], None, -s['F']))
    for name, over in (('fb_stall', {}), ('fb_stall_a0', {'a': 0}), ('fb_stall_a1', {'a': 1}), ('fb_stall_K2', {'K': 13400})):
        d = json.load(open(os.path.join(D, name + '.json')))
        w = [r for r in d['samples'] if r[0] > d['opts']['accelT']]
        spin = {r9[0]: abs(st.mean(r[9][i][1] for r in w)) for i, r9 in enumerate(w[0][9])}
        vw = [spin['FR'], spin['FL'], spin['RR'], spin['RL']]
        out.append((f'utv floating {name} stall', dict(p03, **over), 'utv', 0.0, vw, -st.mean(r[1] for r in w)))
    return out


if __name__ == '__main__':
    cs = [0, 0.35, 0.5, 1]
    print(f"{'run':40s} {'measured':>9s} {'old':>7s} " + ' '.join(f'c={c:<5}' for c in cs))
    errs = {c: [] for c in cs}
    errs['old'] = []
    for label, p, veh, v, vw, meas in rows():
        news = []
        old = None
        for c in cs:
            n, o = predict(p, veh, v, vw, c)
            news.append(n)
            old = o if old is None else old
            errs[c].append(n / meas)
        if vw is None:
            errs['old'].append(old / meas)
        print(f"{label:40s} {meas:9.0f} {old if vw is None else float('nan'):7.0f} " + ' '.join(f'{n:7.0f}' for n in news))
    for k, e in errs.items():
        print(f'ratio model/measured {k}: median {st.median(e):.2f}, range {min(e):.2f}-{max(e):.2f}')
