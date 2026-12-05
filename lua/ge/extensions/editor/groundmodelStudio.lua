-- Groundmodel Studio: level-local authoring for the BeamNG World Editor.
local M = {}
local im = ui_imgui
local ffi = require('ffi')
local model = require('ge/extensions/groundmodelStudio/model')
local storage = require('ge/extensions/groundmodelStudio/storage')
local usage = require('ge/extensions/groundmodelStudio/usage')
local graphs = require('ge/extensions/groundmodelStudio/graphs')
local units = require('ge/extensions/groundmodelStudio/units')
local windowName = 'groundmodelStudio'
local builtInDialogName = 'Save built-in groundmodel as custom'
local pasteDialogName = 'Paste groundmodels'
local graphsWindowName = 'groundmodelStudioGraphs'
local sessions = {}
local session, selection, widgets
local mode = 'level'
local filter = im.ArrayChar(256)
local onlyUsed = im.BoolPtr(false)
local usageRefs, usageLevel = {}, nil
local resolved = {custom = {}, builtIn = {}, missing = {}}
-- Groundmodels from other installed levels (read only), scanned on demand.
-- sourceKey is the chosen level's path; nil shows the base-game presets.
local sources, sourceErrors, sourcesLevel, sourceKey = nil, {}, nil, nil
local terrain = require('ge/extensions/groundmodelStudio/terrain')
-- Rescan usage on the next frame after an assignment, undo or redo.
terrain.onChange = function() usageLevel = nil end
local message, messageError = '', false
local dialog, pendingDialog
local particles = {}
local rawBuffer
local rawError

local function text(value) im.TextUnformatted(tostring(value or '')) end
local function wrapped(value) im.TextWrapped('%s', tostring(value or '')) end
local function status(value, isError) message, messageError = value or '', isError or false end
local function tooltip(value)
  if value and im.IsItemHovered() then
    im.BeginTooltip()
    im.PushTextWrapPos(420)
    im.TextUnformatted(value)
    im.PopTextWrapPos()
    im.EndTooltip()
  end
end
local function changedFile(file) return not model.equal(file.data, file.original) end
local function aliasesOf(data)
  return type(data) == 'table' and type(data.aliases) == 'table' and data.aliases or {}
end
-- builtIn: a base-game model listed under Level models. It is edited in a
-- scratch copy; the first change asks for a name to save it as a custom model.
local function selectEntry(file, name, preset, builtIn)
  selection = {file = file, name = name, preset = preset, builtIn = builtIn or false}
  widgets, rawBuffer, rawError = nil, nil, nil
end
local function clearSelection() selection, widgets, rawBuffer, rawError = nil, nil, nil, nil end
local function resetScratch()
  if selection then selection.scratch, selection.baseline = nil, nil end
  widgets, rawBuffer, rawError = nil, nil, nil
end
-- A model from another level: a preset entry whose file is that level's (read-only) file.
local function fromOtherLevel() return selection and selection.preset and selection.file ~= nil end
local function selectedData()
  if not selection or not session then return nil end
  if fromOtherLevel() then return selection.file.data[selection.name] end
  if selection.preset then
    local preset = session.presets[selection.name]
    if selection.builtIn and type(preset) == 'table' then
      if not selection.scratch then
        selection.scratch = model.fromPreset(preset, true)
        selection.baseline = model.clone(selection.scratch)
      end
      return selection.scratch
    end
    return preset
  end
  return selection.file and selection.file.data[selection.name]
end
local function usersOf(file, name, preset)
  if preset then return resolved.builtIn[name] or {} end
  return resolved.custom[file] and resolved.custom[file][name] or {}
end
local function scanUsage()
  usageRefs = session and usage.scan(session.levelPath) or {}
  usageLevel = session and session.levelPath
end
local function scanSources()
  sources, sourceErrors = storage.levelSources(session and session.levelPath)
  sourcesLevel = session and session.levelPath
end
local function ensureSources()
  if not sources or sourcesLevel ~= (session and session.levelPath) then scanSources() end
  return sources
end
local function currentSource()
  if not sourceKey then return nil end
  for _, source in ipairs(ensureSources()) do
    if source.levelPath == sourceKey then return source end
  end
  sourceKey = nil
end
local function sourceCount(source)
  local count = 0
  for _, file in ipairs(source.files) do
    for name, data in pairs(file.data) do
      if type(name) == 'string' and type(data) == 'table' then count = count + 1 end
    end
  end
  return count
end
local function defaultFile()
  for _, file in ipairs(session.files) do
    if file.path == session.defaultPath then return file end
  end
  return session.files[1]
end
local function syncLevel()
  local level = storage.levelPath()
  if not level then session = nil; dialog, pendingDialog = nil, nil; clearSelection(); return end
  if not session or session.levelPath ~= level then
    if not sessions[level] then sessions[level] = storage.load(level) end
    session = sessions[level]
    dialog, pendingDialog = nil, nil
    clearSelection()
    status('')
  end
  if usageLevel ~= session.levelPath then scanUsage() end
end
local function refresh()
  if not session then return end
  local level = session.levelPath
  sessions[level] = storage.load(level)
  session = sessions[level]
  clearSelection()
  scanUsage()
  status('Loaded groundmodels from disk.')
end
local function nameAvailable(name, exceptFile, exceptName)
  local valid, err = model.validateName(name)
  if not valid then return false, err end
  local upper = name:upper()
  for _, file in ipairs(session.files) do
    for key, value in pairs(file.data) do
      if not (file == exceptFile and key == exceptName) then
        if tostring(key):upper() == upper then return false, 'A level model already uses this name: ' .. tostring(key) end
        for _, alias in pairs(aliasesOf(value)) do
          if type(alias) == 'string' and alias:upper() == upper then
            return false, 'This name is already an alias of ' .. tostring(key)
          end
        end
      end
    end
  end
  return true
end
local function suggestedName(base)
  base = (base or 'NEW_SURFACE'):gsub('[^%w_%-]', '_'):sub(1, 24)
  local name, suffix = base, 1
  while not nameAvailable(name) do
    suffix = suffix + 1
    name = base .. '_' .. suffix
  end
  return name
end
local function openDialog(kind, values)
  dialog = values or {}
  dialog.kind = kind
  dialog.error = nil
  pendingDialog = true
end
local function createDialog(source, base)
  openDialog('Create groundmodel', {
    source = source and model.clone(source) or model.defaults(),
    name = im.ArrayChar(128, suggestedName(base)),
    file = defaultFile()
  })
end
-- Reads groundmodel JSON from the clipboard: a whole file's text, one model's
-- definition, or "NAME": {...} entries copied out of a file.
local function clipboardModels()
  local ok, raw = pcall(function()
    local text = im.GetClipboardText()
    return text ~= nil and ffi.string(text) or ''
  end)
  if not ok or type(raw) ~= 'string' or raw:match('^%s*$') then
    return nil, 'The clipboard is empty. Open the groundmodels JSON file in a text editor, copy its text, then click Paste JSON.'
  end
  local function decode(value)
    local good, decoded = pcall(jsonDecode, value, 'clipboard')
    return good and type(decoded) == 'table' and decoded or nil
  end
  local decoded = decode(raw) or decode('{' .. raw .. '}')
  if not decoded then return nil, 'The clipboard does not hold valid groundmodel JSON. Copy the whole file, or whole "NAME": {...} entries.' end
  return model.pastedModels(decoded)
end
local function pasteDialog()
  local found, err = clipboardModels()
  if not found then status(err, true); return end
  local entries, used = {}, {}
  for _, item in ipairs(found) do
    -- Suggest a free name when the level already uses it (or another pasted model does).
    -- An invalid name is left as is so the dialog explains what to change.
    local name = item.name or 'PASTED_SURFACE'
    if model.validateName(name) and (not nameAvailable(name) or used[name:upper()]) then
      local base, suffix, candidate = name:sub(1, 27), 1, name
      repeat suffix = suffix + 1; candidate = base .. '_' .. suffix
      until suffix >= 999 or (nameAvailable(candidate) and not used[candidate:upper()])
      if suffix < 999 then name = candidate end
    end
    used[name:upper()] = true
    entries[#entries + 1] = {original = item.name, data = item.data, name = im.ArrayChar(128, name), include = im.BoolPtr(true)}
  end
  openDialog(pasteDialogName, {entries = entries, keepAliases = im.BoolPtr(true), file = defaultFile()})
end
-- Problems that block adding a pasted model, and warnings that do not.
local function pasteChecks(entry, name, keepAliases, taken)
  local problems, warnings = {}, {}
  local ok, err = nameAvailable(name)
  if not ok then problems[#problems + 1] = err end
  if taken[name:upper()] then problems[#problems + 1] = 'Another pasted model uses ' .. name .. '.' end
  taken[name:upper()] = true
  if keepAliases then
    for _, alias in ipairs(aliasesOf(entry.data)) do
      if type(alias) == 'string' and alias:upper() ~= name:upper() then
        local free = nameAvailable(alias)
        if not free or taken[alias:upper()] then problems[#problems + 1] = 'Alias ' .. alias .. ' is already used. Untick Keep aliases or rename.' end
        taken[alias:upper()] = true
      end
    end
  end
  for key in pairs(session.presets) do
    if type(key) == 'string' and key:upper() == name:upper() then
      warnings[#warnings + 1] = 'Overrides the base-game ' .. key .. ' in this level.'
    end
  end
  local value = model.clone(entry.data)
  if not keepAliases then value.aliases = {} end
  -- Invalid values can be fixed in the draft afterwards; the name was checked above.
  local _, nameReason = model.validateName(name)
  for _, problem in ipairs(model.validateModel(name, value)) do
    if problem ~= name .. ': ' .. tostring(nameReason) then warnings[#warnings + 1] = problem end
  end
  return problems, warnings
end
local function builtInDialog()
  local aliasesChanged = not model.equal(aliasesOf(selection.scratch), aliasesOf(selection.baseline))
  openDialog(builtInDialogName, {
    builtInName = selection.name,
    source = model.clone(selection.scratch),
    name = im.ArrayChar(128, suggestedName(selection.name .. '_CUSTOM')),
    file = defaultFile(),
    keepAliases = im.BoolPtr(aliasesChanged),
    users = usersOf(nil, selection.name, true)
  })
end
local function drawUsers(users)
  if #users == 0 then
    wrapped('Not referenced by this level\'s terrain materials or level materials.')
    return
  end
  if im.CollapsingHeader1('Used in this level (' .. #users .. ')') then
    for _, line in ipairs(usage.describe(users)) do wrapped(line) end
  end
end
-- How a groundmodel name reads in this tool: custom plain, built-in in parentheses.
local function modelLabel(name)
  if name == '' then return '(none)' end
  local upper = name:upper()
  for _, file in ipairs(session.files) do
    for key, data in pairs(file.data) do
      if type(key) == 'string' and key:upper() == upper then return key end
      for _, alias in pairs(aliasesOf(data)) do
        if type(alias) == 'string' and alias:upper() == upper then return name .. ' -> ' .. key end
      end
    end
  end
  for key, data in pairs(session.presets) do
    if type(key) == 'string' and key:upper() == upper then return '(' .. key .. ')' end
    for _, alias in pairs(aliasesOf(data)) do
      if type(alias) == 'string' and alias:upper() == upper then return name .. ' -> (' .. key .. ')' end
    end
  end
  return name .. ' [not defined]'
end
local function drawTerrainAssign(name, note)
  if not im.CollapsingHeader1('Assign to terrain materials') then return end
  if note then im.TextColored(im.ImVec4(1, 0.75, 0.3, 1), note) end
  local materials = terrain.list()
  if #materials == 0 then wrapped('This level has no terrain materials.'); return end
  for _, material in ipairs(materials) do
    im.PushID1('terrainMaterial_' .. tostring(material.id))
    local current = material.groundmodelName:upper() == name:upper()
    if current then im.BeginDisabled() end
    if im.Button(current and 'Assigned' or 'Assign') then
      local ok, err = terrain.assign(material.id, name)
      if ok then
        status('Terrain material ' .. material.name .. ' now uses ' .. modelLabel(name)
          .. '. Save the level (Ctrl+S) to keep it. Ctrl+Z undoes it.')
      else status(err, true) end
    end
    if current then im.EndDisabled() end
    tooltip(current and 'This terrain material already uses this groundmodel.'
      or ('Set this terrain material\'s Ground Model to ' .. name .. '. Was: ' .. modelLabel(material.groundmodelName)))
    im.SameLine()
    text(material.name .. '   now: ' .. modelLabel(material.groundmodelName))
    im.PopID()
  end
  wrapped('Assignments change the level immediately and are saved with the level. Use Ctrl+Z to undo.')
end
local function saveAll()
  local ok, result = storage.save(session)
  if not ok then status(result, true); return end
  local reloaded, reloadResult = storage.reload()
  status(result .. '\n' .. reloadResult, not reloaded)
end
local function drawFileCombo(label, file)
  local result = file
  if im.BeginCombo(label, file and file.path:match('[^/]+$') or 'Choose a file') then
    for _, item in ipairs(session.files) do
      if im.Selectable1(item.path, item == file) then result = item end
    end
    im.EndCombo()
  end
  return result
end
local function collisionNames()
  particles = {}
  local ok, lib = pcall(require, 'particles')
  if not ok then return end
  for _, item in pairs(lib.getMaterialsParticlesTable() or {}) do
    if type(item) == 'table' and type(item.name) == 'string' then particles[#particles + 1] = item.name end
  end
  table.sort(particles)
end
local function buildWidgets(data)
  widgets = {}
  for _, field in ipairs(model.fields) do
    local value = data[field.key]
    -- The engine still reads this old spelling when the canonical key is absent.
    if value == nil and field.key == 'hydrodynamicFriction' then value = data.hydrodnamicFriction end
    if value == nil then value = field.default end
    if field.kind == 'number' then
      widgets[field.key] = im.DoublePtr(type(value) == 'number' and value or field.default)
    elseif field.kind == 'boolean' or field.kind == 'bool' then
      widgets[field.key] = im.BoolPtr(value == true)
    elseif field.key == 'collisiontype' then
      widgets[field.key] = im.ArrayChar(256, type(value) == 'string' and value or '')
    end
  end
  local aliases = {}
  for _, value in ipairs(aliasesOf(data)) do aliases[#aliases + 1] = tostring(value) end
  local aliasText = table.concat(aliases, '\n')
  widgets.aliases = im.ArrayChar(math.max(8192, #aliasText + 1024), aliasText)
end
local function drawFields(data, readOnly)
  if not widgets then buildWidgets(data) end
  if readOnly then im.BeginDisabled() end
  local group
  for _, field in ipairs(model.fields) do
    if field.key ~= 'aliases' then
      if group ~= field.group then
        group = field.group
        im.Spacing(); im.Separator(); text(group)
      end
      im.PushID1(field.key)
      im.SetNextItemWidth(220)
      local label = field.label or field.key
      if field.kind == 'number' then
        if im.InputDouble(label, widgets[field.key], 0, 0, '%.9g') then
          data[field.key] = widgets[field.key][0]
          rawBuffer = nil
        end
      elseif field.kind == 'boolean' or field.kind == 'bool' then
        if im.Checkbox(label, widgets[field.key]) then data[field.key] = widgets[field.key][0]; rawBuffer = nil end
      elseif field.key == 'collisiontype' then
        if im.InputText(label, widgets[field.key], im.ArraySize(widgets[field.key])) then
          local name = ffi.string(widgets[field.key])
          data[field.key] = name ~= '' and name or 0
          rawBuffer = nil
        end
        tooltip('Particle material name. Leave empty for the engine default (0).')
        im.SameLine()
        im.SetNextItemWidth(110)
        if im.BeginCombo('##particleChoice', 'Choose') then
          if im.Selectable1('(none)', data[field.key] == 0) then
            data[field.key], widgets[field.key], rawBuffer = 0, im.ArrayChar(256), nil
          end
          for _, name in ipairs(particles) do
            if im.Selectable1(name, data[field.key] == name) then
              data[field.key], widgets[field.key], rawBuffer = name, im.ArrayChar(256, name), nil
            end
          end
          im.EndCombo()
        end
      end
      tooltip(model.fieldTooltip(field))
      -- Files store engine units; show the value in the game's display units too.
      if field.unit and field.kind == 'number' and units.differsFromEngine(field.unit) and type(data[field.key]) == 'number' then
        im.SameLine()
        im.TextColored(im.ImVec4(0.6, 0.6, 0.6, 1), string.format('= %.3g %s', units.value(field.unit, data[field.key]), units.label(field.unit)))
      end
      im.PopID()
    end
  end
  im.Spacing(); im.Separator(); text('Aliases')
  if im.InputTextMultiline('##aliases', widgets.aliases, im.ArraySize(widgets.aliases), im.ImVec2(-1, 85)) then
    local aliases = {}
    for value in ffi.string(widgets.aliases):gmatch('[^\r\n,]+') do
      value = value:match('^%s*(.-)%s*$')
      if value ~= '' then aliases[#aliases + 1] = value end
    end
    data.aliases = aliases
    rawBuffer = nil
  end
  tooltip('One alternate material name per line. Commas also separate aliases. Names are case insensitive.')
  if readOnly then im.EndDisabled() end
end
local function drawRaw(data, readOnly)
  if not im.CollapsingHeader1('Advanced: complete JSON definition') then return end
  wrapped('Preserves extra attributes in existing files. Only fields supported by your game version affect physics.')
  if not rawBuffer then
    local encoded = jsonEncodePretty(data)
    rawBuffer = im.ArrayChar(math.max(32768, #encoded + 2048), encoded)
  end
  if readOnly then im.BeginDisabled() end
  im.InputTextMultiline('##definition', rawBuffer, im.ArraySize(rawBuffer), im.ImVec2(-1, 230))
  if im.Button('Use JSON in draft') then
    local ok, decoded = pcall(jsonDecode, ffi.string(rawBuffer))
    local errors = ok and type(decoded) == 'table' and model.validateModel(selection.name, decoded) or {'Invalid JSON object.'}
    if #errors == 0 and selection.builtIn then
      -- Becomes a change to the scratch copy; drawSelection then asks for a name.
      selection.scratch = decoded
      widgets, rawError = nil, nil
    elseif #errors == 0 then
      selection.file.data[selection.name] = decoded
      widgets, rawError = nil, nil
      status('JSON applied to draft. Save & apply to update the level.')
    else rawError = table.concat(errors, '\n') end
  end
  if readOnly then im.EndDisabled() end
  if rawError then wrapped(rawError) end
end
local function drawSelection()
  local data = selectedData()
  if selection and (type(data) ~= 'table' or type(selection.name) ~= 'string') then
    wrapped('This entry has an invalid model name or definition. Remove it or repair the source JSON file and reload.')
    if not selection.preset and im.Button('Delete invalid entry...') then
      openDialog('Delete groundmodel', {name = selection.name, file = selection.file})
    end
    return
  elseif type(data) ~= 'table' then
    wrapped(mode == 'presets' and 'Choose a base-game preset or another level\'s groundmodel to inspect its parameters, then copy it into this level.'
      or 'Select a groundmodel, create a new surface, or use a base-game preset as a starting point.')
    return
  end
  local readOnly = selection.preset and not selection.builtIn
  if selection.builtIn then
    text('(' .. selection.name .. ')   Built-in (OEM) groundmodel')
    wrapped('Defined by the base game in /art/groundmodels.json, so it cannot be changed in place. Edit any value to save your version as a separate custom groundmodel.')
    if im.Button('Save as custom copy...') then builtInDialog() end
    im.SameLine()
    if im.Button('Copy model name') then im.SetClipboardText(selection.name) end
    drawUsers(usersOf(nil, selection.name, true))
  elseif fromOtherLevel() then
    text(selection.name .. '   from ' .. selection.file.level)
    wrapped(selection.file.path)
    wrapped('Defined by another installed level (read only). Copy it into this level to use or edit it. The copy keeps its name unless this level already uses it, and omits its aliases so it does not take over other surfaces.')
    if im.Button('Copy to this level...') then createDialog(model.fromPreset(data), selection.name) end
    tooltip('Creates a draft in this level. Save & apply, then assign it to terrain materials.')
    im.SameLine()
    if im.Button('Copy model name') then im.SetClipboardText(selection.name) end
  elseif selection.preset then
    text(selection.name)
    wrapped('Base-game preset (read only). Copies use a new name and omit the preset aliases to avoid changing other surfaces.')
    if im.Button('Copy preset to level...') then createDialog(model.fromPreset(data), selection.name .. '_CUSTOM') end
    drawUsers(usersOf(nil, selection.name, true))
  else
    text(selection.name .. '   Custom groundmodel')
    wrapped(selection.file.path)
    drawUsers(usersOf(selection.file, selection.name, false))
    if im.Button('Duplicate...') then createDialog(model.fromPreset(data), selection.name .. '_COPY') end
    im.SameLine()
    if im.Button('Rename...') then
      openDialog('Rename groundmodel', {name = im.ArrayChar(128, selection.name), keepAlias = im.BoolPtr(true), oldName = selection.name, file = selection.file})
    end
    im.SameLine()
    if im.Button('Delete...') then openDialog('Delete groundmodel', {name = selection.name, file = selection.file}) end
    if im.BeginCombo('Load preset values', 'Choose a preset or map model...') then
      text('Base game')
      for _, name in ipairs(model.sortedKeys(session.presets)) do
        if type(session.presets[name]) == 'table' and im.Selectable1(name, false) then
          openDialog('Replace parameters', {name = name, sourceData = session.presets[name], targetName = selection.name, file = selection.file})
        end
      end
      for _, source in ipairs(ensureSources()) do
        im.Separator()
        text(source.name)
        im.PushID1('loadFrom_' .. source.levelPath)
        for _, file in ipairs(source.files) do
          im.PushID1(file.path)
          for _, name in ipairs(model.sortedKeys(file.data)) do
            if type(name) == 'string' and type(file.data[name]) == 'table' and im.Selectable1('  ' .. name, false) then
              openDialog('Replace parameters', {name = name .. ' from ' .. source.name, sourceData = file.data[name],
                targetName = selection.name, file = selection.file})
            end
          end
          im.PopID()
        end
        im.PopID()
      end
      im.EndCombo()
    end
    tooltip('Replaces physics parameters with a base-game preset or a model from another installed level; keeps this model name and aliases.')
    if session.presets[selection.name] then wrapped('This level definition overrides the base-game model with the same name.') end
    if im.Button('Copy model name') then im.SetClipboardText(selection.name) end
    tooltip('Use this name in Terrain Material Library > Ground Model, or as a material groundType.')
    local legacyFields = {}
    for _, oldName in ipairs(model.sortedKeys(model.legacyNames)) do
      if data[oldName] ~= nil then legacyFields[#legacyFields + 1] = oldName end
    end
    if #legacyFields > 0 then
      wrapped('Legacy parameter names: ' .. table.concat(legacyFields, ', ') .. '. Correctly spelled values take priority when both exist.')
      if data.flowBehaviourIndex ~= nil and data.flowBehaviorIndex == nil then
        wrapped('Fixing flowBehaviourIndex activates its stored value; the current loader ignores that spelling.')
      end
      if im.Button('Fix legacy spellings in draft') then
        data = model.migrateLegacy(data)
        selection.file.data[selection.name] = data
        widgets, rawBuffer, rawError = nil, nil, nil
        status('Legacy spellings corrected in the draft. Save & apply to update the level.')
      end
    end
  end
  -- Another level's model is not defined here, so its name cannot be assigned until it is copied.
  if not fromOtherLevel() then
    local unsaved = not selection.preset and selection.file.original[selection.name] == nil
    drawTerrainAssign(selection.name, unsaved
      and 'This model is not saved yet. Use Save & apply so the physics can find it after you assign it.' or nil)
  end
  drawFields(data, readOnly)
  if not selection.preset then
    local errors = model.validateModel(selection.name, data)
    if #errors > 0 then
      im.TextColored(im.ImVec4(1, 0.45, 0.35, 1), 'Please fix before saving:')
      for _, err in ipairs(errors) do wrapped(err) end
    end
  end
  drawRaw(data, readOnly)
  if selection and selection.builtIn and not dialog and not model.equal(selection.scratch, selection.baseline) then
    builtInDialog()
  end
end
local function drawList()
  if im.RadioButton1('Level models', mode == 'level') then mode = 'level'; clearSelection() end
  im.SameLine()
  if im.RadioButton1('Presets & maps', mode == 'presets') then mode = 'presets'; clearSelection() end
  tooltip('Browse the base-game presets and the groundmodels of every other installed level, including maps from active mods.')
  local source = mode == 'presets' and currentSource() or nil
  if mode == 'presets' then
    im.SetNextItemWidth(-1)
    if im.BeginCombo('##source', source and (source.name .. ' (' .. sourceCount(source) .. ')') or 'Base game (OEM)') then
      if im.Selectable1('Base game (OEM)', source == nil) then sourceKey = nil; clearSelection() end
      tooltip('/art/groundmodels.json')
      for _, item in ipairs(ensureSources()) do
        if im.Selectable1(item.name .. ' (' .. sourceCount(item) .. ')', item == source) then sourceKey = item.levelPath; clearSelection() end
        tooltip(item.levelPath .. 'groundModels/')
      end
      if #sources == 0 then text('  No other installed level defines groundmodels.') end
      im.EndCombo()
    end
    tooltip('Where to take groundmodels from: the base game, or another installed level. Only maps from active mods are found.')
    if sources and #sourceErrors > 0 then
      im.TextColored(im.ImVec4(1, 0.7, 0.3, 1), #sourceErrors .. ' level groundmodel file(s) could not be read')
      tooltip(table.concat(sourceErrors, '\n'))
    end
  end
  im.SetNextItemWidth(-1)
  im.InputTextWithHint('##filter', 'Search names / aliases', filter, im.ArraySize(filter))
  im.Checkbox('Used in level only', onlyUsed)
  tooltip('Show only groundmodels referenced by this level\'s terrain materials or by materials defined in the level folder.')
  im.SameLine()
  if im.Button('Rescan') then
    scanUsage()
    if mode == 'presets' then scanSources() end
  end
  tooltip(mode == 'presets' and 'Scan the level and the installed levels\' groundmodel files again.'
    or 'Scan the level again, for example after changing a terrain material\'s Ground Model.')
  local query = ffi.string(filter):lower()
  local customCount, builtInCount = 0, 0
  -- Custom (level) models show their plain name; built-in (OEM) models are in parentheses.
  local function entry(file, name, data, preset, builtIn, users)
    local displayName = tostring(name)
    local haystack = displayName:lower()
    for _, alias in pairs(aliasesOf(data)) do haystack = haystack .. ' ' .. tostring(alias):lower() end
    if query ~= '' and not haystack:find(query, 1, true) then return end
    if onlyUsed[0] and #users == 0 then return end
    if preset then builtInCount = builtInCount + 1 else customCount = customCount + 1 end
    local selected = selection and selection.name == name and selection.file == file and selection.preset == preset
      and selection.builtIn == (builtIn or false)
    local dirty = file and not preset and not model.equal(data, file.original[name])
    local invalid = type(name) ~= 'string' or type(data) ~= 'table'
    local label = builtIn and ('(' .. displayName .. ')') or displayName
    local uses = #users > 0 and ('  [' .. #users .. (#users == 1 and ' use]' or ' uses]')) or ''
    if im.Selectable1(label .. (invalid and ' [invalid]' or '') .. (dirty and ' *' or '') .. uses, selected) then
      selectEntry(file, name, preset, builtIn)
    end
    if #users > 0 then tooltip(table.concat(usage.describe(users), '\n')) end
  end
  im.BeginChild1('##modelList', im.ImVec2(0, -28), true)
  if mode == 'presets' and source then
    -- Another level's models: grouped by file, read only, not used by this level.
    for _, file in ipairs(source.files) do
      im.PushID1(file.path)
      text('  ' .. file.path:match('[^/]+$'))
      tooltip(file.path)
      for _, name in ipairs(model.sortedKeys(file.data)) do
        if type(name) == 'string' and type(file.data[name]) == 'table' then entry(file, name, file.data[name], true, false, {}) end
      end
      im.PopID()
    end
  elseif mode == 'presets' then
    for _, name in ipairs(model.sortedKeys(session.presets)) do
      entry(nil, name, session.presets[name], true, false, usersOf(nil, name, true))
    end
  else
    text('Custom (this level)')
    tooltip('Defined in this level\'s groundModels JSON files. Saved and edited directly.')
    for _, file in ipairs(session.files) do
      im.PushID1(file.path)
      text('  ' .. file.path:match('[^/]+$') .. (changedFile(file) and ' *' or ''))
      tooltip(file.path)
      for _, name in ipairs(model.sortedKeys(file.data)) do
        entry(file, name, file.data[name], false, false, usersOf(file, name, false))
      end
      im.PopID()
    end
    im.Separator()
    text('(Built-in) used by this level')
    tooltip('Base-game (OEM) groundmodels this level references without overriding them. Editing one saves a custom copy.')
    im.PushID1('##builtIn')
    local builtInNames = model.sortedKeys(resolved.builtIn)
    for _, name in ipairs(builtInNames) do
      entry(nil, name, session.presets[name], true, true, resolved.builtIn[name])
    end
    if #builtInNames == 0 then text('  None found') end
    im.PopID()
    local missing = model.sortedKeys(resolved.missing)
    if #missing > 0 then
      im.Separator()
      im.TextColored(im.ImVec4(1, 0.7, 0.3, 1), 'Referenced but not defined')
      for _, name in ipairs(missing) do
        text('  ' .. name)
        tooltip('No level or base-game definition has this name or alias.\n' .. table.concat(usage.describe(resolved.missing[name]), '\n'))
      end
    end
  end
  im.EndChild()
  if source then text(builtInCount .. ' models in ' .. source.name)
  elseif mode == 'presets' then text(tostring(builtInCount) .. ' presets')
  else text(customCount .. ' custom, ' .. builtInCount .. ' (built-in)') end
end
local function drawDialog()
  if not dialog then return end
  if pendingDialog then im.OpenPopup(dialog.kind); pendingDialog = false end
  im.SetNextWindowSize(im.ImVec2(560, 0), im.Cond_Appearing)
  if im.BeginPopupModal(dialog.kind, nil, im.WindowFlags_AlwaysAutoResize) then
    local close, cancelled = false, false
    local builtIn = dialog.kind == builtInDialogName
    if dialog.kind == 'Create groundmodel' or dialog.kind == 'Rename groundmodel' or builtIn then
      if builtIn then
        im.TextColored(im.ImVec4(1, 0.75, 0.3, 1), '(' .. dialog.builtInName .. ') is a built-in groundmodel.')
        wrapped('Built-in (OEM) groundmodels cannot be modified. To keep your change, save it as a separate custom groundmodel in this level. Enter a name for it:')
      end
      im.InputText('Name', dialog.name, im.ArraySize(dialog.name))
      wrapped('1-31 letters, digits, underscores or hyphens. Groundmodel names are case insensitive.')
      local name = ffi.string(dialog.name)
      if dialog.kind == 'Create groundmodel' or builtIn then
        dialog.file = drawFileCombo('Save in', dialog.file)
        if session.presets[name] then wrapped('This name will override a base-game groundmodel in this level.') end
      end
      if builtIn then
        im.Checkbox('Copy aliases', dialog.keepAliases)
        tooltip('Aliases make other material names use this model. Copying the built-in aliases moves those surfaces to the custom model.')
        local users = #dialog.users
        if users > 0 and name:upper() ~= dialog.builtInName:upper() then
          wrapped('This level still uses (' .. dialog.builtInName .. ') in ' .. users .. (users == 1 and ' place' or ' places')
            .. '. Assign the new name in Terrain Material Library > Ground Model, or name the copy '
            .. dialog.builtInName .. ' to override it for the whole level.')
        end
      elseif dialog.kind == 'Rename groundmodel' then
        im.Checkbox('Keep old name as an alias', dialog.keepAlias)
        wrapped('Existing materials can keep using the old alias. Otherwise update their Ground Model references after renaming.')
      end
      local action = builtIn and 'Save as custom draft' or dialog.kind == 'Create groundmodel' and 'Create draft' or 'Rename in draft'
      if im.Button(action) then
        local ok, err = nameAvailable(name, dialog.kind == 'Rename groundmodel' and dialog.file or nil, dialog.oldName)
        if not ok then dialog.error = err
        elseif not dialog.file then dialog.error = 'No writable level file is available.'
        else
          local value = model.clone(dialog.source or dialog.file.data[dialog.oldName])
          if builtIn and not dialog.keepAliases[0] then value.aliases = {} end
          if dialog.oldName then
            dialog.file.data[dialog.oldName] = nil
            if dialog.keepAlias[0] and name:upper() ~= dialog.oldName:upper() then
              value.aliases = aliasesOf(value); value.aliases[#value.aliases + 1] = dialog.oldName
            end
            local aliases = {}
            for _, alias in ipairs(aliasesOf(value)) do
              if type(alias) ~= 'string' or alias:upper() ~= name:upper() then aliases[#aliases + 1] = alias end
            end
            value.aliases = aliases
          end
          dialog.file.data[name] = value
          mode = 'level'
          selectEntry(dialog.file, name, false)
          status('Draft updated. Save & apply to write changes and reload physics.')
          close = true
        end
      end
    elseif dialog.kind == pasteDialogName then
      wrapped(#dialog.entries .. (#dialog.entries == 1 and ' groundmodel' or ' groundmodels') .. ' found on the clipboard. Choose which to add and their names.')
      dialog.file = drawFileCombo('Add to', dialog.file)
      im.Checkbox('Keep aliases', dialog.keepAliases)
      tooltip('Aliases make other material names use a model. Untick to add the models without them.')
      local taken, blocked, chosen = {}, false, 0
      for index, entry in ipairs(dialog.entries) do
        im.PushID1('paste_' .. index)
        im.Separator()
        im.Checkbox('##include', entry.include)
        tooltip('Add this model.')
        im.SameLine()
        im.SetNextItemWidth(240)
        im.InputText('##name', entry.name, im.ArraySize(entry.name))
        local name = ffi.string(entry.name)
        if entry.original and entry.original ~= name then
          im.SameLine(); text('(was ' .. entry.original .. ')')
        end
        if entry.include[0] then
          chosen = chosen + 1
          local problems, warnings = pasteChecks(entry, name, dialog.keepAliases[0], taken)
          for _, problem in ipairs(problems) do im.TextColored(im.ImVec4(1, 0.45, 0.35, 1), problem) end
          for _, warning in ipairs(warnings) do im.TextColored(im.ImVec4(1, 0.75, 0.3, 1), warning) end
          blocked = blocked or #problems > 0
        end
        im.PopID()
      end
      im.Separator()
      local disabled = blocked or chosen == 0 or not dialog.file
      if disabled then im.BeginDisabled() end
      if im.Button('Add to draft') then
        local first
        for _, entry in ipairs(dialog.entries) do
          if entry.include[0] then
            local name = ffi.string(entry.name)
            local value = model.clone(entry.data)
            if not dialog.keepAliases[0] then value.aliases = {} end
            dialog.file.data[name] = value
            first = first or name
          end
        end
        mode = 'level'
        selectEntry(dialog.file, first, false)
        status('Added ' .. chosen .. (chosen == 1 and ' groundmodel' or ' groundmodels') .. ' to ' .. dialog.file.path:match('[^/]+$')
          .. '. Save & apply to write them, then assign them to terrain materials.')
        close = true
      end
      if disabled then im.EndDisabled() end
    elseif dialog.kind == 'Delete groundmodel' then
      wrapped('Remove ' .. tostring(dialog.name) .. ' from this level file? Changes take effect when you save. Materials using this name may fall back to the base-game definition or DEFAULT.')
      if im.Button('Delete from draft') then dialog.file.data[dialog.name] = nil; clearSelection(); close = true end
    elseif dialog.kind == 'Replace parameters' then
      wrapped('Replace the parameters of ' .. dialog.targetName .. ' with ' .. dialog.name .. '? The model name and aliases are kept.')
      if im.Button('Replace in draft') then
        local value = model.fromPreset(dialog.sourceData)
        value.aliases = model.clone(dialog.file.data[dialog.targetName].aliases or {})
        dialog.file.data[dialog.targetName] = value
        widgets, rawBuffer = nil, nil
        close = true
      end
    elseif dialog.kind == 'Discard unsaved changes' then
      wrapped('Discard all groundmodel drafts for this level and load the files from disk?')
      if im.Button('Discard and reload') then refresh(); close = true end
    end
    im.SameLine()
    if im.Button(builtIn and 'Discard change' or 'Cancel') then close, cancelled = true, true end
    if builtIn then tooltip('Leave the built-in groundmodel unchanged.') end
    if dialog.error then wrapped(dialog.error) end
    if close and cancelled and builtIn and selection and selection.builtIn then
      resetScratch()
      status('(' .. dialog.builtInName .. ') left unchanged.')
    end
    if close then im.CloseCurrentPopup(); dialog = nil end
    im.EndPopup()
  end
end
-- What the behavior graphs show: the current selection (including unsaved
-- draft and built-in scratch edits) plus every model it can be compared with.
local function graphsContext()
  if not session or not selection then return nil end
  local data = selectedData()
  if type(data) ~= 'table' or type(selection.name) ~= 'string' then return nil end
  local candidates = {}
  for _, file in ipairs(session.files) do
    for _, name in ipairs(model.sortedKeys(file.data)) do
      if type(name) == 'string' and type(file.data[name]) == 'table' then
        candidates[#candidates + 1] = {label = name, data = file.data[name]}
      end
    end
  end
  for _, name in ipairs(model.sortedKeys(session.presets)) do
    if type(name) == 'string' and type(session.presets[name]) == 'table' then
      candidates[#candidates + 1] = {label = '(' .. name .. ')', data = session.presets[name]}
    end
  end
  -- Other levels' models, once they have been scanned (Presets & maps or Load preset values).
  if sources and sourcesLevel == session.levelPath then
    for _, source in ipairs(sources) do
      for _, file in ipairs(source.files) do
        for _, name in ipairs(model.sortedKeys(file.data)) do
          if type(name) == 'string' and type(file.data[name]) == 'table' then
            candidates[#candidates + 1] = {label = name .. ' [' .. source.name .. ']', data = file.data[name]}
          end
        end
      end
    end
  end
  local name, kind = selection.name, 'Custom'
  if fromOtherLevel() then name, kind = name .. ' [' .. selection.file.level .. ']', 'From ' .. selection.file.level
  elseif selection.preset then name, kind = '(' .. name .. ')', 'Built-in (OEM)' end
  return {
    name = name,
    kind = kind,
    data = data,
    candidates = candidates
  }
end
local function onEditorGui()
  if editor.beginWindow(windowName, 'Groundmodel Studio') then
    syncLevel()
    if not session then
      wrapped('Open a level to create and edit its groundmodels.')
    else
      text('Level: ' .. session.levelPath .. (storage.isDirty(session) and '   |   Unsaved changes' or ''))
      if im.Button('New model...') then createDialog(nil, 'NEW_SURFACE') end
      im.SameLine()
      if im.Button('Paste JSON...') then pasteDialog() end
      tooltip('Add groundmodels from JSON on the clipboard. Open a groundModels JSON file in a text editor, copy all of its text (Ctrl+A, Ctrl+C), then click here. One model\'s definition or "NAME": {...} entries also work.')
      im.SameLine()
      if im.Button('Save & apply') then saveAll() end
      tooltip('Save changed level files with backups, then reload groundmodels and collision.')
      im.SameLine()
      if im.Button('Reload from disk') then
        if storage.isDirty(session) then openDialog('Discard unsaved changes') else refresh() end
      end
      im.SameLine()
      if im.Button('Behavior graphs') then editor.showWindow(graphsWindowName) end
      tooltip('Open charts showing how the selected groundmodel behaves: friction curve, soft-ground resistance, fluid depth and a value comparison.')
      wrapped('Assign a model through Terrain Material Library > Ground Model. Edits stay in this window until Save & apply.')
      for _, err in ipairs(session.errors or {}) do wrapped(err) end
      if message ~= '' then
        if messageError then im.PushStyleColor2(im.Col_Text, im.ImVec4(1, 0.45, 0.35, 1)) end
        wrapped(message)
        if messageError then im.PopStyleColor() end
      end
      im.Separator()
      resolved = usage.resolve(session, usageRefs)
      local width = math.min(300, math.max(220, im.GetContentRegionAvail().x * 0.3))
      im.BeginChild1('##browser', im.ImVec2(width, 0), false)
      drawList()
      im.EndChild()
      im.SameLine()
      im.BeginChild1('##properties', im.ImVec2(0, 0), false)
      drawSelection()
      im.EndChild()
      drawDialog()
    end
  end
  editor.endWindow()
  if editor.beginWindow(graphsWindowName, 'Ground Model Behavior') then
    syncLevel()
    graphs.draw(graphsContext())
  end
  editor.endWindow()
end
local function show()
  usageLevel, sources = nil, nil -- rescan whenever the window is opened
  syncLevel()
  collisionNames()
  editor.showWindow(windowName)
end
local function onEditorInitialized()
  editor.registerWindow(windowName, im.ImVec2(1000, 760))
  editor.registerWindow(graphsWindowName, im.ImVec2(760, 720))
  editor.addWindowMenuItem('Groundmodel Studio', show)
  collisionNames()
end
local function onSerialize()
  -- Plain tables only: preserve drafts through extension reloads, never FFI widgets.
  return {sessions = sessions}
end
local function onDeserialized(data)
  sessions = data and data.sessions or {}
  session = nil
  usageRefs, usageLevel = {}, nil
  sources, sourceErrors, sourcesLevel, sourceKey = nil, {}, nil, nil
  dialog, pendingDialog = nil, nil
  clearSelection()
end
M.onEditorInitialized = onEditorInitialized
M.onEditorGui = onEditorGui
M.onSerialize = onSerialize
M.onDeserialized = onDeserialized
M.open = show
return M
