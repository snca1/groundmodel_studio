"""Fit a cornering model to the held-slip-angle runs (development only): python cornerfit.py

Model (per normal load):  side mu = M * tanh(C * alpha / M)
  M = mu(slip) * tire factor at the measured wheel loads (load transfer included)
  slip = ks * speed * sin(alpha)       (sideways speed of the tread over the ground)
  C = cornering stiffness per unit load (per radian), a tire property
"""
import math
import statistics as st

import cornering as c

SETS = {
    'ca': dict(s=1.0, k=0.6, vs=3, h=0), 'cvs1': dict(s=1.0, k=0.6, vs=1, h=0), 'cvs8': dict(s=1.0, k=0.6, vs=8, h=0),
    'cflat': dict(s=0.6, k=0.6, vs=3, h=0), 'crise': dict(s=0.6, k=0.8, vs=3, h=0), 'chalf': dict(s=0.6, k=0.36, vs=3, h=0),
    'csand': dict(s=0.55, k=0.62, vs=5, h=0.01), 'csh': dict(s=0.55, k=0.62, vs=5, h=0.01),
    'cu': dict(s=1.0, k=0.6, vs=3, h=0), 'cuflat': dict(s=0.6, k=0.6, vs=3, h=0), 'cusand': dict(s=0.55, k=0.62, vs=5, h=0.01),
}
FLUID = {'csand', 'cusand'}
PICKUP = dict(no=1.36, full=0.5, slope=1.2e-4)
UTV = dict(no=1.4, full=0.4, slope=1e-4)
TIRES = {'cu': UTV, 'cuflat': UTV, 'cusand': UTV}


def mu(gm, slip):
    ve = gm['vs'] * 1.05 * 1.2
    return gm['k'] + (gm['s'] - gm['k']) * math.exp(-((slip / ve) ** 1.67)) + gm['h'] * slip


def tf(load, tire=PICKUP):
    return tire['full'] + (tire['no'] - tire['full']) * math.exp(-tire['slope'] * 0.62 * load)


def wheel_loads(d):
    w = c.window(d)
    loads = {}
    for r in w:
        for pw in r[9]:
            loads.setdefault(pw[0], []).append(pw[3])
    return {k: st.mean(v) for k, v in loads.items()}


def points():
    out = []
    for prefix, gm in SETS.items():
        for name in c.files(prefix + '_v*'):
            d = c.load(name)
            s = c.summary(d)
            L = wheel_loads(d)
            tot = sum(L.values())
            tire = TIRES.get(prefix, PICKUP)
            tf_eff = sum(n * tf(n, tire) for n in L.values()) / tot
            tf_static = tf(d['mass'] * 9.81 / 4, tire)
            out.append(dict(name=name, gm=gm, v=s['v'], a=math.radians(s['alpha_eff']), mu=s['side_mu'] * 9.81 * d['mass'] / tot,
                            tf=tf_eff, tf0=tf_static, sand=prefix in FLUID, veh='utv' if prefix in TIRES else 'pickup'))
    return out


def model(p, C, ks, use_tf=True):
    slip = ks * p['v'] * math.sin(p['a'])
    M = mu(p['gm'], slip) * (p['tf'] if use_tf else p['tf0'])
    return M * math.tanh(C * p['a'] / M)


def fit(pts):
    best = None
    for C in [x / 10 for x in range(50, 301, 2)]:
        for ks in [x / 100 for x in range(50, 151, 5)]:
            err = [model(p, C, ks) / p['mu'] - 1 for p in pts if not p['sand']]
            rms = math.sqrt(sum(e * e for e in err) / len(err))
            if not best or rms < best[0]:
                best = (rms, C, ks)
    return best


if __name__ == '__main__':
    allpts = points()
    for veh in ('pickup', 'utv'):
        rms, C, ks = fit([p for p in allpts if p['veh'] == veh])
        print(f'{veh}: best C {C:.1f} /rad ({C * math.pi / 180:.3f} per deg), slip scale {ks:.2f}, rms {rms * 100:.1f}%')
    pts = [p for p in allpts if p['veh'] == 'utv']
    rms, C, ks = fit(pts)
    print(f'best C {C:.1f} /rad ({C * math.pi / 180:.3f} per deg), slip scale {ks:.2f}, rms {rms * 100:.1f}%')
    for C2, ks2 in [(C, ks), (C, 1.0)]:
        print(f'-- C {C2}, ks {ks2}')
        for p in pts:
            m = model(p, C2, ks2)
            print(f"{p['name']:16s} v {p['v']:5.1f} a {math.degrees(p['a']):5.1f}  meas {p['mu']:.3f}  model {m:.3f}  {m / p['mu'] - 1:+6.1%}  tf {p['tf']:.3f}")
