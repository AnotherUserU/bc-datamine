-- Build and Conquer: cari plot tiap pemain. INTERNAL, READ ONLY (kamera tidak disentuh). Hasil: bc_musuhprobe.txt
-- Posisi semua plot dari workspace.LandmarkProxies (PlotProxy*), pemilik dari part plot asli (workspace.Plots) yang
-- dialirkan dengan RequestStreamAroundAsync.
if game.GameId ~= 10757247806 then return end
local P = game:GetService("Players")
local lp = P.LocalPlayer
local out = {}
local function line(f, ...) out[#out + 1] = f:format(...) end
local prox = workspace:FindFirstChild("LandmarkProxies")
local spots = {}
for _, c in ipairs(prox and prox:GetChildren() or {}) do
  if c:IsA("BasePart") then
    line("proxy %s | pos %d,%d | size %dx%d", c.Name, c.Position.X, c.Position.Z, c.Size.X, c.Size.Z)
    if c.Name:sub(1, 9) == "PlotProxy" then spots[#spots + 1] = c.Position end
  end
end
line("PlotProxy: %d", #spots)
for _, s in ipairs(spots) do task.spawn(pcall, lp.RequestStreamAroundAsync, lp, s, 10) end
task.wait(10)
local plots = workspace:FindFirstChild("Plots")
line("== Plots termuat: %d", plots and #plots:GetChildren() or 0)
for _, p in ipairs(plots and plots:GetChildren() or {}) do
  if p:IsA("BasePart") then
    local o = p:GetAttribute("OwnerUserId")
    local pl = type(o) == "number" and P:GetPlayerByUserId(o)
    line("%s | pos %d,%d | pemilik %s %s", p.Name, p.Position.X, p.Position.Z, tostring(o), pl and pl.Name or "")
  end
end
local s = table.concat(out, string.char(10))
pcall(writefile, "bc_musuhprobe.txt", s)
pcall(function() game:GetService("StarterGui"):SetCore("SendNotification", { Title = "Cek plot", Text = "Selesai, bilang cek.", Duration = 8 }) end)
