-- Development-only helper. Copy to the user folder's /temp/gms_reload.lua,
-- then run dofile('/temp/gms_reload.lua') in the GE Lua console.
-- Preserves drafts and avoids reloading the current level or other extensions.
local name = 'editor_groundmodelStudio'
local previous = extensions[name] and extensions[name].onSerialize()
for _, module in ipairs({'model', 'storage', 'usage', 'behavior', 'graphs', 'terrain', 'units'}) do
  package.loaded['ge/extensions/groundmodelStudio/' .. module] = nil
end
extensions.reload(name)
local extension = assert(extensions[name], 'Groundmodel Studio did not load')
extension.onDeserialized(previous)
-- The window and menu are already registered in an active editor session.
-- Registering them again would add a duplicate Window menu entry.
extension.open()
log('I', 'groundmodelStudio', 'Development reload complete')
