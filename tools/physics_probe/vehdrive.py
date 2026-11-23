"""Summarise full-throttle drive runs (gmsVehTow drive mode): python vehdrive.py "fl_*drive*"

Columns: ground speed at 1..5 s, mean acceleration over the run (g), and mean tire
surface speed over ground speed at the end (wheelspin; 1.0 = rolling without slip).
"""
import glob
import json
import os
import sys

sys.path.insert(0, os.path.dirname(__file__))
from vehtow import D  # noqa: E402


def at(samples, t, col):
    return min(samples, key=lambda r: abs(r[0] - t))[col]


for f in sorted(glob.glob(os.path.join(D, sys.argv[1] + '.json'))):
    d = json.load(open(f))
    s = d['samples']
    if not s:
        continue
    T = s[-1][0]
    speeds = ' '.join(f"{at(s, t, 2):5.2f}" for t in (1, 2, 3, 4, 5) if t <= T + 0.05)
    end = s[-1]
    spin = end[6] / end[2] if len(end) > 6 and end[2] > 0.2 else float('nan')
    print(f"{os.path.basename(f)[:-5]:22s} v@1..5s: {speeds}  accel={end[2] / T / 9.81:.3f} g  spin={spin:.2f} z={end[4]:.3f}")
