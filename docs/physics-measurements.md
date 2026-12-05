# Groundmodel physics measurements

Measured in BeamNG.drive 0.40.4 on 2026-11-22, so the Behavior graphs can use real engine behaviour instead of guesses taken from the parameter descriptions. The node and triangle physics run in closed C++ code. Every number below therefore comes from in-game measurement. None of it is read from source.

- Raw runs: 276 test runs, summarised one row per run in [physics-measurements-runs.csv](physics-measurements-runs.csv). Per-sample JSON (about 20 MB) was left in the BeamNG user folder under `temp/gms_probe/`.
- Test tooling: [tools/physics_probe/](../tools/physics_probe/README.md) (probe vehicles, measurement extension, test runner, analysis scripts).

## Summary of findings

| Parameter | What the engine actually does (measured) | Old graph assumption | Verdict |
|---|---|---|---|
| `staticFrictionCoefficient` | Friction coefficient at zero slip. Breakaway pull measured at μ 0.97–1.01 for a value of 1. Plateau at 0.1 m/s is about 1% below the set value. | Same | Correct |
| `slidingFrictionCoefficient` | Friction level once slip is well past the Stribeck velocity | Same | Correct |
| `stribeckVelocity` | Speed scale of the static→sliding transition. Effective scale ≈ **1.05 × stribeckVelocity × node `stribeckVelMult`** | Speed scale = stribeckVelocity | Needs ×1.05 and the tire multiplier |
| Transition shape | `exp(-(v / v_eff)^δ)`, with **δ ≈ node `stribeckExponent` + 0.17**. Fits within ±0.01 μ. A rational `1/(1+x^δ)` shape fits 4× worse. | `exp(-(v/vs)^1.75)` | Shape right, exponent comes from the tire, not fixed |
| `hydrodynamicFriction` | Adds exactly **h × slip speed (m/s)** to μ, linear from 0 to at least 28 m/s | Same | Correct |
| `strength` | Multiplies **everything**, including the hydrodynamic term | Same | Correct |
| `defaultDepth` | Hard ground sits **at terrain height − depth**. Bare nodes sink straight to it and feel no fluid at all. **With 0, every fluid parameter has no effect.** | Depth of a fluid layer over the ground | Correct, plus the hard-ground offset |
| `flowConsistencyIndex` (K) | Drag stress on **triangles** = **K × |u|^n** Pa against the surface's full velocity u, in any direction: along its normal, sliding in its own plane or at an angle ([fluid-traction-measurements.md](fluid-traction-measurements.md)) | yield + K·v^n | Correct for the K term |
| `flowBehaviorIndex` (n) | The exponent on speed in K·v^n. Confirmed for n = 0.5, 1 and 2 | Same | Correct |
| `fluidDensity` | **Buoyancy only**: hydrostatic pressure ρ·g·depth on submerged triangles. A closed shell floats at displaced volume = mass / ρ. **No ½ρv² drag at all.** | ½·ρ·v² inertial drag | **Wrong**: replace with buoyancy |
| `dragAnisotropy` (a) | Drag is × (1 − a · upward share of the motion): straight up × (1 − a), 45° up × (1 − 0.71 a). Downward and horizontal motion (in any direction) are unchanged. No effect at rest. | Vague "lift or sink" | Now quantified |
| `shearStrength` | **No measurable effect** in any test: horizontal or vertical motion, static support, alone or with K | Constant yield stress floor | **Not supported** by measurements (see open questions) |

Fitted friction model, per contact node on flat ground (μ = friction force / normal force):

```text
μ(v) = strength × [ k + (s − k) · exp(−(v / v_eff)^δ_eff) + h · v ]

s      = staticFrictionCoefficient  × node frictionCoef        (tire nodes: about 1.0)
k      = slidingFrictionCoefficient × node slidingFrictionCoef (tire nodes: about 1.0)
h      = hydrodynamicFriction
v_eff  ≈ 1.05 × stribeckVelocity × node stribeckVelMult
δ_eff  ≈ node stribeckExponent + 0.17
```

Fitted fluid model, per m² of submerged triangle surface (in deep fluid, `defaultDepth` > 0):

```text
drag stress  = K · |u|^n · (1 − dragAnisotropy · max(0, u_up / |u|))
               against the surface's full velocity u through the fluid, in any
               direction (fluid-traction-measurements.md)
buoyancy     = fluidDensity · 9.81 · depth below the fluid top   (hydrostatic pressure)
shearStrength: no effect detected
```

## Method

### Test site

The tests ran on the level `glamis_2_snca` along three straight strips, each 120 m long, found by sampling terrain height:
- Strip 1 at (−1332…−1212, −4932): height range 6.6 cm, so the slope error is about 0.0005 μ.
- Strip 2 at (−972…−852, −5012).
- Strip 3 at (−892…−772, −5452).

The groundmodels under the strips (`GLAMIS_WASH_SAND`, `DIRT_GRASS`) were overridden live with `be:setGroundModel` for each run and restored to their saved values afterwards. No files were changed. Terrain bumps of a few centimetres add noise above about 10 m/s (sd up to 0.5 μ). Averages above 14 m/s are unreliable for that reason, so the fits use 0.1–14 m/s.

### Probe vehicles

Purpose-built rigid JBeam boxes with nodes of 10 kg and very stiff beams (3e6 N/m). Node friction settings default to `frictionCoef = slidingFrictionCoef = 1`, no load sensitivity, `stribeckExponent` 1.75 and `stribeckVelMult` 1 (the JBeam defaults).

| Probe | Shape | Used for |
|---|---|---|
| `gms_probe` | 8 nodes, 1 × 1 × 0.15 m, no triangles | Friction (default node Stribeck settings) |
| `gms_probe_s` | same, node `stribeckExponent` 1.0, `stribeckVelMult` 2.0 | Effect of the node Stribeck settings |
| `gms_probe_t` | same, node `stribeckExponent` 1.5, `stribeckVelMult` 1.2 | The most common base-game tire settings |
| `gms_probe_tri` | 8 nodes, 1 × 1 × 0.5 m, closed triangle shell | Floating and buoyancy |
| `gms_fin1` | node frame + one vertical 1 × 0.3 m triangle plate | Horizontal fluid drag |
| `gms_fin2` | same, plate with front **and** back triangles | Two-sided surfaces |
| `gms_hplate` | node frame + one horizontal 1 × 1 m plate | Vertical drag, anisotropy, buoyancy on a plate |

An early 0.5 m-tall probe tipped over when friction exceeded about 2. Pulling it by the bottom nodes instead caused hopping in the falling part of the Stribeck curve. Those runs (`tow_D_*`, `tow_D2_*`, `tow_E_*`) are excluded from all results. The flat 0.15 m probe pulled at every node fixed both problems.

### Measurements

A vehicle Lua extension runs at physics rate (2000 Hz):
- **Tow:** a PI speed controller holds the probe at a target speed. After it settles, the mean pulling force divided by the weight m·g is μ. Air drag is absent for node-only probes.
- **Ramp:** pulling force rises slowly from 0 at rest until the probe moves (static breakaway).
- **Coast:** push to speed, then release and record the deceleration.
- **Log:** no force. Records resting height (buoyancy).

## Friction results

Fitted model columns use c = 1.05 and δ = 1.92 (node exponent 1.75 + 0.17) unless noted. Old graph model = `strength·(k + (s−k)·exp(−(v/vs)^1.75) + h·v)`.

### Stribeck shape: static 1.5, sliding 0.5, Stribeck velocity 3 (`tow_A2`)

| Slip speed (m/s) | Measured μ | ± (sd) | Fitted model | Old graph model |
|---:|---:|---:|---:|---:|
| 0.10 | 1.482 | 0.076 | 1.499 | 1.497 |
| 0.50 | 1.471 | 0.028 | 1.471 | 1.458 |
| 1.00 | 1.410 | 0.048 | 1.395 | 1.364 |
| 1.50 | 1.280 | 0.028 | 1.286 | 1.243 |
| 2.00 | 1.177 | 0.028 | 1.158 | 1.111 |
| 2.50 | 1.000 | 0.021 | 1.026 | 0.983 |
| 3.00 | 0.897 | 0.020 | 0.902 | 0.868 |
| 4.00 | 0.725 | 0.095 | 0.706 | 0.691 |
| 5.00 | 0.609 | 0.098 | 0.588 | 0.587 |
| 6.00 | 0.536 | 0.118 | 0.532 | 0.535 |
| 8.00 | 0.506 | 0.103 | 0.503 | 0.504 |
| 10.00 | 0.504 | 0.107 | 0.500 | 0.500 |
| 14.00 | 0.522 | 0.370 | 0.500 | 0.500 |

### Stribeck velocity 5 (`tow_E2`)

| Slip speed (m/s) | Measured μ | ± (sd) | Fitted model | Old graph model |
|---:|---:|---:|---:|---:|
| 0.10 | 1.483 | 0.076 | 1.500 | 1.499 |
| 0.50 | 1.488 | 0.030 | 1.489 | 1.482 |
| 1.00 | 1.465 | 0.051 | 1.459 | 1.442 |
| 1.50 | 1.419 | 0.045 | 1.414 | 1.386 |
| 2.00 | 1.365 | 0.039 | 1.355 | 1.318 |
| 2.50 | 1.281 | 0.041 | 1.286 | 1.243 |
| 3.00 | 1.218 | 0.033 | 1.211 | 1.164 |
| 4.00 | 1.046 | 0.108 | 1.053 | 1.008 |
| 5.00 | 0.902 | 0.132 | 0.902 | 0.868 |
| 6.00 | 0.777 | 0.111 | 0.775 | 0.753 |
| 8.00 | 0.629 | 0.100 | 0.606 | 0.603 |
| 10.00 | 0.536 | 0.123 | 0.532 | 0.535 |
| 14.00 | 0.526 | 0.366 | 0.501 | 0.502 |

### Stribeck velocity 8 (`tow_B`, 0.5 m-tall probe, no tipping at these μ)

| Slip speed (m/s) | Measured μ | ± (sd) | Fitted model | Old graph model |
|---:|---:|---:|---:|---:|
| 0.10 | 1.486 | 0.086 | 1.500 | 1.500 |
| 0.25 | 1.489 | 0.092 | 1.499 | 1.498 |
| 0.50 | 1.504 | 0.093 | 1.496 | 1.492 |
| 1.00 | 1.483 | 0.109 | 1.483 | 1.474 |
| 1.50 | 1.467 | 0.107 | 1.464 | 1.448 |
| 2.00 | 1.438 | 0.104 | 1.438 | 1.415 |
| 3.00 | 1.379 | 0.099 | 1.371 | 1.335 |
| 4.00 | 1.286 | 0.140 | 1.286 | 1.243 |
| 6.00 | 1.107 | 0.122 | 1.092 | 1.046 |
| 8.00 | 0.896 | 0.129 | 0.902 | 0.868 |
| 10.00 | 0.745 | 0.126 | 0.747 | 0.728 |
| 14.01 | 0.569 | 0.177 | 0.569 | 0.570 |

### Per-dataset fit of exp(−(v / (c·vs·mult))^δ)

| Dataset | Node exponent | Node vel. mult | Fitted c | Fitted δ | rms (μ) |
|---|---:|---:|---:|---:|---:|
| A2 (vs 3) | 1.75 | 1.0 | 1.060 | 1.87 | 0.014 |
| E2 (vs 5) | 1.75 | 1.0 | 1.060 | 1.90 | 0.010 |
| B (vs 8) | 1.75 | 1.0 | 1.050 | 1.97 | 0.007 |
| S (vs 3) | 1.0 | 2.0 | 1.027 | 1.16 | 0.008 |
| T (vs 3) | 1.5 | 1.2 | 1.050 | 1.69 | 0.012 |

The old graph model's rms error over A2, E2 and B was 0.031 μ. The fitted model's was 0.011.

### Node settings matter: exponent 1.0, velocity multiplier 2.0 (`tow_S`, model δ = 1.17)

| Slip speed (m/s) | Measured μ | ± (sd) | Fitted model | Old graph model |
|---:|---:|---:|---:|---:|
| 0.10 | 1.492 | 0.062 | 1.492 | 1.497 |
| 0.50 | 1.446 | 0.068 | 1.450 | 1.457 |
| 1.00 | 1.390 | 0.048 | 1.390 | 1.364 |
| 1.50 | 1.326 | 0.034 | 1.330 | 1.243 |
| 2.00 | 1.269 | 0.033 | 1.270 | 1.111 |
| 2.50 | 1.208 | 0.032 | 1.212 | 0.983 |
| 3.00 | 1.145 | 0.034 | 1.157 | 0.868 |
| 4.00 | 1.028 | 0.044 | 1.056 | 0.691 |
| 5.00 | 0.953 | 0.095 | 0.966 | 0.587 |
| 6.00 | 0.891 | 0.095 | 0.889 | 0.535 |
| 8.00 | 0.777 | 0.116 | 0.766 | 0.504 |
| 10.00 | 0.701 | 0.142 | 0.680 | 0.500 |
| 14.01 | 0.716 | 1.609 | 0.578 | 0.500 |

### Typical tire node settings: exponent 1.5, velocity multiplier 1.2 (`tow_T`, model δ = 1.67)

| Slip speed (m/s) | Measured μ | ± (sd) | Fitted model | Old graph model |
|---:|---:|---:|---:|---:|
| 0.10 | 1.507 | 0.014 | 1.498 | 1.497 |
| 0.50 | 1.470 | 0.034 | 1.466 | 1.457 |
| 1.00 | 1.399 | 0.031 | 1.397 | 1.364 |
| 1.50 | 1.327 | 0.022 | 1.308 | 1.243 |
| 2.00 | 1.207 | 0.032 | 1.208 | 1.111 |
| 2.50 | 1.115 | 0.035 | 1.106 | 0.983 |
| 3.00 | 0.981 | 0.039 | 1.007 | 0.868 |
| 4.00 | 0.835 | 0.044 | 0.833 | 0.691 |
| 5.00 | 0.714 | 0.045 | 0.703 | 0.587 |

The base-game tires in `common.zip` (387 tire JBeams) most often use `stribeckExponent` 1.5 (240 uses) or 2 (138), and `stribeckVelMult` 1.2 (172). Real tires also have load sensitivity: `noLoadCoef` about 1.3, `fullLoadCoef` about 0.5 and `loadSensitivitySlope` about 0.00012. That scales grip with tire load and was **not** part of these tests.

### Hydrodynamic friction: static = sliding = 0.8, hydrodynamicFriction 0.02 (`tow_C`)

| Slip speed (m/s) | Measured μ | ± (sd) | Fitted model | Old graph model |
|---:|---:|---:|---:|---:|
| 0.10 | 0.797 | 0.000 | 0.802 | 0.802 |
| 0.25 | 0.800 | 0.000 | 0.805 | 0.805 |
| 0.50 | 0.813 | 0.008 | 0.810 | 0.810 |
| 1.00 | 0.821 | 0.015 | 0.820 | 0.820 |
| 1.50 | 0.831 | 0.019 | 0.830 | 0.830 |
| 2.00 | 0.842 | 0.022 | 0.840 | 0.840 |
| 3.00 | 0.861 | 0.031 | 0.860 | 0.860 |
| 4.00 | 0.885 | 0.104 | 0.880 | 0.880 |
| 6.00 | 0.924 | 0.113 | 0.920 | 0.920 |
| 8.00 | 0.961 | 0.152 | 0.960 | 0.960 |
| 10.00 | 1.002 | 0.199 | 1.000 | 1.000 |
| 14.01 | 1.068 | 0.355 | 1.080 | 1.080 |

μ rises about 0.020 per m/s from 0 to 28 m/s: exactly h·v.

### Strength 2: static 1, sliding 0.7, Stribeck 6, hydrodynamic 0.01 (`tow_D3`)

| Slip speed (m/s) | Measured μ | ± (sd) | Fitted model | Old graph model |
|---:|---:|---:|---:|---:|
| 0.10 | 1.975 | 0.117 | 2.002 | 2.002 |
| 0.50 | 2.006 | 0.052 | 2.005 | 2.002 |
| 1.00 | 2.011 | 0.084 | 2.003 | 1.994 |
| 1.50 | 1.992 | 0.082 | 1.993 | 1.979 |
| 2.00 | 1.987 | 0.081 | 1.977 | 1.958 |
| 2.50 | 1.963 | 0.091 | 1.956 | 1.933 |
| 3.00 | 1.932 | 0.078 | 1.932 | 1.906 |
| 4.00 | 1.900 | 0.214 | 1.875 | 1.847 |
| 5.00 | 1.813 | 0.248 | 1.816 | 1.790 |
| 6.00 | 1.766 | 0.271 | 1.761 | 1.741 |
| 8.00 | 1.696 | 0.243 | 1.683 | 1.675 |
| 10.00 | 1.679 | 0.371 | 1.653 | 1.652 |
| 14.00 | 1.662 | 0.623 | 1.686 | 1.687 |

Strength doubles the whole result, including the hydrodynamic term. Without that, the 10 m/s value would be 1.55, not the measured 1.68.

### Static breakaway and coast-down (defaults: static 1, sliding 0.7, Stribeck 6, h 0)

- **Ramp at 300 N/s:** no movement until the pull reached μ ≈ 0.97. Sliding was fully under way by μ ≈ 1.01.
- **Coast-down from 30 m/s:** μ was about 0.70 above 12 m/s and rose through 0.80 at 5.4 m/s and 0.90 at 3.8 m/s to about 1.0 below 1.5 m/s. This agrees with the tow data, but it is noisier, so the tow method was used for everything else.

## Fluid results

### Depth 0 disables all fluid parameters

DIRT's fluid values (ρ 14000, K 2100, n 0.75, shear 2500, anisotropy 0.5) with `defaultDepth` 0 gave results identical to the baseline to 4 decimals, on both the bare-node and the closed-shell probe (`tow_R1` vs `tow_R0`, `tow_Q1` vs `tow_Q0`).

### Bare nodes ignore the fluid and rest on the hard ground at terrain − depth

With depth 0.1 and DIRT fluid values, the node-only probe's lowest node settled **0.100 m** lower than at depth 0 (39.0149 → 38.9149). Friction stayed at exactly 0.70 at every speed from 0.5 to 10 m/s (`tow_R2`). Nodes have no area, so only triangles feel the fluid.

### Closed shells float

The closed 1 × 1 × 0.5 m shell (80 kg) on DIRT fluid values sank only 7 mm, at both depth 0.1 and depth 0.3. Buoyancy predicts 80 / 14000 m³ over 1 m², which is 5.7 mm. Lifted off the hard ground, it lost almost all of its 0.7 friction. What remained was fluid drag (`tow_Q2`, `tow_Q3` almost identical):

| Speed (m/s) | Pull force (N) | Force / weight |
|---:|---:|---:|
| 0.50 | 62.2 | 0.079 |
| 1.00 | 98.2 | 0.125 |
| 2.00 | 179.0 | 0.228 |
| 4.00 | 307.1 | 0.391 |
| 7.00 | 465.2 | 0.593 |
| 10.00 | 706.4 | 0.900 |

### Viscous drag on a vertical plate: K 1000, n 1, deep fluid, no ground friction (`fin_f1_P2`)

The plate area is 0.3 m², with depth 0.5 and friction 0, so the whole pull force is fluid drag.

| Speed (m/s) | Pull force (N) | Stress on plate (Pa) |
|---:|---:|---:|
| 0.50 | 147.2 | 491 |
| 1.00 | 297.9 | 993 |
| 2.00 | 593.0 | 1977 |
| 3.00 | 886.3 | 2954 |
| 5.00 | 1463.2 | 4877 |

Stress ≈ 990 × v ≈ K·v.

### n = 0.5 (`fin_f1_P3`): stress = K·√v

| Speed (m/s) | Pull force (N) | Stress on plate (Pa) |
|---:|---:|---:|
| 0.50 | 218.8 | 729 |
| 1.00 | 297.8 | 993 |
| 2.00 | 444.9 | 1483 |
| 3.00 | 519.2 | 1731 |
| 5.00 | 677.5 | 2258 |

### n = 2 (`fin_f1_P5`): stress = K·v²

| Speed (m/s) | Pull force (N) | Stress on plate (Pa) |
|---:|---:|---:|
| 0.50 | 74.1 | 247 |
| 1.00 | 297.9 | 993 |
| 2.00 | 1183.8 | 3946 |
| 3.00 | 2359.6 | 7865 |
| 5.00 | 6820.3 | 22734 |

### fluidDensity alone gives no drag (`fin_f1_P1`: ρ 1000, K ≈ 0)

| Speed (m/s) | Pull force (N) | Stress on plate (Pa) |
|---:|---:|---:|
| 0.50 | 1.0 | 3 |
| 1.00 | 2.5 | 8 |
| 2.00 | 2.1 | 7 |
| 3.00 | 9.1 | 30 |
| 5.00 | 155.8 | 519 |

This matches the air-only baseline `fin_f1_P0`. The 5 m/s row is bump noise and appears in the baseline too.

### shearStrength alone gives no drag (`fin_f1_P4`: shear 1000, K ≈ 0)

| Speed (m/s) | Pull force (N) | Stress on plate (Pa) |
|---:|---:|---:|
| 0.50 | -90.1 | -300 |
| 1.00 | -49.0 | -163 |
| 2.00 | 6.3 | 21 |
| 3.00 | 5.9 | 20 |
| 5.00 | 181.5 | 605 |

The slightly negative values at 0.5–1 m/s are controller oscillation (sd 0.14) around zero.

### One-sided plate drags the same in both directions (`fin_f1back_P2`, moving −x)

| Speed (m/s) | Pull force (N) | Stress on plate (Pa) |
|---:|---:|---:|
| 0.50 | 146.6 | 489 |
| 1.00 | 295.5 | 985 |
| 2.00 | 587.7 | 1959 |
| 3.00 | 885.6 | 2952 |
| 5.00 | 1482.4 | 4941 |

### Coincident front and back triangles cancel out (`fin_f2_P2`)

| Speed (m/s) | Pull force (N) | Stress on plate (Pa) |
|---:|---:|---:|
| 0.50 | 2.8 | 9 |
| 1.00 | 2.9 | 10 |
| 2.00 | 2.2 | 7 |
| 3.00 | 0.2 | 1 |
| 5.00 | -1.6 | -5 |

A plate built from two opposite triangle pairs on the same nodes gets essentially **no** fluid drag. This suggests the engine works from area-weighted node normals, which cancel here. Real meshes should be closed shells, not doubled faces.

### Vertical drag and anisotropy (`v2_*`, horizontal 1 m² plate, depth 1.5, K 1000, n 1, 0.5 m/s)

Drag = pull force minus the force needed to hold still (the weight, 1177 N, when ρ ≈ 0).

| Settings | Upward drag (N) | Downward drag (N) |
|---|---:|---:|
| anisotropy 0 | 499.5 | 500.1 |
| anisotropy 0.5 | 252.8 | 500.1 |
| anisotropy 1 | 4.3 | 500.1 |
| anisotropy 0, 1.0 m/s down | – | 1000.2 |
| anisotropy 1, 1.0 m/s down | – | 1000.2 |
| shear 1000, K ≈ 0 | −0.6 | −0.1 |
| shear 1000 + K 1000 | 504.8 | 495.6 |
| shear 200 + K 1000 | 500.2 | 499.4 |

Downward drag = K·v (500 N at 0.5 m/s, 1000 N at 1.0 m/s). Upward drag = (1 − anisotropy)·K·v. Shear strength changes nothing, either alone or combined with K.

### Buoyancy (`rest_*`, closed shell 80 kg, 1 m² footprint, depth 0.5)

| Settings | Sunk below terrain (m) | Predicted mass / (ρ·area) (m) |
|---|---:|---:|
| ρ 500 | 0.163 | 0.160 |
| ρ 1000 | 0.084 | 0.080 |
| ρ 2000 | 0.044 | 0.040 |
| ρ 1000, shear 3000 | 0.085 | 0.080 |
| ρ 1000, anisotropy 1 | 0.083 | 0.080 |
| ρ 100, shear 3000 | 0.505 (hit the hard ground) | 0.800 |

On a single horizontal plate (no volume), ρ 1000 at 0.35 m depth pushed upward with 3327 N. ρ·g·depth·area predicts 3399 N (within 2%, given local terrain height), so the pressure acts on one face. Shear strength gave no support even with very low density.

## What this means for the Behavior graphs

1. **Friction chart.** Keep the shape. Use v_eff = 1.05 × stribeckVelocity × tire `stribeckVelMult` and δ = tire `stribeckExponent` + 0.17. Offer a contact selector, for example "Typical tire (1.5, ×1.2)" as the default and "Bare node (JBeam default 1.75, ×1)". Keep the hydrodynamic and strength terms as they are.
2. **Transition marker.** The 90% point is v_eff × ln(10)^(1/δ). With typical tire settings (×1.2, δ 1.67) that is about 2.1 × stribeckVelocity. The old graph put it at 1.6 ×.
3. **Soft-ground chart.** Plot drag stress = K·vⁿ, downward, sideways and sliding, plus upward curves × (1 − anisotropy · upward share). **Remove** the ½ρv² "inertial" curve and the shear-strength floor.
4. **Density.** Show it as buoyancy: hydrostatic pressure at the depth (ρ·g·depth), or how far a body of given mass per m² sinks before floating (mass / ρ).
5. **Depth diagram.** The hard ground is at terrain − `defaultDepth`. Tires without enough buoyant surface go all the way down to it.
6. **Shear strength.** Tooltip and graph should say no effect was measurable in these tests, instead of claiming a yield floor.

## Wheel at speed

> **Superseded.** The tab now uses the full-velocity drag rule, sidewalls, wheelspin and fluid thrust, checked on the UTV in [fluid-traction-measurements.md](fluid-traction-measurements.md#wheel-model). The model below (normal speed only, tread only) and its checks are kept for the record.

The first version of the **Wheel at speed** tab combined the measured rules for a single tire rolling without slip:

- **Tread:** a cylinder of radius r and width w. The part below the terrain surface is submerged.
- **Speed into the fluid:** a tread element at angle θ from the bottom moves along its normal at v·sin θ. The front (θ > 0) moves down into the fluid and gets the full K·|v_n|ⁿ. The rear moves up out of it and gets × (1 − anisotropy).
- **Drag:** the horizontal parts of the element forces add up as drag.
- **Lift:** the vertical parts cancel without anisotropy and give net lift with it.
- **Buoyancy:** fluidDensity × g × w × the submerged cross-section of the circle.
- **Sinkage:** the wheel sinks until buoyancy + lift carry its weight. If they can't, it reaches the hard ground at `defaultDepth`, and only the remaining weight presses on the ground.
- **Grip:** μ(slip speed) × the weight on the hard ground.

Example: a 400 kg wheel, 0.7 m × 0.22 m, at 10% slip on `GLAMIS_SAND`:
- **Buoyancy** carries about 1.8 kN of the wheel's 3.9 kN, so the model takes about 46% of the load off the hard ground. Real vehicles lose roughly half that much grip, because of tire load sensitivity (see the check below).
- **Drag** is about 7% of the weight at 18 km/h and about 11% at 108 km/h.

This is a prediction. Real tires deform, have sidewall and tread triangles at various angles, and use load-sensitive friction.

**Checked against real vehicles** (racetruck tt1_unlimited and utv turbo; details in [groundmodel-design-guide.md](groundmodel-design-guide.md)):

| Fluid drag at 5 m/s, depth 0.1 | Racetruck measured | Model | UTV measured | Model |
|---|---:|---:|---:|---:|
| ρ 25000, K 6700, n 0.25, a 0.5 | 1705 N | 1393 N | 1039 N | 946 N |
| same, a 0 | 2054 N | 1858 N | 1317 N | 1261 N |
| same, a 1 | 1373 N | 929 N | 772 N | 631 N |
| same, K 13400 | 2883 N | 2787 N | 1658 N | 1892 N |
| same, ρ 1000 | 1336 N | 1393 N | 971 N | 946 N |
| sinkage at depth 0.3 | 0.162 m | 0.18 m | 0.102 m | 0.117 m |

- **Drag and sinkage:** at depth 0.1 the model is within about ±20%, apart from the truck's anisotropy-1 case (about 1.5× too low). At depth 0.06–0.08 it over-predicts drag by 1.1–1.8×, most at high speed.
- **Grip loss from buoyancy:** the model over-predicts it by about 2×, because tire load sensitivity raises μ as the load falls. With ρ 25000 at depth 0.1, the UTV's locked-wheel ground μ fell from 0.745 to 0.488 (ρ 1000 → 25000), where the model's ground share predicted a much larger drop.

## Open questions (not tested)

- Does `shearStrength` act on tire nodes specifically? Tires have `softnessCoef` and `treadCoef`, which these probes didn't exercise. It could also matter under conditions not tested here, such as large contact pressure, partial submersion or static meshes.
- Does the triangle `dragCoef` scale fluid drag? All probes used the default of 100.
- `roughnessCoefficient` was not tested.
- ~~Tire load sensitivity~~ Measured on real tires: factor = fullLoadCoef + (noLoadCoef − fullLoadCoef) · exp(−slope · 0.62 · load per tire), within ±3.3% on 7 tires ([hard-ground-grip-measurements.md](hard-ground-grip-measurements.md)). Tire size and width made no difference.
- ~~Is the stable +0.17 exponent offset and ×1.05 speed scale an engine constant, or an effect of the rigid probe?~~ A real pickup tire followed the same curve within about ±8% from 0.3 to 12 m/s of slip ([hard-ground-grip-measurements.md](hard-ground-grip-measurements.md)).
- ~~Do the wheel-at-speed predictions match a real vehicle?~~ Checked: see the table above and [groundmodel-design-guide.md](groundmodel-design-guide.md).
- ~~How do partial submersion and drag on surfaces at an angle work?~~ Angle: drag acts on the full velocity ([fluid-traction-measurements.md](fluid-traction-measurements.md)). Partial submersion is still open: tire sidewalls count at only about 35%.
- **Mixed material on the probe strips.** Probe runs on strip 1 above about 10 m/s, and on strip 2 above about 5 m/s, crossed small patches of `GLAMIS_SAND` that weren't overridden (only `GLAMIS_WASH_SAND` and `DIRT_GRASS` were). The friction fits use ≤ 10 m/s and are not affected. High-speed probe points (14–28 m/s) and the floating-box runs `tow_Q*` at 7–10 m/s may include it. The vehicle tests override both sands.
