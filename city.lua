-- Build and Conquer: City. INTERNAL (Potassium). Built by tools/bc/ui/v3/apply.py from the single tools; edit those, not this file.
if game.GameId ~= 10757247806 and game.PlaceId ~= 128932993700586 then return end
local G = (getgenv and getgenv()) or _G
for _, k in ipairs({ "BC_CITY", "BC_RENCANA", "BC_BPBUILD" }) do
  if G[k] then pcall(G[k].stop) G[k] = nil end
end
local GUI_PARENT = (gethui and gethui()) or game:GetService("CoreGui")
for _, old in ipairs(GUI_PARENT:GetChildren()) do if old.Name == "BCCity" then old:Destroy() end end
if not G.BC_WAR and G.BC_HUB then pcall(G.BC_HUB.stop) G.BC_HUB = nil end   -- the old Main Script would run everything twice
if G.BC_UTIL and (not G.BC_LEAVE or G.BC_LEAVE.v ~= 4) then pcall(G.BC_UTIL.stop) G.BC_UTIL = nil end   -- an older util.lua is running: load the new one
local alive, conns = true, {}
G.BC_RELOAD = G.BC_RELOAD or {}
G.BC_RELOAD["city.lua"] = true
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
local group = UI.group({ name = "BCCity", title = "City", order = 58, x = 0.02, y = 0.08, conns = conns, current = function() return alive end,
  keyFile = "bc_key_city.txt", blocked = {}, resume = type(G.BC_RESUME) == "table" and G.BC_RESUME["city.lua"] == true,
  sections = { { "plan", "City plan" }, { "blueprint", "Blueprint" } },
  index = { plan = { { "Stage", "Build them in this order. Finished parts are skipped.", "build", "Build" }, { "Preview", "", "build", "Build" }, { "Show in the world", "", "build", "Build" }, { "Hide", "", "build", "Build" }, { "Show every tree", "Off shows only some trees, which is lighter", "build", "Build" }, { "Move my old buildings first", "Saves money: old ones move to their new spot, the rest is bought", "build", "Build" }, { "When something did not get built", "", "fix", "Fix" }, { "Mark what is missing", "Red boxes with names on every empty spot of this stage", "fix", "Fix" }, { "Skip the missing ones", "For spots that can never be built. They are not tried again", "fix", "Fix" }, { "Start this stage over", "The next build tries every spot again", "fix", "Fix" }, { "Make room", "The first click only counts. Click again within 20 seconds to do it. It cannot be undone.", "clean", "Clean up" }, { "Old roads in the way", "Only roads that block the chosen stage", "clean", "Clean up" }, { "Old buildings", "Keeps industry, mines, power and military", "clean", "Clean up" }, { "Old solar panels", "Only those outside the plan", "clean", "Clean up" }, { "All trees", "Stage 4 plants them again", "clean", "Clean up" }, { "Everything outside the plan", "Also military and ports", "clean", "Clean up" }, { "Keep instead", "", "clean", "Clean up" }, { "Park old industry", "Moves old industry and mines to a free spot for now. Click twice", "clean", "Clean up" }, { "City", "", "tools", "Tools" }, { "Upgrade police and fire", "All stations to the highest level. Upkeep goes up. Click twice", "tools", "Tools" }, { "Coordinates", "", "tools", "Tools" }, { "Copy spots I click", "Click the ground. Spots are saved in bc_rencana_titik.txt", "tools", "Tools" }, { "Activity", "", "tools", "Tools" }, { "Build all", "", "tools", "Tools" }, { "Stop", "", "tools", "Tools" } }, blueprint = { { "Progress", "", "main", "" }, { "Position on your land", "", "main", "" }, { "Show preview", "", "main", "" }, { "Rotation", "", "main", "" }, { "Find the sea", "Turns the city so the harbour side meets the water", "main", "" }, { "Mirror", "Swaps left and right", "main", "" }, { "Turn buildings around", "Use this when buildings face away from the sea", "main", "" }, { "While it builds", "", "main", "" }, { "Light mode", "Stops drawing the 3D world so the PC stays cool. Building goes on", "main", "" }, { "Activity", "", "main", "" } } } })
function group.start.plan()
local UI = { at = group.ui("plan") }
-- Build and Conquer: RENCANA (panel). Lihat dan pasang rencana bangunan per tahap dari file di workspace executor.
-- File: getgenv().BCPlanFile (default "bc_rencana_penuh.json", kalau tidak ada "bc_rencana.json").
-- Format: { stages = { {name, cost, count, groups = {...}} atau {files = {...}, file_counts = {...}} }, <group> = {entri},
--           roads_new = { {from = {u,v}, to = {u,v}, stage} } }; entri = {t, u, v, r, w, d}, u = x + 1024, v = z + 1024.
-- Tombol: pilih tahap (atau SEMUA), LIHAT = preview kotak + garis jalan putih (jalan Avenue, dipasang otomatis),
--   PASANG = pasang tahap terpilih lewat remote game PlaceBatch (memakai uang), STOP = berhenti sesudah paket ini.
--   PASANG melanjutkan dari posisi terakhir (bc_rencana_progress.json); ULANG = tahap itu mulai dari awal lagi.
--   POHON 100% = preview menggambar semua pohon (berat). Jawaban server: bc_rencana_log.txt.
--   BANGUNAN LAMA: bangunanmu yang jenisnya sama dipindah ke titik rencana (remote Move game: RelocateBuilding)
--   sebelum membeli baru; yang sudah tepat di titiknya dilewati.
--   HAPUS JALAN LAMA: cari jalanmu yang menghalangi titik tahap terpilih (cek game RoadNetwork.BoxHitsRoad),
--   tampilkan jumlahnya; tekan sekali lagi dalam 20 detik untuk menghapus (remote hapus game DeleteRoad).
--   PASANG memasang dulu jalan Avenue tahap itu (RoadRemotes.Place, sama seperti tool jalan game), lalu bangunan.
--   HAPUS BANGUNAN LAMA: hapus bangunanmu kecuali industri, tambang, listrik dan militer (hitung dulu, lalu konfirmasi).
--   PARKIR: industri/tambang lama yang belum di titik rencana dipindah dulu ke titik parkir (rencana.parking).
--   PASANG mengulang tahap (maks 3 putaran) selama masih ada yang berhasil, untuk antrean pindah.
if game.GameId ~= 10757247806 and game.PlaceId ~= 128932993700586 then return end
local G = (getgenv and getgenv()) or _G
if G.BC_RENCANA then pcall(G.BC_RENCANA.stop) G.BC_RENCANA = nil end
local GUI_PARENT = (gethui and gethui()) or game:GetService("CoreGui")
local RUN_ID = ("%04x"):format(math.random(0, 0xffff))
G.BCRencanaRun = RUN_ID
for _, old in ipairs(GUI_PARENT:GetChildren()) do if old.Name == "BCRencana" then old:Destroy() end end
if not game:IsLoaded() then game.Loaded:Wait() end

local Http = game:GetService("HttpService")
local K = {
  LOG_FILE = "bc_rencana_log.txt",
  PROGRESS_FILE = "bc_rencana_progress.json",
  FOLDER = "BCRencanaMarks",
  BATCH = 64,             -- entri per PlaceBatch, sama seperti game
  REPLY_WAIT = 20,        -- detik menunggu jawaban server per paket
  RETRIES = 8,            -- "placing too fast": coba lagi, sama seperti game
  TREE_SAMPLE = 25000,    -- preview semua tahap: pohon maksimal (tersebar rata) kalau POHON 100% mati
  STAGE_FULL = 60000,     -- preview satu tahap: pohon maksimal kalau POHON 100% mati
  NEAR = tonumber(G.BCPlanNear) or 60, -- preview: pohon dalam jarak ini dari karaktermu selalu digambar
  GROUND_RAY = 300,
  MOVE_WAIT = 2.0,        -- detik menunggu bangunan pindah sesudah RelocateBuilding
  NO_MOVE = { SolarPanel = true, WindTurbine = true }, -- murah & tanpa jalan: selalu pasang baru, jangan di-Move
  MOVE_GAP = 0.3,         -- jeda awal antar Move; naik sendiri kalau server menolak karena terlalu cepat
  MOVE_GAP_MAX = 1.5,
  MOVE_BURST = 8,         -- Move dikirim berkelompok sampai segini, lalu ditunggu bersamaan
  PASSES = 3,             -- PASANG mengulang tahap selama masih ada kemajuan (maks putaran)
  DELETE_GAP = 0.05,      -- detik jeda awal antar hapus (dinamis)
  DELETE_BURST = 8,       -- hapus sekaligus di awal, naik sampai DELETE_BURST_MAX kalau server lancar
  DELETE_BURST_MAX = 40,
  DELETE_WAIT = 3,        -- detik menunggu satu kelompok hilang
  ROAD_GAP = 0.4,         -- detik jeda antar potongan jalan (tool jalan game: SEND_GAP 0.2)
  ROAD_WAIT = 12,         -- detik menunggu jawaban server per potongan jalan
  KEEP_CATEGORIES = { Industrial = true, Resources = true, Military = true }, -- HAPUS BANGUNAN LAMA tidak menyentuh ini
  CONFIRM_SECONDS = 20,   -- HAPUS JALAN: tekan lagi dalam waktu ini untuk benar-benar menghapus
}
local function pickFile()
  if type(G.BCPlanFile) == "string" and G.BCPlanFile ~= "" then return G.BCPlanFile end
  local ok, has = pcall(isfile, "bc_rencana_penuh.json")
  return (ok and has) and "bc_rencana_penuh.json" or "bc_rencana.json"
end
K.PLAN_FILE = pickFile()

local alive = true
local conns = {}
local st = { status = "Loading...", sel = 1, cmd = nil, busy = false, treeAll = G.BCPlanTreeAll == true, log = {},
  reuse = G.BCPlanReuse ~= false }
local function current() return alive and G.BCRencanaRun == RUN_ID end
local function flog(msg) pcall(appendfile, K.LOG_FILE, os.date("%Y-%m-%d %H:%M:%S ") .. msg .. "\n") end
local function note(msg)
  table.insert(st.log, 1, os.date("%H:%M:%S ") .. msg)
  while #st.log > 6 do table.remove(st.log) end
  flog(msg)
end

-- ===== rencana (dibaca sebelum panel, tanpa modul game) =====
local okPlan, plan = pcall(function() return Http:JSONDecode(readfile(K.PLAN_FILE)) end)
if not okPlan or type(plan) ~= "table" then plan = nil end
local stages = {}
if plan and type(plan.stages) == "table" then
  stages = plan.stages
elseif plan then -- rencana lama tanpa daftar tahap: satu tahap berisi semua grup
  local groups = {}
  for k, v in pairs(plan) do if type(v) == "table" and v[1] and v[1].t then groups[#groups + 1] = k end end
  stages = { { name = "semua isi " .. K.PLAN_FILE, groups = groups } }
end

local function loadProgress()
  local ok, data = pcall(function() return Http:JSONDecode(readfile(K.PROGRESS_FILE)) end)
  return (ok and type(data) == "table") and data or {}
end
local progress = loadProgress()
local function doneOf(i)
  local p = progress[K.PLAN_FILE]
  return p and tonumber(p[tostring(i)]) or 0
end
local function setDone(i, n)
  progress[K.PLAN_FILE] = progress[K.PLAN_FILE] or {}
  progress[K.PLAN_FILE][tostring(i)] = n
  pcall(writefile, K.PROGRESS_FILE, Http:JSONEncode(progress))
end
local function countOf(s)
  if s.count then return tonumber(s.count) or 0 end
  local n = 0
  for _, g in ipairs(s.groups or {}) do n += #(plan[g] or {}) end
  return n
end

local UI = UI.at
-- ===== panel (made before any game module is required) =====
local win
win = UI.window({ name = "BCRencana", title = "City Plan", order = 58, x = 0.03, y = 0.08, w = 460, h = 660, conns = conns, current = current, keyFile = "bc_key_rencana.txt",
  tabs = { { "build", "Build" }, { "fix", "Fix" }, { "clean", "Clean up" }, { "tools", "Tools" } },
  sub = function() return st.busy and "Working..." or stages[st.sel] and "Chosen: " .. tostring(stages[st.sel].name) or "All stages" end,
  tick = function()   -- name tags over the red boxes: queued by the worker (it may not make GUI), made here
    local q = st.labelQueue
    if q and #q > 0 then
      for _ = 1, math.min(#q, 150) do
        local item = table.remove(q)
        if item.part.Parent then
          local bb = Instance.new("BillboardGui")
          bb.Size, bb.StudsOffset, bb.AlwaysOnTop, bb.MaxDistance = UDim2.fromOffset(190, 36), Vector3.new(0, 6, 0), true, 400
          local t = Instance.new("TextLabel")
          t.Size, t.BackgroundTransparency, t.BackgroundColor3 = UDim2.fromScale(1, 1), 0.25, Color3.new(0, 0, 0)
          t.TextColor3, t.Font, t.TextScaled, t.TextWrapped = Color3.fromRGB(255, 110, 110), Enum.Font.GothamBold, true, true
          t.Text = item.text
          t.Parent = bb
          bb.Parent = item.part
        end
      end
    end
  end })
do
  local function cmd(name) return function() if current() then st.cmd = name end end end
  local idle = function(kind) return function() return st.busy and "off" or kind end end
  local p = win.page("build")
  local s = p:section("Stage", { help = "Build them in this order. Finished parts are skipped." })
  s:list({ empty = "The plan file was not found", items = function()
    local rows = {}
    for i, t in ipairs(stages) do
      local total, done = countOf(t), doneOf(i)
      rows[#rows + 1] = { title = i .. ". " .. tostring(t.name), sub = ("%d buildings, %s roads, $%s"):format(total, tostring(t.roads or "?"), tostring(t.cost or "?")),
        side = done >= total and total > 0 and "Sent" or done > 0 and ("%d%%"):format(done / total * 100) or "", check = st.sel == i, click = function() if not st.busy then st.sel = i end end }
    end
    if #stages > 1 then rows[#rows + 1] = { title = "All stages", sub = "Preview only", check = st.sel == 0, click = function() if not st.busy then st.sel = 0 end end } end
    return rows
  end })
  s = p:section("Preview")
  s:buttons({ { text = "Show in the world", kind = idle("plain"), click = cmd("lihat") }, { text = "Hide", click = cmd("sembunyi") } })
  s:toggle({ label = "Show every tree", help = "Off shows only some trees, which is lighter", get = function() return st.treeAll end, click = function() st.treeAll = not st.treeAll end })
  s:toggle({ label = "Move my old buildings first", help = "Saves money: old ones move to their new spot, the rest is bought", get = function() return st.reuse end, click = function() if not st.busy then st.reuse = not st.reuse end end })

  p = win.page("fix")
  s = p:section("When something did not get built")
  s:action({ label = "Mark what is missing", help = "Red boxes with names on every empty spot of this stage", text = "Mark", kind = idle("plain"), click = cmd("gagal") })
  s:action({ label = "Skip the missing ones", help = "For spots that can never be built. They are not tried again", text = "Skip", kind = idle("plain"), click = cmd("abaikan") })
  s:action({ label = "Start this stage over", help = "The next build tries every spot again", text = "Reset", kind = idle("plain"), click = cmd("ulang") })

  p = win.page("clean")
  s = p:section("Make room", { help = "The first click only counts. Click again within 20 seconds to do it. It cannot be undone." })
  s:action({ label = "Old roads in the way", help = "Only roads that block the chosen stage", text = "Remove", kind = idle("danger"), click = cmd("hapusjalan") })
  s:action({ label = "Old buildings", help = "Keeps industry, mines, power and military", text = "Remove", kind = idle("danger"), click = cmd("hapusbangunan") })
  s:action({ label = "Old solar panels", help = "Only those outside the plan", text = "Remove", kind = idle("danger"), click = cmd("hapussolar") })
  s:action({ label = "All trees", help = "Stage 4 plants them again", text = "Remove", kind = idle("danger"), click = cmd("hapuspohon") })
  s:action({ label = "Everything outside the plan", help = "Also military and ports", text = "Remove", kind = idle("danger"), click = cmd("bersihkan") })
  s = p:section("Keep instead")
  s:action({ label = "Park old industry", help = "Moves old industry and mines to a free spot for now. Click twice", text = "Park", kind = idle("plain"), click = cmd("parkir") })

  p = win.page("tools")
  s = p:section("City")
  s:action({ label = "Upgrade police and fire", help = "All stations to the highest level. Upkeep goes up. Click twice", text = "Upgrade", kind = idle("plain"), click = cmd("upgrade") })
  s = p:section("Coordinates")
  s:toggle({ label = "Copy spots I click", help = "Click the ground. Spots are saved in bc_rencana_titik.txt", get = function() return st.picking end, click = function() st.picking = not st.picking st.pickDirty = true end })
  s = p:section("Activity", { when = function() return #st.log > 0 end })
  s:note({ code = true, max = 300, text = function() return table.concat(st.log, "\n") end })

  win.footer:note({ max = 90, text = function() return st.status end })
  win.footer:buttons({
    { text = function() return st.sel == 0 and "Choose one stage" or "Build this stage" end, when = function() return not st.busy end, kind = function() return st.sel == 0 and "off" or "primary" end, click = cmd("pasang") },
    { text = "Build all", when = function() return not st.busy end, click = cmd("pasangsemua") },
    { text = "Stop", when = function() return st.busy == true end, kind = "danger", click = cmd("stop") } }, { big = true })
end
-- copying spots: the click thread only stores the mouse spot; the main loop raycasts, writes and copies
table.insert(conns, game:GetService("UserInputService").InputBegan:Connect(function(input, processed)
  if current() and st.picking and not processed and input.UserInputType == Enum.UserInputType.MouseButton1 then
    st.pickAt = Vector2.new(input.Position.X, input.Position.Y)
  end
end))
local gui = win.gui
win.run()

local function stopAll()
  alive = false
  for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
  pcall(function() gui:Destroy() end)
end
G.BC_RENCANA = { stop = stopAll, show = function() win.visible = not win.visible end, shown = function() return win.visible end }
-- ===== pekerja: semua modul game dan pekerjaan di sini (tombol hanya menyetel st.cmd) =====
local lp = game:GetService("Players").LocalPlayer
-- city status into the log every 60 s: what the game's Happiness / Services windows show
local function cityStat(name)
  local ls = lp:FindFirstChild("leaderstats")
  local v = ls and ls:FindFirstChild(name)
  return v and v.Value
end
local function unsupported() return math.max(math.floor(tonumber(lp:GetAttribute("UnsupportedCitizens")) or 0), 0) end
task.spawn(function()
  while current() do
    pcall(function()
      flog(("STATUS KOTA: happiness %s%%, penduduk %s, warga tanpa layanan %d, kapasitas layanan %s, baja %s"):format(
        tostring(cityStat("Happiness")), tostring(cityStat("Population")), unsupported(),
        tostring(lp:GetAttribute("CitizenSupportCapacity")), tostring(lp:GetAttribute("SteelAvailable"))))
    end)
    task.wait(60)
  end
end)

local PlotUtil, BuildCatalog, PlaceBatch, RoadPlaced, Relocate, DeleteRoad, RoadNetwork, RoadPlace, plot
local roadReply = {}
local reply = {}
local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude

local function groundAt(pos)
  local exclude = { workspace:FindFirstChild("PlacedRoads") }
  if lp.Character then exclude[#exclude + 1] = lp.Character end
  local marks = workspace:FindFirstChild(K.FOLDER)
  if marks then exclude[#exclude + 1] = marks end
  rayParams.FilterDescendantsInstances = exclude
  local hit = workspace:Raycast(pos + Vector3.new(0, K.GROUND_RAY / 2, 0), Vector3.new(0, -K.GROUND_RAY, 0), rayParams)
  return hit and hit.Position.Y or (plot.Position.Y + plot.Size.Y / 2)
end
local function toWorld(u, v)
  local p = plot.CFrame:PointToWorldSpace(Vector3.new(u - plot.Size.X / 2, 0, v - plot.Size.Z / 2))
  return Vector3.new(p.X, groundAt(p), p.Z)
end

-- entries of stage i, from `start` (1-based), calling fn(entry, index); files are read one at a time
local function eachEntry(i, start, fn)
  local s = stages[i]
  local n = 0
  if s.files then
    for f, name in ipairs(s.files) do
      local size = s.file_counts and tonumber(s.file_counts[f]) or nil
      if size and n + size < start then
        n += size
      else
        local ok, rows = pcall(function() return Http:JSONDecode(readfile(name)) end)
        if not ok or type(rows) ~= "table" then error("tidak bisa membaca " .. tostring(name) .. ": " .. tostring(rows)) end
        for _, e in ipairs(rows) do
          n += 1
          if n >= start and fn(e, n) == false then return false end
        end
        task.wait()
      end
    end
  else
    for _, g in ipairs(s.groups or {}) do
      for _, e in ipairs(plan[g] or {}) do
        n += 1
        if n >= start and fn(e, n) == false then return false end
      end
    end
  end
  return true
end

local STAGE_COLOURS = { Color3.fromRGB(255, 80, 80), Color3.fromRGB(255, 170, 40), Color3.fromRGB(90, 230, 120),
  Color3.fromRGB(70, 150, 255), Color3.fromRGB(200, 120, 255), Color3.fromRGB(200, 200, 200) }

local function clearMarks()
  st.labelQueue = {}
  local old = workspace:FindFirstChild(K.FOLDER)
  if old then old:Destroy() end
end

local function preview()
  clearMarks()
  local folder = Instance.new("Folder")
  folder.Name = K.FOLDER
  local list = {}
  for i = 1, #stages do if st.sel == 0 or st.sel == i then list[#list + 1] = i end end
  -- trees are sampled unless POHON 100%; trees near you are always drawn
  local trees = 0
  for _, i in ipairs(list) do
    if stages[i].files then trees += countOf(stages[i]) end
  end
  local limit = st.sel == 0 and K.TREE_SAMPLE or K.STAGE_FULL
  local stride = (st.treeAll or trees <= limit) and 1 or math.ceil(trees / limit)
  local nu, nv
  local root = lp.Character and lp.Character:FindFirstChild("HumanoidRootPart")
  if root then
    local p = plot.CFrame:PointToObjectSpace(root.Position)
    nu, nv = p.X + plot.Size.X / 2, p.Z + plot.Size.Z / 2
  end
  local drawn, seenTrees = 0, 0
  for _, i in ipairs(list) do
    local colour = STAGE_COLOURS[(i - 1) % #STAGE_COLOURS + 1]
    st.status = ("Drawing stage %d..."):format(i)
    eachEntry(i, 1, function(e)
      if not current() then return false end
      local isTree = e.t == "Cypress Tree"
      if isTree then
        seenTrees += 1
        local near = nu and math.abs(e.u - nu) <= K.NEAR and math.abs(e.v - nv) <= K.NEAR
        if not near and (seenTrees - 1) % stride ~= 0 then return end
      end
      local item = BuildCatalog.GetItemByTemplateName(e.t)
      local part = Instance.new("Part")
      part.Anchored, part.CanCollide, part.CanQuery, part.CanTouch = true, false, false, false
      part.Material, part.Transparency = Enum.Material.Neon, 0.35
      part.Color = isTree and Color3.fromRGB(90, 230, 120) or colour
      part.Size = isTree and Vector3.new(0.9, 4, 0.9) or Vector3.new(e.w or 3, 3, e.d or 5)
      part.CFrame = CFrame.new(toWorld(e.u, e.v) + Vector3.new(0, part.Size.Y / 2, 0)) * CFrame.Angles(0, math.rad(e.r or 0), 0)
      local category = item and item.category
      local big = category == "Industrial" or category == "Resources"
        or (category == "Services" and item.subcategory ~= "Water" and e.t ~= "SolarPanel" and e.t ~= "WindTurbine")
      if not isTree and big then -- hundreds of water towers / apartments: no label, keeps the preview light
        local bb = Instance.new("BillboardGui")
        bb.Size, bb.StudsOffset, bb.AlwaysOnTop, bb.MaxDistance = UDim2.fromOffset(120, 20), Vector3.new(0, 4, 0), true, 250
        local t = Instance.new("TextLabel")
        t.Size, t.BackgroundTransparency, t.BackgroundColor3 = UDim2.fromScale(1, 1), 0.3, Color3.new(0, 0, 0)
        t.TextColor3, t.Font, t.TextScaled = part.Color, Enum.Font.GothamBold, true
        t.Text = item and item.displayName or e.t
        t.Parent = bb
        bb.Parent = part
      end
      part.Parent = folder
      drawn += 1
      if drawn % 2000 == 0 then task.wait() end
    end)
  end
  local roads = 0
  for _, r in ipairs(plan.roads_new or {}) do
    if st.sel == 0 or r.stage == nil or r.stage == st.sel then
      local a, b = toWorld(r.from[1], r.from[2]), toWorld(r.to[1], r.to[2])
      local length = (b - a).Magnitude
      if length > 0.1 then
        local line = Instance.new("Part")
        line.Anchored, line.CanCollide, line.CanQuery, line.CanTouch = true, false, false, false
        line.Material, line.Color, line.Transparency = Enum.Material.Neon, Color3.new(1, 1, 1), 0.2
        line.Size = Vector3.new(4, 0.4, length) -- jalan 4 stud
        line.CFrame = CFrame.lookAt((a + b) / 2 + Vector3.new(0, 0.5, 0), b + Vector3.new(0, 0.5, 0))
        line.Parent = folder
        roads += 1
      end
    end
  end
  folder.Parent = workspace
  st.status = ("Preview of %s: %d boxes%s, %d roads (white lines, built automatically).")
    :format(st.sel == 0 and "semua tahap" or ("tahap " .. st.sel), drawn,
      stride > 1 and (" (pohon 1 dari %d, penuh dalam %d stud dari kamu)"):format(stride, K.NEAR) or "", roads)
  note(st.status)
end

local sendBatchRaw
local function sendBatch(batch, serial, depth)
  depth = depth or 0
  local ok, reason, n = sendBatchRaw(batch, serial)
  if n < #batch then
    for _, it in ipairs(batch) do it.why = (reason ~= "" and reason) or "ditolak tanpa alasan" end
  end
  if n == 0 and #batch > 1 and depth < 7 and reason ~= "server tidak menjawab" and not tostring(reason):find("occupied") then
    -- the server refused the whole batch for one bad spot: try each half on its own
    local half = math.floor(#batch / 2)
    local a, b = {}, {}
    for k, it in ipairs(batch) do if k <= half then a[#a + 1] = it else b[#b + 1] = it end end
    local _, ra, na = sendBatch(a, serial * 2, depth + 1)
    local _, rb, nb = sendBatch(b, serial * 2 + 1, depth + 1)
    return na + nb > 0, (na + nb < #batch) and (rb ~= "" and rb or ra) or "", na + nb
  end
  return ok, reason, n
end
function sendBatchRaw(batch, serial)
  for attempt = 1, K.RETRIES do
    local id = ("bc_rencana:%s:%s:%d:%d"):format(RUN_ID, tostring(serial), attempt, math.random(0, 1e6))
    PlaceBatch:FireServer(batch, id)
    local deadline = os.clock() + K.REPLY_WAIT
    while not reply[id] and os.clock() < deadline do task.wait(0.05) end
    local r = reply[id]
    reply[id] = nil
    if not r then return false, "server tidak menjawab", 0 end
    if r.reason == "Placing too fast, wait a moment" or r.reason == "Still placing the last batch" then
      task.wait(1 + attempt)
    else
      local n = r.ok == false and 0 or math.clamp(tonumber(r.count) or #batch, 0, #batch)
      return r.ok ~= false, tostring(r.reason or ""), n
    end
  end
  return false, "masih terlalu cepat sesudah coba ulang", 0
end

-- ===== bangunan lama: dipindah (fitur Move game) sebelum membeli baru =====
local BLOCKED_MOVE = { Barracks = true, MilitaryCarStorage = true } -- game: "This building can't be moved"
local function plotUV(pos)
  local p = plot.CFrame:PointToObjectSpace(pos)
  return p.X + plot.Size.X / 2, p.Z + plot.Size.Z / 2
end
local function modelUV(m)
  local pos = m:GetPivot().Position
  local gx, gz = m:GetAttribute("RoadGridX"), m:GetAttribute("RoadGridZ")
  if typeof(gx) == "number" and typeof(gz) == "number" then pos = Vector3.new(gx, pos.Y, gz) end
  return plotUV(pos)
end
-- spots whose building was placed a little to the side (GESER) count as done: "t:u2:v2" (half-stud keys)
K.NUDGE_FILE = "bc_rencana_geser.json"
local failWhy = {}   -- spot key -> last refusal reason the server gave for the batch that held it
local nudged = {}
pcall(function()
  local d = Http:JSONDecode(readfile(K.NUDGE_FILE))
  if type(d) == "table" then nudged = d end
end)
-- spots the user marked as impossible (ABAIKAN), and spots refused for a placement limit: never sent or marked again
K.IGNORE_FILE = "bc_rencana_abaikan.json"
local ignored = {}
pcall(function()
  local d = Http:JSONDecode(readfile(K.IGNORE_FILE))
  if type(d) == "table" then ignored = d end
end)
local function saveIgnored() pcall(writefile, K.IGNORE_FILE, Http:JSONEncode(ignored)) end
local function spotKey(e) return ("%s:%d:%d"):format(e.t, math.floor(e.u * 2 + 0.5), math.floor(e.v * 2 + 0.5)) end

-- stands(e): a building of yours of the same template stands on that plan spot (within ~0.75 stud)
local function standingCheck()
  local standing = {}
  local folder = workspace:FindFirstChild("PlacedRoads")
  for _, m in ipairs(folder and folder:GetChildren() or {}) do
    local t = m:GetAttribute("RoadTemplateName")
    if t and m:GetAttribute("PlacementOwnerUserId") == lp.UserId and m:GetAttribute("RoadSegment") == nil then
      local u, v = modelUV(m)
      standing[("%s:%d:%d"):format(t, math.floor(u * 2 + 0.5), math.floor(v * 2 + 0.5))] = true -- half-stud grid
    end
  end
  return function(e)
    local key = spotKey(e)
    if nudged[key] or ignored[key] then return true end
    local u, v = math.floor(e.u * 2 + 0.5), math.floor(e.v * 2 + 0.5) -- trees are 0.96 apart
    for du = -1, 1 do
      for dv = -1, 1 do
        if standing[("%s:%d:%d"):format(e.t, u + du, v + dv)] then return true end
      end
    end
    return false
  end
end

local function movable(m)
  local t = m:GetAttribute("RoadTemplateName")
  if not t or BLOCKED_MOVE[t] or m:GetAttribute("PlacementOwnerUserId") ~= lp.UserId then return nil end
  if m:GetAttribute("UnderConstruction") == true or m:GetAttribute("Destroyed") == true or m:GetAttribute("UnderRepair") == true
    or m:GetAttribute("OnFire") == true or m:GetAttribute("CrimeIncident") ~= nil then return nil end
  if K.NO_MOVE[t] then return nil end
  local item = BuildCatalog.GetItemByTemplateName(t)
  return item and item.kind == "Building" and t or nil
end
-- spare[t] = your movable buildings of template t; entries whose building already stands there are marked done
local function collectSpare(i, start)
  local spare, count = {}, 0
  -- a building that already stands on a spot of ANY stage (or beside a spot it was GESER-ed to) is part of the
  -- city: never take it away to fill another stage
  local onPlan, nearNudged = {}, {}
  for k, s2 in ipairs(stages) do
    if k ~= i and not s2.files then
      eachEntry(k, 1, function(e)
        local hu, hv = math.floor(e.u * 2 + 0.5), math.floor(e.v * 2 + 0.5)
        for du = -1, 1 do
          for dv = -1, 1 do onPlan[("%s:%d:%d"):format(e.t, hu + du, hv + dv)] = true end
        end
        if nudged[spotKey(e)] then
          nearNudged[e.t] = nearNudged[e.t] or {}
          table.insert(nearNudged[e.t], { e.u, e.v })
        end
      end)
    end
  end
  local function taken(t, u, v)
    if onPlan[("%s:%d:%d"):format(t, math.floor(u * 2 + 0.5), math.floor(v * 2 + 0.5))] then return true end
    for _, q in ipairs(nearNudged[t] or {}) do
      if math.abs(q[1] - u) <= 5 and math.abs(q[2] - v) <= 5 then return true end
    end
    return false
  end
  local folder = workspace:FindFirstChild("PlacedRoads")
  for _, m in ipairs(folder and folder:GetChildren() or {}) do
    local t = movable(m)
    if t and taken(t, modelUV(m)) then t = nil end
    if t then
      local u, v = modelUV(m)
      spare[t] = spare[t] or {}
      table.insert(spare[t], { m = m, u = u, v = v, fails = 0 })
      count += 1
    end
  end
  local already = {}
  if stages[i].files then return spare, already, count end -- tree files: decorations can't be moved
  eachEntry(i, start, function(e, n)
    local list = spare[e.t]
    if not list then return end
    for k, rec in ipairs(list) do
      if math.abs(rec.u - e.u) <= 0.6 and math.abs(rec.v - e.v) <= 0.6 then
        table.remove(list, k)
        already[n] = true
        return
      end
    end
  end)
  return spare, already, count
end
-- the server may rebuild the model at the new spot (the old instance disappears): look for one of yours there
local function standsAt(t, u, v)
  local folder = workspace:FindFirstChild("PlacedRoads")
  for _, m in ipairs(folder and folder:GetChildren() or {}) do
    if m:GetAttribute("RoadTemplateName") == t and m:GetAttribute("PlacementOwnerUserId") == lp.UserId then
      local mu, mv = modelUV(m)
      if math.abs(mu - u) <= 0.6 and math.abs(mv - v) <= 0.6 then return true end
    end
  end
  return false
end
local lastMove = -math.huge
local moveGap = K.MOVE_GAP
local function moveOnce(rec, e)
  -- the server refuses a move that comes too soon after the last one ("Too fast"): keep a gap
  local wait = moveGap - (os.clock() - lastMove)
  if wait > 0 then task.wait(wait) end
  lastMove = os.clock()
  Relocate:FireServer(rec.m, toWorld(e.u, e.v), e.r or 0)
  local t0 = os.clock()
  while os.clock() - t0 < K.MOVE_WAIT do
    task.wait(0.15)
    if rec.m.Parent then
      local u, v = modelUV(rec.m)
      if math.abs(u - e.u) <= 0.6 and math.abs(v - e.v) <= 0.6 then return true end
    elseif standsAt(e.t, e.u, e.v) then
      return true
    end
  end
  return not rec.m.Parent and standsAt(e.t, e.u, e.v)
end
local function moveTo(rec, e)
  if moveOnce(rec, e) then
    moveGap = math.max(K.MOVE_GAP, moveGap * 0.9) -- going well: creep back to the short gap
    return true
  end
  if not rec.m.Parent then return false, "bangunan hilang, tidak ada di tujuan" end
  -- maybe "That move came too soon": one more try after a pause; if that works, keep a longer gap
  task.wait(1.2)
  if moveOnce(rec, e) then
    moveGap = math.min(K.MOVE_GAP_MAX, moveGap * 1.5 + 0.2)
    flog(("Move terlalu cepat, jeda sekarang %.1f dtk"):format(moveGap))
    return true
  end
  return false, rec.m.Parent and "tidak pindah (tempat terhalang jalan/bangunan, di air, atau ditolak)" or "bangunan hilang, tidak ada di tujuan"
end

-- ===== jalan lama yang menghalangi (game: "A road is in the way" = RoadNetwork.BoxHitsRoad) =====
local pendingDelete = nil -- { stage, roads, at }
local function roadSamples(m)
  local encoded = m:GetAttribute("RoadSegment")
  if type(encoded) ~= "string" then return nil end
  local seg, a, b = RoadNetwork.DecodeSegment(RoadNetwork.FromBase64(encoded))
  if type(seg) ~= "table" then return nil end
  local net = RoadNetwork.New()
  if not RoadNetwork.Insert(net, seg, { a, b }) then return nil end
  return net, seg.id, RoadNetwork.Samples(net, seg.id)
end
local function blockingRoads(i)
  local roads = {}
  local folder = workspace:FindFirstChild("PlacedRoads")
  for _, m in ipairs(folder and folder:GetChildren() or {}) do
    if m:GetAttribute("PlacementOwnerUserId") == lp.UserId and type(m:GetAttribute("RoadSegment")) == "string" then
      local ok, net, _, smp = pcall(roadSamples, m)
      if ok and net and smp and smp.N > 0 then
        local x0, x1, z0, z1 = math.huge, -math.huge, math.huge, -math.huge
        for k = 1, smp.N do
          x0, x1 = math.min(x0, smp.x[k]), math.max(x1, smp.x[k])
          z0, z1 = math.min(z0, smp.z[k]), math.max(z1, smp.z[k])
        end
        roads[#roads + 1] = { m = m, net = net, x0 = x0 - 12, x1 = x1 + 12, z0 = z0 - 12, z1 = z1 + 12 }
      end
    end
  end
  local hit, checked = {}, 0
  eachEntry(i, 1, function(e)
    if e.t == "Cypress Tree" then return end -- decorations are not blocked by roads
    local w, d = e.w or 1, e.d or 1
    if (e.r or 0) % 180 == 90 then w, d = d, w end
    local cx, cz = e.u - plot.Size.X / 2, e.v - plot.Size.Z / 2 -- road-network space = plot-local x, z
    for _, r in ipairs(roads) do
      if not hit[r] and cx >= r.x0 and cx <= r.x1 and cz >= r.z0 and cz <= r.z1 then
        local ok, blocks = pcall(RoadNetwork.BoxHitsRoad, r.net, cx, cz, w, d, 0)
        if ok and blocks then hit[r] = true end
      end
    end
    checked += 1
    if checked % 500 == 0 then task.wait() end
  end)
  local list = {}
  for r in pairs(hit) do list[#list + 1] = r.m end
  return list, #roads
end
-- delete in bursts: fire a group, wait for all of them together, then grow the group while the server keeps up
-- and shrink it (with a longer gap) when deletes stop landing. Anything left is tried once more at the end.
local function deleteRoads(list, what)
  what = what or "jalan lama"
  local burst, gap = K.DELETE_BURST, K.DELETE_GAP
  local gone, todo = 0, {}
  for _, m in ipairs(list) do todo[#todo + 1] = m end
  for round = 1, 2 do
    local retry, n = {}, 0
    while n < #todo do
      if not current() or st.cmd == "stop" or st.cmd == "tutup" then break end
      local group = {}
      while #group < burst and n < #todo do
        n += 1
        local m = todo[n]
        if m.Parent then
          pcall(DeleteRoad.FireServer, DeleteRoad, m)
          group[#group + 1] = m
          if gap > 0 then task.wait(gap) end
        end
      end
      local t0 = os.clock()
      local function pending()
        for _, m in ipairs(group) do if m.Parent then return true end end
        return false
      end
      while pending() and os.clock() - t0 < K.DELETE_WAIT do task.wait(0.1) end
      local miss = 0
      for _, m in ipairs(group) do
        if m.Parent then miss += 1 retry[#retry + 1] = m else gone += 1 end
      end
      if #group > 0 and miss == 0 then
        burst, gap = math.min(K.DELETE_BURST_MAX, burst + 4), math.max(0, gap * 0.7)
      elseif miss * 2 >= #group then
        burst, gap = math.max(2, math.floor(burst / 2)), math.min(0.5, gap * 1.5 + 0.05)
      end
      st.status = ("Removing %s: %d/%d, gone %d (%d at a time, every %.2f s)"):format(what, n, #todo, gone, burst, gap)
    end
    todo = retry
    if #todo == 0 or not current() or st.cmd == "stop" or st.cmd == "tutup" then break end
    task.wait(1)
  end
  if st.cmd == "stop" then st.cmd = nil end
  local left = 0
  for _, m in ipairs(todo) do if m.Parent then left += 1 end end
  return gone, left
end
local function roadsCommand(i)
  if pendingDelete and pendingDelete.stage == i and os.clock() - pendingDelete.at <= K.CONFIRM_SECONDS then
    local list = pendingDelete.roads
    pendingDelete = nil
    note(("HAPUS JALAN tahap %d: %d jalan lama"):format(i, #list))
    local gone, left = deleteRoads(list)
    st.status = ("Old roads removed: %d%s. Stage %d is ready to build."):format(gone,
      left > 0 and (", %d left (try again)"):format(left) or "", i)
    note(st.status)
    return
  end
  st.status = ("Looking for old roads in the way of stage %d..."):format(i)
  local list, total = blockingRoads(i)
  if #list == 0 then
    pendingDelete = nil
    st.status = ("No old road is in the way of stage %d (you have %d roads)."):format(i, total)
  else
    pendingDelete = { stage = i, roads = list, at = os.clock() }
    st.status = ("%d of your %d roads are in the way of stage %d. Click again within %d seconds to do it (cannot be undone)."):format(
      #list, total, i, K.CONFIRM_SECONDS)
  end
  note(st.status)
end

-- ===== jalan rencana: dipasang otomatis sebelum bangunan (progres terpisah: "<tahap>j") =====
local function roadsOf(i)
  local list = {}
  for _, r in ipairs(plan.roads_new or {}) do if r.stage == i then list[#list + 1] = r end end
  return list
end
-- one click -> plan u,v + world x,z + nearest plan spot of the selected stage (and whether it stands)
K.PICK_FILE = "bc_rencana_titik.txt"
local pickCount = 0
local function pickPoint(screen)
  local cam = workspace.CurrentCamera
  local ray = cam:ViewportPointToRay(screen.X, screen.Y)
  local params = RaycastParams.new()
  local skip = { workspace:FindFirstChild(K.FOLDER) }
  if lp.Character then skip[#skip + 1] = lp.Character end
  params.FilterDescendantsInstances = skip
  params.FilterType = Enum.RaycastFilterType.Exclude
  local hit = workspace:Raycast(ray.Origin, ray.Direction * 5000, params)
  if not hit then st.status = "That click missed the ground." return end
  local u, v = plotUV(hit.Position)
  local near, nearD, nearN = nil, math.huge, 0
  local stage = st.sel ~= 0 and stages[st.sel]
  if stage and not stage.files then
    eachEntry(st.sel, 1, function(e, n)
      local d = math.max(math.abs(e.u - u), math.abs(e.v - v))
      if d < nearD then near, nearD, nearN = e, d, n end
    end)
  end
  pickCount += 1
  local line = ("#%d plan u=%.1f v=%.1f | dunia x=%.1f z=%.1f tinggi %.1f | kena %s"):format(pickCount, u, v,
    hit.Position.X, hit.Position.Z, hit.Position.Y, hit.Instance and hit.Instance.Name or "?")
  if near and nearD <= 30 then
    local stands = standingCheck()
    line ..= (" | rencana terdekat tahap %d #%d %s (%.1f stud) %s"):format(st.sel, nearN, near.t, nearD,
      stands(near) and "SUDAH BERDIRI" or "BELUM/GAGAL")
  end
  pcall(appendfile, K.PICK_FILE, os.date("%H:%M:%S ") .. line .. "\n")
  if not pcall(readfile, K.PICK_FILE) then pcall(writefile, K.PICK_FILE, os.date("%H:%M:%S ") .. line .. "\n") end
  pcall(function() setclipboard(line) end)
  st.status = "Spot " .. line .. "\nCopied. Click the next one."
  flog("titik " .. line)
end

-- TANDAI GAGAL: every plan spot of the stage with nothing of yours standing on it = red box (+ name), and the
-- road pieces that failed = red lines. List written to bc_rencana_gagal.txt (template, u, v).
K.FAIL_FILE = "bc_rencana_gagal.txt"
K.FAIL_DRAW_MAX = 4000
K.FAIL_LOG_MAX = 400       -- failed spots written one by one into the log
local function markFailed(i)
  clearMarks()
  local stands = standingCheck()
  -- services stage: spots left over once nobody is unserved are simply not needed, not failures
  if tostring(stages[i].name or ""):find("Layanan", 1, true) and unsupported() <= 0 then
    local base = stands
    stands = function() return true end
  end
  local folder = Instance.new("Folder")
  folder.Name = K.FOLDER
  local missing, kinds, lines, drawn = 0, {}, {}, 0
  eachEntry(i, 1, function(e)
    if stands(e) then return end
    missing += 1
    kinds[e.t] = (kinds[e.t] or 0) + 1
    local w = toWorld(e.u, e.v)
    local why = failWhy[spotKey(e)] or "belum pernah dikirim / tidak ada alasan"
    local itemN = BuildCatalog.GetItemByTemplateName(e.t)
    local shown = itemN and itemN.displayName or e.t
    lines[#lines + 1] = ("%s\t%.1f\t%.1f\tdunia %.1f,%.1f\t%s\t%s"):format(e.t, e.u, e.v, w.X, w.Z, why, shown)
    if missing <= K.FAIL_LOG_MAX then
      flog(("gagal tahap %d: %s di rencana (%.1f, %.1f) dunia (%.1f, %.1f): %s"):format(i, shown, e.u, e.v, w.X, w.Z, why))
    end
    if drawn >= K.FAIL_DRAW_MAX then return end
    local isTree = e.t == "Cypress Tree"
    local part = Instance.new("Part")
    part.Anchored, part.CanCollide, part.CanQuery, part.CanTouch = true, false, false, false
    part.Material, part.Transparency, part.Color = Enum.Material.Neon, 0.25, Color3.fromRGB(255, 30, 30)
    part.Size = isTree and Vector3.new(0.9, 4, 0.9) or Vector3.new(e.w or 3, 6, e.d or 5)
    part.CFrame = CFrame.new(toWorld(e.u, e.v) + Vector3.new(0, part.Size.Y / 2, 0)) * CFrame.Angles(0, math.rad(e.r or 0), 0)
    if not isTree then   -- the panel thread puts the name on it (this thread may not make GUI)
      local item = BuildCatalog.GetItemByTemplateName(e.t)
      local name = item and item.displayName or e.t
      st.labelQueue = st.labelQueue or {}
      table.insert(st.labelQueue, { part = part, text = name .. "\n" .. (failWhy[spotKey(e)] or "") })
    end
    part.Parent = folder
    drawn += 1
    if drawn % 1000 == 0 then task.wait() end
  end)
  local p = progress[K.PLAN_FILE] or {}
  local failedRoads = type(p[tostring(i) .. "jf"]) == "table" and p[tostring(i) .. "jf"] or {}
  local list = roadsOf(i)
  for _, n in ipairs(failedRoads) do
    local r = list[n]
    if r then
      local a, b = toWorld(r.from[1], r.from[2]), toWorld(r.to[1], r.to[2])
      local length = (b - a).Magnitude
      if length > 0.1 then
        local line = Instance.new("Part")
        line.Anchored, line.CanCollide, line.CanQuery, line.CanTouch = true, false, false, false
        line.Material, line.Color, line.Transparency = Enum.Material.Neon, Color3.fromRGB(255, 30, 30), 0.1
        line.Size = Vector3.new(4, 1, length)
        line.CFrame = CFrame.lookAt((a + b) / 2 + Vector3.new(0, 0.8, 0), b + Vector3.new(0, 0.8, 0))
        line.Parent = folder
        lines[#lines + 1] = ("JALAN %d\t%.0f,%.0f\t%.0f,%.0f"):format(n, r.from[1], r.from[2], r.to[1], r.to[2])
      end
    end
  end
  folder.Parent = workspace
  local top = {}
  for t, n in pairs(kinds) do top[#top + 1] = { t, n } end
  table.sort(top, function(a, b) return a[2] > b[2] end)
  local parts = {}
  for k = 1, math.min(#top, 6) do parts[#parts + 1] = ("%s %d"):format(top[k][1], top[k][2]) end
  pcall(writefile, K.FAIL_FILE, ("tahap %d: %d bangunan, %d jalan gagal\n"):format(i, missing, #failedRoads) .. table.concat(lines, "\n"))
  st.status = ("Stage %d, missing (red): %d buildings, %d roads%s\n%s"):format(i, missing, #failedRoads,
    drawn < missing and (" (digambar %d)"):format(drawn) or "", table.concat(parts, ", "))
  note(st.status)
end

local roadSerial = 700000 + math.random(0, 99999) * 10
local function sendRoad(r)
  local req = { type = r.type or "Avenue", a = { x = r.from[1] - plot.Size.X / 2, z = r.from[2] - plot.Size.Z / 2 },
    b = { x = r.to[1] - plot.Size.X / 2, z = r.to[2] - plot.Size.Z / 2 } }
  roadSerial += 1
  local id = roadSerial
  RoadPlace:FireServer(req, id)
  local t0 = os.clock()
  while not roadReply[id] and os.clock() - t0 < K.ROAD_WAIT do task.wait(0.05) end
  local rep = roadReply[id]
  roadReply[id] = nil
  if rep and rep.ok then return true end
  return false, rep and tostring(rep.reason or "ditolak") or "server tidak menjawab"
end
-- set further down (they need the PARKIR helpers): clear old industry off a road line
local roadHooks = { blockers = nil, park = nil }
local function roadTry(r)
  local half = plot.Size.X / 2
  local req = { type = r.type or "Avenue", a = { x = r.from[1] - half, z = r.from[2] - plot.Size.Z / 2 },
    b = { x = r.to[1] - half, z = r.to[2] - plot.Size.Z / 2 } }
  roadSerial += 1
  local id = roadSerial
  RoadPlace:FireServer(req, id)
  local t0 = os.clock()
  while not roadReply[id] and os.clock() - t0 < K.ROAD_WAIT do task.wait(0.05) end
  local rep = roadReply[id]
  roadReply[id] = nil
  task.wait(K.ROAD_GAP)
  if rep and rep.ok then return true end
  return false, rep and tostring(rep.reason or "ditolak") or "server tidak menjawab"
end
-- road samples of all your roads near a plan row (plot-local x, z), built once per JALAN run
local roadCover = nil
local function coveredXs(v)
  if not roadCover then
    roadCover = {}
    local folder = workspace:FindFirstChild("PlacedRoads")
    for _, m in ipairs(folder and folder:GetChildren() or {}) do
      if m:GetAttribute("PlacementOwnerUserId") == lp.UserId and type(m:GetAttribute("RoadSegment")) == "string" then
        local ok, _, _, smp = pcall(roadSamples, m)
        if ok and smp then
          for k = 1, smp.N do roadCover[#roadCover + 1] = { smp.x[k], smp.z[k] } end
        end
      end
    end
  end
  local z, xs = v - plot.Size.Z / 2, {}
  for _, p in ipairs(roadCover) do
    if math.abs(p[2] - z) <= 2.5 then xs[#xs + 1] = p[1] + plot.Size.X / 2 end
  end
  return xs
end
-- a plan piece that runs along roads you already have ("25 degrees", "too close to another road"): lay only the
-- stretches no road covers yet, each joined end-to-end to the road beside it
local function fillGaps(r)
  roadCover = nil
  local xs = coveredXs(r.from[2])
  local a, z = math.min(r.from[1], r.to[1]), math.max(r.from[1], r.to[1])
  local covered = {}
  for _, x in ipairs(xs) do
    for k = math.floor(x - 2.5), math.ceil(x + 2.5) do covered[k] = true end
  end
  local runs, start = {}, nil
  for x = math.floor(a), math.ceil(z) do
    if not covered[x] then start = start or x
    elseif start then runs[#runs + 1] = { start, x - 1 } start = nil end
  end
  if start then runs[#runs + 1] = { start, math.ceil(z) } end
  local laid, left, why = 0, 0, ""
  for _, run in ipairs(runs) do
    if run[2] - run[1] >= 3 then
      local ok = false
      for _, pad in ipairs({ 0, 2, -1.5, 4 }) do
        local x0 = run[1] > a + 0.5 and run[1] - pad or run[1]
        local x1 = run[2] < z - 0.5 and run[2] + pad or run[2]
        local w
        ok, w = roadTry({ type = r.type, from = { x0, r.from[2] }, to = { x1, r.from[2] } })
        if ok or tostring(w):find("same road", 1, true) then ok = true break end
        why = w
      end
      if ok then laid += 1 else left += 1 end
    end
  end
  return left == 0, left == 0 and ("isi celah: %d bagian"):format(laid) or why, laid
end

local function layOne(i, n, r)
  local ok, why = roadTry(r)
  if ok then return true end
  local low = why:lower()
  if low:find("building is in the way") and roadHooks.blockers then
    -- who stands on the line? park old industry / mines, report the rest, then try once more
    local names, parkedAny = {}, false
    for _, m in ipairs(roadHooks.blockers(r)) do
      names[#names + 1] = tostring(m:GetAttribute("RoadTemplateName"))
      if roadHooks.park and roadHooks.park(m) then parkedAny = true end
    end
    flog(("tahap %d jalan %d terhalang: %s"):format(i, n, table.concat(names, ", ")))
    if parkedAny then ok, why = roadTry(r) end
  elseif low:find("degrees") or low:find("junction") or low:find("same road") or low:find("crossing")
    or low:find("too close to another road") then
    -- meets an old road at a bad angle / too close to a junction: try the piece a little shorter
    local len = r.to[1] - r.from[1]
    for _, cut in ipairs({ { 6, 0 }, { 0, 6 }, { 12, 0 }, { 0, 12 }, { 8, 8 } }) do
      if len - cut[1] - cut[2] >= 8 then
        local v = r.from[2]
        ok, why = roadTry({ type = r.type, from = { r.from[1] + cut[1], v }, to = { r.to[1] - cut[2], v } })
        if ok then break end
      end
    end
    if not ok and math.abs(r.from[2] - r.to[2]) < 0.01 then
      local okF, whyF, laid = fillGaps(r)
      flog(("tahap %d jalan %d isi celah: %s"):format(i, n, okF and ("selesai, %d bagian baru"):format(laid) or tostring(whyF)))
      if okF then ok, why = true, "" end
    end
  end
  return ok, why
end
local function layRoads(i)
  local list = roadsOf(i)
  local key = tostring(i) .. "j"
  progress[K.PLAN_FILE] = progress[K.PLAN_FILE] or {}
  local p = progress[K.PLAN_FILE]
  local done = tonumber(p[key]) or 0
  local failed = type(p[key .. "f"]) == "table" and p[key .. "f"] or {}
  local todo = {}
  for _, n in ipairs(failed) do todo[#todo + 1] = n end -- pieces that failed before are tried again
  for n = done + 1, #list do todo[#todo + 1] = n end
  if #todo == 0 then return true end
  if not RoadPlace then st.status = "The game's road tool was not found." return false end
  local okN, failN, reasons, stillFailed = 0, 0, {}, {}
  note(("JALAN tahap %d: %d potongan dicoba (%d ulang)"):format(i, #todo, #failed))
  for k, n in ipairs(todo) do
    if not current() or st.cmd == "stop" or st.cmd == "tutup" then
      for j = k, #todo do if todo[j] <= done then stillFailed[#stillFailed + 1] = todo[j] end end
      break
    end
    local r = list[n]
    local ok, why = layOne(i, n, r)
    -- "Both ends lie on the same road": that stretch is already one road of yours, so the piece is there
    if not ok and tostring(why):find("same road", 1, true) then ok = true end
    if ok then
      okN += 1
    else
      failN += 1
      stillFailed[#stillFailed + 1] = n
      reasons[why] = (reasons[why] or 0) + 1
      flog(("tahap %d jalan %d (%.0f,%.0f)-(%.0f,%.0f): %s"):format(i, n, r.from[1], r.from[2], r.to[1], r.to[2], why))
    end
    if n > done then done = n end
    p[key] = done
    p[key .. "f"] = stillFailed
    pcall(writefile, K.PROGRESS_FILE, Http:JSONEncode(progress))
    st.status = ("Stage %d roads: %d/%d tried, %d built, %d failed"):format(i, k, #todo, okN, failN)
  end
  local top, topN = nil, 0
  for r, n in pairs(reasons) do if n > topN then top, topN = r, n end end
  note(("JALAN tahap %d: berhasil %d, gagal %d%s"):format(i, okN, failN, top and (" (terbanyak: " .. top .. ")") or ""))
  return current() and st.cmd ~= "stop" and st.cmd ~= "tutup"
end

-- ===== bangunan lama: hapus semua kecuali industri, tambang, listrik (Energy) dan militer =====
local pendingOld = nil
local function planSpots()
  -- every building spot of the plan (tree files skipped): a building standing on one is part of the new city
  local spots = {}
  for i, s in ipairs(stages) do
    if not s.files then
      eachEntry(i, 1, function(e)
        spots[e.t] = spots[e.t] or {}
        table.insert(spots[e.t], { e.u, e.v })
      end)
    end
  end
  return spots
end
local function onPlanSpot(spots, t, m)
  local list = spots[t]
  if not list then return false end
  local u, v = modelUV(m)
  for _, p in ipairs(list) do
    if math.abs(p[1] - u) <= 0.6 and math.abs(p[2] - v) <= 0.6 then return true end
  end
  return false
end
local function oldBuildings()
  local list, byCat = {}, {}
  local spots = planSpots()
  local folder = workspace:FindFirstChild("PlacedRoads")
  for _, m in ipairs(folder and folder:GetChildren() or {}) do
    local t = m:GetAttribute("RoadTemplateName")
    if t and m:GetAttribute("PlacementOwnerUserId") == lp.UserId and m:GetAttribute("RoadSegment") == nil then
      local item = BuildCatalog.GetItemByTemplateName(t)
      if item and item.kind == "Building" and not K.KEEP_CATEGORIES[item.category] and item.subcategory ~= "Energy"
        and not onPlanSpot(spots, t, m) then
        list[#list + 1] = m
        local c = tostring(item.category) .. "/" .. tostring(item.subcategory)
        byCat[c] = (byCat[c] or 0) + 1
      end
    end
  end
  return list, byCat
end
local function oldCommand()
  if pendingOld and os.clock() - pendingOld.at <= K.CONFIRM_SECONDS then
    local list = pendingOld.list
    pendingOld = nil
    note(("HAPUS BANGUNAN LAMA: %d bangunan"):format(#list))
    local gone, left = deleteRoads(list)
    st.status = ("Old buildings removed: %d%s."):format(gone, left > 0 and (", %d left (try again)"):format(left) or "")
    note(st.status)
    return
  end
  local list, byCat = oldBuildings()
  if #list == 0 then
    pendingOld = nil
    st.status = "No old building needs to go."
    return
  end
  local parts = {}
  for c, n in pairs(byCat) do parts[#parts + 1] = ("%s %d"):format(c, n) end
  table.sort(parts)
  pendingOld = { list = list, at = os.clock() }
  st.status = ("%d old buildings will be removed (industry, mines, power and military stay). Click again within %d seconds to do it (cannot be undone)."):format(
    #list, K.CONFIRM_SECONDS)
  note(st.status)
  flog("rincian: " .. table.concat(parts, ", "))
end

-- HAPUS SOLAR LAMA: your Solar Panels / Wind Turbines not on any plan spot (the plan packs them in blocks now).
-- Count first, delete on a second press within CONFIRM_SECONDS. Solar costs $100: deleting + buying new beats moving.
local pendingSolar = nil
local SOLAR_KINDS = { SolarPanel = true, WindTurbine = true }
local function solarCommand()
  if pendingSolar and os.clock() - pendingSolar.at <= K.CONFIRM_SECONDS then
    local list = pendingSolar.list
    pendingSolar = nil
    note(("HAPUS SOLAR LAMA: %d"):format(#list))
    local gone, left = deleteRoads(list)
    st.status = ("Old solar panels removed: %d%s. Build stage 1 next."):format(gone,
      left > 0 and (", %d left (try again)"):format(left) or "")
    note(st.status)
    return
  end
  local spots = {}
  for i, s in ipairs(stages) do
    if not s.files then
      eachEntry(i, 1, function(e)
        if SOLAR_KINDS[e.t] then spots[("%s:%d:%d"):format(e.t, math.floor(e.u * 2 + 0.5), math.floor(e.v * 2 + 0.5))] = true end
      end)
    end
  end
  local list, keep = {}, 0
  local folder = workspace:FindFirstChild("PlacedRoads")
  for _, m in ipairs(folder and folder:GetChildren() or {}) do
    local t = m:GetAttribute("RoadTemplateName")
    if t and SOLAR_KINDS[t] and m:GetAttribute("PlacementOwnerUserId") == lp.UserId then
      local u, v = modelUV(m)
      local hu, hv, on = math.floor(u * 2 + 0.5), math.floor(v * 2 + 0.5), false
      for du = -1, 1 do
        for dv = -1, 1 do
          if spots[("%s:%d:%d"):format(t, hu + du, hv + dv)] then on = true end
        end
      end
      if on then keep += 1 else list[#list + 1] = m end
    end
  end
  if #list == 0 then
    pendingSolar = nil
    st.status = ("All %d solar panels and turbines are already in place."):format(keep)
    return
  end
  pendingSolar = { list = list, at = os.clock() }
  st.status = ("%d old solar panels will be removed (%d in the plan stay). Click again within %d seconds to do it (cannot be undone)."):format(
    #list, keep, K.CONFIRM_SECONDS)
  note(st.status)
end

-- BERSIHKAN: every building / road / decoration of yours that is not part of the plan (all categories, military
-- and ports too: the user's choice). Trees are kept when they stand on the plan's tree grid. Count + value first,
-- delete on a second press within CONFIRM_SECONDS.
local pendingClean = nil
local pendingCleanRoads = setmetatable({}, { __mode = "k" })   -- road models in the last BERSIHKAN count
local TREE_STEP_U, TREE_STEP_V = 0.96, 0.88       -- Cypress Tree fill grid (tree size + SEAM), like the planner
local function onTreeGrid(u, v)
  local fu = (u - TREE_STEP_U / 2) / TREE_STEP_U
  local fv = (v - TREE_STEP_V / 2) / TREE_STEP_V
  return math.abs(fu - math.floor(fu + 0.5)) * TREE_STEP_U <= 0.2 and math.abs(fv - math.floor(fv + 0.5)) * TREE_STEP_V <= 0.2
end
local function planRoadNear(x, z)
  for _, r in ipairs(plan.roads_new or {}) do
    local ax, az = r.from[1] - plot.Size.X / 2, r.from[2] - plot.Size.Z / 2
    local bx, bz = r.to[1] - plot.Size.X / 2, r.to[2] - plot.Size.Z / 2
    local dx, dz = bx - ax, bz - az
    local len2 = dx * dx + dz * dz
    local t = len2 > 0 and math.clamp(((x - ax) * dx + (z - az) * dz) / len2, 0, 1) or 0
    local px, pz = ax + dx * t - x, az + dz * t - z
    if px * px + pz * pz <= 2.5 * 2.5 then return true end
  end
  return false
end
local function notInPlan()
  local spots = {}
  for i, s in ipairs(stages) do
    if not s.files then
      eachEntry(i, 1, function(e)
        spots[("%s:%d:%d"):format(e.t, math.floor(e.u * 2 + 0.5), math.floor(e.v * 2 + 0.5))] = true
      end)
    end
  end
  local list, kinds, value, checked = {}, {}, 0, 0
  local folder = workspace:FindFirstChild("PlacedRoads")
  for _, m in ipairs(folder and folder:GetChildren() or {}) do
    local t = m:GetAttribute("RoadTemplateName")
    if m:GetAttribute("PlacementOwnerUserId") == lp.UserId and (t or type(m:GetAttribute("RoadSegment")) == "string") then
      local drop, label = false, t
      if type(m:GetAttribute("RoadSegment")) == "string" then
        label = "Jalan"
        pendingCleanRoads[m] = true
        local ok, _, _, smp = pcall(roadSamples, m)
        if ok and smp and smp.N > 0 then
          for k = 1, smp.N do
            if not planRoadNear(smp.x[k], smp.z[k]) then drop = true break end
          end
        end
      elseif t == "Cypress Tree" then
        local u, v = modelUV(m)
        drop = not onTreeGrid(u, v)
      else
        local u, v = modelUV(m)
        local hu, hv = math.floor(u * 2 + 0.5), math.floor(v * 2 + 0.5)
        drop = true
        for du = -1, 1 do
          for dv = -1, 1 do
            if spots[("%s:%d:%d"):format(t, hu + du, hv + dv)] then drop = false end
          end
        end
      end
      local item0 = t and BuildCatalog.GetItemByTemplateName(t)
      if item0 and item0.serverPlaced == true then drop = false end   -- game default (e.g. StarterDock): "cannot be deleted"
      if drop then
        list[#list + 1] = m
        kinds[label] = (kinds[label] or 0) + 1
        local item = t and BuildCatalog.GetItemByTemplateName(t)
        value += tonumber(item and item.cost) or 0
      end
    end
    checked += 1
    if checked % 300 == 0 then task.wait() end
  end
  return list, kinds, value
end
local function cleanCommand()
  if pendingClean and os.clock() - pendingClean.at <= K.CONFIRM_SECONDS then
    local list = pendingClean.list
    pendingClean = nil
    note(("BERSIHKAN: %d"):format(#list))
    local gone, left = deleteRoads(list, "di luar rencana")
    -- old roads may have covered plan pieces that were then counted as laid ("same road"): lay every piece again
    local roadsGone = false
    for _, m in ipairs(list) do
      if m.Parent == nil and pendingCleanRoads[m] then roadsGone = true end
    end
    if roadsGone then
      progress[K.PLAN_FILE] = progress[K.PLAN_FILE] or {}
      for i = 1, #stages do
        progress[K.PLAN_FILE][tostring(i) .. "j"] = 0
        progress[K.PLAN_FILE][tostring(i) .. "jf"] = nil
      end
      pcall(writefile, K.PROGRESS_FILE, Http:JSONEncode(progress))
      note("jalan lama terhapus: semua potongan jalan rencana dipasang ulang di PASANG berikutnya")
    end
    st.status = ("Cleaned: %d%s. Now press Build all."):format(gone, left > 0 and (", %d left (try again)"):format(left) or "")
    note(st.status)
    return
  end
  st.status = "Counting what is not in the plan..."
  local list, kinds, value = notInPlan()
  if #list == 0 then
    pendingClean = nil
    st.status = "Everything you own is part of the plan."
    return
  end
  local top = {}
  for k, n in pairs(kinds) do top[#top + 1] = { k, n } end
  table.sort(top, function(a, b) return a[2] > b[2] end)
  local parts = {}
  for k = 1, #top do parts[#parts + 1] = ("%s %d"):format(top[k][1], top[k][2]) end
  pendingClean = { list = list, at = os.clock() }
  st.status = ("%d outside the plan will be removed (worth about $%s), military and ports too. Click again within %d seconds to do it (cannot be undone).\n%s"):format(
    #list, tostring(math.floor(value)), K.CONFIRM_SECONDS, table.concat(parts, ", ", 1, math.min(#parts, 8)))
  note(st.status)
  flog("bersihkan rincian: " .. table.concat(parts, ", "))
end

-- GESER: the server refuses some spots for things no rule here can see ("Too close to a building at another height",
-- "too steep", a road edge). For small items that need no road, try the same item a little to the side, one at a
-- time, and remember the spot as done.
K.NUDGE_KINDS = { SolarPanel = true, WindTurbine = true, ["Cypress Tree"] = true, ["Water Tower"] = true }
K.NUDGE_OFFSETS = { { 0, 1.3 }, { 0, -1.3 }, { 2.2, 0 }, { -2.2, 0 }, { 0, 2.6 }, { 0, -2.6 }, { 2.2, 1.3 }, { -2.2, -1.3 },
  { 4.4, 0 }, { -4.4, 0 }, { 0, 3.9 }, { 0, -3.9 } }
K.NUDGE_MAX = 400          -- items per press (one try = one request)
-- buildings beside a road: only along the road (plan rows run east-west = u), so the road stays within reach
K.NUDGE_ALONG = { { 1, 0 }, { -1, 0 }, { 2, 0 }, { -2, 0 }, { 3, 0 }, { -3, 0 }, { 4, 0 }, { -4, 0 } }
local steelOf, steelHeld, waitSteel   -- defined below (used by place and GESER)
local function nudgePass(i)
  if tostring(stages[i].name or ""):find("Layanan", 1, true) then return 0, 0 end   -- services: only what the game needs
  local stands = standingCheck()
  local todo = {}
  eachEntry(i, 1, function(e)
    local why = failWhy[spotKey(e)] or ""
    if not stands(e) and #todo < K.NUDGE_MAX and not why:lower():find("steel", 1, true)
      and not why:find("limit reached", 1, true) then todo[#todo + 1] = e end
  end)
  if #todo == 0 then return 0, 0 end
  note(("GESER tahap %d: %d titik gagal dicoba digeser sedikit"):format(i, #todo))
  local okN, serial = 0, 900000 + math.random(0, 9999) * 10
  for k, e in ipairs(todo) do
    if not current() or st.cmd == "stop" or st.cmd == "tutup" then break end
    for _, o in ipairs(K.NUDGE_KINDS[e.t] and K.NUDGE_OFFSETS or K.NUDGE_ALONG) do
      serial += 1
      local item = { t = e.t, p = toWorld(e.u + o[1], e.v + o[2]), r = e.r or 0 }
      local _, _, n = sendBatch({ item }, serial, 99)
      if n == 0 and item.why then failWhy[spotKey(e)] = "geser juga ditolak: " .. item.why end
      if n > 0 then
        okN += 1
        nudged[spotKey(e)] = true
        break
      end
    end
    st.status = ("Stage %d, trying a spot beside it: %d/%d, %d built"):format(i, k, #todo, okN)
  end
  pcall(writefile, K.NUDGE_FILE, Http:JSONEncode(nudged))
  note(("GESER tahap %d: %d dari %d berhasil dipasang di samping titik aslinya"):format(i, okN, #todo))
  return okN, #todo
end

-- HAPUS SEMUA POHON: every Cypress Tree of yours (stage 4 plants them again). Count first, delete on a second press.
local pendingTrees = nil
local function treesCommand()
  if pendingTrees and os.clock() - pendingTrees.at <= K.CONFIRM_SECONDS then
    local list = pendingTrees.list
    pendingTrees = nil
    note(("HAPUS SEMUA POHON: %d"):format(#list))
    local gone, left = deleteRoads(list, "pohon")
    st.status = ("Trees removed: %d%s."):format(gone, left > 0 and (", %d left (try again)"):format(left) or "")
    note(st.status)
    return
  end
  local list = {}
  local folder = workspace:FindFirstChild("PlacedRoads")
  for _, m in ipairs(folder and folder:GetChildren() or {}) do
    if m:GetAttribute("RoadTemplateName") == "Cypress Tree" and m:GetAttribute("PlacementOwnerUserId") == lp.UserId then
      list[#list + 1] = m
    end
  end
  if #list == 0 then
    pendingTrees = nil
    st.status = "You have no trees."
    return
  end
  pendingTrees = { list = list, at = os.clock() }
  st.status = ("%d trees will be removed. Click again within %d seconds to do it."):format(#list, K.CONFIRM_SECONDS)
  note(st.status)
end

-- ABAIKAN: every spot of the stage that still does not stand is marked impossible (the user checked them)
local function ignoreFailed(i)
  local stands = standingCheck()
  local n = 0
  eachEntry(i, 1, function(e)
    if not stands(e) then ignored[spotKey(e)] = true n += 1 end
  end)
  saveIgnored()
  clearMarks()
  st.status = ("Stage %d: %d missing spots are skipped from now on. List: %s"):format(i, n, K.IGNORE_FILE)
  note(st.status)
end

-- CEPAT (tree stages): batches go out back to back without waiting for each reply; progress is counted from the
-- trees that actually appear. The number of trees "on the way" grows while they keep appearing and shrinks when the
-- server says too fast or goes quiet. At the end the spots that still do not stand are sent once more.
K.FAST_START, K.FAST_MAX, K.FAST_MIN = 192, 1280, 64   -- trees allowed on the way
K.FAST_STALL = 25                                       -- seconds without a new tree = treat the rest as lost
local function fastPlace(i, start)
  local folder = workspace:FindFirstChild("PlacedRoads")
  local seen, conn = 0, nil
  conn = folder.ChildAdded:Connect(function(m)
    -- the server may set the owner attribute a moment after the model appears: look for up to 2 s
    task.spawn(function()
      for _ = 1, 20 do
        local owner = m:GetAttribute("PlacementOwnerUserId")
        if owner ~= nil then
          if owner == lp.UserId then seen += 1 end
          return
        end
        task.wait(0.1)
      end
    end)
  end)
  local window, total = K.FAST_START, countOf(stages[i])
  local function keepGoing() return current() and st.cmd ~= "stop" and st.cmd ~= "tutup" end
  local function run(list, label)
    local sentN, lost, lastSeen, lastAt, inflight, serial = 0, 0, seen, os.clock(), {}, 0
    local lastLog = 0
    local seen0 = seen
    local function outstanding() return sentN - (seen - seen0) - lost end
    local function pump()
      local resend, done = {}, {}
      for id, b in pairs(inflight) do
        local r = reply[id]
        if r then
          reply[id] = nil
          done[#done + 1] = id
          local why = tostring(r.reason or "")
          if why:find("too fast", 1, true) or why:find("last batch", 1, true) then
            resend[#resend + 1] = b
          elseif r.ok == false or (tonumber(r.count) or #b.items) < #b.items then
            lost += #b.items - (r.ok == false and 0 or math.clamp(tonumber(r.count) or 0, 0, #b.items))
            for _, it in ipairs(b.items) do if it.key then failWhy[it.key] = why end end
          end
        end
      end
      -- change the table only after walking it (adding keys during pairs = "invalid key to 'next'")
      for _, id in ipairs(done) do inflight[id] = nil end
      if #resend > 0 then
        window = math.max(K.FAST_MIN, math.floor(window / 2))
        task.wait(1)
        for _, b in ipairs(resend) do
          serial += 1
          local nid = ("bc_rencana:%s:c%d:%d"):format(RUN_ID, serial, math.random(0, 1e6))
          PlaceBatch:FireServer(b.items, nid)
          inflight[nid] = b
        end
      end
      if seen ~= lastSeen then
        lastSeen, lastAt = seen, os.clock()
        window = math.min(K.FAST_MAX, window + 16)
      elseif os.clock() - lastAt > K.FAST_STALL and outstanding() > 0 then
        lost += outstanding()            -- nothing appears any more: these are gone, the check at the end retries
        inflight = {}
        window = math.max(K.FAST_MIN, math.floor(window / 2))
        lastAt = os.clock()
      end
    end
    local batch = {}
    local function send()
      if #batch == 0 then return end
      while outstanding() + #batch > window and keepGoing() do
        pump()
        task.wait(0.1)
      end
      serial += 1
      local id = ("bc_rencana:%s:c%d:%d"):format(RUN_ID, serial, math.random(0, 1e6))
      PlaceBatch:FireServer(batch, id)
      inflight[id] = { items = batch }
      sentN += #batch
      batch = {}
      pump()
      st.status = ("Stage %d (%s): %d sent, %d built, %d on the way (limit %d)"):format(i, label, sentN, seen - seen0,
        math.max(outstanding(), 0), window)
      if os.clock() - (lastLog or 0) > 30 then   -- progress in the log every 30 s
        lastLog = os.clock()
        flog(st.status .. (", hilang %d"):format(lost))
      end
    end
    for _, e in ipairs(list) do
      if not keepGoing() then break end
      batch[#batch + 1] = { t = e.t, p = toWorld(e.u, e.v), r = e.r or 0, key = spotKey(e) }
      if #batch >= K.BATCH then
        send()
        if e.n then setDone(i, e.n) end   -- once per batch (writes the progress file)
      end
    end
    send()
    local t0 = os.clock()
    while outstanding() > 0 and keepGoing() and os.clock() - t0 < 60 do pump() task.wait(0.2) end
    return sentN, seen - seen0
  end
  -- pass 1: every spot from `start` that does not stand yet
  local stands = standingCheck()
  local list = {}
  local scanned = 0
  eachEntry(i, start, function(e, n)
    if not stands(e) then e.n = n list[#list + 1] = e end
    scanned += 1
    if scanned % 5000 == 0 then task.wait() end
  end)
  note(("PASANG tahap %d CEPAT: %d titik belum berdiri"):format(i, #list))
  local s1, a1 = run(list, "kirim")
  setDone(i, total)
  -- pass 2: the ones that still are not there, once more; then the stage is left as it is
  local again = {}
  if keepGoing() then
    stands = standingCheck()
    for _, e in ipairs(list) do if not stands(e) then e.n = nil again[#again + 1] = e end end
  end
  local s2, a2 = 0, 0
  if #again > 0 and keepGoing() then s2, a2 = run(again, "ulang yang gagal") end
  pcall(function() conn:Disconnect() end)
  if st.cmd == "stop" then st.cmd = nil end
  st.status = ("Stage %d done: %d sent, %d built%s"):format(i, s1 + s2, a1 + a2,
    #again > 0 and (" (ulang %d)"):format(#again) or "")
  note(st.status)
end

-- UPGRADE POLISI & PEMADAM: every police / fire station of yours to the top funding level (the game's Funding
-- window "+": ServiceFundingRemotes.SetFunding(building, level)). Count + extra upkeep first, run on a second press.
local pendingFund = nil
local function fundingCommand()
  local remotes = game:GetService("ReplicatedStorage"):FindFirstChild("ServiceFundingRemotes")
  local set = remotes and remotes:FindFirstChild("SetFunding")
  if not set then st.status = "The game's station upgrade was not found." return end
  if pendingFund and os.clock() - pendingFund.at <= K.CONFIRM_SECONDS then
    local list = pendingFund.list
    pendingFund = nil
    local done, n = 0, 0
    for _, it in ipairs(list) do
      if not current() or st.cmd == "stop" then break end
      n += 1
      pcall(set.FireServer, set, it.m, it.max)
      local t0 = os.clock()
      while (tonumber(it.m:GetAttribute("FundingLevel")) or 0) < it.max and os.clock() - t0 < 3 do task.wait(0.1) end
      if (tonumber(it.m:GetAttribute("FundingLevel")) or 0) >= it.max then done += 1 end
      st.status = ("Upgrading stations: %d/%d, %d at the highest level"):format(n, #list, done)
      task.wait(0.25)   -- remote cooldown 0.2 s
    end
    if st.cmd == "stop" then st.cmd = nil end
    st.status = ("Upgrade done: %d of %d stations at the highest level%s."):format(done, #list,
      done < #list and " (sisanya ditolak: uang kurang?)" or "")
    note(st.status)
    return
  end
  local list, extra, kinds = {}, 0, {}
  local folder = workspace:FindFirstChild("PlacedRoads")
  for _, m in ipairs(folder and folder:GetChildren() or {}) do
    local t = m:GetAttribute("RoadTemplateName")
    if t and m:GetAttribute("PlacementOwnerUserId") == lp.UserId then
      local item = BuildCatalog.GetItemByTemplateName(t)
      local f = item and item.funding
      if f and (item.fireRadius or item.policeRadius) and m:GetAttribute("UnderConstruction") ~= true then
        local now = math.floor(tonumber(m:GetAttribute("FundingLevel")) or 0)
        local max = tonumber(f.maxLevel) or 0
        if now < max then
          list[#list + 1] = { m = m, max = max }
          extra += (max - now) * (tonumber(f.upkeepPerLevel) or 0)
          local name = item.displayName or t
          kinds[name] = (kinds[name] or 0) + 1
        end
      end
    end
  end
  if #list == 0 then
    pendingFund = nil
    st.status = "All stations are at the highest level."
    return
  end
  local parts = {}
  for k, n in pairs(kinds) do parts[#parts + 1] = ("%s %d"):format(k, n) end
  table.sort(parts)
  pendingFund = { list = list, at = os.clock() }
  st.status = ("%d stations will be upgraded, upkeep goes up $%s each payday. Click again within %d seconds.\n%s"):format(
    #list, tostring(math.floor(extra)), K.CONFIRM_SECONDS, table.concat(parts, ", "))
  note(st.status)
end

-- DRAG (tree stages): exactly what the game's own drag does (BuildTools pump): batches of 64 one after another,
-- id "batch:N", wait up to 20 s for the reply, on "too fast" / "still placing" wait 1.5 s and send again (8 times
-- at most), otherwise go on. No splitting, no extra waits.
local dragSerial = math.random(50000, 90000)
local function dragPlace(i, start)
  local stands = standingCheck()
  local list, scanned = {}, 0
  eachEntry(i, start, function(e, n)
    if not stands(e) then e.n = n list[#list + 1] = e end
    scanned += 1
    if scanned % 5000 == 0 then task.wait() end
  end)
  note(("PASANG tahap %d DRAG: %d titik belum berdiri"):format(i, #list))
  local sent, okN, quiet, lastLog, t0 = 0, 0, 0, 0, os.clock()
  local function keepGoing() return current() and st.cmd ~= "stop" and st.cmd ~= "tutup" end
  local k = 1
  while k <= #list and keepGoing() do
    local batch = {}
    for j = k, math.min(k + K.BATCH - 1, #list) do
      local e = list[j]
      batch[#batch + 1] = { t = e.t, p = toWorld(e.u, e.v), r = e.r or 0 }
    end
    local tries = 0
    while true do
      dragSerial += 1
      local id = "batch:" .. dragSerial
      PlaceBatch:FireServer(batch, id)
      local deadline = os.clock() + 20
      while not reply[id] and os.clock() < deadline do task.wait(0.05) end
      local r = reply[id]
      reply[id] = nil
      local why = r and tostring(r.reason or "") or ""
      if r and (why == "Placing too fast, wait a moment" or why == "Still placing the last batch") and tries < 8 then
        tries += 1
        task.wait(1.5)
      else
        if not r then quiet += 1
        elseif r.ok ~= false then okN += math.clamp(tonumber(r.count) or #batch, 0, #batch)
        elseif #batch > 1 then
          -- the whole batch was refused for one bad spot: split it so the good spots still go in
          dragSerial += 1
          local _, _, n = sendBatch(batch, dragSerial)
          okN += n
        end
        break
      end
    end
    sent += #batch
    k += K.BATCH
    setDone(i, list[math.min(k - 1, #list)].n)
    local rate = okN / math.max(os.clock() - t0, 1)
    st.status = ("Stage %d trees: %d/%d sent, %d accepted (%.1f a second), %d without answer"):format(i, sent, #list, okN, rate, quiet)
    if os.clock() - lastLog > 30 then lastLog = os.clock() flog(st.status) end
  end
  if keepGoing() then setDone(i, countOf(stages[i])) end
  if st.cmd == "stop" then st.cmd = nil end
  note(st.status)
end

-- steel per template (BuildCatalog.GetSteelCost) and what you hold (player attribute SteelAvailable, as the build menu)
local steelCache = {}
function steelOf(t)
  local c = steelCache[t]
  if c == nil then
    c = 0
    local item = BuildCatalog.GetItemByTemplateName(t)
    if item and type(BuildCatalog.GetSteelCost) == "function" then
      local ok, n = pcall(BuildCatalog.GetSteelCost, item)
      c = ok and tonumber(n) or 0
    end
    steelCache[t] = c
  end
  return c
end
function steelHeld() return math.floor(tonumber(lp:GetAttribute("SteelAvailable")) or 0) end
function waitSteel(need, i)
  local t0, noted = os.clock(), false
  while steelHeld() < need do
    if not current() or st.cmd == "stop" or st.cmd == "tutup" then return false end
    if not noted then note(("Tahap %d menunggu baja: butuh %d, punya %d"):format(i, need, steelHeld())) noted = true end
    st.status = ("Stage %d waits for steel: needs %d, you have %d (%.0f s)."):format(i, need, steelHeld(), os.clock() - t0)
    task.wait(2)
  end
  return true
end

-- stages with a demolition list (plan["<group>_bongkar"] = {t,u,v}): those buildings go first, after a count and a
-- second PASANG within CONFIRM_SECONDS (they are homes and shops of yours)
local pendingBongkar = nil
local function bongkarFirst(i)
  local g = (stages[i].groups or {})[1]
  local rm = g and plan[g .. "_bongkar"]
  if type(rm) ~= "table" or #rm == 0 then return true end
  local want = {}
  for _, e in ipairs(rm) do
    want[("%s:%d:%d"):format(e.t, math.floor(e.u * 2 + 0.5), math.floor(e.v * 2 + 0.5))] = true
  end
  local list, homes, kinds = {}, 0, {}
  local folder = workspace:FindFirstChild("PlacedRoads")
  for _, m in ipairs(folder and folder:GetChildren() or {}) do
    local t = m:GetAttribute("RoadTemplateName")
    if t and m:GetAttribute("PlacementOwnerUserId") == lp.UserId then
      local u, v = modelUV(m)
      local hu, hv, hit = math.floor(u * 2 + 0.5), math.floor(v * 2 + 0.5), false
      for du = -2, 2 do
        for dv = -2, 2 do
          if want[("%s:%d:%d"):format(t, hu + du, hv + dv)] then hit = true end
        end
      end
      if hit then
        list[#list + 1] = m
        kinds[t] = (kinds[t] or 0) + 1
      end
    end
  end
  if #list == 0 then return true end
  if pendingBongkar and pendingBongkar.stage == i and os.clock() - pendingBongkar.at <= K.CONFIRM_SECONDS then
    pendingBongkar = nil
    note(("Tahap %d: membongkar %d bangunan dulu"):format(i, #list))
    local gone, left = deleteRoads(list, "bongkar tahap " .. i)
    note(("Tahap %d: dibongkar %d%s"):format(i, gone, left > 0 and (", %d gagal"):format(left) or ""))
    return true
  end
  local parts = {}
  for t, n in pairs(kinds) do parts[#parts + 1] = ("%s %d"):format(t, n) end
  table.sort(parts)
  pendingBongkar = { stage = i, at = os.clock() }
  st.status = ("Stage %d must remove %d buildings first (cannot be undone). Press Build again within %d seconds.\n%s"):format(
    i, #list, K.CONFIRM_SECONDS, table.concat(parts, ", ", 1, math.min(#parts, 10)))
  note(st.status)
  flog("bongkar rincian: " .. table.concat(parts, ", "))
  return false
end

local place
-- PASANG SEMUA: stages in order; a stage already sent completely is skipped (press PASANG on it for a new round)
local function placeAll()
  for i = 1, #stages do
    if not current() or st.cmd == "stop" or st.cmd == "tutup" then break end
    if stages[i].files then
      note(("PASANG SEMUA: tahap %d (pohon) dilewati (city limit); pasang sendiri kalau mau"):format(i))
    elseif doneOf(i) < countOf(stages[i]) then
      note(("PASANG SEMUA: tahap %d dari %d"):format(i, #stages))
      st.sel = i
      place(i)
      if st.waitConfirm then
        -- this stage must demolish first: stop here so the count stays on screen for the second PASANG
        st.waitConfirm = nil
        note(("PASANG SEMUA berhenti di tahap %d: tekan PASANG (tahap %d) sekali lagi untuk membongkar dan lanjut"):format(i, i))
        return
      end
      pcall(nudgePass, i)
      pcall(markFailed, i)
    end
  end
  if st.cmd == "stop" then st.cmd = nil end
  note("PASANG SEMUA selesai (yang gagal: TANDAI GAGAL per tahap)")
end

function place(i, pass)
  pass = pass or 1
  local total = countOf(stages[i])
  local start = doneOf(i) + 1
  if start > total then
    -- already sent once: a new PASANG is a new round (failed roads again, every spot again, standing ones skipped)
    setDone(i, 0)
    start = 1
    note(("Tahap %d sudah pernah terkirim semua: putaran baru, yang sudah berdiri dilewati"):format(i))
  end
  clearMarks()
  if stages[i].files then return dragPlace(i, start) end   -- tree stage: like the game's drag
  if pass == 1 and not bongkarFirst(i) then st.waitConfirm = true return end   -- waits for the second PASANG
  if not layRoads(i) then return end
  local spare, already, own = {}, {}, 0
  -- services stage: moving a Water Tower adds no capacity, so never move, always build new
  if st.reuse and Relocate and not tostring(stages[i].name or ""):find("Layanan", 1, true) then
    st.status = "Looking for old buildings to move..."
    spare, already, own = collectSpare(i, start)
  end
  -- everything of yours that already stands (any template, incl. solar/trees): those spots are skipped, not re-sent
  local stands = standingCheck()
  note(("PASANG tahap %d mulai dari %d dari %d (bangunan lama bisa dipindah: %d)"):format(i, start, total, own))
  local batch, sent, serial = {}, start - 1, 0
  local c = { new = 0, moved = 0, there = 0, fail = 0 }
  local reasons = {}
  local function show()
    st.status = ("Stage %d: %d/%d. Moved %d, already there %d, new %d, failed %d"):format(i, sent, total,
      c.moved, c.there, c.new, c.fail)
  end
  local function keepGoing() return current() and st.cmd ~= "stop" and st.cmd ~= "tutup" end
  -- moves go out in groups: fire up to MOVE_BURST (MOVE_GAP apart), then wait for all of them together
  local pending = {}
  local function flushMoves()
    if #pending == 0 then return true end
    local t0 = os.clock()
    local left = #pending
    while left > 0 and os.clock() - t0 < K.MOVE_WAIT do
      task.wait(0.15)
      left = 0
      for _, p in ipairs(pending) do
        if not p.done then
          local there
          if p.rec.m.Parent then
            local u, v = modelUV(p.rec.m)
            there = math.abs(u - p.e.u) <= 0.6 and math.abs(v - p.e.v) <= 0.6
          else
            there = standsAt(p.e.t, p.e.u, p.e.v)
          end
          if there then p.done = true else left += 1 end
        end
      end
    end
    local fails = 0
    for _, p in ipairs(pending) do
      sent += 1
      if p.done then
        c.moved += 1
      else
        fails += 1
        c.fail += 1
        local why = "tidak pindah (terhalang, miring, di air, atau terlalu cepat)"
        reasons[why] = (reasons[why] or 0) + 1
        p.rec.fails += 1
        if p.rec.fails < 3 and p.rec.m.Parent then table.insert(p.list, p.rec) end
      end
      flog(("tahap %d #%d pindah %s: %s"):format(i, p.n, p.e.t, p.done and "ok" or "gagal"))
    end
    -- many refusals in one group: maybe too fast, so space the next group out a little more
    if #pending > 1 and fails * 2 >= #pending then
      moveGap = math.min(K.MOVE_GAP_MAX, moveGap * 1.5 + 0.1)
    elseif fails == 0 then
      moveGap = math.max(K.MOVE_GAP, moveGap * 0.9)
    end
    pending = {}
    setDone(i, sent)
    show()
    return keepGoing()
  end
  local batchSteel = 0
  local function flush()
    if not flushMoves() then return false end
    batchSteel = 0
    if #batch == 0 then return true end
    serial += 1
    local ok, reason, n = sendBatch(batch, serial)
    c.new += n
    c.fail += #batch - n
    sent += #batch
    if #batch - n > 0 and reason ~= "" then reasons[reason] = (reasons[reason] or 0) + (#batch - n) end
    local limitHit = false
    for _, it in ipairs(batch) do
      if it.why and it.key then
        failWhy[it.key] = it.why
        -- "Placement limit reached": you already own the maximum of this building, so the spot is done
        if tostring(it.why):find("limit reached", 1, true) then ignored[it.key] = true limitHit = true end
      end
    end
    if limitHit then saveIgnored() end
    flog(("tahap %d paket %d: %d entri, diterima %d, ok=%s, %s"):format(i, serial, #batch, n, tostring(ok), reason))
    setDone(i, sent)
    batch = {}
    show()
    return keepGoing()
  end
  local services = tostring(stages[i].name or ""):find("Layanan", 1, true) ~= nil
  local finished = eachEntry(i, start, function(e, n)
    -- services stage (Water Towers): only as many as the game still needs ("UnsupportedCitizens")
    if services and #batch == 0 and unsupported() <= 0 then
      note(("Tahap %d: semua warga sudah terlayani, sisa titik tidak dipakai"):format(i))
      return false
    end
    if already[n] or (not (spare[e.t] and #spare[e.t] > 0) and stands(e)) then
      if not flush() then return false end
      c.there += 1
      sent += 1
      setDone(i, sent)
      return
    end
    local list = spare[e.t]
    if list and #list > 0 then
      if #batch > 0 and not flush() then return false end -- keep the plan order (power, water, safety, rest)
      local rec = table.remove(list, 1)
      local wait = moveGap - (os.clock() - lastMove)
      if wait > 0 then task.wait(wait) end
      lastMove = os.clock()
      Relocate:FireServer(rec.m, toWorld(e.u, e.v), e.r or 0)
      pending[#pending + 1] = { rec = rec, e = e, n = n, list = list }
      if #pending >= K.MOVE_BURST and not flushMoves() then return false end
      return -- moved (or tried): never buy a new one for this spot
    end
    -- steel: never send more than you hold; when the next building needs more, send what is queued and wait
    local need = steelOf(e.t)
    if need > 0 then
      if need > steelHeld() - batchSteel then
        if #batch > 0 and not flush() then return false end
        if not waitSteel(need, i) then return false end
      end
      batchSteel += need
    end
    batch[#batch + 1] = { t = e.t, p = toWorld(e.u, e.v), r = e.r or 0, key = spotKey(e) }
    -- services: send in small groups so the count of unserved citizens is checked often
    if #batch >= (services and 8 or K.BATCH) and not flush() then return false end
  end)
  flushMoves() -- moves already sent still count, even after STOP
  if finished then flush() end
  if st.cmd == "stop" then st.cmd = nil end
  local top, topN = nil, 0
  for r, n in pairs(reasons) do if n > topN then top, topN = r, n end end
  local unused, kinds = 0, {}
  for t, list in pairs(spare) do
    if #list > 0 then unused += #list kinds[#kinds + 1] = ("%s x%d"):format(t, #list) end
  end
  if unused > 0 then flog("bangunan lama tidak terpakai di tahap ini: " .. table.concat(kinds, ", ")) end
  show()
  st.status = ("%s %s%s%s"):format(sent >= total and "Done." or "Stopped.", st.status,
    top and ("\ngagal terbanyak: " .. top) or "",
    unused > 0 and ("\nbangunan lama tidak terpakai: %d (daftar di log)"):format(unused) or "")
  note(("putaran %d: %s"):format(pass, st.status))
  -- chains: a spot may only free up after another building moved, so go round again while it still helps
  if sent >= total and c.fail > 0 and (c.moved + c.new) > 0 and pass < K.PASSES and current() and st.cmd == nil then
    setDone(i, 0)
    return place(i, pass + 1)
  end
end

-- ===== PARKIR: old industry / mines not on their plan spot move to a temporary spot found in the game =====
local IslandPads = nil
local overlapParams = OverlapParams.new()
overlapParams.FilterType = Enum.RaycastFilterType.Include
local pendingPark = nil
local PARKED_FILE = "bc_rencana_parkir.json"
local function loadParked()
  local ok, data = pcall(function() return Http:JSONDecode(readfile(PARKED_FILE)) end)
  return (ok and type(data) == "table") and data or {}
end
local function isParked(parked, t, m)
  local u, v = modelUV(m)
  for _, p in ipairs(parked) do
    if p.t == t and math.abs(p.u - u) <= 1 and math.abs(p.v - v) <= 1 then return true end
  end
  return false
end
local PARK_GAP = 6        -- studs between parked buildings and anything planned for stages 1-2
local function protectedBoxes()
  -- building spots and roads of the stages that must stay free (power, mines, industry: stages 1 and 2)
  local boxes = {}
  for i, s in ipairs(stages) do
    if i <= 2 and not s.files then
      eachEntry(i, 1, function(e)
        local w, d = e.w or 1, e.d or 1
        if (e.r or 0) % 180 == 90 then w, d = d, w end
        boxes[#boxes + 1] = { e.u - w / 2, e.v - d / 2, e.u + w / 2, e.v + d / 2 }
      end)
    end
  end
  for _, r in ipairs(plan.roads_new or {}) do
    if (r.stage or 99) <= 2 then boxes[#boxes + 1] = { r.from[1], r.from[2] - 2, r.to[1], r.to[2] + 2 } end
  end
  return boxes
end
local function boxHits(b, list, gap)
  for _, o in ipairs(list) do
    if b[1] < o[3] + gap and o[1] < b[3] + gap and b[2] < o[4] + gap and o[2] < b[4] + gap then return true end
  end
  return false
end
local function partsIn(b, pad)
  local folder = workspace:FindFirstChild("PlacedRoads")
  if not folder then return false end
  overlapParams.FilterDescendantsInstances = { folder }
  local c = toWorld((b[1] + b[3]) / 2, (b[2] + b[4]) / 2)
  local parts = workspace:GetPartBoundsInBox(CFrame.new(c + Vector3.new(0, 15, 0)),
    Vector3.new(b[3] - b[1] + pad * 2, 40, b[4] - b[2] + pad * 2), overlapParams)
  return #parts > 0
end
local solveBroken = false
local function solveOk(item, u, v, footprint, rot)
  if not IslandPads or solveBroken then return true end
  local w = toWorld(u, v)
  local ok, res = pcall(IslandPads.Solve, plot, item, Vector3.new(w.X, 0, w.Z), footprint, rot, nil)
  if not ok then
    -- the check itself cannot run here: let the server decide (and say so once)
    solveBroken = true
    flog("IslandPads.Solve tidak bisa dipakai: " .. tostring(res))
    return true
  end
  return res ~= nil and res ~= false
end
-- IslandPads.Footprint without its lazy require: catalogue footprint, else the model's placed size
local function footprintOf(item, m)
  local fp = item and (item.plotAnchorFootprint or item.placementFootprint)
  if fp then return fp end
  if m and m:IsA("Model") then
    local size = m:GetExtentsSize()
    local ok, placed = pcall(BuildCatalog.GetPlacedFootprintSize, item, m, size)
    local v = ok and typeof(placed) == "Vector3" and placed or size
    return Vector2.new(v.X, v.Z)
  end
  return Vector2.new(4, 4)
end
-- candidate centres beside your own roads (Move needs a road within 4 studs), both sides, every 6 studs
local function roadSides(depth)
  local out = {}
  local folder = workspace:FindFirstChild("PlacedRoads")
  for _, m in ipairs(folder and folder:GetChildren() or {}) do
    if m:GetAttribute("PlacementOwnerUserId") == lp.UserId and type(m:GetAttribute("RoadSegment")) == "string" then
      local ok, net, _, smp = pcall(roadSamples, m)
      if ok and net and smp and smp.N >= 2 then
        for k = 1, smp.N - 1 do
          local x0, z0, x1, z1 = smp.x[k], smp.z[k], smp.x[k + 1], smp.z[k + 1]
          local len = math.sqrt((x1 - x0) ^ 2 + (z1 - z0) ^ 2)
          if len > 0.01 then
            local dx, dz = (x1 - x0) / len, (z1 - z0) / len
            if math.abs(dx) > 0.99 or math.abs(dz) > 0.99 then -- straight along an axis: boxes stay axis-aligned
              for t = 0, len, 6 do
                local px, pz = x0 + dx * t + plot.Size.X / 2, z0 + dz * t + plot.Size.Z / 2
                for _, side in ipairs({ 1, -1 }) do
                  local off = 2.5 + depth / 2 + 0.5
                  out[#out + 1] = { px - dz * off * side, pz + dx * off * side, alongX = math.abs(dx) > 0.99 }
                end
              end
            end
          end
        end
      end
    end
  end
  return out
end
local function covered(u, v, kind)
  local folder = workspace:FindFirstChild("PlacedRoads")
  for _, m in ipairs(folder and folder:GetChildren() or {}) do
    if m:GetAttribute("PlacementOwnerUserId") == lp.UserId then
      local item = BuildCatalog.GetItemByTemplateName(m:GetAttribute("RoadTemplateName") or "")
      if item then
        local mu, mv = modelUV(m)
        local running = m:GetAttribute("UnderConstruction") ~= true
          and (not item.coalFuelRequired or m:GetAttribute("CoalFuelAvailable") == true)
          and (not item.gasFuelRequired or m:GetAttribute("GasFuelAvailable") == true)
          and (not item.uraniumFuelRequired or m:GetAttribute("UraniumFuelAvailable") == true)
        if kind == "power" and (item.energySupply or 0) > 0 and running then
          local r = item.energyRange or 0
          if math.abs(mu - u) <= r - 5 and math.abs(mv - v) <= r - 5 then return true end
        elseif kind == "water" and (item.waterGlobalSupply or ((item.waterSupplyRange or 0) > 0
          and math.sqrt((mu - u) ^ 2 + (mv - v) ^ 2) <= item.waterSupplyRange - 10)) then
          return true
        end
      end
    end
  end
  return false
end
local function placeHelper(t, nearU, nearV, taken)
  local item = BuildCatalog.GetItemByTemplateName(t)
  if not item then return false end
  local fp = footprintOf(item, nil)
  for radius = 6, 40, 3 do
    for a = 0, 330, 30 do
      local u, v = nearU + radius * math.cos(math.rad(a)), nearV + radius * math.sin(math.rad(a))
      local b = { u - fp.X / 2, v - fp.Y / 2, u + fp.X / 2, v + fp.Y / 2 }
      if not boxHits(b, taken, 1.5) and not partsIn(b, 1.5) and solveOk(item, u, v, fp, 0) then
        local _, _, n = sendBatch({ { t = t, p = toWorld(u, v), r = 0 } }, "parkhelper")
        if n > 0 then taken[#taken + 1] = b return true end
      end
    end
  end
  return false
end
local PARK_TRIES = 6       -- spots tried per building when the server refuses a move (slopes, pad heights)
local function parkOne(job, sides, protected, taken)
  local item = BuildCatalog.GetItemByTemplateName(job.t)
  local rot = math.floor(((tonumber(job.m:GetAttribute("RoadRotationDegrees")) or 0) % 360) / 90 + 0.5) * 90 % 360
  local fp = footprintOf(item, job.m)
  local w, d = fp.X, fp.Y
  if rot % 180 == 90 then w, d = d, w end
  local tries = 0
  for _, c in ipairs(sides) do
    if tries >= PARK_TRIES or not current() or st.cmd == "stop" or st.cmd == "tutup" then break end
    local bw, bd = w, d
    if not c.alongX then bw, bd = d, w end
    local b = { c[1] - bw / 2, c[2] - bd / 2, c[1] + bw / 2, c[2] + bd / 2 }
    if not boxHits(b, protected, PARK_GAP) and not boxHits(b, taken, PARK_GAP) and not partsIn(b, 1.0)
      and solveOk(item, c[1], c[2], fp, rot) then
      tries += 1
      taken[#taken + 1] = b -- also when refused: that spot is probably sloped, do not offer it again
      if item.energyDemand and item.energyDemand > 0 and not covered(c[1], c[2], "power") then
        placeHelper("SolarPanel", c[1], c[2], taken)
      end
      if item.waterRequired and not covered(c[1], c[2], "water") then
        placeHelper("Water Tower", c[1], c[2], taken)
      end
      if moveTo({ m = job.m, fails = 0 }, { t = job.t, u = c[1], v = c[2], r = rot }) then
        flog(("parkir ok %s -> (%.0f, %.0f)"):format(job.t, c[1], c[2]))
        local parked = loadParked()
        parked[#parked + 1] = { t = job.t, u = c[1], v = c[2] }
        pcall(writefile, PARKED_FILE, Http:JSONEncode(parked))
        return true
      end
      if not job.m.Parent then return false, "bangunan hilang" end
    end
  end
  return false, tries == 0 and "tidak ada titik kosong di samping jalanmu" or ("ditolak di %d titik"):format(tries)
end
-- road hooks: what stands on a road line, and park it when it is old industry / a mine
roadHooks.blockers = function(r)
  local folder = workspace:FindFirstChild("PlacedRoads")
  if not folder then return {} end
  overlapParams.FilterDescendantsInstances = { folder }
  local a, b = toWorld(r.from[1], r.from[2]), toWorld(r.to[1], r.to[2])
  local parts = workspace:GetPartBoundsInBox(CFrame.new((a + b) / 2 + Vector3.new(0, 15, 0)),
    Vector3.new(math.abs(b.X - a.X) + 4, 40, math.abs(b.Z - a.Z) + 4), overlapParams)
  local seen, out = {}, {}
  for _, part in ipairs(parts) do
    local m = part
    while m and m.Parent ~= folder do m = m.Parent end
    if m and not seen[m] and m:GetAttribute("RoadSegment") == nil then
      seen[m] = true
      out[#out + 1] = m
    end
  end
  return out
end
roadHooks.park = function(m)
  local t = movable(m)
  local item = t and BuildCatalog.GetItemByTemplateName(t)
  if not (item and (item.category == "Industrial" or item.category == "Resources")) then return false end
  local fp = footprintOf(item, m)
  local ok = parkOne({ m = m, t = t }, roadSides(math.max(fp.X, fp.Y)), protectedBoxes(), {})
  return ok == true
end
local function parkJobs()
  local wanted = {}
  for i, s in ipairs(stages) do
    if i <= 2 and not s.files then
      eachEntry(i, 1, function(e) wanted[e.t] = true end)
    end
  end
  local planned = planSpots()
  local parked = loadParked()
  local jobs = {}
  local folder = workspace:FindFirstChild("PlacedRoads")
  for _, m in ipairs(folder and folder:GetChildren() or {}) do
    local t = movable(m)
    if t and wanted[t] and not onPlanSpot(planned, t, m) and not isParked(parked, t, m) then
      local item = BuildCatalog.GetItemByTemplateName(t)
      if item and (item.category == "Industrial" or item.category == "Resources") then jobs[#jobs + 1] = { m = m, t = t } end
    end
  end
  return jobs
end
local function parkCommand()
  if pendingPark and os.clock() - pendingPark.at <= K.CONFIRM_SECONDS then
    local jobs = pendingPark.jobs
    pendingPark = nil
    st.status = "Looking for free spots beside your roads..."
    local protected = protectedBoxes()
    local taken = {}
    local okN, failN = 0, 0
    for n, job in ipairs(jobs) do
      if not current() or st.cmd == "stop" or st.cmd == "tutup" then break end
      if job.m.Parent then
        local item = BuildCatalog.GetItemByTemplateName(job.t)
        local fp = footprintOf(item, job.m)
        local sides = roadSides(math.max(fp.X, fp.Y))
        local ok, why = parkOne(job, sides, protected, taken)
        if ok then okN += 1 else failN += 1 flog(("parkir gagal %s: %s"):format(job.t, tostring(why))) end
      end
      st.status = ("Parking: %d/%d, %d moved, %d failed"):format(n, #jobs, okN, failN)
    end
    if st.cmd == "stop" then st.cmd = nil end
    st.status = ("Parked: %d moved for now, %d failed. Build stage 1, then stage 2."):format(okN, failN)
    note(st.status)
    return
  end
  local jobs = parkJobs()
  if #jobs == 0 then
    st.status = "No old industry needs parking."
    return
  end
  pendingPark = { jobs = jobs, at = os.clock() }
  st.status = ("%d old industry buildings are not in place yet. Click Park again within %d seconds to move them."):format(
    #jobs, K.CONFIRM_SECONDS)
  note(st.status)
end

local function init()
  local RS = game:GetService("ReplicatedStorage")
  PlotUtil = require(RS:WaitForChild("PlotUtil", 15))
  BuildCatalog = require(RS:WaitForChild("BuildCatalog", 15))
  local remotes = RS:WaitForChild("BuildPlacementRemotes", 15)
  PlaceBatch, RoadPlaced = remotes:WaitForChild("PlaceBatch", 15), remotes:WaitForChild("RoadPlaced", 15)
  Relocate = remotes:WaitForChild("RelocateBuilding", 15) -- same remote as the game's Move tool
  DeleteRoad = remotes:WaitForChild("DeleteRoad", 15)      -- same remote as the game's delete tool
  RoadNetwork = require(RS:WaitForChild("RoadNetwork", 15))
  -- loaded now: a game-module thread may not require later ("Cannot require a non-RobloxScript module")
  local okPads, pads = pcall(require, RS:WaitForChild("IslandPads", 15))
  IslandPads = okPads and pads or nil
  -- the game's road tool sends {type, a = {x, z}, b = {x, z}} to RoadRemotes.Place and hears back on RoadRemotes.Result
  local roadRemotes = RS:WaitForChild("RoadRemotes", 15)
  if roadRemotes then
    RoadPlace = roadRemotes:WaitForChild("Place", 15)
    local result = roadRemotes:WaitForChild("Result", 15)
    if result then
      table.insert(conns, result.OnClientEvent:Connect(function(id, ok, reason, info)
        if id ~= nil then roadReply[id] = { ok = ok == true, reason = reason, info = info } end
      end))
    end
  end
  table.insert(conns, RoadPlaced.OnClientEvent:Connect(function(_, count, _, batchId, ok, reason)
    if batchId then reply[batchId] = { count = count, ok = ok, reason = reason } end
  end))
  plot = PlotUtil.GetOwnedPlot(lp.UserId)
  if not plot then error("plot milikmu tidak ketemu, klaim plot dulu") end
end

task.spawn(function()
  if not plan then
    st.status = "Cannot read " .. K.PLAN_FILE .. " in the executor workspace folder."
    return
  end
  local ok, err = pcall(init)
  if not ok then st.status = "Could not start: " .. tostring(err) return end
  st.status = ("Ready, %d stages. Choose one, look at the preview, then build."):format(#stages)
  while current() do
    if st.pickDirty then
      st.pickDirty = false
      if st.picking then st.status = "Click the ground to copy a spot. Switch off to stop." end
    end
    if st.pickAt and not st.busy then
      local at = st.pickAt
      st.pickAt = nil
      local okP, errP = pcall(pickPoint, at)
      if not okP then st.status = "Error: " .. tostring(errP) end
    end
    local cmd = st.cmd
    if cmd == "tutup" then stopAll() break end
    if cmd and cmd ~= "stop" and not st.busy then
      st.cmd = nil
      if cmd == "sembunyi" then
        clearMarks()
        st.status = "Preview hidden."
      elseif cmd == "ulang" then
        if st.sel == 0 then
          st.status = "Choose one stage first."
        else
          setDone(st.sel, 0)
          progress[K.PLAN_FILE][tostring(st.sel) .. "j"] = 0
          progress[K.PLAN_FILE][tostring(st.sel) .. "jf"] = nil
          pcall(writefile, K.PROGRESS_FILE, Http:JSONEncode(progress))
          st.status = ("Stage %d starts over at the next build."):format(st.sel)
        end
      elseif cmd == "parkir" then
        st.busy = true
        local okRun, errRun = pcall(parkCommand)
        st.busy = false
        if not okRun then st.status = "Error: " .. tostring(errRun) note(st.status) end
      elseif cmd == "hapusbangunan" then
        st.busy = true
        local okRun, errRun = pcall(oldCommand)
        st.busy = false
        if not okRun then st.status = "Error: " .. tostring(errRun) note(st.status) end
      elseif cmd == "hapusjalan" then
        if st.sel == 0 then
          st.status = "Choose one stage first (Build tab)."
        elseif not (DeleteRoad and RoadNetwork) then
          st.status = "The game's delete tool was not found."
        else
          st.busy = true
          local okRun, errRun = pcall(roadsCommand, st.sel)
          st.busy = false
          if not okRun then st.status = "Error: " .. tostring(errRun) note(st.status) end
        end
      elseif cmd == "bersihkan" or cmd == "pasangsemua" then
        if not DeleteRoad and cmd == "bersihkan" then
          st.status = "The game's delete tool was not found."
        else
          st.busy = true
          local okRun, errRun = pcall(cmd == "bersihkan" and cleanCommand or placeAll)
          st.busy = false
          if not okRun then st.status = "Error: " .. tostring(errRun) note(st.status) end
        end
      elseif cmd == "upgrade" then
        st.busy = true
        local okRun, errRun = pcall(fundingCommand)
        st.busy = false
        if not okRun then st.status = "Error: " .. tostring(errRun) note(st.status) end
      elseif cmd == "abaikan" then
        if st.sel == 0 then
          st.status = "Choose one stage first."
        else
          st.busy = true
          local okRun, errRun = pcall(ignoreFailed, st.sel)
          st.busy = false
          if not okRun then st.status = "Error: " .. tostring(errRun) note(st.status) end
        end
      elseif cmd == "hapuspohon" then
        st.busy = true
        local okRun, errRun = pcall(treesCommand)
        st.busy = false
        if not okRun then st.status = "Error: " .. tostring(errRun) note(st.status) end
      elseif cmd == "hapussolar" then
        if not DeleteRoad then
          st.status = "The game's delete tool was not found."
        else
          st.busy = true
          local okRun, errRun = pcall(solarCommand)
          st.busy = false
          if not okRun then st.status = "Error: " .. tostring(errRun) note(st.status) end
        end
      elseif cmd == "gagal" then
        if st.sel == 0 then
          st.status = "Choose one stage first (Build tab)."
        else
          st.busy = true
          local okRun, errRun = pcall(markFailed, st.sel)
          st.busy = false
          if not okRun then st.status = "Error: " .. tostring(errRun) note(st.status) end
        end
      elseif cmd == "pasang" and st.sel == 0 then
        st.status = "Choose one stage to build."
      elseif cmd == "lihat" or cmd == "pasang" then
        st.busy = true
        local okRun, errRun = pcall(cmd == "lihat" and preview or place, st.sel)
        local waiting = st.waitConfirm
        st.waitConfirm = nil
        if okRun and cmd == "pasang" and current() and st.cmd == nil and not waiting then pcall(nudgePass, st.sel) end
        if okRun and cmd == "pasang" and current() and not waiting then
          local summary = st.status
          local okM, errM = pcall(markFailed, st.sel)
          if okM then st.status = summary .. "\n" .. st.status:match("^[^\n]*")
          else st.status = summary note("TANDAI GAGAL error: " .. tostring(errM)) end
        end
        st.busy = false
        if not okRun then st.status = "Error: " .. tostring(errRun) note(st.status) end
      end
    elseif cmd == "stop" and not st.busy then
      st.cmd = nil
    end
    task.wait(0.2)
  end
end)

end
function group.start.blueprint()
local UI = { at = group.ui("blueprint") }
-- Build and Conquer: AUTOMATIC BUILDING dari BLUEPRINT. INTERNAL (Potassium).
-- Membangun plot persis seperti blueprint kota.html (file bc_blueprint.json di folder workspace executor),
-- tahap demi tahap. Plot sebaiknya kosong dulu (Delete All).
--   * Bisa dilanjutkan: progres dihitung dari gedung yang BENAR-BENAR berdiri di plot (dicocokkan ke
--     blueprint), jadi menjalankan ulang setelah keluar / crash / rejoin langsung melanjutkan.
--   * Bisa diputar 0/90/180/270 + cermin supaya sisi laut blueprint cocok dengan plot. Sisi laut dideteksi
--     otomatis saat script dibuka (tombol LAUT untuk mendeteksi ulang).
--   * Jalan dipasang dengan TARIK (seperti tool Line di game, sampai 128 ubin sekali tarik).
--   * Urutan khusus: Coal Power Plant (50% blueprint sekaligus) dipasang setelah semua Mine level maks + 4 Medium Refinery
--     (3 CPP pertama boleh sebelum Refinery, begitu Mine maks).
--     Kalau belum ada listrik sama sekali, 1 Coal Power Plant terdekat dipasang dulu sebagai pemancing.
--   * Tahap Pertahanan (AA & drone) PALING AKHIR, setelah tahap 1-12 selesai, dan hanya sebanyak amunisi yang sudah
--     diproduksi. Kantong missile tetap kosong (dipasang user sendiri).
--   * Tiap putaran: kirim banyak sekaligus, lalu cocokkan ulang. Yang belum berdiri dicoba lagi dengan jeda
--     yang makin panjang. Gedung yang butuh steel menunggu sampai stok steel cukup.
-- Remote sama dengan game: BuildPlacementRemotes.PlaceBatch (gedung) dan PlaceRoad (tarikan jalan).
-- Log: bc_bpbuild_log.txt. Alt (bisa diganti di judul panel) = buka/tutup panel. Jalankan ulang = versi lama berhenti.
if game.GameId ~= 10757247806 and game.PlaceId ~= 128932993700586 then return end
-- auto rejoin: daftarkan script ini + muat util.lua sekali (lihat util.lua)
do
  local G = (getgenv and getgenv()) or _G
  G.BC_RELOAD = G.BC_RELOAD or {}
  G.BC_RELOAD["city.lua"] = true
  if not G.BC_UTIL and not G.BC_UTIL_LOADING then
    G.BC_UTIL_LOADING = true
    task.spawn(function()
      pcall(function() loadstring(game:HttpGet("https://raw.githubusercontent.com/AnotherUserU/bc-datamine/main/util.lua"))() end)
      G.BC_UTIL_LOADING = nil
    end)
  end
end
local G = (getgenv and getgenv()) or _G
if G.BC_BPBUILD then pcall(G.BC_BPBUILD.stop) G.BC_BPBUILD = nil end
local GUI_PARENT = (gethui and gethui()) or game:GetService("CoreGui")
for _, old in ipairs(GUI_PARENT:GetChildren()) do
  if old.Name == "BCBlueprintBuild" then old:Destroy() end
end
local RUN_ID = ("%04x"):format(math.random(0, 0xffff))
G.BCBpBuildRun = RUN_ID
if not game:IsLoaded() then game.Loaded:Wait() end

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local Http = game:GetService("HttpService")
local UIS = game:GetService("UserInputService")
local lp = Players.LocalPlayer
local Placed = workspace:WaitForChild("PlacedRoads")
local Catalog = require(RS:WaitForChild("BuildCatalog"))
local PlotUtil = require(RS:WaitForChild("PlotUtil"))
local Remotes = RS:WaitForChild("BuildPlacementRemotes")
local PlaceBatch, PlaceRoad = Remotes:WaitForChild("PlaceBatch"), Remotes:WaitForChild("PlaceRoad")

local K = {
  BP_FILE = "bc_blueprint.json",
  STATE_FILE = "bc_bpbuild_state.json",
  LOG_FILE = "bc_bpbuild_log.txt",
  PLOT = 600,
  TICK = 4,                 -- detik antar-putaran
  BATCH = 192,              -- gedung dikirim per putaran (3 x 64)
  SEND_LIMIT = 64,          -- entri per PlaceBatch (sama dengan game)
  SEND_GAP = 0.35,
  ROAD_RUNS = 40,           -- tarikan jalan per putaran
  ROAD_MAX = 128,           -- ubin per tarikan (batas game)
  ROAD_GAP = 0.15,
  MATCH = 1.6,              -- stud: gedung dianggap cocok dengan blueprint kalau sedekat ini
  COAST_MATCH = 8,          -- stud: toleransi untuk gedung pantai (posisinya disesuaikan game ke garis pantai)
  RETRY_BASE = 20,          -- detik jeda coba ulang, dikali jumlah percobaan (maks RETRY_MAX)
  RETRY_MAX = 180,
  SKIP_STAGES = { [13] = true },   -- Pertahanan: bukan bagian urutan biasa, lihat Q.defenseTick
  MAKE_ROOM = {},           -- jenis yang boleh menggeser apartemen (mati: server tidak memproses geseran, S-500 pindah kantong)
  DEF_RECHECK = 120,        -- detik sebelum posisi pertahanan yang ditolak dicoba lagi
  REFINERY_BEFORE_CPP = 4,  -- + semua Mine level maks
  -- dipasang lebih awal dari tahapnya begitu penduduk >= pop, sebanyak n (Barracks: capture tengah; LMF: produksi)
  EARLY = { Barracks = { pop = 25000, n = 1 }, LargeMilitaryFactory = { pop = 25000, n = 1 } },
  CPP_STARTER = 3,          -- CPP sebelum 4 Refinery (begitu semua Mine maks), supaya Refinery dapat listrik
  CPP_EARLY = 0.5,          -- bagian CPP blueprint yang langsung dibangun begitu syarat terpenuhi
  CPP_STAGE_MAX = 9,        -- lahan CPP tahap >= 10 masih ditempati gedung sementara
}

local alive, running = true, false
local conns = {}
local st = { status = "Siap.", stats = "", warn = "", log = {} }
local function current() return alive and G.BCBpBuildRun == RUN_ID end
local logLines = {}
local function note(fmt, ...)
  local ok, s = pcall(string.format, fmt, ...)
  s = os.date("%H:%M:%S ") .. (ok and s or tostring(fmt))
  table.insert(st.log, 1, s)
  while #st.log > 8 do table.remove(st.log) end
  logLines[#logLines + 1] = s
  pcall(writefile, K.LOG_FILE, table.concat(logLines, "\n") .. "\n")
end

-- ===== state (rotasi & cermin) =====
local state = { rot = nil, mirror = false }
pcall(function()
  local d = Http:JSONDecode(readfile(K.STATE_FILE))
  if type(d) == "table" then state.rot, state.mirror, state.flip, state.temp = tonumber(d.rot), d.mirror == true, d.flip == true, d.temp end
  if type(d) == "table" then state.auto, state.known, state.light = d.auto == true, tonumber(d.known), d.light == true end
end)
local function saveState() pcall(function() writefile(K.STATE_FILE, Http:JSONEncode(state)) end) end

-- ===== blueprint =====
local bp
do
  local ok, d = pcall(function() return Http:JSONDecode(readfile(K.BP_FILE)) end)
  if ok and type(d) == "table" and type(d.buildings) == "table" then bp = d end
end

-- ===== plot & koordinat =====
-- u,v = 0..600 dari pojok plot (u = sumbu X lokal plot, v = sumbu Z lokal plot).
local plot, half
local function toWorld(u, v)
  local p = plot.CFrame:PointToWorldSpace(Vector3.new(u - half.X, 0, v - half.Z))
  return Vector3.new(p.X, plot.Position.Y + plot.Size.Y * 0.5, p.Z)
end
local function toLocal(pos)
  local p = plot.CFrame:PointToObjectSpace(pos)
  return p.X + half.X, p.Z + half.Z
end
-- blueprint -> plot: cermin (u -> 600-u) lalu putar 90 derajat sebanyak rot/90 kali: (u,v) -> (600-v, u)
local function transform(u, v)
  local P = K.PLOT
  if state.mirror then u = P - u end
  for _ = 1, math.floor((state.rot or 0) / 90) % 4 do u, v = P - v, u end
  return u, v
end
-- Putaran gedung (handoff blueprint): r = 0 -> depan menghadap laut (+v blueprint), r = 90 -> diputar 90 derajat
-- searah jarum jam dilihat dari atas (depan ke -u), dst. Arah depan itu ikut dicermin & diputar seperti posisi,
-- lalu diubah ke sudut Roblox (LookVector = arah depan). state.flip = offset 180 kalau model ternyata membelakangi.
local FRONT = { [0] = { 0, 1 }, [90] = { -1, 0 }, [180] = { 0, -1 }, [270] = { 1, 0 } }
local function transformRot(r)
  local f = FRONT[math.floor((r or 0) / 90 + 0.5) * 90 % 360] or FRONT[0]
  local du, dv = f[1], f[2]
  if state.mirror then du = -du end
  for _ = 1, math.floor((state.rot or 0) / 90) % 4 do du, dv = -dv, du end
  local deg = math.deg(math.atan2(-du, -dv))
  return (math.floor(deg + 0.5) + (state.flip and 180 or 0)) % 360
end

-- ===== deteksi sisi laut =====
-- Raycast ke bawah di 5 titik, 40 stud di luar tiap sisi plot; sisi dengan air terbanyak = laut.
-- Blueprint dibuat dengan laut di BAWAH (v besar): bawah = 0, kiri = 90, atas = 180, kanan = 270.
local SIDES = { { name = "bottom", rot = 0 }, { name = "left", rot = 90 }, { name = "top", rot = 180 }, { name = "right", rot = 270 } }
local function seaSide()
  local params = RaycastParams.new()
  params.FilterType = Enum.RaycastFilterType.Include
  params.FilterDescendantsInstances = { workspace.Terrain }
  local best, bestN = nil, 0
  for _, s in ipairs(SIDES) do
    local n = 0
    for i = 1, 5 do
      local t = i * 100
      local pt = ({ bawah = { t, 640 }, kiri = { -40, t }, atas = { t, -40 }, kanan = { 640, t } })[s.name]
      local u, v = pt[1], pt[2]
      local origin = toWorld(u, v) + Vector3.new(0, 300, 0)
      local hit = workspace:Raycast(origin, Vector3.new(0, -600, 0), params)
      if hit and hit.Material == Enum.Material.Water then n = n + 1 end
    end
    if n > bestN then best, bestN = s, n end
  end
  return best, bestN
end

-- ===== bangunan milik sendiri =====
local own, roadHave, steelStock
local STEEL_HOLDERS = { SteelMill = true, StandardFactory = true, MilitaryFactory = true, LargeMilitaryFactory = true }
local function cellOf(u, v) return math.floor(u / 8) .. ":" .. math.floor(v / 8) end
local function readOwn()
  own, roadHave, steelStock = {}, {}, 0
  for _, m in ipairs(Placed:GetChildren()) do
    if m:IsA("Model") and m:GetAttribute("PlacementOwnerUserId") == lp.UserId then
      local t = m:GetAttribute("RoadTemplateName")
      -- posisi = titik tengah tapak (RoadGridX/Z, dipakai game sendiri). Pivot model tidak selalu di tengah tapak.
      local gx, gz = tonumber(m:GetAttribute("RoadGridX")), tonumber(m:GetAttribute("RoadGridZ"))
      local ok, cf = true, nil
      if gx and gz then
        cf = CFrame.new(gx, 0, gz)
      else
        ok, cf = pcall(m.GetPivot, m)
      end
      if t and ok then
        local u, v = toLocal(cf.Position)
        -- stok steel dihitung sama seperti game (BuildTools): gedung penyimpan steel yang tidak hancur
        if STEEL_HOLDERS[t] and m:GetAttribute("Destroyed") ~= true then
          steelStock = steelStock + math.max(0, tonumber(m:GetAttribute("SteelStored")) or 0)
        end
        -- semua jenis jalan dihitung jalan: game mengganti ubin di persimpangan jadi "Road T-Junction" dll
        if t == "Road" or tostring(t):find("Road") then
          roadHave[(math.floor(u + 0.5)) .. ":" .. (math.floor(v + 0.5))] = m
        else
          own[t] = own[t] or {}
          local key = cellOf(u, v)
          own[t][key] = own[t][key] or {}
          local okP, pv = pcall(m.GetPivot, m)
          table.insert(own[t][key], { u = u, v = v, gx = gx, gz = gz, pivot = okP and pv.Position or nil,
            rot = m:GetAttribute("RoadRotationDegrees"), model = m, t = t,
            ready = m:GetAttribute("UnderConstruction") ~= true and m:GetAttribute("Destroyed") ~= true })
        end
      end
    end
  end
end
local function standing(t, u, v, tol)
  local grid = own[t]
  if not grid then return false end
  tol = tol or K.MATCH
  local cx, cz = math.floor(u / 8), math.floor(v / 8)
  for dx = -2, 2 do
    for dz = -2, 2 do
      for _, p in ipairs(grid[(cx + dx) .. ":" .. (cz + dz)] or {}) do
        if math.abs(p.u - u) <= tol and math.abs(p.v - v) <= tol then
          p.matched = true   -- gedung ini bagian blueprint (yang tidak cocok = gedung sementara Fase 0)
          return true
        end
      end
    end
  end
  return false
end

-- ===== daftar kerja dari blueprint =====
-- ===== pantai: hindari benda yang menghalangi (leaderboard, monumen, papan) =====
-- Di koordinat blueprint pantai ada di v = 600 (laut ke arah v besar). Pantai dipindai per 2 stud sepanjang u;
-- bagian yang ada benda (bukan tanah, air, bangunan, atau plot) dicatat sebagai halangan. Port, dry dock, dan
-- Desalination lalu disusun ulang ke kanan dengan urutan sama, melompati halangan.
local COAST_V0, COAST_V1 = 596, 702        -- rentang v blueprint yang dipakai bangunan pantai
local coastBlocked, coastReport, coastObjects = {}, "", {}
-- kebalikan transform: koordinat plot -> koordinat blueprint (laut bawah)
local function untransform(u, v)
  local P = K.PLOT
  for _ = 1, math.floor((state.rot or 0) / 90) % 4 do u, v = v, P - u end
  if state.mirror then u = P - u end
  return u, v
end
-- Pemindaian presisi: semua part di zona pantai (sepanjang 600 stud, dari jalan pantai ke laut) diambil sekaligus,
-- dikelompokkan per model, lalu bounding box tiap model dihitung dari 8 sudut tiap part dan diubah ke koordinat
-- blueprint. Yang dihitung halangan: benda terlihat yang lebih tinggi dari tanah (papan, monumen, tiang).
local function scanCoast()
  coastBlocked, coastObjects = {}, {}
  local params = OverlapParams.new()
  params.FilterType = Enum.RaycastFilterType.Exclude
  local ignore = { Placed, workspace.Terrain }
  for _, name in ipairs({ "BCBlueprintPreview", "Plots", "MissileFlights" }) do
    local f = workspace:FindFirstChild(name)
    if f then ignore[#ignore + 1] = f end
  end
  for _, p in ipairs(Players:GetPlayers()) do if p.Character then ignore[#ignore + 1] = p.Character end end
  params.FilterDescendantsInstances = ignore
  local ground = plot.Position.Y + plot.Size.Y * 0.5
  -- kotak zona pantai di dunia: dari sudut-sudut zona blueprint (u 0..600, v COAST_V0..COAST_V1)
  local lo, hi
  for _, c in ipairs({ { 0, COAST_V0 }, { K.PLOT, COAST_V0 }, { 0, COAST_V1 }, { K.PLOT, COAST_V1 } }) do
    local w = toWorld(transform(c[1], c[2]))
    lo = lo and Vector3.new(math.min(lo.X, w.X), 0, math.min(lo.Z, w.Z)) or w
    hi = hi and Vector3.new(math.max(hi.X, w.X), 0, math.max(hi.Z, w.Z)) or w
  end
  local center = Vector3.new((lo.X + hi.X) / 2, ground + 40, (lo.Z + hi.Z) / 2)
  local size = Vector3.new(hi.X - lo.X, 80, hi.Z - lo.Z)
  local ok, parts = pcall(workspace.GetPartBoundsInBox, workspace, CFrame.new(center), size, params)
  local groups = {}
  for _, part in ipairs(ok and parts or {}) do
    local top = part.Position.Y + part.Size.Y * 0.5
    if part.Size.Magnitude < 250 and part.Transparency < 0.95 and top > ground + 0.3 then
      -- kelompok = model teratas di bawah workspace (satu leaderboard = satu kelompok)
      local root = part
      while root.Parent and root.Parent ~= workspace do root = root.Parent end
      local g = groups[root] or { name = root.Name, u0 = math.huge, u1 = -math.huge, v0 = math.huge, v1 = -math.huge, top = -math.huge }
      groups[root] = g
      local h = part.Size * 0.5
      for _, sx in ipairs({ -1, 1 }) do
        for _, sz in ipairs({ -1, 1 }) do
          local corner = part.CFrame:PointToWorldSpace(Vector3.new(sx * h.X, 0, sz * h.Z))
          local bu, bv = untransform(toLocal(corner))
          g.u0, g.u1 = math.min(g.u0, bu), math.max(g.u1, bu)
          g.v0, g.v1 = math.min(g.v0, bv), math.max(g.v1, bv)
        end
      end
      g.top = math.max(g.top, top - ground)
    end
  end
  for _, g in pairs(groups) do
    if g.v1 > COAST_V0 and g.v0 < COAST_V1 and g.u1 > 0 and g.u0 < K.PLOT then
      coastObjects[#coastObjects + 1] = g
      coastBlocked[#coastBlocked + 1] = { math.floor(g.u0), math.ceil(g.u1) }
    end
  end
  table.sort(coastObjects, function(a, b) return a.u0 < b.u0 end)
  -- gabungkan rentang yang bertumpuk
  table.sort(coastBlocked, function(a, b) return a[1] < b[1] end)
  local merged = {}
  for _, r in ipairs(coastBlocked) do
    local last = merged[#merged]
    if last and r[1] <= last[2] + 1 then last[2] = math.max(last[2], r[2]) else merged[#merged + 1] = { r[1], r[2] } end
  end
  coastBlocked = merged
  for _, g in ipairs(coastObjects) do
    note("halangan presisi: %s | u %.1f - %.1f | v %.1f - %.1f | tinggi %.1f (koordinat blueprint, laut bawah)",
      g.name, g.u0, g.u1, g.v0, g.v1, g.top)
  end
end
local function blockedAt(a, b)
  for _, r in ipairs(coastBlocked) do
    if a < r[2] + 1 and r[1] - 1 < b then return r end
  end
  return nil
end
-- posisi u baru (titik tengah) untuk bangunan pantai, urut dari kiri; nil = tidak muat
local function repackCoast(list)
  table.sort(list, function(a, b) return a.u < b.u end)
  local cursor, newU, misfit = 1, {}, {}
  for _, b in ipairs(list) do
    local w = tonumber(b.w) or 2
    -- posisi dari blueprint dipertahankan; hanya digeser kalau menabrak halangan atau gedung sebelumnya
    local x = math.max(cursor, b.u - w / 2)
    local r = blockedAt(x, x + w)
    while r and x + w <= 599 do
      x = r[2] + 2
      r = blockedAt(x, x + w)
    end
    if x + w <= 599 then
      newU[b] = x + w / 2
      cursor = x + w + 1
    else
      misfit[#misfit + 1] = b.t
    end
  end
  local blockedLen, spans = 0, {}
  for _, r in ipairs(coastBlocked) do
    blockedLen = blockedLen + (r[2] - r[1])
    spans[#spans + 1] = ("u %d-%d"):format(r[1], r[2])
  end
  if #spans > 0 then note("halangan pantai (koordinat blueprint, laut bawah): %s", table.concat(spans, ", ")) end
  coastReport = ("Pantai: %d halangan (%d stud). %s"):format(#coastBlocked, blockedLen,
    #misfit == 0 and "Semua port/dock muat." or ("TIDAK MUAT: " .. table.concat(misfit, ", ")))
  return newU, misfit
end

-- MODEL CONTOH (template) sebuah jenis gedung. Game mencarinya di WORKSPACE (RoadPlacement.findBestTemplate), dikirim
-- server setelah RequestTemplate; PlacedDetail hanya berisi jenis yang sudah berdiri di server. Urutan: PlacedDetail,
-- workspace, lalu gedung sejenis milik siapa pun yang sudah berdiri (putarannya dibalik dulu). Datanya disimpan karena
-- model di workspace bisa hilang lagi. Yang tidak ketemu tidak dicari ulang selama TPL_RETRY (pencarian menahan loop).
K.tpl, K.tplMiss, K.TPL_WAIT, K.TPL_RETRY = {}, {}, 8, 30
function K.findTemplate(t)
  local folder = RS:FindFirstChild("PlacedDetail")
  local m = folder and folder:FindFirstChild(t)
  if m and m:IsA("Model") and m:FindFirstChildWhichIsA("BasePart", true) then return m, 0, "PlacedDetail" end
  for _, top in ipairs(workspace:GetChildren()) do
    if top ~= Placed and top ~= workspace.Terrain and top.Name ~= "BCBlueprintPreview" then
      local c = top.Name == t and top or top:FindFirstChild(t, true)
      if c and c:IsA("Model") and c:GetAttribute("PlacementId") == nil and c:FindFirstChildWhichIsA("BasePart", true) then
        return c, 0, "workspace"
      end
    end
  end
  for _, p in ipairs(Placed:GetChildren()) do
    if p:GetAttribute("RoadTemplateName") == t and p:IsA("Model") and p:GetAttribute("UnderConstruction") ~= true
      and p:GetAttribute("Destroyed") ~= true and p:FindFirstChildWhichIsA("BasePart", true) then
      return p, tonumber(p:GetAttribute("RoadRotationDegrees")) or 0, "gedung berdiri"
    end
  end
end
function K.template(t)
  if K.tpl[t] then return K.tpl[t] end
  if os.clock() - (K.tplMiss[t] or -math.huge) < K.TPL_RETRY then return nil end
  local m, r, src = K.findTemplate(t)
  if not m then
    local rem = RS:FindFirstChild("BuildTemplateInterestRemotes")
    rem = rem and rem:FindFirstChild("RequestTemplate")
    if rem then pcall(rem.FireServer, rem, t) end
    local t0, old = os.clock(), st.status
    st.status = "Loading model " .. t .. "..."
    while not m and os.clock() - t0 < K.TPL_WAIT and current() do
      task.wait(0.5)
      m, r, src = K.findTemplate(t)
    end
    st.status = old
  end
  if not m then
    K.tplMiss[t] = os.clock()
    note("model %s belum dikirim server, dicoba lagi %d detik lagi", t, K.TPL_RETRY)
    return nil
  end
  local undo = CFrame.Angles(0, -math.rad(r), 0)
  local ok, d = pcall(function()
    local cf, size = m:GetBoundingBox()
    return { pivot = undo * m:GetPivot().Rotation, bb = undo * cf.Rotation, size = size, ext = m:GetExtentsSize(), src = src }
  end)
  if not ok then K.tplMiss[t] = os.clock() note("model %s gagal dibaca: %s", t, tostring(d)) return nil end
  K.tpl[t] = d
  if src ~= "PlacedDetail" then note("model %s dari %s, ukuran %.1fx%.1f", t, src, d.size.X, d.size.Z) end
  return d
end

-- Desalination: game meminta titik ANCHOR (tapak 7x34 yang harus di dalam plot), model digeser -plotAnchorOffset dari situ.
-- Sudut dipilih supaya model menjulur ke arah laut, memperhitungkan putaran bawaan template.
local function anchorOf(b)
  local u, v = transform(math.floor(b.u + 0.5), 596.5)
  local su, sv = transform(math.floor(b.u + 0.5), 606.5)
  local sea = Vector3.new(su - u, 0, sv - v).Unit
  local c = Catalog.GetItemByTemplateName(b.t)
  local tpl = K.template(b.t)
  local base = tpl and tpl.pivot or CFrame.new()
  local best, bestDot = 0, -math.huge
  for _, r in ipairs({ 0, 90, 180, 270 }) do
    local dir = (CFrame.Angles(0, math.rad(r), 0) * base):VectorToWorldSpace(-c.plotAnchorOffset)
    local dot = plot.CFrame:VectorToObjectSpace(dir):Dot(sea)
    if dot > bestDot then best, bestDot = r, dot end
  end
  local w, d = 7, 34
  if math.abs(sea.Z) > 0.5 then w, d = 34, 7 end
  return u, v, w, d, best
end
-- Port & drydock: yang dikirim bukan titik tengah model, tapi titik di darat sejauh ini dari tepi laut. Diukur dari
-- port pemain lain yang sudah berdiri (30 Nov): badan modelnya sendiri cuma 0,5-1 stud di darat, jadi lahan di
-- belakangnya tetap boleh diisi gedung.
local PORT_INSET = { MediumPort = 25, SmallPort = 24.5, ["Shipyard Drydock"] = 13.5 }
-- rotasi port dari fungsi game sendiri (CoastSnap); nil = template belum termuat, jangan ditebak
local function portRotation(t, u, v)
  local c = Catalog.GetItemByTemplateName(t)
  local tpl = K.template(t)
  if not (c and tpl) then return nil end
  -- CoastSnap hanya memanggil GetPivot() pada model, jadi cukup diberi putaran dasarnya
  local ok, pos, rot = pcall(PlotUtil.CoastSnap, plot, toWorld(u, v), c.plotAnchorFootprint, { GetPivot = function() return tpl.pivot end })
  rot = ok and tonumber(rot) or nil
  if not rot then
    if not K.tplMiss["rot" .. t] then K.tplMiss["rot" .. t] = true note("CoastSnap %s gagal: %s", t, tostring(pos)) end
    return nil
  end
  -- pemeriksaan sendiri: badan model (arah -plotAnchorOffset) harus menjulur ke laut, jangan sampai terbalik
  local out = (CFrame.Angles(0, math.rad(rot), 0) * tpl.pivot):VectorToWorldSpace(-c.plotAnchorOffset)
  local s1, s2 = toWorld(transform(300, K.PLOT)), toWorld(transform(300, 0))
  local dot = out.Unit:Dot((s1 - s2).Unit)
  if not K.tplMiss["dir" .. t] then
    K.tplMiss["dir" .. t] = true
    note("%s rotasi %d, arah ke laut %.2f (1 = tepat)", t, rot, dot)
  end
  return dot > 0.9 and rot or nil
end

local items, roads, stageTotal, previewList = {}, {}, {}, {}
local function buildLists()
  items, roads, stageTotal, previewList = {}, {}, {}, {}
  K.defense, K.pockets = {}, {}
  local swap = math.floor((state.rot or 0) / 90) % 2 == 1   -- putar 90/270: lebar & dalam bertukar
  pcall(scanCoast)
  local coastal = {}
  for _, b in ipairs(bp.buildings) do
    if not b.pocket and b.v + (tonumber(b.d) or 0) / 2 > 600.5 then coastal[#coastal + 1] = b end
  end
  local isCoastal = {}
  for _, b in ipairs(coastal) do isCoastal[b] = true end
  local newU = repackCoast(coastal)
  note("%s", coastReport)
  for _, orig in ipairs(bp.buildings) do
    local b = orig
    local misfit = isCoastal[orig] and not newU[orig]   -- tidak muat di pantai: tidak dibangun
    if newU[orig] then b = setmetatable({ u = newU[orig] }, { __index = orig }) end
    local pu, pv = transform(b.u, b.v)
    local w, d = tonumber(b.w) or 2, tonumber(b.d) or 2
    if swap then w, d = d, w end
    if not misfit then
      previewList[#previewList + 1] = { u = pu, v = pv, w = w, d = d, phase = b.phase, pocket = b.pocket, t = b.t }
    end
    -- pertahanan: hanya kantong yang jenis gedungnya jelas. Kantong missile (t kosong) tidak disentuh.
    if b.stage == 13 then K.pockets[#K.pockets + 1] = { u = pu, v = pv, w = w, d = d } end
    if not misfit and b.stage == 13 and b.t ~= "" then
      K.defense[#K.defense + 1] = { t = b.t, u = pu, v = pv, w = w, d = d, r = transformRot(b.r), nextTry = 0 }
    end
    if not misfit and not b.pocket and b.t ~= "" and not K.SKIP_STAGES[b.stage] then
      local u, v = transform(b.u, b.v)
      local r = transformRot(b.r)
      local port = PORT_INSET[b.t]
      if port then u, v = transform(b.u, K.PLOT - port) end
      if b.t == "WaterDesalinationPlant" then u, v, w, d, r = anchorOf(b) end
      -- gedung pantai (sebagian di laut) digeser game saat ditempel ke pantai -> dicocokkan lebih longgar
      local coast = (tonumber(b.v) or 0) + (tonumber(b.d) or 0) / 2 > 600.5
      items[#items + 1] = { t = b.t, u = u, v = v, w = w, d = d, coast = coast and not port and b.t ~= "WaterDesalinationPlant", port = port ~= nil, r = r, stage = b.stage, tries = 0, nextTry = 0,
        steel = (function() local ok, s = pcall(Catalog.GetSteelCost, b.t) return ok and s or 0 end)() }
      stageTotal[b.stage] = (stageTotal[b.stage] or 0) + 1
    end
  end
  for _, rd in ipairs(bp.roads) do
    local u, v = transform(rd[1], rd[2])
    roads[#roads + 1] = { u = math.floor(u + 0.5), v = math.floor(v + 0.5) }
  end
  note("blueprint: %d gedung, %d ubin jalan, rotasi %d%s", #items, #roads, state.rot or 0, state.mirror and " + cermin" or "")
end
local function stageName(n)
  for _, s in ipairs(bp.stages or {}) do if s.stage == n then return s.name end end
  return "?"
end

-- ===== jalan: tarik per baris / kolom =====
local function missingRoads()
  local miss = {}
  for _, r in ipairs(roads) do
    if not roadHave[r.u .. ":" .. r.v] then miss[#miss + 1] = r end
  end
  return miss
end
-- kelompokkan ubin jadi tarikan lurus: baris mendatar dulu (minimal 3 ubin), sisanya kolom tegak
local function roadRuns(miss)
  local set, runs = {}, {}
  for _, r in ipairs(miss) do set[r.u .. ":" .. r.v] = r end
  local function take(r, du, dv)
    local run, u, v = {}, r.u, r.v
    while set[u .. ":" .. v] and #run < K.ROAD_MAX do
      run[#run + 1] = { u = u, v = v }
      u, v = u + du, v + dv
    end
    return run
  end
  table.sort(miss, function(a, b) if a.v ~= b.v then return a.v < b.v end return a.u < b.u end)
  for _, r in ipairs(miss) do
    if set[r.u .. ":" .. r.v] and not set[(r.u - 2) .. ":" .. r.v] then
      local run = take(r, 2, 0)
      if #run >= 3 then
        for _, c in ipairs(run) do set[c.u .. ":" .. c.v] = nil end
        runs[#runs + 1] = { cells = run, rot = 0 }
      end
    end
  end
  table.sort(miss, function(a, b) if a.u ~= b.u then return a.u < b.u end return a.v < b.v end)
  for _, r in ipairs(miss) do
    if set[r.u .. ":" .. r.v] and not set[r.u .. ":" .. (r.v - 2)] then
      local run = take(r, 0, 2)
      for _, c in ipairs(run) do set[c.u .. ":" .. c.v] = nil end
      runs[#runs + 1] = { cells = run, rot = 90 }
    end
  end
  return runs
end
-- ===== pratinjau: kotak transparan di tanah (hanya terlihat olehmu, tidak bisa diklik / ditabrak) =====
local PREVIEW_NAME = "BCBlueprintPreview"
local PHASE_COLOR = {
  steel = Color3.fromRGB(167, 123, 214), income = Color3.fromRGB(91, 141, 239),
  port = Color3.fromRGB(47, 181, 159), military = Color3.fromRGB(95, 196, 138),
}
-- warna per jenis gedung, sama persis dengan peta kota.html (KINDS di public/blueprint.js)
local TEMPLATE_HEX = {
  CoalPowerPlant = "6b6b6b", SteelMill = "a77bd6", Mine = "8d6e52", MediumRefinery = "c98a2e", Oilpump = "d4c25a",
  WaterDesalinationPlant = "3fa7d6", ["Skyline Tower"] = "5b8def", ["Slim Apartment Tower"] = "e0a458",
  ["RowHouseUS1.1"] = "b98d4e", House = "8f7550", MediumPort = "2e6c96", SmallPort = "4f8fbd",
  ["Shipyard Drydock"] = "24577a", LargeMilitaryFactory = "c4503a", ["Medium Military Warehouse"] = "9a5a3c",
  SmallMilitaryWarehouse = "b77a55", ["Military HQ"] = "7d2f22", ["City Hall"] = "d9b44a", Barracks = "a0806a",
  MilitaryCarStorage = "8a7060", ["Early Warning Radar"] = "f07ab0",
}
local function templateColor(t)
  local hex = TEMPLATE_HEX[t]
  return hex and Color3.fromHex(hex) or nil
end
local previewOn = false
local function clearPreview()
  local old = workspace:FindFirstChild(PREVIEW_NAME)
  if old then old:Destroy() end
end
local function previewPart(folder, cf, size, color, transparency)
  local p = Instance.new("Part")
  p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
  p.Material, p.Color, p.Transparency = Enum.Material.SmoothPlastic, color, transparency
  p.Size, p.CFrame = size, cf
  p.Parent = folder
end
local function showPreview()
  clearPreview()
  if not (plot and bp) then return end
  local folder = Instance.new("Folder")
  folder.Name = PREVIEW_NAME
  local n = 0
  for _, it in ipairs(previewList) do
    local color = it.pocket and Color3.fromRGB(229, 98, 77) or templateColor(it.t) or PHASE_COLOR[it.phase]
      or Color3.fromRGB(224, 164, 88)
    previewPart(folder, CFrame.new(toWorld(it.u, it.v) + Vector3.new(0, 0.35, 0)),
      Vector3.new(math.max(0.4, it.w - 0.3), 0.4, math.max(0.4, it.d - 0.3)), color, 0.45)
    n = n + 1
    if n % 400 == 0 then task.wait() end
  end
  -- halangan di pantai (leaderboard dll): kotak kuning
  local swap = math.floor((state.rot or 0) / 90) % 2 == 1
  for _, r in ipairs(coastBlocked) do
    local pu, pv = transform((r[1] + r[2]) / 2, (COAST_V0 + COAST_V1) / 2)
    local along, depth = math.max(2, r[2] - r[1]), COAST_V1 - COAST_V0
    previewPart(folder, CFrame.new(toWorld(pu, pv) + Vector3.new(0, 1.5, 0)),
      swap and Vector3.new(depth, 3, along) or Vector3.new(along, 3, depth), Color3.fromRGB(232, 212, 77), 0.5)
  end
  for _, run in ipairs(roadRuns(roads)) do
    local a, b = run.cells[1], run.cells[#run.cells]
    local len = #run.cells * 2
    local size = run.rot == 0 and Vector3.new(len, 0.2, 2) or Vector3.new(2, 0.2, len)
    previewPart(folder, CFrame.new(toWorld((a.u + b.u) / 2, (a.v + b.v) / 2) + Vector3.new(0, 0.2, 0)), size,
      Color3.fromRGB(60, 66, 72), 0.35)
  end
  folder.Parent = workspace
  note("pratinjau: %d gedung/kantong + jalan (rotasi %d%s)", #previewList, state.rot or 0, state.mirror and ", cermin" or "")
end

-- Jalan milikku yang TIDAK ada di blueprint tapi menimpa lahan gedung blueprint yang belum berdiri
-- (mis. blueprint diperbarui: jalan pantai di depan Desalination diputus) -> dihapus pakai DeleteSelection.
local lastRoadClean = 0
local function cleanBlockingRoads()
  if os.clock() - lastRoadClean < 20 then return 0 end
  lastRoadClean = os.clock()
  local wanted = {}
  for _, r in ipairs(roads) do wanted[r.u .. ":" .. r.v] = true end
  local victims = {}
  for key, model in pairs(roadHave) do
    if not wanted[key] and typeof(model) == "Instance" and model.Parent then
      local ru, rv = key:match("^(%-?%d+):(%-?%d+)$")
      ru, rv = tonumber(ru), tonumber(rv)
      for _, it in ipairs(items) do
        if not it.done and not it.port and math.abs(it.u - ru) < it.w / 2 + 1 and math.abs(it.v - rv) < it.d / 2 + 1 then
          victims[#victims + 1] = model
          break
        end
      end
    end
  end
  if #victims == 0 then return 0 end
  if #victims > 150 then note("TIDAK menghapus %d jalan: terlalu banyak, cek PUTAR/CERMIN", #victims) return 0 end
  local remote = Remotes:FindFirstChild("DeleteSelection")
  if not remote then return 0 end
  for i = 1, #victims, 64 do
    local chunk = {}
    for j = i, math.min(i + 63, #victims) do chunk[#chunk + 1] = victims[j] end
    pcall(remote.FireServer, remote, chunk)
    task.wait(0.3)
  end
  note("hapus %d ubin jalan di luar blueprint yang menimpa lahan gedung", #victims)
  return #victims
end

local roadTried = {}
local function sendRoads()
  local miss = missingRoads()
  if #miss == 0 then return 0, 0 end
  local runs, sent, now = roadRuns(miss), 0, os.clock()
  local cost = (Catalog.GetItemByTemplateName("Road") or {}).cost or 10
  local gui = lp.PlayerGui:FindFirstChild("BuildModeGui")
  for _, run in ipairs(runs) do
    if sent >= K.ROAD_RUNS or not (current() and running) then break end
    local key = run.cells[1].u .. ":" .. run.cells[1].v .. ":" .. run.rot
    local tr = roadTried[key] or { tries = 0, nextTry = 0 }
    if now >= tr.nextTry then
      local cells = {}
      for _, c in ipairs(run.cells) do cells[#cells + 1] = toWorld(c.u, c.v) end
      -- harga yang dikirim = harga SATUAN per ubin (sama dengan getCurrentPurchaseCost di game), bukan total
      pcall(PlaceRoad.FireServer, PlaceRoad, cells, run.rot, "Road", cost,
        gui and gui:GetAttribute("PlacementRequestId"))
      tr.tries = tr.tries + 1
      tr.nextTry = now + math.min(K.RETRY_MAX, K.RETRY_BASE * tr.tries)
      roadTried[key] = tr
      sent = sent + 1
      task.wait(K.ROAD_GAP)
    end
  end
  return #miss, sent
end

-- ===== gedung =====
-- urutan dalam tahap: air & listrik dulu, lalu Mine & Refinery, lalu gedung lain, hunian terakhir
local ORDER = { WaterDesalinationPlant = 1, Mine = 2, Oilpump = 3, SteelMill = 4, MediumRefinery = 5, CoalPowerPlant = 6 }
local function orderOf(t)
  if ORDER[t] then return ORDER[t] end
  local it = Catalog.GetItemByTemplateName(t)
  return (it and it.category == "Housing") and 9 or 7
end
local function countStanding(t)
  local n = 0
  for _, it in ipairs(items) do if it.t == t and it.done then n = n + 1 end end
  return n
end
local function totalOf(t)
  local n = 0
  for _, it in ipairs(items) do if it.t == t then n = n + 1 end end
  return n
end
-- ===== FASE 0: naik ke city level 5 dengan gedung SEMENTARA di lahan tahap akhir blueprint =====
-- Selama city level < 5: pembangkit & Water Tower dulu, lalu House sampai penghuni rumah 2.600 (syarat level 4),
-- lalu apartemen terbaik yang terbuka sampai 20.000 penduduk. Semua dipasang di lahan gedung blueprint tahap
-- >= TEMP_STAGE_MIN (dekat jalan blueprint, dirapatkan ke sisi lahan yang menghadap jalan).
-- Setelah level 5 dan penduduk dari gedung BLUEPRINT saja >= CLEAN_POP: semua gedung sementara dihapus.
local Avail = require(RS:WaitForChild("BuildAvailability"))
local P0 = {
  TEMP_STAGE_MIN = 10,
  HOUSE_TARGET = 2600,       -- penghuni rumah (syarat level 4 = 2.500)
  TARGET_POP = 20000,        -- syarat city level 5
  CLEAN_POP = 22000,         -- penduduk dari gedung blueprint sebelum gedung sementara dihapus
  POP_GROWTH = 1.2,          -- penduduk = kapasitas hunian x 1,2 (sama dengan blueprint)
  BATCH = 120,
  ENERGY_MARGIN = 40,
  GENERATORS = { "WindTurbine", "HauntedWindmill", "SolarPanel" },
  WATER = "Water Tower",
  PENDING = 90,              -- detik: gedung baru dianggap masih memakai jatah listrik
  MAX_GEN = 80,              -- pembangkit maksimal per putaran
}
local function stat(name)
  local ls = lp:FindFirstChild("leaderstats")
  local s = ls and ls:FindFirstChild(name)
  return s and tonumber(s.Value) or 0
end
local catCache = {}
local function cat(t)
  if catCache[t] == nil then catCache[t] = Catalog.GetItemByTemplateName(t) or false end
  return catCache[t] or nil
end
local function unlockedT(t)
  local it = cat(t)
  if not it or it.devOnly then return false end
  local ok, res = pcall(Avail.IsUnlocked, lp, it)
  return ok and res == true
end
local function ownCount(t)
  local n = 0
  for _, list in pairs(own[t] or {}) do n = n + #list end
  return n
end
local function canBuildT(t)
  if not unlockedT(t) then return false end
  local ok, lim = pcall(Catalog.GetPlacementLimit, cat(t), lp)
  return not (ok and lim) or ownCount(t) < lim
end
-- ukuran tapak dari placementFootprint atau model template game (diminta ke server kalau belum ada)
local footCache = {}
local function footprint(t)
  if footCache[t] then return footCache[t][1], footCache[t][2] end
  local it = cat(t)
  local fp = it and (it.placementFootprint or it.plotAnchorFootprint)
  if typeof(fp) == "Vector2" then
    footCache[t] = { math.ceil(fp.X), math.ceil(fp.Y) }
    return footCache[t][1], footCache[t][2]
  end
  local tpl = K.template(t)
  if not tpl then return nil end
  local size = tpl.ext
  footCache[t] = { math.max(1, math.floor(size.X + 0.7)), math.max(1, math.floor(size.Z + 0.7)) }
  return footCache[t][1], footCache[t][2]
end

-- sumber listrik & air milikku (dari gedung yang berdiri)
local function sources()
  local energy, water, global = {}, {}, false
  for t, grid in pairs(own) do
    local it = cat(t)
    if it then
      for _, list in pairs(grid) do
        for _, p in ipairs(list) do
          if (it.energySupply or 0) > 0 and it.energyRange then
            energy[#energy + 1] = { u = p.u, v = p.v, r = it.energyRange, ready = p.ready }
          end
          if it.waterGlobalSupply and p.ready then global = true end
          if (it.waterSupplyRange or 0) > 0 then
            water[#water + 1] = { u = p.u, v = p.v, r = it.waterSupplyRange, ready = p.ready }
          end
        end
      end
    end
  end
  return energy, water, global
end
-- jangkauan berbentuk kotak (range = setengah sisi), sisakan 5%
local function covered(list, u, v, needReady)
  for _, s in ipairs(list) do
    if (s.ready or not needReady) and math.abs(s.u - u) <= s.r * 0.95 and math.abs(s.v - v) <= s.r * 0.95 then return true end
  end
  return false
end

-- ===== lahan sementara =====
local lots, lotsKey = {}, nil
local function odd(x) return math.floor(x / 2) * 2 + 1 end
local function buildLots()
  local key = tostring(state.rot) .. tostring(state.mirror) .. #items
  if lotsKey == key then return end
  lotsKey, lots = key, {}
  local roadSet = {}
  for _, r in ipairs(roads) do roadSet[r.u .. ":" .. r.v] = true end
  local function roadAt(u, v) return roadSet[odd(u) .. ":" .. odd(v)] end
  for _, it in ipairs(items) do
    if it.stage >= P0.TEMP_STAGE_MIN and it.w and it.d and it.v + it.d / 2 <= 600 and it.v - it.d / 2 >= 0
      and it.u - it.w / 2 >= 0 and it.u + it.w / 2 <= 600 then
      local u0, u1, v0, v1 = it.u - it.w / 2, it.u + it.w / 2, it.v - it.d / 2, it.v + it.d / 2
      -- sisi lahan yang menghadap jalan (dicek 2 stud di luar tepi, di 3 titik)
      local side
      for _, s in ipairs({
        { "top", function(f) return u0 + it.w * f, v0 - 2 end }, { "bottom", function(f) return u0 + it.w * f, v1 + 2 end },
        { "left", function(f) return u0 - 2, v0 + it.d * f end }, { "right", function(f) return u1 + 2, v0 + it.d * f end },
      }) do
        for _, f in ipairs({ 0.15, 0.5, 0.85 }) do
          if not side and roadAt(s[2](f)) then side = s[1] end
        end
      end
      if side then lots[#lots + 1] = { u0 = u0, u1 = u1, v0 = v0, v1 = v1, side = side, item = it } end
    end
  end
  note("fase 0: %d lahan sementara (gedung tahap >= %d)", #lots, P0.TEMP_STAGE_MIN)
end
-- posisi (titik tengah) untuk tapak tw x td di dalam lahan, rapat ke sisi jalan, jarak 1 stud antar-gedung
local function lotPositions(lot, tw, td)
  local along = (lot.side == "top" or lot.side == "bottom") and (lot.u1 - lot.u0) or (lot.v1 - lot.v0)
  local depth = (lot.side == "top" or lot.side == "bottom") and (lot.v1 - lot.v0) or (lot.u1 - lot.u0)
  local a, b = tw, td                         -- a = sepanjang sisi jalan, b = ke dalam
  if lot.side == "left" or lot.side == "right" then a, b = td, tw end
  if a > along - 0.4 or b > depth - 0.4 then return {} end
  local out = {}
  local nA = math.floor((along + 1) / (a + 1))
  local nB = math.max(1, math.min(math.floor((depth + 1) / (b + 1)), math.floor(2 / (b + 1)) + 1))
  for i = 0, nA - 1 do
    for j = 0, nB - 1 do
      local s = 0.2 + i * (a + 1) + a / 2      -- jarak dari awal sisi
      local q = 0.2 + j * (b + 1) + b / 2      -- jarak dari tepi jalan ke dalam
      local u, v
      if lot.side == "top" then u, v = lot.u0 + s, lot.v0 + q
      elseif lot.side == "bottom" then u, v = lot.u0 + s, lot.v1 - q
      elseif lot.side == "left" then u, v = lot.u0 + q, lot.v0 + s
      else u, v = lot.u1 - q, lot.v0 + s end
      out[#out + 1] = { u = u, v = v }
    end
  end
  return out
end

local function houseResidents()
  local n = tonumber(lp:GetAttribute("HouseResidents")) or 0
  local planned = 0
  for t in pairs(own) do
    local it = cat(t)
    if it and it.category == "Housing" and it.subcategory == "Residential" then
      planned = planned + ownCount(t) * (it.effects and it.effects.population or 0)
    end
  end
  return math.max(n, planned)
end

-- ===== ANTREAN KETAT: tidak ada pekerjaan baru sebelum semua yang dikirim benar-benar berdiri =====
-- 2 percobaan pertama dikirim borongan; sisanya yang belum berdiri dikirim SATU PER SATU supaya alasan
-- penolakan server jelas milik gedung itu (jawaban borongan hanya memuat satu alasan untuk semuanya).
local Q = { jobs = {}, bad = {}, VERIFY = 6, SINGLES = 8, TEMP_TRIES = 5, response = nil }
local function jobKey(t, u, v) return ("%s@%.1f:%.1f"):format(t, u, v) end
Q.defDiag = {}
function Q.add(kind, t, u, v, r, tol, w, d)
  Q.jobs[#Q.jobs + 1] = { kind = kind, t = t, u = u, v = v, r = r or 0, w = w, d = d, tol = tol or K.MATCH, tries = 0, nextTry = 0 }
end
-- Tapak nyata di plot (lebar u, dalam v) untuk putaran r. Game memutar gedung di ATAS putaran bawaan template
-- (RoadPlacement: Angles(r) * template:GetPivot().Rotation), jadi r = 0 belum tentu menghasilkan tapak X x Z.
function Q.extents(t, r)
  local tpl = K.template(t)
  if not tpl then return nil end
  local base, size = tpl.bb, tpl.size
  local c = cat(t)
  if c and c.worldAlignedRotation then base = tpl.pivot:Inverse() * base end
  local rel = plot.CFrame.Rotation:Inverse() * CFrame.Angles(0, math.rad(r), 0) * base
  local x, y, z = rel.XVector, rel.YVector, rel.ZVector
  return math.abs(x.X) * size.X + math.abs(y.X) * size.Y + math.abs(z.X) * size.Z,
    math.abs(x.Z) * size.X + math.abs(y.Z) * size.Y + math.abs(z.Z) * size.Z
end
-- putaran yang tapaknya cocok dengan w x d blueprint; nil = template belum termuat atau ukuran tidak cocok
Q.fitSeen = {}
function Q.fitRot(t, w, d, r, tol)
  for _, add in ipairs({ 0, 180, 90, 270 }) do
    local try = (r + add) % 360
    local ok, ew, ed = pcall(Q.extents, t, try)
    if ok and ew and math.abs(ew - w) <= (tol or 1) and math.abs(ed - d) <= (tol or 1) then
      local key = t .. ":" .. r
      if add ~= 0 and not Q.fitSeen[key] then
        Q.fitSeen[key] = true
        note("putaran %s dikoreksi %d -> %d supaya tapaknya %.0fx%.0f", t, r, try, w, d)
      end
      return try
    end
  end
  local ok, ew, ed = pcall(Q.extents, t, r)
  if not Q.fitSeen[t] then
    Q.fitSeen[t] = true
    note("tapak %s tidak cocok: blueprint %.1fx%.1f, model %s", t, w, d,
      ok and ew and ("%.1fx%.1f"):format(ew, ed) or "belum termuat")
  end
  return nil
end
-- apa yang menempati lahan gedung blueprint ini? Dicatat ke log; gedung SEMENTARA yang tercatat dihapus, lainnya tidak.
function Q.blockers(j)
  if not (j.w and j.d) then return end
  local params = OverlapParams.new()
  params.FilterType = Enum.RaycastFilterType.Include
  params.FilterDescendantsInstances = { Placed }
  local okE, ew, ed = pcall(Q.extents, j.t, j.r)
  local ok, parts = pcall(workspace.GetPartBoundsInBox, workspace, CFrame.new(toWorld(j.u, j.v)) * plot.CFrame.Rotation,
    Vector3.new((okE and ew or j.w) - 0.25, 120, (okE and ed or j.d) - 0.25), params)
  local seen, names, victims = {}, {}, {}
  for _, part in ipairs(ok and parts or {}) do
    local m = part
    while m and m.Parent ~= Placed do m = m.Parent end
    if m and not seen[m] then
      seen[m] = true
      local t = tostring(m:GetAttribute("RoadTemplateName"))
      local mu, mv = toLocal(Vector3.new(tonumber(m:GetAttribute("RoadGridX")) or 0, 0, tonumber(m:GetAttribute("RoadGridZ")) or 0))
      local mine, isTemp = m:GetAttribute("PlacementOwnerUserId") == lp.UserId, false
      for _, rec in pairs(state.temp) do
        if rec.t == t and math.abs(rec.u - mu) < 0.6 and math.abs(rec.v - mv) < 0.6 then isTemp = true end
      end
      if mine and isTemp then victims[#victims + 1] = m end
      if #names < 6 then names[#names + 1] = ("%s@%.1f,%.1f%s"):format(t, mu, mv, mine and (isTemp and " (sementara)" or "") or " (bukan milikmu)") end
    end
  end
  note("penghalang %s (%.1f,%.1f) r%d tapak %s: %s", j.t, j.u, j.v, j.r, okE and ew and ("%.1fx%.1f"):format(ew, ed) or "?",
    #names > 0 and table.concat(names, ", ") or "tidak ada model di lahan itu")
  local remote = Remotes:FindFirstChild("DeleteSelection")
  if #victims > 0 and #victims <= 40 and remote then
    note("hapus %d gedung sementara yang menghalangi", #victims)
    pcall(remote.FireServer, remote, victims)
  end
end
function Q.count(kind)
  local n = 0
  for _, j in ipairs(Q.jobs) do if j.kind == kind then n = n + 1 end end
  return n
end
-- kirim lalu tunggu jawaban RoadPlaced (maks 3 detik)
function Q.send(list)
  Q.response = nil
  local entries = {}
  for _, j in ipairs(list) do
    entries[#entries + 1] = { t = j.t, p = toWorld(j.u, j.v), r = j.r }
    j.tries = j.tries + 1
    -- dicatat SEBELUM dikirim: kalau putus di tengah jalan, gedung sementara ini tetap bisa dihapus nanti
    if j.kind == "temp" and Q.placedTemp then Q.placedTemp(j) end
  end
  if Q.saveNow then Q.saveNow() end
  if not pcall(PlaceBatch.FireServer, PlaceBatch, entries) then return end
  local t0 = os.clock()
  while not Q.response and os.clock() - t0 < 3 do task.wait(0.05) end
  local res = Q.response
  for _, j in ipairs(list) do
    j.nextTry = os.clock() + Q.VERIFY
    j.reason = res and ((res.reason ~= "" and res.reason) or (res.ok == false and "ditolak tanpa alasan") or j.reason)
      or "server tidak menjawab"
  end
  if res and res.reason ~= "" then
    if #list > 1 then note("server: %s", res.reason)
    elseif list[1].tries <= 2 then note("server: %s (%s %.1f,%.1f percobaan %d)", res.reason, list[1].t, list[1].u, list[1].v, list[1].tries) end
  end
end
-- satu langkah; true = antrean bersih (boleh lanjut)
function Q.step()
  local keep = {}
  for _, j in ipairs(Q.jobs) do
    if not standing(j.t, j.u, j.v, j.tol) then
      local why = tostring(j.reason or ""):lower()
      -- gedung SEMENTARA yang posisinya mustahil: tandai buruk, nanti dicari posisi lain (jumlahnya tetap dikejar)
      local hopeless = why:find("occupied") or why:find("outside your plot") or why:find("road") or why:find("unlock this land")
      if j.kind == "temp" and j.tries >= Q.TEMP_TRIES and os.clock() >= j.nextTry and hopeless then
        Q.bad[jobKey(j.t, j.u, j.v)] = true
        note("posisi sementara %s (%.0f,%.0f) diganti: %s", j.t, j.u, j.v, tostring(j.reason))
      elseif j.kind == "def" and j.tries >= Q.TEMP_TRIES and os.clock() >= j.nextTry then
        -- pertahanan = pekerjaan terakhir: dilepas dari antrean supaya jenis lain tetap jalan, dicoba lagi nanti
        if j.item then j.item.nextTry = os.clock() + K.DEF_RECHECK end
        note("pertahanan %s (%.1f,%.1f) ditunda: %s", j.t, j.u, j.v, tostring(j.reason))
      elseif j.tries >= 3 and (why:find("need %d") or why:find("worker") or why:find("energy") or why:find("water") or why:find("steel")
        or why:find("money") or why:find("city level")) then
        -- bukan posisinya yang salah, tapi PRASYARAT-nya. Dikembalikan ke daftar (bukan dilewati): prasyarat dikerjakan
        -- dulu, lalu gedung ini dikirim lagi. Kalau ditahan di antrean, house yang memberi pekerja ikut macet.
        note("prasyarat kurang untuk %s: %s", j.t, tostring(j.reason))
      else
        keep[#keep + 1] = j
      end
    elseif j.kind == "temp" then
      Q.placedTemp(j)
    end
  end
  Q.jobs = keep
  if #keep == 0 then return true end
  local batch, singles = {}, {}
  for _, j in ipairs(keep) do
    if os.clock() >= j.nextTry then
      if j.tries < 2 and #batch < K.BATCH then batch[#batch + 1] = j
      elseif j.tries >= 2 and #singles < Q.SINGLES then singles[#singles + 1] = j end
    end
  end
  for i = 1, #batch, K.SEND_LIMIT do
    if not (current() and running) then return false end
    local chunk = {}
    for k = i, math.min(i + K.SEND_LIMIT - 1, #batch) do chunk[#chunk + 1] = batch[k] end
    Q.send(chunk)
  end
  for _, j in ipairs(singles) do
    if not (current() and running) then return false end
    -- pertahanan yang ditolak: coba titik calon berikutnya (lihat Q.defSpots)
    if j.kind == "def" and j.cands and #j.cands > 1 and j.tries >= 2 then
      local c = j.cands[(j.tries - 1) % #j.cands + 1]
      j.u, j.v = c.u, c.v
    end
    Q.send({ j })
    if j.tries == 3 or j.tries % 10 == 0 then
      note("BELUM BERDIRI %s (%.1f,%.1f) percobaan %d: %s", j.t, j.u, j.v, j.tries, tostring(j.reason or "diterima server, model belum muncul"))
      if j.kind ~= "temp" and tostring(j.reason):lower():find("occupied") and (j.kind == "bp" or not Q.defDiag[j.t]) then
        if j.kind == "def" then Q.defDiag[j.t] = true end   -- cukup satu contoh per jenis di log
        pcall(Q.blockers, j)
      end
    end
  end
  -- yang paling lama macet dipindah ke belakang supaya semua kebagian giliran
  table.sort(Q.jobs, function(a, b) return a.tries < b.tries end)
  return false
end
function Q.summary()
  if #Q.jobs == 0 then return "" end
  local reasons = {}
  for _, j in ipairs(Q.jobs) do
    local k = j.t .. ": " .. tostring(j.reason or "menunggu berdiri")
    reasons[k] = (reasons[k] or 0) + 1
  end
  local best, n = "", 0
  for k, c in pairs(reasons) do if c > n then best, n = k, c end end
  return ("Antrean %d belum berdiri (%dx %s)"):format(#Q.jobs, n, best)
end

-- ===== gedung sementara: dicatat ke file supaya HANYA itu yang dihapus nanti =====
state.temp = type(state.temp) == "table" and state.temp or {}
local tempDirty = false
function Q.placedTemp(j)
  state.temp[jobKey(j.t, j.u, j.v)] = { t = j.t, u = j.u, v = j.v }
  tempDirty = true
end

function Q.saveNow() if tempDirty then tempDirty = false saveState() end end

-- snap game: pusat tapak ganjil di .5, genap di bilangan bulat (dari pojok plot)
local function snapAxis(x, size, fixed)
  local off = fixed or ((math.floor(size + 0.5) % 2 == 1) and 0.5 or 0)
  return math.floor(x - off + 0.5) + off
end
-- tapak bertumpuk dengan gedung milikku / antrean? (ukuran diambil dari katalog / model)
local function sizeOf(t, r)
  local w, d = footprint(t)
  w, d = w or 2, d or 2
  if math.floor((tonumber(r) or 0) / 90 + 0.5) % 2 == 1 then w, d = d, w end
  return w, d
end
-- ukuran PERSIS (tanpa pembulatan ke atas) untuk cek kantong: sizeOf membulatkan 1,78 -> 2 dan 19,8 -> 20, sehingga
-- kantong yang pas dikira terisi
Q.exactCache = {}
function Q.exact(t, r)
  local rot = math.floor((tonumber(r) or 0) / 90 + 0.5) * 90 % 360
  local key = t .. ":" .. rot
  local e = Q.exactCache[key]
  if not e then
    local ok, w, d = pcall(Q.extents, t, rot)
    if not (ok and w) then return sizeOf(t, r) end
    e = { w, d }
    Q.exactCache[key] = e
  end
  return e[1], e[2]
end
local function rectFree(u, v, w, d, tol)
  local measure = tol and Q.exact or sizeOf
  tol = tol or 0.05
  for _, grid in pairs(own) do
    for cx = math.floor((u - 24) / 8), math.floor((u + 24) / 8) do
      for cz = math.floor((v - 24) / 8), math.floor((v + 24) / 8) do
        for _, p in ipairs(grid[cx .. ":" .. cz] or {}) do
          local pw, pd = measure(p.t, p.rot)
          -- port & drydock: plotAnchorFootprint (48 stud) bukan tapak nyata, badannya cuma 0,5-1 stud di darat
          if PORT_INSET[p.t] then pw, pd = -w - 1, -d - 1 end
          if math.abs(p.u - u) < (w + pw) / 2 - tol and math.abs(p.v - v) < (d + pd) / 2 - tol then return false end
        end
      end
    end
  end
  for _, j in ipairs(Q.jobs) do
    local pw, pd = measure(j.t, j.r)
    if math.abs(j.u - u) < (w + pw) / 2 - tol and math.abs(j.v - v) < (d + pd) / 2 - tol then return false end
  end
  return true
end
-- posisi kosong untuk t di sebuah lahan: dirapatkan ke sisi jalan, di-snap, per POSISI (lahan terisi sebagian tetap dipakai)
local function freePositions(lot, t)
  local tw, td = footprint(t)
  if not tw then return {} end
  local c = cat(t)
  local fixed = c and typeof(c.gridOffset) == "Vector2" and c.gridOffset or nil
  local out = {}
  for _, pos in ipairs(lotPositions(lot, tw, td)) do
    local u, v = snapAxis(pos.u, tw, fixed and fixed.X), snapAxis(pos.v, td, fixed and fixed.Y)
    if u - tw / 2 >= lot.u0 - 0.6 and u + tw / 2 <= lot.u1 + 0.6 and v - td / 2 >= lot.v0 - 0.6 and v + td / 2 <= lot.v1 + 0.6
      and not Q.bad[jobKey(t, u, v)] and rectFree(u, v, tw, td) then
      out[#out + 1] = { u = u, v = v }
    end
  end
  return out
end

-- pasang sampai `count` layanan di posisi kosong terdekat ke (u,v)
local function placeService(t, u, v, count, anywhere)
  local c = cat(t)
  if not (c and canBuildT(t) and footprint(t)) then return 0 end
  local okL, lim = pcall(Catalog.GetPlacementLimit, c, lp)
  if okL and lim then
    local queued = 0
    for _, j in ipairs(Q.jobs) do if j.t == t then queued = queued + 1 end end
    count = math.min(count, lim - ownCount(t) - queued)
  end
  local sorted = {}
  for _, lot in ipairs(lots) do
    sorted[#sorted + 1] = { lot = lot, d = ((lot.u0 + lot.u1) / 2 - u) ^ 2 + ((lot.v0 + lot.v1) / 2 - v) ^ 2 }
  end
  table.sort(sorted, function(a, b) return a.d < b.d end)
  local n, range = 0, c.energyRange or c.waterSupplyRange or math.huge
  for _, s in ipairs(sorted) do
    if n >= count then break end
    -- di luar jangkauan tidak ada gunanya untuk titik (u,v) ini
    if not anywhere and math.sqrt(s.d) > range * 0.95 then break end
    for _, pos in ipairs(freePositions(s.lot, t)) do
      if n < count then
        Q.add("temp", t, pos.u, pos.v, 0)
        n = n + 1
      end
    end
  end
  if n > 0 then note("sementara: %d x %s dekat (%.0f, %.0f)", n, t, u, v) end
  return n
end
local function generatorsFor(u, v, needEnergy, anywhere)
  local total = 0
  for _, g in ipairs(P0.GENERATORS) do
    if needEnergy <= 0 then break end
    -- malam: panel surya tidak menghasilkan listrik, menambahnya percuma
    local night = cat(g) and cat(g).solarEnergy and game:GetService("Lighting"):GetAttribute("IsNight") == true
    if not night and canBuildT(g) then
      local supply = math.max(1, cat(g).energySupply or 1)
      local n = placeService(g, u, v, math.min(P0.MAX_GEN, math.ceil(needEnergy / supply)), anywhere)
      needEnergy, total = needEnergy - n * supply, total + n
    end
  end
  return total
end

-- calon hunian sementara, terbaik dulu
local function housingList(subcat, byEnergy)
  local list = {}
  for _, it in pairs(Catalog.Items) do
    if type(it) == "table" and it.category == "Housing" and it.subcategory == subcat and not it.devOnly
      and not it.hiddenFromBuildMenu and canBuildT(it.templateName) then
      local pop = it.effects and it.effects.population or 0
      if pop > 0 then
        list[#list + 1] = { t = it.templateName, pop = pop, score = byEnergy and pop / math.max(1, it.energyDemand or 1) or pop }
      end
    end
  end
  table.sort(list, function(a, b) if a.score ~= b.score then return a.score > b.score end return a.pop > b.pop end)
  return list
end

-- satu putaran Fase 0 (hanya dipanggil saat antrean bersih)
local function phase0()
  buildLots()
  local houseRes = houseResidents()
  local wantHouse = houseRes < P0.HOUSE_TARGET
  local energy, water, globalWater = sources()
  local energyLeft = stat("EnergyAvailable") - P0.ENERGY_MARGIN
  -- jatah listrik 4 Medium Refinery pertama (pembuka CPP) jangan dihabiskan hunian sementara
  energyLeft = energyLeft - 220 * math.max(0, K.REFINERY_BEFORE_CPP - countStanding("MediumRefinery"))
  -- warga belum terlayani: hitung jumlah Water Tower yang benar-benar kurang (200 warga per tower)
  local unsupported = tonumber(lp:GetAttribute("UnsupportedCitizens")) or 0
  if unsupported > 0 and lots[1] then
    local per = math.max(1, (cat(P0.WATER) and cat(P0.WATER).effects or {}).citizenSupport or 200)
    if placeService(P0.WATER, 300, 300, math.min(20, math.ceil(unsupported / per))) > 0 then return "Water Tower untuk warga" end
  end
  local cands = wantHouse and housingList("Residential", false) or {}
  if not wantHouse then cands = housingList("Apartments", true) end
  for i, c in ipairs(cands) do
    if i > 6 then break end
    local it = cat(c.t)
    local demand, placed, need = it.energyDemand or 0, 0, nil
    local budget = demand > 0 and math.floor(energyLeft / demand) or P0.BATCH
    if wantHouse then budget = math.min(budget, math.ceil((P0.HOUSE_TARGET - houseRes) / c.pop)) end
    local anyFree
    for _, lot in ipairs(lots) do
      if placed >= math.min(P0.BATCH, budget) and anyFree then break end
      for _, pos in ipairs(freePositions(lot, c.t)) do
        anyFree = anyFree or pos
        local needW = it.waterRequired and not globalWater and not covered(water, pos.u, pos.v, true)
        local needE = demand > 0 and not covered(energy, pos.u, pos.v, true)
        if needW or needE then
          need = need or { w = needW, e = needE, u = pos.u, v = pos.v }
        elseif placed < math.min(P0.BATCH, budget) then
          Q.add("temp", c.t, pos.u, pos.v, 0)
          placed = placed + 1
        end
      end
    end
    if placed > 0 then return ("%s x%d"):format(c.t, placed) end
    if anyFree then
      local p = need or anyFree
      local waterSoon = need and need.w and covered(water, p.u, p.v, false)
      local energySoon = need and need.e and covered(energy, p.u, p.v, false)
      if waterSoon or energySoon then return "menunggu air/listrik selesai dibangun" end
      local n = 0
      if need and need.w then n = n + placeService(P0.WATER, p.u, p.v, 1) end
      if demand > 0 and ((need and need.e) or budget <= 0) then
        n = n + generatorsFor(p.u, p.v, math.max(demand * 40 - math.max(0, energyLeft), demand))
      end
      if n > 0 then return ("menyiapkan air/listrik (%d)"):format(n) end
    end
  end
  return "tidak ada posisi/hunian yang bisa dipasang sekarang"
end

-- air & listrik (jangkauan DAN kapasitas) untuk gedung blueprint yang akan dikirim; true = harus menunggu dulu
local function prepareBlueprint(list)
  buildLots()
  local energy, water, globalWater = sources()
  local demand = 0
  for _, it in ipairs(list) do
    local c = cat(it.t)
    local needW = c and c.waterRequired and not globalWater and not covered(water, it.u, it.v, true)
    local needE = c and (c.energyDemand or 0) > 0 and not covered(energy, it.u, it.v, true)
    demand = demand + (c and c.energyDemand or 0)
    if needW and covered(water, it.u, it.v, false) or needE and covered(energy, it.u, it.v, false) then
      return true, "menunggu air/listrik selesai dibangun untuk " .. it.t
    end
    if needW or needE then
      local n = 0
      if needW then n = n + placeService(P0.WATER, it.u, it.v, 1) end
      if needE then n = n + generatorsFor(it.u, it.v, math.max(20, c.energyDemand)) end
      if n > 0 then return true, "menyiapkan air/listrik untuk " .. it.t end
      return true, ("%s (%.0f,%.0f) belum terjangkau %s dan tidak ada lahan sementara di dekatnya"):format(it.t, it.u, it.v,
        needW and "air" or "listrik")
    end
  end
  -- kapasitas: kirim hanya sebanyak listrik yang ada; yang tidak kebagian menunggu (tidak dilewati)
  local left, fit = stat("EnergyAvailable"), {}
  for _, it in ipairs(list) do
    local c = cat(it.t)
    local need = c and c.energyDemand or 0
    if need <= 0 or need <= left then fit[#fit + 1] = it left = left - need end
  end
  if #fit == #list then return false end
  if #fit > 0 then
    for i = #list, 1, -1 do list[i] = fit[i] end
    return false
  end
  local lack, building = (cat(list[1].t).energyDemand or 0) + P0.ENERGY_MARGIN - stat("EnergyAvailable"), 0
  for _, g in ipairs(P0.GENERATORS) do
    for _, l in pairs(own[g] or {}) do for _, p in ipairs(l) do
      if not p.ready then building = building + (cat(g).energySupply or 0) end
    end end
  end
  -- "terpakai" game dibatasi kapasitas: gedung yang belum kebagian listrik langsung menyedot pembangkit baru. Jadi
  -- kekurangan = kebutuhan SEMUA gedungku - kapasitas, bukan cuma selisih ke gedung berikutnya.
  local need, steelUse = 0, 0
  for t, grid in pairs(own) do
    local okD, per = pcall(Catalog.GetEnergyDemand, t, 0)
    need = need + ownCount(t) * (okD and tonumber(per) or 0)
    if t == "SteelMill" then
      for _, l in pairs(grid) do for _, p in ipairs(l) do
        local okS, up = pcall(Catalog.GetSteelUpgradeState, p.model:GetAttribute("SteelUpgradeLevel"))
        steelUse = steelUse + (okS and up.outputPerMinute or 100)
      end end
    end
  end
  lack = math.max(lack, need + (cat(list[1].t).energyDemand or 0) + P0.ENERGY_MARGIN - stat("EnergyCapacity"))
  local cpp, fueled = 0, 0
  for _, l in pairs(own.CoalPowerPlant or {}) do for _, p in ipairs(l) do
    cpp = cpp + 1
    if p.model:GetAttribute("CoalFuelAvailable") == true then fueled = fueled + 1 end
  end end
  if os.clock() - (Q.energyNote or -99) > 20 then
    Q.energyNote = os.clock()
    note("listrik: tersedia %d, kapasitas %d, terpakai %d | CPP %d (%d berbahan bakar) | Solar %d, Wind %d | malam %s | kebutuhan semua gedung %d, kurang %d, sedang dibangun %d | coal Steelworks %d/menit", stat("EnergyAvailable"),
      stat("EnergyCapacity"), stat("EnergyUsed"), cpp, fueled, ownCount("SolarPanel"), ownCount("WindTurbine"),
      tostring(game:GetService("Lighting"):GetAttribute("IsNight")), need, lack, building, steelUse)
  end
  if stat("CityLevel") < 5 and lack > building and generatorsFor(list[1].u, list[1].v, lack - building, true) > 0 then
    return true, "menambah listrik untuk " .. list[1].t, true
  end
  return true, ("%s menunggu listrik (kurang %d)"):format(list[1].t, math.max(0, lack)), true
end

local function blueprintPop()
  local n = 0
  for _, it in ipairs(items) do
    if it.done then
      local c = cat(it.t)
      n = n + (c and c.effects and c.effects.population or 0) * P0.POP_GROWTH
    end
  end
  return n
end
-- hapus HANYA gedung yang tercatat dipasang Fase 0 (posisi + jenis sama). Gedung lain milikmu tidak disentuh.
local lastClean = 0
local function cleanupTemp()
  if os.clock() - lastClean < 30 then return end
  lastClean = os.clock()
  local victims = {}
  for key, rec in pairs(state.temp) do
    local found
    for _, list in pairs(own[rec.t] or {}) do
      for _, p in ipairs(list) do
        if not p.matched and math.abs(p.u - rec.u) < 0.6 and math.abs(p.v - rec.v) < 0.6 then found = p end
      end
    end
    if found then victims[#victims + 1] = found.model else state.temp[key] = nil tempDirty = true end
  end
  local remote = Remotes:FindFirstChild("DeleteSelection")
  if #victims == 0 or not remote then return end
  for i = 1, #victims, 64 do
    local chunk = {}
    for k = i, math.min(i + 63, #victims) do chunk[#chunk + 1] = victims[k] end
    pcall(remote.FireServer, remote, chunk)
    task.wait(0.3)
  end
  note("hapus %d gedung sementara (penduduk blueprint %d)", #victims, blueprintPop())
end

-- upgrade Mine sampai maks begitu selesai dibangun (Oil Pump tidak punya upgrade di game)
local upgradeAt = {}
local function upgradeMines()
  local remotes = RS:FindFirstChild("MineRemotes")
  local remote = remotes and remotes:FindFirstChild("UpgradeMine")
  local total, maxed, sent = 0, 0, 0
  for _, list in pairs(own.Mine or {}) do
    for _, p in ipairs(list) do
      total = total + 1
      local lvl = tonumber(p.model:GetAttribute("MineUpgradeLevel")) or 0
      local max = tonumber(p.model:GetAttribute("MineMaxUpgradeLevel")) or 5
      if lvl >= max then maxed = maxed + 1
      elseif remote and p.ready and os.clock() - (upgradeAt[p.model] or -99) > 3 then
        upgradeAt[p.model] = os.clock()
        pcall(remote.FireServer, remote, p.model)
        sent = sent + 1
      end
    end
  end
  if sent > 0 then note("upgrade Mine: %d permintaan, %d/%d sudah maks", sent, maxed, total) end
  return maxed, total
end
-- gedung sementara dari versi sebelum ada catatan: diakui SEKALI, hanya jenis Fase 0 di lahan sementara
local function adoptTemp()
  if state.adopted then return end
  state.adopted = true
  buildLots()
  local n = 0
  for t, grid in pairs(own) do
    local c = cat(t)
    if t == "SolarPanel" or t == "Water Tower" or t == "WindTurbine" or t == "HauntedWindmill"
      or (c and c.category == "Housing" and c.subcategory == "Residential") then
      for _, list in pairs(grid) do
        for _, p in ipairs(list) do
          if not p.matched then
            for _, lot in ipairs(lots) do
              if p.u > lot.u0 and p.u < lot.u1 and p.v > lot.v0 and p.v < lot.v1 then
                Q.placedTemp({ t = t, u = p.u, v = p.v })
                n = n + 1
                break
              end
            end
          end
        end
      end
    end
  end
  tempDirty = true
  note("gedung sementara lama yang diakui: %d", n)
end

function Q.ownedModels()
  local n = 0
  for _, m in ipairs(Placed:GetChildren()) do
    if m:GetAttribute("PlacementOwnerUserId") == lp.UserId then n = n + 1 end
  end
  return n
end
-- Titik calon untuk satu kantong. Kantong di blueprint menempel persis ke jalan / gedung, sedangkan game membulatkan
-- posisi ke grid, jadi titik terdekat bisa menembus jalan (S-300: 278,28 -> 278,5 = 0,22 masuk jalan). Dipilih titik grid
-- terdekat yang tidak menembus apa pun melebihi kelonggaran game (0,25 / 2).
Q.DEF_TOL = 0.1255        -- batas game 0,125 + sedikit untuk galat angka pecahan (ada kantong tepat di batas)
function Q.roadClear(u, v, w, d)
  for x = math.floor(u - w / 2 - 1), math.ceil(u + w / 2 + 1) do
    for z = math.floor(v - d / 2 - 1), math.ceil(v + d / 2 + 1) do
      if roadHave[x .. ":" .. z] and math.abs(x - u) < w / 2 + 1 - Q.DEF_TOL and math.abs(z - v) < d / 2 + 1 - Q.DEF_TOL then
        return false
      end
    end
  end
  return true
end
function Q.defSpots(it)
  local list, out = {}, {}
  for du = -1, 1 do
    for dv = -1, 1 do list[#list + 1] = { u = it.su + du, v = it.sv + dv } end
  end
  table.sort(list, function(a, b)
    local da, db = (a.u - it.u) ^ 2 + (a.v - it.v) ^ 2, (b.u - it.u) ^ 2 + (b.v - it.v) ^ 2
    if math.abs(da - db) > 1e-6 then return da < db end
    if a.u ~= b.u then return a.u < b.u end
    return a.v < b.v
  end)
  for _, c in ipairs(list) do
    if math.abs(c.u - it.u) <= 1.25 and math.abs(c.v - it.v) <= 1.25 and Q.roadClear(c.u, c.v, it.w, it.d)
      and rectFree(c.u, c.v, it.w, it.d, Q.DEF_TOL) then
      out[#out + 1] = c
      if #out >= 4 then break end
    end
  end
  return out
end
-- MEMBERI TEMPAT untuk S-500 & Aquila (tetap di kantongnya, di antara apartemen). Celahnya 2 stud tapi game membulatkan
-- titiknya ke .5, jadi tepinya masuk 0,13 ke apartemen. Caranya, dari yang paling ringan:
--   1. geser SATU apartemen 1 stud ke celah sebelahnya (RelocateBuilding, sama dengan tool Move)
--   2. hapus Water Tower (bukan bagian blueprint, sisa Fase 0) yang menempati kantong
-- Gedung lain tidak pernah dihapus. Satu tindakan sekali jalan dan hasilnya diperiksa dulu sebelum lanjut.
Q.room = { op = nil, fails = 0, off = nil, moved = 0, deleted = 0 }
function Q.overlaps(u, v, w, d, skip)
  local out = {}
  for _, g in pairs(own) do
    for cx = math.floor((u - 24) / 8), math.floor((u + 24) / 8) do
      for cz = math.floor((v - 24) / 8), math.floor((v + 24) / 8) do
        for _, p in ipairs(g[cx .. ":" .. cz] or {}) do
          if p ~= skip then
            local pw, pd = Q.exact(p.t, p.rot)
            if PORT_INSET[p.t] then pw, pd = -w - 1, -d - 1 end
            if math.abs(p.u - u) < (w + pw) / 2 - Q.DEF_TOL and math.abs(p.v - v) < (d + pd) / 2 - Q.DEF_TOL then
              out[#out + 1] = { p = p, w = pw, d = pd }
            end
          end
        end
      end
    end
  end
  return out
end
-- apartemen harus tetap dekat jalan (batas game 4 stud dari tepi, disisakan)
function Q.nearRoad(u, v, w, d)
  for x = math.floor(u - w / 2 - 3), math.ceil(u + w / 2 + 3) do
    for z = math.floor(v - d / 2 - 3), math.ceil(v + d / 2 + 3) do
      if roadHave[x .. ":" .. z] then return true end
    end
  end
  return false
end
-- posisi baru untuk satu apartemen supaya tidak menyentuh (tu,tv,tw,td); nil = tidak ada
function Q.shiftFor(b, tu, tv, tw, td)
  local p, best = b.p, nil
  local home
  for _, it in ipairs(items) do
    if it.t == p.t and math.abs(it.u - p.u) <= K.MATCH and math.abs(it.v - p.v) <= K.MATCH then home = it break end
  end
  if not home then return nil end
  for _, s in ipairs({ { 0, 1 }, { 0, -1 }, { 1, 0 }, { -1, 0 } }) do
    local u, v = p.u + s[1], p.v + s[2]
    local clear = math.abs(u - tu) >= (b.w + tw) / 2 - Q.DEF_TOL or math.abs(v - tv) >= (b.d + td) / 2 - Q.DEF_TOL
    -- maksimal 1 stud dari posisi blueprint, supaya tetap dihitung bagian blueprint
    if clear and math.abs(u - home.u) <= 1.01 and math.abs(v - home.v) <= 1.01 and Q.roadClear(u, v, b.w, b.d)
      and Q.nearRoad(u, v, b.w, b.d) and #Q.overlaps(u, v, b.w, b.d, p) == 0 then
      local cost = 10
      for _, k in ipairs(K.pockets) do
        if math.abs(k.u - u) < (k.w + b.w) / 2 - Q.DEF_TOL and math.abs(k.v - v) < (k.d + b.d) / 2 - Q.DEF_TOL then cost = cost + 100 end
      end
      if not best or cost < best.cost then best = { u = u, v = v, cost = cost } end
    end
  end
  return best
end
-- rencana termurah untuk satu kantong
function Q.roomPlan(it)
  local best
  for du = -1, 1 do
    for dv = -1, 1 do
      local u, v = it.su + du, it.sv + dv
      if math.abs(u - it.u) <= 1.25 and math.abs(v - it.v) <= 1.25 and Q.roadClear(u, v, it.w, it.d) then
        local cost, acts, ok = math.abs(u - it.u) + math.abs(v - it.v), {}, true
        for _, b in ipairs(Q.overlaps(u, v, it.w, it.d)) do
          if b.p.t == "Water Tower" then
            cost = cost + 1000
            table.insert(acts, 1, { kind = "hapus", p = b.p })
          else
            local s = b.p.t == "Slim Apartment Tower" and Q.shiftFor(b, u, v, it.w, it.d) or nil
            if not s then ok = false break end
            cost = cost + s.cost
            acts[#acts + 1] = { kind = "geser", p = b.p, u = s.u, v = s.v }
          end
        end
        if ok and #acts > 0 and (not best or cost < best.cost) then best = { cost = cost, acts = acts } end
      end
    end
  end
  return best
end
-- periksa tindakan terakhir; true = boleh melakukan tindakan baru
function Q.roomReady()
  local op = Q.room.op
  if not op then return true end
  local done
  if op.kind == "hapus" then done = op.model.Parent ~= Placed
  else
    local gx, gz = tonumber(op.model:GetAttribute("RoadGridX")), tonumber(op.model:GetAttribute("RoadGridZ"))
    if gx and gz then
      local u, v = toLocal(Vector3.new(gx, 0, gz))
      done = math.abs(u - op.u) < 0.1 and math.abs(v - op.v) < 0.1
      if not done and (math.abs(u - op.u0) > 0.1 or math.abs(v - op.v0) > 0.1) then
        Q.room.off = ("apartemen pindah ke titik yang salah (%.1f,%.1f), diminta (%.1f,%.1f)"):format(u, v, op.u, op.v)
        note("geser dihentikan: %s", Q.room.off)
        Q.room.op = nil
        return false
      end
    end
  end
  if done then
    Q.room.fails, Q.room.op = 0, nil
    if op.kind == "hapus" then Q.room.deleted = Q.room.deleted + 1 else Q.room.moved = Q.room.moved + 1 end
    return true
  end
  if os.clock() - op.at < 8 then return false end
  Q.room.op = nil
  Q.room.fails = Q.room.fails + 1
  op.item.nextTry = os.clock() + K.DEF_RECHECK
  note("%s %s untuk %s tidak berhasil%s", op.kind, op.p.t, op.item.t, Q.response and Q.response.reason ~= "" and (": " .. Q.response.reason) or "")
  if Q.room.fails >= 3 then
    Q.room.off = "3 kali berturut-turut ditolak server"
    note("geser dihentikan: %s", Q.room.off)
  end
  return false
end
-- true = sedang mengerjakan tindakan (tunggu putaran berikutnya)
function Q.makeRoom(it)
  if Q.room.off then return false end
  if Q.room.op then return true end
  if lp:GetAttribute("PvpEnabled") == true then
    Q.room.why = "matikan PVP dulu supaya apartemen bisa digeser"
    return false
  end
  local plan = Q.roomPlan(it)
  if not plan then
    it.nextTry = os.clock() + K.DEF_RECHECK
    local list = {}
    for _, b in ipairs(Q.overlaps(it.su, it.sv, it.w, it.d)) do list[#list + 1] = ("%s@%.1f,%.1f"):format(b.p.t, b.p.u, b.p.v) end
    if not it.told then it.told = true note("%s (%.1f,%.1f) tidak bisa diberi tempat tanpa menghapus: %s", it.t, it.su, it.sv, table.concat(list, ", ")) end
    return false
  end
  local a = plan.acts[1]
  local remote = Remotes:FindFirstChild(a.kind == "hapus" and "DeleteSelection" or "RelocateBuilding")
  if not remote then Q.room.off = "remote Move / Delete tidak ada" note("geser dihentikan: %s", Q.room.off) return false end
  if a.kind == "hapus" and (tonumber(lp:GetAttribute("UnsupportedCitizens")) or 0) > 0 then
    Q.room.why = "Water Tower tidak dihapus: ada warga yang belum terlayani"
    return false
  end
  Q.response = nil
  Q.room.op = { kind = a.kind, p = a.p, model = a.p.model, u = a.u, v = a.v, u0 = a.p.u, v0 = a.p.v, at = os.clock(), item = it }
  if a.kind == "hapus" then
    note("hapus Water Tower (%.1f,%.1f) dari kantong %s", a.p.u, a.p.v, it.t)
    pcall(remote.FireServer, remote, { a.p.model })
  else
    local w = toWorld(a.u, a.v)
    local y = a.p.pivot and a.p.pivot.Y or w.Y
    note("geser %s (%.1f,%.1f) -> (%.1f,%.1f) untuk %s", a.p.t, a.p.u, a.p.v, a.u, a.v, it.t)
    pcall(remote.FireServer, remote, a.p.model, Vector3.new(w.X, y, w.Z), tonumber(a.p.rot) or 0)
  end
  return true
end
-- PERTAHANAN YANG SALAH TITIK (mis. kantongnya dipindah di blueprint baru, atau dipasang manual di tempat lain):
-- dipindah dulu ke kantong kosong sejenis (RelocateBuilding); kalau server tidak memindahkannya, dihapus lalu dipasang
-- ulang oleh alur biasa. Hanya kalau masih ada kantong sejenis yang kosong DAN amunisi + uang untuk memasang ulang ada,
-- jadi tambahan milik user di luar blueprint tidak disentuh. Satu per satu, hasilnya diperiksa.
Q.fix = { op = nil, moveFails = 0, deleted = 0, off = nil, why = nil, WAIT = 8, MAX_DELETE = 40 }
function Q.fixPair()
  for _, it in ipairs(K.defense) do
    local c = not it.done and cat(it.t) or nil
    local dep = c and c.deploymentStock
    if c and unlockedT(it.t) and os.clock() >= (it.fixAt or 0) and stat("Money") >= (c.cost or 0)
      and (not dep or (tonumber(lp:GetAttribute(dep.totalAttribute)) or 0) >= dep.amount) then
      for _, list in pairs(own[it.t] or {}) do
        for _, p in ipairs(list) do
          -- p.matched = sudah dihitung sebagai gedung blueprint (mis. 4 radar tahap 12), bukan salah titik
          local atPocket = not p.ready or p.matched
          for _, k in ipairs(K.defense) do
            if k.t == it.t and math.abs(k.u - p.u) <= 1.3 and math.abs(k.v - p.v) <= 1.3 then atPocket = true break end
          end
          if not atPocket then
            local spot = Q.defSpots(it)[1]
            if not spot and Q.roadClear(it.su, it.sv, it.w, it.d) and #Q.overlaps(it.su, it.sv, it.w, it.d, p) == 0 then
              spot = { u = it.su, v = it.sv }      -- kantongnya hanya terhalang gedung yang salah titik itu sendiri
            end
            if spot then return it, p, spot end
          end
        end
      end
    end
  end
end
function Q.fixDelete(op)
  if Q.fix.deleted >= Q.fix.MAX_DELETE then
    Q.fix.off = "sudah menghapus " .. Q.fix.deleted .. ", berhenti supaya aman"
    note("%s", Q.fix.off)
    Q.fix.op = nil
    return
  end
  local remote = Remotes:FindFirstChild("DeleteSelection")
  if not remote then Q.fix.off = "remote Delete tidak ada" Q.fix.op = nil return end
  note("hapus %s (%.1f,%.1f), dipasang ulang di (%.1f,%.1f)", op.t, op.u0, op.v0, op.u, op.v)
  op.kind, op.at = "hapus", os.clock()
  pcall(remote.FireServer, remote, { op.model })
end
-- true = sedang memindah / menghapus, jangan kirim yang lain dulu
function Q.fixStep()
  Q.fix.why = nil
  if Q.fix.off then return false end
  local op = Q.fix.op
  if not op then
    local it, p, spot = Q.fixPair()
    if not it then return false end
    if lp:GetAttribute("PvpEnabled") == true then
      Q.fix.why = "matikan PVP: " .. it.t .. " perlu dipindah"
      return false
    end
    op = { kind = "pindah", it = it, t = it.t, model = p.model, u = spot.u, v = spot.v, u0 = p.u, v0 = p.v, at = os.clock() }
    Q.fix.op = op
    local remote = Remotes:FindFirstChild("RelocateBuilding")
    if not remote or Q.fix.moveFails >= 2 then Q.fixDelete(op) return true end   -- Move terbukti tidak jalan di server ini
    local w = toWorld(op.u, op.v)
    local rot = Q.fitRot(it.t, it.w, it.d, it.r, math.min(1, math.abs(it.w - it.d) / 2 + 0.1)) or it.r
    note("pindah %s (%.1f,%.1f) -> (%.1f,%.1f)", op.t, op.u0, op.v0, op.u, op.v)
    Q.response = nil
    pcall(remote.FireServer, remote, op.model, Vector3.new(w.X, p.pivot and p.pivot.Y or w.Y, w.Z), rot)
    return true
  end
  local gone = op.model.Parent ~= Placed
  if op.kind == "pindah" and not gone then
    local gx, gz = tonumber(op.model:GetAttribute("RoadGridX")), tonumber(op.model:GetAttribute("RoadGridZ"))
    local u, v = op.u0, op.v0
    if gx and gz then u, v = toLocal(Vector3.new(gx, 0, gz)) end
    if math.abs(u - op.u) <= 0.6 and math.abs(v - op.v) <= 0.6 then
      note("%s berhasil dipindah", op.t)
      Q.fix.moveFails, Q.fix.op = 0, nil
      return false
    end
    if os.clock() - op.at < Q.fix.WAIT then return true end
    Q.fix.moveFails = Q.fix.moveFails + 1
    note("%s tidak bisa dipindah%s", op.t, Q.response and Q.response.reason ~= "" and (": " .. Q.response.reason) or " (server diam)")
    Q.fixDelete(op)
    return Q.fix.op ~= nil
  end
  if gone then
    -- dihapus, atau server memindah dengan model baru: putaran berikutnya dicek ulang dari gedung yang berdiri
    if op.kind == "hapus" then Q.fix.deleted = Q.fix.deleted + 1 end
    Q.fix.op = nil
    return false
  end
  if os.clock() - op.at < Q.fix.WAIT then return true end
  note("%s (%.1f,%.1f) tidak bisa dihapus, dilewati", op.t, op.u0, op.v0)
  op.it.fixAt = os.clock() + K.DEF_RECHECK
  Q.fix.op = nil
  return false
end
-- PERTAHANAN (tahap 13): dipanggil hanya setelah tahap 1-12 berdiri semua. Syarat per gedung dari game (RoadPlacement):
-- atribut player deploymentStock.totalAttribute >= amount. true = semua sudah terisi.
function Q.defenseTick()
  for _, it in ipairs(K.defense) do
    it.su, it.sv = snapAxis(it.u, it.w), snapAxis(it.v, it.d)
    it.done = standing(it.t, it.u, it.v, 1.3) and true or standing(it.t, it.su, it.sv, 0.9)
  end
  if #Q.jobs > 0 then
    local clear = Q.step()
    if not clear then st.status = "Pertahanan: " .. Q.summary() return false end
  end
  if Q.fixStep() then
    st.status = ("Defence: %s %s to its pocket..."):format(Q.fix.op and Q.fix.op.kind or "pindah", Q.fix.op and Q.fix.op.t or "")
    return false
  end
  local stock, used, wait, sent, left, filled = {}, {}, {}, 0, 0, 0
  Q.roomReady()
  Q.room.why = nil
  for _, it in ipairs(K.defense) do
    if not it.done then
      local c = cat(it.t)
      local dep = c and c.deploymentStock
      local spots = Q.defSpots(it)
      local dep0 = c and c.deploymentStock
      if #spots == 0 and K.MAKE_ROOM[it.t] and c and unlockedT(it.t) and os.clock() >= it.nextTry
        and (not dep0 or (tonumber(lp:GetAttribute(dep0.totalAttribute)) or 0) >= dep0.amount) and Q.roomReady() then
        Q.makeRoom(it)
      end
      if #spots == 0 and not it.told then
        it.told = true
        local names = {}
        for _, b in ipairs(Q.overlaps(it.su, it.sv, it.w, it.d)) do
          names[#names + 1] = ("%s@%.1f,%.1f %.2fx%.2f"):format(b.p.t, b.p.u, b.p.v, b.w, b.d)
        end
        note("kantong %s (%.1f,%.1f) terisi: %s%s", it.t, it.su, it.sv, #names > 0 and table.concat(names, ", ") or "-",
          Q.roadClear(it.su, it.sv, it.w, it.d) and "" or " + jalan")
      end
      if #spots == 0 then
        filled = filled + 1          -- sudah ditempati gedung lain (mis. dipasang user sendiri)
      else
        left = left + 1
        local why
        if not c or not unlockedT(it.t) then
          why = "terkunci"
        else
          local okL, lim = pcall(Catalog.GetPlacementLimit, c, lp)
          if okL and lim and ownCount(it.t) + (used[it.t] or 0) >= lim then why = "batas " .. lim end
        end
        if not why and dep then
          local a = dep.totalAttribute
          if stock[a] == nil then stock[a] = tonumber(lp:GetAttribute(a)) or 0 end
          if stock[a] < dep.amount then why = "kurang amunisi" end
        end
        if not why and stat("Money") < (c.cost or 0) then why = "kurang uang" end
        if why then
          local key = it.t .. " " .. why
          wait[key] = (wait[key] or 0) + 1
        elseif os.clock() >= it.nextTry and sent < K.SEND_LIMIT then
          if dep then stock[dep.totalAttribute] = stock[dep.totalAttribute] - dep.amount end
          used[it.t] = (used[it.t] or 0) + 1
          local tol = math.min(1, math.abs(it.w - it.d) / 2 + 0.1)
          Q.add("def", it.t, spots[1].u, spots[1].v, Q.fitRot(it.t, it.w, it.d, it.r, tol) or it.r, 0.9, it.w, it.d)
          Q.jobs[#Q.jobs].item, Q.jobs[#Q.jobs].cands = it, spots
          sent = sent + 1
        end
      end
    end
  end
  local lines = {}
  for k, n in pairs(wait) do lines[#lines + 1] = ("%dx %s"):format(n, k) end
  table.sort(lines)
  local info = table.concat(lines, ", ")
  if info ~= Q.defInfo and os.clock() - (Q.defInfoAt or -math.huge) > 120 then
    Q.defInfo, Q.defInfoAt = info, os.clock()
    note("pertahanan: sisa %d, ditempati lain %d, menunggu: %s", left, filled, info ~= "" and info or "-")
  end
  if sent > 0 then
    note("pertahanan: kirim %d", sent)
    Q.step()
  end
  st.status = ("Defence: %d left%s"):format(left, info ~= "" and (" | waiting for " .. info) or "")
  if Q.fix.why or Q.fix.off then st.status = st.status .. " | " .. (Q.fix.why or Q.fix.off) end
  if Q.room.op then st.status = "Making room for S-500 / Aquila... " .. st.status
  elseif Q.room.why or Q.room.off then st.status = st.status .. " | " .. (Q.room.why or Q.room.off) end
  -- kantong S-500 / Aquila yang masih menunggu geseran belum boleh dianggap selesai
  local pendingRoom = false
  for _, it in ipairs(K.defense) do if K.MAKE_ROOM[it.t] and not it.done and not Q.room.off then pendingRoom = true end end
  return left == 0 and not pendingRoom and not Q.fix.why
end
-- BUNTU PEKERJA / LISTRIK: tahap blueprint dihitung pas (tahap 9 cuma sisa 10 pekerja), jadi gedung yang didahulukan user
-- (mis. Large Military Factory, 25 pekerja) bisa membuat gedung terakhir tahap itu menunggu selamanya, karena hunian
-- berikutnya ada di tahap setelahnya. Solusi: ambil hunian (pekerja) atau CPP (listrik) dari tahap berikutnya, secukupnya.
Q.UNBLOCK_GAP = 45            -- detik: beri waktu penghuni / pembangkit yang baru dipasang mulai terhitung
function Q.unblock(kind, stage, lack)
  if os.clock() - (Q.unblockAt or -math.huge) < Q.UNBLOCK_GAP then return {} end
  local cand = {}
  for _, it in ipairs(items) do
    local c = cat(it.t)
    local gives = c and (kind == "pekerja" and c.category == "Housing" and c.effects and c.effects.population
      or kind == "listrik" and it.t == "CoalPowerPlant" and c.energySupply) or 0
    if not it.done and it.stage >= stage and gives > 0 and unlockedT(it.t) then cand[#cand + 1] = { it = it, gives = gives } end
  end
  table.sort(cand, function(a, b)
    if a.it.stage ~= b.it.stage then return a.it.stage < b.it.stage end
    return a.gives > b.gives
  end)
  local out, got, steelLeft, energyLeft = {}, 0, steelStock, stat("EnergyAvailable")
  local energy, water, globalWater = sources()
  for _, x in ipairs(cand) do
    if got >= lack or #out >= K.SEND_LIMIT then break end
    local c = cat(x.it.t)
    local e = c.energyDemand or 0
    local reach = (e == 0 or covered(energy, x.it.u, x.it.v, true))
      and (not c.waterRequired or globalWater or covered(water, x.it.u, x.it.v, true))
    if reach and x.it.steel <= steelLeft and e <= energyLeft then
      out[#out + 1], got = x.it, got + x.gives
      steelLeft, energyLeft = steelLeft - x.it.steel, energyLeft - e
    end
  end
  if #out > 0 then
    Q.unblockAt = os.clock()
    for _, it in ipairs(out) do
      Q.add("bp", it.t, it.u, it.v, Q.fitRot(it.t, it.w, it.d, it.r) or it.r, nil, it.w, it.d)
    end
    note("kurang %s %d: ambil %d gedung dari tahap berikutnya (%s)", kind, lack, #out, out[1].t)
  end
  return out
end
local function tick()
  readOwn()
  local doneAll, totalAll, stageDone = 0, 0, {}
  for _, it in ipairs(items) do
    it.done = standing(it.t, it.u, it.v, it.coast and K.COAST_MATCH or nil)
    totalAll = totalAll + 1
    if it.done then doneAll = doneAll + 1 stageDone[it.stage] = (stageDone[it.stage] or 0) + 1 end
  end
  adoptTemp()
  local mineMax, mineTotal = upgradeMines()
  local level = stat("CityLevel")
  if level >= 5 and blueprintPop() >= P0.CLEAN_POP then pcall(cleanupTemp) end
  pcall(cleanBlockingRoads)
  local roadMiss, roadSent = sendRoads()
  local stage
  for n = 1, 20 do
    if stageTotal[n] and (stageDone[n] or 0) < stageTotal[n] then stage = n break end
  end
  st.stats = ("%d%% done.  Roads %d/%d,  buildings %d/%d,  steel %d"):format(
    math.floor((doneAll + #roads - roadMiss) / math.max(1, totalAll + #roads) * 100), #roads - roadMiss, #roads, doneAll,
    totalAll, steelStock)
  st.stats = st.stats .. ("\nCity level %d,  people %d,  housing %d/%d%s"):format(level, stat("Population"), houseResidents(),
    P0.HOUSE_TARGET, stage and ("\nTahap %d %s: %d/%d"):format(stage, stageName(stage), stageDone[stage] or 0, stageTotal[stage]) or "")
  -- pengaman lanjut otomatis: jumlah model milikku yang terakhir terlihat
  local known = Q.ownedModels()
  if math.abs(known - (state.known or 0)) >= 50 then state.known = known saveState() end
  if not stage and roadMiss == 0 then
    if not Q.defenseTick() then return end
    state.auto = false
    saveState()
    st.status, running = "Blueprint selesai. Kantong missile tinggal kamu isi sendiri.", false
    return
  end
  if roadMiss > 0 then
    st.status = ("Roads first: %d tiles missing (%d drags sent)"):format(roadMiss, roadSent)
    return
  end
  -- 1. ANTREAN: yang sudah dikirim harus berdiri semua dulu
  local clear = Q.step()
  if tempDirty then tempDirty = false saveState() end
  if not clear then st.status = Q.summary() return end
  if not stage then return end
  -- 2. BLUEPRINT: hanya kelompok urutan terendah yang belum lengkap (kelompok berikutnya menunggu)
  local minesMax = countStanding("Mine") >= totalOf("Mine") and mineTotal > 0 and mineMax >= mineTotal
  local gate = minesMax
    and countStanding("MediumRefinery") >= math.min(K.REFINERY_BEFORE_CPP, totalOf("MediumRefinery"))
  local cppEarly = {}
  if minesMax then
    local goal = gate and math.ceil(totalOf("CoalPowerPlant") * K.CPP_EARLY) or K.CPP_STARTER
    local byStage, want = {}, goal - countStanding("CoalPowerPlant")
    for _, it in ipairs(items) do
      if it.t == "CoalPowerPlant" and not it.done and it.stage <= K.CPP_STAGE_MAX then byStage[#byStage + 1] = it end
    end
    table.sort(byStage, function(a, b) return a.stage < b.stage end)
    for i = 1, math.min(want, #byStage) do cppEarly[byStage[i]] = true end
  end
  -- gedung pilihan user yang didahulukan: hanya yang jumlahnya belum terpenuhi
  -- dan yang lahannya sudah terjangkau listrik (kalau tidak, seluruh antrean tahap ikut menunggu dia)
  local early, energyList = {}, (sources())
  for t, e in pairs(K.EARLY) do
    local want = stat("Population") >= e.pop and e.n - countStanding(t) or 0
    for _, it in ipairs(items) do
      if want > 0 and it.t == t and not it.done
        and ((cat(t) and cat(t).energyDemand or 0) == 0 or covered(energyList, it.u, it.v, true)) then early[it] = true want = want - 1 end
    end
  end
  local firstCpp = countStanding("CoalPowerPlant") == 0
  local group, groupOrder, locked, noSteel, heldCpp, coastal = {}, nil, 0, 0, 0, 0
  local heldRef = 0
  local steelLeft, workersLeft, noWorker = steelStock, stat("WorkersAvailable"), 0
  local workerLack, stuck, stuckModel = math.huge, nil, nil
  local sorted = {}
  for _, it in ipairs(items) do
    local pull = not gate and (it.t == "Mine" or it.t == "Oilpump" or it.t == "SteelMill" or it.t == "MediumRefinery")
    if not it.done and (it.stage == stage or pull or cppEarly[it] or early[it]) then sorted[#sorted + 1] = it end
  end
  local function order(it)
    if early[it] then return 0.5 end
    return (it.t == "CoalPowerPlant" and (firstCpp or gate or cppEarly[it])) and 0 or orderOf(it.t)
  end
  table.sort(sorted, function(a, b)
    if order(a) ~= order(b) then return order(a) < order(b) end
    return a.stage < b.stage
  end)
  for _, it in ipairs(sorted) do
    local c = cat(it.t)
    if it.port and not it.portRot and unlockedT(it.t) then
      it.portRot = portRotation(it.t, it.u, it.v)
      if it.portRot then it.r = it.portRot end
    end
    if it.port and not it.portRot and unlockedT(it.t) then
      coastal = coastal + 1
      stuckModel = it.t
    elseif not unlockedT(it.t) then locked = locked + 1
    elseif it.t == "CoalPowerPlant" and not gate and not cppEarly[it] and not (firstCpp and #group == 0) then heldCpp = heldCpp + 1
    elseif it.t == "MediumRefinery" and countStanding("CoalPowerPlant") < math.min(K.CPP_STARTER, totalOf("CoalPowerPlant")) then heldRef = heldRef + 1
    elseif it.steel > steelLeft then noSteel = noSteel + 1
    elseif (c and c.workersRequired or 0) > workersLeft then
      noWorker = noWorker + 1
      if c.workersRequired - workersLeft < workerLack then workerLack, stuck = c.workersRequired - workersLeft, it end
    elseif (groupOrder == nil or order(it) == groupOrder) and #group < K.BATCH then
      groupOrder, steelLeft = order(it), steelLeft - it.steel
      workersLeft = workersLeft - (c and c.workersRequired or 0)
      group[#group + 1] = it
    end
  end
  local info = ("%s%s%s%s%s%s"):format(heldRef > 0 and (" | %d Refinery tunggu 3 CPP (Mine maks %d/%d)"):format(heldRef, mineMax, mineTotal) or "", noWorker > 0 and (" | %d tunggu pekerja"):format(noWorker) or "", locked > 0 and (" | %d terkunci"):format(locked) or "", noSteel > 0 and (" | %d tunggu steel"):format(noSteel) or "",
    heldCpp > 0 and (" | %d CPP tunggu Mine+Refinery"):format(heldCpp) or "", coastal > 0 and (" | %d port/dock menunggu template termuat"):format(coastal) or "")
  if #group > 0 then
    local wait, why, short = prepareBlueprint(group)
    if not wait then
      for _, it in ipairs(group) do
        local r = it.r
        if not it.port and it.t ~= "WaterDesalinationPlant" then r = Q.fitRot(it.t, it.w, it.d, it.r) or it.r end
        Q.add("bp", it.t, it.u, it.v, r, it.coast and K.COAST_MATCH or nil, it.w, it.d)
      end
      note("tahap %d: kirim %d (%s)%s", stage, #group, group[1].t, info)
      Q.step()
      st.status = ("Building stage %d: %s x%d%s"):format(stage, group[1].t, #group, info)
      return
    end
    st.status = tostring(why) .. info
    if short and level >= 5 then
      local need = math.max(1, (cat(group[1].t).energyDemand or 0) - stat("EnergyAvailable"))
      if #Q.unblock("listrik", stage, need) > 0 then Q.step() return end
    end
    if Q.count("temp") > 0 then Q.step() return end
    if short then return end   -- listrik kurang: jangan tambah hunian sementara yang malah memakan listrik
  end
  -- 3. FASE 0: penduduk & city level (syarat untuk yang terkunci / butuh pekerja)
  if level < 5 then
    local text = phase0()
    st.status = ("Preparing: %s%s"):format(text, info)
    if #Q.jobs > 0 then note("fase 0: %s", text) Q.step() end
  elseif #group == 0 then
    st.status = "Waiting" .. info .. (stuckModel and (" (" .. stuckModel .. ")") or "")
    if stuck then
      st.status = ("%s needs %d workers, %d short%s"):format(stuck.t, cat(stuck.t).workersRequired, workerLack, info)
      if #Q.unblock("pekerja", stage, workerLack) > 0 then Q.step()
      -- hunian berikutnya tidak terjangkau listriknya karena kapasitas habis: tambah CPP dulu
      elseif stat("EnergyAvailable") < 30 and #Q.unblock("listrik", stage, 30) > 0 then Q.step() end
    end
  end
end

-- ===== lahan: beli semua chunk dulu (LandChunkRemotes.PurchaseChunk, sama dengan tombol beli lahan) =====
-- InvokeServer bisa menunggu selamanya, jadi diberi batas waktu.
local Chunks = require(RS:WaitForChild("LandChunks"))
local function invokeTimeout(remote, timeout, ...)
  local args, done, ok, res = { ... }, false, false, nil
  task.spawn(function()
    ok, res = pcall(remote.InvokeServer, remote, table.unpack(args))
    done = true
  end)
  local t0 = os.clock()
  while not done and os.clock() - t0 < timeout do task.wait(0.1) end
  if not done then return false, "tidak dijawab server" end
  return ok, res
end
local function unlockedCount() return Chunks.GetUnlockedCount(Chunks.GetPlayerMask(lp, plot)) end
local function buyChunks()
  local remotes = RS:FindFirstChild("LandChunkRemotes")
  local buy = remotes and remotes:FindFirstChild("PurchaseChunk")
  if not buy then return end
  for _ = 1, Chunks.ChunkCount do
    local mask, bought = Chunks.GetPlayerMask(lp, plot), false
    for x = 1, Chunks.GridSize do
      for z = 1, Chunks.GridSize do
        if current() and running and not Chunks.IsUnlocked(mask, x, z) and Chunks.HasUnlockedNeighbor(mask, x, z) then
          st.status = ("Buying land (%d,%d)..."):format(x, z)
          local ok, res = invokeTimeout(buy, 8, x, z)
          note("beli lahan (%d,%d): %s", x, z, ok and (type(res) == "table" and tostring(res.message or res.ok) or tostring(res))
            or tostring(res))
          bought = true
          task.wait(1)
          mask = Chunks.GetPlayerMask(lp, plot)
        end
      end
    end
    if not bought then break end
  end
  note("lahan terbuka: %d/%d", unlockedCount(), Chunks.ChunkCount)
end

-- plot, rotasi (deteksi laut kalau belum dipilih), daftar kerja, pratinjau
local function prepare(redetect, skipPreview)
  plot = plot or PlotUtil.GetOwnedPlot(lp.UserId)
  if not plot then st.status = "Your land was not found." return false end
  half = plot.Size * 0.5
  if redetect or not state.rot then
    local side, n = seaSide()
    state.rot = side and side.rot or 0
    saveState()
    note("laut terdeteksi di sisi %s (%d titik air) -> rotasi %d", side and side.name or "?", n, state.rot)
  end
  if bp then
    buildLists()
    if previewOn and not skipPreview then showPreview() end
  end
  return true
end

local function runLoop()
  if not prepare(false, true) then running = false return end
  buyChunks()
  local lastBuy = os.clock()
  while current() and running do
    -- lahan belum terbuka semua (pembelian gagal / server sibuk): coba beli lagi tiap 30 detik
    if os.clock() - lastBuy > 30 and unlockedCount() < Chunks.ChunkCount then
      lastBuy = os.clock()
      pcall(buyChunks)
    end
    local ok, err = pcall(tick)
    if not ok then note("error: %s", tostring(err)) end
    task.wait(K.TICK)
  end
  if st.status:find("Building") or st.status:find("Waiting") then st.status = "Stopped." end
end

-- jawaban server: RoadPlaced(template, jumlah, ..., requestId, berhasil, alasan). Alasan TETAP dibaca walau berhasil,
-- karena kiriman borongan yang terpasang sebagian dijawab berhasil + "Placed 30 of 43: ...".
pcall(function()
  local placed = Remotes:FindFirstChild("RoadPlaced")
  if placed then
    table.insert(conns, placed.OnClientEvent:Connect(function(template, count, _, _, ok, reason)
      Q.response = { t = template, n = tonumber(count) or 0, ok = ok, reason = type(reason) == "string" and reason or "" }
    end))
  end
end)
-- peringatan dari game
pcall(function()
  local pg = lp:WaitForChild("PlayerGui", 5)
  local w = pg and pg:FindFirstChild("BuildModeGui") and pg.BuildModeGui:FindFirstChild("PlacementWarning", true)
  if w and w:IsA("TextLabel") then
    table.insert(conns, w:GetPropertyChangedSignal("Text"):Connect(function()
      if w.Text ~= "" then st.warn, st.warnAt = w.Text, os.clock() end
    end))
  end
end)

local UI = UI.at
-- ===== panel =====
local busyPrep = false
-- change the orientation, then redraw the preview (not while building)
local function reorient(fn)
  if not current() or running or busyPrep then return end
  busyPrep = true
  task.spawn(function()
    fn()
    saveState()
    pcall(prepare, false)
    st.status = ("Turned %d degrees, sea on the %s side%s. %s"):format(state.rot or 0,
      SIDES[math.floor((state.rot or 0) / 90) % 4 + 1].name, state.mirror and ", mirrored" or "", coastReport)
    busyPrep = false
  end)
end
-- anti-AFK: Roblox kicks after 20 minutes without input
table.insert(conns, lp.Idled:Connect(function()
  pcall(function()
    local vu = game:GetService("VirtualUser")
    vu:CaptureController()
    vu:ClickButton2(Vector2.new())
  end)
end))
local win
win = UI.window({ name = "BCBlueprintBuild", title = "Automatic Building", order = 60, x = 0.01, y = 0.1, w = 440, h = 620, conns = conns, current = current,
  keyFile = "bc_key_building.txt",
  sub = function() return running and "Building your city" or bp and "Ready to build" or "Blueprint file is missing" end,
  closed = function() if Q.stopAll then Q.stopAll() end end,
  tick = function()
    if G.BC_LIGHT and previewOn then previewOn = false clearPreview() end   -- nothing is drawn in light mode
    if os.clock() - (st.warnAt or 0) > 15 then st.warn = "" end   -- old messages should not stay
  end })
do
  local free = function() return not running and not busyPrep and "plain" or "off" end
  local p = win.page()
  local s = p:section("Progress", { when = function() return st.stats ~= nil and st.stats ~= "" end })
  s:note({ size = 15, color = "text", text = function() return st.stats end })
  s = p:section("Position on your land", { help = function() return running and "Stop building to change this." or "Check the preview in the world before you start." end })
  s:toggle({ label = "Show preview", help = function() return busyPrep and "Drawing..." or "Coloured boxes where buildings will stand" end, get = function() return previewOn end, click = function()
    if busyPrep then return end
    previewOn = not previewOn
    if previewOn then
      busyPrep = true
      task.spawn(function() pcall(showPreview) busyPrep = false end)
    else
      clearPreview()
    end
  end })
  s:action({ label = "Rotation", help = function() return state.rot and state.rot .. " degrees" or "Automatic" end, text = "Turn 90°", kind = free,
    click = function() reorient(function() state.rot = ((state.rot or 0) + 90) % 360 end) end })
  s:action({ label = "Find the sea", help = "Turns the city so the harbour side meets the water", text = "Detect", kind = free,
    click = function() reorient(function() state.rot = nil end) end })
  s:toggle({ label = "Mirror", help = "Swaps left and right", get = function() return state.mirror end, click = function() reorient(function() state.mirror = not state.mirror end) end })
  s:toggle({ label = "Turn buildings around", help = "Use this when buildings face away from the sea", get = function() return state.flip end, click = function() reorient(function() state.flip = not state.flip end) end })
  s = p:section("While it builds")
  s:toggle({ label = "Light mode", help = "Stops drawing the 3D world so the PC stays cool. Building goes on", get = function() return G.BC_LIGHT end, click = function() UI.setLight(not G.BC_LIGHT) end })
  p:section("Activity", { when = function() return #st.log > 0 end }):note({ code = true, max = 200, text = function() return table.concat(st.log, "\n") end })
  win.footer:note({ max = 90, text = function() return st.status .. (st.warn ~= "" and ("\nGame: " .. st.warn) or "") end })
  win.footer:buttons({ { text = function() return running and "Stop building" or "Start building" end, kind = function() return running and "danger" or bp and "primary" or "off" end, click = function()
    if not current() then return end
    Q.resuming = nil
    if running then running = false state.auto = false pcall(saveState) st.status = "Stopping..." return end
    if not bp then st.status = "The file " .. K.BP_FILE .. " is not in the executor workspace folder." return end
    if Q.busy then st.status = "Still stopping, try again in a moment." return end   -- a second loop would build everything twice
    running, state.auto, Q.busy = true, true, true
    pcall(saveState)
    st.status = "Starting..."
    task.spawn(function()
      local ok, err = pcall(runLoop)
      running, Q.busy = false, false
      if not ok then st.status = "Error: " .. tostring(err) end
    end)
  end } }, { big = true })
end
local gui = win.gui
win.run()

local function stop()
  alive, running = false, false
  for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
  pcall(clearPreview)
  pcall(function() gui:Destroy() end)
end
Q.stopAll = stop
G.BC_BPBUILD = { stop = stop, show = function() win.visible = not win.visible end, shown = function() return win.visible end }

if not bp then
  st.status = "The file " .. K.BP_FILE .. " is not in the executor workspace folder."
else
  -- langsung tampilkan pratinjau supaya posisi & arah laut bisa dicek sebelum MULAI
  previewOn = not G.BC_LIGHT
  task.spawn(function()
    busyPrep = true
    local ok, err = pcall(prepare, false)
    busyPrep = false
    st.status = ok and ("Preview: turned %d degrees, sea on the %s side. %s"):format(
      state.rot or 0, SIDES[math.floor((state.rot or 0) / 90) % 4 + 1].name, coastReport) or ("Could not prepare: " .. tostring(err))
  end)
end
-- ===== LANJUT OTOMATIS setelah rejoin (hanya kalau sebelumnya sedang membangun) =====
-- Tunggu plot, tunggu kota selesai dimuat (jumlah model stabil dan minimal 90% dari yang terakhir tercatat), lalu
-- pastikan laut di sisi yang sama dengan rotasi tersimpan. Kalau ragu: tidak membangun, beri tahu alasannya.
function Q.autoCancel(fmt, ...)
  Q.resuming = nil
  st.status = "Did not continue by itself: " .. fmt:format(...) .. " Check the preview, then press Start building."
  note("%s", st.status)
end
function Q.autoResume()
  local t0, lastN, stableAt = os.clock(), -1, os.clock()
  local need = math.max(1, math.floor((state.known or 1) * 0.9))
  while true do
    if not (current() and Q.resuming) or running then return end
    plot = plot or PlotUtil.GetOwnedPlot(lp.UserId)
    local n = Q.ownedModels()
    if n ~= lastN then lastN, stableAt = n, os.clock() end
    st.status = ("Continuing soon: city loading %d/%d (press Start to go now)"):format(n, need)
    if plot and n >= need and os.clock() - stableAt >= 15 then break end
    if os.clock() - t0 > 900 then return Q.autoCancel("kota baru termuat %d dari %d.", n, need) end
    task.wait(1)
  end
  half = plot.Size * 0.5
  local side, hits
  for _ = 1, 10 do
    for _, p in ipairs({ { 300, 640 }, { -40, 300 }, { 300, -40 }, { 640, 300 } }) do
      task.spawn(pcall, lp.RequestStreamAroundAsync, lp, toWorld(p[1], p[2]), 5)
    end
    task.wait(3)
    if not (current() and Q.resuming) or running then return end
    side, hits = seaSide()
    if side and hits >= 3 then break end
  end
  if not (side and hits >= 3) then return Q.autoCancel("sisi laut tidak terdeteksi.") end
  if side.rot ~= state.rot then return Q.autoCancel("laut di sisi %s, blueprint tersimpan rotasi %d.", side.name, state.rot) end
  note("lanjut otomatis setelah rejoin: %d model milikku termuat, laut di sisi %s", lastN, side.name)
  while busyPrep and current() do task.wait(0.5) end
  if running or not current() or not Q.resuming then return end
  Q.resuming, running, Q.busy = nil, true, true
  task.spawn(function() pcall(runLoop) running, Q.busy = false, false end)
end
if type(G.BC_RESUME) == "table" and G.BC_RESUME["city.lua"] then
  G.BC_RESUME["city.lua"] = nil
  if bp and state.auto and state.rot then
    Q.resuming = true
    task.spawn(function()
      local ok, err = pcall(Q.autoResume)
      if not ok then Q.autoCancel("error %s.", tostring(err)) end
    end)
  end
end

end
G.BC_CITY = { show = function() group.visible = not group.visible end, shown = function() return group.visible end, stop = function()
  for _, k in ipairs({ "BC_RENCANA", "BC_BPBUILD" }) do if G[k] then pcall(G[k].stop) G[k] = nil end end
  alive = false
  for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
  pcall(function() group.gui:Destroy() end)
end }
group.run()
