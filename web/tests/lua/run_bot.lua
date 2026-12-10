-- Headless auto-play run: lets the bot play a fresh character and reports how far it gets.
-- Usage: lua5.1 web/tests/lua/run_bot.lua [class] [game hours] [seed] [v] [report minutes]
-- env SAVE=<file>: the hero and the stash written there at each report and at the end;
-- env LOAD=<file>: carry on with the hero saved there (a long soak run in stretches).
io.stdout:setvbuf("line")
local ns = {}
for _, f in ipairs({ "Core", "Data", "Classes", "Loot", "Story", "Map", "Landmarks", "Items", "Game", "Monsters", "Skills", "Bot" }) do
    assert(loadfile("web/lua/game/" .. f .. ".lua"))("AshenAbyss", ns)
end
local G, Bot = ns.Game, ns.Bot
local cls = arg[1] or "vanguard"
local hours = tonumber(arg[2] or "2")
local seed = tonumber(arg[3] or "0")
if seed > 0 then ns.rng.s = seed end
local verbose = arg[4] == "v"
local every = tonumber(arg[5] or "30") * 60

-- (a plain table to Lua source: what a save holds is numbers, strings, booleans and tables)
local function dump(v, out)
    local t = type(v)
    if t == "table" then
        out[#out + 1] = "{"
        for k, x in pairs(v) do
            if type(x) ~= "function" then
                out[#out + 1] = "["
                dump(k, out)
                out[#out + 1] = "]="
                dump(x, out)
                out[#out + 1] = ","
            end
        end
        out[#out + 1] = "}"
    elseif t == "string" then
        out[#out + 1] = string.format("%q", v)
    elseif t == "number" then
        out[#out + 1] = (v ~= v) and "0/0" or (v == math.huge and "math.huge" or (v == -math.huge and "-math.huge" or string.format("%.17g", v)))
    else
        out[#out + 1] = tostring(v)
    end
end
local saveTo, loadFrom, before = os.getenv("SAVE"), os.getenv("LOAD"), 0
if loadFrom then
    local sv = dofile(loadFrom)
    G.vault = sv.vault
    G:Start(G:Sanitize(sv.char) or sv.char)
    before = sv.hours or 0
else
    G:Start(G:NewChar(cls))
end
Bot:SetEnabled(true)
local char = G.char
-- The last blows the hero took (when, from what, how much, of which kinds), for a death's report.
local hits = {}
do
    local hit = G.Hit
    G.Hit = function(self, a, t, pkt, ...)
        local was = (t == self.player) and self.player.life
        local r1, r2 = hit(self, a, t, pkt, ...)
        if was and was - self.player.life > 0 then
            local kinds = {}
            for _, k in ipairs({ "phys", "fire", "cold", "light", "poison" }) do
                if (pkt and pkt[k] or 0) > 0 then kinds[#kinds + 1] = k end
            end
            hits[#hits + 1] = { self.time, a and a.def and a.def.name and a.def.name[2] or "?", was - self.player.life, table.concat(kinds, "+") }
            if #hits > 12 then table.remove(hits, 1) end
        end
        return r1, r2
    end
end
local function save()
    if not saveTo then return end
    local out = { "return " }
    dump({ char = char, vault = G.vault, hours = before + G.time / 3600 }, out)
    local f = assert(io.open(saveTo, "w"))
    f:write(table.concat(out))
    f:close()
end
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
    print(string.format("[%6.1f h] %-14s lvl %2d rank %3d  %-9s (max %d)  quests %2d/%d  kills %6d  deaths %3d  gold %9d  power %.3g  %s  rej %d",
        before + G.time / 3600, tag, char.level, char.rank, ns.T(ns.Difficulty(char.diff).name), char.maxDiff, done(), #ns.QUEST_ORDER * 3,
        char.kills, char.deaths, char.gold, G:CurrentPower(), gear(), (char.potions.rejuv or 0) + (char.potions.full or 0)))
end
local lastZone, lastDeaths, lastMax, lastLevel, nextReport = "", char.deaths, 1, 1, every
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
        save()
    end
    if verbose and (G.zone.id ~= lastZone) then
        lastZone = G.zone.id
        print(string.format("   [%6.1f min] zone %s (lvl %d) char %d life %d/%d inv %d pots %d/%d status=%s", G.time / 60, G.zone.id,
            G.zone.level, char.level, math.floor(G.player.life), math.floor(G.player.st.maxLife), #char.inv, char.potions.life, char.potions.mana, Bot.status))
    end
    if verbose and char.deaths ~= lastDeaths then
        lastDeaths = char.deaths
        print(string.format("   [%6.1f min] DIED in %s (zone lvl %d, char lvl %d)  max life %d  pots life %d mana %d rejuv %d full %d",
            G.time / 60, G.zone.id, G.zone.level, char.level, math.floor(G.player.st.maxLife), char.potions.life, char.potions.mana,
            char.potions.rejuv or 0, char.potions.full or 0))
        -- (the blows of its last four seconds)
        local last = {}
        for _, h in ipairs(hits) do
            if G.time - h[1] <= 4 then last[#last + 1] = string.format("%.1fs %s %d %s", G.time - h[1], h[2], math.floor(h[3] + 0.5), h[4]) end
        end
        if #last > 0 then print("      hits: " .. table.concat(last, " | ")) end
        -- (what stood about the hero: name, rarity, modifiers, life left, physical resistance)
        local p, near = G.player, {}
        for _, m in ipairs(G.zone.monsters or {}) do
            local d = math.sqrt((m.x - p.x) ^ 2 + (m.y - p.y) ^ 2)
            if not m.dead and d < 8 then
                local mods = {}
                for k in pairs(m.mods or {}) do mods[#mods + 1] = k end
                table.sort(mods)
                near[#near + 1] = string.format("%s r%d %s %.0f%% phys%.2f d%.1f", m.def and m.def.name and m.def.name[2] or "?",
                    m.rarity or 0, table.concat(mods, "+"), 100 * (m.life or 0) / math.max(1, m.maxLife or 1), m.physRes or 0, d)
            end
        end
        if #near > 0 then print("      near: " .. table.concat(near, " | ")) end
    end
end
line("end")
save()
print(string.format("%s: wall %.1fs, status: %s | zone %s | stash %d", cls, os.clock() - t0, Bot.status, G.zone.id, #G.vault))
local eq = {}
for _, slot in ipairs(ns.EQUIP_SLOTS) do
    local it = char.equip[slot]
    eq[#eq + 1] = slot .. "=" .. (it and ((it.set and "S" or it.rarity) .. ":" .. it.ilvl .. (it.plus and ("+" .. it.plus) or "")) or "-")
end
print("equip " .. table.concat(eq, " "))
