-- Ground Model Behavior window: charts for the groundmodel selected in the
-- Groundmodel Studio. Drawn with the ImGui draw list; values come from behavior.lua.
local M = {}
local im = ui_imgui
local behavior = require('ge/extensions/groundmodelStudio/behavior')
local model = require('ge/extensions/groundmodelStudio/model')
local units = require('ge/extensions/groundmodelStudio/units')

-- Slider values are kept in SI (m/s, kg, m, kg/m2) and shown in the game's display units.
local compareLabel = '(ASPHALT)'
local frictionRange = im.FloatPtr(20)
local fluidRange = im.FloatPtr(5)
local floatLoad = im.FloatPtr(150) -- kg per m2 of flat underside, for the floating line
local frictionLoad = im.FloatPtr(500) -- kg on one tire, for the load-sensitive tire curve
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

-- A value converted from SI to the game's display unit, with its unit label.
local function u(kind, si) return fmt(units.value(kind, si)) .. ' ' .. units.label(kind) end

-- Slider over an SI value, shown and dragged in the game's display unit.
local unitTemp = im.FloatPtr(0)
local function unitSlider(label, ptr, minSI, maxSI, kind, decimals)
  local factor = units.factor(kind)
  unitTemp[0] = ptr[0] * factor
  local changed = im.SliderFloat(label, unitTemp, minSI * factor, maxSI * factor,
    '%.' .. (decimals or 0) .. 'f ' .. units.label(kind))
  if changed then ptr[0] = unitTemp[0] / factor end
  return changed
end

-- Wrap an SI function for a chart whose axes are in display units.
local function inUnits(xKind, yKind, fn)
  local xf = xKind and units.factor(xKind) or 1
  local yf = yKind and units.factor(yKind) or 1
  return function(x) return fn(x / xf) * yf end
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
-- vmarkers/hmarkers {at, label}. Negative values get room below a zero line.
-- Hover shows a crosshair and every series value.
local function chart(id, height, opts)
  local width = math.max(260, im.GetContentRegionAvail().x)
  local origin = im.GetCursorScreenPos()
  im.InvisibleButton(id, vec(width, height))
  local hovered = im.IsItemHovered()
  local dl = im.GetWindowDrawList()
  local x0, y0, x1, y1 = origin.x + 58, origin.y + 8, origin.x + width - 12, origin.y + height - 34
  local xMax = math.max(opts.xMax, 1e-3)

  local yMax, yMin = 0, 0
  for _, s in ipairs(opts.series) do
    s.points = {}
    for i = 0, samples do
      local y = s.fn(xMax * i / samples)
      s.points[i] = finite(y) and y or 0
      yMax = math.max(yMax, s.points[i])
      yMin = math.min(yMin, s.points[i])
    end
  end
  for _, m in ipairs(opts.hmarkers or {}) do if finite(m.at) then yMax = math.max(yMax, m.at) end end
  yMax = yMax > 0 and yMax * 1.12 or (yMin < 0 and 0 or 1)
  yMin = yMin * 1.12
  local span = yMax - yMin
  local function sx(x) return x0 + (x1 - x0) * x / xMax end
  local function sy(y) return y1 - (y1 - y0) * math.min(math.max((y - yMin) / span, 0), 1) end

  im.ImDrawList_AddRectFilled(dl, vec(x0, y0), vec(x1, y1), colors.bg)
  for i = 0, 4 do
    local gy = y0 + (y1 - y0) * i / 4
    im.ImDrawList_AddLine(dl, vec(x0, gy), vec(x1, gy), colors.grid)
    im.ImDrawList_AddText1(dl, vec(origin.x + 2, gy - 7), colors.dim, fmt(yMax - span * i / 4))
  end
  if yMin < 0 then im.ImDrawList_AddLine(dl, vec(x0, sy(0)), vec(x1, sy(0)), colors.axis) end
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
    if finite(m.at) and m.at <= yMax and m.at >= yMin then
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
    im.ImDrawList_AddText1(dl, vec(left + 6, top - 16), colors.text, 'Terrain surface (fluid top), ' .. u('shortLength', depth) .. ' deep')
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
    local label = cmpName .. ': ' .. u('shortLength', cmpDepth)
    im.ImDrawList_AddText1(dl, vec(right - 8 - im.CalcTextSize(label).x, y - 16), colors.compare, label)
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
  unitSlider('Max slip speed', frictionRange, 2, 60, 'speed')
  im.SameLine()
  im.SetNextItemWidth(180)
  unitSlider('Load on tire', frictionLoad, 50, 1500, 'mass')
  if im.IsItemHovered() then im.SetTooltip('Weight on one tire, for the tire curve: lighter tires grip more (tire load sensitivity).') end
  local factor = behavior.loadFactor(contact, frictionLoad[0] * behavior.gravity)
  local series = {{label = name, color = colors.current, thick = 2.5, fn = inUnits('speed', nil, function(v) return behavior.friction(p, v, contact) end)}}
  if contact.loadSensitivity then
    series[#series + 1] = {label = string.format('%s, tire at %s (x%.2f)', name, u('mass', frictionLoad[0]), factor), color = colors.grip,
      fn = inUnits('speed', nil, function(v) return behavior.friction(p, v, contact) * factor end)}
  end
  if cp then series[#series + 1] = {label = cmpName, color = colors.compare, fn = inUnits('speed', nil, function(v) return behavior.friction(cp, v, contact) end)} end
  chart('##frictionChart', 260, {
    xMax = units.value('speed', frictionRange[0]), xName = 'Slip speed', xUnit = units.label('speed'), yName = 'Friction coefficient (x strength)', series = series,
    vmarkers = {{at = units.value('speed', behavior.effectiveStribeckVelocity(p, contact)), label = 'Stribeck v (effective)'},
      {at = units.value('speed', behavior.transitionSpeed(p, contact)), label = '90% sliding', row = 1}},
    hmarkers = {{at = p.strength * p.staticFrictionCoefficient, label = 'static'}, {at = p.strength * p.slidingFrictionCoefficient, label = 'sliding'}}
  })
  wrapped(string.format('Grip at each slip speed: starts at static friction, falls toward sliding friction, and rises again with hydrodynamic friction. '
    .. 'The tire sets the shape: with this contact the drop happens around %.2f x the Stribeck velocity (measured in game). '
    .. 'Slip speed is how fast the tread slides over the ground, braking or spinning: a locked wheel slides at the vehicle speed, a spinning '
    .. 'one at its wheelspin. Checked on a pickup on hard ground: locked-wheel and wheelspin grip follow this curve within about 8%%, times the '
    .. 'tire factor for its load. Tire size and width (0.63-0.80 m, 185-235 mm) made no measurable difference.', behavior.stribeckVelScale * contact.velMult))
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
    local function row(label, key, format)
      im.TableNextRow()
      im.TableNextColumn(); text(label)
      local function value(summary) return format and format(summary[key]) or fmt(summary[key]) end
      im.TableNextColumn(); text(value(s))
      if cs then im.TableNextColumn(); text(value(cs)) end
    end
    row('Peak grip (standing / no slip)', 'peakGrip')
    row('Sliding grip', 'slidingGrip')
    row('Grip lost when breaking loose', 'gripDrop', function(v) return string.format('%.0f%%', v * 100) end)
    row('90% of the way to sliding at', 'transitionSpeed', function(v) return u('speed', v) end)
    row('Grip at ' .. u('speed', 10) .. ' slip', 'grip10')
    row('Grip at ' .. u('speed', 30) .. ' slip', 'grip30')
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
  unitSlider('Max speed', fluidRange, 0.5, 30, 'speed', 1)
  local diagonal = math.sqrt(0.5)
  local series = {
    {label = name .. ' down / sideways / sliding (K * v^n)', color = colors.current, thick = 2.5, fn = inUnits('speed', 'pressure', function(v) return behavior.dragStress(p, v) end)},
    {label = name .. ' 45 deg up', color = colors.grip, fn = inUnits('speed', 'pressure', function(v) return behavior.dragStress(p, v, diagonal) end)},
    {label = name .. ' straight up (x ' .. fmt(behavior.upwardDragFactor(p)) .. ')', color = colors.upward, fn = inUnits('speed', 'pressure', function(v) return behavior.dragStress(p, v, 'up') end)}
  }
  if cp then series[#series + 1] = {label = cmpName .. ' down / sideways / sliding', color = colors.compare, fn = inUnits('speed', 'pressure', function(v) return behavior.dragStress(cp, v) end)} end
  chart('##fluidChart', 240, {
    xMax = units.value('speed', fluidRange[0]), xName = 'Surface speed through fluid', xUnit = units.label('speed'),
    yName = 'Drag stress on the surface (' .. units.label('pressure') .. ')', series = series
  })
  wrapped('Drag pressure on vehicle surfaces (triangles) moving through the fluid, against their motion. Measured in game: it is the same '
    .. 'whether a surface moves along its normal, slides along its own plane or moves at an angle, so a spinning tire drags the fluid and '
    .. 'gets pushed forward by it. Flow consistency scales it and flow behavior bends it. Drag anisotropy reduces it by its share of upward '
    .. 'motion. Bare nodes feel no fluid, and fluid density adds no speed drag.')
  im.Spacing(); im.Separator(); text('Fluid layer depth and buoyancy')
  im.SetNextItemWidth(220)
  unitSlider('Floating body load', floatLoad, 10, 1000, 'arealLoad')
  depthDiagram('##depthDiagram', p, cp, cmpName, floatLoad[0])
  if s.fluidActive then
    local sink, grounded = behavior.floatDepth(p, floatLoad[0])
    wrapped(string.format('The hard ground is %s below the terrain surface; tires and parts without enough buoyant surface sink to it. '
      .. 'Only weight on the hard ground makes ground grip: a floating tire has none, and moves only by spinning against the fluid. '
      .. 'Fluid density gives buoyancy: pressure grows to %s at the bottom. A closed body with %s of flat underside %s.',
      u('shortLength', p.defaultDepth), u('pressure', s.hydrostatic), u('arealLoad', floatLoad[0]),
      grounded and 'sinks to the hard ground' or ('floats ' .. u('shortLength', sink) .. ' deep')))
  end
  im.Spacing(); im.Separator(); text('Drag anisotropy')
  im.ProgressBar(math.min(math.max(p.dragAnisotropy, 0), 1), vec(-1, 0), fmt(p.dragAnisotropy))
  wrapped(string.format('Surfaces moving straight up get %.0f%% of the drag; moving down, sideways or sliding along themselves keeps the full drag. '
    .. 'In between it scales with the upward share of the motion: 45 degrees up gets %.0f%%. 0 = same both ways, 1 = no upward drag (measured for 0 to 1).',
    behavior.upwardDragFactor(p) * 100, behavior.upwardDragFactor(p, math.sqrt(0.5)) * 100))
  im.Spacing(); im.Separator(); text('Shear strength: ' .. fmt(p.shearStrength))
  wrapped('No measurable effect in BeamNG 0.40.4 tests (horizontal or vertical drag, static support).')
end

-- Wheel at speed: one tire moving straight ahead through the selected groundmodel.
local wheelSpeed = im.FloatPtr(50 / 3.6) -- m/s
local wheelLoad = im.FloatPtr(400) -- kg on this wheel
local tireDiameter = im.FloatPtr(0.724) -- m, overall tire diameter
-- Tread width follows the tire size: measured tires (UTV, racetruck, five pickup tires)
-- are 0.24-0.30 x their diameter.
local widthPerDiameter = 0.28
local wheelSize = im.FloatPtr(0.432) -- m, wheel (rim) diameter: the sidewalls run from it to the tread
-- Tire dimensions in metres; the wheel always stays smaller than the tire.
local function tire()
  return {diameter = tireDiameter[0], width = tireDiameter[0] * widthPerDiameter, rim = math.min(wheelSize[0], tireDiameter[0] * 0.95)}
end
local wheelSpin = im.FloatPtr(0) -- m/s the tread surface moves faster than the ground
local maxSpin = 30 -- m/s, range of the wheelspin chart and the best-push search
local wheelCache = {}

local function wheelOpts(speed, spin)
  local t = tire()
  return {speed = speed, load = wheelLoad[0], radius = t.diameter / 2, width = t.width,
    rim = t.rim / 2, spin = spin or wheelSpin[0], contact = contactKey}
end

-- Everything a wheel result depends on, so results are recomputed only when it changes.
local function signatureOf(p, extra)
  local t = tire()
  local parts = {wheelLoad[0], t.diameter, t.width, t.rim, wheelSpin[0], contactKey, extra or ''}
  for _, field in ipairs(model.fields) do
    if field.kind == 'number' then parts[#parts + 1] = p[field.key] end
  end
  return table.concat(parts, '|')
end

local function cached(key, signature, compute)
  local entry = wheelCache[key]
  if entry and entry.signature == signature then return entry.value end
  local value = compute()
  wheelCache[key] = {signature = signature, value = value}
  return value
end

-- Wheel results at evenly spaced speeds (at the slider wheelspin) for the charts.
local function wheelSeries(key, p, maxSpeed)
  return cached('speeds ' .. key, signatureOf(p, maxSpeed), function()
    local series = {maxSpeed = maxSpeed, n = 60, points = {}}
    for i = 0, series.n do series.points[i] = behavior.wheel(p, wheelOpts(maxSpeed * i / series.n)) end
    return series
  end)
end

-- Wheel results at one speed for wheelspin from 0 to maxSpin, with the best push.
local function spinSeries(key, p, speed)
  return cached('spin ' .. key, signatureOf(p, speed), function()
    local curve = behavior.spinCurve(p, wheelOpts(speed), maxSpin, 30)
    curve.maxSpeed = maxSpin -- x range for sampled()
    return curve
  end)
end

-- Interpolated SI value of a wheel result field at an SI x value (speed or wheelspin).
local function sampled(series, field, x)
  local t = math.min(math.max(x / series.maxSpeed, 0), 1) * series.n
  local i = math.floor(t)
  local j = math.min(i + 1, series.n)
  local a, b = series.points[i][field], series.points[j][field]
  return a + (b - a) * (t - i)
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

-- Side view: fluid layer, hard ground, the wheel at its sinkage, drag on the submerged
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
  im.ImDrawList_AddCircle(dl, vec(cx, cy), rs * w.rim / r, colors.tire, 32, 1.5)

  -- Submerged tread with ticks showing the drag stress on each part (its full velocity
  -- through the fluid: forward speed plus the tread turning at speed + wheelspin).
  if w.submergedAngle > 0 then
    local steps, limit = 24, w.submergedAngle
    local omega = w.surfaceSpeed / r
    local stresses, maxStress = {}, 0
    for i = 0, steps - 1 do
      local angle = -limit + (i + 0.5) * 2 * limit / steps
      local ux, uz = w.speed - omega * r * math.cos(angle), -omega * r * math.sin(angle)
      local speed = math.sqrt(ux * ux + uz * uz)
      stresses[i] = behavior.dragStress(p, speed, (speed > 0 and uz > 0) and uz / speed or 0)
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
  im.ImDrawList_AddText1(dl, vec(cx + 6, cy + len(w.weight) - 14), colors.dim, 'weight ' .. u('force', w.weight))
  local fluidUp = w.buoyancy + w.lift
  if fluidUp > 1 then
    arrow(dl, cx - 8, cy, cx - 8, cy - len(fluidUp), colors.compare)
    local label = 'fluid carries ' .. u('force', fluidUp)
    im.ImDrawList_AddText1(dl, vec(cx - 8 - im.CalcTextSize(label).x - 6, cy - len(fluidUp)), colors.compare, label)
  end
  if w.drag > 1 then
    local x = cx - rs - 6
    arrow(dl, x, cy - 10, x - len(w.drag), cy - 10, colors.current)
    local label = 'drag ' .. u('force', w.drag)
    im.ImDrawList_AddText1(dl, vec(x - len(w.drag) - im.CalcTextSize(label).x - 4, cy - 18), colors.current, label)
  elseif w.thrust > 1 then
    local x = cx + rs + 6
    arrow(dl, x, cy - 10, x + len(w.thrust), cy - 10, colors.grip)
    im.ImDrawList_AddText1(dl, vec(x + 4, cy - 30), colors.grip, 'fluid push ' .. u('force', w.thrust))
  end
  if w.support > 1 then
    local x = cx + rs + 24
    arrow(dl, x, groundY, x, groundY - len(w.support), colors.grip)
    im.ImDrawList_AddText1(dl, vec(x + 6, groundY - len(w.support)), colors.grip, 'ground pushes up ' .. u('force', w.support))
  end
  local travel = string.format('travel %.0f %s', units.value('speed', w.speed), units.label('speed'))
  if w.spin > 0 then travel = travel .. string.format(', tread %.0f %s', units.value('speed', w.surfaceSpeed), units.label('speed')) end
  local tx = right - im.CalcTextSize(travel).x - 34
  im.ImDrawList_AddText1(dl, vec(tx, origin.y + 4), colors.text, travel)
  arrow(dl, right - 30, origin.y + 11, right - 4, origin.y + 11, colors.text)
end

local function signed(v) return (v >= 0 and '+' or '') .. fmt(v) end
-- Force in display units, with the change from standing still when it differs.
local function forceWithChange(value, base)
  local out = u('force', value)
  if base and math.abs(value - base) > 0.5 then out = out .. '  (' .. signed(units.value('force', value - base)) .. ')' end
  return out
end

-- Everything that speed and wheelspin change, for this model and the comparison.
local function wheelTable(w, w0, cw, cmpName)
  local function sinkText(x)
    if x.depth <= 0 then return 'on the surface (no fluid layer)' end
    return u('shortLength', x.sink) .. ' deep, ' .. (x.floating and 'floating (no ground grip)' or 'on hard ground')
  end
  local function newtons(field) return function(x, base) return forceWithChange(x[field], base and base[field]) end end
  local function fluidText(x)
    if math.abs(x.fluidForce) < 0.5 then return 'none' end
    return u('force', math.abs(x.fluidForce)) .. (x.fluidForce < 0 and ' backward (drag)' or ' forward (push from wheelspin)')
  end
  local rows = {
    {'How deep the wheel sits', sinkText,
      'Tire bottom below the terrain surface. The hard ground is at the fluid depth; a wheel that floats gets no ground grip (measured).'},
    {'Fluid force on the wheel', fluidText,
      'The fluid acting on the tread and sidewalls. Backward (drag) when rolling; forward when the tire spins faster than it moves.'},
    {'Drag compared with wheel weight', function(x) return string.format('%.1f%%', x.dragShare * 100) end,
      'Push needed to keep rolling, as a share of the weight on this wheel.'},
    {'Power to keep this wheel moving', function(x) return u('power', x.dragPower) end,
      'Engine power used only to overcome this drag at this speed.'},
    {'Lift from the fluid', newtons('lift'),
      'Upward push because tire parts moving down meet more drag than parts moving up (drag anisotropy). Grows with speed and wheelspin.'},
    {'Buoyancy', newtons('buoyancy'),
      'Upward push from fluid density on the submerged part of the tire. Changes only when the wheel sits higher or lower.'},
    {'Weight on the hard ground', function(x, base)
      local share = string.format(' (%.0f%%)', x.weight > 0 and x.support / x.weight * 100 or 0)
      return u('force', x.support) .. share .. (base and math.abs(x.support - base.support) > 0.5
        and ('  (' .. signed(units.value('force', x.support - base.support)) .. ')') or '')
    end, 'What the tire still presses onto the hard ground. Only this part makes ground grip.'},
    {'Wheelspin', function(x) return u('speed', x.spin) .. ' (tread surface at ' .. u('speed', x.surfaceSpeed) .. ')' end,
      'How much faster the tire surface moves than the ground. It is the slip speed on the hard ground and drives the fluid push.'},
    {'Tire state', function(x) return x.state end,
      'Where the tire is on the friction curve at this wheelspin.'},
    {'Grip coefficient', function(x)
      local value = string.format('%.3f', x.mu)
      if x.hydroShare > 0.0005 then value = value .. string.format(' (incl. +%.3f hydrodynamic)', x.hydroShare) end
      if math.abs(x.tireFactor - 1) > 0.0005 then value = value .. string.format(' x %.2f tire = %.3f', x.tireFactor, x.mu * x.tireFactor) end
      return value
    end, 'Groundmodel friction at this slip speed, times the tire load sensitivity: lightly loaded tires grip more, heavily loaded ones less '
      .. '(measured on 7 tires; tire size and width made no difference). Hydrodynamic friction adds more as slip speed grows.'},
    {'Ground grip at this wheelspin', function(x) return u('force', x.grip) .. string.format(' (%.2f g)', x.gripG) end,
      'Force the hard ground can give the tire now; with no wheelspin, the static grip available. In g: how hard this wheel could push its own load.'},
    {'Total push at this wheelspin', function(x) return u('force', x.push) .. string.format(' (%.2f g)', x.weight > 0 and x.push / x.weight or 0) end,
      'Ground grip plus the fluid force. Positive: the wheel can drive itself forward; negative: it is held back.'},
    {'Best push (best wheelspin)', function(x)
      if not x.best then return '-' end
      return u('force', x.best.push) .. ' at ' .. u('speed', x.best.spin) .. ' wheelspin'
    end, 'The most forward push this wheel can make at this speed, for wheelspin up to ' .. u('speed', maxSpin) .. '.'},
    {'Best ground grip (ideal slip)', function(x) return u('force', x.peakGrip) .. string.format(' (%.2f g)', x.peakGripG) end,
      'The most the hard ground alone can give at this speed with the best slip.'}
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
  wrapped('One tire moving straight ahead through this ground. Move the sliders: every value below updates. '
    .. 'Built from the measured fluid rules and checked on a real UTV: thrust from a spinning tire within about 6%, sliding drag within 15%. '
    .. 'Rolling drag reads about 30% low at 5-10 m/s (real tires turn a little slower than they move, which adds drag) and 1.1-1.5x high '
    .. 'at 20 m/s in shallow sand, where real tires plane. Tire pressure changed the fluid forces by 10% or less, so it is not an input '
    .. '(docs/fluid-traction-measurements.md).')
  im.SetNextItemWidth(-160)
  unitSlider('Speed', wheelSpeed, 0, 200 / 3.6, 'speed')
  local speed = wheelSpeed[0]
  im.SetNextItemWidth(200); unitSlider('Load on wheel', wheelLoad, 50, 1500, 'mass')
  im.SameLine(); im.SetNextItemWidth(200); unitSlider('Wheelspin', wheelSpin, 0, maxSpin, 'speed', 1)
  if im.IsItemHovered() then im.SetTooltip('How much faster the tire surface moves than the ground. A spinning tire pushes on the fluid, even when it floats.') end
  im.SetNextItemWidth(200); unitSlider('Tire size', tireDiameter, 0.3, 1.6, 'shortLength', 1)
  if im.IsItemHovered() then
    im.SetTooltip(string.format('Overall tire diameter. Sets how much tread is in the fluid; the tread width is taken as %.2f x the size '
      .. '(%s here), like the measured tires. On hard ground, tire size and width made no measurable difference to grip.',
      widthPerDiameter, u('shortLength', tireDiameter[0] * widthPerDiameter)))
  end
  im.SameLine(); im.SetNextItemWidth(200); unitSlider('Wheel size', wheelSize, 0.2, 1.2, 'shortLength', 1)
  if im.IsItemHovered() then
    im.SetTooltip('Wheel (rim) diameter. The sidewalls run from the wheel to the tread, so a smaller wheel puts more sidewall in the fluid. '
      .. 'Kept below the tire size.')
  end
  contactCombo(260)

  local w = cached('w', signatureOf(p, speed), function() return behavior.wheel(p, wheelOpts(speed)) end)
  local w0 = cached('w0', signatureOf(p, 'standing'), function() return behavior.wheel(p, wheelOpts(0, 0)) end)
  local cw = cp and cached('cw', signatureOf(cp, speed), function() return behavior.wheel(cp, wheelOpts(speed)) end)
  local spins = spinSeries('current', p, speed)
  local cspins = cp and spinSeries('compare', cp, speed)
  w.best = spins.best
  if cw then cw.best = cspins.best end
  local best = spins.best
  local good, bad, warn, calm = im.ImVec4(0.45, 0.9, 0.45, 1), im.ImVec4(1, 0.45, 0.35, 1), im.ImVec4(1, 0.75, 0.3, 1), im.ImVec4(0.75, 0.75, 0.75, 1)
  local atLimit = best.spin >= maxSpin and ' (still rising at the end of the range)' or ''
  if w.depth <= 0 then
    im.TextColored(calm, string.format('Hard surface: no fluid, so speed adds no drag or lift. Grip at this wheelspin: %s (%.2f g).', u('force', w.grip), w.gripG))
  elseif w.floating and best.push > 0 then
    im.TextColored(warn, string.format('Floating: the tire never reaches the hard ground, so it gets no ground grip (measured). It still moves by spinning: '
      .. 'the fluid pushes the spinning tread forward, up to %s (%.2f g) at %s of wheelspin%s.',
      u('force', best.push), w.weight > 0 and best.push / w.weight or 0, u('speed', best.spin), atLimit))
  elseif w.floating then
    im.TextColored(bad, string.format('Floating with no ground grip, and no wheelspin beats the drag at this speed (best %s): the wheel bogs down.', u('force', best.push)))
  elseif best.push < 0 then
    im.TextColored(bad, string.format('Bogs down: fluid drag (%s) is more than the best push with any wheelspin (%s).', u('force', w.drag), u('force', best.push)))
  else
    im.TextColored(good, string.format('Rolls through: drag takes %.1f%% of the wheel weight; best push %s at %s of wheelspin%s.',
      w.dragShare * 100, u('force', best.push), u('speed', best.spin), atLimit))
  end
  wheelDiagram('##wheelDiagram', p, w)
  im.Spacing()
  wheelTable(w, w0, cw, cmpName)

  local spinX, spinUnit = units.value('speed', maxSpin), units.label('speed')
  im.Spacing(); im.Separator(); text('At this speed, by wheelspin (ground grip + fluid force = total push)')
  local function bySpin(series, field) return inUnits('speed', 'force', function(s) return sampled(series, field, s) end) end
  local spinLines = {
    {label = name .. ' total push', color = colors.current, thick = 2.5, fn = bySpin(spins, 'push')},
    {label = name .. ' ground grip', color = colors.grip, fn = bySpin(spins, 'grip')},
    {label = name .. ' fluid force (+ forward)', color = colors.upward, fn = bySpin(spins, 'fluidForce')}
  }
  if cspins then spinLines[#spinLines + 1] = {label = cmpName .. ' total push', color = colors.compare, fn = bySpin(cspins, 'push')} end
  chart('##wheelSpin', 200, {xMax = spinX, xName = 'Wheelspin', xUnit = spinUnit, yName = 'Force on the wheel (' .. units.label('force') .. ')',
    series = spinLines, vmarkers = {{at = units.value('speed', wheelSpin[0]), label = 'slider'}, {at = units.value('speed', best.spin), label = 'best', row = 1}}})

  im.Spacing(); im.Separator(); text('Across speeds at this wheelspin (the line marks the slider speed)')
  local maxSpeed = (wheelSpeed[0] > 100 / 3.6 and 200 or 120) / 3.6
  local ws = wheelSeries('current', p, maxSpeed)
  local cs = cp and wheelSeries('compare', cp, maxSpeed)
  local marker = {{at = units.value('speed', wheelSpeed[0]), label = 'slider'}}
  local function series(cache, field, yKind) return inUnits('speed', yKind, function(v) return sampled(cache, field, v) end) end
  local forces = {
    {label = name .. ' fluid force (+ forward)', color = colors.current, thick = 2.5, fn = series(ws, 'fluidForce', 'force')},
    {label = name .. ' ground grip', color = colors.grip, fn = series(ws, 'grip', 'force')},
    {label = name .. ' lift', color = colors.upward, fn = series(ws, 'lift', 'force')}
  }
  if cs then forces[#forces + 1] = {label = cmpName .. ' fluid force', color = colors.compare, fn = series(cs, 'fluidForce', 'force')} end
  local xMax, xUnit = units.value('speed', maxSpeed), units.label('speed')
  chart('##wheelForces', 200, {xMax = xMax, xName = 'Speed', xUnit = xUnit, yName = 'Force on the wheel (' .. units.label('force') .. ')',
    series = forces, vmarkers = marker})
  local sinkSeries = {{label = name, color = colors.current, thick = 2.5, fn = series(ws, 'sink', 'shortLength')}}
  if cs then sinkSeries[#sinkSeries + 1] = {label = cmpName, color = colors.compare, fn = series(cs, 'sink', 'shortLength')} end
  chart('##wheelSink', 170, {xMax = xMax, xName = 'Speed', xUnit = xUnit, yName = 'How deep the wheel sits (' .. units.label('shortLength') .. ')',
    series = sinkSeries, vmarkers = marker,
    hmarkers = p.defaultDepth > 0 and {{at = units.value('shortLength', p.defaultDepth), label = 'hard ground'}} or nil})
end

-- Corners and slopes: side grip by slip angle, peak side grip across speeds and the
-- steepest slopes, for the tire set in the Wheel at speed tab.
local cornerTire = behavior.tires[1].key
local maxAngle = 30 -- degrees, range of the slip-angle chart
local function cornerOpts(speed)
  local t = tire()
  return {speed = speed, load = wheelLoad[0], radius = t.diameter / 2, width = t.width, rim = t.rim / 2,
    contact = contactKey, tire = cornerTire}
end

local function tireCombo(width)
  local current = behavior.tireByKey[cornerTire] or behavior.tires[1]
  im.SetNextItemWidth(width)
  if im.BeginCombo('Tire type', current.label) then
    for _, option in ipairs(behavior.tires) do
      if im.Selectable1(option.label, option.key == current.key) then cornerTire = option.key end
      if im.IsItemHovered() then im.SetTooltip(option.help) end
    end
    im.EndCombo()
  end
end

local function cornerCurve(key, p, speed)
  return cached('corner ' .. key, signatureOf(p, cornerTire .. '|' .. speed), function()
    return behavior.corneringCurve(p, cornerOpts(speed), maxAngle, 30)
  end)
end

-- Peak side grip at evenly spaced speeds.
local function peakSeries(key, p, maxSpeed)
  return cached('peaks ' .. key, signatureOf(p, cornerTire .. '|' .. maxSpeed), function()
    local series = {maxSpeed = maxSpeed, n = 30, points = {}}
    for i = 0, series.n do
      local speed = math.max(maxSpeed * i / series.n, 0.5)
      local best = behavior.corneringCurve(p, cornerOpts(speed), maxAngle, 30).best
      series.points[i] = {total = best.total, angle = best.angle, radius = math.min(behavior.turnRadius(speed, best.total), 1e4)}
    end
    return series
  end)
end

local function slopeText(deg, share)
  return string.format('%.0f deg (%.0f%% grade, %.2f x the load)', deg, math.tan(math.rad(deg)) * 100, share)
end

local function cornersTab(name, p, cp, cmpName)
  wrapped('Cornering and climbing with the tire from the Wheel at speed tab. Measured on a pickup and a UTV held at set slip angles, '
    .. 'and on 10, 16 and 31 degree slopes (docs/cornering-climbing-measurements.md). Side grip follows the model within about 6% rms; '
    .. 'the pickup itself topped out near 0.82-0.9 g, and in sand it cornered 10-15% below the model (the UTV did not).')
  im.SetNextItemWidth(-160)
  unitSlider('Speed', wheelSpeed, 1, 200 / 3.6, 'speed')
  local speed = math.max(wheelSpeed[0], 0.5)
  im.SetNextItemWidth(200); unitSlider('Load on wheel', wheelLoad, 50, 1500, 'mass')
  im.SameLine(); im.SetNextItemWidth(200); unitSlider('Tire size', tireDiameter, 0.3, 1.6, 'shortLength', 1)
  tireCombo(260)
  im.SameLine()
  contactCombo(260)

  local curve = cornerCurve('current', p, speed)
  local ccurve = cp and cornerCurve('compare', cp, speed)
  local best = curve.best
  local good = im.ImVec4(0.45, 0.9, 0.45, 1)
  im.TextColored(good, string.format('Most side grip at %s: %.2f g at %.0f deg of slip angle. Tightest steady turn: %s radius.',
    u('speed', speed), best.total, best.angle, u('length', behavior.turnRadius(speed, best.total))))
  local function byAngle(c, field) return function(a) return sampled({maxSpeed = c.maxAngle, n = c.n, points = c.points}, field, a) end end
  local lines = {{label = name .. ' side grip', color = colors.current, thick = 2.5, fn = byAngle(curve, 'total')}}
  if p.defaultDepth > 0 then lines[#lines + 1] = {label = name .. ' from the fluid', color = colors.upward, fn = byAngle(curve, 'fluid')} end
  if ccurve then lines[#lines + 1] = {label = cmpName .. ' side grip', color = colors.compare, fn = byAngle(ccurve, 'total')} end
  chart('##cornerAngle', 220, {xMax = maxAngle, xName = 'Slip angle', xUnit = 'deg', yName = 'Side grip (g, per unit load)', series = lines,
    vmarkers = {{at = best.angle, label = 'most grip'}}})
  wrapped(string.format('Side grip builds with slip angle at the cornering stiffness of the tire (%.3f x load per degree for this tire), '
    .. 'then levels off at the friction of the ground. The tread slides sideways at about 0.9 x speed x sin(slip angle) (%s at the peak here), '
    .. 'and grip follows the friction curve at that slip speed, so the Stribeck velocity and the static-to-sliding drop decide how much '
    .. 'cornering grip is left at speed. Load moving to the outside tires lowers the tire factor (x%.2f at the peak).',
    best.stiffness * math.pi / 180, u('speed', best.slipSpeed), best.tireFactor))

  im.Spacing(); im.Separator(); text('Most side grip across speeds (the line marks the slider speed)')
  local maxSpeed = (wheelSpeed[0] > 100 / 3.6 and 200 or 120) / 3.6
  local peaks = peakSeries('current', p, maxSpeed)
  local cpeaks = cp and peakSeries('compare', cp, maxSpeed)
  local function bySpeed(series, field, yKind) return inUnits('speed', yKind, function(v) return sampled(series, field, v) end) end
  local peakLines = {{label = name, color = colors.current, thick = 2.5, fn = bySpeed(peaks, 'total')}}
  if cpeaks then peakLines[#peakLines + 1] = {label = cmpName, color = colors.compare, fn = bySpeed(cpeaks, 'total')} end
  local xMax, xUnit = units.value('speed', maxSpeed), units.label('speed')
  local marker = {{at = units.value('speed', wheelSpeed[0]), label = 'slider'}}
  chart('##cornerPeaks', 180, {xMax = xMax, xName = 'Speed', xUnit = xUnit, yName = 'Most side grip (g)', series = peakLines, vmarkers = marker,
    hmarkers = {{at = p.strength * p.staticFrictionCoefficient, label = 'static'}, {at = p.strength * p.slidingFrictionCoefficient, label = 'sliding'}}})
  wrapped('When static friction is above sliding friction, cornering grip falls with speed: the same slip angle slides the tread faster. '
    .. 'A flat friction curve (static = sliding) corners the same at every speed.')

  im.Spacing(); im.Separator(); text('Slopes')
  local climb = cached('climb', signatureOf(p, 'climb'), function() return behavior.climb(p, wheelOpts(behavior.climbSpeed)) end)
  local cclimb = cp and cached('cclimb', signatureOf(cp, 'climb'), function() return behavior.climb(cp, wheelOpts(behavior.climbSpeed)) end)
  local flags = im.TableFlags_Borders + im.TableFlags_RowBg
  if im.BeginTable('##climbTable', cclimb and 4 or 3, flags) then
    im.TableSetupColumn('Steepest slope')
    im.TableSetupColumn(name)
    if cclimb then im.TableSetupColumn(cmpName) end
    im.TableSetupColumn('What it means')
    im.TableHeadersRow()
    local rows = {
      {'Parked, brakes on', 'parked', 'parkedShare', 'Static grip on the hard ground. Steeper than this, a braked vehicle slides down.'},
      {'Climbing, best wheelspin', 'best', 'bestShare', 'With every wheel driven at its best slip (locked differentials or good traction control), '
        .. 'at a crawl, after the rolling resistance of the tire itself (' .. fmt(behavior.tireRolling) .. ' x load) and the fluid drag.'},
      {'Climbing, wheels spinning', 'spinning', 'spinningShare', string.format('Wheels spinning at %s, as with open differentials: one tire '
        .. 'per axle spins and the axle gets twice its push. Where grip rises with wheelspin the engine may run out first.', u('speed', behavior.climbSpin))}
    }
    -- In soft ground the fluid push of a spinning tire reads high in shallow layers, so the
    -- climbing rows also show the slope from ground grip alone.
    local function cell(c, row)
      local value = slopeText(c[row[2]], c[row[3]])
      local ground = c[row[2] .. 'Ground']
      if ground and c.fluidPush and math.abs(ground - c[row[2]]) > 0.5 then
        value = value .. string.format('; ground grip alone %.0f deg', ground)
      end
      return value
    end
    for _, row in ipairs(rows) do
      im.TableNextRow()
      im.TableNextColumn(); text(row[1])
      im.TableNextColumn(); text(cell(climb, row))
      if cclimb then im.TableNextColumn(); text(cell(cclimb, row)) end
      im.TableNextColumn(); wrapped(row[4])
    end
    im.EndTable()
  end
  if climb.fluidPush then
    im.TextColored(im.ImVec4(1, 0.75, 0.3, 1), 'Soft ground: read the climbing rows as an upper limit.')
    wrapped('They include the fluid push of spinning tires, which reads high in shallow layers (UTV at 0.1 m depth: 1.4 x the measured thrust). '
      .. 'A pickup in 0.08 m of sand measured 0.70 x its load of wheelspin traction, close to the ground grip alone. With a fluid layer, real '
      .. 'tires also gripped up to 17% less than the friction curve (pickup; the UTV lost little).')
  end
  wrapped('Measured on 10, 16 and 31 degree slopes: the load on the wheels is the weight x cos(slope), and grip, rolling resistance and '
    .. 'wheelspin traction per unit of that load are the same as on flat ground (within about 3%, hard ground and sand). The fluid layer '
    .. 'stays the same depth on a slope. So a slope needs push per load of tan(slope) plus the rolling resistance.')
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
  im.TextColored(im.ImVec4(0.7, 0.7, 0.7, 1), 'Curves fitted to in-game measurements (BeamNG 0.40.4), including tire load sensitivity. Vehicle setup (weight transfer, differentials) also affects real grip.')
  if im.BeginTabBar('##behaviorTabs') then
    if im.BeginTabItem('Friction') then frictionTab(name, p, cp, compareLabel); im.EndTabItem() end
    if im.BeginTabItem('Soft ground') then softGroundTab(name, p, cp, compareLabel); im.EndTabItem() end
    if im.BeginTabItem('Wheel at speed') then wheelTab(name, p, cp, compareLabel); im.EndTabItem() end
    if im.BeginTabItem('Corners & slopes') then cornersTab(name, p, cp, compareLabel); im.EndTabItem() end
    if im.BeginTabItem('All values') then compareTable(p, cp, compareLabel); im.EndTabItem() end
    im.EndTabBar()
  end
end

return M
