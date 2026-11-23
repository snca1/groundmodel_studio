-- Assigns groundmodels to the level's terrain materials, the same way the World
-- Editor's Terrain Material Library does: the change is undoable (Ctrl+Z), kept
-- in sync with the terrain editor, and written to the material file when the
-- level is saved.
local M = {}
local actionName = 'GroundmodelStudio_AssignTerrainGroundmodel'
M.onChange = nil -- optional callback after an assignment, undo or redo

-- Level terrain materials: {id, name, internalName, groundmodelName, fileName}, sorted by name.
function M.list()
  local result = {}
  if not scenetree then return result end
  local ok, names = pcall(scenetree.findClassObjects, 'TerrainMaterial')
  if not ok or type(names) ~= 'table' then return result end
  for _, objectName in ipairs(names) do
    local object = scenetree.findObject(objectName)
    if object then
      local internal = object.internalName
      result[#result + 1] = {
        id = object:getId(),
        name = (internal and internal ~= '') and internal or objectName,
        groundmodelName = object:getGroundmodelName() or '',
        fileName = object:getFileName() or ''
      }
    end
  end
  table.sort(result, function(a, b) return a.name:lower() < b.name:lower() end)
  return result
end

local function apply(objectId, name)
  local object = scenetree.findObjectById(objectId)
  if not object then return false end
  object:setGroundmodelName(name)
  local terrainEditor = editor_terrainEditor
  if terrainEditor and terrainEditor.getMaterialsInJson then
    for _, proxy in pairs(terrainEditor.getMaterialsInJson() or {}) do
      if proxy.material and proxy.material:getId() == objectId then proxy.groundmodelName = name end
    end
  end
  local fileName = object:getFileName()
  if scenetree.terrEd_PersistMan and fileName and fileName ~= '' then
    scenetree.terrEd_PersistMan:setDirty(object, fileName)
  end
  if terrainEditor and terrainEditor.setMaterialsDirty then terrainEditor.setMaterialsDirty()
  elseif editor and editor.setDirty then editor.setDirty() end
  -- Physics read the terrain's groundmodel through collision data.
  if be and be.reloadCollision then pcall(function() be:reloadCollision() end) end
  if M.onChange then M.onChange() end
  return true
end

local function undo(data) apply(data.objectId, data.oldValue) end
local function redo(data) apply(data.objectId, data.newValue) end

-- Returns true, or false plus a reason.
function M.assign(objectId, name)
  local object = scenetree and scenetree.findObjectById(objectId)
  if not object then return false, 'That terrain material no longer exists. Rescan and try again.' end
  if type(name) ~= 'string' or name == '' then return false, 'Choose a groundmodel to assign.' end
  local old = object:getGroundmodelName() or ''
  if old:upper() == name:upper() then return false, 'It already uses ' .. name .. '.' end
  local data = {objectId = objectId, oldValue = old, newValue = name}
  if editor and editor.history and editor.history.commitAction then
    editor.history:commitAction(actionName, data, undo, redo) -- runs redo now
  else
    redo(data)
  end
  return true
end

-- Whether level saving will write terrain materials (the terrain editor saves them on level save).
function M.savesWithLevel()
  return scenetree ~= nil and scenetree.terrEd_PersistMan ~= nil
end

return M
