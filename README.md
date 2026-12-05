# Groundmodel Studio

A BeamNG World Editor extension for creating and managing the current level's groundmodels.

## Install

1. Download `groundmodel_studio.zip` from the [latest release](https://github.com/snca1/groundmodel_studio/releases/latest).
2. Open your BeamNG user folder's `mods` directory (BeamNG launcher → **Manage User Folder** → **Open in Explorer** → `mods`).
3. Drop `groundmodel_studio.zip` into `mods` as it is. Do not unzip it.
4. Restart BeamNG if it was running. The tool is in the World Editor (**F11**) under **Window → Groundmodel Studio**.

To update, replace the old `groundmodel_studio.zip` with the new one. The mod has no dependency on other mods and was checked against BeamNG.drive **0.40.4**.

## Features

### Level groundmodels

- Lists the groundmodels defined in the current level's `groundModels` JSON files, with create, duplicate, rename, delete and edit.
- Shows the base-game (OEM) groundmodels the level uses without overriding them, such as `(ASPHALT)`, and names that are referenced but defined nowhere.
- Counts how often each model is used and lists the terrain materials and level materials that use it. Unused models can be hidden.
- Editing a built-in model saves it as a separate custom groundmodel under a name you choose, so the base game is never changed. Giving the copy the built-in name overrides that model for the whole level.

### Presets, other maps and JSON

- Browses the base game's presets and the groundmodels of every other installed level, including maps from active mods, read only and grouped by file.
- Copies any of them into this level as a starting point, without their aliases, so they do not take over other surfaces. Nothing is written to the source level.
- **Load preset values** gives an existing model a preset's or another map's parameters while keeping its name and aliases.
- **Paste JSON** imports groundmodels from text on the clipboard: a whole groundModels file, a single definition, or `"NAME": {...}` entries. Each model can be picked and renamed before it is added, names that are already taken get a free name such as `SAND_2`, and invalid values are flagged so they can be fixed in the draft.

### Editing

- All 15 supported attributes: friction, Stribeck velocity, strength, roughness, depth, skid marks, collision and particle type, density, flow consistency and behavior, drag anisotropy, shear strength and aliases.
- Every field has a tooltip with what it does, what raising or lowering it changes, its JSON name and its engine default.
- Renaming can keep the old name as an alias. Names and aliases are case insensitive and up to 31 characters.
- A full JSON editor for each model keeps any extra attributes already in the file.
- Changes stay drafts until **Save & apply**, which validates and writes the changed files, then reloads groundmodels and collision. Drafts survive closing the window for the rest of the session.

### Terrain material assignment

- Lists the level's terrain materials with the groundmodel each uses and assigns the selected model to any of them, the same way the Terrain Material Library does.
- Assignments apply immediately, can be undone with **Ctrl+Z**, and are saved with the level.
- Object materials (`groundType`) are still assigned in the Material Editor.

### Behavior graphs

A second window shows how the selected model behaves, including unsaved edits. Every chart can be compared with any level, built-in or other map's model.

- **Friction:** grip against slip speed for a typical tire, an exponent-2 tire or a bare node, with static and sliding levels, Stribeck markers, a real tire at a chosen load (tire load sensitivity), peak and sliding grip bars and a summary table.
- **Soft ground:** fluid drag against speed in each direction, including drag anisotropy, and a depth cross-section with the hard ground, a tire for scale and where a body of a chosen load floats.
- **Wheel at speed:** a single tire moving through the ground, with speed, wheel load, wheelspin, tire size, rim size and tire type. It shows the wheel with the forces on it, a verdict (rolls through, bogs down, or floats and moves only by wheelspin), and how deep it sits, fluid drag or push and the power it takes, lift, buoyancy, ground grip and total push, each with a plain-language explanation and the change from standing still. Charts show push against wheelspin and fluid force, grip, lift and sinkage across speeds.
- **Corners & slopes:** side grip against slip angle and across speeds for road/truck or soft off-road tires, the tightest steady turn, and the steepest slope a vehicle can park on, climb at the best wheelspin, or climb on spinning wheels.
- **All values:** a side-by-side table with percentage differences.

Charts, sliders and readouts follow the game's unit settings (**Options → User interface → Units**). Parameter fields stay in the engine units saved in the JSON files, with your units shown beside Stribeck velocity, default depth and fluid density.

The curves use formulas fitted to in-game measurements in BeamNG.drive 0.40.4; see [docs/physics-measurements.md](docs/physics-measurements.md), [docs/fluid-traction-measurements.md](docs/fluid-traction-measurements.md), [docs/hard-ground-grip-measurements.md](docs/hard-ground-grip-measurements.md) and [docs/cornering-climbing-measurements.md](docs/cornering-climbing-measurements.md). Friction follows a Stribeck transition whose speed and sharpness come from the tire's `stribeckVelMult` and `stribeckExponent`. The fluid acts only on vehicle surfaces when the depth is above 0: drag is consistency × speed^n against each surface's full motion (so a spinning tire pushes through the fluid even when it floats and has no ground grip), density sets buoyancy, and shear strength had no measurable effect. Real tires follow the friction curve at their slip speed (braking or spinning) times a load-sensitivity factor; tire size and width made no difference on hard ground. Cornering grip builds with slip angle at the tire's cornering stiffness and then follows the friction curve at the tread's sideways slip speed (about 0.9 × speed × sin(slip angle)), with load transfer to the outside tires. On a slope everything scales with the weight × cos(slope). Other vehicle setup, such as differentials, gearing and suspension, is not included.

## Files and saving

New models are saved to:

```text
levels/<current-level>/groundModels/groundmodelStudio.json
```

Models can also go into any existing groundmodel file of the level. Levels edited before the rename to Groundmodel Studio keep using their existing `groundModelsEditor.json`.

- Writes go through BeamNG's user filesystem. Editing a mounted level file creates a user-folder override; the game installation and base preset file are never changed.
- Before replacing a JSON file, the previous version is kept as `<filename>.json.bak`, which the groundmodel loader ignores.
- Files changed outside the tool are reported as conflicts instead of being overwritten.
- Deleting a model removes it from its file on save. If it overrode a base preset, the base definition becomes active again.
- Saved groundmodels are plain level files: a level shared with its `groundModels/*.json` files works without this mod.

## Build from source

From this repository in PowerShell:

```powershell
./tools/package.ps1
```

The script creates and verifies `dist/groundmodel_studio.zip`, which packages only the `lua/` source tree.

The tests in `tests/` cover model validation, persistence with an isolated mock filesystem, and editor workflows. Run with Python 3.10+ and the `lupa` LuaJIT binding:

```powershell
python -m pip install --target .test-deps lupa
python tools/test.py
```

API references: [custom editor windows](https://documentation.beamng.com/world_editor/api_reference/custom_user_tools/) and [level groundmodels](https://documentation.beamng.com/modding/levels/level_formats/groundmodels/).
