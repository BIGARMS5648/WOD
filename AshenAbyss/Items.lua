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
    return (not b.class) or b.class == classId
end

function Items.SlotOf(item)
    return ns.BASES[item.base].slot
end

-- Additive stat contributions of one item.
function Items.Stats(item)
    local cached = statCache[item]
    if cached then return cached end
    local b = ns.BASES[item.base]
    local q = item.q or 1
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
            st[a[1]] = (st[a[1]] or 0) + a[2]
        end
    end
    statCache[item] = st
    return st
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

function Items.Name(item)
    local b = ns.BASES[item.base]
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
    local baseName = T(tierName(item.ilvl)) .. " " .. T(b.name)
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

function Items.ColoredName(item)
    return "|cff" .. ns.RARITY[item.rarity].hex .. Items.Name(item) .. "|r"
end

function Items.Value(item)
    local l = item.ilvl
    local v = (6 + l * 4 + l * l * 0.12) * ns.RARITY[item.rarity].value
    if ns.BASES[item.base].slot == "weapon" then v = v * 1.4 end
    return max(1, floor(v))
end

function Items.SellPrice(item)
    return max(1, floor(Items.Value(item) * 0.2))
end

-- Rarity roll. mf = magic find %, bonus = multiplier from the source (elite, boss, chest).
function Items.RollRarity(rng, mf, bonus, ilvl)
    local eff = 1 + (mf * 250 / (mf + 250)) / 100
    bonus = bonus or 1
    local wLeg = 0.2 * eff * bonus
    local wEpic = 1.2 * eff * bonus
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
}

function Items.RandomBase(rng, classId)
    local smart = classId and rng:chance(0.6)
    local total, list = 0, {}
    for _, id in ipairs(ns.BASE_LIST) do
        local b = ns.BASES[id]
        if not smart or not b.class or b.class == classId then
            local w = BASE_WEIGHT[id]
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

local function rollAffixes(rng, base, ilvl, count, onePerSide)
    local pool = {}
    for _, def in ipairs(ns.AFFIXES) do
        if def.slots[base] and ilvl >= (def.minLvl or 1) then pool[#pool + 1] = def end
    end
    local out, used = {}, {}
    local havePre, haveSuf = false, false
    for _ = 1, count do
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
                    out[#out + 1] = { def.id, affixValue(def, ilvl, rng:range(0.6, 1.0)) }
                    break
                end
            end
        end
    end
    return out
end

-- opts: rarity, base, class (loot bias), mf, bonus
function Items.Generate(rng, ilvl, opts)
    opts = opts or {}
    ilvl = max(1, floor(ilvl))
    local rarity = opts.rarity or Items.RollRarity(rng, opts.mf or 0, opts.bonus, ilvl)
    local item
    if rarity == 5 then
        local cands = {}
        for _, l in ipairs(ns.LEGENDARIES) do
            if l.minLvl <= ilvl and (not opts.base or opts.base == l.base) then
                local b = ns.BASES[l.base]
                local w = (opts.class and b.class and b.class ~= opts.class) and 1 or 3
                for _ = 1, w do cands[#cands + 1] = l end
            end
        end
        if #cands == 0 then
            rarity = 4
        else
            local l = rng:pick(cands)
            item = { base = l.base, ilvl = ilvl, rarity = 5, leg = l.id, q = 1.1, affixes = {} }
            for key, mul in pairs(l.stats) do
                local def = ns.AFFIX_BY_ID[key]
                local v = (def.a + def.b * ilvl) * mul
                if key == "lifeRegen" or key == "manaRegen" then v = round1(v) else v = max(1, floor(v + 0.5)) end
                item.affixes[#item.affixes + 1] = { key, v }
            end
            if l.flat then
                for key, v in pairs(l.flat) do item.affixes[#item.affixes + 1] = { key, v } end
            end
            table.sort(item.affixes, function(a, b) return a[1] < b[1] end)
            return item
        end
    end
    local base = opts.base or Items.RandomBase(rng, opts.class)
    item = { base = base, ilvl = ilvl, rarity = rarity, q = round1(rng:range(0.9, 1.1) * 10) / 10 }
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

local function fmtValue(v)
    if v == floor(v) then return tostring(v) end
    return string.format("%.1f", v)
end

function Items.AffixText(key, value)
    local def = ns.AFFIX_BY_ID[key]
    local fmt = def and def.fmt or ns.EXTRA_STAT_FMT[key]
    if not fmt then return key .. " " .. fmtValue(value) end
    return (T(fmt):gsub("%%s", fmtValue(value))):gsub("%%%%", "%%")
end

-- Returns a list of { text, r, g, b } lines.
function Items.Tooltip(item, classId)
    local b = ns.BASES[item.base]
    local rar = ns.RARITY[item.rarity]
    local lines = {}
    local function add(text, r, g, bl) lines[#lines + 1] = { text, r or 1, g or 1, bl or 1 } end
    add(Items.Name(item), rar.color[1], rar.color[2], rar.color[3])
    local slotName = T(ns.SLOT_NAMES[b.slot])
    add(T(rar.name) .. " " .. T(b.name) .. "  ·  " .. slotName .. "  ·  "
        .. ns.tr("아이템 레벨 ", "Item Level ") .. item.ilvl, 0.7, 0.7, 0.7)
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
                add(Items.AffixText(a[1], a[2]), 0.55, 0.75, 1)
            else
                add(Items.AffixText(a[1], a[2]), 1, 0.6, 0.15)
            end
        end
    end
    if b.class then
        local ok = (not classId) or b.class == classId
        add(T(ns.CLASSES[b.class].name) .. ns.tr(" 전용", " only"), ok and 0.6 or 1, ok and 0.9 or 0.25, ok and 0.6 or 0.25)
    end
    add(ns.tr("판매가: ", "Sells for: ") .. ns.comma(Items.SellPrice(item)) .. ns.tr(" 금화", " gold"), 1, 0.85, 0.3)
    return lines
end
