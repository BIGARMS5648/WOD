-- Ashen Abyss: player skill execution, projectiles and area effects.
local ADDON, ns = ...
local G = ns.Game
local floor, min, sqrt, abs, cos, sin = math.floor, math.min, math.sqrt, math.abs, math.cos, math.sin
local rng = ns.rng

-- Rolls a damage packet for the player's skill.
function G:SkillPacket(s, rank, mult)
    local st = self.player.st
    mult = mult or s.mult(rank)
    local base = rng:range(st.dmgMin, st.dmgMax) * mult * (1 + st.dmgPct / 100)
    local pkt = { crit = st.crit, critMult = st.critMult, acc = st.acc }
    local el = s.element or "phys"
    if el == "phys" then
        pkt.phys = base
        pkt.attack = true
    else
        pkt[el] = base * (1 + st.elemPct / 100)
    end
    local k = min(1, mult) * (1 + st.elemPct / 100)
    if st.addFire > 0 then pkt.fire = (pkt.fire or 0) + st.addFire * k end
    if st.addCold > 0 then pkt.cold = (pkt.cold or 0) + st.addCold * k; pkt.chill = 1 end
    if st.addLight > 0 then pkt.light = (pkt.light or 0) + st.addLight * k end
    if st.addPoison > 0 then pkt.poison = (pkt.poison or 0) + st.addPoison * k end
    return pkt
end

local function scaled(pkt, f)
    local out = {}
    for k, v in pairs(pkt) do out[k] = v end
    for _, k in ipairs({ "phys", "fire", "cold", "light", "poison" }) do
        if out[k] then out[k] = out[k] * f end
    end
    return out
end

local BURST = { fire = "fire_burst", cold = "cold_burst", light = "void_burst", poison = "poison_burst", phys = "hit" }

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

function G:FireSkill(act)
    local s, rank, p = act.skill, act.rank, self.player
    local map = self.zone.map
    local kind = s.kind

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
        if tgt then
            local pkt = self:SkillPacket(s, rank)
            pkt.melee = true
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
        self:AreaHit(p.x, p.y, s.radius, nil, function()
            local pkt = self:SkillPacket(s, rank)
            pkt.melee = true
            return pkt
        end)

    elseif kind == "charge" or kind == "slam" then
        local r = s.radius
        self:Fx({ type = "burst", key = "explosion", x = p.x, y = p.y, size = r * 2.4, color = { 1, 0.85, 0.6 } })
        self:Fx({ type = "shock", x = p.x, y = p.y, size = r * 2.2, color = { 1, 0.8, 0.5 } })
        self:AreaHit(p.x, p.y, r, nil, function()
            local pkt = self:SkillPacket(s, rank)
            pkt.melee = true
            pkt.stun = s.stun
            return pkt
        end)

    elseif kind == "buff" then
        p.buffs[s.id] = { untilT = self.time + s.dur, mods = s.buff(rank) }
        self:Recalc()
        self:Fx({ type = "burst", key = "gold_burst", x = p.x, y = p.y, lift = 0.5, size = 3.5 })
        self:Fx({ type = "loop", key = "ring", follow = p, dur = 1.2, size = 2.6, color = { 1, 0.8, 0.3 } })

    elseif kind == "nova" then
        self:Fx({ type = "burst", key = "cold_burst", x = p.x, y = p.y, lift = 0.3, size = s.radius * 2.6 })
        self:Fx({ type = "shock", x = p.x, y = p.y, size = s.radius * 2.2, color = { 0.5, 0.85, 1 } })
        self:AreaHit(p.x, p.y, s.radius, nil, function()
            local pkt = self:SkillPacket(s, rank)
            pkt.chill = s.chill
            return pkt
        end)

    elseif kind == "proj" then
        local count = (s.count and s.count(rank) or 1) + p.st.extraProj
        local tx, ty = act.tx, act.ty
        if act.target and not act.target.dead then tx, ty = act.target.x, act.target.y end
        local base = math.atan2(ty - p.y, tx - p.x)
        local spread = s.spread or 0.12
        for k = 1, count do
            local a = base + (k - (count + 1) / 2) * spread
            local pkt = self:SkillPacket(s, rank)
            if s.poison then
                local st = p.st
                pkt.poison = (pkt.poison or 0) + (st.dmgMin + st.dmgMax) / 2 * s.poison(rank) * (1 + st.dmgPct / 100)
                    * (1 + st.elemPct / 100)
                pkt.poisonDur = 4
            end
            self:SpawnProjectile({
                x = p.x, y = p.y, vx = cos(a) * s.speed, vy = sin(a) * s.speed, r = 0.25,
                life = (s.range or 9) / s.speed + 0.15, side = 1, pkt = pkt, fx = s.fx or "arrow",
                element = s.element or "phys", splash = s.splash, pierce = p.st.pierce,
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
            self:Fx({ type = "beam", x0 = fx, y0 = fy, x1 = tgt.x, y1 = tgt.y, lift = 0.6, color = { 0.75, 0.85, 1 } })
            self:Fx({ type = "burst", key = "void_burst", x = tgt.x, y = tgt.y, lift = 0.5, size = 1.8, color = { 0.7, 0.85, 1 } })
            self:Hit(p, tgt, self:SkillPacket(s, rank))
            fx, fy = tgt.x, tgt.y
            tgt = self:NearestMonster(fx, fy, 4.5, function(m)
                return not hit[m.uid] and map:los(fx, fy, m.x, m.y)
            end)
        end

    elseif kind == "blink" then
        local dx, dy = act.tx - p.x, act.ty - p.y
        local d = sqrt(dx * dx + dy * dy)
        local range = s.range or 8
        if d > range then dx, dy = dx / d * range, dy / d * range end
        local gx, gy = p.x + dx, p.y + dy
        local wx, wy = map:nearestWalkable(floor(gx), floor(gy), 3)
        if wx then
            self:Fx({ type = "burst", key = "fire_burst", x = p.x, y = p.y, lift = 0.4, size = 2.6 })
            if map:canFit(gx, gy, 0.3) then p.x, p.y = gx, gy else p.x, p.y = wx + 0.5, wy + 0.5 end
            p.path = nil
            self:Fx({ type = "burst", key = "fire_burst", x = p.x, y = p.y, lift = 0.4, size = 2.6 })
            self:UpdateVision(true)
        end

    elseif kind == "meteor" then
        local dx, dy = act.tx - p.x, act.ty - p.y
        if act.target and not act.target.dead then dx, dy = act.target.x - p.x, act.target.y - p.y end
        local d = sqrt(dx * dx + dy * dy)
        local range = s.range or 10
        if d > range then dx, dy = dx / d * range, dy / d * range end
        local e = self:AddBlast(p.x + dx, p.y + dy, s.radius, s.delay, self:SkillPacket(s, rank), p, "explosion")
        e.meteor = true

    elseif kind == "zone" then
        local dx, dy = act.tx - p.x, act.ty - p.y
        local d = sqrt(dx * dx + dy * dy)
        local range = s.range or 8
        if d > range then dx, dy = dx / d * range, dy / d * range end
        self.zone.effects[#self.zone.effects + 1] = {
            kind = "zone", uid = self:NextUid(), x = p.x + dx, y = p.y + dy, r = s.radius,
            untilT = self.time + s.dur, total = s.dur, tick = 0.5, next = 0.1, slow = s.slow, side = 1,
            skill = s, rank = rank, color = { 0.6, 0.9, 0.4 },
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
                self:Fx({ type = "burst", key = e.fxKey, x = e.x, y = e.y, lift = 0.2, size = e.r * 2.7 })
                self:Fx({ type = "shock", x = e.x, y = e.y, size = e.r * 2.1, color = e.color })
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
                        m.slowUntil = t + 0.7
                        local pkt = self:SkillPacket(s, rank)
                        pkt.attack = nil
                        pkt.proc = true
                        return pkt
                    end)
                end
            end
        end
        if done then table.remove(list, i) else i = i + 1 end
    end
end
