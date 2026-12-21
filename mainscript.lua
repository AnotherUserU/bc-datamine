-- Build and Conquer HUB: ESP + rudal (auto-mark) + auto-shuffle dalam SATU script & SATU panel.
-- Auto capture lama dihapus (2026-12-17): diganti osprey.lua (Osprey + Recon Squad, dimuat dari menu BC Main).
-- INTERNAL (Delta). Satu file karena executor menjalankan satu loadstring (pengecualian batas 800 baris).
-- Aturan thread (pelajaran dari "MACET render" / panel stuck "Label"): thread yang menggambar panel TIDAK pernah
-- memanggil fungsi game (remote, GameActions, modul game). Semua panggilan game ada di thread kerja; panel hanya
-- membaca variabel biasa. Error render ditampilkan di panel (tidak disembunyikan).
-- Jalankan ulang = versi lama (termasuk script ESP/capture/shuffle terpisah) berhenti sendiri.
-- Tombol: Alt (bisa diganti di judul panel) = sembunyikan panel, "=" = MARK rudal, "-" = muat + scan ulang ESP.
if game.GameId ~= 10757247806 and game.PlaceId ~= 128932993700586 then return end
-- auto rejoin: daftarkan script ini + muat util.lua sekali (lihat util.lua)
do
  local G = (getgenv and getgenv()) or _G
  G.BC_RELOAD = G.BC_RELOAD or {}
  for _, n in ipairs({ "esp.lua", "autocapture.lua", "autoshuffle.lua" }) do G.BC_RELOAD[n] = nil end
  G.BC_RELOAD["mainscript.lua"] = true
  if not G.BC_UTIL and not G.BC_UTIL_LOADING then
    G.BC_UTIL_LOADING = true
    task.spawn(function()
      pcall(function() loadstring(game:HttpGet("https://raw.githubusercontent.com/AnotherUserU/bc-datamine/main/util.lua"))() end)
      G.BC_UTIL_LOADING = nil
    end)
  end
end
local G = (getgenv and getgenv()) or _G
for _, key in ipairs({ "BC_HUB", "BC_ESP_INT", "BC_CAPTURE", "BC_SHUFFLE" }) do
  for _, env in ipairs({ G, _G }) do
    if env[key] then pcall(env[key].stop) env[key] = nil end
  end
end
local GUI_PARENT = (gethui and gethui()) or game:GetService("CoreGui")
local RUN_ID = ("%04x"):format(math.random(0, 0xffff))
local K = {}                     -- konstanta (dikumpulkan: batas 200 local per fungsi di Luau)
GUI_PARENT:SetAttribute("BCHubRun", RUN_ID)
for _, a in ipairs({ "BCEspRun", "BCCaptureRun", "BCShuffleRun" }) do GUI_PARENT:SetAttribute(a, "hub") end
K.OLD_GUIS = { BCHub = true, BCEspInt = true, BCEspIntPanel = true, BCCapturePanel = true, BCShufflePanel = true }
for _, old in ipairs(GUI_PARENT:GetChildren()) do
  if K.OLD_GUIS[old.Name] then old:Destroy() end
end
if not game:IsLoaded() then game.Loaded:Wait() end

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local CS = game:GetService("CollectionService")
local UIS = game:GetService("UserInputService")
local HttpService = game:GetService("HttpService")
local StarterGui = game:GetService("StarterGui")
local lp = Players.LocalPlayer

local GameActions = require(RS:WaitForChild("GameActions"))
local Politics = require(RS:WaitForChild("Politics"))
local ShipKinds
pcall(function() ShipKinds = require(RS:WaitForChild("ShipKinds", 10)) end)

local alive = true
local conns = {}
local function current() return alive and GUI_PARENT:GetAttribute("BCHubRun") == RUN_ID end
local function connect(signal, fn) conns[#conns + 1] = signal:Connect(fn) end
local function attr(i, k)
  local ok, v = pcall(i.GetAttribute, i, k)
  return ok and v or nil
end
local function playerName(id)
  local p = id and Players:GetPlayerByUserId(id)
  return p and p.Name or tostring(id)
end

-- ===== log aktivitas: satu file per KATEGORI per SESI (rejoin = sesi baru, file lama tidak tertimpa) =====
-- bchub/<tanggal_jam>_<server>_<kategori>.txt  + 6 baris terakhir per kategori untuk panel.
local HUB_DIR = "bchub"
local SESSION = os.date("%Y%m%d_%H%M%S") .. "_" .. tostring(game.JobId):sub(1, 8)
K.CATEGORY_FILE = { HUB = "hub", ESP = "esp", MIS = "rudal", CAP = "capture", SHUF = "shuffle" }
pcall(makefolder, HUB_DIR)
local recent = { ESP = {}, MIS = {}, CAP = {}, SHUF = {}, HUB = {} }
local logStarted = {}
-- Sensor data rahasia sebelum ditulis ke file / dikirim: URL webhook dan cookie Roblox (.ROBLOSECURITY).
-- Dipakai di setiap jalur tulis log dan di setiap data yang dikirim ke Discord.
local function redact(s)
  s = tostring(s)
  s = s:gsub("https?://[%w%.]*discord[%w]*%.com/api/webhooks/[%w_%-/]+", "[webhook disensor]")
  s = s:gsub("_|WARNING:%-DO%-NOT%-SHARE%-THIS[^%s\"']*", "[cookie disensor]")
  s = s:gsub("%.ROBLOSECURITY=[^%s;\"']+", ".ROBLOSECURITY=[cookie disensor]")
  return s
end
local function log(tag, msg)
  msg = redact(msg)
  local stamp = os.date("%H:%M:%S")
  local list = recent[tag]
  list[#list + 1] = stamp .. " " .. msg
  if #list > 6 then table.remove(list, 1) end
  local file = ("%s/%s_%s.txt"):format(HUB_DIR, SESSION, K.CATEGORY_FILE[tag] or "hub")
  local line = stamp .. " " .. msg .. "\n"
  pcall(function()
    if logStarted[file] and appendfile then appendfile(file, line) return end
    writefile(file, line)
    logStarted[file] = true
  end)
end
log("HUB", "=== BC Hub mulai ===")
local sendLog                  -- kirim log ke webhook Discord (didefinisikan di bagian WEBHOOK)
local ownerNotify              -- kabar shuffle ke webhook pemilik (didefinisikan di bagian WEBHOOK)

-- =====================================================================================================
-- ESP
-- =====================================================================================================
K.M_PER_STUD = 0.28
K.MAX_DIST_M = 1500
K.ESP_EVERY = 0.3
K.RESCAN_DEBOUNCE = 1
K.STREAM_EVERY = 90
K.LABEL_UP = 4
K.SUB_DIVE_Z = 1.5

local TEMPLATE_KIND = {}
local function addKind(kind, list) for _, t in ipairs(list) do TEMPLATE_KIND[t] = kind end end
addKind("ad", { "Stinger MANPADS", "Mistral MANPADS", "Igla-S MANPADS", "AA Gun", "RapidFire", "M163 VADS", "CIWS",
  "Mistral Launcher", "VL MICA Launcher", "S-300 Launcher", "US PAC-2 Launcher", "PatriotPac2", "Pantsir", "Iron Dome",
  "Enduring Shield Launcher", "US PAC-3 MSE Launcher", "SAMP-TG", "S-400 Launcher", "PatriotPac3", "THAAD Launcher",
  "S-500Launcher", "Arrow3", "Aquilla Base Launcher" })
addKind("ew", { "Early Warning Radar" })
addKind("rudal", { "SRBMLauncher", "IskanderLauncher", "FP-5 Flamingo Launcher", "MRBMLauncher", "FP9 Pelican Launcher",
  "ClusterBMLauncher", "B-Strike1000Launcher", "M270Launcher", "MdCN Launcher", "ASBMLauncher", "Himars PrSM",
  "B-STRIKE 2500 Launcher", "Zircon Launcher", "Hypersonic BM Launcher", "ATACMS Cluster Launcher", "HeavyMRBMLauncher",
  "GLCM Launcher", "CoastalLauncher", "Dark Eagle Launcher", "B-STRIKE Hypersonic launcher", "Typhon Launcher",
  "Blackbeard Launcher", "Hades Launcher", "M51 Launcher" })
addKind("drone", { "LUCAS Launcher", "Switchblade Launcher", "Shahed Launcher", "Rodeur 330 Rail", "Veloce 330 Rail",
  "Shahed-236 Launcher", "Red Wolf Launcher", "Barracuda Launcher", "One Way Effector Rail", "Karrar Launcher",
  "Geran-5 Launcher" })
addKind("icbm", { "MissileSilo" })   -- Silo ICBM (MIRV)
addKind("wh", { "Medium Military Warehouse" })
addKind("fac", { "LargeMilitaryFactory" })

-- Prioritas MARK: semua tingkat 1 dulu, sisa slot ke tingkat 2, dst; dalam satu tingkat urut jarak.
local PRIORITY_TIERS = {
  { "aquilla", "s500", "arrow3" },
  { "hypersonic", "zircon" },
  { "sampt", "s400", "pac3", "earlywarningradar" },
  { "fp9", "bstrike2500", "mrbm" },
}

local CATS = {
  { id = "wh",    label = "Medium Warehouse",   color = Color3.fromRGB(255, 170, 40),  on = false },
  { id = "ad",    label = "Air Defense",        color = Color3.fromRGB(255, 70, 70),   on = true },
  { id = "ew",    label = "Early Warning (EW)", color = Color3.fromRGB(255, 140, 200), on = true },
  { id = "rudal", label = "Missile Launcher",   color = Color3.fromRGB(220, 90, 255),  on = true },
  { id = "icbm",  label = "ICBM Silo",          color = Color3.fromRGB(255, 40, 40),   on = true },
  { id = "drone", label = "Drone Launcher",     color = Color3.fromRGB(60, 210, 255),  on = false },
  { id = "fac",   label = "Large Mil Factory",  color = Color3.fromRGB(255, 230, 60),  on = false },
  { id = "ship",  label = "Ship",               color = Color3.fromRGB(90, 160, 255),  on = true },
  { id = "sub",   label = "Submarine",          color = Color3.fromRGB(0, 255, 190),   on = true },
}
local CAT = {}
for _, c in ipairs(CATS) do CAT[c.id] = c end
K.MINE_COLOR, K.DEAD_COLOR = Color3.fromRGB(80, 220, 80), Color3.fromRGB(150, 150, 150)
-- show = sakelar utama label ESP (default mati). Kategori tetap dipakai MARK rudal walau label mati.
local esp = { show = false, mine = false, hideDead = true, stream = true, status = "Ready", scanning = false, dirty = true }
local entries = {}            -- model -> entry
local playerOn = {}           -- UserId -> false kalau dimatikan

local holder = Instance.new("Folder")
holder.Name = "BCEspInt"
holder.Parent = GUI_PARENT

local function norm(s) return (s:lower():gsub("[^%w]", "")) end
local function priorityOf(name)
  local n = norm(name)
  for i, tier in ipairs(PRIORITY_TIERS) do
    for _, w in ipairs(tier) do if n:find(w, 1, true) then return i end end
  end
  return #PRIORITY_TIERS + 1
end

local function firstPart(m)
  if m:IsA("Model") and m.PrimaryPart then return m.PrimaryPart end
  local d = m:FindFirstChild("DetailBounds")
  if d and d:IsA("BasePart") then return d end
  return m:FindFirstChildWhichIsA("BasePart", true)
end

local function makeLabel(e)
  local bb = Instance.new("BillboardGui")
  bb.AlwaysOnTop, bb.LightInfluence, bb.ResetOnSpawn = true, 0, false
  bb.Size = UDim2.fromOffset(260, 16)
  bb.MaxDistance = K.MAX_DIST_M / K.M_PER_STUD
  local t = Instance.new("TextLabel")
  t.BackgroundTransparency, t.Size = 1, UDim2.fromScale(1, 1)
  t.Font, t.TextSize, t.TextStrokeTransparency = Enum.Font.GothamBold, 13, 0
  t.Parent = bb
  if e.ship then
    bb.Adornee = firstPart(e.model)
    bb.StudsOffsetWorldSpace = Vector3.new(0, 12, 0)
  else
    local a = Instance.new("Attachment")
    a.WorldPosition = e.point + Vector3.new(0, K.LABEL_UP, 0)
    a.Parent = workspace.Terrain
    e.att = a
    bb.Adornee = a
  end
  bb.Enabled = false
  bb.Parent = holder
  e.bb, e.txt = bb, t
end

local function buildingEntry(m)
  local tmpl = attr(m, "RoadTemplateName") or (m.Name:sub(1, 6) == "Placed" and m.Name:sub(7)) or m.Name
  local kind = TEMPLATE_KIND[tmpl]
  if not kind then return nil end
  local p = firstPart(m)
  if not p then return nil end
  local gx, gz = tonumber(attr(m, "RoadGridX")), tonumber(attr(m, "RoadGridZ"))
  local name = m.Name:sub(1, 6) == "Placed" and m.Name:sub(7) or tmpl
  return { model = m, kind = kind, owner = tonumber(attr(m, "PlacementOwnerUserId")), name = name,
           prio = priorityOf(name), point = (gx and gz) and Vector3.new(gx, p.Position.Y, gz) or p.Position }
end

local function shipEntry(m)
  if not m:IsA("Model") then return nil end
  local sub = attr(m, "Submarine") == true
  local e = { model = m, kind = sub and "sub" or "ship", ship = true, owner = tonumber(attr(m, "OwnerUserId")),
              name = "Ship", prio = sub and #PRIORITY_TIERS + 2 or #PRIORITY_TIERS + 1 }
  if ShipKinds then
    -- nama kelas lewat fungsi game: di thread sendiri, hasilnya hanya ditulis ke tabel
    task.spawn(function()
      local ok, n = pcall(ShipKinds.ClassName, m)
      if ok and n then e.name = n end
    end)
  end
  return e
end

local function dropEntry(m)
  local e = entries[m]
  if not e then return end
  pcall(function() e.bb:Destroy() end)
  if e.att then pcall(function() e.att:Destroy() end) end
  entries[m] = nil
end

local function scan()
  local seen = {}
  local placed = workspace:FindFirstChild("PlacedRoads")
  for _, m in ipairs(placed and placed:GetChildren() or {}) do
    seen[m] = true
    if not entries[m] then
      local e = buildingEntry(m)
      if e then makeLabel(e) entries[m] = e end
    end
  end
  local ships = workspace:FindFirstChild("Ships")
  for _, m in ipairs(ships and ships:GetChildren() or {}) do
    seen[m] = true
    if not entries[m] and firstPart(m) then
      local e = shipEntry(m)
      if e then makeLabel(e) entries[m] = e end
    end
  end
  for m in pairs(entries) do if not seen[m] or not m.Parent then dropEntry(m) end end
end

local function isMine(e) return e.owner == lp.UserId end
local function isDead(e)
  if attr(e.model, "Destroyed") == true then return true end
  return not e.ship and attr(e.model, "Operational") == false
end
local function submerged(e)
  local mo = attr(e.model, "ShipMotion")
  return typeof(mo) == "Vector3" and mo.Z > K.SUB_DIVE_Z
end
local function posOf(e)
  if e.ship then
    local ok, cf = pcall(e.model.GetPivot, e.model)
    return ok and cf.Position or nil
  end
  return e.point
end

local function wanted(e, dead)
  if not CAT[e.kind].on then return false end
  if dead and esp.hideDead then return false end
  if isMine(e) then return esp.mine end
  return playerOn[e.owner] ~= false
end

local function extraInfo(e)
  if e.ship then
    local hp, mx = attr(e.model, "ShipHealth"), attr(e.model, "ShipHealthMax")
    local s = (type(hp) == "number" and type(mx) == "number" and mx > 0) and (" %d%%"):format(hp / mx * 100) or ""
    if e.kind == "sub" and submerged(e) then s = s .. " SELAM" end
    return s
  end
  if e.kind == "icbm" then
    local left = (tonumber(attr(e.model, "ReloadingUntil")) or 0) - workspace:GetServerTimeNow()
    local s = (" MIRV %d"):format(tonumber(attr(e.model, "MirvWarheads")) or 4)
    if left > 0 then s = s .. (" RELOAD %ds"):format(math.ceil(left))
    elseif attr(e.model, "MissileLoaded") == false or attr(e.model, "AwaitingMissileStock") == true then s = s .. " KOSONG"
    else s = s .. " SIAP" end
    return s
  end
  if e.kind == "ad" then
    local ammo, mag = attr(e.model, "PatriotAmmo"), attr(e.model, "PatriotMagazine")
    local s = (ammo and mag) and (" %s/%s"):format(tostring(ammo), tostring(mag)) or ""
    if attr(e.model, "PatriotResupplying") == true then s = s .. " RELOAD" end
    if attr(e.model, "PatriotEnabled") == false then s = s .. " OFF" end
    return s
  end
  return ""
end

local function updateLabels()
  local cam = workspace.CurrentCamera.CFrame.Position
  for m, e in pairs(entries) do
    if not m.Parent then dropEntry(m) continue end
    local dead = isDead(e)
    local show = esp.show and wanted(e, dead)
    if show then
      local p = posOf(e)
      local dist = p and math.floor((p - cam).Magnitude * K.M_PER_STUD + 0.5) or 0
      e.txt.Text = ("%s%s [%s]%s %dm"):format(dead and "[DEAD] " or "", e.name, playerName(e.owner), extraInfo(e), dist)
      e.txt.TextColor3 = dead and K.DEAD_COLOR or (isMine(e) and K.MINE_COLOR or CAT[e.kind].color)
    end
    if e.bb.Enabled ~= show then e.bb.Enabled = show end
  end
end

local function streamAll()
  if not workspace.StreamingEnabled then return end
  local f = workspace:FindFirstChild("Plots")
  for _, plot in ipairs(f and f:GetChildren() or {}) do
    if not alive then return end
    local ok, c = pcall(function() return plot:IsA("BasePart") and plot.Position or plot:GetPivot().Position end)
    if ok then
      for _, dx in ipairs({ -200, 0, 200 }) do
        for _, dz in ipairs({ -200, 0, 200 }) do
          pcall(lp.RequestStreamAroundAsync, lp, c + Vector3.new(dx, 0, dz), 10)
        end
      end
    end
  end
end

local function fullRescan()
  if esp.scanning then return end
  esp.scanning, esp.status = true, "Loading every city..."
  task.spawn(function()
    streamAll()
    task.wait(2)
    local ok, err = pcall(scan)
    local n = 0
    for _ in pairs(entries) do n = n + 1 end
    esp.status = ok and ("%d objects found"):format(n) or ("Scan ERR: " .. tostring(err))
    if not ok then log("ESP", esp.status) end
    esp.scanning = false
  end)
end

local function watchFolder(name)
  task.spawn(function()
    local f = workspace:WaitForChild(name, 30)
    if not f or not alive then return end
    connect(f.ChildAdded, function() esp.dirty = true end)
    connect(f.ChildRemoved, function(m) dropEntry(m) end)
    esp.dirty = true
  end)
end
watchFolder("PlacedRoads")
watchFolder("Ships")

-- ===== Sembunyikan gedung (HANYA di layar sendiri) selain air defense & peluncur rudal, supaya lebih ringan =====
-- Part/decal dibuat transparan lewat LocalTransparencyModifier (tidak digambar), partikel/lampu/GUI gedung dimatikan.
-- Tidak mengubah apa pun di server. Dimatikan / script berhenti = semua dikembalikan seperti semula.
K.KEEP_KIND = { ad = true, rudal = true }
K.HIDE_BATCH = 25            -- model per frame saat menyembunyikan (supaya tidak patah-patah)
local hideOpt = { on = false, count = 0, busy = false }
local hiddenModels = {}          -- model -> { conn, saved = { [instance] = Enabled lama } }
K.TOGGLE_CLASSES = { "ParticleEmitter", "Beam", "Trail", "Light", "Fire", "Smoke", "Sparkles", "SurfaceGui", "BillboardGui" }

local function keepVisible(m)
  local tmpl = attr(m, "RoadTemplateName") or (m.Name:sub(1, 6) == "Placed" and m.Name:sub(7)) or m.Name
  return K.KEEP_KIND[TEMPLATE_KIND[tmpl]] == true
end
local function hideInstance(rec, d)
  if d:IsA("BasePart") or d:IsA("Decal") then d.LocalTransparencyModifier = 1 return end
  for _, cls in ipairs(K.TOGGLE_CLASSES) do
    if d:IsA(cls) then
      if rec.saved[d] == nil then rec.saved[d] = d.Enabled end
      d.Enabled = false
      return
    end
  end
end
local function hideModel(m)
  if hiddenModels[m] or keepVisible(m) then return end
  local rec = { saved = {} }
  hiddenModels[m] = rec
  hideOpt.count = hideOpt.count + 1
  for _, d in ipairs(m:GetDescendants()) do pcall(hideInstance, rec, d) end
  rec.conn = m.DescendantAdded:Connect(function(d) pcall(hideInstance, rec, d) end)
end
local function showModel(m)
  local rec = hiddenModels[m]
  if not rec then return end
  hiddenModels[m] = nil
  hideOpt.count = hideOpt.count - 1
  pcall(function() rec.conn:Disconnect() end)
  if not m.Parent then return end
  for _, d in ipairs(m:GetDescendants()) do
    if d:IsA("BasePart") or d:IsA("Decal") then pcall(function() d.LocalTransparencyModifier = 0 end) end
  end
  for d, was in pairs(rec.saved) do pcall(function() d.Enabled = was end) end
end
local function showAllBuildings()
  for m in pairs(hiddenModels) do showModel(m) end
end
local function applyHide()
  if hideOpt.busy then return end
  hideOpt.busy = true
  task.spawn(function()
    local placed = workspace:FindFirstChild("PlacedRoads")
    for i, m in ipairs(placed and placed:GetChildren() or {}) do
      if not hideOpt.on or not alive then break end
      pcall(hideModel, m)
      if i % K.HIDE_BATCH == 0 then task.wait() end
    end
    if not hideOpt.on then showAllBuildings() end
    hideOpt.busy = false
  end)
end
local function setHide(on)
  hideOpt.on = on
  log("ESP", "sembunyikan gedung: " .. (on and "ON" or "OFF"))
  if on then applyHide() else task.spawn(showAllBuildings) end
end
task.spawn(function()
  local placed = workspace:WaitForChild("PlacedRoads", 30)
  if not placed or not alive then return end
  connect(placed.ChildAdded, function(m)
    task.wait(1)               -- tunggu atribut template terisi
    if hideOpt.on and alive then pcall(hideModel, m) end
  end)
  connect(placed.ChildRemoved, function(m)
    local rec = hiddenModels[m]
    if rec then pcall(function() rec.conn:Disconnect() end) hiddenModels[m] = nil hideOpt.count = hideOpt.count - 1 end
  end)
end)

-- =====================================================================================================
-- RUDAL: auto-mark lewat fungsi game MissileTargeting.assignTarget (getgc)
-- =====================================================================================================
local mis = { limit = 0, fill = false, baseKey = nil, status = "Open missile targeting in the game first.", busy = false }

local function bases()
  local list = {}
  local f = workspace:FindFirstChild("Plots")
  for _, p in ipairs(f and f:GetChildren() or {}) do
    local owner = tonumber(attr(p, "OwnerUserId"))
    if owner and owner ~= lp.UserId and p:IsA("BasePart") then
      list[#list + 1] = { key = ("%d,%d"):format(math.floor(p.Position.X), math.floor(p.Position.Z)),
        name = ("%s (%s)"):format(tostring(attr(p, "CountryName") or "?"), playerName(owner)),
        cx = p.Position.X, cz = p.Position.Z, hx = p.Size.X / 2, hz = p.Size.Z / 2 }
    end
  end
  table.sort(list, function(a, b) return a.name < b.name end)
  return list
end
local function selectedBase()
  for _, b in ipairs(bases()) do if b.key == mis.baseKey then return b end end
  return nil
end

local assignFn
local function findAssign()
  if assignFn or not getgc then return assignFn end
  for _, f in ipairs(getgc()) do
    if type(f) == "function" then
      local ok, n, s = pcall(debug.info, f, "ns")
      if ok and n == "assignTarget" and type(s) == "string" and s:find("MissileTargeting", 1, true) then
        assignFn = f
        return f
      end
    end
  end
  return nil
end

K.STOP_WORDS = { "limit reached", "No more", "Select a munition" }
local function isStop(msg)
  for _, w in ipairs(K.STOP_WORDS) do if tostring(msg):find(w, 1, true) then return true end end
  return false
end

local function isAlly(e)
  return e.owner ~= nil and ("," .. tostring(lp:GetAttribute("AlliedUserIds") or "") .. ","):find("," .. tostring(e.owner) .. ",", 1, true) ~= nil
end
local function markCandidates()
  local cam = workspace.CurrentCamera.CFrame.Position
  local base = selectedBase()
  local list = {}
  for _, e in pairs(entries) do
    local dead = isDead(e)
    local p = posOf(e)
    if p and not isMine(e) and not isAlly(e) and not dead and wanted(e, dead) and not (e.kind == "sub" and submerged(e))
      and (base == nil or (math.abs(p.X - base.cx) <= base.hx and math.abs(p.Z - base.cz) <= base.hz)) then
      list[#list + 1] = { e = e, p = p, d = (p - cam).Magnitude }
    end
  end
  table.sort(list, function(a, b)
    if a.e.prio ~= b.e.prio then return a.e.prio < b.e.prio end
    return a.d < b.d
  end)
  return list
end

-- dijalankan di thread sendiri (memanggil fungsi game); hanya menulis mis.status
local function markWork()
  local fn = findAssign()
  if not fn then mis.status = "Open missile targeting in the game first." return end
  local limit = mis.limit > 0 and mis.limit or math.huge
  local list = markCandidates()
  local n, skipped, stopMsg = 0, 0, nil
  repeat
    local passN = 0
    for _, c in ipairs(list) do
      if n >= limit then break end
      local ok, res, msg = pcall(fn, c.p, true)
      if ok and res then
        n, passN = n + 1, passN + 1
      else
        msg = ok and msg or res
        if isStop(msg) then stopMsg = msg break end
        skipped = skipped + 1
      end
    end
  until stopMsg or not mis.fill or passN == 0 or n >= limit
  mis.status = ("Marked %d of %d targets%s%s"):format(n, #list,
    skipped > 0 and (", %d ditolak"):format(skipped) or "",
    (n == 0 and stopMsg) and (" | " .. tostring(stopMsg)) or "")
  log("MIS", mis.status)
end
local function mark()
  if mis.busy then return end
  mis.busy, mis.status = true, "Marking..."
  task.spawn(function()
    local ok, err = pcall(markWork)
    if not ok then mis.status = "MARK ERR: " .. tostring(err) log("MIS", mis.status) end
    mis.busy = false
  end)
end

-- =====================================================================================================
-- AUTO SHUFFLE sampai Augustus Vale (Politics.Rare, penanda r = true di pool)
-- State dibaca sendiri dari atribut JSON (tanpa fungsi game). Statistik + riwayat disimpan per akun di workspace.
-- =====================================================================================================
local SHUFFLE_COST = tonumber(Politics.ShuffleCost) or 25
local STATE_ATTR = Politics.StateAttribute or "PoliticsState"
local READY_ATTR = Politics.ReadyAttribute or "CityHallReady"
K.SHUFFLE_GAP = 1.5
K.STATE_WAIT = 5
K.HISTORY_MAX = 30
local ShuffleRemote = RS:WaitForChild(Politics.RemoteFolderName or "PoliticsRemotes"):WaitForChild("Shuffle")
local STATS_FILE = "bc_shuffle_stats_" .. lp.UserId .. ".json"

local shuf = { on = false, found = false, count = 0, spent = 0, fails = 0, pp = 0, ready = false,
               status = "OFF", pool = "-", err = "", history = {} }
pcall(function()
  if not (isfile and isfile(STATS_FILE)) then return end
  local saved = HttpService:JSONDecode(readfile(STATS_FILE))
  shuf.count = tonumber(saved.count) or 0
  shuf.spent = tonumber(saved.spent) or 0
  shuf.fails = tonumber(saved.fails) or 0
  if type(saved.history) == "table" then shuf.history = saved.history end
  log("SHUF", ("lanjut dari simpanan: %d shuffle, %d PP"):format(shuf.count, shuf.spent))
end)
local function saveShuffle()
  pcall(writefile, STATS_FILE, HttpService:JSONEncode({ count = shuf.count, spent = shuf.spent, fails = shuf.fails,
    history = shuf.history }))
end

local function readPolitics()
  local raw = lp:GetAttribute(STATE_ATTR)
  local empty = { pp = 0, pool = {} }
  if type(raw) ~= "string" or raw == "" then return empty end
  local ok, t = pcall(HttpService.JSONDecode, HttpService, raw)
  if not ok or type(t) ~= "table" then return empty end
  return { pp = math.floor(tonumber(t.pp) or 0), pool = type(t.pool) == "table" and t.pool or {} }
end
local function poolText(pool)
  local parts = {}
  for _, c in ipairs(pool) do
    if type(c) == "table" then
      parts[#parts + 1] = c.r == true and "AUGUSTUS VALE 5*" or ("%s %s*"):format(tostring(c.n or "?"), tostring(c.s or "?"))
    end
  end
  return #parts > 0 and table.concat(parts, ", ") or "(kosong)"
end
local function rareIndex(pool)
  for i, c in ipairs(pool) do if type(c) == "table" and c.r == true then return i end end
  return nil
end
local function addHistory(text)
  table.insert(shuf.history, 1, os.date("%d/%m %H:%M") .. " " .. text)
  while #shuf.history > K.HISTORY_MAX do table.remove(shuf.history) end
end

local function onFound(pool, i)
  shuf.found, shuf.on = true, false
  shuf.status = ("AUGUSTUS FOUND (candidate %d)! Open City Hall and appoint."):format(i)
  addHistory(("#%d DITEMUKAN AUGUSTUS VALE"):format(shuf.count))
  saveShuffle()
  log("SHUF", ("DITEMUKAN Augustus slot %d setelah %d shuffle (%d PP). Pool: %s"):format(i, shuf.count, shuf.spent, poolText(pool)))
  pcall(StarterGui.SetCore, StarterGui, "SendNotification",
    { Title = "Auto Shuffle", Text = "Augustus Vale muncul! Buka City Hall dan appoint.", Duration = 30 })
  if sendLog then sendLog("AUGUSTUS VALE DITEMUKAN! Buka City Hall dan appoint.") end
  if ownerNotify then
    ownerNotify(("@here **AUGUSTUS VALE DITEMUKAN!** Pemain: %s | kandidat ke-%d | shuffle ke-%d | PP terpakai %d")
      :format(lp.Name, i, shuf.count, shuf.spent))
  end
end

local function shuffleOnce()
  local before = lp:GetAttribute(STATE_ATTR)
  local ok, res, msg = pcall(ShuffleRemote.InvokeServer, ShuffleRemote)
  if not ok or res ~= true then
    shuf.fails = shuf.fails + 1
    shuf.err = (ok and "refused: " or "error: ") .. tostring(ok and (msg or res) or res)
    addHistory("GAGAL " .. shuf.err)
    saveShuffle()
    log("SHUF", shuf.err)
    return
  end
  shuf.count, shuf.spent, shuf.err = shuf.count + 1, shuf.spent + SHUFFLE_COST, ""
  local t0 = os.clock()
  while lp:GetAttribute(STATE_ATTR) == before and os.clock() - t0 < K.STATE_WAIT do task.wait(0.1) end
  local s = readPolitics()
  shuf.pp, shuf.pool = s.pp, poolText(s.pool)
  addHistory(("#%d %s"):format(shuf.count, shuf.pool))
  saveShuffle()
  log("SHUF", ("#%d PP %d | %s"):format(shuf.count, s.pp, shuf.pool))
  local i = rareIndex(s.pool)
  if i then onFound(s.pool, i) end
end

local function shuffleStep()
  shuf.ready = lp:GetAttribute(READY_ATTR) == true
  local s = readPolitics()
  shuf.pp = s.pp
  if shuf.pool == "-" then shuf.pool = poolText(s.pool) end
  if not shuf.on then return 1 end
  if not shuf.ready then shuf.status = "You need a finished City Hall" return 2 end
  local i = rareIndex(s.pool)
  if i then onFound(s.pool, i) return 1 end
  if s.pp < SHUFFLE_COST then
    shuf.status = ("Waiting for political power %d/%d"):format(s.pp, SHUFFLE_COST)
    return 2
  end
  shuf.status = "Shuffle..."
  shuffleOnce()
  return K.SHUFFLE_GAP
end

-- =====================================================================================================
-- KAMERA REKAM SAAT AFK: server hanya mengirim event rudal di sekitar posisi KAMERA pemain (PlotInterest /
-- RemoteViewFocus). Setelah 5 menit tanpa input, kamera (sungguhan) dipindah ke pertempuran terbesar supaya
-- event di sana ikut terekam. Input apa pun = kamera langsung dikembalikan. Default mati; pengaturan disimpan.
-- Titik pertempuran dihitung dari posisi intercept / ledakan / tujuan rudal yang terdengar oleh log perang.
-- =====================================================================================================
K.CAMREC_FILE = "bc_hub_camrec.txt"
K.CAMREC_IDLE = 300          -- detik tanpa input sebelum kamera rekam aktif
K.CAMREC_WINDOW = 90         -- detik; kejadian selama ini dipakai untuk mencari pertempuran terbesar
K.CAMREC_CELL = 1000         -- stud; kotak pengelompokan kejadian
K.CAMREC_HEIGHT, K.CAMREC_BACK = 900, 700
K.CAMREC_MOVE_MIN = 300      -- stud; kamera hanya dipindah kalau pertempuran bergeser sejauh ini
local camrec = { on = false, active = false, lastInput = os.clock(), ignoreUntil = 0, points = {},
                 center = nil, saved = nil, status = "Mati" }
pcall(function()
  if isfile and isfile(K.CAMREC_FILE) then camrec.on = readfile(K.CAMREC_FILE):find("1") ~= nil end
end)

function camrec.note(p)
  if typeof(p) == "Vector3" then camrec.points[#camrec.points + 1] = { t = os.clock(), p = p } end
end
function camrec.observe(name, args)   -- dipanggil dari pendengar log perang (tidak menyentuh GUI)
  if name == "MissileIntercepted" then camrec.note(args[2]) return end
  if args[1] ~= "VisualBatch" or type(args[2]) ~= "table" then return end
  for _, item in ipairs(args[2]) do
    if type(item) == "table" then
      if name == "MissileFlight" and type(item[1]) == "table" then camrec.note(item[1].to)
      elseif name == "WorldEffect" then camrec.note(item[2]) end
    end
  end
end
function camrec.hotspot()            -- pusat kumpulan kejadian terbanyak dalam K.CAMREC_WINDOW detik terakhir
  local now, cells, keep = os.clock(), {}, {}
  for _, e in ipairs(camrec.points) do
    if now - e.t <= K.CAMREC_WINDOW then
      keep[#keep + 1] = e
      local key = math.floor(e.p.X / K.CAMREC_CELL) .. "," .. math.floor(e.p.Z / K.CAMREC_CELL)
      local c = cells[key] or { n = 0, sum = Vector3.zero }
      c.n, c.sum = c.n + 1, c.sum + e.p
      cells[key] = c
    end
  end
  camrec.points = keep
  local best
  for _, c in pairs(cells) do if not best or c.n > best.n then best = c end end
  if not best then return nil, 0 end
  return best.sum / best.n, best.n
end
function camrec.restore()
  if not camrec.active then return end
  camrec.active, camrec.center = false, nil
  local cam, s = workspace.CurrentCamera, camrec.saved
  pcall(function()
    cam.CameraType = s and s.type or Enum.CameraType.Custom
    cam.CameraSubject = (s and s.subject) or (lp.Character and lp.Character:FindFirstChildOfClass("Humanoid"))
    if s and s.cframe then cam.CFrame = s.cframe end
  end)
  log("HUB", "kamera rekam: kamera dikembalikan ke pemain")
end
function camrec.point(center)
  local cam = workspace.CurrentCamera
  if not camrec.active then
    camrec.saved = { type = cam.CameraType, subject = cam.CameraSubject, cframe = cam.CFrame }
    camrec.active = true
    log("HUB", "kamera rekam: aktif setelah AFK")
  end
  cam.CameraType = Enum.CameraType.Scriptable
  cam.CFrame = CFrame.lookAt(center + Vector3.new(0, K.CAMREC_HEIGHT, K.CAMREC_BACK), center)
  camrec.center = center
end
function camrec.set(on)
  camrec.on = on
  pcall(writefile, K.CAMREC_FILE, on and "1" or "0")
  camrec.lastInput = os.clock()
  if not on then camrec.restore() end
  log("HUB", "kamera rekam AFK: " .. (on and "ON" or "OFF"))
end
do   -- input pemain: catat waktunya, dan kembalikan kamera kalau sedang dipakai merekam
  local function onUserInput()
    if os.clock() < camrec.ignoreUntil or not current() then return end   -- klik anti-AFK bukan input pemain
    camrec.lastInput = os.clock()
    if camrec.active then camrec.restore() end
  end
  connect(UIS.InputBegan, onUserInput)
  connect(UIS.InputChanged, function(i)
    local t = i.UserInputType
    if t == Enum.UserInputType.MouseWheel or t == Enum.UserInputType.Touch
      or (t == Enum.UserInputType.MouseMovement and i.Delta.Magnitude >= 1) then onUserInput() end
  end)
end

-- =====================================================================================================
-- ANTI-AFK (bersama)
-- =====================================================================================================
local afk = { on = true, count = 0 }
pcall(function()
  local VirtualUser = game:GetService("VirtualUser")
  connect(lp.Idled, function()
    if not current() or not afk.on then return end
    camrec.ignoreUntil = os.clock() + 2   -- klik virtual ini jangan dianggap pemain kembali
    pcall(function()
      VirtualUser:CaptureController()
      VirtualUser:ClickButton2(Vector2.new())
    end)
    afk.count = afk.count + 1
  end)
end)

-- =====================================================================================================
-- LOG PERANG (dulu combatlog.lua): hanya MENDENGAR event server soal rudal/interceptor + atribut air defense.
-- Satu file per sesi: bccombat/<waktu>_<server>.txt, ditambah tiap 5 dtk. Event handler tidak menyentuh GUI.
-- =====================================================================================================
local COMBAT_DIR = "bccombat"
K.COMBAT_FLUSH, K.COMBAT_DEPTH = 5, 4
K.COMBAT_WORDS = { "patriot", "missile", "radar", "intercept", "combat", "ciws", "defen", "launch", "naval", "ship", "torpedo" }
K.COMBAT_ATTRS = { "PatriotAmmo", "PatriotMagazine", "PatriotReadyAt", "PatriotResupplying", "PatriotEnabled", "Operational" }
local combat = { on = true, file = nil, events = 0, watched = 0, remotes = 0, lines = {}, written = false }
local combatWatched = {}

local function cfmt(v, depth)
  depth = depth or 0
  local t = typeof(v)
  if t == "table" then
    if depth >= K.COMBAT_DEPTH then return "{...}" end
    local parts = {}
    for k, x in pairs(v) do parts[#parts + 1] = tostring(k) .. "=" .. cfmt(x, depth + 1) end
    table.sort(parts)
    return "{" .. table.concat(parts, ", ") .. "}"
  elseif t == "Instance" then
    local tmpl, owner = attr(v, "RoadTemplateName"), attr(v, "PlacementOwnerUserId")
    return "<" .. v:GetFullName() .. (tmpl and (" tmpl=" .. tostring(tmpl)) or "") .. (owner and (" owner=" .. tostring(owner)) or "") .. ">"
  elseif t == "Vector3" then
    return ("v3(%.1f,%.1f,%.1f)"):format(v.X, v.Y, v.Z)
  elseif t == "CFrame" then
    return ("cf(%.0f,%.0f,%.0f)"):format(v.X, v.Y, v.Z)
  elseif t == "number" then
    if v == math.floor(v) and math.abs(v) < 1e15 then return ("%d"):format(v) end
    if math.abs(v) >= 1e6 then return ("%.3f"):format(v) end
    return ("%.5g"):format(v)
  end
  return tostring(v)
end
local function cline(text)
  if combat.on then combat.lines[#combat.lines + 1] = ("%.3f %s"):format(workspace:GetServerTimeNow(), redact(text)) end
end

local function combatWatchBuilding(m)
  if combatWatched[m] or not m:IsA("Model") or attr(m, "PatriotMagazine") == nil then return end
  combatWatched[m] = true
  combat.watched = combat.watched + 1
  local p = m:GetPivot().Position
  local tag = ("%s owner=%s at=(%.0f,%.0f)"):format(tostring(attr(m, "RoadTemplateName")),
    tostring(attr(m, "PlacementOwnerUserId")), p.X, p.Z)
  local snap = {}
  for _, a in ipairs(K.COMBAT_ATTRS) do snap[#snap + 1] = a .. "=" .. cfmt(attr(m, a)) end
  cline("ADSNAP " .. tag .. " | " .. table.concat(snap, ", "))
  for _, a in ipairs(K.COMBAT_ATTRS) do
    connect(m:GetAttributeChangedSignal(a), function() cline(("ADATTR %s | %s=%s"):format(tag, a, cfmt(attr(m, a)))) end)
  end
end

local function combatFlush()
  if not combat.file or #combat.lines == 0 then return end
  local chunk = table.concat(combat.lines, "\n") .. "\n"
  combat.lines = {}
  if combat.written and appendfile then pcall(appendfile, combat.file, chunk)
  else pcall(writefile, combat.file, chunk) combat.written = true end
end

local function combatStart()
  if getgenv and getgenv().BC_COMBATLOG_STOP then pcall(getgenv().BC_COMBATLOG_STOP) end   -- combatlog.lua lama
  pcall(makefolder, COMBAT_DIR)
  combat.file = ("%s/%s.txt"):format(COMBAT_DIR, SESSION)
  combat.lines[#combat.lines + 1] = "-- mulai serverTime=" .. tostring(workspace:GetServerTimeNow())
  local found = {}
  for _, f in ipairs(RS:GetChildren()) do
    local low = f.Name:lower()
    for _, w in ipairs(K.COMBAT_WORDS) do
      if low:find(w, 1, true) then
        for _, r in ipairs(f:GetDescendants()) do
          if r:IsA("RemoteEvent") then
            found[#found + 1] = r:GetFullName()
            connect(r.OnClientEvent, function(...)
              local args, parts = table.pack(...), {}
              pcall(camrec.observe, r.Name, args)   -- titik pertempuran untuk kamera rekam
              if not combat.on then return end
              combat.events = combat.events + 1
              for i = 1, args.n do parts[#parts + 1] = cfmt(args[i]) end
              cline(r.Name .. " " .. table.concat(parts, " | "))
            end)
          end
        end
        break
      end
    end
  end
  combat.remotes = #found
  combat.lines[#combat.lines + 1] = "-- mendengar: " .. table.concat(found, ", ")
  local placed = workspace:FindFirstChild("PlacedRoads")
  if placed then
    for _, m in ipairs(placed:GetChildren()) do pcall(combatWatchBuilding, m) end
    connect(placed.ChildAdded, function(m) task.wait(1) pcall(combatWatchBuilding, m) end)
  end
  log("HUB", ("log perang: %d remote, %d air defense -> %s"):format(#found, combat.watched, combat.file))
end

-- =====================================================================================================
-- WEBHOOK: kirim bc_hub_log.txt (+ ringkasan) ke webhook Discord milikmu. URL disimpan lokal di workspace.
-- =====================================================================================================
K.WEBHOOK_FILE = "bc_hub_webhook.txt"
local httpRequest = (syn and syn.request) or http_request or request or (http and http.request)
local hook = { url = "", every = 0, lastSent = os.clock(), status = "Not set", busy = false }
K.AUTOSEND_FILE = "bc_hub_autosend.txt"   -- menit kirim otomatis, disimpan supaya autoexec tidak reset
pcall(function()
  if isfile and isfile(K.WEBHOOK_FILE) then hook.url = readfile(K.WEBHOOK_FILE):gsub("%s", "") end
  if isfile and isfile(K.AUTOSEND_FILE) then
    local n = tonumber((readfile(K.AUTOSEND_FILE):gsub("%s", "")))
    hook.every = (n and n > 0) and math.floor(n) * 60 or 0
  end
end)
local function validWebhook(url)
  return url:match("^https://discord%.com/api/webhooks/%d+/[%w_%-]+$") ~= nil
    or url:match("^https://discordapp%.com/api/webhooks/%d+/[%w_%-]+$") ~= nil
    or url:match("^https://%a+%.discord%.com/api/webhooks/%d+/[%w_%-]+$") ~= nil
end
-- Ambil URL webhook dari teks yang ditempel (copy-paste di HP/emulator bisa membawa karakter tak terlihat atau
-- teks lain di sekitarnya), lalu samakan ke bentuk baku https://discord.com/api/webhooks/<id>/<token>.
local function extractWebhook(text)
  local id, token = tostring(text):match("discord%w*%.com/api/webhooks/(%d+)/([%w_%-]+)")
  return id and ("https://discord.com/api/webhooks/%s/%s"):format(id, token) or nil
end
-- Kunci: hub hanya jalan dengan URL webhook pemilik. Yang disimpan di script hanya hash-nya (FNV-1a 32 bit, dua arah),
-- jadi repo publik tidak membocorkan URL. Ini kunci ringan: source tetap bisa dibaca/diubah orang.
K.KEY_HASH = "fbf0ad5c9bbc9cb0"
local function mul32(a, b)
  return (a * (b % 65536) + ((a * math.floor(b / 65536)) % 65536) * 65536) % 4294967296
end
local function fnv(s)
  local h = 2166136261
  for i = 1, #s do h = mul32(bit32.bxor(h, s:byte(i)), 16777619) end
  return h
end
local function isKey(url)
  return validWebhook(url) and ("%08x%08x"):format(fnv(url), fnv(url:reverse())) == K.KEY_HASH
end
hook.url = extractWebhook(hook.url) or hook.url   -- file lama bisa berisi karakter tak terlihat
local unlocked = isKey(hook.url)
if hook.url ~= "" then hook.status = unlocked and "Ready" or "The saved link is not the right key" end

local function summary(note)
  return ("**BC Hub** (%s) %s\nShuffle: %d | PP terpakai: %d | PP: %d | Gagal: %d\nAnti-AFK dicegah %dx"
    .. "\nLog perang: %d event, %d air defense dilacak")
    :format(lp.Name, note or "", shuf.count, shuf.spent, shuf.pp, shuf.fails, afk.count,
      combat.events, combat.watched)
end

-- Yang sudah terkirim dicatat per file (berapa byte) di K.SENT_FILE, jadi yang dikirim hanya file baru atau bagian
-- baru dari file yang masih bertambah. Catatan baru disimpan SETELAH Discord menerima pesannya.
K.SENT_FILE = "bc_hub_sent.json"
local SEND_DIRS = { HUB_DIR, COMBAT_DIR }
K.MSG_MAX_BYTES = 8000000   -- batas lampiran webhook Discord ~10 MB per pesan
K.MSG_MAX_FILES = 9         -- batas Discord 10 lampiran per pesan
local sentBytes = {}            -- [file] = byte terkirim; sentBytes._done[file] = true -> file sesi lama, selesai
pcall(function()
  if isfile(K.SENT_FILE) then
    local t = HttpService:JSONDecode(readfile(K.SENT_FILE))
    if type(t) == "table" then sentBytes = t end
  end
end)
if type(sentBytes._done) ~= "table" then sentBytes._done = {} end
local function saveSent() pcall(writefile, K.SENT_FILE, HttpService:JSONEncode(sentBytes)) end
-- file dari sesi lain tidak akan bertambah lagi: setelah terkirim penuh, tidak perlu dibaca ulang
local function isOldSession(key) return not key:find(SESSION, 1, true) end

-- potongan yang belum terkirim: { key, from, to, size, data }, file terlama dulu
local function pendingChunks()
  combatFlush()
  local out, changed = {}, false
  for _, dir in ipairs(SEND_DIRS) do
    local ok, files = pcall(listfiles, dir)
    if ok and type(files) == "table" then
      table.sort(files)
      for _, path in ipairs(files) do
        local key = tostring(path):gsub("\\", "/")
        if key:sub(-4) == ".txt" and not sentBytes._done[key] then
          local okR, data = pcall(readfile, path)
          if okR and type(data) == "string" then
            local from = math.min(tonumber(sentBytes[key]) or 0, #data)
            if from >= #data and isOldSession(key) then
              sentBytes._done[key], changed = true, true
            end
            while from < #data do
              local to = math.min(#data, from + K.MSG_MAX_BYTES)
              out[#out + 1] = { key = key, from = from, to = to, size = #data, data = data:sub(from + 1, to) }
              from = to
            end
          end
        end
      end
    end
  end
  if changed then saveSent() end
  return out
end

local function attachName(c)
  local base = c.key:match("[^/]+$") or "log.txt"
  if c.key:find(COMBAT_DIR .. "/", 1, true) then base = "perang_" .. base end
  if c.from > 0 then base = base:gsub("%.txt$", "_lanjutan.txt") end
  return (base:gsub("[^%w_%.%-]", "_"))
end

local function post(content, files, url)
  local boundary = "----BCHub" .. RUN_ID .. math.random(100000, 999999)
  -- jaring pengaman: semua teks yang keluar disensor lagi (juga file lama yang ditulis sebelum ada sensor)
  local parts = { "--" .. boundary, 'Content-Disposition: form-data; name="payload_json"',
    "Content-Type: application/json", "", HttpService:JSONEncode({ content = redact(content):sub(1, 1900) }) }
  for i, f in ipairs(files) do
    for _, p in ipairs({ "--" .. boundary,
      ('Content-Disposition: form-data; name="files[%d]"; filename="%s"'):format(i - 1, f.name),
      "Content-Type: text/plain", "", redact(f.data) }) do parts[#parts + 1] = p end
  end
  parts[#parts + 1] = "--" .. boundary .. "--"
  parts[#parts + 1] = ""
  local res = httpRequest({ Url = url or hook.url, Method = "POST", Body = table.concat(parts, "\r\n"),
    Headers = { ["Content-Type"] = "multipart/form-data; boundary=" .. boundary } })
  local code = tonumber(res and (res.StatusCode or res.Status))
  if not code or code >= 300 then
    error(("Discord menolak (%s): %s"):format(tostring(code), tostring(res and res.Body or "")):sub(1, 200))
  end
end

-- return: jumlah potongan file yang terkirim
local function postLog(note)
  if not httpRequest then error("executor tidak punya fungsi request") end
  if not validWebhook(hook.url) then error("URL webhook belum diisi / tidak valid") end
  local chunks = pendingChunks()
  if #chunks == 0 then
    post(summary(note) .. "\n(tidak ada log baru)", {})
    return 0
  end
  local batch, bytes, sentN, msgN = {}, 0, 0, 0
  local function flushBatch()
    if #batch == 0 then return end
    msgN = msgN + 1
    local files, names = {}, {}
    for _, c in ipairs(batch) do
      files[#files + 1] = { name = attachName(c), data = c.data }
      names[#names + 1] = files[#files].name
    end
    post((msgN == 1 and summary(note) or ("**BC Hub** (%s) (lanjutan)"):format(lp.Name)) .. "\nFile: " .. table.concat(names, ", "), files)
    for _, c in ipairs(batch) do
      sentBytes[c.key] = c.to
      if c.to >= c.size and isOldSession(c.key) then sentBytes._done[c.key] = true end
    end
    saveSent()
    sentN = sentN + #batch
    batch, bytes = {}, 0
    task.wait(1.5)   -- jeda antar pesan (rate limit webhook)
  end
  for _, c in ipairs(chunks) do
    if #batch >= K.MSG_MAX_FILES or (#batch > 0 and bytes + #c.data > K.MSG_MAX_BYTES) then flushBatch() end
    batch[#batch + 1] = c
    bytes = bytes + #c.data
  end
  flushBatch()
  return sentN
end

-- Webhook kabar auto shuffle (Augustus ketemu / total PP terpakai). Diisi pemain di tab SHUFFLE, disimpan lokal
-- di workspace (tidak ada URL di script / repo). Kosong = tidak ada kabar.
K.SHUF_HOOK_FILE = "bc_hub_shufhook.txt"
K.OWNER_REPORT_EVERY = 1800   -- detik; ringkasan total PP terpakai selama auto shuffle menyala
shuf.hook = ""
pcall(function()
  if isfile(K.SHUF_HOOK_FILE) then shuf.hook = extractWebhook(readfile(K.SHUF_HOOK_FILE)) or "" end
end)
ownerNotify = function(text)
  if not httpRequest or not validWebhook(shuf.hook) then return end
  task.spawn(function()
    local ok, err = pcall(post, text, {}, shuf.hook)
    if not ok then log("SHUF", "kabar ke webhook shuffle gagal: " .. redact(err)) end
  end)
end
function shuf.report(reason)
  if shuf.count == 0 then return end
  ownerNotify(("**Auto shuffle (%s)** %s: Augustus belum ketemu. Total %d shuffle, PP terpakai %d, PP sekarang %d")
    :format(lp.Name, reason, shuf.count, shuf.spent, shuf.pp))
end

sendLog = function(note)
  if hook.busy then return end
  hook.busy, hook.status = true, "Sending..."
  task.spawn(function()
    local ok, res = pcall(postLog, note)
    local err = res
    hook.status = ok and (res > 0 and ("Sent %d new files at %s"):format(res, os.date("%H:%M:%S"))
      or ("Tidak ada log baru, " .. os.date("%H:%M:%S"))) or ("Gagal: " .. redact(err))
    if not ok then log("HUB", "webhook " .. hook.status) end
    hook.lastSent, hook.busy = os.clock(), false
  end)
end

-- =====================================================================================================
local function unitEsp()
-- Build and Conquer: unit ESP. Squads (troops), ground vehicles, helicopters/jets and ships, with owner,
-- type and distance. Recon Squads and Ranger Teams (stealth units the game hides from enemies: no name tag,
-- faded model) are shown in magenta with a bigger tag.
-- READ ONLY: only draws local tags, sends nothing to the server. Units the server does not send to your
-- client at all (far away, fog of war) cannot be shown.
-- Run once = on, run again = off.
-- Options (set before running):
--   getgenv().BCUnitLang = "id"        Indonesian text
--   getgenv().BCUnitShowMine = true    also tag your own units (default: only others)
if game.GameId ~= 10757247806 and game.PlaceId ~= 128932993700586 then return end

local G = getgenv()
local TEXTS = {
  en = { off = "bc_unitesp: off", on = "bc_unitesp: on. Magenta = Recon/Ranger, red = enemy, blue = ally, green = yours. Run again to turn off.",
    summary = "bc_unitesp: %d units tagged (%d recon/ranger)", you = "you", npc = "NPC" },
  id = { off = "bc_unitesp: mati", on = "bc_unitesp: nyala. Magenta = Recon/Ranger, merah = musuh, biru = sekutu, hijau = milikmu. Jalankan lagi untuk mematikan.",
    summary = "bc_unitesp: %d unit ditandai (%d recon/ranger)", you = "kamu", npc = "NPC" },
}
local T = TEXTS[G.BCUnitLang] or TEXTS.en

local FOLDER_NAME = "BCUnitEspTags"
local function clearTags()
  local old = workspace:FindFirstChild(FOLDER_NAME)
  if old then old:Destroy() end
end
if G.BCUnitRun then
  G.BCUnitRun = nil
  clearTags()
  print(T.off)
  return
end
clearTags()
local RUN_ID = {}
G.BCUnitRun = RUN_ID

local RS = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local lp = Players.LocalPlayer
local SquadCatalog = require(RS:WaitForChild("SquadCatalog"))

local SCAN_SECONDS = 1
local PRINT_EVERY_SECONDS = 15
local MAX_DISTANCE = 3000
local SHOW_MINE = G.BCUnitShowMine == true
local FOLDERS = { "Squads", "MilitaryTrucks", "Helicopters", "Ships" }
local COLORS = {
  stealth = Color3.fromRGB(255, 70, 230),
  enemy = Color3.fromRGB(255, 70, 60),
  ally = Color3.fromRGB(80, 160, 255),
  mine = Color3.fromRGB(90, 230, 120),
}

local function idSet(attr)
  local set = {}
  for id in tostring(lp:GetAttribute(attr) or ""):gmatch("%d+") do set[tonumber(id)] = true end
  return set
end

local function anchorPart(model)
  if model.PrimaryPart then return model.PrimaryPart end
  return model:FindFirstChildWhichIsA("BasePart", true)
end

local function describe(model)
  local squadId = model:GetAttribute("SquadId")
  if squadId then
    local item = SquadCatalog.Get and SquadCatalog.Get(squadId)
    local stealth = model:GetAttribute("Stealth") ~= nil or (item and item.stealth ~= nil)
    return (item and item.displayName) or tostring(squadId), stealth
  end
  local kind = model:GetAttribute("VehicleKind") or model:GetAttribute("HeliKind") or model:GetAttribute("ShipKind") or model:GetAttribute("Kind")
  return tostring(kind or model.Name), model:GetAttribute("Stealth") ~= nil
end

local function ownerText(model)
  local owner = model:GetAttribute("OwnerUserId")
  if owner == lp.UserId then return T.you end
  local player = owner and Players:GetPlayerByUserId(owner)
  if player then return player.Name end
  return model:GetAttribute("OwnerName") or (model:GetAttribute("Faction") and T.npc) or "?"
end

local function relation(model, allies)
  local owner = model:GetAttribute("OwnerUserId")
  if owner == lp.UserId then return "mine" end
  if model:GetAttribute("Faction") == "Defender" or (owner and allies[owner]) then return "ally" end
  return "enemy"
end

local tags = {} -- model -> { gui = BillboardGui, label = TextLabel }
local folder = Instance.new("Folder")
folder.Name = FOLDER_NAME
folder.Parent = workspace

local function makeTag(part, stealth)
  local gui = Instance.new("BillboardGui")
  gui.Adornee = part
  gui.AlwaysOnTop = true
  gui.Size = stealth and UDim2.fromOffset(170, 34) or UDim2.fromOffset(140, 26)
  gui.StudsOffset = Vector3.new(0, 4, 0)
  gui.MaxDistance = MAX_DISTANCE
  local label = Instance.new("TextLabel")
  label.Size = UDim2.fromScale(1, 1)
  label.BackgroundColor3 = Color3.new(0, 0, 0)
  label.BackgroundTransparency = stealth and 0.2 or 0.45
  label.Font = Enum.Font.GothamBold
  label.TextScaled = true
  label.Parent = gui
  gui.Parent = folder
  return { gui = gui, label = label }
end

local function scan()
  local allies = idSet("AlliedUserIds")
  local root = lp.Character and lp.Character:FindFirstChild("HumanoidRootPart")
  local camera = workspace.CurrentCamera
  local eye = (root and root.Position) or (camera and camera.CFrame.Position) or Vector3.zero
  local seen, count, stealthCount = {}, 0, 0
  for _, name in ipairs(FOLDERS) do
    local container = workspace:FindFirstChild(name)
    for _, model in ipairs(container and container:GetChildren() or {}) do
      if model:IsA("Model") and model:GetAttribute("Destroyed") ~= true then
        local rel = relation(model, allies)
        local part = (SHOW_MINE or rel ~= "mine") and anchorPart(model)
        if part then
          local kind, stealth = describe(model)
          local tag = tags[model]
          if not tag or tag.gui.Adornee ~= part then
            if tag then tag.gui:Destroy() end
            tag = makeTag(part, stealth)
            tags[model] = tag
          end
          seen[model] = true
          count = count + 1
          if stealth then stealthCount = stealthCount + 1 end
          local distance = (part.Position - eye).Magnitude
          tag.label.TextColor3 = stealth and COLORS.stealth or COLORS[rel]
          tag.label.Text = ("%s%s | %s | %dm"):format(stealth and "!! " or "", kind, ownerText(model), math.floor(distance))
        end
      end
    end
  end
  for model, tag in pairs(tags) do
    if not seen[model] then
      tag.gui:Destroy()
      tags[model] = nil
    end
  end
  return T.summary:format(count, stealthCount)
end

task.spawn(function()
  local lastLine, lastPrint = nil, -math.huge
  while G.BCUnitRun == RUN_ID do
    local ok, line = pcall(scan)
    if not ok then
      warn("bc_unitesp: " .. tostring(line))
    elseif line ~= lastLine and os.clock() - lastPrint >= PRINT_EVERY_SECONDS then
      print(line)
      lastLine, lastPrint = line, os.clock()
    end
    task.wait(SCAN_SECONDS)
  end
  if folder.Parent then folder:Destroy() end
end)
print(T.on)

end
-- ===== BC UI KIT (same block in every BC script; source tools/bc/ui/v3/kit.lua) =====
-- Declarative panel: controls are described once with get / click functions, the panel thread redraws them. Potassium: a
-- thread that called game modules, and every event thread, may not touch GUI, so clicks only change values.
-- Text size is shared by all panels: G.BC_UI_SIZE (set in BC Main).
local UI = (function()
  local U = {}
  local rgb, V2 = Color3.fromRGB, Vector2.new
  local UISvc = game:GetService("UserInputService")
  -- one look for every panel: neutral black, hairlines instead of cards, white for the main action and for what is on
  U.colors = { bg = rgb(17, 17, 17), panel = rgb(28, 28, 28), raised = rgb(46, 46, 46), line = rgb(42, 42, 42), edge = rgb(84, 84, 84),
    text = rgb(245, 245, 245), soft = rgb(192, 192, 192), meta = rgb(150, 150, 150), mine = rgb(63, 192, 122), enemy = rgb(229, 96, 88), free = rgb(124, 124, 124),
    bad = rgb(255, 138, 128), danger = rgb(255, 160, 152), dangerBg = rgb(62, 28, 27) }
  local function font(name, other)
    local ok, f = pcall(function() return Enum.Font[name] end)
    return ok and f or other
  end
  local REG, BOLD, CODE = font("BuilderSansMedium", Enum.Font.GothamMedium), font("BuilderSansBold", Enum.Font.GothamBold), Enum.Font.Code
  if type(G.BC_UI_SIZE) ~= "number" then
    local ok, t = pcall(readfile, "bc_ui_size.txt")
    G.BC_UI_SIZE = math.clamp(ok and tonumber(t) or 1, 0.7, 1.6)
  end
  -- ----- properties: written only when they change; colours are names from the palette -----
  local painted, cache = {}, {}
  local function put(o, prop, v)
    local c = cache[o]
    if not c then c = {} cache[o] = c end
    if c[prop] ~= v then c[prop] = v o[prop] = v end
  end
  local function paint(o, prop, name)
    local p = painted[o]
    if not p then p = {} painted[o] = p end
    if p[prop] ~= name then p[prop] = name o[prop] = U.colors[name] end
  end
  U.put, U.paint = put, paint
  local function place(o, x, y, w, h)
    local c = cache[o]
    if not c then c = {} cache[o] = c end
    if c.x ~= x or c.y ~= y then c.x, c.y = x, y o.Position = UDim2.fromOffset(x, y) end
    if c.w ~= w or c.h ~= h then c.w, c.h = w, h o.Size = UDim2.fromOffset(w, h) end
  end
  U.place = place
  local function box(parent, color, radius)
    local f = Instance.new("Frame")
    f.BorderSizePixel = 0
    if color then paint(f, "BackgroundColor3", color) else f.BackgroundTransparency = 1 end
    f.Parent = parent
    if radius then local c = Instance.new("UICorner") c.CornerRadius = UDim.new(0, radius) c.Parent = f end
    return f
  end
  local function label(parent, size, color, bold, align)
    local l = Instance.new("TextLabel")
    l.BackgroundTransparency, l.Text = 1, ""
    l.Font, l.TextSize = bold and BOLD or REG, size
    l.TextXAlignment = Enum.TextXAlignment[align or "Left"]
    paint(l, "TextColor3", color)
    l.Parent = parent
    return l
  end
  local function press(parent, color, radius, onClick, conns)
    local b = Instance.new("TextButton")
    b.BorderSizePixel, b.Text, b.AutoButtonColor = 0, "", false
    if color then paint(b, "BackgroundColor3", color) else b.BackgroundTransparency = 1 end
    b.Parent = parent
    if radius then local c = Instance.new("UICorner") c.CornerRadius = UDim.new(0, radius) c.Parent = b end
    local last = -1
    table.insert(conns, b.MouseButton1Click:Connect(function()
      if os.clock() - last < 0.2 then return end
      last = os.clock()
      onClick()
    end))
    return b
  end
  U.box, U.label, U.press = box, label, press
  -- ----- text height -----
  local TextSvc = game:GetService("TextService")
  local heights, heightsN = {}, 0
  local function textHeight(text, size, width, font)
    if text == "" then return 0 end
    local key = size .. "|" .. math.floor(width) .. "|" .. text
    local h = heights[key]
    if not h then
      local ok, v = pcall(function() return TextSvc:GetTextSize(text, size, font or REG, V2(math.max(width, 20), 5000)).Y end)
      if not ok or type(v) ~= "number" then
        local n = 0
        for line in (text .. "\n"):gmatch("(.-)\n") do n += math.max(math.ceil(#line * size * 0.56 / width), 1) end
        v = n * size * 1.2
      end
      h = math.ceil(v) + 2
      heightsN += 1
      if heightsN > 600 then heights, heightsN = {}, 0 end   -- live texts change all the time: do not keep them forever
      heights[key] = h
    end
    return h
  end
  local function read(v) if type(v) == "function" then return v() end return v end

  -- ----- a Box is a column of controls. Every control: { root, height(width) -> h, draw(width) } -----
  local Box = {}
  Box.__index = Box
  local PADX = 2   -- rows sit straight on the panel, split by hairlines (no cards)
  local function newBox(root, win, pad, gap, lines) return setmetatable({ root = root, win = win, items = {}, pad = pad, gap = gap, lines = lines }, Box) end
  function Box:add(item)
    self.items[#self.items + 1] = item
    if self.lines then
      item.rule = box(item.root, "line")
      item.rule.ZIndex = 2
    end
    return item
  end
  function Box:layout(width)
    local y, shown = self.pad, 0
    for _, it in ipairs(self.items) do
      local on = it.when == nil or it.when() == true
      put(it.root, "Visible", on)
      if on then
        shown += 1
        if shown > 1 then y += (it.above or self.gap) end
        local h = it.height(width)
        place(it.root, 0, y, width, h)
        if it.rule then place(it.rule, 0, h - 1, width, 1) end
        if it.draw then it.draw(width, h) end
        y += h
      end
    end
    return shown > 0 and y + self.pad or 0
  end
  -- a titled group of rows
  function Box:section(title, o)
    o = o or {}
    local root = box(self.root)
    local head, note = label(root, 15, "text", true), label(root, 13, "soft")
    note.TextWrapped, note.TextYAlignment = true, Enum.TextYAlignment.Top
    local body = box(root)
    local inner = newBox(body, self.win, 0, 0, true)
    self:add({ root = root, when = o.when, above = 14, height = function(w)
      local top = title and 21 or 0
      local text = read(o.help) or ""
      local nh = textHeight(text, 13, w - PADX * 2)
      put(head, "Text", read(title) or "")
      place(head, PADX, 0, w - PADX * 2, 20)
      put(note, "Text", text)
      place(note, PADX, top, w - PADX * 2, nh)
      if nh > 0 then top += nh + 2 end
      local h = inner:layout(w)
      place(body, 0, top, w, h)
      return top + h
    end })
    return inner
  end
  -- label + help on the left; the right side keeps rightW free
  local function rowText(root, o, rightW)
    local name, help = label(root, 15, "text", true), label(root, 13, "soft")
    name.TextTruncate = Enum.TextTruncate.AtEnd
    help.TextWrapped, help.TextYAlignment = true, Enum.TextYAlignment.Top
    local function height(w)
      local t = read(o.help) or ""
      local x = o.dot and 16 or PADX
      local tw = w - x - rightW
      local hh = textHeight(t, 13, tw)
      put(name, "Text", read(o.label) or "")
      put(help, "Text", t)
      local h = hh > 0 and math.max(24 + hh + 5, 44) or 38
      place(name, x, hh > 0 and 5 or 0, tw, hh > 0 and 18 or h - 1)
      place(help, x, 23, tw, hh)
      return h
    end
    return height, name
  end
  function Box:toggle(o)
    local root = press(self.root, nil, nil, o.click, self.win.conns)
    local track = box(root, "edge", 10)
    local knob = box(track, "bg", 7)
    local dot = o.dot and box(root, nil, 4) or nil
    if dot then dot.BackgroundTransparency = 0 dot.BackgroundColor3 = o.dot end
    local height, name = rowText(root, o, 52)
    return self:add({ root = root, when = o.when, height = height, draw = function(w, h)
      local on = o.get() == true
      place(track, w - 38, math.floor((h - 20) / 2), 36, 20)
      paint(track, "BackgroundColor3", on and "text" or "raised")
      place(knob, on and 19 or 3, 3, 14, 14)
      paint(knob, "BackgroundColor3", on and "bg" or "soft")
      paint(name, "TextColor3", on and "text" or "soft")
      if dot then place(dot, PADX, 11, 7, 7) end
    end })
  end
  function Box:value(o)   -- read-only line
    local root = box(self.root)
    local height = rowText(root, o, 150)
    local v = label(root, 15, "text", true, "Right")
    v.TextTruncate = Enum.TextTruncate.AtEnd
    return self:add({ root = root, when = o.when, height = height, draw = function(w, h)
      put(v, "Text", tostring(o.get()))
      place(v, w - 150, 0, 148, h - 1)
    end })
  end
  -- hero = the one main action (white); everything else stays quiet
  local KINDS = { hero = { "text", "bg" }, primary = { "raised", "text" }, plain = { "panel", "text" }, danger = { "dangerBg", "danger" }, off = { "panel", "meta" }, heroOff = { "raised", "soft" } }
  local function dressButton(b, kind)
    local k = KINDS[kind] or KINDS.plain
    paint(b, "BackgroundColor3", k[1])
    paint(b, "TextColor3", k[2])
  end
  function Box:action(o)   -- label + help, small button on the right
    local bw = o.width and 84 or 78
    local root = box(self.root)
    local height = rowText(root, o, bw + 12)
    local b = press(root, "panel", 6, o.click, self.win.conns)
    b.Font, b.TextSize = BOLD, 14
    return self:add({ root = root, when = o.when, height = height, draw = function(w, h)
      put(b, "Text", read(o.text))
      dressButton(b, read(o.kind) or "plain")
      place(b, w - bw - PADX, math.floor((h - 28) / 2), bw, 28)
    end })
  end
  function Box:buttons(list, o)   -- a row of equal buttons
    o = o or {}
    local root, bs = box(self.root), {}
    for i, d in ipairs(list) do
      bs[i] = press(root, "panel", 6, d.click, self.win.conns)
      bs[i].Font, bs[i].TextSize = BOLD, o.big and 17 or 14
      bs[i].TextTruncate = Enum.TextTruncate.AtEnd
    end
    local side, bh = self.lines and 8 or 0, o.big and 42 or 30
    return self:add({ root = root, when = o.when, height = function() return bh + side * 2 end, draw = function(w)
      local shown = {}
      for i, d in ipairs(list) do
        local on = d.when == nil or d.when() == true
        put(bs[i], "Visible", on)
        if on then shown[#shown + 1] = i end
      end
      local each = (w - (#shown - 1) * 8) / math.max(#shown, 1)
      for n, i in ipairs(shown) do
        put(bs[i], "Text", read(list[i].text))
        local kind = read(list[i].kind) or "plain"
        dressButton(bs[i], o.big and (kind == "primary" and "hero" or kind == "off" and "heroOff" or kind == "plain" and "primary") or kind)
        place(bs[i], (n - 1) * (each + 8), side, each, bh)
      end
    end })
  end
  function Box:choice(o)   -- one of several: options = { { key, text }, ... }
    local root = box(self.root)
    local name, help = label(root, 15, "text", true), label(root, 13, "soft")
    help.TextWrapped, help.TextYAlignment = true, Enum.TextYAlignment.Top
    local bs = {}
    for i, op in ipairs(o.options) do
      bs[i] = press(root, "bg", 6, function() o.pick(op[1]) end, self.win.conns)
      bs[i].Font, bs[i].TextSize = REG, 14
      bs[i].TextTruncate = Enum.TextTruncate.AtEnd
    end
    local cols = o.cols or #o.options
    local rowsN = math.ceil(#o.options / cols)
    local top = 0
    return self:add({ root = root, when = o.when, height = function(w)
      local t = read(o.help) or ""
      local hh = textHeight(t, 13, w - PADX * 2)
      put(name, "Text", read(o.label) or "")
      put(help, "Text", t)
      top = self.lines and 6 or 0
      if o.label then place(name, PADX, top, w - PADX * 2, 18) top += 20 end
      if hh > 0 then place(help, PADX, top, w - PADX * 2, hh) top += hh + 3 end
      return top + rowsN * 28 + (self.lines and 8 or 0)
    end, draw = function(w)
      local each, now = w / cols, o.get()
      for i, op in ipairs(o.options) do
        local on = op[1] == now
        put(bs[i], "Text", read(op[2]))
        put(bs[i], "Font", on and BOLD or REG)
        paint(bs[i], "BackgroundColor3", on and "raised" or "bg")
        paint(bs[i], "TextColor3", on and "text" or "soft")
        place(bs[i], math.floor(((i - 1) % cols) * each), top + math.floor((i - 1) / cols) * 28, math.floor(each) - 2, 26)
      end
    end })
  end
  -- text the player types. set(text) may return the text to show instead. Read here (panel thread) once typing stops
  local function editor(parent, o)
    local t = Instance.new("TextBox")
    t.BorderSizePixel, t.ClearTextOnFocus, t.Text = 0, false, tostring(o.get and o.get() or "")
    t.Font, t.TextSize = o.lines and CODE or BOLD, 14
    t.PlaceholderText = o.placeholder or ""
    t.TextTruncate = o.lines and Enum.TextTruncate.None or Enum.TextTruncate.AtEnd
    paint(t, "BackgroundColor3", "panel")
    paint(t, "TextColor3", "text")
    paint(t, "PlaceholderColor3", "meta")
    t.Parent = parent
    local c = Instance.new("UICorner") c.CornerRadius = UDim.new(0, 6) c.Parent = t
    local p = Instance.new("UIPadding")
    p.PaddingLeft, p.PaddingRight = UDim.new(0, 8), UDim.new(0, 8)
    if o.lines then p.PaddingTop, p.PaddingBottom = UDim.new(0, 8), UDim.new(0, 8) end
    p.Parent = t
    local last = t.Text
    return t, function()
      if t:IsFocused() then return end
      if t.Text ~= last then
        local shown = o.set(t.Text)
        if shown ~= nil then t.Text = tostring(shown) end
        last = t.Text
      elseif o.get then
        local v = tostring(o.get())
        if v ~= last and o.follow then t.Text, last = v, v end
      end
    end
  end
  function Box:field(o)
    local root = box(self.root)
    if o.lines then
      local name, help = label(root, 15, "text", true), label(root, 13, "soft")
      help.TextWrapped, help.TextYAlignment = true, Enum.TextYAlignment.Top
      local t, sync = editor(root, o)
      t.MultiLine, t.TextXAlignment, t.TextYAlignment = true, Enum.TextXAlignment.Left, Enum.TextYAlignment.Top
      local top, fh = 0, o.lines * 17 + 16
      return self:add({ root = root, when = o.when, height = function(w)
        local text = read(o.help) or ""
        local hh = textHeight(text, 13, w - PADX * 2)
        put(name, "Text", o.label)
        put(help, "Text", text)
        place(name, PADX, 6, w - PADX * 2, 18)
        place(help, PADX, 25, w - PADX * 2, hh)
        top = 25 + (hh > 0 and hh + 5 or 2)
        return top + fh + 10
      end, draw = function(w) place(t, 0, top, w, fh) sync() end })
    end
    local fw = math.min(o.width or 90, 190)
    local height = rowText(root, o, fw + 12)
    local t, sync = editor(root, o)
    return self:add({ root = root, when = o.when, height = height, draw = function(w, h)
      place(t, w - fw - PADX, math.floor((h - 28) / 2), fw, 28)
      sync()
    end })
  end
  function Box:note(o)   -- running text
    local root = box(self.root)
    local size = o.code and 13 or o.size or 13
    local t = label(root, size, type(o.color) == "string" and o.color or "soft")
    t.TextWrapped, t.TextYAlignment = true, Enum.TextYAlignment.Top
    if o.code then t.Font = CODE end
    return self:add({ root = root, when = function() return (o.when == nil or o.when() == true) and (read(o.text) or "") ~= "" end, height = function(w)
      local text = read(o.text) or ""
      local h = textHeight(text, size, w - PADX * 2, o.code and CODE or REG)
      if o.max then h = math.min(h, o.max) end
      put(t, "Text", text)
      local v = self.lines and 8 or 0
      place(t, PADX, v, w - PADX * 2, h)
      return h + v * 2
    end })
  end
  -- list rows from items(): { title, sub, side, dot = palette name / Color3, check = true / false / nil, dim, click, button, buttonKind, onButton, button2, onButton2 }
  -- the check sits on the right; on rows with buttons it moves to the left
  function Box:list(o)
    local root, pool = box(self.root), {}
    local shownItems = {}
    local function make(i)
      local r = {}
      r.b = press(root, nil, nil, function() if r.it and r.it.click then r.it.click() end end, self.win.conns)
      r.rule = box(r.b, "line")
      r.edge = box(r.b, "edge", 5)
      r.hole = box(r.edge, "bg", 4)
      r.dot = box(r.b, "free", 4)
      r.t, r.s = label(r.b, 15, "text", true), label(r.b, 13, "soft")
      r.t.TextTruncate, r.s.TextTruncate = Enum.TextTruncate.AtEnd, Enum.TextTruncate.AtEnd
      r.g = label(r.b, 14, "soft", false, "Right")
      r.g.TextTruncate = Enum.TextTruncate.AtEnd
      r.b1 = press(r.b, "panel", 6, function() if r.it and r.it.onButton then r.it.onButton() end end, self.win.conns)
      r.b2 = press(r.b, "panel", 6, function() if r.it and r.it.onButton2 then r.it.onButton2() end end, self.win.conns)
      for _, x in ipairs({ r.b1, r.b2 }) do x.Font, x.TextSize = BOLD, 14 end
      pool[i] = r
      return r
    end
    local function rowH(it) return it.sub and it.sub ~= "" and 44 or 38 end
    return self:add({ root = root, when = o.when, height = function()
      shownItems = o.items()
      if #shownItems == 0 then shownItems = { { title = o.empty or "Nothing here yet", sub = o.emptyHelp, dim = true } } end
      local h = 0
      for _, it in ipairs(shownItems) do h += rowH(it) end
      return h
    end, draw = function(w)
      local y = 0
      for i = 1, math.max(#shownItems, #pool) do
        local it, r = shownItems[i], pool[i] or make(i)
        put(r.b, "Visible", it ~= nil)
        r.it = it
        if it then
          local h, x, right = rowH(it), PADX, w - PADX
          place(r.b, 0, y, w, h)
          put(r.rule, "Visible", i < #shownItems)
          place(r.rule, 0, h - 1, w, 1)
          put(r.edge, "Visible", it.check ~= nil)
          if it.check ~= nil then
            local cx = it.button and x or right - 20
            place(r.edge, cx, math.floor(h / 2) - 9, 18, 18)
            paint(r.edge, "BackgroundColor3", it.check and "text" or "edge")
            if it.check then place(r.hole, 5, 5, 8, 8) else place(r.hole, 1, 1, 16, 16) end
            if it.button then x += 28 else right -= 30 end
          end
          local two = it.sub ~= nil and it.sub ~= ""
          put(r.dot, "Visible", it.dot ~= nil)
          if it.dot then
            place(r.dot, x, two and 11 or math.floor(h / 2) - 4, 7, 7)
            if type(it.dot) == "string" then paint(r.dot, "BackgroundColor3", it.dot)
            else painted[r.dot] = nil put(r.dot, "BackgroundColor3", it.dot) end
            x += 14
          end
          for n, x1 in ipairs({ r.b1, r.b2 }) do
            local text = n == 1 and it.button or n == 2 and it.button2 or nil
            put(x1, "Visible", text ~= nil)
            if text then
              put(x1, "Text", text)
              dressButton(x1, (n == 1 and it.buttonKind or it.button2Kind) or "plain")
              place(x1, right - 64, math.floor(h / 2) - 14, 64, 28)
              right -= 70
            end
          end
          local sideText = it.side or ""
          local sideW = sideText ~= "" and math.min(#sideText * 8 + 6, w * 0.5) or 0
          put(r.g, "Text", sideText)
          paint(r.g, "TextColor3", it.sideColor or "soft")
          place(r.g, right - sideW, two and 5 or 0, sideW, two and 18 or h - 1)
          put(r.t, "Text", it.title)
          put(r.s, "Text", it.sub or "")
          paint(r.t, "TextColor3", it.dim and "meta" or "text")
          paint(r.s, "TextColor3", it.dim and "meta" or "soft")
          place(r.t, x, two and 5 or 0, right - x - (sideW > 0 and sideW + 6 or 0), two and 18 or h - 1)
          place(r.s, x, 23, right - x, two and 16 or 0)
          y += h
        end
      end
    end })
  end
  function Box:custom(o)   -- o.build(root, conns) once, o.height(w), o.draw(root, w, h)
    local root = box(self.root)
    if o.build then o.build(root, self.win.conns) end
    return self:add({ root = root, when = o.when, height = o.height, draw = function(w, h) o.draw(root, w, h) end })
  end

  -- ----- light mode: one shared switch (G.BC_LIGHT, saved). The 3D world is not drawn and FPS is capped -----
  if G.BC_LIGHT == nil then
    local ok, t = pcall(readfile, "bc_ui_light.txt")
    G.BC_LIGHT = ok and t == "1"
  end
  function U.setLight(on)
    G.BC_LIGHT = on
    pcall(writefile, "bc_ui_light.txt", on and "1" or "0")
  end
  local function applyLight()
    if (G.BC_LIGHT_ON or false) == G.BC_LIGHT then return end
    G.BC_LIGHT_ON = G.BC_LIGHT
    pcall(function() game:GetService("RunService"):Set3dRenderingEnabled(not G.BC_LIGHT) end)
    if setfpscap then pcall(setfpscap, G.BC_LIGHT and 10 or 60) end
  end

  -- ----- window: header, sections, then the open part (tabs, scrolling page, footer with the one main action) -----
  -- o: name, title, order, x, y (0-1 of the screen), h, conns, current(), keyFile, blocked, sections = { { key, text } }, resume
  -- A section starts when it is opened the first time: group.start[key] = function. It asks for its place with
  -- group.ui(key).window(po); po: sub(), tabs = { { key, text } }, conns, current(), tick(), lock(), closed().
  function U.group(o)
    local g = { conns = o.conns, visible = true, section = o.sections and o.sections[1][1] or "main", parts = {}, start = {}, started = {}, failed = {} }
    local gui = Instance.new("ScreenGui")
    gui.Name, gui.ResetOnSpawn, gui.DisplayOrder = o.name, false, o.order or 60
    gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
    local frame = box(gui, "bg", 8)
    frame.Active, frame.Draggable = true, true
    g.gui, g.frame = gui, frame
    local W, H = 372, math.min(o.h or 640, 640)
    local sizeFile = "bc_ui_box3_" .. o.name .. ".txt"
    pcall(function()
      local a, b = readfile(sizeFile):match("(%d+),(%d+)")
      if a then W, H = tonumber(a), tonumber(b) end
    end)
    local title, sub = label(frame, 21, "text", true), label(frame, 14, "soft")
    sub.TextTruncate = Enum.TextTruncate.AtEnd
    title.Text = o.title
    local hide = press(frame, "panel", 6, function() g.visible = false end, o.conns)
    hide.Font, hide.TextSize, hide.Text = REG, 14, "Hide"
    paint(hide, "TextColor3", "soft")
    -- show / hide key: chosen by the player, saved. Reacts on release of a short single press, so Alt+Tab does not count
    local key = { name = "LeftAlt", listening = false, blockedUntil = 0 }
    pcall(function()
      local saved = readfile(o.keyFile):match("%a%w*")
      if saved and Enum.KeyCode[saved] then key.name = saved end
    end)
    local function isKey(code)
      if key.name == "LeftAlt" or key.name == "RightAlt" then return code.Name == "LeftAlt" or code.Name == "RightAlt" end
      return code.Name == key.name
    end
    local keyBtn = press(frame, "bg", 8, function() key.listening = not key.listening end, o.conns)
    keyBtn.Font, keyBtn.TextSize = REG, 13
    paint(keyBtn, "TextColor3", "meta")
    table.insert(o.conns, UISvc.InputBegan:Connect(function(input)
      if not o.current() then return end
      if input.UserInputType ~= Enum.UserInputType.Keyboard then key.downAt = nil return end
      local code = input.KeyCode
      if key.listening then
        if code == Enum.KeyCode.Unknown then return end
        key.listening, key.downAt = false, nil
        if code == Enum.KeyCode.Escape then return end
        if o.blocked and o.blocked[code.Name] then key.blockedUntil = os.clock() + 2 return end
        key.name = code.Name == "RightAlt" and "LeftAlt" or code.Name
        pcall(writefile, o.keyFile, key.name)
      elseif isKey(code) and not UISvc:GetFocusedTextBox() then key.downAt = os.clock()
      else key.downAt = nil end
    end))
    table.insert(o.conns, UISvc.WindowFocusReleased:Connect(function() key.downAt = nil end))
    -- sections: big choice under the title
    local chips = {}
    for i, s in ipairs(o.sections or {}) do
      local b = press(frame, "bg", 6, function() g.section = s[1] end, o.conns)
      b.TextSize = 15
      chips[i] = { b = b, key = s[1], text = s[2] }
    end
    local empty = label(frame, 14, "soft")   -- shown while a section starts, or when it could not
    empty.TextWrapped, empty.TextYAlignment = true, Enum.TextYAlignment.Top
    local tab = press(gui, "text", 6, function() g.visible = true end, o.conns)
    tab.Font, tab.TextSize, tab.Text = BOLD, 14, o.title
    paint(tab, "TextColor3", "bg")
    tab.Position, tab.Size = UDim2.new(o.x or 0.5, 8, o.y or 0.1, 0), UDim2.fromOffset(#o.title * 9 + 24, 34)
    -- resize grip
    local grip, drag = press(frame, nil, nil, function() end, o.conns), nil
    grip.Name, grip.ZIndex = "Grip", 50
    local g1, g2 = box(grip, "edge"), box(grip, "edge")
    local function pointer(i, moving)
      local t = i.UserInputType
      return t == Enum.UserInputType.Touch or t == (moving and Enum.UserInputType.MouseMovement or Enum.UserInputType.MouseButton1)
    end
    table.insert(o.conns, grip.InputBegan:Connect(function(i)
      if pointer(i) then drag = { x = i.Position.X, y = i.Position.Y, dx = 0, dy = 0, w = W, h = H } end
    end))
    table.insert(o.conns, UISvc.InputChanged:Connect(function(i)
      if drag and pointer(i, true) then drag.dx, drag.dy = i.Position.X - drag.x, i.Position.Y - drag.y end
    end))
    table.insert(o.conns, UISvc.InputEnded:Connect(function(i)
      if drag and pointer(i) then drag.done = true end
      if i.UserInputType == Enum.UserInputType.Keyboard and key.downAt and isKey(i.KeyCode) and o.current() then
        if os.clock() - key.downAt <= 0.6 then g.visible = not g.visible end
        key.downAt = nil
      end
    end))
    local scaler = Instance.new("UIScale")
    scaler.Parent = frame
    local placed, zoom

    -- one part = one tool inside this window. part.visible: is it the thing on screen now?
    function g.part(key2, po)
      local root = box(frame)
      local win = setmetatable({ conns = po.conns, tab = po.tabs and po.tabs[1][1] or "main", pages = {}, gui = root, root = root, o = po }, {
        __index = function(_, k) if k == "visible" then return g.visible and g.section == key2 end end,
        __newindex = function(t, k, v) if k == "visible" then g.visible = v if v then g.section = key2 end else rawset(t, k, v) end end })
      local tabs = {}
      for i, t in ipairs(po.tabs or {}) do
        local b = press(root, "bg", nil, function() win.tab = t[1] end, po.conns)
        b.TextSize = 15
        tabs[i] = { b = b, bar = box(b, "text"), key = t[1], text = t[2] }
      end
      local tabLine = box(root, "line")
      function win.page(name)
        name = name or "main"
        if win.pages[name] then return win.pages[name].body end
        local s = Instance.new("ScrollingFrame")
        s.BackgroundTransparency, s.BorderSizePixel, s.ScrollBarThickness = 1, 0, 6
        paint(s, "ScrollBarImageColor3", "edge")
        s.Parent = root
        local body = newBox(box(s), win, 0, 10, false)
        win.pages[name] = { scroll = s, body = body }
        return body
      end
      local footLine, foot = box(root, "line"), box(root)
      win.footer = newBox(foot, win, 0, 8, false)
      function win.draw(w, h)
        local locked = po.lock ~= nil and po.lock() == true
        local y, n = 0, #tabs
        for i, t in ipairs(tabs) do
          put(t.b, "Visible", not locked)
          local on = t.key == win.tab
          local tw = (w - 28) / n
          place(t.b, 14 + (i - 1) * tw, y, tw, 27)
          put(t.b, "Text", read(t.text))
          put(t.b, "Font", on and BOLD or REG)
          paint(t.b, "TextColor3", on and "text" or "meta")
          put(t.bar, "Visible", on)
          place(t.bar, 0, 26, tw, 2)
        end
        put(tabLine, "Visible", n > 0 and not locked)
        if n > 0 and not locked then place(tabLine, 14, y + 27, w - 28, 1) y += 28 end
        local fh = locked and 0 or win.footer:layout(w - 28)
        put(foot, "Visible", fh > 0)
        put(footLine, "Visible", fh > 0)
        local bottom = h
        if fh > 0 then
          place(foot, 14, h - fh - 14, w - 28, fh)
          bottom = h - fh - 26
          place(footLine, 14, bottom, w - 28, 1)
        end
        local active = locked and "lock" or win.tab
        for name, p in pairs(win.pages) do
          put(p.scroll, "Visible", name == active)
          if name == active then
            place(p.scroll, 0, y, w, math.max(bottom - y, 10))
            local ch = p.body:layout(w - 28)
            place(p.body.root, 14, 10, w - 28, ch)
            if cache[p.scroll].canvas ~= ch then cache[p.scroll].canvas = ch p.scroll.CanvasSize = UDim2.fromOffset(0, ch + 20) end
          end
        end
      end
      function win.run() win.ready = true end   -- everything is described: may be drawn now
      g.parts[key2] = win
      return win
    end
    function g.ui(key2) return setmetatable({ window = function(po) return g.part(key2, po) end }, { __index = U }) end

    function g.refresh()
      local room = gui.AbsoluteSize
      local rw, rh = room.X > 100 and room.X or 1280, room.Y > 100 and room.Y or 720
      zoom = math.min(G.BC_UI_SIZE, (rw - 12) / 340)
      if drag then
        W, H = math.floor(drag.w + drag.dx / zoom), math.floor(drag.h + drag.dy / zoom)
        if drag.done then drag = nil pcall(writefile, sizeFile, W .. "," .. H) end
      end
      W, H = math.clamp(W, 340, 900), math.clamp(H, 260, 1200)
      local w, h = math.min(W, math.floor((rw - 12) / zoom)), math.min(H, math.floor((rh - 12) / zoom))
      put(scaler, "Scale", zoom)
      if not placed and room.X > 100 then
        placed = true
        frame.Position = UDim2.fromOffset(math.clamp(rw * (o.x or 0.5), 6, math.max(rw - w * zoom - 6, 6)), math.clamp(rh * (o.y or 0.1), 6, math.max(rh - h * zoom - 6, 6)))
      end
      put(frame, "Visible", g.visible)
      if cache[frame].fw ~= w or cache[frame].fh ~= h then cache[frame].fw, cache[frame].fh = w, h frame.Size = UDim2.fromOffset(w, h) end
      put(tab, "Visible", not g.visible and not UISvc.KeyboardEnabled)
      if not g.visible then return end
      local open = g.parts[g.section]
      open = open and open.ready and open or nil
      place(title, 14, 10, w - 170, 24)
      place(sub, 14, 34, w - 28, 17)
      put(sub, "Text", open and open.o.sub and open.o.sub() or "")
      place(hide, w - 62, 10, 48, 24)
      place(keyBtn, w - 148, 10, 80, 24)
      put(keyBtn, "Text", key.listening and "Press a key" or os.clock() < key.blockedUntil and "Key in use" or "Key: " .. (key.name == "LeftAlt" and "Alt" or key.name))
      local y, n = 56, #chips
      for i, c in ipairs(chips) do
        local on = c.key == g.section
        local each = (w - 28 - (n - 1) * 4) / n
        place(c.b, 14 + (i - 1) * (each + 4), y + 2, each, 30)
        put(c.b, "Text", c.text)
        put(c.b, "Font", on and BOLD or REG)
        paint(c.b, "BackgroundColor3", on and "raised" or "panel")
        paint(c.b, "TextColor3", on and "text" or "soft")
      end
      if n > 0 then y += 40 end
      for k, p in pairs(g.parts) do
        local on = p == open
        put(p.root, "Visible", on)
        if on then
          place(p.root, 0, y, w, h - y)
          p.draw(w, h - y)
        end
      end
      put(empty, "Visible", open == nil)
      put(empty, "Text", g.failed[g.section] and "This part could not start: " .. g.failed[g.section] or "Starting...")
      place(empty, 16, y + 14, w - 32, 200)
      place(grip, w - 22, h - 22, 22, 22)
      place(g1, 4, 14, 12, 2)
      place(g2, 14, 4, 2, 12)
    end
    function g.run()   -- the panel loop
      gui.Parent = GUI_PARENT
      task.spawn(function()
        local lastError
        local function try(fn)
          local ok, err = pcall(fn)
          if ok then return end
          pcall(function() sub.Text = "Panel error: " .. tostring(err) cache[sub] = nil end)
          if lastError ~= err then lastError = err warn("[BC panel] " .. tostring(err)) end
        end
        while o.current() and gui.Parent do
          pcall(applyLight)
          for k, fn in pairs(g.start) do   -- opened for the first time (or all of them after a rejoin)
            if not g.started[k] and (k == g.section and g.visible or o.resume) then
              g.started[k] = true
              task.spawn(function()
                local ok, err = pcall(fn)
                if not ok then g.failed[k] = tostring(err) warn("[BC " .. k .. "] " .. tostring(err)) end
              end)
            end
          end
          try(g.refresh)
          for _, p in pairs(g.parts) do if p.ready and p.o.tick and p.o.current() then try(p.o.tick) end end
          task.wait(drag and 0.03 or 0.12)
        end
        for _, p in pairs(g.parts) do if p.o.closed then pcall(p.o.closed) end end
      end)
    end
    return g
  end
  -- a window with a single tool
  function U.window(o)
    local g = U.group(o)
    local win = g.part("main", o)
    win.gui, win.frame = g.gui, g.frame
    win.run = function() win.ready = true g.run() end
    win.refresh = g.refresh
    return win
  end
  return U
end)()
-- ===== end of BC UI KIT =====
-- PANEL. Only reads values; does not call game functions.
-- =====================================================================================================
local win
win = UI.window({ name = "BCHub", title = "Main Script", order = 50, x = 0.01, y = 0.08, w = 460, h = 640, conns = conns, current = current,
  keyFile = "bc_key_hub.txt", blocked = { Equals = true, Minus = true },
  tabs = { { "map", "Map" }, { "missiles", "Missiles" }, { "shuffle", "Shuffle" }, { "logs", "Logs" }, { "general", "General" } },
  sub = function()
    if not unlocked then return "Locked" end
    local n = 0
    for _, v in pairs(esp.perKind or {}) do n += v end
    return ("%d enemy targets found"):format(n) .. (shuf.on and ", shuffling" or "") 
  end,
  lock = function()
    if G.BC_HUB_OPEN then unlocked = true end
    return not unlocked
  end,
  tick = function()
    if (esp.units or false) ~= (G.BCUnitRun ~= nil) then task.spawn(unitEsp) end   -- running it again switches it off
    if win.tab ~= "map" or os.clock() - (esp.countAt or -1) < 0.5 then return end
    esp.countAt = os.clock()
    local cnt, per = {}, {}
    for _, e in pairs(entries) do
      if not isMine(e) then
        if not isDead(e) then cnt[e.kind] = (cnt[e.kind] or 0) + 1 end
        if e.owner then per[e.owner] = (per[e.owner] or 0) + 1 end
      end
    end
    local ids = {}
    for id in pairs(per) do ids[#ids + 1] = id end
    table.sort(ids, function(a, b) return playerName(a) < playerName(b) end)
    esp.perKind, esp.perPlayer, esp.playerIds = cnt, per, ids
  end })
local gui = win.gui
esp.perKind, esp.perPlayer, esp.playerIds = {}, {}, {}
do
  local function digits(t) return tonumber((t:gsub("%D", ""))) end
  local lockMsg = ""
  local p = win.page("lock")
  local s = p:section("Unlock", { help = "Paste the webhook link (the key) you got from the owner. Your logs are sent to the owner's Discord channel. You only do this once." })
  s:field({ label = "Key", width = 230, placeholder = "https://discord.com/api/...", get = function() return "" end, set = function(t)
    if not t:find("%S") then return end
    local url = extractWebhook(t) or ""
    if not isKey(url) then lockMsg = "That key is not right. Ask the owner for the webhook link." return "" end
    hook.url, hook.status = url, "Saved"
    pcall(writefile, K.WEBHOOK_FILE, url)
    log("HUB", "kunci benar, hub dibuka")
    unlocked, G.BC_HUB_OPEN = true, true   -- War > Map and Settings share the key
    return ""
  end })
  s:note({ color = "bad", text = function() return lockMsg end })

  p = win.page("map")
  s = p:section("Labels in the world")
  s:toggle({ label = "Show labels", help = "Marks enemy buildings and ships on your screen", get = function() return esp.show end, click = function() esp.show = not esp.show end })
  s:toggle({ label = "Show my own", get = function() return esp.mine end, click = function() esp.mine = not esp.mine end })
  s:toggle({ label = "Hide destroyed", get = function() return esp.hideDead end, click = function() esp.hideDead = not esp.hideDead end })
  s:toggle({ label = "Troops and vehicles", help = "Red enemy, blue ally, pink hidden recon units", get = function() return esp.units end, click = function() esp.units = not esp.units end })
  s = p:section("What to mark", { help = "Also decides what the missile tab may target." })
  for _, c in ipairs(CATS) do
    s:toggle({ label = c.label, dot = c.color, help = function() return ("%d found"):format(esp.perKind[c.id] or 0) end, get = function() return c.on end, click = function() c.on = not c.on end })
  end
  s = p:section("Players", { when = function() return #esp.playerIds > 0 end, help = "Untick the players you do not want to see." })
  s:list({ items = function()
    local rows = {}
    for _, id in ipairs(esp.playerIds) do
      local on = playerOn[id] ~= false
      rows[#rows + 1] = { title = playerName(id), side = esp.perPlayer[id] .. " marked", check = on, dim = not on, click = function() playerOn[id] = playerOn[id] == false end }
    end
    return rows
  end })
  s = p:section("Loading")
  s:toggle({ label = "Load far cities", help = ("Refreshes every city each %d seconds"):format(K.STREAM_EVERY), get = function() return esp.stream end, click = function() esp.stream = not esp.stream end })
  s:action({ label = "Scan everything now", help = function() return esp.status .. ". Shortcut: -" end, text = "Scan", click = function() fullRescan() end })

  p = win.page("missiles")
  s = p:section("Mark targets", { help = "Open missile targeting in the game and choose the ammo. Then mark here. Air defence comes first, then hypersonic launchers." })
  s:action({ label = "Enemy base", help = function() local b = selectedBase() return b and b.name or "All bases" end, text = "Next", click = function()
    local list, idx = bases(), 0
    for i, b in ipairs(list) do if b.key == mis.baseKey then idx = i end end
    local nxt = list[idx + 1]
    mis.baseKey = nxt and nxt.key or nil
  end })
  s:field({ label = "Most targets to mark", help = "Empty = as many as fit", width = 90, placeholder = "auto", get = function() return mis.limit > 0 and mis.limit or "" end, set = function(t)
    local n = digits(t)
    mis.limit = (n and n > 0) and math.floor(n) or 0
    return mis.limit > 0 and mis.limit or ""
  end })
  s:toggle({ label = "Fill every slot", help = "Marks the same targets again when slots are left", get = function() return mis.fill end, click = function() mis.fill = not mis.fill end })
  s:buttons({ { text = function() return mis.busy and "Marking..." or "Mark targets  ( = )" end, kind = function() return mis.busy and "off" or "primary" end, click = function() mark() end } })
  s:note({ text = function() return mis.status end })

  p = win.page("shuffle")
  s = p:section("Find Augustus", { help = "Shuffles your City Hall candidates until Augustus shows up. The chance is about 0.05% each time." })
  s:note({ size = 16, color = "text", text = function() return shuf.status end })
  s:note({ color = "bad", text = function() return shuf.err end })
  s:buttons({ { text = function() return shuf.on and "Stop shuffling" or shuf.found and "Found! Keep shuffling" or "Start shuffling" end,
    kind = function() return shuf.on and "danger" or "primary" end, click = function()
      shuf.found = false
      shuf.on = not shuf.on
      shuf.status = shuf.on and "Shuffling" or "Stopped"
      log("SHUF", shuf.on and "ON" or "OFF")
      shuf.lastReport = os.clock()
      if not shuf.on then shuf.report("dimatikan") end
    end } })
  s = p:section("So far")
  s:value({ label = "Shuffles", get = function() return shuf.count end })
  s:value({ label = "Political power spent", get = function() return shuf.spent end })
  s:value({ label = "Political power left", get = function() return shuf.pp end })
  s:value({ label = "Failed", get = function() return shuf.fails end })
  s:value({ label = "City Hall", get = function() return shuf.ready and "Ready" or "Not ready" end })
  s:note({ size = 13, color = "meta", text = function() return "Candidates now: " .. tostring(shuf.pool) end })
  s = p:section("Tell me on Discord", { help = function()
    return validWebhook(shuf.hook) and ("Saved (...%s). You get a message when Augustus is found."):format(shuf.hook:sub(-6)) or "Paste a Discord webhook link to get a message."
  end })
  s:field({ label = "Webhook", width = 230, placeholder = "https://discord.com/api/...", get = function() return "" end, set = function(raw)
    if raw:gsub("%s", "") == "" then return end
    local url = extractWebhook(raw)
    if not url then shuf.hookMsg = "No webhook link in that text. Discord: Edit Channel > Integrations > Webhooks > Copy Webhook URL." return "" end
    shuf.hook = url
    local ok, err = pcall(writefile, K.SHUF_HOOK_FILE, url)
    shuf.hookMsg = ok and "Saved. Send a test to be sure." or ("Could not save: " .. tostring(err))
    log("SHUF", "webhook kabar shuffle " .. (ok and "disimpan" or "gagal disimpan"))
    return ""
  end })
  s:action({ label = "Send a test message", help = function() return shuf.hookMsg end, text = "Send", click = function()
    if not validWebhook(shuf.hook) then shuf.hookMsg = "Paste the webhook link first." return end
    shuf.hookMsg = "Sending..."
    task.spawn(function()
      local ok, err = pcall(post, ("Tes kabar shuffle dari %s: webhook berfungsi."):format(lp.Name), {}, shuf.hook)
      shuf.hookMsg = ok and ("Sent at " .. os.date("%H:%M:%S") .. ". Look at your Discord channel.") or ("It failed: " .. redact(err))
    end)
  end })
  s = p:section("History", { when = function() return #shuf.history > 0 end })
  s:note({ code = true, max = 260, text = function() return table.concat(shuf.history, "\n") end })
  s:action({ label = "Clear statistics", text = "Clear", click = function()
    shuf.count, shuf.spent, shuf.fails, shuf.history = 0, 0, 0, {}
    saveShuffle()
    log("SHUF", "statistik direset")
  end })

  p = win.page("logs")
  s = p:section("Record")
  s:toggle({ label = "Record battles", help = function() return ("%d events, %d air defences watched"):format(combat.events, combat.watched) end, get = function() return combat.on end, click = function() combat.on = not combat.on end })
  s:toggle({ label = "Film battles while I am away", help = function()
    return camrec.on and camrec.status or ("After %d minutes without input the camera moves to the biggest battle"):format(K.CAMREC_IDLE / 60)
  end, get = function() return camrec.on end, click = function() camrec.set(not camrec.on) end })
  s = p:section("Send logs", { help = "Only new parts are sent." })
  s:value({ label = "Webhook", get = function() return validWebhook(hook.url) and "..." .. hook.url:sub(-6) or "Not set" end })
  s:field({ label = "Change webhook", width = 230, placeholder = "https://discord.com/api/...", get = function() return "" end, set = function(t)
    if t:gsub("%s", "") == "" then return end
    local url = extractWebhook(t) or ""
    if not isKey(url) then hook.status = "That is not the right key" return "" end
    hook.url, hook.status = url, "Saved"
    pcall(writefile, K.WEBHOOK_FILE, url)
    return ""
  end })
  s:field({ label = "Send every", help = "Minutes. Empty = never", width = 80, placeholder = "never", get = function() return hook.every > 0 and hook.every / 60 or "" end, set = function(t)
    local n = digits(t)
    hook.every = (n and n > 0) and n * 60 or 0
    pcall(writefile, K.AUTOSEND_FILE, tostring(hook.every / 60))
    return hook.every > 0 and hook.every / 60 or ""
  end })
  s:action({ label = "Send now", help = function() return hook.status end, text = function() return hook.busy and "Sending" or "Send" end,
    kind = function() return hook.busy and "off" or "primary" end, click = function() sendLog("(kirim manual)") end })
  s = p:section("Latest activity")
  s:note({ code = true, max = 300, text = function()
    local lines = {}
    for _, tag in ipairs({ "HUB", "SHUF", "CAP", "MIS" }) do for _, l in ipairs(recent[tag] or {}) do lines[#lines + 1] = tag .. " " .. l end end
    return #lines > 0 and table.concat(lines, "\n") or "Nothing yet"
  end })

  p = win.page("general")
  s = p:section("Comfort")
  s:toggle({ label = "Stay in the game", help = function() return afk.count > 0 and ("Stopped the idle kick %d times"):format(afk.count) or "Prevents the kick after 20 minutes without input" end,
    get = function() return afk.on end, click = function() afk.on = not afk.on end })
  s:toggle({ label = "Hide buildings", help = function() return hideOpt.on and ("%d hidden"):format(hideOpt.count) or "Makes the map lighter to draw" end, get = function() return hideOpt.on end, click = function() setHide(not hideOpt.on) end })
end
connect(UIS.InputBegan, function(i, processed)
  if processed or not current() or not unlocked then return end
  local k = i.KeyCode
  if k == Enum.KeyCode.Equals then
    mark()
  elseif k == Enum.KeyCode.Minus then
    fullRescan()
  end
end)
win.run()

local function stop()
  alive = false
  for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
  for m in pairs(entries) do dropEntry(m) end
  hideOpt.on = false
  pcall(showAllBuildings)      -- gedung yang disembunyikan dikembalikan
  pcall(camrec.restore)                          -- kamera kembali ke pemain
  pcall(function() holder:Destroy() end)
  pcall(function() gui:Destroy() end)
end
G.BC_HUB = { stop = stop, show = function() win.visible = not win.visible end, shown = function() return win.visible end }

local function running() return current() and gui.Parent ~= nil end
local function waitUnlock() while running() and not unlocked do task.wait(0.5) end end

-- ===== loop kerja ESP (label 3D) =====
task.spawn(function()
  waitUnlock()
  local lastScan, lastStream = 0, os.clock()
  while running() do
    local now = os.clock()
    if esp.dirty and now - lastScan >= K.RESCAN_DEBOUNCE then
      esp.dirty, lastScan = false, now
      local ok, err = pcall(scan)
      if not ok then esp.status = "Scan ERR: " .. tostring(err) end
    end
    if esp.stream and now - lastStream >= K.STREAM_EVERY and not esp.scanning then
      lastStream = now
      task.spawn(function() streamAll() esp.dirty = true end)
    end
    pcall(updateLabels)
    task.wait(K.ESP_EVERY)
  end
  stop()
end)

-- ===== loop kerja shuffle =====
task.spawn(function()
  waitUnlock()
  while running() do
    local ok, res = pcall(shuffleStep)
    local delay = 1
    if ok then delay = res else
      shuf.err = "STEP error: " .. tostring(res)
      log("SHUF", shuf.err)
      delay = 3
    end
    -- belum ketemu: kabar total PP terpakai ke webhook pemilik tiap K.OWNER_REPORT_EVERY detik
    if shuf.on and os.clock() - (shuf.lastReport or os.clock()) >= K.OWNER_REPORT_EVERY then
      shuf.lastReport = os.clock()
      shuf.report(("laporan tiap %d menit"):format(K.OWNER_REPORT_EVERY / 60))
    end
    task.wait(delay)
  end
end)

-- ===== kamera rekam saat AFK: cek tiap 5 dtk =====
task.spawn(function()
  waitUnlock()
  while running() do
    local center, n = camrec.hotspot()     -- dipanggil terus supaya daftar kejadian lama dibuang
    local idle = os.clock() - camrec.lastInput
    if not camrec.on then
      camrec.status = "Off"
    elseif idle < K.CAMREC_IDLE then
      local left = math.ceil(K.CAMREC_IDLE - idle)
      camrec.status = ("Starts in %d:%02d"):format(math.floor(left / 60), left % 60)
    elseif not center then
      camrec.status = "Waiting for a battle"
    else
      if not camrec.active or not camrec.center or (center - camrec.center).Magnitude > K.CAMREC_MOVE_MIN then
        local ok, err = pcall(camrec.point, center)
        if not ok then log("HUB", "kamera rekam gagal: " .. tostring(err)) end
      end
      camrec.status = ("Filming the battle at (%.0f, %.0f), %d events in %d s"):format(
        center.X, center.Z, n, K.CAMREC_WINDOW)
    end
    task.wait(5)
  end
end)

-- ===== log perang: mulai setelah kunci dibuka, tulis ke file tiap K.COMBAT_FLUSH dtk =====
task.spawn(function()
  waitUnlock()
  if not running() then return end
  local ok, err = pcall(combatStart)
  if not ok then log("HUB", "log perang gagal mulai: " .. tostring(err)) end
  while running() do
    task.wait(K.COMBAT_FLUSH)
    combatFlush()
  end
  combatFlush()
end)

-- ===== kirim log otomatis ke webhook =====
task.spawn(function()
  waitUnlock()
  while running() do
    if hook.every > 0 and validWebhook(hook.url) and os.clock() - hook.lastSent >= hook.every then
      sendLog("(otomatis)")
    end
    task.wait(10)
  end
end)

task.spawn(function() waitUnlock() if running() then fullRescan() end end)
