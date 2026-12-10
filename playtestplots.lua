-- Build and Conquer playtest: rekam semua plot (READ ONLY). Output: bcplots.txt di workspace executor.
local function fmt(v)
  local t = typeof(v)
  if t == "string" then return ("%q"):format(v) end
  if t == "Instance" then return "<" .. v:GetFullName() .. ">" end
  return tostring(v)
end
local function attrs(inst, indent)
  local out, a = {}, inst:GetAttributes()
  local keys = {}
  for k in pairs(a) do keys[#keys + 1] = k end
  table.sort(keys)
  for _, k in ipairs(keys) do out[#out + 1] = indent .. k .. " = " .. fmt(a[k]) end
  return table.concat(out, "\n")
end
local L = { ("GameId=%d PlaceId=%d serverTime=%s"):format(game.GameId, game.PlaceId, tostring(workspace:GetServerTimeNow())) }
local lp = game:GetService("Players").LocalPlayer
L[#L + 1] = "== LocalPlayer " .. lp.UserId .. "\n" .. attrs(lp, "  ")

local plots = workspace:FindFirstChild("Plots")
L[#L + 1] = "== workspace.Plots: " .. (plots and #plots:GetChildren() or -1) .. " anak"
if plots then
  for _, p in ipairs(plots:GetChildren()) do
    local line = "-- " .. p.Name .. " [" .. p.ClassName .. "]"
    if p:IsA("BasePart") then
      line = line .. (" Size=%s Pos=%s Look=%s Shape=%s"):format(tostring(p.Size), tostring(p.Position), tostring(p.CFrame.LookVector), tostring(p:IsA("Part") and p.Shape or "-"))
    end
    L[#L + 1] = line .. "\n" .. attrs(p, "  ")
    for _, c in ipairs(p:GetChildren()) do
      L[#L + 1] = "    child " .. c.Name .. " [" .. c.ClassName .. "]" .. (c:IsA("BasePart") and (" Size=" .. tostring(c.Size) .. " Pos=" .. tostring(c.Position)) or "")
    end
  end
end

local signs = workspace:FindFirstChild("PlotSigns")
L[#L + 1] = "== workspace.PlotSigns: " .. (signs and #signs:GetChildren() or -1)
if signs then
  for _, s in ipairs(signs:GetChildren()) do
    local txt = ""
    for _, d in ipairs(s:GetDescendants()) do if d:IsA("TextLabel") then txt = txt .. d.Text .. " | " end end
    L[#L + 1] = "-- " .. s.Name .. (s:IsA("BasePart") and (" Pos=" .. tostring(s.Position)) or "") .. " :: " .. txt .. "\n" .. attrs(s, "  ")
  end
end

-- folder/objek baru di workspace yang namanya berbau plot/land/island/sea/coast
L[#L + 1] = "== workspace top-level"
for _, c in ipairs(workspace:GetChildren()) do
  L[#L + 1] = ("  %s [%s] anak=%d"):format(c.Name, c.ClassName, #c:GetChildren())
end

local ok, PlotUtil = pcall(require, game:GetService("ReplicatedStorage"):FindFirstChild("PlotUtil"))
if ok and type(PlotUtil) == "table" then
  local fns = {}
  for k in pairs(PlotUtil) do fns[#fns + 1] = tostring(k) end
  table.sort(fns)
  L[#L + 1] = "== PlotUtil keys: " .. table.concat(fns, ", ")
  local okP, mine = pcall(PlotUtil.GetOwnedPlot, lp.UserId)
  L[#L + 1] = "  GetOwnedPlot(me) = " .. (okP and fmt(mine) or ("error " .. tostring(mine)))
end

pcall(writefile, "bcplots.txt", table.concat(L, "\n") .. "\n")
print("bc_plotprobe: selesai -> bcplots.txt (" .. #L .. " baris)")
