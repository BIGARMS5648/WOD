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
    c_zombie = "undead", c_ghoul = "undead", c_corpse = "undead", c_icemummy = "undead", c_firemummy = "undead",
    c_demon = "fiend", c_hellbeast = "fiend", c_medusa = "cult",
    c_spider = "vermin", c_spider2 = "vermin", c_spider3 = "vermin", c_palespider = "vermin", c_firespider = "vermin",
    c_redspider = "vermin", c_beetle = "vermin", c_icebeast = "beast", c_reptile = "beast",
    c_ichtian = "raider", c_halberd = "raider", c_khajit = "raider", c_thief = "raider",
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
-- Seals: the lords of the acts carry them on Torment and in the Abyss. One of each opens the
-- Sealed Chamber from any waygate, where three of those lords wait together.
ns.SEALS = {
    { id = "tide", name = { "조수의 인장", "Seal of the Tide" }, from = { brine = true, jorn = true } },
    { id = "eclipse", name = { "일식의 인장", "Seal of the Eclipse" }, from = { mykarr = true, umbrael = true } },
    { id = "night", name = { "밤의 인장", "Seal of Night" }, from = { nocturne = true } },
}
ns.SEAL_LORDS = { "brine", "umbrael", "nocturne" }

-- The four kinds of foe, for gear that is made to kill one of them.
ns.MONSTER_KIND = { undead = "dead", fiend = "fiend", beast = "beast", vermin = "beast", raider = "folk", brute = "folk", cult = "folk" }
-- What spills when a creature is struck: blood, bone dust, ichor.
ns.GORE = {
    zombie = { 0.45, 0.6, 0.3 }, skeleton = { 0.85, 0.82, 0.72 }, slime = { 0.4, 0.95, 0.35 }, ant = { 0.55, 0.75, 0.25 },
    spider = { 0.5, 0.75, 0.3 }, demon = { 0.55, 0.08, 0.05 },
    c_zombie = { 0.5, 0.55, 0.25 }, c_ghoul = { 0.5, 0.55, 0.25 }, c_corpse = { 0.5, 0.55, 0.25 },
    c_icemummy = { 0.7, 0.85, 1 }, c_firemummy = { 1, 0.55, 0.2 }, c_demon = { 0.45, 0.04, 0.04 },
    c_spider = { 0.45, 0.75, 0.3 }, c_spider2 = { 0.45, 0.75, 0.3 }, c_spider3 = { 0.45, 0.75, 0.3 },
    c_palespider = { 0.55, 0.8, 0.4 }, c_firespider = { 1, 0.6, 0.2 }, c_redspider = { 0.5, 0.75, 0.3 },
    c_beetle = { 0.55, 0.75, 0.25 }, c_medusa = { 0.4, 0.6, 0.3 },
}
ns.BONY = { skeleton = true, c_icemummy = true, c_firemummy = true }
ns.MONSTER_KINDS = {
    dead  = { name = { "망자", "The Dead" }, stat = "slayDead" },
    fiend = { name = { "악마", "Fiend" }, stat = "slayFiend" },
    beast = { name = { "짐승", "Beast" }, stat = "slayBeast" },
    folk  = { name = { "약탈자", "Marauder" }, stat = "slayFolk" },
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
-- Grades of each base, as in Diablo II: every kind of gear comes in a normal make, an
-- exceptional one (from base level 35) and an elite one (from 65), better and more demanding.
-- The grade follows the level of the base itself, not the level of the item: a strong monster can
-- still drop an old normal make, whose magic is then of its own high level.
---------------------------------------------------------------------------
ns.GRADE_LEVELS = { 1, 35, 65 }
ns.GRADE_MUL = { 1, 1.05, 1.1 }
ns.GRADE_NAMES = { { "일반", "Normal" }, { "특급", "Exceptional" }, { "정예", "Elite" } }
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
-- Item quality, after Diablo II. An item that drops is tested for each quality in turn, best
-- first: unique, set, rare, magic, superior, normal; one that fails them all is low quality.
-- Each test:
--   chance = (ratio - (item level - base level) / divisor) * 128
--   magic find lowers it (unique, set and rare take magic find with diminishing returns,
--   mf * k / (mf + k)), never below the floor; the source's bonus (out of 1024) lowers it again;
--   the test passes with probability 128 / chance.
-- So an old base from a strong monster is more often magic and never low quality, and a new
-- base is often low quality. Class gear has its own row. The figures are Diablo II's item-ratio
-- table (1.10 and later) as community guides give it; they were not checked against the game's
-- own data files.
---------------------------------------------------------------------------
ns.QUALITY_ORDER = { "unique", "set", "rare", "magic", "sup", "normal" }
ns.QUALITY_RATIO = {
    plain = { unique = { 400, 1, 6400 }, set = { 160, 2, 5600 }, rare = { 100, 2, 3200 }, magic = { 34, 3, 192 },
              sup = { 12, 8, 0 }, normal = { 2, 2, 0 } },
    class = { unique = { 240, 3, 6400 }, set = { 120, 3, 5600 }, rare = { 80, 3, 3200 }, magic = { 17, 6, 192 },
              sup = { 12, 8, 0 }, normal = { 2, 2, 0 } },
}
ns.MF_FALLOFF = { unique = 250, set = 500, rare = 600 }
ns.QUALITY_RARITY = { low = 0, normal = 1, sup = 1, magic = 2, rare = 3, crafted = 4, unique = 5, set = 5 }
-- What worn-out gear is called; one of these, at random.
ns.LOW_QUALITY_NAMES = { { "질 낮은", "Low Quality" }, { "조잡한", "Crude" }, { "손상된", "Damaged" }, { "금 간", "Cracked" } }
-- Share of weapons and armor that drop ethereal (stronger, but cannot be repaired). A guess:
-- the article gives no figure.
ns.ETHEREAL_CHANCE = 0.05

---------------------------------------------------------------------------
-- Durability, as in Diablo II: weapons and armor wear down as they are used, show a warning
-- when nearly worn out and do nothing at all once broken (they are not lost: the merchant mends
-- them for gold). Bows, quivers, rings and amulets do not wear. Low quality gear has very little,
-- superior gear a tenth or so more, ethereal gear half plus one and can never be mended.
-- Wear: a weapon may lose a point on a melee hit, a worn piece of armor when the hero is hit, the
-- shield when it blocks. The base values follow the kinds of Diablo II's table (light gloves,
-- boots and belts 12 to 24, helms 12 to 50, body armor 20 to 70, maces sturdier than blades);
-- the chances of wear are this game's own.
---------------------------------------------------------------------------
ns.DURABILITY = {
    sword = 32, axe2h = 40, mace = 60, dagger = 24, staff = 30, wand = 15, offblade = 48,
    shield = 40, tome = 20, helm = 30, chest = 45, gloves = 14, boots = 14, belt = 14,
}
ns.WEAR = { weapon = 0.02, armor = 0.05, shield = 0.08 }

---------------------------------------------------------------------------
-- Might and agility a base asks for, as Diablo II's strength and dexterity: heavy armor, shields,
-- maces and axes want might, daggers and bows agility, swords and off-hand blades some of each;
-- wands, tomes and staves little. Requirement = weight * 1.2 per level of the base (ethereal
-- gear asks 10 less of each). Gear whose requirement the hero does not meet (counting what the
-- gear itself gives) cannot be put on, and does nothing if it is worn. Quivers, rings and
-- amulets ask nothing.
---------------------------------------------------------------------------
ns.STAT_REQ = {
    sword = { 0.7, 0.6 }, axe2h = { 1.0, 0.3 }, mace = { 1.05, 0 }, dagger = { 0.3, 0.75 }, bow = { 0.35, 0.95 },
    staff = { 0.35, 0 }, wand = { 0.25, 0 }, shield = { 0.9, 0 }, tome = { 0.3, 0 }, offblade = { 0.55, 0.55 },
    helm = { 0.8, 0 }, chest = { 1.0, 0 }, gloves = { 0.6, 0 }, boots = { 0.6, 0 }, belt = { 0.6, 0 },
}
ns.STAT_REQ_PER_LEVEL = 1.2

---------------------------------------------------------------------------
-- What a kill drops, after Diablo II's treasure classes: a number of picks, each of which is
-- nothing, gold, a piece of gear, junk or something good (a ring or amulet, or an inscription
-- stone). Half of Diablo II's junk is keys, scrolls and arrows, which this game has not: that half
-- drops nothing, the other half is a potion. qb is the source's quality bonus (out of 1024, see above). Champions and
-- pack leaders drop as monsters two or three levels above the area (their item level), as in
-- Diablo II. Figures for one player. The structure is Diablo II's; the weights are
-- approximations, not the game's own numbers (those could not be read from here).
---------------------------------------------------------------------------
ns.DROP_TC = {
    [0] = { picks = 1, nodrop = 100, gold = 21, equip = 19, junk = 21, good = 3, ilvl = 0 },                -- the rank and file
    [1] = { picks = 1, nodrop = 0, gold = 21, equip = 19, junk = 21, good = 3, ilvl = 2,                    -- champions
            qb = { magic = 256, rare = 128, set = 128, unique = 128 } },
    [2] = { picks = 1, nodrop = 0, gold = 21, equip = 19, junk = 21, good = 3, ilvl = 2,                    -- pack leaders: magic or better
            qb = { magic = 1024, rare = 640, set = 640, unique = 640 } },
    [3] = { picks = 5, nodrop = 15, gold = 10, equip = 40, junk = 10, good = 15, ilvl = 0,                  -- act lords: one more pick a difficulty
            qb = { magic = 1024, rare = 983, set = 983, unique = 983 } },
}
ns.CHEST_TC = { picks = 3, nodrop = 40, gold = 21, equip = 19, junk = 21, good = 3, qb = { magic = 256, rare = 128, set = 128, unique = 128 } }
ns.QUEST_CHEST_QB = { magic = 1024, rare = 512, set = 512, unique = 512 }

---------------------------------------------------------------------------
-- Inscription stones. Eight kinds, five ranks. Set into a socket, a stone gives one thing in a
-- weapon, another in armor, another in a trinket. Three of a kind and rank make one of the next,
-- so a single heart is eighty-one chips.
---------------------------------------------------------------------------
ns.STONE_ORDER = { "ember", "frost", "storm", "blood", "shade", "venom", "dawn", "iron" }
ns.STONE_RANKS = { { "조각", "Chip" }, { "결정", "Crystal" }, { "정수", "Essence" }, { "핵", "Core" }, { "심장", "Heart" } }
local RES = { 8, 15, 25, 35, 45 }
ns.STONES = {
    ember = { name = { "불씨석", "Emberstone" }, icon = "gem_diamond", color = { 1, 0.5, 0.15 },
              weapon = { "dmgPct", { 6, 12, 20, 30, 42 } }, armor = { "lifePct", { 3, 6, 10, 14, 19 } }, trinket = { "resFire", RES } },
    frost = { name = { "서리석", "Rimestone" }, icon = "gem_sapphire", color = { 1, 1, 1 },
              weapon = { "crit", { 2, 4, 7, 10, 14 } }, armor = { "armorPct", { 10, 20, 35, 50, 70 } }, trinket = { "resCold", RES } },
    storm = { name = { "뇌석", "Stormstone" }, icon = "gem_diamond", color = { 1, 0.95, 0.5 },
              weapon = { "haste", { 3, 6, 10, 14, 19 } }, armor = { "moveSpeed", { 3, 5, 8, 11, 14 } }, trinket = { "resLight", RES } },
    blood = { name = { "혈석", "Bloodstone" }, icon = "gem_ruby", color = { 1, 0.75, 0.8 },
              weapon = { "leech", { 1, 2, 3, 4, 5 } }, armor = { "dr", { 1, 2, 3, 4, 5 } }, trinket = { "lifePct", { 3, 5, 8, 11, 15 } } },
    shade = { name = { "그림자석", "Shadestone" }, icon = "gem_diamond", color = { 0.7, 0.55, 1 },
              weapon = { "critMultPct", { 8, 15, 25, 36, 50 } }, armor = { "evaPct", { 8, 15, 25, 36, 50 } }, trinket = { "mf", { 8, 15, 25, 36, 50 } } },
    venom = { name = { "독니석", "Fangstone" }, icon = "gem_emerald", color = { 0.85, 1, 0.7 },
              weapon = { "elemPct", { 5, 10, 16, 23, 32 } }, armor = { "recovery", { 10, 20, 32, 45, 60 } }, trinket = { "resPoison", RES } },
    dawn  = { name = { "새벽석", "Dawnstone" }, icon = "gem_diamond", color = { 1, 1, 1 },
              weapon = { "accPct", { 8, 15, 25, 36, 50 } }, armor = { "resAll", { 2, 4, 6, 9, 12 } }, trinket = { "xpPct", { 2, 4, 6, 9, 12 } } },
    iron  = { name = { "철석", "Ironstone" }, icon = "gem_diamond", color = { 0.5, 0.5, 0.55 },
              weapon = { "sunder", { 2, 4, 6, 8, 11 } }, armor = { "manaPct", { 4, 8, 12, 17, 23 } }, trinket = { "gf", { 12, 24, 40, 58, 80 } } },
}
ns.STONE_STAT_FMT = {
    critMultPct = { "치명타 피해 +%s%%", "+%s%% Critical Damage" },
    evaPct = { "회피 +%s%%", "+%s%% Evasion" },
    accPct = { "명중 +%s%%", "+%s%% Accuracy" },
    dr = { "받는 피해 -%s%%", "-%s%% Damage Taken" },
    recovery = { "경직 회복 +%s%%", "+%s%% Stagger Recovery" },
    stagger = { "근접 적중 시 %s%% 확률로 적을 비틀거리게 함", "%s%% chance for melee hits to stagger" },
    sunder = { "적중 시 %s%% 확률로 분쇄 (남은 생명력의 일부를 깎음)", "%s%% chance on hit to sunder (strips part of remaining life)" },
    pen = { "적의 원소 저항 %s%% 무시", "Ignores %s%% of Enemy Elemental Resistance" },
    maxRes = { "최대 저항 +%s%%", "+%s%% to Maximum Resistances" },
    xpPct = { "획득 경험치 +%s%%", "+%s%% Experience Gained" },
    cdr = { "재사용 대기시간 -%s%%", "-%s%% Cooldowns" },
    potionPct = { "물약 효과 +%s%%", "+%s%% Potion Effect" },
    boltOnHit = { "적중 시 %s%% 확률로 낙뢰", "%s%% chance on hit to call lightning" },
    minionPct = { "소환수 피해 +%s%%", "+%s%% Minion Damage" },
    minionHaste = { "소환수 공격 속도 +%s%%", "+%s%% Minion Attack Speed" },
    minionCap = { "소환수 한도 +%s", "+%s Maximum Minions" },
    auraPct = { "서약 효과 +%s%%", "+%s%% Oath Effect" },
    tree1 = { "첫째 계열 기술 +%s", "+%s to First-Tree Skills" },
    tree2 = { "둘째 계열 기술 +%s", "+%s to Second-Tree Skills" },
    tree3 = { "셋째 계열 기술 +%s", "+%s to Third-Tree Skills" },
    firePct = { "화염 피해 +%s%%", "+%s%% Fire Damage" },
    coldPct = { "냉기 피해 +%s%%", "+%s%% Cold Damage" },
    lightPct = { "번개 피해 +%s%%", "+%s%% Lightning Damage" },
    poisonPct = { "독 피해 +%s%%", "+%s%% Poison Damage" },
    chillOnHit = { "적중한 적을 %s초 동안 둔화", "Chills enemies hit for %ss" },
    lifeOnHit = { "적중 시 생명력 +%s", "+%s Life per Hit" },
    barrierOnKill = { "처치 시 최대 생명력의 %s%%만큼 보호막", "Kills grant a barrier of %s%% of maximum life" },
    execute = { "생명력 %s%% 이하의 일반 적을 즉시 처치", "Slays common enemies below %s%% life outright" },
    goldOnHit = { "적중 시 %s%% 확률로 금화가 떨어짐", "%s%% chance on hit to shake loose gold" },
    eliteDmg = { "정예와 우두머리에게 주는 피해 +%s%%", "+%s%% Damage to Champions and Bosses" },
    lowLifeDmg = { "생명력이 절반 이하일 때 피해 +%s%%", "+%s%% Damage while at or below Half Life" },
    fullLifeDmg = { "생명력이 가득한 적에게 피해 +%s%%", "+%s%% Damage to Enemies at Full Life" },
    killHaste = { "처치 후 4초간 공격 및 시전 속도 +%s%%", "+%s%% Attack and Cast Speed for 4s after a Kill" },
    stunOnHit = { "적중 시 %s%% 확률로 1초 기절", "%s%% chance on hit to stun for 1s" },
    reflectPct = { "받은 근접 피해의 %s%%를 되돌려 줌", "Returns %s%% of Melee Damage Taken" },
}

-- How many sockets a base can have.
function ns.MaxSockets(baseId)
    local b = ns.BASES[baseId]
    if b.slot == "weapon" then return b.twoHand and 4 or 3 end
    if b.slot == "chest" then return 4 end
    if b.slot == "helm" or b.block then return 3 end
    if b.slot == "amulet" or b.slot == "ring" then return 1 end
    return 2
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
-- the item's level (like legendaries), flat are fixed numbers; better stones make both stronger.
-- slot is the equipment slot; two = true needs a two-handed weapon, shield = true a shield.
---------------------------------------------------------------------------
ns.INSCRIPTION_LEVEL = { [2] = 1, [3] = 12, [4] = 28 }      -- item level needed, by number of stones
ns.WHOLE_STATS = { skills = true, minionCap = true, extraProj = true, tree1 = true, tree2 = true, tree3 = true, chillOnHit = true }
ns.INSCRIPTIONS = {
    -- Weapons, two sockets: the first ones a hero can afford.
    { id = "spark", name = { "불티", "Spark" }, slot = "weapon", seq = { "ember", "ember" },
      stats = { dmgPct = 1.0, addFire = 1.4 } },
    { id = "thinice", name = { "살얼음", "Thin Ice" }, slot = "weapon", seq = { "frost", "storm" },
      stats = { dmgPct = 0.9 }, flat = { crit = 4, haste = 5 } },
    { id = "awl", name = { "송곳", "The Awl" }, slot = "weapon", seq = { "iron", "shade" },
      stats = { dmgPct = 1.0 }, flat = { sunder = 6, critMultPct = 15 } },
    { id = "leechbite", name = { "거머리 이빨", "Leechbite" }, slot = "weapon", seq = { "blood", "venom" },
      stats = { dmgPct = 0.9, addPoison = 1.4 }, flat = { leech = 3 } },
    -- Weapons, three sockets.
    { id = "daybreak", name = { "여명", "Daybreak" }, slot = "weapon", seq = { "ember", "storm", "ember" },
      stats = { dmgPct = 1.5, addFire = 2.0 }, flat = { haste = 10 } },
    { id = "hoarfrost", name = { "서릿발", "Hoarfrost" }, slot = "weapon", seq = { "frost", "frost", "shade" },
      stats = { dmgPct = 1.3, addCold = 2.0 }, flat = { crit = 6, chillOnHit = 1 } },
    { id = "stormeye", name = { "폭풍의 눈", "Stormeye" }, slot = "weapon", seq = { "storm", "shade", "storm" },
      stats = { dmgPct = 1.3, addLight = 2.2 }, flat = { haste = 12 } },
    { id = "thirst", name = { "갈증", "Thirst" }, slot = "weapon", seq = { "blood", "shade", "blood" },
      stats = { dmgPct = 1.4, lifeOnKill = 2.0 }, flat = { leech = 4 } },
    { id = "pestilence", name = { "역병", "Pestilence" }, slot = "weapon", seq = { "venom", "shade", "venom" },
      stats = { dmgPct = 1.3, addPoison = 2.4 }, flat = { elemPct = 20 } },
    { id = "breaker", name = { "파쇄", "The Breaker" }, slot = "weapon", seq = { "iron", "ember", "iron" },
      stats = { dmgPct = 1.5 }, flat = { sunder = 12, stagger = 25 } },
    { id = "lodestar", name = { "길잡이 별", "Lodestar" }, slot = "weapon", seq = { "dawn", "storm", "dawn" },
      stats = { dmgPct = 1.2, acc = 2.0 }, flat = { crit = 8, xpPct = 5 } },
    { id = "vow", name = { "서약", "The Vow" }, slot = "weapon", seq = { "dawn", "blood", "ember" },
      stats = { dmgPct = 1.4 }, flat = { skills = 1, auraPct = 20, lifePct = 8 } },
    { id = "sovereign", name = { "군주", "Sovereign" }, slot = "weapon", seq = { "shade", "blood", "venom" },
      stats = { dmgPct = 1.2, mana = 1.5 }, flat = { minionPct = 30, minionCap = 1 } },
    { id = "echo", name = { "메아리", "Echo" }, slot = "weapon", seq = { "storm", "storm", "frost" },
      stats = { dmgPct = 1.2 }, flat = { cdr = 15, haste = 8, manaOnKill = 4 } },
    -- Two-handed weapons, four sockets.
    { id = "landslide", name = { "산사태", "Landslide" }, slot = "weapon", two = true, seq = { "iron", "ember", "ember", "iron" },
      stats = { dmgPct = 1.9, might = 1.6 }, flat = { sunder = 15, stagger = 30 } },
    { id = "winterking", name = { "겨울왕", "Winterking" }, slot = "weapon", two = true, seq = { "frost", "shade", "frost", "storm" },
      stats = { dmgPct = 1.7, addCold = 2.6 }, flat = { crit = 10, pen = 10 } },
    { id = "thunderfield", name = { "천둥벌", "Thunderfield" }, slot = "weapon", two = true, seq = { "storm", "dawn", "storm", "shade" },
      stats = { dmgPct = 1.7, addLight = 2.8 }, flat = { boltOnHit = 20, haste = 10 } },
    { id = "ashfall", name = { "잿더미", "Ashfall" }, slot = "weapon", two = true, seq = { "ember", "venom", "ember", "shade" },
      stats = { dmgPct = 1.7, addFire = 2.6 }, flat = { explodeOnKill = 15, pen = 10 } },
    { id = "stargate", name = { "별의 문", "Stargate" }, slot = "weapon", two = true, seq = { "dawn", "shade", "storm", "dawn" },
      stats = { dmgPct = 1.6, mana = 2.2 }, flat = { skills = 2, cdr = 10 } },
    -- Body armor, three sockets.
    { id = "citadel", name = { "성채", "Citadel" }, slot = "chest", seq = { "frost", "blood", "frost" },
      stats = { armorPct = 1.8, life = 2.2 }, flat = { resAll = 12 } },
    { id = "deathless", name = { "불사", "Deathless" }, slot = "chest", seq = { "blood", "blood", "ember" },
      stats = { life = 2.6, lifeRegen = 2.0 }, flat = { dr = 6 } },
    { id = "shadowgait", name = { "그림자 걸음", "Shadowgait" }, slot = "chest", seq = { "shade", "storm", "shade" },
      stats = { eva = 2.0, life = 1.2 }, flat = { moveSpeed = 12, mf = 30 } },
    -- Body armor, four sockets.
    { id = "ironhold", name = { "철옹성", "Ironhold" }, slot = "chest", seq = { "iron", "frost", "blood", "iron" },
      stats = { armorPct = 2.4, life = 2.4 }, flat = { dr = 8, recovery = 40 } },
    { id = "ashwing", name = { "잿불새", "Ashwing" }, slot = "chest", seq = { "ember", "blood", "ember", "dawn" },
      stats = { life = 2.4, lifeRegen = 2.2 }, flat = { lifePct = 10, resFire = 30 } },
    { id = "prism", name = { "오색", "The Prism" }, slot = "chest", seq = { "ember", "frost", "storm", "venom" },
      stats = { life = 1.8 }, flat = { resAll = 28, maxRes = 5 } },
    { id = "nightmist", name = { "밤안개", "Nightmist" }, slot = "chest", seq = { "shade", "storm", "shade", "venom" },
      stats = { eva = 2.6, life = 1.6 }, flat = { evaPct = 25, moveSpeed = 12, mf = 35 } },
    { id = "canticle", name = { "성가", "Canticle" }, slot = "chest", seq = { "dawn", "blood", "dawn", "frost" },
      stats = { mana = 2.2, life = 2.0 }, flat = { skills = 1, manaRegenPct = 40 } },
    { id = "packlord", name = { "무리의 왕", "Packlord" }, slot = "chest", seq = { "venom", "blood", "shade", "dawn" },
      stats = { life = 2.2 }, flat = { minionPct = 40, minionCap = 1, minionHaste = 15 } },
    -- Helms.
    { id = "insight", name = { "통찰", "Insight" }, slot = "helm", seq = { "storm", "frost" },
      stats = { mana = 2.0, manaRegen = 2.0 }, flat = { skills = 1 } },
    { id = "nightwatch", name = { "야경", "Nightwatch" }, slot = "helm", seq = { "shade", "dawn" },
      stats = { eva = 1.6 }, flat = { crit = 4, mf = 15 } },
    { id = "clearsight", name = { "혜안", "Clearsight" }, slot = "helm", seq = { "dawn", "frost", "dawn" },
      stats = { mana = 2.0, acc = 2.0 }, flat = { skills = 1, xpPct = 6 } },
    { id = "ironface", name = { "철면", "Ironface" }, slot = "helm", seq = { "iron", "blood", "frost" },
      stats = { armorPct = 1.8, life = 1.8 }, flat = { recovery = 30, dr = 4 } },
    { id = "bloodcrown", name = { "핏빛 왕관", "Bloodcrown" }, slot = "helm", seq = { "blood", "ember", "blood" },
      stats = { life = 2.0 }, flat = { lifePct = 8, leech = 2, dmgPct = 20 } },
    { id = "serpenteye", name = { "뱀눈", "Serpent's Eye" }, slot = "helm", seq = { "venom", "shade", "venom" },
      stats = { resPoison = 2.0, mana = 1.4 }, flat = { elemPct = 18, pen = 8 } },
    { id = "seeker", name = { "보물 사냥꾼", "Treasure Seeker" }, slot = "helm", seq = { "shade", "iron", "dawn" },
      stats = { life = 1.4 }, flat = { mf = 45, gf = 80 } },
    -- Shields (three sockets) and other things held in the off hand (two).
    { id = "rampart", name = { "방벽", "Rampart" }, slot = "offhand", seq = { "frost", "ember" },
      stats = { armorPct = 1.6, life = 1.4 }, flat = { resAll = 10 } },
    { id = "quickdraw", name = { "속사", "Quickdraw" }, slot = "offhand", seq = { "storm", "shade" },
      stats = { agility = 1.5 }, flat = { haste = 12, crit = 5 } },
    { id = "arcanum", name = { "비전", "Arcanum" }, slot = "offhand", seq = { "dawn", "storm" },
      stats = { mana = 1.8, manaRegen = 1.8 }, flat = { elemPct = 15, cdr = 8 } },
    { id = "floodgate", name = { "수문", "Floodgate" }, slot = "offhand", shield = true, seq = { "frost", "iron", "frost" },
      stats = { armorPct = 2.2, block = 1.4 }, flat = { resAll = 15, dr = 4 } },
    { id = "thornwall", name = { "가시벽", "Thornwall" }, slot = "offhand", shield = true, seq = { "iron", "venom", "ember" },
      stats = { thorns = 3.0, armorPct = 1.8, life = 1.6 }, flat = { block = 8, reflectPct = 15 } },
    { id = "reliquary", name = { "성유물", "Reliquary" }, slot = "offhand", shield = true, seq = { "dawn", "blood", "dawn" },
      stats = { life = 2.0 }, flat = { skills = 1, resAll = 12, maxRes = 3 } },
    -- Gloves, boots and belts, two sockets.
    { id = "hardknock", name = { "강타", "Hardknock" }, slot = "gloves", seq = { "iron", "ember" },
      stats = { flatDmg = 1.8 }, flat = { stagger = 20, haste = 6 } },
    { id = "bladewind", name = { "칼바람", "Bladewind" }, slot = "gloves", seq = { "storm", "shade" },
      stats = { acc = 1.5 }, flat = { haste = 10, crit = 5 } },
    { id = "pilgrim", name = { "순례", "Pilgrim" }, slot = "boots", seq = { "dawn", "storm" },
      stats = { moveSpeed = 1.4 }, flat = { xpPct = 5, mf = 20 } },
    { id = "marshstep", name = { "늪걸음", "Marshstep" }, slot = "boots", seq = { "venom", "frost" },
      stats = { moveSpeed = 1.2 }, flat = { resPoison = 30, resCold = 30, recovery = 30 } },
    { id = "larder", name = { "곳간", "The Larder" }, slot = "belt", seq = { "blood", "ember" },
      stats = { life = 2.0, lifeRegen = 2.0 }, flat = { potionPct = 40 } },
    { id = "ironlink", name = { "쇠고리", "Ironlink" }, slot = "belt", seq = { "iron", "blood" },
      stats = { life = 1.6, armorPct = 1.6 }, flat = { dr = 3, recovery = 20 } },
}

---------------------------------------------------------------------------
-- The crucible: a portable melting pot. Put in up to three items and up to three stones and it
-- works whichever of these changes fits what is inside. need() returns true when it fits.
-- (What each one does is in Game.lua, G:Combine.)
---------------------------------------------------------------------------
ns.CRUCIBLE_ITEMS, ns.CRUCIBLE_STONES = 3, 3
ns.REFORGE_COST = { [2] = { 1, 1 }, [3] = { 2, 2 }, [4] = { 3, 3 } }      -- rarity -> { stones, lowest rank }
ns.RECIPES = {
    { id = "brew", name = { "물약 조합", "Brew" },
      desc = { "조각 1개 + 생명 물약 3개 + 마나 물약 3개 → 활력 물약 1개. 같은 종류 조각 2개 + 활력 물약 3개 → 대량의 활력 물약 1개",
               "One chip + three life and three mana potions → a rejuvenation potion. Two chips of a kind + three rejuvenations → a full rejuvenation" } },
    { id = "embed", name = { "주얼 끼우기", "Set a Jewel" },
      desc = { "주얼 + 빈 소켓이 있는 장비 → 주얼이 소켓에 끼워짐 (소거로 비우면 사라짐)", "A jewel + an item with a free socket → the jewel is set into it (scouring destroys it)" } },
    { id = "fuse", name = { "응축", "Fuse" },
      desc = { "같은 종류·등급의 각인석 3개 → 다음 등급 1개", "Three stones of one kind and rank → one of the next rank" } },
    { id = "split", name = { "쪼개기", "Split" },
      desc = { "결정 이상의 각인석 1개 → 한 등급 아래 2개", "One stone of crystal rank or better → two of the rank below" } },
    { id = "shift", name = { "전환", "Shift" },
      desc = { "같은 등급의 서로 다른 각인석 3개 → 그 등급의 다른 종류 2개", "Three different stones of one rank → two of another kind, same rank" } },
    { id = "salvage", name = { "분해", "Salvage" },
      desc = { "희귀 이상 장비 1개 → 각인석 (희귀: 조각, 제작: 결정, 고유·세트: 정수)", "One rare or better item → a stone (rare: chip, crafted: crystal, unique or set: essence)" } },
    { id = "pierce", name = { "천공", "Pierce" },
      desc = { "일반 장비 + 철석 결정 이상 1개 → 소켓을 최대로. 마법 이상 장비 + 철석 정수 이상 3개 → 소켓 1개 추가 (2개까지)",
               "Normal item + one Ironstone crystal or better → the most sockets it can have. Magic or better item + three Ironstone essences → one more socket (up to two)" } },
    { id = "scour", name = { "소거", "Scour" },
      desc = { "각인석이 박힌 장비 + 그림자석 1개 → 소켓을 모두 비움 (박힌 각인석은 사라짐)", "Item with stones set + one Shadestone → empties every socket (the stones are lost)" } },
    { id = "reforge", name = { "재련", "Reforge" },
      desc = { "마법 장비 + 조각 1개 / 희귀 + 결정 2개 / 제작 + 정수 3개 → 옵션을 새로 굴림. 첫 각인석의 종류에 따른 옵션 하나가 반드시 붙음",
               "Magic item + one chip / rare + two crystals / crafted + three essences → rolls its affixes anew. The first stone's kind guarantees one affix" } },
    { id = "forge", name = { "벼림", "Forge" },
      desc = { "소켓 없는 일반·마법 장비 + 같은 종류·등급의 각인석 3개 → 제작 장비: 그 종류의 옵션 둘과 무작위 옵션 하나에서 셋 (정수 이상이면 하나 더)",
               "Normal or magic item without sockets + three stones of one kind and rank → a crafted item: two affixes of that kind and one to three more (one more with essences or better)" } },
    { id = "temper", name = { "담금질", "Temper" },
      desc = { "고유·세트 장비 + 서로 다른 정수 이상 2개 → 아이템 레벨 +5 (영웅 레벨까지)", "Unique or set item + two different essences → item level +5 (up to your level)" } },
    { id = "meld", name = { "용융", "Meld" },
      desc = { "같은 등급의 장비 3개 → 첫 장비와 같은 종류의 새 장비 1개 (가장 높은 아이템 레벨). 고유·세트 3개는 다른 고유·세트 1개",
               "Three items of one rarity → one new item of the first one's type at the highest item level. Three uniques or set pieces make another of either" } },
    { id = "oblivion", name = { "망각의 문", "Gate of Oblivion" },
      desc = { "빛 잃은 열쇠 + 여명석 정수 이상 1개 → 망각의 들판이 열림 (열쇠는 사라짐)",
               "The Lightless Key + one Dawnstone essence or better → the Field of Oblivion opens (the key is spent)" } },
}
ns.RECIPE_BY_ID = {}
for _, r in ipairs(ns.RECIPES) do ns.RECIPE_BY_ID[r.id] = r end
ns.RECIPE_BY_ID.brewFull = ns.RECIPE_BY_ID.brew          -- one entry describes both brews

-- Affixes a stone's kind can guarantee when something is reforged or forged with it.
ns.STONE_THEME = {
    ember = { "dmgPct", "addFire", "resFire", "life", "might" },
    frost = { "addCold", "resCold", "armorPct", "crit", "spirit", "freeze" },
    storm = { "addLight", "resLight", "haste", "moveSpeed", "agility" },
    blood = { "leech", "life", "lifeRegen", "lifeOnKill", "vigor" },
    shade = { "crit", "eva", "mf", "acc", "agility" },
    venom = { "addPoison", "resPoison", "thorns", "lifeRegen", "manaRegen" },
    dawn  = { "resAll", "mana", "acc", "skills", "spirit", "manaLeech" },
    iron  = { "flatDmg", "armorPct", "block", "gf", "might" },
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
-- Hirelings, as Diablo II's mercenaries: one fights at the hero's side for good (until another is
-- hired). It has levels of its own (it learns from the hero's kills, never past the hero), wears a
-- weapon of its kind, a helm and armor of its own, and loses life to the blows that reach it; when
-- it falls, the merchant brings it back for gold. power multiplies its weapon's damage (without a
-- weapon it fights with a level's worth of bare skill); life multiplies the life of its level; res
-- is its own resistance to every element; icon is its picture on the bar.
---------------------------------------------------------------------------
ns.HIRELINGS = {
    { id = "archer", name = { "궁수", "Archer" },
      desc = { "멀리서 활을 쏩니다. 네 번째 화살마다 불화살, 12레벨부터 여섯 번째마다 세 갈래 화살.",
               "Shoots from afar: every fourth arrow burns; from level 12 every sixth splits in three." },
      sprite = "hero_stalker", tint = { 0.95, 0.85, 0.7 }, scale = 0.95, ranged = true, reach = 7.5, rate = 0.9, power = 1.0,
      fx = "arrow", element = "phys", speed = 5.6, life = 0.9, res = 10, weapons = { bow = true }, icon = "class_stalker" },
    { id = "guard", name = { "방패병", "Shieldbearer" },
      desc = { "앞에 서서 적을 붙잡고 주변까지 벱니다. 네 번째 일격마다 강타로 기절시킵니다. 힘의 오라: 영웅의 피해 증가.",
               "Stands in front, holds foes and cuts those beside them; every fourth blow bashes and stuns. Aura of Might: the hero deals more damage." },
      aura = { name = { "힘의 오라", "Aura of Might" }, stats = function(L) return { dmgPct = min(75, 15 + floor(L * 0.6)) } end },
      sprite = "hero_vanguard", tint = { 0.85, 0.9, 1 }, scale = 0.95, reach = 1.7, rate = 1.0, power = 1.1, splash = 1.4,
      element = "phys", speed = 5.6, life = 1.35, res = 25, weapons = { sword = true, axe2h = true, mace = true }, icon = "class_vanguard" },
    { id = "mystic", name = { "서리 술사", "Frost Mystic" },
      desc = { "냉기 화살로 적을 느리게 하고, 적이 몰려오면 서리 고리를 터뜨립니다. 명상의 오라: 영웅의 마나 재생 증가.",
               "Slows foes with bolts of frost and bursts a ring of frost when they crowd in. Aura of Meditation: the hero's mana returns faster." },
      aura = { name = { "명상의 오라", "Aura of Meditation" }, stats = function(L) return { manaRegenPct = min(150, 25 + floor(L * 1.5)) } end },
      sprite = "hero_ember", tint = { 0.8, 0.9, 1 }, scale = 0.95, ranged = true, reach = 7.5, rate = 1.2, power = 0.9,
      fx = "ice", element = "cold", chill = 1.5, speed = 5.4, life = 0.8, res = 15, weapons = { staff = true, wand = true }, icon = "class_ember" },
}
ns.MERC_SLOTS = { "weapon", "helm", "chest" }
ns.HIRE_BY_ID = {}
for _, h in ipairs(ns.HIRELINGS) do
    h.kind = "minion"
    h.mult = function() return h.power end
    ns.HIRE_BY_ID[h.id] = h
end
