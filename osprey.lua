-- Build and Conquer: AUTO CAPTURE OSPREY. INTERNAL (Potassium). Panel: 1 pasukan, 2 zona, 3 MULAI / STOP.
-- Tiap helipad darat: spawn Osprey dari stok -> naikkan 2 unit dari Barracks (jenis dipilih per helipad) -> terbang ke
-- zona yang dicentang -> pasukan turun, Defend, menyebar (tambang / ladang minyak: berkeliling lingkaran) -> Osprey pulang -> ulang sampai semua milikmu.
-- Oil rig tidak ikut (hanya kapal yang bisa). Zona jauh dimuat sendiri. Log: bc_osprey_log.txt.
if game.GameId ~= 10757247806 and game.PlaceId ~= 128932993700586 then return end
local G = (getgenv and getgenv()) or _G
G.BC_RELOAD = G.BC_RELOAD or {}
G.BC_RELOAD["osprey.lua"] = true
if not G.BC_UTIL and not G.BC_UTIL_LOADING then
  G.BC_UTIL_LOADING = true
  task.spawn(function()
    pcall(function() loadstring(game:HttpGet("https://raw.githubusercontent.com/AnotherUserU/bc-datamine/main/util.lua"))() end)
    G.BC_UTIL_LOADING = nil
  end)
end
if G.BC_OSPREY then pcall(G.BC_OSPREY.stop) G.BC_OSPREY = nil end
local RUN_ID = ("%04x"):format(math.random(0, 0xffff))
G.BCOspreyRun = RUN_ID
local alive = true
local function current() return alive and G.BCOspreyRun == RUN_ID end

-- ===== choices (saved): pads[padKey] = squad id or "off" (nil = not chosen yet), zones[zoneKey] = true =====
local Http = game:GetService("HttpService")
local CHOICE_FILE, MAX_PITS = "bc_osprey_pilihan.json", 2   -- rare metal pits: the 2nd pays half, a 3rd nothing
local C = { pads = {}, zones = {} }
pcall(function()
  local d = Http:JSONDecode(readfile(CHOICE_FILE))
  if type(d) == "table" then
    if type(d.pads) == "table" then C.pads = d.pads end
    if type(d.zones) == "table" then C.zones = d.zones end
    for k, off in pairs(type(d.skip) == "table" and d.skip or {}) do if off == false then C.zones[k] = true end end   -- older file
  end
end)
local function ticked(key) return C.zones[key] == true end

-- ===== panel: 1 pick troops, 2 pick zones, 3 start / stop. Built before any game module is required; only the panel
-- thread touches it (Potassium: a thread that called game modules may not touch GUI). Worker writes S, buttons write C, V. =====
local S = { pads = {}, zones = {}, squads = {}, helis = {}, line = "Loading", yours = 0, flying = 0 }
local V = { run = false, tab = "pads", kind = "All", owner = "all", visible = true, dirty = false, pick = nil, hover = nil }
local GUI_PARENT = (gethui and gethui()) or game:GetService("CoreGui")
for _, old in ipairs(GUI_PARENT:GetChildren()) do if old.Name == "BCOsprey" then old:Destroy() end end
-- neutral dark; the only hues say who owns a zone (green yours, red enemy), white means chosen
local rgb = Color3.fromRGB
local GROUND, PANEL, RAISED, LINE, EDGE = rgb(17, 17, 17), rgb(26, 26, 26), rgb(42, 42, 42), rgb(40, 40, 40), rgb(80, 80, 80)
local INK, SOFT, META = rgb(245, 245, 245), rgb(184, 184, 184), rgb(148, 148, 148)
local MINE, ENEMY, FREE, STOPBG, STOPINK = rgb(63, 192, 122), rgb(229, 96, 88), rgb(120, 120, 120), rgb(58, 27, 26), rgb(255, 160, 152)
local function font(name, fallback)
  local ok, f = pcall(function() return Enum.Font[name] end)
  return ok and f or fallback
end
local REGULAR, BOLD = font("BuilderSansMedium", Enum.Font.GothamMedium), font("BuilderSansBold", Enum.Font.GothamBold)
local W, H, M = 372, 640, 14   -- panel width, height, outer margin
local IN = W - 2 * M
local conns = {}
local gui = Instance.new("ScreenGui")
gui.Name, gui.ResetOnSpawn, gui.DisplayOrder = "BCOsprey", false, 58
local function box(parent, x, y, w, h, color, radius)
  local f = Instance.new("Frame")
  f.Position, f.Size, f.BackgroundColor3, f.BorderSizePixel = UDim2.fromOffset(x, y), UDim2.fromOffset(w, h), color, 0
  f.Parent = parent
  if radius then Instance.new("UICorner", f).CornerRadius = UDim.new(0, radius) end
  return f
end
local function label(parent, x, y, w, h, size, color, bold)
  local l = Instance.new("TextLabel")
  l.BackgroundTransparency, l.Position, l.Size = 1, UDim2.fromOffset(x, y), UDim2.fromOffset(w, h)
  l.Font, l.TextSize, l.TextColor3 = bold and BOLD or REGULAR, size, color
  l.TextXAlignment, l.TextTruncate, l.Text = Enum.TextXAlignment.Left, Enum.TextTruncate.AtEnd, ""
  l.Parent = parent
  return l
end
local function button(parent, x, y, w, h, color, radius, onClick)
  local b = Instance.new("TextButton")
  b.Position, b.Size, b.Text, b.AutoButtonColor = UDim2.fromOffset(x, y), UDim2.fromOffset(w, h), "", true
  b.BackgroundColor3, b.TextColor3, b.BorderSizePixel = color, INK, 0
  b.Font, b.TextSize = REGULAR, 14
  b.Parent = parent
  if radius then Instance.new("UICorner", b).CornerRadius = UDim.new(0, radius) end
  table.insert(conns, b.MouseButton1Click:Connect(onClick))
  return b
end
local frame = box(gui, 0, 0, W, H, GROUND, 8)
frame.Position, frame.Active, frame.Draggable = UDim2.new(0, 12, 0.5, -H / 2), true, true
local scale = Instance.new("UIScale", frame)
label(frame, M, 10, 240, 24, 20, INK, true).Text = "Osprey capture"
local state = label(frame, M, 34, IN, 16, 13, SOFT)
local hideBtn = button(frame, W - M - 48, 10, 48, 24, PANEL, 6, function() V.visible = false end)
hideBtn.Text, hideBtn.TextSize, hideBtn.TextColor3 = "Hide", 13, SOFT

-- two views, underlined tab
local tabs, underline = {}, {}
for i, t in ipairs({ "pads", "zones" }) do
  local x, w = M + (i - 1) * IN / 2, IN / 2
  tabs[t] = button(frame, x, 56, w, 28, GROUND, nil, function() V.tab, V.pick = t, nil end)
  box(frame, x, 84, w, 1, LINE)
  underline[t] = box(frame, x, 83, w, 2, INK)
end
local function scroller(y, bottom)
  local s = Instance.new("ScrollingFrame")
  s.BackgroundTransparency, s.BorderSizePixel, s.ScrollBarThickness, s.ScrollBarImageColor3 = 1, 0, 4, EDGE
  s.Position, s.Size, s.CanvasSize = UDim2.fromOffset(M, y), UDim2.fromOffset(IN + 8, bottom - y), UDim2.new()
  s.Parent = frame
  return s
end
local LIST_END = 566
local lists = { pads = scroller(92, LIST_END), zones = scroller(326, LIST_END), pick = scroller(120, LIST_END) }
local pickTitle = label(frame, M, 94, IN - 60, 22, 14, INK, true)
local pickBack = button(frame, W - M - 48, 94, 48, 22, PANEL, 6, function() V.pick = nil end)
pickBack.Text, pickBack.TextSize, pickBack.TextColor3 = "Back", 13, SOFT

-- ===== zones view: map, owner filter with counts, kind filter =====
local function owned(z) return z.mine and "mine" or (z.enemy and "enemy" or "free") end
local OWNERS = { { "all", "All zones" }, { "mine", "Captured by you" }, { "enemy", "Held by others" }, { "free", "Not captured" }, { "chosen", "Chosen" } }
local OWNER_COLOR = { mine = MINE, enemy = ENEMY, free = FREE, chosen = INK }
local function pitFull()   -- two rare metal pits chosen or already yours
  local n = 0
  for _, z in ipairs(S.zones) do if z.kind == "Rare metal" and (ticked(z.key) or z.mine) then n += 1 end end
  return n >= MAX_PITS
end
local function locked(z) return z.kind == "Rare metal" and not ticked(z.key) and not z.mine and pitFull() end
local function ofOwner(z, o) return o == "all" or (o == "chosen" and ticked(z.key)) or owned(z) == o end
local function shown(z) return (V.kind == "All" or z.kind == V.kind) and ofOwner(z, V.owner) end
local function toggle(z)
  if ticked(z.key) then C.zones[z.key] = nil elseif not locked(z) then C.zones[z.key] = true end
  V.dirty = true
end
local zoneOnly = {}
local MAP = 168
local map = box(frame, M, 94, MAP, MAP, PANEL, 8)
map.ClipsDescendants = true
zoneOnly[1] = map
local caption = label(map, 8, MAP - 20, MAP - 16, 16, 12, SOFT)
local ownerRows = {}
for i, o in ipairs(OWNERS) do
  local b = button(frame, M + MAP + 8, 94 + (i - 1) * 34, IN - MAP - 8, 32, GROUND, 6, function() V.owner = o[1] end)
  local dot = OWNER_COLOR[o[1]] and box(b, 10, 13, 7, 7, OWNER_COLOR[o[1]], 4)
  label(b, dot and 24 or 10, 0, 112, 32, 13, INK).Text = o[2]
  local n = label(b, IN - MAP - 8 - 40, 0, 30, 32, 14, INK, true)
  n.TextXAlignment = Enum.TextXAlignment.Right
  ownerRows[o[1]] = { b = b, n = n }
  zoneOnly[#zoneOnly + 1] = b
end
local chips = {}
do
  local x = M
  for _, k in ipairs({ { "All", 38 }, { "Rare metal", 80 }, { "Mine", 50 }, { "Oil", 40 }, { "City", 46 }, { "Other", 54 } }) do
    local b = button(frame, x, 270, k[2], 24, PANEL, 6, function() V.kind = k[1] end)
    b.Text, b.TextSize = k[1], 13
    chips[k[1]] = b
    zoneOnly[#zoneOnly + 1] = b
    x += k[2] + 6
  end
end
local listNote = label(frame, M, 302, 150, 18, 12, META)
local chooseShown = button(frame, W - M - 178, 300, 94, 22, GROUND, 6, function()
  local order = {}   -- your own pits first, then the nearest ones: only two pits fit
  for _, z in ipairs(S.zones) do if shown(z) then order[#order + 1] = z end end
  table.sort(order, function(a, b)
    if a.mine ~= b.mine then return a.mine end
    return a.dist < b.dist
  end)
  for _, z in ipairs(order) do if not locked(z) then C.zones[z.key] = true end end
  V.dirty = true
end)
local clearShown = button(frame, W - M - 80, 300, 80, 22, GROUND, 6, function()
  local list = {}
  for _, z in ipairs(S.zones) do if shown(z) then list[#list + 1] = z.key end end
  for _, key in ipairs(list) do C.zones[key] = nil end
  V.dirty = true
end)
chooseShown.Text, clearShown.Text = "Choose these", "Clear these"
for _, b in ipairs({ chooseShown, clearShown }) do b.TextSize = 13 zoneOnly[#zoneOnly + 1] = b end
zoneOnly[#zoneOnly + 1] = listNote

-- ===== one action =====
local function counts()
  local pads, zones = 0, 0
  for _, p in ipairs(S.pads) do local id = C.pads[p.key] if id and id ~= "off" then pads += 1 end end
  for _, z in ipairs(S.zones) do if ticked(z.key) then zones += 1 end end
  return pads, zones
end
box(frame, M, 572, IN, 1, LINE)
local start = button(frame, M, 584, IN, 42, INK, 6, function()   -- says what is missing and takes you there
  local pads, zones = counts()
  if V.run then V.run = false
  elseif pads == 0 then V.tab, V.pick = "pads", nil
  elseif zones == 0 then V.tab, V.pick = "zones", nil
  else V.run = true end
end)
start.Font, start.TextSize = BOLD, 16
local open = button(gui, 0, 0, 158, 32, GROUND, 6, function() V.visible = true end)
open.Position, open.Visible = UDim2.new(0, 12, 0.5, -16), false
gui.Parent = GUI_PARENT
local marks = {}   -- helipad key -> number floating above the helipad
G.BC_OSPREY = { stop = function()
  alive = false
  for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
  for _, m in pairs(marks) do pcall(function() m:Destroy() end) end
  pcall(function() gui:Destroy() end)
end }

local function squadName(id)
  for _, s in ipairs(S.squads) do if s.id == id then return s.name, s.count end end
  return id, 0
end
-- list row: owner dot, title, small line, word on the right, and a check for zones
local ROW_H = 44
local rows = { pads = {}, zones = {}, pick = {} }
local function fill(kind, items)   -- items: { title, sub, side, dot, check = nil / true / false, dim, click }
  local pool = rows[kind]
  for i = 1, math.max(#items, #pool) do
    local r, it = pool[i], items[i]
    if not r then
      r = { b = button(lists[kind], 0, (i - 1) * ROW_H, IN, ROW_H, GROUND, nil, function() if r and r.click then r.click() end end) }
      box(r.b, 0, ROW_H - 1, IN, 1, LINE)
      r.dot = box(r.b, 2, 11, 7, 7, FREE, 4)
      r.t, r.s = label(r.b, 0, 5, 220, 18, 14, INK, true), label(r.b, 0, 23, IN - 46, 16, 12, SOFT)
      r.side = label(r.b, 110, 5, IN - 114, 18, 13, SOFT)
      r.side.TextXAlignment = Enum.TextXAlignment.Right
      r.edge = box(r.b, IN - 22, 13, 18, 18, EDGE, 4)
      r.hole = box(r.edge, 1, 1, 16, 16, GROUND, 3)
      r.tick = box(r.edge, 5, 5, 8, 8, GROUND, 2)
      pool[i] = r
    end
    r.b.Visible, r.click = it ~= nil, it and it.click
    if it then
      local x = it.dot and 16 or 2
      r.t.Position, r.s.Position = UDim2.fromOffset(x, 5), UDim2.fromOffset(x, 23)
      r.t.Text, r.s.Text, r.side.Text = it.title, it.sub or "", it.side or ""
      r.t.TextColor3, r.s.TextColor3 = it.dim and META or INK, it.dim and META or SOFT
      r.dot.Visible, r.dot.BackgroundColor3 = it.dot ~= nil, it.dot or FREE
      r.edge.Visible, r.edge.BackgroundColor3 = it.check ~= nil, it.check and INK or EDGE
      r.hole.Visible, r.tick.Visible = not it.check, it.check == true
    end
  end
  lists[kind].CanvasSize = UDim2.fromOffset(0, #items * ROW_H)
end
local function padItems()
  local items = {}
  if #S.pads > 1 then
    items[1] = { title = "All helipads", sub = "Give every helipad the same troops", side = "Choose", click = function() V.pick = "*" end }
  end
  for _, p in ipairs(S.pads) do
    local id = C.pads[p.key]
    local name, count = squadName(id)
    local used = id ~= nil and id ~= "off"
    items[#items + 1] = { title = "Helipad " .. p.n, dim = not used, side = used and "2 x " .. name or (id and "Not used" or "Choose troops"),
      sub = not used and (id and "Skipped" or "No troops chosen") or ((V.run or p.busy) and p.note or ("Ready, %d in Barracks"):format(count)),
      click = function() V.pick = p.key end }
  end
  if #S.pads == 0 then items[1] = { title = "No helipad loaded", sub = "Move the camera close to your city", dim = true } end
  return items
end
local function zoneItems()
  local items = {}
  for _, z in ipairs(S.zones) do if shown(z) then
    local lock = locked(z)
    items[#items + 1] = { title = z.label, dim = lock, dot = OWNER_COLOR[owned(z)],
      sub = lock and "A third rare metal pit pays nothing" or z.status .. (z.gives and ".  " .. z.gives .. " a minute" or ""),
      click = function() toggle(z) end }
    if lock then items[#items].side = "Locked" else items[#items].check = ticked(z.key) end
  end end
  if #items == 0 then items[1] = { title = "No zones here", sub = #S.zones == 0 and "Still looking for zones" or "No zone matches both filters", dim = true } end
  return items
end
local function pickItems()
  local items = {}
  local function choose(id) return function()
    if V.pick == "*" then for _, p in ipairs(S.pads) do C.pads[p.key] = id end elseif V.pick then C.pads[V.pick] = id end
    V.pick, V.dirty = nil, true
  end end
  for _, s in ipairs(S.squads) do
    if s.count > 0 then items[#items + 1] = { title = s.name, sub = ("Loads 2 of the %d in Barracks"):format(s.count), side = "Choose", click = choose(s.id) } end
  end
  if #items == 0 then items[1] = { title = "Barracks is empty", sub = "Recruit a unit there first", dim = true } end
  items[#items + 1] = { title = "Do not use", sub = "No Osprey will fly from here", side = "Choose", click = choose("off") }
  return items
end
-- map: north up, zones where they really are. Click a dot = choose the zone; diamonds = your Ospreys
local dots, planes = {}, {}
local function drawMap()
  local x0, x1, z0, z1 = math.huge, -math.huge, math.huge, -math.huge
  for _, z in ipairs(S.zones) do
    x0, x1, z0, z1 = math.min(x0, z.pos.X), math.max(x1, z.pos.X), math.min(z0, z.pos.Z), math.max(z1, z.pos.Z)
  end
  local room, pad = MAP - 40, 14
  local k = room / math.max(x1 - x0, z1 - z0, 1)
  local ox, oz = (MAP - (x1 - x0) * k) / 2, pad + (room - (z1 - z0) * k) / 2
  local function at(pos) return ox + (pos.X - x0) * k, oz + (pos.Z - z0) * k end
  for i = 1, math.max(#S.zones, #dots) do
    local z, d = S.zones[i], dots[i]
    if not d then
      d = { b = button(map, 0, 0, 14, 14, PANEL, 7, function() if d and d.z then toggle(d.z) end end) }
      d.core = box(d.b, 3, 3, 8, 8, FREE, 4)
      table.insert(conns, d.b.MouseEnter:Connect(function() V.hover = d.z end))
      table.insert(conns, d.b.MouseLeave:Connect(function() if V.hover == d.z then V.hover = nil end end))
      dots[i] = d
    end
    d.b.Visible, d.z = z ~= nil, z
    if z then
      local x, y = at(z.pos)
      d.b.Position, d.b.BackgroundColor3 = UDim2.fromOffset(x - 7, y - 7), ticked(z.key) and INK or PANEL   -- white ring = chosen
      d.core.BackgroundColor3 = OWNER_COLOR[owned(z)]
      d.b.BackgroundTransparency = ticked(z.key) and 0 or 1
      d.core.BackgroundTransparency = shown(z) and 0 or 0.75
    end
  end
  for i = 1, math.max(#S.helis, #planes) do
    local p, d = S.helis[i], planes[i]
    if not d then
      d = box(map, 0, 0, 7, 7, INK)
      d.Rotation, d.ZIndex = 45, 3
      planes[i] = d
    end
    d.Visible = p ~= nil and #S.zones > 0
    if d.Visible then
      local x, y = at(p)
      d.Position = UDim2.fromOffset(math.clamp(x, 6, MAP - 6) - 3, math.clamp(y, 6, MAP - 26) - 3)
    end
  end
  caption.Text = V.hover and V.hover.label or (S.scan or "White ring: chosen")
end
local function drawMarks()
  local seen = {}
  for _, p in ipairs(S.pads) do
    seen[p.key] = true
    local m = marks[p.key]
    if not m or m.Adornee ~= p.model then
      if m then m:Destroy() end
      m = Instance.new("BillboardGui")
      m.Name, m.Adornee, m.AlwaysOnTop, m.Size = "BCOsprey", p.model, true, UDim2.fromOffset(90, 22)
      m.StudsOffsetWorldSpace = Vector3.new(0, 12, 0)
      local t = label(m, 0, 0, 90, 22, 14, INK, true)
      t.TextStrokeTransparency, t.TextXAlignment, t.Text = 0.3, Enum.TextXAlignment.Center, "Helipad " .. p.n
      m.Parent = GUI_PARENT
      marks[p.key] = m
    end
    m.Enabled = V.visible
  end
  for k, m in pairs(marks) do if not seen[k] then m:Destroy() marks[k] = nil end end
end
local function drawZones()
  local n, total = {}, 0
  for _, z in ipairs(S.zones) do if V.kind == "All" or z.kind == V.kind then
    for _, o in ipairs(OWNERS) do if ofOwner(z, o[1]) then n[o[1]] = (n[o[1]] or 0) + 1 end end
    if shown(z) then total += 1 end
  end end
  for o, r in pairs(ownerRows) do
    r.n.Text, r.n.TextColor3 = tostring(n[o] or 0), n[o] and INK or META
    r.b.BackgroundColor3 = V.owner == o and RAISED or GROUND
  end
  for k, b in pairs(chips) do b.BackgroundColor3, b.TextColor3 = V.kind == k and RAISED or GROUND, V.kind == k and INK or SOFT end
  listNote.Text = ("%d zone%s listed"):format(total, total == 1 and "" or "s")
  chooseShown.TextColor3, clearShown.TextColor3 = SOFT, SOFT
  drawMap()
  fill("zones", zoneItems())
end
local function draw()
  frame.Visible, open.Visible = V.visible, not V.visible
  open.Text = V.run and "Osprey: capturing" or "Osprey: stopped"
  drawMarks()
  if V.dirty then
    V.dirty = false
    pcall(function() writefile(CHOICE_FILE, Http:JSONEncode(C)) end)
  end
  if not V.visible then return end
  local cam = workspace.CurrentCamera
  if cam then scale.Scale = math.clamp((cam.ViewportSize.Y - 24) / H, 0.6, 1) end   -- small window: shrink, never cut off
  local show = V.pick and "pick" or V.tab
  local pads, zones = counts()
  for k, l in pairs(lists) do l.Visible = k == show end
  for _, o in ipairs(zoneOnly) do o.Visible = show == "zones" end
  pickTitle.Visible, pickBack.Visible = show == "pick", show == "pick"
  tabs.pads.Text, tabs.zones.Text = ("Troops  %d of %d"):format(pads, #S.pads), ("Zones  %d chosen"):format(zones)
  for t, b in pairs(tabs) do
    b.TextColor3, b.Font, underline[t].Visible = V.tab == t and INK or META, V.tab == t and BOLD or REGULAR, V.tab == t
  end
  state.Text = S.line
  if show == "pads" then fill("pads", padItems())
  elseif show == "zones" then drawZones()
  else
    local n
    for _, p in ipairs(S.pads) do if p.key == V.pick then n = p.n end end
    pickTitle.Text = n and "Troops for helipad " .. n or "Troops for all helipads"
    fill("pick", pickItems())
  end
  local ready = pads > 0 and zones > 0
  start.Text = V.run and "Stop capture" or (pads == 0 and "Choose troops first" or (zones == 0 and "Choose a zone first" or "Start capture"))
  start.BackgroundColor3 = V.run and STOPBG or (ready and INK or RAISED)
  start.TextColor3 = V.run and STOPINK or (ready and GROUND or SOFT)
end
task.spawn(function()
  while current() and gui.Parent do
    local ok, err = pcall(draw)
    if not ok then warn("[BC osprey panel] " .. tostring(err)) end
    task.wait(0.15)
  end
end)

-- ===== game side =====
local RS = game:GetService("ReplicatedStorage")
local CS = game:GetService("CollectionService")
local lp = game:GetService("Players").LocalPlayer
local K = {
  TICK = 2,
  SEATS = 2,             -- unit per Osprey
  BASE_GAP = 0.5,        -- server menerima 3 perintah helipad per detik
  BUY_WAIT = 12, BOARD_WAIT = 12,
  FLY_WAIT = 240, HOME_WAIT = 240,
  RETRY = 15,            -- jeda satu helipad setelah gagal
  SPREAD = 0.35,         -- jarak dari tengah, bagian dari panjang/lebar zona (0.5 = tepi)
  NEAR = 60,             -- squad sejauh ini dari tepi zona dianggap bertugas di zona itu
  RESPREAD = 45,         -- ulangi perintah menyebar selama zona belum milikmu
  PATROL = 12,           -- lingkaran tambang: pindah ke titik berikutnya tiap 12 detik
  CLAIM = 20,            -- radius tanah yang diklaim satu squad (FrontLine.Capture.squadRadius)
  UNSEEN = 120,          -- pasukan baru turun tapi belum termuat di layarmu: jangan kirim Osprey lagi selama ini
  BACKUP = 60, MINE_SQUADS = 4,   -- tambang belum terebut setelah 60 detik: kirim Osprey kedua (total 4 unit)
  REFRESH = 60,          -- muat ulang zona jauh supaya statusnya baru
  LOG = "bc_osprey_log.txt", ZONE_FILE = "bc_osprey_zones.json",
  -- places to look first (old zones, map airfields); never flown to unless a zone is really there
  SEEDS = { { 220, -216 }, { -1956, -129 }, { -3054, 2365 }, { -852, 521 }, { -944, 167 }, { -729, 1386 }, { -1205, 973 }, { -787, 1741 }, { -1304, 2189 }, { -717, 916 },
    { -1098, 194 }, { -875, 864 }, { -666, -322 }, { -852, 1026 } },
  GRID = { x0 = -3600, x1 = 2200, z0 = -1500, z1 = 3600, step = 350, cx = -950, cz = 900 },
}
local function log(msg)
  local line = os.date("%m-%d %H:%M:%S ") .. msg .. "\n"
  if not pcall(appendfile, K.LOG, line) then pcall(writefile, K.LOG, line) end
end
local HeliRemotes = RS:WaitForChild("HeliRemotes")
local Order, Base = HeliRemotes:WaitForChild("Order"), HeliRemotes:WaitForChild("Base")
local Tactics = RS:WaitForChild("RtsRemotes"):WaitForChild("UnitTactics")
local GameActions = require(RS:WaitForChild("GameActions"))
local HeliKinds = require(RS:WaitForChild("HeliKinds"))
local SquadCatalog = require(RS:WaitForChild("SquadCatalog"))
local ZoneTypes = require(RS:WaitForChild("CaptureZoneTypes"))
local okSites, SiteCatalog = pcall(function() return require(RS:WaitForChild("ResourceSiteCatalog", 10)) end)

local function attr(o, k) local ok, v = pcall(o.GetAttribute, o, k) return ok and v or nil end
local function posOf(o) local ok, cf = pcall(o.GetPivot, o) return ok and cf.Position or nil end
local function stream(pos) pcall(lp.RequestStreamAroundAsync, lp, pos, 5) end
local function stock(squadId) return tonumber(attr(lp, "Squad_" .. squadId)) or 0 end

-- why the server refused the last helipad / heli order
local answer = { ok = true, text = "", at = 0 }
local Result = HeliRemotes:FindFirstChild("Result")
if Result then
  table.insert(conns, Result.OnClientEvent:Connect(function(ok, text)
    answer = { ok = ok, text = tostring(text or ""), at = os.clock() }
    if text and not ok then log("jawaban game: " .. tostring(text)) end
  end))
end
local function reason(since) return (answer.at >= since and not answer.ok) and answer.text or "no answer from the game" end

local nextBase = 0
local function baseOrder(pad, action, arg)
  local at = math.max(os.clock(), nextBase)
  nextBase = at + K.BASE_GAP
  if at > os.clock() then task.wait(at - os.clock()) end
  if current() then pcall(Base.FireServer, Base, pad.model, action, 1, arg) end   -- a helipad has one spot
end
local function heliOrder(action, h, target)
  pcall(Order.FireServer, Order, { action = action, units = { h }, target = target })
end

-- ===== helipads =====
local function helipads()
  local list, folder = {}, workspace:FindFirstChild("PlacedRoads")
  for _, m in ipairs(folder and folder:GetChildren() or {}) do
    if attr(m, "RoadTemplateName") == "Helipad" and attr(m, "PlacementOwnerUserId") == lp.UserId and attr(m, "Destroyed") ~= true then
      local p = posOf(m)
      if p then list[#list + 1] = { model = m, pos = p, key = ("%d,%d"):format(math.floor(p.X + 0.5), math.floor(p.Z + 0.5)) } end
    end
  end
  table.sort(list, function(a, b) if a.pos.X ~= b.pos.X then return a.pos.X < b.pos.X end return a.pos.Z < b.pos.Z end)
  for i, p in ipairs(list) do p.n = i end
  return list
end
-- record = what the helipad says is based there (nil = empty), heli = its model (nil = not loaded / away)
local function wing(pad)
  local spec = HeliKinds.BaseSpec(pad.model)
  local rec = spec and HeliKinds.Decode(attr(pad.model, "AirWing"), spec).spots[1] or nil
  local folder = workspace:FindFirstChild("Helicopters")
  for _, h in ipairs(folder and folder:GetChildren() or {}) do
    if attr(h, "OwnerUserId") == lp.UserId and attr(h, "Destroyed") ~= true then
      local home = h:FindFirstChild("HomeBase")
      if (rec and attr(h, "HeliId") == rec.id) or (home and home.Value == pad.model) then return rec, h end
    end
  end
  return rec, nil
end
local function aboard(h)
  local n = 0
  for _, p in ipairs({ "CargoSquadId", "Cargo2SquadId" }) do if attr(h, p) ~= nil then n += 1 end end
  return n
end
local function waitFor(limit, test)
  local t0 = os.clock()
  while current() and os.clock() - t0 < limit do
    if test() then return true end
    task.wait(0.5)
  end
  return test()
end

-- ===== zones =====
local memory = {}   -- key -> { name, x, y, z, sx, sz, yaw, state, owner }
pcall(function()
  local d = Http:JSONDecode(readfile(K.ZONE_FILE))
  if type(d) == "table" then memory = d end
end)
local live = {}
local function seeZones()
  local changed = false
  live = {}
  for _, part in ipairs(CS:GetTagged("CaptureZone")) do
    local kind = ZoneTypes.Get(part.Name)
    if part:IsA("BasePart") and part:IsDescendantOf(workspace) and not (kind and kind.oilRig) then
      local p = part.Position
      local key = ("%s@%d,%d"):format(part.Name, math.floor(p.X / 8 + 0.5), math.floor(p.Z / 8 + 0.5))
      local state, owner = attr(part, "CaptureState"), attr(part, "CaptureOwnerUserId")
      local m = memory[key]
      if not m or m.state ~= state or m.owner ~= owner then changed = true end
      local _, yaw = part.CFrame:ToOrientation()
      memory[key] = { name = part.Name, x = p.X, y = p.Y, z = p.Z, sx = part.Size.X, sz = part.Size.Z, yaw = yaw, state = state, owner = owner, by = attr(part, "CaptureOwnerName") }
      live[key] = true
    end
  end
  if changed then pcall(function() writefile(K.ZONE_FILE, Http:JSONEncode(memory)) end) end
end
local function friendly(owner)
  if owner == lp.UserId then return true end
  return owner ~= nil and string.find("," .. tostring(attr(lp, "AlliedUserIds") or "") .. ",", "," .. tostring(owner) .. ",", 1, true) ~= nil
end
local ZONE_KIND = { CaptureZone = "Mine", CaptureZone3 = "City", CaptureZone4 = "Oil", CaptureZone5 = "Mine" }   -- else Other
local GIVES = { RareMetals = "Rare metal", Oil = "Oil" }   -- else Mine (iron, coal, uranium)
-- mines / oil fields: place and owner are always sent to every client, no streaming needed
local function sites()
  local list, folder = {}, okSites and RS:FindFirstChild(SiteCatalog.StateFolder)
  for _, c in ipairs(folder and folder:GetChildren() or {}) do
    local site = attr(c, "Rig") ~= true and SiteCatalog.Get(c.Name)
    if site and site.x then
      local pos, owner, state = Vector3.new(site.x, site.y, site.z), attr(c, "CaptureOwnerUserId"), attr(c, "CaptureState")
      local unguarded = owner == lp.UserId and attr(c, "Idle") == "Guard"   -- yours but pays nothing until a unit stands in it
      local gives = {}
      for _, g in ipairs(site.gives) do gives[#gives + 1] = ("%d %s"):format(g[2], SiteCatalog.Kinds[g[1]].word) end
      list[#list + 1] = { kind = GIVES[site.gives[1][1]] or "Mine", gives = table.concat(gives, " + "), key = "site_" .. c.Name, label = site.name, title = site.name, pos = pos, cf = CFrame.new(pos),
        sx = site.radius * 2, sz = site.radius * 2, r = site.radius, state = state, owner = owner, by = attr(c, "CaptureOwnerName"),
        share = SiteCatalog.Share(attr(c, "Shares"), lp.UserId), unguarded = unguarded, idle = attr(c, "Idle"),
        done = friendly(owner) and state ~= "Contested" and not unguarded }
    end
  end
  return list
end
local function zones()
  seeZones()
  local list, count = {}, {}
  local mines = sites()
  local function overMine(m)   -- same place as a mine: the mine entry stands for both
    for _, s in ipairs(mines) do if math.abs(s.pos.X - m.x) < 40 and math.abs(s.pos.Z - m.z) < 40 then return true end end
    return false
  end
  for key, m in pairs(memory) do if not overMine(m) then
    local pos, kind = Vector3.new(m.x, m.y, m.z), ZoneTypes.Get(m.name)
    list[#list + 1] = { kind = ZONE_KIND[m.name] or "Other", key = key, pos = pos, cf = CFrame.new(pos) * CFrame.Angles(0, m.yaw or 0, 0), sx = m.sx, sz = m.sz,
      title = kind and kind.title:sub(1, 1) .. kind.title:sub(2):lower() or m.name, state = m.state, done = m.state == "Captured" and friendly(m.owner), owner = m.owner, by = m.by }
  end end
  table.sort(list, function(a, b) if a.title ~= b.title then return a.title < b.title end return a.pos.Z < b.pos.Z end)
  for _, z in ipairs(list) do
    count[z.title] = (count[z.title] or 0) + 1
    z.n = count[z.title]
  end
  for _, z in ipairs(list) do z.label = count[z.title] > 1 and z.title .. " " .. z.n or z.title end
  table.sort(mines, function(a, b) return a.label < b.label end)
  for _, s in ipairs(mines) do list[#list + 1] = s end
  return list
end
local function mySquads()
  local list, folder = {}, workspace:FindFirstChild("Squads")
  for _, s in ipairs(folder and folder:GetChildren() or {}) do
    if attr(s, "OwnerUserId") == lp.UserId and attr(s, "Destroyed") ~= true then list[#list + 1] = s end
  end
  return list
end
local function squadsAt(z, squads)
  local out = {}
  for _, s in ipairs(squads) do
    local p = posOf(s)
    local o = p and z.cf:PointToObjectSpace(p)
    if o and math.abs(o.X) <= z.sx / 2 + K.NEAR and math.abs(o.Z) <= z.sz / 2 + K.NEAR then out[#out + 1] = s end
  end
  return out
end
local spreadAt, lap = {}, {}
local function patrol(z, list)   -- a mine needs more than half of its ring: walk round it, each squad claims CLAIM studs
  local ring = math.max(z.r - K.CLAIM, z.r / 2)
  local points = math.ceil(2 * math.pi * ring / (K.CLAIM * 1.4))
  lap[z.key] = (lap[z.key] or -1) + 1
  local orders = {}
  for i, s in ipairs(list) do
    local a = (lap[z.key] / points + (i - 1) / #list) * 2 * math.pi
    orders[i] = { unit = s, position = z.pos + Vector3.new(math.cos(a) * ring, 0, math.sin(a) * ring) }
  end
  pcall(GameActions.OrderUnits, orders, "Move")
end
local function spread(z, list)   -- Defend, evenly around the middle, still inside the border
  if z.r and spreadAt[z.key] then spreadAt[z.key] = os.clock() return patrol(z, list) end
  spreadAt[z.key] = os.clock()
  pcall(Tactics.FireServer, Tactics, { action = "Stance", units = list, stance = "Defend" })
  if z.r then return patrol(z, list) end
  local orders, turn = {}, z.sx >= z.sz and 0 or math.pi / 2   -- first two to the ends of the longer side
  for i, s in ipairs(list) do
    local a = turn + (i - 1) * 2 * math.pi / #list
    orders[i] = { unit = s, position = (z.cf * CFrame.new(math.cos(a) * z.sx * K.SPREAD, 0, math.sin(a) * z.sz * K.SPREAD)).Position }
  end
  pcall(GameActions.OrderUnits, orders, "Move")
end

-- ===== finding zones: far ones are not sent to the client until asked for =====
local function knownCount() local n = 0 for _ in pairs(memory) do n += 1 end return n end
local function landZoneTotal()   -- (mines excluded) how many land zones the game's Travel list has (nil = no answer)
  local folder = RS:FindFirstChild("TravelRemotes")
  local snap = folder and folder:FindFirstChild("Snapshot")
  if not snap then return nil end
  local ok, res = pcall(snap.InvokeServer, snap, 0, 0)
  if not (ok and type(res) == "table" and type(res.rows) == "table") then return nil end
  local n, names, mines = 0, {}, {}
  for _, s in ipairs(sites()) do mines[s.label:upper()] = true end
  for _, r in ipairs(res.rows) do
    if type(r) == "table" and r.kind == "zone" then
      if #names == 0 then
        local f = {}
        for k, v in pairs(r) do f[#f + 1] = tostring(k) .. "=" .. tostring(v) end
        log("contoh baris Travel: " .. table.concat(f, ", "))
      end
      local name = tostring(r.name)
      names[#names + 1] = name
      if not name:upper():find("OIL RIG", 1, true) and not mines[name:upper()] then n += 1 end
    end
  end
  log("zona di Travel: " .. table.concat(names, " | "))
  return n
end
local function scan()
  local total = landZoneTotal()
  log(("cari zona: %d tambang langsung diketahui; zona lain di Travel %s, diingat %d"):format(#sites(), tostring(total), knownCount()))
  local points = {}
  for _, s in ipairs(K.SEEDS) do points[#points + 1] = Vector3.new(s[1], 2, s[2]) end
  local grid, g = {}, K.GRID
  for x = g.x0, g.x1, g.step do for z = g.z0, g.z1, g.step do grid[#grid + 1] = Vector3.new(x, 2, z) end end
  local mid = Vector3.new(g.cx, 2, g.cz)
  table.sort(grid, function(a, b) return (a - mid).Magnitude < (b - mid).Magnitude end)
  for _, p in ipairs(grid) do points[#points + 1] = p end
  local i, workers, t0 = 0, 0, os.clock()
  local function finished() return not current() or i >= #points or (total ~= nil and knownCount() >= total) end
  for _ = 1, 6 do   -- six places at a time
    workers += 1
    task.spawn(function()
      while not finished() do
        while V.run and current() do task.wait(1) end   -- stream requests queue up: trips go first
        if finished() then break end
        i += 1
        stream(points[i])
        task.wait(0.2)
        seeZones()
      end
      workers -= 1
    end)
  end
  while workers > 0 do
    S.scan = not V.run and ("Searching the map, %d%%"):format(i / #points * 100) or nil
    task.wait(0.5)
  end
  S.scan = nil
  log(("cari zona selesai: %d diketahui, %d titik, %d detik"):format(knownCount(), i, os.clock() - t0))
  if knownCount() == 0 and #sites() == 0 then
    local n = 0
    for _, d in ipairs(workspace:GetDescendants()) do
      if n < 10 and d.Name:find("Capture") then n += 1 log("nama mirip zona: " .. d:GetFullName() .. " (" .. d.ClassName .. ")") end
    end
  end
end
task.spawn(function()
  local ok, err = pcall(scan)
  if not ok then log("ERROR cari zona: " .. tostring(err)) end
  local misses = {}
  while current() do   -- keep far zones fresh; forget one that is not there anymore
    task.wait(K.REFRESH)
    for key, m in pairs(table.clone(memory)) do
      if not current() then return end
      if not live[key] then
        stream(Vector3.new(m.x, m.y, m.z))
        task.wait(0.5)
        seeZones()
        misses[key] = live[key] and 0 or (misses[key] or 0) + 1
        if misses[key] >= 5 then memory[key], misses[key] = nil, nil log("zona tidak ada lagi, dilupakan: " .. key) end
      end
    end
  end
end)

-- ===== one helipad =====
local promised, busy, note, retryAt, landedAt, droppedAt, lookedAt = {}, {}, {}, {}, {}, {}, {}   -- by zone key / helipad key
local function pitTaken(z, squads)   -- troops standing in a pit you did not choose do not use up a place
  return z.owner == lp.UserId or promised[z.key] ~= nil or (ticked(z.key) and #squadsAt(z, squads) > 0)
end
local function pitsInHand(list, squads)   -- rare metal pits held, under way or with your squads in them
  local n = 0
  for _, z in ipairs(list) do if z.kind == "Rare metal" and pitTaken(z, squads) then n += 1 end end
  return n
end
local function needed()   -- ticked zones without your flag, without your squads and without an Osprey on its way
  local squads, out = mySquads(), {}
  local list = zones()
  local full = pitsInHand(list, squads) >= MAX_PITS
  for _, z in ipairs(list) do
    local third = full and z.kind == "Rare metal" and not pitTaken(z, squads)
    if ticked(z.key) and not z.done and not promised[z.key] and not third then
      local n, since = #squadsAt(z, squads), landedAt[z.key]
      z.backup = z.r ~= nil and n > 0 and n < K.MINE_SQUADS and since ~= nil and os.clock() - since > K.BACKUP
      local unseen = n == 0 and os.clock() - (droppedAt[z.key] or -1e9) < K.UNSEEN   -- just dropped, models not loaded here yet
      if (n == 0 and not unseen) or z.backup then out[#out + 1] = z end
    end
  end
  return out
end
local function fail(pad, msg)
  if not current() then return end
  if note[pad.key] ~= msg then log(("helipad %d: %s"):format(pad.n, msg)) end
  note[pad.key], retryAt[pad.key] = msg, os.clock() + K.RETRY
end
local function boardAll(pad, h, squadId)
  while current() and V.run and aboard(h) < K.SEATS and stock(squadId) > 0 do
    local before, t0 = aboard(h), os.clock()
    note[pad.key] = ("Boarding troops (%d/%d)"):format(before, K.SEATS)
    baseOrder(pad, "Board", squadId)
    if not waitFor(K.BOARD_WAIT, function() return aboard(h) > before end) then
      return fail(pad, "Troops did not board: " .. reason(t0))
    end
  end
  log(("helipad %d: %d x %s naik, sisa di barak %d"):format(pad.n, aboard(h), squadId, stock(squadId)))
end
local function deliver(pad, h, z)
  log(("helipad %d: terbang ke %s dengan %d unit%s"):format(pad.n, z.label, aboard(h), z.backup and " (Osprey kedua)" or ""))
  note[pad.key] = "On the way to " .. z.label
  local t0, asked = os.clock(), 0
  heliOrder("Unload", h, z.pos)
  local function current_h()   -- the model is replaced when it streams out and in again
    local _, now = wing(pad)
    h = now or h
    return now
  end
  local out = waitFor(K.FLY_WAIT, function()
    local now = current_h()
    local p = now and posOf(now)
    if p and Vector3.new(p.X - z.pos.X, 0, p.Z - z.pos.Z).Magnitude < 60 then
      promised[z.key], note[pad.key] = "drop", "Dropping troops at " .. z.label
    end
    if not now and os.clock() - asked > 10 then asked = os.clock() task.spawn(stream, z.pos) end
    return now ~= nil and aboard(now) == 0 or (now == nil and wing(pad) == nil)
  end)
  if wing(pad) == nil and not current_h() then return fail(pad, "Osprey was lost on the way to " .. z.label) end
  if not out then return fail(pad, "Troops not dropped yet at " .. z.label .. ": " .. reason(t0)) end
  if not current() then return end
  droppedAt[z.key] = os.clock()
  task.spawn(stream, z.pos)   -- never wait for it: requests can queue for minutes
  waitFor(10, function() return #squadsAt(z, mySquads()) > 0 end)
  task.wait(1)
  local squads = squadsAt(z, mySquads())
  if #squads > 0 then spread(z, squads) end
  log(("helipad %d: turun di %s setelah %d detik, %d unit terlihat dan disebar; Osprey pulang"):format(pad.n, z.label, os.clock() - t0, #squads))
end
local function goHome(pad, h)
  note[pad.key] = "Heli is going back to the helipad"
  local sent = os.clock()
  heliOrder("Return", h)
  local mode
  if not waitFor(K.HOME_WAIT, function()
    local rec, now = wing(pad)
    mode = now and attr(now, "HeliMode")
    if now and mode ~= "Parked" and mode ~= "Flying" and os.clock() - sent > 20 then   -- still on the ground: the order was missed
      sent = os.clock()
      heliOrder("Return", now)
    end
    return mode == "Parked" or (not now and not rec)
  end) then
    fail(pad, "Osprey has not come back to the helipad (" .. tostring(mode or "not loaded") .. ")")
  end
end
local function nearestZone(pad)   -- a mine waiting for its second Osprey goes first
  local best, bestD
  for _, z in ipairs(needed()) do
    local d = (z.pos - pad.pos).Magnitude - (z.backup and 1e6 or 0)
    if not best or d < bestD then best, bestD = z, d end
  end
  return best
end
local function work(pad, squadId)
  local rec, h = wing(pad)
  if not rec and not h then
    if (tonumber(attr(lp, "MV22BTotal")) or 0) < 1 then return fail(pad, "No Osprey in stock. Build one at a Large Military Factory") end
    local t0 = os.clock()
    note[pad.key] = "Spawning Osprey"
    baseOrder(pad, "Buy", "MV22B")
    if not waitFor(K.BUY_WAIT, function() rec, h = wing(pad) return h ~= nil end) then return fail(pad, "Osprey did not spawn: " .. reason(t0)) end
    log(("helipad %d: Osprey di-spawn"):format(pad.n))
  end
  if not h then return fail(pad, "Its Osprey is not loaded here yet") end
  local kind = tostring(attr(h, "HeliKind") or (rec and rec.kind))
  if kind ~= "MV22B" then return fail(pad, "Occupied by another aircraft (" .. kind .. ")") end
  if aboard(h) < K.SEATS and attr(h, "HeliMode") == "Parked" and (aboard(h) == 0 or stock(squadId) > 0) then
    if aboard(h) == 0 and stock(squadId) == 0 then return fail(pad, "None left in Barracks: " .. squadId) end
    if aboard(h) == 0 and not nearestZone(pad) then note[pad.key] = "Ready: every chosen zone is handled" return end
    boardAll(pad, h, squadId)
  end
  if aboard(h) == 0 then
    if attr(h, "HeliMode") ~= "Parked" then goHome(pad, h) end
    return
  end
  if not V.run then return end
  local z = nearestZone(pad)
  if not z then note[pad.key] = "Troops aboard, waiting: every chosen zone is handled" return end
  promised[z.key] = "way"
  local ok, err = pcall(deliver, pad, h, z)
  promised[z.key] = nil
  if not ok then log("ERROR antar: " .. tostring(err)) end
  local _, now = wing(pad)
  if now and aboard(now) == 0 then goHome(pad, now) end
end

-- ===== main loop =====
log("panel Osprey dimuat, menunggu MULAI")
local wasRun, wasOwner, diagAt = false, {}, {}
pcall(function()   -- why the game refuses a move order
  local last = 0
  GameActions.UnitOrderStatusChanged:Connect(function(st)
    if type(st) == "table" and (st.blocked or 0) > 0 and os.clock() - last > 20 then
      last = os.clock()
      log(("perintah gerak ditolak: %s, %s dari %s unit"):format(tostring(st.reason), tostring(st.blocked), tostring(st.total)))
    end
  end)
end)
local function zoneStatus(z, squadsInside, pitsUsed)
  if pitsUsed and ticked(z.key) then return "Waiting: you already have 2 pits" end
  if promised[z.key] == "drop" then return "Dropping troops" end
  if promised[z.key] then return "Heli is on the way" end
  local who = z.by and z.by ~= "" and z.by or "another player"
  if z.unguarded then return "Captured by you, but no guard inside" end
  if z.mine and z.state ~= "Contested" then return "Captured by you" end
  if z.state == "Contested" then return "Contested: enemy units inside" end
  if squadsInside > 0 then
    local held = z.share and (" (%d%%)"):format(z.share) or ""   -- a mine is yours above 50%
    if not V.run then return "Troops inside, capture stopped" .. held end
    return (z.r and "Circling the capture zone" or "Capturing the zone") .. held
  end
  if (z.owner or 0) ~= 0 then return "Captured by " .. (z.done and "ally " or "") .. who end
  return "Not captured"
end
local function tick()
  local started = V.run and not wasRun
  if V.run ~= wasRun then
    wasRun = V.run
    log(V.run and "MULAI ditekan" or "STOP ditekan: tidak ada perintah baru, Osprey yang sudah terbang menyelesaikan antarannya")
    if V.run then retryAt = {} end
  end
  local squads, list, pads = {}, zones(), helipads()
  for _, item in ipairs(SquadCatalog.GetOrderedItems()) do
    squads[#squads + 1] = { id = item.id, name = item.displayName, count = stock(item.id) }
  end
  local mine, doneN, onN = mySquads(), 0, 0
  local full = pitsInHand(list, mine) >= MAX_PITS
  for _, z in ipairs(list) do
    z.mine, z.enemy, z.dist = z.owner == lp.UserId, (z.owner or 0) ~= 0 and not friendly(z.owner), pads[1] and (z.pos - pads[1].pos).Magnitude or 0
    local at = squadsAt(z, mine)
    if wasOwner[z.key] ~= nil and wasOwner[z.key] ~= (z.owner or 0) then
      log(("%s: %s"):format(z.label, z.mine and "BERHASIL direbut" or ("pemilik berubah jadi " .. tostring(z.owner))))
    end
    wasOwner[z.key] = z.owner or 0
    landedAt[z.key] = #at > 0 and (landedAt[z.key] or os.clock()) or nil
    z.status = zoneStatus(z, #at, full and z.kind == "Rare metal" and not pitTaken(z, mine))
    if started and ticked(z.key) then log(("pilihan %s: %s, %d squad di dalam"):format(z.label, z.status, #at)) end
    if V.run and not z.done and #at == 0 and droppedAt[z.key] and os.clock() - droppedAt[z.key] < K.UNSEEN and os.clock() - (lookedAt[z.key] or -1e9) > 15 then
      lookedAt[z.key] = os.clock()
      task.spawn(stream, z.pos)
    end
    if ticked(z.key) then
      onN += 1
      if z.done then doneN += 1
      elseif V.run and #at > 0 and os.clock() - (diagAt[z.key] or 0) > 30 then
        diagAt[z.key] = os.clock()
        local p = {}
        for _, q in ipairs(at) do local o = posOf(q) - z.pos p[#p + 1] = ("(%d,%d)"):format(o.X, o.Z) end
        log(("progres %s: state=%s owner=%s milikku=%s%% idle=%s pasukan=%s"):format(z.label, tostring(z.state), tostring(z.owner), tostring(z.share), tostring(z.idle), table.concat(p, " ")))
      elseif V.run and #at > 0 and not promised[z.key] and os.clock() - (spreadAt[z.key] or 0) > (z.r and K.PATROL or K.RESPREAD) then spread(z, at) end
    end
  end
  for _, pad in ipairs(pads) do
    local id = C.pads[pad.key]
    if busy[pad.key] then
      -- its own thread is on it
    elseif not id then note[pad.key] = "menunggu pilihanmu"
    elseif id == "off" then note[pad.key] = "tidak dipakai"
    elseif V.run and os.clock() >= (retryAt[pad.key] or 0) then
      busy[pad.key] = true
      task.spawn(function()
        local ok, err = pcall(work, pad, id)
        if not ok then fail(pad, "ERROR: " .. tostring(err)) end
        busy[pad.key] = nil
      end)
    end
    pad.note, pad.busy = note[pad.key] or "Waiting", busy[pad.key] == true
  end
  S.squads, S.zones, S.pads = squads, list, pads
  local flying, helis = 0, {}
  for _ in pairs(promised) do flying += 1 end
  for _, h in ipairs(workspace:FindFirstChild("Helicopters") and workspace.Helicopters:GetChildren() or {}) do
    if attr(h, "OwnerUserId") == lp.UserId and attr(h, "HeliKind") == "MV22B" and attr(h, "HeliMode") ~= "Parked" then helis[#helis + 1] = posOf(h) end
  end
  S.helis = helis
  local held = ("%d of %d chosen zones are yours"):format(doneN, onN)
  S.line = (V.run and "Capturing. " or (flying > 0 and "Stopped, last flights finishing. " or "Stopped. ")) .. (onN > 0 and held or "No zone chosen yet")
    .. (flying > 0 and V.run and (", %d in flight"):format(flying) or "")
end
task.spawn(function()
  while current() do
    local ok, err = pcall(tick)
    if not ok then log("ERROR: " .. tostring(err)) S.line = "Error: " .. tostring(err) end
    task.wait(K.TICK)
  end
  log("auto capture Osprey berhenti")
end)
