-- Behavior curves for a groundmodel definition, used by the graphs window.
-- Formulas are fitted to in-game measurements (BeamNG.drive 0.40.4), see
-- docs/physics-measurements.md:
--   friction  mu(v) = strength * (k + (s - k) * exp(-(v / vEff)^d) + h * v)
--             vEff = 1.05 * stribeckVelocity * tire stribeckVelMult
--             d    = tire stribeckExponent + 0.17
--   fluid     acts on triangle surfaces only, and only when defaultDepth > 0.
--             drag stress = K * v^n (moving down or sideways),
--             (1 - dragAnisotropy) * K * v^n moving up.
--             fluidDensity gives buoyancy (rho * g * depth), not speed drag.
--             shearStrength had no measurable effect.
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
function M.upwardDragFactor(p)
  return math.min(math.max(1 - p.dragAnisotropy, 0), 1)
end

-- Fluid drag stress (Pa) on a surface moving at a speed (m/s) through the fluid along its
-- normal. direction 'up' applies drag anisotropy; anything else is down or sideways.
-- Zero when there is no fluid layer.
function M.dragStress(p, speed, direction)
  if p.defaultDepth <= 0 then return 0 end
  speed = math.max(speed, 0)
  local n = p.flowBehaviorIndex
  local stress = math.max(p.flowConsistencyIndex, 0) * (n <= 0 and 1 or speed ^ n)
  if direction == 'up' then stress = stress * M.upwardDragFactor(p) end
  return stress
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
