-- Build and Conquer: Production. INTERNAL (Potassium). Built by tools/bc/ui/v3/apply.py from the single tools; edit those, not this file.
if game.GameId ~= 10757247806 and game.PlaceId ~= 128932993700586 then return end
local G = (getgenv and getgenv()) or _G
for _, k in ipairs({ "BC_PRODUCTION", "BC_ORDER", "BC_STOPORDER", "BC_AIR" }) do
  if G[k] then pcall(G[k].stop) G[k] = nil end
end
local GUI_PARENT = (gethui and gethui()) or game:GetService("CoreGui")
for _, old in ipairs(GUI_PARENT:GetChildren()) do if old.Name == "BCProduction" then old:Destroy() end end
if not G.BC_WAR and G.BC_HUB then pcall(G.BC_HUB.stop) G.BC_HUB = nil end   -- the old Main Script would run everything twice
if G.BC_UTIL and (not G.BC_LEAVE or G.BC_LEAVE.v ~= 4) then pcall(G.BC_UTIL.stop) G.BC_UTIL = nil end   -- an older util.lua is running: load the new one
local alive, conns = true, {}
G.BC_RELOAD = G.BC_RELOAD or {}
G.BC_RELOAD["production.lua"] = true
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
local group = UI.group({ name = "BCProduction", title = "Production", order = 62, x = 0.38, y = 0.08, conns = conns, current = function() return alive end,
  keyFile = "bc_key_production.txt", blocked = {}, resume = type(G.BC_RESUME) == "table" and G.BC_RESUME["production.lua"] == true,
  sections = { { "order", "Order weapons" }, { "factories", "Factories" }, { "air", "Airfields" } },
  index = { order = { { "Weapons with a target", "Clear a box to stop ordering that weapon.", "targets", "Targets" }, { "Factories", "clear all large military queue antrian pesanan militer hapus kosongkan", "targets", "Targets" }, { "Longest queue per factory", "1 to 50", "targets", "Targets" } }, factories = { { "Being produced", "Tick what should stop.", "main", "" }, { "Start again", "", "main", "" }, { "Start all factories", "resume idle", "main", "" }, { "Upgrade", "", "main", "" }, { "Upgrade all industry", "Factories, refineries, pumps, mines and steel to the highest level. Costs game money", "main", "" }, { "Upgrade all shops", "commercial toko kantor building Shops, offices and other commercial buildings to level 10. The first click only shows the price", "main", "" } }, air = { { "Where", "jet apron hangar helipad airport pesawat bandara Only finished buildings count.", "main", "" }, { "Which aircraft", "bomber fighter jet b-52 f-35 f-15 f-16 a-10 Mix as many kinds as you like. Click one to set how many and its equipment. They come from your stock.", "main", "" }, { "Back to all aircraft", "", "main", "" }, { "How many", "In total, those already there count", "main", "" }, { "One more", "", "main", "" }, { "Fill the rest", "", "main", "" }, { "None", "", "main", "" }, { "Its weapons", "loadout peralatan senjata bom amraam jdam harm alcm custom", "main", "" }, { "Back to all places", "", "main", "" }, { "Replace aircraft outside the plan", "When no place is empty. They are scrapped for half their price", "main", "" } } } })
function group.start.order()
local UI = { at = group.ui("order") }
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
  G.BC_RELOAD["production.lua"] = true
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
local Mine = (function()   -- your own buildings: one list for all BC windows (G.BC_MINE). The server has 30,000 buildings; reading them all
  -- again and again was the main reason for lag. Read once, then kept up to date by events; read again every 30 minutes.
  local env = (getgenv and getgenv()) or _G
  local R = env.BC_MINE
  if type(R) == "table" and R.v == 1 then return R end
  R = { v = 1, of = {}, by = {}, lists = {}, count = 0, ready = false }
  env.BC_MINE = R
  local me = game:GetService("Players").LocalPlayer.UserId
  local fresh = {}
  local function add(m)   -- false = the game has not told whose it is yet
    if R.of[m] then return true end
    local owner = m:GetAttribute("PlacementOwnerUserId")
    if owner ~= me then return owner ~= nil end
    local t = m:GetAttribute("RoadTemplateName") or ""
    R.by[t] = R.by[t] or {}
    R.by[t][m], R.of[m], R.count = true, t, R.count + 1
    R.lists[t], R.all = nil, nil
    return true
  end
  local function drop(m)
    local t = R.of[m]
    if not t then return end
    R.by[t][m], R.of[m], R.count = nil, nil, R.count - 1
    R.lists[t], R.all = nil, nil
  end
  function R.list(t)   -- your buildings of one template, or all of them
    local list = t and R.lists[t] or not t and R.all
    if list then return list end
    list = {}
    for m in pairs(t and (R.by[t] or {}) or R.of) do list[#list + 1] = m end
    if t then R.lists[t] = list else R.all = list end
    return list
  end
  task.spawn(function()
    local placed = workspace:WaitForChild("PlacedRoads", 60)
    if not placed then return end
    placed.ChildAdded:Connect(function(m) fresh[#fresh + 1] = { m, os.clock(), 0 } end)
    placed.ChildRemoved:Connect(drop)
    local fullAt = -math.huge
    while env.BC_MINE == R do
      if os.clock() - fullAt > 1800 then
        fullAt = os.clock()
        for i, m in ipairs(placed:GetChildren()) do
          add(m)
          if i % 1000 == 0 then task.wait() end   -- spread over many frames
        end
        for m in pairs(table.clone(R.of)) do if not m.Parent then drop(m) end end
        R.ready = true
      end
      local now, todo, keep = os.clock(), fresh, {}
      fresh = keep
      for _, e in ipairs(todo) do
        if now - e[2] < 1 then keep[#keep + 1] = e   -- attributes need a moment
        elseif e[1].Parent and not add(e[1]) and e[3] < 3 then keep[#keep + 1] = { e[1], now + 2, e[3] + 1 } end
      end
      task.wait(0.5)
    end
  end)
  return R
end)()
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
  CATEGORIES = { "Firearms", "Vehicles", "Artillery", "Drones", "Missiles", "Interceptors", "Naval", "Helicopters" },   -- the game keeps jets and planes under Helicopters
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
local st = { status = "Set targets, then press Start ordering.", msg = "", msgAt = 0 }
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
  if E.list and os.clock() - E.listAt < 3 then return E.list end
  local list = {}
  for t in pairs(K.FACTORIES) do for _, m in ipairs(Mine.list(t)) do list[#list + 1] = m end end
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
  if Packs.IsLockedFor(lp, o) then return "needs a pack" end
  if Orders.IsDevelopmentLocked(lp, o) then return "locked" end
  if not Research.IsResearched(lp, o.id) then return "not researched" end
  local any = false
  for _, f in ipairs(factories) do
    if Orders.SupportsFactory(o, f.model:GetAttribute("RoadTemplateName")) then any = true break end
  end
  return not any and "no factory" or nil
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
    local why = text ~= "" and text or "refused by the game"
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
    st.status = ("Checking factories: %d loaded (last time %d)..."):format(snap.total, state.known)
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
  if poor then tail[#tail + 1] = "not enough money for " .. poor.displayName end
  if snap.full > 0 then tail[#tail + 1] = ("%d factories have full storage"):format(snap.full) end
  if #sum.blocked > 0 then tail[#tail + 1] = "cannot make: " .. table.concat(sum.blocked, ", ") end
  local head
  if sum.kinds == 0 then head = "No target yet."
  elseif sum.left == 0 then head = #sum.blocked < sum.kinds and "Every target is met. Still watching." or "Nothing can be ordered."
  elseif #list > 0 and #jobs == 0 and snap.slots == 0 then head = ("Factory queues are full, %s more waiting."):format(commas(sum.left))
  else head = ("Ordering, %s to go."):format(commas(math.max(0, sum.left - sent))) end
  st.status = head .. (#tail > 0 and ("\n" .. table.concat(tail, ". ")) or "")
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
  V.stats = ("%d factories, %s in the queues"):format(snap.total, commas(queuedAll))
  for _, s in ipairs(V.shown) do
    local o = Orders.Get(s.id)
    if o then V.rows[s.id] = { have = E.stock(o), queued = snap.queued[s.id] or 0, blocked = E.why(o, snap.factories) ~= nil,
      cost = o.category == "Helicopters" and Orders.MoneyCostFor(lp, o) or nil } end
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
      st.status = "Stopped. What is queued is still produced."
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
local UI = UI.at
-- ===== panel =====
V.mil = { count = 0, orders = 0, used = 0, list = "", status = "", at = -math.huge }   -- queues of the Large Military Factories: written by milclear.lua
local win
win = UI.window({ name = "BCOrder", title = "Auto Order", order = 62, x = 0.35, y = 0.08, w = 460, h = 640, conns = conns, current = current, keyFile = "bc_key_order.txt",
  sub = function() return running and "Ordering until every target is met" or "Stopped" end,
  tabs = { { "weapons", "Weapons" }, { "targets", function()
    local n = 0
    for _ in pairs(state.targets) do n += 1 end
    return n > 0 and ("My targets (%d)"):format(n) or "My targets"
  end } } })
do
  local cat = "Drones"
  local function catName(c) return c == "Helicopters" and "Aircraft" or c end
  local function targetField(s, w, when)
    s:field({ label = w.name, find = w.category == "Helicopters" and "aircraft jet plane helicopter pesawat heli" or w.category, go = function() cat = w.category end, width = 104, placeholder = "Target", follow = true, when = when, help = function()
      local d = V.rows[w.id]
      if not d then return "Loading" end
      return ("%s%s in stock, %s queued%s"):format(d.cost and "$" .. commas(d.cost) .. " each, " or "", commas(d.have), commas(d.queued), d.blocked and ". Cannot be made now" or "")
    end, get = function() local t = state.targets[w.id] or 0 return t > 0 and commas(t) or "" end, set = function(text)
      local n = parseCount(text)
      if not n then
        st.msg, st.msgAt = ("\"%s\" is not a number. Try 4000, 10k or 1jt"):format(text), os.clock()
        n = state.targets[w.id] or 0
      end
      state.targets[w.id] = n > 0 and n or nil
      E.refused[w.id] = nil
      saveState()
      return n > 0 and commas(n) or ""
    end })
  end
  local p = win.page("weapons")
  local opts = {}
  for i, name in ipairs(K.CATEGORIES) do opts[i] = { name, catName(name) } end
  p:choice({ options = opts, cols = 4, get = function() return cat end, pick = function(k) cat = k end })
  local s = p:section(function() return catName(cat) end, { help = "Type how many you want to own. Stock and queue both count." })
  for _, w in ipairs(V.shown) do targetField(s, w, function() return cat == w.category end) end
  p = win.page("targets")
  s = p:section("Weapons with a target", { help = "Clear a box to stop ordering that weapon." })
  s:note({ when = function() return next(state.targets) == nil end, text = "No target yet. Set one in the Weapons tab." })
  for _, w in ipairs(V.shown) do targetField(s, w, function() return state.targets[w.id] ~= nil end) end
  s = p:section("Factories", { find = "clear all large military queue antrian pesanan militer hapus kosongkan", help = function() return V.stats end })
  s:field({ label = "Longest queue per factory", help = "1 to 50", width = 80, get = function() return state.depth end, set = function(t)
    state.depth = math.clamp(parseCount(t) or state.depth, 1, K.QUEUE_MAX)
    saveState()
    return state.depth
  end })
  -- Clear all sits next to Start: it undoes what Start does, and is there on both tabs
  local M = V.mil
  local function sure() return M.armed ~= nil and os.clock() - M.armed < 8 end
  win.footer:note({ max = 88, text = function()
    if M.busy then return M.status end
    if sure() then return ("Empties %d Large Military Factories: %s. Ordering stops. Your stock and targets stay."):format(M.used, M.list) end
    if os.clock() - M.at < 12 then return M.status end
    if os.clock() - st.msgAt > 10 then st.msg = "" end
    return st.status .. (st.msg ~= "" and ("\n" .. st.msg) or "")
  end })
  win.footer:buttons({ { text = function() return M.busy and "Stop clearing" or sure() and ("Clear %d?"):format(M.orders) or M.orders > 0 and ("Clear all (%d)"):format(M.orders) or "Clear all" end,
    kind = function() return (M.busy or sure()) and "danger" or M.orders > 0 and "plain" or "off" end, click = function()
      if M.busy then M.stop = true
      elseif M.orders == 0 then M.status, M.at = M.count == 0 and "No Large Military Factory is loaded. Look at your city for a moment" or "The Large Military Factories have no orders waiting", os.clock()
      elseif sure() then M.armed, M.want = nil, true
      else M.armed = os.clock() end
    end }, { text = function() return running and "Stop ordering" or next(state.targets) and "Start ordering" or "Set a target first" end,
    kind = function() return running and "danger" or next(state.targets) and "primary" or "off" end, click = function()
      if not current() then return end
      if not running and not next(state.targets) then win.tab = "weapons" return end
      running = not running
      state.auto = running
      saveState()
    end } }, { big = true })
end
local gui = win.gui
win.run()
LOAD.step("panel tampil di " .. tostring(GUI_PARENT))

local function stop()
  alive, running = false, false
  for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
  pcall(function() gui:Destroy() end)
end

-- Large Military Factories: empties their queues, with the game's own button: MilitaryAction("ClearQueue", factory, "", request id, 0). That also
-- switches off the automatic repeat of a factory. The queue is the attribute WeaponOrderQueue ("a|b|c")
task.spawn(function()
  local M, T = V.mil, "LargeMilitaryFactory"
  local act = RS:WaitForChild("MilitaryRemotes", 20)
  act = act and act:WaitForChild("MilitaryAction", 20)
  local names, id = {}, 1879048192   -- request numbers of our own, away from those of the game's windows and of Order weapons
  task.spawn(function()   -- own thread: it calls a game module
    local ok, O = pcall(function() return require(RS:WaitForChild("WeaponOrders", 10)) end)
    if ok and type(O) == "table" and type(O.GetOrderedItems) == "function" then for _, o in ipairs(O.GetOrderedItems()) do names[o.id] = o.displayName end end
  end)
  local function look()
    local by, full, orders, count = {}, {}, 0, 0
    for _, m in ipairs(Mine.list(T)) do
      if m.Parent then
        count += 1
        local n = 0
        for o in tostring(m:GetAttribute("WeaponOrderQueue") or ""):gmatch("[^|]+") do n += 1 by[o] = (by[o] or 0) + 1 end
        if n > 0 or (m:GetAttribute("WeaponAutoOrders") or "") ~= "" then full[#full + 1] = m end
        orders += n
      end
    end
    local kinds = {}
    for o, n in pairs(by) do kinds[#kinds + 1] = { o, n } end
    table.sort(kinds, function(a, b) if a[2] ~= b[2] then return a[2] > b[2] end return a[1] < b[1] end)
    local text = {}
    for i = 1, math.min(#kinds, 3) do text[i] = kinds[i][2] .. " " .. (names[kinds[i][1]] or kinds[i][1]) end
    if #kinds > 3 then text[#text + 1] = #kinds - 3 .. (#kinds == 4 and " more kind" or " more kinds") end
    M.count, M.orders, M.used, M.list = count, orders, #full, table.concat(text, ", ")
    return full
  end
  local function clear()
    M.status = "Clearing"
    local paused = G.BC_ORDER and G.BC_ORDER.pause and G.BC_ORDER.pause()
    look()
    local before = M.orders
    for round = 1, 3 do   -- the game may drop some when many come at once
      local left = look()
      if #left == 0 then break end
      for i, m in ipairs(left) do
        if not current() or M.stop then break end
        M.status = ("Clearing factory %d of %d"):format(i, #left)
        id += 1
        pcall(act.FireServer, act, "ClearQueue", m, "", id, 0)
        task.wait(0.12 * round)
      end
      if M.stop then break end
      task.wait(1.5)
    end
    local left = look()
    M.status = (M.stop and "Stopped. " or "") .. ("%d orders cleared"):format(math.max(before - M.orders, 0))
      .. (#left > 0 and not M.stop and (", %d factories did not do it"):format(#left) or "") .. (paused and ". Ordering is stopped" or "")
  end
  local at = -math.huge
  while current() and gui.Parent do
    if M.want then
      M.want, M.stop, M.busy = false, false, true
      local ok, err = pcall(clear)
      if not ok then M.status = "Error: " .. tostring(err) end
      M.busy, M.at, at = false, os.clock(), -math.huge
    end
    if act and os.clock() - at > 2 then at = os.clock() pcall(look) end
    task.wait(0.2)
  end
end)
G.BC_ORDER = { pause = function()   -- Clear all empties the queues: do not fill them again. The targets stay
  local was = running
  running, state.auto = false, false
  saveState()
  return was
end, stop = stop, show = function() win.visible = not win.visible end, shown = function() return win.visible end }
-- after a rejoin: go on only if it was running before (E.safe still waits for the factories to load)
if type(G.BC_RESUME) == "table" and G.BC_RESUME["production.lua"] then
  G.BC_RESUME["production.lua"] = nil
  if state.auto then running = true end
end
end
local ok, err = xpcall(main, function(e) return tostring(e) .. string.char(10) .. debug.traceback() end)
if not ok then
  LOAD.step("ERROR " .. tostring(err))
  warn("[Auto Order]", err)
  LOAD.notify("Gagal: " .. tostring(err):sub(1, 180))
end

end
function group.start.factories()
local UI = { at = group.ui("factories") }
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
  SCAN_EVERY = 10,     -- detik antar-scan daftar
  ROWS = 9,            -- baris produk yang terlihat
}
local alive, conns = true, {}
local function current() return alive and G.BCStopOrderRun == RUN_ID end
local V = { visible = true, msg = "Looking at your factories...", rescan = true, stopPicked = false, stopAll = false,
  confirmAt = -math.huge, page = 0, busy = false }
local groups = {}        -- { id, name, list = {pabrik...} } urut nama
local picked = {}        -- order id -> true

local UI = UI.at
-- ===== panel =====
V.count, V.nameOf = 0, tostring        -- V.count = your factories that make nothing
local win
win = UI.window({ name = "BCStopOrder", title = "Factories", order = 69, x = 0.4, y = 0.1, w = 440, h = 620, conns = conns, current = current, keyFile = "bc_key_stoporder.txt",
  sub = function()
    local n = 0
    for _, g in ipairs(groups) do n += #g.list end
    return n == 0 and "Nothing is being produced" or ("%d factories are producing"):format(n)
  end })
do
  local function pickedCount()
    local n = 0
    for _, g in ipairs(groups) do if picked[g.id] then n += #g.list end end
    return n
  end
  local p = win.page()
  local s = p:section("Being produced", { help = "Tick what should stop." })
  s:list({ empty = "No production running", items = function()
    local rows = {}
    for _, g in ipairs(groups) do
      rows[#rows + 1] = { title = V.nameOf(g.id), side = #g.list == 1 and "1 factory" or #g.list .. " factories", check = picked[g.id] == true, click = function() picked[g.id] = not picked[g.id] or nil end }
    end
    return rows
  end })
  s:buttons({ { text = function() return next(picked) and "Clear choice" or "Choose all" end, click = function()
    local any = next(picked) ~= nil
    picked = {}
    if not any then for _, g in ipairs(groups) do picked[g.id] = true end end
  end } }, { when = function() return #groups > 0 end })
  s = p:section("Start again")
  s:action({ label = "Start all factories", find = "resume idle", help = function() return V.count > 0 and (V.count == 1 and "1 factory is idle" or V.count .. " factories are idle") or "None of your factories is idle" end,
    text = "Start", kind = function() return V.count > 0 and "primary" or "off" end, click = function() V.restart = true end })
  s = p:section("Upgrade")
  s:action({ label = "Upgrade all industry", help = "Factories, refineries, pumps, mines and steel to the highest level. Costs game money", width = 112,
    text = function() return V.upBusy and "Stop" or "Upgrade" end, kind = function() return V.upBusy and "danger" or "plain" end, click = function() if V.upBusy then V.upStop = true else V.upgrade = true end end })
  s:action({ label = "Upgrade all shops", find = "commercial toko kantor building", help = "Shops, offices and other commercial buildings to level 10. The first click only shows the price", width = 112,
    text = function() return V.upBusy and "Stop" or V.shopAt and os.clock() - V.shopAt < 20 and "Pay" or "Upgrade" end, kind = function() return V.upBusy and "danger" or V.shopAt and os.clock() - V.shopAt < 20 and "primary" or "plain" end,
    click = function() if V.upBusy then V.upStop = true else V.shops = true end end })
  win.footer:note({ max = 60, text = function() return V.msg end })
  win.footer:buttons({ { text = function() local n = pickedCount() return n > 0 and ("Stop chosen (%d)"):format(n) or "Tick something to stop" end,
    kind = function() return pickedCount() > 0 and "danger" or "off" end, click = function() if next(picked) then V.stopPicked = true end end } }, { big = true })
end
local gui = win.gui

G.BC_STOPORDER = { show = function() win.visible = not win.visible end, shown = function() return win.visible end, stop = function()
  alive = false
  for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
  pcall(function() gui:Destroy() end)
end }

win.run()
-- ===== game (after the panel) =====
local Placed = workspace:WaitForChild("PlacedRoads")
local Mine = (function()   -- your own buildings: one list for all BC windows (G.BC_MINE). The server has 30,000 buildings; reading them all
  -- again and again was the main reason for lag. Read once, then kept up to date by events; read again every 30 minutes.
  local env = (getgenv and getgenv()) or _G
  local R = env.BC_MINE
  if type(R) == "table" and R.v == 1 then return R end
  R = { v = 1, of = {}, by = {}, lists = {}, count = 0, ready = false }
  env.BC_MINE = R
  local me = game:GetService("Players").LocalPlayer.UserId
  local fresh = {}
  local function add(m)   -- false = the game has not told whose it is yet
    if R.of[m] then return true end
    local owner = m:GetAttribute("PlacementOwnerUserId")
    if owner ~= me then return owner ~= nil end
    local t = m:GetAttribute("RoadTemplateName") or ""
    R.by[t] = R.by[t] or {}
    R.by[t][m], R.of[m], R.count = true, t, R.count + 1
    R.lists[t], R.all = nil, nil
    return true
  end
  local function drop(m)
    local t = R.of[m]
    if not t then return end
    R.by[t][m], R.of[m], R.count = nil, nil, R.count - 1
    R.lists[t], R.all = nil, nil
  end
  function R.list(t)   -- your buildings of one template, or all of them
    local list = t and R.lists[t] or not t and R.all
    if list then return list end
    list = {}
    for m in pairs(t and (R.by[t] or {}) or R.of) do list[#list + 1] = m end
    if t then R.lists[t] = list else R.all = list end
    return list
  end
  task.spawn(function()
    local placed = workspace:WaitForChild("PlacedRoads", 60)
    if not placed then return end
    placed.ChildAdded:Connect(function(m) fresh[#fresh + 1] = { m, os.clock(), 0 } end)
    placed.ChildRemoved:Connect(drop)
    local fullAt = -math.huge
    while env.BC_MINE == R do
      if os.clock() - fullAt > 1800 then
        fullAt = os.clock()
        for i, m in ipairs(placed:GetChildren()) do
          add(m)
          if i % 1000 == 0 then task.wait() end   -- spread over many frames
        end
        for m in pairs(table.clone(R.of)) do if not m.Parent then drop(m) end end
        R.ready = true
      end
      local now, todo, keep = os.clock(), fresh, {}
      fresh = keep
      for _, e in ipairs(todo) do
        if now - e[2] < 1 then keep[#keep + 1] = e   -- attributes need a moment
        elseif e[1].Parent and not add(e[1]) and e[3] < 3 then keep[#keep + 1] = { e[1], now + 2, e[3] + 1 } end
      end
      task.wait(0.5)
    end
  end)
  return R
end)()
local Action = RS:WaitForChild("FactoryRemotes"):WaitForChild("FactoryAction")
-- nama produk dari modul game, dibaca di thread sendiri (thread yang memanggil modul game tidak boleh menyentuh panel)
local names = {}
local function orderName(id) return names[id] or id end
V.nameOf = orderName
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

-- which products a kind of building can make: kinds[template] = { [id] = true, first = id }. Own thread, it requires a game module.
local kinds = {}
task.spawn(function()
  local ok, Orders = pcall(function() return require(RS:WaitForChild("FactoryOrders", 10)) end)
  if not ok or type(Orders) ~= "table" or type(Orders.GetOrderedItems) ~= "function" then return end
  local new = {}
  for _, o in ipairs(Orders.GetOrderedItems()) do
    for t in pairs(o.factories or {}) do
      new[t] = new[t] or {}
      new[t][o.id] = true
      if not o.fleet then new[t].first = new[t].first or o.id end
    end
  end
  kinds, V.rescan = new, true
end)

local function scan()
  local by = {}
  for _, m in ipairs(Mine.list()) do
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

-- what an idle factory should make: what was stopped here, else what most of your factories of that kind make, else the
-- first product of that kind that is not a vehicle for the fleet
local function orderFor(m)
  local mine = stopped[posKey(m) or ""]
  if mine then return mine end
  local t, count, best = m:GetAttribute("RoadTemplateName"), {}, nil
  local can = kinds[t]
  if not can then return nil end
  for _, o in ipairs(Mine.list(t)) do
    local id = o:GetAttribute("ActiveFactoryOrder")
    if id and can[id] then
      count[id] = (count[id] or 0) + 1
      if not best or count[id] > count[best] then best = id end
    end
  end
  return best or can.first
end
local function idleFactories()
  local list = {}
  for _, m in ipairs(Mine.list()) do
    if m.Parent and (kinds[m:GetAttribute("RoadTemplateName")] or stopped[posKey(m) or ""]) and (m:GetAttribute("ActiveFactoryOrder") or "") == ""
      and m:GetAttribute("UnderConstruction") ~= true and m:GetAttribute("Destroyed") ~= true then list[#list + 1] = m end
  end
  return list
end

-- every idle factory, up to 3 rounds: the server drops some when many come at once
local function restartAll()
  local first = idleFactories()
  local left = first
  for round = 1, 3 do
    for i, m in ipairs(left) do
      if not current() then return end
      local id = orderFor(m)
      if id then
        V.msg = ("Starting %d of %d factories%s"):format(i, #left, round > 1 and ", try " .. round or "")
        pcall(Action.FireServer, Action, "SetOrder", m, id)
        task.wait(K.SEND_GAP * round)
      end
    end
    task.wait(1.5)
    left = idleFactories()
    if #left == 0 then break end
  end
  local keep = {}
  for _, m in ipairs(left) do local key = posKey(m) if key and stopped[key] then keep[key] = stopped[key] end end
  stopped = keep
  saveStopped()
  if #left == 0 then V.msg = ("Done: %d factories started, none is idle."):format(#first) return end
  local by, names2 = {}, {}
  for _, m in ipairs(left) do local t = m:GetAttribute("RoadTemplateName") or "?" by[t] = (by[t] or 0) + 1 end
  for t, n in pairs(by) do names2[#names2 + 1] = n .. " " .. t end
  table.sort(names2)
  V.msg = ("%d started, %d stay idle, the game refuses them: %s"):format(math.max(#first - #left, 0), #left, table.concat(names2, ", "))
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
      for _, m in ipairs(Mine.list()) do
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
      for _, m in ipairs(Mine.list()) do
        if V.upStop or not current() then break end
        local t = m:GetAttribute("RoadTemplateName")
        if t and m:GetAttribute("PlacementOwnerUserId") == lp.UserId and m:GetAttribute("UnderConstruction") ~= true
          and m:GetAttribute("Destroyed") ~= true then
          if factoryT[t] and (tonumber(m:GetAttribute("IndustryUpgradeLevel")) or 0) < 5 then
            pcall(Action.FireServer, Action, "Upgrade", m, "")
            sent, any = sent + 1, true
            V.msg = ("Upgrading, round %d: %d orders sent..."):format(round, sent)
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
        V.msg = ("Upgrading, round %d: every %s..."):format(round, t)
        task.wait(2.6)
      end
      if not any or V.upStop then break end
      task.wait(2)
      if levels() <= before then stalled = true break end   -- nothing went up: out of money (or all at max)
    end
    V.msg = V.upStop and ("Upgrade stopped after %d orders."):format(sent)
      or stalled and ("Nothing went up in round %d, probably not enough money. %d orders sent."):format(rounds, sent)
      or ("Upgrade done: %d orders in %d rounds. The rest is at the highest level."):format(sent, rounds)
  end)
  if not ok then V.msg = "Upgrade error: " .. tostring(err) end
  V.upBusy, V.upStop = false, false
end

-- UPGRADE ALL SHOPS (commercial buildings, ShopUpgrades: attribute ShopUpgradeLevel, 10 levels, +6% income each). It costs about
-- 21 times the price of the building, so the first click only counts, the second within 20 s spends the money.
-- ShopUpgradeRemotes.UpgradeAll(one shop) = every shop of that kind one level (paced 2.5 s like the game's button). Cheapest kinds first.
K.SHOP_GAP, K.CONFIRM = 2.6, 20
local function money(n)
  local s, k = ("%d"):format(n), nil
  repeat s, k = s:gsub("^(-?%d+)(%d%d%d)", "%1,%2") until k == 0
  return "$" .. s
end
local function shopKinds()
  local SU, BC = require(RS:WaitForChild("ShopUpgrades", 5)), require(RS:WaitForChild("BuildCatalog", 5))
  local by, list, total = {}, {}, { n = 0, cost = 0, gain = 0 }
  for _, m in ipairs(Mine.list()) do
    local t = m:GetAttribute("RoadTemplateName")
    if t and m:GetAttribute("PlacementOwnerUserId") == lp.UserId and m:GetAttribute("UnderConstruction") ~= true and m:GetAttribute("Destroyed") ~= true then
      local item = BC.GetItemByTemplateName(t)
      if item and SU.IsUpgradeable(item) then
        local level = SU.Level(m)
        if level < SU.MaxLevel then
          local g = by[t]
          if not g then g = { name = item.displayName or t, price = item.cost or 0, list = {} } by[t] = g list[#list + 1] = g end
          g.list[#g.list + 1] = m
          total.n += 1
          total.gain += SU.Income(item, SU.MaxLevel) - SU.Income(item, level)
          for l = level, SU.MaxLevel - 1 do total.cost += SU.Cost(item, l) or 0 end
        end
      end
    end
  end
  table.sort(list, function(a, b) return a.price < b.price end)
  return list, total, SU
end
local function upgradeShops()
  V.upBusy, V.upStop = true, false
  local ok, err = pcall(function()
    local kinds, total, SU = shopKinds()
    if total.n == 0 then V.shopAt, V.msg = nil, "Every shop is already at the highest level." return end
    if not V.shopAt or os.clock() - V.shopAt > K.CONFIRM then
      V.shopAt = os.clock()
      V.msg = ("%d shops to level %d cost %s and add %s a payday. Click again to pay."):format(total.n, SU.MaxLevel, money(total.cost), money(total.gain))
      return
    end
    V.shopAt = nil
    local all = RS:WaitForChild("ShopUpgradeRemotes", 5):WaitForChild("UpgradeAll", 5)
    local gained = 0
    for i, g in ipairs(kinds) do
      local misses = 0
      while current() and not V.upStop do
        local before, open = 0, nil
        for _, m in ipairs(g.list) do
          local l = SU.Level(m)
          before += l
          if m.Parent and l < SU.MaxLevel then open = open or m end
        end
        if not open then break end
        V.msg = ("Upgrading shops, kind %d of %d: %s"):format(i, #kinds, g.name)
        pcall(all.FireServer, all, open)
        task.wait(K.SHOP_GAP)
        local now = 0
        for _, m in ipairs(g.list) do now += SU.Level(m) end
        gained += math.max(now - before, 0)
        misses = now > before and 0 or misses + 1
        if misses >= 3 then V.msg = ("Stopped at %s: nothing goes up, probably not enough money. %d levels gained."):format(g.name, gained) return end
      end
      if V.upStop or not current() then V.msg = ("Upgrade stopped, %d levels gained."):format(gained) return end
    end
    V.msg = ("All shops are at the highest level, %d levels gained."):format(gained)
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
        V.msg = ("Stopping %d/%d factories..."):format(sent, total)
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
  V.msg = still == 0 and ("Done: %d factories stopped."):format(sent)
    or ("%d sent, %d still running. Try again."):format(sent, still)
end

-- worker: game side only, never touches the panel
task.spawn(function()
  local lastScan = -math.huge
  while current() and gui.Parent do
    local ok, err = pcall(function()
      if V.stopPicked then
        scan()
        local list = {}
        for _, g in ipairs(groups) do if picked[g.id] then list[#list + 1] = g end end
        V.stopPicked = false
        stopGroups(list)
        picked, V.rescan = {}, true
      end
      if V.upgrade then
        V.upgrade = false
        if not V.upBusy then task.spawn(upgradeAll) end
      end
      if V.shops then
        V.shops = false
        if not V.upBusy then task.spawn(upgradeShops) end
      end
      if V.restart then
        V.restart = false
        restartAll()
        V.rescan = true
      end
      if V.rescan or os.clock() - lastScan > K.SCAN_EVERY then
        V.rescan, lastScan = false, os.clock()
        scan()
        V.count = #idleFactories()
        if V.msg == "Looking at your factories..." then V.msg = "" end
      end
    end)
    if not ok then V.msg = "Error: " .. tostring(err) end
    task.wait(0.2)
  end
end)

end
function group.start.air()
local UI = { at = group.ui("air") }
-- Build and Conquer: AIRCRAFT. Fills the empty places of jet aprons, hangars, airports and helipads with a mix the player chooses: so many
-- of each kind, every kind with its own equipment. Only used inside the Production window. Same requests as the game's own windows:
--   HeliRemotes.Base (base, "Buy", spot, kind)  puts one from your stock on an empty place (3 requests a second at most)
--   (base, "LoadoutAll", spot, "<station><code>...")  every parked jet of that kind at once (one by one is refused: "Wait a moment before the
--   next loadout change"); (base, "PalletsAll", spot, "11")  C-130J / A400M; (base, "Scrap", spot)
-- What stands where: the AirWing attribute of the base, read with the game's HeliKinds.Decode.
if game.GameId ~= 10757247806 and game.PlaceId ~= 128932993700586 then return end
local G = (getgenv and getgenv()) or _G
if G.BC_AIR then pcall(G.BC_AIR.stop) G.BC_AIR = nil end
local alive, conns = true, {}
local function current() return alive end
local GUI_PARENT = (gethui and gethui()) or game:GetService("CoreGui")
local RS, Http = game:GetService("ReplicatedStorage"), game:GetService("HttpService")
local lp = game:GetService("Players").LocalPlayer
local K = { GAP = 0.4, ANSWER = 6, LOG = "bc_air_log.txt", FILE = "bc_air_plan.json", CONFIRM = 20 }
local GROUPS = {   -- key, title, building templates
  { "apron", "Jet aprons", { "MilitaryApron" } }, { "hangar", "Military hangars", { "SmallHangarMilitary", "MilitaryHangarLarge" } },
  { "airport", "Civil airport", { "TerminalSmall", "SmallHangarCivilian", "LargeHangarCivilian" } }, { "pad", "Helipads", { "Helipad" } } }
-- equipment by purpose: every station takes the first one of the list that fits there. The first entry is what it is about
local ROLES = {
  { "bomb", "Bomber", { "JDAM", "AMRAAM", "Sidewinder", "GunPod" } }, { "heavy", "Heavy bombs", { "GBU31", "JDAM", "AMRAAM", "Sidewinder", "GunPod" } },
  { "air", "Air to air", { "AMRAAM", "Sidewinder", "GunPod" } }, { "glide", "Glide bombs, from far away", { "GlideBomb", "AMRAAM", "Sidewinder", "GunPod" } },
  { "alcm", "Cruise missiles (ALCM)", { "ALCM", "JDAM" } }, { "cruise", "Cruise missiles (Tomahawk)", { "Cruise", "AMRAAM", "Sidewinder", "JDAM", "GunPod" } },
  { "harm", "Against air defence radar", { "HARM", "AMRAAM", "Sidewinder", "JDAM", "GunPod" } } }
local ABOUT = {   -- one short line for each weapon; a new one shows the game's own text
  JDAM = "Guided bomb, 1,000 lb", GBU31 = "Guided bomb, 2,000 lb, bigger blast", GBU12 = "Guided bomb, 500 lb, small and light", KAB500L = "Russian guided bomb, 500 kg",
  GlideBomb = "Guided bomb, dropped from 1,800 studs", HARM = "Hunts air defence radar", Cruise = "Very long range, uses your GLCMs", ALCM = "Very long range, uses your ALCMs",
  ALBM = "Hypersonic, uses your Hypersonic BMs", GunPod = "Cannon for strafing", AMRAAM = "Against aircraft, medium range", R77 = "Against aircraft, medium range, Russian",
  R27R = "Against aircraft, medium range, Russian", Aspide = "Against aircraft, medium range, Italian", Skyflash = "Against aircraft, medium range, British", AIM7 = "Against aircraft, older",
  Sidewinder = "Against aircraft, short range", Magic2 = "Against aircraft, short range, French", Mistral = "Against aircraft, short range, very light" }
-- S: written by the worker, read by the panel. V: written by clicks
local S = { ready = false, groups = {}, kinds = {}, gear = {}, slots = {}, status = "", busy = false }
-- V.want[kind] = { n = how many should stand there in the end, or "rest" = every place that is left, gear = "keep", the key of a ready-made
-- set, or "custom" with text = the set the player put together } (saved)
local V = { where = { apron = true, hangar = true }, want = {}, kind = nil, replace = false, start = false, stop = false, armed = nil }
pcall(function()
  local d = Http:JSONDecode(readfile(K.FILE))
  for id, w in pairs(d.want) do if w.n == "rest" or tonumber(w.n) then V.want[id] = { n = w.n, gear = tostring(w.gear or "keep"), text = type(w.text) == "string" and w.text or nil } end end
  V.where = { apron = d.where.apron == true, hangar = d.where.hangar == true, airport = d.where.airport == true, pad = d.where.pad == true }
end)
local function log(t)
  local line = os.date("%m-%d %H:%M:%S ") .. t .. "\n"
  if not pcall(appendfile, K.LOG, line) then pcall(writefile, K.LOG, line) end
end
local UI = UI.at
-- ===== panel =====
local win
do
  local function kind() for _, k in ipairs(S.kinds) do if k.id == V.kind then return k end end end
  local function changed() V.change, V.dirty, V.armed = (V.change or 0) + 1, true, nil end
  local function setCount(n)   -- how many of the chosen aircraft; 0 = not part of the plan
    if S.busy or not V.kind then return end
    local old = V.want[V.kind]
    V.want[V.kind] = n ~= 0 and { n = n, gear = old and old.gear or "keep", text = old and old.text } or nil
    changed()
  end
  local function geared() return (S.equip or 0) > 0 end   -- somebody on its place still has other weapons
  local function weapons(k)   -- "95 have these weapons, loaded 60%"
    if not k.geared then return "" end
    return ("%d of %d have these weapons"):format(k.geared, k.same) .. (k.load and (k.load < 100 and (", loaded %d%%"):format(k.load) or ", fully loaded") or "")
  end
  win = UI.window({ name = "BCAir", title = "Airfields", order = 63, conns = conns, current = current, keyFile = "bc_key_air.txt",
    sub = function()
      if S.busy then return "Working on your bases" end
      local n = 0
      for _ in pairs(V.want) do n += 1 end
      return n == 0 and "Nothing planned yet" or n == 1 and "1 kind of aircraft planned" or n .. " kinds of aircraft planned"
    end,
    tick = function()
      V.shown = win.visible
      if V.armed and os.clock() - V.armed > K.CONFIRM then V.armed = nil end
    end })
  local p = win.page()
  local function listing() return kind() == nil end
  local function planned() return not listing() end
  local function want()   -- choosing weapons puts the aircraft into the plan: those already there, or one
    local k = kind()
    if k and not V.want[k.id] then V.want[k.id] = { n = math.max(k.same, 1), gear = "keep" } end
    return k and V.want[k.id]
  end
  local function slot() return V.slot and S.slots[V.slot] or nil end
  local s = p:section("Where", { when = listing, find = "jet apron hangar helipad airport pesawat bandara", help = "Only finished buildings count." })
  for _, g in ipairs(GROUPS) do
    s:toggle({ label = g[2], help = function()
      local n = S.groups[g[1]]
      if not n then return "Loading" end
      if n.bases == 0 then return "You have none" end
      return ("%d built, %d of %d places in use"):format(n.bases, n.used, n.places) .. (g[1] == "pad" and ". Osprey Capture needs empty pads" or "")
    end, get = function() return V.where[g[1]] == true end, click = function() if not S.busy then V.where[g[1]] = not V.where[g[1]] changed() end end })
  end
  s = p:section("Which aircraft", { when = listing, find = "bomber fighter jet b-52 f-35 f-15 f-16 a-10", help = "Mix as many kinds as you like. Click one to set how many and its equipment. They come from your stock." })
  s:list({ empty = "Nothing yet", emptyHelp = function() return S.ready and "Research or order an aircraft first" or "Loading" end, items = function()
    local rows = {}
    for _, k in ipairs(S.kinds) do
      local w = V.want[k.id]
      rows[#rows + 1] = { title = k.name, dim = not w and k.stock == 0 and k.same == 0, side = w and (w.n == "rest" and "Fills the rest" or w.n .. " wanted") or "",
        sub = ("%d in stock, %d placed"):format(k.stock, k.same) .. (w and k.place > 0 and (", %d to place"):format(k.place) or "")
          .. (w and k.missing > 0 and (", %d not possible: %s"):format(k.missing, k.why or "") or "") .. (k.known and "" or ", not researched"),
        click = function() V.kind, V.slot = k.id, nil V.change = (V.change or 0) + 1 end }
    end
    return rows
  end })
  s = p:section(function() local k = kind() return k and k.name or "" end, { when = function() return not listing() and slot() == nil end, help = function()
    local k = kind()
    return k and ("%d in stock, %d placed"):format(k.stock, k.same) .. (k.place > 0 and (", %d to place"):format(k.place) or "") .. (k.missing > 0 and (", %d not possible: %s"):format(k.missing, k.why or "") or "") .. (k.geared and ".\n" .. weapons(k) or "") or ""
  end })
  s:buttons({ { text = "Back to all aircraft", click = function() V.kind, V.slot = nil, nil end } })
  s:field({ label = "How many", help = "In total, those already there count", width = 90, placeholder = "0", follow = true, get = function()
    local w = V.want[V.kind]
    return w and (w.n == "rest" and "rest" or w.n) or ""
  end, set = function(t)
    local n = tonumber((t:gsub("%D", "")))
    setCount(n and math.min(math.floor(n), 999) or 0)
    local w = V.want[V.kind]
    return w and w.n or ""
  end })
  s:buttons({ { text = "One more", click = function()
    local w, k = V.want[V.kind], kind()
    setCount((w and tonumber(w.n) or k and k.same or 0) + 1)
  end }, { text = "Fill the rest", click = function() setCount("rest") end }, { text = "None", click = function() setCount(0) end } })
  local function take(g)   -- a ready-made set, or leave it alone
    return function()
      if S.busy then return end
      local w = want()
      if not w then return end
      w.gear, w.text = g.text and g.action == "Loadout" and "custom" or g.key, g.action == "Loadout" and g.text or nil
      changed()
    end
  end
  -- the aircraft from above, nose up: a numbered dot for every place, the same number left and right. Click one to choose its weapon
  local SHAPES = { A10 = { span = 0.86, chord = 40, tip = 26, sweep = 0 }, B52 = { span = 0.96, chord = 38, tip = 14, sweep = 62 }, F35B = { span = 0.74, chord = 74, tip = 18, sweep = 34 } }
  local JET = { span = 0.8, chord = 72, tip = 18, sweep = 40 }
  local STRIPS, strips, tail, dots, body, nose, note1 = 14, {}, {}, {}, nil, nil, nil
  p:custom({ when = function() return planned() and #S.slots > 0 end, height = function() return 208 end, build = function(root)
    for i = 1, STRIPS * 2 do strips[i] = UI.box(root, "raised") end
    for i = 1, 12 do tail[i] = UI.box(root, "raised") end
    body, nose = UI.box(root, "raised", 14), UI.box(root, "raised", 9)
    note1 = UI.label(root, 13, "soft", false, "Center")
  end, draw = function(root, w, h)
    local shape, mid = SHAPES[V.kind] or JET, math.floor(w / 2)
    local half, top, wing = math.floor(w * shape.span / 2), 6, 62   -- wing = where its front edge meets the body
    UI.place(nose, mid - 9, top, 18, 40)
    UI.place(body, mid - 21, top + 22, 42, 146)
    local step = (half - 18) / STRIPS
    local function edge(r) return wing + shape.sweep * r, shape.chord + (shape.tip - shape.chord) * r end   -- r: 0 at the body, 1 at the tip
    for i = 1, STRIPS do
      local y, c = edge((i - 0.5) / STRIPS)
      local x0, x1 = math.floor(18 + (i - 1) * step), math.floor(18 + i * step)
      UI.place(strips[i], mid + x0, math.floor(y), x1 - x0, math.floor(c))
      UI.place(strips[STRIPS + i], mid - x1, math.floor(y), x1 - x0, math.floor(c))
    end
    for i = 1, 6 do
      local y, c, x = 146 + i * 2, 26 - i * 2, 14 + i * 7
      UI.place(tail[i], mid + x, y, 7, c)
      UI.place(tail[6 + i], mid - x - 7, y, 7, c)
    end
    local wings, n = 0, 0
    for _, g in ipairs(S.slots) do if g.side == "wing" then wings += 1 end end
    local function dot(i, x, y)
      n += 1
      local d = dots[n]
      if not d then
        d = {}
        d.b = UI.press(root, "text", 10, function() if d.i and not S.busy then V.slot = d.i end end, conns)
        d.b.TextSize, d.b.ZIndex = 13, 3
        dots[n] = d
      end
      d.i = i
      local open, full = V.slot == i, S.slots[i].now ~= false
      local bright = open or V.slot == nil and full
      UI.put(d.b, "Visible", true)
      UI.put(d.b, "Text", tostring(i))
      UI.place(d.b, math.floor(x) - 10, math.floor(y) - 10, 20, 20)
      UI.paint(d.b, "BackgroundColor3", bright and "text" or "edge")
      UI.paint(d.b, "TextColor3", bright and "bg" or "text")
    end
    for i, g in ipairs(S.slots) do
      if g.side == "wing" then
        local r = wings == 1 and 0.5 or 0.94 - (g.rank - 1) * 0.84 / (wings - 1)
        local y, c = edge(r)
        local x = 22 + r * (half - 24)
        y += c / 2 + (wings > 4 and (g.rank % 2 == 0 and 11 or -11) or 0)   -- many places: in two rows so that they do not touch
        dot(i, mid + x, y)
        dot(i, mid - x, y)
      elseif g.side == "bay" then
        dot(i, mid + 11, 92 + g.rank * 24)
        dot(i, mid - 11, 92 + g.rank * 24)
      else dot(i, mid, 78) end
    end
    for i = n + 1, #dots do UI.put(dots[i].b, "Visible", false) end
    UI.place(note1, 0, h - 24, w, 18)
    UI.put(note1, "Text", V.slot and "White: the place you are choosing for" or "White: something hangs there.  Grey: empty")
  end })
  s = p:section("Its weapons", { find = "loadout peralatan senjata bom amraam jdam harm alcm custom", when = function() return planned() and #S.slots > 0 and slot() == nil end,
    help = "Click a dot or a line to choose what hangs there. Left and right always get the same." })
  s:list({ items = function()
    local rows, keep = {}, V.want[V.kind] and V.want[V.kind].gear == "keep"
    for i, g in ipairs(S.slots) do rows[i] = { title = i .. ".  " .. g.name, side = g.load, dim = keep, click = function() if not S.busy then V.slot = i end end } end
    return rows
  end })
  -- one place: everything that fits there
  s = p:section(function() local g = slot() local k = kind() return g and k and k.name .. ":  " .. V.slot .. ".  " .. g.name or "" end, { when = function() return planned() and slot() ~= nil end, help = "What should hang there?" })
  s:list({ items = function()
    local rows, g = {}, slot()
    if not g then return rows end
    local function choose(id) return function() if not S.busy and want() then V.pick, V.slot = { V.slot, id }, nil end end end
    for _, o in ipairs(g.options) do
      rows[#rows + 1] = { title = o.name, sub = o.detail, side = o.stock and o.stock .. " in stock" or "", check = g.now == o.id, click = choose(o.id) }
    end
    rows[#rows + 1] = { title = "Nothing", sub = "Leave this place empty", check = g.now == false, click = choose(false) }
    return rows
  end })
  s:buttons({ { text = "Back to all places", click = function() V.slot = nil end } })
  s = p:section(function() return #S.slots > 0 and "Fill quickly" or "Its equipment" end, { find = "bomber air to air glide cruise", when = function() return planned() and slot() == nil end,
    help = function() return #S.slots > 0 and "A ready-made set to start from. Change single places above." or "All of this kind get it at once, also those already there." end })
  s:list({ items = function()
    local rows, w = {}, V.want[V.kind]
    for _, g in ipairs(S.gear) do rows[#rows + 1] = { title = g.name, sub = g.sub, check = w == nil and g.key == "keep" or w ~= nil and (w.gear == g.key or w.gear == "custom" and w.text == g.text), click = take(g) } end
    return rows
  end })
  s = p:section(nil, { when = function() return listing() and next(V.want) ~= nil end })
  s:toggle({ label = "Replace aircraft outside the plan", help = "When no place is empty. They are scrapped for half their price", get = function() return V.replace end, click = function() if not S.busy then V.replace = not V.replace changed() end end })
  win.footer:note({ max = 70, text = function()
    if V.armed then return ("This scraps %d aircraft and cannot be undone. Click again to do it."):format(S.scrap or 0) end
    if not S.busy and (S.place or 0) == 0 and not geared() then   -- done: say how the loading goes
      for _, k in ipairs(S.kinds) do if k.load and k.load < 100 then return ("The bases are loading the weapons, %s %d%%. Changed places start empty, 3 seconds a round."):format(k.name, k.load) end end
    end
    return S.status ~= "" and S.status or "Choose where, then how many of each aircraft."
  end })
  win.footer:buttons({ { text = function()
    if S.busy then return V.stop and "Stopping..." or "Stop" end
    if next(V.want) == nil then return kind() and "Set how many first" or "Choose an aircraft first" end
    if V.armed then return ("Scrap %d and go on"):format(S.scrap or 0) end
    if (S.place or 0) > 0 then return ("Place %d aircraft"):format(S.place) .. (geared() and " and equip" or "") end
    if geared() then return ("Equip %d aircraft"):format(S.equip) end
    for _, k in ipairs(S.kinds) do if k.geared and k.geared > 0 then return "All of them have their weapons" end end
    return "Nothing to place"
  end, kind = function()
    if S.busy or V.armed then return "danger" end
    return next(V.want) ~= nil and ((S.place or 0) > 0 or geared()) and "primary" or "off"
  end, click = function()
    if S.busy then V.stop = true return end
    if next(V.want) == nil or (S.place or 0) == 0 and not geared() then return end
    if (S.scrap or 0) > 0 and not V.armed then V.armed = os.clock() return end
    V.armed, V.start = nil, true
  end } }, { big = true })
end
win.run()
G.BC_AIR = { stop = function()
  alive = false
  for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
end }

-- ===== worker: everything of the game happens in this thread =====
local Mine = (function()   -- your own buildings: one list for all BC windows (G.BC_MINE). The server has 30,000 buildings; reading them all
  -- again and again was the main reason for lag. Read once, then kept up to date by events; read again every 30 minutes.
  local env = (getgenv and getgenv()) or _G
  local R = env.BC_MINE
  if type(R) == "table" and R.v == 1 then return R end
  R = { v = 1, of = {}, by = {}, lists = {}, count = 0, ready = false }
  env.BC_MINE = R
  local me = game:GetService("Players").LocalPlayer.UserId
  local fresh = {}
  local function add(m)   -- false = the game has not told whose it is yet
    if R.of[m] then return true end
    local owner = m:GetAttribute("PlacementOwnerUserId")
    if owner ~= me then return owner ~= nil end
    local t = m:GetAttribute("RoadTemplateName") or ""
    R.by[t] = R.by[t] or {}
    R.by[t][m], R.of[m], R.count = true, t, R.count + 1
    R.lists[t], R.all = nil, nil
    return true
  end
  local function drop(m)
    local t = R.of[m]
    if not t then return end
    R.by[t][m], R.of[m], R.count = nil, nil, R.count - 1
    R.lists[t], R.all = nil, nil
  end
  function R.list(t)   -- your buildings of one template, or all of them
    local list = t and R.lists[t] or not t and R.all
    if list then return list end
    list = {}
    for m in pairs(t and (R.by[t] or {}) or R.of) do list[#list + 1] = m end
    if t then R.lists[t] = list else R.all = list end
    return list
  end
  task.spawn(function()
    local placed = workspace:WaitForChild("PlacedRoads", 60)
    if not placed then return end
    placed.ChildAdded:Connect(function(m) fresh[#fresh + 1] = { m, os.clock(), 0 } end)
    placed.ChildRemoved:Connect(drop)
    local fullAt = -math.huge
    while env.BC_MINE == R do
      if os.clock() - fullAt > 1800 then
        fullAt = os.clock()
        for i, m in ipairs(placed:GetChildren()) do
          add(m)
          if i % 1000 == 0 then task.wait() end   -- spread over many frames
        end
        for m in pairs(table.clone(R.of)) do if not m.Parent then drop(m) end end
        R.ready = true
      end
      local now, todo, keep = os.clock(), fresh, {}
      fresh = keep
      for _, e in ipairs(todo) do
        if now - e[2] < 1 then keep[#keep + 1] = e   -- attributes need a moment
        elseif e[1].Parent and not add(e[1]) and e[3] < 3 then keep[#keep + 1] = { e[1], now + 2, e[3] + 1 } end
      end
      task.wait(0.5)
    end
  end)
  return R
end)()
task.spawn(function()
  local HeliKinds, Jets, Orders, Pallets, Base
  local answer = { at = -1, ok = true, text = "" }
  local okLoad, err = pcall(function()
    HeliKinds, Jets = require(RS:WaitForChild("HeliKinds", 20)), require(RS:WaitForChild("JetWeapons", 20))
    Orders, Pallets = require(RS:WaitForChild("WeaponOrders", 20)), require(RS:WaitForChild("PalletStrike", 20))
    local remotes = RS:WaitForChild("HeliRemotes", 20)
    Base = remotes:WaitForChild("Base", 20)
    table.insert(conns, remotes:WaitForChild("Result", 20).OnClientEvent:Connect(function(ok, text) answer = { at = os.clock(), ok = ok ~= false, text = tostring(text or "") } end))
  end)
  if not okLoad then S.status = "Could not read the game's lists: " .. tostring(err) return end
  local function stock(id)
    local o = Orders.Get(id)
    return o and tonumber(lp:GetAttribute(o.totalAttribute or id .. "Total")) or 0
  end
  local function wing(base, spec)   -- place -> { kind, id }; kind = true: something is there that cannot be read
    local text, out = tostring(base:GetAttribute("AirWing") or ""), {}
    for i, r in pairs(HeliKinds.Decode(text, spec).spots) do out[i] = { kind = HeliKinds.Find(r.kind) or true, id = r.id } end
    for part in (text:match("^([^|]*)") or ""):gmatch("[^,]+") do
      local i = tonumber(part:match("^(%d+):"))
      if i and not out[i] then out[i] = { kind = true } end
    end
    return out
  end
  local function bases(where)
    local list = {}
    for _, g in ipairs(GROUPS) do
      if where == nil or where[g[1]] then
        for _, t in ipairs(g[3]) do
          for _, m in ipairs(Mine.list(t)) do
            local spec, name = HeliKinds.BaseSpec(m)
            if spec and m.Parent and m:GetAttribute("Destroyed") ~= true and m:GetAttribute("UnderConstruction") ~= true then
              list[#list + 1] = { m = m, spec = spec, name = name, group = g[1], wing = wing(m, spec) }
            end
          end
        end
      end
    end
    return list
  end
  -- shares the places out: who needs the most special place comes first (B-52: an apron of its own; C-130J, A400M: an end of the apron),
  -- then fixed numbers, "rest" takes turns. jobs = { base, spec, spot, kind, scrap = id or nil }
  local function assign(list)
    local jobs, by, taken = {}, {}, {}
    for _, k in ipairs(HeliKinds.List) do by[k.id] = { kind = k, same = {}, place = 0, scrap = 0, left = stock(k.id) } end
    for _, b in ipairs(list) do
      taken[b] = {}
      for i, w in pairs(b.wing) do
        taken[b][i] = w.kind
        if w.kind ~= true then table.insert(by[w.kind.id].same, { base = b.m, spec = b.spec, spot = i, id = w.id }) end
      end
    end
    local function free(k)
      for _, b in ipairs(list) do
        for i = 1, b.spec.spots do
          if taken[b][i] == nil and (b.spec.pivotSpots == nil or b.spec.pivotSpots[i]) and HeliKinds.FitsSpot(k, b.name, i)
            and HeliKinds.SpotClear(b.spec, i, k, function(n) return taken[b][n] end) then return b, i end
        end
      end
    end
    local function other(k)   -- a place of an aircraft that is not part of the plan
      if k.wide or k.huge then return end
      for _, b in ipairs(list) do
        for i, w in pairs(b.wing) do
          if taken[b][i] == w.kind and w.kind ~= true and V.want[w.kind.id] == nil and HeliKinds.FitsSpot(k, b.name, i) then return b, i, w.id end
        end
      end
    end
    local function put(k)
      local e = by[k.id]
      if e.left <= 0 then e.why = "not in stock" return false end
      local b, i, id = free(k)
      if not b and V.replace then b, i, id = other(k) end
      if not b then e.why = k.huge and "needs a jet apron without other aircraft" or k.wide and "needs the end of a jet apron" or "no empty place" return false end
      taken[b][i] = id and true or k
      if id then e.scrap += 1 end
      e.left, e.place = e.left - 1, e.place + 1
      jobs[#jobs + 1] = { base = b.m, spec = b.spec, spot = i, kind = k, scrap = id }
      return true
    end
    local fixed, rest = {}, {}
    for n, k in ipairs(HeliKinds.List) do
      local w = V.want[k.id]
      if w then table.insert(w.n == "rest" and rest or fixed, { k = k, n = n, first = k.huge and 1 or k.wide and 2 or k.long and 3 or 4 }) end
    end
    local function order(a, b) if a.first ~= b.first then return a.first < b.first end return a.n < b.n end
    table.sort(fixed, order)
    table.sort(rest, order)
    for _, f in ipairs(fixed) do
      local e = by[f.k.id]
      local need = math.max((tonumber(V.want[f.k.id].n) or 0) - #e.same, 0)
      while need > 0 and put(f.k) do need -= 1 end
      e.missing = need
    end
    local going = true
    while going do
      going = false
      for _, f in ipairs(rest) do if put(f.k) then going = true end end
    end
    return jobs, by
  end
  local function describe(gear)   -- "9 JDAM, 4 AMRAAM"
    local n, order = {}, {}
    for _, st in ipairs(Jets.StationList(gear)) do
      local name = Jets.Munitions[gear[st]].short
      if not n[name] then n[name] = 0 order[#order + 1] = name end
      n[name] += Jets.RoundsAt(gear[st], st)
    end
    for i, name in ipairs(order) do order[i] = name == Jets.Munitions.GunPod.short and "gun" or n[name] .. " " .. name end
    return table.concat(order, ", ")
  end
  local function gearOf(kind)   -- what can be chosen for this aircraft
    local out = { { key = "keep", name = "Leave it as it is", sub = "New ones get the game's standard equipment" } }
    local carrier = Pallets.Carrier(kind.id)
    if carrier then
      out[#out + 1] = { key = "pallet", name = "Full of ALCMs", sub = carrier.pallets * Pallets.PerPallet .. " ALCM", action = Pallets.BaseAction, text = string.rep("1", carrier.pallets) }
      out[#out + 1] = { key = "cargo", name = "No missiles", sub = "Free for troops and vehicles", action = Pallets.BaseAction, text = string.rep("0", carrier.pallets) }
    elseif HeliKinds.HasLoadout(kind) then
      local frame = Jets.Airframe(kind.id)
      local seen = {}
      local function add(key, name, text)
        local gear = Jets.Decode(text)
        if gear and Jets.FitsAirframe(gear, kind.id) and not seen[text] then
          seen[text] = true
          out[#out + 1] = { key = key, name = name, sub = describe(gear), action = "Loadout", text = text }
        end
      end
      add("standard", "Standard", Jets.Encode(Jets.Decode(frame.default)))
      for _, r in ipairs(ROLES) do
        local gear, main = {}, false
        for _, st in ipairs(frame.stations) do
          for _, w in ipairs(r[3]) do if Jets.Offers(w, st) then gear[st], main = w, main or w == r[3][1] break end end
        end
        if main then add(r[1], r[2], Jets.Encode(gear)) end
      end
      pcall(function()   -- saved in the game's own Loadout window
        local d = Http:JSONDecode(lp:GetAttribute("SavedLoadouts"))
        for i, l in ipairs(d[kind.id].l) do add("saved" .. i, "Saved: " .. tostring(l[1]), l[2]) end
      end)
    end
    return out
  end
  local function gearFor(kind, w)   -- what this kind gets: { action, text } or nil = leave it alone
    if w.gear == "custom" and w.text then return { action = "Loadout", text = w.text } end
    for _, g in ipairs(gearOf(kind)) do if g.key == w.gear and g.text then return g end end
  end
  -- the places under a jet, left and right together, from the wing tips inwards: { name, stations, now = munition / false, options,
  -- side = "wing" / "bay" / "body" and rank from the outside: where the panel draws its dots }
  local function slotsOf(kind, text)
    if Pallets.Carrier(kind.id) or not HeliKinds.HasLoadout(kind) then return {} end
    local frame, set, groups = Jets.Airframe(kind.id), Jets.Decode(text) or {}, {}
    local free = {}
    for _, st in ipairs(frame.stations) do if not Jets.BuiltIn[st] then free[#free + 1] = st end end   -- a built-in gun always stays
    if #Jets.RackOf(free[1]) > 1 then   -- B-52: whole racks
      local wings, bay = {}, {}
      for _, st in ipairs(free) do table.insert(Jets.Internal[st] and bay or wings, st) end
      groups = { { name = "Under the wings", side = "wing", rank = 1, stations = wings }, { name = "Bomb bay", side = "body", rank = 1, stations = bay } }
    else
      local lo, hi, wing, bay = free[1], free[#free], 0, 0
      for _, st in ipairs(free) do
        local other = lo + hi - st
        if st < other then
          local name
          if Jets.Internal[st] then bay += 1 name = bay == 1 and "Weapon bay, outside" or "Weapon bay, inside"
          else wing += 1 name = wing == 1 and "Wing, outermost" or "Wing, " .. wing .. (wing == 2 and "nd" or wing == 3 and "rd" or "th") .. " from outside" end
          groups[#groups + 1] = { name = name, side = Jets.Internal[st] and "bay" or "wing", rank = Jets.Internal[st] and bay or wing, stations = { st, other } }
        elseif st == other then groups[#groups + 1] = { name = "Under the body", side = "body", rank = 1, stations = { st } } end
      end
    end
    for _, g in ipairs(groups) do
      g.now, g.options = set[g.stations[1]] or false, {}
      for _, id in ipairs(Jets.All) do
        local fits, rounds = true, 0
        for _, st in ipairs(g.stations) do fits, rounds = fits and Jets.Offers(id, st), rounds + Jets.RoundsAt(id, st) end
        if fits then
          local m = Jets.Munitions[id]
          local have = m.stock and tonumber(lp:GetAttribute((m.stock:gsub("Stored$", "Total")))) or nil
          g.options[#g.options + 1] = { id = id, name = m.name, detail = ABOUT[id] or m.detail, load = id == "GunPod" and "gun" or rounds .. " " .. m.short, stock = have }
        end
      end
      g.load = "Empty"
      for _, o in ipairs(g.options) do if o.id == g.now then g.load = o.load end end
    end
    return groups
  end
  local function models()   -- id -> aircraft in the world
    local by, folder = {}, workspace:FindFirstChild(HeliKinds.FolderName)
    for _, h in ipairs(folder and folder:GetChildren() or {}) do
      if h:GetAttribute("OwnerUserId") == lp.UserId and h:GetAttribute("Destroyed") ~= true then by[h:GetAttribute("HeliId") or ""] = h end
    end
    return by
  end
  local function carried(kind)   -- what one of them has now, else the game's standard set
    for _, h in pairs(models()) do
      if h:GetAttribute("HeliKind") == kind.id and Jets.Decode(h:GetAttribute("JetLoadout")) then return h:GetAttribute("JetLoadout") end
    end
    return Jets.Airframe(kind.id).default
  end
  local function pick(slot, id)   -- the player chose a weapon (false = nothing) for one place
    local kind, w = HeliKinds.Find(V.kind), V.want[V.kind]
    if not kind or not w then return end
    local now = gearFor(kind, w)
    local set = Jets.Decode(now and now.text or carried(kind)) or {}
    local g = slotsOf(kind, Jets.Encode(set))[slot]
    local fits = id == false
    for _, o in ipairs(g and g.options or {}) do fits = fits or o.id == id end
    if not g or not fits then return end
    for _, st in ipairs(g.stations) do set[st] = id or nil end
    w.gear, w.text, V.dirty = "custom", Jets.Encode(set), true
  end
  local nextAt = 0
  local function send(...)
    if nextAt > os.clock() then task.wait(nextAt - os.clock()) end
    nextAt = os.clock() + K.GAP
    Base:FireServer(...)
  end
  local function waitFor(test)   -- true, or false and what the game said
    local t0 = os.clock()
    while current() and os.clock() - t0 < K.ANSWER do
      if test() then return true end
      if answer.at >= t0 and not answer.ok then return false, answer.text end
      task.wait(0.1)
    end
    return test(), "no answer from the game"
  end

  local function ask(request, test)   -- while the game saves the city it refuses everything for a moment: wait and ask again
    local ok, text
    for _ = 1, 20 do
      request()
      ok, text = waitFor(test)
      if ok or V.stop or not current() or not tostring(text):lower():find("busy saving", 1, true) then break end
      S.status = "The game is saving your city, going on in a moment"
      task.wait(3)
      if test() then return true end
    end
    return ok, text
  end

  local function look()   -- numbers for the panel
    local all = bases(nil)
    local groups, chosen = {}, {}
    for _, g in ipairs(GROUPS) do groups[g[1]] = { bases = 0, places = 0, used = 0 } end
    for _, b in ipairs(all) do
      local g = groups[b.group]
      g.bases += 1
      local huge = 0
      for _ in pairs(b.spec.hugeSpots or {}) do huge += 1 end
      g.places += b.spec.spots - huge
      for _ in pairs(b.wing) do g.used += 1 end
      if V.where[b.group] then chosen[#chosen + 1] = b end
    end
    local jobs, by = assign(chosen)
    local kinds, scrap, equipLeft, world = {}, 0, 0, models()
    for _, k in ipairs(HeliKinds.List) do
      local e, have, known = by[k.id], stock(k.id), lp:GetAttribute("Research_" .. k.id) == true
      scrap += e.scrap
      -- who carries the chosen weapons already, and how far the base has loaded them
      local w = V.want[k.id]
      local gear, right, wrong, loaded, room = w and gearFor(k, w), 0, 0, 0, 0
      if gear then
        local set = gear.action == "Loadout" and Jets.Decode(gear.text)
        for _, x in ipairs(e.same) do
          local h = world[x.id]
          if h and h:GetAttribute(set and "JetLoadout" or Pallets.WantSlotsAttribute) == gear.text then
            right += 1
            if set then
              for st, n in pairs(Jets.DecodeRounds(set, h:GetAttribute("JetRounds"))) do loaded, room = loaded + n, room + Jets.RoundsAt(set[st], st) end
            end
          elseif h and h:GetAttribute("HeliMode") == "Parked" then wrong += 1 end
        end
        equipLeft += wrong
      end
      if known or have > 0 or #e.same > 0 or V.want[k.id] then
        kinds[#kinds + 1] = { id = k.id, name = k.name, short = k.short, stock = have, known = known, same = #e.same, place = e.place, missing = e.missing or 0, why = e.why,
          geared = gear and right or nil, load = room > 0 and math.floor(loaded / room * 100) or nil }
      end
    end
    S.place, S.scrap, S.equip = #jobs, scrap, equipLeft
    local kind, w = V.kind and HeliKinds.Find(V.kind), V.want[V.kind]
    local now = kind and w and gearFor(kind, w)
    S.slots = kind and slotsOf(kind, now and now.text or carried(kind)) or {}
    S.groups, S.kinds, S.gear = groups, kinds, V.kind and HeliKinds.Find(V.kind) and gearOf(HeliKinds.Find(V.kind)) or {}
    S.ready = Mine.ready
  end

  local gearAt = -math.huge
  local function equip(kind, gear)   -- everything of this kind in the chosen places; returns done, flying, not yet
    local _, by = assign(bases(V.where))
    local list = by[kind.id].same
    local function count()
      local world, todo, set, flying = models(), {}, 0, 0
      for _, x in ipairs(list) do
        local h = world[x.id]
        if h and h:GetAttribute(gear.action == "Loadout" and "JetLoadout" or Pallets.WantSlotsAttribute) == gear.text then set += 1
        elseif h and h:GetAttribute("HeliMode") ~= "Parked" then flying += 1
        else todo[#todo + 1] = x end
      end
      return todo, set, flying
    end
    for _ = 1, 6 do   -- one request for all of them; again for those that were missed
      local todo = count()
      if #todo == 0 or V.stop or not current() then break end
      S.status = ("Equipping %d %s"):format(#todo, kind.name)
      if gearAt + 2 > os.clock() then task.wait(gearAt + 2 - os.clock()) end   -- the game wants a pause between loadout changes
      gearAt = os.clock()
      send(todo[1].base, gear.action .. "All", todo[1].spot, gear.text)
      waitFor(function() return #(count()) == 0 end)
      if #(count()) > 0 then task.wait(3) end
    end
    local todo, set, flying = count()
    return set, flying, #todo
  end
  local function apply()
    local jobs = assign(bases(V.where))
    local placed, scrapped, failed, row, why = 0, 0, 0, {}, nil
    local plan = {}
    for id, w in pairs(V.want) do plan[#plan + 1] = id .. "=" .. tostring(w.n) .. "/" .. w.gear end
    log(("MULAI %d pesawat, ganti %s, rencana %s"):format(#jobs, tostring(V.replace), table.concat(plan, " ")))
    for i, x in ipairs(jobs) do
      if V.stop or not current() then break end
      local id, ok, text = x.kind.id, true, nil
      if (row[id] or 0) < 3 then   -- three refusals in a row: no use in going on with this kind
        S.status = ("Placing %s, %d of %d"):format(x.kind.name, i, #jobs)
        local function there() return wing(x.base, x.spec)[x.spot] end
        if x.scrap then   -- only one that stands on its place; the game pays half its price
          local h, now = models()[x.scrap], there()
          if h and now and now.id == x.scrap and h:GetAttribute("HeliMode") == "Parked" and stock(id) > 0 then
            ok, text = ask(function() send(x.base, "Scrap", x.spot, nil) end, function() return there() == nil end)
            if ok then scrapped += 1 end
          else ok, text = false, "the old one is flying" end
        end
        if ok then ok, text = ask(function() send(x.base, "Buy", x.spot, id) end, function() local w = there() return w ~= nil and w.kind == x.kind end) end
        if ok then placed, row[id] = placed + 1, 0
        else
          failed, row[id], why = failed + 1, (row[id] or 0) + 1, text
          log(("GAGAL %s tempat %d: %s"):format(id, x.spot, tostring(text)))
        end
      end
    end
    local set, flying, missing, geared = 0, 0, 0, false
    if placed > 0 then task.wait(1) end
    for id, w in pairs(table.clone(V.want)) do
      local kind = HeliKinds.Find(id)
      local g = kind and gearFor(kind, w)
      if g and not V.stop and current() then
        local a, b, c = equip(kind, g)
        set, flying, missing, geared = set + a, flying + b, missing + c, true
        log(("PERALATAN %s %s: %d terpasang, %d terbang, %d belum"):format(id, g.text, a, b, c))
      end
    end
    local t = { V.stop and "Stopped." or "Done.", ("%d placed"):format(placed) .. (scrapped > 0 and (", %d scrapped"):format(scrapped) or "") .. "." }
    if geared then t[#t + 1] = ("%d equipped."):format(set) end
    if flying > 0 then t[#t + 1] = ("%d are flying, apply again when they are back."):format(flying) end
    if missing > 0 then t[#t + 1] = ("%d did not take the equipment yet."):format(missing) end
    if failed > 0 then t[#t + 1] = ("%d refused: %s"):format(failed, tostring(why)) end
    S.status = table.concat(t, " ")
    log(S.status)
  end

  local lookAt, seen = -math.huge, nil
  while current() do
    if V.start then
      V.start, V.stop, S.busy = false, false, true
      local ok, e = pcall(apply)
      if not ok then S.status = "Error: " .. tostring(e) log(S.status) end
      S.busy, lookAt = false, -math.huge
    end
    if V.pick then
      local p = V.pick
      V.pick = nil
      local ok, e = pcall(pick, p[1], p[2])
      if not ok then log("Error: " .. tostring(e)) end
      lookAt = -math.huge
    end
    if V.dirty then V.dirty = false pcall(function() writefile(K.FILE, Http:JSONEncode({ want = V.want, where = V.where })) end) end
    if V.shown and not S.busy and (os.clock() - lookAt > 3 or V.change ~= seen) then
      lookAt, seen = os.clock(), V.change
      local ok, e = pcall(look)
      if not ok then S.status = "Error: " .. tostring(e) end
    end
    task.wait(0.2)
  end
end)

end
G.BC_PRODUCTION = { show = function() group.visible = not group.visible end, shown = function() return group.visible end, stop = function()
  for _, k in ipairs({ "BC_ORDER", "BC_STOPORDER", "BC_AIR" }) do if G[k] then pcall(G[k].stop) G[k] = nil end end
  alive = false
  for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
  pcall(function() group.gui:Destroy() end)
end }
group.run()
