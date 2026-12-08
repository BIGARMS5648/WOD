-- Checks the item rules taken from Diablo II: quality odds, base grades, jewellery, ethereal and
-- set pieces, superior bonuses, unidentified drops and the sage in town.
-- Usage: lua5.1 web/tests/lua/items.lua
local ns = {}
for _, f in ipairs({ "Core", "Data", "Classes", "Loot", "Story", "Map", "Landmarks", "Items", "Game", "Monsters", "Skills", "Bot" }) do
    assert(loadfile("web/lua/game/" .. f .. ".lua"))("AshenAbyss", ns)
end
local G, Items, rng = ns.Game, ns.Items, ns.rng
rng.s = 12345

-- Quality odds of a helm at its own level, no magic find: Diablo II's 1/34 magic, 1/100 rare,
-- 1/400 unique (set pieces need level 20 or so here).
local n, c = 100000, {}
for _ = 1, n do
    local it = Items.Generate(rng, 40, { base = "helm", ql = 40, drop = true })
    local k = Items.QualityKey(it)
    c[k] = (c[k] or 0) + 1
    if it.rarity >= 2 then assert(it.unid, "dropped magic gear is unidentified") end
    if it.set then assert(not it.eth, "set pieces are never ethereal") end
    if it.rarity == 0 then assert(not it.sockets and it.lq, "low quality: named, never socketed") end
    if it.rarity == 2 then
        local pre, suf = 0, 0
        for _, a in ipairs(it.affixes) do if ns.AFFIX_BY_ID[a[1]].pre then pre = pre + 1 else suf = suf + 1 end end
        assert(pre <= 1 and suf <= 1 and pre + suf >= 1, "magic: one prefix and one suffix at most")
    elseif it.rarity == 3 then
        local pre, suf = 0, 0
        for _, a in ipairs(it.affixes) do if ns.AFFIX_BY_ID[a[1]].pre then pre = pre + 1 else suf = suf + 1 end end
        assert(pre <= 3 and suf <= 3 and #it.affixes >= 3, "rare: three to six affixes, three of a side at most")
    end
end
local function pct(k) return (c[k] or 0) * 100 / n end
print(string.format("helm 40/40: low %.1f%%  normal %.1f%%  sup %.1f%%  magic %.2f%%  rare %.2f%%  set %.2f%%  unique %.2f%%",
    pct("low"), pct("normal"), pct("sup"), pct("magic"), pct("rare"), pct("set"), pct("unique")))
assert(math.abs(pct("magic") - 2.8) < 0.6, "magic about 1 in 34 (of what is left after the better tests)")
assert(math.abs(pct("rare") - 1.0) < 0.25, "rare about 1 in 100")
assert(math.abs(pct("unique") - 0.25) < 0.1, "unique about 1 in 400")
assert(pct("low") > 30, "a base of the item's own level is often low quality")

-- An old base from a strong monster: never low quality, more often magic.
c = {}
for _ = 1, 20000 do
    local it = Items.Generate(rng, 80, { base = "helm", ql = 20 })
    local k = Items.QualityKey(it)
    c[k] = (c[k] or 0) + 1
    -- (Uniques and set pieces are made at the item level, so they are of its grade.)
    assert(it.rarity == 5 or Items.Grade(it) == 1, "a base of level 20 is of the normal grade")
end
assert(not c.low, "no low quality when the base is far below the item level")
-- magic: (34 - 60 / 3) = 14, about 1 in 14 instead of 1 in 34
assert((c.magic or 0) > 20000 * 0.055, "old bases are magic more often")

-- Grades follow the base level; requirements follow the grade and the magic.
local ex = Items.Generate(rng, 50, { rarity = 1, base = "chest", ql = 50 })
assert(Items.Grade(ex) == 2 and Items.ReqLevel(ex) > 1, "an exceptional base asks for a level")
local el = Items.Generate(rng, 70, { rarity = 1, base = "chest", ql = 70 })
assert(Items.Grade(el) == 3, "an elite base from 65")
assert(Items.Stats(el).armor > Items.Stats(Items.Generate(rng, 70, { rarity = 1, base = "chest", ql = 20 })).armor * 1.5,
    "the make, not the item level, sets the armor")

-- Rings and amulets are never plain; superior only on weapons and armor.
for _ = 1, 200 do
    assert(Items.Generate(rng, 30, { base = "ring", ql = 30 }).rarity >= 2, "rings are magic or better")
    local s = Items.Generate(rng, 30, { rarity = 1, sup = true, base = "sword" })
    assert(s.sup and (s.sup.pct or s.sup.acc or s.sup.dur), "a superior weapon has a bonus")
end
local sw = Items.Generate(rng, 30, { rarity = 1, base = "sword", ql = 30 })
local sup = { base = "sword", ilvl = 30, ql = 30, rarity = 1, q = sw.q, sup = { pct = 15 } }
assert(Items.Stats(sup).wMax > Items.Stats(sw).wMax * 1.14, "superior damage +15%")

-- Ethereal: half again the base armor, half the durability plus one, sells for less.
local plain = Items.Generate(rng, 40, { rarity = 1, base = "chest", ql = 40 })
local eth = { base = "chest", ilvl = 40, ql = 40, rarity = 1, q = plain.q, eth = true }
assert(math.abs(Items.Stats(eth).armor / Items.Stats(plain).armor - 1.5) < 0.02, "ethereal armor x1.5")
assert(Items.SellPrice(eth) < Items.SellPrice(plain), "ethereal sells for less")
assert(Items.MaxDur(plain) == ns.DURABILITY.chest and Items.MaxDur(eth) == math.floor(ns.DURABILITY.chest / 2) + 1,
    "ethereal durability: half plus one")
assert(Items.MaxDur({ base = "chest", ilvl = 40, rarity = 0 }) <= 10, "low quality gear has ten durability or less")
assert(Items.MaxDur({ base = "chest", ilvl = 40, rarity = 1, sup = { dur = 15 } }) > ns.DURABILITY.chest, "superior durability")
assert(not Items.MaxDur({ base = "bow", ilvl = 40, rarity = 1 }) and not Items.MaxDur({ base = "ring", ilvl = 40, rarity = 2 }),
    "bows and rings never wear")

-- Unidentified gear: shows only its make, cannot be worn, is identified in town.
G:Start(G:NewChar("vanguard"))
local char = G.char
char.level = 60
char.stats.might, char.stats.agility = 200, 200
G:Recalc()
local unid = Items.Generate(rng, 30, { rarity = 3, base = "helm", drop = true })
assert(unid.unid and Items.Name(unid) == Items.MakeName(unid), "an unidentified item shows only its make")
local tip = Items.Tooltip(unid, char.class)
local said = false
for _, l in ipairs(tip) do if l[1] == ns.tr("감정되지 않음", "Unidentified") then said = true end end
assert(said, "the tooltip says it is unidentified")
char.inv = { unid }
assert(not G:Equip(1), "unidentified gear cannot be worn")
assert(G:PowerWith(unid) == 0, "and is never an upgrade")
G:EnterTown(1)
assert(not unid.unid, "the sage identifies everything on the way into town")
assert(Items.Name(unid) ~= Items.MakeName(unid), "a rare has its own name once identified")
G:Equip(1)
assert(char.equip.helm == unid, "and can then be worn")

-- Durability: wear, a broken item stops counting, the smith mends it; ethereal gear he cannot.
for _, o in ipairs(G.zone.objects) do if o.kind == "npc_vendor" then G.player.x, G.player.y = o.x, o.y end end
assert(G:RepairAllCost() >= 0 and not G:Enhance("equip", "helm"), "the merchant neither mends nor enhances")
for _, o in ipairs(G.zone.objects) do if o.kind == "npc_smith" then G.player.x, G.player.y = o.x, o.y end end
char.gold = 10 ^ 7
local helm = char.equip.helm
G:Recalc()
local armor = G.player.st.armor
local cur = Items.Dur(helm)
G:Wear("helm")
assert(Items.Dur(helm) == cur - 1, "wear takes a point")
helm.dur = 1
G:Wear("helm")
assert(Items.Broken(helm) and G.player.st.armor < armor, "a broken helm gives no armor")
assert(Items.RepairCost(helm) > 0 and G:RepairAllCost() >= Items.RepairCost(helm), "mending costs gold")
local gold = char.gold
assert(G:RepairAll() > 0 and char.gold < gold and not Items.Broken(helm), "the smith mends it")
assert(G.player.st.armor == armor, "and it counts again")
helm.eth, helm.dur = true, 0
assert(Items.RepairCost(helm) == 0 and G:RepairAll() == 0 and Items.Broken(helm), "ethereal gear cannot be mended")
helm.eth, helm.dur = nil, nil
assert(G:Enhance("equip", "helm"), "gear can be enhanced")

-- A boss at forty: the bonus makes uniques common (Diablo II's act lords: about 1 in 15 checks).
c = {}
for _ = 1, 20000 do
    local it = Items.Generate(rng, 40, { base = "helm", ql = 40, qb = ns.DROP_TC[3].qb })
    local k = Items.QualityKey(it)
    c[k] = (c[k] or 0) + 1
end
assert(not c.low and not c.normal and (c.unique or 0) > 20000 * 0.04, "a lord's gear is magic or better, often unique")
-- Might and agility: heavy gear asks for might, bows for agility; unmet, it cannot be put on and
-- does nothing if worn; ethereal gear asks for 10 less.
local mail = Items.Generate(rng, 60, { rarity = 1, base = "chest", ql = 60 })
local rm, ra = Items.StatReq(mail)
assert(rm == math.floor(1.2 * 60) and ra == 0, "a chest asks for might by its base level")
local _, bowA = Items.StatReq({ base = "bow", ilvl = 60, ql = 60, rarity = 1 })
assert(bowA > 50, "a bow asks for agility")
local em = Items.StatReq({ base = "chest", ilvl = 60, ql = 60, rarity = 1, eth = true })
assert(em == rm - 10, "ethereal gear asks for 10 less")
assert(select(1, Items.StatReq({ base = "ring", ilvl = 60, rarity = 2 })) == 0, "rings ask for nothing")
char.inv = { mail }
char.equip.chest = nil
char.stats.might = rm - 1 - (G.player.st.might - char.stats.might)
G:Recalc()
assert(not G:Equip(1), "not enough might: it cannot be put on")
assert(G:PowerWith(mail) == 0 and G:PowerWith(mail, true) > 0, "it is an upgrade only with the points")
char.stats.might = char.stats.might + 1
G:Recalc()
assert(G:Equip(1) and char.equip.chest == mail, "with the might it can")
local withMail = G.player.st.armor
char.stats.might = char.stats.might - 1
G:Recalc()
assert(G.player.st.armor < withMail, "worn without the might it does nothing")
-- Mana leech and freezing: a hit fills mana; a frozen monster stops and shatters if it dies so.
G:EnterZone("a1z2", nil)
local m
for _, x in ipairs(G.zone.monsters) do if x.rarity == 0 and not x.dead then m = x; break end end
local p = G.player
p.st.manaLeech, p.st.freeze = 10, 100
p.mana = 0
m.life, m.maxLife = 1e6, 1e6
-- (Every attack can miss, 3% at the least: swing until one lands.)
for _ = 1, 10 do
    if p.mana > 0 then break end
    G:Hit(p, m, { phys = 500, attack = true, acc = 1e9, melee = true })
end
assert(p.mana > 0, "mana leech fills mana")
assert((m.frozenUntil or 0) > G.time and m.stunUntil > G.time, "a frozen monster cannot act")
m.life = 1
for _ = 1, 10 do
    if m.dead then break end
    m.frozenUntil = G.time + 5
    G:Hit(p, m, { phys = 10, attack = true, acc = 1e9 })
end
assert(m.dead and m.gibbed, "a frozen monster shatters when it dies")
-- Auras: a wrathful leader makes its pack hit harder; a pyre aura burns the hero in reach.
local lead
for _, x in ipairs(G.zone.monsters) do if x.rarity == 2 and not x.dead then lead = x; break end end
if not lead then lead = G:SpawnMonster({ type = G.zone.def.monsters and G.zone.def.monsters[1] or "zombie", x = p.x + 2, y = p.y, pack = 999, rarity = 2, mods = { "aura_wrath" } }) end
lead.aura, lead.awake, lead.auraColor = "wrath", true, { 1, 0, 0 }
G:AuraTick(lead)
assert((lead.auraUntil or 0) > G.time and lead.auraKind == "wrath", "the bearer shares its own aura")
lead.aura = "pyre"
lead.x, lead.y = p.x + 1, p.y
local life = p.life
p.life = p.st.maxLife
life = p.life
G:AuraTick(lead)
assert(p.life < life, "a pyre aura burns the hero in reach")
-- Rejuvenation potions: drunk with key 3, brewed in the crucible.
G:EnterTown(1)
local pots = char.potions
pots.life, pots.mana, pots.rejuv, pots.full = 6, 6, 0, 0
char.stones.ember1 = 3
assert(G:CrucibleRecipe({}, { { "ember", 1 } }) == "brew", "one chip and potions: a brew")
assert(G:Combine({}, { { "ember", 1 } }) == "brew" and pots.rejuv == 1 and pots.life == 3 and pots.mana == 3,
    "three life and three mana potions make a rejuvenation")
pots.rejuv = 3
assert(G:Combine({}, { { "ember", 1 }, { "ember", 1 } }) == "brewFull" and pots.full == 1 and pots.rejuv == 0,
    "three rejuvenations make a full one")
p.life, p.mana = p.st.maxLife * 0.5, p.st.maxMana * 0.5
pots.rejuv = 1
assert(G:UseRejuv() and pots.rejuv == 0 and pots.full == 1, "a plain one first when not low")
assert(p.life > p.st.maxLife * 0.8, "a third of life at once")
p.life = p.st.maxLife * 0.1
p.potionCd.rejuv = 0
assert(G:UseRejuv() and pots.full == 0 and p.life == p.st.maxLife, "a full one fills life")
-- Charms: magic, scaled by size, work from the bags, cannot be worn.
local small = Items.Generate(rng, 50, { base = "charm_s" })
local grand = Items.Generate(rng, 50, { base = "charm_g" })
assert(small.rarity == 2 and grand.rarity == 2 and #small.affixes >= 1, "charms are magic")
char.inv = { }
G:Recalc()
local before = G.player.st.maxLife
local lifeCharm
for _ = 1, 500 do
    local c = Items.Generate(rng, 50, { base = "charm_l" })
    for _, a in ipairs(c.affixes) do if a[1] == "life" then lifeCharm = c end end
    if lifeCharm then break end
end
char.inv[1] = lifeCharm
G:Update(0.01)
assert(G.player.st.maxLife > before, "a life charm in the bags raises life")
assert(not G:Equip(1), "a charm cannot be worn")
assert(G:CharmWorth(lifeCharm) > 0, "and it is worth keeping")
table.remove(char.inv, 1)
G:Update(0.01)
assert(G.player.st.maxLife == before, "out of the bags it does nothing")
-- Jewels: magic or rare, set into a free socket in the crucible; their affixes count.
local jw
for _ = 1, 200 do
    jw = Items.Generate(rng, 50, { base = "jewel", mf = 300 })
    if jw.rarity == 3 then break end
end
assert(jw.rarity == 3 and #jw.affixes >= 3 and not jw.sockets, "a rare jewel has three or four affixes and no sockets")
local host = Items.Generate(rng, 50, { rarity = 2, base = "helm" })
host.sockets, host.stones = 1, nil
char.inv = { host, jw }
assert(G:CrucibleRecipe({ 1, 2 }, {}) == "embed", "a jewel and a socketed item: the jewel can be set")
local key = jw.affixes[1][1]
local before = Items.Stats(host)[key] or 0
assert(G:Combine({ 1, 2 }, {}) == "embed" and #char.inv == 1, "the jewel leaves the bags")
assert(host.stones and host.stones[1][1] == "jewel" and (Items.Stats(host)[key] or 0) > before, "its affixes count in the item")
assert(Items.FreeSockets(host) == 0 and not Items.Inscription(host), "it fills the socket")
char.inv = { Items.Generate(rng, 50, { base = "jewel" }) }
assert(not G:Equip(1) and G:PowerWith(char.inv[1]) == 0, "a jewel is never worn")
-- The hireling: hired from the captain, dressed from the bags, struck down and brought back.
G:EnterTown(1)
for _, o in ipairs(G.zone.objects) do if o.kind == "npc_vendor" then G.player.x, G.player.y = o.x, o.y end end
char.gold = 10 ^ 7
char.inv = {}
assert(not G:Hire("guard"), "the merchant hires nobody out")
for _, o in ipairs(G.zone.objects) do if o.kind == "npc_captain" then G.player.x, G.player.y = o.x, o.y end end
assert(G:Hire("guard") and G:Merc() and G:MercAlly(), "a guard is hired and stands by")
local mc = G:Merc()
mc.level = 30
G.mercSt = nil
local bare = G:MercStats()
local blade = Items.Generate(rng, 30, { rarity = 1, base = "sword", ql = 30 })
local mail = Items.Generate(rng, 30, { rarity = 1, base = "chest", ql = 30 })
char.inv = { blade, mail, Items.Generate(rng, 30, { rarity = 1, base = "bow" }) }
assert(not G:MercSlotFor(char.inv[3]), "a guard cannot use a bow")
assert(G:MercEquip(1) and mc.equip.weapon == blade, "a sword goes on the guard")
assert(G:MercEquip(1) and mc.equip.chest == mail and #char.inv == 1, "and armor")
local dressed = G:MercStats()
assert(dressed.armor > bare.armor and dressed.dmgMax > 0, "its gear counts")
local life = mc.life
G:HitMerc(nil, { phys = 10, level = 1 })
assert(mc.life <= life, "blows take its life")
G:HitMerc(nil, { phys = 1e9, level = 1 })
assert(mc.dead and not G:MercAlly(), "it can fall")
assert(G:ReviveMerc() and not mc.dead and G:MercAlly(), "the captain brings it back")
local lv = mc.level
mc.level, mc.xp = 5, 0
char.level = 60
G:MercXp(1e7)
assert(mc.level > 5 and mc.level <= char.level, "it learns from the hero's kills, never past the hero")
assert(G:Hire("archer") and G:Merc().level == char.level - 2, "a new hand comes at about the hero's level")
local back = 0
for _, it in ipairs(char.inv) do if it == blade or it == mail then back = back + 1 end end
assert(back == 2, "what the last one wore comes back to the bags")
assert(lv)
-- Weapon sets: X puts the weapon and off-hand away and takes up the other pair.
local w1 = char.equip.weapon
G.swapT = 0
assert(G:SwapWeapons() and char.weaponSet == 2 and char.equip.weapon == nil and char.equip2.weapon == w1, "set II is empty")
G.swapT = 0
assert(G:SwapWeapons() and char.weaponSet == 1 and char.equip.weapon == w1, "and back to set I")
-- Corpses: the Gravecaller's dead rise from them, and Grave Feast devours them.
G:Start(G:NewChar("grave"))
G:EnterZone("a1z2", nil)
local gp = G.player
for _, x in ipairs(G.zone.monsters) do x.dead, x.gibbed = true, true end
local ok, why = G:SkillReady("g_shade")
assert(not ok and why == "corpse", "no corpse, no shade")
local body = G:SpawnMonster({ type = (next(ns.MONSTERS)), x = gp.x + 1, y = gp.y, pack = 0 })
body.dead, body.deadT, body.gibbed = true, 1, nil
assert(G:SkillReady("g_shade"), "a corpse nearby: a shade can rise")
local before = #G.allies
G:Summon(ns.SKILLS.g_shade, 1)
assert(#G.allies == before + 1 and body.consumed, "it rises from the corpse, which is used up")
assert(not G:SkillReady("g_shade"), "the corpse is gone")
-- Scrolls: a portal scroll is used up by T; without one the rite of return is slow.
G:Start(G:NewChar("vanguard"))
local sch = G.char
G:EnterTown(1)
local vend = G:FindObject("npc_vendor")
G.player.x, G.player.y = vend.x + 1, vend.y
sch.gold = 10000
sch.scrolls.tp, sch.scrolls.id = 0, 0
assert(G:BuyScroll("tp", 3) == 3 and sch.scrolls.tp == 3, "portal scrolls bought at the merchant")
assert(G:BuyScroll("id", 50) == ns.MAX_SCROLLS and sch.scrolls.id == ns.MAX_SCROLLS, "a tome holds no more than its cap")
G:EnterZone("a1z2", nil)
assert(G:BuyScroll("tp", 1) == 0, "no merchant in the wilds")
assert(G:CastRecall() and sch.scrolls.tp == 2 and G.player.act.dur < 2, "a scroll opens the way at once")
G.player.act = nil
sch.scrolls.tp = 0
assert(G:CastRecall() and G.player.act.dur == ns.RECALL_RITE, "without one the long rite")
G.player.act = nil
local unid = Items.Generate(rng, 30, { rarity = 2, base = "sword" })
unid.unid = true
table.insert(sch.inv, unid)
sch.scrolls.id = 1
assert(G:ReadIdentify(#sch.inv) and not unid.unid and sch.scrolls.id == 0, "an identify scroll reveals the item")
unid.unid = true
assert(not G:ReadIdentify(#sch.inv) and unid.unid, "none left: still unknown")
-- The townsfolk: every town has its four, each standing on open ground, each with a name and lines.
for act = 1, #ns.ACTS do
    G:EnterTown(act)
    local seen = {}
    for _, o in ipairs(G.zone.objects) do
        local info = ns.TOWNSFOLK[o.kind]
        if info then
            seen[o.kind] = true
            assert(o.name and o.name[1] ~= "", "act " .. act .. ": " .. o.kind .. " has a name")
            assert(G.zone.map:canFit(o.x, o.y, 0.25), "act " .. act .. ": " .. o.kind .. " stands on open ground")
            local key = ns.STORY.acts[act][info.key]
            assert(key and (ns.STORY.gossip[key] or info.key == "quest"), "act " .. act .. ": " .. o.kind .. " has small talk")
            local path = G.zone.map:findPath(G.zone.map.spawn.x, G.zone.map.spawn.y, o.x + 1, o.y)
                or G.zone.map:findPath(G.zone.map.spawn.x, G.zone.map.spawn.y, o.x, o.y + 1)
            assert(path, "act " .. act .. ": " .. o.kind .. " can be walked to")
        end
    end
    for kind in pairs(ns.TOWNSFOLK) do assert(seen[kind], "act " .. act .. " lacks " .. kind) end
end
-- Corpse retrieval: what a death takes stays with the corpse, and comes back when it is reached.
G:Start(G:NewChar("vanguard"))
local cc = G.char
cc.diff, cc.maxDiff = 2, 2
cc.ways[2]["a1z2"], cc.ways[2]["a1z3"] = true, true
cc.level = 10
cc.gold, cc.xp = 10000, math.floor(ns.XpForLevel(10) / 2)
local gold0, xp0 = cc.gold, cc.xp
local w0 = cc.equip.weapon
G:EnterZone("a1z2", nil)
G:PlayerDie()
assert(cc.corpse and cc.corpse.zone == "a1z2" and cc.gold < gold0 and cc.xp < xp0, "a death costs gold and experience")
assert(cc.corpse.gold == gold0 - cc.gold and cc.corpse.xp == xp0 - cc.xp, "and the corpse keeps exactly that")
G:Respawn()
assert(G.zone.isTown and not G.player.dead, "the hero rises in town")
assert(w0 and not cc.equip.weapon, "without the gear the corpse keeps")
-- Something picked up and put on meanwhile goes into the bags when the corpse's own comes back.
local stopgap = ns.Items.Generate(ns.NewRNG(5), 3, { rarity = 1, base = w0.base })
cc.equip.weapon = stopgap
G:EnterZone("a1z2", nil)
local body
for _, o in ipairs(G.zone.objects) do if o.kind == "herocorpse" then body = o end end
assert(body and G.zone.map:canFit(body.x, body.y, 0.3), "the corpse lies in that area, on open ground")
G.player.x, G.player.y = body.x, body.y
assert(G:Interact(body), "it can be reached")
assert(cc.gold == gold0 and cc.xp == xp0 and not cc.corpse, "reaching it gives back all that was lost")
do
    local inBag = false
    for _, it in ipairs(cc.inv) do if it == stopgap then inBag = true end end
    assert(cc.equip.weapon == w0 and inBag, "the corpse's weapon back in hand, the stopgap in the bags")
end
for _, o in ipairs(G.zone.objects) do assert(o.kind ~= "herocorpse", "and it is gone") end
-- Dying again first: the new corpse replaces the old, whose goods are lost for good.
G:PlayerDie()
local first = cc.corpse
G:Respawn()
G:EnterZone("a1z3", nil)
G:PlayerDie()
assert(cc.corpse ~= first and cc.corpse.zone == "a1z3", "only the newest corpse is kept")
G:Respawn()
-- On another difficulty it waits where it was.
cc.diff = 1
G:EnterZone("a1z3", nil)
for _, o in ipairs(G.zone.objects) do assert(o.kind ~= "herocorpse", "a corpse belongs to its difficulty") end
cc.diff = 2
-- Auto-play has it carried back to the town's fire (as leaving the game does), not run back for
-- without the gear it keeps, and takes it back there.
ns.Bot:SetEnabled(true)
G:EnterTown(1)
assert(ns.Bot:Destination() == 1 and cc.corpse.inTown, "auto-play has the corpse carried to town")
ns.Bot:SetEnabled(false)
-- With nothing left but farming, deaths spread out (never two in ten minutes) still mean the tier
-- is too hard: auto-play steps down a tier.
do
    local B, cq, t0 = ns.Bot, G.CurrentQuest, G.time
    G.CurrentQuest = function() return nil end
    B.deathLog, B.stepDown, B.fails = {}, nil, nil
    for k = 0, 1 do G.time = t0 + k * 2400; B:NoteDeath() end
    assert(not B.stepDown, "two deaths forty minutes apart are not yet a step down")
    G.time = t0 + 5400; B:NoteDeath()
    assert(B.stepDown and B.holdUntil > G.time, "three in two hours step the tier down")
    B.deathLog, B.stepDown = {}, nil
    G.time = t0 + 9000; B:NoteDeath()
    G.time = t0 + 9000 + 1200; B:NoteDeath()
    assert(B.stepDown, "and so do two in half an hour")
    G.CurrentQuest, G.time = cq, t0
    B.deathLog, B.stepDown, B.holdUntil, B.fails, B.clean, B.corpseGiveUp = {}, nil, nil, nil, nil, nil
end
print("item rules ok")
