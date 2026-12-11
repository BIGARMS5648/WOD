-- Ashen Abyss: game state, player, combat, loot, quests and town services.
local ADDON, ns = ...
local floor, min, max, sqrt = math.floor, math.min, math.max, math.sqrt
local T, Items, Map, rng = ns.T, ns.Items, ns.Map, ns.rng
local SKILLS, CLASSES = ns.SKILLS, ns.CLASSES

-- What a kind of monster sounds like when it falls.
local DIE_SOUND = {
    zombie = "die_undead", skeleton = "die_undead", cultist = "die_undead", slime = "die_slime", goblin = "die_goblin",
    orc_archer = "die_goblin", orc_heavy = "die_brute", minotaur = "die_brute", bear = "die_brute", demon = "die_brute",
    ant = "die_bug", spider = "die_bug",
    c_zombie = "die_undead", c_ghoul = "die_undead", c_corpse = "die_undead", c_icemummy = "die_undead",
    c_firemummy = "die_undead", c_demon = "die_brute", c_hellbeast = "die_brute", c_icebeast = "die_brute",
    c_reptile = "die_brute", c_medusa = "die_slime", c_spider = "die_bug", c_spider2 = "die_bug", c_spider3 = "die_bug",
    c_palespider = "die_bug", c_firespider = "die_bug", c_redspider = "die_bug", c_beetle = "die_bug",
    c_ichtian = "die_goblin", c_halberd = "die_brute", c_khajit = "die_goblin", c_thief = "die_goblin",
}
local CAST_SOUND = { fire = "fire", cold = "frost", light = "shock", poison = "curse" }

-- The sound of beginning a skill.
function ns.SkillSound(s)
    local k = s.kind
    if k == "melee" or k == "spin" or k == "charge" or k == "slam" or k == "leap" then return "swing" end
    if k == "buff" then return s.heal and "heal" or "buff" end
    if k == "aura" then return "buff" end
    if k == "curse" then return "curse" end
    if k == "blink" then return "blink" end
    if k == "minion" then return "summon" end
    if k == "sentry" then return "trap" end
    local el = s.element or "phys"
    if el == "phys" then return (k == "proj" or k == "chain" or k == "barrage") and "shoot" or "swing" end
    return CAST_SOUND[el] or "cast"
end

local G = { time = 0, fx = {}, snd = {}, msgs = {}, dirty = {}, uid = 0, speed = 1, hasUI = false }
ns.Game = G

local VISION = 11
local FLOW_RADIUS = 22

---------------------------------------------------------------------------
-- Small helpers
---------------------------------------------------------------------------
function G:NextUid()
    self.uid = self.uid + 1
    return self.uid
end

function G:Log(text, r, g, b)
    local m = self.msgs
    m[#m + 1] = { text, r or 1, g or 1, b or 1, self.time }
    if #m > 80 then table.remove(m, 1) end
    self.dirty.log = true
end

function G:Fx(t)
    if self.hasUI then
        local q = self.fx
        if #q < 200 then q[#q + 1] = t end
    end
end

-- Names a sound for the page to play (web/js/audio.js). late: it belongs to a thing still in
-- the air (a drop tumbling out of a kill), heard as it lands where the interface draws that flight.
-- x, y: where it happens, so that it is heard from there ("key|x|y").
function G:Sound(key, late, x, y)
    if self.hasUI then
        local q = (late and self.sndLate) or self.snd
        if x then key = string.format("%s|%.1f|%.1f", key, x, y) end
        if #q < 40 then q[#q + 1] = key end
    end
end

-- A monster's cry as it begins a blow or a shot, by its kind: the first time it attacks and then
-- every third time, heard from where it stands.
function G:MonsterCry(m)
    if not self.hasUI then return end
    m.cries = (m.cries or 0) + 1
    if m.cries % 3 ~= 1 then return end
    self:Sound("atk_" .. string.sub(DIE_SOUND[m.sprite] or "die_beast", 5), false, m.x, m.y)
end

-- The hero's voice as a skill begins: a shout behind a heavy blow or a skill with a cooldown, and
-- a breath on every third plain swing, never on top of the last one. Only for the screen.
local HEAVY = { slam = true, leap = true, charge = true, spin = true }
-- The heroes whose models are women speak with a woman's voice (the "_f" sounds).
local HEROINE = { ember = true, stalker = true, night = true }
function G:HeroSound(key)
    self:Sound((self.char and HEROINE[self.char.class]) and key .. "_f" or key)
end

function G:Voice(s, cd)
    local p = self.player
    if not self.hasUI or not p then return end
    if (p.voiceT or 0) > self.time then return end
    if HEAVY[s.kind] or cd > 0 or s.ai == "nuke" then
        self:HeroSound("shout")
        p.voiceT = self.time + 2.2
    elseif s.kind == "melee" then
        p.swings = (p.swings or 0) + 1
        if p.swings % 3 == 0 then
            self:HeroSound("effort")
            p.voiceT = self.time + 1.2
        end
    end
end

-- Weight of blows, for the screen only: a shake of the view and a moment's pause. The headless
-- simulations never set G.feel, so neither changes how fast the game runs there.
function G:Shake(amount)
    if amount > (self.shake or 0) then self.shake = min(1.5, amount) end
end

function G:HitStop(t)
    if self.feel and t > (self.hitStop or 0) then self.hitStop = t end
end

-- Spatters what the creature bleeds, flung away from the blow.
function G:Spatter(m, dx, dy, size)
    local c = ns.GORE[m.sprite] or { 0.75, 0.05, 0.04 }
    local d = sqrt(dx * dx + dy * dy)
    if d > 0.001 then dx, dy = dx / d, dy / d else dx, dy = 0, 0 end
    self:Fx({ type = "burst", key = "blood", x = m.x + dx * 0.35, y = m.y + dy * 0.35, lift = 0.5 + rng:next() * 0.4,
        size = size, color = c, dur = 0.45 })
end

function G:Text(x, y, text, r, g, b, big, lift)
    if self.hasUI then
        self:Fx({ type = "text", x = x, y = y, text = text, r = r, g = g, b = b, big = big, lift = lift })
    end
end

-- Sprite row for a facing vector (rows: W, NW, N, NE, E, SE, S, SW).
function G.FaceRow(dx, dy)
    local a = math.atan2(dy, dx)
    local i = floor(a / (math.pi / 4) + 0.5) % 8
    return (i + 4) % 8
end

local function faceTo(e, tx, ty)
    local dx, dy = tx - e.x, ty - e.y
    if dx * dx + dy * dy > 0.0001 then
        e.face = G.FaceRow(dx, dy)
        local d = sqrt(dx * dx + dy * dy)
        e.fx, e.fy = dx / d, dy / d
    end
end
G.FaceTo = faceTo

local function setAnim(e, anim)
    if e.anim ~= anim then e.anim = anim; e.animT = 0 end
end
G.SetAnim = setAnim

-- Moves an entity up to `step` toward a point, sliding along walls. Returns true on arrival.
function G:MoveEntity(e, tx, ty, step)
    local map = self.zone.map
    -- Only the hero opens doors; everyone else is stopped by a shut one.
    local fit = (e == self.player or not map.doorAt) and map.canFit or map.canPass
    local dx, dy = tx - e.x, ty - e.y
    local d = sqrt(dx * dx + dy * dy)
    if d <= step or d < 0.0001 then
        if fit(map, tx, ty, 0.25) then e.x, e.y = tx, ty end
        return true, false, step - d    -- (and how much of the step is left over)
    end
    local ux, uy = dx / d, dy / d
    e.face = G.FaceRow(dx, dy)
    e.fx, e.fy = ux, uy
    local nx, ny = e.x + ux * step, e.y + uy * step
    if fit(map, nx, ny, 0.25) then
        e.x, e.y = nx, ny
    elseif fit(map, nx, e.y, 0.25) then
        e.x = nx
    elseif fit(map, e.x, ny, 0.25) then
        e.y = ny
    else
        return false, true
    end
    return false
end

---------------------------------------------------------------------------
-- Character creation and stats
---------------------------------------------------------------------------
function G:NewChar(classId, name)
    local cls = CLASSES[classId]
    local c = {
        name = name or T(cls.name), class = classId, level = 1, xp = 0, statPts = 0, skillPts = 0,
        stats = {}, skills = {}, slots = {}, equip = {}, equip2 = {}, weaponSet = 1, inv = {}, gold = 0,
        potions = { life = 4, mana = 2, rejuv = 0, full = 0 }, scrolls = { tp = 5, id = 2 },
        diff = 1, maxDiff = 1, act = 1, rank = 0, rankXp = 0, ver = 2,
        quests = { {}, {}, {} }, qprog = { {}, {}, {} }, ways = { {}, {}, {} }, maxAct = { 1, 1, 1 },
        kills = 0, deaths = 0, played = 0,
        seen = {},      -- story moments already shown
        stones = {},    -- inscription stones held: "ember1" = count
    }
    c.seals = {}    -- seals held, by id
    c.respec = 1    -- free relearnings left (one more with each difficulty opened)
    for _, k in ipairs(ns.STAT_KEYS) do c.stats[k] = cls.base[k] end
    c.skills[cls.first] = 1
    c.slots[1] = cls.first
    -- Some classes begin with a second skill on the right button (the Gravecaller's first shade).
    if cls.second then
        c.skills[cls.second] = 1
        c.slots[2] = cls.second
    end
    c.equip.weapon = Items.Generate(rng, 1, { rarity = 1, base = cls.startWeapon })
    if cls.startOff then c.equip.offhand = Items.Generate(rng, 1, { rarity = 1, base = cls.startOff }) end
    for d = 1, 3 do c.ways[d][ns.ACTS[1].zones[1].id] = true end
    return c
end

-- World progress for the difficulty being played. The three campaign difficulties each keep
-- their own quests and waygates; Abyss tiers (difficulty 4 and up) have the whole world open.
function G:Diff()
    return ns.Difficulty(self.char.diff)
end

function G:Tier()
    local d = self.char.diff
    return (d > 3) and (d - 3) or 0
end

function G:Quests()
    local c = self.char
    if c.diff > 3 then return ns.ALL_DONE end
    return c.quests[c.diff]
end

function G:Ways()
    local c = self.char
    if c.diff > 3 then return ns.ALL_WAYS end
    return c.ways[c.diff]
end

function G:MaxAct()
    local c = self.char
    if c.diff > 3 then return #ns.ACTS end
    return c.maxAct[c.diff]
end

local function addStats(dst, src)
    for k, v in pairs(src) do
        if type(v) == "number" then dst[k] = (dst[k] or 0) + v end
    end
end

function G:SkillRank(id, char, plus)
    char = char or self.char
    local r = char.skills[id] or 0
    if r <= 0 then
        if SKILLS[id].basic then return 1 end
        return 0
    end
    if SKILLS[id].basic then return 1 end
    if not plus then
        local st = self.player and self.player.st
        plus = st and (st.plusSkills + (st.treePlus[SKILLS[id].tree] or 0)) or 0
    end
    return r + plus
end

-- Pure function: full derived stats for a character with the given equipment and buffs.
-- free (optional): an item whose might and agility requirements are waived (to weigh gear the
-- hero could wear after spending points).
function G:ComputeStats(char, equip, buffs, free)
    local cls = CLASSES[char.class]
    local a = {}
    -- What the class is born with (those who fight at arm's length are tougher).
    if cls.innate then addStats(a, cls.innate) end
    local sets
    -- Might and agility with everything worn, for the gear's own requirements (Diablo II counts
    -- what the gear gives towards them too).
    local haveM, haveA = char.stats.might, char.stats.agility
    for _, item in pairs(equip) do
        if not Items.Broken(item) then
            local s = Items.Stats(item)
            haveM = haveM + (s.might or 0) + (s.allStats or 0)
            haveA = haveA + (s.agility or 0) + (s.allStats or 0)
        end
    end
    -- Charms work from the bags (identified, of a level the hero has reached). Of the Sealed
    -- Chamber's embers only one counts.
    local ember
    for _, item in ipairs(char.inv or {}) do
        if not item.off and not item.unid and ns.BASES[item.base].charm and char.level >= Items.ReqLevel(item)
            and not (ember and item.leg == ns.SEAL_EMBER.id) then
            if item.leg == ns.SEAL_EMBER.id then ember = true end
            addStats(a, Items.Stats(item))
        end
    end
    for _, item in pairs(equip) do
        -- Broken gear does nothing until it is mended (and a broken set piece does not count),
        -- nor does gear whose might or agility the hero lacks.
        if not Items.Broken(item) and (item == free or Items.MeetsReq(item, haveM, haveA)) then
            addStats(a, Items.Stats(item))
            if item.set then
                sets = sets or {}
                sets[item.set] = sets[item.set] or {}
                sets[item.set][item.piece] = true
            end
        end
    end
    -- Set bonuses: every threshold reached counts.
    local setCount
    if sets then
        setCount = {}
        for id, pieces in pairs(sets) do
            local n = 0
            for _ in pairs(pieces) do n = n + 1 end
            setCount[id] = n
            local def = ns.SETS[id]
            if def then
                for need, bonus in pairs(def.bonus) do
                    if n >= need then addStats(a, bonus) end
                end
            end
        end
        -- Each piece's own bonus, worn with another of its set.
        for _, item in pairs(equip) do
            if item.set and (setCount[item.set] or 0) >= 2 and sets[item.set] and sets[item.set][item.piece] then
                local own = Items.SetPartial(item)
                if own then addStats(a, own) end
            end
        end
    end
    local plus = min(12, a.skills or 0)
    for id, rank in pairs(char.skills) do
        local s = SKILLS[id]
        if s and s.kind == "passive" and rank > 0 then
            addStats(a, s.passive(rank + plus + min(6, a["tree" .. (s.tree or 0)] or 0), char.level))
        end
    end
    if buffs then
        for _, b in pairs(buffs) do addStats(a, b.mods) end
    end
    -- The oath in force (one at a time), made stronger by whatever strengthens oaths.
    local oath = char.aura and SKILLS[char.aura]
    if oath and oath.kind == "aura" and oath.class == char.class and (char.skills[char.aura] or 0) > 0 then
        local k = 1 + (a.auraPct or 0) / 100
        for key, v in pairs(oath.aura(char.skills[char.aura] + plus, char.level)) do a[key] = (a[key] or 0) + v * k end
    end
    -- The hireling's aura, while it stands at the hero's side.
    local hdef = char.hire and ns.HIRE_BY_ID[char.hire]
    local mc = char.hire and char.merc
    if hdef and hdef.aura and mc and not mc.dead and char == self.char then
        for _, al in ipairs(self.allies or {}) do
            if al.hire then
                for key, v in pairs(hdef.aura.stats(mc.level or 1)) do a[key] = (a[key] or 0) + v end
                break
            end
        end
    end
    local L = char.level
    local st = { level = L, plusSkills = plus, sets = setCount,
        treePlus = { min(6, a.tree1 or 0), min(6, a.tree2 or 0), min(6, a.tree3 or 0) } }
    local all = a.allStats or 0
    for _, k in ipairs(ns.STAT_KEYS) do st[k] = char.stats[k] + (a[k] or 0) + all end
    st.maxLife = floor((cls.baseLife + cls.lifePerLevel * (L - 1) + st.vigor * cls.lifePerVigor + (a.life or 0))
        * (1 + (a.lifePct or 0) / 100))
    st.maxMana = floor((cls.baseMana + cls.manaPerLevel * (L - 1) + st.spirit * cls.manaPerSpirit + (a.mana or 0))
        * (1 + (a.manaPct or 0) / 100))
    local flat = a.flatDmg or 0
    st.dmgMin = (a.wMin or (1 + L * 0.3)) + flat
    st.dmgMax = (a.wMax or (2 + L * 0.5)) + flat
    st.weaponSpeed = a.wSpeed or 1.0
    local w = equip.weapon
    st.wtype = w and ns.BASES[w.base].wtype or cls.wtype
    st.dmgPct = (a.dmgPct or 0) + st[cls.dmgStat]
    st.elemPct = a.elemPct or 0
    st.addFire, st.addCold = a.addFire or 0, a.addCold or 0
    st.addLight, st.addPoison = a.addLight or 0, a.addPoison or 0
    st.acc = (60 + 12 * L + st.agility * 4 + (a.acc or 0)) * (1 + (a.accPct or 0) / 100)
    st.eva = (20 + 5 * L + st.agility * 2 + (a.eva or 0)) * (1 + (a.evaPct or 0) / 100)
    st.armor = floor(((a.armor or 0) + st.might * 0.5) * (1 + (a.armorPct or 0) / 100))
    local hasShield = equip.offhand and ns.BASES[equip.offhand.base].block
    st.block = hasShield and min(60, a.block or 0) or 0
    st.crit = min(75, 5 + st.agility * 0.04 + (a.crit or 0))
    st.critMult = 1.75 * (1 + (a.critMultPct or 0) / 100)
    st.firePct, st.coldPct = a.firePct or 0, a.coldPct or 0
    st.lightPct, st.poisonPct = a.lightPct or 0, a.poisonPct or 0
    st.dr = min(50, a.dr or 0)                  -- all damage taken reduced by this percentage
    st.haste = min(150, a.haste or 0)
    -- Resistances: the difficulty takes its toll first, then the cap (75, raised by a few items).
    local toll = ns.Difficulty(char.diff).res
    local all2 = (a.resAll or 0) + toll
    st.maxRes = 75 + min(15, a.maxRes or 0)
    local cap = st.maxRes
    st.res = {
        fire = min(cap, (a.resFire or 0) + all2), cold = min(cap, (a.resCold or 0) + all2),
        light = min(cap, (a.resLight or 0) + all2), poison = min(cap, (a.resPoison or 0) + all2),
    }
    st.pen = min(60, a.pen or 0)                -- part of an enemy's elemental resistance ignored
    st.sunder = min(50, a.sunder or 0)          -- chance on hit to strip part of remaining life
    st.stagger = min(60, a.stagger or 0)        -- chance for melee hits to stagger
    st.recovery = a.recovery or 0               -- shortens the hero's own stagger
    st.xpPct, st.cdr, st.potionPct = a.xpPct or 0, min(40, a.cdr or 0), a.potionPct or 0
    st.boltOnHit, st.chillOnHit, st.stunOnHit = a.boltOnHit or 0, a.chillOnHit or 0, min(25, a.stunOnHit or 0)
    st.lifeOnHit, st.goldOnHit, st.reflectPct = a.lifeOnHit or 0, a.goldOnHit or 0, a.reflectPct or 0
    st.eliteDmg, st.lowLifeDmg, st.fullLifeDmg = a.eliteDmg or 0, a.lowLifeDmg or 0, a.fullLifeDmg or 0
    st.slay = { dead = a.slayDead or 0, fiend = a.slayFiend or 0, beast = a.slayBeast or 0, folk = a.slayFolk or 0 }
    st.execute, st.killHaste, st.barrierOnKill = min(20, a.execute or 0), a.killHaste or 0, a.barrierOnKill or 0
    st.leech = min(20, a.leech or 0)
    st.manaLeech = min(20, a.manaLeech or 0)
    st.freeze = min(50, a.freeze or 0)
    st.lifeOnKill = a.lifeOnKill or 0
    st.manaOnKill = (a.manaOnKill or 0) + 1 + L * 0.08
    st.lifeRegen = 1 + L * 0.2 + st.vigor * 0.03 + (a.lifeRegen or 0)
    st.manaRegen = (1.2 + L * 0.05 + st.spirit * 0.05 + (a.manaRegen or 0)) * (1 + (a.manaRegenPct or 0) / 100)
    st.moveSpeed = 5.0 * (1 + min(60, a.moveSpeed or 0) / 100)
    -- Stamina (Diablo II's): running in the wilds spends it; out of it the hero walks.
    st.maxStamina = floor(60 + st.vigor * 1.5 + L)
    st.mf, st.gf = a.mf or 0, a.gf or 0
    st.thorns = a.thorns or 0
    st.pierce = min(100, a.pierce or 0)
    st.extraProj = a.extraProj or 0
    st.explodeOnKill = a.explodeOnKill or 0
    st.novaOnHit = a.novaOnHit or 0
    st.minionPct, st.minionHaste, st.minionCap = a.minionPct or 0, a.minionHaste or 0, a.minionCap or 0
    st.manaOnHit = a.manaOnHit or 0
    return st
end

function G:ArmorReduction(armor, attackerLevel)
    return min(0.75, armor / (armor + 60 + 25 * attackerLevel))
end

-- A single number used to compare equipment sets.
function G:Power(st, classId)
    local avg = (st.dmgMin + st.dmgMax) / 2
    local elem = (st.addFire + st.addCold + st.addLight + st.addPoison) * (1 + st.elemPct / 100)
    local cls = CLASSES[classId]
    local mainMul = (cls.wtype == "magic") and (1 + st.elemPct / 100) or 1
    local dmg = (avg * (1 + st.dmgPct / 100) * mainMul + elem) * (1 + st.crit / 100 * (st.critMult - 1))
    local dps = dmg / (st.weaponSpeed / (1 + st.haste / 100))
    if cls.wtype ~= "magic" then
        local lvl = st.level
        dps = dps * (st.acc / (st.acc + (20 + 9 * lvl) * 0.6))
    end
    -- What is left of a blow: some of it physical (armor takes its share), the rest elemental, a
    -- part for each element against its own resistance, then the flat reduction on the whole.
    -- (an average of the four resistances, weighed lightly, let auto-play trade them for damage:
    -- in the Abyss its hero stood at -10% cold and lightning, and packs of archers felled it in two
    -- seconds)
    local dr = self:ArmorReduction(st.armor, st.level)
    local function left(r) return 1 - max(-100, min(st.maxRes or 75, r)) / 100 end
    local taken = 0.4 * (1 - dr) + 0.15 * (left(st.res.fire) + left(st.res.cold) + left(st.res.light) + left(st.res.poison))
    taken = taken * (1 - (st.dr or 0) / 100)
    local ehp = st.maxLife / taken / (1 - st.block / 100 * 0.5)
    ehp = ehp * (1 + st.eva / (st.eva + 400) * 0.3)
    local util = 1 + st.mf / 500 + (st.moveSpeed / 5 - 1) * 0.3 + st.leech / 60 + st.manaLeech / 120 + st.freeze / 150 + st.plusSkills * 0.08
        + st.maxMana / 3000 + st.lifeRegen / 400
        + (st.treePlus[1] + st.treePlus[2] + st.treePlus[3]) * 0.03 + st.sunder / 250 + st.eliteDmg / 400
        + st.cdr / 200 + st.xpPct / 400 + st.minionPct / 300 + st.pen / 300 + st.stagger / 600 + st.recovery / 1500
        + st.fullLifeDmg / 500 + st.lowLifeDmg / 800 + st.killHaste / 300 + st.execute / 150 + st.boltOnHit / 300
        + (st.maxRes - 75) / 100 + st.barrierOnKill / 60
        + (st.slay.dead + st.slay.fiend + st.slay.beast + st.slay.folk) / 1200
    return dps * (ehp ^ 0.65) * util
end

function G:Recalc()
    local p, char = self.player, self.char
    local old = p.st
    p.st = self:ComputeStats(char, char.equip, p.buffs)
    if old then
        p.life = min(p.life, p.st.maxLife)
        p.mana = min(p.mana, p.st.maxMana)
    end
    p.stamina = min(p.st.maxStamina, p.stamina or p.st.maxStamina)
    -- A shape worn (bear form) shows for as long as its buff lasts.
    local sprite = CLASSES[char.class].sprite
    for id in pairs(p.buffs) do
        local form = SKILLS[id] and SKILLS[id].form
        if form then sprite = form end
    end
    p.sprite = sprite
    self.dirty.stats = true
end

---------------------------------------------------------------------------
-- Starting, zones and travel
---------------------------------------------------------------------------
function G:Start(char)
    self.char = char
    self.time = 0
    self.fx, self.msgs = {}, {}
    self.away = nil
    self.vault = self.vault or {}
    self.player = {
        kind = "player", uid = self:NextUid(), x = 0, y = 0, r = 0.35, side = 1, face = 6, fx = 0, fy = 1,
        anim = "stance", animT = 0, cds = {}, buffs = {}, stunUntil = 0, chillUntil = 0, hitFlash = 0,
        potionCd = { life = 0, mana = 0, rejuv = 0 }, sprite = CLASSES[char.class].sprite,
    }
    -- Heroes from before rejuvenation potions.
    char.potions.rejuv, char.potions.full = char.potions.rejuv or 0, char.potions.full or 0
    -- Skills since taken out of the game (the Wildcaller's broodlings) give their points back.
    for id, r in pairs(char.skills) do
        if not SKILLS[id] then
            char.skills[id] = nil
            char.skillPts = (char.skillPts or 0) + r
        end
    end
    for i = 1, 6 do
        if char.slots[i] and not SKILLS[char.slots[i]] then char.slots[i] = nil end
    end
    -- A corpse holding gear when the game was left waits in its act's town.
    if char.corpse and char.corpse.items and not char.corpse.inTown then
        char.corpse.inTown = true
        char.corpse.act = ns.ZONES[char.corpse.zone] and ns.ZONES[char.corpse.zone].act or 1
    end
    self.allies = {}
    self:Recalc()
    self.player.life, self.player.mana = self.player.st.maxLife, self.player.st.maxMana
    self:EnterTown(char.act or 1)
    self.dirty.all = true
end

local function resetTransient(self)
    local p = self.player
    p.intent, p.act, p.path = nil, nil, nil
    p.poison = nil
    p.stunUntil, p.chillUntil = 0, 0
    setAnim(p, "stance")
    self.lastTx, self.lastTy = nil, nil
    self.dirty.zone = true
    self.regroup = true         -- companions gather at the hero's side in the new place
    self:EnsureHire()
end

function G:RestockVendor()
    local char = self.char
    local stock = {}
    for i = 1, 10 do
        local roll = rng:next()
        local rarity = (roll < 0.45) and 2 or 1
        stock[i] = Items.Generate(rng, max(1, self:ShopLevel() + rng:int(-1, 2)),
            { rarity = rarity, sup = rarity == 1 and rng:chance(0.3), class = char.class })
    end
    self.vendor = { items = stock }
    self.dirty.vendor = true
end

-- Magic and better gear drops unidentified; the town's sage reads it all, free, as soon as the
-- hero is back (Diablo II's Cain after his rescue). Returns how many were identified.
function G:IdentifyAll()
    local n = 0
    for _, it in ipairs(self.char.inv) do
        if it.unid then it.unid = nil; Items.Invalidate(it); n = n + 1 end
    end
    if n > 0 then
        self:Log(ns.tr("마을 현자가 아이템 ", "The town sage identified ") .. n .. ns.tr("개를 감정했습니다.", " items."), 0.8, 0.8, 0.6)
        self.dirty.inv = true
    end
    return n
end

function G:EnterTown(actIndex, viaRecall)
    local char, p = self.char, self.player
    local act = ns.ACTS[actIndex]
    local map = Map.Generate({ town = act }, 1)
    local zone = {
        id = "town", isTown = true, act = actIndex, map = map, monsters = {}, drops = {}, projs = {},
        effects = {}, objects = map.objects, level = 0, name = act.town.name, tiles = act.town.tiles, alive = 0,
    }
    if viaRecall and self.zone and not self.zone.isTown then
        self.away = { zone = self.zone, x = p.x, y = p.y }
        zone.objects[#zone.objects + 1] = {
            kind = "portal", x = map.portalSpot.x, y = map.portalSpot.y,
            name = { "귀환 차원문", "Return Portal" }, sprite = "portal_gold",
        }
        p.x, p.y = map.portalSpot.x + 1.2, map.portalSpot.y
    else
        self.away = nil
        p.x, p.y = map.spawn.x, map.spawn.y
        -- Walked back in along the road.
        local from = self.zone and not self.zone.isTown and self.zone.act == actIndex and self.zone.id
        for _, o in ipairs(zone.objects) do
            if from and o.kind == "exit" and o.to == from then p.x, p.y = o.arriveX or o.x, o.arriveY or o.y end
        end
    end
    -- A corpse carried back to this town lies by the fire.
    local cp = char.corpse
    if cp and cp.inTown and cp.act == actIndex then
        zone.objects[#zone.objects + 1] = { kind = "herocorpse", x = map.spawn.x + 2.5, y = map.spawn.y + 1.5,
            name = { "영웅의 시체", "Your corpse" } }
    end
    for _, o in ipairs(zone.objects) do o.uid = o.uid or self:NextUid() end
    char.act = actIndex
    self:IdentifyAll()
    -- Story: the prologue on a hero's first step, then each act's opening on first arrival.
    local story = ns.STORY
    if story and not char.seen["act" .. actIndex] then
        char.seen["act" .. actIndex] = true
        local pages = {}
        if actIndex == 1 and not char.seen.intro then
            char.seen.intro = true
            for _, pg in ipairs(story.intro) do pages[#pages + 1] = pg end
        end
        pages[#pages + 1] = story.acts[actIndex].intro
        self:Story(act.name, pages)
    end
    self.zone = zone
    resetTransient(self)
    p.buffs = {}
    self:Recalc()
    p.life, p.mana = p.st.maxLife, p.st.maxMana
    self:RestockVendor()
    self:UpdateVision(true)
    self:Fx({ type = "banner", text = T(act.town.name), sub = T(act.name) })
end

-- The blight: every twenty minutes of play it settles on another of the zones the hero has found
-- (never a boss's lair). There the monsters are of the hero's own level or better, more of them
-- are champions, and they give more experience and loot. Returns the zone id, or nil.
ns.BLIGHT_TIME, ns.BLIGHT_XP, ns.BLIGHT_LOOT = 1200, 1.3, 1.5
function G:Blight()
    local char = self.char
    local slot = floor(char.played / ns.BLIGHT_TIME)
    if self.blightSlot ~= slot or self.blightDiff ~= char.diff or self.blightChar ~= char then
        local ways, cands = self:Ways(), {}
        for _, z in ipairs(ns.ZONE_ORDER) do
            if ways[z.id] and not z.boss then cands[#cands + 1] = z.id end
        end
        local was = (self.blightChar == char) and self.blightZone or nil
        self.blightSlot, self.blightDiff, self.blightChar = slot, char.diff, char
        self.blightZone = (#cands >= 3) and cands[(slot * 7919 + #char.name * 31 + char.diff) % #cands + 1] or nil
        if self.blightZone and was and was ~= self.blightZone then
            self:Log(ns.tr("재앙이 옮겨 갔습니다: ", "The blight has moved: ") .. T(ns.ZONES[self.blightZone].name), 1, 0.45, 0.35)
        end
    end
    return self.blightZone
end

function G:BlightLevel(def)
    return max(ns.ZoneLevel(def, self.char.diff), min(ns.MAX_LEVEL + 1, self.char.level + 1))
end

function G:EnterZone(zoneId, fromId)
    local char, p = self.char, self.player
    local def = ns.ZONES[zoneId]
    local act = ns.ACTS[def.act]
    local level = ns.ZoneLevel(def, char.diff)
    local blight = (self:Blight() == zoneId)
    if blight then level = self:BlightLevel(def) end
    if def.special then level = max(level, min(ns.MAX_LEVEL + 3, char.level + 2)) end
    local D = self:Diff()
    local quests = self:Quests()
    local wantChest, named = false, nil
    for _, q in ipairs(act.quests) do
        if q.zone == zoneId and quests[q.id] == 1 then
            if q.type == "fetch" then wantChest = true end
            if q.type == "named" then named = q end
        end
    end
    local prev = (def.index == 1) and "town" or act.zones[def.index - 1].id
    local nextZone = act.zones[def.index + 1]
    if def.side then
        -- A side dungeon: up the way it was entered, nothing further down.
        prev, nextZone, wantChest, named = def.side, nil, false, nil
    end
    local packs = D.packs
    if def.hidden then
        -- The Field of Oblivion: thick with the Forgotten, and their King among them.
        prev, nextZone = "town", nil
        named = { id = "oblivion_king", base = "forgotten", mods = { "frenzied", "stoneskin", "aura_doom" },
            target = { "망각의 왕", "The King of Oblivion" } }
        packs = (packs or 0) + 12
    end
    local map = Map.Generate({
        zone = def, prev = prev, next = nextZone and nextZone.id, townName = act.town.name,
        questChest = wantChest, named = named, level = level, packs = packs,
        side = ns.SIDE[zoneId], hoard = def.hoard,
    }, rng:int(1, 2000000000))
    local zone = {
        id = zoneId, def = def, act = def.act, map = map, monsters = {}, drops = {}, projs = {}, effects = {},
        objects = map.objects, level = level, name = def.name, tiles = def.tiles, alive = 0,
    }
    for _, o in ipairs(zone.objects) do o.uid = self:NextUid() end
    local cp = char.corpse
    if cp and cp.zone == zoneId and cp.diff == char.diff and not cp.inTown then
        local cx, cy = map.spawn.x, map.spawn.y
        local bx, by = floor(cp.x), floor(cp.y)
        for r = 0, 14 do
            local found
            for dy = -r, r do
                for dx = -r, r do
                    if (math.abs(dx) == r or math.abs(dy) == r) and not found and map:canFit(bx + dx + 0.5, by + dy + 0.5, 0.35) then
                        found = { bx + dx + 0.5, by + dy + 0.5 }
                    end
                end
            end
            if found then cx, cy = found[1], found[2]; break end
        end
        local o = { kind = "herocorpse", x = cx, y = cy, name = { "영웅의 시체", "Your corpse" }, uid = self:NextUid() }
        zone.objects[#zone.objects + 1] = o
    end
    self.zone = zone
    self.away = nil
    zone.blight = blight
    for _, s in ipairs(map.spawns) do
        -- Under the blight one in eight of the rank and file is a champion.
        if blight and (s.rarity or 0) == 0 and not s.named and rng:chance(0.125) then
            local c = {}
            for k, v in pairs(s) do c[k] = v end
            c.rarity = 1
            s = c
        end
        self:SpawnMonster(s)
    end
    -- In the Sealed Chamber the lord of the place is joined by two others, all of them hardier.
    if def.special then
        local lord
        for _, m in ipairs(zone.monsters) do if m.rarity == 3 then lord = m end end
        if lord then
            local at = { { -3.5, 1.5 }, { 3.5, 1.5 }, { 0, -3.5 }, { -2, -2 }, { 2, -2 } }
            local n = 0
            for _, id in ipairs(ns.SEAL_LORDS) do
                if id ~= lord.def.id then
                    for k = n + 1, #at do
                        local x, y = lord.x + at[k][1], lord.y + at[k][2]
                        n = k
                        if map:canFit(x, y, 0.9) then
                            self:SpawnMonster({ type = id, x = x, y = y, pack = 0, rarity = 3 })
                            break
                        end
                    end
                end
            end
            for _, m in ipairs(zone.monsters) do
                if m.rarity == 3 then m.maxLife = floor(m.maxLife * 1.5); m.life = m.maxLife end
            end
        end
    end
    p.x, p.y = map.spawn.x, map.spawn.y
    -- Coming from a neighbouring area: at the end of the road or the foot of the stairs that lead there.
    if fromId then
        for _, o in ipairs(zone.objects) do
            if o.kind == "exit" and o.to == fromId then p.x, p.y = o.arriveX or o.x, o.arriveY or o.y end
        end
    end
    if char.diff <= 3 and not def.special and not def.side then char.ways[char.diff][zoneId] = true end
    char.act = def.act
    resetTransient(self)
    self:UpdateVision(true)
    -- (brief: it gives way to the fight, should one start under it - web/js/ui/hud.js)
    self:Fx({ type = "banner", text = T(def.name), brief = true,
        sub = T(D.name) .. "  ·  " .. ns.tr("몬스터 레벨 ", "Monster level ") .. level
            .. (blight and ("  ·  |cffff6050" .. ns.tr("재앙이 내린 곳", "Blighted") .. "|r") or "") })
    if blight then
        self:Log(ns.tr("재앙이 내린 곳입니다: 괴물이 강해지고 경험치 +30%, 전리품 +50%.",
            "The blight lies here: stronger monsters, +30% experience, +50% loot."), 1, 0.45, 0.35)
    end
    self.dirty.quests = true
end

function G:UpdateVision(force)
    local p, map = self.player, self.zone.map
    local tx, ty = floor(p.x), floor(p.y)
    if force or tx ~= self.lastTx or ty ~= self.lastTy then
        self.lastTx, self.lastTy = tx, ty
        if map:computeFOV(p.x, p.y, VISION) then self.dirty.map = true end
        if not self.zone.isTown then map:buildFlow(p.x, p.y, FLOW_RADIUS) end
        self.dirty.view = true
    end
end

-- Hands a piece of narration to the interface (title and pages of { Korean, English } text).
function G:Story(title, pages)
    if self.onStory then
        self.onStory(title, pages)
    end
end

-- Nearest object of a kind within reach of the player.
function G:Near(kind, reach)
    local p = self.player
    reach = reach or 3.2
    for _, o in ipairs(self.zone.objects) do
        if o.kind == kind and not o.used then
            local dx, dy = o.x - p.x, o.y - p.y
            if dx * dx + dy * dy <= reach * reach then return o end
        end
    end
    return nil
end

function G:FindObject(kind, pred)
    for _, o in ipairs(self.zone.objects) do
        if o.kind == kind and not o.used and (not pred or pred(o)) then return o end
    end
    return nil
end

function G:Interact(o)
    local p = self.player
    local dx, dy = o.x - p.x, o.y - p.y
    if dx * dx + dy * dy > 3.2 * 3.2 or o.used then return false end
    if o.kind == "exit" then
        if o.to == "town" then
            self:EnterTown(self.zone.act)
        else
            self:EnterZone(o.to, self.zone.id)
        end
    elseif o.kind == "portal" then
        local s = self.away
        if s then
            self.zone = s.zone
            p.x, p.y = s.x, s.y
            self.away = nil
            resetTransient(self)
            self:UpdateVision(true)
            self:Fx({ type = "burst", key = "gold_burst", x = p.x, y = p.y, size = 3 })
        end
    elseif o.kind == "herocorpse" then
        self:ClaimCorpse(o)
    elseif o.kind == "chest" then
        o.used = true
        self:Sound("chest")
        if o.trap then
            -- A trapped chest bursts as it opens.
            local pkt = { level = self.zone.level }
            pkt[o.trap] = ns.MonsterDamage(self.zone.level) * 2.4 * self:Diff().dmg
            self:AddBlast(o.x, o.y, 2.8, 0.35, pkt, nil)
            self:Sound("trap")
            self:Text(o.x, o.y, ns.tr("함정!", "Trap!"), 1, 0.45, 0.3, false, 1.2)
        end
        self:Fx({ type = "burst", key = "gold_burst", x = o.x, y = o.y, size = 2.5 })
        if o.quest then
            self:QuestEvent("fetch")
        end
        if o.hoard then
            -- A side dungeon's hoard: three things of better quality and a heap of gold.
            for _ = 1, 3 do
                self:SpawnDrop(o.x, o.y, { item = Items.Generate(rng, self.zone.level, { class = self.char.class,
                    mf = p.st.mf + self:Diff().mf, qb = ns.QUEST_CHEST_QB, tier = self:Tier(), drop = true }) })
            end
            self:RollTreasure(o.x, o.y, ns.CHEST_TC, self.zone.level, nil)
            self:SpawnDrop(o.x, o.y, { gold = floor((30 + self.zone.level * 18) * rng:range(0.8, 1.3)) })
            self:Fx({ type = "shock", x = o.x, y = o.y, size = 5, color = { 1, 0.8, 0.35 } })
        end
        if o.quest then
            for _ = 1, 2 do
                self:SpawnDrop(o.x, o.y, { item = Items.Generate(rng, self.zone.level, { class = self.char.class,
                    mf = p.st.mf + self:Diff().mf, qb = ns.QUEST_CHEST_QB, tier = self:Tier(), drop = true }) })
            end
        else
            self:RollTreasure(o.x, o.y, ns.CHEST_TC, self.zone.level, nil)
        end
        self:SpawnDrop(o.x, o.y, { gold = floor((8 + self.zone.level * 5) * rng:range(0.7, 1.5)) })
    elseif o.kind == "shrine" then
        o.used = true
        local sh = ns.SHRINE_BY_ID[o.shrine]
        if sh.refill then
            p.life, p.mana = p.st.maxLife, p.st.maxMana
        else
            -- One blessing at a time: a new shrine replaces the last.
            for id in pairs(p.buffs) do
                if type(id) == "string" and id:sub(1, 7) == "shrine_" then p.buffs[id] = nil end
            end
            p.buffs["shrine_" .. sh.id] = { untilT = self.time + sh.dur, mods = sh.mods, xp = sh.xp }
            self:Recalc()
        end
        self:Log(T(sh.name) .. ": " .. T(sh.text), sh.color[1], sh.color[2], sh.color[3])
        self:Sound("buff")
        self:Fx({ type = "burst", key = "gold_burst", x = o.x, y = o.y, lift = 0.6, size = 4, color = sh.color })
        self:Fx({ type = "shock", x = o.x, y = o.y, size = 6, color = sh.color })
        self.dirty.hud = true
    elseif o.kind == "urn" then
        o.used = true
        self:Sound("hit")
        self:Fx({ type = "burst", key = "hit", x = o.x, y = o.y, lift = 0.4, size = 1.8 })
        local roll = rng:next()
        if roll < 0.5 then
            self:SpawnDrop(o.x, o.y, { gold = max(1, floor((2 + self.zone.level * 1.2) * rng:range(0.6, 1.4) * (1 + p.st.gf / 100))) })
        elseif roll < 0.62 then
            self:SpawnDrop(o.x, o.y, { potion = rng:chance(0.6) and "life" or "mana" })
        elseif roll < 0.7 then
            self:SpawnDrop(o.x, o.y, { item = Items.Generate(rng, self.zone.level, {
                class = self.char.class, mf = p.st.mf + self:Diff().mf, tier = self:Tier(), drop = true }) })
        elseif roll < 0.715 then
            self:SpawnDrop(o.x, o.y, { stone = { ns.STONE_ORDER[rng:int(1, #ns.STONE_ORDER)], 1 } })
        end
    elseif ns.TOWNSFOLK[o.kind] or o.kind == "waygate" or o.kind == "stash" then
        if self.onService then self.onService(o.kind, o) end
    end
    return true
end

-- Taking back what the corpse kept: all the gold and the experience lost with it.
function G:ClaimCorpse(o)
    local char, cp = self.char, self.char.corpse
    o.used = true
    for i, ob in ipairs(self.zone.objects) do
        if ob == o then table.remove(self.zone.objects, i); break end
    end
    if not cp then return false end
    char.corpse = nil
    char.gold = char.gold + (cp.gold or 0)
    if (cp.xp or 0) > 0 then self:GainXp(cp.xp, true) end
    -- The gear goes back on where it was worn; whatever was put on there since goes into the bags,
    -- else at the hero's feet. (it went into the bags itself, behind what had been put on: with the
    -- bags full, a hero's best pieces were left lying in town)
    local p = self.player
    for _, e in ipairs(cp.items or {}) do
        local slot, it, set = e[1], e[2], e[3]
        local into = (set == 2) and char.equip2 or char.equip
        local spare = it
        if into then spare, into[slot] = into[slot], it end
        -- (a two-handed weapon back in hand takes the shield put on since off the arm)
        if into and slot == "weapon" and ns.BASES[it.base].twoHand and into.offhand then
            if spare then
                if self:CanCarry(spare) then char.inv[#char.inv + 1] = spare else self:SpawnDrop(p.x, p.y, { item = spare }) end
            end
            spare, into.offhand = into.offhand, nil
        end
        if spare then
            if self:CanCarry(spare) then
                char.inv[#char.inv + 1] = spare
            else
                self:SpawnDrop(p.x, p.y, { item = spare })
            end
        end
    end
    if cp.items then
        self:Recalc()
        self.dirty.inv = true
    end
    self:Sound("coins")
    self:Fx({ type = "burst", key = "gold_burst", x = o.x, y = o.y, size = 2.5 })
    local msg = ns.tr("시체를 되찾았습니다: 금화 +", "Corpse recovered: gold +") .. ns.comma(cp.gold or 0)
    if (cp.xp or 0) > 0 then msg = msg .. ns.tr(", 경험치 +", ", experience +") .. ns.comma(cp.xp) end
    self:Log(msg, 1, 0.85, 0.4)
    self.dirty.hud = true
    return true
end

-- A corpse given up for lost (or left when the game was closed) is carried back to its act's town,
-- as Diablo II puts it there when the game is left: it can be taken back by the fire.
function G:CorpseToTown()
    local cp = self.char.corpse
    if not cp or cp.inTown then return end
    cp.inTown = true
    cp.act = ns.ZONES[cp.zone] and ns.ZONES[cp.zone].act or 1
    self:Log(ns.tr("시체가 마을로 옮겨졌습니다: ", "Your corpse was carried back to town: ")
        .. T(ns.ACTS[cp.act].town.name), 1, 0.7, 0.45)
end

-- Seals: whether one of each is held, and the way into the Sealed Chamber they open.
function G:CanOpenSeal()
    local seals = self.char.seals
    for _, s in ipairs(ns.SEALS) do
        if (seals[s.id] or 0) < 1 then return false end
    end
    return true
end

function G:OpenSeal()
    local char = self.char
    if not self.zone.isTown or not self:Near("waygate", 4) or not self:CanOpenSeal() then return false end
    for _, s in ipairs(ns.SEALS) do char.seals[s.id] = char.seals[s.id] - 1 end
    self:EnterZone(ns.SEAL_ZONE, nil)
    self:Sound("portal")
    self:Log(ns.tr("인장 셋이 부서지며 봉인의 방이 열렸습니다.", "Three seals break and the Sealed Chamber opens."), 0.85, 0.7, 1)
    return true
end

-- A lord has fallen: on Torment and in the Abyss it may leave its seal; in the Sealed Chamber the
-- last of the three leaves the chamber's hoard.
function G:SealKill(m)
    local char, zone = self.char, self.zone
    if m.noReward then return end
    if zone.def.special then
        for _, x in ipairs(zone.monsters) do
            if x.rarity == 3 and not x.dead then return end
        end
        char.sealsBroken = (char.sealsBroken or 0) + 1
        local tier = self:Tier()
        for _ = 1, 2 do
            self:SpawnDrop(m.x, m.y, { item = Items.Generate(rng, zone.level, { rarity = 5, class = char.class, tier = tier, drop = true }) })
        end
        for _ = 1, 3 do
            self:SpawnDrop(m.x, m.y, { stone = { ns.STONE_ORDER[rng:int(1, #ns.STONE_ORDER)], 3 } })
        end
        self:SpawnDrop(m.x, m.y, { stone = { ns.STONE_ORDER[rng:int(1, #ns.STONE_ORDER)], 4 } })
        self:SpawnDrop(m.x, m.y, { gold = floor((300 + zone.level * 60) * rng:range(0.8, 1.2)) })
        -- And the chamber's own prize, found nowhere else.
        local ember = Items.SealEmber(rng, zone.level)
        ember.unid = true
        self:SpawnDrop(m.x, m.y, { item = ember })
        self:Fx({ type = "banner", text = ns.tr("봉인이 풀렸습니다", "The seal is broken"),
            sub = ns.tr("봉인의 방 ", "Sealed Chamber ") .. char.sealsBroken .. ns.tr("번째 정복", " cleared") })
        self:Sound("quest")
        return
    end
    if char.diff < 3 then return end
    for _, s in ipairs(ns.SEALS) do
        if s.from[m.def.id] and rng:chance(min(0.6, 0.3 + self:Tier() * 0.02)) then
            char.seals[s.id] = (char.seals[s.id] or 0) + 1
            self:Log(ns.tr("획득: ", "Looted: ") .. "|cffd9b3ff" .. T(s.name) .. "|r", 0.85, 0.7, 1)
            self:Sound("prize")
            self.dirty.inv = true
        end
    end
end

-- The Lightless Key and a Dawnstone essence or better, both in hand.
function G:HiddenKeys()
    local char = self.char
    local key
    for i, it in ipairs(char.inv) do if it.leg == ns.LIGHT_KEY.id then key = i; break end end
    if not key then return nil end
    for rank = 3, #ns.STONE_RANKS do
        if (char.stones["dawn" .. rank] or 0) > 0 then return key, rank end
    end
    return nil
end

function G:OpenHidden()
    local key, rank = self:HiddenKeys()
    if not key then return false end
    return self:Combine({ key }, { { "dawn", rank } }) and true or false
end

function G:WaygateTravel(target)
    local char = self.char
    if target == ns.SEAL_ZONE then return self:OpenSeal() end
    if target == ns.HIDDEN_ZONE then return self:OpenHidden() end
    if not self.zone.isTown or not self:Near("waygate", 4) then return false end
    if type(target) == "number" then
        if target < 1 or target > self:MaxAct() then return false end
        self:EnterTown(target)
        self:Sound("portal")
        return true
    end
    if not self:Ways()[target] then return false end
    self:EnterZone(target, nil)
    self:Sound("portal")
    return true
end

function G:SetDifficulty(d)
    local char = self.char
    if not self.zone.isTown or d < 1 or d > char.maxDiff or d == char.diff then return false end
    char.diff = d
    self:EnterTown(min(char.act, self:MaxAct()))
    self:Log(ns.tr("난이도: ", "Difficulty: ") .. T(ns.Difficulty(d).name), 1, 0.8, 0.3)
    self.dirty.quests = true
    return true
end

---------------------------------------------------------------------------
-- Player commands
---------------------------------------------------------------------------
function G:PathTo(x, y)
    local p, map = self.player, self.zone.map
    local path = map:findPath(p.x, p.y, x, y)
    if not path then return false end
    if #path > 0 then
        -- Finish on the exact point when it is standable, not on the tile centre.
        if map:canFit(x, y, 0.25) and floor(x) == floor(path[#path].x) and floor(y) == floor(path[#path].y) then
            path[#path] = { x = x, y = y }
        end
        path = map:smoothPath(p.x, p.y, path)
    end
    p.path, p.pathI = path, 1
    p.pathGoalX, p.pathGoalY = x, y
    p.pathT = self.time
    return true
end

-- A point no path reaches - a click deep in the rock, or past what the search looks through: the
-- hero goes toward it as far as it can, as in Diablo II (it stood still, and a held button over
-- the dark between two cave passages stopped it dead). The first standable point on the line back
-- from the click that a short way reaches, else straight on until the wall.
function G:PathToward(x, y)
    local p, map = self.player, self.zone.map
    local dx, dy = x - p.x, y - p.y
    local d = sqrt(dx * dx + dy * dy)
    if d < 0.6 then return false end
    local n = math.ceil(d / 0.5)
    local tries, inRock = 0, true
    for i = n - 1, 1, -1 do
        local qx, qy = p.x + dx * i / n, p.y + dy * i / n
        local fits = map:canFit(qx, qy, 0.25)
        if fits and inRock then
            local path = map:findPath(p.x, p.y, qx, qy, 2500)
            if path and #path <= d * i / n * 2 + 4 then
                if #path > 0 and floor(qx) == floor(path[#path].x) and floor(qy) == floor(path[#path].y) then
                    path[#path] = { x = qx, y = qy }
                end
                path = (#path > 0) and map:smoothPath(p.x, p.y, path) or { { x = qx, y = qy } }
                p.path, p.pathI, p.pathGoalX, p.pathGoalY, p.pathT = path, 1, qx, qy, self.time
                return true
            end
            tries = tries + 1
            if tries >= 3 then break end
        end
        inRock = not fits
    end
    local far
    for i = 1, n do
        local qx, qy = p.x + dx * i / n, p.y + dy * i / n
        if not map:walkLine(p.x, p.y, qx, qy, 0.3) then break end
        far = i
    end
    local qx, qy
    if far then
        qx, qy = p.x + dx * far / n, p.y + dy * far / n
    else
        -- Already against the wall that way: along it, to the spot near by that is nearest the click.
        local best = d - 0.8
        local hx, hy = floor(p.x), floor(p.y)
        for oy = -3, 3 do
            for ox = -3, 3 do
                local cx, cy = hx + ox + 0.5, hy + oy + 0.5
                local e = sqrt((x - cx) ^ 2 + (y - cy) ^ 2)
                if e < best and map:canFit(cx, cy, 0.3) and map:walkLine(p.x, p.y, cx, cy, 0.3) then
                    best, qx, qy = e, cx, cy
                end
            end
        end
        if not qx then return false end
    end
    p.path, p.pathI, p.pathGoalX, p.pathGoalY, p.pathT = { { x = qx, y = qy } }, 1, qx, qy, self.time
    return true
end

-- toward: a click of the player's own (the bot takes a refusal as "unreachable", and moves on).
function G:CmdMove(x, y, toward)
    local p = self.player
    if p.dead then return false end
    if self:PathTo(x, y) then
        -- A point in the hero's own tile: a step straight to it (the path there is empty, and the
        -- hero stood still: a click beside it did nothing, and a held button stopped it a metre short).
        if #p.path == 0 and self.zone.map:canFit(x, y, 0.25) and (x - p.x) ^ 2 + (y - p.y) ^ 2 > 0.01 then
            p.path, p.pathI = { { x = x, y = y } }, 1
        end
        p.intent = { kind = "move" }
        return true
    end
    if toward and self:PathToward(x, y) then
        p.intent = { kind = "move" }
        return true
    end
    return false
end

-- target: entity or nil; x, y: aim point. hold = keep repeating while the target lives.
function G:CmdSkill(skillId, target, x, y)
    local p = self.player
    if p.dead then return false end
    p.intent = { kind = "skill", skill = skillId, target = target, x = x, y = y }
    return true
end

function G:CmdInteract(o)
    if self.player.dead then return false end
    self.player.intent = { kind = "interact", obj = o }
    return true
end

function G:CmdPickup(drop)
    if self.player.dead then return false end
    self.player.intent = { kind = "pickup", drop = drop }
    return true
end

function G:CmdStop()
    local p = self.player
    p.intent, p.path = nil, nil
end

-- Rejuvenation (Diablo II's purple potions): a third of life and mana at once, the full one all of
-- both. Key 3 drinks a full one when life or mana is low (under 30%) and one is carried, else a
-- plain one, else a full one. Merchants never sell them.
function G:UseRejuv()
    local p, char = self.player, self.char
    if p.dead or (p.potionCd.rejuv or 0) > self.time then return false end
    if p.life >= p.st.maxLife and p.mana >= p.st.maxMana then return false end
    local low = p.life < p.st.maxLife * 0.3 or p.mana < p.st.maxMana * 0.3
    local kind
    if (char.potions.full or 0) > 0 and (low or (char.potions.rejuv or 0) <= 0) then kind = "full"
    elseif (char.potions.rejuv or 0) > 0 then kind = "rejuv" end
    if not kind then return false end
    local share = (kind == "full") and 1 or 0.35
    p.life = min(p.st.maxLife, p.life + p.st.maxLife * share)
    p.mana = min(p.st.maxMana, p.mana + p.st.maxMana * share)
    char.potions[kind] = char.potions[kind] - 1
    self:Fx({ type = "burst", key = "sparkle", x = p.x, y = p.y, lift = 0.6, size = (kind == "full") and 2.4 or 1.8,
        color = { 0.8, 0.4, 1 } })
    self:Sound("potion")
    p.potionCd.rejuv = self.time + 1
    self.dirty.hud = true
    return true
end

function G:UsePotion(kind)
    local p, char = self.player, self.char
    if kind == "rejuv" or kind == "full" then return self:UseRejuv() end
    if p.dead or (char.potions[kind] or 0) <= 0 or p.potionCd[kind] > self.time then return false end
    if kind == "life" then
        if p.life >= p.st.maxLife then return false end
        p.life = min(p.st.maxLife, p.life + p.st.maxLife * 0.45 * (1 + p.st.potionPct / 100))
        -- The hireling at the hero's side drinks with them (Diablo II's potion fed to the mercenary).
        local mc = self:Merc()
        if mc and not mc.dead and self:MercAlly() then
            local ms = self:MercStats()
            mc.life = min(ms.maxLife, (mc.life or ms.maxLife) + ms.maxLife * 0.35)
        end
        self:Fx({ type = "burst", key = "blood", x = p.x, y = p.y, lift = 0.6, size = 1.6, color = { 1, 0.3, 0.3 } })
    else
        if p.mana >= p.st.maxMana then return false end
        p.mana = min(p.st.maxMana, p.mana + p.st.maxMana * 0.5 * (1 + p.st.potionPct / 100))
        self:Fx({ type = "burst", key = "sparkle", x = p.x, y = p.y, lift = 0.6, size = 1.6 })
    end
    char.potions[kind] = char.potions[kind] - 1
    self:Sound("potion")
    p.potionCd[kind] = self.time + 5
    self.dirty.hud = true
    return true
end

-- Scrolls (Diablo II's): town portal and identify, bought from the merchant, at most 20 of each.
ns.MAX_SCROLLS = 20
ns.RECALL_RITE = 6 -- seconds to return without a scroll
function G:ScrollPrice(kind)
    local l = self.char.level
    return (kind == "tp") and (20 + l * 2) or (15 + l)
end

function G:BuyScroll(kind, count)
    local char = self.char
    if not self.zone.isTown or not self:Near("npc_vendor", 4) then return 0 end
    local price, n = self:ScrollPrice(kind), 0
    for _ = 1, count or 1 do
        if char.gold < price or (char.scrolls[kind] or 0) >= ns.MAX_SCROLLS then break end
        char.gold = char.gold - price
        char.scrolls[kind] = (char.scrolls[kind] or 0) + 1
        n = n + 1
    end
    if n > 0 then self:Sound("trade"); self.dirty.hud, self.dirty.vendor = true, true end
    return n
end

-- Reads an identify scroll on a carried item.
function G:ReadIdentify(index)
    local char = self.char
    local it = char.inv[index]
    if not it or not it.unid then return false end
    if (char.scrolls.id or 0) <= 0 then
        self:Log(ns.tr("감정 두루마리가 없습니다.", "No identify scrolls left."), 1, 0.4, 0.4)
        return false
    end
    char.scrolls.id = char.scrolls.id - 1
    it.unid = nil
    Items.Invalidate(it)
    self:Sound("gem")
    self:Log(ns.tr("감정: ", "Identified: ") .. Items.ColoredName(it))
    self.dirty.inv, self.dirty.hud = true, true
    return true
end

function G:CastRecall()
    local p = self.player
    if p.dead or self.zone.isTown or p.act then return false end
    -- A town portal scroll opens the way at once. Without one the hero kneels through a long rite
    -- instead, so nobody is ever stranded but a scroll is the quick way out of a bad fight.
    local sc, dur = self.char.scrolls, 1.6
    if (sc.tp or 0) > 0 then
        sc.tp = sc.tp - 1
        self.dirty.hud = true
    else
        dur = ns.RECALL_RITE
        self:Log(ns.tr("차원문 두루마리가 없어 귀환 의식을 치릅니다.", "No portal scroll: performing the long rite of return."), 1, 0.7, 0.4)
    end
    p.intent, p.path = nil, nil
    p.act = { recall = true, t = 0, dur = dur, hitAt = dur }
    setAnim(p, "attack")
    self:Fx({ type = "loop", key = "portal_gold", follow = p, dur = dur, size = 2.6 })
    return true
end

function G:ActionTime(s)
    local st, p = self.player.st, self.player
    local base
    if s.kind == "buff" or s.kind == "curse" or s.kind == "aura" or s.kind == "minion" then base = 0.4
    elseif s.kind == "blink" then base = 0.15
    elseif s.kind == "meteor" or s.kind == "barrage" then base = 0.65
    elseif s.kind == "nova" or s.kind == "zone" or s.kind == "sentry" or s.kind == "wave" then base = 0.5
    elseif s.kind == "charge" or s.kind == "leap" then base = 0.4
    else base = st.weaponSpeed end
    local t = base / (1 + st.haste / 100)
    if p.chillUntil > self.time then t = t * 1.3 end
    return t
end

function G:SkillCooldown(s, rank)
    if not s.cd then return 0 end
    local st = self.player and self.player.st
    local k = st and (1 - st.cdr / 100) or 1
    if type(s.cd) == "function" then return s.cd(rank) * k end
    return s.cd * k
end

local CORPSE_REACH = 9          -- how far from the hero a corpse can be used
ns.CORPSE_REACH = CORPSE_REACH

function G:SkillReady(id)
    local p, s = self.player, SKILLS[id]
    local rank = self:SkillRank(id)
    if rank <= 0 then return false, "unlearned" end
    if (p.cds[id] or 0) > self.time then return false, "cd" end
    if p.mana < s.mana(rank) then return false, "mana" end
    if s.corpse and #self:Corpses(p.x, p.y, CORPSE_REACH) == 0 then return false, "corpse" end
    return true
end

-- Corpses (Diablo II's): the fallen lie where they fell for half a minute; some skills of the
-- dead raise or devour them. Shattered or blown-apart bodies leave none.
function G:Corpses(x, y, radius)
    local out = {}
    local list = self.zone and self.zone.monsters or {}
    for i = 1, #list do
        local m = list[i]
        if m.dead and not m.gibbed and not m.consumed and (m.deadT or 0) < 28 then
            local dx, dy = m.x - x, m.y - y
            local d2 = dx * dx + dy * dy
            if d2 <= radius * radius then out[#out + 1] = { m, d2 } end
        end
    end
    table.sort(out, function(a, b) return a[2] < b[2] end)
    for i = 1, #out do out[i] = out[i][1] end
    return out
end

-- Takes a corpse away (raised or devoured): it sinks out of sight.
function G:ConsumeCorpse(m)
    m.consumed = true
    m.deadT = 29.5
    self:Fx({ type = "burst", key = "void_burst", x = m.x, y = m.y, lift = 0.2, size = 1.8, color = { 0.6, 0.85, 0.7 } })
end

-- Distance at which the skill can be used on its target (nil = no range needed).
function G:SkillReach(s, target)
    if s.kind == "melee" then return (s.reach or 1.7) + (target and target.r or 0) end
    if s.kind == "proj" or s.kind == "chain" then return s.range or 9 end
    if s.kind == "charge" then return s.range or 8 end
    return nil
end

function G:BeginSkill(s, target, tx, ty)
    local p = self.player
    local ok, why = self:SkillReady(s.id)
    if not ok then return false, why end
    local rank = self:SkillRank(s.id)
    p.mana = p.mana - s.mana(rank)
    local cd = self:SkillCooldown(s, rank)
    if cd > 0 then p.cds[s.id] = self.time + cd end
    local dur = self:ActionTime(s)
    p.act = { skill = s, rank = rank, t = 0, dur = dur, hitAt = dur * 0.45, target = target, tx = tx, ty = ty }
    faceTo(p, tx, ty)
    if s.kind == "charge" then
        p.act.sx, p.act.sy = p.x, p.y
        local dx, dy = tx - p.x, ty - p.y
        local d = sqrt(dx * dx + dy * dy)
        local stop = max(0, d - 1.1)
        p.act.ex, p.act.ey = p.x + dx / max(d, 0.001) * stop, p.y + dy / max(d, 0.001) * stop
        p.act.hitAt = dur * 0.6
    end
    setAnim(p, "attack")
    p.animT = 0
    self.dirty.hud = true
    self:Sound(ns.SkillSound(s))
    self:Voice(s, cd)
    return true
end

local STAMINA_DRAIN, STAMINA_REGEN = 3, 5      -- a second, running in the wilds / at rest
-- A walk's pace, of a run's: as fast as the walk's own steps go naturally (some 2.8 a second, played a
-- half again as fast as made). At 0.55 its feet had to go nearly as fast as a run's, a scurry.
G.WALK_PACE = 0.45

local function followPath(self, p, dt)
    local path = p.path
    if not path then return true end
    local step = p.st.moveSpeed * dt
    if p.chillUntil > self.time then step = step * 0.65 end
    -- Running spends stamina (not in town); with none left the hero walks until a quarter is back.
    -- The player may also choose to walk (Diablo II's run/walk button), but the auto-hunt runs.
    local walk = self.char.walk and not (ns.Bot and ns.Bot.enabled)
    if walk then step = step * G.WALK_PACE end
    if not self.zone.isTown then
        p.ranAt = self.time
        if p.walking or walk then
            if not walk then step = step * G.WALK_PACE end
            p.stamina = min(p.st.maxStamina, p.stamina + STAMINA_REGEN * 0.4 * dt)
            if p.walking and p.stamina >= p.st.maxStamina * 0.25 then p.walking = nil end
        else
            p.stamina = p.stamina - STAMINA_DRAIN * dt
            if p.stamina <= 0 then
                p.stamina, p.walking = 0, true
                self.dirty.hud = true
            end
        end
    end
    while p.pathI <= #path do
        local wp = path[p.pathI]
        local arrived, blocked, rest = self:MoveEntity(p, wp.x, wp.y, step)
        if blocked then
            p.path = nil
            return true
        end
        if not arrived then
            setAnim(p, "run")
            return false
        end
        p.pathI = p.pathI + 1
        -- (on along the next leg by what was left of the step: halved, the hero checked its pace
        -- at every turn of the way, a hitch the eye catches in the feet)
        step = rest or 0
        if step <= 0 and p.pathI <= #path then
            setAnim(p, "run")
            return false
        end
    end
    p.path = nil
    return true
end

-- Walks toward a point, repathing when the goal moves.
local function approach(self, p, x, y, dt)
    local need = not p.path
    if not need then
        local gx, gy = p.pathGoalX - x, p.pathGoalY - y
        if gx * gx + gy * gy > 1.0 and self.time - p.pathT > 0.25 then need = true end
    end
    if need then
        if not self:PathTo(x, y) then return false end
    end
    followPath(self, p, dt)
    return true
end

function G:UpdatePlayer(dt)
    -- Stamina comes back while the hero stands, fights or is in town.
    do
        local pl = self.player
        if pl.st and pl.stamina and self.time - (pl.ranAt or -1) > 0.15 then
            pl.stamina = min(pl.st.maxStamina, pl.stamina + STAMINA_REGEN * dt * (self.zone.isTown and 4 or 1))
            if pl.walking and pl.stamina >= pl.st.maxStamina * 0.25 then pl.walking = nil end
        end
    end
    local p, char = self.player, self.char
    if p.dead then return end
    -- Gold is taken in passing (as Diablo II: Resurrected offers), once it has landed: a pile walked
    -- through, not each one stopped for and clicked.
    do
        local drops = self.zone.drops
        for i = #drops, 1, -1 do
            local d = drops[i]
            if d and d.gold and not d.taken and self.time - (d.t or 0) > 0.6 then
                local dx, dy = d.x - p.x, d.y - p.y
                if dx * dx + dy * dy <= 1.1 * 1.1 then self:Pickup(d) end
            end
        end
    end
    local st = p.st
    p.life = min(st.maxLife, p.life + st.lifeRegen * dt)
    p.mana = min(st.maxMana, p.mana + st.manaRegen * dt)
    if p.hitFlash > 0 then p.hitFlash = p.hitFlash - dt end
    p.animT = p.animT + dt

    -- Expiring buffs.
    local changed = false
    for id, b in pairs(p.buffs) do
        if b.untilT <= self.time then p.buffs[id] = nil; changed = true end
    end
    if changed then self:Recalc() end

    -- Poison.
    if p.poison then
        if p.poison.untilT <= self.time then
            p.poison = nil
        else
            p.life = p.life - p.poison.dps * dt
            if p.life <= 0 then self:PlayerDie(); return end
        end
    end

    if p.stunUntil > self.time then
        setAnim(p, "stance")
        return
    end

    local act = p.act
    if act then
        act.t = act.t + dt
        if act.recall then
            if act.t >= act.dur then
                p.act = nil
                self:EnterTown(self.zone.act, true)
            end
            return
        end
        if act.sx and act.t <= act.hitAt then
            local k = min(1, act.t / act.hitAt)
            local nx, ny = act.sx + (act.ex - act.sx) * k, act.sy + (act.ey - act.sy) * k
            if self.zone.map:canFit(nx, ny, 0.25) then p.x, p.y = nx, ny end
        end
        if not act.fired and act.t >= act.hitAt then
            act.fired = true
            self:FireSkill(act)
        end
        if act.t >= act.dur then
            p.act = nil
            setAnim(p, "stance")
        end
        return
    end

    local it = p.intent
    if not it then
        setAnim(p, "stance")
        return
    end
    if it.kind == "move" then
        if followPath(self, p, dt) then
            p.intent = nil
            setAnim(p, "stance")
        end
    elseif it.kind == "skill" then
        local s = SKILLS[it.skill]
        local tgt = it.target
        if tgt and tgt.dead then
            p.intent = nil
            setAnim(p, "stance")
            return
        end
        local tx, ty = it.x, it.y
        if tgt then tx, ty = tgt.x, tgt.y end
        if not tx then tx, ty = p.x + p.fx, p.y + p.fy end
        local reach = self:SkillReach(s, tgt)
        local dx, dy = tx - p.x, ty - p.y
        local d = sqrt(dx * dx + dy * dy)
        local inRange = true
        if reach and tgt then
            inRange = d <= reach
            if inRange and s.kind ~= "melee" then
                inRange = self.zone.map:los(p.x, p.y, tx, ty)
            end
        end
        if not inRange then
            if not approach(self, p, tx, ty, dt) then
                p.intent = nil
                it.failed = true
            end
            return
        end
        p.path = nil
        local ok, why = self:BeginSkill(s, tgt, tx, ty)
        if not ok then
            if why == "corpse" and (self.corpseWarnT or 0) < self.time then
                self.corpseWarnT = self.time + 3
                self:Log(ns.tr("가까이에 쓸 시체가 없습니다.", "There is no corpse near enough."), 0.8, 0.75, 0.6)
            end
            -- The old games had the hero say it; a dull knock and a line do the same, not every press.
            if why == "mana" and (self.manaWarnT or 0) < self.time then
                self.manaWarnT = self.time + 2.5
                self:Sound("deny")
                self:Log(ns.tr("마나가 부족합니다.", "Not enough mana."), 0.5, 0.62, 1)
            end
            if why == "mana" or why == "cd" or why == "corpse" then
                -- Fall back to the free basic attack so the fight keeps going.
                local basic = SKILLS[CLASSES[char.class].basic]
                if s.id ~= basic.id and tgt then
                    local breach = self:SkillReach(basic, tgt)
                    if d <= breach then
                        self:BeginSkill(basic, tgt, tx, ty)
                    else
                        approach(self, p, tx, ty, dt)
                        return
                    end
                end
            end
        end
        p.intent = nil
    elseif it.kind == "interact" then
        local o = it.obj
        local dx, dy = o.x - p.x, o.y - p.y
        if dx * dx + dy * dy <= 2.2 * 2.2 then
            p.intent, p.path = nil, nil
            setAnim(p, "stance")
            self:Interact(o)
        elseif not approach(self, p, o.x, o.y, dt) then
            p.intent = nil
        end
    elseif it.kind == "pickup" then
        local drop = it.drop
        if drop.taken then
            p.intent = nil
            return
        end
        local dx, dy = drop.x - p.x, drop.y - p.y
        if dx * dx + dy * dy <= 1.3 * 1.3 then
            p.intent, p.path = nil, nil
            setAnim(p, "stance")
            self:Pickup(drop)
        elseif not approach(self, p, drop.x, drop.y, dt) then
            p.intent = nil
            drop.unreachable = true
        end
    end
end

---------------------------------------------------------------------------
-- Damage
---------------------------------------------------------------------------
local ELEMS = { "fire", "cold", "light" }
local ARMOR_SLOTS = { "helm", "chest", "gloves", "boots", "belt" }

-- One point of wear on a worn item, if it wears at all. Warns when it is nearly worn out and
-- when it breaks; broken gear stops counting.
function G:Wear(slot)
    local it = self.char.equip[slot]
    if not it then return end
    local cur = Items.Dur(it)
    if not cur or cur <= 0 then return end
    it.dur = cur - 1
    if it.dur <= 0 then
        self:Log(Items.ColoredName(it) .. ns.tr("|cffff4040: 부서졌습니다. 마을의 대장장이에게 수리를 맡기세요.|r",
            "|cffff4040 has broken. Have the smith in town repair it.|r"))
        self:Sound("shatter")
        self:Recalc()
    elseif Items.Worn(it) and not it.warned then
        it.warned = true
        self:Log(Items.ColoredName(it) .. ns.tr("|cffffd040: 내구도가 얼마 남지 않았습니다.|r", "|cffffd040 is nearly worn out.|r"))
    end
    self.dirty.hud, self.dirty.inv = true, true
end

-- pkt: phys / fire / cold / light / poison amounts, attack (can miss, block, leech),
--      acc, crit, critMult, chill, stun, level, proc (no further procs), melee.
function G:Hit(src, tgt, pkt)
    if tgt.dead then return 0 end
    local p = self.player
    local toPlayer = (tgt == p)
    if pkt.attack then
        local acc = pkt.acc or 100
        local eva = toPlayer and p.st.eva or (tgt.eva or 0)
        local chance = acc / (acc + eva * 0.6)
        chance = max(toPlayer and 0.35 or 0.4, min(0.97, chance))
        if rng:next() > chance then
            -- (only the hero's own misses are written: a pack's misses at the hero rose over it as a
            -- heap of grey words, over the names of the pack, saying only that nothing happened)
            if not toPlayer then self:Text(tgt.x, tgt.y, ns.tr("빗나감", "Miss"), 0.7, 0.7, 0.7, false, 1) end
            return 0
        end
        if toPlayer and p.st.block > 0 and rng:next() * 100 < p.st.block then
            self:Text(tgt.x, tgt.y, ns.tr("방어", "Block"), 0.6, 0.8, 1, false, 1)
            self:Sound("block")
            -- (the shield thrown up before the blow: the view shows it, as Diablo II's block, the
            -- hero turned to the one who struck - unless in the midst of a blow or a spell of its own,
            -- which keeps its aim)
            tgt.blockAt = self.time
            if src and src.x and not p.act and p.anim ~= "run" then
                local dx, dy = src.x - p.x, src.y - p.y
                local d = math.sqrt(dx * dx + dy * dy)
                if d > 0.05 then p.fx, p.fy = dx / d, dy / d end
            end
            if rng:chance(ns.WEAR.shield) then self:Wear("offhand") end
            return 0
        end
        -- Wear: the weapon on a melee hit, a piece of armor when the hero is struck.
        if toPlayer then
            if rng:chance(ns.WEAR.armor) then self:Wear(ARMOR_SLOTS[rng:int(1, #ARMOR_SLOTS)]) end
        elseif src == p and pkt.melee and not pkt.proc and rng:chance(ns.WEAR.weapon) then
            self:Wear("weapon")
        end
    end
    local crit = pkt.crit and (rng:next() * 100 < pkt.crit) or false
    local mul = crit and (pkt.critMult or 1.75) or 1
    local total, top, topEl = 0, 0, "phys"
    if pkt.phys then
        local v = pkt.phys * mul
        if toPlayer then
            v = v * (1 - self:ArmorReduction(p.st.armor, pkt.level or 1))
        elseif tgt.physRes and not pkt.magic then
            v = v * (1 - tgt.physRes)
        end
        total = total + v
        top = v
    end
    for i = 1, 3 do
        local el = ELEMS[i]
        local v = pkt[el]
        if v then
            local res = toPlayer and p.st.res[el] or (tgt.res and tgt.res[el] or 0)
            -- A condemning aura strips the hero's resistances.
            if toPlayer and (p.doomUntil or 0) > self.time then res = res - 40 end
            if not toPlayer and res > 0 and src == p then res = max(0, res - p.st.pen) end
            v = v * mul * (1 - res / 100)
            total = total + v
            if v > top then top, topEl = v, el end
        end
    end
    if pkt.poison then
        local res = toPlayer and p.st.res.poison or (tgt.res and tgt.res.poison or 0)
        if toPlayer and (p.doomUntil or 0) > self.time then res = res - 40 end
        if not toPlayer and res > 0 and src == p then res = max(0, res - p.st.pen) end
        local dps = pkt.poison * (1 - res / 100) / (pkt.poisonDur or 3)
        if dps > 0 and (not tgt.poison or tgt.poison.dps <= dps or tgt.poison.untilT < self.time) then
            tgt.poison = { dps = dps, untilT = self.time + (pkt.poisonDur or 3) }
        end
        if total <= 0 then topEl = "poison" end
    end
    if toPlayer then
        -- A weakened attacker hits softer; some buffs cut everything taken.
        if src and (src.weakUntil or 0) > self.time then total = total * (1 - src.weak) end
        if p.st.dr > 0 then total = total * (1 - p.st.dr / 100) end
        -- A barrier takes the blow before the hero does.
        for _, b in pairs(p.buffs) do
            if b.shield and b.shield > 0 and total > 0 then
                local soak = min(b.shield, total)
                b.shield, total = b.shield - soak, total - soak
                self.dirty.hud = true
            end
        end
    else
        if (tgt.vulnUntil or 0) > self.time then total = total * (1 + tgt.vuln) end
        if src == p and total > 0 then
            local st = p.st
            if st.eliteDmg > 0 and (tgt.rarity or 0) >= 1 then total = total * (1 + st.eliteDmg / 100) end
            local slay = st.slay[tgt.kind or ""]
            if slay and slay > 0 then total = total * (1 + slay / 100) end
            if st.fullLifeDmg > 0 and tgt.life >= tgt.maxLife then total = total * (1 + st.fullLifeDmg / 100) end
            if st.lowLifeDmg > 0 and p.life <= st.maxLife * 0.5 then total = total * (1 + st.lowLifeDmg / 100) end
            -- Sunder: a share of what life the target has left, less against the mighty.
            if st.sunder > 0 and not pkt.proc and rng:next() * 100 < st.sunder then
                local share = (tgt.rarity == 3) and 0.03 or ((tgt.rarity or 0) >= 1) and 0.07 or 0.12
                total = total + tgt.life * share
                self:Text(tgt.x, tgt.y, ns.tr("분쇄", "Sunder"), 0.85, 0.8, 0.75, false, 1.6)
            end
        end
    end
    if pkt.bleed and not toPlayer then
        local dps = pkt.bleed / 4
        if not tgt.bleed or tgt.bleed.dps <= dps or tgt.bleed.untilT < self.time then
            tgt.bleed = { dps = dps, untilT = self.time + 4 }
        end
    end
    total = floor(total + 0.5)
    tgt.life = tgt.life - total

    if pkt.chill and pkt.chill > 0 then
        local dur = pkt.chill * ((tgt.rarity == 3) and 0.5 or 1)
        if toPlayer then dur = dur * (1 - max(0, p.st.res.cold) / 100) end
        tgt.chillUntil = max(tgt.chillUntil or 0, self.time + dur)
    end
    if pkt.stun and pkt.stun > 0 and tgt.rarity ~= 3 then
        tgt.stunUntil = max(tgt.stunUntil or 0, self.time + pkt.stun)
        tgt.act = nil
    end

    local heavy = false
    if toPlayer then
        p.hitFlash = 0.15
        -- A heavy blow staggers the hero for a moment (not again for a while).
        if total >= p.st.maxLife * 0.08 then
            heavy = true
            self:Shake(min(1, total / p.st.maxLife * 4))
            self.hurtFlash = min(1, total / p.st.maxLife * 5)
            self:HeroSound("grunt")
        end
        if total >= p.st.maxLife * 0.12 and (p.stagT or 0) <= self.time and not p.dead then
            p.stagT = self.time + 2
            p.stunUntil = max(p.stunUntil, self.time + 0.3 * 100 / (100 + p.st.recovery))
        end
        if pkt.melee and p.st.reflectPct > 0 and total > 0 and src and src ~= p and not src.dead then
            self:Hit(p, src, { phys = total * p.st.reflectPct / 100, proc = true })
        end
        if total > 0 then
            self:Text(p.x, p.y, "-" .. total, 1, 0.25, 0.2, false, 1.3)
            if total > p.st.maxLife * 0.06 and not heavy then self:HeroSound("hurt") end
        end
        if pkt.melee and p.st.thorns > 0 and src and src ~= p and not src.dead then
            self:Hit(p, src, { phys = p.st.thorns, proc = true })
        end
        if src and src.mods and src.mods.vampiric and total > 0 then
            src.life = min(src.maxLife, src.life + total * 2)
        end
        self.dirty.hud = true
        if p.life <= 0 then self:PlayerDie(src) end
    else
        tgt.hitFlash = 0.12
        if not tgt.awake then self:Wake(tgt) end
        if total > 0 and not pkt.proc and src then
            local dx, dy = tgt.x - src.x, tgt.y - src.y
            local share = total / max(1, tgt.maxLife)
            -- What is struck sounds like what it is made of; a crit lands with a crack of its own.
            if pkt.melee or share >= 0.06 or crit then
                self:Sound(ns.BONY[tgt.sprite] and "bone" or "flesh")
            end
            if crit then self:Sound("crit"); self:Shake(0.25); self:HitStop(0.035) end
            if share >= 0.03 or crit or pkt.melee then self:Spatter(tgt, dx, dy, 1.1 + min(1.4, share * 6)) end
            -- Blows knock the lesser ones back; heavy blows more. And it reels from the blow (Diablo
            -- II's hit recovery): it neither steps nor strikes until it has caught itself, a veteran
            -- or a champion sooner. A lesser blow only shows red on it: one that reeled from every
            -- scratch while it kept walking slid along the ground on the spot.
            if tgt.rarity ~= 3 and (pkt.melee or share >= 0.12 or pkt.knock) then
                -- (a swing it had begun is lost: it caught the blow instead; a burster once lit
                -- goes off all the same)
                if tgt.def.ai ~= "exploder" then
                    tgt.flinchUntil = self.time + ((tgt.rarity or 0) >= 1 and 0.2 or 0.28)
                    tgt.act = nil
                    setAnim(tgt, "stance")
                end
                local d = sqrt(dx * dx + dy * dy)
                if d > 0.01 then
                    local push = (pkt.knock or (pkt.melee and 2.2 or 0)) + min(4, share * 14)
                    if (tgt.rarity or 0) >= 1 then push = push * 0.5 end
                    tgt.kbx, tgt.kby, tgt.kbT = dx / d * push, dy / d * push, 0.16
                end
            end
            tgt.lastBlow = share
            if share >= 0.04 or crit or pkt.melee then tgt.flinchT = self.time + 0.3 end
        end
        if total > 0 then
            local c = ns.ELEMENT_COLORS[topEl]
            if crit then
                self:Text(tgt.x, tgt.y, total .. "!", 1, 0.9, 0.2, true, 1.2)
            else
                self:Text(tgt.x, tgt.y, tostring(total), c[1], c[2], c[3], false, 1.1)
            end
        end
        if src == p and total > 0 then
            local st = p.st
            if pkt.attack and st.leech > 0 then
                p.life = min(st.maxLife, p.life + total * st.leech / 100)
            end
            if pkt.attack and st.manaLeech > 0 then
                p.mana = min(st.maxMana, p.mana + total * st.manaLeech / 100)
            end
            -- A blow that takes a fifth of an ordinary monster's life (two fifths of a champion's)
            -- breaks its stride; some gear staggers on any melee hit.
            if tgt.rarity ~= 3 and not tgt.dead and (tgt.stagT or 0) <= self.time then
                local heavy = total >= tgt.maxLife * (((tgt.rarity or 0) >= 1) and 0.4 or 0.2)
                if heavy or (pkt.melee and not pkt.proc and st.stagger > 0 and rng:next() * 100 < st.stagger) then
                    tgt.stagT = self.time + 1.5
                    tgt.stunUntil = max(tgt.stunUntil or 0, self.time + 0.35)
                    tgt.act = nil
                end
            end
            if not pkt.proc then
                if st.lifeOnHit > 0 and pkt.attack then p.life = min(st.maxLife, p.life + st.lifeOnHit) end
                if st.chillOnHit > 0 then tgt.chillUntil = max(tgt.chillUntil or 0, self.time + st.chillOnHit) end
                -- Frozen solid: it cannot move or strike (bosses for half as long), and it shatters
                -- if it dies so.
                if st.freeze > 0 and not tgt.dead and rng:next() * 100 < st.freeze then
                    local dur = (tgt.rarity == 3) and 0.75 or 1.5
                    tgt.frozenUntil = max(tgt.frozenUntil or 0, self.time + dur)
                    tgt.stunUntil = max(tgt.stunUntil or 0, self.time + dur)
                    tgt.chillUntil = max(tgt.chillUntil or 0, self.time + dur + 2)
                    tgt.act = nil
                end
                if st.stunOnHit > 0 and tgt.rarity ~= 3 and rng:next() * 100 < st.stunOnHit then
                    tgt.stunUntil = max(tgt.stunUntil or 0, self.time + 1)
                    tgt.act = nil
                end
                if st.boltOnHit > 0 and rng:next() * 100 < st.boltOnHit then
                    self:Fx({ type = "burst", key = "strike", x = tgt.x, y = tgt.y, size = 4 })
                    self:Hit(p, tgt, { light = (st.dmgMin + st.dmgMax) * 0.5 * (1 + st.dmgPct / 100)
                        * (1 + (st.elemPct + st.lightPct) / 100), proc = true })
                end
                if st.goldOnHit > 0 and rng:next() * 100 < st.goldOnHit then
                    self:SpawnDrop(tgt.x, tgt.y, { gold = max(1, floor((2 + tgt.level * 0.8) * rng:range(0.6, 1.4))) })
                end
                if st.execute > 0 and (tgt.rarity or 0) == 0 and tgt.life > 0 and tgt.life <= tgt.maxLife * st.execute / 100 then
                    tgt.life = 0
                end
            end
            -- Blows landed at arm's length feed the next skill.
            if pkt.melee and not pkt.proc and p.st.manaOnHit > 0 then
                p.mana = min(p.st.maxMana, p.mana + p.st.manaOnHit)
            end
            if pkt.melee and tgt.thorns and tgt.thorns > 0 and not pkt.proc then
                self:Hit(tgt, p, { phys = tgt.thorns, level = tgt.level })
            end
            if not pkt.proc and p.st.novaOnHit > 0 and pkt.attack and rng:next() * 100 < p.st.novaOnHit then
                self:AreaHit(tgt.x, tgt.y, 2.6, { cold = (p.st.dmgMin + p.st.dmgMax) * 0.4, chill = 2, proc = true })
                self:Fx({ type = "burst", key = "cold_burst", x = tgt.x, y = tgt.y, size = 5.5 })
            end
            if tgt.mods and tgt.mods.shocking and not pkt.proc and rng:chance(0.25) and not tgt.dead then
                self:MonsterRing(tgt, 6, 0.35, "light")
            end
        end
        if tgt.life <= 0 then self:KillMonster(tgt, pkt) end
    end
    return total, crit
end

-- Player-side area damage around a point. Returns the number of monsters hit.
function G:AreaHit(x, y, radius, pkt, each)
    local n = 0
    local list = self.zone.monsters
    for i = 1, #list do
        local m = list[i]
        if not m.dead then
            local dx, dy = m.x - x, m.y - y
            local rr = radius + m.r
            if dx * dx + dy * dy <= rr * rr then
                n = n + 1
                self:Hit(self.player, m, each and each(m) or pkt)
            end
        end
    end
    return n
end

function G:PlayerDie(src)
    local p, char = self.player, self.char
    self.allies = {}
    if p.dead then return end
    p.dead = true
    p.life = 0
    p.act, p.intent, p.path = nil, nil, nil
    self:Sound("death")
    self:HeroSound("dying")
    p.deathT = self.time
    setAnim(p, "die")
    char.deaths = char.deaths + 1
    local lost = floor(char.gold * 0.05)
    char.gold = char.gold - lost
    if lost > 0 then
        self:Log(ns.tr("사망했습니다. 금화 ", "You died. Lost ") .. ns.comma(lost)
            .. ns.tr("개를 잃었습니다.", " gold."), 1, 0.3, 0.3)
    else
        self:Log(ns.tr("사망했습니다.", "You died."), 1, 0.3, 0.3)
    end
    -- Past the first difficulty death also costs experience: a share of what the level needs,
    -- never the level itself.
    local lostXp = 0
    if char.diff >= 2 then
        local share = (char.diff == 2) and 0.05 or 0.10
        if char.level >= ns.MAX_LEVEL then
            local lose = min(char.rankXp, floor(self:RankNeed() * share))
            char.rankXp = char.rankXp - lose
            lostXp = lose
        else
            local lose = min(char.xp, floor(ns.XpForLevel(char.level) * share))
            char.xp = char.xp - lose
            lostXp = lose
            if lose > 0 then
                self:Log(ns.tr("경험치 ", "Lost ") .. ns.comma(lose) .. ns.tr("을 잃었습니다.", " experience."), 1, 0.3, 0.3)
            end
        end
    end
    -- The corpse keeps what was lost, and everything the hero wore and carried in hand, as in
    -- Diablo II: the hero rises in town with nothing on and walks back to it to take it all again.
    -- A second death first leaves a new corpse: the gold and experience of the old one are gone for
    -- good, but its gear goes along to the new one. Nothing is left in a place that cannot be entered
    -- again (the Sealed Chamber, the hidden field): there the hero keeps the gear.
    if not char.hardcore and not self.zone.isTown and not self.zone.def.special then
        local old = char.corpse
        local items = {}
        for slot, it in pairs(char.equip) do items[#items + 1] = { slot, it, 1 } end
        for slot, it in pairs(char.equip2 or {}) do items[#items + 1] = { slot, it, 2 } end
        if old and old.items then
            for _, e in ipairs(old.items) do items[#items + 1] = e end
        end
        if old and ((old.gold or 0) > 0 or (old.xp or 0) > 0) then
            self:Log(ns.tr("앞서 남긴 시체의 금화와 경험치는 사라졌습니다. 장비는 새 시체로 옮겨졌습니다.",
                "The earlier corpse's gold and experience are gone for good; its gear went along to the new one."), 1, 0.45, 0.35)
        end
        if #items > 0 or lost > 0 or lostXp > 0 then
            char.equip, char.equip2 = {}, {}
            char.corpse = { zone = self.zone.id, x = p.x, y = p.y, diff = char.diff, gold = lost, xp = lostXp,
                items = (#items > 0) and items or nil }
            self:Log(ns.tr("시체가 ", "Your corpse lies in ") .. T(self.zone.name)
                .. ns.tr("에 남았습니다. 장비와 잃은 것이 모두 그곳에 있습니다.", ". Your gear and all you lost lie with it."), 1, 0.7, 0.45)
            self:Recalc()
        end
    end
    -- A hero sworn to one life does not come back.
    if char.hardcore then
        char.fallen = true
        self:Log(ns.tr("단 하나의 목숨을 건 영웅이 쓰러졌습니다. 이 영웅은 되살아나지 않습니다.",
            "A hero sworn to one life has fallen and will not rise again."), 1, 0.2, 0.2)
    end
    self.dirty.hud = true
    self.dirty.death = true
end

function G:Respawn()
    local p = self.player
    if not p.dead or self.char.fallen then return end
    p.dead = false
    self.away = nil
    self:EnterTown(self.char.act)
    self.dirty.death = true
end

---------------------------------------------------------------------------
-- Experience and loot
---------------------------------------------------------------------------
-- Experience needed for the next Ascension rank (earned after the level cap, without end).
function G:RankNeed(rank)
    return floor(ns.MonsterXp(ns.MAX_LEVEL) * (1500 + 150 * (rank or self.char.rank)))
end

function G:GainXp(n, raw)
    local char, p = self.char, self.player
    if p.st and not raw then n = n * (1 + p.st.xpPct / 100) end
    if char.level >= ns.MAX_LEVEL then
        char.rankXp = char.rankXp + floor(n)
        local need = self:RankNeed()
        while char.rankXp >= need do
            char.rankXp = char.rankXp - need
            char.rank = char.rank + 1
            char.statPts = char.statPts + ns.RANK_POINTS
            self:Log(ns.tr("초월 등급 ", "Ascension rank ") .. char.rank .. ns.tr(" 달성! 능력치 점수 +", " reached! Attribute points +")
                .. ns.RANK_POINTS, 0.75, 0.6, 1)
            self:Fx({ type = "burst", key = "gold_burst", x = p.x, y = p.y, lift = 0.5, size = 5, color = { 1, 0.8, 0.45 } })
            self:Fx({ type = "banner", text = ns.tr("초월 ", "Ascension ") .. char.rank })
            need = self:RankNeed()
            self.dirty.stats = true
        end
        self.dirty.hud = true
        return
    end
    char.xp = char.xp + floor(n)
    if not raw then self:MercXp(n) end
    local rose = false
    while char.level < ns.MAX_LEVEL and char.xp >= ns.XpForLevel(char.level) do
        char.xp = char.xp - ns.XpForLevel(char.level)
        char.level = char.level + 1
        char.statPts = char.statPts + 5
        char.skillPts = char.skillPts + 1
        self:Recalc()
        p.life, p.mana = p.st.maxLife, p.st.maxMana
        self:Log(ns.tr("레벨 ", "Level ") .. char.level .. ns.tr(" 달성!", " reached!"), 1, 0.85, 0.2)
        rose = true
    end
    -- One golden burst however many levels one kill gives: two or three at once, laid one over
    -- another, burned into a white glare that hid the hero.
    if rose then
        self:Sound("level")
        self:Fx({ type = "burst", key = "gold_burst", x = p.x, y = p.y, lift = 0.5, size = 5, color = { 1, 0.8, 0.45 } })
        self:Fx({ type = "banner", text = ns.tr("레벨 ", "Level ") .. char.level })
    end
    self.dirty.hud = true
end

function G:SpawnDrop(x, y, drop)
    local map = self.zone.map
    local dx, dy = x, y
    for _ = 1, 8 do
        local nx, ny = x + rng:range(-1.3, 1.3), y + rng:range(-1.3, 1.3)
        if map:canFit(nx, ny, 0.3) then dx, dy = nx, ny; break end
    end
    drop.x, drop.y = dx, dy
    drop.uid = self:NextUid()
    drop.t = self.time
    self.zone.drops[#self.zone.drops + 1] = drop
    if drop.item and drop.item.rarity >= 4 then
        self:Sound("prize")
        self:Fx({ type = "burst", key = "gold_burst", x = dx, y = dy, size = 3 })
    else
        self:DropSound(drop)
    end
    return drop
end

-- What a thing sounds like landing on the ground, as Diablo II has it: coins chink, mail clanks,
-- leather thumps, a ring rattles, glass knocks. A pile from one kill makes each sound once.
local DROP_SOUND = { weapon = "drop_metal", offhand = "drop_metal", helm = "drop_metal", chest = "drop_metal",
    gloves = "drop_cloth", belt = "drop_cloth", boots = "drop_cloth",
    ring = "drop_ring", amulet = "drop_ring", charm = "drop_ring", jewel = "drop_ring" }
function G:DropSound(drop)
    local key
    if drop.gold then key = "coins"
    elseif drop.potion then key = "drop_potion"
    elseif drop.stone then key = "gem"
    elseif drop.item then key = DROP_SOUND[Items.SlotOf(drop.item)] or "drop_cloth" end
    if not key then return end
    local heard = self.dropHeard
    if not heard or heard.t ~= self.time then heard = { t = self.time }; self.dropHeard = heard end
    if heard[key] then return end
    heard[key] = true
    -- (heard from where it falls: a hireling's kill across the field chinked as loud as one at the
    -- hero's feet)
    self:Sound(key, true, drop.x, drop.y)
end

-- Rolls a treasure class (Loot.lua) at x, y: tc.picks picks, each nothing, gold, potions, gear
-- or something good. fam: what this kind of creature carries; rar: the source's rank (for gold).
function G:RollTreasure(x, y, tc, ilvl, fam, picks, rar)
    local p, char = self.player, self.char
    fam = fam or ns.LOOT_DEFAULT
    rar = rar or 0
    local mf, tier = p.st.mf + self:Diff().mf, self:Tier()
    local nodrop = tc.nodrop
    if self.zone.blight then
        nodrop = nodrop / ns.BLIGHT_LOOT
        mf = mf + (ns.BLIGHT_LOOT - 1) * 100
    end
    local wGold, wEquip, wJunk, wGood = tc.gold * fam.gold, tc.equip * fam.item, tc.junk * fam.potion, tc.good * fam.stone
    local total = nodrop + wGold + wEquip + wJunk + wGood
    -- Gear: weapons and armor (rings and amulets come with the good things), by what it carries.
    local g = fam.group
    local equipGroup = { arms = g.arms or 1, armor = g.armor or 1, trinket = 0 }
    -- Of the good things, rings and amulets more often from those that carry trinkets.
    local jewelShare = 0.25 * max(0.5, min(1.5, (g.trinket or 1) / 3))
    for _ = 1, picks or tc.picks do
        local r = rng:next() * total - nodrop      -- below zero: nothing
        if r < 0 then
            r = nil
        elseif r < wGold then
            local amt = (3 + ilvl * 2.2) * rng:range(0.6, 1.4) * (1 + p.st.gf / 100) * (1 + rar * 2)
            self:SpawnDrop(x, y, { gold = max(1, floor(amt)) })
        elseif r < wGold + wEquip then
            self:SpawnDrop(x, y, { item = Items.Generate(rng, ilvl, { class = char.class, mf = mf, qb = tc.qb,
                tier = tier, group = equipGroup, drop = true }) })
        elseif r < wGold + wEquip + wJunk then
            -- Of the potions, one in ten or so is a rejuvenation, and a few of those full ones.
            if rng:chance(0.5) then
                local roll = rng:next()
                local kind = (roll < 0.02) and "full" or (roll < 0.11) and "rejuv" or (roll < 0.62) and "life" or "mana"
                self:SpawnDrop(x, y, { potion = kind })
            end
        elseif rng:chance(jewelShare) then
            self:SpawnDrop(x, y, { item = Items.Generate(rng, ilvl, { class = char.class, mf = mf, qb = tc.qb,
                tier = tier, base = rng:chance(0.65) and "ring" or "amulet", drop = true }) })
        elseif rng:chance(0.12) then
            -- A jewel, magic or rare by the usual quality rules.
            self:SpawnDrop(x, y, { item = Items.Generate(rng, ilvl, { base = "jewel", mf = mf, qb = tc.qb, drop = true }) })
        elseif rng:chance(0.2) then
            -- A charm: small most often, grand least.
            local total, pick = 0, nil
            for _, c in ipairs(ns.CHARM_BASES) do total = total + c[2] end
            local cr = rng:next() * total
            for _, c in ipairs(ns.CHARM_BASES) do
                cr = cr - c[2]
                if not pick and cr <= 0 then pick = c[1] end
            end
            self:SpawnDrop(x, y, { item = Items.Generate(rng, ilvl, { base = pick or "charm_s", drop = true }) })
        else
            -- An inscription stone; better ranks from stronger foes.
            local rank = 1
            local roll = rng:next()
            if tier >= 5 and rar == 3 and roll < 0.02 + tier * 0.002 then rank = 4
            elseif ilvl >= 60 and roll < 0.03 + tier * 0.005 then rank = 3
            elseif ilvl >= 30 and roll < 0.15 + tier * 0.01 then rank = 2 end
            self:SpawnDrop(x, y, { stone = { ns.STONE_ORDER[rng:int(1, #ns.STONE_ORDER)], rank } })
        end
    end
end

-- What a kill leaves, after Diablo II's treasure classes (see ns.DROP_TC). Act lords pick once
-- more on each harder difficulty.
function G:DropLoot(m)
    local rar = m.rarity or 0
    local tc = ns.DROP_TC[rar] or ns.DROP_TC[0]
    local fam = ns.LOOT[ns.LOOT_FAMILY[m.sprite] or ""] or ns.LOOT_DEFAULT
    local picks = tc.picks
    if rar == 3 then picks = picks + min(2, self.char.diff - 1) end
    self:RollTreasure(m.x, m.y, tc, m.level + (tc.ilvl or 0), fam, picks, rar)
end

function G:Pickup(drop)
    local char = self.char
    if drop.taken then return false end
    if drop.gold then
        char.gold = char.gold + drop.gold
        self:Text(drop.x, drop.y, "+" .. drop.gold, 1, 0.85, 0.2, false, 0.5)
        self:Sound("coins")
    elseif drop.potion then
        if char.potions[drop.potion] >= ns.MAX_POTIONS then return false end
        char.potions[drop.potion] = char.potions[drop.potion] + 1
        self:Sound("potion")
    elseif drop.stone then
        local key = drop.stone[1] .. drop.stone[2]
        char.stones[key] = (char.stones[key] or 0) + 1
        self:Text(drop.x, drop.y, ns.StoneName(drop.stone[1], drop.stone[2]), 0.8, 0.7, 1, false, 0.5)
        self:Sound("gem")
        self.dirty.inv, self.dirty.vendor = true, true
    elseif drop.item then
        if not self:CanCarry(drop.item) then
            if not self.fullWarned or self.time - self.fullWarned > 5 then
                self.fullWarned = self.time
                self:Log(ns.tr("가방이 가득 찼습니다.", "Your bags are full."), 1, 0.4, 0.4)
            end
            return false
        end
        char.inv[#char.inv + 1] = drop.item
        if drop.item.rarity >= 3 then
            self:Log(ns.tr("획득: ", "Looted: ") .. Items.ColoredName(drop.item))
        end
        self:Sound((drop.item.rarity >= 3) and "gem" or "pick")
        self.dirty.inv = true
    end
    drop.taken = true
    local drops = self.zone.drops
    for i = #drops, 1, -1 do
        if drops[i] == drop then table.remove(drops, i); break end
    end
    self.dirty.hud = true
    return true
end

function G:KillMonster(m, pkt)
    if m.dead then return end
    local p, char, zone = self.player, self.char, self.zone
    m.dead = true
    m.life = 0
    m.deadT = 0
    m.goreF = rng:int(0, 5)
    m.act = nil
    setAnim(m, "die")
    self:Sound((m.rarity == 3) and "boss" or (DIE_SOUND[m.sprite] or "die_beast"), false, m.x, m.y)
    zone.alive = zone.alive - 1
    char.kills = char.kills + 1
    if m.parent then m.parent.kids = max(0, (m.parent.kids or 1) - 1) end
    if not m.noReward then
        local xp = m.xp * self:Diff().xp
        local insight = p.buffs.shrine_insight
        if insight then xp = xp * (1 + insight.xp) end
        if zone.blight then xp = xp * ns.BLIGHT_XP end
        local over = char.level - m.level - 5
        if over > 0 then xp = xp * max(0.1, 1 - over * 0.15) end
        self:GainXp(xp)
        if not m.noLoot then self:DropLoot(m) end
        if p.st.lifeOnKill > 0 then p.life = min(p.st.maxLife, p.life + p.st.lifeOnKill) end
        if p.st.killHaste > 0 then
            local fresh = not p.buffs.gear_haste
            p.buffs.gear_haste = { untilT = self.time + 4, mods = { haste = p.st.killHaste } }
            if fresh then self:Recalc() end
        end
        if p.st.barrierOnKill > 0 then
            local old = p.buffs.gear_ward
            p.buffs.gear_ward = { untilT = self.time + 6, mods = {},
                shield = max(old and old.shield or 0, p.st.maxLife * p.st.barrierOnKill / 100) }
            self.dirty.hud = true
        end
        p.mana = min(p.st.maxMana, p.mana + p.st.manaOnKill)
        self:QuestEvent("kill", m)
    end
    -- A killing blow far past what was left may tear the body apart (now and then: as in Diablo II
    -- most of the slain lie where they fell, for the corpse-users and the look of a fought field,
    -- even once the hero far outclasses them); a champion's fall shakes the view.
    local blow = m.lastBlow or 0
    local over = (blow >= 0.45 or (pkt and pkt.crit and blow >= 0.25)) and rng:next() < 0.22 + min(0.2, blow * 0.05)
    local c = ns.GORE[m.sprite]
    -- A frozen body shatters into ice rather than falling (Diablo II).
    local frozen = (m.frozenUntil or 0) > self.time and m.rarity ~= 3
    if frozen then
        over = true
        c = { 0.75, 0.9, 1 }
    end
    if over and m.rarity ~= 3 then
        m.gibbed = true
        self:Sound((ns.BONY[m.sprite] or frozen) and "shatter" or "gib", false, m.x, m.y)
        for _ = 1, 3 do
            self:Fx({ type = "burst", key = "blood", x = m.x + rng:range(-0.5, 0.5), y = m.y + rng:range(-0.5, 0.5),
                lift = rng:range(0.2, 1.0), size = 2 + m.r * 2.5, color = c, dur = 0.6 })
        end
        self:Shake(0.35)
        self:HitStop(0.05)
    else
        self:Fx({ type = "burst", key = "blood", x = m.x, y = m.y, lift = 0.4, size = 1.6 + m.r * 2, color = c })
    end
    if (m.rarity or 0) >= 1 then self:Shake((m.rarity == 3) and 1.2 or 0.45); self:HitStop((m.rarity == 3) and 0.12 or 0.05) end
    -- The body is thrown back by the blow that ended it.
    if pkt and p and not m.gibbed then
        local dx, dy = m.x - p.x, m.y - p.y
        local d = sqrt(dx * dx + dy * dy)
        if d > 0.01 and m.rarity ~= 3 then m.kbx, m.kby, m.kbT = dx / d * 3.5, dy / d * 3.5, 0.2 end
    end
    if m.mods and m.mods.burning then
        zone.effects[#zone.effects + 1] = { kind = "blast", x = m.x, y = m.y, r = 2.2, t = 0.8, total = 0.8, side = 2,
            pkt = { fire = m.dmg * 1.5, level = m.level }, fxKey = "explosion", color = ns.ELEMENT_COLORS.fire }
    end
    if p.st.explodeOnKill > 0 and not (pkt and pkt.proc) then
        local dmg = m.maxLife * p.st.explodeOnKill / 100
        self:Fx({ type = "burst", key = "explosion", x = m.x, y = m.y, size = 5 })
        self:AreaHit(m.x, m.y, 2.3, { fire = dmg, proc = true })
    end
    if m.rarity == 3 then
        self:Log(T(m.name) .. ns.tr(" 처치!", " has been slain!"), 1, 0.6, 0.1)
        local words = ns.STORY and ns.STORY.bosses[m.def.id]
        if words and not m.noReward then
            self:Log(T(m.name) .. ': "' .. T(words.die) .. '"', 0.85, 0.75, 1)
            self:Fx({ type = "banner", text = T(m.name), sub = '"' .. T(words.die) .. '"' })
        else
            self:Fx({ type = "banner", text = T(m.name), sub = ns.tr("처치했습니다", "Slain") })
        end
        char.bossKills = (char.bossKills or 0) + 1
        -- An act lord may leave the Lightless Key (the last one always does, the first time on each
        -- difficulty).
        if not m.noReward and not zone.def.special then
            char.keyDrops = char.keyDrops or {}
            local first = m.def.id == ns.FINAL_BOSS and not char.keyDrops[char.diff]
            if first or rng:chance(0.12) then
                char.keyDrops[char.diff] = true
                self:SpawnDrop(m.x, m.y, { item = Items.LightKey(zone.level) })
            end
        end
        -- Beating the last boss on the highest Abyss tier reached opens the next one. There is no last tier.
        self:SealKill(m)
        if m.def.id == ns.FINAL_BOSS and char.diff > 3 and char.diff == char.maxDiff and not m.noReward and not zone.def.special then
            char.maxDiff = char.maxDiff + 1
            if char.maxDiff <= 3 then char.respec = (char.respec or 0) + 1 end
            self:Log(ns.tr("더 깊은 심연이 열렸습니다: ", "A deeper Abyss opens: ") .. T(ns.Difficulty(char.maxDiff).name), 0.75, 0.6, 1)
            self.dirty.quests = true
        end
    end
    self.dirty.target = true
end

---------------------------------------------------------------------------
-- Quests
---------------------------------------------------------------------------
function G:QuestState(id)
    return self:Quests()[id] or 0
end

function G:QuestProgress(id)
    local c = self.char
    if c.diff > 3 then return 0 end
    return c.qprog[c.diff][id] or 0
end

function G:QuestAvailable(id)
    local q, char = ns.QUESTS[id], self.char
    if self:QuestState(id) ~= 0 then return false end
    if q.act > self:MaxAct() then return false end
    if q.index > 1 then
        local prev = ns.ACTS[q.act].quests[q.index - 1]
        if self:QuestState(prev.id) ~= 3 then return false end
    end
    return true
end

-- The quest the character should be working on now (first unfinished one), or nil.
function G:CurrentQuest()
    for _, id in ipairs(ns.QUEST_ORDER) do
        local s = self:QuestState(id)
        if s ~= 3 then return ns.QUESTS[id], s end
    end
    return nil
end

function G:QuestAccept(id)
    local q = ns.QUESTS[id]
    if not self.zone.isTown or self.zone.act ~= q.act or not self:Near("npc_quest", 4) then return false end
    if not self:QuestAvailable(id) then return false end
    local char = self.char
    char.quests[char.diff][id] = 1
    char.qprog[char.diff][id] = 0
    self:Log(ns.tr("퀘스트 수락: ", "Quest accepted: ") .. T(q.name), 1, 0.85, 0.3)
    self.dirty.quests = true
    return true
end

function G:QuestEvent(kind, m)
    local char, zone = self.char, self.zone
    if zone.isTown or char.diff > 3 then return end
    local quests, prog = char.quests[char.diff], char.qprog[char.diff]
    for _, q in ipairs(ns.ACTS[zone.act].quests) do
        if quests[q.id] == 1 and q.zone == zone.id then
            local done = false
            if kind == "kill" then
                if q.type == "kill" then
                    prog[q.id] = (prog[q.id] or 0) + 1
                    done = prog[q.id] >= q.count
                elseif q.type == "named" then
                    done = (m.named == q.id)
                elseif q.type == "boss" then
                    done = (m.def.id == q.boss)
                end
            elseif kind == "fetch" and q.type == "fetch" then
                done = true
            end
            if done then
                quests[q.id] = 2
                self:Log(ns.tr("퀘스트 목표 달성: ", "Quest objective complete: ") .. T(q.name), 0.4, 1, 0.4)
                self:Fx({ type = "banner", text = T(q.name), sub = ns.tr("목표 달성 - 마을로 돌아가세요", "Objective complete - return to town") })
            end
            self.dirty.quests = true
        end
    end
end

function G:QuestTurnIn(id)
    local q, char, p = ns.QUESTS[id], self.char, self.player
    if not self.zone.isTown or self.zone.act ~= q.act or not self:Near("npc_quest", 4) then return false end
    if self:QuestState(id) ~= 2 then return false end
    char.quests[char.diff][id] = 3
    local rw = q.reward
    local zl = ns.ZoneLevel(ns.ZONES[q.zone], char.diff)
    local goldMul = ns.QUEST_GOLD_MUL[char.diff]
    self:GainXp(ns.XpForLevel(zl) * ns.QUEST_XP)
    self:Log(ns.tr("퀘스트 완료: ", "Quest complete: ") .. T(q.name), 0.4, 1, 0.4)
    self:Sound("quest")
    if rw.gold then
        char.gold = char.gold + rw.gold * goldMul
        self:Log("  + " .. ns.comma(rw.gold * goldMul) .. ns.tr(" 금화", " gold"), 1, 0.85, 0.3)
    end
    if rw.skill then
        char.skillPts = char.skillPts + rw.skill
        self:Log(ns.tr("  + 기술 점수 ", "  + Skill points ") .. rw.skill, 0.5, 0.8, 1)
    end
    if rw.stat then
        char.statPts = char.statPts + rw.stat
        self:Log(ns.tr("  + 능력치 점수 ", "  + Attribute points ") .. rw.stat, 0.5, 0.8, 1)
    end
    if rw.item then
        local item = Items.Generate(rng, zl + 2, { rarity = rw.item, class = char.class })
        if self:CanCarry(item) then
            char.inv[#char.inv + 1] = item
        else
            self:SpawnDrop(p.x, p.y, { item = item })
        end
        self:Log("  + " .. Items.ColoredName(item))
    end
    if q.index == #ns.ACTS[q.act].quests then
        -- The act's close, told once per hero.
        local epi = ns.STORY and ns.STORY.epilogues and ns.STORY.epilogues[q.act]
        if epi and not char.seen["epi" .. q.act] then
            char.seen["epi" .. q.act] = true
            self:Story(epi.title, epi)
        end
        if q.act < #ns.ACTS then
            if char.maxAct[char.diff] < q.act + 1 then
                char.maxAct[char.diff] = q.act + 1
                char.ways[char.diff][ns.ACTS[q.act + 1].zones[1].id] = true
                self:Log(T(ns.ACTS[q.act + 1].name) .. ns.tr(" 개방! 차원문으로 이동하세요.", " unlocked! Use the Waygate."), 1, 0.7, 0.2)
            end
        elseif char.diff == char.maxDiff then
            -- The campaign's end opens the next difficulty; after the third comes the endless Abyss.
            char.maxDiff = char.maxDiff + 1
            if char.maxDiff <= 3 then char.respec = (char.respec or 0) + 1 end
            self:Log(ns.tr("새 난이도 개방: ", "New difficulty unlocked: ") .. T(ns.Difficulty(char.maxDiff).name), 1, 0.5, 0.1)
            if char.maxDiff == 4 then
                self:Log(ns.tr("심연은 끝이 없습니다. 마지막 우두머리를 쓰러뜨릴 때마다 다음 단계가 열립니다.",
                    "The Abyss has no bottom. Each time the last boss falls, the next tier opens."), 0.75, 0.6, 1)
            end
        end
        -- The campaign's end on this difficulty.
        if q.act == #ns.ACTS and ns.STORY and ns.STORY.endings[char.diff] and not char.seen["end" .. char.diff] then
            char.seen["end" .. char.diff] = true
            self:Story({ "새벽", "Dawn" }, ns.STORY.endings[char.diff])
        end
    end
    self.dirty.quests, self.dirty.inv, self.dirty.stats = true, true, true
    return true
end

---------------------------------------------------------------------------
-- Inventory, equipment and trade
---------------------------------------------------------------------------
function G:Equip(index, ringSlot)
    local char = self.char
    local item = char.inv[index]
    if not item then return false end
    local b = ns.BASES[item.base]
    if b.charm then
        self:Log(ns.tr("부적은 입지 않고 가방에 지니고만 있으면 됩니다.", "Charms are not worn: they work from the bags."), 0.9, 0.8, 0.5)
        return false
    end
    if b.jewel then
        self:Log(ns.tr("주얼은 도가니에서 장비의 빈 소켓에 끼웁니다.", "Jewels are set into a free socket at the crucible."), 0.9, 0.8, 0.5)
        return false
    end
    if item.unid then
        self:Log(ns.tr("감정하지 않은 장비는 착용할 수 없습니다.", "Unidentified gear cannot be worn."), 1, 0.4, 0.4)
        return false
    end
    if not Items.Usable(item, char.class) then
        self:Log(ns.tr("이 직업은 사용할 수 없는 장비입니다.", "Your class cannot use that."), 1, 0.4, 0.4)
        return false
    end
    if char.level < Items.ReqLevel(item) then
        self:Log(ns.tr("레벨이 모자랍니다: ", "Your level is too low: ") .. Items.ReqLevel(item), 1, 0.4, 0.4)
        return false
    end
    if not self:MeetsReq(item) then
        local m, a = Items.StatReq(item)
        self:Log(ns.tr("힘이나 민첩이 모자랍니다: 힘 ", "Not enough might or agility: Might ") .. m
            .. ns.tr(", 민첩 ", ", Agility ") .. a, 1, 0.4, 0.4)
        return false
    end
    local slot = b.slot
    if slot == "ring" then
        slot = ringSlot or ((not char.equip.ring1) and "ring1" or ((not char.equip.ring2) and "ring2" or "ring1"))
    end
    local out = {}
    if char.equip[slot] then out[#out + 1] = char.equip[slot] end
    if slot == "weapon" and b.twoHand and char.equip.offhand then
        out[#out + 1] = char.equip.offhand
    end
    if slot == "offhand" then
        local w = char.equip.weapon
        if w and ns.BASES[w.base].twoHand then
            self:Log(ns.tr("양손 무기와 함께 쓸 수 없습니다.", "Cannot be used with a two-handed weapon."), 1, 0.4, 0.4)
            return false
        end
    end
    if not self:CanCarry(out, index) then
        self:Log(ns.tr("가방에 공간이 부족합니다.", "Not enough bag space."), 1, 0.4, 0.4)
        return false
    end
    table.remove(char.inv, index)
    if slot == "weapon" and b.twoHand then char.equip.offhand = nil end
    char.equip[slot] = item
    for _, o in ipairs(out) do char.inv[#char.inv + 1] = o end
    self:Recalc()
    self:Sound("equip")
    self.dirty.inv = true
    return true
end

-- Room in the bags: would these things (besides what is there, less the one at `without`) fit?
function G:CanCarry(add, without)
    local list = {}
    for i, it in ipairs(self.char.inv) do
        if i ~= without then list[#list + 1] = it end
    end
    if add then
        if add.base then list[#list + 1] = add else for _, it in ipairs(add) do list[#list + 1] = it end end
    end
    if #list > ns.INV_SIZE then return false end
    return Items.BagLayout(list) ~= nil
end

-- The bags are as good as full: no room left for a body armor.
function G:BagsFull()
    return not self:CanCarry({ base = "chest" })
end

-- Free cells in the bags.
function G:BagFree()
    local n = ns.BAG_W * ns.BAG_H
    for _, it in ipairs(self.char.inv) do
        local w, h = Items.Size(it)
        n = n - w * h
    end
    return n
end

function G:Unequip(slot)
    local char = self.char
    local item = char.equip[slot]
    if not item or not self:CanCarry(item) then return false end
    char.equip[slot] = nil
    char.inv[#char.inv + 1] = item
    self:Recalc()
    self.dirty.inv = true
    return true
end

-- Weapon sets (Diablo II's I and II): the weapon and off-hand worn are put away and the other pair
-- taken up. X swaps; not while acting, and not twice within half a second.
function G:SwapWeapons()
    local char, p = self.char, self.player
    if p.dead or p.act or (self.swapT or 0) > self.time then return false end
    self.swapT = self.time + 0.5
    local e, o = char.equip, char.equip2
    e.weapon, o.weapon = o.weapon, e.weapon
    e.offhand, o.offhand = o.offhand, e.offhand
    char.weaponSet = (char.weaponSet == 2) and 1 or 2
    self:Recalc()
    self:Sound("pick")
    self.dirty.inv, self.dirty.hud, self.dirty.stats = true, true, true
    return true
end

function G:DropItem(index)
    local char, p = self.char, self.player
    local item = char.inv[index]
    if not item then return false end
    table.remove(char.inv, index)
    self:SpawnDrop(p.x, p.y, { item = item, dropped = true })
    self.dirty.inv = true
    return true
end

function G:SellItem(index)
    local char = self.char
    local item = char.inv[index]
    if not item or not self.zone.isTown or not self:Near("npc_vendor", 4) then return false end
    table.remove(char.inv, index)
    char.gold = char.gold + Items.SellPrice(item)
    self:Sound("trade")
    self.dirty.inv, self.dirty.hud = true, true
    return true
end

-- Gold to mend everything worn and carried that can be mended.
function G:RepairAllCost()
    local char, total = self.char, 0
    for _, it in pairs(char.equip) do total = total + Items.RepairCost(it) end
    for _, it in ipairs(char.inv) do total = total + Items.RepairCost(it) end
    return total
end

-- Mends every worn and carried item at the merchant (not ethereal gear). Returns the gold paid.
function G:RepairAll()
    local char = self.char
    if not self.zone.isTown or not self:Near("npc_smith", 4) then return 0 end
    local cost = self:RepairAllCost()
    if cost <= 0 then return 0 end
    if char.gold < cost then
        self:Log(ns.tr("수리할 금화가 부족합니다.", "Not enough gold for repairs."), 1, 0.4, 0.4)
        return 0
    end
    char.gold = char.gold - cost
    char.goldSpent = (char.goldSpent or 0) + cost
    local function mend(it)
        if Items.RepairCost(it) > 0 then it.dur, it.warned = nil, nil end
    end
    for _, it in pairs(char.equip) do mend(it) end
    for _, it in ipairs(char.inv) do mend(it) end
    self:Recalc()
    self:Sound("anvil")
    self.dirty.inv, self.dirty.hud, self.dirty.vendor = true, true, true
    return cost
end

function G:PotionPrice()
    return 12 + self.char.level * 5
end

function G:BuyPotion(kind, count)
    local char = self.char
    if not self.zone.isTown or not self:Near("npc_vendor", 4) then return 0 end
    local price, n = self:PotionPrice(), 0
    for _ = 1, count or 1 do
        if char.gold < price or char.potions[kind] >= ns.MAX_POTIONS then break end
        char.gold = char.gold - price
        char.potions[kind] = char.potions[kind] + 1
        n = n + 1
    end
    if n > 0 then self.dirty.hud = true end
    return n
end

function G:BuyItem(index)
    local char = self.char
    local item = self.vendor and self.vendor.items[index]
    if not item or not self.zone.isTown or not self:Near("npc_vendor", 4) then return false end
    local price = Items.Value(item)
    if char.gold < price then
        self:Log(ns.tr("금화가 부족합니다.", "Not enough gold."), 1, 0.4, 0.4)
        return false
    end
    if not self:CanCarry(item) then
        self:Log(ns.tr("가방이 가득 찼습니다.", "Your bags are full."), 1, 0.4, 0.4)
        return false
    end
    char.gold = char.gold - price
    table.remove(self.vendor.items, index)
    char.inv[#char.inv + 1] = item
    self:Sound("trade")
    self.dirty.inv, self.dirty.vendor, self.dirty.hud = true, true, true
    return true
end

-- Item level the vendor deals in: the character's level, or the Abyss tier's if that is higher.
function G:ShopLevel()
    local D = self:Diff()
    return max(self.char.level, D.tier and D.base or 0)
end

-- Enhancement: +1 to an item for gold. where = "equip" (key = slot) or "inv" (key = index).
function G:EnhanceItem(where, key)
    if where == "equip" then return self.char.equip[key] end
    return self.char.inv[key]
end

function G:Enhance(where, key)
    local char, p = self.char, self.player
    local item = self:EnhanceItem(where, key)
    if not item or not self.zone.isTown or not self:Near("npc_smith", 4) then return false end
    local cost = Items.EnhanceCost(item)
    if char.gold < cost then
        self:Log(ns.tr("금화가 부족합니다.", "Not enough gold."), 1, 0.4, 0.4)
        return false
    end
    char.gold = char.gold - cost
    item.plus = (item.plus or 0) + 1
    Items.Invalidate(item)
    char.goldSpent = (char.goldSpent or 0) + cost
    if where == "equip" then self:Recalc() end
    self:Sound("anvil")
    self:Fx({ type = "burst", key = "sparkle", x = p.x, y = p.y, lift = 0.6, size = 2 })
    self.dirty.inv, self.dirty.hud, self.dirty.vendor = true, true, true
    return true
end

-- Gambling: pay for an unidentified item of a chosen type. Returns the item.
-- What a hireling asks: more as the hero grows.
function G:HireCost()
    local l = self.char.level
    return 150 + 40 * l + l * l
end

-- Makes sure the hireling on the hero's payroll is at their side (after a death, a new place...).
function G:EnsureHire()
    local def = self.char.hire and ns.HIRE_BY_ID[self.char.hire]
    if not def or self.player.dead then return end
    local mc = self:Merc()
    if mc and mc.dead then return end
    for _, a in ipairs(self.allies) do
        if a.hire then return end
    end
    local p = self.player
    -- At the hero's side, not inside the hero (it stood in the same spot, the two bodies one through
    -- the other, until the hero walked off).
    local x, y = p.x, p.y
    local map = self.zone and self.zone.map
    if map then
        for k = 0, 7 do
            local ang = (0.75 + k * 0.25) * math.pi
            local nx, ny = p.x + math.cos(ang) * 1.3, p.y + math.sin(ang) * 1.3
            if map:canFit(nx, ny, 0.3) then x, y = nx, ny; break end
        end
    end
    self.allies[#self.allies + 1] = {
        kind = "ally", hire = true, uid = self:NextUid(), x = x, y = y, r = 0.3, skill = def, rank = 1,
        sprite = def.sprite, tint = def.tint, alpha = 1, scale = def.scale or 1,
        face = p.face, fx = 0, fy = 1, anim = "stance", animT = 0, next = 0.5,
    }
    if def.aura then self:Recalc() end
end

---------------------------------------------------------------------------
-- The hireling as a mercenary (see ns.HIRELINGS).
---------------------------------------------------------------------------
function G:Merc()
    local c = self.char
    return c and c.hire and c.merc or nil
end

-- The hireling standing in the world, if any.
function G:MercAlly()
    for _, a in ipairs(self.allies or {}) do
        if a.hire then return a end
    end
    return nil
end

local function mercXpNeed(l) return floor(ns.XpForLevel(l) * 0.6) end

-- Which of the hireling's slots an item would go into (nil if it cannot use it).
function G:MercSlotFor(item)
    local def = ns.HIRE_BY_ID[self.char.hire or ""]
    if not def or not item or item.unid then return nil end
    local b = ns.BASES[item.base]
    if b.slot == "weapon" then return def.weapons[item.base] and "weapon" or nil end
    if b.slot == "helm" or b.slot == "chest" then return b.slot end
    return nil
end

-- The hireling's own numbers: its level and what it wears (an item above its level does nothing).
function G:MercStats(equip)
    local mc = self:Merc()
    local def = mc and ns.HIRE_BY_ID[self.char.hire]
    if not def then return nil end
    if not equip and self.mercSt then return self.mercSt end
    local L = mc.level
    local a = {}
    for _, slot in ipairs(ns.MERC_SLOTS) do
        local it = (equip or mc.equip)[slot]
        if it and L >= Items.ReqLevel(it) then
            for k, v in pairs(Items.Stats(it)) do
                if type(v) == "number" then a[k] = (a[k] or 0) + v end
            end
        end
    end
    local st = { level = L }
    st.maxLife = floor((50 + 14 * L + 0.25 * L * L) * def.life * (1 + (a.lifePct or 0) / 100) + (a.life or 0) + (a.vigor or 0) * 2)
    st.armor = floor(((a.armor or 0) + 4 * L) * (1 + (a.armorPct or 0) / 100))
    local all = (def.res or 0) + (a.resAll or 0)
    st.res = { fire = min(75, all + (a.resFire or 0)), cold = min(75, all + (a.resCold or 0)),
               light = min(75, all + (a.resLight or 0)), poison = min(75, all + (a.resPoison or 0)) }
    local bare = ns.WeaponDamage(L) * 0.55
    local flat = a.flatDmg or 0
    st.dmgMin, st.dmgMax = (a.wMin or bare * 0.75) + flat, (a.wMax or bare * 1.25) + flat
    st.dmgPct = a.dmgPct or 0
    st.rate = def.rate * (a.wSpeed or 1) / (1 + min(75, a.haste or 0) / 100)
    st.adds = { fire = a.addFire or 0, cold = a.addCold or 0, light = a.addLight or 0, poison = a.addPoison or 0 }
    st.leech = min(15, a.leech or 0)
    st.lifeRegen = a.lifeRegen or 0
    st.acc = 60 + 12 * L + (a.acc or 0)
    st.crit = 5 + (a.crit or 0)
    if not equip then self.mercSt = st end
    return st
end

-- One number to compare the hireling's gear by: damage per second times the root of what it can take.
function G:MercPower(st)
    st = st or self:MercStats()
    if not st then return 0 end
    local adds = st.adds.fire + st.adds.cold + st.adds.light + st.adds.poison * 0.5
    local dps = ((st.dmgMin + st.dmgMax) / 2 * (1 + st.dmgPct / 100) + adds) / st.rate
    local res = (st.res.fire + st.res.cold + st.res.light + st.res.poison) / 4
    local ehp = st.maxLife * (1 + st.armor / (st.armor + 60 + 25 * st.level)) / (1 - res / 150)
    return dps * sqrt(ehp)
end

-- A blow the hireling deals.
function G:MercPacket(def)
    local mc = self:Merc()
    local st = self:MercStats()
    local base = rng:range(st.dmgMin, st.dmgMax) * def.power * (1 + st.dmgPct / 100)
    local pkt = { acc = st.acc, crit = st.crit, critMult = 1.75, level = mc.level }
    local el = def.element or "phys"
    pkt[el] = (pkt[el] or 0) + base
    for k, v in pairs(st.adds) do
        if v > 0 then pkt[k] = (pkt[k] or 0) + v end
    end
    if def.chill then pkt.chill = def.chill end
    return pkt
end

-- A blow that reaches the hireling: its armor and resistances take their share, and it may fall.
function G:HitMerc(src, pkt)
    local mc, a = self:Merc(), self:MercAlly()
    if not mc or mc.dead or not a then return 0 end
    local st = self:MercStats()
    -- As the hero would: some blows miss.
    if pkt.attack and rng:chance(0.2) then return 0 end
    local total = 0
    if pkt.phys then total = total + pkt.phys * (1 - self:ArmorReduction(st.armor, pkt.level or 1)) end
    for _, el in ipairs({ "fire", "cold", "light" }) do
        if pkt[el] then total = total + pkt[el] * (1 - st.res[el] / 100) end
    end
    if pkt.poison then total = total + pkt.poison * 0.6 * (1 - st.res.poison / 100) end
    mc.life = min(st.maxLife, mc.life or st.maxLife) - total
    a.hitFlash = 0.15
    if mc.life <= 0 then
        mc.life, mc.dead = 0, true
        for i = #self.allies, 1, -1 do
            if self.allies[i].hire then table.remove(self.allies, i) end
        end
        self:Recalc()       -- (its aura goes with it)
        self:Fx({ type = "burst", key = "blood", x = a.x, y = a.y, lift = 0.5, size = 2.2 })
        self:Sound("die_beast")
        self:Log(T(ns.HIRE_BY_ID[self.char.hire].name) .. ns.tr("이(가) 쓰러졌습니다. 마을의 용병 대장이 되살려 줍니다.",
            " has fallen. The captain in town can bring them back."), 1, 0.45, 0.35)
    end
    self.dirty.hud = true
    return total
end

-- The hireling learns from the hero's kills (but never outgrows the hero).
function G:MercXp(n)
    local mc = self:Merc()
    if not mc or mc.dead then return end
    mc.xp = (mc.xp or 0) + floor(n * 0.6)
    while mc.level < self.char.level and mc.xp >= mercXpNeed(mc.level) do
        mc.xp = mc.xp - mercXpNeed(mc.level)
        mc.level = mc.level + 1
        self.mercSt = nil
        mc.life = self:MercStats().maxLife
        self:Log(T(ns.HIRE_BY_ID[self.char.hire].name) .. ns.tr(" 레벨 ", " reached level ") .. mc.level, 0.6, 0.9, 1)
    end
    if mc.level >= self.char.level then mc.xp = min(mc.xp, mercXpNeed(mc.level) - 1) end
end
G.MercXpNeed = function(_, l) return mercXpNeed(l) end

-- Puts a carried item on the hireling (what it wore goes to the bags).
function G:MercEquip(index)
    local char, mc = self.char, self:Merc()
    local item = char.inv[index]
    local slot = item and self:MercSlotFor(item)
    if not mc or not slot then return false end
    if mc.level < Items.ReqLevel(item) then
        self:Log(ns.tr("용병의 레벨이 모자랍니다: ", "The hireling's level is too low: ") .. Items.ReqLevel(item), 1, 0.4, 0.4)
        return false
    end
    local old = mc.equip[slot]
    if old and not self:CanCarry(old, index) then
        self:Log(ns.tr("가방에 공간이 부족합니다.", "Not enough bag space."), 1, 0.4, 0.4)
        return false
    end
    table.remove(char.inv, index)
    mc.equip[slot] = item
    if old then char.inv[#char.inv + 1] = old end
    self.mercSt = nil
    self:Sound("pick")
    self.dirty.inv, self.dirty.hud = true, true
    return true
end

function G:MercUnequip(slot)
    local char, mc = self.char, self:Merc()
    if not mc or not mc.equip[slot] or not self:CanCarry(mc.equip[slot]) then return false end
    char.inv[#char.inv + 1] = mc.equip[slot]
    mc.equip[slot] = nil
    self.mercSt = nil
    self.dirty.inv, self.dirty.hud = true, true
    return true
end

-- Bringing a fallen hireling back, at the captain.
function G:ReviveCost()
    return floor(self:HireCost() * 0.6)
end

function G:ReviveMerc()
    local char, mc = self.char, self:Merc()
    if not mc or not mc.dead or not self.zone.isTown or not self:Near("npc_captain", 4) then return false end
    local cost = self:ReviveCost()
    if char.gold < cost then
        self:Log(ns.tr("금화가 부족합니다.", "Not enough gold."), 1, 0.4, 0.4)
        return false
    end
    char.gold = char.gold - cost
    char.goldSpent = (char.goldSpent or 0) + cost
    mc.dead = false
    self.mercSt = nil
    mc.life = self:MercStats().maxLife
    self:EnsureHire()
    self:Sound("buff")
    self:Log(T(ns.HIRE_BY_ID[char.hire].name) .. ns.tr("이(가) 다시 곁에 섰습니다.", " stands at your side again."), 0.6, 0.9, 1)
    self.dirty.hud, self.dirty.vendor = true, true
    return true
end

-- Hires one of the three at the captain. Whoever was hired before leaves.
function G:Hire(id)
    local char = self.char
    if not ns.HIRE_BY_ID[id] or char.hire == id then return false end
    if not self.zone.isTown or not self:Near("npc_captain", 4) then return false end
    local cost = self:HireCost()
    if char.gold < cost then
        self:Log(ns.tr("금화가 부족합니다.", "Not enough gold."), 1, 0.4, 0.4)
        return false
    end
    char.gold = char.gold - cost
    -- What the last one wore comes back to the bags (or the ground, when they are full).
    local old = char.merc
    if old and old.equip then
        for _, slot in ipairs(ns.MERC_SLOTS) do
            local it = old.equip[slot]
            if it then
                if self:CanCarry(it) then char.inv[#char.inv + 1] = it
                else self:SpawnDrop(self.player.x, self.player.y, { item = it }) end
            end
        end
    end
    char.hire = id
    -- A new hand comes at about the hero's level.
    char.merc = { level = max(1, char.level - 2), xp = 0, equip = {} }
    self.mercSt = nil
    char.merc.life = self:MercStats().maxLife
    for i = #self.allies, 1, -1 do
        if self.allies[i].hire then table.remove(self.allies, i) end
    end
    self:EnsureHire()
    self:Sound("trade")
    self:Log(T(ns.HIRE_BY_ID[id].name) .. ns.tr("을(를) 고용했습니다.", " hired."), 0.6, 0.9, 1)
    self.dirty.hud, self.dirty.vendor = true, true
    return true
end

-- Stones held of a kind and rank.
function G:StoneCount(family, rank)
    return self.char.stones[family .. rank] or 0
end

-- Sets a stone into a free socket of an item (worn or carried). Anywhere, any time: it cannot
-- be taken out again.
function G:SocketStone(where, key, family, rank)
    local char = self.char
    local item = self:EnhanceItem(where, key)
    if not item or Items.FreeSockets(item) <= 0 or self:StoneCount(family, rank) <= 0 then return false end
    char.stones[family .. rank] = char.stones[family .. rank] - 1
    item.stones = item.stones or {}
    item.stones[#item.stones + 1] = { family, rank }
    Items.Invalidate(item)
    if where == "equip" then self:Recalc() end
    self:Sound("anvil")
    local ins = Items.Inscription(item)
    if ins then
        self:Log(ns.tr("각인이 새겨졌습니다: ", "An inscription takes hold: ") .. Items.ColoredName(item), 1, 0.8, 0.3)
        self:Sound("prize")
    end
    self.dirty.inv, self.dirty.hud, self.dirty.vendor = true, true, true
    return true
end

-- Sets a carried jewel (inventory index) into a free socket of an item, worn or carried.
function G:EmbedJewel(where, key, jewelIndex)
    local char = self.char
    local item = self:EnhanceItem(where, key)
    local jw = char.inv[jewelIndex]
    if not item or not jw or jw == item or not ns.BASES[jw.base].jewel or jw.unid or Items.FreeSockets(item) <= 0 then
        return false
    end
    table.remove(char.inv, jewelIndex)
    item.stones = item.stones or {}
    item.stones[#item.stones + 1] = { "jewel", { name = Items.Name(jw), rarity = jw.rarity, affixes = jw.affixes, ilvl = jw.ilvl } }
    Items.Invalidate(item)
    self:Recalc()
    self:Sound("anvil")
    self.dirty.inv, self.dirty.hud, self.dirty.vendor = true, true, true
    return true
end

-- Three stones of a kind and rank become one of the next rank.
function G:Transmute(family, rank)
    return self:Combine({}, { { family, rank }, { family, rank }, { family, rank } })
end

-- What the crucible would do with these inventory items (indices) and stones ({ kind, rank }).
-- Returns the recipe id, or nil and why not.
function G:CrucibleRecipe(items, stones)
    local char = self.char
    local nI, nS = #items, #stones
    local maxRank = #ns.STONE_RANKS
    -- The stones must be in the pouch, the items in the bags and all different.
    local need = {}
    for _, sn in ipairs(stones) do
        local key = sn[1] .. sn[2]
        need[key] = (need[key] or 0) + 1
        if need[key] > (char.stones[key] or 0) then return nil, "stones" end
    end
    local seen = {}
    for _, idx in ipairs(items) do
        if not char.inv[idx] or seen[idx] then return nil, "items" end
        seen[idx] = true
    end
    local sameKind, sameRank, lowRank, distinct = true, true, maxRank, true
    for i, sn in ipairs(stones) do
        if sn[1] ~= stones[1][1] then sameKind = false end
        if sn[2] ~= stones[1][2] then sameRank = false end
        lowRank = min(lowRank, sn[2])
        for j = 1, i - 1 do if stones[j][1] == sn[1] then distinct = false end end
    end
    if nI == 0 then
        -- Potion brewing, as Diablo II's cube makes rejuvenations: one chip with three healing and
        -- three mana potions makes a rejuvenation; two chips of a kind with three rejuvenations a
        -- full one.
        local pots = char.potions
        if nS == 1 and stones[1][2] == 1 and pots.life >= 3 and pots.mana >= 3 and (pots.rejuv or 0) < ns.MAX_POTIONS then
            return "brew"
        end
        if nS == 2 and sameKind and sameRank and stones[1][2] == 1 and (pots.rejuv or 0) >= 3
            and (pots.full or 0) < ns.MAX_POTIONS then
            return "brewFull"
        end
        if nS == 3 and sameKind and sameRank and stones[1][2] < maxRank then return "fuse" end
        if nS == 3 and sameRank and distinct then return "shift" end
        if nS == 1 and stones[1][2] >= 2 then return "split" end
        return nil
    end
    if nI == 1 then
        local it = char.inv[items[1]]
        if it.leg == ns.LIGHT_KEY.id then
            return (nS == 1 and stones[1][1] == "dawn" and stones[1][2] >= 3) and "oblivion" or nil
        end
        local most = ns.MaxSockets(it.base)
        local sockets = it.sockets or 0
        if nS == 0 then
            return (it.rarity >= 3) and "salvage" or nil
        end
        if it.stones and #it.stones > 0 then
            if nS == 1 and stones[1][1] == "shade" then return "scour" end
            return nil
        end
        if it.rarity == 1 then
            if nS == 1 and stones[1][1] == "iron" and stones[1][2] >= 2 and sockets < most then return "pierce" end
            if nS == 3 and sameKind and sameRank and sockets == 0 then return "forge" end
            return nil
        end
        -- Crafting takes magic gear too, as Diablo II's recipes do (iron is for piercing).
        if it.rarity == 2 and nS == 3 and sameKind and sameRank and sockets == 0 and stones[1][1] ~= "iron" then return "forge" end
        if it.rarity >= 2 and nS == 3 and sameKind and stones[1][1] == "iron" and lowRank >= 3
            and sockets < min(most, 2) then
            return "pierce"
        end
        local cost = ns.REFORGE_COST[it.rarity]
        if cost and nS == cost[1] and lowRank >= cost[2] then return "reforge" end
        if it.rarity == 5 and nS == 2 and distinct and lowRank >= 3 and it.ilvl < char.level then return "temper" end
        return nil
    end
    -- A jewel and an item with a free socket: the jewel is set into it.
    if nI == 2 and nS == 0 then
        local a, b = char.inv[items[1]], char.inv[items[2]]
        local jw, it2 = a, b
        if not ns.BASES[a.base].jewel then jw, it2 = b, a end
        if ns.BASES[jw.base].jewel and not jw.unid and not ns.BASES[it2.base].jewel and Items.FreeSockets(it2) > 0 then
            return "embed"
        end
        return nil
    end
    if nI == 3 and nS == 0 then
        local r = char.inv[items[1]].rarity
        if r < 2 then return nil end
        for _, idx in ipairs(items) do if char.inv[idx].rarity ~= r then return nil end end
        return "meld"
    end
    return nil
end

-- Works the crucible. Returns the recipe id and what came out (an item, or a text), or false.
function G:Combine(items, stones)
    local char = self.char
    local id = self:CrucibleRecipe(items, stones)
    if not id then return false end
    local function give(family, rank, n)
        char.stones[family .. rank] = (char.stones[family .. rank] or 0) + (n or 1)
    end
    local function removeItems()
        local idxs = {}
        for _, idx in ipairs(items) do idxs[#idxs + 1] = idx end
        table.sort(idxs, function(a, b) return a > b end)
        for _, idx in ipairs(idxs) do table.remove(char.inv, idx) end
    end
    local it = items[1] and char.inv[items[1]]
    for _, sn in ipairs(stones) do char.stones[sn[1] .. sn[2]] = char.stones[sn[1] .. sn[2]] - 1 end
    local out
    if id == "oblivion" then
        removeItems()
        self:Sound("portal")
        self:Log(ns.tr("열쇠가 녹아내리며 망각의 들판으로 가는 길이 열렸습니다.", "The key melts away and the way to the Field of Oblivion opens."), 0.8, 0.65, 1)
        self:EnterZone(ns.HIDDEN_ZONE, nil)
        self.dirty.inv = true
        return ns.tr("망각의 들판", "The Field of Oblivion")
    end
    if id == "embed" then
        local a = char.inv[items[1]]
        local ji, ti = items[1], items[2]
        if not ns.BASES[a.base].jewel then ji, ti = items[2], items[1] end
        local target = char.inv[ti]
        self:EmbedJewel("inv", ti, ji)
        out = target
    elseif id == "brew" then
        char.potions.life, char.potions.mana = char.potions.life - 3, char.potions.mana - 3
        char.potions.rejuv = (char.potions.rejuv or 0) + 1
        out = ns.tr("활력 물약", "Rejuvenation Potion")
    elseif id == "brewFull" then
        char.potions.rejuv = char.potions.rejuv - 3
        char.potions.full = (char.potions.full or 0) + 1
        out = ns.tr("대량의 활력 물약", "Full Rejuvenation Potion")
    elseif id == "fuse" then
        give(stones[1][1], stones[1][2] + 1)
        out = ns.StoneName(stones[1][1], stones[1][2] + 1)
    elseif id == "split" then
        give(stones[1][1], stones[1][2] - 1, 2)
        out = ns.StoneName(stones[1][1], stones[1][2] - 1) .. " x2"
    elseif id == "shift" then
        local pool = {}
        for _, fam in ipairs(ns.STONE_ORDER) do
            if fam ~= stones[1][1] and fam ~= stones[2][1] and fam ~= stones[3][1] then pool[#pool + 1] = fam end
        end
        local fam = pool[rng:int(1, #pool)]
        give(fam, stones[1][2], 2)
        out = ns.StoneName(fam, stones[1][2]) .. " x2"
    elseif id == "salvage" then
        local rank = (it.rarity >= 5) and 3 or (it.rarity == 4) and 2 or 1
        local fam = ns.STONE_ORDER[rng:int(1, #ns.STONE_ORDER)]
        removeItems()
        give(fam, rank)
        out = ns.StoneName(fam, rank)
    elseif id == "scour" then
        it.stones = nil
        Items.Invalidate(it)
        out = it
    elseif id == "pierce" then
        it.sockets = (it.rarity == 1) and ns.MaxSockets(it.base) or ((it.sockets or 0) + 1)
        Items.Invalidate(it)
        out = it
    elseif id == "reforge" then
        Items.Reforge(rng, it, stones[1][1])
        out = it
    elseif id == "forge" then
        Items.Forge(rng, it, stones[1][1], stones[1][2])
        out = it
    elseif id == "temper" then
        Items.Relevel(it, min(char.level, it.ilvl + 5))
        out = it
    elseif id == "meld" then
        local rarity, ilvl, base = it.rarity, 1, it.base
        local avoid = {}
        for _, idx in ipairs(items) do
            local x = char.inv[idx]
            ilvl = max(ilvl, x.ilvl)
            avoid[x.leg or (x.set and (x.set .. x.piece)) or ""] = true
        end
        removeItems()
        if rarity == 5 then
            -- Another legendary or set piece, not one of those that went in.
            for _ = 1, 8 do
                out = Items.Generate(rng, ilvl, { rarity = 5, class = char.class, tier = self:Tier() })
                if not avoid[out.leg or (out.set and (out.set .. out.piece)) or ""] then break end
            end
        else
            out = Items.Generate(rng, ilvl, { rarity = rarity, base = base })
        end
        char.inv[#char.inv + 1] = out
    end
    self:Sound((id == "fuse" or id == "split" or id == "shift" or id == "salvage") and "gem" or "anvil")
    self.dirty.inv, self.dirty.hud, self.dirty.vendor = true, true, true
    return id, out
end

function G:Gamble(base)
    local char = self.char
    if not ns.BASES[base] or not self.zone.isTown or not self:Near("npc_vendor", 4) then return false end
    local ilvl = self:ShopLevel()
    local price = Items.GamblePrice(base, ilvl)
    if char.gold < price then
        self:Log(ns.tr("금화가 부족합니다.", "Not enough gold."), 1, 0.4, 0.4)
        return false
    end
    if not self:CanCarry({ base = base }) then
        self:Log(ns.tr("가방이 가득 찼습니다.", "Your bags are full."), 1, 0.4, 0.4)
        return false
    end
    char.gold = char.gold - price
    char.goldSpent = (char.goldSpent or 0) + price
    local item = Items.Gamble(rng, ilvl, base, char.class, self:Tier())
    char.inv[#char.inv + 1] = item
    if item.rarity >= 3 then self:Log(ns.tr("도박 성공: ", "Gamble paid off: ") .. Items.ColoredName(item)) end
    self:Sound((item.rarity >= 3) and "prize" or "trade")
    self.dirty.inv, self.dirty.hud = true, true
    return item
end

-- Whether a thing would find room in the stash's tabs.
function G:VaultFits(item)
    local v = self.vault
    if not v or #v >= ns.VAULT_SIZE then return false end
    local list = { item }
    for i = 1, #v do list[i + 1] = v[i] end
    return Items.VaultLayout(list) ~= nil
end

-- Whether a thing would find room in the stash in place of the one at index vi.
function G:VaultFitsFor(item, vi)
    local v = self.vault
    if not v or not v[vi] then return false end
    local list = {}
    for i = 1, #v do list[i] = v[i] end
    list[vi] = item
    return Items.VaultLayout(list) ~= nil
end

-- A better copy of something stashed goes into the stash in its place, and the old copy comes out
-- into the bags where the new one was. (put in first and the old taken out after, it never went
-- in once the stash was full: the better copy stayed in the bags for good, and with a few of
-- them the bags were full after one more pickup, and auto-play went to town for every item)
function G:VaultSwap(index, vi)
    local char, v = self.char, self.vault
    local item, old = char.inv[index], v and v[vi]
    if not item or not old or not self.zone.isTown or not self:Near("stash", 4) then return false end
    if not self:VaultFitsFor(item, vi) then return false end
    table.remove(char.inv, index)
    if not self:CanCarry(old) then
        table.insert(char.inv, index, item)
        return false
    end
    v[vi] = item
    old.unid = nil
    char.inv[#char.inv + 1] = old
    self.dirty.inv, self.dirty.vault = true, true
    return true
end

-- The stash is shared by every hero on the account.
function G:VaultPut(index)
    local char, v = self.char, self.vault
    local item = char.inv[index]
    if not item or not v or not self.zone.isTown or not self:Near("stash", 4) then return false end
    if not self:VaultFits(item) then
        self:Log(ns.tr("보관함이 가득 찼습니다.", "The stash is full."), 1, 0.4, 0.4)
        return false
    end
    table.remove(char.inv, index)
    v[#v + 1] = item
    self.dirty.inv, self.dirty.vault = true, true
    return true
end

function G:VaultTake(index)
    local char, v = self.char, self.vault
    local item = v and v[index]
    if not item or not self.zone.isTown or not self:Near("stash", 4) then return false end
    if not self:CanCarry(item) then
        self:Log(ns.tr("가방이 가득 찼습니다.", "Your bags are full."), 1, 0.4, 0.4)
        return false
    end
    table.remove(v, index)
    item.unid = nil
    char.inv[#char.inv + 1] = item
    self.dirty.inv, self.dirty.vault = true, true
    return true
end

-- What a carried charm adds to the hero's power (0 when it adds nothing or does not count).
function G:CharmWorth(item)
    if not ns.BASES[item.base].charm or item.unid then return 0 end
    local char = self.char
    local cur = self:CurrentPower()
    item.off = true
    local without = self:Power(self:ComputeStats(char, char.equip, nil), char.class)
    item.off = nil
    return cur - without
end

-- Whether the hero, with what is worn now, has the might and agility the item asks for.
function G:MeetsReq(item)
    local st = self.player and self.player.st
    if not st then return true end
    return Items.MeetsReq(item, st.might, st.agility)
end

-- Power of the character if `item` replaced what is worn in its slot. Returns power, slot.
-- anyStats: as if the hero had the might and agility it asks for.
function G:PowerWith(item, anyStats)
    local char = self.char
    local b = ns.BASES[item.base]
    if item.unid or b.charm or b.jewel or not Items.Usable(item, char.class) or char.level < Items.ReqLevel(item) then return 0 end
    if not anyStats and not self:MeetsReq(item) then return 0 end
    local best, bestSlot = 0, nil
    local slots = (b.slot == "ring") and { "ring1", "ring2" } or { b.slot }
    for _, slot in ipairs(slots) do
        local eq = {}
        for k, v in pairs(char.equip) do eq[k] = v end
        local ok = true
        if slot == "offhand" then
            local w = eq.weapon
            if w and ns.BASES[w.base].twoHand then ok = false end
        end
        if ok then
            eq[slot] = item
            if slot == "weapon" and b.twoHand then eq.offhand = nil end
            local pw = self:Power(self:ComputeStats(char, eq, nil, anyStats and item or nil), char.class)
            if pw > best then best, bestSlot = pw, slot end
        end
    end
    return best, bestSlot
end

function G:CurrentPower()
    return self:Power(self:ComputeStats(self.char, self.char.equip, nil), self.char.class)
end

function G:IsUpgrade(item)
    local pw = self:PowerWith(item)
    return pw > self:CurrentPower() * 1.02
end

function G:SortInventory()
    table.sort(self.char.inv, function(a, b)
        if a.rarity ~= b.rarity then return a.rarity > b.rarity end
        if (a.set and 1 or 0) ~= (b.set and 1 or 0) then return a.set ~= nil end
        if a.ilvl ~= b.ilvl then return a.ilvl > b.ilvl end
        return a.base < b.base
    end)
    self.dirty.inv = true
end

---------------------------------------------------------------------------
-- Points
---------------------------------------------------------------------------
function G:AddStat(key, n)
    local char = self.char
    n = min(n or 1, char.statPts)
    if n <= 0 then return false end
    char.stats[key] = char.stats[key] + n
    char.statPts = char.statPts - n
    self:Recalc()
    return true
end

-- Unlearning: every skill point (what = "skills") or attribute point (what = "stats") comes back
-- to be spent again. Free while a relearning is left, gold after that.
function G:RespecCost()
    local char = self.char
    if (char.respec or 0) > 0 then return 0 end
    return 30 * char.level * char.level
end

function G:Respec(what)
    local char, cls = self.char, CLASSES[self.char.class]
    local cost = self:RespecCost()
    if char.gold < cost or not self.zone.isTown then return false end
    local back = 0
    if what == "skills" then
        for id, r in pairs(char.skills) do
            local keep = (id == cls.first or id == cls.second) and 1 or 0
            if r > keep then back = back + r - keep end
            char.skills[id] = (keep > 0) and keep or nil
        end
        if back <= 0 then return false end
        char.skillPts = char.skillPts + back
        for i = 1, 6 do
            if char.slots[i] and not char.skills[char.slots[i]] then char.slots[i] = nil end
        end
        char.aura = nil
        self.player.buffs = {}
        self.allies = {}
    else
        for _, k in ipairs(ns.STAT_KEYS) do
            back = back + char.stats[k] - cls.base[k]
            char.stats[k] = cls.base[k]
        end
        if back <= 0 then return false end
        char.statPts = char.statPts + back
    end
    if cost > 0 then char.gold = char.gold - cost else char.respec = char.respec - 1 end
    self:Recalc()
    self:EnsureHire()
    self:Sound("learn")
    self:Log(ns.tr("배운 것을 되돌렸습니다. 점수를 다시 나누세요.", "What was learned is unlearned. Spend the points anew."), 1, 0.8, 0.3)
    self.dirty.skills, self.dirty.hud, self.dirty.stats, self.dirty.inv = true, true, true, true
    return true
end

function G:CanLearn(id)
    local char, s = self.char, SKILLS[id]
    if not s or s.basic or s.class ~= char.class then return false end
    if char.skillPts <= 0 or char.level < s.req then return false end
    if (char.skills[id] or 0) >= s.maxRank then return false end
    if s.pre then
        for _, pre in ipairs(s.pre) do
            if (char.skills[pre] or 0) <= 0 then return false end
        end
    end
    return true
end

-- Damage multiplier a skill gets from points in the skills it has synergy with.
function G:SkillSynergy(s)
    if not s.syn then return 1 end
    local skills, pct = self.char.skills, 0
    for id, per in pairs(s.syn) do pct = pct + (skills[id] or 0) * per end
    return 1 + pct / 100
end

function G:AddSkill(id)
    local char, s = self.char, SKILLS[id]
    if not self:CanLearn(id) then return false end
    local was = char.skills[id] or 0
    char.skills[id] = was + 1
    char.skillPts = char.skillPts - 1
    if was == 0 and s.kind ~= "passive" then
        for i = 1, 6 do
            if not char.slots[i] then char.slots[i] = id; break end
        end
    end
    self:Recalc()
    self:Sound("learn")
    self.dirty.skills, self.dirty.hud = true, true
    return true
end

---------------------------------------------------------------------------
-- Main update
---------------------------------------------------------------------------
-- Doors swing open as the hero comes up to them (monsters and companions cannot open them; a shut
-- door also hides what is behind it).
function G:UpdateDoors()
    local doors = self.zone.map and self.zone.map.doors
    if not doors then return end
    local p = self.player
    if p.dead then return end
    for _, d in ipairs(doors) do
        if not d.used then
            local dx, dy = d.x - p.x, d.y - p.y
            if dx * dx + dy * dy < 2.4 * 2.4 then
                d.used = true
                self:Sound("open")
                self:UpdateVision(true)
            end
        end
    end
end

-- The hero's own corpse is taken back by stepping over it: a click on it could land on whatever
-- stood over it and struck at that instead.
function G:UpdateCorpse()
    local p = self.player
    if p.dead or not self.char.corpse then return end
    for _, o in ipairs(self.zone.objects) do
        if o.kind == "herocorpse" and not o.used then
            local dx, dy = o.x - p.x, o.y - p.y
            if dx * dx + dy * dy < 0.9 * 0.9 then
                if p.intent and p.intent.obj == o then p.intent, p.path = nil, nil end
                self:Interact(o)
            end
            return
        end
    end
end

local TRAP_FX = { fire = "fire_orb", cold = "ice", light = "spark", poison = "venom" }
-- Dart traps shoot along their line at the hero crossing it.
function G:UpdateTraps(dt)
    local traps = self.zone.map and self.zone.map.traps
    if not traps then return end
    local p, map = self.player, self.zone.map
    if p.dead then return end
    for _, t in ipairs(traps) do
        t.cd = t.cd - dt
        if t.cd <= 0 then
            local rx, ry = p.x - t.x, p.y - t.y
            local along = rx * t.dx + ry * t.dy
            local side = math.abs(rx * t.dy - ry * t.dx)
            if along > 0.6 and along < 9 and side < 0.8 and map:los(t.x + t.dx * 0.6, t.y + t.dy * 0.6, p.x, p.y) then
                t.cd = 1.7
                local el = t.element or "phys"
                local pkt = { level = self.zone.level }
                pkt[el] = ns.MonsterDamage(self.zone.level) * 0.9 * self:Diff().dmg
                self:SpawnProjectile({ x = t.x + t.dx * 0.6, y = t.y + t.dy * 0.6, vx = t.dx * 12, vy = t.dy * 12, r = 0.2,
                    life = 1.0, side = 2, pkt = pkt, fx = TRAP_FX[el] or "arrow", element = el })
                self:Sound("shoot")
            end
        end
    end
end

function G:Update(dt)
    if not self.char then return end
    if dt > 0.1 then dt = 0.1 end
    -- A heavy blow holds the world still for a few frames.
    if self.hitStop and self.hitStop > 0 then
        self.hitStop = self.hitStop - dt
        dt = dt * 0.08
    end
    self.time = self.time + dt
    self.char.played = self.char.played + dt
    if floor(self.char.played / ns.BLIGHT_TIME) ~= self.blightSlot then self:Blight() end
    -- Charms count from the bags: when the identified charms carried change, the stats follow.
    if self.dirty.inv or self.charmSig == nil then
        local sig = 0
        for i, it in ipairs(self.char.inv) do
            if not it.unid and ns.BASES[it.base].charm then sig = sig + i * 131 + it.ilvl * 7 + #it.affixes end
        end
        if sig ~= self.charmSig then
            self.charmSig = sig
            self:Recalc()
        end
    end
    -- Walking off the edge of an area along its road leads into the next one.
    local p = self.player
    if p and not p.dead and self.zone then
        for _, o in ipairs(self.zone.objects) do
            if o.kind == "exit" and o.style == "edge" then
                local dx, dy = o.x - p.x, o.y - p.y
                if dx * dx + dy * dy < 2.4 then
                    self:Interact(o)
                    break
                end
            end
        end
    end
    local bot = ns.Bot
    if bot and bot.enabled then bot:Update(dt) end
    self:UpdatePlayer(dt)
    self:UpdateCorpse()
    if not self.zone.isTown then
        self:UpdateDoors()
        self:UpdateTraps(dt)
        self:UpdateMonsters(dt)
        self:UpdateProjectiles(dt)
        self:UpdateEffects(dt)
    end
    self:UpdateAllies(dt)
    self:UpdateOath(dt)
    self:UpdateVision(false)
    if not self.hasUI then
        if #self.fx > 0 then self.fx = {} end
    end
end

---------------------------------------------------------------------------
-- Saving
---------------------------------------------------------------------------
function G:SaveData()
    return self.char
end

-- Repairs anything missing from an older save.
function G:Sanitize(c)
    if c.hire and not ns.HIRE_BY_ID[c.hire] then c.hire = nil end
    -- Hirelings from before they had levels and gear of their own.
    if c.hire and not c.merc then c.merc = { level = max(1, (c.level or 1) - 2), xp = 0, equip = {} } end
    c.stones = c.stones or {}
    c.equip2, c.weaponSet = c.equip2 or {}, c.weaponSet or 1
    c.scrolls = c.scrolls or { tp = 10, id = 2 }
    if type(c.corpse) ~= "table" or not ns.ZONES[c.corpse.zone or ""] then c.corpse = nil end
    c.respec = c.respec or 1
    c.seals = c.seals or {}
    if c.aura and not (SKILLS[c.aura] and SKILLS[c.aura].kind == "aura" and SKILLS[c.aura].class == c.class) then c.aura = nil end
    c.potions = c.potions or { life = 0, mana = 0 }
    c.slots = c.slots or {}
    c.inv, c.equip = c.inv or {}, c.equip or {}
    c.rank, c.rankXp = c.rank or 0, c.rankXp or 0
    if not c.seen then
        -- A hero from before the story was added has already been through these places.
        c.seen = { intro = true }
        for i = 1, #ns.ACTS do c.seen["act" .. i] = true end
    end
    if (c.ver or 1) < 2 then
        -- The world was rebuilt (five acts of eight zones): the hero keeps level and gear
        -- and starts the campaign again.
        c.quests, c.qprog, c.ways, c.maxAct = nil, nil, nil, nil
        c.diff, c.maxDiff, c.act = 1, 1, 1
        c.ver = 2
    end
    c.quests = c.quests or { {}, {}, {} }
    c.qprog = c.qprog or { {}, {}, {} }
    c.ways = c.ways or { {}, {}, {} }
    c.maxAct = c.maxAct or { 1, 1, 1 }
    c.diff, c.maxDiff, c.act = c.diff or 1, c.maxDiff or 1, c.act or 1
    c.maxDiff = max(1, floor(c.maxDiff))
    c.diff = max(1, min(floor(c.diff), c.maxDiff))
    c.act = max(1, min(#ns.ACTS, floor(c.act)))
    for d = 1, 3 do
        c.quests[d] = c.quests[d] or {}
        c.qprog[d] = c.qprog[d] or {}
        c.ways[d] = c.ways[d] or {}
        c.ways[d][ns.ACTS[1].zones[1].id] = true
        c.maxAct[d] = max(1, min(#ns.ACTS, c.maxAct[d] or 1))
    end
    c.level = max(1, min(ns.MAX_LEVEL, c.level or 1))
    return c
end
