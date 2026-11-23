-- Groundmodel Studio physics test probe (temporary, development only).
-- Modes run at physics rate and write samples to /temp/gms_probe/<name>.json.
local M = {}
local run, cids, mass
local pushCids
local function setup(pushAll)
  cids, pushCids, mass = {}, {}, 0
  for _, n in pairs(v.data.nodes) do
    cids[#cids + 1] = n.cid; mass = mass + obj:getNodeMass(n.cid)
    if pushAll ~= false or tostring(n.name):sub(1, 1) == "b" then pushCids[#pushCids + 1] = n.cid end
  end
end
local function state()
  local vx, vy, vz, z, zmin = 0, 0, 0, 0, math.huge
  for _, c in ipairs(cids) do
    local vel = obj:getNodeVelocityVector(c)
    vx, vy, vz = vx + vel.x, vy + vel.y, vz + vel.z
    local p = obj:getAbsNodePosition(c)
    z = z + p.z; zmin = math.min(zmin, p.z)
  end
  local n = #cids
  local pos = obj:getPosition()
  return vx / n, vy / n, vz / n, z / n, zmin, pos
end
local function push(f)
  local per = f / #pushCids
  for _, c in ipairs(pushCids) do obj:applyForceVector(c, per) end
end
-- opts: name, mode ('coast'|'ramp'|'tow'|'log'), dir {x,y}, v0, fPush, rate, vTarget, holdT, maxT, decim
-- tow only: dir2 {x,y,z} + vTarget2 hold a second speed along another axis (e.g. vertical,
-- for oblique motion); its force is logged as sample columns 8 and 9 (force2, v2).
function M.start(opts)
  setup(opts.pushAll)
  local d = vec3(opts.dir and opts.dir[1] or 1, opts.dir and opts.dir[2] or 0, opts.dir and opts.dir[3] or 0):normalized()
  local d2 = opts.dir2 and vec3(opts.dir2[1], opts.dir2[2], opts.dir2[3] or 0):normalized()
  run = {o = opts, dir = d, dir2 = d2, t = 0, k = 0, phase = opts.mode == 'coast' and 'push' or opts.mode, samples = {}, mass = mass,
    decim = opts.decim or 10, integ = 0, integ2 = 0, x0 = obj:getPosition()}
  enablePhysicsStepHook()
end
local function finish(reason)
  local r = run; run = nil
  jsonWriteFile('/temp/gms_probe/' .. r.o.name .. '.json', {opts = r.o, mass = r.mass, reason = reason, samples = r.samples}, false)
end
function M.onPhysicsStep(dt)
  if not run then return end
  local r = run
  r.t = r.t + dt; r.k = r.k + 1
  local vx, vy, vz, z, zmin, pos = state()
  local vel = vec3(vx, vy, vz)
  local v = vel:dot(r.dir)
  local vside = (vel - r.dir * v)
  local f = 0
  if r.phase == 'push' then
    f = r.o.fPush
    if v >= r.o.v0 then r.phase = 'coast'; r.tc = r.t; f = 0 end
    if r.t > (r.o.maxPushT or 20) then finish('push timeout') return end
  elseif r.phase == 'ramp' then
    f = r.o.rate * r.t
    if (pos - r.x0):dot(r.dir) > (r.o.maxDist or 0.3) or v > (r.o.vStop or 0.5) then
      r.samples[#r.samples + 1] = {r.t, f, v, z, zmin, vside:length(), vz}
      finish('moved') return end
  elseif r.phase == 'tow' then
    local err = r.o.vTarget - v
    r.integ = r.integ + err * dt * r.mass * (r.o.ki or 400)
    f = err * r.mass * (r.o.kp or 60) + r.integ
    f = math.max(math.min(f, r.o.fMax or 1e5), -(r.o.fMax or 1e5))
  end
  if f ~= 0 then push(r.dir * f) end
  local f2, v2
  if r.dir2 and r.phase == 'tow' then
    v2 = vel:dot(r.dir2)
    local err2 = (r.o.vTarget2 or 0) - v2
    r.integ2 = r.integ2 + err2 * dt * r.mass * (r.o.ki or 400)
    f2 = err2 * r.mass * (r.o.kp or 60) + r.integ2
    f2 = math.max(math.min(f2, r.o.fMax or 1e5), -(r.o.fMax or 1e5))
    push(r.dir2 * f2)
  end
  if r.k % r.decim == 0 and r.phase ~= 'push' then
    r.samples[#r.samples + 1] = {r.t, f, v, z, zmin, vside:length(), vz, f2, v2}
  end
  if r.phase == 'coast' and v < (r.o.vEnd or 0.05) and r.t - r.tc > 0.2 then finish('stopped') return end
  if r.t > (r.o.maxT or 30) then finish('timeout') return end
end
function M.isRunning() return run ~= nil end
return M
