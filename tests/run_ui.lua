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

-- 1. Open the window: the title screen appears; with no hero yet, Continue is off. Choose a Hero
-- opens the start panel over it; Credits and Help open over it too.
SlashCmdList.ASHENABYSS("")
frames(3)
assert(UI.frame and UI.frame:IsShown(), "window should be open")
assert(UI.title and UI.title:IsShown(), "the title screen should be showing")
assert(not UI.hud:IsShown(), "the bar of orbs is hidden behind the title screen")
assert(UI.title.buttons[1].off, "Continue is off with no hero")
shot("00_title")
UI.title.buttons[4]:Click(); frames(2)
assert(UI.panels.credits:IsShown(), "Credits should open over the title")
UI.title.buttons[2]:Click(); frames(3)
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
    -- Every tree of every class opens with all its skills (ten, the Wildcaller's Pack fifteen), each with an icon.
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
        local want = #ns.CLASSES[ns.CLASS_ORDER[i]].trees[t].skills
        assert(n == want and n >= 10, "a tree should show all its skills")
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
-- Gambling at the merchant.
G.char.gold = 50000
local before = #G.char.inv
UI.panels.vendor.gam[1]:GetScript("OnEnter")(UI.panels.vendor.gam[1])
UI.panels.vendor.gam[1]:Click()
assert(#G.char.inv == before + 1, "gambling should add an item to the bags")
frames(6)
-- The smith: enhancement and repairs. He greets the hero with a line of small talk.
walkTo("npc_smith")
local sp = UI.panels.smith
assert(sp:IsShown() and UI.panels.inv:IsShown() and not UI.panels.vendor:IsShown(), "the smith's window replaces the merchant's")
assert(G:FindObject("npc_smith").speech, "the smith says something when spoken to")
local worn = G.char.equip.weapon
worn.dur = 1
sp:Refresh()
sp.enh[1]:GetScript("OnEnter")(sp.enh[1])
sp.enh[1]:Click()
assert(worn.plus == 1, "clicking a worn item at the smith should enhance it")
sp.repair:Click()
assert(ns.Items.Dur(worn) == ns.Items.MaxDur(worn), "the smith mends worn gear")
worn.dur = 3
sp:Refresh()
frames(12)
shot("05c_smith")
worn.dur = nil
-- The captain of hirelings.
walkTo("npc_captain")
local cp = UI.panels.captain
assert(cp:IsShown(), "the captain's window should open")
frames(12)
shot("05d_captain")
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

-- 6. Let the bot play through the interface for a while (16 game minutes), with screenshots on the way.
key("F")
assert(Bot.enabled, "F should enable auto-play")
assert(not UI.speedBtn and not UI.CycleSpeed, "there is no game-speed setting")
local picked = { combat = false, loot = false }
for i = 1, 60 * 960 do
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
do
    -- At the smallest width the last slot (recall) must stay clear of the mana orb.
    local rl, _, rw = M.rect(UI.hud.recall)
    local ol, _, ow = M.rect(UI.hud.manaOrb.back)
    assert(rl + rw <= ol + ow * (0.5 - 0.449) + 2, "the HUD slots run into the mana orb at the smallest width")
end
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
    -- A hero raised to the cap at a stroke has not spent its points: enough might and agility for the gear.
    char.stats.might, char.stats.agility = 300, 300
    G:Recalc()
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
    walkTo("npc_captain")
    local vp = UI.panels.captain
    assert(vp:IsShown(), "the captain should open")
    -- A sword for hire.
    char.gold = 10000000
    vp.rows[1].btn:GetScript("OnEnter")(vp.rows[1].btn)
    vp.rows[1].btn:Click()
    local hired = 0
    for _, a in ipairs(G.allies) do if a.hire then hired = hired + 1 end end
    assert(char.hire == "archer" and hired == 1, "hiring should put one hireling at the hero's side")
    vp.rows[2].btn:Click()
    hired = 0
    for _, a in ipairs(G.allies) do if a.hire then hired = hired + 1 end end
    assert(char.hire == "guard" and hired == 1, "hiring another replaces the first")
    char.stones = { ember1 = 7, storm1 = 2, frost2 = 1 }
    -- A plain weapon with three sockets, worn.
    local plain
    for _ = 1, 400 do
        local it = ns.Items.Generate(ns.rng, 40, { rarity = 1, base = "sword" })
        if it.sockets == 3 then plain = it; break end
    end
    assert(plain, "plain weapons should roll three sockets often enough")
    if not ns.Items.Usable(plain, char.class) then
        plain.base = char.equip.weapon.base
        plain.sockets = math.min(3, ns.MaxSockets(plain.base))
    end
    char.equip.weapon = plain
    if ns.BASES[plain.base].twoHand then char.equip.offhand = nil end
    G:Recalc()
    -- The crucible opens anywhere, from the menu or with U.
    UI:CloseAllPanels()
    UI:OnKey("U")
    local fp = UI.panels.forge
    assert(fp:IsShown() and UI.panels.inv:IsShown(), "U should open the crucible beside the bags")
    local function cell(fam, rank)
        for _, c in ipairs(fp.stones) do if c.family == fam and c.rank == rank then return c end end
    end
    -- Three chips in the pot make a crystal.
    for _ = 1, 3 do cell("ember", 1):Click("LeftButton") end
    assert(#fp.stonesIn == 3 and G:CrucibleRecipe({}, fp.stonesIn) == "fuse", "three chips should fit the fuse recipe")
    fp.work:Click()
    assert(G:StoneCount("ember", 1) == 4 and G:StoneCount("ember", 2) == 1, "three chips should make a crystal")
    assert(#fp.stonesIn == 0, "the pot empties after working")
    -- Daybreak is ember, storm, ember: pick each stone and set it into the worn weapon.
    local before = G:CurrentPower()
    for _, pick in ipairs({ { "ember", 2 }, { "storm", 1 }, { "ember", 1 } }) do
        cell(pick[1], pick[2]):Click("RightButton")
        assert(fp.stonePick and fp.stonePick[1] == pick[1], "right-clicking a stone should pick it")
        fp.worn[1]:Click("LeftButton")
        fp.stonePick = nil
    end
    assert(#plain.stones == 3 and ns.Items.Inscription(plain), "the stones should spell an inscription")
    assert(ns.Items.Inscription(plain).id == "daybreak" and G:CurrentPower() > before * 1.2, "an inscription should be strong")
    assert(ns.Items.Name(plain):find(ns.T(ns.Items.Inscription(plain).name), 1, true), "an inscribed item takes the inscription's name")
    fp.worn[1]:GetScript("OnEnter")(fp.worn[1])
    frames(6)
    shot("15_stones")
    UI.HideTip()

    -- The other recipes, through the bag and the pot.
    local Items = ns.Items
    local function bagCell(item)
        UI.panels.inv:Refresh()
        for i, it in ipairs(char.inv) do if it == item then return UI.panels.inv.cells[i] end end
    end
    local function gen(rarity, base, lvl)
        local it = Items.Generate(ns.rng, lvl or 40, { rarity = rarity, base = base })
        it.sockets, it.stones = nil, nil
        Items.Invalidate(it)
        char.inv[#char.inv + 1] = it
        return it
    end
    char.inv = {}
    char.level = math.max(char.level, 50)
    char.stones = { iron2 = 2, iron3 = 3, shade1 = 2, frost1 = 4, frost3 = 3, ember3 = 2, storm3 = 2, blood1 = 1, venom1 = 1, dawn2 = 1 }
    -- Pierce: a plain chest gets all the sockets it can have.
    local chest = gen(1, "chest")
    bagCell(chest):Click("LeftButton")
    assert(fp:Holds(chest), "a click on a carried item puts it into the open crucible")
    cell("iron", 2):Click("LeftButton")
    assert(G:CrucibleRecipe(fp:Indices(), fp.stonesIn) == "pierce")
    fp.work:Click()
    assert(chest.sockets == ns.MaxSockets("chest") and G:StoneCount("iron", 2) == 1, "pierce should give the most sockets")
    -- Set a stone into a carried item, then scour it out.
    cell("frost", 1):Click("RightButton")
    bagCell(chest):Click("LeftButton")
    fp.stonePick = nil
    assert(chest.stones and #chest.stones == 1, "a picked stone goes into a carried item's socket")
    assert(G:Combine({ 1 }, { { "shade", 1 } }) == "scour" and not chest.stones and chest.sockets == 4, "scour empties sockets")
    -- Forge: a normal or magic item without sockets and three stones of a kind make a crafted item
    -- with that kind's affixes. Rings are never normal: this one is magic.
    local ring = gen(1, "ring")
    assert(ring.rarity == 2, "rings and amulets are always magic or better")
    local id = G:Combine({ 2 }, { { "frost", 1 }, { "frost", 1 }, { "frost", 1 } })
    assert(id == "forge" and ring.rarity == 4 and #ring.affixes >= 3, "forge should make a crafted item")
    local themed = 0
    for _, a in ipairs(ring.affixes) do
        for _, t in ipairs(ns.STONE_THEME.frost) do if a[1] == t then themed = themed + 1 end end
    end
    assert(themed >= 2, "a forged item carries two affixes of the stone's kind")
    -- Reforge: the same crafted item, new affixes, one of the stone's kind for certain.
    char.stones.ember3 = char.stones.ember3 + 3
    assert(G:Combine({ 2 }, { { "ember", 3 }, { "ember", 3 }, { "ember", 3 } }) == "reforge" and ring.rarity == 4, "reforge keeps the rarity")
    -- Temper: a legendary grows towards the hero's level.
    local leg = gen(5, nil, 30)
    local was = Items.Stats(leg)
    local n = #char.inv
    assert(G:Combine({ n }, { { "ember", 3 }, { "storm", 3 } }) == "temper" and leg.ilvl == 35, "temper raises the item level by five")
    assert(was ~= Items.Stats(leg), "a tempered item is computed anew")
    -- Salvage, split, shift and meld.
    local epic = gen(4, "helm")
    assert(G:Combine({ #char.inv }, {}) == "salvage" and not fp:Holds(epic), "an epic melts into a stone")
    local total = 0
    for _, fam in ipairs(ns.STONE_ORDER) do total = total + G:StoneCount(fam, 2) end
    assert(total >= 2, "salvaging an epic should give a crystal")
    assert(G:Combine({}, { { "frost", 3 } }) == "split" and G:StoneCount("frost", 2) >= 2, "a stone splits into two of the rank below")
    assert(G:Combine({}, { { "shade", 1 }, { "blood", 1 }, { "venom", 1 } }) == "shift", "three different stones shift into two others")
    local r1, r2, r3 = gen(3, "sword", 20), gen(3, "ring", 44), gen(3, "belt", 31)
    local count = #char.inv
    local mid, made = G:Combine({ count - 2, count - 1, count }, {})
    assert(mid == "meld" and #char.inv == count - 2 and made.rarity == 3 and made.base == "sword" and made.ilvl == 44,
        "three rares meld into one of the first one's type at the highest level")
    assert(not G:Combine({ 1 }, { { "dawn", 2 } }), "what fits no recipe does nothing")
    assert(r1 and r2 and r3)
    -- The pot with something in it, then the two books.
    bagCell(ring):Click("LeftButton")
    char.stones.storm2 = 2
    cell("storm", 2):Click("LeftButton")
    cell("storm", 2):Click("LeftButton")
    fp:Refresh()
    frames(4)
    shot("15b_crucible")
    fp.tabs[2]:Click()
    frames(3)
    shot("15c_recipes")
    fp.tabs[3]:Click()
    fp.next:Click()
    frames(3)
    shot("15d_inscriptions")
    fp.tabs[1]:Click()
    fp.clear:Click()
    -- Every inscription can be made in something, and no two answer to the same stones.
    local seenSeq = {}
    for _, ins in ipairs(ns.INSCRIPTIONS) do
        local key = ins.slot .. (ins.two and "2" or "") .. (ins.shield and "s" or "") .. ":" .. table.concat(ins.seq, ",")
        assert(not seenSeq[key], "two inscriptions share " .. key)
        seenSeq[key] = true
        local fits = false
        for _, bid in ipairs(ns.BASE_LIST) do
            local b = ns.BASES[bid]
            if b.slot == ins.slot and ns.MaxSockets(bid) >= #ins.seq and (not ins.two or b.twoHand) and (not ins.shield or b.block) then
                fits = true
                local it = { base = bid, ilvl = 50, rarity = 1, q = 1, sockets = #ins.seq, stones = {} }
                for i, fam in ipairs(ins.seq) do it.stones[i] = { fam, 3 } end
                if #ins.seq == it.sockets then
                    local got = Items.Inscription(it)
                    assert(got and (got.id == ins.id or (not got.two and not got.shield)), "wrong inscription for " .. ins.id)
                    Items.Tooltip(it, char.class, char.equip)
                end
            end
        end
        assert(fits, "no base can carry " .. ins.id)
    end
    -- Every legendary and set piece can be generated and described.
    for _, l in ipairs(ns.LEGENDARIES) do
        local it = Items.fixedItem(l.base, 70, l.stats, l.flat)
        it.leg = l.id
        for _, line in ipairs(Items.Tooltip(it, char.class, char.equip)) do
            assert(not line[1]:find("^%l+%d? %d"), "a stat without a description on " .. l.id .. ": " .. line[1])
        end
    end
    for _, sid in ipairs(ns.SET_ORDER) do
        for pi, piece in ipairs(ns.SETS[sid].pieces) do
            local it = Items.fixedItem(piece.base, 70, piece.stats, piece.flat)
            it.set, it.piece = sid, pi
            for _, line in ipairs(Items.Tooltip(it, char.class, char.equip)) do
                assert(not line[1]:find("^%l+%d? %d") and not line[1]:find(" %l+%d? %d+$"), "an undescribed stat in set " .. sid .. ": " .. line[1])
            end
        end
    end
    UI:CloseAllPanels()
    -- A stone on the ground is picked up into the pouch.
    G:SpawnDrop(G.player.x, G.player.y, { stone = { "shade", 3 } })
    frames(3)
    G:Pickup(G.zone.drops[#G.zone.drops])
    assert(G:StoneCount("shade", 3) == 1, "a stone picked up should be counted")
    print("  crucible: fused, socketed, inscribed " .. ns.Items.Name(plain) .. "; " .. #ns.RECIPES .. " recipes; "
        .. #ns.INSCRIPTIONS .. " inscriptions, " .. #ns.LEGENDARIES .. " legendaries, " .. #ns.SET_ORDER .. " sets")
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
    -- (The zone before this one may have been blighted and too much for the test hero.)
    if G.player.dead then G:Respawn() end
    char.diff, char.level, char.xp = 2, 50, 0
    G:GainXp(math.floor(ns.XpForLevel(50) * 0.5))
    local before = char.xp
    G:EnterZone("a1z1", nil)
    assert(not G.player.dead, "the hero should be alive before the death test")
    G:PlayerDie(nil)
    assert(char.xp < before and char.xp > before * 0.8, "death on Veteran should cost a twentieth of the level ("
        .. before .. " -> " .. char.xp .. ", level " .. char.level .. ")")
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

-- Unlearning, level requirements, monster kinds, the blight, the stash's tabs and the music.
do
    local char = G.char
    for i, c in ipairs(AshenAbyssDB.chars) do
        if c == char then UI:StartChar(i) end
    end
    char = G.char
    char.diff = 1
    frames(5)
    local Items = ns.Items
    G:EnterTown(1)
    frames(3)
    assert(not G.player.dead, "the hero died during: start")
    assert(MUSIC_NOW and MUSIC_NOW:find("town.ogg", 1, true), "the town's music should play in town")
    -- Unlearning skills returns every point but the first skill's, free once.
    char.respec, char.gold = 1, 0
    local spent = 0
    for id, r in pairs(char.skills) do
        local cls = ns.CLASSES[char.class]
        spent = spent + r - ((id == cls.first or id == cls.second) and 1 or 0)
    end
    local had = char.skillPts
    assert(spent > 0 and G:RespecCost() == 0 and G:Respec("skills"), "a free unlearning should work")
    assert(char.skillPts == had + spent and char.respec == 0, "every skill point should come back")
    assert(G:RespecCost() > 0 and not G:Respec("stats"), "the next one costs gold the hero does not have")
    char.gold = G:RespecCost()
    local pts = char.statPts
    assert(G:Respec("stats") and char.statPts > pts and char.gold == 0, "attributes are unlearned for gold")
    ns.Bot:SpendPoints()
    assert(char.skillPts == 0 or char.statPts == 0, "auto-play spends the points again")
    UI:ShowPanel("skills")
    UI:ShowPanel("char")
    frames(3)
    assert(not G.player.dead, "the hero died during: respec")
    -- Gear above the hero's level cannot be worn.
    local lvl = char.level
    char.level = 10
    local high = Items.Generate(ns.rng, 60, { rarity = 3, base = "ring" })
    char.inv = { high }
    assert(Items.ReqLevel(high) > 10 and G:PowerWith(high) == 0 and not G:Equip(1), "gear above the hero's level stays in the bag")
    char.level = lvl
    assert(G:Equip(1), "and goes on once the level is there")
    -- Every monster is of a kind, and gear made against that kind hurts it more.
    G:EnterZone("a1z1", nil)
    frames(3)
    local m
    for _, x in ipairs(G.zone.monsters) do if not x.dead then m = x; break end end
    assert(m and ns.MONSTER_KINDS[m.kind], "every monster should be of a kind")
    m.maxLife, m.life = 1e9, 1e9
    G.player.st.sunder, G.player.st.execute = 0, 0
    local plain = G:Hit(G.player, m, { fire = 1000 })
    G.player.st.slay[m.kind] = 100
    m.life = 1e9
    local keen = G:Hit(G.player, m, { fire = 1000 })
    assert(keen >= plain * 1.9, "a slayer's bonus should raise damage to that kind (" .. plain .. " -> " .. keen .. ")")
    G:Recalc()
    assert(not G.player.dead, "the hero died during: slay")
    -- The blight settles on a found zone, raises its monsters to the hero's level and moves on.
    char.diff = 1
    for _, z in ipairs(ns.ZONE_ORDER) do if z.act == 1 then char.ways[1][z.id] = true end end
    G.blightSlot = nil
    local bz = G:Blight()
    assert(bz and not ns.ZONES[bz].boss, "the blight should lie on a found zone that is no boss's lair")
    G:EnterZone(bz, nil)
    assert(G.zone.blight and G.zone.level >= char.level + 1, "a blighted zone is of the hero's level or better")
    frames(4)
    shot("18_blight")
    local moved = false
    for _ = 1, 12 do
        char.played = char.played + ns.BLIGHT_TIME
        if G:Blight() ~= bz then moved = true; break end
    end
    assert(moved, "the blight should move on with time")
    assert(not G.player.dead, "the hero died during: blight")
    -- Seals drop from the lords on Torment; three open the Sealed Chamber, where three lords wait.
    char.diff, char.maxDiff = 3, 3
    char.seals = {}
    assert(not G:CanOpenSeal(), "no seals, no chamber")
    G:EnterZone("a5z8", nil)
    local lord
    for _, x in ipairs(G.zone.monsters) do if x.rarity == 3 then lord = x end end
    local got = 0
    for _ = 1, 40 do
        G:SealKill(lord)
        got = char.seals.night or 0
        if got > 0 then break end
    end
    assert(got > 0, "the last lord should leave a seal on Torment now and then")
    char.seals = { tide = 1, eclipse = 1, night = 2 }
    G:EnterTown(5)
    frames(3)
    walkTo("waygate")
    local wp = UI.panels.waygate
    assert(wp:IsShown() and not wp.seal.disabled, "with three seals the chamber can be opened at the waygate")
    wp.seal:GetScript("OnEnter")(wp.seal)
    frames(2)
    shot("19_seal_waygate")
    wp.seal:Click()
    assert(G.zone.id == ns.SEAL_ZONE and char.seals.night == 1 and char.seals.tide == 0, "opening it spends one seal of each kind")
    local lords = {}
    for _, x in ipairs(G.zone.monsters) do if x.rarity == 3 then lords[#lords + 1] = x end end
    assert(#lords == 3 and G.zone.level >= char.level + 2, "three lords wait in the chamber, above the hero's level")
    assert(not char.ways[3][ns.SEAL_ZONE], "the chamber is no waygate destination")
    local dropsBefore, top = #G.zone.drops, char.maxDiff
    for _, x in ipairs(lords) do G:KillMonster(x, {}) end
    local legs = 0
    for i = dropsBefore + 1, #G.zone.drops do
        local d = G.zone.drops[i]
        if d.item and d.item.rarity == 5 then legs = legs + 1 end
    end
    assert(legs >= 2 and char.sealsBroken == 1 and char.maxDiff == top, "the chamber's hoard: two legendaries, and no tier opened")
    frames(4)
    char.diff, char.maxDiff = 1, math.max(char.maxDiff, 1)
    -- The stash has four tabs.
    G:EnterTown(1)
    frames(3)
    walkTo("stash")
    local vp = UI.panels.vault
    assert(vp:IsShown(), "the stash should open (dead=" .. tostring(G.player.dead) .. ", bot=" .. tostring(ns.Bot.enabled)
        .. ", town=" .. tostring(G.zone.isTown) .. ", intent=" .. tostring(G.player.intent) .. ")")
    assert(#vp.pages == 4 and ns.VAULT_SIZE == 240, "the stash should have four tabs of sixty")
    AshenAbyssDB.vault = {}
    G.vault = AshenAbyssDB.vault
    for i = 1, 61 do G.vault[i] = Items.Generate(ns.rng, 20, { rarity = 2 }) end
    vp.pages[2]:Click()
    assert(vp.cells[1].item == G.vault[61] and not vp.cells[2].item, "the second tab shows the sixty-first item")
    char.inv = {}
    vp.cells[1]:Click()
    assert(#G.vault == 60 and #char.inv == 1, "taking from the second tab takes the right item")
    AshenAbyssDB.vault = {}
    G.vault = AshenAbyssDB.vault
    UI:CloseAllPanels()
    -- Music stops with the window.
    UI.frame:Hide()
    assert(not MUSIC_NOW, "music should stop when the window closes")
    UI.frame:Show()
    frames(3)
    assert(MUSIC_NOW and (MUSIC_PLAYS or 0) >= 3, "and start again when it opens")
    print("  unlearning, level requirements, monster kinds, blight, sealed chamber, stash tabs, music: ok (" .. MUSIC_PLAYS .. " tracks started)")
end

-- The corner handle resizes the window and sits above the HUD.
do
    local g = UI.sizeGrip
    assert(g and g.strata == "DIALOG", "the resize handle must sit above the HUD")
    g:GetScript("OnEnter")(g)
    g:GetScript("OnMouseDown")(g)
    assert(UI.sizing, "pressing the corner starts resizing")
    g:GetScript("OnMouseUp")(g)
    g:GetScript("OnLeave")(g)
    assert(not UI.sizing, "and letting go stops")
end

-- Comparing gear: the worn item shows in a tooltip of its own beside the hovered one.
do
    local char = G.char
    -- (the deaths above left the hero's gear on his corpse: he needs a weapon in hand to compare)
    char.equip.weapon = char.equip.weapon or ns.Items.Generate(ns.rng, char.level, { rarity = 1, base = "sword" })
    local base = char.equip.weapon.base
    char.inv = { ns.Items.Generate(ns.rng, char.level, { rarity = 3, base = base }) }
    UI:ShowPanel("inv")
    local cell = UI.panels.inv.cells[1]
    cell:GetScript("OnEnter")(cell)
    local tip = _G.AshenAbyssCompareTip
    assert(GameTooltip:IsShown() and tip and tip:IsShown(), "hovering an item should open two tooltips")
    assert(tip.lines[1] == ns.tr("현재 착용", "Equipped"), "the second tooltip shows what is worn")
    for _, l in ipairs(GameTooltip.lines) do
        assert(l ~= ns.tr("현재 착용", "Equipped"), "the worn item is no longer folded into the first tooltip")
    end
    cell:GetScript("OnLeave")(cell)
    assert(not tip:IsShown(), "both close together")
    UI:CloseAllPanels()
end

-- The bestiary: the pre-rendered creatures around the hero, fighting, flinching and fallen.
do
    local char = G.char
    char.diff = 1
    G:EnterZone("a4z3", nil)
    local p = G.player
    for _, m in ipairs(G.zone.monsters) do m.dead, m.deadT = true, 99 end
    G.zone.monsters = {}
    local kinds = { "legion", "colossus", "voidhound", "cinderbat", "hierophant", "wight", "mauler", "shambler", "hulk", "skitter" }
    local placed = {}
    -- Somewhere open: a floor cell with room all round.
    local map = G.zone.map
    for _ = 1, 4000 do
        local x, y = math.random(4, map.w - 4) + 0.5, math.random(4, map.h - 4) + 0.5
        local ok = true
        for dx = -4, 4 do for dy = -4, 4 do
            if not map:canFit(x + dx, y + dy, 0.3) then ok = false end
        end end
        if ok then p.x, p.y = x, y; break end
    end
    G.camZone = nil
    G:UpdateVision(true)
    frames(2)
    for i, id in ipairs(kinds) do
        local a = (i - 1) / #kinds * math.pi * 2
        local x, y = p.x + math.cos(a) * 3.2, p.y + math.sin(a) * 3.2
        if map:canFit(x, y, 0.4) then
            local m = G:SpawnMonster({ type = id, x = x, y = y, pack = 0, rarity = (i == 2) and 1 or 0 })
            m = m or G.zone.monsters[#G.zone.monsters]
            placed[#placed + 1] = m
        end
    end
    assert(#placed >= 6, "room for the bestiary")
    for i, m in ipairs(placed) do
        assert(ns.ART.sprites[m.sprite], "a creature without art: " .. tostring(m.sprite))
        G.FaceTo(m, p.x, p.y)
        m.awake = true
        if i % 3 == 0 then G.SetAnim(m, "attack"); m.animT = 0.2 end
        if i % 3 == 1 then m.flinchT = G.time + 0.15 end
    end
    frames(2)
    for i, m in ipairs(placed) do
        if i % 3 == 0 then G.SetAnim(m, "attack"); m.animT = 0.2 end
        if i % 3 == 1 then m.flinchT = G.time + 0.15 end
    end
    G:KillMonster(placed[#placed], { crit = true })
    placed[#placed].deadT = 1.5
    G.time = G.time + 0.0001
    UI:Render(0.001)
    shot("20_bestiary")
    print("  bestiary: " .. #placed .. " creatures drawn")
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
