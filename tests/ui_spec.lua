-- Behavior smoke tests with a minimal ImGui/editor host. Run from repo root.
package.path = 'lua/?.lua;' .. package.path
local model = require('ge/extensions/groundmodelStudio/model')
local count = 0
local function check(value, message) count = count + 1; assert(value, message) end
local actions, edits, popup, disabled = {}, {}, nil, false
local displayed = {}
local function click(label)
  if disabled then return false end
  if actions[label] then actions[label] = nil; return true end
  return false
end
local im = {}
for _, name in ipairs({'TextUnformatted', 'TextWrapped', 'SetTooltip', 'SameLine', 'Separator', 'Spacing',
    'SetNextItemWidth', 'PushID1', 'PopID', 'EndCombo', 'EndChild', 'TextColored', 'SetClipboardText',
    'SetNextWindowSize', 'EndPopup', 'PushStyleColor2', 'PopStyleColor', 'BeginTooltip', 'EndTooltip',
    'PushTextWrapPos', 'PopTextWrapPos', 'EndTabItem', 'EndTabBar', 'EndTable', 'TableSetupColumn',
    'TableHeadersRow', 'TableNextRow', 'TableNextColumn', 'ProgressBar', 'ImDrawList_AddLine', 'ImDrawList_AddTriangleFilled',
    'ImDrawList_AddRectFilled', 'ImDrawList_AddText1', 'ImDrawList_AddCircle', 'ImDrawList_AddCircleFilled'}) do
  im[name] = function() end
end
-- Drawing stubs record what the graphs window draws.
local drawnText, hover = {}, false
im.ImDrawList_AddText1 = function(_, _, _, value) drawnText[#drawnText + 1] = value end
im.TextUnformatted = function(value) drawnText[#drawnText + 1] = value end
im.TextColored = function(_, value) drawnText[#drawnText + 1] = value end
im.FloatPtr = function(value) return {[0] = value} end
im.GetColorU322 = function() return 0 end
im.GetColorU321 = function() return 0 end
im.GetCursorScreenPos = function() return {x = 0, y = 0} end
im.GetMousePos = function() return {x = 200, y = 50} end
im.GetWindowDrawList = function() return {} end
im.CalcTextSize = function(value) return {x = #tostring(value) * 7, y = 14} end
im.InvisibleButton = function() return false end
im.SliderFloat = function() return false end
im.BeginTabBar = function() return true end
im.BeginTabItem = function() return true end
im.BeginTable = function() return true end
im.TableFlags_Borders, im.TableFlags_RowBg = 1, 2
im.ArrayChar = function(size, value) return {size = size, text = value or ''} end
im.ArraySize = function(value) return value.size end
im.DoublePtr = function(value) return {[0] = value} end
im.BoolPtr = im.DoublePtr
im.ImVec2 = function(x, y) return {x = x, y = y} end
im.ImVec4 = function() return {} end
im.GetContentRegionAvail = function() return {x = 1000, y = 700} end
im.IsItemHovered = function() return hover end
im.BeginChild1 = function() return true end
im.BeginCombo = click
im.CollapsingHeader1 = click
im.Button = click
im.Selectable1 = click
im.RadioButton1 = click
im.OpenPopup = function(name) popup = name end
im.CloseCurrentPopup = function() popup = nil end
im.BeginPopupModal = function(name) return popup == name end
im.BeginDisabled = function() disabled = true end
im.EndDisabled = function() disabled = false end
im.InputText = function(label, value)
  if edits[label] ~= nil and not disabled then value.text = edits[label]; edits[label] = nil; return true end
  return false
end
im.InputTextWithHint = function(label, hint, value) return im.InputText(label, value) end
im.InputTextMultiline = im.InputText
im.InputDouble = function(label, value)
  displayed[label] = value[0]
  if edits[label] ~= nil and not disabled then value[0] = edits[label]; edits[label] = nil; return true end
  return false
end
im.Checkbox = im.InputDouble
ui_imgui = im
package.loaded.ffi = {string = function(value) return value.text end}
package.loaded.particles = {getMaterialsParticlesTable = function() return {{name = 'ASPHALT'}} end}

local activeLevel, registered, menu, shown, saves = nil, nil, nil, nil, 0
local function makeSession(level)
  local path = level .. 'groundModels/groundmodelStudio.json'
  return {levelPath = level, defaultPath = path, errors = {},
    presets = {ASPHALT = {strength = 1, aliases = {'concrete'}, skidMarks = true}},
    files = {{path = path, data = {}, original = {}}}}
end
package.loaded['ge/extensions/groundmodelStudio/storage'] = {
  levelPath = function() return activeLevel end,
  load = makeSession,
  isDirty = function(session)
    for _, file in ipairs(session.files) do if not model.equal(file.data, file.original) then return true end end
    return false
  end,
  save = function(session)
    saves = saves + 1
    for _, file in ipairs(session.files) do file.original = model.clone(file.data) end
    return true, 'Saved.'
  end,
  reload = function() return true, 'Reloaded.' end,
  -- Another installed level (for example a mod map) with its own groundmodels.
  levelSources = function(except)
    if except == '/levels/glamis/' then return {}, {} end
    return {{levelPath = '/levels/glamis/', name = 'glamis', files = {{path = '/levels/glamis/groundmodels/groundmodels.json',
      level = 'glamis', data = {DUNE_SAND = {defaultDepth = 0.3, aliases = {'sand'}}, ASPHALT = {strength = 0.5}}}}}}, {}
  end
}
editor = {
  registerWindow = function(name) registered = registered or name end,
  addWindowMenuItem = function(label, callback) menu = {label = label, callback = callback} end,
  showWindow = function(name) shown = name end,
  beginWindow = function() return true end,
  endWindow = function() end,
  setDirty = function() editorDirty = true end
}
-- Undo history: commitAction runs redo now and records the action.
local history = {}
editor.history = {commitAction = function(_, name, data, undo, redo)
  history[#history + 1] = {name = name, data = data, undo = undo, redo = redo}
  redo(data)
end}
-- Scene objects for the usage scan, by class. Empty until the usage tests.
local sceneObjects = {}
local function sceneObject(item)
  return {internalName = item.internalName,
    getId = function() return item.id end,
    getField = function(_, field) return item[field] or '' end,
    getGroundmodelName = function() return item.groundmodelName end,
    setGroundmodelName = function(_, value) item.groundmodelName = value end,
    getFileName = function() return item.file end}
end
scenetree = {
  findClassObjects = function(className)
    local names = {}
    for _, item in ipairs(sceneObjects[className] or {}) do names[#names + 1] = item.name end
    return names
  end,
  findObject = function(name)
    for _, items in pairs(sceneObjects) do
      for _, item in ipairs(items) do if item.name == name then return sceneObject(item) end end
    end
  end,
  findObjectById = function(id)
    for _, items in pairs(sceneObjects) do
      for _, item in ipairs(items) do if item.id == id then return sceneObject(item) end end
    end
  end
}
jsonEncodePretty = function() return '{}' end
jsonDecode = function() return {} end
local ui = dofile('lua/ge/extensions/editor/groundmodelStudio.lua')
local pasteDialogTitle = 'Paste groundmodels'
local function frame(buttons, values)
  actions, edits, displayed = {}, values or {}, {}
  for _, name in ipairs(buttons or {}) do actions[name] = true end
  ui.onEditorGui()
end
local function data(level) return ui.onSerialize().sessions[level or activeLevel].files[1].data end

ui.onEditorInitialized()
check(registered == 'groundmodelStudio' and menu.label == 'Groundmodel Studio', 'registers native Window menu entry')
menu.callback()
check(shown == registered, 'menu opens registered window')
frame()
check(next(ui.onSerialize().sessions) == nil, 'no level does not create drafts')

activeLevel = '/levels/alpha/'
frame({'New model...', 'Create draft'})
check(type(data().NEW_SURFACE) == 'table', 'create new model from engine defaults')
check(data().NEW_SURFACE.strength == 1 and saves == 0, 'creation remains an unsaved draft')
frame(nil, {['Static friction'] = 0.42, ['Skid marks'] = true})
check(data().NEW_SURFACE.staticFrictionCoefficient == 0.42 and data().NEW_SURFACE.skidMarks == true, 'numeric and boolean field edits update drafts')
frame({'Save & apply'})
check(saves == 1, 'save action calls storage')

frame({'Presets & maps', 'ASPHALT'})
frame({'Copy preset to level...', 'Create draft'})
check(data().ASPHALT_CUSTOM and #data().ASPHALT_CUSTOM.aliases == 0, 'preset copy has independent name and aliases')
check(ui.onSerialize().sessions[activeLevel].presets.ASPHALT.aliases[1] == 'concrete', 'preset source remains intact')
frame({'Rename...', 'Rename in draft'}, {Name = 'ROAD_NEW'})
check(not data().ASPHALT_CUSTOM and data().ROAD_NEW.aliases[1] == 'ASPHALT_CUSTOM', 'rename preserves old name as alias')

-- Groundmodels from other installed levels (mod maps, user-folder levels).
frame({'Presets & maps', '##source', 'glamis (2)'})
frame({'DUNE_SAND'})
check(displayed['Default depth (m)'] == 0.3, 'map model values are shown')
frame({'Copy to this level...', 'Create draft'})
check(data().DUNE_SAND and data().DUNE_SAND.defaultDepth == 0.3, 'map model copies into the level under its own name')
check(#data().DUNE_SAND.aliases == 0, 'map model copy omits the map aliases')
frame({'Presets & maps', 'DUNE_SAND'})
frame({'Copy to this level...', 'Create draft'})
check(data().DUNE_SAND_2 and data().DUNE_SAND.defaultDepth == 0.3, 'a second copy gets a free name')
data().DUNE_SAND_2 = nil
frame({'Level models', 'ROAD_NEW *'})
frame({'Load preset values', '  ASPHALT', 'Replace in draft'})
check(data().ROAD_NEW.strength == 0.5 and data().ROAD_NEW.aliases[1] == 'ASPHALT_CUSTOM', 'load values from a map model keeps name and aliases')
frame({'Load preset values', 'ASPHALT', 'Replace in draft'})
check(data().ROAD_NEW.strength == 1, 'base-game presets still load')
frame({'Presets & maps', '##source', 'Base game (OEM)'})
frame({'Level models'})
data().DUNE_SAND = nil

-- Paste JSON: groundmodel JSON from the clipboard becomes level drafts.
local clipboard
im.GetClipboardText = function() return clipboard and {text = clipboard} or nil end
local plainDecode = jsonDecode
local pasteDocs = {
  doc = {DUNE = {defaultDepth = 0.2, aliases = {'dune_alias'}}, ROAD_NEW = {strength = 2}},
  clash = {OTHER = {aliases = {'ROAD_NEW'}}},
  single = {staticFrictionCoefficient = 0.7},
  ['{"FRAG": {"strength": 3}}'] = {FRAG = {strength = 3}}
}
jsonDecode = function(value)
  if not pasteDocs[value] then error('invalid JSON') end
  return model.clone(pasteDocs[value])
end
frame({'Paste JSON...'})
check(popup == nil, 'an empty clipboard opens no dialog')
clipboard = 'not json'
frame({'Paste JSON...'})
check(popup == nil, 'invalid clipboard JSON opens no dialog')
clipboard = 'doc'
frame({'Paste JSON...', 'Add to draft'})
check(data().DUNE and data().DUNE.defaultDepth == 0.2 and data().DUNE.aliases[1] == 'dune_alias', 'pasted file adds its models with aliases')
check(data().ROAD_NEW_2 and data().ROAD_NEW_2.strength == 2 and data().ROAD_NEW.strength == 1, 'a pasted name already in the level gets a free name, not a replacement')
clipboard = 'clash'
frame({'Paste JSON...', 'Add to draft'})
check(popup == pasteDialogTitle and data().OTHER == nil, 'an alias already used in the level blocks adding')
frame({'Add to draft'}, {['Keep aliases'] = false})
check(popup == nil and data().OTHER and #data().OTHER.aliases == 0, 'unticking Keep aliases adds it without aliases')
clipboard = 'single'
frame({'Paste JSON...'})
frame({'Add to draft'}, {['##name'] = 'MY_ROCK'})
check(data().MY_ROCK and data().MY_ROCK.staticFrictionCoefficient == 0.7 and not data().PASTED_SURFACE, 'one definition is added under the name entered')
clipboard = '"FRAG": {"strength": 3}'
frame({'Paste JSON...'})
frame({'##include', 'Add to draft'}, {['##include'] = false})
check(popup == pasteDialogTitle and data().FRAG == nil, 'nothing is added when every model is unticked')
frame({'Cancel'})
frame({'Paste JSON...', 'Add to draft'})
check(data().FRAG and data().FRAG.strength == 3, 'copied "NAME": {...} entries are accepted')
for _, name in ipairs({'DUNE', 'ROAD_NEW_2', 'OTHER', 'MY_ROCK', 'FRAG'}) do data()[name] = nil end
jsonDecode, clipboard = plainDecode, nil

data().LEGACY = {hydrodnamicFriction = 0.15, flowBehaviourIndex = 0.9}
frame({'LEGACY *'})
check(displayed['Hydrodynamic friction'] == 0.15, 'old friction spelling displays the value the engine uses')
check(displayed['Flow behavior index'] == 0.5, 'ignored old flow spelling does not misrepresent active behavior')
check(data().LEGACY.hydrodynamicFriction == nil, 'inspection does not silently migrate source fields')
frame({'Fix legacy spellings in draft'})
check(data().LEGACY.hydrodynamicFriction == 0.15 and data().LEGACY.hydrodnamicFriction == nil, 'explicit migration replaces legacy friction spelling')
check(data().LEGACY.flowBehaviorIndex == 0.9 and displayed['Flow behavior index'] == 0.9, 'migration rebuilds widgets from corrected values')
data().CANONICAL = {hydrodnamicFriction = 0.9, hydrodynamicFriction = 0}
frame({'CANONICAL *'})
check(displayed['Hydrodynamic friction'] == 0, 'canonical zero value takes priority in display')
frame({'Fix legacy spellings in draft'})
check(data().CANONICAL.hydrodynamicFriction == 0 and data().CANONICAL.hydrodnamicFriction == nil, 'canonical zero value survives explicit migration')

data().BROKEN = {aliases = 'not an array', strength = 1}
data().BAD_VALUE = false
data()[1] = {}
frame({'BROKEN *'})
frame()
check(data().BROKEN.aliases == 'not an array', 'malformed aliases can be inspected without silently changing them')
frame({'BAD_VALUE [invalid] *'})
frame({'Delete invalid entry...', 'Delete from draft'})
check(data().BAD_VALUE == nil, 'invalid entries can be removed through UI')

frame({'New model...'})
check(popup == 'Create groundmodel', 'creation dialog opened')
activeLevel = '/levels/beta/'
frame({'Create draft'})
check(next(data()) == nil, 'old-level dialog cannot create data after level switch')
check(data('/levels/alpha/').ROAD_NEW ~= nil, 'switching levels preserves earlier drafts')

frame({'New model...', 'Create draft'})
frame({'Reload from disk', 'Discard and reload'})
check(next(data()) == nil, 'discard reload safely closes its dialog and replaces drafts')
local state = ui.onSerialize()
ui.onDeserialized(state)
frame()
check(ui.onSerialize().sessions['/levels/alpha/'].files[1].data.ROAD_NEW ~= nil, 'drafts survive extension serialization')

-- Usage: built-in models referenced by the level, and saving edits as a custom copy.
local usage = require('ge/extensions/groundmodelStudio/usage')
local fakeFile = {data = {MINE = {aliases = {'MY_ALIAS'}}, ASPHALT = {}}}
local result = usage.resolve({files = {fakeFile}, presets = {ASPHALT = {aliases = {'concrete'}}, SAND = {}}}, {
  {name = 'my_alias', kind = 'Material', owner = 'a'}, {name = 'asphalt', kind = 'Material', owner = 'b'},
  {name = 'SAND', kind = 'Terrain material', owner = 'c'}, {name = 'nope', kind = 'Material', owner = 'd'}})
check(result.custom[fakeFile].MINE[1].via == 'my_alias', 'level alias references resolve to the custom model')
check(result.custom[fakeFile].ASPHALT and not result.builtIn.ASPHALT, 'level override wins over the built-in model')
check(#result.builtIn.SAND == 1 and result.missing.NOPE, 'unoverridden and undefined references are separated')

activeLevel = '/levels/gamma/'
sceneObjects = {
  TerrainMaterial = {{id = 11, name = 'tm1', internalName = 'Road', groundmodelName = 'concrete', file = '/levels/gamma/art/terrains/main.materials.json'}},
  Material = {{name = 'm1', groundType = 'MYSTERY', file = '/levels/gamma/art/main.materials.json'},
    {name = 'm2', groundType = 'GRAVEL', file = '/vehicles/car/main.materials.json'}}
}
menu.callback()
frame({'Level models', '(ASPHALT)  [1 use]'})
frame(nil, {['Static friction'] = 0.5})
check(popup == 'Save built-in groundmodel as custom', 'editing a built-in model asks to save a custom copy')
check(next(data()) == nil, 'built-in edit does not create a level model before naming it')
frame({'Discard change'})
frame()
check(popup == nil and displayed['Static friction'] == 1, 'discarding restores the built-in values')
frame(nil, {['Static friction'] = 0.5})
frame({'Save as custom draft'}, {Name = 'ROAD_GRIP'})
check(data().ROAD_GRIP and data().ROAD_GRIP.staticFrictionCoefficient == 0.5, 'custom copy keeps the edit under the new name')
check(#data().ROAD_GRIP.aliases == 0, 'custom copy omits built-in aliases by default')
check(ui.onSerialize().sessions[activeLevel].presets.ASPHALT.staticFrictionCoefficient == nil, 'built-in preset stays unchanged')
frame({'(ASPHALT)  [1 use]'}, {['Used in level only'] = true})
frame(nil, {['Static friction'] = 0.8})
frame({'Save as custom draft'}, {Name = 'asphalt'})
check(data().asphalt and data().asphalt.staticFrictionCoefficient == 0.8, 'copy can override the built-in name for the level')

-- Tooltips explain raising and lowering each value.
for _, field in ipairs(model.fields) do
  if field.kind == 'number' then
    local tip = model.fieldTooltip(field)
    check(tip:find('Higher: ', 1, true) and tip:find('Lower: ', 1, true) and tip:find(field.key, 1, true),
      field.key .. ' tooltip explains higher and lower values')
  end
end

-- Behavior graphs draw the selection, including hover readouts, without errors.
local behavior = require('ge/extensions/groundmodelStudio/behavior')
local p = behavior.params({staticFrictionCoefficient = 1, slidingFrictionCoefficient = 0.6, stribeckVelocity = 4,
  strength = 1, hydrodynamicFriction = 0, defaultDepth = 0.2, shearStrength = 500})
check(math.abs(behavior.friction(p, 0) - 1) < 1e-9, 'friction starts at static friction')
check(math.abs(behavior.friction(p, 100) - 0.6) < 1e-6, 'friction settles at sliding friction')
check(behavior.friction(behavior.params({hydrodynamicFriction = 0.05}), 30) > behavior.friction(behavior.params({hydrodynamicFriction = 0}), 30),
  'hydrodynamic friction raises grip at speed')
-- Measured in game: effective Stribeck speed = 1.05 x stribeckVelocity x tire stribeckVelMult,
-- exponent = tire stribeckExponent + 0.17 (docs/physics-measurements.md).
local node = behavior.contactByKey.node
check(math.abs(behavior.effectiveStribeckVelocity(p, node) - 4.2) < 1e-9, 'bare nodes use 1.05 x Stribeck velocity')
check(math.abs(behavior.effectiveStribeckVelocity(p) - 4 * 1.05 * 1.2) < 1e-9, 'default contact is a typical tire (x1.2)')
check(math.abs(behavior.friction(p, 4.2, node) - (0.6 + 0.4 * math.exp(-1))) < 1e-9, 'friction is 1/e of the way down at the effective Stribeck speed')
check(behavior.friction(p, 3, 'tire') > behavior.friction(p, 3, node), 'tire multiplier keeps grip to higher slip speeds')
check(math.abs(behavior.friction(behavior.params({staticFrictionCoefficient = 0.8, slidingFrictionCoefficient = 0.8,
  hydrodynamicFriction = 0.02, strength = 2}), 10) - 2 * (0.8 + 0.2)) < 1e-9, 'strength scales the hydrodynamic term too')
check(behavior.transitionSpeed(p) > behavior.transitionSpeed(p, node), 'transition speed depends on the contact')
-- Fluid: K * v^n drag on surfaces, only with a fluid layer; shear strength has no effect.
check(behavior.dragStress(p, 0) == 0, 'shear strength adds no drag at zero speed')
check(behavior.dragStress(behavior.params({defaultDepth = 0}), 3) == 0, 'no fluid drag without a fluid layer')
local fluid = behavior.params({defaultDepth = 0.5, flowConsistencyIndex = 1000, flowBehaviorIndex = 1, dragAnisotropy = 0.5})
check(math.abs(behavior.dragStress(fluid, 0.5) - 500) < 1e-9, 'drag stress is K * v^n')
check(math.abs(behavior.dragStress(fluid, 0.5, 'up') - 250) < 1e-9, 'upward drag is reduced by drag anisotropy')
check(math.abs(behavior.dragStress(fluid, 0.5, math.sqrt(0.5)) - 500 * (1 - 0.5 * math.sqrt(0.5))) < 1e-9,
  'anisotropy scales with the upward share of the motion')
-- Measured on plate probes (docs/fluid-traction-measurements.md): drag acts against the
-- full velocity, also for a surface sliding along its own plane.
local slideX, slideZ = behavior.surfaceForce(fluid, 1, 0, 0.3)
check(math.abs(slideX + 300) < 1e-9 and slideZ == 0, 'a plate sliding along itself gets K * v^n * area of drag (measured 301 N)')
local upX, upZ = behavior.surfaceForce(behavior.params({defaultDepth = 1.5, flowConsistencyIndex = 1000, flowBehaviorIndex = 1, dragAnisotropy = 1}), 0.3, 0.3, 1)
check(math.abs(upX + 87.9) < 0.5 and math.abs(upZ + 87.9) < 0.5, '45 degrees up with anisotropy 1: both force parts drop to 29% (measured 87 N)')
check(behavior.dragStress(behavior.params({defaultDepth = 0.5, flowBehaviorIndex = 1.5}), 4) > behavior.dragStress(behavior.params({defaultDepth = 0.5, flowBehaviorIndex = 0.5}), 4),
  'higher flow behavior index gives more drag at speed')
local floatDepth, grounded = behavior.floatDepth(behavior.params({defaultDepth = 0.5, fluidDensity = 1000}), 80)
check(math.abs(floatDepth - 0.08) < 1e-9 and not grounded, 'fluid density sets buoyancy: 80 kg/m2 floats 8 cm deep in density 1000')
check(select(2, behavior.floatDepth(behavior.params({defaultDepth = 0.1, fluidDensity = 100}), 80)), 'too light a fluid lets bodies reach the hard ground')
-- Wheel at speed.
local hard = behavior.wheel(behavior.params({}), {speed = 20, load = 400})
check(hard.sink == 0 and hard.drag == 0 and math.abs(hard.support - 400 * 9.81) < 1e-6, 'no fluid layer: no drag and the full weight is on the ground')
-- Tire load sensitivity, measured on 7 tires and 3 vehicles (docs/hard-ground-grip-measurements.md).
check(behavior.loadFactor('node', 5000) == 1, 'bare nodes have no load sensitivity')
check(math.abs(behavior.loadFactor('tire', 0) - 1.38) < 1e-9, 'an unloaded tire grips at noLoadCoef')
local lightTire, heavyTire = behavior.loadFactor('tire', 2207), behavior.loadFactor('tire', 8100)
check(lightTire > 1.2 and lightTire < 1.3 and heavyTire > 0.9 and heavyTire < 1.0, 'light tires grip more, heavy ones less (UTV 1.28, heavy pickup 0.95)')
check(math.abs(hard.grip - hard.mu * behavior.loadFactor('tire', hard.support) * hard.support) < 1e-6, 'wheel grip includes the tire factor for its load')
local sand = behavior.params({defaultDepth = 0.1, fluidDensity = 25000, flowConsistencyIndex = 6700, flowBehaviorIndex = 0.25, dragAnisotropy = 0.5})
local still, rolling = behavior.wheel(sand, {speed = 0, load = 400}), behavior.wheel(sand, {speed = 15, load = 400})
check(still.drag == 0 and rolling.drag > 0, 'fluid drag on the wheel needs speed')
check(rolling.lift > 0 and rolling.support < still.support, 'anisotropy lifts the wheel at speed and takes weight off the hard ground')
check(still.onGround and math.abs(still.sink - 0.1) < 1e-9 and still.buoyancy > 0, 'a heavy wheel sinks to the hard ground and is partly buoyed')
local evenWheel = behavior.wheel(behavior.params({defaultDepth = 0.1, fluidDensity = 25000, flowConsistencyIndex = 6700, dragAnisotropy = 0}), {speed = 15, load = 400})
check(math.abs(evenWheel.lift) < 1e-6, 'no anisotropy: front and rear drag cancel vertically')
local float = behavior.wheel(behavior.params({defaultDepth = 1, fluidDensity = 25000}), {speed = 5, load = 200})
check(float.floating and float.support == 0 and float.grip == 0 and float.sink < 1, 'a light wheel in deep dense fluid floats with no ground grip')
local spun = behavior.wheel(sand, {speed = 15, load = 400, spin = 7.5})
check(spun.slipSpeed == 7.5 and spun.surfaceSpeed == 22.5, 'wheelspin is the tread speed over the ground speed')
-- Measured: UTV floating at depth 0.3, ground friction 0, held still at full throttle,
-- rear tires spinning at 19.1 m/s: 4031 N of thrust from the fluid alone.
local deepSand = behavior.params({defaultDepth = 0.3, fluidDensity = 25000, flowConsistencyIndex = 6700, flowBehaviorIndex = 0.25, dragAnisotropy = 0.5})
local stall = 0
for _, load in ipairs({2423, 2804}) do
  local rear = behavior.wheel(deepSand, {speed = 0, spin = 19.1, load = load / 9.81, radius = 0.405, width = 0.195, rim = 0.205})
  check(rear.floating and rear.grip == 0 and rear.thrust > 0, 'a floating spinning tire has no ground grip but pushes on the fluid')
  stall = stall + rear.fluidForce
end
check(stall > 4031 * 0.85 and stall < 4031 * 1.15, 'spinning floating tires push like the measured UTV: ' .. stall)
local curve = behavior.spinCurve(deepSand, {speed = 3, load = 265, radius = 0.405, width = 0.195, rim = 0.205}, 30, 12)
check(curve.best.push > 0 and curve.best.push >= curve.points[0].push and curve.points[0].push < 0,
  'rolling a floating wheel only drags; wheelspin pushes it forward')
check(behavior.params({hydrodnamicFriction = 0.2}).hydrodynamicFriction == 0.2, 'graphs use the legacy friction spelling like the engine')
check(behavior.summary(behavior.params({defaultDepth = 0})).fluidActive == false, 'zero depth reports no fluid layer')

drawnText = {}
frame({'Behavior graphs', 'ROAD_GRIP *'}, {['Used in level only'] = false})
frame()
check(shown == 'groundmodelStudioGraphs', 'toolbar opens the behavior graphs window')
local sawAxis = false
for _, value in ipairs(drawnText) do if value == 'Slip speed (km/h)' then sawAxis = true end end
check(sawAxis, 'graphs window draws the friction chart for the selection, in metric display units by default')
local sawWheel = false
for _, value in ipairs(drawnText) do if value == 'Speed (km/h)' then sawWheel = true end end
check(sawWheel, 'graphs window draws the wheel-at-speed charts')
local sawSpin = false
for _, value in ipairs(drawnText) do if value == 'Wheelspin (km/h)' then sawSpin = true end end
check(sawSpin, 'graphs window draws the push-by-wheelspin chart')
local sawCorner = false
for _, value in ipairs(drawnText) do if value == 'Slip angle (deg)' then sawCorner = true end end
check(sawCorner, 'graphs window draws the side-grip-by-slip-angle chart')

-- Cornering and climbing, against the measured pickup and UTV (docs/cornering-climbing-measurements.md).
local hardGround = behavior.params({staticFrictionCoefficient = 1, slidingFrictionCoefficient = 0.6, stribeckVelocity = 3, hydrodynamicFriction = 0})
local flatGround = behavior.params({staticFrictionCoefficient = 0.6, slidingFrictionCoefficient = 0.6, stribeckVelocity = 3, hydrodynamicFriction = 0})
local pickupTire = {load = 2178 / 4, radius = 0.37, width = 0.205, rim = 0.2, tire = 'road'}
local function corner(p, opts, speed, angle)
  local o = {speed = speed, angle = angle}
  for k, v in pairs(opts) do o[k] = v end
  return behavior.sideGrip(p, o).total
end
local function near(value, measured, share) return math.abs(value / measured - 1) < share end
check(near(corner(hardGround, pickupTire, 10, 2), 0.272, 0.05), 'side grip builds at the measured cornering stiffness')
check(near(corner(hardGround, pickupTire, 10, 14), 0.834, 0.08), 'pickup peak side grip near the measured 0.83 g')
check(near(corner(flatGround, pickupTire, 10, 20), 0.623, 0.05), 'a flat friction curve corners at friction x tire factor')
check(corner(hardGround, pickupTire, 20, 14) < corner(hardGround, pickupTire, 10, 14), 'with static above sliding, the same slip angle grips less at speed')
check(corner(behavior.params({staticFrictionCoefficient = 1, slidingFrictionCoefficient = 0.6, stribeckVelocity = 8}), pickupTire, 10, 20)
  > corner(behavior.params({staticFrictionCoefficient = 1, slidingFrictionCoefficient = 0.6, stribeckVelocity = 1}), pickupTire, 10, 20),
  'a higher Stribeck velocity keeps more cornering grip')
local utvTire = {load = 900 / 4, radius = 0.405, width = 0.195, rim = 0.205, tire = 'offroad'}
check(near(corner(hardGround, utvTire, 10, 2), 0.463, 0.1) and corner(hardGround, utvTire, 10, 2) > corner(hardGround, pickupTire, 10, 2),
  'the soft UTV tire is stiffer in cornering, as measured')
check(behavior.sideGrip(hardGround, {speed = 10, angle = 10}).fluid == 0, 'no fluid side force without a fluid layer')
local sandCorner = behavior.sideGrip(behavior.params({staticFrictionCoefficient = 0.55, slidingFrictionCoefficient = 0.62, stribeckVelocity = 5,
  hydrodynamicFriction = 0.01, defaultDepth = 0.08, fluidDensity = 4000, flowConsistencyIndex = 7000, flowBehaviorIndex = 0.15, dragAnisotropy = 0.6}),
  {speed = 10, angle = 20, load = 2178 / 4, radius = 0.37, width = 0.205})
check(sandCorner.fluid > 0 and sandCorner.fluid < 0.05, 'the fluid adds only a small side force (measured 0.02-0.03 g at 20 deg)')
check(math.abs(behavior.turnRadius(10, 0.8) - 100 / (9.81 * 0.8)) < 1e-9, 'turn radius is v^2 / (g x side grip)')
local hardClimb = behavior.climb(hardGround, {load = 2178 / 4, radius = 0.37, width = 0.205})
check(math.abs(math.tan(math.rad(hardClimb.parked)) - hardClimb.parkedShare) < 1e-9 and hardClimb.parkedShare > 1,
  'a braked vehicle holds where tan(slope) is below static grip x tire factor')
check(near(hardClimb.spinningShare, 0.64, 0.08), 'wheelspin traction on hard ground matches the measured pickup (0.63-0.65)')
check(hardClimb.best > hardClimb.spinning, 'grip control climbs steeper than spinning tires when sliding is below static')

-- Display units follow the game's unit settings.
local units = require('ge/extensions/groundmodelStudio/units')
check(units.label('speed') == 'km/h' and math.abs(units.value('speed', 10) - 36) < 1e-9, 'metric speed is km/h')
check(units.label('force') == 'N' and units.label('shortLength') == 'cm' and units.label('mass') == 'kg', 'metric defaults')
units.override = {uiUnitLength = 'imperial', uiUnitWeight = 'lb', uiUnitPower = 'hp', uiUnitPressure = 'psi'}
check(units.label('speed') == 'mph' and math.abs(units.value('speed', 10) - 22.369) < 1e-3, 'imperial speed is mph')
check(math.abs(units.value('shortLength', 0.0254) - 1) < 1e-6 and units.label('shortLength') == 'in', 'imperial short lengths are inches')
check(math.abs(units.value('mass', 1) - 2.20462) < 1e-4 and math.abs(units.value('force', 4.44822) - 1) < 1e-4, 'pounds and pound-force')
check(math.abs(units.value('power', 745.699872) - 1) < 1e-9 and math.abs(units.value('pressure', 6894.75729) - 1) < 1e-9, 'hp and psi')
check(math.abs(units.toSI('speed', units.value('speed', 13.7)) - 13.7) < 1e-9, 'display conversion round-trips')
drawnText = {}
frame()
local function drewUnit(value) for _, item in ipairs(drawnText) do if item == value then return true end end return false end
check(drewUnit('Slip speed (mph)') and drewUnit('Speed (mph)') and drewUnit('Force on the wheel (lbf)'), 'graphs redraw in imperial units')
check(displayed['Stribeck velocity (m/s)'] ~= nil, 'parameter inputs stay in engine units')
units.override = {uiUnitPower = 'bhp', uiUnitPressure = 'bar'}
check(units.label('power') == 'bhp' and units.label('pressure') == 'bar' and units.label('speed') == 'km/h', 'each unit setting is independent')
units.override = nil
hover = true
local ok, err = pcall(frame)
hover = false
check(ok, 'hover readouts and tooltips draw without errors: ' .. tostring(err))
local function drew(value)
  for _, item in ipairs(drawnText) do if item == value then return true end end
  return false
end
drawnText = {}
frame()
check(drew('(ASPHALT)'), 'graphs compare with the built-in ASPHALT by default')
frame({'Compare with', 'None'})
drawnText = {}
frame()
check(not drew('(ASPHALT)') and drew('ROAD_GRIP'), 'comparison can be turned off')

-- Assigning a groundmodel to a terrain material from the selected model, with undo.
local road = sceneObjects.TerrainMaterial[1]
frame({'ROAD_GRIP *', 'Assign to terrain materials', 'Assign'})
check(road.groundmodelName == 'ROAD_GRIP', 'assign sets the terrain material groundmodel')
check(editorDirty and history[#history].name == 'GroundmodelStudio_AssignTerrainGroundmodel', 'assignment is undoable and marks the level dirty')
frame()
frame({'Used in level only'}, {['Used in level only'] = true})
check(true, 'usage list redraws after assignment')
history[#history].undo(history[#history].data)
check(road.groundmodelName == 'concrete', 'undo restores the previous groundmodel')
local terrainModule = require('ge/extensions/groundmodelStudio/terrain')
local ok, reason = terrainModule.assign(11, 'concrete')
check(not ok and reason:find('already', 1, true), 'assigning the current groundmodel is refused')
check(not terrainModule.assign(999, 'X'), 'missing terrain material is reported')
print('ui_spec: ' .. count .. ' assertions passed')
