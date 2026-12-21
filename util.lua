-- Build and Conquer: AUTO REJOIN. INTERNAL (Potassium). Dimuat otomatis oleh semua script BC; tidak perlu dijalankan sendiri.
-- Tiap script mendaftar di G.BC_RELOAD. Kalau terputus (mis. 277 / kick idle): coba masuk lagi terus-menerus, bergantian
-- server yang sama / server lain. Setelah masuk, script yang tadi terdaftar dijalankan lagi lewat queueonteleport.
-- Tidak rejoin kalau akun dibuka di perangkat lain (supaya tidak rebutan) atau pesan errornya bukan putus koneksi.
if game.GameId ~= 10757247806 and game.PlaceId ~= 128932993700586 then return end
local G = (getgenv and getgenv()) or _G
if G.BC_UTIL then pcall(G.BC_UTIL.stop) G.BC_UTIL = nil end
local RUN_ID = ("%04x"):format(math.random(0, 0xffff))
G.BCUtilRun = RUN_ID
G.BC_RELOAD = G.BC_RELOAD or {}

local Players = game:GetService("Players")
local GuiService = game:GetService("GuiService")
local TeleportService = game:GetService("TeleportService")
local lp = Players.LocalPlayer or Players.PlayerAdded:Wait()

local K = {
  BASE = "https://raw.githubusercontent.com/AnotherUserU/bc-datamine/main/",
  REJOIN_DELAY = 60,       -- detik setelah terputus sebelum mencoba masuk lagi (waktu untuk klik Reconnect sendiri)
  REJOIN_RETRY = 20,       -- detik antar-percobaan kalau belum berhasil
  CLAIM_LIMIT = 900,       -- detik menunggu kota dimuat dan plot bisa diklaim
  DUPLICATE = 273,         -- akun yang sama masuk dari perangkat lain
  DISCONNECT_MIN = 256, DISCONNECT_MAX = 511,   -- kode putus koneksi (gagal teleport = 768 ke atas)
}
local alive, conns = true, {}
local disconnectedAt, lastTry, tries, queued = nil, -math.huge, 0, false
local function current() return alive and G.BCUtilRun == RUN_ID end

-- kode yang jalan di server baru. Boleh terantre berkali-kali: hanya yang pertama yang bekerja.
local RESUME_HEAD = [[
local G = (getgenv and getgenv()) or _G
if G.BC_RESUMED then return end
G.BC_RESUMED = true
if not game:IsLoaded() then game.Loaded:Wait() end
G.BC_RESUME = {}
local function run(name)
  for _ = 1, 6 do
    local ok, src = pcall(game.HttpGet, game, "%s" .. name)
    local f = ok and loadstring(src)
    if f then
      local okRun, err = pcall(f)
      if not okRun then warn("BC rejoin", name, err) end
      return
    end
    task.wait(5)
  end
  warn("BC rejoin: gagal memuat", name)
end
run("util.lua")
]]
local function resumeCode()
  local names = {}
  for name in pairs(G.BC_RELOAD) do names[#names + 1] = name end
  table.sort(names)
  local code = { G.BC_LASTPLOT and ("((getgenv and getgenv()) or _G).BC_LASTPLOT = %q"):format(G.BC_LASTPLOT) or "", (RESUME_HEAD:gsub("%%s", K.BASE)) }
  for _, n in ipairs(names) do
    code[#code + 1] = ("G.BC_RESUME[%q] = true task.spawn(run, %q)"):format(n, n)
  end
  return table.concat(code, "\n")
end
local function queueScripts()
  local q = queueonteleport or queue_on_teleport
  if not q then return false end
  return (pcall(q, resumeCode()))
end
local function tryRejoin()
  tries = tries + 1
  queueScripts()
  if tries % 2 == 1 and game.JobId ~= "" then
    pcall(TeleportService.TeleportToPlaceInstance, TeleportService, game.PlaceId, game.JobId, lp)
  else
    pcall(TeleportService.Teleport, TeleportService, game.PlaceId, lp)
  end
end
local function errorCode()
  local ok, c = pcall(GuiService.GetErrorCode, GuiService)
  return ok and typeof(c) == "EnumItem" and c.Value or 0
end
local sawDuplicate = false
table.insert(conns, GuiService.ErrorMessageChanged:Connect(function(msg)
  local code = errorCode()
  if code == K.DUPLICATE then sawDuplicate = true end
  if msg and msg ~= "" and not disconnectedAt and code >= K.DISCONNECT_MIN and code <= K.DISCONNECT_MAX then
    disconnectedAt = os.clock()
  end
end))
-- cadangan: koneksi ke server hilang
pcall(function()
  local nc = game:GetService("NetworkClient")
  table.insert(conns, nc.ChildRemoved:Connect(function()
    if not disconnectedAt then disconnectedAt = os.clock() end
  end))
end)
-- pindah server biasa (dari menu game) juga membawa script
table.insert(conns, lp.OnTeleport:Connect(function(s)
  if s == Enum.TeleportState.Started and current() then queueScripts() end
end))

G.BC_UTIL = { resumeCode = resumeCode, stop = function()
  alive = false
  for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
end }

-- ===== AUTO CLAIM PLOT (hanya setelah auto rejoin) =====
-- Sama dengan tombol claim game: BrowsePlot memilih plot kosong, ClaimPlot mengambilnya. Diutamakan plot yang sama dengan
-- sebelum terputus (arah laut sama). Negara belum punya nama / bendera = tidak menyentuh apa pun, itu pilihan pemain.
local function plotKey(cf) return cf and ("%.0f,%.0f"):format(cf.Position.X, cf.Position.Z) or nil end
local function ownedPlot()
  local folder = workspace:FindFirstChild("Plots")
  for _, p in ipairs(folder and folder:GetChildren() or {}) do
    if p:IsA("BasePart") and p:GetAttribute("OwnerUserId") == lp.UserId then return p end
  end
end
local lastPlot = G.BC_LASTPLOT
local function autoClaim()
  local remotes = game:GetService("ReplicatedStorage"):WaitForChild("PlotClaimRemotes", 60)
  local browse = remotes and remotes:WaitForChild("BrowsePlot", 30)
  local claim = remotes and remotes:WaitForChild("ClaimPlot", 30)
  if not (browse and claim) then return warn("BC auto claim: remote tidak ditemukan") end
  local t0 = os.clock()
  while current() and os.clock() - t0 < K.CLAIM_LIMIT do
    if ownedPlot() then return end
    local name, flag = lp:GetAttribute("CountryName"), lp:GetAttribute("CountryFlagCode")
    if lp:GetAttribute("CityLoadComplete") == true and type(name) == "string" and name ~= "" and type(flag) == "string" and flag ~= "" then
      local first
      local ok, st = pcall(browse.InvokeServer, browse, 0)
      local function free() return ok and type(st) == "table" and st.active ~= false and (st.index or 0) > 0 and st.plotCFrame end
      first = free() and plotKey(st.plotCFrame) or nil
      for _ = 1, lastPlot and free() and (st.availableCount or 0) or 0 do
        if plotKey(st.plotCFrame) == lastPlot then break end
        task.wait(0.4)
        ok, st = pcall(browse.InvokeServer, browse, 1)
        if not free() or plotKey(st.plotCFrame) == first then break end
      end
      if free() and current() and not ownedPlot() then
        pcall(claim.FireServer, claim, st.plot)
        local t1 = os.clock()
        while current() and os.clock() - t1 < 10 and not ownedPlot() do task.wait(0.5) end
        if ownedPlot() then
          pcall(function() game:GetService("StarterGui"):SetCore("SendNotification", { Title = "Auto claim", Text = "Plot berhasil diklaim.", Duration = 6 }) end)
          return
        end
      end
    end
    task.wait(5)
  end
  if current() then warn("BC auto claim: belum berhasil, klaim manual") end
end
if G.BC_RESUMED then task.spawn(autoClaim) end

-- ===== loop utama =====
task.spawn(function()
  local checked = -math.huge
  while current() do
    if not disconnectedAt and os.clock() - checked > 10 then   -- ingat plot yang sedang dipakai
      checked = os.clock()
      local p = ownedPlot()
      G.BC_LASTPLOT = p and plotKey(p.CFrame) or G.BC_LASTPLOT
    end
    if disconnectedAt and not queued and not sawDuplicate then   -- pemain klik Reconnect sendiri: script tetap ikut
      queued = true
      queueScripts()
    end
    if disconnectedAt and os.clock() - disconnectedAt >= K.REJOIN_DELAY and os.clock() - lastTry >= K.REJOIN_RETRY
      and not sawDuplicate and errorCode() ~= K.DUPLICATE then
      lastTry = os.clock()
      tryRejoin()
    end
    task.wait(0.2)
  end
end)
