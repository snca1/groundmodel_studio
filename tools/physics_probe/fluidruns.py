"""Export the fluid-traction runs to docs/fluid-traction-runs.csv (development only).

python fluidruns.py

Run files do not store the groundmodel, so the settings of every run are listed here.
Base vehicle settings: UTV on glamis_2_snca strip 1, stock GLAMIS_SAND fluid at depth 0.3
(fluidDensity 25000, K 6700, n 0.25, anisotropy 0.5), friction s = k = 0.6, vs 6, h 0.
Base probe settings: depth 1.5, density 0, K 1000, n 1, anisotropy 0, ground friction 0.
"""
import csv
import json
import os
import statistics as st

D = os.path.join(os.environ.get('LOCALAPPDATA', ''), 'BeamNG', 'BeamNG.drive', 'current', 'temp', 'gms_probe')
OUT = os.path.join(os.path.dirname(__file__), '..', '..', 'docs', 'fluid-traction-runs.csv')

VEH = dict(object='utv', mu=0.6, depth=0.3, rho=25000, K=6700, n=0.25, a=0.5, psi=8)
PROBE = dict(mu=0, depth=1.5, rho=0, K=1000, n=1, a=0, psi='')
MU0 = dict(mu=0)

RUNS = {
    # Ground grip while floating: ground friction 0.6 vs 0.
    'fa_lock': ({}, 'locked'), 'fa_lock0': (MU0, 'locked'),
    'fa_drive': ({}, 'full throttle'), 'fa_drive0': (MU0, 'full throttle'),
    'fa_stall': ({}, 'held still, full throttle'), 'fa_stall0': (MU0, 'held still, full throttle'),
    'fa_neu5': ({}, 'neutral'), 'fa_neu50': (MU0, 'neutral'),
    'fa_hold5': ({}, 'held at 5 m/s, full throttle (slewed sideways: unusable)'),
    'fa_hold50': (MU0, 'held at 5 m/s, full throttle (slewed sideways: unusable)'),
    'fa_H_drive': ({'depth': 0}, 'full throttle'), 'fa_H_stall': ({'depth': 0}, 'held still, full throttle'),
    'fa_d01_drive': ({'depth': 0.1}, 'full throttle'), 'fa_d01_drive0': ({'depth': 0.1, 'mu': 0}, 'full throttle'),
    # Fluid-only sweeps.
    'fb_stall': (MU0, 'held still, full throttle'),
    'fb_stall_a0': ({'mu': 0, 'a': 0}, 'held still, full throttle'),
    'fb_stall_a1': ({'mu': 0, 'a': 1}, 'held still, full throttle'),
    'fb_stall_K2': ({'mu': 0, 'K': 13400}, 'held still, full throttle'),
    'fb_stall_n1': ({'mu': 0, 'K': 1000, 'n': 1}, 'held still, full throttle (slewed sideways: unusable)'),
    'fb_stall_r1k': ({'mu': 0, 'rho': 1000}, 'held still, full throttle'),
    'fb_stall_d01': ({'mu': 0, 'depth': 0.1}, 'held still, full throttle'),
    'fb_lock0_a0': ({'mu': 0, 'a': 0}, 'locked'), 'fb_lock0_a1': ({'mu': 0, 'a': 1}, 'locked'),
    'fb_lock0_K0': ({'mu': 0, 'K': 0}, 'locked'),
    'fb_lock0_r1k': ({'mu': 0, 'rho': 1000}, 'locked (hit the tow force limit)'),
    'fb_neu5_a0': ({'mu': 0, 'a': 0}, 'neutral'), 'fb_neu5_a1': ({'mu': 0, 'a': 1}, 'neutral'),
}
for psi in (4, 8, 16, 30):
    RUNS[f'fp{psi}_rest'] = ({'mu': 0, 'psi': psi}, 'held still, neutral')
    RUNS[f'fp{psi}_stall'] = ({'mu': 0, 'psi': psi}, 'held still, full throttle')
    RUNS[f'fp{psi}_neu5'] = ({'mu': 0, 'psi': psi}, 'neutral')
    RUNS[f'fp{psi}_lock'] = ({'mu': 0, 'psi': psi}, 'locked')
    RUNS[f'fp{psi}_s01_neu5'] = ({'depth': 0.1, 'psi': psi}, 'neutral')
    RUNS[f'fp{psi}_H_neu5'] = ({'depth': 0, 'psi': psi}, 'neutral')

FIN, PLATE = 'gms_fin1 (vertical 1 x 0.3 m plate)', 'gms_hplate (horizontal 1 x 1 m plate)'
PROBES = {
    'ps_fn_1': (FIN, 0, {}, 'along its normal'),
    'ps_fi_05': (FIN, 90, {}, 'in its own plane'), 'ps_fi_1': (FIN, 90, {}, 'in its own plane'),
    'ps_fi_2': (FIN, 90, {}, 'in its own plane'), 'ps_fi_4': (FIN, 90, {}, 'in its own plane'),
    'ps_fi_n05_1': (FIN, 90, {'n': 0.5}, 'in its own plane'), 'ps_fi_n05_4': (FIN, 90, {'n': 0.5}, 'in its own plane'),
    'ps_hi_1': (PLATE, 0, {}, 'sliding in its own plane'), 'ps_hi_2': (PLATE, 0, {}, 'sliding in its own plane'),
    'ps_f45_1': (FIN, 45, {'mu': 1}, '45 deg to its normal; subtract ps_f45_1b'),
    'ps_f45_1b': (FIN, 45, {'mu': 1, 'K': 0}, 'friction baseline'),
    'pt_hi_a1': (PLATE, 0, {'a': 1}, 'sliding in its own plane'), 'pt_fi_a1': (FIN, 90, {'a': 1}, 'in its own plane'),
    'pt_hi_r1k': (PLATE, 0, {'rho': 1000}, 'floating, sliding in its own plane'),
    'pt_hi_r1k_k0': (PLATE, 0, {'rho': 1000, 'K': 0}, 'floating, sliding in its own plane'),
    'pt_hi_r3k_k0': (PLATE, 0, {'rho': 3000, 'K': 0}, 'floating, sliding in its own plane'),
    'pu_y0_a1': (FIN, 0, {'a': 1}, 'along its normal'), 'pu_y180_a1': (FIN, 180, {'a': 1}, 'along its normal, back first'),
    'pu_y0_a05': (FIN, 0, {'a': 0.5}, 'along its normal'), 'pu_y180_a05': (FIN, 180, {'a': 0.5}, 'along its normal, back first'),
    'pu_y45_a1': (FIN, 45, {'a': 1, 'mu': 1}, '45 deg; subtract pu_y45_k0'),
    'pu_y135_a1': (FIN, 135, {'a': 1, 'mu': 1}, '135 deg; subtract pu_y135_k0'),
    'pu_y45_k0': (FIN, 45, {'a': 1, 'mu': 1, 'K': 0}, 'friction baseline'),
    'pu_y135_k0': (FIN, 135, {'a': 1, 'mu': 1, 'K': 0}, 'friction baseline'),
    'pw_vert_a0': (PLATE, 0, {}, 'straight up (force2 - weight = drag)'),
    'pw_vert_a1': (PLATE, 0, {'a': 1}, 'straight up (force2 - weight = drag)'),
    'pw_up_a0': (PLATE, 0, {}, '45 deg up: forward + up'), 'pw_up_a05': (PLATE, 0, {'a': 0.5}, '45 deg up: forward + up'),
    'pw_up_a1': (PLATE, 0, {'a': 1}, '45 deg up: forward + up'),
    'pw_up_n05_a0': (PLATE, 0, {'n': 0.5}, '45 deg up: forward + up'),
    'pw_up_n05_a1': (PLATE, 0, {'n': 0.5, 'a': 1}, '45 deg up: forward + up'),
    'pw_still': (PLATE, 0, {}, 'held still (weight check)'),
    'pv_y45_n05': (FIN, 45, {'n': 0.5, 'mu': 1}, '45 deg; subtract ps_f45_1b'),
}

FIELDS = ['run', 'object', 'what', 'ground_mu', 'depth', 'density', 'K', 'n', 'anisotropy', 'tire_psi', 'yaw_deg',
          'v_target', 'v_mean', 'v2_target', 'force_N', 'force_sd_N', 'force2_N', 'mass_kg',
          'driven_tire_speed', 'front_depth_m', 'rear_depth_m', 'lateral_speed', 'samples']


def r3(x):
    return '' if x is None else round(x, 3)


def vehicle_row(name, over, what):
    d = json.load(open(os.path.join(D, name + '.json')))
    o = d['opts']
    w = [r for r in d['samples'] if r[0] > o.get('accelT', 2)]
    s = dict(VEH, **over)
    row = dict(run=name, object=s['object'], what=what, ground_mu=s['mu'], depth=s['depth'], density=s['rho'], K=s['K'],
               n=s['n'], anisotropy=s['a'], tire_psi=s['psi'], yaw_deg='', v_target=o.get('vTarget', 0),
               v_mean=r3(st.mean(r[2] for r in w)), force_N=r3(st.mean(r[1] for r in w)),
               force_sd_N=r3(st.pstdev(r[1] for r in w)), mass_kg=r3(d['mass']),
               lateral_speed=r3(st.mean(r[5] for r in w)), samples=len(w))
    if o.get('drive') and not o.get('hold'):
        # Free acceleration: report the speed at the end and mean acceleration.
        end = d['samples'][-1]
        row.update(v_mean=r3(end[2]), force_N=r3(d['mass'] * end[2] / end[0]), force_sd_N='',
                   what=what + ' (force_N = mass x mean acceleration, v_mean = speed at the end)')
    if len(w[0]) > 9:
        idx = {x[0]: i for i, x in enumerate(w[0][9])}
        def m(key, col):
            return st.mean(r[9][idx[key]][col] for r in w)
        row.update(driven_tire_speed=r3(max(abs(m('RR', 1)), abs(m('RL', 1)))),
                   front_depth_m=r3((m('FR', 2) + m('FL', 2)) / 2), rear_depth_m=r3((m('RR', 2) + m('RL', 2)) / 2))
        if len(w[0][9][0]) > 4:
            row['tire_psi'] = r3(st.mean(m(k, 4) for k in idx))
    return row


def probe_row(name, obj, yaw, over, what):
    d = json.load(open(os.path.join(D, name + '.json')))
    o = d['opts']
    if o.get('dir2'):
        w = [r for r in d['samples'] if 1.2 < r[0] < 3.3]
    else:
        # Steady part only: the probe drops out of the world about 9 m along the strip at depth 1.5.
        w = [r for r in d['samples'] if r[0] > 0.5 and r[4] > 37.45 and abs(r[6]) < 0.05][:-3]
    s = dict(PROBE, **over)
    f2 = [r[7] for r in w if len(r) > 7 and r[7] is not None]
    return dict(run=name, object=obj, what=what, ground_mu=s['mu'], depth=s['depth'], density=s['rho'], K=s['K'],
                n=s['n'], anisotropy=s['a'], tire_psi='', yaw_deg=yaw, v_target=o['vTarget'],
                v_mean=r3(st.mean(r[2] for r in w)), v2_target=o.get('vTarget2', ''),
                force_N=r3(st.mean(r[1] for r in w)), force_sd_N=r3(st.pstdev(r[1] for r in w)),
                force2_N=r3(st.mean(f2)) if f2 else '', mass_kg=r3(d['mass']),
                lateral_speed=r3(st.mean(r[5] for r in w)), samples=len(w))


if __name__ == '__main__':
    rows = [vehicle_row(n, *v) for n, v in RUNS.items() if os.path.exists(os.path.join(D, n + '.json'))]
    rows += [probe_row(n, *v) for n, v in PROBES.items() if os.path.exists(os.path.join(D, n + '.json'))]
    with open(OUT, 'w', newline='', encoding='utf-8') as f:
        writer = csv.DictWriter(f, fieldnames=FIELDS)
        writer.writeheader()
        writer.writerows(rows)
    print(f'{len(rows)} runs -> {os.path.normpath(OUT)}')
