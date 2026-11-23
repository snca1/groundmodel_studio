-- Groundmodel Studio physics test: tow a real vehicle (development only).
-- Install as lua/vehicle/extensions/gmsVehTow.lua in the BeamNG user folder.
-- Holds the vehicle at a target speed with a PI-controlled force spread over its
-- heaviest nodes (wheels free: neutral, no brakes). Logs pull force, speed, total
-- wheel load and ride height to /temp/gms_probe/<name>.json.
-- samples: t, force, speed, wheelLoadSum, refZ, lateralSpeed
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

-- Neutral and no brakes, or (locked) both brakes fully on so the tires slide.
local function freeWheels(locked)
  if controller.mainController and controller.mainController.shiftToGearIndex then
    pcall(controller.mainController.shiftToGearIndex, 0)
  end
  input.event('parkingbrake', locked and 1 or 0, 2)
  input.event('brake', locked and 1 or 0, 2)
  input.event('throttle', 0, 2)
end

local function wheelLoad()
  local sum = 0
  for _, wd in pairs(wheels.wheels or {}) do sum = sum + (wd.downForce or 0) end
  return sum
end

-- opts: name, dir {x,y}, vTarget, fMax, maxT, accelT, decim, kp, ki, pushCount
function M.start(opts)
  local nodes, mass = pushNodes(opts.pushCount or 60, opts.pullFront)
  run = {o = opts, nodes = nodes, mass = mass, t = 0, k = 0, integ = 0, samples = {},
    dir = vec3(opts.dir and opts.dir[1] or 1, opts.dir and opts.dir[2] or 0, 0):normalized()}
  freeWheels(opts.locked)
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
  if r.k % 400 == 1 then freeWheels(r.o.locked) end
  local vel = obj:getVelocity()
  local speed = vel:dot(r.dir)
  local err = r.o.vTarget - speed
  local fMax = r.o.fMax or r.mass * 6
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
    r.samples[#r.samples + 1] = {r.t, f, speed, wheelLoad(), obj:getPosition().z, lateral:length()}
  end
  if r.t > (r.o.maxT or 8) then finish('timeout') end
end

return M
