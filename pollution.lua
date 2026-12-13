-- Build and Conquer: pollution ESP, using the game's own Wellbeing rules.
-- A polluter (Industrial building, Coal/Nuclear power plant, Desalination) upsets every home of yours whose box
-- touches its zone: NEAR zone = its box grown 100 studs (-35 happiness), FAR zone = grown 200 studs (-12).
-- Steelworks: 30 / 60 studs. Zones are axis-aligned boxes, like the crowding rule.
-- Zones are SQUARES on purpose: the game tests "box touches box", so a circle would hide the corners.
-- Shows: zone outlines (red near, orange far) for polluters that hit homes, grey zones + label on safe ones,
-- a label per polluter
-- (homes hit, nearest home in studs, how many studs further it must move to be clear), and a dot on each
-- home hit (red = -35, orange = -12). Writes the ranked list to bc_polusi.txt (move the top ones first).
-- READ ONLY. Run once = on, run again = off. Indonesian text: getgenv().BCPolLang = "id" first.
if game.GameId ~= 10757247806 and game.PlaceId ~= 128932993700586 then return end

local G = getgenv()
local TEXTS = {
  en = { off = "bc_pollution: off", on = "bc_pollution: on. Red = near zone (-35), orange = far zone (-12). Run again to turn off.",
    label = "%s\n%d homes -35, %d homes -12\nnearest home %d studs, move %d more", clear = "%s\nsafe: nearest home %d studs",
    counts = "homes %d | polluters %d | polluters hitting homes %d",
    summary = "bc_pollution: %d polluters, %d hit homes; %d homes -35, %d homes -12 (list in bc_polusi.txt)",
    header = "rank | building | position x,z | homes -35 | homes -12 | residents hit | nearest home studs | move studs to clear" },
  id = { off = "bc_pollution: mati", on = "bc_pollution: nyala. Merah = zona dekat (-35), oranye = zona jauh (-12). Jalankan lagi untuk mematikan.",
    label = "%s\n%d rumah -35, %d rumah -12\nrumah terdekat %d stud, geser %d lagi", clear = "%s\naman: rumah terdekat %d stud",
    counts = "rumah %d | bangunan polusi %d | yang kena rumah %d",
    summary = "bc_pollution: %d bangunan polusi, %d kena rumah; %d rumah -35, %d rumah -12 (daftar di bc_polusi.txt)",
    header = "urutan | bangunan | posisi x,z | rumah -35 | rumah -12 | penghuni kena | rumah terdekat (stud) | geser (stud) supaya aman" },
}
local T = TEXTS[G.BCPolLang] or TEXTS.en

local FOLDER_NAME = "BCPollutionMarks"
local function clearMarks()
  local old = workspace:FindFirstChild(FOLDER_NAME)
  if old then old:Destroy() end
end
if G.BCPolRun then
  G.BCPolRun = nil
  clearMarks()
  print(T.off)
  return
end
clearMarks()
local RUN_ID = {}
G.BCPolRun = RUN_ID

local RS = game:GetService("ReplicatedStorage")
local BuildCatalog = require(RS:WaitForChild("BuildCatalog"))
local Wellbeing = require(RS:WaitForChild("Wellbeing"))
local CityRequirements = require(RS:WaitForChild("CityRequirements"))
local OwnedPlacements = require(RS:WaitForChild("OwnedPlacements"))
local PlacedRoads = workspace:WaitForChild("PlacedRoads")

local CHECK_SECONDS = 3
local FULL_REFRESH_SECONDS = 20
local OUTLINE_WIDTH = 0.6
local MARK_HEIGHT = 1
local DOT_SIZE = 3
local OUT_FILE = "bc_polusi.txt"
local COLOR_NEAR = Color3.fromRGB(235, 50, 40)
local COLOR_FAR = Color3.fromRGB(255, 160, 40)
local COLOR_SAFE = Color3.fromRGB(170, 175, 185)
local COLOR_SAFE_NEAR = Color3.fromRGB(120, 125, 135)

local function flatPart(folder, cf, sizeX, sizeZ, color, transparency)
  local part = Instance.new("Part")
  part.Anchored, part.CanCollide, part.CanQuery, part.CanTouch, part.CastShadow = true, false, false, false, false
  part.Material = Enum.Material.Neon
  part.Color = color
  part.Transparency = transparency
  part.Size = Vector3.new(math.max(sizeX, 0.05), 0.1, math.max(sizeZ, 0.05))
  part.CFrame = cf
  part.Parent = folder
  return part
end

local function outline(folder, b, y, color)
  local w, d = b.maxX - b.minX, b.maxZ - b.minZ
  local cx, cz = (b.minX + b.maxX) / 2, (b.minZ + b.maxZ) / 2
  flatPart(folder, CFrame.new(cx, y, b.minZ), w, OUTLINE_WIDTH, color, 0.15)
  flatPart(folder, CFrame.new(cx, y, b.maxZ), w, OUTLINE_WIDTH, color, 0.15)
  flatPart(folder, CFrame.new(b.minX, y, cz), OUTLINE_WIDTH, d, color, 0.15)
  flatPart(folder, CFrame.new(b.maxX, y, cz), OUTLINE_WIDTH, d, color, 0.15)
end

-- separation between two boxes as the Wellbeing overlap test sees it: a home is outside a zone of range r
-- when this separation is larger than r
local function separation(a, b)
  local gapX = math.max(0, math.max(a.minX, b.minX) - math.min(a.maxX, b.maxX))
  local gapZ = math.max(0, math.max(a.minZ, b.minZ) - math.min(a.maxZ, b.maxZ))
  return math.max(gapX, gapZ)
end

local function baseY(model)
  local cf, size = model:GetBoundingBox()
  return cf.Position.Y - size.Y / 2 + MARK_HEIGHT
end

local function label(folder, model, text, color)
  local cf, size = model:GetBoundingBox()
  local anchor = Instance.new("Part")
  anchor.Anchored, anchor.CanCollide, anchor.CanQuery, anchor.CanTouch = true, false, false, false
  anchor.Transparency = 1
  anchor.Size = Vector3.new(0.2, 0.2, 0.2)
  anchor.CFrame = CFrame.new(cf.Position + Vector3.new(0, size.Y / 2 + 3, 0))
  local gui = Instance.new("BillboardGui")
  gui.Size = UDim2.fromOffset(230, 52)
  gui.AlwaysOnTop = true
  gui.MaxDistance = 2500
  local t = Instance.new("TextLabel")
  t.Size = UDim2.fromScale(1, 1)
  t.BackgroundColor3 = Color3.new(0, 0, 0)
  t.BackgroundTransparency = 0.3
  t.TextColor3 = color
  t.Font = Enum.Font.GothamBold
  t.TextScaled = true
  t.Text = text
  t.Parent = gui
  gui.Parent = anchor
  anchor.Parent = folder
end

local function collect()
  local homes, polluters = {}, {}
  for model, template in pairs(OwnedPlacements.Models()) do
    if model.Parent == PlacedRoads and model:GetAttribute("Destroyed") ~= true and model:GetAttribute("UnderConstruction") ~= true then
      local item = BuildCatalog.GetItemByTemplateName(template)
      if item then
        local entry = { model = model, item = item, template = template }
        if Wellbeing.IsHome(item) then
          entry.bounds = CityRequirements.GetCachedModelHorizontalBounds(model)
          homes[#homes + 1] = entry
        elseif Wellbeing.IsPolluter(item) then
          entry.bounds = CityRequirements.GetCachedModelHorizontalBounds(model)
          entry.nearRange, entry.farRange = Wellbeing.PollutionRanges(item)
          polluters[#polluters + 1] = entry
        end
      end
    end
  end
  return homes, polluters
end

local function refresh()
  local homes, polluters = collect()
  local folder = Instance.new("Folder")
  folder.Name = FOLDER_NAME
  local worst = {} -- home -> "near" | "far" (worst zone it sits in, like the game: near wins)
  local rows, hitting = {}, 0
  for _, p in ipairs(polluters) do
    local near, far, residents, nearest = 0, 0, 0, math.huge
    for _, h in ipairs(homes) do
      local sep = separation(p.bounds, h.bounds)
      nearest = math.min(nearest, sep)
      local zone = (sep <= p.nearRange and "near") or (sep <= p.farRange and "far") or nil
      if zone then
        if zone == "near" then near = near + 1 else far = far + 1 end
        residents = residents + math.max(h.item.effects and h.item.effects.population or 0, 0)
        if worst[h] ~= "near" then worst[h] = zone end
      end
    end
    local pos = p.model:GetPivot().Position
    local name = p.item.displayName or p.template
    if near + far > 0 then
      hitting = hitting + 1
      local y = baseY(p.model)
      outline(folder, Wellbeing.Grow(p.bounds, p.farRange), y, COLOR_FAR)
      outline(folder, Wellbeing.Grow(p.bounds, p.nearRange), y + 0.05, COLOR_NEAR)
      local move = math.max(0, math.ceil(p.farRange - nearest + 1))
      label(folder, p.model, T.label:format(name, near, far, math.floor(nearest), move), near > 0 and COLOR_NEAR or COLOR_FAR)
      rows[#rows + 1] = { name = name, x = pos.X, z = pos.Z, near = near, far = far, residents = residents, nearest = nearest, move = move }
    else
      -- show safe polluters too, in grey, with their zones, so an empty screen never means "not working"
      local y = baseY(p.model)
      outline(folder, Wellbeing.Grow(p.bounds, p.farRange), y, COLOR_SAFE)
      outline(folder, Wellbeing.Grow(p.bounds, p.nearRange), y + 0.05, COLOR_SAFE_NEAR)
      label(folder, p.model, T.clear:format(name, nearest == math.huge and -1 or math.floor(nearest)), COLOR_SAFE)
      rows[#rows + 1] = { name = name, x = pos.X, z = pos.Z, near = 0, far = 0, residents = 0, nearest = nearest, move = 0 }
    end
  end
  local homesNear, homesFar = 0, 0
  for h, zone in pairs(worst) do
    local cf = h.model:GetPivot()
    flatPart(folder, CFrame.new(cf.Position.X, baseY(h.model), cf.Position.Z), DOT_SIZE, DOT_SIZE, zone == "near" and COLOR_NEAR or COLOR_FAR, 0.1)
    if zone == "near" then homesNear = homesNear + 1 else homesFar = homesFar + 1 end
  end
  clearMarks()
  folder.Parent = workspace

  -- ranked list: most residents hit first, then most -35 homes
  table.sort(rows, function(a, b)
    if a.residents ~= b.residents then return a.residents > b.residents end
    return a.near > b.near
  end)
  local out = { T.counts:format(#homes, #polluters, hitting), T.header }
  for i, r in ipairs(rows) do
    out[#out + 1] = ("%d | %s | %.0f,%.0f | %d | %d | %d | %.0f | %d"):format(i, r.name, r.x, r.z, r.near, r.far, r.residents, r.nearest, r.move)
  end
  pcall(writefile, OUT_FILE, table.concat(out, "\n") .. "\n")
  return T.summary:format(#polluters, hitting, homesNear, homesFar)
end

local dirty = true
local conn = OwnedPlacements.Changed:Connect(function() dirty = true end)
task.spawn(function()
  local lastLine, lastFull = nil, 0
  while G.BCPolRun == RUN_ID do
    if dirty or os.clock() - lastFull >= FULL_REFRESH_SECONDS then
      dirty, lastFull = false, os.clock()
      local ok, line = pcall(refresh)
      if not ok then
        warn("bc_pollution: " .. tostring(line))
      elseif line ~= lastLine then
        print(line)
        lastLine = line
      end
    end
    task.wait(CHECK_SECONDS)
  end
  conn:Disconnect()
end)
print(T.on)
