-- Build and Conquer: cari label negara (bendera + nama di atas kota). INTERNAL, READ ONLY. Hasil: bc_labelprobe.txt
if game.GameId ~= 10757247806 then return end
local out, n = {}, 0
local function line(f, ...) out[#out + 1] = f:format(...) end
local function texts(g)
  local t = {}
  for _, d in ipairs(g:GetDescendants()) do
    if (d:IsA("TextLabel") or d:IsA("TextButton")) and d.Text ~= "" then t[#t + 1] = d.Text end
    if d:IsA("ImageLabel") and d.Image ~= "" then t[#t + 1] = "img" end
  end
  return table.concat(t, " / ")
end
for _, root in ipairs({ workspace, game:GetService("Players").LocalPlayer:FindFirstChild("PlayerGui") }) do
  for _, g in ipairs(root and root:GetDescendants() or {}) do
    if g:IsA("BillboardGui") then
      local tx = texts(g)
      if tx ~= "" and not tx:find("Placed") then
        local holder = g.Adornee or g.Parent
        local ok, pos = pcall(function() return holder:IsA("BasePart") and holder.Position or holder:GetPivot().Position end)
        local a = {}
        pcall(function() for k, v in pairs(holder:GetAttributes()) do a[#a + 1] = k .. "=" .. tostring(v) end end)
        pcall(function() for k, v in pairs(g:GetAttributes()) do a[#a + 1] = "g." .. k .. "=" .. tostring(v) end end)
        n = n + 1
        if n <= 80 then
          line("%s | holder %s (%s) | pos %s | teks: %s | %s", g:GetFullName(), holder and holder.Name or "?", holder and holder.ClassName or "?",
            ok and ("%d,%d,%d"):format(pos.X, pos.Y, pos.Z) or "?", tx:sub(1, 80), table.concat(a, " "):sub(1, 300))
        end
      end
    end
  end
end
line("total billboard bertulisan: %d", n)
pcall(writefile, "bc_labelprobe.txt", table.concat(out, string.char(10)))
pcall(function() game:GetService("StarterGui"):SetCore("SendNotification", { Title = "Cek label", Text = "Selesai, bilang cek.", Duration = 8 }) end)
