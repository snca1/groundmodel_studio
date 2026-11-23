-- Finds which groundmodels the current level references and whether each one is
-- defined by the level (custom) or only by the base game (OEM).
local M = {}

local function lower(value) return (tostring(value or ''):gsub('\\', '/'):lower()) end

-- Reads references from the loaded scene. Each result is {name, kind, owner}.
-- Terrain materials always belong to the level. Other materials count when
-- their definition file is inside the level folder, so vehicle and shared
-- art materials do not crowd the list.
function M.scan(levelPath)
  local refs = {}
  if not scenetree or not levelPath then return refs end
  local prefix = lower(levelPath)
  local function each(className, callback)
    local ok, names = pcall(scenetree.findClassObjects, className)
    if not ok or type(names) ~= 'table' then return end
    for _, objectName in ipairs(names) do
      local object = scenetree.findObject(objectName)
      if object then pcall(callback, object, objectName) end
    end
  end
  each('TerrainMaterial', function(object, objectName)
    local name = object:getField('groundmodelName', 0)
    if type(name) == 'string' and name ~= '' then
      local label = object.internalName
      refs[#refs + 1] = {name = name, kind = 'Terrain material', owner = (label and label ~= '') and label or objectName}
    end
  end)
  each('Material', function(object, objectName)
    local name = object:getField('groundType', 0)
    if type(name) ~= 'string' or name == '' then return end
    local file = lower(object:getFileName())
    if file:sub(1, 1) ~= '/' then file = '/' .. file end
    if file:sub(1, #prefix) == prefix then
      refs[#refs + 1] = {name = name, kind = 'Material', owner = objectName}
    end
  end)
  return refs
end

local function aliasesOf(data)
  return type(data) == 'table' and type(data.aliases) == 'table' and data.aliases or {}
end

-- Pure: resolves references against a storage session. Level definitions win
-- over base-game presets, matching how level groundmodels override them.
-- Returns {custom = {[file] = {[name] = users}}, builtIn = {[name] = users},
-- missing = {[NAME] = users}}. users is a list of refs, each with a `via`
-- field when the reference matched an alias.
function M.resolve(session, refs)
  local result = {custom = {}, builtIn = {}, missing = {}}
  if not session then return result end
  local levelNames, presetNames = {}, {}
  for _, file in ipairs(session.files or {}) do
    for name, data in pairs(file.data or {}) do
      if type(name) == 'string' then
        levelNames[name:upper()] = {file = file, name = name}
        for _, alias in pairs(aliasesOf(data)) do
          if type(alias) == 'string' and not levelNames[alias:upper()] then
            levelNames[alias:upper()] = {file = file, name = name, alias = true}
          end
        end
      end
    end
  end
  for name, data in pairs(session.presets or {}) do
    if type(name) == 'string' then
      presetNames[name:upper()] = {name = name}
      for _, alias in pairs(aliasesOf(data)) do
        if type(alias) == 'string' and not presetNames[alias:upper()] then
          presetNames[alias:upper()] = {name = name, alias = true}
        end
      end
    end
  end
  local function add(bucket, key, ref, match)
    bucket[key] = bucket[key] or {}
    local user = {name = ref.name, kind = ref.kind, owner = ref.owner}
    if match and match.alias then user.via = ref.name end
    bucket[key][#bucket[key] + 1] = user
  end
  for _, ref in ipairs(refs or {}) do
    local key = tostring(ref.name):upper()
    local level, preset = levelNames[key], presetNames[key]
    if level then
      result.custom[level.file] = result.custom[level.file] or {}
      add(result.custom[level.file], level.name, ref, level)
    elseif preset then
      add(result.builtIn, preset.name, ref, preset)
    else
      add(result.missing, key, ref)
    end
  end
  return result
end

-- One line per user, for tooltips and the properties panel.
function M.describe(users)
  local lines = {}
  for _, user in ipairs(users or {}) do
    lines[#lines + 1] = user.kind .. ': ' .. tostring(user.owner) .. (user.via and (' (via alias ' .. user.via .. ')') or '')
  end
  table.sort(lines)
  return lines
end

return M
