-- Ashen Abyss (web): the game's fixed data handed to the page once at start (names, classes,
-- skills, bases, acts, story, art sheets, sounds). Functions are left out by the encoder.
local ns, Json = ...
local Web = _G.Web

function Web.Static()
    local A = ns.ART or {}
    local skills = {}
    for id, s in pairs(ns.SKILLS) do
        skills[id] = {
            id = id, class = s.class, tree = s.tree, row = s.row, col = s.col, name = s.name, kind = s.kind,
            icon = s.icon or id, element = s.element, desc = s.desc, req = s.req, passive = s.passive or false,
            fx = s.fx, aura = s.aura or false,
            -- (the rigged body a companion shows: its own, or the beast's or hero's it is named after)
            model = s.model or (s.sprite and (s.sprite:match("^pet_") or s.sprite:match("^hero_")) and s.sprite) or nil,
        }
    end
    local classes = {}
    for id, c in pairs(ns.CLASSES) do
        classes[id] = { id = id, name = c.name, desc = c.desc, sprite = c.sprite, trees = c.trees, basic = c.basic,
            melee = c.melee or false, icon = c.icon, color = c.color }
    end
    local bases = {}
    for id, b in pairs(ns.BASES) do
        bases[id] = { id = id, name = b.name, slot = b.slot, class = b.class or false, twoHand = b.twoHand or false,
            charm = b.charm or false, jewel = b.jewel or false }
    end
    local acts = {}
    for i, a in ipairs(ns.ACTS) do
        local zones, quests = {}, {}
        for _, z in ipairs(a.zones) do
            zones[#zones + 1] = { id = z.id, name = z.name, gen = z.gen, tiles = z.tiles, boss = z.boss or false, index = z.index }
        end
        for _, q in ipairs(a.quests) do
            quests[#quests + 1] = { id = q.id, type = q.type, zone = q.zone, name = q.name, desc = q.desc, index = q.index,
                count = q.count, reward = q.reward }
        end
        acts[i] = { name = a.name, town = a.town, questNpc = a.questNpc, vendorNpc = a.vendorNpc, smithNpc = a.smithNpc,
            captainNpc = a.captainNpc, zones = zones, quests = quests }
    end
    local data = {
        lang = ns.lang, version = ns.VERSION,
        classes = classes, classOrder = ns.CLASS_ORDER, skills = skills, bases = bases, baseList = ns.BASE_LIST,
        slotNames = ns.SLOT_NAMES, equipSlots = ns.EQUIP_SLOTS, mercSlots = ns.MERC_SLOTS, rarity = ns.RARITY,
        acts = acts, townsfolk = ns.TOWNSFOLK, story = ns.STORY, hirelings = ns.HIRELINGS,
        shrines = ns.SHRINES, stoneOrder = ns.STONE_ORDER, stones = ns.STONES,
        monsterKinds = ns.MONSTER_KINDS, elementNames = ns.ELEMENT_NAMES, elementColors = ns.ELEMENT_COLORS,
        eliteMods = ns.ELITE_MODS, auraRadius = ns.AURA_RADIUS, gore = ns.GORE, zoneLook = ns.ZONE_LOOK,
        sounds = ns.SOUNDS or ns.SOUND_FILES, music = ns.MUSIC,
        art = {
            sprites = A.sprites, npcs = A.npcs, loot = A.loot, fx = A.fx, tex = A.tex, icons = A.icons,
            iconAtlas = A.iconAtlas, itemIcons = A.itemIcons, shrine = A.shrine, creatureSeq = ns.CREATURE_SEQ,
            ui = A.ui, title = A.title,
        },
        props = ns.PROP_ART, propDress = ns.PROP_DRESS,
    }
    return Json.encode(data)
end
