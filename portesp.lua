-- Build and Conquer: port ESP. Shows each of your ports' trade status (from the server) and draws a line
-- straight out from the pier, coloured by what is under it, using the game's own island height/water data.
-- READ ONLY: only draws local markers in workspace, sends nothing to the server.
-- Run once = on, run again = off. Indonesian text: run  getgenv().BCPortLang = "id"  first.
--
-- Line colours (game rule for "open water": below sea level AND not river/lake water):
--   BLUE   = open sea        YELLOW = river/lake water (ships cannot use it)        RED = land
-- A port the server marks "blocked" gets a red label. The usual cause is red or yellow on the line
-- before it reaches blue: the pier faces land, a river or a closed lagoon instead of the open sea.
if game.GameId ~= 10757247806 and game.PlaceId ~= 128932993700586 then return end

local G = getgenv()
local TEXTS = {
  en = {
    off = "bc_portesp: off",
    on = "bc_portesp: on. Blue = open sea, yellow = river/lake, red = land. Run again to turn off.",
    noIsland = "bc_portesp: no island ground found (not on an island server or island still building)",
    status = { waiting = "OK: next ship coming", inbound = "OK: ship inbound", trading = "OK: ship at pier",
      blocked = "BLOCKED: no clear water off the pier", building = "under construction",
      destroyed = "wrecked: repair it", locked = "needs higher city level" },
    unknown = "status unknown",
    openAt = "open sea from %d studs",
    landAt = "land at %d studs",
    lakeAt = "river/lake water at %d studs",
    noSea = "no open sea within %d studs",
    summary = "bc_portesp: %d ports, %d blocked",
  },
  id = {
    off = "bc_portesp: mati",
    on = "bc_portesp: nyala. Biru = laut terbuka, kuning = sungai/danau, merah = darat. Jalankan lagi untuk mematikan.",
    noIsland = "bc_portesp: data tanah pulau tidak ketemu (bukan server pulau atau pulau masih dibangun)",
    status = { waiting = "OK: kapal berikutnya datang", inbound = "OK: kapal menuju pier", trading = "OK: kapal di pier",
      blocked = "BLOCKED: tidak ada air terbuka di depan pier", building = "sedang dibangun",
      destroyed = "rusak: perbaiki dulu", locked = "butuh level kota lebih tinggi" },
    unknown = "status belum diketahui",
    openAt = "laut terbuka mulai %d stud",
    landAt = "darat di %d stud",
    lakeAt = "air sungai/danau di %d stud",
    noSea = "tidak ada laut terbuka dalam %d stud",
    summary = "bc_portesp: %d port, %d blocked",
  },
}
local T = TEXTS[G.BCPortLang] or TEXTS.en

local FOLDER_NAME = "BCPortEspMarks"
local function clearMarks()
  local old = workspace:FindFirstChild(FOLDER_NAME)
  if old then old:Destroy() end
end
if G.BCPortRun then
  G.BCPortRun = nil
  clearMarks()
  print(T.off)
  return
end
clearMarks()
local RUN_ID = {}
G.BCPortRun = RUN_ID

local RS = game:GetService("ReplicatedStorage")
local lp = game:GetService("Players").LocalPlayer
local TradeCatalog = require(RS:WaitForChild("TradeCatalog"))
local OwnedPlacements = require(RS:WaitForChild("OwnedPlacements"))
local PlotUtil = require(RS:WaitForChild("PlotUtil"))
local IslandPads = require(RS:WaitForChild("IslandPads"))
local IslandGen = require(RS:WaitForChild("IslandGen"))
local PlacedRoads = workspace:WaitForChild("PlacedRoads")

local REFRESH_SECONDS = 5
local STEP = 4            -- island cell size
local MAX_DISTANCE = 400  -- how far out the line is checked
local LINE_WIDTH = 1.2
local LINE_HEIGHT = 1.5
local COLORS = {
  sea = Color3.fromRGB(60, 160, 255),
  lake = Color3.fromRGB(255, 210, 50),
  land = Color3.fromRGB(235, 50, 40),
}
local COLOR_OK = Color3.fromRGB(90, 230, 120)
local COLOR_BAD = Color3.fromRGB(235, 50, 40)

-- same test as PlotUtil.islandSea: below sea level and not river/lake water
local function classify(ground, plot, worldPos)
  local localPos = plot.CFrame:PointToObjectSpace(worldPos)
  if IslandGen.HeightAt(ground, localPos.X, localPos.Z) >= 0 then return "land" end
  if IslandGen.WaterAt(ground.island, localPos.X, localPos.Z) ~= nil then return "lake" end
  return "sea"
end

local function outsidePlot(plot, worldPos)
  local localPos = plot.CFrame:PointToObjectSpace(worldPos)
  return math.abs(localPos.X) > plot.Size.X / 2 or math.abs(localPos.Z) > plot.Size.Z / 2
end

local function bar(folder, from, to, y, color)
  local mid = (from + to) / 2
  local length = (to - from).Magnitude
  if length < 0.1 then return end
  local part = Instance.new("Part")
  part.Anchored, part.CanCollide, part.CanQuery, part.CanTouch, part.CastShadow = true, false, false, false, false
  part.Material = Enum.Material.Neon
  part.Color = color
  part.Transparency = 0.2
  part.Size = Vector3.new(LINE_WIDTH, 0.3, length)
  part.CFrame = CFrame.lookAt(Vector3.new(mid.X, y, mid.Z), Vector3.new(to.X, y, to.Z))
  part.Parent = folder
end

-- walk out from the port; draw merged segments; return a short diagnosis
local function traceLine(folder, ground, plot, model)
  local pivot = model:GetPivot()
  local look = Vector3.new(pivot.LookVector.X, 0, pivot.LookVector.Z).Unit
  local origin = Vector3.new(pivot.Position.X, 0, pivot.Position.Z)
  local y = pivot.Position.Y + LINE_HEIGHT
  local segStart, segKind = origin, nil
  local seenWater, firstSea, problem = false, nil, nil
  local distance = 0
  while distance <= MAX_DISTANCE do
    local pos = origin + look * distance
    if outsidePlot(plot, pos) then break end
    local kind = classify(ground, plot, pos)
    if kind ~= segKind then
      if segKind then bar(folder, segStart, pos, y, COLORS[segKind]) end
      segStart, segKind = pos, kind
    end
    if kind ~= "land" then seenWater = true end
    if kind == "sea" and not firstSea then firstSea = distance end
    if not problem and seenWater and not firstSea then
      if kind == "lake" then problem = T.lakeAt:format(distance) end
    end
    if not problem and firstSea and kind ~= "sea" then
      problem = (kind == "land" and T.landAt or T.lakeAt):format(distance)
    end
    distance = distance + STEP
  end
  if segKind then bar(folder, segStart, origin + look * math.min(distance, MAX_DISTANCE), y, COLORS[segKind]) end
  if problem then return problem end
  if firstSea then return T.openAt:format(firstSea) end
  return T.noSea:format(MAX_DISTANCE)
end

local function label(folder, model, lines, color)
  local boxCf, boxSize = model:GetBoundingBox()
  local anchor = Instance.new("Part")
  anchor.Anchored, anchor.CanCollide, anchor.CanQuery, anchor.CanTouch = true, false, false, false
  anchor.Transparency = 1
  anchor.Size = Vector3.new(0.2, 0.2, 0.2)
  anchor.CFrame = CFrame.new(boxCf.Position + Vector3.new(0, boxSize.Y / 2 + 3, 0))
  local gui = Instance.new("BillboardGui")
  gui.Size = UDim2.fromOffset(260, 46)
  gui.AlwaysOnTop = true
  gui.MaxDistance = 1500
  local text = Instance.new("TextLabel")
  text.Size = UDim2.fromScale(1, 1)
  text.BackgroundColor3 = Color3.new(0, 0, 0)
  text.BackgroundTransparency = 0.3
  text.TextColor3 = color
  text.Font = Enum.Font.GothamBold
  text.TextScaled = true
  text.Text = table.concat(lines, "\n")
  text.Parent = gui
  gui.Parent = anchor
  anchor.Parent = folder
end

local function portStatus()
  local byId = {}
  for _, entry in ipairs(TradeCatalog.DecodePorts(lp:GetAttribute(TradeCatalog.PortsAttribute))) do
    byId[entry.id] = entry.s
  end
  return byId
end

local function refresh()
  local plot = PlotUtil.GetOwnedPlot(lp.UserId)
  local ground = plot and IslandPads.GroundFor(plot)
  if not ground then return T.noIsland end
  local statusById = portStatus()
  local folder = Instance.new("Folder")
  folder.Name = FOLDER_NAME
  local ports, blocked = 0, 0
  for model, template in pairs(OwnedPlacements.Models()) do
    if model.Parent == PlacedRoads and TradeCatalog.Ports[template] then
      ports = ports + 1
      local s = statusById[tostring(model:GetAttribute("PlacementId"))]
      if s == "blocked" then blocked = blocked + 1 end
      local diagnosis = traceLine(folder, ground, plot, model)
      label(folder, model, { (s and T.status[s]) or T.unknown, diagnosis }, s == "blocked" and COLOR_BAD or COLOR_OK)
    end
  end
  clearMarks()
  folder.Parent = workspace
  return T.summary:format(ports, blocked)
end

task.spawn(function()
  local lastLine
  while G.BCPortRun == RUN_ID do
    local ok, line = pcall(refresh)
    if not ok then
      warn("bc_portesp: " .. tostring(line))
    elseif line ~= lastLine then
      print(line)
      lastLine = line
    end
    task.wait(REFRESH_SECONDS)
  end
end)
print(T.on)
