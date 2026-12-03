-- Build and Conquer: cek posisi plot musuh vs bangunan mereka yang termuat. INTERNAL, READ ONLY. Hasil: bc_musuhprobe.txt
if game.GameId ~= 10757247806 then return end
local P = game:GetService("Players")
local lp = P.LocalPlayer
local Placed = workspace:WaitForChild("PlacedRoads")
local out = {}
local function line(f, ...) out[#out + 1] = f:format(...) end
local function survey(tag)
  local by = {}
  for _, m in ipairs(Placed:GetChildren()) do
    local o = m:GetAttribute("PlacementOwnerUserId")
    local x, z = tonumber(m:GetAttribute("RoadGridX")), tonumber(m:GetAttribute("RoadGridZ"))
    if o and x and z then
      local r = by[o] or { n = 0, sx = 0, sz = 0, minx = 1e9, maxx = -1e9, minz = 1e9, maxz = -1e9 }
      by[o] = r
      r.n, r.sx, r.sz = r.n + 1, r.sx + x, r.sz + z
      r.minx, r.maxx, r.minz, r.maxz = math.min(r.minx, x), math.max(r.maxx, x), math.min(r.minz, z), math.max(r.maxz, z)
    end
  end
  line("== %s", tag)
  for _, p in ipairs(P:GetPlayers()) do
    local ox, oz = p:GetAttribute("SavedPlotOriginX"), p:GetAttribute("SavedPlotOriginZ")
    local r = by[p.UserId]
    line("%s%s | origin %s,%s | bangunan termuat %d%s", p.Name, p == lp and " (KAMU)" or "", tostring(ox and math.floor(ox)), tostring(oz and math.floor(oz)),
      r and r.n or 0, r and (" | tengah %d,%d | x %d..%d z %d..%d"):format(r.sx / r.n, r.sz / r.n, r.minx, r.maxx, r.minz, r.maxz) or "")
  end
end
survey("awal")
local cam = workspace.CurrentCamera
line("kamera %d,%d,%d", cam.CFrame.Position.X, cam.CFrame.Position.Y, cam.CFrame.Position.Z)
local s = table.concat(out, string.char(10))
pcall(writefile, "bc_musuhprobe.txt", s)
pcall(function() game:GetService("StarterGui"):SetCore("SendNotification", { Title = "Cek musuh", Text = "Selesai, bilang cek.", Duration = 8 }) end)
