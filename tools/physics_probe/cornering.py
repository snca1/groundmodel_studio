"""Summarise cornering (held slip angle) and slope runs (development only).

python cornering.py "<glob>"

Cornering runs hold a forward speed (vTarget) and a sideways speed (vTarget2) with the
heading held on the tow direction (yawHold), so the slip angle is atan(vTarget2 / vTarget).
The sideways pull equals the tires' total side force: side mu = sideways pull / weight.
Averages the steady window (after accelT, both speeds within 0.15 m/s of target).
"""
import fnmatch
import json
import math
import os
import statistics as st
import sys

sys.path.insert(0, os.path.dirname(__file__))
from vehtow import D  # noqa: E402

G = 9.81


def load(name):
    with open(os.path.join(D, name if name.endswith('.json') else name + '.json')) as f:
        return json.load(f)


def window(d, tol=0.15):
    o = d['opts']
    w = [r for r in d['samples'] if r[0] > o.get('accelT', 2)]
    if o.get('vTarget2') is not None:
        good = [r for r in w if abs(r[2] - o.get('vTarget', 0)) < tol and len(r) > 12 and abs(r[12] - o['vTarget2']) < tol]
        if len(good) >= 5:
            return good
    return w


def summary(d):
    w = window(d)
    m = d['mass']
    out = {
        'name': d['opts']['name'], 'n': len(w), 'mass': m,
        'v': st.mean(r[2] for r in w), 'pull': st.mean(r[1] for r in w),
        'load': st.mean(r[3] for r in w), 'z': st.mean(r[4] for r in w),
        'depth': st.mean(r[7] for r in w),
    }
    if len(w[0]) > 12:
        out['v2'] = st.mean(r[12] for r in w)
        out['side'] = st.mean(r[11] for r in w)
        out['side_sd'] = st.pstdev(r[11] for r in w)
        out['yaw'] = st.mean(r[13] for r in w)
        out['couple'] = st.mean(r[14] for r in w)
        out['alpha'] = math.degrees(math.atan2(out['v2'], out['v'])) if (out['v'] or out['v2']) else 0
        out['side_mu'] = out['side'] / (m * G)
        # Heading error is counter-clockwise; the velocity points atan(v2 / v) left of the tow direction.
        out['alpha_eff'] = out['alpha'] - st.mean(r[13] for r in w)
        out['slip_side'] = math.hypot(out['v2'], 0)
    return out


def files(pattern):
    return sorted(f[:-5] for f in os.listdir(D) if f.endswith('.json') and fnmatch.fnmatch(f[:-5], pattern))


if __name__ == '__main__':
    for pat in sys.argv[1:]:
        print('run                         n   speed  side v  alpha  a_eff  side mu    sd   pull/W  load/W  yaw   couple')
        for name in files(pat):
            s = summary(load(name))
            W = s['mass'] * G
            print(f"{s['name']:26s} {s['n']:3d} {s['v']:6.2f} {s.get('v2', 0):6.2f} {s.get('alpha', 0):6.1f} {s.get('alpha_eff', 0):6.2f}  "
                  f"{s.get('side_mu', 0):7.3f} {s.get('side_sd', 0) / W:5.3f}  {s['pull'] / W:6.3f}  {s['load'] / W:6.3f} "
                  f"{s.get('yaw', 0):5.2f} {s.get('couple', 0):7.0f}")
