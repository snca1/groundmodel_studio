"""Export the cornering and slope runs to docs/cornering-climbing-runs.csv (development only).

python cornerruns.py

Cornering runs (held slip angle): side_mu = sideways pull / total wheel load; model = the
Studio's behavior.sideGrip for the same case (static tire load, see modelcheck.py).
Slope runs: pull and wheel load as shares of the weight; normal_share = wheel load /
(weight x cos(slope)).
"""
import csv
import math
import os
import statistics as st
import sys

sys.path.insert(0, os.path.dirname(__file__))
import cornering as c  # noqa: E402
import cornerfit as cf  # noqa: E402

OUT = os.path.join(os.path.dirname(__file__), '..', '..', 'docs', 'cornering-climbing-runs.csv')
G = 9.81
HARD = dict(s=1.0, k=0.6, vs=3, h=0)
SANDF = dict(s=0.55, k=0.62, vs=5, h=0.01)
# prefix: vehicle, surface label, friction, depth, K
SETS = {
    'ca': ('pickup', 'hard', HARD, 0, 0), 'ca2': ('pickup', 'hard', HARD, 0, 0),
    'cvs1': ('pickup', 'hard, Stribeck 1', dict(HARD, vs=1), 0, 0), 'cvs8': ('pickup', 'hard, Stribeck 8', dict(HARD, vs=8), 0, 0),
    'cflat': ('pickup', 'flat 0.6/0.6', dict(s=0.6, k=0.6, vs=3, h=0), 0, 0),
    'crise': ('pickup', 'rising 0.6/0.8', dict(s=0.6, k=0.8, vs=3, h=0), 0, 0),
    'chalf': ('pickup', 'half 0.6/0.36', dict(s=0.6, k=0.36, vs=3, h=0), 0, 0),
    'csand': ('pickup', 'research sand', SANDF, 0.08, 7000), 'csand0': ('pickup', 'research sand, friction 0', dict(s=0, k=0, vs=5, h=0), 0.08, 7000),
    'csh': ('pickup', 'sand friction, no fluid', SANDF, 0, 0), 'css': ('pickup', 'sand friction, depth 0.08, K 0, density 0', SANDF, 0.08, 0),
    'csb': ('pickup', 'research sand, density 0', SANDF, 0.08, 7000),
    'csk35': ('pickup', 'research sand, K 3500', SANDF, 0.08, 3500), 'csk14': ('pickup', 'research sand, K 14000', SANDF, 0.08, 14000),
    'csk28': ('pickup', 'research sand, K 28000', SANDF, 0.08, 28000),
    'cu': ('utv', 'hard', HARD, 0, 0), 'cuflat': ('utv', 'flat 0.6/0.6', dict(s=0.6, k=0.6, vs=3, h=0), 0, 0),
    'cusand': ('utv', 'research sand', SANDF, 0.08, 7000),
}
SLOPES = {'flat': 0.0, 's10': 9.9, 's16': 15.8, 's31': 31.4}
FIELDS = ['run', 'vehicle', 'test', 'surface', 'static', 'sliding', 'stribeck', 'hydrodynamic', 'depth', 'K', 'slope_deg', 'direction',
          'speed', 'side_speed', 'slip_angle_deg', 'side_mu', 'pull_share', 'load_share', 'normal_share', 'spin_speed', 'note']


def prefix_of(name):
    return name.split('_')[0]


def corner_rows():
    out = []
    for f in sorted(os.listdir(c.D)):
        name = f[:-5]
        if not f.endswith('.json') or prefix_of(name) not in SETS or not ('_v' in name or '_side_' in name):
            continue
        veh, surface, gm, depth, K = SETS[prefix_of(name)]
        d = c.load(name)
        s = c.summary(d)
        L = cf.wheel_loads(d)
        W = d['mass'] * G
        tot = sum(L.values())
        note = ''
        if '_side_' in name and abs(s.get('v2', 0) - d['opts']['vTarget2']) > 0.2:
            note = 'did not reach the sideways speed (controller limit); not used'
        if veh == 'utv' and '_side_' in name:
            note = 'UTV tipped over sliding sideways; not used'
        out.append(dict(run=name, vehicle=veh, test='sideways slide' if '_side_' in name else 'held slip angle', surface=surface,
                        static=gm['s'], sliding=gm['k'], stribeck=gm['vs'], hydrodynamic=gm['h'], depth=depth, K=K, slope_deg=0, direction='',
                        speed=round(s['v'], 3), side_speed=round(s.get('v2', 0), 3), slip_angle_deg=round(s.get('alpha_eff', 0), 2),
                        side_mu=round(s['side'] / tot, 4) if tot else '', pull_share=round(s['pull'] / W, 4), load_share=round(tot / W, 4),
                        normal_share='', spin_speed='', note=note))
    return out


def slope_rows():
    out = []
    for f in sorted(os.listdir(c.D)):
        name = f[:-5]
        if not (f.endswith('.json') and (name.startswith('cl_') or name.startswith('cls_'))):
            continue
        d = c.load(name)
        w = [r for r in d['samples'] if r[0] > d['opts'].get('accelT', 2) + 0.5]
        W = d['mass'] * G
        if name.startswith('cls_'):
            slope, surface, kind, way = 'flat', {'12k0': 'research sand, friction 0', '12hard': 'sand friction, no fluid'}.get(name.split('_')[-1], 'research sand'), 'lock', 'up'
        else:
            _, slope, surface, kind, way = name.split('_')
            surface = 'research sand' if surface == 'sand' else 'hard'
        th = math.radians(SLOPES[slope])
        gm = SANDF if 'sand' in surface else HARD
        if 'friction 0' in surface:
            gm = dict(s=0, k=0, vs=5, h=0)
        depth, K = (0.08, 7000) if surface.startswith('research') else (0, 0)
        load = st.mean(r[3] for r in w)
        out.append(dict(run=name, vehicle='pickup', test={'roll': 'neutral tow', 'lock': 'locked tow', 'ramp': 'brake ramp', 'drive': '4WD full throttle, held still'}[kind],
                        surface=surface, static=gm['s'], sliding=gm['k'], stribeck=gm['vs'], hydrodynamic=gm['h'], depth=depth, K=K,
                        slope_deg=SLOPES[slope], direction='uphill' if way == 'up' else 'downhill', speed=round(st.mean(r[2] for r in w), 3),
                        side_speed='', slip_angle_deg='', side_mu='', pull_share=round(st.mean(r[1] for r in w) / W, 4),
                        load_share=round(load / W, 4), normal_share=round(load / (W * math.cos(th)), 4),
                        spin_speed=round(st.mean(r[8] for r in w), 2) if kind == 'drive' else '',
                        note='brake ramp: pull_share is the mean, see climbing.py for the peak' if kind == 'ramp' else ''))
    return out


def main():
    rows = corner_rows() + slope_rows()
    with open(OUT, 'w', newline='', encoding='utf-8') as f:
        wr = csv.DictWriter(f, fieldnames=FIELDS)
        wr.writeheader()
        wr.writerows(rows)
    print(f'{len(rows)} runs -> {os.path.normpath(OUT)}')


if __name__ == '__main__':
    main()
