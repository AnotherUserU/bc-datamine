-- Build and Conquer: Trade. INTERNAL (Potassium). Built by tools/bc/ui/v3/apply.py from the single tools; edit those, not this file.
if game.GameId ~= 10757247806 and game.PlaceId ~= 128932993700586 then return end
local G = (getgenv and getgenv()) or _G
for _, k in ipairs({ "BC_TRADE", "BC_TRADE_PART" }) do
  if G[k] then pcall(G[k].stop) G[k] = nil end
end
local GUI_PARENT = (gethui and gethui()) or game:GetService("CoreGui")
for _, old in ipairs(GUI_PARENT:GetChildren()) do if old.Name == "BCTrade" then old:Destroy() end end
if not G.BC_WAR and G.BC_HUB then pcall(G.BC_HUB.stop) G.BC_HUB = nil end   -- the old Main Script would run everything twice
if G.BC_UTIL and (not G.BC_LEAVE or G.BC_LEAVE.v ~= 4) then pcall(G.BC_UTIL.stop) G.BC_UTIL = nil end   -- an older util.lua is running: load the new one
local alive, conns = true, {}
G.BC_RELOAD = G.BC_RELOAD or {}
G.BC_RELOAD["trade.lua"] = true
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
local group = UI.group({ name = "BCTrade", title = "Trade", order = 66, x = 0.56, y = 0.08, conns = conns, current = function() return alive end,
  keyFile = "bc_key_trade.txt", blocked = {}, resume = type(G.BC_RESUME) == "table" and G.BC_RESUME["trade.lua"] == true,
  sections = nil,
  index = { main = { { "Send all my ships to", "auto ship to kirim kapal pelabuhan player One click sets every trade agreement and keeps it that way, also after a rejoin. Players pay 30% more than the nations.", "ship", "Ship to" }, { "Your agreements", "", "ship", "Ship to" }, { "Buy at any price", "semua harga any price berapa pun On: lowest and highest price are ignored", "buy", "Buy cheap" }, { "Lowest price", "In percent. Cheaper listings are left alone", "buy", "Buy cheap" }, { "Limits", "", "buy", "Buy cheap" }, { "Spend at most", "", "buy", "Buy cheap" }, { "Bought goods are for your own buildings only, the game does not let you sell them again. You need a working port, and at most 5 deliveries run at once.", "", "buy", "Buy cheap" }, { "On the way", "", "buy", "Buy cheap" }, { "Limits", "", "sell", "Sell" }, { "Keep in stock", "Units of every chosen item that are never sold", "sell", "Sell" } } } })
function group.start.main()
local UI = { at = group.ui("main") }
-- Build and Conquer: TRADE. Ship to a player, buy cheap listings on the market, sell on the market. INTERNAL (Potassium).
-- Ship to (PartnerUi): Trade.Partners(slot) -> Trade.PartnerList { slot, chosen, list = { { u, n, c, ok, why, t } }, threats, yours, fee };
--   Trade.SetPartner(slot, userId), 0 = the computer nation. +30% pay, 20% fee for the harbour owner; enemies at war can sink the ships.
-- Market (MarketPage): Market.View("goods", good) -> State { kind = "goods", good, rows = { { id, q, p, e, own } } };
--   Market.View("orders") / every answer -> State { kind = "orders", ok, text, listings, purchases, port, left };
--   Market.Do("buy", id, price) / ("list", good, units, percent, price) / ("withdraw", id). Bought goods can never be sold again.
if game.GameId ~= 10757247806 and game.PlaceId ~= 128932993700586 then return end
local G = (getgenv and getgenv()) or _G
if G.BC_TRADE_PART then pcall(G.BC_TRADE_PART.stop) G.BC_TRADE_PART = nil end
local GUI_PARENT = (gethui and gethui()) or game:GetService("CoreGui")
local RUN_ID = ("%04x"):format(math.random(0, 0xffff))
G.BCTradePartRun = RUN_ID
if not game:IsLoaded() then game.Loaded:Wait() end
local RS, Http = game:GetService("ReplicatedStorage"), game:GetService("HttpService")
local lp = game:GetService("Players").LocalPlayer
local alive, conns = true, {}
local function current() return alive and G.BCTradePartRun == RUN_ID end

local K = {
  FILE = "bc_trade_choice.json", LOG = "bc_trade_log.txt",
  VIEW_GAP = 0.5,      -- the game allows 2 looks a second
  RETRY = 2,           -- s before a listing is tried again when the market was only busy
  ORDERS_EVERY = 10, STOCK_EVERY = 12, ANSWER = 40, BUY_ANSWER = 15,
  SELL_GAP = 2, SLOT_GAP = 1, SLOT_IDLE = 10,
}
-- choices (saved). ship: nil = leave it alone, 0 = computer nations, "near" = nearest player, number = that player
-- buy[good] = highest percent; low = lowest percent; any = every price is fine, both are ignored
local C = { ship = nil, shipName = "", buy = {}, sell = {}, any = false, low = 60, budget = 1000000, keep = 500, selling = false }
pcall(function()
  local d = Http:JSONDecode(readfile(K.FILE))
  if d.ship == "near" or type(d.ship) == "number" then C.ship, C.shipName = d.ship, tostring(d.shipName or "") end
  for _, k in ipairs({ "buy", "sell" }) do
    for id, p in pairs(type(d[k]) == "table" and d[k] or {}) do if tonumber(p) then C[k][id] = math.clamp(math.floor(p), 60, 150) end end
  end
  C.budget, C.keep = math.max(tonumber(d.budget) or C.budget, 0), math.max(tonumber(d.keep) or C.keep, 0)
  C.selling, C.any = d.selling == true, d.any == true
  C.low = math.clamp(math.floor(tonumber(d.low) or 60), 60, 150)
end)
-- S: written by the workers, read by the panel. V: written by clicks and the panel
local S = { goods = {}, players = nil, slots = {}, routes = 0, orders = nil, spent = 0, bought = 0, listed = 0, msg = "", shipMsg = "", threats = {} }
local V = { buying = false, tab = "ship", shown = true, dirty = false, withdraw = nil }
if C.selling and not (type(G.BC_RESUME) == "table" and G.BC_RESUME["trade.lua"]) then C.selling = false end   -- goes on by itself only after a rejoin
local function log(text)
  local line = os.date("%m-%d %H:%M:%S ") .. text .. "\n"
  if not pcall(appendfile, K.LOG, line) then pcall(writefile, K.LOG, line) end
end

local function commas(n)
  local s, k = ("%d"):format(math.floor((tonumber(n) or 0) + 0.5)), nil
  repeat s, k = s:gsub("^(-?%d+)(%d%d%d)", "%1,%2") until k == 0
  return s
end

local UI = UI.at
-- ===== panel =====
local win
do
  local function each(n) return n >= 100 and "$" .. commas(n) or ("$%.2f"):format(n) end
  local function number(t)   -- 250k, 1.5m, 1,000,000
    local n, unit = t:lower():gsub("[,%s%$]", ""):match("^(%d+%.?%d*)([km]?)$")
    return n and math.floor(tonumber(n) * (unit == "k" and 1e3 or unit == "m" and 1e6 or 1)) or nil
  end
  local function save() V.dirty = true end
  local function count(t) local n = 0 for _ in pairs(t) do n += 1 end return n end
  local function many(t) local n = count(t) return n == 1 and "1 item" or n .. " items" end
  win = UI.window({ name = "BCTrade", title = "Trade", order = 66, conns = conns, current = current, keyFile = "bc_key_trade.txt",
    tabs = { { "ship", "Ship to" }, { "buy", "Buy cheap" }, { "sell", "Sell" } },
    sub = function()
      local t = {}
      if C.ship ~= nil then t[#t + 1] = C.ship == "near" and "ships to the nearest player" or C.ship == 0 and "ships to the nations" or "ships to " .. C.shipName end
      if V.buying then t[#t + 1] = "buying" end
      if C.selling then t[#t + 1] = "selling" end
      local text = table.concat(t, ", ")
      return text ~= "" and text:sub(1, 1):upper() .. text:sub(2) or "Nothing is running"
    end,
    tick = function()
      V.tab, V.shown = win.tab, win.visible
      if V.dirty then
        V.dirty = false
        pcall(function() writefile(K.FILE, Http:JSONEncode(C)) end)
      end
    end })

  -- ship to
  local p = win.page("ship")
  local s = p:section("Send all my ships to", { find = "auto ship to kirim kapal pelabuhan player", help = "One click sets every trade agreement and keeps it that way, also after a rejoin. Players pay 30% more than the nations." })
  local function choose(id, name) return function() C.ship, C.shipName = id, name or "" save() end end
  s:list({ items = function()
    local rows = {
      { title = "Do not change anything", sub = "The agreements stay as you set them in the game", check = C.ship == nil, click = choose(nil) },
      { title = "The nearest player", sub = "Chosen by itself, shortest trip first", check = C.ship == "near", click = choose("near") },
      { title = "Computer nations", sub = "Normal pay, always safe", check = C.ship == 0, click = choose(0) },
    }
    local here = false
    for _, q in ipairs(S.players or {}) do
      local t = tonumber(q.t)
      here = here or q.u == C.ship
      rows[#rows + 1] = { title = tostring(q.n) .. (q.c and "  (" .. tostring(q.c) .. ")" or ""), dim = not q.ok, check = C.ship == q.u, click = choose(q.u, tostring(q.n)),
        sub = q.ok and ("Trip %s, %s a ship to you"):format(t and ("%d:%02d"):format(t // 60, t % 60) or "?", S.pay and "$" .. commas(S.pay) or "+30%") or tostring(q.why or "Takes no ships now") }
    end
    if type(C.ship) == "number" and C.ship ~= 0 and not here then
      rows[#rows + 1] = { title = C.shipName ~= "" and C.shipName or "Player " .. C.ship, sub = "Not on this server. Used again when they are here", dim = true, check = true, click = choose(nil) }
    end
    return rows
  end })
  s:note({ text = function() return S.shipMsg ~= "" and S.shipMsg or S.players == nil and "Looking for players..." or S.noPort and "You need a working port first" or "" end })
  s:note({ color = "bad", text = function() return #S.threats > 0 and C.ship ~= 0 and "You are at war with " .. table.concat(S.threats, ", ") .. ". They can sink ships you send to players, the cargo is lost." or "" end })
  s = p:section("Your agreements", { when = function() return S.routes > 0 end })
  s:list({ items = function()
    local rows = {}
    for i = 1, S.routes do
      local id = S.slots[i]
      rows[i] = { title = "Agreement " .. i, side = id == nil and "Checking" or id == 0 and "Computer nation" or S.names and S.names[id] or "Player" }
    end
    return rows
  end })

  -- one page for buying and one for selling: chosen items with their price on top, all other items below
  local function items(page, kind, words)
    local a = page:section(words.chosen, { when = function() return next(C[kind]) ~= nil end, help = words.help })
    if words.extra then words.extra(a) end
    a:list({ items = function()
      local rows = {}
      for _, g in ipairs(S.goods) do
        local at = C[kind][g.id]
        if at then
          local function step(d) return function() C[kind][g.id] = math.clamp(at + d, S.max.low, S.max.high) save() end end
          local free = kind == "buy" and C.any   -- any price: nothing to set
          rows[#rows + 1] = free and { title = g.name, check = true, click = function() C[kind][g.id] = nil save() end, sub = words.row(g), side = "Any price" }
            or { title = g.name, check = true, click = function() C[kind][g.id] = nil save() end, sub = words.row(g), side = (kind == "buy" and "max " or "") .. at .. "%",
            button = "+", buttonKind = at >= S.max.high and "off" or "plain", onButton = step(5), button2 = "-", button2Kind = at <= S.max.low and "off" or "plain", onButton2 = step(-5) }
        end
      end
      return rows
    end })
  end
  local function others(page, kind, words, start)
    local a = page:section(function() return next(C[kind]) and "Other items" or words.pick end, { find = words.find })
    a:list({ empty = "Loading the market...", items = function()
      local rows = {}
      local list = {}
      for i, g in ipairs(S.goods) do if not C[kind][g.id] then list[#list + 1] = { g = g, i = i, has = words.first(g) } end end
      table.sort(list, function(x, y) if x.has ~= y.has then return x.has end return x.i < y.i end)   -- what matters now comes first
      for _, e in ipairs(list) do
        local g = e.g
        do rows[#rows + 1] = { title = g.name, dim = not e.has, sub = words.row(g), side = each(g.unit) .. " a unit", check = false, click = function() C[kind][g.id] = start save() end } end
      end
      return rows
    end })
  end
  local function cheapest(g) return g.low and ("Cheapest now %d%%"):format(g.low) or g.seen and "Nobody sells it now" or "Looking..." end

  -- buy cheap
  p = win.page("buy")
  local BUY = { chosen = "What to buy", help = function() return C.any and "Every listing is bought, the cheapest first." or "100% is today's normal price. Sellers can ask 60% to 150%." end,
    extra = function(a)
      a:toggle({ label = "Buy at any price", find = "semua harga any price berapa pun", help = "On: lowest and highest price are ignored", get = function() return C.any end, click = function() C.any = not C.any save() end })
      a:field({ label = "Lowest price", help = "In percent. Cheaper listings are left alone", width = 70, when = function() return not C.any end, get = function() return C.low end, set = function(t)
        local n = tonumber((t:gsub("%%", "")))
        if n then C.low = math.clamp(math.floor(n), 60, 150) save() end
        return C.low
      end })
    end, pick = "Choose what to buy", find = "market snipe beli murah",
    row = cheapest, first = function(g) return g.low ~= nil end }
  items(p, "buy", BUY)
  s = p:section("Limits", { when = function() return next((C[win.tab] or {})) ~= nil end })
  s:field({ label = "Spend at most", help = function() return ("$%s spent, %d bought since loading"):format(commas(S.spent), S.bought) end, width = 130, get = function() return commas(C.budget) end, set = function(t)
    local n = number(t)
    if n then C.budget = n save() end
    return commas(C.budget)
  end })
  s:note({ text = "Bought goods are for your own buildings only, the game does not let you sell them again. You need a working port, and at most 5 deliveries run at once." })
  s = p:section("On the way", { when = function() return S.orders ~= nil and #S.orders.purchases > 0 end })
  local STATE = { saving = "Being settled", port = "Needs a working port", room = "Waiting for room", coming = "On its way", taking = "Being taken back", open = "For sale" }
  local function nameOf(id) for _, g in ipairs(S.goods) do if g.id == id then return g.name end end return tostring(id) end
  s:list({ items = function()
    local rows = {}
    for _, o in ipairs(S.orders and S.orders.purchases or {}) do rows[#rows + 1] = { title = ("%s %s"):format(commas(o.r or o.q), nameOf(o.g)), sub = STATE[o.st] or "", side = "$" .. commas(o.p) } end
    return rows
  end })

  others(p, "buy", BUY, 70)

  -- sell
  p = win.page("sell")
  local SELL = { chosen = "Sell at", help = "100% is today's normal price. You get the price minus 5%.", pick = "Choose what to sell", find = "market jual auto sell",
    row = function(g) return g.have and ("%s in stock%s"):format(commas(g.have), g.low and (", market %d%%"):format(g.low) or "") or "Counting..." end,
    first = function(g) return (g.have or 0) >= 1 end }
  items(p, "sell", SELL)
  s = p:section("Limits", { when = function() return next((C[win.tab] or {})) ~= nil end })
  s:field({ label = "Keep in stock", help = "Units of every chosen item that are never sold", width = 100, get = function() return commas(C.keep) end, set = function(t)
    local n = number(t)
    if n then C.keep = n save() end
    return commas(C.keep)
  end })
  s = p:section(function() return ("Your listings (%d of %d)"):format(S.orders and #S.orders.listings or 0, S.max and S.max.sells or 10) end, { when = function() return S.orders ~= nil and #S.orders.listings > 0 end })
  s:list({ items = function()
    local rows = {}
    for _, o in ipairs(S.orders and S.orders.listings or {}) do
      local can = o.st == "open" or o.st == "saving"
      rows[#rows + 1] = { title = ("%s %s"):format(commas(o.r or o.q), nameOf(o.g)), sub = STATE[o.st] or "For sale", side = "$" .. commas(o.p), button = can and "Cancel" or nil,
        onButton = function() V.withdraw = o.id end }
    end
    return rows
  end })

  others(p, "sell", SELL, 100)

  win.footer:note({ max = 50, when = function() return win.tab ~= "ship" end, text = function() return S.msg end })
  local function market() return win.tab ~= "ship" end
  win.footer:buttons({ { when = function() return win.tab == "buy" end, text = function() return V.buying and "Stop buying" or next(C.buy) and "Start buying " .. many(C.buy) or "Choose items first" end,
      kind = function() return V.buying and "danger" or next(C.buy) and "primary" or "off" end, click = function() if V.buying then V.buying = false elseif next(C.buy) then V.buying = true end end },
    { when = function() return win.tab == "sell" end, text = function() return C.selling and "Stop selling" or next(C.sell) and "Start selling " .. many(C.sell) or "Choose items first" end,
      kind = function() return C.selling and "danger" or next(C.sell) and "primary" or "off" end, click = function() if C.selling then C.selling = false save() elseif next(C.sell) then C.selling = true save() end end } }, { big = true, when = market })
end
win.run()
G.BC_TRADE_PART = { stop = function()
  alive = false
  for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
  pcall(function() win.gui:Destroy() end)
end }
-- ===== game side: never touches the panel =====
local function remote(folder, name)
  local f = RS:WaitForChild(folder, 30)
  return f and f:WaitForChild(name, 10)
end
local function listen(r, fn) table.insert(conns, r.OnClientEvent:Connect(function(d) if current() and type(d) == "table" then fn(d) end end)) end

-- ----- ship to -----
task.spawn(function()
  local Trade = require(RS:WaitForChild("TradeCatalog", 30))
  local ask, set, answer = remote("TradeRemotes", "Partners"), remote("TradeRemotes", "SetPartner"), remote("TradeRemotes", "PartnerList")
  if not (ask and set and answer) then S.shipMsg = "This server has no trade with players" return end
  local lists = {}
  listen(answer, function(d) if type(d.slot) == "number" then d.at = os.clock() lists[d.slot] = d end end)
  local function find(d, id) for _, p in ipairs(d.list or {}) do if p.u == id then return p end end end
  local function target(d)   -- where this agreement should go now, nil = leave it
    if C.ship == nil then return nil end
    if C.ship == 0 then return 0 end
    if C.ship == "near" then
      local now, best = find(d, d.chosen), nil
      if now and now.ok then return d.chosen end   -- already with a player who takes ships: do not jump around
      for _, p in ipairs(d.list or {}) do if p.ok and (not best or (p.t or 1e9) < (best.t or 1e9)) then best = p end end
      return best and best.u
    end
    local p = find(d, C.ship)
    return p and p.ok and C.ship or nil
  end
  while current() do
    local open = V.shown and V.tab == "ship"
    if workspace:GetAttribute(Trade.Partner.offAttribute) == true then S.shipMsg = "Trade with players is switched off on this server" task.wait(5)
    elseif open or C.ship ~= nil then
      local n = #Trade.DecodeState(lp:GetAttribute(Trade.StateAttribute)).routes
      S.routes = n
      local settled = true
      for slot = 1, n do
        if not current() then return end
        local at = os.clock()
        pcall(ask.FireServer, ask, slot)
        repeat task.wait(0.1) until not current() or (lists[slot] and lists[slot].at >= at) or os.clock() - at > 3
        local d = lists[slot]
        if d and d.at >= at then
          if slot == 1 then S.players, S.threats, S.noPort, S.pay, S.fee = d.list or {}, d.threats or {}, d.noPort == true, d.yours, d.fee end
          local want = target(d)
          if want and want ~= d.chosen then
            settled = false
            pcall(set.FireServer, set, slot, want)
            log(("ship to: agreement %d -> %s"):format(slot, tostring(want)))
            d.chosen = want
          end
          local p = find(d, d.chosen)
          S.slots[slot] = d.chosen == 0 and 0 or d.chosen
          if p then S.names = S.names or {} S.names[p.u] = tostring(p.n) end
        end
        task.wait(math.max(K.SLOT_GAP - (os.clock() - at), 0.1))
      end
      for i = n + 1, 8 do S.slots[i] = nil end
      local t0, was = os.clock(), C.ship
      while current() and os.clock() - t0 < ((settled and not open) and K.SLOT_IDLE or 2) and C.ship == was do task.wait(0.25) end
    else task.wait(0.5) end
  end
end)

-- ----- market -----
task.spawn(function()
  local M = require(RS:WaitForChild("MarketRules", 30))
  local view, act, state = remote("MarketRemotes", "View"), remote("MarketRemotes", "Do"), remote("MarketRemotes", "State")
  if not (view and act and state) then S.msg = "This server has no market" return end
  local inv = RS:WaitForChild("ResourceInventoryRemotes", 30):WaitForChild("GetInventory", 10)
  local firstSeen = {}   -- listing id -> when it was first seen here, to log how fast it was bought
  local byId, pending, skip, viewAt, ordersAt, stockAt, sellAt = {}, nil, {}, 0, -1e9, -1e9, 0
  local function today() return M.Day(workspace:GetServerTimeNow()) end
  for _, g in ipairs(M.Goods) do
    local row = { id = g.id, name = g.name, resource = g.resource, unit = M.UnitPrice(g, today()), good = g }
    byId[g.id] = row
    S.goods[#S.goods + 1] = row
  end
  S.max = { buys = M.MaxPurchases, sells = M.MaxListings, low = M.PriceLow, high = M.PriceHigh }
  -- the game takes 4 market orders at once, then 1 a second; more are dropped without an answer
  local tokens, tokenAt = 4, os.clock()
  local function send(...)
    tokens -= 1
    pcall(act.FireServer, act, ...)
  end
  local function maySend()
    tokens, tokenAt = math.min(tokens + (os.clock() - tokenAt) * 0.95, 4), os.clock()
    return tokens >= 1
  end
  local function percentOf(g, r) return math.floor(r.p / r.q / g.unit * 100 + 0.5) end
  local function open(kind) return S.orders and S.orders[kind] or {} end
  local function tryBuy(g)   -- called the moment the listings arrive: the cheapest one at or under the limit
    local limit = V.buying and C.buy[g.id]
    if not limit or pending or not g.rows or not S.orders or not maySend() or #open("purchases") >= M.MaxPurchases then return end
    local best, bestAt
    for _, r in ipairs(g.rows) do
      local at = percentOf(g, r)
      if not r.own and (skip[r.id] or 0) <= os.clock() and (C.any or at <= limit and at >= C.low) and r.p <= C.budget - S.spent and r.e > workspace:GetServerTimeNow() + M.LastCall
        and (not best or at < bestAt or at == bestAt and r.q > best.q) then best, bestAt = r, at end
    end
    if not best then return end
    pending = { kind = "buy", id = best.id, price = best.p, at = os.clock(), seen = firstSeen[best.id], text = ("%s %s for $%s (%d%%)"):format(commas(best.q), g.name, commas(best.p), bestAt) }
    S.msg = "Buying " .. pending.text
    send("buy", best.id, best.p)
  end
  listen(state, function(d)
    if d.kind == "goods" and byId[d.good] then
      local g, now, low = byId[d.good], workspace:GetServerTimeNow(), nil
      g.unit = M.UnitPrice(g.good, today())
      g.rows, g.seen, g.at = type(d.rows) == "table" and d.rows or {}, true, os.clock()
      for _, r in ipairs(g.rows) do
        firstSeen[r.id] = firstSeen[r.id] or os.clock()
        if not r.own and r.e > now + M.LastCall then local at = percentOf(g, r) low = math.min(low or at, at) end
      end
      g.low = low
      tryBuy(g)
    elseif d.kind == "orders" and type(d.listings) == "table" and type(d.purchases) == "table" then
      S.orders = d
      if d.ok ~= nil and pending then
        local p = pending
        pending, stockAt = nil, -1e9
        if d.ok then
          if p.kind == "buy" then S.spent, S.bought = S.spent + p.price, S.bought + 1 elseif p.kind == "list" then S.listed += 1 end
          if p.kind == "buy" then log(("speed: asked %.2f s after it showed up, answer after %.2f s"):format(p.at - (p.seen or p.at), os.clock() - p.at)) end
          S.msg = (p.kind == "buy" and "Bought " or p.kind == "list" and "Listed " or "Taken back: ") .. p.text
        else
          local why = tostring(d.text):lower()   -- "busy", "saving": the listing is still there, try it again soon
          local soon = why:find("busy", 1, true) or why:find("saving", 1, true) or why:find("again", 1, true) or why:find("moment", 1, true)
          skip[p.id] = soon and os.clock() + K.RETRY or math.huge
          S.msg = tostring(d.text or "The market refused") .. ": " .. p.text
          if p.kind == "list" then sellAt = os.clock() + 20 end
        end
        log(S.msg)
        if p.kind == "buy" then   -- the next one at once, from the listings already here
          for _, g in ipairs(S.goods) do
            if g.rows then
              for i = #g.rows, 1, -1 do if d.ok and g.rows[i].id == p.id then table.remove(g.rows, i) end end
              tryBuy(g)
            end
          end
        end
      end
    end
  end)
  local function trySell()
    if not S.orders or #open("listings") >= M.MaxListings then return end
    local count = {}
    for _, o in ipairs(open("listings")) do count[o.g] = (count[o.g] or 0) + 1 end
    for _, g in ipairs(S.goods) do
      local percent = C.sell[g.id]
      if percent and g.have then
        local left = type(S.orders.left) == "table" and tonumber(S.orders.left[g.id]) or math.huge
        local lot = M.MaxLot(g.good, today())
        local units = math.min(math.floor(g.have) - C.keep, left, lot)
        if units >= 1 and (units == lot or not count[g.id]) then   -- one open listing may be small, more only when the lot is full
          local price = M.Price(g.good, units, percent, today())
          if price then
            pending = { kind = "list", id = "list" .. g.id, at = os.clock(), text = ("%s %s at %d%% for $%s"):format(commas(units), g.name, percent, commas(price)) }
            g.have -= units
            S.msg = "Listing " .. pending.text
            send("list", g.id, units, percent, price)
            return
          end
        end
      end
    end
  end
  local turn = 0
  while current() do
    local now = os.clock()
    local open_ = V.shown and V.tab ~= "ship"
    if pending and now - pending.at > (pending.kind == "buy" and K.BUY_ANSWER or K.ANSWER) then
      skip[pending.id] = math.huge
      S.msg = "No answer from the market: " .. pending.text
      pending = nil
    end
    if V.buying or C.selling or open_ then
      if now - ordersAt > (V.buying and S.orders and K.ORDERS_EVERY * 3 or K.ORDERS_EVERY) then ordersAt = now pcall(view.FireServer, view, "orders", nil)
      elseif now - viewAt >= K.VIEW_GAP then   -- while buying only the chosen goods are looked at, so each comes round faster
        local list = {}
        for _, g in ipairs(S.goods) do if not V.buying or C.buy[g.id] then list[#list + 1] = g end end
        if #list > 0 then
          viewAt, turn = now, turn % #list + 1
          pcall(view.FireServer, view, "goods", list[turn].id)
        end
      end
      if now - stockAt > K.STOCK_EVERY and (C.selling or V.tab == "sell") then
        stockAt = now
        task.spawn(function()
          local ok, t = pcall(inv.InvokeServer, inv)
          if ok and type(t) == "table" then for _, g in ipairs(S.goods) do g.have = tonumber(t[g.resource .. "ForSale"]) or 0 end end
        end)
      end
      if V.buying and not pending then for _, g in ipairs(S.goods) do if g.rows and now - (g.at or 0) < 3 then tryBuy(g) end end end
      if V.withdraw and not pending and maySend() then
        local id = V.withdraw
        V.withdraw = nil
        pending = { kind = "withdraw", id = id, at = now, text = "listing" }
        send("withdraw", id)
      elseif C.selling and not pending and maySend() and now - sellAt > K.SELL_GAP then sellAt = now trySell() end
      if V.buying and S.spent >= C.budget then V.buying, S.msg = false, "The budget is spent, buying stopped" end
    end
    task.wait(V.buying and 0.03 or 0.1)
  end
end)

end
G.BC_TRADE = { show = function() group.visible = not group.visible end, shown = function() return group.visible end, stop = function()
  for _, k in ipairs({ "BC_TRADE_PART" }) do if G[k] then pcall(G[k].stop) G[k] = nil end end
  alive = false
  for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
  pcall(function() group.gui:Destroy() end)
end }
group.run()
