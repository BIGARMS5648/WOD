-- Reports where and to what the auto-play bot dies. Usage: lua5.1 web/tests/lua/deaths.lua class hours seed
local ns = {}
for _, f in ipairs({ "Core", "Data", "Classes", "Loot", "Story", "Map", "Landmarks", "Items", "Game", "Monsters", "Skills", "Bot" }) do
    assert(loadfile("web/lua/game/" .. f .. ".lua"))("AshenAbyss", ns)
end
local G, Bot = ns.Game, ns.Bot
local cls, hours, seed = arg[1] or "vanguard", tonumber(arg[2] or "2"), tonumber(arg[3] or "7")
ns.rng.s = seed
G:Start(G:NewChar(cls))
Bot:SetEnabled(true)
local char = G.char
local byZone, byKiller, order = {}, {}, {}
local old = G.PlayerDie
G.PlayerDie = function(self, src)
    if not self.player.dead then
        local z = "d" .. char.diff .. ":" .. self.zone.id .. "@" .. char.level
        if not byZone[z] then byZone[z] = 0; order[#order + 1] = z end
        byZone[z] = byZone[z] + 1
        local k = src and src.def and (src.def.id .. (src.rarity > 0 and ("*" .. src.rarity) or "")) or "dot/unknown"
        byKiller[k] = (byKiller[k] or 0) + 1
    end
    return old(self, src)
end
while G.time < hours * 3600 do G:Update(1 / 30) end
local n = 0
for d = 1, 3 do for _, s in pairs(char.quests[d]) do if s == 3 then n = n + 1 end end end
print(string.format("%s: level %d diff %d (max %d) quests %d/%d deaths %d", cls, char.level, char.diff, char.maxDiff, n,
    #ns.QUEST_ORDER * 3, char.deaths))
local zs = {}
for _, z in ipairs(order) do zs[#zs + 1] = z .. "=" .. byZone[z] end
print("  zones: " .. table.concat(zs, " "))
local ks = {}
for k, v in pairs(byKiller) do ks[#ks + 1] = { k, v } end
table.sort(ks, function(a, b) return a[2] > b[2] end)
local out = {}
for i = 1, math.min(12, #ks) do out[#out + 1] = ks[i][1] .. "=" .. ks[i][2] end
print("  killers: " .. table.concat(out, " "))
