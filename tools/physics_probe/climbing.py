"""Summarise the slope runs (development only): python climbing.py cl

Run names: <prefix>_<slope>_<surface>_<kind>_<up|dn>, slope flat/s10/s16/s31, kind
roll (neutral), lock (brakes locked), ramp (brake ramp, uphill), drive (4WD, full throttle,
held still facing uphill). Every run is towed along the slope at 1 m/s with the heading held.
Pull is positive in the direction of travel.

Per slope and surface:
  gravity share   (F_up - F_dn) / 2 / (m g sin(slope))     (1 = the full along-slope weight)
  normal load     wheel load sum / (m g cos(slope))
  rolling         (F_up + F_dn) / 2 / (m g cos(slope))      (resistance per normal load)
  locked mu       (F_up + F_dn) / 2 / (m g cos(slope))      (sliding at 1 m/s)
  peak mu         brake-ramp peak (uphill, minus gravity and rolling) / (m g cos(slope))
  drive           traction holding still facing uphill: (m g sin - F) / (m g cos)
"""
import json
import math
import os
import statistics as st
import sys

sys.path.insert(0, os.path.dirname(__file__))
from vehtow import D  # noqa: E402

G = 9.81
SLOPES = {'flat': 0.0, 's10': 9.9, 's16': 15.8, 's31': 31.4}


def load(name):
    p = os.path.join(D, name + '.json')
    if not os.path.exists(p):
        return None
    with open(p) as f:
        return json.load(f)


def steady(d):
    w = [r for r in d['samples'] if r[0] > d['opts'].get('accelT', 2) + 0.5]
    return w


def mean(w, i):
    return st.mean(r[i] for r in w)


def ramp_peak(d):
    s = [r for r in d['samples'] if r[0] > d['opts'].get('rampDelay', 2.5)]
    n = max(1, int(0.25 / (s[1][0] - s[0][0])))
    best = max(range(len(s) - n), key=lambda i: st.mean(r[1] for r in s[i:i + n]))
    return st.mean(r[1] for r in s[best:best + n]), s[best + n // 2][10]


def slope_report(prefix, slope, surface):
    th = math.radians(SLOPES[slope])
    out = {'slope': slope, 'deg': SLOPES[slope], 'surface': surface}
    runs = {}
    for kind in ('roll', 'lock', 'ramp', 'drive'):
        for way in ('up', 'dn'):
            d = load(f'{prefix}_{slope}_{surface}_{kind}_{way}')
            if d:
                runs[kind, way] = d
    if not runs:
        return None
    m = next(iter(runs.values()))['mass']
    W = m * G
    out['mass'] = m
    N = W * math.cos(th)
    gsin = W * math.sin(th)
    if ('roll', 'up') in runs and ('roll', 'dn') in runs:
        wu, wd = steady(runs['roll', 'up']), steady(runs['roll', 'dn'])
        fu, fd = mean(wu, 1), mean(wd, 1)
        out['gravity_share'] = (fu - fd) / 2 / gsin if th > 0 else float('nan')
        out['rolling'] = (fu + fd) / 2 / N
        out['load_share'] = (mean(wu, 3) + mean(wd, 3)) / 2 / N
        out['depth'] = (mean(wu, 7) + mean(wd, 7)) / 2
        out['roll_up'] = fu / W
    if ('lock', 'up') in runs and ('lock', 'dn') in runs:
        fu, fd = mean(steady(runs['lock', 'up']), 1), mean(steady(runs['lock', 'dn']), 1)
        out['locked_mu'] = (fu + fd) / 2 / N
    if ('ramp', 'up') in runs:
        peak, ramp_mu = ramp_peak(runs['ramp', 'up'])
        roll = out.get('rolling', 0) * N
        out['peak_mu'] = (peak - gsin - roll) / N
        out['ramp_mu'] = ramp_mu
    if ('drive', 'up') in runs:
        w = steady(runs['drive', 'up'])
        f = mean(w, 1)
        out['drive_traction'] = (gsin - f) / N
        out['drive_spin'] = mean(w, 8)
        out['drive_speed'] = mean(w, 2)
    return out


def report(prefix):
    rows = []
    print('slope  deg  surface  gravity  load/N  rolling  locked mu  peak mu  drive (4WD)  spin   depth')
    for slope in SLOPES:
        for surface in ('hard', 'sand'):
            r = slope_report(prefix, slope, surface)
            if not r:
                continue
            rows.append(r)

            def f(k, fmt='{:7.3f}'):
                v = r.get(k)
                return fmt.format(v) if v is not None and v == v else '     - '
            print(f"{slope:5s} {r['deg']:4.1f}  {surface:6s}  {f('gravity_share')}  {f('load_share', '{:6.3f}')}  {f('rolling')}  "
                  f"{f('locked_mu', '{:9.3f}')}  {f('peak_mu')}  {f('drive_traction', '{:11.3f}')}  {f('drive_spin', '{:5.1f}')}  {f('depth', '{:6.3f}')}")
    return rows


if __name__ == '__main__':
    for p in sys.argv[1:] or ['cl']:
        report(p)
