-- Build and Conquer: exact map of the main island (rivers, bridges, coast). READ ONLY, INTERNAL (Potassium).
-- Looks straight down, like the game's own Flight Planner. First around City every 2 studs, then the whole island every 4.
-- Files in the workspace folder: bc_rivermap_city.txt, bc_rivermap.txt. For each line of a cell two rows of text:
--   kind: "~" sea or river  "#" ground  "B" something with water under it (a bridge)  "P" something with ground under it  "." not loaded
--   height: 0-9A-Za-z = studs above -6
-- At the end PARTS: every road, bridge or building part that was hit: name | x y z | size | turn in degrees
if game.GameId ~= 10757247806 and game.PlaceId ~= 128932993700586 then return end
local G = (getgenv and getgenv()) or _G
G.BC_RIVERMAP_RUN = (G.BC_RIVERMAP_RUN or 0) + 1   -- running it again stops the older one
local RUN = G.BC_RIVERMAP_RUN
local AREAS = {
  { name = "City", file = "bc_rivermap_city.txt", x0 = -2400, z0 = 400, x1 = 0, z1 = 2400, cell = 400, step = 2 },
  { name = "The island", file = "bc_rivermap.txt", x0 = -4000, z0 = -2000, x1 = 2800, z1 = 4000, cell = 400, step = 4 },
}
local WORKERS, WAIT, CODE = 4, 12, "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz"
local lp = game:GetService("Players").LocalPlayer
local function current() return G.BC_RIVERMAP_RUN == RUN end
local function say(text)
  print("bc_rivermap: " .. text)
  pcall(function() game:GetService("StarterGui"):SetCore("SendNotification", { Title = "River map", Text = text, Duration = 6 }) end)
end
local skip = {}   -- things that move are not the map
for _, n in ipairs({ "Squads", "MilitaryTrucks", "Helicopters", "Ships", "HelicopterEffects" }) do skip[#skip + 1] = workspace:FindFirstChild(n) end
if lp.Character then skip[#skip + 1] = lp.Character end
local params = RaycastParams.new()
params.FilterType, params.IgnoreWater, params.FilterDescendantsInstances = Enum.RaycastFilterType.Exclude, false, skip
local DOWN = Vector3.new(0, -3000, 0)
local function look(x, y, z) return workspace:Raycast(Vector3.new(x, y, z), DOWN, params) end
local group = setmetatable({}, { __mode = "k" })   -- part -> "~", "#" or its name
local function kindOf(part)
  local k = group[part]
  if not k then
    local model = part:FindFirstAncestorOfClass("Model")
    local m = model and model ~= workspace and model.Name or ""
    if part.Name == "SeaWater" or m == "SeaWater" then k = "~"
    elseif part == workspace.Terrain or part.Name:sub(1, 10) == "TerrainCol" then k = "#"
    else k = m .. "/" .. part.Name end
    group[part] = k
  end
  return k
end
local function scan(a, x0, z0)
  local rows, missing, sea, parts, last = {}, 0, 0, {}, os.clock()
  for z = z0 + a.step / 2, z0 + a.cell - a.step / 2, a.step do
    local k, h = {}, {}
    for x = x0 + a.step / 2, x0 + a.cell - a.step / 2, a.step do
      local hit = look(x, 1500, z)
      local kind = "."
      if not hit then missing += 1
      else
        kind = kindOf(hit.Instance)
        if kind == "~" then sea += 1
        elseif kind ~= "#" then
          parts[hit.Instance] = kind
          local under, y = "#", hit.Position.Y
          for _ = 1, 6 do   -- through the deck and its beams down to water or ground
            local below = look(x, y - 0.2, z)
            if not below then break end
            local b = kindOf(below.Instance)
            if b == "~" or b == "#" then under = b break end
            y = below.Position.Y
          end
          kind = under == "~" and "B" or "P"
        end
      end
      local y = hit and math.clamp(math.floor(hit.Position.Y + 6.5), 0, #CODE - 1) + 1
      k[#k + 1], h[#h + 1] = kind, y and CODE:sub(y, y) or "-"
    end
    rows[#rows + 1] = table.concat(k) .. "\n" .. table.concat(h)
    if os.clock() - last > 0.004 then task.wait() last = os.clock() end
  end
  return table.concat(rows, "\n"), missing, sea, parts
end
local function sample(a, c)   -- how much of a cell is there: ground tiles come one after the other, the sea is there at once
  local n, none = 0, 0
  for i = 0, 19 do for j = 0, 19 do
    local hit = look(c.x + a.cell * (i + 0.5) / 20, 1500, c.z + a.cell * (j + 0.5) / 20)
    if not hit then none += 1 elseif kindOf(hit.Instance) ~= "~" then n += 1 end
  end end
  return n, none
end
local function run(a)
  local cells, all = {}, {}
  for z = a.z0, a.z1 - a.cell, a.cell do for x = a.x0, a.x1 - a.cell, a.cell do cells[#cells + 1] = { x = x, z = z } end end
  local function save()
    local out = { ("RIVERMAP2 x0=%d z0=%d x1=%d z1=%d cell=%d step=%d"):format(a.x0, a.z0, a.x1, a.z1, a.cell, a.step) }
    for _, c in ipairs(cells) do if c.text then out[#out + 1] = ("CELL %d %d missing=%d\n%s"):format(c.x, c.z, c.missing, c.text) end end
    out[#out + 1] = "PARTS"
    for _, line in pairs(all) do out[#out + 1] = line end
    local ok, err = pcall(writefile, a.file, table.concat(out, "\n"))
    if not ok then say("Could not save: " .. tostring(err)) end
  end
  local nextOne, live, done = 0, WORKERS, 0
  for _ = 1, WORKERS do
    task.spawn(function()
      while nextOne < #cells and current() do
        nextOne += 1
        local c = cells[nextOne]
        task.spawn(function() pcall(lp.RequestStreamAroundAsync, lp, Vector3.new(c.x + a.cell / 2, 2, c.z + a.cell / 2), WAIT) end)   -- not waited for: it can queue for minutes
        local t0, before, same = os.clock(), -1, 0
        while current() and os.clock() - t0 < WAIT and same < 3 do   -- until nothing new came for a moment
          local n, none = sample(a, c)
          same = none == 0 and n == before and same + 1 or 0
          before = n
          task.wait(0.6)
        end
        local ok, text, missing, sea, parts = pcall(scan, a, c.x, c.z)
        if ok then
          c.text, c.missing = text, missing
          for part, name in pairs(parts) do
            pcall(function()
              local p, s, _, yaw = part.Position, part.Size, part.CFrame:ToOrientation()
              local key = ("%s | %.1f %.1f %.1f | %.1f %.1f %.1f | %.1f"):format(name, p.X, p.Y, p.Z, s.X, s.Y, s.Z, math.deg(yaw))
              all[key] = key
            end)
          end
        else warn("bc_rivermap: " .. tostring(text)) end
        done += 1
        if done % math.ceil(#cells / 6) == 0 then say(("%s: %d of %d"):format(a.name, done, #cells)) end
      end
      live -= 1
    end)
  end
  while live > 0 do task.wait(0.5) end
  if not current() then return end
  save()
  local left = 0
  for _, c in ipairs(cells) do left += c.missing or 0 end
  say(("%s done, %.1f%% loaded"):format(a.name, 100 - left / (#cells * (a.cell / a.step) ^ 2) * 100))
end
task.spawn(function()
  say("Started. City first (about 1 minute), then the island (about 8). Do not leave the server.")
  for _, a in ipairs(AREAS) do if current() then run(a) end end
  if current() then say("All done") end
end)
