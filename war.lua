-- Build and Conquer: War. INTERNAL (Potassium). Built by tools/bc/ui/v3/apply.py from the single tools; edit those, not this file.
if game.GameId ~= 10757247806 and game.PlaceId ~= 128932993700586 then return end
local G = (getgenv and getgenv()) or _G
for _, k in ipairs({ "BC_WAR", "BC_ATTACK", "BC_OSPREY", "BC_HUB", "BC_INTEL" }) do
  if G[k] then pcall(G[k].stop) G[k] = nil end
end
local GUI_PARENT = (gethui and gethui()) or game:GetService("CoreGui")
for _, old in ipairs(GUI_PARENT:GetChildren()) do if old.Name == "BCWar" then old:Destroy() end end
if not G.BC_WAR and G.BC_HUB then pcall(G.BC_HUB.stop) G.BC_HUB = nil end   -- the old Main Script would run everything twice
if G.BC_UTIL and (not G.BC_LEAVE or G.BC_LEAVE.v ~= 4) then pcall(G.BC_UTIL.stop) G.BC_UTIL = nil end   -- an older util.lua is running: load the new one
local alive, conns = true, {}
G.BC_RELOAD = G.BC_RELOAD or {}
G.BC_RELOAD["war.lua"] = true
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
local group = UI.group({ name = "BCWar", title = "War", order = 60, x = 0.7, y = 0.05, conns = conns, current = function() return alive end,
  keyFile = "bc_key_war.txt", blocked = { PageDown = true, PageUp = true, Equals = true, Minus = true }, resume = type(G.BC_RESUME) == "table" and G.BC_RESUME["war.lua"] == true,
  sections = { { "attack", "Attack" }, { "capture", "Capture" }, { "map", "Map & ESP" }, { "intel", "Intel" } },
  index = { attack = { { "Enemy", "", "attack", "Attack" }, { "City targets", "", "attack", "Attack" }, { "War", "", "attack", "Attack" }, { "Status", "", "attack", "Attack" }, { "Score", "", "attack", "Attack" }, { "What do you fight for?", "", "attack", "Attack" }, { "Whose units", "units in the middle tengah pasukan Troops and vehicles on the main island. You do not need to declare war. Allies are never listed.", "attack", "Attack" }, { "See the middle from here", "Loads the units there without the missile camera. Turn it off if your own city starts to disappear", "attack", "Attack" }, { "Weapons to use", "Only the ticked ones fire. Missiles arrive sooner, drones are cheaper.", "attack", "Attack" }, { "How to attack", "", "attack", "Attack" }, { "Keep attacking", "loop nonstop terus", "attack", "Attack" }, { "Wait between attacks", "Seconds. Short means more hits on the same unit", "attack", "Attack" }, { "Shots at each unit", "", "attack", "Attack" }, { "Skip moving units", "Missiles fly to a spot and need about a minute, a moving unit is gone by then", "attack", "Attack" }, { "What to hit first", "", "attack", "Attack" }, { "Focus the first 2 waves", "spam fokus warehouse gudang", "attack", "Attack" }, { "Hit one spot instead", "", "attack", "Attack" }, { "Activity", "", "attack", "Attack" }, { "Attack plan", "All lines from top to bottom are one wave.", "plan", "Plan" }, { "Lines", "", "plan", "Plan" }, { "Timing", "", "plan", "Plan" }, { "Pause between lines", "In seconds", "plan", "Plan" }, { "Repeat the plan", "Wave after wave until you stop. Off: only one wave", "plan", "Plan" }, { "Spread the hits", "", "plan", "Plan" }, { "Attack on a city", "jet pesawat f-16 harm glide amraam awacs e-7 air to air send my jets", "jets", "Jets" }, { "Jets join the attack", "", "jets", "Jets" }, { "Go in after wave", "1 wave = the whole plan. 0 = at once", "jets", "Jets" }, { "Take off early", "They wait over your city for that wave", "jets", "Jets" }, { "AWACS behind them", "", "jets", "Jets" }, { "Intercept", "intercept jet pertahanan udara amraam cegat pesawat musuh centang", "jets", "Jets" }, { "Intercept enemy aircraft", "", "jets", "Jets" }, { "Whose aircraft", "", "jets", "Jets" }, { "Where", "", "jets", "Jets" }, { "AWACS with them", "", "jets", "Jets" }, { "Jets on patrol", "The others wait on the ground", "jets", "Jets" }, { "Shoot down", "", "jets", "Jets" }, { "Right now", "", "jets", "Jets" }, { "Armed jets", "", "jets", "Jets" }, { "Weapons left", "", "jets", "Jets" }, { "Enemy aircraft", "", "jets", "Jets" }, { "Recall", "recall all pulang semua home return jet ship troops", "auto", "Auto" }, { "Cyber", "cyber hack retas radar air defense lag break in evict Needs a Cyber Command.", "auto", "Auto" }, { "Slow their air defence", "", "auto", "Auto" }, { "Defend my network", "", "auto", "Auto" }, { "Show my Cyber buildings", "esp cyber posisi lokasi", "auto", "Auto" }, { "Defence", "", "auto", "Auto" }, { "No missiles from the base", "tournament turnamen base missiles launcher", "auto", "Auto" }, { "Strike back", "", "auto", "Auto" }, { "Repair buildings", "", "auto", "Auto" }, { "Sink enemy ships", "Fires anti-ship missiles at ships in range", "auto", "Auto" }, { "Ship range", "In studs, from your launchers", "auto", "Auto" }, { "During an attack", "", "auto", "Auto" }, { "Your warships", "", "auto", "Auto" }, { "Hold the camera on the enemy", "Keeps the city loaded while missiles fly", "auto", "Auto" }, { "War", "", "auto", "Auto" }, { "Surrender when losing", "", "auto", "Auto" }, { "Enemy lead", "In war points", "auto", "Auto" } }, capture = { { "Back", "", "troops", "Troops" }, { "Choose these", "", "zones", "Zones" }, { "Clear these", "", "zones", "Zones" }, { "Helis for each zone", "", "helis", "Helis" }, { "6 helis each", "", "helis", "Helis" }, { "All automatic", "", "helis", "Helis" }, { "Landing", "", "helis", "Helis" }, { "Smart landing", "smart landing pojok aman pendaratan darat air stinger avenger Away from Stingers and Avengers, then advance together", "helis", "Helis" }, { "Clear the zone first", "mrbm srbm auto capture tembak", "helis", "Helis" }, { "Look for ships after", "Failed drops at an empty zone", "helis", "Helis" }, { "Jets help my troops", "ground air support bantuan udara jet a-10 b-52 gun meriam", "helis", "Helis" }, { "Air support", "bantuan udara", "helis", "Helis" }, { "Bomb Stingers and Avengers first", "stinger avenger bom jet sead anti air They shoot your helis down", "helis", "Helis" }, { "Jets over the zones", "The others wait on the ground", "helis", "Helis" }, { "No zone chosen yet", "Choose zones in the Zones tab first. Then set here how many helis drop at each one.", "helis", "Helis" } }, map = { { "Whose units and buildings", "", "map", "Labels" }, { "Show everyone", "", "map", "Labels" }, { "Unit ESP", "", "map", "Labels" }, { "Show troops, vehicles, helis and ships", "unit esp pasukan Name, owner and distance. Red enemy, blue ally, pink hidden recon", "map", "Labels" }, { "See the middle from here", "Loads the units there without the missile camera. Turn it off if your own city starts to disappear", "map", "Labels" }, { "Building labels", "", "map", "Labels" }, { "Show labels", "Marks enemy buildings and ships on your screen", "map", "Labels" }, { "Show my own", "", "map", "Labels" }, { "Hide destroyed", "", "map", "Labels" }, { "What to mark", "Also decides what the missile tab may target.", "map", "Labels" }, { "Loading", "", "map", "Labels" }, { "Load far cities", "auto load all city muat semua kota", "map", "Labels" }, { "Scan everything now", "", "map", "Labels" }, { "Mark targets", "Open missile targeting in the game and choose the ammo. Then mark here. Air defence comes first, then hypersonic launchers.", "missiles", "Mark for missiles" }, { "Enemy base", "", "missiles", "Mark for missiles" }, { "Most targets to mark", "Empty = as many as fit", "missiles", "Mark for missiles" }, { "Fill every slot", "Marks the same targets again when slots are left", "missiles", "Mark for missiles" } }, intel = { { "What everyone owns", "intel stok stock espionage musuh interceptor Live, no espionage needed. Click a country for the full list.", "main", "" }, { "Allies", "", "main", "" }, { "Back", "", "main", "" }, { "Attack this country", "", "main", "" } } } })
function group.start.attack()
local UI = { at = group.ui("attack") }
-- Build and Conquer: AUTO ATTACK bergelombang. INTERNAL (Delta). Script terpisah dari hub.
-- Rencana diketik per baris, dijalankan dari atas ke bawah. Satu baris = satu gelombang, bagian dipisah "+":
--   99 shahed 136
--   40 cruise + 59 karrar
--   sisa                 (hanya sisa baris sebelumnya yang lewat 99)
--   semua hyper          (hypersonic darat + SLBM/CPS kapal; SLBM hanya dipakai di baris hyper)
-- Peluncuran memakai remote game yang sama dengan tombol FIRE (MissileRemotes.LaunchMissileVolley),
-- hanya launcher milik sendiri yang siap (tidak reload, ada stok). Maks 99 target per barrage; sisanya
-- langsung dikirim sebagai barrage berikutnya, baru lanjut ke baris di bawahnya.
-- ULANG ON (default): habis baris terakhir balik ke baris pertama, terus sampai BERHENTI ditekan.
-- Tombol "-" menyembunyikan panel sampai hilang total; munculkan lagi dengan Alt (atau tombol pilihan user).
if game.GameId ~= 10757247806 and game.PlaceId ~= 128932993700586 then return end
-- auto rejoin: daftarkan script ini + muat util.lua sekali (lihat util.lua)
do
  local G = (getgenv and getgenv()) or _G
  G.BC_RELOAD = G.BC_RELOAD or {}
  G.BC_RELOAD["war.lua"] = true
  if not G.BC_UTIL and not G.BC_UTIL_LOADING then
    G.BC_UTIL_LOADING = true
    task.spawn(function()
      pcall(function() loadstring(game:HttpGet("https://raw.githubusercontent.com/AnotherUserU/bc-datamine/main/util.lua"))() end)
      G.BC_UTIL_LOADING = nil
    end)
  end
end
local G = (getgenv and getgenv()) or _G
if G.BC_ATTACK then pcall(G.BC_ATTACK.stop) G.BC_ATTACK = nil end
local GUI_PARENT = (gethui and gethui()) or game:GetService("CoreGui")
local RUN_ID = ("%04x"):format(math.random(0, 0xffff))
GUI_PARENT:SetAttribute("BCAttackRun", RUN_ID)
G.BCAttackRun = RUN_ID   -- dicek dari thread tombol: thread itu tidak boleh menyentuh gethui (capability)
for _, old in ipairs(GUI_PARENT:GetChildren()) do
  if old.Name == "BCAttack" then old:Destroy() end
end
if not game:IsLoaded() then game.Loaded:Wait() end

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local UIS = game:GetService("UserInputService")
local lp = Players.LocalPlayer
local MissileRemotes = RS:WaitForChild("MissileRemotes")
local realVolley = MissileRemotes:WaitForChild("LaunchMissileVolley")
do   -- "No missiles from the base": kept in a file, shared with the City plan script through getgenv().BC_NO_BASE
  local ok, t = pcall(readfile, "bc_no_base.txt")
  if G.BC_NO_BASE == nil then G.BC_NO_BASE = ok and t == "1" end
end
local Volley = { FireServer = function(_, ...)
  if G.BC_NO_BASE then error("missiles from the base are switched off (tournament)", 0) end
  return realVolley:FireServer(...)
end }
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

local K = {
  PLAN_FILE = "bc_attack_plan.txt",
  AIM_FILE = "bc_attack_sasaran.txt",
  AIM_NEXT = { auto = "aa", aa = "misil", misil = "gudang", gudang = "mahal", mahal = "auto" },
  LOG_FILE = "bc_attack_log.txt",   -- kiriman volley, jawaban server, hasil antrean
  QUEUE_STALL = 3,         -- detik tanpa peluncuran baru (dan tidak dikunci server) = antrean dianggap selesai
  QUEUE_FIRST = 12,        -- detik menunggu peluncuran PERTAMA (server lambat saat menyimpan kota)
  RESENDS = 3,             -- kiriman yang ditolak karena kunci dicoba lagi sampai segini
  QUEUE_MAX = 120,         -- detik maks menunggu satu kiriman keluar semua
  PARALLEL = 3,            -- kiriman drone/cruise dipecah jadi 3 kiriman serentak (3 antrean peluncuran di server)
  DEFAULT_PLAN = "99 shahed 136\n99 shahed 236\n40 cruise + 59 karrar\n5 cluster + 40 mrbm + 59 srbm\n12 hypers\nsemua icbm",
  BARRAGE_LIMIT = 99,      -- SASARAN per FireServer (launcher 2 tembakan dihitung 2)
  VOLLEY_MAX = 100,        -- batas server: proyektil per jendela
  VOLLEY_WINDOW = 20,      -- detik (pesan "wait Ns" paling besar 20)
  CHUNK_GAP = 0.3,         -- detik antar-potongan kalau satu gelombang > 100
  DEFAULT_GAP = 3,         -- detik antar-gelombang
  KEY_FIRE = Enum.KeyCode.PageDown,      -- SERANG / BERHENTI
  KEY_NEXT_ENEMY = Enum.KeyCode.PageUp,  -- musuh berikutnya di daftar (langsung dimuat)
  FOCUS_WAVES = 2,         -- "focus": the first waves (1 wave = the whole plan once) only shoot at the chosen kind, again and again
  REBUILD_LEFT = 15,       -- a destroyed one is a target again when its rebuild needs at most this many seconds
  MARK_MAX = 3,            -- rudal maks per bangunan kalau tombol MAKS/BANGUNAN ON
  ICBM_HITS = 3,           -- rudal pertama ke tiap silo ICBM musuh sebelum sasaran lain
  READY_WAIT = 180,        -- detik maks gelombang menunggu launcher-nya selesai reload (urutan tidak dilompati)
  LOAD_GRACE = 10,         -- detik tunggu launcher yang belum terisi tapi tanpa waktu reload
  IDLE_WAIT = 1,           -- detik tunggu kalau semua launcher reload (cek lagi tiap detik, langsung tembak yang siap)
  ALL_COUNT = 9999,        -- jumlah untuk "semua <jenis>"
  NAVY_WEAPONS = { "Tomahawk", "SLBM" },   -- senjata kapal untuk sasaran darat (ShipKinds role "land")
  NAVY_RANGE = { Tomahawk = { 150, 12000 }, SLBM = { 300, 12000 } },
  REPAIR_EVERY = 10,       -- detik antar-cek auto repair
  REPAIR_RETRY = 30,       -- detik sebelum minta repair bangunan yang sama lagi
  -- kamera pindai: tinggi & mundur dari titik. Dari jauh (600/400) game hanya menampilkan gambar pengganti kota
  -- (LandmarkProxies), bangunan asli tidak dikirim -> 0 sasaran. Dekat = bangunan asli termuat.
  SCAN_HEIGHT = 260,       -- agak jauh: kota terlihat lebih luas, bangunan asli tetap termuat
  SCAN_BACK = 180,
  SCAN_MAX = 100,          -- detik maks seluruh pindai (5 titik)
  SCAN_SPOT_MAX = 20,      -- detik maks di satu titik kamera
  SCAN_SPOT_MIN = 5,       -- detik min di satu titik (load sering mulai telat)
  SCAN_STABLE = 4,         -- pindah titik kalau jumlah bangunan tidak naik 4 detik berturut-turut
  SCAN_SPREAD = 600,       -- stud maks geser kamera dari tengah kota ke tiap kuadran
}

-- Padanan antar-pack (dari MilitaryPacks.Skins di game). Nama Standard = semua padanannya, jadi
-- "srbm" memakai SRBM + B-Strike 1000 + ATACMS + Iskander yang kamu punya. Nama pack = launcher itu saja.
local GROUP = {
  shahed = { "Shahed Launcher", "Rodeur 330 Rail", "Switchblade Launcher", "LUCAS Launcher" },
  shahed236 = { "Shahed-236 Launcher", "Veloce 330 Rail", "Red Wolf Launcher" },
  karrar = { "Karrar Launcher", "One Way Effector Rail", "Barracuda Launcher", "Geran-5 Launcher" },
  cruise = { "GLCM Launcher", "MdCN Launcher", "FP-5 Flamingo Launcher" },
  srbm = { "SRBMLauncher", "B-Strike1000Launcher", "M270Launcher", "IskanderLauncher" },
  mrbm = { "MRBMLauncher", "B-STRIKE 2500 Launcher", "Himars PrSM", "FP9 Pelican Launcher" },
  heavymrbm = { "HeavyMRBMLauncher", "Typhon Launcher" },
  cluster = { "ClusterBMLauncher", "ATACMS Cluster Launcher" },
  hyper = { "Hypersonic BM Launcher", "B-STRIKE Hypersonic launcher", "Dark Eagle Launcher", "Zircon Launcher" },
  icbm = { "MissileSilo" },   -- Silo ICBM: 1 tembakan = MirvWarheads hulu ledak (default 4), perang harus sudah tier 3
}
-- nama di rencana -> template launcher. Kunci dicocokkan (awalan) setelah huruf kecil & tanpa spasi/strip/titik.
-- Urutan penting: yang lebih spesifik dulu (shahed236 sebelum shahed, heavymrbm sebelum mrbm).
local ALIASES = {
  -- Standard (+ semua padanan pack)
  { "shahed236", GROUP.shahed236 }, { "sh236", GROUP.shahed236 },
  { "shahed136", GROUP.shahed }, { "sh136", GROUP.shahed }, { "shahed", GROUP.shahed },
  { "karrar", GROUP.karrar },
  { "cruise", GROUP.cruise }, { "glcm", GROUP.cruise },
  { "heavymrbm", GROUP.heavymrbm }, { "hvmrbm", GROUP.heavymrbm },
  { "mrbm", GROUP.mrbm }, { "srbm", GROUP.srbm },
  { "cluster", GROUP.cluster }, { "hyper", GROUP.hyper }, { "icbm", GROUP.icbm }, { "silo", GROUP.icbm },
  { "asbm", { "ASBMLauncher" } },                      -- anti-kapal: target harus kapal musuh
  { "coastal", { "CoastalLauncher" } }, { "yakhont", { "CoastalLauncher" } },
  -- France
  { "rodeur", { "Rodeur 330 Rail" } }, { "veloce", { "Veloce 330 Rail" } },
  { "oneway", { "One Way Effector Rail" } }, { "owe", { "One Way Effector Rail" } },
  { "mdcn", { "MdCN Launcher" } },
  { "bstrike1000", { "B-Strike1000Launcher" } }, { "bstrike2500", { "B-STRIKE 2500 Launcher" } },
  { "bstrikehgv", { "B-STRIKE Hypersonic launcher" } }, { "hades", { "Hades Launcher" } },
  -- USA
  { "switchblade", { "Switchblade Launcher" } }, { "lucas", { "LUCAS Launcher" } },
  { "redwolf", { "Red Wolf Launcher" } }, { "barracuda", { "Barracuda Launcher" } },
  { "tomahawk", { "GLCM Launcher" } },
  { "atacmscluster", { "ATACMS Cluster Launcher" } }, { "atacms", { "M270Launcher" } },
  { "prsm", { "Himars PrSM" } }, { "typhon", { "Typhon Launcher" } }, { "sm6", { "Typhon Launcher" } },
  { "darkeagle", { "Dark Eagle Launcher" } }, { "blackbeard", { "Blackbeard Launcher" } },
  -- Eastern (Russia). Geran-2/Geran-3 cuma skin Shahed-136/236 (launcher sama).
  { "geran2", { "Shahed Launcher" } }, { "geran3", { "Shahed-236 Launcher" } },
  { "geran", { "Geran-5 Launcher" } },
  { "flamingo", { "FP-5 Flamingo Launcher" } }, { "fp5", { "FP-5 Flamingo Launcher" } },
  { "iskander", { "IskanderLauncher" } },
  { "pelican", { "FP9 Pelican Launcher" } }, { "fp9", { "FP9 Pelican Launcher" } },
  { "zircon", { "Zircon Launcher" } },
}
-- ===== SENJATA: checklist. Yang tidak dicentang tidak ikut menyerang (gelombang, kapal, anti kapal, pesawat, silo) =====
-- key -> daftar template launcher. Drone per kelompok (3), sisanya per jenis launcher.
local WEAPON_GROUPS = {
  { "Drone", { { "d:shahed", "Shahed-136 Launcher", GROUP.shahed }, { "d:shahed236", "Shahed-236 Launcher", GROUP.shahed236 },
    { "d:karrar", "Karrar Launcher", GROUP.karrar } } },
  { "Rudal", { { "g:cruise", "Tomahawk Launcher", GROUP.cruise },
    { "g:srbm", "SRBM Launcher", { "SRBMLauncher", "B-Strike1000Launcher", "M270Launcher", "IskanderLauncher", "Hades Launcher" } },
    { "g:mrbm", "MRBM Launcher", GROUP.mrbm }, { "g:heavymrbm", "Heavy MRBM Launcher", GROUP.heavymrbm },
    { "g:cluster", "Cluster BM Launcher", GROUP.cluster },
    { "g:hyper", "Hypersonic BM Launcher", { "Hypersonic BM Launcher", "B-STRIKE Hypersonic launcher", "Dark Eagle Launcher",
      "Zircon Launcher", "Blackbeard Launcher" } },
    { "g:silo", "Missile Silo", GROUP.icbm } } },
  { "Kapal", { { "n:kapal", "Kapal (SLBM / CPS / Tomahawk)" } } },
  { "Anti kapal", { { "CoastalLauncher", "Coastal Defense Launcher" }, { "ASBMLauncher", "ASBM Launcher" } } },
  { "Pesawat", { { "a:Cruise", "Cruise missile" }, { "a:ALBM", "ALBM" }, { "a:JDAM", "JDAM (terbang di atas musuh)" } } },
}
K.WEAPON_FILE = "bc_attack_senjata.txt"
K.AIR_DEFAULT_OFF = { ["a:Cruise"] = true, ["a:ALBM"] = true, ["a:JDAM"] = true }   -- new: off until ticked
local KEY_OF = {}   -- template -> key
for _, g in ipairs(WEAPON_GROUPS) do
  for _, o in ipairs(g[2]) do
    for _, t in ipairs(o[3] or { o[1] }) do
      if not o[1]:find("^[na]:") then KEY_OF[t] = o[1] end
    end
  end
end
local weaponOff = {}
do
  local okRead, saved = pcall(readfile, K.WEAPON_FILE)
  if okRead and type(saved) == "string" and saved:find("^v2") then
    for key in saved:gmatch("\n([^\n]+)") do weaponOff[key] = true end
  else
    for key in pairs(K.AIR_DEFAULT_OFF) do weaponOff[key] = true end
  end
end
local function weaponOn(key) return key == nil or not weaponOff[key] end
local function saveWeapons()
  local lines = { "v2" }
  for key in pairs(weaponOff) do lines[#lines + 1] = key end
  pcall(writefile, K.WEAPON_FILE, table.concat(lines, "\n"))
end

-- launcher yang tiap misilnya jadi entri sendiri (sama seperti fireBarrage di game)
local SEPARATE = {
  ["Typhon Launcher"] = true, ["Dark Eagle Launcher"] = true, ["Blackbeard Launcher"] = true,
  ["M270Launcher"] = true, ["ATACMS Cluster Launcher"] = true, ["Himars PrSM"] = true,
  ["CoastalLauncher"] = true, ["GLCM Launcher"] = true,
}

local alive, running = true, false
local conns = {}
local st = { target = nil, picking = false, loop = true, navy = true, navyMode = "cadangan", camLock = true, repair = true,
  status = "Choose an enemy to begin.", log = {}, serverMsg = "", repairMsg = "" }

local function current() return alive and G.BCAttackRun == RUN_ID end
local function note(msg)
  table.insert(st.log, 1, os.date("%H:%M:%S ") .. msg)
  while #st.log > 8 do table.remove(st.log) end
end
-- log file: jam lokal + serverTime (sama dengan cap waktu di log bccombat)
local logMade = nil   -- appendfile gagal kalau file belum ada: buat dulu dengan writefile
local function flog(msg)
  local line = ("%s %.2f %s\n"):format(os.date("%H:%M:%S"), workspace:GetServerTimeNow(), msg)
  if logMade == nil then
    local ok, has = pcall(isfile, K.LOG_FILE)
    logMade = ok and has == true
  end
  if logMade and pcall(appendfile, K.LOG_FILE, line) then return end
  logMade = pcall(writefile, K.LOG_FILE, line)
end
st.launched = setmetatable({}, { __mode = "k" })   -- launcher -> jumlah misil yang terlihat meluncur (MissileFlight)

-- ===== asap / jejak misil MATI (hanya di layar sendiri, supaya tidak lag) =====
-- Game membuat efek misil di workspace.MissileFlights: asap & contrail (ParticleEmitter), ribbon (Trail), Beam.
-- Dimatikan begitu muncul dan dijaga tetap mati kalau game menyalakannya lagi. Server tidak tersentuh. Pilihan disimpan.
-- Mode: "nyala" (asli game) | "asap" (asap/jejak mati) | "hilang" (misil terbang tidak digambar + efek mati)
K.SMOKE_FILE = "bc_attack_nosmoke.txt"
K.FX_CLASSES = { "ParticleEmitter", "Trail", "Beam", "Smoke", "Fire", "Light", "BillboardGui", "SurfaceGui" }
K.FX_NEXT = { nyala = "asap", asap = "hilang", hilang = "nyala" }
st.fxMode = "asap"
pcall(function()
  if not isfile(K.SMOKE_FILE) then return end
  local v = readfile(K.SMOKE_FILE)
  st.fxMode = v:find("hilang") and "hilang" or (v:find("nyala") or v:find("0")) and "nyala" or "asap"
end)
local fxHooked = setmetatable({}, { __mode = "k" })
local function isFx(d)
  for _, c in ipairs(K.FX_CLASSES) do if d:IsA(c) then return true end end
  return false
end
local function fxOff() return st.fxMode ~= "nyala" and current() end
local function killFx(d)
  if not fxOff() then return end
  if st.fxMode == "hilang" and (d:IsA("BasePart") or d:IsA("Decal") or d:IsA("Texture")) then
    d.LocalTransparencyModifier = 1      -- tidak digambar di layar sendiri; posisi tetap diurus game
    return
  end
  if not isFx(d) then return end
  d.Enabled = false
  if fxHooked[d] then return end
  fxHooked[d] = true
  d:GetPropertyChangedSignal("Enabled"):Connect(function()
    if fxOff() and d.Enabled then d.Enabled = false end
  end)
end
local function killAllFx()
  local folder = workspace:FindFirstChild("MissileFlights")
  for _, d in ipairs(folder and folder:GetDescendants() or {}) do pcall(killFx, d) end
end
task.spawn(function()
  local folder = workspace:WaitForChild("MissileFlights", 120)   -- dibuat script game saat mulai
  if not folder or not current() then return end
  table.insert(conns, folder.DescendantAdded:Connect(function(d) pcall(killFx, d) end))
  killAllFx()
end)

-- ===== rencana =====
local function resolve(name)
  local key = name:lower():gsub("[%s%-_%.]", "")
  for _, a in ipairs(ALIASES) do
    if key:sub(1, #a[1]) == a[1] then return a[2] end
  end
  return nil
end

-- "40 cruise + 59 karrar" -> { {count=40, name="cruise", templates={...}}, ... } atau nil, pesan error
local function parseLine(line)
  local parts = {}
  for chunk in line:gmatch("[^+]+") do
    -- "sisa" / "sisanya" = hanya sisa baris sebelumnya (yang lewat 99), tanpa launcher baru
    if chunk:lower():match("^%s*sisa%a*%s*$") then
      parts[#parts + 1] = { count = 0, name = "sisa", sisa = true }
      continue
    end
    local n, name = chunk:match("^%s*(%d+)%s*[xX]?%s*(.-)%s*$")
    local all = false
    if not n then   -- "semua shahed" / "all srbm" = semua launcher yang siap (ikut naik kalau HQ di-upgrade)
      name = chunk:lower():match("^%s*semua%s+(.-)%s*$") or chunk:lower():match("^%s*all%s+(.-)%s*$")
      all, n = name ~= nil, K.ALL_COUNT
    end
    if not n or not name or name == "" then return nil, "format salah: \"" .. chunk .. "\"" end
    local templates = resolve(name)
    if not templates then return nil, "jenis tidak dikenal: \"" .. name .. "\"" end
    parts[#parts + 1] = { count = tonumber(n), name = name, templates = templates, all = all, hyper = templates == GROUP.hyper }
  end
  return parts
end

local function parsePlan(text)
  local waves = {}
  for line in (text .. "\n"):gmatch("([^\n]*)\n") do
    if line:match("%S") then
      local parts, err = parseLine(line)
      if not parts then return nil, ("baris %d: %s"):format(#waves + 1, err) end
      waves[#waves + 1] = { text = line:match("^%s*(.-)%s*$"), parts = parts }
    end
  end
  if #waves == 0 then return nil, "rencana kosong" end
  return waves
end

-- ===== WAR (War room rules): a city can only be hit while a war with it is Active =====
-- WarRemotes.State = { wars = { { id, state, secondsLeft, side, sides, score, tier, objective } }, result }. Action:
-- "requestState", "targets" (who can be attacked and why not), "declare" { targetUserId, objective }, "surrender".
-- Fighting starts 4 minutes after declaring. Weapons open per tier: 2 = MRBM / hypersonic, 3 = ICBM (WarConfig.WeaponTiers).
st.mode, st.wars, st.warTargets, st.warAt, st.warMsg = "city", {}, {}, os.clock(), ""
K.TIER = { ["Zircon Launcher"] = 2, ["Hypersonic BM Launcher"] = 2, ["B-STRIKE Hypersonic launcher"] = 2, ["Dark Eagle Launcher"] = 2,
  MRBMLauncher = 2, HeavyMRBMLauncher = 2, MissileSilo = 3 }
function st.warsMode() return workspace:GetAttribute("WarMode") == "Wars" end
function st.warWith(uid)
  for _, w in ipairs(st.wars) do
    local other = type(w.sides) == "table" and w.sides[w.side == "attacker" and "defender" or "attacker"]
    for _, m in ipairs(type(other) == "table" and other.members or {}) do if m.userId == uid and w.state ~= "Ended" then return w end end
  end
end
function st.warLeft(w) return math.max((tonumber(w.secondsLeft) or 0) - (os.clock() - st.warAt), 0) end
function st.warActive(uid)   -- may this player's city be hit now?
  if not st.warsMode() then
    local p = Players:GetPlayerByUserId(uid)
    return p ~= nil and p:GetAttribute("PvpEnabled") == true
  end
  local w = st.warWith(uid)
  if w then return w.state == "Active" end
  return ("," .. tostring(lp:GetAttribute("WarEnemyUserIds") or "") .. ","):find("," .. tostring(uid) .. ",", 1, true) ~= nil
end
function st.warTier()   -- highest weapon tier allowed for what is being attacked now
  if not st.warsMode() then return 3 end
  if st.mode == "city" and st.enemyUid then
    local w = st.warWith(st.enemyUid)
    return w and tonumber(w.tier) or 1
  end
  local best = 1
  for _, w in ipairs(st.wars) do if w.state == "Active" then best = math.max(best, tonumber(w.tier) or 1) end end
  return best
end
function st.tierOf(template) return K.TIER[template] or 1 end
st.unitWeapon = { ["g:srbm"] = true, ["g:cruise"] = true }   -- weapons ticked for "Units in the middle" (their own list)
local function templateOn(t)
  if st.strikeOn then return st.strikeOn[t] == true end   -- a strike for Capture uses its own weapon only
  -- the island needs no war, so there a ticked weapon is simply tried; the game answers if it wants a war first
  if st.mode == "units" then return st.unitWeapon[KEY_OF[t] or ""] == true end
  return weaponOn(KEY_OF[t]) and st.tierOf(t) <= st.warTier()
end

-- ===== launcher siap (sama dengan readyLaunchers di game) =====
local function shotsOf(l)
  local t = l:GetAttribute("RoadTemplateName")
  local stored = tonumber(l:GetAttribute("RoundsLoadedStored"))
  if t == "Typhon Launcher" or t == "Blackbeard Launcher" or t == "GLCM Launcher" then return math.clamp(stored or 4, 1, 4) end
  if t == "CoastalLauncher" then return math.clamp(stored or 6, 1, 6) end
  if t == "M270Launcher" or t == "ATACMS Cluster Launcher" or t == "Himars PrSM" or t == "Dark Eagle Launcher" then
    return math.clamp(stored or 2, 1, 2)
  end
  if t == "Hades Launcher" or t == "B-Strike1000Launcher" or t == "B-STRIKE 2500 Launcher"
    or t == "B-STRIKE Hypersonic launcher" or t == "MdCN Launcher" then return 2 end
  return 1
end

-- cache launcher milik sendiri: sapu penuh PlacedRoads paling cepat tiap 20 dtk, model baru masuk lewat ChildAdded
local LAUNCHABLE = {}
for _, a in ipairs(ALIASES) do for _, t in ipairs(a[2]) do LAUNCHABLE[t] = true end end
for t in pairs(SEPARATE) do LAUNCHABLE[t] = true end
local myLaunch, myLaunchAt = {}, -math.huge
local function isMyLauncher(l)
  return l:IsA("Model") and l:GetAttribute("PlacementOwnerUserId") == lp.UserId and LAUNCHABLE[l:GetAttribute("RoadTemplateName")] == true
end
local function myLaunchers()
  if G.BC_NO_BASE then return {} end   -- ships and aircraft go on
  if os.clock() - myLaunchAt > 5 then
    myLaunchAt = os.clock()
    local list = {}
    for t in pairs(LAUNCHABLE) do for _, l in ipairs(Mine.list(t)) do if l:IsA("Model") then list[l] = true end end end
    myLaunch = list
  end
  return myLaunch
end
table.insert(conns, Placed.ChildAdded:Connect(function(l) task.delay(1, function() if l.Parent == Placed and pcall(isMyLauncher, l) and isMyLauncher(l) then myLaunch[l] = true end end) end))
local function readyLaunchers(templates, used)
  local want, now, list = {}, workspace:GetServerTimeNow(), {}
  for _, t in ipairs(templates) do want[t] = true end
  for l in pairs(myLaunchers()) do
    if l.Parent == Placed and not used[l] and want[l:GetAttribute("RoadTemplateName")]
      and templateOn(l:GetAttribute("RoadTemplateName"))
      and l:GetAttribute("UnderConstruction") ~= true and l:GetAttribute("Destroyed") ~= true
      and not ((l:GetAttribute("ReloadingUntil") or 0) > now)
      and l:GetAttribute("MissileLoaded") ~= false and l:GetAttribute("AwaitingMissileStock") ~= true then
      list[#list + 1] = l
    end
  end
  table.sort(list, function(a, b) return a.Name < b.Name end)
  return list
end

-- tembakan siap & total (siap + masih reload) dari launcher yang belum dipakai putaran ini, dan detik reload terlama.
-- Launcher tanpa stok (AwaitingMissileStock) tidak dihitung: stok belum tentu datang, jadi tidak ditunggu.
local function shotsReady(templates, used)
  local want, now, ready, total, longest = {}, workspace:GetServerTimeNow(), 0, 0, 0
  for _, t in ipairs(templates) do want[t] = true end
  for l in pairs(myLaunchers()) do
    if l.Parent == Placed and not used[l] and want[l:GetAttribute("RoadTemplateName")]
      and templateOn(l:GetAttribute("RoadTemplateName"))
      and l:GetAttribute("UnderConstruction") ~= true and l:GetAttribute("Destroyed") ~= true
      and l:GetAttribute("AwaitingMissileStock") ~= true then
      local n = shotsOf(l)
      total = total + n
      local left = (l:GetAttribute("ReloadingUntil") or 0) - now
      if left > 0 then
        longest = math.max(longest, left + 1)
      elseif l:GetAttribute("MissileLoaded") == false then
        longest = math.max(longest, K.LOAD_GRACE)
      else
        ready = ready + n
      end
    end
  end
  return ready, total, longest
end

-- musuh keluar server = berhenti (PVP mati ditangani di MissileResult)
local function enemyGone()
  if running and st.enemyUid and not Players:GetPlayerByUserId(st.enemyUid) then
    st.stopReason, running = "the enemy left the server", false
  elseif running and st.mode == "city" and st.enemyUid and st.warsMode() and not st.warActive(st.enemyUid) then
    st.stopReason, running = "the war is not active any more", false
  end
end

-- Gelombang menunggu launcher-nya selesai reload (maks K.READY_WAIT dtk) supaya urutan rencana tidak dilompati.
local function waitReady(index, wave, used)
  local t0, limit = os.clock(), nil
  while current() and running do
    local ready, need, longest = 0, 0, 0
    for _, part in ipairs(wave.parts) do
      if not part.sisa then
        local r, total, w = shotsReady(part.templates, used)
        ready, need, longest = ready + math.min(r, part.count), need + math.min(total, part.count), math.max(longest, w)
      end
    end
    if ready >= need then return end
    limit = limit or math.min(longest, K.READY_WAIT)   -- ditetapkan sekali: reload terlama saat mulai menunggu
    local left = limit - (os.clock() - t0)
    if left <= 0 then
      note(("G%d: tunggu reload %.0f dtk habis, tembak %d/%d yang siap"):format(index, limit, ready, need))
      return
    end
    st.status = ("Line %d waits for reload: %d/%d ready (%.0f s at most)"):format(index, ready, need, left)
    enemyGone()
    task.wait(0.25)
  end
end

-- berat entri = jumlah sasaran: MIRV silo = #points, launcher 2 tembakan = 2
local function entryWeight(e) return e.points and #e.points or (e.point2 and 2 or 1) end
local function mirvOf(l) return math.max(tonumber(l:GetAttribute("MirvWarheads")) or 4, 1) end
-- entri untuk satu bagian: { {launcher, point[, point2]} ... }, jumlah misil yang didapat.
-- aim() memberi titik sasaran berikutnya (tiap misil bisa beda bangunan).
local function buildPart(part, aim, used, entries)
  if part.sisa then return 0 end
  local got = 0
  for _, l in ipairs(readyLaunchers(part.templates, used)) do
    if got >= part.count then break end
    local shots = math.min(shotsOf(l), part.count - got)
    local first = aim()
    if not first then break end        -- semua sasaran sudah kena batas maks per bangunan
    used[l] = true
    if l:GetAttribute("RoadTemplateName") == "MissileSilo" then
      -- silo: satu entri, hulu ledak MIRV ke sasaran berbeda (sama dengan fireBarrage game: points = {...})
      local e = { launcher = l, point = first, points = { first } }
      for _ = 2, mirvOf(l) do
        local p = aim()
        if not p then break end
        e.points[#e.points + 1] = p
      end
      entries[#entries + 1] = e
      shots = 1
    elseif SEPARATE[l:GetAttribute("RoadTemplateName")] then
      entries[#entries + 1] = { launcher = l, point = first }
      local n = 1
      for _ = 2, shots do
        local p = aim()
        if not p then break end
        entries[#entries + 1] = { launcher = l, point = p }
        n = n + 1
      end
      shots = n
    else
      local e = { launcher = l, point = first }
      if shots >= 2 then e.point2 = aim() end
      if shots >= 2 and not e.point2 then shots = 1 end
      entries[#entries + 1] = e
    end
    got = got + shots
  end
  return got
end

-- ===== sasaran tersebar di kota musuh =====
-- Urutan: AD -> radar -> launcher rudal -> semua bangunan lain dari yang termahal. Jalan tidak dihitung.
-- Tiap gelombang mulai lagi dari atas daftar, jadi AD selalu kebagian duluan; 1 misil per bangunan,
-- kalau misil lebih banyak dari bangunan, daftar diulang dari atas.
local AD_TEMPLATES = {}
for _, t in ipairs({ "Stinger MANPADS", "Mistral MANPADS", "Igla-S MANPADS", "AA Gun", "RapidFire", "M163 VADS",
  "CIWS", "Mistral Launcher", "VL MICA Launcher", "S-300 Launcher", "US PAC-2 Launcher", "PatriotPac2", "Pantsir",
  "Iron Dome", "Enduring Shield Launcher", "US PAC-3 MSE Launcher", "SAMP-TG", "S-400 Launcher", "PatriotPac3",
  "THAAD Launcher", "S-500Launcher", "Arrow3", "Aquilla Base Launcher" }) do AD_TEMPLATES[t] = true end
local LAUNCHER_TEMPLATES = {}
for _, a in ipairs(ALIASES) do for _, t in ipairs(a[2]) do LAUNCHER_TEMPLATES[t] = true end end
for t in pairs(SEPARATE) do LAUNCHER_TEMPLATES[t] = true end
local okCatalog, Catalog = pcall(function() return require(RS:WaitForChild("BuildCatalog", 5)) end)

-- prioritas & harga: AD (1) -> radar (2) -> launcher (3) -> sisanya (4) dari yang TERMAHAL (harga BuildCatalog).
-- Di dalam tiap prioritas juga yang termahal dulu (THAAD sebelum MANPADS). Jalan = nil (bukan sasaran).
local function catalogItem(template)
  local item = okCatalog and Catalog and Catalog.GetItemByTemplateName
    and select(2, pcall(Catalog.GetItemByTemplateName, template))
  return type(item) == "table" and item or nil
end
-- Sasaran serangan (beda dengan daftar auto repair di atas). AD: jarak jauh + menengah saja.
local TARGET_AD = {}
for _, t in ipairs({ "Mistral Launcher", "VL MICA Launcher", "Pantsir", "Iron Dome", "Enduring Shield Launcher",
  "S-300 Launcher", "US PAC-2 Launcher", "PatriotPac2", "US PAC-3 MSE Launcher", "PatriotPac3", "SAMP-TG",
  "S-400 Launcher", "THAAD Launcher", "S-500Launcher", "Arrow3", "Aquilla Base Launcher" }) do TARGET_AD[t] = true end
-- Launcher: rudal + drone kelas Geran-5 (Karrar, One Way Effector, Barracuda). Artileri & drone kecil bukan sasaran khusus.
local TARGET_LAUNCHER = {}
for t in pairs(LAUNCHER_TEMPLATES) do TARGET_LAUNCHER[t] = true end
for _, l in ipairs({ GROUP.shahed, GROUP.shahed236, { "M270Launcher", "ATACMS Cluster Launcher", "Himars PrSM",
  "Typhon Launcher", "Dark Eagle Launcher", "Blackbeard Launcher" } }) do
  for _, t in ipairs(l) do TARGET_LAUNCHER[t] = nil end
end
-- rank: 1 AD, 2 radar, 3 launcher, 4 gudang militer (bukan Large Military Factory), 5 sisanya
local rankCache = {}   -- template -> { rank, cost } / false (jalan); katalog cukup dibaca sekali per jenis
local function rankOf(template)
  local c = rankCache[template]
  if c == nil then
    local item = catalogItem(template)
    local category = item and item.category
    if category == "Roads" or (not category and tostring(template):lower():find("road")) then
      c = false
    else
      local cost = tonumber(item and item.cost) or 0
      local rank = TARGET_AD[template] and 1 or template == "Early Warning Radar" and 2 or TARGET_LAUNCHER[template] and 3
        or tostring(template):find("Warehouse") and 4 or 5
      c = { rank, cost }
    end
    rankCache[template] = c
  end
  if not c then return nil end
  return c[1], c[2]
end
local function byPriority(a, b)
  if a.rank ~= b.rank then return a.rank < b.rank end
  if a.cost ~= b.cost then return a.cost > b.cost end
  return a.name < b.name
end

st.focus = true
pcall(function() st.focus = readfile("bc_attack_focus.txt") ~= "0" end)
st.FOCUS = { aa = true, misil = true, gudang = true }   -- the filters it works with
K.DEPOT = { ["Medium Military Warehouse"] = true, LargeMilitaryFactory = true }
function st.standing(m) return m.Parent ~= nil and m:GetAttribute("Destroyed") ~= true and m:GetAttribute("UnderRepair") ~= true end
function st.rebuiltIn(m)   -- seconds until a destroyed building stands again, nil = nobody is rebuilding it
  if m.Parent == nil or m:GetAttribute("UnderRepair") ~= true then return nil end
  local at = tonumber(m:GetAttribute("RepairReadyAt")) or (tonumber(m:GetAttribute("RepairStartedAt")) or math.huge) + (tonumber(m:GetAttribute("RepairDuration")) or 0)
  return at < math.huge and at - workspace:GetServerTimeNow() or nil
end
function st.ofKind(t, mode)   -- does this target belong to the chosen filter?
  if mode == "aa" then return t.rank <= 2 elseif mode == "misil" then return t.rank == 3 end
  return mode == "gudang" and K.DEPOT[t.model:GetAttribute("RoadTemplateName")] == true
end
local portCache = {}
function st.isAirport(t)   -- civil airport, military airfield, helipad
  local name = tostring(t.model:GetAttribute("RoadTemplateName"))
  if portCache[name] == nil then
    local item = catalogItem(name)
    portCache[name] = name == "Helipad" or item ~= nil and (item.subcategory == "Airport" or item.subcategory == "Airfield")
  end
  return portCache[name]
end
function st.wasps(uid)   -- this enemy's Wasp ships: also a focus target, but only while they stand still
  local list, ships = {}, workspace:FindFirstChild("Ships")
  for _, m in ipairs(ships and ships:GetChildren() or {}) do
    if m:GetAttribute("ShipKind") == "Wasp" and m:GetAttribute("OwnerUserId") == uid then list[#list + 1] = { model = m, wasp = true } end
  end
  return list
end
function st.waspAt(m)   -- where it lies, nil = sunk or sailing
  local state, motion = m:GetAttribute("ShipState"), m:GetAttribute("ShipMotion")
  if not st.standing(m) or typeof(state) ~= "Vector3" or typeof(motion) == "Vector3" and math.abs(motion.X) > 0.5 then return nil end
  local ok, cf = pcall(m.GetPivot, m)
  return Vector3.new(state.X, ok and cf.Position.Y or 0, state.Y)
end
local function enemyTargets(uid, ruins)   -- ruins: also give what is destroyed now
  local list = {}
  for _, b in ipairs(Placed:GetChildren()) do
    if b:IsA("Model") and b:GetAttribute("PlacementOwnerUserId") == uid and (ruins or b:GetAttribute("Destroyed") ~= true) then
      local rank, cost = rankOf(b:GetAttribute("RoadTemplateName"))
      local ok, cf = pcall(b.GetPivot, b)
      if rank and ok then
        list[#list + 1] = { rank = rank, cost = cost, pos = cf.Position, name = b.Name, model = b }
      end
    end
  end
  table.sort(list, byPriority)
  local nAd = 0
  for _, t in ipairs(list) do if t.rank == 1 then nAd = nAd + 1 end end
  return list, nAd
end

-- Sasaran untuk gelombang ini: hasil pindai (st.targets) dikurangi yang sudah hancur, ditambah bangunan
-- yang sekarang ter-load tapi belum ada di daftar. Bangunan yang tidak ter-load lagi tetap dipakai
-- (posisinya tidak berubah), jadi kamera tidak perlu tetap di kota musuh.
-- sapu penuh kota musuh paling cepat tiap 30 dtk; di antaranya cukup cek Destroyed pada daftar yang sudah ada
local liveCache = { uid = nil, at = -math.huge, list = {} }
local merged = { uid = nil, src = nil, at = nil, list = {} }   -- gabungan terurut (dibuat ulang hanya kalau sumbernya berubah)
local function currentTargets(uid)
  if liveCache.uid ~= uid or os.clock() - liveCache.at > 30 then
    liveCache.uid, liveCache.at, liveCache.list = uid, os.clock(), (enemyTargets(uid, true))
  end
  if merged.uid ~= uid or merged.src ~= st.targets or merged.at ~= liveCache.at then
    local seen, list = {}, {}
    for _, t in ipairs(liveCache.list) do seen[t.model] = true end
    for _, t in ipairs(st.targets or {}) do if not seen[t.model] then list[#list + 1] = t end end
    for _, t in ipairs(liveCache.list) do list[#list + 1] = t end
    table.sort(list, byPriority)
    merged.uid, merged.src, merged.at, merged.list = uid, st.targets, liveCache.at, list
  end
  -- tiap gelombang: buang yang sudah hancur, urutan tetap (tanpa sort ulang)
  local out = {}
  for _, t in ipairs(merged.list) do
    if not (t.model.Parent ~= nil and t.model:GetAttribute("Destroyed") == true) then out[#out + 1] = t end
  end
  return out, merged.list
end

-- aim() untuk satu gelombang: tersebar kalau target = musuh, satu titik kalau target = klik peta.
-- AUTO: tiap 5 misil = misil, AA, termahal, gudang, termahal (20/20/40/20). AA / MISIL / TERMAHAL: kelompok itu dulu.
-- Anti dobel: bangunan yang sudah ditandai dilewati; semua tertandai -> putaran tanda berikutnya (maks K.MARK_MAX
-- kalau MAKS 3/BANGUNAN ON). Tanda (st.hits) & putaran (st.pass) direset saat LOAD.
local function byCost(l)
  table.sort(l, function(a, b) if a.cost ~= b.cost then return a.cost > b.cost end return a.name < b.name end)
  return l
end
local function makeAim(wave)
  local single = st.target
  if st.enemyUid then
    local list, all = currentTargets(st.enemyUid)
    if #list > 0 then
      local ad, la, wh, other = {}, {}, {}, {}
      for _, t in ipairs(list) do
        if t.rank <= 2 then ad[#ad + 1] = t elseif t.rank == 3 then la[#la + 1] = t
        elseif t.rank == 4 then wh[#wh + 1] = t else other[#other + 1] = t end
      end
      byCost(other)
      local mode = st.aimMode or "auto"
      local slots, phase
      if mode == "mahal" then
        slots, phase = { byCost(table.clone(list)) }, ("TERMAHAL dulu (%d bangunan)"):format(#list)
      elseif mode == "aa" then
        slots, phase = { ad }, ("AA dulu (%d AD + radar)"):format(#ad)
      elseif mode == "misil" then
        slots, phase = { la }, ("MISIL dulu (%d launcher)"):format(#la)
      elseif mode == "gudang" then
        local depot = {}
        for _, t in ipairs(list) do if st.ofKind(t, mode) then depot[#depot + 1] = t end end
        slots, phase = { byCost(depot) }, ("GUDANG dulu (%d)"):format(#depot)
      else
        slots, phase = { la, ad, other, wh, other },
          ("AUTO misil %d, AA %d, gudang %d, lainnya %d"):format(#la, #ad, #wh, #other)
      end
      local maxPass = st.markOn == false and math.huge or K.MARK_MAX
      st.hits = st.hits or setmetatable({}, { __mode = "k" })
      st.icbmHits = st.icbmHits or setmetatable({}, { __mode = "k" })
      st.pass = st.pass or 1
      local turn, idx = 0, {}
      -- cari di daftar l mulai dari posisi idx berikutnya; hanya bangunan yang tandanya < putaran sekarang
      local function pick(l, k)
        for _ = 1, #l do
          idx[k] = (idx[k] or 0) % #l + 1
          local t = l[idx[k]]
          if (st.hits[t.model] or 0) < st.pass then
            st.hits[t.model] = (st.hits[t.model] or 0) + 1
            return t.pos
          end
        end
      end
      -- ICBM musuh (MissileSilo, health 2500) selalu duluan di semua mode: tiap silo K.ICBM_HITS rudal pertama
      -- (user 2026-12-14). Sesudah itu silo dianggap sudah penuh tandanya, jadi tidak diincar lagi di putaran biasa.
      local silos = {}
      for _, t in ipairs(list) do if t.model:GetAttribute("RoadTemplateName") == "MissileSilo" then silos[#silos + 1] = t end end
      if #silos > 0 then phase = ("ICBM dulu (%d silo x%d) | "):format(#silos, K.ICBM_HITS) .. phase end
      phase = phase .. (" | tanda ke-%d%s"):format(st.pass, maxPass < math.huge and ("/" .. maxPass) or "")
      -- focus (one wave = the whole plan once): waves 1-2 shoot the chosen kind only, round and round. What is nearly rebuilt
      -- counts as standing (the missile lands after that). None left, and from wave 3 on: airport, air defence, launchers and
      -- most expensive in turn, one missile per building.
      local focus, turnF = {}, 0
      if st.focus and st.FOCUS[mode] and wave then
        local port = {}
        for _, t in ipairs(list) do if st.isAirport(t) then port[#port + 1] = t end end
        slots = { byCost(port), ad, la, byCost(table.clone(list)) }
        phase = ("CAMPUR airport %d, AA %d, misil %d, termahal"):format(#port, #ad, #la)
        if wave <= K.FOCUS_WAVES then
          for _, t in ipairs(all) do if st.ofKind(t, mode) then focus[#focus + 1] = t end end
          byCost(focus)
          local wasps = st.wasps(st.enemyUid)
          for i, t in ipairs(wasps) do table.insert(focus, i, t) end
          phase = ("wave %d FOKUS %s %d (%d Wasp), lalu "):format(wave, mode, #focus, #wasps) .. phase
        end
      end
      local function focused()
        for _ = 1, #focus do
          turnF = turnF % #focus + 1
          local t = focus[turnF]
          if t.wasp then
            local p = st.waspAt(t.model)
            if p then return p end
            continue
          end
          local left = st.rebuiltIn(t.model)
          if st.standing(t.model) or left and left <= K.REBUILD_LEFT then return t.pos end
        end
      end
      return function()
        for _, t in ipairs(silos) do
          local n = (st.icbmHits[t.model] or 0)
          if n < K.ICBM_HITS then
            st.icbmHits[t.model] = n + 1
            if n + 1 >= K.ICBM_HITS then st.hits[t.model] = math.max(st.hits[t.model] or 0, K.MARK_MAX) end
            return t.pos
          end
        end
        local f = focused()
        if f then return f end
        while st.pass <= maxPass do
          for _ = 1, #slots do
            turn = turn % #slots + 1
            local p = pick(slots[turn], turn)
            if p then return p end
          end
          local p = pick(list, "semua")     -- kelompok pilihan sudah tertandai semua: bangunan lain yang belum
          if p then return p end
          st.pass = st.pass + 1             -- semua bangunan sudah ditandai: putaran tanda berikutnya
        end
        return nil                          -- semua sudah kena batas maks per bangunan
      end, #list, phase
    end
  end
  return function() return single end, 1, nil
end

-- kirim entries[from..to] sebagai satu barrage
-- Batas volley: 100 proyektil per jendela ~20 dtk (pesan server "Volley limit reached: wait Ns ...").
local volleyLog = {}            -- { t, n } kiriman yang diterima
local function volleyUsed()
  local now, used, keep = os.clock(), 0, {}
  for _, v in ipairs(volleyLog) do
    if now - v.t < K.VOLLEY_WINDOW then keep[#keep + 1] = v used = used + v.n end
  end
  volleyLog = keep
  return used
end
local function weightOf(list)
  local n = 0
  for _, e in ipairs(list) do n = n + entryWeight(e) end
  return n
end
local function launcherReady(l)
  return l.Parent == Placed and l:GetAttribute("Destroyed") ~= true and l:GetAttribute("UnderConstruction") ~= true
    and not ((l:GetAttribute("ReloadingUntil") or 0) > workspace:GetServerTimeNow())
    and l:GetAttribute("MissileLoaded") ~= false and l:GetAttribute("AwaitingMissileStock") ~= true
end
-- kirim satu kiriman sampai DITERIMA server (tunggu giliran volley, ulang kalau kena volley limit)
local function sendAccepted(chunk, n)
  for try = 1, 40 do
    -- tunggu giliran: jatah 100 per jendela, sisa server dari pesan terakhir
    while current() and running do
      local wait = math.max(0, (st.volleyUntil or 0) - os.clock())
      if volleyUsed() + n > K.VOLLEY_MAX and volleyLog[1] then
        wait = math.max(wait, K.VOLLEY_WINDOW - (os.clock() - volleyLog[1].t))
      end
      if wait <= 0 then break end
      st.status = ("Game launch limit: %.0f s until the next %d missiles"):format(wait, n)
      task.wait(math.min(wait, 0.5))
    end
    if not (current() and running) then return false end
    local t0 = os.clock()
    flog(("KIRIM G%s %d proyektil (%d launcher)"):format(tostring(st.waveNo or "?"), n, #chunk))
    st.sentAt = os.clock()
    local ok, err = pcall(Volley.FireServer, Volley, chunk)
    if not ok then note("GAGAL kirim: " .. tostring(err)) flog("GAGAL kirim: " .. tostring(err)) return false end
    -- jawaban server dicek tiap frame, paling lama 0,4 dtk
    while os.clock() - t0 < 0.4 and not (st.volleyAt and st.volleyAt >= t0) and current() and running do task.wait() end
    if not (st.volleyAt and st.volleyAt >= t0) then
      volleyLog[#volleyLog + 1] = { t = t0, n = n }
      return true
    end
    note(("volley limit, kirim ulang %d proyektil sesudah %.0f dtk"):format(n, math.max(0, (st.volleyUntil or 0) - os.clock())))
  end
  return false
end
-- tunggu isi kiriman benar-benar meluncur. Jam "macet" berhenti selama server mengunci volley.
-- Hasil: entri yang belum meluncur tapi launchernya masih siap (untuk dikirim ulang).
local function launchedSince(e, base)
  local l = e.launcher
  return (st.launched[l] or 0) > base.flights[l] or (l:GetAttribute("ReloadingUntil") or 0) ~= base.reload[l]
    or l:GetAttribute("MissileLoaded") == false
end
local function waitQueue(chunk, base, since)
  local t0, lastMove, lastDone = os.clock(), os.clock(), -1
  -- kunci yang terjadi sejak kiriman pertama baris ini (juga saat bagian PARALEL berikutnya masih dikirim)
  local done, sawLock = 0, (st.volleyAt or -math.huge) >= (since or math.huge)
  while current() and running do
    done = 0
    for _, e in ipairs(chunk) do
      if launchedSince(e, base) then done = done + 1 end
    end
    if done >= #chunk then break end
    local locked = (st.volleyUntil or 0) > os.clock()
    sawLock = sawLock or locked
    if done ~= lastDone or locked then lastDone, lastMove = done, os.clock() end
    if os.clock() - lastMove > (done == 0 and K.QUEUE_FIRST or K.QUEUE_STALL) or os.clock() - t0 > K.QUEUE_MAX then break end
    st.status = ("Wave %s: %d/%d launchers fired%s"):format(tostring(st.waveNo or "?"), done, #chunk,
      locked and (" (server kunci volley %.0f dtk)"):format((st.volleyUntil or 0) - os.clock()) or "")
    task.wait(0.1)
  end
  -- kirim ulang hanya kalau server sempat mengunci (antrean batal); tanpa kunci = deteksi meleset, bukan batal
  local left = {}
  for _, e in ipairs(chunk) do
    if sawLock and not launchedSince(e, base) and launcherReady(e.launcher) then left[#left + 1] = e end
  end
  flog(("KELUAR G%s %d/%d launcher dalam %.1f dtk%s, kirim ulang %d"):format(
    tostring(st.waveNo or "?"), done, #chunk, os.clock() - t0, sawLock and " (sempat dikunci)" or "", #left))
  return left
end
-- launcher yang di server keluar satu per satu (drone & cruise, ~2/dtk per antrean): hanya ini yang dipecah PARALEL.
-- Balistik sudah keluar hampir seketika; kalau ikut dipecah malah lebih sering kena kunci volley.
local SLOW = {}
for _, g in ipairs({ GROUP.shahed, GROUP.shahed236, GROUP.karrar, GROUP.cruise }) do
  for _, t in ipairs(g) do SLOW[t] = true end
end
local function hasSlow(chunk)
  for _, e in ipairs(chunk) do if SLOW[e.launcher:GetAttribute("RoadTemplateName")] then return true end end
  return false
end
-- bagi entri ke k bagian dengan bobot proyektil kurang lebih sama (launcher 2 tembakan = 2)
local function splitChunk(chunk, k)
  local parts, load = {}, {}
  for i = 1, math.max(1, math.min(k, #chunk)) do parts[i], load[i] = {}, 0 end
  for _, e in ipairs(chunk) do
    local best = 1
    for i = 2, #parts do if load[i] < load[best] then best = i end end
    parts[best][#parts[best] + 1] = e
    load[best] = load[best] + entryWeight(e)
  end
  return parts
end
-- satu kiriman: kirim (PARALEL) -> tunggu antrean habis -> yang tidak keluar dikirim ulang dulu (urutan baris tetap)
local function sendBarrage(entries, from, to, final)
  local chunk = {}
  for j = from, to do chunk[#chunk + 1] = entries[j] end
  if #chunk == 0 or not (current() and running) then return 0 end
  local n, base = weightOf(chunk), { flights = {}, reload = {} }
  for _, e in ipairs(chunk) do
    base.flights[e.launcher] = st.launched[e.launcher] or 0
    base.reload[e.launcher] = e.launcher:GetAttribute("ReloadingUntil") or 0
  end
  local refused, sentAt = {}, os.clock()
  for _, part in ipairs(splitChunk(chunk, hasSlow(chunk) and K.PARALLEL or 1)) do
    if not sendAccepted(part, weightOf(part)) then
      for _, e in ipairs(part) do refused[#refused + 1] = e end
    end
  end
  local left = (#refused < #chunk) and waitQueue(chunk, base, sentAt) or {}
  for _, e in ipairs(refused) do left[#left + 1] = e end   -- tidak diterima server = belum meluncur
  for try = 1, final and K.RESENDS or 0 do
    if #left == 0 or not (current() and running) then break end
    flog(("KIRIM ULANG %d/%d: %d launcher yang ditolak"):format(try, K.RESENDS, #left))
    local again, b, at = left, { flights = {}, reload = {} }, os.clock()
    for _, e in ipairs(again) do b.flights[e.launcher], b.reload[e.launcher] = st.launched[e.launcher] or 0, e.launcher:GetAttribute("ReloadingUntil") or 0 end
    if sendAccepted(again, weightOf(again)) then left = waitQueue(again, b, at) end
  end
  if #left > 0 then
    if final then
      note(("%d launcher tetap tidak meluncur, dilewati"):format(#left))
    else
      -- jangan menahan baris berikut: ditembak sesudah baris hyper (atau di akhir putaran)
      st.tail = st.tail or {}
      for _, e in ipairs(left) do st.tail[#st.tail + 1] = e end
      note(("G%s: %d launcher tidak meluncur, ditembak sesudah hypersonic"):format(tostring(st.waveNo or "?"), #left))
    end
  end
  return n - weightOf(left)
end
-- tembak sekali semua yang tadi gagal keluar (dibagi per 99); gagal lagi = dilewati
local function fireTail()
  local list = {}
  for _, e in ipairs(st.tail or {}) do
    if e.launcher.Parent and launcherReady(e.launcher) then list[#list + 1] = e end
  end
  st.tail = {}
  if #list == 0 then return 0 end
  st.waveNo = "ulang"
  flog(("ULANG %d launcher yang tadi gagal keluar"):format(#list))
  local sent, i = 0, 1
  while i <= #list and current() and running do
    local j, sum = i, 0
    while j <= #list and sum + entryWeight(list[j]) <= K.BARRAGE_LIMIT do
      sum, j = sum + entryWeight(list[j]), j + 1
    end
    sent = sent + sendBarrage(list, i, j - 1, true)
    i = j
  end
  note(("ULANG: %d proyektil yang tadi gagal keluar"):format(sent))
  return sent
end
-- ===== ANTI KAPAL: kapal musuh masuk jarak -> Coastal (Yakhont) / ASBM langsung ditembak =====
K.SHIP_FILE = "bc_attack_antikapal.txt"
K.SHIP_TEMPLATES = { "CoastalLauncher", "ASBMLauncher" }
K.SHIP_RANGE = { CoastalLauncher = { 100, 1500 } }   -- batas game; ASBM tanpa batas
K.SHIP_PER_TARGET = 6      -- misil per kapal sekali tembak (1 Coastal = 6 tabung)
K.SHIP_COOLDOWN = 20       -- dtk sebelum kapal yang sama ditembak lagi
K.SHIP_TICK = 1
st.antiShip, st.shipRange = false, 1500
pcall(function()
  if isfile(K.AIM_FILE) then
    local v = readfile(K.AIM_FILE):match("%a+")
    if K.AIM_NEXT[v] then st.aimMode = v end
  end
end)
pcall(function()
  if not isfile(K.SHIP_FILE) then return end
  local on, r = readfile(K.SHIP_FILE):match("^(%d)%s+(%d+)")
  st.antiShip, st.shipRange = on == "1", tonumber(r) or 1500
end)
local function enemyShips()
  local list, ships = {}, workspace:FindFirstChild("Ships")
  local skip = { total = 0, sekutu = 0, pvp = 0, selam = 0 }
  local allies = "," .. tostring(lp:GetAttribute("AlliedUserIds") or "") .. "," .. tostring(lp:GetAttribute("CoopLinks") or "") .. ","
  for _, sh in ipairs(ships and ships:GetChildren() or {}) do
    local owner, state, motion = sh:GetAttribute("OwnerUserId"), sh:GetAttribute("ShipState"), sh:GetAttribute("ShipMotion")
    local mine = owner == lp.UserId and sh:GetAttribute("Faction") ~= "Hostile"
    local submerged = sh:GetAttribute("Submarine") == true and typeof(motion) == "Vector3" and motion.Z > 1.5
    if not mine and sh:GetAttribute("Destroyed") ~= true then skip.total = skip.total + 1 end
    if not mine and allies:find("," .. tostring(owner) .. ",", 1, true) then skip.sekutu = skip.sekutu + 1 end
    if not mine and submerged then skip.selam = skip.selam + 1 end
    if not mine and not allies:find("," .. tostring(owner) .. ",", 1, true) and sh:GetAttribute("Destroyed") ~= true
      and typeof(state) == "Vector3" and not submerged then
      local p = owner and Players:GetPlayerByUserId(owner)
      local open = not p or st.warActive(owner)
      if not open then skip.pvp = skip.pvp + 1 end
      if open then
        local ok, cf = pcall(sh.GetPivot, sh)
        list[#list + 1] = { ship = sh, pos = Vector2.new(state.X, state.Y), y = ok and cf.Position.Y or 0,
          who = p and (tostring(p:GetAttribute("CountryName") or "") ~= "" and p:GetAttribute("CountryName") or p.DisplayName) or "musuh" }
      end
    end
  end
  return list, skip
end
-- alasan anti kapal diam: dicatat sekali tiap alasannya berubah
local function shipWhy(msg)
  if msg == st.shipWhy then return end
  st.shipWhy = msg
  if msg then note("ANTI KAPAL " .. msg) flog("ANTI KAPAL " .. msg) end
end
-- launcher anti kapal milik sendiri: jumlah & kenapa tidak siap
local function shipLauncherInfo()
  local now, c = workspace:GetServerTimeNow(), { Coastal = 0, ASBM = 0, hancur = 0, stok = 0, reload = 0 }
  for l in pairs(myLaunchers()) do
    local t = l:GetAttribute("RoadTemplateName")
    if l.Parent == Placed and (t == "CoastalLauncher" or t == "ASBMLauncher") then
      c[t == "CoastalLauncher" and "Coastal" or "ASBM"] = c[t == "CoastalLauncher" and "Coastal" or "ASBM"] + 1
      if l:GetAttribute("Destroyed") == true or l:GetAttribute("UnderConstruction") == true then c.hancur = c.hancur + 1
      elseif l:GetAttribute("AwaitingMissileStock") == true then c.stok = c.stok + 1
      elseif (l:GetAttribute("ReloadingUntil") or 0) > now or l:GetAttribute("MissileLoaded") == false then c.reload = c.reload + 1 end
    end
  end
  return c
end
local shipHit = setmetatable({}, { __mode = "k" })   -- kapal -> os.clock terakhir ditembak
local function antiShipTick(waitTurn)   -- waitTurn: dipanggil runPlan sesudah baris hyper, tunggu jatah volley
  if not (st.antiShip and current()) then shipWhy(nil) return end
  if not st.warsMode() and lp:GetAttribute("PvpEnabled") ~= true then shipWhy("diam: PVP kamu mati") return end
  local function turnFree(n)
    local t0 = os.clock()
    while current() do
      if (st.volleyUntil or 0) <= os.clock() and volleyUsed() + n <= K.VOLLEY_MAX then return true end
      if not waitTurn or os.clock() - t0 > 25 then return false end
      task.wait(0.25)
    end
    return false
  end
  if not turnFree(1) then return end
  local targets, skip = enemyShips()
  if #targets == 0 then
    shipWhy(("diam: tidak ada kapal musuh yang bisa ditembak (terlihat %d, sekutu %d, PVP mati %d, menyelam %d)")
      :format(skip.total, skip.sekutu, skip.pvp, skip.selam))
    return
  end
  local launchers = readyLaunchers(K.SHIP_TEMPLATES, {})
  if #launchers == 0 then
    local c = shipLauncherInfo()
    shipWhy(c.Coastal + c.ASBM == 0 and "diam: kamu tidak punya Coastal / ASBM"
      or ("diam: Coastal %d, ASBM %d, tapi tidak ada yang siap (stok kosong %d, reload %d, hancur %d)")
        :format(c.Coastal, c.ASBM, c.stok, c.reload, c.hancur))
    return
  end
  local entries, used, hit = {}, {}, {}
  for _, t in ipairs(targets) do
    if os.clock() - (shipHit[t.ship] or -math.huge) >= K.SHIP_COOLDOWN then
      local n, point = 0, Vector3.new(t.pos.X, t.y, t.pos.Y)
      for _, l in ipairs(launchers) do
        if n >= K.SHIP_PER_TARGET then break end
        local ok, cf = pcall(l.GetPivot, l)
        local r = K.SHIP_RANGE[l:GetAttribute("RoadTemplateName")]
        local d = ok and (Vector2.new(cf.Position.X, cf.Position.Z) - t.pos).Magnitude
        if not used[l] and d and d >= (r and r[1] or 0) and d <= math.min(st.shipRange, r and r[2] or math.huge) then
          used[l] = true
          local shots = math.min(shotsOf(l), K.SHIP_PER_TARGET - n)
          if SEPARATE[l:GetAttribute("RoadTemplateName")] then
            for _ = 1, shots do entries[#entries + 1] = { launcher = l, point = point } end
          else
            shots = 1
            entries[#entries + 1] = { launcher = l, point = point }
          end
          n = n + shots
        end
      end
      if n > 0 then hit[#hit + 1] = { t = t, n = n } end
    end
  end
  if #entries == 0 then
    -- terdekat dari launcher siap mana pun (Coastal maks 1500 stud dari game)
    local best = math.huge
    for _, t in ipairs(targets) do
      for _, l in ipairs(launchers) do
        local ok, cf = pcall(l.GetPivot, l)
        if ok then best = math.min(best, (Vector2.new(cf.Position.X, cf.Position.Z) - t.pos).Magnitude) end
      end
    end
    local onlyCoastal = true
    for _, l in ipairs(launchers) do if l:GetAttribute("RoadTemplateName") ~= "CoastalLauncher" then onlyCoastal = false end end
    shipWhy(("diam: %d kapal musuh, terdekat %.0f stud%s"):format(#targets, best,
      onlyCoastal and " (Coastal hanya 100-1500 stud, ASBM siap 0)" or " (di luar jarak / jeda 20 dtk per kapal)"))
    return
  end
  if not turnFree(#entries) then return end
  st.shipFireAt = os.clock()
  local ok = pcall(Volley.FireServer, Volley, entries)
  if not ok then return end
  volleyLog[#volleyLog + 1] = { t = os.clock(), n = #entries }
  st.shipWhy = nil
  for _, h in ipairs(hit) do
    shipHit[h.t.ship] = os.clock()
    local kind = h.t.ship:GetAttribute("ShipKind") or h.t.ship.Name
    note(("ANTI KAPAL: %d misil -> %s (%s)"):format(h.n, tostring(kind), h.t.who))
    flog(("ANTI KAPAL %d misil -> %s milik %s"):format(h.n, tostring(kind), h.t.who))
  end
end
task.spawn(function()
  while current() do
    if running and st.reserveSlbm then
      shipWhy(st.antiShip and "menunggu: menembak sesudah baris hyper" or nil)
    else
      pcall(antiShipTick)
    end
    task.wait(K.SHIP_TICK)
  end
end)

-- ===== cadangan kapal: tutup kekurangan launcher darat (rusak / repair / reload) =====
-- Sama dengan tombol fire kapal di game: NavalRemotes.Fire {ships={kapal}, weapon, target, rounds=1}
-- per sasaran. Hanya kapal sendiri yang aktif, tidak hancur, masih punya amunisi, dan sasaran dalam jangkauan.
local function shipPos(ship)
  local s = ship:GetAttribute("ShipState")
  if typeof(s) == "Vector3" then return Vector2.new(s.X, s.Y) end
  local ok, cf = pcall(ship.GetPivot, ship)
  return ok and Vector2.new(cf.Position.X, cf.Position.Z) or nil
end

local function navyShooters(only)
  local list, ships = {}, workspace:FindFirstChild("Ships")
  for _, ship in ipairs(ships and ships:GetChildren() or {}) do
    local readiness = ship:GetAttribute("Readiness")
    if ship:GetAttribute("OwnerUserId") == lp.UserId and ship:GetAttribute("Destroyed") ~= true
      and (readiness == nil or readiness == "Active") then
      local motion = ship:GetAttribute("ShipMotion")
      local submerged = ship:GetAttribute("Submarine") == true and typeof(motion) == "Vector3" and motion.Z > 1.5
      for _, w in ipairs(K.NAVY_WEAPONS) do
        local ammo = tonumber(ship:GetAttribute("Ammo_" .. w)) or 0
        -- aturan game: Tomahawk tidak bisa dari kapal selam yang menyelam; SLBM/CPS boleh dari kapal mana pun (Zumwalt)
        if ammo > 0 and weaponOn("n:kapal") and not (w == "Tomahawk" and submerged) and (not only or only(w)) then
          list[#list + 1] = { ship = ship, weapon = w, ammo = ammo, pos = shipPos(ship) }
        end
      end
    end
  end
  return list
end

local function navyFire(count, aim, only)
  local remotes = RS:FindFirstChild("NavalRemotes")
  local fire = remotes and remotes:FindFirstChild("Fire")
  if count <= 0 or not fire then return 0 end
  local shooters, sent = navyShooters(only), 0
  for _ = 1, count do
    if not (current() and running) then break end
    local point = aim()
    if not point then break end
    local pick
    for _, s in ipairs(shooters) do
      local range = K.NAVY_RANGE[s.weapon]
      local d = s.pos and (s.pos - Vector2.new(point.X, point.Z)).Magnitude
      if s.ammo > 0 and d and d >= range[1] and d <= range[2] then pick = s break end
    end
    if not pick then break end
    local ok = pcall(fire.FireServer, fire, { ships = { pick.ship }, weapon = pick.weapon, target = point, rounds = 1 })
    if ok then pick.ammo, sent = pick.ammo - 1, sent + 1 end
  end
  return sent
end
-- PESAWAT: tiap gelombang, tiap pesawatmu yang punya amunisi senjata yang dicentang menembak 1 ke sasaran berikutnya
-- (sama dengan tombol CRUISE MISSILE / ALBM / JDAM di game: HeliRemotes.Order {action, units, target, rounds = 1})
local AIR_KINDS = { { "a:Cruise", "Cruise", "Cruise" }, { "a:ALBM", "ALBM", "Ballistic" }, { "a:JDAM", "JDAM", "Bomb" } }
local struck = setmetatable({}, { __mode = "k" })   -- jet -> { ammo = ticked ammo when ordered, at = clock }
local function tickedAmmo(jet)
  local ammo, carries = 0, false
  for _, k in ipairs(AIR_KINDS) do
    if weaponOn(k[1]) and (tonumber(jet:GetAttribute("AmmoMax_" .. k[2])) or 0) > 0 then
      carries = true
      ammo = ammo + (tonumber(jet:GetAttribute("Ammo_" .. k[2])) or 0)
    end
  end
  return ammo, carries
end
local function airFire(aim)
  if st.jets and st.jets.on then return 0 end   -- the Jets tab commands them
  local remotes = RS:FindFirstChild("HeliRemotes")
  local order = remotes and remotes:FindFirstChild("Order")
  local folder = workspace:FindFirstChild("Helicopters")
  if not (order and folder) then return 0 end
  local any = false
  for _, k in ipairs(AIR_KINDS) do any = any or weaponOn(k[1]) end
  if not any then return 0 end
  local sent = 0
  for _, jet in ipairs(folder:GetChildren()) do
    if not (current() and running) then break end
    if jet:GetAttribute("OwnerUserId") == lp.UserId and jet:GetAttribute("Destroyed") ~= true then
      for _, k in ipairs(AIR_KINDS) do
        if weaponOn(k[1]) and (tonumber(jet:GetAttribute("Ammo_" .. k[2])) or 0) > 0 then
          local point = aim()
          if not point then return sent end
          if pcall(order.FireServer, order, { action = k[3], units = { jet }, target = point, rounds = 1 }) then
            sent = sent + 1
            struck[jet] = { ammo = (tickedAmmo(jet)), at = os.clock() }
          end
          break   -- one order per aircraft per wave
        end
      end
    end
  end
  return sent
end
-- JET: ALBM otomatis + pulang ke pangkalan saat amunisi yang dicentang habis
-- Loadout = jendela Loadout game: HeliRemotes.Base(pangkalan, "Loadout", HomeSpot, kode). ALBM (kode B) hanya muat di
-- stasiun 3 dan 9 = F-35B (JetWeapons). Stasiun lain tetap seperti sekarang; misil baru dimuat di pangkalan (1 tiap 3 dtk).
K.JET_EVERY = 60
K.JET_STRIKE_MAX = 90   -- seconds after a strike order before a jet is sent back over its base anyway
local function isF35(jet)
  local k = tostring(jet:GetAttribute("HeliKind") or "")
  return k == "F35B" or k == "F" or k:find("F%-35") ~= nil
end
local function withAlbm(code)
  local st9 = {}
  for n, c in tostring(code or "2A3J4J5A6G7A8J9J10A"):gmatch("(%d+)(%u)") do st9[tonumber(n)] = c end
  if st9[3] == "B" and st9[9] == "B" then return nil end
  st9[3], st9[9] = "B", "B"
  local keys, out = {}, {}
  for n in pairs(st9) do keys[#keys + 1] = n end
  table.sort(keys)
  for _, n in ipairs(keys) do out[#out + 1] = n .. st9[n] end
  return table.concat(out)
end
local returned = setmetatable({}, { __mode = "k" })
local function jetTick(equip)
  if st.jets and st.jets.on then return end
  local remotes = RS:FindFirstChild("HeliRemotes")
  local base, order = remotes and remotes:FindFirstChild("Base"), remotes and remotes:FindFirstChild("Order")
  local folder = workspace:FindFirstChild("Helicopters")
  if not (folder and order) then return end
  for _, jet in ipairs(folder:GetChildren()) do
    if jet:GetAttribute("OwnerUserId") == lp.UserId and jet:GetAttribute("Destroyed") ~= true then
      -- 1. ALBM on every F-35B
      if equip and base and isF35(jet) then
        local code = withAlbm(jet:GetAttribute("JetLoadout"))
        local home, spot = jet:FindFirstChild("HomeBase"), tonumber(jet:GetAttribute("HomeSpot"))
        if code and home and home:IsA("ObjectValue") and home.Value and spot then
          if pcall(base.FireServer, base, home.Value, "Loadout", spot, code) then
            note(("jet %s: loadout ALBM (%s)"):format(jet.Name, code))
          end
          task.wait(0.4)   -- remote rate 3/s
        end
      end
      -- 2. out of every ticked air weapon: straight back to base (once, until it has ammo again)
      -- only jets that carry a ticked strike weapon (AmmoMax_ > 0) and are in the air (HeliMode Flying / Hover):
      -- parked jets keep reloading, fighters on a CAP / escort flight plan (air-to-air only) keep flying
      local ammo, carries = tickedAmmo(jet)
      local mode = jet:GetAttribute("HeliMode")
      local flying = mode == "Flying" or mode == "Hover"
      if carries and flying and ammo <= 0 and not returned[jet] then
        struck[jet] = nil
        if pcall(order.FireServer, order, { action = "Return", units = { jet } }) then
          returned[jet] = true
          note(("jet %s: amunisi habis, pulang ke pangkalan"):format(jet.Name))
        end
      elseif struck[jet] and flying and ammo > 0 and (ammo < struck[jet].ammo or os.clock() - struck[jet].at > K.JET_STRIKE_MAX) then
        -- its missile is out (or the strike took too long): wait over its own base for the next wave
        local home = jet:FindFirstChild("HomeBase")
        local okPos, pos = pcall(function() return home.Value:GetPivot().Position end)
        if okPos and pos and pcall(order.FireServer, order, { action = "Move", orders = { { unit = jet, position = pos } } }) then
          note(("jet %s: sisa amunisi %d, menunggu di atas pangkalan"):format(jet.Name, ammo))
        end
        struck[jet] = nil
      elseif ammo > 0 then
        returned[jet] = nil
      end
    end
  end
end
task.spawn(function()
  local lastEquip = -math.huge
  while current() do
    local equip = weaponOn("a:ALBM") and os.clock() - lastEquip >= K.JET_EVERY
    if equip then lastEquip = os.clock() end
    pcall(jetTick, equip)
    task.wait(5)
  end
end)
-- SLBM (CPS di Zumwalt) khusus baris hyper; cadangan / ikut serang memakai senjata kapal lainnya
local function onlySlbm(w) return w == "SLBM" end
local function backupWeapon(w) return not (st.reserveSlbm and w == "SLBM") end

-- Satu gelombang: sisa gelombang sebelumnya (carry) + launcher gelombang ini.
-- Tembak per 99. Kalau totalnya lewat 99, sisanya TIDAK ditembak sendiri tapi ikut barrage gelombang
-- berikutnya (contoh: 104 -> 99 sekarang, 5 ikut 12 hypers = 17). Gelombang terakhir menembak semuanya.
local function fireWave(index, wave, aim, used, carry, isLast)
  local entries, summary = carry, {}
  local fromCarry, short, slbmWant = #carry, 0, 0
  for _, part in ipairs(wave.parts) do
    local got = buildPart(part, aim, used, entries)
    if part.sisa then
      local n = 0
      for _, e in ipairs(carry) do n = n + entryWeight(e) end
      summary[#summary + 1] = ("sisa %d proyektil"):format(n)
    elseif part.all then
      summary[#summary + 1] = ("%s %d (semua)"):format(part.name, got)
      if part.hyper then slbmWant = K.ALL_COUNT end
    else
      summary[#summary + 1] = ("%s %d/%d"):format(part.name, got, part.count)
      if part.hyper then slbmWant = slbmWant + (part.count - got) else short = short + (part.count - got) end
    end
  end
  -- batas game = 99 SASARAN per kiriman (launcher 2 tembakan = 2 sasaran)
  local weight = entryWeight
  local limit, sent, i, total = K.BARRAGE_LIMIT, 0, 1, 0
  for _, e in ipairs(entries) do total = total + weight(e) end
  local overflow = total > limit
  while current() and running do
    local j, sum = i, 0
    while j <= #entries and sum + weight(entries[j]) <= limit do sum, j = sum + weight(entries[j]), j + 1 end
    if j > #entries then break end      -- sisanya kurang dari satu kiriman penuh
    sent = sent + sendBarrage(entries, i, j - 1)
    i = j
    task.wait(K.CHUNK_GAP)
  end
  local rest, nextCarry = #entries - i + 1, {}
  if rest > 0 and overflow and not isLast then
    for j = i, #entries do nextCarry[#nextCarry + 1] = entries[j] end
  elseif rest > 0 and current() and running then
    sent = sent + sendBarrage(entries, i, #entries)
  end
  -- baris hyper: SLBM/CPS kapal ikut ("semua" = semua amunisi SLBM, angka = tutup kekurangan hypersonic darat)
  local slbm = 0
  if slbmWant > 0 and current() and running then
    slbm = navyFire(math.min(slbmWant, K.ALL_COUNT), aim, onlySlbm)
    if slbmWant < K.ALL_COUNT then short = short + (slbmWant - slbm) end
  end
  local navy = (st.navyMode ~= "off" and short > 0 and current() and running) and navyFire(short, aim, backupWeapon) or 0
  if st.navyMode == "ikut" and current() and running then
    local extra = 0
    for _ in ipairs(navyShooters(backupWeapon)) do extra = extra + 1 end
    navy = navy + navyFire(extra, aim, backupWeapon)
  end
  local air = (current() and running) and airFire(aim) or 0
  note(("G%d: %s | tembak %d%s%s%s"):format(index, table.concat(summary, ", "), sent,
    fromCarry > 0 and (" (+%d sisa sebelumnya)"):format(fromCarry) or "",
    #nextCarry > 0 and (", %d ikut gelombang berikut"):format(#nextCarry) or "",
    short > 0 and (" | kurang %d, kapal %d"):format(short, navy) or "")
    .. (slbm > 0 and (" | SLBM kapal %d"):format(slbm) or "") .. (air > 0 and (" | pesawat %d"):format(air) or ""))
  return sent + navy + slbm + air, nextCarry
end

-- satu putaran = semua baris dari atas ke bawah. Mode ulang: putar terus sampai BERHENTI ditekan.
-- cek awal: baris yang tidak punya launcher / stok sama sekali dicatat (biar ketahuan sebelum perang)
local function precheck(waves)
  local empty = {}
  st.reserveSlbm = false
  for i, wave in ipairs(waves) do
    for _, part in ipairs(wave.parts) do
      if part.hyper then st.reserveSlbm = true end
      if not part.sisa then
        local _, total = shotsReady(part.templates, {})
        if part.hyper then
          for _, sh in ipairs(navyShooters(onlySlbm)) do total = total + sh.ammo end
        end
        if total == 0 then empty[#empty + 1] = ("G%d %s"):format(i, part.name) end
      end
    end
  end
  note(#empty > 0 and ("Cek rencana: KOSONG " .. table.concat(empty, ", ")) or "Cek rencana: semua baris punya launcher")
end

local function runPlan(waves, gap)
  st.wavesDone = 0
  local round, done = 0, 0               -- done: whole waves that really fired something
  st.stopReason = nil
  flog(("=== SERANG %s, %d baris: %s"):format(tostring(st.enemyName or st.enemyUid or "titik peta"), #waves,
    table.concat((function() local t = {} for _, w in ipairs(waves) do t[#t + 1] = w.text end return t end)(), " / ")))
  precheck(waves)
  if st.enemyUid and st.camLock and st.holdCam then pcall(st.holdCam) end
  repeat
    round = round + 1
    local fired, used, carry = 0, {}, {}   -- used: launcher yang sudah dipakai di putaran ini
    st.tail = {}                           -- yang gagal keluar putaran ini (ditembak sesudah baris hyper)
    for i, wave in ipairs(waves) do
      enemyGone()
      if not (current() and running) then break end
      st.status = ("Wave %d, line %d/%d: %s"):format(done + 1, i, #waves, wave.text)
      waitReady(i, wave, used)
      if not (current() and running) then break end
      st.waveNo = i
      local aim, _, phase = makeAim(done + 1)   -- daftar sasaran disegarkan tiap gelombang (bangunan hancur dilewati)
      if phase then note(("G%d sasaran: %s"):format(i, phase)) end
      local sent
      sent, carry = fireWave(i, wave, aim, used, carry, i == #waves)
      -- sesudah semua hypersonic keluar: yang tadi gagal keluar, lalu anti kapal
      local hyperLine = false
      for _, part in ipairs(wave.parts) do if part.hyper then hyperLine = true end end
      if hyperLine and current() and running then sent = sent + fireTail() end
      if hyperLine and st.antiShip and current() and running then pcall(antiShipTick, true) end
      fired = fired + sent
      if sent > 0 and (i < #waves or st.loop) then task.wait(gap) end
    end
    if current() and running then fired = fired + fireTail() end   -- tanpa baris hyper / gagal sesudahnya
    if fired > 0 then done = done + 1 st.wavesDone = done end
    if st.loop and fired == 0 and current() and running then
      st.status = ("Wave %d: everything is reloading, %d s..."):format(done + 1, K.IDLE_WAIT)
      task.wait(K.IDLE_WAIT)
    end
  until not (st.loop and current() and running)
  if st.releaseCam then pcall(st.releaseCam) end
  if st.stopReason then note("BERHENTI: " .. st.stopReason) end
  st.status = st.stopReason and ("Stopped by itself: " .. st.stopReason)
    or (running and "Finished." or "Stopped.")
  running = false
end

-- ===== auto repair: launcher rudal & AD milik sendiri yang hancur =====
-- Sama dengan tombol Rebuild di game (BuildingRepairRemotes.RepairBuilding). Biaya ditanggung seperti biasa;
-- kalau uang kurang, server menolak dan alasannya tampil di panel.
local repairAsked = {}
function st.fighting()   -- at war, or shot at in the last minutes; servers without the war rules always count
  local now = os.clock()
  local hot = not st.warsMode() or lp:GetAttribute("CombatLogWarning") == true or tostring(lp:GetAttribute("WarEnemyUserIds") or "") ~= ""
  for _, w in ipairs(st.wars or {}) do hot = hot or w.state == "Active" end
  if hot then st.foughtAt = now end
  return st.foughtAt ~= nil and now - st.foughtAt < 180   -- three more minutes for what was hit last
end
local function autoRepairOnce()
  local remotes = RS:FindFirstChild("BuildingRepairRemotes")
  -- RepairAll = tombol "Repair All" game: semua bangunan sendiri yang hancur sekaligus (biaya seperti biasa)
  local all = remotes and remotes:FindFirstChild("RepairAll")
  if all then
    local broken = 0
    for _, b in ipairs(Mine.list()) do
      if b:GetAttribute("PlacementOwnerUserId") == lp.UserId and b:GetAttribute("Destroyed") == true and b:GetAttribute("UnderRepair") ~= true then
        broken = broken + 1
      end
    end
    if broken > 0 and pcall(all.FireServer, all) then
      st.repairMsg = os.date("%H:%M:%S ") .. ("repairing %d destroyed buildings"):format(broken)
    end
    return
  end
  local repair = remotes and remotes:FindFirstChild("RepairBuilding")
  if not repair then return end
  local now, asked = os.clock(), 0
  for _, b in ipairs(Mine.list()) do
    local t = b:IsA("Model") and b:GetAttribute("RoadTemplateName")
    if t and (LAUNCHER_TEMPLATES[t] or AD_TEMPLATES[t]) and b:GetAttribute("PlacementOwnerUserId") == lp.UserId
      and b:GetAttribute("Destroyed") == true and b:GetAttribute("UnderRepair") ~= true
      and now - (repairAsked[b] or -math.huge) >= K.REPAIR_RETRY then
      repairAsked[b] = now
      if pcall(repair.FireServer, repair, b) then asked = asked + 1 end
    end
  end
  if asked > 0 then st.repairMsg = os.date("%H:%M:%S ") .. ("repair asked for %d buildings"):format(asked) end
end
do
  local remotes = RS:FindFirstChild("BuildingRepairRemotes")
  local result = remotes and remotes:FindFirstChild("RepairResult")
  if result then
    table.insert(conns, result.OnClientEvent:Connect(function(ok, msg)
      if not ok and msg then st.repairMsg = "Repair refused: " .. tostring(msg) end
    end))
  end
end
task.spawn(function()
  while current() do
    if st.repair and st.fighting() then pcall(autoRepairOnce) end
    task.wait(K.REPAIR_EVERY)
  end
end)

-- ===== menyerah otomatis =====
-- Sama dengan tombol Surrender di War Room (WarRemotes.Action "surrender"): musuh langsung menang, tidak bisa dibatalkan.
-- Dipicu kalau skor perang musuh - skor kita >= st.surrenderGap. Hanya pemimpin pihakmu yang bisa menyerah (aturan game).
K.SURRENDER_FILE = "bc_attack_surrender.txt"
st.surrender, st.surrenderGap, st.surrenderMsg, st.surrenderSent = false, 60, "", {}
pcall(function()
  if not isfile(K.SURRENDER_FILE) then return end
  local on, g = readfile(K.SURRENDER_FILE):match("^(%d)%s+(%d+)")
  st.surrender, st.surrenderGap = on == "1", tonumber(g) or 60
end)
do
  local war = RS:FindFirstChild("WarRemotes")
  local action, state = war and war:FindFirstChild("Action"), war and war:FindFirstChild("State")
  if action and state then
    table.insert(conns, state.OnClientEvent:Connect(function(data)
      if type(data) ~= "table" then return end
      local r = data.result
      if type(data.wars) == "table" then st.wars, st.warAt = data.wars, os.clock() end
      if type(r) == "table" and r.op == "targets" and type(r.data) == "table" and type(r.data.list) == "table" then
        local by = {}
        for _, t in ipairs(r.data.list) do if t.userId then by[t.userId] = t end end
        st.warTargets = by
      elseif type(r) == "table" and r.op == "declare" then
        st.warMsg = r.ok and "" or tostring(r.message or "The game refused the war.")
        st.declaring = false
        if not r.ok then st.armed = false end
        note("declare war: " .. (r.ok and "ok" or st.warMsg))
      end
      if type(r) == "table" and r.op == "surrender" then
        st.surrenderMsg = os.date("%H:%M:%S ") .. (r.ok and "surrender accepted, the war is over" or ("surrender refused: " .. tostring(r.message)))
        note("auto surrender: " .. st.surrenderMsg)
      end
      if not st.surrender or type(data.wars) ~= "table" then return end
      for _, w in ipairs(data.wars) do
        local side = w.side
        local other = side == "attacker" and "defender" or "attacker"
        local sc = type(w.score) == "table" and w.score or {}
        local mine, theirs = tonumber(sc[side]) or 0, tonumber(sc[other]) or 0
        if w.id and side and theirs - mine >= st.surrenderGap and not st.surrenderSent[w.id] then
          st.surrenderSent[w.id] = true
          st.surrenderMsg = os.date("%H:%M:%S ") .. ("score %d - %d, surrendering..."):format(mine, theirs)
          note("auto surrender: " .. st.surrenderMsg)
          pcall(action.FireServer, action, "surrender", { warId = w.id })
          st.stopReason, running = "menyerah otomatis", false
        end
      end
    end))
    function st.declare(uid, objective)
      st.declaring, st.warMsg, st.armed = true, "", true   -- armed: the attack starts by itself when the war becomes active
      pcall(action.FireServer, action, "declare", { targetUserId = uid, objective = objective })
      task.delay(6, function() st.declaring = false end)
    end
    task.spawn(function()
      while current() do
        if st.warsMode() then
          pcall(action.FireServer, action, "requestState")
          if st.wantTargets then pcall(action.FireServer, action, "targets", {}) end
        elseif st.surrender then pcall(action.FireServer, action, "requestState") end
        task.wait(5)
      end
    end)
  end
end

-- ===== UNITS IN THE MIDDLE: enemy squads and vehicles on the main island =====
-- The game only refuses targets inside a country you are not at war with; the main island belongs to nobody.
K.MID = { x0 = -3700, x1 = 2300, z0 = -1600, z1 = 3700 }
K.MID_SPOTS = { { 1321, 1452 }, { 336, 2097 }, { 86, 1637 }, { 510, 723 }, { -1864, 1997 }, { -171, 3197 }, { -2309, 2969 }, { -1148, 3017 }, { -556, 1009 },
  { -1964, 236 }, { -1374, -842 }, { -2128, -1144 }, { 572, -940 }, { 1877, 1809 }, { -1327, 1252 }, { -1248, 1675 }, { -2975, 2390 }, { 206, 2665 }, { 590, 1281 } }
K.UNIT_OWN_GAP = 35        -- never aim this close to your own or allied troops
K.UNIT_DRIFT, K.UNIT_STILL = 3, 3   -- studs, seconds
K.UNIT_WATCH, K.UNIT_MISS = 100, 15  -- seconds until every missile has landed; studs from the aim point = it walked away
K.UNIT_FILE = "bc_attack_unit.txt"
st.unitPick, st.unitPer, st.unitWait, st.unitSkipMoving, st.unitLoop, st.unitReady = {}, 2, 20, true, false, {}
-- weapons that can be ticked: every missile and drone launcher type; missiles first, they arrive sooner
st.unitTypes = {}
for _, name in ipairs({ "Rudal", "Drone" }) do
  for _, g in ipairs(WEAPON_GROUPS) do
    if g[1] == name then for _, o in ipairs(g[2]) do st.unitTypes[#st.unitTypes + 1] = { key = o[1], name = o[2], templates = o[3], drone = name == "Drone" } end end
  end
end
pcall(function()
  local text = readfile(K.UNIT_FILE)
  if not text:find("^v1") then return end
  st.unitWeapon = {}
  for key in text:gmatch("\n([^\n]+)") do st.unitWeapon[key] = true end
end)
function st.saveUnitWeapons()
  local lines = { "v1" }
  for key in pairs(st.unitWeapon) do lines[#lines + 1] = key end
  pcall(writefile, K.UNIT_FILE, table.concat(lines, "\n"))
end
st.units, st.unitOwners, st.unitScan = {}, {}, nil
function st.isEnemy(m)   -- same rule as the game's unit labels (UnitLabel.RelationshipOf): yours, allies and game defenders are friends
  local faction, uid = m:GetAttribute("Faction"), m:GetAttribute("OwnerUserId")
  if faction == "Hostile" then return true end
  if uid == lp.UserId or faction == "Defender" then return false end
  return uid == nil or not ("," .. tostring(lp:GetAttribute("AlliedUserIds") or "") .. "," .. tostring(lp:GetAttribute("CoopLinks") or "") .. ","):find("," .. tostring(uid) .. ",", 1, true)
end
local unitSeen = {}   -- every enemy unit seen lately, by its id: only one part of the island is loaded at a time, the others are remembered
K.UNIT_REMEMBER, K.UNIT_SPOT = 180, 200   -- seconds without seeing it; a spot being looked at shows everything this close
local function unitId(m) return m:GetAttribute("SquadUid") or m:GetAttribute("TruckUid") or m end
function st.forgetUnit(m)
  local r = unitSeen[unitId(m)]
  if r and r.model.Parent == nil then unitSeen[unitId(m)] = nil end
end
function st.forgetAround(pos)   -- this place is loaded now: who is remembered here but was not there twice in a row is gone
  for id, r in pairs(unitSeen) do
    if r.model.Parent == nil and os.clock() - r.at > 100 and Vector2.new(r.pos.X - pos.X, r.pos.Z - pos.Z).Magnitude < K.UNIT_SPOT then unitSeen[id] = nil end
  end
end
local okVisual, Visual = pcall(function() return require(RS:WaitForChild("VehicleVisualState", 10)) end)
function st.unitPos(m)   -- where the unit really is. The game hides enemies nobody of yours sees and stops moving them on screen:
  if m:GetAttribute("SquadId") ~= nil then   -- a squad is where its soldiers are, not where its group was made
    for _, c in ipairs(m:GetChildren()) do if c:IsA("Model") and c:GetAttribute("Garrison") == nil then return c:GetPivot().Position end end
  elseif okVisual then                       -- a vehicle is on its route, by server time
    local ok, pos = pcall(Visual.Sample, m, workspace:GetServerTimeNow())
    if ok and typeof(pos) == "Vector3" then return pos end
  end
  return m:GetPivot().Position
end
function st.scanUnits()
  local plots, own, list, now, here = {}, {}, {}, os.clock(), {}
  local f = workspace:FindFirstChild("Plots")
  for _, p in ipairs(f and f:GetChildren() or {}) do if p:IsA("BasePart") then plots[#plots + 1] = p end end
  local function inPlot(pos)
    for _, p in ipairs(plots) do
      local l = p.CFrame:PointToObjectSpace(pos)
      if math.abs(l.X) <= p.Size.X / 2 and math.abs(l.Z) <= p.Size.Z / 2 then return true end
    end
    return false
  end
  for _, name in ipairs({ "Squads", "MilitaryTrucks" }) do
    local folder = workspace:FindFirstChild(name)
    for _, m in ipairs(folder and folder:GetChildren() or {}) do
      local uid = tonumber(m:GetAttribute("OwnerUserId")) or 0
      local ok, pos = pcall(st.unitPos, m)
      if ok and m:GetAttribute("Destroyed") ~= true then
        if not st.isEnemy(m) then own[#own + 1] = pos   -- friends: never a target, and nothing lands next to them
        elseif pos.X > K.MID.x0 and pos.X < K.MID.x1 and pos.Z > K.MID.z0 and pos.Z < K.MID.z1 and not inPlot(pos) then
          local id = unitId(m)
          local seen = unitSeen[id]
          if not seen then   -- no id: the same owner on the same spot is the same unit, loaded again
            for old, r in pairs(unitSeen) do
              if r.model.Parent == nil and r.uid == uid and r.squad == (name == "Squads") and (r.pos - pos).Magnitude <= K.UNIT_DRIFT then
                seen, unitSeen[old] = r, nil
                break
              end
            end
          end
          -- standing still = seen on the same spot for a while; a unit that just came into view is not known yet
          if not seen or (seen.pos - pos).Magnitude > K.UNIT_DRIFT then seen = { pos = pos, since = now } end
          unitSeen[id], here[id] = seen, true
          seen.model, seen.uid, seen.squad, seen.at = m, uid, name == "Squads", now
          seen.drives = m:GetAttribute("Moving") == true
          list[#list + 1] = { model = m, uid = uid, pos = pos, squad = name == "Squads", still = now - seen.since,
            moving = seen.drives or now - seen.since < K.UNIT_STILL }
        end
      end
    end
  end
  for id, r in pairs(unitSeen) do   -- not loaded right now, but seen a moment ago: still a target, where it was
    if not here[id] then
      if r.model.Parent ~= nil or r.model:GetAttribute("Destroyed") == true or not st.isEnemy(r.model) or now - r.at > K.UNIT_REMEMBER then unitSeen[id] = nil
      else list[#list + 1] = { model = r.model, uid = r.uid, pos = r.pos, squad = r.squad, still = r.at - r.since, moving = r.drives, away = true } end
    end
  end
  local by, owners = {}, {}
  for _, u in ipairs(list) do
    for _, p in ipairs(own) do if Vector2.new(p.X - u.pos.X, p.Z - u.pos.Z).Magnitude < K.UNIT_OWN_GAP then u.close = true end end
    local o = by[u.uid]
    if not o then
      local p = Players:GetPlayerByUserId(u.uid)
      local country = p and tostring(p:GetAttribute("CountryName") or "") or ""
      o = { uid = u.uid, name = country ~= "" and country or p and p.DisplayName or "Computer nation", who = p and "@" .. p.Name or nil, squads = 0, vehicles = 0 }
      by[u.uid] = o
      owners[#owners + 1] = o
    end
    if u.squad then o.squads += 1 else o.vehicles += 1 end
  end
  table.sort(owners, function(a, b) local x, y = a.squads + a.vehicles, b.squads + b.vehicles if x ~= y then return x > y end return a.name < b.name end)
  st.units, st.unitOwners, st.unitOwn, st.unitAway = list, owners, own, 0
  for _, u in ipairs(list) do if u.away then st.unitAway += 1 end end
end
K.SWEEP_MAX, K.SWEEP_EVERY = 20, 90
function st.checkAway()   -- remembered units: load the place where each stood. Missing there twice in a row = destroyed or gone, off the list
  if st.unitChecking then return end
  local now, due = os.clock(), {}
  for id, r in pairs(unitSeen) do if r.model.Parent == nil and now - r.at > 3 and now > (r.nextCheck or 0) then due[#due + 1] = { id, r } end end
  if #due == 0 then return end
  st.unitChecking = true
  local spots, there, out = 0, 0, 0
  while #due > 0 and spots < 4 and current() do
    spots += 1
    local at, group, rest = due[1][2].pos, {}, {}
    for _, d in ipairs(due) do table.insert((d[2].pos - at).Magnitude < K.UNIT_SPOT and group or rest, d) end
    due = rest
    local t0 = os.clock()
    local ok = pcall(lp.RequestStreamAroundAsync, lp, at, 4)
    local loaded = ok and os.clock() - t0 < 3.9   -- a slow server says nothing about the unit
    task.wait(1.5)
    pcall(st.scanUnits)
    for _, d in ipairs(group) do
      local id, r = d[1], d[2]
      if r.model.Parent ~= nil then r.miss, r.nextCheck, there = 0, os.clock() + 20, there + 1
      else
        r.nextCheck = os.clock() + 4
        if loaded then r.miss = (r.miss or 0) + 1 end
        if (r.miss or 0) >= 2 and unitSeen[id] == r then unitSeen[id], out = nil, out + 1 end
      end
    end
  end
  if out > 0 then pcall(st.scanUnits) end
  if out + there > 0 then flog(("CEK UNIT: %d masih ada, %d hilang dari daftar"):format(there, out)) end
  st.unitChecking = false
end
st.sweepAt, st.sweepLive = 0, 0
function st.sweepUnits()   -- ask the game for the parts of the island where troops usually stand; the list fills while this runs
  if st.unitScan or st.sweepLive > 0 then return end
  st.unitScan = 0
  local t0, sent, done = os.clock(), 0, 0
  for _ = 1, 4 do
    st.sweepLive += 1
    task.spawn(function()
      while current() and sent < #K.MID_SPOTS and os.clock() - t0 < K.SWEEP_MAX do
        sent += 1
        st.sweepAt = st.sweepAt % #K.MID_SPOTS + 1   -- a slow server: the next sweep goes on where this one stopped
        local s = K.MID_SPOTS[st.sweepAt]
        pcall(lp.RequestStreamAroundAsync, lp, Vector3.new(s[1], 2, s[2]), 4)
        done += 1
        if st.unitScan then st.unitScan = math.min(done / #K.MID_SPOTS, 0.99) end
      end
      st.sweepLive -= 1
    end)
  end
  while st.sweepLive > 0 and current() and os.clock() - t0 < K.SWEEP_MAX do pcall(st.scanUnits) task.wait(0.5) end
  st.unitScan, st.unitSwept = nil, os.clock()
end
function st.unitTargets()   -- chosen owners, standing still (if wanted), away from your own troops
  local out = {}
  for _, u in ipairs(st.units) do
    if st.unitPick[tostring(u.uid)] and not u.close and not (u.moving and st.unitSkipMoving) then out[#out + 1] = u end
  end
  table.sort(out, function(a, b) return a.still > b.still end)   -- the longest still first: it will most likely still be there on impact
  return out
end
local function unitHealth(m)   -- vehicles: health, squads: men alive
  return tonumber(m:GetAttribute("TankHealth")) or tonumber(m:GetAttribute("VehicleHealth")) or tonumber(m:GetAttribute("UnitCount"))
end
function st.watchUnits(shots)   -- shots[model] = aim point. Missiles fly to a point, so look afterwards what became of each unit
  if st.unitWatching then return end
  st.unitWatching = true
  local list, count, t0 = {}, 0, os.clock()
  for m, p in pairs(shots) do list[m], count = { aim = p, health = unitHealth(m) }, count + 1 end
  local function look(final)
    local dead, hurt, moved = 0, 0, 0
    for m, w in pairs(list) do
      if not w.result then
        local h = unitHealth(m)
        if m:GetAttribute("Destroyed") == true or h == 0 then w.result = "dead"
        elseif not m.Parent then w.result = w.hurt and "dead" or "gone"
        else
          if h and w.health and h < w.health then w.hurt = true end
          local ok, pos = pcall(st.unitPos, m)
          if ok and not w.hurt and Vector2.new(pos.X - w.aim.X, pos.Z - w.aim.Z).Magnitude > K.UNIT_MISS then w.moved = true end
        end
      end
      if w.result == "dead" then dead += 1 elseif w.hurt then hurt += 1 elseif w.moved then moved += 1 elseif w.result == "gone" then w.gone = true end
    end
    local gone = 0
    for _, w in pairs(list) do if w.gone then gone += 1 end end
    st.unitResult = ("%s of %d units: %d destroyed, %d damaged, %d walked away, %d out of view, %d not hit%s."):format(final and "Last attack," or "Landing now,", count, dead, hurt, moved, gone, count - dead - hurt - moved - gone, final and "" or " yet")
  end
  while current() and os.clock() - t0 < K.UNIT_WATCH do pcall(look) task.wait(1) end
  local ok, err = pcall(look, true)
  note("HASIL UNIT " .. (ok and st.unitResult or tostring(err)))
  flog("HASIL UNIT " .. (ok and st.unitResult or tostring(err)))
  for m, w in pairs(list) do if w.gone then st.forgetUnit(m) end end   -- shot at and not seen since: the next look finds it if it lives
  st.unitWatching = false
end
function st.runUnits()
  st.stopReason, st.tail = nil, {}
  local round = 0
  repeat
    round += 1
    if (not G.BC_MIDVIEW or os.clock() - (st.viewedAll or -math.huge) > K.SWEEP_EVERY) and (not st.unitSwept or os.clock() - st.unitSwept > K.SWEEP_EVERY) then
      st.status = "Looking for units on the island..."
      st.sweepUnits()
      pcall(st.scanUnits)
      task.wait(K.UNIT_STILL + 0.5)   -- long enough to see which of them are moving
    end
    pcall(st.scanUnits)
    local targets = st.unitTargets()
    do   -- why a unit is left out
      local away, moving, close, other = 0, 0, 0, 0
      for _, u in ipairs(st.units) do
        if u.away then away += 1 end
        if not st.unitPick[tostring(u.uid)] then other += 1 elseif u.close then close += 1 elseif u.moving and st.unitSkipMoving then moving += 1 end
      end
      flog(("UNIT putaran %d: %d diketahui (%d dari ingatan), %d ditembak; dilewati: %d bergerak, %d dekat kawan, %d pemilik tidak dipilih"):format(round, #st.units, away, #targets, moving, close, other))
    end
    local parts = {}
    for _, w in ipairs(st.unitTypes) do if st.unitWeapon[w.key] then parts[#parts + 1] = { templates = w.templates, count = K.ALL_COUNT, name = w.name } end end
    local ready, total = 0, 0
    for _, p in ipairs(parts) do local a, b = shotsReady(p.templates, {}) ready, total = ready + a, total + b end
    if total == 0 then st.stopReason = "none of the ticked weapons is built and stocked" break end
    if #targets > 0 then
      local t0 = os.clock()
      while current() and running and ready == 0 and os.clock() - t0 < K.READY_WAIT do   -- everything is reloading
        st.status = "Reloading, the attack continues by itself..."
        task.wait(1)
        ready = 0
        for _, p in ipairs(parts) do ready += (shotsReady(p.templates, {})) end
      end
      -- one hit on every unit first, then the second on every unit
      local turn, shots = 0, {}
      local function aim()
        while turn < #targets * st.unitPer do
          turn += 1
          local u = targets[(turn - 1) % #targets + 1]
          if u.model:GetAttribute("Destroyed") ~= true and st.isEnemy(u.model)   -- checked again: alliances change
            and not (st.unitSkipMoving and u.model:GetAttribute("Moving") == true) then
            local ok, pos = u.model.Parent ~= nil, nil   -- not loaded: where it was seen last
            if ok then ok, pos = pcall(st.unitPos, u.model) end
            shots[u.model] = ok and pos or u.pos
            return shots[u.model]
          end
        end
      end
      local used, sent = {}, 0
      st.waveNo, st.serverMsg = "unit", ""
      for _, p in ipairs(parts) do   -- one send per weapon type: if the game refuses one type, the others still fly
        if not (current() and running) then break end
        p.count = #targets * st.unitPer
        local entries, i = {}, 1
        buildPart(p, aim, used, entries)
        while i <= #entries and current() and running do
          local j, sum = i, 0
          while j <= #entries and sum + entryWeight(entries[j]) <= K.BARRAGE_LIMIT do sum, j = sum + entryWeight(entries[j]), j + 1 end
          sent += sendBarrage(entries, i, j - 1, true)
          i = j
        end
      end
      if sent > 0 then task.spawn(st.watchUnits, shots) end
      note(("UNIT putaran %d: %d misil ke %d unit"):format(round, sent, #targets))
      st.status = sent > 0 and ("Fired %d at %d unit%s."):format(sent, #targets, #targets == 1 and "" or "s") or "Nothing left the launchers."
    else
      st.status = "No unit to hit right now."
    end
    if st.unitLoop and current() and running then
      local t0, said = os.clock(), st.status
      while current() and running and st.unitLoop and os.clock() - t0 < st.unitWait do
        st.status = ("%s Next attack in %d s."):format(said, st.unitWait - (os.clock() - t0))
        task.wait(1)
      end
    end
  until not (st.unitLoop and current() and running)
  if st.stopReason then st.status = "Stopped: " .. st.stopReason .. "." elseif not running then st.status = "Stopped." end
  running = false
end
local function shotsOwned(templates)   -- ready now, owned in total (ticked or not)
  local want, now, ready, total = {}, workspace:GetServerTimeNow(), 0, 0
  for _, t in ipairs(templates) do want[t] = true end
  for l in pairs(myLaunchers()) do
    if l.Parent == Placed and want[l:GetAttribute("RoadTemplateName")] and l:GetAttribute("Destroyed") ~= true and l:GetAttribute("UnderConstruction") ~= true then
      local n = shotsOf(l)
      total += n
      if launcherReady(l) then ready += n end
    end
  end
  return ready, total
end
-- ===== STRIKES FOR CAPTURE: Osprey Capture asks for these when a zone keeps being lost =====
local STRIKE = { heavy = GROUP.heavymrbm }
for _, g in ipairs(WEAPON_GROUPS) do for _, o in ipairs(g[2]) do if o[1] == "g:srbm" then STRIKE.srbm = o[3] end end end
local function shipPos(m)
  local s = m:GetAttribute("ShipState")
  if typeof(s) ~= "Vector3" then return nil end
  local ok, cf = pcall(m.GetPivot, m)
  return Vector3.new(s.X, ok and cf.Position.Y or 0, s.Y)
end
local function shipMoves(m)
  local v = m:GetAttribute("ShipMotion")   -- X = speed
  return typeof(v) == "Vector3" and math.abs(v.X) > 0.5
end
local strike = { alive = current }
local okVK, VK = pcall(function() return require(RS:WaitForChild("VehicleKinds", 10)) end)
function strike.near(pos, radius)   -- every known enemy unit around a point, and how far it reaches into the air (Stinger 420, Avenger 480 ...)
  st.scanUnits()
  local out = {}
  for _, u in ipairs(st.units) do
    if Vector2.new(u.pos.X - pos.X, u.pos.Z - pos.Z).Magnitude <= radius then
      local air = u.squad and u.model:GetAttribute("SquadId") == "StingerTeam" and 420 or nil
      if not u.squad and okVK then
        local ok, k = pcall(VK.Find, u.model:GetAttribute("VehicleKind"))
        local mag = ok and type(k) == "table" and k.magazine
        air = mag and tonumber(mag.range) or nil
      end
      out[#out + 1] = { pos = u.pos, air = air }
    end
  end
  return out
end
function strike.units(z)   -- enemies inside a zone: all of them, and those that can be hit (still, no friends next to them)
  st.scanUnits()
  local all, still = {}, {}
  for _, u in ipairs(st.units) do if not u.away then   -- only what is there now: Capture looks at the zone itself
    local o = z.cf:PointToObjectSpace(u.pos)
    if math.abs(o.X) <= z.sx / 2 + 15 and math.abs(o.Z) <= z.sz / 2 + 15 then
      all[#all + 1] = u.model
      if not u.moving and not u.close then still[#still + 1] = u.model end
    end
  end end
  return all, still
end
function strike.ships(pos, radius)   -- enemy ships around a point: how many, and the four nearest that stand still
  local folder, near, still = workspace:FindFirstChild("Ships"), 0, {}
  for _, m in ipairs(folder and folder:GetChildren() or {}) do
    local p, motion = shipPos(m), m:GetAttribute("ShipMotion")
    local under = m:GetAttribute("Submarine") == true and typeof(motion) == "Vector3" and motion.Z > 1.5
    if p and not under and m:GetAttribute("Destroyed") ~= true and st.isEnemy(m) then
      local d = Vector2.new(p.X - pos.X, p.Z - pos.Z).Magnitude
      if d <= radius then
        near += 1
        if not shipMoves(m) then still[#still + 1] = { m = m, d = d } end
      end
    end
  end
  table.sort(still, function(a, b) return a.d < b.d end)
  local out = {}
  for i = 1, math.min(#still, 4) do out[i] = still[i].m end
  return near, out
end
function strike.ready(kind) return shotsOwned(STRIKE[kind]) end
function strike.health(m) return tonumber(m:GetAttribute("ShipHealth")) or unitHealth(m) end
function strike.fire(kind, count, targets)   -- returns missiles sent, or nil while another attack is running
  if running or st.runBusy or not current() then return nil end
  running, st.runBusy, st.strikeOn = true, true, {}
  for _, t in ipairs(STRIKE[kind]) do st.strikeOn[t] = true end
  st.waveNo = "capture"
  local ok, sent = pcall(function()
    local turn, n = 0, 0
    local function aim()   -- one after the other; checked again for every missile: alive, still an enemy, still standing still
      for _ = 1, #targets do
        turn += 1
        local m = targets[(turn - 1) % #targets + 1]
        if m.Parent and m:GetAttribute("Destroyed") ~= true and st.isEnemy(m) and m:GetAttribute("Moving") ~= true and not shipMoves(m) then
          return shipPos(m) or st.unitPos(m)
        end
      end
    end
    local entries, i = {}, 1
    buildPart({ templates = STRIKE[kind], count = count, name = kind }, aim, {}, entries)
    while i <= #entries and current() and running do
      local j, sum = i, 0
      while j <= #entries and sum + entryWeight(entries[j]) <= K.BARRAGE_LIMIT do sum, j = sum + entryWeight(entries[j]), j + 1 end
      n += sendBarrage(entries, i, j - 1, true)
      i = j
    end
    return n
  end)
  running, st.runBusy, st.strikeOn = false, false, nil
  flog(("REBUT ZONA: %s x%d ke %d sasaran, terkirim %s"):format(kind, count, #targets, tostring(sent)))
  return ok and sent or 0
end
G.BC_STRIKE = strike

-- See the middle from anywhere: when the missile camera goes far away the game tells the server where it looks
-- (RemoteViewFocus) and the server sends the units there. This sends the same message without moving the camera, one
-- spot after the other. Switch: G.BC_MIDVIEW (also on the Map & ESP page).
K.VIEW_HOLD, K.VIEW_REST = 3, 120
-- While you aim, attack or capture it goes round without a break. Otherwise one round, then a rest: loading far land costs FPS.
function st.viewBusy() return st.unitsShown or running or G.BC_CAPTURING or G.BC_RECALLING or G.BC_LOOK ~= nil end
-- ===== RECALL: everything of yours goes home, with the game's own requests =====
-- aircraft HeliRemotes.Order {action = "Return", units}, ships NavalRemotes.ReturnToPort (list), vehicles and squads
-- TruckRemotes.RecallVehicle (list). First everything that would send them out again is stopped. Ground units are only there while their part of the
-- island is loaded: the view goes round for a minute (viewBusy) and whoever appears is called as well
st.recall = { air = true, ships = true, ground = true, squads = true, status = "" }
K.RECALL_ROUND, K.RECALL_CHUNK = 75, 25
function st.recallList()   -- what is out now: { air, ships, ground, squads }
  local uid, out = lp:GetAttribute("CoopAs") or lp.UserId, { air = {}, ships = {}, ground = {}, squads = {} }
  local function each(folder, f)
    local d = workspace:FindFirstChild(folder)
    for _, m in ipairs(d and d:GetChildren() or {}) do if m:GetAttribute("OwnerUserId") == uid and m:GetAttribute("Destroyed") ~= true and m:GetAttribute("Faction") ~= "Hostile" then f(m) end end
  end
  each("Helicopters", function(m) local mode = m:GetAttribute("HeliMode") if mode ~= nil and mode ~= "Parked" and mode ~= "Dead" then table.insert(out.air, m) end end)
  each("Ships", function(m) if m:GetAttribute("HomePort") ~= nil and m:GetAttribute("ShipSettled") == nil and m:GetAttribute("ShipOrder") ~= "Moored" and m:GetAttribute("ShipOrder") ~= "Docking" and m:GetAttribute("InWellDeck") ~= true then table.insert(out.ships, m) end end)
  each("MilitaryTrucks", function(m) if m:GetAttribute("Recalling") ~= true and m:GetAttribute("CargoSquadId") == nil then table.insert(out.ground, m) end end)
  each("Squads", function(m) if m:GetAttribute("Recalling") ~= true then table.insert(out.squads, m) end end)
  return out
end
function st.recallAll()
  local R, W = st.recall, {}
  local function remote(folder, name) local f = RS:FindFirstChild(folder) return f and f:FindFirstChild(name) end
  W.air, W.ships, W.ground = remote("HeliRemotes", "Order"), remote("NavalRemotes", "ReturnToPort"), remote("TruckRemotes", "RecallVehicle")
  running, st.unitLoop = false, false
  local J, C = st.jets, G.BC_OSPREY and G.BC_OSPREY.capture
  if J.cap or J.capBomb then J.cap, J.capBomb = false, false if J.saveCap then J.saveCap() end end
  if C and C.run() then C.run(false) end
  if G.BC_CITYPLAN and G.BC_CITYPLAN.halt then G.BC_CITYPLAN.halt() end
  R.status = "Stopping the scripts first"
  task.wait(3)
  local modes = {}   -- names the game uses for flying aircraft, for the log
  local sent, n, t0 = {}, { air = 0, ships = 0, ground = 0, squads = 0 }, os.clock()
  local function call(kind, list)
    local go = {}
    for _, m in ipairs(list) do if not sent[m] or not sent[m].ok and sent[m].n < 3 and os.clock() - sent[m].at > 12 then go[#go + 1] = m end end
    for i = 1, #go, K.RECALL_CHUNK do
      if not (current() and R.on) then return end
      local part = { table.unpack(go, i, math.min(i + K.RECALL_CHUNK - 1, #go)) }
      local ok
      if kind == "air" then ok = W.air and pcall(W.air.FireServer, W.air, { action = "Return", units = part })
      elseif kind == "ships" then ok = W.ships and pcall(W.ships.FireServer, W.ships, part)
      else ok = W.ground and pcall(W.ground.FireServer, W.ground, part) end
      for _, m in ipairs(part) do
        if not sent[m] then sent[m] = { n = 0, kind = kind } if ok then n[kind] += 1 end end
        sent[m].n, sent[m].at = sent[m].n + 1, os.clock()
      end
      task.wait(0.45)   -- the game takes about 3 requests a second
    end
  end
  while current() and R.on do
    local out = st.recallList()
    for _, kind in ipairs({ "air", "ships", "ground", "squads" }) do if R[kind] then call(kind, out[kind]) end end
    local came = { air = 0, ships = 0, ground = 0, squads = 0 }   -- did the game do it? its own marks on the unit say so
    for m, x in pairs(sent) do
      if m.Parent ~= nil and not x.ok then
        if x.kind == "air" then x.ok = m:GetAttribute("HeliMode") == "Parked" or m:GetAttribute("HeliMode") == "Returning" or m:GetAttribute("HeliMode") == "Landing"
        elseif x.kind == "ships" then x.ok = m:GetAttribute("ShipOrder") == "Docking" or m:GetAttribute("ShipOrder") == "Moored"
        else x.ok = m:GetAttribute("Recalling") == true end
        if not x.ok and x.kind == "air" and x.mode ~= m:GetAttribute("HeliMode") then x.mode = m:GetAttribute("HeliMode") modes[tostring(x.mode)] = true end
      end
      if x.ok then came[x.kind] += 1 end
    end
    R.status = ("Coming home: %d of %d aircraft, %d of %d ships, %d of %d vehicles, %d of %d troops"):format(came.air, n.air, came.ships, n.ships, came.ground, n.ground, came.squads, n.squads)
    if os.clock() - t0 > ((R.ground or R.squads) and K.RECALL_ROUND or 28) then break end
    task.wait(1.5)
  end
  local seen = {}
  for k in pairs(modes) do seen[#seen + 1] = k end
  flog("RECALL " .. R.status .. (R.on and "" or " (stopped)") .. (#seen > 0 and ". Aircraft still: " .. table.concat(seen, ", ") or ""))
end
task.spawn(function()
  while current() do
    local R = st.recall
    if R.want then
      R.want, R.on = false, true
      local view = G.BC_MIDVIEW
      G.BC_RECALLING = (R.ground or R.squads) or nil
      if G.BC_RECALLING then G.BC_MIDVIEW = true end
      local ok, err = pcall(st.recallAll)
      G.BC_RECALLING, R.on, G.BC_MIDVIEW = nil, false, view
      if not ok then R.status = "Error: " .. tostring(err) flog("ERROR recall: " .. tostring(err)) end
    end
    task.wait(0.3)
  end
  G.BC_RECALLING = nil
end)
G.BC_RECALL = st.recall   -- the City plan panel has the button too
local function cameraAway()   -- the game is sending its own focus now, keep out of its way
  local cam, root = workspace.CurrentCamera, lp.Character and lp.Character:FindFirstChild("HumanoidRootPart")
  return cam ~= nil and root ~= nil and Vector2.new(cam.CFrame.Position.X - root.Position.X, cam.CFrame.Position.Z - root.Position.Z).Magnitude > 500
end
task.spawn(function()
  local remote, spot, holding, best = RS:WaitForChild("RemoteViewFocus", 20), 0, false, 0
  while current() and remote do
    local look = G.BC_LOOK   -- Capture wants to see one zone right now
    if (G.BC_MIDVIEW or look) and not cameraAway() then
      if not look then spot = spot % #K.MID_SPOTS + 1 end
      holding = true
      pcall(remote.FireServer, remote, look or Vector3.new(K.MID_SPOTS[spot][1], 2, K.MID_SPOTS[spot][2]))
      local t0 = os.clock()
      while current() and (G.BC_MIDVIEW or G.BC_LOOK) and G.BC_LOOK == look and not cameraAway() and os.clock() - t0 < K.VIEW_HOLD do task.wait(0.25) end
      pcall(st.scanUnits)
      if not look and not cameraAway() then pcall(st.forgetAround, Vector3.new(K.MID_SPOTS[spot][1], 2, K.MID_SPOTS[spot][2])) end
      best = math.max(best, #st.units)
      if spot == #K.MID_SPOTS and not look then
        flog(("LIHAT TENGAH: satu putaran selesai, paling banyak %d unit musuh, sekarang %d"):format(best, #st.units))
        best, st.viewedAll = 0, os.clock()
        if not st.viewBusy() and not cameraAway() then   -- the missile camera keeps its own focus
          pcall(remote.FireServer, remote, nil)
          holding = false
          local rest = os.clock()
          while current() and G.BC_MIDVIEW and not st.viewBusy() and os.clock() - rest < K.VIEW_REST do task.wait(0.5) end
        end
      end
    else
      if holding and not cameraAway() then pcall(remote.FireServer, remote, nil) end
      holding = false
      task.wait(0.5)
    end
  end
  if holding then pcall(remote.FireServer, remote, nil) end
end)
task.spawn(function()   -- keeps the list fresh while it is on screen or in use
  while current() do
    if st.mode == "units" and (st.unitsShown or running) then
      for _, w in ipairs(st.unitTypes) do
        local a, b = shotsOwned(w.templates)
        st.unitReady[w.key] = { a, b }
      end
      pcall(st.scanUnits)
      task.spawn(st.checkAway)
      if not running and not G.BC_MIDVIEW and (not st.unitSwept or os.clock() - st.unitSwept > K.SWEEP_EVERY) then task.spawn(st.sweepUnits) end
    end
    task.wait(1.5)
  end
end)

-- ===== pilih target: klik berikutnya di dunia (bukan di panel) =====
local function groundAt(pos)
  local cam = workspace.CurrentCamera
  local ray = cam:ViewportPointToRay(pos.X, pos.Y)
  local params = RaycastParams.new()
  params.FilterType = Enum.RaycastFilterType.Exclude
  params.FilterDescendantsInstances = { lp.Character, workspace:FindFirstChild("MissileFlights") }
  local hit = workspace:Raycast(ray.Origin, ray.Direction * 20000, params)
  return hit and hit.Position
end
table.insert(conns, UIS.InputBegan:Connect(function(input, processed)
  if not st.picking or processed then return end
  if input.UserInputType ~= Enum.UserInputType.MouseButton1 and input.UserInputType ~= Enum.UserInputType.Touch then return end
  local p = groundAt(input.Position)
  if p then
    st.target, st.picking, st.enemyName, st.enemyUid, st.targets = p, false, nil, nil, nil
    st.status = ("Target set (%.0f, %.0f)."):format(p.X, p.Z)
  end
end))
table.insert(conns, MissileRemotes:WaitForChild("MissileResult").OnClientEvent:Connect(function(ok, msg)
  st.lastRes = { ok = ok and true or false, msg = msg, at = os.clock() }
  if running or os.clock() - (st.sentAt or -99) < 20 then flog(("JAWAB %s %s"):format(ok and "ok" or "TOLAK", tostring(msg))) end
  -- "Volley limit reached: wait 19s before launching another 100 projectiles."
  local m = tostring(msg or "")
  local saving = m:lower():find("saving", 1, true) ~= nil
  if not ok and (saving or m:lower():find("volley limit", 1, true)) then
    local secs = tonumber(m:match("wait%s+(%d+%.?%d*)%s*s")) or 5
    st.volleyAt, st.volleyUntil = os.clock(), math.max(st.volleyUntil or 0, os.clock() + secs + 0.2)
  end
  if not ok and running and m:lower():find("pvp disabled", 1, true) and os.clock() - (st.shipFireAt or -99) > 1 then
    st.stopReason, running = "musuh mematikan PVP", false   -- "That country has PVP disabled."
  end
  if not ok and running and st.mode == "city" and m:lower():find("not at war", 1, true) then
    st.stopReason, running = "you are not at war with that country", false
  end
  if not ok and msg then st.serverMsg = tostring(msg) end
end))

-- ===== target dari daftar musuh (tanpa perlu geser kamera peta) =====
-- Musuh = pemilik plot lain yang bukan sekutu (PVP mati tetap tampil supaya kotanya bisa dilihat dulu). Titik target = bangunannya yang paling
-- dekat ke tengah-tengah semua bangunannya (pasti kena bangunan, bukan tanah kosong).
-- Plot musuh TIDAK pernah ada di workspace.Plots (hanya plot sendiri). Posisinya dari atribut pemain
-- SavedPlotOriginX/Z (= tengah plot, sama persis dengan plot sendiri). Ukuran plot = ukuran plot sendiri.
local function ownPlot()
  local f = workspace:FindFirstChild("Plots")
  for _, p in ipairs(f and f:GetChildren() or {}) do
    if p:IsA("BasePart") and p:GetAttribute("OwnerUserId") == lp.UserId then return p end
  end
end
-- Posisi plot tiap pemain. (1) part plot asli kalau termuat (OwnerUserId pasti); (2) workspace.PlotSigns: papan
-- nama di tengah tiap plot (selalu ada, juga plot jauh), teksnya = nama negara -> pemain dengan CountryName itu.
-- Catatan: SavedPlotOrigin pemain = posisi sesi lama (salah), nomor plot Travel != nomor PlotProxy.
local function trim(t) return (tostring(t or ""):gsub("^%s+", ""):gsub("%s+$", "")) end
local function plotCenters()
  local at = {}
  local plots = workspace:FindFirstChild("Plots")
  for _, p in ipairs(plots and plots:GetChildren() or {}) do
    local o = p:IsA("BasePart") and p:GetAttribute("OwnerUserId")
    if type(o) == "number" and o > 0 then at[o] = p.Position end
  end
  local byCountry = {}
  for _, pl in ipairs(Players:GetPlayers()) do
    local c = trim(pl:GetAttribute("CountryName"))
    if c ~= "" then byCountry[c] = pl end
  end
  local signs = workspace:FindFirstChild("PlotSigns")
  for _, sign in ipairs(signs and signs:GetChildren() or {}) do
    if sign:IsA("BasePart") then
      for _, d in ipairs(sign:GetDescendants()) do
        if d:IsA("TextLabel") then
          local pl = byCountry[trim(d.Text)]
          if pl and not at[pl.UserId] then at[pl.UserId] = Vector3.new(sign.Position.X, 0, sign.Position.Z) end
        end
      end
    end
  end
  return at
end
local function enemies()
  local allies = "," .. tostring(lp:GetAttribute("AlliedUserIds") or "") .. "," .. tostring(lp:GetAttribute("CoopLinks") or "") .. ","
  local mine = ownPlot()
  local y, size = mine and mine.Position.Y or 0, mine and mine.Size or Vector3.new(600, 1, 600)
  local list = {}
  local centers = plotCenters()
  for _, p in ipairs(Players:GetPlayers()) do
    local c = centers[p.UserId]
    local x, z = c and c.X, c and c.Z
    if p ~= lp and x and z and p:GetAttribute("ChoosingPlot") ~= true and not allies:find("," .. p.UserId .. ",", 1, true) then
      local country = p:GetAttribute("CountryName")
      -- display name bisa beda dengan username (profil Roblox memakai username): tampilkan keduanya
      local who = p.DisplayName ~= p.Name and (p.DisplayName .. " (@" .. p.Name .. ")") or p.Name
      local label = (type(country) == "string" and country ~= "") and (country .. " - " .. who) or who
      list[#list + 1] = { uid = p.UserId, name = label, who = who, country = (type(country) == "string" and country ~= "") and country or nil, center = Vector3.new(x, y, z), size = size,
        pvp = st.warActive(p.UserId) }
    end
  end
  table.sort(list, function(a, b)
    if a.pvp ~= b.pvp then return a.pvp end
    return a.name:lower() < b.name:lower()
  end)
  return list
end

local function enemyPoint(e)
  local sum, parts = Vector3.zero, {}
  for _, b in ipairs(Placed:GetChildren()) do
    if b:IsA("Model") and b:GetAttribute("PlacementOwnerUserId") == e.uid and b:GetAttribute("Destroyed") ~= true then
      local ok, cf = pcall(b.GetPivot, b)
      if ok then parts[#parts + 1] = cf.Position sum = sum + cf.Position end
    end
  end
  if #parts == 0 then
    return e.center, 0
  end
  local mid, best, bestD = sum / #parts, nil, math.huge
  for _, pos in ipairs(parts) do
    local d = (Vector2.new(pos.X, pos.Z) - Vector2.new(mid.X, mid.Z)).Magnitude
    if d < bestD then best, bestD = pos, d end
  end
  return best, #parts
end

-- Paksa load kota musuh: game memuat bangunan di sekitar KAMERA (RemoteViewStreaming + PlotInterest),
-- jadi kamera dipindah ke atas kota itu, tunggu sampai jumlah bangunan berhenti naik, lalu kamera kembali.
-- titik-titik kamera: tengah kota + 4 kuadran (kota besar tidak ter-load semua dari satu titik)
local function scanSpots(e)
  local c, size = e.center, e.size
  local hx, hz = math.min(size.X / 4, K.SCAN_SPREAD), math.min(size.Z / 4, K.SCAN_SPREAD)
  -- 3x3 titik: kamera dekat hanya memuat sekitar titiknya, jadi kota disapu per bagian
  local list = {}
  for _, o in ipairs({ { 0, 0 }, { 1, 1 }, { -1, 1 }, { -1, -1 }, { 1, -1 } }) do list[#list + 1] = c + Vector3.new(o[1] * hx, 0, o[2] * hz) end
  table.sort(list, function(p, q) return (p - c).Magnitude < (q - c).Magnitude end)
  return list
end

-- tahan kamera di satu titik sampai jumlah bangunan tidak naik selama SCAN_STABLE detik
local scanView = nil          -- dipakai render step scan (kamera dikunci di sini selama LOAD)
local streamRemotes = {}
pcall(function() streamRemotes.focus = RS:FindFirstChild("RemoteViewFocus") end)
pcall(function() streamRemotes.cam = RS:FindFirstChild("PlotInterestRemotes") and RS.PlotInterestRemotes:FindFirstChild("CameraPosition") end)
local function askStream(spot, view)
  task.spawn(pcall, lp.RequestStreamAroundAsync, lp, spot)
  if streamRemotes.focus then pcall(streamRemotes.focus.FireServer, streamRemotes.focus, Vector3.new(spot.X, 2, spot.Z)) end
  if streamRemotes.cam then pcall(streamRemotes.cam.FireServer, streamRemotes.cam, view.Position) end
end
-- Selama SERANG: kamera di atas kota musuh (jalan sesudah kamera RTS game) + minta server mengalirkan area itu tiap 2 dtk
local holdRS = game:GetService("RunService")
function st.holdCam()
  local c = st.enemyCenter
  if not c or st.holding then return end
  local cam = workspace.CurrentCamera
  st.holding = { type = cam.CameraType, subject = cam.CameraSubject, cframe = cam.CFrame }
  local view = CFrame.lookAt(c + Vector3.new(0, K.SCAN_HEIGHT, K.SCAN_BACK), c)
  pcall(holdRS.BindToRenderStep, holdRS, "BCAttackHold", Enum.RenderPriority.Camera.Value + 21, function()
    if scanView then return end      -- LOAD sedang jalan: kamera dipegang LOAD
    cam.CameraType = Enum.CameraType.Scriptable
    cam.CFrame = view
  end)
  task.spawn(function()
    while st.holding and current() do askStream(c, view) task.wait(2) end
  end)
end
function st.releaseCam()
  local h = st.holding
  if not h then return end
  st.holding = nil
  pcall(holdRS.UnbindFromRenderStep, holdRS, "BCAttackHold")
  local cam = workspace.CurrentCamera
  pcall(function() cam.CameraType = h.type cam.CameraSubject = h.subject cam.CFrame = h.cframe end)
end
local function holdUntilStable(cam, spot, e, label, started)
  local view = CFrame.lookAt(spot + Vector3.new(0, K.SCAN_HEIGHT, K.SCAN_BACK), spot)
  local last, stable, t0 = -1, 0, os.clock()
  scanView = view
  while os.clock() - t0 < K.SCAN_SPOT_MAX and os.clock() - started < K.SCAN_MAX and current() do
    cam.CFrame = view
    askStream(spot, view)   -- server diminta mengalirkan area ini (sama dengan yang dikirim kamera game)
    task.wait(1)
    local n = #enemyTargets(e.uid)
    st.status = ("Loading %s %s: %d buildings (%d s)"):format(e.name, label, n, math.floor(os.clock() - started))
    stable = (n <= last) and stable + 1 or 0
    last = math.max(n, last)
    if stable >= K.SCAN_STABLE and os.clock() - t0 >= K.SCAN_SPOT_MIN then return end
  end
end

local function scanCity(e)
  local spots = scanSpots(e)
  if #spots == 0 then
    st.status = "The city of " .. e.name .. " was not found."
    return
  end
  local cam = workspace.CurrentCamera
  local saved = { type = cam.CameraType, subject = cam.CameraSubject, cframe = cam.CFrame }
  local started = os.clock()
  -- kamera RTS game mengatur kamera tiap frame; render step ini jalan sesudahnya supaya kamera tetap di kota musuh
  local RunService = game:GetService("RunService")
  pcall(RunService.BindToRenderStep, RunService, "BCAttackScan", Enum.RenderPriority.Camera.Value + 20, function()
    if scanView then cam.CameraType = Enum.CameraType.Scriptable cam.CFrame = scanView end
  end)
  local ok, err = pcall(function()
    cam.CameraType = Enum.CameraType.Scriptable
    for i, spot in ipairs(spots) do
      if not current() or os.clock() - started >= K.SCAN_MAX then break end
      holdUntilStable(cam, spot, e, ("titik %d/%d"):format(i, #spots), started)
    end
  end)
  scanView = nil
  pcall(RunService.UnbindFromRenderStep, RunService, "BCAttackScan")
  pcall(function()
    cam.CameraType = saved.type
    cam.CameraSubject = saved.subject
    cam.CFrame = saved.cframe
  end)
  if not ok then error(err) end
  local targets, nAd = enemyTargets(e.uid)
  st.targets = targets
  st.baseMil = 0
  for _, t in ipairs(targets) do if t.rank <= 3 then st.baseMil = st.baseMil + 1 end end
  st.target = targets[1] and targets[1].pos or spots[1]
  st.status = ("%s: %d targets (%d air defence first), loaded in %d s.%s")
    :format(e.name, #targets, nAd, math.floor(os.clock() - started), (e.pvp or st.warsMode()) and "" or " Their PVP is off, so they cannot be attacked.")
end

local function loadEnemy(uid)
  local list = enemies()
  local e
  for _, x in ipairs(list) do if x.uid == uid then e = x end end
  if not e then
    st.status = "That player left or has no land. Choose another."
    return
  end
  st.sel, st.enemyUid, st.enemyName, st.targets, st.picking, st.baseMil = e.uid, e.uid, e.name, {}, false, nil
  st.enemyCenter = e.center
  st.hits, st.pass = setmetatable({}, { __mode = "k" }), 1
  st.icbmHits = setmetatable({}, { __mode = "k" })
  st.scanning = true
  task.spawn(function()
    local ok, err = pcall(scanCity, e)
    st.scanning = false
    if not ok then st.status = "Scan failed: " .. tostring(err) end
  end)
end
-- PageUp: musuh berikutnya di daftar lalu langsung dimuat
local function pickEnemy(step)
  local list = enemies()
  if #list == 0 then
    st.status = "No other player has land (allies do not count)."
    return
  end
  local idx = 0
  for i, e in ipairs(list) do if e.uid == (st.sel or st.enemyUid) then idx = i end end
  loadEnemy(list[(idx - 1 + step) % #list + 1].uid)
end

-- ===== JETS: take off before the war, AWACS behind them, then HARM -> glide bombs / JDAM -> air to air over the enemy city =====
-- Every order is one the player can give by hand: HeliRemotes.Order { action = "Move", orders = { { unit, position } } }, "Station" (E-7),
-- "Harm" / "Glide" / "Bomb" / "Amraam" / "Sidewinder" { units, target }, "Return". Jets are told apart by what is left of Ammo_<weapon>.
st.jets = { on = false, early = true, awacs = true, after = 2, cas = false, casN = 4, casAA = true, casStatus = "", status = "", count = {} }
local function jetsPart()   -- a function of its own: one function may hold 200 local names and the Attack part is full
  local J = st.jets
  G.BC_JETS = J   -- its switches for Capture are on the Capture page
  local FILE = "bc_attack_jets.txt"
  pcall(function()
    local on, early, awacs, after = readfile(FILE):match("^(%d) (%d) (%d) (%d+)")
    if on then J.on, J.early, J.awacs, J.after = on == "1", early == "1", awacs == "1", tonumber(after) end
    local cas, n = readfile(FILE):match("^%d %d %d %d+ (%d) (%d+)")
    if cas then J.cas, J.casN = cas == "1", tonumber(n) end
    J.casAA = readfile(FILE):match("^%d %d %d %d+ %d %d+ (%d)") ~= "0"
  end)
  function J.save() pcall(writefile, FILE, ("%d %d %d %d %d %d %d"):format(J.on and 1 or 0, J.early and 1 or 0, J.awacs and 1 or 0, J.after, J.cas and 1 or 0, J.casN, J.casAA and 1 or 0)) end
  local UP_BEFORE, BUSY, PER_RADAR, PER_PLANE, REACH, CAP, HOLD_MAX, WEAK = 240, 75,   -- 240: the whole mobilisation, a city has one runway and they leave one after the other
    2, 2, 4500, 900, 300, 0.35
  -- best first: what shoots down the most missiles from the farthest away
  local RADARS = { "S-500Launcher", "S-400 Launcher", "THAAD Launcher", "Arrow3", "Aquilla Base Launcher", "PatriotPac3", "US PAC-3 MSE Launcher", "SAMP-TG", "S-300 Launcher",
    "PatriotPac2", "US PAC-2 Launcher", "Iron Dome", "Enduring Shield Launcher", "VL MICA Launcher", "Pantsir", "CIWS", "RapidFire", "M163 VADS", "Early Warning Radar", "MilitaryRadarTower", "ApproachRadar" }
  local RADAR = {}
  for i, t in ipairs(RADARS) do RADAR[t] = i end
  -- E-7: its radar reaches 3000 and the circle is about 1450 long to each side, so 2600 is the nearest place that keeps the enemy city inside it
  local EYES_NEAREST, EYES_BEHIND, EYES_WEAK = 2600, 1200, 0.7
  local eyesHome, eyesAt
  local FAR = { B52 = true }   -- bombers: only weapons that fly the last part themselves (ALCM 8000, glide bomb 1800), never over the target
  local GUN = { F16V = true, F15E = true, A10 = true, AV8B = true }   -- built-in cannon
  local order
  local jobs = setmetatable({}, { __mode = "k" })     -- jet -> { kind, target, ammo = before, at }
  local ours = setmetatable({}, { __mode = "k" })     -- jets this script sent up: only these are called back
  local shots = setmetatable({}, { __mode = "k" })    -- building -> { n = shots on their way, at }; forgotten after BUSY seconds: still standing = hit again
  local rack = setmetatable({}, { __mode = "k" })     -- parked jet -> { n = rounds, at = when that last changed }
  local home = setmetatable({}, { __mode = "k" })     -- jet -> on its way back until it stands on its place with full racks
  local upAt, inAt, sentAwacs, lastAir, said, holdFrom, shown, shownAt = nil, nil, nil, -math.huge, nil, 0, nil, 0
  local function num(m, k) return tonumber(m:GetAttribute(k)) or 0 end
  local function send(t)
    order = order or RS:WaitForChild("HeliRemotes", 10):WaitForChild("Order", 10)
    local ok = pcall(order.FireServer, order, t)
    task.wait(0.12)   -- the game takes 10 orders a second
    return ok
  end
  local function posOf(m) local ok, cf = pcall(m.GetPivot, m) return ok and cf.Position or nil end
  local function say(t) J.status = t if t ~= said then said = t flog("JET " .. t) end end
  local function parked(j) return j:GetAttribute("HeliMode") == "Parked" end
  local function strikeAmmo(j) return num(j, "Ammo_HARM") + num(j, "Ammo_GlideBomb") + num(j, "Ammo_JDAM") end
  local function full(j)
    for _, k in ipairs({ "HARM", "GlideBomb", "JDAM", "AMRAAM", "Cruise", "GunPod" }) do if num(j, "Ammo_" .. k) < num(j, "AmmoMax_" .. k) then return false end end
    return true
  end
  local function ready(j)   -- full, or the base has nothing more to load
    if full(j) then return true end
    local n = strikeAmmo(j) + num(j, "Ammo_AMRAAM") + num(j, "Ammo_Cruise")
    local r = rack[j]
    if not r or r.n ~= n then rack[j] = { n = n, at = os.clock() } return false end
    return n > 0 and os.clock() - r.at > 30
  end
  local function look()   -- my jets with weapons, my E-7s, enemy aircraft in the air
    local mine, eyes, foes = {}, {}, {}
    local folder = workspace:FindFirstChild("Helicopters")
    for _, h in ipairs(folder and folder:GetChildren() or {}) do
      if h:GetAttribute("Destroyed") ~= true and h:GetAttribute("HeliMode") ~= "Dead" then
        if h:GetAttribute("OwnerUserId") == lp.UserId and h:GetAttribute("Faction") ~= "Hostile" then
          if h:GetAttribute("HeliKind") == "E7" then eyes[#eyes + 1] = h
          elseif num(h, "AmmoMax_AMRAAM") + num(h, "AmmoMax_HARM") + num(h, "AmmoMax_GlideBomb") + num(h, "AmmoMax_JDAM") + num(h, "AmmoMax_Cruise") > 0 then mine[#mine + 1] = h end
        elseif st.isEnemy(h) and not parked(h) then
          local uid = tonumber(h:GetAttribute("OwnerUserId"))
          if uid == st.enemyUid or h:GetAttribute("Faction") == "Hostile" or uid and st.warActive(uid) then foes[#foes + 1] = h end
        end
      end
    end
    return mine, eyes, foes
  end
  local function move(list, place)   -- many jets in few messages; place(i, jet) = where
    for i = 1, #list, 25 do
      local orders = {}
      for n = i, math.min(i + 24, #list) do
        local p = place(n, list[n])
        if p then orders[#orders + 1] = { unit = list[n], position = p } ours[list[n]] = true end
      end
      if #orders > 0 then send({ action = "Move", orders = orders }) end
    end
  end
  local function ring(center, i, first)   -- places around a point, wider rings for more jets
    local row = (i - 1) // 12
    local a = (i - 1) % 12 / 12 * 2 * math.pi + row * 0.26
    return center + Vector3.new(math.cos(a), 0, math.sin(a)) * (first + row * 90)
  end
  local function callBack(list, why)
    local go = {}
    for _, j in ipairs(list) do if ours[j] and not home[j] and not parked(j) then go[#go + 1] = j home[j], jobs[j] = true, nil end end
    for i = 1, #go, 25 do send({ action = "Return", units = { table.unpack(go, i, math.min(i + 24, #go)) } }) end
    if #go > 0 then flog(("JET %d pulang: %s"):format(#go, why)) end
  end
  local function radars(list)
    local out = {}
    for _, t in ipairs(list) do
      local r = RADAR[t.model:GetAttribute("RoadTemplateName") or ""]
      if r and st.standing(t.model) and t.model:GetAttribute("PatriotEnabled") ~= false then out[#out + 1] = { t = t, r = r } end   -- switched off: HARM cannot find it
    end
    table.sort(out, function(a, b) return a.r < b.r end)
    for i, x in ipairs(out) do out[i] = x.t end
    return out
  end
  local function buildings(list)   -- the chosen filter first, then the rest from the most expensive down
    local first, rest, mode = {}, {}, st.aimMode or "auto"
    for _, t in ipairs(list) do
      if st.standing(t.model) then table.insert(st.FOCUS[mode] and st.ofKind(t, mode) and first or rest, t) end
    end
    local function dear(a, b) return a.cost > b.cost end
    table.sort(first, dear)
    table.sort(rest, dear)
    for _, t in ipairs(rest) do first[#first + 1] = t end
    return first
  end
  local function strike(mine, foes)
    -- finished or stuck jobs are cleared; what is still flying at a target counts for it
    local onPlane, free = {}, {}
    for _, j in ipairs(mine) do
      local w = jobs[j]
      if w and (num(j, "Ammo_" .. w.kind) < w.ammo or os.clock() - w.at > (w.busy or BUSY) or w.plane and (w.plane.Parent == nil or w.plane:GetAttribute("Destroyed") == true)) then w, jobs[j] = nil, nil end
      if w and w.plane then onPlane[w.plane] = (onPlane[w.plane] or 0) + 1 end
      if home[j] and parked(j) and ready(j) then home[j] = nil end
      if not w and not home[j] and (not parked(j) or ready(j)) then free[#free + 1] = j end
    end
    if #free == 0 then return end
    local list = currentTargets(st.enemyUid)
    local rad, bld = radars(list), buildings(list)
    J.count.radars = #rad
    local batch, order2 = {}, {}   -- the same order for several jets goes out as one message
    local function give(j, action, kind, target, what)
      local key = what or target
      batch[action] = batch[action] or {}
      if not batch[action][key] then batch[action][key] = { action = action, units = {}, target = target, rounds = (action == "Glide" or action == "Bomb") and 1 or nil } order2[#order2 + 1] = batch[action][key] end
      table.insert(batch[action][key].units, j)
      jobs[j], ours[j] = { kind = kind, ammo = num(j, "Ammo_" .. kind), at = os.clock(), plane = (kind == "AMRAAM" or kind == "Sidewinder") and target or nil }, true
    end
    local function next_(pool, most, from)   -- the first building with less than `most` shots on its way
      for i = from, #pool do
        local s = shots[pool[i].model]
        if not s or s.n < most or os.clock() - s.at > BUSY then return pool[i], i end
      end
    end
    local function count(m)
      local s = shots[m]
      shots[m] = { n = (s and os.clock() - s.at <= BUSY and s.n or 0) + 1, at = os.clock() }
    end
    local harms = 0   -- nobody carries HARM: do not wait for it
    for _, j in ipairs(mine) do harms += num(j, "Ammo_HARM") end
    local harmDone, at1, at2, cap, back = #rad == 0 or harms == 0 or os.clock() - inAt > 150, 1, 1, {}, {}
    for _, j in ipairs(free) do
      local p, done = posOf(j), false
      if num(j, "HeliHealth") > 0 and num(j, "HeliHealth") < WEAK * num(j, "HeliHealthMax") and not parked(j) then back[#back + 1] = j done = true end
      -- enemy aircraft in the air come first
      if not done and p and num(j, "Ammo_AMRAAM") + num(j, "Ammo_Sidewinder") > 0 then
        local best, bestD
        for _, f in ipairs(foes) do
          local q = posOf(f)
          local d = q and (q - p).Magnitude
          if d and d < REACH and (onPlane[f] or 0) < PER_PLANE and (not best or d < bestD) then best, bestD = f, d end
        end
        if best then
          onPlane[best] = (onPlane[best] or 0) + 1
          local kind = num(j, "Ammo_AMRAAM") > 0 and "AMRAAM" or "Sidewinder"
          give(j, kind == "AMRAAM" and "Amraam" or "Sidewinder", kind, best)
          done = true
        end
      end
      if not done and num(j, "Ammo_HARM") > 0 then
        local t, i = next_(rad, PER_RADAR, at1)
        if t then
          at1 = i
          count(t.model)
          give(j, "Harm", "HARM", t.model.Parent and t.model or t.pos, t.model)
          done = true
        else harmDone = true end
      end
      local far = FAR[j:GetAttribute("HeliKind")]
      if not done and far and num(j, "Ammo_Cruise") >= 1 then   -- all its cruise missiles in one order, one building each
        local list2 = {}
        while #list2 < math.min(math.floor(num(j, "Ammo_Cruise")), 48) do
          local t = next_(bld, 1, 1)
          if not t then break end
          count(t.model)
          list2[#list2 + 1] = t.model.Parent and t.model or t.pos
        end
        if #list2 > 0 then
          order2[#order2 + 1] = { action = "Cruise", units = { j }, targets = list2 }
          jobs[j], ours[j], done = { kind = "Cruise", ammo = num(j, "Ammo_Cruise"), at = os.clock(), busy = 180 }, true, true
        end
      end
      local bomb = num(j, "Ammo_GlideBomb") > 0 and "GlideBomb" or not far and num(j, "Ammo_JDAM") > 0 and "JDAM" or nil
      if not done and bomb then
        if harmDone then
          local t, i = next_(bld, 1, at2)
          if t then
            at2 = i
            count(t.model)
            give(j, bomb == "JDAM" and "Bomb" or "Glide", bomb, t.model.Parent and t.model or t.pos, t.model)
            done = true
          end
        elseif not parked(j) then done = true   -- waits for the HARMs over its own city
        else cap[#cap + 1] = { j, true } done = true end
      end
      if not done then   -- nothing left to drop: fight over the enemy city while there is somebody to fight, else reload
        if num(j, "Ammo_AMRAAM") > 0 and strikeAmmo(j) == 0 and os.clock() - lastAir < 40 then if not parked(j) then cap[#cap + 1] = { j, false } end
        elseif not parked(j) then back[#back + 1] = j end
      end
    end
    for _, o in ipairs(order2) do if not (current() and running) then return end send(o) end
    local over, wait_ = {}, {}
    for _, c in ipairs(cap) do table.insert(c[2] and wait_ or over, c[1]) end
    if st.enemyCenter and #over > 0 and os.clock() - (J.capAt or -1e9) > 20 then
      J.capAt = os.clock()
      move(over, function(i) return ring(st.enemyCenter, i, CAP) end)
    end
    if #wait_ > 0 then move(wait_, function(i, j) local p = posOf(j) return p and ring(p, i, 150) end) end
    callBack(back, "amunisi habis atau rusak")
  end
  -- ===== air support: while Capture runs, some jets circle over the chosen zones and hit what is inside =====
  -- squads: cannon. Vehicles that stand still: bomb. Vehicles with air defence: HARM (used for nothing else here). Enemy aircraft: AMRAAM. B-52: from far only.
  local CAS = { WIDE = 120, AIR = 500, RING = 350, SAFE = 60, GUN_TIME = 45, IDLE = 60 }
  local okKinds, Kinds = pcall(function() return require(RS:WaitForChild("VehicleKinds", 10)) end)
  local post = setmetatable({}, { __mode = "k" })   -- jet -> key of the zone it circles over
  local strafed = setmetatable({}, { __mode = "k" })   -- target -> cannon runs so far: the least shot at comes next
  local deaf = setmetatable({}, { __mode = "k" })   -- targets the game does not let HARM home on
  local peace = {}   -- owner -> when the game said their aircraft cannot be attacked now (no war)
  local dry = setmetatable({}, { __mode = "k" })   -- jets whose cannon is empty until they were home (it holds 8 runs)
  local function cannon(j)
    if parked(j) then dry[j] = nil end
    if dry[j] or num(j, "AmmoMax_GunPod") > 0 and num(j, "Ammo_GunPod") <= 0 then return false end
    return GUN[j:GetAttribute("HeliKind")] or num(j, "AmmoMax_GunPod") > 0
  end
  local function refused(text)   -- the game's answer to an order
    if text:find("gun pod is empty", 1, true) then   -- it does not say which jet: the last one that was told to use it
      local last, at
      for j, w in pairs(jobs) do if w.m and not w.kind and os.clock() - w.at < 8 and (not at or w.at > at) then last, at = j, w.at end end
      if last then dry[last], jobs[last] = true, nil end
      return
    end
    for j, w in pairs(jobs) do
      if w.m and w.kind == "HARM" and text:find("HARM homes on radar", 1, true) and os.clock() - w.at < 8 then deaf[w.m], jobs[j] = true, nil
      elseif w.m and (w.kind == "AMRAAM" or w.kind == "Sidewinder") and text:find("cannot be attacked", 1, true) then
        local uid = w.m:GetAttribute("OwnerUserId")
        if uid then peace[uid] = os.clock() end
        jobs[j] = nil
      end
    end
  end
  local casUp, casSaid, farIdle = false, nil, 0
  local function hasRadar(m)
    local ok, k = pcall(function() return okKinds and Kinds.Find(m:GetAttribute("VehicleKind")) end)
    local role = ok and type(k) == "table" and type(k.mobile) == "table" and k.mobile.role
    return role == "shorad" or role == "sam"
  end
  local function inZone(z, pos, more)
    local o = z.cf:PointToObjectSpace(pos)
    return math.abs(o.X) <= z.sx / 2 + more and math.abs(o.Z) <= z.sz / 2 + more
  end
  local function casTargets(zones)   -- by zone key: what can be hit there
    pcall(st.scanUnits)
    local out, n = {}, 0
    for _, z in ipairs(zones) do
      local list = {}
      for _, u in ipairs(st.units) do
        if not u.away and inZone(z, u.pos, CAS.WIDE) then
          local safe = not u.moving
          for _, p in ipairs(st.unitOwn or {}) do if Vector3.new(p.X - u.pos.X, 0, p.Z - u.pos.Z).Magnitude < CAS.SAFE then safe = false break end end
          list[#list + 1] = { m = u.model, pos = u.pos, squad = u.squad, radar = not u.squad and hasRadar(u.model), bomb = safe, aa = J.casAA and (u.squad and u.model:GetAttribute("SquadId") == "StingerTeam" or not u.squad and hasRadar(u.model)) }   -- bomb: stands still, none of ours near
        end
      end
      local folder = workspace:FindFirstChild("Helicopters")
      for _, h in ipairs(folder and folder:GetChildren() or {}) do
        local p = h:GetAttribute("Destroyed") ~= true and h:GetAttribute("HeliMode") ~= "Dead" and not parked(h) and st.isEnemy(h) and h:GetAttribute("OwnerUserId") ~= lp.UserId and posOf(h)
        if p and inZone(z, p, CAS.AIR) then list[#list + 1] = { m = h, pos = p, air = true } end
      end
      out[z.key], n = list, n + #list
    end
    return out, n
  end
  local function casOver(mine, why)
    if casUp then callBack(mine, why) end
    casUp = false
    table.clear(post)
  end
  local function support(mine)
    local Z = G.BC_ZONES
    if not (J.cas and G.BC_CAPTURING and Z and os.clock() - Z.at < 15 and #Z.list > 0) then
      casOver(mine, "bantuan udara selesai")
      J.casStatus = not J.cas and "" or "Starts when you press Start capture"
      return
    end
    local targets, n = casTargets(Z.list)
    local queue = (G.BC_RUNWAY or 0) > os.clock()   -- C-130J / A400M of Capture take off first, there is one runway
    local aimed, bombed = {}, {}   -- target -> jets busy with it; the same, without the cannon
    for _, j in ipairs(mine) do
      local w = jobs[j]
      if w and (w.m and (w.m.Parent == nil or w.m:GetAttribute("Destroyed") == true) or w.kind and num(j, "Ammo_" .. w.kind) < w.ammo or os.clock() - w.at > (w.busy or BUSY)) then
        if w.m and w.kind then shots[w.m] = { n = 1, at = os.clock() } end   -- on its way: look again later
        jobs[j], w = nil, nil
        if post[j] then post[j] = false end   -- back to its circle
      end
      if w and w.m then aimed[w.m] = (aimed[w.m] or 0) + 1 bombed[w.m] = w.kind and true or bombed[w.m] end
      if home[j] and parked(j) and ready(j) then home[j] = nil end
    end
    local function fresh(m) local s = shots[m] return not bombed[m] and not (s and os.clock() - s.at < 25) end
    local function fire(j, action, kind, t, more)
      local o = { action = action, units = { j }, target = t.m }
      for k, v in pairs(more or {}) do o[k] = v end
      jobs[j], ours[j] = { kind = kind, ammo = kind and num(j, "Ammo_" .. kind) or 0, at = os.clock(), m = t.m, busy = not kind and CAS.GUN_TIME or nil }, true
      aimed[t.m] = (aimed[t.m] or 0) + 1
      bombed[t.m] = kind and true or bombed[t.m]
      send(o)
    end
    -- who circles: those already up first
    local crew, bombers = {}, {}
    for _, j in ipairs(mine) do
      if FAR[j:GetAttribute("HeliKind")] then bombers[#bombers + 1] = j
      elseif post[j] ~= nil and home[j] then post[j] = nil
      elseif post[j] ~= nil then crew[#crew + 1] = j end
    end
    for _, j in ipairs(mine) do
      if #crew >= J.casN then break end
      if post[j] == nil and not FAR[j:GetAttribute("HeliKind")] and not home[j] and (GUN[j:GetAttribute("HeliKind")] or strikeAmmo(j) > 0) and num(j, "HeliHealth") >= 0.7 * num(j, "HeliHealthMax") and (not parked(j) or ready(j) and not queue) then
        post[j] = false
        crew[#crew + 1] = j
      end
    end
    if #crew > 0 and not casUp then casUp = true flog(("JET bantuan udara mulai: %d jet, %d zona"):format(#crew, #Z.list)) end
    local places = {}   -- zones with enemies, else with own troops, else all chosen ones
    for _, z in ipairs(Z.list) do if #targets[z.key] > 0 then places[#places + 1] = z end end
    if #places == 0 then for _, z in ipairs(Z.list) do if (z.units or 0) > 0 then places[#places + 1] = z end end end
    if #places == 0 then places = Z.list end
    local go, back, hits = {}, {}, 0
    for i, j in ipairs(crew) do
      if not (current() and G.BC_CAPTURING) then return end
      local z, gun = places[(i - 1) % #places + 1], cannon(j)
      if num(j, "HeliHealth") > 0 and num(j, "HeliHealth") < WEAK * num(j, "HeliHealthMax") or not gun and strikeAmmo(j) + num(j, "Ammo_AMRAAM") == 0 then back[#back + 1] = j post[j] = nil
      elseif not jobs[j] then
        local bomb = num(j, "Ammo_GlideBomb") > 0 and "GlideBomb" or num(j, "Ammo_JDAM") > 0 and "JDAM" or nil
        local function drop(t) fire(j, bomb == "JDAM" and "Bomb" or "Glide", bomb, t, { rounds = 1, target = t.squad and t.pos or t.m }) end
        local best, how, rank
        for _, t in ipairs(targets[z.key]) do
          local h, r
          if t.air then
            local kind = num(j, "Ammo_AMRAAM") > 0 and "AMRAAM" or num(j, "Ammo_Sidewinder") > 0 and "Sidewinder"
            if kind and os.clock() - (peace[t.m:GetAttribute("OwnerUserId")] or -1e9) > 300 and (aimed[t.m] or 0) < PER_PLANE then h, r = function() fire(j, kind == "AMRAAM" and "Amraam" or "Sidewinder", kind, t) end, 1 end
          elseif t.radar and not deaf[t.m] and num(j, "Ammo_HARM") > 0 and fresh(t.m) then h, r = function() fire(j, "Harm", "HARM", t) end, 2
          elseif bomb and t.bomb and fresh(t.m) and (t.aa or not (t.squad and gun)) then h, r = function() drop(t) end, t.aa and 2.5 or 3   -- Stingers and Avengers first: they shoot the helis down
          elseif gun and (aimed[t.m] or 0) < 2 then h, r = function() strafed[t.m] = (strafed[t.m] or 0) + 1 fire(j, "Gun", nil, t) end, (t.aa and 3.5 or t.squad and 4 or 5) + (strafed[t.m] or 0) end
          if h and (not best or r < rank) then best, how, rank = t, h, r end
        end
        if best then how() hits += 1 if post[j] == false then post[j] = z.key end
        elseif post[j] ~= z.key then post[j] = z.key go[#go + 1] = { j, z } end
      end
    end
    if #go > 0 then
      local where, list = {}, {}
      for i, g in ipairs(go) do list[i], where[g[1]] = g[1], g[2] end
      move(list, function(i, j) return ring(where[j].pos, i, CAS.RING) end)
    end
    -- bombers leave the ground only for a target that stands still, and stay far away from it
    for _, j in ipairs(bombers) do
      if not jobs[j] and not home[j] and (not parked(j) or ready(j) and not queue) then
        local list = {}
        for _, z in ipairs(Z.list) do for _, t in ipairs(targets[z.key]) do if t.bomb and fresh(t.m) then table.insert(list, t.aa and 1 or #list + 1, t) end end end
        if #list > 0 and num(j, "Ammo_GlideBomb") > 0 then farIdle = os.clock() hits += 1 fire(j, "Glide", "GlideBomb", list[1], { rounds = 1, target = list[1].squad and list[1].pos or list[1].m })
        elseif #list > 0 and num(j, "Ammo_Cruise") >= 1 then
          local at = {}
          for i = 1, math.min(#list, math.floor(num(j, "Ammo_Cruise")), 8) do at[i] = list[i].squad and list[i].pos or list[i].m shots[list[i].m] = { n = 1, at = os.clock() + 60 } end
          farIdle, hits = os.clock(), hits + 1
          jobs[j], ours[j] = { kind = "Cruise", ammo = num(j, "Ammo_Cruise"), at = os.clock(), busy = 180 }, true
          send({ action = "Cruise", units = { j }, targets = at })
        elseif not parked(j) and os.clock() - farIdle > CAS.IDLE then back[#back + 1] = j end
      end
    end
    callBack(back, "bantuan udara: amunisi habis, rusak atau tidak ada sasaran")
    J.casStatus = #crew == 0 and queue and "Waiting: your transport planes take off first" or #crew == 0 and "No armed jet is ready" or n == 0 and ("%d jets over the zones, no enemies there"):format(#crew) or ("%d jets over the zones, %d enemies there"):format(#crew, n)
    local line = ("%d jet, %d musuh, %d perintah"):format(#crew, n, hits)
    if hits > 0 or line ~= casSaid and n == 0 then if line ~= casSaid then flog("JET bantuan: " .. line) end casSaid = line end
  end
  -- ===== intercept: some jets circle over the main island (or your city) and shoot down enemy aircraft there, of everybody or only of the players you ticked =====
  local CAP_FILE, CAP_RANGE, CAP_AWAY = "bc_attack_intercept.txt", 4500, 1100   -- studs from your city: enemy cities are further away, no chase into their air defence
  J.cap, J.capAll, J.capN, J.capWho, J.capStatus, J.capList, J.capWhere = false, true, 4, {}, "", {}, "mid"   -- mid = main island, city = near your own, map = everywhere
  pcall(function()
    local text = readfile(CAP_FILE)
    local on, all, n = text:match("^(%d) (%d) (%d+)")
    if on then J.cap, J.capAll, J.capN = on == "1", all == "1", tonumber(n) end
    J.capWhere = ({ ["0"] = "city", ["3"] = "map" })[text:match("^%d %d %d+ (%d)")] or "mid"
    for uid in (text:match("\n(.*)") or ""):gmatch("%d+") do J.capWho[uid] = true end
  end)
  function J.saveCap()
    local who = {}
    for uid in pairs(J.capWho) do who[#who + 1] = uid end
    pcall(writefile, CAP_FILE, ("%d %d %d %d\n%s"):format(J.cap and 1 or 0, J.capAll and 1 or 0, J.capN, J.capWhere == "city" and 0 or J.capWhere == "map" and 3 or 2, table.concat(who, ",")))
  end
  local guard = setmetatable({}, { __mode = "k" })   -- jet -> true: on patrol, false: has to be sent to its circle
  local capSaid
  local function capPlayers(air)   -- who can be ticked: everybody but you and your allies
    local list = {}
    for _, p in ipairs(Players:GetPlayers()) do
      if p ~= lp and st.isEnemy({ GetAttribute = function(_, k) return k == "OwnerUserId" and p.UserId or nil end }) then
        local country = tostring(p:GetAttribute("CountryName") or "")
        list[#list + 1] = { uid = tostring(p.UserId), name = country ~= "" and country or p.DisplayName, who = "@" .. p.Name, up = air[p.UserId] or 0, war = st.warActive(p.UserId) == true }
      end
    end
    table.sort(list, function(a, b) if a.up ~= b.up then return a.up > b.up end return a.name < b.name end)
    J.capList = list
  end
  local capEyes   -- where the E-7 circles for the patrol
  local EYES_DANGER, EYES_CALM = 1800, 30   -- an enemy fighter this close: back over your city; seconds without danger before it comes forward again
  local dangerAt = -math.huge
  local function fighter(h) local k = h:GetAttribute("HeliKind") return GUN[k] or k == "F35B" end
  local function eyesFor(eyes, center, busy, crew, enemies)   -- behind the patrol, on the side of your own city: its radar gives the fighters more reach
    local e = eyes[1]
    if not e then capEyes = nil return end
    if not J.awacs or not center then
      if capEyes then callBack({ e }, "intercept: AWACS tidak dipakai") capEyes = nil end
      return
    end
    local weak = num(e, "HeliHealth") > 0 and num(e, "HeliHealth") < EYES_WEAK * num(e, "HeliHealthMax")
    if parked(e) then
      eyesHome, home[e] = posOf(e), nil
      if capEyes and os.clock() - capEyes.at > 60 then capEyes = nil end   -- it came back or never left: send it again
      if weak or busy then return end
    elseif home[e] then return
    elseif weak then capEyes = nil return callBack({ e }, "E-7 kena tembak") end
    local h = eyesHome or posOf(e)
    if not h then return end
    -- it falls back with the fighters: nobody of them at the front, or an enemy fighter near it
    local at, guards = posOf(e), 0
    for _, j in ipairs(crew) do
      local p = not parked(j) and not home[j] and posOf(j)
      if p and Vector3.new(p.X - center.X, 0, p.Z - center.Z).Magnitude < 1500 then guards += 1 end
    end
    for _, m in ipairs(at and enemies or {}) do
      local p = fighter(m) and posOf(m)
      if p and Vector3.new(p.X - at.X, 0, p.Z - at.Z).Magnitude < EYES_DANGER then dangerAt = os.clock() end
    end
    local back = guards == 0 or os.clock() - dangerAt < EYES_CALM
    if capEyes and capEyes.back == back and (capEyes.pos - center).Magnitude < 400 then return end
    if back and parked(e) then return end   -- not needed yet: stays on its place
    local x, z = h.X - center.X, h.Z - center.Z
    local far = math.max(math.sqrt(x * x + z * z), 1)
    local k = back and 1 or math.min(EYES_BEHIND, far) / far
    capEyes, ours[e] = { pos = center, at = os.clock(), back = back }, true
    send({ action = "Station", units = { e }, target = Vector3.new(center.X + x * k, center.Y, center.Z + z * k) })
    flog(back and ("JET intercept: E-7 mundur ke atas kota, " .. (guards == 0 and "tidak ada jet di depan" or "jet musuh mendekat")) or ("JET intercept: E-7 berputar %d stud di belakang patroli"):format(k * far))
  end
  -- the patrol also bombs what stands on the ground or sails (City plan script: J.capBomb). Ships first; nothing next to your own units
  J.capBomb = false
  local REACH_BOMB, NEAR_OWN, AWAY_MAX = { GlideBomb = 1700, JDAM = 650 }, 45, 4
  local bombed, spotted = setmetatable({}, { __mode = "k" }), setmetatable({}, { __mode = "k" })   -- target -> { n, at }; unit -> { pos, since when it stands there }
  local capWas
  local function groundTargets()
    local out, own, now = {}, {}, os.clock()
    for _, f in ipairs({ "Ships", "MilitaryTrucks", "Squads" }) do
      local folder = workspace:FindFirstChild(f)
      for _, m in ipairs(folder and folder:GetChildren() or {}) do
        local p = m:GetAttribute("OwnerUserId") ~= nil and m:GetAttribute("Destroyed") ~= true and posOf(m)
        if p and st.isEnemy(m) then
          local s = spotted[m]
          if not s or (s.pos - p).Magnitude > 3 then s = { pos = p, at = now } spotted[m] = s end
          local b = bombed[m]
          if b and now - b.at > 35 then b, bombed[m] = nil, nil end
          if (f == "Ships" or now - s.at > 3) and (b and b.n or 0) < (f == "Ships" and 2 or 1) and now - (peace[tonumber(m:GetAttribute("OwnerUserId"))] or -1e9) > 300 then
            out[#out + 1] = { m = m, pos = p, rank = f == "Ships" and 1 or f == "MilitaryTrucks" and 2 or 3, squad = f == "Squads", ship = f == "Ships" }
          end
        elseif p then own[#own + 1] = p end
      end
    end
    local good = {}
    for _, t in ipairs(out) do
      local clear = true
      for _, p in ipairs(own) do if Vector3.new(p.X - t.pos.X, 0, p.Z - t.pos.Z).Magnitude < NEAR_OWN then clear = false break end end
      if clear then good[#good + 1] = t end
    end
    return good
  end
  local function intercept(mine, eyes)
    local flying, air, enemies = {}, {}, {}
    local folder = workspace:FindFirstChild("Helicopters")
    for _, h in ipairs(folder and folder:GetChildren() or {}) do
      if h:GetAttribute("Destroyed") ~= true and h:GetAttribute("HeliMode") ~= "Dead" and not parked(h) and h:GetAttribute("OwnerUserId") ~= lp.UserId and st.isEnemy(h) then
        local uid = tonumber(h:GetAttribute("OwnerUserId")) or 0
        air[uid] = (air[uid] or 0) + 1
        enemies[#enemies + 1] = h
        if (J.capAll or J.capWho[tostring(uid)]) and os.clock() - (peace[uid] or -1e9) > 300 then flying[#flying + 1] = h end
      end
    end
    capPlayers(air)
    if not J.cap then
      local list = {}
      for j in pairs(guard) do list[#list + 1] = j end
      if #list > 0 then callBack(list, "intercept selesai") table.clear(guard) end
      if capEyes and eyes[1] then callBack({ eyes[1] }, "intercept selesai") end
      capEyes = nil
      J.capStatus = ""
      return
    end
    local queue, crew, center = (G.BC_RUNWAY or 0) > os.clock(), {}, nil
    for _, j in ipairs(mine) do if parked(j) then center = posOf(j) break end end
    J.capCenter = center or J.capCenter
    center = J.capCenter or mine[1] and posOf(mine[1])
    local spots = { center }   -- where they circle: over your zones on the main island, else over its middle
    if J.capWhere ~= "city" then
      local own, all = {}, {}
      for _, z in ipairs(G.BC_ZONES and G.BC_ZONES.list or {}) do all[#all + 1] = z.pos if z.mine then own[#own + 1] = z.pos end end
      if #own == 0 then   -- not yours yet: their Avengers (480) stand there. Wait on your side of it, the missiles do the rest of the way
        for i, p in ipairs(all) do
          local h = J.capCenter
          local x, z = h and h.X - p.X or 0, h and h.Z - p.Z or 0
          local far = math.sqrt(x * x + z * z)
          if far > CAP_AWAY then all[i] = Vector3.new(p.X + x / far * CAP_AWAY, p.Y, p.Z + z / far * CAP_AWAY) end
        end
      end
      spots = #own > 0 and own or #all > 0 and all or { Vector3.new((K.MID.x0 + K.MID.x1) / 2, 0, (K.MID.z0 + K.MID.z1) / 2) }
      center = spots[1]
    end
    local function covers(p, d)
      if J.capWhere == "map" then return true end
      if J.capWhere == "city" then return d <= CAP_RANGE end
      return p.X > K.MID.x0 - 500 and p.X < K.MID.x1 + 500 and p.Z > K.MID.z0 - 500 and p.Z < K.MID.z1 + 500
    end
    local function armed(j) return num(j, "Ammo_AMRAAM") + num(j, "Ammo_Sidewinder") > 0 end
    for _, j in ipairs(mine) do
      if home[j] and parked(j) and ready(j) then home[j] = nil end
      if guard[j] ~= nil then
        local w = jobs[j]
        if w and (w.m == nil or w.m.Parent == nil or w.m:GetAttribute("Destroyed") == true or parked(w.m) or num(j, "Ammo_" .. w.kind) < w.ammo or os.clock() - w.at > BUSY) then jobs[j], guard[j] = nil, false end
        if home[j] or #crew >= J.capN and not jobs[j] then
          if not home[j] then callBack({ j }, "intercept: jumlah dikurangi") end
          guard[j] = nil
        else crew[#crew + 1] = j end
      end
    end
    for _, j in ipairs(mine) do
      if #crew >= J.capN then break end
      if guard[j] == nil and post[j] == nil and not home[j] and not FAR[j:GetAttribute("HeliKind")] and armed(j) and num(j, "HeliHealth") >= 0.7 * num(j, "HeliHealthMax") and (not parked(j) or ready(j) and not queue) then
        guard[j], crew[#crew + 1] = false, j
      end
    end
    if #crew > 0 or capEyes then eyesFor(eyes, center, queue, crew, enemies) end
    if capWas ~= J.capWhere then   -- another place: everybody goes there
      capWas = J.capWhere
      for j, on in pairs(guard) do if on then guard[j] = false end end
    end
    local ground, busyBombing, away = J.capBomb and groundTargets() or {}, 0, 0
    J.capSeen = #ground   -- enemies on the ground or at sea that are loaded, also out of reach
    for _, j in ipairs(crew) do if jobs[j] and jobs[j].bomb then busyBombing += 1 end end
    for _, j in ipairs(mine) do if home[j] then away += 1 end end
    local near, aimed = {}, {}
    for _, h in ipairs(flying) do
      local p = posOf(h)
      local d
      for _, c in ipairs(p and spots or {}) do d = math.min(d or math.huge, Vector3.new(p.X - c.X, 0, p.Z - c.Z).Magnitude) end
      if d and covers(p, d) then near[#near + 1] = { m = h, d = d, p = p } end
    end
    table.sort(near, function(a, b) return a.d < b.d end)   -- closest to your zones (or city) first
    for _, j in ipairs(crew) do local w = jobs[j] if w and w.m then aimed[w.m] = (aimed[w.m] or 0) + 1 end end
    local go, back = {}, {}
    for _, j in ipairs(crew) do
      if num(j, "HeliHealth") > 0 and num(j, "HeliHealth") < WEAK * num(j, "HeliHealthMax") or not armed(j) and not jobs[j] then back[#back + 1] = j guard[j] = nil
      elseif not jobs[j] then
        local pick
        for _, t in ipairs(near) do if (aimed[t.m] or 0) < PER_PLANE then pick = t break end end
        if pick then
          local kind = num(j, "Ammo_AMRAAM") > 0 and "AMRAAM" or "Sidewinder"
          jobs[j], ours[j], aimed[pick.m] = { kind = kind, ammo = num(j, "Ammo_" .. kind), at = os.clock(), m = pick.m }, true, (aimed[pick.m] or 0) + 1
          send({ action = kind == "AMRAAM" and "Amraam" or "Sidewinder", units = { j }, target = pick.m })
          flog(("JET intercept: %s ke %s, %d stud dari patroli"):format(kind, tostring(pick.m:GetAttribute("HeliKind")), pick.d))
        else
          local bomb = J.capBomb and (num(j, "Ammo_GlideBomb") > 0 and "GlideBomb" or num(j, "Ammo_JDAM") > 0 and "JDAM") or nil
          local p, best, bestD = posOf(j), nil, nil
          if bomb and p and busyBombing < math.ceil(#crew / 2) then   -- the other half keeps watching the sky
            for _, t in ipairs(ground) do
              local d = Vector3.new(p.X - t.pos.X, 0, p.Z - t.pos.Z).Magnitude
              local n = bombed[t.m] and bombed[t.m].n or 0
              if d <= REACH_BOMB[bomb] and n < (t.ship and 2 or 1) and (not best or t.rank < best.rank or t.rank == best.rank and d < bestD) then best, bestD = t, d end
            end
          end
          if best then
            busyBombing += 1
            bombed[best.m] = { n = (bombed[best.m] and bombed[best.m].n or 0) + 1, at = os.clock() }
            jobs[j], ours[j] = { kind = bomb, ammo = num(j, "Ammo_" .. bomb), at = os.clock(), m = best.m, bomb = true }, true
            send({ action = bomb == "JDAM" and "Bomb" or "Glide", units = { j }, target = best.squad and best.pos or best.m, rounds = 1 })
            flog(("JET patroli: %s ke %s, %d stud"):format(bomb, tostring(best.m:GetAttribute("ShipKind") or best.m:GetAttribute("VehicleKind") or best.m:GetAttribute("SquadId")), bestD))
          elseif J.capBomb and not bomb and num(j, "AmmoMax_GlideBomb") + num(j, "AmmoMax_JDAM") > 0 and #ground > 0 and away < AWAY_MAX then   -- new bombs, only a few at a time
            away += 1
            back[#back + 1] = j
            guard[j] = nil
          elseif guard[j] == false then guard[j] = true go[#go + 1] = j end
        end
      end
    end
    if #go > 0 and center then move(go, function(i) return ring(spots[(i - 1) % #spots + 1], i, 350) end) end
    callBack(back, "intercept: rudal habis atau rusak")
    J.capStatus = #crew == 0 and (queue and "Waiting: your transport planes take off first" or "No jet with AMRAAM or AIM-9X is ready") or ("%d jets on patrol, %d enemy aircraft %s"):format(#crew, #near, J.capWhere == "map" and "on the map" or J.capWhere == "city" and "near" or "over the main island")
    if J.capStatus ~= capSaid then capSaid = J.capStatus flog("JET intercept: " .. capSaid) end
  end
  local function awacsUp(eyes, mine)   -- circles over the own city while the jets wait there, then stays BEHIND the foremost jet, on the side away from the enemy
    if not (J.awacs and #eyes > 0 and st.enemyCenter) or sentAwacs and os.clock() - sentAwacs < 15 then return end
    local e = eyes[1]
    local at = posOf(e)
    if not at then return end
    if parked(e) then
      if num(e, "HeliHealth") < EYES_WEAK * num(e, "HeliHealthMax") or sentAwacs and os.clock() - sentAwacs < 60 then return end
      eyesHome, eyesAt, home[e] = at, nil, nil
    elseif home[e] then return
    elseif num(e, "HeliHealth") > 0 and num(e, "HeliHealth") < EYES_WEAK * num(e, "HeliHealthMax") then ours[e] = true return callBack({ e }, "E-7 kena tembak") end
    local base = eyesHome or mine[1] and posOf(mine[1]) or at
    local way = Vector3.new(base.X - st.enemyCenter.X, 0, base.Z - st.enemyCenter.Z)
    if way.Magnitude < 1 then return end
    local front = way.Magnitude   -- how far the foremost jet is from the enemy city
    if inAt then for _, j in ipairs(mine) do
      local p = not parked(j) and not home[j] and posOf(j)
      if p then front = math.min(front, Vector3.new(p.X - st.enemyCenter.X, 0, p.Z - st.enemyCenter.Z).Magnitude) end
    end end
    local d = math.min(way.Magnitude, math.max(EYES_NEAREST, front + EYES_BEHIND))
    if eyesAt and math.abs(d - eyesAt) < 300 then return end
    sentAwacs, eyesAt, ours[e] = os.clock(), d, true
    send({ action = "Station", units = { e }, target = st.enemyCenter + way.Unit * d })
    flog(("JET E-7 berputar %d dari kota musuh, jet terdepan %d"):format(d, front))
  end
  local function tick()
    local mine, eyes, foes = look()
    local c = { jets = #mine, up = 0, loading = 0, foes = #foes, eyes = #eyes, harm = 0, glide = 0, amraam = 0, radars = J.count.radars }
    for _, j in ipairs(mine) do
      if not parked(j) then c.up += 1 elseif not full(j) then c.loading += 1 end
      c.harm, c.glide, c.amraam = c.harm + num(j, "Ammo_HARM"), c.glide + num(j, "Ammo_GlideBomb") + num(j, "Ammo_JDAM"), c.amraam + num(j, "Ammo_AMRAAM")
    end
    J.count = c
    local now = ("%d terbang, %d mengisi, %d siap"):format(c.up, c.loading, c.jets - c.up - c.loading)   -- how fast the runway and the loading are
    if now ~= shown and (upAt or inAt or c.up > 0) and os.clock() - shownAt >= 10 then shown, shownAt = now, os.clock() flog("JET " .. now) end
    if #foes > 0 then lastAir = os.clock() end
    local fight = running and st.mode == "city" and st.enemyUid and st.warActive(st.enemyUid) and not st.scanning
    local soon = fight   -- switched on late, or the war came without a mobilisation: up at once as well, they wait over their own city
    if st.warsMode() then for _, w in ipairs(st.wars) do if w.state == "Mobilising" and st.warLeft(w) <= UP_BEFORE then soon = true end end end
    if J.on and (soon or upAt or inAt) then   -- the attack on a city needs them all
      if casUp or next(guard) then casUp = false table.clear(post) table.clear(guard) table.clear(jobs) capEyes = nil end
      if J.cap then J.capStatus = "Busy with your attack on a city" end
      J.casStatus = J.cas and "Busy with your attack on a city" or ""
    else
      intercept(mine, eyes)
      local rest = {}
      for _, j in ipairs(mine) do if guard[j] == nil then rest[#rest + 1] = j end end
      support(rest)
    end
    if not J.on then
      if upAt or inAt then callBack(mine, "dimatikan") callBack(eyes, "dimatikan") upAt, inAt, sentAwacs, eyesAt = nil, nil, nil, nil end
      return say("")
    end
    if #mine == 0 then return say("No armed jets. Put them on your aprons in Production, Airfields.") end
    if soon then holdFrom = os.clock() end
    if soon and J.early and not upAt then
      upAt = os.clock()
      local list = {}
      for _, j in ipairs(mine) do if parked(j) then list[#list + 1] = j home[j], jobs[j] = nil, nil end end   -- the last attack is over for them: they count again
      flog(("JET lepas landas: %d"):format(#list))
      move(list, function(i, j) local p = posOf(j) return p and ring(p, i, 200) end)   -- over their own city
      if st.mode == "city" then awacsUp(eyes, mine) end
    end
    if fight then
      awacsUp(eyes, mine)
      if (st.wavesDone or 0) < J.after then return say(("Waiting for the missiles: wave %d of %d is done"):format(st.wavesDone or 0, J.after)) end
      if not inAt then inAt = os.clock() table.clear(shots) flog(("JET masuk: %d jet, HARM %d, bom %d, AMRAAM %d"):format(#mine, c.harm, c.glide, c.amraam)) end
      strike(mine, foes)
      return say("Attacking the enemy city")
    end
    if inAt or upAt and not soon and os.clock() - math.max(upAt, holdFrom) > HOLD_MAX then
      callBack(mine, "serangan selesai") callBack(eyes, "serangan selesai")
      upAt, inAt, sentAwacs, eyesAt = nil, nil, nil, nil
    end
    say(upAt and "In the air over your city, waiting for the attack" or "Ready. They follow your next attack on a city")
  end
  task.spawn(function()
    local r = RS:WaitForChild("HeliRemotes", 20)
    r = r and r:WaitForChild("Result", 20)
    if r then table.insert(conns, r.OnClientEvent:Connect(function(ok, text) if not ok and text then refused(tostring(text)) end end)) end
  end)
  task.spawn(function()
    while current() do
      local ok, err = pcall(tick)
      if not ok then J.status = "Error: " .. tostring(err) flog("JET ERROR " .. tostring(err)) task.wait(5) end
      task.wait((J.on or J.cas or J.cap) and 2 or 3)
    end
    pcall(function() if upAt or inAt or casUp or next(guard) then local mine, eyes = look() callBack(mine, "script berhenti") callBack(eyes, "script berhenti") end end)
  end)
end
jetsPart()
-- ===== CYBER: break into the enemy you attack, slow its air defence exactly while your missiles land; answer break-ins at home =====
-- CyberRemotes: Launch(id, userId), Respond("Evict", intrusion id / "Takedown", userId / "Scan" "Lockdown" "Restore", 0), Watch() asks for
-- State = { command, defence, firewall, electronics, operation, lockedUntil, lockdownUntil, targets = { { userId, access, retryAt, lockedDown, patched } },
-- attacks = { [id] = { readyAt } }, response = { kind, doneAt }, intrusions = { { id, from, staging } }, effects = { [name] = until }, traced, ...ReadyAt }. All times: server clock.
st.cyber = { attack = false, defend = false, status = "", guard = "", waves = 0 }
do
  local Y = st.cyber
  local FILE = "bc_attack_cyber.txt"
  pcall(function()
    local a, d = readfile(FILE):match("^(%d) (%d)")
    if a then Y.attack, Y.defend = a == "1", d == "1" end
  end)
  function Y.save() pcall(writefile, FILE, (Y.attack and "1 " or "0 ") .. (Y.defend and "1" or "0")) end
  local LAG, MIN_HITS, MARGIN = "AirDefenceLag", 15, 1   -- fewer missiles than MIN_HITS in one window are not worth the price
  local C, launch, respond, watch, state
  local flights = {}        -- your missiles on their way to the enemy city: arrival times
  local respondedAt = -math.huge
  local askedAt, stateAt, sentAt, said, saidGuard = -math.huge, -math.huge, -math.huge, nil, nil
  local function fresh(since) return stateAt > since + 0.5 or os.clock() - since > 8 end   -- the server has told what became of the last request
  local function now() return workspace:GetServerTimeNow() end
  local function left(t) return (tonumber(t) or 0) - now() end
  local function over(t) return (tonumber(t) or 0) == 0 or state.seen > t + 0.5 end   -- the state in hand is newer than the end of that operation
  local function say(t) Y.status = t local k = t:gsub("%d[%d:]*", "#") if k ~= said then said = k flog("CYBER " .. t) end end
  local function guard(t) Y.guard = t local k = t:gsub("%d[%d:]*", "#") if k ~= saidGuard then saidGuard = k flog("CYBER JAGA " .. t) end end
  local function money()
    local s = lp:FindFirstChild("leaderstats")
    local m = s and s:FindFirstChild("Money")
    return m and tonumber(m.Value) or 0
  end
  local function can(cost) return money() >= (cost.money or 0) and (tonumber(state.electronics) or 0) >= (cost.electronics or 0) end
  local function clock(s) s = math.max(math.ceil(s), 0) return ("%d:%02d"):format(s // 60, s % 60) end

  -- ----- your missiles: where and when they land -----
  local function onFlight(fl)
    if not Y.attack or type(fl) ~= "table" or typeof(fl.to) ~= "Vector3" or not tonumber(fl.duration) then return end
    local uid = tonumber(fl.ownerUserId) or typeof(fl.launcher) == "Instance" and fl.launcher:GetAttribute("PlacementOwnerUserId")
    if uid ~= lp.UserId or not st.enemyCenter or not running then return end
    if Vector2.new(fl.to.X - st.enemyCenter.X, fl.to.Z - st.enemyCenter.Z).Magnitude > 3500 then return end
    flights[#flights + 1] = (tonumber(fl.startTime) or now()) + fl.duration
  end
  table.insert(conns, MissileRemotes:WaitForChild("MissileFlight").OnClientEvent:Connect(function(first, list)
    if first ~= "VisualBatch" then pcall(onFlight, first) return end
    for _, item in ipairs(type(list) == "table" and list or {}) do
      if type(item) == "table" then for _, fl in ipairs(item) do pcall(onFlight, fl) end end
    end
  end))
  function Y.window(lead, length)   -- the best moment for the effect to begin (lead = seconds from the click until it works): start, missiles in it
    local list, t = {}, now()
    for _, a in ipairs(flights) do if a > t then list[#list + 1] = a end end
    table.sort(list)
    flights = list
    local best, bestAt, last = 0, nil, 0
    for i, a in ipairs(list) do
      local from = a - MARGIN
      if from - lead >= t - 0.6 then   -- can still be reached
        last = math.max(last, i)
        while last < #list and list[last + 1] <= from + length do last += 1 end
        if last - i + 1 > best then best, bestAt = last - i + 1, from end
      end
    end
    return bestAt, best, #list
  end

  local function attack()
    if not Y.attack then return say("") end
    local uid = st.enemyUid
    if not (st.mode == "city" and uid) then return say("Choose an enemy city first") end
    if state.command ~= "ready" then return say(state.command == "none" and "You need a Cyber Command" or "Your Cyber Command needs power and workers") end
    local target
    for _, t in ipairs(state.targets or {}) do if t.userId == uid then target = t end end
    if not target then return say("Waits for a war with this country") end
    if left(state.lockedUntil) > 0 then return say("Your servers were taken down, back in " .. clock(left(state.lockedUntil))) end
    if left(state.lockdownUntil) > 0 then return say("Your own network is locked down, " .. clock(left(state.lockdownUntil))) end
    local op = state.operation
    if op and left(op.landsAt) > 0 then
      return say(op.kind == "intrusion" and "Breaking in, " .. clock(left(op.landsAt)) or "Air-defence lag starts in " .. clock(left(op.landsAt)))
    end
    if not fresh(sentAt) or op and not over(op.landsAt) then return end
    if left(target.lockedDown) > 0 then return say("They locked their network down, " .. clock(left(target.lockedDown))) end
    if not (target.access and left(target.access.expiresAt) > 0) then
      if left(target.retryAt) > 0 then return say("They are on alert, next try in " .. clock(left(target.retryAt))) end
      if not can(C.Intrusion) then return say("Not enough money or electronics to break in") end
      sentAt = os.clock()
      launch:FireServer(C.Intrusion.id, uid)
      return say("Breaking in")
    end
    local a = C.Attacks[LAG]
    local ready = math.max(left((state.attacks or {})[LAG] and state.attacks[LAG].readyAt), left(target.patched and target.patched[LAG]))
    if ready > 0 then return say("Inside. Air-defence lag is ready again in " .. clock(ready)) end
    if not can(a) then return say("Inside, but not enough money or electronics") end
    local lead = a.staging * (target.access.mapped and C.Recon.stagingScale or 1) + 0.3
    local from, hits, flying = Y.window(lead, a.duration)
    if not from or hits < MIN_HITS then return say(flying > 0 and ("Inside. Waits for more missiles, %d are flying"):format(flying) or "Inside. Waits for your missiles") end
    local wait_ = from - lead - now()
    if wait_ > 0.3 then return say(("Inside. Air-defence lag in %s, for %d missiles"):format(clock(wait_), hits)) end
    sentAt = os.clock()
    launch:FireServer(LAG, uid)
    Y.waves += 1
    flog(("CYBER lag dikirim: mulai %.1f dtk lagi, %d dari %d rudal tiba selama %d dtk"):format(lead, hits, flying, a.duration))
    say("Air-defence lag launched")
  end

  local function answer(kind, id)
    respondedAt = os.clock()
    respond:FireServer(kind, id or 0)
  end
  local function defend()
    if not Y.defend then return guard("") end
    local strong, r = state.defence == "ready", state.response
    if r and left(r.doneAt) > 0 then return guard(({ Evict = "Throwing the intruder out", Takedown = "Taking their servers down", Scan = "Searching the network", Restore = "Repairing the systems" })[r.kind] or "Busy") end
    if not fresh(respondedAt) or r and not over(r.doneAt) then return end
    -- somebody is inside: whoever strikes soonest goes first
    local worst, soon = nil, math.huge
    for _, v in ipairs(state.intrusions or {}) do
      local s = v.staging and left(v.staging.landsAt) > 0 and left(v.staging.landsAt) or math.huge
      if not worst or s < soon then worst, soon = v, s end
    end
    if worst then
      local cost = strong and C.Response.withDefence or C.Response.without
      if strong and soon < cost.seconds and left(state.lockdownUntil) <= 0 and left(state.lockdownReadyAt) <= 0 and can(C.Lockdown) and not running then   -- a lockdown stops your own attacks too
        answer("Lockdown")
        return guard("Locked down, they were about to strike")
      end
      if can(cost) then answer("Evict", worst.id) return guard("Throwing the intruder out") end
      return guard("An intruder is inside, but there is not enough money or electronics")
    end
    local hurt = 0
    for _, t in pairs(state.effects or {}) do hurt = math.max(hurt, left(t)) end
    if hurt > (strong and C.Restore.withDefence or C.Restore.without) + 3 and left(state.restoreReadyAt) <= 0 and can(C.Restore) then answer("Restore") return guard("Repairing the systems") end
    local who = state.traced and state.traced[1]
    if strong and who and who.userId and left(state.takedownReadyAt) <= 0 and can(C.Takedown) then answer("Takedown", who.userId) return guard("Taking their servers down") end
    local war = false
    for _, w in ipairs(st.wars or {}) do war = war or w.state == "Active" or w.state == "Mobilising" end
    if war and left(state.scanReadyAt) <= 0 and can(C.Scan) then answer("Scan") return guard("Searching the network") end
    guard(hurt > 0 and "Their attack ends in " .. clock(hurt) or strong and "Watching" or "Watching. A Cyber Defence building makes this much stronger")
  end

  task.spawn(function()
    local ok, err = pcall(function()
      C = require(RS:WaitForChild("CyberConfig", 20))
      local folder = RS:WaitForChild("CyberRemotes", 20)
      launch, respond, watch = folder:WaitForChild("Launch", 10), folder:WaitForChild("Respond", 10), folder:WaitForChild("Watch", 10)
      table.insert(conns, folder:WaitForChild("State", 10).OnClientEvent:Connect(function(s) if type(s) == "table" then s.seen = now() state, stateAt = s, os.clock() end end))
      table.insert(conns, folder:WaitForChild("Result", 10).OnClientEvent:Connect(function(good, text) if Y.attack or Y.defend then flog(("CYBER jawaban %s: %s"):format(good and "ok" or "TOLAK", tostring(text))) end end))
    end)
    if not ok then Y.status = "Cyber is not available: " .. tostring(err) return end
    while current() do
      if Y.attack or Y.defend then
        if os.clock() - askedAt > ((running or state and (state.operation or state.response) or not fresh(sentAt) or not fresh(respondedAt)) and 1.1 or 4) then askedAt = os.clock() pcall(watch.FireServer, watch) end
        if state then
          local a, e = pcall(attack)
          if not a then say("Error: " .. tostring(e)) end
          local b, f = pcall(defend)
          if not b then guard("Error: " .. tostring(f)) end
        end
      elseif Y.status ~= "" or Y.guard ~= "" then Y.status, Y.guard = "", "" end
      task.wait(0.25)
    end
  end)
end

local UI = UI.at
-- ===== panel =====
local savedPlan
pcall(function() savedPlan = readfile(K.PLAN_FILE) end)
if type(savedPlan) == "string" and savedPlan:match("%S") and not savedPlan:lower():find("icbm") and not savedPlan:lower():find("silo") then
  savedPlan = savedPlan:gsub("%s+$", "") .. "\nsemua icbm"
end
st.planText = (type(savedPlan) == "string" and savedPlan:match("%S")) and savedPlan or K.DEFAULT_PLAN
st.gapText, st.markOn, st.list = tostring(K.DEFAULT_GAP), true, {}
-- how many of each the player owns (launchers, ship ammo, aircraft ammo), refreshed every few seconds
local weaponCount, weaponCountAt = {}, -math.huge
local function countWeapons()
  if os.clock() - weaponCountAt < 3 then return weaponCount end
  weaponCountAt = os.clock()
  local c = {}
  for t, key in pairs(KEY_OF) do
    local n = #Mine.list(t)
    if n > 0 then c[key] = (c[key] or 0) + n end
  end
  local ships = workspace:FindFirstChild("Ships")
  for _, ship in ipairs(ships and ships:GetChildren() or {}) do
    if ship:GetAttribute("OwnerUserId") == lp.UserId then
      for _, w in ipairs(K.NAVY_WEAPONS) do c["n:kapal"] = (c["n:kapal"] or 0) + (tonumber(ship:GetAttribute("Ammo_" .. w)) or 0) end
    end
  end
  local helis = workspace:FindFirstChild("Helicopters")
  for _, jet in ipairs(helis and helis:GetChildren() or {}) do
    if jet:GetAttribute("OwnerUserId") == lp.UserId then
      for _, k in ipairs({ "Cruise", "ALBM", "JDAM" }) do c["a:" .. k] = (c["a:" .. k] or 0) + (tonumber(jet:GetAttribute("Ammo_" .. k)) or 0) end
    end
  end
  weaponCount = c
  return c
end
local function startRun(fn, ...)   -- one attack at a time: a stopped one may need a moment to end
  running, st.serverMsg, st.runBusy = true, "", true
  local args = { ... }
  task.spawn(function()
    local ok, err = pcall(fn, table.unpack(args))
    running, st.runBusy = false, false
    if not ok then st.status = "Error: " .. tostring(err) note("ERROR serang: " .. tostring(err)) end
  end)
end
local function onFire()
  if not current() then return end
  if running then
    running = false
    st.status = "Stopping..."
    return
  end
  if st.runBusy then st.status = "The last attack is still stopping, try again in a moment." return end
  local waves, err = parsePlan(st.planText)
  if not waves then st.status = "The plan has a mistake: " .. err return end
  if st.mode == "units" then
    if next(st.unitPick) == nil then st.status = "Choose whose units to hit first." return end
    if next(st.unitWeapon) == nil then st.status = "Choose a weapon first." return end
    startRun(st.runUnits)
    return
  end
  if st.scanning then st.status = "Wait, the enemy city is still loading..." return end
  if not st.target then st.status = "Choose an enemy first." return end
  pcall(writefile, K.PLAN_FILE, st.planText)
  startRun(runPlan, waves, math.max(0, tonumber(st.gapText) or K.DEFAULT_GAP))
end
local function chooseEnemy(uid)   -- choosing = loading its city
  if running then st.status = "Stop the attack before you change the target." return end
  if st.scanning then return end
  st.sel, st.listOpen, st.armed, st.warMsg = uid, false, false, ""
  loadEnemy(uid)
end
local function clock(sec) return ("%d:%02d"):format(sec // 60, sec % 60) end
-- the one button of the Attack tab: declare war -> wait for the war -> attack
local function mainStep()
  if running then return "stop", "Stop attack", "danger" end
  if st.mode == "units" then
    if next(st.unitPick) == nil then return "none", "Choose whose units to hit", "off" end
    if next(st.unitWeapon) == nil then return "none", "Choose a weapon", "off" end
    if st.unitLoop then return "fire", "Attack non-stop", "primary" end
    local n = #st.unitTargets()
    return "fire", n > 0 and ("Attack %d unit%s once"):format(n, n == 1 and "" or "s") or "Attack once", "primary"
  end
  if not st.target then return "none", "Choose an enemy first", "off" end
  if not st.warsMode() or not st.enemyUid or st.warActive(st.enemyUid) then return "fire", "Attack", "primary" end
  local w = st.warWith(st.enemyUid)
  if w then
    if w.state == "Paused" then return "none", "War paused, they are away", "off" end
    if st.armed then return "disarm", "Attacks by itself in " .. clock(st.warLeft(w)), "primary" end
    return "arm", "Attack when the war starts", "primary"
  end
  if st.declaring then return "none", "Declaring...", "off" end
  local t = st.warTargets[st.enemyUid]
  if t and t.ok ~= true then return "none", "War not possible now", "off" end
  if os.clock() - (st.confirmAt or -99) < 5 then return "declare", "Click again to declare war", "danger" end
  return "ask", "Declare war", "primary"
end
local function onMain()
  if not current() then return end
  local step = mainStep()
  if step == "fire" or step == "stop" then onFire()
  elseif step == "arm" then st.armed = true
  elseif step == "disarm" then st.armed = false
  elseif step == "ask" then st.confirmAt = os.clock()
  elseif step == "declare" and st.declare then
    st.confirmAt = nil
    st.declare(st.enemyUid, st.objective or "Tribute")
  end
end
local win
do
  local AIM = {
    { "auto", "Balanced", "Missiles 20%, air defence 20%, warehouses 20%, most expensive 40%" },
    { "aa", "Air defence", "All air defence and radar first" },
    { "misil", "Missiles", "All missile and drone launchers first" },
    { "gudang", "Warehouses", "Medium warehouses and large military factories first" },
    { "mahal", "Expensive", "The most expensive buildings first" },
  }
  -- where your own Cyber buildings stand: a label through walls, and distance + direction in words (also works in Light mode)
  local tags, where, whereAt = {}, "", -math.huge
  local function clearTags() for m, t in pairs(tags) do pcall(function() t.gui:Destroy() end) tags[m] = nil end end
  local function markCyber()
    if not st.cyber.mark then if next(tags) then clearTags() end return end
    if os.clock() - whereAt < 0.5 then return end
    whereAt = os.clock()
    local root = lp.Character and lp.Character:FindFirstChild("HumanoidRootPart")
    local eye, lines, seen = root and root.Position or workspace.CurrentCamera.CFrame.Position, {}, {}
    for _, name in ipairs({ "Cyber Command", "Cyber Defence" }) do
      local list = Mine.list(name)
      if #list == 0 then lines[#lines + 1] = name .. ": not built" end
      for _, m in ipairs(list) do
        local ok, cf = pcall(m.GetPivot, m)
        local part = m.PrimaryPart or m:FindFirstChildWhichIsA("BasePart", true)
        if ok then
          local x, z = cf.Position.X - eye.X, cf.Position.Z - eye.Z
          local far = math.sqrt(x * x + z * z)
          local way = (z < 0 and "north" or "south")
          if math.abs(x) > 2 * math.abs(z) then way = x > 0 and "east" or "west" elseif math.abs(z) <= 2 * math.abs(x) then way = way .. (x > 0 and "-east" or "-west") end
          local state = m:GetAttribute("UnderConstruction") == true and ", being built" or m:GetAttribute("Destroyed") == true and ", destroyed" or m:GetAttribute("Operational") == false and ", not working" or ""
          lines[#lines + 1] = ("%s: %d studs %s%s"):format(name, far, way, state)
          if part then
            local t = tags[m]
            if not t or t.part ~= part then
              if t then t.gui:Destroy() end
              local g, l = Instance.new("BillboardGui"), Instance.new("TextLabel")
              g.Name, g.Adornee, g.AlwaysOnTop, g.Size, g.StudsOffsetWorldSpace = "BCCyberTag", part, true, UDim2.fromOffset(260, 22), Vector3.new(0, 10, 0)
              l.Size, l.BackgroundTransparency, l.Font, l.TextSize = UDim2.fromScale(1, 1), 1, Enum.Font.GothamBold, 16
              l.TextColor3, l.TextStrokeTransparency = Color3.fromRGB(90, 220, 255), 0
              l.Parent, g.Parent = g, GUI_PARENT
              t = { gui = g, label = l, part = part }
              tags[m] = t
            end
            seen[m] = true
            local text = ("%s  %d studs%s"):format(name, math.floor(far / 10 + 0.5) * 10, state)
            if t.text ~= text then t.text = text t.label.Text = text end
          end
        end
      end
    end
    for m, t in pairs(tags) do if not seen[m] then t.gui:Destroy() tags[m] = nil end end
    where = table.concat(lines, "\n")
  end
  win = UI.window({ name = "BCAttack", title = "Advance Attack", order = 60, x = 0.7, y = 0.05, w = 460, h = 650, conns = conns, current = current,
    keyFile = "bc_key_attack.txt", blocked = { PageDown = true, PageUp = true },
    tabs = { { "attack", "Attack" }, { "plan", "Plan" }, { "jets", "Jets" }, { "auto", "Auto" }, { "weapons", "Weapons" } },
    sub = function()
      if running then return st.mode == "units" and (st.unitLoop and "Attacking units non-stop" or "Attacking units") or "Attack is running" end
      if st.mode == "units" then return ("%d enemy units found"):format(#st.units) .. ((st.unitAway or 0) > 0 and (", checking %d"):format(st.unitAway) or "") .. (st.unitScan and (", still looking (%d%%)"):format(st.unitScan * 100) or "") end
      local name
      for _, e in ipairs(st.list) do if e.uid == st.enemyUid then name = e.country or e.who end end
      return st.scanning and "Loading the enemy city..." or st.target and ((st.enemyUid == nil or st.warActive(st.enemyUid)) and "Ready to attack " or "Target: ") .. (name or ("%.0f, %.0f"):format(st.target.X, st.target.Z)) or "No target yet"
    end,
    closed = function() clearTags() if st.stopAll then st.stopAll() end end,
    tick = function()
      st.list = enemies()
      markCyber()
      if G.BC_WANT_ENEMY and not running and not st.scanning then   -- chosen in Intel
        local uid = G.BC_WANT_ENEMY
        G.BC_WANT_ENEMY, st.mode = nil, "city"
        chooseEnemy(uid)
      end
      st.unitsShown = win.visible and win.tab == "attack" and st.mode == "units"
      st.wantTargets = win.visible and win.tab == "attack" and st.mode == "city"
      if st.armed and not running and not st.scanning and st.mode == "city" and st.enemyUid and st.warsMode() then
        local w = st.warWith(st.enemyUid)
        if w and w.state == "Active" then st.armed = false onFire() end
      end
      if st.weaponDirty then st.weaponDirty = false saveWeapons() end
      if st.unitDirty then st.unitDirty = false st.saveUnitWeapons() end
      if st.aimDirty then st.aimDirty = false pcall(writefile, K.AIM_FILE, st.aimMode or "auto") end
      if st.shipDirty then st.shipDirty = false pcall(writefile, K.SHIP_FILE, (st.antiShip and "1 " or "0 ") .. st.shipRange) end
      if st.surrenderDirty then st.surrenderDirty = false pcall(writefile, K.SURRENDER_FILE, (st.surrender and "1 " or "0 ") .. st.surrenderGap) end
      if G.BC_MISSILE_FX == nil then G.BC_MISSILE_FX = st.fxMode elseif G.BC_MISSILE_FX ~= st.fxMode then st.fxMode, st.smokeDirty = G.BC_MISSILE_FX, true end   -- chosen in Settings > Comfort
      if st.smokeDirty then
        st.smokeDirty = false
        pcall(writefile, K.SMOKE_FILE, st.fxMode)
        if st.fxMode ~= "nyala" then killAllFx() end
      end
    end })

  local city = function() return st.mode == "city" end
  local units = function() return st.mode == "units" end
  local function toUnits() if not running then st.mode = "units" end end
  local function toCity() if not running then st.mode = "city" end end
  local p = win.page("attack")
  p:choice({ options = { { "city", "Enemy city" }, { "units", "Units in the middle" } }, get = function() return st.mode end, pick = function(k) if not running then st.mode = k end end })
  local s = p:section("Enemy", { when = city, go = toCity, help = function() return (st.listOpen or not st.sel) and "Click a country. Its city loads by itself." or nil end })
  s:list({ empty = "No other country yet", emptyHelp = "Allies are not listed", items = function()
    local rows = {}
    for _, e in ipairs(st.list) do
      if st.listOpen or not st.sel or e.uid == st.sel then
        local one = not st.listOpen and e.uid == st.sel
        local side, color = e.pvp and "PVP on" or "PVP off", e.pvp and "bad" or "meta"
        local t = st.warTargets[e.uid]
        if st.warsMode() then
          local w = st.warWith(e.uid)
          if e.pvp then side = "At war"
          elseif w then side, color = w.state == "Paused" and "War paused" or "War in " .. clock(st.warLeft(w)), "bad"
          else side = t and t.ok ~= true and "Protected" or "Peace" end
        end
        rows[#rows + 1] = { title = e.country or e.who, sub = (e.country and e.who or "") .. (t and t.level and (e.country and ", " or "") .. "level " .. t.level or ""), side = side, sideColor = color,
          button = one and "Change" or nil, onButton = function() st.listOpen = true end, click = function() if not one then chooseEnemy(e.uid) end end }
      end
    end
    return rows
  end })
  s:action({ label = "City targets", help = function() return st.scanning and "Loading..." or st.targets and #st.targets .. " buildings found" or "Not loaded" end,
    when = function() return st.sel ~= nil and not st.listOpen end, text = function() return st.scanning and "Loading" or "Reload" end,
    click = function() chooseEnemy(st.sel) end })

  -- war with the chosen country
  local GOALS = {
    { "Tribute", "Tribute", "200 war score with a lead of 60. They pay 15% of their money." },
    { "Humiliation", "Humiliation", "300 war score. Their citizens lose 10 happiness." },
    { "Territory", "Territory", "Take 80 pieces of their front-line land and keep it." },
    { "TotalWar", "Total war", "Destroy 40% of their buildings. They pay 30%." },
    { "NavalSupremacy", "Naval", "Sink 6 of their ships. They pay 20%." },
    { "ZoneBlitz", "Zone blitz", "Take 3 capture zones from them. They pay 20%." },
    { "Attrition", "Attrition", "Hold out for 45 minutes. They pay 25%." },
  }
  local TIERS = { "Drones, cruise missiles, SRBM and cluster", "Also MRBM and hypersonic", "Everything, ICBM too" }
  local function war() return st.enemyUid and st.warWith(st.enemyUid) end
  local warOn = function() return city() and st.warsMode() and st.enemyUid ~= nil and not st.listOpen end
  local goals = {}
  for i, g in ipairs(GOALS) do goals[i] = { g[1], g[2] } end
  s = p:section("War", { when = warOn, help = function()
    if war() then return nil end
    local t = st.warTargets[st.enemyUid]
    if t and t.ok ~= true then return "Not possible now: " .. tostring(t.reason or "the game does not allow it") end
    return "You can only hit a city during a war. Fighting starts 4 minutes after you declare."
  end })
  s:value({ label = "Status", get = function()
    local w = war()
    if not w then return "Peace" end
    return w.state == "Active" and "Fighting" or w.state == "Paused" and "Paused" or "Starts in " .. clock(st.warLeft(w))
  end })
  s:value({ label = "Score", when = function() local w = war() return w ~= nil and type(w.score) == "table" and w.state ~= "Mobilising" end, get = function()
    local w = war()
    return ("%d : %d"):format(tonumber(w.score[w.side]) or 0, tonumber(w.score[w.side == "attacker" and "defender" or "attacker"]) or 0)
  end })
  s:note({ when = function() return war() ~= nil end, text = function()
    local tier = tonumber((war() or {}).tier) or 1
    return ("Weapon level %d of 3: %s. The plan skips weapons that are still locked."):format(tier, TIERS[tier] or TIERS[1])
  end })
  s:choice({ label = "What do you fight for?", cols = 3, options = goals, when = function() local t = st.warTargets[st.enemyUid] return war() == nil and not (t and t.ok ~= true) end,
    get = function() return st.objective or "Tribute" end, pick = function(k) st.objective = k end,
    help = function() for _, g in ipairs(GOALS) do if g[1] == (st.objective or "Tribute") then return g[3] end end end })
  s:note({ color = "bad", text = function() return st.warMsg or "" end })

  -- units on the island
  local dots, map, caption = {}, nil, nil
  local function picked(uid) return st.unitPick[tostring(uid)] == true end
  p:custom({ when = units, go = toUnits, height = function() return 150 end, build = function(root)
    map = UI.box(root, "panel", 8)
    map.ClipsDescendants = true
    caption = UI.label(map, 13, "soft")
  end, draw = function(_, w, h)
    UI.place(map, 0, 0, w, h)
    UI.place(caption, 8, h - 20, w - 16, 16)
    UI.put(caption, "Text", #st.units == 0 and (st.unitScan and "Looking..." or "No enemy units found") or "Red: target    Grey: not chosen    White: friends")
    local kx, kz = (w - 24) / (K.MID.x1 - K.MID.x0), (h - 36) / (K.MID.z1 - K.MID.z0)
    local all = {}
    for i, u in ipairs(st.units) do if i <= 150 then all[#all + 1] = { u.pos, picked(u.uid) and "enemy" or "free" } end end
    for i, o in ipairs(st.unitOwn or {}) do if i <= 50 then all[#all + 1] = { o, "text" } end end
    for i = 1, math.max(#all, #dots) do
      local a, d = all[i], dots[i]
      if not d then d = UI.box(map, "free", 3) dots[i] = d end
      UI.put(d, "Visible", a ~= nil)
      if a then
        UI.place(d, math.floor(12 + (math.clamp(a[1].X, K.MID.x0, K.MID.x1) - K.MID.x0) * kx) - 3, math.floor(8 + (math.clamp(a[1].Z, K.MID.z0, K.MID.z1) - K.MID.z0) * kz) - 3, 6, 6)
        UI.paint(d, "BackgroundColor3", a[2])
      end
    end
  end })
  s = p:section("Whose units", { find = "units in the middle tengah pasukan", when = units, go = toUnits, help = "Troops and vehicles on the main island. You do not need to declare war. Allies are never listed." })
  s:list({ empty = "No enemy units found", emptyHelp = function() return st.unitScan and "Still looking" or "Press Search again to look over the whole island" end, items = function()
    local rows = {}
    for _, o in ipairs(st.unitOwners) do
      local parts = {}
      if o.squads > 0 then parts[#parts + 1] = o.squads .. (o.squads == 1 and " squad" or " squads") end
      if o.vehicles > 0 then parts[#parts + 1] = o.vehicles .. (o.vehicles == 1 and " vehicle" or " vehicles") end
      rows[#rows + 1] = { title = o.name, sub = o.who, side = table.concat(parts, ", "), dot = picked(o.uid) and "enemy" or "free", check = picked(o.uid),
        click = function() local k = tostring(o.uid) st.unitPick[k] = not st.unitPick[k] or nil end }
    end
    return rows
  end })
  s:buttons({ { text = function() return next(st.unitPick) and "Clear" or "Choose everyone" end, click = function()
    if next(st.unitPick) then st.unitPick = {} else for _, o in ipairs(st.unitOwners) do st.unitPick[tostring(o.uid)] = true end end
  end }, { text = function() return st.unitScan and "Searching..." or "Search again" end, kind = function() return st.unitScan and "off" or "plain" end, click = function() if not running then st.sweepUnits() end end } })
  s:toggle({ label = "See the middle from here", help = "Loads the units there without the missile camera. Turn it off if your own city starts to disappear", get = function() return G.BC_MIDVIEW == true end, click = function() G.BC_MIDVIEW = not G.BC_MIDVIEW end })
  s = p:section("Weapons to use", { when = units, go = toUnits, help = "Only the ticked ones fire. Missiles arrive sooner, drones are cheaper." })
  s:list({ items = function()
    local rows = {}
    for _, w in ipairs(st.unitTypes) do
      local c = st.unitReady[w.key] or { 0, 0 }
      if c[2] > 0 or st.unitWeapon[w.key] then
        local tier = st.tierOf(w.templates[1])
        rows[#rows + 1] = { title = w.name, sub = (c[2] == 0 and "You have none" or ("%d ready of %d"):format(c[1], c[2])) .. (tier > 1 and st.warsMode() and ". The game may ask for a war first" or ""),
          side = w.drone and "Drone" or "Missile", dim = c[2] == 0, check = st.unitWeapon[w.key] == true, click = function() st.unitWeapon[w.key] = not st.unitWeapon[w.key] or nil st.unitDirty = true end }
      end
    end
    return rows
  end })
  s = p:section("How to attack", { when = units, go = toUnits })
  s:toggle({ label = "Keep attacking", find = "loop nonstop terus", help = function() return st.unitLoop and "Fires again and again until you press Stop" or "Off: the button attacks one time" end,
    get = function() return st.unitLoop end, click = function() st.unitLoop = not st.unitLoop end })
  s:field({ label = "Wait between attacks", help = "Seconds. Short means more hits on the same unit", width = 70, when = function() return st.unitLoop end, get = function() return st.unitWait end, set = function(t)
    local n = tonumber(t)
    if n and n >= 3 then st.unitWait = math.floor(n) end
    return st.unitWait
  end })
  s:choice({ label = "Shots at each unit", options = { { 1, "1" }, { 2, "2" }, { 3, "3" }, { 5, "5" } }, get = function() return st.unitPer end, pick = function(k) st.unitPer = k end })
  s:toggle({ label = "Skip moving units", help = "Missiles fly to a spot and need about a minute, a moving unit is gone by then", get = function() return st.unitSkipMoving end, click = function() st.unitSkipMoving = not st.unitSkipMoving end })
  s:note({ color = "text", text = function() return st.unitResult or "" end })
  s:note({ text = function()
    local n = 0
    for _, u in ipairs(st.units) do if u.close and picked(u.uid) then n += 1 end end
    local m = 0
    for _, u in ipairs(st.units) do if u.moving and not u.close and st.unitSkipMoving and picked(u.uid) then m += 1 end end
    local text = m == 1 and "1 unit is moving, so it is skipped." or m > 1 and m .. " units are moving, so they are skipped." or ""
    if n == 0 then return text end
    return (text ~= "" and text .. "\n" or "") .. (n == 1 and "1 unit is too close to friendly troops, so it is left alone." or n .. " units are too close to friendly troops, so they are left alone.")
  end })

  s = p:section("What to hit first", { when = city, go = toCity })
  local opts = {}
  for i, a in ipairs(AIM) do opts[i] = { a[1], a[2] } end
  s:choice({ options = opts, cols = 2, get = function() return st.aimMode or "auto" end, pick = function(k) st.aimMode, st.aimDirty = k, true end,
    help = function() for _, a in ipairs(AIM) do if a[1] == (st.aimMode or "auto") then return a[3] end end end })
  s:toggle({ label = "Focus the first 2 waves", find = "spam fokus warehouse gudang", when = function() return st.FOCUS[st.aimMode or "auto"] == true end,
    help = "A wave is the whole plan once. Waves 1 and 2 hit only these and a Wasp that stands still",
    get = function() return st.focus end, click = function() st.focus = not st.focus pcall(writefile, "bc_attack_focus.txt", st.focus and "1" or "0") end })
  s:action({ label = "Hit one spot instead", help = function() return st.picking and "Click the map or the world now" or "Aim everything at a point you click" end,
    text = function() return st.picking and "Cancel" or "Pick spot" end, click = function()
      if running then return end
      st.picking = not st.picking
      st.status = st.picking and "Click the target on the map or in the world." or "Picking cancelled."
    end })
  p:section("Activity", { when = function() return #st.log > 0 end }):note({ code = true, color = "soft", text = function() return table.concat(st.log, "\n") end, max = 220 })

  p = win.page("plan")
  s = p:section("Attack plan", { help = "All lines from top to bottom are one wave." })
  s:field({ label = "Lines", lines = 9, get = function() return st.planText end, set = function(t) st.planText = t pcall(writefile, K.PLAN_FILE, t) end,
    help = "Example: 99 shahed136   or   semua mrbm + semua srbm" })
  s:note({ size = 13, color = "meta", text = "Words you can use: shahed136, shahed236, karrar, srbm, mrbm, heavymrbm, glcm, cluster, hyper, icbm. \"semua\" = all of them, \"sisa\" = what was left over from the line before." })
  s = p:section("Timing")
  s:field({ label = "Pause between lines", help = "In seconds", width = 80, get = function() return st.gapText end, set = function(t)
    if not tonumber(t) then return st.gapText end
    st.gapText = t
  end })
  s:toggle({ label = "Repeat the plan", help = "Wave after wave until you stop. Off: only one wave", get = function() return st.loop end, click = function() st.loop = not st.loop end })
  s:toggle({ label = "Spread the hits", help = ("At most %d missiles per building, then the next one"):format(K.MARK_MAX), get = function() return st.markOn end, click = function() st.markOn = not st.markOn end })

  p = win.page("jets")
  local J = st.jets
  s = p:section("Attack on a city", { find = "jet pesawat f-16 harm glide amraam awacs e-7 air to air send my jets" })
  s:toggle({ label = "Jets join the attack", help = function() return J.on and J.status ~= "" and J.status or "HARM on radar, then bombs, then air to air" end, get = function() return J.on end, click = function() J.on = not J.on J.save() end })
  s:field({ label = "Go in after wave", help = "1 wave = the whole plan. 0 = at once", width = 70, when = function() return J.on end, get = function() return J.after end, set = function(t)
    J.after = math.clamp(math.floor(tonumber(t) or 2), 0, 20)
    J.save()
    return J.after
  end })
  s:toggle({ label = "Take off early", help = "They wait over your city for that wave", when = function() return J.on end, get = function() return J.early end, click = function() J.early = not J.early J.save() end })
  s:toggle({ label = "AWACS behind them", help = function() return (J.count.eyes or 0) > 0 and "AMRAAM reaches 1,080 studs, not 900" or "You have no E-7 on an apron" end, when = function() return J.on end, get = function() return J.awacs end, click = function() J.awacs = not J.awacs J.save() end })
  s:note({ when = function() return J.on and J.after > 0 and not st.loop and st.wavesDone ~= nil end, color = "bad", text = "Switch on Repeat the plan (Plan tab), or the attack ends after wave 1." })
  s = p:section("Intercept", { find = "intercept jet pertahanan udara amraam cegat pesawat musuh centang" })
  s:toggle({ label = "Intercept enemy aircraft", help = function() return J.cap and J.capStatus ~= "" and J.capStatus or "Keeps enemy helis and jets away from the main island" end, get = function() return J.cap end, click = function() J.cap = not J.cap J.saveCap() end })
  s:choice({ label = "Whose aircraft", options = { { "all", "Everyone" }, { "some", "Only ticked" } }, when = function() return J.cap end, get = function() return J.capAll and "all" or "some" end, pick = function(k) J.capAll = k == "all" J.saveCap() end })
  s:choice({ label = "Where", options = { { "mid", "Main island" }, { "city", "My city" }, { "map", "Whole map" } }, when = function() return J.cap end, get = function() return J.capWhere end, pick = function(k) J.capWhere = k J.saveCap() end })
  s:toggle({ label = "AWACS with them", help = function() return (J.count.eyes or 0) > 0 and "Stays behind them, falls back when it gets dangerous" or "You have no E-7 on an apron" end, when = function() return J.cap and not J.on end, get = function() return J.awacs end, click = function() J.awacs = not J.awacs J.save() end })
  s:field({ label = "Jets on patrol", follow = true, help = "The others wait on the ground", width = 70, when = function() return J.cap end, get = function() return J.capN end, set = function(t)
    J.capN = math.clamp(math.floor(tonumber(t) or 4), 1, 40)
    J.saveCap()
    return J.capN
  end })
  s = p:section("Shoot down", { when = function() return J.cap and not J.capAll end })
  s:list({ empty = "Nobody to choose", emptyHelp = "Allies are never listed", items = function()
    local rows = {}
    for _, o in ipairs(J.capList) do
      rows[#rows + 1] = { title = o.name, sub = o.who .. (o.war and ", at war" or ", no war"), side = o.up > 0 and o.up .. " in the air" or "", check = J.capWho[o.uid] == true,
        click = function() J.capWho[o.uid] = not J.capWho[o.uid] or nil J.saveCap() end }
    end
    return rows
  end })
  s = p:section("Right now", { when = function() return (J.count.jets or 0) > 0 end })
  s:value({ label = "Armed jets", help = function() return ("%d in the air, %d loading"):format(J.count.up, J.count.loading) end, get = function() return J.count.jets end })
  s:value({ label = "Weapons left", help = function() return ("%d HARM, %d bombs, %d AMRAAM"):format(J.count.harm, J.count.glide, J.count.amraam) end, get = function() return J.count.harm + J.count.glide + J.count.amraam end })
  s:value({ label = "Enemy aircraft", help = function() return J.count.radars and J.count.radars .. " enemy radars left" or "In the air now" end, get = function() return J.count.foes end })

  p = win.page("auto")
  local R = st.recall
  s = p:section("Recall", { find = "recall all pulang semua home return jet ship troops", help = function() return R.status ~= "" and R.status or "Sends everything home and stops Capture, the jet patrol and the City plan. Troops in captured zones leave too" end })
  for _, k in ipairs({ { "air", "Jets, planes and helicopters" }, { "ships", "Ships" }, { "ground", "Vehicles" }, { "squads", "Troops" } }) do
    s:toggle({ label = k[2], get = function() return R[k[1]] end, click = function() if not R.on then R[k[1]] = not R[k[1]] end end })
  end
  local function sure() return R.armed ~= nil and os.clock() - R.armed < 8 end
  s:buttons({ { text = function() return R.on and "Stop recalling" or sure() and "Sure? Press again" or "Recall all" end, kind = function() return (R.on or sure()) and "danger" or "primary" end, click = function()
    if R.on then R.on = false elseif sure() then R.armed, R.want = nil, true else R.armed = os.clock() end   -- troops give up their zones: second click
  end } })
  local Y = st.cyber
  s = p:section("Cyber", { find = "cyber hack retas radar air defense lag break in evict", help = "Needs a Cyber Command." })
  s:toggle({ label = "Slow their air defence", help = function() return Y.attack and Y.status ~= "" and Y.status or "While most of your missiles land. About $14,000" end, get = function() return Y.attack end, click = function() Y.attack = not Y.attack Y.save() end })
  s:toggle({ label = "Defend my network", help = function() return Y.defend and Y.guard ~= "" and Y.guard or "Throws intruders out and strikes back" end, get = function() return Y.defend end, click = function() Y.defend = not Y.defend Y.save() end })
  s:toggle({ label = "Show my Cyber buildings", find = "esp cyber posisi lokasi", help = function() return st.cyber.mark and where ~= "" and where or "Labels you can see through walls" end, get = function() return st.cyber.mark == true end, click = function() st.cyber.mark = not st.cyber.mark end })
  s = p:section("Defence")
  s:toggle({ label = "No missiles from the base", find = "tournament turnamen base missiles launcher", help = function() return G.BC_NO_BASE and "On: only ships and aircraft fire, also when striking back" or "For tournaments: only ships and aircraft may fire" end,
    get = function() return G.BC_NO_BASE == true end, click = function() G.BC_NO_BASE = not G.BC_NO_BASE pcall(writefile, "bc_no_base.txt", G.BC_NO_BASE and "1" or "0") end })
  s:toggle({ label = "Strike back", help = function() return st.replyUid and "Answering an attack now" or "Attack the first player who fires at you, with your plan" end,
    get = function() return st.autoReply end, click = function() st.autoReply = not st.autoReply st.replyUid, st.replyPending = nil, nil end })
  s:toggle({ label = "Repair buildings", help = function() return st.repairMsg ~= "" and st.repairMsg or "During a war: repairs everything that was hit, every 10 seconds" end,
    get = function() return st.repair end, click = function() st.repair = not st.repair end })
  s:toggle({ label = "Sink enemy ships", help = "Fires anti-ship missiles at ships in range", get = function() return st.antiShip end,
    click = function() st.antiShip, st.shipDirty = not st.antiShip, true end })
  s:field({ label = "Ship range", help = "In studs, from your launchers", width = 90, when = function() return st.antiShip == true end, get = function() return st.shipRange end, set = function(t)
    local r = tonumber(t)
    if not r or r < 100 then return st.shipRange end
    st.shipRange, st.shipDirty = math.floor(r), true
    return st.shipRange
  end })
  s = p:section("During an attack")
  s:choice({ label = "Your warships", options = { { "off", "Stay out" }, { "cadangan", "Reserve" }, { "ikut", "Attack too" } },
    get = function() return st.navyMode or "cadangan" end, pick = function(k) st.navyMode = k end })
  s:toggle({ label = "Hold the camera on the enemy", help = "Keeps the city loaded while missiles fly", get = function() return st.camLock end, click = function()
    st.camLock = not st.camLock
    if not st.camLock and st.releaseCam then pcall(st.releaseCam) end
  end })
  s = p:section("War")
  s:toggle({ label = "Surrender when losing", help = function() return st.surrenderMsg ~= "" and st.surrenderMsg or "Ends the war when the enemy leads by too much" end,
    get = function() return st.surrender end, click = function() st.surrender, st.surrenderDirty, st.surrenderSent = not st.surrender, true, {} end })
  s:field({ label = "Enemy lead", help = "In war points", width = 90, when = function() return st.surrender == true end, get = function() return st.surrenderGap end, set = function(t)
    local g = tonumber(t)
    if not g or g < 1 then return st.surrenderGap end
    st.surrenderGap, st.surrenderDirty = math.floor(g), true
    return st.surrenderGap
  end })

  p = win.page("weapons")
  local TITLES = { Rudal = "Missiles", Drone = "Drones", Kapal = "Warships", ["Anti kapal"] = "Anti-ship", Pesawat = "Aircraft" }
  local NAMES = { ["n:kapal"] = "Ship missiles (SLBM, CPS)", ["a:JDAM"] = "JDAM (flies over the enemy)" }
  for i, g in ipairs(WEAPON_GROUPS) do
    s = p:section(TITLES[g[1]] or g[1], { help = i == 1 and "Only the weapons switched on take part." or nil })
    for _, o in ipairs(g[2]) do
      local key = o[1]
      s:toggle({ label = NAMES[key] or o[2], help = function()
          local tier = st.tierOf((o[3] or { key })[1])
          return ("%d available"):format(countWeapons()[key] or 0) .. (tier > 1 and st.warsMode() and ", opens at war level " .. tier or "")
        end,
        get = function() return weaponOn(key) end, click = function() weaponOff[key] = not weaponOff[key] or nil st.weaponDirty = true end })
    end
  end

  win.footer:note({ max = 70, text = function() return st.status .. (st.serverMsg ~= "" and "\nGame: " .. st.serverMsg or "") end })
  win.footer:buttons({ { text = function() local _, t = mainStep() return t end, kind = function() local _, _, k = mainStep() return k end, click = onMain } }, { big = true })
end
local gui = win.gui

-- ===== BALAS OTOMATIS =====
-- MissileFlight dikirim server ke semua pemain (kadang dalam "VisualBatch"): ownerUserId = penembak, to = titik sasaran.
-- serangan ke kita = sasaran di plot ATAU sampai 250 stud di luarnya (dock, pelabuhan, laut depan; 3 Des malam
-- 36 Hypersonic jatuh 60-90 stud di luar tepi plot dan tidak dibalas), atau dekat kapal sendiri
local function hitsMyPlot(pos)
  local p = ownPlot()
  if p then
    local l = p.CFrame:PointToObjectSpace(pos)
    if math.abs(l.X) <= p.Size.X / 2 + 250 and math.abs(l.Z) <= p.Size.Z / 2 + 250 then return true end
  end
  local ships = workspace:FindFirstChild("Ships")
  for _, sh in ipairs(ships and ships:GetChildren() or {}) do
    if sh:GetAttribute("OwnerUserId") == lp.UserId then
      local ok, cf = pcall(sh.GetPivot, sh)
      if ok and (Vector2.new(cf.Position.X, cf.Position.Z) - Vector2.new(pos.X, pos.Z)).Magnitude <= 120 then return true end
    end
  end
  return false
end
local function onFlight(fl)
  if not (st.autoReply and current() and type(fl) == "table" and typeof(fl.to) == "Vector3") then return end
  local uid = tonumber(fl.ownerUserId)
  if not uid or uid == lp.UserId or st.replyUid then return end
  local allies = "," .. tostring(lp:GetAttribute("AlliedUserIds") or "") .. "," .. tostring(lp:GetAttribute("CoopLinks") or "") .. ","
  if allies:find("," .. uid .. ",", 1, true) or not hitsMyPlot(fl.to) then return end
  st.replyUid, st.replyPending = uid, true      -- yang PERTAMA menyerang; berikutnya diabaikan sampai balasan selesai
end
-- peluncuran milik sendiri: dipakai antrean volley (tunggu semua isi kiriman benar-benar keluar)
local function onOwnLaunch(fl)
  if type(fl) ~= "table" or typeof(fl.launcher) ~= "Instance" then return end
  local uid = tonumber(fl.ownerUserId) or fl.launcher:GetAttribute("PlacementOwnerUserId")
  if uid ~= lp.UserId then return end
  st.launched[fl.launcher] = (st.launched[fl.launcher] or 0) + 1
end
table.insert(conns, MissileRemotes:WaitForChild("MissileFlight").OnClientEvent:Connect(function(first, ...)
  if first == "VisualBatch" then
    for _, item in ipairs((...) or {}) do
      for _, fl in ipairs(type(item) == "table" and item or {}) do pcall(onOwnLaunch, fl) end
      pcall(onFlight, item[1])
    end
  else
    pcall(onOwnLaunch, first)
    pcall(onFlight, first)
  end
end))
task.spawn(function()
  while current() do
    if st.replyPending then
      st.replyPending = false
      local uid = st.replyUid
      local p = Players:GetPlayerByUserId(uid)
      local who = p and (tostring(p:GetAttribute("CountryName") or "") ~= "" and (p:GetAttribute("CountryName") .. " - " .. p.DisplayName) or p.DisplayName) or tostring(uid)
      note("DISERANG oleh " .. who .. ": muat kota lalu balas")
      pcall(function() game:GetService("StarterGui"):SetCore("SendNotification", { Title = "Diserang!", Text = who .. " menyerang. Membalas...", Duration = 8 }) end)
      if running then running = false end
      while current() and (running or st.runBusy or st.scanning) do task.wait(0.2) end
      loadEnemy(uid)
      task.wait(0.5)
      while current() and st.scanning do task.wait(0.3) end
      local waves = st.planText and parsePlan(st.planText)
      st.mode = "city"
      if not st.warActive(uid) then
        st.status = "Strike back: no active war with that player."
      elseif current() and st.autoReply and waves and st.target and st.enemyUid == uid then
        running, st.serverMsg, st.runBusy = true, "", true
        local ok, err = pcall(runPlan, waves, math.max(0, tonumber(st.gapText) or K.DEFAULT_GAP))
        running, st.runBusy = false, false
        if not ok then st.status = "Error: " .. tostring(err) note("ERROR balas: " .. tostring(err)) end
      elseif not waves then
        st.status = "Strike back: the plan has a mistake."
      end
      st.replyUid = nil      -- siap membalas serangan berikutnya
    end
    task.wait(0.3)
  end
end)
-- keybind: Alt (bisa diganti di judul panel) = buka/tutup panel, PageDown = SERANG / BERHENTI, PageUp = ganti ke musuh berikutnya
table.insert(conns, UIS.InputBegan:Connect(function(input, processed)
  if processed or not current() then return end
  local k = input.KeyCode
  if k == K.KEY_FIRE then
    onFire()
  elseif k == K.KEY_NEXT_ENEMY and not running and not st.scanning then
    pickEnemy(1)
  end
end))
local function stop()
  if st.releaseCam then pcall(st.releaseCam) end
  alive, running = false, false
  for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
  pcall(function() gui:Destroy() end)
end
st.stopAll = stop
G.BC_ATTACK = { stop = stop, show = function() win.visible = not win.visible end, shown = function() return win.visible end }
win.run()

end
function group.start.capture()
local UI = { at = group.ui("capture") }
-- Build and Conquer: AUTO CAPTURE OSPREY. INTERNAL (Potassium). Panel: 1 pasukan, 2 zona, 3 MULAI / STOP.
-- Tiap helipad darat: spawn Osprey dari stok -> naikkan 2 unit dari Barracks (jenis dipilih per helipad) -> terbang ke
-- zona yang dicentang -> pasukan turun, Defend, menyebar (tambang / ladang minyak: berkeliling lingkaran) -> Osprey pulang -> ulang sampai semua milikmu.
-- Oil rig tidak ikut (hanya kapal yang bisa). Zona jauh dimuat sendiri. Log: bc_osprey_log.txt.
if game.GameId ~= 10757247806 and game.PlaceId ~= 128932993700586 then return end
local G = (getgenv and getgenv()) or _G
G.BC_RELOAD = G.BC_RELOAD or {}
G.BC_RELOAD["war.lua"] = true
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
local C = { pads = {}, zones = {}, helis = {}, strike = false, tries = 2, smart = true }   -- helis[zoneKey] = how many Ospreys drop there (nil = automatic)
pcall(function()
  local d = Http:JSONDecode(readfile(CHOICE_FILE))
  if type(d) == "table" then
    if type(d.pads) == "table" then C.pads = d.pads end
    if type(d.zones) == "table" then C.zones = d.zones end
    if type(d.helis) == "table" then C.helis = d.helis end
    C.smart = d.smart ~= false
    C.strike, C.tries = d.strike == true, math.clamp(math.floor(tonumber(d.tries) or 2), 1, 10)
    for k, off in pairs(type(d.skip) == "table" and d.skip or {}) do if off == false then C.zones[k] = true end end   -- older file
  end
end)
local function ticked(key) return C.zones[key] == true end
local MAX_HELIS = 12
local function helisFor(key) local n = tonumber(C.helis[key]) return n and math.clamp(math.floor(n), 1, MAX_HELIS) or nil end

-- ===== panel: 1 pick troops, 2 pick zones, 3 start / stop. Built before any game module is required; only the panel
-- thread touches it (Potassium: a thread that called game modules may not touch GUI). Worker writes S, buttons write C, V. =====
local conns = {}
local GUI_PARENT = (gethui and gethui()) or game:GetService("CoreGui")
for _, old in ipairs(GUI_PARENT:GetChildren()) do if old.Name == "BCOsprey" then old:Destroy() end end
local UI = UI.at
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
  local function owned(z) return z.mine and "mine" or z.ally and "ally" or z.enemy and "enemy" or "free" end
  local OWNER_COLOR = { mine = "mine", ally = "ally", enemy = "enemy", free = "free" }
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
    for _, p in ipairs(S.pads) do if not p.plane or p.first then
      seen[p.key] = true
      local m = marks[p.key]
      if not m or m.Adornee ~= p.model then
        if m then m:Destroy() end
        m = Instance.new("BillboardGui")
        m.Name, m.Adornee, m.AlwaysOnTop, m.Size = "BCOsprey", p.model, true, UDim2.fromOffset(110, 26)
        m.StudsOffsetWorldSpace = Vector3.new(0, 12, 0)
        local t = Instance.new("TextLabel")
        t.Size, t.BackgroundTransparency, t.Font, t.TextSize = UDim2.fromScale(1, 1), 1, Enum.Font.GothamBold, 16
        t.TextColor3, t.TextStrokeTransparency, t.Text = Color3.new(1, 1, 1), 0.2, p.plane and p.title:match("^[^,]+") or p.title
        t.Parent = m
        m.Parent = GUI_PARENT
        marks[p.key] = m
      end
      m.Enabled = win.visible
    end end
    for k, m in pairs(marks) do if not seen[k] then m:Destroy() marks[k] = nil end end
  end
  win = UI.window({ name = "BCOsprey", title = "Osprey Capture", order = 58, x = 0.01, y = 0.06, w = 460, h = 700, conns = conns, current = current, keyFile = "bc_key_osprey.txt",
    sub = function() return S.line end,
    tabs = { { "troops", function() return ("Troops (%d of %d)"):format((counts()), #S.pads) end }, { "zones", function() local _, z = counts() return ("Zones (%d)"):format(z) end }, { "helis", "Helis" } },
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
    local helis, planes = 0, 0
    for _, pad in ipairs(S.pads) do if pad.plane then planes += 1 else helis += 1 end end
    if helis > 1 then rows[1] = { title = "All helipads", sub = "The same troops everywhere", side = "Choose", click = function() V.pick = "*" end } end
    if planes > 1 then rows[#rows + 1] = { title = "All transport planes", sub = "C-130J and A400M", side = "Choose", click = function() V.pick = "*plane" end } end
    local hidden = 0
    for _, pad in ipairs(S.pads) do if C.pads[pad.key] == "off" and not V.unused then hidden += 1 else
      local id = C.pads[pad.key]
      local name, count = squadName(id)
      local used = id ~= nil and id ~= "off"
      rows[#rows + 1] = { title = pad.title, dim = not used, side = used and (pad.plane and (pad.kind == "C130J" and 3 or 4) or 2) .. " x " .. name or (id and "Not used" or "Choose troops"),
        sub = not used and (id and "Skipped" or "No troops chosen") or ((V.run or pad.busy) and pad.note or ("Ready, %d in Barracks"):format(count)), click = function() V.pick = pad.key end }
    end end
    if hidden > 0 or V.unused then rows[#rows + 1] = { title = "Not used", sub = V.unused and "All places are shown" or hidden .. (hidden == 1 and " place" or " places"), side = V.unused and "Hide" or "Show", dim = true, click = function() V.unused = not V.unused end } end
    return rows
  end })
  s = p:section(function()
    for _, pad in ipairs(S.pads) do if pad.key == V.pick then return "Troops for " .. pad.title:sub(1, 1):lower() .. pad.title:sub(2) end end
    return V.pick == "*plane" and "Troops for all transport planes" or "Troops for all helipads"
  end, { help = "Osprey 2 units, C-130J 3, A400M 4. Recruited when Barracks is empty.", when = function() return V.pick ~= nil end })
  s:buttons({ { text = "Back", click = function() V.pick = nil end } })
  s:list({ items = function()
    local rows = {}
    local function choose(id) return function()
      if V.pick == "*" or V.pick == "*plane" then for _, pad in ipairs(S.pads) do if (V.pick == "*plane") == (pad.plane == true) then C.pads[pad.key] = id end end elseif V.pick then C.pads[V.pick] = id end
      V.pick, V.dirty = nil, true
    end end
    local now = V.pick and V.pick:sub(1, 1) ~= "*" and C.pads[V.pick] or nil
    for _, q in ipairs(S.squads) do
      rows[#rows + 1] = q.locked and { title = q.name, sub = "Research needed: " .. q.locked, dim = true }
        or { title = q.name, sub = q.count > 0 and q.count .. " in Barracks" or "None ready, recruited when needed", check = now == q.id, click = choose(q.id) }
    end
    rows[#rows + 1] = { title = "Do not use", sub = "Nothing flies from here", check = now == "off", click = choose("off") }
    return rows
  end })

  p = win.page("zones")
  -- the map: zones where they really are, north up. Click a dot to choose the zone; diamonds are your Ospreys
  local dots, planes, owners, map, caption = {}, {}, {}, nil, nil
  local OWNERS = { { "all", "All zones" }, { "mine", "Captured by you", "mine" }, { "ally", "Captured by allies", "ally" }, { "enemy", "Held by others", "enemy" }, { "free", "Not captured", "free" }, { "chosen", "Chosen", "text" } }
  p:custom({ height = function() return 202 end, build = function(root)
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
  p = win.page("helis")
  local function setHelis(z, step)   -- Automatic, 1, 2, ... 12
    local n = math.clamp((helisFor(z.key) or 0) + step, 0, MAX_HELIS)
    C.helis[z.key], V.dirty = n > 0 and n or nil, true
  end
  s = p:section("Helis for each zone", { when = function() local _, n = counts() return n > 0 end,
    help = "2 units in each heli. Planes come on top. They leave and land together." })
  s:list({ items = function()
    local rows = {}
    for _, z in ipairs(S.zones) do if ticked(z.key) then
      local n = helisFor(z.key)
      rows[#rows + 1] = { title = z.label, dot = OWNER_COLOR[owned(z)], side = n and (n == 1 and "1 heli" or n .. " helis") or "Automatic",
        sub = V.run and not z.done and tostring(z.status) or ("%d units there, %d helis coming"):format(z.units or 0, z.coming or 0),
        button = "More", buttonKind = n == MAX_HELIS and "off" or "plain", onButton = function() setHelis(z, 1) end,
        button2 = "Fewer", button2Kind = not n and "off" or "plain", onButton2 = function() setHelis(z, -1) end }
    end end
    return rows
  end })
  s:buttons({ { text = "6 helis each", click = function() for _, z in ipairs(S.zones) do if ticked(z.key) then C.helis[z.key] = 6 end end V.dirty = true end },
    { text = "All automatic", click = function() C.helis = {} V.dirty = true end } })
  s = p:section("Landing", { when = function() local _, n = counts() return n > 0 end })
  s:toggle({ label = "Smart landing", find = "smart landing pojok aman pendaratan darat air stinger avenger", help = "Away from Stingers and Avengers, then advance together",
    get = function() return C.smart end, click = function() C.smart, V.dirty = not C.smart, true end })
  s:toggle({ label = "Clear the zone first", find = "mrbm srbm auto capture tembak", help = function() return C.strike and "One zone at a time" or "Missiles first when enemies are inside" end,
    get = function() return C.strike end, click = function() C.strike, V.dirty = not C.strike, true end })
  s:field({ label = "Look for ships after", help = "Failed drops at an empty zone", width = 70, when = function() return C.strike end, get = function() return C.tries end, set = function(t)
    local n = tonumber(t)
    if n then C.tries, V.dirty = math.clamp(math.floor(n), 1, 10), true end
    return C.tries
  end })
  s:note({ when = function() return C.strike end, text = function() return "1.  Enemies inside: 2 heavy MRBM, again while they kill\n2.  Nothing killed: 5 SRBM, then 20\n3.  Still nothing: 40 SRBM at ships nearby, then all\nTroops leave after 5 minutes without enemies." end })
  local NONE = { casN = 4, casStatus = "", save = function() end }
  local function J() return G.BC_JETS or NONE end   -- the Attack part flies them
  s = p:section("Jets help my troops", { find = "ground air support bantuan udara jet a-10 b-52 gun meriam", when = function() local _, n = counts() return n > 0 and G.BC_JETS ~= nil end })
  s:toggle({ label = "Air support", find = "bantuan udara", help = function() return J().cas and J().casStatus ~= "" and J().casStatus or "Armed jets over your zones while Capture runs" end, get = function() return J().cas end, click = function() J().cas = not J().cas J().save() end })
  s:toggle({ label = "Bomb Stingers and Avengers first", find = "stinger avenger bom jet sead anti air", help = "They shoot your helis down", when = function() return J().cas end, get = function() return J().casAA end, click = function() J().casAA = not J().casAA J().save() end })
  s:field({ label = "Jets over the zones", follow = true, help = "The others wait on the ground", width = 70, when = function() return J().cas end, get = function() return J().casN end, set = function(t)
    J().casN = math.clamp(math.floor(tonumber(t) or 4), 1, 40)
    J().save()
    return J().casN
  end })
  p:section("No zone chosen yet", { help = "Choose zones in the Zones tab first. Then set here how many helis drop at each one.", when = function() local _, n = counts() return n == 0 end })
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
G.BC_OSPREY = { capture = {   -- for the City plan script: start, stop and read Capture from another window
  run = function(on) if on ~= nil then V.run = on == true end return V.run end,
  line = function() return S.line end,
  city = function()   -- ticks City. Returns whether it is known, and how many helipads have troops chosen
    local known, pads = false, 0
    for _, z in ipairs(S.zones) do if z.kind == "City" then known = true if not C.zones[z.key] then C.zones[z.key] = true V.dirty = true end end end
    for _, p in ipairs(S.pads) do local id = C.pads[p.key] if id and id ~= "off" then pads += 1 end end
    return known, pads
  end }, show = function() win.visible = not win.visible end, shown = function() return win.visible end, stop = function()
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
  PLANES = { C130J = 3, A400M = 4 },   -- units they drop by parachute; they need a runway and take off one after the other
  PLANE_FLY = 480, PLANE_HOME = 900, PLANE_ASK = 45, PLANE_QUEUE = 25, GROUND = 20, RUNWAY = 30, RUNWAY_MAX = 180, PLANE_JOIN = 40,   -- s in the air, s until parked again, s before asking again (over the zone; still on its place; at the start of a trip), s the helis wait for planes that are still loading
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
  FIGHT = 4, REAIM = 20, -- enemies in a zone: look every 4 s, give the same attack order again after 20 s
  GATHER = 120,          -- a group leaves with whoever is ready when nobody joined for this long
  STUCK = 35, TURN_BACK = 400,   -- in the air on one spot this long: ask again; one that left alone turns back for its group if it is still this far away
  EDGE = 10,             -- landing at the edge: this far inside the border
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
  if current() then pcall(Base.FireServer, Base, pad.model, action, pad.spot or 1, arg) end   -- a helipad has one spot
end
local function heliOrder(action, h, target)
  pcall(Order.FireServer, Order, { action = action, units = { h }, target = target })
end

-- ===== helipads =====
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
local lastId = {}   -- place on an apron -> id of its plane, also while it is away
local function helipads()
  local list = {}
  for _, m in ipairs(Mine.list("Helipad")) do
    if attr(m, "Destroyed") ~= true then
      local p = posOf(m)
      if p then list[#list + 1] = { model = m, pos = p, key = ("%d,%d"):format(math.floor(p.X + 0.5), math.floor(p.Z + 0.5)) } end
    end
  end
  table.sort(list, function(a, b) if a.pos.X ~= b.pos.X then return a.pos.X < b.pos.X end return a.pos.Z < b.pos.Z end)
  for i, p in ipairs(list) do p.n, p.title, p.tag = i, "Helipad " .. i, "helipad " .. i end
  -- transport planes: only on the two ends of a jet apron, and the place next to it has to be empty as well
  local aprons = {}
  for _, m in ipairs(Mine.list("MilitaryApron")) do
    local p = attr(m, "Destroyed") ~= true and attr(m, "UnderConstruction") ~= true and posOf(m)
    if p then aprons[#aprons + 1] = { m = m, pos = p } end
  end
  table.sort(aprons, function(a, b) if a.pos.X ~= b.pos.X then return a.pos.X < b.pos.X end return a.pos.Z < b.pos.Z end)
  for n, a in ipairs(aprons) do
    local spec = HeliKinds.BaseSpec(a.m)
    local spots, huge = spec and HeliKinds.Decode(attr(a.m, "AirWing"), spec).spots or {}, false
    for i in pairs(spec and spec.hugeSpots or {}) do huge = huge or spots[i] ~= nil end   -- a B-52 needs the whole apron
    local ends = {}
    for spot, beside in pairs(spec and spec.wideSpots or {}) do ends[#ends + 1] = { spot, beside } end
    table.sort(ends, function(x, y) return x[1] < y[1] end)
    for e, w in ipairs(ends) do
      local here = spots[w[1]]
      local key = ("%d,%d#%d"):format(math.floor(a.pos.X + 0.5), math.floor(a.pos.Z + 0.5), w[1])
      if here and K.PLANES[here.kind] or not here and not huge and (lastId[key] or not spots[w[2]]) then
        list[#list + 1] = { model = a.m, pos = a.pos, spot = w[1], plane = true, first = e == 1, kind = here and here.kind, key = key,
          n = #list + 1, title = ("Jet apron %d, end %d"):format(n, e), tag = ("apron %d ujung %d"):format(n, e) }
      end
    end
  end
  return list
end
-- record = what the helipad says is based there (nil = empty), heli = its model (nil = not loaded / away)
local function loaded(pad)   -- far away from your city its buildings are not sent: the same place comes back later as a new model
  if pad.model.Parent ~= nil then return true end
  for _, p in ipairs(S.pads) do if p.key == pad.key and p.model.Parent ~= nil then pad.model = p.model return true end end
  return false
end
local function wing(pad)
  local here = loaded(pad)
  local spec = here and HeliKinds.BaseSpec(pad.model)
  local rec = spec and HeliKinds.Decode(attr(pad.model, "AirWing"), spec).spots[pad.spot or 1] or nil
  if rec then lastId[pad.key] = rec.id end
  if not here and lastId[pad.key] then rec = { id = lastId[pad.key], kind = pad.kind or "MV22B" } end   -- not visible is not lost
  local folder = workspace:FindFirstChild("Helicopters")
  for _, h in ipairs(folder and folder:GetChildren() or {}) do
    if attr(h, "OwnerUserId") == lp.UserId and attr(h, "Destroyed") ~= true then
      local home = h:FindFirstChild("HomeBase")
      if (rec and attr(h, "HeliId") == rec.id) or (here and not pad.plane and home and home.Value == pad.model) or (not rec and lastId[pad.key] ~= nil and attr(h, "HeliId") == lastId[pad.key]) then return rec, h end
    end
  end
  if here and not rec then lastId[pad.key] = nil end
  return rec, nil
end
local function seats(kind) return K.PLANES[kind] or K.SEATS end   -- units it carries
local function weight(pad) return seats(pad.kind) / K.SEATS end   -- in Ospreys: an A400M counts as two
local function aboard(h)
  local n = 0
  for _, p in ipairs({ "CargoSquadId", "Cargo2SquadId", "Cargo3SquadId", "Cargo4SquadId" }) do if attr(h, p) ~= nil then n += 1 end end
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
local memory = {}   -- key -> { name, x, y, z, sx, sz, yaw, state, owner, job }
pcall(function()
  local d = Http:JSONDecode(readfile(K.ZONE_FILE))
  if type(d) ~= "table" then return end
  memory = d
  for _, m in pairs(memory) do   -- places are the same on every server, owners are not
    if m.job ~= game.JobId then m.state, m.owner, m.by = nil, nil, nil end
  end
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
      if not m or m.state ~= state or m.owner ~= owner or m.job ~= game.JobId then changed = true end
      local _, yaw = part.CFrame:ToOrientation()
      memory[key] = { name = part.Name, x = p.X, y = p.Y, z = p.Z, sx = part.Size.X, sz = part.Size.Z, yaw = yaw, state = state, owner = owner, by = attr(part, "CaptureOwnerName"), job = game.JobId }
      live[key] = true
    end
  end
  if changed then pcall(function() writefile(K.ZONE_FILE, Http:JSONEncode(memory)) end) end
end
local function friendly(owner)
  if owner == lp.UserId then return true end
  return owner ~= nil and string.find("," .. tostring(attr(lp, "AlliedUserIds") or "") .. "," .. tostring(attr(lp, "CoopLinks") or "") .. ",", "," .. tostring(owner) .. ",", 1, true) ~= nil
end
local ZONE_KIND = { CaptureZone = "Mine", CaptureZone3 = "City", CaptureZone4 = "Oil", CaptureZone5 = "Mine" }   -- else Other
local MIDDLE = { CaptureZone2 = true, CaptureZone3 = true, CaptureZone6 = true, CaptureZone7 = true }   -- airport, city, industrial, nuclear: land in the middle, everywhere else at the edge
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
    list[#list + 1] = { kind = ZONE_KIND[m.name] or "Other", key = key, pos = pos, cf = CFrame.new(pos) * CFrame.Angles(0, m.yaw or 0, 0), sx = m.sx, sz = m.sz, middle = MIDDLE[m.name],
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
-- troops that landed outside the zone (smart landing): they wait for their group, then advance together. squad -> { key, group }
local march = setmetatable({}, { __mode = "k" })
local function present(z, squads)   -- inside the zone or walking there
  local n = #squadsAt(z, squads)
  for _, s in ipairs(squads) do if march[s] and march[s].key == z.key then n += 1 end end
  return n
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

-- ===== enemies in the zone: attack them (the same order as a right click on an enemy), then spread out again =====
local fightAt, fighting, aimOf = {}, {}, setmetatable({}, { __mode = "k" })   -- by zone key; own squad -> { target, at }
local function foesAt(z)
  local api = G.BC_STRIKE   -- the Attack part knows where hidden units really are
  if api and api.alive() then return (api.units(z)) end
  local out = {}
  for _, name in ipairs({ "Squads", "MilitaryTrucks" }) do
    local folder = workspace:FindFirstChild(name)
    for _, m in ipairs(folder and folder:GetChildren() or {}) do
      local faction, p = attr(m, "Faction"), posOf(m)
      if p and attr(m, "Destroyed") ~= true and faction ~= "Defender" and (faction == "Hostile" or not friendly(attr(m, "OwnerUserId"))) then
        local o = z.cf:PointToObjectSpace(p)
        if math.abs(o.X) <= z.sx / 2 + 15 and math.abs(o.Z) <= z.sz / 2 + 15 then out[#out + 1] = m end
      end
    end
  end
  return out
end
local function fight(z, squads)   -- true while there is somebody to fight: no other orders then
  if os.clock() - (fightAt[z.key] or -1e9) < K.FIGHT then return fighting[z.key] == true end
  fightAt[z.key] = os.clock()
  local foes, orders, count = foesAt(z), {}, 0
  for _, s in ipairs(squads) do   -- everyone takes the nearest enemy
    local p, best, bestD = posOf(s), nil, nil
    for _, f in ipairs(p and foes or {}) do
      local q = posOf(f)
      local d = q and (q - p).Magnitude
      if d and (not best or d < bestD) then best, bestD = f, d end
    end
    local now = aimOf[s]
    if best and (not now or now.target ~= best or os.clock() - now.at > K.REAIM) then
      aimOf[s] = { target = best, at = os.clock() }
      if not orders[best] then orders[best], count = {}, count + 1 end
      table.insert(orders[best], s)
    end
  end
  for target, list in pairs(orders) do pcall(GameActions.OrderAttack, list, target) end
  local was = fighting[z.key]
  fighting[z.key] = #foes > 0 or nil
  if fighting[z.key] and not was then log(("SERANG %s: %d musuh di zona, %d pasukan, %d sasaran"):format(z.label, #foes, #squads, count))
  elseif was and not fighting[z.key] then
    log(("SERANG %s: musuh di zona habis, menyebar lagi"):format(z.label))
    for _, s in ipairs(squads) do aimOf[s] = nil end
    spreadAt[z.key] = nil
    spread(z, squads)
  end
  return fighting[z.key] == true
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
  local misses, first = {}, true   -- first look at once: who owns the far zones on this server
  while current() do   -- keep far zones fresh; forget one that is not there anymore
    local since = os.clock()   -- loading far zones costs frames: every minute only while capturing, else every 10 minutes
    repeat task.wait(1) until first or not current() or os.clock() - since >= (V.run and K.REFRESH or 600)
    first = false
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
local fails, step, striking, gaveUp, had, heldAt = {}, {}, {}, {}, {}, {}   -- a failing zone, by zone key
local inflight, drops, dropped = {}, {}, {}   -- by zone key: Ospreys on the way, times of the last drops, drops since Start
local clearAt, waits, checkAt = {}, {}, {}   -- when a zone was cleared for take-off; looks that found only moving ones; next look
local seenAt, shipShots = {}, {}   -- last enemy seen inside; how often ships were shot at
local function mayFly(key, have)   -- "clear the zone first": an Osprey leaves only for a zone just seen empty, or one your troops are in
  if not C.strike or not G.BC_STRIKE then return true end
  return have > 0 or inflight[key] ~= nil or os.clock() - (clearAt[key] or -1e9) < K.CLEAR
end
local function unitsComing(z, have)   -- units there or certainly on their way (just dropped ones may not be loaded here yet)
  local fresh = 0
  for _, t in ipairs(drops[z.key] or {}) do if os.clock() - t.at < K.UNSEEN then fresh += t.n end end
  return math.max(have, fresh) + (inflight[z.key] or 0) * K.SEATS
end
local function pitTaken(z, squads)   -- troops standing in a pit you did not choose do not use up a place
  return z.owner == lp.UserId or promised[z.key] ~= nil or (ticked(z.key) and present(z, squads) > 0)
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
  for _, z in ipairs(list) do if not striking[z.key] and not gaveUp[z.key] and mayFly(z.key, present(z, squads)) then
    local third = full and z.kind == "Rare metal" and not pitTaken(z, squads)
    local goal = helisFor(z.key)
    if goal then   -- the player asked for this many: fill up, and replace losses only while the zone is not yours
      local have = present(z, squads)
      z.backup, z.more = false, have > 0 or inflight[z.key] ~= nil or (dropped[z.key] or 0) > 0
      -- the first groups fill up to the goal. After that, no trickle of single helis: when half is lost, a whole new group goes
      z.again = goal > 1 and (dropped[z.key] or 0) >= goal
      local coming = unitsComing(z, have)
      if ticked(z.key) and not third and (z.again and coming <= goal * K.SEATS / 2 and inflight[z.key] == nil or not z.again and coming < goal * K.SEATS)
        and (not z.done or (dropped[z.key] or 0) + (inflight[z.key] or 0) < goal) then out[#out + 1] = z end
    elseif ticked(z.key) and not z.done and not promised[z.key] and not third then
      local n, since = present(z, squads), landedAt[z.key]
      z.backup = z.r ~= nil and n > 0 and n < K.MINE_SQUADS and since ~= nil and os.clock() - since > K.BACKUP
      local unseen = n == 0 and os.clock() - (droppedAt[z.key] or -1e9) < K.UNSEEN   -- just dropped, models not loaded here yet
      if (n == 0 and not unseen) or z.backup then out[#out + 1] = z end
    end
  end end
  return out
end
-- ===== a zone that keeps failing: shoot what holds it, step by step (only when the player switched it on) =====
-- Before Ospreys leave, look. Never an enemy there: go. Enemies inside: 2 heavy MRBM, again and again as long as they kill.
-- Nothing killed: 5 SRBM, then 20 SRBM. Still nothing, or the zone is empty and drops keep failing: enemy ships around get
-- 40 SRBM, none hit: every SRBM. Then give up. Troops leave only after the zone was without enemies for K.CLEAN seconds.
K.LAND, K.SHIP_NEAR, K.RELOAD_WAIT, K.HOLD, K.CLEAR, K.WAITS, K.CLEAN = 110, 1500, 180, 60, 60, 5, 300   -- s flight + launch, studs, s, s in your hands = the ladder starts over
local SHIPS_FROM = 4   -- steps from here on are for ships
local STEPS = { { "heavy", 2, "2 heavy MRBM" }, { "srbm", 5, "5 SRBM" }, { "srbm", 20, "20 SRBM" }, { "srbm", 40, "40 SRBM" }, { "srbm", 9999, "every SRBM" } }
local function failed(z, why)
  fails[z.key] = (fails[z.key] or 0) + 1
  log(("GAGAL %s ke-%d: %s"):format(z.label, fails[z.key], why))
end
local function giveUp(z, why)
  gaveUp[z.key] = why
  log(("MENYERAH %s: %s"):format(z.label, why))
  for _, o in ipairs(zones()) do if ticked(o.key) and not o.done and not gaveUp[o.key] then return end end
  V.run = false
  S.stopped = "Capture stopped: " .. z.label .. " cannot be taken (" .. why .. ")"
end
local function strikeOnce(z, api, s)   -- "hit", "miss", "wait" (nothing stands still) or "none" (no ships)
  local kind, count, name = STEPS[s][1], STEPS[s][2], STEPS[s][3]
  local ships, targets, t0 = s >= SHIPS_FROM, {}, os.clock()
  striking[z.key] = ships and "Looking for enemy ships" or "Enemies inside, aiming"
  while current() and V.run do   -- only what stands still is shot at; wait up to a minute for that
    local n
    if ships then n, targets = api.ships(z.pos, K.SHIP_NEAR) else local all all, targets = api.units(z) n = #all end
    local t = os.clock() - t0
    if #targets > 0 then break end
    if n == 0 and (not ships or t > 10) then return ships and "none" or "hit" end
    if t > 60 then return "wait" end
    striking[z.key] = "Waiting: enemy is moving"
    task.wait(1)
  end
  local since = os.clock()
  while current() and V.run do
    local ready, total = api.ready(kind)
    if total == 0 or os.clock() - since > K.RELOAD_WAIT then log(z.label .. ": tidak ada yang siap untuk " .. name) return "miss" end
    if ready > 0 then
      striking[z.key] = "Launching " .. name
      local before = {}
      for _, m in ipairs(targets) do before[m] = api.health(m) or false end
      local sent = api.fire(kind, count, targets)
      if sent == 0 then return "miss" end
      if sent then
        striking[z.key] = "Missiles in the air"
        local at, dead, hurt = os.clock(), 0, 0
        while current() and V.run and os.clock() - at < K.LAND and dead < #targets do
          task.wait(1)
          dead, hurt = 0, 0
          for m, h in pairs(before) do
            local now = api.health(m)
            if not m.Parent or m:GetAttribute("Destroyed") == true or now == 0 then dead += 1
            elseif h and now and now < h then hurt += 1 end
          end
        end
        log(("SERANGAN %s langkah %d (%s): %d rudal ke %d sasaran, %d hancur, %d rusak"):format(z.label, s, name, sent, #targets, dead, hurt))
        return (dead > 0 or ships and hurt > 0) and "hit" or "miss"   -- in the zone only a kill counts
      end
    end
    striking[z.key] = "Waiting for launchers"
    task.wait(2)
  end
end
local function enemiesInside(z, api)   -- far zones need a moment to load: "empty" only counts after 10 seconds
  striking[z.key] = "Checking for enemies"
  local t0, n = os.clock(), 0
  while current() and V.run do
    n = #api.units(z)
    if n > 0 or os.clock() - t0 > 10 then break end
    task.wait(1)
  end
  return n
end
local function ladder(z)
  local api = G.BC_STRIKE
  G.BC_LOOK = z.pos
  task.spawn(stream, z.pos)
  while current() and V.run do
    local n = enemiesInside(z, api)
    if not V.run then break end
    if n > 0 then seenAt[z.key] = os.clock() else step[z.key] = nil end   -- empty: whoever comes next gets heavy MRBM first
    if n == 0 and (fails[z.key] or 0) < C.tries then
      waits[z.key] = 0
      local clean = seenAt[z.key] and os.clock() - seenAt[z.key] or K.CLEAN
      if clean >= K.CLEAN then
        if seenAt[z.key] then log(z.label .. ": bersih 5 menit, pasukan dikirim") end
        clearAt[z.key], seenAt[z.key] = os.clock(), nil
      else checkAt[z.key] = os.clock() + 15 end
      break
    end
    local s = (step[z.key] or 0) + 1
    if n == 0 or s >= SHIPS_FROM then s = math.max(s, SHIPS_FROM + (shipShots[z.key] or 0)) end
    if s > #STEPS then giveUp(z, "every step failed") break end
    local result = strikeOnce(z, api, s)
    if not V.run then break end
    if result == "none" then giveUp(z, n > 0 and "enemies stay inside, no ships nearby" or "no enemy found, but drops keep failing") break end
    if result == "wait" then
      waits[z.key] = (waits[z.key] or 0) + 1
      if s >= SHIPS_FROM and waits[z.key] > K.WAITS then giveUp(z, "the ships keep moving") else checkAt[z.key] = os.clock() + 20 end
      break
    end
    if s >= SHIPS_FROM then
      shipShots[z.key] = (shipShots[z.key] or 0) + 1
      if result == "hit" or s == #STEPS then fails[z.key], step[z.key] = 0, nil else step[z.key] = s end   -- look at the zone again
      if s == #STEPS and result == "miss" and n > 0 then giveUp(z, "every step failed") break end
    elseif result == "hit" then fails[z.key], step[z.key] = 0, s - 1   -- it kills: the same again if some are left
    else step[z.key] = s end
  end
  striking[z.key] = nil
  if G.BC_LOOK == z.pos then G.BC_LOOK = nil end
end
local function judge(z, squadsInside)   -- once per tick for every chosen zone while capturing
  local now = os.clock()
  if z.done then
    heldAt[z.key] = heldAt[z.key] or now
    had[z.key] = nil
    if now - heldAt[z.key] > K.HOLD then fails[z.key], step[z.key], shipShots[z.key] = nil, nil, nil end
    return
  end
  if heldAt[z.key] then clearAt[z.key] = nil failed(z, z.enemy and "direbut musuh" or "lepas lagi") end
  heldAt[z.key] = nil
  if squadsInside > 0 then had[z.key] = now
  elseif had[z.key] and now - had[z.key] > 15 then had[z.key], clearAt[z.key] = nil, nil failed(z, "pasukan hilang") end
  local api = G.BC_STRIKE
  if not C.strike or not api or not api.alive() or striking[z.key] or gaveUp[z.key] or squadsInside > 0 or inflight[z.key] then return end
  if mayFly(z.key, 0) or now < (checkAt[z.key] or 0) then return end
  for _ in pairs(striking) do return end   -- one zone at a time
  striking[z.key] = "Checking for enemies"
  task.spawn(function()
    local ok, err = pcall(ladder, z)
    if not ok then log("ERROR serangan: " .. tostring(err)) striking[z.key], G.BC_LOOK, checkAt[z.key] = nil, nil, os.clock() + 30 end
  end)
end
local function fail(pad, msg)
  if not current() then return end
  if note[pad.key] ~= msg then log(("%s: %s"):format(pad.tag, msg)) end
  note[pad.key], retryAt[pad.key] = msg, os.clock() + K.RETRY
end
-- ===== empty Barracks: recruit, and order the missing weapons at a factory =====
local FACTORIES = { LargeMilitaryFactory = true, MilitaryFactory = true }
local orderedAt, orderId = {}, 1879048192
local function own(template)   -- own finished buildings of a kind
  local list = {}
  for t in pairs(template and { [template] = true } or FACTORIES) do
    for _, m in ipairs(Mine.list(t)) do if attr(m, "UnderConstruction") ~= true and attr(m, "Destroyed") ~= true then list[#list + 1] = m end end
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
local function recruit(pad, squadId, want)   -- until `want` units are ready
  if stock(squadId) >= want or not V.run then return end
  local item, barracks = SquadCatalog.Get(squadId), own("Barracks")[1]
  if not barracks then
    task.spawn(stream, pad.pos)
    waitFor(12, function() barracks = own("Barracks")[1] return barracks ~= nil end)
  end
  if not barracks then return fail(pad, "Barracks is empty and no Barracks building is loaded") end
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
        log(("%s: rekrut %s, stok %d"):format(pad.tag, squadId, stock(squadId)))
        task.wait(0.5)
      else
        problem = recruitAnswer.at >= t0 and recruitAnswer.text or "no answer from Barracks"
      end
    end
  end
  if problem then fail(pad, "Recruiting: " .. problem) end
end
local function boardAll(pad, h, squadId)
  while current() and V.run and aboard(h) < seats(pad.kind) and stock(squadId) > 0 do
    local before, t0 = aboard(h), os.clock()
    note[pad.key] = ("Boarding troops (%d/%d)"):format(before, seats(pad.kind))
    baseOrder(pad, "Board", squadId)
    if not waitFor(K.BOARD_WAIT, function() return aboard(h) > before end) then
      return fail(pad, "Troops did not board: " .. reason(t0))
    end
  end
  log(("%s: %d x %s naik, sisa di barak %d"):format(pad.tag, aboard(h), squadId, stock(squadId)))
end
local function load(pad, h, squadId)   -- one helipad at a time, or they take each other's troops and fly half empty
  while recruiting and current() and V.run do task.wait(0.5) end
  if not (current() and V.run) then return end
  recruiting = true
  local ok, err = pcall(function()
    local short = seats(pad.kind) - aboard(h)
    if stock(squadId) < short then recruit(pad, squadId, short) end
    if stock(squadId) > 0 then boardAll(pad, h, squadId) end
  end)
  recruiting = false
  if not ok then fail(pad, "Loading: " .. tostring(err)) end
end
local dropSpot = {}
local refusedAt = {}   -- by place: when the game last refused a parachute drop
local function landing(pad, z)   -- where this Osprey lands
  if not z.middle and not pad.plane then   -- at the edge, evenly around it; the first one on the side it comes from
    local from = z.from or pad.pos
    local a = math.atan2(from.Z - z.pos.Z, from.X - z.pos.X) + ((z.spot or 1) - 1) / (z.group or 1) * 2 * math.pi
    return z.pos + Vector3.new(math.cos(a) * math.max(z.sx / 2 - K.EDGE, 0), 0, math.sin(a) * math.max(z.sz / 2 - K.EDGE, 0))
  end
  if not helisFor(z.key) or pad.plane then return z.pos end   -- parachutes spread out by themselves
  dropSpot[z.key] = (dropSpot[z.key] or -1) + 1   -- several at once: each lands on its own spot around the middle
  local a, r = dropSpot[z.key] * 2.4, math.min(z.sx, z.sz, 160) * (dropSpot[z.key] % 6 == 0 and 0 or 0.22)
  return z.pos + Vector3.new(math.cos(a) * r, 0, math.sin(a) * r)
end
-- ===== smart landing: on dry land away from the enemies, on the side with the least time in reach of their air defence =====
local SMART = { RINGS = { 110, 150, 190, 230, 270, 310, 350, 420, 500, 580 }, ANGLES = 24, AROUND = 900, CLEAR = 175, LOAD = 12, WAIT = 45, NEAR = 90, REPEAT = 25 }
local rayParams
local function ground(x, z)   -- height, or nil for water and places that are not loaded. The game's own planner reads the map like this
  if not rayParams then
    rayParams = RaycastParams.new()
    rayParams.IgnoreWater = false
  end
  local hit = workspace:Raycast(Vector3.new(x, 1500, z), Vector3.new(0, -3000, 0), rayParams)
  if not hit or tostring(hit.Material):find("Water") or hit.Position.Y < -5.2 then return nil end   -- the sea is a part at -5.5 (dump 2026-12-24), beaches start at -5
  return hit.Position.Y
end
local function flat(x, z, r, base)   -- dry, level, not a roof
  local y = ground(x, z)
  if not y or y > base + 8 then return false end
  for i = 0, 3 do
    local a = i * math.pi / 2 + 0.4
    local q = ground(x + math.cos(a) * r, z + math.sin(a) * r)
    if not q or math.abs(q - y) > 5 then return false end
  end
  return true
end
local function dryWay(x, z, to)   -- no water between here and the zone (a bridge is fine)
  local dx, dz = to.X - x, to.Z - z
  local n = math.ceil(math.sqrt(dx * dx + dz * dz) / 14)
  for i = 1, n - 1 do if not ground(x + dx * i / n, z + dz * i / n) then return false end end
  return true
end
local function reach(foes, ax, az, bx, bz)   -- how much of a straight flight is inside the reach of Stingers and Avengers (samples every 60 studs)
  local len = math.sqrt((bx - ax) ^ 2 + (bz - az) ^ 2)
  local n, sum = math.max(math.ceil(len / 60), 1), 0
  for i = 0, n do
    local x, z = ax + (bx - ax) * i / n, az + (bz - az) * i / n
    for _, f in ipairs(foes) do if (f.pos.X - x) ^ 2 + (f.pos.Z - z) ^ 2 < f.air * f.air then sum += 1 end end
  end
  return sum
end
local function safeSpot(z, from)   -- spot, ground height, waypoint (nil = fly straight)
  local api = G.BC_STRIKE
  if not C.smart or not api or not api.near then return nil end
  if not ground(z.pos.X, z.pos.Z) then   -- not loaded here yet. Never wait for the request itself: it can queue for minutes
    task.spawn(stream, z.pos)
    local mine = G.BC_LOOK == nil
    if mine then G.BC_LOOK = z.pos end
    waitFor(SMART.LOAD, function() return ground(z.pos.X, z.pos.Z) ~= nil end)
    if mine and G.BC_LOOK == z.pos then G.BC_LOOK = nil end
    if not ground(z.pos.X, z.pos.Z) then log("pendaratan pintar " .. z.label .. ": peta di sana belum termuat, turun di zona") return nil end
  end
  local foes, guns = api.near(z.pos, 1500), {}
  local inside = 0
  for _, f in ipairs(foes) do
    if f.air then guns[#guns + 1] = f end
    if (f.pos - z.pos).Magnitude < 500 then inside += 1 end
  end
  if inside == 0 and #guns == 0 then return nil end   -- nobody there: straight into the zone
  local base, list = ground(z.pos.X, z.pos.Z) or z.pos.Y, {}
  for _, r in ipairs(SMART.RINGS) do
    for i = 0, SMART.ANGLES - 1 do
      local a = i / SMART.ANGLES * 2 * math.pi
      local c = { x = z.pos.X + math.cos(a) * r, z = z.pos.Z + math.sin(a) * r, r = r, near = math.huge, guns = 0 }
      local close = 0
      for _, f in ipairs(foes) do
        local d = math.sqrt((f.pos.X - c.x) ^ 2 + (f.pos.Z - c.z) ^ 2)
        c.near = math.min(c.near, d)
        if d < SMART.CLEAR then close += 1 end
        if f.air and d < f.air then c.guns += 1 end
      end
      c.score = c.guns * 30 + close * 10 + reach(guns, from.X, from.Z, c.x, c.z) + r / 40   -- air defence counts most
      list[#list + 1] = c
    end
  end
  table.sort(list, function(a, b) return a.score < b.score end)
  for i, c in ipairs(list) do
    if flat(c.x, c.z, 14, base) and dryWay(c.x, c.z, z.pos) then
      local straight, best, via = reach(guns, from.X, from.Z, c.x, c.z), nil, nil
      best = straight
      for k = 0, 15 do   -- come in from another side when that is shorter under fire
        local a = k * math.pi / 8
        local x, zz = c.x + math.cos(a) * SMART.AROUND, c.z + math.sin(a) * SMART.AROUND
        local e = reach(guns, from.X, from.Z, x, zz) + reach(guns, x, zz, c.x, c.z)
        if e < best - 1 then best, via = e, Vector3.new(x, z.pos.Y, zz) end
      end
      log(("pendaratan pintar %s: %d stud dari pusat (%d, %d), musuh terdekat %d, %d dari %d Stinger/Avenger menjangkau, jalur %d -> %d%s"):format(z.label, c.r, c.x, c.z, c.near, c.guns, #guns, straight, best, via and " memutar" or ""))
      return Vector3.new(c.x, base, c.z), base, via
    end
    if i % 40 == 0 then task.wait() end
  end
  log("pendaratan pintar " .. z.label .. ": tidak ada tempat darat yang aman, turun di zona")
  return nil
end
local function landSafe(z, pad)   -- the whole group lands around the same spot
  local w = z.wave or {}
  z.wave = w
  if w.safe == nil then
    w.safe = false
    local ok, spot, base, via = pcall(safeSpot, z, z.from or pad.pos)
    if not ok then log("ERROR pendaratan pintar: " .. tostring(spot)) spot = nil end
    w.safe, w.base, w.via, w.ready = spot or false, base, via, true
  else waitFor(20, function() return w.ready end) end
  if not w.safe then return nil end
  z.safe = w.safe
  w.slot = (w.slot or -1) + 1
  if w.slot == 0 then return w.safe end
  local a = w.slot * 1.05
  local x, zz = w.safe.X + math.cos(a) * 24, w.safe.Z + math.sin(a) * 24
  return flat(x, zz, 8, w.base) and Vector3.new(x, w.safe.Y, zz) or w.safe
end
local function advance(z, squads)   -- the troops of a group walk to the zone together, shooting on the way (attack move)
  local go, i = {}, 0
  for _, s in ipairs(squads) do
    local m = march[s]
    if m and m.key == z.key then
      local g, p = m.group, posOf(s)
      local o = p and z.cf:PointToObjectSpace(p)
      if o and math.abs(o.X) <= z.sx / 2 and math.abs(o.Z) <= z.sz / 2 then march[s] = nil   -- inside: the zone looks after it
      elseif ((g.down or 0) >= g.want or os.clock() - g.at > SMART.WAIT) and os.clock() - (m.sent or -1e9) > SMART.REPEAT then
        if not g.gone then g.gone = true log(("pasukan di %s kumpul (%d Osprey turun), maju bersama ke zona"):format(z.label, g.down or 0)) end
        m.sent = os.clock()
        local a = i * 2.4
        i += 1
        local r = math.min(z.sx, z.sz) * 0.25
        go[#go + 1] = { unit = s, position = z.pos + Vector3.new(math.cos(a) * r, 0, math.sin(a) * r) }
      end
    end
  end
  if #go > 0 then pcall(GameActions.OrderUnits, go, "AttackMove") end
end
-- measured in the log: an Osprey does 7100 studs in 118 s including take-off and landing
local SYNC = { OUT = 1300, PLANE_NEAR = 650, WAIT = 100, HELI = 66, LAND = 10, PLANE = 78, CHUTE = 5 }
local function deliver(pad, h, z)
  log(("%s: terbang ke %s dengan %d unit%s"):format(pad.tag, z.label, aboard(h), z.backup and " (Osprey kedua)" or ""))
  note[pad.key] = "On the way to " .. z.label
  local t0, asked = os.clock(), 0
  local w = z.wave
  local safe = landSafe(z, pad)
  w = z.wave
  local target = safe or landing(pad, z)
  local many = w and w.pads and #w.pads > 1
  local meet = w and w.via
  if many and not meet and w.planes > 0 then   -- helis and planes fly at different speeds: a meeting point before the zone, on the side they come from
    w.meet = w.meet or (function()
      local from, to = w.pads[1].pos, z.pos
      local d = Vector3.new(from.X - to.X, 0, from.Z - to.Z)
      local k = SYNC.OUT / math.max(d.Magnitude, 1)
      return d.Magnitude > SYNC.OUT * 1.5 and Vector3.new(to.X + d.X * k, to.Y, to.Z + d.Z * k) or false
    end)()
    meet = w.meet or nil
  end
  if meet then
    note[pad.key] = many and "Flying to the meeting point" or "Flying around their air defence"
    local function go() pcall(Order.FireServer, Order, { action = "Move", orders = { { unit = h, position = meet } } }) end
    local at, tries, grounded = os.clock(), 0, false
    go()
    waitFor(300, function()
      local _, now = wing(pad)
      if not now then return wing(pad) == nil end
      h = now
      local p = posOf(now)
      local mode = attr(now, "HeliMode")
      if (mode == "Parked" or mode == "Landed") and os.clock() - at > K.GROUND then   -- a plane in the queue for the runway is not "Parked" anymore: the order was missed
        tries, at = tries + 1, os.clock()
        if tries > 3 then grounded = true return true end
        log(("%s: masih di tanah (%s), perintah terbang diulang"):format(pad.tag, mode))
        go()
      end
      return p ~= nil and Vector3.new(p.X - meet.X, 0, p.Z - meet.Z).Magnitude < (pad.plane and SYNC.PLANE_NEAR or 260)
    end)
    if grounded then
      if many then w.met, w.metAt = (w.met or 0) + 1, w.metAt or os.clock() end   -- the others do not wait for it
      z.recall = "does not move"
      return log(pad.tag .. ": tidak mau lepas landas, rombongan jalan tanpa dia")
    end
    if many then   -- everybody is here: each one leaves so that all of them drop in the same second
      w.met, w.metAt = (w.met or 0) + 1, w.metAt or os.clock()
      local function eta()   -- seconds from here until its troops are out
        local _, now = wing(pad)
        local p = now and posOf(now)
        if not p then return 0 end
        local d = Vector3.new(p.X - target.X, 0, p.Z - target.Z).Magnitude
        return pad.plane and d / SYNC.PLANE + SYNC.CHUTE or d / SYNC.HELI + SYNC.LAND
      end
      waitFor(SYNC.WAIT, function()
        note[pad.key] = ("At the meeting point (%d of %d)"):format(w.met, #w.pads)
        return w.met >= #w.pads or os.clock() - w.metAt > SYNC.WAIT
      end)
      w.dropAt = math.max(w.dropAt or 0, os.clock() + eta())
      task.wait(1)   -- the slowest one sets the time
      while current() and os.clock() + eta() < w.dropAt and os.clock() < w.dropAt do task.wait(0.25) end
    end
  end
  note[pad.key] = "On the way to " .. z.label
  local sent = os.clock()
  heliOrder("Unload", h, target)
  local function current_h()   -- the model is replaced when it streams out and in again
    local _, now = wing(pad)
    h = now or h
    return now
  end
  local spotAt, stillSince, nudges, refusals = nil, os.clock(), 0, 0
  local out = waitFor(pad.plane and K.PLANE_FLY or K.FLY_WAIT, function()
    local now = current_h()
    local here = now and posOf(now)
    if pad.plane and now and aboard(now) > 0 and answer.at >= sent and not answer.ok and answer.text ~= "" and not answer.text:find("HARM") and not answer.text:find("attacked") then
      -- the rules for a parachute drop are only on the server: read why it refused, try another point, then bring the troops home
      local text = answer.text
      answer = { ok = true, text = "", at = 0 }
      if text:find("saving") then sent = os.clock() - K.PLANE_ASK + 5
      else
        refusals += 1
        log(("%s: terjun di %s ditolak (%d): %s"):format(pad.tag, z.label, refusals, text))
        if refusals > 2 then z.recall, z.why = "refused", text return true end
        local a = math.atan2(pad.pos.Z - z.pos.Z, pad.pos.X - z.pos.X) + (refusals - 1) * math.pi   -- the near side, then the far side
        local r = math.min(z.sx, z.sz) * 0.3
        target = (safe or z.pos) + Vector3.new(math.cos(a) * r, 0, math.sin(a) * r)
        sent = os.clock()
        heliOrder("Unload", now, target)
      end
    elseif pad.plane then   -- it never stands still: over the zone and still full = ask again
      if here and now and aboard(now) > 0 and attr(now, "HeliMode") ~= "Parked" and os.clock() - sent > K.PLANE_ASK and Vector3.new(here.X - target.X, 0, here.Z - target.Z).Magnitude < 700 then
        sent = os.clock()
        log(pad.tag .. ": belum menerjunkan pasukan, perintah diulang")
        heliOrder("Unload", now, target)
      end
    elseif here and now and aboard(now) > 0 and attr(now, "HeliMode") ~= "Parked" then
      if not spotAt or (here - spotAt).Magnitude > 12 then spotAt, stillSince = here, os.clock() end
      local left = Vector3.new(here.X - z.pos.X, 0, here.Z - z.pos.Z).Magnitude
      if V.run and not z.group and left > K.TURN_BACK and (helisFor(z.key) or 1) > 1 then z.recall = "waits for its group" return true end
      if os.clock() - stillSince > K.STUCK then
        nudges, stillSince = nudges + 1, os.clock()
        if nudges > 2 then z.recall = "does not move" return true end
        target = nudges == 1 and target or safe or z.pos
        log(("%s: Osprey diam di udara, %d stud dari %s, perintah turun diulang"):format(pad.tag, left, z.label))
        heliOrder("Unload", now, target)
      end
    end
    if now and aboard(now) > 0 and attr(now, "HeliMode") == "Parked" and os.clock() - sent > (pad.plane and K.PLANE_QUEUE or 6) then   -- the order was missed
      sent = os.clock()
      heliOrder("Unload", now, target)
    end
    local p = now and posOf(now)
    if p and Vector3.new(p.X - target.X, 0, p.Z - target.Z).Magnitude < 60 then
      promised[z.key], note[pad.key] = "drop", "Dropping troops at " .. z.label
    end
    if not now and os.clock() - asked > 10 then asked = os.clock() task.spawn(stream, z.pos) end
    return now ~= nil and aboard(now) == 0 or (now == nil and wing(pad) == nil)
  end)
  if z.recall == "refused" then refusedAt[pad.key], fails[z.key] = os.clock(), (fails[z.key] or 0) + 1 return log(("%s: pulang dengan pasukan di dalam, %s"):format(pad.tag, z.why)) end
  if z.recall then return log(("%s: Osprey balik ke helipad, %s"):format(pad.tag, z.recall == "does not move" and "tidak bergerak" or "ikut rombongan")) end
  if wing(pad) == nil and not current_h() then
    failed(z, "Osprey jatuh")
    clearAt[z.key] = nil
    return fail(pad, "Osprey was lost on the way to " .. z.label)
  end
  if not out then return fail(pad, "Troops not dropped yet at " .. z.label .. ": " .. reason(t0)) end
  if not current() then return end
  droppedAt[z.key] = os.clock()
  if many then
    w.first, w.outs = w.first or os.clock(), (w.outs or 0) + 1
    if w.outs == #w.pads then log(("rombongan %s: semua turun dalam selisih %.0f detik"):format(z.label, os.clock() - w.first)) end
  end
  dropped[z.key] = (dropped[z.key] or 0) + weight(pad)
  drops[z.key] = drops[z.key] or {}
  table.insert(drops[z.key], { at = os.clock(), n = seats(pad.kind) })
  inflight[z.key] = (inflight[z.key] or weight(pad)) - weight(pad)   -- counted as dropped from here on
  z.landed = true
  task.spawn(stream, z.pos)   -- never wait for it: requests can queue for minutes
  if safe then
    local w = z.wave
    w.group = w.group or { want = w.pads and #w.pads or 1, at = os.clock(), down = 0 }
    w.group.at = w.group.gone and w.group.at or os.clock()
    local mine = {}
    waitFor(12, function()
      mine = {}
      local seen = 0
      for _, s in ipairs(mySquads()) do
        local p = posOf(s)
        if p and Vector3.new(p.X - target.X, 0, p.Z - target.Z).Magnitude < SMART.NEAR then
          seen += 1
          if not march[s] then mine[#mine + 1] = s end
        end
      end
      return seen >= seats(pad.kind)
    end)
    for _, s in ipairs(mine) do march[s] = { key = z.key, group = w.group } end
    w.group.down += 1
    if #mine > 0 then pcall(Tactics.FireServer, Tactics, { action = "Stance", units = mine, stance = "Defend" }) end
    log(("%s: turun aman %d stud dari %s setelah %d detik, %d unit terlihat; pulang"):format(pad.tag, Vector3.new(target.X - z.pos.X, 0, target.Z - z.pos.Z).Magnitude, z.label, os.clock() - t0, #mine))
    return
  end
  waitFor(10, function() return #squadsAt(z, mySquads()) > 0 end)
  task.wait(1)
  local squads = squadsAt(z, mySquads())
  if #squads > 0 and not fight(z, squads) then spread(z, squads) end
  log(("%s: turun di %s setelah %d detik, %d unit terlihat dan disebar; Osprey pulang"):format(pad.tag, z.label, os.clock() - t0, #squads))
end
local function goHome(pad, h)
  note[pad.key] = "Heli is going back to the helipad"
  local sent = os.clock()
  heliOrder("Return", h)
  local mode
  if not waitFor(pad.plane and K.PLANE_HOME or K.HOME_WAIT, function()
    local rec, now = wing(pad)
    mode = now and attr(now, "HeliMode")
    if now and mode ~= "Parked" and mode ~= "Flying" and (not pad.plane or mode == "Landed") and os.clock() - sent > 20 then   -- still on the ground: the order was missed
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
    local d = (z.pos - pad.pos).Magnitude - (z.backup and 1e6 or 0) + (z.more and 1e6 or 0)   -- every zone gets its first one before the extra ones
    if not best or d < bestD then best, bestD = z, d end
  end
  return best
end
-- ===== a zone with 2 or more helis: they wait for each other on the helipads and leave together =====
local wave            -- the group that is gathering now: { key, pads, want, at, go = zone, dead }
local away, unusable = {}, {}   -- by helipad: its Osprey is flying; how often it could not get an Osprey in a row
local function crew()   -- helipads that can take part
  local n, out = 0, false
  for _, p in ipairs(S.pads) do
    local id = C.pads[p.key]
    if id and id ~= "off" and (unusable[p.key] or 0) < 3 then
      n += weight(p)
      out = out or away[p.key] == true
    end
  end
  return n, out
end
local function depart(w)   -- everybody there (or nobody new for K.GATHER seconds, with nobody still flying home)? then go
  local z
  for _, x in ipairs(needed()) do if x.key == w.key then z = x end end
  if not z then w.dead, wave = true, nil return end
  local n, out = crew()
  local missing = helisFor(z.key) and helisFor(z.key) - math.ceil(unitsComing(z, present(z, mySquads())) / K.SEATS) or 1
  if z.again then missing = helisFor(z.key) end
  w.want = math.max(math.min(missing, n), 1)
  if out then w.at = os.clock() end
  local there, planes, helis = 0, 0, 0
  for _, p in ipairs(w.pads) do there += weight(p) if p.plane then planes += 1 else helis += 1 end end
  local flyers, spare = 0, 0   -- helipads in use; transport planes that could still come along
  for _, p in ipairs(S.pads) do
    local id = C.pads[p.key]
    if id and id ~= "off" and (unusable[p.key] or 0) < 3 then
      if not p.plane then flyers += 1 elseif os.clock() - (refusedAt[p.key] or -1e9) > 300 then spare += 1 end
    end
  end
  local full
  if flyers > 0 then   -- the planes come on top of the helis you asked for: more troops at once
    w.want = math.max(math.min(missing, flyers), 1)
    full = helis >= w.want
    w.fullAt = full and (w.fullAt or os.clock()) or nil
    if full and planes < spare and os.clock() - w.fullAt < K.PLANE_JOIN then return end
  else full = there >= w.want end
  if not full and os.clock() - w.at < K.GATHER then return end
  if planes > 0 then G.BC_RUNWAY = os.clock() + K.RUNWAY * planes end
  w.go, wave, w.planes = z, nil, planes
  promised[z.key], inflight[z.key] = "way", (inflight[z.key] or 0) + there
  log(("rombongan %d dari %d Osprey berangkat bersama ke %s"):format(flyers > 0 and helis or there, w.want, z.label) .. (planes > 0 and (", dengan %d pesawat"):format(planes) or ""))
end
local function join(pad, z)   -- returns the zone (already counted as under way) or nil: look again
  wave = wave or { key = z.key, label = z.label, pads = {}, want = 0 }
  local w = wave
  if w.fullAt and not pad.plane then note[pad.key] = "In reserve, the group is full" return nil end   -- it only waits for the planes now
  table.insert(w.pads, pad)
  w.at = os.clock()
  local spot, looked = #w.pads, os.clock()
  depart(w)
  while not w.go and not w.dead do
    if not (current() and V.run) then
      w.dead = true
      if wave == w then wave = nil end
      break
    end
    note[pad.key] = ("Waiting for the group to %s (%d ready, %d wanted)"):format(w.label, #w.pads, w.want)
    task.wait(0.25)
    if spot == 1 and not w.go and not w.dead and os.clock() - looked >= 2 then looked = os.clock() depart(w) end
  end
  if not w.go then return nil end
  local mine = table.clone(w.go)
  mine.spot, mine.group, mine.from, mine.wave = spot, #w.pads, w.pads[1].pos, w
  return mine
end
local buying = {}   -- asked for but not standing there yet: two places must not count on the same one
local function work(pad, squadId)
  if not loaded(pad) then   -- nothing can be bought or loaded without the building
    task.spawn(stream, pad.pos)
    return fail(pad, "Your city is not loaded here, loading it")
  end
  unusable[pad.key] = (unusable[pad.key] or 0) + 1
  local rec, h = wing(pad)
  if not rec and not h then
    local buy = "MV22B"
    local function have(id) local w = Weapons.Get(id) return (tonumber(attr(lp, w and w.totalAttribute or id .. "Total")) or 0) - (buying[id] or 0) end
    if pad.plane then   -- the bigger one first. Never ordered by itself: they are expensive
      buy = have("A400M") > 0 and "A400M" or have("C130J") > 0 and "C130J" or nil
      if not buy then return fail(pad, "No C-130J or A400M in stock") end
    elseif have(buy) < 1 then return fail(pad, "No Osprey in stock: " .. orderWeapon("MV22B", 1)) end
    local t0 = os.clock()
    note[pad.key] = "Spawning " .. (pad.plane and buy or "Osprey")
    buying[buy] = (buying[buy] or 0) + 1
    baseOrder(pad, "Buy", buy)
    local came = waitFor(K.BUY_WAIT, function() rec, h = wing(pad) return h ~= nil end)
    buying[buy] -= 1
    if not came then return fail(pad, "Osprey did not spawn: " .. reason(t0)) end
    log(("%s: Osprey di-spawn"):format(pad.tag))
  end
  if not h then return fail(pad, "Its Osprey is not loaded here yet") end
  local kind = tostring(attr(h, "HeliKind") or (rec and rec.kind))
  pad.kind = kind
  if (pad.plane and not K.PLANES[kind]) or (not pad.plane and kind ~= "MV22B") then return fail(pad, "Occupied by another aircraft (" .. kind .. ")") end
  unusable[pad.key] = nil
  if aboard(h) < seats(pad.kind) and attr(h, "HeliMode") == "Parked" then
    if aboard(h) == 0 and not nearestZone(pad) then note[pad.key] = "Ready: every chosen zone is handled" return end
    load(pad, h, squadId)
  end
  if aboard(h) == 0 then
    if attr(h, "HeliMode") ~= "Parked" then away[pad.key] = true goHome(pad, h) end
    return
  end
  if not V.run then return end
  if refusedAt[pad.key] and os.clock() - refusedAt[pad.key] < 300 then note[pad.key] = "The game refused the drop, trying again in a few minutes" return end
  local z = nearestZone(pad)
  if not z then note[pad.key] = "Troops aboard, waiting: every chosen zone is handled" return end
  if (helisFor(z.key) or 1) > 1 then
    if attr(h, "HeliMode") ~= "Parked" then   -- still out there with troops from before: home first, the group gathers on the helipads
      away[pad.key] = true
      log(("%s: Osprey masih di luar, balik dulu ke helipad"):format(pad.tag))
      return goHome(pad, h)
    end
    z = join(pad, z)
    if not z then return end
  else promised[z.key], inflight[z.key] = "way", (inflight[z.key] or 0) + weight(pad) end
  away[pad.key] = true
  local ok, err = pcall(deliver, pad, h, z)
  if not z.landed then inflight[z.key] = (inflight[z.key] or weight(pad)) - weight(pad) end
  if (inflight[z.key] or 0) <= 0 then inflight[z.key], promised[z.key] = nil, nil else promised[z.key] = "way" end
  if not ok then log("ERROR antar: " .. tostring(err)) end
  local _, now = wing(pad)
  if now and (aboard(now) == 0 or z.recall) then goHome(pad, now) end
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
  if striking[z.key] then return striking[z.key] end
  if V.run and C.strike and seenAt[z.key] and not z.done then
    local t = math.min(os.clock() - seenAt[z.key], K.CLEAN)
    return ("Clear for %d:%02d of %d:00"):format(t // 60, t % 60, K.CLEAN / 60)
  end
  if gaveUp[z.key] then return "Given up: " .. gaveUp[z.key] end
  if squadsInside > 0 and fighting[z.key] and V.run then return "Attacking the enemies inside" end
  if V.run and wave and wave.key == z.key then return ("Group gathering, %d of %d helis ready"):format(#wave.pads, wave.want) end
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
local runwaySince
local function tick()
  G.BC_CAPTURING = V.run   -- the attack section keeps the middle loaded while helis fly
  local started = V.run and not wasRun
  if V.run ~= wasRun then
    wasRun = V.run
    log(V.run and "MULAI ditekan" or "STOP ditekan: tidak ada perintah baru, Osprey yang sudah terbang menyelesaikan antarannya")
    if V.run then
      retryAt, dropped, drops, S.stopped = {}, {}, {}, nil
      fails, step, striking, gaveUp, had, heldAt = {}, {}, {}, {}, {}, {}
      clearAt, waits, checkAt, seenAt, shipShots = {}, {}, {}, {}, {}
    end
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
    z.ally = (z.owner or 0) ~= 0 and z.owner ~= lp.UserId and friendly(z.owner)   -- allies and co-op partners
    z.mine, z.enemy, z.dist = z.owner == lp.UserId, (z.owner or 0) ~= 0 and not friendly(z.owner), pads[1] and (z.pos - pads[1].pos).Magnitude or 0
    local at = {}
    for _, s in ipairs(squadsAt(z, mine)) do if not march[s] then at[#at + 1] = s end end
    if wasOwner[z.key] ~= nil and wasOwner[z.key] ~= (z.owner or 0) then
      log(("%s: %s"):format(z.label, z.mine and "BERHASIL direbut" or ("pemilik berubah jadi " .. tostring(z.owner))))
    end
    wasOwner[z.key] = z.owner or 0
    landedAt[z.key] = #at > 0 and (landedAt[z.key] or os.clock()) or nil
    z.units, z.coming = #at, math.ceil(inflight[z.key] or 0)
    z.status = zoneStatus(z, #at, full and z.kind == "Rare metal" and not pitTaken(z, mine))
    if started and ticked(z.key) then log(("pilihan %s: %s, %d squad di dalam"):format(z.label, z.status, #at)) end
    if V.run and not z.done and #at == 0 and droppedAt[z.key] and os.clock() - droppedAt[z.key] < K.UNSEEN and os.clock() - (lookedAt[z.key] or -1e9) > 15 then
      lookedAt[z.key] = os.clock()
      task.spawn(stream, z.pos)
    end
    if ticked(z.key) and V.run then judge(z, #at) end
    if V.run and ticked(z.key) then advance(z, mine) end
    local battle = V.run and ticked(z.key) and #at > 0 and fight(z, at)
    if ticked(z.key) then
      onN += 1
      if z.done then doneN += 1
      elseif V.run and #at > 0 and os.clock() - (diagAt[z.key] or 0) > 30 then
        diagAt[z.key] = os.clock()
        local p = {}
        for _, q in ipairs(at) do local o = posOf(q) - z.pos p[#p + 1] = ("(%d,%d)"):format(o.X, o.Z) end
        log(("progres %s: state=%s owner=%s milikku=%s%% idle=%s pasukan=%s"):format(z.label, tostring(z.state), tostring(z.owner), tostring(z.share), tostring(z.idle), table.concat(p, " ")))
      elseif V.run and #at > 0 and (helisFor(z.key) or not promised[z.key]) and not battle and os.clock() - (spreadAt[z.key] or 0) > (z.r and K.PATROL or K.RESPREAD) then spread(z, at) end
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
        busy[pad.key], away[pad.key] = nil, nil
      end)
    end
    pad.note, pad.busy = note[pad.key] or "Waiting", busy[pad.key] == true
  end
  S.squads, S.zones, S.pads = squads, list, pads
  -- one runway for everything: while a transport plane loads or waits for its group, the jets stay on the ground (they read G.BC_RUNWAY)
  local loading = false
  for _, p in ipairs(pads) do if p.plane and V.run and busy[p.key] and not away[p.key] and (unusable[p.key] or 0) < 3 then loading = true end end
  runwaySince = loading and (runwaySince or os.clock()) or nil
  if loading and os.clock() - runwaySince < K.RUNWAY_MAX then G.BC_RUNWAY = math.max(G.BC_RUNWAY or 0, os.clock() + 5) end
  local chosen = {}
  for _, z in ipairs(list) do if ticked(z.key) then chosen[#chosen + 1] = z end end
  G.BC_ZONES = { at = os.clock(), list = chosen }   -- the jets of the Attack part help here
  local flying, helis = 0, {}
  for _, n in pairs(inflight) do flying += math.max(n, 0) end
  for _, h in ipairs(workspace:FindFirstChild("Helicopters") and workspace.Helicopters:GetChildren() or {}) do
    if attr(h, "OwnerUserId") == lp.UserId and (attr(h, "HeliKind") == "MV22B" or K.PLANES[attr(h, "HeliKind")]) and attr(h, "HeliMode") ~= "Parked" then helis[#helis + 1] = posOf(h) end
  end
  S.helis = helis
  local held = ("%d of %d chosen zones are yours"):format(doneN, onN)
  S.line = not V.run and S.stopped or (V.run and "Capturing. " or (flying > 0 and "Stopped, last flights finishing. " or "Stopped. ")) .. (onN > 0 and held or "No zone chosen yet")
    .. (flying > 0 and V.run and (", %d in flight"):format(math.ceil(flying)) or "")
end
task.spawn(function()
  while current() do
    local ok, err = pcall(tick)
    if not ok then log("ERROR: " .. tostring(err)) S.line = "Error: " .. tostring(err) end
    task.wait(K.TICK)
  end
  G.BC_CAPTURING, G.BC_RUNWAY = nil, nil
  log("auto capture Osprey berhenti")
end)

end
function group.start.map()
local UI = { at = group.ui("map") }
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
  G.BC_RELOAD["war.lua"] = true
  if not G.BC_UTIL and not G.BC_UTIL_LOADING then
    G.BC_UTIL_LOADING = true
    task.spawn(function()
      pcall(function() loadstring(game:HttpGet("https://raw.githubusercontent.com/AnotherUserU/bc-datamine/main/util.lua"))() end)
      G.BC_UTIL_LOADING = nil
    end)
  end
end
local G = (getgenv and getgenv()) or _G
for _, key in ipairs({ "BC_HUB", "BC_ESP_INT", "BC_CAPTURE", "BC_SHUFFLE" }) do
  for _, env in ipairs({ G, _G }) do
    if env[key] then pcall(env[key].stop) env[key] = nil end
  end
end
local GUI_PARENT = (gethui and gethui()) or game:GetService("CoreGui")
local RUN_ID = ("%04x"):format(math.random(0, 0xffff))
local K = {}                     -- konstanta (dikumpulkan: batas 200 local per fungsi di Luau)
GUI_PARENT:SetAttribute("BCHubRun", RUN_ID)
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
local function current() return alive and GUI_PARENT:GetAttribute("BCHubRun") == RUN_ID end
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
local afk = { on = false, count = 0 }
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
local function unitEsp()
-- Build and Conquer: unit ESP. Squads (troops), ground vehicles, helicopters/jets and ships, with owner,
-- type and distance. Recon Squads and Ranger Teams (stealth units the game hides from enemies: no name tag,
-- faded model) are shown in magenta with a bigger tag.
-- READ ONLY: only draws local tags, sends nothing to the server. Units the server does not send to your
-- client at all (far away, fog of war) cannot be shown.
-- Run once = on, run again = off.
-- Options (set before running):
--   getgenv().BCUnitLang = "id"        Indonesian text
--   getgenv().BCUnitShowMine = true    also tag your own units (default: only others)
if game.GameId ~= 10757247806 and game.PlaceId ~= 128932993700586 then return end

local G = getgenv()
local TEXTS = {
  en = { off = "bc_unitesp: off", on = "bc_unitesp: on. Magenta = Recon/Ranger, red = enemy, blue = ally, green = yours. Run again to turn off.",
    summary = "bc_unitesp: %d units tagged (%d recon/ranger)", you = "you", npc = "NPC" },
  id = { off = "bc_unitesp: mati", on = "bc_unitesp: nyala. Magenta = Recon/Ranger, merah = musuh, biru = sekutu, hijau = milikmu. Jalankan lagi untuk mematikan.",
    summary = "bc_unitesp: %d unit ditandai (%d recon/ranger)", you = "kamu", npc = "NPC" },
}
local T = TEXTS[G.BCUnitLang] or TEXTS.en

local FOLDER_NAME = "BCUnitEspTags"
local function clearTags()
  local old = workspace:FindFirstChild(FOLDER_NAME)
  if old then old:Destroy() end
end
if G.BCUnitRun then
  G.BCUnitRun = nil
  clearTags()
  print(T.off)
  return
end
clearTags()
local RUN_ID = {}
G.BCUnitRun = RUN_ID

local RS = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local lp = Players.LocalPlayer
local SquadCatalog = require(RS:WaitForChild("SquadCatalog"))
local okVisual, Visual = pcall(function() return require(RS:WaitForChild("VehicleVisualState", 10)) end)

local SCAN_SECONDS = 1
local PRINT_EVERY_SECONDS = 15
local MAX_DISTANCE, FAR_DISTANCE = 3000, 20000   -- far: while "See the middle from here" is on
local UNITS_PER_FRAME, REVEAL_DISTANCE = 60, 1500   -- reveal: farther away the label alone is enough
local SHOW_MINE = G.BCUnitShowMine == true
local FOLDERS = { "Squads", "MilitaryTrucks", "Helicopters", "Ships" }
local COLORS = {
  stealth = Color3.fromRGB(255, 70, 230),
  enemy = Color3.fromRGB(255, 70, 60),
  ally = Color3.fromRGB(80, 160, 255),
  mine = Color3.fromRGB(90, 230, 120),
}

local function idSet(attr)
  local set = {}
  for id in tostring(lp:GetAttribute(attr) or ""):gmatch("%d+") do set[tonumber(id)] = true end
  return set
end

local function anchorPart(model)
  if model.PrimaryPart then return model.PrimaryPart end
  return model:FindFirstChildWhichIsA("BasePart", true)
end

-- The game makes enemies that none of your units sees fully transparent and stops moving their vehicles on screen
-- (RemoteVehicleCulling), except while the missile camera is open. Undo that, on your screen only.
local function reveal(model, probe)
  if probe.LocalTransparencyModifier < 0.95 then return end
  if okVisual then pcall(Visual.SetSuspended, model, false) end
  for _, d in ipairs(model:GetDescendants()) do
    if (d:IsA("BasePart") or d:IsA("Decal")) and d.LocalTransparencyModifier >= 0.95 then d.LocalTransparencyModifier = 0 end
  end
end

local function describe(model)
  local squadId = model:GetAttribute("SquadId")
  if squadId then
    local item = SquadCatalog.Get and SquadCatalog.Get(squadId)
    local stealth = model:GetAttribute("Stealth") ~= nil or (item and item.stealth ~= nil)
    return (item and item.displayName) or tostring(squadId), stealth
  end
  local kind = model:GetAttribute("VehicleKind") or model:GetAttribute("HeliKind") or model:GetAttribute("ShipKind") or model:GetAttribute("Kind")
  return tostring(kind or model.Name), model:GetAttribute("Stealth") ~= nil
end

local function ownerText(model)
  local owner = model:GetAttribute("OwnerUserId")
  if owner == lp.UserId then return T.you end
  local player = owner and Players:GetPlayerByUserId(owner)
  if player then return player.Name end
  return model:GetAttribute("OwnerName") or (model:GetAttribute("Faction") and T.npc) or "?"
end

local function relation(model, allies)
  local owner = model:GetAttribute("OwnerUserId")
  if owner == lp.UserId then return "mine" end
  if model:GetAttribute("Faction") == "Defender" or (owner and allies[owner]) then return "ally" end
  return "enemy"
end

local tags = {} -- model -> { gui, label, part, kind, stealth, owner, text, color, hiddenAt }
local folder = Instance.new("Folder")
folder.Name = FOLDER_NAME
folder.Parent = workspace

local function makeTag(part, stealth)
  local gui = Instance.new("BillboardGui")
  gui.Adornee = part
  gui.AlwaysOnTop = true
  gui.Size = stealth and UDim2.fromOffset(240, 20) or UDim2.fromOffset(220, 16)
  gui.StudsOffset = Vector3.new(0, 4, 0)
  local label = Instance.new("TextLabel")
  label.Size = UDim2.fromScale(1, 1)
  label.BackgroundTransparency = 1
  label.TextStrokeTransparency = 0.2
  label.Font = Enum.Font.GothamBold
  label.TextSize = stealth and 15 or 12   -- a fixed size: working out the size of every label again and again was the slow part
  label.Parent = gui
  gui.Parent = folder
  return { gui = gui, label = label, part = part }
end

-- whose units: chosen in the panel (G.BC_ESP_WHO, 0 = computer nations), nobody chosen = everyone
local function chosen(model)
  local who = G.BC_ESP_WHO
  if type(who) ~= "table" or next(who) == nil then return true end
  local owner = tonumber(model:GetAttribute("OwnerUserId")) or 0
  return who[owner > 0 and owner or 0] == true
end

local function scan()
  local allies = idSet("AlliedUserIds")
  for id in pairs(idSet("CoopLinks")) do allies[id] = true end   -- co-op partners
  local root = lp.Character and lp.Character:FindFirstChild("HumanoidRootPart")
  local camera = workspace.CurrentCamera
  local cam = camera and camera.CFrame.Position or Vector3.zero
  local eye = root and root.Position or cam
  local limit = G.BC_MIDVIEW and FAR_DISTANCE or MAX_DISTANCE
  local seen, count, stealthCount, looked = {}, 0, 0, 0
  for _, name in ipairs(FOLDERS) do
    local container = workspace:FindFirstChild(name)
    for _, model in ipairs(container and container:GetChildren() or {}) do
      looked = looked + 1
      if looked % UNITS_PER_FRAME == 0 then task.wait() end
      if model.Parent and model:IsA("Model") and chosen(model) and model:GetAttribute("Destroyed") ~= true then
        local rel = relation(model, allies)
        local tag = tags[model]
        local part = (SHOW_MINE or rel ~= "mine") and (tag and tag.part.Parent and tag.part or anchorPart(model))
        local away = part and (part.Position - cam).Magnitude or math.huge
        if part and away <= limit then
          if rel ~= "mine" and away <= REVEAL_DISTANCE then reveal(model, part) end
          if not tag or tag.part ~= part then
            if tag then tag.gui:Destroy() end
            local kind, stealth = describe(model)
            tag = makeTag(part, stealth)
            tag.kind, tag.stealth, tag.owner = kind, stealth, ownerText(model)
            tags[model] = tag
          end
          seen[model] = true
          count = count + 1
          if tag.stealth then stealthCount = stealthCount + 1 end
          -- written only when something changed; far away the distance moves in bigger steps
          local distance = (part.Position - eye).Magnitude
          local step = distance < 500 and 10 or 100
          local text = ("%s%s | %s | %dm"):format(tag.stealth and "!! " or "", tag.kind, tag.owner, math.floor(distance / step + 0.5) * step)
          local color = tag.stealth and COLORS.stealth or COLORS[rel]
          if tag.text ~= text then tag.text = text tag.label.Text = text end
          if tag.color ~= color then tag.color = color tag.label.TextColor3 = color end
          if tag.limit ~= limit then tag.limit = limit tag.gui.MaxDistance = limit end
        end
      end
    end
  end
  for model, tag in pairs(tags) do
    if not seen[model] then
      tag.gui:Destroy()
      tags[model] = nil
    end
  end
  return T.summary:format(count, stealthCount)
end

task.spawn(function()
  local lastLine, lastPrint = nil, -math.huge
  while G.BCUnitRun == RUN_ID do
    local ok, line = pcall(scan)
    if not ok then
      warn("bc_unitesp: " .. tostring(line))
    elseif line ~= lastLine and os.clock() - lastPrint >= PRINT_EVERY_SECONDS then
      print(line)
      lastLine, lastPrint = line, os.clock()
    end
    task.wait(SCAN_SECONDS)
  end
  if folder.Parent then folder:Destroy() end
end)
print(T.on)

end
local UI = UI.at
-- PANEL. Only reads values; does not call game functions.
-- =====================================================================================================
local win
win = UI.window({ name = "BCHub", title = "Main Script", order = 50, x = 0.01, y = 0.08, w = 460, h = 640, conns = conns, current = current,
  keyFile = "bc_key_hub.txt", blocked = { Equals = true, Minus = true },
  tabs = { { "map", "Labels" }, { "missiles", "Mark for missiles" } },
  sub = function()
    if not unlocked then return "Locked" end
    local n = 0
    for _, v in pairs(esp.perKind or {}) do n += v end
    return ("%d enemy targets found"):format(n) .. (shuf.on and ", shuffling" or "") 
  end,
  lock = function()
    if G.BC_HUB_OPEN then unlocked = true end
    return not unlocked
  end,
  tick = function()
    if (esp.units or false) ~= (G.BCUnitRun ~= nil) then task.spawn(unitEsp) end   -- running it again switches it off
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

  p = win.page("map")
  s = p:section("Whose units and buildings", { help = function()
    local n = 0
    for _ in pairs(playerOn) do n += 1 end
    return n == 0 and "Everyone is shown. Tick players to see only them, that is much lighter" or n == 1 and "Only 1 player is shown" or ("Only %d players are shown"):format(n)
  end })
  s:list({ items = function()
    local rows = {}
    for _, id in ipairs(esp.playerIds) do
      rows[#rows + 1] = { title = id == 0 and "Computer nations" or playerName(id), side = esp.perPlayer[id] and esp.perPlayer[id] .. " targets" or "", check = playerOn[id] == true, click = function() playerOn[id] = not playerOn[id] or nil end }
    end
    return rows
  end })
  s:buttons({ { text = "Show everyone", kind = function() return next(playerOn) == nil and "off" or "plain" end, click = function() table.clear(playerOn) end } }, { when = function() return next(playerOn) ~= nil end })
  s = p:section("Unit ESP")
  s:toggle({ label = "Show troops, vehicles, helis and ships", find = "unit esp pasukan", help = "Name, owner and distance. Red enemy, blue ally, pink hidden recon", get = function() return esp.units end, click = function() esp.units = not esp.units end })
  s:toggle({ label = "See the middle from here", help = "Loads the units there without the missile camera. Turn it off if your own city starts to disappear", get = function() return G.BC_MIDVIEW == true end, click = function() G.BC_MIDVIEW = not G.BC_MIDVIEW end })
  s = p:section("Building labels")
  s:toggle({ label = "Show labels", help = "Marks enemy buildings and ships on your screen", get = function() return esp.show end, click = function() esp.show = not esp.show end })
  s:toggle({ label = "Show my own", get = function() return esp.mine end, click = function() esp.mine = not esp.mine end })
  s:toggle({ label = "Hide destroyed", get = function() return esp.hideDead end, click = function() esp.hideDead = not esp.hideDead end })
  s = p:section("What to mark", { help = "Also decides what the missile tab may target." })
  for _, c in ipairs(CATS) do
    s:toggle({ label = c.label, dot = c.color, help = function() return ("%d found"):format(esp.perKind[c.id] or 0) end, get = function() return c.on end, click = function() c.on = not c.on end })
  end
  s = p:section("Loading")
  s:toggle({ label = "Load far cities", find = "auto load all city muat semua kota", help = ("Refreshes every city each %d seconds"):format(K.STREAM_EVERY), get = function() return esp.stream end, click = function() esp.stream = not esp.stream end })
  s:action({ label = "Scan everything now", help = function() return esp.status .. ". Shortcut: -" end, text = "Scan", click = function() fullRescan() end })

  p = win.page("missiles")
  s = p:section("Mark targets", { help = "Open missile targeting in the game and choose the ammo. Then mark here. Air defence comes first, then hypersonic launchers." })
  s:action({ label = "Enemy base", help = function() local b = selectedBase() return b and b.name or "All bases" end, text = "Next", click = function()
    local list, idx = bases(), 0
    for i, b in ipairs(list) do if b.key == mis.baseKey then idx = i end end
    local nxt = list[idx + 1]
    mis.baseKey = nxt and nxt.key or nil
  end })
  s:field({ label = "Most targets to mark", help = "Empty = as many as fit", width = 90, placeholder = "auto", get = function() return mis.limit > 0 and mis.limit or "" end, set = function(t)
    local n = digits(t)
    mis.limit = (n and n > 0) and math.floor(n) or 0
    return mis.limit > 0 and mis.limit or ""
  end })
  s:toggle({ label = "Fill every slot", help = "Marks the same targets again when slots are left", get = function() return mis.fill end, click = function() mis.fill = not mis.fill end })
  s:buttons({ { text = function() return mis.busy and "Marking..." or "Mark targets  ( = )" end, kind = function() return mis.busy and "off" or "primary" end, click = function() mark() end } })
  s:note({ text = function() return mis.status end })

end
connect(UIS.InputBegan, function(i, processed)
  if processed or not current() or not unlocked then return end
  local k = i.KeyCode
  if k == Enum.KeyCode.Equals then
    mark()
  elseif k == Enum.KeyCode.Minus then
    fullRescan()
  end
end)
win.run()

local function stop()
  alive = false
  for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
  for m in pairs(entries) do dropEntry(m) end
  esp.units, G.BCUnitRun = false, nil
  hideOpt.on = false
  pcall(showAllBuildings)      -- gedung yang disembunyikan dikembalikan
  pcall(function() holder:Destroy() end)
  pcall(function() gui:Destroy() end)
end
G.BC_HUB = { stop = stop, show = function() win.visible = not win.visible end, shown = function() return win.visible end }

local function running() return current() and gui.Parent ~= nil end
local function waitUnlock() while running() and not unlocked do task.wait(0.5) end end

-- ===== loop kerja ESP (label 3D) =====
task.spawn(function()
  waitUnlock()
  local lastScan, lastStream = 0, os.clock()
  while running() do
    local now = os.clock()
    if #newOnes > 0 and now - (esp.newAt or 0) >= 1 then esp.newAt = now pcall(takeNew) end
    if esp.shipsDirty and now - (esp.shipAt or 0) >= 3 then   -- ships are few: all of them
      esp.shipsDirty, esp.shipAt = false, now
      local ships = workspace:FindFirstChild("Ships")
      for _, m in ipairs(ships and ships:GetChildren() or {}) do
        if not entries[m] and firstPart(m) then local e = shipEntry(m) if e then entries[m] = e end else esp.shipsDirty = esp.shipsDirty or not entries[m] end
      end
    end
    if esp.dirty and now - lastScan >= K.RESCAN_DEBOUNCE or now - lastScan > 1800 then
      esp.dirty, lastScan = false, now
      local ok, err = pcall(scan)
      if not ok then esp.status = "Scan ERR: " .. tostring(err) end
    end
    if esp.stream and now - lastStream >= K.STREAM_EVERY and not esp.scanning then
      lastStream = now
      task.spawn(function() streamAll() esp.dirty = true end)
    end
    if (esp.show or esp.shownLabels) and (now - (esp.drawnAt or 0) >= K.LABEL_EVERY or esp.shownLabels ~= esp.show) then esp.shownLabels, esp.drawnAt = esp.show, now pcall(updateLabels) end   -- one last time after switching off
    task.wait(K.ESP_EVERY)
  end
  stop()
end)



end
function group.start.intel()
local UI = { at = group.ui("intel") }
-- Build and Conquer: INTEL. What every player on this server owns. READ ONLY: the server sends these numbers to everyone
-- (attributes <Weapon>Total and Squad_<id> of the player), nothing is asked for or sent. Only used inside the War window.
if game.GameId ~= 10757247806 and game.PlaceId ~= 128932993700586 then return end
local G = (getgenv and getgenv()) or _G
if G.BC_INTEL then pcall(G.BC_INTEL.stop) G.BC_INTEL = nil end
local alive, conns = true, {}
local function current() return alive end
local GUI_PARENT = (gethui and gethui()) or game:GetService("CoreGui")
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local lp = Players.LocalPlayer
local GROUPS = {   -- key, title, categories of the game
  { "shield", "Interceptors", { Interceptors = true } }, { "missile", "Missiles", { Missiles = true } }, { "drone", "Drones", { Drones = true } },
  { "air", "Aircraft", { Helicopters = true } }, { "ship", "Ships", { Naval = true } }, { "land", "Vehicles and artillery", { Vehicles = true, Artillery = true } },
  { "troop", "Troops", {} }, { "gun", "Small arms", { Firearms = true } } }
local SMALL = { StingerMissile = true }   -- stops drones and cruise missiles only: listed, but not counted as defence against missiles
-- S.items = { { name, attr, group, small } } from the game's own lists; S.players = what the panel shows, best target first
local S = { items = nil, err = nil, players = {}, me = nil }
local V = { pick = nil, sort = "easy" }

local SUMS = { WeaponTotal = true, SquadTotal = true, SquadDeployedTotal = true }   -- only add up the others
local function words(k) return (k:gsub("Total$", ""):gsub("Stored$", ""):gsub("(%l)(%u)", "%1 %2"):gsub("(%a)(%d)", "%1 %2")) end
local function read(p)   -- one player's numbers
  local r = { id = p.UserId, user = p.Name, n = {}, sum = { shield = 0, missile = 0, drone = 0, air = 0, ship = 0, land = 0, troop = 0, gun = 0 } }
  local country = tostring(p:GetAttribute("CountryName") or "")
  r.name = country ~= "" and country or p.DisplayName
  for i, it in ipairs(S.items) do
    local n = tonumber(p:GetAttribute(it.attr)) or 0
    r.n[i] = n
    if not it.small then r.sum[it.group] += n end
  end
  r.other, r.city = {}, {}   -- name -> number
  for k, v in pairs(p:GetAttributes()) do   -- whatever the game's lists do not name
    if tonumber(v) and not S.known[k] and not SUMS[k] then
      if k:find("Total$") then r.other[words(k)] = tonumber(v) elseif k:find("Stored$") then r.city[words(k)] = tonumber(v) end
    end
  end
  local stats = p:FindFirstChild("leaderstats")
  for _, c in ipairs(stats and stats:GetChildren() or {}) do
    local n = c:IsA("ValueBase") and tonumber(c.Value)
    if n then r.city[words(c.Name)] = n end
  end
  local money = stats and stats:FindFirstChild("Money")
  r.money = money and tonumber(money.Value) or nil
  return r
end
local function rate(r, me)   -- interceptors against everything I could fire
  if r.sum.shield == 0 then return "Open", 0 end
  local x = r.sum.shield / math.max(me.sum.missile + me.sum.drone, 1)
  return x < 0.25 and "Easy" or x < 1 and "Fair" or "Hard", x
end
local function refresh()   -- panel thread, every 2 seconds while the page is open
  if not S.items then return end
  local friends = "," .. tostring(lp:GetAttribute("AlliedUserIds") or "") .. "," .. tostring(lp:GetAttribute("CoopLinks") or "") .. ","
  local me, list = read(lp), {}
  for _, p in ipairs(Players:GetPlayers()) do
    if p ~= lp then
      local r = read(p)
      r.friend = friends:find("," .. p.UserId .. ",", 1, true) ~= nil
      r.rate = rate(r, me)
      list[#list + 1] = r
    end
  end
  local function key(r) return V.sort == "threat" and -(r.sum.missile + r.sum.drone) or V.sort == "air" and -r.sum.air or V.sort == "rich" and -(r.money or 0) or r.sum.shield end
  table.sort(list, function(a, b) local x, y = key(a), key(b) if x ~= y then return x < y end return a.name < b.name end)
  S.me, S.players = me, list
end
local UI = UI.at
-- ===== panel =====
local win
do
  local function commas(n)
    return (tostring(math.floor(n + 0.5)):reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", ""))
  end
  local function short(n) return n >= 1e9 and ("%.1fB"):format(n / 1e9) or n >= 1e6 and ("%.1fM"):format(n / 1e6) or n >= 1e4 and ("%.0fk"):format(n / 1e3) or commas(n) end
  local function chosen() for _, r in ipairs(S.players) do if r.id == V.pick then return r end end end
  local function listing() return chosen() == nil end
  win = UI.window({ name = "BCIntel", title = "Intel", order = 61, conns = conns, current = current, keyFile = "bc_key_intel.txt",
    sub = function() return S.err and "Could not read the game's lists" or ("%d players on this server"):format(#S.players) end,
    tick = function()
      if not win.visible or V.at and os.clock() - V.at < 2 and V.sorted == V.sort then return end
      V.at, V.sorted = os.clock(), V.sort
      refresh()
    end })
  local p = win.page()
  -- everybody
  local s = p:section("What everyone owns", { find = "intel stok stock espionage musuh interceptor", when = listing, help = "Live, no espionage needed. Click a country for the full list." })
  s:choice({ options = { { "easy", "Weakest first" }, { "threat", "Most missiles" }, { "air", "Most aircraft" }, { "rich", "Richest" } }, cols = 2, get = function() return V.sort end, pick = function(k) V.sort = k end })
  local function rows(friend)
    local out = {}
    for _, r in ipairs(S.players) do
      if r.friend == friend then
        out[#out + 1] = { title = r.name, side = friend and "@" .. r.user or r.rate, click = function() V.pick = r.id end,
          sub = V.sort == "rich" and ("@%s.  $%s"):format(r.user, short(r.money or 0)) or ("%s interceptors, %s missiles, %s drones, %s aircraft"):format(short(r.sum.shield), short(r.sum.missile), short(r.sum.drone), short(r.sum.air)) }
      end
    end
    return out
  end
  s:list({ empty = "Nobody else is here", emptyHelp = function() return S.items == nil and not S.err and "Reading the lists" or "" end, items = function() return rows(false) end })
  s:note({ when = function() return S.me ~= nil end, text = function()
    return ("Open: no interceptors. Easy, Fair, Hard: their interceptors against your %s missiles and drones. Guns and Stingers do not count."):format(short(S.me.sum.missile + S.me.sum.drone))
  end })
  p:section("Allies", { when = function() return listing() and #rows(true) > 0 end }):list({ items = function() return rows(true) end })
  -- one country
  s = p:section(function() local r = chosen() return r and r.name or "" end, { when = function() return not listing() end, help = function()
    local r = chosen()
    return r and ("@%s%s. Next to each number: what you have."):format(r.user, r.money and ", $" .. short(r.money) or "") or ""
  end })
  s:buttons({ { text = "Back", click = function() V.pick = nil end },
    { text = "Attack this country", when = function() local r = chosen() return r ~= nil and not r.friend end, click = function()   -- only chooses it there, nothing is fired
      G.BC_WANT_ENEMY = V.pick
      G.BC_JUMP = { gui = "BCWar", section = "attack", page = "attack", title = "Enemy" }
    end } })
  for _, g in ipairs(GROUPS) do
    local function items()
      local r, out = chosen(), {}
      if not (r and S.me and S.items) then return out end
      for i, it in ipairs(S.items) do
        if it.group == g[1] and r.n[i] > 0 then out[#out + 1] = { title = it.name, side = ("%s   you %s"):format(commas(r.n[i]), commas(S.me.n[i])) } end
      end
      return out
    end
    p:section(g[2], { when = function() return not listing() and (g[1] == "shield" or g[1] == "missile" or #items() > 0) end, help = function()
      local r = chosen()
      return r and ("%s in total, you %s"):format(commas(r.sum[g[1]]), commas(S.me.sum[g[1]])) or ""
    end }):list({ empty = "None", items = items })
  end
  for _, g in ipairs({ { "other", "Other stock" }, { "city", "City and resources" } }) do
    local function items()
      local r, out = chosen(), {}
      if not (r and S.me) then return out end
      for name, n in pairs(r[g[1]]) do if n > 0 then out[#out + 1] = { title = name, side = ("%s   you %s"):format(n >= 1e7 and short(n) or commas(n), S.me[g[1]][name] and short(S.me[g[1]][name]) or "0") } end end
      table.sort(out, function(a, b) return a.title < b.title end)
      return out
    end
    p:section(g[2], { when = function() return not listing() and #items() > 0 end }):list({ items = items })
  end
end
win.run()
G.BC_INTEL = { stop = function()
  alive = false
  for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
end }
task.spawn(function()   -- the game's lists: its modules are only touched in this thread
  local ok, err = pcall(function()
    local Orders, Squads = require(RS:WaitForChild("WeaponOrders", 20)), require(RS:WaitForChild("SquadCatalog", 20))
    local items = {}
    for _, o in ipairs(Orders.GetOrderedItems()) do
      for _, g in ipairs(GROUPS) do
        if g[3][o.category or "Firearms"] and (o.totalAttribute or o.outputAttribute) then
          items[#items + 1] = { name = o.displayName or o.id, attr = o.totalAttribute or o.id .. "Total", group = g[1], small = SMALL[o.id] }
        end
      end
    end
    for _, q in ipairs(Squads.GetOrderedItems()) do items[#items + 1] = { name = q.displayName or q.id, attr = "Squad_" .. q.id, group = "troop" } end
    S.known = {}
    for _, it in ipairs(items) do S.known[it.attr] = true end
    S.items = items
  end)
  if not ok then S.err = tostring(err) end
end)

end
G.BC_WAR = { show = function() group.visible = not group.visible end, shown = function() return group.visible end, stop = function()
  for _, k in ipairs({ "BC_ATTACK", "BC_OSPREY", "BC_HUB", "BC_INTEL" }) do if G[k] then pcall(G[k].stop) G[k] = nil end end
  alive = false
  for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
  pcall(function() group.gui:Destroy() end)
end }
group.run()
