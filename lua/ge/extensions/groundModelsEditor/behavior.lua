-- Approximate behavior curves for a groundmodel definition, used by the graphs
-- window. Shapes follow BeamNG's own parameter descriptions (util/groundModelDebug):
-- Stribeck transition from static to sliding friction, hydrodynamic friction
-- growing with sliding speed, and a Herschel-Bulkley style surface fluid
-- (yield stress + consistency * speed ^ flow index). Exact engine equations and
-- per-vehicle tire settings also affect real results. No engine globals needed.
local model = require('ge/extensions/groundModelsEditor/model')
local M = {}

-- BeamNG tire nodes default to this Stribeck exponent in JBeam.
M.stribeckExponent = 1.75
M.gravity = 9.81

local function finite(value)
  return type(value) == 'number' and value == value and value ~= math.huge and value ~= -math.huge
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

-- Friction coefficient at a slip speed (m/s).
function M.friction(p, speed)
  local vs = math.max(p.stribeckVelocity, 1e-6)
  local blend = math.exp(-((math.max(speed, 0) / vs) ^ M.stribeckExponent))
  local mu = p.slidingFrictionCoefficient + (p.staticFrictionCoefficient - p.slidingFrictionCoefficient) * blend
  return p.strength * (mu + p.hydrodynamicFriction * math.max(speed, 0))
end

-- Viscous resistance stress (Pa) of the surface fluid at a speed (m/s),
-- using speed as the shear-rate proxy: yield stress + K * speed ^ n.
function M.viscousStress(p, speed)
  speed = math.max(speed, 0)
  local n = p.flowBehaviorIndex
  local flow = n <= 0 and 1 or speed ^ n
  return math.max(p.shearStrength, 0) + math.max(p.flowConsistencyIndex, 0) * flow
end

-- Inertial (dynamic) pressure of the fluid at a speed: 0.5 * density * speed^2.
function M.inertialPressure(p, speed)
  return 0.5 * math.max(p.fluidDensity, 0) * speed * speed
end

function M.totalResistance(p, speed)
  return M.viscousStress(p, speed) + M.inertialPressure(p, speed)
end

-- Slip speed where 90% of the static-to-sliding transition is complete.
function M.transitionSpeed(p)
  return math.max(p.stribeckVelocity, 0) * math.log(10) ^ (1 / M.stribeckExponent)
end

function M.flowType(p)
  local n = p.flowBehaviorIndex
  if math.abs(n - 1) < 0.02 then return 'Newtonian: drag coefficient stays the same at any speed' end
  if n < 1 then return 'Shear-thinning: drag grows more slowly at higher speeds (like ketchup or paint)' end
  return 'Shear-thickening: drag grows faster at higher speeds'
end

-- Key numbers for the summary table.
function M.summary(p)
  local peak = M.friction(p, 0)
  local sliding = p.strength * p.slidingFrictionCoefficient
  return {
    peakGrip = peak,
    slidingGrip = sliding,
    gripDrop = peak ~= 0 and (1 - sliding / peak) or 0,
    transitionSpeed = M.transitionSpeed(p),
    grip10 = M.friction(p, 10),
    grip30 = M.friction(p, 30),
    fluidActive = p.defaultDepth > 0,
    hydrostatic = math.max(p.fluidDensity, 0) * M.gravity * math.max(p.defaultDepth, 0),
    resistance1 = M.totalResistance(p, 1),
    resistance5 = M.totalResistance(p, 5)
  }
end

return M
