"""Summarise a hard-ground tire grip set (development only): python hardcurve.py ha

For a run prefix: locked-wheel friction against slip speed (locked: slip speed = tow
speed), peak friction from the brake ramps, and traction while spinning (stall runs), all
as vehicle mu = (pull - free-rolling pull) / weight. Prints the groundmodel friction curve
for comparison (typical tire contact: stribeckExponent 1.5, stribeckVelMult 1.2).
"""
import json
import math
import os
import statistics as st
import sys

sys.path.insert(0, os.path.dirname(__file__))
from vehtow import D  # noqa: E402

G = 9.81
GM = dict(s=1.0, k=0.6, vs=3.0)


def model_mu(slip, exponent=1.5, velmult=1.2, gm=GM):
    vs = gm['vs'] * 1.05 * velmult
    return gm['k'] + (gm['s'] - gm['k']) * math.exp(-((slip / vs) ** (exponent + 0.17)))


def load(name):
    path = os.path.join(D, name + '.json')
    return json.load(open(path)) if os.path.exists(path) else None


def steady(d):
    w = [r for r in d['samples'] if r[0] > d['opts'].get('accelT', 2)]
    return st.mean(r[1] for r in w), st.mean(r[2] for r in w), w


def roll_baseline(prefix):
    pts = []
    for f in os.listdir(D):
        if f.startswith(prefix + '_roll_') and f.endswith('.json'):
            d = json.load(open(os.path.join(D, f)))
            F, v, _ = steady(d)
            pts.append((v, F))
    pts.sort()

    def at(v):
        if not pts:
            return 0.0
        if v <= pts[0][0]:
            return pts[0][1]
        for (v0, f0), (v1, f1) in zip(pts, pts[1:]):
            if v <= v1:
                return f0 + (f1 - f0) * (v - v0) / (v1 - v0)
        return pts[-1][1]
    return at


def ramp_peak(d, base):
    """Highest 0.25 s mean of the pull during the brake ramp, and the ramp mu there."""
    s = [r for r in d['samples'] if r[0] > d['opts'].get('rampDelay', 3)]
    m = d['mass'] * G
    n = max(1, int(0.25 / (s[1][0] - s[0][0]))) if len(s) > 1 else 1
    best = None
    for i in range(len(s) - n):
        f = st.mean(r[1] for r in s[i:i + n])
        if not best or f > best[0]:
            best = (f, s[i + n // 2][10] if len(s[i]) > 10 else float('nan'), s[i + n // 2][2])
    return (best[0] - base(best[2])) / m, best[1]


def report(prefix, gm=GM, exponent=1.5, velmult=1.2):
    base = roll_baseline(prefix)
    rows = []
    for f in sorted(os.listdir(D)):
        if f.startswith(prefix + '_lock_') and f.endswith('.json'):
            d = json.load(open(os.path.join(D, f)))
            F, v, w = steady(d)
            rows.append((v, (F - base(v)) / (d['mass'] * G), st.pstdev(r[1] for r in w) / (d['mass'] * G)))
    out = {'lock': sorted(rows)}
    print(f'{prefix}: locked wheels (slip speed = tow speed)')
    print('  slip m/s   vehicle mu   sd     groundmodel mu   ratio')
    for v, mu, sd in out['lock']:
        gmu = model_mu(v, exponent, velmult, gm)
        print(f'  {v:7.2f}   {mu:9.3f}  {sd:5.3f}   {gmu:12.3f}   {mu / gmu:6.3f}')
    out['ramp'] = []
    for f in sorted(os.listdir(D)):
        if f.startswith(prefix + '_ramp_') and f.endswith('.json'):
            d = json.load(open(os.path.join(D, f)))
            peak, ramp_mu = ramp_peak(d, base)
            out['ramp'].append((d['opts']['vTarget'], peak, ramp_mu))
            print(f'  brake ramp at {d["opts"]["vTarget"]:g} m/s: peak vehicle mu {peak:.3f} (ramp mu {ramp_mu:.3f}); groundmodel static {gm["s"]:.2f}')
    out['stall'] = []
    for f in sorted(os.listdir(D)):
        if f.startswith(prefix + '_stall_') and f.endswith('.json'):
            d = json.load(open(os.path.join(D, f)))
            F, v, w = steady(d)
            spin = st.mean(r[8] for r in w)
            out['stall'].append((d['opts'].get('drive'), spin, -F / (d['mass'] * G)))
            print(f'  stall, throttle {d["opts"].get("drive")}: driven tires spin {spin:5.2f} m/s, traction {-F / (d["mass"] * G):.3f} x weight'
                  f' (groundmodel mu at that slip {model_mu(spin, exponent, velmult, gm):.3f})')
    return out


if __name__ == '__main__':
    for p in sys.argv[1:]:
        report(p)
