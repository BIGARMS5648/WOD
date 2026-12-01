-- Ashen Abyss: auto-play. Fights, loots, sells junk, runs quests and advances acts by itself.
local ADDON, ns = ...
local G = ns.Game
local floor, max, sqrt, abs, cos, sin = math.floor, math.max, math.sqrt, math.abs, math.cos, math.sin
local rng, T, Items = ns.rng, ns.T, ns.Items
local CLASSES = ns.CLASSES

local Bot = {
    enabled = false, status = "", t = 0, blacklist = {}, kiteCd = 0, resume = false,
}
ns.Bot = Bot

Bot.defaults = {
    fight = true,       -- attack monsters
    loot = true,        -- pick things up
    lootMin = 2,        -- lowest item rarity worth picking up (upgrades are always taken)
    potion = true,      -- drink potions
    lifePct = 50,
    manaPct = 25,
    sell = true,        -- sell junk in town
    sellMax = 4,        -- highest rarity that gets sold when it is not an upgrade
    equip = true,       -- wear upgrades
    points = true,      -- spend attribute and skill points
    quest = true,       -- accept, complete and hand in quests
    progress = true,    -- move on to the next act and difficulty
    stock = 10,         -- potions to carry
}
Bot.opts = {}
for k, v in pairs(Bot.defaults) do Bot.opts[k] = v end

local function dist(a, b)
    local dx, dy = a.x - b.x, a.y - b.y
    return sqrt(dx * dx + dy * dy)
end

function Bot:SetEnabled(on)
    self.enabled = on and true or false
    self.status = on and ns.tr("자동사냥 시작", "Auto-play on") or ""
    self.target, self.goal, self.exploreGoal = nil, nil, nil
    self.t = 0
    if not on and G.player then G:CmdStop() end
end

function Bot:Update(dt)
    local p = G.player
    if not p then return end
    if (self.pauseUntil or 0) > G.time then return end
    if not p.dead and self.opts.potion then self:Potions() end
    self.t = self.t - dt
    if self.t > 0 then return end
    self.t = 0.12
    self:Think()
end

function Bot:Potions()
    local p, char = G.player, G.char
    if p.life < p.st.maxLife * self.opts.lifePct / 100 and char.potions.life > 0 then G:UsePotion("life") end
    if p.mana < p.st.maxMana * self.opts.manaPct / 100 and char.potions.mana > 0 then G:UsePotion("mana") end
end

---------------------------------------------------------------------------
-- Character management
---------------------------------------------------------------------------
function Bot:SpendPoints()
    local char = G.char
    local cls = CLASSES[char.class]
    while char.statPts > 0 do
        local best, bv
        for key, w in pairs(cls.statPlan) do
            local v = (char.stats[key] - cls.base[key]) / w
            if not bv or v < bv then best, bv = key, v end
        end
        if not best or not G:AddStat(best, 1) then break end
    end
    while char.skillPts > 0 do
        local best, bv
        for _, id in ipairs(cls.skills) do
            if G:CanLearn(id) then
                local v = (char.skills[id] or 0) / (cls.skillPlan[id] or 1)
                if not bv or v < bv then best, bv = id, v end
            end
        end
        if not best or not G:AddSkill(best) then break end
    end
end

function Bot:EquipUpgrades()
    local char = G.char
    for _ = 1, 12 do
        local cur = G:CurrentPower()
        local bestI, bestSlot, bestPw = nil, nil, cur * 1.03
        for i, item in ipairs(char.inv) do
            if Items.Usable(item, char.class) then
                local pw, slot = G:PowerWith(item)
                if pw > bestPw then bestI, bestSlot, bestPw = i, slot, pw end
            end
        end
        if not bestI then break end
        if not G:Equip(bestI, bestSlot) then break end
    end
end

function Bot:Manage()
    local char = G.char
    if self.opts.points and (char.statPts > 0 or char.skillPts > 0) then self:SpendPoints() end
    if self.opts.equip then
        local sig = #char.inv * 100 + char.level
        if sig ~= self.invSig then
            self:EquipUpgrades()
            self.invSig = #char.inv * 100 + char.level
        end
    end
end

-- Is this inventory item junk that should be sold?
function Bot:IsJunk(item)
    return item.rarity <= self.opts.sellMax
end

---------------------------------------------------------------------------
-- Movement helpers
---------------------------------------------------------------------------
function Bot:MoveTo(x, y, tag)
    local p = G.player
    local g = self.goal
    if g and g.tag == tag and abs(g.x - x) < 0.3 and abs(g.y - y) < 0.3 and p.intent and p.intent.kind == "move" then
        return true
    end
    if G:CmdMove(x, y) then
        self.goal = { x = x, y = y, tag = tag }
        return true
    end
    self.goal = nil
    return false
end

-- Walks next to an object; returns true once within reach.
function Bot:Reach(o, tag)
    local p = G.player
    if dist(p, o) <= 2.6 then return true end
    local map = G.zone.map
    local x, y = o.x, o.y + 1.4
    if not map:canFit(x, y, 0.3) then x, y = o.x, o.y end
    self:MoveTo(x, y, tag)
    return false
end

---------------------------------------------------------------------------
-- Town
---------------------------------------------------------------------------
-- After repeated deaths in one place the bot stops questing for a while and farms easier zones.
function Bot:Farming()
    if not self.farmT then return false end
    if G.time >= self.farmT or G.char.level >= (self.farmLevel or 0) then
        self.farmT, self.farmLevel = nil, nil
        return false
    end
    return true
end

function Bot:NoteDeath()
    local char = G.char
    local key = char.diff .. ":" .. (self.deathZone or "?")
    self.deathLog = self.deathLog or {}
    local e = self.deathLog[key]
    if not e or G.time - e.t > 900 then e = { n = 0, t = G.time }; self.deathLog[key] = e end
    e.n = e.n + 1
    if e.n >= 2 then
        e.n = 0
        self.farmLevel = char.level + 2
        self.farmT = G.time + 900
        G:Log(ns.tr("자동사냥: 반복 사망 - 낮은 지역에서 파밍 후 재도전합니다.",
            "Auto-play: dying repeatedly - farming an easier area before trying again."), 1, 0.7, 0.3)
    end
end

-- Where to go next: a town number, a zone id, or nil.
function Bot:Destination()
    local char, zone = G.char, G.zone
    local o = self.opts
    local farming = self:Farming()
    local q, state = G:CurrentQuest()
    if q and o.quest and not farming and (o.progress or q.act <= zone.act) then
        if state == 0 or state == 2 then
            if zone.act ~= q.act then return q.act end
            return nil
        end
        local act = ns.ACTS[q.act]
        local target = ns.ZONES[q.zone]
        for i = target.index, 1, -1 do
            local id = act.zones[i].id
            if char.ways[char.diff][id] then return id end
        end
        return act.zones[1].id
    end
    if not q and not farming and o.progress and char.diff < char.maxDiff then
        G:SetDifficulty(char.diff + 1)
        return nil
    end
    -- Farming: a discovered zone close to the character's level (no boss lairs while recovering).
    local best, bestLvl
    local cands = {}
    local cap = farming and (char.level - 1) or (char.level + 2)
    for _, act in ipairs(ns.ACTS) do
        for _, z in ipairs(act.zones) do
            if char.ways[char.diff][z.id] and not (farming and z.boss) then
                local lvl = ns.ZoneLevel(z, char.diff)
                if lvl <= cap and (not bestLvl or lvl > bestLvl) then best, bestLvl = z, lvl end
                cands[#cands + 1] = { z, lvl }
            end
        end
    end
    if not best then return ns.ACTS[1].zones[1].id end
    local pool = {}
    for _, c in ipairs(cands) do
        if c[2] <= bestLvl and c[2] >= bestLvl - 4 then pool[#pool + 1] = c[1] end
    end
    return rng:pick(pool).id
end

function Bot:Town()
    local char, p, zone = G.char, G.player, G.zone
    local o = self.opts

    -- 1. Quest giver: hand in and pick up everything this town offers.
    if o.quest then
        local todo
        for _, q in ipairs(ns.ACTS[zone.act].quests) do
            local s = G:QuestState(q.id)
            if s == 2 or (s == 0 and G:QuestAvailable(q.id)) then todo = q; break end
        end
        if todo then
            local npc = G:FindObject("npc_quest")
            self.status = ns.tr("마을: 퀘스트 처리", "Town: quests")
            if self:Reach(npc, "quest") then
                if G:QuestState(todo.id) == 2 then G:QuestTurnIn(todo.id) else G:QuestAccept(todo.id) end
                self.invSig = nil
            end
            return
        end
    end

    -- 2. Vendor: sell junk, restock potions, buy clear upgrades.
    local junk = 0
    if o.sell then
        for _, item in ipairs(char.inv) do
            if self:IsJunk(item) then junk = junk + 1 end
        end
    end
    local price = G:PotionPrice()
    local wantLife = o.potion and char.potions.life < o.stock and char.gold >= price
    local wantMana = o.potion and char.potions.mana < floor(o.stock / 2) and char.gold >= price * 3
    if not self.shopped and (junk > 0 or wantLife or wantMana) then
        local npc = G:FindObject("npc_vendor")
        self.status = ns.tr("마을: 판매 및 보급", "Town: selling and restocking")
        if self:Reach(npc, "vendor") then
            if o.equip then self:EquipUpgrades() end
            if o.sell then
                for i = #char.inv, 1, -1 do
                    if self:IsJunk(char.inv[i]) then G:SellItem(i) end
                end
            end
            if o.potion then
                G:BuyPotion("life", o.stock - char.potions.life)
                G:BuyPotion("mana", floor(o.stock / 2) - char.potions.mana)
            end
            if o.equip and G.vendor then
                for i = #G.vendor.items, 1, -1 do
                    local item = G.vendor.items[i]
                    if Items.Value(item) <= char.gold * 0.5 and #char.inv < ns.INV_SIZE
                        and G:PowerWith(item) > G:CurrentPower() * 1.08 then
                        if G:BuyItem(i) then self:EquipUpgrades() end
                    end
                end
            end
            self.shopped = true
            self.invSig = nil
        end
        return
    end

    -- 3. Leave town.
    if G.stash and self.resume then
        local portal = G:FindObject("portal")
        self.status = ns.tr("마을: 사냥터로 복귀", "Town: returning to the field")
        if portal and self:Reach(portal, "portal") then
            self.resume = false
            self.shopped = false
            G:Interact(portal)
        end
        return
    end
    local dest = self:Destination()
    if not dest then return end
    local gate = G:FindObject("waygate")
    self.status = ns.tr("마을: 차원문으로 이동", "Town: heading to the Waygate")
    if self:Reach(gate, "waygate") then
        self.shopped = false
        self.resume = false
        G:WaygateTravel(dest)
        self.exploreGoal, self.target = nil, nil
    end
end

---------------------------------------------------------------------------
-- Field
---------------------------------------------------------------------------
function Bot:Threats()
    local p, map, t = G.player, G.zone.map, G.time
    local list, out = G.zone.monsters, {}
    local ranged = G.char.class ~= "vanguard"
    local cur = self.target
    for i = 1, #list do
        local m = list[i]
        if not m.dead and (self.blacklist[m.uid] or 0) <= t then
            local dx, dy = m.x - p.x, m.y - p.y
            local d2 = dx * dx + dy * dy
            -- A little extra range for the monster already being fought, so the bot does not
            -- dither at the edge of its awareness.
            local reach = (m == cur) and 225 or 144
            if d2 < reach then
                local want
                if map:flowAt(floor(m.x), floor(m.y)) then
                    -- Can be walked to: fight it once it is awake, or when it is close and in view.
                    want = m.awake or (d2 < 49 and map:los(p.x, p.y, m.x, m.y))
                else
                    -- Across water or a chasm: only worth it for a class that can shoot it.
                    want = ranged and d2 < 90 and map:los(p.x, p.y, m.x, m.y)
                end
                if want then
                    m.botD = sqrt(d2)
                    out[#out + 1] = m
                end
            end
        end
    end
    table.sort(out, function(a, b) return a.botD < b.botD end)
    return out
end

local function countWithin(threats, x, y, r)
    local n = 0
    for i = 1, #threats do
        local m = threats[i]
        local dx, dy = m.x - x, m.y - y
        if dx * dx + dy * dy <= r * r then n = n + 1 end
    end
    return n
end

local function usable(id)
    return (G.char.skills[id] or 0) > 0 and G:SkillReady(id)
end

function Bot:Use(id, tgt, x, y)
    G:CmdSkill(id, tgt, x, y)
    self.lastIt, self.lastTgt = G.player.intent, tgt
end

function Bot:Kite(threats)
    local p, map = G.player, G.zone.map
    local near = threats[1]
    if not near or near.botD > 1.9 or self.kiteCd > G.time or p.act then return false end
    if near.def.ai == "ranged" or near.def.ai == "blaster" then return false end
    local ax, ay = p.x - near.x, p.y - near.y
    local d = max(0.01, sqrt(ax * ax + ay * ay))
    local base = math.atan2(ay / d, ax / d)
    for _, off in ipairs({ 0, 0.6, -0.6, 1.2, -1.2 }) do
        local a = base + off
        local x, y = p.x + cos(a) * 3.2, p.y + sin(a) * 3.2
        if map:isExplored(floor(x), floor(y)) and map:walkLine(p.x, p.y, x, y, 0.3)
            and countWithin(threats, x, y, 1.8) == 0 then
            self.kiteCd = G.time + 1.6
            self.goal = nil
            G:CmdMove(x, y)
            return true
        end
    end
    self.kiteCd = G.time + 1.0
    return false
end

function Bot:Fight(threats)
    local p, char, map = G.player, G.char, G.zone.map
    local cls = char.class
    local tgt = self.target
    if tgt and (tgt.dead or (self.blacklist[tgt.uid] or 0) > G.time or dist(p, tgt) > 15) then tgt = nil end
    local near = threats[1]
    if not tgt or (near ~= tgt and near.botD < dist(p, tgt) - 2) then tgt = near end
    -- Ranged classes shoot whatever is about to blow up or is in plain sight first.
    if cls ~= "vanguard" then
        for i = 1, #threats do
            local m = threats[i]
            if m.def.ai == "exploder" and m.botD < 6 then tgt = m; break end
        end
    end
    -- A target that takes no damage for a while (out of reach, behind cover) is dropped.
    if tgt ~= self.watch then
        self.watch, self.watchLife, self.watchT = tgt, tgt.life, G.time
    elseif tgt.life < self.watchLife then
        self.watchLife, self.watchT = tgt.life, G.time
    elseif G.time - self.watchT > 6 then
        self.blacklist[tgt.uid] = G.time + 30
        self.watch, self.target = nil, nil
        return
    end
    self.target = tgt
    self.status = ns.tr("전투: ", "Fighting: ") .. T(tgt.name)
    if p.act then return end
    local d = dist(p, tgt)
    local n = #threats
    local elite = tgt.rarity >= 2

    if cls == "vanguard" then
        if usable("v_roar") and not p.buffs.v_roar and (n >= 2 or tgt.rarity >= 1) then
            return self:Use("v_roar", nil, p.x, p.y)
        end
        if usable("v_slam") and (countWithin(threats, p.x, p.y, 3.0) >= 3 or (elite and d < 2.6)) then
            return self:Use("v_slam", nil, p.x, p.y)
        end
        if usable("v_whirl") and countWithin(threats, p.x, p.y, 2.4) >= 3 then
            return self:Use("v_whirl", nil, p.x, p.y)
        end
        if usable("v_charge") and d > 4 and d < 8 and map:walkLine(p.x, p.y, tgt.x, tgt.y, 0.3) then
            return self:Use("v_charge", tgt, tgt.x, tgt.y)
        end
        return self:Use("v_strike", tgt, tgt.x, tgt.y)
    end

    if cls == "ember" then
        if usable("e_ring") and countWithin(threats, p.x, p.y, 3.2) >= 2 then
            return self:Use("e_ring", nil, p.x, p.y)
        end
        if self:Kite(threats) then return end
        local los = d <= 10 and map:los(p.x, p.y, tgt.x, tgt.y)
        if los and usable("e_star") and (elite or countWithin(threats, tgt.x, tgt.y, 2.6) >= 3) then
            return self:Use("e_star", tgt, tgt.x, tgt.y)
        end
        if usable("e_arc") and n >= 2 then return self:Use("e_arc", tgt, tgt.x, tgt.y) end
        return self:Use("e_bolt", tgt, tgt.x, tgt.y)
    end

    -- Stalker
    if usable("s_veil") and not p.buffs.s_veil and (elite or n >= 5) then
        return self:Use("s_veil", nil, p.x, p.y)
    end
    if usable("s_snare") and countWithin(threats, tgt.x, tgt.y, 2.8) >= 3 and d <= 8 then
        return self:Use("s_snare", nil, tgt.x, tgt.y)
    end
    if self:Kite(threats) then return end
    if usable("s_fan") and countWithin(threats, tgt.x, tgt.y, 3.5) >= 2 then
        return self:Use("s_fan", tgt, tgt.x, tgt.y)
    end
    if usable("s_venom") and tgt.rarity >= 1 and not tgt.poison then
        return self:Use("s_venom", tgt, tgt.x, tgt.y)
    end
    return self:Use("s_shot", tgt, tgt.x, tgt.y)
end

-- A hostile blast the player is standing in, if any.
function Bot:Danger()
    local p, map = G.player, G.zone.map
    local list = G.zone.effects
    for i = 1, #list do
        local e = list[i]
        if e.kind == "blast" and e.side == 2 and e.t > 0.12 then
            local dx, dy = p.x - e.x, p.y - e.y
            local d = sqrt(dx * dx + dy * dy)
            if d < e.r + 0.35 then
                local base = (d > 0.05) and math.atan2(dy, dx) or rng:next() * 6.28
                local need = e.r + 0.9 - d
                for _, off in ipairs({ 0, 0.7, -0.7, 1.4, -1.4, 2.2, -2.2 }) do
                    local a = base + off
                    local x, y = p.x + cos(a) * need, p.y + sin(a) * need
                    if map:walkLine(p.x, p.y, x, y, 0.3) then return x, y end
                end
            end
        end
    end
    return nil
end

function Bot:BestDrop()
    local p, char, map, o = G.player, G.char, G.zone.map, self.opts
    local full = #char.inv >= ns.INV_SIZE
    local best, bd
    for _, d in ipairs(G.zone.drops) do
        if not d.unreachable and not d.dropped then
            local want = false
            if d.gold then
                want = true
            elseif d.potion then
                want = char.potions[d.potion] < ns.MAX_POTIONS
            elseif d.item and not full then
                if d.botWant == nil then
                    d.botWant = d.item.rarity >= o.lootMin or (o.equip and G:IsUpgrade(d.item)) or false
                end
                want = d.botWant
            end
            if want and map:isExplored(floor(d.x), floor(d.y)) then
                local dd = dist(p, d)
                if dd < 16 and (not bd or dd < bd) then best, bd = d, dd end
            end
        end
    end
    return best
end

function Bot:Recall(resume)
    local p = G.player
    self.status = ns.tr("마을로 귀환 중", "Recalling to town")
    if p.act and p.act.recall then return end
    if not p.act then
        self.resume = resume
        self.shopped = false
        G:CastRecall()
    end
end

function Bot:Explore()
    local p, map = G.player, G.zone.map
    local g = self.exploreGoal
    if g then
        local stillFrontier = not (map:isExplored(g.x - 1, g.y) and map:isExplored(g.x + 1, g.y)
            and map:isExplored(g.x, g.y - 1) and map:isExplored(g.x, g.y + 1))
        if not stillFrontier or not p.intent then g = nil end
    end
    if not g then
        local fx, fy = map:nearestFrontier(p.x, p.y)
        if not fx then
            self.exploreGoal = nil
            return false
        end
        g = { x = fx, y = fy }
        self.exploreGoal = g
        self.goal = nil
        if not G:CmdMove(fx + 0.5, fy + 0.5) then
            -- Unreachable for some reason: mark it seen so the search moves on.
            map.explored[fy * map.w + fx + 1] = true
            for dy = -1, 1 do
                for dx = -1, 1 do
                    local x, y = fx + dx, fy + dy
                    if x >= 0 and y >= 0 and x < map.w and y < map.h then map.explored[y * map.w + x + 1] = true end
                end
            end
            self.exploreGoal = nil
        end
    end
    self.status = ns.tr("탐험 중", "Exploring")
    return true
end

function Bot:Field()
    local p, char, zone, o = G.player, G.char, G.zone, self.opts
    local map = zone.map

    -- Last order failed (no path): ignore that monster for a while.
    if self.lastIt and self.lastIt.failed and self.lastTgt then
        self.blacklist[self.lastTgt.uid] = G.time + 6
        self.lastIt, self.lastTgt, self.target = nil, nil, nil
    end

    local dx, dy = self:Danger()
    if dx and not p.act then
        self.status = ns.tr("회피!", "Dodging!")
        self.goal = nil
        G:CmdMove(dx, dy)
        return
    end

    local threats = o.fight and self:Threats() or {}
    if #threats > 0 then
        -- Out of potions and nearly dead: get out if nothing is on top of us.
        if p.life < p.st.maxLife * 0.25 and char.potions.life == 0 and threats[1].botD > 5 then
            return self:Recall(true)
        end
        return self:Fight(threats)
    end
    self.target = nil

    if o.loot then
        local d = self:BestDrop()
        if d then
            self.status = ns.tr("전리품 줍는 중", "Looting")
            if not (p.intent and p.intent.kind == "pickup" and p.intent.drop == d) then G:CmdPickup(d) end
            return
        end
    end

    -- Bags full or potions gone: quick trip to town and back.
    if o.sell and #char.inv >= ns.INV_SIZE - 1 then return self:Recall(true) end
    if o.potion and char.potions.life == 0 and char.gold >= G:PotionPrice() * 3 then return self:Recall(true) end

    local q, state = G:CurrentQuest()
    local needForward = false
    if o.quest and q and not self:Farming() then
        if state == 2 and q.act == zone.act then return self:Recall(false) end
        if state == 0 or q.act ~= zone.act then
            if o.progress or q.act < zone.act then return self:Recall(false) end
        elseif state == 1 then
            local target = ns.ZONES[q.zone]
            if target.index > zone.def.index then
                needForward = true
            elseif target.index < zone.def.index then
                return self:Recall(false)
            end
        end
    end

    -- Chests that have been seen.
    for _, obj in ipairs(zone.objects) do
        if obj.kind == "chest" and not obj.used and not obj.botSkip and map:isExplored(floor(obj.x), floor(obj.y)) then
            self.status = ns.tr("상자 여는 중", "Opening a chest")
            if not (p.intent and p.intent.kind == "interact" and p.intent.obj == obj) then
                G:CmdInteract(obj)
                obj.botTries = (obj.botTries or 0) + 1
                if obj.botTries > 40 then obj.botSkip = true end
            end
            return
        end
    end

    if needForward then
        local nextId = ns.ACTS[zone.act].zones[zone.def.index + 1].id
        local exit = G:FindObject("exit", function(e) return e.to == nextId end)
        if exit and map:isExplored(floor(exit.x), floor(exit.y)) then
            self.status = ns.tr("다음 지역으로 이동", "Heading to the next area")
            if not (p.intent and p.intent.kind == "interact" and p.intent.obj == exit) then G:CmdInteract(exit) end
            return
        end
    end

    if self:Explore() then return end

    -- Everything is explored: finish off whatever is still alive, then start a fresh run.
    if zone.alive > 0 and o.fight then
        local m = G:NearestMonster(p.x, p.y, 200, function(mm) return (self.blacklist[mm.uid] or 0) <= G.time end)
        if m then
            self.status = ns.tr("남은 적 추적", "Hunting stragglers")
            if not self:MoveTo(m.x, m.y, "hunt" .. m.uid) then self.blacklist[m.uid] = G.time + 30 end
            return
        end
    end
    return self:Recall(false)
end

---------------------------------------------------------------------------
function Bot:Think()
    local p = G.player
    if p.dead then
        self.status = ns.tr("부활 대기", "Waiting to respawn")
        if G.time - (p.deathT or 0) > 2.5 then
            self.resume, self.shopped, self.target, self.exploreGoal = false, false, nil, nil
            self.deathZone = G.zone.id
            self:NoteDeath()
            G:Respawn()
        end
        return
    end
    self:Manage()
    if G.zone.isTown then self:Town() else self:Field() end

    -- Stuck watchdog.
    local s = self.stuck
    if not s or abs(s.x - p.x) > 0.4 or abs(s.y - p.y) > 0.4 or p.act or s.zone ~= G.zone then
        self.stuck = { x = p.x, y = p.y, t = G.time, zone = G.zone }
    elseif G.time - s.t > 6 then
        self.stuck = nil
        self.goal, self.exploreGoal = nil, nil
        if self.target then self.blacklist[self.target.uid] = G.time + 8; self.target = nil end
        G:CmdStop()
        local map = G.zone.map
        for _ = 1, 12 do
            local x, y = p.x + rng:range(-4, 4), p.y + rng:range(-4, 4)
            if map:canFit(x, y, 0.3) and G:CmdMove(x, y) then break end
        end
    end
end
