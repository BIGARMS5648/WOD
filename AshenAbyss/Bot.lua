-- Ashen Abyss: auto-play. Fights, loots, sells junk, runs quests and advances acts by itself.
local ADDON, ns = ...
local G = ns.Game
local floor, max, min, sqrt, abs, cos, sin = math.floor, math.max, math.min, math.sqrt, math.abs, math.cos, math.sin
local rng, T, Items = ns.rng, ns.T, ns.Items
local CLASSES, SKILLS = ns.CLASSES, ns.SKILLS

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
    progress = true,    -- move on to the next act, difficulty and Abyss tier
    stock = 10,         -- potions to carry
    enhance = true,     -- spend spare gold on enhancing worn gear
    gamble = true,      -- gamble with gold that is left after that
    vault = true,       -- keep the best copy of each legendary and set piece in the stash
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
    -- A rejuvenation when life is low and a healing potion is not at hand or already working.
    local rejuvs = (char.potions.rejuv or 0) + (char.potions.full or 0)
    if self.opts.potion and rejuvs > 0 and p.life < p.st.maxLife * 0.3
        and (char.potions.life == 0 or p.potionCd.life > G.time) then
        G:UseRejuv()
    end
end

---------------------------------------------------------------------------
-- Character management
---------------------------------------------------------------------------
-- Might and agility still missing for an item: what it asks for less what the hero has.
local function reqGap(item)
    local st = G.player.st
    local m, a = Items.StatReq(item)
    return max(0, m - st.might), max(0, a - st.agility)
end

-- Points for gear first, as Diablo II players put strength and dexterity into what their armor and
-- weapon ask for: worn gear that does nothing for want of them, then the best carried upgrade that
-- the points in hand can reach.
function Bot:PointsForGear()
    local char = G.char
    if char.statPts <= 0 then return end
    for _, it in pairs(char.equip) do
        local gm, ga = reqGap(it)
        if gm > 0 then G:AddStat("might", min(gm, char.statPts)) end
        if ga > 0 then G:AddStat("agility", min(ga, char.statPts)) end
    end
    local cur = G:CurrentPower()
    local best, bestPw
    for _, it in ipairs(char.inv) do
        if not G:MeetsReq(it) and Items.Usable(it, char.class) then
            local gm, ga = reqGap(it)
            if gm + ga <= char.statPts then
                local pw = G:PowerWith(it, true)
                if pw > cur * 1.05 and (not bestPw or pw > bestPw) then best, bestPw = it, pw end
            end
        end
    end
    if best then
        local gm, ga = reqGap(best)
        if gm > 0 then G:AddStat("might", gm) end
        if ga > 0 then G:AddStat("agility", ga) end
        self.invSig = nil
    end
end

function Bot:SpendPoints()
    local char = G.char
    local cls = CLASSES[char.class]
    self:PointsForGear()
    while char.statPts > 0 do
        local best, bv
        for key, w in pairs(cls.statPlan) do
            local v = (char.stats[key] - cls.base[key]) / w
            if not bv or v < bv then best, bv = key, v end
        end
        if not best or not G:AddStat(best, 1) then break end
    end
    -- Skills: follow the class's build. A skill whose prerequisite is missing gets that first.
    local function step(id)
        for _, pre in ipairs(SKILLS[id].pre or {}) do
            if (char.skills[pre] or 0) <= 0 then return step(pre) end
        end
        return id
    end
    local skip = {}
    while char.skillPts > 0 do
        local best, bv
        for id, w in pairs(cls.skillPlan) do
            local sk = SKILLS[id]
            if not skip[id] and char.level >= sk.req and (char.skills[id] or 0) < sk.maxRank then
                local v = (char.skills[id] or 0) / w
                if not bv or v < bv or (v == bv and id < best) then best, bv = id, v end
            end
        end
        if not best then
            -- The build is complete: anything else that can still be raised.
            for _, id in ipairs(cls.skills) do
                if G:CanLearn(id) then best = id; break end
            end
            if not best then break end
        end
        if not G:AddSkill(step(best)) then skip[best] = true end
    end
end

-- Dresses the hireling from the bags: for each of its slots the carried item that raises its power
-- the most (what it took off goes back to the bags).
function Bot:MercGear()
    local char, mc = G.char, G:Merc()
    if not mc or mc.dead then return end
    for _ = 1, 6 do
        local cur = G:MercPower()
        local bestI, bestPw = nil, cur * 1.03
        for i, it in ipairs(char.inv) do
            local slot = G:MercSlotFor(it)
            if slot and mc.level >= ns.Items.ReqLevel(it) then
                local eq = {}
                for k, v in pairs(mc.equip) do eq[k] = v end
                eq[slot] = it
                local pw = G:MercPower(G:MercStats(eq))
                if pw > bestPw then bestI, bestPw = i, pw end
            end
        end
        if not bestI or not G:MercEquip(bestI) then break end
    end
end

-- Whether an item would make the hireling stronger than it is.
function Bot:MercWants(item)
    local mc = G:Merc()
    local slot = mc and not mc.dead and G:MercSlotFor(item)
    if not slot or mc.level < ns.Items.ReqLevel(item) then return false end
    local eq = {}
    for k, v in pairs(mc.equip) do eq[k] = v end
    eq[slot] = item
    return G:MercPower(G:MercStats(eq)) > G:MercPower() * 1.03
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
    -- (nothing is put on from the bags while the corpse still holds the gear: it comes back on first)
    if self.opts.equip and not (char.corpse and char.corpse.items) then
        local sig = #char.inv * 100 + char.level
        if sig ~= self.invSig then
            self:EquipUpgrades()
            self.invSig = #char.inv * 100 + char.level
        end
    end
end

-- Rough worth of a legendary or set piece when comparing two copies of the same one.
local function copyScore(item)
    return item.ilvl + (item.abyssal and 25 or 0) + (item.plus or 0) * 2
end

local function sameUnique(a, b)
    return a.rarity == 5 and b.rarity == 5 and a.leg == b.leg and a.set == b.set and a.piece == b.piece
end

-- Index of the stashed copy of the same legendary / set piece, if any.
function Bot:VaultCopy(item)
    local v = G.vault
    if not v then return nil end
    for i = 1, #v do
        if sameUnique(v[i], item) then return i end
    end
    return nil
end

-- What to do with an inventory item in town: "keep", "sell" or "vault".
function Bot:Verdict(item)
    local o = self.opts
    -- Jewels: kept while one could go into a worn item's free socket and add something.
    if ns.BASES[item.base].jewel then
        if item.unid then return "keep" end
        return (self:JewelGain(item) > 0 or not o.sell) and "keep" or "sell"
    end
    -- The Lightless Key is kept for the Field of Oblivion.
    if item.leg == ns.LIGHT_KEY.id then return "keep" end
    -- Charms: the best few that add something are kept in the bags; the rest go.
    if ns.BASES[item.base].charm then
        if item.unid then return "keep" end
        local worth = G:CharmWorth(item)
        if worth <= 0 then return o.sell and "sell" or "keep" end
        -- (counted in cells: ten grand charms filled three quarters of the bags, and with no room
        -- left for a breastplate the bot went home for bag space every few steps)
        local w, h = Items.Size(item)
        local cells = w * h
        for _, other in ipairs(G.char.inv) do
            if other ~= item and ns.BASES[other.base].charm and not other.unid and G:CharmWorth(other) > worth then
                local ow, oh = Items.Size(other)
                cells = cells + ow * oh
            end
        end
        return (cells <= ns.CHARM_CELLS or not o.sell) and "keep" or "sell"
    end
    if item.rarity < 5 then
        return (o.sell and item.rarity <= o.sellMax) and "sell" or "keep"
    end
    if not o.vault then return "keep" end
    local i = self:VaultCopy(item)
    if i then
        if copyScore(G.vault[i]) < copyScore(item) and G:VaultFitsFor(item, i) then return "vault" end
    elseif G:VaultFits(item) then
        return "vault"
    end
    return o.sell and "sell" or "keep"
end

function Bot:IsJunk(item)
    return self:Verdict(item) == "sell"
end

-- Puts everything worth keeping into the stash (the player must be standing at it).
function Bot:Deposit()
    local char = G.char
    for i = #char.inv, 1, -1 do
        local item = char.inv[i]
        if item and self:Verdict(item) == "vault" then
            local old = self:VaultCopy(item)
            if old then G:VaultSwap(i, old) else G:VaultPut(i) end
        end
    end
end

-- Looks for a set whose pieces (worn, carried or stashed) would beat the current gear when
-- worn together. Returns a list of { item, slot, vaultIndex } to put on, or nil.
function Bot:SetPlan()
    local char = G.char
    local cur = G:CurrentPower()
    local bestPlan, bestPw = nil, cur * 1.03
    for _, id in ipairs(ns.SET_ORDER) do
        local set = ns.SETS[id]
        if not set.class or set.class == ns.Gear(char.class) then
            local have, n = {}, 0
            local function offer(item, vaultIndex, worn)
                if item.set ~= id or not Items.Usable(item, char.class) then return end
                local e = have[item.piece]
                if not e then n = n + 1 end
                if not e or (not e.worn and (worn or copyScore(item) > copyScore(e.item))) then
                    have[item.piece] = { item = item, vaultIndex = vaultIndex, worn = worn }
                end
            end
            for _, item in pairs(char.equip) do offer(item, nil, true) end
            for _, item in ipairs(char.inv) do offer(item) end
            if G.vault then
                for i, item in ipairs(G.vault) do offer(item, i) end
            end
            if n >= 2 then
                local eq = {}
                for k, v in pairs(char.equip) do eq[k] = v end
                local plan = {}
                -- Weapons first, so an off-hand piece is judged against the right weapon.
                for pass = 1, 2 do
                    for _, e in pairs(have) do
                        local b = ns.BASES[e.item.base]
                        if not e.worn and ((pass == 1) == (b.slot == "weapon")) then
                            local slot = b.slot
                            if slot == "ring" then
                                slot = (eq.ring1 and eq.ring1.set == id) and "ring2" or "ring1"
                            end
                            local ok = true
                            if slot == "offhand" and eq.weapon and ns.BASES[eq.weapon.base].twoHand then ok = false end
                            if ok then
                                eq[slot] = e.item
                                if slot == "weapon" and b.twoHand then eq.offhand = nil end
                                plan[#plan + 1] = { item = e.item, slot = slot, vaultIndex = e.vaultIndex }
                            end
                        end
                    end
                end
                if #plan > 0 then
                    local pw = G:Power(G:ComputeStats(char, eq, nil), char.class)
                    if pw > bestPw then bestPlan, bestPw = plan, pw end
                end
            end
        end
    end
    return bestPlan
end

function Bot:WearPlan(plan)
    local char = G.char
    -- Highest stash index first, so earlier removals do not shift the rest.
    table.sort(plan, function(a, b) return (a.vaultIndex or 0) > (b.vaultIndex or 0) end)
    for _, e in ipairs(plan) do
        if e.vaultIndex and not (G.vault[e.vaultIndex] == e.item and G:VaultTake(e.vaultIndex)) then return end
    end
    for _, e in ipairs(plan) do
        for i, item in ipairs(char.inv) do
            if item == e.item then G:Equip(i, e.slot); break end
        end
    end
end

-- Base type to gamble on: the worn slot with the weakest item.
local GAMBLE_BASES = {
    vanguard = { weapon = { "sword", "axe2h", "mace" }, offhand = { "shield" } },
    ember = { weapon = { "staff", "wand" }, offhand = { "tome" } },
    stalker = { weapon = { "bow" }, offhand = { "quiver" } },
    night = { weapon = { "dagger" }, offhand = { "offblade" } },
}
function Bot:GambleBase()
    local char = G.char
    local worst, ws
    local twoHand = char.equip.weapon and ns.BASES[char.equip.weapon.base].twoHand
    for _, slot in ipairs(ns.EQUIP_SLOTS) do
        if not (slot == "offhand" and twoHand) then
            local it = char.equip[slot]
            local score = it and (it.rarity * 1000 + it.ilvl + rng:next()) or -1
            if not ws or score < ws then worst, ws = slot, score end
        end
    end
    local own = GAMBLE_BASES[ns.Gear(char.class)][worst]
    if own then
        if worst == "weapon" and char.equip.weapon then return char.equip.weapon.base end
        return own[rng:int(1, #own)]
    end
    return (worst == "ring1" or worst == "ring2") and "ring" or worst
end

-- Gold that may be spent on gear: everything above a potion reserve.
function Bot:SpareGold()
    return G.char.gold - G:PotionPrice() * 30
end

-- The enhancement that buys the most power per gold right now: slot, cost.
function Bot:BestEnhance(budget)
    local char = G.char
    local cur = G:CurrentPower()
    local bestSlot, bestCost, bestScore
    for _, slot in ipairs(ns.EQUIP_SLOTS) do
        local it = char.equip[slot]
        if it then
            local cost = Items.EnhanceCost(it)
            if cost <= budget then
                local was = it.plus
                it.plus = (was or 0) + 1
                Items.Invalidate(it)
                local gain = G:CurrentPower() - cur
                it.plus = was
                Items.Invalidate(it)
                local score = gain / cost
                if gain > 0 and (not bestScore or score > bestScore) then bestSlot, bestCost, bestScore = slot, cost, score end
            end
        end
    end
    return bestSlot, bestCost
end

-- Which stones go where, best first: what helps a build most in a weapon, armor or a trinket.
local STONE_PREF = {
    weapon = { "ember", "shade", "frost", "storm", "iron", "venom", "blood", "dawn" },
    armor = { "frost", "ember", "blood", "venom", "storm", "shade", "dawn", "iron" },
    trinket = { "shade", "blood", "ember", "frost", "storm", "venom", "dawn", "iron" },
}

-- A plain item an inscription could be made in: usable, every socket still empty, at least two.
local function inscribable(item, classId)
    return item.rarity == 1 and (item.sockets or 0) >= 2 and not item.stones and Items.Usable(item, classId)
end

-- The best stones held for a sequence of kinds, or nil if one is missing.
local function stonesFor(seq)
    local used, out = {}, {}
    for i, fam in ipairs(seq) do
        for rank = #ns.STONE_RANKS, 1, -1 do
            local key = fam .. rank
            if G:StoneCount(fam, rank) - (used[key] or 0) > 0 then
                used[key] = (used[key] or 0) + 1
                out[i] = { fam, rank }
                break
            end
        end
        if not out[i] then return nil end
    end
    return out
end

-- The most power an inscription the stones held can spell out in this plain item would give when
-- worn, and its stones (nil when none can be made).
local function inscriptionPower(item)
    local b = ns.BASES[item.base]
    local best, bestStones
    for _, ins in ipairs(ns.INSCRIPTIONS) do
        if ins.slot == b.slot and #ins.seq == item.sockets and (not ins.two or b.twoHand) and (not ins.shield or b.block)
            and item.ilvl >= (ns.INSCRIPTION_LEVEL[item.sockets] or 1) then
            local stones = stonesFor(ins.seq)
            if stones then
                item.stones = stones
                Items.Invalidate(item)
                local pw = G:PowerWith(item)
                item.stones = nil
                Items.Invalidate(item)
                if not best or pw > best then best, bestStones = pw, stones end
            end
        end
    end
    return best, bestStones
end

-- Whether an inscription the stones held can spell out in it would beat what is worn.
local function worthInscribing(item)
    local pw = inscriptionPower(item)
    return pw ~= nil and pw > G:CurrentPower() * 1.05
end

-- Spells out an inscription in a plain item carried, when the stones are there and the result
-- would beat what is worn. Returns true if one was made.
function Bot:TryInscribe()
    local char = G.char
    local best, bestI, bestStones = G:CurrentPower() * 1.05, nil, nil
    for i, item in ipairs(char.inv) do
        if inscribable(item, char.class) then
            local pw, stones = inscriptionPower(item)
            if pw and pw > best then best, bestI, bestStones = pw, i, stones end
        end
    end
    if not bestI then return false end
    for _, sn in ipairs(bestStones) do
        if not G:SocketStone("inv", bestI, sn[1], sn[2]) then return false end
    end
    self:EquipUpgrades()
    return true
end

-- Sells what is not worth keeping; epic and better junk goes into the crucible for its stone.
function Bot:SellJunk()
    local char = G.char
    if self.opts.equip then self:TryInscribe() end
    for i = #char.inv, 1, -1 do
        local item = char.inv[i]
        if item and self:IsJunk(item) then
            if not (item.rarity >= 4 and not item.stones and G:Combine({ i }, {})) then
                G:SellItem(i)
            end
        end
    end
end

-- Sets held stones into free sockets of what is worn, then turns spare threes into the next rank.
-- Power gained by setting a carried jewel into a worn item's free socket (best slot), or 0.
function Bot:JewelGain(jw)
    local char = G.char
    if jw.unid then return 0, nil end
    local cur = G:CurrentPower()
    local best, bestSlot = 0, nil
    for _, slot in ipairs(ns.EQUIP_SLOTS) do
        local item = char.equip[slot]
        -- (Plain gear keeps its sockets for an inscription.)
        if item and item.rarity ~= 1 and Items.FreeSockets(item) > 0 then
            item.stones = item.stones or {}
            item.stones[#item.stones + 1] = { "jewel", { affixes = jw.affixes, rarity = jw.rarity, name = "" } }
            Items.Invalidate(item)
            local pw = G:Power(G:ComputeStats(char, char.equip, nil), char.class)
            table.remove(item.stones)
            if #item.stones == 0 then item.stones = nil end
            Items.Invalidate(item)
            if pw - cur > best then best, bestSlot = pw - cur, slot end
        end
    end
    return best, bestSlot
end

function Bot:UseStones()
    local char = G.char
    -- Jewels first, where they add the most.
    for _ = 1, 6 do
        local bestI, bestSlot, bestGain = nil, nil, 0
        for i, it in ipairs(char.inv) do
            if ns.BASES[it.base].jewel then
                local gain, slot = self:JewelGain(it)
                if gain > bestGain then bestI, bestSlot, bestGain = i, slot, gain end
            end
        end
        if not bestI or not G:EmbedJewel("equip", bestSlot, bestI) then break end
    end
    local free = 0
    for _, slot in ipairs(ns.EQUIP_SLOTS) do
        local item = char.equip[slot]
        while item and Items.FreeSockets(item) > 0 do
            -- Plain gear is left alone: its sockets are worth more spelled out as an inscription.
            if item.rarity == 1 then break end
            local done = false
            for _, fam in ipairs(STONE_PREF[ns.SocketCategory(item.base)]) do
                for rank = #ns.STONE_RANKS, 1, -1 do
                    if not done and G:StoneCount(fam, rank) > 0 then
                        done = G:SocketStone("equip", slot, fam, rank)
                    end
                end
            end
            if not done then free = free + Items.FreeSockets(item); break end
        end
    end
    for _, fam in ipairs(ns.STONE_ORDER) do
        for rank = 1, #ns.STONE_RANKS - 1 do
            while G:StoneCount(fam, rank) >= ((free > 0) and 6 or 3) do
                if not G:Transmute(fam, rank) then break end
            end
        end
    end
    self:TryInscribe()
end

-- Gambling at the merchant with what spare gold allows.
function Bot:Gamble()
    local char, o = G.char, self.opts
    if not o.gamble then return end
    local n = 0
    while n < 8 and G:BagFree() >= 10 do
        local base = self:GambleBase()
        if Items.GamblePrice(base, G:ShopLevel()) > self:SpareGold() * 0.2 then break end
        if not G:Gamble(base) then break end
        n = n + 1
    end
    if n > 0 then
        if o.equip then self:EquipUpgrades() end
        if o.sell then self:SellJunk() end
    end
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
-- After repeated deaths the bot stops pushing for a while and farms something easier.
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
    self.clean = 0
    local log = self.deathLog or {}
    self.deathLog = log
    log[#log + 1] = G.time
    local n, half, two = 0, 0, 0
    for i = #log, 1, -1 do
        local age = G.time - log[i]
        if age <= 7200 then
            two = two + 1
            if age <= 1800 then half = half + 1 end
            if age <= 600 then n = n + 1 end
        else
            table.remove(log, i)
        end
    end
    -- Two deaths close together; or, with nothing left but farming, two in half an hour or three in
    -- two hours (deaths spread out across a too-hard tier, each costing gold and experience, and
    -- never two in ten minutes: it went on dying twice an hour)
    local farmingOnly = not G:CurrentQuest() and char.diff > 1 and self.opts.progress
    if n < 2 and not (farmingOnly and (half >= 2 or two >= 3)) then return end
    self.deathLog = {}
    -- (this corpse is not worth a third)
    self.corpseGiveUp = char.corpse
    if farmingOnly then
        -- Nothing left to do here but farm, and it is too hard: step down and wait before trying again.
        self.fails = (self.fails or 0) + 1
        self.holdUntil = G.time + math.min(14400, 1200 * 2 ^ (self.fails - 1))
        self.stepDown = true
        G:Log(ns.tr("자동사냥: 반복 사망 - 한 단계 낮춰 파밍한 뒤 재도전합니다.",
            "Auto-play: dying repeatedly - stepping down a tier to farm before trying again."), 1, 0.7, 0.3)
    else
        self.farmLevel = char.level + 1
        self.farmT = G.time + 1200
        G:Log(ns.tr("자동사냥: 반복 사망 - 낮은 지역에서 파밍 후 재도전합니다.",
            "Auto-play: dying repeatedly - farming an easier area before trying again."), 1, 0.7, 0.3)
    end
end

-- Is the character strong enough to go after this quest now? Otherwise the bot farms first.
function Bot:Ready(q)
    if self:Farming() then return false end
    local lvl = ns.ZoneLevel(ns.ZONES[q.zone], G.char.diff)
    return lvl <= G.char.level + ((q.type == "boss") and 0 or 1)
end

-- A zone to farm in the Abyss: any of them, and now and then the last boss to open the next tier.
-- Rejuvenations enough for a harder fight (as Diablo II players stock purple potions before an
-- uber): most deaths at the top tier came after the last one was drunk, and they come back in
-- an hour or two of farming, from drops and the cube's recipe.
local function stocked()
    local pots = G.char.potions
    return (pots.rejuv or 0) + (pots.full or 0) >= 8
end

function Bot:AbyssZone()
    local char = G.char
    local clean = self.clean or 0
    -- (four zones clean in a row first: two let it push on into a tier it could not yet hold)
    if self.opts.progress and char.diff == char.maxDiff and clean >= 4 and stocked() then
        for _, z in ipairs(ns.ZONE_ORDER) do
            if z.boss == ns.FINAL_BOSS then return z.id end
        end
    end
    -- The blighted zone pays best, when things are going well.
    local blight = G:Blight()
    if blight and clean >= 1 and blight ~= self.lastZone and rng:chance(0.4) then return blight end
    for _ = 1, 20 do
        local z = ns.ZONE_ORDER[rng:int(1, #ns.ZONE_ORDER)]
        if z.id ~= self.lastZone and (not z.boss or clean >= 1) then return z.id end
    end
    return ns.ZONE_ORDER[1].id
end

-- Where to go next: a town number, a zone id, or nil.
function Bot:Destination()
    local char, zone = G.char, G.zone
    local o = self.opts
    local ways = G:Ways()
    -- A newly opened tier means the last push worked: forget earlier failures.
    if char.maxDiff > (self.topSeen or char.maxDiff) then self.fails = 0 end
    self.topSeen = char.maxDiff
    -- A corpse to reach first, in a known place and on this difficulty. One that holds gear but cannot
    -- be reached (given up, a lord's lair, another difficulty) is carried back to town instead.
    local cp = char.corpse
    -- (and one in the field is always given up: it is carried to the town's fire with all it keeps,
    -- as Diablo II's is when the game is left, where a run back for it, without the gear on it and
    -- often without potions after the gold the death cost, met what had killed the hero and died
    -- again, three and four times over)
    if cp and cp.items and not cp.inTown then
        G:CorpseToTown()
    end
    if cp and cp.inTown then return cp.act end
    if cp and cp ~= self.corpseGiveUp and cp.diff == char.diff and ways[cp.zone] and cp.zone ~= zone.id
        and not ns.ZONES[cp.zone].boss then
        return cp.zone
    end
    local q, state = G:CurrentQuest()
    if q and o.quest and (o.progress or q.act <= zone.act) then
        if state == 0 or state == 2 then
            if zone.act ~= q.act then return q.act end
            return nil
        end
        if self:Ready(q) then
            local act = ns.ACTS[q.act]
            local target = ns.ZONES[q.zone]
            for i = target.index, 1, -1 do
                local id = act.zones[i].id
                if ways[id] then return id end
            end
            return act.zones[1].id
        end
    end
    if not q and o.progress then
        if self.stepDown then
            self.stepDown = nil
            if char.diff > 1 then
                G:SetDifficulty(char.diff - 1)
                return nil
            end
        -- (back up after a step down only once the wait is over and a few zones have gone clean,
        -- one after another without a death: otherwise it went straight back to the tier it had
        -- just been dying on, and on up to the next, and died there again)
        -- (in the Abyss, a tier at a time, each held clean first: a fresh start went from where it
        -- was straight up to the top tier and died there)
        elseif char.diff < char.maxDiff and G.time >= (self.holdUntil or 0)
            and (((self.fails or 0) == 0 and char.diff < 4) or ((self.clean or 0) >= 3 and (char.diff < 4 or stocked()))) then
            G:SetDifficulty(char.diff + 1)
            self.clean = 0
            return nil
        end
    end
    -- The Lightless Key and a Dawnstone essence in hand, past the first difficulty: the Field of Oblivion.
    if char.diff >= 2 and o.progress and G:HiddenKeys() and (self.clean or 0) >= 1 and not self:Farming()
        and (char.diff < 4 or stocked()) then
        return ns.HIDDEN_ZONE
    end
    -- Three seals in hand and things going well: the Sealed Chamber.
    if char.diff >= 3 and o.progress and G:CanOpenSeal() and (self.clean or 0) >= 1 and not self:Farming()
        and (char.diff < 4 or stocked()) then
        return ns.SEAL_ZONE
    end
    if char.diff > 3 then return self:AbyssZone() end
    -- Farming: a discovered zone close to the character's level (no boss lairs while recovering).
    local farming = self:Farming()
    local best, bestLvl
    local cands = {}
    local cap = farming and (char.level - 1) or (char.level + 1)
    for _, z in ipairs(ns.ZONE_ORDER) do
        if ways[z.id] then
            local lvl = ns.ZoneLevel(z, char.diff)
            if not z.boss or (not farming and lvl <= char.level - 2) then
                if lvl <= cap and (not bestLvl or lvl > bestLvl) then best, bestLvl = z, lvl end
                cands[#cands + 1] = { z, lvl }
            end
        end
    end
    if not best then
        -- Nothing easy enough is known: the lowest zone there is.
        for _, c in ipairs(cands) do
            if not bestLvl or c[2] < bestLvl then best, bestLvl = c[1], c[2] end
        end
        return best and best.id or ns.ACTS[1].zones[1].id
    end
    -- With nothing pressing and no deaths to recover from, the blighted zone is worth the trip.
    local blight = G:Blight()
    if blight and not farming and ways[blight] and rng:chance(0.5) then return blight end
    local pool = {}
    for _, c in ipairs(cands) do
        if c[2] <= bestLvl and c[2] >= bestLvl - 2 then pool[#pool + 1] = c[1] end
    end
    return rng:pick(pool).id
end

function Bot:Town()
    local char, p, zone = G.char, G.player, G.zone
    local o = self.opts

    -- 0. A corpse carried back here: take it (and the gear on it) first.
    local hc = G:FindObject("herocorpse")
    if hc and not hc.used then
        self.status = ns.tr("마을: 시체 되찾기", "Town: taking back the corpse")
        if self:Reach(hc, "corpse") then G:Interact(hc) end
        return
    end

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

    -- 1b. Something carried that broke in the field (a weapon swapped out for a spare when it
    -- broke): the smith first, and it is worn again. (judged by what it does broken, nothing, a
    -- legendary sword went into the stash before the smith was reached, and the hero fought on
    -- with the magic mace it had picked up: six deaths in half an hour, a tier lower each time)
    local broken = false
    for _, it in ipairs(char.inv) do
        if Items.Broken(it) and not it.eth then broken = true; break end
    end
    if broken and o.equip and not self.smithed and char.gold >= G:RepairAllCost() then
        local npc = G:FindObject("npc_smith")
        self.status = ns.tr("마을: 대장장이", "Town: the smith")
        if self:Reach(npc, "smith") then
            G:RepairAll()
            self:EquipUpgrades()
            self.invSig = nil
        end
        return
    end

    -- 2. Stash: store the best legendaries and set pieces, put on a set that has come together.
    local junk, keep = 0, 0
    for _, item in ipairs(char.inv) do
        local v = self:Verdict(item)
        if v == "sell" then junk = junk + 1 elseif v == "vault" then keep = keep + 1 end
    end
    local plan = o.equip and not self.stashed and self:SetPlan() or nil
    if not self.stashed and (keep > 0 or plan) then
        local chest = G:FindObject("stash")
        if chest then
            self.status = ns.tr("마을: 보관함 정리", "Town: using the stash")
            if self:Reach(chest, "stash") then
                if plan then self:WearPlan(plan) end
                self:Deposit()
                self.stashed = true
                self.invSig = nil
            end
            return
        end
    end

    -- 3. The merchant: sell junk, restock potions and scrolls, buy clear upgrades, gamble spare gold.
    local price = G:PotionPrice()
    local wantLife = o.potion and char.potions.life < o.stock and char.gold >= price
    local wantMana = o.potion and char.potions.mana < floor(o.stock / 2) and char.gold >= price * 3
    local wantScroll = o.potion and (char.scrolls.tp or 0) < 5 and char.gold >= G:ScrollPrice("tp") * 4
    local wantGamble = o.gamble and Items.GamblePrice("ring", G:ShopLevel()) <= self:SpareGold() * 0.2
    if not self.shopped and (junk > 0 or wantLife or wantMana or wantScroll or wantGamble) then
        local npc = G:FindObject("npc_vendor")
        self.status = ns.tr("마을: 판매 및 보급", "Town: selling and restocking")
        if self:Reach(npc, "vendor") then
            if o.equip then self:EquipUpgrades() end
            if o.equip then self:MercGear() end
            if o.sell then self:SellJunk() end
            if o.potion then
                G:BuyPotion("life", o.stock - char.potions.life)
                G:BuyPotion("mana", floor(o.stock / 2) - char.potions.mana)
                -- Portal scrolls for the quick way home; the free rite is too slow in a bad fight.
                G:BuyScroll("tp", 10 - (char.scrolls.tp or 0))
            end
            if o.equip and G.vendor then
                for i = #G.vendor.items, 1, -1 do
                    local item = G.vendor.items[i]
                    if Items.Value(item) <= char.gold * 0.5 and G:CanCarry(item)
                        and G:PowerWith(item) > G:CurrentPower() * 1.08 then
                        if G:BuyItem(i) then self:EquipUpgrades() end
                    end
                end
            end
            if o.equip then self:UseStones() end
            self:Gamble()
            self.shopped = true
            self.invSig = nil
            self.bagsStuck = G:BagsFull()
        end
        return
    end

    -- 4. The captain: bring a fallen hireling back, or hire one once it can be afforded (an archer
    -- behind those who fight up close, a shieldbearer in front of those who do not).
    local mc = G:Merc()
    local wantRevive = o.enhance and mc and mc.dead and char.gold >= G:ReviveCost()
    local wantHire = o.enhance and not char.hire and char.gold >= G:HireCost() * 1.5
    if not self.hired and (wantRevive or wantHire) then
        local npc = G:FindObject("npc_captain")
        self.status = ns.tr("마을: 용병 대장", "Town: the captain")
        if self:Reach(npc, "captain") then
            if wantRevive then G:ReviveMerc() else G:Hire(CLASSES[char.class].melee and "archer" or "guard") end
            if o.equip then self:MercGear() end
            self.hired = true
            self.invSig = nil
        end
        return
    end

    -- 5. The smith: mend what is worn (gear that breaks in the field does nothing), then put spare
    -- gold into enhancement.
    local wantRepair = o.equip and G:RepairAllCost() > 0 and char.gold >= G:RepairAllCost()
    local wantEnhance = o.enhance and self:BestEnhance(self:SpareGold() * 0.6) ~= nil
    if not self.smithed and (wantRepair or wantEnhance) then
        local npc = G:FindObject("npc_smith")
        self.status = ns.tr("마을: 대장장이", "Town: the smith")
        if self:Reach(npc, "smith") then
            if o.equip then G:RepairAll() end
            if o.enhance then
                for _ = 1, 80 do
                    local slot = self:BestEnhance(self:SpareGold() * 0.6)
                    if not slot or not G:Enhance("equip", slot) then break end
                end
            end
            self.smithed = true
        end
        return
    end

    -- 6. Leave town. (Bags that are still full after selling and stashing stay so in the field:
    -- not a reason to come straight back.)
    self.bagsStuck = G:BagsFull()
    if G.away and self.resume then
        local portal = G:FindObject("portal")
        self.status = ns.tr("마을: 사냥터로 복귀", "Town: returning to the field")
        if portal and self:Reach(portal, "portal") then
            self.resume = false
            self.shopped, self.smithed, self.hired, self.stashed = false, false, false, false
            G:Interact(portal)
        end
        return
    end
    local dest = self:Destination()
    if not dest then return end
    local gate = G:FindObject("waygate")
    self.status = ns.tr("마을: 차원문으로 이동", "Town: heading to the Waygate")
    if self:Reach(gate, "waygate") then
        self.shopped, self.smithed, self.hired, self.stashed = false, false, false, false
        self.resume = false
        if G:WaygateTravel(dest) and type(dest) == "string" then self.lastZone = dest end
        self.exploreGoal, self.target = nil, nil
    end
end

---------------------------------------------------------------------------
-- Field
---------------------------------------------------------------------------
function Bot:Threats()
    local p, map, t = G.player, G.zone.map, G.time
    local list, out = G.zone.monsters, {}
    local ranged = not CLASSES[G.char.class].melee
    local cur = self.target
    for i = 1, #list do
        local m = list[i]
        if not m.dead and (self.blacklist[m.uid] or 0) <= t
            and not ((m.physRes or 0) >= 1 and (self.skipPhysImm or 0) > t and (m.rarity or 0) < 3 and not m.named) then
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
                elseif ranged then
                    -- Across water or a chasm: a class that can shoot it does.
                    want = d2 < 90 and map:los(p.x, p.y, m.x, m.y)
                else
                    -- A melee class has to walk around, and only bothers for something that is shooting at it.
                    want = m.awake and m.range and d2 < 110 and map:los(p.x, p.y, m.x, m.y)
                    m.botFar = want or nil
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

-- The ready skill of a role with the most points in it. skipActive leaves out buffs still running.
-- Skill roles that strike a target, and those that strike all about the hero (for Fight's answer
-- to a physical immunity).
local BITE_AT = { single = true, nuke = true, aoeTarget = true, line = true, multi = true, poke = true, dot = true,
    opener = true, finisher = true, gap = true }
local BITE_SELF = { aoeSelf = true, zoneSelf = true }

function Bot:Pick(role, skipActive)
    local char, p = G.char, G.player
    local best, br
    for _, id in ipairs(CLASSES[char.class].skills) do
        local s = SKILLS[id]
        if s.ai == role then
            local r = char.skills[id] or 0
            if r > 0 and (not br or r > br) and not (skipActive and p.buffs[id]) and G:SkillReady(id) then
                best, br = id, r
            end
        end
    end
    return best
end

local function hasSentry(id)
    local list = G.zone.effects
    for i = 1, #list do
        if list[i].kind == "sentry" and list[i].skill.id == id and list[i].untilT - G.time > 1 then return true end
    end
    return false
end

-- Skill use follows each skill's role (its `ai` field in Data.lua), so it works for any build.
-- Keeps up what should always be up: the oath the build favours most, a shape worn, and the
-- companions that stay until dismissed. Returns true when it used a skill.
function Bot:Upkeep()
    local char, p = G.char, G.player
    if p.act then return false end
    local cls = CLASSES[char.class]
    local plan = cls.skillPlan
    local oath, ow
    -- Of companions that exclude one another (a group), only the one the build favours most.
    local best, bw = {}, {}
    for _, id in ipairs(cls.skills) do
        local s, r = SKILLS[id], char.skills[id] or 0
        if r > 0 and s.ai == "summon" and s.group then
            local w = (plan[id] or 0.01) * 100 + r
            if not bw[s.group] or w > bw[s.group] then best[s.group], bw[s.group] = id, w end
        end
    end
    for _, id in ipairs(cls.skills) do
        local s = SKILLS[id]
        local r = char.skills[id] or 0
        if r > 0 then
            if s.ai == "aura" then
                local w = (plan[id] or 0.01) * 100 + r
                if not ow or w > ow then oath, ow = id, w end
            elseif s.ai == "form" then
                if not p.buffs[id] and G:SkillReady(id) then return self:Use(id, nil, p.x, p.y) or true end
            elseif s.ai == "summon" and (not s.group or best[s.group] == id) then
                if G:MinionCount(s) < G:MinionCap(s, G:SkillRank(id)) and G:SkillReady(id)
                    and (not s.dur or self.target) then
                    return self:Use(id, nil, p.x, p.y) or true
                end
            end
        end
    end
    if oath and char.aura ~= oath and G:SkillReady(oath) then return self:Use(oath, nil, p.x, p.y) or true end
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
    if not CLASSES[cls].melee then
        for i = 1, #threats do
            local m = threats[i]
            if m.def.ai == "exploder" and m.botD < 6 then tgt = m; break end
        end
    end
    -- A target that takes no damage for a while (out of reach, behind cover) is dropped.
    if tgt ~= self.watch then
        self.watch, self.watchLife, self.watchT = tgt, tgt.life, G.time
        self.watch0, self.watch0T = tgt.life, G.time
    elseif tgt.life < self.watchLife then
        self.watchLife, self.watchT = tgt.life, G.time
        -- Hurt, but so slowly it would take minutes: an immunity that only a sliver of the hero's
        -- damage gets through (a stone-skinned brute against a sword). Left be, as a player skips
        -- an immune; not a lord or a quest's named foe, which have to fall.
        if G.time - self.watch0T > 12 then
            if self.watch0 - tgt.life < tgt.maxLife * 0.05 and tgt.rarity < 3 and not tgt.named then
                self.blacklist[tgt.uid] = G.time + 90
                -- (an immunity met once is met again: the others of its kind are passed by from the
                -- first, not stood against for twelve seconds each; tried again after a while, when
                -- the gear or the hireling may have changed)
                if (tgt.physRes or 0) >= 1 then self.skipPhysImm = G.time + 1800 end
                self.watch, self.target = nil, nil
                return
            end
            self.watch0, self.watch0T = tgt.life, G.time
        end
    elseif G.time - self.watchT > (tgt.botFar and 18 or 6) then
        self.blacklist[tgt.uid] = G.time + 30
        self.watch, self.target = nil, nil
        return
    end
    self.target = tgt
    self.status = ns.tr("전투: ", "Fighting: ") .. T(tgt.name)
    -- (the champion or lord the hero is up against, for Routed)
    if (tgt.rarity or 0) >= 1 then self.toughFoe, self.toughT = tgt.pack or tgt.uid, G.time end
    if p.act then return end

    local melee = CLASSES[cls].melee
    local d = dist(p, tgt)
    local n = #threats
    local strong = tgt.rarity >= 1
    local elite = tgt.rarity >= 2
    local close = countWithin(threats, p.x, p.y, 3.0)
    local around = countWithin(threats, tgt.x, tgt.y, 2.8)
    local sight = d <= 10 and map:los(p.x, p.y, tgt.x, tgt.y)
    local lifeFrac = p.life / p.st.maxLife
    local id

    -- Staying alive.
    if lifeFrac < 0.35 then
        id = self:Pick("panic", true)
        if id then return self:Use(id, nil, p.x, p.y) end
    end
    if lifeFrac < 0.55 then
        id = self:Pick("heal")
        if id then return self:Use(id, nil, p.x, p.y) end
    end
    -- Oaths, shapes and companions are kept up.
    if self:Upkeep() then return end
    -- Something immune to blows: the build's best ready skill that is not a plain blow (magic, an
    -- element, poison), as a player turns to the one skill that bites.
    if (tgt.physRes or 0) >= 0.75 and (sight or d < 2.6) then
        local best, br
        for _, sid in ipairs(CLASSES[cls].skills) do
            local s = SKILLS[sid]
            local r = char.skills[sid] or 0
            local bites = s.magic or s.poison or (s.element and s.element ~= "phys")
            local self_ = BITE_SELF[s.ai]
            if bites and s.mult and r > 0 and (BITE_AT[s.ai] or (self_ and d < 3)) and (not br or r > br)
                and G:SkillReady(sid) then
                best, br = sid, r
            end
        end
        if best then
            if BITE_SELF[SKILLS[best].ai] then return self:Use(best, nil, p.x, p.y) end
            return self:Use(best, tgt, tgt.x, tgt.y)
        end
    end
    if elite or n >= 5 then
        id = self:Pick("horde")
        if id then return self:Use(id, nil, p.x, p.y) end
    end
    if lifeFrac < 0.6 and close >= 2 then
        id = self:Pick("guard", true)
        if id then return self:Use(id, nil, p.x, p.y) end
    end
    -- Buffs.
    id = self:Pick("longbuff", true)
    if id then return self:Use(id, nil, p.x, p.y) end
    if n >= 2 or strong then
        id = self:Pick("buff", true)
        if id then return self:Use(id, nil, p.x, p.y) end
    end
    if elite then
        id = self:Pick("burst", true)
        if id then return self:Use(id, nil, p.x, p.y) end
    end
    -- Curses: weaken a crowd, expose what will take a while to kill.
    if close >= 3 or (elite and d < 4.5) then
        id = self:Pick("weaken")
        if id then return self:Use(id, nil, p.x, p.y) end
    end
    if (elite and d < 4.5) or close >= 4 then
        id = self:Pick("expose")
        if id then return self:Use(id, nil, p.x, p.y) end
    end
    if elite and sight and (tgt.vulnUntil or 0) < G.time + 1 then
        id = self:Pick("mark")
        if id then return self:Use(id, tgt, tgt.x, tgt.y) end
    end
    -- Helpers that fight alongside.
    if (elite or n >= 3) and sight and d <= 8 then
        id = self:Pick("sentry")
        if id and not hasSentry(id) then return self:Use(id, tgt, tgt.x, tgt.y) end
    end
    -- Everything around the hero.
    if close >= 2 or (melee and elite and d < 2.6) then
        id = self:Pick("aoeSelf")
        if id then return self:Use(id, nil, p.x, p.y) end
    end
    if melee then
        if d > 4 and d < 8 and map:walkLine(p.x, p.y, tgt.x, tgt.y, 0.3) then
            id = self:Pick("gap")
            if id then return self:Use(id, tgt, tgt.x, tgt.y) end
        end
        if strong and d < 2.6 then
            id = self:Pick("stun")
            if id then return self:Use(id, tgt, tgt.x, tgt.y) end
        end
        if d < 2.6 and tgt.life > tgt.maxLife * 0.8 then
            id = self:Pick("opener")
            if id then return self:Use(id, tgt, tgt.x, tgt.y) end
        end
        -- Something that cannot be walked up to gets whatever can be thrown at it.
        if sight and d > 3.2 and (tgt.botFar or not map:walkLine(p.x, p.y, tgt.x, tgt.y, 0.3)) then
            id = self:Pick("poke")
            if id then return self:Use(id, tgt, tgt.x, tgt.y) end
        end
    else
        if close >= 2 then
            id = self:Pick("zoneSelf")
            if id then return self:Use(id, nil, p.x, p.y) end
        end
        if self:Kite(threats) then return end
    end
    -- Area skills where the enemies are.
    if sight and (elite or around >= 3) then
        id = self:Pick("aoeTarget")
        if id then return self:Use(id, tgt, tgt.x, tgt.y) end
    end
    if (sight or melee) and (strong or tgt.life > tgt.maxLife * 0.5) and (not melee or d < 7) then
        id = self:Pick("nuke")
        if id then return self:Use(id, tgt, tgt.x, tgt.y) end
    end
    if tgt.life < tgt.maxLife * 0.35 and strong then
        id = self:Pick("finisher")
        if id then return self:Use(id, tgt, tgt.x, tgt.y) end
    end
    if sight and (n >= 2 or elite) then
        id = self:Pick("line") or self:Pick("multi")
        if id then return self:Use(id, tgt, tgt.x, tgt.y) end
    end
    if strong and not tgt.poison and not tgt.bleed and (sight or melee) then
        id = self:Pick("dot")
        if id then return self:Use(id, tgt, tgt.x, tgt.y) end
    end
    id = self:Pick("single") or CLASSES[cls].basic
    return self:Use(id, tgt, tgt.x, tgt.y)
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

function Bot:WantDrop(d)
    local char, o = G.char, self.opts
    if d.taken or d.unreachable or d.dropped then return false end
    if d.gold or d.stone then return true end
    if d.potion then return char.potions[d.potion] < ns.MAX_POTIONS end
    if d.item then
        if d.botWant == nil then
            local it = d.item
            local b = ns.BASES[it.base]
            -- (a plain socketed piece only when the stones held spell out something in it that beats
            -- what is worn: picked up whatever the stones, they filled the bags and were sold)
            if (o.equip and G:IsUpgrade(it))
                or (o.equip and inscribable(it, char.class) and it.ilvl >= char.level - 6 and worthInscribing(it)) then
                d.botWant = true
            elseif it.rarity >= o.lootMin then
                -- (a magic piece, only to be sold, is taken while the bags keep room for better: with
                -- the charms in them, the bags filled after two or three and every few fights were
                -- a trip to town)
                d.botWant = (it.rarity <= 2 and not b.charm and not b.jewel) and "spare" or true
            else
                d.botWant = false
            end
        end
        if not G:CanCarry(d.item) then
            -- (something worth having that does not fit: room is made for it, or it is the
            -- reason for a trip to town)
            if d.botWant == true then self.wantRoom = { drop = d, zone = G.zone } end
            return false
        end
        if d.botWant == "spare" then
            local w, h = Items.Size(d.item)
            return G:BagFree() - w * h >= 12
        end
        return d.botWant
    end
    return false
end

-- Room in the bags for something worth more, as a Diablo II player drops a blue to pick up a
-- gold: magic pieces carried only to be sold go back on the ground, the cheapest first, and only
-- when dropping them makes room. (it went to town whenever a body armor would not fit, with the
-- bags half full of such pieces: a trip every minute or two in the Abyss)
function Bot:MakeRoom(item)
    local char, o = G.char, self.opts
    local spare = {}
    for _, it in ipairs(char.inv) do
        local b = ns.BASES[it.base]
        if it.rarity <= 2 and not b.charm and not b.jewel and not it.leg
            and not (o.equip and not it.unid and G:IsUpgrade(it)) then
            spare[#spare + 1] = it
        end
    end
    if #spare == 0 then return false end
    table.sort(spare, function(a, b) return Items.Value(a) < Items.Value(b) end)
    -- (how many must go: the fewest, cheapest first, that let it in)
    local gone, need = {}, nil
    for n, it in ipairs(spare) do
        gone[it] = true
        local list = { item }
        for _, x in ipairs(char.inv) do
            if not gone[x] then list[#list + 1] = x end
        end
        if #list <= ns.INV_SIZE and Items.BagLayout(list) then need = n; break end
    end
    if not need then return false end
    for n = 1, need do
        for i, x in ipairs(char.inv) do
            if x == spare[n] then G:DropItem(i); break end
        end
    end
    self.invSig = nil
    return true
end

function Bot:BestDrop()
    local p, map = G.player, G.zone.map
    -- Stay with the drop already chosen. The nearest one in a straight line can change while
    -- walking around water, and switching back and forth gets nowhere.
    local cur = self.dropGoal
    if cur then
        if cur.zone == G.zone and self:WantDrop(cur.drop) then
            if G.time - cur.t < 25 then return cur.drop end
            cur.drop.unreachable = true
        end
        self.dropGoal = nil
    end
    local best, bd
    for _, d in ipairs(G.zone.drops) do
        if map:isExplored(floor(d.x), floor(d.y)) then
            local dd = dist(p, d)
            if dd < 16 and (not bd or dd < bd) and self:WantDrop(d) then best, bd = d, dd end
        end
    end
    if best then self.dropGoal = { drop = best, t = G.time, zone = G.zone } end
    return best
end

-- The potions gave out against the same champion or lord a second time (thorns that hurt more than
-- the blows do, an aura the hero cannot stand): back through the portal would only meet it again
-- and burn the gold on more potions. Leave this run (a new one has new monsters) and farm a while.
-- (So too a third time in the same run of an area, whatever it was against.)
function Bot:Routed()
    -- (asked again every moment the recall is being cast: the one answer holds)
    local p = G.player
    if p.act and p.act.recall then return self.routedNow or false end
    local uid = self.toughFoe
    local routed = false
    if uid and G.time - (self.toughT or -1e9) <= 30 then
        local r = self.routs or {}
        self.routs = r
        r[uid] = (r[uid] or 0) + 1
        routed = r[uid] >= 2
    end
    local run = self.potRun
    if not run or run.zone ~= G.zone then run = { zone = G.zone, n = 0 }; self.potRun = run end
    run.n = run.n + 1
    routed = routed or run.n >= 3
    self.routedNow = routed
    if not routed then return false end
    self.toughFoe, self.potRun = nil, nil
    self.farmLevel = G.char.level + 1
    self.farmT = G.time + 900
    G:Log(ns.tr("자동사냥: 감당하기 힘든 정예 - 잠시 다른 곳에서 파밍한 뒤 재도전합니다.",
        "Auto-play: an elite too tough for now - farming elsewhere before trying again."), 1, 0.7, 0.3)
    return true
end

function Bot:Recall(resume)
    local p = G.player
    self.status = ns.tr("마을로 귀환 중", "Recalling to town")
    if p.act and p.act.recall then return end
    if not p.act then
        self.resume = resume
        self.shopped, self.smithed, self.hired = false, false, false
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
        -- Out of potions and nearly dead: get out if nothing is on top of us, or with a portal
        -- scroll (a moment's casting) even if something is.
        if char.potions.life == 0 and ((p.life < p.st.maxLife * 0.25 and threats[1].botD > 5)
            or (p.life < p.st.maxLife * 0.35 and (char.scrolls.tp or 0) > 0)) then
            return self:Recall(not self:Routed())
        end
        return self:Fight(threats)
    end
    self.target = nil
    if o.fight and self:Upkeep() then
        self.status = ns.tr("전투 준비", "Making ready")
        return
    end

    if o.loot then
        local d = self:BestDrop()
        if d then
            self.status = ns.tr("전리품 줍는 중", "Looting")
            if not (p.intent and p.intent.kind == "pickup" and p.intent.drop == d) then G:CmdPickup(d) end
            return
        end
    end

    -- The hero's corpse: take back what it keeps.
    for _, obj in ipairs(zone.objects) do
        if obj.kind == "herocorpse" and not obj.used and not obj.botSkip then
            self.status = ns.tr("시체 되찾는 중", "Recovering the corpse")
            if not (p.intent and p.intent.kind == "interact" and p.intent.obj == obj) then
                G:CmdInteract(obj)
                obj.botTries = (obj.botTries or 0) + 1
                if obj.botTries > 60 then obj.botSkip = true; self.corpseGiveUp = char.corpse end
            end
            return
        end
    end

    -- Something worth having that the bags have no room for: make room by dropping what was
    -- carried only to be sold, or take a quick trip to town and back. Bags nearly full do too.
    local wr = self.wantRoom
    if wr and (wr.zone ~= G.zone or wr.drop.taken or G:CanCarry(wr.drop.item)) then wr, self.wantRoom = nil, nil end
    if wr and o.sell and not self.bagsStuck then
        self.wantRoom = nil
        if not self:MakeRoom(wr.drop.item) then return self:Recall(true) end
    end
    if o.sell and G:BagFree() < 4 and not self.bagsStuck then return self:Recall(true) end
    -- Potions gone: quick trip to town and back.
    if o.potion and char.potions.life == 0 and char.gold >= G:PotionPrice() * 3 then return self:Recall(not self:Routed()) end
    -- Worn gear nearly worn out, or broken, that can be mended: back to the smith with it before
    -- it breaks, as Diablo II players go when the icon turns yellow. (only once broken, with fewer
    -- trips to town for bag space, the hero's best weapon broke in the field)
    if o.equip then
        local cost = G:RepairAllCost()
        if cost > 0 and char.gold >= cost then
            for _, it in pairs(char.equip) do
                if not it.eth and (Items.Worn(it) or Items.Broken(it)) then return self:Recall(true) end
            end
        end
    end

    local q, state = G:CurrentQuest()
    local needForward = false
    if o.quest and q and (o.progress or q.act <= zone.act) then
        if state == 2 or state == 0 then
            -- Hand in, or pick up the next quest.
            return self:Recall(false)
        elseif self:Ready(q) then
            if q.act ~= zone.act then return self:Recall(false) end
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
        local want = (obj.kind == "chest" or obj.kind == "shrine")
            or (obj.kind == "urn" and dist(p, obj) < 7)
        if want and not obj.used and not obj.botSkip and map:isExplored(floor(obj.x), floor(obj.y)) then
            self.status = (obj.kind == "shrine") and ns.tr("성소로 가는 중", "Going to a shrine")
                or (obj.kind == "urn") and ns.tr("통 부수는 중", "Breaking barrels") or ns.tr("상자 여는 중", "Opening a chest")
            if not (p.intent and p.intent.kind == "interact" and p.intent.obj == obj) then
                G:CmdInteract(obj)
                obj.botTries = (obj.botTries or 0) + 1
                if obj.botTries > 40 then obj.botSkip = true end
            end
            return
        end
    end

    -- A way down to a side dungeon and its hoard, once seen: worth the detour once a session, or
    -- again after a while when farming (on the way on, only if the hero is up to its level).
    if not zone.def.side then
        local side = G:FindObject("exit", function(e) return e.side end)
        if side and map:isExplored(floor(side.x), floor(side.y)) then
            local runs = self.sideRuns or {}
            self.sideRuns = runs
            local last = runs[side.to]
            local sideLevel = ns.ZoneLevel(ns.ZONES[side.to], char.diff)
            local due = (not last) or (not needForward and G.time - last > 1800)
            if due and (not needForward or char.level >= sideLevel - 1) and (side.botTries or 0) <= 60 then
                self.status = ns.tr("곁가지 던전으로", "Into a side dungeon")
                if not (p.intent and p.intent.kind == "interact" and p.intent.obj == side) then G:CmdInteract(side) end
                side.botTries = (side.botTries or 0) + 1
                -- (Counted as visited once the hero is on the way in.)
                if dist(p, side) < 3.5 then runs[side.to] = G.time end
                return
            end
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
    if not zone.botDone then
        zone.botDone = true
        self.clean = (self.clean or 0) + 1
    end
    return self:Recall(false)
end

---------------------------------------------------------------------------
function Bot:Think()
    local p = G.player
    if p.dead then
        if G.char.fallen then
            -- One life, and it is spent: nothing more to do.
            self.status = ns.tr("영웅이 쓰러졌습니다", "The hero has fallen")
            return
        end
        self.status = ns.tr("부활 대기", "Waiting to respawn")
        if G.time - (p.deathT or 0) > 2.5 then
            self.resume, self.shopped, self.stashed, self.target, self.exploreGoal = false, false, false, nil, nil
            self.smithed, self.hired = false, false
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
        -- Whatever it was walking to cannot be reached: leave it.
        local it = p.intent
        if it and it.kind == "pickup" then it.drop.unreachable = true end
        if it and it.kind == "interact" and (it.obj.kind == "chest" or it.obj.kind == "shrine" or it.obj.kind == "urn") then
            it.obj.botSkip = true
        end
        G:CmdStop()
        local map = G.zone.map
        for _ = 1, 12 do
            local x, y = p.x + rng:range(-4, 4), p.y + rng:range(-4, 4)
            if map:canFit(x, y, 0.3) and G:CmdMove(x, y) then break end
        end
    end
end
