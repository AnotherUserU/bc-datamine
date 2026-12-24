-- Build and Conquer: map of the main island (rivers, bridges, coast). READ ONLY, INTERNAL (Potassium).
-- Looks straight down every STEP studs, like the game's own Flight Planner, and writes bc_rivermap.txt in the workspace folder.
-- Three rows of text for each line of a cell: kind, height, and which part was hit.
--   kind: "~" water  "#" ground  "B" a part with water under it  "P" a part with ground under it  "V" a part with nothing under it  "." not loaded
--   height: 0-9A-Za-z = studs above -6      part: index into the NAMES list at the end ("-" = none)
if game.GameId ~= 10757247806 and game.PlaceId ~= 128932993700586 then return end
local G = (getgenv and getgenv()) or _G
G.BC_RIVERMAP_RUN = (G.BC_RIVERMAP_RUN or 0) + 1   -- running it again stops the older one
local RUN = G.BC_RIVERMAP_RUN
local X0, Z0, X1, Z1, CELL, STEP, WORKERS, WAIT = -4000, -2000, 2800, 4000, 400, 10, 4, 9
if G.BC_RIVERMAP_AREA == "city" then X0, Z0, X1, Z1, STEP = -2400, 400, 0, 2400, 4 end   -- around City only, close enough for narrow bridges
local OUT, CODE = G.BC_RIVERMAP_AREA == "city" and "bc_rivermap_city.txt" or "bc_rivermap.txt", "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz"
local lp = game:GetService("Players").LocalPlayer
local function say(text)
  print("bc_rivermap: " .. text)
  pcall(function() game:GetService("StarterGui"):SetCore("SendNotification", { Title = "River map", Text = text, Duration = 6 }) end)
end
local all, ground = RaycastParams.new(), RaycastParams.new()
all.IgnoreWater, ground.IgnoreWater = false, false
all.FilterType, ground.FilterType = Enum.RaycastFilterType.Exclude, Enum.RaycastFilterType.Include
ground.FilterDescendantsInstances = { workspace.Terrain }
local skip = {}   -- things that move are not the map
for _, n in ipairs({ "Squads", "MilitaryTrucks", "Helicopters", "Ships", "HelicopterEffects" }) do skip[#skip + 1] = workspace:FindFirstChild(n) end
if lp.Character then skip[#skip + 1] = lp.Character end
all.FilterDescendantsInstances = skip
local DOWN = Vector3.new(0, -3000, 0)
local function look(x, z, params) return workspace:Raycast(Vector3.new(x, 1500, z), DOWN, params) end
local function wet(hit) return hit.Material == Enum.Material.Water end
local names, index = {}, {}
local function nameOf(part)
  local model = part:FindFirstAncestorOfClass("Model")
  if part.Name:sub(1, 11) == "TerrainCol_" then return "-" end   -- plain ground
  local n = (model and model ~= workspace and model.Name .. "/" or "") .. part.Name
  if not index[n] and #names < #CODE then names[#names + 1] = n index[n] = #names end
  return index[n] and CODE:sub(index[n], index[n]) or "-"
end
local function scan(x0, z0)
  local rows, missing = {}, 0
  for z = z0 + STEP / 2, z0 + CELL - STEP / 2, STEP do
    local k, h, p = {}, {}, {}
    for x = x0 + STEP / 2, x0 + CELL - STEP / 2, STEP do
      local hit = look(x, z, all)
      local kind, part = ".", "-"
      if not hit then missing += 1
      elseif hit.Instance == workspace.Terrain then kind = wet(hit) and "~" or "#"
      else
        local under = look(x, z, ground)
        kind, part = not under and "V" or wet(under) and "B" or "P", nameOf(hit.Instance)
      end
      local y = hit and math.clamp(math.floor(hit.Position.Y + 6.5), 0, #CODE - 1) + 1
      k[#k + 1], h[#h + 1], p[#p + 1] = kind, y and CODE:sub(y, y) or "-", part
    end
    rows[#rows + 1] = table.concat(k) .. "\n" .. table.concat(h) .. "\n" .. table.concat(p)
    task.wait()
  end
  return table.concat(rows, "\n"), missing
end
local function loaded(x0, z0)
  for i = 0, 2 do for j = 0, 2 do if not look(x0 + CELL * (0.1 + 0.4 * i), z0 + CELL * (0.1 + 0.4 * j), all) then return false end end end
  return true
end
local cells = {}
for z = Z0, Z1 - CELL, CELL do for x = X0, X1 - CELL, CELL do cells[#cells + 1] = { x = x, z = z, missing = math.huge } end end
local function save()
  local out = { ("RIVERMAP x0=%d z0=%d x1=%d z1=%d cell=%d step=%d"):format(X0, Z0, X1, Z1, CELL, STEP) }
  for _, c in ipairs(cells) do if c.text then out[#out + 1] = ("CELL %d %d missing=%d\n%s"):format(c.x, c.z, c.missing, c.text) end end
  out[#out + 1] = "NAMES\n" .. table.concat(names, "\n")
  local ok, err = pcall(writefile, OUT, table.concat(out, "\n"))
  if not ok then say("Could not save: " .. tostring(err)) end
end
local function pass(list, wait_)
  local nextOne, done, live = 0, 0, WORKERS
  for _ = 1, WORKERS do
    task.spawn(function()
      while nextOne < #list and G.BC_RIVERMAP_RUN == RUN do
        nextOne += 1
        local c = list[nextOne]
        local mid = Vector3.new(c.x + CELL / 2, 2, c.z + CELL / 2)
        local t0 = os.clock()
        task.spawn(function() pcall(lp.RequestStreamAroundAsync, lp, mid, wait_) end)   -- not waited for: it can queue for minutes
        while not loaded(c.x, c.z) and os.clock() - t0 < wait_ do task.wait(0.25) end
        task.wait(1)   -- bridges come a moment after the ground
        local ok, text, missing = pcall(scan, c.x, c.z)
        if ok and missing < c.missing then c.text, c.missing = text, missing end
        if not ok then warn("bc_rivermap: " .. tostring(text)) end
        done += 1
        if done % (STEP < 10 and 10 or 40) == 0 then say(("%d of %d"):format(done, #list)) save() end
      end
      live -= 1
    end)
  end
  while live > 0 do task.wait(0.5) end
end
task.spawn(function()
  say("Started, about " .. (STEP < 10 and 2 or 7) .. " minutes. Keep playing, only do not leave the server.")
  pass(cells, WAIT)
  local again = {}
  for _, c in ipairs(cells) do if c.missing > 0 then again[#again + 1] = c end end
  if #again > 0 and G.BC_RIVERMAP_RUN == RUN then say(#again .. " places once more") pass(again, WAIT * 2) end
  if G.BC_RIVERMAP_RUN ~= RUN then return end
  save()
  local left = 0
  for _, c in ipairs(cells) do left += c.missing end
  say(("Done. %.1f%% of the map loaded"):format(100 - left / (#cells * (CELL / STEP) ^ 2) * 100))
end)
