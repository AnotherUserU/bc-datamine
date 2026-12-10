-- Build and Conquer: ukur berapa stud port / drydock / desalination yang BENAR-BENAR ada di darat. READ ONLY.
-- Membaca bangunan yang sudah berdiri milik SEMUA pemain. Tidak memasang / menghapus apa pun.
-- Output: bc_port_probe.txt (folder workspace executor)
if game.GameId ~= 10757247806 and game.PlaceId ~= 128932993700586 then return end
local Players, RS = game:GetService("Players"), game:GetService("ReplicatedStorage")
local lp = Players.LocalPlayer
local Placed, Plots = workspace:WaitForChild("PlacedRoads"), workspace:WaitForChild("Plots")
local Catalog = require(RS:WaitForChild("BuildCatalog"))
local WANT = { SmallPort = true, MediumPort = true, ["Shipyard Drydock"] = true, WaterDesalinationPlant = true }
local lines = {}
local function out(f, ...)
  lines[#lines + 1] = f:format(...)
  pcall(writefile, "bc_port_probe.txt", table.concat(lines, "\n") .. "\n")
end
local function notify(t)
  pcall(function() game:GetService("StarterGui"):SetCore("SendNotification", { Title = "Ukur port", Text = t, Duration = 8 }) end)
end
out("=== %s ===", os.date("%Y-%m-%d %H:%M:%S"))
notify("Memuat pantai semua plot...")

-- muat tepi semua plot dulu
local plots = {}
for _, p in ipairs(Plots:GetChildren()) do
  if p:IsA("BasePart") then
    plots[#plots + 1] = p
    for _, o in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
      for _, k in ipairs({ -0.6, 0, 0.6 }) do
        local h = p.Size * 0.5
        local at = p.CFrame:PointToWorldSpace(Vector3.new(o[1] * h.X + o[2] * k * h.X, 0, o[2] * h.Z + o[1] * k * h.Z))
        task.spawn(pcall, lp.RequestStreamAroundAsync, lp, at, 5)
      end
    end
  end
end
task.wait(8)

-- rentang model di koordinat plot, dari sudut semua part yang terlihat
local function span(model, plot)
  local x0, x1, z0, z1 = math.huge, -math.huge, math.huge, -math.huge
  for _, part in ipairs(model:GetDescendants()) do
    if part:IsA("BasePart") and part.Transparency < 0.95 then
      local h = part.Size * 0.5
      for _, a in ipairs({ -1, 1 }) do for _, b in ipairs({ -1, 1 }) do for _, c in ipairs({ -1, 1 }) do
        local l = plot.CFrame:PointToObjectSpace(part.CFrame:PointToWorldSpace(Vector3.new(a * h.X, b * h.Y, c * h.Z)))
        x0, x1, z0, z1 = math.min(x0, l.X), math.max(x1, l.X), math.min(z0, l.Z), math.max(z1, l.Z)
      end end end
    end
  end
  return x0, x1, z0, z1
end
local function ownerPlot(uid)
  for _, p in ipairs(plots) do if p:GetAttribute("OwnerUserId") == uid then return p end end
end

local seen = {}
local kids = Placed:GetChildren()
for _, m in ipairs(kids) do
  local t = m:GetAttribute("RoadTemplateName")
  local uid = m:GetAttribute("PlacementOwnerUserId")
  local plot = WANT[t] and ownerPlot(uid)
  if plot then
    seen[t] = (seen[t] or 0) + 1
    local x0, x1, z0, z1 = span(m, plot)
    local h = plot.Size * 0.5
    local over = { { "kiri", -h.X - x0 }, { "kanan", x1 - h.X }, { "atas", -h.Z - z0 }, { "bawah", z1 - h.Z } }
    table.sort(over, function(a, b) return a[2] > b[2] end)
    local side = over[1][1]
    local depth = (side == "kiri" or side == "kanan") and (x1 - x0) or (z1 - z0)
    local g = plot.CFrame:PointToObjectSpace(Vector3.new(tonumber(m:GetAttribute("RoadGridX")) or 0, 0, tonumber(m:GetAttribute("RoadGridZ")) or 0))
    local edge = side == "kiri" and g.X + h.X or side == "kanan" and h.X - g.X or side == "atas" and g.Z + h.Z or h.Z - g.Z
    -- gedung lain milik pemain yang sama di belakang port, di lebar yang sama: seberapa dekat ke tepi laut?
    local near, n48 = math.huge, 0
    for _, o in ipairs(kids) do
      local ot = tostring(o:GetAttribute("RoadTemplateName"))
      if o ~= m and o:GetAttribute("PlacementOwnerUserId") == uid and not WANT[ot] then
        local q = plot.CFrame:PointToObjectSpace(Vector3.new(tonumber(o:GetAttribute("RoadGridX")) or 0, 0, tonumber(o:GetAttribute("RoadGridZ")) or 0))
        local along = (side == "kiri" or side == "kanan") and (q.Z > z0 and q.Z < z1) or ((side == "atas" or side == "bawah") and q.X > x0 and q.X < x1)
        if along then
          local e = side == "kiri" and q.X + h.X or side == "kanan" and h.X - q.X or side == "atas" and q.Z + h.Z or h.Z - q.Z
          near = math.min(near, e)
          if e < 48 then n48 = n48 + 1 end
        end
      end
    end
    out("%s | laut %s | badan model di darat %.1f stud, di laut %.1f | grid %.1f stud dari tepi | rotasi %s | gedung/jalan lain di belakangnya: terdekat %s stud dari tepi, %d dalam 48 stud",
      t, side, depth - over[1][2], over[1][2], edge, tostring(m:GetAttribute("RoadRotationDegrees")),
      near < math.huge and ("%.1f"):format(near) or "-", n48)
  end
end
-- KALIBRASI: hasil hitungan game (CoastSnap) vs posisi & rotasi asli bangunan yang sudah berdiri
local PlotUtil = require(RS:WaitForChild("PlotUtil"))
local folder = RS:FindFirstChild("PlacedDetail")
for _, m in ipairs(kids) do
  local t = m:GetAttribute("RoadTemplateName")
  local plot = WANT[t] and ownerPlot(m:GetAttribute("PlacementOwnerUserId"))
  local tpl = folder and folder:FindFirstChild(t or "")
  if plot then
    local g = Vector3.new(tonumber(m:GetAttribute("RoadGridX")) or 0, 0, tonumber(m:GetAttribute("RoadGridZ")) or 0)
    local rot = tonumber(m:GetAttribute("RoadRotationDegrees")) or 0
    local l = plot.CFrame:PointToObjectSpace(g)
    local c = Catalog.GetItemByTemplateName(t)
    local x0, x1, z0, z1 = span(m, plot)
    local base = tpl and tpl:GetPivot().Rotation or CFrame.new()
    local off = c.plotAnchorOffset and plot.CFrame:VectorToObjectSpace((CFrame.Angles(0, math.rad(rot), 0) * base):VectorToWorldSpace(-c.plotAnchorOffset)) or Vector3.zero
    local ok, pos, r2 = pcall(PlotUtil.CoastSnap, plot, g, c.plotAnchorFootprint, tpl)
    local pl = ok and pos and plot.CFrame:PointToObjectSpace(pos)
    out("KAL %s | plot look %.0f,%.0f | lokal grid %.1f,%.1f rot %d | CoastSnap %s rot %s | badan x %.1f..%.1f z %.1f..%.1f | arah offset hitungan %.0f,%.0f vs asli %.1f,%.1f | template %s",
      t, plot.CFrame.LookVector.X, plot.CFrame.LookVector.Z, l.X, l.Z, rot, pl and ("%.1f,%.1f"):format(pl.X, pl.Z) or "-", tostring(r2),
      x0, x1, z0, z1, off.X, off.Z, (x0 + x1) / 2 - l.X, (z0 + z1) / 2 - l.Z, tpl and "ada" or "TIDAK ADA")
  end
end
for t in pairs(WANT) do
  local c = Catalog.GetItemByTemplateName(t)
  out("[%s] terbaca %d | katalog SEKARANG: anchor %s, offset %s, seaFacing %s", t, seen[t] or 0,
    tostring(c and c.plotAnchorFootprint), tostring(c and c.plotAnchorOffset), tostring(c and c.seaFacing))
end
out("selesai")
notify("Selesai. Bilang 'cek' ke Claude.")
