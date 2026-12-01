-- Headless auto-play run: lets the bot play a fresh character and reports how far it gets.
-- Usage: lua5.1 tests/run_bot.lua [class] [game hours] [seed]
local ns = {}
for _, f in ipairs({ "Core", "Data", "Map", "Items", "Game", "Monsters", "Skills", "Bot" }) do
    assert(loadfile("AshenAbyss/" .. f .. ".lua"))("AshenAbyss", ns)
end
local G, Bot = ns.Game, ns.Bot
local cls = arg[1] or "vanguard"
local hours = tonumber(arg[2] or "2")
local seed = tonumber(arg[3] or "0")
if seed > 0 then ns.rng.s = seed end
local verbose = arg[4] == "v"

G:Start(G:NewChar(cls))
Bot:SetEnabled(true)
local char = G.char
local dt = 1 / 30
local limit = hours * 3600
local lastQuestDone, lastLevel, lastZone, lastDeaths = 0, 1, "", 0
local t0 = os.clock()
local function done()
    local n = 0
    for d = 1, 3 do for _, s in pairs(char.quests[d]) do if s == 3 then n = n + 1 end end end
    return n
end
local idleT, lastPosX, lastPosY, lastKills = 0, 0, 0, 0
while G.time < limit do
    G:Update(dt)
    local n = done()
    if n ~= lastQuestDone then
        lastQuestDone = n
        print(string.format("[%5.1f min] quests done %2d  level %2d  diff %d  act %d  deaths %d  gold %d  power %.0f",
            G.time / 60, n, char.level, char.diff, char.act, char.deaths, char.gold, G:CurrentPower()))
    end
    if verbose and (G.zone.id ~= lastZone) then
        lastZone = G.zone.id
        print(string.format("   [%5.1f min] zone %s lvl %d life %d/%d inv %d pots %d/%d status=%s", G.time / 60, G.zone.id, char.level,
            G.player.life, G.player.st.maxLife, #char.inv, char.potions.life, char.potions.mana, Bot.status))
    end
    if verbose and char.deaths ~= lastDeaths then
        lastDeaths = char.deaths
        print(string.format("   [%5.1f min] DIED in %s (zone lvl %d, char lvl %d)", G.time / 60, G.zone.id, G.zone.level, char.level))
    end
    if n >= 16 * 3 then break end
end
print(string.format("%s: %.1f game-min, level %d, diff %d (max %d), quests %d/48, kills %d, deaths %d, gold %d, wall %.1fs",
    cls, G.time / 60, char.level, char.diff, char.maxDiff, done(), char.kills, char.deaths, char.gold, os.clock() - t0))
print("status: " .. Bot.status .. " | zone " .. G.zone.id .. " | pos " .. string.format("%.1f,%.1f", G.player.x, G.player.y))
local eq = {}
for _, slot in ipairs(ns.EQUIP_SLOTS) do
    local it = char.equip[slot]
    eq[#eq + 1] = slot .. "=" .. (it and (it.rarity .. ":" .. it.ilvl) or "-")
end
print("equip " .. table.concat(eq, " "))
