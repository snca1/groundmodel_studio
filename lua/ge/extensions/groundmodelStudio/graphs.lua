-- Ground Model Behavior window: charts for the groundmodel selected in the
-- Groundmodel Studio. Drawn with the ImGui draw list; values come from behavior.lua.
local M = {}
local im = ui_imgui
local behavior = require('ge/extensions/groundmodelStudio/behavior')
local model = require('ge/extensions/groundmodelStudio/model')

local compareLabel = '(ASPHALT)'
local frictionRange = im.FloatPtr(20)
local fluidRange = im.FloatPtr(5)
local floatLoad = im.FloatPtr(150) -- kg per m2 of flat underside, for the floating line
local contactKey = behavior.defaultContact.key
local tireRadius = 0.35 -- metres, a typical passenger tire, for the depth diagram
local samples = 120

local function vec(x, y) return im.ImVec2(x, y) end
local function rgba(r, g, b, a) return im.GetColorU322(im.ImVec4(r, g, b, a or 1)) end
local function text(value) im.TextUnformatted(tostring(value or '')) end
local function wrapped(value) im.TextWrapped('%s', tostring(value or '')) end
local function finite(v) return type(v) == 'number' and v == v and v ~= math.huge and v ~= -math.huge end

local function fmt(v)
  if not finite(v) then return '-' end
  local a = math.abs(v)
  if a >= 1e6 then return string.format('%.2fM', v / 1e6) end
  if a >= 1e4 then return string.format('%.0fk', v / 1e3) end
  if a >= 1e3 then return string.format('%.1fk', v / 1e3) end
  if a >= 100 then return string.format('%.0f', v) end
  if a >= 10 then return string.format('%.1f', v) end
  return string.format('%.3g', v)
end

local colors
local function palette()
  colors = {
    current = rgba(1, 0.62, 0.2), compare = rgba(0.45, 0.72, 1),
    upward = rgba(0.85, 0.5, 0.95), grip = rgba(0.55, 0.85, 0.45),
    bg = rgba(0, 0, 0, 0.25), grid = rgba(1, 1, 1, 0.08), axis = rgba(1, 1, 1, 0.35),
    marker = rgba(1, 1, 1, 0.45), text = im.GetColorU321(im.Col_Text), dim = im.GetColorU321(im.Col_TextDisabled),
    fluid = rgba(0.55, 0.38, 0.2, 0.55), ground = rgba(0.35, 0.3, 0.25, 1), tire = rgba(0.85, 0.85, 0.85, 1)
  }
end

-- A line chart. opts: xMax, xName, xUnit, yName, series {label, color, fn, thick},
-- vmarkers/hmarkers {at, label}. Hover shows a crosshair and every series value.
local function chart(id, height, opts)
  local width = math.max(260, im.GetContentRegionAvail().x)
  local origin = im.GetCursorScreenPos()
  im.InvisibleButton(id, vec(width, height))
  local hovered = im.IsItemHovered()
  local dl = im.GetWindowDrawList()
  local x0, y0, x1, y1 = origin.x + 58, origin.y + 8, origin.x + width - 12, origin.y + height - 34
  local xMax = math.max(opts.xMax, 1e-3)

  local yMax = 0
  for _, s in ipairs(opts.series) do
    s.points = {}
    for i = 0, samples do
      local y = s.fn(xMax * i / samples)
      s.points[i] = finite(y) and y or 0
      yMax = math.max(yMax, s.points[i])
    end
  end
  for _, m in ipairs(opts.hmarkers or {}) do if finite(m.at) then yMax = math.max(yMax, m.at) end end
  yMax = yMax > 0 and yMax * 1.12 or 1
  local function sx(x) return x0 + (x1 - x0) * x / xMax end
  local function sy(y) return y1 - (y1 - y0) * math.min(math.max(y / yMax, 0), 1) end

  im.ImDrawList_AddRectFilled(dl, vec(x0, y0), vec(x1, y1), colors.bg)
  for i = 0, 4 do
    local gy = y0 + (y1 - y0) * i / 4
    im.ImDrawList_AddLine(dl, vec(x0, gy), vec(x1, gy), colors.grid)
    im.ImDrawList_AddText1(dl, vec(origin.x + 2, gy - 7), colors.dim, fmt(yMax * (1 - i / 4)))
  end
  for i = 0, 5 do
    local gx = x0 + (x1 - x0) * i / 5
    im.ImDrawList_AddLine(dl, vec(gx, y0), vec(gx, y1), colors.grid)
    im.ImDrawList_AddText1(dl, vec(gx - 8, y1 + 3), colors.dim, fmt(xMax * i / 5))
  end
  im.ImDrawList_AddLine(dl, vec(x0, y1), vec(x1, y1), colors.axis)
  im.ImDrawList_AddLine(dl, vec(x0, y0), vec(x0, y1), colors.axis)
  im.ImDrawList_AddText1(dl, vec(x0 + (x1 - x0) / 2 - 60, y1 + 17), colors.dim, opts.xName .. ' (' .. opts.xUnit .. ')')
  im.ImDrawList_AddText1(dl, vec(x0 + 6, y0 + 3), colors.dim, opts.yName)

  for _, m in ipairs(opts.hmarkers or {}) do
    if finite(m.at) and m.at <= yMax then
      local y = sy(m.at)
      im.ImDrawList_AddLine(dl, vec(x0, y), vec(x1, y), colors.marker)
      im.ImDrawList_AddText1(dl, vec(x1 - 8 - im.CalcTextSize(m.label).x, y - 15), colors.marker, m.label)
    end
  end
  for _, m in ipairs(opts.vmarkers or {}) do
    if finite(m.at) and m.at > 0 and m.at <= xMax then
      local x = sx(m.at)
      im.ImDrawList_AddLine(dl, vec(x, y0), vec(x, y1), colors.marker)
      im.ImDrawList_AddText1(dl, vec(x + 3, y1 - 16 - (m.row or 0) * 15), colors.marker, m.label)
    end
  end
  for _, s in ipairs(opts.series) do
    for i = 1, samples do
      im.ImDrawList_AddLine(dl, vec(sx(xMax * (i - 1) / samples), sy(s.points[i - 1])),
        vec(sx(xMax * i / samples), sy(s.points[i])), s.color, s.thick or 2)
    end
  end
  -- Legend, top right.
  local ly = y0 + 4
  for _, s in ipairs(opts.series) do
    local w = im.CalcTextSize(s.label).x
    im.ImDrawList_AddRectFilled(dl, vec(x1 - w - 26, ly + 6), vec(x1 - w - 12, ly + 9), s.color)
    im.ImDrawList_AddText1(dl, vec(x1 - w - 6, ly), colors.text, s.label)
    ly = ly + 15
  end

  if hovered then
    local mouse = im.GetMousePos()
    local x = math.min(math.max((mouse.x - x0) / (x1 - x0), 0), 1) * xMax
    im.ImDrawList_AddLine(dl, vec(sx(x), y0), vec(sx(x), y1), colors.axis)
    im.BeginTooltip()
    text(opts.xName .. ': ' .. fmt(x) .. ' ' .. opts.xUnit)
    for _, s in ipairs(opts.series) do
      local y = s.fn(x)
      im.ImDrawList_AddCircleFilled(dl, vec(sx(x), sy(y)), 3.5, s.color)
      text(s.label .. ': ' .. fmt(y))
    end
    im.EndTooltip()
  end
end

-- Horizontal bars: rows {label, value, color}. Bars share one scale.
local function bars(id, rows)
  local width = math.max(260, im.GetContentRegionAvail().x)
  local rowHeight, labelWidth = 20, 170
  local origin = im.GetCursorScreenPos()
  im.InvisibleButton(id, vec(width, #rows * rowHeight + 4))
  local dl = im.GetWindowDrawList()
  local maxValue = 0
  for _, row in ipairs(rows) do if finite(row.value) then maxValue = math.max(maxValue, math.abs(row.value)) end end
  maxValue = maxValue > 0 and maxValue or 1
  local barWidth = width - labelWidth - 70
  for i, row in ipairs(rows) do
    local y = origin.y + (i - 1) * rowHeight
    im.ImDrawList_AddText1(dl, vec(origin.x, y + 2), colors.text, row.label)
    local w = finite(row.value) and barWidth * math.abs(row.value) / maxValue or 0
    im.ImDrawList_AddRectFilled(dl, vec(origin.x + labelWidth, y + 3), vec(origin.x + labelWidth + w, y + rowHeight - 3), row.color, 2)
    im.ImDrawList_AddText1(dl, vec(origin.x + labelWidth + w + 6, y + 2), colors.text, fmt(row.value))
  end
end

-- Cross-section of the fluid layer with a tire for scale. The terrain surface is the
-- fluid top; the hard ground is defaultDepth below it (measured).
local function depthDiagram(id, p, cp, cmpName, load)
  local width, height = math.max(260, im.GetContentRegionAvail().x), 170
  local origin = im.GetCursorScreenPos()
  im.InvisibleButton(id, vec(width, height))
  local dl = im.GetWindowDrawList()
  local depth = math.max(p.defaultDepth, 0)
  local cmpDepth = cp and math.max(cp.defaultDepth, 0) or 0
  local span = math.max(tireRadius * 2.4, depth * 1.2, cmpDepth * 1.2)
  local scale = (height - 24) / span
  local groundY = origin.y + height - 12
  local left, right = origin.x + 8, origin.x + width - 8
  im.ImDrawList_AddRectFilled(dl, vec(left, groundY), vec(right, groundY + 10), colors.ground)
  im.ImDrawList_AddText1(dl, vec(left + 6, groundY - 15), colors.dim, 'hard ground')
  if depth > 0 then
    local top = groundY - depth * scale
    im.ImDrawList_AddRectFilled(dl, vec(left, top), vec(right, groundY), colors.fluid)
    im.ImDrawList_AddText1(dl, vec(left + 6, top - 16), colors.text, 'Terrain surface (fluid top), ' .. fmt(depth) .. ' m deep')
    local sink, grounded = behavior.floatDepth(p, load or 0)
    if not grounded then
      local y = top + sink * scale
      im.ImDrawList_AddLine(dl, vec(left, y), vec(right, y), colors.marker, 1.5)
      im.ImDrawList_AddText1(dl, vec(right - 8 - im.CalcTextSize('floats here').x, y + 2), colors.marker, 'floats here')
    end
  end
  if cp then
    local y = groundY - cmpDepth * scale
    for x = left, right - 8, 14 do im.ImDrawList_AddLine(dl, vec(x, y), vec(x + 7, y), colors.compare, 2) end
    im.ImDrawList_AddText1(dl, vec(right - 8 - im.CalcTextSize(cmpName .. ': ' .. fmt(cmpDepth) .. ' m').x, y - 16), colors.compare, cmpName .. ': ' .. fmt(cmpDepth) .. ' m')
  end
  local cx, cy, r = origin.x + width * 0.5, groundY - tireRadius * scale, tireRadius * scale
  im.ImDrawList_AddCircle(dl, vec(cx, cy), r, colors.tire, 48, 3)
  im.ImDrawList_AddCircle(dl, vec(cx, cy), r * 0.55, colors.tire, 32, 1.5)
end

local function compareTable(p, cp, cmpName)
  local flags = im.TableFlags_Borders + im.TableFlags_RowBg
  if not im.BeginTable('##compareTable', cp and 4 or 2, flags) then return end
  im.TableSetupColumn('Parameter')
  im.TableSetupColumn('This model')
  if cp then im.TableSetupColumn(cmpName); im.TableSetupColumn('Difference') end
  im.TableHeadersRow()
  for _, field in ipairs(model.fields) do
    if field.kind == 'number' then
      im.TableNextRow()
      im.TableNextColumn(); text(field.label)
      im.TableNextColumn(); text(fmt(p[field.key]))
      if cp then
        im.TableNextColumn(); text(fmt(cp[field.key]))
        im.TableNextColumn()
        local a, b = p[field.key], cp[field.key]
        if a == b then text('same')
        elseif b ~= 0 then text(string.format('%+.0f%%', (a - b) / math.abs(b) * 100))
        else text(string.format('%+g', a - b)) end
      end
    end
  end
  im.EndTable()
end

-- Tire type the friction curve is drawn for; shared by the Friction and Wheel tabs.
local function contactCombo(width)
  local contact = behavior.contactByKey[contactKey] or behavior.defaultContact
  im.SetNextItemWidth(width)
  if im.BeginCombo('Contact', contact.label) then
    for _, option in ipairs(behavior.contacts) do
      if im.Selectable1(option.label, option.key == contact.key) then contactKey = option.key; contact = option end
      if im.IsItemHovered() then im.SetTooltip(option.help) end
    end
    im.EndCombo()
  end
  return contact
end

local function frictionTab(name, p, cp, cmpName)
  local contact = contactCombo(260)
  im.SameLine()
  im.SetNextItemWidth(180)
  im.SliderFloat('Max slip speed (m/s)', frictionRange, 2, 60, '%.0f')
  local series = {{label = name, color = colors.current, thick = 2.5, fn = function(v) return behavior.friction(p, v, contact) end}}
  if cp then series[#series + 1] = {label = cmpName, color = colors.compare, fn = function(v) return behavior.friction(cp, v, contact) end} end
  chart('##frictionChart', 260, {
    xMax = frictionRange[0], xName = 'Slip speed', xUnit = 'm/s', yName = 'Friction coefficient (x strength)', series = series,
    vmarkers = {{at = behavior.effectiveStribeckVelocity(p, contact), label = 'Stribeck v (effective)'},
      {at = behavior.transitionSpeed(p, contact), label = '90% sliding', row = 1}},
    hmarkers = {{at = p.strength * p.staticFrictionCoefficient, label = 'static'}, {at = p.strength * p.slidingFrictionCoefficient, label = 'sliding'}}
  })
  wrapped(string.format('Grip at each slip speed: starts at static friction, falls toward sliding friction, and rises again with hydrodynamic friction. '
    .. 'The tire sets the shape: with this contact the drop happens around %.2f x the Stribeck velocity (measured in game). '
    .. 'Tire load sensitivity is not included.', behavior.stribeckVelScale * contact.velMult))
  im.Spacing()
  local s, cs = behavior.summary(p, contact), cp and behavior.summary(cp, contact)
  local rows = {
    {label = name .. ' peak', value = s.peakGrip, color = colors.current},
    {label = name .. ' sliding', value = s.slidingGrip, color = colors.current}
  }
  if cs then
    table.insert(rows, 2, {label = cmpName .. ' peak', value = cs.peakGrip, color = colors.compare})
    rows[#rows + 1] = {label = cmpName .. ' sliding', value = cs.slidingGrip, color = colors.compare}
  end
  bars('##gripBars', rows)
  im.Spacing()
  local flags = im.TableFlags_Borders + im.TableFlags_RowBg
  if im.BeginTable('##frictionSummary', cs and 3 or 2, flags) then
    im.TableSetupColumn('Friction')
    im.TableSetupColumn(name)
    if cs then im.TableSetupColumn(cmpName) end
    im.TableHeadersRow()
    local function row(label, key, suffix, percent)
      im.TableNextRow()
      im.TableNextColumn(); text(label)
      local function value(summary) return percent and string.format('%.0f%%', summary[key] * 100) or (fmt(summary[key]) .. (suffix or '')) end
      im.TableNextColumn(); text(value(s))
      if cs then im.TableNextColumn(); text(value(cs)) end
    end
    row('Peak grip (standing / no slip)', 'peakGrip')
    row('Sliding grip', 'slidingGrip')
    row('Grip lost when breaking loose', 'gripDrop', nil, true)
    row('90% of the way to sliding at', 'transitionSpeed', ' m/s')
    row('Grip at 10 m/s slip', 'grip10')
    row('Grip at 30 m/s slip', 'grip30')
    im.EndTable()
  end
end

local function softGroundTab(name, p, cp, cmpName)
  local s = behavior.summary(p)
  if not s.fluidActive then
    im.TextColored(im.ImVec4(1, 0.75, 0.3, 1), 'Default depth is 0: no fluid layer. Measured in game: every soft-ground value then has no effect.')
  end
  wrapped(behavior.flowType(p))
  im.SetNextItemWidth(220)
  im.SliderFloat('Max speed (m/s)', fluidRange, 0.5, 30, '%.1f')
  local series = {
    {label = name .. ' down / sideways (K * v^n)', color = colors.current, thick = 2.5, fn = function(v) return behavior.dragStress(p, v) end},
    {label = name .. ' moving up (x ' .. fmt(behavior.upwardDragFactor(p)) .. ')', color = colors.upward, fn = function(v) return behavior.dragStress(p, v, 'up') end}
  }
  if cp then series[#series + 1] = {label = cmpName .. ' down / sideways', color = colors.compare, fn = function(v) return behavior.dragStress(cp, v) end} end
  chart('##fluidChart', 240, {
    xMax = fluidRange[0], xName = 'Surface speed through fluid', xUnit = 'm/s', yName = 'Drag stress (Pa = N per m2 of surface)', series = series
  })
  wrapped('Drag on each m2 of vehicle surface (triangles) pushing through the fluid. Flow consistency scales it and flow behavior bends it. '
    .. 'Drag anisotropy reduces it only for surfaces moving up. Bare nodes feel no fluid, and fluid density adds no speed drag.')
  im.Spacing(); im.Separator(); text('Fluid layer depth and buoyancy')
  im.SetNextItemWidth(220)
  im.SliderFloat('Floating body load (kg per m2)', floatLoad, 10, 1000, '%.0f')
  depthDiagram('##depthDiagram', p, cp, cmpName, floatLoad[0])
  if s.fluidActive then
    local sink, grounded = behavior.floatDepth(p, floatLoad[0])
    wrapped(string.format('The hard ground is %s m below the terrain surface; tires and parts without enough buoyant surface sink to it. '
      .. 'Fluid density gives buoyancy: pressure grows to %s Pa at the bottom. A closed body with %s kg per m2 of flat underside %s.',
      fmt(p.defaultDepth), fmt(s.hydrostatic), fmt(floatLoad[0]),
      grounded and 'sinks to the hard ground' or ('floats ' .. fmt(sink * 100) .. ' cm deep')))
  end
  im.Spacing(); im.Separator(); text('Drag anisotropy')
  im.ProgressBar(math.min(math.max(p.dragAnisotropy, 0), 1), vec(-1, 0), fmt(p.dragAnisotropy))
  wrapped(string.format('Surfaces moving up get %.0f%% of the drag; moving down or sideways keeps the full drag. '
    .. '0 = same both ways, 1 = no upward drag (measured for 0 to 1).', behavior.upwardDragFactor(p) * 100))
  im.Spacing(); im.Separator(); text('Shear strength: ' .. fmt(p.shearStrength))
  wrapped('No measurable effect in BeamNG 0.40.4 tests (horizontal or vertical drag, static support).')
end

-- Wheel at speed: one tire rolling straight ahead through the selected groundmodel.
local wheelSpeed = im.FloatPtr(50) -- km/h
local wheelLoad = im.FloatPtr(400) -- kg on this wheel
local wheelDiameter = im.FloatPtr(0.7)
local wheelWidth = im.FloatPtr(0.22)
local wheelSlip = im.FloatPtr(0) -- percent of speed
local wheelCache = {}

local function wheelOpts(speed)
  return {speed = speed, load = wheelLoad[0], radius = wheelDiameter[0] / 2, width = wheelWidth[0],
    slip = wheelSlip[0] / 100, contact = contactKey}
end

-- Wheel results at evenly spaced speeds for the charts, recomputed only when inputs change.
local function wheelSeries(key, p, maxKmh)
  local parts = {maxKmh, wheelLoad[0], wheelDiameter[0], wheelWidth[0], wheelSlip[0], contactKey}
  for _, field in ipairs(model.fields) do
    if field.kind == 'number' then parts[#parts + 1] = p[field.key] end
  end
  local signature = table.concat(parts, '|')
  local cached = wheelCache[key]
  if cached and cached.signature == signature then return cached end
  cached = {signature = signature, maxKmh = maxKmh, n = 60, points = {}}
  for i = 0, cached.n do cached.points[i] = behavior.wheel(p, wheelOpts(maxKmh * i / cached.n / 3.6)) end
  wheelCache[key] = cached
  return cached
end

local function sampled(series, field, kmh, scale)
  local x = math.min(math.max(kmh / series.maxKmh, 0), 1) * series.n
  local i = math.floor(x)
  local j = math.min(i + 1, series.n)
  local a, b = series.points[i][field], series.points[j][field]
  return (a + (b - a) * (x - i)) * (scale or 1)
end

local function arrow(dl, x1, y1, x2, y2, color)
  local dx, dy = x2 - x1, y2 - y1
  local length = math.sqrt(dx * dx + dy * dy)
  if length < 2 then return end
  local ux, uy = dx / length, dy / length
  local head = math.min(8, length * 0.5)
  im.ImDrawList_AddLine(dl, vec(x1, y1), vec(x2 - ux * head, y2 - uy * head), color, 2.5)
  im.ImDrawList_AddTriangleFilled(dl, vec(x2, y2), vec(x2 - ux * head - uy * head * 0.6, y2 - uy * head + ux * head * 0.6),
    vec(x2 - ux * head + uy * head * 0.6, y2 - uy * head - ux * head * 0.6), color)
end

-- Side view: fluid layer, hard ground, the wheel at its sinkage, pressure on the submerged
-- tread and the forces on the wheel. Travel is to the right.
local function wheelDiagram(id, p, w)
  local width, height = math.max(300, im.GetContentRegionAvail().x), 240
  local origin = im.GetCursorScreenPos()
  im.InvisibleButton(id, vec(width, height))
  local dl = im.GetWindowDrawList()
  local r = w.radius
  local extent = math.max(2 * r - w.sink + w.depth, 2 * r) + 0.1
  local scale = (height - 46) / extent
  local left, right = origin.x + 8, origin.x + width - 8
  local groundY = origin.y + height - 14
  local surfaceY = groundY - w.depth * scale
  im.ImDrawList_AddRectFilled(dl, vec(left, groundY), vec(right, groundY + 10), colors.ground)
  if w.depth > 0 then
    im.ImDrawList_AddRectFilled(dl, vec(left, surfaceY), vec(right, groundY), colors.fluid)
    im.ImDrawList_AddText1(dl, vec(left + 4, groundY - 15), colors.dim, 'hard ground')
  end
  im.ImDrawList_AddLine(dl, vec(left, surfaceY), vec(right, surfaceY), colors.axis, 1)
  im.ImDrawList_AddText1(dl, vec(left + 4, surfaceY - 16), colors.dim, 'terrain surface')

  local cx, rs = origin.x + width * 0.45, r * scale
  local cy = surfaceY + w.sink * scale - rs
  local function rim(angle, radius) return cx + radius * math.sin(angle), cy + radius * math.cos(angle) end
  im.ImDrawList_AddCircle(dl, vec(cx, cy), rs, colors.tire, 64, 3)
  im.ImDrawList_AddCircle(dl, vec(cx, cy), rs * 0.55, colors.tire, 32, 1.5)

  -- Submerged tread with ticks showing the drag stress on each part.
  if w.submergedAngle > 0 then
    local steps, limit = 24, w.submergedAngle
    local stresses, maxStress = {}, 0
    for i = 0, steps - 1 do
      local angle = -limit + (i + 0.5) * 2 * limit / steps
      stresses[i] = behavior.dragStress(p, math.abs(w.speed * math.sin(angle)), angle < 0 and 'up' or 'down')
      maxStress = math.max(maxStress, stresses[i])
    end
    for i = 0, steps - 1 do
      local a0, a1 = -limit + i * 2 * limit / steps, -limit + (i + 1) * 2 * limit / steps
      local x0, y0 = rim(a0, rs)
      local x1, y1 = rim(a1, rs)
      im.ImDrawList_AddLine(dl, vec(x0, y0), vec(x1, y1), colors.current, 4)
      if maxStress > 0 and i % 2 == 0 then
        local angle = (a0 + a1) / 2
        local tx, ty = rim(angle, rs + 4 + 20 * stresses[i] / maxStress)
        local hx, hy = rim(angle, rs + 3)
        arrow(dl, tx, ty, hx, hy, colors.marker)
      end
    end
  end

  -- Forces, scaled to the wheel weight.
  local k = w.weight > 0 and 70 / w.weight or 0
  local function len(force) return math.min(math.abs(force) * k, 120) end
  arrow(dl, cx, cy, cx, cy + len(w.weight), colors.dim)
  im.ImDrawList_AddText1(dl, vec(cx + 6, cy + len(w.weight) - 14), colors.dim, 'weight ' .. fmt(w.weight) .. ' N')
  local fluidUp = w.buoyancy + w.lift
  if fluidUp > 1 then
    arrow(dl, cx - 8, cy, cx - 8, cy - len(fluidUp), colors.compare)
    im.ImDrawList_AddText1(dl, vec(cx - 8 - im.CalcTextSize('fluid carries ' .. fmt(fluidUp) .. ' N').x - 6, cy - len(fluidUp)),
      colors.compare, 'fluid carries ' .. fmt(fluidUp) .. ' N')
  end
  if w.drag > 1 then
    local x = cx - rs - 6
    arrow(dl, x, cy - 10, x - len(w.drag), cy - 10, colors.current)
    im.ImDrawList_AddText1(dl, vec(x - len(w.drag) - im.CalcTextSize('drag ' .. fmt(w.drag) .. ' N').x - 4, cy - 18),
      colors.current, 'drag ' .. fmt(w.drag) .. ' N')
  end
  if w.support > 1 then
    local x = cx + rs + 24
    arrow(dl, x, groundY, x, groundY - len(w.support), colors.grip)
    im.ImDrawList_AddText1(dl, vec(x + 6, groundY - len(w.support)), colors.grip, 'ground pushes up ' .. fmt(w.support) .. ' N')
  end
  local travel = string.format('travel %.0f km/h', w.speed * 3.6)
  local tx = right - im.CalcTextSize(travel).x - 34
  im.ImDrawList_AddText1(dl, vec(tx, origin.y + 4), colors.text, travel)
  arrow(dl, right - 30, origin.y + 11, right - 4, origin.y + 11, colors.text)
end

local function signed(v) return (v >= 0 and '+' or '') .. fmt(v) end

-- Everything that speed changes, for this model and the comparison.
local function wheelTable(w, w0, cw, cmpName)
  local function sinkText(x)
    if x.depth <= 0 then return 'on the surface (no fluid layer)' end
    return fmt(x.sink * 100) .. ' cm deep, ' .. (x.floating and 'floating' or 'on hard ground')
  end
  local function newtons(field) return function(x, base)
    local value = fmt(x[field]) .. ' N'
    if base and math.abs(x[field] - base[field]) > 0.5 then value = value .. '  (' .. signed(x[field] - base[field]) .. ')' end
    return value
  end end
  local rows = {
    {'How deep the wheel sits', sinkText,
      'Tire bottom below the terrain surface. The hard ground is at the fluid depth; a wheel that floats has no grip.'},
    {'Fluid drag on the wheel', newtons('drag'),
      'Resistance from pushing the tire through the fluid. Slows the vehicle like extra rolling resistance.'},
    {'Drag compared with wheel weight', function(x) return string.format('%.1f%%', x.dragShare * 100) end,
      'Push needed to keep rolling, as a share of the weight on this wheel.'},
    {'Power to keep this wheel moving', function(x) return string.format('%.1f kW (%.1f hp)', x.dragPower / 1000, x.dragPower / 745.7) end,
      'Engine power used only to overcome this drag at this speed.'},
    {'Lift from the fluid', newtons('lift'),
      'Upward push because the tire front meets more drag than the rear (drag anisotropy). Raises the wheel as speed grows.'},
    {'Buoyancy', newtons('buoyancy'),
      'Upward push from fluid density on the submerged part of the tire. Changes only when the wheel sits higher or lower.'},
    {'Weight on the hard ground', function(x, base)
      local value = fmt(x.support) .. ' N (' .. string.format('%.0f%%', x.weight > 0 and x.support / x.weight * 100 or 0) .. ')'
      if base and math.abs(x.support - base.support) > 0.5 then value = value .. '  (' .. signed(x.support - base.support) .. ')' end
      return value
    end, 'What the tire still presses onto the hard ground. Only this part makes grip.'},
    {'Wheel slip speed', function(x) return fmt(x.slipSpeed) .. ' m/s' end,
      'How fast the tire surface slides over the ground: the slip setting x speed.'},
    {'Tire state', function(x) return x.state end,
      'Where the tire is on the friction curve at this slip.'},
    {'Grip coefficient', function(x)
      local value = string.format('%.3f', x.mu)
      if x.hydroShare > 0.0005 then value = value .. string.format(' (incl. +%.3f hydrodynamic)', x.hydroShare) end
      return value
    end, 'Friction coefficient at this slip speed. Hydrodynamic friction adds more as slip speed grows.'},
    {'Grip force at this slip', function(x) return fmt(x.grip) .. ' N (' .. string.format('%.2f g', x.gripG) .. ')' end,
      'Accelerating or braking force the tire can make now. In g: how hard this wheel could push its own load.'},
    {'Best grip (ideal slip)', function(x) return fmt(x.peakGrip) .. ' N (' .. string.format('%.2f g', x.peakGripG) .. ')' end,
      'The most the tire can make at this speed with the best slip.'},
    {'Grip left after drag', function(x)
      return fmt(x.pushMargin) .. ' N, ' .. (x.pushMargin >= 0 and 'can accelerate' or 'bogs down')
    end, 'Best grip minus fluid drag. Negative means the wheel cannot push itself through at this speed.'}
  }
  local flags = im.TableFlags_Borders + im.TableFlags_RowBg
  if not im.BeginTable('##wheelTable', cw and 4 or 3, flags) then return end
  im.TableSetupColumn('At this speed')
  im.TableSetupColumn('This model (change vs standing)')
  if cw then im.TableSetupColumn(cmpName) end
  im.TableSetupColumn('What it means')
  im.TableHeadersRow()
  for _, row in ipairs(rows) do
    im.TableNextRow()
    im.TableNextColumn(); text(row[1])
    im.TableNextColumn(); text(row[2](w, w0))
    if cw then im.TableNextColumn(); text(row[2](cw)) end
    im.TableNextColumn(); wrapped(row[3])
  end
  im.EndTable()
end

local function wheelTab(name, p, cp, cmpName)
  wrapped('One tire rolling straight ahead through this ground. Move the speed slider: every value below updates for that speed. '
    .. 'Predicted from the measured rules. Checked on a racetruck and a UTV: drag within about 20% at 0.1 m depth, '
    .. 'up to 1.8x too high in shallow sand at speed, and real tires lose about half the grip shown here to buoyancy '
    .. '(docs/groundmodel-design-guide.md).')
  im.SetNextItemWidth(-160)
  im.SliderFloat('Speed (km/h)', wheelSpeed, 0, 200, '%.0f km/h')
  local speed = wheelSpeed[0] / 3.6
  im.SameLine(); text(string.format('%.1f m/s', speed))
  im.SetNextItemWidth(200); im.SliderFloat('Load on wheel (kg)', wheelLoad, 50, 1500, '%.0f kg')
  im.SameLine(); im.SetNextItemWidth(200); im.SliderFloat('Wheel slip (%)', wheelSlip, 0, 100, '%.0f%%')
  im.SetNextItemWidth(200); im.SliderFloat('Tire diameter (m)', wheelDiameter, 0.3, 1.6, '%.2f m')
  im.SameLine(); im.SetNextItemWidth(200); im.SliderFloat('Tire width (m)', wheelWidth, 0.08, 0.6, '%.2f m')
  contactCombo(260)

  local w = behavior.wheel(p, wheelOpts(speed))
  local w0 = behavior.wheel(p, wheelOpts(0))
  local cw = cp and behavior.wheel(cp, wheelOpts(speed))
  local good, bad, calm = im.ImVec4(0.45, 0.9, 0.45, 1), im.ImVec4(1, 0.45, 0.35, 1), im.ImVec4(0.75, 0.75, 0.75, 1)
  if w.depth <= 0 then
    im.TextColored(calm, string.format('Hard surface: no fluid, so speed adds no drag or lift. Grip at this slip: %s N (%.2f g).', fmt(w.grip), w.gripG))
  elseif w.floating then
    im.TextColored(bad, 'Floating: the fluid carries the whole wheel, so the tire never reaches the hard ground and has no grip.')
  elseif w.pushMargin < 0 then
    im.TextColored(bad, string.format('Bogs down: fluid drag (%s N) is more than the best grip this wheel can make (%s N).', fmt(w.drag), fmt(w.peakGrip)))
  else
    im.TextColored(good, string.format('Rolls through: drag takes %.1f%% of the wheel weight, and %s N of grip is left to accelerate or brake.',
      w.dragShare * 100, fmt(w.pushMargin)))
  end
  wheelDiagram('##wheelDiagram', p, w)
  im.Spacing()
  wheelTable(w, w0, cw, cmpName)

  im.Spacing(); im.Separator(); text('Across speeds (the line marks the slider speed)')
  local maxKmh = wheelSpeed[0] > 100 and 200 or 120
  local ws = wheelSeries('current', p, maxKmh)
  local cs = cp and wheelSeries('compare', cp, maxKmh)
  local marker = {{at = wheelSpeed[0], label = 'slider'}}
  local forces = {
    {label = name .. ' drag', color = colors.current, thick = 2.5, fn = function(x) return sampled(ws, 'drag', x) end},
    {label = name .. ' best grip', color = colors.grip, fn = function(x) return sampled(ws, 'peakGrip', x) end},
    {label = name .. ' lift', color = colors.upward, fn = function(x) return sampled(ws, 'lift', x) end}
  }
  if cs then forces[#forces + 1] = {label = cmpName .. ' drag', color = colors.compare, fn = function(x) return sampled(cs, 'drag', x) end} end
  chart('##wheelForces', 200, {xMax = maxKmh, xName = 'Speed', xUnit = 'km/h', yName = 'Force on the wheel (N)', series = forces, vmarkers = marker})
  local sinkSeries = {{label = name, color = colors.current, thick = 2.5, fn = function(x) return sampled(ws, 'sink', x, 100) end}}
  if cs then sinkSeries[#sinkSeries + 1] = {label = cmpName, color = colors.compare, fn = function(x) return sampled(cs, 'sink', x, 100) end} end
  chart('##wheelSink', 170, {xMax = maxKmh, xName = 'Speed', xUnit = 'km/h', yName = 'How deep the wheel sits (cm)', series = sinkSeries,
    vmarkers = marker, hmarkers = p.defaultDepth > 0 and {{at = p.defaultDepth * 100, label = 'hard ground'}} or nil})
end

-- ctx: {name, kind, data, candidates = {{label, data}}}. Returns nothing.
function M.draw(ctx)
  palette()
  if not ctx or type(ctx.data) ~= 'table' then
    wrapped('Select a groundmodel in the Groundmodel Studio to see how it behaves.')
    return
  end
  local p = behavior.params(ctx.data)
  local function comparison()
    for _, candidate in ipairs(ctx.candidates or {}) do
      if candidate.label == compareLabel and type(candidate.data) == 'table' then return behavior.params(candidate.data) end
    end
  end
  local name = ctx.name
  text(name .. '   ' .. (ctx.kind or ''))
  im.SameLine()
  im.SetNextItemWidth(220)
  if im.BeginCombo('Compare with', comparison() and compareLabel or 'None') then
    if im.Selectable1('None', not comparison()) then compareLabel = nil end
    for _, candidate in ipairs(ctx.candidates or {}) do
      if im.Selectable1(candidate.label, candidate.label == compareLabel) then compareLabel = candidate.label end
    end
    im.EndCombo()
  end
  local cp = comparison()
  im.TextColored(im.ImVec4(0.7, 0.7, 0.7, 1), 'Curves fitted to in-game measurements (BeamNG 0.40.4). Tire load sensitivity and vehicle setup also affect real grip.')
  if im.BeginTabBar('##behaviorTabs') then
    if im.BeginTabItem('Friction') then frictionTab(name, p, cp, compareLabel); im.EndTabItem() end
    if im.BeginTabItem('Soft ground') then softGroundTab(name, p, cp, compareLabel); im.EndTabItem() end
    if im.BeginTabItem('Wheel at speed') then wheelTab(name, p, cp, compareLabel); im.EndTabItem() end
    if im.BeginTabItem('All values') then compareTable(p, cp, compareLabel); im.EndTabItem() end
    im.EndTabBar()
  end
end

return M
