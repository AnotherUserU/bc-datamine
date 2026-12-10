-- Build and Conquer: PENDETEKSI STUD (ukuran tapak) + stats bangunan. INTERNAL (Potassium). READ ONLY.
-- Versi internal dari bc_collect.lua (external). Dua cara:
--   1. LANGSUNG: pegang bangunan di mode build -> ukuran kotak putih (PlacementPreviewBoundsGuide) tampil
--      di panel dan dicatat. Sama persis dengan versi external.
--   2. DUMP SEMUA: baca katalog game (BuildCatalog) untuk SEMUA bangunan sekaligus. Ukuran dari
--      placementFootprint kalau ada, kalau tidak dari model template game (diminta ke server kalau belum ada).
-- Output (folder workspace executor):
--   bc_footprint.txt : nama | template | harga | A x B stud | A/2 x B/2 jalan | raw X x Z | sumber
--   bc_stats.txt     : nama | template | harga | steel | level | listrik | pekerja | air | jalan | ... | efek
-- Bangunan yang sudah tercatat dilewati (bisa dicicil). Jalankan ulang = versi lama berhenti.
if game.GameId ~= 10757247806 and game.PlaceId ~= 128932993700586 then return end
-- auto rejoin: daftarkan script ini + muat util.lua sekali (lihat util.lua)
do
  local G = (getgenv and getgenv()) or _G
  G.BC_RELOAD = G.BC_RELOAD or {}
  G.BC_RELOAD["studs.lua"] = true
  if not G.BC_UTIL and not G.BC_UTIL_LOADING then
    G.BC_UTIL_LOADING = true
    task.spawn(function()
      pcall(function() loadstring(game:HttpGet("https://raw.githubusercontent.com/AnotherUserU/bc-datamine/main/util.lua"))() end)
      G.BC_UTIL_LOADING = nil
    end)
  end
end
local G = (getgenv and getgenv()) or _G
if G.BC_STUDS then pcall(G.BC_STUDS.stop) G.BC_STUDS = nil end
local GUI_PARENT = (gethui and gethui()) or game:GetService("CoreGui")
for _, old in ipairs(GUI_PARENT:GetChildren()) do
  if old.Name == "BCStuds" then old:Destroy() end
end
local RUN_ID = ("%04x"):format(math.random(0, 0xffff))
G.BCStudsRun = RUN_ID

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local lp = Players.LocalPlayer
local Catalog = require(RS:WaitForChild("BuildCatalog"))

local K = {
  FOOT_FILE = "bc_footprint.txt",
  STATS_FILE = "bc_stats.txt",
  STUD_PER_ROAD = 2,
  POLL = 0.15,             -- detik antar pembacaan bangunan yang dipegang
  TEMPLATE_WAIT = 4,       -- detik menunggu model template dari server
  PARALLEL = 12,           -- permintaan template sekaligus saat dump
}

local alive, conns = true, {}
local st = { holding = "", status = "Pegang bangunan di mode build, atau tekan DUMP SEMUA.", nFoot = 0, nStats = 0 }
local function current() return alive and G.BCStudsRun == RUN_ID end

-- ===== file =====
local function loadDone(file)
  local set, n = {}, 0
  local ok, text = pcall(readfile, file)
  if ok and type(text) == "string" then
    for line in text:gmatch("[^\n]+") do
      local key = line:match("^.- | (.-) | ")   -- kolom kedua = template
      if key and not set[key] then set[key] = true n = n + 1 end
    end
  end
  return set, n
end
local doneFoot, doneStats
doneFoot, st.nFoot = loadDone(K.FOOT_FILE)
doneStats, st.nStats = loadDone(K.STATS_FILE)
local function append(file, line)
  pcall(function()
    if appendfile then appendfile(file, line .. "\n") else
      local ok, old = pcall(readfile, file)
      writefile(file, (ok and old or "") .. line .. "\n")
    end
  end)
end

-- ===== catat satu bangunan =====
local function writeFoot(it, x, z, source)
  local t = it.templateName
  if doneFoot[t] then return end
  local a, b = math.floor(x + 0.5), math.floor(z + 0.5)
  if a > b then a, b = b, a end
  doneFoot[t] = true
  st.nFoot = st.nFoot + 1
  append(K.FOOT_FILE, ("%s | %s | %s | %d x %d stud | %g x %g jalan | raw %.2f x %.2f | %s"):format(
    tostring(it.displayName or t), t, tostring(it.cost or "?"), a, b, a / K.STUD_PER_ROAD, b / K.STUD_PER_ROAD,
    x, z, source))
end
local function steelOf(it)
  local ok, s = pcall(Catalog.GetSteelCost, it)
  return ok and s or 0
end
local function limitOf(it)
  local ok, lim = pcall(Catalog.GetPlacementLimit, it, lp)
  return ok and lim or nil
end
local function effectsText(it)
  local parts = {}
  for k, v in pairs(type(it.effects) == "table" and it.effects or {}) do parts[#parts + 1] = k .. "=" .. tostring(v) end
  table.sort(parts)
  return table.concat(parts, " ")
end
local function writeStats(it)
  local t = it.templateName
  if doneStats[t] then return end
  doneStats[t] = true
  st.nStats = st.nStats + 1
  append(K.STATS_FILE, ("%s | %s | $%s | steel %s | level %s | listrik %s | pekerja %s | air %s | jalan %s | " ..
    "suplai listrik %s range %s | suplai air range %s | batas %s | %s/%s | efek: %s"):format(
    tostring(it.displayName or t), t, tostring(it.cost or 0), tostring(steelOf(it)), tostring(it.minimumCityLevel or 1),
    tostring(it.energyDemand or 0), tostring(it.workersRequired or 0), it.waterRequired and "ya" or "tidak",
    tostring(it.roadAccessRadius or "-"), tostring(it.energySupply or 0), tostring(it.energyRange or 0),
    tostring(it.waterSupplyRange or (it.waterGlobalSupply and "global") or 0), tostring(limitOf(it) or "-"),
    tostring(it.category or "?"), tostring(it.subcategory or "-"), effectsText(it)))
end

-- ===== 1. bangunan yang sedang dipegang =====
local pendingKey
local function pollHeld()
  local g = lp.PlayerGui:FindFirstChild("BuildModeGui")
  local sel = g and g:FindFirstChild("SelectedBuildTemplate")
  local t = sel and sel.Value or ""
  if t == "" then st.holding = "" pendingKey = nil return end
  local it = Catalog.GetItemByTemplateName(t)
  local guide = workspace:FindFirstChild("PlacementPreviewBoundsGuide")
  local ok, size = pcall(function() return guide and guide.Size end)
  if not (ok and size and size.X > 0) then
    st.holding = t .. "  (arahkan ke grid sampai kotak putih muncul)"
    pendingKey = nil
    return
  end
  local a, b = math.floor(size.X + 0.5), math.floor(size.Z + 0.5)
  st.holding = ("%s  %d x %d stud (%g x %g jalan)%s"):format(t, a, b, a / K.STUD_PER_ROAD, b / K.STUD_PER_ROAD,
    doneFoot[t] and "  [tercatat]" or "")
  if not it or doneFoot[t] then return end
  -- catat hanya kalau ukuran sama dua pembacaan berturut-turut (kotak sudah stabil)
  local key = ("%s|%.2f|%.2f"):format(t, size.X, size.Z)
  if pendingKey ~= key then pendingKey = key return end
  writeFoot(it, size.X, size.Z, "kotak putih")
  writeStats(it)
end

-- ===== 2. dump semua dari katalog =====
local function templateSize(t)
  local folder = RS:FindFirstChild("PlacedDetail")
  local model = folder and folder:FindFirstChild(t)
  if not model then
    local remotes = RS:FindFirstChild("BuildTemplateInterestRemotes")
    local reqT = remotes and remotes:FindFirstChild("RequestTemplate")
    if reqT then pcall(reqT.FireServer, reqT, t) end
    model = folder and folder:WaitForChild(t, K.TEMPLATE_WAIT)
  end
  if not model then return nil end
  local ok, size = pcall(model.GetExtentsSize, model)
  return ok and size or nil
end
local function dumpAll()
  local list = {}
  for _, it in pairs(Catalog.Items) do
    if type(it) == "table" and it.templateName and (it.kind == "Building" or it.kind == "Road") then
      list[#list + 1] = it
    end
  end
  table.sort(list, function(a, b) return tostring(a.templateName) < tostring(b.templateName) end)
  local done, missing, running = 0, 0, 0
  for i, it in ipairs(list) do
    if not current() then return end
    writeStats(it)
    if not doneFoot[it.templateName] then
      local fp = it.placementFootprint
      if typeof(fp) == "Vector2" then
        writeFoot(it, fp.X, fp.Y, "placementFootprint")
      else
        while running >= K.PARALLEL do task.wait(0.1) end
        running = running + 1
        task.spawn(function()
          local size = templateSize(it.templateName)
          if size then writeFoot(it, size.X, size.Z, "model template") else missing = missing + 1 end
          running = running - 1
        end)
      end
    end
    done = i
    st.status = ("Dump %d/%d bangunan..."):format(done, #list)
  end
  while running > 0 do task.wait(0.2) end
  st.status = ("Dump selesai: %d bangunan. %d ukuran tidak bisa dibaca (pegang di mode build untuk melengkapi).")
    :format(#list, missing)
end

-- ===== panel =====
local gui = Instance.new("ScreenGui")
gui.Name, gui.ResetOnSpawn, gui.DisplayOrder = "BCStuds", false, 60
local frame = Instance.new("Frame")
frame.Size, frame.Position = UDim2.fromOffset(340, 150), UDim2.new(0.5, -170, 0, 12)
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
label(8, 18, 14, Enum.Font.GothamBold).Text = "Pendeteksi Stud (geser di sini)"
local holdLbl = label(30, 34, 13, Enum.Font.GothamBold, Color3.fromRGB(232, 212, 77))
local statusLbl = label(66, 40, 12)
local btn = Instance.new("TextButton")
btn.Position, btn.Size, btn.Text = UDim2.fromOffset(10, 110), UDim2.new(1, -20, 0, 30), "DUMP SEMUA DARI KATALOG"
btn.Font, btn.TextSize, btn.TextColor3, btn.BorderSizePixel = Enum.Font.GothamBold, 13, Color3.new(1, 1, 1), 0
btn.BackgroundColor3 = Color3.fromRGB(40, 150, 80)
btn.Parent = frame
Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 6)
local dumping = false
table.insert(conns, btn.MouseButton1Click:Connect(function()
  if dumping or not current() then return end
  dumping = true
  task.spawn(function()
    local ok, err = pcall(dumpAll)
    if not ok then st.status = "Dump error: " .. tostring(err) end
    dumping = false
  end)
end))
gui.Parent = GUI_PARENT

G.BC_STUDS = { stop = function()
  alive = false
  for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
  pcall(function() gui:Destroy() end)
end }

task.spawn(function()
  while current() and gui.Parent do
    pcall(pollHeld)
    pcall(function()
      holdLbl.Text = st.holding ~= "" and ("DIPEGANG: " .. st.holding) or "Tidak memegang bangunan"
      statusLbl.Text = ("%s\nTercatat: ukuran %d, stats %d  (%s, %s)"):format(st.status, st.nFoot, st.nStats,
        K.FOOT_FILE, K.STATS_FILE)
      btn.Text = dumping and "Mendump..." or "DUMP SEMUA DARI KATALOG"
    end)
    task.wait(K.POLL)
  end
  G.BC_STUDS.stop()
end)
