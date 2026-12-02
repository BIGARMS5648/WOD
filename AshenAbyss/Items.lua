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

-- The level a hero must have reached to wear it. Plain and crude gear can be worn by anyone.
function Items.ReqLevel(item)
    if item.rarity <= 1 then return 1 end
    return max(1, min(90, floor(item.ilvl * 0.85) - 1))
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
    local q = (item.q or 1) * plusMul(item) * ns.GRADE_MUL[ns.Grade(item.ilvl)]
    local st = {}
    if b.slot == "weapon" then
        local avg = ns.WeaponDamage(item.ilvl) * b.dmg * q
        st.wMin, st.wMax, st.wSpeed = avg * 0.75, avg * 1.25, b.speed
    end
    if b.armor then st.armor = floor(ns.ArmorValue(item.ilvl) * b.armor * q + 0.5) end
    if b.block then st.block = b.block end
    if b.implicit then
        st[b.implicit[1]] = floor(b.implicit[2] + b.implicit[3] * item.ilvl + 0.5)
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
            local eff = ns.STONES[sn[1]][cat]
            st[eff[1]] = (st[eff[1]] or 0) + eff[2][sn[2]]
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

local function tierName(ilvl)
    local name = ns.ITEM_TIERS[1][2]
    for _, t in ipairs(ns.ITEM_TIERS) do
        if ilvl >= t[1] then name = t[2] end
    end
    return name
end

local function plainName(item)
    local b = ns.BASES[item.base]
    if item.set then
        local piece = ns.SETS[item.set] and ns.SETS[item.set].pieces[item.piece]
        if piece then return T(piece.name) end
    end
    if item.leg then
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
    local baseName = T(tierName(item.ilvl)) .. " " .. T(grades and grades[ns.Grade(item.ilvl)] or b.name)
    local ins = Items.Inscription(item)
    if ins then
        return (ns.lang == 1) and (T(ins.name) .. "의 " .. T(grades and grades[ns.Grade(item.ilvl)] or b.name))
            or (T(grades and grades[ns.Grade(item.ilvl)] or b.name) .. " of " .. T(ins.name))
    end
    if item.rarity == 0 then
        return T(ns.RARITY[0].name) .. " " .. baseName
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
    if item.abyssal then name = ns.tr("심연의 ", "Abyssal ") .. name end
    if item.plus and item.plus > 0 then name = name .. " +" .. item.plus end
    return name
end

-- Key of the item's picture in the icon atlas. Each base type has a few, from plain to grand:
-- gear looks better as its level rises, legendaries and set pieces use the grandest,
-- and jewellery simply varies from piece to piece.
function Items.Icon(item)
    local list = ns.ART and ns.ART.itemIcons and ns.ART.itemIcons[item.base]
    if not list then return nil end
    local n = #list
    local slot = ns.BASES[item.base].slot
    local i
    if slot == "ring" or slot == "amulet" then
        i = (item.ilvl * 7 + (item.na or 0) * 3 + (item.nb or 0) + item.rarity * 5 + (item.piece or 0)) % n + 1
    elseif item.rarity >= 5 then
        i = n
    else
        i = min(n, 1 + floor((min(item.ilvl, 80) - 1) / 80 * n))
    end
    return list[i]
end

-- Display colour: set pieces have their own.
function Items.Color(item)
    if item.set then return ns.SET_COLOR[1], ns.SET_COLOR[2], ns.SET_COLOR[3] end
    local c = ns.RARITY[item.rarity].color
    return c[1], c[2], c[3]
end

function Items.ColoredName(item)
    return "|cff" .. (item.set and ns.SET_HEX or ns.RARITY[item.rarity].hex) .. Items.Name(item) .. "|r"
end

-- Worth of the item as it dropped (no enhancement).
function Items.BaseValue(item)
    local l = item.ilvl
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

function Items.SellPrice(item)
    return max(1, floor(Items.Value(item) * 0.2))
end

-- Rarity roll. mf = magic find %, bonus = multiplier from the source (elite, boss, chest).
function Items.RollRarity(rng, mf, bonus, ilvl)
    local eff = 1 + (mf * 250 / (mf + 250)) / 100
    bonus = bonus or 1
    local wLeg = 0.05 * eff * bonus
    local wEpic = 0.7 * eff * bonus
    local wRare = 6 * eff * min(bonus, 3)
    local wUnc = 24 * eff
    local wCommon, wCrude = 45, 23.6 / bonus
    if ilvl < 5 then wLeg = 0 end
    local total = wLeg + wEpic + wRare + wUnc + wCommon + wCrude
    local r = rng:next() * total
    if r < wLeg then return 5 end
    r = r - wLeg
    if r < wEpic then return 4 end
    r = r - wEpic
    if r < wRare then return 3 end
    r = r - wRare
    if r < wUnc then return 2 end
    r = r - wUnc
    if r < wCommon then return 1 end
    return 0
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
            total = total + w
            list[#list + 1] = { id, w }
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

-- forced (optional): affix ids that are on the item for certain, at the best tier and a high roll.
local function rollAffixes(rng, base, ilvl, count, onePerSide, forced)
    local pool = {}
    for _, def in ipairs(ns.AFFIXES) do
        if def.slots[base] and ilvl >= (def.minLvl or 1) then pool[#pool + 1] = def end
    end
    local out, used = {}, {}
    local havePre, haveSuf = false, false
    if forced then
        for _, id in ipairs(forced) do
            local def = ns.AFFIX_BY_ID[id]
            if def and not used[id] then
                used[id] = true
                if def.pre then havePre = true else haveSuf = true end
                out[#out + 1] = { id, affixValue(def, ilvl, rng:range(0.9, 1.0)), def.fixed and nil or topTier(ilvl) }
            end
        end
    end
    for _ = #out + 1, count do
        local total = 0
        for _, def in ipairs(pool) do
            if not used[def.id] and not (onePerSide and ((def.pre and havePre) or (not def.pre and haveSuf))) then
                total = total + def.w
            end
        end
        if total <= 0 then break end
        local r = rng:next() * total
        for _, def in ipairs(pool) do
            if not used[def.id] and not (onePerSide and ((def.pre and havePre) or (not def.pre and haveSuf))) then
                r = r - def.w
                if r <= 0 then
                    used[def.id] = true
                    if def.pre then havePre = true else haveSuf = true end
                    -- Which tier of the affix: the highest this item level has reached is likeliest.
                    local levels, weights = ns.AFFIX_TIER_LEVELS, ns.AFFIX_TIER_WEIGHT
                    local top = 1
                    for t = 1, #levels do if ilvl >= levels[t] then top = t end end
                    local tw = 0
                    for t = 1, top do tw = tw + weights[top - t + 1] end
                    local pick, tier = rng:next() * tw, top
                    for t = top, 1, -1 do
                        pick = pick - weights[top - t + 1]
                        if pick <= 0 then tier = t; break end
                    end
                    local ref = (tier == top) and ilvl or (levels[tier + 1] - 1)
                    out[#out + 1] = { def.id, affixValue(def, ref, rng:range(0.8, 1.0)), def.fixed and nil or tier }
                    break
                end
            end
        end
    end
    return out
end

Items.rollAffixes = rollAffixes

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

-- Rolls a magic, rare or epic item's affixes anew; the stone kind guarantees one of its theme.
function Items.Reforge(rng, item, family)
    local n = (item.rarity == 2) and rng:int(1, 2) or (item.rarity == 3) and rng:int(3, 4) or rng:int(5, 6)
    item.affixes = rollAffixes(rng, item.base, item.ilvl, n, item.rarity == 2,
        Items.ThemeAffixes(rng, item.base, item.ilvl, family, 1))
    Items.Invalidate(item)
end

-- Makes a plain item rare (epic with essences or better), with two affixes of the stone's theme.
function Items.Forge(rng, item, family, rank)
    item.rarity = (rank >= 3) and 4 or 3
    local n = (item.rarity == 4) and rng:int(5, 6) or rng:int(3, 4)
    item.affixes = rollAffixes(rng, item.base, item.ilvl, n, false, Items.ThemeAffixes(rng, item.base, item.ilvl, family, 2))
    item.na, item.nb = rng:int(1, #ns.RARE_NAME_A), rng:int(1, #ns.RARE_NAME_B)
    if item.rarity == 4 then item.q = 1.1 end
    Items.Invalidate(item)
end

-- A legendary or set piece: fixed stats = affix formula at the item level * multiplier.
local function fixedItem(base, ilvl, stats, flat, abyssal)
    local boost = abyssal and Items.ABYSSAL_MUL or 1
    local item = { base = base, ilvl = ilvl, rarity = 5, q = 1.1 * boost, affixes = {}, abyssal = abyssal or nil }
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

-- Recomputes a legendary or set piece at another item level, keeping what was done to it.
function Items.Relevel(item, ilvl)
    local def
    if item.set then
        def = ns.SETS[item.set] and ns.SETS[item.set].pieces[item.piece]
    elseif item.leg then
        for _, l in ipairs(ns.LEGENDARIES) do if l.id == item.leg then def = l; break end end
    end
    if not def then return false end
    local fresh = fixedItem(item.base, ilvl, def.stats, def.flat, item.abyssal)
    item.ilvl, item.affixes, item.q = ilvl, fresh.affixes, fresh.q
    Items.Invalidate(item)
    return true
end

-- Chance for a legendary or set drop to be abyssal at an Abyss tier.
function Items.AbyssalChance(tier)
    if not tier or tier <= 0 then return 0 end
    return min(0.3, 0.05 + 0.02 * tier)
end

-- opts: rarity, base, class (loot bias), mf, bonus, tier (Abyss tier), set (force a set id)
function Items.Generate(rng, ilvl, opts)
    opts = opts or {}
    ilvl = max(1, floor(ilvl))
    local rarity = opts.rarity or Items.RollRarity(rng, opts.mf or 0, opts.bonus, ilvl)
    local item
    if rarity == 5 then
        -- Candidates: { kind, def, piece index }. Gear for the player's class is three times as likely.
        local cands = {}
        local gear = opts.class and ns.Gear(opts.class)
        local function weight(class) return (gear and class and class ~= gear) and 1 or 3 end
        if not opts.set then
            for _, l in ipairs(ns.LEGENDARIES) do
                if l.minLvl <= ilvl and (not opts.base or opts.base == l.base) then
                    for _ = 1, weight(ns.BASES[l.base].class) * 2 do cands[#cands + 1] = { l } end
                end
            end
        end
        for _, id in ipairs(ns.SET_ORDER) do
            local set = ns.SETS[id]
            if set.minLvl <= ilvl and (not opts.set or opts.set == id) then
                for pi, piece in ipairs(set.pieces) do
                    if not opts.base or opts.base == piece.base then
                        for _ = 1, weight(set.class or ns.BASES[piece.base].class) do cands[#cands + 1] = { set, id, pi } end
                    end
                end
            end
        end
        if #cands == 0 then
            rarity = 4
        else
            local c = rng:pick(cands)
            local abyssal = rng:chance(Items.AbyssalChance(opts.tier))
            if c[2] then
                local piece = c[1].pieces[c[3]]
                item = fixedItem(piece.base, ilvl, piece.stats, piece.flat, abyssal)
                item.set, item.piece = c[2], c[3]
            else
                item = fixedItem(c[1].base, ilvl, c[1].stats, c[1].flat, abyssal)
                item.leg = c[1].id
            end
            Items.RollSockets(rng, item)
            return item
        end
    end
    local base = opts.base or Items.RandomBase(rng, opts.class, opts.group)
    item = { base = base, ilvl = ilvl, rarity = rarity, q = round1(rng:range(0.9, 1.1) * 10) / 10 }
    Items.RollSockets(rng, item)
    if rarity == 0 then
        item.q = 0.75
    elseif rarity == 2 then
        item.affixes = rollAffixes(rng, base, ilvl, rng:int(1, 2), true)
    elseif rarity == 3 then
        item.affixes = rollAffixes(rng, base, ilvl, rng:int(3, 4), false)
        item.na, item.nb = rng:int(1, #ns.RARE_NAME_A), rng:int(1, #ns.RARE_NAME_B)
    elseif rarity == 4 then
        item.affixes = rollAffixes(rng, base, ilvl, rng:int(5, 6), false)
        item.na, item.nb = rng:int(1, #ns.RARE_NAME_A), rng:int(1, #ns.RARE_NAME_B)
        item.q = 1.1
    end
    return item
end

-- Sockets: plain gear has them most often and can have the most (it is what inscriptions are
-- made in); the better the item, the rarer and fewer.
local SOCKET_CHANCE = { [1] = 0.4, [2] = 0.25, [3] = 0.15, [4] = 0.1, [5] = 0.2 }
function Items.RollSockets(rng, item)
    local chance = SOCKET_CHANCE[item.rarity]
    if not chance or item.ilvl < 8 or not rng:chance(chance) then return end
    local most = ns.MaxSockets(item.base)
    if item.rarity == 2 then most = min(most, 2) elseif item.rarity >= 3 then most = 1 end
    -- Plain gear with the full count is what an inscription needs, so it is not rare.
    item.sockets = (item.rarity == 1 and rng:chance(0.3)) and most or rng:int(1, most)
end

-- A gamble: always at least uncommon, with a small chance of the very best.
function Items.Gamble(rng, ilvl, base, classId, tier)
    local r = rng:next() * 100
    local rarity = (r < 0.35) and 5 or ((r < 6) and 4 or ((r < 35) and 3 or 2))
    return Items.Generate(rng, ilvl, { rarity = rarity, base = base, class = classId, tier = tier })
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
    local kind = item.set and ns.tr("세트", "Set") or T(rar.name)
    add(kind .. " " .. T(b.name) .. "  ·  " .. slotName .. "  ·  "
        .. ns.tr("아이템 레벨 ", "Item Level ") .. item.ilvl, 0.7, 0.7, 0.7)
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
        add(Items.AffixText(b.implicit[1], floor(b.implicit[2] + b.implicit[3] * item.ilvl + 0.5)), 0.8, 0.8, 1)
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
            if sn then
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
    if item.set and ns.SETS[item.set] then
        local set = ns.SETS[item.set]
        local have, seen = 0, {}
        if equip then have, seen = Items.SetCount(equip, item.set) end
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
