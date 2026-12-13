-- Build and Conquer: one loadstring for all blueprint data (READ ONLY).
-- Runs, in order: simpan (every building + road of yours -> bc_plot_<time>.json),
-- footprints (size of every building type in the server -> bc_footprints.txt),
-- plotmap (ground map of your island -> bc_plotmap.json).
-- Done when the console prints "bc_blueprintdata: DONE"; results per step in bc_blueprintdata_status.txt.
local BASE = "https://raw.githubusercontent.com/AnotherUserU/bc-datamine/"
local STEPS = {
  { "simpan", "43cc6a833341ea8427ff0a90b1961253cfc4afab" },
  { "footprints", "e1732d6176fb264dd1757dbd786a1fe78f8c513a" },
  { "plotmap", "e1732d6176fb264dd1757dbd786a1fe78f8c513a" },
}
local status = {}
for _, step in ipairs(STEPS) do
  local name, ref = step[1], step[2]
  print("bc_blueprintdata: start " .. name)
  local ok, err = pcall(function() loadstring(game:HttpGet(BASE .. ref .. "/" .. name .. ".lua"))() end)
  status[#status + 1] = name .. " = " .. (ok and "ok" or ("FAILED: " .. tostring(err)))
  print("bc_blueprintdata: " .. status[#status])
end
pcall(writefile, "bc_blueprintdata_status.txt", table.concat(status, "\n") .. "\n")
print("bc_blueprintdata: DONE")
