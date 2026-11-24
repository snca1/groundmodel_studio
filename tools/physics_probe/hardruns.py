"""Export the hard-ground grip runs to docs/hard-ground-runs.csv (development only).

python hardruns.py

All runs: stock Gavril D-Series pickup (`pickup`), glamis_2_snca strip 1, groundmodel with
defaultDepth 0, static 1.0, sliding 0.6, Stribeck velocity 3, hydrodynamic 0, strength 1.
Tires are the pickup's 16x7 "alt_standard" parts. vehicle_mu = (pull - free-rolling pull
at the same speed) / weight; for stall runs it is the driven axle's traction / weight.
"""
import csv
import json
import os
import statistics as st
import sys

sys.path.insert(0, os.path.dirname(__file__))
import hardcurve as hc  # noqa: E402

OUT = os.path.join(os.path.dirname(__file__), '..', '..', 'docs', 'hard-ground-runs.csv')
SETS = {'ha': '225_75', 'ht205_55': '205_55', 'ht215_65': '215_65', 'ht225_75': '225_75', 'ht245_75': '245_75',
        'ht265_75': '265_75', 'hm15': '225_75'}
FIELDS = ['run', 'tire', 'radius_m', 'width_m', 'noLoadCoef', 'fullLoadCoef', 'loadSensitivitySlope', 'mass_kg',
          'wheel_load_N', 'mode', 'v_target', 'v_mean', 'slip_speed', 'vehicle_mu', 'force_sd_over_weight',
          'groundmodel_mu', 'ratio', 'note']


def tire_info(size):
    d = json.load(open(os.path.join(hc.D, f'veh_pickup_{size}.json')))
    w = d['wheels'][0]
    return w['radius'], w['tireWidth'], w['noLoadCoef'], w['fullLoadCoef'], w['loadSensitivitySlope']


def rows():
    out = []
    for prefix, size in SETS.items():
        info = tire_info(size)
        base = hc.roll_baseline(prefix)
        for f in sorted(os.listdir(hc.D)):
            if not (f.startswith(prefix + '_') and f.endswith('.json')) or 'respawn' in f:
                continue
            name = f[:-5]
            d = json.load(open(os.path.join(hc.D, f)))
            o, m = d['opts'], d['mass']
            weight = m * hc.G
            row = dict(run=name, tire=size.replace('_', '/') + 'R16', radius_m=info[0], width_m=info[1], noLoadCoef=info[2],
                       fullLoadCoef=info[3], loadSensitivitySlope=info[4], mass_kg=round(m, 1), wheel_load_N=round(weight / 4),
                       v_target=o.get('vTarget'), note='')
            if prefix == 'hm15':
                row['note'] = 'mass scaled x1.46 with setNodeMass' if m > 3000 else 'mass scaling had reverted: same as stock'
            if '_lock_' in name or '_roll_' in name:
                F, v, w = hc.steady(d)
                row.update(mode='locked' if '_lock_' in name else 'free rolling', v_mean=round(v, 3),
                           force_sd_over_weight=round(st.pstdev(r[1] for r in w) / weight, 4))
                if '_lock_' in name:
                    mu = (F - base(v)) / weight
                    gm = hc.model_mu(v)
                    row.update(slip_speed=round(v, 3), vehicle_mu=round(mu, 4), groundmodel_mu=round(gm, 4), ratio=round(mu / gm, 4))
                else:
                    row.update(vehicle_mu=round(F / weight, 4), note=(row['note'] + '; ' if row['note'] else '') + 'pull / weight (rolling resistance)')
            elif '_ramp_' in name:
                peak, ramp_mu = hc.ramp_peak(d, base)
                row.update(mode='brake ramp (peak)', v_mean=o['vTarget'], vehicle_mu=round(peak, 4), groundmodel_mu=1.0,
                           ratio=round(peak, 4), note=f'ramp mu at peak {ramp_mu:.3f}')
            elif '_stall_' in name:
                w = [r for r in d['samples'] if r[0] > o.get('accelT', 2)]
                F = -st.mean(r[1] for r in w)
                loads = {x[0]: st.mean(r[9][i][3] for r in w) for i, x in enumerate(w[0][9])}
                spins = {x[0]: st.mean(abs(r[9][i][1]) for r in w) for i, x in enumerate(w[0][9])}
                spinner = max(('RL', 'RR'), key=lambda k: spins[k])
                gm = hc.model_mu(spins[spinner])
                if spins[spinner] > 1:
                    mu = F / (2 * loads[spinner])
                    note = f'open differential: {spinner} spins, traction = 2 x its grip; vehicle_mu = traction / (2 x {spinner} load)'
                else:
                    mu = F / (loads['RL'] + loads['RR'])
                    note = 'no wheelspin: traction limited by engine torque, below peak grip'
                row.update(mode=f"held still, throttle {o.get('drive')}", v_mean=0, slip_speed=round(spins[spinner], 2),
                           vehicle_mu=round(mu, 4), groundmodel_mu=round(gm, 4), ratio=round(mu / gm, 4), note=note)
            out.append(row)
    return out


if __name__ == '__main__':
    data = rows()
    with open(OUT, 'w', newline='', encoding='utf-8') as f:
        writer = csv.DictWriter(f, fieldnames=FIELDS)
        writer.writeheader()
        writer.writerows(data)
    print(f'{len(data)} runs -> {os.path.normpath(OUT)}')
