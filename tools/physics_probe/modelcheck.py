"""Check the Groundmodel Studio cornering and climbing model against the measured runs
(development only): python tools/physics_probe/modelcheck.py

Runs lua/ge/extensions/groundmodelStudio/behavior.lua under LuaJIT (lupa, as tools/test.py)
and prints model against measurement for the cases in docs/cornering-climbing-measurements.md.
"""
import os
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / '.test-deps'))
sys.path.insert(0, str(ROOT / 'tools'))
from test import runtime  # noqa: E402

os.chdir(ROOT)
lua = runtime()
lua.execute("package.path = 'lua/?.lua;' .. package.path")
b = lua.eval("require('ge/extensions/groundmodelStudio/behavior')")
T = lua.table_from


def gm(**kw):
    return b.params(T(kw))


HARD = gm(staticFrictionCoefficient=1.0, slidingFrictionCoefficient=0.6, stribeckVelocity=3, hydrodynamicFriction=0, defaultDepth=0)
FLAT = gm(staticFrictionCoefficient=0.6, slidingFrictionCoefficient=0.6, stribeckVelocity=3, hydrodynamicFriction=0, defaultDepth=0)
SAND = gm(staticFrictionCoefficient=0.55, slidingFrictionCoefficient=0.62, stribeckVelocity=5, hydrodynamicFriction=0.01,
          defaultDepth=0.08, fluidDensity=4000, flowConsistencyIndex=7000, flowBehaviorIndex=0.15, dragAnisotropy=0.6)
PICKUP = dict(load=2178 / 4, radius=0.37, width=0.205, rim=0.2, tire='road')
UTV = dict(load=900 / 4, radius=0.405, width=0.195, rim=0.205, tire='offroad')

# (label, groundmodel, vehicle, [(speed m/s, slip angle deg, measured side g per wheel load)])
CORNERS = [
    ('pickup hard', HARD, PICKUP, [(10, 2, .272), (10, 8, .722), (10, 14, .834), (10, 30, .737), (5, 14, .820), (20, 8, .658)]),
    ('pickup flat', FLAT, PICKUP, [(10, 4, .430), (10, 14, .618)]),
    ('pickup sand', SAND, PICKUP, [(10, 8, .497), (10, 20, .560)]),
    ('utv hard', HARD, UTV, [(10, 2, .463), (10, 8, .963), (10, 14, 1.013)]),
    ('utv flat', FLAT, UTV, [(10, 8, .738), (10, 20, .801)]),
    ('utv sand', SAND, UTV, [(10, 8, .695), (10, 20, .831)]),
]
# (label, groundmodel, vehicle, measured parked/locked share, measured wheelspin traction share)
CLIMBS = [('pickup hard', HARD, PICKUP, 1.05, 0.64), ('pickup sand', SAND, PICKUP, 0.58, 0.70)]


def main():
    for label, p, o, pts in CORNERS:
        for v, a, meas in pts:
            r = b.sideGrip(p, T(dict(o, speed=v, angle=a)))
            print(f'{label:12s} {v:2d} m/s {a:2d} deg: model {r.total:.3f} (fluid {r.fluid:.3f}, tire x{r.tireFactor:.3f})'
                  f'  measured {meas:.3f}  {r.total / meas - 1:+.1%}')
        c = b.corneringCurve(p, T(dict(o, speed=10)), 30, 30)
        print(f'   peak at 10 m/s: {c.best.total:.3f} g at {c.best.angle:.0f} deg, tightest turn {b.turnRadius(10, c.best.total):.1f} m')
    for label, p, o, parked, spin in CLIMBS:
        cl = b.climb(p, T(o))
        print(f'{label}: parked {cl.parked:.1f} deg ({cl.parkedShare:.3f}, locked measured {parked}), best {cl.best:.1f} deg '
              f'({cl.bestShare:.3f} at {cl.bestSpin:.1f} m/s spin), spinning {cl.spinning:.1f} deg ({cl.spinningShare:.3f}, '
              f'measured {spin}; ground grip alone {cl.spinningGroundShare:.3f}), rolling {cl.rolling:.3f}')


if __name__ == '__main__':
    main()
