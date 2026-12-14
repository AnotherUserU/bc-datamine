-- Build and Conquer: show or build a plan file (bc_rencana.json in the executor workspace).
-- New roads (roads_new) are shown as white guide lines: draw them by hand first, the factories next to them need a road.
-- Plan format: { services/shops/trees/buildings/factories = { {t, u, v, r, w, d}, ... }, markers = { {t, u, v, facing}, ... } }
-- u = x + 1024, v = z + 1024 in plot space. Markers (ports) are only shown, never placed: use the game's coast snap.
-- Mode (set before running):
--   getgenv().BCPlanMode = "lihat"  (default) draws every planned building as a box + label (redraws each run).
--   getgenv().BCPlanMode = "sembunyi" hides the preview.
--   getgenv().BCPlanMode = "pasang" places them with the game's own PlaceBatch remote (same format as
--                                   the game's build tool) and logs the server's answer to bc_rencana_log.txt.
-- Stage (set before running): getgenv().BCPlanStage = 1..5 (see STAGES below), or nil for everything.
-- Other plan file: getgenv().BCPlanFile = "bc_rencana_penuh.json". A plan with its own "stages" list must be
-- placed one stage at a time (BCPlanStage = 1, 2, ...); BCPlanStage = nil with "lihat" shows every stage at once,
-- one colour per stage. Road guides follow the chosen stage.
-- Placing spends money. Check the preview first.
if game.GameId ~= 10757247806 and game.PlaceId ~= 128932993700586 then return end

local G = getgenv()
local MODE = (G.BCPlanMode == "pasang" or G.BCPlanMode == "sembunyi") and G.BCPlanMode or "lihat"
local PLAN_FILE = type(G.BCPlanFile) == "string" and G.BCPlanFile ~= "" and G.BCPlanFile or "bc_rencana.json"
local LOG_FILE, STATUS_FILE = "bc_rencana_log.txt", "bc_rencana_status.txt"
local function status(text)
  print("bc_rencana: " .. text)
  pcall(writefile, STATUS_FILE, os.date("%Y-%m-%d %H:%M:%S ") .. text .. "\n")
end
status("started, mode " .. MODE)
local FOLDER_NAME = "BCRencanaMarks"
local BATCH_LIMIT = 64          -- entries per PlaceBatch, same as the game
local REPLY_TIMEOUT = 20        -- seconds to wait for the server's answer per batch
local RETRY_LIMIT = 8           -- "placing too fast" retries, same as the game
local GROUND_RAY = 300

local RS = game:GetService("ReplicatedStorage")
local Http = game:GetService("HttpService")
local lp = game:GetService("Players").LocalPlayer
local PlotUtil = require(RS:WaitForChild("PlotUtil"))
local BuildCatalog = require(RS:WaitForChild("BuildCatalog"))

local function clearMarks()
  local old = workspace:FindFirstChild(FOLDER_NAME)
  if old then old:Destroy() end
end

local okRead, plan = pcall(function() return Http:JSONDecode(readfile(PLAN_FILE)) end)
if not okRead or type(plan) ~= "table" then
  status("cannot read " .. PLAN_FILE .. ": " .. tostring(plan))
  return
end
local plot = PlotUtil.GetOwnedPlot(lp.UserId)
if not plot then
  status("you have no plot on this server")
  return
end

-- stages: getgenv().BCPlanStage = 1..5 limits preview/placement to one stage; nil = everything
local STAGES = {
  { "services", "shops", "trees" },                                  -- 1 happiness: water towers, shops, trees
  { "buildings" },                                                   -- 2 capped factories + gas power
  { "factories" },                                                   -- 3 Standard Factory park (draw its roads first)
  { "houses", "house_shops", "house_trees", "house_towers" },        -- 4 new neighbourhood (draw its roads first)
  { "power", "parks" },                                              -- 5 wind turbines + park trees
}
local stage = tonumber(G.BCPlanStage)
if type(plan.stages) == "table" and #plan.stages > 0 then
  STAGES = {}
  local names = {}
  for i, s in ipairs(plan.stages) do
    STAGES[i] = s.groups or {}
    names[#names + 1] = ("%d = %s ($%s)"):format(i, tostring(s.name), tostring(s.cost))
  end
  if stage and not STAGES[stage] then
    status("no stage " .. stage .. ": getgenv().BCPlanStage = 1.." .. #STAGES .. " | " .. table.concat(names, " | "))
    return
  end
  -- preview without a stage = every stage at once; placing always needs one stage (it spends money)
  if MODE == "pasang" and not stage then
    status("pasang needs one stage: getgenv().BCPlanStage = 1.." .. #STAGES .. " | " .. table.concat(names, " | "))
    return
  end
end
local entries, entryStage = {}, {}
-- stages with their own file (big tree fills): read that file; when every stage is previewed only a sample is kept
local fileTotal = 0
for i, s in ipairs(plan.stages or {}) do
  if s.file and (not stage or stage == i) then fileTotal += tonumber(s.count) or 0 end
end
-- getgenv().BCPlanTreeAll = true draws 100% of the trees, no sampling (over a million parts: may freeze or crash)
local TREE_ALL = G.BCPlanTreeAll == true
local fileStride = (not TREE_ALL and not stage and fileTotal > 25000) and math.ceil(fileTotal / 25000) or 1
-- around your character every tree is drawn, so the real density is visible where you stand
local NEAR = tonumber(G.BCPlanNear) or 60
local nearU, nearV
do
  local root = lp.Character and lp.Character:FindFirstChild("HumanoidRootPart")
  if root and fileStride > 1 then
    local plotPart = PlotUtil.GetOwnedPlot(lp.UserId)
    if plotPart then
      local p = plotPart.CFrame:PointToObjectSpace(root.Position)
      nearU, nearV = p.X + plotPart.Size.X / 2, p.Z + plotPart.Size.Z / 2
    end
  end
end
for i, list in ipairs(STAGES) do
  if not stage or stage == i then
    local info = plan.stages and plan.stages[i]
    if info and info.file then
      local okFile, rows = pcall(function() return Http:JSONDecode(readfile(info.file)) end)
      if not okFile or type(rows) ~= "table" then
        status("cannot read " .. tostring(info.file) .. " (copy it next to " .. PLAN_FILE .. "): " .. tostring(rows))
        return
      end
      for n, e in ipairs(rows) do
        local near = nearU and math.abs(e.u - nearU) <= NEAR and math.abs(e.v - nearV) <= NEAR
        if near or (n - 1) % fileStride == 0 then
          entries[#entries + 1] = e
          entryStage[e] = i
        end
      end
      task.wait() -- let the game breathe between big files
    else
      for _, group in ipairs(list) do
        for _, e in ipairs(plan[group] or {}) do
          entries[#entries + 1] = e
          entryStage[e] = i
        end
      end
    end
  end
end
if fileStride > 1 then
  status(("preview: tree stages sampled 1 in %d (%d trees in those files)"):format(fileStride, fileTotal))
end
-- colour per stage when every stage is shown, so you can tell them apart
local STAGE_COLOURS = { Color3.fromRGB(255, 70, 70), Color3.fromRGB(255, 160, 40), Color3.fromRGB(255, 230, 60),
  Color3.fromRGB(120, 230, 80), Color3.fromRGB(60, 220, 200), Color3.fromRGB(70, 150, 255), Color3.fromRGB(150, 100, 255),
  Color3.fromRGB(240, 90, 220), Color3.fromRGB(200, 200, 200), Color3.fromRGB(90, 230, 120) }
status(("stage %s: %d entries"):format(stage and tostring(stage) or "all", #entries))

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
local function groundAt(pos)
  local exclude = { workspace:WaitForChild("PlacedRoads") }
  if lp.Character then exclude[#exclude + 1] = lp.Character end
  local marks = workspace:FindFirstChild(FOLDER_NAME)
  if marks then exclude[#exclude + 1] = marks end
  rayParams.FilterDescendantsInstances = exclude
  local hit = workspace:Raycast(pos + Vector3.new(0, GROUND_RAY / 2, 0), Vector3.new(0, -GROUND_RAY, 0), rayParams)
  return hit and hit.Position.Y or (plot.Position.Y + plot.Size.Y / 2)
end

local function toWorld(u, v)
  local p = plot.CFrame:PointToWorldSpace(Vector3.new(u - plot.Size.X / 2, 0, v - plot.Size.Z / 2))
  return Vector3.new(p.X, groundAt(p), p.Z)
end

if MODE == "sembunyi" then
  G.BCPlanShown = nil
  clearMarks()
  status("preview hidden")
  return
end

if MODE == "lihat" then
  local okPreview, errPreview = pcall(function()
  clearMarks() -- always redraw from the current bc_rencana.json (no rejoin needed)
  local folder = Instance.new("Folder")
  folder.Name = FOLDER_NAME
  local cost = 0
  -- a tree fill can be hundreds of thousands of trees: draw at most TREE_PREVIEW_MAX of them (evenly spread)
  -- one tree stage (30k) is drawn in full; tree files are already sampled (plus full density near you)
  local TREE_PREVIEW_MAX = TREE_ALL and math.huge or ((stage or fileStride > 1) and 60000 or 25000)
  local treeTotal, treeSeen, treeShown = 0, 0, 0
  for _, e in ipairs(entries) do if e.t == "Cypress Tree" then treeTotal += 1 end end
  local treeStride = math.max(1, math.ceil(treeTotal / TREE_PREVIEW_MAX))
  for _, e in ipairs(entries) do
    local item = BuildCatalog.GetItemByTemplateName(e.t)
    cost += item and item.cost or 0
    if e.t == "Cypress Tree" then
      treeSeen += 1
      if (treeSeen - 1) % treeStride ~= 0 then continue end
      treeShown += 1
    end
    local pos = toWorld(e.u, e.v)
    local part = Instance.new("Part")
    part.Anchored, part.CanCollide, part.CanQuery, part.CanTouch = true, false, false, false
    part.Material = Enum.Material.Neon
    local isTree = e.t == "Cypress Tree"
    local colors = { StripMall = Color3.fromRGB(255, 210, 60), ["Water Tower"] = Color3.fromRGB(80, 170, 255), StandardFactory = Color3.fromRGB(200, 120, 255),
      ResidentialHouse17 = Color3.fromRGB(120, 255, 200), WindTurbine = Color3.fromRGB(220, 220, 255) }
    part.Color = isTree and Color3.fromRGB(90, 230, 120) or colors[e.t] or Color3.fromRGB(255, 140, 40)
    local showAll = not stage and plan.stages ~= nil
    if showAll and not isTree then
      part.Color = STAGE_COLOURS[(entryStage[e] - 1) % #STAGE_COLOURS + 1]
    end
    -- all stages at once: only big buildings get a label (industry, resources, services), the rest stays light
    local category = item and item.category
    -- (not Water Towers / Solar / Wind: there are hundreds of them and their labels hid everything else)
    local small = item and (item.subcategory == "Water" or e.t == "SolarPanel" or e.t == "WindTurbine")
    local labelled = not showAll or ((category == "Industrial" or category == "Resources" or category == "Services") and not small)
    part.Transparency = 0.35
    part.Size = isTree and Vector3.new(1, 4, 1) or Vector3.new(e.w or 3, isTree and 4 or 3, e.d or 5)
    part.CFrame = CFrame.new(pos + Vector3.new(0, part.Size.Y / 2, 0)) * CFrame.Angles(0, math.rad(e.r or 0), 0)
    if labelled and not isTree and e.t ~= "SolarPanel" then -- thousands of trees/panels: no label, keeps the preview light
      local gui = Instance.new("BillboardGui")
      gui.Size = UDim2.fromOffset(120, 22)
      gui.StudsOffset = Vector3.new(0, 4, 0)
      gui.AlwaysOnTop = true
      gui.MaxDistance = 300
      local label = Instance.new("TextLabel")
      label.Size = UDim2.fromScale(1, 1)
      label.BackgroundTransparency = 0.3
      label.BackgroundColor3 = Color3.new(0, 0, 0)
      label.TextColor3 = part.Color
      label.Font = Enum.Font.GothamBold
      label.TextScaled = true
      label.Text = (item and item.displayName or e.t)
      label.Parent = gui
      gui.Parent = part
    end
    part.Parent = folder
  end
  -- new road guide lines: draw these roads by hand in the game first (the script cannot place island roads)
  local roadCount = 0
  for _, r in ipairs(plan.roads_new or {}) do
    local a, b = toWorld(r.from[1], r.from[2]), toWorld(r.to[1], r.to[2])
    local mid, length = (a + b) / 2, (b - a).Magnitude
    if length > 0.1 and (r.stage == nil or stage == nil or r.stage == stage) then
      roadCount += 1
      local line = Instance.new("Part")
      line.Anchored, line.CanCollide, line.CanQuery, line.CanTouch = true, false, false, false
      line.Material = Enum.Material.Neon
      line.Color = Color3.new(1, 1, 1)
      line.Transparency = 0.2
      line.Size = Vector3.new(2, 0.4, length)
      line.CFrame = CFrame.lookAt(mid + Vector3.new(0, 0.5, 0), b + Vector3.new(0, 0.5, 0))
      line.Parent = folder
    end
  end
  -- port markers: tall column at the coast point, placed by hand with the game's coast snap
  for _, m in ipairs(plan.markers or {}) do
    local pos = toWorld(m.u, m.v)
    local pole = Instance.new("Part")
    pole.Anchored, pole.CanCollide, pole.CanQuery, pole.CanTouch = true, false, false, false
    pole.Material = Enum.Material.Neon
    pole.Color = m.t == "ContainerTerminal" and Color3.fromRGB(0, 230, 255) or Color3.fromRGB(255, 60, 255)
    pole.Transparency = 0.3
    pole.Size = Vector3.new(3, 40, 3)
    pole.CFrame = CFrame.new(pos + Vector3.new(0, 20, 0))
    local gui = Instance.new("BillboardGui")
    gui.Size = UDim2.fromOffset(210, 40)
    gui.StudsOffset = Vector3.new(0, 24, 0)
    gui.AlwaysOnTop = true
    gui.MaxDistance = 3000
    local label = Instance.new("TextLabel")
    label.Size = UDim2.fromScale(1, 1)
    label.BackgroundTransparency = 0.3
    label.BackgroundColor3 = Color3.new(0, 0, 0)
    label.TextColor3 = pole.Color
    label.Font = Enum.Font.GothamBold
    label.TextScaled = true
    label.Text = ("%s here\nface %s (place by hand)"):format(m.t == "ContainerTerminal" and "Container Port" or "Shipyard Drydock", tostring(m.facing))
    label.Parent = gui
    gui.Parent = pole
    pole.Parent = folder
  end
  folder.Parent = workspace
  G.BCPlanShown = true
  status(("preview of %d buildings + %d port markers + %d road guides, total cost $%d%s. BCPlanMode = \"pasang\" builds them.")
    :format(#entries, #(plan.markers or {}), roadCount, cost,
      treeStride > 1 and (" (trees: drawing 1 in %d, %d of %d)"):format(treeStride, treeShown, treeTotal) or ""))
  end)
  if not okPreview then status("preview error: " .. tostring(errPreview)) end
  return
end

-- ===== pasang =====
clearMarks()
G.BCPlanShown = nil
local Remotes = RS:WaitForChild("BuildPlacementRemotes")
local PlaceBatch, RoadPlaced = Remotes:WaitForChild("PlaceBatch"), Remotes:WaitForChild("RoadPlaced")
local log = { "bc_rencana " .. os.date("%Y-%m-%d %H:%M:%S") .. " | " .. #entries .. " entries" }
local reply = {}
local conn = RoadPlaced.OnClientEvent:Connect(function(template, count, _, batchId, ok, reason)
  if batchId then reply[batchId] = { template = template, count = count, ok = ok, reason = reason } end
end)

local serial = 0
local function sendBatch(batch)
  for attempt = 1, RETRY_LIMIT do
    serial += 1
    local id = "bc_rencana:" .. serial
    PlaceBatch:FireServer(batch, id)
    local deadline = os.clock() + REPLY_TIMEOUT
    while not reply[id] and os.clock() < deadline do task.wait(0.05) end
    local r = reply[id]
    if not r then return false, "no answer from server" end
    if r.reason == "Placing too fast, wait a moment" or r.reason == "Still placing the last batch" then
      task.wait(1 + attempt)
    else
      return r.ok ~= false, tostring(r.reason or ""), r.count
    end
  end
  return false, "still too fast after retries"
end

local batch, placedOk, failed = {}, 0, 0
local function flush()
  if #batch == 0 then return end
  local ok, reason, count = sendBatch(batch)
  log[#log + 1] = ("batch of %d: ok=%s count=%s reason=%s"):format(#batch, tostring(ok), tostring(count), reason)
  -- the server answers e.g. "Placed 12 of 14: This space is occupied": count = how many really went in
  local placed = ok and math.clamp(tonumber(count) or #batch, 0, #batch) or 0
  placedOk += placed
  failed += #batch - placed
  batch = {}
  if #log % 10 == 0 then -- long stages (tree fill): progress in bc_rencana_status.txt
    status(("placing: %d of %d sent, %d accepted, %d failed"):format(placedOk + failed, #entries, placedOk, failed))
  end
end
for _, e in ipairs(entries) do
  batch[#batch + 1] = { t = e.t, p = toWorld(e.u, e.v), r = e.r or 0 }
  if #batch >= BATCH_LIMIT then flush() end
end
flush()
conn:Disconnect()
pcall(writefile, LOG_FILE, table.concat(log, "\n") .. "\n")
status(("sent %d, accepted %d, failed %d (details in %s)"):format(#entries, placedOk, failed, LOG_FILE))
