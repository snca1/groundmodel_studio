-- Behavior curves for a groundmodel definition, used by the graphs window.
-- Formulas are fitted to in-game measurements (BeamNG.drive 0.40.4), see
-- docs/physics-measurements.md:
--   friction  mu(v) = strength * (k + (s - k) * exp(-(v / vEff)^d) + h * v)
--             vEff = 1.05 * stribeckVelocity * tire stribeckVelMult
--             d    = tire stribeckExponent + 0.17
--   fluid     acts on triangle surfaces only, and only when defaultDepth > 0.
--             drag stress = K * |u|^n against the surface's full velocity u through
--             the fluid, in any direction (along its normal, in its own plane or at
--             an angle), x (1 - dragAnisotropy * upward share of u) when moving up.
--             fluidDensity gives buoyancy (rho * g * depth), not speed drag.
--             shearStrength had no measurable effect.
--             Ground friction needs the hard ground: a floating tire gets none, but
--             a spinning tire pushes on the fluid (docs/fluid-traction-measurements.md).
-- Tire load sensitivity and vehicle setup also affect real grip. No engine globals needed.
local model = require('ge/extensions/groundmodelStudio/model')
local M = {}

M.gravity = 9.81
-- Measured: effective Stribeck speed scale and exponent offset relative to the node settings.
M.stribeckVelScale = 1.05
M.stribeckExponentOffset = 0.17

-- Contact settings the friction curve can be drawn for. The groundmodel sets the friction
-- levels; the touching node (usually a tire) sets the shape of the transition.
M.contacts = {
  {key = 'tire', label = 'Typical tire (exponent 1.5, x1.2)', exponent = 1.5, velMult = 1.2,
    help = 'Most common base-game tire node settings (stribeckExponent 1.5, stribeckVelMult 1.2).'},
  {key = 'tire2', label = 'Tire, exponent 2 (x1.2)', exponent = 2, velMult = 1.2,
    help = 'Second most common base-game tire setting (stribeckExponent 2, stribeckVelMult 1.2).'},
  {key = 'node', label = 'Bare node (JBeam default 1.75, x1)', exponent = 1.75, velMult = 1,
    help = 'Body and chassis nodes without tire settings (JBeam defaults).'}
}
M.contactByKey = {}
for _, contact in ipairs(M.contacts) do M.contactByKey[contact.key] = contact end
M.defaultContact = M.contacts[1]

local function finite(value)
  return type(value) == 'number' and value == value and value ~= math.huge and value ~= -math.huge
end

local function contactOf(contact)
  if type(contact) == 'string' then return M.contactByKey[contact] or M.defaultContact end
  return type(contact) == 'table' and contact or M.defaultContact
end

-- Effective numeric parameters, using engine defaults for missing or invalid values.
function M.params(data)
  data = type(data) == 'table' and data or {}
  local p = {}
  for _, field in ipairs(model.fields) do
    if field.kind == 'number' then
      local value = data[field.key]
      -- The engine still reads this old spelling when the canonical key is absent.
      if value == nil and field.key == 'hydrodynamicFriction' then value = data.hydrodnamicFriction end
      p[field.key] = finite(value) and value or field.default
    end
  end
  return p
end

function M.effectiveStribeckVelocity(p, contact)
  contact = contactOf(contact)
  return math.max(p.stribeckVelocity, 0) * M.stribeckVelScale * contact.velMult
end

function M.effectiveExponent(contact)
  return contactOf(contact).exponent + M.stribeckExponentOffset
end

-- Friction coefficient at a slip speed (m/s) for a contact type (default: typical tire).
function M.friction(p, speed, contact)
  speed = math.max(speed, 0)
  local vs = math.max(M.effectiveStribeckVelocity(p, contact), 1e-6)
  local blend = math.exp(-((speed / vs) ^ M.effectiveExponent(contact)))
  local mu = p.slidingFrictionCoefficient + (p.staticFrictionCoefficient - p.slidingFrictionCoefficient) * blend
  return p.strength * (mu + p.hydrodynamicFriction * speed)
end

-- Slip speed where 90% of the static-to-sliding transition is complete.
function M.transitionSpeed(p, contact)
  return M.effectiveStribeckVelocity(p, contact) * math.log(10) ^ (1 / M.effectiveExponent(contact))
end

-- Fraction of the drag a surface gets while moving up through the fluid (measured for 0..1).
-- share: upward share of the motion (vertical speed / speed), default 1 (straight up).
function M.upwardDragFactor(p, share)
  share = math.min(math.max(share or 1, 0), 1)
  return math.min(math.max(1 - math.min(math.max(p.dragAnisotropy, 0), 1) * share, 0), 1)
end

-- Fluid drag stress (Pa) on a surface moving at a speed (m/s) through the fluid, in any
-- direction. up: 'up' for straight up, or the upward share of the motion (0..1, the
-- vertical part of the velocity over its size); drag anisotropy scales the stress by
-- 1 - anisotropy * share. Zero when there is no fluid layer.
function M.dragStress(p, speed, up)
  if p.defaultDepth <= 0 then return 0 end
  speed = math.max(speed, 0)
  local n = p.flowBehaviorIndex
  local stress = math.max(p.flowConsistencyIndex, 0) * (n <= 0 and 1 or speed ^ n)
  local share = up == 'up' and 1 or (type(up) == 'number' and up or 0)
  if share > 0 then stress = stress * M.upwardDragFactor(p, share) end
  return stress
end

-- Drag force (N, x forward and z up) on a surface element of an area (m2) moving at
-- (ux, uz) m/s through the fluid: against its velocity.
function M.surfaceForce(p, ux, uz, area)
  local speed = math.sqrt(ux * ux + uz * uz)
  if speed <= 0 then return 0, 0 end
  local force = M.dragStress(p, speed, uz > 0 and uz / speed or 0) * area
  return -force * ux / speed, -force * uz / speed
end

-- Hydrostatic (buoyancy) pressure in Pa at a depth (m) below the fluid surface.
function M.hydrostaticPressure(p, depth)
  if p.defaultDepth <= 0 then return 0 end
  return math.max(p.fluidDensity, 0) * M.gravity * math.min(math.max(depth, 0), p.defaultDepth)
end

-- How deep a closed body floats, for a load in kg per m2 of its flat underside.
-- Returns depth (m) and whether it reaches the hard ground instead of floating.
function M.floatDepth(p, loadPerArea)
  local depth = math.max(p.defaultDepth, 0)
  if depth <= 0 then return 0, true end
  local rho = math.max(p.fluidDensity, 0)
  local sink = rho > 0 and math.max(loadPerArea, 0) / rho or math.huge
  if sink >= depth then return depth, true end
  return sink, false
end

function M.flowType(p)
  local n = p.flowBehaviorIndex
  if math.abs(n - 1) < 0.02 then return 'Newtonian: drag grows in proportion to speed' end
  if n < 1 then return 'Shear-thinning: drag grows more slowly at higher speeds (like ketchup or paint)' end
  return 'Shear-thickening: drag grows faster at higher speeds'
end

-- Wheel model: one tire in this groundmodel, built from the measured rules and checked on
-- a real UTV (docs/fluid-traction-measurements.md). The tread is a cylinder (radius r,
-- width w) with flat sidewalls from the rim to the tread. Every submerged part feels the
-- drag stress against its full velocity through the fluid: the wheel moves forward at
-- speed and its tread surface moves at speed + wheelspin. Rolling, the front moves down
-- into the fluid (full drag) and the rear moves up out of it (less drag with anisotropy),
-- so anisotropy gives net lift. Spinning, the bottom of the tire moves backward through
-- the fluid and the fluid pushes the wheel forward, even with no ground contact.
-- Sidewalls count at sidewallShare of their area (fitted: stall thrust within 3%).
-- Buoyancy is fluidDensity * g * the submerged volume. The wheel sinks until buoyancy +
-- lift carry its load, or it reaches the hard ground at defaultDepth, which then carries
-- the rest. Only that rest makes ground grip; a floating tire has none (measured).
M.wheelDefaults = {speed = 10, load = 400, radius = 0.35, width = 0.22, spin = 0, rimRatio = 0.5}
M.sidewallShare = 0.35
local treadSteps, ringCount, ringSteps = 48, 6, 16

-- Tire size as printed on the sidewall, to metres: {diameter, width, rim}.
--   flotation  35x12.50R15, 27x9-14, 33x10.5x15: diameter x width, rim (inches)
--   metric     285/70R17, LT285/70R17, 225/45ZR18: width mm / sidewall % of width, rim inches
-- Returns nil and a message when the text is not a tire size.
function M.parseTireSize(text)
  local s = tostring(text or ''):upper():gsub('%s', '')
  s = s:gsub('^LT', ''):gsub('^ST', ''):gsub('^P', ''):gsub('[A-Z]+$', '')
  local inch = 0.0254
  local diameter, width, rim
  local a, b, c = s:match('^(%d+%.?%d*)X(%d+%.?%d*)[^%d%.]+(%d+%.?%d*)$')
  if a then
    diameter, width, rim = tonumber(a) * inch, tonumber(b) * inch, tonumber(c) * inch
  else
    a, b, c = s:match('^(%d+%.?%d*)/(%d+%.?%d*)[^%d%.]+(%d+%.?%d*)$')
    if a then
      width, rim = tonumber(a) / 1000, tonumber(c) * inch
      diameter = rim + 2 * width * tonumber(b) / 100
    end
  end
  if not diameter then return nil, 'Use a size like 35x12.50R15 or 285/70R17' end
  if not (width > 0 and rim > 0 and diameter > rim and diameter >= 0.2 and diameter <= 3) then
    return nil, 'That size does not make a tire (diameter must be larger than the rim)'
  end
  return {diameter = diameter, width = width, rim = rim}
end

-- Submerged cross-section area (m2) of a circle of radius r sunk h below the surface.
local function segmentArea(r, h)
  h = math.min(math.max(h, 0), 2 * r)
  local d = r - h
  return r * r * math.acos(math.min(math.max(d / r, -1), 1)) - d * math.sqrt(math.max(2 * r * h - h * h, 0))
end

-- Fluid force (x forward, z up) on a wheel sunk s below the fluid top, moving forward at
-- v with its tread surface moving at vw. rim: radius where the sidewalls end.
function M.wheelFluidForce(p, s, v, vw, r, w, rim)
  if s <= 0 or p.defaultDepth <= 0 then return 0, 0 end
  s = math.min(s, 2 * r)
  local omega = vw / r
  local fx, fz = 0, 0
  -- Tread: element at angle theta from the bottom, positive toward the front.
  local limit = math.acos(math.min(math.max(1 - s / r, -1), 1))
  local dTheta = 2 * limit / treadSteps
  for i = 0, treadSteps - 1 do
    local theta = -limit + (i + 0.5) * dTheta
    local x, z = r * math.sin(theta), -r * math.cos(theta)
    local ex, ez = M.surfaceForce(p, v + omega * z, -omega * x, w * r * dTheta)
    fx, fz = fx + ex, fz + ez
  end
  -- Both sidewalls: rings from the rim to the tread, only their submerged arc.
  local share = 2 * M.sidewallShare
  rim = math.min(math.max(rim or r * M.wheelDefaults.rimRatio, 0), r)
  if share > 0 and rim < r then
    local dr = (r - rim) / ringCount
    for j = 0, ringCount - 1 do
      local rr = rim + (j + 0.5) * dr
      local c = (r - s) / rr -- submerged where cos(phi) > c
      if c < 1 then
        local arc = c <= -1 and math.pi or math.acos(c)
        local dPhi = 2 * arc / ringSteps
        for k = 0, ringSteps - 1 do
          local phi = -arc + (k + 0.5) * dPhi
          local x, z = rr * math.sin(phi), -rr * math.cos(phi)
          local ex, ez = M.surfaceForce(p, v + omega * z, -omega * x, share * rr * dr * dPhi)
          fx, fz = fx + ex, fz + ez
        end
      end
    end
  end
  return fx, fz
end

-- opts: speed (m/s), load (kg on this wheel), radius, width, rim (m), spin (m/s: how much
-- faster the tread surface moves than the ground), contact. Returns everything the wheel
-- tab lists. Forces in N, forward positive.
function M.wheel(p, opts)
  opts = opts or {}
  local d = M.wheelDefaults
  local v = math.max(opts.speed or d.speed, 0)
  local mass = math.max(opts.load or d.load, 0)
  local r = math.max(opts.radius or d.radius, 0.05)
  local w = math.max(opts.width or d.width, 0.01)
  local rim = math.min(math.max(opts.rim or r * d.rimRatio, 0), r * 0.95)
  local spin = math.max(opts.spin or d.spin, 0)
  local vw = v + spin
  local weight = mass * M.gravity
  local depth = math.max(p.defaultDepth, 0)
  local rho = math.max(p.fluidDensity, 0)
  local function forces(s)
    local buoyancy = depth > 0 and rho * M.gravity * w * segmentArea(r, s) or 0
    local fx, fz = M.wheelFluidForce(p, s, v, vw, r, w, rim)
    return buoyancy, fz, fx
  end
  -- The wheel bottom can sink at most to the hard ground, defaultDepth below the surface.
  local sink, buoyancy, lift, fluidForce = 0, 0, 0, 0
  local onGround = true
  if depth > 0 then
    buoyancy, lift, fluidForce = forces(depth)
    if buoyancy + lift <= weight then
      sink = depth
    else
      onGround = false
      -- First depth where the fluid carries the whole load: scan, then bisect.
      local lo, hi = 0, depth
      local steps = 16
      for i = 1, steps do
        local s = depth * i / steps
        local b, l = forces(s)
        if b + l >= weight then hi = s; lo = depth * (i - 1) / steps; break end
      end
      for _ = 1, 24 do
        local mid = (lo + hi) / 2
        local b, l = forces(mid)
        if b + l >= weight then hi = mid else lo = mid end
      end
      sink = hi
      buoyancy, lift, fluidForce = forces(sink)
    end
  end
  local support = onGround and math.max(weight - buoyancy - lift, 0) or 0
  local slipSpeed = spin
  local mu = M.friction(p, slipSpeed, opts.contact)
  local peakMu = math.max(M.friction(p, 0, opts.contact), mu)
  local grip = mu * support
  local peakGrip = peakMu * support
  local drag = math.max(-fluidForce, 0)
  local vs = M.effectiveStribeckVelocity(p, opts.contact)
  local blend = math.exp(-((slipSpeed / math.max(vs, 1e-6)) ^ M.effectiveExponent(opts.contact)))
  local state
  if support <= 0 then state = 'no ground contact'
  elseif slipSpeed <= 0 then state = 'rolling, full static grip available'
  elseif blend > 0.75 then state = 'gripping (near static friction)'
  elseif blend > 0.25 then state = 'breaking loose (between static and sliding)'
  else state = 'sliding' end
  return {
    speed = v, spin = spin, surfaceSpeed = vw, weight = weight, radius = r, width = w, rim = rim, depth = depth,
    sink = sink, onGround = onGround, floating = depth > 0 and not onGround,
    submergedAngle = sink > 0 and math.acos(math.min(math.max(1 - sink / r, -1), 1)) or 0,
    buoyancy = buoyancy, lift = lift, fluidForce = fluidForce, drag = drag, thrust = math.max(fluidForce, 0),
    support = support,
    dragShare = weight > 0 and drag / weight or 0,
    dragPower = drag * v,
    slipSpeed = slipSpeed, mu = mu, peakMu = peakMu, grip = grip, peakGrip = peakGrip,
    hydroShare = p.strength * p.hydrodynamicFriction * slipSpeed,
    gripG = weight > 0 and grip / weight or 0, peakGripG = weight > 0 and peakGrip / weight or 0,
    -- Forward force the wheel makes at this wheelspin: ground grip (static grip at no
    -- spin) plus the fluid force (drag when rolling, thrust when spinning).
    push = grip + fluidForce,
    pushMargin = peakGrip - drag, state = state, frictionBlend = blend
  }
end

-- The wheel at evenly spaced wheelspin values from 0 to maxSpin (m/s), and the one that
-- pushes forward hardest. opts as for M.wheel (its spin is ignored).
function M.spinCurve(p, opts, maxSpin, n)
  n = n or 24
  local curve = {maxSpin = maxSpin, n = n, points = {}}
  local best
  for i = 0, n do
    local o = {}
    for k, value in pairs(opts or {}) do o[k] = value end
    o.spin = maxSpin * i / n
    local point = M.wheel(p, o)
    curve.points[i] = point
    if not best or point.push > best.push then best = point end
  end
  curve.best = best
  return curve
end

-- Key numbers for the summary tables.
function M.summary(p, contact)
  local peak = M.friction(p, 0, contact)
  local sliding = p.strength * p.slidingFrictionCoefficient
  return {
    peakGrip = peak,
    slidingGrip = sliding,
    gripDrop = peak ~= 0 and (1 - sliding / peak) or 0,
    transitionSpeed = M.transitionSpeed(p, contact),
    grip10 = M.friction(p, 10, contact),
    grip30 = M.friction(p, 30, contact),
    fluidActive = p.defaultDepth > 0,
    hydrostatic = M.hydrostaticPressure(p, p.defaultDepth),
    drag1 = M.dragStress(p, 1),
    drag5 = M.dragStress(p, 5)
  }
end

return M
