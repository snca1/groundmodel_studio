-- Development-only helper. Copy to the user folder's /temp/gme_reload.lua,
-- then run dofile('/temp/gme_reload.lua') in the GE Lua console.
-- Preserves drafts and avoids reloading the current level or other extensions.
local name = 'editor_groundModelsEditor'
local previous = extensions[name] and extensions[name].onSerialize()
package.loaded['ge/extensions/groundModelsEditor/model'] = nil
package.loaded['ge/extensions/groundModelsEditor/storage'] = nil
extensions.reload(name)
local extension = assert(extensions[name], 'Ground Models Editor did not load')
extension.onDeserialized(previous)
-- The window and menu are already registered in an active editor session.
-- Registering them again would add a duplicate Window menu entry.
extension.open()
log('I', 'groundModelsEditor', 'Development reload complete')
