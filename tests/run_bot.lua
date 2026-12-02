-- Headless auto-play run: lets the bot play a fresh character and reports how far it gets.
-- Usage: lua5.1 tests/run_bot.lua [class] [game hours] [seed] [v] [report minutes]
io.stdout:setvbuf("line")
local ns = {}
for _, f in ipairs({ "Core", "Data", "Classes", "Loot", "Story", "Map", "Landmarks", "Items", "Game", "Monsters", "Skills", "Bot" }) do
    assert(loadfile("AshenAbyss/" .. f .. ".lua"))("AshenAbyss", ns)
end
local G, Bot = ns.Game, ns.Bot
local cls = arg[1] or "vanguard"
local hours = tonumber(arg[2] or "2")
local seed = tonumber(arg[3] or "0")
if seed > 0 then ns.rng.s = seed end
local verbose = arg[4] == "v"
local every = tonumber(arg[5] or "30") * 60

G:Start(G:NewChar(cls))
Bot:SetEnabled(true)
local char = G.char
local dt = 1 / 30
local limit = hours * 3600
local t0 = os.clock()
local function done()
    local n = 0
    for d = 1, 3 do for _, s in pairs(char.quests[d]) do if s == 3 then n = n + 1 end end end
    return n
end
local function gear()
    local plus, n, sets, aby = 0, 0, 0, 0
    for _, it in pairs(char.equip) do
        plus, n = plus + (it.plus or 0), n + 1
        if it.set then sets = sets + 1 end
        if it.abyssal then aby = aby + 1 end
    end
    return string.format("+%d/%d set%d aby%d", plus, n, sets, aby)
end
local function line(tag)
    print(string.format("[%6.1f h] %-14s lvl %2d rank %3d  %-9s (max %d)  quests %2d/%d  kills %6d  deaths %3d  gold %9d  power %.3g  %s",
        G.time / 3600, tag, char.level, char.rank, ns.T(ns.Difficulty(char.diff).name), char.maxDiff, done(), #ns.QUEST_ORDER * 3,
        char.kills, char.deaths, char.gold, G:CurrentPower(), gear()))
end
local lastZone, lastDeaths, lastMax, lastLevel, nextReport = "", 0, 1, 1, every
while G.time < limit do
    G:Update(dt)
    if char.maxDiff ~= lastMax then
        lastMax = char.maxDiff
        line("unlocked d" .. lastMax)
    end
    if char.level ~= lastLevel then
        lastLevel = char.level
        if lastLevel == ns.MAX_LEVEL then line("level cap") end
    end
    if G.time >= nextReport then
        nextReport = nextReport + every
        line(G.zone.id)
    end
    if verbose and (G.zone.id ~= lastZone) then
        lastZone = G.zone.id
        print(string.format("   [%6.1f min] zone %s (lvl %d) char %d life %d/%d inv %d pots %d/%d status=%s", G.time / 60, G.zone.id,
            G.zone.level, char.level, G.player.life, G.player.st.maxLife, #char.inv, char.potions.life, char.potions.mana, Bot.status))
    end
    if verbose and char.deaths ~= lastDeaths then
        lastDeaths = char.deaths
        print(string.format("   [%6.1f min] DIED in %s (zone lvl %d, char lvl %d)", G.time / 60, G.zone.id, G.zone.level, char.level))
    end
end
line("end")
print(string.format("%s: wall %.1fs, status: %s | zone %s | stash %d", cls, os.clock() - t0, Bot.status, G.zone.id, #G.vault))
local eq = {}
for _, slot in ipairs(ns.EQUIP_SLOTS) do
    local it = char.equip[slot]
    eq[#eq + 1] = slot .. "=" .. (it and ((it.set and "S" or it.rarity) .. ":" .. it.ilvl .. (it.plus and ("+" .. it.plus) or "")) or "-")
end
print("equip " .. table.concat(eq, " "))
