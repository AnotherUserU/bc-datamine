-- Build and Conquer: DIAGNOSA PEMADAM & POLISI (READ ONLY). INTERNAL (Potassium). Ikut auto-reload sesudah rejoin.
-- Log bc_dispatch_log.txt (workspace):
--   KIRIM   : tiap mobil yang dikirim server (EmergencyRemotes.Dispatch): jenis, mobil, target, onRoads, rute
--             (titik, panjang vs garis lurus, berapa titik di atas jalan), kecepatan, waktu kerja
--   API     : bangunanmu mulai terbakar (atribut OnFire), stasiun pemadam terdekat (jarak, radius dengan level,
--             level funding), lalu PADAM / HANCUR dan berapa detik
--   KRIMINAL: kejadian polisi (CrimeIncident) dengan kantor polisi terdekat, lalu SELESAI
if game.GameId ~= 10757247806 and game.PlaceId ~= 128932993700586 then return end
local G = (getgenv and getgenv()) or _G
-- auto rejoin: daftar + util.lua (sama dengan script BC lain)
G.BC_RELOAD = G.BC_RELOAD or {}
G.BC_RELOAD["dispatchprobe.lua"] = true
if not G.BC_UTIL and not G.BC_UTIL_LOADING then
  G.BC_UTIL_LOADING = true
  task.spawn(function()
    pcall(function() loadstring(game:HttpGet("https://raw.githubusercontent.com/AnotherUserU/bc-datamine/main/util.lua"))() end)
    G.BC_UTIL_LOADING = nil
  end)
end
if G.BC_DISPATCHPROBE then pcall(G.BC_DISPATCHPROBE.stop) G.BC_DISPATCHPROBE = nil end
local alive, conns = true, {}
G.BC_DISPATCHPROBE = { stop = function()
  alive = false
  for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
end }

local RS = game:GetService("ReplicatedStorage")
local lp = game:GetService("Players").LocalPlayer or game:GetService("Players").PlayerAdded:Wait()   -- autoexec runs before the player exists
local OUT = "bc_dispatch_log.txt"
local function out(line)
  local text = os.date("%m-%d %H:%M:%S ") .. line .. "\n"
  if not pcall(appendfile, OUT, text) then pcall(writefile, OUT, text) end
end
local Placed = workspace:WaitForChild("PlacedRoads")

-- stations: template -> kind, base radius, radius per funding level (BuildCatalog)
local STATION = {
  ["Sheriff's Office"] = { "polisi", 180, 30 }, ["Sheriff's Office2"] = { "polisi", 180, 30 },
  ["Municipal Precinct"] = { "polisi", 432, 72 },
  VolunteerFireDepartment = { "pemadam", 216, 36 }, ["Professional Fire Station"] = { "pemadam", 432, 72 },
}
local K_NO_TRUCK = 30   -- seconds after a fire starts with no truck sent to it = "PEMADAM TIDAK DATANG"
local function flat(a, b) return math.sqrt((a.X - b.X) ^ 2 + (a.Z - b.Z) ^ 2) end
local function posOf(m)
  local ok, cf = pcall(m.GetPivot, m)
  return ok and cf.Position or nil
end
local function nearestStation(kind, p)
  local best, bestD = nil, math.huge
  for _, m in ipairs(Placed:GetChildren()) do
    local s = STATION[m:GetAttribute("RoadTemplateName") or ""]
    if s and s[1] == kind and m:GetAttribute("PlacementOwnerUserId") == lp.UserId then
      local q = posOf(m)
      if q then
        local d = flat(p, q)
        if d < bestD then best, bestD = m, d end
      end
    end
  end
  if not best then return "tidak ada stasiun" end
  local s = STATION[best:GetAttribute("RoadTemplateName")]
  local lvl = math.floor(tonumber(best:GetAttribute("FundingLevel")) or 0)
  local radius = s[2] + lvl * s[3]
  return ("%s level %d, jarak %.0f, radius %d (%s)"):format(best:GetAttribute("RoadTemplateName"), lvl, bestD, radius,
    bestD <= radius and "DALAM jangkauan" or "DI LUAR jangkauan")
end

-- road strips (any owner) to see whether a route runs on roads
local function onRoadCount(pts)
  local boxes = {}
  for _, m in ipairs(Placed:GetChildren()) do
    if m:IsA("Model") and m:GetAttribute("RoadSegment") ~= nil then
      local ok, cf, size = pcall(function() return m:GetBoundingBox() end)
      if ok then boxes[#boxes + 1] = { cf = cf, half = size / 2 + Vector3.new(1.5, 50, 1.5) } end
    end
  end
  local n = 0
  for _, p in ipairs(pts) do
    if typeof(p) == "Vector3" then
      for _, b in ipairs(boxes) do
        local l = b.cf:PointToObjectSpace(p)
        if math.abs(l.X) <= b.half.X and math.abs(l.Z) <= b.half.Z then n += 1 break end
      end
    end
  end
  return n
end

-- recent fire / police dispatches: { pos = targetPosition, at = clock, kind, returnAt }
local sentTo = {}
local function busyTrucks(kind)
  local now, n = workspace:GetServerTimeNow(), 0
  for _, d in ipairs(sentTo) do if d.kind == kind and (d.returnAt or 0) > now then n += 1 end end
  return n
end
local function dispatchedTo(kind, p, since)
  for _, d in ipairs(sentTo) do
    if d.kind == kind and d.at >= since - 1 and d.pos and flat(d.pos, p) <= 15 then return true end
  end
  return false
end

-- 1. every vehicle the server sends
local Dispatch = RS:WaitForChild("EmergencyRemotes"):WaitForChild("Dispatch")
table.insert(conns, Dispatch.OnClientEvent:Connect(function(...)
  for _, payload in ipairs({ ... }) do
    if type(payload) == "table" and payload.kind then
      local pts = type(payload.points) == "table" and payload.points or {}
      local len = 0
      for k = 2, #pts do
        if typeof(pts[k]) == "Vector3" and typeof(pts[k - 1]) == "Vector3" then len += (pts[k] - pts[k - 1]).Magnitude end
      end
      local straight = (#pts >= 2 and typeof(pts[1]) == "Vector3" and typeof(pts[#pts]) == "Vector3") and flat(pts[1], pts[#pts]) or -1
      local travel = (tonumber(payload.returnAt) or 0) - (tonumber(payload.startTime) or 0)
      sentTo[#sentTo + 1] = { kind = tostring(payload.kind), at = os.clock(), returnAt = tonumber(payload.returnAt),
        pos = typeof(payload.targetPosition) == "Vector3" and payload.targetPosition or (typeof(pts[#pts]) == "Vector3" and pts[#pts] or nil) }
      if #sentTo > 200 then table.remove(sentTo, 1) end
      out(("KIRIM %s: mobil %s, target %s, onRoads=%s, rute %d titik panjang %.0f (lurus %.0f), di jalan %d/%d, kecepatan %s, kerja %ss, pulang setelah %.0fs, milik %s"):format(
        tostring(payload.kind), tostring(payload.vehicle), tostring(payload.target), tostring(payload.onRoads), #pts, len, straight,
        onRoadCount(pts), #pts, tostring(payload.speed), tostring(payload.workSeconds), travel,
        tostring(payload.ownerUserId) == tostring(lp.UserId) and "kamu" or tostring(payload.ownerUserId)))
    end
  end
end))

-- 2. fires and crime on your own buildings
local state = setmetatable({}, { __mode = "k" })   -- model -> { fire = startClock, crime = startClock }
local function check(m)
  if not alive or m:GetAttribute("PlacementOwnerUserId") ~= lp.UserId then return end
  local s = state[m] or {}
  state[m] = s
  local t = m:GetAttribute("RoadTemplateName") or m.Name
  local p = posOf(m)
  local fire = m:GetAttribute("OnFire") == true and m:GetAttribute("Destroyed") ~= true
  if fire and not s.fire then
    s.fire = os.clock()
    local near = p and nearestStation("pemadam", p) or "?"
    out(("API mulai: %s di (%.0f, %.0f) | pemadam terdekat: %s"):format(t, p and p.X or 0, p and p.Z or 0, near))
    if near:find("DI LUAR", 1, true) or near == "tidak ada stasiun" then
      out(("PEMADAM TIDAK TERJANGKAU: %s di (%.0f, %.0f): %s"):format(t, p and p.X or 0, p and p.Z or 0, near))
    end
    local started = s.fire
    task.delay(K_NO_TRUCK, function()
      if not alive or s.fire ~= started or not p then return end
      if not dispatchedTo("fire", p, started) and m:GetAttribute("Firefighting") == nil then
        out(("PEMADAM TIDAK DATANG: %s di (%.0f, %.0f), %d dtk sejak api, truk pemadam sedang bertugas %d | %s"):format(
          t, p.X, p.Z, K_NO_TRUCK, busyTrucks("fire"), nearestStation("pemadam", p)))
      end
    end)
  elseif not fire and s.fire then
    local gone = m:GetAttribute("Destroyed") == true
    out(("API %s: %s setelah %.0f dtk%s"):format(gone and "HANCUR" or "PADAM", t, os.clock() - s.fire,
      gone and not s.fighting and " (HANCUR tanpa dipadamkan: pemadam tidak sampai)" or ""))
    s.fire = nil
  end
  if m:GetAttribute("Firefighting") ~= nil and s.fire and not s.fighting then
    s.fighting = true
    out(("API dipadamkan mulai: %s, %.0f dtk sejak api (Firefighting=%s)"):format(t, os.clock() - s.fire, tostring(m:GetAttribute("Firefighting"))))
  elseif not s.fire then
    s.fighting = nil
  end
  local crime = m:GetAttribute("CrimeIncident")
  if type(crime) == "string" and not s.crime then
    s.crime = os.clock()
    out(("KRIMINAL mulai: %s di %s | polisi terdekat: %s"):format(crime, t, p and nearestStation("polisi", p) or "?"))
  elseif type(crime) ~= "string" and s.crime then
    out(("KRIMINAL selesai: %s setelah %.0f dtk"):format(t, os.clock() - s.crime))
    s.crime = nil
  end
end
local WATCH = { OnFire = true, CrimeIncident = true, Destroyed = true, Firefighting = true }
local function watch(m)
  if not m:IsA("Model") then return end
  table.insert(conns, m.AttributeChanged:Connect(function(name) if WATCH[name] then pcall(check, m) end end))
  pcall(check, m)
end
for _, m in ipairs(Placed:GetChildren()) do watch(m) end
table.insert(conns, Placed.ChildAdded:Connect(watch))
out("diagnosa pemadam & polisi aktif")
