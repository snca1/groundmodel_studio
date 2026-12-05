# Cornering and climbing measurements

How groundmodel parameters change a real vehicle's cornering grip and its climbing, in BeamNG.drive 0.40.4. Measured in game on 2026-11-23 with the stock Gavril D-Series pickup and the stock UTV, about 150 runs. Every run is listed in [cornering-climbing-runs.csv](cornering-climbing-runs.csv). Straight-line grip on hard ground is in [hard-ground-grip-measurements.md](hard-ground-grip-measurements.md), and soft-ground traction in [fluid-traction-measurements.md](fluid-traction-measurements.md).

## Summary

1. **Sliding sideways is the same friction curve as braking.** The pickup pushed straight sideways at 0.3–8 m/s gripped 0.95 → 0.65, the same as locked-wheel braking at the same slip speed (1.02 → 0.65).
2. **Cornering grip builds with slip angle, then follows the friction at the tread's sideways slip speed.** The rise is set by the tire, not the ground: the pickup builds 0.136 × load per degree and the soft UTV tire 0.22, on every groundmodel. Grip then levels off at the friction available where the tread slides sideways at about 0.9 × speed × sin(slip angle). One model fits both vehicles within about 6% rms:

   ```
   side grip = M · tanh(C · slip angle / M)
   M = μ(0.9 · speed · sin(slip angle)) × tire factor (with load transfer to the outside tires)
   C = cornering stiffness per unit load: 7.8 /rad (pickup), 12.8 /rad (UTV)
   ```

3. **So Stribeck velocity and the static-to-sliding drop decide cornering grip at speed.** With static 1.0 and sliding 0.6, the pickup's peak at 10 m/s was 0.76 g with Stribeck velocity 1, 0.83 with 3 and 0.90 with 8. At 8° of slip angle it held 0.79 g at 5 m/s, 0.72 at 10 m/s and 0.66 at 20 m/s. A flat curve (static = sliding = 0.6) cornered at exactly 0.6 × the tire factor at every slip angle past the peak.
4. **Load transfer costs cornering grip through tire load sensitivity.** 0.73–0.81 of the load per g moves to the outside tires on both vehicles. Heavier-loaded tires grip less, so the tire factor falls from 1.07 to about 1.01 at the pickup's peak.
5. **A fluid layer adds almost no side force.** With ground friction 0, research sand (depth 0.08, K 7000) gave the pickup 0.001–0.026 g at 2–20° and 0.06 g sliding fully sideways. Sinkage alone (depth 0.08 with K 0 and density 0) and buoyancy changed nothing. But with any K (3500–28000) the pickup cornered about 15% below the same friction on hard ground, and its locked-wheel grip in sand was 17% lower too. The UTV lost little or nothing.
6. **On a slope everything scales with the normal load.** On 10°, 16° and 31° slopes the wheel load was the weight × cos(slope) (within 1.5%; 2–3% less in sand from buoyancy). Locked grip, brake-ramp peak, rolling resistance and wheelspin traction per unit of that load matched flat ground within about 3%, on hard ground and in sand. Gravity's pull along the slope was the full m·g·sin(slope) (0.995–1.004 measured). The fluid layer stays the same depth on a slope (contact depth 0.080 everywhere).
7. **So the steepest slope is atan(push per load − rolling resistance per load):**
   - parked on the brakes: atan(static μ × tire factor);
   - climbing with every wheel at its best slip: atan(peak μ × tire factor − rolling);
   - climbing on spinning wheels (open differentials): atan(μ at the spin speed × tire factor − rolling).
   The pickup on hard ground (static 1.0, sliding 0.6) held 1.0–1.03 × its normal load at the peak but only 0.63–0.65 spinning. Spinning, it could climb about 32°; with grip control, about 45°.

The **Behavior graphs** have a new **Corners & slopes** tab built from these results: side grip by slip angle, the most side grip across speeds with the tightest turn, and the steepest slopes.

## Method

- **Level:** `glamis_2_snca`. Cornering ran on strip 1 at (−1340, −4932), heading +x, on flat wash ground about 60 m wide. Slopes were found by scanning the terrain for patches that stay within 0.2 m of a plane over 24 m:

  | Slope | Centre | Uphill direction | Angle |
  |---|---|---|---:|
  | flat | (−1300, −4932) | +x | 0° |
  | s10 | (1080, −3902) | (1.00, −0.03) | 9.9° |
  | s16 | (1140, −4122) | (0.69, 0.73) | 15.8° |
  | s31 | (−160, −4132) | (−0.79, −0.61) | 31.4° |

- **Groundmodels:** every groundmodel the terrain uses (`GLAMIS_SAND_RESEARCH`, `DIRT_ROCKY`, `ASPHALT`, `DIRT_GRASS`, `GLAMIS_WASH_SAND`, `GRAVEL`) was overridden live with `be:setGroundModel` and restored afterwards. Base hard ground: static 1.0, sliding 0.6, Stribeck velocity 3, hydrodynamic 0, depth 0. Research sand: the `GLAMIS_SAND_RESEARCH` values (static 0.55, sliding 0.62, Stribeck 5, hydrodynamic 0.01, depth 0.08, density 4000, K 7000, n 0.15, anisotropy 0.6).
- **Vehicles:** stock `pickup` (2178 kg by node mass, 225/75R16, part-time 4WD with open differentials and a low range) and stock `utv` (900 kg, 8 psi buggy tires).
- **Held slip angle (cornering):** `gmsVehTow.lua` holds the forward speed and, with a second controller, a sideways speed (`vTarget2`), both as forces spread over every node by mass. A heading hold (`yawHold`) applies a yaw couple (equal and opposite sideways forces on the front and rear third of the nodes) with a PID controller, so the vehicle keeps facing the tow direction and the slip angle is atan(sideways speed / speed). The couple adds no net force, so the sideways pull is the tires' total side force. Wheels free, in neutral, steering straight. Side grip = sideways pull / total wheel load. Heading error stayed under 0.05°.
- **Sideways slide:** the same, with forward speed 0.
- **Slopes:** the vehicle is placed tilted to the terrain (harness `fwd`), then towed along the slope (`dir` with a vertical part) at 1 m/s uphill and downhill, with the heading held. Pull up minus pull down is twice gravity's share; their mean is the resistance (rolling) or the grip (locked). The brake ramp (uphill) gives the peak. 4WD full throttle (front hubs and transfer case connected, low range) held still facing uphill gives the wheelspin traction.

Things that went wrong:
- The heading hold first used a PD controller: under side load the heading drifted 2.9°, which turned a 5° slip angle into 2.1°. A PID controller fixed it.
- The sideways controller was limited to 0.61 × weight at first, which capped the results at 15°. Raised to 15 × the mass.
- A string `collisiontype` in an override stalls the harness queue (`setGM` errors out). The harness now skips a test that errors.
- The UTV tipped over when slid fully sideways at μ 1, and the 2 m/s sideways slide on the pickup never reached its speed (the controller's integral only runs within 1.5 m/s of the target). Those runs are marked and not used.
- The first 4WD run on flat ground in high range was engine-limited (no wheelspin). The others ran in low range.

## 1. Sideways slide vs braking (pickup, hard ground)

| Slip speed | Sideways slide | Locked wheels (braking) |
|---:|---:|---:|
| 0.3 m/s | 0.955 | 1.018 |
| 1 m/s | 0.950 | 0.990 (1.050 in the slope set) |
| 4 m/s | 0.777 | 0.763 |
| 8 m/s | 0.651 | 0.649 |

Side values are per wheel load. Pushed sideways, the load moves to the leading tires (tire factor about 0.98 against 1.07), which explains the slightly lower values at low slip.

## 2. Cornering on hard ground (pickup)

Side grip per wheel load at a held slip angle:

| Slip angle | 5 m/s | 10 m/s | 20 m/s |
|---:|---:|---:|---:|
| 1° | – | 0.142 | 0.149 |
| 2° | 0.329 | 0.272 | 0.272 |
| 4° | 0.581 | 0.481 | 0.455 |
| 8° | 0.794 | 0.722 | 0.658 |
| 14° | 0.820 | 0.834 | – |
| 20° | 0.813 | 0.797 | – |
| 30° | – | 0.737 | – |

- Up to about 4° the grip grows in proportion to the slip angle: about 0.136 × load per degree at 10 and 20 m/s, a little stiffer at 5 m/s.
- Past the peak it follows the friction curve at 0.9 × speed × sin(slip angle): at 30° and 10 m/s the tread slides at 4.5 m/s, where the groundmodel gives 0.71 × tire factor 1.03.
- At higher speed the same slip angle slides the tread faster, so the grip drops earlier (8°: 0.79, 0.72, 0.66).

## 3. What each friction parameter does to cornering (pickup, 10 m/s)

| Groundmodel | 2° | 4° | 8° | 14° | 20° |
|---|---:|---:|---:|---:|---:|
| static 1.0, sliding 0.6, Stribeck 3 | 0.272 | 0.481 | 0.722 | 0.834 | 0.797 |
| same, Stribeck 1 | 0.270 | 0.469 | 0.691 | 0.761 | 0.727 |
| same, Stribeck 8 | 0.272 | 0.486 | 0.739 | 0.881 | 0.900 |
| static 0.6, sliding 0.6 | 0.258 | 0.430 | 0.577 | 0.618 | 0.623 |
| static 0.6, sliding 0.8 (rising) | 0.259 | 0.435 | 0.595 | 0.668 | 0.706 |
| static 0.6, sliding 0.36 | 0.257 | 0.425 | 0.557 | 0.556 | 0.516 |
| sand friction (0.55 / 0.62, Stribeck 5, h 0.01), no fluid | – | 0.419 | 0.553 | 0.597 | 0.616 |

- The first few degrees hardly depend on the groundmodel: the tire's cornering stiffness sets them.
- **Static friction** sets how high the curve can go while the tread barely slides; **sliding friction** sets where it ends up at large slip angles.
- **Stribeck velocity** sets how fast it falls between the two. A low value drops cornering grip to the sliding level at small slip angles; a high one keeps the static level.
- **Sliding above static** (loose surfaces) keeps grip rising with slip angle: no sharp breakaway, a progressive slide.

## 4. Soft ground and cornering (pickup, 10 m/s)

| Research sand variant | 4° | 8° | 14° | 20° |
|---|---:|---:|---:|---:|
| Sand friction, no fluid (depth 0) | 0.419 | 0.553 | 0.597 | 0.616 |
| Depth 0.08, K 0, density 0 | 0.419 | 0.553 | 0.597 | 0.616 |
| Research sand, K 3500 | – | 0.489 | 0.517 | 0.536 |
| Research sand, K 7000 | 0.385 | 0.491 | 0.525 | 0.550 |
| Research sand, density 0 | 0.390 | 0.499 | 0.533 | – |
| Research sand, K 14000 | – | 0.495 | 0.541 | 0.577 |
| Research sand, K 28000 | – | 0.503 | 0.575 | 0.634 |
| Research sand, ground friction 0 (fluid only) | 0.005 | 0.010 | 0.019 | 0.026 |

(Side force per weight; the K rows drop to 0.92–0.99 × weight on the wheels as the fluid lifts the tires.)

- Sinking 8 cm on its own and buoyancy change nothing.
- With any fluid drag the ground part falls about 15%. More K then adds its own side force: about +0.0025 × weight per 1000 K at 14°. The fluid's side force on a rolling tire fits 0.5 × sin(slip angle) × K·(sideways speed)ⁿ × the submerged tread area, within 5% on three points (14°, 20°, sliding sideways).
- The same loss shows when sliding straight: locked at 12 m/s in research sand the pickup pulled 0.772 × weight, of which 0.093 is the fluid (the friction-0 run); the same friction on hard ground gave 0.815. Ground part 0.68 against 0.815: −17%.
- The plate drag rule predicts 2.4–25 × the measured fluid side force, so tires moving sideways feel much less fluid than the rule says.

## 5. The UTV (10 m/s)

| Groundmodel | 2° | 4° | 8° | 14° | 20° |
|---|---:|---:|---:|---:|---:|
| static 1.0, sliding 0.6, Stribeck 3 | 0.463 | 0.732 | 0.963 | 1.013 | 0.992 |
| static 0.6, sliding 0.6 | 0.410 | 0.584 | 0.738 | 0.767 | 0.801 |
| research sand | – | 0.545 | 0.695 | 0.776 | 0.831 |

- The UTV's soft tires build side grip about 1.7 × faster per degree than the pickup's (0.22 × load per degree).
- The flat curve levels off at 0.6 × its tire factor of about 1.25 (the 0.77–0.80 plateau): light vehicles corner harder for the same groundmodel, as they brake harder.
- In research sand the UTV kept its ground grip and gained about 0.04–0.07 from the fluid's side force, which the model predicts. Its grip still rose with slip angle, from the rising sand curve.

## 6. Model check

`tools/physics_probe/modelcheck.py` runs the Studio's own `behavior.sideGrip` (static tire load, load transfer 0.75 per g) against the runs:

| Case | Measured | Model |
|---|---:|---:|
| Pickup hard, 10 m/s, 2° / 8° / 14° / 30° | 0.272 / 0.722 / 0.834 / 0.737 | 0.267 / 0.783 / 0.857 / 0.729 |
| Pickup hard, 5 m/s 14°; 20 m/s 8° | 0.820; 0.658 | 0.919; 0.738 |
| Pickup flat 0.6, 4° / 14° | 0.430 / 0.618 | 0.443 / 0.627 |
| Pickup research sand, 8° / 20° | 0.497 / 0.560 | 0.578 / 0.654 |
| UTV hard, 2° / 8° / 14° | 0.463 / 0.963 / 1.013 | 0.428 / 1.025 / 1.021 |
| UTV flat 0.6, 8° / 20° | 0.738 / 0.801 | 0.718 / 0.728 |
| UTV research sand, 8° / 20° | 0.695 / 0.831 | 0.705 / 0.789 |

Fitted over every run: 6.3% rms for the pickup on hard ground and 5.4% for the UTV. Where it misses:
- **The pickup topped out at 0.82 g at 5 m/s** and 0.90 g with Stribeck 8, where the friction allowed more. The inside tires were down to 1.5–2.6 kN; the vehicle itself, not the ground, set that limit.
- **The tread slides slower than 0.9 × speed × sin(slip angle) with a very low Stribeck velocity:** with Stribeck 1 the pickup held 0.76 g at 14°, against 0.65 from the model.
- **Pickup in sand:** 15–17% below the model (section 4). The UTV matched.

## 7. Slopes (pickup)

Per unit of normal load (weight × cos(slope)), towed at 1 m/s:

| Slope | Surface | Gravity share | Wheel load / normal load | Rolling | Locked | Brake-ramp peak | 4WD spinning (tire speed) |
|---:|---|---:|---:|---:|---:|---:|---:|
| 0° | hard | – | 1.000 | 0.016 | 1.050 | 1.028 | 0.639 (18.4 m/s) |
| 9.9° | hard | 0.997 | 0.984 | 0.021 | 1.047 | 0.999 | 0.631 (18.4 m/s) |
| 15.8° | hard | 1.004 | 0.987 | 0.018 | 1.029 | 0.998 | 0.625 (18.7 m/s) |
| 31.4° | hard | 1.001 | 0.985 | 0.020 | 1.062 | 1.032 | 0.654 (20.1 m/s) |
| 0° | sand | – | 0.981 | 0.038 | 0.582 | 0.552 | 0.689 (11.4 m/s) |
| 9.9° | sand | 0.995 | 0.965 | 0.043 | 0.572 | 0.541 | 0.690 (11.4 m/s) |
| 15.8° | sand | 1.003 | 0.970 | 0.040 | 0.573 | 0.550 | 0.702 (11.9 m/s) |
| 31.4° | sand | 0.995 | 0.966 | 0.031 | 0.590 | 0.572 | 0.734 (14.1 m/s) |

- Gravity share = (pull uphill − pull downhill) / 2 / (m·g·sin(slope)).
- Wheel load is the sum of the game's per-wheel `downForce`. It reads 1.5% under on slopes, and 2–3% under in sand, where buoyancy carries part of the tire.
- 4WD spinning = (m·g·sin(slope) − pull) / normal load, held still at full throttle in low range.
- With open differentials, one tire per axle spins. On hard ground that gives sliding friction × tire factor: 0.6 × 1.07 = 0.64. It held the pickup on the 31.4° slope (tan 0.61 + rolling 0.02 = 0.63) with nothing to spare.
- In sand, grip rises with wheelspin (sliding above static, plus hydrodynamic friction), so the spinning traction was higher than the locked grip at 1 m/s.
- Locked tows in research sand at 4, 8 and 12 m/s gave 0.66, 0.73 and 0.77: the same rising curve, which a spinning tire uses.

**Climbing model in the Studio** (`behavior.climb`, rolling resistance of the tire 0.02): pickup on hard ground parked 47°, best wheelspin 47°, spinning 32° (measured spinning 0.64, model 0.655). In research sand the model's spinning push is 1.0 × load against 0.70 measured. Two reasons: the wheel model's fluid push reads high in shallow layers (UTV at depth 0.1: 3651 N model against 2539 N measured), and the pickup's ground grip in sand is 15–17% low. Ground grip alone gives 0.81. The tab shows both and flags soft-ground climbing as an upper limit.

## Open questions

- Why a fluid layer costs the pickup 15–17% of its ground grip but the UTV little. Depth was only tested at 0.08.
- Cornering stiffness was measured on two tires. It probably depends on pressure and tire construction (jbeam), not on the groundmodel.
- The pickup's 0.82–0.9 g ceiling is likely its roll stiffness and inside-wheel unloading. A lower, wider car would show more of the ground's grip.
- Spinning-tire fluid push at shallow depth needs recalibrating across tires: the wheel model was fitted to a UTV floating at depth 0.3.
- Climbing was measured with a fixed-speed tow and a held-still stall, not a free climb from rest. Engine torque, gearing and weight moving to the rear axle on a slope are vehicle setup, and they come on top.
