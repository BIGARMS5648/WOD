-- Ashen Abyss: static game data (classes, skills, monsters, items, acts, quests).
local ADDON, ns = ...
local floor, min, max = math.floor, math.min, math.max

ns.MAX_LEVEL = 99
ns.INV_SIZE = 40
ns.VAULT_SIZE = 60
ns.MAX_POTIONS = 20
ns.RANK_POINTS = 3                  -- attribute points per Ascension rank (after the level cap)
ns.QUEST_XP = 0.25                  -- quest experience as a share of one level
ns.QUEST_GOLD_MUL = { 1, 2.5, 5 }   -- quest gold per difficulty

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

    -- Act V: the Starless Peak
    starwraith   = { name = { "별빛 망령", "Starlit Wraith" }, sprite = "skeleton", tint = { 0.8, 0.7, 1 }, ai = "melee", element = "light", hp = 1.25, dmg = 1.15, speed = 3.5, r = 0.38, atk = 1.2, pack = { 3, 6 } },
    swarmling    = { name = { "공허 벌레떼", "Void Swarmling" }, sprite = "ant", scale = 0.7, tint = { 0.75, 0.6, 1 }, ai = "melee", hp = 0.5, dmg = 0.8, speed = 5.2, r = 0.28, atk = 0.85, xp = 0.6, pack = { 6, 9 } },
    marksman     = { name = { "봉우리 저격수", "Peak Marksman" }, sprite = "orc_archer", tint = { 0.7, 0.85, 1 }, ai = "ranged", element = "cold", chill = 1.2, hp = 0.9, dmg = 1.05, speed = 3.3, r = 0.36, atk = 1.6, range = 9, pack = { 2, 4 } },
    hierophant   = { name = { "심연 사제", "Abyss Hierophant" }, sprite = "cultist", tint = { 0.7, 0.6, 1 }, ai = "summoner", summon = "swarmling", element = "light", hp = 1.1, dmg = 1.0, speed = 3.0, r = 0.38, atk = 2.0, range = 8, xp = 1.8, pack = { 1, 2 } },
    gloomcharger = { name = { "어둠 돌격수", "Gloom Charger" }, sprite = "spider", scale = 1.3, tint = { 0.55, 0.6, 0.9 }, ai = "charger", hp = 1.15, dmg = 1.3, speed = 4.2, r = 0.4, atk = 1.15, pack = { 2, 4 } },
    titan        = { name = { "별 없는 거상", "Starless Titan" }, sprite = "minotaur", scale = 1.3, tint = { 0.7, 0.75, 1 }, ai = "melee", element = "cold", chill = 1.5, hp = 3.4, dmg = 2.1, speed = 2.5, r = 0.64, atk = 1.9, xp = 2.8, pack = { 1, 2 } },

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
    nocturne = { name = { "빛을 삼킨 자 녹턴", "Nocturne the Light-Eater" }, sprite = "demon", scale = 1.5, tint = { 0.6, 0.7, 1 }, boss = true, ai = "boss", hp = 36, dmg = 1.5, speed = 3.4, r = 0.95, atk = 1.4, xp = 40, element = "cold", chill = 1.5,
        abilities = {
            { kind = "blink", cd = 7 },
            { kind = "ring", cd = 5.5, count = 12, mult = 0.45, element = "cold" },
            { kind = "nova", cd = 9, radius = 3.8, delay = 1.1, mult = 1.2, element = "light" },
            { kind = "blast", cd = 5, radius = 2.3, delay = 1.0, mult = 1.4, element = "cold", count = 4, chill = 2 },
            { kind = "summon", cd = 14, type = "swarmling", count = 4, cap = 10 },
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
    lifePct       = { "최대 생명력 +%s%%", "+%s%% Maximum Life" },
    manaPct       = { "최대 마나 +%s%%", "+%s%% Maximum Mana" },
    manaRegenPct  = { "마나 재생 +%s%%", "+%s%% Mana Regeneration" },
    elemPct       = { "원소 피해 +%s%%", "+%s%% Elemental Damage" },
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
    { id = "dawncaller", base = "sword", name = { "새벽을 부르는 자", "Dawncaller" }, minLvl = 30,
      stats = { dmgPct = 1.6, crit = 1.5, addFire = 1.8, haste = 1.3 } },
    { id = "vowsilence", base = "amulet", name = { "침묵의 맹세", "Vow of Silence" }, minLvl = 35,
      stats = { mana = 1.8, manaRegen = 1.8, resAll = 1.4 }, flat = { skills = 2 } },
    { id = "rimefang", base = "bow", name = { "서리 송곳니", "Rimefang" }, minLvl = 28,
      stats = { dmgPct = 1.5, addCold = 2.2, haste = 1.5 }, flat = { pierce = 40 } },
    { id = "giantsbane", base = "axe2h", name = { "거인 사냥꾼", "Giantsbane" }, minLvl = 40,
      stats = { dmgPct = 1.8, might = 1.8, leech = 1.8, crit = 1.3 } },
    { id = "ringstars", base = "ring", name = { "별의 고리", "Ring of Stars" }, minLvl = 45,
      stats = { crit = 1.6, mf = 1.8, flatDmg = 1.8 }, flat = { allStats = 15 } },
    { id = "volcanoheart", base = "chest", name = { "화산심장", "Volcano Heart" }, minLvl = 38,
      stats = { life = 2.0, resFire = 2.0, thorns = 2.5, armorPct = 1.6 } },
    { id = "stormguide", base = "staff", name = { "폭풍 인도자", "Stormguide" }, minLvl = 42,
      stats = { dmgPct = 1.6, addLight = 2.5, mana = 1.6 }, flat = { skills = 2 } },
    { id = "nighthunter", base = "helm", name = { "밤 사냥꾼의 두건", "Nighthunter's Cowl" }, minLvl = 33,
      stats = { agility = 1.8, life = 1.5, acc = 1.8, mf = 1.5 } },
    { id = "reapertouch", base = "gloves", name = { "수확자의 손길", "Reaper's Touch" }, minLvl = 36,
      stats = { haste = 1.7, crit = 1.6, flatDmg = 2.0 }, flat = { manaOnKill = 8 } },
    { id = "hungeraegis", base = "shield", name = { "굶주린 방벽", "Hungering Aegis" }, minLvl = 44,
      stats = { block = 1.8, life = 1.8, lifeRegen = 2.5, armorPct = 1.6 } },
    { id = "lastember", base = "wand", name = { "마지막 불씨", "The Last Ember" }, minLvl = 50,
      stats = { dmgPct = 1.9, addFire = 2.5, spirit = 1.8 }, flat = { explodeOnKill = 20, skills = 2 } },
    { id = "endlessroad", base = "boots", name = { "끝없는 길", "The Endless Road" }, minLvl = 30,
      stats = { moveSpeed = 1.9, mf = 2.0, gf = 2.0, life = 1.4 } },
    { id = "erosion", base = "belt", name = { "침식의 띠", "Girdle of Erosion" }, minLvl = 40,
      stats = { life = 1.6, resAll = 1.5, vigor = 1.8, gf = 1.6 } },
    { id = "twinthorn", base = "quiver", name = { "쌍둥이 가시 화살통", "Twinthorn Quiver" }, minLvl = 36,
      stats = { crit = 1.6, haste = 1.5 }, flat = { extraProj = 1 } },
    { id = "radiance", base = "tome", name = { "광휘의 서", "Tome of Radiance" }, minLvl = 38,
      stats = { spirit = 2.0, mana = 1.8, manaRegen = 1.6 }, flat = { skills = 2, manaOnKill = 10 } },
}

-- Sets: every piece has fixed stats like a legendary; wearing more pieces adds the bonuses.
ns.SETS = {
    dawnwatch = { name = { "새벽 파수꾼", "Dawnwatch" }, minLvl = 12,
        pieces = {
            { base = "helm",   name = { "새벽 파수꾼의 투구", "Dawnwatch Helm" },      stats = { life = 1.5, armorPct = 1.4, resAll = 1.3 } },
            { base = "chest",  name = { "새벽 파수꾼의 흉갑", "Dawnwatch Cuirass" },   stats = { life = 1.7, armorPct = 1.5, vigor = 1.5 } },
            { base = "gloves", name = { "새벽 파수꾼의 장갑", "Dawnwatch Gauntlets" }, stats = { armorPct = 1.4, acc = 1.5, flatDmg = 1.5 } },
            { base = "boots",  name = { "새벽 파수꾼의 장화", "Dawnwatch Greaves" },   stats = { moveSpeed = 1.3, armorPct = 1.4, life = 1.4 } },
        },
        bonus = { [2] = { lifePct = 15 }, [3] = { resAll = 20, armorPct = 40 }, [4] = { dmgPct = 40, skills = 2 } } },
    corsair = { name = { "해적왕의 유산", "Corsair's Legacy" }, minLvl = 18, class = "vanguard",
        pieces = {
            { base = "sword",  name = { "해적왕의 군도", "Corsair's Cutlass" },  stats = { dmgPct = 1.5, leech = 1.5, might = 1.5 } },
            { base = "shield", name = { "해적왕의 방패", "Corsair's Buckler" },  stats = { block = 1.5, armorPct = 1.5, life = 1.4 } },
            { base = "belt",   name = { "해적왕의 띠", "Corsair's Sash" },       stats = { might = 1.6, life = 1.5, gf = 1.5 } },
            { base = "amulet", name = { "해적왕의 나침반", "Corsair's Compass" }, stats = { crit = 1.5, flatDmg = 1.6, mf = 1.4 } },
        },
        bonus = { [2] = { armorPct = 30, block = 8 }, [3] = { dmgPct = 35, leech = 3 }, [4] = { skills = 2, lifePct = 20, dmgPct = 25 } } },
    cindersage = { name = { "잿불 현자", "Cinder Sage" }, minLvl = 18, class = "ember",
        pieces = {
            { base = "wand", name = { "잿불 현자의 지휘봉", "Cinder Sage's Baton" }, stats = { dmgPct = 1.5, addFire = 1.8, spirit = 1.5 } },
            { base = "tome", name = { "잿불 현자의 경전", "Cinder Sage's Canon" },   stats = { mana = 1.6, manaRegen = 1.5, spirit = 1.5 } },
            { base = "helm", name = { "잿불 현자의 관", "Cinder Sage's Circlet" },   stats = { mana = 1.5, life = 1.4, resAll = 1.3 } },
            { base = "ring", name = { "잿불 현자의 인장", "Cinder Sage's Signet" },  stats = { crit = 1.5, addLight = 1.6, manaRegen = 1.4 } },
        },
        bonus = { [2] = { manaPct = 25, manaRegenPct = 40 }, [3] = { elemPct = 45 }, [4] = { skills = 3, elemPct = 30 } } },
    shadehunter = { name = { "그림자 사냥꾼", "Shadehunter" }, minLvl = 18, class = "stalker",
        pieces = {
            { base = "bow",    name = { "그림자 사냥꾼의 활", "Shadehunter's Bow" },       stats = { dmgPct = 1.5, crit = 1.5, agility = 1.5 } },
            { base = "quiver", name = { "그림자 사냥꾼의 화살통", "Shadehunter's Quiver" }, stats = { haste = 1.4, crit = 1.4, agility = 1.4 } },
            { base = "gloves", name = { "그림자 사냥꾼의 장갑", "Shadehunter's Grips" },   stats = { haste = 1.5, acc = 1.6, flatDmg = 1.5 } },
            { base = "boots",  name = { "그림자 사냥꾼의 장화", "Shadehunter's Treads" },  stats = { moveSpeed = 1.5, eva = 1.6, life = 1.3 } },
        },
        bonus = { [2] = { haste = 15 }, [3] = { crit = 10, extraProj = 1 }, [4] = { skills = 2, pierce = 50, dmgPct = 30 } } },
    wanderer = { name = { "행운의 방랑자", "Fortune's Wanderer" }, minLvl = 25,
        pieces = {
            { base = "amulet", name = { "방랑자의 부적", "Wanderer's Charm" },  stats = { mf = 1.8, life = 1.4, resAll = 1.3 } },
            { base = "ring",   name = { "방랑자의 반지", "Wanderer's Band" },   stats = { mf = 1.6, gf = 1.6, flatDmg = 1.4 } },
            { base = "belt",   name = { "방랑자의 허리끈", "Wanderer's Cord" }, stats = { gf = 1.8, life = 1.5, vigor = 1.4 } },
            { base = "boots",  name = { "방랑자의 신", "Wanderer's Soles" },    stats = { moveSpeed = 1.6, mf = 1.5, gf = 1.5 } },
        },
        bonus = { [2] = { mf = 60 }, [3] = { gf = 120, moveSpeed = 10 }, [4] = { allStats = 25, mf = 40 } } },
}
ns.SET_ORDER = { "dawnwatch", "corsair", "cindersage", "shadehunter", "wanderer" }
ns.SET_HEX = "00e69a"
ns.SET_COLOR = { 0, 0.9, 0.6 }

---------------------------------------------------------------------------
-- World: acts, zones, quests
---------------------------------------------------------------------------
-- Zone shorthand: id, names, generator, look (see TileMap.lua), monsters, extras.
local function Z(id, ko, en, gen, look, monsters, extra)
    local z = { id = id, name = { ko, en }, gen = gen, tiles = look, monsters = monsters }
    if extra then for k, v in pairs(extra) do z[k] = v end end
    return z
end
-- Quest shorthand.
local function Q(id, qtype, zone, ko, en, dko, den, reward, extra)
    local q = { id = id, type = qtype, zone = zone, name = { ko, en }, desc = { dko, den }, reward = reward }
    if extra then for k, v in pairs(extra) do q[k] = v end end
    return q
end

ns.ACTS = {
    {
        name = { "제1막: 소금 해안", "Act I: The Salt Coast" },
        town = { name = { "조류항", "Tidehaven" }, tiles = "town_coast" },
        questNpc = { "등대지기 마렌", "Keeper Maren" }, vendorNpc = { "행상 토빈", "Tobin the Chandler" },
        zones = {
            Z("a1z1", "난파선 해변", "Wreck Shore", "field", "shore", { "drowned", "crab", "reaver" }),
            Z("a1z2", "소금 습지", "Salt Marsh", "field", "marsh", { "drowned", "crab", "hexer", "husk" }, { pits = 2 }),
            Z("a1z3", "갈매기 절벽", "Gull Cliffs", "field", "cliffs", { "crab", "reaver", "hexer" }),
            Z("a1z4", "밀수꾼 동굴", "Smugglers' Grotto", "cave", "grotto", { "reaver", "hexer", "husk", "hulk" }),
            Z("a1z5", "조수 웅덩이 동굴", "Tidepool Caverns", "cave", "tidepool", { "crab", "drowned", "husk", "hulk" }),
            Z("a1z6", "침수된 지하실", "Flooded Cellars", "rooms", "cellar", { "drowned", "hexer", "reaver" }),
            Z("a1z7", "등대 하층", "Lighthouse Depths", "rooms", "lighthouse", { "drowned", "hexer", "hulk", "husk" }),
            Z("a1z8", "가라앉은 등대", "Sunken Lighthouse", "rooms", "lighthouse", { "drowned", "hexer", "hulk", "reaver" }, { boss = "brine" }),
        },
        quests = {
            Q("a1q1", "kill", "a1z1", "해변 정리", "Clearing the Shore",
                "난파선 해변에서 괴물 25마리를 처치하세요.", "Slay 25 monsters on the Wreck Shore.", { gold = 120 }, { count = 25 }),
            Q("a1q2", "fetch", "a1z2", "등대지기의 렌즈", "The Keeper's Lens",
                "소금 습지 어딘가의 상자에서 등대 렌즈를 찾아오세요.", "Recover the beacon lens from a chest somewhere in the Salt Marsh.", { skill = 1 },
                { item = { "금 간 등대 렌즈", "Cracked Beacon Lens" } }),
            Q("a1q3", "named", "a1z4", "밀수꾼 두목", "The Smuggler King",
                "밀수꾼 동굴에 숨은 갈고리손 바르도를 처치하세요.", "Slay Hookhand Bardo in the Smugglers' Grotto.", { stat = 5 },
                { base = "hulk", mods = { "swift", "vampiric" }, target = { "갈고리손 바르도", "Hookhand Bardo" } }),
            Q("a1q4", "kill", "a1z5", "웅덩이 소탕", "Draining the Pools",
                "조수 웅덩이 동굴에서 괴물 40마리를 처치하세요.", "Slay 40 monsters in the Tidepool Caverns.", { gold = 250, item = 2 }, { count = 40 }),
            Q("a1q5", "named", "a1z7", "익사한 항해사", "The Drowned Mate",
                "등대 하층을 떠도는 일등 항해사 코르빈을 처치하세요.", "Slay First Mate Corvin in the Lighthouse Depths.", { skill = 1 },
                { base = "drowned", mods = { "chilling", "frenzied" }, target = { "일등 항해사 코르빈", "First Mate Corvin" } }),
            Q("a1q6", "boss", "a1z8", "익사한 선장", "The Drowned Captain",
                "가라앉은 등대 깊은 곳의 선장 브라인을 처치하세요.", "Slay Captain Brine deep in the Sunken Lighthouse.", { item = 3, gold = 400 },
                { boss = "brine" }),
        },
    },
    {
        name = { "제2막: 서리 고원", "Act II: The Rime Highlands" },
        town = { name = { "화롯골", "Hearthhollow" }, tiles = "town_snow" },
        questNpc = { "장로 이바르", "Elder Ivar" }, vendorNpc = { "모피상 헬가", "Helga the Furrier" },
        zones = {
            Z("a2z1", "눈보라 고개", "Whiteout Pass", "field", "snow", { "wolf", "wight", "hunter" }),
            Z("a2z2", "얼어붙은 호수", "The Frozen Mere", "field", "ice", { "wolf", "hunter", "caller", "wight" }, { pits = 2 }),
            Z("a2z3", "늑대 이빨 능선", "Wolfsfang Ridge", "field", "ridge", { "wolf", "hunter", "mauler" }),
            Z("a2z4", "수정 광산", "Crystal Delve", "cave", "crystal", { "skitter", "wight", "caller", "mauler" }),
            Z("a2z5", "서리 동굴", "Rimecavern", "cave", "rimecave", { "skitter", "wolf", "caller" }),
            Z("a2z6", "얼음 납골당", "Ice Ossuary", "rooms", "ossuary", { "wight", "caller", "skitter" }),
            Z("a2z7", "성채 외곽", "The Outer Keep", "rooms", "keep", { "wight", "hunter", "mauler" }),
            Z("a2z8", "빙하 성채", "Glacier Keep", "rooms", "keep", { "wight", "hunter", "mauler", "skitter" }, { boss = "jorn" }),
        },
        quests = {
            Q("a2q1", "kill", "a2z1", "무리 솎아내기", "Thinning the Pack",
                "눈보라 고개에서 괴물 35마리를 처치하세요.", "Slay 35 monsters in Whiteout Pass.", { gold = 500 }, { count = 35 }),
            Q("a2q2", "fetch", "a2z2", "꺼지지 않는 숯", "The Undying Coal",
                "얼어붙은 호수의 상자에서 꺼지지 않는 숯을 찾아오세요.", "Recover the Undying Coal from a chest on the Frozen Mere.", { skill = 1 },
                { item = { "꺼지지 않는 숯", "The Undying Coal" } }),
            Q("a2q3", "named", "a2z4", "수정 여왕", "The Crystal Matriarch",
                "수정 광산의 수정 여왕 실리스를 처치하세요.", "Slay Silith in the Crystal Delve.", { stat = 5 },
                { base = "skitter", mods = { "chilling", "stoneskin" }, target = { "수정 여왕 실리스", "Silith the Crystal Matriarch" } }),
            Q("a2q4", "kill", "a2z5", "서리 굴 정화", "Clearing the Rime",
                "서리 동굴에서 괴물 45마리를 처치하세요.", "Slay 45 monsters in Rimecavern.", { gold = 900, item = 3 }, { count = 45 }),
            Q("a2q5", "fetch", "a2z6", "선조의 뿔피리", "The Ancestors' Horn",
                "얼음 납골당의 상자에서 선조의 뿔피리를 찾아오세요.", "Recover the Ancestors' Horn from a chest in the Ice Ossuary.", { skill = 1 },
                { item = { "선조의 뿔피리", "Ancestors' Horn" } }),
            Q("a2q6", "boss", "a2z8", "빙하에 묶인 자", "The Glacier-Bound",
                "빙하 성채의 요른을 처치하세요.", "Slay Jorn in Glacier Keep.", { item = 3, gold = 1500 }, { boss = "jorn" }),
        },
    },
    {
        name = { "제3막: 균사 지하", "Act III: The Mycelium Deep" },
        town = { name = { "포자 장터", "Sporemarket" }, tiles = "town_moss" },
        questNpc = { "약초꾼 넬", "Nell the Herbalist" }, vendorNpc = { "두꺼비 상인 구름", "Gurm the Toadmonger" },
        zones = {
            Z("a3z1", "버섯 숲", "Toadstool Wood", "field", "fungal", { "shambler", "grub", "spitter" }),
            Z("a3z2", "늪지 균사밭", "Mirefungus Fen", "field", "fen", { "shambler", "grub", "burstcap", "spitter" }, { pits = 2 }),
            Z("a3z3", "발광 동굴", "Glowmoss Caverns", "cave", "glow", { "grub", "spitter", "burstcap", "priest" }),
            Z("a3z4", "포자 굴", "Spore Burrows", "cave", "burrow", { "grub", "burstcap", "behemoth" }),
            Z("a3z5", "썩은 뿌리길", "The Rotroot Warrens", "rooms", "root", { "shambler", "priest", "burstcap", "behemoth" }),
            Z("a3z6", "뿌리 지하묘", "Root Catacombs", "rooms", "catacomb", { "shambler", "priest", "spitter" }),
            Z("a3z7", "균사 심부", "The Mycelial Heart", "cave", "heart", { "spitter", "behemoth", "priest", "burstcap" }),
            Z("a3z8", "균왕의 정원", "The Sporelord's Garden", "cave", "garden", { "shambler", "spitter", "behemoth", "priest" }, { boss = "mykarr" }),
        },
        quests = {
            Q("a3q1", "kill", "a3z1", "포자 정화", "Spore Purge",
                "버섯 숲에서 괴물 40마리를 처치하세요.", "Slay 40 monsters in Toadstool Wood.", { gold = 1800 }, { count = 40 }),
            Q("a3q2", "fetch", "a3z3", "빛나는 균핵", "The Glowing Sclerotium",
                "발광 동굴의 상자에서 빛나는 균핵을 찾아오세요.", "Recover the Glowing Sclerotium from a chest in the Glowmoss Caverns.", { skill = 1 },
                { item = { "빛나는 균핵", "Glowing Sclerotium" } }),
            Q("a3q3", "named", "a3z4", "굴의 어미", "Mother of the Burrow",
                "포자 굴의 어미벌레 그룰라를 처치하세요.", "Slay Grulla the Broodmother in the Spore Burrows.", { stat = 5 },
                { base = "behemoth", mods = { "vampiric", "swift" }, target = { "어미벌레 그룰라", "Grulla the Broodmother" } }),
            Q("a3q4", "kill", "a3z5", "뿌리길 소탕", "Cutting the Roots",
                "썩은 뿌리길에서 괴물 50마리를 처치하세요.", "Slay 50 monsters in the Rotroot Warrens.", { gold = 3000, item = 3 }, { count = 50 }),
            Q("a3q5", "named", "a3z7", "뿌리의 파수꾼", "Warden of Roots",
                "균사 심부의 뿌리 파수꾼 오르그를 처치하세요.", "Slay Org, Warden of Roots, in the Mycelial Heart.", { skill = 1 },
                { base = "behemoth", mods = { "thorned", "frenzied" }, target = { "뿌리 파수꾼 오르그", "Org, Warden of Roots" } }),
            Q("a3q6", "boss", "a3z8", "균왕", "The Sporelord",
                "균왕의 정원에서 미카르를 처치하세요.", "Slay Mykarr in the Sporelord's Garden.", { item = 3, gold = 5000 }, { boss = "mykarr" }),
        },
    },
    {
        name = { "제4막: 꺼진 태양", "Act IV: The Dead Sun" },
        town = { name = { "마지막 등불", "Last Lantern" }, tiles = "town_ash" },
        questNpc = { "등불지기 오렌", "Lampwright Oren" }, vendorNpc = { "잿빛 대장장이 카라", "Kara Ashforge" },
        zones = {
            Z("a4z1", "재의 평원", "Cinder Flats", "field", "cinder", { "legion", "cinderbat", "voidarcher" }),
            Z("a4z2", "불탄 숲", "The Charred Wood", "field", "charred", { "cinderbat", "voidarcher", "voidhound" }),
            Z("a4z3", "흑요석 회랑", "Obsidian Galleries", "rooms", "obsidian", { "legion", "acolyte", "voidhound", "cinderbat" }),
            Z("a4z4", "잿더미 광산", "Ashpit Mines", "cave", "ashpit", { "legion", "cinderbat", "colossus" }),
            Z("a4z5", "공허의 균열", "The Void Rift", "cave", "rift", { "voidarcher", "acolyte", "voidhound", "colossus" }),
            Z("a4z6", "그을린 성소", "Scorched Sanctum", "rooms", "sanctum", { "legion", "acolyte", "colossus" }),
            Z("a4z7", "일식의 계단", "The Eclipse Stair", "rooms", "stair", { "acolyte", "voidhound", "voidarcher", "colossus" }),
            Z("a4z8", "일식의 제단", "Altar of the Eclipse", "rooms", "altar", { "legion", "acolyte", "colossus", "voidhound" }, { boss = "umbrael" }),
        },
        quests = {
            Q("a4q1", "kill", "a4z1", "재의 군단", "The Ashen Legion",
                "재의 평원에서 괴물 45마리를 처치하세요.", "Slay 45 monsters on the Cinder Flats.", { gold = 6000 }, { count = 45 }),
            Q("a4q2", "fetch", "a4z3", "태양의 파편", "Shard of the Sun",
                "흑요석 회랑의 상자에서 태양의 파편을 찾아오세요.", "Recover the Shard of the Sun from a chest in the Obsidian Galleries.", { skill = 1 },
                { item = { "태양의 파편", "Shard of the Sun" } }),
            Q("a4q3", "named", "a4z4", "광산 감독관", "The Pit Overseer",
                "잿더미 광산의 감독관 바르그를 처치하세요.", "Slay Overseer Varg in the Ashpit Mines.", { stat = 5 },
                { base = "legion", mods = { "burning", "stoneskin" }, target = { "감독관 바르그", "Overseer Varg" } }),
            Q("a4q4", "named", "a4z5", "공허의 전령", "Herald of the Void",
                "공허의 균열에서 전령 넥스를 처치하세요.", "Slay Nex in the Void Rift.", { gold = 9000, item = 3 },
                { base = "colossus", mods = { "burning", "shocking" }, target = { "공허의 전령 넥스", "Nex, Herald of the Void" } }),
            Q("a4q5", "kill", "a4z7", "계단의 수호자들", "Guardians of the Stair",
                "일식의 계단에서 괴물 55마리를 처치하세요.", "Slay 55 monsters on the Eclipse Stair.", { skill = 1 }, { count = 55 }),
            Q("a4q6", "boss", "a4z8", "꺼진 태양", "The Dead Sun",
                "일식의 제단에서 움브라엘을 처치하세요.", "Slay Umbrael at the Altar of the Eclipse.", { item = 4, gold = 15000 }, { boss = "umbrael" }),
        },
    },
    {
        name = { "제5막: 별 없는 봉우리", "Act V: The Starless Peak" },
        town = { name = { "별지기 야영지", "Stargazer Camp" }, tiles = "town_peak" },
        questNpc = { "별지기 일사", "Ilsa the Stargazer" }, vendorNpc = { "떠돌이 장인 도란", "Doran the Tinker" },
        zones = {
            Z("a5z1", "별 없는 비탈", "The Starless Slope", "field", "slope", { "starwraith", "swarmling", "marksman" }),
            Z("a5z2", "얼어붙은 폭포", "The Frozen Falls", "field", "falls", { "swarmling", "marksman", "gloomcharger" }, { pits = 2 }),
            Z("a5z3", "바람골", "Windscar Hollow", "cave", "windscar", { "starwraith", "swarmling", "hierophant" }),
            Z("a5z4", "무너진 관측소", "The Ruined Observatory", "rooms", "observatory", { "starwraith", "marksman", "hierophant", "titan" }),
            Z("a5z5", "공허 설원", "Voidsnow Fields", "field", "voidsnow", { "gloomcharger", "marksman", "titan" }),
            Z("a5z6", "심연 동굴", "Abyssal Hollows", "cave", "hollows", { "swarmling", "gloomcharger", "hierophant", "titan" }),
            Z("a5z7", "빛 없는 회랑", "The Lightless Halls", "rooms", "lightless", { "starwraith", "hierophant", "titan", "gloomcharger" }),
            Z("a5z8", "첫 불꽃의 정상", "Summit of the First Flame", "rooms", "summit", { "starwraith", "hierophant", "titan", "marksman" }, { boss = "nocturne" }),
        },
        quests = {
            Q("a5q1", "kill", "a5z1", "비탈을 오르다", "The Ascent",
                "별 없는 비탈에서 괴물 50마리를 처치하세요.", "Slay 50 monsters on the Starless Slope.", { gold = 20000 }, { count = 50 }),
            Q("a5q2", "fetch", "a5z2", "얼음 속의 별도", "The Frozen Star Chart",
                "얼어붙은 폭포의 상자에서 별 지도를 찾아오세요.", "Recover the star chart from a chest at the Frozen Falls.", { skill = 1 },
                { item = { "얼어붙은 별 지도", "Frozen Star Chart" } }),
            Q("a5q3", "named", "a5z4", "미친 천문학자", "The Mad Astronomer",
                "무너진 관측소의 천문학자 벨란을 처치하세요.", "Slay Velan the Astronomer in the Ruined Observatory.", { stat = 5 },
                { base = "hierophant", mods = { "shocking", "swift" }, target = { "천문학자 벨란", "Velan the Astronomer" } }),
            Q("a5q4", "kill", "a5z5", "공허 설원 횡단", "Crossing the Voidsnow",
                "공허 설원에서 괴물 60마리를 처치하세요.", "Slay 60 monsters in the Voidsnow Fields.", { gold = 30000, item = 4 }, { count = 60 }),
            Q("a5q5", "named", "a5z7", "빛을 지키던 자", "The Last Lightwarden",
                "빛 없는 회랑의 타락한 수호자 세렌을 처치하세요.", "Slay Seren the Fallen Warden in the Lightless Halls.", { skill = 1 },
                { base = "titan", mods = { "stoneskin", "vampiric" }, target = { "타락한 수호자 세렌", "Seren the Fallen Warden" } }),
            Q("a5q6", "boss", "a5z8", "첫 불꽃", "The First Flame",
                "정상에서 빛을 삼킨 자 녹턴을 처치하고 첫 불꽃을 되살리세요.", "Slay Nocturne the Light-Eater at the summit and rekindle the First Flame.",
                { item = 5, gold = 50000 }, { boss = "nocturne" }),
        },
    },
}
ns.FINAL_BOSS = "nocturne"

ns.ZONES, ns.QUESTS, ns.QUEST_ORDER, ns.ZONE_ORDER = {}, {}, {}, {}
ns.ALL_WAYS, ns.ALL_DONE = {}, {}
for ai, act in ipairs(ns.ACTS) do
    act.index = ai
    for zi, z in ipairs(act.zones) do
        z.act, z.index = ai, zi
        z.order = #ns.ZONE_ORDER + 1
        ns.ZONES[z.id] = z
        ns.ZONE_ORDER[z.order] = z
        ns.ALL_WAYS[z.id] = true
    end
    for qi, q in ipairs(act.quests) do
        q.act, q.index = ai, qi
        ns.QUESTS[q.id] = q
        ns.QUEST_ORDER[#ns.QUEST_ORDER + 1] = q.id
        ns.ALL_DONE[q.id] = 3
    end
end

---------------------------------------------------------------------------
-- Difficulty and shared formulas
---------------------------------------------------------------------------
-- Three campaign difficulties, then endless Abyss tiers (difficulty 4 = tier 1, and so on).
-- base / step give each zone's monster level from its place in the campaign.
ns.DIFFICULTIES = {
    { name = { "보통", "Normal" },  base = 1,  step = 1.13, res = 0,   hp = 1.0, dmg = 1.0,  xp = 1.0, mf = 0, packs = 0 },
    { name = { "숙련", "Veteran" }, base = 42, step = 0.72, res = -25, hp = 1.3, dmg = 1.15, xp = 1.1, mf = 0, packs = 2 },
    { name = { "고난", "Torment" }, base = 68, step = 0.62, res = -50, hp = 1.7, dmg = 1.3,  xp = 1.2, mf = 0, packs = 4 },
}
local abyssCache = {}
function ns.Difficulty(d)
    d = d or 1
    if d <= 3 then return ns.DIFFICULTIES[d] end
    local D = abyssCache[d]
    if not D then
        local t = d - 3
        D = {
            name = { "심연 " .. t .. "단계", "Abyss " .. t }, tier = t,
            base = 92 + 2 * t, step = 0.05, res = -50 - min(40, 2 * t),
            hp = 1.7 * 1.2 ^ t, dmg = 1.3 * 1.11 ^ t, xp = 1.2 + 0.1 * t, mf = 15 * t,
            packs = 5 + min(5, floor(t / 2)), abyss = true,
        }
        abyssCache[d] = D
    end
    return D
end

function ns.ZoneLevel(zone, difficulty)
    local D = ns.Difficulty(difficulty)
    return floor(D.base + D.step * (zone.order - 1))
end

function ns.MonsterLife(l)  return 25 + 12.5 * l + 1.25 * l * l end
function ns.MonsterDamage(l) return 4 + 2.2 * l + 0.05 * l * l end
function ns.MonsterXp(l)    return 10 + 5 * l + 0.5 * l * l end
function ns.WeaponDamage(l) return 4 + 1.9 * l + 0.035 * l * l end
function ns.ArmorValue(l)   return 5 + 2.4 * l + 0.02 * l * l end

-- Experience for the next level, expressed as a number of same-level kills that grows with level.
-- The last levels are a long haul on purpose: the cap is a goal for the endgame, not for the campaign.
function ns.KillsForLevel(l)
    local k = 14 + 5.4 * l + 0.6 * l * l
    if l > 90 then k = k + 900 * (l - 90) * (l - 90) end
    return k
end

function ns.XpForLevel(l)
    return floor(ns.MonsterXp(l) * ns.KillsForLevel(l))
end
