-- Development aid: display lists of the item qualities for tools/render_preview.py: gear of every
-- quality lying in the field, the bags with a tooltip, and the tooltips of unidentified,
-- superior and ethereal gear.
-- Usage: lua5.1 tests/preview_items.lua <output prefix>
local out = arg[1] or "/tmp/items"
local M = dofile("tests/wowmock.lua")
M.install(2400, 1350, "koKR")
local ns = {}
for line in io.lines("AshenAbyss/AshenAbyss.toc") do
    if line:match("%.lua%s*$") then assert(loadfile("AshenAbyss/" .. line:gsub("%s+$", "")))("AshenAbyss", ns) end
end
M.fire("ADDON_LOADED", "AshenAbyss")
local G, UI, Items, rng = ns.Game, ns.UI, ns.Items, ns.rng
rng.s = 77
SlashCmdList.ASHENABYSS("")
UI.frame:SetScale(1.5)          -- larger, so the text can be read in the picture
for _ = 1, 3 do M.step(1 / 60) end
UI.panels.start.cards[1].btn:Click()
for _ = 1, 3 do M.step(1 / 60) end
G:EnterZone("a1z3", nil)
local map = G.zone.map
local best, bd
for y = 8, map.h - 9 do
    for x = 8, map.w - 9 do
        local open = true
        for dy = -2, 2 do for dx = -3, 3 do if not map:isOpen(x + dx, y + dy) then open = false end end end
        if open then
            local d = (x - map.w / 2) ^ 2 + (y - map.h / 2) ^ 2
            if not bd or d < bd then bd, best = d, { x, y } end
        end
    end
end
G.player.x, G.player.y = best[1] + 0.5, best[2] + 0.5
map:revealAll()
for _, m in ipairs(G.zone.monsters) do m.dead, m.awake = true, false end
G.zone.monsters = {}
local char = G.char
char.level = 45
G.player.life, G.player.mana = 1e9, 1e9

-- One of each kind, as a strong monster would drop them.
local function make(opts, lvl)
    for _ = 1, 4000 do
        local it = Items.Generate(rng, lvl or 42, opts)
        if not opts.want or opts.want(it) then return it end
    end
end
local kinds = {
    make({ rarity = 5, kind = "unique", base = "sword", drop = true }),
    make({ rarity = 5, set = ns.SET_ORDER[1], drop = true }),
    make({ rarity = 3, base = "helm", drop = true }),
    make({ rarity = 2, base = "ring", drop = true }),
    make({ rarity = 2, base = "boots", drop = true }),
    make({ rarity = 1, sup = true, base = "chest" }),
    make({ rarity = 1, base = "shield", drop = true, want = function(it) return (it.sockets or 0) > 0 end }),
    make({ rarity = 1, base = "axe2h", drop = true, want = function(it) return it.eth end }),
    make({ rarity = 0, base = "gloves" }),
    make({ rarity = 1, base = "belt", ql = 8 }),
}
local px, py = G.player.x, G.player.y
-- On screen x grows with (x - y) and y with (x + y): spread them in rows across the view.
local spots = {}
for row = 0, 3 do
    for col = 0, 2 do
        local sx, sy = (col - 1) * 5.2 + ((row % 2) * 1.6), (row - 1.5) * 2.3
        spots[#spots + 1] = { (sx + sy * 2) / 2, (sy * 2 - sx) / 2 }
    end
end
for i, it in ipairs(kinds) do
    G:SpawnDrop(px + spots[i][1], py + spots[i][2], { item = it })
end
G:SpawnDrop(px + spots[11][1], py + spots[11][2], { gold = 312 })
G:SpawnDrop(px + spots[12][1], py + spots[12][2], { potion = "life" })
for _, d in ipairs(G.zone.drops) do d.t = -10 end
-- Worn gear: a helm nearly worn out (yellow) and a broken weapon (red) under the map.
local function wearable(slot, base)
    char.equip[slot] = Items.Generate(rng, 40, { rarity = 2, base = base })
    return char.equip[slot]
end
wearable("helm", "helm").dur = 2
wearable("weapon", "sword").dur = 0
G:Recalc()
UI.camZone = nil
for _ = 1, 40 do M.step(1 / 60) end
UI:CloseAllPanels()
for _ = 1, 5 do M.step(1 / 60) end
M.dump(out .. "_field.json")

-- The same things identified, in the bags; tooltips over some of them.
G.zone.drops = {}
char.inv = {}
for _, it in ipairs(kinds) do
    it.unid = nil
    char.inv[#char.inv + 1] = it
end
local unid = make({ rarity = 3, base = "chest", drop = true })
char.inv[#char.inv + 1] = unid
local crafted = make({ rarity = 4, base = "amulet" })
char.inv[#char.inv + 1] = crafted
-- Charms: a small one and a grand one carrying a skill tree.
char.inv[#char.inv + 1] = make({ base = "charm_s" })
local skiller = make({ base = "charm_g", want = function(it)
    for _, a in ipairs(it.affixes) do if a[1]:match("^tree") then return true end end
end }, 60)
char.inv[#char.inv + 1] = skiller
UI:ShowPanel("inv")
for _ = 1, 5 do M.step(1 / 60) end
local cells = UI.panels.inv.cells
-- The client draws GameTooltip itself and the preview renderer does not: draw its likeness.
local tip = CreateFrame("Frame", nil, UI.frame)
tip:SetFrameStrata("TOOLTIP")
tip:SetFrameLevel(UI.frame:GetFrameLevel() + 200)
local tipBg = UI.Solid(tip, "BACKGROUND", 0.02, 0.02, 0.04, 0.94)
tipBg:SetAllPoints()
UI.Border(tip, 0.45, 0.45, 0.5, 1, 1)
local tipLines = {}
local function tipOver(i, name)
    UI.panels.inv:Refresh()
    local c = cells[i]
    local lines = Items.Tooltip(char.inv[i], char.class, char.equip)
    local w, y = 0, -9
    for li, l in ipairs(lines) do
        local fs = tipLines[li]
        if not fs then
            fs = UI.Font(tip, (li == 1) and 15 or 12)
            fs:SetJustifyH("LEFT")
            tipLines[li] = fs
        end
        fs:ClearAllPoints()
        fs:SetPoint("TOPLEFT", tip, "TOPLEFT", 10, y)
        fs:SetText(l[1])
        fs:SetTextColor(l[2], l[3], l[4])
        fs:Show()
        w = math.max(w, fs:GetStringWidth())
        y = y - ((li == 1) and 19 or 15)
    end
    for li = #lines + 1, #tipLines do tipLines[li]:Hide() end
    tip:SetSize(w + 20, -y + 6)
    tip:ClearAllPoints()
    tip:SetPoint("TOPRIGHT", c, "TOPLEFT", -6, 0)
    tip:Show()
    for _ = 1, 3 do M.step(1 / 60) end
    M.dump(out .. "_" .. name .. ".json")
    tip:Hide()
end
tipOver(3, "rare")
tipOver(1, "unique")
tipOver(#char.inv - 1, "unid")
tipOver(6, "superior")
tipOver(8, "ethereal")
tipOver(2, "set")
tipOver(#char.inv, "charm")

-- A broken item's tooltip, then the merchant with the repair button.
char.inv[1].dur = 0
tipOver(1, "broken")
UI:CloseAllPanels()
G:EnterTown(1)
for _, o in ipairs(G.zone.objects) do if o.kind == "npc_vendor" then G.player.x, G.player.y = o.x + 1, o.y end end
char.gold = 250000
UI.camZone = nil
UI:ShowPanel("vendor")
for _ = 1, 20 do M.step(1 / 60) end
M.dump(out .. "_vendor.json")
print("wrote " .. out .. "_*.json")
