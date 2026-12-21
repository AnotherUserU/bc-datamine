-- Build and Conquer: MAIN. Menu untuk memilih script mana yang dimuat. INTERNAL (Potassium).
-- Tiap script bisa dimuat / dihentikan sendiri, atau dicentang lalu MUAT YANG DIPILIH. Pilihan disimpan.
-- Thread tombol di Potassium kehilangan izin menyentuh panel, dan script yang dimuat dari thread itu ikut gagal. Jadi
-- tombol hanya menulis permintaan; pemuatan dilakukan thread utama, tiap script di thread-nya sendiri.
if game.GameId ~= 10757247806 and game.PlaceId ~= 128932993700586 then return end
local G = (getgenv and getgenv()) or _G
if G.BC_MAIN then pcall(G.BC_MAIN.stop) G.BC_MAIN = nil end
local GUI_PARENT = (gethui and gethui()) or game:GetService("CoreGui")
local RUN_ID = ("%04x"):format(math.random(0, 0xffff))
G.BCMainRun = RUN_ID
for _, old in ipairs(GUI_PARENT:GetChildren()) do
  if old.Name == "BCMain" then old:Destroy() end
end
if not game:IsLoaded() then game.Loaded:Wait() end
local UIS = game:GetService("UserInputService")

local K = {
  -- versi script yang dimuat (commit), supaya tidak kena cache 5 menit GitHub. "main" = selalu yang terbaru.
  REF = "main",
  BASE = "https://raw.githubusercontent.com/AnotherUserU/bc-datamine/",
  PICK_FILE = "bc_main_pick.txt",
  TIMEOUT = 25,            -- detik sampai script dianggap gagal muncul
}
local SCRIPTS = {
  { file = "mainscript.lua", key = "BC_HUB", name = "Main Script", info = "ESP, rudal, shuffle, log" },
  { file = "advance_attack.lua", key = "BC_ATTACK", name = "Advance Attack", info = "serangan drone & rudal bergelombang" },
  { file = "automatic_building.lua", key = "BC_BPBUILD", name = "Automatic Building", info = "bangun kota dari blueprint" },
  { file = "order.lua", key = "BC_ORDER", name = "Auto Order", info = "produksi sampai stok + antrean = target" },
  { file = "stoporder.lua", key = "BC_STOPORDER", name = "Stop Order Industri", info = "hentikan produksi pabrik: pilih / semua" },
  { file = "osprey.lua", key = "BC_OSPREY", name = "Auto Capture (Osprey)", info = "kirim pasukan merebut zona" },
}
local alive, conns = true, {}
local function current() return alive and G.BCMainRun == RUN_ID end
local V = { visible = true, msg = "Klik Muat, atau centang beberapa script lalu Muat yang dicentang.", loadAll = false, save = false }
pcall(function()
  local saved = readfile(K.PICK_FILE)
  for _, s in ipairs(SCRIPTS) do s.pick = saved:find(s.file, 1, true) ~= nil end
end)
local function savePicks()
  local list = {}
  for _, s in ipairs(SCRIPTS) do if s.pick then list[#list + 1] = s.file end end
  local ok, err = pcall(writefile, K.PICK_FILE, table.concat(list, "\n"))
  if not ok then V.msg = "Pilihan tidak tersimpan: " .. tostring(err) end
end
local function loaded(s) return G[s.key] ~= nil end

-- dipanggil dari thread utama saja
local function load(s)
  if s.busy or loaded(s) then return end
  s.busy, s.err, s.at = true, nil, os.clock()
  task.spawn(function()
    local ok, src = pcall(game.HttpGet, game, K.BASE .. K.REF .. "/" .. s.file)
    local f, err
    if ok then f, err = loadstring(src) end
    if not f then
      s.busy, s.err = false, ok and ("rusak: " .. tostring(err)) or "gagal mengunduh"
      return
    end
    local okRun, errRun = pcall(f)
    s.busy = false
    if not okRun then s.err = tostring(errRun)
    elseif not loaded(s) then s.err = "tidak muncul, coba lagi" end
  end)
end
local function unload(s)
  local obj = G[s.key]
  if not obj then return end
  G[s.key] = nil
  if type(G.BC_RELOAD) == "table" then G.BC_RELOAD[s.file] = nil end   -- jangan dimuat lagi setelah rejoin
  local ok, err = pcall(obj.stop)
  s.err = not ok and ("gagal dihentikan: " .. tostring(err)) or nil
end

-- ===== panel =====
local C = { bg = Color3.fromRGB(12, 24, 34), card = Color3.fromRGB(22, 39, 52), text = Color3.fromRGB(236, 244, 248),
  dim = Color3.fromRGB(164, 185, 199), btn = Color3.fromRGB(38, 59, 76), go = Color3.fromRGB(14, 107, 148),
  stop = Color3.fromRGB(164, 54, 48), bad = Color3.fromRGB(255, 110, 110), ok = Color3.fromRGB(112, 200, 240), on = Color3.fromRGB(16, 74, 104), sel = Color3.fromRGB(72, 108, 134) }
local W, H = 380, 40 + #SCRIPTS * 60 + 120
local gui = Instance.new("ScreenGui")
gui.Name, gui.ResetOnSpawn, gui.DisplayOrder = "BCMain", false, 70
local frame = Instance.new("Frame")
frame.Size, frame.Position = UDim2.fromOffset(W, H), UDim2.new(0.5, -W / 2, 0.5, -H / 2)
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
label(12, 6, 180, 22, 14, C.text, Enum.Font.GothamBold, "BC Main")
local hideBtn = button(W - 36, 6, 26, 22, "-")
onClick(hideBtn, function() V.visible = false end)
for i, s in ipairs(SCRIPTS) do
  local card = make("Frame", { BackgroundColor3 = C.card, BorderSizePixel = 0, Position = UDim2.fromOffset(10, 36 + (i - 1) * 60),
    Size = UDim2.fromOffset(W - 20, 54) })
  s.check = button(10, 14, 26, 26, "", C.btn, card)
  label(46, 6, W - 170, 20, 14, C.text, Enum.Font.GothamBold, s.name, card)
  s.label = label(46, 26, W - 170, 22, 12, C.dim, Enum.Font.GothamMedium, s.info, card)
  s.run = button(W - 20 - 98, 12, 88, 30, "Muat", C.go, card)
  onClick(s.check, function() s.pick = not s.pick V.save = true end)
  onClick(s.run, function() s.want = loaded(s) and "stop" or "load" end)
end
local allBtn = button(10, 36 + #SCRIPTS * 60 + 4, W - 20, 32, "Muat yang dicentang", C.go)
onClick(allBtn, function() V.loadAll = true end)
-- text size of every BC panel
local sizeY = 36 + #SCRIPTS * 60 + 44
local themeBtn = button(10, sizeY, 150, 30, "")
onClick(themeBtn, function() V.themeTo = G.BC_UI_THEME == "light" and "dark" or "light" end)
label(172, sizeY, 60, 30, 13, C.dim, Enum.Font.GothamMedium, "Ukuran")
local sizeLbl = label(W - 110, sizeY, 58, 30, 13, C.text, Enum.Font.GothamBold, "")
sizeLbl.TextXAlignment = Enum.TextXAlignment.Center
local function resize(step) V.scaleTo = math.clamp(math.floor((G.BC_UI_SCALE + step) * 20 + 0.5) / 20, 0.8, 2) end
onClick(button(W - 152, sizeY, 40, 30, "A-"), function() resize(-0.1) end)
onClick(button(W - 50, sizeY, 40, 30, "A+"), function() resize(0.1) end)
local msgLbl = label(12, 36 + #SCRIPTS * 60 + 80, W - 24, 36, 12, C.dim, Enum.Font.GothamMedium, "")
local tab = make("TextButton", { Position = UDim2.new(0.5, -40, 0, 8), Size = UDim2.fromOffset(80, 26), BackgroundColor3 = C.bg,
  BorderSizePixel = 0, Font = Enum.Font.GothamBold, TextSize = 12, TextColor3 = C.text, Text = "BC Main", Visible = false }, gui)
onClick(tab, function() V.visible = true end)
-- ===== tombol buka/tutup panel: dipilih user lewat tombol di judul, disimpan; default Alt =====
-- Reaksi saat tombol DILEPAS dan hanya kalau ditekan sendirian & singkat, supaya Alt+Tab, Alt+klik, atau tahan Alt
-- (dipakai game untuk kamera & multi-select) tidak ikut membuka/menutup panel. Teks tombol diubah dari loop sendiri.
K.hideKey = { file = "bc_key_main.txt", name = "LeftAlt", listening = false, blocked = {}, msgUntil = 0, TAP = 0.6 }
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

G.BC_MAIN = { stop = function()
  alive = false
  for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
  pcall(function() gui:Destroy() end)
end }

task.spawn(function()
  while current() and gui.Parent do
    local ok, err = pcall(function()
      if V.save then V.save = false savePicks() end
      if V.loadAll then
        V.loadAll = false
        local n = 0
        for _, s in ipairs(SCRIPTS) do
          if s.pick and not loaded(s) and not s.busy then load(s) n = n + 1 end
        end
        V.msg = n > 0 and ("Memuat %d script..."):format(n) or "Centang script yang belum aktif dulu."
      end
      if V.scaleTo then
        G.BC_UI_SCALE, V.scaleTo = V.scaleTo, nil
        pcall(writefile, "bc_ui_scale.txt", tostring(G.BC_UI_SCALE))
      end
      if V.themeTo then
        G.BC_UI_THEME, V.themeTo = V.themeTo, nil
        pcall(writefile, "bc_ui_theme.txt", G.BC_UI_THEME)
      end
      themeBtn.Text = G.BC_UI_THEME == "light" and "Tema: terang" or "Tema: gelap"
      sizeLbl.Text = ("%d%%"):format(G.BC_UI_SCALE * 100 + 0.5)
      frame.Visible, tab.Visible = V.visible, not V.visible and not UIS.KeyboardEnabled
      local active = 0
      for _, s in ipairs(SCRIPTS) do
        if s.want == "load" then load(s) elseif s.want == "stop" then unload(s) end
        s.want = nil
        local on = loaded(s)
        if on then active = active + 1 s.err = nil end
        if s.busy and not on and os.clock() - s.at > K.TIMEOUT then s.err = "lama sekali, cek koneksi" end
        s.check.Text = s.pick and "X" or ""
        s.check.BackgroundColor3 = s.pick and C.on or C.btn
        s.run.Text = on and "Hentikan" or s.busy and "Memuat" or "Muat"
        s.run.BackgroundColor3 = on and C.stop or s.busy and C.btn or C.go
        s.label.Text = s.err and s.err:sub(1, 80) or on and "Aktif" or s.info
        s.label.TextColor3 = s.err and C.bad or on and C.ok or C.dim
      end
      if active > 0 and V.msg:find("Memuat") then
        local busy = false
        for _, s in ipairs(SCRIPTS) do busy = busy or s.busy end
        if not busy then V.msg = "Selesai. Menu ini bisa disembunyikan." end
      end
      msgLbl.Text = ("%d script aktif. %s"):format(active, V.msg)
    end)
    if not ok then msgLbl.Text = "Error: " .. tostring(err) end
    task.wait(0.2)
  end
end)
