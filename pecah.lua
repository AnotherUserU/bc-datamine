-- Build and Conquer: PEMECAH GUDANG, AA, MISSILE. INTERNAL (Potassium).
-- Memindah gedung (tool Move game: RelocateBuilding) mengikuti rencana bc_pecah.json: apartemen minggir dulu, gudang masuk,
-- lalu AA dan drone disebar. TIDAK menghapus apa pun. Bisa dilanjutkan: progres dibaca dari gedung yang benar-benar berdiri.
-- COBA 1 = satu langkah lalu berhenti. Kalau gedung pindah ke titik yang salah, langsung berhenti. PVP harus mati.
-- Setelah selesai semua: bc_blueprint.json diganti versi pecah (yang lama dicadangkan), supaya builder tidak mengembalikan.
-- Thread: tombol hanya mengubah bendera; panel diperbarui thread panel; pemindahan di thread kerja. Log: bc_pecah_log.txt
if game.GameId ~= 10757247806 then return end
local G = (getgenv and getgenv()) or _G
if G.BC_PECAH then pcall(G.BC_PECAH.stop) G.BC_PECAH = nil end
local GUI_PARENT = (gethui and gethui()) or game:GetService("CoreGui")
local RUN_ID = ("%04x"):format(math.random(0, 0xffff))
G.BCPecahRun = RUN_ID
for _, old in ipairs(GUI_PARENT:GetChildren()) do
  if old.Name == "BCPecah" then old:Destroy() end
end
if not game:IsLoaded() then game.Loaded:Wait() end
local RS, Http = game:GetService("ReplicatedStorage"), game:GetService("HttpService")
local lp = game:GetService("Players").LocalPlayer
local Placed = workspace:WaitForChild("PlacedRoads")
local Move = RS:WaitForChild("BuildPlacementRemotes"):WaitForChild("RelocateBuilding", 15)
local K = { PLAN = "bc_pecah.json", LOG = "bc_pecah_log.txt", STATE = "bc_bpbuild_state.json", P = 600, NEAR = 0.7, WAIT = 6, GAP = 0.15,
  TRIES = 3, ROUNDS = 6, STABLE = 8 }
local alive, conns = true, {}
local function current() return alive and G.BCPecahRun == RUN_ID end
local V = { mode = "diam", status = "Menyiapkan...", done = 0, total = 0, skip = 0, log = {} }
local lines = {}
local function note(fmt, ...)
  local s = os.date("%H:%M:%S ") .. fmt:format(...)
  lines[#lines + 1] = s
  table.insert(V.log, 1, s)
  while #V.log > 6 do table.remove(V.log) end
  pcall(writefile, K.LOG, table.concat(lines, string.char(10)) .. string.char(10))
end

-- ===== MESIN =====
local plan, state, plot, half
local function load()
  local ok, err = pcall(function() plan = Http:JSONDecode(readfile(K.PLAN)) end)
  if not ok then return "File " .. K.PLAN .. " tidak ada / rusak: " .. tostring(err) end
  ok, err = pcall(function() state = Http:JSONDecode(readfile(K.STATE)) end)
  if not ok or not tonumber(state.rot) then return "Arah blueprint tidak terbaca (" .. K.STATE .. ")" end
  if not Move then return "Remote RelocateBuilding tidak ada (game di-update?)" end
  for _, p in ipairs(workspace:WaitForChild("Plots"):GetChildren()) do
    if p:IsA("BasePart") and p:GetAttribute("OwnerUserId") == lp.UserId then plot = p end
  end
  if not plot then return "Plot belum ditemukan" end
  half = plot.Size * 0.5
  return nil
end
-- koordinat blueprint -> plot (sama dengan Automatic Building)
local function toPlot(u, v)
  if state.mirror then u = K.P - u end
  for _ = 1, math.floor(state.rot / 90) % 4 do u, v = K.P - v, u end
  return u, v
end
local function toWorld(u, v)
  return plot.CFrame:PointToWorldSpace(Vector3.new(u - half.X, 0, v - half.Z))
end
local function locate(m)
  local x, z = tonumber(m:GetAttribute("RoadGridX")), tonumber(m:GetAttribute("RoadGridZ"))
  if not (x and z) then return nil end
  local p = plot.CFrame:PointToObjectSpace(Vector3.new(x, 0, z))
  return p.X + half.X, p.Z + half.Z
end
-- indeks gedungku per jenis
local own, fresh, reply = {}, {}, nil
local function isMine(m) return m:GetAttribute("PlacementOwnerUserId") == lp.UserId end
local function scan()
  own = {}
  local n = 0
  for _, m in ipairs(Placed:GetChildren()) do
    if isMine(m) then
      local t = m:GetAttribute("RoadTemplateName")
      local u, v = locate(m)
      if t and u then
        own[t] = own[t] or {}
        own[t][m] = { u = u, v = v }
        n = n + 1
      end
    end
  end
  return n
end
local function find(t, u, v)
  for m, p in pairs(own[t] or {}) do
    if m.Parent == Placed and math.abs(p.u - u) <= K.NEAR and math.abs(p.v - v) <= K.NEAR then return m, p end
  end
end
-- satu pemindahan: "selesai" | "dilewati" | "gagal" | "salah"
local function moveOne(op)
  local tu, tv = toPlot(op.to[1], op.to[2])
  if find(op.t, tu, tv) then return "selesai" end
  local fu, fv = toPlot(op.from[1], op.from[2])
  local m = find(op.t, fu, fv)
  if not m then return "dilewati" end
  local w = toWorld(tu, tv)
  local okP, pv = pcall(m.GetPivot, m)
  local rot = ((tonumber(m:GetAttribute("RoadRotationDegrees")) or 0) + (op.rot or 0)) % 360
  table.clear(fresh)
  reply = nil
  own[op.t][m] = nil
  if not pcall(Move.FireServer, Move, m, Vector3.new(w.X, okP and pv.Position.Y or w.Y, w.Z), rot) then return "gagal" end
  local t0 = os.clock()
  while os.clock() - t0 < K.WAIT and current() do
    -- server mengganti model lama dengan yang baru, atau memindah model yang sama: dua-duanya dicek
    for _, c in ipairs({ m, table.unpack(fresh) }) do
      if c.Parent == Placed and c:GetAttribute("RoadTemplateName") == op.t and isMine(c) then
        local u, v = locate(c)
        if u and math.abs(u - tu) <= K.NEAR and math.abs(v - tv) <= K.NEAR then
          own[op.t][c] = { u = u, v = v }
          return "selesai"
        end
      end
    end
    task.wait(0.05)
  end
  -- belum sampai: pastikan keadaannya sebelum memutuskan
  scan()
  if find(op.t, tu, tv) then return "selesai" end
  if find(op.t, fu, fv) then return "gagal" end
  return "salah"
end
local function pvp() return lp:GetAttribute("PvpEnabled") == true end
local function ready(n)
  return n >= math.floor((tonumber(state.known) or 0) * 0.3) and n > 0
end
-- tahap 1 (gudang) harus urut; tahap 2 (AA & drone) boleh berputar, yang terhalang dicoba lagi belakangan
local function waitGo()
  while current() and (V.mode == "diam" or pvp()) do
    V.status = pvp() and V.mode ~= "diam" and "Matikan PVP dulu, gedung tidak bisa dipindah." or
      ("Siap. %d dari %d langkah beres."):format(V.done, V.total)
    task.wait(0.2)
  end
  return current()
end
local function after()
  if V.mode == "coba" then V.mode = "diam" note("COBA 1 selesai, berhenti. Lihat hasilnya dulu.") end
end
local function halt(fmt, ...)
  V.mode = "diam"
  V.halted = fmt:format(...)
  note("BERHENTI: %s", V.halted)
end
local function run()
  for i, op in ipairs(plan.seq) do
    local tries = 0
    while true do
      if not waitGo() then return end
      V.status = ("Gudang: langkah %d/%d, %s -> (%.1f, %.1f)"):format(i, #plan.seq, op.t, op.to[1], op.to[2])
      local before = find(op.t, toPlot(op.to[1], op.to[2])) ~= nil
      local r = moveOne(op)
      if r == "selesai" then
        V.done = V.done + 1
        if not before then after() task.wait(K.GAP) end
        break
      elseif r == "dilewati" then
        halt("%s di (%.1f, %.1f) tidak ditemukan, urutan tidak aman dilanjutkan", op.t, op.from[1], op.from[2])
        return
      elseif r == "salah" then
        halt("%s pindah ke titik yang tidak diminta (tujuan %.1f, %.1f)", op.t, op.to[1], op.to[2])
        return
      end
      tries = tries + 1
      note("gagal %d: %s (%.1f,%.1f) -> (%.1f,%.1f) %s", tries, op.t, op.from[1], op.from[2], op.to[1], op.to[2], tostring(reply or ""))
      if tries >= K.TRIES then
        halt("server menolak langkah %d (%s)", i, op.t)
        return
      end
      task.wait(1)
    end
  end
  local queue = plan.free
  for round = 1, K.ROUNDS do
    local rest, moved = {}, 0
    for i, op in ipairs(queue) do
      if not waitGo() then return end
      V.status = ("AA & drone putaran %d: %d/%d, %s"):format(round, i, #queue, op.t)
      local before = find(op.t, toPlot(op.to[1], op.to[2])) ~= nil
      local r = moveOne(op)
      if r == "selesai" then
        V.done = V.done + 1
        if not before then moved = moved + 1 after() task.wait(K.GAP) end
      elseif r == "dilewati" then
        V.skip = V.skip + 1
        note("dilewati: %s (%.1f,%.1f) tidak berdiri", op.t, op.from[1], op.from[2])
      elseif r == "salah" then
        halt("%s pindah ke titik yang tidak diminta", op.t)
        return
      else
        rest[#rest + 1] = op
        if round == 1 then note("ditunda: %s -> (%.1f,%.1f) %s", op.t, op.to[1], op.to[2], tostring(reply or "")) end
      end
    end
    queue = rest
    if #queue == 0 or moved == 0 then break end
  end
  V.left = #queue
  for _, op in ipairs(queue) do note("TIDAK BISA: %s (%.1f,%.1f) -> (%.1f,%.1f)", op.t, op.from[1], op.from[2], op.to[1], op.to[2]) end
  local ok, err = pcall(function()
    local old = readfile("bc_blueprint.json")
    if not (isfile and isfile("bc_blueprint_sebelum_pecah.json")) then writefile("bc_blueprint_sebelum_pecah.json", old) end
    writefile("bc_blueprint.json", readfile("bc_blueprint_pecah.json"))
  end)
  note(ok and "bc_blueprint.json diganti versi pecah" or ("blueprint TIDAK diganti: " .. tostring(err)))
  V.finished = true
  V.mode = "diam"
  V.status = ("SELESAI. %d beres, %d tidak berdiri, %d tidak bisa dipindah."):format(V.done, V.skip, #queue)
  note("%s", V.status)
end
-- ===== akhir MESIN =====
table.insert(conns, Placed.ChildAdded:Connect(function(m) fresh[#fresh + 1] = m end))
pcall(function()
  local r = RS.BuildPlacementRemotes:FindFirstChild("RoadPlaced")
  table.insert(conns, r.OnClientEvent:Connect(function(_, _, _, _, ok, reason)
    if type(reason) == "string" and reason ~= "" then reply = reason end
  end))
end)
task.spawn(function()
  while current() do
    local err = load()
    if not err then break end
    V.status = err
    task.wait(2)
  end
  if not current() then return end
  V.total = #plan.seq + #plan.free
  -- tunggu kota termuat: jumlah gedung harus stabil
  local n, since = scan(), os.clock()
  while current() and (os.clock() - since < K.STABLE or not ready(n)) do
    V.status = ("Memuat kota: %d gedung..."):format(n)
    task.wait(1)
    local now = scan()
    if now ~= n then n, since = now, os.clock() end
  end
  note("siap: %d gedung, %d langkah gudang, %d langkah AA/drone", n, #plan.seq, #plan.free)
  local ok, err = pcall(run)
  if not ok then halt("error %s", tostring(err)) end
  while current() and V.halted and not V.finished do
    V.status = "BERHENTI: " .. V.halted .. ". Jalankan ulang script untuk melanjutkan."
    task.wait(0.5)
  end
end)

-- ===== panel (thread utama) =====
local gui = Instance.new("ScreenGui")
gui.Name, gui.ResetOnSpawn, gui.DisplayOrder = "BCPecah", false, 64
local f = Instance.new("Frame")
f.Size, f.Position, f.BackgroundColor3, f.BorderSizePixel = UDim2.fromOffset(360, 250), UDim2.new(1, -372, 0, 120), Color3.fromRGB(22, 24, 30), 0
f.Active, f.Draggable, f.Parent = true, true, gui
Instance.new("UICorner", f).CornerRadius = UDim.new(0, 8)
local function label(y, h, size, color, font)
  local l = Instance.new("TextLabel")
  l.BackgroundTransparency, l.Position, l.Size = 1, UDim2.fromOffset(10, y), UDim2.new(1, -20, 0, h)
  l.Font, l.TextSize, l.TextColor3, l.Text = font or Enum.Font.GothamMedium, size, color, ""
  l.TextXAlignment, l.TextYAlignment, l.TextWrapped, l.Parent = Enum.TextXAlignment.Left, Enum.TextYAlignment.Top, true, f
  return l
end
local function button(x, w, text, color, fn)
  local b = Instance.new("TextButton")
  b.Position, b.Size, b.Text = UDim2.fromOffset(x, 32), UDim2.fromOffset(w, 30), text
  b.Font, b.TextSize, b.TextColor3 = Enum.Font.GothamBold, 12, Color3.new(1, 1, 1)
  b.BackgroundColor3, b.BorderSizePixel, b.Parent = color, 0, f
  Instance.new("UICorner", b).CornerRadius = UDim.new(0, 6)
  local last = -1
  table.insert(conns, b.MouseButton1Click:Connect(function()
    if not current() or os.clock() - last < 0.4 then return end
    last = os.clock()
    fn()
  end))
end
local white = Color3.fromRGB(225, 228, 235)
label(8, 18, 14, white, Enum.Font.GothamBold).Text = "Pemecah gudang & AA (geser di sini)"
button(10, 108, "COBA 1", Color3.fromRGB(55, 100, 170), function() V.mode = "coba" end)
button(126, 108, "JALAN SEMUA", Color3.fromRGB(40, 150, 80), function() V.mode = "semua" end)
button(242, 108, "BERHENTI", Color3.fromRGB(170, 60, 60), function() V.mode = "diam" end)
local stats, status = label(70, 18, 12, Color3.fromRGB(232, 212, 77), Enum.Font.GothamBold), label(92, 48, 12, white)
local logs = label(144, 100, 10, Color3.fromRGB(150, 155, 165), Enum.Font.Code)
gui.Parent = GUI_PARENT
G.BC_PECAH = { stop = function()
  alive = false
  for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
  pcall(function() gui:Destroy() end)
end }
task.spawn(function()
  while current() and gui.Parent do
    pcall(function()
      stats.Text = ("%d/%d langkah | mode: %s"):format(V.done, V.total, V.mode)
      status.Text = V.status
      logs.Text = table.concat(V.log, string.char(10))
    end)
    task.wait(0.2)
  end
end)
