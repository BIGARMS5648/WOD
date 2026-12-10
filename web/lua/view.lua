-- Ashen Abyss (web): what the page's windows show, read from the game. Texts are built here (in
-- the player's language, with the game's own numbers); the page lays them out. Colour codes
-- (|cffRRGGBB ... |r) are kept for the page to turn into colour.
local ns, Json = ...
local Web = _G.Web
local G, Bot, Items, T = ns.Game, ns.Bot, ns.Items, ns.T
local SKILLS, CLASSES = ns.SKILLS, ns.CLASSES
local floor, max, min = math.floor, math.max, math.min
local tr, enc = ns.tr, Json.encode

local function hex(r, g, b) return string.format("#%02x%02x%02x", floor(r * 255), floor(g * 255), floor(b * 255)) end

-- An item as a cell shows it.
local function itemView(item, forMerc)
    if not item then return false end
    local char = G.char
    local r, g, b = Items.Color(item)
    local unusable
    if forMerc then
        local mc = G:Merc()
        unusable = mc and mc.level < Items.ReqLevel(item)
    else
        unusable = not Items.Usable(item, char.class) or char.level < Items.ReqLevel(item) or not G:MeetsReq(item)
    end
    local stones = {}
    for i = 1, item.sockets or 0 do stones[i] = item.stones and item.stones[i] and item.stones[i][1] or false end
    return {
        icon = Items.Icon(item) or false, name = Items.Name(item), color = hex(r, g, b), rarity = item.rarity,
        plus = item.plus or 0, sockets = item.sockets or 0, stones = stones, unid = item.unid or false,
        broken = Items.Broken(item) or false, unusable = unusable and true or false, abyssal = item.abyssal or false,
        charm = ns.BASES[item.base].charm and true or false, slot = Items.SlotOf(item),
    }
end
Web.itemView = itemView

local function tipLines(item, compare)
    local char = G.char
    local lines = Items.Tooltip(item, char.class, char.equip)
    local out = {}
    for _, l in ipairs(lines) do
        out[#out + 1] = { l[1] or "", hex(l[2] or 1, l[3] or 1, l[4] or 1) }
    end
    if compare and Items.Usable(item, char.class) and not item.unid then
        if char.level < Items.ReqLevel(item) or not G:MeetsReq(item) then
            -- (worn now it would only weigh the hero down: say why instead of a power change)
            out[#out + 1] = { tr("아직 착용할 수 없습니다", "Cannot be worn yet"), "#ff6666" }
        else
            local diff = (G:PowerWith(item) / max(1, G:CurrentPower()) - 1) * 100
            out[#out + 1] = { string.format("%s %+.1f%%", tr("전투력 변화:", "Power change:"), diff), diff >= 0 and "#66ff66" or "#ff6666" }
        end
    end
    return out
end

-- The tooltip of an item somewhere: where = inv | equip | equip2 | vendor | vault | merc.
function Web.ItemTip(where, key, compare)
    local char = G.char
    local item
    if where == "inv" then item = char.inv[key]
    elseif where == "equip" then item = char.equip[key]
    elseif where == "equip2" then item = char.equip2 and char.equip2[key]
    elseif where == "vendor" then item = G.vendor and G.vendor.items[key]
    elseif where == "vault" then item = G.vault and G.vault[key]
    elseif where == "merc" then local mc = G:Merc(); item = mc and mc.equip and mc.equip[key] end
    if not item then return "null" end
    local out = { lines = tipLines(item, compare) }
    -- What is worn now, beside it.
    if compare and where ~= "equip" then
        local slot = Items.SlotOf(item)
        local eq = char.equip[(slot == "ring") and "ring1" or slot]
        if eq and eq ~= item then out.worn = tipLines(eq, false) end
    end
    if where == "vendor" then
        out.price = Items.Value(item)
        -- (a ware's own sale price beside its cost read as a second price: only the cost is told)
        local sells = tr("판매가: ", "Sells for: ")
        for i = #out.lines, 1, -1 do
            if out.lines[i][1]:sub(1, #sells) == sells then table.remove(out.lines, i) end
        end
    end
    return enc(out)
end

---------------------------------------------------------------------------
-- Bags and gear
---------------------------------------------------------------------------
function Web.Inv()
    local char = G.char
    local equip, equip2, inv = {}, {}, {}
    for _, slot in ipairs(ns.EQUIP_SLOTS) do
        equip[slot] = itemView(char.equip[slot])
    end
    for _, slot in ipairs({ "weapon", "offhand" }) do equip2[slot] = itemView(char.equip2 and char.equip2[slot]) end
    local cur = G:CurrentPower()
    for i, it in ipairs(char.inv) do
        local v = itemView(it)
        v.better = (not it.unid) and Items.Usable(it, char.class) and G:PowerWith(it) > cur * 1.02 or false
        inv[i] = v
    end
    -- Where each thing lies in the bags' grid.
    local layout = Items.BagLayout(char.inv, true) or {}
    for i, v in ipairs(inv) do
        local at = layout[i]
        if at then v.at = at end
    end
    return enc({ equip = equip, equip2 = equip2, inv = inv, size = ns.INV_SIZE, bagW = ns.BAG_W, bagH = ns.BAG_H,
        free = G:BagFree(), gold = char.gold, power = floor(cur),
        weaponSet = char.weaponSet or 1, name = char.name, class = T(CLASSES[char.class].name), level = char.level,
        sprite = CLASSES[char.class].sprite })
end

---------------------------------------------------------------------------
-- The character sheet
---------------------------------------------------------------------------
function Web.Char()
    local char, pl = G.char, G.player
    local st = pl.st
    local out = { name = char.name, class = T(CLASSES[char.class].name), level = char.level, rank = char.rank or 0,
        xp = char.xp, xpNeed = ns.XpForLevel(char.level), rankXp = char.rankXp or 0, rankNeed = G:RankNeed(),
        maxLevel = char.level >= ns.MAX_LEVEL, statPts = char.statPts or 0, respecCost = G:RespecCost(), respec = char.respec or 0 }
    local attrs = {}
    for _, key in ipairs(ns.STAT_KEYS) do
        attrs[#attrs + 1] = { key = key, name = T(ns.STAT_NAMES[key]), base = char.stats[key], total = st[key] }
    end
    out.attrs = attrs
    out.vals = {
        dmg = floor(st.dmgMin * (1 + st.dmgPct / 100)) .. " - " .. floor(st.dmgMax * (1 + st.dmgPct / 100)),
        speed = string.format("%.2f", st.weaponSpeed / (1 + st.haste / 100)) .. tr("초", "s"),
        acc = ns.comma(floor(st.acc)), eva = ns.comma(floor(st.eva)),
        life = (pl.dead and 0 or math.ceil(max(0, pl.life))) .. " / " .. st.maxLife, lifeRegen = string.format("%.1f", st.lifeRegen),
        mana = floor(pl.mana) .. " / " .. st.maxMana, manaRegen = string.format("%.1f", st.manaRegen),
        crit = string.format("%.1f%%", st.crit),
        armor = ns.comma(st.armor) .. "  (-" .. floor(G:ArmorReduction(st.armor, char.level) * 100 + 0.5) .. "%)",
        block = floor(st.block) .. "%", move = floor(st.moveSpeed / 5 * 100 + 0.5) .. "%", skills = "+" .. st.plusSkills,
        mf = floor(st.mf) .. "%", gf = floor(st.gf) .. "%", leech = string.format("%.1f%%", st.leech), dr = floor(st.dr) .. "%",
        pen = floor(st.pen) .. "%", sunder = floor(st.sunder) .. "%", recovery = "+" .. floor(st.recovery) .. "%",
        kills = ns.comma(char.kills) .. " / " .. char.deaths,
    }
    local res = {}
    for _, el in ipairs({ "fire", "cold", "light", "poison" }) do res[el] = floor(st.res[el]) end
    out.res, out.maxRes = res, st.maxRes
    out.diff = T(G:Diff().name)
    local sets = {}
    if st.sets then
        for _, id in ipairs(ns.SET_ORDER) do
            local n = st.sets[id]
            if n then sets[#sets + 1] = T(ns.SETS[id].name) .. " " .. n .. " / " .. #ns.SETS[id].pieces end
        end
    end
    out.sets = sets
    return enc(out)
end

---------------------------------------------------------------------------
-- Skills
---------------------------------------------------------------------------
local function skillTip(id)
    local s = SKILLS[id]
    if not s then return {} end
    local char = G.char
    local rank = G:SkillRank(id)
    local lines = { { T(s.name), "#ffd966" } }
    if not s.basic then
        local plus = ((char.skills[id] or 0) > 0) and G.player.st.plusSkills or 0
        lines[#lines + 1] = { tr("단계 ", "Rank ") .. (char.skills[id] or 0) .. ((plus > 0) and (" +" .. plus) or "") .. " / " .. s.maxRank, "#cccccc" }
    end
    lines[#lines + 1] = { T(s.desc), "#ffffff" }
    local r = max(1, rank)
    local syn = G:SkillSynergy(s)
    -- The rank-dependent figures, as one list, so the tip can give them at this rank and, as
    -- Diablo II's "Next Level" does, at the next one.
    local function ranked(r)
        local out = {}
        if s.mult then
            out[#out + 1] = { tr("무기 피해의 ", "Weapon damage: ") .. floor(s.mult(r) * syn * 100 + 0.5) .. "%"
                .. ((s.hits and s.hits > 1) and (" x " .. s.hits) or ""), "#99ff99" }
        end
        if s.count then out[#out + 1] = { tr("개수 ", "Count ") .. s.count(r), "#99ff99" } end
        if s.vuln then out[#out + 1] = { tr("적이 받는 피해 +", "Enemies take +") .. floor(s.vuln(r)) .. "%", "#99ff99" } end
        if s.weak then out[#out + 1] = { tr("적이 주는 피해 -", "Enemies deal -") .. floor(min(75, s.weak(r))) .. "%", "#99ff99" } end
        if s.stun then
            local v = (type(s.stun) == "function") and s.stun(r) or s.stun
            out[#out + 1] = { tr("기절 ", "Stun ") .. string.format("%.1f", v) .. tr("초", "s"), "#99ff99" }
        end
        if s.mana and s.mana(r) > 0 then out[#out + 1] = { tr("마나 ", "Mana ") .. string.format("%.1f", s.mana(r)), "#80b3ff" } end
        local cd = G:SkillCooldown(s, r)
        if cd > 0 then out[#out + 1] = { tr("재사용 대기시간 ", "Cooldown ") .. string.format("%.1f", cd) .. tr("초", "s"), "#cccccc" } end
        return out
    end
    local now = ranked(r)
    for _, l in ipairs(now) do lines[#lines + 1] = l end
    if s.dur then lines[#lines + 1] = { tr("지속 ", "Lasts ") .. s.dur .. tr("초", "s"), "#cccccc" } end
    local learned = char.skills[id] or 0
    if not s.basic and not s.passive and rank >= 1 and learned < s.maxRank then
        local nxt, seen, changed = ranked(r + 1), {}, {}
        for _, l in ipairs(now) do seen[l[1]] = true end
        for _, l in ipairs(nxt) do if not seen[l[1]] then changed[#changed + 1] = { l[1], "#b3b3b3" } end end
        if #changed > 0 then
            lines[#lines + 1] = { tr("다음 단계", "Next rank"), "#f2cc73" }
            for _, l in ipairs(changed) do lines[#lines + 1] = l end
        end
    end
    -- A passive's own figures, as Diablo II's tip gives them: what it gives now, and at the next
    -- rank (it said only "raises damage, accuracy and critical chance", with no number at all).
    if s.passive then
        local learned = char.skills[id] or 0
        local st = G.player and G.player.st
        local bonus = st and (st.plusSkills + (st.treePlus[s.tree] or 0)) or 0
        local function figures(r, color)
            local t = s.passive(r, char.level)
            local keys = {}
            for k, v in pairs(t) do if v ~= 0 then keys[#keys + 1] = k end end
            table.sort(keys)
            for _, k in ipairs(keys) do lines[#lines + 1] = { Items.AffixText(k, t[k]), color } end
        end
        if learned > 0 then
            lines[#lines + 1] = { tr("현재 단계", "Current rank"), "#f2cc73" }
            figures(learned + bonus, "#99ff99")
        end
        if learned < s.maxRank then
            lines[#lines + 1] = { tr("다음 단계", "Next rank"), "#f2cc73" }
            figures(learned + 1 + bonus, "#b3b3b3")
        end
    end
    if s.req and s.req > 1 then
        lines[#lines + 1] = { tr("필요 레벨 ", "Requires level ") .. s.req, char.level >= s.req and "#b3b3b3" or "#ff5a4d" }
    end
    if s.pre then
        for _, pre in ipairs(s.pre) do
            local ok = (char.skills[pre] or 0) > 0
            lines[#lines + 1] = { tr("선행 기술: ", "Requires: ") .. T(SKILLS[pre].name), ok and "#b3b3b3" or "#ff5a4d" }
        end
    end
    if s.syn then
        lines[#lines + 1] = { tr("시너지 (찍은 단계마다 피해 증가)", "Synergies (more damage per point)"), "#f2cc73" }
        local ids = {}
        for sid in pairs(s.syn) do ids[#ids + 1] = sid end
        table.sort(ids)
        for _, sid in ipairs(ids) do
            lines[#lines + 1] = { "  " .. T(SKILLS[sid].name) .. "  +" .. s.syn[sid] .. "%  (" .. (char.skills[sid] or 0) .. ")", "#bfd9ff" }
        end
    end
    return lines
end

function Web.SkillTip(id)
    local lines = skillTip(id)
    if G:CanLearn(id) then lines[#lines + 1] = { tr("클릭: 배우기 ({{Shift}}: 5단계)", "Click: learn ({{Shift}}: 5 ranks)"), "#80ccff" } end
    return enc(lines)
end

function Web.Skills()
    local char = G.char
    local cls = CLASSES[char.class]
    local trees = {}
    for t = 1, 3 do trees[t] = { name = cls.trees and cls.trees[t] and T(cls.trees[t].name or cls.trees[t]) or "", skills = {} } end
    for id, s in pairs(SKILLS) do
        if s.class == char.class and s.tree and trees[s.tree] then
            local list = trees[s.tree].skills
            list[#list + 1] = { id = id, name = T(s.name), row = s.row, col = s.col, icon = s.icon or id,
                rank = char.skills[id] or 0, max = s.maxRank, can = G:CanLearn(id) and true or false,
                pre = s.pre or false, passive = s.passive and true or false, active = not s.passive }
        end
    end
    return enc({ trees = trees, points = char.skillPts or 0, slots = char.slots, basic = cls.basic,
        respecCost = G:RespecCost(), respec = char.respec or 0 })
end

---------------------------------------------------------------------------
-- Quests and the quest giver
---------------------------------------------------------------------------
local function rewardText(q)
    local rw, parts = q.reward, {}
    local diff = G.char.diff
    if rw.gold then parts[#parts + 1] = ns.comma(rw.gold * (ns.QUEST_GOLD_MUL[diff] or 1)) .. tr(" 금화", " gold") end
    if rw.skill then parts[#parts + 1] = tr("기술 점수 ", "Skill points ") .. rw.skill end
    if rw.stat then parts[#parts + 1] = tr("능력치 점수 ", "Attribute points ") .. rw.stat end
    if rw.item then parts[#parts + 1] = T(ns.RARITY[rw.item].name) .. tr(" 장비", " item") end
    return table.concat(parts, ", ")
end

function Web.Quests()
    local out = { acts = {} }
    local maxAct = G:MaxAct()
    for ai, act in ipairs(ns.ACTS) do
        local list = {}
        for _, q in ipairs(act.quests) do
            local st = G:QuestState(q.id)
            list[#list + 1] = { id = q.id, kind = q.type, name = T(q.name), desc = T(q.desc), state = st,
                avail = G:QuestAvailable(q.id) and true or false, prog = G:QuestProgress(q.id), count = q.count or false,
                reward = rewardText(q), zone = T(ns.ZONES[q.zone].name) }
        end
        -- (who gives the act's quests, and where: "speak to someone in town" named no one)
        out.acts[ai] = { name = T(act.name), open = ai <= maxAct, quests = list,
            giver = T(act.questNpc), town = T(act.town.name) }
    end
    out.act = G.zone.act or 1
    return enc(out)
end

-- The quest giver in this town: what they offer, wait on, or have to say.
function Web.Talk()
    local zone = G.zone
    local act = ns.ACTS[zone.act or 1]
    local story = ns.STORY.acts[zone.act or 1]
    local out = { town = T(act.town.name), who = T(act.questNpc), face = "face_" .. story.quest }
    local q, state
    for _, cand in ipairs(act.quests) do
        if G:QuestState(cand.id) == 2 then q, state = cand, 2; break end
    end
    if not q then
        for _, cand in ipairs(act.quests) do
            if G:QuestState(cand.id) == 0 and G:QuestAvailable(cand.id) then q, state = cand, 0; break end
        end
    end
    if not q then
        for _, cand in ipairs(act.quests) do
            if G:QuestState(cand.id) == 1 then q, state = cand, 1; break end
        end
    end
    if not q then
        out.text = T(story.idle)
        return enc(out)
    end
    out.quest = { id = q.id, name = T(q.name), state = state, reward = rewardText(q) }
    local words = ns.STORY.quests[q.id]
    if state == 0 then
        out.text = T(words.offer)
    elseif state == 2 then
        out.text = tr("(목표를 달성했습니다.)", "(The objective is complete.)")
        out.done = T(words.done)
    else
        -- In the middle of it: a word of advice in the giver's voice, and the objective under it.
        local desc = T(q.desc)
        if q.type == "kill" then desc = desc .. "  (" .. G:QuestProgress(q.id) .. " / " .. q.count .. ")" end
        out.text = words.progress and T(words.progress) or desc
        if words.progress then out.goal = desc end
    end
    return enc(out)
end

---------------------------------------------------------------------------
-- Townsfolk services
---------------------------------------------------------------------------
function Web.Vendor()
    local char = G.char
    local items = {}
    local cur = G:CurrentPower()
    local stock = G.vendor and G.vendor.items or {}
    -- The stock on the counter as in the bags: each thing its own room in a 10 x 6 grid.
    local layout = Items.GridLayout(stock, 10, 6, 1, true) or {}
    for i, it in ipairs(stock) do
        local v = itemView(it)
        v.price = Items.Value(it)
        v.better = Items.Usable(it, char.class) and G:PowerWith(it) > cur * 1.02 or false
        v.at = layout[i]
        items[i] = v
    end
    local gamble = {}
    for _, id in ipairs(ns.BASE_LIST) do
        local b = ns.BASES[id]
        if not b.class or b.class == ns.Gear(char.class) then
            gamble[#gamble + 1] = { base = id, name = T(b.name), price = Items.GamblePrice(id, G:ShopLevel()),
                icon = ns.ART.itemIcons and ns.ART.itemIcons[id] and ns.ART.itemIcons[id][1] or false }
        end
    end
    local act = ns.ACTS[G.zone.act or 1]
    return enc({ items = items, gamble = gamble, potion = G:PotionPrice(), potions = char.potions, scrolls = char.scrolls,
        tp = G:ScrollPrice("tp"), id = G:ScrollPrice("id"), gold = char.gold, shopLevel = G:ShopLevel(),
        who = act.vendorNpc and T(act.vendorNpc) or "", sellMax = T(ns.RARITY[min(4, Bot.opts.sellMax)].name) })
end

function Web.Smith()
    local char = G.char
    local slots = {}
    for _, slot in ipairs(ns.EQUIP_SLOTS) do
        local it = char.equip[slot]
        local v = itemView(it)
        if v then
            v.cost = Items.EnhanceCost(it)
            local mx = Items.MaxDur(it)
            v.dur = (mx and mx > 0) and (Items.Dur(it) / mx) or false
        end
        slots[#slots + 1] = { slot = slot, name = T(ns.SLOT_NAMES[slot]), item = v }
    end
    local act = ns.ACTS[G.zone.act or 1]
    return enc({ slots = slots, repair = G:RepairAllCost(), gold = char.gold, who = act.smithNpc and T(act.smithNpc) or "" })
end

function Web.Captain()
    local char = G.char
    local mc = G:Merc()
    local list = {}
    for _, h in ipairs(ns.HIRELINGS) do
        local arms = {}
        for id in pairs(h.weapons) do arms[#arms + 1] = T(ns.BASES[id].name) end
        table.sort(arms)
        local on = char.hire == h.id
        list[#list + 1] = { id = h.id, name = T(h.name), desc = T(h.desc), arms = table.concat(arms, ", "), icon = h.icon, sprite = h.sprite,
            on = on, dead = on and mc and mc.dead or false, level = on and mc and mc.level or false }
    end
    local act = ns.ACTS[G.zone.act or 1]
    return enc({ list = list, hire = G:HireCost(), revive = G:ReviveCost(), gold = char.gold,
        who = act.captainNpc and T(act.captainNpc) or "" })
end

function Web.Vault()
    local list, v = {}, G.vault or {}
    local layout = Items.VaultLayout(v, true) or {}
    for i, it in ipairs(v) do
        list[i] = itemView(it)
        if layout[i] then list[i].at = layout[i] end
    end
    return enc({ items = list, w = ns.VAULT_W, h = ns.VAULT_H, tabs = ns.VAULT_TABS, count = #v, max = ns.VAULT_SIZE })
end

function Web.Waygate()
    local char = G.char
    local ways = G:Ways()
    local acts = {}
    for ai, act in ipairs(ns.ACTS) do
        local zones = {}
        for _, z in ipairs(act.zones) do
            zones[#zones + 1] = { id = z.id, name = T(z.name), known = ways[z.id] and true or false,
                level = ns.ZoneLevel(z, char.diff), boss = z.boss and true or false, blight = (G:Blight() == z.id) }
        end
        acts[ai] = { name = T(act.name), town = T(act.town.name), open = ai <= G:MaxAct(), zones = zones }
    end
    local diffs = {}
    for d = 1, char.maxDiff do diffs[#diffs + 1] = { d = d, name = T(ns.Difficulty(d).name) } end
    return enc({ acts = acts, act = G.zone and G.zone.act or 1, diff = char.diff, diffs = diffs, seal = G:CanOpenSeal() and true or false })
end

-- The kind of weapon a hireling's empty hand is outlined with (the first it can carry).
local ARM_ORDER = { "bow", "sword", "staff", "axe2h", "mace", "wand" }
local function mercArm(def)
    for _, k in ipairs(ARM_ORDER) do if def.weapons and def.weapons[k] then return k end end
    return "sword"
end

function Web.Merc()
    local mc = G:Merc()
    if not mc then return "null" end
    local def = ns.HIRE_BY_ID[G.char.hire]
    local st = G:MercStats()
    local equip = {}
    for _, slot in ipairs(ns.MERC_SLOTS) do equip[slot] = itemView(mc.equip and mc.equip[slot], true) end
    return enc({ name = T(def.name), level = mc.level, xp = mc.xp or 0, xpNeed = G:MercXpNeed(mc.level), dead = mc.dead or false,
        life = floor(mc.life or st.maxLife), maxLife = st.maxLife, armor = st.armor or 0, dmg = st.dmg and floor(st.dmg) or 0,
        res = st.res or 0, equip = equip, icon = def.icon, sprite = def.sprite, arm = mercArm(def) })
end

function Web.Options()
    return enc({ bot = Bot.opts, enabled = Bot.enabled, defaults = Bot.defaults })
end

function Web.SetOption(k, v)
    Bot.opts[k] = v
    return true
end

---------------------------------------------------------------------------
-- A few actions the windows need that the game keeps elsewhere
---------------------------------------------------------------------------
-- Puts a learnt skill on a slot of the belt.
function G:SetSlot(index, id)
    local s = SKILLS[id]
    if not s or s.passive or (self.char.skills[id] or 0) <= 0 and not s.basic then return false end
    self.char.slots[index] = id
    self.dirty.hud = true
    return true
end

-- Wears whatever in the bags is plainly better (as auto-play does).
function G:BotEquip()
    Bot:EquipUpgrades()
    self.dirty.inv, self.dirty.stats = true, true
    return true
end

-- Sells everything at or below auto-play's sell tier that is not an upgrade.
function G:SellJunkNow()
    local char = self.char
    local cur = self:CurrentPower()
    for i = #char.inv, 1, -1 do
        local item = char.inv[i]
        if item.rarity <= Bot.opts.sellMax and not (Items.Usable(item, char.class) and self:PowerWith(item) > cur * 1.02) then
            self:SellItem(i)
        end
    end
    return true
end

---------------------------------------------------------------------------
-- The crucible: stones, recipes, the book of inscriptions
---------------------------------------------------------------------------
local function parseList(s, num)
    local out = {}
    for part in tostring(s or ""):gmatch("[^,]+") do
        if num then out[#out + 1] = tonumber(part)
        else
            local fam, rank = part:match("([%w_]+):(%d+)")
            if fam then out[#out + 1] = { fam, tonumber(rank) } end
        end
    end
    return out
end

function Web.Forge()
    local char = G.char
    local stones = {}
    for rank = 1, #ns.STONE_RANKS do
        for _, fam in ipairs(ns.STONE_ORDER) do
            local def = ns.STONES[fam]
            local lines = { { ns.StoneName(fam, rank) .. "  x" .. G:StoneCount(fam, rank), hex(def.color[1], def.color[2], def.color[3]) } }
            for _, cat in ipairs({ "weapon", "armor", "trinket" }) do
                local eff = def[cat]
                local where = (cat == "weapon") and tr("무기: ", "Weapon: ") or (cat == "armor") and tr("방어구: ", "Armor: ") or tr("장신구: ", "Trinket: ")
                lines[#lines + 1] = { where .. Items.AffixText(eff[1], eff[2][rank]), "#8cbfff" }
            end
            stones[#stones + 1] = { fam = fam, rank = rank, n = G:StoneCount(fam, rank), name = ns.StoneName(fam, rank),
                color = hex(def.color[1], def.color[2], def.color[3]), icon = def.icon,
                numeral = ns.TIER_NUMERALS[rank], tip = lines }
        end
    end
    local recipes = {}
    for _, r in ipairs(ns.RECIPES) do recipes[#recipes + 1] = { name = T(r.name), desc = T(r.desc) } end
    local ins = {}
    for _, i in ipairs(ns.INSCRIPTIONS) do
        local where = T(ns.SLOT_NAMES[i.slot])
        if i.two then where = tr("양손 무기", "Two-handed weapon") elseif i.shield then where = tr("방패", "Shield") end
        local parts = {}
        for key, v in pairs(Items.InscriptionStats({ ilvl = char.level }, i, 0.8)) do parts[#parts + 1] = Items.AffixText(key, v) end
        table.sort(parts)
        local seq = {}
        for k, fam in ipairs(i.seq) do seq[k] = { fam, hex(ns.STONES[fam].color[1], ns.STONES[fam].color[2], ns.STONES[fam].color[3]), ns.STONES[fam].icon } end
        ins[#ins + 1] = { name = T(i.name), where = where, level = ns.INSCRIPTION_LEVEL[#i.seq] or 1, seq = seq, stats = table.concat(parts, ", ") }
    end
    local worn = {}
    for _, slot in ipairs(ns.EQUIP_SLOTS) do worn[#worn + 1] = { slot = slot, item = itemView(char.equip[slot]) } end
    return enc({ stones = stones, recipes = recipes, inscriptions = ins, worn = worn, maxItems = ns.CRUCIBLE_ITEMS,
        maxStones = ns.CRUCIBLE_STONES })
end

-- What the pot would make of these bag items ("1,4") and stones ("ember:1,storm:2").
function Web.ForgePreview(items, stones)
    local id = G:CrucibleRecipe(parseList(items, true), parseList(stones))
    if not id then return "null" end
    local r = ns.RECIPE_BY_ID[id]
    return enc({ id = id, name = T(r.name), desc = T(r.desc) })
end

function Web.ForgeWork(items, stones)
    local id, out = G:Combine(parseList(items, true), parseList(stones))
    if not id then return "null" end
    local what = (type(out) == "table") and Items.ColoredName(out) or tostring(out)
    local text = T(ns.RECIPE_BY_ID[id].name) .. ": " .. what
    G:Log(tr("도가니 - ", "Crucible - ") .. text)
    return enc({ text = text })
end
