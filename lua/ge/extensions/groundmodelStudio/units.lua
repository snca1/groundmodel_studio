-- Display units that follow the game's unit settings (Options > User interface > Units).
-- Values are kept in SI everywhere else; this module only converts for display.
--   uiUnitLength   metric | imperial  -> speed, short lengths, force, density, areal load
--   uiUnitWeight   kg | lb            -> mass
--   uiUnitPower    hp | bhp | kw      -> power
--   uiUnitPressure kPa | bar | psi | inHg -> pressure and drag stress
-- No engine globals are required: without `settings` it falls back to metric.
local M = {}

-- Tests can set this to a table of setting values.
M.override = nil

local defaults = {uiUnitLength = 'metric', uiUnitWeight = 'kg', uiUnitPower = 'kw', uiUnitPressure = 'kPa'}

local function setting(name)
  if M.override and M.override[name] ~= nil then return M.override[name] end
  local s = rawget(_G, 'settings')
  if type(s) == 'table' and type(s.getValue) == 'function' then
    local ok, value = pcall(s.getValue, name)
    if ok and value ~= nil then return value end
  end
  return defaults[name]
end

local function imperial() return setting('uiUnitLength') == 'imperial' end

-- Each kind returns {label, factor}: display value = SI value * factor.
local kinds = {
  speed = function() -- m/s
    if imperial() then return 'mph', 2.23693629 end
    return 'km/h', 3.6
  end,
  length = function() -- m, shown as m or ft
    if imperial() then return 'ft', 3.2808399 end
    return 'm', 1
  end,
  shortLength = function() -- m, shown as cm or in
    if imperial() then return 'in', 39.3700787 end
    return 'cm', 100
  end,
  force = function() -- N
    if imperial() then return 'lbf', 0.224808943 end
    return 'N', 1
  end,
  mass = function() -- kg
    if setting('uiUnitWeight') == 'lb' then return 'lb', 2.20462262 end
    return 'kg', 1
  end,
  power = function() -- W
    local unit = setting('uiUnitPower')
    if unit == 'hp' then return 'hp', 1 / 745.699872 end
    if unit == 'bhp' then return 'bhp', 1 / 745.699872 end
    return 'kW', 0.001
  end,
  pressure = function() -- Pa
    local unit = setting('uiUnitPressure')
    if unit == 'bar' then return 'bar', 1e-5 end
    if unit == 'psi' then return 'psi', 1 / 6894.75729 end
    if unit == 'inHg' then return 'inHg', 1 / 3386.389 end
    return 'kPa', 0.001
  end,
  density = function() -- kg/m3
    if imperial() then return 'lb/ft3', 0.0624279606 end
    return 'kg/m3', 1
  end,
  arealLoad = function() -- kg/m2
    if imperial() then return 'lb/ft2', 0.204816144 end
    return 'kg/m2', 1
  end
}
M.kinds = kinds

function M.label(kind)
  local label = kinds[kind]()
  return label
end

function M.factor(kind)
  local _, factor = kinds[kind]()
  return factor
end

-- SI -> display number.
function M.value(kind, si) return si * M.factor(kind) end
-- Display number -> SI.
function M.toSI(kind, display) return display / M.factor(kind) end

-- True when the display unit differs from the SI unit the engine stores
-- (m/s, m, kg/m3), so the parameter editor can show a converted hint.
function M.differsFromEngine(kind)
  if kind == 'speed' or kind == 'shortLength' then return true end
  return M.factor(kind) ~= 1
end

return M
