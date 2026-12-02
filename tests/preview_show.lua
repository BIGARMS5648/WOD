-- Development aid: a display list of one hero (and optionally companions) standing in a zone, with
-- every panel closed, for tools/render_preview.py.
-- Usage: lua5.1 tests/preview_show.lua <output file> <class> <zone> [skill ...]
--   e.g. lua5.1 tests/preview_show.lua /tmp/wild.json wild a1z3 w_tiger w_eagle
-- A zone of "town1" .. "town5" is that act's town. Skills named are learnt at rank 10 and cast once.
local out, class, zoneId = arg[1], arg[2] or "vanguard", arg[3] or "a1z2"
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
local pick = 1
for i, c in ipairs(ns.CLASS_ORDER) do if c == class then pick = i end end
UI.panels.start.cards[pick].btn:Click()
for _ = 1, 3 do M.step(1 / 60) end
local town = zoneId:match("^town(%d)$")
if town then
    G.char.maxAct[1] = #ns.ACTS
    G:EnterTown(tonumber(town))
else
    G:EnterZone(zoneId, nil)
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
G.player.mana = 1e9
for i = 4, #arg do
    local id = arg[i]
    G.char.skills[id] = 10
    G:Summon(ns.SKILLS[id], 10)
end
UI.camZone = nil
for _ = 1, 40 do M.step(1 / 60) end
UI:CloseAllPanels()
for _ = 1, 5 do M.step(1 / 60) end
M.dump(out)
print("wrote " .. out)
