# Fluid traction measurements

How the soft-ground fluid in BeamNG.drive 0.40.4 acts on surfaces and tires: whether a floating tire has grip, how a spinning tire pushes on the fluid, and the drag law behind it. Measured in game on 2026-11-22 with probe plates and a real vehicle. Every run is listed in [fluid-traction-runs.csv](fluid-traction-runs.csv). The earlier friction and fluid measurements are in [physics-measurements.md](physics-measurements.md).

## Summary

1. **A floating tire gets no ground grip.** At depth 0.3 the UTV's tires never reach the hard ground. Setting ground friction to 0.6 or 0 changed nothing, to within 1%.
2. **A spinning tire still pushes the vehicle through the fluid.** Held still at full throttle, the UTV made **4030 N (0.46 × weight)** of thrust from the fluid alone, against 5030 N from the hard ground with grip. It accelerated at about 0.26 g with or without ground friction.
3. **The fluid drags on a surface's full velocity, in any direction.** The drag stress K·|u|ⁿ is the same whether a surface moves along its normal, slides along its own plane, or moves at an angle. The force points against the motion. That is why a spinning tire, whose tread slides backward through the fluid, gets pushed forward.
4. **Drag anisotropy scales with the upward share of the motion:** × (1 − a · u_up / |u|). Horizontal motion in any direction is unaffected; straight up gets (1 − a); 45° up gets (1 − 0.71 a).
5. **Fluid density adds no drag**, sliding or otherwise. It only gives buoyancy.
6. **Tire pressure (4.6 to 29 psi) changed the fluid forces by 10% or less.** Its real effect is the tire's own rolling resistance, which applies on any surface.

The **Behavior graphs → Wheel at speed** tab now uses these rules (see [Model](#wheel-model) below).

## Method

- **Level and strip:** `glamis_2_snca`, strip 1 at (−1330, −4932), heading +x. `GLAMIS_WASH_SAND`, `DIRT_GRASS` and `GLAMIS_SAND` were overridden live with `be:setGroundModel` and restored afterwards. No files were changed.
- **Tools:** [tools/physics_probe](../tools/physics_probe/README.md). `gmsVehTow.lua` gained a drive mode (first gear, full throttle; free acceleration, or held at a speed so the tow force measures thrust), per-wheel logging (tread speed, contact depth, load, tire pressure) and `setPressure(psi)`. `gmsProbe.lua` gained a second speed controller (`dir2`, `vTarget2`) for diagonal motion. `gmsHarness.lua` gained `pre`, vehicle Lua that runs before the vehicle settles.
- **Vehicle:** `utv` (Aurata, turbo), 900 kg. Tires 0.405 m radius × 0.195 m, rim radius 0.205 m, 8 psi, 16 rays; static wheel loads about 1100 N front and 2600 N rear. Only the rear tires spin under throttle.
- **Base fluid:** stock `GLAMIS_SAND` values (density 25000, K 6700, n 0.25, anisotropy 0.5) at **depth 0.3**, where the UTV floats. Ground friction s = k = 0.6, Stribeck velocity 6, hydrodynamic friction 0. Runs with ground friction 0 show the fluid alone.
- **Probes:** `gms_fin1` (one vertical 1 × 0.3 m triangle plate on a node frame) and `gms_hplate` (one horizontal 1 × 1 m plate), 120 kg. Depth 1.5, density 0, K 1000, n 1, ground friction 0, so the frame sits on the hard ground with the plate fully submerged and no friction.
- **Contact depth:** the game's per-wheel `contactDepth` reads 0 on hard ground and equals `defaultDepth` when a tire rests on the hard ground under fluid. It is the tire bottom below the terrain surface.

Pitfalls found along the way:
- `controller.mainController.shiftToGearIndex(1)` leaves the UTV's CVT in park. Shift up with `shiftUpOnDown` / `shiftUpOnUp` until the gearbox mode is `drive`.
- With `defaultDepth` 1.5, a probe on strip 1 drops through the world about 9 m from the start (x ≈ −1321). The probe results use only the steady part before that.
- Holding the UTV at 5 m/s under full throttle made it slew sideways. Those runs (`fa_hold5*`, and `fb_stall_n1`) are not used.

## 1. Ground grip while floating

UTV, depth 0.3, density 25000. The tires sit 0.11–0.17 m below the surface, nowhere near the hard ground at 0.3 m.

| Test | Ground friction 0.6 | Ground friction 0 |
|---|---:|---:|
| Locked wheels, towed at 1.5 m/s | 4281 N | 4274 N |
| Held still, full throttle (thrust) | 4039 N | 4030 N |
| Free acceleration, 0–5 s | 0.26 g, 12.6 m/s at 5 s | 0.27 g, 13.0 m/s at 5 s |
| Neutral, towed at 5 m/s | 1927 N | 1929 N |

References at full throttle:

| Ground | Held still (thrust) | Free acceleration, 0–5 s |
|---|---:|---:|
| Hard ground, no fluid | 5027 N (0.57 × weight) | 0.45 g, 21.8 m/s at 5 s |
| Depth 0.1 (tires on the hard ground), friction 0.6 | – | 0.40 g, 19.5 m/s at 5 s |
| Depth 0.1, friction 0 (fluid only) | 2539 N | 0.18 g, 9.0 m/s at 5 s |

So ground friction acts only through the hard ground, as the graphs already assumed. But a vehicle that floats is not stuck: its spinning tires make most of the thrust they would on firm ground.

## 2. The drag law (probe plates)

K 1000, n 1 unless noted. Pull forces are steady means; plate area 0.3 m² (fin) or 1 m² (plate).

| Motion | Speed | Pull | K·A·|v|ⁿ |
|---|---:|---:|---:|
| Fin along its normal | 1 m/s | 301 N | 300 N |
| Fin in its own plane | 0.5 / 1 / 2 / 4 m/s | 151 / 301 / 602 / 1201 N | 150 / 300 / 600 / 1200 N |
| Fin in its own plane, n 0.5 | 1 / 4 m/s | 301 / 601 N | 300 / 600 N |
| Plate sliding in its own plane | 1 / 2 m/s | 1000 / 1948 N | 1000 / 2000 N |
| Fin at 45° to its normal (pull − friction baseline) | 1 m/s | 300 N | 300 N |
| Same, n 0.5 | 1 m/s | 298 N | 300 N |

At 45° with n 0.5, splitting the motion into normal and in-plane parts would give 356 N; the measured 298 N matches drag on the full velocity. Since the pull along the motion equals the full K·A·|v|ⁿ, the force points along the motion, not along the plate's normal.

**Anisotropy** (horizontal motion, K 1000, n 1, 1 m/s):

| Motion | a 0 | a 0.5 | a 1 |
|---|---:|---:|---:|
| Fin along its normal, front first | 301 N | 300 N | 300 N |
| Fin along its normal, back first | – | 300 N | 300 N |
| Fin at 45° / 135° (pull − baseline) | 300 N | – | 299 / 299 N |
| Fin in its own plane | 301 N | – | 301 N |
| Plate sliding in its own plane | 1000 N | – | 999 N |

Anisotropy follows world up, not the surface's facing: no horizontal motion is affected.

**Moving up at an angle** (plate held at 0.3 m/s forward and 0.3 m/s up with two speed controllers; vertical drag = vertical force − 1177 N weight):

| Settings | Forward drag | Vertical drag | Rule: K·|u|ⁿ·(u/|u|)·(1 − a·0.71) |
|---|---:|---:|---:|
| a 0 | 300 N | 300 N | 300 / 300 N |
| a 0.5 | 193 N | 194 N | 194 / 194 N |
| a 1 | 87 N | 87 N | 88 / 88 N |
| straight up, a 0 / a 1 | – | 300 / 0 N | 300 / 0 N |
| n 0.5, a 0 | 477 N | 477 N | 461 / 461 N |
| n 0.5, a 1 | 157 N | 132 N | 135 / 135 N |

Both force parts shrink together, so anisotropy scales the whole stress by the upward share of the motion.

**Density adds no drag:** a floating plate (density 1000) sliding at 1 m/s pulled 1000 N with K 1000, and −3 N with K 0 (density 3000, K 0: 2 N). On the UTV, locked at 1.5 m/s with ground friction 0, K 0 left only 65 N.

**The rule:** every submerged triangle surface moving at velocity u relative to the fluid feels

```
stress = K · |u|ⁿ · (1 − a · max(0, u_up / |u|))      against u, on its area
```

## 3. What changes the fluid push (UTV, ground friction 0, depth 0.3)

Held still at full throttle; driven-tire speed is the tread surface speed of the spinning rear tires.

| Change from base | Thrust | Driven-tire speed | Rear tire depth |
|---|---:|---:|---:|
| Base (a 0.5) | 4031 N | 19.1 m/s | 0.174 m |
| Anisotropy 0 | 4420 N | 17.4 m/s | 0.184 m |
| Anisotropy 1 | 3682 N | 20.9 m/s | 0.166 m |
| K × 2 (13400) | 7356 N | 11.6 m/s | 0.190 m |
| Density 1000 (tires down on the hard ground) | 4482 N | 15.9 m/s | 0.300 m |
| Depth 0.1 (tires on the hard ground) | 2539 N | 28.8 m/s | 0.100 m |

At rest the rear tires sit 0.13 m deep. Under thrust they sit 0.17 m deep, because the load shifts to the rear.

Drag on the same vehicle (ground friction 0, depth 0.3):

| Test | a 0 | a 0.5 | a 1 |
|---|---:|---:|---:|
| Locked, 1.5 m/s | 4983 N | 4274 N | 4973 N |
| Neutral, 5 m/s | 2260 N | 1929 N | 1676 N |

Locked drag does not depend on anisotropy (the tires slide horizontally). The a 0.5 locked run came from an earlier batch and reads about 15% lower than both others, which shows the run-to-run spread. In neutral, the wheels turned 4–8% slower than the ground speed.

With density 1000, the locked UTV sank to the hard ground (0.3 m) and could not be towed faster than 0.9 m/s even at the 12.4 kN force limit.

## 4. Tire pressure

Pressure set on all four tires with `setGroupPressure` before settling. The tires settled at 4.6, 8.4, 15.9 and 28.9 psi.

| UTV | 4.6 psi | 8.4 psi (stock) | 15.9 psi | 28.9 psi |
|---|---:|---:|---:|---:|
| Depth 0.3, fluid only: rear tire depth at rest | 0.135 m | 0.132 m | 0.139 m | 0.138 m |
| Front tire depth at rest | 0.107 m | 0.109 m | 0.110 m | 0.110 m |
| Thrust, held still at full throttle | 4005 N | 4012 N | 4024 N | 4037 N |
| Locked drag, 1.5 m/s | 4239 N | 4249 N | 4324 N | 4396 N |
| Neutral drag, 5 m/s | 2152 N | 1928 N | 1743 N | 1688 N |
| Depth 0.1, friction 0.6: neutral pull at 5 m/s | 2033 N | 1845 N | 1672 N | 1606 N |
| Hard ground: neutral pull at 5 m/s | 1059 N | 939 N | 789 N | 731 N |
| Sand above hard ground (difference) | 974 N | 906 N | 882 N | 875 N |

Sinkage, thrust and sliding drag move by less than 4%. The extra resistance in sand moves by about 10%. The large change is the tire's rolling resistance on any surface: 12% of weight at 4.6 psi, 8% at 29 psi. BeamNG's fluid pressure (density 25000 at 0.13 m is about 4.6 psi) does not squash a soft tire enough to matter.

## Wheel model

The Wheel at speed tab models one tire as a cylinder (tread) with flat sidewalls from the rim to the tread. The tire moves forward at speed v and its tread surface moves at v + wheelspin. Each submerged element feels the drag rule above on its full velocity through the fluid:
- **Rolling:** the front moves down into the fluid and the rear moves up out of it, so anisotropy gives lift. The tread drags against the motion.
- **Spinning:** the bottom of the tire moves backward through the fluid and gets pushed forward: thrust.
- **Sidewalls** count at 35% of their area. This one number was fitted to the stall runs. Counting all of their area over-predicts thrust by about 40%, and counting none under-predicts it by about 23%. The real tire's coarse triangles are only partly submerged.
- **Sinkage:** the tire sinks until buoyancy (density × g × submerged volume) plus lift carry its load, or reaches the hard ground.
- **Ground grip:** μ(wheelspin) × the load still on the hard ground. Zero when floating.
- **Total push:** ground grip + fluid force. The tab also searches wheelspin from 0 to 30 m/s for the best push.

**Checked against the UTV** (model sinkage, measured tire speeds):

| Run | Measured | Model |
|---|---:|---:|
| Thrust, base | 4031 N | 4007 N |
| Thrust, a 0 | 4420 N | 4371 N |
| Thrust, a 1 | 3682 N | 3717 N |
| Thrust, K × 2 | 7356 N | 7169 N |
| Thrust, base, the tab's own model (static loads) | 4031 N | 3793 N |
| Locked drag, a 0 / a 0.5 | 4983 / 4274 N | 4273 N |
| Neutral drag, a 0, wheels 4–8% slow | 2260 N | 2084 N |
| Neutral drag, a 1, wheels 4–8% slow | 1676 N | 1109 N |

Against the earlier neutral tow runs at depth 0.1 (racetruck and UTV, a 0 / 0.5 / 1, K × 2, density 1000; sand pull above the hard baseline, wheels assumed rolling without slip), the model mostly reads 0.45–0.85 × the measured value at 5–10 m/s (two noisy UTV runs at 10 m/s read 1.35× and 1.9×) and 1.1–1.5 × at 20 m/s. The earlier normal-only model read 0.5–1.1 × and 1.5–1.9 × there. Two reasons the new model reads low at moderate speed:
- **Real tires turn a little slower than they move.** Rolling resistance and drivetrain drag cause this, and with a small n even a little slip adds a lot of drag: with the measured 4–8% slow wheels the floating a 0 case comes within 8%.
- **At speed in shallow sand real tires plane** and submerge less tread than a rigid circle.

The earlier model was closer for rolling at moderate speed, but it cannot reproduce the plate tests and gives a spinning tire no thrust at all.

`tools/physics_probe/wheelfluid.py` and `wheelcheck.py` reproduce these comparisons.

## Open questions

- Rolling drag with no wheelspin is under-predicted by about 30% at 5–10 m/s. A small braking slip in the model, or a measured contact-patch shape, may close it.
- Why do sidewalls count at only about 35%? The earlier two-sided plate test (coincident front and back triangles drag about 0, [physics-measurements.md](physics-measurements.md)) suggests forces work from area-weighted node normals. At the tread edge, the tread and sidewall areas then add at right angles, so a node counts for less than both areas. Partly submerged triangles may add to it. Not tested directly.
- Lateral (cornering) forces in the fluid follow from the same rule but were not measured.
- Only one vehicle (UTV) was driven under power. The racetruck's wider, taller tires should push harder (more submerged tread), but that is a prediction.
