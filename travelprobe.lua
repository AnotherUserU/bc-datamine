-- Build and Conquer: isi TravelRemotes.Snapshot (daftar zona & negara di menu Travel). INTERNAL, READ ONLY. Hasil: bc_travelprobe.txt
if game.GameId ~= 10757247806 then return end
local snap = game:GetService("ReplicatedStorage"):WaitForChild("TravelRemotes"):WaitForChild("Snapshot")
local out = {}
local function dump(v, ind, depth)
  if depth > 4 then return end
  for k, x in pairs(v) do
    if type(x) == "table" then
      out[#out + 1] = ind .. tostring(k) .. " = {"
      dump(x, ind .. "  ", depth + 1)
      out[#out + 1] = ind .. "}"
    else
      out[#out + 1] = ind .. tostring(k) .. " = " .. typeof(x) .. " " .. tostring(x)
    end
  end
end
local ok, res = pcall(snap.InvokeServer, snap, 0, 0)
out[#out + 1] = "ok=" .. tostring(ok) .. " type=" .. typeof(res)
if ok and type(res) == "table" then dump(res, "", 0) else out[#out + 1] = tostring(res) end
out[#out + 1] = "== zona termuat (CollectionService CaptureZone) =="
for _, z in ipairs(game:GetService("CollectionService"):GetTagged("CaptureZone")) do
  local ok2, p = pcall(function() return z.Position end)
  local a = {}
  for k, v in pairs(z:GetAttributes()) do a[#a + 1] = k .. "=" .. tostring(v) end
  table.sort(a)
  out[#out + 1] = ("%s | %s | pos %s | size %s | %s"):format(z.Name, z.ClassName, ok2 and ("%.0f,%.0f"):format(p.X, p.Z) or "?",
    z:IsA("BasePart") and ("%.0fx%.0f"):format(z.Size.X, z.Size.Z) or "-", table.concat(a, " "))
end
local s = table.concat(out, string.char(10))
pcall(writefile, "bc_travelprobe.txt", s)
pcall(function() game:GetService("StarterGui"):SetCore("SendNotification", { Title = "Travel probe", Text = "Selesai, bilang cek.", Duration = 8 }) end)
