-- Build and Conquer: AUTO REJOIN. INTERNAL (Potassium). Jalankan sekali (bisa ditaruh di autoexec).
-- Kalau terputus (muncul pesan error Roblox, mis. 277 / kick idle), tunggu sebentar lalu
--    masuk lagi ke server yang sama; kalau server itu sudah tidak ada, masuk server lain di game yang sama.
--    Sebelum pindah, script ini sendiri + daftar AUTOLOAD di-antre lewat queueonteleport supaya jalan lagi.
if game.GameId ~= 10757247806 then return end
local G = (getgenv and getgenv()) or _G
if G.BC_UTIL then pcall(G.BC_UTIL.stop) G.BC_UTIL = nil end
local RUN_ID = ("%04x"):format(math.random(0, 0xffff))
G.BCUtilRun = RUN_ID

local Players = game:GetService("Players")
local GuiService = game:GetService("GuiService")
local TeleportService = game:GetService("TeleportService")
local lp = Players.LocalPlayer

local K = {
  SELF_URL = "https://raw.githubusercontent.com/AnotherUserU/bc-datamine/main/util.lua",
  -- script lain yang dijalankan ulang otomatis setelah rejoin (kosongkan kalau sudah ada di autoexec)
  AUTOLOAD = { "https://raw.githubusercontent.com/AnotherUserU/bc-datamine/main/main.lua" },
  REJOIN_DELAY = 5,        -- detik setelah terputus sebelum mencoba masuk lagi
  REJOIN_RETRY = 20,       -- detik antar-percobaan kalau belum berhasil
}

local alive, conns = true, {}
local disconnectedAt, lastTry, tries = nil, 0, 0
local function current() return alive and G.BCUtilRun == RUN_ID end

-- ===== auto rejoin =====
local function queueScripts()
  local q = queueonteleport or queue_on_teleport
  if not q then return false end
  local code = { ("loadstring(game:HttpGet(%q))()"):format(K.SELF_URL) }
  for _, url in ipairs(K.AUTOLOAD) do
    code[#code + 1] = ("task.spawn(function() pcall(function() loadstring(game:HttpGet(%q))() end) end)"):format(url)
  end
  pcall(q, "if not game:IsLoaded() then game.Loaded:Wait() end\n" .. table.concat(code, "\n"))
  return true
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
table.insert(conns, GuiService.ErrorMessageChanged:Connect(function(msg)
  if msg and msg ~= "" and not disconnectedAt then disconnectedAt = os.clock() end
end))
-- cadangan: koneksi ke server hilang
pcall(function()
  local nc = game:GetService("NetworkClient")
  table.insert(conns, nc.ChildRemoved:Connect(function()
    if not disconnectedAt then disconnectedAt = os.clock() end
  end))
end)
-- antre sejak awal juga, jadi teleport biasa (pindah server dari menu) ikut menjalankan ulang script
queueScripts()

G.BC_UTIL = { stop = function()
  alive = false
  for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
end }

-- ===== loop utama =====
task.spawn(function()
  while current() do
    if disconnectedAt and os.clock() - disconnectedAt >= K.REJOIN_DELAY and os.clock() - lastTry >= K.REJOIN_RETRY then
      lastTry = os.clock()
      tryRejoin()
    end
    task.wait(0.2)
  end
end)
