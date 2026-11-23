-- Groundmodel Studio physics test harness (temporary, development only).
local M = {}
local fields = {'roughnessCoefficient','defaultDepth','staticFrictionCoefficient','slidingFrictionCoefficient','hydrodynamicFriction',
  'stribeckVelocity','strength','collisiontype','fluidDensity','flowConsistencyIndex','flowBehaviorIndex','dragAnisotropy','skidMarks','shearStrength'}
local defaults = {roughnessCoefficient=0, defaultDepth=0, staticFrictionCoefficient=1, slidingFrictionCoefficient=0.7, hydrodynamicFriction=0.01,
  stribeckVelocity=6, strength=1, collisiontype=0, fluidDensity=200, flowConsistencyIndex=10000, flowBehaviorIndex=0.5, dragAnisotropy=0, skidMarks=false, shearStrength=0}
M.targets = {'GLAMIS_WASH_SAND', 'DIRT_GRASS'}
local originals
M.queue, M.current, M.log = {}, nil, {}
local vehId, state, timer = nil, nil, 0

local function copyGm(src)
  local gm = ground_model()
  for _, k in ipairs(fields) do gm[k] = src[k] end
  return gm
end
function M.saveOriginals()
  if originals then return end
  originals = {}
  for _, name in ipairs(M.targets) do
    local e = core_environment.groundModels[name]
    if e then originals[name] = copyGm(e.cdata) end
  end
end
function M.setGM(params)
  M.saveOriginals()
  local gm = ground_model()
  for _, k in ipairs(fields) do
    local v = params[k]; if v == nil then v = defaults[k] end
    gm[k] = v
  end
  for _, name in ipairs(M.targets) do be:setGroundModel(name, gm) end
end
function M.restore()
  if not originals then return 'nothing saved' end
  for name, gm in pairs(originals) do be:setGroundModel(name, gm) end
  return 'restored'
end
function M.setVehicle(id) vehId = id end
function M.place(pos, yawDeg, id)
  local veh = getObjectByID(id or vehId)
  local q = quatFromEuler(0, 0, math.rad(yawDeg or 0))
  local h = core_terrain.getTerrainHeight(pos)
  veh:setPosRot(pos.x, pos.y, h + (M.nextDrop or M.dropHeight or 0.05), q.x, q.y, q.z, q.w)
end
-- test: {name, gm = {...}, run = {...vlua opts}, start = {x,y}, settle = s, veh = id, ext, pre = vlua}
function M.enqueue(tests) for _, t in ipairs(tests) do M.queue[#M.queue + 1] = t end end
function M.status() return {current = M.current and M.current.name, state = state, queued = #M.queue, log = M.log} end
function M.clear() M.queue = {}; M.current = nil; state = nil end
local function file(t) return '/temp/gms_probe/' .. t.name .. '.json' end
function M.onUpdate(dtReal, dtSim)
  if not vehId then return end
  if not M.current then
    if #M.queue == 0 then return end
    M.current = table.remove(M.queue, 1)
    local t = M.current
    if FS:fileExists(file(t)) then FS:removeFile(file(t)) end
    M.setGM(t.gm or {})
    M.nextDrop = t.drop; M.place(vec3(t.start[1], t.start[2], 0), t.yaw or 0, t.veh)
    -- Optional vehicle Lua before settling, e.g. setting tire pressure.
    if t.pre then getObjectByID(t.veh or vehId):queueLuaCommand(t.pre) end
    state, timer = 'settle', 0
    return
  end
  local t = M.current
  timer = timer + dtSim
  if state == 'settle' and timer > (t.settle or 1.5) then
    local veh = getObjectByID(t.veh or vehId)
    local ext = t.ext or "gmsProbe"
    veh:queueLuaCommand("extensions.load(\"" .. ext .. "\"); " .. ext .. ".start(" .. serialize(t.run) .. ")")
    state, timer = 'running', 0
  elseif state == 'running' then
    if FS:fileExists(file(t)) then
      M.log[#M.log + 1] = t.name .. ' done'
      M.current, state = nil, nil
    elseif timer > (t.run.maxT or 30) + 30 then
      M.log[#M.log + 1] = t.name .. ' TIMEOUT'
      M.current, state = nil, nil
    end
  end
end
return M
