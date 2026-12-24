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
  API = "https://api.github.com/repos/AnotherUserU/bc-datamine/commits/main",
  PICK_FILE = "bc_main_pick2.txt",
  TIMEOUT = 25,            -- detik sampai script dianggap gagal muncul
}
local SCRIPTS = {
  { file = "war.lua", key = "BC_WAR", name = "War", info = "Attack, capture zones, map labels" },
  { file = "production.lua", key = "BC_PRODUCTION", name = "Production", info = "Order weapons, run your factories" },
  { file = "city.lua", key = "BC_CITY", name = "City", info = "City plan and blueprint builder" },
  { file = "trade.lua", key = "BC_TRADE", name = "Trade", info = "Ship to a player, buy cheap, sell on the market" },
  { file = "settings.lua", key = "BC_SETTINGS", name = "Settings", info = "Stay online, change server, shuffle" },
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

-- GitHub menyimpan file "main" sekitar 5 menit. Commit terbaru ditanyakan dulu supaya yang dimuat selalu versi baru;
-- kalau gagal (batas 60 kali per jam), pakai "main" seperti biasa.
local refAt, ref = -math.huge, K.REF
local function latest()
  if os.clock() - refAt < 30 then return ref end
  local ok, body = pcall(game.HttpGet, game, K.API)
  ref, refAt = ok and tostring(body):match('"sha"%s*:%s*"(%x+)"') or K.REF, os.clock()
  return ref
end

-- dipanggil dari thread utama saja
local function load(s)
  if s.busy or loaded(s) then return end
  s.busy, s.err, s.at = true, nil, os.clock()
  task.spawn(function()
    local ok, src = pcall(game.HttpGet, game, K.BASE .. latest() .. "/" .. s.file)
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
-- Text size is shared by all panels: G.BC_UI_SIZE (set in BC Main).
local UI = (function()
  local U = {}
  local rgb, V2 = Color3.fromRGB, Vector2.new
  local UISvc = game:GetService("UserInputService")
  -- one look for every panel: neutral black, hairlines instead of cards, white for the main action and for what is on
  U.colors = { bg = rgb(17, 17, 17), panel = rgb(28, 28, 28), raised = rgb(46, 46, 46), line = rgb(42, 42, 42), edge = rgb(84, 84, 84),
    text = rgb(245, 245, 245), soft = rgb(192, 192, 192), meta = rgb(150, 150, 150), mine = rgb(63, 192, 122), enemy = rgb(229, 96, 88), free = rgb(124, 124, 124), ally = rgb(88, 156, 240),
    bad = rgb(255, 138, 128), danger = rgb(255, 160, 152), dangerBg = rgb(62, 28, 27) }
  local function font(name, other)
    local ok, f = pcall(function() return Enum.Font[name] end)
    return ok and f or other
  end
  local REG, BOLD, CODE = font("BuilderSansMedium", Enum.Font.GothamMedium), font("BuilderSansBold", Enum.Font.GothamBold), Enum.Font.Code
  if type(G.BC_UI_SIZE) ~= "number" then
    local ok, t = pcall(readfile, "bc_ui_size.txt")
    G.BC_UI_SIZE = math.clamp(ok and tonumber(t) or 1, 0.7, 1.6)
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
  local PADX = 2   -- rows sit straight on the panel, split by hairlines (no cards)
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
        if it.rule then place(it.rule, 0, h - 1, width, 1) end
        if it.draw then it.draw(width, h) end
        y += h
      end
    end
    return shown > 0 and y + self.pad or 0
  end
  -- what the search field can find. go() = what else must be switched so that the row is visible
  function Box:index(e)
    local list = self.page and self.win.found
    if list then list[#list + 1] = { label = e.label, help = type(e.help) == "string" and e.help or "", find = e.find or "", page = self.page, title = self.title, go = e.go or self.go, items = e.items } end
  end
  -- a titled group of rows
  function Box:section(title, o)
    o = o or {}
    local root = box(self.root)
    local head, note = label(root, 15, "text", true), label(root, 13, "soft")
    note.TextWrapped, note.TextYAlignment = true, Enum.TextYAlignment.Top
    local body = box(root)
    local inner = newBox(body, self.win, 0, 0, true)
    inner.page, inner.title, inner.go = self.page, title, o.go or self.go
    if title then self:index({ label = title, help = o.help, find = o.find, go = inner.go }) end
    self:add({ root = root, when = o.when, above = 14, height = function(w)
      local top = title and 21 or 0
      local text = read(o.help) or ""
      local nh = textHeight(text, 13, w - PADX * 2)
      put(head, "Text", read(title) or "")
      place(head, PADX, 0, w - PADX * 2, 20)
      put(note, "Text", text)
      place(note, PADX, top, w - PADX * 2, nh)
      if nh > 0 then top += nh + 2 end
      local h = inner:layout(w)
      place(body, 0, top, w, h)
      return top + h
    end })
    return inner
  end
  -- label + help on the left; the right side keeps rightW free
  local function rowText(root, o, rightW)
    local name, help = label(root, 15, "text", true), label(root, 13, "soft")
    name.TextTruncate = Enum.TextTruncate.AtEnd
    help.TextWrapped, help.TextYAlignment = true, Enum.TextYAlignment.Top
    local function height(w)
      local t = read(o.help) or ""
      local x = o.dot and 16 or PADX
      local tw = w - x - rightW
      local hh = textHeight(t, 13, tw)
      put(name, "Text", read(o.label) or "")
      put(help, "Text", t)
      local h = hh > 0 and math.max(24 + hh + 5, 44) or 38
      place(name, x, hh > 0 and 5 or 0, tw, hh > 0 and 18 or h - 1)
      place(help, x, 23, tw, hh)
      return h
    end
    return height, name
  end
  function Box:toggle(o)
    local root = press(self.root, nil, nil, o.click, self.win.conns)
    local track = box(root, "edge", 10)
    local knob = box(track, "bg", 7)
    local dot = o.dot and box(root, nil, 4) or nil
    if dot then dot.BackgroundTransparency = 0 dot.BackgroundColor3 = o.dot end
    local height, name = rowText(root, o, 52)
    return self:add({ root = root, when = o.when, height = height, draw = function(w, h)
      local on = o.get() == true
      place(track, w - 38, math.floor((h - 20) / 2), 36, 20)
      paint(track, "BackgroundColor3", on and "text" or "raised")
      place(knob, on and 19 or 3, 3, 14, 14)
      paint(knob, "BackgroundColor3", on and "bg" or "soft")
      paint(name, "TextColor3", on and "text" or "soft")
      if dot then place(dot, PADX, 11, 7, 7) end
    end })
  end
  function Box:value(o)   -- read-only line
    local root = box(self.root)
    local height = rowText(root, o, 150)
    local v = label(root, 15, "text", true, "Right")
    v.TextTruncate = Enum.TextTruncate.AtEnd
    return self:add({ root = root, when = o.when, height = height, draw = function(w, h)
      put(v, "Text", tostring(o.get()))
      place(v, w - 150, 0, 148, h - 1)
    end })
  end
  -- hero = the one main action (white); everything else stays quiet
  local KINDS = { hero = { "text", "bg" }, primary = { "raised", "text" }, plain = { "panel", "text" }, danger = { "dangerBg", "danger" }, off = { "panel", "meta" }, heroOff = { "raised", "soft" } }
  local function dressButton(b, kind)
    local k = KINDS[kind] or KINDS.plain
    paint(b, "BackgroundColor3", k[1])
    paint(b, "TextColor3", k[2])
  end
  function Box:action(o)   -- label + help, small button on the right
    local bw = o.width and 84 or 78
    local root = box(self.root)
    local height = rowText(root, o, bw + 12)
    local b = press(root, "panel", 6, o.click, self.win.conns)
    b.Font, b.TextSize = BOLD, 14
    return self:add({ root = root, when = o.when, height = height, draw = function(w, h)
      put(b, "Text", read(o.text))
      dressButton(b, read(o.kind) or "plain")
      place(b, w - bw - PADX, math.floor((h - 28) / 2), bw, 28)
    end })
  end
  function Box:buttons(list, o)   -- a row of equal buttons
    o = o or {}
    local root, bs = box(self.root), {}
    for i, d in ipairs(list) do
      bs[i] = press(root, "panel", 6, d.click, self.win.conns)
      bs[i].Font, bs[i].TextSize = BOLD, o.big and 17 or 14
      bs[i].TextTruncate = Enum.TextTruncate.AtEnd
    end
    local side, bh = self.lines and 8 or 0, o.big and 42 or 30
    return self:add({ root = root, when = o.when, height = function() return bh + side * 2 end, draw = function(w)
      local shown = {}
      for i, d in ipairs(list) do
        local on = d.when == nil or d.when() == true
        put(bs[i], "Visible", on)
        if on then shown[#shown + 1] = i end
      end
      local each = (w - (#shown - 1) * 8) / math.max(#shown, 1)
      for n, i in ipairs(shown) do
        put(bs[i], "Text", read(list[i].text))
        local kind = read(list[i].kind) or "plain"
        dressButton(bs[i], o.big and (kind == "primary" and "hero" or kind == "off" and "heroOff" or kind == "plain" and "primary") or kind)
        place(bs[i], (n - 1) * (each + 8), side, each, bh)
      end
    end })
  end
  function Box:choice(o)   -- one of several: options = { { key, text }, ... }
    local root = box(self.root)
    local name, help = label(root, 15, "text", true), label(root, 13, "soft")
    help.TextWrapped, help.TextYAlignment = true, Enum.TextYAlignment.Top
    local bs = {}
    for i, op in ipairs(o.options) do
      bs[i] = press(root, "bg", 6, function() o.pick(op[1]) end, self.win.conns)
      bs[i].Font, bs[i].TextSize = REG, 14
      bs[i].TextTruncate = Enum.TextTruncate.AtEnd
    end
    local cols = o.cols or #o.options
    local rowsN = math.ceil(#o.options / cols)
    local top = 0
    return self:add({ root = root, when = o.when, height = function(w)
      local t = read(o.help) or ""
      local hh = textHeight(t, 13, w - PADX * 2)
      put(name, "Text", read(o.label) or "")
      put(help, "Text", t)
      top = self.lines and 6 or 0
      if o.label then place(name, PADX, top, w - PADX * 2, 18) top += 20 end
      if hh > 0 then place(help, PADX, top, w - PADX * 2, hh) top += hh + 3 end
      return top + rowsN * 28 + (self.lines and 8 or 0)
    end, draw = function(w)
      local each, now = w / cols, o.get()
      for i, op in ipairs(o.options) do
        local on = op[1] == now
        put(bs[i], "Text", read(op[2]))
        put(bs[i], "Font", on and BOLD or REG)
        paint(bs[i], "BackgroundColor3", on and "raised" or "bg")
        paint(bs[i], "TextColor3", on and "text" or "soft")
        place(bs[i], math.floor(((i - 1) % cols) * each), top + math.floor((i - 1) / cols) * 28, math.floor(each) - 2, 26)
      end
    end })
  end
  -- text the player types. set(text) may return the text to show instead. Read here (panel thread) once typing stops
  local function editor(parent, o)
    local t = Instance.new("TextBox")
    t.BorderSizePixel, t.ClearTextOnFocus, t.Text = 0, false, tostring(o.get and o.get() or "")
    t.Font, t.TextSize = o.lines and CODE or BOLD, 14
    t.PlaceholderText = o.placeholder or ""
    t.TextTruncate = o.lines and Enum.TextTruncate.None or Enum.TextTruncate.AtEnd
    paint(t, "BackgroundColor3", "panel")
    paint(t, "TextColor3", "text")
    paint(t, "PlaceholderColor3", "meta")
    t.Parent = parent
    local c = Instance.new("UICorner") c.CornerRadius = UDim.new(0, 6) c.Parent = t
    local p = Instance.new("UIPadding")
    p.PaddingLeft, p.PaddingRight = UDim.new(0, 8), UDim.new(0, 8)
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
    local root = box(self.root)
    if o.lines then
      local name, help = label(root, 15, "text", true), label(root, 13, "soft")
      help.TextWrapped, help.TextYAlignment = true, Enum.TextYAlignment.Top
      local t, sync = editor(root, o)
      t.MultiLine, t.TextXAlignment, t.TextYAlignment = true, Enum.TextXAlignment.Left, Enum.TextYAlignment.Top
      local top, fh = 0, o.lines * 17 + 16
      return self:add({ root = root, when = o.when, height = function(w)
        local text = read(o.help) or ""
        local hh = textHeight(text, 13, w - PADX * 2)
        put(name, "Text", o.label)
        put(help, "Text", text)
        place(name, PADX, 6, w - PADX * 2, 18)
        place(help, PADX, 25, w - PADX * 2, hh)
        top = 25 + (hh > 0 and hh + 5 or 2)
        return top + fh + 10
      end, draw = function(w) place(t, 0, top, w, fh) sync() end })
    end
    local fw = math.min(o.width or 90, 190)
    local height = rowText(root, o, fw + 12)
    local t, sync = editor(root, o)
    return self:add({ root = root, when = o.when, height = height, draw = function(w, h)
      place(t, w - fw - PADX, math.floor((h - 28) / 2), fw, 28)
      sync()
    end })
  end
  function Box:note(o)   -- running text
    local root = box(self.root)
    local size = o.code and 13 or o.size or 13
    local t = label(root, size, type(o.color) == "string" and o.color or "soft")
    t.TextWrapped, t.TextYAlignment = true, Enum.TextYAlignment.Top
    if o.code then t.Font = CODE end
    return self:add({ root = root, when = function() return (o.when == nil or o.when() == true) and (read(o.text) or "") ~= "" end, height = function(w)
      local text = read(o.text) or ""
      local h = textHeight(text, size, w - PADX * 2, o.code and CODE or REG)
      if o.max then h = math.min(h, o.max) end
      put(t, "Text", text)
      local v = self.lines and 8 or 0
      place(t, PADX, v, w - PADX * 2, h)
      return h + v * 2
    end })
  end
  -- list rows from items(): { title, sub, side, dot = palette name / Color3, check = true / false / nil, dim, click, button, buttonKind, onButton, button2, onButton2 }
  -- the check sits on the right; on rows with buttons it moves to the left
  function Box:list(o)
    local root, pool = box(self.root), {}
    local shownItems = {}
    local function make(i)
      local r = {}
      r.b = press(root, nil, nil, function() if r.it and r.it.click then r.it.click() end end, self.win.conns)
      r.rule = box(r.b, "line")
      r.edge = box(r.b, "edge", 5)
      r.hole = box(r.edge, "bg", 4)
      r.dot = box(r.b, "free", 4)
      r.t, r.s = label(r.b, 15, "text", true), label(r.b, 13, "soft")
      r.t.TextTruncate, r.s.TextTruncate = Enum.TextTruncate.AtEnd, Enum.TextTruncate.AtEnd
      r.g = label(r.b, 14, "soft", false, "Right")
      r.g.TextTruncate = Enum.TextTruncate.AtEnd
      r.b1 = press(r.b, "panel", 6, function() if r.it and r.it.onButton then r.it.onButton() end end, self.win.conns)
      r.b2 = press(r.b, "panel", 6, function() if r.it and r.it.onButton2 then r.it.onButton2() end end, self.win.conns)
      for _, x in ipairs({ r.b1, r.b2 }) do x.Font, x.TextSize = BOLD, 14 end
      pool[i] = r
      return r
    end
    local function rowH(it) return it.sub and it.sub ~= "" and 44 or 38 end
    return self:add({ root = root, when = o.when, height = function()
      shownItems = o.items()
      if #shownItems == 0 then shownItems = { { title = o.empty or "Nothing here yet", sub = read(o.emptyHelp), dim = true } } end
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
          local h, x, right = rowH(it), PADX, w - PADX
          place(r.b, 0, y, w, h)
          put(r.rule, "Visible", i < #shownItems)
          place(r.rule, 0, h - 1, w, 1)
          put(r.edge, "Visible", it.check ~= nil)
          if it.check ~= nil then
            local cx = it.button and x or right - 20
            place(r.edge, cx, math.floor(h / 2) - 9, 18, 18)
            paint(r.edge, "BackgroundColor3", it.check and "text" or "edge")
            if it.check then place(r.hole, 5, 5, 8, 8) else place(r.hole, 1, 1, 16, 16) end
            if it.button then x += 28 else right -= 30 end
          end
          local two = it.sub ~= nil and it.sub ~= ""
          put(r.dot, "Visible", it.dot ~= nil)
          if it.dot then
            place(r.dot, x, two and 11 or math.floor(h / 2) - 4, 7, 7)
            if type(it.dot) == "string" then paint(r.dot, "BackgroundColor3", it.dot)
            else painted[r.dot] = nil put(r.dot, "BackgroundColor3", it.dot) end
            x += 14
          end
          for n, x1 in ipairs({ r.b1, r.b2 }) do
            local text = n == 1 and it.button or n == 2 and it.button2 or nil
            put(x1, "Visible", text ~= nil)
            if text then
              put(x1, "Text", text)
              dressButton(x1, (n == 1 and it.buttonKind or it.button2Kind) or "plain")
              local bw = #text == 1 and 34 or 64   -- "+" and "-" are small
              place(x1, right - bw, math.floor(h / 2) - 14, bw, 28)
              right -= bw + 6
            end
          end
          local sideText = it.side or ""
          local sideW = sideText ~= "" and math.min(#sideText * 8 + 6, w * 0.5) or 0
          put(r.g, "Text", sideText)
          paint(r.g, "TextColor3", it.sideColor or "soft")
          place(r.g, right - sideW, two and 5 or 0, sideW, two and 18 or h - 1)
          put(r.t, "Text", it.title)
          put(r.s, "Text", it.sub or "")
          paint(r.t, "TextColor3", it.dim and "meta" or "text")
          paint(r.s, "TextColor3", it.dim and "meta" or "soft")
          place(r.t, x, two and 5 or 0, right - x - (sideW > 0 and sideW + 6 or 0), two and 18 or h - 1)
          place(r.s, x, 23, right - x, two and 16 or 0)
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

  for _, kind in ipairs({ "toggle", "value", "action", "field", "choice" }) do
    local make = Box[kind]
    Box[kind] = function(self, o)
      if o.label then self:index(o) end
      return make(self, o)
    end
  end
  do
    local makeList, makeButtons = Box.list, Box.buttons
    function Box:list(o) self:index({ label = "", items = o.items }) return makeList(self, o) end
    function Box:buttons(list, o)
      for _, d in ipairs(list) do if type(d.text) == "string" then self:index({ label = d.text }) end end
      return makeButtons(self, list, o)
    end
  end

  -- ----- light mode: one shared switch (G.BC_LIGHT, saved). The 3D world is not drawn and FPS is capped -----
  if G.BC_LIGHT == nil then
    local ok, t = pcall(readfile, "bc_ui_light.txt")
    G.BC_LIGHT = ok and t == "1"
  end
  function U.setLight(on)
    G.BC_LIGHT = on
    pcall(writefile, "bc_ui_light.txt", on and "1" or "0")
  end
  local function applyLight()
    if (G.BC_LIGHT_ON or false) == G.BC_LIGHT then return end
    G.BC_LIGHT_ON = G.BC_LIGHT
    pcall(function() game:GetService("RunService"):Set3dRenderingEnabled(not G.BC_LIGHT) end)
    if setfpscap then pcall(setfpscap, G.BC_LIGHT and 10 or 60) end
  end
  -- ----- fast graphics (G.BC_FAST, saved): the game's own lowest graphics level + the lowest Roblox render level -----
  if G.BC_FAST == nil then
    local ok, t = pcall(readfile, "bc_ui_fast.txt")
    G.BC_FAST = ok and t == "1"
  end
  function U.setFast(on)
    G.BC_FAST = on
    pcall(writefile, "bc_ui_fast.txt", on and "1" or "0")
  end
  local function applyFast()
    if (G.BC_FAST_WAS ~= nil) == G.BC_FAST then return end
    local me = game:GetService("Players").LocalPlayer
    local okR, render = pcall(function() return settings().Rendering end)
    if G.BC_FAST then
      local was = {}   -- to put everything back when it is switched off
      G.BC_FAST_WAS = was
      pcall(function() was.level, was.manual = me:GetAttribute("GraphicsQualityLevel"), me:GetAttribute("GraphicsQualityManual") end)
      if okR then pcall(function() was.render = render.QualityLevel render.QualityLevel = Enum.QualityLevel.Level01 end) end
      pcall(function() me:SetAttribute("GraphicsQualityManual", true) me:SetAttribute("GraphicsQualityLevel", 1) end)
    else
      local was = G.BC_FAST_WAS
      G.BC_FAST_WAS = nil
      if okR and was.render then pcall(function() render.QualityLevel = was.render end) end
      pcall(function() me:SetAttribute("GraphicsQualityLevel", was.level or 5) me:SetAttribute("GraphicsQualityManual", was.manual) end)
    end
  end

  -- ----- window: header, sections, then the open part (tabs, scrolling page, footer with the one main action) -----
  -- o: name, title, order, x, y (0-1 of the screen), h, conns, current(), keyFile, blocked, sections = { { key, text } }, resume
  -- A section starts when it is opened the first time: group.start[key] = function. It asks for its place with
  -- group.ui(key).window(po); po: sub(), tabs = { { key, text } }, conns, current(), tick(), lock(), closed().
  function U.group(o)
    local g = { conns = o.conns, visible = true, section = o.sections and o.sections[1][1] or "main", parts = {}, start = {}, started = {}, failed = {} }
    local gui = Instance.new("ScreenGui")
    gui.Name, gui.ResetOnSpawn, gui.DisplayOrder = o.name, false, o.order or 60
    gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
    local frame = box(gui, "bg", 8)
    frame.Active, frame.Draggable = true, true
    g.gui, g.frame = gui, frame
    local W, H = 372, math.min(o.h or 640, 640)
    local sizeFile = "bc_ui_box3_" .. o.name .. ".txt"
    pcall(function()
      local a, b = readfile(sizeFile):match("(%d+),(%d+)")
      if a then W, H = tonumber(a), tonumber(b) end
    end)
    local title, sub = label(frame, 21, "text", true), label(frame, 14, "soft")
    sub.TextTruncate = Enum.TextTruncate.AtEnd
    title.Text = o.title
    local hide = press(frame, "panel", 6, function() g.visible = false end, o.conns)
    hide.Font, hide.TextSize, hide.Text = REG, 14, "Hide"
    paint(hide, "TextColor3", "soft")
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
    -- search: finds rows in every section and tab of this window. o.index[section] = { { title, words, page, tab name } } for sections
    -- that were not opened yet; o.search() = more rows (the main menu lists every window)
    local query = Instance.new("TextBox")
    query.Name, query.BorderSizePixel, query.ClearTextOnFocus, query.Text, query.PlaceholderText = "Search", 0, false, "", "Search"
    query.Font, query.TextSize, query.TextXAlignment = REG, 14, Enum.TextXAlignment.Left
    paint(query, "BackgroundColor3", "panel")
    paint(query, "TextColor3", "text")
    paint(query, "PlaceholderColor3", "meta")
    query.Parent = frame
    do
      local c = Instance.new("UICorner") c.CornerRadius = UDim.new(0, 6) c.Parent = query
      local pad = Instance.new("UIPadding") pad.PaddingLeft, pad.PaddingRight = UDim.new(0, 10), UDim.new(0, 10) pad.Parent = query
    end
    local wipe = press(frame, "panel", 6, function() g.wipe = true end, o.conns)
    wipe.Font, wipe.TextSize, wipe.Text = REG, 14, "Clear"
    paint(wipe, "TextColor3", "soft")
    local function sectionName(k) for _, s in ipairs(o.sections or {}) do if s[1] == k then return s[2] end end end
    local function results(text)
      local words, rows, seen = {}, {}, {}
      for w in text:lower():gmatch("%S+") do words[#words + 1] = w end
      local function add(name, more, path, click)
        local hay = (name .. " " .. more):lower()
        for _, w in ipairs(words) do if not hay:find(w, 1, true) then return end end
        if name == "" or seen[name .. path] or #rows >= 40 then return end
        seen[name .. path] = true
        rows[#rows + 1] = { title = name, sub = path, click = click }
      end
      local function pathOf(...)
        local t = {}
        for _, v in ipairs({ ... }) do if v and v ~= "" and v ~= t[#t] then t[#t + 1] = v end end
        return table.concat(t, "  >  ")
      end
      for k, p in pairs(g.parts) do
        for _, e in ipairs(p.found) do
          local tabName
          for _, t in ipairs(p.o.tabs or {}) do if t[1] == e.page then tabName = tostring(read(t[2])):gsub("%s*%(.*%)$", "") end end
          local path = pathOf(sectionName(k), tabName, type(e.title) == "string" and e.title or "")   -- a title that changes says nothing about this row
          local function go(name) return function() g.jump, g.wipe = { section = k, page = e.page, title = name }, true end end
          if e.items then
            local ok, items = pcall(e.items)
            for _, it in ipairs(ok and items or {}) do local name = tostring(it.title) add(name, "", path, go(name)) end
          else local name = tostring(read(e.label)) add(name, e.help .. " " .. e.find .. " " .. path, path, go(name)) end
        end
      end
      for k, list in pairs(o.index or {}) do
        if not g.parts[k] then
          for _, e in ipairs(list) do
            local path = pathOf(sectionName(k), e[4])
            add(e[1], e[2] .. " " .. path, path, function() g.jump, g.wipe = { section = k, page = e[3], title = e[1] }, true end)
          end
        end
      end
      for _, e in ipairs(o.search and o.search() or {}) do add(e.title, e.words, e.path, function() g.wipe = true e.click() end) end
      return rows
    end
    local found, foundFor, foundAt = {}, nil, 0
    local resultScroll = Instance.new("ScrollingFrame")
    resultScroll.BackgroundTransparency, resultScroll.BorderSizePixel, resultScroll.ScrollBarThickness = 1, 0, 6
    paint(resultScroll, "ScrollBarImageColor3", "edge")
    resultScroll.Parent = frame
    local resultBox = newBox(box(resultScroll), { conns = o.conns }, 0, 10, false)
    resultBox:list({ items = function() return found end, empty = "Nothing found", emptyHelp = "Try another word, for example attack, city or server" })
    -- sections: big choice under the title
    local chips = {}
    for i, s in ipairs(o.sections or {}) do
      local b = press(frame, "bg", 6, function() g.section = s[1] end, o.conns)
      b.TextSize = 15
      chips[i] = { b = b, key = s[1], text = s[2] }
    end
    local empty = label(frame, 14, "soft")   -- shown while a section starts, or when it could not
    empty.TextWrapped, empty.TextYAlignment = true, Enum.TextYAlignment.Top
    local tab = press(gui, "text", 6, function() g.visible = true end, o.conns)
    tab.Font, tab.TextSize, tab.Text = BOLD, 14, o.title
    paint(tab, "TextColor3", "bg")
    tab.Position, tab.Size = UDim2.new(o.x or 0.5, 8, o.y or 0.1, 0), UDim2.fromOffset(#o.title * 9 + 24, 34)
    -- resize grip
    local grip, drag = press(frame, nil, nil, function() end, o.conns), nil
    grip.Name, grip.ZIndex = "Grip", 50
    local g1, g2 = box(grip, "edge"), box(grip, "edge")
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
        if os.clock() - key.downAt <= 0.6 then g.visible = not g.visible end
        key.downAt = nil
      end
    end))
    local scaler = Instance.new("UIScale")
    scaler.Parent = frame
    local placed, zoom

    -- one part = one tool inside this window. part.visible: is it the thing on screen now?
    function g.part(key2, po)
      local root = box(frame)
      local win = setmetatable({ conns = po.conns, tab = po.tabs and po.tabs[1][1] or "main", pages = {}, found = {}, gui = root, root = root, o = po }, {
        __index = function(_, k) if k == "visible" then return g.visible and g.section == key2 end end,
        __newindex = function(t, k, v) if k == "visible" then g.visible = v if v then g.section = key2 end else rawset(t, k, v) end end })
      local tabs = {}
      for i, t in ipairs(po.tabs or {}) do
        local b = press(root, "bg", nil, function() win.tab = t[1] end, po.conns)
        b.TextSize = 15
        tabs[i] = { b = b, bar = box(b, "text"), key = t[1], text = t[2] }
      end
      local tabLine = box(root, "line")
      function win.page(name)
        name = name or "main"
        if win.pages[name] then return win.pages[name].body end
        local s = Instance.new("ScrollingFrame")
        s.BackgroundTransparency, s.BorderSizePixel, s.ScrollBarThickness = 1, 0, 6
        paint(s, "ScrollBarImageColor3", "edge")
        s.Parent = root
        local body = newBox(box(s), win, 0, 10, false)
        body.page = name
        win.pages[name] = { scroll = s, body = body }
        return body
      end
      local footLine, foot = box(root, "line"), box(root)
      win.footer = newBox(foot, win, 0, 8, false)
      function win.draw(w, h)
        local locked = po.lock ~= nil and po.lock() == true
        local y, n = 0, #tabs
        for i, t in ipairs(tabs) do
          put(t.b, "Visible", not locked)
          local on = t.key == win.tab
          local tw = (w - 28) / n
          place(t.b, 14 + (i - 1) * tw, y, tw, 27)
          put(t.b, "Text", read(t.text))
          put(t.b, "Font", on and BOLD or REG)
          paint(t.b, "TextColor3", on and "text" or "meta")
          put(t.bar, "Visible", on)
          place(t.bar, 0, 26, tw, 2)
        end
        put(tabLine, "Visible", n > 0 and not locked)
        if n > 0 and not locked then place(tabLine, 14, y + 27, w - 28, 1) y += 28 end
        local fh = locked and 0 or win.footer:layout(w - 28)
        put(foot, "Visible", fh > 0)
        put(footLine, "Visible", fh > 0)
        local bottom = h
        if fh > 0 then
          place(foot, 14, h - fh - 14, w - 28, fh)
          bottom = h - fh - 26
          place(footLine, 14, bottom, w - 28, 1)
        end
        local active = locked and "lock" or win.tab
        for name, p in pairs(win.pages) do
          put(p.scroll, "Visible", name == active)
          if name == active then
            place(p.scroll, 0, y, w, math.max(bottom - y, 10))
            local ch = p.body:layout(w - 28)
            place(p.body.root, 14, 10, w - 28, ch)
            if cache[p.scroll].canvas ~= ch then cache[p.scroll].canvas = ch p.scroll.CanvasSize = UDim2.fromOffset(0, ch + 20) end
          end
        end
      end
      function win.run() win.ready = true end   -- everything is described: may be drawn now
      g.parts[key2] = win
      return win
    end
    function g.ui(key2) return setmetatable({ window = function(po) return g.part(key2, po) end }, { __index = U }) end

    function g.refresh()
      local far = G.BC_JUMP   -- asked for from the main menu
      if far and far.gui == o.name then g.jump, G.BC_JUMP, g.visible = far, nil, true end
      local room = gui.AbsoluteSize
      local rw, rh = room.X > 100 and room.X or 1280, room.Y > 100 and room.Y or 720
      zoom = math.min(G.BC_UI_SIZE, (rw - 12) / 340)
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
      put(frame, "Visible", g.visible)
      if cache[frame].fw ~= w or cache[frame].fh ~= h then cache[frame].fw, cache[frame].fh = w, h frame.Size = UDim2.fromOffset(w, h) end
      put(tab, "Visible", not g.visible and not UISvc.KeyboardEnabled)
      if not g.visible then return end
      local open = g.parts[g.section]
      open = open and open.ready and open or nil
      place(title, 14, 10, w - 170, 24)
      place(sub, 14, 34, w - 28, 17)
      put(sub, "Text", open and open.o.sub and open.o.sub() or "")
      place(hide, w - 62, 10, 48, 24)
      place(keyBtn, w - 148, 10, 80, 24)
      put(keyBtn, "Text", key.listening and "Press a key" or os.clock() < key.blockedUntil and "Key in use" or "Key: " .. (key.name == "LeftAlt" and "Alt" or key.name))
      local y, n = 56, #chips
      if g.wipe then g.wipe = nil query:ReleaseFocus() query.Text = "" end
      local text = query.Text:match("^%s*(.-)%s*$")
      local searching = text ~= ""
      place(query, 14, y, w - 28 - (searching and 62 or 0), 28)
      put(wipe, "Visible", searching)
      place(wipe, w - 70, y, 56, 28)
      y += 34
      local jump = g.jump
      if jump then
        g.section = jump.section
        local p = g.parts[jump.section]
        if p and p.ready then
          g.jump = nil
          if jump.page and p.pages[jump.page] then p.tab = jump.page end
          for _, e in ipairs(p.found) do if e.go and e.page == jump.page and not e.items and tostring(read(e.label)) == jump.title then pcall(e.go) break end end
        end
      end
      for i, c in ipairs(chips) do
        local on = c.key == g.section
        local each = (w - 28 - (n - 1) * 4) / n
        place(c.b, 14 + (i - 1) * (each + 4), y + 2, each, 30)
        put(c.b, "Text", c.text)
        put(c.b, "Font", on and BOLD or REG)
        paint(c.b, "BackgroundColor3", on and "raised" or "panel")
        paint(c.b, "TextColor3", on and "text" or "soft")
      end
      if n > 0 then y += 40 end
      put(resultScroll, "Visible", searching)
      if searching then
        if text ~= foundFor or os.clock() - foundAt > 1 then found, foundFor, foundAt = results(text), text, os.clock() end
        open = nil
        place(resultScroll, 0, y, w, math.max(h - y, 10))
        local rh2 = resultBox:layout(w - 28)
        place(resultBox.root, 14, 6, w - 28, rh2)
        if cache[resultScroll].canvas ~= rh2 then cache[resultScroll].canvas = rh2 resultScroll.CanvasSize = UDim2.fromOffset(0, rh2 + 20) end
      end
      for k, p in pairs(g.parts) do
        local on = p == open
        put(p.root, "Visible", on)
        if on then
          place(p.root, 0, y, w, h - y)
          p.draw(w, h - y)
        end
      end
      put(empty, "Visible", open == nil and not searching)
      put(empty, "Text", g.failed[g.section] and "This part could not start: " .. g.failed[g.section] or "Starting...")
      place(empty, 16, y + 14, w - 32, 200)
      place(grip, w - 22, h - 22, 22, 22)
      place(g1, 4, 14, 12, 2)
      place(g2, 14, 4, 2, 12)
    end
    function g.run()   -- the panel loop
      gui.Parent = GUI_PARENT
      task.spawn(function()
        local lastError
        local function try(fn)
          local ok, err = pcall(fn)
          if ok then return end
          pcall(function() sub.Text = "Panel error: " .. tostring(err) cache[sub] = nil end)
          if lastError ~= err then lastError = err warn("[BC panel] " .. tostring(err)) end
        end
        while o.current() and gui.Parent do
          pcall(applyLight)
          pcall(applyFast)
          for k, fn in pairs(g.start) do   -- opened for the first time (or all of them after a rejoin)
            if not g.started[k] and (k == g.section and g.visible or o.resume) then
              g.started[k] = true
              task.spawn(function()
                local ok, err = pcall(fn)
                if not ok then g.failed[k] = tostring(err) warn("[BC " .. k .. "] " .. tostring(err)) end
              end)
            end
          end
          try(g.refresh)
          for _, p in pairs(g.parts) do if p.ready and p.o.tick and p.o.current() then try(p.o.tick) end end
          task.wait(drag and 0.03 or 0.12)
        end
        for _, p in pairs(g.parts) do if p.o.closed then pcall(p.o.closed) end end
      end)
    end
    return g
  end
  -- a window with a single tool
  function U.window(o)
    local g = U.group(o)
    local win = g.part("main", o)
    win.gui, win.frame = g.gui, g.frame
    win.run = function() win.ready = true g.run() end
    win.refresh = g.refresh
    return win
  end
  return U
end)()
-- ===== end of BC UI KIT =====
local INDEX = {   -- window key, window name, section, page, title, words, path
  { "BC_WAR", "BCWar", "attack", "attack", "Enemy", "", "War  >  Attack  >  Attack" },
  { "BC_WAR", "BCWar", "attack", "attack", "City targets", "", "War  >  Attack  >  Attack" },
  { "BC_WAR", "BCWar", "attack", "attack", "War", "", "War  >  Attack  >  Attack" },
  { "BC_WAR", "BCWar", "attack", "attack", "Status", "", "War  >  Attack  >  Attack" },
  { "BC_WAR", "BCWar", "attack", "attack", "Score", "", "War  >  Attack  >  Attack" },
  { "BC_WAR", "BCWar", "attack", "attack", "What do you fight for?", "", "War  >  Attack  >  Attack" },
  { "BC_WAR", "BCWar", "attack", "attack", "Whose units", "units in the middle tengah pasukan Troops and vehicles on the main island. You do not need to declare war. Allies are never listed.", "War  >  Attack  >  Attack" },
  { "BC_WAR", "BCWar", "attack", "attack", "See the middle from here", "Loads the units there without the missile camera. Turn it off if your own city starts to disappear", "War  >  Attack  >  Attack" },
  { "BC_WAR", "BCWar", "attack", "attack", "Weapons to use", "Only the ticked ones fire. Missiles arrive sooner, drones are cheaper.", "War  >  Attack  >  Attack" },
  { "BC_WAR", "BCWar", "attack", "attack", "How to attack", "", "War  >  Attack  >  Attack" },
  { "BC_WAR", "BCWar", "attack", "attack", "Keep attacking", "loop nonstop terus", "War  >  Attack  >  Attack" },
  { "BC_WAR", "BCWar", "attack", "attack", "Wait between attacks", "Seconds. Short means more hits on the same unit", "War  >  Attack  >  Attack" },
  { "BC_WAR", "BCWar", "attack", "attack", "Shots at each unit", "", "War  >  Attack  >  Attack" },
  { "BC_WAR", "BCWar", "attack", "attack", "Skip moving units", "Missiles fly to a spot and need about a minute, a moving unit is gone by then", "War  >  Attack  >  Attack" },
  { "BC_WAR", "BCWar", "attack", "attack", "What to hit first", "", "War  >  Attack  >  Attack" },
  { "BC_WAR", "BCWar", "attack", "attack", "Focus the first 2 waves", "spam fokus warehouse gudang", "War  >  Attack  >  Attack" },
  { "BC_WAR", "BCWar", "attack", "attack", "Hit one spot instead", "", "War  >  Attack  >  Attack" },
  { "BC_WAR", "BCWar", "attack", "attack", "Activity", "", "War  >  Attack  >  Attack" },
  { "BC_WAR", "BCWar", "attack", "plan", "Attack plan", "All lines from top to bottom are one wave.", "War  >  Attack  >  Plan" },
  { "BC_WAR", "BCWar", "attack", "plan", "Lines", "", "War  >  Attack  >  Plan" },
  { "BC_WAR", "BCWar", "attack", "plan", "Timing", "", "War  >  Attack  >  Plan" },
  { "BC_WAR", "BCWar", "attack", "plan", "Pause between lines", "In seconds", "War  >  Attack  >  Plan" },
  { "BC_WAR", "BCWar", "attack", "plan", "Repeat the plan", "Wave after wave until you stop. Off: only one wave", "War  >  Attack  >  Plan" },
  { "BC_WAR", "BCWar", "attack", "plan", "Spread the hits", "", "War  >  Attack  >  Plan" },
  { "BC_WAR", "BCWar", "attack", "jets", "Send my jets", "jet pesawat f-16 harm glide amraam awacs e-7 air to air They join your attack on a city: HARM on radar, then bombs, then air to air. Equip them in Production, Airfields.", "War  >  Attack  >  Jets" },
  { "BC_WAR", "BCWar", "attack", "jets", "Jets join the attack", "Every armed jet goes, none stays at home", "War  >  Attack  >  Jets" },
  { "BC_WAR", "BCWar", "attack", "jets", "Go in after wave", "1 wave = the whole plan once. 0 = at once", "War  >  Attack  >  Jets" },
  { "BC_WAR", "BCWar", "attack", "jets", "Take off at once", "When a war is declared or your attack starts. They wait over your city, one runway means one by one", "War  >  Attack  >  Jets" },
  { "BC_WAR", "BCWar", "attack", "jets", "AWACS behind them", "", "War  >  Attack  >  Jets" },
  { "BC_WAR", "BCWar", "attack", "jets", "Help my troops", "ground air support bantuan udara pasukan zona capture a-10 b-52 gun While Capture runs, jets circle over your chosen zones. Cannon on troops, bombs on vehicles, HARM only on air-defence vehicles, AMRAAM on enemy helis. No war needed.", "War  >  Attack  >  Jets" },
  { "BC_WAR", "BCWar", "attack", "jets", "Air support for Capture", "No bombs near your own or allied troops. A B-52 only fires from far away", "War  >  Attack  >  Jets" },
  { "BC_WAR", "BCWar", "attack", "jets", "Bomb Stingers and Avengers first", "stinger avenger bom jet sead anti air They shoot your helis and planes down. Off: jets take every enemy as it comes", "War  >  Attack  >  Jets" },
  { "BC_WAR", "BCWar", "attack", "jets", "Jets over the zones", "The others stay parked until one has to go home", "War  >  Attack  >  Jets" },
  { "BC_WAR", "BCWar", "attack", "jets", "Right now", "", "War  >  Attack  >  Jets" },
  { "BC_WAR", "BCWar", "attack", "jets", "Armed jets", "", "War  >  Attack  >  Jets" },
  { "BC_WAR", "BCWar", "attack", "jets", "HARM", "", "War  >  Attack  >  Jets" },
  { "BC_WAR", "BCWar", "attack", "jets", "Bombs", "", "War  >  Attack  >  Jets" },
  { "BC_WAR", "BCWar", "attack", "jets", "AMRAAM", "", "War  >  Attack  >  Jets" },
  { "BC_WAR", "BCWar", "attack", "jets", "Enemy radar left", "", "War  >  Attack  >  Jets" },
  { "BC_WAR", "BCWar", "attack", "jets", "Enemy aircraft in the air", "", "War  >  Attack  >  Jets" },
  { "BC_WAR", "BCWar", "attack", "auto", "Cyber", "cyber hack retas radar air defense lag break in evict Needs a Cyber Command, defending works better with a Cyber Defence building.", "War  >  Attack  >  Auto" },
  { "BC_WAR", "BCWar", "attack", "auto", "Show my Cyber buildings", "esp cyber posisi lokasi A label over Cyber Command and Cyber Defence, visible through walls", "War  >  Attack  >  Auto" },
  { "BC_WAR", "BCWar", "attack", "auto", "Slow their air defence", "Breaks in, then halves the speed of their air defence just when most of your missiles land. About $14,000 and 17 electronics", "War  >  Attack  >  Auto" },
  { "BC_WAR", "BCWar", "attack", "auto", "Defend my network", "Throws intruders out, repairs, strikes back at traced attackers. Searches every 2 minutes in a war", "War  >  Attack  >  Auto" },
  { "BC_WAR", "BCWar", "attack", "auto", "Defence", "", "War  >  Attack  >  Auto" },
  { "BC_WAR", "BCWar", "attack", "auto", "Strike back", "", "War  >  Attack  >  Auto" },
  { "BC_WAR", "BCWar", "attack", "auto", "Repair buildings", "", "War  >  Attack  >  Auto" },
  { "BC_WAR", "BCWar", "attack", "auto", "Sink enemy ships", "Fires anti-ship missiles at ships in range", "War  >  Attack  >  Auto" },
  { "BC_WAR", "BCWar", "attack", "auto", "Ship range", "In studs, from your launchers", "War  >  Attack  >  Auto" },
  { "BC_WAR", "BCWar", "attack", "auto", "During an attack", "", "War  >  Attack  >  Auto" },
  { "BC_WAR", "BCWar", "attack", "auto", "Your warships", "", "War  >  Attack  >  Auto" },
  { "BC_WAR", "BCWar", "attack", "auto", "Hold the camera on the enemy", "Keeps the city loaded while missiles fly", "War  >  Attack  >  Auto" },
  { "BC_WAR", "BCWar", "attack", "auto", "War", "", "War  >  Attack  >  Auto" },
  { "BC_WAR", "BCWar", "attack", "auto", "Surrender when losing", "", "War  >  Attack  >  Auto" },
  { "BC_WAR", "BCWar", "attack", "auto", "Enemy lead", "In war points", "War  >  Attack  >  Auto" },
  { "BC_WAR", "BCWar", "capture", "troops", "Back", "", "War  >  Capture  >  Troops" },
  { "BC_WAR", "BCWar", "capture", "zones", "Choose these", "", "War  >  Capture  >  Zones" },
  { "BC_WAR", "BCWar", "capture", "zones", "Clear these", "", "War  >  Capture  >  Zones" },
  { "BC_WAR", "BCWar", "capture", "helis", "Helis for each zone", "", "War  >  Capture  >  Helis" },
  { "BC_WAR", "BCWar", "capture", "helis", "6 helis each", "", "War  >  Capture  >  Helis" },
  { "BC_WAR", "BCWar", "capture", "helis", "All automatic", "", "War  >  Capture  >  Helis" },
  { "BC_WAR", "BCWar", "capture", "helis", "Where they land", "", "War  >  Capture  >  Helis" },
  { "BC_WAR", "BCWar", "capture", "helis", "Smart landing", "smart landing pojok aman pendaratan darat air Enemies in the zone: helis and planes land on dry ground away from them, the group gathers there and advances together. Nobody there: straight into the zone", "War  >  Capture  >  Helis" },
  { "BC_WAR", "BCWar", "capture", "helis", "Before the helis fly", "Looks at the zone first. Empty: the helis go. Enemies inside: missiles first, then a 5 minute wait.", "War  >  Capture  >  Helis" },
  { "BC_WAR", "BCWar", "capture", "helis", "Clear the zone first", "mrbm srbm auto capture tembak", "War  >  Capture  >  Helis" },
  { "BC_WAR", "BCWar", "capture", "helis", "Look for ships after", "Failed drops at an empty zone", "War  >  Capture  >  Helis" },
  { "BC_WAR", "BCWar", "capture", "helis", "No zone chosen yet", "Choose zones in the Zones tab first. Then set here how many helis drop at each one.", "War  >  Capture  >  Helis" },
  { "BC_WAR", "BCWar", "map", "map", "Whose units and buildings", "", "War  >  Map & ESP  >  Labels" },
  { "BC_WAR", "BCWar", "map", "map", "Show everyone", "", "War  >  Map & ESP  >  Labels" },
  { "BC_WAR", "BCWar", "map", "map", "Unit ESP", "", "War  >  Map & ESP  >  Labels" },
  { "BC_WAR", "BCWar", "map", "map", "Show troops, vehicles, helis and ships", "unit esp pasukan Name, owner and distance. Red enemy, blue ally, pink hidden recon", "War  >  Map & ESP  >  Labels" },
  { "BC_WAR", "BCWar", "map", "map", "See the middle from here", "Loads the units there without the missile camera. Turn it off if your own city starts to disappear", "War  >  Map & ESP  >  Labels" },
  { "BC_WAR", "BCWar", "map", "map", "Building labels", "", "War  >  Map & ESP  >  Labels" },
  { "BC_WAR", "BCWar", "map", "map", "Show labels", "Marks enemy buildings and ships on your screen", "War  >  Map & ESP  >  Labels" },
  { "BC_WAR", "BCWar", "map", "map", "Show my own", "", "War  >  Map & ESP  >  Labels" },
  { "BC_WAR", "BCWar", "map", "map", "Hide destroyed", "", "War  >  Map & ESP  >  Labels" },
  { "BC_WAR", "BCWar", "map", "map", "What to mark", "Also decides what the missile tab may target.", "War  >  Map & ESP  >  Labels" },
  { "BC_WAR", "BCWar", "map", "map", "Loading", "", "War  >  Map & ESP  >  Labels" },
  { "BC_WAR", "BCWar", "map", "map", "Load far cities", "auto load all city muat semua kota", "War  >  Map & ESP  >  Labels" },
  { "BC_WAR", "BCWar", "map", "map", "Scan everything now", "", "War  >  Map & ESP  >  Labels" },
  { "BC_WAR", "BCWar", "map", "missiles", "Mark targets", "Open missile targeting in the game and choose the ammo. Then mark here. Air defence comes first, then hypersonic launchers.", "War  >  Map & ESP  >  Mark for missiles" },
  { "BC_WAR", "BCWar", "map", "missiles", "Enemy base", "", "War  >  Map & ESP  >  Mark for missiles" },
  { "BC_WAR", "BCWar", "map", "missiles", "Most targets to mark", "Empty = as many as fit", "War  >  Map & ESP  >  Mark for missiles" },
  { "BC_WAR", "BCWar", "map", "missiles", "Fill every slot", "Marks the same targets again when slots are left", "War  >  Map & ESP  >  Mark for missiles" },
  { "BC_WAR", "BCWar", "intel", "main", "What everyone owns", "intel stok stock espionage musuh interceptor Live, no espionage needed. Click a country for the full list.", "War  >  Intel" },
  { "BC_WAR", "BCWar", "intel", "main", "Allies", "", "War  >  Intel" },
  { "BC_WAR", "BCWar", "intel", "main", "Back", "", "War  >  Intel" },
  { "BC_WAR", "BCWar", "intel", "main", "Attack this country", "", "War  >  Intel" },
  { "BC_PRODUCTION", "BCProduction", "order", "targets", "Weapons with a target", "Clear a box to stop ordering that weapon.", "Production  >  Order weapons  >  Targets" },
  { "BC_PRODUCTION", "BCProduction", "order", "targets", "Factories", "", "Production  >  Order weapons  >  Targets" },
  { "BC_PRODUCTION", "BCProduction", "order", "targets", "Longest queue per factory", "1 to 50", "Production  >  Order weapons  >  Targets" },
  { "BC_PRODUCTION", "BCProduction", "factories", "main", "Being produced", "Tick what should stop.", "Production  >  Factories" },
  { "BC_PRODUCTION", "BCProduction", "factories", "main", "Start again", "", "Production  >  Factories" },
  { "BC_PRODUCTION", "BCProduction", "factories", "main", "Start all factories", "resume idle", "Production  >  Factories" },
  { "BC_PRODUCTION", "BCProduction", "factories", "main", "Upgrade", "", "Production  >  Factories" },
  { "BC_PRODUCTION", "BCProduction", "factories", "main", "Upgrade all industry", "Factories, refineries, pumps, mines and steel to the highest level. Costs game money", "Production  >  Factories" },
  { "BC_PRODUCTION", "BCProduction", "factories", "main", "Upgrade all shops", "commercial toko kantor building Shops, offices and other commercial buildings to level 10. The first click only shows the price", "Production  >  Factories" },
  { "BC_PRODUCTION", "BCProduction", "air", "main", "Where", "jet apron hangar helipad airport pesawat bandara Only finished buildings count.", "Production  >  Airfields" },
  { "BC_PRODUCTION", "BCProduction", "air", "main", "Which aircraft", "bomber fighter jet b-52 f-35 f-15 f-16 a-10 Mix as many kinds as you like. Click one to set how many and its equipment. They come from your stock.", "Production  >  Airfields" },
  { "BC_PRODUCTION", "BCProduction", "air", "main", "Back to all aircraft", "", "Production  >  Airfields" },
  { "BC_PRODUCTION", "BCProduction", "air", "main", "How many", "In total, those already there count", "Production  >  Airfields" },
  { "BC_PRODUCTION", "BCProduction", "air", "main", "One more", "", "Production  >  Airfields" },
  { "BC_PRODUCTION", "BCProduction", "air", "main", "Fill the rest", "", "Production  >  Airfields" },
  { "BC_PRODUCTION", "BCProduction", "air", "main", "None", "", "Production  >  Airfields" },
  { "BC_PRODUCTION", "BCProduction", "air", "main", "Its weapons", "loadout peralatan senjata bom amraam jdam harm alcm custom", "Production  >  Airfields" },
  { "BC_PRODUCTION", "BCProduction", "air", "main", "Back to all places", "", "Production  >  Airfields" },
  { "BC_PRODUCTION", "BCProduction", "air", "main", "Replace aircraft outside the plan", "When no place is empty. They are scrapped for half their price", "Production  >  Airfields" },
  { "BC_CITY", "BCCity", "plan", "build", "Stage", "Build them in this order. Finished parts are skipped.", "City  >  City plan  >  Build" },
  { "BC_CITY", "BCCity", "plan", "build", "Preview", "", "City  >  City plan  >  Build" },
  { "BC_CITY", "BCCity", "plan", "build", "Show in the world", "", "City  >  City plan  >  Build" },
  { "BC_CITY", "BCCity", "plan", "build", "Hide", "", "City  >  City plan  >  Build" },
  { "BC_CITY", "BCCity", "plan", "build", "Show every tree", "Off shows only some trees, which is lighter", "City  >  City plan  >  Build" },
  { "BC_CITY", "BCCity", "plan", "build", "Move my old buildings first", "Saves money: old ones move to their new spot, the rest is bought", "City  >  City plan  >  Build" },
  { "BC_CITY", "BCCity", "plan", "fix", "When something did not get built", "", "City  >  City plan  >  Fix" },
  { "BC_CITY", "BCCity", "plan", "fix", "Mark what is missing", "Red boxes with names on every empty spot of this stage", "City  >  City plan  >  Fix" },
  { "BC_CITY", "BCCity", "plan", "fix", "Skip the missing ones", "For spots that can never be built. They are not tried again", "City  >  City plan  >  Fix" },
  { "BC_CITY", "BCCity", "plan", "fix", "Start this stage over", "The next build tries every spot again", "City  >  City plan  >  Fix" },
  { "BC_CITY", "BCCity", "plan", "clean", "Make room", "The first click only counts. Click again within 20 seconds to do it. It cannot be undone.", "City  >  City plan  >  Clean up" },
  { "BC_CITY", "BCCity", "plan", "clean", "Old roads in the way", "Only roads that block the chosen stage", "City  >  City plan  >  Clean up" },
  { "BC_CITY", "BCCity", "plan", "clean", "Old buildings", "Keeps industry, mines, power and military", "City  >  City plan  >  Clean up" },
  { "BC_CITY", "BCCity", "plan", "clean", "Old solar panels", "Only those outside the plan", "City  >  City plan  >  Clean up" },
  { "BC_CITY", "BCCity", "plan", "clean", "All trees", "Stage 4 plants them again", "City  >  City plan  >  Clean up" },
  { "BC_CITY", "BCCity", "plan", "clean", "Everything outside the plan", "Also military and ports", "City  >  City plan  >  Clean up" },
  { "BC_CITY", "BCCity", "plan", "clean", "Keep instead", "", "City  >  City plan  >  Clean up" },
  { "BC_CITY", "BCCity", "plan", "clean", "Park old industry", "Moves old industry and mines to a free spot for now. Click twice", "City  >  City plan  >  Clean up" },
  { "BC_CITY", "BCCity", "plan", "tools", "City", "", "City  >  City plan  >  Tools" },
  { "BC_CITY", "BCCity", "plan", "tools", "Upgrade police and fire", "All stations to the highest level. Upkeep goes up. Click twice", "City  >  City plan  >  Tools" },
  { "BC_CITY", "BCCity", "plan", "tools", "Coordinates", "", "City  >  City plan  >  Tools" },
  { "BC_CITY", "BCCity", "plan", "tools", "Copy spots I click", "Click the ground. Spots are saved in bc_rencana_titik.txt", "City  >  City plan  >  Tools" },
  { "BC_CITY", "BCCity", "plan", "tools", "Activity", "", "City  >  City plan  >  Tools" },
  { "BC_CITY", "BCCity", "plan", "tools", "Build all", "", "City  >  City plan  >  Tools" },
  { "BC_CITY", "BCCity", "plan", "tools", "Stop", "", "City  >  City plan  >  Tools" },
  { "BC_CITY", "BCCity", "blueprint", "main", "Progress", "", "City  >  Blueprint" },
  { "BC_CITY", "BCCity", "blueprint", "main", "Position on your land", "", "City  >  Blueprint" },
  { "BC_CITY", "BCCity", "blueprint", "main", "Show preview", "", "City  >  Blueprint" },
  { "BC_CITY", "BCCity", "blueprint", "main", "Rotation", "", "City  >  Blueprint" },
  { "BC_CITY", "BCCity", "blueprint", "main", "Find the sea", "Turns the city so the harbour side meets the water", "City  >  Blueprint" },
  { "BC_CITY", "BCCity", "blueprint", "main", "Mirror", "Swaps left and right", "City  >  Blueprint" },
  { "BC_CITY", "BCCity", "blueprint", "main", "Turn buildings around", "Use this when buildings face away from the sea", "City  >  Blueprint" },
  { "BC_CITY", "BCCity", "blueprint", "main", "While it builds", "", "City  >  Blueprint" },
  { "BC_CITY", "BCCity", "blueprint", "main", "Light mode", "Stops drawing the 3D world so the PC stays cool. Building goes on", "City  >  Blueprint" },
  { "BC_CITY", "BCCity", "blueprint", "main", "Activity", "", "City  >  Blueprint" },
  { "BC_TRADE", "BCTrade", "main", "ship", "Send all my ships to", "auto ship to kirim kapal pelabuhan player One click sets every trade agreement and keeps it that way, also after a rejoin. Players pay 30% more than the nations.", "Trade  >  Ship to" },
  { "BC_TRADE", "BCTrade", "main", "ship", "Your agreements", "", "Trade  >  Ship to" },
  { "BC_TRADE", "BCTrade", "main", "buy", "Buy at any price", "semua harga any price berapa pun On: lowest and highest price are ignored", "Trade  >  Buy cheap" },
  { "BC_TRADE", "BCTrade", "main", "buy", "Lowest price", "In percent. Cheaper listings are left alone", "Trade  >  Buy cheap" },
  { "BC_TRADE", "BCTrade", "main", "buy", "Limits", "", "Trade  >  Buy cheap" },
  { "BC_TRADE", "BCTrade", "main", "buy", "Spend at most", "", "Trade  >  Buy cheap" },
  { "BC_TRADE", "BCTrade", "main", "buy", "Bought goods are for your own buildings only, the game does not let you sell them again. You need a working port, and at most 5 deliveries run at once.", "", "Trade  >  Buy cheap" },
  { "BC_TRADE", "BCTrade", "main", "buy", "On the way", "", "Trade  >  Buy cheap" },
  { "BC_TRADE", "BCTrade", "main", "sell", "Limits", "", "Trade  >  Sell" },
  { "BC_TRADE", "BCTrade", "main", "sell", "Keep in stock", "Units of every chosen item that are never sold", "Trade  >  Sell" },
  { "BC_SETTINGS", "BCSettings", "main", "shuffle", "Shuffle candidates", "Shuffles your City Hall candidates until one you ticked shows up, then stops.", "Settings  >  Shuffle" },
  { "BC_SETTINGS", "BCSettings", "main", "shuffle", "Stop when I get", "", "Settings  >  Shuffle" },
  { "BC_SETTINGS", "BCSettings", "main", "shuffle", "5 star of an ideology", "", "Settings  >  Shuffle" },
  { "BC_SETTINGS", "BCSettings", "main", "shuffle", "So far", "", "Settings  >  Shuffle" },
  { "BC_SETTINGS", "BCSettings", "main", "shuffle", "Shuffles", "", "Settings  >  Shuffle" },
  { "BC_SETTINGS", "BCSettings", "main", "shuffle", "Political power spent", "", "Settings  >  Shuffle" },
  { "BC_SETTINGS", "BCSettings", "main", "shuffle", "Political power left", "", "Settings  >  Shuffle" },
  { "BC_SETTINGS", "BCSettings", "main", "shuffle", "Failed", "", "Settings  >  Shuffle" },
  { "BC_SETTINGS", "BCSettings", "main", "shuffle", "City Hall", "", "Settings  >  Shuffle" },
  { "BC_SETTINGS", "BCSettings", "main", "shuffle", "Tell me on Discord", "", "Settings  >  Shuffle" },
  { "BC_SETTINGS", "BCSettings", "main", "shuffle", "Webhook", "", "Settings  >  Shuffle" },
  { "BC_SETTINGS", "BCSettings", "main", "shuffle", "Send a test message", "", "Settings  >  Shuffle" },
  { "BC_SETTINGS", "BCSettings", "main", "shuffle", "History", "", "Settings  >  Shuffle" },
  { "BC_SETTINGS", "BCSettings", "main", "shuffle", "Clear statistics", "", "Settings  >  Shuffle" },
  { "BC_SETTINGS", "BCSettings", "main", "general", "Comfort", "", "Settings  >  Comfort" },
  { "BC_SETTINGS", "BCSettings", "main", "general", "Stay in the game", "anti afk", "Settings  >  Comfort" },
  { "BC_SETTINGS", "BCSettings", "main", "general", "Leave when a faction joins", "auto leave black aurum keluar", "Settings  >  Comfort" },
  { "BC_SETTINGS", "BCSettings", "main", "general", "Factions", "Separate names with a comma", "Settings  >  Comfort" },
  { "BC_SETTINGS", "BCSettings", "main", "general", "Surrender when attacked", "menyerah declare war perang", "Settings  >  Comfort" },
  { "BC_SETTINGS", "BCSettings", "main", "general", "Quiet server", "hop pindah sepi", "Settings  >  Comfort" },
  { "BC_SETTINGS", "BCSettings", "main", "general", "Hide buildings", "hide city kota sembunyikan lag", "Settings  >  Comfort" },
  { "BC_SETTINGS", "BCSettings", "main", "general", "Missile smoke and effects", "asap smoke missile effects efek rudal lag Less to draw means a smoother game. Works while the War window is loaded", "Settings  >  Comfort" }
}
-- ===== panel =====
local win
win = UI.window({ name = "BCMain", title = "Build and Conquer", order = 70, x = 0.36, y = 0.12, w = 460, h = 780, conns = conns, current = current, keyFile = "bc_key_main.txt",
  search = function()   -- every row of every window; a click loads the window if needed and goes there
    local rows = {}
    for i, e in ipairs(INDEX) do
      rows[i] = { title = e[5], words = e[6], path = e[7], click = function()
        for _, t in ipairs(SCRIPTS) do if t.key == e[1] and not loaded(t) and not t.busy then t.want = "load" end end
        G.BC_JUMP = { gui = e[2], section = e[3], page = e[4], title = e[5] }
      end }
    end
    return rows
  end,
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
      pcall(writefile, "bc_ui_size.txt", tostring(G.BC_UI_SIZE))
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
  s:choice({ label = "Text size", options = { { 0.88, "Small" }, { 1, "Normal" }, { 1.2, "Large" }, { 1.4, "Largest" } }, get = function() return G.BC_UI_SIZE end, pick = function(k) G.BC_UI_SIZE, V.write = k, true end })
  s:toggle({ label = "Fast graphics", find = "lag fps ringan grafik", help = "Lowest graphics: no shadows or smoke, less detail far away. More FPS", get = function() return G.BC_FAST end, click = function() UI.setFast(not G.BC_FAST) end })
  s:toggle({ label = "Light mode", find = "lag fps ringan", help = "Stops drawing the 3D world so the PC stays cool. Everything keeps running", get = function() return G.BC_LIGHT end, click = function() UI.setLight(not G.BC_LIGHT) end })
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
