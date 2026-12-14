-- Build and Conquer: DISPATCH PROBE (READ ONLY). Logs every fire/police vehicle the server sends
-- (EmergencyRemotes.Dispatch): vehicle, kind, number of route points, route length vs straight distance, and
-- whether every route point lies on a road. Answers: do fire trucks drive along roads, or straight?
-- Log: bc_dispatch_log.txt (Potassium workspace). Run once; it keeps listening until you rejoin.
if game.GameId ~= 10757247806 and game.PlaceId ~= 128932993700586 then return end
local G = (getgenv and getgenv()) or _G
if G.BC_DISPATCHPROBE then pcall(function() G.BC_DISPATCHPROBE:Disconnect() end) end
local RS = game:GetService("ReplicatedStorage")
local OUT = "bc_dispatch_log.txt"
local function out(line)
  local text = os.date("%H:%M:%S ") .. line .. "\n"
  if not pcall(appendfile, OUT, text) then pcall(writefile, OUT, text) end
end

-- road strips of every placed road segment (any owner), from the model bounds
local function roadBoxes()
  local list = {}
  for _, m in ipairs(workspace:WaitForChild("PlacedRoads"):GetChildren()) do
    if m:IsA("Model") and m:GetAttribute("RoadSegment") ~= nil then
      local ok, cf, size = pcall(function() return m:GetBoundingBox() end)
      if ok then list[#list + 1] = { cf = cf, half = size / 2 + Vector3.new(1.5, 50, 1.5) } end
    end
  end
  return list
end
local function onRoad(boxes, p)
  for _, b in ipairs(boxes) do
    local l = b.cf:PointToObjectSpace(p)
    if math.abs(l.X) <= b.half.X and math.abs(l.Z) <= b.half.Z then return true end
  end
  return false
end

local Dispatch = RS:WaitForChild("EmergencyRemotes"):WaitForChild("Dispatch")
out("probe aktif, menunggu kiriman mobil pemadam/polisi")
G.BC_DISPATCHPROBE = Dispatch.OnClientEvent:Connect(function(...)
  local args = { ... }
  for ai, payload in ipairs(args) do
    if type(payload) == "table" then
      local keys = {}
      for k, v in pairs(payload) do
        if type(v) ~= "table" then keys[#keys + 1] = tostring(k) .. "=" .. tostring(v) else keys[#keys + 1] = tostring(k) .. "=[tabel]" end
      end
      out(("arg%d: %s"):format(ai, table.concat(keys, " ")))
      local pts = payload.points
      if type(pts) == "table" and #pts >= 2 then
        local boxes, len, on = roadBoxes(), 0, 0
        for i, p in ipairs(pts) do
          if typeof(p) == "Vector3" then
            if i > 1 and typeof(pts[i - 1]) == "Vector3" then len += (p - pts[i - 1]).Magnitude end
            if onRoad(boxes, p) then on += 1 end
          end
        end
        local a, z = pts[1], pts[#pts]
        local straight = (typeof(a) == "Vector3" and typeof(z) == "Vector3") and (Vector3.new(z.X, 0, z.Z) - Vector3.new(a.X, 0, a.Z)).Magnitude or -1
        out(("  rute: %d titik, panjang %.0f, garis lurus %.0f, titik di jalan %d/%d"):format(#pts, len, straight, on, #pts))
      end
    end
  end
end)
