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
  { file = "mainscript.lua", key = "BC_HUB", name = "Main Script", info = "Map labels, missile marking, shuffle, logs" },
  { file = "advance_attack.lua", key = "BC_ATTACK", name = "Advance Attack", info = "Drone and missile waves on one enemy" },
  { file = "automatic_building.lua", key = "BC_BPBUILD", name = "Automatic Building", info = "Builds a city from a blueprint" },
  { file = "order.lua", key = "BC_ORDER", name = "Auto Order", info = "Keeps weapons at the number you want" },
  { file = "stoporder.lua", key = "BC_STOPORDER", name = "Factories", info = "Stop, resume or upgrade your industry" },
  { file = "osprey.lua", key = "BC_OSPREY", name = "Osprey Capture", info = "Flies troops to zones and takes them" },
  { file = "rencana.lua", key = "BC_RENCANA", name = "City Plan", info = "Builds the island plan stage by stage" },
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
  if not ok then V.msg = "Not saved: " .. tostring(err) end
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
      s.busy, s.err = false, ok and ("The file is broken: " .. tostring(err)) or "Download failed"
      return
    end
    local okRun, errRun = pcall(f)
    s.busy = false
    if not okRun then s.err = tostring(errRun)
    elseif not loaded(s) then s.err = "Did not start, try again" end
  end)
end
local function unload(s)
  local obj = G[s.key]
  if not obj then return end
  G[s.key] = nil
  if type(G.BC_RELOAD) == "table" then G.BC_RELOAD[s.file] = nil end   -- jangan dimuat lagi setelah rejoin
  local ok, err = pcall(obj.stop)
  s.err = not ok and ("Did not stop: " .. tostring(err)) or nil
end

-- ===== BC UI KIT (same block in every BC script; source tools/bc/ui/v3/kit.lua) =====
-- Declarative panel: controls are described once with get / click functions, the panel thread redraws them. Potassium: a
-- thread that called game modules, and every event thread, may not touch GUI, so clicks only change values.
-- Theme and text size are shared by all panels: G.BC_UI_THEME ("dark" / "light"), G.BC_UI_ZOOM (set in BC Main).
local UI = (function()
  local U = {}
  local rgb, V2 = Color3.fromRGB, Vector2.new
  local UISvc = game:GetService("UserInputService")
  local PAL = {
    dark = { bg = rgb(11, 23, 33), card = rgb(20, 37, 50), field = rgb(33, 55, 72), line = rgb(38, 60, 77), text = rgb(238, 245, 249),
      soft = rgb(182, 201, 214), meta = rgb(146, 169, 184), accent = rgb(22, 118, 164), onAccent = rgb(255, 255, 255), sel = rgb(24, 74, 101),
      link = rgb(124, 208, 247), danger = rgb(176, 58, 50), track = rgb(70, 97, 117), knob = rgb(255, 255, 255), bad = rgb(255, 146, 136) },
    light = { bg = rgb(240, 246, 250), card = rgb(255, 255, 255), field = rgb(222, 234, 242), line = rgb(214, 227, 236), text = rgb(10, 32, 46),
      soft = rgb(50, 74, 90), meta = rgb(82, 104, 119), accent = rgb(14, 107, 148), onAccent = rgb(255, 255, 255), sel = rgb(196, 225, 241),
      link = rgb(8, 90, 130), danger = rgb(176, 52, 44), track = rgb(150, 173, 188), knob = rgb(255, 255, 255), bad = rgb(180, 38, 32) },
  }
  U.colors = PAL.dark
  local REG, BOLD, CODE = Enum.Font.GothamMedium, Enum.Font.GothamBold, Enum.Font.Code
  if G.BC_UI_THEME == nil then
    local ok, t = pcall(readfile, "bc_ui_theme.txt")
    G.BC_UI_THEME = ok and t == "light" and "light" or "dark"
  end
  if type(G.BC_UI_ZOOM) ~= "number" then
    local ok, t = pcall(readfile, "bc_ui_zoom.txt")
    G.BC_UI_ZOOM = math.clamp(ok and tonumber(t) or 1, 0.7, 1.6)
  end
  -- ----- properties: written only when they change; colours are names from the palette -----
  local painted, cache = {}, {}
  local function put(o, prop, v)
    local c = cache[o]
    if not c then c = {} cache[o] = c end
    if c[prop] ~= v then c[prop] = v o[prop] = v end
  end
  local function paint(o, prop, name)
    local p = painted[o]
    if not p then p = {} painted[o] = p end
    if p[prop] ~= name then p[prop] = name o[prop] = U.colors[name] end
  end
  U.put, U.paint = put, paint
  local function place(o, x, y, w, h)
    local c = cache[o]
    if not c then c = {} cache[o] = c end
    if c.x ~= x or c.y ~= y then c.x, c.y = x, y o.Position = UDim2.fromOffset(x, y) end
    if c.w ~= w or c.h ~= h then c.w, c.h = w, h o.Size = UDim2.fromOffset(w, h) end
  end
  U.place = place
  local function box(parent, color, radius)
    local f = Instance.new("Frame")
    f.BorderSizePixel = 0
    if color then paint(f, "BackgroundColor3", color) else f.BackgroundTransparency = 1 end
    f.Parent = parent
    if radius then local c = Instance.new("UICorner") c.CornerRadius = UDim.new(0, radius) c.Parent = f end
    return f
  end
  local function label(parent, size, color, bold, align)
    local l = Instance.new("TextLabel")
    l.BackgroundTransparency, l.Text = 1, ""
    l.Font, l.TextSize = bold and BOLD or REG, size
    l.TextXAlignment = Enum.TextXAlignment[align or "Left"]
    paint(l, "TextColor3", color)
    l.Parent = parent
    return l
  end
  local function press(parent, color, radius, onClick, conns)
    local b = Instance.new("TextButton")
    b.BorderSizePixel, b.Text, b.AutoButtonColor = 0, "", false
    if color then paint(b, "BackgroundColor3", color) else b.BackgroundTransparency = 1 end
    b.Parent = parent
    if radius then local c = Instance.new("UICorner") c.CornerRadius = UDim.new(0, radius) c.Parent = b end
    local last = -1
    table.insert(conns, b.MouseButton1Click:Connect(function()
      if os.clock() - last < 0.2 then return end
      last = os.clock()
      onClick()
    end))
    return b
  end
  U.box, U.label, U.press = box, label, press
  -- ----- text height -----
  local TextSvc = game:GetService("TextService")
  local heights, heightsN = {}, 0
  local function textHeight(text, size, width, font)
    if text == "" then return 0 end
    local key = size .. "|" .. math.floor(width) .. "|" .. text
    local h = heights[key]
    if not h then
      local ok, v = pcall(function() return TextSvc:GetTextSize(text, size, font or REG, V2(math.max(width, 20), 5000)).Y end)
      if not ok or type(v) ~= "number" then
        local n = 0
        for line in (text .. "\n"):gmatch("(.-)\n") do n += math.max(math.ceil(#line * size * 0.56 / width), 1) end
        v = n * size * 1.2
      end
      h = math.ceil(v) + 2
      heightsN += 1
      if heightsN > 600 then heights, heightsN = {}, 0 end   -- live texts change all the time: do not keep them forever
      heights[key] = h
    end
    return h
  end
  local function read(v) if type(v) == "function" then return v() end return v end

  -- ----- a Box is a column of controls. Every control: { root, height(width) -> h, draw(width) } -----
  local Box = {}
  Box.__index = Box
  local function newBox(root, win, pad, gap, lines) return setmetatable({ root = root, win = win, items = {}, pad = pad, gap = gap, lines = lines }, Box) end
  function Box:add(item)
    self.items[#self.items + 1] = item
    if self.lines then
      item.rule = box(item.root, "line")
      item.rule.ZIndex = 2
    end
    return item
  end
  function Box:layout(width)
    local y, shown = self.pad, 0
    for _, it in ipairs(self.items) do
      local on = it.when == nil or it.when() == true
      put(it.root, "Visible", on)
      if on then
        shown += 1
        if shown > 1 then y += (it.above or self.gap) end
        local h = it.height(width)
        place(it.root, 0, y, width, h)
        if it.rule then
          put(it.rule, "Visible", shown > 1)
          place(it.rule, 16, 0, width - 32, 1)
        end
        if it.draw then it.draw(width, h) end
        y += h
      end
    end
    return shown > 0 and y + self.pad or 0
  end
  -- a titled card
  function Box:section(title, o)
    o = o or {}
    local root = box(self.root)
    local head = label(root, 15, "text", true)
    local note = label(root, 13, "meta")
    note.TextWrapped, note.TextYAlignment = true, Enum.TextYAlignment.Top
    local card = box(root, "card", 10)
    local inner = newBox(card, self.win, 0, 0, true)
    local cardH = 0
    self:add({ root = root, when = o.when, above = 18, height = function(w)
      local top = title and 24 or 0
      local text = read(o.help) or ""
      local nh = textHeight(text, 13, w - 8)
      put(head, "Text", read(title) or "")
      place(head, 4, 0, w - 8, 20)
      put(note, "Text", text)
      place(note, 4, top, w - 8, nh)
      if nh > 0 then top += nh + 6 end
      cardH = inner:layout(w)
      place(card, 0, top, w, cardH)
      return top + cardH
    end })
    return inner
  end
  -- label + help on the left; returns what the right side needs
  local function rowText(root, o, rightW)
    local name, help = label(root, 16, "text"), label(root, 13, "meta")
    name.TextTruncate = Enum.TextTruncate.AtEnd
    help.TextWrapped, help.TextYAlignment = true, Enum.TextYAlignment.Top
    local function height(w)
      local t = read(o.help) or ""
      local hh = textHeight(t, 13, w - 32 - rightW)
      put(name, "Text", read(o.label) or "")
      put(help, "Text", t)
      local h = math.max(hh > 0 and 36 + hh + 8 or 46, 46)
      local x = o.dot and 38 or 16
      place(name, x, hh > 0 and 9 or 0, w - 16 - x - rightW, hh > 0 and 22 or h)
      place(help, x, 32, w - 16 - x - rightW, hh)
      return h
    end
    return height, name
  end
  function Box:toggle(o)
    local root = press(self.root, nil, nil, o.click, self.win.conns)
    local track = box(root, "track", 13)
    local knob = box(track, "knob", 10)
    local dot = o.dot and box(root, nil, 6) or nil
    if dot then dot.BackgroundTransparency = 0 dot.BackgroundColor3 = o.dot end
    local height, name = rowText(root, o, 62)
    return self:add({ root = root, when = o.when, height = height, draw = function(w, h)
      local on = o.get() == true
      place(track, w - 62, (h - 26) / 2, 46, 26)
      paint(track, "BackgroundColor3", on and "accent" or "track")
      place(knob, on and 23 or 3, 3, 20, 20)
      paint(name, "TextColor3", on and "text" or "soft")
      if dot then place(dot, 16, h / 2 - 6, 12, 12) end
    end })
  end
  function Box:value(o)   -- read-only line
    local root = box(self.root)
    local height = rowText(root, o, 170)
    local v = label(root, 16, "text", true, "Right")
    v.TextTruncate = Enum.TextTruncate.AtEnd
    return self:add({ root = root, when = o.when, height = height, draw = function(w, h)
      put(v, "Text", tostring(o.get()))
      place(v, w - 180, 0, 164, h)
    end })
  end
  local KINDS = { primary = { "accent", "onAccent" }, plain = { "field", "text" }, danger = { "danger", "onAccent" }, off = { "field", "meta" } }
  local function dressButton(b, kind)
    local k = KINDS[kind] or KINDS.plain
    paint(b, "BackgroundColor3", k[1])
    paint(b, "TextColor3", k[2])
  end
  function Box:action(o)   -- label + help, small button on the right
    local bw = o.width or 104
    local root = box(self.root)
    local height = rowText(root, o, bw + 12)
    local b = press(root, "field", 8, o.click, self.win.conns)
    b.Font, b.TextSize = BOLD, 14
    return self:add({ root = root, when = o.when, height = height, draw = function(w, h)
      put(b, "Text", read(o.text))
      dressButton(b, read(o.kind) or "plain")
      place(b, w - bw - 12, (h - 34) / 2, bw, 34)
    end })
  end
  function Box:buttons(list, o)   -- a row of equal buttons
    o = o or {}
    local root, bs = box(self.root), {}
    for i, d in ipairs(list) do
      bs[i] = press(root, "field", 8, d.click, self.win.conns)
      bs[i].Font, bs[i].TextSize = BOLD, o.big and 17 or 14
      bs[i].TextTruncate = Enum.TextTruncate.AtEnd
    end
    local side, bh = self.lines and 12 or 0, o.big and 46 or 36
    return self:add({ root = root, when = o.when, height = function() return bh + side * 2 end, draw = function(w)
      local shown = {}
      for i, d in ipairs(list) do
        local on = d.when == nil or d.when() == true
        put(bs[i], "Visible", on)
        if on then shown[#shown + 1] = i end
      end
      local each = (w - side * 2 - (#shown - 1) * 8) / math.max(#shown, 1)
      for n, i in ipairs(shown) do
        put(bs[i], "Text", read(list[i].text))
        dressButton(bs[i], read(list[i].kind) or "plain")
        place(bs[i], side + (n - 1) * (each + 8), side, each, bh)
      end
    end })
  end
  function Box:choice(o)   -- one of several: options = { { key, text }, ... }
    local root = box(self.root)
    local name, help = label(root, 16, "text"), label(root, 13, "meta")
    help.TextWrapped, help.TextYAlignment = true, Enum.TextYAlignment.Top
    local tray, bs = box(root, "field", 8), {}
    for i, op in ipairs(o.options) do
      bs[i] = press(tray, "field", 6, function() o.pick(op[1]) end, self.win.conns)
      bs[i].Font, bs[i].TextSize = REG, 14
      bs[i].TextTruncate = Enum.TextTruncate.AtEnd
    end
    local cols = o.cols or #o.options
    local rowsN = math.ceil(#o.options / cols)
    local side = self.lines and 16 or 0
    local top = 0
    return self:add({ root = root, when = o.when, height = function(w)
      local t = read(o.help) or ""
      local hh = textHeight(t, 13, w - side * 2)
      put(name, "Text", read(o.label) or "")
      put(help, "Text", t)
      top = side > 0 and 10 or 0
      if o.label then place(name, side, top, w - side * 2, 22) top += 26 end
      if hh > 0 then place(help, side, top, w - side * 2, hh) top += hh + 6 end
      return top + rowsN * 34 + 6 + (side > 0 and 12 or 0)
    end, draw = function(w)
      local tw = w - side * 2
      place(tray, side, top, tw, rowsN * 34 + 6)
      local each, now = (tw - 6) / cols, o.get()
      for i, op in ipairs(o.options) do
        local on = op[1] == now
        put(bs[i], "Text", read(op[2]))
        put(bs[i], "Font", on and BOLD or REG)
        paint(bs[i], "BackgroundColor3", on and "accent" or "field")
        paint(bs[i], "TextColor3", on and "onAccent" or "soft")
        place(bs[i], 3 + ((i - 1) % cols) * each, 3 + math.floor((i - 1) / cols) * 34, each, 34)
      end
    end })
  end
  -- text the player types. set(text) may return the text to show instead. Read here (panel thread) once typing stops
  local function editor(parent, o)
    local t = Instance.new("TextBox")
    t.BorderSizePixel, t.ClearTextOnFocus, t.Text = 0, false, tostring(o.get and o.get() or "")
    t.Font, t.TextSize = o.lines and CODE or REG, 15
    t.PlaceholderText = o.placeholder or ""
    t.TextTruncate = o.lines and Enum.TextTruncate.None or Enum.TextTruncate.AtEnd
    paint(t, "BackgroundColor3", "field")
    paint(t, "TextColor3", "text")
    paint(t, "PlaceholderColor3", "meta")
    t.Parent = parent
    local c = Instance.new("UICorner") c.CornerRadius = UDim.new(0, 8) c.Parent = t
    local p = Instance.new("UIPadding")
    p.PaddingLeft, p.PaddingRight = UDim.new(0, 10), UDim.new(0, 10)
    if o.lines then p.PaddingTop, p.PaddingBottom = UDim.new(0, 8), UDim.new(0, 8) end
    p.Parent = t
    local last = t.Text
    return t, function()
      if t:IsFocused() then return end
      if t.Text ~= last then
        local shown = o.set(t.Text)
        if shown ~= nil then t.Text = tostring(shown) end
        last = t.Text
      elseif o.get then
        local v = tostring(o.get())
        if v ~= last and o.follow then t.Text, last = v, v end
      end
    end
  end
  function Box:field(o)
    local root, fw = box(self.root), o.width or 110
    if o.lines then
      local name, help = label(root, 16, "text"), label(root, 13, "meta")
      help.TextWrapped, help.TextYAlignment = true, Enum.TextYAlignment.Top
      local t, sync = editor(root, o)
      t.MultiLine, t.TextXAlignment, t.TextYAlignment = true, Enum.TextXAlignment.Left, Enum.TextYAlignment.Top
      local top, fh = 0, o.lines * 18 + 16
      return self:add({ root = root, when = o.when, height = function(w)
        local text = read(o.help) or ""
        local hh = textHeight(text, 13, w - 32)
        put(name, "Text", o.label)
        put(help, "Text", text)
        place(name, 16, 10, w - 32, 22)
        place(help, 16, 34, w - 32, hh)
        top = 34 + (hh > 0 and hh + 8 or 4)
        return top + fh + 14
      end, draw = function(w) place(t, 16, top, w - 32, fh) sync() end })
    end
    local height = rowText(root, o, fw + 12)
    local t, sync = editor(root, o)
    return self:add({ root = root, when = o.when, height = height, draw = function(w, h)
      place(t, w - fw - 12, (h - 34) / 2, fw, 34)
      sync()
    end })
  end
  function Box:note(o)   -- running text
    local root = box(self.root)
    local t = label(root, o.size or 14, o.color or "soft")
    t.TextWrapped, t.TextYAlignment = true, Enum.TextYAlignment.Top
    if o.code then t.Font, t.TextSize = CODE, 13 end
    local side = self.lines and 16 or 4
    return self:add({ root = root, when = function() return (o.when == nil or o.when() == true) and (read(o.text) or "") ~= "" end, height = function(w)
      local text = read(o.text) or ""
      local h = textHeight(text, o.code and 13 or o.size or 14, w - side * 2, o.code and CODE or REG)
      if o.max then h = math.min(h, o.max) end
      put(t, "Text", text)
      if type(o.color) == "function" then paint(t, "TextColor3", o.color()) end
      local v = self.lines and 11 or 0
      place(t, side, v, w - side * 2, h)
      return h + v * 2
    end })
  end
  -- list rows from items(): { title, sub, side, dot = palette name / Color3, check = true / false / nil, dim, click, button, buttonKind, onButton, button2, onButton2 }
  function Box:list(o)
    local root, pool = box(self.root), {}
    local shownItems = {}
    local function make(i)
      local r = {}
      r.b = press(root, nil, nil, function() if r.it and r.it.click then r.it.click() end end, self.win.conns)
      r.rule = box(r.b, "line")
      r.edge = box(r.b, "track", 6)
      r.hole = box(r.edge, "card", 5)
      r.mark = box(r.edge, "onAccent", 2)
      r.dot = box(r.b, "meta", 5)
      r.t, r.s = label(r.b, 16, "text"), label(r.b, 13, "meta")
      r.t.TextTruncate, r.s.TextTruncate = Enum.TextTruncate.AtEnd, Enum.TextTruncate.AtEnd
      r.g = label(r.b, 14, "soft", false, "Right")
      r.g.TextTruncate = Enum.TextTruncate.AtEnd
      r.b1 = press(r.b, "field", 8, function() if r.it and r.it.onButton then r.it.onButton() end end, self.win.conns)
      r.b2 = press(r.b, "field", 8, function() if r.it and r.it.onButton2 then r.it.onButton2() end end, self.win.conns)
      for _, x in ipairs({ r.b1, r.b2 }) do x.Font, x.TextSize = BOLD, 14 end
      pool[i] = r
      return r
    end
    local function rowH(it) return it.sub and it.sub ~= "" and 56 or 46 end
    return self:add({ root = root, when = o.when, height = function()
      shownItems = o.items()
      if #shownItems == 0 then shownItems = { { title = o.empty or "Nothing here yet", sub = o.emptyHelp, dim = true } } end
      local h = 0
      for _, it in ipairs(shownItems) do h += rowH(it) end
      return h
    end, draw = function(w)
      local y = 0
      for i = 1, math.max(#shownItems, #pool) do
        local it, r = shownItems[i], pool[i] or make(i)
        put(r.b, "Visible", it ~= nil)
        r.it = it
        if it then
          local h, x, right = rowH(it), 16, w - 16
          place(r.b, 0, y, w, h)
          put(r.rule, "Visible", i > 1)
          place(r.rule, 16, 0, w - 32, 1)
          put(r.edge, "Visible", it.check ~= nil)
          if it.check ~= nil then
            place(r.edge, x, h / 2 - 11, 22, 22)
            paint(r.edge, "BackgroundColor3", it.check and "accent" or "track")
            put(r.hole, "Visible", not it.check)
            place(r.hole, 2, 2, 18, 18)
            put(r.mark, "Visible", it.check)
            place(r.mark, 7, 7, 8, 8)
            x += 34
          end
          put(r.dot, "Visible", it.dot ~= nil)
          if it.dot then
            place(r.dot, x, h / 2 - 5, 10, 10)
            if type(it.dot) == "string" then paint(r.dot, "BackgroundColor3", it.dot)
            else painted[r.dot] = nil put(r.dot, "BackgroundColor3", it.dot) end
            x += 20
          end
          for n, x1 in ipairs({ r.b1, r.b2 }) do
            local text = n == 1 and it.button or n == 2 and it.button2 or nil
            put(x1, "Visible", text ~= nil)
            if text then
              put(x1, "Text", text)
              dressButton(x1, (n == 1 and it.buttonKind or it.button2Kind) or "plain")
              place(x1, right - 80, h / 2 - 17, 80, 34)
              right -= 88
            end
          end
          local sideText = it.side or ""
          local sideW = sideText ~= "" and math.min(#sideText * 8 + 8, w * 0.45) or 0
          put(r.g, "Text", sideText)
          paint(r.g, "TextColor3", it.sideColor or "soft")
          place(r.g, right - sideW, 0, sideW, h)
          right -= sideW > 0 and sideW + 8 or 0
          local two = it.sub ~= nil and it.sub ~= ""
          put(r.t, "Text", it.title)
          put(r.s, "Text", it.sub or "")
          paint(r.t, "TextColor3", it.dim and "meta" or "text")
          place(r.t, x, two and 8 or 0, right - x, two and 22 or h)
          place(r.s, x, 30, right - x, two and 18 or 0)
          y += h
        end
      end
    end })
  end
  function Box:custom(o)   -- o.build(root, conns) once, o.height(w), o.draw(root, w, h)
    local root = box(self.root)
    if o.build then o.build(root, self.win.conns) end
    return self:add({ root = root, when = o.when, height = o.height, draw = function(w, h) o.draw(root, w, h) end })
  end

  -- ----- window: header, tabs, scrolling page, footer with the one main action -----
  -- o: name, title, sub(), order, x, y (0-1 of the screen), w, h, tabs = { { key, text } }, conns, current(), keyFile, blocked, tick(), lock()
  function U.window(o)
    local win = { conns = o.conns, visible = true, tab = o.tabs and o.tabs[1][1] or "main", pages = {} }
    local gui = Instance.new("ScreenGui")
    gui.Name, gui.ResetOnSpawn, gui.DisplayOrder = o.name, false, o.order or 60
    gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
    local frame = box(gui, "bg", 12)
    frame.Active, frame.Draggable = true, true
    win.gui, win.frame = gui, frame
    local W, H = o.w or 440, o.h or 600
    local sizeFile = "bc_ui_box_" .. o.name .. ".txt"
    pcall(function()
      local a, b = readfile(sizeFile):match("(%d+),(%d+)")
      if a then W, H = tonumber(a), tonumber(b) end
    end)
    local title, sub = label(frame, 21, "text", true), label(frame, 14, "soft")
    sub.TextTruncate = Enum.TextTruncate.AtEnd
    title.Text = o.title
    local hide = press(frame, "field", 8, function() win.visible = false end, o.conns)
    hide.Font, hide.TextSize, hide.Text = BOLD, 14, "Hide"
    paint(hide, "TextColor3", "text")
    -- show / hide key: chosen by the player, saved. Reacts on release of a short single press, so Alt+Tab does not count
    local key = { name = "LeftAlt", listening = false, blockedUntil = 0 }
    pcall(function()
      local saved = readfile(o.keyFile):match("%a%w*")
      if saved and Enum.KeyCode[saved] then key.name = saved end
    end)
    local function isKey(code)
      if key.name == "LeftAlt" or key.name == "RightAlt" then return code.Name == "LeftAlt" or code.Name == "RightAlt" end
      return code.Name == key.name
    end
    local keyBtn = press(frame, "bg", 8, function() key.listening = not key.listening end, o.conns)
    keyBtn.Font, keyBtn.TextSize = REG, 13
    paint(keyBtn, "TextColor3", "meta")
    table.insert(o.conns, UISvc.InputBegan:Connect(function(input)
      if not o.current() then return end
      if input.UserInputType ~= Enum.UserInputType.Keyboard then key.downAt = nil return end
      local code = input.KeyCode
      if key.listening then
        if code == Enum.KeyCode.Unknown then return end
        key.listening, key.downAt = false, nil
        if code == Enum.KeyCode.Escape then return end
        if o.blocked and o.blocked[code.Name] then key.blockedUntil = os.clock() + 2 return end
        key.name = code.Name == "RightAlt" and "LeftAlt" or code.Name
        pcall(writefile, o.keyFile, key.name)
      elseif isKey(code) and not UISvc:GetFocusedTextBox() then key.downAt = os.clock()
      else key.downAt = nil end
    end))
    table.insert(o.conns, UISvc.WindowFocusReleased:Connect(function() key.downAt = nil end))
    -- tabs
    local tabs = {}
    for i, t in ipairs(o.tabs or {}) do
      local b = press(frame, "bg", nil, function() win.tab = t[1] end, o.conns)
      b.TextSize = 15
      tabs[i] = { b = b, bar = box(b, "accent", 2), key = t[1], text = t[2] }
    end
    local tabLine = box(frame, "line")
    function win.page(name)
      name = name or "main"
      if win.pages[name] then return win.pages[name].body end
      local s = Instance.new("ScrollingFrame")
      s.BackgroundTransparency, s.BorderSizePixel, s.ScrollBarThickness = 1, 0, 6
      paint(s, "ScrollBarImageColor3", "track")
      s.Parent = frame
      local body = newBox(box(s), win, 0, 12, false)
      win.pages[name] = { scroll = s, body = body }
      return body
    end
    local footLine, foot = box(frame, "line"), box(frame)
    win.footer = newBox(foot, win, 0, 10, false)
    local tab = press(gui, "accent", 8, function() win.visible = true end, o.conns)
    tab.Font, tab.TextSize, tab.Text = BOLD, 14, o.title
    paint(tab, "TextColor3", "onAccent")
    tab.Position, tab.Size = UDim2.new(o.x or 0.5, 8, o.y or 0.1, 0), UDim2.fromOffset(#o.title * 9 + 24, 34)
    -- resize grip
    local grip, drag = press(frame, nil, nil, function() end, o.conns), nil
    grip.Name, grip.ZIndex = "Grip", 50
    local g1, g2 = box(grip, "track"), box(grip, "track")
    local function pointer(i, moving)
      local t = i.UserInputType
      return t == Enum.UserInputType.Touch or t == (moving and Enum.UserInputType.MouseMovement or Enum.UserInputType.MouseButton1)
    end
    table.insert(o.conns, grip.InputBegan:Connect(function(i)
      if pointer(i) then drag = { x = i.Position.X, y = i.Position.Y, dx = 0, dy = 0, w = W, h = H } end
    end))
    table.insert(o.conns, UISvc.InputChanged:Connect(function(i)
      if drag and pointer(i, true) then drag.dx, drag.dy = i.Position.X - drag.x, i.Position.Y - drag.y end
    end))
    table.insert(o.conns, UISvc.InputEnded:Connect(function(i)
      if drag and pointer(i) then drag.done = true end
      if i.UserInputType == Enum.UserInputType.Keyboard and key.downAt and isKey(i.KeyCode) and o.current() then
        if os.clock() - key.downAt <= 0.6 then win.visible = not win.visible end
        key.downAt = nil
      end
    end))
    local scaler = Instance.new("UIScale")
    scaler.Parent = frame
    local placed, zoom, shownTab

    function win.refresh()
      local want = PAL[G.BC_UI_THEME == "light" and "light" or "dark"]
      if want ~= U.colors then
        U.colors = want
        for obj, props in pairs(painted) do for prop, name in pairs(props) do obj[prop] = want[name] end end
      end
      local room = gui.AbsoluteSize
      local rw, rh = room.X > 100 and room.X or 1280, room.Y > 100 and room.Y or 720
      zoom = math.min(G.BC_UI_ZOOM, (rw - 12) / 340)
      if drag then
        W, H = math.floor(drag.w + drag.dx / zoom), math.floor(drag.h + drag.dy / zoom)
        if drag.done then drag = nil pcall(writefile, sizeFile, W .. "," .. H) end
      end
      W, H = math.clamp(W, 340, 900), math.clamp(H, 260, 1200)
      local w, h = math.min(W, math.floor((rw - 12) / zoom)), math.min(H, math.floor((rh - 12) / zoom))
      put(scaler, "Scale", zoom)
      if not placed and room.X > 100 then
        placed = true
        frame.Position = UDim2.fromOffset(math.clamp(rw * (o.x or 0.5), 6, math.max(rw - w * zoom - 6, 6)), math.clamp(rh * (o.y or 0.1), 6, math.max(rh - h * zoom - 6, 6)))
      end
      put(frame, "Visible", win.visible)
      if cache[frame].fw ~= w or cache[frame].fh ~= h then cache[frame].fw, cache[frame].fh = w, h frame.Size = UDim2.fromOffset(w, h) end
      put(tab, "Visible", not win.visible and not UISvc.KeyboardEnabled)
      if not win.visible then return end
      local locked = o.lock ~= nil and o.lock() == true
      place(title, 18, 12, w - 180, 26)
      place(sub, 18, 38, w - 36, 18)
      put(sub, "Text", o.sub and o.sub() or "")
      place(hide, w - 76, 12, 62, 28)
      place(keyBtn, w - 166, 12, 86, 28)
      put(keyBtn, "Text", key.listening and "Press a key" or os.clock() < key.blockedUntil and "Key in use" or "Key: " .. (key.name == "LeftAlt" and "Alt" or key.name))
      local y = 66
      local n = #tabs
      for i, t in ipairs(tabs) do
        put(t.b, "Visible", not locked)
        local on = t.key == win.tab
        local tw = (w - 24) / n
        place(t.b, 12 + (i - 1) * tw, y, tw, 34)
        put(t.b, "Text", read(t.text))
        put(t.b, "Font", on and BOLD or REG)
        paint(t.b, "TextColor3", on and "text" or "meta")
        put(t.bar, "Visible", on)
        place(t.bar, 8, 31, tw - 16, 3)
      end
      put(tabLine, "Visible", n > 0 and not locked)
      if n > 0 and not locked then place(tabLine, 0, y + 34, w, 1) y += 35 end
      local fh = locked and 0 or win.footer:layout(w - 32)
      put(foot, "Visible", fh > 0)
      put(footLine, "Visible", fh > 0)
      local bottom = h
      if fh > 0 then
        place(foot, 16, h - fh - 16, w - 32, fh)
        bottom = h - fh - 28
        place(footLine, 0, bottom, w, 1)
      end
      local active = locked and "lock" or win.tab
      for name, p in pairs(win.pages) do
        put(p.scroll, "Visible", name == active)
        if name == active then
          place(p.scroll, 0, y, w, math.max(bottom - y, 10))
          local ch = p.body:layout(w - 32)
          place(p.body.root, 16, 14, w - 32, ch)
          if cache[p.scroll].canvas ~= ch then cache[p.scroll].canvas = ch p.scroll.CanvasSize = UDim2.fromOffset(0, ch + 30) end
        end
      end
      shownTab = active
      place(grip, w - 22, h - 22, 22, 22)
      place(g1, 4, 14, 12, 2)
      place(g2, 14, 4, 2, 12)
    end
    function win.run()   -- the panel loop
      gui.Parent = GUI_PARENT
      task.spawn(function()
        while o.current() and gui.Parent do
          local ok, err = pcall(function()
            if o.tick then o.tick() end
            win.refresh()
          end)
          if not ok then
            pcall(function() sub.Text = "Panel error: " .. tostring(err) cache[sub] = nil end)
            if win.lastError ~= err then win.lastError = err warn("[BC panel] " .. tostring(err)) end
          end
          task.wait(drag and 0.03 or 0.12)
        end
        if o.closed then o.closed() end
      end)
    end
    return win
  end
  return U
end)()
-- ===== end of BC UI KIT =====
-- ===== panel =====
local win
win = UI.window({ name = "BCMain", title = "Build and Conquer", order = 70, x = 0.36, y = 0.12, w = 460, h = 800, conns = conns, current = current, keyFile = "bc_key_main.txt",
  sub = function()
    local n = 0
    for _, s in ipairs(SCRIPTS) do if loaded(s) then n += 1 end end
    return n == 0 and "Nothing is running" or ("%d of %d running"):format(n, #SCRIPTS)
  end,
  tick = function()   -- all loading happens here, in the panel thread
    if V.save then V.save = false savePicks() end
    if V.loadAll then
      V.loadAll = false
      for _, s in ipairs(SCRIPTS) do if s.pick and not loaded(s) and not s.busy then load(s) end end
    end
    if V.write then
      V.write = false
      pcall(writefile, "bc_ui_theme.txt", G.BC_UI_THEME)
      pcall(writefile, "bc_ui_zoom.txt", tostring(G.BC_UI_ZOOM))
    end
    for _, s in ipairs(SCRIPTS) do
      if s.want == "load" then load(s) elseif s.want == "stop" then unload(s) end
      s.want = nil
      if loaded(s) then s.err = nil end
      if s.busy and not loaded(s) and os.clock() - s.at > K.TIMEOUT then s.err = "Taking long, check your connection" end
    end
  end })
do
  local p = win.page()
  local s = p:section("Tools", { help = "Tick the ones you always use, then load them together." })
  s:list({ items = function()
    local rows = {}
    for _, t in ipairs(SCRIPTS) do
      local on = loaded(t)
      local obj = G[t.key]
      local canShow = on and type(obj) == "table" and type(obj.show) == "function"
      rows[#rows + 1] = { title = t.name, sub = t.err or (on and "Running") or (t.busy and "Loading...") or t.info, check = t.pick == true, click = function() t.pick = not t.pick V.save = true end,
        button = on and "Stop" or t.busy and "Loading" or "Load", buttonKind = on and "danger" or t.busy and "off" or "primary",
        onButton = function() if on then t.want = "stop" elseif not t.busy then t.want = "load" end end,
        button2 = canShow and ((type(obj.shown) == "function" and obj.shown()) and "Hide" or "Open") or nil, onButton2 = function() pcall(obj.show) end }
    end
    return rows
  end })
  s = p:section("Look", { help = "For every panel. Drag a panel's lower right corner to resize it." })
  s:choice({ label = "Colours", options = { { "dark", "Dark" }, { "light", "Light" } }, get = function() return G.BC_UI_THEME end, pick = function(k) G.BC_UI_THEME, V.write = k, true end })
  s:choice({ label = "Text size", options = { { 0.85, "Small" }, { 1, "Normal" }, { 1.15, "Large" }, { 1.3, "Largest" } }, get = function() return G.BC_UI_ZOOM end, pick = function(k) G.BC_UI_ZOOM, V.write = k, true end })
  local function waiting()
    local n = 0
    for _, t in ipairs(SCRIPTS) do if t.pick and not loaded(t) then n += 1 end end
    return n
  end
  win.footer:buttons({ { text = function() local n = waiting() return n > 0 and ("Load ticked tools (%d)"):format(n) or "Tick tools to load together" end,
    kind = function() return waiting() > 0 and "primary" or "off" end, click = function() V.loadAll = true end } }, { big = true })
end
local gui = win.gui
win.run()

G.BC_MAIN = { stop = function()
  alive = false
  for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
  pcall(function() gui:Destroy() end)
end }
