-- Groundmodel Studio physics test: tow a real vehicle (development only).
-- Install as lua/vehicle/extensions/gmsVehTow.lua in the BeamNG user folder.
-- Holds the vehicle at a target speed with a PI-controlled force spread over its
-- heaviest nodes (wheels free: neutral, no brakes). Logs pull force, speed, total
-- wheel load and ride height to /temp/gms_probe/<name>.json.
-- drive = throttle: first gear and throttle; free acceleration, or with hold = true the
-- speed is still held, so a negative pull force is the thrust the driven wheels make.
-- samples: t, force, speed, wheelLoadSum, refZ, lateralSpeed, tireSurfaceSpeed,
-- mean wheel contactDepth, driven-wheel surface speed, per wheel {name, surface speed,
-- contactDepth (tire bottom below the terrain surface), downForce, tire psi}
local M = {}
local run

-- Heaviest nodes, optionally only from the front third (vehicle front is -y), so the
-- vehicle is pulled rather than pushed: pulling keeps light vehicles straight.
local function pushNodes(count, frontOnly)
  local list, total = {}, 0
  local ys = {}
  for _, n in pairs(v.data.nodes) do ys[#ys + 1] = n.pos.y end
  table.sort(ys)
  local frontLimit = ys[math.max(1, math.floor(#ys / 3))]
  for _, n in pairs(v.data.nodes) do
    if not frontOnly or n.pos.y <= frontLimit then list[#list + 1] = {cid = n.cid, m = obj:getNodeMass(n.cid)} end
  end
  table.sort(list, function(a, b) return a.m > b.m end)
  local chosen = {}
  for i = 1, math.min(count, #list) do chosen[i] = list[i]; total = total + list[i].m end
  for _, c in ipairs(chosen) do c.share = c.m / total end
  local mass = 0
  for _, n in pairs(v.data.nodes) do mass = mass + obj:getNodeMass(n.cid) end
  return chosen, mass
end

-- Neutral and no brakes, or (locked) both brakes fully on so the tires slide, or (drive)
-- first gear with that much throttle and no tow force.
local function freeWheels(locked, drive)
  local mc = controller.mainController
  local gearbox = powertrain.getDevicesByCategory and powertrain.getDevicesByCategory('gearbox')[1]
  if drive and mc and mc.shiftUpOnDown and gearbox and gearbox.mode then
    -- Automatic or CVT: step up from P/R/N until the gearbox is in drive (shiftToGearIndex
    -- leaves a CVT in park).
    for _ = 1, 8 do
      if gearbox.mode == 'drive' then break end
      pcall(mc.shiftUpOnDown); pcall(mc.shiftUpOnUp)
    end
  elseif mc and mc.shiftToGearIndex then
    pcall(mc.shiftToGearIndex, drive and 1 or 0)
  end
  input.event('parkingbrake', locked and 1 or 0, 2)
  input.event('brake', locked and 1 or 0, 2)
  input.event('throttle', drive or 0, 2)
end

local function wheelLoad()
  local sum = 0
  for _, wd in pairs(wheels.wheels or {}) do sum = sum + (wd.downForce or 0) end
  return sum
end

-- Mean tire surface speed (m/s) of all wheels and of the fastest pair (the driven ones
-- when they spin), to compare with ground speed; and mean contactDepth.
local function wheelStats()
  local sum, n, depth, list = 0, 0, 0, {}
  for _, wd in pairs(wheels.wheels or {}) do
    if wd.angularVelocity and wd.radius then
      local s = math.abs(wd.angularVelocity * wd.radius)
      sum = sum + s; n = n + 1; list[#list + 1] = s
      depth = depth + (wd.contactDepth or 0)
    end
  end
  table.sort(list, function(a, b) return a > b end)
  local top = #list >= 2 and (list[1] + list[2]) / 2 or (list[1] or 0)
  return n > 0 and sum / n or 0, n > 0 and depth / n or 0, top
end

-- Set every tire's pressure (psi above atmospheric, like the pressurePSI jbeam value).
-- The harness runs it before the vehicle settles: {pre = "...gmsVehTow.setPressure(8)"}.
function M.setPressure(psi)
  for _, wd in pairs(wheels.wheels or {}) do
    local group = wd.pressureGroup and v.data.pressureGroups[wd.pressureGroup]
    if group then obj:setGroupPressure(group, psi * 6894.757 + 101325) end
  end
end

local function tirePsi(wd)
  local group = wd.pressureGroup and v.data.pressureGroups[wd.pressureGroup]
  return group and (obj:getGroupPressure(group) - 101325) / 6894.757 or -1
end

-- opts: name, dir {x,y}, vTarget, fMax, maxT, accelT, decim, kp, ki, pushCount,
-- locked (brakes on), drive (throttle 0..1, no tow force: logs free acceleration)
function M.start(opts)
  local nodes, mass = pushNodes(opts.pushCount or 60, opts.pullFront)
  run = {o = opts, nodes = nodes, mass = mass, t = 0, k = 0, integ = 0, samples = {},
    dir = vec3(opts.dir and opts.dir[1] or 1, opts.dir and opts.dir[2] or 0, 0):normalized()}
  freeWheels(opts.locked, opts.drive)
  enablePhysicsStepHook()
end

local function finish(reason)
  local r = run; run = nil
  jsonWriteFile('/temp/gms_probe/' .. r.o.name .. '.json', {opts = r.o, mass = r.mass, reason = reason, samples = r.samples}, false)
end

function M.onPhysicsStep(dt)
  local r = run
  if not r then return end
  r.t = r.t + dt; r.k = r.k + 1
  if r.k % 400 == 1 then freeWheels(r.o.locked, r.o.drive) end
  local vel = obj:getVelocity()
  local speed = vel:dot(r.dir)
  local err = (r.o.vTarget or 0) - speed
  local fMax = (r.o.drive and not r.o.hold) and 0 or (r.o.fMax or r.mass * 6)
  -- Integrate only near the target speed and clamp it, so the heavy vehicle does not overshoot.
  if math.abs(err) < 1.5 then
    r.integ = math.max(math.min(r.integ + err * dt * r.mass * (r.o.ki or 20), fMax), -fMax)
  end
  local f = err * r.mass * (r.o.kp or 6) + r.integ
  f = math.max(math.min(f, fMax), -fMax)
  for _, n in ipairs(r.nodes) do obj:applyForceVector(n.cid, r.dir * (f * n.share)) end
  if r.k % (r.o.decim or 20) == 0 then
    local lateral = vel - r.dir * speed
    lateral.z = 0
    local surface, contactDepth, driven = wheelStats()
    local perWheel = {}
    for _, wd in pairs(wheels.wheels or {}) do
      perWheel[#perWheel + 1] = {wd.name, (wd.angularVelocity or 0) * (wd.radius or 0), wd.contactDepth or 0, wd.downForce or 0, tirePsi(wd)}
    end
    r.samples[#r.samples + 1] = {r.t, f, speed, wheelLoad(), obj:getPosition().z, lateral:length(), surface, contactDepth, driven, perWheel}
  end
  if r.t > (r.o.maxT or 8) then finish('timeout') end
end

return M
