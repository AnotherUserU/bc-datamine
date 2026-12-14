-- Build and Conquer: ukur lebar x panjang (stud) SEMUA bangunan yang bisa dibangun. Tidak memasang apa pun.
-- Cara (sama seperti kamu klik manual, tapi otomatis):
--   1. buka menu build (BuildModeGui.BuildMenuRequest), lalu pilih bangunan satu per satu lewat
--      SelectedBuildItem/SelectedBuildTemplate (yang diisi tombol menu); game sendiri meminta modelnya ke server
--      (RequestTemplate) dan memunculkan blueprint. Tidak pernah klik pasang;
--   2. salin model, buang lantai dasar pulau seperti server (IslandBaseSlabs.Strip), putar ke rotasi 0;
--   3. ukur seperti hitungan crowding (CityRequirements.GetModelHorizontalBounds): semua part, kotak sumbu X/Z.
-- Hasil di folder workspace executor: bc_ukuran.json (lengkap) + bc_ukuran.txt (ringkas), status bc_ukuran_status.txt.
-- Jalankan lagi = hanya mengukur yang belum terukur (hasil lama digabung). getgenv().BCUkurUlang = true = ukur ulang semua.
local G = getgenv and getgenv() or _G
local OUT_JSON, OUT_TXT, STATUS = "bc_ukuran.json", "bc_ukuran.txt", "bc_ukuran_status.txt"
local REPLY_TIMEOUT, STREAM_TIMEOUT = 4, 8
local VERSION = 2 -- v2: ukuran pada rotasi 0 seperti saat dipasang (rotasi bawaan template ikut) + contoh nyata
local lp = game:GetService("Players").LocalPlayer

local RS = game:GetService("ReplicatedStorage")
local Http = game:GetService("HttpService")
local function status(msg)
  print("[ukur] " .. msg)
  pcall(writefile, STATUS, os.date("%H:%M:%S ") .. msg .. "\n")
end

local function find(parent, name, timeout)
  local child = parent:FindFirstChild(name)
  if child or not timeout then return child end
  return parent:WaitForChild(name, timeout)
end

local remotes = find(RS, "BuildTemplateInterestRemotes", 10)
local request = remotes and find(remotes, "RequestTemplate", 10)
local okCat, Catalog = pcall(require, find(RS, "BuildCatalog", 10))
local okReq, CityReq = pcall(require, find(RS, "CityRequirements", 10))
local okSlab, Slabs = pcall(require, find(RS, "IslandBaseSlabs", 10))
if not request or not okCat or type(Catalog) ~= "table" or type(Catalog.Items) ~= "table" then
  status("GAGAL: RequestTemplate atau BuildCatalog tidak ditemukan")
  return
end

-- hasil lama
local known = {}
if not G.BCUkurUlang then
  pcall(function() known = Http:JSONDecode(readfile(OUT_JSON)) end)
end

-- daftar template yang bisa dibangun
local todo, seen = {}, {}
for id, item in pairs(Catalog.Items) do
  local t = type(item) == "table" and item.templateName
  if t and not seen[t] and not item.devOnly then
    seen[t] = true
    local buildable = true
    if Catalog.IsBuildableTemplate then
      local ok, res = pcall(Catalog.IsBuildableTemplate, t)
      buildable = ok and res ~= false
    end
    if buildable and not (known[t] and known[t].v == VERSION) then
      todo[#todo + 1] = { t = t, id = id, name = item.displayName, kind = item.kind, cat = item.category, sub = item.subcategory,
                          worldAligned = item.worldAlignedRotation == true }
    end
  end
end
table.sort(todo, function(a, b) return a.t < b.t end)
status(("mulai: %d template perlu diukur (%d sudah ada)"):format(#todo, (function() local n = 0 for _ in pairs(known) do n += 1 end return n end)()))

-- menu build: buka sekali, pilih lewat nilai yang sama dengan tombol menu
local gui = lp:WaitForChild("PlayerGui"):WaitForChild("BuildModeGui", 15)
local selTemplate = gui and gui:FindFirstChild("SelectedBuildTemplate")
local selItem = gui and gui:FindFirstChild("SelectedBuildItem")
local deleteMode = gui and gui:FindFirstChild("DeleteRoadMode")
local menuRequest = gui and gui:FindFirstChild("BuildMenuRequest")
if menuRequest then pcall(menuRequest.Fire, menuRequest, true) end
task.wait(0.5)
local function pickBuilding(entry)
  if deleteMode then pcall(function() deleteMode.Value = false end) end
  if selItem then pcall(function() selItem.Value = entry and tostring(entry.name or "") or "" end) end
  if selTemplate then
    return pcall(function() selTemplate.Value = entry and entry.t or "" end)
  end
  return false
end

-- jawaban server: (templateName, path dari Workspace)
local paths = {}
local conn = request.OnClientEvent:Connect(function(name, path)
  if typeof(name) == "string" and typeof(path) == "table" then paths[name] = path end
end)

local function resolve(path)
  local node = workspace
  for _, seg in ipairs(path) do
    node = node and find(node, seg, STREAM_TIMEOUT)
  end
  return node
end

local function partCount(m)
  local n = 0
  for _, d in ipairs(m:GetDescendants()) do if d:IsA("BasePart") then n += 1 end end
  return n
end

local function bounds(m)
  -- same corners as CityRequirements.GetModelHorizontalBounds, model already at identity rotation
  if okReq and type(CityReq) == "table" and CityReq.GetModelHorizontalBounds then
    local ok, b = pcall(CityReq.GetModelHorizontalBounds, m)
    if ok and type(b) == "table" and b.minX and b.minX < math.huge then return b end
  end
  local b = { minX = math.huge, maxX = -math.huge, minZ = math.huge, maxZ = -math.huge }
  for _, d in ipairs(m:GetDescendants()) do
    if d:IsA("BasePart") then
      local h = d.Size * 0.5
      for _, sx in ipairs({ -1, 1 }) do for _, sy in ipairs({ -1, 1 }) do for _, sz in ipairs({ -1, 1 }) do
        local p = d.CFrame:PointToWorldSpace(Vector3.new(h.X * sx, h.Y * sy, h.Z * sz))
        b.minX, b.maxX = math.min(b.minX, p.X), math.max(b.maxX, p.X)
        b.minZ, b.maxZ = math.min(b.minZ, p.Z), math.max(b.maxZ, p.Z)
      end end end
    end
  end
  return b
end

local function round(x) return math.floor(x * 100 + 0.5) / 100 end

local function measure(entry)
  paths[entry.t] = nil
  if pickBuilding(entry) ~= true then request:FireServer(entry.t) end -- menu build tidak ada: minta sendiri
  local t0 = os.clock()
  while not paths[entry.t] and os.clock() - t0 < REPLY_TIMEOUT do task.wait(0.05) end
  if not paths[entry.t] then -- game tidak meminta (mis. bangunan terkunci): minta sendiri sekali
    request:FireServer(entry.t)
    local t1 = os.clock()
    while not paths[entry.t] and os.clock() - t1 < REPLY_TIMEOUT do task.wait(0.05) end
  end
  local path = paths[entry.t]
  if not path then return nil, "server tidak menjawab" end
  local model = resolve(path)
  if not model or not model:IsA("Model") then return nil, "model tidak ter-stream: " .. table.concat(path, "/") end
  -- tunggu semua part masuk (jumlah part stabil 0.5 detik)
  local last, stable = -1, os.clock()
  while os.clock() - t0 < REPLY_TIMEOUT + STREAM_TIMEOUT do
    local n = partCount(model)
    if n ~= last then last, stable = n, os.clock() elseif n > 0 and os.clock() - stable > 0.5 then break end
    task.wait(0.1)
  end
  if last <= 0 then return nil, "model tanpa part" end
  -- rotasi 0 saat dipasang = CFrame.Angles(0, 0, 0) * rotasi pivot template (RoadPlacement), kecuali worldAlignedRotation
  local rot0 = entry.worldAligned and CFrame.new() or model:GetPivot().Rotation
  local _, yaw = model:GetPivot():ToOrientation()
  local copy = model:Clone()
  if not copy then return nil, "tidak bisa disalin (Archivable mati)" end
  copy:PivotTo(rot0)
  local slabs = 0
  if okSlab and type(Slabs) == "table" and Slabs.Strip then
    local ok, n = pcall(Slabs.Strip, copy, entry.t)
    slabs = ok and n or 0
  end
  local b = bounds(copy)
  copy:Destroy()
  local rawCopy = model:Clone() -- before slab removal, for reference
  rawCopy:PivotTo(rot0)
  local raw = bounds(rawCopy)
  rawCopy:Destroy()
  return {
    name = entry.name, id = entry.id, kind = entry.kind, cat = entry.cat, sub = entry.sub,
    w = round(b.maxX - b.minX), d = round(b.maxZ - b.minZ),
    cx = round((b.maxX + b.minX) / 2), cz = round((b.maxZ + b.minZ) / 2), -- tengah kotak dari pivot (rotasi 0)
    slabs = slabs, parts = last, yaw = round(math.deg(yaw)), v = VERSION,
    raw_w = round(raw.maxX - raw.minX), raw_d = round(raw.maxZ - raw.minZ),
    raw_cx = round((raw.maxX + raw.minX) / 2), raw_cz = round((raw.maxZ + raw.minZ) / 2),
  }
end

-- contoh nyata: satu bangunan terpasang per jenis (punya siapa saja yang ter-stream), ukuran dunia + rotasinya
local function placedSamples()
  local folder = workspace:FindFirstChild("PlacedRoads")
  if not folder then return end
  for _, m in ipairs(folder:GetChildren()) do
    local t = m:IsA("Model") and m:GetAttribute("RoadTemplateName")
    local k = t and known[t]
    if k and not k.placed_w and m:GetAttribute("RoadSegment") == nil then
      local rot = tonumber(m:GetAttribute("RoadRotationDegrees"))
      local b = rot and bounds(m)
      if b and b.minX < math.huge then
        k.placed_w, k.placed_d, k.placed_rot = round(b.maxX - b.minX), round(b.maxZ - b.minZ), rot
        local piv = m:GetPivot().Position
        k.placed_cx, k.placed_cz = round((b.maxX + b.minX) / 2 - piv.X), round((b.maxZ + b.minZ) / 2 - piv.Z)
      end
    end
  end
end

local function save()
  pcall(writefile, OUT_JSON, Http:JSONEncode(known))
  local names, lines = {}, {}
  for t in pairs(known) do names[#names + 1] = t end
  table.sort(names)
  for _, t in ipairs(names) do
    local k = known[t]
    lines[#lines + 1] = ("%s | %s | %.2f x %.2f | pusat %.2f,%.2f | slab %d | tanpa buang slab %s x %s | terpasang %s x %s rot %s"):format(
      t, tostring(k.name), k.w, k.d, k.cx, k.cz, k.slabs or 0, tostring(k.raw_w), tostring(k.raw_d),
      tostring(k.placed_w or "-"), tostring(k.placed_d or "-"), tostring(k.placed_rot or "-"))
  end
  pcall(writefile, OUT_TXT, table.concat(lines, "\n") .. "\n")
end

local okN, failed = 0, {}
for i, entry in ipairs(todo) do
  local ok, res, why = pcall(measure, entry)
  if ok and res then
    known[entry.t] = res
    okN += 1
  else
    failed[#failed + 1] = entry.t .. ": " .. tostring(ok and why or res)
  end
  if i % 10 == 0 then
    save()
    status(("%d/%d diukur, %d gagal"):format(i, #todo, #failed))
  end
end
conn:Disconnect()
pickBuilding(nil) -- lepas pilihan terakhir
pcall(placedSamples)
if menuRequest then pcall(menuRequest.Fire, menuRequest, false) end
save()
pcall(writefile, "bc_ukuran_gagal.txt", table.concat(failed, "\n") .. "\n")
status(("SELESAI: %d diukur, %d gagal (daftar di bc_ukuran_gagal.txt). Jalankan lagi untuk mencoba yang gagal."):format(okN, #failed))
