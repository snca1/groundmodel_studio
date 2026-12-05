-- Vehicle Lua: dump mass, wheel loads and tire settings to /temp/gms_probe/<tag>.json
local tag = ...
local out = {mass = 0, nodes = 0, wheels = {}}
for _, n in pairs(v.data.nodes) do out.mass = out.mass + obj:getNodeMass(n.cid); out.nodes = out.nodes + 1 end
local keys = {'name', 'radius', 'hubRadius', 'tireWidth', 'hubWidth', 'pressurePSI', 'frictionCoef', 'slidingFrictionCoef',
  'stribeckExponent', 'stribeckVelMult', 'noLoadCoef', 'fullLoadCoef', 'loadSensitivitySlope', 'treadCoef', 'softnessCoef',
  'numRays', 'nodeWeight', 'treadNodeWeight', 'hubNodeWeight', 'dragCoef', 'triangleType'}
for i, w in pairs(v.data.wheels or {}) do
  local e = {}
  for _, k in ipairs(keys) do if type(w[k]) ~= 'table' and type(w[k]) ~= 'cdata' then e[k] = w[k] end end
  local wd = wheels.wheels and wheels.wheels[i]
  if wd then e.downForce = wd.downForce; e.contactDepth = wd.contactDepth; e.mat1 = wd.contactMaterialID1 end
  -- Count triangles touching this wheel's tread/hub nodes.
  local nodeSet = {}
  for _, cid in ipairs(w.nodes or {}) do nodeSet[cid] = true end
  for _, cid in ipairs(w.treadNodes or {}) do nodeSet[cid] = true end
  local tris = 0
  for _, t in pairs(v.data.triangles or {}) do
    if nodeSet[t.id1] or nodeSet[t.id2] or nodeSet[t.id3] then tris = tris + 1 end
  end
  e.triangles = tris
  out.wheels[#out.wheels + 1] = e
end
out.triangles = 0
for _ in pairs(v.data.triangles or {}) do out.triangles = out.triangles + 1 end
jsonWriteFile('/temp/gms_probe/' .. tag .. '.json', out, true)
