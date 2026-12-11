-- Build and Conquer: penanda crowding (rumah/apartemen yang menempel) memakai rumus Wellbeing milik game.
-- READ ONLY: hanya menggambar kotak lokal di workspace, tidak mengirim apa pun ke server.
-- Jalankan sekali = nyala, jalankan lagi = mati.
-- Rumus game: kotak model rumah (X/Z semua part) diperbesar CrowdGap (0,3 stud); tiap rumah lain milikmu
-- yang menyentuhnya = -3, maksimal -12. Kotak berwarna = rumah yang kena, label = penalti + jumlah tetangga.
if game.GameId ~= 10757247806 and game.PlaceId ~= 128932993700586 then return end

local G = getgenv()
local FOLDER_NAME = "BCCrowdingMarks"
local function clearMarks()
  local old = workspace:FindFirstChild(FOLDER_NAME)
  if old then old:Destroy() end
end
if G.BCCrowdRun then
  G.BCCrowdRun = nil
  clearMarks()
  print("bc_crowding: mati")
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

local CHECK_SECONDS = 3      -- cek perubahan bangunan
local FULL_REFRESH_SECONDS = 15 -- gambar ulang walau tidak ada perubahan (selesai dibangun, dsb.)
local MARK_HEIGHT = 2
local COLORS = {
  [3] = Color3.fromRGB(255, 220, 60),
  [6] = Color3.fromRGB(255, 150, 40),
  [9] = Color3.fromRGB(255, 90, 30),
  [12] = Color3.fromRGB(230, 30, 30),
}

if not Wellbeing.Enabled then
  warn("bc_crowding: Wellbeing.Enabled = false di server ini, penalti crowding tidak dipakai game. Kotak tetap digambar.")
end

-- sama seperti CityWellbeing.buildIndex milik game, tapi hanya rumah (crowding hanya menghitung rumah)
local function collectHomes()
  local homes = {}
  for model, template in pairs(OwnedPlacements.Models()) do
    if model.Parent == PlacedRoads and model:GetAttribute("UnderConstruction") ~= true and model:GetAttribute("Destroyed") ~= true then
      local item = BuildCatalog.GetItemByTemplateName(template)
      if item and Wellbeing.IsHome(item) then
        homes[#homes + 1] = { model = model, item = item, bounds = CityRequirements.GetCachedModelHorizontalBounds(model) }
      end
    end
  end
  return homes
end

local function mark(folder, home, penalty)
  local b = Wellbeing.Grow(home.bounds, Wellbeing.CrowdGap)
  local color = COLORS[penalty] or COLORS[12]
  local part = Instance.new("Part")
  part.Name = "Crowd"
  part.Anchored, part.CanCollide, part.CanQuery, part.CanTouch, part.CastShadow = true, false, false, false, false
  part.Material = Enum.Material.Neon
  part.Color = color
  part.Transparency = 0.55
  part.Size = Vector3.new(math.max(b.maxX - b.minX, 0.2), 0.2, math.max(b.maxZ - b.minZ, 0.2))
  local boxCf, boxSize = home.model:GetBoundingBox()
  part.CFrame = CFrame.new((b.minX + b.maxX) / 2, boxCf.Position.Y - boxSize.Y / 2 + MARK_HEIGHT, (b.minZ + b.maxZ) / 2)
  local gui = Instance.new("BillboardGui")
  gui.Size = UDim2.fromOffset(120, 26)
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
  label.Text = ("-%d (%s nempel)"):format(penalty, penalty >= 12 and "4+" or tostring(penalty // 3))
  label.Parent = gui
  gui.Parent = part
  part.Parent = folder
end

-- diagnosa: kenapa kotak rumah sebesar itu (part paling lebar menentukan batas kotak)
local DEBUG_FILE, DEBUG_MAX_HOMES, DEBUG_TOP_PARTS = "bc_crowding_debug.txt", 40, 3
local function debugLines(home, penalty)
  local b = home.bounds
  local parts = {}
  for _, d in ipairs(home.model:GetDescendants()) do
    if d:IsA("BasePart") then parts[#parts + 1] = d end
  end
  table.sort(parts, function(x, y) return math.max(x.Size.X, x.Size.Z) > math.max(y.Size.X, y.Size.Z) end)
  local _, extents = home.model:GetBoundingBox()
  local out = { ("%s [%s] crowding -%d | kotak rumus %.1f x %.1f | GetBoundingBox %.1f x %.1f | %d part")
    :format(home.model.Name, tostring(home.item.displayName), penalty, b.maxX - b.minX, b.maxZ - b.minZ, extents.X, extents.Z, #parts) }
  for i = 1, math.min(DEBUG_TOP_PARTS, #parts) do
    local p = parts[i]
    out[#out + 1] = ("    %s [%s] size %.1f x %.1f x %.1f transparency %.2f pos %.0f,%.0f")
      :format((p:GetFullName():gsub("^Workspace%.PlacedRoads%.", "")), p.ClassName, p.Size.X, p.Size.Y, p.Size.Z, p.Transparency, p.Position.X, p.Position.Z)
  end
  return table.concat(out, "\n")
end

local function refresh()
  local homes = collectHomes()
  local index = Wellbeing.BuildIndex(homes)
  local folder = Instance.new("Folder")
  folder.Name = FOLDER_NAME
  local crowded, popAll, weighted, debug = 0, 0, 0, {}
  for _, home in ipairs(homes) do
    local _, parts = Wellbeing.ScoreHome(home.bounds, home.item, index, home.model)
    local penalty = -(parts.crowding or 0)
    local pop = math.max(home.item.effects and home.item.effects.population or 0, 0)
    popAll = popAll + pop
    weighted = weighted - penalty * pop
    if penalty > 0 then
      crowded = crowded + 1
      mark(folder, home, penalty)
      if #debug < DEBUG_MAX_HOMES then debug[#debug + 1] = debugLines(home, penalty) end
    end
  end
  clearMarks()
  folder.Parent = workspace
  pcall(writefile, DEBUG_FILE, table.concat(debug, "\n") .. "\n")
  local phase = Wellbeing.PhaseScale(lp:GetAttribute(Wellbeing.PhaseStartAttribute))
  local cityEffect = popAll > 0 and weighted / popAll * phase or 0
  return ("bc_crowding: %d rumah, %d kena penalti, efek ke happiness kota %.2f (phase %.0f%%)")
    :format(#homes, crowded, cityEffect, phase * 100)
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
print("bc_crowding: nyala (jalankan lagi untuk mematikan)")
