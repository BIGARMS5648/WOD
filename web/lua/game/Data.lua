-- Ashen Abyss: static game data (classes, skills, monsters, items, acts, quests).
local ADDON, ns = ...
local floor, min, max = math.floor, math.min, math.max

ns.MAX_LEVEL = 99
ns.INV_SIZE = 40        -- the most things the bags hold (forty small ones)
-- The bags are a grid, as Diablo II's: ten by four, and each thing takes its own room in it
-- (base -> columns, rows).
ns.BAG_W, ns.BAG_H = 10, 4
ns.ITEM_SIZE = {
    sword = { 1, 3 }, axe2h = { 2, 3 }, bow = { 2, 3 }, staff = { 1, 4 }, wand = { 1, 2 },
    shield = { 2, 2 }, tome = { 2, 2 }, quiver = { 2, 3 },
    helm = { 2, 2 }, chest = { 2, 3 }, gloves = { 2, 2 }, boots = { 2, 2 }, belt = { 2, 1 },
    amulet = { 1, 1 }, ring = { 1, 1 }, charm_s = { 1, 1 }, charm_l = { 1, 2 }, charm_g = { 1, 3 }, jewel = { 1, 1 },
}
ns.VAULT_SIZE = 240
ns.VAULT_PAGE = 60
-- The stash's tabs are grids too, ten by ten (as Diablo II Resurrected's), four of them; things
-- are laid out in them by size as they are in the bags.
ns.VAULT_W, ns.VAULT_H, ns.VAULT_TABS = 10, 10, 4
ns.MAX_POTIONS = 20
ns.RANK_POINTS = 3                  -- attribute points per Ascension rank (after the level cap)
ns.QUEST_XP = 0.25                  -- quest experience as a share of one level
ns.QUEST_GOLD_MUL = { 1, 2.5, 5 }   -- quest gold per difficulty

-- Item rarity (index 0..5), after Diablo II as the user's copy of the Namuwiki article lays it out:
-- low quality (grey, worn out and weaker), normal (white; superior is a normal item with a small
-- bonus, see Items.lua), magic (blue, one prefix and one suffix at most), rare (yellow, up to three
-- of each and a random name), crafted (orange: made at the crucible, never dropped), and at 5 the
-- named items, unique (gold) or set (green). Ethereal and socketed are properties of any of them,
-- and a white item that has either is shown grey.
ns.RARITY = {
    [0] = { name = { "저급", "Low Quality" }, hex = "9d9d9d", color = { 0.62, 0.62, 0.62 }, value = 0.4 },
    [1] = { name = { "일반", "Normal" },      hex = "ffffff", color = { 1, 1, 1 },          value = 1 },
    [2] = { name = { "마법", "Magic" },       hex = "6969ff", color = { 0.41, 0.41, 1 },    value = 2.2 },
    [3] = { name = { "희귀", "Rare" },        hex = "ffff64", color = { 1, 1, 0.39 },       value = 4.5 },
    [4] = { name = { "제작", "Crafted" },     hex = "ffa800", color = { 1, 0.66, 0 },       value = 6 },
    [5] = { name = { "고유", "Unique" },      hex = "c7b377", color = { 0.78, 0.70, 0.47 }, value = 25 },
}
ns.GREY_HEX, ns.GREY = "9d9d9d", { 0.62, 0.62, 0.62 }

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
        sprite = "hero_vanguard",
        base = { might = 22, agility = 14, vigor = 22, spirit = 8 },
        baseLife = 70, lifePerLevel = 18, lifePerVigor = 4,
        baseMana = 24, manaPerLevel = 1.5, manaPerSpirit = 1.5,
        dmgStat = "might", wtype = "melee", basic = "basic_melee",
        first = "v_strike",
        trees = { { name = { "강철", "Steel" } }, { name = { "격돌", "Onslaught" } }, { name = { "수호", "Bulwark" } } },
        statPlan = { might = 2, vigor = 2, agility = 1 },
        -- Auto-play's build: how strongly it favours each skill when spending points.
        skillPlan = { v_strike = 3, v_mastery = 2, v_whirl = 2.5, v_hide = 2, v_roar = 1, v_slam = 1.5, v_storm = 2.5,
                      v_twin = 0.2, v_bash = 0.2, v_break = 1, v_taunt = 0.3, v_undying = 1.5, v_thorn = 0.3, v_heavy = 1 },
        startWeapon = "sword", startOff = "shield",
    },
    ember = {
        name = { "잉걸술사", "Emberweaver" },
        desc = { "꺼져 가는 불씨를 엮어 원소를 다루는 술사. 강력하지만 연약합니다.",
                 "A caster who weaves dying embers into raw elements. Mighty but frail." },
        sprite = "hero_ember",
        base = { might = 8, agility = 12, vigor = 16, spirit = 28 },
        baseLife = 50, lifePerLevel = 12, lifePerVigor = 3,
        baseMana = 50, manaPerLevel = 4, manaPerSpirit = 2.5,
        dmgStat = "spirit", wtype = "magic", basic = "basic_magic",
        first = "e_bolt",
        trees = { { name = { "화염", "Flame" } }, { name = { "서리", "Rime" } }, { name = { "폭풍", "Tempest" } } },
        statPlan = { spirit = 3, vigor = 2 },
        skillPlan = { e_bolt = 3, e_attune = 2, e_wave = 0.5, e_ground = 0.5, e_star = 3, e_pyre = 2.5, e_rain = 2.5, e_sun = 1.5,
                      e_shard = 0.15, e_ring = 1, e_ward = 0.8, e_dart = 0.15, e_overload = 0.8 },
        startWeapon = "wand", startOff = "tome",
    },
    stalker = {
        name = { "추적자", "Stalker" },
        desc = { "활과 덫으로 먼 거리에서 적을 쓰러뜨리는 사냥꾼. 빠르고 치명적입니다.",
                 "A hunter who fells foes from afar with bow and snare. Swift and deadly." },
        sprite = "hero_stalker",
        base = { might = 12, agility = 26, vigor = 18, spirit = 10 },
        baseLife = 56, lifePerLevel = 14, lifePerVigor = 3.5,
        baseMana = 30, manaPerLevel = 2, manaPerSpirit = 1.8,
        dmgStat = "agility", wtype = "ranged", basic = "basic_ranged",
        first = "s_shot",
        trees = { { name = { "사격", "Marksmanship" } }, { name = { "덫과 독", "Snares" } }, { name = { "그림자", "Shadow" } } },
        statPlan = { agility = 3, vigor = 2 },
        skillPlan = { s_shot = 3, s_keen = 2, s_fan = 2.5, s_pierce = 1, s_rain = 2.5, s_rapid = 1, s_snipe = 1.5, s_storm = 1,
                      s_step = 0.1, s_light = 1, s_mark = 1, s_veil = 1, s_predator = 1.5 },
        startWeapon = "bow", startOff = "quiver",
    },
}

---------------------------------------------------------------------------
-- Skills. Every class has three trees. A skill sits on a tier (row 1..6, which sets the level
-- it needs: 1, 6, 12, 18, 24, 30) and in a column of its tree's grid.
--   mult(r)  weapon damage multiplier at rank r        mana(r)  cost
--   pre      skills that need at least one point first
--   syn      { skill = percent } more damage per point put into those skills
--   ai       how auto-play uses it (see Bot.lua)
---------------------------------------------------------------------------
local function lin(a, b) return function(r) return a + b * r end end
ns.SKILL_TIER_LEVEL = { 1, 6, 12, 18, 24, 30 }

ns.SKILLS = {
    basic_melee = { name = { "기본 공격", "Attack" }, kind = "melee", basic = true,
        mana = lin(0, 0), mult = lin(1, 0), element = "phys", reach = 1.7, arc = 0,
        desc = { "무기로 대상을 공격합니다.", "Strike the target with your weapon." } },
    basic_ranged = { name = { "기본 사격", "Shoot" }, kind = "proj", basic = true,
        mana = lin(0, 0), mult = lin(0.9, 0), element = "phys", speed = 16, range = 9.5, fx = "arrow",
        desc = { "화살을 한 발 쏩니다.", "Loose a single arrow." } },
    basic_magic = { name = { "불티", "Spark" }, kind = "proj", basic = true,
        mana = lin(0, 0), mult = lin(0.85, 0), element = "fire", speed = 13, range = 9.5, fx = "spark",
        desc = { "작은 불티를 던집니다.", "Flick a small spark." } },

    -----------------------------------------------------------------------
    -- Vanguard: Steel
    -----------------------------------------------------------------------
    v_strike = { class = "vanguard", tree = 1, row = 1, col = 1, name = { "가르기", "Rending Blow" }, ai = "single",
        kind = "melee", mana = lin(2, 0), mult = lin(1.5, 0.12), element = "phys", reach = 1.9, arc = 0.75,
        syn = { v_twin = 3, v_execute = 3 },
        desc = { "대상을 강하게 베고, 근처의 다른 적에게도 75%의 피해를 줍니다.",
                 "A heavy cut that also deals 75% damage to other foes nearby." } },
    v_mastery = { class = "vanguard", tree = 1, row = 1, col = 3, name = { "무기 숙련", "Weapon Mastery" },
        kind = "passive", passive = function(r) return { dmgPct = 4 * r, accPct = 4 * r, crit = 0.4 * r } end,
        desc = { "피해, 명중, 치명타 확률이 영구히 증가합니다.", "Permanently raises damage, accuracy and critical chance." } },
    v_twin = { class = "vanguard", tree = 1, row = 2, col = 1, name = { "연격", "Twin Cut" }, ai = "single",
        kind = "melee", mana = lin(4, 0.1), mult = lin(0.95, 0.075), hits = 2, element = "phys", reach = 1.9, arc = 0,
        pre = { "v_strike" }, syn = { v_strike = 3 },
        desc = { "눈 깜짝할 사이에 대상을 두 번 벱니다.", "Cut the target twice in a blink." } },
    v_whirl = { class = "vanguard", tree = 1, row = 3, col = 1, name = { "칼날 회오리", "Blade Cyclone" }, ai = "aoeSelf",
        kind = "spin", mana = lin(6, 0.25), mult = lin(1.1, 0.09), element = "phys", radius = 2.8,
        pre = { "v_twin" }, syn = { v_twin = 2, v_storm = 3 },
        desc = { "제자리에서 회전하며 주위의 모든 적을 벱니다.", "Spin in place, cutting every enemy around you." } },
    v_bleed = { class = "vanguard", tree = 1, row = 3, col = 2, name = { "깊은 상처", "Deep Wound" }, ai = "dot",
        kind = "melee", mana = lin(5, 0.1), mult = lin(1.0, 0.06), bleed = lin(1.6, 0.2), element = "phys", reach = 1.9, arc = 0,
        pre = { "v_strike" }, syn = { v_strike = 2 },
        desc = { "대상을 베어 4초 동안 피를 흘리게 합니다. 출혈은 저항으로 줄어들지 않습니다.",
                 "A cut that leaves the target bleeding for 4 seconds. Bleeding ignores resistances." } },
    v_execute = { class = "vanguard", tree = 1, row = 4, col = 2, name = { "처단", "Sunder" }, ai = "finisher",
        kind = "melee", mana = lin(7, 0.15), cd = 3, mult = lin(1.6, 0.14), execute = 0.35, element = "phys", reach = 2.0, arc = 0,
        pre = { "v_bleed" }, syn = { v_bleed = 3, v_strike = 2 },
        desc = { "강력한 일격. 생명력이 35% 아래인 적에게는 두 배의 피해를 줍니다.",
                 "A mighty blow that deals double damage to enemies below 35% life." } },
    v_frenzy = { class = "vanguard", tree = 1, row = 5, col = 3, name = { "전투 무아", "Battle Trance" }, ai = "buff",
        kind = "buff", mana = lin(10, 0), cd = 25, dur = 12,
        buff = function(r) return { haste = 15 + 2 * r, leech = 2 + 0.2 * r } end, pre = { "v_mastery" },
        desc = { "12초 동안 공격 속도가 오르고 입힌 피해로 생명력을 흡수합니다.",
                 "For 12 seconds you attack faster and leech life from your blows." } },
    v_storm = { class = "vanguard", tree = 1, row = 6, col = 1, name = { "강철 폭풍", "Steel Tempest" }, ai = "aoeSelf",
        kind = "spin", mana = lin(14, 0.4), cd = 6, mult = lin(1.5, 0.12), hits = 2, element = "phys", radius = 3.4,
        pre = { "v_whirl" }, syn = { v_whirl = 4 },
        desc = { "넓게 두 바퀴 휘둘러 주위의 모든 적을 두 번 벱니다.", "Two sweeping turns that cut everything around you twice." } },

    -- Vanguard: Onslaught
    v_bash = { class = "vanguard", tree = 2, row = 1, col = 2, name = { "방패 강타", "Shield Bash" }, ai = "stun",
        kind = "melee", mana = lin(3, 0), cd = 3, mult = lin(1.0, 0.07), stun = lin(0.6, 0.03), element = "phys", reach = 1.8, arc = 0,
        syn = { v_slam = 2 },
        desc = { "대상을 후려쳐 잠시 기절시킵니다.", "Slam the target and stun it briefly." } },
    v_charge = { class = "vanguard", tree = 2, row = 2, col = 1, name = { "돌파", "Breach" }, ai = "gap",
        kind = "charge", mana = lin(8, 0), cd = 6, range = 8, mult = lin(1.5, 0.12), element = "phys", radius = 1.7, stun = lin(1.0, 0),
        pre = { "v_bash" }, syn = { v_leap = 3 },
        desc = { "대상에게 돌진해 주변 적에게 피해를 주고 기절시킵니다.",
                 "Rush to the target, damaging and stunning enemies around it." } },
    v_heavy = { class = "vanguard", tree = 2, row = 2, col = 3, name = { "묵직한 손", "Heavy Hand" },
        kind = "passive", passive = function(r) return { critMultPct = 3 * r, dmgPct = 2 * r } end,
        desc = { "치명타 피해와 피해가 영구히 증가합니다.", "Permanently raises critical damage and damage." } },
    v_slam = { class = "vanguard", tree = 2, row = 3, col = 2, name = { "대지 분쇄", "Earthsplitter" }, ai = "aoeSelf",
        kind = "slam", mana = lin(12, 0.4), cd = 7, radius = 3.3, mult = lin(1.5, 0.13), element = "phys", stun = lin(1.2, 0),
        pre = { "v_bash" }, syn = { v_quake = 3, v_avalanche = 3 },
        desc = { "땅을 내리쳐 넓은 범위의 적에게 피해를 주고 기절시킵니다.",
                 "Smash the ground, damaging and stunning enemies in a wide area." } },
    v_leap = { class = "vanguard", tree = 2, row = 4, col = 1, name = { "도약 강타", "Vaulting Strike" }, ai = "gap",
        kind = "leap", mana = lin(10, 0.2), cd = 7, range = 8, radius = 2.4, mult = lin(1.4, 0.12), stun = lin(0.6, 0), element = "phys",
        pre = { "v_charge" }, syn = { v_charge = 3 },
        desc = { "지정한 곳으로 뛰어올라 착지 지점 주변을 내리칩니다. 물과 구덩이를 넘을 수 있습니다.",
                 "Vault to the chosen spot and strike everything around it. Clears water and chasms." } },
    v_quake = { class = "vanguard", tree = 2, row = 5, col = 2, name = { "지진파", "Tremor Line" }, ai = "aoeTarget",
        kind = "wave", mana = lin(14, 0.4), cd = 6, count = function(r) return 4 + floor(r / 10) end, step = 1.7, radius = 1.7, mult = lin(1.1, 0.10), element = "phys",
        pre = { "v_slam" }, syn = { v_slam = 3 },
        desc = { "땅을 가르는 충격파를 일직선으로 내보냅니다.", "Send a line of shockwaves tearing through the ground." } },
    v_avalanche = { class = "vanguard", tree = 2, row = 6, col = 2, name = { "산사태", "Avalanche" }, ai = "aoeTarget",
        kind = "meteor", mana = lin(20, 0.5), cd = 8, range = 9, radius = 3.2, delay = 0.8, mult = lin(2.4, 0.20), stun = lin(1.0, 0),
        element = "phys", pre = { "v_quake" }, syn = { v_quake = 3, v_slam = 2 },
        desc = { "바위 더미를 떨어뜨려 큰 범위의 적을 짓누르고 기절시킵니다.",
                 "Bring down a mass of rock that crushes and stuns a wide area." } },

    -- Vanguard: Bulwark
    v_hide = { class = "vanguard", tree = 3, row = 1, col = 1, name = { "무쇠 가죽", "Iron Hide" },
        kind = "passive", passive = function(r) return { armorPct = 8 * r, lifePct = 2 * r, block = 0.5 * r } end,
        desc = { "방어도, 최대 생명력, 방어 확률이 영구히 증가합니다.",
                 "Permanently raises armor, maximum life and block chance." } },
    v_roar = { class = "vanguard", tree = 3, row = 1, col = 3, name = { "결의의 함성", "Rallying Roar" }, ai = "buff",
        kind = "buff", mana = lin(10, 0), cd = 18, dur = 20,
        buff = function(r) return { dmgPct = 12 + 3 * r, armorPct = 20 + 4 * r } end,
        desc = { "20초 동안 피해와 방어도가 증가합니다.", "Raises your damage and armor for 20 seconds." } },
    v_taunt = { class = "vanguard", tree = 3, row = 2, col = 2, name = { "위압의 포효", "Daunting Shout" }, ai = "weaken",
        kind = "curse", mana = lin(8, 0), cd = 12, self = true, radius = 5, dur = 8, weak = lin(15, 1.5),
        desc = { "주위의 적을 위축시켜 8초 동안 주는 피해를 줄입니다.",
                 "Cow the enemies around you so they deal less damage for 8 seconds." } },
    v_thorn = { class = "vanguard", tree = 3, row = 3, col = 1, name = { "가시 갑주", "Thornmail" },
        kind = "passive", passive = function(r, L) return { thorns = floor((2 + L * 0.35) * r * 0.5), lifeRegen = 0.4 * r } end,
        pre = { "v_hide" },
        desc = { "근접 공격자에게 피해를 되돌려 주고 생명력 재생이 증가합니다. 되돌리는 피해는 레벨에 따라 커집니다.",
                 "Melee attackers take damage in return and you regenerate life faster. The damage grows with your level." } },
    v_guard = { class = "vanguard", tree = 3, row = 3, col = 3, name = { "방패 수호", "Shield Ward" }, ai = "guard",
        kind = "buff", mana = lin(8, 0), cd = 20, dur = 8,
        buff = function(r) return { block = 10 + r, dr = 10 + r } end, pre = { "v_roar" },
        desc = { "8초 동안 방어 확률이 오르고 받는 모든 피해가 줄어듭니다.",
                 "For 8 seconds you block more often and take less damage from everything." } },
    v_break = { class = "vanguard", tree = 3, row = 4, col = 2, name = { "파쇄의 외침", "Sundering Cry" }, ai = "expose",
        kind = "curse", mana = lin(10, 0), cd = 15, self = true, radius = 5, dur = 10, vuln = lin(12, 1.4),
        pre = { "v_taunt" },
        desc = { "주위 적의 방비를 무너뜨려 10초 동안 받는 피해를 늘립니다.",
                 "Break the guard of enemies around you so they take more damage for 10 seconds." } },
    v_undying = { class = "vanguard", tree = 3, row = 5, col = 1, name = { "불굴", "Unyielding" },
        kind = "passive", passive = function(r) return { lifePct = 2 * r, resAll = 1.5 * r } end, pre = { "v_thorn" },
        desc = { "최대 생명력과 모든 저항이 영구히 증가합니다.", "Permanently raises maximum life and all resistances." } },
    v_last = { class = "vanguard", tree = 3, row = 6, col = 3, name = { "최후의 보루", "Last Bastion" }, ai = "panic",
        kind = "buff", mana = lin(14, 0), cd = 45, dur = 8,
        buff = function(r) return { dr = 25 + 1.2 * r, armorPct = 50 + 5 * r, lifeRegen = 6 + 3 * r } end, pre = { "v_guard" },
        desc = { "8초 동안 받는 피해가 크게 줄고 생명력이 빠르게 재생됩니다.",
                 "For 8 seconds you take far less damage and regenerate life rapidly." } },

    -----------------------------------------------------------------------
    -- Emberweaver: Flame
    -----------------------------------------------------------------------
    e_bolt = { class = "ember", tree = 1, row = 1, col = 1, name = { "잉걸 화살", "Ember Bolt" }, ai = "single",
        kind = "proj", mana = lin(3, 0.2), mult = lin(1.2, 0.09), element = "fire", speed = 13, range = 10, splash = 1.3, fx = "firebolt",
        syn = { e_wave = 3, e_star = 3 },
        desc = { "터지며 주변에 피해를 주는 불덩이를 쏩니다.", "Hurl a bolt of fire that bursts on impact." } },
    e_attune = { class = "ember", tree = 1, row = 1, col = 3, name = { "잉걸 조율", "Ember Attunement" },
        kind = "passive", passive = function(r) return { elemPct = 4 * r, manaRegenPct = 6 * r, manaPct = 2 * r } end,
        desc = { "원소 피해, 마나 재생, 최대 마나가 영구히 증가합니다.",
                 "Permanently raises elemental damage, mana regeneration and maximum mana." } },
    e_wave = { class = "ember", tree = 1, row = 2, col = 1, name = { "화염 부채", "Flame Fan" }, ai = "multi",
        kind = "proj", mana = lin(6, 0.25), mult = lin(0.75, 0.06), element = "fire", speed = 14, range = 8, spread = 0.22,
        count = function(r) return min(7, 3 + floor(r / 5)) end, fx = "firebolt", pre = { "e_bolt" }, syn = { e_bolt = 3 },
        desc = { "여러 갈래의 불꽃을 부채꼴로 쏩니다.", "Throw a spread of flames." } },
    e_ground = { class = "ember", tree = 1, row = 3, col = 2, name = { "타오르는 대지", "Scorched Earth" }, ai = "aoeTarget",
        kind = "zone", mana = lin(10, 0.3), cd = 5, range = 8, radius = 2.6, dur = 5, mult = lin(0.4, 0.035), element = "fire",
        pre = { "e_wave" }, syn = { e_wave = 2, e_rain = 3 },
        desc = { "땅에 불을 놓아 5초 동안 그 위의 적을 태웁니다.", "Set the ground ablaze, burning enemies on it for 5 seconds." } },
    e_star = { class = "ember", tree = 1, row = 4, col = 1, name = { "별똥별", "Falling Star" }, ai = "aoeTarget",
        kind = "meteor", mana = lin(16, 0.5), cd = 3.5, range = 10, radius = 2.7, delay = 0.7, mult = lin(2.2, 0.18), element = "fire",
        pre = { "e_ground" }, syn = { e_bolt = 3, e_ground = 3 },
        desc = { "하늘에서 불타는 별을 떨어뜨려 큰 범위 피해를 줍니다.", "Call down a burning star that devastates an area." } },
    e_pyre = { class = "ember", tree = 1, row = 4, col = 3, name = { "화염 숙련", "Pyre Mastery" },
        kind = "passive", passive = function(r) return { firePct = 5 * r } end, pre = { "e_attune" },
        desc = { "화염 피해가 영구히 증가합니다.", "Permanently raises fire damage." } },
    e_rain = { class = "ember", tree = 1, row = 5, col = 2, name = { "불비", "Cinder Rain" }, ai = "aoeTarget",
        kind = "barrage", mana = lin(18, 0.5), cd = 5, range = 9, area = 3.5, radius = 1.5, over = 1.6, mult = lin(0.8, 0.07),
        count = function(r) return 6 + floor(r / 3) end, element = "fire", pre = { "e_star" }, syn = { e_star = 3, e_ground = 2 },
        desc = { "넓은 지역에 불덩이를 연달아 쏟아붓습니다.", "Rain a string of fireballs over a wide area." } },
    e_sun = { class = "ember", tree = 1, row = 6, col = 1, name = { "태양 폭발", "Sunburst" }, ai = "aoeSelf",
        kind = "nova", mana = lin(26, 0.6), cd = 9, radius = 5, mult = lin(2.0, 0.18), element = "fire",
        pre = { "e_rain" }, syn = { e_rain = 3, e_star = 2 },
        desc = { "몸에서 태양 같은 불길을 터뜨려 주위를 모두 태웁니다.", "Erupt in a blaze like a small sun, scorching everything around you." } },

    -- Emberweaver: Rime
    e_shard = { class = "ember", tree = 2, row = 1, col = 2, name = { "얼음 파편", "Ice Shard" }, ai = "single",
        kind = "proj", mana = lin(3, 0.2), mult = lin(1.0, 0.085), element = "cold", chill = 2, speed = 15, range = 10, fx = "ice",
        syn = { e_lance = 3, e_ring = 2 },
        desc = { "맞은 적을 느리게 하는 얼음 조각을 쏩니다.", "Fire a shard of ice that slows what it hits." } },
    e_ring = { class = "ember", tree = 2, row = 2, col = 1, name = { "서리 고리", "Rime Ring" }, ai = "aoeSelf",
        kind = "nova", mana = lin(8, 0.3), cd = 2.5, radius = 3.7, mult = lin(0.9, 0.08), element = "cold", chill = 3,
        pre = { "e_shard" }, syn = { e_shard = 2, e_zero = 3 },
        desc = { "냉기의 고리를 터뜨려 주위의 적을 얼리고 느리게 합니다.",
                 "Release a ring of frost that damages and chills nearby enemies." } },
    e_ward = { class = "ember", tree = 2, row = 2, col = 3, name = { "서리 수호", "Frost Ward" }, ai = "longbuff",
        kind = "buff", mana = lin(12, 0), cd = 10, dur = 120,
        buff = function(r) return { armorPct = 30 + 5 * r, resAll = 5 + r } end,
        desc = { "2분 동안 방어도와 모든 저항이 증가합니다.", "Raises armor and all resistances for 2 minutes." } },
    e_lance = { class = "ember", tree = 2, row = 3, col = 2, name = { "빙하 창", "Glacial Lance" }, ai = "line",
        kind = "proj", mana = lin(9, 0.3), cd = 1.5, mult = lin(1.5, 0.13), element = "cold", chill = 3, speed = 18, range = 11,
        pierceAll = true, fx = "ice", pre = { "e_shard" }, syn = { e_shard = 3 },
        desc = { "모든 적을 꿰뚫고 지나가는 얼음 창을 던집니다.", "Throw a lance of ice that passes through every enemy." } },
    e_blizzard = { class = "ember", tree = 2, row = 4, col = 1, name = { "눈보라", "Whiteout" }, ai = "aoeTarget",
        kind = "barrage", mana = lin(18, 0.5), cd = 6, range = 9, area = 3.8, radius = 1.5, over = 2.4, mult = lin(0.75, 0.065),
        count = function(r) return 7 + floor(r / 3) end, element = "cold", chill = 2, pre = { "e_ring" }, syn = { e_ring = 3, e_lance = 2 },
        desc = { "넓은 지역에 얼음 덩이를 쏟아 적을 얼리고 느리게 합니다.", "Pelt a wide area with ice, damaging and chilling enemies." } },
    e_rime = { class = "ember", tree = 2, row = 4, col = 3, name = { "냉기 숙련", "Rime Mastery" },
        kind = "passive", passive = function(r) return { coldPct = 5 * r } end, pre = { "e_ward" },
        desc = { "냉기 피해가 영구히 증가합니다.", "Permanently raises cold damage." } },
    e_orb = { class = "ember", tree = 2, row = 5, col = 2, name = { "서리 파수구", "Frost Sentinel" }, ai = "sentry",
        kind = "sentry", mana = lin(16, 0.3), cd = 10, range = 8, dur = 8, rate = 0.5, reach = 6, mult = lin(0.5, 0.045),
        element = "cold", chill = 1.5, speed = 15, fx = "ice", pre = { "e_lance" }, syn = { e_lance = 3 },
        desc = { "8초 동안 가까운 적에게 얼음 파편을 쏘는 구체를 세웁니다.", "Raise an orb that fires ice shards at nearby enemies for 8 seconds." } },
    e_zero = { class = "ember", tree = 2, row = 6, col = 1, name = { "절대 영도", "Absolute Zero" }, ai = "aoeSelf",
        kind = "nova", mana = lin(28, 0.6), cd = 12, radius = 4.5, mult = lin(1.6, 0.14), element = "cold", chill = 4, stun = lin(1.5, 0.05),
        pre = { "e_blizzard" }, syn = { e_blizzard = 3, e_ring = 2 },
        desc = { "주위의 모든 것을 얼려 붙여 큰 피해를 주고 움직이지 못하게 합니다.",
                 "Freeze everything around you solid, dealing heavy damage." } },

    -- Emberweaver: Tempest
    e_dart = { class = "ember", tree = 3, row = 1, col = 1, name = { "방전", "Static Dart" }, ai = "single",
        kind = "proj", mana = lin(3, 0.2), mult = lin(0.65, 0.055), element = "light", speed = 20, range = 10, spread = 0.1,
        count = function() return 2 end, fx = "spark", syn = { e_arc = 3 },
        desc = { "빠른 번개 화살 두 발을 쏩니다.", "Loose two quick darts of lightning." } },
    e_arc = { class = "ember", tree = 3, row = 2, col = 1, name = { "연쇄 섬광", "Arc Lash" }, ai = "multi",
        kind = "chain", mana = lin(7, 0.3), mult = lin(0.9, 0.07), element = "light", range = 9,
        jumps = function(r) return 3 + floor(r / 4) end, pre = { "e_dart" }, syn = { e_dart = 3, e_thunder = 3 },
        desc = { "적에서 적으로 튀는 번개를 내쏩니다.", "Lightning that leaps from enemy to enemy." } },
    e_step = { class = "ember", tree = 3, row = 2, col = 3, name = { "섬광 도약", "Flash Step" }, ai = "escape",
        kind = "blink", maxRank = 10, mana = lin(10, 0), range = 8, cd = function(r) return max(2, 6 - 0.4 * r) end,
        desc = { "지정한 위치로 순식간에 이동합니다.", "Instantly move to the chosen spot." } },
    e_overload = { class = "ember", tree = 3, row = 3, col = 2, name = { "과부하", "Overload" }, ai = "expose",
        kind = "curse", mana = lin(10, 0), cd = 12, self = true, radius = 5, dur = 8, vuln = lin(10, 1.3), pre = { "e_dart" },
        desc = { "주위의 적에게 전하를 걸어 8초 동안 받는 피해를 늘립니다.",
                 "Charge the enemies around you so they take more damage for 8 seconds." } },
    e_cell = { class = "ember", tree = 3, row = 4, col = 1, name = { "폭풍 구름", "Storm Cell" }, ai = "sentry",
        kind = "sentry", mana = lin(16, 0.3), cd = 10, range = 8, dur = 8, rate = 0.6, reach = 6, mult = lin(0.6, 0.05),
        element = "light", bolt = true, pre = { "e_arc" }, syn = { e_arc = 3 },
        desc = { "8초 동안 가까운 적에게 벼락을 내리는 구름을 부릅니다.", "Call a cloud that strikes nearby enemies with lightning for 8 seconds." } },
    e_tempest = { class = "ember", tree = 3, row = 4, col = 3, name = { "번개 숙련", "Tempest Mastery" },
        kind = "passive", passive = function(r) return { lightPct = 5 * r, crit = 0.3 * r } end, pre = { "e_step" },
        desc = { "번개 피해와 치명타 확률이 영구히 증가합니다.", "Permanently raises lightning damage and critical chance." } },
    e_thunder = { class = "ember", tree = 3, row = 5, col = 2, name = { "낙뢰", "Thunderclap" }, ai = "nuke",
        kind = "meteor", mana = lin(14, 0.4), cd = 2.5, range = 10, radius = 1.8, delay = 0.35, mult = lin(2.6, 0.22),
        stun = lin(0.5, 0), element = "light", pre = { "e_arc" }, syn = { e_arc = 3, e_dart = 2 },
        desc = { "대상에게 벼락을 내리꽂아 큰 피해를 주고 잠시 기절시킵니다.",
                 "Drop a thunderbolt on the target for heavy damage and a brief stun." } },
    e_maelstrom = { class = "ember", tree = 3, row = 6, col = 2, name = { "뇌우", "Maelstrom" }, ai = "aoeTarget",
        kind = "barrage", mana = lin(30, 0.6), cd = 10, range = 9, area = 5, radius = 1.3, over = 3, mult = lin(0.9, 0.08),
        count = function(r) return 10 + floor(r / 2) end, element = "light", pre = { "e_thunder" }, syn = { e_thunder = 3, e_cell = 2 },
        desc = { "넓은 지역에 벼락을 연달아 떨어뜨립니다.", "Hammer a wide area with strike after strike of lightning." } },

    -----------------------------------------------------------------------
    -- Stalker: Marksmanship
    -----------------------------------------------------------------------
    s_shot = { class = "stalker", tree = 1, row = 1, col = 1, name = { "속사", "Quick Shot" }, ai = "single",
        kind = "proj", mana = lin(1.5, 0), mult = lin(1.6, 0.12), element = "phys", speed = 17, range = 10, fx = "arrow", pierceBase = 50,
        syn = { s_pierce = 3, s_snipe = 3 },
        desc = { "빠르고 정확한 화살을 쏩니다. 50% 확률로 적을 꿰뚫고 뒤의 적까지 맞힙니다.",
                 "A fast, accurate arrow. 50% chance to pass through a foe and strike the one behind." } },
    s_keen = { class = "stalker", tree = 1, row = 1, col = 3, name = { "매의 눈", "Keen Eye" },
        kind = "passive", passive = function(r) return { crit = 0.8 * r, accPct = 4 * r, pierce = 4 * r } end,
        desc = { "치명타 확률, 명중, 관통 확률이 영구히 증가합니다.",
                 "Permanently raises critical chance, accuracy and pierce chance." } },
    s_fan = { class = "stalker", tree = 1, row = 2, col = 1, name = { "부채 사격", "Fan Volley" }, ai = "multi",
        kind = "proj", mana = lin(6, 0.25), mult = lin(0.7, 0.055), element = "phys", speed = 16, range = 9, spread = 0.16,
        count = function(r) return min(9, 3 + floor(r / 3)) end, fx = "arrow", pre = { "s_shot" }, syn = { s_shot = 2, s_rain = 3 },
        desc = { "여러 발의 화살을 부채꼴로 쏩니다.", "Loose a fan of arrows." } },
    s_pierce = { class = "stalker", tree = 1, row = 3, col = 2, name = { "관통 사격", "Lancing Shot" }, ai = "line",
        kind = "proj", mana = lin(6, 0.2), cd = 1.5, mult = lin(1.4, 0.12), element = "phys", speed = 20, range = 11, pierceAll = true,
        fx = "arrow", pre = { "s_shot" }, syn = { s_shot = 3 },
        desc = { "모든 적을 꿰뚫고 지나가는 화살을 쏩니다.", "An arrow that passes through every enemy in its path." } },
    s_rain = { class = "stalker", tree = 1, row = 4, col = 1, name = { "화살비", "Arrow Rain" }, ai = "aoeTarget",
        kind = "barrage", mana = lin(14, 0.4), cd = 5, range = 9, area = 3.6, radius = 1.3, over = 2, mult = lin(0.7, 0.06),
        count = function(r) return 8 + floor(r / 3) end, element = "phys", pre = { "s_fan" }, syn = { s_fan = 3 },
        desc = { "넓은 지역에 화살을 비처럼 쏟아붓습니다.", "Shower a wide area with arrows." } },
    s_rapid = { class = "stalker", tree = 1, row = 4, col = 3, name = { "연사", "Rapid Fire" }, ai = "buff",
        kind = "buff", mana = lin(10, 0), cd = 20, dur = 8, buff = function(r) return { haste = 25 + 3 * r } end, pre = { "s_keen" },
        desc = { "8초 동안 공격 속도가 크게 증가합니다.", "Greatly raises attack speed for 8 seconds." } },
    s_snipe = { class = "stalker", tree = 1, row = 5, col = 2, name = { "저격", "Deadeye" }, ai = "nuke",
        kind = "proj", mana = lin(12, 0.3), cd = 4, mult = lin(2.8, 0.24), critBonus = 100, element = "phys", speed = 26, range = 12,
        fx = "arrow", pre = { "s_pierce" }, syn = { s_pierce = 3, s_shot = 2 },
        desc = { "숨을 고르고 쏘는 한 발. 반드시 치명타로 적중합니다.", "One measured shot that always strikes critically." } },
    s_storm = { class = "stalker", tree = 1, row = 6, col = 1, name = { "폭풍 사격", "Stormvolley" }, ai = "aoeSelf",
        kind = "proj", mana = lin(22, 0.5), cd = 6, mult = lin(0.8, 0.07), element = "phys", speed = 16, range = 8, ring = true,
        count = function(r) return 14 + floor(r / 2) end, fx = "arrow", pre = { "s_rain" }, syn = { s_rain = 3, s_fan = 2 },
        desc = { "모든 방향으로 화살을 쏘아 냅니다.", "Loose arrows in every direction at once." } },

    -- Stalker: Snares
    s_caltrop = { class = "stalker", tree = 2, row = 1, col = 2, name = { "마름쇠", "Caltrops" }, ai = "zoneSelf",
        kind = "zone", mana = lin(5, 0), cd = 6, range = 0, radius = 2.4, dur = 6, slow = 0.4, mult = lin(0.25, 0.02), element = "phys",
        syn = { s_snare = 2 },
        desc = { "발밑에 마름쇠를 뿌려 밟는 적을 느리게 하고 상처를 입힙니다.",
                 "Scatter caltrops at your feet that slow and wound enemies crossing them." } },
    s_venom = { class = "stalker", tree = 2, row = 2, col = 1, name = { "맹독 화살", "Venom Dart" }, ai = "dot",
        kind = "proj", mana = lin(5, 0.2), mult = lin(0.6, 0.04), element = "phys", speed = 16, range = 10, poison = lin(2.2, 0.22),
        fx = "venom", syn = { s_cloud = 3, s_plague = 3 },
        desc = { "맞은 적을 4초 동안 중독시키는 화살을 쏩니다.", "An arrow that poisons its target for 4 seconds." } },
    s_snare = { class = "stalker", tree = 2, row = 2, col = 3, name = { "가시 덫", "Thornsnare" }, ai = "aoeTarget",
        kind = "zone", mana = lin(9, 0), cd = 8, range = 8, radius = 2.7, dur = 5, slow = 0.5, mult = lin(0.35, 0.03), element = "phys",
        pre = { "s_caltrop" }, syn = { s_caltrop = 2 },
        desc = { "가시 지대를 깔아 안의 적을 느리게 하고 지속 피해를 줍니다.",
                 "Lay a patch of thorns that slows and wounds enemies inside." } },
    s_cloud = { class = "stalker", tree = 2, row = 3, col = 1, name = { "독안개", "Miasma" }, ai = "aoeTarget",
        kind = "zone", mana = lin(10, 0.3), cd = 6, range = 8, radius = 2.8, dur = 6, mult = lin(0.45, 0.04), element = "poison",
        pre = { "s_venom" }, syn = { s_venom = 3 },
        desc = { "독안개를 피워 6초 동안 그 안의 적을 중독시킵니다.", "Raise a poison fog that sickens enemies inside it for 6 seconds." } },
    s_toxin = { class = "stalker", tree = 2, row = 3, col = 3, name = { "독 숙련", "Toxicology" },
        kind = "passive", passive = function(r) return { poisonPct = 6 * r } end,
        desc = { "독 피해가 영구히 증가합니다.", "Permanently raises poison damage." } },
    s_turret = { class = "stalker", tree = 2, row = 4, col = 2, name = { "쇠뇌 포탑", "Bolt Turret" }, ai = "sentry",
        kind = "sentry", mana = lin(14, 0.3), cd = 10, range = 8, dur = 10, rate = 0.45, reach = 7, mult = lin(0.55, 0.05),
        element = "phys", speed = 18, fx = "arrow", pre = { "s_snare" }, syn = { s_snare = 2, s_blast = 3 },
        desc = { "10초 동안 가까운 적에게 화살을 쏘는 쇠뇌를 설치합니다.", "Set a crossbow that shoots nearby enemies for 10 seconds." } },
    s_blast = { class = "stalker", tree = 2, row = 5, col = 2, name = { "폭발 덫", "Blast Trap" }, ai = "aoeTarget",
        kind = "meteor", mana = lin(14, 0.4), cd = 4, range = 9, radius = 2.8, delay = 0.9, mult = lin(2.4, 0.20), element = "fire",
        pre = { "s_turret" }, syn = { s_turret = 3 },
        desc = { "잠시 뒤 터지는 화약 덫을 던집니다.", "Throw a powder trap that goes off a moment later." } },
    s_plague = { class = "stalker", tree = 2, row = 6, col = 1, name = { "역병 화살", "Plague Volley" }, ai = "multi",
        kind = "proj", mana = lin(16, 0.4), cd = 3, mult = lin(0.5, 0.04), element = "phys", speed = 16, range = 10, spread = 0.14,
        count = function() return 5 end, splash = 1.6, poison = lin(2.6, 0.26), fx = "venom", pre = { "s_cloud" }, syn = { s_venom = 3, s_cloud = 3 },
        desc = { "터지며 주변까지 중독시키는 화살 다섯 발을 쏩니다.", "Five arrows that burst and poison everything nearby." } },

    -- Stalker: Shadow
    s_step = { class = "stalker", tree = 3, row = 1, col = 1, name = { "그림자 걸음", "Shadowstep" }, ai = "escape",
        kind = "blink", maxRank = 10, mana = lin(6, 0), range = 6, cd = function(r) return max(2, 5 - 0.3 * r) end,
        desc = { "가까운 곳으로 순식간에 이동합니다.", "Slip instantly to a nearby spot." } },
    s_light = { class = "stalker", tree = 3, row = 1, col = 3, name = { "가벼운 발", "Lightfoot" },
        kind = "passive", passive = function(r) return { evaPct = 5 * r, moveSpeed = r } end,
        desc = { "회피와 이동 속도가 영구히 증가합니다.", "Permanently raises evasion and movement speed." } },
    s_mark = { class = "stalker", tree = 3, row = 2, col = 2, name = { "사냥감 표식", "Quarry Mark" }, ai = "mark",
        kind = "curse", mana = lin(6, 0), cd = 8, range = 10, radius = 2.2, dur = 10, vuln = lin(14, 1.6),
        desc = { "대상과 그 주변 적에게 표식을 남겨 10초 동안 받는 피해를 늘립니다.",
                 "Mark the target and enemies beside it so they take more damage for 10 seconds." } },
    s_veil = { class = "stalker", tree = 3, row = 3, col = 1, name = { "황혼의 장막", "Dusk Veil" }, ai = "buff",
        kind = "buff", mana = lin(10, 0), cd = 20, dur = 10,
        buff = function(r) return { evaPct = 30 + 4 * r, moveSpeed = 20 + r, crit = 5 + r } end, pre = { "s_step" },
        desc = { "10초 동안 회피, 이동 속도, 치명타 확률이 증가합니다.",
                 "Raises evasion, movement speed and critical chance for 10 seconds." } },
    s_smoke = { class = "stalker", tree = 3, row = 3, col = 3, name = { "연막", "Smoke Bomb" }, ai = "weaken",
        kind = "curse", mana = lin(8, 0), cd = 14, self = true, radius = 4.5, dur = 6, weak = lin(20, 1.5), slow = 0.5, pre = { "s_light" },
        desc = { "연막을 터뜨려 주위의 적을 6초 동안 느리게 하고 주는 피해를 줄입니다.",
                 "Burst a smoke bomb that slows the enemies around you and cuts their damage for 6 seconds." } },
    s_blades = { class = "stalker", tree = 3, row = 4, col = 2, name = { "그림자 칼날", "Umbral Blades" }, ai = "aoeSelf",
        kind = "nova", mana = lin(9, 0.3), cd = 3, radius = 3.2, mult = lin(1.0, 0.09), element = "phys", pre = { "s_mark" },
        syn = { s_step = 3 },
        desc = { "사방으로 칼날을 던져 주위의 모든 적을 벱니다.", "Fling blades in every direction, cutting all enemies around you." } },
    s_predator = { class = "stalker", tree = 3, row = 5, col = 1, name = { "포식자", "Predator" },
        kind = "passive", passive = function(r) return { leech = 0.4 * r, critMultPct = 3 * r } end, pre = { "s_veil" },
        desc = { "생명력 흡수와 치명타 피해가 영구히 증가합니다.", "Permanently raises life leech and critical damage." } },
    s_focus = { class = "stalker", tree = 3, row = 5, col = 3, name = { "살의 집중", "Killer's Focus" }, ai = "burst",
        kind = "buff", mana = lin(12, 0), cd = 30, dur = 10,
        buff = function(r) return { crit = 10 + 1.5 * r, critMultPct = 20 + 3 * r } end, pre = { "s_smoke" },
        desc = { "10초 동안 치명타 확률과 치명타 피해가 크게 증가합니다.",
                 "Greatly raises critical chance and critical damage for 10 seconds." } },
    s_doom = { class = "stalker", tree = 3, row = 6, col = 2, name = { "죽음의 선고", "Death Sentence" }, ai = "mark",
        kind = "curse", mana = lin(14, 0), cd = 20, range = 10, radius = 1.6, dur = 8, vuln = lin(40, 3), pre = { "s_blades" },
        desc = { "대상에게 죽음을 선고해 8초 동안 받는 피해를 크게 늘립니다.",
                 "Pass sentence on the target so it takes far more damage for 8 seconds." } },
}
-- Called once every class and skill is defined (at the end of Classes.lua): names each skill and
-- lists each class's skills in tree order.
function ns.FinishSkills()
    for id, s in pairs(ns.SKILLS) do
        s.id = id
        s.maxRank = s.maxRank or 20
        s.req = s.row and ns.SKILL_TIER_LEVEL[s.row] or 1
    end
    for _, cid in ipairs(ns.CLASS_ORDER) do
        local cls = ns.CLASSES[cid]
        cls.id = cid
        cls.melee = (cls.wtype == "melee")
        cls.skills = {}
        for t = 1, 3 do
            local list = {}
            for _, s in pairs(ns.SKILLS) do
                if s.class == cid and s.tree == t then list[#list + 1] = s end
            end
            table.sort(list, function(a, b)
                if a.row ~= b.row then return a.row < b.row end
                return a.col < b.col
            end)
            cls.trees[t].skills = {}
            for _, s in ipairs(list) do
                cls.trees[t].skills[#cls.trees[t].skills + 1] = s.id
                cls.skills[#cls.skills + 1] = s.id
            end
        end
    end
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
    hulk     = { name = { "암초 거수", "Reef Hulk" }, hardy = true, sprite = "bear", scale = 1.05, tint = { 0.55, 0.85, 0.78 }, ai = "melee", hp = 2.6, dmg = 1.7, speed = 2.5, r = 0.56, atk = 1.8, xp = 2.2, pack = { 1, 2 } },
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
    colossus   = { name = { "흑요석 거상", "Obsidian Colossus" }, hardy = true, sprite = "minotaur", scale = 1.2, tint = { 0.6, 0.55, 0.7 }, ai = "melee", hp = 3.2, dmg = 2.0, speed = 2.4, r = 0.62, atk = 2.0, xp = 2.6, pack = { 1, 2 } },

    -- Act V: the Starless Peak
    starwraith   = { name = { "별빛 망령", "Starlit Wraith" }, sprite = "skeleton", tint = { 0.8, 0.7, 1 }, ai = "melee", element = "light", hp = 1.25, dmg = 1.15, speed = 3.5, r = 0.38, atk = 1.2, pack = { 3, 6 } },
    swarmling    = { name = { "공허 벌레떼", "Void Swarmling" }, sprite = "ant", scale = 0.7, tint = { 0.75, 0.6, 1 }, ai = "melee", hp = 0.5, dmg = 0.8, speed = 5.2, r = 0.28, atk = 0.85, xp = 0.6, pack = { 6, 9 } },
    marksman     = { name = { "봉우리 저격수", "Peak Marksman" }, sprite = "orc_archer", tint = { 0.7, 0.85, 1 }, ai = "ranged", element = "cold", chill = 0.6, hp = 0.9, dmg = 0.9, speed = 3.3, r = 0.36, atk = 1.8, range = 8.5, pack = { 2, 3 } },
    hierophant   = { name = { "심연 사제", "Abyss Hierophant" }, sprite = "cultist", tint = { 0.7, 0.6, 1 }, ai = "summoner", summon = "swarmling", element = "light", hp = 1.1, dmg = 1.0, speed = 3.0, r = 0.38, atk = 2.0, range = 8, xp = 1.8, pack = { 1, 2 } },
    gloomcharger = { name = { "어둠 돌격수", "Gloom Charger" }, sprite = "spider", scale = 1.3, tint = { 0.55, 0.6, 0.9 }, ai = "charger", hp = 1.15, dmg = 1.3, speed = 4.2, r = 0.4, atk = 1.15, pack = { 2, 4 } },
    titan        = { name = { "별 없는 거상", "Starless Titan" }, hardy = true, sprite = "minotaur", scale = 1.3, tint = { 0.7, 0.75, 1 }, ai = "melee", element = "cold", chill = 1.5, hp = 3.4, dmg = 2.1, speed = 2.5, r = 0.64, atk = 1.9, xp = 2.8, pack = { 1, 2 } },

    -- The Field of Oblivion (the hidden place): the Forgotten, in their hundreds.
    forgotten = { name = { "잊힌 자", "The Forgotten" }, sprite = "zombie", tint = { 0.85, 0.82, 0.95 }, ai = "melee", hp = 1.1, dmg = 1.1, speed = 3.6, r = 0.38, atk = 1.2, xp = 1.2, pack = { 5, 8 } },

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
-- How each creature looks: the pre-rendered creatures (Creatures.lua) replace most of
-- the older sheets. sprite, scale, tint (nil keeps the colours of the art).
do
    local LOOK = {
        drowned = { "c_zombie", 1.0, { 0.72, 0.95, 0.95 } }, crab = { "c_beetle", 0.85, { 1, 0.8, 0.65 } },
        hexer = { "c_medusa", 0.95, { 0.7, 0.9, 1 } }, hulk = { "c_reptile", 1.15, { 0.72, 0.95, 0.85 } },
        wolf = { "c_palespider", 0.8, { 0.8, 0.95, 1 } }, wight = { "c_icemummy", 1.0 },
        skitter = { "c_spider2", 1.0, { 0.75, 0.95, 1 } }, mauler = { "c_icebeast", 1.0 },
        shambler = { "c_ghoul", 1.0, { 0.78, 1, 0.6 } }, grub = { "c_beetle", 0.75, { 1, 0.95, 0.6 } },
        behemoth = { "c_hellbeast", 1.05, { 0.75, 0.95, 0.6 } },
        legion = { "c_halberd", 1.0, { 1, 0.72, 0.62 } }, cinderbat = { "c_firespider", 0.7 },
        voidhound = { "c_redspider", 1.0, { 0.8, 0.62, 1 } }, colossus = { "c_hellbeast", 1.2, { 0.62, 0.58, 0.72 } },
        starwraith = { "c_firemummy", 1.0, { 0.8, 0.75, 1 } }, swarmling = { "c_spider3", 0.65, { 0.8, 0.65, 1 } },
        hierophant = { "c_medusa", 1.0, { 0.78, 0.68, 1 } }, gloomcharger = { "c_palespider", 1.15, { 0.62, 0.66, 0.95 } },
        titan = { "c_icebeast", 1.25, { 0.72, 0.76, 1 } },
        brine = { "c_ichtian", 1.6, { 0.6, 0.95, 0.9 } }, jorn = { "c_icebeast", 1.55 },
        mykarr = { "c_redspider", 2.0, { 0.75, 1, 0.5 } }, umbrael = { "c_demon", 1.5 }, nocturne = { "c_demon", 1.8, { 0.62, 0.72, 1 } },
        forgotten = { "c_ghoul", 1.0, { 0.85, 0.82, 0.95 } },
    }
    for id, l in pairs(LOOK) do
        local m = ns.MONSTERS[id]
        if m then m.sprite, m.scale, m.tint = l[1], l[2], l[3] end
    end
end

ns.ELITE_MODS = {
    swift     = { name = { "쾌속", "Swift" } },
    burning   = { name = { "작열", "Burning" } },
    chilling  = { name = { "혹한", "Chilling" } },
    shocking  = { name = { "감전", "Shocking" } },
    thorned   = { name = { "가시", "Thorned" } },
    vampiric  = { name = { "흡혈", "Vampiric" } },
    stoneskin = { name = { "바위피부", "Stoneskin" } },
    frenzied  = { name = { "광란", "Frenzied" } },
    -- Auras (Diablo II's "aura enchanted"): the leader and the pack around it share them, or the
    -- hero suffers them within reach. Pack leaders only.
    aura_wrath   = { name = { "분노의 오라", "Wrathful" }, aura = "wrath", color = { 1, 0.35, 0.2 } },
    aura_zeal    = { name = { "광신의 오라", "Zealous" }, aura = "zeal", color = { 1, 0.8, 0.3 } },
    aura_doom    = { name = { "단죄의 오라", "Condemning" }, aura = "doom", color = { 0.7, 0.3, 1 } },
    aura_pyre    = { name = { "화염 오라", "Pyre-wreathed" }, aura = "pyre", color = { 1, 0.5, 0.15 } },
    aura_rime    = { name = { "서리 오라", "Rime-wreathed" }, aura = "rime", color = { 0.5, 0.8, 1 } },
    aura_storm   = { name = { "전격 오라", "Storm-wreathed" }, aura = "storm", color = { 1, 0.95, 0.4 } },
}
ns.ELITE_MOD_LIST = { "swift", "burning", "chilling", "shocking", "thorned", "vampiric", "stoneskin", "frenzied" }
ns.ELITE_AURA_LIST = { "aura_wrath", "aura_zeal", "aura_doom", "aura_pyre", "aura_rime", "aura_storm" }
ns.AURA_RADIUS = 6

---------------------------------------------------------------------------
-- Items
---------------------------------------------------------------------------
ns.EQUIP_SLOTS = { "weapon", "offhand", "helm", "chest", "gloves", "boots", "belt", "amulet", "ring1", "ring2" }
ns.SLOT_NAMES = {
    weapon = { "무기", "Weapon" }, offhand = { "보조", "Off-hand" }, helm = { "머리", "Head" },
    chest = { "몸통", "Chest" }, gloves = { "손", "Hands" }, boots = { "발", "Feet" },
    belt = { "허리", "Waist" }, amulet = { "목", "Neck" }, ring1 = { "반지", "Ring" }, ring2 = { "반지", "Ring" },
    ring = { "반지", "Ring" }, charm = { "부적", "Charm" }, jewel = { "주얼", "Jewel" },
}

ns.BASES = {
    sword  = { slot = "weapon", name = { "검", "Sword" }, dmg = 1.0, speed = 0.9, class = "vanguard", wtype = "melee" },
    axe2h  = { slot = "weapon", name = { "대도끼", "Greataxe" }, dmg = 1.6, speed = 1.2, twoHand = true, class = "vanguard", wtype = "melee" },
    bow    = { slot = "weapon", name = { "활", "Bow" }, dmg = 1.0, speed = 0.95, class = "stalker", wtype = "ranged" },
    staff  = { slot = "weapon", name = { "지팡이", "Staff" }, dmg = 1.55, speed = 1.15, twoHand = true, class = "ember", wtype = "magic" },
    wand   = { slot = "weapon", name = { "마법봉", "Wand" }, dmg = 1.0, speed = 0.9, class = "ember", wtype = "magic" },
    shield = { slot = "offhand", name = { "방패", "Shield" }, armor = 0.9, block = 15, class = "vanguard" },
    tome   = { slot = "offhand", name = { "마법서", "Tome" }, class = "ember", implicit = { "dmgPct", 8, 0.35 } },
    quiver = { slot = "offhand", name = { "화살통", "Quiver" }, class = "stalker", implicit = { "haste", 5, 0.12 } },
    helm   = { slot = "helm", name = { "투구", "Helm" }, armor = 0.6 },
    chest  = { slot = "chest", name = { "갑옷", "Armor" }, armor = 1.0 },
    gloves = { slot = "gloves", name = { "장갑", "Gloves" }, armor = 0.4 },
    boots  = { slot = "boots", name = { "장화", "Boots" }, armor = 0.4 },
    belt   = { slot = "belt", name = { "허리띠", "Belt" }, armor = 0.3 },
    amulet = { slot = "amulet", name = { "목걸이", "Amulet" } },
    ring   = { slot = "ring", name = { "반지", "Ring" } },
}
ns.BASE_LIST = { "sword", "axe2h", "bow", "staff", "wand", "shield", "tome", "quiver",
                 "helm", "chest", "gloves", "boots", "belt", "amulet", "ring" }
-- Charms (Diablo II's): never worn, they work from the bags. Always magic; the bigger the charm the
-- stronger its affixes (charm = share of the affix formula). A grand charm can carry +1 to one of
-- the class's skill trees. They are not in BASE_LIST: they come only from "good" drops.
ns.BASES.charm_s = { slot = "charm", name = { "작은 부적", "Small Charm" }, charm = 0.25 }
ns.BASES.charm_l = { slot = "charm", name = { "큰 부적", "Large Charm" }, charm = 0.4 }
ns.BASES.charm_g = { slot = "charm", name = { "대형 부적", "Grand Charm" }, charm = 0.6 }
ns.CHARM_BASES = { { "charm_s", 5 }, { "charm_l", 3 }, { "charm_g", 2 } }
ns.CHARM_CELLS = 18           -- auto-play keeps its best charms in at most this many bag cells (of 40)
-- Jewels (Diablo II's): set into a free socket of any gear, like a stone, they carry random magic
-- (one or two affixes) or rare (three or four, two of a side at most) affixes at half strength.
ns.BASES.jewel = { slot = "jewel", name = { "주얼", "Jewel" }, jewel = 0.5 }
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
    { id = "manaLeech", name = { "흡정의", "of Siphoning" }, slots = set(W, JEWEL, "gloves"), a = 1, b = 0.05, w = 4, minLvl = 6, fmt = { "피해의 %s%%만큼 마나 흡수", "%s%% of Damage Leeched as Mana" } },
    { id = "freeze",   name = { "동결의", "of Binding Ice" }, slots = set(W, "gloves", "quiver"), a = 3, b = 0.08, w = 2.5, minLvl = 15, fmt = { "적중 시 %s%% 확률로 1.5초 빙결", "%s%% chance on hit to freeze for 1.5s" } },
    { id = "moveSpeed",name = { "질풍의", "of the Gale" },   slots = set("boots"), a = 8, b = 0.3, w = 12, fmt = { "이동 속도 +%s%%", "+%s%% Movement Speed" } },
    { id = "mf",       name = { "행운의", "of Fortune" },    slots = set(JEWEL, "helm", "boots", "gloves"), a = 5, b = 0.5, w = 5, fmt = { "마법 아이템 발견 +%s%%", "+%s%% Magic Find" } },
    { id = "gf",       name = { "탐욕의", "of Avarice" },    slots = set(JEWEL, "belt", "boots"), a = 10, b = 1.2, w = 5, fmt = { "금화 획득량 +%s%%", "+%s%% Gold Find" } },
    { id = "lifeRegen",name = { "재생의", "of Mending" },    slots = set(ARMOR, JEWEL), a = 1, b = 0.12, w = 5, fmt = { "초당 생명력 재생 +%s", "+%s Life per Second" } },
    { id = "manaRegen",name = { "명상의", "of Clarity" },    slots = set(JEWEL, "helm", "tome", "staff", "wand"), a = 1, b = 0.06, w = 5, fmt = { "초당 마나 재생 +%s", "+%s Mana per Second" } },
    { id = "lifeOnKill", name = { "포식의", "of Feasting" }, slots = set(W, JEWEL, "belt"), a = 2, b = 0.5, w = 4, fmt = { "처치 시 생명력 +%s", "+%s Life per Kill" } },
    { id = "skills",   name = { "숙련의", "of Mastery" },    slots = set(W, "amulet", "helm", "tome"), a = 1, b = 0.02, w = 1.5, minLvl = 20, fixed = true, fmt = { "모든 기술 +%s", "+%s to All Skills" } },
    { id = "block",    name = { "철벽의", "of Warding" },    slots = set("shield"), a = 4, b = 0.15, w = 10, fmt = { "방어 확률 +%s%%", "+%s%% Block Chance" } },
    { id = "thorns",   name = { "가시의", "of Thorns" },     slots = set("chest", "shield", "belt"), a = 3, b = 1.2, w = 4, fmt = { "공격자에게 피해 %s", "%s Damage to Attackers" } },
    -- Rarer lines, most of them only on better gear.
    { id = "sunder",   pre = true, name = { "분쇄의", "Sundering" }, slots = W, a = 2, b = 0.06, w = 2.5, minLvl = 24, fmt = { "적중 시 %s%% 확률로 분쇄", "%s%% chance on hit to sunder" } },
    { id = "pen",      pre = true, name = { "꿰뚫는", "Piercing" },   slots = set(W, "amulet", "tome"), a = 2, b = 0.07, w = 2.5, minLvl = 30, fmt = { "적의 원소 저항 %s%% 무시", "Ignores %s%% of Enemy Elemental Resistance" } },
    { id = "lifeOnHit",pre = true, name = { "굶주린", "Hungering" },  slots = set(W, "ring"), a = 1, b = 0.07, w = 3, minLvl = 8, fmt = { "적중 시 생명력 +%s", "+%s Life per Hit" } },
    { id = "recovery", name = { "균형의", "of Balance" },     slots = set("boots", "belt", "chest", "shield"), a = 8, b = 0.5, w = 4, minLvl = 6, fmt = { "경직 회복 +%s%%", "+%s%% Stagger Recovery" } },
    { id = "cdr",      name = { "되울림의", "of Echoes" },    slots = set("amulet", "helm", "tome", "staff", "wand"), a = 3, b = 0.06, w = 2.5, minLvl = 18, fmt = { "재사용 대기시간 -%s%%", "-%s%% Cooldowns" } },
    { id = "potionPct",name = { "약초꾼의", "of the Herbalist" }, slots = set("belt"), a = 10, b = 0.4, w = 6, fmt = { "물약 효과 +%s%%", "+%s%% Potion Effect" } },
    { id = "slayDead", name = { "묘지기의", "of the Gravewarden" }, slots = set(W, "amulet", "gloves"), a = 8, b = 0.5, w = 2, minLvl = 5, fmt = { "망자에게 주는 피해 +%s%%", "+%s%% Damage to the Dead" } },
    { id = "slayFiend",name = { "퇴마의", "of Banishing" },     slots = set(W, "amulet", "gloves"), a = 8, b = 0.5, w = 2, minLvl = 5, fmt = { "악마에게 주는 피해 +%s%%", "+%s%% Damage to Fiends" } },
    { id = "slayBeast",name = { "사냥꾼의", "of the Huntsman" }, slots = set(W, "amulet", "gloves"), a = 8, b = 0.5, w = 2, minLvl = 5, fmt = { "짐승에게 주는 피해 +%s%%", "+%s%% Damage to Beasts" } },
    { id = "slayFolk", name = { "집행자의", "of the Headsman" }, slots = set(W, "amulet", "gloves"), a = 8, b = 0.5, w = 2, minLvl = 5, fmt = { "약탈자에게 주는 피해 +%s%%", "+%s%% Damage to Marauders" } },
    { id = "stagger",  name = { "뒤흔드는", "of Reeling" },   slots = set("sword", "axe2h", "gloves"), a = 4, b = 0.12, w = 3, minLvl = 12, fmt = { "근접 적중 시 %s%% 확률로 적을 비틀거리게 함", "%s%% chance for melee hits to stagger" } },
}
ns.AFFIX_BY_ID = {}
for _, a in ipairs(ns.AFFIXES) do ns.AFFIX_BY_ID[a.id] = a end
-- What charms can carry: life, mana, resistances, attributes, accuracy, damage, magic and gold find
-- and speed, as Diablo II's small, large and grand charms do.
for _, id in ipairs({ "life", "mana", "resFire", "resCold", "resLight", "resPoison", "acc", "flatDmg", "addFire",
    "addCold", "addLight", "addPoison", "mf", "gf", "moveSpeed", "might", "agility", "vigor", "spirit" }) do
    local slots = ns.AFFIX_BY_ID[id].slots
    slots.charm_s, slots.charm_l, slots.charm_g = 1, 1, 1
end
for _, id in ipairs({ "dmgPct", "flatDmg", "addFire", "addCold", "addLight", "addPoison", "life", "mana", "resFire",
    "resCold", "resLight", "resPoison", "resAll", "might", "agility", "vigor", "spirit", "acc", "haste", "mf" }) do
    ns.AFFIX_BY_ID[id].slots.jewel = 1
end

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

-- Random names for rare and crafted items: one word from each list.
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
-- The Sealed Chamber's own prize, found nowhere else (as Diablo II's Uber Tristram has its torch):
-- a grand charm with all four attributes, all resistances and one to three to all skills. Its
-- numbers are rolled each time; only one carried counts.
ns.SEAL_EMBER = { id = "sealember", base = "charm_g", name = { "봉인의 불씨", "Ember of the Seals" },
    stats = { might = 0.4, agility = 0.4, vigor = 0.4, spirit = 0.4, resAll = 0.8 } }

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
    -- The wider armoury: every kind of gear has several, found from the first act to the last.
    { id = "tidecutter", base = "sword", name = { "물결 가르는 칼", "Tidecutter" }, minLvl = 14,
      stats = { dmgPct = 1.4, addCold = 1.8, haste = 1.3 }, flat = { chillOnHit = 2 } },
    { id = "brokenoath", base = "sword", name = { "깨진 맹세", "Broken Oath" }, minLvl = 24,
      stats = { dmgPct = 1.6, crit = 1.5, might = 1.3 }, flat = { lowLifeDmg = 40 } },
    { id = "kingsrest", base = "sword", name = { "왕의 안식", "King's Rest" }, minLvl = 55,
      stats = { dmgPct = 1.9, leech = 1.6, might = 1.7 }, flat = { eliteDmg = 30, tree1 = 2 } },
    { id = "unfading", base = "sword", name = { "꺼지지 않는 빛", "Unfading Light" }, minLvl = 70,
      stats = { dmgPct = 2.0, addFire = 2.2, crit = 1.5 }, flat = { skills = 2, barrierOnKill = 4 } },
    { id = "gravedigger", base = "axe2h", name = { "무덤 파는 도끼", "Gravedigger" }, minLvl = 8,
      stats = { dmgPct = 1.4, lifeOnKill = 2.0, vigor = 1.3 }, flat = { execute = 8 } },
    { id = "stormsplitter", base = "axe2h", name = { "폭풍 쪼개는 날", "Stormsplitter" }, minLvl = 28,
      stats = { dmgPct = 1.6, addLight = 2.4, might = 1.3 }, flat = { boltOnHit = 25 } },
    { id = "mountainfall", base = "axe2h", name = { "산을 무너뜨린 것", "Mountainfall" }, minLvl = 60,
      stats = { dmgPct = 2.1, might = 2.0 }, flat = { sunder = 20, stagger = 40 } },
    { id = "bellringer", base = "mace", name = { "종지기", "Bellringer" }, minLvl = 6,
      stats = { dmgPct = 1.4, might = 1.4, life = 1.2 }, flat = { stunOnHit = 12 } },
    { id = "penance", base = "mace", name = { "참회", "Penance" }, minLvl = 20,
      stats = { dmgPct = 1.5, life = 1.5, resAll = 1.3 }, flat = { auraPct = 25 } },
    { id = "cindermaul", base = "mace", name = { "잿불 망치", "Cinder Maul" }, minLvl = 34,
      stats = { dmgPct = 1.6, addFire = 2.4, might = 1.5 }, flat = { explodeOnKill = 12 } },
    { id = "finalverdict", base = "mace", name = { "마지막 판결", "Final Verdict" }, minLvl = 58,
      stats = { dmgPct = 1.9, crit = 1.5, acc = 1.6 }, flat = { skills = 2, eliteDmg = 25 } },
    { id = "mirrorwall", base = "shield", name = { "거울 벽", "Mirrorwall" }, minLvl = 22,
      stats = { armorPct = 1.7, block = 1.5, resAll = 1.5 }, flat = { reflectPct = 30 } },
    { id = "wavebreaker", base = "shield", name = { "파도막이", "Wavebreaker" }, minLvl = 32,
      stats = { armorPct = 1.8, life = 1.8, resCold = 2.0, block = 1.5 }, flat = { recovery = 50 } },
    { id = "oathward", base = "shield", name = { "서약의 벽", "Oathward" }, minLvl = 62,
      stats = { armorPct = 2.0, block = 1.8, life = 1.8 }, flat = { maxRes = 5, dr = 5, auraPct = 15 } },
    { id = "gullwing", base = "bow", name = { "갈매기 날개", "Gullwing" }, minLvl = 5,
      stats = { dmgPct = 1.3, haste = 1.5, agility = 1.4 }, flat = { fullLifeDmg = 35 } },
    { id = "hollowstring", base = "bow", name = { "빈 시위", "Hollowstring" }, minLvl = 38,
      stats = { dmgPct = 1.7, crit = 1.7, agility = 1.5 }, flat = { critMultPct = 30 } },
    { id = "skyrender", base = "bow", name = { "하늘 가르기", "Skyrender" }, minLvl = 60,
      stats = { dmgPct = 1.9, addLight = 2.4, haste = 1.5 }, flat = { extraProj = 2, pierce = 30 } },
    { id = "nettlecase", base = "quiver", name = { "쐐기풀 화살통", "Nettlecase" }, minLvl = 20,
      stats = { addPoison = 2.2, haste = 1.4, agility = 1.4 }, flat = { poisonPct = 25 } },
    { id = "farsight", base = "quiver", name = { "먼눈 화살통", "Farsight Quiver" }, minLvl = 52,
      stats = { crit = 1.8, acc = 2.0, agility = 1.6 }, flat = { eliteDmg = 25, tree1 = 2 } },
    { id = "driftwood", base = "staff", name = { "표류목 지팡이", "Driftwood Staff" }, minLvl = 6,
      stats = { dmgPct = 1.3, mana = 1.6, manaRegen = 1.5 }, flat = { cdr = 10 } },
    { id = "boneharp", base = "staff", name = { "뼈 하프", "Boneharp" }, minLvl = 26,
      stats = { dmgPct = 1.5, mana = 1.6, spirit = 1.5 }, flat = { minionPct = 40, minionCap = 1 } },
    { id = "rimespire", base = "staff", name = { "서리 첨탑", "Rimespire" }, minLvl = 48,
      stats = { dmgPct = 1.7, addCold = 2.6, crit = 1.4 }, flat = { coldPct = 30, pen = 12 } },
    { id = "worldroot", base = "staff", name = { "세계의 뿌리", "Worldroot" }, minLvl = 66,
      stats = { dmgPct = 1.9, mana = 2.0, life = 1.8 }, flat = { skills = 3, elemPct = 20 } },
    { id = "saltglass", base = "wand", name = { "소금 유리 봉", "Saltglass Wand" }, minLvl = 16,
      stats = { dmgPct = 1.4, addLight = 2.0, crit = 1.4 }, flat = { lightPct = 20 } },
    { id = "gravewhisper", base = "wand", name = { "무덤의 속삭임", "Gravewhisper" }, minLvl = 30,
      stats = { dmgPct = 1.5, mana = 1.5, spirit = 1.5 }, flat = { minionHaste = 25, tree3 = 2 } },
    { id = "thawless", base = "wand", name = { "녹지 않는 것", "The Thawless" }, minLvl = 40,
      stats = { dmgPct = 1.6, addCold = 2.4, spirit = 1.5 }, flat = { chillOnHit = 2, pen = 10 } },
    { id = "tidebook", base = "tome", name = { "조수의 서", "Tidebook" }, minLvl = 24,
      stats = { mana = 1.8, manaRegen = 1.8, spirit = 1.4 }, flat = { cdr = 12, potionPct = 30 } },
    { id = "blackledger", base = "tome", name = { "검은 장부", "The Black Ledger" }, minLvl = 56,
      stats = { spirit = 1.9, mana = 1.8 }, flat = { skills = 2, pen = 10, minionPct = 25 } },
    { id = "gutterfang", base = "dagger", name = { "뒷골목 송곳니", "Gutterfang" }, minLvl = 5,
      stats = { dmgPct = 1.3, addPoison = 1.8, agility = 1.4 }, flat = { lifeOnHit = 3 } },
    { id = "quietus", base = "dagger", name = { "고요", "Quietus" }, minLvl = 18,
      stats = { dmgPct = 1.5, crit = 1.7, agility = 1.4 }, flat = { fullLifeDmg = 50 } },
    { id = "moonsliver", base = "dagger", name = { "달 조각", "Moonsliver" }, minLvl = 32,
      stats = { dmgPct = 1.6, haste = 1.6, leech = 1.5 }, flat = { killHaste = 20 } },
    { id = "marrowseeker", base = "dagger", name = { "골수 찾는 칼", "Marrowseeker" }, minLvl = 46,
      stats = { dmgPct = 1.8, crit = 1.8, acc = 1.6 }, flat = { critMultPct = 35, execute = 10 } },
    { id = "finalwhisper", base = "dagger", name = { "마지막 속삭임", "Final Whisper" }, minLvl = 64,
      stats = { dmgPct = 2.0, addPoison = 2.6, haste = 1.5 }, flat = { skills = 2, poisonPct = 30 } },
    { id = "sidewinder", base = "offblade", name = { "옆구리 칼", "Sidewinder" }, minLvl = 10,
      stats = { crit = 1.5, haste = 1.3, agility = 1.4 }, flat = { evaPct = 15 } },
    { id = "flenser", base = "offblade", name = { "살 바르는 칼", "Flenser" }, minLvl = 28,
      stats = { crit = 1.6, flatDmg = 1.8, leech = 1.4 }, flat = { sunder = 8 } },
    { id = "twilightedge", base = "offblade", name = { "땅거미", "Twilight Edge" }, minLvl = 50,
      stats = { crit = 1.8, haste = 1.5, agility = 1.6 }, flat = { tree2 = 2, killHaste = 15 } },
    { id = "keepershelm", base = "helm", name = { "등대지기의 투구", "Keeper's Helm" }, minLvl = 7,
      stats = { life = 1.4, armorPct = 1.4, resLight = 1.6 }, flat = { xpPct = 8 } },
    { id = "browband", base = "helm", name = { "현자의 이마띠", "Sage's Browband" }, minLvl = 22,
      stats = { mana = 1.8, manaRegen = 1.6, spirit = 1.4 }, flat = { cdr = 10, skills = 1 } },
    { id = "ironjaw", base = "helm", name = { "무쇠 턱", "Ironjaw" }, minLvl = 40,
      stats = { armorPct = 1.8, life = 1.8, vigor = 1.5 }, flat = { recovery = 60, dr = 4 } },
    { id = "crownofash", base = "helm", name = { "재의 왕관", "Crown of Ash" }, minLvl = 65,
      stats = { life = 1.8, resAll = 1.6, mana = 1.5 }, flat = { skills = 2, maxRes = 4 } },
    { id = "sailcloth", base = "chest", name = { "돛천 갑옷", "Sailcloth Coat" }, minLvl = 5,
      stats = { eva = 1.6, life = 1.4, moveSpeed = 0.6 }, flat = { goldOnHit = 8 } },
    { id = "ribcage", base = "chest", name = { "갈비 우리", "The Ribcage" }, minLvl = 25,
      stats = { life = 1.8, armorPct = 1.5, thorns = 2.0 }, flat = { minionPct = 30, lifePct = 8 } },
    { id = "stormcoat", base = "chest", name = { "폭풍 외투", "Stormcoat" }, minLvl = 34,
      stats = { eva = 1.8, life = 1.6, resLight = 2.0 }, flat = { boltOnHit = 10, moveSpeed = 8 } },
    { id = "abysshide", base = "chest", name = { "심연 가죽", "Abysshide" }, minLvl = 60,
      stats = { life = 2.2, armorPct = 1.8, resAll = 1.6 }, flat = { dr = 6, barrierOnKill = 5 } },
    { id = "cutpurse", base = "gloves", name = { "소매치기 장갑", "Cutpurse Gloves" }, minLvl = 12,
      stats = { haste = 1.4, mf = 1.6, gf = 1.8 }, flat = { goldOnHit = 12 } },
    { id = "frostbite", base = "gloves", name = { "동상", "Frostbite" }, minLvl = 26,
      stats = { haste = 1.5, addCold = 2.0, crit = 1.4 }, flat = { chillOnHit = 1, coldPct = 15 } },
    { id = "stranglers", base = "gloves", name = { "목 조르는 손", "Stranglers" }, minLvl = 52,
      stats = { haste = 1.7, crit = 1.6, flatDmg = 2.0 }, flat = { eliteDmg = 20, lifeOnHit = 6 } },
    { id = "mudlarks", base = "boots", name = { "갯벌 장화", "Mudlarks" }, minLvl = 10,
      stats = { moveSpeed = 1.5, life = 1.4, resPoison = 1.8 }, flat = { recovery = 40 } },
    { id = "emberstep", base = "boots", name = { "불씨 걸음", "Emberstep" }, minLvl = 24,
      stats = { moveSpeed = 1.6, resFire = 2.0, life = 1.4 }, flat = { firePct = 20 } },
    { id = "nightrunners", base = "boots", name = { "밤길", "Nightrunners" }, minLvl = 48,
      stats = { moveSpeed = 1.8, eva = 2.0, agility = 1.5 }, flat = { evaPct = 20, killHaste = 10 } },
    { id = "alchemist", base = "belt", name = { "연금술사의 띠", "Alchemist's Sash" }, minLvl = 9,
      stats = { life = 1.5, mana = 1.5, lifeRegen = 1.8 }, flat = { potionPct = 60 } },
    { id = "chainlink", base = "belt", name = { "사슬 고리", "Chainlink" }, minLvl = 28,
      stats = { life = 1.7, armorPct = 1.5, might = 1.5 }, flat = { stagger = 20, recovery = 30 } },
    { id = "hungerknot", base = "belt", name = { "굶주림의 매듭", "Hungerknot" }, minLvl = 54,
      stats = { life = 1.9, lifeOnKill = 2.4, vigor = 1.7 }, flat = { lifePct = 10, lowLifeDmg = 30 } },
    { id = "seaglass", base = "amulet", name = { "바다유리 목걸이", "Seaglass Pendant" }, minLvl = 6,
      stats = { mana = 1.4, resCold = 1.6, life = 1.3 }, flat = { allStats = 5 } },
    { id = "wolftooth", base = "amulet", name = { "늑대 이빨", "Wolftooth" }, minLvl = 20,
      stats = { crit = 1.5, flatDmg = 1.6, life = 1.4 }, flat = { minionPct = 25, minionHaste = 10 } },
    { id = "thirdeye", base = "amulet", name = { "세 번째 눈", "The Third Eye" }, minLvl = 44,
      stats = { crit = 1.6, acc = 2.0, mana = 1.5 }, flat = { pen = 12, skills = 1 } },
    { id = "heartofash", base = "amulet", name = { "재의 심장", "Heart of Ash" }, minLvl = 68,
      stats = { life = 1.8, resAll = 1.8, mana = 1.6 }, flat = { skills = 2, maxRes = 5, xpPct = 5 } },
    { id = "saltband", base = "ring", name = { "소금 반지", "Salt Band" }, minLvl = 5,
      stats = { life = 1.3, resPoison = 1.5, flatDmg = 1.3 }, flat = { potionPct = 25 } },
    { id = "gamblers", base = "ring", name = { "노름꾼의 반지", "Gambler's Ring" }, minLvl = 14,
      stats = { mf = 1.8, gf = 2.0, crit = 1.3 }, flat = { goldOnHit = 10 } },
    { id = "bloodpact", base = "ring", name = { "피의 계약", "Blood Pact" }, minLvl = 30,
      stats = { leech = 1.8, life = 1.5, flatDmg = 1.6 }, flat = { lowLifeDmg = 30 } },
    { id = "hollowband", base = "ring", name = { "텅 빈 고리", "Hollow Band" }, minLvl = 42,
      stats = { crit = 1.6, haste = 1.3, mana = 1.4 }, flat = { cdr = 10, pen = 8 } },
    { id = "kingsseal", base = "ring", name = { "왕의 옥새", "The King's Seal" }, minLvl = 60,
      stats = { resAll = 1.8, flatDmg = 2.0, life = 1.6 }, flat = { allStats = 12, eliteDmg = 15 } },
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
-- More sets: one more for every way of fighting, then the great five-piece sets of the late game.
local function addSet(id, def) ns.SETS[id] = def end
addSet("oathsworn", { name = { "맹세의 기사단", "The Oathsworn" }, minLvl = 20, class = "vanguard",
    pieces = {
        { base = "mace",   name = { "기사단의 철퇴", "Oathsworn Mace" },      stats = { dmgPct = 1.5, might = 1.5, life = 1.3 } },
        { base = "shield", name = { "기사단의 방패", "Oathsworn Shield" },    stats = { block = 1.5, armorPct = 1.5, resAll = 1.3 } },
        { base = "helm",   name = { "기사단의 투구", "Oathsworn Helm" },      stats = { life = 1.5, armorPct = 1.4, mana = 1.3 } },
        { base = "chest",  name = { "기사단의 갑주", "Oathsworn Plate" },     stats = { life = 1.7, armorPct = 1.6, vigor = 1.4 } },
    },
    bonus = { [2] = { auraPct = 25, resAll = 10 }, [3] = { lifePct = 15, block = 8, dr = 4 }, [4] = { skills = 2, auraPct = 30, dmgPct = 30 } } })
addSet("marrowking", { name = { "뼈의 왕", "The Marrow King" }, minLvl = 22, class = "ember",
    pieces = {
        { base = "wand",   name = { "뼈의 왕의 홀", "Marrow King's Sceptre" },  stats = { dmgPct = 1.4, mana = 1.5, spirit = 1.5 } },
        { base = "tome",   name = { "뼈의 왕의 명부", "Marrow King's Roll" },   stats = { mana = 1.6, manaRegen = 1.5, spirit = 1.4 } },
        { base = "chest",  name = { "뼈의 왕의 수의", "Marrow King's Shroud" }, stats = { life = 1.7, armorPct = 1.4, resAll = 1.3 } },
        { base = "amulet", name = { "뼈의 왕의 인장", "Marrow King's Seal" },   stats = { mana = 1.5, life = 1.4, crit = 1.3 } },
    },
    bonus = { [2] = { minionPct = 30 }, [3] = { minionCap = 1, minionHaste = 20 }, [4] = { skills = 2, minionPct = 50, manaPct = 20 } } })
addSet("stormherald", { name = { "폭풍 전령", "Stormherald" }, minLvl = 24, class = "ember",
    pieces = {
        { base = "staff",  name = { "폭풍 전령의 지팡이", "Stormherald's Staff" }, stats = { dmgPct = 1.5, addLight = 2.0, spirit = 1.5 } },
        { base = "helm",   name = { "폭풍 전령의 뿔관", "Stormherald's Horns" },   stats = { mana = 1.5, life = 1.5, resLight = 1.6 } },
        { base = "gloves", name = { "폭풍 전령의 손싸개", "Stormherald's Wraps" }, stats = { haste = 1.5, crit = 1.4, addCold = 1.6 } },
        { base = "belt",   name = { "폭풍 전령의 띠", "Stormherald's Cord" },      stats = { life = 1.6, vigor = 1.4, resCold = 1.6 } },
    },
    bonus = { [2] = { lightPct = 20, coldPct = 20 }, [3] = { cdr = 15, moveSpeed = 10 }, [4] = { skills = 2, elemPct = 35, pen = 15 } } })
addSet("quiethand", { name = { "조용한 손", "The Quiet Hand" }, minLvl = 18, class = "night",
    pieces = {
        { base = "dagger",   name = { "조용한 손의 단검", "Quiet Hand's Dirk" },   stats = { dmgPct = 1.5, crit = 1.5, agility = 1.5 } },
        { base = "offblade", name = { "조용한 손의 짝칼", "Quiet Hand's Second" }, stats = { crit = 1.5, haste = 1.4, agility = 1.4 } },
        { base = "gloves",   name = { "조용한 손의 장갑", "Quiet Hand's Gloves" }, stats = { haste = 1.5, acc = 1.6, flatDmg = 1.5 } },
        { base = "boots",    name = { "조용한 손의 신", "Quiet Hand's Soles" },    stats = { moveSpeed = 1.5, eva = 1.6, life = 1.3 } },
    },
    bonus = { [2] = { crit = 8, evaPct = 15 }, [3] = { critMultPct = 40, killHaste = 15 }, [4] = { skills = 2, fullLifeDmg = 60, dmgPct = 25 } } })
addSet("covenant", { name = { "철의 맹약", "Iron Covenant" }, minLvl = 30,
    pieces = {
        { base = "helm",   name = { "맹약의 투구", "Covenant Helm" },     stats = { armorPct = 1.6, life = 1.5, resAll = 1.3 } },
        { base = "chest",  name = { "맹약의 흉갑", "Covenant Cuirass" },  stats = { armorPct = 1.7, life = 1.8, vigor = 1.5 } },
        { base = "gloves", name = { "맹약의 건틀릿", "Covenant Gauntlets" }, stats = { armorPct = 1.5, flatDmg = 1.5, might = 1.4 } },
        { base = "boots",  name = { "맹약의 각반", "Covenant Greaves" },  stats = { armorPct = 1.5, moveSpeed = 1.3, life = 1.4 } },
        { base = "belt",   name = { "맹약의 띠", "Covenant Girdle" },     stats = { life = 1.7, armorPct = 1.4, thorns = 1.6 } },
    },
    bonus = { [2] = { armorPct = 40 }, [3] = { recovery = 60, dr = 4 }, [4] = { lifePct = 20, maxRes = 3 },
              [5] = { dr = 8, reflectPct = 25, allStats = 20 } } })
addSet("ebbflow", { name = { "밀물과 썰물", "Ebb and Flow" }, minLvl = 28,
    pieces = {
        { base = "amulet", name = { "조수의 목걸이", "Tidal Pendant" }, stats = { mana = 1.6, life = 1.5, resAll = 1.3 } },
        { base = "ring",   name = { "밀물", "The Flood" },              stats = { flatDmg = 1.6, crit = 1.4, mana = 1.3 } },
        { base = "ring",   name = { "썰물", "The Ebb" },                stats = { life = 1.5, resAll = 1.4, manaRegen = 1.4 } },
    },
    bonus = { [2] = { manaRegenPct = 40, lifePct = 10 }, [3] = { skills = 1, cdr = 10, xpPct = 10 } } })
addSet("abyssbreaker", { name = { "심연 파괴자", "Abyssbreaker" }, minLvl = 50, class = "vanguard",
    pieces = {
        { base = "axe2h",  name = { "심연 파괴자의 도끼", "Abyssbreaker's Axe" },    stats = { dmgPct = 1.8, might = 1.7, crit = 1.4 } },
        { base = "helm",   name = { "심연 파괴자의 투구", "Abyssbreaker's Helm" },   stats = { life = 1.7, armorPct = 1.6, might = 1.4 } },
        { base = "chest",  name = { "심연 파괴자의 갑옷", "Abyssbreaker's Mail" },   stats = { life = 1.9, armorPct = 1.7, resAll = 1.4 } },
        { base = "gloves", name = { "심연 파괴자의 장갑", "Abyssbreaker's Grips" },  stats = { haste = 1.5, flatDmg = 1.8, crit = 1.4 } },
        { base = "boots",  name = { "심연 파괴자의 장화", "Abyssbreaker's Boots" },  stats = { moveSpeed = 1.5, life = 1.5, armorPct = 1.5 } },
    },
    bonus = { [2] = { dmgPct = 30 }, [3] = { sunder = 10, stagger = 25 }, [4] = { lifePct = 20, leech = 3 },
              [5] = { skills = 3, dmgPct = 50, eliteDmg = 25 } } })
addSet("constellation", { name = { "별무리", "Constellation" }, minLvl = 50, class = "ember",
    pieces = {
        { base = "staff", name = { "별무리의 지팡이", "Constellation Staff" }, stats = { dmgPct = 1.8, mana = 1.8, spirit = 1.6 } },
        { base = "helm",  name = { "별무리의 관", "Constellation Crown" },     stats = { mana = 1.7, life = 1.5, manaRegen = 1.5 } },
        { base = "chest", name = { "별무리의 예복", "Constellation Robe" },    stats = { life = 1.8, mana = 1.6, resAll = 1.4 } },
        { base = "boots", name = { "별무리의 신", "Constellation Slippers" },  stats = { moveSpeed = 1.5, mana = 1.4, life = 1.4 } },
        { base = "ring",  name = { "별무리의 고리", "Constellation Band" },    stats = { crit = 1.5, mana = 1.4, manaRegen = 1.4 } },
    },
    bonus = { [2] = { manaPct = 25 }, [3] = { elemPct = 30, cdr = 10 }, [4] = { pen = 15, crit = 8 }, [5] = { skills = 3, elemPct = 40 } } })
addSet("longhunt", { name = { "긴 사냥", "The Long Hunt" }, minLvl = 50, class = "stalker",
    pieces = {
        { base = "bow",    name = { "긴 사냥의 활", "Long Hunt Bow" },       stats = { dmgPct = 1.8, crit = 1.6, agility = 1.6 } },
        { base = "quiver", name = { "긴 사냥의 화살통", "Long Hunt Quiver" }, stats = { haste = 1.5, crit = 1.5, agility = 1.5 } },
        { base = "helm",   name = { "긴 사냥의 두건", "Long Hunt Hood" },    stats = { life = 1.6, acc = 1.8, agility = 1.4 } },
        { base = "chest",  name = { "긴 사냥의 조끼", "Long Hunt Jerkin" },  stats = { life = 1.8, eva = 1.8, resAll = 1.4 } },
        { base = "belt",   name = { "긴 사냥의 띠", "Long Hunt Belt" },      stats = { life = 1.6, agility = 1.5, lifeOnKill = 1.8 } },
    },
    bonus = { [2] = { accPct = 30, crit = 6 }, [3] = { haste = 15, pierce = 30 }, [4] = { extraProj = 1, critMultPct = 30 },
              [5] = { skills = 3, dmgPct = 50 } } })
addSet("moondark", { name = { "그믐", "Moondark" }, minLvl = 50, class = "night",
    pieces = {
        { base = "dagger",   name = { "그믐의 칼", "Moondark Blade" },     stats = { dmgPct = 1.8, crit = 1.6, addPoison = 2.0 } },
        { base = "offblade", name = { "그믐의 짝칼", "Moondark Twin" },    stats = { crit = 1.6, haste = 1.5, leech = 1.4 } },
        { base = "helm",     name = { "그믐의 복면", "Moondark Mask" },    stats = { life = 1.6, eva = 1.8, agility = 1.5 } },
        { base = "chest",    name = { "그믐의 가죽옷", "Moondark Leathers" }, stats = { life = 1.8, eva = 1.8, resAll = 1.4 } },
        { base = "belt",     name = { "그믐의 띠", "Moondark Sash" },      stats = { life = 1.6, agility = 1.5, lifeOnKill = 1.8 } },
    },
    bonus = { [2] = { poisonPct = 25, leech = 2 }, [3] = { evaPct = 25, moveSpeed = 10 }, [4] = { crit = 10, execute = 8 },
              [5] = { skills = 3, dmgPct = 50, killHaste = 20 } } })
ns.SET_ORDER = { "dawnwatch", "corsair", "cindersage", "shadehunter", "wanderer", "oathsworn", "marrowking", "stormherald",
                 "quiethand", "covenant", "ebbflow", "abyssbreaker", "constellation", "longhunt", "moondark" }
ns.SET_HEX = "00ff00"
ns.SET_COLOR = { 0, 1, 0 }

---------------------------------------------------------------------------
-- World: acts, zones, quests
---------------------------------------------------------------------------
-- Zone shorthand: id, names, generator, look (its ground and wall set, z.tiles), monsters, extras.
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

-- The townsfolk, by role: the quest giver, the merchant (goods, potions, scrolls, gambling), the smith
-- (repairs and enhancement) and the captain (hirelings). Object kind -> the act field naming them and
-- the key of their look and lines in ns.STORY.
ns.TOWNSFOLK = {
    npc_quest = { name = "questNpc", key = "quest" },
    npc_vendor = { name = "vendorNpc", key = "vendor" },
    npc_smith = { name = "smithNpc", key = "smith" },
    npc_captain = { name = "captainNpc", key = "captain" },
}

ns.ACTS = {
    {
        name = { "제1막: 소금 해안", "Act I: The Salt Coast" },
        town = { name = { "조류항", "Tidehaven" }, tiles = "town_coast" },
        questNpc = { "등대지기 마렌", "Keeper Maren" }, vendorNpc = { "행상 토빈", "Tobin the Chandler" },
        smithNpc = { "닻장이 브람", "Bram the Anchorsmith" }, captainNpc = { "부두 경비대장 세라", "Harbour Captain Sera" },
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
        smithNpc = { "도끼장이 울프", "Ulf Axewright" }, captainNpc = { "사냥대장 브린", "Huntmaster Bryn" },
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
                -- (the queen of the crystal spiders, the greatest of them, her young about her)
                { base = "skitter", size = 1.8, hpMul = 1.6, brood = "skitter", broodCount = 4,
                  mods = { "chilling", "stoneskin" }, target = { "수정 여왕 실리스", "Silith the Crystal Matriarch" } }),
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
        smithNpc = { "뿌리 대장장이 모르", "Mor the Rootsmith" }, captainNpc = { "포자 용병단장 루카", "Luka of the Spore Company" },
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
                -- (the mother of the grubs, a giant of their kind, her brood about her)
                { base = "grub", size = 2.5, hpMul = 6, dmgMul = 2.6, brood = "grub", broodCount = 6,
                  mods = { "vampiric", "thorned" }, target = { "어미벌레 그룰라", "Grulla the Broodmother" } }),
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
        questNpc = { "등불지기 오렌", "Lampwright Oren" }, vendorNpc = { "보급관 테스", "Quartermaster Tess" },
        smithNpc = { "잿빛 대장장이 카라", "Kara Ashforge" }, captainNpc = { "백인대장 하겐", "Centurion Hagen" },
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
                "일식의 제단에서 움브라엘을 처치하세요.", "Slay Umbrael at the Altar of the Eclipse.", { item = 3, gold = 15000 }, { boss = "umbrael" }),
        },
    },
    {
        name = { "제5막: 별 없는 봉우리", "Act V: The Starless Peak" },
        town = { name = { "별지기 야영지", "Stargazer Camp" }, tiles = "town_peak" },
        questNpc = { "별지기 일사", "Ilsa the Stargazer" }, vendorNpc = { "떠돌이 장인 도란", "Doran the Tinker" },
        smithNpc = { "별쇠 대장장이 베일", "Vail Starsteel" }, captainNpc = { "봉우리 파수꾼 요른", "Jorn the Peakwarden" },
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
                "공허 설원에서 괴물 60마리를 처치하세요.", "Slay 60 monsters in the Voidsnow Fields.", { gold = 30000, item = 3 }, { count = 60 }),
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
ns.SEAL_ZONE = "seal"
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

-- Side dungeons: off each stretch of open ground a way leads down to a place off the road, one level
-- deep, with a hidden hoard at its far end and the pack that keeps it (as the old games had their caves
-- and crypts off the fields). Outdoor zone -> { id suffix, names, generator, look }.
local SIDE_DEFS = {
    a1z1 = { "익사자의 선창", "The Drowned Hold", "cave", "grotto" },
    a1z2 = { "늪지 무덤", "The Bog Barrow", "rooms", "cellar" },
    a1z3 = { "갈매기 바위굴", "Gullcrag Cave", "cave", "tidepool" },
    a2z1 = { "눈 덮인 굴", "The Snowdrift Den", "cave", "rimecave" },
    a2z2 = { "얼음 아래 무덤", "The Barrow Under the Ice", "rooms", "ossuary" },
    a2z3 = { "늑대 이빨 굴", "The Fang Den", "cave", "crystal" },
    a3z1 = { "버섯 지하실", "The Toadstool Cellar", "rooms", "root" },
    a3z2 = { "썩은 구덩이", "The Rot Pit", "cave", "burrow" },
    a4z1 = { "잿빛 지하묘", "The Ash Crypt", "rooms", "sanctum" },
    a4z2 = { "그을린 굴", "The Smouldering Cave", "cave", "ashpit" },
    a5z1 = { "얼어붙은 지하 금고", "The Frozen Vault", "rooms", "observatory" },
    a5z2 = { "폭포 뒤 동굴", "The Cave Behind the Falls", "cave", "windscar" },
    a5z5 = { "공허의 구멍", "The Void Hollow", "cave", "hollows" },
}
ns.SIDE = {}        -- outdoor zone id -> its side dungeon's id

-- The Sealed Chamber: the last lair once more, outside the campaign, reached only with seals.
do
    local last = ns.ACTS[#ns.ACTS].zones[#ns.ACTS[#ns.ACTS].zones]
    local z = {}
    for k, v in pairs(last) do z[k] = v end
    z.id, z.special = ns.SEAL_ZONE, true       -- (it keeps the last lair's place in the level curve)
    z.name = { "봉인의 방", "The Sealed Chamber" }
    ns.ZONES[z.id] = z
end
-- The Field of Oblivion: a place no road or waygate leads to, opened in the crucible with the Lightless
-- Key and a Dawnstone essence or better (as Diablo II's cube opens its secret field). Packed with the
-- Forgotten and ruled by their King; deeper than the hero (at least two levels above).
ns.HIDDEN_ZONE = "oblivion"
ns.LIGHT_KEY = { id = "lightkey", base = "charm_s", name = { "빛 잃은 열쇠", "The Lightless Key" } }
do
    local last = ns.ACTS[#ns.ACTS].zones[#ns.ACTS[#ns.ACTS].zones]
    ns.ZONES[ns.HIDDEN_ZONE] = { id = ns.HIDDEN_ZONE, name = { "망각의 들판", "The Field of Oblivion" }, gen = "field",
        tiles = "oblivion", monsters = { "forgotten" }, act = #ns.ACTS, index = 1, order = last.order, special = true,
        hidden = true, pits = 2 }
end
for parentId, d in pairs(SIDE_DEFS) do
    local parent = ns.ZONES[parentId]
    if parent then
        local id = parentId .. "s"
        -- A little deeper than the ground above it (as the next area along).
        ns.ZONES[id] = { id = id, name = { d[1], d[2] }, gen = d[3], tiles = d[4], monsters = parent.monsters,
            act = parent.act, index = parent.index, order = parent.order + 1, side = parentId, hoard = true }
        ns.SIDE[parentId] = id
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
    -- The first levels come quickly; from the teens on a level takes two fifths more than the bare
    -- curve, which is what sets the length of the campaign.
    local k = (14 + 5.4 * l + 0.6 * l * l) * min(1.4, 1 + l * 0.024)
    -- The very first levels come within a minute or two of play, so the first skill choices come early.
    if l < 5 then k = k * (0.3 + 0.14 * l) end
    if l > 90 then k = k + 900 * (l - 90) * (l - 90) end
    return k
end

function ns.XpForLevel(l)
    return floor(ns.MonsterXp(l) * ns.KillsForLevel(l))
end
