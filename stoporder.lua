-- Build and Conquer: STOP ORDER industri. INTERNAL (Potassium).
-- Daftar semua pesanan produksi yang sedang jalan di pabrik milikmu (atribut ActiveFactoryOrder), dikelompokkan per
-- produk. Centang produk lalu STOP DIPILIH, atau STOP SEMUA (klik 2x). HIDUPKAN LAGI = jalankan lagi yang dihentikan. Stop = sama dengan tombol "Stop order" di
-- jendela pabrik: FactoryRemotes.FactoryAction("SetOrder", pabrik, ""). Pesanan bisa dijalankan lagi dari game.
-- Thread tombol Potassium tidak boleh menyentuh panel: tombol hanya menulis permintaan, thread utama yang bekerja.
if game.GameId ~= 10757247806 and game.PlaceId ~= 128932993700586 then return end
local G = (getgenv and getgenv()) or _G
if G.BC_STOPORDER then pcall(G.BC_STOPORDER.stop) G.BC_STOPORDER = nil end
local GUI_PARENT = (gethui and gethui()) or game:GetService("CoreGui")
local RUN_ID = ("%04x"):format(math.random(0, 0xffff))
G.BCStopOrderRun = RUN_ID
for _, old in ipairs(GUI_PARENT:GetChildren()) do
  if old.Name == "BCStopOrder" then old:Destroy() end
end
if not game:IsLoaded() then game.Loaded:Wait() end
local UIS = game:GetService("UserInputService")
local RS = game:GetService("ReplicatedStorage")
local lp = game:GetService("Players").LocalPlayer

local K = {
  SEND_GAP = 0.12,     -- detik antar-pabrik saat menghentikan
  CONFIRM = 5,         -- detik untuk klik kedua STOP SEMUA
  SCAN_EVERY = 3,      -- detik antar-scan daftar
  ROWS = 9,            -- baris produk yang terlihat
}
local alive, conns = true, {}
local function current() return alive and G.BCStopOrderRun == RUN_ID end
local V = { visible = true, msg = "Memindai pabrik...", rescan = true, stopPicked = false, stopAll = false,
  confirmAt = -math.huge, page = 0, busy = false }
local groups = {}        -- { id, name, list = {pabrik...} } urut nama
local picked = {}        -- order id -> true

-- ===== panel =====
local C = { bg = Color3.fromRGB(22, 24, 30), card = Color3.fromRGB(32, 35, 44), text = Color3.fromRGB(225, 228, 235),
  dim = Color3.fromRGB(150, 155, 165), btn = Color3.fromRGB(55, 60, 75), go = Color3.fromRGB(40, 150, 80),
  stop = Color3.fromRGB(170, 60, 60), bad = Color3.fromRGB(255, 110, 110), ok = Color3.fromRGB(120, 220, 140) }
local W, ROW_H = 340, 30
local LIST_Y = 36
local H = LIST_Y + K.ROWS * ROW_H + 166
local gui = Instance.new("ScreenGui")
gui.Name, gui.ResetOnSpawn, gui.DisplayOrder = "BCStopOrder", false, 69
local frame = Instance.new("Frame")
frame.Size, frame.Position = UDim2.fromOffset(W, H), UDim2.new(0.5, 40, 0.5, -H / 2)
frame.BackgroundColor3, frame.BorderSizePixel, frame.Active, frame.Draggable = C.bg, 0, true, true
frame.Parent = gui
Instance.new("UICorner", frame).CornerRadius = UDim.new(0, 8)
local function make(class, props, parent)
  local o = Instance.new(class)
  for k, v in pairs(props) do o[k] = v end
  o.Parent = parent or frame
  if class ~= "TextLabel" then Instance.new("UICorner", o).CornerRadius = UDim.new(0, 6) end
  return o
end
local function label(x, y, w, h, size, color, font, text, parent)
  return make("TextLabel", { BackgroundTransparency = 1, Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h),
    Font = font, TextSize = size, TextColor3 = color, Text = text, TextWrapped = true,
    TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Center }, parent)
end
local function button(x, y, w, h, text, color, parent)
  return make("TextButton", { Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h), BackgroundColor3 = color or C.btn,
    BorderSizePixel = 0, Font = Enum.Font.GothamBold, TextSize = 12, TextColor3 = Color3.new(1, 1, 1), Text = text }, parent)
end
local function onClick(b, fn)
  local last = -1
  table.insert(conns, b.MouseButton1Click:Connect(function()
    if not current() or os.clock() - last < 0.3 then return end
    last = os.clock()
    fn()
  end))
end
label(12, 6, 220, 22, 14, C.text, Enum.Font.GothamBold, "Stop Order Industri (geser di sini)")
local hideBtn = button(W - 36, 6, 26, 22, "-")
onClick(hideBtn, function() V.visible = false end)
local rows = {}
for i = 1, K.ROWS do
  local card = make("Frame", { BackgroundColor3 = C.card, BorderSizePixel = 0, Position = UDim2.fromOffset(10, LIST_Y + (i - 1) * ROW_H),
    Size = UDim2.fromOffset(W - 20, ROW_H - 4) })
  local r = { card = card }
  r.check = button(6, 3, 20, 20, "", C.btn, card)
  r.name = label(34, 3, W - 20 - 40, 20, 12, C.text, Enum.Font.GothamMedium, "", card)
  onClick(r.check, function()
    local g = groups[V.page * K.ROWS + i]
    if g then picked[g.id] = not picked[g.id] or nil end
  end)
  rows[i] = r
end
local y = LIST_Y + K.ROWS * ROW_H + 4
local prevBtn = button(10, y, 60, 26, "<")
local pageLbl = label(78, y, 120, 26, 11, C.dim, Enum.Font.GothamMedium, "")
local allPick = button(W - 140, y, 60, 26, "PILIH")
local nextBtn = button(W - 70, y, 60, 26, ">")
onClick(prevBtn, function() V.page = math.max(V.page - 1, 0) end)
onClick(nextBtn, function() V.page = V.page + 1 end)
onClick(allPick, function()
  local any = next(picked) ~= nil
  picked = {}
  if not any then for _, g in ipairs(groups) do picked[g.id] = true end end
end)
y = y + 32
local scanBtn = button(10, y, 96, 30, "SEGARKAN")
local pickBtn = button(112, y, 104, 30, "STOP DIPILIH", C.stop)
local allBtn = button(222, y, W - 232, 30, "STOP SEMUA", C.stop)
onClick(scanBtn, function() V.rescan = true end)
onClick(pickBtn, function() V.stopPicked = true end)
onClick(allBtn, function()
  if os.clock() - V.confirmAt <= K.CONFIRM then V.stopAll, V.confirmAt = true, -math.huge
  else V.confirmAt = os.clock() end
end)
-- HIDUPKAN LAGI = jalankan lagi pesanan yang dihentikan lewat panel ini (disimpan di file, tetap ada sesudah rejoin)
local onBtn = button(10, y + 34, W - 20, 30, "HIDUPKAN LAGI", C.go)
onClick(onBtn, function() V.restart = true end)
local msgLbl = label(12, y + 68, W - 24, 52, 11, C.dim, Enum.Font.GothamMedium, "")
local tab = make("TextButton", { Position = UDim2.new(0.5, 50, 0, 8), Size = UDim2.fromOffset(80, 26), BackgroundColor3 = C.bg,
  BorderSizePixel = 0, Font = Enum.Font.GothamBold, TextSize = 12, TextColor3 = C.text, Text = "STOP ORD", Visible = false }, gui)
onClick(tab, function() V.visible = true end)
table.insert(conns, UIS.InputBegan:Connect(function(input, typing)
  if not typing and input.KeyCode == Enum.KeyCode.RightAlt and current() then V.visible = not V.visible end
end))
gui.Parent = GUI_PARENT

G.BC_STOPORDER = { stop = function()
  alive = false
  for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
  pcall(function() gui:Destroy() end)
end }

-- ===== game (sesudah panel jadi) =====
local Placed = workspace:WaitForChild("PlacedRoads")
local Action = RS:WaitForChild("FactoryRemotes"):WaitForChild("FactoryAction")
-- nama produk dari modul game, dibaca di thread sendiri (thread yang memanggil modul game tidak boleh menyentuh panel)
local names = {}
local function orderName(id) return names[id] or id end
local function loadNames(ids)
  task.spawn(function()
    local ok, Orders = pcall(function() return require(RS:WaitForChild("FactoryOrders", 5)) end)
    if not ok or type(Orders) ~= "table" or type(Orders.Get) ~= "function" then return end
    for _, id in ipairs(ids) do
      local okGet, o = pcall(Orders.Get, id)
      if okGet and type(o) == "table" then names[id] = tostring(o.outputName or o.name or id) end
    end
  end)
end

local function scan()
  local by = {}
  for _, m in ipairs(Placed:GetChildren()) do
    local id = m:GetAttribute("ActiveFactoryOrder")
    if type(id) == "string" and id ~= "" and m:GetAttribute("PlacementOwnerUserId") == lp.UserId then
      by[id] = by[id] or { id = id, name = orderName(id), list = {} }
      table.insert(by[id].list, m)
    end
  end
  local list, unknown = {}, {}
  for id, g in pairs(by) do
    list[#list + 1] = g
    if not names[id] then unknown[#unknown + 1] = id end
  end
  if #unknown > 0 then loadNames(unknown) end
  table.sort(list, function(a, b) return a.name < b.name end)
  groups = list
  for id in pairs(picked) do if not by[id] then picked[id] = nil end end
end

-- pabrik yang dihentikan panel: "x,z" (posisi dibulatkan) -> order id. Posisi dipakai karena model bisa dibuat ulang.
K.STOPPED_FILE = "bc_stoporder_stopped.txt"
local stopped = {}
pcall(function()
  for line in readfile(K.STOPPED_FILE):gmatch("[^\n]+") do
    local key, id = line:match("^(%-?%d+,%-?%d+)|(.+)$")
    if key then stopped[key] = id end
  end
end)
local function posKey(m)
  local ok, cf = pcall(m.GetPivot, m)
  if not ok then return nil end
  return ("%d,%d"):format(math.floor(cf.Position.X + 0.5), math.floor(cf.Position.Z + 0.5))
end
local function saveStopped()
  local lines = {}
  for key, id in pairs(stopped) do lines[#lines + 1] = key .. "|" .. id end
  pcall(writefile, K.STOPPED_FILE, table.concat(lines, "\n"))
end
local function stoppedCount() local n = 0 for _ in pairs(stopped) do n = n + 1 end return n end

local function restartAll()
  local sent, gone = 0, 0
  for _, m in ipairs(Placed:GetChildren()) do
    if not current() then return end
    local key = m:GetAttribute("PlacementOwnerUserId") == lp.UserId and posKey(m)
    local id = key and stopped[key]
    if id then
      if (m:GetAttribute("ActiveFactoryOrder") or "") == "" then
        pcall(Action.FireServer, Action, "SetOrder", m, id)
        sent = sent + 1
        V.msg = ("Menghidupkan %d pabrik..."):format(sent)
        msgLbl.Text = V.msg
        task.wait(K.SEND_GAP)
      end
    end
  end
  task.wait(1)
  local left = {}
  for _, m in ipairs(Placed:GetChildren()) do
    local key = m:GetAttribute("PlacementOwnerUserId") == lp.UserId and posKey(m)
    if key and stopped[key] and (m:GetAttribute("ActiveFactoryOrder") or "") == "" then left[key] = stopped[key] end
  end
  for key in pairs(stopped) do if not left[key] then gone = gone + 1 end end
  stopped = left
  saveStopped()
  local n = stoppedCount()
  V.msg = n == 0 and ("Selesai: %d pabrik jalan lagi."):format(gone)
    or ("%d jalan lagi, %d belum (bahan/uang kurang? ditolak server). Tekan lagi untuk mencoba ulang."):format(gone, n)
end

-- hentikan semua pabrik di grup yang diminta; dicek lagi dari atribut sesudahnya
local function stopGroups(list)
  local sent, total = 0, 0
  for _, g in ipairs(list) do total = total + #g.list end
  for _, g in ipairs(list) do
    for _, m in ipairs(g.list) do
      if not current() then return end
      if m.Parent and m:GetAttribute("ActiveFactoryOrder") == g.id then
        local key = posKey(m)
        if key then stopped[key] = g.id end
        pcall(Action.FireServer, Action, "SetOrder", m, "")
        sent = sent + 1
        V.msg = ("Menghentikan %d/%d pabrik..."):format(sent, total)
        msgLbl.Text = V.msg
        task.wait(K.SEND_GAP)
      end
    end
  end
  saveStopped()
  task.wait(1)
  local still = 0
  for _, g in ipairs(list) do
    for _, m in ipairs(g.list) do
      if m.Parent and m:GetAttribute("ActiveFactoryOrder") == g.id then still = still + 1 end
    end
  end
  V.msg = still == 0 and ("Selesai: %d pabrik dihentikan."):format(sent)
    or ("%d dikirim, %d masih jalan (ditolak server?). Tekan lagi untuk mencoba ulang."):format(sent, still)
end

task.spawn(function()
  local lastScan = -math.huge
  while current() and gui.Parent do
    local ok, err = pcall(function()
      if V.stopAll or V.stopPicked then
        scan()
        local list = {}
        for _, g in ipairs(groups) do if V.stopAll or picked[g.id] then list[#list + 1] = g end end
        V.stopAll, V.stopPicked = false, false
        if #list == 0 then V.msg = "Centang produk dulu (atau PILIH untuk semua)."
        else stopGroups(list) picked = {} end
        V.rescan = true
      end
      if V.restart then
        V.restart = false
        if stoppedCount() == 0 then V.msg = "Belum ada pabrik yang dihentikan lewat panel ini."
        else restartAll() end
        V.rescan = true
      end
      if V.rescan or os.clock() - lastScan > K.SCAN_EVERY then
        V.rescan, lastScan = false, os.clock()
        scan()
        if V.msg == "Memindai pabrik..." then V.msg = "Centang produk, lalu STOP DIPILIH. STOP SEMUA = klik 2x." end
      end
      frame.Visible, tab.Visible = V.visible, not V.visible and not UIS.KeyboardEnabled
      local pages = math.max(math.ceil(#groups / K.ROWS), 1)
      V.page = math.clamp(V.page, 0, pages - 1)
      local factories = 0
      for _, g in ipairs(groups) do factories = factories + #g.list end
      for i, r in ipairs(rows) do
        local g = groups[V.page * K.ROWS + i]
        r.card.Visible = g ~= nil
        if g then
          r.name.Text = ("%s  (%d pabrik)"):format(orderName(g.id), #g.list)
          r.check.Text = picked[g.id] and "X" or ""
          r.check.BackgroundColor3 = picked[g.id] and C.stop or C.btn
        end
      end
      pageLbl.Text = ("hal %d/%d, %d produk"):format(V.page + 1, pages, #groups)
      allPick.Text = next(picked) and "KOSONG" or "PILIH"
      local confirming = os.clock() - V.confirmAt <= K.CONFIRM
      allBtn.Text = confirming and "YAKIN? KLIK LAGI" or "STOP SEMUA"
      local ns = stoppedCount()
      onBtn.Text = ns > 0 and ("HIDUPKAN LAGI (%d pabrik)"):format(ns) or "HIDUPKAN LAGI"
      onBtn.BackgroundColor3 = ns > 0 and C.go or C.btn
      msgLbl.Text = (#groups == 0 and "Tidak ada pesanan produksi yang jalan. " or ("%d pabrik sedang produksi. "):format(factories))
        .. V.msg
    end)
    if not ok then msgLbl.Text = "Error: " .. tostring(err) end
    task.wait(0.2)
  end
end)
