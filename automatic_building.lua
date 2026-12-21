-- Build and Conquer: AUTOMATIC BUILDING dari BLUEPRINT. INTERNAL (Potassium).
-- Membangun plot persis seperti blueprint kota.html (file bc_blueprint.json di folder workspace executor),
-- tahap demi tahap. Plot sebaiknya kosong dulu (Delete All).
--   * Bisa dilanjutkan: progres dihitung dari gedung yang BENAR-BENAR berdiri di plot (dicocokkan ke
--     blueprint), jadi menjalankan ulang setelah keluar / crash / rejoin langsung melanjutkan.
--   * Bisa diputar 0/90/180/270 + cermin supaya sisi laut blueprint cocok dengan plot. Sisi laut dideteksi
--     otomatis saat script dibuka (tombol LAUT untuk mendeteksi ulang).
--   * Jalan dipasang dengan TARIK (seperti tool Line di game, sampai 128 ubin sekali tarik).
--   * Urutan khusus: Coal Power Plant (50% blueprint sekaligus) dipasang setelah semua Mine level maks + 4 Medium Refinery
--     (3 CPP pertama boleh sebelum Refinery, begitu Mine maks).
--     Kalau belum ada listrik sama sekali, 1 Coal Power Plant terdekat dipasang dulu sebagai pemancing.
--   * Tahap Pertahanan (AA & drone) PALING AKHIR, setelah tahap 1-12 selesai, dan hanya sebanyak amunisi yang sudah
--     diproduksi. Kantong missile tetap kosong (dipasang user sendiri).
--   * Tiap putaran: kirim banyak sekaligus, lalu cocokkan ulang. Yang belum berdiri dicoba lagi dengan jeda
--     yang makin panjang. Gedung yang butuh steel menunggu sampai stok steel cukup.
-- Remote sama dengan game: BuildPlacementRemotes.PlaceBatch (gedung) dan PlaceRoad (tarikan jalan).
-- Log: bc_bpbuild_log.txt. Alt (bisa diganti di judul panel) = buka/tutup panel. Jalankan ulang = versi lama berhenti.
if game.GameId ~= 10757247806 and game.PlaceId ~= 128932993700586 then return end
-- auto rejoin: daftarkan script ini + muat util.lua sekali (lihat util.lua)
do
  local G = (getgenv and getgenv()) or _G
  G.BC_RELOAD = G.BC_RELOAD or {}
  G.BC_RELOAD["automatic_building.lua"] = true
  if not G.BC_UTIL and not G.BC_UTIL_LOADING then
    G.BC_UTIL_LOADING = true
    task.spawn(function()
      pcall(function() loadstring(game:HttpGet("https://raw.githubusercontent.com/AnotherUserU/bc-datamine/main/util.lua"))() end)
      G.BC_UTIL_LOADING = nil
    end)
  end
end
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
  COAST_MATCH = 8,          -- stud: toleransi untuk gedung pantai (posisinya disesuaikan game ke garis pantai)
  RETRY_BASE = 20,          -- detik jeda coba ulang, dikali jumlah percobaan (maks RETRY_MAX)
  RETRY_MAX = 180,
  SKIP_STAGES = { [13] = true },   -- Pertahanan: bukan bagian urutan biasa, lihat Q.defenseTick
  MAKE_ROOM = {},           -- jenis yang boleh menggeser apartemen (mati: server tidak memproses geseran, S-500 pindah kantong)
  DEF_RECHECK = 120,        -- detik sebelum posisi pertahanan yang ditolak dicoba lagi
  REFINERY_BEFORE_CPP = 4,  -- + semua Mine level maks
  -- dipasang lebih awal dari tahapnya begitu penduduk >= pop, sebanyak n (Barracks: capture tengah; LMF: produksi)
  EARLY = { Barracks = { pop = 25000, n = 1 }, LargeMilitaryFactory = { pop = 25000, n = 1 } },
  CPP_STARTER = 3,          -- CPP sebelum 4 Refinery (begitu semua Mine maks), supaya Refinery dapat listrik
  CPP_EARLY = 0.5,          -- bagian CPP blueprint yang langsung dibangun begitu syarat terpenuhi
  CPP_STAGE_MAX = 9,        -- lahan CPP tahap >= 10 masih ditempati gedung sementara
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
  if type(d) == "table" then state.rot, state.mirror, state.flip, state.temp = tonumber(d.rot), d.mirror == true, d.flip == true, d.temp end
  if type(d) == "table" then state.auto, state.known, state.light = d.auto == true, tonumber(d.known), d.light == true end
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
            rot = m:GetAttribute("RoadRotationDegrees"), model = m, t = t,
            ready = m:GetAttribute("UnderConstruction") ~= true and m:GetAttribute("Destroyed") ~= true })
        end
      end
    end
  end
end
local function standing(t, u, v, tol)
  local grid = own[t]
  if not grid then return false end
  tol = tol or K.MATCH
  local cx, cz = math.floor(u / 8), math.floor(v / 8)
  for dx = -2, 2 do
    for dz = -2, 2 do
      for _, p in ipairs(grid[(cx + dx) .. ":" .. (cz + dz)] or {}) do
        if math.abs(p.u - u) <= tol and math.abs(p.v - v) <= tol then
          p.matched = true   -- gedung ini bagian blueprint (yang tidak cocok = gedung sementara Fase 0)
          return true
        end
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

-- MODEL CONTOH (template) sebuah jenis gedung. Game mencarinya di WORKSPACE (RoadPlacement.findBestTemplate), dikirim
-- server setelah RequestTemplate; PlacedDetail hanya berisi jenis yang sudah berdiri di server. Urutan: PlacedDetail,
-- workspace, lalu gedung sejenis milik siapa pun yang sudah berdiri (putarannya dibalik dulu). Datanya disimpan karena
-- model di workspace bisa hilang lagi. Yang tidak ketemu tidak dicari ulang selama TPL_RETRY (pencarian menahan loop).
K.tpl, K.tplMiss, K.TPL_WAIT, K.TPL_RETRY = {}, {}, 8, 30
function K.findTemplate(t)
  local folder = RS:FindFirstChild("PlacedDetail")
  local m = folder and folder:FindFirstChild(t)
  if m and m:IsA("Model") and m:FindFirstChildWhichIsA("BasePart", true) then return m, 0, "PlacedDetail" end
  for _, top in ipairs(workspace:GetChildren()) do
    if top ~= Placed and top ~= workspace.Terrain and top.Name ~= "BCBlueprintPreview" then
      local c = top.Name == t and top or top:FindFirstChild(t, true)
      if c and c:IsA("Model") and c:GetAttribute("PlacementId") == nil and c:FindFirstChildWhichIsA("BasePart", true) then
        return c, 0, "workspace"
      end
    end
  end
  for _, p in ipairs(Placed:GetChildren()) do
    if p:GetAttribute("RoadTemplateName") == t and p:IsA("Model") and p:GetAttribute("UnderConstruction") ~= true
      and p:GetAttribute("Destroyed") ~= true and p:FindFirstChildWhichIsA("BasePart", true) then
      return p, tonumber(p:GetAttribute("RoadRotationDegrees")) or 0, "gedung berdiri"
    end
  end
end
function K.template(t)
  if K.tpl[t] then return K.tpl[t] end
  if os.clock() - (K.tplMiss[t] or -math.huge) < K.TPL_RETRY then return nil end
  local m, r, src = K.findTemplate(t)
  if not m then
    local rem = RS:FindFirstChild("BuildTemplateInterestRemotes")
    rem = rem and rem:FindFirstChild("RequestTemplate")
    if rem then pcall(rem.FireServer, rem, t) end
    local t0, old = os.clock(), st.status
    st.status = "Memuat model " .. t .. "..."
    while not m and os.clock() - t0 < K.TPL_WAIT and current() do
      task.wait(0.5)
      m, r, src = K.findTemplate(t)
    end
    st.status = old
  end
  if not m then
    K.tplMiss[t] = os.clock()
    note("model %s belum dikirim server, dicoba lagi %d detik lagi", t, K.TPL_RETRY)
    return nil
  end
  local undo = CFrame.Angles(0, -math.rad(r), 0)
  local ok, d = pcall(function()
    local cf, size = m:GetBoundingBox()
    return { pivot = undo * m:GetPivot().Rotation, bb = undo * cf.Rotation, size = size, ext = m:GetExtentsSize(), src = src }
  end)
  if not ok then K.tplMiss[t] = os.clock() note("model %s gagal dibaca: %s", t, tostring(d)) return nil end
  K.tpl[t] = d
  if src ~= "PlacedDetail" then note("model %s dari %s, ukuran %.1fx%.1f", t, src, d.size.X, d.size.Z) end
  return d
end

-- Desalination: game meminta titik ANCHOR (tapak 7x34 yang harus di dalam plot), model digeser -plotAnchorOffset dari situ.
-- Sudut dipilih supaya model menjulur ke arah laut, memperhitungkan putaran bawaan template.
local function anchorOf(b)
  local u, v = transform(math.floor(b.u + 0.5), 596.5)
  local su, sv = transform(math.floor(b.u + 0.5), 606.5)
  local sea = Vector3.new(su - u, 0, sv - v).Unit
  local c = Catalog.GetItemByTemplateName(b.t)
  local tpl = K.template(b.t)
  local base = tpl and tpl.pivot or CFrame.new()
  local best, bestDot = 0, -math.huge
  for _, r in ipairs({ 0, 90, 180, 270 }) do
    local dir = (CFrame.Angles(0, math.rad(r), 0) * base):VectorToWorldSpace(-c.plotAnchorOffset)
    local dot = plot.CFrame:VectorToObjectSpace(dir):Dot(sea)
    if dot > bestDot then best, bestDot = r, dot end
  end
  local w, d = 7, 34
  if math.abs(sea.Z) > 0.5 then w, d = 34, 7 end
  return u, v, w, d, best
end
-- Port & drydock: yang dikirim bukan titik tengah model, tapi titik di darat sejauh ini dari tepi laut. Diukur dari
-- port pemain lain yang sudah berdiri (30 Nov): badan modelnya sendiri cuma 0,5-1 stud di darat, jadi lahan di
-- belakangnya tetap boleh diisi gedung.
local PORT_INSET = { MediumPort = 25, SmallPort = 24.5, ["Shipyard Drydock"] = 13.5 }
-- rotasi port dari fungsi game sendiri (CoastSnap); nil = template belum termuat, jangan ditebak
local function portRotation(t, u, v)
  local c = Catalog.GetItemByTemplateName(t)
  local tpl = K.template(t)
  if not (c and tpl) then return nil end
  -- CoastSnap hanya memanggil GetPivot() pada model, jadi cukup diberi putaran dasarnya
  local ok, pos, rot = pcall(PlotUtil.CoastSnap, plot, toWorld(u, v), c.plotAnchorFootprint, { GetPivot = function() return tpl.pivot end })
  rot = ok and tonumber(rot) or nil
  if not rot then
    if not K.tplMiss["rot" .. t] then K.tplMiss["rot" .. t] = true note("CoastSnap %s gagal: %s", t, tostring(pos)) end
    return nil
  end
  -- pemeriksaan sendiri: badan model (arah -plotAnchorOffset) harus menjulur ke laut, jangan sampai terbalik
  local out = (CFrame.Angles(0, math.rad(rot), 0) * tpl.pivot):VectorToWorldSpace(-c.plotAnchorOffset)
  local s1, s2 = toWorld(transform(300, K.PLOT)), toWorld(transform(300, 0))
  local dot = out.Unit:Dot((s1 - s2).Unit)
  if not K.tplMiss["dir" .. t] then
    K.tplMiss["dir" .. t] = true
    note("%s rotasi %d, arah ke laut %.2f (1 = tepat)", t, rot, dot)
  end
  return dot > 0.9 and rot or nil
end

local items, roads, stageTotal, previewList = {}, {}, {}, {}
local function buildLists()
  items, roads, stageTotal, previewList = {}, {}, {}, {}
  K.defense, K.pockets = {}, {}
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
    -- pertahanan: hanya kantong yang jenis gedungnya jelas. Kantong missile (t kosong) tidak disentuh.
    if b.stage == 13 then K.pockets[#K.pockets + 1] = { u = pu, v = pv, w = w, d = d } end
    if not misfit and b.stage == 13 and b.t ~= "" then
      K.defense[#K.defense + 1] = { t = b.t, u = pu, v = pv, w = w, d = d, r = transformRot(b.r), nextTry = 0 }
    end
    if not misfit and not b.pocket and b.t ~= "" and not K.SKIP_STAGES[b.stage] then
      local u, v = transform(b.u, b.v)
      local r = transformRot(b.r)
      local port = PORT_INSET[b.t]
      if port then u, v = transform(b.u, K.PLOT - port) end
      if b.t == "WaterDesalinationPlant" then u, v, w, d, r = anchorOf(b) end
      -- gedung pantai (sebagian di laut) digeser game saat ditempel ke pantai -> dicocokkan lebih longgar
      local coast = (tonumber(b.v) or 0) + (tonumber(b.d) or 0) / 2 > 600.5
      items[#items + 1] = { t = b.t, u = u, v = v, w = w, d = d, coast = coast and not port and b.t ~= "WaterDesalinationPlant", port = port ~= nil, r = r, stage = b.stage, tries = 0, nextTry = 0,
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
        if not it.done and not it.port and math.abs(it.u - ru) < it.w / 2 + 1 and math.abs(it.v - rv) < it.d / 2 + 1 then
          victims[#victims + 1] = model
          break
        end
      end
    end
  end
  if #victims == 0 then return 0 end
  if #victims > 150 then note("TIDAK menghapus %d jalan: terlalu banyak, cek PUTAR/CERMIN", #victims) return 0 end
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
local ORDER = { WaterDesalinationPlant = 1, Mine = 2, Oilpump = 3, SteelMill = 4, MediumRefinery = 5, CoalPowerPlant = 6 }
local function orderOf(t)
  if ORDER[t] then return ORDER[t] end
  local it = Catalog.GetItemByTemplateName(t)
  return (it and it.category == "Housing") and 9 or 7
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
-- ===== FASE 0: naik ke city level 5 dengan gedung SEMENTARA di lahan tahap akhir blueprint =====
-- Selama city level < 5: pembangkit & Water Tower dulu, lalu House sampai penghuni rumah 2.600 (syarat level 4),
-- lalu apartemen terbaik yang terbuka sampai 20.000 penduduk. Semua dipasang di lahan gedung blueprint tahap
-- >= TEMP_STAGE_MIN (dekat jalan blueprint, dirapatkan ke sisi lahan yang menghadap jalan).
-- Setelah level 5 dan penduduk dari gedung BLUEPRINT saja >= CLEAN_POP: semua gedung sementara dihapus.
local Avail = require(RS:WaitForChild("BuildAvailability"))
local P0 = {
  TEMP_STAGE_MIN = 10,
  HOUSE_TARGET = 2600,       -- penghuni rumah (syarat level 4 = 2.500)
  TARGET_POP = 20000,        -- syarat city level 5
  CLEAN_POP = 22000,         -- penduduk dari gedung blueprint sebelum gedung sementara dihapus
  POP_GROWTH = 1.2,          -- penduduk = kapasitas hunian x 1,2 (sama dengan blueprint)
  BATCH = 120,
  ENERGY_MARGIN = 40,
  GENERATORS = { "WindTurbine", "HauntedWindmill", "SolarPanel" },
  WATER = "Water Tower",
  PENDING = 90,              -- detik: gedung baru dianggap masih memakai jatah listrik
  MAX_GEN = 80,              -- pembangkit maksimal per putaran
}
local function stat(name)
  local ls = lp:FindFirstChild("leaderstats")
  local s = ls and ls:FindFirstChild(name)
  return s and tonumber(s.Value) or 0
end
local catCache = {}
local function cat(t)
  if catCache[t] == nil then catCache[t] = Catalog.GetItemByTemplateName(t) or false end
  return catCache[t] or nil
end
local function unlockedT(t)
  local it = cat(t)
  if not it or it.devOnly then return false end
  local ok, res = pcall(Avail.IsUnlocked, lp, it)
  return ok and res == true
end
local function ownCount(t)
  local n = 0
  for _, list in pairs(own[t] or {}) do n = n + #list end
  return n
end
local function canBuildT(t)
  if not unlockedT(t) then return false end
  local ok, lim = pcall(Catalog.GetPlacementLimit, cat(t), lp)
  return not (ok and lim) or ownCount(t) < lim
end
-- ukuran tapak dari placementFootprint atau model template game (diminta ke server kalau belum ada)
local footCache = {}
local function footprint(t)
  if footCache[t] then return footCache[t][1], footCache[t][2] end
  local it = cat(t)
  local fp = it and (it.placementFootprint or it.plotAnchorFootprint)
  if typeof(fp) == "Vector2" then
    footCache[t] = { math.ceil(fp.X), math.ceil(fp.Y) }
    return footCache[t][1], footCache[t][2]
  end
  local tpl = K.template(t)
  if not tpl then return nil end
  local size = tpl.ext
  footCache[t] = { math.max(1, math.floor(size.X + 0.7)), math.max(1, math.floor(size.Z + 0.7)) }
  return footCache[t][1], footCache[t][2]
end

-- sumber listrik & air milikku (dari gedung yang berdiri)
local function sources()
  local energy, water, global = {}, {}, false
  for t, grid in pairs(own) do
    local it = cat(t)
    if it then
      for _, list in pairs(grid) do
        for _, p in ipairs(list) do
          if (it.energySupply or 0) > 0 and it.energyRange then
            energy[#energy + 1] = { u = p.u, v = p.v, r = it.energyRange, ready = p.ready }
          end
          if it.waterGlobalSupply and p.ready then global = true end
          if (it.waterSupplyRange or 0) > 0 then
            water[#water + 1] = { u = p.u, v = p.v, r = it.waterSupplyRange, ready = p.ready }
          end
        end
      end
    end
  end
  return energy, water, global
end
-- jangkauan berbentuk kotak (range = setengah sisi), sisakan 5%
local function covered(list, u, v, needReady)
  for _, s in ipairs(list) do
    if (s.ready or not needReady) and math.abs(s.u - u) <= s.r * 0.95 and math.abs(s.v - v) <= s.r * 0.95 then return true end
  end
  return false
end

-- ===== lahan sementara =====
local lots, lotsKey = {}, nil
local function odd(x) return math.floor(x / 2) * 2 + 1 end
local function buildLots()
  local key = tostring(state.rot) .. tostring(state.mirror) .. #items
  if lotsKey == key then return end
  lotsKey, lots = key, {}
  local roadSet = {}
  for _, r in ipairs(roads) do roadSet[r.u .. ":" .. r.v] = true end
  local function roadAt(u, v) return roadSet[odd(u) .. ":" .. odd(v)] end
  for _, it in ipairs(items) do
    if it.stage >= P0.TEMP_STAGE_MIN and it.w and it.d and it.v + it.d / 2 <= 600 and it.v - it.d / 2 >= 0
      and it.u - it.w / 2 >= 0 and it.u + it.w / 2 <= 600 then
      local u0, u1, v0, v1 = it.u - it.w / 2, it.u + it.w / 2, it.v - it.d / 2, it.v + it.d / 2
      -- sisi lahan yang menghadap jalan (dicek 2 stud di luar tepi, di 3 titik)
      local side
      for _, s in ipairs({
        { "top", function(f) return u0 + it.w * f, v0 - 2 end }, { "bottom", function(f) return u0 + it.w * f, v1 + 2 end },
        { "left", function(f) return u0 - 2, v0 + it.d * f end }, { "right", function(f) return u1 + 2, v0 + it.d * f end },
      }) do
        for _, f in ipairs({ 0.15, 0.5, 0.85 }) do
          if not side and roadAt(s[2](f)) then side = s[1] end
        end
      end
      if side then lots[#lots + 1] = { u0 = u0, u1 = u1, v0 = v0, v1 = v1, side = side, item = it } end
    end
  end
  note("fase 0: %d lahan sementara (gedung tahap >= %d)", #lots, P0.TEMP_STAGE_MIN)
end
-- posisi (titik tengah) untuk tapak tw x td di dalam lahan, rapat ke sisi jalan, jarak 1 stud antar-gedung
local function lotPositions(lot, tw, td)
  local along = (lot.side == "top" or lot.side == "bottom") and (lot.u1 - lot.u0) or (lot.v1 - lot.v0)
  local depth = (lot.side == "top" or lot.side == "bottom") and (lot.v1 - lot.v0) or (lot.u1 - lot.u0)
  local a, b = tw, td                         -- a = sepanjang sisi jalan, b = ke dalam
  if lot.side == "left" or lot.side == "right" then a, b = td, tw end
  if a > along - 0.4 or b > depth - 0.4 then return {} end
  local out = {}
  local nA = math.floor((along + 1) / (a + 1))
  local nB = math.max(1, math.min(math.floor((depth + 1) / (b + 1)), math.floor(2 / (b + 1)) + 1))
  for i = 0, nA - 1 do
    for j = 0, nB - 1 do
      local s = 0.2 + i * (a + 1) + a / 2      -- jarak dari awal sisi
      local q = 0.2 + j * (b + 1) + b / 2      -- jarak dari tepi jalan ke dalam
      local u, v
      if lot.side == "top" then u, v = lot.u0 + s, lot.v0 + q
      elseif lot.side == "bottom" then u, v = lot.u0 + s, lot.v1 - q
      elseif lot.side == "left" then u, v = lot.u0 + q, lot.v0 + s
      else u, v = lot.u1 - q, lot.v0 + s end
      out[#out + 1] = { u = u, v = v }
    end
  end
  return out
end

local function houseResidents()
  local n = tonumber(lp:GetAttribute("HouseResidents")) or 0
  local planned = 0
  for t in pairs(own) do
    local it = cat(t)
    if it and it.category == "Housing" and it.subcategory == "Residential" then
      planned = planned + ownCount(t) * (it.effects and it.effects.population or 0)
    end
  end
  return math.max(n, planned)
end

-- ===== ANTREAN KETAT: tidak ada pekerjaan baru sebelum semua yang dikirim benar-benar berdiri =====
-- 2 percobaan pertama dikirim borongan; sisanya yang belum berdiri dikirim SATU PER SATU supaya alasan
-- penolakan server jelas milik gedung itu (jawaban borongan hanya memuat satu alasan untuk semuanya).
local Q = { jobs = {}, bad = {}, VERIFY = 6, SINGLES = 8, TEMP_TRIES = 5, response = nil }
local function jobKey(t, u, v) return ("%s@%.1f:%.1f"):format(t, u, v) end
Q.defDiag = {}
function Q.add(kind, t, u, v, r, tol, w, d)
  Q.jobs[#Q.jobs + 1] = { kind = kind, t = t, u = u, v = v, r = r or 0, w = w, d = d, tol = tol or K.MATCH, tries = 0, nextTry = 0 }
end
-- Tapak nyata di plot (lebar u, dalam v) untuk putaran r. Game memutar gedung di ATAS putaran bawaan template
-- (RoadPlacement: Angles(r) * template:GetPivot().Rotation), jadi r = 0 belum tentu menghasilkan tapak X x Z.
function Q.extents(t, r)
  local tpl = K.template(t)
  if not tpl then return nil end
  local base, size = tpl.bb, tpl.size
  local c = cat(t)
  if c and c.worldAlignedRotation then base = tpl.pivot:Inverse() * base end
  local rel = plot.CFrame.Rotation:Inverse() * CFrame.Angles(0, math.rad(r), 0) * base
  local x, y, z = rel.XVector, rel.YVector, rel.ZVector
  return math.abs(x.X) * size.X + math.abs(y.X) * size.Y + math.abs(z.X) * size.Z,
    math.abs(x.Z) * size.X + math.abs(y.Z) * size.Y + math.abs(z.Z) * size.Z
end
-- putaran yang tapaknya cocok dengan w x d blueprint; nil = template belum termuat atau ukuran tidak cocok
Q.fitSeen = {}
function Q.fitRot(t, w, d, r, tol)
  for _, add in ipairs({ 0, 180, 90, 270 }) do
    local try = (r + add) % 360
    local ok, ew, ed = pcall(Q.extents, t, try)
    if ok and ew and math.abs(ew - w) <= (tol or 1) and math.abs(ed - d) <= (tol or 1) then
      local key = t .. ":" .. r
      if add ~= 0 and not Q.fitSeen[key] then
        Q.fitSeen[key] = true
        note("putaran %s dikoreksi %d -> %d supaya tapaknya %.0fx%.0f", t, r, try, w, d)
      end
      return try
    end
  end
  local ok, ew, ed = pcall(Q.extents, t, r)
  if not Q.fitSeen[t] then
    Q.fitSeen[t] = true
    note("tapak %s tidak cocok: blueprint %.1fx%.1f, model %s", t, w, d,
      ok and ew and ("%.1fx%.1f"):format(ew, ed) or "belum termuat")
  end
  return nil
end
-- apa yang menempati lahan gedung blueprint ini? Dicatat ke log; gedung SEMENTARA yang tercatat dihapus, lainnya tidak.
function Q.blockers(j)
  if not (j.w and j.d) then return end
  local params = OverlapParams.new()
  params.FilterType = Enum.RaycastFilterType.Include
  params.FilterDescendantsInstances = { Placed }
  local okE, ew, ed = pcall(Q.extents, j.t, j.r)
  local ok, parts = pcall(workspace.GetPartBoundsInBox, workspace, CFrame.new(toWorld(j.u, j.v)) * plot.CFrame.Rotation,
    Vector3.new((okE and ew or j.w) - 0.25, 120, (okE and ed or j.d) - 0.25), params)
  local seen, names, victims = {}, {}, {}
  for _, part in ipairs(ok and parts or {}) do
    local m = part
    while m and m.Parent ~= Placed do m = m.Parent end
    if m and not seen[m] then
      seen[m] = true
      local t = tostring(m:GetAttribute("RoadTemplateName"))
      local mu, mv = toLocal(Vector3.new(tonumber(m:GetAttribute("RoadGridX")) or 0, 0, tonumber(m:GetAttribute("RoadGridZ")) or 0))
      local mine, isTemp = m:GetAttribute("PlacementOwnerUserId") == lp.UserId, false
      for _, rec in pairs(state.temp) do
        if rec.t == t and math.abs(rec.u - mu) < 0.6 and math.abs(rec.v - mv) < 0.6 then isTemp = true end
      end
      if mine and isTemp then victims[#victims + 1] = m end
      if #names < 6 then names[#names + 1] = ("%s@%.1f,%.1f%s"):format(t, mu, mv, mine and (isTemp and " (sementara)" or "") or " (bukan milikmu)") end
    end
  end
  note("penghalang %s (%.1f,%.1f) r%d tapak %s: %s", j.t, j.u, j.v, j.r, okE and ew and ("%.1fx%.1f"):format(ew, ed) or "?",
    #names > 0 and table.concat(names, ", ") or "tidak ada model di lahan itu")
  local remote = Remotes:FindFirstChild("DeleteSelection")
  if #victims > 0 and #victims <= 40 and remote then
    note("hapus %d gedung sementara yang menghalangi", #victims)
    pcall(remote.FireServer, remote, victims)
  end
end
function Q.count(kind)
  local n = 0
  for _, j in ipairs(Q.jobs) do if j.kind == kind then n = n + 1 end end
  return n
end
-- kirim lalu tunggu jawaban RoadPlaced (maks 3 detik)
function Q.send(list)
  Q.response = nil
  local entries = {}
  for _, j in ipairs(list) do
    entries[#entries + 1] = { t = j.t, p = toWorld(j.u, j.v), r = j.r }
    j.tries = j.tries + 1
    -- dicatat SEBELUM dikirim: kalau putus di tengah jalan, gedung sementara ini tetap bisa dihapus nanti
    if j.kind == "temp" and Q.placedTemp then Q.placedTemp(j) end
  end
  if Q.saveNow then Q.saveNow() end
  if not pcall(PlaceBatch.FireServer, PlaceBatch, entries) then return end
  local t0 = os.clock()
  while not Q.response and os.clock() - t0 < 3 do task.wait(0.05) end
  local res = Q.response
  for _, j in ipairs(list) do
    j.nextTry = os.clock() + Q.VERIFY
    j.reason = res and ((res.reason ~= "" and res.reason) or (res.ok == false and "ditolak tanpa alasan") or j.reason)
      or "server tidak menjawab"
  end
  if res and res.reason ~= "" then
    if #list > 1 then note("server: %s", res.reason)
    elseif list[1].tries <= 2 then note("server: %s (%s %.1f,%.1f percobaan %d)", res.reason, list[1].t, list[1].u, list[1].v, list[1].tries) end
  end
end
-- satu langkah; true = antrean bersih (boleh lanjut)
function Q.step()
  local keep = {}
  for _, j in ipairs(Q.jobs) do
    if not standing(j.t, j.u, j.v, j.tol) then
      local why = tostring(j.reason or ""):lower()
      -- gedung SEMENTARA yang posisinya mustahil: tandai buruk, nanti dicari posisi lain (jumlahnya tetap dikejar)
      local hopeless = why:find("occupied") or why:find("outside your plot") or why:find("road") or why:find("unlock this land")
      if j.kind == "temp" and j.tries >= Q.TEMP_TRIES and os.clock() >= j.nextTry and hopeless then
        Q.bad[jobKey(j.t, j.u, j.v)] = true
        note("posisi sementara %s (%.0f,%.0f) diganti: %s", j.t, j.u, j.v, tostring(j.reason))
      elseif j.kind == "def" and j.tries >= Q.TEMP_TRIES and os.clock() >= j.nextTry then
        -- pertahanan = pekerjaan terakhir: dilepas dari antrean supaya jenis lain tetap jalan, dicoba lagi nanti
        if j.item then j.item.nextTry = os.clock() + K.DEF_RECHECK end
        note("pertahanan %s (%.1f,%.1f) ditunda: %s", j.t, j.u, j.v, tostring(j.reason))
      elseif j.tries >= 3 and (why:find("need %d") or why:find("worker") or why:find("energy") or why:find("water") or why:find("steel")
        or why:find("money") or why:find("city level")) then
        -- bukan posisinya yang salah, tapi PRASYARAT-nya. Dikembalikan ke daftar (bukan dilewati): prasyarat dikerjakan
        -- dulu, lalu gedung ini dikirim lagi. Kalau ditahan di antrean, house yang memberi pekerja ikut macet.
        note("prasyarat kurang untuk %s: %s", j.t, tostring(j.reason))
      else
        keep[#keep + 1] = j
      end
    elseif j.kind == "temp" then
      Q.placedTemp(j)
    end
  end
  Q.jobs = keep
  if #keep == 0 then return true end
  local batch, singles = {}, {}
  for _, j in ipairs(keep) do
    if os.clock() >= j.nextTry then
      if j.tries < 2 and #batch < K.BATCH then batch[#batch + 1] = j
      elseif j.tries >= 2 and #singles < Q.SINGLES then singles[#singles + 1] = j end
    end
  end
  for i = 1, #batch, K.SEND_LIMIT do
    if not (current() and running) then return false end
    local chunk = {}
    for k = i, math.min(i + K.SEND_LIMIT - 1, #batch) do chunk[#chunk + 1] = batch[k] end
    Q.send(chunk)
  end
  for _, j in ipairs(singles) do
    if not (current() and running) then return false end
    -- pertahanan yang ditolak: coba titik calon berikutnya (lihat Q.defSpots)
    if j.kind == "def" and j.cands and #j.cands > 1 and j.tries >= 2 then
      local c = j.cands[(j.tries - 1) % #j.cands + 1]
      j.u, j.v = c.u, c.v
    end
    Q.send({ j })
    if j.tries == 3 or j.tries % 10 == 0 then
      note("BELUM BERDIRI %s (%.1f,%.1f) percobaan %d: %s", j.t, j.u, j.v, j.tries, tostring(j.reason or "diterima server, model belum muncul"))
      if j.kind ~= "temp" and tostring(j.reason):lower():find("occupied") and (j.kind == "bp" or not Q.defDiag[j.t]) then
        if j.kind == "def" then Q.defDiag[j.t] = true end   -- cukup satu contoh per jenis di log
        pcall(Q.blockers, j)
      end
    end
  end
  -- yang paling lama macet dipindah ke belakang supaya semua kebagian giliran
  table.sort(Q.jobs, function(a, b) return a.tries < b.tries end)
  return false
end
function Q.summary()
  if #Q.jobs == 0 then return "" end
  local reasons = {}
  for _, j in ipairs(Q.jobs) do
    local k = j.t .. ": " .. tostring(j.reason or "menunggu berdiri")
    reasons[k] = (reasons[k] or 0) + 1
  end
  local best, n = "", 0
  for k, c in pairs(reasons) do if c > n then best, n = k, c end end
  return ("Antrean %d belum berdiri (%dx %s)"):format(#Q.jobs, n, best)
end

-- ===== gedung sementara: dicatat ke file supaya HANYA itu yang dihapus nanti =====
state.temp = type(state.temp) == "table" and state.temp or {}
local tempDirty = false
function Q.placedTemp(j)
  state.temp[jobKey(j.t, j.u, j.v)] = { t = j.t, u = j.u, v = j.v }
  tempDirty = true
end

function Q.saveNow() if tempDirty then tempDirty = false saveState() end end

-- snap game: pusat tapak ganjil di .5, genap di bilangan bulat (dari pojok plot)
local function snapAxis(x, size, fixed)
  local off = fixed or ((math.floor(size + 0.5) % 2 == 1) and 0.5 or 0)
  return math.floor(x - off + 0.5) + off
end
-- tapak bertumpuk dengan gedung milikku / antrean? (ukuran diambil dari katalog / model)
local function sizeOf(t, r)
  local w, d = footprint(t)
  w, d = w or 2, d or 2
  if math.floor((tonumber(r) or 0) / 90 + 0.5) % 2 == 1 then w, d = d, w end
  return w, d
end
-- ukuran PERSIS (tanpa pembulatan ke atas) untuk cek kantong: sizeOf membulatkan 1,78 -> 2 dan 19,8 -> 20, sehingga
-- kantong yang pas dikira terisi
Q.exactCache = {}
function Q.exact(t, r)
  local rot = math.floor((tonumber(r) or 0) / 90 + 0.5) * 90 % 360
  local key = t .. ":" .. rot
  local e = Q.exactCache[key]
  if not e then
    local ok, w, d = pcall(Q.extents, t, rot)
    if not (ok and w) then return sizeOf(t, r) end
    e = { w, d }
    Q.exactCache[key] = e
  end
  return e[1], e[2]
end
local function rectFree(u, v, w, d, tol)
  local measure = tol and Q.exact or sizeOf
  tol = tol or 0.05
  for _, grid in pairs(own) do
    for cx = math.floor((u - 24) / 8), math.floor((u + 24) / 8) do
      for cz = math.floor((v - 24) / 8), math.floor((v + 24) / 8) do
        for _, p in ipairs(grid[cx .. ":" .. cz] or {}) do
          local pw, pd = measure(p.t, p.rot)
          -- port & drydock: plotAnchorFootprint (48 stud) bukan tapak nyata, badannya cuma 0,5-1 stud di darat
          if PORT_INSET[p.t] then pw, pd = -w - 1, -d - 1 end
          if math.abs(p.u - u) < (w + pw) / 2 - tol and math.abs(p.v - v) < (d + pd) / 2 - tol then return false end
        end
      end
    end
  end
  for _, j in ipairs(Q.jobs) do
    local pw, pd = measure(j.t, j.r)
    if math.abs(j.u - u) < (w + pw) / 2 - tol and math.abs(j.v - v) < (d + pd) / 2 - tol then return false end
  end
  return true
end
-- posisi kosong untuk t di sebuah lahan: dirapatkan ke sisi jalan, di-snap, per POSISI (lahan terisi sebagian tetap dipakai)
local function freePositions(lot, t)
  local tw, td = footprint(t)
  if not tw then return {} end
  local c = cat(t)
  local fixed = c and typeof(c.gridOffset) == "Vector2" and c.gridOffset or nil
  local out = {}
  for _, pos in ipairs(lotPositions(lot, tw, td)) do
    local u, v = snapAxis(pos.u, tw, fixed and fixed.X), snapAxis(pos.v, td, fixed and fixed.Y)
    if u - tw / 2 >= lot.u0 - 0.6 and u + tw / 2 <= lot.u1 + 0.6 and v - td / 2 >= lot.v0 - 0.6 and v + td / 2 <= lot.v1 + 0.6
      and not Q.bad[jobKey(t, u, v)] and rectFree(u, v, tw, td) then
      out[#out + 1] = { u = u, v = v }
    end
  end
  return out
end

-- pasang sampai `count` layanan di posisi kosong terdekat ke (u,v)
local function placeService(t, u, v, count, anywhere)
  local c = cat(t)
  if not (c and canBuildT(t) and footprint(t)) then return 0 end
  local okL, lim = pcall(Catalog.GetPlacementLimit, c, lp)
  if okL and lim then
    local queued = 0
    for _, j in ipairs(Q.jobs) do if j.t == t then queued = queued + 1 end end
    count = math.min(count, lim - ownCount(t) - queued)
  end
  local sorted = {}
  for _, lot in ipairs(lots) do
    sorted[#sorted + 1] = { lot = lot, d = ((lot.u0 + lot.u1) / 2 - u) ^ 2 + ((lot.v0 + lot.v1) / 2 - v) ^ 2 }
  end
  table.sort(sorted, function(a, b) return a.d < b.d end)
  local n, range = 0, c.energyRange or c.waterSupplyRange or math.huge
  for _, s in ipairs(sorted) do
    if n >= count then break end
    -- di luar jangkauan tidak ada gunanya untuk titik (u,v) ini
    if not anywhere and math.sqrt(s.d) > range * 0.95 then break end
    for _, pos in ipairs(freePositions(s.lot, t)) do
      if n < count then
        Q.add("temp", t, pos.u, pos.v, 0)
        n = n + 1
      end
    end
  end
  if n > 0 then note("sementara: %d x %s dekat (%.0f, %.0f)", n, t, u, v) end
  return n
end
local function generatorsFor(u, v, needEnergy, anywhere)
  local total = 0
  for _, g in ipairs(P0.GENERATORS) do
    if needEnergy <= 0 then break end
    -- malam: panel surya tidak menghasilkan listrik, menambahnya percuma
    local night = cat(g) and cat(g).solarEnergy and game:GetService("Lighting"):GetAttribute("IsNight") == true
    if not night and canBuildT(g) then
      local supply = math.max(1, cat(g).energySupply or 1)
      local n = placeService(g, u, v, math.min(P0.MAX_GEN, math.ceil(needEnergy / supply)), anywhere)
      needEnergy, total = needEnergy - n * supply, total + n
    end
  end
  return total
end

-- calon hunian sementara, terbaik dulu
local function housingList(subcat, byEnergy)
  local list = {}
  for _, it in pairs(Catalog.Items) do
    if type(it) == "table" and it.category == "Housing" and it.subcategory == subcat and not it.devOnly
      and not it.hiddenFromBuildMenu and canBuildT(it.templateName) then
      local pop = it.effects and it.effects.population or 0
      if pop > 0 then
        list[#list + 1] = { t = it.templateName, pop = pop, score = byEnergy and pop / math.max(1, it.energyDemand or 1) or pop }
      end
    end
  end
  table.sort(list, function(a, b) if a.score ~= b.score then return a.score > b.score end return a.pop > b.pop end)
  return list
end

-- satu putaran Fase 0 (hanya dipanggil saat antrean bersih)
local function phase0()
  buildLots()
  local houseRes = houseResidents()
  local wantHouse = houseRes < P0.HOUSE_TARGET
  local energy, water, globalWater = sources()
  local energyLeft = stat("EnergyAvailable") - P0.ENERGY_MARGIN
  -- jatah listrik 4 Medium Refinery pertama (pembuka CPP) jangan dihabiskan hunian sementara
  energyLeft = energyLeft - 220 * math.max(0, K.REFINERY_BEFORE_CPP - countStanding("MediumRefinery"))
  -- warga belum terlayani: hitung jumlah Water Tower yang benar-benar kurang (200 warga per tower)
  local unsupported = tonumber(lp:GetAttribute("UnsupportedCitizens")) or 0
  if unsupported > 0 and lots[1] then
    local per = math.max(1, (cat(P0.WATER) and cat(P0.WATER).effects or {}).citizenSupport or 200)
    if placeService(P0.WATER, 300, 300, math.min(20, math.ceil(unsupported / per))) > 0 then return "Water Tower untuk warga" end
  end
  local cands = wantHouse and housingList("Residential", false) or {}
  if not wantHouse then cands = housingList("Apartments", true) end
  for i, c in ipairs(cands) do
    if i > 6 then break end
    local it = cat(c.t)
    local demand, placed, need = it.energyDemand or 0, 0, nil
    local budget = demand > 0 and math.floor(energyLeft / demand) or P0.BATCH
    if wantHouse then budget = math.min(budget, math.ceil((P0.HOUSE_TARGET - houseRes) / c.pop)) end
    local anyFree
    for _, lot in ipairs(lots) do
      if placed >= math.min(P0.BATCH, budget) and anyFree then break end
      for _, pos in ipairs(freePositions(lot, c.t)) do
        anyFree = anyFree or pos
        local needW = it.waterRequired and not globalWater and not covered(water, pos.u, pos.v, true)
        local needE = demand > 0 and not covered(energy, pos.u, pos.v, true)
        if needW or needE then
          need = need or { w = needW, e = needE, u = pos.u, v = pos.v }
        elseif placed < math.min(P0.BATCH, budget) then
          Q.add("temp", c.t, pos.u, pos.v, 0)
          placed = placed + 1
        end
      end
    end
    if placed > 0 then return ("%s x%d"):format(c.t, placed) end
    if anyFree then
      local p = need or anyFree
      local waterSoon = need and need.w and covered(water, p.u, p.v, false)
      local energySoon = need and need.e and covered(energy, p.u, p.v, false)
      if waterSoon or energySoon then return "menunggu air/listrik selesai dibangun" end
      local n = 0
      if need and need.w then n = n + placeService(P0.WATER, p.u, p.v, 1) end
      if demand > 0 and ((need and need.e) or budget <= 0) then
        n = n + generatorsFor(p.u, p.v, math.max(demand * 40 - math.max(0, energyLeft), demand))
      end
      if n > 0 then return ("menyiapkan air/listrik (%d)"):format(n) end
    end
  end
  return "tidak ada posisi/hunian yang bisa dipasang sekarang"
end

-- air & listrik (jangkauan DAN kapasitas) untuk gedung blueprint yang akan dikirim; true = harus menunggu dulu
local function prepareBlueprint(list)
  buildLots()
  local energy, water, globalWater = sources()
  local demand = 0
  for _, it in ipairs(list) do
    local c = cat(it.t)
    local needW = c and c.waterRequired and not globalWater and not covered(water, it.u, it.v, true)
    local needE = c and (c.energyDemand or 0) > 0 and not covered(energy, it.u, it.v, true)
    demand = demand + (c and c.energyDemand or 0)
    if needW and covered(water, it.u, it.v, false) or needE and covered(energy, it.u, it.v, false) then
      return true, "menunggu air/listrik selesai dibangun untuk " .. it.t
    end
    if needW or needE then
      local n = 0
      if needW then n = n + placeService(P0.WATER, it.u, it.v, 1) end
      if needE then n = n + generatorsFor(it.u, it.v, math.max(20, c.energyDemand)) end
      if n > 0 then return true, "menyiapkan air/listrik untuk " .. it.t end
      return true, ("%s (%.0f,%.0f) belum terjangkau %s dan tidak ada lahan sementara di dekatnya"):format(it.t, it.u, it.v,
        needW and "air" or "listrik")
    end
  end
  -- kapasitas: kirim hanya sebanyak listrik yang ada; yang tidak kebagian menunggu (tidak dilewati)
  local left, fit = stat("EnergyAvailable"), {}
  for _, it in ipairs(list) do
    local c = cat(it.t)
    local need = c and c.energyDemand or 0
    if need <= 0 or need <= left then fit[#fit + 1] = it left = left - need end
  end
  if #fit == #list then return false end
  if #fit > 0 then
    for i = #list, 1, -1 do list[i] = fit[i] end
    return false
  end
  local lack, building = (cat(list[1].t).energyDemand or 0) + P0.ENERGY_MARGIN - stat("EnergyAvailable"), 0
  for _, g in ipairs(P0.GENERATORS) do
    for _, l in pairs(own[g] or {}) do for _, p in ipairs(l) do
      if not p.ready then building = building + (cat(g).energySupply or 0) end
    end end
  end
  -- "terpakai" game dibatasi kapasitas: gedung yang belum kebagian listrik langsung menyedot pembangkit baru. Jadi
  -- kekurangan = kebutuhan SEMUA gedungku - kapasitas, bukan cuma selisih ke gedung berikutnya.
  local need, steelUse = 0, 0
  for t, grid in pairs(own) do
    local okD, per = pcall(Catalog.GetEnergyDemand, t, 0)
    need = need + ownCount(t) * (okD and tonumber(per) or 0)
    if t == "SteelMill" then
      for _, l in pairs(grid) do for _, p in ipairs(l) do
        local okS, up = pcall(Catalog.GetSteelUpgradeState, p.model:GetAttribute("SteelUpgradeLevel"))
        steelUse = steelUse + (okS and up.outputPerMinute or 100)
      end end
    end
  end
  lack = math.max(lack, need + (cat(list[1].t).energyDemand or 0) + P0.ENERGY_MARGIN - stat("EnergyCapacity"))
  local cpp, fueled = 0, 0
  for _, l in pairs(own.CoalPowerPlant or {}) do for _, p in ipairs(l) do
    cpp = cpp + 1
    if p.model:GetAttribute("CoalFuelAvailable") == true then fueled = fueled + 1 end
  end end
  if os.clock() - (Q.energyNote or -99) > 20 then
    Q.energyNote = os.clock()
    note("listrik: tersedia %d, kapasitas %d, terpakai %d | CPP %d (%d berbahan bakar) | Solar %d, Wind %d | malam %s | kebutuhan semua gedung %d, kurang %d, sedang dibangun %d | coal Steelworks %d/menit", stat("EnergyAvailable"),
      stat("EnergyCapacity"), stat("EnergyUsed"), cpp, fueled, ownCount("SolarPanel"), ownCount("WindTurbine"),
      tostring(game:GetService("Lighting"):GetAttribute("IsNight")), need, lack, building, steelUse)
  end
  if stat("CityLevel") < 5 and lack > building and generatorsFor(list[1].u, list[1].v, lack - building, true) > 0 then
    return true, "menambah listrik untuk " .. list[1].t, true
  end
  return true, ("%s menunggu listrik (kurang %d)"):format(list[1].t, math.max(0, lack)), true
end

local function blueprintPop()
  local n = 0
  for _, it in ipairs(items) do
    if it.done then
      local c = cat(it.t)
      n = n + (c and c.effects and c.effects.population or 0) * P0.POP_GROWTH
    end
  end
  return n
end
-- hapus HANYA gedung yang tercatat dipasang Fase 0 (posisi + jenis sama). Gedung lain milikmu tidak disentuh.
local lastClean = 0
local function cleanupTemp()
  if os.clock() - lastClean < 30 then return end
  lastClean = os.clock()
  local victims = {}
  for key, rec in pairs(state.temp) do
    local found
    for _, list in pairs(own[rec.t] or {}) do
      for _, p in ipairs(list) do
        if not p.matched and math.abs(p.u - rec.u) < 0.6 and math.abs(p.v - rec.v) < 0.6 then found = p end
      end
    end
    if found then victims[#victims + 1] = found.model else state.temp[key] = nil tempDirty = true end
  end
  local remote = Remotes:FindFirstChild("DeleteSelection")
  if #victims == 0 or not remote then return end
  for i = 1, #victims, 64 do
    local chunk = {}
    for k = i, math.min(i + 63, #victims) do chunk[#chunk + 1] = victims[k] end
    pcall(remote.FireServer, remote, chunk)
    task.wait(0.3)
  end
  note("hapus %d gedung sementara (penduduk blueprint %d)", #victims, blueprintPop())
end

-- upgrade Mine sampai maks begitu selesai dibangun (Oil Pump tidak punya upgrade di game)
local upgradeAt = {}
local function upgradeMines()
  local remotes = RS:FindFirstChild("MineRemotes")
  local remote = remotes and remotes:FindFirstChild("UpgradeMine")
  local total, maxed, sent = 0, 0, 0
  for _, list in pairs(own.Mine or {}) do
    for _, p in ipairs(list) do
      total = total + 1
      local lvl = tonumber(p.model:GetAttribute("MineUpgradeLevel")) or 0
      local max = tonumber(p.model:GetAttribute("MineMaxUpgradeLevel")) or 5
      if lvl >= max then maxed = maxed + 1
      elseif remote and p.ready and os.clock() - (upgradeAt[p.model] or -99) > 3 then
        upgradeAt[p.model] = os.clock()
        pcall(remote.FireServer, remote, p.model)
        sent = sent + 1
      end
    end
  end
  if sent > 0 then note("upgrade Mine: %d permintaan, %d/%d sudah maks", sent, maxed, total) end
  return maxed, total
end
-- gedung sementara dari versi sebelum ada catatan: diakui SEKALI, hanya jenis Fase 0 di lahan sementara
local function adoptTemp()
  if state.adopted then return end
  state.adopted = true
  buildLots()
  local n = 0
  for t, grid in pairs(own) do
    local c = cat(t)
    if t == "SolarPanel" or t == "Water Tower" or t == "WindTurbine" or t == "HauntedWindmill"
      or (c and c.category == "Housing" and c.subcategory == "Residential") then
      for _, list in pairs(grid) do
        for _, p in ipairs(list) do
          if not p.matched then
            for _, lot in ipairs(lots) do
              if p.u > lot.u0 and p.u < lot.u1 and p.v > lot.v0 and p.v < lot.v1 then
                Q.placedTemp({ t = t, u = p.u, v = p.v })
                n = n + 1
                break
              end
            end
          end
        end
      end
    end
  end
  tempDirty = true
  note("gedung sementara lama yang diakui: %d", n)
end

function Q.ownedModels()
  local n = 0
  for _, m in ipairs(Placed:GetChildren()) do
    if m:GetAttribute("PlacementOwnerUserId") == lp.UserId then n = n + 1 end
  end
  return n
end
-- Titik calon untuk satu kantong. Kantong di blueprint menempel persis ke jalan / gedung, sedangkan game membulatkan
-- posisi ke grid, jadi titik terdekat bisa menembus jalan (S-300: 278,28 -> 278,5 = 0,22 masuk jalan). Dipilih titik grid
-- terdekat yang tidak menembus apa pun melebihi kelonggaran game (0,25 / 2).
Q.DEF_TOL = 0.1255        -- batas game 0,125 + sedikit untuk galat angka pecahan (ada kantong tepat di batas)
function Q.roadClear(u, v, w, d)
  for x = math.floor(u - w / 2 - 1), math.ceil(u + w / 2 + 1) do
    for z = math.floor(v - d / 2 - 1), math.ceil(v + d / 2 + 1) do
      if roadHave[x .. ":" .. z] and math.abs(x - u) < w / 2 + 1 - Q.DEF_TOL and math.abs(z - v) < d / 2 + 1 - Q.DEF_TOL then
        return false
      end
    end
  end
  return true
end
function Q.defSpots(it)
  local list, out = {}, {}
  for du = -1, 1 do
    for dv = -1, 1 do list[#list + 1] = { u = it.su + du, v = it.sv + dv } end
  end
  table.sort(list, function(a, b)
    local da, db = (a.u - it.u) ^ 2 + (a.v - it.v) ^ 2, (b.u - it.u) ^ 2 + (b.v - it.v) ^ 2
    if math.abs(da - db) > 1e-6 then return da < db end
    if a.u ~= b.u then return a.u < b.u end
    return a.v < b.v
  end)
  for _, c in ipairs(list) do
    if math.abs(c.u - it.u) <= 1.25 and math.abs(c.v - it.v) <= 1.25 and Q.roadClear(c.u, c.v, it.w, it.d)
      and rectFree(c.u, c.v, it.w, it.d, Q.DEF_TOL) then
      out[#out + 1] = c
      if #out >= 4 then break end
    end
  end
  return out
end
-- MEMBERI TEMPAT untuk S-500 & Aquila (tetap di kantongnya, di antara apartemen). Celahnya 2 stud tapi game membulatkan
-- titiknya ke .5, jadi tepinya masuk 0,13 ke apartemen. Caranya, dari yang paling ringan:
--   1. geser SATU apartemen 1 stud ke celah sebelahnya (RelocateBuilding, sama dengan tool Move)
--   2. hapus Water Tower (bukan bagian blueprint, sisa Fase 0) yang menempati kantong
-- Gedung lain tidak pernah dihapus. Satu tindakan sekali jalan dan hasilnya diperiksa dulu sebelum lanjut.
Q.room = { op = nil, fails = 0, off = nil, moved = 0, deleted = 0 }
function Q.overlaps(u, v, w, d, skip)
  local out = {}
  for _, g in pairs(own) do
    for cx = math.floor((u - 24) / 8), math.floor((u + 24) / 8) do
      for cz = math.floor((v - 24) / 8), math.floor((v + 24) / 8) do
        for _, p in ipairs(g[cx .. ":" .. cz] or {}) do
          if p ~= skip then
            local pw, pd = Q.exact(p.t, p.rot)
            if PORT_INSET[p.t] then pw, pd = -w - 1, -d - 1 end
            if math.abs(p.u - u) < (w + pw) / 2 - Q.DEF_TOL and math.abs(p.v - v) < (d + pd) / 2 - Q.DEF_TOL then
              out[#out + 1] = { p = p, w = pw, d = pd }
            end
          end
        end
      end
    end
  end
  return out
end
-- apartemen harus tetap dekat jalan (batas game 4 stud dari tepi, disisakan)
function Q.nearRoad(u, v, w, d)
  for x = math.floor(u - w / 2 - 3), math.ceil(u + w / 2 + 3) do
    for z = math.floor(v - d / 2 - 3), math.ceil(v + d / 2 + 3) do
      if roadHave[x .. ":" .. z] then return true end
    end
  end
  return false
end
-- posisi baru untuk satu apartemen supaya tidak menyentuh (tu,tv,tw,td); nil = tidak ada
function Q.shiftFor(b, tu, tv, tw, td)
  local p, best = b.p, nil
  local home
  for _, it in ipairs(items) do
    if it.t == p.t and math.abs(it.u - p.u) <= K.MATCH and math.abs(it.v - p.v) <= K.MATCH then home = it break end
  end
  if not home then return nil end
  for _, s in ipairs({ { 0, 1 }, { 0, -1 }, { 1, 0 }, { -1, 0 } }) do
    local u, v = p.u + s[1], p.v + s[2]
    local clear = math.abs(u - tu) >= (b.w + tw) / 2 - Q.DEF_TOL or math.abs(v - tv) >= (b.d + td) / 2 - Q.DEF_TOL
    -- maksimal 1 stud dari posisi blueprint, supaya tetap dihitung bagian blueprint
    if clear and math.abs(u - home.u) <= 1.01 and math.abs(v - home.v) <= 1.01 and Q.roadClear(u, v, b.w, b.d)
      and Q.nearRoad(u, v, b.w, b.d) and #Q.overlaps(u, v, b.w, b.d, p) == 0 then
      local cost = 10
      for _, k in ipairs(K.pockets) do
        if math.abs(k.u - u) < (k.w + b.w) / 2 - Q.DEF_TOL and math.abs(k.v - v) < (k.d + b.d) / 2 - Q.DEF_TOL then cost = cost + 100 end
      end
      if not best or cost < best.cost then best = { u = u, v = v, cost = cost } end
    end
  end
  return best
end
-- rencana termurah untuk satu kantong
function Q.roomPlan(it)
  local best
  for du = -1, 1 do
    for dv = -1, 1 do
      local u, v = it.su + du, it.sv + dv
      if math.abs(u - it.u) <= 1.25 and math.abs(v - it.v) <= 1.25 and Q.roadClear(u, v, it.w, it.d) then
        local cost, acts, ok = math.abs(u - it.u) + math.abs(v - it.v), {}, true
        for _, b in ipairs(Q.overlaps(u, v, it.w, it.d)) do
          if b.p.t == "Water Tower" then
            cost = cost + 1000
            table.insert(acts, 1, { kind = "hapus", p = b.p })
          else
            local s = b.p.t == "Slim Apartment Tower" and Q.shiftFor(b, u, v, it.w, it.d) or nil
            if not s then ok = false break end
            cost = cost + s.cost
            acts[#acts + 1] = { kind = "geser", p = b.p, u = s.u, v = s.v }
          end
        end
        if ok and #acts > 0 and (not best or cost < best.cost) then best = { cost = cost, acts = acts } end
      end
    end
  end
  return best
end
-- periksa tindakan terakhir; true = boleh melakukan tindakan baru
function Q.roomReady()
  local op = Q.room.op
  if not op then return true end
  local done
  if op.kind == "hapus" then done = op.model.Parent ~= Placed
  else
    local gx, gz = tonumber(op.model:GetAttribute("RoadGridX")), tonumber(op.model:GetAttribute("RoadGridZ"))
    if gx and gz then
      local u, v = toLocal(Vector3.new(gx, 0, gz))
      done = math.abs(u - op.u) < 0.1 and math.abs(v - op.v) < 0.1
      if not done and (math.abs(u - op.u0) > 0.1 or math.abs(v - op.v0) > 0.1) then
        Q.room.off = ("apartemen pindah ke titik yang salah (%.1f,%.1f), diminta (%.1f,%.1f)"):format(u, v, op.u, op.v)
        note("geser dihentikan: %s", Q.room.off)
        Q.room.op = nil
        return false
      end
    end
  end
  if done then
    Q.room.fails, Q.room.op = 0, nil
    if op.kind == "hapus" then Q.room.deleted = Q.room.deleted + 1 else Q.room.moved = Q.room.moved + 1 end
    return true
  end
  if os.clock() - op.at < 8 then return false end
  Q.room.op = nil
  Q.room.fails = Q.room.fails + 1
  op.item.nextTry = os.clock() + K.DEF_RECHECK
  note("%s %s untuk %s tidak berhasil%s", op.kind, op.p.t, op.item.t, Q.response and Q.response.reason ~= "" and (": " .. Q.response.reason) or "")
  if Q.room.fails >= 3 then
    Q.room.off = "3 kali berturut-turut ditolak server"
    note("geser dihentikan: %s", Q.room.off)
  end
  return false
end
-- true = sedang mengerjakan tindakan (tunggu putaran berikutnya)
function Q.makeRoom(it)
  if Q.room.off then return false end
  if Q.room.op then return true end
  if lp:GetAttribute("PvpEnabled") == true then
    Q.room.why = "matikan PVP dulu supaya apartemen bisa digeser"
    return false
  end
  local plan = Q.roomPlan(it)
  if not plan then
    it.nextTry = os.clock() + K.DEF_RECHECK
    local list = {}
    for _, b in ipairs(Q.overlaps(it.su, it.sv, it.w, it.d)) do list[#list + 1] = ("%s@%.1f,%.1f"):format(b.p.t, b.p.u, b.p.v) end
    if not it.told then it.told = true note("%s (%.1f,%.1f) tidak bisa diberi tempat tanpa menghapus: %s", it.t, it.su, it.sv, table.concat(list, ", ")) end
    return false
  end
  local a = plan.acts[1]
  local remote = Remotes:FindFirstChild(a.kind == "hapus" and "DeleteSelection" or "RelocateBuilding")
  if not remote then Q.room.off = "remote Move / Delete tidak ada" note("geser dihentikan: %s", Q.room.off) return false end
  if a.kind == "hapus" and (tonumber(lp:GetAttribute("UnsupportedCitizens")) or 0) > 0 then
    Q.room.why = "Water Tower tidak dihapus: ada warga yang belum terlayani"
    return false
  end
  Q.response = nil
  Q.room.op = { kind = a.kind, p = a.p, model = a.p.model, u = a.u, v = a.v, u0 = a.p.u, v0 = a.p.v, at = os.clock(), item = it }
  if a.kind == "hapus" then
    note("hapus Water Tower (%.1f,%.1f) dari kantong %s", a.p.u, a.p.v, it.t)
    pcall(remote.FireServer, remote, { a.p.model })
  else
    local w = toWorld(a.u, a.v)
    local y = a.p.pivot and a.p.pivot.Y or w.Y
    note("geser %s (%.1f,%.1f) -> (%.1f,%.1f) untuk %s", a.p.t, a.p.u, a.p.v, a.u, a.v, it.t)
    pcall(remote.FireServer, remote, a.p.model, Vector3.new(w.X, y, w.Z), tonumber(a.p.rot) or 0)
  end
  return true
end
-- PERTAHANAN YANG SALAH TITIK (mis. kantongnya dipindah di blueprint baru, atau dipasang manual di tempat lain):
-- dipindah dulu ke kantong kosong sejenis (RelocateBuilding); kalau server tidak memindahkannya, dihapus lalu dipasang
-- ulang oleh alur biasa. Hanya kalau masih ada kantong sejenis yang kosong DAN amunisi + uang untuk memasang ulang ada,
-- jadi tambahan milik user di luar blueprint tidak disentuh. Satu per satu, hasilnya diperiksa.
Q.fix = { op = nil, moveFails = 0, deleted = 0, off = nil, why = nil, WAIT = 8, MAX_DELETE = 40 }
function Q.fixPair()
  for _, it in ipairs(K.defense) do
    local c = not it.done and cat(it.t) or nil
    local dep = c and c.deploymentStock
    if c and unlockedT(it.t) and os.clock() >= (it.fixAt or 0) and stat("Money") >= (c.cost or 0)
      and (not dep or (tonumber(lp:GetAttribute(dep.totalAttribute)) or 0) >= dep.amount) then
      for _, list in pairs(own[it.t] or {}) do
        for _, p in ipairs(list) do
          -- p.matched = sudah dihitung sebagai gedung blueprint (mis. 4 radar tahap 12), bukan salah titik
          local atPocket = not p.ready or p.matched
          for _, k in ipairs(K.defense) do
            if k.t == it.t and math.abs(k.u - p.u) <= 1.3 and math.abs(k.v - p.v) <= 1.3 then atPocket = true break end
          end
          if not atPocket then
            local spot = Q.defSpots(it)[1]
            if not spot and Q.roadClear(it.su, it.sv, it.w, it.d) and #Q.overlaps(it.su, it.sv, it.w, it.d, p) == 0 then
              spot = { u = it.su, v = it.sv }      -- kantongnya hanya terhalang gedung yang salah titik itu sendiri
            end
            if spot then return it, p, spot end
          end
        end
      end
    end
  end
end
function Q.fixDelete(op)
  if Q.fix.deleted >= Q.fix.MAX_DELETE then
    Q.fix.off = "sudah menghapus " .. Q.fix.deleted .. ", berhenti supaya aman"
    note("%s", Q.fix.off)
    Q.fix.op = nil
    return
  end
  local remote = Remotes:FindFirstChild("DeleteSelection")
  if not remote then Q.fix.off = "remote Delete tidak ada" Q.fix.op = nil return end
  note("hapus %s (%.1f,%.1f), dipasang ulang di (%.1f,%.1f)", op.t, op.u0, op.v0, op.u, op.v)
  op.kind, op.at = "hapus", os.clock()
  pcall(remote.FireServer, remote, { op.model })
end
-- true = sedang memindah / menghapus, jangan kirim yang lain dulu
function Q.fixStep()
  Q.fix.why = nil
  if Q.fix.off then return false end
  local op = Q.fix.op
  if not op then
    local it, p, spot = Q.fixPair()
    if not it then return false end
    if lp:GetAttribute("PvpEnabled") == true then
      Q.fix.why = "matikan PVP: " .. it.t .. " perlu dipindah"
      return false
    end
    op = { kind = "pindah", it = it, t = it.t, model = p.model, u = spot.u, v = spot.v, u0 = p.u, v0 = p.v, at = os.clock() }
    Q.fix.op = op
    local remote = Remotes:FindFirstChild("RelocateBuilding")
    if not remote or Q.fix.moveFails >= 2 then Q.fixDelete(op) return true end   -- Move terbukti tidak jalan di server ini
    local w = toWorld(op.u, op.v)
    local rot = Q.fitRot(it.t, it.w, it.d, it.r, math.min(1, math.abs(it.w - it.d) / 2 + 0.1)) or it.r
    note("pindah %s (%.1f,%.1f) -> (%.1f,%.1f)", op.t, op.u0, op.v0, op.u, op.v)
    Q.response = nil
    pcall(remote.FireServer, remote, op.model, Vector3.new(w.X, p.pivot and p.pivot.Y or w.Y, w.Z), rot)
    return true
  end
  local gone = op.model.Parent ~= Placed
  if op.kind == "pindah" and not gone then
    local gx, gz = tonumber(op.model:GetAttribute("RoadGridX")), tonumber(op.model:GetAttribute("RoadGridZ"))
    local u, v = op.u0, op.v0
    if gx and gz then u, v = toLocal(Vector3.new(gx, 0, gz)) end
    if math.abs(u - op.u) <= 0.6 and math.abs(v - op.v) <= 0.6 then
      note("%s berhasil dipindah", op.t)
      Q.fix.moveFails, Q.fix.op = 0, nil
      return false
    end
    if os.clock() - op.at < Q.fix.WAIT then return true end
    Q.fix.moveFails = Q.fix.moveFails + 1
    note("%s tidak bisa dipindah%s", op.t, Q.response and Q.response.reason ~= "" and (": " .. Q.response.reason) or " (server diam)")
    Q.fixDelete(op)
    return Q.fix.op ~= nil
  end
  if gone then
    -- dihapus, atau server memindah dengan model baru: putaran berikutnya dicek ulang dari gedung yang berdiri
    if op.kind == "hapus" then Q.fix.deleted = Q.fix.deleted + 1 end
    Q.fix.op = nil
    return false
  end
  if os.clock() - op.at < Q.fix.WAIT then return true end
  note("%s (%.1f,%.1f) tidak bisa dihapus, dilewati", op.t, op.u0, op.v0)
  op.it.fixAt = os.clock() + K.DEF_RECHECK
  Q.fix.op = nil
  return false
end
-- PERTAHANAN (tahap 13): dipanggil hanya setelah tahap 1-12 berdiri semua. Syarat per gedung dari game (RoadPlacement):
-- atribut player deploymentStock.totalAttribute >= amount. true = semua sudah terisi.
function Q.defenseTick()
  for _, it in ipairs(K.defense) do
    it.su, it.sv = snapAxis(it.u, it.w), snapAxis(it.v, it.d)
    it.done = standing(it.t, it.u, it.v, 1.3) and true or standing(it.t, it.su, it.sv, 0.9)
  end
  if #Q.jobs > 0 then
    local clear = Q.step()
    if not clear then st.status = "Pertahanan: " .. Q.summary() return false end
  end
  if Q.fixStep() then
    st.status = ("Pertahanan: %s %s ke kantongnya..."):format(Q.fix.op and Q.fix.op.kind or "pindah", Q.fix.op and Q.fix.op.t or "")
    return false
  end
  local stock, used, wait, sent, left, filled = {}, {}, {}, 0, 0, 0
  Q.roomReady()
  Q.room.why = nil
  for _, it in ipairs(K.defense) do
    if not it.done then
      local c = cat(it.t)
      local dep = c and c.deploymentStock
      local spots = Q.defSpots(it)
      local dep0 = c and c.deploymentStock
      if #spots == 0 and K.MAKE_ROOM[it.t] and c and unlockedT(it.t) and os.clock() >= it.nextTry
        and (not dep0 or (tonumber(lp:GetAttribute(dep0.totalAttribute)) or 0) >= dep0.amount) and Q.roomReady() then
        Q.makeRoom(it)
      end
      if #spots == 0 and not it.told then
        it.told = true
        local names = {}
        for _, b in ipairs(Q.overlaps(it.su, it.sv, it.w, it.d)) do
          names[#names + 1] = ("%s@%.1f,%.1f %.2fx%.2f"):format(b.p.t, b.p.u, b.p.v, b.w, b.d)
        end
        note("kantong %s (%.1f,%.1f) terisi: %s%s", it.t, it.su, it.sv, #names > 0 and table.concat(names, ", ") or "-",
          Q.roadClear(it.su, it.sv, it.w, it.d) and "" or " + jalan")
      end
      if #spots == 0 then
        filled = filled + 1          -- sudah ditempati gedung lain (mis. dipasang user sendiri)
      else
        left = left + 1
        local why
        if not c or not unlockedT(it.t) then
          why = "terkunci"
        else
          local okL, lim = pcall(Catalog.GetPlacementLimit, c, lp)
          if okL and lim and ownCount(it.t) + (used[it.t] or 0) >= lim then why = "batas " .. lim end
        end
        if not why and dep then
          local a = dep.totalAttribute
          if stock[a] == nil then stock[a] = tonumber(lp:GetAttribute(a)) or 0 end
          if stock[a] < dep.amount then why = "kurang amunisi" end
        end
        if not why and stat("Money") < (c.cost or 0) then why = "kurang uang" end
        if why then
          local key = it.t .. " " .. why
          wait[key] = (wait[key] or 0) + 1
        elseif os.clock() >= it.nextTry and sent < K.SEND_LIMIT then
          if dep then stock[dep.totalAttribute] = stock[dep.totalAttribute] - dep.amount end
          used[it.t] = (used[it.t] or 0) + 1
          local tol = math.min(1, math.abs(it.w - it.d) / 2 + 0.1)
          Q.add("def", it.t, spots[1].u, spots[1].v, Q.fitRot(it.t, it.w, it.d, it.r, tol) or it.r, 0.9, it.w, it.d)
          Q.jobs[#Q.jobs].item, Q.jobs[#Q.jobs].cands = it, spots
          sent = sent + 1
        end
      end
    end
  end
  local lines = {}
  for k, n in pairs(wait) do lines[#lines + 1] = ("%dx %s"):format(n, k) end
  table.sort(lines)
  local info = table.concat(lines, ", ")
  if info ~= Q.defInfo and os.clock() - (Q.defInfoAt or -math.huge) > 120 then
    Q.defInfo, Q.defInfoAt = info, os.clock()
    note("pertahanan: sisa %d, ditempati lain %d, menunggu: %s", left, filled, info ~= "" and info or "-")
  end
  if sent > 0 then
    note("pertahanan: kirim %d", sent)
    Q.step()
  end
  st.status = ("Pertahanan: sisa %d%s"):format(left, info ~= "" and (" | menunggu " .. info) or "")
  if Q.fix.why or Q.fix.off then st.status = st.status .. " | " .. (Q.fix.why or Q.fix.off) end
  if Q.room.op then st.status = "Memberi tempat S-500 / Aquila (geser 1 stud)... " .. st.status
  elseif Q.room.why or Q.room.off then st.status = st.status .. " | " .. (Q.room.why or Q.room.off) end
  -- kantong S-500 / Aquila yang masih menunggu geseran belum boleh dianggap selesai
  local pendingRoom = false
  for _, it in ipairs(K.defense) do if K.MAKE_ROOM[it.t] and not it.done and not Q.room.off then pendingRoom = true end end
  return left == 0 and not pendingRoom and not Q.fix.why
end
-- BUNTU PEKERJA / LISTRIK: tahap blueprint dihitung pas (tahap 9 cuma sisa 10 pekerja), jadi gedung yang didahulukan user
-- (mis. Large Military Factory, 25 pekerja) bisa membuat gedung terakhir tahap itu menunggu selamanya, karena hunian
-- berikutnya ada di tahap setelahnya. Solusi: ambil hunian (pekerja) atau CPP (listrik) dari tahap berikutnya, secukupnya.
Q.UNBLOCK_GAP = 45            -- detik: beri waktu penghuni / pembangkit yang baru dipasang mulai terhitung
function Q.unblock(kind, stage, lack)
  if os.clock() - (Q.unblockAt or -math.huge) < Q.UNBLOCK_GAP then return {} end
  local cand = {}
  for _, it in ipairs(items) do
    local c = cat(it.t)
    local gives = c and (kind == "pekerja" and c.category == "Housing" and c.effects and c.effects.population
      or kind == "listrik" and it.t == "CoalPowerPlant" and c.energySupply) or 0
    if not it.done and it.stage >= stage and gives > 0 and unlockedT(it.t) then cand[#cand + 1] = { it = it, gives = gives } end
  end
  table.sort(cand, function(a, b)
    if a.it.stage ~= b.it.stage then return a.it.stage < b.it.stage end
    return a.gives > b.gives
  end)
  local out, got, steelLeft, energyLeft = {}, 0, steelStock, stat("EnergyAvailable")
  local energy, water, globalWater = sources()
  for _, x in ipairs(cand) do
    if got >= lack or #out >= K.SEND_LIMIT then break end
    local c = cat(x.it.t)
    local e = c.energyDemand or 0
    local reach = (e == 0 or covered(energy, x.it.u, x.it.v, true))
      and (not c.waterRequired or globalWater or covered(water, x.it.u, x.it.v, true))
    if reach and x.it.steel <= steelLeft and e <= energyLeft then
      out[#out + 1], got = x.it, got + x.gives
      steelLeft, energyLeft = steelLeft - x.it.steel, energyLeft - e
    end
  end
  if #out > 0 then
    Q.unblockAt = os.clock()
    for _, it in ipairs(out) do
      Q.add("bp", it.t, it.u, it.v, Q.fitRot(it.t, it.w, it.d, it.r) or it.r, nil, it.w, it.d)
    end
    note("kurang %s %d: ambil %d gedung dari tahap berikutnya (%s)", kind, lack, #out, out[1].t)
  end
  return out
end
local function tick()
  readOwn()
  local doneAll, totalAll, stageDone = 0, 0, {}
  for _, it in ipairs(items) do
    it.done = standing(it.t, it.u, it.v, it.coast and K.COAST_MATCH or nil)
    totalAll = totalAll + 1
    if it.done then doneAll = doneAll + 1 stageDone[it.stage] = (stageDone[it.stage] or 0) + 1 end
  end
  adoptTemp()
  local mineMax, mineTotal = upgradeMines()
  local level = stat("CityLevel")
  if level >= 5 and blueprintPop() >= P0.CLEAN_POP then pcall(cleanupTemp) end
  pcall(cleanBlockingRoads)
  local roadMiss, roadSent = sendRoads()
  local stage
  for n = 1, 20 do
    if stageTotal[n] and (stageDone[n] or 0) < stageTotal[n] then stage = n break end
  end
  st.stats = ("%d%% | Jalan %d/%d | Gedung %d/%d | Steel %d"):format(
    math.floor((doneAll + #roads - roadMiss) / math.max(1, totalAll + #roads) * 100), #roads - roadMiss, #roads, doneAll,
    totalAll, steelStock)
  st.stats = st.stats .. ("\nCity %d, penduduk %d, rumah %d/%d%s"):format(level, stat("Population"), houseResidents(),
    P0.HOUSE_TARGET, stage and ("\nTahap %d %s: %d/%d"):format(stage, stageName(stage), stageDone[stage] or 0, stageTotal[stage]) or "")
  -- pengaman lanjut otomatis: jumlah model milikku yang terakhir terlihat
  local known = Q.ownedModels()
  if math.abs(known - (state.known or 0)) >= 50 then state.known = known saveState() end
  if not stage and roadMiss == 0 then
    if not Q.defenseTick() then return end
    state.auto = false
    saveState()
    st.status, running = "Blueprint selesai. Kantong missile tinggal kamu isi sendiri.", false
    return
  end
  if roadMiss > 0 then
    st.status = ("Jalan dulu: %d ubin belum berdiri (%d tarikan dikirim)"):format(roadMiss, roadSent)
    return
  end
  -- 1. ANTREAN: yang sudah dikirim harus berdiri semua dulu
  local clear = Q.step()
  if tempDirty then tempDirty = false saveState() end
  if not clear then st.status = Q.summary() return end
  if not stage then return end
  -- 2. BLUEPRINT: hanya kelompok urutan terendah yang belum lengkap (kelompok berikutnya menunggu)
  local minesMax = countStanding("Mine") >= totalOf("Mine") and mineTotal > 0 and mineMax >= mineTotal
  local gate = minesMax
    and countStanding("MediumRefinery") >= math.min(K.REFINERY_BEFORE_CPP, totalOf("MediumRefinery"))
  local cppEarly = {}
  if minesMax then
    local goal = gate and math.ceil(totalOf("CoalPowerPlant") * K.CPP_EARLY) or K.CPP_STARTER
    local byStage, want = {}, goal - countStanding("CoalPowerPlant")
    for _, it in ipairs(items) do
      if it.t == "CoalPowerPlant" and not it.done and it.stage <= K.CPP_STAGE_MAX then byStage[#byStage + 1] = it end
    end
    table.sort(byStage, function(a, b) return a.stage < b.stage end)
    for i = 1, math.min(want, #byStage) do cppEarly[byStage[i]] = true end
  end
  -- gedung pilihan user yang didahulukan: hanya yang jumlahnya belum terpenuhi
  -- dan yang lahannya sudah terjangkau listrik (kalau tidak, seluruh antrean tahap ikut menunggu dia)
  local early, energyList = {}, (sources())
  for t, e in pairs(K.EARLY) do
    local want = stat("Population") >= e.pop and e.n - countStanding(t) or 0
    for _, it in ipairs(items) do
      if want > 0 and it.t == t and not it.done
        and ((cat(t) and cat(t).energyDemand or 0) == 0 or covered(energyList, it.u, it.v, true)) then early[it] = true want = want - 1 end
    end
  end
  local firstCpp = countStanding("CoalPowerPlant") == 0
  local group, groupOrder, locked, noSteel, heldCpp, coastal = {}, nil, 0, 0, 0, 0
  local heldRef = 0
  local steelLeft, workersLeft, noWorker = steelStock, stat("WorkersAvailable"), 0
  local workerLack, stuck, stuckModel = math.huge, nil, nil
  local sorted = {}
  for _, it in ipairs(items) do
    local pull = not gate and (it.t == "Mine" or it.t == "Oilpump" or it.t == "SteelMill" or it.t == "MediumRefinery")
    if not it.done and (it.stage == stage or pull or cppEarly[it] or early[it]) then sorted[#sorted + 1] = it end
  end
  local function order(it)
    if early[it] then return 0.5 end
    return (it.t == "CoalPowerPlant" and (firstCpp or gate or cppEarly[it])) and 0 or orderOf(it.t)
  end
  table.sort(sorted, function(a, b)
    if order(a) ~= order(b) then return order(a) < order(b) end
    return a.stage < b.stage
  end)
  for _, it in ipairs(sorted) do
    local c = cat(it.t)
    if it.port and not it.portRot and unlockedT(it.t) then
      it.portRot = portRotation(it.t, it.u, it.v)
      if it.portRot then it.r = it.portRot end
    end
    if it.port and not it.portRot and unlockedT(it.t) then
      coastal = coastal + 1
      stuckModel = it.t
    elseif not unlockedT(it.t) then locked = locked + 1
    elseif it.t == "CoalPowerPlant" and not gate and not cppEarly[it] and not (firstCpp and #group == 0) then heldCpp = heldCpp + 1
    elseif it.t == "MediumRefinery" and countStanding("CoalPowerPlant") < math.min(K.CPP_STARTER, totalOf("CoalPowerPlant")) then heldRef = heldRef + 1
    elseif it.steel > steelLeft then noSteel = noSteel + 1
    elseif (c and c.workersRequired or 0) > workersLeft then
      noWorker = noWorker + 1
      if c.workersRequired - workersLeft < workerLack then workerLack, stuck = c.workersRequired - workersLeft, it end
    elseif (groupOrder == nil or order(it) == groupOrder) and #group < K.BATCH then
      groupOrder, steelLeft = order(it), steelLeft - it.steel
      workersLeft = workersLeft - (c and c.workersRequired or 0)
      group[#group + 1] = it
    end
  end
  local info = ("%s%s%s%s%s%s"):format(heldRef > 0 and (" | %d Refinery tunggu 3 CPP (Mine maks %d/%d)"):format(heldRef, mineMax, mineTotal) or "", noWorker > 0 and (" | %d tunggu pekerja"):format(noWorker) or "", locked > 0 and (" | %d terkunci"):format(locked) or "", noSteel > 0 and (" | %d tunggu steel"):format(noSteel) or "",
    heldCpp > 0 and (" | %d CPP tunggu Mine+Refinery"):format(heldCpp) or "", coastal > 0 and (" | %d port/dock menunggu template termuat"):format(coastal) or "")
  if #group > 0 then
    local wait, why, short = prepareBlueprint(group)
    if not wait then
      for _, it in ipairs(group) do
        local r = it.r
        if not it.port and it.t ~= "WaterDesalinationPlant" then r = Q.fitRot(it.t, it.w, it.d, it.r) or it.r end
        Q.add("bp", it.t, it.u, it.v, r, it.coast and K.COAST_MATCH or nil, it.w, it.d)
      end
      note("tahap %d: kirim %d (%s)%s", stage, #group, group[1].t, info)
      Q.step()
      st.status = ("Membangun tahap %d: %s x%d%s"):format(stage, group[1].t, #group, info)
      return
    end
    st.status = tostring(why) .. info
    if short and level >= 5 then
      local need = math.max(1, (cat(group[1].t).energyDemand or 0) - stat("EnergyAvailable"))
      if #Q.unblock("listrik", stage, need) > 0 then Q.step() return end
    end
    if Q.count("temp") > 0 then Q.step() return end
    if short then return end   -- listrik kurang: jangan tambah hunian sementara yang malah memakan listrik
  end
  -- 3. FASE 0: penduduk & city level (syarat untuk yang terkunci / butuh pekerja)
  if level < 5 then
    local text = phase0()
    st.status = ("Fase 0: %s%s"):format(text, info)
    if #Q.jobs > 0 then note("fase 0: %s", text) Q.step() end
  elseif #group == 0 then
    st.status = "Menunggu" .. info .. (stuckModel and (" (" .. stuckModel .. ")") or "")
    if stuck then
      st.status = ("%s butuh %d pekerja, kurang %d%s"):format(stuck.t, cat(stuck.t).workersRequired, workerLack, info)
      if #Q.unblock("pekerja", stage, workerLack) > 0 then Q.step()
      -- hunian berikutnya tidak terjangkau listriknya karena kapasitas habis: tambah CPP dulu
      elseif stat("EnergyAvailable") < 30 and #Q.unblock("listrik", stage, 30) > 0 then Q.step() end
    end
  end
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

-- jawaban server: RoadPlaced(template, jumlah, ..., requestId, berhasil, alasan). Alasan TETAP dibaca walau berhasil,
-- karena kiriman borongan yang terpasang sebagian dijawab berhasil + "Placed 30 of 43: ...".
pcall(function()
  local placed = Remotes:FindFirstChild("RoadPlaced")
  if placed then
    table.insert(conns, placed.OnClientEvent:Connect(function(template, count, _, _, ok, reason)
      Q.response = { t = template, n = tonumber(count) or 0, ok = ok, reason = type(reason) == "string" and reason or "" }
    end))
  end
end)
-- peringatan dari game
pcall(function()
  local pg = lp:WaitForChild("PlayerGui", 5)
  local w = pg and pg:FindFirstChild("BuildModeGui") and pg.BuildModeGui:FindFirstChild("PlacementWarning", true)
  if w and w:IsA("TextLabel") then
    table.insert(conns, w:GetPropertyChangedSignal("Text"):Connect(function()
      if w.Text ~= "" then st.warn, st.warnAt = w.Text, os.clock() end
    end))
  end
end)

-- ===== panel =====
local C = { bg = Color3.fromRGB(12, 24, 34), btn = Color3.fromRGB(38, 59, 76), text = Color3.fromRGB(236, 244, 248), dim = Color3.fromRGB(164, 185, 199),
  go = Color3.fromRGB(14, 107, 148), on = Color3.fromRGB(16, 74, 104), stop = Color3.fromRGB(164, 54, 48) }
local gui = Instance.new("ScreenGui")
gui.Name, gui.ResetOnSpawn, gui.DisplayOrder = "BCBlueprintBuild", false, 60
local frame = Instance.new("Frame")
frame.Size, frame.Position = UDim2.fromOffset(340, 360), UDim2.new(0, 12, 0, 120)
frame.BackgroundColor3, frame.BorderSizePixel, frame.Active, frame.Draggable = Color3.fromRGB(12, 24, 34), 0, true, true
frame.Parent = gui
Instance.new("UICorner", frame).CornerRadius = UDim.new(0, 8)
local function label(y, h, size, font, color)
  local l = Instance.new("TextLabel")
  l.BackgroundTransparency, l.Position, l.Size = 1, UDim2.fromOffset(10, y), UDim2.new(1, -20, 0, h)
  l.Font, l.TextSize, l.TextColor3 = font or Enum.Font.GothamMedium, size or 12, color or Color3.fromRGB(236, 244, 248)
  l.TextXAlignment, l.TextYAlignment, l.TextWrapped, l.Text = Enum.TextXAlignment.Left, Enum.TextYAlignment.Top, true, ""
  l.Parent = frame
  return l
end
local function button(x, y, w, h, text)
  local b = Instance.new("TextButton")
  b.Position, b.Size, b.Text = UDim2.fromOffset(x, y), UDim2.fromOffset(w, h), text
  b.Font, b.TextSize, b.TextColor3, b.BorderSizePixel = Enum.Font.GothamBold, 12, Color3.new(1, 1, 1), 0
  b.BackgroundColor3 = Color3.fromRGB(38, 59, 76)
  b.Parent = frame
  Instance.new("UICorner", b).CornerRadius = UDim.new(0, 6)
  return b
end
label(8, 18, 14, Enum.Font.GothamBold).Text = "Automatic Building"
local hideBtn = button(304, 6, 26, 22, "-")
local startBtn = button(10, 32, 320, 30, "Mulai")
local rotBtn = button(10, 68, 104, 26, "Putar")
local mirBtn = button(118, 68, 104, 26, "Cermin")
local seaBtn = button(226, 68, 104, 26, "Deteksi laut")
local prevBtn = button(10, 98, 158, 26, "Pratinjau")
local flipBtn = button(172, 98, 158, 26, "Balik arah")
local lightBtn = button(10, 128, 320, 26, "Mode ringan")
local statsLbl = label(160, 46, 11, Enum.Font.GothamBold, Color3.fromRGB(140, 212, 244))
local statusLbl = label(208, 44, 12)
local logLbl = label(254, 100, 11, Enum.Font.Code, Color3.fromRGB(164, 185, 199))
local tab = Instance.new("TextButton")
tab.Position, tab.Size, tab.Text, tab.Visible = UDim2.new(0, 12, 0, 120), UDim2.fromOffset(80, 26), "Build", false
tab.BackgroundColor3, tab.TextColor3, tab.BorderSizePixel = Color3.fromRGB(12, 24, 34), Color3.new(1, 1, 1), 0
tab.Parent = gui

local lastClick = 0
local function guard()
  if not current() or os.clock() - lastClick < 0.4 then return false end
  lastClick = os.clock()
  return true
end
table.insert(conns, startBtn.MouseButton1Click:Connect(function()
  if not guard() then return end
  Q.resuming = nil
  if running then running = false state.auto = false pcall(saveState) st.status = "Menghentikan..." return end
  if not bp then st.status = "File " .. K.BP_FILE .. " tidak ada di folder workspace executor." return end
  running, state.auto = true, true
  pcall(saveState)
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
-- MODE RINGAN (white screen): dunia 3D tidak digambar + FPS dibatasi; pembangunan tetap jalan. Disimpan, jadi tetap
-- nyala setelah dijalankan ulang / rejoin. Diterapkan dari loop panel, bukan dari thread tombol (batas capability).
table.insert(conns, lightBtn.MouseButton1Click:Connect(function()
  if not guard() then return end
  state.light = not state.light
  pcall(saveState)
end))
function Q.applyLight(on)
  if (Q.lightOn or false) == on then return end   -- belum pernah dinyalakan: jangan sentuh FPS / 3D (bisa milik hub)
  Q.lightOn = on
  local ok, err = pcall(function() game:GetService("RunService"):Set3dRenderingEnabled(not on) end)
  if setfpscap then pcall(setfpscap, on and 10 or 60) end
  if on and previewOn then previewOn = false clearPreview() end
  if not ok then note("mode ringan gagal: %s", tostring(err)) end
end
-- anti-AFK: Roblox menendang setelah 20 menit tanpa input
table.insert(conns, lp.Idled:Connect(function()
  pcall(function()
    local vu = game:GetService("VirtualUser")
    vu:CaptureController()
    vu:ClickButton2(Vector2.new())
  end)
end))
-- tab kecil hanya untuk perangkat tanpa keyboard (HP); di PC panel hilang total, munculkan lagi dengan tombol pilihan user
local function togglePanel()
  local show = not frame.Visible
  frame.Visible, tab.Visible = show, not show and not UIS.KeyboardEnabled
end
table.insert(conns, hideBtn.MouseButton1Click:Connect(togglePanel))
table.insert(conns, tab.MouseButton1Click:Connect(togglePanel))
-- ===== tombol buka/tutup panel: dipilih user lewat tombol di judul, disimpan; default Alt =====
-- Reaksi saat tombol DILEPAS dan hanya kalau ditekan sendirian & singkat, supaya Alt+Tab, Alt+klik, atau tahan Alt
-- (dipakai game untuk kamera & multi-select) tidak ikut membuka/menutup panel. Teks tombol diubah dari loop sendiri.
K.hideKey = { file = "bc_key_building.txt", name = "LeftAlt", listening = false, blocked = {  }, msgUntil = 0, TAP = 0.6 }
pcall(function()
  local saved = readfile(K.hideKey.file):match("%a%w*")
  if saved and Enum.KeyCode[saved] then K.hideKey.name = saved end
end)
function K.hideKey.matches(code)
  local n = K.hideKey.name
  if n == "LeftAlt" or n == "RightAlt" then return code.Name == "LeftAlt" or code.Name == "RightAlt" end
  return code.Name == n
end
function K.hideKey.begin(input)
  local hk = K.hideKey
  if input.UserInputType ~= Enum.UserInputType.Keyboard then hk.downAt = nil return end   -- klik mouse = bukan tap
  local code = input.KeyCode
  if hk.listening then
    if code == Enum.KeyCode.Unknown then return end
    hk.listening, hk.downAt = false, nil
    if code == Enum.KeyCode.Escape then return end
    if hk.blocked[code.Name] then hk.msgUntil = os.clock() + 2 return end   -- sudah dipakai fungsi lain
    hk.name = (code.Name == "RightAlt") and "LeftAlt" or code.Name
    pcall(writefile, hk.file, hk.name)
  elseif hk.matches(code) and not UIS:GetFocusedTextBox() then
    hk.downAt = os.clock()
  else
    hk.downAt = nil
  end
end
function K.hideKey.finish(input)
  local hk = K.hideKey
  if input.UserInputType ~= Enum.UserInputType.Keyboard or not hk.downAt or not hk.matches(input.KeyCode) then return false end
  local tap = os.clock() - hk.downAt <= hk.TAP
  hk.downAt = nil
  return tap
end
function K.hideKey.text()
  local hk = K.hideKey
  if hk.listening then return "tekan..." end
  if os.clock() < hk.msgUntil then return "dipakai!" end
  return (hk.name == "LeftAlt") and "[Alt]" or "[" .. hk.name .. "]"
end
K.hideKey.button = button(226, 6, 74, 22, "")
K.hideKey.button.TextSize, K.hideKey.button.TextTruncate = 12, Enum.TextTruncate.AtEnd
table.insert(conns, K.hideKey.button.MouseButton1Click:Connect(function()
  if not current() then return end
  K.hideKey.listening = not K.hideKey.listening
end))
table.insert(conns, UIS.InputBegan:Connect(function(input)
  if current() then K.hideKey.begin(input) end
end))
table.insert(conns, UIS.InputEnded:Connect(function(input)
  if current() and K.hideKey.finish(input) then togglePanel() end
end))
table.insert(conns, UIS.WindowFocusReleased:Connect(function() K.hideKey.downAt = nil end))
task.spawn(function()
  while current() do
    pcall(function() K.hideKey.button.Text = K.hideKey.text() end)
    task.wait(0.2)
  end
end)
gui.Parent = GUI_PARENT
local function retheme(map) for k, v in pairs(C) do C[k] = map(v) end end
-- ===== shared look: text size and light / dark theme of every BC panel come from G.BC_UI_SCALE / G.BC_UI_THEME (set
-- and saved in BC Main). Colours are swapped in place: `retheme(map)` renews this script's own colour values. =====
if type(G.BC_UI_SCALE) ~= "number" then
  local ok, t = pcall(readfile, "bc_ui_scale.txt")
  G.BC_UI_SCALE = math.clamp(ok and tonumber(t) or 1.35, 0.8, 2)
end
if G.BC_UI_THEME == nil then
  local ok, t = pcall(readfile, "bc_ui_theme.txt")
  G.BC_UI_THEME = ok and t == "light" and "light" or "dark"
end
task.spawn(function()
  local PAIRS = {   -- dark -> light
    { 12, 24, 34, 246, 250, 253 }, { 22, 39, 52, 228, 238, 245 }, { 38, 59, 76, 208, 223, 233 }, { 72, 108, 134, 150, 188, 211 },
    { 236, 244, 248, 10, 32, 46 }, { 190, 208, 219, 48, 72, 88 }, { 164, 185, 199, 62, 86, 102 }, { 150, 172, 187, 74, 96, 111 },
    { 32, 51, 66, 214, 226, 235 }, { 96, 124, 145, 128, 152, 169 }, { 16, 74, 104, 176, 217, 238 },
    { 140, 212, 244, 10, 88, 126 }, { 112, 200, 240, 10, 90, 128 }, { 255, 130, 122, 184, 40, 34 }, { 255, 110, 110, 185, 41, 35 },
    { 255, 120, 110, 186, 42, 36 }, { 184, 214, 230, 40, 74, 94 }, { 70, 184, 232, 12, 118, 166 }, { 229, 96, 88, 200, 50, 44 },
  }
  local function key(c) return ("%d,%d,%d"):format(c.R * 255 + 0.5, c.G * 255 + 0.5, c.B * 255 + 0.5) end
  local toLight, toDark = {}, {}
  for _, p in ipairs(PAIRS) do
    toLight[("%d,%d,%d"):format(p[1], p[2], p[3])] = Color3.fromRGB(p[4], p[5], p[6])
    toDark[("%d,%d,%d"):format(p[4], p[5], p[6])] = Color3.fromRGB(p[1], p[2], p[3])
  end
  local LIGHT_INK, DARK_INK = Color3.fromRGB(236, 244, 248), Color3.fromRGB(10, 32, 46)
  local inks = { ["236,244,248"] = true, ["10,32,46"] = true, ["255,255,255"] = true }
  local scaler = Instance.new("UIScale")
  scaler.Parent = frame
  local lastScale, theme, paintAt = nil, "dark", -1
  -- corner grip: drag = resize this panel (saved per panel). Event threads only note the mouse, this thread resizes.
  local sizeFile = "bc_ui_size_" .. gui.Name .. ".txt"
  local own = 1
  pcall(function() own = math.clamp(tonumber(readfile(sizeFile)) or 1, 0.5, 2) end)
  local drag, input = nil, game:GetService("UserInputService")
  local grip = Instance.new("TextButton")
  grip.Name, grip.Text, grip.BackgroundTransparency, grip.ZIndex = "Grip", "", 1, 50
  grip.AnchorPoint, grip.Position, grip.Size = Vector2.new(1, 1), UDim2.new(1, 0, 1, 0), UDim2.fromOffset(20, 20)
  grip.Parent = frame
  for _, bar in ipairs({ { 12, 2 }, { 2, 12 } }) do
    local b = Instance.new("Frame")
    b.AnchorPoint, b.Position, b.Size = Vector2.new(1, 1), UDim2.new(1, -4, 1, -4), UDim2.fromOffset(bar[1], bar[2])
    b.BackgroundColor3, b.BorderSizePixel, b.ZIndex = Color3.fromRGB(164, 185, 199), 0, 51
    b.Parent = grip
  end
  local function pointer(i, held)
    local t = i.UserInputType
    return t == Enum.UserInputType.Touch or t == (held and Enum.UserInputType.MouseMovement or Enum.UserInputType.MouseButton1)
  end
  table.insert(conns, grip.InputBegan:Connect(function(i)
    if pointer(i) then drag = { x = i.Position.X, y = i.Position.Y, dx = 0, dy = 0, from = own, scale = lastScale or 1 } end
  end))
  table.insert(conns, input.InputChanged:Connect(function(i)
    if drag and pointer(i, true) then drag.dx, drag.dy = i.Position.X - drag.x, i.Position.Y - drag.y end
  end))
  table.insert(conns, input.InputEnded:Connect(function(i) if drag and pointer(i) then drag.done = true end end))
  while current() do
    if drag then
      pcall(function()
        local w, h = frame.Size.X.Offset * drag.scale, frame.Size.Y.Offset * drag.scale
        own = math.clamp(drag.from * (1 + (drag.dx / w + drag.dy / h) / 2), 0.5, 2)
        if drag.done then drag = nil pcall(writefile, sizeFile, ("%.3f"):format(own)) end
      end)
    end
    if os.clock() - paintAt > 0.25 then pcall(function()
      paintAt = os.clock()
      local swap = theme ~= G.BC_UI_THEME and (G.BC_UI_THEME == "light" and toLight or toDark) or nil
      if swap then
        theme = G.BC_UI_THEME
        retheme(function(c) return swap[key(c)] or c end)
      end
      for _, o in ipairs(gui:GetDescendants()) do
        if o:IsA("GuiObject") then
          if swap then o.BackgroundColor3 = swap[key(o.BackgroundColor3)] or o.BackgroundColor3 end
          local button = o:IsA("TextButton")
          if button or o:IsA("TextBox") or o:IsA("TextLabel") then
            local k = key(o.TextColor3)
            if button and o.BackgroundTransparency < 0.5 and inks[k] then   -- readable on whatever colour the button has now
              local b = o.BackgroundColor3
              local want = b.R * 0.3 + b.G * 0.59 + b.B * 0.11 > 0.55 and DARK_INK or LIGHT_INK
              if key(want) ~= k then o.TextColor3 = want end
            elseif swap then o.TextColor3 = swap[k] or o.TextColor3 end
          end
        end
      end
    end) end
    pcall(function()
      local room = gui.AbsoluteSize
      if room.X < 100 or room.Y < 100 then return end
      local w, h = frame.Size.X.Offset, frame.Size.Y.Offset
      local s = math.min(math.max(G.BC_UI_SCALE * own, 0.6), (room.X - 12) / w, (room.Y - 12) / h)   -- shrinks only when the window is too small
      if s == lastScale then return end
      lastScale, scaler.Scale = s, s
      local p = frame.Position
      local x, y = p.X.Scale * room.X + p.X.Offset, p.Y.Scale * room.Y + p.Y.Offset
      frame.Position = UDim2.fromOffset(math.clamp(x, 6, math.max(room.X - w * s - 6, 6)), math.clamp(y, 6, math.max(room.Y - h * s - 6, 6)))
    end)
    task.wait(drag and 0.03 or 0.25)
  end
end)

local function stop()
  if Q.lightOn then pcall(Q.applyLight, false) end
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
  previewOn = not state.light
  task.spawn(function()
    busyPrep = true
    local ok, err = pcall(prepare, false)
    busyPrep = false
    st.status = ok and ("Pratinjau: rotasi %d, laut di sisi %s. %s"):format(
      state.rot or 0, SIDES[math.floor((state.rot or 0) / 90) % 4 + 1].name, coastReport) or ("Gagal menyiapkan: " .. tostring(err))
  end)
end
-- ===== LANJUT OTOMATIS setelah rejoin (hanya kalau sebelumnya sedang membangun) =====
-- Tunggu plot, tunggu kota selesai dimuat (jumlah model stabil dan minimal 90% dari yang terakhir tercatat), lalu
-- pastikan laut di sisi yang sama dengan rotasi tersimpan. Kalau ragu: tidak membangun, beri tahu alasannya.
function Q.autoCancel(fmt, ...)
  Q.resuming = nil
  st.status = "Lanjut otomatis DIBATALKAN: " .. fmt:format(...) .. " Cek pratinjau, lalu klik MULAI."
  note("%s", st.status)
end
function Q.autoResume()
  local t0, lastN, stableAt = os.clock(), -1, os.clock()
  local need = math.max(1, math.floor((state.known or 1) * 0.9))
  while true do
    if not (current() and Q.resuming) or running then return end
    plot = plot or PlotUtil.GetOwnedPlot(lp.UserId)
    local n = Q.ownedModels()
    if n ~= lastN then lastN, stableAt = n, os.clock() end
    st.status = ("Lanjut otomatis: memuat kota %d/%d (klik MULAI untuk langsung jalan)"):format(n, need)
    if plot and n >= need and os.clock() - stableAt >= 15 then break end
    if os.clock() - t0 > 900 then return Q.autoCancel("kota baru termuat %d dari %d.", n, need) end
    task.wait(1)
  end
  half = plot.Size * 0.5
  local side, hits
  for _ = 1, 10 do
    for _, p in ipairs({ { 300, 640 }, { -40, 300 }, { 300, -40 }, { 640, 300 } }) do
      task.spawn(pcall, lp.RequestStreamAroundAsync, lp, toWorld(p[1], p[2]), 5)
    end
    task.wait(3)
    if not (current() and Q.resuming) or running then return end
    side, hits = seaSide()
    if side and hits >= 3 then break end
  end
  if not (side and hits >= 3) then return Q.autoCancel("sisi laut tidak terdeteksi.") end
  if side.rot ~= state.rot then return Q.autoCancel("laut di sisi %s, blueprint tersimpan rotasi %d.", side.name, state.rot) end
  note("lanjut otomatis setelah rejoin: %d model milikku termuat, laut di sisi %s", lastN, side.name)
  while busyPrep and current() do task.wait(0.5) end
  if running or not current() or not Q.resuming then return end
  Q.resuming, running = nil, true
  task.spawn(runLoop)
end
if type(G.BC_RESUME) == "table" and G.BC_RESUME["automatic_building.lua"] then
  G.BC_RESUME["automatic_building.lua"] = nil
  if bp and state.auto and state.rot then
    Q.resuming = true
    task.spawn(function()
      local ok, err = pcall(Q.autoResume)
      if not ok then Q.autoCancel("error %s.", tostring(err)) end
    end)
  end
end
task.spawn(function()
  while current() and gui.Parent do
    pcall(function()
      startBtn.Text = running and "Berhenti" or "Mulai membangun"
      startBtn.BackgroundColor3 = running and C.stop or C.go
      rotBtn.Text = "Putar: " .. (state.rot and (state.rot .. "°") or "auto")
      mirBtn.Text = "Cermin: " .. (state.mirror and "ya" or "tidak")
      prevBtn.Text = busyPrep and "Menggambar..." or ("Pratinjau: " .. (previewOn and "tampil" or "sembunyi"))
      Q.applyLight(state.light == true)
      lightBtn.Text = "Mode ringan: " .. (state.light and "nyala" or "mati")
      lightBtn.BackgroundColor3 = state.light and C.on or C.btn
      flipBtn.Text = "Balik arah: " .. (state.flip and "ya" or "tidak")
      statsLbl.Text = st.stats
      if os.clock() - (st.warnAt or 0) > 15 then st.warn = "" end   -- pesan lama jangan tertinggal di panel
      statusLbl.Text = st.status .. (st.warn ~= "" and ("\nGame: " .. st.warn) or "")
      logLbl.Text = table.concat(st.log, "\n")
    end)
    task.wait(0.5)
  end
  stop()
end)
