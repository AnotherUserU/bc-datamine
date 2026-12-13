-- Build and Conquer: production dashboard. What your city makes and uses per minute, read the same way the
-- game's own City Stats panel does (attributes on your buildings), plus money and units measured over the
-- last 60 seconds. "Income rate" = the game's own net per payout (Finance panel) x payouts per minute;
-- "Measured" = real change of your cash (includes trade income and everything you spend).
-- READ ONLY: sends nothing to the server.
-- Run once = on, run again = off. Indonesian text: run  getgenv().BCDashLang = "id"  first.
-- Drag the panel by its title. RightControl hides/shows it.
if game.GameId ~= 10757247806 and game.PlaceId ~= 128932993700586 then return end

local G = getgenv()
local TEXTS = {
  en = {
    title = "City dashboard (per minute)",
    city = "CITY", level = "Highest level", pop = "population", mainland = "Mainland rare metals",
    houses = "Residents in houses", apartments = "in apartments",
    support = "Service capacity", unsupported = "unserved citizens",
    off = "bc_dashboard: off", on = "bc_dashboard: on (RightControl = hide/show, run again = off)",
    money = "MONEY", cash = "Cash", measured = "Measured", rate = "Income rate", netPay = "net per payday",
    breakdown = "gross $%s %s bonus, -$%s crime/war, -$%s cap, -$%s upkeep, -$%s fleet",
    nextPay = "Next payday", passive = "Passive taper", lost = "Lost (apartments/offices)",
    resources = "RESOURCES  stock / cap   +made  -used  =net", units = "UNITS MADE (last 60 s)",
    none = "  nothing yet", waiting = "collecting data...", sec = "%ds",
  },
  id = {
    title = "Dashboard kota (per menit)",
    city = "KOTA", level = "Level tertinggi", pop = "penduduk", mainland = "Rare metals mainland",
    houses = "Penghuni rumah", apartments = "di apartemen",
    support = "Kapasitas layanan", unsupported = "warga tak terlayani",
    off = "bc_dashboard: mati", on = "bc_dashboard: nyala (RightControl = sembunyi/tampil, jalankan lagi = mati)",
    money = "UANG", cash = "Kas", measured = "Terukur", rate = "Rate income", netPay = "bersih per gajian",
    breakdown = "kotor $%s %s bonus, -$%s crime/perang, -$%s cap, -$%s rawat, -$%s armada",
    nextPay = "Gajian berikutnya", passive = "Potongan pasif", lost = "Hilang (apartemen/kantor)",
    resources = "SUMBER DAYA  stok / kap   +buat  -pakai  =bersih", units = "UNIT DIBUAT (60 dtk terakhir)",
    none = "  belum ada", waiting = "mengumpulkan data...", sec = "%d dtk",
  },
}
local T = TEXTS[G.BCDashLang] or TEXTS.en

local GUI_PARENT = (gethui and gethui()) or game:GetService("CoreGui")
local GUI_NAME = "BCDashboard"
local old = GUI_PARENT:FindFirstChild(GUI_NAME)
if G.BCDashRun then
  G.BCDashRun = nil
  if old then old:Destroy() end
  print(T.off)
  return
end
if old then old:Destroy() end
local RUN_ID = {}
G.BCDashRun = RUN_ID

local REFRESH_SECONDS = 2
local WINDOW_SECONDS = 60
local PANEL_WIDTH = 470
local LINE_HEIGHT = 15
local TOGGLE_KEY = Enum.KeyCode.RightControl

-- ===== GUI (built before any game module is required, so this thread keeps its capability) =====
local gui = Instance.new("ScreenGui")
gui.Name = GUI_NAME
gui.ResetOnSpawn = false
gui.DisplayOrder = 50
local frame = Instance.new("Frame")
frame.Size = UDim2.fromOffset(PANEL_WIDTH, 120)
frame.Position = UDim2.fromOffset(40, 200)
frame.BackgroundColor3 = Color3.fromRGB(18, 22, 30)
frame.BackgroundTransparency = 0.1
frame.BorderSizePixel = 0
frame.Active = true
frame.Draggable = true
frame.Parent = gui
local title = Instance.new("TextLabel")
title.Size = UDim2.new(1, -12, 0, 22)
title.Position = UDim2.fromOffset(8, 2)
title.BackgroundTransparency = 1
title.Font = Enum.Font.GothamBold
title.TextSize = 15
title.TextXAlignment = Enum.TextXAlignment.Left
title.TextColor3 = Color3.fromRGB(120, 200, 255)
title.Text = T.title
title.Parent = frame
local body = Instance.new("TextLabel")
body.Position = UDim2.fromOffset(8, 26)
body.Size = UDim2.new(1, -12, 1, -30)
body.BackgroundTransparency = 1
body.Font = Enum.Font.Code
body.TextSize = 13
body.TextXAlignment = Enum.TextXAlignment.Left
body.TextYAlignment = Enum.TextYAlignment.Top
body.TextColor3 = Color3.fromRGB(225, 230, 240)
body.RichText = true
body.Text = T.waiting
body.Parent = frame
gui.Parent = GUI_PARENT

local shared = { lines = nil } -- worker writes plain strings here; the UI thread only reads them

task.spawn(function()
  local UIS = game:GetService("UserInputService")
  local conn = UIS.InputBegan:Connect(function(input, processed)
    if not processed and input.KeyCode == TOGGLE_KEY then frame.Visible = not frame.Visible end
  end)
  while G.BCDashRun == RUN_ID and gui.Parent do
    local lines = shared.lines
    if lines then
      body.Text = table.concat(lines, "\n")
      frame.Size = UDim2.fromOffset(PANEL_WIDTH, 34 + #lines * LINE_HEIGHT)
    end
    task.wait(0.5)
  end
  conn:Disconnect()
  if gui.Parent then gui:Destroy() end
end)

-- ===== worker: reads game data, never touches the GUI =====
task.spawn(function()
  local RS = game:GetService("ReplicatedStorage")
  local lp = game:GetService("Players").LocalPlayer
  local FactoryOrders = require(RS:WaitForChild("FactoryOrders"))
  local OwnedPlacements = require(RS:WaitForChild("OwnedPlacements"))
  local IndustryUpgrades = require(RS:WaitForChild("IndustryUpgrades"))
  local WeaponOrders = require(RS:WaitForChild("WeaponOrders"))
  local ZoneModifiers = require(RS:WaitForChild("ZoneModifiers"))
  local ProgressionConfig = require(RS:WaitForChild("ProgressionConfig"))
  local Wellbeing = require(RS:WaitForChild("Wellbeing"))
  local CYCLE_SECONDS = require(RS:WaitForChild("CurrencyPacks")).CycleSeconds or 30

  -- same rows as the game's City Stats > Resources page
  local RESOURCES = {
    { "Coal", "CoalStored", "CoalStorageCapacity", { "CoalOutputPerMinute" }, { "CoalExpenditurePerMinute", "MillCoalUsePerMinute" } },
    { "Iron", "IronStored", "IronStorageCapacity", {}, { "MillIronUsePerMinute" } },
    { "Steel", "SteelStored", "SteelStorageCapacity", { "SteelOutputPerMinute" }, { "FactorySteelUsePerMinute", "WeaponSteelUsePerMinute" } },
    { "Oil", "OilStored", "OilStorageCapacity", { "OilOutputPerMinute" }, { "FactoryOilUsePerMinute", "WeaponOilUsePerMinute" } },
    { "Fuel", "FuelStored", "FuelStorageCapacity", { "FuelOutputPerMinute" }, { "WeaponFuelUsePerMinute" } },
    { "Consumer Goods", "ConsumerGoodsStored", "ConsumerGoodsCapacity", {}, {} },
    { "Lumber", "LumberStored", "LumberStorageCapacity", { "LumberPerMinute" }, { "FactoryLumberUsePerMinute" } },
    { "Chemicals", "ChemicalsStored", "ChemicalsStorageCapacity", {}, {} },
    { "Cars", "CarsStored", "CarsStorageCapacity", {}, {} },
    { "Planes", "PlanesStored", "PlanesStorageCapacity", {}, {} },
    { "Bauxite", "BauxiteStored", "BauxiteStorageCapacity", {}, {} },
    { "Copper", "CopperStored", "CopperStorageCapacity", {}, {} },
    { "Quartz", "QuartzStored", "QuartzStorageCapacity", {}, {} },
    { "Rare Metals", "RareMetalsStored", "RareMetalsStorageCapacity", {}, {} },
    { "Semiconductors", "SemiconductorsStored", "SemiconductorsStorageCapacity", {}, {} },
    { "Electronics", "ElectronicsStored", "ElectronicsStorageCapacity", {}, {} },
    { "Natural Gas", "NaturalGasStored", "NaturalGasStorageCapacity", {}, {} },
    { "Silicon", "SiliconStored", "SiliconStorageCapacity", {}, { "FactorySiliconUsePerMinute" } },
    { "Motor Parts", "MotorPartsStored", "MotorPartsStorageCapacity", {}, { "FactoryMotorPartsUsePerMinute" } },
    { "Rubber", "RubberStored", "RubberStorageCapacity", {}, { "FactoryRubberUsePerMinute" } },
    { "Plastics", "PlasticsStored", "PlasticsStorageCapacity", {}, { "FactoryPlasticsUsePerMinute" } },
  }
  local nameByStored = {}
  for _, r in ipairs(RESOURCES) do nameByStored[r[2]] = r[1] end

  -- display name for each "<X>Total" attribute (weapons, missiles, ships, interceptors)
  local unitName = {}
  for id, order in pairs(WeaponOrders.Items or {}) do
    if type(order) == "table" and order.totalAttribute then unitName[order.totalAttribute] = order.displayName or id end
  end

  local function num(x) return tonumber(x) or 0 end
  local function fmt(n)
    local a = math.abs(n)
    if a >= 1e9 then return ("%.2fB"):format(n / 1e9) end
    if a >= 1e6 then return ("%.2fM"):format(n / 1e6) end
    if a >= 1e4 then return ("%.1fk"):format(n / 1e3) end
    return ("%.0f"):format(n)
  end
  local function signed(n) return (n >= 0 and "+" or "") .. fmt(n) end

  -- factory output and pooled inputs, as the City Stats panel adds them
  local function addFactory(sum, model, template)
    local order = FactoryOrders.Get(model:GetAttribute("ActiveFactoryOrder") or "")
    local factoryName = template -- the City Stats panel passes the template name here
    if not (order and order.outputAttribute and order.factories and order.factories[factoryName]) then return end
    local rateAttr = FactoryOrders.UsesTrucked(factoryName) and "FactoryGoodsPerMinute" or "FactoryOutputPerMinute"
    local rate = num(model:GetAttribute(rateAttr))
    if rate <= 0 then return end
    local outName = nameByStored[order.outputAttribute]
    if outName then sum.made[outName] = (sum.made[outName] or 0) + rate end
    for _, input in ipairs(order.inputs or {}) do
      local inName = input.pooled and nameByStored[input.attribute]
      if inName then
        sum.used[inName] = (sum.used[inName] or 0) + 60 / order.cycleTime * IndustryUpgrades.Multiplier(model) * input.amount
      end
    end
  end

  local function readCity()
    local sum = { stored = {}, cap = {}, made = {}, used = {} }
    for model, template in pairs(OwnedPlacements.Models()) do
      if model.Parent then
        local attrs = model:GetAttributes()
        for _, r in ipairs(RESOURCES) do
          local name = r[1]
          if attrs[r[2]] then sum.stored[name] = (sum.stored[name] or 0) + math.max(num(attrs[r[2]]), 0) end
          if attrs[r[3]] then sum.cap[name] = (sum.cap[name] or 0) + math.max(num(attrs[r[3]]), 0) end
          for _, a in ipairs(r[4]) do if attrs[a] then sum.made[name] = (sum.made[name] or 0) + num(attrs[a]) end end
          for _, a in ipairs(r[5]) do if attrs[a] then sum.used[name] = (sum.used[name] or 0) + num(attrs[a]) end end
        end
        pcall(addFactory, sum, model, template)
      end
    end
    return sum
  end

  local function stat(name)
    local stats = lp:FindFirstChild("leaderstats")
    local value = stats and stats:FindFirstChild(name)
    return value and num(value.Value) or 0
  end

  -- the game's own "NET PER PAYOUT" (FinanceWindow.readFinances): passive income after bonuses, crime,
  -- war weariness and the passive cap, minus building and fleet upkeep. Trade and industry sales are paid
  -- separately when a ship loads, so they are not in here (they show up in "Measured").
  local function finances()
    local residences = math.floor(stat("Population") * (math.max(stat("Happiness"), 0) / 100 + 1)) + stat("ResidenceIncomeBonus")
    local shops = stat("ShopIncome")
    local upkeep = math.max(num(lp:GetAttribute("MaintenancePerCycle")), 0)
    local airport = math.max(math.floor(num(lp:GetAttribute("AirportIncomePerCycle"))), 0)
    local rail = math.max(math.floor(num(lp:GetAttribute("RailIncomePerCycle"))), 0)
    local gross = residences + shops + airport + rail
    local capture = math.clamp(tonumber(lp:GetAttribute("CaptureIncomeMultiplier")) or 1, 1, 1.2)
    local boosted = gross * ZoneModifiers.WithFaction(lp, "Money") * capture
    local crimeShare = Wellbeing.Enabled and math.clamp(num(lp:GetAttribute("CrimeIncomeLoss")), 0, 0.9) or 0
    local afterCrime = boosted * (1 - crimeShare)
    local afterWar = afterCrime * math.clamp(tonumber(lp:GetAttribute("WarIncomeMultiplier")) or 1, 0.5, 1)
    local level = math.max(tonumber(lp:GetAttribute("HighestCityLevel")) or 1, 1)
    local fleet = math.max(math.floor(num(lp:GetAttribute("FleetUpkeepPerCycle"))), 0)
    local blocked = num(lp:GetAttribute("CombatLogIncomeBlockedUntil")) > workspace:GetServerTimeNow()
    local paid = math.floor(ProgressionConfig.TaperIncome(afterWar, level, blocked and 0 or upkeep + fleet))
    local capped = math.max(math.floor(afterWar) - paid, 0)
    if blocked then upkeep, fleet, capped, paid = 0, 0, 0, 0 end
    return {
      gross = gross, boost = boosted - gross, crime = boosted - afterCrime, war = afterCrime - afterWar,
      capped = capped, upkeep = upkeep, fleet = fleet, net = paid - upkeep - fleet,
    }
  end

  local function cash()
    local stats = lp:FindFirstChild("leaderstats")
    local money = stats and stats:FindFirstChild("Money")
    return money and num(money.Value) or 0
  end

  local function totals()
    local out = {}
    for k, v in pairs(lp:GetAttributes()) do
      if type(v) == "number" and k:sub(-5) == "Total" and k ~= "WeaponTotal" and k ~= "SquadTotal" then out[k] = v end
    end
    for k, v in pairs(lp:GetAttributes()) do
      if type(v) == "number" and k:sub(1, 6) == "Squad_" then out[k] = v end
    end
    return out
  end

  -- history for "measured over the last 60 s": money and unit totals (cash minus spending is not separable,
  -- so "measured" is the net change of cash)
  local history = {}
  local function measure(now)
    history[#history + 1] = { t = now, cash = cash(), totals = totals() }
    while #history > 1 and now - history[1].t > WINDOW_SECONDS do table.remove(history, 1) end
    local first, last = history[1], history[#history]
    local span = last.t - first.t
    return first, last, span
  end

  while G.BCDashRun == RUN_ID do
    local ok, err = pcall(function()
      local now = os.clock()
      local first, last, span = measure(now)
      local sum = readCity()
      local lines = {}
      local function add(s) lines[#lines + 1] = s end

      -- city level progress (BuildCatalog.CityLevels: L4 = 10,000 people + 2,500 in houses + 150 rare metals
      -- from the mainland once; L5 = 20,000 people; a level once reached is kept)
      local mainland = lp:GetAttribute("MainlandGateMet") == true and "OK" or ("%d/150"):format(num(lp:GetAttribute("MainlandRareDelivered")))
      add("<b>" .. T.city .. "</b>")
      add(("  %s %d (%s %d)   %s %s"):format(T.level, num(lp:GetAttribute("HighestCityLevel")), T.pop, stat("Population"), T.mainland, mainland))
      add(("  %s %d   %s %d"):format(T.houses, num(lp:GetAttribute("HouseResidents")), T.apartments, num(lp:GetAttribute("ApartmentResidents"))))
      add(("  %s %d   %s %d"):format(T.support, num(lp:GetAttribute("CitizenSupportCapacity")), T.unsupported, num(lp:GetAttribute("UnsupportedCitizens"))))
      add("")
      add("<b>" .. T.money .. "</b>")
      local perMin = span > 5 and (last.cash - first.cash) / span * 60 or 0
      add(("  %-13s $%s"):format(T.cash, fmt(last.cash)))
      local f = finances()
      local rateColor = f.net >= 0 and "#7ee08a" or "#ff7a6e"
      add(('  %-13s <font color="%s">%s/min</font>  (%s %s/%ds)'):format(T.rate, rateColor, signed(f.net * 60 / CYCLE_SECONDS), T.netPay, signed(f.net), CYCLE_SECONDS))
      add(("  %s"):format(T.breakdown:format(fmt(f.gross), signed(f.boost), fmt(f.crime + f.war), fmt(f.capped), fmt(f.upkeep), fmt(f.fleet))))
      add(("  %-13s %s/min (%s)"):format(T.measured, signed(perMin), T.sec:format(math.floor(span))))
      local nextAt = num(lp:GetAttribute("NextIncomeAt")) - workspace:GetServerTimeNow()
      add(("  %-13s %s   %s x%.2f"):format(T.nextPay, T.sec:format(math.max(0, math.floor(nextAt))), T.passive, num(lp:GetAttribute("PassiveIncomeTaper"))))
      local lost = num(lp:GetAttribute("ApartmentIncomeLost")) + num(lp:GetAttribute("OfficeIncomeLost"))
      if lost > 0 then add(("  %-13s -$%s"):format(T.lost, fmt(lost))) end

      add("")
      add("<b>" .. T.resources .. "</b>")
      local any = false
      for _, r in ipairs(RESOURCES) do
        local name = r[1]
        local st, cp, mk, us = sum.stored[name] or 0, sum.cap[name] or 0, sum.made[name] or 0, sum.used[name] or 0
        if st > 0 or mk > 0 or us > 0 then
          any = true
          local net = mk - us
          local color = net > 0.05 and "#7ee08a" or (net < -0.05 and "#ff7a6e" or "#c8ccd4")
          add(('  %-14s %7s/%-6s %6s %6s <font color="%s">%7s</font>')
            :format(name, fmt(st), fmt(cp), "+" .. fmt(mk), "-" .. fmt(us), color, signed(net)))
        end
      end
      if not any then add(T.none) end

      add("")
      add("<b>" .. T.units .. "</b>")
      local made = {}
      for key, value in pairs(last.totals) do
        local delta = value - (first.totals[key] or value)
        if delta > 0 then
          local label = unitName[key] or key:gsub("^Squad_", ""):gsub("Total$", "")
          made[#made + 1] = ("  %-24s +%d  (total %d)"):format(label, math.floor(delta), math.floor(value))
        end
      end
      table.sort(made)
      if #made == 0 then add(T.none) else for _, s in ipairs(made) do add(s) end end
      shared.lines = lines
    end)
    if not ok then warn("bc_dashboard: " .. tostring(err)) end
    task.wait(REFRESH_SECONDS)
  end
end)
print(T.on)
