# Physics probe (development only)

This tooling measured the groundmodel friction and fluid behaviour recorded in [docs/physics-measurements.md](../../docs/physics-measurements.md). It is not part of the packaged mod (`tools/package.ps1` only packages `lua/`).

## Files

| File | Install to (BeamNG user folder) | Purpose |
|---|---|---|
| `gmsProbe.lua` | `lua/vehicle/extensions/gmsProbe.lua` | Vehicle Lua at physics rate. Modes: `tow` (PI speed hold, logs pull force), `ramp`, `coast`, `log`. In `tow`, `dir2` + `vTarget2` hold a second speed (for example vertical) for diagonal motion. Writes `/temp/gms_probe/<name>.json`. |
| `gmsHarness.lua` | `lua/ge/extensions/gmsHarness.lua` | GE test queue. For each test it overrides the groundmodels under the test strip with `be:setGroundModel`, teleports the probe, starts the run and waits for the result file. A test's `pre` runs vehicle Lua before it settles (for example tire pressure). A step with `gePre` and no `run` runs GE Lua (for example respawning with other tire parts) and waits `settle` seconds. `restore()` puts the saved originals back. A test's `fwd = {x, y}` places the vehicle facing that way, tilted to the terrain (slopes). A test that errors while starting is logged and skipped. |
| `vehicles/gms_*` | `vehicles/gms_*` | Probe vehicles (see the doc for what each one tests). |
| `gmsVehTow.lua` | `lua/vehicle/extensions/gmsVehTow.lua` | Tows a **real vehicle** at a held speed, in neutral with no brakes, or with `locked = true` (both brakes on). `drive = 1` puts it in first gear (or drive, for automatics and CVTs) at full throttle: free acceleration, or with `hold = true` the speed is still held and a negative pull is the thrust. `gmsVehTow.setPressure(psi)` sets every tire's pressure. `brakeRamp` (μ per second) raises each wheel's brake torque as ramp μ × its load × its radius every physics step, to find peak grip. Logs pull force, speed, total wheel load, ride height and per wheel tread speed, contact depth, load and pressure. Use `pushCount = 100000` to spread the force over every node by mass, which gives no pitch or yaw torque. `dir = {x, y, z}` tows along a slope. `vTarget2` holds a second, sideways speed (along `dir2`, default horizontal and to the left of `dir`), and `yawHold = true` holds the heading on `dir` with a yaw couple (no net force), so the slip angle is atan(vTarget2 / vTarget) and the sideways pull is the tires' side force. Run it through the harness with `ext = 'gmsVehTow'`. |
| `vehdump.lua` | `temp/gms_probe/vehdump.lua` | One-off vehicle dump: mass, wheel loads and tire settings. In vehicle Lua: `loadfile('/temp/gms_probe/vehdump.lua')('tag')`. |
| `vehtow.py`, `vehcompare.py` | – | Summarise vehicle runs (steady-state window only), and compare candidate groundmodels against a hard-ground baseline. |
| `make_probe.py`, `make_fin.py` | – | Regenerate probe JBeams. Set `PROBE_H` for box height. |
| `tow.py`, `fit.py` | – | Summarise tow runs (`python tow.py "tow_A2_*"`) and fit the Stribeck curve. |
| `vehdrive.py` | – | Summarise full-throttle drive runs: speed over time, acceleration and wheelspin. |
| `wheelfluid.py`, `wheelcheck.py` | – | The wheel-in-fluid model in Python, and its check against every vehicle run ([fluid-traction-measurements.md](../../docs/fluid-traction-measurements.md)). |
| `fluidruns.py` | – | Export the fluid-traction runs to `docs/fluid-traction-runs.csv`. |
| `hardcurve.py`, `hardruns.py` | – | Summarise hard-ground grip sets (locked, brake ramp, wheelspin) and export them to `docs/hard-ground-runs.csv`. |
| `cornering.py`, `climbing.py` | – | Summarise held-slip-angle runs (`python cornering.py "ca_*"`: slip angle, side grip, heading error) and slope runs (`python climbing.py cl`: gravity share, normal load, rolling, locked, peak and 4WD traction per slope). |
| `cornerfit.py`, `modelcheck.py` | – | Fit the cornering model to the runs, and check the Studio's own `behavior.lua` (cornering and climbing) against them. `modelcheck.py` needs lupa, like `tools/test.py`. |
| `cornerruns.py` | – | Export the cornering and slope runs to `docs/cornering-climbing-runs.csv` ([cornering-climbing-measurements.md](../../docs/cornering-climbing-measurements.md)). |

The scripts write to and read from `%LOCALAPPDATA%\BeamNG\BeamNG.drive\current`. Edit the paths at the top if your user folder is elsewhere.

## Typical session (GE Lua console)

```lua
extensions.load('gmsHarness')
local h = core_terrain.getTerrainHeight(vec3(-1325, -4932, 0))
local veh = core_vehicles.spawnNewVehicle('gms_probe', {pos = vec3(-1325, -4932, h + 0.1), rot = quat(0,0,0,1), autoEnterVehicle = false})
gmsHarness.setVehicle(veh:getID())
gmsHarness.targets = {'GLAMIS_WASH_SAND', 'DIRT_GRASS'} -- groundmodels under the test strip
gmsHarness.enqueue({{name = 'demo_2ms', start = {-1330, -4932},
  gm = {staticFrictionCoefficient = 1.5, slidingFrictionCoefficient = 0.5, stribeckVelocity = 3, hydrodynamicFriction = 0},
  run = {name = 'demo_2ms', mode = 'tow', vTarget = 2, fMax = 8000, maxT = 3, accelT = 0.7}}})
-- when gmsHarness.status().queued == 0 and no current test:
gmsHarness.restore()
```

The coordinates are for `glamis_2_snca`. On another level, pick a straight, flat strip at least 120 m long and set `targets` to the groundmodels its terrain materials use. Always call `restore()` before unloading or reloading the harness, because it holds the only saved copy of the original groundmodels. Remove the installed files from the user folder when you're done.
