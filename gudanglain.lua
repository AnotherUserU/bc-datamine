-- Build and Conquer: cek apakah isi gudang pemain lain terlihat. INTERNAL, READ ONLY. Hasil: bc_gudanglain.txt
if game.GameId ~= 10757247806 and game.PlaceId ~= 128932993700586 then return end
local P = game:GetService("Players")
local by = {}
for _, m in ipairs(workspace:WaitForChild("PlacedRoads"):GetChildren()) do
  local t, o = m:GetAttribute("RoadTemplateName"), m:GetAttribute("PlacementOwnerUserId")
  if type(t) == "string" and t:find("Warehouse") and o then
    local r = by[o] or { n = 0, full = 0, sum = 0, attr = 0 }
    by[o] = r
    local s, has = 0, false
    for k, v in pairs(m:GetAttributes()) do
      if type(v) == "number" and k:find("Stored$") then has = true s = s + v end
    end
    r.n, r.sum = r.n + 1, r.sum + s
    if has then r.attr = r.attr + 1 end
    if s > 0 then r.full = r.full + 1 end
  end
end
local out = {}
for o, r in pairs(by) do
  local p = P:GetPlayerByUserId(o)
  out[#out + 1] = ("%s%s | gudang %d | punya atribut isi %d | berisi %d | total isi %d"):format(p and p.Name or tostring(o),
    o == P.LocalPlayer.UserId and " (KAMU)" or "", r.n, r.attr, r.full, r.sum)
end
table.sort(out)
local s = table.concat(out, string.char(10))
print(s)
pcall(writefile, "bc_gudanglain.txt", s)
pcall(function() game:GetService("StarterGui"):SetCore("SendNotification", { Title = "Cek gudang lain", Text = #out .. " pemilik gudang dicatat. Bilang cek.", Duration = 8 }) end)
