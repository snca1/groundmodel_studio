-- Groundmodel Studio: data operations shared by the editor and standalone tests.
-- No engine globals are needed by this module.
local M = {}

M.fields = {
  {key = "staticFrictionCoefficient", label = "Static friction", kind = "number", default = 1, group = "Friction",
    help = "Grip before a contact starts sliding: peak tire grip, and what holds a stopped vehicle on a slope. Usually higher than sliding friction.",
    higher = "More peak grip. Harder launches, braking and cornering before the tires break loose.",
    lower = "Tires break loose sooner, like wet or icy surfaces."},
  {key = "slidingFrictionCoefficient", label = "Sliding friction", kind = "number", default = 0.7, group = "Friction",
    help = "Grip while a contact slides: wheelspin, locked brakes and drifts.",
    higher = "More grip while sliding. Slides scrub off speed faster and are easier to catch. Close to static friction, breaking loose feels gentle.",
    lower = "Slides carry on with little control. A big drop from static friction makes breaking loose feel sudden."},
  {key = "hydrodynamicFriction", label = "Hydrodynamic friction", kind = "number", default = 0.01, group = "Friction",
    help = "Extra friction added as sliding speed increases: hydrodynamic friction x slip speed (m/s) is added to the friction coefficient (measured in game). Imitates loose, fluid-like ground such as soft dirt, sand or mud.",
    higher = "Fast sliding and wheelspin are resisted more. High values feel sticky and boggy.",
    lower = "Friction depends less on sliding speed. Use 0 when the soft-ground parameters model the fluid instead."},
  {key = "stribeckVelocity", label = "Stribeck velocity (m/s)", kind = "number", default = 6, group = "Friction", unit = "speed",
    help = "Slip speed (m/s) around which grip drops from static to sliding friction. Measured in game, the drop happens near 1.05 x this value x the tire's stribeckVelMult (typically 1.2), and the tire's stribeckExponent sets how sharp it is.",
    higher = "Slower, smoother change to sliding friction. Near-peak grip lasts to higher slip speeds and the surface feels sticky.",
    lower = "Grip drops abruptly to sliding friction as soon as the contact slips."},
  {key = "strength", label = "Strength", kind = "number", default = 1, group = "Friction",
    help = "Multiplier for all surface friction, including hydrodynamic friction, for quick calibration. Start at 1 and tune it last.",
    higher = "Scales every friction value up.",
    lower = "Scales every friction value down."},
  {key = "roughnessCoefficient", label = "Roughness", kind = "number", default = 0, group = "Surface",
    help = "Physical roughness of the surface. Typical values are 0 to 1.",
    higher = "Driving feels bumpier and less smooth, depending on the vehicle and tires.",
    lower = "A smoother surface. 0 is perfectly smooth."},
  {key = "defaultDepth", label = "Default depth (m)", kind = "number", default = 0, group = "Surface", unit = "shortLength",
    help = "Depth of the surface fluid layer (soft ground, mud, water), in metres. Measured in game: the hard ground sits this far below the terrain surface, bare nodes sink straight to it, and only vehicle surfaces (triangles) feel the fluid.",
    higher = "Wheels and parts sink deeper before reaching the hard ground, so fluid drag acts on more of them. The surface feels softer and deeper.",
    lower = "A shallower layer. With 0 there is no fluid layer and every soft-ground parameter has no effect."},
  {key = "skidMarks", label = "Skid marks", kind = "boolean", default = false, group = "Surface",
    help = "Allows sliding tires to leave skid marks on this surface. Usually on for asphalt and concrete, off for grass and water.",
    higher = "On: sliding tires leave marks.",
    lower = "Off: no skid marks."},
  {key = "collisiontype", label = "Collision / particle type", kind = "collision", default = 0, group = "Surface",
    help = "Particle material name, such as ASPHALT or DIRT. Numeric 0 selects the engine default. Controls dust, debris and impact effects; it does not change grip."},
  {key = "fluidDensity", label = "Fluid density (kg/m3)", kind = "number", default = 200, group = "Soft ground", unit = "density",
    help = "Density of the surface fluid, in kg/m3. Water is about 1000. Measured in game it sets buoyancy (pressure = density x 9.81 x depth) and adds no speed-dependent drag.",
    higher = "Stronger buoyancy. Closed shapes float higher and sink less into the layer.",
    lower = "Weaker buoyancy. Parts sink deeper, down to the hard ground if the fluid cannot hold them."},
  {key = "flowConsistencyIndex", label = "Flow consistency index", kind = "number", default = 10000, group = "Soft ground",
    help = "How thick the surface fluid is. Measured in game, drag on each m2 of surface moving through the fluid is this value x speed ^ flow behavior index, in Pa.",
    higher = "Thicker fluid with more drag at all speeds, like heavy mud. Very high values can trap vehicles.",
    lower = "Thinner fluid with less drag."},
  {key = "flowBehaviorIndex", label = "Flow behavior index", kind = "number", default = 0.5, group = "Soft ground",
    help = "How drag changes with speed. Below 1 the fluid thins with speed (like ketchup or paint). 1 is Newtonian (constant drag coefficient). Above 1 it thickens with speed.",
    higher = "Drag climbs faster with speed. Crawling is easy, but fast movement is resisted strongly.",
    lower = "Drag climbs slower with speed. Getting moving is relatively harder, but speed is resisted less."},
  {key = "dragAnisotropy", label = "Drag anisotropy", kind = "number", default = 0, group = "Soft ground",
    help = "Difference between upward and downward drag through the surface fluid. Measured in game, surfaces moving up get (1 - anisotropy) of the drag; downward and sideways drag is unchanged. Typical values are 0 to 1.",
    higher = "Less drag when moving up, so parts pull out of the fluid more easily than they push in. 1 removes upward drag.",
    lower = "Upward and downward drag become equal. 0 means no directional effect."},
  {key = "shearStrength", label = "Shear strength", kind = "number", default = 0, group = "Soft ground",
    help = "Intended as a yield stress of the surface fluid. In BeamNG 0.40.4 tests it had no measurable effect on drag, support or friction.",
    higher = "Intended to resist movement through the fluid more; no effect was measured.",
    lower = "Intended to let the fluid yield sooner; no effect was measured."},
  {key = "aliases", label = "Aliases", kind = "aliases", default = {}, group = "Identity", help = "Additional material names that use this ground model."}
}

local fieldByName = {}
for _, field in ipairs(M.fields) do fieldByName[field.key] = field end
M.fieldByName = fieldByName
-- Hover text for a parameter: what it does, what raising/lowering it does, and its JSON name.
function M.fieldTooltip(field)
  local lines = {field.help or ''}
  if field.higher or field.lower then
    lines[#lines + 1] = ''
    if field.higher then lines[#lines + 1] = 'Higher: ' .. field.higher end
    if field.lower then lines[#lines + 1] = 'Lower: ' .. field.lower end
  end
  lines[#lines + 1] = ''
  lines[#lines + 1] = 'JSON: ' .. field.key .. '   Engine default: ' .. tostring(field.default)
  return table.concat(lines, '\n')
end
M.legacyNames = {hydrodnamicFriction = "hydrodynamicFriction", flowBehaviourIndex = "flowBehaviorIndex"}

function M.clone(value, seen)
  if type(value) ~= "table" then return value end
  seen = seen or {}
  if seen[value] then return seen[value] end
  local copy = {}
  seen[value] = copy
  for key, child in pairs(value) do copy[M.clone(key, seen)] = M.clone(child, seen) end
  return copy
end

function M.equal(a, b, seen)
  if a == b then return true end
  if type(a) ~= "table" or type(b) ~= "table" then return false end
  seen = seen or {}
  if seen[a] then return seen[a] == b end
  seen[a] = b
  for key, value in pairs(a) do
    if not M.equal(value, b[key], seen) then return false end
  end
  for key in pairs(b) do if a[key] == nil then return false end end
  return true
end

function M.sortedKeys(value)
  local keys = {}
  for key in pairs(value or {}) do keys[#keys + 1] = key end
  table.sort(keys, function(a, b)
    if type(a) == "number" and type(b) == "number" then return a < b end
    return tostring(a) < tostring(b)
  end)
  return keys
end

-- Returns true, or false plus a reason suitable for display next to a name input.
function M.validateName(name)
  if type(name) ~= "string" or name == "" then return false, "Enter a name." end
  if #name > 31 then return false, "Names must be at most 31 characters." end
  if not name:match("^[A-Za-z0-9_%-]+$") then
    return false, "Use only letters, numbers, underscores and hyphens."
  end
  return true
end

function M.defaults()
  local data = {}
  for _, field in ipairs(M.fields) do data[field.key] = M.clone(field.default) end
  return data
end

-- Converts old spellings without mutating the source. A canonical value wins.
function M.migrateLegacy(data)
  local result, changes = M.clone(data or {}), {}
  for _, oldName in ipairs(M.sortedKeys(M.legacyNames)) do
    local newName = M.legacyNames[oldName]
    if result[oldName] ~= nil then
      if result[newName] == nil then result[newName] = result[oldName] end
      result[oldName] = nil
      changes[#changes + 1] = oldName .. " -> " .. newName
    end
  end
  return result, changes
end

-- Defaults match the engine loader, not the ASPHALT preset. Preset aliases are
-- removed for a new independent model so it cannot take over existing terrain.
function M.fromPreset(preset, keepAliases)
  local result = M.defaults()
  local migrated = M.migrateLegacy(preset or {})
  for key, value in pairs(migrated) do result[key] = M.clone(value) end
  if not keepAliases then result.aliases = {} end
  return result
end

local function validateAliases(name, aliases, errors)
  if type(aliases) ~= "table" then
    errors[#errors + 1] = tostring(name) .. ": aliases must be an array of names."
    return
  end
  local count, maxIndex, seen = 0, 0, {}
  for index, alias in pairs(aliases) do
    count = count + 1
    if type(index) ~= "number" or index < 1 or index % 1 ~= 0 then
      errors[#errors + 1] = tostring(name) .. ": aliases must be an array of names."
      return
    end
    maxIndex = math.max(maxIndex, index)
    local valid, reason = M.validateName(alias)
    if not valid then
      errors[#errors + 1] = tostring(name) .. ": invalid alias at index " .. tostring(index) .. ". " .. reason
    else
      local normalized = alias:upper()
      if type(name) == "string" and normalized == name:upper() then
        errors[#errors + 1] = name .. ": an alias cannot repeat the model name."
      elseif seen[normalized] then
        errors[#errors + 1] = tostring(name) .. ": duplicate alias " .. alias .. "."
      end
      seen[normalized] = true
    end
  end
  if count ~= maxIndex then errors[#errors + 1] = tostring(name) .. ": aliases must be a contiguous array." end
end

function M.validateModel(name, data)
  local errors = {}
  local valid, reason = M.validateName(name)
  if not valid then errors[#errors + 1] = tostring(name) .. ": " .. reason end
  if type(data) ~= "table" then
    errors[#errors + 1] = tostring(name) .. ": model parameters must be an object."
    return errors
  end
  for _, field in ipairs(M.fields) do
    local value = data[field.key]
    if value ~= nil then
      local prefix = tostring(name) .. ": " .. field.key
      if field.kind == "number" then
        if type(value) ~= "number" or value ~= value or value == math.huge or value == -math.huge then
          errors[#errors + 1] = prefix .. " must be a finite number."
        end
      elseif field.kind == "boolean" then
        if type(value) ~= "boolean" then errors[#errors + 1] = prefix .. " must be true or false." end
      elseif field.kind == "collision" then
        if type(value) ~= "string" and value ~= 0 then
          errors[#errors + 1] = prefix .. " must be a particle material name or numeric 0."
        end
      elseif field.kind == "aliases" then
        validateAliases(name, value, errors)
      end
    end
  end
  -- Unknown attributes are retained so newer game versions do not lose data.
  return errors
end

-- The groundmodels in pasted JSON: a whole groundModels document ({NAME: {...}})
-- or one model's definition without a name (returned with name nil). Returns a
-- list of {name, data} sorted by name, or nil and a reason.
function M.pastedModels(decoded)
  if type(decoded) ~= "table" or next(decoded) == nil then return nil, "No groundmodels found in the pasted JSON." end
  for _, field in ipairs(M.fields) do
    if decoded[field.key] ~= nil then return {{data = M.clone(decoded)}} end
  end
  for oldName in pairs(M.legacyNames) do
    if decoded[oldName] ~= nil then return {{data = M.clone(decoded)}} end
  end
  local result = {}
  for _, name in ipairs(M.sortedKeys(decoded)) do
    if type(name) ~= "string" or type(decoded[name]) ~= "table" then
      return nil, "Expected groundmodel names, each with an object of parameters, like a groundModels JSON file."
    end
    result[#result + 1] = {name = name, data = M.clone(decoded[name])}
  end
  return result
end

function M.validateDocument(data)
  if type(data) ~= "table" then return {"Ground models must be a JSON object."} end
  local errors, owners = {}, {}
  local function reserve(value, owner)
    if type(value) ~= "string" or value == "" then return end
    local normalized = value:upper()
    if owners[normalized] and owners[normalized] ~= owner then
      errors[#errors + 1] = value .. ": name or alias is shared by " .. owners[normalized] .. " and " .. owner .. "."
    else
      owners[normalized] = owner
    end
  end
  for _, name in ipairs(M.sortedKeys(data)) do
    for _, problem in ipairs(M.validateModel(name, data[name])) do errors[#errors + 1] = problem end
    reserve(name, tostring(name))
  end
  for _, name in ipairs(M.sortedKeys(data)) do
    local definition = data[name]
    if type(definition) == "table" and type(definition.aliases) == "table" then
      for _, alias in pairs(definition.aliases) do reserve(alias, tostring(name)) end
    end
  end
  return errors
end

return M
