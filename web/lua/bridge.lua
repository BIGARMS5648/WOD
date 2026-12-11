-- Ashen Abyss (web): the bridge between the game (web/lua/game: its rules) and the
-- browser. The page calls Web.* each frame and on every input; everything the page draws comes
-- back as JSON. Nothing here decides how the game plays.
local ns, Json = ...
local G, Bot, Items, T = ns.Game, ns.Bot, ns.Items, ns.T
local floor, min, max, abs = math.floor, math.min, math.max, math.abs
local enc = Json.encode

local Web = {}
_G.Web = Web
Web.ns = ns          -- for the tests and the console

local VIEW = 30          -- entities further than this from the hero are left out of a frame
local zoneSerial, lastZone = 0, nil
local msgIndex = 0
local fogFull = true

---------------------------------------------------------------------------
-- Saved data (AshenAbyssDB, kept by the page in localStorage under "ashen-abyss-save")
---------------------------------------------------------------------------
local function initDB()
    AshenAbyssDB = AshenAbyssDB or {}
    local db = AshenAbyssDB
    db.version = 1
    db.chars = db.chars or {}
    db.vault = db.vault or {}
    db.bot = db.bot or {}
    for k, v in pairs(Bot.defaults) do
        if db.bot[k] == nil then db.bot[k] = v end
    end
    Bot.opts = db.bot
    G.hasUI = true
    G.sndLate = {}
    G.feel = true
    -- Walking up to a townsman, the stash or the waygate opens its window; the story asks for pages.
    G.onService = function(kind, o)
        Web.service = kind
        if o and ns.TOWNSFOLK[kind] then Web.speaker = o.uid end
    end
    G.onStory = function(title, pages)
        local out = {}
        for i, pg in ipairs(pages) do out[i] = T(pg) end
        Web.story = { title = T(title), pages = out }
    end
end

function Web.Boot(saved, lang)
    if lang == "en" then ns.lang = 2 else ns.lang = 1 end
    if saved and saved ~= "" then
        local f = load("return " .. saved, "save", "t", {})
        local ok, t = pcall(f or function() return nil end)
        if ok and type(t) == "table" then AshenAbyssDB = t end
    end
    initDB()
    return true
end

function Web.Save()
    if G.char and AshenAbyssDB.current then AshenAbyssDB.chars[AshenAbyssDB.current] = G:SaveData() end
    AshenAbyssDB.botOn = Bot.enabled
    return Json.literal(AshenAbyssDB)
end

-- A save brought back from a file (the title's options): the number of heroes in it, or -1 when
-- it is not one. Only a table of plain values is taken. Outside its quoted strings it may hold no
-- bracket, comment or long string, so no function can be written in it: nothing in it runs, or
-- runs forever. Each hero in it must be of a class the game knows, or the title could not list it.
function Web.CheckSave(text)
    if type(text) ~= "string" or #text > 32 * 1024 * 1024 then return -1 end
    local i, n, bare = 1, #text, {}
    while i <= n do
        local q = text:find('"', i, true)
        bare[#bare + 1] = text:sub(i, (q or n + 1) - 1)
        if not q then break end
        i = q + 1
        while i <= n do
            local c = text:sub(i, i)
            if c == "\\" then i = i + 2
            elseif c == '"' then break
            else i = i + 1 end
        end
        if i > n then return -1 end
        i = i + 1
    end
    bare = table.concat(bare, " ")
    if bare:find("[^%w%s{}%[%]=,;%.%-%+_]") or bare:find("--", 1, true) or bare:find("%[[%[=]") then return -1 end
    local f = load("return " .. text, "save", "t", {})
    local ok, t = pcall(f or function() return nil end)
    if not ok or type(t) ~= "table" or type(t.chars) ~= "table" then return -1 end
    for _, c in pairs(t.chars) do
        if type(c) ~= "table" or type(c.class) ~= "string" or not ns.CLASSES[c.class] then return -1 end
        local d = c.diff
        if d ~= nil and (math.type(d) ~= "integer" or d < 1 or d > 1000) then return -1 end
    end
    return #t.chars
end

---------------------------------------------------------------------------
-- Heroes
---------------------------------------------------------------------------
function Web.Heroes()
    local out = {}
    for i, c in ipairs(AshenAbyssDB.chars) do
        out[#out + 1] = { index = i, class = c.class, name = c.name, level = c.level, rank = c.rank or 0,
            diff = T(ns.Difficulty(c.diff or 1).name), fallen = c.fallen or false, hardcore = c.hardcore or false }
    end
    return enc({ heroes = out, current = AshenAbyssDB.current })
end

function Web.NewHero(classId, name, oneLife)
    local db = AshenAbyssDB
    if #db.chars >= 8 then return false end
    local hero = G:NewChar(classId, (name and name ~= "") and name or T(ns.CLASSES[classId].name))
    hero.hardcore = oneLife and true or nil
    db.chars[#db.chars + 1] = hero
    return Web.StartHero(#db.chars)
end

function Web.StartHero(index)
    local db = AshenAbyssDB
    local char = db.chars[index]
    if not char or char.fallen then return false end
    db.current = index
    Bot:SetEnabled(false)
    G.vault = db.vault
    G:Start(G:Sanitize(char))
    G:Log(ns.tr("잿빛 심연에 오신 것을 환영합니다. 도움말 {{H}}", "Welcome to the Ashen Abyss. Help {{H}}"), 1, 0.85, 0.4)
    lastZone, fogFull = nil, true
    return true
end

function Web.DeleteHero(index)
    local db = AshenAbyssDB
    if not db.chars[index] then return false end
    table.remove(db.chars, index)
    if db.current == index then db.current = nil
    elseif db.current and db.current > index then db.current = db.current - 1 end
    return true
end

---------------------------------------------------------------------------
-- A frame
---------------------------------------------------------------------------
local function near(e, p)
    return abs(e.x - p.x) < VIEW and abs(e.y - p.y) < VIEW
end

local function r3(v) return floor(v * 1000 + 0.5) / 1000 end
local function r2(v) return floor(v * 100 + 0.5) / 100 end

-- An entity referred to from an effect event: by uid, or "p" for the hero.
local function ref(v)
    if type(v) ~= "table" then return v end
    if v == G.player then return "p" end
    if v.uid then return { uid = v.uid } end
    if v[1] ~= nil and type(v[1]) == "number" then return v end
    return nil
end

local function cleanEvent(e)
    local o = {}
    for k, v in pairs(e) do
        local tv = type(v)
        if tv == "table" then
            o[k] = ref(v)
        elseif tv ~= "function" then
            o[k] = v
        end
    end
    return o
end

local function monsterRow(m)
    local f = 0
    if m.dead then f = f + 1 end
    if m.gibbed then f = f + 2 end
    if (m.frozenUntil or 0) > G.time then f = f + 4 end
    if (m.chillUntil or 0) > G.time then f = f + 8 end
    if (m.hitFlash or 0) > 0 then f = f + 16 end
    if (m.stunUntil or 0) > G.time then f = f + 32 end
    if m.poison then f = f + 64 end
    if m.awake then f = f + 128 end
    if m.consumed then f = f + 256 end
    if (m.flinchUntil or 0) > G.time then f = f + 512 end
    return { m.uid, r3(m.x), r3(m.y), r2(m.fx or 0), r2(m.fy or 1), m.anim or "stance", r2(m.animT or 0),
        r2(m.deadT or 0), r3(max(0, m.life) / max(1, m.maxLife)), f }
end

local function allyRow(a)
    local life = 1
    if a.hire then
        local mc, ms = G:Merc(), G:MercStats()
        if mc and ms then life = (mc.life or ms.maxLife) / max(1, ms.maxLife) end
    elseif a.maxLife then
        life = (a.life or a.maxLife) / max(1, a.maxLife)
    end
    -- (a companion with a 3D body of its own in the browser shows that, at the body's own size)
    return { a.uid or 0, a.model or a.sprite, r3(a.x), r3(a.y), r2(a.fx or 0), r2(a.fy or 1), a.anim or "stance", r2(a.animT or 0),
        r2(a.alpha or 1), (a.hitFlash or 0) > 0 and 1 or 0, a.hire and 1 or 0, r3(life),
        r2(a.model and a.modelScale or a.scale or 1),
        a.tint or false, a.dead and 1 or 0 }
end

-- (a shrine's blessing shown by a thing of its kind, from the items' pictures)
local SHRINE_ICON = { war = "sword_2", ward = "shield_2", winds = "boots_1", insight = "tome_1", fortune = "gold" }

local function playerState(p)
    local act = p.act
    local a
    if act then
        a = { t = r2(act.t or 0), dur = r2(act.dur or 0), hitAt = r2(act.hitAt or 0), recall = act.recall or false,
            skill = act.skill and act.skill.id or act.id or false }
    end
    -- (each with its picture, name and time left of its whole, for the row of them at the top left:
    -- a skill's own picture; a shrine's blessing a thing of its kind)
    local buffs = {}
    for id, bf in pairs(p.buffs or {}) do
        local sk, sh = ns.SKILLS[id], type(id) == "string" and id:sub(1, 7) == "shrine_" and ns.SHRINE_BY_ID[id:sub(8)]
        local left = bf.untilT and max(0, bf.untilT - G.time) or 0
        local whole = (sk and type(sk.dur) == "number" and sk.dur) or (sh and sh.dur) or max(left, 1)
        buffs[#buffs + 1] = { id, bf.shield and r2(bf.shield) or 0, r2(left), r2(whole),
            sk and ((sk.icon or id)) or (sh and SHRINE_ICON[sh.id]) or "tome_1",
            sk and T(sk.name) or (sh and T(sh.name)) or id, sh and T(sh.text) or false }
    end
    table.sort(buffs, function(a, b) return a[1] < b[1] end)
    local st = p.st or {}
    local walking = (p.walking and not G.zone.isTown) or (G.char.walk and not Bot.enabled)
    local tgt = (act and act.target) or (p.intent and p.intent.target) or (Bot.enabled and Bot.target)
    if p.dead or type(tgt) ~= "table" or not tgt.uid or not tgt.xp then tgt = nil end    -- (monsters only)
    return {
        x = r3(p.x), y = r3(p.y), fx = r2(p.fx or 0), fy = r2(p.fy or 1), anim = p.anim or "stance",
        animT = r2(p.animT or 0), deadT = p.deathT and r2(G.time - p.deathT) or 0, act = a or false, dead = p.dead or false,
        fallen = G.char.fallen or false,
        -- (a hero still standing on a sliver of life shows 1, never 0: "0 / 158" over a living hero
        -- read as a death the screen had not shown)
        life = p.dead and 0 or math.ceil(max(0, p.life or 0)), maxLife = floor(st.maxLife or 1), mana = floor(p.mana or 0), maxMana = floor(st.maxMana or 1),
        stamina = floor(p.stamina or 0), maxStamina = floor(st.maxStamina or 1), exhausted = p.exhausted or false,
        hit = (p.hitFlash or 0) > 0, chill = (p.chillUntil or 0) > G.time, poison = p.poison and true or false,
        buffs = buffs, sprite = p.sprite, class = G.char.class, aura = G.char.aura or false,
        -- (the creature the hero is going for, shown at the top when nothing is pointed at)
        target = tgt and not tgt.dead and tgt.uid or false,
        -- (walking, the run is played slower; chilled, too, as the hero goes slower)
        speed = r2((st.moveSpeed or 1) * (walking and G.WALK_PACE or 1) * (((p.chillUntil or 0) > G.time) and 0.65 or 1)),
        -- (walking, its walk is played, not its run)
        walk = walking or false,
        -- (staggered by a heavy blow, or stunned: held still, and shown reeling)
        reel = (p.stunUntil or 0) > G.time and not p.dead,
        -- (how long ago a blow was taken on the shield, while the block is still shown; else false)
        block = p.blockAt and G.time - p.blockAt < 0.5 and r2(G.time - p.blockAt) or false,
    }
end

-- The name of the weapon held in a set (1 or 2), or false.
local function weaponName(c, set)
    local w = ((c.weaponSet or 1) == set and c.equip or c.equip2 or {}).weapon
    return w and Items.Name(w) or false
end

local function mercHud()
    local mc, def = G:Merc(), G.char.hire and ns.HIRE_BY_ID[G.char.hire]
    if not mc or not def then return false end
    local ms = G:MercStats()
    local life = mc.dead and 0 or ((mc.life or (ms and ms.maxLife) or 1) / max(1, ms and ms.maxLife or 1))
    return { icon = def.icon or false, sprite = def.sprite or false, name = T(def.name), level = mc.level or 1, life = r3(max(0, min(1, life))), dead = mc.dead or false }
end

local function hud()
    local c, p = G.char, G.player
    local slots = {}
    for i = 1, 6 do
        local id = c.slots[i]
        local cd = 0
        if id and p.cds and p.cds[id] then cd = max(0, p.cds[id] - G.time) end
        -- (and whether there is too little mana for it: its icon goes red, as Diablo II's does)
        local s = id and ns.SKILLS[id]
        local rank = s and G:SkillRank(id) or 0
        local short = s and rank > 0 and s.mana and (p.mana or 0) < s.mana(rank) or false
        slots[i] = { id or false, r2(cd), short }
    end
    return {
        level = c.level, xp = c.xp, xpNeed = ns.XpForLevel(c.level), rank = c.rank or 0, gold = c.gold,
        potions = { c.potions.life or 0, c.potions.mana or 0, c.potions.rejuv or 0, c.potions.full or 0 },
        scrolls = { c.scrolls and c.scrolls.tp or 0, c.scrolls and c.scrolls.id or 0 },
        slots = slots, statPts = c.statPts or 0, skillPts = c.skillPts or 0, bot = Bot.enabled or false,
        botStatus = Bot.enabled and (Bot.status or "") or "", weaponSet = c.weaponSet or 1,
        weapons = { weaponName(c, 1), weaponName(c, 2) }, walk = c.walk or false,
        diff = T(ns.Difficulty(c.diff).name), class = c.class,
        -- (the hireling's portrait at the top left, as Diablo II's: its picture, name, level and life)
        merc = mercHud(),
    }
end

-- What the quest giver has for the hero: 2 a task done to hand in, 1 a new one to give, else 0
-- (the mark over their head).
local function questMark()
    local zone, char = G.zone, G.char
    if not zone or not zone.isTown or char.diff > 3 or not ns.ACTS[zone.act] then return 0 end
    local mark = 0
    for _, q in ipairs(ns.ACTS[zone.act].quests) do
        local s = G:QuestState(q.id)
        if s == 2 then return 2 end
        if s == 0 and G:QuestAvailable(q.id) then mark = 1 end
    end
    return mark
end

local function objectRow(o)
    if not o.uid then o.uid = G:NextUid() end
    -- (a townsperson uses nothing up: the quest giver's slot says what they have for the hero)
    local used = (o.kind == "npc_quest") and questMark() or (o.used and 1 or 0)
    return { o.uid or 0, o.kind, r3(o.x), r3(o.y), used }
end

-- Every kind of monster the area may show (for the page to load their models first).
local function monsterKinds(zone)
    local list, seen = {}, {}
    local function add(k)
        if k and not seen[k] and ns.MONSTERS[k] then
            seen[k] = true
            list[#list + 1] = k
            local d = ns.MONSTERS[k]
            if d.summon then add(d.summon) end
            for _, a in ipairs(d.abilities or {}) do if a.type then add(a.type) end end
        end
    end
    for _, k in ipairs(zone.def and zone.def.monsters or {}) do add(k) end
    if zone.def and zone.def.boss then add(zone.def.boss) end
    for _, m in ipairs(zone.monsters or {}) do add(m.def and m.def.id) end
    return list
end

local function zoneInfo(zone)
    local cp = G.char.corpse
    return {
        serial = zoneSerial, id = zone.id, name = T(zone.name), act = zone.act or 1, town = zone.isTown or false,
        level = zone.level or 0, blight = zone.blight or false, look = zone.tiles or (zone.def and zone.def.tiles) or "",
        gen = zone.def and zone.def.gen or "town", boss = zone.def and zone.def.boss or false,
        corpse = (cp and cp.diff == G.char.diff) and T(ns.ZONES[cp.zone].name) or false,
        monsters = monsterKinds(zone),
    }
end

-- One fixed step of the game (the page runs as many as real time asks for).
function Web.Step(dt)
    if G.char then G:Update(dt) end
end

-- Whoever plays takes over from auto-play for a few seconds.
function Web.UserActed()
    if Bot.enabled then Bot.pauseUntil = G.time + 4 end
end

function Web.Frame(dt)
    Web.Step(dt)
    return Web.Snap()
end

-- What the page draws now.
function Web.Snap()
    if not G.char then return "null" end
    local zone, p = G.zone, G.player
    if zone ~= lastZone then
        lastZone = zone
        zoneSerial = zoneSerial + 1
        fogFull = true
    end
    local out = { t = r3(G.time), zone = zoneSerial }
    out.p = playerState(p)
    out.hud = hud()
    local mons = {}
    for _, m in ipairs(zone.monsters) do
        if near(m, p) and not (m.dead and (m.deadT or 0) > 30) then mons[#mons + 1] = monsterRow(m) end
    end
    out.m = mons
    local allies = {}
    for _, a in ipairs(G.allies or {}) do if near(a, p) then allies[#allies + 1] = allyRow(a) end end
    out.a = allies
    local prs = {}
    for _, pr in ipairs(zone.projs or {}) do
        if near(pr, p) then
            prs[#prs + 1] = { pr.uid or 0, r3(pr.x), r3(pr.y), r2(pr.vx or 0), r2(pr.vy or 0), pr.fx or "arrow",
                pr.element or "phys", pr.side or 1 }
        end
    end
    out.pr = prs
    local efs = {}
    for _, e in ipairs(zone.effects or {}) do
        if near(e, p) then
            local c = e.color or false
            efs[#efs + 1] = { e.uid or 0, e.kind, r3(e.x), r3(e.y), r2(e.r or 1), r2(e.t or 0), r2(e.total or 1),
                r2(e.untilT and (e.untilT - G.time) or 0), c, e.skill and e.skill.fx or false,
                e.skill and e.skill.element or false, e.meteor and 1 or 0 }
        end
    end
    out.e = efs
    local drops = {}
    for _, d in ipairs(zone.drops or {}) do
        if near(d, p) then drops[#drops + 1] = { d.uid or 0, r3(d.x), r3(d.y) } end
    end
    out.d = drops
    local objs = {}
    for _, o in ipairs(zone.objects or {}) do
        if near(o, p) then objs[#objs + 1] = objectRow(o) end
    end
    out.o = objs
    -- Events since the last frame.
    if #G.fx > 0 then
        local ev = {}
        for i, e in ipairs(G.fx) do ev[i] = cleanEvent(e) end
        out.fx = ev
        G.fx = {}
    end
    if #G.snd > 0 then
        out.snd = G.snd
        G.snd = {}
    end
    if G.sndLate and #G.sndLate > 0 then
        out.sndLate = G.sndLate
        G.sndLate = {}
    end
    local msgs = G.msgs
    local last = msgs[#msgs]
    if last and last ~= Web.lastMsg then
        local new = {}
        local from = #msgs
        while from > 1 and msgs[from - 1] ~= Web.lastMsg do from = from - 1 end
        if not Web.lastMsg then from = 1 end
        for i = from, #msgs do new[#new + 1] = { msgs[i][1], msgs[i][2], msgs[i][3], msgs[i][4] } end
        out.log = new
        Web.lastMsg = last
    end
    local dirty = {}
    for k, v in pairs(G.dirty) do if v then dirty[#dirty + 1] = k end end
    if #dirty > 0 then out.dirty = dirty end
    G.dirty = {}
    if Web.service then out.service = Web.service; out.speaker = Web.speaker or false; Web.service, Web.speaker = nil, nil end
    if Web.story then out.story = Web.story; Web.story = nil end
    if (G.shake or 0) > 0 then out.shake = r2(G.shake); G.shake = 0 end
    if (G.hurtFlash or 0) > 0 then out.hurt = r2(G.hurtFlash); G.hurtFlash = 0 end
    out.fog = Web.FogDelta(fogFull)
    fogFull = false
    return enc(out)
end

---------------------------------------------------------------------------
-- The ground: the whole map once per area, the fog of war as it changes
---------------------------------------------------------------------------
function Web.Map()
    local zone = G.zone
    local m = zone.map
    local tiles = {}
    for i = 1, m.w * m.h do tiles[i] = tostring(m.tiles[i] or 0) end
    local belt
    if m.belt then
        belt = {}
        for i = 1, m.w * m.h do
            local d = m.belt[i]
            belt[i] = d and tostring(min(9, d)) or "0"
        end
        belt = table.concat(belt)
    end
    local objs = {}
    for _, o in ipairs(zone.objects) do
        if not o.uid then o.uid = G:NextUid() end
        objs[#objs + 1] = { uid = o.uid, kind = o.kind, x = o.x, y = o.y, name = o.name and T(o.name) or "",
            style = o.style, to = o.to, sprite = o.sprite, shrine = o.shrine, make = o.make, quest = o.quest,
            back = o.back, used = o.used, axis = o.axis, span = o.span, dx = o.dx, dy = o.dy, hoard = o.hoard, side = o.side }
    end
    local road = false
    if m.road then
        local r = {}
        for i = 1, m.w * m.h do r[i] = m.road[i] and "1" or "0" end
        road = table.concat(r)
    end
    local fade = false
    return enc({
        info = zoneInfo(zone), w = m.w, h = m.h, tiles = table.concat(tiles), belt = belt or false,
        seed = m.seed or 7, objects = objs, townProps = m.townProps or false,
        spawn = m.spawn, portal = m.portalSpot or false, outdoor = m.outdoor or (zone.isTown and true) or false,
        fade = fade, bossSpot = m.bossSpot or false, road = road,
    })
end

function Web.Fog()
    return enc(Web.FogDelta(true))
end

function Web.Zone()
    return enc(zoneInfo(G.zone))
end

-- The fog: 0 unseen, 1 seen before, 2 in sight now. The whole map on entering an area, then only
-- the square around the hero that sight can change.
function Web.FogDelta(full)
    local m = G.zone.map
    local p = G.player
    local x0, y0, x1, y1
    if full then
        x0, y0, x1, y1 = 0, 0, m.w - 1, m.h - 1
    else
        if m.visStamp == Web.fogStamp then return false end
        local r = 14
        x0, y0 = max(0, floor(p.x) - r), max(0, floor(p.y) - r)
        x1, y1 = min(m.w - 1, floor(p.x) + r), min(m.h - 1, floor(p.y) + r)
    end
    Web.fogStamp = m.visStamp
    local town = G.zone.isTown
    local buf = {}
    local n = 0
    for y = y0, y1 do
        for x = x0, x1 do
            local i = y * m.w + x + 1
            n = n + 1
            if town or m.vis[i] == m.visStamp then buf[n] = "2"
            elseif m.explored[i] then buf[n] = "1"
            else buf[n] = "0" end
        end
    end
    return { x0, y0, x1 - x0 + 1, y1 - y0 + 1, table.concat(buf) }
end

---------------------------------------------------------------------------
-- Things the page asks about
---------------------------------------------------------------------------
local function findMonster(uid)
    for _, m in ipairs(G.zone.monsters) do if m.uid == uid then return m end end
end
local function findDrop(uid)
    for _, d in ipairs(G.zone.drops) do if d.uid == uid then return d end end
end
local function findObject(uid)
    for _, o in ipairs(G.zone.objects) do if o.uid == uid then return o end end
end
Web.findMonster, Web.findDrop, Web.findObject = findMonster, findDrop, findObject

function Web.Monster(uid)
    local m = findMonster(uid)
    if not m then return "null" end
    local res = {}
    for k, v in pairs(m.res or {}) do res[k] = v end
    return enc({
        uid = m.uid, sprite = m.sprite, tint = m.tint or false, scale = m.scale or 1, r = m.r or 0.4,
        rarity = m.rarity or 0, name = T(m.name), level = m.level, maxLife = m.maxLife, atkTime = m.atkTime or 1.4,
        aura = m.aura or false, auraColor = m.auraColor or false, res = res, physRes = m.physRes or 0,
        kind = m.kind, type = m.def and m.def.id or false, boss = (m.rarity == 3), ai = m.def and m.def.ai or false,
        element = m.element or false, named = m.named and true or false, speed = m.speed or 3.2, size = m.size or 1,
    })
end

function Web.Drop(uid)
    local d = findDrop(uid)
    if not d then return "null" end
    -- (age: how long it has lain, so the page lets a fresh one tumble in; loot: its picture on the ground)
    local o = { uid = d.uid, x = d.x, y = d.y, age = G.time - (d.t or 0) }
    if d.gold then
        o.kind, o.text, o.color = "gold", ns.comma(d.gold) .. ns.tr(" 금화", " gold"), { 0.9, 0.8, 0.3 }
        o.loot = (d.gold >= 400) and "gold3" or (d.gold >= 60) and "gold2" or "gold1"
    elseif d.potion then
        o.kind, o.potion = "potion", d.potion
        local names = { life = ns.tr("생명 물약", "Life Potion"), mana = ns.tr("마나 물약", "Mana Potion"),
            rejuv = ns.tr("활력 물약", "Rejuvenation Potion"), full = ns.tr("대량의 활력 물약", "Full Rejuvenation") }
        local tint = { life = { 1, 0.35, 0.35 }, mana = { 0.4, 0.6, 1 }, rejuv = { 0.8, 0.45, 1 }, full = { 0.85, 0.5, 1 } }
        o.text, o.color = names[d.potion] or d.potion, { 1, 1, 1 }
        o.glow = tint[d.potion] or { 1, 1, 1 }
        o.loot = (d.potion == "full") and "rejuvFull" or d.potion
    elseif d.stone then
        o.kind, o.stone = "stone", d.stone
        local fam = ns.STONES and ns.STONES[d.stone[1]]
        o.text = fam and T(fam.name) or tostring(d.stone[1])
        o.color = fam and fam.color or { 0.8, 0.8, 1 }
        o.loot, o.tint, o.glow = "amulet", o.color, o.color
    elseif d.item then
        local it = d.item
        o.kind, o.base, o.rarity = "item", it.base, it.rarity
        o.text = Items.Name(it)
        local c = { Items.Color(it) }
        o.color = c
        o.icon = Items.Icon(it) or false
        o.unid = it.unid or false
        local b = ns.BASES[it.base] or {}
        o.loot = b.charm and "scroll" or b.jewel and "ring" or (it.base == "offblade") and "dagger" or it.base
        if b.jewel then o.tint = c end
        -- Plain gear not worth a look is named only with Alt held or under the pointer, as in Diablo II.
        o.quiet = (it.rarity or 0) <= 1 and not ((it.sockets or 0) > 0 or it.sup or it.eth) or false
    elseif d.seal then
        o.kind, o.text, o.color = "seal", tostring(d.seal), { 0.85, 0.7, 1 }
        o.loot, o.glow = "scroll", o.color
    else
        o.kind, o.text, o.color = "other", "?", { 1, 1, 1 }
    end
    return enc(o)
end

---------------------------------------------------------------------------
-- What the player does
---------------------------------------------------------------------------
function Web.Move(x, y) G:CmdMove(x, y, true) end
function Web.Stop() G:CmdStop() end

function Web.Attack(uid, x, y, skillId)
    local c = G.char
    local id = skillId or c.slots[1] or ns.CLASSES[c.class].basic
    local m = uid and findMonster(uid)
    G:CmdSkill(id, m, x or (m and m.x), y or (m and m.y))
end

function Web.Skill(slot, uid, x, y)
    local c, p = G.char, G.player
    local id = c.slots[slot]
    if not id then return false end
    local m = uid and findMonster(uid)
    G:CmdSkill(id, m, x or (m and m.x) or p.x + (p.fx or 0) * 3, y or (m and m.y) or p.y + (p.fy or 1) * 3)
    return true
end

function Web.Interact(uid)
    local o = findObject(uid)
    if o then G:CmdInteract(o) end
end

function Web.Pickup(uid)
    local d = findDrop(uid)
    if d then G:CmdPickup(d) end
end

function Web.Potion(kind)
    if kind == "rejuv" then return G:UseRejuv() end
    return G:UsePotion(kind)
end

function Web.Recall() return G:CastRecall() end
function Web.Swap() return G:SwapWeapons() end
function Web.ToggleWalk() G.char.walk = (not G.char.walk) or nil; G.dirty.hud = true; return G.char.walk or false end

function Web.Bot(on)
    if on == nil then on = not Bot.enabled end
    Bot:SetEnabled(on and true or false)
    return Bot.enabled
end

-- Any of the game's own actions, by name, for the panels (equip, sell, buy, learn...). Returns its
-- result as JSON.
function Web.Call(name, ...)
    local f = G[name]
    if type(f) ~= "function" then return "null" end
    local r = { f(G, ...) }
    return enc(r)
end

return Web
