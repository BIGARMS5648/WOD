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
for i = 1, 3 do
    UI.panels.start.cards[i].btn:Click()
    frames(5)
    assert(G.char and G.char.class == ns.CLASS_ORDER[i], "hero creation failed")
    if i < 3 then UI:ShowPanel("start"); frames(2) end
end
assert(#AshenAbyssDB.chars == 3)
UI:StartChar(1)
frames(30)
shot("02_town")

-- 3. Every panel opens, refreshes and closes.
for _, name in ipairs({ "char", "inv", "skills", "quests", "auto", "help" }) do
    UI:TogglePanel(name); frames(12)
    assert(UI.panels[name]:IsShown(), name .. " panel should show")
end
UI:ShowPanel("char"); UI:ShowPanel("inv"); frames(12)
shot("03_panels")
UI:CloseAllPanels()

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
assert(UI.panels.quests:IsShown(), "quest panel should open at the quest giver")
UI.panels.quests.blocks[1].btn:Click()
assert(G:QuestState("a1q1") == 1, "quest should be accepted")
frames(12)
shot("04_quests")
walkTo("npc_vendor")
assert(UI.panels.vendor:IsShown() and UI.panels.inv:IsShown(), "vendor and bags should open")
G.char.gold = 5000
UI.panels.vendor.buyLife:Click()
UI.panels.vendor.stock[1]:Click()
frames(12)
shot("05_vendor")
UI.panels.inv.cells[1]:Click("LeftButton")
UI.panels.vendor.sellAll:Click()
walkTo("waygate")
assert(UI.panels.waygate:IsShown(), "waygate panel should open")
frames(12)
shot("06_waygate")
UI.panels.waygate.acts[1].zones[1]:Click()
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
print(string.format("UI test passed: %d regions created, %d screenshots, locale %s", M.created, shots, locale))
