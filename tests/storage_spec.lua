-- Run from the repository root with Lua 5.1/LuaJIT.
package.path = './lua/?.lua;' .. package.path
local model = require('ge/extensions/groundmodelStudio/model')
local storage = require('ge/extensions/groundmodelStudio/storage')
local mission, files, texts, registry, writes, serial, failedWrite, decoderAdjustment, corruptRename
local level = '/levels/test_level/'
local target = level .. 'groundModels/groundmodelStudio.json'
local source = level .. 'groundModels/existing.json'
-- The game supplies these; standalone runners may inject a standard JSON codec.
local decodeJSON = assert(jsonDecode, 'The test runner must provide jsonDecode.')
assert(jsonEncode, 'The test runner must provide jsonEncode.')

local function fixture(path, data, text)
  serial = serial + 1
  local token = text or ('fixture:' .. serial)
  files[path] = model.clone(data)
  texts[path] = token
  registry[token] = model.clone(data)
end

local function reset()
  mission = level .. 'main.level.json'
  files, texts, registry, writes, serial, failedWrite = {}, {}, {}, {}, 0, nil
  decoderAdjustment, corruptRename = nil, false
  fixture('/art/groundmodels.json', {ASPHALT = {staticFrictionCoefficient = 1}})
end

getMissionFilename = function() return mission end
readFile = function(path) return texts[path] end
jsonDecode = function(text)
  if registry[text] then return model.clone(registry[text]) end
  local ok, decoded = pcall(decodeJSON, text)
  if ok then
    local function adjust(value)
      if type(value) == 'table' then
        for key, child in pairs(value) do value[key] = adjust(child) end
      elseif type(value) == 'number' and decoderAdjustment then return decoderAdjustment(value) end
      return value
    end
    return adjust(decoded)
  end
end
writeFile = function(path, text)
  texts[path] = text
  writes[#writes + 1] = path
  return true
end
FS = {
  fileExists = function(_, path) return texts[path] ~= nil end,
  directoryCreate = function() return 0 end,
  renameFile = function(_, from, to)
    writes[#writes + 1] = to
    if to == failedWrite then return 1 end
    texts[to], texts[from] = texts[from], nil
    if corruptRename then texts[to] = texts[to] .. ' ' end
    files[to] = jsonDecode(texts[to])
    return 0
  end,
  findFiles = function(_, prefix, _, _, _, directories)
    local result = {}
    if directories then
      -- Immediate subfolders of prefix, as the game lists level folders.
      local seen = {}
      for path in pairs(texts) do
        local name = path:sub(1, #prefix) == prefix and path:sub(#prefix + 1):match('^([^/]+)/')
        if name and not seen[name] then seen[name] = true; result[#result + 1] = prefix .. name end
      end
      return result
    end
    for path in pairs(texts) do
      -- The game's filesystem matches folder names case-insensitively (maps ship groundmodels/ too).
      if path:sub(1, #prefix):lower() == prefix:lower() and path:sub(-5) == '.json' then result[#result + 1] = path end
    end
    return result
  end
}

local function getFile(session, path)
  for _, file in ipairs(session.files) do if file.path == path then return file end end
  error('Missing test file ' .. path)
end

local cases = 0
local function test(name, fn)
  reset()
  fn()
  cases = cases + 1
  print('PASS storage: ' .. name)
end

test('load discovers sources and offers a level-local target', function()
  fixture(source, {MUD = {defaultDepth = 0.2, futureField = {value = 4}}})
  local session = storage.load()
  assert(session.levelPath == level and #session.files == 2 and #session.errors == 0)
  assert(not getFile(session, target).exists)
  assert(session.presets.ASPHALT.staticFrictionCoefficient == 1)
  assert(getFile(session, source).data.MUD.futureField.value == 4)
end)

test('levels from before the rename keep saving to their existing file', function()
  local legacy = level .. 'groundModels/groundModelsEditor.json'
  fixture(legacy, {OLD = {strength = 1}})
  local session = storage.load()
  assert(session.defaultPath == legacy, session.defaultPath)
  assert(#session.files == 1 and getFile(session, legacy).data.OLD, 'no second, empty file is offered')
  fixture(target, {})
  assert(storage.load().defaultPath == target, 'the new file wins once it exists')
end)

test('save writes only changed data, keeps unknown fields and makes a backup', function()
  fixture(source, {MUD = {defaultDepth = 0.2, futureField = {value = 4}}}, 'original source')
  local session = storage.load()
  getFile(session, source).data.MUD.defaultDepth = 0.4
  assert(storage.isDirty(session))
  local ok, err = storage.save(session)
  assert(ok, err)
  assert(files[source].MUD.defaultDepth == 0.4 and files[source].MUD.futureField.value == 4)
  assert(texts[source .. '.bak'] == 'original source' and texts[target] == nil)
  assert(not storage.isDirty(session))
  assert(#writes == 3)
end)

test('very small numbers and full precision survive JSON output', function()
  local session = storage.load()
  getFile(session, target).data.PRECISE = {defaultDepth = 1e-20, staticFrictionCoefficient = 1.2345678901234567}
  local ok, err = storage.save(session)
  assert(ok, err)
  assert(files[target].PRECISE.defaultDepth == 1e-20)
  assert(files[target].PRECISE.staticFrictionCoefficient == 1.2345678901234567)
end)

test('native decoder ULP drift is accepted without changing serialized precision', function()
  local session = storage.load()
  getFile(session, target).data.SAND_CUSTOM = {staticFrictionCoefficient = 0.6}
  decoderAdjustment = function(value) return value == 0.6 and value + 1.1102230246251565e-16 or value end
  local ok, err = storage.save(session)
  assert(ok, err)
  assert(texts[target]:find('0.59999999999999998', 1, true))
  assert(not storage.isDirty(session))
end)

test('material numeric changes and underflow remain blocked', function()
  local session = storage.load()
  getFile(session, target).data.SAND_CUSTOM = {staticFrictionCoefficient = 0.6}
  decoderAdjustment = function(value) return value == 0.6 and 0.7 or value end
  assert(not storage.save(session) and #writes == 0)
  getFile(session, target).data = {TINY = {defaultDepth = 1e-20}}
  decoderAdjustment = function(value) return value == 1e-20 and 0 or value end
  assert(not storage.save(session) and #writes == 0)
end)

test('readback verifies exact bytes in addition to decoded parameters', function()
  local session = storage.load()
  getFile(session, target).data.MUD = {defaultDepth = 0.4}
  corruptRename = true
  local ok, err = storage.save(session)
  assert(not ok and err:find('verification failed'))
end)

test('external edits are detected before any writes', function()
  fixture(source, {MUD = {defaultDepth = 0.2}})
  local session = storage.load()
  getFile(session, source).data.MUD.defaultDepth = 0.4
  fixture(source, {MUD = {defaultDepth = 0.6}})
  local ok, err = storage.save(session)
  assert(not ok and err:find('outside this editor') and #writes == 0)
  assert(files[source].MUD.defaultDepth == 0.6)
end)

test('new external target does not get overwritten', function()
  local session = storage.load()
  getFile(session, target).data.MUD = {defaultDepth = 0.4}
  fixture(target, {SAND = {defaultDepth = 0.1}})
  assert(not storage.save(session) and #writes == 0)
end)

test('new or changed untouched sources block writes too', function()
  fixture(source, {MUD = {defaultDepth = 0.2}})
  local session = storage.load()
  getFile(session, target).data.SAND = {defaultDepth = 0.4}
  fixture(source, {MUD = {defaultDepth = 0.6}})
  assert(not storage.save(session) and #writes == 0)
  session = storage.load()
  getFile(session, target).data.SAND = {defaultDepth = 0.4}
  fixture(level .. 'groundModels/newExternal.json', {GRASS = {defaultDepth = 0.1}})
  local ok, err = storage.save(session)
  assert(not ok and err:find('added outside this editor') and #writes == 0)
end)

test('level changes and unsafe paths block writes', function()
  local session = storage.load()
  getFile(session, target).data.MUD = {defaultDepth = 0.4}
  mission = '/levels/different/main.level.json'
  assert(not storage.save(session))
  mission = level .. 'main.level.json'
  getFile(session, target).path = level .. 'groundModels/../../other.json'
  assert(not storage.save(session) and #writes == 0)
end)

test('all documents are validated before any file is written', function()
  fixture(source, {MUD = {defaultDepth = 0.2}})
  local session = storage.load()
  getFile(session, source).data.MUD.defaultDepth = 0.4
  getFile(session, target).data.BAD = {staticFrictionCoefficient = 'invalid'}
  assert(not storage.save(session) and #writes == 0)
end)

test('cross-file model and alias collisions are rejected', function()
  fixture(source, {MUD = {aliases = {'SOFT'}}})
  local session = storage.load()
  getFile(session, target).data.soft = {defaultDepth = 0.4}
  local ok, err = storage.save(session)
  assert(not ok and err:find('occurs in both') and #writes == 0)
end)

test('empty source remains as an empty override instead of resurfacing packed content', function()
  fixture(source, {MUD = {defaultDepth = 0.2}})
  local session = storage.load()
  getFile(session, source).data = {}
  assert(storage.save(session))
  assert(texts[source] and next(files[source]) == nil)
end)

test('partial write failures are reported and successful files stay synchronized', function()
  fixture(source, {MUD = {defaultDepth = 0.2}})
  local session = storage.load()
  getFile(session, source).data.MUD.defaultDepth = 0.4
  getFile(session, target).data.SAND = {defaultDepth = 0.5}
  failedWrite = target
  local ok, err = storage.save(session)
  assert(not ok and err:find('Already saved:') and err:find(target, 1, true))
  assert(model.equal(getFile(session, source).original, getFile(session, source).data))
  assert(storage.isDirty(session))
end)

test('invalid source JSON blocks saving and remains intact', function()
  texts[source] = 'unparseable'
  local session = storage.load()
  assert(#session.errors == 1)
  getFile(session, target).data.MUD = {defaultDepth = 0.4}
  assert(not storage.save(session) and #writes == 0 and texts[source] == 'unparseable')
end)

test('other installed levels are offered read only as groundmodel sources', function()
  fixture(source, {MINE = {strength = 1}})
  fixture('/levels/glamis/groundmodels/groundmodels.json', {DUNE_SAND = {defaultDepth = 0.3}, SAND = {strength = 0.9}})
  fixture('/levels/glamis/groundmodels/extra.json', {HARDPACK = {strength = 1}})
  fixture('/levels/empty_map/groundModels/nothing.json', {})
  texts['/levels/broken_map/groundModels/bad.json'] = 'unparseable'
  fixture('/levels/no_models/main.level.json', {})
  local found, errors = storage.levelSources(level)
  assert(#found == 1 and found[1].name == 'glamis' and found[1].levelPath == '/levels/glamis/', 'only levels with models, not the current one')
  assert(#found[1].files == 2 and found[1].files[1].path == '/levels/glamis/groundmodels/extra.json', 'files sorted by path')
  assert(found[1].files[2].data.DUNE_SAND.defaultDepth == 0.3 and found[1].files[2].level == 'glamis')
  assert(#errors == 1 and errors[1]:find('broken_map', 1, true), 'unreadable files are reported')
  local all = storage.levelSources()
  assert(#all == 2 and all[2].name == 'test_level', 'without a current level every level is listed')
  assert(#writes == 0, 'scanning never writes')
end)

test('reload uses environment and collision APIs', function()
  local environmentReloaded, collisionReloaded = false, false
  core_environment = {reloadGroundModels = function() environmentReloaded = true end}
  be = {reloadCollision = function() collisionReloaded = true end}
  assert(storage.reload())
  assert(environmentReloaded and collisionReloaded)
end)

print('Passed ' .. cases .. ' storage tests.')
