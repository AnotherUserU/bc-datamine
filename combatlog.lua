-- Build and Conquer: combat logger untuk mengukur hit chance air defense. READ ONLY (hanya mendengar event).
-- Mencatat setiap event dari server tentang interceptor & rudal (peluncuran interceptor, rudal dicegat,
-- efek rudal) lengkap dengan isinya + waktu, supaya rasio intercept per air defense bisa dihitung.
-- Biarkan jalan selama perang. Ditambahkan tiap 5 dtk ke bccombat/<waktu>_<server>.txt (workspace executor),
-- satu file per sesi, jadi log lama tidak tertimpa. Aman untuk auto-execute: hanya jalan di Build and Conquer
-- dan menunggu game selesai dimuat. Jalankan lagi = logger lama dimatikan dulu.
local GAME_ID, OUT_DIR, FLUSH_EVERY, MAX_DEPTH = 10757247806, "bccombat", 5, 4
if game.GameId ~= GAME_ID and game.PlaceId ~= 128932993700586 then return end
-- auto rejoin: daftarkan script ini + muat util.lua sekali (lihat util.lua)
do
  local G = (getgenv and getgenv()) or _G
  G.BC_RELOAD = G.BC_RELOAD or {}
  G.BC_RELOAD["combatlog.lua"] = true
  if not G.BC_UTIL and not G.BC_UTIL_LOADING then
    G.BC_UTIL_LOADING = true
    task.spawn(function()
      pcall(function() loadstring(game:HttpGet("https://raw.githubusercontent.com/AnotherUserU/bc-datamine/main/util.lua"))() end)
      G.BC_UTIL_LOADING = nil
    end)
  end
end
if not game:IsLoaded() then game.Loaded:Wait() end
local RS = game:GetService("ReplicatedStorage")
RS:WaitForChild("PatriotRemotes", 60)
RS:WaitForChild("MissileRemotes", 60)
workspace:WaitForChild("PlacedRoads", 60)
task.wait(5) -- beri waktu bangunan sekitar ter-stream
pcall(makefolder, OUT_DIR)
local OUT = ("%s/%s_%s.txt"):format(OUT_DIR, os.date("%Y%m%d_%H%M%S"), tostring(game.JobId):sub(1, 8))

if getgenv and getgenv().BC_COMBATLOG_STOP then pcall(getgenv().BC_COMBATLOG_STOP) end

local function fmt(v, depth)
  depth = depth or 0
  local t = typeof(v)
  if t == "table" then
    if depth >= MAX_DEPTH then return "{...}" end
    local parts = {}
    for k, x in pairs(v) do parts[#parts + 1] = tostring(k) .. "=" .. fmt(x, depth + 1) end
    table.sort(parts)
    return "{" .. table.concat(parts, ", ") .. "}"
  elseif t == "Instance" then
    local tmpl = v:GetAttribute("RoadTemplateName")
    local owner = v:GetAttribute("PlacementOwnerUserId")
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

local lines, conns, count = { "-- mulai serverTime=" .. tostring(workspace:GetServerTimeNow()) }, {}, 0
local function listen(remote)
  conns[#conns + 1] = remote.OnClientEvent:Connect(function(...)
    count = count + 1
    local args = table.pack(...)
    local parts = {}
    for i = 1, args.n do parts[#parts + 1] = fmt(args[i]) end
    lines[#lines + 1] = ("%.3f %s %s"):format(workspace:GetServerTimeNow(), remote.Name, table.concat(parts, " | "))
  end)
end

-- semua RemoteEvent di folder remote yang berhubungan dengan pertempuran
local WORDS = { "patriot", "missile", "radar", "intercept", "combat", "ciws", "defen", "launch", "naval", "ship", "torpedo" }
local found = {}
for _, f in ipairs(RS:GetChildren()) do
  local low = f.Name:lower()
  for _, w in ipairs(WORDS) do
    if low:find(w, 1, true) then
      for _, r in ipairs(f:GetDescendants()) do
        if r:IsA("RemoteEvent") then listen(r); found[#found + 1] = r:GetFullName() end
      end
      break
    end
  end
end
lines[#lines + 1] = "-- mendengar: " .. table.concat(found, ", ")

-- v2: atribut status air defense (amunisi, magazine, ReadyAt = reload pasti dari server)
local WATCH = { "PatriotAmmo", "PatriotMagazine", "PatriotReadyAt", "PatriotResupplying", "PatriotEnabled", "Operational" }
local watched = 0
local function watchBuilding(m)
  if not m:IsA("Model") or m:GetAttribute("PatriotMagazine") == nil then return end
  watched = watched + 1
  local p = m:GetPivot().Position
  local tag = ("%s owner=%s at=(%.0f,%.0f)"):format(tostring(m:GetAttribute("RoadTemplateName")), tostring(m:GetAttribute("PlacementOwnerUserId")), p.X, p.Z)
  local snap = {}
  for _, a in ipairs(WATCH) do snap[#snap + 1] = a .. "=" .. fmt(m:GetAttribute(a)) end
  lines[#lines + 1] = ("%.3f ADSNAP %s | %s"):format(workspace:GetServerTimeNow(), tag, table.concat(snap, ", "))
  for _, a in ipairs(WATCH) do
    conns[#conns + 1] = m:GetAttributeChangedSignal(a):Connect(function()
      lines[#lines + 1] = ("%.3f ADATTR %s | %s=%s"):format(workspace:GetServerTimeNow(), tag, a, fmt(m:GetAttribute(a)))
    end)
  end
end
-- StreamingEnabled: bangunan jauh dari kamera belum dimuat. RequestStreamAroundAsync (API resmi Roblox untuk
-- client) meminta server mengirim area di sekitar titik tertentu; dipanggil untuk 3x3 titik di setiap plot.
local STREAM_OFFSETS, RESTREAM_EVERY = { -200, 0, 200 }, 90
local function streamAllPlots()
  local plots = workspace:FindFirstChild("Plots")
  if not plots then return 0 end
  local lp = game:GetService("Players").LocalPlayer
  local n = 0
  for _, plot in ipairs(plots:GetChildren()) do
    local ok, center = pcall(function() return plot:IsA("BasePart") and plot.Position or plot:GetPivot().Position end)
    if ok and center then
      for _, dx in ipairs(STREAM_OFFSETS) do
        for _, dz in ipairs(STREAM_OFFSETS) do
          if pcall(lp.RequestStreamAroundAsync, lp, center + Vector3.new(dx, 0, dz), 10) then n = n + 1 end
        end
      end
    end
  end
  return n
end
if workspace.StreamingEnabled then
  local n = streamAllPlots()
  lines[#lines + 1] = ("-- stream request: %d titik"):format(n)
end

local placed = workspace:FindFirstChild("PlacedRoads")
if placed then
  for _, m in ipairs(placed:GetChildren()) do pcall(watchBuilding, m) end
  conns[#conns + 1] = placed.ChildAdded:Connect(function(m) task.wait(1) pcall(watchBuilding, m) end)
end
lines[#lines + 1] = ("-- air defense dilacak: %d"):format(watched)

local running = true
-- tambahkan baris baru saja lalu kosongkan buffer (memori tidak terus membesar di sesi panjang)
local started = false
local function flush()
  if #lines == 0 then return end
  local chunk = table.concat(lines, "\n") .. "\n"
  lines = {}
  if started and appendfile then pcall(appendfile, OUT, chunk) else pcall(writefile, OUT, chunk); started = true end
end
local function stop()
  running = false
  for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
  flush()
end
if getgenv then getgenv().BC_COMBATLOG_STOP = stop end

print(("bc_combatlog: mendengar %d remote, %d air defense -> %s"):format(#found, watched, OUT))
task.spawn(function()
  while running do
    task.wait(FLUSH_EVERY)
    if running then flush() end
  end
end)
-- area yang ter-stream bisa dilepas lagi oleh Roblox; minta ulang berkala (bangunan baru ditangkap ChildAdded)
if workspace.StreamingEnabled then
  task.spawn(function()
    while running do
      task.wait(RESTREAM_EVERY)
      if running then pcall(streamAllPlots) end
    end
  end)
end
