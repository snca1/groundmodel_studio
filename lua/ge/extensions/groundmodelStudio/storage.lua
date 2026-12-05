-- Level-local ground model persistence. No files in the game installation are modified.
local M = {}
local model = require('ge/extensions/groundmodelStudio/model')

local function normalizeLevel(value)
  if type(value) ~= 'string' then return nil end
  value = value:gsub('\\', '/')
  local name = value:match('^/?levels/([^/]+)/')
  if not name or name == '.' or name == '..' or name:find('[%c:]') then return nil end
  return '/levels/' .. name .. '/'
end

function M.levelPath()
  return normalizeLevel(getMissionFilename and getMissionFilename())
end

local function safePath(levelPath, filePath)
  if type(filePath) ~= 'string' or filePath:find('[%c\\:]') then return false end
  local prefix = levelPath .. 'groundModels/'
  if filePath:sub(1, #prefix):lower() ~= prefix:lower() then return false end
  if filePath:sub(-5):lower() ~= '.json' then return false end
  for part in filePath:gmatch('[^/]+') do
    if part == '.' or part == '..' then return false end
  end
  return not filePath:find('//', 1, true)
end

local function readDocument(filePath)
  local ok, content = pcall(readFile, filePath)
  if not ok or content == nil then return nil, nil, 'Cannot read ' .. filePath end
  local decoded, data = pcall(jsonDecode, content, filePath)
  if not decoded or type(data) ~= 'table' then
    return nil, content, 'Invalid ground model JSON: ' .. filePath
  end
  return data, content
end

-- The game's pretty writer uses fixed decimal places. Preserve tiny values and
-- full double precision with %.17g, while reusing its JSON string escaping.
local function encodeDocument(value, depth)
  depth = depth or 0
  if type(value) == 'number' then
    if value ~= value or value == math.huge or value == -math.huge then error('Non-finite JSON number') end
    return string.format('%.17g', value)
  elseif type(value) == 'string' then
    return jsonEncode(value):gsub('[%z\1-\31]', function(c) return string.format('\\u%04x', c:byte()) end)
  elseif type(value) == 'boolean' then
    return tostring(value)
  elseif type(value) ~= 'table' then
    error('Unsupported JSON value: ' .. type(value))
  end
  local count, array = 0, true
  for key in pairs(value) do
    count = count + 1
    if type(key) ~= 'number' or key < 1 or key % 1 ~= 0 then array = false end
  end
  if count == 0 then return '{}' end
  array = array and count == #value
  local parts, indent = {}, string.rep('  ', depth + 1)
  if array then
    for i = 1, #value do parts[#parts + 1] = indent .. encodeDocument(value[i], depth + 1) end
  else
    local keys = {}
    for key in pairs(value) do
      if type(key) ~= 'string' then error('Non-string JSON object key') end
      keys[#keys + 1] = key
    end
    table.sort(keys)
    for _, key in ipairs(keys) do
      parts[#parts + 1] = indent .. encodeDocument(key) .. ': ' .. encodeDocument(value[key], depth + 1)
    end
  end
  return (array and '[\n' or '{\n') .. table.concat(parts, ',\n') .. '\n' .. string.rep('  ', depth) .. (array and ']' or '}')
end

-- BeamNG's native JSON decoder can move a decimal by an ULP (observed for
-- 0.59999999999999998). Limit tolerance to decoding verification; draft edits
-- and external-file comparisons remain exact. Never accept underflow to zero.
local function roundTripEqual(a, b, seen)
  if a == b then return true end
  if type(a) == 'number' and type(b) == 'number' then
    if a == 0 or b == 0 or a ~= a or b ~= b or math.abs(a) == math.huge or math.abs(b) == math.huge then return false end
    return math.abs(a - b) <= 8.881784197001252e-16 * math.max(math.abs(a), math.abs(b))
  end
  if type(a) ~= 'table' or type(b) ~= 'table' then return false end
  seen = seen or {}
  if seen[a] then return seen[a] == b end
  seen[a] = b
  for key, value in pairs(a) do if not roundTripEqual(value, b[key], seen) then return false end end
  for key in pairs(b) do if a[key] == nil then return false end end
  return true
end

function M.load(levelPath)
  levelPath = normalizeLevel(levelPath or M.levelPath())
  local session = {levelPath = levelPath, files = {}, presets = {}, errors = {}}
  local presetData, _, presetError = readDocument('/art/groundmodels.json')
  if presetData then session.presets = presetData else session.errors[#session.errors + 1] = presetError end
  if not levelPath then
    session.errors[#session.errors + 1] = 'Open a named level before editing ground models.'
    return session
  end
  session.defaultPath = levelPath .. 'groundModels/groundmodelStudio.json'
  -- Levels edited before the rename keep their models in the old file name.
  local legacyPath = levelPath .. 'groundModels/groundModelsEditor.json'
  if not FS:fileExists(session.defaultPath) and FS:fileExists(legacyPath) then session.defaultPath = legacyPath end
  local ok, paths = pcall(function() return FS:findFiles(levelPath .. 'groundModels/', '*.json', -1, true, false) end)
  if not ok or type(paths) ~= 'table' then
    session.errors[#session.errors + 1] = 'Could not list the level groundModels folder.'
    return session
  end
  local seen = {}
  paths[#paths + 1] = session.defaultPath
  table.sort(paths)
  for _, filePath in ipairs(paths) do
    if filePath:sub(1, 1) ~= '/' then filePath = '/' .. filePath end
    if not seen[filePath:lower()] and safePath(levelPath, filePath) then
      seen[filePath:lower()] = true
      local exists = FS:fileExists(filePath)
      local data, sourceText, err = {}, nil, nil
      if exists then data, sourceText, err = readDocument(filePath) end
      if err then
        session.errors[#session.errors + 1] = err
      else
        session.files[#session.files + 1] = {
          path = filePath, data = data, original = model.clone(data), exists = exists, sourceText = sourceText
        }
      end
    end
  end
  return session
end

-- Groundmodels defined by other installed levels: every level the game has
-- mounted (base game, the user folder's levels and maps from active mods) with
-- groundModels JSON files. Read only. Returns a list sorted by level name of
-- {levelPath, name, files = {{path, data, level}}}, plus any read errors.
function M.levelSources(exceptLevel)
  local sources, errors, seen = {}, {}, {}
  exceptLevel = normalizeLevel(exceptLevel)
  local ok, dirs = pcall(function() return FS:findFiles('/levels/', '*', 0, false, true) end)
  if not ok or type(dirs) ~= 'table' then return sources, {'Could not list the installed levels.'} end
  for _, dir in ipairs(dirs) do
    local name = tostring(dir):gsub('\\', '/'):gsub('/+$', ''):match('([^/]+)$')
    local levelPath = name and normalizeLevel('/levels/' .. name .. '/')
    if levelPath and not seen[levelPath:lower()] and levelPath:lower() ~= (exceptLevel or ''):lower() then
      seen[levelPath:lower()] = true
      local listed, paths = pcall(function() return FS:findFiles(levelPath .. 'groundModels/', '*.json', -1, true, false) end)
      local files = {}
      if listed and type(paths) == 'table' then
        table.sort(paths, function(a, b) return a:lower() < b:lower() end)
        for _, filePath in ipairs(paths) do
          if filePath:sub(1, 1) ~= '/' then filePath = '/' .. filePath end
          local data, _, err = readDocument(filePath)
          if err then errors[#errors + 1] = err
          elseif next(data) then files[#files + 1] = {path = filePath, data = data, level = name} end
        end
      end
      if #files > 0 then sources[#sources + 1] = {levelPath = levelPath, name = name, files = files} end
    end
  end
  table.sort(sources, function(a, b) return a.name:lower() < b.name:lower() end)
  return sources, errors
end

function M.isDirty(session)
  for _, file in ipairs(session and session.files or {}) do
    if not model.equal(file.data, file.original) then return true end
  end
  return false
end

local function preflight(session)
  if not session or not session.levelPath or session.levelPath ~= M.levelPath() then
    return nil, 'The active level changed. Reopen or reload the Groundmodel Studio.'
  end
  if session.errors and #session.errors > 0 then return nil, table.concat(session.errors, '\n') end
  local changed, seenPaths, owners = {}, {}, {}
  for _, file in ipairs(session.files) do
    if not safePath(session.levelPath, file.path) or seenPaths[file.path:lower()] then
      return nil, 'Invalid or duplicate level ground model path: ' .. tostring(file.path)
    end
    seenPaths[file.path:lower()] = true
    local errors = model.validateDocument(file.data)
    if #errors > 0 then return nil, file.path .. ':\n' .. table.concat(errors, '\n') end
    for name, definition in pairs(file.data) do
      local names = {name}
      for _, alias in ipairs(definition.aliases or {}) do names[#names + 1] = alias end
      for _, candidate in ipairs(names) do
        local key = candidate:upper()
        if owners[key] then
          return nil, 'Name or alias "' .. candidate .. '" occurs in both ' .. owners[key] .. ' and ' .. file.path .. '.'
        end
        owners[key] = file.path
      end
    end
    local exists = FS:fileExists(file.path)
    if exists ~= file.exists then return nil, 'File changed outside this editor: ' .. file.path .. '. Reload before saving.' end
    if exists then
      local ok, content = pcall(readFile, file.path)
      if not ok or content ~= file.sourceText then
        return nil, 'File changed outside this editor: ' .. file.path .. '. Reload before saving.'
      end
    end
    if not model.equal(file.data, file.original) then
      local content = encodeDocument(file.data) .. '\n'
      local decoded = jsonDecode(content, file.path)
      if not roundTripEqual(decoded, file.data) then return nil, 'JSON round-trip validation failed for ' .. file.path end
      changed[#changed + 1] = {file = file, content = content}
    end
  end
  local paths = FS:findFiles(session.levelPath .. 'groundModels/', '*.json', -1, true, false)
  if type(paths) ~= 'table' then return nil, 'Could not check the level groundModels folder for external changes.' end
  for _, filePath in ipairs(paths) do
    if filePath:sub(1, 1) ~= '/' then filePath = '/' .. filePath end
    if not seenPaths[filePath:lower()] then return nil, 'A ground model file was added outside this editor: ' .. filePath .. '. Reload before saving.' end
  end
  return changed
end

function M.save(session)
  local checked, changed, reason = pcall(preflight, session)
  if not checked then return false, 'Could not validate ground models: ' .. tostring(changed) end
  if not changed then return false, reason end
  if #changed == 0 then return true, 'No ground model changes to save.' end

  -- Prepare every backup before touching a JSON file. The .bak suffix is ignored by the game loader.
  for _, entry in ipairs(changed) do
    local file = entry.file
    local parent = file.path:match('^(.*)/[^/]+$')
    local made, result = pcall(function() return FS:directoryCreate(parent, true) end)
    if not made then return false, 'Could not create ' .. parent .. ': ' .. tostring(result) end
    if file.exists then
      local backup = file.path .. '.bak'
      local wrote, saved = pcall(writeFile, backup, file.sourceText)
      local readOk, backupText = pcall(readFile, backup)
      if not wrote or not saved or not readOk or backupText ~= file.sourceText then
        return false, 'Could not verify backup ' .. backup .. '. No ground model JSON files were written.'
      end
    end
  end

  local savedPaths = {}
  for _, entry in ipairs(changed) do
    local file = entry.file
    -- Use the same virtual-filesystem staging/rename pattern as jsonWriteFile.
    local wrote, result = pcall(function()
      local staging = file.path .. '.groundmodelStudio.tmp'
      if not writeFile(staging, entry.content) or readFile(staging) ~= entry.content then return false end
      return FS:renameFile(staging, file.path) == 0
    end)
    local data, content, err = readDocument(file.path)
    if not wrote or not result or err or content ~= entry.content or not roundTripEqual(data, file.data) then
      local partial = #savedPaths > 0 and (' Already saved: ' .. table.concat(savedPaths, ', ') .. '.') or ''
      return false, 'Save or verification failed for ' .. file.path .. '.' .. partial .. ' Review the file and its .bak backup, then reload before retrying.'
    end
    file.original = model.clone(file.data)
    file.sourceText = content
    file.exists = true
    savedPaths[#savedPaths + 1] = file.path
  end
  return true, 'Saved ' .. tostring(#savedPaths) .. ' ground model file(s).'
end

function M.reload()
  if not core_environment or not core_environment.reloadGroundModels or not be then
    return false, 'Ground model reload is unavailable. Reload the level to apply saved changes.'
  end
  local ok, err = pcall(function()
    core_environment.reloadGroundModels()
    be:reloadCollision()
  end)
  if not ok then return false, 'Saved files could not be applied: ' .. tostring(err) end
  return true, 'Ground models and collision reloaded.'
end

return M
