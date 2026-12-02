-- Runs the real addon files against the mock WoW API: creates the window, plays with the bot,
-- exercises every panel and input path, resizes the window, and writes display lists for previews.
-- Usage: lua5.1 tests/run_ui.lua [output dir] [locale]
local outDir = arg[1] or "."
local locale = arg[2] or "koKR"
local M = dofile("tests/wowmock.lua")
M.install(1600, 900, locale)

local ns = {}
local toc = {}
for line in io.lines("AshenAbyss/AshenAbyss.toc") do
    if line:match("%.lua%s*$") then toc[#toc + 1] = line:gsub("%s+$", "") end
end
for _, f in ipairs(toc) do
    assert(loadfile("AshenAbyss/" .. f))("AshenAbyss", ns)
end
M.fire("ADDON_LOADED", "AshenAbyss")

local G, UI, Bot = ns.Game, ns.UI, ns.Bot
local shots = 0
local function shot(name)
    shots = shots + 1
    local n = M.dump(outDir .. "/" .. name .. ".json")
    print(string.format("  shot %-14s %5d draw items", name, n))
end
local function frames(n, dt)
    for _ = 1, n do M.step(dt or 1 / 60) end
end
local function key(k) UI.frame:GetScript("OnKeyDown")(UI.frame, k) end

-- 1. Open the window: the start screen appears.
SlashCmdList.ASHENABYSS("")
frames(3)
assert(UI.frame and UI.frame:IsShown(), "window should be open")
assert(UI.panels.start:IsShown(), "start panel should be showing")
shot("01_start")

-- 2. Create a hero of each class through the real buttons, and keep the last one.
local NCLASS = #ns.CLASS_ORDER
assert(NCLASS == 7, "seven classes")
for i = 1, NCLASS do
    UI.panels.start.cards[i]:GetScript("OnEnter")(UI.panels.start.cards[i])
    assert(UI.panels.start.pickedClass == ns.CLASS_ORDER[i], "pointing at a hero should describe the class")
    UI.panels.start.cards[i].btn:Click()
    frames(5)
    assert(G.char and G.char.class == ns.CLASS_ORDER[i], "hero creation failed")
    -- A new hero's first step into town opens the prologue: page through it.
    local st = UI.panels.story
    assert(st:IsShown() and #st.pages >= 4, "the prologue should open for a new hero")
    if i == 1 then frames(6); shot("01b_story") end
    for _ = 1, #st.pages do st.next:Click() end
    assert(not st:IsShown(), "the prologue should close after its last page")
    assert(G.char.seen.intro and G.char.seen.act1, "the prologue should be remembered")
    -- Every tree of every class opens with ten skills, all with an icon.
    UI:ShowPanel("skills"); frames(2)
    for t = 1, 3 do
        UI.panels.skills.tabs[t]:Click(); frames(1)
        local n = 0
        for _, node in ipairs(UI.panels.skills.nodes) do
            if node.id then
                n = n + 1
                assert(ns.ART.icons[node.id], "no icon for " .. node.id)
                node:GetScript("OnEnter")(node)
            end
        end
        assert(n == 10, "a tree should hold ten skills")
    end
    if i == 2 or i == 4 then shot("03d_tree_" .. ns.CLASS_ORDER[i]) end
    UI:CloseAllPanels()
    if i < NCLASS then UI:ShowPanel("start"); frames(2) end
end
assert(#AshenAbyssDB.chars == NCLASS)
UI:StartChar(1)
frames(30)
shot("02_town")

-- 3. Every panel opens, refreshes and closes.
for _, name in ipairs({ "char", "inv", "skills", "quests", "auto", "help" }) do
    UI:TogglePanel(name); frames(12)
    assert(UI.panels[name]:IsShown(), name .. " panel should show")
end
UI:ShowPanel("help"); frames(6)
shot("03c_help")
UI:ShowPanel("char"); UI:ShowPanel("inv"); frames(12)
shot("03_panels")
UI:CloseAllPanels()

-- 3b. The skill trees: three tabs, prerequisites, synergies.
do
    local char = G.char
    local cls = ns.CLASSES[char.class]
    local sp = UI.panels.skills
    UI:ShowPanel("skills"); frames(6)
    for t = 1, 3 do
        sp.tabs[t]:Click(); frames(3)
        assert(sp.tab == t and sp.nodes[1].id == cls.trees[t].skills[1], "tab should show its tree")
        for _, node in ipairs(sp.nodes) do
            if node.id then node:GetScript("OnEnter")(node) end
        end
    end
    -- A skill behind a prerequisite cannot be taken until the prerequisite has a point.
    local child, parent
    for _, id in ipairs(cls.skills) do
        local s = ns.SKILLS[id]
        if s.pre and s.row == 2 and (char.skills[s.pre[1]] or 0) == 0 then child, parent = id, s.pre[1]; break end
    end
    assert(child, "expected a second-tier skill with an unlearned prerequisite")
    char.level, char.skillPts = 12, 6
    assert(not G:CanLearn(child) and G:CanLearn(parent), "prerequisite should gate the skill")
    sp.tabs[ns.SKILLS[parent].tree]:Click(); frames(2)
    for _, node in ipairs(sp.nodes) do if node.id == parent then node:Click() end end
    assert((char.skills[parent] or 0) == 1 and G:CanLearn(child), "clicking a node should spend a point and open the next skill")
    for _, node in ipairs(sp.nodes) do if node.id == child then node:Click() end end
    assert((char.skills[child] or 0) == 1)
    -- Synergy: points in one skill raise another's damage.
    local withSyn
    for _, id in ipairs(cls.skills) do if ns.SKILLS[id].syn then withSyn = ns.SKILLS[id]; break end end
    local before = G:SkillSynergy(withSyn)
    local sid = next(withSyn.syn)
    char.skills[sid] = (char.skills[sid] or 0) + 5
    assert(G:SkillSynergy(withSyn) > before, "synergy should grow with points in the linked skill")
    char.skills[sid] = char.skills[sid] - 5
    if char.skills[sid] == 0 then char.skills[sid] = nil end
    frames(6)
    shot("03b_skills")
    char.level = 1
    UI:CloseAllPanels()
end

-- 4. Walk to the services by clicking and use them through their panels.
local function walkTo(kind)
    local o = G:FindObject(kind)
    G:CmdInteract(o)
    for _ = 1, 600 do
        M.step(1 / 60)
        if not G.player.intent then break end
    end
    frames(12)
    return o
end
walkTo("npc_quest")
do
    -- The quest giver speaks: offer, accept, progress, report, closing words.
    local talk = UI.panels.talk
    assert(talk:IsShown() and talk.q and talk.q.id == "a1q1" and talk.state == 0, "the quest giver should offer the first quest")
    frames(6)
    shot("04_talk")
    talk.act:Click()
    assert(G:QuestState("a1q1") == 1, "quest should be accepted")
    assert(not talk:IsShown(), "accepting should close the conversation")
    walkTo("npc_quest")
    assert(talk:IsShown() and talk.state == 1 and not talk.act:IsShown(), "an accepted quest should show as in progress")
    G.char.quests[1].a1q1 = 2
    talk:Refresh()
    assert(talk.state == 2 and talk.act:IsShown(), "a finished quest should be reportable")
    talk.act:Click()
    assert(G:QuestState("a1q1") == 3 and talk.spoken, "reporting should complete the quest and show the closing words")
    frames(6)
    shot("04b_talk_done")
    talk.act:Click()
    assert(talk.q and talk.q.id == "a1q2" and talk.state == 0, "the next quest should be offered afterwards")
    G.char.quests[1].a1q1 = nil
    talk:Refresh()
    talk.act:Click()
    assert(G:QuestState("a1q1") == 1, "the first quest should be accepted again")
    walkTo("npc_quest")
    talk.log:Click()
    assert(UI.panels.quests:IsShown() and not talk:IsShown(), "the quest log should open from the conversation")
    frames(12)
    shot("04_quests")
end
walkTo("npc_vendor")
assert(UI.panels.vendor:IsShown() and UI.panels.inv:IsShown(), "vendor and bags should open")
G.char.gold = 5000
UI.panels.vendor.buyLife:Click()
UI.panels.vendor.stock[1]:Click()
frames(12)
shot("05_vendor")
UI.panels.inv.cells[1]:Click("LeftButton")
UI.panels.vendor.sellAll:Click()
-- Enhancement and gambling at the merchant.
G.char.gold = 50000
local worn = G.char.equip.weapon
UI.panels.vendor.enh[1]:GetScript("OnEnter")(UI.panels.vendor.enh[1])
UI.panels.vendor.enh[1]:Click()
assert(worn.plus == 1, "clicking a worn item at the merchant should enhance it")
local before = #G.char.inv
UI.panels.vendor.gam[1]:GetScript("OnEnter")(UI.panels.vendor.gam[1])
UI.panels.vendor.gam[1]:Click()
assert(#G.char.inv == before + 1, "gambling should add an item to the bags")
frames(6)
-- The shared stash.
walkTo("stash")
assert(UI.panels.vault:IsShown() and UI.panels.inv:IsShown(), "stash and bags should open")
UI.panels.inv.cells[1]:Click("RightButton")
assert(#AshenAbyssDB.vault == 1 and #G.char.inv == before, "right-click should move an item into the stash")
frames(12)
shot("05b_stash")
UI.panels.vault.cells[1]:Click()
assert(#AshenAbyssDB.vault == 0 and #G.char.inv == before + 1, "clicking a stashed item should take it out")
walkTo("waygate")
assert(UI.panels.waygate:IsShown(), "waygate panel should open")
frames(12)
shot("06_waygate")
UI.panels.waygate.tabs[1]:Click()
UI.panels.waygate.zones[1]:Click()
frames(20)
assert(not G.zone.isTown, "should have travelled to the first zone")

-- 5. Manual input in the field: clicks, held buttons, keys, hover, zoom.
local l, b, w, h = M.rect(UI.viewport)
local cx, cy = l + w / 2, b + h / 2
for i = 1, 40 do
    M.click(cx + math.cos(i) * 200, cy + math.sin(i * 1.3) * 150, (i % 4 == 0) and "RightButton" or "LeftButton")
    frames(20)
end
for _, k in ipairs({ "Q", "W", "E", "R", "1", "2", "C", "I", "K", "J", "H", "M", "M", "SPACE", "ESCAPE", "ESCAPE", "X" }) do
    key(k); frames(6)
end
UI:CloseAllPanels()
UI.viewport:GetScript("OnMouseWheel")(UI.viewport, 1)
UI.viewport:GetScript("OnMouseWheel")(UI.viewport, -1)
UI.held = "LeftButton"
frames(60)
UI.held = nil
for x = 0, 1600, 97 do
    for y = 0, 900, 83 do M.hover(x, y) end
end
M.cursor.x, M.cursor.y = cx, cy

-- 6. Let the bot play through the interface for a while, at 4x speed, with screenshots on the way.
key("F")
assert(Bot.enabled, "F should enable auto-play")
G.speed = 4
local picked = { combat = false, loot = false }
for i = 1, 60 * 240 do
    M.step(1 / 60)
    if not picked.combat and i > 600 and (G.awakeCount or 0) >= 3 and #G.zone.projs + #UI.fxList >= 2 then
        picked.combat = true
        shot("07_combat")
    end
    if picked.combat and not picked.loot and #G.zone.drops >= 3 then
        picked.loot = true
        shot("08_loot")
    end
end
print(string.format("  bot via UI: level %d, kills %d, zone %s, quests done %d, deaths %d",
    G.char.level, G.char.kills, G.zone.id, (function() local n = 0 for _, s in pairs(G.char.quests[1]) do if s == 3 then n = n + 1 end end return n end)(),
    G.char.deaths))
assert(G.char.kills > 50, "the bot should have been fighting")
shot("09_later")

-- 7. Resize the window by "dragging": small, then large. Layout must follow.
local grip = M.frameAt((function() local fl, fb, fw = M.rect(UI.frame); return fl + fw - 4 end)(), (function() local _, fb = M.rect(UI.frame); return fb + 4 end)())
assert(grip and grip:GetScript("OnMouseDown"), "bottom-right resize grip should be under the corner")
grip:GetScript("OnMouseDown")(grip, "LeftButton")
UI.frame:SetSize(760, 540)
UI.frame:GetScript("OnSizeChanged")(UI.frame, 760, 540)
grip:GetScript("OnMouseUp")(grip, "LeftButton")
frames(30)
assert(math.abs(UI.vw - (760 - 18)) < 1, "viewport should follow the window width")
for _, name in ipairs({ "char", "inv" }) do UI:ShowPanel(name) end
frames(20)
shot("10_small")
UI:CloseAllPanels()
UI.frame:SetSize(1500, 860)
UI.frame:GetScript("OnSizeChanged")(UI.frame, 1500, 860)
frames(120)
assert(AshenAbyssDB.window.w and UI.nRows >= math.ceil(UI.vh / UI.TH), "depth rows should cover the new size")
assert(UI.pFloor.n > 150, "floor tiles should fill the larger view")
shot("11_large")

-- 8. Death screen, revive, closing and background play, slash commands.
G.player.life = 1
G:PlayerDie()
Bot:SetEnabled(false)
frames(10)
assert(UI.overlay.dead:IsShown(), "death overlay should show")
UI.overlay.dead.btn:Click()
frames(10)
assert(not G.player.dead and G.zone.isTown, "revive should return to town")
Bot:SetEnabled(true)
UI.frame:Hide()
local k0 = G.char.kills
for _ = 1, 60 * 60 do M.step(1 / 60) end
assert(G.char.kills > k0, "background play should continue while the window is closed")
SlashCmdList.ASHENABYSS("")
SlashCmdList.ASHENABYSS("reset")
SlashCmdList.ASHENABYSS("auto")
frames(30)

-- 8b. The endgame: level cap, Ascension ranks, Abyss tiers, set and abyssal gear.
do
    Bot:SetEnabled(false)
    UI.frame:Show()
    local char = G.char
    char.level, char.rank, char.rankXp = ns.MAX_LEVEL, 12, 400000
    char.maxDiff, char.diff = 9, 3
    for d = 1, 3 do
        char.maxAct[d] = #ns.ACTS
        for id in pairs(ns.ALL_WAYS) do char.ways[d][id] = true end
        for id in pairs(ns.ALL_DONE) do char.quests[d][id] = 3 end
    end
    G:EnterTown(5)
    assert(G:SetDifficulty(8), "an opened Abyss tier should be selectable")
    assert(G:Tier() == 5 and G:QuestState("a1q1") == 3 and G:MaxAct() == #ns.ACTS)
    local set = (char.class == "vanguard") and "corsair" or "dawnwatch"
    for pi = 1, 4 do
        local it = ns.Items.Generate(ns.rng, 104, { rarity = 5, set = set, base = ns.SETS[set].pieces[pi].base, class = char.class, tier = 5 })
        assert(it.set == set, "forced set piece")
        it.plus = pi + 2
        if pi == 1 then it.abyssal = true end
        char.inv[#char.inv + 1] = it
        assert(G:Equip(#char.inv), "set piece should be wearable")
    end
    assert(G.player.st.sets and G.player.st.sets[set] == 4, "four set pieces should count")
    for _ = 1, 6 do char.inv[#char.inv + 1] = ns.Items.Generate(ns.rng, 104, { rarity = 5, class = char.class, tier = 20 }) end
    UI:ShowPanel("char"); UI:ShowPanel("inv"); frames(12)
    local cell = UI.panels.inv.equip.weapon
    cell:GetScript("OnEnter")(cell)
    frames(4)
    shot("12_endgame")
    UI:CloseAllPanels()
    walkTo("waygate")
    assert(UI.panels.waygate:IsShown())
    UI.panels.waygate.abyssPrev:Click()
    UI.panels.waygate.abyssNext:Click()
    UI.panels.waygate.tabs[5]:Click()
    frames(12)
    shot("13_abyss_waygate")
    UI.panels.waygate.zones[8]:Click()
    frames(20)
    assert(G.zone.id == "a5z8" and G.zone.level >= 100, "should be in the last boss's lair on an Abyss tier")
    -- The last boss on the deepest tier opens the next one.
    char.diff, char.maxDiff = 9, 9
    for _, m in ipairs(G.zone.monsters) do
        if m.def.id == ns.FINAL_BOSS then G:KillMonster(m) end
    end
    assert(char.maxDiff == 10, "killing the last boss on the deepest tier should open another")
    -- Experience past the cap becomes Ascension ranks.
    local r0, pts0 = char.rank, char.statPts
    G:GainXp(G:RankNeed() * 2.5)
    assert(char.rank >= r0 + 2 and char.statPts >= pts0 + 2 * ns.RANK_POINTS, "experience at the cap should raise the rank")
    frames(20)
    shot("14_abyss_field")
    G:EnterTown(5)
    frames(5)
end

-- 9. Saved data must be plain (no functions or userdata), or WoW cannot write it.
local function plain(v, path, seen)
    local t = type(v)
    if t == "function" or t == "userdata" or t == "thread" then error("unsavable value at " .. path) end
    if t == "table" then
        seen = seen or {}
        if seen[v] then error("cycle in saved data at " .. path) end
        seen[v] = true
        for k, val in pairs(v) do plain(k, path .. ".<key>", seen); plain(val, path .. "." .. tostring(k), seen) end
        seen[v] = nil
    end
end
plain(AshenAbyssDB, "AshenAbyssDB")
-- Inscription stones: drop, pick up, transmute, set into sockets, and spell an inscription.
do
    local char = G.char
    UI:CloseAllPanels()
    G:EnterTown(1)
    frames(5)
    walkTo("npc_vendor")
    local vp = UI.panels.vendor
    assert(vp:IsShown(), "the merchant should open")
    -- A sword for hire.
    char.gold = 10000000
    vp.hire[1]:GetScript("OnEnter")(vp.hire[1])
    vp.hire[1]:Click()
    local hired = 0
    for _, a in ipairs(G.allies) do if a.hire then hired = hired + 1 end end
    assert(char.hire == "archer" and hired == 1, "hiring should put one hireling at the hero's side")
    vp.hire[2]:Click()
    hired = 0
    for _, a in ipairs(G.allies) do if a.hire then hired = hired + 1 end end
    assert(char.hire == "guard" and hired == 1, "hiring another replaces the first")
    char.stones = { ember1 = 7, storm1 = 2, frost2 = 1 }
    -- A plain weapon with three sockets, worn.
    local plain
    for _ = 1, 400 do
        local it = ns.Items.Generate(ns.rng, 40, { rarity = 1, base = char.equip.weapon.base })
        if it.sockets == 3 then plain = it; break end
    end
    assert(plain, "plain weapons should roll three sockets often enough")
    char.equip.weapon = plain
    G:Recalc()
    vp:Refresh()
    local function cell(fam, rank)
        for _, c in ipairs(vp.stones) do if c.family == fam and c.rank == rank then return c end end
    end
    cell("ember", 1):Click("RightButton")
    assert(G:StoneCount("ember", 1) == 4 and G:StoneCount("ember", 2) == 1, "three chips should make a crystal")
    -- Daybreak is ember, storm, ember.
    local before = G:CurrentPower()
    for _, pick in ipairs({ { "ember", 2 }, { "storm", 1 }, { "ember", 1 } }) do
        cell(pick[1], pick[2]):Click("LeftButton")
        assert(vp.stonePick and vp.stonePick[1] == pick[1], "clicking a stone should pick it")
        vp.enh[1]:Click("LeftButton")
    end
    assert(#plain.stones == 3 and ns.Items.Inscription(plain), "the stones should spell an inscription")
    assert(ns.Items.Inscription(plain).id == "daybreak" and G:CurrentPower() > before * 1.2, "an inscription should be strong")
    assert(ns.Items.Name(plain):find(ns.T(ns.Items.Inscription(plain).name), 1, true), "an inscribed item takes the inscription's name")
    vp.enh[1]:GetScript("OnEnter")(vp.enh[1])
    cell("frost", 2):GetScript("OnEnter")(cell("frost", 2))
    frames(6)
    shot("15_stones")
    -- A stone on the ground is picked up into the pouch.
    G:SpawnDrop(G.player.x, G.player.y, { stone = { "shade", 3 } })
    frames(3)
    G:Pickup(G.zone.drops[#G.zone.drops])
    assert(G:StoneCount("shade", 3) == 1, "a stone picked up should be counted")
    print("  stones: transmuted, socketed, inscribed " .. ns.Items.Name(plain))
end

-- The map: in the corner, laid over the whole view with the ways out named, or off.
do
    UI:CloseAllPanels()
    G:EnterZone("a1z2", nil)
    G.zone.map:revealAll()
    AshenAbyssDB.mapMode = 1
    frames(40)
    assert(UI.overlay.mini:IsShown() and UI.overlay.mini:GetWidth() < 200, "the map should start in the corner")
    UI:CycleMap()
    frames(40)
    assert(UI:MapMode() == 2 and UI.overlay.mini:GetWidth() > 400, "the second state lays the map over the view")
    shot("16_map")
    UI:CycleMap()
    frames(5)
    assert(UI:MapMode() == 0 and not UI.overlay.mini:IsShown(), "the third state hides the map")
    UI:CycleMap()
    frames(5)
    assert(UI:MapMode() == 1, "and then it is back in the corner")
end

-- Shrines and barrels in the wilds.
do
    UI:CloseAllPanels()
    Bot:SetEnabled(false)
    G:EnterZone("a1z3", nil)
    G.zone.monsters, G.zone.alive = {}, 0
    G.zone.map:revealAll()
    local shrine = G:FindObject("shrine")
    local urn = G:FindObject("urn")
    assert(shrine and urn, "a zone should hold a shrine and some barrels")
    G.player.x, G.player.y = shrine.x + 1.2, shrine.y + 1.2
    UI.camZone = nil
    frames(20)
    shot("17_shrine")
    assert(G:Interact(shrine) and shrine.used, "a shrine should be usable once")
    local sh = ns.SHRINE_BY_ID[shrine.shrine]
    assert(sh.refill or G.player.buffs["shrine_" .. sh.id], "a shrine's blessing should be on the hero")
    assert(not G:Interact(shrine), "and only once")
    G.player.x, G.player.y = urn.x + 0.8, urn.y + 0.8
    assert(G:Interact(urn) and urn.used, "a barrel should break")
    frames(10)
end

-- Death: past the first difficulty it costs experience; a one-life hero does not come back.
do
    local char = G.char
    char.diff, char.level, char.xp = 2, 50, 0
    G:GainXp(math.floor(ns.XpForLevel(50) * 0.5))
    local before = char.xp
    G:EnterZone("a1z1", nil)
    G:PlayerDie(nil)
    assert(char.xp < before and char.xp > before * 0.8, "death on Veteran should cost a twentieth of the level")
    frames(5)
    assert(UI.overlay.dead:IsShown(), "the death screen should show")
    UI.overlay.dead.btn:Click()
    frames(5)
    assert(not G.player.dead and G.zone.isTown, "an ordinary hero revives in town")
    -- A one-life hero.
    char.hardcore = true
    G:EnterZone("a1z1", nil)
    G:PlayerDie(nil)
    assert(char.fallen, "a one-life hero should be marked fallen")
    G:Respawn()
    assert(G.player.dead, "and should not revive")
    frames(5)
    UI.overlay.dead.btn:Click()
    frames(3)
    assert(UI.panels.start:IsShown(), "its death leads back to the heroes")
    local shown
    for i, c in ipairs(AshenAbyssDB.chars) do
        if c == char then shown = UI.panels.start.slots[i] end
    end
    assert(shown and not shown.play:IsShown(), "a fallen hero cannot be continued")
    char.fallen, char.hardcore = nil, nil
end

-- Sounds were asked for along the way, each an existing file, of several different kinds.
do
    local kinds = {}
    for _, f in ipairs(M.sounds) do kinds[f:match("([%a_]+)%d+%.ogg$") or "?"] = true end
    local n = 0
    for _ in pairs(kinds) do n = n + 1 end
    assert(#M.sounds > 50 and n >= 12, "sounds should play during a session (" .. #M.sounds .. " plays, " .. n .. " kinds)")
    print(string.format("  sounds: %d plays of %d kinds", #M.sounds, n))
end

print(string.format("UI test passed: %d regions created, %d screenshots, locale %s", M.created, shots, locale))
