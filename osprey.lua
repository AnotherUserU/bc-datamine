-- Build and Conquer: AUTO CAPTURE OSPREY. INTERNAL (Potassium). Dimuat = jalan (berhenti lewat menu BC Main).
-- Tiap MV-22B Osprey yang pangkalannya Helipad di darat (bukan WASP) mengangkut 2 Recon Squad ke zona capture yang
-- belum milikmu: Load (jemput squad) -> Unload di tengah zona -> squad stance Defend dan menyebar ke dua sisi
-- lingkaran -> Osprey Return ke helipad, lalu ambil 2 squad berikutnya, sampai semua zona milikmu.
-- Squad yang sudah di zona tetap menjaga zona itu. Oil rig dilewati. Log: bc_osprey_log.txt.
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
-- ===== status panel (no on/off: the menu loads / stops this script). Built before any game module is required;
-- only this panel thread touches it (Potassium: a thread that called game modules may not touch GUI) =====
local GUI_PARENT = (gethui and gethui()) or game:GetService("CoreGui")
for _, old in ipairs(GUI_PARENT:GetChildren()) do if old.Name == "BCOsprey" then old:Destroy() end end
local UIS = game:GetService("UserInputService")
local S = { title = "Auto Capture Osprey", lines = { "memulai..." }, visible = true }
local gui = Instance.new("ScreenGui")
gui.Name, gui.ResetOnSpawn, gui.DisplayOrder = "BCOsprey", false, 58
local frame = Instance.new("Frame")
frame.Size, frame.Position = UDim2.fromOffset(300, 190), UDim2.new(0, 12, 0.5, -95)
frame.BackgroundColor3, frame.BorderSizePixel, frame.Active, frame.Draggable = Color3.fromRGB(22, 24, 30), 0, true, true
frame.Parent = gui
Instance.new("UICorner", frame).CornerRadius = UDim.new(0, 8)
local head = Instance.new("TextLabel")
head.BackgroundTransparency, head.Position, head.Size = 1, UDim2.fromOffset(10, 6), UDim2.new(1, -46, 0, 20)
head.Font, head.TextSize, head.TextColor3 = Enum.Font.GothamBold, 14, Color3.fromRGB(225, 228, 235)
head.TextXAlignment, head.Text = Enum.TextXAlignment.Left, "Auto Capture Osprey (geser di sini)"
head.Parent = frame
local hide = Instance.new("TextButton")
hide.Position, hide.Size, hide.Text = UDim2.new(1, -34, 0, 6), UDim2.fromOffset(26, 20), "-"
hide.BackgroundColor3, hide.TextColor3, hide.BorderSizePixel = Color3.fromRGB(55, 60, 75), Color3.new(1, 1, 1), 0
hide.Font, hide.TextSize = Enum.Font.GothamBold, 12
hide.Parent = frame
Instance.new("UICorner", hide).CornerRadius = UDim.new(0, 6)
local body = Instance.new("TextLabel")
body.BackgroundTransparency, body.Position, body.Size = 1, UDim2.fromOffset(10, 30), UDim2.new(1, -20, 1, -36)
body.Font, body.TextSize, body.TextColor3 = Enum.Font.GothamMedium, 12, Color3.fromRGB(170, 175, 185)
body.TextXAlignment, body.TextYAlignment, body.TextWrapped = Enum.TextXAlignment.Left, Enum.TextYAlignment.Top, true
body.Text = "memulai..."
body.Parent = frame
local tab = Instance.new("TextButton")
tab.Position, tab.Size, tab.Text, tab.Visible = UDim2.new(0, 12, 0.5, -13), UDim2.fromOffset(80, 26), "OSPREY", false
tab.BackgroundColor3, tab.TextColor3, tab.BorderSizePixel = Color3.fromRGB(22, 24, 30), Color3.new(1, 1, 1), 0
tab.Font, tab.TextSize = Enum.Font.GothamBold, 12
tab.Parent = gui
local conns = {}
table.insert(conns, hide.MouseButton1Click:Connect(function() S.visible = false end))
table.insert(conns, tab.MouseButton1Click:Connect(function() S.visible = true end))
gui.Parent = GUI_PARENT
G.BC_OSPREY = { stop = function()
  alive = false
  for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
  pcall(function() gui:Destroy() end)
end }
task.spawn(function()   -- panel thread: reads S only
  while alive and G.BCOspreyRun == RUN_ID and gui.Parent do
    frame.Visible, tab.Visible = S.visible, not S.visible
    body.Text = table.concat(S.lines, "\n")
    task.wait(0.5)
  end
end)

local RS = game:GetService("ReplicatedStorage")
local CS = game:GetService("CollectionService")
local lp = game:GetService("Players").LocalPlayer
local K = {
  TICK = 3,
  PER_ZONE = 2,          -- Recon Squad per zona (Osprey membawa 2)
  LOAD_WAIT = 90,        -- detik menunggu satu squad naik
  UNLOAD_WAIT = 150,     -- detik menunggu Osprey sampai dan menurunkan
  SPREAD = 0.35,         -- squad ke 35% jari-jari zona dari tengah, dua sisi berlawanan
  LOG = "bc_osprey_log.txt",
}
local function log(msg)
  local line = os.date("%m-%d %H:%M:%S ") .. msg .. "\n"
  if not pcall(appendfile, K.LOG, line) then pcall(writefile, K.LOG, line) end
end

local Order = RS:WaitForChild("HeliRemotes"):WaitForChild("Order")
local Tactics = RS:WaitForChild("RtsRemotes"):WaitForChild("UnitTactics")
local GameActions = require(RS:WaitForChild("GameActions"))
local okZT, ZoneTypes = pcall(function() return require(RS:WaitForChild("CaptureZoneTypes")) end)

local function attr(o, k) local ok, v = pcall(o.GetAttribute, o, k) return ok and v or nil end
local function mine(o) return attr(o, "OwnerUserId") == lp.UserId end

-- ===== units =====
local function ospreys()
  local list, folder = {}, workspace:FindFirstChild("Helicopters")
  for _, h in ipairs(folder and folder:GetChildren() or {}) do
    local home = h:FindFirstChild("HomeBase")
    local base = home and home:IsA("ObjectValue") and home.Value
    if mine(h) and attr(h, "Destroyed") ~= true and tostring(attr(h, "HeliKind")) == "MV22B"
      and base and attr(base, "RoadTemplateName") == "Helipad" then   -- helipad on land, not the Wasp
      list[#list + 1] = h
    end
  end
  return list
end
local function aboard(h)
  local n = 0
  for _, p in ipairs({ "Cargo", "Cargo2" }) do if attr(h, p .. "SquadId") ~= nil then n += 1 end end
  return n
end
local function onGround(h) local m = attr(h, "HeliMode") return m == "Parked" or m == "Landed" end
local function reconSquads()
  local list, folder = {}, workspace:FindFirstChild("Squads")
  for _, s in ipairs(folder and folder:GetChildren() or {}) do
    if mine(s) and attr(s, "SquadId") == "ReconSquad" and attr(s, "Destroyed") ~= true then list[#list + 1] = s end
  end
  return list
end
local function posOf(o)
  local ok, cf = pcall(o.GetPivot, o)
  return ok and cf.Position or nil
end

-- ===== zones =====
local function isRig(z)
  if not okZT then return false end
  local ok, t = pcall(ZoneTypes.Get, z.Name)
  return ok and t and t.oilRig == true
end
-- Big maps stream far zones out: every zone ever seen is remembered (name, place, size, last state) in a file, so an
-- Osprey can still be sent there; the state refreshes when the zone streams in again.
K.ZONE_FILE = "bc_osprey_zones.json"
local Http = game:GetService("HttpService")
local memory = {}   -- key -> { name, x, y, z, sx, sz, yaw, state, owner }
pcall(function()
  local d = Http:JSONDecode(readfile(K.ZONE_FILE))
  if type(d) == "table" then memory = d end
end)
local function keyOf(name, pos) return ("%s@%d,%d"):format(name, math.floor(pos.X / 8 + 0.5), math.floor(pos.Z / 8 + 0.5)) end
local function zoneMine(z) return z.state == "Captured" and z.owner == lp.UserId end
local function zoneKey(z) return z.key end
local function inside(z, p)
  if not p then return false end
  local o = z.CFrame:PointToObjectSpace(p)
  return math.abs(o.X) <= z.Size.X / 2 and math.abs(o.Z) <= z.Size.Z / 2
end
local dirty = false
local function zones()
  local seen = {}
  for _, part in ipairs(CS:GetTagged("CaptureZone")) do
    if part:IsA("BasePart") and part.Parent and not isRig(part) then
      local key = keyOf(part.Name, part.Position)
      local m = memory[key]
      local _, yaw = part.CFrame:ToOrientation()
      local state, owner = attr(part, "CaptureState"), attr(part, "CaptureOwnerUserId")
      if not m or m.state ~= state or m.owner ~= owner then dirty = true end
      memory[key] = { name = part.Name, x = part.Position.X, y = part.Position.Y, z = part.Position.Z,
        sx = part.Size.X, sz = part.Size.Z, yaw = yaw, state = state, owner = owner }
      seen[key] = true
    end
  end
  if dirty then dirty = false pcall(writefile, K.ZONE_FILE, Http:JSONEncode(memory)) end
  local list = {}
  for key, m in pairs(memory) do
    local pos = Vector3.new(m.x, m.y, m.z)
    list[#list + 1] = { key = key, Name = m.name, Position = pos, Size = Vector3.new(m.sx, 1, m.sz),
      CFrame = CFrame.new(pos) * CFrame.Angles(0, m.yaw or 0, 0), state = m.state, owner = m.owner, live = seen[key] == true }
  end
  return list
end

-- squads already at a zone (any of yours standing inside it) and squads promised to a zone (in an Osprey)
local promised = {}   -- zone key -> count on the way
local function squadsIn(z, squads)
  local n = 0
  for _, s in ipairs(squads) do if inside(z, posOf(s)) then n += 1 end end
  return n
end

-- ===== orders =====
local function heli(action, h, target)
  local p = { action = action, units = { h } }
  if target ~= nil then p.target = target end
  return pcall(Order.FireServer, Order, p)
end
local function spreadSquads(z, list)
  -- stance Defend, then each to its own side of the circle
  pcall(Tactics.FireServer, Tactics, { action = "Stance", units = list, stance = "Defend" })
  local r = math.min(z.Size.X, z.Size.Z) / 2 * K.SPREAD
  local orders = {}
  for i, s in ipairs(list) do
    local a = (i - 1) * math.pi
    orders[#orders + 1] = { unit = s, position = z.Position + Vector3.new(math.cos(a) * r, 0, math.sin(a) * r) }
  end
  pcall(GameActions.OrderUnits, orders, "Move")
end

-- one Osprey trip: 2 squads -> zone -> spread -> back to the helipad
local busy = setmetatable({}, { __mode = "k" })
local doing = setmetatable({}, { __mode = "k" })   -- osprey -> what it is doing now (panel)
local function trip(h, z, picks)
  local key = zoneKey(z)
  local count = #picks > 0 and #picks or aboard(h)   -- already carrying squads: straight to the zone
  promised[key] = (promised[key] or 0) + count
  local ids = {}
  local okRun, err = pcall(function()
    if #picks > 0 then
      log(("Osprey %s: jemput %d Recon Squad untuk %s"):format(h.Name, #picks, z.Name))
      doing[h] = ("jemput %d squad -> %s"):format(#picks, z.Name)
    else
      log(("Osprey %s: sudah membawa %d squad, langsung ke %s"):format(h.Name, aboard(h), z.Name))
      for _, p in ipairs({ "Cargo", "Cargo2" }) do ids[#ids + 1] = attr(h, p .. "SquadUid") end
    end
    for _, s in ipairs(picks) do
      ids[#ids + 1] = attr(s, "SquadUid")
      local before = aboard(h)
      heli("Load", h, s)
      local t0 = os.clock()
      while current() and aboard(h) <= before and os.clock() - t0 < K.LOAD_WAIT do task.wait(1) end
      if aboard(h) <= before then log(("Osprey %s: squad tidak naik (%s)"):format(h.Name, tostring(s.Name))) end
    end
    if aboard(h) == 0 then return end
    doing[h] = ("terbang ke %s"):format(z.Name)
    heli("Unload", h, z.Position)
    local t0 = os.clock()
    while current() and aboard(h) > 0 and os.clock() - t0 < K.UNLOAD_WAIT do task.wait(1) end
    if aboard(h) > 0 then log(("Osprey %s: belum menurunkan pasukan di %s"):format(h.Name, z.Name)) return end
    task.wait(2)
    -- the squads that just got out: yours, recon, inside the zone, matching the picked uids when the game keeps them
    local out = {}
    for _, s in ipairs(reconSquads()) do
      local uid = attr(s, "SquadUid")
      local picked = false
      for _, u in ipairs(ids) do if u ~= nil and u == uid then picked = true end end
      if picked or (#ids == 0 and inside(z, posOf(s))) then out[#out + 1] = s end
    end
    if #out == 0 then for _, s in ipairs(reconSquads()) do if inside(z, posOf(s)) then out[#out + 1] = s end end end
    if #out > 0 then spreadSquads(z, out) end
    log(("Osprey %s: %d squad turun di %s, menyebar (Defend), Osprey pulang"):format(h.Name, #out, z.Name))
    heli("Return", h)
  end)
  doing[h] = nil
  promised[key] = math.max((promised[key] or 0) - count, 0)
  if not okRun then log("ERROR trip: " .. tostring(err)) end
  busy[h] = nil
end

-- ===== main loop =====
local lastNote = ""
local function noteOnce(msg) if msg ~= lastNote then lastNote = msg log(msg) end end
log("auto capture Osprey aktif")
log(("zona diingat dari sebelumnya: %d"):format((function() local n = 0 for _ in pairs(memory) do n += 1 end return n end)()))
task.spawn(function()
  while current() do
    local ok, err = pcall(function()
      local list = zones()
      local squads = reconSquads()
      local need = {}
      for _, z in ipairs(list) do
        if not zoneMine(z) then
          local have = squadsIn(z, squads) + (promised[zoneKey(z)] or 0)
          if have < K.PER_ZONE then need[#need + 1] = { z = z, want = K.PER_ZONE - have } end
        end
      end
      local mineN = 0
      for _, z in ipairs(list) do if zoneMine(z) then mineN += 1 end end
      local planes0 = ospreys()
      local freeN = 0
      for _, sq in ipairs(squads) do
        local inZone = false
        for _, z in ipairs(list) do if inside(z, posOf(sq)) then inZone = true end end
        if not inZone then freeN += 1 end
      end
      local lines = {
        ("Zona: %d milikmu / %d diketahui, %d butuh squad"):format(mineN, #list, #need),
        ("Osprey (helipad darat): %d   Recon Squad bebas: %d / %d"):format(#planes0, freeN, #squads),
      }
      for _, h in ipairs(planes0) do
        local cargo = {}
        for _, p in ipairs({ "Cargo", "Cargo2" }) do
          local id = attr(h, p .. "SquadId")
          if id then cargo[#cargo + 1] = tostring(id) end
        end
        lines[#lines + 1] = ("- %s [%s]: %s"):format(h.Name, #cargo > 0 and table.concat(cargo, "+") or "kosong",
          doing[h] or (busy[h] and "bertugas" or (onGround(h) and "siap di helipad" or "terbang")))
      end
      local kinds, folder = {}, workspace:FindFirstChild("Squads")
      for _, sq in ipairs(folder and folder:GetChildren() or {}) do
        if mine(sq) then local id = tostring(attr(sq, "SquadId")) kinds[id] = (kinds[id] or 0) + 1 end
      end
      local parts = {}
      for id, n in pairs(kinds) do parts[#parts + 1] = id .. " " .. n end
      table.sort(parts)
      lines[#lines + 1] = "Squad di darat: " .. (#parts > 0 and table.concat(parts, ", ") or "tidak ada (kerahkan dari Barracks)")
      lines[#lines + 1] = lastNote ~= "" and ("Info: " .. lastNote) or ""
      S.lines = lines
      if #need == 0 then
        noteOnce(#list > 0 and ("%d zona: semua milikmu atau sudah dijaga 2 Recon Squad"):format(#list)
          or "belum ada zona terlihat: jelajahi peta (kamera / unit) supaya zona termuat dan diingat")
        return
      end
      -- free squads: not inside any zone, not already picked
      local taken = {}
      for _, s in ipairs(squads) do
        for _, z in ipairs(list) do if inside(z, posOf(s)) then taken[s] = true end end
      end
      local free = {}
      for _, s in ipairs(squads) do if not taken[s] then free[#free + 1] = s end end
      local planes = ospreys()
      if #planes == 0 then noteOnce("tidak ada Osprey (MV-22B) dengan pangkalan Helipad di darat") return end
      for _, h in ipairs(planes) do
        if not busy[h] and aboard(h) > 0 and #need > 0 then
          local hp = posOf(h)
          table.sort(need, function(a, b)
            return hp and (a.z.Position - hp).Magnitude < (b.z.Position - hp).Magnitude or false
          end)
          local job = table.remove(need, 1)
          busy[h] = true
          task.spawn(trip, h, job.z, {})
        elseif not busy[h] and onGround(h) and aboard(h) == 0 and #need > 0 then
          if #free == 0 then noteOnce(("butuh Recon Squad lagi: %d zona belum terjaga"):format(#need)) break end
          local hp = posOf(h)
          -- nearest zone to this Osprey first
          table.sort(need, function(a, b)
            return hp and (a.z.Position - hp).Magnitude < (b.z.Position - hp).Magnitude or false
          end)
          local job = table.remove(need, 1)
          -- squads closest to the Osprey
          table.sort(free, function(a, b)
            local pa, pb = posOf(a), posOf(b)
            return hp and pa and pb and (pa - hp).Magnitude < (pb - hp).Magnitude or false
          end)
          local picks = {}
          while #picks < math.min(job.want, K.PER_ZONE) and #free > 0 do picks[#picks + 1] = table.remove(free, 1) end
          busy[h] = true
          task.spawn(trip, h, job.z, picks)
        end
      end
    end)
    if not ok then log("ERROR: " .. tostring(err)) end
    task.wait(K.TICK)
  end
  log("auto capture Osprey berhenti")
end)
