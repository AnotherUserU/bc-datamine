-- Build and Conquer: simpan seluruh plot ke JSON (READ ONLY). Hasil: bc_plot_<waktu>.json di folder workspace executor.
if game.GameId ~= 10757247806 and game.PlaceId ~= 128932993700586 then return end
local Http, lp = game:GetService("HttpService"), game:GetService("Players").LocalPlayer
local plot for _, p in ipairs(workspace.Plots:GetChildren()) do if p:IsA("BasePart") and p:GetAttribute("OwnerUserId") == lp.UserId then plot = p end end
local function N(t) game:GetService("StarterGui"):SetCore("SendNotification", { Title = "Simpan plot", Text = t, Duration = 15 }) end
if not plot then N("Plot tidak ditemukan") return end
local list, count = {}, {}
for i, m in ipairs(workspace.PlacedRoads:GetChildren()) do
  if m:GetAttribute("PlacementOwnerUserId") == lp.UserId then
    local x, z = tonumber(m:GetAttribute("RoadGridX")), tonumber(m:GetAttribute("RoadGridZ"))
    local l = x and z and plot.CFrame:PointToObjectSpace(Vector3.new(x, 0, z))
    local a = {} for k, v in pairs(m:GetAttributes()) do if type(v) == "number" or type(v) == "string" or type(v) == "boolean" then a[k] = v end end
    local t = tostring(m:GetAttribute("RoadTemplateName"))
    count[t] = (count[t] or 0) + 1
    list[#list + 1] = { t = t, u = l and l.X + plot.Size.X / 2, v = l and l.Z + plot.Size.Z / 2, r = m:GetAttribute("RoadRotationDegrees"), a = a }
  end
  if i % 1500 == 0 then task.wait() end
end
local name = os.date("bc_plot_%Y%m%d_%H%M%S.json")
writefile(name, Http:JSONEncode({ at = os.date("%Y-%m-%d %H:%M:%S"), total = #list, count = count, list = list }))
local ok, d = pcall(function() return Http:JSONDecode(readfile(name)) end)
N(ok and #d.list == #list and ("Tersimpan: " .. name .. " (" .. #list .. " gedung)") or "GAGAL, jangan lanjut dulu")
