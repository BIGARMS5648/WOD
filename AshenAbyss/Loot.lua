-- Ashen Abyss: what falls from what, the grades of gear, and inscription stones.
local ADDON, ns = ...
local floor, min, max = math.floor, math.min, math.max

---------------------------------------------------------------------------
-- Drop tables. A kill is rolled in steps: does this kind of creature drop a piece of gear at all
-- (item), then which group of gear it carries (arms, armor, trinkets), then the base within the
-- group, its rarity, and its affixes. gold / potion / stone scale the chance of those.
---------------------------------------------------------------------------
ns.LOOT_FAMILY = {
    zombie = "undead", skeleton = "undead", cultist = "cult", goblin = "raider", orc_archer = "raider",
    orc_heavy = "brute", minotaur = "brute", bear = "beast", ant = "vermin", spider = "vermin", slime = "vermin",
    demon = "fiend",
}
ns.LOOT = {
    -- the dead keep what they were buried with
    undead = { item = 1.0, gold = 0.8, potion = 0.8, stone = 1.2, group = { arms = 3, armor = 3, trinket = 4 } },
    -- cultists carry charms and little else
    cult   = { item = 1.1, gold = 1.0, potion = 1.0, stone = 1.6, group = { arms = 3, armor = 2, trinket = 5 } },
    -- raiders carry weapons and purses
    raider = { item = 1.0, gold = 1.5, potion = 1.0, stone = 0.6, group = { arms = 5, armor = 4, trinket = 1 } },
    brute  = { item = 1.2, gold = 1.0, potion = 0.8, stone = 0.6, group = { arms = 5, armor = 5, trinket = 0.5 } },
    -- beasts have swallowed the odd traveller
    beast  = { item = 0.7, gold = 0.4, potion = 1.6, stone = 0.8, group = { arms = 1, armor = 5, trinket = 1 } },
    vermin = { item = 0.6, gold = 0.5, potion = 1.5, stone = 1.4, group = { arms = 1, armor = 2, trinket = 4 } },
    fiend  = { item = 1.2, gold = 1.2, potion = 0.6, stone = 1.5, group = { arms = 4, armor = 3, trinket = 3 } },
}
ns.LOOT_DEFAULT = { item = 1, gold = 1, potion = 1, stone = 1, group = { arms = 1, armor = 1, trinket = 1 } }

function ns.BaseGroup(baseId)
    local slot = ns.BASES[baseId].slot
    if slot == "weapon" or slot == "offhand" then return "arms" end
    if slot == "amulet" or slot == "ring" then return "trinket" end
    return "armor"
end

---------------------------------------------------------------------------
-- Affix tiers. An affix comes in six tiers; an item can only carry the tiers its level has
-- reached, and the highest of those is the likeliest but not certain.
---------------------------------------------------------------------------
ns.AFFIX_TIER_LEVELS = { 1, 14, 28, 44, 62, 80 }
ns.AFFIX_TIER_WEIGHT = { 8, 4, 2, 1, 0.5, 0.5 }        -- from the highest tier open downwards
ns.TIER_NUMERALS = { "I", "II", "III", "IV", "V", "VI" }

---------------------------------------------------------------------------
-- Grades of each base: the plain make, the better one found from level 35, the best from 65.
---------------------------------------------------------------------------
ns.GRADE_LEVELS = { 1, 35, 65 }
ns.GRADE_MUL = { 1, 1.05, 1.1 }
ns.BASE_GRADES = {
    sword    = { { "검", "Sword" }, { "전투검", "War Sword" }, { "용사의 검", "Champion Blade" } },
    axe2h    = { { "대도끼", "Greataxe" }, { "전쟁 도끼", "War Axe" }, { "거인 도끼", "Giant's Axe" } },
    mace     = { { "철퇴", "Mace" }, { "전쟁 철퇴", "War Mace" }, { "심판의 철퇴", "Doomhammer Mace" } },
    bow      = { { "활", "Bow" }, { "장궁", "Longbow" }, { "강철 활", "Steelbow" } },
    staff    = { { "지팡이", "Staff" }, { "떡갈 지팡이", "Oak Staff" }, { "대현자의 지팡이", "Archstaff" } },
    wand     = { { "마법봉", "Wand" }, { "수정 봉", "Crystal Wand" }, { "별의 봉", "Star Wand" } },
    dagger   = { { "단검", "Dagger" }, { "비수", "Stiletto" }, { "그림자 송곳니", "Shadowfang" } },
    shield   = { { "방패", "Shield" }, { "전투 방패", "War Shield" }, { "성벽 방패", "Rampart" } },
    tome     = { { "마법서", "Tome" }, { "비전서", "Grimoire" }, { "금단의 서", "Forbidden Codex" } },
    quiver   = { { "화살통", "Quiver" }, { "사냥꾼의 화살통", "Hunter's Quiver" }, { "매의 화살통", "Hawk Quiver" } },
    offblade = { { "왼손 칼", "Off-hand Blade" }, { "받아넘기는 칼", "Parrying Blade" }, { "쌍둥이 송곳니", "Twin Fang" } },
    helm     = { { "투구", "Helm" }, { "전투 투구", "War Helm" }, { "왕관 투구", "Crowned Helm" } },
    chest    = { { "갑옷", "Armor" }, { "판금 갑옷", "Plate Armor" }, { "수호자의 갑옷", "Warden's Plate" } },
    gloves   = { { "장갑", "Gloves" }, { "건틀릿", "Gauntlets" }, { "용사의 건틀릿", "Champion Gauntlets" } },
    boots    = { { "장화", "Boots" }, { "전투 장화", "War Boots" }, { "질주의 장화", "Striders" } },
    belt     = { { "허리띠", "Belt" }, { "전투 허리띠", "War Belt" }, { "거인의 허리띠", "Giant's Girdle" } },
    amulet   = { { "목걸이", "Amulet" }, { "부적", "Talisman" }, { "별의 목걸이", "Star Pendant" } },
    ring     = { { "반지", "Ring" }, { "인장 반지", "Signet" }, { "별의 반지", "Star Band" } },
}

function ns.Grade(ilvl)
    local g = 1
    for i, lvl in ipairs(ns.GRADE_LEVELS) do
        if ilvl >= lvl then g = i end
    end
    return g
end

---------------------------------------------------------------------------
-- Inscription stones. Five kinds, three ranks. Set into a socket, a stone gives one thing in a
-- weapon, another in armor, another in a trinket. Three of a kind and rank make one of the next.
---------------------------------------------------------------------------
ns.STONE_ORDER = { "ember", "frost", "storm", "blood", "shade" }
ns.STONE_RANKS = { { "조각", "Chip" }, { "결정", "Crystal" }, { "정수", "Essence" } }
ns.STONES = {
    ember = { name = { "불씨석", "Emberstone" }, icon = "gem_ruby", color = { 1, 0.75, 0.5 },
              weapon = { "dmgPct", { 6, 12, 20 } }, armor = { "lifePct", { 3, 6, 10 } }, trinket = { "resFire", { 8, 15, 25 } } },
    frost = { name = { "서리석", "Rimestone" }, icon = "gem_sapphire", color = { 1, 1, 1 },
              weapon = { "crit", { 2, 4, 7 } }, armor = { "armorPct", { 10, 20, 35 } }, trinket = { "resCold", { 8, 15, 25 } } },
    storm = { name = { "뇌석", "Stormstone" }, icon = "gem_diamond", color = { 1, 0.95, 0.5 },
              weapon = { "haste", { 3, 6, 10 } }, armor = { "moveSpeed", { 3, 5, 8 } }, trinket = { "resLight", { 8, 15, 25 } } },
    blood = { name = { "혈석", "Bloodstone" }, icon = "gem_ruby", color = { 0.85, 0.35, 0.45 },
              weapon = { "leech", { 1, 2, 3 } }, armor = { "dr", { 1, 2, 3 } }, trinket = { "lifePct", { 3, 5, 8 } } },
    shade = { name = { "그림자석", "Shadestone" }, icon = "gem_diamond", color = { 0.7, 0.55, 1 },
              weapon = { "critMultPct", { 8, 15, 25 } }, armor = { "evaPct", { 8, 15, 25 } }, trinket = { "mf", { 8, 15, 25 } } },
}
ns.STONE_STAT_FMT = {
    critMultPct = { "치명타 피해 +%s%%", "+%s%% Critical Damage" },
    evaPct = { "회피 +%s%%", "+%s%% Evasion" },
    dr = { "받는 피해 -%s%%", "-%s%% Damage Taken" },
}

-- How many sockets a base can have.
function ns.MaxSockets(baseId)
    local b = ns.BASES[baseId]
    if b.slot == "weapon" then return 3 end
    if b.slot == "chest" then return 3 end
    if b.slot == "helm" or b.block then return 2 end
    return 1
end

function ns.SocketCategory(baseId)
    local slot = ns.BASES[baseId].slot
    if slot == "weapon" then return "weapon" end
    if slot == "amulet" or slot == "ring" then return "trinket" end
    return "armor"
end

function ns.StoneName(family, rank)
    return ns.T(ns.STONES[family].name) .. " " .. ns.T(ns.STONE_RANKS[rank])
end

---------------------------------------------------------------------------
-- Inscriptions. A plain (common) item whose sockets are all filled with exactly these stones, in
-- this order, takes a name and powers of its own. stats are multiples of the affix formulas at
-- the item's level (like legendaries), flat are fixed numbers; better stones make it stronger.
---------------------------------------------------------------------------
ns.INSCRIPTIONS = {
    { id = "daybreak", name = { "여명", "Daybreak" }, slot = "weapon", seq = { "ember", "storm", "ember" },
      stats = { dmgPct = 1.5, addFire = 2.0 }, flat = { haste = 10 } },
    { id = "hoarfrost", name = { "서릿발", "Hoarfrost" }, slot = "weapon", seq = { "frost", "frost", "shade" },
      stats = { dmgPct = 1.3, addCold = 2.0 }, flat = { crit = 6 } },
    { id = "stormeye", name = { "폭풍의 눈", "Stormeye" }, slot = "weapon", seq = { "storm", "shade", "storm" },
      stats = { dmgPct = 1.3, addLight = 2.2 }, flat = { haste = 12 } },
    { id = "thirst", name = { "갈증", "Thirst" }, slot = "weapon", seq = { "blood", "shade", "blood" },
      stats = { dmgPct = 1.4, lifeOnKill = 2.0 }, flat = { leech = 4 } },
    { id = "citadel", name = { "성채", "Citadel" }, slot = "chest", seq = { "frost", "blood", "frost" },
      stats = { armorPct = 1.8, life = 2.2 }, flat = { resAll = 12 } },
    { id = "deathless", name = { "불사", "Deathless" }, slot = "chest", seq = { "blood", "blood", "ember" },
      stats = { life = 2.6, lifeRegen = 2.0 }, flat = { dr = 6 } },
    { id = "shadowgait", name = { "그림자 걸음", "Shadowgait" }, slot = "chest", seq = { "shade", "storm", "shade" },
      stats = { eva = 2.0, life = 1.2 }, flat = { moveSpeed = 12, mf = 30 } },
    { id = "insight", name = { "통찰", "Insight" }, slot = "helm", seq = { "storm", "frost" },
      stats = { mana = 2.0, manaRegen = 2.0 }, flat = { skills = 1 } },
    { id = "rampart", name = { "방벽", "Rampart" }, slot = "offhand", seq = { "frost", "ember" },
      stats = { armorPct = 1.6, life = 1.4 }, flat = { resAll = 10 } },
}

---------------------------------------------------------------------------
-- Shrines: standing stones in the wilds. Touching one grants its blessing for a while.
---------------------------------------------------------------------------
ns.SHRINES = {
    { id = "war", name = { "전투의 성소", "Shrine of War" }, mods = { dmgPct = 40 }, dur = 90, color = { 1, 0.5, 0.3 },
      text = { "피해 +40%", "+40% damage" } },
    { id = "ward", name = { "수호의 성소", "Shrine of Warding" }, mods = { dr = 20, armorPct = 50 }, dur = 90, color = { 0.5, 0.7, 1 },
      text = { "받는 피해 -20%, 방어도 +50%", "-20% damage taken, +50% armor" } },
    { id = "winds", name = { "질풍의 성소", "Shrine of Winds" }, mods = { haste = 25, moveSpeed = 20 }, dur = 90, color = { 0.7, 1, 0.7 },
      text = { "공격 속도 +25%, 이동 속도 +20%", "+25% attack speed, +20% movement speed" } },
    { id = "insight", name = { "깨달음의 성소", "Shrine of Insight" }, mods = {}, xp = 0.5, dur = 120, color = { 1, 1, 0.6 },
      text = { "경험치 +50%", "+50% experience" } },
    { id = "fortune", name = { "재물의 성소", "Shrine of Fortune" }, mods = { mf = 100, gf = 100 }, dur = 120, color = { 1, 0.85, 0.3 },
      text = { "아이템 발견 +100%, 금화 +100%", "+100% magic find, +100% gold" } },
    { id = "well", name = { "생명의 샘", "Wellspring" }, refill = true, color = { 0.4, 1, 0.6 },
      text = { "생명력과 마나를 모두 회복", "Life and mana restored" } },
}
ns.SHRINE_BY_ID = {}
for _, sh in ipairs(ns.SHRINES) do ns.SHRINE_BY_ID[sh.id] = sh end

---------------------------------------------------------------------------
-- Hirelings: one sword for hire fights at the hero's side for good (until another is hired).
-- What they deal follows the hero's own weapon, so they stay useful at every level.
---------------------------------------------------------------------------
ns.HIRELINGS = {
    { id = "archer", name = { "궁수", "Archer" }, desc = { "멀리서 활을 쏩니다.", "Shoots from afar." },
      sprite = "hero_stalker", tint = { 0.95, 0.85, 0.7 }, scale = 0.95, ranged = true, reach = 7.5, rate = 0.9, power = 0.28,
      fx = "arrow", element = "phys", speed = 5.6 },
    { id = "guard", name = { "방패병", "Shieldbearer" }, desc = { "앞에 서서 적을 붙잡고 주변까지 벱니다.", "Stands in front, holds foes and cuts those beside them." },
      sprite = "hero_vanguard", tint = { 0.85, 0.9, 1 }, scale = 0.95, reach = 1.7, rate = 1.0, power = 0.32, splash = 1.4,
      element = "phys", speed = 5.6 },
    { id = "mystic", name = { "서리 술사", "Frost Mystic" }, desc = { "냉기 화살로 적을 느리게 합니다.", "Slows foes with bolts of frost." },
      sprite = "hero_ember", tint = { 0.8, 0.9, 1 }, scale = 0.95, ranged = true, reach = 7.5, rate = 1.2, power = 0.26,
      fx = "ice", element = "cold", chill = 1.5, speed = 5.4 },
}
ns.HIRE_BY_ID = {}
for _, h in ipairs(ns.HIRELINGS) do
    h.kind = "minion"
    h.mult = function() return h.power end
    ns.HIRE_BY_ID[h.id] = h
end
