"""Compare candidate groundmodels against a hard-ground baseline for one vehicle.

python vehcompare.py <baseline prefix> <candidate prefix> [candidate prefix ...]
e.g. python vehcompare.py s1_utv_H c_utv_C1 c_utv_C2

Per speed: sand resistance = pull force minus the baseline pull at that speed (share
of weight), and ride height change vs the baseline (negative = sits lower).
Locked runs give ground friction = (lock - lock0) / weight.
"""
import os
import sys

sys.path.insert(0, os.path.dirname(__file__))
from vehtow import D, summary  # noqa: E402


def runs(prefix):
    out = {}
    for name in os.listdir(D):
        if name.startswith(prefix + '_') and name.endswith('.json'):
            s = summary(os.path.join(D, name))
            if s:
                out[name[len(prefix) + 1:-5]] = s
    return out


base = runs(sys.argv[1])
for prefix in sys.argv[2:]:
    cand = runs(prefix)
    cells = []
    for key in sorted((k for k in cand if k.isdigit()), key=int):
        c = cand[key]
        b = base.get(key) or base.get('%02d' % max(int(key), 1)) or base.get('01')
        if not b:
            continue
        sand = (c['F'] - b['F']) / (c['mass'] * 9.81)
        cells.append(f"{int(key):2d}m/s sand={sand:+.3f} dz={c['z'] - b['z']:+.3f} sd={c['Fsd'] / (c['mass'] * 9.81):.2f}")
    grip = ''
    if 'lock' in cand and 'lock0' in cand:
        grip = f" | ground mu={(cand['lock']['F'] - cand['lock0']['F']) / (cand['lock']['mass'] * 9.81):.3f}"
    print(prefix + ': ' + ' | '.join(cells) + grip)
