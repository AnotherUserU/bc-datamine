-- Build and Conquer: auto trade routes. Picks the set of trading nations that earns the most over the next
-- ships, using the game's own trade maths (TradeCatalog.AutoPlan / Price / RareMetalsFor / PortInfo):
-- each ship fills its containers with the best-paying stock for that nation and the rest sails as general
-- cargo (worth far less), your ports take turns over the route list, and stock runs out as ships load.
-- Every nation set that fits your trade slots is simulated; the best one is set with goods = "Auto".
-- Modes (set before running):
--   getgenv().BCTradeMode = "lihat"  (default) only prints the best routes and their value, changes nothing
--   getgenv().BCTradeMode = "jalan"  keeps checking every CHECK_SECONDS and switches routes when it pays
-- Run again = stop. Log: bc_autotrade_log.txt
if game.GameId ~= 10757247806 and game.PlaceId ~= 128932993700586 then return end

local G = getgenv()
if G.BCTradeRun then
  G.BCTradeRun = nil
  print("bc_autotrade: stopped")
  return
end
local RUN_ID = {}
G.BCTradeRun = RUN_ID
local MODE = G.BCTradeMode == "jalan" and "jalan" or "lihat"

local CHECK_SECONDS = 30
local SHIPS_AHEAD_PER_PORT = 2   -- simulate this many ships per working port
local SWITCH_GAIN = 0.03         -- switch only when the best set beats the current one by 3 %
local SET_GAP = 0.6              -- seconds between SetRoute calls (remote allows 2/s)
local LOG_FILE = "bc_autotrade_log.txt"

local RS = game:GetService("ReplicatedStorage")
local lp = game:GetService("Players").LocalPlayer
local FIND_TIMEOUT = 10
local TradeCatalog, GetInventory, SetRoute -- filled by setup(); a missing piece is logged, never waited on forever

local log = {}
local function note(s)
  print("bc_autotrade: " .. s)
  log[#log + 1] = os.date("%H:%M:%S ") .. s
  if #log > 200 then table.remove(log, 1) end
  pcall(writefile, LOG_FILE, table.concat(log, "\n") .. "\n")
end

local function find(parent, name)
  local child = parent and parent:WaitForChild(name, FIND_TIMEOUT)
  if not child then error(("missing %s.%s on this server"):format(parent and parent:GetFullName() or "?", name), 0) end
  return child
end

local function setup()
  TradeCatalog = require(find(RS, "TradeCatalog"))
  for _, fn in ipairs({ "AutoPlan", "Price", "RareMetalsFor", "PortInfo", "DecodePorts", "DecodeState", "Unlocked", "Nation", "Good" }) do
    if type(TradeCatalog[fn]) ~= "function" then error("TradeCatalog." .. fn .. " missing (game version differs)", 0) end
  end
  GetInventory = find(find(RS, "ResourceInventoryRemotes"), "GetInventory")
  SetRoute = find(find(RS, "TradeRemotes"), "SetRoute")
end

-- same stock reading as the game's PortReport.held()
local function held(inv, resource)
  return tonumber(inv[resource .. "ForSale"]) or ((tonumber(inv[resource]) or 0) + (tonumber(inv[resource .. "AtMines"]) or 0))
end

local function readStock()
  local ok, inv = pcall(GetInventory.InvokeServer, GetInventory)
  if not ok or type(inv) ~= "table" then return nil end
  local stock = {}
  for _, good in ipairs(TradeCatalog.Goods) do
    if good.resource then stock[good.id] = held(inv, good.resource) end
  end
  return stock, held(inv, "Rare Metals")
end

local function workingPorts()
  local ports = {}
  for _, entry in ipairs(TradeCatalog.DecodePorts(lp:GetAttribute(TradeCatalog.PortsAttribute))) do
    if entry.s == "waiting" or entry.s == "inbound" or entry.s == "trading" then
      local info = TradeCatalog.PortInfo(entry.t, entry.l, entry.q)
      if info then ports[#ports + 1] = { at = entry.at or math.huge, containers = info.containers, general = info.general or 1 } end
    end
  end
  table.sort(ports, function(a, b) return a.at < b.at end)
  return ports
end

-- value of one ship for a nation, with the game's rare-metal rule (from level 4 a load of made goods needs
-- 1 rare metal per $1,500, else it is paid at level 3 prices); stock and rare metals are used up
local function shipValue(nation, stock, rare, containers, generalFactor, level)
  local plan, left = TradeCatalog.AutoPlan(nation, stock, containers, level)
  local value = 0
  for _, load in ipairs(plan) do
    local need = TradeCatalog.RareMetalsFor(load.good, load.lots, level)
    local priced = level
    if need > 0 then
      if need <= rare.n then rare.n -= need else priced = math.min(level, TradeCatalog.PricedLevel) end
    end
    value += load.lots * (TradeCatalog.Price(nation, load.good, priced) or 0)
    stock[load.good.id] = (stock[load.good.id] or 0) - load.lots * load.good.lot
  end
  local general = TradeCatalog.Good("General")
  value += (left or 0) * (TradeCatalog.Price(nation, general) or general.value) * generalFactor
  return value
end

local function simulate(nations, ports, stock0, rare0, level)
  local stock, rare, total = table.clone(stock0), { n = rare0 }, 0
  local turn = 0
  for _ = 1, SHIPS_AHEAD_PER_PORT do
    for _, port in ipairs(ports) do
      turn += 1
      total += shipValue(nations[(turn - 1) % #nations + 1], stock, rare, port.containers, port.general, level)
    end
  end
  return total
end

-- every nation set with size between `minSize` and `maxSize` (order: highest single-ship value first)
local function combos(list, minSize, maxSize)
  local out = {}
  local function walk(start, picked)
    if #picked >= minSize then out[#out + 1] = table.clone(picked) end
    if #picked >= maxSize then return end
    for i = start, #list do
      picked[#picked + 1] = list[i]
      walk(i + 1, picked)
      picked[#picked] = nil
    end
  end
  walk(1, {})
  return out
end

local function names(set)
  local t = {}
  for _, n in ipairs(set) do t[#t + 1] = n.name end
  return table.concat(t, " + ")
end

local function check()
  local stock, rare = readStock()
  if not stock then return note("no inventory answer, try again later") end
  local ports = workingPorts()
  if #ports == 0 then return note("no working trade port") end
  local level = tonumber(lp:GetAttribute("HighestCityLevel")) or 1
  local state = TradeCatalog.DecodeState(lp:GetAttribute(TradeCatalog.StateAttribute))
  local slots = math.max(1, math.floor(tonumber(lp:GetAttribute(TradeCatalog.SlotsAttribute)) or 1))
  local unlocked = {}
  for _, nation in ipairs(TradeCatalog.Nations) do
    if TradeCatalog.Unlocked(nation, state.ships) then unlocked[#unlocked + 1] = nation end
  end
  local current = {}
  for _, r in ipairs(state.routes) do current[#current + 1] = TradeCatalog.Nation(r.n) end
  local minSize = math.max(1, math.min(#current, slots))
  local best, bestValue = nil, -1
  for _, set in ipairs(combos(unlocked, minSize, math.min(slots, #unlocked))) do
    -- order inside a set: best single nation first, so the first ship goes to it
    table.sort(set, function(a, b)
      local sa, sb = table.clone(stock), table.clone(stock)
      return shipValue(a, sa, { n = rare }, ports[1].containers, ports[1].general, level)
        > shipValue(b, sb, { n = rare }, ports[1].containers, ports[1].general, level)
    end)
    local v = simulate(set, ports, stock, rare, level)
    if v > bestValue then best, bestValue = set, v end
  end
  local currentValue = #current > 0 and simulate(current, ports, stock, rare, level) or 0
  local ships = #ports * SHIPS_AHEAD_PER_PORT
  note(("now: %s = $%d per %d ships | best: %s = $%d (+%.0f%%)")
    :format(#current > 0 and names(current) or "none", currentValue, ships, names(best), bestValue,
      currentValue > 0 and (bestValue / currentValue - 1) * 100 or 100))
  if MODE ~= "jalan" then return end
  local same = #best == #current
  for i = 1, #best do same = same and current[i] == best[i] end
  if same or (currentValue > 0 and bestValue < currentValue * (1 + SWITCH_GAIN)) then return end
  for i, nation in ipairs(best) do
    SetRoute:FireServer(i, nation.id, "Auto")
    task.wait(SET_GAP)
  end
  note("routes set: " .. names(best) .. " (goods = Auto)")
end

task.spawn(function()
  note("started, mode " .. MODE)
  local ready, why = pcall(setup)
  if not ready then
    note("cannot start: " .. tostring(why))
    G.BCTradeRun = nil
    return
  end
  repeat
    local ok, err = pcall(check)
    if not ok then note("error: " .. tostring(err)) end
    if MODE ~= "jalan" then break end
    task.wait(CHECK_SECONDS)
  until G.BCTradeRun ~= RUN_ID
  if MODE ~= "jalan" then G.BCTradeRun = nil end
end)
print("bc_autotrade: " .. (MODE == "jalan" and "running (run again to stop)" or "checking once (lihat mode)"))
