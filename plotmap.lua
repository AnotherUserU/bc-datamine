-- Build and Conquer (island servers): save the ground map of YOUR island for plot planning. READ ONLY.
-- Uses the game's own island data (IslandGen.HeightAt / WaterAt, the same calls the build checks use).
-- One cell = CELL studs in plot space (x to the plot's right, z to its back; centre of the plot = 0,0).
-- Each row is a string, one character per cell:
--   "~" open sea   "w" river/lake water   "0".."9","A".."Z","a".."z" land height in whole studs (0..61, clamped)
-- Output: bc_plotmap.json in the executor workspace.
if game.GameId ~= 10757247806 and game.PlaceId ~= 128932993700586 then return end

local CELL = 2   -- 2 studs: narrow river channels of Delta islands were missed at 4
local OUT = "bc_plotmap.json"
local HEIGHT_CHARS = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz"
local YIELD_EVERY_ROWS = 8

local RS = game:GetService("ReplicatedStorage")
local Http = game:GetService("HttpService")
local lp = game:GetService("Players").LocalPlayer
local PlotUtil = require(RS:WaitForChild("PlotUtil"))
local IslandPads = require(RS:WaitForChild("IslandPads"))
local IslandGen = require(RS:WaitForChild("IslandGen"))

local plot = PlotUtil.GetOwnedPlot(lp.UserId)
local ground = plot and IslandPads.GroundFor(plot)
if not ground then
  warn("bc_plotmap: no island ground for your plot (claim a plot on an island server and wait until it is built)")
  return
end

local halfX, halfZ = plot.Size.X / 2, plot.Size.Z / 2
local cols, rowsCount = math.floor(plot.Size.X / CELL), math.floor(plot.Size.Z / CELL)
local rows, counts = {}, { sea = 0, lake = 0, land = 0 }
for r = 0, rowsCount - 1 do
  local z = -halfZ + (r + 0.5) * CELL
  local chars = table.create(cols)
  for c = 0, cols - 1 do
    local x = -halfX + (c + 0.5) * CELL
    local h = IslandGen.HeightAt(ground, x, z)
    local ch
    -- same rule as the game's build check (IslandGen pad solve): water = height < 0.25 OR WaterAt (rivers above 0 too)
    local river = IslandGen.WaterAt(ground.island, x, z) ~= nil
    if river then
      ch = "w"; counts.lake += 1
    elseif h < 0.25 then
      ch = "~"; counts.sea += 1
    else
      local i = math.clamp(math.floor(h + 0.5), 0, #HEIGHT_CHARS - 1) + 1
      ch = HEIGHT_CHARS:sub(i, i)
      counts.land += 1
    end
    chars[c + 1] = ch
  end
  rows[r + 1] = table.concat(chars)
  if r % YIELD_EVERY_ROWS == 0 then
    task.wait()
    if r % 128 == 0 then print(("bc_plotmap: %d%%"):format(math.floor(r / rowsCount * 100))) end
  end
end

local cf = plot.CFrame
writefile(OUT, Http:JSONEncode({
  at = os.date("%Y-%m-%d %H:%M:%S"),
  placeId = game.PlaceId,
  cell = CELL,
  plotSize = { plot.Size.X, plot.Size.Z },
  plotCFrame = { cf:GetComponents() },
  island = {
    kind = plot:GetAttribute("IslandKind"), seed = plot:GetAttribute("IslandSeed"),
    size = plot:GetAttribute("IslandSize"), startChunk = plot:GetAttribute("IslandStartChunk"),
    slot = plot:GetAttribute("IslandSlotName"),
  },
  unlockedChunks = lp:GetAttribute("UnlockedLandChunks"),
  legend = { sea = "~", lake = "w", land = HEIGHT_CHARS },
  counts = counts,
  rows = rows,
}))
print(("bc_plotmap: saved %s (%dx%d cells of %d studs; land %d, sea %d, river/lake %d)"):format(OUT, cols, rowsCount, CELL, counts.land, counts.sea, counts.lake))
