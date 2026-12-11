-- Build and Conquer: crowding marker (homes/apartments that touch) using the game's own Wellbeing formula.
-- READ ONLY: only draws local markers in workspace, sends nothing to the server.
-- Run once = on, run again = off.
-- Language: English by default. For Indonesian, run this first:  getgenv().BCCrowdLang = "id"
--
-- Game formula: home box = world X/Z bounds of every part in the model (always aligned to the world axes),
-- grown by 0.3 studs. Each other home of yours it touches = -3, at most -12.
-- Because the box is always axis-aligned, a rotated building gets a box larger than the building
-- (a square at 45 degrees = 1.41x), so it can be penalised even with a visible gap.
--
-- Display:
--   filled shape = real footprint of the building (follows rotation)
--   outline      = the box the game uses for the calculation
--   RED          = really touching (real footprints touch)
--   PURPLE       = penalised only because it is rotated (footprints apart, game boxes touch)
--   label        = penalty from the game formula + breakdown
if game.GameId ~= 10757247806 and game.PlaceId ~= 128932993700586 then return end

local G = getgenv()
local TEXTS = {
  en = {
    off = "bc_crowding: off",
    on = "bc_crowding: on. Red = really touching, purple = only because rotated. Run again to turn off.",
    disabled = "bc_crowding: Wellbeing.Enabled = false on this server, the game does not use the crowding penalty. Markers are still drawn.",
    real = "%d really touching",
    tilt = "%d only because rotated %.0f°",
    penalty = "-%d happiness",
    summary = "bc_crowding: %d homes, %d penalised (%d only because rotated), effect on city happiness %.2f (phase %.0f%%)",
  },
  id = {
    off = "bc_crowding: mati",
    on = "bc_crowding: nyala. Merah = nempel beneran, ungu = hanya karena miring. Jalankan lagi untuk mematikan.",
    disabled = "bc_crowding: Wellbeing.Enabled = false di server ini, penalti crowding tidak dipakai game. Penanda tetap digambar.",
    real = "%d nempel beneran",
    tilt = "%d karena miring %.0f°",
    penalty = "-%d happiness",
    summary = "bc_crowding: %d rumah, %d kena penalti (%d di antaranya hanya karena miring), efek ke happiness kota %.2f (phase %.0f%%)",
  },
}
local T = TEXTS[G.BCCrowdLang] or TEXTS.en
local FOLDER_NAME = "BCCrowdingMarks"
local function clearMarks()
  local old = workspace:FindFirstChild(FOLDER_NAME)
  if old then old:Destroy() end
end
if G.BCCrowdRun then
  G.BCCrowdRun = nil
  clearMarks()
  print(T.off)
  return
end
clearMarks()
local RUN_ID = {}
G.BCCrowdRun = RUN_ID

local RS = game:GetService("ReplicatedStorage")
local lp = game:GetService("Players").LocalPlayer
local BuildCatalog = require(RS:WaitForChild("BuildCatalog"))
local Wellbeing = require(RS:WaitForChild("Wellbeing"))
local CityRequirements = require(RS:WaitForChild("CityRequirements"))
local OwnedPlacements = require(RS:WaitForChild("OwnedPlacements"))
local PlacedRoads = workspace:WaitForChild("PlacedRoads")

local CHECK_SECONDS = 3
local FULL_REFRESH_SECONDS = 15
local MARK_HEIGHT = 0.6
local OUTLINE_WIDTH = 0.15
local TILT_MIN_DEGREES = 1
local COLOR_REAL = Color3.fromRGB(235, 50, 40)
local COLOR_TILT = Color3.fromRGB(170, 80, 255)

if not Wellbeing.Enabled then
  warn(T.disabled)
end

-- ===== geometry =====
-- real footprint: the DetailBounds part (every home has one), otherwise the model's GetBoundingBox
local function footprintOf(model)
  local bounds = model:FindFirstChild("DetailBounds")
  local cf, size
  if bounds and bounds:IsA("BasePart") then
    cf, size = bounds.CFrame, bounds.Size
  else
    cf, size = model:GetBoundingBox()
  end
  local right, look = cf.RightVector, cf.LookVector
  local yaw = math.deg(math.atan2(right.Z, right.X)) % 90
  return {
    x = cf.Position.X, z = cf.Position.Z, bottom = cf.Position.Y - size.Y / 2,
    ux = right.X, uz = right.Z, vx = look.X, vz = look.Z,
    hx = size.X / 2, hz = size.Z / 2,
    tilt = math.min(yaw, 90 - yaw),
  }
end

-- do two rotated rectangles touch? (separating axis); a is grown by gap like the game formula
local function footprintsTouch(a, b, gap)
  local axes = { { a.ux, a.uz }, { a.vx, a.vz }, { b.ux, b.uz }, { b.vx, b.vz } }
  local dx, dz = b.x - a.x, b.z - a.z
  for _, n in ipairs(axes) do
    local nx, nz = n[1], n[2]
    local ra = (a.hx + gap) * math.abs(a.ux * nx + a.uz * nz) + (a.hz + gap) * math.abs(a.vx * nx + a.vz * nz)
    local rb = b.hx * math.abs(b.ux * nx + b.uz * nz) + b.hz * math.abs(b.vx * nx + b.vz * nz)
    if math.abs(dx * nx + dz * nz) > ra + rb then return false end
  end
  return true
end

-- same overlap test as Wellbeing (touching edges count)
local function boxesTouch(a, b)
  return a.minX <= b.maxX and b.minX <= a.maxX and a.minZ <= b.maxZ and b.minZ <= a.maxZ
end

-- ===== home data =====
local function collectHomes()
  local homes = {}
  for model, template in pairs(OwnedPlacements.Models()) do
    if model.Parent == PlacedRoads and model:GetAttribute("UnderConstruction") ~= true and model:GetAttribute("Destroyed") ~= true then
      local item = BuildCatalog.GetItemByTemplateName(template)
      if item and Wellbeing.IsHome(item) then
        homes[#homes + 1] = {
          model = model, item = item,
          bounds = CityRequirements.GetCachedModelHorizontalBounds(model),
          foot = footprintOf(model),
        }
      end
    end
  end
  return homes
end

-- neighbours touched by the game box, split into really touching vs only because rotated
local function neighbours(home, homes)
  local grown = Wellbeing.Grow(home.bounds, Wellbeing.CrowdGap)
  local real, tilt = 0, 0
  for _, other in ipairs(homes) do
    if other ~= home and boxesTouch(grown, other.bounds) then
      if footprintsTouch(home.foot, other.foot, Wellbeing.CrowdGap) then real = real + 1 else tilt = tilt + 1 end
    end
  end
  return real, tilt
end

-- ===== drawing =====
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

local function drawOutline(folder, b, y, color)
  local w, d = b.maxX - b.minX, b.maxZ - b.minZ
  local cx, cz = (b.minX + b.maxX) / 2, (b.minZ + b.maxZ) / 2
  flatPart(folder, CFrame.new(cx, y, b.minZ), w, OUTLINE_WIDTH, color, 0.1)
  flatPart(folder, CFrame.new(cx, y, b.maxZ), w, OUTLINE_WIDTH, color, 0.1)
  flatPart(folder, CFrame.new(b.minX, y, cz), OUTLINE_WIDTH, d, color, 0.1)
  flatPart(folder, CFrame.new(b.maxX, y, cz), OUTLINE_WIDTH, d, color, 0.1)
end

local function labelText(home, penalty, real, tilt)
  local parts = {}
  if real > 0 then parts[#parts + 1] = T.real:format(real) end
  if tilt > 0 then parts[#parts + 1] = T.tilt:format(tilt, home.foot.tilt) end
  return T.penalty:format(penalty) .. "\n" .. table.concat(parts, ", ")
end

local function mark(folder, home, penalty, real, tilt)
  local f = home.foot
  local color = real > 0 and COLOR_REAL or COLOR_TILT
  local y = f.bottom + MARK_HEIGHT
  local footCf = CFrame.fromMatrix(Vector3.new(f.x, y, f.z), Vector3.new(f.ux, 0, f.uz), Vector3.yAxis)
  local fill = flatPart(folder, footCf, f.hx * 2, f.hz * 2, color, 0.45)
  drawOutline(folder, Wellbeing.Grow(home.bounds, Wellbeing.CrowdGap), y, color)
  local gui = Instance.new("BillboardGui")
  gui.Size = UDim2.fromOffset(190, 40)
  gui.StudsOffset = Vector3.new(0, 4, 0)
  gui.AlwaysOnTop = true
  gui.MaxDistance = 400
  local label = Instance.new("TextLabel")
  label.Size = UDim2.fromScale(1, 1)
  label.BackgroundColor3 = Color3.new(0, 0, 0)
  label.BackgroundTransparency = 0.3
  label.TextColor3 = color
  label.Font = Enum.Font.GothamBold
  label.TextScaled = true
  label.Text = labelText(home, penalty, real, tilt)
  label.Parent = gui
  gui.Parent = fill
end

-- ===== calculate + redraw =====
local function refresh()
  local homes = collectHomes()
  local index = Wellbeing.BuildIndex(homes)
  local folder = Instance.new("Folder")
  folder.Name = FOLDER_NAME
  local crowded, tiltOnly, popAll, weighted = 0, 0, 0, 0
  for _, home in ipairs(homes) do
    local _, parts = Wellbeing.ScoreHome(home.bounds, home.item, index, home.model)
    local penalty = -(parts.crowding or 0) -- official number from the game formula
    local pop = math.max(home.item.effects and home.item.effects.population or 0, 0)
    popAll = popAll + pop
    weighted = weighted - penalty * pop
    if penalty > 0 then
      local real, tilt = neighbours(home, homes)
      crowded = crowded + 1
      if real == 0 then tiltOnly = tiltOnly + 1 end
      mark(folder, home, penalty, real, tilt)
    end
  end
  clearMarks()
  folder.Parent = workspace
  local phase = Wellbeing.PhaseScale(lp:GetAttribute(Wellbeing.PhaseStartAttribute))
  local cityEffect = popAll > 0 and weighted / popAll * phase or 0
  return T.summary:format(#homes, crowded, tiltOnly, cityEffect, phase * 100)
end

local dirty = true
local conn = OwnedPlacements.Changed:Connect(function() dirty = true end)
task.spawn(function()
  local lastLine, lastFull = nil, 0
  while G.BCCrowdRun == RUN_ID do
    if dirty or os.clock() - lastFull >= FULL_REFRESH_SECONDS then
      dirty, lastFull = false, os.clock()
      local ok, line = pcall(refresh)
      if not ok then
        warn("bc_crowding: " .. tostring(line))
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
