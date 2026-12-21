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
local C = { bg = Color3.fromRGB(12, 24, 34), card = Color3.fromRGB(22, 39, 52), text = Color3.fromRGB(236, 244, 248),
  dim = Color3.fromRGB(164, 185, 199), btn = Color3.fromRGB(38, 59, 76), go = Color3.fromRGB(14, 107, 148),
  stop = Color3.fromRGB(164, 54, 48), bad = Color3.fromRGB(255, 110, 110), ok = Color3.fromRGB(112, 200, 240), on = Color3.fromRGB(16, 74, 104), sel = Color3.fromRGB(72, 108, 134) }
local W, ROW_H = 360, 30
local LIST_Y = 36
local H = LIST_Y + K.ROWS * ROW_H + 200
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
label(12, 6, 220, 22, 14, C.text, Enum.Font.GothamBold, "Stop Order Industri")
local hideBtn = button(W - 36, 6, 26, 22, "-")
onClick(hideBtn, function() V.visible = false end)
local rows = {}
for i = 1, K.ROWS do
  local card = make("Frame", { BackgroundColor3 = C.card, BorderSizePixel = 0, Position = UDim2.fromOffset(10, LIST_Y + (i - 1) * ROW_H),
    Size = UDim2.fromOffset(W - 20, ROW_H - 4) })
  local r = { card = card }
  r.check = button(6, 3, 20, 20, "", C.btn, card)
  r.name = label(34, 3, W - 20 - 40, 20, 13, C.text, Enum.Font.GothamMedium, "", card)
  onClick(r.check, function()
    local g = groups[V.page * K.ROWS + i]
    if g then picked[g.id] = not picked[g.id] or nil end
  end)
  rows[i] = r
end
local y = LIST_Y + K.ROWS * ROW_H + 4
local prevBtn = button(10, y, 60, 26, "<")
local pageLbl = label(78, y, 120, 26, 11, C.dim, Enum.Font.GothamMedium, "")
local allPick = button(W - 140, y, 60, 26, "Semua")
local nextBtn = button(W - 70, y, 60, 26, ">")
onClick(prevBtn, function() V.page = math.max(V.page - 1, 0) end)
onClick(nextBtn, function() V.page = V.page + 1 end)
onClick(allPick, function()
  local any = next(picked) ~= nil
  picked = {}
  if not any then for _, g in ipairs(groups) do picked[g.id] = true end end
end)
y = y + 32
local scanBtn = button(10, y, 96, 30, "Segarkan")
local pickBtn = button(112, y, 104, 30, "Stop pilihan", C.stop)
local allBtn = button(222, y, W - 232, 30, "Stop semua", C.stop)
onClick(scanBtn, function() V.rescan = true end)
onClick(pickBtn, function() V.stopPicked = true end)
onClick(allBtn, function()
  if os.clock() - V.confirmAt <= K.CONFIRM then V.stopAll, V.confirmAt = true, -math.huge
  else V.confirmAt = os.clock() end
end)
-- HIDUPKAN LAGI = jalankan lagi pesanan yang dihentikan lewat panel ini (disimpan di file, tetap ada sesudah rejoin)
local onBtn = button(10, y + 34, W - 20, 30, "Hidupkan lagi", C.go)
onClick(onBtn, function() V.restart = true end)
-- UPGRADE SEMUA = the game's Upgrade buttons for every industry of yours, level by level until maxed or out of money
local upBtn = button(10, y + 68, W - 20, 30, "Upgrade semua industri", C.btn)
onClick(upBtn, function() if V.upBusy then V.upStop = true else V.upgrade = true end end)
local msgLbl = label(12, y + 102, W - 24, 52, 11, C.dim, Enum.Font.GothamMedium, "")
local tab = make("TextButton", { Position = UDim2.new(0.5, 50, 0, 8), Size = UDim2.fromOffset(80, 26), BackgroundColor3 = C.bg,
  BorderSizePixel = 0, Font = Enum.Font.GothamBold, TextSize = 12, TextColor3 = C.text, Text = "Stop order", Visible = false }, gui)
onClick(tab, function() V.visible = true end)
table.insert(conns, UIS.InputBegan:Connect(function(input, typing)
  if not typing and input.KeyCode == Enum.KeyCode.RightAlt and current() then V.visible = not V.visible end
end))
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

-- UPGRADE SEMUA (own thread: it requires game modules and never touches the panel; the panel shows V.msg)
--   factories / refineries / Oil Pump / Lumber Mill: FactoryAction("Upgrade", building, "") per building
--     (IndustryUpgrades: attribute IndustryUpgradeLevel, max 5)
--   mines and Steelworks: MineRemotes.UpgradeAllIndustry(one building) = every building of that kind one level
--     (paced 2.5 s like the game's "Upgrade all")
local function upgradeAll()
  V.upBusy, V.upStop = true, false
  local ok, err = pcall(function()
    local okFO, FO = pcall(function() return require(RS:WaitForChild("FactoryOrders", 5)) end)
    local factoryT = { SmallRefinery = true, MediumRefinery = true, Oilpump = true, ["Lumber Mill"] = true }
    if okFO and type(FO) == "table" and type(FO.Templates) == "table" then
      for t in pairs(FO.Templates) do factoryT[t] = true end
    end
    local mineAll = RS:WaitForChild("MineRemotes"):WaitForChild("UpgradeAllIndustry")
    local sent, rounds, stalled = 0, 0, false
    local function levels()
      local n = 0
      for _, m in ipairs(Placed:GetChildren()) do
        if m:GetAttribute("PlacementOwnerUserId") == lp.UserId then
          n += (tonumber(m:GetAttribute("IndustryUpgradeLevel")) or 0) + (tonumber(m:GetAttribute("MineUpgradeLevel")) or 0)
            + (tonumber(m:GetAttribute("SteelUpgradeLevel")) or 0)
        end
      end
      return n
    end
    for round = 1, 6 do
      local before = levels()
      rounds = round
      local any = false
      local byMine = {}
      for _, m in ipairs(Placed:GetChildren()) do
        if V.upStop or not current() then break end
        local t = m:GetAttribute("RoadTemplateName")
        if t and m:GetAttribute("PlacementOwnerUserId") == lp.UserId and m:GetAttribute("UnderConstruction") ~= true
          and m:GetAttribute("Destroyed") ~= true then
          if factoryT[t] and (tonumber(m:GetAttribute("IndustryUpgradeLevel")) or 0) < 5 then
            pcall(Action.FireServer, Action, "Upgrade", m, "")
            sent, any = sent + 1, true
            V.msg = ("Upgrade putaran %d: %d perintah dikirim..."):format(round, sent)
            task.wait(0.25)
          elseif t == "SteelMill" or (m:GetAttribute("MineUpgradeLevel") ~= nil
            and (tonumber(m:GetAttribute("MineUpgradeLevel")) or 0) < math.max(tonumber(m:GetAttribute("MineMaxUpgradeLevel")) or 5, 1)) then
            byMine[t] = byMine[t] or m
          end
        end
      end
      for t, m in pairs(byMine) do
        if V.upStop or not current() then break end
        pcall(mineAll.FireServer, mineAll, m)
        sent, any = sent + 1, true
        V.msg = ("Upgrade putaran %d: %s (semua sejenis)..."):format(round, t)
        task.wait(2.6)
      end
      if not any or V.upStop then break end
      task.wait(2)
      if levels() <= before then stalled = true break end   -- nothing went up: out of money (or all at max)
    end
    V.msg = V.upStop and ("Upgrade dihentikan (%d perintah)."):format(sent)
      or stalled and ("Upgrade berhenti: tidak ada level yang naik di putaran %d (uang kurang?). %d perintah."):format(rounds, sent)
      or ("Upgrade selesai: %d perintah dalam %d putaran (sisanya sudah maks atau uang kurang)."):format(sent, rounds)
  end)
  if not ok then V.msg = "Upgrade error: " .. tostring(err) end
  V.upBusy, V.upStop = false, false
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
        if #list == 0 then V.msg = "Centang produk dulu, atau klik Semua."
        else stopGroups(list) picked = {} end
        V.rescan = true
      end
      if V.upgrade then
        V.upgrade = false
        if not V.upBusy then task.spawn(upgradeAll) end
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
        if V.msg == "Memindai pabrik..." then V.msg = "Centang produk, lalu Stop pilihan. Stop semua perlu klik 2x." end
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
      allPick.Text = next(picked) and "Kosong" or "Semua"
      local confirming = os.clock() - V.confirmAt <= K.CONFIRM
      allBtn.Text = confirming and "Yakin? Klik lagi" or "Stop semua"
      upBtn.Text = V.upBusy and "Upgrade berjalan, klik untuk berhenti" or "Upgrade semua industri"
      local ns = stoppedCount()
      onBtn.Text = ns > 0 and ("Hidupkan lagi %d pabrik"):format(ns) or "Hidupkan lagi"
      onBtn.BackgroundColor3 = ns > 0 and C.go or C.btn
      msgLbl.Text = (#groups == 0 and "Tidak ada pesanan produksi yang jalan. " or ("%d pabrik sedang produksi. "):format(factories))
        .. V.msg
    end)
    if not ok then msgLbl.Text = "Error: " .. tostring(err) end
    task.wait(0.2)
  end
end)
