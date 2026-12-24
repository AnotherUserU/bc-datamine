-- Build and Conquer: Settings. INTERNAL (Potassium). Built by tools/bc/ui/v3/apply.py from the single tools; edit those, not this file.
if game.GameId ~= 10757247806 and game.PlaceId ~= 128932993700586 then return end
local G = (getgenv and getgenv()) or _G
for _, k in ipairs({ "BC_SETTINGS", "BC_EXTRA" }) do
  if G[k] then pcall(G[k].stop) G[k] = nil end
end
local GUI_PARENT = (gethui and gethui()) or game:GetService("CoreGui")
for _, old in ipairs(GUI_PARENT:GetChildren()) do if old.Name == "BCSettings" then old:Destroy() end end
if not G.BC_WAR and G.BC_HUB then pcall(G.BC_HUB.stop) G.BC_HUB = nil end   -- the old Main Script would run everything twice
if G.BC_UTIL and (not G.BC_LEAVE or G.BC_LEAVE.v ~= 4) then pcall(G.BC_UTIL.stop) G.BC_UTIL = nil end   -- an older util.lua is running: load the new one
local alive, conns = true, {}
G.BC_RELOAD = G.BC_RELOAD or {}
G.BC_RELOAD["settings.lua"] = true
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
local group = UI.group({ name = "BCSettings", title = "Settings", order = 64, x = 0.2, y = 0.1, conns = conns, current = function() return alive end,
  keyFile = "bc_key_settings.txt", blocked = {}, resume = type(G.BC_RESUME) == "table" and G.BC_RESUME["settings.lua"] == true,
  sections = nil,
  index = { main = { { "Shuffle candidates", "Shuffles your City Hall candidates until one you ticked shows up, then stops.", "shuffle", "Shuffle" }, { "Stop when I get", "", "shuffle", "Shuffle" }, { "5 star of an ideology", "", "shuffle", "Shuffle" }, { "So far", "", "shuffle", "Shuffle" }, { "Shuffles", "", "shuffle", "Shuffle" }, { "Political power spent", "", "shuffle", "Shuffle" }, { "Political power left", "", "shuffle", "Shuffle" }, { "Failed", "", "shuffle", "Shuffle" }, { "City Hall", "", "shuffle", "Shuffle" }, { "Tell me on Discord", "", "shuffle", "Shuffle" }, { "Webhook", "", "shuffle", "Shuffle" }, { "Send a test message", "", "shuffle", "Shuffle" }, { "History", "", "shuffle", "Shuffle" }, { "Clear statistics", "", "shuffle", "Shuffle" }, { "Comfort", "", "general", "Comfort" }, { "Stay in the game", "anti afk", "general", "Comfort" }, { "Leave when a faction joins", "auto leave black aurum keluar", "general", "Comfort" }, { "Factions", "Separate names with a comma", "general", "Comfort" }, { "Surrender when attacked", "menyerah declare war perang", "general", "Comfort" }, { "Quiet server", "hop pindah sepi", "general", "Comfort" }, { "Hide buildings", "hide city kota sembunyikan lag", "general", "Comfort" }, { "Missile smoke and effects", "asap smoke missile effects efek rudal lag Less to draw means a smoother game. Works while the War window is loaded", "general", "Comfort" } } } })
function group.start.main()
local UI = { at = group.ui("main") }
-- Build and Conquer HUB: ESP + rudal (auto-mark) + auto-shuffle dalam SATU script & SATU panel.
-- Auto capture lama dihapus (2026-12-17): diganti osprey.lua (Osprey + Recon Squad, dimuat dari menu BC Main).
-- INTERNAL (Delta). Satu file karena executor menjalankan satu loadstring (pengecualian batas 800 baris).
-- Aturan thread (pelajaran dari "MACET render" / panel stuck "Label"): thread yang menggambar panel TIDAK pernah
-- memanggil fungsi game (remote, GameActions, modul game). Semua panggilan game ada di thread kerja; panel hanya
-- membaca variabel biasa. Error render ditampilkan di panel (tidak disembunyikan).
-- Jalankan ulang = versi lama (termasuk script ESP/capture/shuffle terpisah) berhenti sendiri.
-- Tombol: Alt (bisa diganti di judul panel) = sembunyikan panel, "=" = MARK rudal, "-" = muat + scan ulang ESP.
if game.GameId ~= 10757247806 and game.PlaceId ~= 128932993700586 then return end
-- auto rejoin: daftarkan script ini + muat util.lua sekali (lihat util.lua)
do
  local G = (getgenv and getgenv()) or _G
  G.BC_RELOAD = G.BC_RELOAD or {}
  for _, n in ipairs({ "esp.lua", "autocapture.lua", "autoshuffle.lua" }) do G.BC_RELOAD[n] = nil end
  G.BC_RELOAD["settings.lua"] = true
  if not G.BC_UTIL and not G.BC_UTIL_LOADING then
    G.BC_UTIL_LOADING = true
    task.spawn(function()
      pcall(function() loadstring(game:HttpGet("https://raw.githubusercontent.com/AnotherUserU/bc-datamine/main/util.lua"))() end)
      G.BC_UTIL_LOADING = nil
    end)
  end
end
local G = (getgenv and getgenv()) or _G
for _, key in ipairs({ "BC_EXTRA", "BC_SHUFFLE" }) do
  for _, env in ipairs({ G, _G }) do
    if env[key] then pcall(env[key].stop) env[key] = nil end
  end
end
local GUI_PARENT = (gethui and gethui()) or game:GetService("CoreGui")
local RUN_ID = ("%04x"):format(math.random(0, 0xffff))
local K = {}                     -- konstanta (dikumpulkan: batas 200 local per fungsi di Luau)
GUI_PARENT:SetAttribute("BCExtraRun", RUN_ID)
for _, a in ipairs({ "BCEspRun", "BCCaptureRun", "BCShuffleRun" }) do GUI_PARENT:SetAttribute(a, "hub") end
K.OLD_GUIS = { BCHub = true, BCEspInt = true, BCEspIntPanel = true, BCCapturePanel = true, BCShufflePanel = true }
for _, old in ipairs(GUI_PARENT:GetChildren()) do
  if K.OLD_GUIS[old.Name] then old:Destroy() end
end
if not game:IsLoaded() then game.Loaded:Wait() end

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local CS = game:GetService("CollectionService")
local UIS = game:GetService("UserInputService")
local HttpService = game:GetService("HttpService")
local StarterGui = game:GetService("StarterGui")
local lp = Players.LocalPlayer

local GameActions = require(RS:WaitForChild("GameActions"))
local Politics = require(RS:WaitForChild("Politics"))
local ShipKinds
pcall(function() ShipKinds = require(RS:WaitForChild("ShipKinds", 10)) end)

local alive = true
local conns = {}
local function current() return alive and GUI_PARENT:GetAttribute("BCExtraRun") == RUN_ID end
local function connect(signal, fn) conns[#conns + 1] = signal:Connect(fn) end
local function attr(i, k)
  local ok, v = pcall(i.GetAttribute, i, k)
  return ok and v or nil
end
local function playerName(id)
  local p = id and Players:GetPlayerByUserId(id)
  return p and p.Name or tostring(id)
end

-- ===== log aktivitas: satu file per KATEGORI per SESI (rejoin = sesi baru, file lama tidak tertimpa) =====
-- bchub/<tanggal_jam>_<server>_<kategori>.txt
local HUB_DIR = "bchub"
local SESSION = os.date("%Y%m%d_%H%M%S") .. "_" .. tostring(game.JobId):sub(1, 8)
K.CATEGORY_FILE = { HUB = "hub", ESP = "esp", MIS = "rudal", CAP = "capture", SHUF = "shuffle" }
pcall(makefolder, HUB_DIR)
local logStarted = {}
-- Sensor data rahasia sebelum ditulis ke file / dikirim: URL webhook dan cookie Roblox (.ROBLOSECURITY).
-- Dipakai di setiap jalur tulis log dan di setiap data yang dikirim ke Discord.
local function redact(s)
  s = tostring(s)
  s = s:gsub("https?://[%w%.]*discord[%w]*%.com/api/webhooks/[%w_%-/]+", "[webhook disensor]")
  s = s:gsub("_|WARNING:%-DO%-NOT%-SHARE%-THIS[^%s\"']*", "[cookie disensor]")
  s = s:gsub("%.ROBLOSECURITY=[^%s;\"']+", ".ROBLOSECURITY=[cookie disensor]")
  return s
end
local function log(tag, msg)
  msg = redact(msg)
  local stamp = os.date("%H:%M:%S")
  local file = ("%s/%s_%s.txt"):format(HUB_DIR, SESSION, K.CATEGORY_FILE[tag] or "hub")
  local line = stamp .. " " .. msg .. "\n"
  pcall(function()
    if logStarted[file] and appendfile then appendfile(file, line) return end
    writefile(file, line)
    logStarted[file] = true
  end)
end
log("HUB", "=== BC Hub mulai ===")
local ownerNotify              -- kabar shuffle ke webhook pemilik (didefinisikan di bagian WEBHOOK)

-- =====================================================================================================
-- ESP
-- =====================================================================================================
K.M_PER_STUD = 0.28
K.MAX_DIST_M = 1500
K.ESP_EVERY, K.LABEL_EVERY, K.LABELS_PER_PASS = 0.3, 1, 150
K.RESCAN_DEBOUNCE = 1
K.STREAM_EVERY = 90
K.LABEL_UP = 4
K.SUB_DIVE_Z = 1.5

local TEMPLATE_KIND = {}
local function addKind(kind, list) for _, t in ipairs(list) do TEMPLATE_KIND[t] = kind end end
addKind("ad", { "Stinger MANPADS", "Mistral MANPADS", "Igla-S MANPADS", "AA Gun", "RapidFire", "M163 VADS", "CIWS",
  "Mistral Launcher", "VL MICA Launcher", "S-300 Launcher", "US PAC-2 Launcher", "PatriotPac2", "Pantsir", "Iron Dome",
  "Enduring Shield Launcher", "US PAC-3 MSE Launcher", "SAMP-TG", "S-400 Launcher", "PatriotPac3", "THAAD Launcher",
  "S-500Launcher", "Arrow3", "Aquilla Base Launcher" })
addKind("ew", { "Early Warning Radar" })
addKind("rudal", { "SRBMLauncher", "IskanderLauncher", "FP-5 Flamingo Launcher", "MRBMLauncher", "FP9 Pelican Launcher",
  "ClusterBMLauncher", "B-Strike1000Launcher", "M270Launcher", "MdCN Launcher", "ASBMLauncher", "Himars PrSM",
  "B-STRIKE 2500 Launcher", "Zircon Launcher", "Hypersonic BM Launcher", "ATACMS Cluster Launcher", "HeavyMRBMLauncher",
  "GLCM Launcher", "CoastalLauncher", "Dark Eagle Launcher", "B-STRIKE Hypersonic launcher", "Typhon Launcher",
  "Blackbeard Launcher", "Hades Launcher", "M51 Launcher" })
addKind("drone", { "LUCAS Launcher", "Switchblade Launcher", "Shahed Launcher", "Rodeur 330 Rail", "Veloce 330 Rail",
  "Shahed-236 Launcher", "Red Wolf Launcher", "Barracuda Launcher", "One Way Effector Rail", "Karrar Launcher",
  "Geran-5 Launcher" })
addKind("icbm", { "MissileSilo" })   -- Silo ICBM (MIRV)
addKind("wh", { "Medium Military Warehouse" })
addKind("fac", { "LargeMilitaryFactory" })

-- Prioritas MARK: semua tingkat 1 dulu, sisa slot ke tingkat 2, dst; dalam satu tingkat urut jarak.
local PRIORITY_TIERS = {
  { "aquilla", "s500", "arrow3" },
  { "hypersonic", "zircon" },
  { "sampt", "s400", "pac3", "earlywarningradar" },
  { "fp9", "bstrike2500", "mrbm" },
}

local CATS = {
  { id = "wh",    label = "Medium Warehouse",   color = Color3.fromRGB(255, 170, 40),  on = false },
  { id = "ad",    label = "Air Defense",        color = Color3.fromRGB(255, 70, 70),   on = true },
  { id = "ew",    label = "Early Warning (EW)", color = Color3.fromRGB(255, 140, 200), on = true },
  { id = "rudal", label = "Missile Launcher",   color = Color3.fromRGB(220, 90, 255),  on = true },
  { id = "icbm",  label = "ICBM Silo",          color = Color3.fromRGB(255, 40, 40),   on = true },
  { id = "drone", label = "Drone Launcher",     color = Color3.fromRGB(60, 210, 255),  on = false },
  { id = "fac",   label = "Large Mil Factory",  color = Color3.fromRGB(255, 230, 60),  on = false },
  { id = "ship",  label = "Ship",               color = Color3.fromRGB(90, 160, 255),  on = true },
  { id = "sub",   label = "Submarine",          color = Color3.fromRGB(0, 255, 190),   on = true },
}
local CAT = {}
for _, c in ipairs(CATS) do CAT[c.id] = c end
K.MINE_COLOR, K.DEAD_COLOR = Color3.fromRGB(80, 220, 80), Color3.fromRGB(150, 150, 150)
-- show = sakelar utama label ESP (default mati). Kategori tetap dipakai MARK rudal walau label mati.
local esp = { show = false, mine = false, hideDead = true, stream = false, status = "Ready", scanning = false, dirty = true }
local entries = {}            -- model -> entry
local playerOn = G.BC_ESP_WHO or {}   -- UserId -> true = chosen (0 = computer nations). Nobody chosen = everyone. Unit ESP uses it too
G.BC_ESP_WHO = playerOn
local function picked(owner)
  if next(playerOn) == nil then return true end
  owner = tonumber(owner) or 0
  return playerOn[owner > 0 and owner or 0] == true
end

local holder = Instance.new("Folder")
holder.Name = "BCEspInt"
holder.Parent = GUI_PARENT

local function norm(s) return (s:lower():gsub("[^%w]", "")) end
local function priorityOf(name)
  local n = norm(name)
  for i, tier in ipairs(PRIORITY_TIERS) do
    for _, w in ipairs(tier) do if n:find(w, 1, true) then return i end end
  end
  return #PRIORITY_TIERS + 1
end

local function firstPart(m)
  if m:IsA("Model") and m.PrimaryPart then return m.PrimaryPart end
  local d = m:FindFirstChild("DetailBounds")
  if d and d:IsA("BasePart") then return d end
  return m:FindFirstChildWhichIsA("BasePart", true)
end

local function makeLabel(e)
  local bb = Instance.new("BillboardGui")
  bb.AlwaysOnTop, bb.LightInfluence, bb.ResetOnSpawn = true, 0, false
  bb.Size = UDim2.fromOffset(260, 16)
  bb.MaxDistance = K.MAX_DIST_M / K.M_PER_STUD
  local t = Instance.new("TextLabel")
  t.BackgroundTransparency, t.Size = 1, UDim2.fromScale(1, 1)
  t.Font, t.TextSize, t.TextStrokeTransparency = Enum.Font.GothamBold, 13, 0
  t.Parent = bb
  if e.ship then
    bb.Adornee = firstPart(e.model)
    bb.StudsOffsetWorldSpace = Vector3.new(0, 12, 0)
  else
    local a = Instance.new("Attachment")
    a.WorldPosition = e.point + Vector3.new(0, K.LABEL_UP, 0)
    a.Parent = workspace.Terrain
    e.att = a
    bb.Adornee = a
  end
  bb.Enabled = false
  bb.Parent = holder
  e.bb, e.txt = bb, t
end

local function buildingEntry(m)
  local tmpl = attr(m, "RoadTemplateName") or (m.Name:sub(1, 6) == "Placed" and m.Name:sub(7)) or m.Name
  local kind = TEMPLATE_KIND[tmpl]
  if not kind then return nil end
  local p = firstPart(m)
  if not p then return nil end
  local gx, gz = tonumber(attr(m, "RoadGridX")), tonumber(attr(m, "RoadGridZ"))
  local name = m.Name:sub(1, 6) == "Placed" and m.Name:sub(7) or tmpl
  return { model = m, kind = kind, owner = tonumber(attr(m, "PlacementOwnerUserId")), name = name,
           prio = priorityOf(name), point = (gx and gz) and Vector3.new(gx, p.Position.Y, gz) or p.Position }
end

local function shipEntry(m)
  if not m:IsA("Model") then return nil end
  local sub = attr(m, "Submarine") == true
  local e = { model = m, kind = sub and "sub" or "ship", ship = true, owner = tonumber(attr(m, "OwnerUserId")),
              name = "Ship", prio = sub and #PRIORITY_TIERS + 2 or #PRIORITY_TIERS + 1 }
  if ShipKinds then
    -- nama kelas lewat fungsi game: di thread sendiri, hasilnya hanya ditulis ke tabel
    task.spawn(function()
      local ok, n = pcall(ShipKinds.ClassName, m)
      if ok and n then e.name = n end
    end)
  end
  return e
end

local function dropEntry(m)
  local e = entries[m]
  if not e then return end
  if e.bb then pcall(function() e.bb:Destroy() end) end
  if e.att then pcall(function() e.att:Destroy() end) end
  entries[m] = nil
end

local newOnes = {}   -- buildings that just appeared: only these are looked at, a full scan runs at the start, on Scan and every 30 minutes
local function takeNew()
  local now, todo, keep = os.clock(), newOnes, {}
  newOnes = keep
  for _, e in ipairs(todo) do
    local m = e[1]
    if now - e[2] < 1 then keep[#keep + 1] = e
    elseif m.Parent and not entries[m] then
      local x = buildingEntry(m)
      if x then entries[m] = x elseif not firstPart(m) and e[3] < 3 then keep[#keep + 1] = { m, now + 2, e[3] + 1 } end
    end
  end
end
local function scan()
  local seen = {}
  local placed = workspace:FindFirstChild("PlacedRoads")
  for _, m in ipairs(placed and placed:GetChildren() or {}) do
    seen[m] = true
    if not entries[m] then
      local e = buildingEntry(m)
      if e then entries[m] = e end
    end
  end
  local ships = workspace:FindFirstChild("Ships")
  for _, m in ipairs(ships and ships:GetChildren() or {}) do
    seen[m] = true
    if not entries[m] and firstPart(m) then
      local e = shipEntry(m)
      if e then entries[m] = e end
    end
  end
  for m in pairs(entries) do if not seen[m] or not m.Parent then dropEntry(m) end end
end

local function isMine(e) return e.owner == lp.UserId end
local function isDead(e)
  if attr(e.model, "Destroyed") == true then return true end
  return not e.ship and attr(e.model, "Operational") == false
end
local function submerged(e)
  local mo = attr(e.model, "ShipMotion")
  return typeof(mo) == "Vector3" and mo.Z > K.SUB_DIVE_Z
end
local function posOf(e)
  if e.ship then
    local ok, cf = pcall(e.model.GetPivot, e.model)
    return ok and cf.Position or nil
  end
  return e.point
end

local function wanted(e, dead)
  if not CAT[e.kind].on then return false end
  if dead and esp.hideDead then return false end
  if isMine(e) then return esp.mine end
  return picked(e.owner)
end

local function extraInfo(e)
  if e.ship then
    local hp, mx = attr(e.model, "ShipHealth"), attr(e.model, "ShipHealthMax")
    local s = (type(hp) == "number" and type(mx) == "number" and mx > 0) and (" %d%%"):format(hp / mx * 100) or ""
    if e.kind == "sub" and submerged(e) then s = s .. " SELAM" end
    return s
  end
  if e.kind == "icbm" then
    local left = (tonumber(attr(e.model, "ReloadingUntil")) or 0) - workspace:GetServerTimeNow()
    local s = (" MIRV %d"):format(tonumber(attr(e.model, "MirvWarheads")) or 4)
    if left > 0 then s = s .. (" RELOAD %ds"):format(math.ceil(left))
    elseif attr(e.model, "MissileLoaded") == false or attr(e.model, "AwaitingMissileStock") == true then s = s .. " KOSONG"
    else s = s .. " SIAP" end
    return s
  end
  if e.kind == "ad" then
    local ammo, mag = attr(e.model, "PatriotAmmo"), attr(e.model, "PatriotMagazine")
    local s = (ammo and mag) and (" %s/%s"):format(tostring(ammo), tostring(mag)) or ""
    if attr(e.model, "PatriotResupplying") == true then s = s .. " RELOAD" end
    if attr(e.model, "PatriotEnabled") == false then s = s .. " OFF" end
    return s
  end
  return ""
end

local function updateLabels()   -- a label is made when it is shown for the first time, and written only when its text changes
  local cam, far, made = workspace.CurrentCamera.CFrame.Position, K.MAX_DIST_M / K.M_PER_STUD, 0
  for m, e in pairs(entries) do
    if not m.Parent then dropEntry(m) continue end
    local dead = false
    local show = esp.show and picked(e.owner)
    if show then dead = isDead(e) show = wanted(e, dead) end
    local p = show and posOf(e)
    local away = p and (p - cam).Magnitude or math.huge
    show = show and away <= far
    if show and not e.bb then
      made += 1
      if made > K.LABELS_PER_PASS then continue end   -- the rest follows in the next rounds
      makeLabel(e)
    end
    if show then
      local text = ("%s%s [%s]%s %dm"):format(dead and "[DEAD] " or "", e.name, playerName(e.owner), extraInfo(e), math.floor(away * K.M_PER_STUD / 10 + 0.5) * 10)
      if e.text ~= text then e.text = text e.txt.Text = text end
      local color = dead and K.DEAD_COLOR or (isMine(e) and K.MINE_COLOR or CAT[e.kind].color)
      if e.color ~= color then e.color = color e.txt.TextColor3 = color end
    end
    if e.bb and e.on ~= show then e.on = show e.bb.Enabled = show end
  end
end

local function streamAll()
  if not workspace.StreamingEnabled then return end
  local f = workspace:FindFirstChild("Plots")
  for _, plot in ipairs(f and f:GetChildren() or {}) do
    if not alive then return end
    local ok, c = pcall(function() return plot:IsA("BasePart") and plot.Position or plot:GetPivot().Position end)
    if ok then
      for _, dx in ipairs({ -200, 0, 200 }) do
        for _, dz in ipairs({ -200, 0, 200 }) do
          pcall(lp.RequestStreamAroundAsync, lp, c + Vector3.new(dx, 0, dz), 10)
        end
      end
    end
  end
end

local function fullRescan()
  if esp.scanning then return end
  esp.scanning, esp.status = true, "Loading every city..."
  task.spawn(function()
    streamAll()
    task.wait(2)
    local ok, err = pcall(scan)
    local n = 0
    for _ in pairs(entries) do n = n + 1 end
    esp.status = ok and ("%d objects found"):format(n) or ("Scan ERR: " .. tostring(err))
    if not ok then log("ESP", esp.status) end
    esp.scanning = false
  end)
end

local function watchFolder(name)
  task.spawn(function()
    local f = workspace:WaitForChild(name, 30)
    if not f or not alive then return end
    connect(f.ChildAdded, function(m) if name == "PlacedRoads" then newOnes[#newOnes + 1] = { m, os.clock(), 0 } else esp.shipsDirty = true end end)
    connect(f.ChildRemoved, function(m) dropEntry(m) end)
    esp.dirty = true
  end)
end
watchFolder("PlacedRoads")
watchFolder("Ships")

-- ===== Sembunyikan gedung (HANYA di layar sendiri) selain air defense & peluncur rudal, supaya lebih ringan =====
-- Part/decal dibuat transparan lewat LocalTransparencyModifier (tidak digambar), partikel/lampu/GUI gedung dimatikan.
-- Tidak mengubah apa pun di server. Dimatikan / script berhenti = semua dikembalikan seperti semula.
K.KEEP_KIND = { ad = true, rudal = true }
K.HIDE_BATCH = 25            -- model per frame saat menyembunyikan (supaya tidak patah-patah)
local hideOpt = { on = false, count = 0, busy = false }
local hiddenModels = {}          -- model -> { conn, saved = { [instance] = Enabled lama } }
K.TOGGLE_CLASSES = { "ParticleEmitter", "Beam", "Trail", "Light", "Fire", "Smoke", "Sparkles", "SurfaceGui", "BillboardGui" }

local function keepVisible(m)
  local tmpl = attr(m, "RoadTemplateName") or (m.Name:sub(1, 6) == "Placed" and m.Name:sub(7)) or m.Name
  return K.KEEP_KIND[TEMPLATE_KIND[tmpl]] == true
end
local function hideInstance(rec, d)
  if d:IsA("BasePart") or d:IsA("Decal") then d.LocalTransparencyModifier = 1 return end
  for _, cls in ipairs(K.TOGGLE_CLASSES) do
    if d:IsA(cls) then
      if rec.saved[d] == nil then rec.saved[d] = d.Enabled end
      d.Enabled = false
      return
    end
  end
end
local function hideModel(m)
  if hiddenModels[m] or keepVisible(m) then return end
  local rec = { saved = {} }
  hiddenModels[m] = rec
  hideOpt.count = hideOpt.count + 1
  for _, d in ipairs(m:GetDescendants()) do pcall(hideInstance, rec, d) end
  rec.conn = m.DescendantAdded:Connect(function(d) pcall(hideInstance, rec, d) end)
end
local function showModel(m)
  local rec = hiddenModels[m]
  if not rec then return end
  hiddenModels[m] = nil
  hideOpt.count = hideOpt.count - 1
  pcall(function() rec.conn:Disconnect() end)
  if not m.Parent then return end
  for _, d in ipairs(m:GetDescendants()) do
    if d:IsA("BasePart") or d:IsA("Decal") then pcall(function() d.LocalTransparencyModifier = 0 end) end
  end
  for d, was in pairs(rec.saved) do pcall(function() d.Enabled = was end) end
end
local function showAllBuildings()
  for m in pairs(hiddenModels) do showModel(m) end
end
local function applyHide()
  if hideOpt.busy then return end
  hideOpt.busy = true
  task.spawn(function()
    local placed = workspace:FindFirstChild("PlacedRoads")
    for i, m in ipairs(placed and placed:GetChildren() or {}) do
      if not hideOpt.on or not alive then break end
      pcall(hideModel, m)
      if i % K.HIDE_BATCH == 0 then task.wait() end
    end
    if not hideOpt.on then showAllBuildings() end
    hideOpt.busy = false
  end)
end
local function setHide(on)
  hideOpt.on = on
  log("ESP", "sembunyikan gedung: " .. (on and "ON" or "OFF"))
  if on then applyHide() else task.spawn(showAllBuildings) end
end
task.spawn(function()
  local placed = workspace:WaitForChild("PlacedRoads", 30)
  if not placed or not alive then return end
  connect(placed.ChildAdded, function(m)
    if not hideOpt.on then return end
    hideOpt.new = hideOpt.new or {}
    table.insert(hideOpt.new, m)
    if hideOpt.taking then return end      -- one worker for all: a whole city can stream in at once
    hideOpt.taking = true
    while hideOpt.new and alive do
      task.wait(1)               -- tunggu atribut template terisi
      local list = hideOpt.new
      hideOpt.new = nil
      for i, x in ipairs(list) do
        if not hideOpt.on or not alive then break end
        if x.Parent then pcall(hideModel, x) end
        if i % K.HIDE_BATCH == 0 then task.wait() end
      end
    end
    hideOpt.taking = false
  end)
  connect(placed.ChildRemoved, function(m)
    local rec = hiddenModels[m]
    if rec then pcall(function() rec.conn:Disconnect() end) hiddenModels[m] = nil hideOpt.count = hideOpt.count - 1 end
  end)
end)

-- =====================================================================================================
-- RUDAL: auto-mark lewat fungsi game MissileTargeting.assignTarget (getgc)
-- =====================================================================================================
local mis = { limit = 0, fill = false, baseKey = nil, status = "Open missile targeting in the game first.", busy = false }

local function bases()
  local list = {}
  local f = workspace:FindFirstChild("Plots")
  for _, p in ipairs(f and f:GetChildren() or {}) do
    local owner = tonumber(attr(p, "OwnerUserId"))
    if owner and owner ~= lp.UserId and p:IsA("BasePart") then
      list[#list + 1] = { key = ("%d,%d"):format(math.floor(p.Position.X), math.floor(p.Position.Z)),
        name = ("%s (%s)"):format(tostring(attr(p, "CountryName") or "?"), playerName(owner)),
        cx = p.Position.X, cz = p.Position.Z, hx = p.Size.X / 2, hz = p.Size.Z / 2 }
    end
  end
  table.sort(list, function(a, b) return a.name < b.name end)
  return list
end
local function selectedBase()
  for _, b in ipairs(bases()) do if b.key == mis.baseKey then return b end end
  return nil
end

local assignFn
local function findAssign()
  if assignFn or not getgc then return assignFn end
  for _, f in ipairs(getgc()) do
    if type(f) == "function" then
      local ok, n, s = pcall(debug.info, f, "ns")
      if ok and n == "assignTarget" and type(s) == "string" and s:find("MissileTargeting", 1, true) then
        assignFn = f
        return f
      end
    end
  end
  return nil
end

K.STOP_WORDS = { "limit reached", "No more", "Select a munition" }
local function isStop(msg)
  for _, w in ipairs(K.STOP_WORDS) do if tostring(msg):find(w, 1, true) then return true end end
  return false
end

local function isAlly(e)
  return e.owner ~= nil and ("," .. tostring(lp:GetAttribute("AlliedUserIds") or "") .. "," .. tostring(lp:GetAttribute("CoopLinks") or "") .. ","):find("," .. tostring(e.owner) .. ",", 1, true) ~= nil
end
local function markCandidates()
  local cam = workspace.CurrentCamera.CFrame.Position
  local base = selectedBase()
  local list = {}
  for _, e in pairs(entries) do
    local dead = isDead(e)
    local p = posOf(e)
    if p and not isMine(e) and not isAlly(e) and not dead and wanted(e, dead) and not (e.kind == "sub" and submerged(e))
      and (base == nil or (math.abs(p.X - base.cx) <= base.hx and math.abs(p.Z - base.cz) <= base.hz)) then
      list[#list + 1] = { e = e, p = p, d = (p - cam).Magnitude }
    end
  end
  table.sort(list, function(a, b)
    if a.e.prio ~= b.e.prio then return a.e.prio < b.e.prio end
    return a.d < b.d
  end)
  return list
end

-- dijalankan di thread sendiri (memanggil fungsi game); hanya menulis mis.status
local function markWork()
  local fn = findAssign()
  if not fn then mis.status = "Open missile targeting in the game first." return end
  local limit = mis.limit > 0 and mis.limit or math.huge
  local list = markCandidates()
  local n, skipped, stopMsg = 0, 0, nil
  repeat
    local passN = 0
    for _, c in ipairs(list) do
      if n >= limit then break end
      local ok, res, msg = pcall(fn, c.p, true)
      if ok and res then
        n, passN = n + 1, passN + 1
      else
        msg = ok and msg or res
        if isStop(msg) then stopMsg = msg break end
        skipped = skipped + 1
      end
    end
  until stopMsg or not mis.fill or passN == 0 or n >= limit
  mis.status = ("Marked %d of %d targets%s%s"):format(n, #list,
    skipped > 0 and (", %d ditolak"):format(skipped) or "",
    (n == 0 and stopMsg) and (" | " .. tostring(stopMsg)) or "")
  log("MIS", mis.status)
end
local function mark()
  if mis.busy then return end
  mis.busy, mis.status = true, "Marking..."
  task.spawn(function()
    local ok, err = pcall(markWork)
    if not ok then mis.status = "MARK ERR: " .. tostring(err) log("MIS", mis.status) end
    mis.busy = false
  end)
end

-- =====================================================================================================
-- AUTO SHUFFLE sampai salah satu target bintang 5 muncul. Target: dua kandidat langka (Augustus Vale = r di pool,
-- Dark Horse = potret tetap Politics.RarePortraits) dan / atau kandidat bintang 5 dari ideologi yang dicentang.
-- State dibaca sendiri dari atribut JSON (tanpa fungsi game). Statistik + riwayat disimpan per akun di workspace.
-- =====================================================================================================
local SHUFFLE_COST = tonumber(Politics.ShuffleCost) or 25
local STATE_ATTR = Politics.StateAttribute or "PoliticsState"
local READY_ATTR = Politics.ReadyAttribute or "CityHallReady"
K.SHUFFLE_GAP = 1.5
K.STATE_WAIT = 5
K.HISTORY_MAX = 30
local ShuffleRemote = RS:WaitForChild(Politics.RemoteFolderName or "PoliticsRemotes"):WaitForChild("Shuffle")
local STATS_FILE = "bc_shuffle_stats_" .. lp.UserId .. ".json"

local shuf = { on = false, found = false, count = 0, spent = 0, fails = 0, pp = 0, ready = false,
               status = "OFF", pool = "-", err = "", history = {} }
pcall(function()
  if not (isfile and isfile(STATS_FILE)) then return end
  local saved = HttpService:JSONDecode(readfile(STATS_FILE))
  shuf.count = tonumber(saved.count) or 0
  shuf.spent = tonumber(saved.spent) or 0
  shuf.fails = tonumber(saved.fails) or 0
  if type(saved.history) == "table" then shuf.history = saved.history end
  log("SHUF", ("lanjut dari simpanan: %d shuffle, %d PP"):format(shuf.count, shuf.spent))
end)
local function saveShuffle()
  pcall(writefile, STATS_FILE, HttpService:JSONEncode({ count = shuf.count, spent = shuf.spent, fails = shuf.fails,
    history = shuf.history }))
end

local function readPolitics()
  local raw = lp:GetAttribute(STATE_ATTR)
  local empty = { pp = 0, pool = {} }
  if type(raw) ~= "string" or raw == "" then return empty end
  local ok, t = pcall(HttpService.JSONDecode, HttpService, raw)
  if not ok or type(t) ~= "table" then return empty end
  return { pp = math.floor(tonumber(t.pp) or 0), pool = type(t.pool) == "table" and t.pool or {} }
end
local function poolText(pool)
  local parts = {}
  for _, c in ipairs(pool) do
    if type(c) == "table" then
      parts[#parts + 1] = c.r == true and "Augustus Vale 5*" or ("%s %s* %s"):format(tostring(c.n or "?"), tostring(c.s or "?"), tostring(c.i or "?"))
    end
  end
  return #parts > 0 and table.concat(parts, ", ") or "(kosong)"
end
-- targets the player can tick: id, name, info, chance per candidate
local TARGETS, slotTarget = {}, {}
do
  TARGETS[1] = { id = "Augustus", rare = true, name = Politics.Rare.name, info = "Everything at once, leaves after 7 days in office", chance = tonumber(Politics.RareChance) or 0 }
  for _, v in ipairs(Politics.RarePortraits or {}) do
    local t = { id = "slot" .. v.slot, rare = true, name = v.name, chance = tonumber(v.chance) or 0 }
    for _, i in ipairs(Politics.Ideologies) do if i.id == v.ideology then t.info = i.blurb end end
    slotTarget[v.slot] = t
    TARGETS[#TARGETS + 1] = t
  end
  local normal = {}
  for _, i in ipairs(Politics.Ideologies) do if not i.rareOnly then normal[#normal + 1] = i end end
  for _, i in ipairs(normal) do
    TARGETS[#TARGETS + 1] = { id = i.id, name = i.name, info = i.blurb, chance = (tonumber(Politics.StarOdds[5]) or 0) / #normal }
  end
end
K.WANT_FILE = "bc_shuffle_target_" .. lp.UserId .. ".txt"
shuf.want = { Augustus = true, slot53 = true }
pcall(function()
  local want = {}
  for id in readfile(K.WANT_FILE):gmatch("%w+") do want[id] = true end
  shuf.want = want
end)
function shuf.toggle(id)
  shuf.want[id] = not shuf.want[id] or nil
  local ids = {}
  for k in pairs(shuf.want) do ids[#ids + 1] = k end
  table.sort(ids)
  pcall(writefile, K.WANT_FILE, table.concat(ids, "\n"))
end
function shuf.chance()   -- chance that one shuffle shows at least one ticked target
  local p = 0
  for _, t in ipairs(TARGETS) do if shuf.want[t.id] then p = p + t.chance end end
  return 1 - (1 - p) ^ (tonumber(Politics.PoolSize) or 5)
end
local function targetOf(c)   -- which target this candidate is; normal ones only with 5 stars
  if type(c) ~= "table" then return nil end
  if c.r == true then return "Augustus" end
  local fixed = slotTarget[tonumber(c.p)]
  if fixed then return fixed.id end
  return tonumber(c.s) == 5 and c.i or nil
end
local function wantedIndex(pool)
  for i, c in ipairs(pool) do
    local id = targetOf(c)
    if id and shuf.want[id] then return i end
  end
  return nil
end
local function addHistory(text)
  table.insert(shuf.history, 1, os.date("%d/%m %H:%M") .. " " .. text)
  while #shuf.history > K.HISTORY_MAX do table.remove(shuf.history) end
end

local function onFound(pool, i)
  shuf.found, shuf.on = true, false
  local who = poolText({ pool[i] })
  shuf.status = ("FOUND %s (candidate %d)! Open City Hall and appoint."):format(who, i)
  addHistory(("#%d FOUND %s"):format(shuf.count, who))
  saveShuffle()
  log("SHUF", ("DITEMUKAN %s slot %d setelah %d shuffle (%d PP). Pool: %s"):format(who, i, shuf.count, shuf.spent, poolText(pool)))
  pcall(StarterGui.SetCore, StarterGui, "SendNotification",
    { Title = "Auto Shuffle", Text = who .. " is here! Open City Hall and appoint.", Duration = 30 })
  if ownerNotify then
    ownerNotify(("@here **%s DITEMUKAN!** Pemain: %s | kandidat ke-%d | shuffle ke-%d | PP terpakai %d")
      :format(who, lp.Name, i, shuf.count, shuf.spent))
  end
end

local function shuffleOnce()
  local before = lp:GetAttribute(STATE_ATTR)
  local ok, res, msg = pcall(ShuffleRemote.InvokeServer, ShuffleRemote)
  if not ok or res ~= true then
    shuf.fails = shuf.fails + 1
    shuf.err = (ok and "refused: " or "error: ") .. tostring(ok and (msg or res) or res)
    addHistory("GAGAL " .. shuf.err)
    saveShuffle()
    log("SHUF", shuf.err)
    return
  end
  shuf.count, shuf.spent, shuf.err = shuf.count + 1, shuf.spent + SHUFFLE_COST, ""
  local t0 = os.clock()
  while lp:GetAttribute(STATE_ATTR) == before and os.clock() - t0 < K.STATE_WAIT do task.wait(0.1) end
  local s = readPolitics()
  shuf.pp, shuf.pool = s.pp, poolText(s.pool)
  addHistory(("#%d %s"):format(shuf.count, shuf.pool))
  saveShuffle()
  log("SHUF", ("#%d PP %d | %s"):format(shuf.count, s.pp, shuf.pool))
  local i = wantedIndex(s.pool)
  if i then onFound(s.pool, i) end
end

local function shuffleStep()
  shuf.ready = lp:GetAttribute(READY_ATTR) == true
  local s = readPolitics()
  shuf.pp = s.pp
  shuf.pool = poolText(s.pool)
  if not shuf.on then return 1 end
  if not shuf.ready then shuf.status = "You need a finished City Hall" return 2 end
  if not next(shuf.want) then shuf.on, shuf.status = false, "Tick at least one target" return 1 end
  local i = wantedIndex(s.pool)
  if i and shuf.skip ~= shuf.pool then onFound(s.pool, i) return 1 end   -- skip: the player saw this pool and wants another
  if s.pp < SHUFFLE_COST then
    shuf.status = ("Waiting for political power %d/%d"):format(s.pp, SHUFFLE_COST)
    return 2
  end
  shuf.status = "Shuffle..."
  shuffleOnce()
  return K.SHUFFLE_GAP
end

-- =====================================================================================================
-- ANTI-AFK (bersama)
-- =====================================================================================================
local afk = { on = true, count = 0 }
pcall(function()
  local VirtualUser = game:GetService("VirtualUser")
  connect(lp.Idled, function()
    if not current() or not afk.on then return end
    pcall(function()
      VirtualUser:CaptureController()
      VirtualUser:ClickButton2(Vector2.new())
    end)
    afk.count = afk.count + 1
  end)
end)

-- =====================================================================================================
-- WEBHOOK: kunci hub + kabar shuffle. URL disimpan lokal di workspace, tidak ada log yang dikirim.
-- =====================================================================================================
K.WEBHOOK_FILE = "bc_hub_webhook.txt"
local httpRequest = (syn and syn.request) or http_request or request or (http and http.request)
local hook = { url = "" }
pcall(function()
  if isfile and isfile(K.WEBHOOK_FILE) then hook.url = readfile(K.WEBHOOK_FILE):gsub("%s", "") end
end)
local function validWebhook(url)
  return url:match("^https://discord%.com/api/webhooks/%d+/[%w_%-]+$") ~= nil
    or url:match("^https://discordapp%.com/api/webhooks/%d+/[%w_%-]+$") ~= nil
    or url:match("^https://%a+%.discord%.com/api/webhooks/%d+/[%w_%-]+$") ~= nil
end
-- Ambil URL webhook dari teks yang ditempel (copy-paste di HP/emulator bisa membawa karakter tak terlihat atau
-- teks lain di sekitarnya), lalu samakan ke bentuk baku https://discord.com/api/webhooks/<id>/<token>.
local function extractWebhook(text)
  local id, token = tostring(text):match("discord%w*%.com/api/webhooks/(%d+)/([%w_%-]+)")
  return id and ("https://discord.com/api/webhooks/%s/%s"):format(id, token) or nil
end
-- Kunci: hub hanya jalan dengan URL webhook pemilik. Yang disimpan di script hanya hash-nya (FNV-1a 32 bit, dua arah),
-- jadi repo publik tidak membocorkan URL. Ini kunci ringan: source tetap bisa dibaca/diubah orang.
K.KEY_HASH = "fbf0ad5c9bbc9cb0"
local function mul32(a, b)
  return (a * (b % 65536) + ((a * math.floor(b / 65536)) % 65536) * 65536) % 4294967296
end
local function fnv(s)
  local h = 2166136261
  for i = 1, #s do h = mul32(bit32.bxor(h, s:byte(i)), 16777619) end
  return h
end
local function isKey(url)
  return validWebhook(url) and ("%08x%08x"):format(fnv(url), fnv(url:reverse())) == K.KEY_HASH
end
hook.url = extractWebhook(hook.url) or hook.url   -- file lama bisa berisi karakter tak terlihat
local unlocked = isKey(hook.url)

local function post(content, url)
  local res = httpRequest({ Url = url, Method = "POST", Body = HttpService:JSONEncode({ content = redact(content):sub(1, 1900) }),
    Headers = { ["Content-Type"] = "application/json" } })
  local code = tonumber(res and (res.StatusCode or res.Status))
  if not code or code >= 300 then
    error(("Discord menolak (%s): %s"):format(tostring(code), tostring(res and res.Body or "")):sub(1, 200))
  end
end

-- Webhook kabar auto shuffle (Augustus ketemu / total PP terpakai). Diisi pemain di tab SHUFFLE, disimpan lokal
-- di workspace (tidak ada URL di script / repo). Kosong = tidak ada kabar.
K.SHUF_HOOK_FILE = "bc_hub_shufhook.txt"
K.OWNER_REPORT_EVERY = 1800   -- detik; ringkasan total PP terpakai selama auto shuffle menyala
shuf.hook = ""
pcall(function()
  if isfile(K.SHUF_HOOK_FILE) then shuf.hook = extractWebhook(readfile(K.SHUF_HOOK_FILE)) or "" end
end)
ownerNotify = function(text)
  if not httpRequest or not validWebhook(shuf.hook) then return end
  task.spawn(function()
    local ok, err = pcall(post, text, shuf.hook)
    if not ok then log("SHUF", "kabar ke webhook shuffle gagal: " .. redact(err)) end
  end)
end
function shuf.report(reason)
  if shuf.count == 0 then return end
  ownerNotify(("**Auto shuffle (%s)** %s: target belum ketemu. Total %d shuffle, PP terpakai %d, PP sekarang %d")
    :format(lp.Name, reason, shuf.count, shuf.spent, shuf.pp))
end

-- =====================================================================================================
local UI = UI.at
-- PANEL. Only reads values; does not call game functions.
-- =====================================================================================================
local win
win = UI.window({ name = "BCHub", title = "Main Script", order = 50, x = 0.01, y = 0.08, w = 460, h = 640, conns = conns, current = current,
  keyFile = "bc_key_hub.txt", blocked = { Equals = true, Minus = true },
  tabs = { { "general", "Comfort" }, { "shuffle", "Shuffle" } },
  sub = function()
    if not unlocked then return "Locked" end
    local n = 0
    for _, v in pairs(esp.perKind or {}) do n += v end
    return shuf.on and "Shuffling" or "Ready" 
  end,
  lock = function()
    if G.BC_HUB_OPEN then unlocked = true end
    return not unlocked
  end,
  tick = function()
    if win.tab ~= "map" or os.clock() - (esp.countAt or -1) < 0.5 then return end
    esp.countAt = os.clock()
    local cnt, per = {}, {}
    for _, e in pairs(entries) do
      if not isMine(e) then
        if not isDead(e) then cnt[e.kind] = (cnt[e.kind] or 0) + 1 end
        if e.owner then per[e.owner] = (per[e.owner] or 0) + 1 end
      end
    end
    local ids, names = {}, {}
    for _, pl in ipairs(game:GetService("Players"):GetPlayers()) do if pl.UserId ~= lp.UserId then names[pl.UserId] = true end end
    for id in pairs(per) do if id > 0 then names[id] = true end end
    for id in pairs(playerOn) do if id > 0 then names[id] = true end end   -- left the server: can still be unticked
    for id in pairs(names) do ids[#ids + 1] = id end
    table.sort(ids, function(a, b) return playerName(a) < playerName(b) end)
    ids[#ids + 1] = 0
    esp.perKind, esp.perPlayer, esp.playerIds = cnt, per, ids
  end })
local gui = win.gui
esp.perKind, esp.perPlayer, esp.playerIds = {}, {}, {}
do
  local function digits(t) return tonumber((t:gsub("%D", ""))) end
  local lockMsg = ""
  local p = win.page("lock")
  local s = p:section("Unlock", { help = "Paste the webhook link (the key) you got from the owner. You only do this once." })
  s:field({ label = "Key", width = 230, placeholder = "https://discord.com/api/...", get = function() return "" end, set = function(t)
    if not t:find("%S") then return end
    local url = extractWebhook(t) or ""
    if not isKey(url) then lockMsg = "That key is not right. Ask the owner for the webhook link." return "" end
    hook.url = url
    pcall(writefile, K.WEBHOOK_FILE, url)
    log("HUB", "kunci benar, hub dibuka")
    unlocked, G.BC_HUB_OPEN = true, true   -- War > Map and Settings share the key
    return ""
  end })
  s:note({ color = "bad", text = function() return lockMsg end })

  p = win.page("shuffle")
  s = p:section("Shuffle candidates", { help = "Shuffles your City Hall candidates until one you ticked shows up, then stops." })
  s:note({ size = 16, color = "text", text = function() return shuf.status end })
  s:note({ color = "bad", text = function() return shuf.err end })
  s:buttons({ { text = function() return shuf.on and "Stop shuffling" or not next(shuf.want) and "Tick a target first" or shuf.found and "Found! Keep shuffling" or "Start shuffling" end,
    kind = function() return shuf.on and "danger" or next(shuf.want) and "primary" or "off" end, click = function()
      if not shuf.on and not next(shuf.want) then return end
      shuf.skip = shuf.found and shuf.pool or nil
      shuf.found = false
      shuf.on = not shuf.on
      shuf.status = shuf.on and "Shuffling" or "Stopped"
      log("SHUF", shuf.on and "ON" or "OFF")
      shuf.lastReport = os.clock()
      if not shuf.on then shuf.report("dimatikan") end
    end } })
  local function targetRows(rare)
    return function()
      local rows = {}
      for _, t in ipairs(TARGETS) do
        if (t.rare or false) == rare then
          rows[#rows + 1] = { title = t.name, sub = t.info, check = shuf.want[t.id] == true, click = function() shuf.toggle(t.id) shuf.found = false end }
        end
      end
      return rows
    end
  end
  s = p:section("Stop when I get", { help = function()
    local c = shuf.chance()
    return c > 0 and ("Only 5 star candidates count. About 1 in %d shuffles, %d political power."):format(math.ceil(1 / c), math.ceil(1 / c) * SHUFFLE_COST) or "Only 5 star candidates count. Tick at least one."
  end })
  s:list({ items = targetRows(true) })
  s = p:section("5 star of an ideology")
  s:list({ items = targetRows(false) })
  s = p:section("So far")
  s:value({ label = "Shuffles", get = function() return shuf.count end })
  s:value({ label = "Political power spent", get = function() return shuf.spent end })
  s:value({ label = "Political power left", get = function() return shuf.pp end })
  s:value({ label = "Failed", get = function() return shuf.fails end })
  s:value({ label = "City Hall", get = function() return shuf.ready and "Ready" or "Not ready" end })
  s:note({ size = 13, color = "meta", text = function() return "Candidates now: " .. tostring(shuf.pool) end })
  s = p:section("Tell me on Discord", { help = function()
    return validWebhook(shuf.hook) and ("Saved (...%s). You get a message when a target is found."):format(shuf.hook:sub(-6)) or "Paste a Discord webhook link to get a message."
  end })
  s:field({ label = "Webhook", width = 230, placeholder = "https://discord.com/api/...", get = function() return "" end, set = function(raw)
    if raw:gsub("%s", "") == "" then return end
    local url = extractWebhook(raw)
    if not url then shuf.hookMsg = "No webhook link in that text. Discord: Edit Channel > Integrations > Webhooks > Copy Webhook URL." return "" end
    shuf.hook = url
    local ok, err = pcall(writefile, K.SHUF_HOOK_FILE, url)
    shuf.hookMsg = ok and "Saved. Send a test to be sure." or ("Could not save: " .. tostring(err))
    log("SHUF", "webhook kabar shuffle " .. (ok and "disimpan" or "gagal disimpan"))
    return ""
  end })
  s:action({ label = "Send a test message", help = function() return shuf.hookMsg end, text = "Send", click = function()
    if not validWebhook(shuf.hook) then shuf.hookMsg = "Paste the webhook link first." return end
    shuf.hookMsg = "Sending..."
    task.spawn(function()
      local ok, err = pcall(post, ("Tes kabar shuffle dari %s: webhook berfungsi."):format(lp.Name), shuf.hook)
      shuf.hookMsg = ok and ("Sent at " .. os.date("%H:%M:%S") .. ". Look at your Discord channel.") or ("It failed: " .. redact(err))
    end)
  end })
  s = p:section("History", { when = function() return #shuf.history > 0 end })
  s:note({ code = true, max = 260, text = function() return table.concat(shuf.history, "\n") end })
  s:action({ label = "Clear statistics", text = "Clear", click = function()
    shuf.count, shuf.spent, shuf.fails, shuf.history = 0, 0, 0, {}
    saveShuffle()
    log("SHUF", "statistik direset")
  end })

  p = win.page("general")
  s = p:section("Comfort")
  s:toggle({ label = "Stay in the game", find = "anti afk", help = function() return afk.count > 0 and ("Stopped the idle kick %d times"):format(afk.count) or "Prevents the kick after 20 minutes without input" end,
    get = function() return afk.on end, click = function() afk.on = not afk.on end })
  local function L() return G.BC_LEAVE or {} end   -- the work is done in util.lua
  s:toggle({ label = "Leave when a faction joins", find = "auto leave black aurum keluar", help = function() return L().on and L().status or "Moves you to another server. If they declared war on you, it surrenders first" end, get = function() return L().on == true end,
    click = function() if G.BC_LEAVE then L().on, L().dirty = not L().on, true end end })
  s:field({ label = "Factions", follow = true, help = "Separate names with a comma", width = 190, placeholder = "Black Aurum", when = function() return L().on == true end, get = function() return L().names or "" end, set = function(t)
    if t:find("%w") then L().names, L().dirty = t:gsub("[\r\n]", " "), true end
    return L().names
  end })
  s:toggle({ label = "Surrender when attacked", find = "menyerah declare war perang", help = function() return L().warStatus or "To anyone who declares war on you. Free in the first 4 minutes" end, get = function() return L().surrender == true end,
    click = function() if G.BC_LEAVE then L().surrender, L().dirty = not L().surrender, true end end })
  s:action({ label = "Quiet server", find = "hop pindah sepi", help = function() return L().quietStatus or "Moves you to the server with the fewest players, 2 or more: servers with 1 player are restricted" end, text = function() return L().quiet and "Cancel" or "Go" end,
    click = function() if G.BC_LEAVE then L().quiet = not L().quiet if not L().quiet then L().quietStatus = nil end end end })
  s:toggle({ label = "Hide buildings", find = "hide city kota sembunyikan lag", help = function() return hideOpt.on and ("%d hidden"):format(hideOpt.count) or "Makes the map lighter to draw" end, get = function() return hideOpt.on end, click = function() setHide(not hideOpt.on) end })
  local FX, FX_FILE = { nyala = true, asap = true, hilang = true }, "bc_attack_nosmoke.txt"   -- the War window reads G.BC_MISSILE_FX and does the work
  if not FX[G.BC_MISSILE_FX] then local ok, v = pcall(readfile, FX_FILE) G.BC_MISSILE_FX = ok and FX[v] and v or "asap" end
  s:choice({ label = "Missile smoke and effects", find = "asap smoke missile effects efek rudal lag", help = "Less to draw means a smoother game. Works while the War window is loaded", options = { { "nyala", "Show all" }, { "asap", "No smoke" }, { "hilang", "Hide all" } },
    get = function() return G.BC_MISSILE_FX end, pick = function(k) G.BC_MISSILE_FX = k pcall(writefile, FX_FILE, k) end })
end
win.run()

local function stop()
  alive = false
  for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
  for m in pairs(entries) do dropEntry(m) end
  hideOpt.on = false
  pcall(showAllBuildings)      -- gedung yang disembunyikan dikembalikan
  pcall(function() holder:Destroy() end)
  pcall(function() gui:Destroy() end)
end
G.BC_EXTRA = { stop = stop, show = function() win.visible = not win.visible end, shown = function() return win.visible end }

local function running() return current() and gui.Parent ~= nil end
local function waitUnlock() while running() and not unlocked do task.wait(0.5) end end

-- ===== loop kerja shuffle =====
task.spawn(function()
  waitUnlock()
  while running() do
    local ok, res = pcall(shuffleStep)
    local delay = 1
    if ok then delay = res else
      shuf.err = "STEP error: " .. tostring(res)
      log("SHUF", shuf.err)
      delay = 3
    end
    -- belum ketemu: kabar total PP terpakai ke webhook pemilik tiap K.OWNER_REPORT_EVERY detik
    if shuf.on and os.clock() - (shuf.lastReport or os.clock()) >= K.OWNER_REPORT_EVERY then
      shuf.lastReport = os.clock()
      shuf.report(("laporan tiap %d menit"):format(K.OWNER_REPORT_EVERY / 60))
    end
    task.wait(delay)
  end
end)



end
G.BC_SETTINGS = { show = function() group.visible = not group.visible end, shown = function() return group.visible end, stop = function()
  for _, k in ipairs({ "BC_EXTRA" }) do if G[k] then pcall(G[k].stop) G[k] = nil end end
  alive = false
  for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
  pcall(function() group.gui:Destroy() end)
end }
group.run()
