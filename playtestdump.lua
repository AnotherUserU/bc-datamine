-- Build and Conquer playtest: satu loadstring untuk semua datamine (READ ONLY).
-- Urutan: plot (bcplots.txt) -> dump modul/atribut/getgc (bcdump_*.txt) -> decompile semua (bcsrc/).
-- Klaim plot dulu sebelum menjalankan. Selesai kalau console menulis "bc_playtestdump: SELESAI".
local BASE = "https://raw.githubusercontent.com/AnotherUserU/bc-datamine/d64e44827edcbe210b97f20c7f57b935f626301e/"
local status = {}
for _, name in ipairs({ "playtestplots", "datamine", "decompile_all" }) do
  print("bc_playtestdump: mulai " .. name)
  local ok, err = pcall(function() loadstring(game:HttpGet(BASE .. name .. ".lua"))() end)
  status[#status + 1] = name .. " = " .. (ok and "ok" or ("GAGAL: " .. tostring(err)))
  print("bc_playtestdump: " .. status[#status])
end
pcall(writefile, "bc_playtestdump_status.txt", table.concat(status, "\n") .. "\n")
print("bc_playtestdump: SELESAI")
