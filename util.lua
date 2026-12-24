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

-- ===== PINDAH SERVER kalau ada anggota faksi tertentu =====
-- Faksi tiap pemain dibaca dari jendela Diplomacy (DiplomacyRemotes.State.players[].factionName). Keluar saat bertempur kena
-- penalti game (30% uang, pendapatan diblokir sampai 7 hari): selama atribut CombatLogWarning menyala, ditunggu dulu.
-- G.BC_LEAVE dipakai panel Settings; tersimpan di bc_leave_faction.txt (baris 1 = 1/0, baris 2 = nama, pisah koma, baris 3 = menyerah ke semua 1/0).
local LV = { FILE = "bc_leave_faction.txt", SEEN = "bc_leave_seen.txt", ASK = 15, NOTICE = 5, RETRY = 20, AVOID = 1800, SURRENDER_GAP = 10, SURRENDER_TRIES = 6, SURRENDER_SLOW = 60,
  LEAST = 2, PAGES = 5 }   -- LEAST: servers with one player refuse you (restricted), so at least this many are already there
local leave = { on = false, names = "Black Aurum", status = "", dirty = false, surrender = false, v = 4 }   -- v: a window that needs a newer util.lua reloads it (bundle.py)
pcall(function()
  local on, names, sur = readfile(LV.FILE):match("^(%d)[^\n]*\n([^\n]*)\n?(%d?)")
  if on then leave.on, leave.names, leave.surrender = on == "1", names, sur == "1" end
end)
G.BC_LEAVE = leave
local function plain(s) return (tostring(s or ""):lower():gsub("[^%w]", "")) end
local function notify(text)
  pcall(function() game:GetService("StarterGui"):SetCore("SendNotification", { Title = "Auto leave", Text = text, Duration = 8 }) end)
end
local function badPlayers(state)   -- first player of an unwanted faction (never your own faction), and all their user ids
  local mine, first, ids = plain(state.factionName), nil, {}
  for _, p in ipairs(type(state.players) == "table" and state.players or {}) do
    local f = plain(p.factionName)
    if f ~= "" and f ~= mine and p.userId ~= lp.UserId then
      for name in tostring(leave.names):gmatch("[^,]+") do
        local n = plain(name)
        if n ~= "" and f:find(n, 1, true) then first = first or p ids[p.userId] = true end
      end
    end
  end
  return first, ids
end
local function seenServers()   -- servers left in the last half hour: do not go back there
  local list = {}
  pcall(function() for id, t in readfile(LV.SEEN):gmatch("(%S+) (%d+)") do if os.time() - tonumber(t) < LV.AVOID then list[id] = tonumber(t) end end end)
  return list
end
local failedServers = {}   -- asked for once already: full or gone
local function hop(onlyQuieter)   -- to the server with the fewest players, but at least LV.LEAST; false = none is quieter than this one
  local seen, lines, free, fewest = seenServers(), {}, {}, onlyQuieter and #Players:GetPlayers() - 1 or math.huge
  pcall(function()
    local cursor = ""
    for _ = 1, LV.PAGES do   -- fewest first: a page may hold only servers with one player
      local d = game:GetService("HttpService"):JSONDecode(game:HttpGet(("https://games.roblox.com/v1/games/%d/servers/Public?sortOrder=Asc&excludeFullGames=true&limit=100&cursor=%s"):format(game.PlaceId, cursor)))
      for _, s in ipairs(d.data) do
        local n = tonumber(s.playing) or 0
        if n >= LV.LEAST and s.id ~= game.JobId and not seen[s.id] and not failedServers[s.id] and n < s.maxPlayers - 1 and n <= fewest then
          if n < fewest then free, fewest = {}, n end
          free[#free + 1] = s.id
        end
      end
      cursor = d.nextPageCursor
      if #free > 0 or type(cursor) ~= "string" then break end
    end
  end)
  if #free == 0 and onlyQuieter then return false end
  if not onlyQuieter then   -- left because of someone: do not come back here for a while
    seen[game.JobId] = os.time()
    for id, t in pairs(seen) do lines[#lines + 1] = id .. " " .. t end
    pcall(writefile, LV.SEEN, table.concat(lines, "\n"))
  end
  queueScripts()
  local pick = free[math.random(math.max(#free, 1))]
  if pick then
    failedServers[pick] = true
    pcall(TeleportService.TeleportToPlaceInstance, TeleportService, game.PlaceId, pick, lp)
  else
    failedServers = {}
    pcall(TeleportService.Teleport, TeleportService, game.PlaceId, lp)
  end
  return true, fewest
end
task.spawn(function()   -- the "quiet server" button: works without the faction switch
  while current() do
    if leave.quiet and not disconnectedAt then
      if lp:GetAttribute("CombatLogWarning") == true then leave.quietStatus = "Waiting for the fight to end, leaving now costs 30% of your money"
      else
        leave.quietStatus = "Looking for a quiet server"
        local found, n = hop(true)
        if found then leave.quietStatus = ("Going to a server with %d players"):format(n) task.wait(LV.RETRY)   -- still here: that one was full, try the next
        else leave.quiet, failedServers, leave.quietStatus = false, {}, "No quieter server found" end
      end
    end
    task.wait(1)
  end
end)

-- They declared war on you: surrender first. It costs nothing before the fighting starts or while they have under 30 points
-- (WarRoom surrenderText); later it is 10-30% of your money with a cap, still less than the penalty for leaving a fight.
local wars, warAction, warAnswer, tried = {}, nil, "", {}
task.spawn(function()
  local remotes = game:GetService("ReplicatedStorage"):WaitForChild("WarRemotes", 60)
  local a, s = remotes and remotes:WaitForChild("Action", 30), remotes and remotes:WaitForChild("State", 30)
  if not (a and s) then return end
  warAction = a
  table.insert(conns, s.OnClientEvent:Connect(function(d)
    if type(d) ~= "table" then return end
    if type(d.wars) == "table" then wars = d.wars end
    if type(d.result) == "table" and d.result.op == "surrender" then
      warAnswer = d.result.ok and "" or tostring(d.result.message or "refused")
      leave.warStatus = d.result.ok and "Surrendered at " .. os.date("%H:%M") .. ", the war is over" or "The game refused: " .. warAnswer
      warn("BC auto leave: surrender " .. (d.result.ok and "accepted" or warAnswer))
    end
  end))
end)
local function surrenderTo(ids)   -- ids nil = whoever declared war on you. True while such a war is open and waiting for it makes sense
  local open = false
  for _, w in ipairs(wars) do
    local other = w.side == "defender" and w.state ~= "Ended" and type(w.sides) == "table" and w.sides.attacker
    for _, m in ipairs(type(other) == "table" and other.members or {}) do
      if ids == nil or ids[m.userId] then
        local t = tried[w.id] or { n = 0, at = -math.huge }
        tried[w.id] = t
        open = open or t.n < LV.SURRENDER_TRIES
        if os.clock() - t.at >= (t.n < LV.SURRENDER_TRIES and LV.SURRENDER_GAP or LV.SURRENDER_SLOW) then   -- refused: the game may only allow it later
          t.n, t.at = t.n + 1, os.clock()
          pcall(warAction.FireServer, warAction, "surrender", { warId = w.id })
        end
        break
      end
    end
  end
  return open
end
task.spawn(function()   -- "surrender to everyone": needs no faction, stays on this server. Also saves the settings
  local askAt = 0
  while current() do
    if leave.dirty then
      leave.dirty = false
      pcall(writefile, LV.FILE, (leave.on and "1" or "0") .. "\n" .. leave.names .. "\n" .. (leave.surrender and "1" or "0"))
    end
    if leave.surrender and warAction and not disconnectedAt then
      if os.clock() >= askAt then askAt = os.clock() + LV.ASK pcall(warAction.FireServer, warAction, "requestState") end
      surrenderTo(nil)
    end
    task.wait(1)
  end
end)
task.spawn(function()
  local remotes = game:GetService("ReplicatedStorage"):WaitForChild("DiplomacyRemotes", 60)
  local action, stateEvent = remotes and remotes:WaitForChild("Action", 30), remotes and remotes:WaitForChild("State", 30)
  if not (action and stateEvent) then leave.status = "Factions cannot be read" return end
  local state, askAt = nil, 0
  table.insert(conns, stateEvent.OnClientEvent:Connect(function(d)
    if type(d) ~= "table" then return end
    if d.result then d = d.state end
    if type(d) == "table" and type(d.players) == "table" then state = d end
  end))
  table.insert(conns, Players.PlayerAdded:Connect(function() askAt = os.clock() + 4 end))   -- the newcomer's faction needs a moment to load
  while current() do
    if leave.on and not disconnectedAt then
      if os.clock() >= askAt then askAt = os.clock() + LV.ASK pcall(action.FireServer, action, "RequestState") if warAction then pcall(warAction.FireServer, warAction, "requestState") end end
      local p, ids = nil, nil
      if state then p, ids = badPlayers(state) end
      if not p then leave.status = state and "Nobody of them is here" or "Checking players"
      elseif surrenderTo(ids) then
        leave.status = ("%s declared war on you. Surrendering, then leaving%s"):format(tostring(p.username or p.name), warAnswer ~= "" and " (" .. warAnswer .. ")" or "")
      elseif lp:GetAttribute("CombatLogWarning") == true then
        leave.status = ("%s is here. Waiting for the fight to end, leaving now costs 30%% of your money"):format(tostring(p.username or p.name))
      else
        leave.status = ("%s (%s) is here. Changing server"):format(tostring(p.username or p.name), tostring(p.factionName))
        notify(leave.status)
        warn("BC auto leave: " .. leave.status)
        task.wait(LV.NOTICE)
        if current() and leave.on and lp:GetAttribute("CombatLogWarning") ~= true and not surrenderTo(ids) then hop() task.wait(LV.RETRY) end
        state = nil   -- still here (server full): ask again, then try another one
      end
    end
    task.wait(1)
  end
end)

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
