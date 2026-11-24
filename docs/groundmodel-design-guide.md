# Groundmodel design guide

How BeamNG.drive 0.40.4 groundmodels actually behave, measured in game, and how to use that to build realistic groundmodels without re-testing. The raw measurements and method are in [physics-measurements.md](physics-measurements.md). The per-run data is in [physics-measurements-runs.csv](physics-measurements-runs.csv) (probe sleds) and [vehicle-measurements-runs.csv](vehicle-measurements-runs.csv) (real vehicles).

Reference vehicles, measured on 2026-11-22:

| Vehicle | Config | Mass | Tire (radius × width, pressure) | Tire node settings |
|---|---|---:|---|---|
| Racetruck ("dunekicker") | `racetruck` tt1_unlimited | 2863 kg | 0.508 × 0.295 m, 20 psi | stribeckExponent 1.5, noLoadCoef 1.41, fullLoadCoef 0.4, loadSensitivitySlope 9e-5, triangle dragCoef 15 |
| Aurata | `utv` turbo | 900 kg | 0.405 × 0.195 m, 8 psi | stribeckExponent 1.5, noLoadCoef 1.40, fullLoadCoef 0.4, loadSensitivitySlope 1e-4, triangle dragCoef 11 |

## 1. Cheat sheet: what each parameter really does

| Parameter | Measured effect | Use it for |
|---|---|---|
| `staticFrictionCoefficient` (s) | μ at zero slip. Real tires get a **tire factor** from load sensitivity: the racetruck 1.10×, the pickup 1.02–1.08×, the light UTV 1.28× (formula in [hard-ground-grip-measurements.md](hard-ground-grip-measurements.md)). Tire size and width make no difference. | Grip when rolling and at small slip |
| `slidingFrictionCoefficient` (k) | μ once slip is well past the Stribeck speed, for locked **and** spinning tires alike (slip speed is all that counts). k > s makes grip **rise** with wheelspin, like loose sand and dirt. | Grip while sliding or spinning |
| `stribeckVelocity` (vs) | The static→sliding change happens around **1.05 × vs × tire stribeckVelMult** of slip speed (m/s). The tire's stribeckExponent (+0.17) sets how sharp it is. **In corners** the tread slides sideways at about 0.9 × speed × sin(slip angle), so vs also sets how much cornering grip is left at speed: with s 1.0 and k 0.6 the pickup peaked at 0.76 g with vs 1, 0.83 with 3 and 0.90 with 8 ([cornering-climbing-measurements.md](cornering-climbing-measurements.md)). | Where grip changes with slip |
| `hydrodynamicFriction` (h) | Adds **h × slip speed** to μ, at any slip. | Extra bite from wheelspin (paddle effect); locked wheels plough harder |
| `strength` | Multiplies all friction, including h. | Final calibration |
| `defaultDepth` (d) | Hard ground sits at **terrain − d**. Tires and bodies sink to it unless buoyancy + lift carry them. Ground grip comes only from the hard ground: **a floating tire has none**, but still moves by spinning against the fluid. **d = 0 turns every fluid parameter off.** | Sinkage at rest |
| `fluidDensity` (ρ) | **Buoyancy only** (ρ·g·depth on submerged surfaces, tires included). No speed drag. Buoyancy **takes load off the hard ground and costs grip** (table in section 2). | Making light vehicles ride higher or float |
| `flowConsistencyIndex` (K) | Drag stress K·|u|ⁿ on submerged surfaces, against their motion in any direction (also sliding along themselves). Sand resistance on vehicles rises roughly in proportion (×2 K → ×1.6–1.7 resistance). A spinning tire drags the fluid back and gets **pushed forward**: ×2 K → ×1.8 thrust. | Rolling resistance and wheelspin traction in the soft layer |
| `flowBehaviorIndex` (n) | Exponent on speed. 0.15 is almost flat from a crawl to 72 km/h; 0.25 rises slowly; 1 is linear. | How resistance changes with speed |
| `dragAnisotropy` (a) | Surfaces moving **up** get (1 − a × upward share of the motion) of the drag: straight up (1 − a), 45° up (1 − 0.71 a); horizontal motion is unchanged. On a rolling tire the rear is moving up, so a lowers resistance and lifts the wheel. It also trims wheelspin thrust slightly (a 0 → 1: −17%). | Planing at speed, easier climbing out |
| `shearStrength` | **No measurable effect** on drag, support or friction (probes and vehicles). | Nothing; leave it at 0 or as is |
| `roughnessCoefficient` | **No measurable effect** on towing resistance, 0–0.5, on hard ground or sand. | Untested beyond that; leave as is |
| `collisiontype`, `skidMarks` | Particles and marks only; no grip change. | Looks |

## 2. What real vehicles show

**Sinkage.** Tires settle to the hard ground at terrain − `defaultDepth` unless the fluid carries them.
- Measured at depth 0.1: racetruck 0.097 m, UTV 0.097 m.
- At depth 0.3 with ρ 25000, buoyancy holds them up: the truck sinks only 0.162 m and the UTV only 0.102 m.
- Without buoyancy, sinkage does **not** depend on vehicle weight.

**Buoyancy costs grip.** Measured with locked wheels sliding at 1.5 m/s, depth 0.1, groundmodel μ 0.6 (ground μ = locked pull minus fluid-only pull, divided by weight):

| fluidDensity | Racetruck ground μ | UTV ground μ |
|---:|---:|---:|
| hard ground, no fluid | 0.658 | 0.768 |
| 1000 | 0.601 | 0.745 |
| 8000 | 0.592 | ~0.68 |
| 25000 (stock GLAMIS_SAND density) | 0.549 | 0.488 |

Light vehicles lose the most. The cylinder wheel model in the graphs window predicts about twice this loss, because tire load sensitivity raises μ as the load drops.

**Fluid drag on tires.**
- The Wheel at speed model (full-velocity drag, sidewalls, wheelspin) predicts wheelspin thrust within about 6% and sliding drag within 15%. Rolling drag reads about 30% low at 5–10 m/s, because real tires turn a little slower than they move ([fluid-traction-measurements.md](fluid-traction-measurements.md#wheel-model)).
- At depth 0.06–0.08 it over-predicts by about 1.1–1.4× at 5–10 m/s and 1.6–1.8× at 20 m/s. Real tires start to plane at speed, and their flattened contact patch submerges less tread than a rigid circle.
- The triangle `dragCoef` of tires (11–15) does not reduce fluid drag or buoyancy the way it might suggest.

**Hard-ground baseline** (tire and drivetrain losses, in neutral; strip 1):

| Speed | 1 m/s | 3 m/s | 5 m/s | 10 m/s | 20 m/s |
|---|---:|---:|---:|---:|---:|
| Racetruck resistance / weight | 1.4% | 2.1% | 2.6% | 2.8% | 3.8% |
| UTV resistance / weight | 6.4% | 8.1% | 9.9% | 11.3% | 14.4% |

The UTV's soft 8 psi tires are lossy even on asphalt, so any sand resistance comes on top of that.

**Sand resistance calibration** (pull above the hard baseline, divided by weight):

| Settings | Vehicle | 1 m/s | 3 m/s | 5 m/s | 10 m/s | 20 m/s |
|---|---|---:|---:|---:|---:|---:|
| d 0.1, ρ 25000, K 6700, n 0.25, a 0.5 (stock GLAMIS_SAND fluid) | Racetruck | – | – | 6.0% | 6.5% | ~3.6%* |
| same | UTV (strip 2) | – | – | 11.8% | – | – |
| same, K 13400 | Racetruck / UTV | – | – | 10.3% / 18.8% | 11.2% / – | – |
| same, a 0 | Racetruck / UTV | – | – | 7.3% / 15.0% | 8.0% / – | – |
| same, a 1 | Racetruck / UTV | – | – | 4.9% / 8.8% | 4.9% / – | – |
| same, ρ 1000 | Racetruck / UTV | – | – | 4.8% / 11.0% | 5.2% / – | – |
| same, d 0.3 | Racetruck / UTV | – | – | 14.8% / 13.2% | 21.8% / – | – |
| d 0.06, ρ 1600, K 7000, n 0.25, a 0.3 | Racetruck | – | – | 2.4% | 2.5% | 2.5% |
| d 0.08, ρ 1600, K 7000, n 0.15, a 0.6 | UTV | 5.4% | 6.4% | 6.8% | 6.4% | 6.1% |
| **d 0.08, ρ 4000, K 7000, n 0.15, a 0.6 (GLAMIS_SAND_RESEARCH)** | Racetruck | 2.4% | 2.6% | 2.8% | 3.0% | 2.8% |
| same | UTV | 5.5% | 6.6% | 6.9% | 6.2% | 5.6% |
| d 0.08, ρ 4000, K 8500, n 0.15, a 0.8 | Racetruck | 2.5% | 2.8% | 3.0% | 3.1% | 3.0% |

\* Noisy: the 20 m/s run with the old pushing method had a standard deviation of about 0.9 kN.

Rules of thumb from this table:
- **K:** resistance scales roughly with K.
- **Depth:** going from 0.06 to 0.1 m more than doubles resistance, and 0.3 m multiplies it again.
- **Vehicle:** the light UTV on smaller, narrower tires gets about twice the truck's share at the same settings.

## 3. Recipe: building a groundmodel from real-world targets

1. **Grip.** Pick the real tire–surface μ you want, then divide by the tire factor: about 1.05–1.1 for heavy vehicles, about 1.25 for light ones. The factor is fullLoadCoef + (noLoadCoef − fullLoadCoef) · exp(−loadSensitivitySlope · 0.62 · load per tire in N) ([hard-ground-grip-measurements.md](hard-ground-grip-measurements.md)); tire size and width don't change it.
   - For loose sand or dirt, set k a little above s so grip rises with wheelspin. Sand: s ≈ 0.55, k ≈ 0.62.
   - Add `hydrodynamicFriction` of 0.005–0.015 for bite from wheelspin. Above about 0.02, a spinning or locked wheel becomes very sticky (+0.4 μ at 20 m/s slip).
2. **Stribeck velocity.** Choose where grip should change, in m/s of slip. Remember the tire multiplies it by about 1.05 × 1.2.
3. **Depth = how far vehicles sink at rest.** Every vehicle sinks to it unless the fluid carries it.
4. **Density.**
   - Keep it low (1000–4000) when vehicles should keep their grip.
   - Raise it only if light vehicles should ride higher or float, and accept the grip loss from the table in section 2.
   - Real sand is about 1600, but real sand supports tires by bearing strength, not buoyancy, so don't copy real densities for mud or snow either.
5. **K for rolling resistance.** Start from the calibration table at the nearest depth and scale K in proportion to the resistance you want.
   - Handbook targets: packed or solid sand adds about 0.04–0.08 × weight, loose sand 0.2–0.4 (Engineering ToolBox, car tires).
   - Wide, low-pressure off-road tires sit at the low end.
6. **n for speed behaviour.**
   - 0.1–0.2: resistance hits from a crawl and stays flat (soft sand, deep snow).
   - 0.25–0.5: it grows slowly with speed.
   - 0.75–1: it grows strongly (mud, water-like).
7. **Anisotropy.**
   - 0.5–0.8 lowers resistance about 15–35% compared with 0 (from the a 0 / 0.5 / 1 runs) and lifts tires at speed: a planing or floaty feel.
   - 0 makes climbing out of the layer as hard as pushing in.
8. **Check** the result in **Behavior graphs → Wheel at speed**, and cornering and climbing in **Corners & slopes**. Set the tire size and wheel size, and use the wheelspin slider: floating wheels move only by wheelspin. Remember that rolling drag reads about 30% low at 5–10 m/s and high at 20 m/s in shallow sand, and that grip loss from buoyancy is over-predicted. For final numbers, re-run the vehicle tow test (section 6).

## 4. GLAMIS_SAND_RESEARCH

Saved in `levels/glamis_2_snca/groundModels/groundModelsEditor.json`. Assign it to terrain materials with the Studio's **Assign to terrain materials**.

```json
"GLAMIS_SAND_RESEARCH": {
  "collisiontype": "SAND", "skidMarks": false, "strength": 1,
  "staticFrictionCoefficient": 0.55, "slidingFrictionCoefficient": 0.62,
  "stribeckVelocity": 5, "hydrodynamicFriction": 0.01,
  "defaultDepth": 0.08, "fluidDensity": 4000,
  "flowConsistencyIndex": 7000, "flowBehaviorIndex": 0.15, "dragAnisotropy": 0.6,
  "shearStrength": 0, "roughnessCoefficient": 0.5
}
```

**Real-world targets it was built for:**
- **Grip:** dry sand has a friction angle of about 31–38°, which gives μ ≈ 0.6–0.78. Traction rises with slip; it does not drop off.
- **Sinkage:** about 5–9 cm for aired-down tires.
- **Resistance:** total rolling resistance in the "solid sand" range of about 4–8% of weight. It hits from a crawl (bulldozing) and eases off at speed as tires start to plane.
- **Low speed and stopped:**
  - The vehicle settles into the sand.
  - Pulling away and crawling take real power.
  - Wheelspin adds bite.
- **High speed:**
  - Resistance stops growing and starts to fall.
  - The light buggy rides higher and gets floatier; the heavy truck stays planted.

**Measured with the real vehicles, against the stock GLAMIS_SAND:**

| | GLAMIS_SAND (stock) | GLAMIS_SAND_RESEARCH |
|---|---|---|
| Racetruck sinks at rest | 0.10 m | 0.09 m |
| UTV sinks at rest | 0.10 m | 0.08 m |
| Racetruck sand resistance at 1 / 5 / 10 / 20 m/s | – / 6.3% / 6.7% / ~3.6% | 2.4% / 2.8% / 3.0% / 2.8% |
| UTV sand resistance at 1 / 5 / 10 / 20 m/s | – / 12.6% (strip 2) / – / – | 5.5% / 6.9% / 6.2% / 5.6% |
| UTV ride height at 20 m/s vs 5 m/s | – | +0.6 cm (starts to plane) |
| Racetruck ground μ (locked) | 0.52 | 0.58 |
| UTV ground μ (locked) | 0.44 | 0.67 |

Total resistance with the vehicle's own tire losses:
- Racetruck: about 5.4% of weight at 5 m/s and 5.8% at 10 m/s.
- UTV: about 16.8% at 5 m/s, most of it from its own soft tires.

The biggest change from the stock sand is grip. The stock density of 25000 lets buoyancy take a large share of the UTV's load (its ground μ falls from about 0.75 to 0.44). The research model keeps grip at realistic sand levels.

## 5. What BeamNG cannot reproduce (by these measurements)

- **Digging in with wheelspin:** sinkage does not grow with slip. The floor stays at `defaultDepth`.
- **Load-dependent sinkage:** in real sand, heavier tires sink deeper and have more resistance per unit of weight. In BeamNG that only comes from buoyancy, which also removes grip, so the research model keeps sinkage the same for all vehicles.
- **Bearing strength:** `shearStrength` does nothing measurable.
- **Ripples and whoops:** `roughnessCoefficient` showed no effect on towing resistance. Model those with terrain shape instead.
- **Wheelspin traction** in fluid was measured on the UTV ([fluid-traction-measurements.md](fluid-traction-measurements.md)): floating at depth 0.3 it still pulls 0.46 × weight held still at full throttle, all from the fluid.
- **Tire pressure** (4.6–29 psi) changes fluid sinkage, thrust and drag by 10% or less; it mainly changes rolling resistance on every surface.
- **Cornering and slopes** were measured on the pickup and UTV ([cornering-climbing-measurements.md](cornering-climbing-measurements.md)). Side grip rises with slip angle at a rate set by the tire (0.136 × load per degree for the pickup, 0.22 for the UTV), whatever the groundmodel. It then follows the friction curve at the tread's sideways slip speed. A fluid layer adds almost no side force; with a fluid layer, the pickup cornered (and braked) about 15% below the same friction on hard ground, while the UTV did not. On slopes, grip, rolling resistance and wheelspin traction scale with the weight × cos(slope), so the steepest climb is atan(push per load − rolling resistance per load).
- **Not tested yet:** wheelspin traction on other vehicles' tires in fluid, and a free climb from rest (engine and gearing limits).

## 6. Re-testing quickly

The tools are in [tools/physics_probe](../tools/physics_probe/README.md):
- `gmsHarness.lua` queues tests and overrides groundmodels temporarily.
- `gmsVehTow.lua` tows a real vehicle in neutral, or with its wheels locked.
- `vehtow.py` and `vehcompare.py` summarise and compare runs.

Use strip 1 on `glamis_2_snca` at (−1330, −4932), heading +x, with `pushCount` set to all nodes. Strip 2 is too bumpy for the light UTV above about 8 m/s. The strips cross both `GLAMIS_WASH_SAND` and `GLAMIS_SAND`, so override both. A full candidate check (two vehicles, speeds 0–20 m/s, plus locked runs) takes about 6 minutes.
