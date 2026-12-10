-- Build and Conquer: PENGUKUR LEDAKAN GUDANG (chain reaction). INTERNAL. READ ONLY, tidak mengubah apa pun.
-- Tiap gudang militer / penyimpanan hancur (milik siapa pun yang termuat): catat gedung di sekitarnya yang rusak atau
-- hancur 0,5 detik sebelum s/d 4 detik sesudahnya, jarak tepi-ke-tepi, isi gudang, dan rudal yang jatuh di dekat situ.
-- Gedung yang rusak TANPA rudal jatuh di dekatnya = kandidat korban chain reaction. Hasil: bc_ledakan.txt
if game.GameId ~= 10757247806 and game.PlaceId ~= 128932993700586 then return end
local G = (getgenv and getgenv()) or _G
if G.BC_LEDAKAN then pcall(G.BC_LEDAKAN.stop) end
local RS = game:GetService("ReplicatedStorage")
local Placed = workspace:WaitForChild("PlacedRoads")
local RADIUS, BEFORE, AFTER, IMPACT_NEAR = 70, 0.5, 4, 12
local FILE = "bc_ledakan.txt"
local alive, conns, lines = true, {}, {}
local watched, stores, events, impacts = {}, {}, {}, {}

local function out(fmt, ...)
  lines[#lines + 1] = fmt:format(...)
  pcall(writefile, FILE, table.concat(lines, "\n") .. "\n")
end
local function notify(text)
  pcall(function() game:GetService("StarterGui"):SetCore("SendNotification", { Title = "Pengukur ledakan", Text = text, Duration = 8 }) end)
end
local function isStore(t)
  return type(t) == "string" and (t:find("Warehouse") or t == "Oil Storage" or t == "Fuel Storage" or t:find("MilitaryFactory")) ~= nil
end
local function box(m)
  local ok, cf, size = pcall(m.GetBoundingBox, m)
  if not ok then return nil end
  local x, z = cf.XVector, cf.ZVector
  return { x = cf.Position.X, z = cf.Position.Z,
    w = math.abs(x.X) * size.X + math.abs(z.X) * size.Z, d = math.abs(x.Z) * size.X + math.abs(z.Z) * size.Z }
end
local function gap(a, b)
  local dx = math.max(0, math.abs(a.x - b.x) - (a.w + b.w) / 2)
  local dz = math.max(0, math.abs(a.z - b.z) - (a.d + b.d) / 2)
  return math.sqrt(dx * dx + dz * dz)
end
local function stock(m)
  local list, total = {}, 0
  for k, v in pairs(m:GetAttributes()) do
    if type(v) == "number" and v > 0 and k:find("Stored$") then
      list[#list + 1] = k:gsub("Stored$", "") .. "=" .. math.floor(v)
      total = total + v
    end
  end
  table.sort(list)
  return total, table.concat(list, " ")
end
local function report(m, t, at, total, content)
  task.wait(AFTER + 0.2)
  if not alive then return end
  local b = box(m) or at
  if not b then return end
  local hitBy, near = {}, 0
  for _, p in ipairs(impacts) do
    if p.t >= at.t - 1.5 and p.t <= at.t + AFTER then
      hitBy[#hitBy + 1] = p
      if math.abs(p.x - b.x) < RADIUS and math.abs(p.z - b.z) < RADIUS then near = near + 1 end
    end
  end
  local byModel = {}
  for _, e in ipairs(events) do
    if e.m ~= m and e.t >= at.t - BEFORE and e.t <= at.t + AFTER then
      local w = watched[e.m]
      if w and w.box then
        local d = gap(b, w.box)
        if d <= RADIUS then
          local r = byModel[e.m] or { d = d, t = w.t, lost = 0, dead = false, first = e.t, box = w.box }
          r.lost, r.dead = r.lost + (e.lost or 0), r.dead or e.dead
          byModel[e.m] = r
        end
      end
    end
  end
  local list = {}
  for _, r in pairs(byModel) do
    local best = math.huge
    for _, p in ipairs(hitBy) do
      local dx = math.max(0, math.abs(p.x - r.box.x) - r.box.w / 2)
      local dz = math.max(0, math.abs(p.z - r.box.z) - r.box.d / 2)
      best = math.min(best, math.sqrt(dx * dx + dz * dz))
    end
    r.impact = best
    list[#list + 1] = r
  end
  table.sort(list, function(x, y) return x.d < y.d end)
  local far, clean = 0, 0
  for _, r in ipairs(list) do
    if r.impact > IMPACT_NEAR then clean = clean + 1 far = math.max(far, r.d) end
  end
  out("=== %s | %s hancur | isi %d (%s) | pemilik %s | rudal jatuh dekat situ %d | rusak TANPA rudal dekat: %d gedung, terjauh %.1f stud",
    os.date("%H:%M:%S"), t, total, content, tostring(m:GetAttribute("PlacementOwnerUserId")), near, clean, far)
  for i, r in ipairs(list) do
    if i > 40 then out("   ... %d lagi", #list - 40) break end
    out("   %.1f stud | %s | damage %d%s | %+.2f dtk | rudal terdekat %s", r.d, r.t, r.lost, r.dead and " HANCUR" or "", r.first - at.t,
      r.impact < 1e6 and ("%.0f stud"):format(r.impact) or "tidak ada")
  end
end
local function watch(m)
  if watched[m] or not m:IsA("Model") then return end
  local t = m:GetAttribute("RoadTemplateName")
  if type(t) ~= "string" or t:find("Road") then return end
  local w = { t = t, hp = tonumber(m:GetAttribute("BuildingHealth")), box = nil }
  watched[m] = w
  w.conn = m.AttributeChanged:Connect(function(k)
    if not alive then return end
    if k == "BuildingHealth" then
      local hp = tonumber(m:GetAttribute(k))
      if hp and w.hp and hp < w.hp then
        w.box = w.box or box(m)
        events[#events + 1] = { t = os.clock(), m = m, lost = w.hp - hp }
      end
      w.hp = hp
    elseif k == "Destroyed" and m:GetAttribute(k) == true then
      w.box = w.box or box(m)
      events[#events + 1] = { t = os.clock(), m = m, dead = true }
      if isStore(t) then
        local b = w.box or { x = 0, z = 0, w = 0, d = 0 }
        local at = { t = os.clock(), x = b.x, z = b.z, w = b.w, d = b.d }
        task.spawn(report, m, t, at, w.total or 0, w.content or "?")
      end
    elseif isStore(t) and k:find("Stored$") and m:GetAttribute("Destroyed") ~= true then
      w.total, w.content = stock(m)     -- isi terakhir sebelum hancur
    end
  end)
  if isStore(t) then
    w.total, w.content = stock(m)
    stores[#stores + 1] = m
  end
end
-- titik jatuh rudal: dari event efek yang sama dengan log perang hub
for _, r in ipairs(RS:GetDescendants()) do
  if r:IsA("RemoteEvent") and r.Name == "WorldEffect" then
    conns[#conns + 1] = r.OnClientEvent:Connect(function(_, list)
      for _, e in ipairs(type(list) == "table" and list or {}) do
        if type(e) == "table" and e[1] == "Impact" and typeof(e[2]) == "Vector3" then
          impacts[#impacts + 1] = { t = os.clock(), x = e[2].X, z = e[2].Z }
        end
      end
    end)
  end
end
conns[#conns + 1] = Placed.ChildAdded:Connect(function(m) task.delay(1, function() if alive and m.Parent == Placed then pcall(watch, m) end end) end)
conns[#conns + 1] = Placed.ChildRemoved:Connect(function(m)
  task.delay(AFTER + 2, function()
    local w = watched[m]
    if w and m.Parent ~= Placed then pcall(function() w.conn:Disconnect() end) watched[m] = nil end
  end)
end)
task.spawn(function()
  for i, m in ipairs(Placed:GetChildren()) do
    if not alive then return end
    pcall(watch, m)
    if i % 500 == 0 then task.wait() end
  end
  out("mulai %s | gudang/pabrik/penyimpanan dipantau: %d", os.date("%H:%M:%S"), #stores)
  notify("Memantau " .. #stores .. " gudang & pabrik")
  while alive do      -- buang data lama
    task.wait(10)
    local old = os.clock() - 20
    for _, l in ipairs({ events, impacts }) do
      local keep = {}
      for _, e in ipairs(l) do if e.t >= old then keep[#keep + 1] = e end end
      table.clear(l)
      for i, e in ipairs(keep) do l[i] = e end
    end
  end
end)
G.BC_LEDAKAN = { stop = function()
  alive = false
  for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
  for _, w in pairs(watched) do pcall(function() w.conn:Disconnect() end) end
end }
