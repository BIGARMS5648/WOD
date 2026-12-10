-- Ashen Abyss: player skill execution, projectiles and area effects.
local ADDON, ns = ...
local G = ns.Game
local floor, min, max, sqrt, abs, cos, sin = math.floor, math.min, math.max, math.sqrt, math.abs, math.cos, math.sin
local rng = ns.rng

-- A class's own share of damage. For those who fight at arm's length it grows with level
-- (ramp = { from level, per level, at most }): later foes shoot, flee and spread out, and every
-- one of them still has to be walked up to.
function G:ClassPower()
    local cls = ns.CLASSES[self.char.class]
    local p = cls.power or 1
    local ramp = cls.ramp
    if ramp then p = p + min(ramp[3], max(0, self.char.level - ramp[1]) * ramp[2]) end
    return p
end

-- Rolls a damage packet for the player's skill.
function G:SkillPacket(s, rank, mult)
    local st = self.player.st
    mult = (mult or s.mult(rank)) * self:SkillSynergy(s)
    -- power: a class's own share on top (those who must walk up to every foe hit harder).
    local base = rng:range(st.dmgMin, st.dmgMax) * mult * (1 + st.dmgPct / 100) * self:ClassPower()
    local pkt = { crit = st.crit + (s.critBonus or 0), critMult = st.critMult, acc = st.acc }
    local el = s.element or "phys"
    if el == "phys" then
        pkt.phys = base
        -- (bone and rot conjured by the grave-warden are spells: they do not miss, as Diablo II's bone
        -- spells do not; a blade or an arrow is an attack, rolled against the foe's defense)
        pkt.attack = not s.spell
    else
        pkt[el] = base * (1 + (st.elemPct + st[el .. "Pct"]) / 100)
    end
    local k = min(1, mult)
    if st.addFire > 0 then pkt.fire = (pkt.fire or 0) + st.addFire * k * (1 + (st.elemPct + st.firePct) / 100) end
    if st.addCold > 0 then
        pkt.cold = (pkt.cold or 0) + st.addCold * k * (1 + (st.elemPct + st.coldPct) / 100)
        pkt.chill = 1
    end
    if st.addLight > 0 then pkt.light = (pkt.light or 0) + st.addLight * k * (1 + (st.elemPct + st.lightPct) / 100) end
    if st.addPoison > 0 then pkt.poison = (pkt.poison or 0) + st.addPoison * k * (1 + (st.elemPct + st.poisonPct) / 100) end
    local avg = (st.dmgMin + st.dmgMax) / 2 * (1 + st.dmgPct / 100) * self:ClassPower()
    if s.poison then
        pkt.poison = (pkt.poison or 0) + avg * s.poison(rank) * (1 + (st.elemPct + st.poisonPct) / 100)
        pkt.poisonDur = 4
    end
    if s.bleed then pkt.bleed = avg * s.bleed(rank) end
    if s.chill then pkt.chill = max(pkt.chill or 0, s.chill) end
    if s.stun then pkt.stun = (type(s.stun) == "function") and s.stun(rank) or s.stun end
    -- (magic: the physical part passes through a physical resistance or immunity)
    if s.magic then pkt.magic = true end
    return pkt
end

local function scaled(pkt, f)
    local out = {}
    for k, v in pairs(pkt) do out[k] = v end
    for _, k in ipairs({ "phys", "fire", "cold", "light", "poison", "bleed" }) do
        if out[k] then out[k] = out[k] * f end
    end
    return out
end

local BURST = { fire = "fire_burst", cold = "cold_burst", light = "void_burst", poison = "poison_burst", phys = "hit" }
local BLAST_SOUND = { fire = "boom", cold = "frost", light = "shock", poison = "curse", phys = "quake" }

function G:NearestMonster(x, y, radius, pred)
    local best, bd
    local list = self.zone.monsters
    for i = 1, #list do
        local m = list[i]
        if not m.dead and (not pred or pred(m)) then
            local dx, dy = m.x - x, m.y - y
            local d = dx * dx + dy * dy
            if d <= radius * radius and (not bd or d < bd) then best, bd = m, d end
        end
    end
    return best, bd and sqrt(bd)
end

-- The point a skill is aimed at, no farther than `range` from the player.
local function aim(self, act, range)
    local p = self.player
    local tx, ty = act.tx, act.ty
    if act.target and not act.target.dead then tx, ty = act.target.x, act.target.y end
    local dx, dy = tx - p.x, ty - p.y
    local d = sqrt(dx * dx + dy * dy)
    if range and d > range then dx, dy = dx / d * range, dy / d * range end
    return p.x + dx, p.y + dy
end

function G:FireSkill(act)
    local s, rank, p = act.skill, act.rank, self.player
    local map = self.zone.map
    local kind = s.kind
    local el = s.element or "phys"
    local color = ns.ELEMENT_COLORS[el]

    if kind == "melee" then
        local reach = (s.reach or 1.7)
        local tgt = act.target
        if tgt and not tgt.dead then
            local dx, dy = tgt.x - p.x, tgt.y - p.y
            local rr = reach + tgt.r + 0.8
            if dx * dx + dy * dy > rr * rr then tgt = nil end
        else
            tgt = nil
        end
        if not tgt then
            tgt = self:NearestMonster(p.x + p.fx * 0.8, p.y + p.fy * 0.8, reach + 0.3)
        end
        self:Fx({ type = "slash", x = p.x + p.fx * 0.9, y = p.y + p.fy * 0.9, lift = 0.5, dx = p.fx, dy = p.fy, size = 2.4 })
        for _ = 1, s.hits or 1 do
            if not tgt or tgt.dead then break end
            local pkt = self:SkillPacket(s, rank)
            pkt.melee = true
            -- Finishers hit wounded enemies twice as hard.
            if s.execute and tgt.life < tgt.maxLife * s.execute then pkt = scaled(pkt, 2) end
            -- Openers hit the unhurt twice as hard.
            if s.opener and tgt.life > tgt.maxLife * s.opener then pkt = scaled(pkt, 2) end
            self:Hit(p, tgt, pkt)
            self:Fx({ type = "burst", key = "hit", x = tgt.x, y = tgt.y, lift = 0.5, size = 1.6 })
            if s.arc and s.arc > 0 then
                local list = self.zone.monsters
                for i = 1, #list do
                    local m = list[i]
                    if m ~= tgt and not m.dead then
                        local dx, dy = m.x - p.x, m.y - p.y
                        local rr = reach + m.r + 0.4
                        if dx * dx + dy * dy <= rr * rr and (dx * p.fx + dy * p.fy) > -0.2 then
                            local side = scaled(self:SkillPacket(s, rank), s.arc)
                            side.melee = true
                            self:Hit(p, m, side)
                        end
                    end
                end
            end
        end

    elseif kind == "spin" then
        self:Fx({ type = "spin", follow = p, size = s.radius * 2.2, dur = 0.45 })
        for _ = 1, s.hits or 1 do
            self:AreaHit(p.x, p.y, s.radius, nil, function()
                local pkt = self:SkillPacket(s, rank)
                pkt.melee = true
                return pkt
            end)
        end

    elseif kind == "charge" or kind == "slam" or kind == "leap" then
        if kind == "leap" then
            -- Vault to the chosen spot (or the nearest footing), then strike around it.
            local gx, gy = aim(self, act, s.range or 8)
            local wx, wy = map:nearestWalkable(floor(gx), floor(gy), 3)
            if wx then
                if map:canFit(gx, gy, 0.3) then p.x, p.y = gx, gy else p.x, p.y = wx + 0.5, wy + 0.5 end
                p.path = nil
                self:UpdateVision(true)
            end
        end
        local r = s.radius
        self:Fx({ type = "burst", key = "quake", x = p.x, y = p.y, size = r * 2.6, dur = 0.55 })
        self:Fx({ type = "shock", x = p.x, y = p.y, size = r * 2.2, color = { 1, 0.8, 0.5 } })
        self:Sound("quake")
        self:AreaHit(p.x, p.y, r, nil, function()
            local pkt = self:SkillPacket(s, rank)
            pkt.melee = true
            return pkt
        end)

    elseif kind == "wave" then
        -- A row of delayed blasts marching away from the player.
        local tx, ty = aim(self, act)
        local dx, dy = tx - p.x, ty - p.y
        local d = sqrt(dx * dx + dy * dy)
        if d < 0.01 then dx, dy, d = p.fx, p.fy, 1 end
        dx, dy = dx / d, dy / d
        for i = 1, s.count(rank) do
            local x, y = p.x + dx * s.step * i, p.y + dy * s.step * i
            if map:opaque(floor(x), floor(y)) then break end
            self:AddBlast(x, y, s.radius, 0.1 + 0.12 * i, self:SkillPacket(s, rank), p, "explosion")
        end

    elseif kind == "buff" then
        if s.dur then
            local b = { untilT = self.time + s.dur, mods = s.buff and s.buff(rank, self.char.level) or {} }
            p.buffs[s.id] = b
            self:Recalc()
            -- A barrier is a share of full life, taken after the buff's own bonuses.
            if s.shield then b.shield = floor(p.st.maxLife * s.shield(rank) / 100) end
        end
        if s.heal then
            local share = 1
            -- Devouring the dead: up to three corpses, the second and third half as much again.
            if s.corpse == "feast" then
                local bodies = self:Corpses(p.x, p.y, ns.CORPSE_REACH)
                local eaten = min(3, #bodies)
                for j = 1, eaten do self:ConsumeCorpse(bodies[j]) end
                share = 1 + 0.5 * max(0, eaten - 1)
            end
            local n = floor(p.st.maxLife * s.heal(rank) / 100 * share)
            p.life = min(p.st.maxLife, p.life + n)
            self:Text(p.x, p.y, "+" .. n, 0.3, 1, 0.4, false, 1.3)
            self:Fx({ type = "burst", key = "mend", x = p.x, y = p.y, size = 2.6, dur = 0.7 })
        end
        self:Fx({ type = "burst", key = "gold_burst", x = p.x, y = p.y, lift = 0.5, size = 3.5 })
        self:Fx({ type = "loop", key = "ring", follow = p, dur = 1.2, size = 2.6,
            color = s.shield and { 0.5, 0.75, 1 } or (s.heal and { 0.4, 1, 0.5 } or { 1, 0.8, 0.3 }) })

    elseif kind == "aura" then
        -- Swearing the oath in force again lets it go; any other replaces it.
        local char = self.char
        if char.aura == s.id then char.aura = nil else char.aura = s.id end
        self.auraT = 1
        self:Recalc()
        self:Fx({ type = "burst", key = "gold_burst", x = p.x, y = p.y, lift = 0.5, size = 3.5 })
        self:Fx({ type = "shock", x = p.x, y = p.y, size = 5, color = { 1, 0.85, 0.4 } })

    elseif kind == "minion" then
        self:Summon(s, rank)

    elseif kind == "curse" then
        -- Marks enemies in an area: they take more damage, deal less, or both.
        local x, y = p.x, p.y
        if not s.self then x, y = aim(self, act, s.range or 9) end
        local untilT = self.time + s.dur
        local vuln = s.vuln and s.vuln(rank) / 100
        local weak = s.weak and math.min(0.75, s.weak(rank) / 100)
        local list = self.zone.monsters
        for i = 1, #list do
            local m = list[i]
            if not m.dead then
                local dx, dy = m.x - x, m.y - y
                local rr = s.radius + m.r
                if dx * dx + dy * dy <= rr * rr then
                    if vuln and (vuln >= (m.vuln or 0) or (m.vulnUntil or 0) < self.time) then
                        m.vuln, m.vulnUntil = vuln, untilT
                    end
                    if weak and (weak >= (m.weak or 0) or (m.weakUntil or 0) < self.time) then
                        m.weak, m.weakUntil = weak, untilT
                    end
                    if s.slow then m.slowUntil = math.max(m.slowUntil or 0, untilT) end
                end
            end
        end
        local c = vuln and { 0.85, 0.4, 1 } or { 0.6, 0.6, 0.65 }
        self:Fx({ type = "shock", x = x, y = y, size = s.radius * 2.2, color = c })
        self:Fx({ type = "burst", key = "sigil", x = x, y = y, size = s.radius * 2.2, color = c, dur = 0.7 })

    elseif kind == "nova" then
        self:Sound(BLAST_SOUND[el] or "boom")
        if el == "fire" then
            self:Fx({ type = "burst", key = "blast", x = p.x, y = p.y, size = s.radius * 2.6, dur = 0.6 })
        elseif el == "cold" then
            for n = 0, 5 do
                local a = n * 1.047
                self:Fx({ type = "burst", key = "frost", x = p.x + cos(a) * s.radius * 0.6, y = p.y + sin(a) * s.radius * 0.6,
                    size = 1.8, dur = 0.7 })
            end
        end
        self:Fx({ type = "burst", key = BURST[el] or "hit", x = p.x, y = p.y, lift = 0.3, size = s.radius * 2.6 })
        self:Fx({ type = "shock", x = p.x, y = p.y, size = s.radius * 2.2, color = color })
        self:AreaHit(p.x, p.y, s.radius, nil, function()
            return self:SkillPacket(s, rank)
        end)

    elseif kind == "proj" then
        local count = (s.count and s.count(rank) or 1) + ((s.ring and 0) or p.st.extraProj)
        local tx, ty = aim(self, act)
        local base = math.atan2(ty - p.y, tx - p.x)
        local spread = s.ring and (6.2832 / count) or (s.spread or 0.12)
        for k = 1, count do
            local a = base + (k - (count + 1) / 2) * spread
            self:SpawnProjectile({
                x = p.x, y = p.y, vx = cos(a) * s.speed, vy = sin(a) * s.speed, r = 0.25,
                life = (s.range or 9) / s.speed + 0.15, side = 1, pkt = self:SkillPacket(s, rank), fx = s.fx or "arrow",
                element = el, splash = s.splash, pierce = s.pierceAll and 100 or min(100, p.st.pierce + (s.pierceBase or 0)),
            })
        end

    elseif kind == "chain" then
        local tx, ty = act.tx, act.ty
        local tgt = act.target
        if not tgt or tgt.dead then tgt = self:NearestMonster(tx, ty, 3.5) end
        local hit = {}
        local fx, fy = p.x, p.y
        local jumps = s.jumps(rank)
        local n = 0
        while tgt and n < jumps do
            n = n + 1
            hit[tgt.uid] = true
            local bc = s.beam or { 0.75, 0.85, 1 }
            self:Fx({ type = "beam", x0 = fx, y0 = fy, x1 = tgt.x, y1 = tgt.y, lift = 0.6, color = bc })
            self:Fx({ type = "burst", key = s.beam and "hit" or "void_burst", x = tgt.x, y = tgt.y, lift = 0.5, size = 1.8, color = bc })
            local dealt = self:Hit(p, tgt, self:SkillPacket(s, rank))
            if s.steal and dealt and dealt > 0 then
                p.life = min(p.st.maxLife, p.life + dealt * s.steal)
            end
            fx, fy = tgt.x, tgt.y
            tgt = self:NearestMonster(fx, fy, 4.5, function(m)
                return not hit[m.uid] and map:los(fx, fy, m.x, m.y)
            end)
        end

    elseif kind == "blink" then
        local gx, gy = aim(self, { tx = act.tx, ty = act.ty }, s.range or 8)
        local wx, wy = map:nearestWalkable(floor(gx), floor(gy), 3)
        if wx then
            self:Fx({ type = "burst", key = "fire_burst", x = p.x, y = p.y, lift = 0.4, size = 2.6 })
            if map:canFit(gx, gy, 0.3) then p.x, p.y = gx, gy else p.x, p.y = wx + 0.5, wy + 0.5 end
            p.path = nil
            self:Fx({ type = "burst", key = "fire_burst", x = p.x, y = p.y, lift = 0.4, size = 2.6 })
            self:UpdateVision(true)
        end

    elseif kind == "meteor" then
        local x, y = aim(self, act, s.range or 10)
        local e = self:AddBlast(x, y, s.radius, s.delay, self:SkillPacket(s, rank), p, (el == "phys") and "explosion" or nil)
        e.meteor = (el == "fire" or el == "phys")

    elseif kind == "barrage" then
        -- Many small blasts scattered over an area, one after another.
        local x, y = aim(self, act, s.range or 9)
        local n = s.count(rank)
        for i = 1, n do
            local a, d = rng:next() * 6.2832, sqrt(rng:next()) * s.area
            local bx, by = x + cos(a) * d, y + sin(a) * d
            if not map:opaque(floor(bx), floor(by)) then
                local e = self:AddBlast(bx, by, s.radius, 0.25 + s.over * (i - 1) / n, self:SkillPacket(s, rank), p,
                    (el == "phys") and "hit" or nil)
                e.meteor = (el == "fire")
                e.quiet = true
            end
        end

    elseif kind == "sentry" then
        -- A stationary helper that keeps firing at whatever comes near. One per skill.
        local x, y = aim(self, act, s.range or 8)
        local list = self.zone.effects
        for i = 1, #list do
            if list[i].kind == "sentry" and list[i].skill == s then list[i].untilT = 0 end
        end
        list[#list + 1] = {
            kind = "sentry", uid = self:NextUid(), x = x, y = y, untilT = self.time + s.dur, total = s.dur,
            next = 0.3, side = 1, skill = s, rank = rank, color = color, r = 0.6,
        }
        self:Fx({ type = "burst", key = BURST[el] or "hit", x = x, y = y, lift = 0.5, size = 2.4 })

    elseif kind == "zone" then
        local x, y = aim(self, { tx = act.tx, ty = act.ty, target = act.target }, s.range or 8)
        self.zone.effects[#self.zone.effects + 1] = {
            kind = "zone", uid = self:NextUid(), x = x, y = y, r = s.radius,
            untilT = self.time + s.dur, total = s.dur, tick = 0.5, next = 0.1, slow = s.slow, side = 1,
            skill = s, rank = rank, color = (el == "phys") and { 0.6, 0.9, 0.4 } or color,
        }
    end
    self.dirty.hud = true
end

---------------------------------------------------------------------------
-- Projectiles
---------------------------------------------------------------------------
function G:SpawnProjectile(pr)
    pr.uid = self:NextUid()
    pr.hit = {}
    pr.t = 0
    local list = self.zone.projs
    list[#list + 1] = pr
    return pr
end

function G:UpdateProjectiles(dt)
    local zone = self.zone
    local list, map, p = zone.projs, zone.map, self.player
    local monsters = zone.monsters
    local i = 1
    while i <= #list do
        local pr = list[i]
        local dead = false
        pr.t = pr.t + dt
        for _ = 1, 2 do
            pr.x = pr.x + pr.vx * dt * 0.5
            pr.y = pr.y + pr.vy * dt * 0.5
            if map:opaque(floor(pr.x), floor(pr.y)) then
                dead = true
                if pr.splash and pr.side == 1 then
                    self:AreaHit(pr.x, pr.y, pr.splash, scaled(pr.pkt, 0.5))
                end
                self:Fx({ type = "burst", key = BURST[pr.element] or "hit", x = pr.x, y = pr.y, lift = 0.5, size = pr.splash and 3 or 1.4 })
                break
            end
            if pr.side == 1 then
                for j = 1, #monsters do
                    local m = monsters[j]
                    if not m.dead and not pr.hit[m.uid] then
                        local dx, dy = m.x - pr.x, m.y - pr.y
                        if abs(dx) < 1.6 and abs(dy) < 1.6 then
                            local rr = m.r + pr.r + 0.1
                            if dx * dx + dy * dy <= rr * rr then
                                pr.hit[m.uid] = true
                                self:Hit(p, m, pr.pkt)
                                if pr.splash then
                                    local sp = scaled(pr.pkt, 0.5)
                                    sp.proc = true
                                    self:AreaHit(pr.x, pr.y, pr.splash, sp)
                                end
                                self:Fx({ type = "burst", key = BURST[pr.element] or "hit", x = pr.x, y = pr.y, lift = 0.5,
                                    size = pr.splash and 3 or 1.5 })
                                if not (pr.pierce and pr.pierce > 0 and rng:next() * 100 < pr.pierce) then dead = true end
                                break
                            end
                        end
                    end
                end
            elseif not p.dead then
                local dx, dy = p.x - pr.x, p.y - pr.y
                local rr = p.r + pr.r
                if dx * dx + dy * dy <= rr * rr then
                    self:Hit(pr.owner, p, pr.pkt)
                    self:Fx({ type = "burst", key = BURST[pr.element] or "hit", x = pr.x, y = pr.y, lift = 0.5, size = 1.5 })
                    dead = true
                end
            end
            if dead then break end
        end
        pr.life = pr.life - dt
        if pr.life <= 0 then dead = true end
        if dead then table.remove(list, i) else i = i + 1 end
    end
end

---------------------------------------------------------------------------
-- Area effects
---------------------------------------------------------------------------
local function packetElement(pkt)
    if pkt.fire then return "fire" end
    if pkt.cold then return "cold" end
    if pkt.light then return "light" end
    if pkt.poison then return "poison" end
    return "phys"
end

function G:AddBlast(x, y, r, delay, pkt, owner, fxKey, chill)
    if chill then pkt.chill = chill end
    local el = packetElement(pkt)
    local e = {
        kind = "blast", uid = self:NextUid(), x = x, y = y, r = r, t = delay, total = delay,
        side = (owner == self.player) and 1 or 2, pkt = pkt, owner = owner,
        fxKey = fxKey or ((el == "phys") and "explosion" or BURST[el]), color = ns.ELEMENT_COLORS[el],
    }
    local list = self.zone.effects
    list[#list + 1] = e
    return e
end

function G:UpdateEffects(dt)
    local list, p = self.zone.effects, self.player
    local i = 1
    while i <= #list do
        local e = list[i]
        local done = false
        if e.kind == "blast" then
            e.t = e.t - dt
            if e.t <= 0 then
                done = true
                local bel = packetElement(e.pkt)
                self:Fx({ type = "burst", key = e.fxKey, x = e.x, y = e.y, lift = 0.2, size = e.r * 2.7 })
                -- What it is made of shows: a bolt from the sky, spikes of ice, a ring of fire, broken ground.
                if bel == "light" then
                    self:Fx({ type = "burst", key = "strike", x = e.x, y = e.y, size = 2.4, dur = 0.4 })
                elseif bel == "cold" then
                    self:Fx({ type = "burst", key = "frost", x = e.x, y = e.y, size = max(1.6, e.r * 1.3), dur = 0.7 })
                elseif bel == "fire" and not e.quiet then
                    self:Fx({ type = "burst", key = "blast", x = e.x, y = e.y, size = e.r * 2.6, dur = 0.55 })
                elseif bel == "phys" and not e.quiet and e.side == 1 then
                    self:Fx({ type = "burst", key = "spikes", x = e.x, y = e.y, size = max(1.2, e.r * 0.9), dur = 0.6 })
                end
                self:Sound(BLAST_SOUND[bel] or "boom")
                if not e.quiet then self:Fx({ type = "shock", x = e.x, y = e.y, size = e.r * 2.1, color = e.color }) end
                if e.side == 1 then
                    self:AreaHit(e.x, e.y, e.r, e.pkt)
                elseif not p.dead then
                    local dx, dy = p.x - e.x, p.y - e.y
                    local rr = e.r + 0.15
                    if dx * dx + dy * dy <= rr * rr then self:Hit(e.owner, p, e.pkt) end
                end
            end
        elseif e.kind == "zone" then
            if self.time >= e.untilT then
                done = true
            else
                e.next = e.next - dt
                if e.next <= 0 then
                    e.next = e.tick
                    local s, rank, t = e.skill, e.rank, self.time
                    self:AreaHit(e.x, e.y, e.r, nil, function(m)
                        if e.slow then m.slowUntil = max(m.slowUntil or 0, t + 0.7) end
                        local pkt = self:SkillPacket(s, rank)
                        pkt.attack = nil
                        pkt.proc = true
                        return pkt
                    end)
                end
            end
        elseif e.kind == "sentry" then
            if self.time >= e.untilT then
                done = true
            else
                e.next = e.next - dt
                if e.next <= 0 then
                    local s, map = e.skill, self.zone.map
                    e.next = s.rate
                    local tgt = self:NearestMonster(e.x, e.y, s.reach, function(m) return map:los(e.x, e.y, m.x, m.y) end)
                    if tgt then
                        local pkt = self:SkillPacket(s, e.rank)
                        pkt.proc = true
                        if s.bolt then
                            self:Fx({ type = "beam", x0 = e.x, y0 = e.y, x1 = tgt.x, y1 = tgt.y, lift = 1.4, color = { 0.75, 0.85, 1 } })
                            self:Fx({ type = "burst", key = "void_burst", x = tgt.x, y = tgt.y, lift = 0.5, size = 1.8, color = { 0.7, 0.85, 1 } })
                            self:Hit(p, tgt, pkt)
                        else
                            local dx, dy = tgt.x - e.x, tgt.y - e.y
                            local d = max(0.01, sqrt(dx * dx + dy * dy))
                            self:SpawnProjectile({
                                x = e.x, y = e.y, vx = dx / d * s.speed, vy = dy / d * s.speed, r = 0.25,
                                life = s.reach / s.speed + 0.3, side = 1, pkt = pkt, fx = s.fx or "arrow",
                                element = s.element or "phys",
                            })
                        end
                    end
                end
            end
        end
        if done then table.remove(list, i) else i = i + 1 end
    end
end

---------------------------------------------------------------------------
-- Companions: summoned allies that fight beside the hero. Monsters pay them no mind, so
-- they are purely extra damage; what they deal counts as the hero's.
---------------------------------------------------------------------------
function G:MinionCount(s)
    local n = 0
    for _, a in ipairs(self.allies) do
        if a.skill == s then n = n + 1 end
    end
    return n
end

function G:MinionCap(s, rank)
    local n = s.count(rank)
    -- Whatever raises the number of shades raises only the skills that already command several.
    if n > 1 and not s.dur then n = n + self.player.st.minionCap end
    return n
end

function G:Summon(s, rank)
    local p, map = self.player, self.zone.map
    -- Companions of one group exclude one another: calling one sends the others home.
    if s.group then
        local i = 1
        while i <= #self.allies do
            local a = self.allies[i]
            if a.skill ~= s and a.skill.group == s.group then
                self:Fx({ type = "burst", key = "void_burst", x = a.x, y = a.y, lift = 0.4, size = 1.8,
                          color = a.tint })
                table.remove(self.allies, i)
            else
                i = i + 1
            end
        end
    end
    local limit = self:MinionCap(s, rank)
    local n = min(s.summon or 1, limit)
    -- Raised from the dead: each one needs a corpse near the hero, and rises where it lay.
    local corpses
    if s.corpse then
        corpses = self:Corpses(p.x, p.y, ns.CORPSE_REACH)
        n = min(n, #corpses)
    end
    for i = 1, n do
        -- At the limit the oldest gives way.
        if self:MinionCount(s) >= limit then
            for i, a in ipairs(self.allies) do
                if a.skill == s then table.remove(self.allies, i); break end
            end
        end
        local x, y = p.x, p.y
        if corpses then
            local body = corpses[i]
            x, y = body.x, body.y
            self:ConsumeCorpse(body)
        else
            for _ = 1, 10 do
                local nx, ny = p.x + rng:range(-1.6, 1.6), p.y + rng:range(-1.6, 1.6)
                if map:canFit(nx, ny, 0.3) then x, y = nx, ny; break end
            end
        end
        local a = {
            kind = "ally", uid = self:NextUid(), x = x, y = y, r = 0.3, skill = s, rank = rank,
            sprite = s.sprite, tint = s.tint, alpha = s.alpha or 1, scale = s.scale or 1,
            model = s.model, modelScale = s.modelScale,
            face = p.face, fx = 0, fy = 1, anim = "stance", animT = 0, next = 0.3 + rng:next() * 0.4,
            untilT = s.dur and (self.time + s.dur) or nil,
        }
        self.allies[#self.allies + 1] = a
        self:Fx({ type = "burst", key = "void_burst", x = x, y = y, lift = 0.4, size = 2.2, color = s.tint })
    end
end

local function allyStep(self, a, tx, ty, step)
    local map = self.zone.map
    local dx, dy = tx - a.x, ty - a.y
    local d = sqrt(dx * dx + dy * dy)
    if d < 0.01 then return end
    dx, dy = dx / d, dy / d
    local nx, ny = a.x + dx * step, a.y + dy * step
    if map:canFit(nx, ny, 0.25) then a.x, a.y = nx, ny
    elseif map:canFit(nx, a.y, 0.25) then a.x = nx
    elseif map:canFit(a.x, ny, 0.25) then a.y = ny end
    a.fx, a.fy = dx, dy
    if a.anim ~= "run" then a.anim, a.animT = "run", 0 end
end

-- Moves a companion toward a point the way a person would: straight when the way is clear,
-- otherwise along a path round the walls (found again every half second or when the goal moves).
local function allyMove(self, a, tx, ty, step)
    local map = self.zone.map
    if map:walkLine(a.x, a.y, tx, ty, 0.25) then
        a.path = nil
        allyStep(self, a, tx, ty, step)
        return
    end
    local gx, gy = floor(tx), floor(ty)
    if not a.path or (a.pathT or 0) < self.time or a.pathGX ~= gx or a.pathGY ~= gy then
        local path = map:findPath(a.x, a.y, tx, ty, 2500)
        a.path = path and #path > 0 and map:smoothPath(a.x, a.y, path) or nil
        a.pathI, a.pathT, a.pathGX, a.pathGY = 1, self.time + 0.5, gx, gy
    end
    local path = a.path
    if not path then
        allyStep(self, a, tx, ty, step)
        return
    end
    local wp = path[a.pathI]
    while wp and (wp.x - a.x) ^ 2 + (wp.y - a.y) ^ 2 < 0.09 do
        a.pathI = a.pathI + 1
        wp = path[a.pathI]
    end
    if not wp then
        a.path = nil
        allyStep(self, a, tx, ty, step)
        return
    end
    allyStep(self, a, wp.x, wp.y, step)
end

-- A companion's blow or shot lands a moment into its swing, where its model strikes (the swing
-- drawn to meet it: see impactK in render/heroes.js), not as the swing begins. If what it swung
-- at has fallen meanwhile, it lands on the nearest other foe in its reach; with none there, or
-- (a blow) knocked out of its reach, it is lost, and the next comes as soon as there is a foe.
local ALLY_WINDUP = 0.25
local function allyStrike(self, a)
    local tgt, p, s, zone = a.blow.tgt, self.player, a.skill, a.blow.zone
    a.blow = nil
    if zone ~= self.zone then return end
    if tgt.dead or tgt.gone then
        tgt = self:NearestMonster(a.x, a.y, s.reach + 0.6, function(m) return m.awake and not m.gone end)
        if not tgt then a.next = min(a.next, 0); return end
        a.target = tgt
    end
    local st = p.st
    local dx, dy = tgt.x - a.x, tgt.y - a.y
    local d = sqrt(dx * dx + dy * dy)
    if not s.ranged and d > s.reach + tgt.r + 0.8 then a.next = min(a.next, 0); return end
    if d > 0.01 then a.fx, a.fy = dx / d, dy / d end
    local pkt = a.hire and self:MercPacket(s) or self:SkillPacket(s, a.rank)
    for _, k in ipairs({ "phys", "fire", "cold", "light", "poison", "bleed" }) do
        if pkt[k] then pkt[k] = pkt[k] * (1 + st.minionPct / 100) end
    end
    pkt.proc, pkt.attack = true, nil
    -- The hireling's own skills: a burning arrow, a split shot, a stunning bash.
    local fxKey, el, fan = s.fx or "arrow", s.element or "phys", nil
    if a.hire then
        a.shots = (a.shots or 0) + 1
        local ml = self:Merc() and self:Merc().level or 1
        if s.id == "archer" and a.shots % 4 == 0 then
            pkt.fire = (pkt.fire or 0) + (pkt.phys or 0) * 0.9
            pkt.phys = (pkt.phys or 0) * 0.6
            fxKey, el = "fire_orb", "fire"
        elseif s.id == "archer" and ml >= 12 and a.shots % 6 == 0 then
            fan = 3
        elseif s.id == "guard" and a.shots % 4 == 0 and tgt.rarity < 3 then
            pkt.phys = (pkt.phys or 0) * 1.5
            pkt.stun = max(pkt.stun or 0, 1.0)
            self:Fx({ type = "shock", x = tgt.x, y = tgt.y, size = 2.4, color = { 1, 0.85, 0.5 } })
        end
    end
    if s.ranged then
        for k = 1, fan or 1 do
            local ang = math.atan2(a.fy, a.fx) + ((fan and (k - 2) * 0.2) or 0)
            self:SpawnProjectile({
                x = a.x, y = a.y, vx = math.cos(ang) * 16, vy = math.sin(ang) * 16, r = 0.25, life = s.reach / 16 + 0.3, side = 1,
                pkt = (k == 1) and pkt or scaled(pkt, 1), fx = fxKey, element = el, splash = s.splash,
            })
        end
    else
        -- A companion in its face keeps an ordinary monster busy for a moment (not
        -- again for a while, and never a boss).
        if (tgt.heldT or 0) < self.time and tgt.rarity < 2 then
            pkt.stun = max(pkt.stun or 0, 0.7)
            tgt.heldT = self.time + 2.6
        end
        local dealt = self:Hit(p, tgt, pkt)
        -- A hireling's gear may leech life from what it strikes.
        if a.hire and dealt and dealt > 0 then
            local mc, ms = self:Merc(), self:MercStats()
            if ms.leech > 0 then mc.life = min(ms.maxLife, mc.life + dealt * ms.leech / 100) end
        end
        self:Fx({ type = "burst", key = "hit", x = tgt.x, y = tgt.y, lift = 0.5, size = 1.4 })
        if s.splash then
            local side = scaled(pkt, 0.6)
            self:AreaHit(tgt.x, tgt.y, s.splash, nil, function(m) return (m ~= tgt) and side or { proc = true } end)
        end
    end
end

function G:UpdateAllies(dt)
    local list = self.allies
    if not list or #list == 0 then self.regroup = nil; return end
    local p, map, zone = self.player, self.zone.map, self.zone
    if self.regroup then
        self.regroup = nil
        for _, a in ipairs(list) do a.x, a.y, a.target = p.x, p.y, nil end
    end
    local st = p.st
    local haste = 1 + st.minionHaste / 100
    local i = 1
    while i <= #list do
        local a = list[i]
        local s = a.skill
        a.animT = a.animT + dt
        a.next = a.next - dt
        if a.blow then
            a.blow.t = a.blow.t - dt
            if a.blow.t <= 0 then allyStrike(self, a) end
        end
        if a.hire then
            -- The hireling mends slowly (a hundredth of its life a second, more with gear that heals).
            local mc, ms = self:Merc(), self:MercStats()
            if mc and ms then mc.life = min(ms.maxLife, (mc.life or ms.maxLife) + (ms.maxLife * 0.01 + ms.lifeRegen) * dt) end
            if a.hitFlash and a.hitFlash > 0 then a.hitFlash = a.hitFlash - dt end
        end
        if (a.untilT and self.time >= a.untilT) or p.dead then
            self:Fx({ type = "burst", key = "void_burst", x = a.x, y = a.y, lift = 0.4, size = 1.8, color = a.tint })
            table.remove(list, i)
        else
            local dxp, dyp = p.x - a.x, p.y - a.y
            local dp = sqrt(dxp * dxp + dyp * dyp)
            if dp > 13 then
                -- Left too far behind: appears at the hero's side.
                a.x, a.y, a.target = p.x, p.y, nil
            end
            local tgt = a.target
            if tgt and (tgt.dead or tgt.gone) then tgt = nil end
            if not tgt and not zone.isTown and a.next <= 0.3 then
                -- Whatever is awake and nearest, as long as it is not far from the hero.
                -- Only what the hero or the companion can see: not something behind a wall.
                tgt = self:NearestMonster(a.x, a.y, 9, function(m)
                    local dx, dy = m.x - p.x, m.y - p.y
                    return m.awake and dx * dx + dy * dy < 121
                        and (map:los(p.x, p.y, m.x, m.y) or map:los(a.x, a.y, m.x, m.y))
                end)
            end
            a.target = tgt
            if tgt then
                local dx, dy = tgt.x - a.x, tgt.y - a.y
                local d = sqrt(dx * dx + dy * dy)
                local reach = s.reach + tgt.r
                -- The frost mystic bursts a ring of frost when foes crowd in.
                if a.hire and s.id == "mystic" then
                    a.novaCd = (a.novaCd or 3) - dt
                    if a.novaCd <= 0 and d < 3.6 then
                        a.novaCd = 7
                        local npkt = self:MercPacket(s)
                        npkt.cold = (npkt.cold or 0) * 1.3
                        npkt.chill, npkt.proc, npkt.attack = 2, true, nil
                        self:AddBlast(a.x, a.y, 3.6, 0.2, npkt, p, "frost")
                        self:Fx({ type = "shock", x = a.x, y = a.y, size = 7, color = { 0.6, 0.85, 1 } })
                    end
                end
                if d > reach or (s.ranged and not map:los(a.x, a.y, tgt.x, tgt.y)) then
                    local ox, oy = a.x, a.y
                    allyMove(self, a, tgt.x, tgt.y, s.speed * dt)
                    -- Not getting anywhere: give the target up and go back to the hero.
                    if (a.x - ox) ^ 2 + (a.y - oy) ^ 2 < (s.speed * dt * 0.2) ^ 2 then
                        a.stuck = (a.stuck or 0) + dt
                    else
                        a.stuck = max(0, (a.stuck or 0) - dt * 0.5)
                    end
                    if a.stuck > 1.5 then a.target, a.stuck, a.path = nil, 0, nil end
                else
                    a.stuck = 0
                    a.fx, a.fy = dx / max(d, 0.01), dy / max(d, 0.01)
                    if a.next <= 0 then
                        a.next = (a.hire and self:MercStats().rate or s.rate) / haste
                        a.anim, a.animT = "attack", 0
                        -- (a blow still pending from the swing before lands first)
                        if a.blow then allyStrike(self, a) end
                        a.blow = { t = ALLY_WINDUP, tgt = tgt, zone = self.zone }
                    elseif a.anim == "run" then
                        a.anim, a.animT = "stance", 0
                    end
                end
            elseif dp > 2.6 then
                allyMove(self, a, p.x, p.y, max(s.speed, p.st.moveSpeed * 1.05) * dt)
            elseif a.anim == "run" then
                a.anim, a.animT = "stance", 0
            end
            if a.anim == "attack" and a.animT > 0.45 then a.anim, a.animT = "stance", 0 end
            i = i + 1
        end
    end
end

-- The oath in force may burn what stands near, once a second.
function G:UpdateOath(dt)
    local p, zone = self.player, self.zone
    local oath = self.char.aura and ns.SKILLS[self.char.aura]
    if oath and oath.pulse and not zone.isTown and not p.dead then
        self.auraT = (self.auraT or 1) - dt
        if self.auraT <= 0 then
            self.auraT = 1
            local rank = self:SkillRank(oath.id)
            local pl = oath.pulse
            if rank > 0 then
                self:AreaHit(p.x, p.y, pl.radius, nil, function()
                    local pkt = self:SkillPacket({ element = pl.element, mult = pl.mult, id = oath.id }, rank)
                    pkt.proc, pkt.attack = true, nil
                    return pkt
                end)
            end
        end
    end
end
