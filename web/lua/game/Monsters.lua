-- Ashen Abyss: monster spawning and behaviour.
local ADDON, ns = ...
local G = ns.Game
local floor, max, sqrt, abs, cos, sin = math.floor, math.max, math.sqrt, math.abs, math.cos, math.sin
local rng = ns.rng
local MONSTERS = ns.MONSTERS
local setAnim, faceTo = G.SetAnim, G.FaceTo

local HP_MUL = { [0] = 1, 2.6, 4.5, 1 }
local DMG_MUL = { [0] = 1, 1.25, 1.4, 1 }
local XP_MUL = { [0] = 1, 2.5, 5, 1 }
-- The larger maps (Map.SCALE) hold about two and a half times the monsters of the first ones; each
-- of the rank and file, champions and elites is worth that much less, so that an area as a whole
-- gives what it gave before and the hero arrives at each area at the level it was made for.
-- Bosses are as many as ever. Drops are not thinned: they follow Diablo II's per-kill treasure
-- classes (Loot.lua, ns.DROP_TC), which are meant for maps this full.
ns.DENSITY_SHARE = 0.41
local SCALE_MUL = { [0] = 1, 1.1, 1.22, 1 }

function G:SpawnMonster(s, extra)
    local zone, char = self.zone, self.char
    local def = MONSTERS[s.type]
    local diff = ns.Difficulty(char.diff)
    local rarity = s.rarity or 0
    local level = zone.level + ((rarity >= 2) and 1 or 0) + ((rarity == 3) and 1 or 0)
    local m = {
        kind = "monster", uid = self:NextUid(), def = def, level = level, rarity = rarity,
        x = s.x, y = s.y, r = def.r * ((rarity == 2) and 1.15 or 1), side = 2, face = rng:int(0, 7), fx = 0, fy = 1,
        anim = "stance", animT = rng:next(), speed = def.speed, atkTime = def.atk or 1.4, range = def.range,
        element = def.element, awake = false, pack = s.pack, atkCd = rng:range(0, 0.5),
        stunUntil = 0, chillUntil = 0, slowUntil = 0, hitFlash = 0, wakeT = rng:next() * 0.4,
        kids = 0, cds = {}, sprite = def.sprite, tint = def.tint, scale = def.scale * SCALE_MUL[rarity],
        named = s.named, name = def.name, hx = s.x, hy = s.y,
    }
    m.maxLife = floor(ns.MonsterLife(level) * def.hp * diff.hp * HP_MUL[rarity] * (s.hpMul or 1))
    m.dmg = ns.MonsterDamage(level) * def.dmg * diff.dmg * DMG_MUL[rarity] * (s.dmgMul or 1)
    -- (a named foe may be a giant of its kind: drawn that much larger, and as wide to strike)
    if s.size then m.size, m.r, m.scale = s.size, m.r * s.size, m.scale * s.size end
    m.xp = ns.MonsterXp(level) * def.xp * XP_MUL[rarity] * ((rarity < 3) and ns.DENSITY_SHARE or 1)
        * ((rarity < 3 and zone.map and zone.map.xpMul) or 1)
    m.acc = 40 + 14 * level
    m.eva = 20 + 9 * level
    m.res = {}
    m.kind = ns.MONSTER_KIND[ns.LOOT_FAMILY[def.sprite] or ""] or "beast"
    -- Creatures of an element shrug off their own: half on Normal, most on Veteran, and on Torment
    -- and in the Abyss they are immune to it, as Diablo II's Hell monsters are.
    -- (Act lords are never immune: they must be slain to go on.)
    if def.element and def.element ~= "phys" then
        m.res[def.element] = (char.diff >= 3 and rarity ~= 3) and 100 or ((char.diff >= 2) and 75 or 50)
    end
    if rarity == 3 then
        for _, k in ipairs({ "fire", "cold", "light", "poison" }) do m.res[k] = max(m.res[k] or 0, 25) end
    end
    -- The great brutes of stone and coral turn blades: a quarter of it on Normal, half on Veteran,
    -- and on Torment and in the Abyss they are immune to physical harm, as Diablo II's Hell has
    -- monsters that are. Only magic, fire, frost, lightning and poison hurt them there. Act lords and
    -- the named foes of quests are never immune.
    local hardy = def.hardy and rarity ~= 3 and not s.named
    if hardy then m.physRes = (char.diff >= 3) and 1 or ((char.diff >= 2) and 0.5 or 0.25) end
    if s.mods then
        m.mods = {}
        local ko, en, aura = "", "", nil
        for _, id in ipairs(s.mods) do
            m.mods[id] = true
            local md = ns.ELITE_MODS[id]
            if md.aura then
                aura = md.name
            else
                ko, en = ko .. md.name[1] .. " ", en .. md.name[2] .. " "
            end
        end
        m.name = s.customName or { ko .. def.name[1], en .. def.name[2] }
        -- The aura follows the name, as Diablo II lists it under the name.
        if aura then m.name = { m.name[1] .. " (" .. aura[1] .. ")", aura[2] .. " " .. m.name[2] } end
        if m.mods.swift then m.speed = m.speed * 1.35; m.atkTime = m.atkTime * 0.75 end
        if m.mods.stoneskin then m.physRes = max(m.physRes or 0, hardy and 0.75 or 0.5) end
        if m.mods.frenzied then m.dmg = m.dmg * 1.35 end
        if m.mods.thorned then m.thorns = m.dmg * 0.35 end
        -- An enchanted leader shrugs off its element; on Torment and in the Abyss it is immune.
        local enchanted = (char.diff >= 3) and 100 or 60
        if m.mods.burning then m.res.fire = max(m.res.fire or 0, enchanted) end
        if m.mods.chilling then m.res.cold = max(m.res.cold or 0, enchanted) end
        if m.mods.shocking then m.res.light = max(m.res.light or 0, enchanted) end
        if m.mods.stoneskin and char.diff >= 3 then m.physRes = max(m.physRes or 0, 0.75) end
        -- A stone-skinned brute is immune from Veteran on.
        if m.mods.stoneskin and hardy and char.diff >= 2 then m.physRes = 1 end
        for id in pairs(m.mods) do
            local def = ns.ELITE_MODS[id]
            if def and def.aura then m.aura, m.auraColor = def.aura, def.color end
        end
    elseif rarity == 1 then
        m.name = { "정예 " .. def.name[1], "Veteran " .. def.name[2] }
    end
    m.life = m.maxLife
    if extra then
        for k, v in pairs(extra) do m[k] = v end
    end
    zone.monsters[#zone.monsters + 1] = m
    zone.alive = zone.alive + 1
    return m
end

function G:Wake(m)
    if not m.awake and m.rarity >= 2 then self:Sound((m.rarity == 3) and "boss" or "roar", false, m.x, m.y) end
    if m.awake then return end
    m.awake = true
    -- An act's boss has something to say on noticing the hero.
    if m.rarity == 3 and not m.spoke and ns.STORY and ns.STORY.bosses[m.def.id] then
        m.spoke = true
        local line = ns.T(ns.STORY.bosses[m.def.id].wake)
        self:Log(ns.T(m.name) .. ': "' .. line .. '"', 0.85, 0.75, 1)
        self:Fx({ type = "banner", text = ns.T(m.name), sub = '"' .. line .. '"' })
    end
    if m.pack and m.pack ~= 0 then
        local list = self.zone.monsters
        for i = 1, #list do
            local o = list[i]
            if o.pack == m.pack then o.awake = true end
        end
    end
end

-- Damage packet for a monster attack.
local function monsterPacket(m, mult, melee, element)
    local base = m.dmg * rng:range(0.85, 1.15) * (mult or 1)
    local pkt = { level = m.level, acc = m.acc, melee = melee }
    local el = element or m.element
    if el == "poison" then
        if melee then pkt.phys = base * 0.6; pkt.attack = true end
        pkt.poison = base * (melee and 0.8 or 1.3)
    elseif el and el ~= "phys" then
        if melee then
            pkt.phys = base * 0.5; pkt[el] = base * 0.6; pkt.attack = true
        else
            pkt[el] = base
        end
    else
        pkt.phys = base
        pkt.attack = true
    end
    -- Wrath: half again as hard.
    if (m.auraUntil or 0) > G.time and m.auraKind == "wrath" then
        for _, k in ipairs({ "phys", "fire", "cold", "light", "poison" }) do
            if pkt[k] then pkt[k] = pkt[k] * 1.5 end
        end
        base = base * 1.5
    end
    local mods = m.mods
    if mods then
        if mods.burning then pkt.fire = (pkt.fire or 0) + base * 0.4 end
        if mods.chilling then pkt.cold = (pkt.cold or 0) + base * 0.3; pkt.chill = 1.5 end
        if mods.shocking then pkt.light = (pkt.light or 0) + base * 0.4 end
    end
    if m.def.chill and (el == "cold") then pkt.chill = max(pkt.chill or 0, m.def.chill) end
    return pkt
end

local ELEMENT_PROJ = { fire = "fire_orb", cold = "ice", light = "spark", poison = "venom" }

local function shoot(self, m, angleOffset, mult, element)
    local p = self.player
    local a = math.atan2(p.y - m.y, p.x - m.x) + (angleOffset or 0)
    local el = element or m.element or "phys"
    self:SpawnProjectile({
        x = m.x, y = m.y, vx = cos(a) * 9, vy = sin(a) * 9, r = 0.22, life = 1.5, side = 2,
        pkt = monsterPacket(m, mult, false, element), owner = m, fx = ELEMENT_PROJ[el] or "arrow", element = el,
    })
end

function G:MonsterRing(m, count, mult, element)
    local phase = rng:next() * 6.2832
    local el = element or m.element or "phys"
    for k = 1, count do
        local a = phase + (k - 1) * 6.2832 / count
        self:SpawnProjectile({
            x = m.x, y = m.y, vx = cos(a) * 7.5, vy = sin(a) * 7.5, r = 0.22, life = 1.6, side = 2,
            pkt = monsterPacket(m, mult, false, element), owner = m, fx = ELEMENT_PROJ[el] or "arrow", element = el,
        })
    end
end

function G:SummonAround(owner, mtype, count, cap)
    local map = self.zone.map
    for _ = 1, count do
        if owner.kids >= cap then break end
        for _ = 1, 10 do
            local x, y = owner.x + rng:range(-2.2, 2.2), owner.y + rng:range(-2.2, 2.2)
            if map:canFit(x, y, 0.3) then
                local kid = self:SpawnMonster({ type = mtype, x = x, y = y, pack = owner.pack },
                    { awake = true, parent = owner, noLoot = true })
                kid.xp = kid.xp * 0.3
                owner.kids = owner.kids + 1
                self:Fx({ type = "burst", key = "void_burst", x = x, y = y, size = 2.2 })
                break
            end
        end
    end
end

local function chase(self, m, dt, d)
    local map, p = self.zone.map, self.player
    m.losT = (m.losT or 0) - dt
    if m.losT <= 0 then
        m.losT = 0.3 + rng:next() * 0.15
        m.direct = d < 12 and map:walkLine(m.x, m.y, p.x, p.y, 0.25)
    end
    local tx, ty
    if m.direct then
        tx, ty = p.x, p.y
    else
        local nx, ny = map:flowStep(floor(m.x), floor(m.y))
        if not nx then
            setAnim(m, "stance")
            return false
        end
        tx, ty = nx + 0.5, ny + 0.5
    end
    self:MoveEntity(m, tx, ty, m.speed * dt)
    setAnim(m, "run")
    return true
end

-- The hireling, when it stands within a monster's reach and nearer than the hero.
local function mercInReach(self, m, extra)
    local a = self:MercAlly()
    if not a then return nil end
    local p = self.player
    local ax, ay = a.x - m.x, a.y - m.y
    local ar = m.r + a.r + extra
    local d2 = ax * ax + ay * ay
    if d2 > ar * ar then return nil end
    local px, py = p.x - m.x, p.y - m.y
    if d2 < px * px + py * py then return a end
    return nil
end

local function meleeStrike(self, m)
    local p = self.player
    -- The hireling, standing nearer, takes the blow.
    local a = mercInReach(self, m, 1.0)
    if a then
        self:HitMerc(m, monsterPacket(m, 1, true))
        self:Fx({ type = "claw", x = a.x, y = a.y, lift = 0.6 })
        return
    end
    local dx, dy = p.x - m.x, p.y - m.y
    local reach = m.r + p.r + 1.0
    if dx * dx + dy * dy <= reach * reach then
        self:Hit(m, p, monsterPacket(m, 1, true))
        self:Fx({ type = "claw", x = p.x, y = p.y, lift = 0.6 })
    end
end

local function aiMelee(self, m, dt, d)
    local p = self.player
    local reach = m.r + p.r + 0.4
    -- A hireling in the way is fought where it stands.
    local a = mercInReach(self, m, 0.4)
    if d <= reach or a then
        if a then faceTo(m, a.x, a.y) else faceTo(m, p.x, p.y) end
        if m.atkCd <= 0 then
            m.atkCd = m.atkTime
            setAnim(m, "attack"); m.animT = 0
            self:MonsterCry(m)
            m.act = { t = m.atkTime * 0.35, fn = meleeStrike }
        elseif m.anim ~= "attack" or m.animT > m.atkTime * 0.6 then
            setAnim(m, "stance")
        end
    else
        chase(self, m, dt, d)
    end
end

local function rangedShot(self, m) shoot(self, m) end

local function blasterCast(self, m)
    local p = self.player
    self:AddBlast(p.x, p.y, 1.7, 0.9, monsterPacket(m, 1, false), m)
end

local function aiRanged(self, m, dt, d, castFn)
    local p, map = self.player, self.zone.map
    local range = m.range or 7
    m.sightT = (m.sightT or 0) - dt
    if m.sightT <= 0 then
        m.sightT = 0.25
        m.sees = d <= range + 1 and map:los(m.x, m.y, p.x, p.y)
    end
    if m.fleeT and m.fleeT > 0 then
        m.fleeT = m.fleeT - dt
        local k = 2 / max(d, 0.01)
        self:MoveEntity(m, m.x - (p.x - m.x) * k, m.y - (p.y - m.y) * k, m.speed * dt)
        setAnim(m, "run")
        return
    end
    if m.sees and d <= range then
        faceTo(m, p.x, p.y)
        if m.atkCd <= 0 then
            m.atkCd = m.atkTime
            setAnim(m, "attack"); m.animT = 0
            self:MonsterCry(m)
            m.act = { t = m.atkTime * 0.3, fn = castFn or rangedShot }
        elseif d < 2.6 and (m.kiteCd or 0) <= self.time then
            m.kiteCd = self.time + 3
            m.fleeT = 0.7
        elseif m.anim ~= "attack" or m.animT > 0.6 then
            setAnim(m, "stance")
        end
    else
        chase(self, m, dt, d)
    end
end

local function aiBlaster(self, m, dt, d)
    aiRanged(self, m, dt, d, blasterCast)
end

local function explode(self, m)
    if not m.dead then self:KillMonster(m) end
end

local function aiExploder(self, m, dt, d)
    if d <= 1.3 then
        setAnim(m, "attack"); m.animT = 0
        local el = m.element or "fire"
        self:AddBlast(m.x, m.y, 2.2, 0.55, monsterPacket(m, 1, false), m, (el == "poison") and "poison_burst" or "explosion")
        m.act = { t = 0.55, fn = explode }
    else
        chase(self, m, dt, d)
    end
end

local function startDash(self, m)
    local p = self.player
    local dx, dy = p.x - m.x, p.y - m.y
    local d = max(0.01, sqrt(dx * dx + dy * dy))
    m.dash = { vx = dx / d, vy = dy / d, t = 0.9 }
end

local function aiCharger(self, m, dt, d)
    local p, map = self.player, self.zone.map
    if m.dash then
        local _, blocked = self:MoveEntity(m, m.x + m.dash.vx * 10, m.y + m.dash.vy * 10, m.speed * 3.2 * dt)
        m.dash.t = m.dash.t - dt
        setAnim(m, "run")
        local dx, dy = p.x - m.x, p.y - m.y
        local reach = m.r + p.r + 0.3
        if dx * dx + dy * dy <= reach * reach then
            self:Hit(m, p, monsterPacket(m, 1.6, true))
            self:Fx({ type = "claw", x = p.x, y = p.y, lift = 0.6 })
            m.dash = nil
            m.atkCd = m.atkTime
        elseif m.dash.t <= 0 or blocked then
            m.dash = nil
        end
        return
    end
    if d > 3.5 and d < 8.5 and (m.cds.charge or 0) <= self.time and map:walkLine(m.x, m.y, p.x, p.y, 0.25) then
        m.cds.charge = self.time + 5 + rng:next() * 2
        faceTo(m, p.x, p.y)
        setAnim(m, "stance")
        m.act = { t = 0.5, fn = startDash }
        self:Fx({ type = "warn", follow = m, dur = 0.5 })
        return
    end
    aiMelee(self, m, dt, d)
end

local function summonCast(self, m)
    self:SummonAround(m, m.def.summon, 2, 6)
end

local function aiSummoner(self, m, dt, d)
    if d < 10 and (m.cds.summon or 0) <= self.time and m.kids < 6 then
        m.cds.summon = self.time + 7
        setAnim(m, "attack"); m.animT = 0
        m.act = { t = 0.6, fn = summonCast }
        return
    end
    aiRanged(self, m, dt, d)
end

local function bossAbility(self, m, ab)
    local p = self.player
    if ab.kind == "blast" then
        for k = 1, ab.count or 1 do
            local x, y = p.x, p.y
            if k > 1 then x, y = x + rng:range(-3, 3), y + rng:range(-3, 3) end
            self:AddBlast(x, y, ab.radius, ab.delay + (k - 1) * 0.15, monsterPacket(m, ab.mult, false, ab.element), m, nil, ab.chill)
        end
    elseif ab.kind == "nova" then
        self:AddBlast(m.x, m.y, ab.radius, ab.delay, monsterPacket(m, ab.mult, false, ab.element), m, nil, ab.chill)
    elseif ab.kind == "fan" then
        for k = 1, ab.count do
            shoot(self, m, (k - (ab.count + 1) / 2) * ab.spread, ab.mult, ab.element)
        end
    elseif ab.kind == "ring" then
        self:MonsterRing(m, ab.count, ab.mult, ab.element)
    elseif ab.kind == "summon" then
        self:SummonAround(m, ab.type, ab.count, ab.cap)
    elseif ab.kind == "blink" then
        local map = self.zone.map
        for _ = 1, 14 do
            local a, r = rng:next() * 6.2832, rng:range(2, 4)
            local x, y = p.x + cos(a) * r, p.y + sin(a) * r
            if map:canFit(x, y, 0.4) then
                self:Fx({ type = "burst", key = "void_burst", x = m.x, y = m.y, size = 4 })
                m.x, m.y = x, y
                self:Fx({ type = "burst", key = "void_burst", x = x, y = y, size = 4 })
                break
            end
        end
    end
end

local function aiBoss(self, m, dt, d)
    if d < 13 then
        local abilities = m.def.abilities
        for i = 1, #abilities do
            local ab = abilities[i]
            if not m.cds[i] then m.cds[i] = self.time + 1.5 + i * 1.3 end
            if m.cds[i] <= self.time then
                if ab.kind == "summon" and m.kids >= ab.cap then
                    m.cds[i] = self.time + 3
                else
                    m.cds[i] = self.time + ab.cd
                    faceTo(m, self.player.x, self.player.y)
                    setAnim(m, "attack"); m.animT = 0
                    m.act = { t = 0.45, fn = function(g, mm) bossAbility(g, mm, ab) end }
                    return
                end
            end
        end
    end
    aiMelee(self, m, dt, d)
end

local AI = {
    melee = aiMelee, ranged = aiRanged, blaster = aiBlaster, exploder = aiExploder,
    charger = aiCharger, summoner = aiSummoner, boss = aiBoss,
}

-- Being knocked back: slides away from the blow for a moment, stopped by walls.
local function knockback(self, m, dt)
    if not m.kbT or m.kbT <= 0 then return false end
    m.kbT = m.kbT - dt
    local nx, ny = m.x + m.kbx * dt, m.y + m.kby * dt
    if self.zone.map:canFit(nx, ny, m.r * 0.6) then m.x, m.y = nx, ny else m.kbT = 0 end
    m.kbx, m.kby = m.kbx * 0.86, m.kby * 0.86
    return true
end

-- An aura reaches the pack (and the hero) around its bearer. wrath: harder blows; zeal: faster
-- steps and blows; doom: the hero's resistances fall; pyre, rime, storm: a burst of the element
-- every second on the hero (rime also chills).
local AURA_ELEMENT = { pyre = "fire", rime = "cold", storm = "light" }
function G:AuraTick(m)
    local t, R = self.time, ns.AURA_RADIUS
    local a = m.aura
    if a == "wrath" or a == "zeal" then
        for _, o in ipairs(self.zone.monsters) do
            if not o.dead and o.pack == m.pack then
                local dx, dy = o.x - m.x, o.y - m.y
                if dx * dx + dy * dy <= R * R then
                    o.auraUntil, o.auraKind = t + 1.2, a
                end
            end
        end
        return
    end
    local p = self.player
    if p.dead or not m.awake then return end
    local dx, dy = p.x - m.x, p.y - m.y
    if dx * dx + dy * dy > R * R then return end
    if a == "doom" then
        p.doomUntil = t + 1.2
    elseif AURA_ELEMENT[a] then
        local el = AURA_ELEMENT[a]
        local pkt = { [el] = m.dmg * 0.22, level = m.level, proc = true }
        if el == "cold" then pkt.chill = 1.2 end
        self:Fx({ type = "shock", x = m.x, y = m.y, size = R * 2, color = m.auraColor, dur = 0.5 })
        self:Hit(m, p, pkt)
    end
end

-- An idle monster's amble, a short way from where it was set down (never far enough to drift into
-- another pack's ground), at the pace its model's walk sets its feet down without sliding: tiles a
-- second, measured on each model's walk (heroes.js, stride; a giant's longer legs go further). The
-- drowned shuffle; the ghoul's long lope covers ground. The great brutes keep their post: their
-- walk is a stride of four or five metres, and at an amble it played as in slow motion.
local AMBLE = {
    drowned = 0.6, shambler = 0.6, wight = 1.4, forgotten = 1.4, legion = 1.7,
    hexer = 1.3, priest = 1.3, hierophant = 1.35, caller = 1.5, acolyte = 1.5,
    reaver = 1.3, hunter = 1.3, spitter = 1.3, voidarcher = 1.3, marksman = 1.3,
    starwraith = 1.9, skitter = 0.8, voidhound = 0.85, gloomcharger = 1.0,
    crab = 1.0, wolf = 0.9, cinderbat = 0.9, grub = 0.8, swarmling = 0.8, husk = 0.7, burstcap = 0.7,
}
local WANDER_REACH = 2.2
local function wanderFrom(self, m, h)
    local map = self.zone.map
    m.hx, m.hy = m.hx or m.x, m.hy or m.y
    local a = (h % 360) * math.pi / 180
    local r = 0.8 + (h % 7) / 6 * (WANDER_REACH - 0.8)
    local x, y = m.hx + cos(a) * r, m.hy + sin(a) * r
    local dx, dy = x - m.x, y - m.y
    if dx * dx + dy * dy < 0.36 or not map:walkLine(m.x, m.y, x, y, 0.3) then return end
    -- (nor into a packmate's spot, or two of them stood one inside the other)
    local list = self.zone.monsters
    for i = 1, #list do
        local o = list[i]
        if o ~= m and not o.dead then
            local ox, oy = o.x - x, o.y - y
            local rr = o.r + m.r + 0.2
            if abs(ox) < rr and abs(oy) < rr and ox * ox + oy * oy < rr * rr then return end
            local q = o.wander
            if q and abs(q.x - x) < rr and abs(q.y - y) < rr then return end
        end
    end
    m.wander = { x = x, y = y, pace = AMBLE[m.def.id] * (m.size or 1) }
    faceTo(m, x, y)
    setAnim(m, "walk")
end

function G:UpdateMonster(m, dt)
    if m.aura and not m.dead and m.awake then
        m.auraT = (m.auraT or 0) - dt
        if m.auraT <= 0 then
            m.auraT = 1
            self:AuraTick(m)
        end
    end
    -- Frozen: still as a statue until it thaws.
    if (m.frozenUntil or 0) <= self.time then m.animT = m.animT + dt end
    if m.hitFlash > 0 then m.hitFlash = m.hitFlash - dt end
    if knockback(self, m, dt) and m.def.ai ~= "exploder" then m.act = nil end
    local t = self.time
    if m.poison then
        if m.poison.untilT <= t then
            m.poison = nil
        else
            m.life = m.life - m.poison.dps * dt
            if m.life <= 0 then
                self:KillMonster(m)
                return
            end
        end
    end
    if m.bleed then
        if m.bleed.untilT <= t then
            m.bleed = nil
        else
            m.life = m.life - m.bleed.dps * dt
            if m.life <= 0 then
                self:KillMonster(m)
                return
            end
        end
    end
    local p = self.player
    local dx, dy = p.x - m.x, p.y - m.y
    if not m.awake then
        -- Left alone, it looks about now and then, each of a pack at its own time (stood all facing
        -- one way, still as posts, until the hero came, a pack read as set out, not living), and now
        -- and then takes a few slow steps about where it was left, as Diablo II's packs shuffle
        -- about their ground. Only those near enough the hero to be seen; a lord and a named foe
        -- keep their post.
        local w = m.wander
        if w then
            local arrived, blocked = self:MoveEntity(m, w.x, w.y, w.pace * dt)
            if arrived or blocked then
                m.wander = nil
                setAnim(m, "stance")
            end
        else
            m.lookT = (m.lookT or (2 + (m.uid % 7) * 0.9)) - dt
            if m.lookT <= 0 then
                local h = (m.uid * 7919 + floor(t * 3)) % 997
                m.lookT = 4 + (h % 60) / 10
                if h % 5 < 2 and AMBLE[m.def.id] and m.rarity ~= 3 and not m.named and abs(dx) < 16 and abs(dy) < 16 then
                    wanderFrom(self, m, h)
                end
                if not m.wander then
                    local a = math.atan(m.fy or 1, m.fx or 0) + (h / 997 - 0.5) * 2.4
                    m.fx, m.fy = cos(a), sin(a)
                    m.face = G.FaceRow(m.fx, m.fy)
                end
            end
        end
        m.wakeT = m.wakeT - dt
        if m.wakeT <= 0 then
            m.wakeT = 0.4
            -- (it notices a hero about the edge of the hero's light, not off the screen's top: at
            -- nine and a half tiles packs the hero had not yet seen came running, one after another)
            if not p.dead and abs(dx) < 7.5 and abs(dy) < 7.5 and dx * dx + dy * dy < 7.5 * 7.5
                and self.zone.map:los(m.x, m.y, p.x, p.y) then
                self:Wake(m)
            end
        end
        return
    end
    -- (woken mid-amble: its walk ends where it stands)
    if m.wander then
        m.wander = nil
        setAnim(m, "stance")
    end
    if p.dead or m.stunUntil > t then
        setAnim(m, "stance")
        return
    end
    -- (reeling from a heavy blow: see G:Hit)
    if (m.flinchUntil or 0) > t then return end
    local slow = 1
    if m.chillUntil > t then slow = 0.65 end
    if m.slowUntil > t then slow = slow * 0.5 end
    -- Zeal: a third faster in step and blow.
    if (m.auraUntil or 0) > t and m.auraKind == "zeal" then slow = slow * 1.35 end
    local sdt = dt * slow
    m.atkCd = m.atkCd - sdt
    local act = m.act
    if act then
        act.t = act.t - sdt
        if act.t <= 0 then
            m.act = nil
            act.fn(self, m)
        end
        return
    end
    AI[m.def.ai](self, m, sdt, sqrt(dx * dx + dy * dy))
end

local awake = {}

function G:UpdateMonsters(dt)
    local zone = self.zone
    local list, map = zone.monsters, zone.map
    local n, bodies = 0, 0
    for k = 1, #list do if list[k].dead then bodies = bodies + 1 end end
    local i = 1
    while i <= #list do
        local m = list[i]
        if m.dead then
            m.deadT = m.deadT + dt
            m.animT = m.animT + dt
            -- (the killing blow's flash fades as any other: a body lay glowing red for half a minute)
            if m.hitFlash > 0 then m.hitFlash = m.hitFlash - dt end
            knockback(self, m, dt)
            -- The fallen lie where they fell for half a minute, at most forty of them (oldest go first).
            if m.deadT > 30 or (bodies > 40 and m.deadT > 2) then
                table.remove(list, i)
                bodies = bodies - 1
            else
                i = i + 1
            end
        else
            self:UpdateMonster(m, dt)
            if m.awake and not m.dead then
                n = n + 1
                awake[n] = m
            end
            i = i + 1
        end
    end
    for k = n + 1, #awake do awake[k] = nil end
    -- Keep awake monsters from stacking on top of each other.
    for a = 1, n - 1 do
        local ma = awake[a]
        for b = a + 1, n do
            local mb = awake[b]
            local dx, dy = mb.x - ma.x, mb.y - ma.y
            if abs(dx) < 1.3 and abs(dy) < 1.3 then
                local rr = (ma.r + mb.r) * 0.9
                local d2 = dx * dx + dy * dy
                if d2 < rr * rr and d2 > 0.000001 then
                    local d = sqrt(d2)
                    local push = (rr - d) * 0.5
                    local ux, uy = dx / d * push, dy / d * push
                    if not ma.dash and map:canFit(ma.x - ux, ma.y - uy, 0.25) then ma.x, ma.y = ma.x - ux, ma.y - uy end
                    if not mb.dash and map:canFit(mb.x + ux, mb.y + uy, 0.25) then mb.x, mb.y = mb.x + ux, mb.y + uy end
                end
            end
        end
    end
    -- Nor stand inside the hero: one walked into gives way, most of the way, and the hero slides
    -- round its body instead of passing through it (a boss or a giant hardly gives at all; one
    -- against a wall not at all). A hero standing to fight is not shoved: the crowd round it
    -- gives way instead, or it was pushed out of its own reach.
    local p = self.player
    local walking = p.path ~= nil
    if not p.dead then
        for a = 1, n do
            local m = awake[a]
            local dx, dy = m.x - p.x, m.y - p.y
            if not m.dash and abs(dx) < 1.8 and abs(dy) < 1.8 then
                local rr = (m.r + p.r) * 0.9
                local d2 = dx * dx + dy * dy
                if d2 < rr * rr and d2 > 0.000001 then
                    local d = sqrt(d2)
                    local over = rr - d
                    local ux, uy = dx / d, dy / d
                    local give = not walking and 1 or (m.rarity == 3 or m.r >= 0.55) and 0.15 or 0.75
                    local mx, my = m.x + ux * over * give, m.y + uy * over * give
                    if map:canFit(mx, my, 0.25) then m.x, m.y = mx, my else give = 0 end
                    local back = walking and over * (1 - give) or 0
                    local px, py = p.x - ux * back, p.y - uy * back
                    if back > 0 and map:canFit(px, py, 0.25) then p.x, p.y = px, py end
                end
            end
        end
    end
    self.awakeCount = n
end
