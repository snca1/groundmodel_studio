# Hard-ground grip measurements

How a real tire's grip on solid ground (no soft layer, `defaultDepth` 0) follows the groundmodel in BeamNG.drive 0.40.4: across slip speed (braking and wheelspin), with tire size and width, and with the load on the tire. Measured in game on 2026-11-22 with the stock Gavril D-Series pickup. Every run is listed in [hard-ground-runs.csv](hard-ground-runs.csv). Soft-ground (fluid) traction is in [fluid-traction-measurements.md](fluid-traction-measurements.md), and the probe-sled friction fits in [physics-measurements.md](physics-measurements.md).

## Summary

1. **A real tire follows the groundmodel's friction curve.** Locked-wheel grip at slip speeds from 0.3 to 12 m/s matched μ(slip) of the fitted Stribeck curve within about ±8%, using the typical tire contact (stribeckVelMult 1.2, stribeckExponent 1.5). The brake-ramp peak reached 0.95–0.99 × the static friction.
2. **Wheelspin is the same curve.** A spinning tire grips like a sliding one at the same slip speed: at 23–35 m/s of wheelspin the pickup's driven tire gave μ 0.66–0.70 against sliding 0.60 (× its tire factor). Slip speed is all that matters, braking or driving.
3. **Tire size and width made no measurable difference.** Five tires from 205/55R16 to 265/75R16 (0.63–0.80 m tall, 185–235 mm wide) gave the same grip within about ±3%, at every slip speed and while spinning.
4. **Load on the tire does matter (load sensitivity).** Lighter-loaded tires grip more. One formula fits 8 measurements on 7 tires and 3 vehicles within ±3.3%:

   ```
   tire factor = fullLoadCoef + (noLoadCoef − fullLoadCoef) · exp(−loadSensitivitySlope · 0.62 · wheel load in N)
   ```

   With typical base-game tires (noLoadCoef ≈ 1.38, fullLoadCoef 0.5, slope 0.00012): ×1.25 at 2.2 kN per tire (light UTV), ×1.08 at 5.5 kN (pickup), ×0.98 at 8 kN.
5. **An open differential halves wheelspin traction.** Only one driven tire spins; the axle's traction is twice that tire's grip, whatever the other tire could do.

The **Behavior graphs** now use this: the Friction tab draws the tire curve at a chosen tire load, and the Wheel at speed tab multiplies ground grip by the tire factor for the load on the hard ground.

## Method

- **Level and strip:** `glamis_2_snca`, strip 1 at (−1335, −4932), heading +x. `GLAMIS_WASH_SAND`, `DIRT_GRASS` and `GLAMIS_SAND` were overridden live and restored afterwards.
- **Groundmodel:** depth 0, static 1.0, sliding 0.6, Stribeck velocity 3, hydrodynamic 0, strength 1. That gives a clear drop from static to sliding.
- **Vehicle:** stock `pickup`, 2262 kg as measured by the tow (rear-wheel drive in its default mode, open rear differential, automatic gearbox in neutral for towing). The tow force was spread over every node (`pushCount` 100000), so it adds no pitch or yaw.
- **Tires:** the pickup's 16x7 rims take five base-game "alt_standard" tires, swapped by respawning with a changed parts tree:

  | Tire | Radius | Width | noLoadCoef | fullLoadCoef | loadSensitivitySlope |
  |---|---:|---:|---:|---:|---:|
  | 205/55R16 | 0.315 m | 0.185 m | 1.38 | 0.5 | 0.00017 |
  | 215/65R16 | 0.330 m | 0.195 m | 1.40 | 0.5 | 0.00016 |
  | 225/75R16 (stock) | 0.370 m | 0.205 m | 1.36 | 0.5 | 0.00012 |
  | 245/75R16 | 0.387 m | 0.215 m | 1.36 | 0.5 | 0.00011 |
  | 265/75R16 | 0.400 m | 0.235 m | 1.36 | 0.5 | 0.00012 |

  All 30 psi, 16 rays. Each tire part sets its own load sensitivity, so size and load sensitivity change together; the formula above accounts for that.

- **Three ways to put a tire on its friction curve:**
  - **Locked wheels, towed at a held speed.** A locked tire slides at the tow speed, so the slip speed equals the speed. Vehicle μ = (locked pull − free-rolling pull at the same speed) / weight. This traces everything past the peak.
  - **Brake ramp.** Each wheel's brake torque rises as ramp μ × its current load × its radius, written to the wheel every physics step. All four tires reach their peak together; the highest 0.25 s mean pull is the peak.
  - **Held still at a throttle setting.** The driven tires spin; the tow force holding the truck is the traction.
- **Tools:** [tools/physics_probe](../tools/physics_probe/README.md). `gmsVehTow.lua` gained `brakeRamp`; `gmsHarness.lua` gained steps that run GE Lua (a tire swap) and wait. `hardcurve.py` summarises a set and `hardruns.py` exports the CSV.

Things that did not work:
- **A closed-loop slip controller** on the brakes oscillated between free rolling and locked. The tire's torsional compliance sits between the brake (at the hub) and the grip (at the tread). The locked-tow and brake-ramp methods avoid it.
- `wd.wheelSpeed` is not refreshed every physics step; per-step control has to read `wd.coreData.angularVelocity`.
- Scaling node masses with `obj:setNodeMass` held for one run and then reverted, so only one heavier-load run (×1.46 mass) is valid.

## 1. Grip across slip speed (stock 225/75R16)

| Slip speed | Vehicle μ | Groundmodel μ (typical tire) | Ratio |
|---:|---:|---:|---:|
| 0.30 m/s | 1.018 | 0.994 | 1.02 |
| 0.60 m/s | 1.012 | 0.982 | 1.03 |
| 1.00 m/s | 0.990 | 0.959 | 1.03 |
| 1.53 m/s | 0.823 | 0.920 | 0.89 |
| 1.99 m/s | 0.820 | 0.884 | 0.93 |
| 2.21 m/s | 0.883 | 0.866 | 1.02 |
| 4.00 m/s | 0.763 | 0.733 | 1.04 |
| 6.01 m/s | 0.645 | 0.646 | 1.00 |
| 7.99 m/s | 0.649 | 0.612 | 1.06 |
| 12.00 m/s | 0.649 | 0.600 | 1.08 |

Brake-ramp peak: 0.963 at 2 m/s and 0.970 at 5 m/s (static 1.0). Free-rolling resistance: 0.017–0.038 × weight.

Around the Stribeck drop (1.5–2.2 m/s) the locked runs are noisier (sd up to 0.14 μ). The truck pitched and the speed wandered there, which shows in the 0.89 and 0.93 ratios. Away from it the ratio is 1.00–1.08: the curve's shape is right, and the tire factor (×1.03–1.08 at this load) lifts it slightly.

## 2. Wheelspin

Held still, full throttle, stock tire. The open rear differential let one tire spin while the other stayed put.

| Throttle | Spinning tire | Traction / weight | Spinning tire μ | Groundmodel μ at that slip |
|---:|---:|---:|---:|---:|
| 0.3 | none | 0.459 | (below peak: engine-limited) | – |
| 0.6 | 23.1 m/s | 0.306 | 0.669 | 0.601 |
| 1.0 | 35.5 m/s | 0.311 | 0.638 | 0.600 |

Spinning tire μ = traction / (2 × its load): an open differential gives both tires the same torque, so the stuck tire pushes only as hard as the spinning one. With the tire factor (×1.07–1.11 at the spinning tire's 4.8–4.9 kN) the groundmodel predicts 0.64–0.67.

## 3. Tire size and width

| Tire | Locked, 0.6 m/s | Locked, 3 m/s | Locked, 8 m/s | Brake-ramp peak | Spinning (30–34 m/s) |
|---|---:|---:|---:|---:|---:|
| 205/55R16 | 0.998 | 0.836 | 0.627 | 0.949 | 0.661 |
| 215/65R16 | 1.031 | 0.841 | 0.645 | 0.993 | 0.690 |
| 225/75R16 | 0.989 | 0.882 | 0.636 | 0.960 | 0.676 |
| 245/75R16 | 0.990 | 0.785 | 0.659 | 0.988 | 0.673 |
| 265/75R16 | 0.968 | 0.828 | 0.647 | 0.954 | 0.695 |

No trend with diameter or width beyond about ±3% (the 3 m/s column sits on the Stribeck drop and is noisier). In BeamNG a tire's grip comes from its contact nodes' friction, and the total scales with load, not with contact-patch size. So wider or taller tires don't grip more on hard ground the way real ones do through lower contact pressure.

## 4. Load sensitivity

Tire factor = measured μ / groundmodel μ, at high slip (locked at 8 m/s for the pickup; locked at 1.5 m/s on hard ground with μ 0.6 for the UTV and racetruck from the [design guide](groundmodel-design-guide.md) runs).

| Vehicle and tire | Load per tire | Measured factor | Formula (scale 0.62) |
|---|---:|---:|---:|
| UTV (noLoad 1.40, full 0.4, slope 1e-4) | 2207 N | 1.280 | 1.272 |
| Racetruck (1.41, 0.4, 9e-5) | 7022 N | 1.097 | 1.083 |
| Pickup 205/55R16 (1.38, 0.5, 1.7e-4) | 5533 N | 1.024 | 0.991 |
| Pickup 215/65R16 (1.40, 0.5, 1.6e-4) | 5535 N | 1.054 | 1.019 |
| Pickup 225/75R16 (1.36, 0.5, 1.2e-4) | 5547 N | 1.039 | 1.069 |
| Pickup 245/75R16 (1.36, 0.5, 1.1e-4) | 5552 N | 1.077 | 1.089 |
| Pickup 265/75R16 (1.36, 0.5, 1.2e-4) | 5555 N | 1.057 | 1.069 |
| Pickup 225/75R16, mass × 1.46 | 8100 N | 0.949 | 0.971 |

Fitting the scale per point gives 0.55–0.70 (median 0.62). A single scale of 0.62 is within ±3.3% everywhere. The 0.62 probably reflects how the engine splits a wheel's load over its contact nodes. Load per tire is total weight / 4 here; under braking, load moves to the front, which this simple form ignores.

Practical consequences:
- **Light vehicles grip more** than the groundmodel number: a 900 kg UTV gets about ×1.25–1.28, a 2.3 t pickup ×1.02–1.08, and a 2.9 t racetruck ×1.10 (its tires have a gentler slope).
- **Buoyancy raises the factor** by lightening the load on the hard ground. That is part of why real vehicles lost only about half the grip the old fluid model predicted ([physics-measurements.md](physics-measurements.md)).
- **Tire choice matters through these three jbeam values**, not through size: a steeper `loadSensitivitySlope` loses grip faster with load.

## Open questions

- The 0.62 scale is empirical. Testing a tire with only `loadSensitivitySlope` changed, or reading the engine's per-node formula, would pin it down.
- Lateral (cornering) grip is now measured in [cornering-climbing-measurements.md](cornering-climbing-measurements.md): sliding sideways follows the same curve, and cornering follows it at the tread's sideways slip speed. Camber and tire pressure on hard ground were not measured.
- Only one valid heavier-load point: node masses revert after a run, so a ballast part would be a better way to add load.
