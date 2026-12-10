-- Build and Conquer: PEMECAH GUDANG, AA, MISSILE. INTERNAL (Potassium).
-- Memindah gedung (tool Move game: RelocateBuilding) mengikuti rencana bc_pecah.json: apartemen minggir dulu, gudang masuk,
-- lalu AA dan drone disebar. TIDAK menghapus apa pun. Bisa dilanjutkan: progres dibaca dari gedung yang benar-benar berdiri.
-- Plot disimpan otomatis (bc_plot_simpan.json) sebelum pemindahan pertama; ROLLBACK mengembalikan semuanya.
-- COBA 1 = satu langkah lalu berhenti. Kalau gedung pindah ke titik yang salah, langsung berhenti. PVP harus mati.
-- Setelah selesai semua: bc_blueprint.json diganti versi pecah (yang lama dicadangkan), supaya builder tidak mengembalikan.
-- Thread: tombol hanya mengubah bendera; panel diperbarui thread panel; pemindahan di thread kerja. Log: bc_pecah_log.txt
if game.GameId ~= 10757247806 and game.PlaceId ~= 128932993700586 then return end
local G = (getgenv and getgenv()) or _G
if G.BC_PECAH then pcall(G.BC_PECAH.stop) G.BC_PECAH = nil end
local GUI_PARENT = (gethui and gethui()) or game:GetService("CoreGui")
local RUN_ID = ("%04x"):format(math.random(0, 0xffff))
G.BCPecahRun = RUN_ID
for _, old in ipairs(GUI_PARENT:GetChildren()) do
  if old.Name == "BCPecah" then old:Destroy() end
end
if not game:IsLoaded() then game.Loaded:Wait() end
local RS, Http = game:GetService("ReplicatedStorage"), game:GetService("HttpService")
local lp = game:GetService("Players").LocalPlayer
local Placed = workspace:WaitForChild("PlacedRoads")
local Move = RS:WaitForChild("BuildPlacementRemotes"):WaitForChild("RelocateBuilding", 15)
local K = { PLAN = "bc_pecah.json", PLANS = { "bc_pecah.json", "bc_pecah_teman.json" }, LOG = "bc_pecah_log.txt", STATE = "bc_bpbuild_state.json", P = 600, NEAR = 0.7, WAIT = 6, GAP = 0.15,
  TRIES = 3, ROUNDS = 6, STABLE = 8,
  SAVE = "bc_plot_simpan.json", JOURNAL = "bc_pecah_jurnal.json", BP = "bc_blueprint.json", BP_OLD = "bc_blueprint_sebelum_pecah.json" }
local alive, conns = true, {}
local function current() return alive and G.BCPecahRun == RUN_ID end
local V = { mode = "diam", status = "Menyiapkan...", done = 0, total = 0, skip = 0, log = {} }
local lines = {}
local function note(fmt, ...)
  local s = os.date("%H:%M:%S ") .. fmt:format(...)
  lines[#lines + 1] = s
  table.insert(V.log, 1, s)
  while #V.log > 6 do table.remove(V.log) end
  pcall(writefile, K.LOG, table.concat(lines, string.char(10)) .. string.char(10))
end

-- ===== MESIN =====
local plan, state, plot, half
local function load()
  K.SAVE, K.JOURNAL = "bc_plot_simpan.json", "bc_pecah_jurnal.json"
  local ok, err = pcall(function() plan = Http:JSONDecode(readfile(K.PLAN)) end)
  if not ok then return "File " .. K.PLAN .. " tidak ada / rusak: " .. tostring(err) end
  if plan.coord == "plot" then
    -- rencana dari pendataan plot (bukan blueprint): koordinat langsung, file simpanan dipisah per kota
    state = { rot = 0, mirror = false, known = plan.known }
    if type(plan.tag) == "string" and plan.tag:match("^%w+$") then
      K.SAVE, K.JOURNAL = "bc_plot_simpan_" .. plan.tag .. ".json", "bc_pecah_jurnal_" .. plan.tag .. ".json"
    end
  else
    ok, err = pcall(function() state = Http:JSONDecode(readfile(K.STATE)) end)
  end
  if not ok or not tonumber(state.rot) then return "Arah blueprint tidak terbaca (" .. K.STATE .. ")" end
  if not Move then return "Remote RelocateBuilding tidak ada (game di-update?)" end
  for _, p in ipairs(workspace:WaitForChild("Plots"):GetChildren()) do
    if p:IsA("BasePart") and p:GetAttribute("OwnerUserId") == lp.UserId then plot = p end
  end
  if not plot then return "Plot belum ditemukan" end
  half = plot.Size * 0.5
  return nil
end
-- koordinat blueprint -> plot (sama dengan Automatic Building)
local function toPlot(u, v)
  if state.mirror then u = K.P - u end
  for _ = 1, math.floor(state.rot / 90) % 4 do u, v = K.P - v, u end
  return u, v
end
local function toWorld(u, v)
  return plot.CFrame:PointToWorldSpace(Vector3.new(u - half.X, 0, v - half.Z))
end
local function locate(m)
  local x, z = tonumber(m:GetAttribute("RoadGridX")), tonumber(m:GetAttribute("RoadGridZ"))
  if not (x and z) then return nil end
  local p = plot.CFrame:PointToObjectSpace(Vector3.new(x, 0, z))
  return p.X + half.X, p.Z + half.Z
end
-- indeks gedungku per jenis
local own, fresh, reply = {}, {}, nil
local function isMine(m) return m:GetAttribute("PlacementOwnerUserId") == lp.UserId end
local function scan()
  own = {}
  local n = 0
  for _, m in ipairs(Placed:GetChildren()) do
    if isMine(m) then
      local t = m:GetAttribute("RoadTemplateName")
      local u, v = locate(m)
      if t and u then
        own[t] = own[t] or {}
        own[t][m] = { u = u, v = v }
        n = n + 1
      end
    end
  end
  return n
end
local function find(t, u, v)
  for m, p in pairs(own[t] or {}) do
    if m.Parent == Placed and math.abs(p.u - u) <= K.NEAR and math.abs(p.v - v) <= K.NEAR then return m, p end
  end
end
-- ===== SIMPAN & ROLLBACK =====
-- SIMPAN = foto semua gedungku (jenis, titik, putaran) + salinan blueprint. Dibuat SEKALI sebelum pemindahan pertama dan
-- tidak pernah ditimpa. JURNAL = tiap pemindahan yang benar-benar terjadi (titik & putaran asli), dipakai mundur.
local journal = {}
local function saveJournal()
  return pcall(function() writefile(K.JOURNAL, Http:JSONEncode(journal)) end)
end
local function loadJournal()
  local ok, d = pcall(function() return Http:JSONDecode(readfile(K.JOURNAL)) end)
  if ok and type(d) == "table" then journal = d end
end
local function snapshot()
  local list = {}
  for t, l in pairs(own) do
    for m, p in pairs(l) do
      list[#list + 1] = { t = t, u = math.floor(p.u * 100 + 0.5) / 100, v = math.floor(p.v * 100 + 0.5) / 100,
        r = tonumber(m:GetAttribute("RoadRotationDegrees")) or 0 }
    end
  end
  return list
end
-- nil = berhasil, selain itu alasan gagal
local function savePlot()
  if isfile and isfile(K.SAVE) then
    local ok, d = pcall(function() return Http:JSONDecode(readfile(K.SAVE)) end)
    if not ok or type(d) ~= "table" or type(d.list) ~= "table" then return "simpanan lama rusak (" .. K.SAVE .. ")" end
    V.saved = ("%s, %d gedung"):format(tostring(d.at), #d.list)
    return nil
  end
  scan()
  local list = snapshot()
  local at = os.date("%Y-%m-%d %H:%M:%S")
  local ok, err = pcall(function()
    if plan.coord ~= "plot" and not (isfile and isfile(K.BP_OLD)) then writefile(K.BP_OLD, readfile(K.BP)) end
    writefile(K.SAVE, Http:JSONEncode({ at = at, rot = state.rot, mirror = state.mirror, list = list }))
    local back = Http:JSONDecode(readfile(K.SAVE))
    assert(#back.list == #list, "isi file tidak lengkap")
  end)
  if not ok then return "gagal menyimpan: " .. tostring(err) end
  V.saved = ("%s, %d gedung"):format(at, #list)
  note("plot disimpan: %d gedung -> %s", #list, K.SAVE)
  return nil
end
-- bandingkan plot sekarang dengan simpanan
local function compare()
  local ok, d = pcall(function() return Http:JSONDecode(readfile(K.SAVE)) end)
  if not ok then return "belum ada simpanan" end
  scan()
  local miss, first = 0, nil
  for _, b in ipairs(d.list) do
    if not find(b.t, b.u, b.v) then
      miss = miss + 1
      first = first or ("%s (%.1f,%.1f)"):format(b.t, b.u, b.v)
    end
  end
  return ("%d dari %d gedung di titik simpanan%s"):format(#d.list - miss, #d.list, first and (", beda: " .. first) or "")
end
-- satu pemindahan: "selesai" | "dilewati" | "gagal" | "salah"
local function moveCore(t, fu, fv, tu, tv, spin, back, face)
  local op = { t = t, rot = spin }
  local m, at = find(t, fu, fv)
  if not m then return find(t, tu, tv) and "selesai" or "dilewati" end
  -- putar di tempat: titik sama, yang dicek arahnya
  local same = math.abs(fu - tu) < 0.3 and math.abs(fv - tv) < 0.3
  -- mundur: titik asal masih berisi = memang belum kembali. maju: tujuan sudah terisi = sudah beres
  if not back and not same and find(t, tu, tv) then return "selesai" end
  local r0 = tonumber(m:GetAttribute("RoadRotationDegrees")) or 0
  local w = toWorld(tu, tv)
  local okP, pv = pcall(m.GetPivot, m)
  local rot = back or face or (r0 + (op.rot or 0)) % 360
  if same and r0 % 360 == rot % 360 then return "selesai" end
  local function rotOk(c) return not same or (tonumber(c:GetAttribute("RoadRotationDegrees")) or 0) % 360 == rot % 360 end
  local function finish()
    if not back then
      journal[#journal + 1] = { t = t, u0 = at.u, v0 = at.v, r0 = r0, u = tu, v = tv }
      local okJ, errJ = saveJournal()
      V.journalErr = not okJ and tostring(errJ) or nil
    end
    return "selesai"
  end
  table.clear(fresh)
  reply = nil
  own[op.t][m] = nil
  if not pcall(Move.FireServer, Move, m, Vector3.new(w.X, okP and pv.Position.Y or w.Y, w.Z), rot) then return "gagal" end
  local t0 = os.clock()
  while os.clock() - t0 < K.WAIT and current() do
    -- server mengganti model lama dengan yang baru, atau memindah model yang sama: dua-duanya dicek
    for _, c in ipairs({ m, table.unpack(fresh) }) do
      if c.Parent == Placed and c:GetAttribute("RoadTemplateName") == op.t and isMine(c) then
        local u, v = locate(c)
        if u and math.abs(u - tu) <= K.NEAR and math.abs(v - tv) <= K.NEAR and rotOk(c) then
          own[op.t][c] = { u = u, v = v }
          return finish()
        end
      end
    end
    task.wait(0.05)
  end
  -- belum sampai: pastikan keadaannya sebelum memutuskan
  scan()
  if same then
    local c = find(op.t, tu, tv)
    if c and rotOk(c) then return finish() end
    return "gagal"
  end
  if find(op.t, fu, fv) then return "gagal" end
  if find(op.t, tu, tv) then return finish() end
  -- mendarat di titik lain: tetap dicatat di jurnal supaya rollback bisa mengembalikannya
  for _, c in ipairs({ m, table.unpack(fresh) }) do
    if not back and c.Parent == Placed and c:GetAttribute("RoadTemplateName") == op.t and isMine(c) then
      local u, v = locate(c)
      if u then
        journal[#journal + 1] = { t = t, u0 = at.u, v0 = at.v, r0 = r0, u = u, v = v }
        saveJournal()
        note("%s mendarat di (%.1f,%.1f), diminta (%.1f,%.1f)", t, u, v, tu, tv)
        break
      end
    end
  end
  return "salah"
end
local function stock(m)
  local n = 0
  for k, v in pairs(m:GetAttributes()) do
    if type(v) == "number" and k:find("Stored$") then n = n + v end
  end
  return n
end
-- langkah ini sudah beres sebelum dikirim? (putar di tempat: arahnya juga harus sudah benar)
local function already(op)
  local m = find(op.t, toPlot(op.to[1], op.to[2]))
  if not m then return false end
  if op.face then return (tonumber(m:GetAttribute("RoadRotationDegrees")) or 0) % 360 == op.face % 360 end
  return true
end
local function moveOne(op)
  local tu, tv = toPlot(op.to[1], op.to[2])
  local fu, fv = toPlot(op.from[1], op.from[2])
  local before = find(op.t, fu, fv)
  local had = before and stock(before) or 0
  local r = moveCore(op.t, fu, fv, tu, tv, op.rot, nil, op.face)
  if r ~= "selesai" or had <= 0 then return r end
  -- gudang berisi: isinya harus ikut pindah. Model baru butuh waktu sebelum atributnya sampai.
  local t0, now = os.clock(), 0
  repeat
    local m = find(op.t, tu, tv)
    now = m and stock(m) or 0
    if now < had * 0.9 then task.wait(0.1) end
  until now >= had * 0.9 or os.clock() - t0 > 5 or not current()
  if now < had * 0.9 and current() then
    V.mode = "diam"
    note("BERHENTI: isi %s turun dari %d ke %d setelah pindah", op.t, had, now)
  end
  return r
end
local function pvp() return lp:GetAttribute("PvpEnabled") == true end
local function ready(n)
  return n >= math.floor((tonumber(state.known) or 0) * 0.3) and n > 0
end
-- tahap 1 (gudang) harus urut; tahap 2 (AA & drone) boleh berputar, yang terhalang dicoba lagi belakangan
local ROLL = {}      -- penanda: user minta rollback di tengah jalan
local function waitGo()
  if V.mode == "mundur" and not V.rolling then error(ROLL, 0) end
  if V.mode == "diam" and V.rolling then return false end
  if V.journalErr then V.mode = "diam" note("BERHENTI: jurnal gagal disimpan: %s", V.journalErr) V.journalErr = nil end
  while current() and (V.mode == "diam" or pvp()) do
    V.status = pvp() and V.mode ~= "diam" and "Matikan PVP dulu, gedung tidak bisa dipindah." or
      ("Siap. %d dari %d langkah beres."):format(V.done, V.total)
    task.wait(0.2)
    if V.mode == "mundur" and not V.rolling then error(ROLL, 0) end
  end
  return current()
end
local function after()
  if V.mode == "coba" then V.mode = "diam" note("COBA 1 selesai, berhenti. Lihat hasilnya dulu.") end
end
local function halt(fmt, ...)
  V.mode = "diam"
  V.halted = fmt:format(...)
  note("BERHENTI: %s", V.halted)
end
-- mundur: jurnal dari yang terakhir. Yang terhalang dicoba lagi di putaran berikutnya.
local function rollback()
  V.done, V.total, V.skip = 0, #journal, 0
  note("ROLLBACK %d pemindahan", #journal)
  for round = 1, K.ROUNDS do
    local moved = 0
    for i = #journal, 1, -1 do
      local j = journal[i]
      if not waitGo() then return end
      if V.mode ~= "mundur" then return end
      V.status = ("ROLLBACK putaran %d: %d/%d, %s"):format(round, V.done, V.total, j.t)
      -- balasan hilang: ulang di tempat, karena langkah sebelumnya menunggu langkah ini
      local r
      for _ = 1, 2 do
        r = moveCore(j.t, j.u, j.v, j.u0, j.v0, 0, j.r0)
        if r ~= "gagal" or V.mode ~= "mundur" then break end
      end
      if r == "selesai" then
        V.done, moved = V.done + 1, moved + 1
        table.remove(journal, i)
        saveJournal()
        task.wait(K.GAP)
      elseif r == "salah" then
        halt("rollback: %s pindah ke titik yang tidak diminta", j.t)
        return
      elseif r == "dilewati" then
        V.skip = V.skip + 1
        note("rollback: %s (%.1f,%.1f) tidak berdiri lagi", j.t, j.u, j.v)
        table.remove(journal, i)
        saveJournal()
      end
    end
    if #journal == 0 or moved == 0 then break end
  end
  if #journal == 0 and plan.coord ~= "plot" then
    local ok, err = pcall(function() if isfile and isfile(K.BP_OLD) then writefile(K.BP, readfile(K.BP_OLD)) end end)
    if not ok then note("blueprint lama TIDAK dikembalikan: %s", tostring(err)) end
  end
  V.mode, V.rolled = "diam", true
  V.status = ("ROLLBACK selesai: %d kembali, %d tidak bisa, %d sudah tidak berdiri. %s"):format(V.done, #journal, V.skip, compare())
  V.final = V.status
  note("%s", V.status)
end
local function run()
  local bad, streak = {}, 0
  for i, op in ipairs(plan.seq) do
    local tries = 0
    if op.g and bad[op.g] then
      V.skip = V.skip + 1
      continue
    end
    while true do
      if not waitGo() then return end
      V.status = ("Gudang: langkah %d/%d, %s -> (%.1f, %.1f)"):format(i, #plan.seq, op.t, op.to[1], op.to[2])
      local before = already(op)
      local r = moveOne(op)
      if r == "selesai" then
        V.done, streak = V.done + 1, 0
        if not before then after() task.wait(K.GAP) end
        break
      elseif r == "dilewati" and op.g then
        bad[op.g], streak = true, streak + 1
        V.skip = V.skip + 1
        note("kelompok %d dilewati: %s (%.1f,%.1f) tidak ada di titik asal", op.g, op.t, op.from[1], op.from[2])
        if streak >= 6 then halt("6 kelompok berturut-turut gagal, kotanya sudah berubah dari simpanan") return end
        break
      elseif r == "dilewati" then
        halt("%s di (%.1f, %.1f) tidak ditemukan, urutan tidak aman dilanjutkan", op.t, op.from[1], op.from[2])
        return
      elseif r == "salah" then
        halt("%s pindah ke titik yang tidak diminta (tujuan %.1f, %.1f)", op.t, op.to[1], op.to[2])
        return
      end
      tries = tries + 1
      note("gagal %d: %s (%.1f,%.1f) -> (%.1f,%.1f) %s", tries, op.t, op.from[1], op.from[2], op.to[1], op.to[2], tostring(reply or ""))
      if tries >= K.TRIES and op.g then
        bad[op.g], streak = true, streak + 1
        V.skip = V.skip + 1
        note("kelompok %d dilewati: server menolak %s", op.g, op.t)
        if streak >= 6 then halt("6 kelompok berturut-turut ditolak server") return end
        break
      elseif tries >= K.TRIES then
        halt("server menolak langkah %d (%s)", i, op.t)
        return
      end
      task.wait(1)
    end
  end
  local queue = plan.free
  for round = 1, K.ROUNDS do
    local rest, moved = {}, 0
    for i, op in ipairs(queue) do
      if not waitGo() then return end
      V.status = ("AA & drone putaran %d: %d/%d, %s"):format(round, i, #queue, op.t)
      local before = already(op)
      local r = moveOne(op)
      if r == "selesai" then
        V.done = V.done + 1
        if not before then moved = moved + 1 after() task.wait(K.GAP) end
      elseif r == "dilewati" then
        V.skip = V.skip + 1
        note("dilewati: %s (%.1f,%.1f) tidak berdiri", op.t, op.from[1], op.from[2])
      elseif r == "salah" then
        halt("%s pindah ke titik yang tidak diminta", op.t)
        return
      else
        rest[#rest + 1] = op
        if round == 1 then note("ditunda: %s -> (%.1f,%.1f) %s", op.t, op.to[1], op.to[2], tostring(reply or "")) end
      end
    end
    queue = rest
    if #queue == 0 or moved == 0 then break end
  end
  V.left = #queue
  for _, op in ipairs(queue) do note("TIDAK BISA: %s (%.1f,%.1f) -> (%.1f,%.1f)", op.t, op.from[1], op.from[2], op.to[1], op.to[2]) end
  local ok, err = true, nil
  if plan.coord ~= "plot" then ok, err = pcall(function()
    local old = readfile("bc_blueprint.json")
    if not (isfile and isfile(K.BP_OLD)) then writefile(K.BP_OLD, old) end
    writefile(K.BP, readfile("bc_blueprint_pecah.json"))
  end)
    note(ok and "bc_blueprint.json diganti versi pecah" or ("blueprint TIDAK diganti: " .. tostring(err)))
  end
  V.finished = true
  V.mode = "diam"
  V.status = ("SELESAI. %d beres, %d dilewati, %d tidak bisa dipindah."):format(V.done, V.skip, #queue)
  note("%s", V.status)
end
-- ===== akhir MESIN =====
table.insert(conns, Placed.ChildAdded:Connect(function(m) fresh[#fresh + 1] = m end))
pcall(function()
  local r = RS.BuildPlacementRemotes:FindFirstChild("RoadPlaced")
  table.insert(conns, r.OnClientEvent:Connect(function(_, _, _, _, ok, reason)
    if type(reason) == "string" and reason ~= "" then reply = reason end
  end))
end)
task.spawn(function()
  while current() do
    local err
    for _, p in ipairs(K.PLANS) do
      K.PLAN = p
      err = load()
      if not err then break end
    end
    if not err then break end
    V.status = err
    task.wait(2)
  end
  if not current() then return end
  V.total = #plan.seq + #plan.free
  -- tunggu kota termuat: jumlah gedung harus stabil
  local n, since = scan(), os.clock()
  while current() and (os.clock() - since < K.STABLE or not ready(n)) do
    V.status = ("Memuat kota: %d gedung..."):format(n)
    task.wait(1)
    local now = scan()
    if now ~= n then n, since = now, os.clock() end
  end
  note("siap: %d gedung, %d langkah gudang, %d langkah AA/drone", n, #plan.seq, #plan.free)
  -- rencana dibuat untuk SATU kota. Kalau gedungnya tidak cocok (kota / akun / slot lain), tolak sebelum menyentuh apa pun.
  -- tiap file rencana dicoba, dipakai yang cocok dengan kota yang sedang dibuka
  local function cocok()
    local match, all = 0, 0
    for _, list in ipairs({ plan.seq, plan.free }) do
      for _, op in ipairs(list) do
        local fu, fv = toPlot(op.from[1], op.from[2])
        local tu, tv = toPlot(op.to[1], op.to[2])
        all = all + 1
        if find(op.t, fu, fv) or find(op.t, tu, tv) then match = match + 1 end
      end
    end
    return match, all
  end
  local match, all = 0, 0
  for _, p in ipairs(K.PLANS) do
    K.PLAN = p
    local err = load()
    if not err then
      match, all = cocok()
      note("%s: %d dari %d gedung cocok", p, match, all)
      if all > 0 and match >= all * 0.8 then break end
    end
  end
  V.total = plan and plan.seq and plan.free and #plan.seq + #plan.free or 0
  if all == 0 or match < all * 0.8 then
    note("KOTA TIDAK COCOK: %d dari %d gedung rencana ada di plot ini", match, all)
    while current() do
      V.mode, V.status = "diam", ("KOTA TIDAK COCOK: hanya %d dari %d gedung rencana ada di sini. Rencana ini untuk kota lain."):format(match, all)
      task.wait(0.5)
    end
    return
  end
  loadJournal()
  local bad = savePlot()
  while current() and bad do      -- tanpa simpanan yang sah, tidak ada yang boleh dipindah
    V.mode, V.status = "diam", "TIDAK AMAN: " .. bad
    task.wait(2)
    bad = savePlot()
  end
  note("simpanan: %s | %s | jurnal %d", tostring(V.saved), compare(), #journal)
  local forward = true
  while current() do
    if forward then
      forward = false
      local ok, err = pcall(run)
      if not ok and err ~= ROLL then halt("error %s", tostring(err)) end
    end
    if V.mode == "mundur" then
      V.rolling, V.halted, V.finished, V.final = true, nil, nil, nil
      local ok, err = pcall(rollback)
      if not ok then halt("rollback error %s", tostring(err)) end
      V.rolling = false
      V.mode = "diam"
      V.final = V.final or "Rollback dihentikan. Klik ROLLBACK 2x untuk lanjut."
    elseif V.final then V.status = V.final .. " Jalankan ulang script kalau mau memecah lagi."
    elseif V.halted and not V.finished then
      V.status = "BERHENTI: " .. V.halted .. ". Jalankan ulang script untuk lanjut, atau ROLLBACK."
    end
    task.wait(0.3)
  end
end)

-- ===== panel (thread utama) =====
local gui = Instance.new("ScreenGui")
gui.Name, gui.ResetOnSpawn, gui.DisplayOrder = "BCPecah", false, 64
local f = Instance.new("Frame")
f.Size, f.Position, f.BackgroundColor3, f.BorderSizePixel = UDim2.fromOffset(360, 290), UDim2.new(1, -372, 0, 120), Color3.fromRGB(22, 24, 30), 0
f.Active, f.Draggable, f.Parent = true, true, gui
Instance.new("UICorner", f).CornerRadius = UDim.new(0, 8)
local function label(y, h, size, color, font)
  local l = Instance.new("TextLabel")
  l.BackgroundTransparency, l.Position, l.Size = 1, UDim2.fromOffset(10, y), UDim2.new(1, -20, 0, h)
  l.Font, l.TextSize, l.TextColor3, l.Text = font or Enum.Font.GothamMedium, size, color, ""
  l.TextXAlignment, l.TextYAlignment, l.TextWrapped, l.Parent = Enum.TextXAlignment.Left, Enum.TextYAlignment.Top, true, f
  return l
end
local function button(x, w, text, color, fn, y)
  local b = Instance.new("TextButton")
  b.Position, b.Size, b.Text = UDim2.fromOffset(x, y or 32), UDim2.fromOffset(w, 30), text
  b.Font, b.TextSize, b.TextColor3 = Enum.Font.GothamBold, 12, Color3.new(1, 1, 1)
  b.BackgroundColor3, b.BorderSizePixel, b.Parent = color, 0, f
  Instance.new("UICorner", b).CornerRadius = UDim.new(0, 6)
  local last = -1
  table.insert(conns, b.MouseButton1Click:Connect(function()
    if not current() or os.clock() - last < 0.4 then return end
    last = os.clock()
    fn()
  end))
end
local white = Color3.fromRGB(225, 228, 235)
label(8, 18, 14, white, Enum.Font.GothamBold).Text = "Pemecah gudang & AA (geser di sini)"
button(10, 108, "COBA 1", Color3.fromRGB(55, 100, 170), function() V.mode = "coba" end)
button(126, 108, "JALAN SEMUA", Color3.fromRGB(40, 150, 80), function() V.mode = "semua" end)
button(242, 108, "BERHENTI", Color3.fromRGB(170, 60, 60), function() V.mode = "diam" end)
-- rollback butuh dua klik dalam 4 detik supaya tidak kepencet
local armed = -99
button(10, 340, "ROLLBACK (klik 2x)", Color3.fromRGB(150, 100, 30), function()
  if os.clock() - armed <= 4 then
    armed = -99
    V.mode = "mundur"
  else
    armed = os.clock()
    V.hint = armed
  end
end, 66)
local stats, status = label(102, 18, 12, Color3.fromRGB(232, 212, 77), Enum.Font.GothamBold), label(122, 62, 12, white)
local logs = label(188, 96, 10, Color3.fromRGB(150, 155, 165), Enum.Font.Code)
gui.Parent = GUI_PARENT
G.BC_PECAH = { stop = function()
  alive = false
  for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
  pcall(function() gui:Destroy() end)
end }
task.spawn(function()
  while current() and gui.Parent do
    pcall(function()
      stats.Text = ("%d/%d langkah | mode: %s"):format(V.done, V.total, V.mode)
      local text = V.status .. (V.saved and (string.char(10) .. "Simpanan: " .. V.saved) or "")
      if V.hint and os.clock() - V.hint < 4 and V.mode ~= "mundur" then text = "Klik ROLLBACK sekali lagi untuk mengembalikan plot." end
      status.Text = text
      logs.Text = table.concat(V.log, string.char(10))
    end)
    task.wait(0.2)
  end
end)
