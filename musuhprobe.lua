-- Build and Conquer: cocokkan nomor plot Travel dengan PlotProxy dan pemilik asli. INTERNAL, READ ONLY. Hasil: bc_musuhprobe.txt
if game.GameId ~= 10757247806 then return end
local P = game:GetService("Players")
local lp = P.LocalPlayer
local out = {}
local function line(f, ...) out[#out + 1] = f:format(...) end
local snap = game:GetService("ReplicatedStorage"):WaitForChild("TravelRemotes"):WaitForChild("Snapshot")
local ok, res = pcall(snap.InvokeServer, snap, 0, 0)
line("== Travel")
for _, r in ipairs(ok and type(res) == "table" and res.rows or {}) do
  if r.kind == "plot" then line("id %s | %s | pemilik %s | mine %s | occupied %s", tostring(r.id), tostring(r.name), tostring(r.ownerName), tostring(r.mine), tostring(r.occupied)) end
end
line("== Pemain")
for _, p in ipairs(P:GetPlayers()) do line("%s | display %s | id %d", p.Name, p.DisplayName, p.UserId) end
local prox = workspace:FindFirstChild("LandmarkProxies")
line("== PlotProxy")
local spots = {}
for _, c in ipairs(prox and prox:GetChildren() or {}) do
  if c:IsA("BasePart") and c.Name:sub(1, 9) == "PlotProxy" then
    spots[#spots + 1] = c.Position
    local a = {}
    for k, v in pairs(c:GetAttributes()) do a[#a + 1] = k .. "=" .. tostring(v) end
    line("%s | pos %d,%d | %s", c.Name, c.Position.X, c.Position.Z, table.concat(a, " "))
  end
end
for _, s in ipairs(spots) do task.spawn(pcall, lp.RequestStreamAroundAsync, lp, s, 10) end
task.wait(10)
line("== Plots termuat")
local plots = workspace:FindFirstChild("Plots")
for _, p in ipairs(plots and plots:GetChildren() or {}) do
  if p:IsA("BasePart") then
    local o = p:GetAttribute("OwnerUserId")
    local pl = type(o) == "number" and P:GetPlayerByUserId(o)
    line("pos %d,%d | pemilik %s %s", p.Position.X, p.Position.Z, tostring(o), pl and (pl.Name .. " / " .. pl.DisplayName) or "")
  end
end
pcall(writefile, "bc_musuhprobe.txt", table.concat(out, string.char(10)))
pcall(function() game:GetService("StarterGui"):SetCore("SendNotification", { Title = "Cek plot", Text = "Selesai, bilang cek.", Duration = 8 }) end)
