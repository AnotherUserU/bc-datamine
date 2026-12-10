-- Build and Conquer: PASANG LAUNCHER yang dulu dihapus: ASBM (20), Coastal (6), Heavy MRBM (10), Cluster BM (5).
-- Posisi: titik lama dari bc_pasang.json (simpanan plot 3 Des, rotasi asli; Coastal berdiri seperti dulu). Titik lama
-- yang sekarang terisi, atau jumlah yang melebihi titik lama, dapat titik kosong ACAK yang berjauhan dari launcher lain
-- (area misil yang sama, jauh dari gudang). Lahan kosong dicek di game dengan ukuran model asli (GetPartBoundsInBox).
-- Pemasangan memakai remote yang sama dengan game/builder: BuildPlacementRemotes.PlaceBatch {t, p, r}.
-- COBA 1 = pasang satu saja lalu berhenti (lihat dulu). JALAN = sisanya. Jawaban server dicatat ke bc_pasang_log.txt.
if game.GameId ~= 10757247806 and game.PlaceId ~= 128932993700586 then return end
local G = (getgenv and getgenv()) or _G
if G.BC_PASANG then pcall(G.BC_PASANG.stop) G.BC_PASANG = nil end
local GUI_PARENT = (gethui and gethui()) or game:GetService("CoreGui")
local RUN_ID = ("%04x"):format(math.random(0, 0xffff))
G.BCPasangRun = RUN_ID
for _, old in ipairs(GUI_PARENT:GetChildren()) do if old.Name == "BCPasang" then old:Destroy() end end
if not game:IsLoaded() then game.Loaded:Wait() end

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local Http = game:GetService("HttpService")
local lp = Players.LocalPlayer
-- diisi init() sesudah panel muncul (kalau gagal, alasannya tampil di panel, bukan diam)
local Placed, Remotes, PlaceBatch, PlotUtil

local K = {
  PLAN_FILE = "bc_pasang.json",
  LOG_FILE = "bc_pasang_log.txt",
  ORDER = { "ASBMLauncher", "CoastalLauncher", "HeavyMRBMLauncher", "ClusterBMLauncher" },
  TARGET = { ASBMLauncher = 20, CoastalLauncher = 6, HeavyMRBMLauncher = 10, ClusterBMLauncher = 5 },  -- maxPlacement game
  ROT = { ASBMLauncher = 90, CoastalLauncher = 90, HeavyMRBMLauncher = 90, ClusterBMLauncher = 180 },  -- rotasi lama
  AREA = { u0 = 10, u1 = 345, v0 = 5, v1 = 595 },   -- area misil sekarang (koordinat plot)
  SPACING = { 20, 15, 12, 10, 8, 6, 4 },             -- jarak min ke launcher lain, turun kalau tidak dapat
  TRIES = 3000,                                      -- titik acak dicoba per jarak
  NEAR_STORE = 8,                                    -- stud dari gudang / Large Military Factory
  REPLY_WAIT = 3,
  VERIFY_WAIT = 6,
}
local alive = true
local st = { status = "Menyiapkan...", log = {}, cmd = nil, busy = false, done = {}, plan = nil }
local function current() return alive and G.BCPasangRun == RUN_ID end
local logMade = nil
local function flog(msg)
  local line = ("%s %s\n"):format(os.date("%H:%M:%S"), msg)
  if logMade == nil then
    local ok, has = pcall(isfile, K.LOG_FILE)
    logMade = ok and has == true
  end
  if logMade and pcall(appendfile, K.LOG_FILE, line) then return end
  logMade = pcall(writefile, K.LOG_FILE, line)
end
local function note(msg)
  table.insert(st.log, 1, os.date("%H:%M:%S ") .. msg)
  while #st.log > 7 do table.remove(st.log) end
  flog(msg)
end
local SHORT = { ASBMLauncher = "ASBM", CoastalLauncher = "Coastal", HeavyMRBMLauncher = "Heavy MRBM", ClusterBMLauncher = "Cluster" }

-- ===== plot & koordinat (sama dengan builder): u,v = 0..600 dari pojok plot =====
local plot, half
local function toWorld(u, v)
  local p = plot.CFrame:PointToWorldSpace(Vector3.new(u - half.X, 0, v - half.Z))
  return Vector3.new(p.X, plot.Position.Y + plot.Size.Y * 0.5, p.Z)
end
local function toLocal(pos)
  local p = plot.CFrame:PointToObjectSpace(pos)
  return p.X + half.X, p.Z + half.Z
end

-- ===== model contoh (template) untuk ukuran asli =====
local tpl = {}
local function findTemplate(t)
  local folder = RS:FindFirstChild("PlacedDetail")
  local m = folder and folder:FindFirstChild(t)
  if m and m:IsA("Model") and m:FindFirstChildWhichIsA("BasePart", true) then return m, 0 end
  for _, top in ipairs(workspace:GetChildren()) do
    if top ~= Placed and top ~= workspace.Terrain then
      local c = top.Name == t and top or top:FindFirstChild(t, true)
      if c and c:IsA("Model") and c:GetAttribute("PlacementId") == nil and c:FindFirstChildWhichIsA("BasePart", true) then
        return c, 0
      end
    end
  end
  for _, p in ipairs(Placed:GetChildren()) do
    if p:GetAttribute("RoadTemplateName") == t and p:IsA("Model") and p:FindFirstChildWhichIsA("BasePart", true) then
      return p, tonumber(p:GetAttribute("RoadRotationDegrees")) or 0
    end
  end
end
local function template(t)
  if tpl[t] then return tpl[t] end
  local m, r = findTemplate(t)
  if not m then
    local rem = RS:FindFirstChild("BuildTemplateInterestRemotes")
    rem = rem and rem:FindFirstChild("RequestTemplate")
    if rem then pcall(rem.FireServer, rem, t) end
    local t0 = os.clock()
    while not m and os.clock() - t0 < 8 and current() do task.wait(0.5) m, r = findTemplate(t) end
  end
  if not m then return nil end
  local undo = CFrame.Angles(0, -math.rad(r), 0)
  local ok, d = pcall(function()
    local cf, size = m:GetBoundingBox()
    return { bb = undo * cf.Rotation, size = size }
  end)
  if ok then tpl[t] = d end
  return ok and d or nil
end
-- lebar X & Z dunia (stud) model t dengan putaran r
local function extents(t, r)
  local d = template(t)
  if not d then return 3.5, 3.5 end         -- belum ada model: anggap kotak 3.5 (server tetap menolak kalau tabrak)
  local c = CFrame.Angles(0, math.rad(r), 0) * d.bb
  local s = d.size
  local ex = math.abs(c.XVector.X) * s.X + math.abs(c.YVector.X) * s.Y + math.abs(c.ZVector.X) * s.Z
  local ez = math.abs(c.XVector.Z) * s.X + math.abs(c.YVector.Z) * s.Y + math.abs(c.ZVector.Z) * s.Z
  return ex, ez
end

-- ===== lahan kosong =====
local overlap = OverlapParams.new()
overlap.FilterType = Enum.RaycastFilterType.Include
local reserved = {}   -- titik yang sudah dipakai / ditolak di run ini
local function spotFree(t, u, v, r)
  for _, p in ipairs(reserved) do
    if math.abs(p.u - u) < 3 and math.abs(p.v - v) < 3 then return false, "dipakai" end
  end
  local ex, ez = extents(t, r)
  local w = toWorld(u, v)
  -- di dalam plot (4 pojok)
  for _, c in ipairs({ { -1, -1 }, { 1, -1 }, { -1, 1 }, { 1, 1 } }) do
    local lu, lv = toLocal(w + Vector3.new(c[1] * ex / 2, 0, c[2] * ez / 2))
    if lu < 0.5 or lv < 0.5 or lu > plot.Size.X - 0.5 or lv > plot.Size.Z - 0.5 then return false, "di luar plot" end
  end
  local box = CFrame.new(w + Vector3.new(0, 3, 0))
  local parts = workspace:GetPartBoundsInBox(box, Vector3.new(ex * 0.9, 6, ez * 0.9), overlap)
  if #parts > 0 then
    local m = parts[1]:FindFirstAncestorWhichIsA("Model")
    return false, "terisi " .. tostring(m and (m:GetAttribute("RoadTemplateName") or m.Name) or parts[1].Name)
  end
  return true
end
local AD = { "S-300", "S-400", "S-500", "Aquil", "Pantsir", "Mistral", "RapidFire", "AA Gun", "MANPADS", "SAMP", "MICA" }
local function isMissile(t)
  if not t or not (t:find("Launcher") or t:find("Rail")) then return false end
  for _, a in ipairs(AD) do if t:find(a, 1, true) then return false end end
  return true
end
local function layout()
  local mis, store = {}, {}
  for _, b in ipairs(Placed:GetChildren()) do
    if b:GetAttribute("PlacementOwnerUserId") == lp.UserId then
      local t = b:GetAttribute("RoadTemplateName")
      local ok, cf = pcall(b.GetPivot, b)
      if ok and (isMissile(t) or tostring(t):find("Warehouse") or tostring(t):find("Military Factory")) then
        local u, v = toLocal(cf.Position)
        if isMissile(t) then mis[#mis + 1] = { u = u, v = v } else store[#store + 1] = { u = u, v = v } end
      end
    end
  end
  return mis, store
end
local function parity(t)
  for _, s in ipairs(st.plan and st.plan.spots or {}) do
    if s.t == t then return s.u % 1, s.v % 1 end
  end
  return 0.5, 0.5
end
local function newSpot(t, r)
  local mis, store = layout()
  for _, p in ipairs(reserved) do mis[#mis + 1] = p end
  local pu, pv = parity(t)
  local A = K.AREA
  for _, L in ipairs(K.SPACING) do
    for k = 1, K.TRIES do
      if not current() then return nil end
      if k % 300 == 0 then task.wait() end   -- jangan bikin game macet
      local u = math.floor(A.u0 + math.random() * (A.u1 - A.u0)) + pu
      local v = math.floor(A.v0 + math.random() * (A.v1 - A.v0)) + pv
      local ok = true
      for _, s in ipairs(store) do if math.abs(s.u - u) < K.NEAR_STORE + 6 and math.abs(s.v - v) < K.NEAR_STORE + 6 then ok = false break end end
      if ok then for _, m in ipairs(mis) do if (m.u - u) ^ 2 + (m.v - v) ^ 2 < L * L then ok = false break end end end
      if ok and spotFree(t, u, v, r) then return u, v, L end
    end
    task.wait()
  end
  return nil
end

-- ===== pasang satu & tunggu jawaban server =====
local reply = nil
local conns = {}
local function ownCount(t)
  local n = 0
  for _, b in ipairs(Placed:GetChildren()) do
    if b:GetAttribute("PlacementOwnerUserId") == lp.UserId and b:GetAttribute("RoadTemplateName") == t then n = n + 1 end
  end
  return n
end
local function standsAt(t, w)
  for _, b in ipairs(Placed:GetChildren()) do
    if b:GetAttribute("PlacementOwnerUserId") == lp.UserId and b:GetAttribute("RoadTemplateName") == t then
      local ok, cf = pcall(b.GetPivot, b)
      if ok and (Vector2.new(cf.Position.X, cf.Position.Z) - Vector2.new(w.X, w.Z)).Magnitude < 3 then return true end
    end
  end
  return false
end
local function placeOne(t, u, v, r)
  local w = toWorld(u, v)
  reply = nil
  if not pcall(PlaceBatch.FireServer, PlaceBatch, { { t = t, p = w, r = r } }) then return false, "gagal kirim" end
  local t0 = os.clock()
  while not reply and os.clock() - t0 < K.REPLY_WAIT and current() do task.wait(0.05) end
  local why = reply and reply.reason ~= "" and reply.reason or (reply and reply.ok == false and "ditolak") or nil
  t0 = os.clock()
  while os.clock() - t0 < K.VERIFY_WAIT and current() do
    if standsAt(t, w) then return true, why end
    if reply and reply.ok == false then break end
    task.wait(0.25)
  end
  return false, why or "tidak muncul"
end

-- ===== antrean =====
local function buildJobs()
  local jobs = {}
  for _, t in ipairs(K.ORDER) do
    local need = K.TARGET[t] - ownCount(t)
    local olds = {}
    for _, s in ipairs(st.plan and st.plan.spots or {}) do if s.t == t then olds[#olds + 1] = s end end
    for i = 1, math.max(0, need) do
      jobs[#jobs + 1] = { t = t, old = olds[i], r = olds[i] and olds[i].r or K.ROT[t] }
    end
  end
  return jobs
end
local MONEY = { "money", "cash", "afford", "funds", "uang", "insufficient" }
local function runJobs(limit)
  st.busy = true
  local jobs, placed = buildJobs(), 0
  note(("antrean %d launcher (ASBM %d, Coastal %d, Heavy %d, Cluster %d sudah berdiri)"):format(#jobs,
    ownCount("ASBMLauncher"), ownCount("CoastalLauncher"), ownCount("HeavyMRBMLauncher"), ownCount("ClusterBMLauncher")))
  for i, j in ipairs(jobs) do
    if not current() or st.cmd == "stop" or placed >= limit then break end
    local done = false
    for try = 1, 4 do
      if not current() or st.cmd == "stop" then break end
      local u, v, how = nil, nil, nil
      if try == 1 and j.old then
        local free, why = spotFree(j.t, j.old.u, j.old.v, j.r)
        if free then u, v, how = j.old.u, j.old.v, "titik lama" else note(("%s titik lama (%.1f,%.1f) %s"):format(SHORT[j.t], j.old.u, j.old.v, why)) end
      end
      if not u then
        st.status = ("%d/%d: cari lahan kosong untuk %s..."):format(i, #jobs, SHORT[j.t])
        local L
        u, v, L = newSpot(j.t, j.r)
        how = L and ("titik baru, jarak >= %d"):format(L)
      end
      if not u then note(SHORT[j.t] .. ": tidak ada lahan kosong yang muat") break end
      reserved[#reserved + 1] = { u = u, v = v }
      st.status = ("%d/%d: pasang %s di (%.1f,%.1f)"):format(i, #jobs, SHORT[j.t], u, v)
      local ok, why = placeOne(j.t, u, v, j.r)
      if ok then
        placed = placed + 1
        note(("OK %s (%.1f,%.1f) r%d, %s"):format(SHORT[j.t], u, v, j.r, how))
        done = true
        break
      end
      note(("GAGAL %s (%.1f,%.1f): %s"):format(SHORT[j.t], u, v, tostring(why)))
      local low = tostring(why):lower()
      for _, k in ipairs(MONEY) do
        if low:find(k, 1, true) then st.cmd = "stop" note("BERHENTI: uang kurang") break end
      end
    end
    if not done and st.cmd ~= "stop" then note(SHORT[j.t] .. " dilewati") end
  end
  st.busy = false
  local left = #buildJobs()
  st.status = left == 0 and "SELESAI: semua launcher terpasang." or
    (limit == 1 and ("COBA 1 selesai (%d terpasang). Cek di game, lalu JALAN."):format(placed)
      or ("Berhenti. Terpasang %d, sisa %d."):format(placed, left))
  note(st.status)
end

-- ===== mulai: cari remote, plot, rencana (dipanggil sesudah panel muncul) =====
local function need(parent, name)
  local c = parent:WaitForChild(name, 15)
  if not c then error(name .. " tidak ketemu di " .. parent:GetFullName()) end
  return c
end
local function init()
  Placed = need(workspace, "PlacedRoads")
  Remotes = need(RS, "BuildPlacementRemotes")
  PlaceBatch = need(Remotes, "PlaceBatch")
  overlap.FilterDescendantsInstances = { Placed }
  local placed = Remotes:FindFirstChild("RoadPlaced")
  if placed then
    conns[#conns + 1] = placed.OnClientEvent:Connect(function(template, count, _, _, ok, reason)
      reply = { t = template, n = tonumber(count) or 0, ok = ok, reason = type(reason) == "string" and reason or "" }
    end)
  end
  PlotUtil = require(need(RS, "PlotUtil"))
  plot = PlotUtil.GetOwnedPlot(lp.UserId)
  if not plot then error("plot milikmu tidak ketemu, klaim plot dulu") end
  half = plot.Size * 0.5
  pcall(function() st.plan = Http:JSONDecode(readfile(K.PLAN_FILE)) end)
  local nOld = st.plan and st.plan.spots and #st.plan.spots or 0
  st.status = ("Siap. %d titik lama dari %s. Tekan COBA 1."):format(nOld, st.plan and K.PLAN_FILE or "(tidak ada, semua titik baru)")
end

-- ===== panel =====
local gui = Instance.new("ScreenGui")
gui.Name, gui.ResetOnSpawn, gui.ZIndexBehavior = "BCPasang", false, Enum.ZIndexBehavior.Sibling
local frame = Instance.new("Frame")
frame.Size, frame.Position = UDim2.fromOffset(320, 250), UDim2.new(0.5, -160, 0, 80)
frame.BackgroundColor3, frame.BorderSizePixel, frame.Active, frame.Draggable = Color3.fromRGB(22, 24, 30), 0, true, true
frame.Parent = gui
Instance.new("UICorner", frame).CornerRadius = UDim.new(0, 8)
local function label(y, h, size, color)
  local l = Instance.new("TextLabel")
  l.BackgroundTransparency, l.Position, l.Size = 1, UDim2.fromOffset(10, y), UDim2.fromOffset(300, h)
  l.Font, l.TextSize, l.TextColor3 = Enum.Font.Gotham, size, color or Color3.fromRGB(230, 232, 238)
  l.TextXAlignment, l.TextYAlignment, l.TextWrapped, l.Text = Enum.TextXAlignment.Left, Enum.TextYAlignment.Top, true, ""
  l.Parent = frame
  return l
end
local function button(x, w, text, color)
  local b = Instance.new("TextButton")
  b.Position, b.Size, b.Text = UDim2.fromOffset(x, 34), UDim2.fromOffset(w, 28), text
  b.BackgroundColor3, b.TextColor3, b.Font, b.TextSize = color, Color3.new(1, 1, 1), Enum.Font.GothamBold, 12
  b.BorderSizePixel, b.AutoButtonColor = 0, true
  Instance.new("UICorner", b).CornerRadius = UDim.new(0, 6)
  b.Parent = frame
  return b
end
label(8, 20, 14).Text = "Pasang ASBM / Coastal / Heavy MRBM / Cluster"
local cobaBtn = button(10, 92, "COBA 1", Color3.fromRGB(60, 120, 200))
local jalanBtn = button(108, 92, "JALAN", Color3.fromRGB(50, 150, 90))
local stopBtn = button(206, 70, "STOP", Color3.fromRGB(170, 60, 60))
local closeBtn = button(282, 28, "X", Color3.fromRGB(70, 72, 80))
local statusLbl = label(70, 40, 12)
local logLbl = label(112, 132, 11, Color3.fromRGB(160, 165, 175))
logLbl.Font = Enum.Font.Code
local function clicked(cmd) return function() if current() then st.cmd = cmd end end end
table.insert(conns, cobaBtn.MouseButton1Click:Connect(clicked("coba")))
table.insert(conns, jalanBtn.MouseButton1Click:Connect(clicked("jalan")))
table.insert(conns, stopBtn.MouseButton1Click:Connect(clicked("stop")))
table.insert(conns, closeBtn.MouseButton1Click:Connect(clicked("tutup")))
gui.Parent = GUI_PARENT

local function stop()
  alive = false
  for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
  pcall(function() gui:Destroy() end)
end
G.BC_PASANG = { stop = stop }

-- pekerja: perintah tombol dikerjakan di sini (tombol hanya menyetel st.cmd)
task.spawn(function()
  st.status = "Memuat remote & plot..."
  local ok, err = pcall(init)
  if not ok then
    st.status = "GAGAL mulai: " .. tostring(err)
    flog(st.status)
    plot = nil
  end
  while current() do
    local cmd = st.cmd
    if cmd == "tutup" then stop() break end
    if (cmd == "coba" or cmd == "jalan") and not st.busy and plot then
      st.cmd = nil
      local ok, err = pcall(runJobs, cmd == "coba" and 1 or math.huge)
      if not ok then st.busy = false st.status = "ERROR: " .. tostring(err) note(st.status) end
    elseif cmd == "stop" and not st.busy then
      st.cmd = nil
    end
    task.wait(0.2)
  end
end)
-- loop panel
task.spawn(function()
  while current() and gui.Parent do
    statusLbl.Text = st.status
    logLbl.Text = table.concat(st.log, "\n")
    task.wait(0.25)
  end
end)
