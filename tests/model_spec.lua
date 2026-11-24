-- Run from the repository root: lua tests/model_spec.lua (Lua 5.1+ or LuaJIT).
local model = dofile("lua/ge/extensions/groundmodelStudio/model.lua")
local count = 0
local function check(condition, message)
  count = count + 1
  assert(condition, message)
end
local function has(errors, text)
  for _, message in ipairs(errors) do if message:find(text, 1, true) then return true end end
  return false
end

local defaults = model.defaults()
check(#model.fields == 15, "all supported parameters are represented")
check(#model.validateModel("NEW_SURFACE", defaults) == 0, "engine defaults validate")
check(defaults.staticFrictionCoefficient == 1 and defaults.skidMarks == false, "engine default values")
defaults.aliases[1] = "CUSTOM_ALIAS"
check(#model.defaults().aliases == 0, "default arrays are independent")

local preset = {staticFrictionCoefficient = 0, skidMarks = false, aliases = {"old_alias"}, futureField = {value = 7}}
local independent = model.fromPreset(preset)
check(independent.staticFrictionCoefficient == 0 and independent.skidMarks == false, "zero/false survive default filling")
check(#independent.aliases == 0 and #preset.aliases == 1, "new model does not take over preset aliases")
independent.futureField.value = 8
check(preset.futureField.value == 7, "presets are deeply copied including unknown attributes")
check(model.fromPreset(preset, true).aliases[1] == "old_alias", "explicit alias retention")
check(model.fromPreset({aliases = {""}}).aliases[1] == nil, "blank stock aliases cannot leak into new models")

local migrated, changes = model.migrateLegacy({hydrodnamicFriction = 0.2, flowBehaviourIndex = 0.7, flowBehaviorIndex = 0.8})
check(migrated.hydrodynamicFriction == 0.2 and migrated.hydrodnamicFriction == nil, "legacy friction spelling migrates")
check(migrated.flowBehaviorIndex == 0.8 and migrated.flowBehaviourIndex == nil and #changes == 2, "canonical value wins")

check(model.validateName(string.rep("A", 31)), "31-byte names accepted")
check(not model.validateName(string.rep("A", 32)), "overlong names cannot silently truncate")
check(not model.validateName("../escape") and not model.validateName("with space"), "unsafe names rejected")
check(model.validateName("snow-2_test"), "common material-name characters accepted")
check(has(model.validateModel("A", {strength = 0 / 0}), "finite"), "NaN rejected")
check(has(model.validateModel("A", {strength = math.huge}), "finite"), "infinity rejected")
check(has(model.validateModel("A", {skidMarks = "false"}), "true or false"), "boolean strings rejected")
check(has(model.validateModel("A", {collisiontype = 3}), "particle"), "numeric particle IDs cannot silently become zero")
check(#model.validateModel("A", {collisiontype = "CUSTOM", newFutureValue = 5}) == 0, "custom particle names and future data preserved")
check(has(model.validateModel("A", {aliases = "bad"}), "array"), "aliases must be array")
check(has(model.validateModel("A", {aliases = {[2] = "B"}}), "contiguous"), "sparse aliases rejected")
check(has(model.validateModel("A", {aliases = {"road", "ROAD"}}), "duplicate"), "case-insensitive alias uniqueness")
check(has(model.validateModel("A", {aliases = {"a"}}), "repeat"), "self aliases rejected")
check(has(model.validateDocument({ROAD = {}, road = {}}), "shared"), "case-insensitive model uniqueness")
check(has(model.validateDocument({ROAD = {}, DIRT = {aliases = {"road"}}}), "shared"), "aliases cannot shadow model names")
check(has(model.validateDocument({ROAD = {aliases = {"track"}}, DIRT = {aliases = {"TRACK"}}}), "shared"), "aliases cannot collide across models")
check(has(model.validateDocument({ROAD = false}), "object"), "invalid model values rejected")
check(#model.validateDocument({}) == 0, "empty documents can be saved after deletion")
check(model.equal({a = {1, false}}, model.clone({a = {1, false}})), "deep copy compares equal")
check(not model.equal({a = 1}, {a = 1, b = 2}), "extra keys affect equality")
check(not model.equal({a = {1}}, {a = {2}}), "nested changes affect equality")
-- Pasted JSON: whole documents, or one unnamed definition.
local pasted = model.pastedModels({SAND = {strength = 0.8}, MUD = {defaultDepth = 0.3, aliases = {"bog"}}})
check(#pasted == 2 and pasted[1].name == "MUD" and pasted[2].name == "SAND", "documents give each model by name, sorted")
check(pasted[1].data.aliases[1] == "bog", "pasted models keep their aliases")
local single = model.pastedModels({staticFrictionCoefficient = 0.7})
check(#single == 1 and single[1].name == nil and single[1].data.staticFrictionCoefficient == 0.7, "one definition has no name")
check(#model.pastedModels({hydrodnamicFriction = 0.1}) == 1, "legacy spellings mark a definition too")
check(model.pastedModels({}) == nil, "empty JSON is refused")
check(model.pastedModels({SAND = 1}) == nil, "non-object models are refused")
check(model.pastedModels({1, 2}) == nil, "arrays are refused")
print("model_spec: " .. count .. " assertions passed")
