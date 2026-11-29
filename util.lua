-- Build and Conquer: UTILITAS. INTERNAL (Potassium). Jalankan sekali (bisa ditaruh di autoexec).
-- 1. TOMBOL PANIK (RightControl): sembunyikan / munculkan SEMUA panel BC sekaligus.
--    Catatan jujur: Potassium tidak punya fitur streamproof. Panel digambar Roblox di dalam frame game,
--    jadi tetap terekam OBS / screenshot kalau sedang tampil. Tekan tombol panik sebelum merekam.
-- 2. AUTO REJOIN: kalau terputus (muncul pesan error Roblox, mis. 277 / kick idle), tunggu sebentar lalu
--    masuk lagi ke server yang sama; kalau server itu sudah tidak ada, masuk server lain di game yang sama.
--    Sebelum pindah, script ini sendiri + daftar AUTOLOAD di-antre lewat queueonteleport supaya jalan lagi.
if game.GameId ~= 10757247806 then return end
local G = (getgenv and getgenv()) or _G
if G.BC_UTIL then pcall(G.BC_UTIL.stop) G.BC_UTIL = nil end
local RUN_ID = ("%04x"):format(math.random(0, 0xffff))
G.BCUtilRun = RUN_ID

local Players = game:GetService("Players")
local UIS = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")
local TeleportService = game:GetService("TeleportService")
local lp = Players.LocalPlayer
local GUI_PARENT = (gethui and gethui()) or game:GetService("CoreGui")

local K = {
  SELF_URL = "https://raw.githubusercontent.com/AnotherUserU/bc-datamine/main/util.lua",
  -- script lain yang dijalankan ulang otomatis setelah rejoin (kosongkan kalau sudah ada di autoexec)
  AUTOLOAD = { "https://raw.githubusercontent.com/AnotherUserU/bc-datamine/main/hub.lua" },
  PANIC_KEY = Enum.KeyCode.RightControl,
  REJOIN_DELAY = 5,        -- detik setelah terputus sebelum mencoba masuk lagi
  REJOIN_RETRY = 20,       -- detik antar-percobaan kalau belum berhasil
}

local alive, conns = true, {}
local panicFlag, hidden = false, false
local disconnectedAt, lastTry, tries = nil, 0, 0
local function current() return alive and G.BCUtilRun == RUN_ID end

-- ===== tombol panik =====
-- Thread dari input tidak boleh menyentuh gethui, jadi input hanya menyalakan flag; loop utama yang mengubah GUI.
table.insert(conns, UIS.InputBegan:Connect(function(input, processed)
  if not processed and input.KeyCode == K.PANIC_KEY then panicFlag = true end
end))
local function applyHidden()
  for _, g in ipairs(GUI_PARENT:GetChildren()) do
    if g.Name:sub(1, 2) == "BC" then
      if g:IsA("LayerCollector") then g.Enabled = not hidden end
      -- folder ESP: label di atas bangunan (BillboardGui) & highlight ikut disembunyikan
      for _, d in ipairs(g:GetDescendants()) do
        if d:IsA("LayerCollector") or d:IsA("Highlight") then d.Enabled = not hidden end
      end
    end
  end
end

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
  if hidden then hidden = false pcall(applyHidden) end
end }

-- ===== loop utama (punya akses gethui) =====
task.spawn(function()
  while current() do
    if panicFlag then
      panicFlag = false
      hidden = not hidden
      pcall(applyHidden)
    elseif hidden then
      pcall(applyHidden)   -- panel yang baru dibuka ikut tersembunyi
    end
    if disconnectedAt and os.clock() - disconnectedAt >= K.REJOIN_DELAY and os.clock() - lastTry >= K.REJOIN_RETRY then
      lastTry = os.clock()
      tryRejoin()
    end
    task.wait(0.2)
  end
end)
