# Groundmodel Studio

A BeamNG World Editor extension for creating and managing the current level's groundmodels.

## Install and open

1. Build the ZIP with `tools/package.ps1`, or use `dist/groundmodel_studio.zip`.
2. Open the BeamNG launcher → **Manage User Folder** → **Open in Explorer**.
3. Copy `groundmodel_studio.zip` into that user folder's `mods` directory. Keep the ZIP intact.
4. Restart BeamNG if it was running, load a level, press **F11**, and choose **Window → Groundmodel Studio**.

The extension uses the editor's normal automatic discovery. It has no dependency on BeamMCP or other mods. Its APIs and parameter schema were checked against BeamNG.drive **0.40.4**.

## Use

- **Level models** lists definitions from the current level's `groundModels` JSON files under **Custom**. Create, duplicate, rename, delete, or edit a definition.
- Below them, **(Built-in) used by this level** lists base-game (OEM) groundmodels that the level references without overriding. Built-in names are shown in parentheses, e.g. `(ASPHALT)`. Entries show `[N uses]`; hover for the terrain materials and level materials that use them. **Used in level only** hides unused models, and **Rescan** refreshes after changing materials. References come from all terrain materials plus materials defined inside the level folder. Names with no definition appear under **Referenced but not defined**.
- A built-in model can be edited, but the first change opens a dialog to save it as a separate custom groundmodel with a name you enter. **Discard change** leaves the built-in model untouched. Giving the copy the built-in name overrides it for the whole level. Any other name requires assigning it to the terrain materials.
- **Presets & maps** browses groundmodels from other sources, chosen in the source list at the top:
  - **Base game (OEM)** reads the installed `/art/groundmodels.json`. Select a preset to inspect it, then **Copy preset to level** to use it as a starting point.
  - Every other installed level that has `groundModels/*.json` files: levels in your user folder and maps from active mods (disabled mods are not mounted, so they are not listed). Models are grouped by file and read only. **Copy to this level** creates a draft that keeps the model's name unless this level already uses it; the dialog warns when that name overrides a base-game model, which is how the source map used it. **Rescan** picks up files changed since the window opened.

  Copies omit the original aliases so they do not take over other surfaces. Nothing is written to the source level.
- **Paste JSON...** adds groundmodels from a JSON file you have on disk anywhere. BeamNG's window does not accept files dragged in from Explorer, so open the file in a text editor, copy all of its text (**Ctrl+A**, **Ctrl+C**), then click **Paste JSON...**. A whole groundModels file, one model's definition (you name it in the dialog), or `"NAME": {...}` entries copied out of a file all work. The dialog lists each model with a checkbox and an editable name, the file to add them to, and **Keep aliases**. Names already used in this level get a free name such as `SAND_2` instead of replacing anything, and names or aliases that clash with this level must be changed before **Add to draft**. Invalid values are listed as warnings and can be fixed in the draft. Nothing is written until **Save & apply**.
- **Load preset values** replaces an existing model's parameters with a base-game preset or any installed level's model, keeping its name and aliases.
- Edit all 15 supported attributes: friction, Stribeck velocity, strength, roughness, depth, skid marks, collision/particle type, density, flow consistency and behavior, drag anisotropy, shear strength, and aliases. Hover a field for what it does, what raising or lowering it changes, its JSON name and its engine default.
- **Behavior graphs** opens a second window for the selected model, including unsaved edits. It has three tabs, and every chart can be compared with any level or built-in model, or with another installed level's model once **Presets & maps** has listed them, shown as `NAME [level]` (default `(ASPHALT)`):
  - **Friction:** friction against slip speed for a chosen contact (typical tire, exponent-2 tire, or bare node), with static/sliding levels and Stribeck markers, a second curve for a real tire at a chosen load (tire load sensitivity), plus peak and sliding grip bars and a summary table.
  - **Soft ground:** fluid drag stress against speed (moving down, sideways or sliding along itself, and moving 45° up or straight up with drag anisotropy), a depth cross-section showing the hard ground, a tire for scale and where a body of a chosen load floats, and a drag-anisotropy meter.
  - **Wheel at speed:** one tire moving through the ground, with sliders for speed, wheel load, wheelspin, tire size (diameter; tread width follows at 0.28 × the size) and wheel size (rim diameter), and the tire type. It shows the wheel in side view with the forces on it, a verdict (rolls through, bogs down, or floats and moves only by wheelspin), and a table of everything speed and wheelspin change, with the change from standing still and a plain-language explanation: how deep the wheel sits, the fluid force (drag when rolling, push when spinning) and the power it takes, lift, buoyancy, weight left on the hard ground, ground grip, total push and the best push over wheelspin. Charts show the push against wheelspin at the chosen speed, and fluid force, grip, lift and sinkage across speeds.
  - **Corners & slopes:** cornering and climbing for the same tire, with a tire type (road/truck or soft off-road, which sets how fast side grip builds with slip angle). It charts side grip against slip angle at the chosen speed (with the fluid's small share), and the most side grip across speeds against the static and sliding levels. It also gives the tightest steady turn at that speed. A table lists the steepest slopes: parked on the brakes, climbing at the best wheelspin, and climbing on spinning wheels (open differentials). In soft ground it adds the ground-grip-only figure, because the fluid push reads high in shallow layers.
  - **All values:** a side-by-side table with percentage differences.

  Charts, sliders and readouts use the game's unit settings (**Options → User interface → Units**: length, weight, power and pressure). Parameter fields stay in the engine units saved in the JSON files, with the value in your units shown beside Stribeck velocity, default depth and fluid density.

  Hover a chart to read exact values. The curves use formulas fitted to in-game measurements in BeamNG.drive 0.40.4; see [docs/physics-measurements.md](docs/physics-measurements.md), [docs/fluid-traction-measurements.md](docs/fluid-traction-measurements.md), [docs/hard-ground-grip-measurements.md](docs/hard-ground-grip-measurements.md) and [docs/cornering-climbing-measurements.md](docs/cornering-climbing-measurements.md). Friction follows a Stribeck transition whose speed and sharpness come from the tire's `stribeckVelMult` and `stribeckExponent`. The fluid acts only on vehicle surfaces when the depth is above 0: drag is consistency × speed^n against each surface's full motion (so a spinning tire pushes through the fluid even when it floats and has no ground grip), density sets buoyancy, and shear strength had no measurable effect. Real tires follow the friction curve at their slip speed (braking or spinning) times a load-sensitivity factor; tire size and width made no difference on hard ground. Cornering grip builds with slip angle at the tire's cornering stiffness and then follows the friction curve at the tread's sideways slip speed (about 0.9 × speed × sin(slip angle)), with load transfer to the outside tires. On a slope everything scales with the weight × cos(slope). Other vehicle setup, such as differentials, gearing and suspension, is not included.
- **Rename** can retain the old name as an alias. Names and aliases are case insensitive and limited to 31 characters.
- **Advanced: complete JSON definition** allows direct editing and preserves additional attributes already present in files. Click **Use JSON in draft** before saving JSON edits.
- **Save & apply** validates and writes the changed groundmodel files, then reloads groundmodels and collision. **Reload from disk** can discard drafts after confirmation.

- **Assign to terrain materials** (on every selected model) lists the level's terrain materials with the groundmodel each uses now. **Assign** sets that terrain material's Ground Model to the selected model, the same way the Terrain Material Library does. The change applies immediately and reloads collision. **Ctrl+Z** undoes it, and it is saved to the level's terrain material file when you save the level (**Ctrl+S**). Save & apply new models first so the physics can find them.

Creating a model does not reassign anything by itself. Object materials (`groundType`) are still assigned in the Material Editor.

## Files and saving

New models default to:

```text
levels/<current-level>/groundModels/groundmodelStudio.json
```

Levels edited before the rename to Groundmodel Studio keep using their existing `groundModelsEditor.json`.

You can also add them to an existing level groundmodel file. Edits remain drafts until **Save & apply**; saving the world through the editor is separate. Closing the window retains drafts in the current session, but save before exiting the game.

Writes go through BeamNG's user filesystem. Editing a mounted level file creates a user-folder override; the game installation and base preset file are left intact. A model with the same name as a base model overrides it for this level.

Before replacing an existing JSON file, the tool writes its previous contents to `<filename>.json.bak`. Each save replaces that backup with the immediately preceding version. Backup files are ignored by the groundmodel loader. The tool checks for outside file changes and reports conflicts instead of silently replacing them.

Deleting a model changes its definition file when saved. Update materials using that model or retain a suitable alias. If the removed model overrode a base preset, the base definition becomes active again.

When sharing a level, include the edited `levels/<level>/groundModels/*.json` files in the level mod. The editor extension itself is not required to use saved groundmodels. Do not include backups in a release.

## Build and tests

From this repository in PowerShell:

```powershell
./tools/package.ps1
```

The script creates and verifies `dist/groundmodel_studio.zip`. Only the `lua/` source tree is packaged, using forward slashes in ZIP entry names.

The tests in `tests/` cover model validation, persistence with an isolated mock filesystem, and editor workflows. Run with Python 3.10+ and the `lupa` LuaJIT binding:

```powershell
python -m pip install --target .test-deps lupa
python tools/test.py
```

These tests complement an in-game check of the Window menu, parameter controls, save/reload behavior, and console log.

API references: [custom editor windows](https://documentation.beamng.com/world_editor/api_reference/custom_user_tools/) and [level groundmodels](https://documentation.beamng.com/modding/levels/level_formats/groundmodels/).
