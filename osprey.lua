-- Build and Conquer: AUTO CAPTURE OSPREY. INTERNAL (Potassium). Panel: 1 pasukan, 2 zona, 3 MULAI / STOP.
-- Tiap helipad darat: spawn Osprey dari stok -> naikkan 2 unit dari Barracks (jenis dipilih per helipad) -> terbang ke
-- zona yang dicentang -> pasukan turun, Defend, menyebar (tambang / ladang minyak: berkeliling lingkaran) -> Osprey pulang -> ulang sampai semua milikmu.
-- Oil rig tidak ikut (hanya kapal yang bisa). Zona jauh dimuat sendiri. Log: bc_osprey_log.txt.
if game.GameId ~= 10757247806 and game.PlaceId ~= 128932993700586 then return end
local G = (getgenv and getgenv()) or _G
G.BC_RELOAD = G.BC_RELOAD or {}
G.BC_RELOAD["osprey.lua"] = true
if not G.BC_UTIL and not G.BC_UTIL_LOADING then
  G.BC_UTIL_LOADING = true
  task.spawn(function()
    pcall(function() loadstring(game:HttpGet("https://raw.githubusercontent.com/AnotherUserU/bc-datamine/main/util.lua"))() end)
    G.BC_UTIL_LOADING = nil
  end)
end
if G.BC_OSPREY then pcall(G.BC_OSPREY.stop) G.BC_OSPREY = nil end
local RUN_ID = ("%04x"):format(math.random(0, 0xffff))
G.BCOspreyRun = RUN_ID
local alive = true
local function current() return alive and G.BCOspreyRun == RUN_ID end

-- ===== choices (saved): pads[padKey] = squad id or "off" (nil = not chosen yet), zones[zoneKey] = true =====
local Http = game:GetService("HttpService")
local CHOICE_FILE, MAX_PITS = "bc_osprey_pilihan.json", 2   -- rare metal pits: the 2nd pays half, a 3rd nothing
local C = { pads = {}, zones = {} }
pcall(function()
  local d = Http:JSONDecode(readfile(CHOICE_FILE))
  if type(d) == "table" then
    if type(d.pads) == "table" then C.pads = d.pads end
    if type(d.zones) == "table" then C.zones = d.zones end
    for k, off in pairs(type(d.skip) == "table" and d.skip or {}) do if off == false then C.zones[k] = true end end   -- older file
  end
end)
local function ticked(key) return C.zones[key] == true end

-- ===== panel: 1 pick troops, 2 pick zones, 3 start / stop. Built before any game module is required; only the panel
-- thread touches it (Potassium: a thread that called game modules may not touch GUI). Worker writes S, buttons write C, V. =====
local conns = {}
local GUI_PARENT = (gethui and gethui()) or game:GetService("CoreGui")
for _, old in ipairs(GUI_PARENT:GetChildren()) do if old.Name == "BCOsprey" then old:Destroy() end end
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
    text = rgb(245, 245, 245), soft = rgb(192, 192, 192), meta = rgb(150, 150, 150), mine = rgb(63, 192, 122), enemy = rgb(229, 96, 88), free = rgb(124, 124, 124),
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
  -- a titled group of rows
  function Box:section(title, o)
    o = o or {}
    local root = box(self.root)
    local head, note = label(root, 15, "text", true), label(root, 13, "soft")
    note.TextWrapped, note.TextYAlignment = true, Enum.TextYAlignment.Top
    local body = box(root)
    local inner = newBox(body, self.win, 0, 0, true)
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
              place(x1, right - 64, math.floor(h / 2) - 14, 64, 28)
              right -= 70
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
      local win = setmetatable({ conns = po.conns, tab = po.tabs and po.tabs[1][1] or "main", pages = {}, gui = root, root = root, o = po }, {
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
      for k, p in pairs(g.parts) do
        local on = p == open
        put(p.root, "Visible", on)
        if on then
          place(p.root, 0, y, w, h - y)
          p.draw(w, h - y)
        end
      end
      put(empty, "Visible", open == nil)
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
-- ===== panel. The worker writes S, clicks write C and V =====
local S = { pads = {}, zones = {}, squads = {}, helis = {}, line = "Loading" }
local V = { run = false, kind = "All", owner = "all", dirty = false, pick = nil, hover = nil }
local marks = {}   -- helipad key -> name floating above the helipad
local win
do
  local function pitFull()   -- two rare metal pits chosen or already yours
    local n = 0
    for _, z in ipairs(S.zones) do if z.kind == "Rare metal" and (ticked(z.key) or z.mine) then n += 1 end end
    return n >= MAX_PITS
  end
  local function locked(z) return z.kind == "Rare metal" and not ticked(z.key) and not z.mine and pitFull() end
  local function owned(z) return z.mine and "mine" or (z.enemy and "enemy" or "free") end
  local OWNER_COLOR = { mine = "mine", enemy = "enemy", free = "free" }
  local function ofOwner(z, o) return o == "all" or (o == "chosen" and ticked(z.key)) or owned(z) == o end
  local function shown(z) return (V.kind == "All" or z.kind == V.kind) and ofOwner(z, V.owner) end
  local function toggle(z)
    if ticked(z.key) then C.zones[z.key] = nil elseif not locked(z) then C.zones[z.key] = true end
    V.dirty = true
  end
  local function counts()
    local pads, zones = 0, 0
    for _, p in ipairs(S.pads) do local id = C.pads[p.key] if id and id ~= "off" then pads += 1 end end
    for _, z in ipairs(S.zones) do if ticked(z.key) then zones += 1 end end
    return pads, zones
  end
  local function squadName(id)
    for _, s in ipairs(S.squads) do if s.id == id then return s.name, s.count end end
    return id, 0
  end
  local function drawMarks()
    local seen = {}
    for _, p in ipairs(S.pads) do
      seen[p.key] = true
      local m = marks[p.key]
      if not m or m.Adornee ~= p.model then
        if m then m:Destroy() end
        m = Instance.new("BillboardGui")
        m.Name, m.Adornee, m.AlwaysOnTop, m.Size = "BCOsprey", p.model, true, UDim2.fromOffset(110, 26)
        m.StudsOffsetWorldSpace = Vector3.new(0, 12, 0)
        local t = Instance.new("TextLabel")
        t.Size, t.BackgroundTransparency, t.Font, t.TextSize = UDim2.fromScale(1, 1), 1, Enum.Font.GothamBold, 16
        t.TextColor3, t.TextStrokeTransparency, t.Text = Color3.new(1, 1, 1), 0.2, "Helipad " .. p.n
        t.Parent = m
        m.Parent = GUI_PARENT
        marks[p.key] = m
      end
      m.Enabled = win.visible
    end
    for k, m in pairs(marks) do if not seen[k] then m:Destroy() marks[k] = nil end end
  end
  win = UI.window({ name = "BCOsprey", title = "Osprey Capture", order = 58, x = 0.01, y = 0.06, w = 460, h = 700, conns = conns, current = current, keyFile = "bc_key_osprey.txt",
    sub = function() return S.line end,
    tabs = { { "troops", function() return ("Troops (%d of %d)"):format((counts()), #S.pads) end }, { "zones", function() local _, z = counts() return ("Zones (%d chosen)"):format(z) end } },
    tick = function()
      drawMarks()
      if V.dirty then
        V.dirty = false
        pcall(function() writefile(CHOICE_FILE, Http:JSONEncode(C)) end)
      end
    end })
  local p = win.page("troops")
  local s = p:section(nil, { when = function() return V.pick == nil end })
  s:list({ empty = "No helipad loaded", emptyHelp = "Move the camera close to your city", items = function()
    local rows = {}
    if #S.pads > 1 then rows[1] = { title = "All helipads", sub = "Give every helipad the same troops", side = "Choose", click = function() V.pick = "*" end } end
    for _, pad in ipairs(S.pads) do
      local id = C.pads[pad.key]
      local name, count = squadName(id)
      local used = id ~= nil and id ~= "off"
      rows[#rows + 1] = { title = "Helipad " .. pad.n, dim = not used, side = used and "2 x " .. name or (id and "Not used" or "Choose troops"),
        sub = not used and (id and "Skipped" or "No troops chosen") or ((V.run or pad.busy) and pad.note or ("Ready, %d in Barracks"):format(count)), click = function() V.pick = pad.key end }
    end
    return rows
  end })
  s = p:section(function()
    for _, pad in ipairs(S.pads) do if pad.key == V.pick then return "Troops for helipad " .. pad.n end end
    return "Troops for all helipads"
  end, { help = "Each Osprey takes 2. Empty Barracks are refilled by recruiting.", when = function() return V.pick ~= nil end })
  s:buttons({ { text = "Back", click = function() V.pick = nil end } })
  s:list({ items = function()
    local rows = {}
    local function choose(id) return function()
      if V.pick == "*" then for _, pad in ipairs(S.pads) do C.pads[pad.key] = id end elseif V.pick then C.pads[V.pick] = id end
      V.pick, V.dirty = nil, true
    end end
    local now = V.pick and V.pick ~= "*" and C.pads[V.pick] or nil
    for _, q in ipairs(S.squads) do
      rows[#rows + 1] = q.locked and { title = q.name, sub = "Research needed: " .. q.locked, dim = true }
        or { title = q.name, sub = q.count > 0 and q.count .. " in Barracks" or "None ready, recruited when needed", check = now == q.id, click = choose(q.id) }
    end
    rows[#rows + 1] = { title = "Do not use", sub = "No Osprey flies from here", check = now == "off", click = choose("off") }
    return rows
  end })

  p = win.page("zones")
  -- the map: zones where they really are, north up. Click a dot to choose the zone; diamonds are your Ospreys
  local dots, planes, owners, map, caption = {}, {}, {}, nil, nil
  local OWNERS = { { "all", "All zones" }, { "mine", "Captured by you", "mine" }, { "enemy", "Held by others", "enemy" }, { "free", "Not captured", "free" }, { "chosen", "Chosen", "text" } }
  p:custom({ height = function() return 168 end, build = function(root)
    map = UI.box(root, "panel", 8)
    map.ClipsDescendants = true
    caption = UI.label(map, 13, "soft")
    caption.TextTruncate = Enum.TextTruncate.AtEnd
    for i, o in ipairs(OWNERS) do
      local b = UI.press(root, "bg", 6, function() V.owner = o[1] end, conns)
      local dot = o[3] and UI.box(b, o[3], 4) or nil
      if dot then UI.place(dot, 10, 13, 7, 7) end
      local t = UI.label(b, 14, "text")
      t.Text = o[2]
      local c = UI.label(b, 15, "text", true, "Right")
      owners[i] = { b = b, t = t, c = c, key = o[1], x = dot and 24 or 10 }
    end
  end, draw = function(_, full, h)
    local w = math.max(168, math.floor(full * 0.5) - 4)   -- the map grows with the panel
    UI.place(map, 0, 0, w, h)
    for i, r in ipairs(owners) do
      local c = 0
      for _, z in ipairs(S.zones) do if (V.kind == "All" or z.kind == V.kind) and ofOwner(z, r.key) then c += 1 end end
      local rw = full - w - 8
      UI.place(r.b, w + 8, (i - 1) * 34, rw, 32)
      UI.paint(r.b, "BackgroundColor3", V.owner == r.key and "raised" or "bg")
      UI.place(r.t, r.x, 0, rw - r.x - 34, 32)
      UI.place(r.c, rw - 40, 0, 30, 32)
      UI.put(r.c, "Text", tostring(c))
      UI.paint(r.c, "TextColor3", c > 0 and "text" or "meta")
    end
    UI.place(caption, 8, h - 20, w - 16, 16)
    UI.put(caption, "Text", V.hover and V.hover.label .. ":  " .. tostring(V.hover.status) or S.scan or "White ring: chosen")
    if #S.zones == 0 then return end
    local x0, x1, z0, z1 = math.huge, -math.huge, math.huge, -math.huge
    for _, z in ipairs(S.zones) do x0, x1, z0, z1 = math.min(x0, z.pos.X), math.max(x1, z.pos.X), math.min(z0, z.pos.Z), math.max(z1, z.pos.Z) end
    local k = math.min((w - 28) / math.max(x1 - x0, 1), (h - 46) / math.max(z1 - z0, 1))
    local kx = math.min((w - 28) / math.max(x1 - x0, 1), k * 1.8)   -- the panel is wide: stretch a little so dots do not touch
    local ox = (w - (x1 - x0) * kx) / 2
    local function at(pos) return ox + (pos.X - x0) * kx, 14 + (pos.Z - z0) * k end
    for i = 1, math.max(#S.zones, #dots) do
      local z, d = S.zones[i], dots[i]
      if not d then
        d = {}
        d.b = UI.press(map, "panel", 7, function() if d.z then toggle(d.z) end end, conns)
        d.core = UI.box(d.b, "free", 4)
        table.insert(conns, d.b.MouseEnter:Connect(function() V.hover = d.z end))
        table.insert(conns, d.b.MouseLeave:Connect(function() if V.hover == d.z then V.hover = nil end end))
        dots[i] = d
      end
      UI.put(d.b, "Visible", z ~= nil)
      d.z = z
      if z then
        local x, y = at(z.pos)
        UI.place(d.b, math.floor(x - 7), math.floor(y - 7), 14, 14)
        UI.paint(d.b, "BackgroundColor3", ticked(z.key) and "text" or "panel")
        UI.place(d.core, 3, 3, 8, 8)
        UI.paint(d.core, "BackgroundColor3", OWNER_COLOR[owned(z)])
        UI.put(d.core, "BackgroundTransparency", shown(z) and 0 or 0.75)
      end
    end
    for i = 1, math.max(#S.helis, #planes) do
      local pos, d = S.helis[i], planes[i]
      if not d then
        d = UI.box(map, "text")
        d.Rotation, d.ZIndex = 45, 3
        planes[i] = d
      end
      UI.put(d, "Visible", pos ~= nil)
      if pos then
        local x, y = at(pos)
        UI.place(d, math.floor(math.clamp(x, 8, w - 8) - 4), math.floor(math.clamp(y, 8, h - 28) - 3), 7, 7)
      end
    end
  end })
  p:choice({ options = { { "All", "All" }, { "Rare metal", "Metal" }, { "Mine", "Mine" }, { "Oil", "Oil" }, { "City", "City" }, { "Other", "Other" } }, get = function() return V.kind end, pick = function(k) V.kind = k end })
  s = p:section(nil, { help = function() return V.kind == "Rare metal" and "Two pits at most: the second pays half, a third pays nothing." or nil end })
  s:buttons({ { text = "Choose these", click = function()
    local order = {}   -- your own pits first, then the nearest: only two pits fit
    for _, z in ipairs(S.zones) do if shown(z) then order[#order + 1] = z end end
    table.sort(order, function(a, b)
      if a.mine ~= b.mine then return a.mine end
      return a.dist < b.dist
    end)
    for _, z in ipairs(order) do if not locked(z) then C.zones[z.key] = true end end
    V.dirty = true
  end }, { text = "Clear these", click = function()
    local keys = {}
    for _, z in ipairs(S.zones) do if shown(z) then keys[#keys + 1] = z.key end end
    for _, k in ipairs(keys) do C.zones[k] = nil end
    V.dirty = true
  end } })
  s:list({ empty = "No zone matches", emptyHelp = "Change the filters above", items = function()
    local rows = {}
    for _, z in ipairs(S.zones) do if shown(z) then
      local lock = locked(z)
      local row = { title = z.label, dot = OWNER_COLOR[owned(z)], dim = lock, sub = tostring(z.status) .. (z.gives and ".  " .. z.gives .. " a minute" or ""),
        side = lock and "Locked" or "", click = function() toggle(z) end }
      if not lock then row.check = ticked(z.key) end
      rows[#rows + 1] = row
    end end
    return rows
  end })
  win.footer:buttons({ { text = function()
    local pads, zones = counts()
    return V.run and "Stop capture" or (pads == 0 and "Choose troops first" or (zones == 0 and "Choose a zone first" or "Start capture"))
  end, kind = function()
    local pads, zones = counts()
    return V.run and "danger" or (pads > 0 and zones > 0) and "primary" or "off"
  end, click = function()   -- says what is missing and takes you there
    local pads, zones = counts()
    if V.run then V.run = false
    elseif pads == 0 then win.tab, V.pick = "troops", nil
    elseif zones == 0 then win.tab, V.pick = "zones", nil
    else V.run = true end
  end } }, { big = true })
end
local gui = win.gui
win.run()
G.BC_OSPREY = { show = function() win.visible = not win.visible end, shown = function() return win.visible end, stop = function()
  alive = false
  for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
  for _, m in pairs(marks) do pcall(function() m:Destroy() end) end
  pcall(function() gui:Destroy() end)
end }

-- ===== game side =====
local RS = game:GetService("ReplicatedStorage")
local CS = game:GetService("CollectionService")
local lp = game:GetService("Players").LocalPlayer
local K = {
  TICK = 2,
  SEATS = 2,             -- unit per Osprey
  BASE_GAP = 0.5,        -- server menerima 3 perintah helipad per detik
  BUY_WAIT = 12, BOARD_WAIT = 12,
  FLY_WAIT = 240, HOME_WAIT = 240,
  RETRY = 15,            -- jeda satu helipad setelah gagal
  SPREAD = 0.35,         -- jarak dari tengah, bagian dari panjang/lebar zona (0.5 = tepi)
  NEAR = 60,             -- squad sejauh ini dari tepi zona dianggap bertugas di zona itu
  RESPREAD = 45,         -- ulangi perintah menyebar selama zona belum milikmu
  PATROL = 12,           -- lingkaran tambang: pindah ke titik berikutnya tiap 12 detik
  CLAIM = 20,            -- radius tanah yang diklaim satu squad (FrontLine.Capture.squadRadius)
  UNSEEN = 120,          -- pasukan baru turun tapi belum termuat di layarmu: jangan kirim Osprey lagi selama ini
  BACKUP = 60, MINE_SQUADS = 4,   -- tambang belum terebut setelah 60 detik: kirim Osprey kedua (total 4 unit)
  REFRESH = 60,          -- muat ulang zona jauh supaya statusnya baru
  LOG = "bc_osprey_log.txt", ZONE_FILE = "bc_osprey_zones.json",
  -- places to look first (old zones, map airfields); never flown to unless a zone is really there
  SEEDS = { { 220, -216 }, { -1956, -129 }, { -3054, 2365 }, { -852, 521 }, { -944, 167 }, { -729, 1386 }, { -1205, 973 }, { -787, 1741 }, { -1304, 2189 }, { -717, 916 },
    { -1098, 194 }, { -875, 864 }, { -666, -322 }, { -852, 1026 } },
  GRID = { x0 = -3600, x1 = 2200, z0 = -1500, z1 = 3600, step = 350, cx = -950, cz = 900 },
}
local function log(msg)
  local line = os.date("%m-%d %H:%M:%S ") .. msg .. "\n"
  if not pcall(appendfile, K.LOG, line) then pcall(writefile, K.LOG, line) end
end
local HeliRemotes = RS:WaitForChild("HeliRemotes")
local Order, Base = HeliRemotes:WaitForChild("Order"), HeliRemotes:WaitForChild("Base")
local Tactics = RS:WaitForChild("RtsRemotes"):WaitForChild("UnitTactics")
local GameActions = require(RS:WaitForChild("GameActions"))
local HeliKinds = require(RS:WaitForChild("HeliKinds"))
local SquadCatalog = require(RS:WaitForChild("SquadCatalog"))
local ZoneTypes = require(RS:WaitForChild("CaptureZoneTypes"))
local Weapons = require(RS:WaitForChild("WeaponOrders"))
local Research = require(RS:WaitForChild("WeaponResearch"))
local okSites, SiteCatalog = pcall(function() return require(RS:WaitForChild("ResourceSiteCatalog", 10)) end)

local function attr(o, k) local ok, v = pcall(o.GetAttribute, o, k) return ok and v or nil end
local function posOf(o) local ok, cf = pcall(o.GetPivot, o) return ok and cf.Position or nil end
local function stream(pos) pcall(lp.RequestStreamAroundAsync, lp, pos, 5) end
local function stock(squadId) return tonumber(attr(lp, "Squad_" .. squadId)) or 0 end

-- why the server refused the last helipad / heli order
local answer = { ok = true, text = "", at = 0 }
local Result = HeliRemotes:FindFirstChild("Result")
if Result then
  table.insert(conns, Result.OnClientEvent:Connect(function(ok, text)
    answer = { ok = ok, text = tostring(text or ""), at = os.clock() }
    if text and not ok then log("jawaban game: " .. tostring(text)) end
  end))
end
local function reason(since) return (answer.at >= since and not answer.ok) and answer.text or "no answer from the game" end

local nextBase = 0
local function baseOrder(pad, action, arg)
  local at = math.max(os.clock(), nextBase)
  nextBase = at + K.BASE_GAP
  if at > os.clock() then task.wait(at - os.clock()) end
  if current() then pcall(Base.FireServer, Base, pad.model, action, 1, arg) end   -- a helipad has one spot
end
local function heliOrder(action, h, target)
  pcall(Order.FireServer, Order, { action = action, units = { h }, target = target })
end

-- ===== helipads =====
local function helipads()
  local list, folder = {}, workspace:FindFirstChild("PlacedRoads")
  for _, m in ipairs(folder and folder:GetChildren() or {}) do
    if attr(m, "RoadTemplateName") == "Helipad" and attr(m, "PlacementOwnerUserId") == lp.UserId and attr(m, "Destroyed") ~= true then
      local p = posOf(m)
      if p then list[#list + 1] = { model = m, pos = p, key = ("%d,%d"):format(math.floor(p.X + 0.5), math.floor(p.Z + 0.5)) } end
    end
  end
  table.sort(list, function(a, b) if a.pos.X ~= b.pos.X then return a.pos.X < b.pos.X end return a.pos.Z < b.pos.Z end)
  for i, p in ipairs(list) do p.n = i end
  return list
end
-- record = what the helipad says is based there (nil = empty), heli = its model (nil = not loaded / away)
local function wing(pad)
  local spec = HeliKinds.BaseSpec(pad.model)
  local rec = spec and HeliKinds.Decode(attr(pad.model, "AirWing"), spec).spots[1] or nil
  local folder = workspace:FindFirstChild("Helicopters")
  for _, h in ipairs(folder and folder:GetChildren() or {}) do
    if attr(h, "OwnerUserId") == lp.UserId and attr(h, "Destroyed") ~= true then
      local home = h:FindFirstChild("HomeBase")
      if (rec and attr(h, "HeliId") == rec.id) or (home and home.Value == pad.model) then return rec, h end
    end
  end
  return rec, nil
end
local function aboard(h)
  local n = 0
  for _, p in ipairs({ "CargoSquadId", "Cargo2SquadId" }) do if attr(h, p) ~= nil then n += 1 end end
  return n
end
local function waitFor(limit, test)
  local t0 = os.clock()
  while current() and os.clock() - t0 < limit do
    if test() then return true end
    task.wait(0.5)
  end
  return test()
end

-- ===== zones =====
local memory = {}   -- key -> { name, x, y, z, sx, sz, yaw, state, owner }
pcall(function()
  local d = Http:JSONDecode(readfile(K.ZONE_FILE))
  if type(d) == "table" then memory = d end
end)
local live = {}
local function seeZones()
  local changed = false
  live = {}
  for _, part in ipairs(CS:GetTagged("CaptureZone")) do
    local kind = ZoneTypes.Get(part.Name)
    if part:IsA("BasePart") and part:IsDescendantOf(workspace) and not (kind and kind.oilRig) then
      local p = part.Position
      local key = ("%s@%d,%d"):format(part.Name, math.floor(p.X / 8 + 0.5), math.floor(p.Z / 8 + 0.5))
      local state, owner = attr(part, "CaptureState"), attr(part, "CaptureOwnerUserId")
      local m = memory[key]
      if not m or m.state ~= state or m.owner ~= owner then changed = true end
      local _, yaw = part.CFrame:ToOrientation()
      memory[key] = { name = part.Name, x = p.X, y = p.Y, z = p.Z, sx = part.Size.X, sz = part.Size.Z, yaw = yaw, state = state, owner = owner, by = attr(part, "CaptureOwnerName") }
      live[key] = true
    end
  end
  if changed then pcall(function() writefile(K.ZONE_FILE, Http:JSONEncode(memory)) end) end
end
local function friendly(owner)
  if owner == lp.UserId then return true end
  return owner ~= nil and string.find("," .. tostring(attr(lp, "AlliedUserIds") or "") .. ",", "," .. tostring(owner) .. ",", 1, true) ~= nil
end
local ZONE_KIND = { CaptureZone = "Mine", CaptureZone3 = "City", CaptureZone4 = "Oil", CaptureZone5 = "Mine" }   -- else Other
local GIVES = { RareMetals = "Rare metal", Oil = "Oil" }   -- else Mine (iron, coal, uranium)
-- mines / oil fields: place and owner are always sent to every client, no streaming needed
local function sites()
  local list, folder = {}, okSites and RS:FindFirstChild(SiteCatalog.StateFolder)
  for _, c in ipairs(folder and folder:GetChildren() or {}) do
    local site = attr(c, "Rig") ~= true and SiteCatalog.Get(c.Name)
    if site and site.x then
      local pos, owner, state = Vector3.new(site.x, site.y, site.z), attr(c, "CaptureOwnerUserId"), attr(c, "CaptureState")
      local unguarded = owner == lp.UserId and attr(c, "Idle") == "Guard"   -- yours but pays nothing until a unit stands in it
      local gives = {}
      for _, g in ipairs(site.gives) do gives[#gives + 1] = ("%d %s"):format(g[2], SiteCatalog.Kinds[g[1]].word) end
      list[#list + 1] = { kind = GIVES[site.gives[1][1]] or "Mine", gives = table.concat(gives, " + "), key = "site_" .. c.Name, label = site.name, title = site.name, pos = pos, cf = CFrame.new(pos),
        sx = site.radius * 2, sz = site.radius * 2, r = site.radius, state = state, owner = owner, by = attr(c, "CaptureOwnerName"),
        share = SiteCatalog.Share(attr(c, "Shares"), lp.UserId), unguarded = unguarded, idle = attr(c, "Idle"),
        done = friendly(owner) and state ~= "Contested" and not unguarded }
    end
  end
  return list
end
local function zones()
  seeZones()
  local list, count = {}, {}
  local mines = sites()
  local function overMine(m)   -- same place as a mine: the mine entry stands for both
    for _, s in ipairs(mines) do if math.abs(s.pos.X - m.x) < 40 and math.abs(s.pos.Z - m.z) < 40 then return true end end
    return false
  end
  for key, m in pairs(memory) do if not overMine(m) then
    local pos, kind = Vector3.new(m.x, m.y, m.z), ZoneTypes.Get(m.name)
    list[#list + 1] = { kind = ZONE_KIND[m.name] or "Other", key = key, pos = pos, cf = CFrame.new(pos) * CFrame.Angles(0, m.yaw or 0, 0), sx = m.sx, sz = m.sz,
      title = kind and kind.title:sub(1, 1) .. kind.title:sub(2):lower() or m.name, state = m.state, done = m.state == "Captured" and friendly(m.owner), owner = m.owner, by = m.by }
  end end
  table.sort(list, function(a, b) if a.title ~= b.title then return a.title < b.title end return a.pos.Z < b.pos.Z end)
  for _, z in ipairs(list) do
    count[z.title] = (count[z.title] or 0) + 1
    z.n = count[z.title]
  end
  for _, z in ipairs(list) do z.label = count[z.title] > 1 and z.title .. " " .. z.n or z.title end
  table.sort(mines, function(a, b) return a.label < b.label end)
  for _, s in ipairs(mines) do list[#list + 1] = s end
  return list
end
local function mySquads()
  local list, folder = {}, workspace:FindFirstChild("Squads")
  for _, s in ipairs(folder and folder:GetChildren() or {}) do
    if attr(s, "OwnerUserId") == lp.UserId and attr(s, "Destroyed") ~= true then list[#list + 1] = s end
  end
  return list
end
local function squadsAt(z, squads)
  local out = {}
  for _, s in ipairs(squads) do
    local p = posOf(s)
    local o = p and z.cf:PointToObjectSpace(p)
    if o and math.abs(o.X) <= z.sx / 2 + K.NEAR and math.abs(o.Z) <= z.sz / 2 + K.NEAR then out[#out + 1] = s end
  end
  return out
end
local spreadAt, lap = {}, {}
local function patrol(z, list)   -- a mine needs more than half of its ring: walk round it, each squad claims CLAIM studs
  local ring = math.max(z.r - K.CLAIM, z.r / 2)
  local points = math.ceil(2 * math.pi * ring / (K.CLAIM * 1.4))
  lap[z.key] = (lap[z.key] or -1) + 1
  local orders = {}
  for i, s in ipairs(list) do
    local a = (lap[z.key] / points + (i - 1) / #list) * 2 * math.pi
    orders[i] = { unit = s, position = z.pos + Vector3.new(math.cos(a) * ring, 0, math.sin(a) * ring) }
  end
  pcall(GameActions.OrderUnits, orders, "Move")
end
local function spread(z, list)   -- Defend, evenly around the middle, still inside the border
  if z.r and spreadAt[z.key] then spreadAt[z.key] = os.clock() return patrol(z, list) end
  spreadAt[z.key] = os.clock()
  pcall(Tactics.FireServer, Tactics, { action = "Stance", units = list, stance = "Defend" })
  if z.r then return patrol(z, list) end
  local orders, turn = {}, z.sx >= z.sz and 0 or math.pi / 2   -- first two to the ends of the longer side
  for i, s in ipairs(list) do
    local a = turn + (i - 1) * 2 * math.pi / #list
    orders[i] = { unit = s, position = (z.cf * CFrame.new(math.cos(a) * z.sx * K.SPREAD, 0, math.sin(a) * z.sz * K.SPREAD)).Position }
  end
  pcall(GameActions.OrderUnits, orders, "Move")
end

-- ===== finding zones: far ones are not sent to the client until asked for =====
local function knownCount() local n = 0 for _ in pairs(memory) do n += 1 end return n end
local function landZoneTotal()   -- (mines excluded) how many land zones the game's Travel list has (nil = no answer)
  local folder = RS:FindFirstChild("TravelRemotes")
  local snap = folder and folder:FindFirstChild("Snapshot")
  if not snap then return nil end
  local ok, res = pcall(snap.InvokeServer, snap, 0, 0)
  if not (ok and type(res) == "table" and type(res.rows) == "table") then return nil end
  local n, names, mines = 0, {}, {}
  for _, s in ipairs(sites()) do mines[s.label:upper()] = true end
  for _, r in ipairs(res.rows) do
    if type(r) == "table" and r.kind == "zone" then
      if #names == 0 then
        local f = {}
        for k, v in pairs(r) do f[#f + 1] = tostring(k) .. "=" .. tostring(v) end
        log("contoh baris Travel: " .. table.concat(f, ", "))
      end
      local name = tostring(r.name)
      names[#names + 1] = name
      if not name:upper():find("OIL RIG", 1, true) and not mines[name:upper()] then n += 1 end
    end
  end
  log("zona di Travel: " .. table.concat(names, " | "))
  return n
end
local function scan()
  local total = landZoneTotal()
  log(("cari zona: %d tambang langsung diketahui; zona lain di Travel %s, diingat %d"):format(#sites(), tostring(total), knownCount()))
  local points = {}
  for _, s in ipairs(K.SEEDS) do points[#points + 1] = Vector3.new(s[1], 2, s[2]) end
  local grid, g = {}, K.GRID
  for x = g.x0, g.x1, g.step do for z = g.z0, g.z1, g.step do grid[#grid + 1] = Vector3.new(x, 2, z) end end
  local mid = Vector3.new(g.cx, 2, g.cz)
  table.sort(grid, function(a, b) return (a - mid).Magnitude < (b - mid).Magnitude end)
  for _, p in ipairs(grid) do points[#points + 1] = p end
  local i, workers, t0 = 0, 0, os.clock()
  local function finished() return not current() or i >= #points or (total ~= nil and knownCount() >= total) end
  for _ = 1, 6 do   -- six places at a time
    workers += 1
    task.spawn(function()
      while not finished() do
        while V.run and current() do task.wait(1) end   -- stream requests queue up: trips go first
        if finished() then break end
        i += 1
        stream(points[i])
        task.wait(0.2)
        seeZones()
      end
      workers -= 1
    end)
  end
  while workers > 0 do
    S.scan = not V.run and ("Searching the map, %d%%"):format(i / #points * 100) or nil
    task.wait(0.5)
  end
  S.scan = nil
  log(("cari zona selesai: %d diketahui, %d titik, %d detik"):format(knownCount(), i, os.clock() - t0))
  if knownCount() == 0 and #sites() == 0 then
    local n = 0
    for _, d in ipairs(workspace:GetDescendants()) do
      if n < 10 and d.Name:find("Capture") then n += 1 log("nama mirip zona: " .. d:GetFullName() .. " (" .. d.ClassName .. ")") end
    end
  end
end
task.spawn(function()
  local ok, err = pcall(scan)
  if not ok then log("ERROR cari zona: " .. tostring(err)) end
  local misses = {}
  while current() do   -- keep far zones fresh; forget one that is not there anymore
    task.wait(K.REFRESH)
    for key, m in pairs(table.clone(memory)) do
      if not current() then return end
      if not live[key] then
        stream(Vector3.new(m.x, m.y, m.z))
        task.wait(0.5)
        seeZones()
        misses[key] = live[key] and 0 or (misses[key] or 0) + 1
        if misses[key] >= 5 then memory[key], misses[key] = nil, nil log("zona tidak ada lagi, dilupakan: " .. key) end
      end
    end
  end
end)

-- ===== one helipad =====
local promised, busy, note, retryAt, landedAt, droppedAt, lookedAt = {}, {}, {}, {}, {}, {}, {}   -- by zone key / helipad key
local function pitTaken(z, squads)   -- troops standing in a pit you did not choose do not use up a place
  return z.owner == lp.UserId or promised[z.key] ~= nil or (ticked(z.key) and #squadsAt(z, squads) > 0)
end
local function pitsInHand(list, squads)   -- rare metal pits held, under way or with your squads in them
  local n = 0
  for _, z in ipairs(list) do if z.kind == "Rare metal" and pitTaken(z, squads) then n += 1 end end
  return n
end
local function needed()   -- ticked zones without your flag, without your squads and without an Osprey on its way
  local squads, out = mySquads(), {}
  local list = zones()
  local full = pitsInHand(list, squads) >= MAX_PITS
  for _, z in ipairs(list) do
    local third = full and z.kind == "Rare metal" and not pitTaken(z, squads)
    if ticked(z.key) and not z.done and not promised[z.key] and not third then
      local n, since = #squadsAt(z, squads), landedAt[z.key]
      z.backup = z.r ~= nil and n > 0 and n < K.MINE_SQUADS and since ~= nil and os.clock() - since > K.BACKUP
      local unseen = n == 0 and os.clock() - (droppedAt[z.key] or -1e9) < K.UNSEEN   -- just dropped, models not loaded here yet
      if (n == 0 and not unseen) or z.backup then out[#out + 1] = z end
    end
  end
  return out
end
local function fail(pad, msg)
  if not current() then return end
  if note[pad.key] ~= msg then log(("helipad %d: %s"):format(pad.n, msg)) end
  note[pad.key], retryAt[pad.key] = msg, os.clock() + K.RETRY
end
-- ===== empty Barracks: recruit, and order the missing weapons at a factory =====
local FACTORIES = { LargeMilitaryFactory = true, MilitaryFactory = true }
local orderedAt, orderId = {}, 1879048192
local function own(template)   -- own finished buildings of a kind
  local list, folder = {}, workspace:FindFirstChild("PlacedRoads")
  for _, m in ipairs(folder and folder:GetChildren() or {}) do
    local t = attr(m, "RoadTemplateName")
    if (t == template or (template == nil and FACTORIES[t])) and attr(m, "PlacementOwnerUserId") == lp.UserId
      and attr(m, "UnderConstruction") ~= true and attr(m, "Destroyed") ~= true then list[#list + 1] = m end
  end
  return list
end
local function orderWeapon(id, n)   -- shortest factory queue; what is already queued counts. Returns what to tell the user
  local o = Weapons.Get(id)
  if not o then return id .. " cannot be produced" end
  if not Research.IsResearched(lp, id) then return "research " .. o.displayName .. " first" end
  local best, bestLen, queued = nil, 50, 0
  for _, f in ipairs(own()) do
    if Weapons.SupportsFactory(o, attr(f, "RoadTemplateName")) then
      local len = 0
      for q in tostring(attr(f, "WeaponOrderQueue") or ""):gmatch("[^|]+") do
        len += 1
        if q == id then queued += 1 end
      end
      if len < bestLen then best, bestLen = f, len end
    end
  end
  local need = math.min(n - queued, 50 - bestLen)
  if need > 0 and os.clock() - (orderedAt[id] or -1e9) > 20 then
    if not best then return "no free factory for " .. o.displayName end
    orderedAt[id] = os.clock()
    orderId += 1
    pcall(function() RS.MilitaryRemotes.MilitaryAction:FireServer(need > 1 and "QueueMany" or "QueueOrder", best, id, orderId, need) end)
    log(("order pabrik: %d x %s"):format(need, id))
  end
  return ("%s ordered at the factory (%d short)"):format(o.displayName, n)
end
local recruitAnswer = { at = -1, text = "" }
pcall(function()
  table.insert(conns, RS.BarracksRemotes.RecruitResult.OnClientEvent:Connect(function(ok, text)
    if not ok then recruitAnswer = { at = os.clock(), text = tostring(text) } end
  end))
end)
local recruiting = false
local function recruit(pad, squadId, want)   -- until `want` units are ready; one helipad at a time
  while recruiting and current() and V.run do task.wait(0.5) end
  if stock(squadId) >= want or not V.run then return end
  local item, barracks = SquadCatalog.Get(squadId), own("Barracks")[1]
  if not barracks then return fail(pad, "Barracks is empty and no Barracks building is loaded") end
  recruiting = true
  local problem
  while current() and V.run and stock(squadId) < want and not problem do
    local short = want - stock(squadId)
    for stored, n in pairs(item.weaponCost or {}) do
      local id = stored:gsub("Stored$", "")
      local w = Weapons.Get(id)
      local missing = n * short - (tonumber(attr(lp, w and w.totalAttribute or id .. "Total")) or 0)
      if missing > 0 then
        local told = orderWeapon(id, missing)
        if missing > n * (short - 1) then problem = told end   -- not even one unit can be equipped yet
      end
    end
    if not problem then
      note[pad.key] = "Recruiting " .. item.displayName
      local before, t0 = stock(squadId), os.clock()
      pcall(function() RS.BarracksRemotes.RecruitSquad:FireServer(barracks, squadId) end)
      if waitFor(8, function() return stock(squadId) > before or recruitAnswer.at >= t0 end) and stock(squadId) > before then
        log(("helipad %d: rekrut %s, stok %d"):format(pad.n, squadId, stock(squadId)))
        task.wait(0.5)
      else
        problem = recruitAnswer.at >= t0 and recruitAnswer.text or "no answer from Barracks"
      end
    end
  end
  recruiting = false
  if problem then fail(pad, "Recruiting: " .. problem) end
end
local function boardAll(pad, h, squadId)
  while current() and V.run and aboard(h) < K.SEATS and stock(squadId) > 0 do
    local before, t0 = aboard(h), os.clock()
    note[pad.key] = ("Boarding troops (%d/%d)"):format(before, K.SEATS)
    baseOrder(pad, "Board", squadId)
    if not waitFor(K.BOARD_WAIT, function() return aboard(h) > before end) then
      return fail(pad, "Troops did not board: " .. reason(t0))
    end
  end
  log(("helipad %d: %d x %s naik, sisa di barak %d"):format(pad.n, aboard(h), squadId, stock(squadId)))
end
local function deliver(pad, h, z)
  log(("helipad %d: terbang ke %s dengan %d unit%s"):format(pad.n, z.label, aboard(h), z.backup and " (Osprey kedua)" or ""))
  note[pad.key] = "On the way to " .. z.label
  local t0, asked = os.clock(), 0
  heliOrder("Unload", h, z.pos)
  local function current_h()   -- the model is replaced when it streams out and in again
    local _, now = wing(pad)
    h = now or h
    return now
  end
  local out = waitFor(K.FLY_WAIT, function()
    local now = current_h()
    local p = now and posOf(now)
    if p and Vector3.new(p.X - z.pos.X, 0, p.Z - z.pos.Z).Magnitude < 60 then
      promised[z.key], note[pad.key] = "drop", "Dropping troops at " .. z.label
    end
    if not now and os.clock() - asked > 10 then asked = os.clock() task.spawn(stream, z.pos) end
    return now ~= nil and aboard(now) == 0 or (now == nil and wing(pad) == nil)
  end)
  if wing(pad) == nil and not current_h() then return fail(pad, "Osprey was lost on the way to " .. z.label) end
  if not out then return fail(pad, "Troops not dropped yet at " .. z.label .. ": " .. reason(t0)) end
  if not current() then return end
  droppedAt[z.key] = os.clock()
  task.spawn(stream, z.pos)   -- never wait for it: requests can queue for minutes
  waitFor(10, function() return #squadsAt(z, mySquads()) > 0 end)
  task.wait(1)
  local squads = squadsAt(z, mySquads())
  if #squads > 0 then spread(z, squads) end
  log(("helipad %d: turun di %s setelah %d detik, %d unit terlihat dan disebar; Osprey pulang"):format(pad.n, z.label, os.clock() - t0, #squads))
end
local function goHome(pad, h)
  note[pad.key] = "Heli is going back to the helipad"
  local sent = os.clock()
  heliOrder("Return", h)
  local mode
  if not waitFor(K.HOME_WAIT, function()
    local rec, now = wing(pad)
    mode = now and attr(now, "HeliMode")
    if now and mode ~= "Parked" and mode ~= "Flying" and os.clock() - sent > 20 then   -- still on the ground: the order was missed
      sent = os.clock()
      heliOrder("Return", now)
    end
    return mode == "Parked" or (not now and not rec)
  end) then
    fail(pad, "Osprey has not come back to the helipad (" .. tostring(mode or "not loaded") .. ")")
  end
end
local function nearestZone(pad)   -- a mine waiting for its second Osprey goes first
  local best, bestD
  for _, z in ipairs(needed()) do
    local d = (z.pos - pad.pos).Magnitude - (z.backup and 1e6 or 0)
    if not best or d < bestD then best, bestD = z, d end
  end
  return best
end
local function work(pad, squadId)
  local rec, h = wing(pad)
  if not rec and not h then
    if (tonumber(attr(lp, "MV22BTotal")) or 0) < 1 then return fail(pad, "No Osprey in stock: " .. orderWeapon("MV22B", 1)) end
    local t0 = os.clock()
    note[pad.key] = "Spawning Osprey"
    baseOrder(pad, "Buy", "MV22B")
    if not waitFor(K.BUY_WAIT, function() rec, h = wing(pad) return h ~= nil end) then return fail(pad, "Osprey did not spawn: " .. reason(t0)) end
    log(("helipad %d: Osprey di-spawn"):format(pad.n))
  end
  if not h then return fail(pad, "Its Osprey is not loaded here yet") end
  local kind = tostring(attr(h, "HeliKind") or (rec and rec.kind))
  if kind ~= "MV22B" then return fail(pad, "Occupied by another aircraft (" .. kind .. ")") end
  if aboard(h) < K.SEATS and attr(h, "HeliMode") == "Parked" then
    if aboard(h) == 0 and not nearestZone(pad) then note[pad.key] = "Ready: every chosen zone is handled" return end
    local short = K.SEATS - aboard(h)
    if stock(squadId) < short then
      local ok, err = pcall(recruit, pad, squadId, short)
      if not ok then recruiting = false fail(pad, "Recruiting: " .. tostring(err)) end
    end
    if stock(squadId) > 0 then boardAll(pad, h, squadId) end
  end
  if aboard(h) == 0 then
    if attr(h, "HeliMode") ~= "Parked" then goHome(pad, h) end
    return
  end
  if not V.run then return end
  local z = nearestZone(pad)
  if not z then note[pad.key] = "Troops aboard, waiting: every chosen zone is handled" return end
  promised[z.key] = "way"
  local ok, err = pcall(deliver, pad, h, z)
  promised[z.key] = nil
  if not ok then log("ERROR antar: " .. tostring(err)) end
  local _, now = wing(pad)
  if now and aboard(now) == 0 then goHome(pad, now) end
end

-- ===== main loop =====
log("panel Osprey dimuat, menunggu MULAI")
local wasRun, wasOwner, diagAt = false, {}, {}
pcall(function()   -- why the game refuses a move order
  local last = 0
  GameActions.UnitOrderStatusChanged:Connect(function(st)
    if type(st) == "table" and (st.blocked or 0) > 0 and os.clock() - last > 20 then
      last = os.clock()
      log(("perintah gerak ditolak: %s, %s dari %s unit"):format(tostring(st.reason), tostring(st.blocked), tostring(st.total)))
    end
  end)
end)
local function zoneStatus(z, squadsInside, pitsUsed)
  if pitsUsed and ticked(z.key) then return "Waiting: you already have 2 pits" end
  if promised[z.key] == "drop" then return "Dropping troops" end
  if promised[z.key] then return "Heli is on the way" end
  local who = z.by and z.by ~= "" and z.by or "another player"
  if z.unguarded then return "Captured by you, but no guard inside" end
  if z.mine and z.state ~= "Contested" then return "Captured by you" end
  if z.state == "Contested" then return "Contested: enemy units inside" end
  if squadsInside > 0 then
    local held = z.share and (" (%d%%)"):format(z.share) or ""   -- a mine is yours above 50%
    if not V.run then return "Troops inside, capture stopped" .. held end
    return (z.r and "Circling the capture zone" or "Capturing the zone") .. held
  end
  if (z.owner or 0) ~= 0 then return "Captured by " .. (z.done and "ally " or "") .. who end
  return "Not captured"
end
local function tick()
  local started = V.run and not wasRun
  if V.run ~= wasRun then
    wasRun = V.run
    log(V.run and "MULAI ditekan" or "STOP ditekan: tidak ada perintah baru, Osprey yang sudah terbang menyelesaikan antarannya")
    if V.run then retryAt = {} end
  end
  local squads, list, pads = {}, zones(), helipads()
  for _, item in ipairs(SquadCatalog.GetOrderedItems()) do
    local locked
    for _, id in ipairs(SquadCatalog.OrderIds(item)) do
      local w = Weapons.Get(id)
      if w and not Research.IsResearched(lp, id) then locked = w.displayName or id break end
    end
    squads[#squads + 1] = { id = item.id, name = item.displayName, count = stock(item.id), locked = locked }
  end
  local mine, doneN, onN = mySquads(), 0, 0
  local full = pitsInHand(list, mine) >= MAX_PITS
  for _, z in ipairs(list) do
    z.mine, z.enemy, z.dist = z.owner == lp.UserId, (z.owner or 0) ~= 0 and not friendly(z.owner), pads[1] and (z.pos - pads[1].pos).Magnitude or 0
    local at = squadsAt(z, mine)
    if wasOwner[z.key] ~= nil and wasOwner[z.key] ~= (z.owner or 0) then
      log(("%s: %s"):format(z.label, z.mine and "BERHASIL direbut" or ("pemilik berubah jadi " .. tostring(z.owner))))
    end
    wasOwner[z.key] = z.owner or 0
    landedAt[z.key] = #at > 0 and (landedAt[z.key] or os.clock()) or nil
    z.status = zoneStatus(z, #at, full and z.kind == "Rare metal" and not pitTaken(z, mine))
    if started and ticked(z.key) then log(("pilihan %s: %s, %d squad di dalam"):format(z.label, z.status, #at)) end
    if V.run and not z.done and #at == 0 and droppedAt[z.key] and os.clock() - droppedAt[z.key] < K.UNSEEN and os.clock() - (lookedAt[z.key] or -1e9) > 15 then
      lookedAt[z.key] = os.clock()
      task.spawn(stream, z.pos)
    end
    if ticked(z.key) then
      onN += 1
      if z.done then doneN += 1
      elseif V.run and #at > 0 and os.clock() - (diagAt[z.key] or 0) > 30 then
        diagAt[z.key] = os.clock()
        local p = {}
        for _, q in ipairs(at) do local o = posOf(q) - z.pos p[#p + 1] = ("(%d,%d)"):format(o.X, o.Z) end
        log(("progres %s: state=%s owner=%s milikku=%s%% idle=%s pasukan=%s"):format(z.label, tostring(z.state), tostring(z.owner), tostring(z.share), tostring(z.idle), table.concat(p, " ")))
      elseif V.run and #at > 0 and not promised[z.key] and os.clock() - (spreadAt[z.key] or 0) > (z.r and K.PATROL or K.RESPREAD) then spread(z, at) end
    end
  end
  for _, pad in ipairs(pads) do
    local id = C.pads[pad.key]
    if busy[pad.key] then
      -- its own thread is on it
    elseif not id then note[pad.key] = "menunggu pilihanmu"
    elseif id == "off" then note[pad.key] = "tidak dipakai"
    elseif V.run and os.clock() >= (retryAt[pad.key] or 0) then
      busy[pad.key] = true
      task.spawn(function()
        local ok, err = pcall(work, pad, id)
        if not ok then fail(pad, "ERROR: " .. tostring(err)) end
        busy[pad.key] = nil
      end)
    end
    pad.note, pad.busy = note[pad.key] or "Waiting", busy[pad.key] == true
  end
  S.squads, S.zones, S.pads = squads, list, pads
  local flying, helis = 0, {}
  for _ in pairs(promised) do flying += 1 end
  for _, h in ipairs(workspace:FindFirstChild("Helicopters") and workspace.Helicopters:GetChildren() or {}) do
    if attr(h, "OwnerUserId") == lp.UserId and attr(h, "HeliKind") == "MV22B" and attr(h, "HeliMode") ~= "Parked" then helis[#helis + 1] = posOf(h) end
  end
  S.helis = helis
  local held = ("%d of %d chosen zones are yours"):format(doneN, onN)
  S.line = (V.run and "Capturing. " or (flying > 0 and "Stopped, last flights finishing. " or "Stopped. ")) .. (onN > 0 and held or "No zone chosen yet")
    .. (flying > 0 and V.run and (", %d in flight"):format(flying) or "")
end
task.spawn(function()
  while current() do
    local ok, err = pcall(tick)
    if not ok then log("ERROR: " .. tostring(err)) S.line = "Error: " .. tostring(err) end
    task.wait(K.TICK)
  end
  log("auto capture Osprey berhenti")
end)
