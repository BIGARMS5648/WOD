-- Development aid: writes display lists of chosen zones (fully explored) for tools/render_preview.py.
-- Usage: lua5.1 tests/preview_zones.lua <output dir> zone [zone ...]     e.g. a2z1 a1z3 town2
local outDir = arg[1] or "."
local M = dofile("tests/wowmock.lua")
M.install(1600, 900, "koKR")
local ns = {}
for line in io.lines("AshenAbyss/AshenAbyss.toc") do
    if line:match("%.lua%s*$") then assert(loadfile("AshenAbyss/" .. line:gsub("%s+$", "")))("AshenAbyss", ns) end
end
M.fire("ADDON_LOADED", "AshenAbyss")
local G, UI = ns.Game, ns.UI
SlashCmdList.ASHENABYSS("")
for _ = 1, 3 do M.step(1 / 60) end
UI.panels.start.cards[1].btn:Click()
for i = 2, #arg do
    local id = arg[i]
    local town = id:match("^town(%d)$")
    if town then
        G.char.maxAct[1] = #ns.ACTS
        G:EnterTown(tonumber(town))
    else
        G:EnterZone(id, nil)
        -- Stand somewhere in the middle of the open ground.
        local map = G.zone.map
        local best, bd
        for y = 8, map.h - 9 do
            for x = 8, map.w - 9 do
                if map:isOpen(x, y) then
                    local d = (x - map.w / 2) ^ 2 + (y - map.h / 2) ^ 2
                    if not bd or d < bd then bd, best = d, { x, y } end
                end
            end
        end
        if best then G.player.x, G.player.y = best[1] + 0.5, best[2] + 0.5 end
        map:revealAll()
        for _, m in ipairs(G.zone.monsters) do m.awake = false end
    end
    G.player.life = 1e9
    UI.camZone = nil
    for _ = 1, 20 do M.step(1 / 60) end
    M.dump(outDir .. "/zone_" .. id .. ".json")
    print("wrote zone_" .. id)
end
