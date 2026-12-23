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
