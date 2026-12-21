-- Build and Conquer: AUTO ORDER produksi militer. INTERNAL (Potassium).
-- Isi TARGET per senjata (4000, 4.000, 10k, 1,5k, 1jt). Script memesan sampai stok + antrean = target, dan memesan lagi
-- kalau stok berkurang (dipakai / hilang). Sama seperti tombol +1/+5 di Military HQ > Orders:
--   stok    = atribut pemain order.totalAttribute ("In Stock Nationwide")
--   antrean = atribut WeaponOrderQueue tiap pabrik ("a|b|c"), maksimal 50 per pabrik
--   pesan   = MilitaryRemotes.MilitaryAction(QueueOrder/QueueMany, pabrik, id, requestId, jumlah)
-- Pesanan yang belum dijawab server ikut dihitung, jadi tidak pernah dobel. Kalau target lebih besar dari slot pabrik,
-- slot dibagi rata menurut sisa masing-masing. Target, dan status jalan, disimpan. Log: bc_order_log.txt.
-- pemuatan dicatat langkah demi langkah ke bc_order_log.txt; kalau gagal, errornya juga muncul sebagai notifikasi
local LOAD = { lines = {} }
function LOAD.step(text)
  LOAD.lines[#LOAD.lines + 1] = os.date("%H:%M:%S ") .. text
  pcall(writefile, "bc_order_log.txt", table.concat(LOAD.lines, string.char(10)) .. string.char(10))
end
function LOAD.notify(text)
  pcall(function() game:GetService("StarterGui"):SetCore("SendNotification", { Title = "Auto Order", Text = text, Duration = 15 }) end)
end
LOAD.step("dimuat, GameId " .. tostring(game.GameId))
if game.GameId ~= 10757247806 and game.PlaceId ~= 128932993700586 then LOAD.notify("Bukan di Build and Conquer (client lain?).") return end
local function main()
-- auto rejoin: daftarkan script ini + muat util.lua sekali (lihat util.lua)
do
  local G = (getgenv and getgenv()) or _G
  G.BC_RELOAD = G.BC_RELOAD or {}
  G.BC_RELOAD["order.lua"] = true
  if not G.BC_UTIL and not G.BC_UTIL_LOADING then
    G.BC_UTIL_LOADING = true
    task.spawn(function()
      pcall(function() loadstring(game:HttpGet("https://raw.githubusercontent.com/AnotherUserU/bc-datamine/main/util.lua"))() end)
      G.BC_UTIL_LOADING = nil
    end)
  end
end
local G = (getgenv and getgenv()) or _G
if G.BC_ORDER then pcall(G.BC_ORDER.stop) G.BC_ORDER = nil end
local GUI_PARENT = (gethui and gethui()) or game:GetService("CoreGui")
local RUN_ID = ("%04x"):format(math.random(0, 0xffff))
G.BCOrderRun = RUN_ID   -- dicek dari thread tombol: thread itu tidak boleh menyentuh gethui (capability)
for _, old in ipairs(GUI_PARENT:GetChildren()) do
  if old.Name == "BCOrder" then old:Destroy() end
end
if not game:IsLoaded() then game.Loaded:Wait() end

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local Http = game:GetService("HttpService")
local UIS = game:GetService("UserInputService")
local lp = Players.LocalPlayer
local Placed = workspace:WaitForChild("PlacedRoads")
local function need(parent, name)
  LOAD.step("mencari " .. name)
  return assert(parent:WaitForChild(name, 15), name .. " tidak ada di game (game di-update?)")
end
local function mod(name)
  local m = need(RS, name)
  LOAD.step("require " .. name)
  return require(m)
end
-- ATURAN THREAD (Potassium): thread yang sudah memanggil fungsi/modul game, dan thread event, kehilangan izin menyentuh
-- panel ("lacking capability Plugin"). Jadi: THREAD KERJA = semua urusan game (require, remote, mesin), tidak menyentuh
-- panel. THREAD PANEL = membuat & memperbarui panel, hanya membaca tabel biasa (V). Event tombol hanya mengubah bendera.
local Orders, Packs, Research, Action, Result
local V = { shown = {}, rows = {}, stats = "", visible = true, ready = false, err = nil }
local function loadGame()
  Orders, Packs, Research = mod("WeaponOrders"), mod("MilitaryPacks"), mod("WeaponResearch")
  local Remotes = need(RS, "MilitaryRemotes")
  Action, Result = need(Remotes, "MilitaryAction"), need(Remotes, "MilitaryActionResult")
  LOAD.step("modul siap")
end

local K = {
  STATE_FILE = "bc_order_state.json",
  LOG_FILE = "bc_order_log.txt",
  FACTORIES = { LargeMilitaryFactory = true, MilitaryFactory = true, ["Shipyard Drydock"] = true },
  CATEGORIES = { "Firearms", "Vehicles", "Artillery", "Drones", "Missiles", "Interceptors", "Naval" },
  QUEUE_MAX = 50,          -- batas game per pabrik
  CHUNK = 50,              -- jumlah per permintaan: game sendiri mengirim QueueMany sampai antrean 50 penuh
  IN_FLIGHT = 8,           -- permintaan yang boleh menunggu jawaban sekaligus
  SEND_GAP = 0.1,
  ACK_TIMEOUT = 4,         -- detik tanpa jawaban server
  UNSURE = 12,             -- pesanan tanpa jawaban tetap dianggap terkirim selama ini (mencegah dobel)
  REFUSE_WAIT = 30,        -- detik jeda jenis yang ditolak server
  STABLE = 8,              -- detik jumlah pabrik harus tetap sebelum mulai memesan
  DROP_WAIT = 60,          -- detik menunggu kalau jumlah pabrik mendadak turun (belum termuat / hancur)
  TICK = 1,
}
local alive, running = true, false
local conns = {}
local function current() return alive and G.BCOrderRun == RUN_ID end
local st = { status = "Isi target, lalu klik Mulai memesan.", msg = "", msgAt = 0 }
local logLines = {}
local function note(fmt, ...)
  local ok, s = pcall(string.format, fmt, ...)
  if #logLines == 0 then logLines = table.clone(LOAD.lines) end
  logLines[#logLines + 1] = os.date("%H:%M:%S ") .. (ok and s or tostring(fmt))
  if #logLines > 400 then table.remove(logLines, 1) end
  pcall(writefile, K.LOG_FILE, table.concat(logLines, "\n") .. "\n")
end
local state = { targets = {}, depth = 50, auto = false, known = 0 }
pcall(function()
  local d = Http:JSONDecode(readfile(K.STATE_FILE))
  for id, n in pairs(type(d.targets) == "table" and d.targets or {}) do
    if type(id) == "string" and tonumber(n) then state.targets[id] = math.max(0, math.floor(tonumber(n))) end
  end
  state.depth = math.clamp(math.floor(tonumber(d.depth) or 50), 1, K.QUEUE_MAX)
  state.auto, state.known = d.auto == true, tonumber(d.known) or 0
end)
local function saveState()
  local ok, err = pcall(function() writefile(K.STATE_FILE, Http:JSONEncode(state)) end)
  if not ok then note("gagal menyimpan target: %s", tostring(err)) end
end

-- ===== MESIN =====
-- "4000", "4.000", "4,000", "10k", "1,5k", "1jt" -> bilangan bulat; nil = tidak terbaca
local function parseCount(text)
  local s = tostring(text):lower():gsub("%s", "")
  if s == "" then return 0 end
  local num, unit = s:match("^([%d%.,]+)(%a*)$")
  local mult = ({ [""] = 1, k = 1e3, rb = 1e3, m = 1e6, jt = 1e6 })[unit or "?"]
  if not num or not mult then return nil end
  if mult == 1 then num = num:gsub("[%.,]", "") else num = num:gsub(",", ".") end
  local n = tonumber(num)
  return n and n * mult <= 1e7 and math.floor(n * mult + 0.5) or nil
end
local function commas(n)
  local s = tostring(math.floor(n + 0.5))
  return (s:reverse():gsub("(%d%d%d)", "%1."):reverse():gsub("^%.", ""))
end

local E = { pending = {}, acked = {}, unsure = {}, refused = {}, nextId = 0 }
function E.factories()
  -- kota punya belasan ribu model: daftar pabrik cukup dibaca ulang tiap 3 detik
  if E.list and os.clock() - E.listAt < 3 then return E.list end
  local list = {}
  for _, m in ipairs(Placed:GetChildren()) do
    if K.FACTORIES[m:GetAttribute("RoadTemplateName")] and m:GetAttribute("PlacementOwnerUserId") == lp.UserId then
      list[#list + 1] = m
    end
  end
  E.list, E.listAt = list, os.clock()
  return list
end
-- isi antrean pabrik menurut server: jawaban terakhir dipakai sebentar karena atribut datang sedikit terlambat
function E.queueOf(f)
  local a = E.acked[f]
  local raw = f:GetAttribute("WeaponOrderQueue") or ""
  if a and os.clock() - a.at < 1.5 then raw = a.encoded end
  local list = {}
  for id in raw:gmatch("[^|]+") do list[#list + 1] = id end
  return list
end
function E.isPending(f)
  for _, p in pairs(E.pending) do if p.factory == f then return true end end
  return false
end
-- buang pesanan tanpa jawaban yang sudah terlalu lama: pindah ke "unsure" dulu, tetap dihitung
function E.expire()
  local now = os.clock()
  for id, p in pairs(E.pending) do
    if now - p.at > K.ACK_TIMEOUT then
      E.pending[id] = nil
      E.unsure[#E.unsure + 1] = { factory = p.factory, order = p.order, count = p.count, at = now }
    end
  end
  for i = #E.unsure, 1, -1 do
    if now - E.unsure[i].at > K.UNSURE then table.remove(E.unsure, i) end
  end
end
function E.stock(o) return tonumber(lp:GetAttribute(o.totalAttribute or (o.id .. "Total"))) or 0 end
function E.why(o, factories)
  if Packs.IsLockedFor(lp, o) then return "butuh pack" end
  if Orders.IsDevelopmentLocked(lp, o) then return "terkunci" end
  if not Research.IsResearched(lp, o.id) then return "belum research" end
  local any = false
  for _, f in ipairs(factories) do
    if Orders.SupportsFactory(o, f.model:GetAttribute("RoadTemplateName")) then any = true break end
  end
  return not any and "tidak ada pabrik" or nil
end
-- potret keadaan: antrean per jenis (termasuk yang sedang dikirim), pabrik yang bisa dipakai
E.storeAttrs = nil
function E.snapshot()
  E.storeAttrs = E.storeAttrs or Orders.GetStorageAttributes()
  E.expire()
  local snap = { queued = {}, factories = {}, total = 0, full = 0, slots = 0 }
  local extra = {}
  local function plus(f, id, n)
    extra[f] = extra[f] or 0
    extra[f] = extra[f] + n
    snap.queued[id] = (snap.queued[id] or 0) + n
  end
  for _, p in pairs(E.pending) do plus(p.factory, p.order, p.count) end
  for _, p in ipairs(E.unsure) do plus(p.factory, p.order, p.count) end
  for _, f in ipairs(E.factories()) do
    local q = E.queueOf(f)
    local seconds, output = 0, extra[f] or 0
    for _, id in ipairs(q) do
      snap.queued[id] = (snap.queued[id] or 0) + 1
      local o = Orders.Get(id)
      seconds = seconds + (o and o.cycleTime or 0)
      output = output + (o and o.outputPerCycle or 1)
    end
    -- gudang pabrik: isi + hasil antrean tidak boleh lewat WeaponStorageCapacity (Large Military 500), kalau lewat produksi berhenti
    local stored = 0
    for _, a in ipairs(E.storeAttrs) do stored = stored + (tonumber(f:GetAttribute(a)) or 0) end
    local space = (tonumber(f:GetAttribute("WeaponStorageCapacity")) or 200) - stored - output
    local length = #q + (extra[f] or 0)
    local stuck = tostring(f:GetAttribute("WeaponProductionStatus") or ""):lower():find("storage full", 1, true) ~= nil
    local ready = f:GetAttribute("UnderConstruction") ~= true and f:GetAttribute("Destroyed") ~= true
    snap.total = snap.total + 1
    if stuck then snap.full = snap.full + 1 end
    local room = math.max(0, math.min(state.depth, K.QUEUE_MAX) - length)
    room = math.max(0, math.min(room, space))
    -- pabrik yang punya pesanan belum pasti tidak disentuh dulu
    local busy = extra[f] ~= nil
    snap.factories[#snap.factories + 1] = { model = f, length = length, room = room, busy = busy, seconds = seconds,
      usable = ready and not stuck and not busy and room > 0 }
    if ready and not stuck then snap.slots = snap.slots + room end
  end
  return snap
end
function E.send(f, o, n)
  E.nextId = E.nextId + 1
  local id = 1610612736 + E.nextId
  E.pending[id] = { factory = f, order = o.id, count = n, at = os.clock() }
  local ok = pcall(Action.FireServer, Action, n > 1 and "QueueMany" or "QueueOrder", f, o.id, id, n)
  if not ok then E.pending[id] = nil end
  return ok
end
function E.onResult(id, model, ok, encoded, message)
  local p = E.pending[id]
  if not p then return end
  E.pending[id] = nil
  if typeof(encoded) == "string" and model == p.factory then E.acked[p.factory] = { encoded = encoded, at = os.clock() } end
  local text = typeof(message) == "string" and message or ""
  if not ok then
    local o = Orders.Get(p.order)
    local why = text ~= "" and text or "ditolak server"
    local old = E.refused[p.order]
    E.refused[p.order] = { untilTime = os.clock() + K.REFUSE_WAIT, why = why }
    if not old or old.why ~= why then note("%s ditolak: %s", o and o.displayName or p.order, why) end
    st.msg, st.msgAt = why, os.clock()
  end
end
-- pembagian: jenis dengan sisa terbanyak (relatif ke targetnya) dulu, ke pabrik dengan antrean tersingkat
function E.plan(list, snap, money)
  local need, jobs = {}, {}
  for _, x in ipairs(list) do
    if x.left > 0 then need[#need + 1] = { o = x.order, left = x.left, target = x.target, cost = Orders.MoneyCostFor(lp, x.order) } end
  end
  local free = {}
  for _, f in ipairs(snap.factories) do if f.usable then free[#free + 1] = f end end
  table.sort(free, function(a, b) return a.seconds < b.seconds end)
  local poor
  for _, f in ipairs(free) do
    local best
    for _, n in ipairs(need) do
      if n.left > 0 and Orders.SupportsFactory(n.o, f.model:GetAttribute("RoadTemplateName")) then
        if n.cost > money then poor = n.o
        elseif not best or n.left / n.target > best.left / best.target then best = n end
      end
    end
    if best then
      local n = math.min(K.CHUNK, f.room, best.left, best.cost > 0 and math.floor(money / best.cost) or K.CHUNK)
      best.left = best.left - n
      money = money - n * best.cost
      jobs[#jobs + 1] = { f = f.model, o = best.o, n = n }
    end
  end
  return jobs, poor
end
-- daftar kerja dari target; mengembalikan juga ringkasannya
function E.work(snap)
  local list, sum = {}, { left = 0, kinds = 0, blocked = {}, refused = nil }
  for id, target in pairs(state.targets) do
    local o = target > 0 and Orders.Get(id) or nil
    if o then
      sum.kinds = sum.kinds + 1
      local left = target - E.stock(o) - (snap.queued[id] or 0)
      local why = left > 0 and E.why(o, snap.factories) or nil
      local ref = E.refused[id]
      if why then sum.blocked[#sum.blocked + 1] = o.displayName .. " (" .. why .. ")"
      elseif left > 0 then
        sum.left = sum.left + left
        if ref and os.clock() < ref.untilTime then sum.refused = o.displayName .. ": " .. ref.why
        else list[#list + 1] = { order = o, left = left, target = target } end
      end
    end
  end
  table.sort(list, function(a, b) return a.order.id < b.order.id end)
  return list, sum
end
-- pengaman: pabrik yang belum termuat membuat antrean terlihat lebih sedikit -> bisa memesan berlebih
local guard = { count = -1, since = 0, ok = false }
function E.safe(n)
  local now = os.clock()
  if n ~= guard.count then
    if n < guard.count or guard.count < 0 or not guard.ok then guard.ok = false guard.since = now end
    guard.count = n
  end
  local low = n < math.floor(state.known * 0.9)
  if not guard.ok and now - guard.since >= (low and K.DROP_WAIT or K.STABLE) and n > 0 then
    guard.ok = true
  end
  if guard.ok and n ~= state.known then state.known = n saveState() end
  return guard.ok
end
function E.step()
  local snap = E.snapshot()
  if not E.safe(snap.total) then
    st.status = ("Memeriksa pabrik: %d termuat (terakhir %d)..."):format(snap.total, state.known)
    return snap
  end
  local list, sum = E.work(snap)
  local inFlight = 0
  for _ in pairs(E.pending) do inFlight = inFlight + 1 end
  local ls = lp:FindFirstChild("leaderstats")
  local m = ls and ls:FindFirstChild("Money")
  local jobs, poor = E.plan(list, snap, m and tonumber(m.Value) or 0)
  local sent = 0
  for _, j in ipairs(jobs) do
    if inFlight >= K.IN_FLIGHT or not (current() and running) then break end
    if E.send(j.f, j.o, j.n) then sent, inFlight = sent + j.n, inFlight + 1 end
    task.wait(K.SEND_GAP)
  end
  local tail = {}
  if sum.refused then tail[#tail + 1] = sum.refused end
  if poor then tail[#tail + 1] = "uang kurang untuk " .. poor.displayName end
  if snap.full > 0 then tail[#tail + 1] = ("%d pabrik gudang penuh"):format(snap.full) end
  if #sum.blocked > 0 then tail[#tail + 1] = "tidak bisa: " .. table.concat(sum.blocked, ", ") end
  local head
  if sum.kinds == 0 then head = "Belum ada target."
  elseif sum.left == 0 then head = #sum.blocked < sum.kinds and "Target sudah terpenuhi (stok + antrean). Tetap dijaga." or "Tidak ada yang bisa dipesan."
  elseif #list > 0 and #jobs == 0 and snap.slots == 0 then head = ("Antrean pabrik penuh, %s lagi menunggu slot."):format(commas(sum.left))
  else head = ("Memesan, kurang %s."):format(commas(math.max(0, sum.left - sent))) end
  st.status = head .. (#tail > 0 and (" | " .. table.concat(tail, " | ")) or "")
  st.sent = sent
  return snap
end
-- ===== akhir MESIN =====

-- daftar pesanan yang tampil: sama dengan HQ (paket militer yang sedang dipilih). Hanya dipanggil thread kerja.
local function loadOrders()
  table.insert(conns, Result.OnClientEvent:Connect(function(id, model, ok, encoded, message)
    pcall(E.onResult, id, model, ok, encoded, message)
  end))
  local view = Packs.Default
  pcall(function()
    local v = Packs.GetView(lp)
    if Packs.Owns(lp, v) then view = v end
  end)
  for _, o in ipairs(Orders.GetOrderedItems()) do
    local okV, vis = pcall(Packs.OrderVisible, o, view)
    if not okV or vis then
      local ok, skin = pcall(Packs.Skin, view, o.id)
      V.shown[#V.shown + 1] = { id = o.id, category = o.category or "Firearms",
        name = ok and type(skin) == "table" and skin.displayName or o.displayName or o.id }
    end
  end
end
-- angka untuk panel (dihitung thread kerja, dibaca thread panel)
local function refreshView(snap)
  local queuedAll = 0
  for _, n in pairs(snap.queued) do queuedAll = queuedAll + n end
  V.stats = ("%d pabrik, antre %s"):format(snap.total, commas(queuedAll))
  for _, s in ipairs(V.shown) do
    local o = Orders.Get(s.id)
    if o then V.rows[s.id] = { have = E.stock(o), queued = snap.queued[s.id] or 0, blocked = E.why(o, snap.factories) ~= nil } end
  end
end
local function workLoop()
  local lastHead, was, viewAt = nil, false, -math.huge
  while current() do
    if running and not was then
      guard.count, guard.ok = -1, false
      local n = 0
      for _ in pairs(state.targets) do n = n + 1 end
      note("mulai: %d target", n)
    elseif was and not running then
      st.status = "Berhenti. Antrean yang sudah masuk tetap diproduksi."
      note("berhenti")
    end
    was, st.sent = running, 0
    if running then
      local ok, err = pcall(E.step)
      if not ok then st.status = "Error: " .. tostring(err) end
      local head = st.status:gsub("%d[%d%.]*", "#")
      if head ~= lastHead then lastHead = head note("%s", st.status) end
    end
    if os.clock() - viewAt >= 0.5 then
      viewAt = os.clock()
      local ok, err = pcall(function() refreshView(E.snapshot()) end)
      if not ok then st.msg, st.msgAt = "Error data: " .. tostring(err), os.clock() end
    end
    task.wait(not running and 0.3 or st.sent > 0 and 0.2 or K.TICK)
  end
end
task.spawn(function()
  local ok, err = xpcall(function() loadGame() loadOrders() end, function(e) return tostring(e) end)
  if not ok then V.err = err return end
  V.ready = true
  local okW, errW = pcall(workLoop)
  if not okW then st.status = "Error: " .. tostring(errW) note("error: %s", tostring(errW)) end
end)
while not V.ready and not V.err do task.wait(0.1) end
if V.err then error(V.err, 0) end

LOAD.step(#V.shown .. " pesanan, membuat panel")
-- ===== panel =====
local C = { bg = Color3.fromRGB(12, 24, 34), field = Color3.fromRGB(22, 39, 52), text = Color3.fromRGB(236, 244, 248),
  dim = Color3.fromRGB(164, 185, 199), btn = Color3.fromRGB(38, 59, 76), go = Color3.fromRGB(14, 107, 148),
  stop = Color3.fromRGB(164, 54, 48), gold = Color3.fromRGB(140, 212, 244), ok = Color3.fromRGB(112, 200, 240),
  bad = Color3.fromRGB(255, 130, 122), on = Color3.fromRGB(16, 74, 104), sel = Color3.fromRGB(72, 108, 134) }
local W, H = 440, 470
local gui = Instance.new("ScreenGui")
gui.Name, gui.ResetOnSpawn, gui.DisplayOrder = "BCOrder", false, 62
local frame = Instance.new("Frame")
frame.Size, frame.Position = UDim2.fromOffset(W, H), UDim2.new(0.5, -W / 2, 0.5, -H / 2)
frame.BackgroundColor3, frame.BorderSizePixel, frame.Active, frame.Draggable = C.bg, 0, true, true
frame.Parent = gui
Instance.new("UICorner", frame).CornerRadius = UDim.new(0, 8)
local function make(class, props, parent)
  local o = Instance.new(class)
  for k, v in pairs(props) do o[k] = v end
  o.Parent = parent or frame
  if class == "TextButton" or class == "TextBox" then Instance.new("UICorner", o).CornerRadius = UDim.new(0, 6) end
  return o
end
local function label(x, y, w, h, size, color, font, parent)
  return make("TextLabel", { BackgroundTransparency = 1, Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h),
    Font = font or Enum.Font.GothamMedium, TextSize = size, TextColor3 = color or C.text, Text = "", TextWrapped = true,
    TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Center }, parent)
end
local function button(x, y, w, h, text, color)
  return make("TextButton", { Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h), BackgroundColor3 = color or C.btn,
    BorderSizePixel = 0, Font = Enum.Font.GothamBold, TextSize = 12, TextColor3 = Color3.new(1, 1, 1), Text = text })
end
local function field(x, y, w, h, text, parent)
  return make("TextBox", { Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h), BackgroundColor3 = C.field,
    BorderSizePixel = 0, Font = Enum.Font.Code, TextSize = 13, TextColor3 = C.text, ClearTextOnFocus = false, Text = text,
    PlaceholderText = "0" }, parent)
end
label(10, 6, 190, 22, 14, C.text, Enum.Font.GothamBold).Text = "Auto Order"
local hideBtn = button(W - 36, 6, 26, 22, "-")
local startBtn = button(10, 34, W - 20, 30, "Mulai memesan", C.go)
local tabW, catBtns, pages, activeCat = (W - 20) / #K.CATEGORIES, {}, {}, "Drones"
for i, name in ipairs(K.CATEGORIES) do
  local b = button(10 + (i - 1) * tabW, 70, tabW - 3, 24, name == "Interceptors" and "Intercept" or name)
  b.TextSize = 12
  catBtns[name] = b
  local pg = make("ScrollingFrame", { BackgroundTransparency = 1, BorderSizePixel = 0, Position = UDim2.fromOffset(10, 118),
    Size = UDim2.fromOffset(W - 20, 256), CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y,
    ScrollBarThickness = 4, Visible = false })
  pages[name] = pg
  make("UIListLayout", { Padding = UDim.new(0, 3), SortOrder = Enum.SortOrder.LayoutOrder }, pg)
  table.insert(conns, b.MouseButton1Click:Connect(function() if current() then activeCat = name end end))
end
for _, h in ipairs({ { 14, "Senjata", 150 }, { 176, "Stok", 70 }, { 246, "Antrean", 70 }, { 318, "Target", 80 } }) do
  label(h[1], 98, h[3], 16, 11, C.dim).Text = h[2]
end
local rows = {}
for i, s in ipairs(V.shown) do
  local pg = pages[s.category]
  if pg then
    local row = make("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, -8, 0, 32), LayoutOrder = i }, pg)
    local r = { id = s.id, category = s.category, name = label(4, 0, 158, 32, 13, C.text, nil, row),
      stock = label(166, 0, 66, 32, 13, C.text, Enum.Font.Code, row), queue = label(236, 0, 70, 32, 13, C.dim, Enum.Font.Code, row) }
    r.name.Text = s.name
    local t = state.targets[s.id] or 0
    r.box = field(308, 3, 98, 26, t > 0 and commas(t) or "", row)
    r.last = r.box.Text
    rows[#rows + 1] = r
  end
end
-- kotak isian dibaca oleh thread panel setelah selesai diketik (bukan lewat event FocusLost)
local function readBox(r)
  if r.box:IsFocused() or r.box.Text == r.last then return end
  local n = parseCount(r.box.Text)
  if not n then
    st.msg, st.msgAt = ("\"%s\" tidak terbaca. Contoh: 4000, 10k, 1jt"):format(r.box.Text), os.clock()
    n = state.targets[r.id] or 0
  end
  state.targets[r.id] = n > 0 and n or nil
  r.box.Text = n > 0 and commas(n) or ""
  r.last = r.box.Text
  E.refused[r.id] = nil
  saveState()
end
label(10, 380, 200, 22, 11, C.dim).Text = "Antrean maks per pabrik (1-50):"
local depthBox = field(214, 380, 46, 22, tostring(state.depth))
local depthLast = depthBox.Text
local function readDepth()
  if depthBox:IsFocused() or depthBox.Text == depthLast then return end
  state.depth = math.clamp(parseCount(depthBox.Text) or state.depth, 1, K.QUEUE_MAX)
  depthBox.Text = tostring(state.depth)
  depthLast = depthBox.Text
  saveState()
end
local statsLbl = label(270, 380, W - 280, 22, 11, C.gold)
local statusLbl = label(10, 406, W - 20, 58, 12)
statusLbl.TextYAlignment = Enum.TextYAlignment.Top
local tab = make("TextButton", { Position = UDim2.new(1, -92, 0, 112), Size = UDim2.fromOffset(80, 26), BackgroundColor3 = C.bg,
  BorderSizePixel = 0, Font = Enum.Font.GothamBold, TextSize = 12, TextColor3 = C.text, Text = "Order", Visible = false }, gui)

local lastClick = 0
table.insert(conns, startBtn.MouseButton1Click:Connect(function()
  if not current() or os.clock() - lastClick < 0.4 then return end
  lastClick = os.clock()
  running = not running
  state.auto = running
  saveState()
end))
table.insert(conns, hideBtn.MouseButton1Click:Connect(function()
  if current() then V.visible = false end
end))
table.insert(conns, tab.MouseButton1Click:Connect(function()
  if current() then V.visible = true end
end))
-- ===== tombol buka/tutup panel: dipilih user lewat tombol di judul, disimpan; default Alt =====
-- Reaksi saat tombol DILEPAS dan hanya kalau ditekan sendirian & singkat, supaya Alt+Tab, Alt+klik, atau tahan Alt
-- (dipakai game untuk kamera & multi-select) tidak ikut membuka/menutup panel. Teks tombol diubah dari loop sendiri.
K.hideKey = { file = "bc_key_order.txt", name = "LeftAlt", listening = false, blocked = {}, msgUntil = 0, TAP = 0.6 }
pcall(function()
  local saved = readfile(K.hideKey.file):match("%a%w*")
  if saved and Enum.KeyCode[saved] then K.hideKey.name = saved end
end)
function K.hideKey.matches(code)
  local n = K.hideKey.name
  if n == "LeftAlt" or n == "RightAlt" then return code.Name == "LeftAlt" or code.Name == "RightAlt" end
  return code.Name == n
end
function K.hideKey.begin(input)
  local hk = K.hideKey
  if input.UserInputType ~= Enum.UserInputType.Keyboard then hk.downAt = nil return end   -- klik mouse = bukan tap
  local code = input.KeyCode
  if hk.listening then
    if code == Enum.KeyCode.Unknown then return end
    hk.listening, hk.downAt = false, nil
    if code == Enum.KeyCode.Escape then return end
    if hk.blocked[code.Name] then hk.msgUntil = os.clock() + 2 return end   -- sudah dipakai fungsi lain
    hk.name = (code.Name == "RightAlt") and "LeftAlt" or code.Name
    pcall(writefile, hk.file, hk.name)
  elseif hk.matches(code) and not UIS:GetFocusedTextBox() then
    hk.downAt = os.clock()
  else
    hk.downAt = nil
  end
end
function K.hideKey.finish(input)
  local hk = K.hideKey
  if input.UserInputType ~= Enum.UserInputType.Keyboard or not hk.downAt or not hk.matches(input.KeyCode) then return false end
  local tap = os.clock() - hk.downAt <= hk.TAP
  hk.downAt = nil
  return tap
end
function K.hideKey.text()
  local hk = K.hideKey
  if hk.listening then return "tekan..." end
  if os.clock() < hk.msgUntil then return "dipakai!" end
  return (hk.name == "LeftAlt") and "[Alt]" or "[" .. hk.name .. "]"
end
K.hideKey.button = button(W - 106, 6, 64, 22, "")
K.hideKey.button.TextSize, K.hideKey.button.TextTruncate = 12, Enum.TextTruncate.AtEnd
table.insert(conns, K.hideKey.button.MouseButton1Click:Connect(function()
  if not current() then return end
  K.hideKey.listening = not K.hideKey.listening
end))
table.insert(conns, UIS.InputBegan:Connect(function(input)
  if current() then K.hideKey.begin(input) end
end))
table.insert(conns, UIS.InputEnded:Connect(function(input)
  if current() and K.hideKey.finish(input) then V.visible = not V.visible end
end))
table.insert(conns, UIS.WindowFocusReleased:Connect(function() K.hideKey.downAt = nil end))
task.spawn(function()
  while current() do
    pcall(function() K.hideKey.button.Text = K.hideKey.text() end)
    task.wait(0.2)
  end
end)
gui.Parent = GUI_PARENT
local function retheme(map) for k, v in pairs(C) do C[k] = map(v) end end
-- ===== shared look: text size and light / dark theme of every BC panel come from G.BC_UI_SCALE / G.BC_UI_THEME (set
-- and saved in BC Main). Colours are swapped in place: `retheme(map)` renews this script's own colour values. =====
if type(G.BC_UI_SCALE) ~= "number" then
  local ok, t = pcall(readfile, "bc_ui_scale.txt")
  G.BC_UI_SCALE = math.clamp(ok and tonumber(t) or 1.35, 0.8, 2)
end
if G.BC_UI_THEME == nil then
  local ok, t = pcall(readfile, "bc_ui_theme.txt")
  G.BC_UI_THEME = ok and t == "light" and "light" or "dark"
end
task.spawn(function()
  local PAIRS = {   -- dark -> light
    { 12, 24, 34, 246, 250, 253 }, { 22, 39, 52, 228, 238, 245 }, { 38, 59, 76, 208, 223, 233 }, { 72, 108, 134, 150, 188, 211 },
    { 236, 244, 248, 10, 32, 46 }, { 190, 208, 219, 48, 72, 88 }, { 164, 185, 199, 62, 86, 102 }, { 150, 172, 187, 74, 96, 111 },
    { 32, 51, 66, 214, 226, 235 }, { 96, 124, 145, 128, 152, 169 }, { 16, 74, 104, 176, 217, 238 },
    { 140, 212, 244, 10, 88, 126 }, { 112, 200, 240, 10, 90, 128 }, { 255, 130, 122, 184, 40, 34 }, { 255, 110, 110, 185, 41, 35 },
    { 255, 120, 110, 186, 42, 36 }, { 184, 214, 230, 40, 74, 94 }, { 70, 184, 232, 12, 118, 166 }, { 229, 96, 88, 200, 50, 44 },
  }
  local function key(c) return ("%d,%d,%d"):format(c.R * 255 + 0.5, c.G * 255 + 0.5, c.B * 255 + 0.5) end
  local toLight, toDark = {}, {}
  for _, p in ipairs(PAIRS) do
    toLight[("%d,%d,%d"):format(p[1], p[2], p[3])] = Color3.fromRGB(p[4], p[5], p[6])
    toDark[("%d,%d,%d"):format(p[4], p[5], p[6])] = Color3.fromRGB(p[1], p[2], p[3])
  end
  local LIGHT_INK, DARK_INK = Color3.fromRGB(236, 244, 248), Color3.fromRGB(10, 32, 46)
  local inks = { ["236,244,248"] = true, ["10,32,46"] = true, ["255,255,255"] = true }
  local scaler = Instance.new("UIScale")
  scaler.Parent = frame
  local lastScale, theme, paintAt = nil, "dark", -1
  -- corner grip: drag = resize this panel (saved per panel). Event threads only note the mouse, this thread resizes.
  local sizeFile = "bc_ui_size_" .. gui.Name .. ".txt"
  local own = 1
  pcall(function() own = math.clamp(tonumber(readfile(sizeFile)) or 1, 0.5, 2) end)
  local drag, input = nil, game:GetService("UserInputService")
  local grip = Instance.new("TextButton")
  grip.Name, grip.Text, grip.BackgroundTransparency, grip.ZIndex = "Grip", "", 1, 50
  grip.AnchorPoint, grip.Position, grip.Size = Vector2.new(1, 1), UDim2.new(1, 0, 1, 0), UDim2.fromOffset(20, 20)
  grip.Parent = frame
  for _, bar in ipairs({ { 12, 2 }, { 2, 12 } }) do
    local b = Instance.new("Frame")
    b.AnchorPoint, b.Position, b.Size = Vector2.new(1, 1), UDim2.new(1, -4, 1, -4), UDim2.fromOffset(bar[1], bar[2])
    b.BackgroundColor3, b.BorderSizePixel, b.ZIndex = Color3.fromRGB(164, 185, 199), 0, 51
    b.Parent = grip
  end
  local function pointer(i, held)
    local t = i.UserInputType
    return t == Enum.UserInputType.Touch or t == (held and Enum.UserInputType.MouseMovement or Enum.UserInputType.MouseButton1)
  end
  table.insert(conns, grip.InputBegan:Connect(function(i)
    if pointer(i) then drag = { x = i.Position.X, y = i.Position.Y, dx = 0, dy = 0, from = own, scale = lastScale or 1 } end
  end))
  table.insert(conns, input.InputChanged:Connect(function(i)
    if drag and pointer(i, true) then drag.dx, drag.dy = i.Position.X - drag.x, i.Position.Y - drag.y end
  end))
  table.insert(conns, input.InputEnded:Connect(function(i) if drag and pointer(i) then drag.done = true end end))
  while current() do
    if drag then
      pcall(function()
        local w, h = frame.Size.X.Offset * drag.scale, frame.Size.Y.Offset * drag.scale
        own = math.clamp(drag.from * (1 + (drag.dx / w + drag.dy / h) / 2), 0.5, 2)
        if drag.done then drag = nil pcall(writefile, sizeFile, ("%.3f"):format(own)) end
      end)
    end
    if os.clock() - paintAt > 0.25 then pcall(function()
      paintAt = os.clock()
      local swap = theme ~= G.BC_UI_THEME and (G.BC_UI_THEME == "light" and toLight or toDark) or nil
      if swap then
        theme = G.BC_UI_THEME
        retheme(function(c) return swap[key(c)] or c end)
      end
      for _, o in ipairs(gui:GetDescendants()) do
        if o:IsA("GuiObject") then
          if swap then o.BackgroundColor3 = swap[key(o.BackgroundColor3)] or o.BackgroundColor3 end
          local button = o:IsA("TextButton")
          if button or o:IsA("TextBox") or o:IsA("TextLabel") then
            local k = key(o.TextColor3)
            if button and o.BackgroundTransparency < 0.5 and inks[k] then   -- readable on whatever colour the button has now
              local b = o.BackgroundColor3
              local want = b.R * 0.3 + b.G * 0.59 + b.B * 0.11 > 0.55 and DARK_INK or LIGHT_INK
              if key(want) ~= k then o.TextColor3 = want end
            elseif swap then o.TextColor3 = swap[k] or o.TextColor3 end
          end
        end
      end
    end) end
    pcall(function()
      local room = gui.AbsoluteSize
      if room.X < 100 or room.Y < 100 then return end
      local w, h = frame.Size.X.Offset, frame.Size.Y.Offset
      local s = math.min(math.max(G.BC_UI_SCALE * own, 0.6), (room.X - 12) / w, (room.Y - 12) / h)   -- shrinks only when the window is too small
      if s == lastScale then return end
      lastScale, scaler.Scale = s, s
      local p = frame.Position
      local x, y = p.X.Scale * room.X + p.X.Offset, p.Y.Scale * room.Y + p.Y.Offset
      frame.Position = UDim2.fromOffset(math.clamp(x, 6, math.max(room.X - w * s - 6, 6)), math.clamp(y, 6, math.max(room.Y - h * s - 6, 6)))
    end)
    task.wait(drag and 0.03 or 0.25)
  end
end)
LOAD.step("panel tampil di " .. tostring(GUI_PARENT))

local function stop()
  alive, running = false, false
  for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
  pcall(function() gui:Destroy() end)
end
G.BC_ORDER = { stop = stop }
-- setelah rejoin: lanjut hanya kalau sebelumnya memang jalan (E.safe tetap menunggu pabrik termuat)
if type(G.BC_RESUME) == "table" and G.BC_RESUME["order.lua"] then
  G.BC_RESUME["order.lua"] = nil
  if state.auto then running = true end
end
task.spawn(function()
  while current() and gui.Parent do
    local ok, err = pcall(function()
      startBtn.Text = running and "Berhenti" or "Mulai memesan"
      startBtn.BackgroundColor3 = running and C.stop or C.go
      for name, pg in pairs(pages) do
        pg.Visible = name == activeCat
        catBtns[name].BackgroundColor3 = name == activeCat and C.sel or C.btn
      end
      frame.Visible, tab.Visible = V.visible, not V.visible and not UIS.KeyboardEnabled
      readDepth()
      statsLbl.Text = V.stats
      for _, r in ipairs(rows) do
        readBox(r)
        local d = r.category == activeCat and V.rows[r.id]
        if d then
          local t = state.targets[r.id] or 0
          r.stock.Text, r.queue.Text = commas(d.have), commas(d.queued)
          r.stock.TextColor3 = t > 0 and d.have >= t and C.ok or C.text
          r.queue.TextColor3 = t > 0 and d.have < t and d.have + d.queued >= t and C.gold or C.dim
          r.name.TextColor3 = d.blocked and C.bad or C.text
        end
      end
      if os.clock() - st.msgAt > 10 then st.msg = "" end
      statusLbl.Text = st.status .. (st.msg ~= "" and ("\n" .. st.msg) or "")
    end)
    if not ok then statusLbl.Text = "Error panel: " .. tostring(err) end
    task.wait(0.2)
  end
end)
end
local ok, err = xpcall(main, function(e) return tostring(e) .. string.char(10) .. debug.traceback() end)
if not ok then
  LOAD.step("ERROR " .. tostring(err))
  warn("[Auto Order]", err)
  LOAD.notify("Gagal: " .. tostring(err):sub(1, 180))
end
