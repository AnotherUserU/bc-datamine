-- Build and Conquer: cek kenapa daftar musuh kosong. INTERNAL, READ ONLY (kamera tidak disentuh). Hasil: bc_plotprobe.txt
if game.GameId ~= 10757247806 then return end
local P, out = game:GetService("Players"), {}
local lp = P.LocalPlayer
local function line(f, ...) out[#out + 1] = f:format(...) end
local function dump(tag)
  local plots = workspace:FindFirstChild("Plots")
  local kids = plots and plots:GetChildren() or {}
  local owned, parts = 0, 0
  line("== %s | folder Plots: %s | anak: %d", tag, tostring(plots ~= nil), #kids)
  for _, p in ipairs(kids) do
    if p:IsA("BasePart") then parts = parts + 1 end
    local o = p:GetAttribute("OwnerUserId")
    if type(o) == "number" and o > 0 then owned = owned + 1 end
    local ok, cf = pcall(p.GetPivot, p)
    local pl = type(o) == "number" and P:GetPlayerByUserId(o)
    line("  %s [%s] pemilik=%s%s pos=%s", p.Name, p.ClassName, tostring(o), pl and (" " .. pl.Name) or "",
      ok and ("%.0f,%.0f"):format(cf.Position.X, cf.Position.Z) or "?")
  end
  line("  BasePart %d, dimiliki %d", parts, owned)
end
line("pemain di server: %d", #P:GetPlayers())
for _, p in ipairs(P:GetPlayers()) do
  local a = {}
  for k, v in pairs(p:GetAttributes()) do
    if tostring(k):find("Plot") or tostring(k):find("Pvp") or tostring(k):find("Country") or tostring(k):find("City") then a[#a + 1] = k .. "=" .. tostring(v) end
  end
  table.sort(a)
  line("  %s (%d)%s: %s", p.Name, p.UserId, p == lp and " KAMU" or "", table.concat(a, " "))
end
dump("awal")
-- minta server mengalirkan seluruh peta sebentar (tanpa kamera), lalu lihat apakah plot lain muncul
local plots = workspace:FindFirstChild("Plots")
local seen = {}
for _, p in ipairs(plots and plots:GetChildren() or {}) do
  local ok, cf = pcall(p.GetPivot, p)
  if ok then seen[#seen + 1] = cf.Position end
end
for x = -6000, 6000, 1500 do
  for z = -6000, 6000, 1500 do
    task.spawn(pcall, lp.RequestStreamAroundAsync, lp, Vector3.new(x, 0, z), 3)
  end
end
task.wait(8)
dump("sesudah RequestStreamAround")
local s = table.concat(out, string.char(10))
pcall(writefile, "bc_plotprobe.txt", s)
print(s)
pcall(function() game:GetService("StarterGui"):SetCore("SendNotification", { Title = "Plot probe", Text = "Selesai, bilang cek.", Duration = 8 }) end)
