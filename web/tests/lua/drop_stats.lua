-- Counts what monsters drop while the bot plays: items by quality, gold, potions and stones,
-- per 100 kills and per game hour. Usage: lua5.1 web/tests/lua/drop_stats.lua [class] [game hours] [seed]
io.stdout:setvbuf("line")
local ns = {}
for _, f in ipairs({ "Core", "Data", "Classes", "Loot", "Story", "Map", "Landmarks", "Items", "Game", "Monsters", "Skills", "Bot" }) do
    assert(loadfile("web/lua/game/" .. f .. ".lua"))("AshenAbyss", ns)
end
local G, Bot, Items = ns.Game, ns.Bot, ns.Items
local cls = arg[1] or "vanguard"
local hours = tonumber(arg[2] or "2")
local seed = tonumber(arg[3] or "0")
if seed > 0 then ns.rng.s = seed end

G:Start(G:NewChar(cls))
Bot:SetEnabled(true)
local char = G.char
local count, kills, other = {}, { [0] = 0, 0, 0, 0 }, { gold = 0, potion = 0, stone = 0 }
local inDrop = false
local dropLoot, spawnDrop = G.DropLoot, G.SpawnDrop
function G:DropLoot(m)
    kills[m.rarity or 0] = kills[m.rarity or 0] + 1
    inDrop = true
    dropLoot(self, m)
    inDrop = false
end
function G:SpawnDrop(x, y, d)
    if inDrop then
        if d.item then
            local k = Items.QualityKey and Items.QualityKey(d.item) or (d.item.set and "set" or d.item.leg and "unique" or tostring(d.item.rarity))
            count[k] = (count[k] or 0) + 1
        elseif d.gold then other.gold = other.gold + 1
        elseif d.potion then other.potion = other.potion + 1
        elseif d.stone then other.stone = other.stone + 1 end
    end
    return spawnDrop(self, x, y, d)
end
local dt = 1 / 30
while G.time < hours * 3600 do G:Update(dt) end
local total = kills[0] + kills[1] + kills[2] + kills[3]
print(string.format("%s %.1f h: level %d, zone %s, kills %d (normal %d, champion %d, leader %d, boss %d)",
    cls, G.time / 3600, char.level, G.zone.id, total, kills[0], kills[1], kills[2], kills[3]))
local keys = {}
for k in pairs(count) do keys[#keys + 1] = k end
table.sort(keys)
local items = 0
for _, k in ipairs(keys) do items = items + count[k] end
print(string.format("items %d  (%.1f per 100 kills, %.1f per hour)", items, items * 100 / total, items / hours))
for _, k in ipairs(keys) do
    print(string.format("  %-10s %5d  %6.2f per 100 kills  %6.1f per hour", k, count[k], count[k] * 100 / total, count[k] / hours))
end
for _, k in ipairs({ "gold", "potion", "stone" }) do
    print(string.format("  %-10s %5d  %6.2f per 100 kills", k, other[k], other[k] * 100 / total))
end
