-- Build and Conquer: HAPUS launcher missile NON-Prancis milik sendiri (ASBM, Heavy MRBM, Coastal, Cluster BM).
-- INTERNAL (Potassium). Tidak menyentuh launcher Prancis, AA, drone, atau gedung lain.
-- Panel: jumlah per jenis, tombol HAPUS (klik 2x dalam 4 detik). Thread: tombol hanya mengubah bendera.
if game.GameId ~= 10757247806 and game.PlaceId ~= 128932993700586 then return end
local G = (getgenv and getgenv()) or _G
if G.BC_HAPUSMISIL then pcall(G.BC_HAPUSMISIL.stop) end
local GUI_PARENT = (gethui and gethui()) or game:GetService("CoreGui")
for _, old in ipairs(GUI_PARENT:GetChildren()) do if old.Name == "BCHapusMisil" then old:Destroy() end end
local RS = game:GetService("ReplicatedStorage")
local lp = game:GetService("Players").LocalPlayer
local Placed = workspace:WaitForChild("PlacedRoads")
local TYPES = { ASBMLauncher = true, HeavyMRBMLauncher = true, CoastalLauncher = true, ClusterBMLauncher = true }
local alive, conns = true, {}
local st = { text = "Menghitung...", go = false, armed = -99, done = false }

local function targets()
  local list, per = {}, {}
  for _, m in ipairs(Placed:GetChildren()) do
    local t = m:GetAttribute("RoadTemplateName")
    if TYPES[t] and m:GetAttribute("PlacementOwnerUserId") == lp.UserId then
      list[#list + 1] = m
      per[t] = (per[t] or 0) + 1
    end
  end
  return list, per
end

-- panel (thread utama)
local gui = Instance.new("ScreenGui")
gui.Name, gui.ResetOnSpawn, gui.DisplayOrder = "BCHapusMisil", false, 64
local f = Instance.new("Frame")
f.Size, f.Position, f.BackgroundColor3, f.BorderSizePixel = UDim2.fromOffset(330, 170), UDim2.new(0.5, -165, 0, 120), Color3.fromRGB(22, 24, 30), 0
f.Active, f.Draggable, f.Parent = true, true, gui
Instance.new("UICorner", f).CornerRadius = UDim.new(0, 8)
local title = Instance.new("TextLabel")
title.BackgroundTransparency, title.Position, title.Size = 1, UDim2.fromOffset(10, 8), UDim2.new(1, -20, 0, 18)
title.Font, title.TextSize, title.TextColor3, title.Text = Enum.Font.GothamBold, 14, Color3.fromRGB(225, 228, 235), "Hapus missile non-Prancis"
title.TextXAlignment, title.Parent = Enum.TextXAlignment.Left, f
local info = Instance.new("TextLabel")
info.BackgroundTransparency, info.Position, info.Size = 1, UDim2.fromOffset(10, 30), UDim2.new(1, -20, 0, 80)
info.Font, info.TextSize, info.TextColor3, info.TextWrapped = Enum.Font.GothamMedium, 12, Color3.fromRGB(200, 204, 214), true
info.TextXAlignment, info.TextYAlignment, info.Parent = Enum.TextXAlignment.Left, Enum.TextYAlignment.Top, f
local btn = Instance.new("TextButton")
btn.Position, btn.Size, btn.BackgroundColor3, btn.BorderSizePixel = UDim2.fromOffset(10, 120), UDim2.new(1, -20, 0, 36), Color3.fromRGB(170, 60, 60), 0
btn.Font, btn.TextSize, btn.TextColor3, btn.Text, btn.Parent = Enum.Font.GothamBold, 13, Color3.new(1, 1, 1), "HAPUS (klik 2x)", f
Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 6)
table.insert(conns, btn.MouseButton1Click:Connect(function()
  if not alive or st.done then return end
  if os.clock() - st.armed <= 4 then st.go = true else st.armed = os.clock() end
end))
gui.Parent = GUI_PARENT

-- kerja (thread terpisah, tidak menyentuh GUI)
task.spawn(function()
  while alive and not st.done do
    local list, per = targets()
    local parts = {}
    for t, n in pairs(per) do parts[#parts + 1] = t .. ": " .. n end
    table.sort(parts)
    st.text = ("%d launcher akan dihapus\n%s"):format(#list, #list > 0 and table.concat(parts, ", ") or "(tidak ada)")
    if st.go then
      st.go = false
      local remote = RS:WaitForChild("BuildPlacementRemotes"):FindFirstChild("DeleteSelection")
      if not remote then st.text = "Remote DeleteSelection tidak ada" break end
      for i = 1, #list, 20 do
        local chunk = {}
        for k = i, math.min(i + 19, #list) do chunk[#chunk + 1] = list[k] end
        pcall(remote.FireServer, remote, chunk)
        task.wait(0.5)
      end
      task.wait(2)
      local left = targets()
      st.text = ("Selesai. Dihapus %d, tersisa %d."):format(#list - #left, #left)
      st.done = #left == 0
    end
    task.wait(1)
  end
end)
task.spawn(function()
  while alive and gui.Parent do
    pcall(function()
      info.Text = st.text
      btn.Text = st.done and "SELESAI" or (os.clock() - st.armed <= 4 and "KLIK SEKALI LAGI" or "HAPUS (klik 2x)")
    end)
    task.wait(0.2)
  end
end)
G.BC_HAPUSMISIL = { stop = function()
  alive = false
  for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
  pcall(function() gui:Destroy() end)
end }
