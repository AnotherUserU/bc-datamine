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
  { file = "osprey.lua", key = "BC_OSPREY", name = "Auto Capture (Osprey)", info = "pilih pasukan tiap helipad dan zona tujuan" },
}
local alive, conns = true, {}
local function current() return alive and G.BCMainRun == RUN_ID end
local V = { visible = true, msg = "Pilih script, lalu klik MUAT.", loadAll = false, save = false }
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
local C = { bg = Color3.fromRGB(22, 24, 30), card = Color3.fromRGB(32, 35, 44), text = Color3.fromRGB(225, 228, 235),
  dim = Color3.fromRGB(150, 155, 165), btn = Color3.fromRGB(55, 60, 75), go = Color3.fromRGB(40, 150, 80),
  stop = Color3.fromRGB(170, 60, 60), bad = Color3.fromRGB(255, 110, 110), ok = Color3.fromRGB(120, 220, 140) }
local W, H = 340, 36 + #SCRIPTS * 60 + 80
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
label(12, 6, 180, 22, 14, C.text, Enum.Font.GothamBold, "BC Main (geser di sini)")
local hideBtn = button(W - 36, 6, 26, 22, "-")
onClick(hideBtn, function() V.visible = false end)
for i, s in ipairs(SCRIPTS) do
  local card = make("Frame", { BackgroundColor3 = C.card, BorderSizePixel = 0, Position = UDim2.fromOffset(10, 36 + (i - 1) * 60),
    Size = UDim2.fromOffset(W - 20, 54) })
  s.check = button(10, 14, 26, 26, "", C.btn, card)
  label(46, 6, 180, 20, 13, C.text, Enum.Font.GothamBold, s.name, card)
  s.label = label(46, 26, 180, 24, 10, C.dim, Enum.Font.GothamMedium, s.info, card)
  s.run = button(W - 20 - 88, 12, 78, 30, "MUAT", C.go, card)
  onClick(s.check, function() s.pick = not s.pick V.save = true end)
  onClick(s.run, function() s.want = loaded(s) and "stop" or "load" end)
end
local allBtn = button(10, 36 + #SCRIPTS * 60 + 4, W - 20, 32, "MUAT YANG DIPILIH", C.go)
onClick(allBtn, function() V.loadAll = true end)
local msgLbl = label(12, 36 + #SCRIPTS * 60 + 40, W - 24, 34, 11, C.dim, Enum.Font.GothamMedium, "")
local tab = make("TextButton", { Position = UDim2.new(0.5, -40, 0, 8), Size = UDim2.fromOffset(80, 26), BackgroundColor3 = C.bg,
  BorderSizePixel = 0, Font = Enum.Font.GothamBold, TextSize = 12, TextColor3 = C.text, Text = "MAIN", Visible = false }, gui)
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
K.hideKey.button.TextSize, K.hideKey.button.TextTruncate = 10, Enum.TextTruncate.AtEnd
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
      frame.Visible, tab.Visible = V.visible, not V.visible and not UIS.KeyboardEnabled
      local active = 0
      for _, s in ipairs(SCRIPTS) do
        if s.want == "load" then load(s) elseif s.want == "stop" then unload(s) end
        s.want = nil
        local on = loaded(s)
        if on then active = active + 1 s.err = nil end
        if s.busy and not on and os.clock() - s.at > K.TIMEOUT then s.err = "lama sekali, cek koneksi" end
        s.check.Text = s.pick and "X" or ""
        s.check.BackgroundColor3 = s.pick and C.go or C.btn
        s.run.Text = on and "HENTIKAN" or s.busy and "MEMUAT" or "MUAT"
        s.run.BackgroundColor3 = on and C.stop or s.busy and C.btn or C.go
        s.label.Text = s.err and s.err:sub(1, 80) or on and "AKTIF" or s.info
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
