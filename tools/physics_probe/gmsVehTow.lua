-- Groundmodel Studio physics test: tow a real vehicle (development only).
-- Install as lua/vehicle/extensions/gmsVehTow.lua in the BeamNG user folder.
-- Holds the vehicle at a target speed with a PI-controlled force spread over its
-- heaviest nodes (wheels free: neutral, no brakes). Logs pull force, speed, total
-- wheel load and ride height to /temp/gms_probe/<name>.json.
-- drive = throttle: first gear and throttle; free acceleration, or with hold = true the
-- speed is still held, so a negative pull force is the thrust the driven wheels make.
-- samples: t, force, speed, wheelLoadSum, refZ, lateralSpeed, tireSurfaceSpeed,
-- mean wheel contactDepth, driven-wheel surface speed, per wheel {name, surface speed,
-- contactDepth (tire bottom below the terrain surface), downForce, tire psi,
-- brake-ramp torque (N m), dynamic radius (m)}, brake-ramp mu, sideways pull (N),
-- sideways speed (m/s), heading error (deg), yaw couple (N)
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

-- Brake ramp (opts.brakeRamp = mu per second): each wheel's brake torque rises as
-- rampMu x its current load x its dynamic radius (so every wheel reaches its peak together
-- despite load transfer), written to the wheel every physics
-- step (the game's brake function and pressure delay are bypassed). Until a wheel locks,
-- its friction torque equals the brake torque, so it traces the rising part of the tire's
-- friction curve and its peak; logged per wheel as brake torque. A closed-loop slip
-- controller was tried first and oscillated: the tire's torsional compliance sits between
-- the brake (hub) and the grip (tread).
local passthrough = {get = function(_, value) return value end}
local function startBrakeRamp(r)
  r.brakeState = {}
  for _, wd in pairs(wheels.wheels or {}) do
    local st = {torque = 0, load = math.max(wd.downForce or 0, 1), updateBrake = wd.updateBrake, delay = wd.brakePressureDelay}
    r.brakeState[wd] = st
    wd.brakePressureDelay = passthrough
    wd.updateBrake = function() return st.torque end
  end
end
local function stopBrakeRamp(r)
  for wd, st in pairs(r.brakeState or {}) do
    wd.updateBrake, wd.brakePressureDelay = st.updateBrake, st.delay
  end
end
local function updateBrakeRamp(r)
  local mu = math.max(r.t - (r.o.rampDelay or 0), 0) * r.o.brakeRamp
  r.rampMu = mu
  for wd, st in pairs(r.brakeState) do
    st.torque = mu * math.max(wd.downForce or 0, 0) * (wd.dynamicRadius or wd.radius or 0)
    if wd.coreData then wd.coreData.brakingTorque = st.torque + (wd.frictionTorque or 0) end
  end
end

-- Heading hold (opts.yawHold): a yaw couple (equal and opposite sideways forces on the
-- front and rear third of the nodes, by mass) holds the vehicle's heading on the tow
-- direction, so the tires see a known slip angle atan(sideways speed / speed). The couple
-- adds no net force, so the sideways pull still equals the tires' total side force.
local function yawSetup(r)
  local ys = {}
  for _, n in pairs(v.data.nodes) do ys[#ys + 1] = n.pos.y end
  table.sort(ys)
  local fLim, rLim = ys[math.max(1, math.floor(#ys / 3))], ys[math.max(1, math.floor(#ys * 2 / 3))]
  local front, rear, mf, mr, yf, yr = {}, {}, 0, 0, 0, 0
  local mass, cy, cx = 0, 0, 0
  for _, n in pairs(v.data.nodes) do
    local m = obj:getNodeMass(n.cid)
    mass, cy, cx = mass + m, cy + m * n.pos.y, cx + m * n.pos.x
    if n.pos.y <= fLim then front[#front + 1] = {cid = n.cid, m = m}; mf = mf + m; yf = yf + m * n.pos.y end
    if n.pos.y >= rLim then rear[#rear + 1] = {cid = n.cid, m = m}; mr = mr + m; yr = yr + m * n.pos.y end
  end
  cy, cx = cy / mass, cx / mass
  local inertia = 0
  for _, n in pairs(v.data.nodes) do
    inertia = inertia + obj:getNodeMass(n.cid) * ((n.pos.y - cy) ^ 2 + (n.pos.x - cx) ^ 2)
  end
  for _, c in ipairs(front) do c.share = c.m / mf end
  for _, c in ipairs(rear) do c.share = c.m / mr end
  r.yaw = {front = front, rear = rear, arm = math.abs(yr / mr - yf / mf), inertia = inertia, err = nil, rate = 0, couple = 0}
end

-- Signed heading error (rad, counter-clockwise about the ground normal) from the tow direction.
local function headingError(r)
  local fwd = obj:getDirectionVector()
  local up = obj:getDirectionVectorUp()
  local d = r.dir - up * r.dir:dot(up)
  local f = fwd - up * fwd:dot(up)
  if d:length() < 1e-6 or f:length() < 1e-6 then return 0, up end
  d, f = d:normalized(), f:normalized()
  return math.atan2(d:cross(f):dot(up), d:dot(f)), up
end

local function updateYaw(r, dt)
  local y = r.yaw
  local e, up = headingError(r)
  if y.err then y.rate = y.rate + ((e - y.err) / dt - y.rate) * math.min(dt * 60, 1) end
  y.err = e
  -- PID with a triple pole at w rad/s, so a steady side load leaves no heading error.
  local w = r.o.yawFreq or 4
  y.integ = math.max(math.min((y.integ or 0) + e * dt, 0.5), -0.5)
  local torque = -y.inertia * (3 * w * w * e + 3 * w * y.rate + w * w * w * y.integ)
  local fwd = obj:getDirectionVector()
  local side = up:cross(fwd):normalized()
  local f = torque / math.max(y.arm, 0.5)
  f = math.max(math.min(f, r.mass * 8), -r.mass * 8)
  y.couple = f
  for _, c in ipairs(y.front) do obj:applyForceVector(c.cid, side * (f * c.share)) end
  for _, c in ipairs(y.rear) do obj:applyForceVector(c.cid, side * (-f * c.share)) end
end

local function vec3Of(t, default)
  if not t then return default end
  return vec3(t[1] or 0, t[2] or 0, t[3] or 0):normalized()
end

-- opts: name, dir {x,y[,z]} (z: tow along a slope), vTarget, fMax, maxT, accelT, decim, kp,
-- ki, pushCount, locked (brakes on), drive (throttle 0..1, no tow force: logs free
-- acceleration), brakeRamp (mu per second; rampDelay s before it starts),
-- vTarget2 (second held speed, sideways: along dir2, default horizontal and to the left of
-- dir), yawHold (hold the heading on dir; yawFreq rad/s)
function M.start(opts)
  local nodes, mass = pushNodes(opts.pushCount or 60, opts.pullFront)
  local dir = vec3Of(opts.dir, vec3(1, 0, 0))
  local dir2 = vec3Of(opts.dir2, vec3(0, 0, 1):cross(dir):normalized())
  run = {o = opts, nodes = nodes, mass = mass, t = 0, k = 0, integ = 0, integ2 = 0, f2 = 0, samples = {},
    dir = dir, dir2 = dir2}
  freeWheels(opts.locked, opts.drive)
  if opts.brakeRamp then startBrakeRamp(run) end
  if opts.yawHold then yawSetup(run) end
  enablePhysicsStepHook()
end

local function finish(reason)
  local r = run; run = nil
  stopBrakeRamp(r)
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
  -- Second held speed (sideways), with its own PI and the same node spread.
  local speed2 = vel:dot(r.dir2)
  if r.o.vTarget2 then
    local err2 = r.o.vTarget2 - speed2
    local fMax2 = r.o.fMax2 or r.mass * 15
    if math.abs(err2) < 1.5 then
      r.integ2 = math.max(math.min(r.integ2 + err2 * dt * r.mass * (r.o.ki2 or r.o.ki or 20), fMax2), -fMax2)
    end
    r.f2 = math.max(math.min(err2 * r.mass * (r.o.kp2 or r.o.kp or 6) + r.integ2, fMax2), -fMax2)
    for _, n in ipairs(r.nodes) do obj:applyForceVector(n.cid, r.dir2 * (r.f2 * n.share)) end
  end
  if r.yaw then updateYaw(r, dt) end
  if r.brakeState then updateBrakeRamp(r) end
  if r.k % (r.o.decim or 20) == 0 then
    local lateral = vel - r.dir * speed
    lateral.z = 0
    local surface, contactDepth, driven = wheelStats()
    local perWheel = {}
    for _, wd in pairs(wheels.wheels or {}) do
      local st = r.brakeState and r.brakeState[wd]
      perWheel[#perWheel + 1] = {wd.name, (wd.angularVelocity or 0) * (wd.radius or 0), wd.contactDepth or 0, wd.downForce or 0, tirePsi(wd),
        st and st.torque or 0, wd.dynamicRadius or wd.radius or 0}
    end
    local heading = r.yaw and r.yaw.err or select(1, headingError(r))
    r.samples[#r.samples + 1] = {r.t, f, speed, wheelLoad(), obj:getPosition().z, lateral:length(), surface, contactDepth, driven, perWheel, r.rampMu or 0,
      r.f2, speed2, math.deg(heading), r.yaw and r.yaw.couple or 0}
  end
  if r.t > (r.o.maxT or 8) then finish('timeout') end
end

return M
