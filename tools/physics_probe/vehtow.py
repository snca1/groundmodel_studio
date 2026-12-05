"""Summarise vehicle tow runs: python vehtow.py "vt_tt_*" [accel_skip]

Columns: run, target speed, mean speed, pull force (N), force / weight,
total wheel load / weight, ride height (ref node z), lateral speed.
"""
import glob
import json
import os
import statistics as st
import sys

D = os.path.join(os.environ.get('LOCALAPPDATA', ''), 'BeamNG', 'BeamNG.drive', 'current', 'temp', 'gms_probe')
g = 9.81


def summary(path):
    d = json.load(open(path))
    o, m = d['opts'], d['mass']
    # Average only after the target speed has been reached (+0.4 s to settle), and never
    # before accelT, so slow acceleration through soft ground is not counted as drag.
    vT = o['vTarget']
    reached = next((r[0] for r in d['samples'] if r[2] >= 0.98 * vT), None) if vT > 0 else 0
    if reached is None:
        return None
    start = max(o.get('accelT', 1), reached + 0.4)
    w = [r for r in d['samples'] if r[0] > start]
    if not w:
        return None
    return {
        'name': os.path.basename(path)[:-5], 'vT': o['vTarget'], 'v': st.mean(r[2] for r in w),
        'F': st.mean(r[1] for r in w), 'Fsd': st.pstdev(r[1] for r in w), 'mass': m,
        'mu': st.mean(r[1] for r in w) / (m * g), 'load': st.mean(r[3] for r in w) / (m * g),
        'z': st.mean(r[4] for r in w), 'lat': st.mean(r[5] for r in w), 'n': len(w),
    }


if __name__ == '__main__':
    for f in sorted(glob.glob(os.path.join(D, sys.argv[1] + '.json'))):
        s = summary(f)
        if s:
            print(f"{s['name']:20s} vT={s['vT']:5.1f} v={s['v']:6.2f} F={s['F']:8.1f} sd={s['Fsd']:7.1f} "
                  f"F/W={s['mu']:6.3f} load/W={s['load']:5.3f} z={s['z']:8.3f} lat={s['lat']:.2f}")
