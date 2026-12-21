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
-- diagnosa pemadam & polisi ikut jalan (read only, log bc_dispatch_log.txt; auto-reload sesudah rejoin)
if not G.BC_DISPATCHPROBE then
  task.spawn(function()
    pcall(function() loadstring(game:HttpGet("https://raw.githubusercontent.com/AnotherUserU/bc-datamine/main/dispatchprobe.lua"))() end)
  end)
end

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
