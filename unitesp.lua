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

local tags = {} -- model -> { gui = BillboardGui, label = TextLabel }
local folder = Instance.new("Folder")
folder.Name = FOLDER_NAME
folder.Parent = workspace

local function makeTag(part, stealth)
  local gui = Instance.new("BillboardGui")
  gui.Adornee = part
  gui.AlwaysOnTop = true
  gui.Size = stealth and UDim2.fromOffset(170, 34) or UDim2.fromOffset(140, 26)
  gui.StudsOffset = Vector3.new(0, 4, 0)
  gui.MaxDistance = MAX_DISTANCE
  local label = Instance.new("TextLabel")
  label.Size = UDim2.fromScale(1, 1)
  label.BackgroundColor3 = Color3.new(0, 0, 0)
  label.BackgroundTransparency = stealth and 0.2 or 0.45
  label.Font = Enum.Font.GothamBold
  label.TextScaled = true
  label.Parent = gui
  gui.Parent = folder
  return { gui = gui, label = label }
end

local function scan()
  local allies = idSet("AlliedUserIds")
  for id in pairs(idSet("CoopLinks")) do allies[id] = true end   -- co-op partners
  local root = lp.Character and lp.Character:FindFirstChild("HumanoidRootPart")
  local camera = workspace.CurrentCamera
  local eye = (root and root.Position) or (camera and camera.CFrame.Position) or Vector3.zero
  local seen, count, stealthCount = {}, 0, 0
  for _, name in ipairs(FOLDERS) do
    local container = workspace:FindFirstChild(name)
    for _, model in ipairs(container and container:GetChildren() or {}) do
      if model:IsA("Model") and model:GetAttribute("Destroyed") ~= true then
        local rel = relation(model, allies)
        local part = (SHOW_MINE or rel ~= "mine") and anchorPart(model)
        if part then
          if rel ~= "mine" then reveal(model, part) end
          local kind, stealth = describe(model)
          local tag = tags[model]
          if not tag or tag.gui.Adornee ~= part then
            if tag then tag.gui:Destroy() end
            tag = makeTag(part, stealth)
            tags[model] = tag
          end
          seen[model] = true
          count = count + 1
          if stealth then stealthCount = stealthCount + 1 end
          local distance = (part.Position - eye).Magnitude
          tag.gui.MaxDistance = G.BC_MIDVIEW and FAR_DISTANCE or MAX_DISTANCE
          tag.label.TextColor3 = stealth and COLORS.stealth or COLORS[rel]
          tag.label.Text = ("%s%s | %s | %dm"):format(stealth and "!! " or "", kind, ownerText(model), math.floor(distance))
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
