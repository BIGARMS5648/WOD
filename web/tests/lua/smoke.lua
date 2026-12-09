-- Headless smoke test: drives each class with a trivial "attack the nearest monster" loop.
local ns = {}
for _, f in ipairs({ "Core", "Data", "Classes", "Loot", "Story", "Map", "Landmarks", "Items", "Game", "Monsters", "Skills" }) do
    assert(loadfile("web/lua/game/" .. f .. ".lua"))("AshenAbyss", ns)
end
local G = ns.Game
for _, cls in ipairs(ns.CLASS_ORDER) do
    G:Start(G:NewChar(cls))
    local gate = G:FindObject("exit")
    G.player.x, G.player.y = gate.x, gate.y - 1
    assert(G:Interact(gate))
    assert(not G.zone.isTown, "should be in the field")
    local p = G.player
    local kills0 = G.char.kills
    local t = 0
    while t < 240 and not p.dead do
        if not p.intent and not p.act then
            local m = G:NearestMonster(p.x, p.y, 60)
            if m then
                G:CmdSkill(G.char.slots[1], m, m.x, m.y)
            end
            for _, d in ipairs(G.zone.drops) do
                if not p.intent and (d.gold or d.potion) then G:CmdPickup(d) end
            end
        end
        if p.life < p.st.maxLife * 0.5 then G:UsePotion("life") end
        G:Update(1 / 30)
        t = t + 1 / 30
    end
    print(string.format("%-9s t=%3.0fs level=%d kills=%d life=%.0f/%.0f gold=%d inv=%d dead=%s potions=%d alive=%d",
        cls, t, G.char.level, G.char.kills - kills0, p.life, p.st.maxLife, G.char.gold, #G.char.inv, tostring(p.dead),
        G.char.potions.life, G.zone.alive))
end
