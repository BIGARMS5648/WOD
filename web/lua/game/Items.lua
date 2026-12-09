-- Ashen Abyss: item generation, stats, naming and tooltips.
local ADDON, ns = ...
local floor, min, max = math.floor, math.min, math.max
local T = ns.T

local Items = {}
ns.Items = Items

local statCache = setmetatable({}, { __mode = "k" })

local function round1(v) return floor(v * 10 + 0.5) / 10 end

local function affixValue(def, ilvl, roll)
    local v = (def.a + def.b * ilvl) * roll
    if def.fixed then return max(1, floor(def.a + def.b * ilvl)) end
    if def.id == "lifeRegen" or def.id == "manaRegen" then return max(0.1, round1(v)) end
    return max(1, floor(v + 0.5))
end

function Items.Usable(item, classId)
    local b = ns.BASES[item.base]
    return (not b.class) or b.class == ns.Gear(classId)
end

-- Level of the base itself (the make of sword or helm), which sets its damage or armor and its
-- grade. Items from before bases had levels use their item level.
function Items.BaseLevel(item)
    return item.ql or item.ilvl
end

-- Grade of the base: 1 normal, 2 exceptional, 3 elite. Rings and amulets have none.
function Items.Grade(item)
    local slot = ns.BASES[item.base].slot
    if slot == "ring" or slot == "amulet" or slot == "charm" or slot == "jewel" then return 1 end
    return item.g or ns.Grade(Items.BaseLevel(item))
end

-- Durability: the most it can have (nil for what never wears), what it has, whether it is broken.
function Items.MaxDur(item)
    local d = ns.DURABILITY[item.base]
    if not d then return nil end
    if item.rarity == 0 then d = min(10, floor(d / 3)) end
    if item.sup and item.sup.dur then d = floor(d * (1 + item.sup.dur / 100) + 0.5) end
    if item.eth then d = floor(d / 2) + 1 end
    return max(1, d)
end

function Items.Dur(item)
    local m = Items.MaxDur(item)
    if not m then return nil, nil end
    return min(m, item.dur or m), m
end

function Items.Broken(item)
    return item.dur ~= nil and item.dur <= 0 and ns.DURABILITY[item.base] ~= nil
end

-- Worn far enough to warn about (as Diablo II's yellow icon): a tenth or less left, or 2 points.
function Items.Worn(item)
    local cur, m = Items.Dur(item)
    return cur ~= nil and cur > 0 and cur <= max(2, floor(m * 0.1))
end

-- Gold to mend it fully (nothing for ethereal gear, which cannot be mended). The more is
-- missing, the more it costs; the item's worth sets the scale.
function Items.RepairCost(item)
    local cur, m = Items.Dur(item)
    if not cur or cur >= m or item.eth then return 0 end
    return max(1, floor(Items.BaseValue(item) * 0.3 * (m - cur) / m + 0.5))
end

-- Might and agility it asks for (0 when none).
function Items.StatReq(item)
    local w = ns.STAT_REQ[item.base]
    if not w then return 0, 0 end
    local k = ns.STAT_REQ_PER_LEVEL * Items.BaseLevel(item)
    local m, a = floor(w[1] * k), floor(w[2] * k)
    if item.eth then m, a = m - 10, a - 10 end
    return max(0, m), max(0, a)
end

-- Whether a hero with this much might and agility can use it.
function Items.MeetsReq(item, might, agility)
    local m, a = Items.StatReq(item)
    return (might or 0) >= m and (agility or 0) >= a
end

-- The level a hero must have reached to wear it: an exceptional or elite make asks for some,
-- and magic asks for more the higher its own level. Normal-make plain gear can be worn by anyone.
function Items.ReqLevel(item)
    local need = 1
    if Items.Grade(item) > 1 then need = floor(Items.BaseLevel(item) * 0.85) - 1 end
    if item.rarity >= 2 then need = max(need, floor(item.ilvl * 0.85) - 1) end
    return max(1, min(90, need))
end

function Items.SlotOf(item)
    return ns.BASES[item.base].slot
end

-- Stats that grow with enhancement (+N) and on abyssal items. Capped or special stats do not.
local SCALES = {
    dmgPct = true, flatDmg = true, addFire = true, addCold = true, addLight = true, addPoison = true,
    armorPct = true, life = true, mana = true, acc = true, eva = true,
    might = true, agility = true, vigor = true, spirit = true,
    lifeRegen = true, manaRegen = true, lifeOnKill = true, thorns = true, mf = true, gf = true,
}
Items.ENHANCE_STEP = 0.04
Items.ABYSSAL_MUL = 1.3

local function plusMul(item)
    return 1 + Items.ENHANCE_STEP * (item.plus or 0)
end

-- Value of one affix line with the item's enhancement applied.
function Items.AffixValue(item, key, v)
    if not SCALES[key] or not item.plus or item.plus == 0 then return v end
    v = v * plusMul(item)
    if key == "lifeRegen" or key == "manaRegen" then return round1(v) end
    return floor(v + 0.5)
end

-- Additive stat contributions of one item.
function Items.Stats(item)
    local cached = statCache[item]
    if cached then return cached end
    local b = ns.BASES[item.base]
    local bl = Items.BaseLevel(item)
    -- Ethereal gear: half again the base damage or armor (Diablo II's +50%).
    local q = (item.q or 1) * plusMul(item) * ns.GRADE_MUL[Items.Grade(item)] * (item.eth and 1.5 or 1)
    local sup = item.sup
    local st = {}
    if b.slot == "weapon" then
        local avg = ns.WeaponDamage(bl) * b.dmg * q * (1 + (sup and sup.pct or 0) / 100)
        st.wMin, st.wMax, st.wSpeed = avg * 0.75, avg * 1.25, b.speed
        if sup and sup.acc then st.acc = sup.acc end
    end
    if b.armor then
        st.armor = floor(ns.ArmorValue(bl) * b.armor * q * (1 + (sup and sup.pct or 0) / 100) + 0.5)
    end
    if b.block then st.block = b.block end
    if b.implicit then
        st[b.implicit[1]] = floor(b.implicit[2] + b.implicit[3] * bl + 0.5)
    end
    if item.affixes then
        for _, a in ipairs(item.affixes) do
            st[a[1]] = (st[a[1]] or 0) + Items.AffixValue(item, a[1], a[2])
        end
    end
    -- Stones set in its sockets, and the inscription they spell if they spell one.
    if item.stones then
        local cat = ns.SocketCategory(item.base)
        for _, sn in ipairs(item.stones) do
            if sn[1] == "jewel" then
                for _, a in ipairs(sn[2].affixes) do st[a[1]] = (st[a[1]] or 0) + a[2] end
            else
                local eff = ns.STONES[sn[1]][cat]
                st[eff[1]] = (st[eff[1]] or 0) + eff[2][sn[2]]
            end
        end
        local ins, mul = Items.Inscription(item)
        if ins then
            for key, v in pairs(Items.InscriptionStats(item, ins, mul)) do st[key] = (st[key] or 0) + v end
        end
    end
    statCache[item] = st
    return st
end

function Items.FreeSockets(item)
    return (item.sockets or 0) - (item.stones and #item.stones or 0)
end

-- The inscription a plain item's stones spell, and how strong the stones make it
-- (0.4 with chips throughout, 0.8 with essences, 1.2 with hearts). The item must be of a level
-- to hold it: longer inscriptions need better steel.
function Items.Inscription(item)
    if item.rarity ~= 1 or not item.stones or #item.stones ~= (item.sockets or 0) then return nil end
    if item.ilvl < (ns.INSCRIPTION_LEVEL[#item.stones] or 1) then return nil end
    local b = ns.BASES[item.base]
    local slot = b.slot
    for _, ins in ipairs(ns.INSCRIPTIONS) do
        if ins.slot == slot and #ins.seq == #item.stones and (not ins.two or b.twoHand) and (not ins.shield or b.block) then
            local ok, ranks = true, 0
            for i, fam in ipairs(ins.seq) do
                if item.stones[i][1] ~= fam then ok = false; break end
                ranks = ranks + item.stones[i][2]
            end
            if ok then return ins, 0.2 + 0.2 * ranks / #ins.seq end
        end
    end
    return nil
end

function Items.InscriptionStats(item, ins, mul)
    local out = {}
    for key, m in pairs(ins.stats) do
        local def = ns.AFFIX_BY_ID[key]
        local v = (def.a + def.b * item.ilvl) * m * mul
        if key == "lifeRegen" or key == "manaRegen" then v = round1(v) else v = max(1, floor(v + 0.5)) end
        out[key] = v
    end
    -- Fixed numbers grow with the stones too, all but those that count whole things.
    for key, v in pairs(ins.flat or {}) do
        if not ns.WHOLE_STATS[key] then v = max(1, floor(v * mul + 0.5)) end
        out[key] = (out[key] or 0) + v
    end
    return out
end

-- Number of different pieces of a set among the given equipment.
function Items.SetCount(equip, setId)
    local seen, n = {}, 0
    for _, it in pairs(equip) do
        if it.set == setId and not seen[it.piece] then
            seen[it.piece] = true
            n = n + 1
        end
    end
    return n, seen
end

function Items.Invalidate(item)
    statCache[item] = nil
end

local function tierName(level)
    local name = ns.ITEM_TIERS[1][2]
    for _, t in ipairs(ns.ITEM_TIERS) do
        if level >= t[1] then name = t[2] end
    end
    return name
end

local function isJewel(item)
    local slot = ns.BASES[item.base].slot
    return slot == "ring" or slot == "amulet" or slot == "charm" or slot == "jewel"
end
Items.IsJewel = isJewel

function Items.IsCharm(item)
    return ns.BASES[item.base].slot == "charm"
end

-- The make's own name: the grade's name of the base, after a word for its level. Rings and
-- amulets are simply what they are.
local function makeName(item)
    local b = ns.BASES[item.base]
    if isJewel(item) then return T(b.name) end
    local grades = ns.BASE_GRADES[item.base]
    return T(tierName(Items.BaseLevel(item))) .. " " .. T(grades and grades[Items.Grade(item)] or b.name)
end
Items.MakeName = makeName

local function plainName(item)
    local b = ns.BASES[item.base]
    -- Unidentified: only the make shows, in the colour of its rarity.
    if item.unid then return makeName(item) end
    if item.set then
        local piece = ns.SETS[item.set] and ns.SETS[item.set].pieces[item.piece]
        if piece then return T(piece.name) end
    end
    if item.leg then
        if item.leg == ns.SEAL_EMBER.id then return T(ns.SEAL_EMBER.name) end
        if item.leg == ns.LIGHT_KEY.id then return T(ns.LIGHT_KEY.name) end
        for _, l in ipairs(ns.LEGENDARIES) do
            if l.id == item.leg then return T(l.name) end
        end
    end
    if item.na then
        local a, c = T(ns.RARE_NAME_A[item.na]), T(ns.RARE_NAME_B[item.nb])
        if ns.lang == 1 then return a .. "의 " .. c end
        return a .. " " .. c
    end
    local grades = ns.BASE_GRADES[item.base]
    local baseName = makeName(item)
    local ins = Items.Inscription(item)
    if ins then
        return (ns.lang == 1) and (T(ins.name) .. "의 " .. T(grades and grades[Items.Grade(item)] or b.name))
            or (T(grades and grades[Items.Grade(item)] or b.name) .. " of " .. T(ins.name))
    end
    if item.rarity == 0 then
        return T(ns.LOW_QUALITY_NAMES[item.lq or 1]) .. " " .. baseName
    end
    if item.rarity == 1 and item.sup then
        return ns.tr("고급 ", "Superior ") .. baseName
    end
    if item.rarity == 2 and item.affixes then
        local pre, suf
        for _, a in ipairs(item.affixes) do
            local def = ns.AFFIX_BY_ID[a[1]]
            if def then
                if def.pre then pre = pre or T(def.name) else suf = suf or T(def.name) end
            end
        end
        if ns.lang == 1 then
            return (suf and (suf .. " ") or "") .. (pre and (pre .. " ") or "") .. baseName
        end
        return (pre and (pre .. " ") or "") .. baseName .. (suf and (" " .. suf) or "")
    end
    return baseName
end

function Items.Name(item)
    local name = plainName(item)
    if item.unid then return name end
    if item.abyssal then name = ns.tr("심연의 ", "Abyssal ") .. name end
    if item.plus and item.plus > 0 then name = name .. " +" .. item.plus end
    return name
end

-- Key of the item's picture in the icon atlas. Each base type has a few, from plain to grand:
-- gear looks better as the level of its make rises, uniques and set pieces use the grandest,
-- and jewellery simply varies from piece to piece.
function Items.Icon(item)
    local list = ns.ART and ns.ART.itemIcons and ns.ART.itemIcons[item.base]
    if not list then return nil end
    local n = #list
    local i
    if isJewel(item) then
        i = (item.ilvl * 7 + (item.na or 0) * 3 + (item.nb or 0) + item.rarity * 5 + (item.piece or 0)) % n + 1
    elseif item.rarity >= 5 then
        i = n
    else
        i = min(n, 1 + floor((min(Items.BaseLevel(item), 80) - 1) / 80 * n))
    end
    return list[i]
end

-- A white item that is ethereal or socketed shows grey, as in Diablo II.
local function greyed(item)
    return item.rarity == 1 and (item.eth or (item.sockets or 0) > 0) and not Items.Inscription(item)
end

-- Display colour: set pieces have their own.
function Items.Color(item)
    if item.set then return ns.SET_COLOR[1], ns.SET_COLOR[2], ns.SET_COLOR[3] end
    if greyed(item) then return ns.GREY[1], ns.GREY[2], ns.GREY[3] end
    local c = ns.RARITY[item.rarity].color
    return c[1], c[2], c[3]
end

function Items.Hex(item)
    if item.set then return ns.SET_HEX end
    if greyed(item) then return ns.GREY_HEX end
    return ns.RARITY[item.rarity].hex
end

function Items.ColoredName(item)
    return "|cff" .. Items.Hex(item) .. Items.Name(item) .. "|r"
end

-- Kind of item for counting and filters: low, normal, sup, magic, rare, crafted, unique, set.
function Items.QualityKey(item)
    if item.set then return "set" end
    if item.rarity == 5 then return "unique" end
    if item.rarity == 1 then return item.sup and "sup" or "normal" end
    return ({ [0] = "low", [2] = "magic", [3] = "rare", [4] = "crafted" })[item.rarity]
end

-- Worth of the item as it dropped (no enhancement).
function Items.BaseValue(item)
    -- Plain gear is worth its make; magic is worth its own level.
    local l = (item.rarity <= 1) and Items.BaseLevel(item) or item.ilvl
    local v = (6 + l * 4 + l * l * 0.12) * ns.RARITY[item.rarity].value
    if ns.BASES[item.base].slot == "weapon" then v = v * 1.4 end
    if item.abyssal then v = v * 1.5 end
    return max(1, floor(v))
end

function Items.Value(item)
    return floor(Items.BaseValue(item) * (1 + 0.15 * (item.plus or 0)))
end

-- Gold needed to raise the item's enhancement by one.
function Items.EnhanceCost(item)
    local l = item.ilvl
    local base = (60 + l * 20 + l * l * 1.4) * (0.6 + 0.2 * item.rarity)
    return floor(base * 1.5 ^ (item.plus or 0))
end

-- Price of a gamble for one base type at an item level.
function Items.GamblePrice(base, ilvl)
    local v = (6 + ilvl * 4 + ilvl * ilvl * 0.12) * 7
    if ns.BASES[base].slot == "weapon" then v = v * 1.4 end
    return floor(v)
end

-- Ethereal gear fetches less (it cannot be mended or bettered).
function Items.SellPrice(item)
    return max(1, floor(Items.Value(item) * 0.2 * (item.eth and 0.5 or 1)))
end

-- One quality test of Diablo II's (see ns.QUALITY_RATIO): true when the item is of it.
local function qualityTest(rng, row, ilvl, ql, mf, falloff, bonus)
    local chance = (row[1] - (ilvl - ql) / row[2]) * 128
    if mf > 0 then
        local eff = falloff and (mf * falloff / (mf + falloff)) or mf
        chance = chance * 100 / (100 + eff)
    end
    if chance < row[3] then chance = row[3] end
    if bonus and bonus > 0 then chance = chance - chance * bonus / 1024 end
    if chance <= 128 then return true end
    return rng:next() * chance < 128
end

-- Quality of a dropped item: "unique", "set", "rare", "magic", "sup", "normal" or "low".
-- ilvl = the item's level (the monster's), ql = its base's level, mf = magic find %,
-- qb = the source's bonus { unique =, set =, rare =, magic = } out of 1024.
function Items.RollQuality(rng, base, ilvl, ql, mf, qb)
    local ratio = ns.BASES[base].class and ns.QUALITY_RATIO.class or ns.QUALITY_RATIO.plain
    mf = max(0, mf or 0)
    qb = qb or {}
    for _, q in ipairs(ns.QUALITY_ORDER) do
        local magical = q == "unique" or q == "set" or q == "rare" or q == "magic"
        if qualityTest(rng, ratio[q], ilvl, ql, magical and mf or 0, ns.MF_FALLOFF[q], qb[q]) then return q end
    end
    return "low"
end

-- Which make of the base drops, like Diablo II's treasure classes: most often one of the
-- newest makes the item level allows (within three levels of it, then a few steps of three
-- below), now and then any older make at all.
function Items.RollBaseLevel(rng, ilvl)
    local ql
    if ilvl > 3 and rng:chance(0.3) then
        ql = rng:int(1, ilvl)
    else
        ql = ilvl - rng:int(0, 2)
        while ql > 3 and rng:chance(0.4) do ql = ql - 3 end
    end
    return max(1, ql)
end

local BASE_WEIGHT = {
    sword = 1, axe2h = 1, bow = 1.6, staff = 1, wand = 1, shield = 1, tome = 1, quiver = 1,
    helm = 1.4, chest = 1.4, gloves = 1.4, boots = 1.4, belt = 1.4, amulet = 0.7, ring = 1.3,
    dagger = 1.6, offblade = 1, mace = 0.8,
}

function Items.RandomBase(rng, classId, group)
    local smart = classId and rng:chance(0.6)
    classId = classId and ns.Gear(classId)
    local total, list = 0, {}
    for _, id in ipairs(ns.BASE_LIST) do
        local b = ns.BASES[id]
        if not smart or not b.class or b.class == classId then
            local w = BASE_WEIGHT[id] or 1
            if group then w = w * (group[ns.BaseGroup(id)] or 1) end
            if smart and b.class == classId then w = w * 1.5 end
            if w > 0 then
                total = total + w
                list[#list + 1] = { id, w }
            end
        end
    end
    local r = rng:next() * total
    for _, e in ipairs(list) do
        r = r - e[2]
        if r <= 0 then return e[1] end
    end
    return list[#list][1]
end

local function topTier(ilvl)
    local top = 1
    for t = 1, #ns.AFFIX_TIER_LEVELS do if ilvl >= ns.AFFIX_TIER_LEVELS[t] then top = t end end
    return top
end

-- The highest affix tier a rarity can carry: as in Diablo II, the very best rolls of a property
-- are found on magic items only, never on rare or crafted ones.
local function tierCap(rarity)
    return (rarity == 2) and #ns.AFFIX_TIER_LEVELS or (#ns.AFFIX_TIER_LEVELS - 1)
end

-- count affixes, at most perSide prefixes and perSide suffixes (1 for magic, 3 for rare).
-- forced (optional): affix ids that are on the item for certain, at the best tier and a high roll.
local function rollAffixes(rng, base, ilvl, count, perSide, forced, cap)
    perSide = perSide or 3
    cap = cap or #ns.AFFIX_TIER_LEVELS
    local pool = {}
    for _, def in ipairs(ns.AFFIXES) do
        if def.slots[base] and ilvl >= (def.minLvl or 1) then pool[#pool + 1] = def end
    end
    local out, used = {}, {}
    local nPre, nSuf = 0, 0
    local function full(def)
        if def.pre then return nPre >= perSide end
        return nSuf >= perSide
    end
    local function take(def)
        used[def.id] = true
        if def.pre then nPre = nPre + 1 else nSuf = nSuf + 1 end
    end
    if forced then
        for _, id in ipairs(forced) do
            local def = ns.AFFIX_BY_ID[id]
            if def and not used[id] and not full(def) then
                take(def)
                local tier = min(cap, topTier(ilvl))
                local ref = (tier < topTier(ilvl)) and (ns.AFFIX_TIER_LEVELS[tier + 1] - 1) or ilvl
                out[#out + 1] = { id, affixValue(def, ref, rng:range(0.9, 1.0)), def.fixed and nil or tier }
            end
        end
    end
    for _ = #out + 1, count do
        local total = 0
        for _, def in ipairs(pool) do
            if not used[def.id] and not full(def) then total = total + def.w end
        end
        if total <= 0 then break end
        local r = rng:next() * total
        for _, def in ipairs(pool) do
            if not used[def.id] and not full(def) then
                r = r - def.w
                if r <= 0 then
                    take(def)
                    -- Which tier of the affix: the highest this item level has reached is likeliest.
                    local levels, weights = ns.AFFIX_TIER_LEVELS, ns.AFFIX_TIER_WEIGHT
                    local top = min(cap, topTier(ilvl))
                    local tw = 0
                    for t = 1, top do tw = tw + weights[top - t + 1] end
                    local pick, tier = rng:next() * tw, top
                    for t = top, 1, -1 do
                        pick = pick - weights[top - t + 1]
                        if pick <= 0 then tier = t; break end
                    end
                    local ref = (levels[tier + 1] and ilvl >= levels[tier + 1]) and (levels[tier + 1] - 1) or ilvl
                    out[#out + 1] = { def.id, affixValue(def, ref, rng:range(0.8, 1.0)), def.fixed and nil or tier }
                    break
                end
            end
        end
    end
    return out
end

Items.rollAffixes = rollAffixes

-- Affixes for a rarity: magic one or two (a prefix, a suffix or both), rare three to six and
-- crafted four to six (up to three of each side).
local function affixesFor(rng, rarity, base, ilvl, forced)
    if rarity == 2 then return rollAffixes(rng, base, ilvl, rng:int(1, 2), 1, forced, tierCap(2)) end
    if rarity == 3 then return rollAffixes(rng, base, ilvl, rng:int(3, 6), 3, forced, tierCap(3)) end
    return rollAffixes(rng, base, ilvl, rng:int(4, 6), 3, forced, tierCap(4))
end

-- An affix of a stone kind's theme that this base can carry (nil if there is none).
function Items.ThemeAffixes(rng, base, ilvl, family, want)
    local list = {}
    for _, id in ipairs(ns.STONE_THEME[family] or {}) do
        local def = ns.AFFIX_BY_ID[id]
        if def and def.slots[base] and ilvl >= (def.minLvl or 1) then list[#list + 1] = id end
    end
    local out = {}
    while #out < want and #list > 0 do
        out[#out + 1] = table.remove(list, rng:int(1, #list))
    end
    return out
end

-- Rolls a magic, rare or crafted item's affixes anew; the stone kind guarantees one of its theme.
function Items.Reforge(rng, item, family)
    item.affixes = affixesFor(rng, item.rarity, item.base, item.ilvl, Items.ThemeAffixes(rng, item.base, item.ilvl, family, 1))
    Items.Invalidate(item)
end

-- Crafting: makes a plain item a crafted one, with two affixes of the stone's theme and more at
-- random (one more for essences or better).
function Items.Forge(rng, item, family, rank)
    item.rarity = 4
    item.sup, item.lq = nil, nil
    local n = rng:int(3, 5) + ((rank >= 3) and 1 or 0)
    item.affixes = rollAffixes(rng, item.base, item.ilvl, n, 3, Items.ThemeAffixes(rng, item.base, item.ilvl, family, 2), tierCap(4))
    item.na, item.nb = rng:int(1, #ns.RARE_NAME_A), rng:int(1, #ns.RARE_NAME_B)
    item.q = 1.1
    Items.Invalidate(item)
end

-- A unique or set piece: fixed stats = affix formula at the item level * multiplier.
local function fixedItem(base, ilvl, stats, flat, abyssal)
    local boost = abyssal and Items.ABYSSAL_MUL or 1
    local item = { base = base, ilvl = ilvl, ql = ilvl, rarity = 5, q = 1.1 * boost, affixes = {}, abyssal = abyssal or nil }
    for key, mul in pairs(stats) do
        local def = ns.AFFIX_BY_ID[key]
        local v = (def.a + def.b * ilvl) * mul
        if SCALES[key] then v = v * boost end
        if key == "lifeRegen" or key == "manaRegen" then v = round1(v) else v = max(1, floor(v + 0.5)) end
        item.affixes[#item.affixes + 1] = { key, v }
    end
    if flat then
        for key, v in pairs(flat) do item.affixes[#item.affixes + 1] = { key, v } end
    end
    table.sort(item.affixes, function(a, b) return a[1] < b[1] end)
    return item
end
Items.fixedItem = fixedItem

-- Recomputes a unique or set piece at another item level, keeping what was done to it.
function Items.Relevel(item, ilvl)
    local def
    if item.set then
        def = ns.SETS[item.set] and ns.SETS[item.set].pieces[item.piece]
    elseif item.leg then
        for _, l in ipairs(ns.LEGENDARIES) do if l.id == item.leg then def = l; break end end
    end
    -- The ember's numbers are its own roll: it keeps them.
    if not def then return false end
    local fresh = fixedItem(item.base, ilvl, def.stats, def.flat, item.abyssal)
    item.ilvl, item.ql, item.affixes, item.q = ilvl, ilvl, fresh.affixes, fresh.q
    Items.Invalidate(item)
    return true
end

-- Chance for a unique or set drop to be abyssal at an Abyss tier.
function Items.AbyssalChance(tier)
    if not tier or tier <= 0 then return 0 end
    return min(0.3, 0.05 + 0.02 * tier)
end

-- A unique ("unique") or set piece ("set"), or either (nil), of the base if one is given, of a
-- level the item level has reached. Gear for the hero's class is three times as likely.
-- Returns nil when there is none.
local function pickNamed(rng, ilvl, opts, kind, base)
    local cands = {}
    local gear = opts.class and ns.Gear(opts.class)
    local function weight(class) return (gear and class and class ~= gear) and 1 or 3 end
    if kind ~= "set" and not opts.set then
        for _, l in ipairs(ns.LEGENDARIES) do
            if l.minLvl <= ilvl and (not base or base == l.base) then
                for _ = 1, weight(ns.BASES[l.base].class) * 2 do cands[#cands + 1] = { l } end
            end
        end
    end
    if kind ~= "unique" then
        for _, id in ipairs(ns.SET_ORDER) do
            local set = ns.SETS[id]
            if set.minLvl <= ilvl and (not opts.set or opts.set == id) then
                for pi, piece in ipairs(set.pieces) do
                    if not base or base == piece.base then
                        for _ = 1, weight(set.class or ns.BASES[piece.base].class) do cands[#cands + 1] = { set, id, pi } end
                    end
                end
            end
        end
    end
    if #cands == 0 then return nil end
    local c = rng:pick(cands)
    -- Set pieces are never ethereal, and never abyssal-touched either way round.
    local abyssal = rng:chance(Items.AbyssalChance(opts.tier))
    local item
    if c[2] then
        local piece = c[1].pieces[c[3]]
        item = fixedItem(piece.base, ilvl, piece.stats, piece.flat, abyssal)
        item.set, item.piece = c[2], c[3]
    else
        item = fixedItem(c[1].base, ilvl, c[1].stats, c[1].flat, abyssal)
        item.leg = c[1].id
    end
    return item
end

-- The Sealed Chamber's ember: rolled anew each time (each attribute and the resistances 70-130%
-- of their middle, one to three to all skills).
function Items.SealEmber(rng, ilvl)
    local def = ns.SEAL_EMBER
    local item = fixedItem(def.base, ilvl, def.stats)
    for _, a in ipairs(item.affixes) do a[2] = max(1, floor(a[2] * rng:range(0.7, 1.3) + 0.5)) end
    item.affixes[#item.affixes + 1] = { "skills", rng:int(1, 3) }
    table.sort(item.affixes, function(a, b) return a[1] < b[1] end)
    item.leg = def.id
    return item
end

-- A set piece's own bonus, in force while another piece of its set is worn (Diablo II's green lines):
-- half again of its first two properties.
function Items.SetPartial(item)
    local def = item.set and ns.SETS[item.set] and ns.SETS[item.set].pieces[item.piece]
    if not def then return nil end
    local keys = {}
    for key in pairs(def.stats) do keys[#keys + 1] = key end
    table.sort(keys)
    local out, n = {}, 0
    for _, key in ipairs(keys) do
        for _, a in ipairs(item.affixes) do
            if a[1] == key and n < 2 then
                local v = a[2] * 0.5
                if key == "lifeRegen" or key == "manaRegen" then v = math.floor(v * 10 + 0.5) / 10 else v = math.max(1, math.floor(v + 0.5)) end
                out[key] = v
                n = n + 1
            end
        end
    end
    return n > 0 and out or nil
end

-- The Lightless Key: carried in the bags, it does nothing but open the Field of Oblivion.
function Items.LightKey(ilvl)
    return { base = ns.LIGHT_KEY.base, ilvl = ilvl or 1, ql = ilvl or 1, rarity = 5, affixes = {}, leg = ns.LIGHT_KEY.id }
end

-- How much room a thing takes in the bags (columns, rows).
function Items.Size(item)
    local sz = item and ns.ITEM_SIZE[item.base]
    if sz then return sz[1], sz[2] end
    return 1, 1
end

-- Lays a list of things out in grids of W by H (pages of them): the largest first, each in the
-- first place it fits (left to right, top to bottom, the first page first). Returns
-- { [index] = { x, y, w, h, page } } (0-based cells), or nil when they do not all fit (with
-- `partial`, what fits is laid out and the rest left without a place).
function Items.GridLayout(list, W, H, pages, partial)
    local order = {}
    for i = 1, #list do order[i] = i end
    table.sort(order, function(a, b)
        local aw, ah = Items.Size(list[a])
        local bw, bh = Items.Size(list[b])
        if aw * ah ~= bw * bh then return aw * ah > bw * bh end
        if ah ~= bh then return ah > bh end
        return a < b
    end)
    local used, out = {}, {}
    for pg = 1, pages do used[pg] = {} end
    for _, i in ipairs(order) do
        local w, h = Items.Size(list[i])
        local placed = false
        for pg = 1, pages do
            local u = used[pg]
            for x = 0, W - w do
                for y = 0, H - h do
                    local free = true
                    for yy = y, y + h - 1 do
                        for xx = x, x + w - 1 do
                            if u[yy * W + xx] then free = false end
                        end
                    end
                    if free then
                        for yy = y, y + h - 1 do
                            for xx = x, x + w - 1 do u[yy * W + xx] = true end
                        end
                        out[i] = { x, y, w, h, pg }
                        placed = true
                        break
                    end
                end
                if placed then break end
            end
            if placed then break end
        end
        if not placed and not partial then return nil end
    end
    return out
end

-- The bags' grid (ten by four).
function Items.BagLayout(list, partial)
    return Items.GridLayout(list, ns.BAG_W, ns.BAG_H, 1, partial)
end

-- The stash's tabs.
function Items.VaultLayout(list, partial)
    return Items.GridLayout(list, ns.VAULT_W, ns.VAULT_H, ns.VAULT_TABS, partial)
end

local function canBeEthereal(base)
    local b = ns.BASES[base]
    if b.slot == "weapon" then return b.id ~= "bow" end     -- bows wear no durability in Diablo II
    return b.armor ~= nil
end

-- Superior: a normal item with one or two of +5-15% damage (weapons) or armor (armor),
-- +1-3 accuracy (weapons) and +10-15% durability, as in Diablo II. Only weapons and armor can be.
local function superior(rng, base)
    local b = ns.BASES[base]
    local opts = {}
    if b.slot == "weapon" then opts = { "pct", "acc" } elseif b.armor then opts = { "pct" } else return nil end
    if ns.DURABILITY[base] then opts[#opts + 1] = "dur" end
    local sup = {}
    local first = rng:int(1, #opts)
    local picks = { opts[first] }
    if #opts > 1 and rng:chance(0.5) then
        local second = rng:int(1, #opts - 1)
        if second >= first then second = second + 1 end
        picks[2] = opts[second]
    end
    for _, k in ipairs(picks) do
        if k == "pct" then sup.pct = rng:int(5, 15)
        elseif k == "acc" then sup.acc = rng:int(1, 3)
        else sup.dur = rng:int(10, 15) end
    end
    return sup
end

-- opts: rarity (force one: 0..5), sup (with rarity 1), base, class (loot bias), mf, qb (source's
-- quality bonus), tier (Abyss tier), set (force a set id), group (base group weights),
-- ql (force the base level), drop (true when it falls to the ground: magic and better are then
-- unidentified until the hero is back in town).
function Items.Generate(rng, ilvl, opts)
    opts = opts or {}
    ilvl = max(1, floor(ilvl))
    local quality
    if opts.rarity == 5 then
        quality = opts.set and "set" or opts.kind or "named"
    elseif opts.rarity then
        quality = ({ [0] = "low", "normal", "magic", "rare", "crafted" })[opts.rarity]
        if opts.rarity == 1 and opts.sup then quality = "sup" end
    end
    local item
    local function finish(it)
        Items.RollSockets(rng, it)
        if opts.drop and it.rarity >= 2 then it.unid = true end
        return it
    end
    -- A named item of any base: pick the item first.
    if quality and not opts.base and (quality == "named" or quality == "unique" or quality == "set") then
        item = pickNamed(rng, ilvl, opts, (quality ~= "named") and quality or nil, nil)
        if item then return finish(item) end
        quality = "rare"
    end
    local base = opts.base or Items.RandomBase(rng, opts.class, opts.group)
    local named = quality == "named" or quality == "unique" or quality == "set"
    local ql = opts.ql or (named and ilvl) or ((opts.rarity and not opts.drop) and (ilvl - rng:int(0, 2)))
        or Items.RollBaseLevel(rng, ilvl)
    ql = max(1, min(ilvl, ql))
    quality = quality or Items.RollQuality(rng, base, ilvl, ql, opts.mf, opts.qb)
    local slot = ns.BASES[base].slot
    -- Rings and amulets are never plain.
    if (slot == "ring" or slot == "amulet") and (quality == "low" or quality == "normal" or quality == "sup") then
        quality = "magic"
    end
    if ns.BASES[base].charm then quality = "magic" end
    if ns.BASES[base].jewel then
        local rarity = (quality == "rare" or quality == "unique" or quality == "set" or quality == "crafted") and 3 or 2
        item = { base = base, ilvl = ilvl, ql = ilvl, rarity = rarity, q = 1 }
        item.affixes = (rarity == 3) and rollAffixes(rng, base, ilvl, rng:int(3, 4), 2, nil, tierCap(3))
            or affixesFor(rng, 2, base, ilvl)
        for _, a in ipairs(item.affixes) do a[2] = max(1, floor(a[2] * ns.BASES[base].jewel + 0.5)) end
        if rarity == 3 then item.na, item.nb = rng:int(1, #ns.RARE_NAME_A), rng:int(1, #ns.RARE_NAME_B) end
        return finish(item)
    end
    if quality == "named" or quality == "unique" or quality == "set" then
        item = pickNamed(rng, ilvl, opts, (quality ~= "named") and quality or nil, base)
        if item then
            if not item.set and canBeEthereal(base) and rng:chance(ns.ETHEREAL_CHANCE) then item.eth = true end
            return finish(item)
        end
        -- No unique of this make yet: a rare instead; no set piece: a magic item (Diablo II).
        quality = (quality == "set") and "magic" or "rare"
    end
    if ns.BASES[base].charm then
        local b = ns.BASES[base]
        item = { base = base, ilvl = ilvl, ql = ilvl, rarity = 2, q = 1 }
        item.affixes = affixesFor(rng, 2, base, ilvl)
        for _, a in ipairs(item.affixes) do
            local def = ns.AFFIX_BY_ID[a[1]]
            if def.id == "lifeRegen" or def.id == "manaRegen" then a[2] = round1(a[2] * b.charm)
            else a[2] = max(1, floor(a[2] * b.charm + 0.5)) end
        end
        -- One grand charm in twelve: +1 to one of the hero's three skill trees (a "skiller").
        if base == "charm_g" and ilvl >= 30 and rng:chance(1 / 12) then
            item.affixes[#item.affixes + 1] = { "tree" .. rng:int(1, 3), 1 }
        end
        return finish(item)
    end
    local sup = (quality == "sup") and superior(rng, base) or nil
    if quality == "sup" and not sup then quality = "normal" end
    local rarity = ns.QUALITY_RARITY[quality]
    item = { base = base, ilvl = ilvl, ql = ql, rarity = rarity, q = round1(rng:range(0.9, 1.1) * 10) / 10, sup = sup }
    if canBeEthereal(base) and rng:chance(ns.ETHEREAL_CHANCE) and opts.drop then item.eth = true end
    if rarity == 0 then
        item.q = 0.75
        item.lq = rng:int(1, #ns.LOW_QUALITY_NAMES)
    elseif rarity >= 2 then
        item.affixes = affixesFor(rng, rarity, base, ilvl)
        if rarity >= 3 then item.na, item.nb = rng:int(1, #ns.RARE_NAME_A), rng:int(1, #ns.RARE_NAME_B) end
        if rarity == 4 then item.q = 1.1 end
    end
    return finish(item)
end

-- Sockets. Plain gear has them most often and can have the most (it is what inscriptions are
-- made in); worn-out gear never has any; magic and rare items have fewer, as if from an affix;
-- uniques and set pieces drop without (the crucible can open them).
local SOCKET_CHANCE = { [1] = 0.4, [2] = 0.25, [3] = 0.12, [4] = 0.1 }
function Items.RollSockets(rng, item)
    local b = ns.BASES[item.base]
    if b.charm or b.jewel then return end
    local chance = SOCKET_CHANCE[item.rarity]
    if not chance or item.ilvl < 8 or not rng:chance(chance) then return end
    local most = ns.MaxSockets(item.base)
    if item.rarity == 2 then most = min(most, 2) elseif item.rarity >= 3 then most = 1 end
    -- Plain gear with the full count is what an inscription needs, so it is not rare.
    item.sockets = (item.rarity == 1 and rng:chance(0.3)) and most or rng:int(1, most)
end

-- A gamble: at least magic. Rare one time in ten, set one in a thousand, unique one in two
-- thousand: the odds usually quoted for Diablo II, not checked against the game itself.
function Items.Gamble(rng, ilvl, base, classId, tier)
    local r = rng:next()
    local opts = { base = base, class = classId, tier = tier }
    if r < 0.0005 then opts.rarity, opts.kind = 5, "unique"
    elseif r < 0.0015 then opts.rarity, opts.kind = 5, "set"
    elseif r < 0.1015 then opts.rarity = 3
    else opts.rarity = 2 end
    return Items.Generate(rng, ilvl, opts)
end

local function fmtValue(v)
    if v == floor(v) then return tostring(v) end
    return string.format("%.1f", v)
end

function Items.AffixText(key, value)
    local def = ns.AFFIX_BY_ID[key]
    local fmt = def and def.fmt or ns.EXTRA_STAT_FMT[key] or ns.STONE_STAT_FMT[key]
    if not fmt then return key .. " " .. fmtValue(value) end
    return (T(fmt):gsub("%%s", fmtValue(value))):gsub("%%%%", "%%")
end

-- Returns a list of { text, r, g, b } lines. equip (optional) is used to show set progress.
function Items.Tooltip(item, classId, equip)
    local b = ns.BASES[item.base]
    local rar = ns.RARITY[item.rarity]
    local lines = {}
    local function add(text, r, g, bl) lines[#lines + 1] = { text, r or 1, g or 1, bl or 1 } end
    local cr, cg, cb = Items.Color(item)
    add(Items.Name(item), cr, cg, cb)
    local slotName = T(ns.SLOT_NAMES[b.slot])
    local kind = item.set and ns.tr("세트", "Set") or ((item.rarity == 1 and item.sup) and ns.tr("고급", "Superior")) or T(rar.name)
    -- (only the higher grades are named: "Normal  ·  Normal Sword" said the same thing twice)
    local gi = Items.Grade(item)
    local grade = (isJewel(item) or gi <= 1) and "" or (T(ns.GRADE_NAMES[gi]) .. " ")
    add(kind .. "  ·  " .. grade .. T(b.name) .. "  ·  " .. slotName .. "  ·  "
        .. ns.tr("아이템 레벨 ", "Item Level ") .. item.ilvl, 0.7, 0.7, 0.7)
    if item.eth then
        add(ns.tr("무형 (수리할 수 없음)", "Ethereal (Cannot be Repaired)"), 0.55, 0.65, 0.85)
    end
    if b.charm then
        add(ns.tr("가방에 지니고 있으면 효과가 있습니다 (보관함에서는 없음)", "Works while carried in the bags (not in the stash)"), 0.75, 0.7, 0.55)
    end
    if b.jewel then
        add(ns.tr("도가니에 장비와 함께 넣으면 빈 소켓에 끼워집니다", "Put it in the crucible with a socketed item to set it"), 0.75, 0.7, 0.55)
    end
    if item.unid then
        local st = Items.Stats(item)
        if st.wMin then
            local m = 1 / (1 + (item.sup and item.sup.pct or 0) / 100)
            add(ns.tr("피해 ", "Damage ") .. floor(st.wMin * m + 0.5) .. " - " .. floor(st.wMax * m + 0.5))
        end
        if b.armor then add(ns.tr("방어도 ", "Armor ") .. st.armor) end
        add(ns.tr("감정되지 않음", "Unidentified"), 1, 0.25, 0.25)
        add(ns.tr("마을로 돌아가면 감정됩니다.", "It will be identified back in town."), 0.6, 0.6, 0.6)
        add(ns.tr("판매가: ", "Sells for: ") .. ns.comma(Items.SellPrice(item)) .. ns.tr(" 금화", " gold"), 1, 0.85, 0.3)
        return lines
    end
    if item.abyssal then
        add(ns.tr("심연의 힘이 깃든 장비 (능력치 +30%)", "Abyss-touched (+30% stats)"), 0.75, 0.55, 1)
    end
    if item.plus and item.plus > 0 then
        add(ns.tr("강화 +", "Enhanced +") .. item.plus .. "  (" .. ns.tr("능력치 +", "stats +")
            .. floor(item.plus * Items.ENHANCE_STEP * 100 + 0.5) .. "%)", 1, 0.85, 0.4)
    end
    local st = Items.Stats(item)
    if st.wMin then
        add(ns.tr("피해 ", "Damage ") .. floor(st.wMin + 0.5) .. " - " .. floor(st.wMax + 0.5))
        add(ns.tr("공격 주기 ", "Attack Time ") .. string.format("%.2f", st.wSpeed)
            .. ns.tr("초", "s") .. (b.twoHand and ns.tr("  (양손)", "  (Two-Hand)") or ""), 0.8, 0.8, 0.8)
    end
    if b.armor then add(ns.tr("방어도 ", "Armor ") .. st.armor) end
    if b.block then add(ns.tr("방어 확률 ", "Block Chance ") .. b.block .. "%") end
    if b.implicit then
        add(Items.AffixText(b.implicit[1], floor(b.implicit[2] + b.implicit[3] * Items.BaseLevel(item) + 0.5)), 0.8, 0.8, 1)
    end
    -- What makes a superior item better than a normal one.
    if item.sup then
        if item.sup.pct then
            add((b.slot == "weapon") and Items.AffixText("dmgPct", item.sup.pct) or Items.AffixText("armorPct", item.sup.pct), 0.55, 0.75, 1)
        end
        if item.sup.acc then add(Items.AffixText("acc", item.sup.acc), 0.55, 0.75, 1) end
        if item.sup.dur then add(ns.tr("최대 내구도 +", "+") .. item.sup.dur .. ns.tr("%", "% Maximum Durability"), 0.55, 0.75, 1) end
    end
    local cur, maxDur = Items.Dur(item)
    if cur then
        if cur <= 0 then
            add(ns.tr("내구도: 0 / ", "Durability: 0 of ") .. maxDur .. ns.tr("  (부서짐: 효과 없음)", "  (broken: no effect)"), 1, 0.25, 0.25)
        else
            local low = Items.Worn(item)
            add(ns.tr("내구도: ", "Durability: ") .. cur .. ns.tr(" / ", " of ") .. maxDur, 1, low and 0.85 or 1, low and 0.2 or 1)
        end
    end
    if item.affixes then
        for _, a in ipairs(item.affixes) do
            if ns.AFFIX_BY_ID[a[1]] then
                -- The tier of a rolled affix follows it in grey.
                local tier = a[3] and ("  |cff808080" .. ns.TIER_NUMERALS[a[3]] .. "|r") or ""
                add(Items.AffixText(a[1], Items.AffixValue(item, a[1], a[2])) .. tier, 0.55, 0.75, 1)
            else
                add(Items.AffixText(a[1], a[2]), 1, 0.6, 0.15)
            end
        end
    end
    if item.sockets and item.sockets > 0 then
        local cat = ns.SocketCategory(item.base)
        local ins, mul = Items.Inscription(item)
        add(" ")
        add(ns.tr("소켓 ", "Sockets ") .. (item.stones and #item.stones or 0) .. "/" .. item.sockets, 0.8, 0.8, 0.8)
        for i = 1, item.sockets do
            local sn = item.stones and item.stones[i]
            if sn and sn[1] == "jewel" then
                local parts = {}
                for _, a in ipairs(sn[2].affixes) do parts[#parts + 1] = Items.AffixText(a[1], a[2]) end
                local c = ns.RARITY[sn[2].rarity or 2].color
                add("  " .. sn[2].name .. ": " .. table.concat(parts, ", "), c[1], c[2], c[3])
            elseif sn then
                local def = ns.STONES[sn[1]]
                local eff = def[cat]
                add("  " .. ns.StoneName(sn[1], sn[2]) .. ": " .. Items.AffixText(eff[1], eff[2][sn[2]]),
                    def.color[1], def.color[2], def.color[3])
            else
                add("  " .. ns.tr("(빈 소켓)", "(empty socket)"), 0.5, 0.5, 0.5)
            end
        end
        if ins then
            add(ns.tr("각인: ", "Inscription: ") .. T(ins.name), 1, 0.8, 0.3)
            local parts = {}
            for key, v in pairs(Items.InscriptionStats(item, ins, mul)) do parts[#parts + 1] = Items.AffixText(key, v) end
            table.sort(parts)
            for _, text in ipairs(parts) do add("  " .. text, 1, 0.8, 0.3) end
        elseif item.rarity == 1 and Items.FreeSockets(item) > 0 then
            add(ns.tr("일반 장비의 소켓을 정해진 순서로 채우면 각인이 새겨집니다.",
                "Filling a plain item's sockets in the right order makes an inscription."), 0.6, 0.6, 0.6)
        end
    end
    if item.leg == ns.LIGHT_KEY.id then
        add(ns.tr("도가니에 여명석 정수 이상 1개와 함께 넣으면", "In the crucible with a Dawnstone essence or better"), 0.75, 0.65, 1)
        add(ns.tr("어디로도 이어지지 않는 들판이 열립니다.", "it opens a field no road leads to."), 0.75, 0.65, 1)
    end
    if item.set and ns.SETS[item.set] then
        local set = ns.SETS[item.set]
        local have, seen = 0, {}
        if equip then have, seen = Items.SetCount(equip, item.set) end
        -- This piece's own bonus, worn with another of its set.
        local own = Items.SetPartial(item)
        if own then
            local parts = {}
            for key, v in pairs(own) do parts[#parts + 1] = Items.AffixText(key, v) end
            table.sort(parts)
            local on = have >= 2
            for _, text in ipairs(parts) do
                add(text .. ns.tr(" (세트 2개)", " (2 set items)"), on and 0.4 or 0.5, on and 1 or 0.5, on and 0.6 or 0.5)
            end
        end
        add(" ")
        add(T(set.name) .. "  (" .. have .. "/" .. #set.pieces .. ")", ns.SET_COLOR[1], ns.SET_COLOR[2], ns.SET_COLOR[3])
        for pi, piece in ipairs(set.pieces) do
            local on = seen[pi]
            add("  " .. T(piece.name), on and 0.6 or 0.5, on and 1 or 0.5, on and 0.7 or 0.5)
        end
        for need = 2, #set.pieces do
            local bonus = set.bonus[need]
            if bonus then
                local parts = {}
                for key, v in pairs(bonus) do parts[#parts + 1] = Items.AffixText(key, v) end
                table.sort(parts)
                local on = have >= need
                add("(" .. need .. ") " .. table.concat(parts, ", "), on and 0.4 or 0.5, on and 1 or 0.5, on and 0.6 or 0.5)
            end
        end
    end
    local rm, ra = Items.StatReq(item)
    local pst = ns.Game.player and ns.Game.player.st
    if rm > 0 then
        local ok = not pst or (pst.might or 0) >= rm
        add(ns.tr("요구 힘 ", "Requires Might ") .. rm, ok and 0.7 or 1, ok and 0.7 or 0.25, ok and 0.7 or 0.25)
    end
    if ra > 0 then
        local ok = not pst or (pst.agility or 0) >= ra
        add(ns.tr("요구 민첩 ", "Requires Agility ") .. ra, ok and 0.7 or 1, ok and 0.7 or 0.25, ok and 0.7 or 0.25)
    end
    local req = Items.ReqLevel(item)
    if req > 1 then
        local lvl = ns.Game.char and ns.Game.char.level or 99
        add(ns.tr("요구 레벨 ", "Requires Level ") .. req, (lvl >= req) and 0.7 or 1, (lvl >= req) and 0.7 or 0.25, (lvl >= req) and 0.7 or 0.25)
    end
    if b.class then
        local ok = (not classId) or b.class == ns.Gear(classId)
        -- Named by the classes that can use it.
        local who = {}
        for _, cid in ipairs(ns.CLASS_ORDER) do
            if ns.Gear(cid) == b.class then who[#who + 1] = T(ns.CLASSES[cid].name) end
        end
        add(table.concat(who, ", ") .. ns.tr(" 전용", " only"), ok and 0.6 or 1, ok and 0.9 or 0.25, ok and 0.6 or 0.25)
    end
    add(ns.tr("판매가: ", "Sells for: ") .. ns.comma(Items.SellPrice(item)) .. ns.tr(" 금화", " gold"), 1, 0.85, 0.3)
    return lines
end
