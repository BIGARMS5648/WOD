-- Ashen Abyss: static game data (classes, skills, monsters, items, acts, quests).
local ADDON, ns = ...
local floor, min, max = math.floor, math.min, math.max

ns.MAX_LEVEL = 60
ns.INV_SIZE = 40
ns.MAX_POTIONS = 20

-- Difficulty tiers: monster level offset, resistance penalty, stat multipliers.
ns.DIFFICULTIES = {
    { name = { "보통", "Normal" },  lvl = 0,  res = 0,   hp = 1.0,  dmg = 1.0,  xp = 1.0 },
    { name = { "숙련", "Veteran" }, lvl = 26, res = -25, hp = 1.3,  dmg = 1.15, xp = 1.15 },
    { name = { "고난", "Torment" }, lvl = 44, res = -50, hp = 1.7,  dmg = 1.3,  xp = 1.3 },
}

-- Item quality tiers (index 0..5).
ns.RARITY = {
    [0] = { name = { "조잡한", "Crude" },     hex = "9d9d9d", color = { 0.62, 0.62, 0.62 }, value = 0.5 },
    [1] = { name = { "일반", "Common" },      hex = "ffffff", color = { 1, 1, 1 },          value = 1 },
    [2] = { name = { "고급", "Uncommon" },    hex = "1eff00", color = { 0.12, 1, 0 },       value = 2.2 },
    [3] = { name = { "희귀", "Rare" },        hex = "3d9bff", color = { 0.24, 0.61, 1 },    value = 4.5 },
    [4] = { name = { "영웅", "Epic" },        hex = "b455ff", color = { 0.71, 0.33, 1 },    value = 9 },
    [5] = { name = { "전설", "Legendary" },   hex = "ff8000", color = { 1, 0.5, 0 },        value = 25 },
}

ns.STAT_KEYS = { "might", "agility", "vigor", "spirit" }
ns.STAT_NAMES = {
    might   = { "힘", "Might" },
    agility = { "민첩", "Agility" },
    vigor   = { "활력", "Vigor" },
    spirit  = { "정신", "Spirit" },
}
ns.ELEMENTS = { "phys", "fire", "cold", "light", "poison" }
ns.ELEMENT_NAMES = {
    phys = { "물리", "Physical" }, fire = { "화염", "Fire" }, cold = { "냉기", "Cold" },
    light = { "번개", "Lightning" }, poison = { "독", "Poison" },
}
ns.ELEMENT_COLORS = {
    phys = { 1, 1, 1 }, fire = { 1, 0.55, 0.15 }, cold = { 0.45, 0.8, 1 },
    light = { 1, 0.95, 0.4 }, poison = { 0.45, 0.95, 0.3 },
}

---------------------------------------------------------------------------
-- Classes
---------------------------------------------------------------------------
ns.CLASS_ORDER = { "vanguard", "ember", "stalker" }
ns.CLASSES = {
    vanguard = {
        name = { "선봉대", "Vanguard" },
        desc = { "방패와 강철로 전열을 지키는 근접 전사. 단단하고 꾸준합니다.",
                 "A frontline fighter of shield and steel. Sturdy and relentless." },
        icon = "Ability_Warrior_DefensiveStance", sprite = "hero_vanguard",
        base = { might = 22, agility = 14, vigor = 22, spirit = 8 },
        baseLife = 70, lifePerLevel = 18, lifePerVigor = 4,
        baseMana = 24, manaPerLevel = 1.5, manaPerSpirit = 1.5,
        dmgStat = "might", wtype = "melee", basic = "basic_melee",
        skills = { "v_strike", "v_whirl", "v_charge", "v_roar", "v_slam", "v_hide" },
        statPlan = { might = 2, vigor = 2, agility = 1 },
        skillPlan = { v_strike = 3, v_whirl = 3, v_hide = 2, v_slam = 2, v_roar = 1, v_charge = 1 },
        startWeapon = "sword", startOff = "shield",
    },
    ember = {
        name = { "잉걸술사", "Emberweaver" },
        desc = { "꺼져 가는 불씨를 엮어 원소를 다루는 술사. 강력하지만 연약합니다.",
                 "A caster who weaves dying embers into raw elements. Mighty but frail." },
        icon = "Spell_Fire_FlameBolt", sprite = "hero_ember",
        base = { might = 8, agility = 12, vigor = 16, spirit = 28 },
        baseLife = 50, lifePerLevel = 12, lifePerVigor = 3,
        baseMana = 50, manaPerLevel = 4, manaPerSpirit = 2.5,
        dmgStat = "spirit", wtype = "magic", basic = "basic_magic",
        skills = { "e_bolt", "e_ring", "e_arc", "e_step", "e_star", "e_attune" },
        statPlan = { spirit = 3, vigor = 2 },
        skillPlan = { e_bolt = 3, e_arc = 3, e_star = 3, e_attune = 2, e_ring = 1, e_step = 0.3 },
        startWeapon = "wand", startOff = "tome",
    },
    stalker = {
        name = { "추적자", "Stalker" },
        desc = { "활과 덫으로 먼 거리에서 적을 쓰러뜨리는 사냥꾼. 빠르고 치명적입니다.",
                 "A hunter who fells foes from afar with bow and snare. Swift and deadly." },
        icon = "Ability_Marksmanship", sprite = "hero_stalker",
        base = { might = 12, agility = 26, vigor = 18, spirit = 10 },
        baseLife = 56, lifePerLevel = 14, lifePerVigor = 3.5,
        baseMana = 30, manaPerLevel = 2, manaPerSpirit = 1.8,
        dmgStat = "agility", wtype = "ranged", basic = "basic_ranged",
        skills = { "s_shot", "s_fan", "s_venom", "s_snare", "s_veil", "s_keen" },
        statPlan = { agility = 3, vigor = 2 },
        skillPlan = { s_shot = 3, s_fan = 3, s_keen = 2, s_venom = 1.5, s_veil = 1, s_snare = 1 },
        startWeapon = "bow", startOff = "quiver",
    },
}

---------------------------------------------------------------------------
-- Skills. mult(r) = weapon damage multiplier at rank r.
---------------------------------------------------------------------------
local function lin(a, b) return function(r) return a + b * r end end

ns.SKILLS = {
    basic_melee = { name = { "기본 공격", "Attack" }, icon = "Ability_MeleeDamage", kind = "melee", req = 1, basic = true,
        mana = lin(0, 0), mult = lin(1, 0), element = "phys", reach = 1.7, arc = 0,
        desc = { "무기로 대상을 공격합니다.", "Strike the target with your weapon." } },
    basic_ranged = { name = { "기본 사격", "Shoot" }, icon = "Ability_Marksmanship", kind = "proj", req = 1, basic = true,
        mana = lin(0, 0), mult = lin(0.9, 0), element = "phys", speed = 16, range = 9.5, fx = "arrow",
        desc = { "화살을 한 발 쏩니다.", "Loose a single arrow." } },
    basic_magic = { name = { "불티", "Spark" }, icon = "Spell_Fire_FireBolt", kind = "proj", req = 1, basic = true,
        mana = lin(0, 0), mult = lin(0.85, 0), element = "fire", speed = 13, range = 9.5, fx = "spark",
        desc = { "작은 불티를 던집니다.", "Flick a small spark." } },

    -- Vanguard -------------------------------------------------------------
    v_strike = { class = "vanguard", name = { "가르기", "Rending Blow" }, icon = "Ability_Warrior_Cleave",
        kind = "melee", req = 1, mana = lin(2, 0), mult = lin(1.25, 0.10), element = "phys", reach = 1.9, arc = 0.6,
        desc = { "대상을 강하게 베고, 근처의 다른 적에게도 60%의 피해를 줍니다.",
                 "A heavy cut that also deals 60% damage to other foes nearby." } },
    v_whirl = { class = "vanguard", name = { "칼날 회오리", "Blade Cyclone" }, icon = "Ability_Whirlwind",
        kind = "spin", req = 6, mana = lin(6, 0.25), mult = lin(0.85, 0.07), element = "phys", radius = 2.5,
        desc = { "제자리에서 회전하며 주위의 모든 적을 벱니다.", "Spin in place, cutting every enemy around you." } },
    v_charge = { class = "vanguard", name = { "돌파", "Breach" }, icon = "Ability_Warrior_Charge",
        kind = "charge", req = 12, mana = lin(8, 0), cd = 6, range = 8, mult = lin(1.5, 0.12), element = "phys",
        radius = 1.7, stun = 1.0,
        desc = { "대상에게 돌진해 주변 적에게 피해를 주고 기절시킵니다.",
                 "Rush to the target, damaging and stunning enemies around it." } },
    v_roar = { class = "vanguard", name = { "결의의 함성", "Rallying Roar" }, icon = "Ability_Warrior_BattleShout",
        kind = "buff", req = 6, mana = lin(10, 0), cd = 18, dur = 20,
        buff = function(r) return { dmgPct = 12 + 3 * r, armorPct = 20 + 4 * r } end,
        desc = { "20초 동안 피해와 방어도가 증가합니다.", "Raises your damage and armor for 20 seconds." } },
    v_slam = { class = "vanguard", name = { "대지 분쇄", "Earthsplitter" }, icon = "Ability_ThunderClap",
        kind = "slam", req = 18, mana = lin(12, 0.4), cd = 7, radius = 3.3, mult = lin(1.5, 0.13), element = "phys",
        stun = 1.2,
        desc = { "땅을 내리쳐 넓은 범위의 적에게 피해를 주고 기절시킵니다.",
                 "Smash the ground, damaging and stunning enemies in a wide area." } },
    v_hide = { class = "vanguard", name = { "무쇠 가죽", "Iron Hide" }, icon = "Ability_Warrior_ShieldWall",
        kind = "passive", req = 1,
        passive = function(r) return { armorPct = 8 * r, lifePct = 2 * r, block = 0.5 * r } end,
        desc = { "방어도, 최대 생명력, 방어 확률이 영구히 증가합니다.",
                 "Permanently raises armor, maximum life and block chance." } },

    -- Emberweaver ----------------------------------------------------------
    e_bolt = { class = "ember", name = { "잉걸 화살", "Ember Bolt" }, icon = "Spell_Fire_FlameBolt",
        kind = "proj", req = 1, mana = lin(3, 0.2), mult = lin(1.2, 0.09), element = "fire", speed = 13, range = 10,
        splash = 1.3, fx = "firebolt",
        desc = { "터지며 주변에 피해를 주는 불덩이를 쏩니다.", "Hurl a bolt of fire that bursts on impact." } },
    e_ring = { class = "ember", name = { "서리 고리", "Rime Ring" }, icon = "Spell_Frost_FrostNova",
        kind = "nova", req = 6, mana = lin(8, 0.3), cd = 2.5, radius = 3.7, mult = lin(0.9, 0.08), element = "cold",
        chill = 3,
        desc = { "냉기의 고리를 터뜨려 주위의 적을 얼리고 느리게 합니다.",
                 "Release a ring of frost that damages and chills nearby enemies." } },
    e_arc = { class = "ember", name = { "연쇄 섬광", "Arc Lash" }, icon = "Spell_Nature_ChainLightning",
        kind = "chain", req = 12, mana = lin(7, 0.3), mult = lin(0.9, 0.07), element = "light", range = 9,
        jumps = function(r) return 3 + floor(r / 4) end,
        desc = { "적에서 적으로 튀는 번개를 내쏩니다.", "Lightning that leaps from enemy to enemy." } },
    e_step = { class = "ember", name = { "불티 도약", "Cinder Step" }, icon = "Spell_Arcane_Blink",
        kind = "blink", req = 12, maxRank = 10, mana = lin(10, 0), range = 8,
        cd = function(r) return max(2, 6 - 0.4 * r) end,
        desc = { "지정한 위치로 순식간에 이동합니다.", "Instantly move to the chosen spot." } },
    e_star = { class = "ember", name = { "별똥별", "Falling Star" }, icon = "Spell_Fire_MeteorStorm",
        kind = "meteor", req = 18, mana = lin(16, 0.5), cd = 3.5, range = 10, radius = 2.7, delay = 0.7,
        mult = lin(2.2, 0.18), element = "fire",
        desc = { "하늘에서 불타는 별을 떨어뜨려 큰 범위 피해를 줍니다.",
                 "Call down a burning star that devastates an area." } },
    e_attune = { class = "ember", name = { "잉걸 조율", "Ember Attunement" }, icon = "Spell_Fire_FireArmor",
        kind = "passive", req = 1,
        passive = function(r) return { elemPct = 4 * r, manaRegenPct = 6 * r, manaPct = 2 * r } end,
        desc = { "원소 피해, 마나 재생, 최대 마나가 영구히 증가합니다.",
                 "Permanently raises elemental damage, mana regeneration and maximum mana." } },

    -- Stalker --------------------------------------------------------------
    s_shot = { class = "stalker", name = { "속사", "Quick Shot" }, icon = "Ability_Hunter_Quickshot",
        kind = "proj", req = 1, mana = lin(1.5, 0), mult = lin(1.2, 0.10), element = "phys", speed = 17, range = 10,
        fx = "arrow",
        desc = { "빠르고 정확한 화살을 쏩니다.", "A fast, accurate arrow." } },
    s_fan = { class = "stalker", name = { "부채 사격", "Fan Volley" }, icon = "Ability_UpgradeMoonGlaive",
        kind = "proj", req = 6, mana = lin(6, 0.25), mult = lin(0.7, 0.055), element = "phys", speed = 16, range = 9,
        count = function(r) return min(9, 3 + floor(r / 3)) end, spread = 0.16, fx = "arrow",
        desc = { "여러 발의 화살을 부채꼴로 쏩니다.", "Loose a fan of arrows." } },
    s_venom = { class = "stalker", name = { "맹독 화살", "Venom Dart" }, icon = "Ability_Poisons",
        kind = "proj", req = 12, mana = lin(5, 0.2), mult = lin(0.6, 0.04), element = "phys", speed = 16, range = 10,
        poison = lin(2.2, 0.22), fx = "venom",
        desc = { "맞은 적을 4초 동안 중독시키는 화살을 쏩니다.", "An arrow that poisons its target for 4 seconds." } },
    s_snare = { class = "stalker", name = { "가시 덫", "Thornsnare" }, icon = "Ability_Ensnare",
        kind = "zone", req = 12, mana = lin(9, 0), cd = 8, range = 8, radius = 2.7, dur = 5, slow = 0.5,
        mult = lin(0.35, 0.03), element = "phys",
        desc = { "가시 지대를 깔아 안의 적을 느리게 하고 지속 피해를 줍니다.",
                 "Lay a patch of thorns that slows and wounds enemies inside." } },
    s_veil = { class = "stalker", name = { "황혼의 장막", "Dusk Veil" }, icon = "Ability_Vanish",
        kind = "buff", req = 18, mana = lin(10, 0), cd = 20, dur = 10,
        buff = function(r) return { evaPct = 30 + 4 * r, moveSpeed = 20 + r, crit = 5 + r } end,
        desc = { "10초 동안 회피, 이동 속도, 치명타 확률이 증가합니다.",
                 "Raises evasion, movement speed and critical chance for 10 seconds." } },
    s_keen = { class = "stalker", name = { "매의 눈", "Keen Eye" }, icon = "Ability_Hunter_EagleEye",
        kind = "passive", req = 1,
        passive = function(r) return { crit = 0.8 * r, accPct = 4 * r, pierce = 4 * r } end,
        desc = { "치명타 확률, 명중, 관통 확률이 영구히 증가합니다.",
                 "Permanently raises critical chance, accuracy and pierce chance." } },
}
for id, s in pairs(ns.SKILLS) do
    s.id = id
    s.maxRank = s.maxRank or 20
end

---------------------------------------------------------------------------
-- Monsters. hp / dmg / xp are multipliers on the per-level baseline.
---------------------------------------------------------------------------
ns.MONSTERS = {
    -- Act I: the Salt Coast
    drowned  = { name = { "익사한 노예", "Drowned Thrall" }, sprite = "zombie", tint = { 0.6, 0.95, 0.95 }, ai = "melee", hp = 1.0, dmg = 1.0, speed = 3.2, r = 0.38, atk = 1.3, pack = { 3, 5 } },
    crab     = { name = { "소금 집게벌레", "Brine Pincer" }, sprite = "ant", scale = 0.7, tint = { 1, 0.78, 0.62 }, ai = "melee", hp = 0.55, dmg = 0.7, speed = 4.4, r = 0.3, atk = 1.0, xp = 0.6, pack = { 5, 8 } },
    reaver   = { name = { "난파선 약탈자", "Wreck Reaver" }, sprite = "goblin", scale = 1.15, ai = "ranged", hp = 0.75, dmg = 0.85, speed = 3.2, r = 0.36, atk = 1.9, range = 7, pack = { 2, 4 } },
    hexer    = { name = { "조수 주술사", "Tide Hexer" }, sprite = "cultist", tint = { 0.55, 0.8, 1 }, ai = "ranged", element = "cold", chill = 1.5, hp = 0.7, dmg = 1.0, speed = 3.0, r = 0.36, atk = 2.4, range = 7.5, pack = { 1, 3 } },
    husk     = { name = { "썩은 점액", "Rot Ooze" }, sprite = "slime", scale = 0.8, tint = { 0.85, 1, 0.6 }, ai = "exploder", element = "poison", hp = 0.8, dmg = 2.2, speed = 3.9, r = 0.42, pack = { 2, 3 } },
    hulk     = { name = { "암초 거수", "Reef Hulk" }, sprite = "bear", scale = 1.05, tint = { 0.55, 0.85, 0.78 }, ai = "melee", hp = 2.6, dmg = 1.7, speed = 2.5, r = 0.56, atk = 1.8, xp = 2.2, pack = { 1, 2 } },
    -- Act II: the Rime Highlands
    wolf     = { name = { "서릿발 벌레", "Rimeling" }, sprite = "ant", scale = 0.72, ai = "melee", hp = 0.6, dmg = 0.8, speed = 4.8, r = 0.32, atk = 1.0, xp = 0.7, pack = { 4, 7 } },
    wight    = { name = { "얼음 망령", "Frost Wight" }, sprite = "skeleton", tint = { 0.65, 0.88, 1 }, ai = "melee", element = "cold", chill = 1.5, hp = 1.1, dmg = 1.0, speed = 3.2, r = 0.38, atk = 1.3, pack = { 3, 5 } },
    hunter   = { name = { "고원 사냥꾼", "Highland Hunter" }, sprite = "orc_archer", ai = "ranged", hp = 0.8, dmg = 0.9, speed = 3.2, r = 0.36, atk = 1.8, range = 8, pack = { 2, 4 } },
    caller   = { name = { "눈보라 부름꾼", "Blizzard Caller" }, sprite = "cultist", tint = { 0.82, 0.92, 1 }, ai = "blaster", element = "cold", chill = 2, hp = 0.75, dmg = 1.3, speed = 3.0, r = 0.36, atk = 3.0, range = 8, pack = { 1, 2 } },
    skitter  = { name = { "수정 거미", "Crystal Skitter" }, sprite = "spider", tint = { 0.6, 0.92, 1 }, ai = "charger", hp = 0.9, dmg = 1.1, speed = 3.8, r = 0.36, atk = 1.2, pack = { 2, 4 } },
    mauler   = { name = { "설원 분쇄자", "Snow Mauler" }, sprite = "bear", scale = 1.1, ai = "melee", hp = 2.8, dmg = 1.8, speed = 2.6, r = 0.56, atk = 1.8, xp = 2.2, pack = { 1, 2 } },
    -- Act III: the Mycelium Deep
    shambler = { name = { "포자 좀비", "Spore Shambler" }, sprite = "zombie", tint = { 0.72, 1, 0.5 }, ai = "melee", element = "poison", hp = 1.2, dmg = 1.0, speed = 3.0, r = 0.38, atk = 1.3, pack = { 3, 6 } },
    grub     = { name = { "균사 벌레", "Myco Grub" }, sprite = "ant", scale = 0.66, tint = { 1, 0.95, 0.55 }, ai = "melee", hp = 0.5, dmg = 0.7, speed = 4.6, r = 0.28, atk = 0.9, xp = 0.5, pack = { 6, 9 } },
    spitter  = { name = { "포자 사수", "Puffcap Spitter" }, sprite = "goblin", scale = 1.15, tint = { 0.92, 0.72, 1 }, ai = "ranged", element = "poison", hp = 0.8, dmg = 0.9, speed = 3.0, r = 0.36, atk = 1.9, range = 7.5, pack = { 2, 4 } },
    priest   = { name = { "균사 사제", "Mycelial Priest" }, sprite = "cultist", tint = { 0.82, 0.62, 0.92 }, ai = "summoner", summon = "grub", element = "poison", hp = 1.0, dmg = 0.8, speed = 2.9, r = 0.38, atk = 2.2, range = 7, xp = 1.6, pack = { 1, 2 } },
    burstcap = { name = { "폭발 포자덩이", "Burst Spore" }, sprite = "slime", scale = 0.75, tint = { 1, 0.62, 0.35 }, ai = "exploder", element = "poison", hp = 0.7, dmg = 2.4, speed = 4.2, r = 0.38, pack = { 2, 4 } },
    behemoth = { name = { "뿌리 거수", "Root Behemoth" }, sprite = "orc_heavy", scale = 1.35, tint = { 0.78, 0.92, 0.6 }, ai = "melee", hp = 3.0, dmg = 1.9, speed = 2.5, r = 0.6, atk = 1.9, xp = 2.4, pack = { 1, 2 } },
    -- Act IV: the Dead Sun
    legion     = { name = { "재의 군단병", "Ashen Legionnaire" }, sprite = "orc_heavy", tint = { 1, 0.62, 0.52 }, ai = "melee", element = "fire", hp = 1.2, dmg = 1.1, speed = 3.4, r = 0.4, atk = 1.3, pack = { 3, 6 } },
    cinderbat  = { name = { "불티 벌레", "Cinder Mite" }, sprite = "ant", scale = 0.7, tint = { 1, 0.55, 0.3 }, ai = "melee", element = "fire", hp = 0.5, dmg = 0.75, speed = 5.0, r = 0.28, atk = 0.9, xp = 0.6, pack = { 5, 8 } },
    voidarcher = { name = { "공허 궁수", "Void Archer" }, sprite = "orc_archer", tint = { 0.78, 0.62, 1 }, ai = "ranged", element = "light", hp = 0.85, dmg = 1.0, speed = 3.2, r = 0.36, atk = 1.7, range = 8.5, pack = { 2, 4 } },
    acolyte    = { name = { "일식 사제", "Eclipse Acolyte" }, sprite = "cultist", tint = { 1, 0.52, 0.45 }, ai = "blaster", element = "fire", hp = 0.8, dmg = 1.4, speed = 3.0, r = 0.36, atk = 2.8, range = 8, pack = { 1, 3 } },
    voidhound  = { name = { "공허 거미", "Void Weaver" }, sprite = "spider", scale = 1.2, tint = { 0.75, 0.55, 1 }, ai = "charger", hp = 1.0, dmg = 1.2, speed = 4.0, r = 0.38, atk = 1.2, pack = { 2, 4 } },
    colossus   = { name = { "흑요석 거상", "Obsidian Colossus" }, sprite = "minotaur", scale = 1.2, tint = { 0.6, 0.55, 0.7 }, ai = "melee", hp = 3.2, dmg = 2.0, speed = 2.4, r = 0.62, atk = 2.0, xp = 2.6, pack = { 1, 2 } },

    -- Act bosses
    brine = { name = { "익사한 선장 브라인", "Captain Brine the Drowned" }, sprite = "skeleton", scale = 1.8, tint = { 0.5, 0.95, 0.9 }, boss = true, ai = "boss", hp = 20, dmg = 1.5, speed = 3.0, r = 0.8, atk = 1.5, xp = 25,
        abilities = {
            { kind = "blast", cd = 6, radius = 2.4, delay = 1.0, mult = 1.5, element = "cold" },
            { kind = "summon", cd = 14, type = "drowned", count = 3, cap = 8 },
        } },
    jorn = { name = { "빙하에 묶인 요른", "Jorn the Glacier-Bound" }, sprite = "minotaur", scale = 1.6, tint = { 0.7, 0.9, 1 }, boss = true, ai = "boss", hp = 24, dmg = 1.6, speed = 2.9, r = 0.85, atk = 1.6, xp = 25, element = "cold", chill = 1.5,
        abilities = {
            { kind = "nova", cd = 8, radius = 3.6, delay = 1.1, mult = 1.1, element = "cold", chill = 2 },
            { kind = "fan", cd = 5, count = 5, spread = 0.26, mult = 0.45, element = "cold" },
        } },
    mykarr = { name = { "균왕 미카르", "Mykarr the Sporelord" }, sprite = "spider", scale = 2.5, tint = { 0.72, 1, 0.45 }, boss = true, ai = "boss", hp = 26, dmg = 1.4, speed = 2.6, r = 0.9, atk = 1.6, xp = 25, element = "poison",
        abilities = {
            { kind = "fan", cd = 3.5, count = 3, spread = 0.24, mult = 0.5, element = "poison" },
            { kind = "summon", cd = 11, type = "burstcap", count = 3, cap = 6 },
            { kind = "blast", cd = 6.5, radius = 2.4, delay = 1.0, mult = 1.4, element = "poison", count = 3 },
        } },
    umbrael = { name = { "일식의 군주 움브라엘", "Umbrael, Lord of the Eclipse" }, sprite = "demon", scale = 1.25, boss = true, ai = "boss", hp = 30, dmg = 1.45, speed = 3.2, r = 0.9, atk = 1.5, xp = 30, element = "fire",
        abilities = {
            { kind = "blink", cd = 8 },
            { kind = "ring", cd = 6, count = 10, mult = 0.45, element = "fire" },
            { kind = "blast", cd = 5.5, radius = 2.3, delay = 1.0, mult = 1.4, element = "light", count = 3 },
            { kind = "summon", cd = 16, type = "voidhound", count = 2, cap = 6 },
        } },
}
for id, m in pairs(ns.MONSTERS) do
    m.id = id
    m.scale = m.scale or 1
    m.xp = m.xp or m.hp
end

-- Elite modifiers.
ns.ELITE_MODS = {
    swift     = { name = { "쾌속", "Swift" } },
    burning   = { name = { "작열", "Burning" } },
    chilling  = { name = { "혹한", "Chilling" } },
    shocking  = { name = { "감전", "Shocking" } },
    thorned   = { name = { "가시", "Thorned" } },
    vampiric  = { name = { "흡혈", "Vampiric" } },
    stoneskin = { name = { "바위피부", "Stoneskin" } },
    frenzied  = { name = { "광란", "Frenzied" } },
}
ns.ELITE_MOD_LIST = { "swift", "burning", "chilling", "shocking", "thorned", "vampiric", "stoneskin", "frenzied" }

---------------------------------------------------------------------------
-- Items
---------------------------------------------------------------------------
ns.EQUIP_SLOTS = { "weapon", "offhand", "helm", "chest", "gloves", "boots", "belt", "amulet", "ring1", "ring2" }
ns.SLOT_NAMES = {
    weapon = { "무기", "Weapon" }, offhand = { "보조", "Off-hand" }, helm = { "머리", "Head" },
    chest = { "몸통", "Chest" }, gloves = { "손", "Hands" }, boots = { "발", "Feet" },
    belt = { "허리", "Waist" }, amulet = { "목", "Neck" }, ring1 = { "반지", "Ring" }, ring2 = { "반지", "Ring" },
    ring = { "반지", "Ring" },
}

ns.BASES = {
    sword  = { slot = "weapon", name = { "검", "Sword" }, icon = "INV_Sword_04", dmg = 1.0, speed = 0.9, class = "vanguard", wtype = "melee" },
    axe2h  = { slot = "weapon", name = { "대도끼", "Greataxe" }, icon = "INV_Axe_09", dmg = 1.6, speed = 1.2, twoHand = true, class = "vanguard", wtype = "melee" },
    bow    = { slot = "weapon", name = { "활", "Bow" }, icon = "INV_Weapon_Bow_07", dmg = 1.0, speed = 0.95, class = "stalker", wtype = "ranged" },
    staff  = { slot = "weapon", name = { "지팡이", "Staff" }, icon = "INV_Staff_08", dmg = 1.55, speed = 1.15, twoHand = true, class = "ember", wtype = "magic" },
    wand   = { slot = "weapon", name = { "마법봉", "Wand" }, icon = "INV_Wand_01", dmg = 1.0, speed = 0.9, class = "ember", wtype = "magic" },
    shield = { slot = "offhand", name = { "방패", "Shield" }, icon = "INV_Shield_04", armor = 0.9, block = 15, class = "vanguard" },
    tome   = { slot = "offhand", name = { "마법서", "Tome" }, icon = "INV_Misc_Book_09", class = "ember", implicit = { "dmgPct", 8, 0.35 } },
    quiver = { slot = "offhand", name = { "화살통", "Quiver" }, icon = "INV_Misc_Quiver_03", class = "stalker", implicit = { "haste", 5, 0.12 } },
    helm   = { slot = "helm", name = { "투구", "Helm" }, icon = "INV_Helmet_01", armor = 0.6 },
    chest  = { slot = "chest", name = { "갑옷", "Armor" }, icon = "INV_Chest_Chain", armor = 1.0 },
    gloves = { slot = "gloves", name = { "장갑", "Gloves" }, icon = "INV_Gauntlets_04", armor = 0.4 },
    boots  = { slot = "boots", name = { "장화", "Boots" }, icon = "INV_Boots_05", armor = 0.4 },
    belt   = { slot = "belt", name = { "허리띠", "Belt" }, icon = "INV_Belt_01", armor = 0.3 },
    amulet = { slot = "amulet", name = { "목걸이", "Amulet" }, icon = "INV_Jewelry_Amulet_01" },
    ring   = { slot = "ring", name = { "반지", "Ring" }, icon = "INV_Jewelry_Ring_03" },
}
ns.BASE_LIST = { "sword", "axe2h", "bow", "staff", "wand", "shield", "tome", "quiver",
                 "helm", "chest", "gloves", "boots", "belt", "amulet", "ring" }
for id, b in pairs(ns.BASES) do b.id = id end

-- Name tiers by item level.
ns.ITEM_TIERS = {
    { 1,  { "견습생의", "Apprentice's" } },
    { 10, { "여행자의", "Wayfarer's" } },
    { 20, { "용병의", "Mercenary's" } },
    { 30, { "기사의", "Knightly" } },
    { 40, { "룬새김", "Runed" } },
    { 50, { "고대의", "Ancient" } },
    { 60, { "별빛", "Starforged" } },
}

local W = { sword = 1, axe2h = 1, bow = 1, staff = 1, wand = 1 }
local ARMOR = { helm = 1, chest = 1, gloves = 1, boots = 1, belt = 1, shield = 1 }
local JEWEL = { amulet = 1, ring = 1 }
local ALL = {}
for _, id in ipairs(ns.BASE_LIST) do ALL[id] = 1 end
local function set(...)
    local out = {}
    for _, t in ipairs({ ... }) do
        if type(t) == "table" then for k in pairs(t) do out[k] = 1 end else out[t] = 1 end
    end
    return out
end

-- Affixes: value = (a + b * ilvl) * roll(0.6..1). fmt uses %s for the value.
ns.AFFIXES = {
    { id = "dmgPct",   pre = true, name = { "흉포한", "Savage" },     slots = W, a = 15, b = 1.5, w = 10, fmt = { "피해 +%s%%", "+%s%% Damage" } },
    { id = "flatDmg",  pre = true, name = { "날카로운", "Keen" },     slots = set(W, JEWEL, "gloves"), a = 1, b = 0.35, w = 8, fmt = { "피해 +%s", "+%s Damage" } },
    { id = "addFire",  pre = true, name = { "불타는", "Blazing" },    slots = set(W, JEWEL, "gloves"), a = 2, b = 0.9, w = 5, fmt = { "화염 피해 +%s", "+%s Fire Damage" } },
    { id = "addCold",  pre = true, name = { "서리 낀", "Rimed" },     slots = set(W, JEWEL, "gloves"), a = 2, b = 0.8, w = 5, fmt = { "냉기 피해 +%s", "+%s Cold Damage" } },
    { id = "addLight", pre = true, name = { "전격의", "Storming" },   slots = set(W, JEWEL, "gloves"), a = 2, b = 1.0, w = 5, fmt = { "번개 피해 +%s", "+%s Lightning Damage" } },
    { id = "addPoison",pre = true, name = { "맹독의", "Venomous" },   slots = set(W, JEWEL, "gloves"), a = 2, b = 0.9, w = 5, fmt = { "독 피해 +%s (3초)", "+%s Poison Damage over 3s" } },
    { id = "armorPct", pre = true, name = { "단단한", "Sturdy" },     slots = ARMOR, a = 15, b = 1.2, w = 10, fmt = { "방어도 +%s%%", "+%s%% Armor" } },
    { id = "life",     pre = true, name = { "건장한", "Stalwart" },   slots = set(ARMOR, JEWEL), a = 8, b = 2.2, w = 10, fmt = { "생명력 +%s", "+%s Life" } },
    { id = "mana",     pre = true, name = { "현명한", "Sagacious" },  slots = set(JEWEL, "helm", "tome", "staff", "wand"), a = 5, b = 1.2, w = 7, fmt = { "마나 +%s", "+%s Mana" } },
    { id = "acc",      pre = true, name = { "정확한", "Unerring" },   slots = set(W, JEWEL, "gloves", "helm"), a = 15, b = 6, w = 7, fmt = { "명중 +%s", "+%s Accuracy" } },
    { id = "eva",      pre = true, name = { "날렵한", "Nimble" },     slots = set("boots", "gloves", "chest", "belt"), a = 8, b = 3, w = 6, fmt = { "회피 +%s", "+%s Evasion" } },

    { id = "might",    name = { "힘의", "of Might" },        slots = ALL, a = 2, b = 0.45, w = 7, fmt = { "힘 +%s", "+%s Might" } },
    { id = "agility",  name = { "민첩의", "of Agility" },    slots = ALL, a = 2, b = 0.45, w = 7, fmt = { "민첩 +%s", "+%s Agility" } },
    { id = "vigor",    name = { "활력의", "of Vigor" },      slots = ALL, a = 2, b = 0.45, w = 7, fmt = { "활력 +%s", "+%s Vigor" } },
    { id = "spirit",   name = { "정신의", "of Spirit" },     slots = ALL, a = 2, b = 0.45, w = 7, fmt = { "정신 +%s", "+%s Spirit" } },
    { id = "resFire",  name = { "불꽃 수호의", "of Flamewarding" }, slots = set(ARMOR, JEWEL), a = 6, b = 0.45, w = 6, fmt = { "화염 저항 +%s%%", "+%s%% Fire Resistance" } },
    { id = "resCold",  name = { "서리 수호의", "of Frostwarding" }, slots = set(ARMOR, JEWEL), a = 6, b = 0.45, w = 6, fmt = { "냉기 저항 +%s%%", "+%s%% Cold Resistance" } },
    { id = "resLight", name = { "폭풍 수호의", "of Stormwarding" }, slots = set(ARMOR, JEWEL), a = 6, b = 0.45, w = 6, fmt = { "번개 저항 +%s%%", "+%s%% Lightning Resistance" } },
    { id = "resPoison",name = { "해독의", "of Antivenom" },   slots = set(ARMOR, JEWEL), a = 6, b = 0.45, w = 6, fmt = { "독 저항 +%s%%", "+%s%% Poison Resistance" } },
    { id = "resAll",   name = { "오색 수호의", "of the Prism" }, slots = set(ARMOR, JEWEL), a = 3, b = 0.2, w = 3, fmt = { "모든 저항 +%s%%", "+%s%% All Resistances" } },
    { id = "haste",    name = { "신속의", "of Alacrity" },   slots = set(W, JEWEL, "gloves", "quiver"), a = 4, b = 0.2, w = 6, fmt = { "공격 및 시전 속도 +%s%%", "+%s%% Attack and Cast Speed" } },
    { id = "crit",     name = { "치명의", "of Ruin" },       slots = set(W, JEWEL, "gloves", "quiver"), a = 2, b = 0.11, w = 6, fmt = { "치명타 확률 +%s%%", "+%s%% Critical Chance" } },
    { id = "leech",    name = { "흡혈의", "of the Leech" },  slots = set(W, "ring"), a = 1, b = 0.06, w = 4, fmt = { "피해의 %s%%만큼 생명력 흡수", "%s%% of Damage Leeched as Life" } },
    { id = "moveSpeed",name = { "질풍의", "of the Gale" },   slots = set("boots"), a = 8, b = 0.3, w = 12, fmt = { "이동 속도 +%s%%", "+%s%% Movement Speed" } },
    { id = "mf",       name = { "행운의", "of Fortune" },    slots = set(JEWEL, "helm", "boots", "gloves"), a = 5, b = 0.5, w = 5, fmt = { "마법 아이템 발견 +%s%%", "+%s%% Magic Find" } },
    { id = "gf",       name = { "탐욕의", "of Avarice" },    slots = set(JEWEL, "belt", "boots"), a = 10, b = 1.2, w = 5, fmt = { "금화 획득량 +%s%%", "+%s%% Gold Find" } },
    { id = "lifeRegen",name = { "재생의", "of Mending" },    slots = set(ARMOR, JEWEL), a = 1, b = 0.12, w = 5, fmt = { "초당 생명력 재생 +%s", "+%s Life per Second" } },
    { id = "manaRegen",name = { "명상의", "of Clarity" },    slots = set(JEWEL, "helm", "tome", "staff", "wand"), a = 1, b = 0.06, w = 5, fmt = { "초당 마나 재생 +%s", "+%s Mana per Second" } },
    { id = "lifeOnKill", name = { "포식의", "of Feasting" }, slots = set(W, JEWEL, "belt"), a = 2, b = 0.5, w = 4, fmt = { "처치 시 생명력 +%s", "+%s Life per Kill" } },
    { id = "skills",   name = { "숙련의", "of Mastery" },    slots = set(W, "amulet", "helm", "tome"), a = 1, b = 0.02, w = 1.5, minLvl = 20, fixed = true, fmt = { "모든 기술 +%s", "+%s to All Skills" } },
    { id = "block",    name = { "철벽의", "of Warding" },    slots = set("shield"), a = 4, b = 0.15, w = 10, fmt = { "방어 확률 +%s%%", "+%s%% Block Chance" } },
    { id = "thorns",   name = { "가시의", "of Thorns" },     slots = set("chest", "shield", "belt"), a = 3, b = 1.2, w = 4, fmt = { "공격자에게 피해 %s", "%s Damage to Attackers" } },
}
ns.AFFIX_BY_ID = {}
for _, a in ipairs(ns.AFFIXES) do ns.AFFIX_BY_ID[a.id] = a end

-- Display text for stats that never appear as random affixes.
ns.EXTRA_STAT_FMT = {
    extraProj     = { "투사체 +%s", "+%s Projectiles" },
    pierce        = { "관통 확률 +%s%%", "+%s%% Pierce Chance" },
    explodeOnKill = { "처치한 적이 폭발 (최대 생명력의 %s%%)", "Slain enemies explode for %s%% of their life" },
    novaOnHit     = { "적중 시 %s%% 확률로 서리 폭발", "%s%% chance on hit to release a frost burst" },
    manaOnKill    = { "처치 시 마나 +%s", "+%s Mana per Kill" },
    allStats      = { "모든 능력치 +%s", "+%s to All Attributes" },
    armor         = { "방어도 +%s", "+%s Armor" },
}

-- Random names for rare and epic items.
ns.RARE_NAME_A = {
    { "황혼", "Dusk" }, { "폭풍", "Storm" }, { "서리", "Frost" }, { "핏빛", "Blood" }, { "망령", "Wraith" },
    { "새벽", "Dawn" }, { "심연", "Abyss" }, { "강철", "Iron" }, { "잿빛", "Ash" }, { "별", "Star" },
    { "그림자", "Shadow" }, { "천둥", "Thunder" }, { "가시", "Thorn" }, { "달", "Moon" }, { "불씨", "Ember" },
    { "까마귀", "Raven" },
}
ns.RARE_NAME_B = {
    { "송곳니", "Fang" }, { "맹세", "Oath" }, { "파멸", "Bane" }, { "속삭임", "Whisper" }, { "수호", "Ward" },
    { "분노", "Fury" }, { "눈물", "Tear" }, { "심장", "Heart" }, { "울음", "Cry" }, { "손길", "Touch" },
    { "발톱", "Talon" }, { "노래", "Song" }, { "표식", "Mark" }, { "숨결", "Breath" }, { "약속", "Promise" },
    { "굴레", "Yoke" },
}

-- Legendaries: fixed stats = affix formula at the item level * multiplier (no roll).
ns.LEGENDARIES = {
    { id = "wreckers", base = "sword", name = { "난파선의 약속", "Wreckers' Promise" }, minLvl = 5,
      stats = { dmgPct = 1.4, leech = 1.6, might = 1.5 }, flat = { novaOnHit = 15 } },
    { id = "glacier", base = "chest", name = { "빙하심장", "Glacierheart" }, minLvl = 12,
      stats = { armorPct = 1.6, life = 1.6, resCold = 1.8, vigor = 1.4 } },
    { id = "sporecrown", base = "helm", name = { "균왕의 왕관", "Sporelord's Crown" }, minLvl = 18,
      stats = { addPoison = 2.0, mf = 1.6, resPoison = 1.8, life = 1.2 }, flat = { skills = 1 } },
    { id = "eclipse", base = "amulet", name = { "일식의 눈", "Eye of the Eclipse" }, minLvl = 26,
      stats = { resAll = 1.6, crit = 1.6, mana = 1.5 }, flat = { skills = 2 } },
    { id = "thousand", base = "bow", name = { "천 개의 화살", "Thousandfold" }, minLvl = 10,
      stats = { dmgPct = 1.3, haste = 1.6, agility = 1.5 }, flat = { extraProj = 2 } },
    { id = "emberwake", base = "wand", name = { "잉걸불 지휘봉", "Emberwake" }, minLvl = 8,
      stats = { dmgPct = 1.4, addFire = 2.2, spirit = 1.5 }, flat = { explodeOnKill = 12 } },
    { id = "titan", base = "belt", name = { "거인의 허리끈", "Titan's Girdle" }, minLvl = 14,
      stats = { might = 2.0, life = 1.8, armorPct = 1.4, thorns = 1.5 } },
    { id = "windstride", base = "boots", name = { "바람걸음", "Windstride" }, minLvl = 6,
      stats = { moveSpeed = 1.7, eva = 1.8, agility = 1.4 } },
    { id = "starswallow", base = "staff", name = { "별을 삼킨 자", "Starswallower" }, minLvl = 20,
      stats = { dmgPct = 1.5, mana = 1.8, manaRegen = 1.6, crit = 1.3 }, flat = { skills = 1, manaOnKill = 6 } },
    { id = "bulwark", base = "shield", name = { "최후의 방벽", "The Last Bulwark" }, minLvl = 9,
      stats = { armorPct = 1.6, block = 1.6, thorns = 1.8, resAll = 1.3 } },
    { id = "reaverlegacy", base = "axe2h", name = { "도살자의 유산", "Reaver's Legacy" }, minLvl = 15,
      stats = { dmgPct = 1.5, lifeOnKill = 2.0, crit = 1.5, might = 1.4 } },
    { id = "twinmoons", base = "ring", name = { "쌍둥이 달", "Twin Moons" }, minLvl = 16,
      stats = { resAll = 1.5, mf = 1.6, flatDmg = 1.5 }, flat = { allStats = 8 } },
    { id = "whisperquiver", base = "quiver", name = { "속삭이는 화살통", "Whispering Quiver" }, minLvl = 12,
      stats = { crit = 1.7, haste = 1.4, agility = 1.4 }, flat = { pierce = 60 } },
    { id = "codex", base = "tome", name = { "잿불의 고서", "Codex of Cinders" }, minLvl = 14,
      stats = { manaRegen = 1.8, mana = 1.6, spirit = 1.5 }, flat = { skills = 1 } },
    { id = "irongrasp", base = "gloves", name = { "무쇠 손아귀", "Irongrasp" }, minLvl = 8,
      stats = { haste = 1.6, crit = 1.5, flatDmg = 1.8, armorPct = 1.3 } },
}

---------------------------------------------------------------------------
-- World: acts, zones, quests
---------------------------------------------------------------------------
-- Tilesets name a ground texture and a tint; see Art.lua.
ns.ACTS = {
    {
        name = { "제1막: 소금 해안", "Act I: The Salt Coast" },
        town = { name = { "조류항", "Tidehaven" }, tiles = "town_coast" },
        questNpc = { "등대지기 마렌", "Keeper Maren" }, vendorNpc = { "행상 토빈", "Tobin the Chandler" },
        zones = {
            { id = "a1z1", name = { "난파선 해변", "Wreck Shore" }, gen = "field", level = 1, tiles = "shore", monsters = { "drowned", "crab", "reaver" } },
            { id = "a1z2", name = { "소금 습지", "Salt Marsh" }, gen = "field", level = 3, tiles = "marsh", pits = 2, monsters = { "drowned", "crab", "hexer", "husk" } },
            { id = "a1z3", name = { "밀수꾼 동굴", "Smugglers' Grotto" }, gen = "cave", level = 5, tiles = "grotto", monsters = { "reaver", "hexer", "husk", "hulk" } },
            { id = "a1z4", name = { "가라앉은 등대", "Sunken Lighthouse" }, gen = "rooms", level = 7, tiles = "lighthouse", monsters = { "drowned", "hexer", "hulk", "reaver" }, boss = "brine" },
        },
        quests = {
            { id = "a1q1", type = "kill", zone = "a1z1", count = 20, name = { "해변 정리", "Clearing the Shore" },
              desc = { "난파선 해변에서 괴물 20마리를 처치하세요.", "Slay 20 monsters on the Wreck Shore." }, reward = { gold = 120 } },
            { id = "a1q2", type = "fetch", zone = "a1z2", item = { "금 간 등대 렌즈", "Cracked Beacon Lens" }, name = { "등대지기의 렌즈", "The Keeper's Lens" },
              desc = { "소금 습지 어딘가의 상자에서 등대 렌즈를 찾아오세요.", "Recover the beacon lens from a chest somewhere in the Salt Marsh." }, reward = { skill = 1 } },
            { id = "a1q3", type = "named", zone = "a1z3", base = "hulk", mods = { "swift", "vampiric" }, target = { "갈고리손 바르도", "Hookhand Bardo" }, name = { "밀수꾼 두목", "The Smuggler King" },
              desc = { "밀수꾼 동굴에 숨은 갈고리손 바르도를 처치하세요.", "Slay Hookhand Bardo in the Smugglers' Grotto." }, reward = { stat = 5 } },
            { id = "a1q4", type = "boss", zone = "a1z4", boss = "brine", name = { "익사한 선장", "The Drowned Captain" },
              desc = { "가라앉은 등대 깊은 곳의 선장 브라인을 처치하세요.", "Slay Captain Brine deep in the Sunken Lighthouse." }, reward = { item = 3, gold = 300 } },
        },
    },
    {
        name = { "제2막: 서리 고원", "Act II: The Rime Highlands" },
        town = { name = { "화롯골", "Hearthhollow" }, tiles = "town_snow" },
        questNpc = { "장로 이바르", "Elder Ivar" }, vendorNpc = { "모피상 헬가", "Helga the Furrier" },
        zones = {
            { id = "a2z1", name = { "눈보라 고개", "Whiteout Pass" }, gen = "field", level = 9, tiles = "snow", monsters = { "wolf", "wight", "hunter" } },
            { id = "a2z2", name = { "얼어붙은 호수", "The Frozen Mere" }, gen = "field", level = 11, tiles = "ice", pits = 2, monsters = { "wolf", "hunter", "caller", "wight" } },
            { id = "a2z3", name = { "수정 광산", "Crystal Delve" }, gen = "cave", level = 13, tiles = "crystal", monsters = { "skitter", "wight", "caller", "mauler" } },
            { id = "a2z4", name = { "빙하 성채", "Glacier Keep" }, gen = "rooms", level = 15, tiles = "keep", monsters = { "wight", "hunter", "mauler", "skitter" }, boss = "jorn" },
        },
        quests = {
            { id = "a2q1", type = "kill", zone = "a2z1", count = 25, name = { "무리 솎아내기", "Thinning the Pack" },
              desc = { "눈보라 고개에서 괴물 25마리를 처치하세요.", "Slay 25 monsters in Whiteout Pass." }, reward = { gold = 400 } },
            { id = "a2q2", type = "fetch", zone = "a2z2", item = { "꺼지지 않는 숯", "The Undying Coal" }, name = { "꺼지지 않는 숯", "The Undying Coal" },
              desc = { "얼어붙은 호수의 상자에서 꺼지지 않는 숯을 찾아오세요.", "Recover the Undying Coal from a chest on the Frozen Mere." }, reward = { skill = 1 } },
            { id = "a2q3", type = "named", zone = "a2z3", base = "skitter", mods = { "chilling", "stoneskin" }, target = { "수정 여왕 실리스", "Silith the Crystal Matriarch" }, name = { "수정 여왕", "The Crystal Matriarch" },
              desc = { "수정 광산의 수정 여왕 실리스를 처치하세요.", "Slay Silith in the Crystal Delve." }, reward = { stat = 5 } },
            { id = "a2q4", type = "boss", zone = "a2z4", boss = "jorn", name = { "빙하에 묶인 자", "The Glacier-Bound" },
              desc = { "빙하 성채의 요른을 처치하세요.", "Slay Jorn in Glacier Keep." }, reward = { item = 3, gold = 900 } },
        },
    },
    {
        name = { "제3막: 균사 지하", "Act III: The Mycelium Deep" },
        town = { name = { "포자 장터", "Sporemarket" }, tiles = "town_moss" },
        questNpc = { "약초꾼 넬", "Nell the Herbalist" }, vendorNpc = { "두꺼비 상인 구름", "Gurm the Toadmonger" },
        zones = {
            { id = "a3z1", name = { "버섯 숲", "Toadstool Wood" }, gen = "field", level = 17, tiles = "fungal", monsters = { "shambler", "grub", "spitter" } },
            { id = "a3z2", name = { "발광 동굴", "Glowmoss Caverns" }, gen = "cave", level = 19, tiles = "glow", monsters = { "grub", "spitter", "burstcap", "priest" } },
            { id = "a3z3", name = { "썩은 뿌리길", "The Rotroot Warrens" }, gen = "rooms", level = 21, tiles = "root", monsters = { "shambler", "priest", "burstcap", "behemoth" } },
            { id = "a3z4", name = { "균왕의 정원", "The Sporelord's Garden" }, gen = "cave", level = 23, tiles = "garden", monsters = { "shambler", "spitter", "behemoth", "priest" }, boss = "mykarr" },
        },
        quests = {
            { id = "a3q1", type = "kill", zone = "a3z1", count = 30, name = { "포자 정화", "Spore Purge" },
              desc = { "버섯 숲에서 괴물 30마리를 처치하세요.", "Slay 30 monsters in Toadstool Wood." }, reward = { gold = 1200 } },
            { id = "a3q2", type = "fetch", zone = "a3z2", item = { "빛나는 균핵", "Glowing Sclerotium" }, name = { "빛나는 균핵", "The Glowing Sclerotium" },
              desc = { "발광 동굴의 상자에서 빛나는 균핵을 찾아오세요.", "Recover the Glowing Sclerotium from a chest in the Glowmoss Caverns." }, reward = { skill = 1 } },
            { id = "a3q3", type = "named", zone = "a3z3", base = "behemoth", mods = { "thorned", "frenzied" }, target = { "뿌리 파수꾼 오르그", "Org, Warden of Roots" }, name = { "뿌리의 파수꾼", "Warden of Roots" },
              desc = { "썩은 뿌리길의 뿌리 파수꾼 오르그를 처치하세요.", "Slay Org in the Rotroot Warrens." }, reward = { stat = 5 } },
            { id = "a3q4", type = "boss", zone = "a3z4", boss = "mykarr", name = { "균왕", "The Sporelord" },
              desc = { "균왕의 정원에서 미카르를 처치하세요.", "Slay Mykarr in the Sporelord's Garden." }, reward = { item = 3, gold = 2500 } },
        },
    },
    {
        name = { "제4막: 꺼진 태양", "Act IV: The Dead Sun" },
        town = { name = { "마지막 등불", "Last Lantern" }, tiles = "town_ash" },
        questNpc = { "등불지기 오렌", "Lampwright Oren" }, vendorNpc = { "잿빛 대장장이 카라", "Kara Ashforge" },
        zones = {
            { id = "a4z1", name = { "재의 평원", "Cinder Flats" }, gen = "field", level = 25, tiles = "cinder", monsters = { "legion", "cinderbat", "voidarcher" } },
            { id = "a4z2", name = { "흑요석 회랑", "Obsidian Galleries" }, gen = "rooms", level = 27, tiles = "obsidian", monsters = { "legion", "acolyte", "voidhound", "cinderbat" } },
            { id = "a4z3", name = { "공허의 균열", "The Void Rift" }, gen = "cave", level = 29, tiles = "rift", monsters = { "voidarcher", "acolyte", "voidhound", "colossus" } },
            { id = "a4z4", name = { "일식의 제단", "Altar of the Eclipse" }, gen = "rooms", level = 31, tiles = "altar", monsters = { "legion", "acolyte", "colossus", "voidhound" }, boss = "umbrael" },
        },
        quests = {
            { id = "a4q1", type = "kill", zone = "a4z1", count = 35, name = { "재의 군단", "The Ashen Legion" },
              desc = { "재의 평원에서 괴물 35마리를 처치하세요.", "Slay 35 monsters on the Cinder Flats." }, reward = { gold = 4000 } },
            { id = "a4q2", type = "fetch", zone = "a4z2", item = { "태양의 파편", "Shard of the Sun" }, name = { "태양의 파편", "Shard of the Sun" },
              desc = { "흑요석 회랑의 상자에서 태양의 파편을 찾아오세요.", "Recover the Shard of the Sun from a chest in the Obsidian Galleries." }, reward = { skill = 1 } },
            { id = "a4q3", type = "named", zone = "a4z3", base = "colossus", mods = { "burning", "shocking" }, target = { "공허의 전령 넥스", "Nex, Herald of the Void" }, name = { "공허의 전령", "Herald of the Void" },
              desc = { "공허의 균열에서 전령 넥스를 처치하세요.", "Slay Nex in the Void Rift." }, reward = { stat = 5 } },
            { id = "a4q4", type = "boss", zone = "a4z4", boss = "umbrael", name = { "꺼진 태양", "The Dead Sun" },
              desc = { "일식의 제단에서 움브라엘을 처치하고 태양을 되찾으세요.", "Slay Umbrael at the Altar of the Eclipse and rekindle the sun." }, reward = { item = 4, gold = 8000 } },
        },
    },
}

ns.ZONES, ns.QUESTS, ns.QUEST_ORDER = {}, {}, {}
for ai, act in ipairs(ns.ACTS) do
    act.index = ai
    for zi, z in ipairs(act.zones) do
        z.act, z.index = ai, zi
        ns.ZONES[z.id] = z
    end
    for qi, q in ipairs(act.quests) do
        q.act, q.index = ai, qi
        ns.QUESTS[q.id] = q
        ns.QUEST_ORDER[#ns.QUEST_ORDER + 1] = q.id
    end
end

---------------------------------------------------------------------------
-- Shared formulas
---------------------------------------------------------------------------
function ns.XpForLevel(l)
    return floor(70 * l + 24 * l * l + 1.0 * l * l * l)
end

function ns.MonsterLife(l)  return 25 + 12.5 * l + 1.25 * l * l end
function ns.MonsterDamage(l) return 4 + 2.2 * l + 0.05 * l * l end
function ns.MonsterXp(l)    return 10 + 5 * l + 0.5 * l * l end
function ns.WeaponDamage(l) return 4 + 1.9 * l + 0.035 * l * l end
function ns.ArmorValue(l)   return 5 + 2.4 * l + 0.02 * l * l end

function ns.ZoneLevel(zone, difficulty)
    return zone.level + ns.DIFFICULTIES[difficulty or 1].lvl
end
