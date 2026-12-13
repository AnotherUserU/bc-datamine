-- Build and Conquer (island servers): save the shape of every road of yours as a line of points. READ ONLY.
-- Decodes each road's RoadSegment attribute with the game's own RoadNetwork functions
-- (FromBase64 -> DecodeSegment -> Insert -> Samples), the same path the road renderer uses.
-- Output: bc_roadmap.json (roads: template, id, length, points x/z in road-network space; plus the plot CFrame).
if game.GameId ~= 10757247806 and game.PlaceId ~= 128932993700586 then return end

local OUT = "bc_roadmap.json"
local POINT_EVERY = 2 -- keep every Nth sample (samples are ~1 stud apart)
local MAX_ERRORS_LOGGED = 5

local RS = game:GetService("ReplicatedStorage")
local Http = game:GetService("HttpService")
local lp = game:GetService("Players").LocalPlayer
local RoadNetwork = require(RS:WaitForChild("RoadNetwork"))
local PlotUtil = require(RS:WaitForChild("PlotUtil"))

local function round1(n) return math.floor(n * 10 + 0.5) / 10 end

local roads, errors = {}, {}
for i, model in ipairs(workspace:WaitForChild("PlacedRoads"):GetChildren()) do
  local encoded = model:GetAttribute("RoadSegment")
  if model:GetAttribute("PlacementOwnerUserId") == lp.UserId and type(encoded) == "string" then
    local ok, err = pcall(function()
      local raw = RoadNetwork.FromBase64(encoded)
      local seg, nodeA, nodeB = RoadNetwork.DecodeSegment(raw)
      assert(type(seg) == "table", "decode failed")
      local net = RoadNetwork.New()
      assert(RoadNetwork.Insert(net, seg, { nodeA, nodeB }), "insert failed")
      local s = RoadNetwork.Samples(net, seg.id)
      assert(s, "no samples")
      local xs, zs = {}, {}
      for k = 1, s.N, POINT_EVERY do xs[#xs + 1] = round1(s.x[k]); zs[#zs + 1] = round1(s.z[k]) end
      if (s.N - 1) % POINT_EVERY ~= 0 then xs[#xs + 1] = round1(s.x[s.N]); zs[#zs + 1] = round1(s.z[s.N]) end
      roads[#roads + 1] = {
        t = model:GetAttribute("RoadTemplateName"), id = model:GetAttribute("PlacementId"),
        length = round1(s.length), x = xs, z = zs,
      }
    end)
    if not ok and #errors < MAX_ERRORS_LOGGED then errors[#errors + 1] = tostring(model:GetAttribute("RoadTemplateName")) .. ": " .. tostring(err) end
  end
  if i % 500 == 0 then task.wait() end
end

local plot = PlotUtil.GetOwnedPlot(lp.UserId)
writefile(OUT, Http:JSONEncode({
  at = os.date("%Y-%m-%d %H:%M:%S"),
  plotCFrame = plot and { plot.CFrame:GetComponents() } or nil,
  plotSize = plot and { plot.Size.X, plot.Size.Z } or nil,
  errors = errors,
  roads = roads,
}))
print(("bc_roadmap: %d roads saved to %s, %d errors%s"):format(#roads, OUT, #errors, #errors > 0 and (" (first: " .. errors[1] .. ")") or ""))
