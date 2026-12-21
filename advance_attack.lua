-- Build and Conquer: AUTO ATTACK bergelombang. INTERNAL (Delta). Script terpisah dari hub.
-- Rencana diketik per baris, dijalankan dari atas ke bawah. Satu baris = satu gelombang, bagian dipisah "+":
--   99 shahed 136
--   40 cruise + 59 karrar
--   sisa                 (hanya sisa baris sebelumnya yang lewat 99)
--   semua hyper          (hypersonic darat + SLBM/CPS kapal; SLBM hanya dipakai di baris hyper)
-- Peluncuran memakai remote game yang sama dengan tombol FIRE (MissileRemotes.LaunchMissileVolley),
-- hanya launcher milik sendiri yang siap (tidak reload, ada stok). Maks 99 target per barrage; sisanya
-- langsung dikirim sebagai barrage berikutnya, baru lanjut ke baris di bawahnya.
-- ULANG ON (default): habis baris terakhir balik ke baris pertama, terus sampai BERHENTI ditekan.
-- Tombol "-" menyembunyikan panel sampai hilang total; munculkan lagi dengan Alt (atau tombol pilihan user).
if game.GameId ~= 10757247806 and game.PlaceId ~= 128932993700586 then return end
-- auto rejoin: daftarkan script ini + muat util.lua sekali (lihat util.lua)
do
  local G = (getgenv and getgenv()) or _G
  G.BC_RELOAD = G.BC_RELOAD or {}
  G.BC_RELOAD["advance_attack.lua"] = true
  if not G.BC_UTIL and not G.BC_UTIL_LOADING then
    G.BC_UTIL_LOADING = true
    task.spawn(function()
      pcall(function() loadstring(game:HttpGet("https://raw.githubusercontent.com/AnotherUserU/bc-datamine/main/util.lua"))() end)
      G.BC_UTIL_LOADING = nil
    end)
  end
end
local G = (getgenv and getgenv()) or _G
if G.BC_ATTACK then pcall(G.BC_ATTACK.stop) G.BC_ATTACK = nil end
local GUI_PARENT = (gethui and gethui()) or game:GetService("CoreGui")
local RUN_ID = ("%04x"):format(math.random(0, 0xffff))
GUI_PARENT:SetAttribute("BCAttackRun", RUN_ID)
G.BCAttackRun = RUN_ID   -- dicek dari thread tombol: thread itu tidak boleh menyentuh gethui (capability)
for _, old in ipairs(GUI_PARENT:GetChildren()) do
  if old.Name == "BCAttack" then old:Destroy() end
end
if not game:IsLoaded() then game.Loaded:Wait() end

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local UIS = game:GetService("UserInputService")
local lp = Players.LocalPlayer
local MissileRemotes = RS:WaitForChild("MissileRemotes")
local Volley = MissileRemotes:WaitForChild("LaunchMissileVolley")
local Placed = workspace:WaitForChild("PlacedRoads")

local K = {
  PLAN_FILE = "bc_attack_plan.txt",
  AIM_FILE = "bc_attack_sasaran.txt",
  AIM_NEXT = { auto = "aa", aa = "misil", misil = "mahal", mahal = "auto" },
  LOG_FILE = "bc_attack_log.txt",   -- kiriman volley, jawaban server, hasil antrean
  QUEUE_STALL = 3,         -- detik tanpa peluncuran baru (dan tidak dikunci server) = antrean dianggap selesai
  QUEUE_MAX = 120,         -- detik maks menunggu satu kiriman keluar semua
  PARALLEL = 3,            -- kiriman drone/cruise dipecah jadi 3 kiriman serentak (3 antrean peluncuran di server)
  DEFAULT_PLAN = "99 shahed 136\n99 shahed 236\n40 cruise + 59 karrar\n5 cluster + 40 mrbm + 59 srbm\n12 hypers\nsemua icbm",
  BARRAGE_LIMIT = 99,      -- SASARAN per FireServer (launcher 2 tembakan dihitung 2)
  VOLLEY_MAX = 100,        -- batas server: proyektil per jendela
  VOLLEY_WINDOW = 20,      -- detik (pesan "wait Ns" paling besar 20)
  CHUNK_GAP = 0.3,         -- detik antar-potongan kalau satu gelombang > 100
  DEFAULT_GAP = 3,         -- detik antar-gelombang
  KEY_FIRE = Enum.KeyCode.PageDown,      -- SERANG / BERHENTI
  KEY_NEXT_ENEMY = Enum.KeyCode.PageUp,  -- musuh berikutnya di daftar (langsung dimuat)
  MARK_MAX = 3,            -- rudal maks per bangunan kalau tombol MAKS/BANGUNAN ON
  ICBM_HITS = 3,           -- rudal pertama ke tiap silo ICBM musuh sebelum sasaran lain
  READY_WAIT = 180,        -- detik maks gelombang menunggu launcher-nya selesai reload (urutan tidak dilompati)
  LOAD_GRACE = 10,         -- detik tunggu launcher yang belum terisi tapi tanpa waktu reload
  IDLE_WAIT = 1,           -- detik tunggu kalau semua launcher reload (cek lagi tiap detik, langsung tembak yang siap)
  ALL_COUNT = 9999,        -- jumlah untuk "semua <jenis>"
  NAVY_WEAPONS = { "Tomahawk", "SLBM" },   -- senjata kapal untuk sasaran darat (ShipKinds role "land")
  NAVY_RANGE = { Tomahawk = { 150, 12000 }, SLBM = { 300, 12000 } },
  REPAIR_EVERY = 10,       -- detik antar-cek auto repair
  REPAIR_RETRY = 30,       -- detik sebelum minta repair bangunan yang sama lagi
  -- kamera pindai: tinggi & mundur dari titik. Dari jauh (600/400) game hanya menampilkan gambar pengganti kota
  -- (LandmarkProxies), bangunan asli tidak dikirim -> 0 sasaran. Dekat = bangunan asli termuat.
  SCAN_HEIGHT = 260,       -- agak jauh: kota terlihat lebih luas, bangunan asli tetap termuat
  SCAN_BACK = 180,
  SCAN_MAX = 100,          -- detik maks seluruh pindai (5 titik)
  SCAN_SPOT_MAX = 20,      -- detik maks di satu titik kamera
  SCAN_SPOT_MIN = 5,       -- detik min di satu titik (load sering mulai telat)
  SCAN_STABLE = 4,         -- pindah titik kalau jumlah bangunan tidak naik 4 detik berturut-turut
  SCAN_SPREAD = 600,       -- stud maks geser kamera dari tengah kota ke tiap kuadran
}

-- Padanan antar-pack (dari MilitaryPacks.Skins di game). Nama Standard = semua padanannya, jadi
-- "srbm" memakai SRBM + B-Strike 1000 + ATACMS + Iskander yang kamu punya. Nama pack = launcher itu saja.
local GROUP = {
  shahed = { "Shahed Launcher", "Rodeur 330 Rail", "Switchblade Launcher", "LUCAS Launcher" },
  shahed236 = { "Shahed-236 Launcher", "Veloce 330 Rail", "Red Wolf Launcher" },
  karrar = { "Karrar Launcher", "One Way Effector Rail", "Barracuda Launcher", "Geran-5 Launcher" },
  cruise = { "GLCM Launcher", "MdCN Launcher", "FP-5 Flamingo Launcher" },
  srbm = { "SRBMLauncher", "B-Strike1000Launcher", "M270Launcher", "IskanderLauncher" },
  mrbm = { "MRBMLauncher", "B-STRIKE 2500 Launcher", "Himars PrSM", "FP9 Pelican Launcher" },
  heavymrbm = { "HeavyMRBMLauncher", "Typhon Launcher" },
  cluster = { "ClusterBMLauncher", "ATACMS Cluster Launcher" },
  hyper = { "Hypersonic BM Launcher", "B-STRIKE Hypersonic launcher", "Dark Eagle Launcher", "Zircon Launcher" },
  icbm = { "MissileSilo" },   -- Silo ICBM: 1 tembakan = MirvWarheads hulu ledak (default 4), perang harus sudah tier 3
}
-- nama di rencana -> template launcher. Kunci dicocokkan (awalan) setelah huruf kecil & tanpa spasi/strip/titik.
-- Urutan penting: yang lebih spesifik dulu (shahed236 sebelum shahed, heavymrbm sebelum mrbm).
local ALIASES = {
  -- Standard (+ semua padanan pack)
  { "shahed236", GROUP.shahed236 }, { "sh236", GROUP.shahed236 },
  { "shahed136", GROUP.shahed }, { "sh136", GROUP.shahed }, { "shahed", GROUP.shahed },
  { "karrar", GROUP.karrar },
  { "cruise", GROUP.cruise }, { "glcm", GROUP.cruise },
  { "heavymrbm", GROUP.heavymrbm }, { "hvmrbm", GROUP.heavymrbm },
  { "mrbm", GROUP.mrbm }, { "srbm", GROUP.srbm },
  { "cluster", GROUP.cluster }, { "hyper", GROUP.hyper }, { "icbm", GROUP.icbm }, { "silo", GROUP.icbm },
  { "asbm", { "ASBMLauncher" } },                      -- anti-kapal: target harus kapal musuh
  { "coastal", { "CoastalLauncher" } }, { "yakhont", { "CoastalLauncher" } },
  -- France
  { "rodeur", { "Rodeur 330 Rail" } }, { "veloce", { "Veloce 330 Rail" } },
  { "oneway", { "One Way Effector Rail" } }, { "owe", { "One Way Effector Rail" } },
  { "mdcn", { "MdCN Launcher" } },
  { "bstrike1000", { "B-Strike1000Launcher" } }, { "bstrike2500", { "B-STRIKE 2500 Launcher" } },
  { "bstrikehgv", { "B-STRIKE Hypersonic launcher" } }, { "hades", { "Hades Launcher" } },
  -- USA
  { "switchblade", { "Switchblade Launcher" } }, { "lucas", { "LUCAS Launcher" } },
  { "redwolf", { "Red Wolf Launcher" } }, { "barracuda", { "Barracuda Launcher" } },
  { "tomahawk", { "GLCM Launcher" } },
  { "atacmscluster", { "ATACMS Cluster Launcher" } }, { "atacms", { "M270Launcher" } },
  { "prsm", { "Himars PrSM" } }, { "typhon", { "Typhon Launcher" } }, { "sm6", { "Typhon Launcher" } },
  { "darkeagle", { "Dark Eagle Launcher" } }, { "blackbeard", { "Blackbeard Launcher" } },
  -- Eastern (Russia). Geran-2/Geran-3 cuma skin Shahed-136/236 (launcher sama).
  { "geran2", { "Shahed Launcher" } }, { "geran3", { "Shahed-236 Launcher" } },
  { "geran", { "Geran-5 Launcher" } },
  { "flamingo", { "FP-5 Flamingo Launcher" } }, { "fp5", { "FP-5 Flamingo Launcher" } },
  { "iskander", { "IskanderLauncher" } },
  { "pelican", { "FP9 Pelican Launcher" } }, { "fp9", { "FP9 Pelican Launcher" } },
  { "zircon", { "Zircon Launcher" } },
}
-- ===== SENJATA: checklist. Yang tidak dicentang tidak ikut menyerang (gelombang, kapal, anti kapal, pesawat, silo) =====
-- key -> daftar template launcher. Drone per kelompok (3), sisanya per jenis launcher.
local WEAPON_GROUPS = {
  { "Drone", { { "d:shahed", "Shahed-136 Launcher", GROUP.shahed }, { "d:shahed236", "Shahed-236 Launcher", GROUP.shahed236 },
    { "d:karrar", "Karrar Launcher", GROUP.karrar } } },
  { "Rudal", { { "g:cruise", "Tomahawk Launcher", GROUP.cruise },
    { "g:srbm", "SRBM Launcher", { "SRBMLauncher", "B-Strike1000Launcher", "M270Launcher", "IskanderLauncher", "Hades Launcher" } },
    { "g:mrbm", "MRBM Launcher", GROUP.mrbm }, { "g:heavymrbm", "Heavy MRBM Launcher", GROUP.heavymrbm },
    { "g:cluster", "Cluster BM Launcher", GROUP.cluster },
    { "g:hyper", "Hypersonic BM Launcher", { "Hypersonic BM Launcher", "B-STRIKE Hypersonic launcher", "Dark Eagle Launcher",
      "Zircon Launcher", "Blackbeard Launcher" } },
    { "g:silo", "Missile Silo", GROUP.icbm } } },
  { "Kapal", { { "n:kapal", "Kapal (SLBM / CPS / Tomahawk)" } } },
  { "Anti kapal", { { "CoastalLauncher", "Coastal Defense Launcher" }, { "ASBMLauncher", "ASBM Launcher" } } },
  { "Pesawat", { { "a:Cruise", "Cruise missile" }, { "a:ALBM", "ALBM" }, { "a:JDAM", "JDAM (terbang di atas musuh)" } } },
}
K.WEAPON_FILE = "bc_attack_senjata.txt"
K.AIR_DEFAULT_OFF = { ["a:Cruise"] = true, ["a:ALBM"] = true, ["a:JDAM"] = true }   -- new: off until ticked
local KEY_OF = {}   -- template -> key
for _, g in ipairs(WEAPON_GROUPS) do
  for _, o in ipairs(g[2]) do
    for _, t in ipairs(o[3] or { o[1] }) do
      if not o[1]:find("^[na]:") then KEY_OF[t] = o[1] end
    end
  end
end
local weaponOff = {}
do
  local okRead, saved = pcall(readfile, K.WEAPON_FILE)
  if okRead and type(saved) == "string" and saved:find("^v2") then
    for key in saved:gmatch("\n([^\n]+)") do weaponOff[key] = true end
  else
    for key in pairs(K.AIR_DEFAULT_OFF) do weaponOff[key] = true end
  end
end
local function weaponOn(key) return key == nil or not weaponOff[key] end
local function templateOn(t) return weaponOn(KEY_OF[t]) end
local function saveWeapons()
  local lines = { "v2" }
  for key in pairs(weaponOff) do lines[#lines + 1] = key end
  pcall(writefile, K.WEAPON_FILE, table.concat(lines, "\n"))
end

-- launcher yang tiap misilnya jadi entri sendiri (sama seperti fireBarrage di game)
local SEPARATE = {
  ["Typhon Launcher"] = true, ["Dark Eagle Launcher"] = true, ["Blackbeard Launcher"] = true,
  ["M270Launcher"] = true, ["ATACMS Cluster Launcher"] = true, ["Himars PrSM"] = true,
  ["CoastalLauncher"] = true, ["GLCM Launcher"] = true,
}

local alive, running = true, false
local conns = {}
local st = { target = nil, picking = false, loop = true, navy = true, navyMode = "cadangan", camLock = true, repair = true,
  status = "Choose an enemy to begin.", log = {}, serverMsg = "", repairMsg = "" }

local function current() return alive and G.BCAttackRun == RUN_ID end
local function note(msg)
  table.insert(st.log, 1, os.date("%H:%M:%S ") .. msg)
  while #st.log > 8 do table.remove(st.log) end
end
-- log file: jam lokal + serverTime (sama dengan cap waktu di log bccombat)
local logMade = nil   -- appendfile gagal kalau file belum ada: buat dulu dengan writefile
local function flog(msg)
  local line = ("%s %.2f %s\n"):format(os.date("%H:%M:%S"), workspace:GetServerTimeNow(), msg)
  if logMade == nil then
    local ok, has = pcall(isfile, K.LOG_FILE)
    logMade = ok and has == true
  end
  if logMade and pcall(appendfile, K.LOG_FILE, line) then return end
  logMade = pcall(writefile, K.LOG_FILE, line)
end
st.launched = setmetatable({}, { __mode = "k" })   -- launcher -> jumlah misil yang terlihat meluncur (MissileFlight)

-- ===== asap / jejak misil MATI (hanya di layar sendiri, supaya tidak lag) =====
-- Game membuat efek misil di workspace.MissileFlights: asap & contrail (ParticleEmitter), ribbon (Trail), Beam.
-- Dimatikan begitu muncul dan dijaga tetap mati kalau game menyalakannya lagi. Server tidak tersentuh. Pilihan disimpan.
-- Mode: "nyala" (asli game) | "asap" (asap/jejak mati) | "hilang" (misil terbang tidak digambar + efek mati)
K.SMOKE_FILE = "bc_attack_nosmoke.txt"
K.FX_CLASSES = { "ParticleEmitter", "Trail", "Beam", "Smoke", "Fire", "Light", "BillboardGui", "SurfaceGui" }
K.FX_NEXT = { nyala = "asap", asap = "hilang", hilang = "nyala" }
st.fxMode = "asap"
pcall(function()
  if not isfile(K.SMOKE_FILE) then return end
  local v = readfile(K.SMOKE_FILE)
  st.fxMode = v:find("hilang") and "hilang" or (v:find("nyala") or v:find("0")) and "nyala" or "asap"
end)
local fxHooked = setmetatable({}, { __mode = "k" })
local function isFx(d)
  for _, c in ipairs(K.FX_CLASSES) do if d:IsA(c) then return true end end
  return false
end
local function fxOff() return st.fxMode ~= "nyala" and current() end
local function killFx(d)
  if not fxOff() then return end
  if st.fxMode == "hilang" and (d:IsA("BasePart") or d:IsA("Decal") or d:IsA("Texture")) then
    d.LocalTransparencyModifier = 1      -- tidak digambar di layar sendiri; posisi tetap diurus game
    return
  end
  if not isFx(d) then return end
  d.Enabled = false
  if fxHooked[d] then return end
  fxHooked[d] = true
  d:GetPropertyChangedSignal("Enabled"):Connect(function()
    if fxOff() and d.Enabled then d.Enabled = false end
  end)
end
local function killAllFx()
  local folder = workspace:FindFirstChild("MissileFlights")
  for _, d in ipairs(folder and folder:GetDescendants() or {}) do pcall(killFx, d) end
end
task.spawn(function()
  local folder = workspace:WaitForChild("MissileFlights", 120)   -- dibuat script game saat mulai
  if not folder or not current() then return end
  table.insert(conns, folder.DescendantAdded:Connect(function(d) pcall(killFx, d) end))
  killAllFx()
end)

-- ===== rencana =====
local function resolve(name)
  local key = name:lower():gsub("[%s%-_%.]", "")
  for _, a in ipairs(ALIASES) do
    if key:sub(1, #a[1]) == a[1] then return a[2] end
  end
  return nil
end

-- "40 cruise + 59 karrar" -> { {count=40, name="cruise", templates={...}}, ... } atau nil, pesan error
local function parseLine(line)
  local parts = {}
  for chunk in line:gmatch("[^+]+") do
    -- "sisa" / "sisanya" = hanya sisa baris sebelumnya (yang lewat 99), tanpa launcher baru
    if chunk:lower():match("^%s*sisa%a*%s*$") then
      parts[#parts + 1] = { count = 0, name = "sisa", sisa = true }
      continue
    end
    local n, name = chunk:match("^%s*(%d+)%s*[xX]?%s*(.-)%s*$")
    local all = false
    if not n then   -- "semua shahed" / "all srbm" = semua launcher yang siap (ikut naik kalau HQ di-upgrade)
      name = chunk:lower():match("^%s*semua%s+(.-)%s*$") or chunk:lower():match("^%s*all%s+(.-)%s*$")
      all, n = name ~= nil, K.ALL_COUNT
    end
    if not n or not name or name == "" then return nil, "format salah: \"" .. chunk .. "\"" end
    local templates = resolve(name)
    if not templates then return nil, "jenis tidak dikenal: \"" .. name .. "\"" end
    parts[#parts + 1] = { count = tonumber(n), name = name, templates = templates, all = all, hyper = templates == GROUP.hyper }
  end
  return parts
end

local function parsePlan(text)
  local waves = {}
  for line in (text .. "\n"):gmatch("([^\n]*)\n") do
    if line:match("%S") then
      local parts, err = parseLine(line)
      if not parts then return nil, ("baris %d: %s"):format(#waves + 1, err) end
      waves[#waves + 1] = { text = line:match("^%s*(.-)%s*$"), parts = parts }
    end
  end
  if #waves == 0 then return nil, "rencana kosong" end
  return waves
end

-- ===== launcher siap (sama dengan readyLaunchers di game) =====
local function shotsOf(l)
  local t = l:GetAttribute("RoadTemplateName")
  local stored = tonumber(l:GetAttribute("RoundsLoadedStored"))
  if t == "Typhon Launcher" or t == "Blackbeard Launcher" or t == "GLCM Launcher" then return math.clamp(stored or 4, 1, 4) end
  if t == "CoastalLauncher" then return math.clamp(stored or 6, 1, 6) end
  if t == "M270Launcher" or t == "ATACMS Cluster Launcher" or t == "Himars PrSM" or t == "Dark Eagle Launcher" then
    return math.clamp(stored or 2, 1, 2)
  end
  if t == "Hades Launcher" or t == "B-Strike1000Launcher" or t == "B-STRIKE 2500 Launcher"
    or t == "B-STRIKE Hypersonic launcher" or t == "MdCN Launcher" then return 2 end
  return 1
end

-- cache launcher milik sendiri: sapu penuh PlacedRoads paling cepat tiap 20 dtk, model baru masuk lewat ChildAdded
local LAUNCHABLE = {}
for _, a in ipairs(ALIASES) do for _, t in ipairs(a[2]) do LAUNCHABLE[t] = true end end
for t in pairs(SEPARATE) do LAUNCHABLE[t] = true end
local myLaunch, myLaunchAt = {}, -math.huge
local function isMyLauncher(l)
  return l:IsA("Model") and l:GetAttribute("PlacementOwnerUserId") == lp.UserId and LAUNCHABLE[l:GetAttribute("RoadTemplateName")] == true
end
local function myLaunchers()
  if os.clock() - myLaunchAt > 20 then
    myLaunchAt = os.clock()
    local list = {}
    for _, l in ipairs(Placed:GetChildren()) do if isMyLauncher(l) then list[l] = true end end
    myLaunch = list
  end
  return myLaunch
end
table.insert(conns, Placed.ChildAdded:Connect(function(l) task.delay(1, function() if l.Parent == Placed and pcall(isMyLauncher, l) and isMyLauncher(l) then myLaunch[l] = true end end) end))
local function readyLaunchers(templates, used)
  local want, now, list = {}, workspace:GetServerTimeNow(), {}
  for _, t in ipairs(templates) do want[t] = true end
  for l in pairs(myLaunchers()) do
    if l.Parent == Placed and not used[l] and want[l:GetAttribute("RoadTemplateName")]
      and templateOn(l:GetAttribute("RoadTemplateName"))
      and l:GetAttribute("UnderConstruction") ~= true and l:GetAttribute("Destroyed") ~= true
      and not ((l:GetAttribute("ReloadingUntil") or 0) > now)
      and l:GetAttribute("MissileLoaded") ~= false and l:GetAttribute("AwaitingMissileStock") ~= true then
      list[#list + 1] = l
    end
  end
  table.sort(list, function(a, b) return a.Name < b.Name end)
  return list
end

-- tembakan siap & total (siap + masih reload) dari launcher yang belum dipakai putaran ini, dan detik reload terlama.
-- Launcher tanpa stok (AwaitingMissileStock) tidak dihitung: stok belum tentu datang, jadi tidak ditunggu.
local function shotsReady(templates, used)
  local want, now, ready, total, longest = {}, workspace:GetServerTimeNow(), 0, 0, 0
  for _, t in ipairs(templates) do want[t] = true end
  for l in pairs(myLaunchers()) do
    if l.Parent == Placed and not used[l] and want[l:GetAttribute("RoadTemplateName")]
      and templateOn(l:GetAttribute("RoadTemplateName"))
      and l:GetAttribute("UnderConstruction") ~= true and l:GetAttribute("Destroyed") ~= true
      and l:GetAttribute("AwaitingMissileStock") ~= true then
      local n = shotsOf(l)
      total = total + n
      local left = (l:GetAttribute("ReloadingUntil") or 0) - now
      if left > 0 then
        longest = math.max(longest, left + 1)
      elseif l:GetAttribute("MissileLoaded") == false then
        longest = math.max(longest, K.LOAD_GRACE)
      else
        ready = ready + n
      end
    end
  end
  return ready, total, longest
end

-- musuh keluar server = berhenti (PVP mati ditangani di MissileResult)
local function enemyGone()
  if running and st.enemyUid and not Players:GetPlayerByUserId(st.enemyUid) then
    st.stopReason, running = "musuh keluar dari server", false
  end
end

-- Gelombang menunggu launcher-nya selesai reload (maks K.READY_WAIT dtk) supaya urutan rencana tidak dilompati.
local function waitReady(index, wave, used)
  local t0, limit = os.clock(), nil
  while current() and running do
    local ready, need, longest = 0, 0, 0
    for _, part in ipairs(wave.parts) do
      if not part.sisa then
        local r, total, w = shotsReady(part.templates, used)
        ready, need, longest = ready + math.min(r, part.count), need + math.min(total, part.count), math.max(longest, w)
      end
    end
    if ready >= need then return end
    limit = limit or math.min(longest, K.READY_WAIT)   -- ditetapkan sekali: reload terlama saat mulai menunggu
    local left = limit - (os.clock() - t0)
    if left <= 0 then
      note(("G%d: tunggu reload %.0f dtk habis, tembak %d/%d yang siap"):format(index, limit, ready, need))
      return
    end
    st.status = ("Wave %d waits for reload: %d/%d ready (%.0f s at most)"):format(index, ready, need, left)
    enemyGone()
    task.wait(0.25)
  end
end

-- berat entri = jumlah sasaran: MIRV silo = #points, launcher 2 tembakan = 2
local function entryWeight(e) return e.points and #e.points or (e.point2 and 2 or 1) end
local function mirvOf(l) return math.max(tonumber(l:GetAttribute("MirvWarheads")) or 4, 1) end
-- entri untuk satu bagian: { {launcher, point[, point2]} ... }, jumlah misil yang didapat.
-- aim() memberi titik sasaran berikutnya (tiap misil bisa beda bangunan).
local function buildPart(part, aim, used, entries)
  if part.sisa then return 0 end
  local got = 0
  for _, l in ipairs(readyLaunchers(part.templates, used)) do
    if got >= part.count then break end
    local shots = math.min(shotsOf(l), part.count - got)
    local first = aim()
    if not first then break end        -- semua sasaran sudah kena batas maks per bangunan
    used[l] = true
    if l:GetAttribute("RoadTemplateName") == "MissileSilo" then
      -- silo: satu entri, hulu ledak MIRV ke sasaran berbeda (sama dengan fireBarrage game: points = {...})
      local e = { launcher = l, point = first, points = { first } }
      for _ = 2, mirvOf(l) do
        local p = aim()
        if not p then break end
        e.points[#e.points + 1] = p
      end
      entries[#entries + 1] = e
      shots = 1
    elseif SEPARATE[l:GetAttribute("RoadTemplateName")] then
      entries[#entries + 1] = { launcher = l, point = first }
      local n = 1
      for _ = 2, shots do
        local p = aim()
        if not p then break end
        entries[#entries + 1] = { launcher = l, point = p }
        n = n + 1
      end
      shots = n
    else
      local e = { launcher = l, point = first }
      if shots >= 2 then e.point2 = aim() end
      if shots >= 2 and not e.point2 then shots = 1 end
      entries[#entries + 1] = e
    end
    got = got + shots
  end
  return got
end

-- ===== sasaran tersebar di kota musuh =====
-- Urutan: AD -> radar -> launcher rudal -> semua bangunan lain dari yang termahal. Jalan tidak dihitung.
-- Tiap gelombang mulai lagi dari atas daftar, jadi AD selalu kebagian duluan; 1 misil per bangunan,
-- kalau misil lebih banyak dari bangunan, daftar diulang dari atas.
local AD_TEMPLATES = {}
for _, t in ipairs({ "Stinger MANPADS", "Mistral MANPADS", "Igla-S MANPADS", "AA Gun", "RapidFire", "M163 VADS",
  "CIWS", "Mistral Launcher", "VL MICA Launcher", "S-300 Launcher", "US PAC-2 Launcher", "PatriotPac2", "Pantsir",
  "Iron Dome", "Enduring Shield Launcher", "US PAC-3 MSE Launcher", "SAMP-TG", "S-400 Launcher", "PatriotPac3",
  "THAAD Launcher", "S-500Launcher", "Arrow3", "Aquilla Base Launcher" }) do AD_TEMPLATES[t] = true end
local LAUNCHER_TEMPLATES = {}
for _, a in ipairs(ALIASES) do for _, t in ipairs(a[2]) do LAUNCHER_TEMPLATES[t] = true end end
for t in pairs(SEPARATE) do LAUNCHER_TEMPLATES[t] = true end
local okCatalog, Catalog = pcall(function() return require(RS:WaitForChild("BuildCatalog", 5)) end)

-- prioritas & harga: AD (1) -> radar (2) -> launcher (3) -> sisanya (4) dari yang TERMAHAL (harga BuildCatalog).
-- Di dalam tiap prioritas juga yang termahal dulu (THAAD sebelum MANPADS). Jalan = nil (bukan sasaran).
local function catalogItem(template)
  local item = okCatalog and Catalog and Catalog.GetItemByTemplateName
    and select(2, pcall(Catalog.GetItemByTemplateName, template))
  return type(item) == "table" and item or nil
end
-- Sasaran serangan (beda dengan daftar auto repair di atas). AD: jarak jauh + menengah saja.
local TARGET_AD = {}
for _, t in ipairs({ "Mistral Launcher", "VL MICA Launcher", "Pantsir", "Iron Dome", "Enduring Shield Launcher",
  "S-300 Launcher", "US PAC-2 Launcher", "PatriotPac2", "US PAC-3 MSE Launcher", "PatriotPac3", "SAMP-TG",
  "S-400 Launcher", "THAAD Launcher", "S-500Launcher", "Arrow3", "Aquilla Base Launcher" }) do TARGET_AD[t] = true end
-- Launcher: rudal + drone kelas Geran-5 (Karrar, One Way Effector, Barracuda). Artileri & drone kecil bukan sasaran khusus.
local TARGET_LAUNCHER = {}
for t in pairs(LAUNCHER_TEMPLATES) do TARGET_LAUNCHER[t] = true end
for _, l in ipairs({ GROUP.shahed, GROUP.shahed236, { "M270Launcher", "ATACMS Cluster Launcher", "Himars PrSM",
  "Typhon Launcher", "Dark Eagle Launcher", "Blackbeard Launcher" } }) do
  for _, t in ipairs(l) do TARGET_LAUNCHER[t] = nil end
end
-- rank: 1 AD, 2 radar, 3 launcher, 4 gudang militer (bukan Large Military Factory), 5 sisanya
local rankCache = {}   -- template -> { rank, cost } / false (jalan); katalog cukup dibaca sekali per jenis
local function rankOf(template)
  local c = rankCache[template]
  if c == nil then
    local item = catalogItem(template)
    local category = item and item.category
    if category == "Roads" or (not category and tostring(template):lower():find("road")) then
      c = false
    else
      local cost = tonumber(item and item.cost) or 0
      local rank = TARGET_AD[template] and 1 or template == "Early Warning Radar" and 2 or TARGET_LAUNCHER[template] and 3
        or tostring(template):find("Warehouse") and 4 or 5
      c = { rank, cost }
    end
    rankCache[template] = c
  end
  if not c then return nil end
  return c[1], c[2]
end
local function byPriority(a, b)
  if a.rank ~= b.rank then return a.rank < b.rank end
  if a.cost ~= b.cost then return a.cost > b.cost end
  return a.name < b.name
end

local function enemyTargets(uid)
  local list = {}
  for _, b in ipairs(Placed:GetChildren()) do
    if b:IsA("Model") and b:GetAttribute("PlacementOwnerUserId") == uid and b:GetAttribute("Destroyed") ~= true then
      local rank, cost = rankOf(b:GetAttribute("RoadTemplateName"))
      local ok, cf = pcall(b.GetPivot, b)
      if rank and ok then
        list[#list + 1] = { rank = rank, cost = cost, pos = cf.Position, name = b.Name, model = b }
      end
    end
  end
  table.sort(list, byPriority)
  local nAd = 0
  for _, t in ipairs(list) do if t.rank == 1 then nAd = nAd + 1 end end
  return list, nAd
end

-- Sasaran untuk gelombang ini: hasil pindai (st.targets) dikurangi yang sudah hancur, ditambah bangunan
-- yang sekarang ter-load tapi belum ada di daftar. Bangunan yang tidak ter-load lagi tetap dipakai
-- (posisinya tidak berubah), jadi kamera tidak perlu tetap di kota musuh.
-- sapu penuh kota musuh paling cepat tiap 30 dtk; di antaranya cukup cek Destroyed pada daftar yang sudah ada
local liveCache = { uid = nil, at = -math.huge, list = {} }
local merged = { uid = nil, src = nil, at = nil, list = {} }   -- gabungan terurut (dibuat ulang hanya kalau sumbernya berubah)
local function currentTargets(uid)
  if liveCache.uid ~= uid or os.clock() - liveCache.at > 30 then
    liveCache.uid, liveCache.at, liveCache.list = uid, os.clock(), (enemyTargets(uid))
  end
  if merged.uid ~= uid or merged.src ~= st.targets or merged.at ~= liveCache.at then
    local seen, list = {}, {}
    for _, t in ipairs(liveCache.list) do seen[t.model] = true end
    for _, t in ipairs(st.targets or {}) do if not seen[t.model] then list[#list + 1] = t end end
    for _, t in ipairs(liveCache.list) do list[#list + 1] = t end
    table.sort(list, byPriority)
    merged.uid, merged.src, merged.at, merged.list = uid, st.targets, liveCache.at, list
  end
  -- tiap gelombang: buang yang sudah hancur, urutan tetap (tanpa sort ulang)
  local out = {}
  for _, t in ipairs(merged.list) do
    if not (t.model.Parent ~= nil and t.model:GetAttribute("Destroyed") == true) then out[#out + 1] = t end
  end
  return out
end

-- aim() untuk satu gelombang: tersebar kalau target = musuh, satu titik kalau target = klik peta.
-- AUTO: tiap 5 misil = misil, AA, termahal, gudang, termahal (20/20/40/20). AA / MISIL / TERMAHAL: kelompok itu dulu.
-- Anti dobel: bangunan yang sudah ditandai dilewati; semua tertandai -> putaran tanda berikutnya (maks K.MARK_MAX
-- kalau MAKS 3/BANGUNAN ON). Tanda (st.hits) & putaran (st.pass) direset saat LOAD.
local function byCost(l)
  table.sort(l, function(a, b) if a.cost ~= b.cost then return a.cost > b.cost end return a.name < b.name end)
  return l
end
local function makeAim()
  local single = st.target
  if st.enemyUid then
    local list = currentTargets(st.enemyUid)
    if #list > 0 then
      local ad, la, wh, other = {}, {}, {}, {}
      for _, t in ipairs(list) do
        if t.rank <= 2 then ad[#ad + 1] = t elseif t.rank == 3 then la[#la + 1] = t
        elseif t.rank == 4 then wh[#wh + 1] = t else other[#other + 1] = t end
      end
      byCost(other)
      local mode = st.aimMode or "auto"
      local slots, phase
      if mode == "mahal" then
        slots, phase = { byCost(table.clone(list)) }, ("TERMAHAL dulu (%d bangunan)"):format(#list)
      elseif mode == "aa" then
        slots, phase = { ad }, ("AA dulu (%d AD + radar)"):format(#ad)
      elseif mode == "misil" then
        slots, phase = { la }, ("MISIL dulu (%d launcher)"):format(#la)
      else
        slots, phase = { la, ad, other, wh, other },
          ("AUTO misil %d, AA %d, gudang %d, lainnya %d"):format(#la, #ad, #wh, #other)
      end
      local maxPass = st.markOn == false and math.huge or K.MARK_MAX
      st.hits = st.hits or setmetatable({}, { __mode = "k" })
      st.icbmHits = st.icbmHits or setmetatable({}, { __mode = "k" })
      st.pass = st.pass or 1
      local turn, idx = 0, {}
      -- cari di daftar l mulai dari posisi idx berikutnya; hanya bangunan yang tandanya < putaran sekarang
      local function pick(l, k)
        for _ = 1, #l do
          idx[k] = (idx[k] or 0) % #l + 1
          local t = l[idx[k]]
          if (st.hits[t.model] or 0) < st.pass then
            st.hits[t.model] = (st.hits[t.model] or 0) + 1
            return t.pos
          end
        end
      end
      -- ICBM musuh (MissileSilo, health 2500) selalu duluan di semua mode: tiap silo K.ICBM_HITS rudal pertama
      -- (user 2026-12-14). Sesudah itu silo dianggap sudah penuh tandanya, jadi tidak diincar lagi di putaran biasa.
      local silos = {}
      for _, t in ipairs(list) do if t.model:GetAttribute("RoadTemplateName") == "MissileSilo" then silos[#silos + 1] = t end end
      if #silos > 0 then phase = ("ICBM dulu (%d silo x%d) | "):format(#silos, K.ICBM_HITS) .. phase end
      phase = phase .. (" | tanda ke-%d%s"):format(st.pass, maxPass < math.huge and ("/" .. maxPass) or "")
      return function()
        for _, t in ipairs(silos) do
          local n = (st.icbmHits[t.model] or 0)
          if n < K.ICBM_HITS then
            st.icbmHits[t.model] = n + 1
            if n + 1 >= K.ICBM_HITS then st.hits[t.model] = math.max(st.hits[t.model] or 0, K.MARK_MAX) end
            return t.pos
          end
        end
        while st.pass <= maxPass do
          for _ = 1, #slots do
            turn = turn % #slots + 1
            local p = pick(slots[turn], turn)
            if p then return p end
          end
          local p = pick(list, "semua")     -- kelompok pilihan sudah tertandai semua: bangunan lain yang belum
          if p then return p end
          st.pass = st.pass + 1             -- semua bangunan sudah ditandai: putaran tanda berikutnya
        end
        return nil                          -- semua sudah kena batas maks per bangunan
      end, #list, phase
    end
  end
  return function() return single end, 1, nil
end

-- kirim entries[from..to] sebagai satu barrage
-- Batas volley: 100 proyektil per jendela ~20 dtk (pesan server "Volley limit reached: wait Ns ...").
local volleyLog = {}            -- { t, n } kiriman yang diterima
local function volleyUsed()
  local now, used, keep = os.clock(), 0, {}
  for _, v in ipairs(volleyLog) do
    if now - v.t < K.VOLLEY_WINDOW then keep[#keep + 1] = v used = used + v.n end
  end
  volleyLog = keep
  return used
end
local function weightOf(list)
  local n = 0
  for _, e in ipairs(list) do n = n + entryWeight(e) end
  return n
end
local function launcherReady(l)
  return l.Parent == Placed and l:GetAttribute("Destroyed") ~= true and l:GetAttribute("UnderConstruction") ~= true
    and not ((l:GetAttribute("ReloadingUntil") or 0) > workspace:GetServerTimeNow())
    and l:GetAttribute("MissileLoaded") ~= false and l:GetAttribute("AwaitingMissileStock") ~= true
end
-- kirim satu kiriman sampai DITERIMA server (tunggu giliran volley, ulang kalau kena volley limit)
local function sendAccepted(chunk, n)
  for try = 1, 40 do
    -- tunggu giliran: jatah 100 per jendela, sisa server dari pesan terakhir
    while current() and running do
      local wait = math.max(0, (st.volleyUntil or 0) - os.clock())
      if volleyUsed() + n > K.VOLLEY_MAX and volleyLog[1] then
        wait = math.max(wait, K.VOLLEY_WINDOW - (os.clock() - volleyLog[1].t))
      end
      if wait <= 0 then break end
      st.status = ("Game launch limit: %.0f s until the next %d missiles"):format(wait, n)
      task.wait(math.min(wait, 0.5))
    end
    if not (current() and running) then return false end
    local t0 = os.clock()
    flog(("KIRIM G%s %d proyektil (%d launcher)"):format(tostring(st.waveNo or "?"), n, #chunk))
    local ok, err = pcall(Volley.FireServer, Volley, chunk)
    if not ok then note("GAGAL kirim: " .. tostring(err)) flog("GAGAL kirim: " .. tostring(err)) return false end
    -- jawaban server dicek tiap frame, paling lama 0,4 dtk
    while os.clock() - t0 < 0.4 and not (st.volleyAt and st.volleyAt >= t0) and current() and running do task.wait() end
    if not (st.volleyAt and st.volleyAt >= t0) then
      volleyLog[#volleyLog + 1] = { t = t0, n = n }
      return true
    end
    note(("volley limit, kirim ulang %d proyektil sesudah %.0f dtk"):format(n, math.max(0, (st.volleyUntil or 0) - os.clock())))
  end
  return false
end
-- tunggu isi kiriman benar-benar meluncur. Jam "macet" berhenti selama server mengunci volley.
-- Hasil: entri yang belum meluncur tapi launchernya masih siap (untuk dikirim ulang).
local function launchedSince(e, base)
  local l = e.launcher
  return (st.launched[l] or 0) > base.flights[l] or (l:GetAttribute("ReloadingUntil") or 0) ~= base.reload[l]
    or l:GetAttribute("MissileLoaded") == false
end
local function waitQueue(chunk, base, since)
  local t0, lastMove, lastDone = os.clock(), os.clock(), -1
  -- kunci yang terjadi sejak kiriman pertama baris ini (juga saat bagian PARALEL berikutnya masih dikirim)
  local done, sawLock = 0, (st.volleyAt or -math.huge) >= (since or math.huge)
  while current() and running do
    done = 0
    for _, e in ipairs(chunk) do
      if launchedSince(e, base) then done = done + 1 end
    end
    if done >= #chunk then break end
    local locked = (st.volleyUntil or 0) > os.clock()
    sawLock = sawLock or locked
    if done ~= lastDone or locked then lastDone, lastMove = done, os.clock() end
    if os.clock() - lastMove > K.QUEUE_STALL or os.clock() - t0 > K.QUEUE_MAX then break end
    st.status = ("Wave %s: %d/%d launchers fired%s"):format(tostring(st.waveNo or "?"), done, #chunk,
      locked and (" (server kunci volley %.0f dtk)"):format((st.volleyUntil or 0) - os.clock()) or "")
    task.wait(0.1)
  end
  -- kirim ulang hanya kalau server sempat mengunci (antrean batal); tanpa kunci = deteksi meleset, bukan batal
  local left = {}
  for _, e in ipairs(chunk) do
    if sawLock and not launchedSince(e, base) and launcherReady(e.launcher) then left[#left + 1] = e end
  end
  flog(("KELUAR G%s %d/%d launcher dalam %.1f dtk%s, kirim ulang %d"):format(
    tostring(st.waveNo or "?"), done, #chunk, os.clock() - t0, sawLock and " (sempat dikunci)" or "", #left))
  return left
end
-- launcher yang di server keluar satu per satu (drone & cruise, ~2/dtk per antrean): hanya ini yang dipecah PARALEL.
-- Balistik sudah keluar hampir seketika; kalau ikut dipecah malah lebih sering kena kunci volley.
local SLOW = {}
for _, g in ipairs({ GROUP.shahed, GROUP.shahed236, GROUP.karrar, GROUP.cruise }) do
  for _, t in ipairs(g) do SLOW[t] = true end
end
local function hasSlow(chunk)
  for _, e in ipairs(chunk) do if SLOW[e.launcher:GetAttribute("RoadTemplateName")] then return true end end
  return false
end
-- bagi entri ke k bagian dengan bobot proyektil kurang lebih sama (launcher 2 tembakan = 2)
local function splitChunk(chunk, k)
  local parts, load = {}, {}
  for i = 1, math.max(1, math.min(k, #chunk)) do parts[i], load[i] = {}, 0 end
  for _, e in ipairs(chunk) do
    local best = 1
    for i = 2, #parts do if load[i] < load[best] then best = i end end
    parts[best][#parts[best] + 1] = e
    load[best] = load[best] + entryWeight(e)
  end
  return parts
end
-- satu kiriman: kirim (PARALEL) -> tunggu antrean habis -> yang tidak keluar dikirim ulang dulu (urutan baris tetap)
local function sendBarrage(entries, from, to, final)
  local chunk = {}
  for j = from, to do chunk[#chunk + 1] = entries[j] end
  if #chunk == 0 or not (current() and running) then return 0 end
  local n, base = weightOf(chunk), { flights = {}, reload = {} }
  for _, e in ipairs(chunk) do
    base.flights[e.launcher] = st.launched[e.launcher] or 0
    base.reload[e.launcher] = e.launcher:GetAttribute("ReloadingUntil") or 0
  end
  local refused, sentAt = {}, os.clock()
  for _, part in ipairs(splitChunk(chunk, hasSlow(chunk) and K.PARALLEL or 1)) do
    if not sendAccepted(part, weightOf(part)) then
      for _, e in ipairs(part) do refused[#refused + 1] = e end
    end
  end
  local left = (#refused < #chunk) and waitQueue(chunk, base, sentAt) or {}
  for _, e in ipairs(refused) do left[#left + 1] = e end   -- tidak diterima server = belum meluncur
  if #left > 0 then
    if final then
      note(("%d launcher tetap tidak meluncur, dilewati"):format(#left))
    else
      -- jangan menahan baris berikut: ditembak sesudah baris hyper (atau di akhir putaran)
      st.tail = st.tail or {}
      for _, e in ipairs(left) do st.tail[#st.tail + 1] = e end
      note(("G%s: %d launcher tidak meluncur, ditembak sesudah hypersonic"):format(tostring(st.waveNo or "?"), #left))
    end
  end
  return n - weightOf(left)
end
-- tembak sekali semua yang tadi gagal keluar (dibagi per 99); gagal lagi = dilewati
local function fireTail()
  local list = {}
  for _, e in ipairs(st.tail or {}) do
    if e.launcher.Parent and launcherReady(e.launcher) then list[#list + 1] = e end
  end
  st.tail = {}
  if #list == 0 then return 0 end
  st.waveNo = "ulang"
  flog(("ULANG %d launcher yang tadi gagal keluar"):format(#list))
  local sent, i = 0, 1
  while i <= #list and current() and running do
    local j, sum = i, 0
    while j <= #list and sum + entryWeight(list[j]) <= K.BARRAGE_LIMIT do
      sum, j = sum + entryWeight(list[j]), j + 1
    end
    sent = sent + sendBarrage(list, i, j - 1, true)
    i = j
  end
  note(("ULANG: %d proyektil yang tadi gagal keluar"):format(sent))
  return sent
end
-- ===== ANTI KAPAL: kapal musuh masuk jarak -> Coastal (Yakhont) / ASBM langsung ditembak =====
K.SHIP_FILE = "bc_attack_antikapal.txt"
K.SHIP_TEMPLATES = { "CoastalLauncher", "ASBMLauncher" }
K.SHIP_RANGE = { CoastalLauncher = { 100, 1500 } }   -- batas game; ASBM tanpa batas
K.SHIP_PER_TARGET = 6      -- misil per kapal sekali tembak (1 Coastal = 6 tabung)
K.SHIP_COOLDOWN = 20       -- dtk sebelum kapal yang sama ditembak lagi
K.SHIP_TICK = 1
st.antiShip, st.shipRange = false, 1500
pcall(function()
  if isfile(K.AIM_FILE) then
    local v = readfile(K.AIM_FILE):match("%a+")
    if K.AIM_NEXT[v] then st.aimMode = v end
  end
end)
pcall(function()
  if not isfile(K.SHIP_FILE) then return end
  local on, r = readfile(K.SHIP_FILE):match("^(%d)%s+(%d+)")
  st.antiShip, st.shipRange = on == "1", tonumber(r) or 1500
end)
local function enemyShips()
  local list, ships = {}, workspace:FindFirstChild("Ships")
  local skip = { total = 0, sekutu = 0, pvp = 0, selam = 0 }
  local allies = "," .. tostring(lp:GetAttribute("AlliedUserIds") or "") .. ","
  for _, sh in ipairs(ships and ships:GetChildren() or {}) do
    local owner, state, motion = sh:GetAttribute("OwnerUserId"), sh:GetAttribute("ShipState"), sh:GetAttribute("ShipMotion")
    local mine = owner == lp.UserId and sh:GetAttribute("Faction") ~= "Hostile"
    local submerged = sh:GetAttribute("Submarine") == true and typeof(motion) == "Vector3" and motion.Z > 1.5
    if not mine and sh:GetAttribute("Destroyed") ~= true then skip.total = skip.total + 1 end
    if not mine and allies:find("," .. tostring(owner) .. ",", 1, true) then skip.sekutu = skip.sekutu + 1 end
    if not mine and submerged then skip.selam = skip.selam + 1 end
    if not mine and not allies:find("," .. tostring(owner) .. ",", 1, true) and sh:GetAttribute("Destroyed") ~= true
      and typeof(state) == "Vector3" and not submerged then
      local p = owner and Players:GetPlayerByUserId(owner)
      if p and p:GetAttribute("PvpEnabled") ~= true then skip.pvp = skip.pvp + 1 end
      if not p or p:GetAttribute("PvpEnabled") == true then
        local ok, cf = pcall(sh.GetPivot, sh)
        list[#list + 1] = { ship = sh, pos = Vector2.new(state.X, state.Y), y = ok and cf.Position.Y or 0,
          who = p and (tostring(p:GetAttribute("CountryName") or "") ~= "" and p:GetAttribute("CountryName") or p.DisplayName) or "musuh" }
      end
    end
  end
  return list, skip
end
-- alasan anti kapal diam: dicatat sekali tiap alasannya berubah
local function shipWhy(msg)
  if msg == st.shipWhy then return end
  st.shipWhy = msg
  if msg then note("ANTI KAPAL " .. msg) flog("ANTI KAPAL " .. msg) end
end
-- launcher anti kapal milik sendiri: jumlah & kenapa tidak siap
local function shipLauncherInfo()
  local now, c = workspace:GetServerTimeNow(), { Coastal = 0, ASBM = 0, hancur = 0, stok = 0, reload = 0 }
  for l in pairs(myLaunchers()) do
    local t = l:GetAttribute("RoadTemplateName")
    if l.Parent == Placed and (t == "CoastalLauncher" or t == "ASBMLauncher") then
      c[t == "CoastalLauncher" and "Coastal" or "ASBM"] = c[t == "CoastalLauncher" and "Coastal" or "ASBM"] + 1
      if l:GetAttribute("Destroyed") == true or l:GetAttribute("UnderConstruction") == true then c.hancur = c.hancur + 1
      elseif l:GetAttribute("AwaitingMissileStock") == true then c.stok = c.stok + 1
      elseif (l:GetAttribute("ReloadingUntil") or 0) > now or l:GetAttribute("MissileLoaded") == false then c.reload = c.reload + 1 end
    end
  end
  return c
end
local shipHit = setmetatable({}, { __mode = "k" })   -- kapal -> os.clock terakhir ditembak
local function antiShipTick(waitTurn)   -- waitTurn: dipanggil runPlan sesudah baris hyper, tunggu jatah volley
  if not (st.antiShip and current()) then shipWhy(nil) return end
  if lp:GetAttribute("PvpEnabled") ~= true then shipWhy("diam: PVP kamu mati") return end
  local function turnFree(n)
    local t0 = os.clock()
    while current() do
      if (st.volleyUntil or 0) <= os.clock() and volleyUsed() + n <= K.VOLLEY_MAX then return true end
      if not waitTurn or os.clock() - t0 > 25 then return false end
      task.wait(0.25)
    end
    return false
  end
  if not turnFree(1) then return end
  local targets, skip = enemyShips()
  if #targets == 0 then
    shipWhy(("diam: tidak ada kapal musuh yang bisa ditembak (terlihat %d, sekutu %d, PVP mati %d, menyelam %d)")
      :format(skip.total, skip.sekutu, skip.pvp, skip.selam))
    return
  end
  local launchers = readyLaunchers(K.SHIP_TEMPLATES, {})
  if #launchers == 0 then
    local c = shipLauncherInfo()
    shipWhy(c.Coastal + c.ASBM == 0 and "diam: kamu tidak punya Coastal / ASBM"
      or ("diam: Coastal %d, ASBM %d, tapi tidak ada yang siap (stok kosong %d, reload %d, hancur %d)")
        :format(c.Coastal, c.ASBM, c.stok, c.reload, c.hancur))
    return
  end
  local entries, used, hit = {}, {}, {}
  for _, t in ipairs(targets) do
    if os.clock() - (shipHit[t.ship] or -math.huge) >= K.SHIP_COOLDOWN then
      local n, point = 0, Vector3.new(t.pos.X, t.y, t.pos.Y)
      for _, l in ipairs(launchers) do
        if n >= K.SHIP_PER_TARGET then break end
        local ok, cf = pcall(l.GetPivot, l)
        local r = K.SHIP_RANGE[l:GetAttribute("RoadTemplateName")]
        local d = ok and (Vector2.new(cf.Position.X, cf.Position.Z) - t.pos).Magnitude
        if not used[l] and d and d >= (r and r[1] or 0) and d <= math.min(st.shipRange, r and r[2] or math.huge) then
          used[l] = true
          local shots = math.min(shotsOf(l), K.SHIP_PER_TARGET - n)
          if SEPARATE[l:GetAttribute("RoadTemplateName")] then
            for _ = 1, shots do entries[#entries + 1] = { launcher = l, point = point } end
          else
            shots = 1
            entries[#entries + 1] = { launcher = l, point = point }
          end
          n = n + shots
        end
      end
      if n > 0 then hit[#hit + 1] = { t = t, n = n } end
    end
  end
  if #entries == 0 then
    -- terdekat dari launcher siap mana pun (Coastal maks 1500 stud dari game)
    local best = math.huge
    for _, t in ipairs(targets) do
      for _, l in ipairs(launchers) do
        local ok, cf = pcall(l.GetPivot, l)
        if ok then best = math.min(best, (Vector2.new(cf.Position.X, cf.Position.Z) - t.pos).Magnitude) end
      end
    end
    local onlyCoastal = true
    for _, l in ipairs(launchers) do if l:GetAttribute("RoadTemplateName") ~= "CoastalLauncher" then onlyCoastal = false end end
    shipWhy(("diam: %d kapal musuh, terdekat %.0f stud%s"):format(#targets, best,
      onlyCoastal and " (Coastal hanya 100-1500 stud, ASBM siap 0)" or " (di luar jarak / jeda 20 dtk per kapal)"))
    return
  end
  if not turnFree(#entries) then return end
  st.shipFireAt = os.clock()
  local ok = pcall(Volley.FireServer, Volley, entries)
  if not ok then return end
  volleyLog[#volleyLog + 1] = { t = os.clock(), n = #entries }
  st.shipWhy = nil
  for _, h in ipairs(hit) do
    shipHit[h.t.ship] = os.clock()
    local kind = h.t.ship:GetAttribute("ShipKind") or h.t.ship.Name
    note(("ANTI KAPAL: %d misil -> %s (%s)"):format(h.n, tostring(kind), h.t.who))
    flog(("ANTI KAPAL %d misil -> %s milik %s"):format(h.n, tostring(kind), h.t.who))
  end
end
task.spawn(function()
  while current() do
    if running and st.reserveSlbm then
      shipWhy(st.antiShip and "menunggu: menembak sesudah baris hyper" or nil)
    else
      pcall(antiShipTick)
    end
    task.wait(K.SHIP_TICK)
  end
end)

-- ===== cadangan kapal: tutup kekurangan launcher darat (rusak / repair / reload) =====
-- Sama dengan tombol fire kapal di game: NavalRemotes.Fire {ships={kapal}, weapon, target, rounds=1}
-- per sasaran. Hanya kapal sendiri yang aktif, tidak hancur, masih punya amunisi, dan sasaran dalam jangkauan.
local function shipPos(ship)
  local s = ship:GetAttribute("ShipState")
  if typeof(s) == "Vector3" then return Vector2.new(s.X, s.Y) end
  local ok, cf = pcall(ship.GetPivot, ship)
  return ok and Vector2.new(cf.Position.X, cf.Position.Z) or nil
end

local function navyShooters(only)
  local list, ships = {}, workspace:FindFirstChild("Ships")
  for _, ship in ipairs(ships and ships:GetChildren() or {}) do
    local readiness = ship:GetAttribute("Readiness")
    if ship:GetAttribute("OwnerUserId") == lp.UserId and ship:GetAttribute("Destroyed") ~= true
      and (readiness == nil or readiness == "Active") then
      local motion = ship:GetAttribute("ShipMotion")
      local submerged = ship:GetAttribute("Submarine") == true and typeof(motion) == "Vector3" and motion.Z > 1.5
      for _, w in ipairs(K.NAVY_WEAPONS) do
        local ammo = tonumber(ship:GetAttribute("Ammo_" .. w)) or 0
        -- aturan game: Tomahawk tidak bisa dari kapal selam yang menyelam; SLBM/CPS boleh dari kapal mana pun (Zumwalt)
        if ammo > 0 and weaponOn("n:kapal") and not (w == "Tomahawk" and submerged) and (not only or only(w)) then
          list[#list + 1] = { ship = ship, weapon = w, ammo = ammo, pos = shipPos(ship) }
        end
      end
    end
  end
  return list
end

local function navyFire(count, aim, only)
  local remotes = RS:FindFirstChild("NavalRemotes")
  local fire = remotes and remotes:FindFirstChild("Fire")
  if count <= 0 or not fire then return 0 end
  local shooters, sent = navyShooters(only), 0
  for _ = 1, count do
    if not (current() and running) then break end
    local point = aim()
    if not point then break end
    local pick
    for _, s in ipairs(shooters) do
      local range = K.NAVY_RANGE[s.weapon]
      local d = s.pos and (s.pos - Vector2.new(point.X, point.Z)).Magnitude
      if s.ammo > 0 and d and d >= range[1] and d <= range[2] then pick = s break end
    end
    if not pick then break end
    local ok = pcall(fire.FireServer, fire, { ships = { pick.ship }, weapon = pick.weapon, target = point, rounds = 1 })
    if ok then pick.ammo, sent = pick.ammo - 1, sent + 1 end
  end
  return sent
end
-- PESAWAT: tiap gelombang, tiap pesawatmu yang punya amunisi senjata yang dicentang menembak 1 ke sasaran berikutnya
-- (sama dengan tombol CRUISE MISSILE / ALBM / JDAM di game: HeliRemotes.Order {action, units, target, rounds = 1})
local AIR_KINDS = { { "a:Cruise", "Cruise", "Cruise" }, { "a:ALBM", "ALBM", "Ballistic" }, { "a:JDAM", "JDAM", "Bomb" } }
local struck = setmetatable({}, { __mode = "k" })   -- jet -> { ammo = ticked ammo when ordered, at = clock }
local function tickedAmmo(jet)
  local ammo, carries = 0, false
  for _, k in ipairs(AIR_KINDS) do
    if weaponOn(k[1]) and (tonumber(jet:GetAttribute("AmmoMax_" .. k[2])) or 0) > 0 then
      carries = true
      ammo = ammo + (tonumber(jet:GetAttribute("Ammo_" .. k[2])) or 0)
    end
  end
  return ammo, carries
end
local function airFire(aim)
  local remotes = RS:FindFirstChild("HeliRemotes")
  local order = remotes and remotes:FindFirstChild("Order")
  local folder = workspace:FindFirstChild("Helicopters")
  if not (order and folder) then return 0 end
  local any = false
  for _, k in ipairs(AIR_KINDS) do any = any or weaponOn(k[1]) end
  if not any then return 0 end
  local sent = 0
  for _, jet in ipairs(folder:GetChildren()) do
    if not (current() and running) then break end
    if jet:GetAttribute("OwnerUserId") == lp.UserId and jet:GetAttribute("Destroyed") ~= true then
      for _, k in ipairs(AIR_KINDS) do
        if weaponOn(k[1]) and (tonumber(jet:GetAttribute("Ammo_" .. k[2])) or 0) > 0 then
          local point = aim()
          if not point then return sent end
          if pcall(order.FireServer, order, { action = k[3], units = { jet }, target = point, rounds = 1 }) then
            sent = sent + 1
            struck[jet] = { ammo = (tickedAmmo(jet)), at = os.clock() }
          end
          break   -- one order per aircraft per wave
        end
      end
    end
  end
  return sent
end
-- JET: ALBM otomatis + pulang ke pangkalan saat amunisi yang dicentang habis
-- Loadout = jendela Loadout game: HeliRemotes.Base(pangkalan, "Loadout", HomeSpot, kode). ALBM (kode B) hanya muat di
-- stasiun 3 dan 9 = F-35B (JetWeapons). Stasiun lain tetap seperti sekarang; misil baru dimuat di pangkalan (1 tiap 3 dtk).
K.JET_EVERY = 60
K.JET_STRIKE_MAX = 90   -- seconds after a strike order before a jet is sent back over its base anyway
local function isF35(jet)
  local k = tostring(jet:GetAttribute("HeliKind") or "")
  return k == "F35B" or k == "F" or k:find("F%-35") ~= nil
end
local function withAlbm(code)
  local st9 = {}
  for n, c in tostring(code or "2A3J4J5A6G7A8J9J10A"):gmatch("(%d+)(%u)") do st9[tonumber(n)] = c end
  if st9[3] == "B" and st9[9] == "B" then return nil end
  st9[3], st9[9] = "B", "B"
  local keys, out = {}, {}
  for n in pairs(st9) do keys[#keys + 1] = n end
  table.sort(keys)
  for _, n in ipairs(keys) do out[#out + 1] = n .. st9[n] end
  return table.concat(out)
end
local returned = setmetatable({}, { __mode = "k" })
local function jetTick(equip)
  local remotes = RS:FindFirstChild("HeliRemotes")
  local base, order = remotes and remotes:FindFirstChild("Base"), remotes and remotes:FindFirstChild("Order")
  local folder = workspace:FindFirstChild("Helicopters")
  if not (folder and order) then return end
  for _, jet in ipairs(folder:GetChildren()) do
    if jet:GetAttribute("OwnerUserId") == lp.UserId and jet:GetAttribute("Destroyed") ~= true then
      -- 1. ALBM on every F-35B
      if equip and base and isF35(jet) then
        local code = withAlbm(jet:GetAttribute("JetLoadout"))
        local home, spot = jet:FindFirstChild("HomeBase"), tonumber(jet:GetAttribute("HomeSpot"))
        if code and home and home:IsA("ObjectValue") and home.Value and spot then
          if pcall(base.FireServer, base, home.Value, "Loadout", spot, code) then
            note(("jet %s: loadout ALBM (%s)"):format(jet.Name, code))
          end
          task.wait(0.4)   -- remote rate 3/s
        end
      end
      -- 2. out of every ticked air weapon: straight back to base (once, until it has ammo again)
      -- only jets that carry a ticked strike weapon (AmmoMax_ > 0) and are in the air (HeliMode Flying / Hover):
      -- parked jets keep reloading, fighters on a CAP / escort flight plan (air-to-air only) keep flying
      local ammo, carries = tickedAmmo(jet)
      local mode = jet:GetAttribute("HeliMode")
      local flying = mode == "Flying" or mode == "Hover"
      if carries and flying and ammo <= 0 and not returned[jet] then
        struck[jet] = nil
        if pcall(order.FireServer, order, { action = "Return", units = { jet } }) then
          returned[jet] = true
          note(("jet %s: amunisi habis, pulang ke pangkalan"):format(jet.Name))
        end
      elseif struck[jet] and flying and ammo > 0 and (ammo < struck[jet].ammo or os.clock() - struck[jet].at > K.JET_STRIKE_MAX) then
        -- its missile is out (or the strike took too long): wait over its own base for the next wave
        local home = jet:FindFirstChild("HomeBase")
        local okPos, pos = pcall(function() return home.Value:GetPivot().Position end)
        if okPos and pos and pcall(order.FireServer, order, { action = "Move", orders = { { unit = jet, position = pos } } }) then
          note(("jet %s: sisa amunisi %d, menunggu di atas pangkalan"):format(jet.Name, ammo))
        end
        struck[jet] = nil
      elseif ammo > 0 then
        returned[jet] = nil
      end
    end
  end
end
task.spawn(function()
  local lastEquip = -math.huge
  while current() do
    local equip = weaponOn("a:ALBM") and os.clock() - lastEquip >= K.JET_EVERY
    if equip then lastEquip = os.clock() end
    pcall(jetTick, equip)
    task.wait(5)
  end
end)
-- SLBM (CPS di Zumwalt) khusus baris hyper; cadangan / ikut serang memakai senjata kapal lainnya
local function onlySlbm(w) return w == "SLBM" end
local function backupWeapon(w) return not (st.reserveSlbm and w == "SLBM") end

-- Satu gelombang: sisa gelombang sebelumnya (carry) + launcher gelombang ini.
-- Tembak per 99. Kalau totalnya lewat 99, sisanya TIDAK ditembak sendiri tapi ikut barrage gelombang
-- berikutnya (contoh: 104 -> 99 sekarang, 5 ikut 12 hypers = 17). Gelombang terakhir menembak semuanya.
local function fireWave(index, wave, aim, used, carry, isLast)
  local entries, summary = carry, {}
  local fromCarry, short, slbmWant = #carry, 0, 0
  for _, part in ipairs(wave.parts) do
    local got = buildPart(part, aim, used, entries)
    if part.sisa then
      local n = 0
      for _, e in ipairs(carry) do n = n + entryWeight(e) end
      summary[#summary + 1] = ("sisa %d proyektil"):format(n)
    elseif part.all then
      summary[#summary + 1] = ("%s %d (semua)"):format(part.name, got)
      if part.hyper then slbmWant = K.ALL_COUNT end
    else
      summary[#summary + 1] = ("%s %d/%d"):format(part.name, got, part.count)
      if part.hyper then slbmWant = slbmWant + (part.count - got) else short = short + (part.count - got) end
    end
  end
  -- batas game = 99 SASARAN per kiriman (launcher 2 tembakan = 2 sasaran)
  local weight = entryWeight
  local limit, sent, i, total = K.BARRAGE_LIMIT, 0, 1, 0
  for _, e in ipairs(entries) do total = total + weight(e) end
  local overflow = total > limit
  while current() and running do
    local j, sum = i, 0
    while j <= #entries and sum + weight(entries[j]) <= limit do sum, j = sum + weight(entries[j]), j + 1 end
    if j > #entries then break end      -- sisanya kurang dari satu kiriman penuh
    sent = sent + sendBarrage(entries, i, j - 1)
    i = j
    task.wait(K.CHUNK_GAP)
  end
  local rest, nextCarry = #entries - i + 1, {}
  if rest > 0 and overflow and not isLast then
    for j = i, #entries do nextCarry[#nextCarry + 1] = entries[j] end
  elseif rest > 0 and current() and running then
    sent = sent + sendBarrage(entries, i, #entries)
  end
  -- baris hyper: SLBM/CPS kapal ikut ("semua" = semua amunisi SLBM, angka = tutup kekurangan hypersonic darat)
  local slbm = 0
  if slbmWant > 0 and current() and running then
    slbm = navyFire(math.min(slbmWant, K.ALL_COUNT), aim, onlySlbm)
    if slbmWant < K.ALL_COUNT then short = short + (slbmWant - slbm) end
  end
  local navy = (st.navyMode ~= "off" and short > 0 and current() and running) and navyFire(short, aim, backupWeapon) or 0
  if st.navyMode == "ikut" and current() and running then
    local extra = 0
    for _ in ipairs(navyShooters(backupWeapon)) do extra = extra + 1 end
    navy = navy + navyFire(extra, aim, backupWeapon)
  end
  local air = (current() and running) and airFire(aim) or 0
  note(("G%d: %s | tembak %d%s%s%s"):format(index, table.concat(summary, ", "), sent,
    fromCarry > 0 and (" (+%d sisa sebelumnya)"):format(fromCarry) or "",
    #nextCarry > 0 and (", %d ikut gelombang berikut"):format(#nextCarry) or "",
    short > 0 and (" | kurang %d, kapal %d"):format(short, navy) or "")
    .. (slbm > 0 and (" | SLBM kapal %d"):format(slbm) or "") .. (air > 0 and (" | pesawat %d"):format(air) or ""))
  return sent + navy + slbm + air, nextCarry
end

-- satu putaran = semua baris dari atas ke bawah. Mode ulang: putar terus sampai BERHENTI ditekan.
-- cek awal: baris yang tidak punya launcher / stok sama sekali dicatat (biar ketahuan sebelum perang)
local function precheck(waves)
  local empty = {}
  st.reserveSlbm = false
  for i, wave in ipairs(waves) do
    for _, part in ipairs(wave.parts) do
      if part.hyper then st.reserveSlbm = true end
      if not part.sisa then
        local _, total = shotsReady(part.templates, {})
        if part.hyper then
          for _, sh in ipairs(navyShooters(onlySlbm)) do total = total + sh.ammo end
        end
        if total == 0 then empty[#empty + 1] = ("G%d %s"):format(i, part.name) end
      end
    end
  end
  note(#empty > 0 and ("Cek rencana: KOSONG " .. table.concat(empty, ", ")) or "Cek rencana: semua baris punya launcher")
end

local function runPlan(waves, gap)
  local round = 0
  st.stopReason = nil
  flog(("=== SERANG %s, %d baris: %s"):format(tostring(st.enemyName or st.enemyUid or "titik peta"), #waves,
    table.concat((function() local t = {} for _, w in ipairs(waves) do t[#t + 1] = w.text end return t end)(), " / ")))
  precheck(waves)
  if st.enemyUid and st.camLock and st.holdCam then pcall(st.holdCam) end
  repeat
    round = round + 1
    local fired, used, carry = 0, {}, {}   -- used: launcher yang sudah dipakai di putaran ini
    st.tail = {}                           -- yang gagal keluar putaran ini (ditembak sesudah baris hyper)
    for i, wave in ipairs(waves) do
      enemyGone()
      if not (current() and running) then break end
      st.status = ("Round %d, wave %d/%d: %s"):format(round, i, #waves, wave.text)
      waitReady(i, wave, used)
      if not (current() and running) then break end
      st.waveNo = i
      local aim, _, phase = makeAim()   -- daftar sasaran disegarkan tiap gelombang (bangunan hancur dilewati)
      if phase then note(("G%d sasaran: %s"):format(i, phase)) end
      local sent
      sent, carry = fireWave(i, wave, aim, used, carry, i == #waves)
      -- sesudah semua hypersonic keluar: yang tadi gagal keluar, lalu anti kapal
      local hyperLine = false
      for _, part in ipairs(wave.parts) do if part.hyper then hyperLine = true end end
      if hyperLine and current() and running then sent = sent + fireTail() end
      if hyperLine and st.antiShip and current() and running then pcall(antiShipTick, true) end
      fired = fired + sent
      if sent > 0 and (i < #waves or st.loop) then task.wait(gap) end
    end
    if current() and running then fired = fired + fireTail() end   -- tanpa baris hyper / gagal sesudahnya
    if st.loop and fired == 0 and current() and running then
      st.status = ("Round %d: everything is reloading, %d s..."):format(round, K.IDLE_WAIT)
      task.wait(K.IDLE_WAIT)
    end
  until not (st.loop and current() and running)
  if st.releaseCam then pcall(st.releaseCam) end
  if st.stopReason then note("BERHENTI: " .. st.stopReason) end
  st.status = st.stopReason and ("Stopped by itself: " .. st.stopReason)
    or (running and "Finished." or "Stopped.")
  running = false
end

-- ===== auto repair: launcher rudal & AD milik sendiri yang hancur =====
-- Sama dengan tombol Rebuild di game (BuildingRepairRemotes.RepairBuilding). Biaya ditanggung seperti biasa;
-- kalau uang kurang, server menolak dan alasannya tampil di panel.
local repairAsked = {}
local function autoRepairOnce()
  local remotes = RS:FindFirstChild("BuildingRepairRemotes")
  -- RepairAll = tombol "Repair All" game: semua bangunan sendiri yang hancur sekaligus (biaya seperti biasa)
  local all = remotes and remotes:FindFirstChild("RepairAll")
  if all then
    local broken = 0
    for _, b in ipairs(Placed:GetChildren()) do
      if b:GetAttribute("PlacementOwnerUserId") == lp.UserId and b:GetAttribute("Destroyed") == true and b:GetAttribute("UnderRepair") ~= true then
        broken = broken + 1
      end
    end
    if broken > 0 and pcall(all.FireServer, all) then
      st.repairMsg = os.date("%H:%M:%S ") .. ("repairing %d destroyed buildings"):format(broken)
    end
    return
  end
  local repair = remotes and remotes:FindFirstChild("RepairBuilding")
  if not repair then return end
  local now, asked = os.clock(), 0
  for _, b in ipairs(Placed:GetChildren()) do
    local t = b:IsA("Model") and b:GetAttribute("RoadTemplateName")
    if t and (LAUNCHER_TEMPLATES[t] or AD_TEMPLATES[t]) and b:GetAttribute("PlacementOwnerUserId") == lp.UserId
      and b:GetAttribute("Destroyed") == true and b:GetAttribute("UnderRepair") ~= true
      and now - (repairAsked[b] or -math.huge) >= K.REPAIR_RETRY then
      repairAsked[b] = now
      if pcall(repair.FireServer, repair, b) then asked = asked + 1 end
    end
  end
  if asked > 0 then st.repairMsg = os.date("%H:%M:%S ") .. ("repair asked for %d buildings"):format(asked) end
end
do
  local remotes = RS:FindFirstChild("BuildingRepairRemotes")
  local result = remotes and remotes:FindFirstChild("RepairResult")
  if result then
    table.insert(conns, result.OnClientEvent:Connect(function(ok, msg)
      if not ok and msg then st.repairMsg = "Repair refused: " .. tostring(msg) end
    end))
  end
end
task.spawn(function()
  while current() do
    if st.repair then pcall(autoRepairOnce) end
    task.wait(K.REPAIR_EVERY)
  end
end)

-- ===== menyerah otomatis =====
-- Sama dengan tombol Surrender di War Room (WarRemotes.Action "surrender"): musuh langsung menang, tidak bisa dibatalkan.
-- Dipicu kalau skor perang musuh - skor kita >= st.surrenderGap. Hanya pemimpin pihakmu yang bisa menyerah (aturan game).
K.SURRENDER_FILE = "bc_attack_surrender.txt"
st.surrender, st.surrenderGap, st.surrenderMsg, st.surrenderSent = false, 60, "", {}
pcall(function()
  if not isfile(K.SURRENDER_FILE) then return end
  local on, g = readfile(K.SURRENDER_FILE):match("^(%d)%s+(%d+)")
  st.surrender, st.surrenderGap = on == "1", tonumber(g) or 60
end)
do
  local war = RS:FindFirstChild("WarRemotes")
  local action, state = war and war:FindFirstChild("Action"), war and war:FindFirstChild("State")
  if action and state then
    table.insert(conns, state.OnClientEvent:Connect(function(data)
      if type(data) ~= "table" then return end
      local r = data.result
      if type(r) == "table" and r.op == "surrender" then
        st.surrenderMsg = os.date("%H:%M:%S ") .. (r.ok and "surrender accepted, the war is over" or ("surrender refused: " .. tostring(r.message)))
        note("auto surrender: " .. st.surrenderMsg)
      end
      if not st.surrender or type(data.wars) ~= "table" then return end
      for _, w in ipairs(data.wars) do
        local side = w.side
        local other = side == "attacker" and "defender" or "attacker"
        local sc = type(w.score) == "table" and w.score or {}
        local mine, theirs = tonumber(sc[side]) or 0, tonumber(sc[other]) or 0
        if w.id and side and theirs - mine >= st.surrenderGap and not st.surrenderSent[w.id] then
          st.surrenderSent[w.id] = true
          st.surrenderMsg = os.date("%H:%M:%S ") .. ("score %d - %d, surrendering..."):format(mine, theirs)
          note("auto surrender: " .. st.surrenderMsg)
          pcall(action.FireServer, action, "surrender", { warId = w.id })
          st.stopReason, running = "menyerah otomatis", false
        end
      end
    end))
    task.spawn(function()
      while current() do
        if st.surrender then pcall(action.FireServer, action, "requestState") end
        task.wait(5)
      end
    end)
  end
end

-- ===== pilih target: klik berikutnya di dunia (bukan di panel) =====
local function groundAt(pos)
  local cam = workspace.CurrentCamera
  local ray = cam:ViewportPointToRay(pos.X, pos.Y)
  local params = RaycastParams.new()
  params.FilterType = Enum.RaycastFilterType.Exclude
  params.FilterDescendantsInstances = { lp.Character, workspace:FindFirstChild("MissileFlights") }
  local hit = workspace:Raycast(ray.Origin, ray.Direction * 20000, params)
  return hit and hit.Position
end
table.insert(conns, UIS.InputBegan:Connect(function(input, processed)
  if not st.picking or processed then return end
  if input.UserInputType ~= Enum.UserInputType.MouseButton1 and input.UserInputType ~= Enum.UserInputType.Touch then return end
  local p = groundAt(input.Position)
  if p then
    st.target, st.picking, st.enemyName, st.enemyUid, st.targets = p, false, nil, nil, nil
    st.status = ("Target set (%.0f, %.0f)."):format(p.X, p.Z)
  end
end))
table.insert(conns, MissileRemotes:WaitForChild("MissileResult").OnClientEvent:Connect(function(ok, msg)
  st.lastRes = { ok = ok and true or false, msg = msg, at = os.clock() }
  if running then flog(("JAWAB %s %s"):format(ok and "ok" or "TOLAK", tostring(msg))) end
  -- "Volley limit reached: wait 19s before launching another 100 projectiles."
  local m = tostring(msg or "")
  if not ok and m:lower():find("volley limit", 1, true) then
    local secs = tonumber(m:match("wait%s+(%d+%.?%d*)%s*s")) or 5
    st.volleyAt, st.volleyUntil = os.clock(), math.max(st.volleyUntil or 0, os.clock() + secs + 0.2)
  end
  if not ok and running and m:lower():find("pvp disabled", 1, true) and os.clock() - (st.shipFireAt or -99) > 1 then
    st.stopReason, running = "musuh mematikan PVP", false   -- "That country has PVP disabled."
  end
  if not ok and msg then st.serverMsg = tostring(msg) end
end))

-- ===== target dari daftar musuh (tanpa perlu geser kamera peta) =====
-- Musuh = pemilik plot lain yang bukan sekutu (PVP mati tetap tampil supaya kotanya bisa dilihat dulu). Titik target = bangunannya yang paling
-- dekat ke tengah-tengah semua bangunannya (pasti kena bangunan, bukan tanah kosong).
-- Plot musuh TIDAK pernah ada di workspace.Plots (hanya plot sendiri). Posisinya dari atribut pemain
-- SavedPlotOriginX/Z (= tengah plot, sama persis dengan plot sendiri). Ukuran plot = ukuran plot sendiri.
local function ownPlot()
  local f = workspace:FindFirstChild("Plots")
  for _, p in ipairs(f and f:GetChildren() or {}) do
    if p:IsA("BasePart") and p:GetAttribute("OwnerUserId") == lp.UserId then return p end
  end
end
-- Posisi plot tiap pemain. (1) part plot asli kalau termuat (OwnerUserId pasti); (2) workspace.PlotSigns: papan
-- nama di tengah tiap plot (selalu ada, juga plot jauh), teksnya = nama negara -> pemain dengan CountryName itu.
-- Catatan: SavedPlotOrigin pemain = posisi sesi lama (salah), nomor plot Travel != nomor PlotProxy.
local function trim(t) return (tostring(t or ""):gsub("^%s+", ""):gsub("%s+$", "")) end
local function plotCenters()
  local at = {}
  local plots = workspace:FindFirstChild("Plots")
  for _, p in ipairs(plots and plots:GetChildren() or {}) do
    local o = p:IsA("BasePart") and p:GetAttribute("OwnerUserId")
    if type(o) == "number" and o > 0 then at[o] = p.Position end
  end
  local byCountry = {}
  for _, pl in ipairs(Players:GetPlayers()) do
    local c = trim(pl:GetAttribute("CountryName"))
    if c ~= "" then byCountry[c] = pl end
  end
  local signs = workspace:FindFirstChild("PlotSigns")
  for _, sign in ipairs(signs and signs:GetChildren() or {}) do
    if sign:IsA("BasePart") then
      for _, d in ipairs(sign:GetDescendants()) do
        if d:IsA("TextLabel") then
          local pl = byCountry[trim(d.Text)]
          if pl and not at[pl.UserId] then at[pl.UserId] = Vector3.new(sign.Position.X, 0, sign.Position.Z) end
        end
      end
    end
  end
  return at
end
local function enemies()
  local allies = "," .. tostring(lp:GetAttribute("AlliedUserIds") or "") .. ","
  local mine = ownPlot()
  local y, size = mine and mine.Position.Y or 0, mine and mine.Size or Vector3.new(600, 1, 600)
  local list = {}
  local centers = plotCenters()
  for _, p in ipairs(Players:GetPlayers()) do
    local c = centers[p.UserId]
    local x, z = c and c.X, c and c.Z
    if p ~= lp and x and z and p:GetAttribute("ChoosingPlot") ~= true and not allies:find("," .. p.UserId .. ",", 1, true) then
      local country = p:GetAttribute("CountryName")
      -- display name bisa beda dengan username (profil Roblox memakai username): tampilkan keduanya
      local who = p.DisplayName ~= p.Name and (p.DisplayName .. " (@" .. p.Name .. ")") or p.Name
      local label = (type(country) == "string" and country ~= "") and (country .. " - " .. who) or who
      list[#list + 1] = { uid = p.UserId, name = label, who = who, country = (type(country) == "string" and country ~= "") and country or nil, center = Vector3.new(x, y, z), size = size,
        pvp = p:GetAttribute("PvpEnabled") == true }
    end
  end
  table.sort(list, function(a, b)
    if a.pvp ~= b.pvp then return a.pvp end
    return a.name:lower() < b.name:lower()
  end)
  return list
end

local function enemyPoint(e)
  local sum, parts = Vector3.zero, {}
  for _, b in ipairs(Placed:GetChildren()) do
    if b:IsA("Model") and b:GetAttribute("PlacementOwnerUserId") == e.uid and b:GetAttribute("Destroyed") ~= true then
      local ok, cf = pcall(b.GetPivot, b)
      if ok then parts[#parts + 1] = cf.Position sum = sum + cf.Position end
    end
  end
  if #parts == 0 then
    return e.center, 0
  end
  local mid, best, bestD = sum / #parts, nil, math.huge
  for _, pos in ipairs(parts) do
    local d = (Vector2.new(pos.X, pos.Z) - Vector2.new(mid.X, mid.Z)).Magnitude
    if d < bestD then best, bestD = pos, d end
  end
  return best, #parts
end

-- Paksa load kota musuh: game memuat bangunan di sekitar KAMERA (RemoteViewStreaming + PlotInterest),
-- jadi kamera dipindah ke atas kota itu, tunggu sampai jumlah bangunan berhenti naik, lalu kamera kembali.
-- titik-titik kamera: tengah kota + 4 kuadran (kota besar tidak ter-load semua dari satu titik)
local function scanSpots(e)
  local c, size = e.center, e.size
  local hx, hz = math.min(size.X / 4, K.SCAN_SPREAD), math.min(size.Z / 4, K.SCAN_SPREAD)
  -- 3x3 titik: kamera dekat hanya memuat sekitar titiknya, jadi kota disapu per bagian
  local list = {}
  for _, o in ipairs({ { 0, 0 }, { 1, 1 }, { -1, 1 }, { -1, -1 }, { 1, -1 } }) do list[#list + 1] = c + Vector3.new(o[1] * hx, 0, o[2] * hz) end
  table.sort(list, function(p, q) return (p - c).Magnitude < (q - c).Magnitude end)
  return list
end

-- tahan kamera di satu titik sampai jumlah bangunan tidak naik selama SCAN_STABLE detik
local scanView = nil          -- dipakai render step scan (kamera dikunci di sini selama LOAD)
local streamRemotes = {}
pcall(function() streamRemotes.focus = RS:FindFirstChild("RemoteViewFocus") end)
pcall(function() streamRemotes.cam = RS:FindFirstChild("PlotInterestRemotes") and RS.PlotInterestRemotes:FindFirstChild("CameraPosition") end)
local function askStream(spot, view)
  task.spawn(pcall, lp.RequestStreamAroundAsync, lp, spot)
  if streamRemotes.focus then pcall(streamRemotes.focus.FireServer, streamRemotes.focus, Vector3.new(spot.X, 2, spot.Z)) end
  if streamRemotes.cam then pcall(streamRemotes.cam.FireServer, streamRemotes.cam, view.Position) end
end
-- Selama SERANG: kamera di atas kota musuh (jalan sesudah kamera RTS game) + minta server mengalirkan area itu tiap 2 dtk
local holdRS = game:GetService("RunService")
function st.holdCam()
  local c = st.enemyCenter
  if not c or st.holding then return end
  local cam = workspace.CurrentCamera
  st.holding = { type = cam.CameraType, subject = cam.CameraSubject, cframe = cam.CFrame }
  local view = CFrame.lookAt(c + Vector3.new(0, K.SCAN_HEIGHT, K.SCAN_BACK), c)
  pcall(holdRS.BindToRenderStep, holdRS, "BCAttackHold", Enum.RenderPriority.Camera.Value + 21, function()
    if scanView then return end      -- LOAD sedang jalan: kamera dipegang LOAD
    cam.CameraType = Enum.CameraType.Scriptable
    cam.CFrame = view
  end)
  task.spawn(function()
    while st.holding and current() do askStream(c, view) task.wait(2) end
  end)
end
function st.releaseCam()
  local h = st.holding
  if not h then return end
  st.holding = nil
  pcall(holdRS.UnbindFromRenderStep, holdRS, "BCAttackHold")
  local cam = workspace.CurrentCamera
  pcall(function() cam.CameraType = h.type cam.CameraSubject = h.subject cam.CFrame = h.cframe end)
end
local function holdUntilStable(cam, spot, e, label, started)
  local view = CFrame.lookAt(spot + Vector3.new(0, K.SCAN_HEIGHT, K.SCAN_BACK), spot)
  local last, stable, t0 = -1, 0, os.clock()
  scanView = view
  while os.clock() - t0 < K.SCAN_SPOT_MAX and os.clock() - started < K.SCAN_MAX and current() do
    cam.CFrame = view
    askStream(spot, view)   -- server diminta mengalirkan area ini (sama dengan yang dikirim kamera game)
    task.wait(1)
    local n = #enemyTargets(e.uid)
    st.status = ("Loading %s %s: %d buildings (%d s)"):format(e.name, label, n, math.floor(os.clock() - started))
    stable = (n <= last) and stable + 1 or 0
    last = math.max(n, last)
    if stable >= K.SCAN_STABLE and os.clock() - t0 >= K.SCAN_SPOT_MIN then return end
  end
end

local function scanCity(e)
  local spots = scanSpots(e)
  if #spots == 0 then
    st.status = "The city of " .. e.name .. " was not found."
    return
  end
  local cam = workspace.CurrentCamera
  local saved = { type = cam.CameraType, subject = cam.CameraSubject, cframe = cam.CFrame }
  local started = os.clock()
  -- kamera RTS game mengatur kamera tiap frame; render step ini jalan sesudahnya supaya kamera tetap di kota musuh
  local RunService = game:GetService("RunService")
  pcall(RunService.BindToRenderStep, RunService, "BCAttackScan", Enum.RenderPriority.Camera.Value + 20, function()
    if scanView then cam.CameraType = Enum.CameraType.Scriptable cam.CFrame = scanView end
  end)
  local ok, err = pcall(function()
    cam.CameraType = Enum.CameraType.Scriptable
    for i, spot in ipairs(spots) do
      if not current() or os.clock() - started >= K.SCAN_MAX then break end
      holdUntilStable(cam, spot, e, ("titik %d/%d"):format(i, #spots), started)
    end
  end)
  scanView = nil
  pcall(RunService.UnbindFromRenderStep, RunService, "BCAttackScan")
  pcall(function()
    cam.CameraType = saved.type
    cam.CameraSubject = saved.subject
    cam.CFrame = saved.cframe
  end)
  if not ok then error(err) end
  local targets, nAd = enemyTargets(e.uid)
  st.targets = targets
  st.baseMil = 0
  for _, t in ipairs(targets) do if t.rank <= 3 then st.baseMil = st.baseMil + 1 end end
  st.target = targets[1] and targets[1].pos or spots[1]
  st.status = ("%s: %d targets (%d air defence first), loaded in %d s.%s")
    :format(e.name, #targets, nAd, math.floor(os.clock() - started), e.pvp and "" or " PVP-nya MATI, belum bisa diserang.")
end

local function loadEnemy(uid)
  local list = enemies()
  local e
  for _, x in ipairs(list) do if x.uid == uid then e = x end end
  if not e then
    st.status = "That player left or has no land. Choose another."
    return
  end
  st.sel, st.enemyUid, st.enemyName, st.targets, st.picking, st.baseMil = e.uid, e.uid, e.name, {}, false, nil
  st.enemyCenter = e.center
  st.hits, st.pass = setmetatable({}, { __mode = "k" }), 1
  st.icbmHits = setmetatable({}, { __mode = "k" })
  st.scanning = true
  task.spawn(function()
    local ok, err = pcall(scanCity, e)
    st.scanning = false
    if not ok then st.status = "Scan failed: " .. tostring(err) end
  end)
end
-- PageUp: musuh berikutnya di daftar lalu langsung dimuat
local function pickEnemy(step)
  local list = enemies()
  if #list == 0 then
    st.status = "No other player has land (allies do not count)."
    return
  end
  local idx = 0
  for i, e in ipairs(list) do if e.uid == (st.sel or st.enemyUid) then idx = i end end
  loadEnemy(list[(idx - 1 + step) % #list + 1].uid)
end

-- ===== BC UI KIT (same block in every BC script; source tools/bc/ui/v3/kit.lua) =====
-- Declarative panel: controls are described once with get / click functions, the panel thread redraws them. Potassium: a
-- thread that called game modules, and every event thread, may not touch GUI, so clicks only change values.
-- Theme and text size are shared by all panels: G.BC_UI_THEME ("dark" / "light"), G.BC_UI_ZOOM (set in BC Main).
local UI = (function()
  local U = {}
  local rgb, V2 = Color3.fromRGB, Vector2.new
  local UISvc = game:GetService("UserInputService")
  local PAL = {
    dark = { bg = rgb(11, 23, 33), card = rgb(20, 37, 50), field = rgb(33, 55, 72), line = rgb(38, 60, 77), text = rgb(238, 245, 249),
      soft = rgb(182, 201, 214), meta = rgb(146, 169, 184), accent = rgb(22, 118, 164), onAccent = rgb(255, 255, 255), sel = rgb(24, 74, 101),
      link = rgb(124, 208, 247), danger = rgb(176, 58, 50), track = rgb(70, 97, 117), knob = rgb(255, 255, 255), bad = rgb(255, 146, 136) },
    light = { bg = rgb(240, 246, 250), card = rgb(255, 255, 255), field = rgb(222, 234, 242), line = rgb(214, 227, 236), text = rgb(10, 32, 46),
      soft = rgb(50, 74, 90), meta = rgb(82, 104, 119), accent = rgb(14, 107, 148), onAccent = rgb(255, 255, 255), sel = rgb(196, 225, 241),
      link = rgb(8, 90, 130), danger = rgb(176, 52, 44), track = rgb(150, 173, 188), knob = rgb(255, 255, 255), bad = rgb(180, 38, 32) },
  }
  U.colors = PAL.dark
  local REG, BOLD, CODE = Enum.Font.GothamMedium, Enum.Font.GothamBold, Enum.Font.Code
  if G.BC_UI_THEME == nil then
    local ok, t = pcall(readfile, "bc_ui_theme.txt")
    G.BC_UI_THEME = ok and t == "light" and "light" or "dark"
  end
  if type(G.BC_UI_ZOOM) ~= "number" then
    local ok, t = pcall(readfile, "bc_ui_zoom.txt")
    G.BC_UI_ZOOM = math.clamp(ok and tonumber(t) or 1, 0.7, 1.6)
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
        if it.rule then
          put(it.rule, "Visible", shown > 1)
          place(it.rule, 16, 0, width - 32, 1)
        end
        if it.draw then it.draw(width, h) end
        y += h
      end
    end
    return shown > 0 and y + self.pad or 0
  end
  -- a titled card
  function Box:section(title, o)
    o = o or {}
    local root = box(self.root)
    local head = label(root, 15, "text", true)
    local note = label(root, 13, "meta")
    note.TextWrapped, note.TextYAlignment = true, Enum.TextYAlignment.Top
    local card = box(root, "card", 10)
    local inner = newBox(card, self.win, 0, 0, true)
    local cardH = 0
    self:add({ root = root, when = o.when, above = 18, height = function(w)
      local top = title and 24 or 0
      local text = read(o.help) or ""
      local nh = textHeight(text, 13, w - 8)
      put(head, "Text", read(title) or "")
      place(head, 4, 0, w - 8, 20)
      put(note, "Text", text)
      place(note, 4, top, w - 8, nh)
      if nh > 0 then top += nh + 6 end
      cardH = inner:layout(w)
      place(card, 0, top, w, cardH)
      return top + cardH
    end })
    return inner
  end
  -- label + help on the left; returns what the right side needs
  local function rowText(root, o, rightW)
    local name, help = label(root, 16, "text"), label(root, 13, "meta")
    name.TextTruncate = Enum.TextTruncate.AtEnd
    help.TextWrapped, help.TextYAlignment = true, Enum.TextYAlignment.Top
    local function height(w)
      local t = read(o.help) or ""
      local hh = textHeight(t, 13, w - 32 - rightW)
      put(name, "Text", read(o.label) or "")
      put(help, "Text", t)
      local h = math.max(hh > 0 and 36 + hh + 8 or 46, 46)
      local x = o.dot and 38 or 16
      place(name, x, hh > 0 and 9 or 0, w - 16 - x - rightW, hh > 0 and 22 or h)
      place(help, x, 32, w - 16 - x - rightW, hh)
      return h
    end
    return height, name
  end
  function Box:toggle(o)
    local root = press(self.root, nil, nil, o.click, self.win.conns)
    local track = box(root, "track", 13)
    local knob = box(track, "knob", 10)
    local dot = o.dot and box(root, nil, 6) or nil
    if dot then dot.BackgroundTransparency = 0 dot.BackgroundColor3 = o.dot end
    local height, name = rowText(root, o, 62)
    return self:add({ root = root, when = o.when, height = height, draw = function(w, h)
      local on = o.get() == true
      place(track, w - 62, (h - 26) / 2, 46, 26)
      paint(track, "BackgroundColor3", on and "accent" or "track")
      place(knob, on and 23 or 3, 3, 20, 20)
      paint(name, "TextColor3", on and "text" or "soft")
      if dot then place(dot, 16, h / 2 - 6, 12, 12) end
    end })
  end
  function Box:value(o)   -- read-only line
    local root = box(self.root)
    local height = rowText(root, o, 170)
    local v = label(root, 16, "text", true, "Right")
    v.TextTruncate = Enum.TextTruncate.AtEnd
    return self:add({ root = root, when = o.when, height = height, draw = function(w, h)
      put(v, "Text", tostring(o.get()))
      place(v, w - 180, 0, 164, h)
    end })
  end
  local KINDS = { primary = { "accent", "onAccent" }, plain = { "field", "text" }, danger = { "danger", "onAccent" }, off = { "field", "meta" } }
  local function dressButton(b, kind)
    local k = KINDS[kind] or KINDS.plain
    paint(b, "BackgroundColor3", k[1])
    paint(b, "TextColor3", k[2])
  end
  function Box:action(o)   -- label + help, small button on the right
    local bw = o.width or 104
    local root = box(self.root)
    local height = rowText(root, o, bw + 12)
    local b = press(root, "field", 8, o.click, self.win.conns)
    b.Font, b.TextSize = BOLD, 14
    return self:add({ root = root, when = o.when, height = height, draw = function(w, h)
      put(b, "Text", read(o.text))
      dressButton(b, read(o.kind) or "plain")
      place(b, w - bw - 12, (h - 34) / 2, bw, 34)
    end })
  end
  function Box:buttons(list, o)   -- a row of equal buttons
    o = o or {}
    local root, bs = box(self.root), {}
    for i, d in ipairs(list) do
      bs[i] = press(root, "field", 8, d.click, self.win.conns)
      bs[i].Font, bs[i].TextSize = BOLD, o.big and 17 or 14
      bs[i].TextTruncate = Enum.TextTruncate.AtEnd
    end
    local side, bh = self.lines and 12 or 0, o.big and 46 or 36
    return self:add({ root = root, when = o.when, height = function() return bh + side * 2 end, draw = function(w)
      local shown = {}
      for i, d in ipairs(list) do
        local on = d.when == nil or d.when() == true
        put(bs[i], "Visible", on)
        if on then shown[#shown + 1] = i end
      end
      local each = (w - side * 2 - (#shown - 1) * 8) / math.max(#shown, 1)
      for n, i in ipairs(shown) do
        put(bs[i], "Text", read(list[i].text))
        dressButton(bs[i], read(list[i].kind) or "plain")
        place(bs[i], side + (n - 1) * (each + 8), side, each, bh)
      end
    end })
  end
  function Box:choice(o)   -- one of several: options = { { key, text }, ... }
    local root = box(self.root)
    local name, help = label(root, 16, "text"), label(root, 13, "meta")
    help.TextWrapped, help.TextYAlignment = true, Enum.TextYAlignment.Top
    local tray, bs = box(root, "field", 8), {}
    for i, op in ipairs(o.options) do
      bs[i] = press(tray, "field", 6, function() o.pick(op[1]) end, self.win.conns)
      bs[i].Font, bs[i].TextSize = REG, 14
      bs[i].TextTruncate = Enum.TextTruncate.AtEnd
    end
    local cols = o.cols or #o.options
    local rowsN = math.ceil(#o.options / cols)
    local side = self.lines and 16 or 0
    local top = 0
    return self:add({ root = root, when = o.when, height = function(w)
      local t = read(o.help) or ""
      local hh = textHeight(t, 13, w - side * 2)
      put(name, "Text", read(o.label) or "")
      put(help, "Text", t)
      top = side > 0 and 10 or 0
      if o.label then place(name, side, top, w - side * 2, 22) top += 26 end
      if hh > 0 then place(help, side, top, w - side * 2, hh) top += hh + 6 end
      return top + rowsN * 34 + 6 + (side > 0 and 12 or 0)
    end, draw = function(w)
      local tw = w - side * 2
      place(tray, side, top, tw, rowsN * 34 + 6)
      local each, now = (tw - 6) / cols, o.get()
      for i, op in ipairs(o.options) do
        local on = op[1] == now
        put(bs[i], "Text", read(op[2]))
        put(bs[i], "Font", on and BOLD or REG)
        paint(bs[i], "BackgroundColor3", on and "accent" or "field")
        paint(bs[i], "TextColor3", on and "onAccent" or "soft")
        place(bs[i], 3 + ((i - 1) % cols) * each, 3 + math.floor((i - 1) / cols) * 34, each, 34)
      end
    end })
  end
  -- text the player types. set(text) may return the text to show instead. Read here (panel thread) once typing stops
  local function editor(parent, o)
    local t = Instance.new("TextBox")
    t.BorderSizePixel, t.ClearTextOnFocus, t.Text = 0, false, tostring(o.get and o.get() or "")
    t.Font, t.TextSize = o.lines and CODE or REG, 15
    t.PlaceholderText = o.placeholder or ""
    t.TextTruncate = o.lines and Enum.TextTruncate.None or Enum.TextTruncate.AtEnd
    paint(t, "BackgroundColor3", "field")
    paint(t, "TextColor3", "text")
    paint(t, "PlaceholderColor3", "meta")
    t.Parent = parent
    local c = Instance.new("UICorner") c.CornerRadius = UDim.new(0, 8) c.Parent = t
    local p = Instance.new("UIPadding")
    p.PaddingLeft, p.PaddingRight = UDim.new(0, 10), UDim.new(0, 10)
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
    local root, fw = box(self.root), o.width or 110
    if o.lines then
      local name, help = label(root, 16, "text"), label(root, 13, "meta")
      help.TextWrapped, help.TextYAlignment = true, Enum.TextYAlignment.Top
      local t, sync = editor(root, o)
      t.MultiLine, t.TextXAlignment, t.TextYAlignment = true, Enum.TextXAlignment.Left, Enum.TextYAlignment.Top
      local top, fh = 0, o.lines * 18 + 16
      return self:add({ root = root, when = o.when, height = function(w)
        local text = read(o.help) or ""
        local hh = textHeight(text, 13, w - 32)
        put(name, "Text", o.label)
        put(help, "Text", text)
        place(name, 16, 10, w - 32, 22)
        place(help, 16, 34, w - 32, hh)
        top = 34 + (hh > 0 and hh + 8 or 4)
        return top + fh + 14
      end, draw = function(w) place(t, 16, top, w - 32, fh) sync() end })
    end
    local height = rowText(root, o, fw + 12)
    local t, sync = editor(root, o)
    return self:add({ root = root, when = o.when, height = height, draw = function(w, h)
      place(t, w - fw - 12, (h - 34) / 2, fw, 34)
      sync()
    end })
  end
  function Box:note(o)   -- running text
    local root = box(self.root)
    local t = label(root, o.size or 14, o.color or "soft")
    t.TextWrapped, t.TextYAlignment = true, Enum.TextYAlignment.Top
    if o.code then t.Font, t.TextSize = CODE, 13 end
    local side = self.lines and 16 or 4
    return self:add({ root = root, when = function() return (o.when == nil or o.when() == true) and (read(o.text) or "") ~= "" end, height = function(w)
      local text = read(o.text) or ""
      local h = textHeight(text, o.code and 13 or o.size or 14, w - side * 2, o.code and CODE or REG)
      if o.max then h = math.min(h, o.max) end
      put(t, "Text", text)
      if type(o.color) == "function" then paint(t, "TextColor3", o.color()) end
      local v = self.lines and 11 or 0
      place(t, side, v, w - side * 2, h)
      return h + v * 2
    end })
  end
  -- list rows from items(): { title, sub, side, dot = palette name / Color3, check = true / false / nil, dim, click, button, buttonKind, onButton, button2, onButton2 }
  function Box:list(o)
    local root, pool = box(self.root), {}
    local shownItems = {}
    local function make(i)
      local r = {}
      r.b = press(root, nil, nil, function() if r.it and r.it.click then r.it.click() end end, self.win.conns)
      r.rule = box(r.b, "line")
      r.edge = box(r.b, "track", 6)
      r.hole = box(r.edge, "card", 5)
      r.mark = box(r.edge, "onAccent", 2)
      r.dot = box(r.b, "meta", 5)
      r.t, r.s = label(r.b, 16, "text"), label(r.b, 13, "meta")
      r.t.TextTruncate, r.s.TextTruncate = Enum.TextTruncate.AtEnd, Enum.TextTruncate.AtEnd
      r.g = label(r.b, 14, "soft", false, "Right")
      r.g.TextTruncate = Enum.TextTruncate.AtEnd
      r.b1 = press(r.b, "field", 8, function() if r.it and r.it.onButton then r.it.onButton() end end, self.win.conns)
      r.b2 = press(r.b, "field", 8, function() if r.it and r.it.onButton2 then r.it.onButton2() end end, self.win.conns)
      for _, x in ipairs({ r.b1, r.b2 }) do x.Font, x.TextSize = BOLD, 14 end
      pool[i] = r
      return r
    end
    local function rowH(it) return it.sub and it.sub ~= "" and 56 or 46 end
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
          local h, x, right = rowH(it), 16, w - 16
          place(r.b, 0, y, w, h)
          put(r.rule, "Visible", i > 1)
          place(r.rule, 16, 0, w - 32, 1)
          put(r.edge, "Visible", it.check ~= nil)
          if it.check ~= nil then
            place(r.edge, x, h / 2 - 11, 22, 22)
            paint(r.edge, "BackgroundColor3", it.check and "accent" or "track")
            put(r.hole, "Visible", not it.check)
            place(r.hole, 2, 2, 18, 18)
            put(r.mark, "Visible", it.check)
            place(r.mark, 7, 7, 8, 8)
            x += 34
          end
          put(r.dot, "Visible", it.dot ~= nil)
          if it.dot then
            place(r.dot, x, h / 2 - 5, 10, 10)
            if type(it.dot) == "string" then paint(r.dot, "BackgroundColor3", it.dot)
            else painted[r.dot] = nil put(r.dot, "BackgroundColor3", it.dot) end
            x += 20
          end
          for n, x1 in ipairs({ r.b1, r.b2 }) do
            local text = n == 1 and it.button or n == 2 and it.button2 or nil
            put(x1, "Visible", text ~= nil)
            if text then
              put(x1, "Text", text)
              dressButton(x1, (n == 1 and it.buttonKind or it.button2Kind) or "plain")
              place(x1, right - 80, h / 2 - 17, 80, 34)
              right -= 88
            end
          end
          local sideText = it.side or ""
          local sideW = sideText ~= "" and math.min(#sideText * 8 + 8, w * 0.45) or 0
          put(r.g, "Text", sideText)
          paint(r.g, "TextColor3", it.sideColor or "soft")
          place(r.g, right - sideW, 0, sideW, h)
          right -= sideW > 0 and sideW + 8 or 0
          local two = it.sub ~= nil and it.sub ~= ""
          put(r.t, "Text", it.title)
          put(r.s, "Text", it.sub or "")
          paint(r.t, "TextColor3", it.dim and "meta" or "text")
          place(r.t, x, two and 8 or 0, right - x, two and 22 or h)
          place(r.s, x, 30, right - x, two and 18 or 0)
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

  -- ----- window: header, tabs, scrolling page, footer with the one main action -----
  -- o: name, title, sub(), order, x, y (0-1 of the screen), w, h, tabs = { { key, text } }, conns, current(), keyFile, blocked, tick(), lock()
  function U.window(o)
    local win = { conns = o.conns, visible = true, tab = o.tabs and o.tabs[1][1] or "main", pages = {} }
    local gui = Instance.new("ScreenGui")
    gui.Name, gui.ResetOnSpawn, gui.DisplayOrder = o.name, false, o.order or 60
    gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
    local frame = box(gui, "bg", 12)
    frame.Active, frame.Draggable = true, true
    win.gui, win.frame = gui, frame
    local W, H = o.w or 440, o.h or 600
    local sizeFile = "bc_ui_box_" .. o.name .. ".txt"
    pcall(function()
      local a, b = readfile(sizeFile):match("(%d+),(%d+)")
      if a then W, H = tonumber(a), tonumber(b) end
    end)
    local title, sub = label(frame, 21, "text", true), label(frame, 14, "soft")
    sub.TextTruncate = Enum.TextTruncate.AtEnd
    title.Text = o.title
    local hide = press(frame, "field", 8, function() win.visible = false end, o.conns)
    hide.Font, hide.TextSize, hide.Text = BOLD, 14, "Hide"
    paint(hide, "TextColor3", "text")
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
    -- tabs
    local tabs = {}
    for i, t in ipairs(o.tabs or {}) do
      local b = press(frame, "bg", nil, function() win.tab = t[1] end, o.conns)
      b.TextSize = 15
      tabs[i] = { b = b, bar = box(b, "accent", 2), key = t[1], text = t[2] }
    end
    local tabLine = box(frame, "line")
    function win.page(name)
      name = name or "main"
      if win.pages[name] then return win.pages[name].body end
      local s = Instance.new("ScrollingFrame")
      s.BackgroundTransparency, s.BorderSizePixel, s.ScrollBarThickness = 1, 0, 6
      paint(s, "ScrollBarImageColor3", "track")
      s.Parent = frame
      local body = newBox(box(s), win, 0, 12, false)
      win.pages[name] = { scroll = s, body = body }
      return body
    end
    local footLine, foot = box(frame, "line"), box(frame)
    win.footer = newBox(foot, win, 0, 10, false)
    local tab = press(gui, "accent", 8, function() win.visible = true end, o.conns)
    tab.Font, tab.TextSize, tab.Text = BOLD, 14, o.title
    paint(tab, "TextColor3", "onAccent")
    tab.Position, tab.Size = UDim2.new(o.x or 0.5, 8, o.y or 0.1, 0), UDim2.fromOffset(#o.title * 9 + 24, 34)
    -- resize grip
    local grip, drag = press(frame, nil, nil, function() end, o.conns), nil
    grip.Name, grip.ZIndex = "Grip", 50
    local g1, g2 = box(grip, "track"), box(grip, "track")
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
        if os.clock() - key.downAt <= 0.6 then win.visible = not win.visible end
        key.downAt = nil
      end
    end))
    local scaler = Instance.new("UIScale")
    scaler.Parent = frame
    local placed, zoom, shownTab

    function win.refresh()
      local want = PAL[G.BC_UI_THEME == "light" and "light" or "dark"]
      if want ~= U.colors then
        U.colors = want
        for obj, props in pairs(painted) do for prop, name in pairs(props) do obj[prop] = want[name] end end
      end
      local room = gui.AbsoluteSize
      local rw, rh = room.X > 100 and room.X or 1280, room.Y > 100 and room.Y or 720
      zoom = math.min(G.BC_UI_ZOOM, (rw - 12) / 340)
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
      put(frame, "Visible", win.visible)
      if cache[frame].fw ~= w or cache[frame].fh ~= h then cache[frame].fw, cache[frame].fh = w, h frame.Size = UDim2.fromOffset(w, h) end
      put(tab, "Visible", not win.visible and not UISvc.KeyboardEnabled)
      if not win.visible then return end
      local locked = o.lock ~= nil and o.lock() == true
      place(title, 18, 12, w - 180, 26)
      place(sub, 18, 38, w - 36, 18)
      put(sub, "Text", o.sub and o.sub() or "")
      place(hide, w - 76, 12, 62, 28)
      place(keyBtn, w - 166, 12, 86, 28)
      put(keyBtn, "Text", key.listening and "Press a key" or os.clock() < key.blockedUntil and "Key in use" or "Key: " .. (key.name == "LeftAlt" and "Alt" or key.name))
      local y = 66
      local n = #tabs
      for i, t in ipairs(tabs) do
        put(t.b, "Visible", not locked)
        local on = t.key == win.tab
        local tw = (w - 24) / n
        place(t.b, 12 + (i - 1) * tw, y, tw, 34)
        put(t.b, "Text", read(t.text))
        put(t.b, "Font", on and BOLD or REG)
        paint(t.b, "TextColor3", on and "text" or "meta")
        put(t.bar, "Visible", on)
        place(t.bar, 8, 31, tw - 16, 3)
      end
      put(tabLine, "Visible", n > 0 and not locked)
      if n > 0 and not locked then place(tabLine, 0, y + 34, w, 1) y += 35 end
      local fh = locked and 0 or win.footer:layout(w - 32)
      put(foot, "Visible", fh > 0)
      put(footLine, "Visible", fh > 0)
      local bottom = h
      if fh > 0 then
        place(foot, 16, h - fh - 16, w - 32, fh)
        bottom = h - fh - 28
        place(footLine, 0, bottom, w, 1)
      end
      local active = locked and "lock" or win.tab
      for name, p in pairs(win.pages) do
        put(p.scroll, "Visible", name == active)
        if name == active then
          place(p.scroll, 0, y, w, math.max(bottom - y, 10))
          local ch = p.body:layout(w - 32)
          place(p.body.root, 16, 14, w - 32, ch)
          if cache[p.scroll].canvas ~= ch then cache[p.scroll].canvas = ch p.scroll.CanvasSize = UDim2.fromOffset(0, ch + 30) end
        end
      end
      shownTab = active
      place(grip, w - 22, h - 22, 22, 22)
      place(g1, 4, 14, 12, 2)
      place(g2, 14, 4, 2, 12)
    end
    function win.run()   -- the panel loop
      gui.Parent = GUI_PARENT
      task.spawn(function()
        while o.current() and gui.Parent do
          local ok, err = pcall(function()
            if o.tick then o.tick() end
            win.refresh()
          end)
          if not ok then
            pcall(function() sub.Text = "Panel error: " .. tostring(err) cache[sub] = nil end)
            if win.lastError ~= err then win.lastError = err warn("[BC panel] " .. tostring(err)) end
          end
          task.wait(drag and 0.03 or 0.12)
        end
        if o.closed then o.closed() end
      end)
    end
    return win
  end
  return U
end)()
-- ===== end of BC UI KIT =====
-- ===== panel =====
local savedPlan
pcall(function() savedPlan = readfile(K.PLAN_FILE) end)
if type(savedPlan) == "string" and savedPlan:match("%S") and not savedPlan:lower():find("icbm") and not savedPlan:lower():find("silo") then
  savedPlan = savedPlan:gsub("%s+$", "") .. "\nsemua icbm"
end
st.planText = (type(savedPlan) == "string" and savedPlan:match("%S")) and savedPlan or K.DEFAULT_PLAN
st.gapText, st.markOn, st.list = tostring(K.DEFAULT_GAP), true, {}
-- how many of each the player owns (launchers, ship ammo, aircraft ammo), refreshed every few seconds
local weaponCount, weaponCountAt = {}, -math.huge
local function countWeapons()
  if os.clock() - weaponCountAt < 3 then return weaponCount end
  weaponCountAt = os.clock()
  local c = {}
  for _, l in ipairs(Placed:GetChildren()) do
    if l:GetAttribute("PlacementOwnerUserId") == lp.UserId then
      local key = KEY_OF[l:GetAttribute("RoadTemplateName") or ""]
      if key then c[key] = (c[key] or 0) + 1 end
    end
  end
  local ships = workspace:FindFirstChild("Ships")
  for _, ship in ipairs(ships and ships:GetChildren() or {}) do
    if ship:GetAttribute("OwnerUserId") == lp.UserId then
      for _, w in ipairs(K.NAVY_WEAPONS) do c["n:kapal"] = (c["n:kapal"] or 0) + (tonumber(ship:GetAttribute("Ammo_" .. w)) or 0) end
    end
  end
  local helis = workspace:FindFirstChild("Helicopters")
  for _, jet in ipairs(helis and helis:GetChildren() or {}) do
    if jet:GetAttribute("OwnerUserId") == lp.UserId then
      for _, k in ipairs({ "Cruise", "ALBM", "JDAM" }) do c["a:" .. k] = (c["a:" .. k] or 0) + (tonumber(jet:GetAttribute("Ammo_" .. k)) or 0) end
    end
  end
  weaponCount = c
  return c
end
local function onFire()
  if not current() then return end
  if running then
    running = false
    st.status = "Stopping..."
    return
  end
  local waves, err = parsePlan(st.planText)
  if not waves then st.status = "The plan has a mistake: " .. err return end
  if st.scanning then st.status = "Wait, the enemy city is still loading..." return end
  if not st.target then st.status = "Choose an enemy first." return end
  pcall(writefile, K.PLAN_FILE, st.planText)
  running, st.serverMsg = true, ""
  task.spawn(runPlan, waves, math.max(0, tonumber(st.gapText) or K.DEFAULT_GAP))
end
local function chooseEnemy(uid)   -- choosing = loading its city
  if running then st.status = "Stop the attack before you change the target." return end
  if st.scanning then return end
  st.sel, st.listOpen = uid, false
  loadEnemy(uid)
end
local win
do
  local AIM = {
    { "auto", "Balanced", "Missiles 20%, air defence 20%, warehouses 20%, most expensive 40%" },
    { "aa", "Air defence", "All air defence and radar first" },
    { "misil", "Missiles", "All missile and drone launchers first" },
    { "mahal", "Expensive", "The most expensive buildings first" },
  }
  win = UI.window({ name = "BCAttack", title = "Advance Attack", order = 60, x = 0.7, y = 0.05, w = 460, h = 650, conns = conns, current = current,
    keyFile = "bc_key_attack.txt", blocked = { PageDown = true, PageUp = true },
    tabs = { { "attack", "Attack" }, { "plan", "Plan" }, { "auto", "Automatic" }, { "weapons", "Weapons" } },
    sub = function()
      if running then return "Attack is running" end
      local name
      for _, e in ipairs(st.list) do if e.uid == st.enemyUid then name = e.country or e.who end end
      return st.scanning and "Loading the enemy city..." or st.target and "Ready to attack " .. (name or ("%.0f, %.0f"):format(st.target.X, st.target.Z)) or "No target yet"
    end,
    closed = function() if st.stopAll then st.stopAll() end end,
    tick = function()
      st.list = enemies()
      if st.weaponDirty then st.weaponDirty = false saveWeapons() end
      if st.aimDirty then st.aimDirty = false pcall(writefile, K.AIM_FILE, st.aimMode or "auto") end
      if st.shipDirty then st.shipDirty = false pcall(writefile, K.SHIP_FILE, (st.antiShip and "1 " or "0 ") .. st.shipRange) end
      if st.surrenderDirty then st.surrenderDirty = false pcall(writefile, K.SURRENDER_FILE, (st.surrender and "1 " or "0 ") .. st.surrenderGap) end
      if st.smokeDirty then
        st.smokeDirty = false
        pcall(writefile, K.SMOKE_FILE, st.fxMode)
        if st.fxMode ~= "nyala" then killAllFx() end
      end
    end })

  local p = win.page("attack")
  local s = p:section("Enemy", { help = function() return (st.listOpen or not st.sel) and "Click a country. Its city loads by itself." or nil end })
  s:list({ empty = "No other country yet", emptyHelp = "Allies are not listed", items = function()
    local rows = {}
    for _, e in ipairs(st.list) do
      if st.listOpen or not st.sel or e.uid == st.sel then
        local one = not st.listOpen and e.uid == st.sel
        rows[#rows + 1] = { title = e.country or e.who, sub = e.country and e.who or nil, side = e.pvp and "PVP on" or "PVP off", sideColor = e.pvp and "bad" or "meta",
          button = one and "Change" or nil, onButton = function() st.listOpen = true end, click = function() if not one then chooseEnemy(e.uid) end end }
      end
    end
    return rows
  end })
  s:action({ label = "City targets", help = function() return st.scanning and "Loading..." or st.targets and #st.targets .. " buildings found" or "Not loaded" end,
    when = function() return st.sel ~= nil and not st.listOpen end, text = function() return st.scanning and "Loading" or "Reload" end,
    click = function() chooseEnemy(st.sel) end })
  s = p:section("What to hit first")
  local opts = {}
  for i, a in ipairs(AIM) do opts[i] = { a[1], a[2] } end
  s:choice({ options = opts, cols = 2, get = function() return st.aimMode or "auto" end, pick = function(k) st.aimMode, st.aimDirty = k, true end,
    help = function() for _, a in ipairs(AIM) do if a[1] == (st.aimMode or "auto") then return a[3] end end end })
  s:action({ label = "Hit one spot instead", help = function() return st.picking and "Click the map or the world now" or "Aim everything at a point you click" end,
    text = function() return st.picking and "Cancel" or "Pick spot" end, click = function()
      if running then return end
      st.picking = not st.picking
      st.status = st.picking and "Click the target on the map or in the world." or "Picking cancelled."
    end })
  p:section("Activity", { when = function() return #st.log > 0 end }):note({ code = true, color = "soft", text = function() return table.concat(st.log, "\n") end, max = 220 })

  p = win.page("plan")
  s = p:section("Attack plan", { help = "One line is one wave, fired from top to bottom." })
  s:field({ label = "Waves", lines = 9, get = function() return st.planText end, set = function(t) st.planText = t pcall(writefile, K.PLAN_FILE, t) end,
    help = "Example: 99 shahed136   or   semua mrbm + semua srbm" })
  s:note({ size = 13, color = "meta", text = "Words you can use: shahed136, shahed236, karrar, srbm, mrbm, heavymrbm, glcm, cluster, hyper, icbm. \"semua\" = all of them, \"sisa\" = what was left over from the line before." })
  s = p:section("Timing")
  s:field({ label = "Pause between waves", help = "In seconds", width = 80, get = function() return st.gapText end, set = function(t)
    if not tonumber(t) then return st.gapText end
    st.gapText = t
  end })
  s:toggle({ label = "Repeat the plan", help = "Start again from the first wave until you stop", get = function() return st.loop end, click = function() st.loop = not st.loop end })
  s:toggle({ label = "Spread the hits", help = ("At most %d missiles per building, then the next one"):format(K.MARK_MAX), get = function() return st.markOn end, click = function() st.markOn = not st.markOn end })

  p = win.page("auto")
  s = p:section("Defence")
  s:toggle({ label = "Strike back", help = function() return st.replyUid and "Answering an attack now" or "Attack the first player who fires at you, with your plan" end,
    get = function() return st.autoReply end, click = function() st.autoReply = not st.autoReply st.replyUid, st.replyPending = nil, nil end })
  s:toggle({ label = "Repair buildings", help = function() return st.repairMsg ~= "" and st.repairMsg or "Repairs everything that was hit, every 10 seconds" end,
    get = function() return st.repair end, click = function() st.repair = not st.repair end })
  s:toggle({ label = "Sink enemy ships", help = "Fires anti-ship missiles at ships in range", get = function() return st.antiShip end,
    click = function() st.antiShip, st.shipDirty = not st.antiShip, true end })
  s:field({ label = "Ship range", help = "In studs, from your launchers", width = 90, when = function() return st.antiShip == true end, get = function() return st.shipRange end, set = function(t)
    local r = tonumber(t)
    if not r or r < 100 then return st.shipRange end
    st.shipRange, st.shipDirty = math.floor(r), true
    return st.shipRange
  end })
  s = p:section("During an attack")
  s:choice({ label = "Your warships", options = { { "off", "Stay out" }, { "cadangan", "Reserve" }, { "ikut", "Attack too" } },
    get = function() return st.navyMode or "cadangan" end, pick = function(k) st.navyMode = k end })
  s:toggle({ label = "Hold the camera on the enemy", help = "Keeps the city loaded while missiles fly", get = function() return st.camLock end, click = function()
    st.camLock = not st.camLock
    if not st.camLock and st.releaseCam then pcall(st.releaseCam) end
  end })
  s:choice({ label = "Missile effects on your screen", help = "Less to draw means a smoother game", options = { { "nyala", "Show all" }, { "asap", "No smoke" }, { "hilang", "Hide all" } },
    get = function() return st.fxMode end, pick = function(k) st.fxMode, st.smokeDirty = k, true end })
  s = p:section("War")
  s:toggle({ label = "Surrender when losing", help = function() return st.surrenderMsg ~= "" and st.surrenderMsg or "Ends the war when the enemy leads by too much" end,
    get = function() return st.surrender end, click = function() st.surrender, st.surrenderDirty, st.surrenderSent = not st.surrender, true, {} end })
  s:field({ label = "Enemy lead", help = "In war points", width = 90, when = function() return st.surrender == true end, get = function() return st.surrenderGap end, set = function(t)
    local g = tonumber(t)
    if not g or g < 1 then return st.surrenderGap end
    st.surrenderGap, st.surrenderDirty = math.floor(g), true
    return st.surrenderGap
  end })

  p = win.page("weapons")
  local TITLES = { Rudal = "Missiles", Drone = "Drones", Kapal = "Warships", ["Anti kapal"] = "Anti-ship", Pesawat = "Aircraft" }
  local NAMES = { ["n:kapal"] = "Ship missiles (SLBM, CPS)", ["a:JDAM"] = "JDAM (flies over the enemy)" }
  for i, g in ipairs(WEAPON_GROUPS) do
    s = p:section(TITLES[g[1]] or g[1], { help = i == 1 and "Only the weapons switched on take part." or nil })
    for _, o in ipairs(g[2]) do
      local key = o[1]
      s:toggle({ label = NAMES[key] or o[2], help = function() return ("%d available"):format(countWeapons()[key] or 0) end,
        get = function() return weaponOn(key) end, click = function() weaponOff[key] = not weaponOff[key] or nil st.weaponDirty = true end })
    end
  end

  win.footer:note({ max = 70, text = function() return st.status .. (st.serverMsg ~= "" and "\nGame: " .. st.serverMsg or "") end })
  win.footer:buttons({ { text = function() return running and "Stop attack" or st.target and "Attack" or "Choose an enemy first" end, click = onFire,
    kind = function() return running and "danger" or (st.target and "primary" or "off") end } }, { big = true })
end
local gui = win.gui

-- ===== BALAS OTOMATIS =====
-- MissileFlight dikirim server ke semua pemain (kadang dalam "VisualBatch"): ownerUserId = penembak, to = titik sasaran.
-- serangan ke kita = sasaran di plot ATAU sampai 250 stud di luarnya (dock, pelabuhan, laut depan; 3 Des malam
-- 36 Hypersonic jatuh 60-90 stud di luar tepi plot dan tidak dibalas), atau dekat kapal sendiri
local function hitsMyPlot(pos)
  local p = ownPlot()
  if p then
    local l = p.CFrame:PointToObjectSpace(pos)
    if math.abs(l.X) <= p.Size.X / 2 + 250 and math.abs(l.Z) <= p.Size.Z / 2 + 250 then return true end
  end
  local ships = workspace:FindFirstChild("Ships")
  for _, sh in ipairs(ships and ships:GetChildren() or {}) do
    if sh:GetAttribute("OwnerUserId") == lp.UserId then
      local ok, cf = pcall(sh.GetPivot, sh)
      if ok and (Vector2.new(cf.Position.X, cf.Position.Z) - Vector2.new(pos.X, pos.Z)).Magnitude <= 120 then return true end
    end
  end
  return false
end
local function onFlight(fl)
  if not (st.autoReply and current() and type(fl) == "table" and typeof(fl.to) == "Vector3") then return end
  local uid = tonumber(fl.ownerUserId)
  if not uid or uid == lp.UserId or st.replyUid then return end
  local allies = "," .. tostring(lp:GetAttribute("AlliedUserIds") or "") .. ","
  if allies:find("," .. uid .. ",", 1, true) or not hitsMyPlot(fl.to) then return end
  st.replyUid, st.replyPending = uid, true      -- yang PERTAMA menyerang; berikutnya diabaikan sampai balasan selesai
end
-- peluncuran milik sendiri: dipakai antrean volley (tunggu semua isi kiriman benar-benar keluar)
local function onOwnLaunch(fl)
  if type(fl) ~= "table" or typeof(fl.launcher) ~= "Instance" then return end
  local uid = tonumber(fl.ownerUserId) or fl.launcher:GetAttribute("PlacementOwnerUserId")
  if uid ~= lp.UserId then return end
  st.launched[fl.launcher] = (st.launched[fl.launcher] or 0) + 1
end
table.insert(conns, MissileRemotes:WaitForChild("MissileFlight").OnClientEvent:Connect(function(first, ...)
  if first == "VisualBatch" then
    for _, item in ipairs((...) or {}) do
      for _, fl in ipairs(type(item) == "table" and item or {}) do pcall(onOwnLaunch, fl) end
      pcall(onFlight, item[1])
    end
  else
    pcall(onOwnLaunch, first)
    pcall(onFlight, first)
  end
end))
task.spawn(function()
  while current() do
    if st.replyPending then
      st.replyPending = false
      local uid = st.replyUid
      local p = Players:GetPlayerByUserId(uid)
      local who = p and (tostring(p:GetAttribute("CountryName") or "") ~= "" and (p:GetAttribute("CountryName") .. " - " .. p.DisplayName) or p.DisplayName) or tostring(uid)
      note("DISERANG oleh " .. who .. ": muat kota lalu balas")
      pcall(function() game:GetService("StarterGui"):SetCore("SendNotification", { Title = "Diserang!", Text = who .. " menyerang. Membalas...", Duration = 8 }) end)
      if running then running = false end
      while current() and (running or st.scanning) do task.wait(0.2) end
      loadEnemy(uid)
      task.wait(0.5)
      while current() and st.scanning do task.wait(0.3) end
      local waves = st.planText and parsePlan(st.planText)
      if current() and st.autoReply and waves and st.target and st.enemyUid == uid then
        running, st.serverMsg = true, ""
        runPlan(waves, math.max(0, tonumber(st.gapText) or K.DEFAULT_GAP))
      elseif not waves then
        st.status = "Strike back: the plan has a mistake."
      end
      st.replyUid = nil      -- siap membalas serangan berikutnya
    end
    task.wait(0.3)
  end
end)
-- keybind: Alt (bisa diganti di judul panel) = buka/tutup panel, PageDown = SERANG / BERHENTI, PageUp = ganti ke musuh berikutnya
table.insert(conns, UIS.InputBegan:Connect(function(input, processed)
  if processed or not current() then return end
  local k = input.KeyCode
  if k == K.KEY_FIRE then
    onFire()
  elseif k == K.KEY_NEXT_ENEMY and not running and not st.scanning then
    pickEnemy(1)
  end
end))
local function stop()
  if st.releaseCam then pcall(st.releaseCam) end
  alive, running = false, false
  for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
  pcall(function() gui:Destroy() end)
end
st.stopAll = stop
G.BC_ATTACK = { stop = stop, show = function() win.visible = not win.visible end, shown = function() return win.visible end }
win.run()
