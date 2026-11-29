-- Build and Conquer: AUTOMATIC BUILDING dari BLUEPRINT. INTERNAL (Potassium).
-- Membangun plot persis seperti blueprint kota.html (file bc_blueprint.json di folder workspace executor),
-- tahap demi tahap. Plot sebaiknya kosong dulu (Delete All).
--   * Bisa dilanjutkan: progres dihitung dari gedung yang BENAR-BENAR berdiri di plot (dicocokkan ke
--     blueprint), jadi menjalankan ulang setelah keluar / crash / rejoin langsung melanjutkan.
--   * Bisa diputar 0/90/180/270 + cermin supaya sisi laut blueprint cocok dengan plot. Sisi laut dideteksi
--     otomatis saat script dibuka (tombol LAUT untuk mendeteksi ulang).
--   * Jalan dipasang dengan TARIK (seperti tool Line di game, sampai 128 ubin sekali tarik).
--   * Urutan khusus: Coal Power Plant baru dipasang setelah semua Mine + 4 Medium Refinery berdiri.
--     Kalau belum ada listrik sama sekali, 1 Coal Power Plant terdekat dipasang dulu sebagai pemancing.
--   * Tahap Pertahanan (AA, drone, kantong missile) dilewati: butuh amunisi, dipasang belakangan.
--   * Tiap putaran: kirim banyak sekaligus, lalu cocokkan ulang. Yang belum berdiri dicoba lagi dengan jeda
--     yang makin panjang. Gedung yang butuh steel menunggu sampai stok steel cukup.
-- Remote sama dengan game: BuildPlacementRemotes.PlaceBatch (gedung) dan PlaceRoad (tarikan jalan).
-- Log: bc_bpbuild_log.txt. Home = buka/tutup panel. Jalankan ulang = versi lama berhenti.
if game.GameId ~= 10757247806 then return end
local G = (getgenv and getgenv()) or _G
if G.BC_BPBUILD then pcall(G.BC_BPBUILD.stop) G.BC_BPBUILD = nil end
local GUI_PARENT = (gethui and gethui()) or game:GetService("CoreGui")
for _, old in ipairs(GUI_PARENT:GetChildren()) do
  if old.Name == "BCBlueprintBuild" then old:Destroy() end
end
local RUN_ID = ("%04x"):format(math.random(0, 0xffff))
G.BCBpBuildRun = RUN_ID
if not game:IsLoaded() then game.Loaded:Wait() end

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local Http = game:GetService("HttpService")
local UIS = game:GetService("UserInputService")
local lp = Players.LocalPlayer
local Placed = workspace:WaitForChild("PlacedRoads")
local Catalog = require(RS:WaitForChild("BuildCatalog"))
local PlotUtil = require(RS:WaitForChild("PlotUtil"))
local Remotes = RS:WaitForChild("BuildPlacementRemotes")
local PlaceBatch, PlaceRoad = Remotes:WaitForChild("PlaceBatch"), Remotes:WaitForChild("PlaceRoad")

local K = {
  BP_FILE = "bc_blueprint.json",
  STATE_FILE = "bc_bpbuild_state.json",
  LOG_FILE = "bc_bpbuild_log.txt",
  PLOT = 600,
  TICK = 4,                 -- detik antar-putaran
  BATCH = 192,              -- gedung dikirim per putaran (3 x 64)
  SEND_LIMIT = 64,          -- entri per PlaceBatch (sama dengan game)
  SEND_GAP = 0.35,
  ROAD_RUNS = 40,           -- tarikan jalan per putaran
  ROAD_MAX = 128,           -- ubin per tarikan (batas game)
  ROAD_GAP = 0.15,
  MATCH = 1.6,              -- stud: gedung dianggap cocok dengan blueprint kalau sedekat ini
  RETRY_BASE = 20,          -- detik jeda coba ulang, dikali jumlah percobaan (maks RETRY_MAX)
  RETRY_MAX = 180,
  SKIP_STAGES = { [13] = true },   -- Pertahanan: dilewati dulu
  REFINERY_BEFORE_CPP = 4,
  KEY_PANEL = Enum.KeyCode.Home,
}

local alive, running = true, false
local conns = {}
local st = { status = "Siap.", stats = "", warn = "", log = {} }
local function current() return alive and G.BCBpBuildRun == RUN_ID end
local logLines = {}
local function note(fmt, ...)
  local ok, s = pcall(string.format, fmt, ...)
  s = os.date("%H:%M:%S ") .. (ok and s or tostring(fmt))
  table.insert(st.log, 1, s)
  while #st.log > 8 do table.remove(st.log) end
  logLines[#logLines + 1] = s
  pcall(writefile, K.LOG_FILE, table.concat(logLines, "\n") .. "\n")
end

-- ===== state (rotasi & cermin) =====
local state = { rot = nil, mirror = false }
pcall(function()
  local d = Http:JSONDecode(readfile(K.STATE_FILE))
  if type(d) == "table" then state.rot, state.mirror, state.flip = tonumber(d.rot), d.mirror == true, d.flip == true end
end)
local function saveState() pcall(function() writefile(K.STATE_FILE, Http:JSONEncode(state)) end) end

-- ===== blueprint =====
local bp
do
  local ok, d = pcall(function() return Http:JSONDecode(readfile(K.BP_FILE)) end)
  if ok and type(d) == "table" and type(d.buildings) == "table" then bp = d end
end

-- ===== plot & koordinat =====
-- u,v = 0..600 dari pojok plot (u = sumbu X lokal plot, v = sumbu Z lokal plot).
local plot, half
local function toWorld(u, v)
  local p = plot.CFrame:PointToWorldSpace(Vector3.new(u - half.X, 0, v - half.Z))
  return Vector3.new(p.X, plot.Position.Y + plot.Size.Y * 0.5, p.Z)
end
local function toLocal(pos)
  local p = plot.CFrame:PointToObjectSpace(pos)
  return p.X + half.X, p.Z + half.Z
end
-- blueprint -> plot: cermin (u -> 600-u) lalu putar 90 derajat sebanyak rot/90 kali: (u,v) -> (600-v, u)
local function transform(u, v)
  local P = K.PLOT
  if state.mirror then u = P - u end
  for _ = 1, math.floor((state.rot or 0) / 90) % 4 do u, v = P - v, u end
  return u, v
end
-- Putaran gedung (handoff blueprint): r = 0 -> depan menghadap laut (+v blueprint), r = 90 -> diputar 90 derajat
-- searah jarum jam dilihat dari atas (depan ke -u), dst. Arah depan itu ikut dicermin & diputar seperti posisi,
-- lalu diubah ke sudut Roblox (LookVector = arah depan). state.flip = offset 180 kalau model ternyata membelakangi.
local FRONT = { [0] = { 0, 1 }, [90] = { -1, 0 }, [180] = { 0, -1 }, [270] = { 1, 0 } }
local function transformRot(r)
  local f = FRONT[math.floor((r or 0) / 90 + 0.5) * 90 % 360] or FRONT[0]
  local du, dv = f[1], f[2]
  if state.mirror then du = -du end
  for _ = 1, math.floor((state.rot or 0) / 90) % 4 do du, dv = -dv, du end
  local deg = math.deg(math.atan2(-du, -dv))
  return (math.floor(deg + 0.5) + (state.flip and 180 or 0)) % 360
end

-- ===== deteksi sisi laut =====
-- Raycast ke bawah di 5 titik, 40 stud di luar tiap sisi plot; sisi dengan air terbanyak = laut.
-- Blueprint dibuat dengan laut di BAWAH (v besar): bawah = 0, kiri = 90, atas = 180, kanan = 270.
local SIDES = { { name = "bawah", rot = 0 }, { name = "kiri", rot = 90 }, { name = "atas", rot = 180 }, { name = "kanan", rot = 270 } }
local function seaSide()
  local params = RaycastParams.new()
  params.FilterType = Enum.RaycastFilterType.Include
  params.FilterDescendantsInstances = { workspace.Terrain }
  local best, bestN = nil, 0
  for _, s in ipairs(SIDES) do
    local n = 0
    for i = 1, 5 do
      local t = i * 100
      local pt = ({ bawah = { t, 640 }, kiri = { -40, t }, atas = { t, -40 }, kanan = { 640, t } })[s.name]
      local u, v = pt[1], pt[2]
      local origin = toWorld(u, v) + Vector3.new(0, 300, 0)
      local hit = workspace:Raycast(origin, Vector3.new(0, -600, 0), params)
      if hit and hit.Material == Enum.Material.Water then n = n + 1 end
    end
    if n > bestN then best, bestN = s, n end
  end
  return best, bestN
end

-- ===== bangunan milik sendiri =====
local own, roadHave, steelStock
local STEEL_HOLDERS = { SteelMill = true, StandardFactory = true, MilitaryFactory = true, LargeMilitaryFactory = true }
local function cellOf(u, v) return math.floor(u / 8) .. ":" .. math.floor(v / 8) end
local function readOwn()
  own, roadHave, steelStock = {}, {}, 0
  for _, m in ipairs(Placed:GetChildren()) do
    if m:IsA("Model") and m:GetAttribute("PlacementOwnerUserId") == lp.UserId then
      local t = m:GetAttribute("RoadTemplateName")
      -- posisi = titik tengah tapak (RoadGridX/Z, dipakai game sendiri). Pivot model tidak selalu di tengah tapak.
      local gx, gz = tonumber(m:GetAttribute("RoadGridX")), tonumber(m:GetAttribute("RoadGridZ"))
      local ok, cf = true, nil
      if gx and gz then
        cf = CFrame.new(gx, 0, gz)
      else
        ok, cf = pcall(m.GetPivot, m)
      end
      if t and ok then
        local u, v = toLocal(cf.Position)
        -- stok steel dihitung sama seperti game (BuildTools): gedung penyimpan steel yang tidak hancur
        if STEEL_HOLDERS[t] and m:GetAttribute("Destroyed") ~= true then
          steelStock = steelStock + math.max(0, tonumber(m:GetAttribute("SteelStored")) or 0)
        end
        -- semua jenis jalan dihitung jalan: game mengganti ubin di persimpangan jadi "Road T-Junction" dll
        if t == "Road" or tostring(t):find("Road") then
          roadHave[(math.floor(u + 0.5)) .. ":" .. (math.floor(v + 0.5))] = m
        else
          own[t] = own[t] or {}
          local key = cellOf(u, v)
          own[t][key] = own[t][key] or {}
          local okP, pv = pcall(m.GetPivot, m)
          table.insert(own[t][key], { u = u, v = v, gx = gx, gz = gz, pivot = okP and pv.Position or nil,
            rot = m:GetAttribute("RoadRotationDegrees") })
        end
      end
    end
  end
end
local function standing(t, u, v)
  local grid = own[t]
  if not grid then return false end
  local cx, cz = math.floor(u / 8), math.floor(v / 8)
  for dx = -1, 1 do
    for dz = -1, 1 do
      for _, p in ipairs(grid[(cx + dx) .. ":" .. (cz + dz)] or {}) do
        if math.abs(p.u - u) <= K.MATCH and math.abs(p.v - v) <= K.MATCH then return true end
      end
    end
  end
  return false
end

-- ===== daftar kerja dari blueprint =====
-- ===== pantai: hindari benda yang menghalangi (leaderboard, monumen, papan) =====
-- Di koordinat blueprint pantai ada di v = 600 (laut ke arah v besar). Pantai dipindai per 2 stud sepanjang u;
-- bagian yang ada benda (bukan tanah, air, bangunan, atau plot) dicatat sebagai halangan. Port, dry dock, dan
-- Desalination lalu disusun ulang ke kanan dengan urutan sama, melompati halangan.
local COAST_V0, COAST_V1 = 596, 702        -- rentang v blueprint yang dipakai bangunan pantai
local coastBlocked, coastReport, coastObjects = {}, "", {}
-- kebalikan transform: koordinat plot -> koordinat blueprint (laut bawah)
local function untransform(u, v)
  local P = K.PLOT
  for _ = 1, math.floor((state.rot or 0) / 90) % 4 do u, v = v, P - u end
  if state.mirror then u = P - u end
  return u, v
end
-- Pemindaian presisi: semua part di zona pantai (sepanjang 600 stud, dari jalan pantai ke laut) diambil sekaligus,
-- dikelompokkan per model, lalu bounding box tiap model dihitung dari 8 sudut tiap part dan diubah ke koordinat
-- blueprint. Yang dihitung halangan: benda terlihat yang lebih tinggi dari tanah (papan, monumen, tiang).
local function scanCoast()
  coastBlocked, coastObjects = {}, {}
  local params = OverlapParams.new()
  params.FilterType = Enum.RaycastFilterType.Exclude
  local ignore = { Placed, workspace.Terrain }
  for _, name in ipairs({ "BCBlueprintPreview", "Plots", "MissileFlights" }) do
    local f = workspace:FindFirstChild(name)
    if f then ignore[#ignore + 1] = f end
  end
  for _, p in ipairs(Players:GetPlayers()) do if p.Character then ignore[#ignore + 1] = p.Character end end
  params.FilterDescendantsInstances = ignore
  local ground = plot.Position.Y + plot.Size.Y * 0.5
  -- kotak zona pantai di dunia: dari sudut-sudut zona blueprint (u 0..600, v COAST_V0..COAST_V1)
  local lo, hi
  for _, c in ipairs({ { 0, COAST_V0 }, { K.PLOT, COAST_V0 }, { 0, COAST_V1 }, { K.PLOT, COAST_V1 } }) do
    local w = toWorld(transform(c[1], c[2]))
    lo = lo and Vector3.new(math.min(lo.X, w.X), 0, math.min(lo.Z, w.Z)) or w
    hi = hi and Vector3.new(math.max(hi.X, w.X), 0, math.max(hi.Z, w.Z)) or w
  end
  local center = Vector3.new((lo.X + hi.X) / 2, ground + 40, (lo.Z + hi.Z) / 2)
  local size = Vector3.new(hi.X - lo.X, 80, hi.Z - lo.Z)
  local ok, parts = pcall(workspace.GetPartBoundsInBox, workspace, CFrame.new(center), size, params)
  local groups = {}
  for _, part in ipairs(ok and parts or {}) do
    local top = part.Position.Y + part.Size.Y * 0.5
    if part.Size.Magnitude < 250 and part.Transparency < 0.95 and top > ground + 0.3 then
      -- kelompok = model teratas di bawah workspace (satu leaderboard = satu kelompok)
      local root = part
      while root.Parent and root.Parent ~= workspace do root = root.Parent end
      local g = groups[root] or { name = root.Name, u0 = math.huge, u1 = -math.huge, v0 = math.huge, v1 = -math.huge, top = -math.huge }
      groups[root] = g
      local h = part.Size * 0.5
      for _, sx in ipairs({ -1, 1 }) do
        for _, sz in ipairs({ -1, 1 }) do
          local corner = part.CFrame:PointToWorldSpace(Vector3.new(sx * h.X, 0, sz * h.Z))
          local bu, bv = untransform(toLocal(corner))
          g.u0, g.u1 = math.min(g.u0, bu), math.max(g.u1, bu)
          g.v0, g.v1 = math.min(g.v0, bv), math.max(g.v1, bv)
        end
      end
      g.top = math.max(g.top, top - ground)
    end
  end
  for _, g in pairs(groups) do
    if g.v1 > COAST_V0 and g.v0 < COAST_V1 and g.u1 > 0 and g.u0 < K.PLOT then
      coastObjects[#coastObjects + 1] = g
      coastBlocked[#coastBlocked + 1] = { math.floor(g.u0), math.ceil(g.u1) }
    end
  end
  table.sort(coastObjects, function(a, b) return a.u0 < b.u0 end)
  -- gabungkan rentang yang bertumpuk
  table.sort(coastBlocked, function(a, b) return a[1] < b[1] end)
  local merged = {}
  for _, r in ipairs(coastBlocked) do
    local last = merged[#merged]
    if last and r[1] <= last[2] + 1 then last[2] = math.max(last[2], r[2]) else merged[#merged + 1] = { r[1], r[2] } end
  end
  coastBlocked = merged
  for _, g in ipairs(coastObjects) do
    note("halangan presisi: %s | u %.1f - %.1f | v %.1f - %.1f | tinggi %.1f (koordinat blueprint, laut bawah)",
      g.name, g.u0, g.u1, g.v0, g.v1, g.top)
  end
end
local function blockedAt(a, b)
  for _, r in ipairs(coastBlocked) do
    if a < r[2] + 1 and r[1] - 1 < b then return r end
  end
  return nil
end
-- posisi u baru (titik tengah) untuk bangunan pantai, urut dari kiri; nil = tidak muat
local function repackCoast(list)
  table.sort(list, function(a, b) return a.u < b.u end)
  local cursor, newU, misfit = 1, {}, {}
  for _, b in ipairs(list) do
    local w = tonumber(b.w) or 2
    -- posisi dari blueprint dipertahankan; hanya digeser kalau menabrak halangan atau gedung sebelumnya
    local x = math.max(cursor, b.u - w / 2)
    local r = blockedAt(x, x + w)
    while r and x + w <= 599 do
      x = r[2] + 2
      r = blockedAt(x, x + w)
    end
    if x + w <= 599 then
      newU[b] = x + w / 2
      cursor = x + w + 1
    else
      misfit[#misfit + 1] = b.t
    end
  end
  local blockedLen, spans = 0, {}
  for _, r in ipairs(coastBlocked) do
    blockedLen = blockedLen + (r[2] - r[1])
    spans[#spans + 1] = ("u %d-%d"):format(r[1], r[2])
  end
  if #spans > 0 then note("halangan pantai (koordinat blueprint, laut bawah): %s", table.concat(spans, ", ")) end
  coastReport = ("Pantai: %d halangan (%d stud). %s"):format(#coastBlocked, blockedLen,
    #misfit == 0 and "Semua port/dock muat." or ("TIDAK MUAT: " .. table.concat(misfit, ", ")))
  return newU, misfit
end

local items, roads, stageTotal, previewList = {}, {}, {}, {}
local function buildLists()
  items, roads, stageTotal, previewList = {}, {}, {}, {}
  local swap = math.floor((state.rot or 0) / 90) % 2 == 1   -- putar 90/270: lebar & dalam bertukar
  pcall(scanCoast)
  local coastal = {}
  for _, b in ipairs(bp.buildings) do
    if not b.pocket and b.v + (tonumber(b.d) or 0) / 2 > 600.5 then coastal[#coastal + 1] = b end
  end
  local isCoastal = {}
  for _, b in ipairs(coastal) do isCoastal[b] = true end
  local newU = repackCoast(coastal)
  note("%s", coastReport)
  for _, orig in ipairs(bp.buildings) do
    local b = orig
    local misfit = isCoastal[orig] and not newU[orig]   -- tidak muat di pantai: tidak dibangun
    if newU[orig] then b = setmetatable({ u = newU[orig] }, { __index = orig }) end
    local pu, pv = transform(b.u, b.v)
    local w, d = tonumber(b.w) or 2, tonumber(b.d) or 2
    if swap then w, d = d, w end
    if not misfit then
      previewList[#previewList + 1] = { u = pu, v = pv, w = w, d = d, phase = b.phase, pocket = b.pocket, t = b.t }
    end
    if not misfit and not b.pocket and b.t ~= "" and not K.SKIP_STAGES[b.stage] then
      local u, v = transform(b.u, b.v)
      items[#items + 1] = { t = b.t, u = u, v = v, w = w, d = d, r = transformRot(b.r), stage = b.stage, tries = 0, nextTry = 0,
        steel = (function() local ok, s = pcall(Catalog.GetSteelCost, b.t) return ok and s or 0 end)() }
      stageTotal[b.stage] = (stageTotal[b.stage] or 0) + 1
    end
  end
  for _, rd in ipairs(bp.roads) do
    local u, v = transform(rd[1], rd[2])
    roads[#roads + 1] = { u = math.floor(u + 0.5), v = math.floor(v + 0.5) }
  end
  note("blueprint: %d gedung, %d ubin jalan, rotasi %d%s", #items, #roads, state.rot or 0, state.mirror and " + cermin" or "")
end
local function stageName(n)
  for _, s in ipairs(bp.stages or {}) do if s.stage == n then return s.name end end
  return "?"
end

-- ===== jalan: tarik per baris / kolom =====
local function missingRoads()
  local miss = {}
  for _, r in ipairs(roads) do
    if not roadHave[r.u .. ":" .. r.v] then miss[#miss + 1] = r end
  end
  return miss
end
-- kelompokkan ubin jadi tarikan lurus: baris mendatar dulu (minimal 3 ubin), sisanya kolom tegak
local function roadRuns(miss)
  local set, runs = {}, {}
  for _, r in ipairs(miss) do set[r.u .. ":" .. r.v] = r end
  local function take(r, du, dv)
    local run, u, v = {}, r.u, r.v
    while set[u .. ":" .. v] and #run < K.ROAD_MAX do
      run[#run + 1] = { u = u, v = v }
      u, v = u + du, v + dv
    end
    return run
  end
  table.sort(miss, function(a, b) if a.v ~= b.v then return a.v < b.v end return a.u < b.u end)
  for _, r in ipairs(miss) do
    if set[r.u .. ":" .. r.v] and not set[(r.u - 2) .. ":" .. r.v] then
      local run = take(r, 2, 0)
      if #run >= 3 then
        for _, c in ipairs(run) do set[c.u .. ":" .. c.v] = nil end
        runs[#runs + 1] = { cells = run, rot = 0 }
      end
    end
  end
  table.sort(miss, function(a, b) if a.u ~= b.u then return a.u < b.u end return a.v < b.v end)
  for _, r in ipairs(miss) do
    if set[r.u .. ":" .. r.v] and not set[r.u .. ":" .. (r.v - 2)] then
      local run = take(r, 0, 2)
      for _, c in ipairs(run) do set[c.u .. ":" .. c.v] = nil end
      runs[#runs + 1] = { cells = run, rot = 90 }
    end
  end
  return runs
end
-- ===== pratinjau: kotak transparan di tanah (hanya terlihat olehmu, tidak bisa diklik / ditabrak) =====
local PREVIEW_NAME = "BCBlueprintPreview"
local PHASE_COLOR = {
  steel = Color3.fromRGB(167, 123, 214), income = Color3.fromRGB(91, 141, 239),
  port = Color3.fromRGB(47, 181, 159), military = Color3.fromRGB(95, 196, 138),
}
-- warna per jenis gedung, sama persis dengan peta kota.html (KINDS di public/blueprint.js)
local TEMPLATE_HEX = {
  CoalPowerPlant = "6b6b6b", SteelMill = "a77bd6", Mine = "8d6e52", MediumRefinery = "c98a2e", Oilpump = "d4c25a",
  WaterDesalinationPlant = "3fa7d6", ["Skyline Tower"] = "5b8def", ["Slim Apartment Tower"] = "e0a458",
  ["RowHouseUS1.1"] = "b98d4e", House = "8f7550", MediumPort = "2e6c96", SmallPort = "4f8fbd",
  ["Shipyard Drydock"] = "24577a", LargeMilitaryFactory = "c4503a", ["Medium Military Warehouse"] = "9a5a3c",
  SmallMilitaryWarehouse = "b77a55", ["Military HQ"] = "7d2f22", ["City Hall"] = "d9b44a", Barracks = "a0806a",
  MilitaryCarStorage = "8a7060", ["Early Warning Radar"] = "f07ab0",
}
local function templateColor(t)
  local hex = TEMPLATE_HEX[t]
  return hex and Color3.fromHex(hex) or nil
end
local previewOn = false
local function clearPreview()
  local old = workspace:FindFirstChild(PREVIEW_NAME)
  if old then old:Destroy() end
end
local function previewPart(folder, cf, size, color, transparency)
  local p = Instance.new("Part")
  p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
  p.Material, p.Color, p.Transparency = Enum.Material.SmoothPlastic, color, transparency
  p.Size, p.CFrame = size, cf
  p.Parent = folder
end
local function showPreview()
  clearPreview()
  if not (plot and bp) then return end
  local folder = Instance.new("Folder")
  folder.Name = PREVIEW_NAME
  local n = 0
  for _, it in ipairs(previewList) do
    local color = it.pocket and Color3.fromRGB(229, 98, 77) or templateColor(it.t) or PHASE_COLOR[it.phase]
      or Color3.fromRGB(224, 164, 88)
    previewPart(folder, CFrame.new(toWorld(it.u, it.v) + Vector3.new(0, 0.35, 0)),
      Vector3.new(math.max(0.4, it.w - 0.3), 0.4, math.max(0.4, it.d - 0.3)), color, 0.45)
    n = n + 1
    if n % 400 == 0 then task.wait() end
  end
  -- halangan di pantai (leaderboard dll): kotak kuning
  local swap = math.floor((state.rot or 0) / 90) % 2 == 1
  for _, r in ipairs(coastBlocked) do
    local pu, pv = transform((r[1] + r[2]) / 2, (COAST_V0 + COAST_V1) / 2)
    local along, depth = math.max(2, r[2] - r[1]), COAST_V1 - COAST_V0
    previewPart(folder, CFrame.new(toWorld(pu, pv) + Vector3.new(0, 1.5, 0)),
      swap and Vector3.new(depth, 3, along) or Vector3.new(along, 3, depth), Color3.fromRGB(232, 212, 77), 0.5)
  end
  for _, run in ipairs(roadRuns(roads)) do
    local a, b = run.cells[1], run.cells[#run.cells]
    local len = #run.cells * 2
    local size = run.rot == 0 and Vector3.new(len, 0.2, 2) or Vector3.new(2, 0.2, len)
    previewPart(folder, CFrame.new(toWorld((a.u + b.u) / 2, (a.v + b.v) / 2) + Vector3.new(0, 0.2, 0)), size,
      Color3.fromRGB(60, 66, 72), 0.35)
  end
  folder.Parent = workspace
  note("pratinjau: %d gedung/kantong + jalan (rotasi %d%s)", #previewList, state.rot or 0, state.mirror and ", cermin" or "")
end

-- Jalan milikku yang TIDAK ada di blueprint tapi menimpa lahan gedung blueprint yang belum berdiri
-- (mis. blueprint diperbarui: jalan pantai di depan Desalination diputus) -> dihapus pakai DeleteSelection.
local lastRoadClean = 0
local function cleanBlockingRoads()
  if os.clock() - lastRoadClean < 20 then return 0 end
  lastRoadClean = os.clock()
  local wanted = {}
  for _, r in ipairs(roads) do wanted[r.u .. ":" .. r.v] = true end
  local victims = {}
  for key, model in pairs(roadHave) do
    if not wanted[key] and typeof(model) == "Instance" and model.Parent then
      local ru, rv = key:match("^(%-?%d+):(%-?%d+)$")
      ru, rv = tonumber(ru), tonumber(rv)
      for _, it in ipairs(items) do
        if not it.done and math.abs(it.u - ru) < it.w / 2 + 1 and math.abs(it.v - rv) < it.d / 2 + 1 then
          victims[#victims + 1] = model
          break
        end
      end
    end
  end
  if #victims == 0 then return 0 end
  local remote = Remotes:FindFirstChild("DeleteSelection")
  if not remote then return 0 end
  for i = 1, #victims, 64 do
    local chunk = {}
    for j = i, math.min(i + 63, #victims) do chunk[#chunk + 1] = victims[j] end
    pcall(remote.FireServer, remote, chunk)
    task.wait(0.3)
  end
  note("hapus %d ubin jalan di luar blueprint yang menimpa lahan gedung", #victims)
  return #victims
end

local roadTried = {}
local function sendRoads()
  local miss = missingRoads()
  if #miss == 0 then return 0, 0 end
  local runs, sent, now = roadRuns(miss), 0, os.clock()
  local cost = (Catalog.GetItemByTemplateName("Road") or {}).cost or 10
  local gui = lp.PlayerGui:FindFirstChild("BuildModeGui")
  for _, run in ipairs(runs) do
    if sent >= K.ROAD_RUNS or not (current() and running) then break end
    local key = run.cells[1].u .. ":" .. run.cells[1].v .. ":" .. run.rot
    local tr = roadTried[key] or { tries = 0, nextTry = 0 }
    if now >= tr.nextTry then
      local cells = {}
      for _, c in ipairs(run.cells) do cells[#cells + 1] = toWorld(c.u, c.v) end
      -- harga yang dikirim = harga SATUAN per ubin (sama dengan getCurrentPurchaseCost di game), bukan total
      pcall(PlaceRoad.FireServer, PlaceRoad, cells, run.rot, "Road", cost,
        gui and gui:GetAttribute("PlacementRequestId"))
      tr.tries = tr.tries + 1
      tr.nextTry = now + math.min(K.RETRY_MAX, K.RETRY_BASE * tr.tries)
      roadTried[key] = tr
      sent = sent + 1
      task.wait(K.ROAD_GAP)
    end
  end
  return #miss, sent
end

-- ===== gedung =====
-- urutan dalam tahap: air & listrik dulu, lalu Mine & Refinery, lalu gedung lain, hunian terakhir
local ORDER = { WaterDesalinationPlant = 1, Mine = 2, MediumRefinery = 3, CoalPowerPlant = 4 }
local function orderOf(t)
  if ORDER[t] then return ORDER[t] end
  local it = Catalog.GetItemByTemplateName(t)
  return (it and it.category == "Housing") and 9 or 5
end
local function countStanding(t)
  local n = 0
  for _, it in ipairs(items) do if it.t == t and it.done then n = n + 1 end end
  return n
end
local function totalOf(t)
  local n = 0
  for _, it in ipairs(items) do if it.t == t then n = n + 1 end end
  return n
end
local bootstrapped = false
local function hasPower()
  for _, t in ipairs({ "CoalPowerPlant", "WindTurbine", "HauntedWindmill", "SolarPanel", "NuclearPowerPlant" }) do
    if own[t] and next(own[t]) then return true end
  end
  return false
end

local function tick()
  readOwn()
  local doneAll, totalAll, stageDone = 0, 0, {}
  for _, it in ipairs(items) do
    it.done = standing(it.t, it.u, it.v)
    totalAll = totalAll + 1
    if it.done then
      doneAll = doneAll + 1
      stageDone[it.stage] = (stageDone[it.stage] or 0) + 1
    end
  end
  -- jalan dulu (semuanya tahap Fondasi)
  -- DIAGNOSA: gedung milikku yang tidak cocok dengan blueprint -> catat posisi & jarak ke blueprint terdekat
  if os.clock() - (st.lastDiag or 0) > 60 then
    st.lastDiag = os.clock()
    local shown = 0
    for t, grid in pairs(own) do
      for _, list in pairs(grid) do
        for _, p in ipairs(list) do
          if shown < 8 then
            local best, bestD
            for _, it in ipairs(items) do
              if it.t == t then
                local dd = math.sqrt((it.u - p.u) ^ 2 + (it.v - p.v) ^ 2)
                if not bestD or dd < bestD then best, bestD = it, dd end
              end
            end
            if not bestD or bestD > K.MATCH then
              shown = shown + 1
              note("DIAG %s | grid %s,%s | pivot %s | u,v %.1f,%.1f | rot %s | blueprint terdekat %s",
                t, tostring(p.gx), tostring(p.gz), p.pivot and ("%.1f,%.1f"):format(p.pivot.X, p.pivot.Z) or "?",
                p.u, p.v, tostring(p.rot),
                best and ("%.1f,%.1f (jarak %.1f, r %d)"):format(best.u, best.v, bestD, best.r) or "tidak ada jenis ini")
            end
          end
        end
      end
    end
    if shown == 0 then note("DIAG: tidak ada gedung milikku yang meleset (gedung non-jalan: %d jenis)", (function()
      local n = 0 for _ in pairs(own) do n = n + 1 end return n end)()) end
  end
  pcall(cleanBlockingRoads)
  local roadMiss, roadSent = sendRoads()
  local roadPct = #roads > 0 and (#roads - roadMiss) / #roads or 1
  -- tahap aktif = tahap terendah yang belum lengkap
  local stage
  for n = 1, 20 do
    if stageTotal[n] and (stageDone[n] or 0) < stageTotal[n] then stage = n break end
  end
  local overall = (doneAll + (#roads - roadMiss)) / math.max(1, totalAll + #roads)
  st.stats = ("Total %d%% | Jalan %d%% (%d/%d) | Gedung %d/%d | Steel %d"):format(math.floor(overall * 100),
    math.floor(roadPct * 100), #roads - roadMiss, #roads, doneAll, totalAll, steelStock)
  if not stage then
    if roadMiss == 0 then
      st.status = "Blueprint selesai (tanpa tahap Pertahanan)."
      running = false
    end
    return
  end
  st.stats = st.stats .. ("\nTahap %d %s: %d/%d (%d%%)"):format(stage, stageName(stage), stageDone[stage] or 0,
    stageTotal[stage], math.floor((stageDone[stage] or 0) / stageTotal[stage] * 100))
  -- syarat Coal Power Plant: semua Mine + 4 Medium Refinery sudah berdiri
  local minesOk = countStanding("Mine") >= totalOf("Mine")
  local refOk = countStanding("MediumRefinery") >= math.min(K.REFINERY_BEFORE_CPP, totalOf("MediumRefinery"))
  local cppGate = minesOk and refOk
  local powered = hasPower()
  -- kandidat: tahap aktif; Mine & Refinery (tahap mana pun) ikut ditarik ke depan sebelum Coal Power Plant
  local now, cand = os.clock(), {}
  for _, it in ipairs(items) do
    if not it.done and now >= it.nextTry then
      local pull = not cppGate and (it.t == "Mine" or it.t == "MediumRefinery")
      if it.stage == stage or pull then cand[#cand + 1] = it end
    end
  end
  table.sort(cand, function(a, b)
    local oa, ob = orderOf(a.t), orderOf(b.t)
    if oa ~= ob then return oa < ob end
    return a.stage < b.stage
  end)
  local entries, steelLeft, waitingSteel, heldCpp = {}, steelStock, 0, 0
  for _, it in ipairs(cand) do
    if #entries >= K.BATCH then break end
    local ok = true
    if it.t == "CoalPowerPlant" and not cppGate then
      -- belum boleh, kecuali pemancing: belum ada listrik sama sekali -> 1 Coal Power Plant
      if powered or bootstrapped then ok = false heldCpp = heldCpp + 1 else bootstrapped = true
        note("belum ada listrik: 1 Coal Power Plant dipasang dulu sebagai pemancing") end
    end
    if ok and it.steel > 0 then
      if it.steel > steelLeft then ok = false waitingSteel = waitingSteel + 1 else steelLeft = steelLeft - it.steel end
    end
    if ok then
      entries[#entries + 1] = { t = it.t, p = toWorld(it.u, it.v), r = it.r }
      it.tries = it.tries + 1
      it.nextTry = now + math.min(K.RETRY_MAX, K.RETRY_BASE * it.tries)
    end
  end
  for i = 1, #entries, K.SEND_LIMIT do
    if not (current() and running) then return end
    local chunk = {}
    for j = i, math.min(i + K.SEND_LIMIT - 1, #entries) do chunk[#chunk + 1] = entries[j] end
    pcall(PlaceBatch.FireServer, PlaceBatch, chunk)
    task.wait(K.SEND_GAP)
  end
  if #entries > 0 or roadSent > 0 then
    note("tahap %d: kirim %d gedung, %d tarikan jalan%s%s", stage, #entries, roadSent,
      waitingSteel > 0 and (", %d menunggu steel"):format(waitingSteel) or "",
      heldCpp > 0 and (", %d Coal Power Plant menunggu Mine/Refinery"):format(heldCpp) or "")
  end
  st.status = (#entries == 0 and roadSent == 0) and
    ("Menunggu: %s"):format(waitingSteel > 0 and ("steel untuk %d gedung"):format(waitingSteel)
      or heldCpp > 0 and "Mine & 4 Refinery dulu sebelum Coal Power Plant" or "gedung yang dikirim selesai dicek ulang")
    or ("Membangun tahap %d %s..."):format(stage, stageName(stage))
end

-- ===== lahan: beli semua chunk dulu (LandChunkRemotes.PurchaseChunk, sama dengan tombol beli lahan) =====
-- InvokeServer bisa menunggu selamanya, jadi diberi batas waktu.
local Chunks = require(RS:WaitForChild("LandChunks"))
local function invokeTimeout(remote, timeout, ...)
  local args, done, ok, res = { ... }, false, false, nil
  task.spawn(function()
    ok, res = pcall(remote.InvokeServer, remote, table.unpack(args))
    done = true
  end)
  local t0 = os.clock()
  while not done and os.clock() - t0 < timeout do task.wait(0.1) end
  if not done then return false, "tidak dijawab server" end
  return ok, res
end
local function unlockedCount() return Chunks.GetUnlockedCount(Chunks.GetPlayerMask(lp, plot)) end
local function buyChunks()
  local remotes = RS:FindFirstChild("LandChunkRemotes")
  local buy = remotes and remotes:FindFirstChild("PurchaseChunk")
  if not buy then return end
  for _ = 1, Chunks.ChunkCount do
    local mask, bought = Chunks.GetPlayerMask(lp, plot), false
    for x = 1, Chunks.GridSize do
      for z = 1, Chunks.GridSize do
        if current() and running and not Chunks.IsUnlocked(mask, x, z) and Chunks.HasUnlockedNeighbor(mask, x, z) then
          st.status = ("Membeli lahan (%d,%d)..."):format(x, z)
          local ok, res = invokeTimeout(buy, 8, x, z)
          note("beli lahan (%d,%d): %s", x, z, ok and (type(res) == "table" and tostring(res.message or res.ok) or tostring(res))
            or tostring(res))
          bought = true
          task.wait(1)
          mask = Chunks.GetPlayerMask(lp, plot)
        end
      end
    end
    if not bought then break end
  end
  note("lahan terbuka: %d/%d", unlockedCount(), Chunks.ChunkCount)
end

-- plot, rotasi (deteksi laut kalau belum dipilih), daftar kerja, pratinjau
local function prepare(redetect, skipPreview)
  plot = plot or PlotUtil.GetOwnedPlot(lp.UserId)
  if not plot then st.status = "Plot tidak ditemukan." return false end
  half = plot.Size * 0.5
  if redetect or not state.rot then
    local side, n = seaSide()
    state.rot = side and side.rot or 0
    saveState()
    note("laut terdeteksi di sisi %s (%d titik air) -> rotasi %d", side and side.name or "?", n, state.rot)
  end
  if bp then
    buildLists()
    if previewOn and not skipPreview then showPreview() end
  end
  return true
end

local function runLoop()
  if not prepare(false, true) then running = false return end
  buyChunks()
  local lastBuy = os.clock()
  while current() and running do
    -- lahan belum terbuka semua (pembelian gagal / server sibuk): coba beli lagi tiap 30 detik
    if os.clock() - lastBuy > 30 and unlockedCount() < Chunks.ChunkCount then
      lastBuy = os.clock()
      pcall(buyChunks)
    end
    local ok, err = pcall(tick)
    if not ok then note("error: %s", tostring(err)) end
    task.wait(K.TICK)
  end
  if st.status:find("Membangun") or st.status:find("Menunggu") then st.status = "Dihentikan." end
end

-- jawaban server untuk tiap penempatan: RoadPlaced(template, ..., requestId, berhasil, alasan)
-- dikumpulkan per jenis + alasan, lalu diringkas ke log tiap ±10 detik
local serverResults, lastResultNote = {}, 0
pcall(function()
  local placed = Remotes:FindFirstChild("RoadPlaced")
  if placed then
    table.insert(conns, placed.OnClientEvent:Connect(function(template, _, _, _, ok, reason)
      local key = ("%s: %s"):format(tostring(template), ok == false and ("DITOLAK - " .. tostring(reason or "?")) or "ok")
      serverResults[key] = (serverResults[key] or 0) + 1
      if os.clock() - lastResultNote > 10 then
        lastResultNote = os.clock()
        local parts = {}
        for k, n in pairs(serverResults) do parts[#parts + 1] = ("%s x%d"):format(k, n) end
        table.sort(parts)
        note("server: %s", table.concat(parts, " | "))
        serverResults = {}
      end
    end))
  end
end)

-- peringatan dari game
pcall(function()
  local pg = lp:WaitForChild("PlayerGui", 5)
  local w = pg and pg:FindFirstChild("BuildModeGui") and pg.BuildModeGui:FindFirstChild("PlacementWarning", true)
  if w and w:IsA("TextLabel") then
    table.insert(conns, w:GetPropertyChangedSignal("Text"):Connect(function()
      if w.Text ~= "" then st.warn = w.Text end
    end))
  end
end)

-- ===== panel =====
local gui = Instance.new("ScreenGui")
gui.Name, gui.ResetOnSpawn, gui.DisplayOrder = "BCBlueprintBuild", false, 60
local frame = Instance.new("Frame")
frame.Size, frame.Position = UDim2.fromOffset(340, 330), UDim2.new(0, 12, 0, 120)
frame.BackgroundColor3, frame.BorderSizePixel, frame.Active, frame.Draggable = Color3.fromRGB(22, 24, 30), 0, true, true
frame.Parent = gui
Instance.new("UICorner", frame).CornerRadius = UDim.new(0, 8)
local function label(y, h, size, font, color)
  local l = Instance.new("TextLabel")
  l.BackgroundTransparency, l.Position, l.Size = 1, UDim2.fromOffset(10, y), UDim2.new(1, -20, 0, h)
  l.Font, l.TextSize, l.TextColor3 = font or Enum.Font.GothamMedium, size or 12, color or Color3.fromRGB(225, 228, 235)
  l.TextXAlignment, l.TextYAlignment, l.TextWrapped, l.Text = Enum.TextXAlignment.Left, Enum.TextYAlignment.Top, true, ""
  l.Parent = frame
  return l
end
local function button(x, y, w, h, text)
  local b = Instance.new("TextButton")
  b.Position, b.Size, b.Text = UDim2.fromOffset(x, y), UDim2.fromOffset(w, h), text
  b.Font, b.TextSize, b.TextColor3, b.BorderSizePixel = Enum.Font.GothamBold, 12, Color3.new(1, 1, 1), 0
  b.BackgroundColor3 = Color3.fromRGB(55, 60, 75)
  b.Parent = frame
  Instance.new("UICorner", b).CornerRadius = UDim.new(0, 6)
  return b
end
label(8, 18, 14, Enum.Font.GothamBold).Text = "Automatic Building (blueprint)"
local hideBtn = button(304, 6, 26, 22, "-")
local startBtn = button(10, 32, 320, 30, "MULAI")
local rotBtn = button(10, 68, 104, 26, "PUTAR")
local mirBtn = button(118, 68, 104, 26, "CERMIN")
local seaBtn = button(226, 68, 104, 26, "DETEKSI LAUT")
local prevBtn = button(10, 98, 158, 26, "PRATINJAU")
local flipBtn = button(172, 98, 158, 26, "BALIK ARAH")
local statsLbl = label(130, 46, 12, Enum.Font.GothamBold, Color3.fromRGB(232, 212, 77))
local statusLbl = label(178, 44, 12)
local logLbl = label(224, 100, 11, Enum.Font.Code, Color3.fromRGB(150, 155, 165))
local tab = Instance.new("TextButton")
tab.Position, tab.Size, tab.Text, tab.Visible = UDim2.new(0, 12, 0, 120), UDim2.fromOffset(80, 26), "BUILD", false
tab.BackgroundColor3, tab.TextColor3, tab.BorderSizePixel = Color3.fromRGB(22, 24, 30), Color3.new(1, 1, 1), 0
tab.Parent = gui

local lastClick = 0
local function guard()
  if not current() or os.clock() - lastClick < 0.4 then return false end
  lastClick = os.clock()
  return true
end
table.insert(conns, startBtn.MouseButton1Click:Connect(function()
  if not guard() then return end
  if running then running = false st.status = "Menghentikan..." return end
  if not bp then st.status = "File " .. K.BP_FILE .. " tidak ada di folder workspace executor." return end
  running = true
  st.status = "Mulai..."
  task.spawn(runLoop)
end))
-- ubah orientasi lalu gambar ulang pratinjau (tidak bisa saat sedang membangun)
local busyPrep = false
local function reorient(fn)
  if not guard() or running or busyPrep then return end
  busyPrep = true
  task.spawn(function()
    fn()
    saveState()
    pcall(prepare, false)
    st.status = ("Rotasi %d derajat, laut di sisi %s%s. %s"):format(state.rot or 0,
      SIDES[math.floor((state.rot or 0) / 90) % 4 + 1].name, state.mirror and ", cermin" or "", coastReport)
    busyPrep = false
  end)
end
table.insert(conns, rotBtn.MouseButton1Click:Connect(function()
  reorient(function() state.rot = ((state.rot or 0) + 90) % 360 end)
end))
table.insert(conns, mirBtn.MouseButton1Click:Connect(function()
  reorient(function() state.mirror = not state.mirror end)
end))
table.insert(conns, seaBtn.MouseButton1Click:Connect(function()
  reorient(function() state.rot = nil end)
end))
-- gedung yang dipasang ternyata membelakangi laut -> putar semua 180 derajat (berlaku untuk gedung berikutnya)
table.insert(conns, flipBtn.MouseButton1Click:Connect(function()
  reorient(function() state.flip = not state.flip end)
end))
table.insert(conns, prevBtn.MouseButton1Click:Connect(function()
  if not guard() or busyPrep then return end
  previewOn = not previewOn
  if previewOn then
    busyPrep = true
    task.spawn(function() pcall(showPreview) busyPrep = false end)
  else
    clearPreview()
  end
end))
local function togglePanel()
  local show = not frame.Visible
  frame.Visible, tab.Visible = show, not show
end
table.insert(conns, hideBtn.MouseButton1Click:Connect(togglePanel))
table.insert(conns, tab.MouseButton1Click:Connect(togglePanel))
table.insert(conns, UIS.InputBegan:Connect(function(input, processed)
  if not processed and current() and input.KeyCode == K.KEY_PANEL then togglePanel() end
end))
gui.Parent = GUI_PARENT

local function stop()
  alive, running = false, false
  for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
  pcall(clearPreview)
  pcall(function() gui:Destroy() end)
end
G.BC_BPBUILD = { stop = stop }

if not bp then
  st.status = "File " .. K.BP_FILE .. " belum ada di folder workspace executor."
else
  -- langsung tampilkan pratinjau supaya posisi & arah laut bisa dicek sebelum MULAI
  previewOn = true
  task.spawn(function()
    busyPrep = true
    local ok, err = pcall(prepare, false)
    busyPrep = false
    st.status = ok and ("Pratinjau: rotasi %d, laut di sisi %s. %s"):format(
      state.rot or 0, SIDES[math.floor((state.rot or 0) / 90) % 4 + 1].name, coastReport) or ("Gagal menyiapkan: " .. tostring(err))
  end)
end
task.spawn(function()
  while current() and gui.Parent do
    pcall(function()
      startBtn.Text = running and "BERHENTI" or "MULAI"
      startBtn.BackgroundColor3 = running and Color3.fromRGB(170, 60, 60) or Color3.fromRGB(40, 150, 80)
      rotBtn.Text = "PUTAR: " .. (state.rot and (state.rot .. "°") or "auto")
      mirBtn.Text = "CERMIN: " .. (state.mirror and "ON" or "OFF")
      prevBtn.Text = busyPrep and "Menggambar..." or ("PRATINJAU: " .. (previewOn and "ON" or "OFF"))
      flipBtn.Text = "BALIK ARAH: " .. (state.flip and "ON" or "OFF")
      statsLbl.Text = st.stats
      statusLbl.Text = st.status .. (st.warn ~= "" and ("\nGame: " .. st.warn) or "")
      logLbl.Text = table.concat(st.log, "\n")
    end)
    task.wait(0.5)
  end
  stop()
end)
