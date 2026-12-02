-- Ashen Abyss: panels (character, bags, skills, quests, vendor, waygate, auto-play, start, help).
local ADDON, ns = ...
local G, Bot, Items, T, UI = ns.Game, ns.Bot, ns.Items, ns.T, ns.UI
local floor, ceil, min, max = math.floor, math.ceil, math.min, math.max
local SKILLS, CLASSES = ns.SKILLS, ns.CLASSES
local tr = ns.tr

local LEFT = { char = true, skills = true, quests = true, vendor = true, smith = true, captain = true, waygate = true, vault = true, talk = true,
    forge = true, merc = true }
local RIGHT = { inv = true, auto = true }
UI.LEFT_PANELS, UI.RIGHT_PANELS = LEFT, RIGHT
local SERVICE = { quests = "npc_quest", vendor = "npc_vendor", smith = "npc_smith", captain = "npc_captain", waygate = "waygate",
    vault = "stash", talk = "npc_quest" }

---------------------------------------------------------------------------
-- Panel framework
---------------------------------------------------------------------------
local panelCount = 0

local function makePanel(name, w, h, title)
    local p = CreateFrame("Frame", nil, UI.viewport)
    p:SetSize(w, h)
    p:SetFrameLevel(UI.overlay:GetFrameLevel() + 10)
    p:EnableMouse(true)
    panelCount = panelCount + 1
    p.skin = UI.Skin(p, w, h, 14, panelCount)
    p.headStrip = UI.Strip(p, "BORDER")
    p.headStrip:SetPoint("TOPLEFT", p, "TOPLEFT", 7, -7)
    p.headStrip:SetPoint("TOPRIGHT", p, "TOPRIGHT", -7, -7)
    p.headStrip:SetHeight(24)
    p.title = UI.TitleFont(p, 15)
    p.title:SetPoint("TOPLEFT", p, "TOPLEFT", 14, -11)
    p.title:SetText(title)
    p.title:SetTextColor(0.95, 0.8, 0.45)
    local close = UI.JewelButton(p, "ui_close", 32, function() UI:HidePanel(name) end)
    close:SetPoint("TOPRIGHT", p, "TOPRIGHT", -9, -9)
    p.panelName, p.baseW, p.baseH = name, w, h
    p:Hide()
    UI.panels[name] = p
    return p
end

function UI:LayoutPanels()
    if not self.vh then return end
    for name, p in pairs(self.panels) do
        -- Side panels stop short of the orbs, which rise over the bottom corners of the view.
        local room = self.vh - 16 - ((LEFT[name] or RIGHT[name]) and 40 or 0)
        local scale = min(1, room / p.baseH, (self.vw - 16) / p.baseW)
        if scale < 0.5 then scale = 0.5 end
        p:SetScale(scale)
        p:ClearAllPoints()
        if LEFT[name] then
            p:SetPoint("TOPLEFT", self.viewport, "TOPLEFT", 8 / scale, -8 / scale)
        elseif RIGHT[name] then
            p:SetPoint("TOPRIGHT", self.viewport, "TOPRIGHT", -8 / scale, -8 / scale)
        else
            p:SetPoint("CENTER", self.viewport, "CENTER", 0, 0)
        end
    end
end

function UI:ShowPanel(name)
    local p = self.panels[name]
    if not p then return end
    if name ~= "start" and name ~= "help" and name ~= "credits" and not G.char then return end
    for other, op in pairs(self.panels) do
        if other ~= name and op:IsShown() then
            if (LEFT[name] and LEFT[other]) or (RIGHT[name] and RIGHT[other])
                or (not LEFT[name] and not RIGHT[name]) or (not LEFT[other] and not RIGHT[other]) then
                op:Hide()
            end
        end
    end
    if not p:IsShown() then ns.Sound.Play((name == "story" or name == "talk" or name == "quests") and "page" or "open") end
    p:Show()
    self:ClosePicker()
    if p.Refresh then p:Refresh() end
end

function UI:HidePanel(name)
    local p = self.panels[name]
    if p then p:Hide() end
    GameTooltip:Hide()
end

function UI:TogglePanel(name)
    local p = self.panels[name]
    if not p then return end
    if p:IsShown() then self:HidePanel(name) else self:ShowPanel(name) end
end

function UI:CloseTopPanel()
    if self.picker and self.picker:IsShown() then
        self.picker:Hide()
        return true
    end
    local any = false
    for name, p in pairs(self.panels) do
        if p:IsShown() and name ~= "start" then
            p:Hide()
            any = true
        end
    end
    GameTooltip:Hide()
    return any
end

function UI:CloseAllPanels()
    for _, p in pairs(self.panels) do p:Hide() end
    self:ClosePicker()
end

function UI:UpdatePanels()
    self.panelT = (self.panelT or 0) + 1
    if self.panelT < 8 then return end
    self.panelT = 0
    for name, p in pairs(self.panels) do
        if p:IsShown() then
            local kind = SERVICE[name]
            if kind and name ~= "quests" and not G:Near(kind, 5) then
                p:Hide()
            elseif p.Refresh then
                p:Refresh()
            end
        end
    end
end

---------------------------------------------------------------------------
-- Shared widgets
---------------------------------------------------------------------------
-- A recessed slab covering part of a panel (x, y from the panel's top-left corner).
local function slab(p, x, y, w, h)
    local f = CreateFrame("Frame", nil, p)
    f:SetSize(w, h)
    f:SetPoint("TOPLEFT", p, "TOPLEFT", x, -y)
    f:SetFrameLevel(p:GetFrameLevel())
    UI.Inset(f)
    return f
end

local PIP_HUE = { jewel = { 0.85, 0.45, 0.9 }, ember = { 1, 0.45, 0.15 }, frost = { 0.35, 0.6, 1 }, storm = { 1, 0.95, 0.4 }, blood = { 0.8, 0.1, 0.2 },
                  shade = { 0.65, 0.4, 1 }, venom = { 0.3, 0.9, 0.3 }, dawn = { 1, 1, 0.9 }, iron = { 0.6, 0.6, 0.6 } }

local function itemCell(parent, size)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(size, size)
    b.bg = UI.SlotBg(b)
    b.icon = UI.Icon(b, size - 6, "ARTWORK")
    b.icon:SetPoint("CENTER", b, "CENTER", 0, 0)
    -- Outline of what belongs in an empty equipment slot.
    b.ghost = b:CreateTexture(nil, "BORDER")
    b.ghost:SetTexture(UI.File("ui_doll"))
    b.ghost:SetPoint("TOPLEFT", b, "TOPLEFT", 1, -1)
    b.ghost:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -1, 1)
    b.ghost:Hide()
    function b:SetDoll(slot)
        local d = ns.ART.doll[slot]
        if not d then return end
        self.doll = true
        self.ghost:SetTexCoord((d[1] + 1) / 512, (d[1] + 63) / 512, (d[2] + 1) / 128, (d[2] + 63) / 128)
    end
    b.edges = UI.Border(b, 0.3, 0.3, 0.3, 1)
    b.mark = UI.Font(b, 12)
    b.mark:SetPoint("TOPRIGHT", b, "TOPRIGHT", -1, -1)
    b.subText = UI.Font(b, 9)
    b.subText:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 2, 2)
    b.subText:SetTextColor(0.8, 0.8, 0.8)
    b.plusText = UI.Font(b, 10)
    b.plusText:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -1, 2)
    b.plusText:SetTextColor(1, 0.85, 0.4)
    b.abyss = UI.Solid(b, "OVERLAY", 0.7, 0.45, 1, 0.9)
    b.abyss:SetSize(6, 6)
    b.abyss:SetPoint("TOPLEFT", b, "TOPLEFT", 2, -2)
    b.abyss:Hide()
    b.hl = UI.Solid(b, "HIGHLIGHT", 1, 1, 1, 0.18)
    b.hl:SetAllPoints()
    -- Sockets: a pip for each along the bottom, dark while empty, the stone's colour once filled.
    b.pips = {}
    for i = 1, 4 do
        local pip = UI.Solid(b, "OVERLAY", 0.1, 0.1, 0.1, 1)
        pip:SetSize(5, 5)
        pip:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 2 + (i - 1) * 6, 2)
        pip:Hide()
        b.pips[i] = pip
    end
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    function b:SetItem(item, mark, placeholder)
        self.item = item
        for i = 1, 4 do
            local pip = self.pips[i]
            if item and item.sockets and i <= item.sockets then
                local sn = item.stones and item.stones[i]
                -- The gem art is tinted by these colours; as a flat pip they need their own hue.
                local hue = sn and PIP_HUE[sn[1]]
                pip:SetVertexColor(hue and hue[1] or 0.12, hue and hue[2] or 0.12, hue and hue[3] or 0.12, 1)
                pip:Show()
            else
                pip:Hide()
            end
        end
        local r, g, bl, ea = 0.3, 0.3, 0.3, 0
        if self.doll then
            if item then self.ghost:Hide() else self.ghost:Show() end
        end
        if item then
            UI.SetIcon(self.icon, Items.Icon(item))
            -- Broken gear, and gear the hero cannot use (class, level, might or agility), shows red,
            -- as in Diablo II.
            local char = G.char
            local unusable
            if self.forMerc then
                -- The hireling's own cells: only its level counts.
                local mc = G:Merc()
                unusable = mc and mc.level < Items.ReqLevel(item)
            else
                unusable = char and (not Items.Usable(item, char.class) or char.level < Items.ReqLevel(item)
                    or not G:MeetsReq(item))
            end
            if Items.Broken(item) or unusable then self.icon:SetVertexColor(1, 0.3, 0.25) else self.icon:SetVertexColor(1, 1, 1) end
            ea = 1
            if item.rarity ~= 1 then r, g, bl = Items.Color(item) else r, g, bl = 0.45, 0.45, 0.45 end
            self.subText:SetText("")
            self.plusText:SetText((item.plus and item.plus > 0) and ("+" .. item.plus) or "")
            if item.abyssal then self.abyss:Show() else self.abyss:Hide() end
        else
            self.icon:Hide()
            self.subText:SetText((not self.doll) and placeholder or "")
            self.plusText:SetText("")
            self.abyss:Hide()
        end
        for _, e in ipairs(self.edges) do e:SetVertexColor(r, g, bl, ea) end
        self.mark:SetText(mark or "")
    end
    return b
end

local function itemTip(owner, item, hints, compare)
    local lines = Items.Tooltip(item, G.char.class, G.char.equip)
    local worn
    if compare then
        local slot = Items.SlotOf(item)
        local eq = G.char.equip[(slot == "ring") and "ring1" or slot]
        if eq and eq ~= item then
            worn = { { tr("현재 착용", "Equipped"), 0.6, 0.6, 0.6 } }
            for _, l in ipairs(Items.Tooltip(eq, G.char.class, G.char.equip)) do worn[#worn + 1] = l end
        end
        if Items.Usable(item, G.char.class) then
            local diff = (G:PowerWith(item) / max(1, G:CurrentPower()) - 1) * 100
            local txt = string.format("%s %+.1f%%", tr("전투력 변화:", "Power change:"), diff)
            lines[#lines + 1] = { txt, (diff >= 0) and 0.4 or 1, (diff >= 0) and 1 or 0.4, 0.4 }
        end
    end
    if hints then
        lines[#lines + 1] = { " " }
        for _, h in ipairs(hints) do lines[#lines + 1] = { h, 0.5, 0.8, 1 } end
    end
    UI.ShowTip(owner, lines)
    -- What is worn now, in a window of its own beside it.
    if worn then UI.ShowCompareTip(worn) elseif UI.compareTip then UI.compareTip:Hide() end
end

local function checkBox(parent, label, get, set, tip)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(260, 20)
    -- The box and the ticked box are two frames of one strip (38 px each on 64 x 128).
    b.box = b:CreateTexture(nil, "BACKGROUND")
    b.box:SetTexture(UI.File("ui_tick"))
    b.box:SetTexCoord(0, 38 / 64, 0, 38 / 128)
    b.box:SetSize(19, 19)
    b.box:SetPoint("LEFT", b, "LEFT", 0, 0)
    b.tick = b:CreateTexture(nil, "ARTWORK")
    b.tick:SetTexture(UI.File("ui_tick"))
    b.tick:SetTexCoord(0, 38 / 64, 38 / 128, 76 / 128)
    b.tick:SetSize(19, 19)
    b.tick:SetPoint("CENTER", b.box, "CENTER", 0, 0)
    b.label = UI.Font(b, 12)
    b.label:SetPoint("LEFT", b, "LEFT", 26, 0)
    b.label:SetText(label)
    b.hl = UI.Solid(b, "HIGHLIGHT", 1, 1, 1, 0.08)
    b.hl:SetAllPoints()
    b:RegisterForClicks("LeftButtonUp")
    b:SetScript("OnClick", function(self)
        set(not get())
        self:Refresh()
    end)
    if tip then
        b:SetScript("OnEnter", function(self) UI.ShowTip(self, { { tip } }) end)
        b:SetScript("OnLeave", UI.HideTip)
    end
    function b:Refresh()
        if get() then self.tick:Show() else self.tick:Hide() end
    end
    return b
end

---------------------------------------------------------------------------
-- Character
---------------------------------------------------------------------------
-- The character sheet is built from two pieces: a caption cut into a stone plate, and a value
-- shown in a recessed field. Attributes sit on the left with what they govern beside them.
local function buildChar()
    local W = 344
    local p = makePanel("char", W, 608, tr("캐릭터", "Character"))

    local function plate(x, y, w, h, text, size)
        local f = CreateFrame("Frame", nil, p)
        f:SetSize(w, h)
        f:SetPoint("TOPLEFT", p, "TOPLEFT", x, -y)
        -- A caption sits on a faint dark band, not a framed plate: the frames are kept for values.
        local t = UI.Solid(f, "BACKGROUND", 0.05, 0.035, 0.02, 0.55)
        t:SetAllPoints(f)
        local e1 = UI.Solid(f, "BORDER", 0.68, 0.56, 0.32, 0.25)
        e1:SetPoint("TOPLEFT"); e1:SetPoint("TOPRIGHT"); e1:SetHeight(1)
        local e2 = UI.Solid(f, "BORDER", 0, 0, 0, 0.8)
        e2:SetPoint("BOTTOMLEFT"); e2:SetPoint("BOTTOMRIGHT"); e2:SetHeight(1)
        local fs = UI.Font(f, size or 11)
        fs:SetPoint("CENTER", f, "CENTER", 0, 0)
        fs:SetTextColor(0.93, 0.8, 0.5)
        fs:SetText(text or "")
        f.text = fs
        return f
    end
    local function field(x, y, w, h, size, tip)
        local f = CreateFrame("Frame", nil, p)
        f:SetSize(w, h)
        f:SetPoint("TOPLEFT", p, "TOPLEFT", x, -y)
        UI.NineSlice(f, "ui_inset", 6, "BACKGROUND", 0.125)
        local fs = UI.Font(f, size or 12)
        fs:SetPoint("CENTER", f, "CENTER", 0, 0)
        f.text = fs
        if tip then
            f:EnableMouse(true)
            f:SetScript("OnEnter", function(self) UI.ShowTip(self, { { tip, 1, 1, 1 } }) end)
            f:SetScript("OnLeave", UI.HideTip)
        end
        return f
    end
    -- Caption plate on top of its value field.
    local function stacked(x, y, w, caption, tip)
        plate(x, y, w, 16, caption, 10)
        return field(x, y + 16, w, 22, 12, tip)
    end
    -- Caption plate to the left of its value field.
    local function pair(x, y, capW, valW, caption, tip)
        plate(x, y, capW, 22, caption, 11)
        return field(x + capW, y, valW, 22, 12, tip)
    end

    local L, R = 12, W - 12
    -- Name and class.
    p.nameField = field(L, 36, 196, 26, 13)
    p.classField = field(L + 200, 36, R - L - 200, 26, 12)
    -- Level and experience.
    local third = (R - L - 8) / 3
    p.levelCap = plate(L, 66, third, 16, "", 10)
    p.levelField = field(L, 82, third, 22, 12)
    p.xpCap = plate(L + third + 4, 66, third, 16, "", 10)
    p.xpField = field(L + third + 4, 82, third, 22, 11)
    p.nextCap = plate(L + 2 * (third + 4), 66, third, 16, "", 10)
    p.nextField = field(L + 2 * (third + 4), 82, third, 22, 11)

    -- Attributes, each with the two numbers it drives.
    local DERIVED = {
        might   = { { "dmg", tr("공격 피해", "Damage") },      { "speed", tr("공격 주기", "Attack Time") } },
        agility = { { "acc", tr("명중", "Accuracy") },          { "eva", tr("회피", "Evasion") } },
        vigor   = { { "life", tr("생명력", "Life") },           { "lifeRegen", tr("생명력 재생", "Life Regen") } },
        spirit  = { { "mana", tr("마나", "Mana") },             { "manaRegen", tr("마나 재생", "Mana Regen") } },
    }
    local ATTR_TIP = {
        might = tr("힘: 선봉대의 피해를 올리고 방어도를 조금 올립니다.", "Might: raises a Vanguard's damage and adds a little armor."),
        agility = tr("민첩: 명중, 회피, 치명타를 올리고 추적자의 피해를 올립니다.",
            "Agility: raises accuracy, evasion and critical chance, and a Stalker's damage."),
        vigor = tr("활력: 최대 생명력과 생명력 재생을 올립니다.", "Vigor: raises maximum life and life regeneration."),
        spirit = tr("정신: 최대 마나와 마나 재생을 올리고 잉걸술사의 피해를 올립니다.",
            "Spirit: raises maximum mana and mana regeneration, and an Emberweaver's damage."),
    }
    p.rows, p.vals = {}, {}
    for i, key in ipairs(ns.STAT_KEYS) do
        local y = 112 + (i - 1) * 50
        local cap = plate(L, y, 62, 46, T(ns.STAT_NAMES[key]), 13)
        cap:EnableMouse(true)
        cap:SetScript("OnEnter", function(self) UI.ShowTip(self, { { ATTR_TIP[key], 1, 1, 1 } }) end)
        cap:SetScript("OnLeave", UI.HideTip)
        local val = field(L + 62, y, 62, 46, 15)
        local plus = UI.JewelButton(p, "ui_plus", 34, function()
            G:AddStat(key, (IsShiftKeyDown and IsShiftKeyDown()) and 5 or 1)
            p:Refresh()
        end, tr("능력치 올리기 (Shift: 5점)", "Raise attribute (Shift: 5 points)"))
        plus:SetPoint("TOPLEFT", p, "TOPLEFT", L + 125, -(y + 13))
        p.rows[key] = { val = val.text, plus = plus }
        for j, d in ipairs(DERIVED[key]) do
            p.vals[d[1]] = pair(L + 156, y + (j - 1) * 24, 74, R - (L + 156) - 74, d[2]).text
        end
    end
    p.ptsCap = plate(L, 314, 124, 22, tr("남은 능력치 점수", "Points Left"), 11)
    p.ptsField = field(L + 124, 314, 28, 22, 12)
    p.vals.crit = pair(L + 156, 314, 74, R - (L + 156) - 74, tr("치명타", "Critical")).text

    -- Defence and utility, two to a row.
    local half = (R - L - 4) / 2
    local GRID = {
        { "armor", tr("방어도", "Armor"),           "block", tr("방어 확률", "Block") },
        { "move",  tr("이동 속도", "Move Speed"),   "skills", tr("모든 기술", "All Skills") },
        { "mf",    tr("마법 발견", "Magic Find"),   "gf",    tr("금화 획득", "Gold Find") },
        { "leech", tr("생명력 흡수", "Life Leech"), "dr",    tr("피해 감소", "Damage Cut") },
        { "pen",   tr("저항 관통", "Resist Pierce"), "sunder", tr("분쇄 확률", "Sunder") },
        { "recovery", tr("경직 회복", "Recovery"),  "kills", tr("처치 / 사망", "Kills / Deaths") },
    }
    for i, g in ipairs(GRID) do
        local y = 344 + (i - 1) * 24
        p.vals[g[1]] = pair(L, y, 70, half - 70, g[2]).text
        p.vals[g[3]] = pair(L + half + 4, y, 70, half - 70, g[4]).text
    end

    -- Resistances.
    local RES = { { "fire", "화염 저항", "Fire" }, { "cold", "냉기 저항", "Cold" }, { "light", "번개 저항", "Lightning" }, { "poison", "독 저항", "Poison" } }
    local quarter = (R - L - 12) / 4
    p.res = {}
    for i, r in ipairs(RES) do
        local x = L + (i - 1) * (quarter + 4)
        local cap = plate(x, 492, quarter, 16, tr(r[2], r[3]), 10)
        local c = ns.ELEMENT_COLORS[r[1]]
        cap.text:SetTextColor(c[1], c[2], c[3])
        p.res[r[1]] = field(x, 508, quarter, 24, 13,
            tr("받는 해당 원소 피해가 이만큼 줄어듭니다. 한도는 75%이고 일부 장비가 90%까지 올려 줍니다. 높은 난이도에서는 불이익이 붙습니다.",
                "Reduces that element's damage taken by this much. The cap is 75%; some gear raises it, up to 90%. Higher difficulties apply a penalty.")).text
    end

    p.foot = UI.Font(p, 11, "OVERLAY", "")
    p.foot:SetPoint("TOPLEFT", p, "TOPLEFT", L + 2, -540)
    p.foot:SetWidth(R - L - 4)
    p.foot:SetJustifyH("LEFT")
    p.foot:SetTextColor(0.75, 0.75, 0.75)
    if p.foot.SetSpacing then p.foot:SetSpacing(3) end
    local sw = UI.Button(p, 130, 24, tr("캐릭터 선택", "Switch hero"), function()
        Bot:SetEnabled(false)
        UI:UpdateBotButton()
        UI:ShowPanel("start")
    end)
    sw:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", -12, 10)
    local rs = UI.Button(p, 130, 24, tr("능력치 되돌리기", "Unlearn attributes"), function()
        if not (IsShiftKeyDown and IsShiftKeyDown()) or not G:Respec("stats") then ns.Sound.Play("deny") end
        p:Refresh()
    end, function()
        local cost = G:RespecCost()
        return {
            { tr("능력치 되돌리기", "Unlearn attributes"), 1, 0.82, 0.4 },
            { tr("나눠 준 능력치 점수를 모두 돌려받습니다.", "Returns every attribute point spent."), 0.9, 0.9, 0.9 },
            (cost == 0) and { tr("무료 (남은 횟수 ", "Free (left: ") .. (G.char.respec or 0) .. ")", 0.4, 1, 0.4 }
                or { tr("비용: ", "Cost: ") .. ns.comma(cost) .. tr(" 금화", " gold"), 1, 0.85, 0.3 },
            { tr("마을에서 Shift+클릭. 난이도를 새로 열 때마다 무료 횟수가 하나 생깁니다.",
                "Shift+click in town. Each difficulty opened grants one free use."), 0.5, 0.8, 1 },
        }
    end)
    rs:SetPoint("BOTTOMLEFT", p, "BOTTOMLEFT", 12, 10)

    function p:Refresh()
        local char, pl = G.char, G.player
        local st = pl.st
        local cls = CLASSES[char.class]
        self.nameField.text:SetText("|cffffe0a0" .. char.name .. "|r")
        self.classField.text:SetText(T(cls.name))
        if char.level >= ns.MAX_LEVEL then
            self.levelCap.text:SetText(tr("초월 등급", "Ascension"))
            self.levelField.text:SetText("|cffc0a0ff" .. char.rank .. "|r")
            self.xpCap.text:SetText(tr("초월 경험치", "Rank XP"))
            self.xpField.text:SetText(ns.comma(char.rankXp))
            self.nextCap.text:SetText(tr("다음 등급", "Next Rank"))
            self.nextField.text:SetText(ns.comma(G:RankNeed()))
        else
            self.levelCap.text:SetText(tr("레벨", "Level"))
            self.levelField.text:SetText(char.level)
            self.xpCap.text:SetText(tr("경험치", "Experience"))
            self.xpField.text:SetText(ns.comma(char.xp))
            self.nextCap.text:SetText(tr("다음 레벨", "Next Level"))
            self.nextField.text:SetText(ns.comma(ns.XpForLevel(char.level)))
        end
        for _, key in ipairs(ns.STAT_KEYS) do
            local row = self.rows[key]
            local bonus = st[key] - char.stats[key]
            row.val:SetText((bonus > 0) and ("|cff60b0ff" .. st[key] .. "|r") or st[key])
            if char.statPts > 0 then row.plus:Show() else row.plus:Hide() end
        end
        self.ptsField.text:SetText((char.statPts > 0) and ("|cff40ff40" .. char.statPts .. "|r") or "0")
        local v = self.vals
        v.dmg:SetText(floor(st.dmgMin * (1 + st.dmgPct / 100)) .. " - " .. floor(st.dmgMax * (1 + st.dmgPct / 100)))
        v.speed:SetText(string.format("%.2f", st.weaponSpeed / (1 + st.haste / 100)) .. tr("초", "s"))
        v.acc:SetText(ns.comma(floor(st.acc)))
        v.eva:SetText(ns.comma(floor(st.eva)))
        v.life:SetText(floor(max(0, pl.life)) .. " / " .. st.maxLife)
        v.lifeRegen:SetText(string.format("%.1f", st.lifeRegen))
        v.mana:SetText(floor(pl.mana) .. " / " .. st.maxMana)
        v.manaRegen:SetText(string.format("%.1f", st.manaRegen))
        v.crit:SetText(string.format("%.1f%%", st.crit))
        v.armor:SetText(ns.comma(st.armor) .. "  |cffa0a0a0-" .. floor(G:ArmorReduction(st.armor, char.level) * 100 + 0.5) .. "%|r")
        v.block:SetText(floor(st.block) .. "%")
        v.move:SetText(floor(st.moveSpeed / 5 * 100 + 0.5) .. "%")
        v.skills:SetText("+" .. st.plusSkills)
        v.mf:SetText(floor(st.mf) .. "%")
        v.gf:SetText(floor(st.gf) .. "%")
        v.leech:SetText(string.format("%.1f%%", st.leech))
        v.dr:SetText(floor(st.dr) .. "%")
        v.pen:SetText(floor(st.pen) .. "%")
        v.sunder:SetText(floor(st.sunder) .. "%")
        v.recovery:SetText("+" .. floor(st.recovery) .. "%")
        v.kills:SetText(ns.comma(char.kills) .. " / " .. char.deaths)
        for el, fs in pairs(self.res) do
            local r = floor(st.res[el])
            fs:SetText(((r < 0) and "|cffff5040" or ((r >= st.maxRes) and "|cffffd060" or "|cffffffff")) .. r .. "%|r")
        end
        local foot = T(G:Diff().name)
        if char.maxDiff > 3 then
            foot = foot .. "   |cffc0a0ff" .. tr("가장 깊은 심연 ", "Deepest Abyss ") .. (char.maxDiff - 3) .. "|r"
        end
        if st.sets then
            for _, id in ipairs(ns.SET_ORDER) do
                local n = st.sets[id]
                if n then
                    foot = foot .. "\n|cff" .. ns.SET_HEX .. T(ns.SETS[id].name) .. " " .. n .. " / " .. #ns.SETS[id].pieces .. "|r"
                end
            end
        end
        self.foot:SetText(foot)
    end
end

---------------------------------------------------------------------------
-- Bags and equipment
---------------------------------------------------------------------------
-- Where each equipment slot sits around the figure: column, row.
local DOLL_AT = {
    gloves = { 0, 0 }, helm = { 1, 0 }, amulet = { 2, 0 },
    weapon = { 0, 1 }, chest = { 1, 1 }, offhand = { 2, 1 },
    ring1 = { 0, 2 }, belt = { 1, 2 }, ring2 = { 2, 2 },
    boots = { 1, 3 },
}

local function buildInv()
    local p = makePanel("inv", 336, 556, tr("가방과 장비", "Bags and Gear"))
    p.dollBox = CreateFrame("Frame", nil, p)
    p.dollBox:SetSize(312, 216)
    p.dollBox:SetPoint("TOPLEFT", p, "TOPLEFT", 12, -36)
    UI.Inset(p.dollBox)
    -- The hero, standing beside the gear.
    p.figure = p.dollBox:CreateTexture(nil, "ARTWORK")      -- placed by its feet (UI.PlaceFigure)
    p.figName = UI.Font(p.dollBox, 13)
    p.figName:SetPoint("TOP", p.dollBox, "BOTTOMLEFT", 238, 54)
    p.figName:SetTextColor(0.95, 0.8, 0.45)
    p.figPower = UI.Font(p.dollBox, 11)
    p.figPower:SetPoint("TOP", p.figName, "BOTTOM", 0, -4)
    p.figPower:SetTextColor(0.8, 0.8, 0.8)
    p.equip = {}
    for _, slot in ipairs(ns.EQUIP_SLOTS) do
        local c = itemCell(p, 46)
        local at = DOLL_AT[slot]
        c:SetPoint("TOPLEFT", p, "TOPLEFT", 22 + at[1] * 51, -44 - at[2] * 51)
        c:SetDoll(slot)
        c.slot = slot
        c:SetScript("OnClick", function(self)
            if self.item then G:Unequip(self.slot); p:Refresh() end
        end)
        c:SetScript("OnEnter", function(self)
            if self.item then
                itemTip(self, self.item, { tr("클릭: 장비 해제", "Click: unequip") })
            else
                UI.ShowTip(self, { { T(ns.SLOT_NAMES[self.slot]), 0.8, 0.8, 0.8 } })
            end
        end)
        c:SetScript("OnLeave", UI.HideTip)
        p.equip[slot] = c
    end
    -- Weapon sets I and II, tabs over the weapon and off-hand (X swaps).
    p.sets = {}
    for i = 1, 2 do
        local b = UI.Button(p, 46, 20, (i == 1) and "I" or "II", function()
            if G.char.weaponSet ~= i then G:SwapWeapons(); p:Refresh() end
        end, tr("무기 세트 ", "Weapon set ") .. ((i == 1) and "I" or "II") .. tr(": 무기와 보조 장비 한 벌 (X: 바꾸기)", ": a weapon and off-hand (X: swap)"))
        -- In the empty corner under the left ring, one above the other.
        b:SetPoint("TOPLEFT", p, "TOPLEFT", 22, -197 - (i - 1) * 23)
        p.sets[i] = b
    end
    slab(p, 10, 256, 316, 203)
    p.cells = {}
    for i = 1, ns.INV_SIZE do
        local c = itemCell(p, 36)
        c:SetPoint("TOPLEFT", p, "TOPLEFT", 14 + ((i - 1) % 8) * 39, -260 - floor((i - 1) / 8) * 39)
        c.index = i
        c:SetScript("OnClick", function(self, button)
            if not self.item then return end
            local forge = UI.panels.forge
            if forge:IsShown() and not (IsShiftKeyDown and IsShiftKeyDown()) then
                forge:TakeItem(self.index)
            elseif UI.panels.merc:IsShown() and G:MercSlotFor(self.item) and not (IsShiftKeyDown and IsShiftKeyDown()) then
                G:MercEquip(self.index)
                UI.panels.merc:Refresh()
            elseif IsShiftKeyDown and IsShiftKeyDown() then
                G:DropItem(self.index)
            elseif button == "RightButton" and self.item.unid and not UI.panels.vendor:IsShown() and not UI.panels.vault:IsShown() then
                G:ReadIdentify(self.index)
            elseif button == "RightButton" and UI.panels.vault:IsShown() then
                G:VaultPut(self.index)
                UI.panels.vault:Refresh()
            elseif button == "RightButton" and UI.panels.vendor:IsShown() then
                G:SellItem(self.index)
            else
                G:Equip(self.index)
            end
            GameTooltip:Hide()
            p:Refresh()
        end)
        c:SetScript("OnEnter", function(self)
            if self.item then
                local hints = { tr("클릭: 착용", "Click: equip"), tr("Shift+클릭: 버리기", "Shift+click: drop") }
                if self.item.unid then hints[#hints + 1] = tr("우클릭: 감정 두루마리로 감정", "Right-click: read an identify scroll") end
                local forge = UI.panels.forge
                if forge:IsShown() then
                    hints[1] = forge.stonePick and tr("클릭: 고른 각인석을 소켓에 끼우기", "Click: set the picked stone into a socket")
                        or tr("클릭: 도가니에 넣기 / 빼기", "Click: put into / take out of the crucible")
                elseif UI.panels.merc:IsShown() and G:MercSlotFor(self.item) then
                    hints[1] = tr("클릭: 용병에게 입히기", "Click: put it on the hireling")
                elseif UI.panels.vault:IsShown() then
                    hints[#hints + 1] = tr("우클릭: 보관함에 넣기", "Right-click: put in the stash")
                elseif UI.panels.vendor:IsShown() then
                    hints[#hints + 1] = tr("우클릭: 판매", "Right-click: sell")
                end
                itemTip(self, self.item, hints, true)
            end
        end)
        c:SetScript("OnLeave", UI.HideTip)
        p.cells[i] = c
    end
    p.gold = UI.Font(p, 13)
    p.gold:SetPoint("BOTTOMLEFT", p, "BOTTOMLEFT", 14, 80)
    p.gold:SetTextColor(1, 0.85, 0.2)
    p.count = UI.Font(p, 11)
    p.count:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", -14, 80)
    p.count:SetTextColor(0.8, 0.8, 0.8)
    local sort = UI.Button(p, 96, 24, tr("정리", "Sort"), function() G:SortInventory(); p:Refresh() end)
    sort:SetPoint("BOTTOMLEFT", p, "BOTTOMLEFT", 14, 46)
    local best = UI.Button(p, 200, 24, tr("더 좋은 장비 자동 착용", "Equip all upgrades"), function()
        Bot:EquipUpgrades(); p:Refresh()
    end)
    best:SetPoint("BOTTOMLEFT", p, "BOTTOMLEFT", 118, 46)
    p.hint = UI.Font(p, 10, "OVERLAY", "")
    p.hint:SetPoint("BOTTOMLEFT", p, "BOTTOMLEFT", 14, 12)
    p.hint:SetWidth(308)
    p.hint:SetJustifyH("LEFT")
    p.hint:SetTextColor(0.65, 0.65, 0.65)
    p.hint:SetText(tr("초록색 + 표시는 지금 장비보다 좋은 아이템입니다.", "A green + marks items better than what you wear."))

    function p:Refresh()
        local char = G.char
        for _, slot in ipairs(ns.EQUIP_SLOTS) do
            self.equip[slot]:SetItem(char.equip[slot], nil, T(ns.SLOT_NAMES[slot]))
        end
        for i = 1, 2 do
            local on = (char.weaponSet or 1) == i
            self.sets[i].label:SetText(on and ("|cffffd060" .. ((i == 1) and "I" or "II") .. "|r") or ((i == 1) and "I" or "II"))
        end
        local cur = G:CurrentPower()
        for i = 1, ns.INV_SIZE do
            local item = char.inv[i]
            local mark
            if item and Items.Usable(item, char.class) and G:PowerWith(item) > cur * 1.02 then
                mark = "|cff40ff40+|r"
            end
            -- What lies in the crucible is marked.
            local forge = UI.panels.forge
            if item and forge and forge:IsShown() and forge:Holds(item) then mark = "|cffffd060*|r" end
            self.cells[i]:SetItem(item, mark)
        end
        self.gold:SetText(ns.comma(char.gold) .. tr(" 금화", " gold"))
        self.count:SetText(#char.inv .. " / " .. ns.INV_SIZE)
        local cls = CLASSES[char.class]
        if self.figClass ~= char.class then
            self.figClass = char.class
            -- Standing to the right of the gear, feet just above the name.
            UI.PlaceFigure(self.figure, self.dollBox, cls.sprite, 6, 0, 238, 80, 124)
        end
        self.figName:SetText(T(cls.name) .. "  " .. tr("레벨 ", "Lv ") .. char.level)
        self.figPower:SetText(tr("전투력 ", "Power ") .. ns.comma(floor(cur)))
    end
end

---------------------------------------------------------------------------
-- The hireling (O): its figure, the three things it wears, and its numbers, each in a field.
---------------------------------------------------------------------------
local MERC_DOLL = { weapon = { 0, 1 }, helm = { 0, 0 }, chest = { 1, 1 } }
local function shown(region, on) if on then region:Show() else region:Hide() end end
local function buildMerc()
    local p = makePanel("merc", 336, 420, tr("용병", "Hireling"))
    p.dollBox = CreateFrame("Frame", nil, p)
    p.dollBox:SetSize(312, 170)
    p.dollBox:SetPoint("TOPLEFT", p, "TOPLEFT", 12, -36)
    UI.Inset(p.dollBox)
    p.figure = p.dollBox:CreateTexture(nil, "ARTWORK")
    p.equip = {}
    for _, slot in ipairs(ns.MERC_SLOTS) do
        local c = itemCell(p, 46)
        local at = MERC_DOLL[slot]
        c:SetPoint("TOPLEFT", p, "TOPLEFT", 26 + at[1] * 51, -50 - at[2] * 51)
        c:SetDoll(slot)
        c.slot = slot
        c.forMerc = true
        c:SetScript("OnClick", function(self)
            if self.item then G:MercUnequip(self.slot); p:Refresh(); if UI.panels.inv:IsShown() then UI.panels.inv:Refresh() end end
        end)
        c:SetScript("OnEnter", function(self)
            if self.item then
                itemTip(self, self.item, { tr("클릭: 벗겨서 가방으로", "Click: take it off into the bags") })
            else
                UI.ShowTip(self, { { T(ns.SLOT_NAMES[self.slot]), 0.8, 0.8, 0.8 },
                    { tr("가방의 장비를 클릭하면 입힙니다.", "Click gear in the bags to put it on."), 0.6, 0.6, 0.6 } })
            end
        end)
        c:SetScript("OnLeave", UI.HideTip)
        p.equip[slot] = c
    end
    p.name = UI.TitleFont(p.dollBox, 15)
    p.name:SetPoint("TOP", p.dollBox, "BOTTOMLEFT", 238, 30)
    p.name:SetTextColor(0.95, 0.8, 0.45)
    -- Numbers, each in its own sunk field: caption left, value right.
    p.rows = {}
    local labels = { { "level", tr("레벨", "Level") }, { "xp", tr("경험치", "Experience") }, { "life", tr("생명력", "Life") },
        { "dmg", tr("피해", "Damage") }, { "armor", tr("방어도", "Armor") }, { "res", tr("저항 (화·냉·번·독)", "Resist (F/C/L/P)") } }
    for i, l in ipairs(labels) do
        local f = CreateFrame("Frame", nil, p)
        f:SetSize(312, 26)
        f:SetPoint("TOPLEFT", p, "TOPLEFT", 12, -212 - (i - 1) * 29)
        UI.NineSlice(f, "ui_inset", 6, "BACKGROUND", 0.125)
        local cap = UI.Font(f, 11)
        cap:SetPoint("LEFT", f, "LEFT", 10, 0)
        cap:SetWidth(180)
        cap:SetJustifyH("LEFT")
        cap:SetTextColor(0.93, 0.8, 0.5)
        cap:SetText(l[2])
        local val = UI.Font(f, 12)
        val:SetPoint("RIGHT", f, "RIGHT", -10, 0)
        p.rows[l[1]] = val
    end
    p.none = UI.Font(p.dollBox, 12)
    p.none:SetPoint("CENTER", p.dollBox, "CENTER", 0, 0)
    p.none:SetText(tr("마을의 용병 대장에게서 용병을 고용할 수 있습니다.", "A hireling can be hired from the captain in town."))

    function p:Refresh()
        local char, mc = G.char, G:Merc()
        local def = char.hire and ns.HIRE_BY_ID[char.hire]
        for _, slot in ipairs(ns.MERC_SLOTS) do
            self.equip[slot]:SetItem(mc and mc.equip[slot] or nil, nil, T(ns.SLOT_NAMES[slot]))
            shown(self.equip[slot], mc ~= nil)
        end
        shown(self.none, mc == nil)
        shown(self.figure, mc ~= nil)
        if not mc then
            self.name:SetText("")
            for _, v in pairs(self.rows) do v:SetText("") end
            return
        end
        if self.figKey ~= def.sprite then
            self.figKey = def.sprite
            UI.PlaceFigure(self.figure, self.dollBox, def.sprite, 6, 0, 238, 58, 104)
        end
        self.figure:SetVertexColor(def.tint[1], def.tint[2], def.tint[3], mc.dead and 0.35 or 1)
        local st = G:MercStats()
        self.name:SetText(T(def.name) .. (mc.dead and tr("  (쓰러짐)", "  (fallen)") or ""))
        self.rows.level:SetText(mc.level)
        self.rows.xp:SetText(ns.comma(mc.xp or 0) .. " / " .. ns.comma(G:MercXpNeed(mc.level)))
        self.rows.life:SetText(floor(mc.dead and 0 or (mc.life or st.maxLife)) .. " / " .. st.maxLife)
        self.rows.dmg:SetText(floor(st.dmgMin * def.power * (1 + st.dmgPct / 100)) .. " - "
            .. floor(st.dmgMax * def.power * (1 + st.dmgPct / 100)))
        self.rows.armor:SetText(ns.comma(st.armor))
        self.rows.res:SetText(st.res.fire .. "  " .. st.res.cold .. "  " .. st.res.light .. "  " .. st.res.poison)
    end
end

---------------------------------------------------------------------------
-- Skills
---------------------------------------------------------------------------
-- Three trees per class. The grid of the open tree (three columns, six tiers) fills the left of
-- the panel; the trees are chosen from tabs stacked on the right, under the points still to spend.
local function buildSkills()
    local p = makePanel("skills", 420, 560, tr("기술", "Skills"))
    p.tab = 1
    local GX, GY, COLW, ROWH, NODE = 10, 36, 96, 84, 58
    p.grid = CreateFrame("Frame", nil, p)
    p.grid:SetSize(3 * COLW + 12, 6 * ROWH + 8)
    p.grid:SetPoint("TOPLEFT", p, "TOPLEFT", GX, -GY)
    UI.Inset(p.grid)
    local function nodeXY(s)
        return 6 + (s.col - 1) * COLW + (COLW - NODE) / 2, 8 + (s.row - 1) * ROWH
    end
    p.lines = {}
    local function line(i)
        local t = p.lines[i]
        if not t then
            t = UI.Solid(p.grid, "BORDER", 1, 1, 1, 1)
            p.lines[i] = t
        end
        return t
    end
    p.nodes = {}
    -- As many buttons as the grid has places (six rows of three): most trees hold ten skills, the
    -- Wildcaller's Pack fifteen.
    for i = 1, 18 do
        local b = CreateFrame("Button", nil, p.grid)
        b:SetSize(NODE, NODE)
        b:SetFrameLevel(p.grid:GetFrameLevel() + 2)
        b.icon = UI.Icon(b, NODE, "ARTWORK")
        b.icon:SetAllPoints(b)
        b.edges = UI.Border(b, 0, 0, 0, 1, 2)
        b.hl = UI.Solid(b, "HIGHLIGHT", 1, 0.9, 0.6, 0.2)
        b.hl:SetAllPoints(b)
        -- Points in the skill, in a small box on its corner.
        b.box = CreateFrame("Frame", nil, b)
        b.box:SetSize(24, 17)
        b.box:SetPoint("TOPLEFT", b, "BOTTOMRIGHT", -12, 9)
        UI.NineSlice(b.box, "ui_inset", 5, "BACKGROUND", 0.125)
        b.rank = UI.Font(b.box, 11)
        b.rank:SetPoint("CENTER", b.box, "CENTER", 0, 0)
        b.nameText = UI.Font(b, 10)
        b.nameText:SetPoint("TOP", b, "BOTTOM", -8, -1)
        b.nameText:SetWidth(COLW - 2)
        b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        b:SetScript("OnClick", function(self)
            if not self.id then return end
            local n = (IsShiftKeyDown and IsShiftKeyDown()) and 5 or 1
            for _ = 1, n do
                if not G:AddSkill(self.id) then break end
            end
            p:Refresh()
            if self.id then UI.ShowTip(self, self:Tip()) end
        end)
        function b:Tip()
            local lines = UI.SkillTip(self.id)
            if G:CanLearn(self.id) then
                lines[#lines + 1] = { tr("클릭: 기술 점수 사용 (Shift: 5점)", "Click: spend a point (Shift: 5)"), 0.4, 1, 0.4 }
            end
            return lines
        end
        b:SetScript("OnEnter", function(self) if self.id then UI.ShowTip(self, self:Tip()) end end)
        b:SetScript("OnLeave", UI.HideTip)
        p.nodes[i] = b
    end

    -- Right column: points left, then one tab per tree.
    local RX = GX + 3 * COLW + 20
    local RW = 420 - RX - 10
    p.ptsCap = CreateFrame("Frame", nil, p)
    p.ptsCap:SetSize(RW, 18)
    p.ptsCap:SetPoint("TOPLEFT", p, "TOPLEFT", RX, -GY)
    local strip = UI.Strip(p.ptsCap)
    strip:SetAllPoints(p.ptsCap)
    strip:SetTexCoord(0.05, 0.4, 0, 1)
    p.ptsCapText = UI.Font(p.ptsCap, 10)
    p.ptsCapText:SetPoint("CENTER", p.ptsCap, "CENTER", 0, 0)
    p.ptsCapText:SetTextColor(0.93, 0.8, 0.5)
    p.ptsCapText:SetText(tr("남은 점수", "Points"))
    p.ptsBox = CreateFrame("Frame", nil, p)
    p.ptsBox:SetSize(RW, 34)
    p.ptsBox:SetPoint("TOPLEFT", p, "TOPLEFT", RX, -(GY + 18))
    UI.NineSlice(p.ptsBox, "ui_inset", 6, "BACKGROUND", 0.125)
    p.pts = UI.Font(p.ptsBox, 18)
    p.pts:SetPoint("CENTER", p.ptsBox, "CENTER", 0, 0)
    local unlearn = UI.Button(p, RW, 26, tr("되돌리기", "Unlearn"), function()
        if not (IsShiftKeyDown and IsShiftKeyDown()) or not G:Respec("skills") then ns.Sound.Play("deny") end
        p:Refresh()
    end, function()
        local cost = G:RespecCost()
        return {
            { tr("기술 되돌리기", "Unlearn skills"), 1, 0.82, 0.4 },
            { tr("배운 기술 점수를 모두 돌려받습니다.", "Returns every skill point spent."), 0.9, 0.9, 0.9 },
            (cost == 0) and { tr("무료 (남은 횟수 ", "Free (left: ") .. (G.char.respec or 0) .. ")", 0.4, 1, 0.4 }
                or { tr("비용: ", "Cost: ") .. ns.comma(cost) .. tr(" 금화", " gold"), 1, 0.85, 0.3 },
            { tr("마을에서 Shift+클릭. 난이도를 새로 열 때마다 무료 횟수가 하나 생깁니다.",
                "Shift+click in town. Each difficulty opened grants one free use."), 0.5, 0.8, 1 },
        }
    end)
    unlearn:SetPoint("TOPLEFT", p, "TOPLEFT", RX, -(GY + 284))
    p.tabs = {}
    for t = 1, 3 do
        local b = UI.Button(p, RW, 64, "", function() p.tab = t; p:Refresh() end)
        b:SetPoint("TOPLEFT", p, "TOPLEFT", RX, -(GY + 66 + (t - 1) * 70))
        b.label:ClearAllPoints()
        b.label:SetPoint("CENTER", b, "CENTER", 0, 9)
        b.spent = UI.Font(b, 11)
        b.spent:SetPoint("CENTER", b, "CENTER", 0, -11)
        b.spent:SetTextColor(0.75, 0.75, 0.75)
        p.tabs[t] = b
    end
    p.hint = UI.Font(p, 10, "OVERLAY", "")
    p.hint:SetPoint("TOPLEFT", p, "TOPLEFT", RX, -(GY + 320))
    p.hint:SetWidth(RW)
    p.hint:SetJustifyH("LEFT")
    p.hint:SetTextColor(0.65, 0.65, 0.65)
    if p.hint.SetSpacing then p.hint:SetSpacing(3) end
    p.hint:SetText(tr("왼쪽 숫자는 그 단의 기술을 배울 수 있는 레벨입니다.\n\n하단 기술 칸을 우클릭하면 쓸 기술을 바꿉니다.",
        "Each tier needs the level shown on the left.\n\nRight-click a slot on the skill bar to change what it holds."))
    for row = 1, 6 do
        local fs = UI.Font(p.grid, 9)
        fs:SetPoint("TOPLEFT", p.grid, "TOPLEFT", 3, -(10 + (row - 1) * ROWH))
        fs:SetTextColor(0.6, 0.55, 0.42)
        fs:SetText(ns.SKILL_TIER_LEVEL[row])
    end

    function p:Refresh()
        local char = G.char
        local cls = CLASSES[char.class]
        for t = 1, 3 do
            local spent = 0
            for _, id in ipairs(cls.trees[t].skills) do spent = spent + (char.skills[id] or 0) end
            self.tabs[t].label:SetText(T(cls.trees[t].name))
            self.tabs[t].spent:SetText(spent .. tr(" 점", " pts"))
            if t == self.tab then UI.TintButton(self.tabs[t], 1, 0.8, 0.45) else UI.TintButton(self.tabs[t], 0.75, 0.75, 0.75) end
        end
        self.pts:SetText((char.skillPts > 0) and ("|cff40ff40" .. char.skillPts .. "|r") or "0")
        local ids = cls.trees[self.tab].skills
        local nl = 0
        for i, b in ipairs(self.nodes) do
            local id = ids[i]
            if id then
                local s = SKILLS[id]
                local x, y = nodeXY(s)
                b.id = id
                b:ClearAllPoints()
                b:SetPoint("TOPLEFT", self.grid, "TOPLEFT", x, -y)
                UI.SetIcon(b.icon, id)
                local rank = char.skills[id] or 0
                local can = G:CanLearn(id)
                -- Learned skills are lit, ones within reach dimmer, the rest dark.
                local v = (rank > 0) and 1 or (can and 0.7 or 0.34)
                b.icon:SetVertexColor(v, v, v * ((rank > 0) and 1 or 1.05))
                local er, eg, eb = 0.08, 0.08, 0.08
                if rank > 0 then er, eg, eb = 0.85, 0.68, 0.3 elseif can then er, eg, eb = 0.3, 0.8, 0.3 end
                for _, e in ipairs(b.edges) do e:SetVertexColor(er, eg, eb, 1) end
                b.rank:SetText((rank > 0) and rank or "")
                if rank > 0 then b.box:Show() else b.box:Hide() end
                b.nameText:SetText(T(s.name))
                b.nameText:SetTextColor((rank > 0) and 1 or 0.6, (rank > 0) and 0.85 or 0.6, (rank > 0) and 0.45 or 0.6)
                b:Show()
                -- Connectors from each prerequisite: across at its height, then down.
                for _, pre in ipairs(s.pre or {}) do
                    local ps = SKILLS[pre]
                    local px, py = nodeXY(ps)
                    local on = (char.skills[pre] or 0) > 0
                    local r, g, bl = on and 0.85 or 0.28, on and 0.68 or 0.26, on and 0.3 or 0.24
                    local cx, pcx = x + NODE / 2, px + NODE / 2
                    if s.col ~= ps.col then
                        nl = nl + 1
                        local h = line(nl)
                        h:ClearAllPoints()
                        h:SetVertexColor(r, g, bl, 1)
                        local x0, x1 = min(pcx, cx), max(pcx, cx)
                        h:SetPoint("TOPLEFT", self.grid, "TOPLEFT", x0 - 2, -(py + NODE / 2 - 2))
                        h:SetSize(x1 - x0 + 4, 4)
                        h:Show()
                    end
                    nl = nl + 1
                    local v2 = line(nl)
                    v2:ClearAllPoints()
                    v2:SetVertexColor(r, g, bl, 1)
                    local top = (s.col ~= ps.col) and (py + NODE / 2) or (py + NODE)
                    v2:SetPoint("TOPLEFT", self.grid, "TOPLEFT", cx - 2, -top)
                    v2:SetSize(4, max(1, y - top))
                    v2:Show()
                end
            else
                b.id = nil
                b:Hide()
            end
        end
        for i = nl + 1, #self.lines do self.lines[i]:Hide() end
    end
end

-- Popup for assigning a skill to a bar slot.
function UI:ClosePicker()
    if self.picker then self.picker:Hide() end
end

function UI:OpenSlotPicker(index, anchor)
    if not G.char then return end
    local pk = self.picker
    if not pk then
        pk = CreateFrame("Frame", nil, self.frame)
        self.picker = pk
        pk:SetFrameLevel(self.overlay:GetFrameLevel() + 50)
        pk:EnableMouse(true)
        pk.bg = UI.Solid(pk, "BACKGROUND", 0.07, 0.07, 0.08, 0.97)
        pk.bg:SetPoint("TOPLEFT", pk, "TOPLEFT", 3, -3)
        pk.bg:SetPoint("BOTTOMRIGHT", pk, "BOTTOMRIGHT", -3, 3)
        pk.skin = UI.NineSlice(pk, "ui_panel", 9, "BORDER", ns.ART.ui.frameMargin)
        pk.skin.mid:Hide()
        pk.btns = {}
        for i = 1, 24 do
            local b = CreateFrame("Button", nil, pk)
            b:SetSize(40, 40)
            b:SetPoint("TOPLEFT", pk, "TOPLEFT", 8 + ((i - 1) % 8) * 44, -8 - floor((i - 1) / 8) * 44)
            b.icon = UI.Icon(b, 38, "ARTWORK")
            b.icon:SetPoint("CENTER", b, "CENTER", 0, 0)
            b.hl = UI.Solid(b, "HIGHLIGHT", 1, 1, 1, 0.25)
            b.hl:SetAllPoints()
            b:RegisterForClicks("LeftButtonUp")
            b:SetScript("OnClick", function(self2)
                G.char.slots[pk.index] = self2.id
                pk:Hide()
            end)
            b:SetScript("OnEnter", function(self2)
                if self2.id then UI.ShowTip(self2, UI.SkillTip(self2.id), "ANCHOR_TOP") end
            end)
            b:SetScript("OnLeave", UI.HideTip)
            pk.btns[i] = b
        end
    end
    if pk:IsShown() and pk.index == index then
        pk:Hide()
        return
    end
    pk.index = index
    local char = G.char
    local cls = CLASSES[char.class]
    local ids = { cls.basic }
    for _, id in ipairs(cls.skills) do
        if SKILLS[id].kind ~= "passive" and (char.skills[id] or 0) > 0 then ids[#ids + 1] = id end
    end
    for i, b in ipairs(pk.btns) do
        local id = ids[i]
        if id then
            b.id = id
            UI.SetIcon(b.icon, id)
            b:Show()
        else
            b:Hide()
        end
    end
    pk:SetSize(16 + min(8, #ids) * 44 - 4, 16 + ceil(#ids / 8) * 44 - 4)
    pk:ClearAllPoints()
    pk:SetPoint("BOTTOMLEFT", anchor, "TOPLEFT", -6, 6)
    pk:Show()
end

---------------------------------------------------------------------------
-- Quests
---------------------------------------------------------------------------
local STATE_TEXT = {
    [0] = { "미수락", "Not accepted", 0.6, 0.6, 0.6 },
    [1] = { "진행 중", "In progress", 1, 0.85, 0.3 },
    [2] = { "완료 가능", "Ready to hand in", 0.4, 1, 0.4 },
    [3] = { "완료", "Done", 0.5, 0.5, 0.5 },
}

local function rewardText(q)
    local rw, parts = q.reward, {}
    local mul = ns.QUEST_GOLD_MUL[min(3, G.char.diff)]
    if rw.gold then parts[#parts + 1] = ns.comma(rw.gold * mul) .. tr(" 금화", " gold") end
    if rw.skill then parts[#parts + 1] = tr("기술 점수 +", "Skill point +") .. rw.skill end
    if rw.stat then parts[#parts + 1] = tr("능력치 점수 +", "Attribute points +") .. rw.stat end
    if rw.item then parts[#parts + 1] = T(ns.RARITY[rw.item].name) .. tr(" 등급 장비", " item") end
    return table.concat(parts, ", ")
end

local function buildQuests()
    local p = makePanel("quests", 350, 528, tr("퀘스트", "Quests"))
    p.actIndex = 1
    p.actName = UI.Font(p, 13)
    p.actName:SetPoint("TOP", p, "TOP", 0, -38)
    local prev = UI.Button(p, 24, 22, "<", function() p.actIndex = max(1, p.actIndex - 1); p.manual = true; p:Refresh() end)
    prev:SetPoint("TOPLEFT", p, "TOPLEFT", 12, -34)
    local nxt = UI.Button(p, 24, 22, ">", function() p.actIndex = min(#ns.ACTS, p.actIndex + 1); p.manual = true; p:Refresh() end)
    nxt:SetPoint("TOPRIGHT", p, "TOPRIGHT", -12, -34)
    p.blocks = {}
    for i = 1, 6 do
        local b = CreateFrame("Frame", nil, p)
        b:SetSize(326, 72)
        b:SetPoint("TOPLEFT", p, "TOPLEFT", 12, -64 - (i - 1) * 76)
        UI.Inset(b)
        b.nameText = UI.Font(b, 13)
        b.nameText:SetPoint("TOPLEFT", b, "TOPLEFT", 8, -6)
        b.state = UI.Font(b, 11)
        b.state:SetPoint("TOPRIGHT", b, "TOPRIGHT", -8, -7)
        b.desc = UI.Font(b, 11, "OVERLAY", "")
        b.desc:SetPoint("TOPLEFT", b, "TOPLEFT", 8, -24)
        b.desc:SetWidth(310)
        b.desc:SetJustifyH("LEFT")
        b.desc:SetTextColor(0.85, 0.85, 0.85)
        b.reward = UI.Font(b, 10, "OVERLAY", "")
        b.reward:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 8, 6)
        b.reward:SetTextColor(0.6, 0.85, 1)
        b.btn = UI.Button(b, 84, 20, "", function()
            if not b.q then return end
            if G:QuestState(b.q.id) == 2 then G:QuestTurnIn(b.q.id) else G:QuestAccept(b.q.id) end
            p:Refresh()
        end)
        b.btn:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -6, 4)
        p.blocks[i] = b
    end
    p:SetScript("OnShow", function(self) self.manual = false end)

    function p:Refresh()
        local zone = G.zone
        if not self.manual then self.actIndex = zone.act or 1 end
        local act = ns.ACTS[self.actIndex]
        self.actName:SetText(T(act.name) .. "  |cffa0a0a0" .. T(G:Diff().name) .. "|r")
        local atNpc = zone.isTown and zone.act == self.actIndex and G:Near("npc_quest", 5)
        for i, q in ipairs(act.quests) do
            local b = self.blocks[i]
            b.q = q
            local s = G:QuestState(q.id)
            local st = STATE_TEXT[s]
            b.nameText:SetText(T(q.name))
            b.nameText:SetTextColor(st[3], st[4], st[5])
            b.state:SetText(T(st))
            b.state:SetTextColor(st[3], st[4], st[5])
            local desc = T(q.desc)
            if q.type == "kill" and s == 1 then
                desc = desc .. "  (" .. G:QuestProgress(q.id) .. " / " .. q.count .. ")"
            end
            b.desc:SetText(desc)
            b.reward:SetText(tr("보상: ", "Reward: ") .. rewardText(q))
            if atNpc and s == 2 then
                b.btn.label:SetText(tr("완료하기", "Hand in")); b.btn:Show()
            elseif atNpc and s == 0 and G:QuestAvailable(q.id) then
                b.btn.label:SetText(tr("수락", "Accept")); b.btn:Show()
            else
                b.btn:Hide()
            end
        end
    end
end

---------------------------------------------------------------------------
-- Story: the quest giver speaks, and narration pages
---------------------------------------------------------------------------
local function portrait(parent, size)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(size, size)
    f.bg = UI.Solid(f, "BACKGROUND", 0.05, 0.05, 0.06, 1)
    f.bg:SetAllPoints(f)
    f.face = UI.Icon(f, size - 6, "ARTWORK")
    f.face:SetPoint("CENTER", f, "CENTER", 0, 0)
    f.frame = f:CreateTexture(nil, "OVERLAY")
    f.frame:SetTexture(UI.File("ui_portrait"))
    f.frame:SetAllPoints(f)
    return f
end

local function buildTalk()
    local p = makePanel("talk", 400, 316, "")
    p.face = portrait(p, 118)
    p.face:SetPoint("TOPLEFT", p, "TOPLEFT", 12, -38)
    p.who = UI.TitleFont(p, 17)
    p.who:SetPoint("TOPLEFT", p, "TOPLEFT", 140, -42)
    p.who:SetTextColor(0.95, 0.8, 0.45)
    p.topic = UI.Font(p, 12)
    p.topic:SetPoint("TOPLEFT", p, "TOPLEFT", 140, -64)
    p.topic:SetWidth(246)
    p.topic:SetJustifyH("LEFT")
    p.reward = UI.Font(p, 10, "OVERLAY", "")
    p.reward:SetPoint("TOPLEFT", p, "TOPLEFT", 140, -84)
    p.reward:SetWidth(246)
    p.reward:SetJustifyH("LEFT")
    p.reward:SetTextColor(0.6, 0.85, 1)
    slab(p, 10, 164, 380, 106)
    p.text = UI.TitleFont(p, 14, "OVERLAY", "")
    p.text:SetPoint("TOPLEFT", p, "TOPLEFT", 20, -172)
    p.text:SetWidth(360)
    p.text:SetJustifyH("LEFT")
    if p.text.SetSpacing then p.text:SetSpacing(4) end
    p.act = UI.Button(p, 130, 26, "", function()
        if p.q then
            if p.state == 2 then
                p.spoken = { q = p.q, done = true }
                G:QuestTurnIn(p.q.id)
            elseif p.state == 0 then
                G:QuestAccept(p.q.id)
                UI:HidePanel("talk")
                return
            end
        elseif p.spoken then
            p.spoken = nil
        end
        p:Refresh()
    end)
    p.act:SetPoint("BOTTOMLEFT", p, "BOTTOMLEFT", 12, 10)
    p.log = UI.Button(p, 110, 26, tr("퀘스트 목록", "Quest log"), function() UI:ShowPanel("quests") end)
    p.log:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", -12, 10)
    p:SetScript("OnShow", function(self) self.spoken = nil end)

    function p:Refresh()
        local zone = G.zone
        local act = ns.ACTS[zone.act or 1]
        local story = ns.STORY.acts[zone.act or 1]
        self.title:SetText(T(act.town.name))
        self.who:SetText(T(act.questNpc))
        UI.SetIcon(self.face.face, "face_" .. story.quest)
        -- Just handed in: the giver's closing words stay up until the player moves on.
        if self.spoken then
            local q = self.spoken.q
            self.q = nil
            self.topic:SetText("|cff66ff66" .. T(q.name) .. " - " .. tr("완료", "Complete") .. "|r")
            self.reward:SetText("")
            self.text:SetText(T(ns.STORY.quests[q.id].done))
            self.act.label:SetText(tr("계속", "Continue"))
            self.act:Show()
            return
        end
        local q, state
        for _, cand in ipairs(act.quests) do
            if G:QuestState(cand.id) == 2 then q, state = cand, 2; break end
        end
        if not q then
            for _, cand in ipairs(act.quests) do
                if G:QuestState(cand.id) == 0 and G:QuestAvailable(cand.id) then q, state = cand, 0; break end
            end
        end
        if not q then
            for _, cand in ipairs(act.quests) do
                if G:QuestState(cand.id) == 1 then q, state = cand, 1; break end
            end
        end
        self.q, self.state = q, state
        if not q then
            self.topic:SetText("")
            self.reward:SetText("")
            self.text:SetText(T(story.idle))
            self.act:Hide()
        elseif state == 2 then
            self.topic:SetText("|cff66ff66" .. T(q.name) .. "|r")
            self.reward:SetText(tr("보상: ", "Reward: ") .. rewardText(q))
            self.text:SetText(tr("(목표를 달성했습니다.)", "(The objective is complete.)"))
            self.act.label:SetText(tr("보고하기", "Report"))
            self.act:Show()
        elseif state == 0 then
            self.topic:SetText("|cffffd060" .. T(q.name) .. "|r")
            self.reward:SetText(tr("보상: ", "Reward: ") .. rewardText(q))
            self.text:SetText(T(ns.STORY.quests[q.id].offer))
            self.act.label:SetText(tr("수락", "Accept"))
            self.act:Show()
        else
            self.topic:SetText("|cffffd060" .. T(q.name) .. "|r  " .. tr("(진행 중)", "(in progress)"))
            self.reward:SetText("")
            local desc = T(q.desc)
            if q.type == "kill" then desc = desc .. "  (" .. G:QuestProgress(q.id) .. " / " .. q.count .. ")" end
            local words = ns.STORY.quests[q.id].progress
            self.text:SetText(words and (T(words) .. "\n\n|cffc8b890" .. desc .. "|r") or desc)
            self.act:Hide()
        end
    end
end

local function buildStory()
    local p = makePanel("story", 580, 260, "")
    slab(p, 10, 34, 560, 176)
    p.text = UI.TitleFont(p, 16, "OVERLAY", "")
    p.text:SetPoint("TOPLEFT", p, "TOPLEFT", 34, -42)
    p.text:SetSize(512, 160)
    p.text:SetJustifyH("CENTER")
    if p.text.SetJustifyV then p.text:SetJustifyV("MIDDLE") end
    if p.text.SetSpacing then p.text:SetSpacing(7) end
    p.text:SetTextColor(0.93, 0.9, 0.82)
    p.page = UI.Font(p, 11)
    p.page:SetPoint("BOTTOMLEFT", p, "BOTTOMLEFT", 16, 16)
    p.page:SetTextColor(0.6, 0.6, 0.6)
    p.next = UI.Button(p, 130, 26, "", function()
        p.index = p.index + 1
        if p.index > #p.pages then
            UI:HidePanel("story")
        else
            p:Refresh()
        end
    end)
    p.next:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", -12, 10)
    p.pages, p.index = {}, 1

    function p:Refresh()
        local pg = self.pages[self.index]
        if not pg then return end
        self.text:SetText(T(pg))
        self.page:SetText(self.index .. " / " .. #self.pages)
        self.next.label:SetText((self.index < #self.pages) and tr("다음", "Next") or tr("닫기", "Close"))
    end
end

-- Narration from the game. While auto-play runs nobody is reading: it goes to the log instead.
function UI:ShowStory(title, pages)
    if Bot.enabled then
        for _, pg in ipairs(pages) do G:Log(T(pg), 0.93, 0.9, 0.82) end
        return
    end
    local p = self.panels.story
    p.title:SetText(T(title))
    p.pages, p.index = pages, 1
    self:ShowPanel("story")
end

---------------------------------------------------------------------------
-- Vendor
---------------------------------------------------------------------------
local function buildVendor()
    local p = makePanel("vendor", 350, 362, tr("상인", "Merchant"))
    slab(p, 10, 34, 330, 138)
    slab(p, 10, 280, 330, 72)
    p.stock = {}
    for i = 1, 10 do
        local c = itemCell(p, 56)
        c:SetPoint("TOPLEFT", p, "TOPLEFT", 14 + ((i - 1) % 5) * 64, -40 - floor((i - 1) / 5) * 64)
        c.index = i
        c:SetScript("OnClick", function(self)
            if self.item and G:BuyItem(self.index) then
                GameTooltip:Hide()
                p:Refresh()
                if UI.panels.inv:IsShown() then UI.panels.inv:Refresh() end
            end
        end)
        c:SetScript("OnEnter", function(self)
            if self.item then
                itemTip(self, self.item, { tr("클릭: 구매 - ", "Click: buy - ") .. ns.comma(Items.Value(self.item)) .. tr(" 금화", " gold") }, true)
            end
        end)
        c:SetScript("OnLeave", UI.HideTip)
        p.stock[i] = c
    end
    p.buyLife = UI.Button(p, 158, 26, "", function()
        G:BuyPotion("life", (IsShiftKeyDown and IsShiftKeyDown()) and 5 or 1); p:Refresh()
    end, tr("Shift+클릭: 5개 구매", "Shift+click: buy 5"))
    p.buyLife:SetPoint("TOPLEFT", p, "TOPLEFT", 14, -176)
    p.buyMana = UI.Button(p, 158, 26, "", function()
        G:BuyPotion("mana", (IsShiftKeyDown and IsShiftKeyDown()) and 5 or 1); p:Refresh()
    end, tr("Shift+클릭: 5개 구매", "Shift+click: buy 5"))
    p.buyMana:SetPoint("TOPLEFT", p, "TOPLEFT", 178, -176)
    -- Scrolls: town portal (T takes one) and identify (right-click an unidentified item in the bags).
    p.buyTp = UI.Button(p, 158, 26, "", function()
        G:BuyScroll("tp", (IsShiftKeyDown and IsShiftKeyDown()) and 5 or 1); p:Refresh()
    end, tr("마을로 돌아가는 차원문(T)에 하나씩 듭니다. Shift+클릭: 5개", "Each town portal (T) takes one. Shift+click: buy 5"))
    p.buyTp:SetPoint("TOPLEFT", p, "TOPLEFT", 14, -208)
    p.buyId = UI.Button(p, 158, 26, "", function()
        G:BuyScroll("id", (IsShiftKeyDown and IsShiftKeyDown()) and 5 or 1); p:Refresh()
    end, tr("가방의 미확인 장비를 우클릭하면 그 자리에서 감정합니다. Shift+클릭: 5개", "Right-click an unidentified item in the bags to identify it on the spot. Shift+click: buy 5"))
    p.buyId:SetPoint("TOPLEFT", p, "TOPLEFT", 178, -208)
    p.sellAll = UI.Button(p, 322, 28, "", function()
        local char = G.char
        local cur = G:CurrentPower()
        for i = #char.inv, 1, -1 do
            local item = char.inv[i]
            if item.rarity <= Bot.opts.sellMax and not (Items.Usable(item, char.class) and G:PowerWith(item) > cur * 1.02) then
                G:SellItem(i)
            end
        end
        p:Refresh()
        if UI.panels.inv:IsShown() then UI.panels.inv:Refresh() end
    end, tr("자동사냥 설정의 '판매 등급' 이하이고 지금 장비보다 좋지 않은 아이템을 모두 팝니다.",
        "Sells everything at or below the auto-play sell tier that is not an upgrade."))
    p.sellAll:SetPoint("TOPLEFT", p, "TOPLEFT", 14, -244)
    local function refreshBags()
        p:Refresh()
        if UI.panels.inv:IsShown() then UI.panels.inv:Refresh() end
    end
    -- Gambling: pay for an unidentified item of a chosen type.
    p.gamTitle = UI.Font(p, 12)
    p.gamTitle:SetPoint("TOPLEFT", p, "TOPLEFT", 14, -288)
    p.gamTitle:SetTextColor(1, 0.82, 0.4)
    p.gamTitle:SetText(tr("도박  |cffa0a0a0종류를 골라 미확인 장비 구매|r", "Gamble  |cffa0a0a0buy an unidentified item of a type|r"))
    p.gam = {}
    for i = 1, 10 do
        local c = itemCell(p, 30)
        c:SetPoint("TOPLEFT", p, "TOPLEFT", 14 + (i - 1) * 32.5, -310)
        c:SetScript("OnClick", function(self)
            if self.base and G:Gamble(self.base) then refreshBags() end
        end)
        c:SetScript("OnEnter", function(self)
            if not self.base then return end
            UI.ShowTip(self, {
                { T(ns.BASES[self.base].name), 1, 0.82, 0.4 },
                { tr("아이템 레벨 ", "Item level ") .. G:ShopLevel(), 0.7, 0.7, 0.7 },
                { tr("가격: ", "Price: ") .. ns.comma(Items.GamblePrice(self.base, G:ShopLevel())) .. tr(" 금화", " gold"), 1, 0.85, 0.3 },
                { tr("마법 이상이 나오며, 희귀는 열 번에 한 번, 세트·고유는 아주 드물게 나옵니다.",
                    "Always magic or better; rare one time in ten, set or unique very rarely."), 0.5, 0.8, 1 },
            })
        end)
        c:SetScript("OnLeave", UI.HideTip)
        p.gam[i] = c
    end

    function p:Refresh()
        local char = G.char
        local items = G.vendor and G.vendor.items or {}
        local cur = G:CurrentPower()
        for i = 1, 10 do
            local item = items[i]
            local mark
            if item and Items.Usable(item, char.class) and G:PowerWith(item) > cur * 1.02 then mark = "|cff40ff40+|r" end
            self.stock[i]:SetItem(item, mark)
        end
        local price = ns.comma(G:PotionPrice())
        self.buyLife.label:SetText(tr("생명 물약 ", "Life potion ") .. price .. " G  (" .. char.potions.life .. ")")
        self.buyMana.label:SetText(tr("마나 물약 ", "Mana potion ") .. price .. " G  (" .. char.potions.mana .. ")")
        self.buyTp.label:SetText(tr("차원문 두루마리 ", "Portal scroll ") .. G:ScrollPrice("tp") .. " G  (" .. (char.scrolls.tp or 0) .. ")")
        self.buyId.label:SetText(tr("감정 두루마리 ", "Identify scroll ") .. G:ScrollPrice("id") .. " G  (" .. (char.scrolls.id or 0) .. ")")
        self.sellAll.label:SetText(tr("잡템 판매 (", "Sell junk (") .. T(ns.RARITY[min(4, Bot.opts.sellMax)].name) .. tr(" 이하)", " and below)"))
        self.title:SetText(UI.TownsfolkTitle("npc_vendor", tr("상인", "Merchant")))
        local n = 0
        for _, id in ipairs(ns.BASE_LIST) do
            local b = ns.BASES[id]
            if not b.class or b.class == ns.Gear(char.class) then
                n = n + 1
                local c = self.gam[n]
                if c then
                    c.base = id
                    c:SetItem(nil)
                    UI.SetIcon(c.icon, ns.ART.itemIcons[id][1])
                    c.icon:SetVertexColor(0.8, 0.8, 0.8)
                    c:Show()
                end
            end
        end
        for i = n + 1, #self.gam do self.gam[i].base = nil; self.gam[i]:Hide() end
    end
end


-- The title of a townsman's window: their role and, in town, their name.
function UI.TownsfolkTitle(kind, role)
    local zone = G.zone
    local act = zone and zone.isTown and ns.ACTS[zone.act or 1]
    local name = act and act[ns.TOWNSFOLK[kind].name]
    return name and (role .. "  |cffb0a080" .. T(name) .. "|r") or role
end

---------------------------------------------------------------------------
-- The smith: repairs and enhancement.
---------------------------------------------------------------------------
local function buildSmith()
    local p = makePanel("smith", 350, 236, tr("대장장이", "Smith"))
    local function refreshBags()
        p:Refresh()
        if UI.panels.inv:IsShown() then UI.panels.inv:Refresh() end
    end
    p.repair = UI.Button(p, 322, 28, "", function()
        G:RepairAll()
        refreshBags()
    end, tr("착용하거나 지닌 장비를 모두 수리합니다. 무형 장비는 수리할 수 없습니다.",
        "Mends everything worn or carried. Ethereal gear cannot be mended."))
    p.repair:SetPoint("TOPLEFT", p, "TOPLEFT", 14, -40)
    slab(p, 10, 80, 330, 146)
    -- Enhancement: click a worn item to raise it by one. Under each, how worn it is.
    p.enhTitle = UI.Font(p, 12)
    p.enhTitle:SetPoint("TOPLEFT", p, "TOPLEFT", 16, -88)
    p.enhTitle:SetTextColor(1, 0.82, 0.4)
    p.enhTitle:SetText(tr("장비 강화  |cffa0a0a0착용한 장비를 클릭 (+1마다 능력치 4%)|r",
        "Enhance  |cffa0a0a0click a worn item (+4% stats per level)|r"))
    p.enh, p.dur = {}, {}
    for i, slot in ipairs(ns.EQUIP_SLOTS) do
        local c = itemCell(p, 30)
        c:SetPoint("TOPLEFT", p, "TOPLEFT", 14 + (i - 1) * 32.5, -110)
        c.slot = slot
        local function tip(self)
            if self.item then
                itemTip(self, self.item, { tr("클릭: +", "Click: enhance to +") .. ((self.item.plus or 0) + 1)
                    .. tr(" 강화 - ", " - ") .. ns.comma(Items.EnhanceCost(self.item)) .. tr(" 금화", " gold") })
            else
                UI.ShowTip(self, { { T(ns.SLOT_NAMES[self.slot]), 0.8, 0.8, 0.8 } })
            end
        end
        c:SetScript("OnClick", function(self)
            if not self.item then return end
            if G:Enhance("equip", self.slot) then
                refreshBags()
                tip(self)
            end
        end)
        c:SetScript("OnEnter", tip)
        c:SetScript("OnLeave", UI.HideTip)
        p.enh[i] = c
        local d = UI.Font(p, 9)
        d:SetPoint("TOP", c, "BOTTOM", 0, -2)
        p.dur[i] = d
    end
    p.note = UI.Font(p, 11)
    p.note:SetPoint("TOPLEFT", p, "TOPLEFT", 16, -162)
    p.note:SetWidth(318)
    p.note:SetJustifyH("LEFT")
    p.note:SetTextColor(0.62, 0.6, 0.55)
    p.note:SetText(tr("숫자는 남은 내구도입니다. 다 닳은 장비는 효과가 없으니 빨갛게 되기 전에 고치세요. 활·화살통·장신구는 닳지 않습니다.",
        "Numbers show durability left. Broken gear does nothing, so mend it before it turns red. Bows, quivers and jewellery never wear."))

    function p:Refresh()
        local char = G.char
        self.title:SetText(UI.TownsfolkTitle("npc_smith", tr("대장장이", "Smith")))
        local cost = G:RepairAllCost()
        self.repair.label:SetText((cost > 0) and (tr("모두 수리  ", "Repair all  ") .. ns.comma(cost) .. tr(" 금화", " gold"))
            or tr("고칠 것이 없습니다", "Nothing needs mending"))
        for i, slot in ipairs(ns.EQUIP_SLOTS) do
            local it = char.equip[slot]
            self.enh[i]:SetItem(it, nil, nil)
            local mx = it and Items.MaxDur(it)
            if mx and mx > 0 then
                local f = Items.Dur(it) / mx
                self.dur[i]:SetText(floor(f * 100 + 0.5) .. "%")
                if f <= 0 then self.dur[i]:SetTextColor(1, 0.25, 0.2)
                elseif f < 0.25 then self.dur[i]:SetTextColor(1, 0.75, 0.2)
                else self.dur[i]:SetTextColor(0.7, 0.7, 0.65) end
            else
                self.dur[i]:SetText("")
            end
        end
    end
end

---------------------------------------------------------------------------
-- The captain of hirelings: hire one of three, or bring a fallen one back.
---------------------------------------------------------------------------
local function buildCaptain()
    local ROW = 78
    local p = makePanel("captain", 350, 96 + #ns.HIRELINGS * ROW, tr("용병 대장", "Captain"))
    p.intro = UI.Font(p, 11)
    p.intro:SetPoint("TOPLEFT", p, "TOPLEFT", 16, -40)
    p.intro:SetWidth(318)
    p.intro:SetJustifyH("LEFT")
    p.intro:SetTextColor(0.75, 0.72, 0.65)
    p.intro:SetText(tr("용병은 곁에서 함께 싸우며 레벨이 오르고, 무기·투구·갑옷을 따로 입습니다. 용병 창은 O 키입니다. 새로 고용하면 지금 용병은 떠나고 입던 장비는 가방으로 돌아옵니다.",
        "A hireling fights at your side, gains levels and wears a weapon, helm and armor of its own (O). Hiring another sends the "
        .. "current one away; what it wore comes back to the bags."))
    p.rows = {}
    for i, h in ipairs(ns.HIRELINGS) do
        local y = 84 + (i - 1) * ROW
        slab(p, 10, y, 330, ROW - 6)
        local r = {}
        r.icon = UI.Socket(p, 44)
        r.icon:SetPoint("TOPLEFT", p, "TOPLEFT", 18, -(y + 9))
        UI.SetIcon(r.icon.icon, h.icon)
        r.icon:EnableMouse(false)
        r.name = UI.Font(p, 13)
        r.name:SetPoint("TOPLEFT", p, "TOPLEFT", 70, -(y + 8))
        r.name:SetTextColor(1, 0.82, 0.4)
        r.desc = UI.Font(p, 11)
        r.desc:SetPoint("TOPLEFT", p, "TOPLEFT", 70, -(y + 26))
        r.desc:SetWidth(156)
        r.desc:SetJustifyH("LEFT")
        r.desc:SetTextColor(0.8, 0.78, 0.72)
        local arms = {}
        for id in pairs(h.weapons) do arms[#arms + 1] = T(ns.BASES[id].name) end
        table.sort(arms)
        r.desc:SetText(T(h.desc) .. "\n|cff909090" .. tr("무기: ", "Arms: ") .. table.concat(arms, ", ") .. "|r")
        r.btn = UI.Button(p, 104, 26, "", function()
            local mc = G:Merc()
            if G.char.hire == h.id and mc and mc.dead then G:ReviveMerc() else G:Hire(h.id) end
            p:Refresh()
            if UI.panels.merc:IsShown() then UI.panels.merc:Refresh() end
            if UI.panels.inv:IsShown() then UI.panels.inv:Refresh() end
        end)
        r.btn:SetPoint("TOPRIGHT", p, "TOPLEFT", 332, -(y + 18))
        r.state = UI.Font(p, 10)
        r.state:SetPoint("TOP", r.btn, "BOTTOM", 0, -3)
        r.id = h.id
        p.rows[i] = r
    end

    function p:Refresh()
        local char = G.char
        self.title:SetText(UI.TownsfolkTitle("npc_captain", tr("용병 대장", "Captain")))
        local mc = G:Merc()
        for i, h in ipairs(ns.HIRELINGS) do
            local r = self.rows[i]
            r.name:SetText(T(h.name))
            local on = char.hire == h.id
            if on and mc and mc.dead then
                r.btn.label:SetText(tr("되살리기 ", "Revive ") .. ns.comma(G:ReviveCost()) .. " G")
                r.state:SetText(tr("쓰러짐", "Fallen")); r.state:SetTextColor(1, 0.45, 0.35)
                UI.SetDisabled(r.btn, false)
            elseif on then
                r.btn.label:SetText(tr("고용 중", "In your pay"))
                r.state:SetText(tr("레벨 ", "Level ") .. (mc and mc.level or 1)); r.state:SetTextColor(0.4, 1, 0.4)
                UI.SetDisabled(r.btn, true)
            else
                r.btn.label:SetText(tr("고용 ", "Hire ") .. ns.comma(G:HireCost()) .. " G")
                r.state:SetText("")
                UI.SetDisabled(r.btn, false)
            end
        end
    end
end

---------------------------------------------------------------------------
-- The crucible: stones, sockets, recipes and the book of inscriptions. Carried everywhere.
---------------------------------------------------------------------------
local function buildForge()
    local W, H = 370, 600
    local p = makePanel("forge", W, H, tr("도가니", "Crucible"))
    p.view, p.page = 1, 1
    p.items, p.stonesIn = {}, {}
    local views = {}
    for i = 1, 3 do
        local v = CreateFrame("Frame", nil, p)
        v:SetAllPoints(p)
        v:SetFrameLevel(p:GetFrameLevel())
        views[i] = v
    end
    local tabNames = { tr("도가니", "Crucible"), tr("조합법", "Recipes"), tr("각인 도감", "Inscriptions") }
    p.tabs = {}
    for i = 1, 3 do
        local b = UI.Button(p, 114, 24, tabNames[i], function() p.view = i; p:Refresh() end)
        b:SetPoint("TOPLEFT", p, "TOPLEFT", 11 + (i - 1) * 117, -36)
        p.tabs[i] = b
    end
    local function refreshBags()
        p:Refresh()
        if UI.panels.inv:IsShown() then UI.panels.inv:Refresh() end
    end
    local function gold(fs) fs:SetTextColor(1, 0.82, 0.4); return fs end

    ----- View 1: the pot itself.
    local v1 = views[1]
    slab(v1, 10, 66, 350, 156)
    p.potTitle = gold(UI.Font(v1, 12))
    p.potTitle:SetPoint("TOPLEFT", v1, "TOPLEFT", 16, -72)
    p.potTitle:SetText(tr("재료  |cffa0a0a0가방의 장비와 아래 각인석을 클릭해 넣습니다|r", "Ingredients  |cffa0a0a0click items in your bags and stones below|r"))
    p.inCells = {}
    for i = 1, ns.CRUCIBLE_ITEMS do
        local c = itemCell(v1, 46)
        c:SetPoint("TOPLEFT", v1, "TOPLEFT", 16 + (i - 1) * 50, -92)
        c:SetScript("OnClick", function(self)
            if not self.item then return end
            for k, it in ipairs(p.items) do if it == self.item then table.remove(p.items, k); break end end
            ns.Sound.Play("click")
            GameTooltip:Hide()
            refreshBags()
        end)
        c:SetScript("OnEnter", function(self)
            if self.item then itemTip(self, self.item, { tr("클릭: 꺼내기", "Click: take out") }) end
        end)
        c:SetScript("OnLeave", UI.HideTip)
        p.inCells[i] = c
    end
    p.inStones = {}
    for i = 1, ns.CRUCIBLE_STONES do
        local c = CreateFrame("Button", nil, v1)
        c:SetSize(38, 38)
        c:SetPoint("TOPLEFT", v1, "TOPLEFT", 186 + (i - 1) * 42, -96)
        c.bg = UI.SlotBg(c)
        c.icon = UI.Icon(c, 30, "ARTWORK")
        c.icon:SetPoint("CENTER", c, "CENTER", 0, 0)
        c.rank = UI.Font(c, 10)
        c.rank:SetPoint("BOTTOMRIGHT", c, "BOTTOMRIGHT", -2, 2)
        c.hl = UI.Solid(c, "HIGHLIGHT", 1, 1, 1, 0.18)
        c.hl:SetAllPoints()
        c:SetScript("OnClick", function()
            if p.stonesIn[i] then
                table.remove(p.stonesIn, i)
                ns.Sound.Play("click")
                p:Refresh()
            end
        end)
        c:SetScript("OnEnter", function(self)
            local sn = p.stonesIn[i]
            if sn then
                local def = ns.STONES[sn[1]]
                UI.ShowTip(self, { { ns.StoneName(sn[1], sn[2]), def.color[1], def.color[2], def.color[3] },
                    { tr("클릭: 꺼내기", "Click: take out"), 0.5, 0.8, 1 } })
            end
        end)
        c:SetScript("OnLeave", UI.HideTip)
        p.inStones[i] = c
    end
    p.recipeName = gold(UI.TitleFont(v1, 14))
    p.recipeName:SetPoint("TOPLEFT", v1, "TOPLEFT", 16, -146)
    p.recipeDesc = UI.Font(v1, 10, "OVERLAY", "")
    p.recipeDesc:SetPoint("TOPLEFT", v1, "TOPLEFT", 16, -166)
    p.recipeDesc:SetWidth(338)
    p.recipeDesc:SetJustifyH("LEFT")
    p.recipeDesc:SetTextColor(0.75, 0.75, 0.75)
    if p.recipeDesc.SetSpacing then p.recipeDesc:SetSpacing(2) end
    p.work = UI.Button(v1, 170, 28, tr("연성", "Transmute"), function()
        local idx = p:Indices()
        local id, out = G:Combine(idx, p.stonesIn)
        if not id then ns.Sound.Play("deny"); return end
        p.items, p.stonesIn = {}, {}
        local what = (type(out) == "table") and Items.ColoredName(out) or ("|cffd0b0ff" .. tostring(out) .. "|r")
        p.result = T(ns.RECIPE_BY_ID[id].name) .. ": " .. what
        G:Log(tr("도가니 - ", "Crucible - ") .. p.result)
        refreshBags()
    end)
    p.work:SetPoint("TOPLEFT", v1, "TOPLEFT", 14, -228)
    p.clear = UI.Button(v1, 100, 28, tr("비우기", "Empty"), function()
        p.items, p.stonesIn, p.result = {}, {}, nil
        refreshBags()
    end)
    p.clear:SetPoint("TOPLEFT", v1, "TOPLEFT", 190, -228)

    slab(v1, 10, 262, 350, 190)
    p.pouchTitle = gold(UI.Font(v1, 12))
    p.pouchTitle:SetPoint("TOPLEFT", v1, "TOPLEFT", 16, -268)
    p.stones = {}
    for rank = 1, #ns.STONE_RANKS do
        for fi, fam in ipairs(ns.STONE_ORDER) do
            local c = CreateFrame("Button", nil, v1)
            c:SetSize(38, 28)
            c:SetPoint("TOPLEFT", v1, "TOPLEFT", 16 + (fi - 1) * 42.5, -288 - (rank - 1) * 32)
            c.bg = UI.SlotBg(c)
            c.icon = UI.Icon(c, 16 + rank * 2, "ARTWORK")
            c.icon:SetPoint("CENTER", c, "CENTER", -6, 0)
            c.count = UI.Font(c, 10)
            c.count:SetPoint("BOTTOMRIGHT", c, "BOTTOMRIGHT", -2, 2)
            c.edges = UI.Border(c, 0.1, 0.1, 0.1, 1, 2)
            c.hl = UI.Solid(c, "HIGHLIGHT", 1, 1, 1, 0.18)
            c.hl:SetAllPoints()
            c.family, c.rank = fam, rank
            c:RegisterForClicks("LeftButtonUp", "RightButtonUp")
            local function tip(self)
                local def = ns.STONES[fam]
                local lines = { { ns.StoneName(fam, rank) .. "  x" .. G:StoneCount(fam, rank), def.color[1], def.color[2], def.color[3] } }
                for _, cat in ipairs({ "weapon", "armor", "trinket" }) do
                    local eff = def[cat]
                    local where = (cat == "weapon") and tr("무기: ", "Weapon: ") or (cat == "armor") and tr("방어구: ", "Armor: ")
                        or tr("장신구: ", "Trinket: ")
                    lines[#lines + 1] = { where .. Items.AffixText(eff[1], eff[2][rank]), 0.55, 0.75, 1 }
                end
                lines[#lines + 1] = { tr("클릭: 도가니에 넣기", "Click: put into the crucible"), 0.4, 1, 0.4 }
                lines[#lines + 1] = { tr("우클릭: 소켓에 끼울 각인석으로 고르기 (그다음 장비 클릭)",
                    "Right-click: pick to set into a socket (then click an item)"), 0.4, 1, 0.4 }
                UI.ShowTip(self, lines)
            end
            c:SetScript("OnClick", function(self, button)
                local have = G:StoneCount(fam, rank)
                if button == "RightButton" then
                    if have > 0 then
                        local cur = p.stonePick
                        p.stonePick = (cur and cur[1] == fam and cur[2] == rank) and nil or { fam, rank }
                        ns.Sound.Play("click")
                    end
                else
                    local used = 0
                    for _, sn in ipairs(p.stonesIn) do if sn[1] == fam and sn[2] == rank then used = used + 1 end end
                    if have - used > 0 and #p.stonesIn < ns.CRUCIBLE_STONES then
                        p.stonesIn[#p.stonesIn + 1] = { fam, rank }
                        ns.Sound.Play("click")
                    else
                        ns.Sound.Play("deny")
                    end
                end
                p:Refresh()
                tip(self)
            end)
            c:SetScript("OnEnter", tip)
            c:SetScript("OnLeave", UI.HideTip)
            p.stones[#p.stones + 1] = c
        end
    end

    slab(v1, 10, 456, 350, 134)
    p.wornTitle = gold(UI.Font(v1, 12))
    p.wornTitle:SetPoint("TOPLEFT", v1, "TOPLEFT", 16, -462)
    p.worn = {}
    for i, slot in ipairs(ns.EQUIP_SLOTS) do
        local c = itemCell(v1, 31)
        c:SetPoint("TOPLEFT", v1, "TOPLEFT", 16 + (i - 1) * 34, -482)
        c.slot = slot
        local function tip(self)
            if self.item then
                itemTip(self, self.item, { p.stonePick and tr("클릭: 고른 각인석 끼우기", "Click: set the picked stone")
                    or tr("각인석을 우클릭으로 고른 다음 클릭하면 끼웁니다.", "Right-click a stone, then click here to set it.") })
            else
                UI.ShowTip(self, { { T(ns.SLOT_NAMES[self.slot]), 0.8, 0.8, 0.8 } })
            end
        end
        c:SetScript("OnClick", function(self)
            local pick = p.stonePick
            if not self.item or not pick or not G:SocketStone("equip", self.slot, pick[1], pick[2]) then
                ns.Sound.Play("deny")
                return
            end
            refreshBags()
            tip(self)
        end)
        c:SetScript("OnEnter", tip)
        c:SetScript("OnLeave", UI.HideTip)
        p.worn[i] = c
    end
    p.wornHint = UI.Font(v1, 10, "OVERLAY", "")
    p.wornHint:SetPoint("TOPLEFT", v1, "TOPLEFT", 16, -520)
    p.wornHint:SetWidth(338)
    p.wornHint:SetJustifyH("LEFT")
    p.wornHint:SetTextColor(0.7, 0.7, 0.7)
    if p.wornHint.SetSpacing then p.wornHint:SetSpacing(2) end

    ----- View 2: what the crucible can do.
    local v2 = views[2]
    slab(v2, 10, 66, 350, 524)
    p.recipeText = UI.Font(v2, 11, "OVERLAY", "")
    p.recipeText:SetPoint("TOPLEFT", v2, "TOPLEFT", 18, -74)
    p.recipeText:SetWidth(334)
    p.recipeText:SetJustifyH("LEFT")
    if p.recipeText.SetSpacing then p.recipeText:SetSpacing(3) end
    do
        local parts = {}
        for _, r in ipairs(ns.RECIPES) do
            parts[#parts + 1] = "|cffffd060" .. T(r.name) .. "|r\n|cffc8c8c8" .. T(r.desc) .. "|r"
        end
        p.recipeText:SetText(table.concat(parts, "\n\n"))
    end

    ----- View 3: the book of inscriptions.
    local v3 = views[3]
    local PER = 8
    slab(v3, 10, 66, 350, 490)
    p.rows = {}
    for i = 1, PER do
        local row = CreateFrame("Frame", nil, v3)
        row:SetSize(342, 58)
        row:SetPoint("TOPLEFT", v3, "TOPLEFT", 14, -70 - (i - 1) * 60)
        row.name = gold(UI.TitleFont(row, 13))
        row.name:SetPoint("TOPLEFT", row, "TOPLEFT", 4, -3)
        row.slot = UI.Font(row, 10, "OVERLAY", "")
        row.slot:SetPoint("TOPRIGHT", row, "TOPRIGHT", -4, -5)
        row.slot:SetTextColor(0.65, 0.65, 0.65)
        row.gems = {}
        for k = 1, 4 do
            local g = UI.Icon(row, 20, "ARTWORK")
            g:SetPoint("TOPLEFT", row, "TOPLEFT", 4 + (k - 1) * 21, -24)
            row.gems[k] = g
        end
        row.stats = UI.Font(row, 10, "OVERLAY", "")
        row.stats:SetPoint("TOPLEFT", row, "TOPLEFT", 94, -22)
        row.stats:SetWidth(244)
        row.stats:SetJustifyH("LEFT")
        row.stats:SetTextColor(0.55, 0.75, 1)
        if row.stats.SetSpacing then row.stats:SetSpacing(2) end
        row.line = UI.Solid(row, "ARTWORK", 0.45, 0.36, 0.2, 0.35)
        row.line:SetSize(334, 1)
        row.line:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 4, 0)
        p.rows[i] = row
    end
    local pages = math.ceil(#ns.INSCRIPTIONS / PER)
    p.prev = UI.Button(v3, 90, 26, tr("이전", "Previous"), function() p.page = max(1, p.page - 1); p:Refresh() end)
    p.prev:SetPoint("TOPLEFT", v3, "TOPLEFT", 14, -562)
    p.next = UI.Button(v3, 90, 26, tr("다음", "Next"), function() p.page = min(pages, p.page + 1); p:Refresh() end)
    p.next:SetPoint("TOPLEFT", v3, "TOPLEFT", 266, -562)
    p.pageText = UI.Font(v3, 12)
    p.pageText:SetPoint("TOP", v3, "TOPLEFT", W / 2, -564)
    p.codexNote = UI.Font(v3, 10, "OVERLAY", "")
    p.codexNote:SetPoint("TOP", v3, "TOPLEFT", W / 2, -583)
    p.codexNote:SetTextColor(0.6, 0.6, 0.6)
    p.codexNote:SetText(tr("수치는 지금 레벨의 장비에 정수를 썼을 때", "Numbers: gear of your level, set with essences"))

    -- Inventory indices of what lies in the pot (items no longer carried drop out).
    function p:Indices()
        local idx, keep = {}, {}
        for _, it in ipairs(self.items) do
            for i, inv in ipairs(G.char.inv) do
                if inv == it then idx[#idx + 1] = i; keep[#keep + 1] = it; break end
            end
        end
        self.items = keep
        return idx
    end
    function p:Holds(item)
        for _, it in ipairs(self.items) do if it == item then return true end end
        return false
    end
    -- A click on a carried item while the crucible is open.
    function p:TakeItem(index)
        local item = G.char.inv[index]
        if not item then return end
        local pick = self.stonePick
        if pick then
            if not G:SocketStone("inv", index, pick[1], pick[2]) then ns.Sound.Play("deny") end
        elseif self:Holds(item) then
            for k, it in ipairs(self.items) do if it == item then table.remove(self.items, k); break end end
            ns.Sound.Play("click")
        elseif #self.items < ns.CRUCIBLE_ITEMS then
            self.items[#self.items + 1] = item
            self.view = 1
            ns.Sound.Play("click")
        else
            ns.Sound.Play("deny")
        end
        refreshBags()
    end

    function p:Refresh()
        local char = G.char
        if self.forChar ~= char then
            self.forChar, self.items, self.stonesIn, self.stonePick, self.result = char, {}, {}, nil, nil
        end
        for i = 1, 3 do
            if i == self.view then views[i]:Show() else views[i]:Hide() end
            self.tabs[i].label:SetTextColor((i == self.view) and 1 or 0.7, (i == self.view) and 0.9 or 0.62, (i == self.view) and 0.5 or 0.45)
        end
        if self.view == 1 then
            local pick = self.stonePick
            if pick and G:StoneCount(pick[1], pick[2]) <= 0 then pick = nil; self.stonePick = nil end
            -- Stones in the pot must still be in the pouch.
            local used = {}
            for i = #self.stonesIn, 1, -1 do
                local sn = self.stonesIn[i]
                local key = sn[1] .. sn[2]
                used[key] = (used[key] or 0) + 1
                if used[key] > G:StoneCount(sn[1], sn[2]) then table.remove(self.stonesIn, i); used[key] = used[key] - 1 end
            end
            local idx = self:Indices()
            for i = 1, ns.CRUCIBLE_ITEMS do self.inCells[i]:SetItem(self.items[i]) end
            for i = 1, ns.CRUCIBLE_STONES do
                local c, sn = self.inStones[i], self.stonesIn[i]
                if sn then
                    local def = ns.STONES[sn[1]]
                    UI.SetIcon(c.icon, def.icon)
                    c.icon:SetVertexColor(def.color[1], def.color[2], def.color[3])
                    c.rank:SetText(ns.TIER_NUMERALS[sn[2]])
                else
                    c.icon:Hide()
                    c.rank:SetText("")
                end
            end
            local id = G:CrucibleRecipe(idx, self.stonesIn)
            local empty = (#idx == 0 and #self.stonesIn == 0)
            if id then
                self.recipeName:SetText(T(ns.RECIPE_BY_ID[id].name))
                self.recipeDesc:SetText(T(ns.RECIPE_BY_ID[id].desc))
            elseif empty then
                self.recipeName:SetText(self.result or "")
                self.recipeDesc:SetText(tr("재료를 넣으면 맞는 조합법이 여기에 나타납니다. 조합법은 위의 '조합법' 탭에, 각인은 '각인 도감' 탭에 있습니다.",
                    "Put ingredients in and the fitting recipe shows here. The Recipes tab lists them all; the Inscriptions tab lists every inscription."))
            else
                self.recipeName:SetText("|cffff6060" .. tr("맞는 조합법이 없습니다", "Nothing fits") .. "|r")
                self.recipeDesc:SetText(tr("이 재료로는 아무 일도 일어나지 않습니다. '조합법' 탭을 확인하세요.",
                    "Nothing would happen with these. See the Recipes tab."))
            end
            UI.SetDisabled(self.work, not id)
            self.pouchTitle:SetText(tr("각인석 주머니", "Stone pouch") .. (pick and ("  |cff66ff66" .. ns.StoneName(pick[1], pick[2])
                .. tr(" 고름 - 장비를 클릭하면 끼웁니다", " picked - click an item to set it") .. "|r") or ""))
            for _, c in ipairs(self.stones) do
                local def = ns.STONES[c.family]
                local n = G:StoneCount(c.family, c.rank)
                UI.SetIcon(c.icon, def.icon)
                local k = (n > 0) and 1 or 0.3
                c.icon:SetVertexColor(def.color[1] * k, def.color[2] * k, def.color[3] * k)
                c.count:SetText((n > 0) and n or "")
                local on = pick and pick[1] == c.family and pick[2] == c.rank
                for _, e in ipairs(c.edges) do e:SetVertexColor(on and 0.4 or 0.1, on and 1 or 0.1, on and 0.4 or 0.1, 1) end
            end
            self.wornTitle:SetText(tr("착용 장비의 소켓", "Sockets of what you wear"))
            for i, slot in ipairs(ns.EQUIP_SLOTS) do self.worn[i]:SetItem(char.equip[slot], nil, nil) end
            self.wornHint:SetText(tr("각인석을 우클릭으로 고른 뒤 착용 장비나 가방의 장비를 클릭하면 빈 소켓에 끼웁니다. 끼운 각인석은 '소거'로만 지울 수 있습니다. "
                    .. "일반(흰색) 장비의 소켓을 정해진 순서로 모두 채우면 각인이 새겨집니다.",
                "Right-click a stone, then click a worn or carried item to set it into a free socket. Only Scour empties sockets again. "
                    .. "Fill every socket of a plain (white) item in the right order to make an inscription."))
        elseif self.view == 3 then
            local first = (self.page - 1) * PER
            for i = 1, PER do
                local row, ins = self.rows[i], ns.INSCRIPTIONS[first + i]
                if ins then
                    -- Whether the stones for it are in the pouch (of any rank).
                    local need, can = {}, true
                    for _, fam in ipairs(ins.seq) do need[fam] = (need[fam] or 0) + 1 end
                    for fam, n in pairs(need) do
                        local have = 0
                        for rank = 1, #ns.STONE_RANKS do have = have + G:StoneCount(fam, rank) end
                        if have < n then can = false end
                    end
                    row.name:SetText(T(ins.name) .. (can and ("  |cff66ff66" .. tr("각인석 보유", "stones in hand") .. "|r") or ""))
                    local where = T(ns.SLOT_NAMES[ins.slot])
                    if ins.two then where = tr("양손 무기", "Two-handed weapon") elseif ins.shield then where = tr("방패", "Shield") end
                    local lvl = ns.INSCRIPTION_LEVEL[#ins.seq] or 1
                    row.slot:SetText(where .. " · " .. tr("소켓 ", "sockets ") .. #ins.seq
                        .. ((lvl > 1) and (" · " .. tr("아이템 레벨 ", "item level ") .. lvl .. "+") or ""))
                    for k = 1, 4 do
                        local fam = ins.seq[k]
                        if fam then
                            local def = ns.STONES[fam]
                            UI.SetIcon(row.gems[k], def.icon)
                            row.gems[k]:SetVertexColor(def.color[1], def.color[2], def.color[3])
                        else
                            row.gems[k]:Hide()
                        end
                    end
                    local parts = {}
                    for key, v in pairs(Items.InscriptionStats({ ilvl = char.level }, ins, 0.8)) do parts[#parts + 1] = Items.AffixText(key, v) end
                    table.sort(parts)
                    row.stats:SetText(table.concat(parts, ", "))
                    row:Show()
                else
                    row:Hide()
                end
            end
            self.pageText:SetText(self.page .. " / " .. pages)
            UI.SetDisabled(self.prev, self.page <= 1)
            UI.SetDisabled(self.next, self.page >= pages)
        end
    end
end

---------------------------------------------------------------------------
-- Stash (shared by every hero)
---------------------------------------------------------------------------
local function buildVault()
    local p = makePanel("vault", 368, 414, tr("보관함", "Stash"))
    -- Carved lintel over the vault.
    p.banner = p:CreateTexture(nil, "ARTWORK")
    p.banner:SetTexture(UI.File("ui_banner"))
    p.banner:SetTexCoord(0, 1, 0.19, 0.84)
    p.banner:SetSize(262, 84)
    p.banner:SetPoint("TOP", p, "TOP", 0, -36)
    slab(p, 10, 148, 348, 212)
    p.cells = {}
    p.page = 1
    local PAGE = ns.VAULT_PAGE
    p.pages = {}
    for i = 1, ns.VAULT_SIZE / PAGE do
        local b = UI.Button(p, 40, 22, ns.TIER_NUMERALS[i], function() p.page = i; p:Refresh() end,
            tr("보관함 칸막이 ", "Stash tab ") .. i)
        b:SetPoint("TOPLEFT", p, "TOPLEFT", 14 + (i - 1) * 44, -122)
        p.pages[i] = b
    end
    for i = 1, PAGE do
        local c = itemCell(p, 32)
        c:SetPoint("TOPLEFT", p, "TOPLEFT", 14 + ((i - 1) % 10) * 34, -152 - floor((i - 1) / 10) * 34)
        c.index = i
        c:SetScript("OnClick", function(self)
            if self.item and G:VaultTake((p.page - 1) * PAGE + self.index) then
                GameTooltip:Hide()
                p:Refresh()
                if UI.panels.inv:IsShown() then UI.panels.inv:Refresh() end
            end
        end)
        c:SetScript("OnEnter", function(self)
            if self.item then itemTip(self, self.item, { tr("클릭: 가방으로 꺼내기", "Click: take") }, true) end
        end)
        c:SetScript("OnLeave", UI.HideTip)
        p.cells[i] = c
    end
    p.count = UI.Font(p, 11)
    p.count:SetPoint("TOPRIGHT", p, "TOPRIGHT", -44, -12)
    p.count:SetTextColor(0.8, 0.8, 0.8)
    p.hint = UI.Font(p, 10, "OVERLAY", "")
    p.hint:SetPoint("BOTTOMLEFT", p, "BOTTOMLEFT", 14, 10)
    p.hint:SetWidth(340)
    p.hint:SetJustifyH("LEFT")
    p.hint:SetTextColor(0.65, 0.65, 0.65)
    p.hint:SetText(tr("모든 영웅이 함께 쓰는 보관함입니다(칸막이 넷, 각 60칸). 가방의 아이템을 우클릭하면 넣습니다.",
        "Shared by all of your heroes, four tabs of sixty. Right-click an item in your bags to store it."))

    function p:Refresh()
        local v = G.vault or {}
        local first = (self.page - 1) * PAGE
        for i = 1, PAGE do self.cells[i]:SetItem(v[first + i]) end
        for i, b in ipairs(self.pages) do
            local on = (i == self.page)
            b.label:SetTextColor(on and 1 or 0.7, on and 0.9 or 0.62, on and 0.5 or 0.45)
        end
        self.count:SetText(#v .. " / " .. ns.VAULT_SIZE)
    end
end

---------------------------------------------------------------------------
-- Waygate
---------------------------------------------------------------------------
local function buildWaygate()
    local p = makePanel("waygate", 350, 370, tr("차원문", "Waygate"))
    slab(p, 10, 34, 330, 76)
    slab(p, 10, 142, 330, 150)
    p.actIndex, p.tier = 1, 1
    p.diff = {}
    for d = 1, 3 do
        local b = UI.Button(p, 104, 24, T(ns.DIFFICULTIES[d].name), function()
            if G:SetDifficulty(d) then UI:HidePanel("waygate") end
        end)
        b:SetPoint("TOPLEFT", p, "TOPLEFT", 14 + (d - 1) * 110, -38)
        p.diff[d] = b
    end
    -- The Abyss: endless tiers past the third difficulty.
    local function maxTier() return max(0, G.char.maxDiff - 3) end
    p.abyssPrev = UI.Button(p, 24, 24, "<", function() p.tier = max(1, p.tier - 1); p:Refresh() end)
    p.abyssPrev:SetPoint("TOPLEFT", p, "TOPLEFT", 14, -66)
    p.abyss = UI.Button(p, 266, 24, "", function()
        if maxTier() >= 1 and G:SetDifficulty(3 + p.tier) then UI:HidePanel("waygate") end
    end, tr("심연은 끝이 없습니다. 지금 열린 가장 깊은 단계에서 마지막 우두머리를 쓰러뜨리면 다음 단계가 열립니다.",
        "The Abyss has no bottom. Slay the last boss on the deepest tier you have opened to open the next."))
    p.abyss:SetPoint("TOPLEFT", p, "TOPLEFT", 42, -66)
    p.abyssNext = UI.Button(p, 24, 24, ">", function() p.tier = min(max(1, maxTier()), p.tier + 1); p:Refresh() end)
    p.abyssNext:SetPoint("TOPLEFT", p, "TOPLEFT", 312, -66)
    p.info = UI.Font(p, 10, "OVERLAY", "")
    p.info:SetPoint("TOPLEFT", p, "TOPLEFT", 14, -96)
    p.info:SetTextColor(0.7, 0.7, 0.7)

    p.tabs = {}
    for a = 1, #ns.ACTS do
        local b = UI.Button(p, 60, 22, tr(a .. "막", "Act " .. a), function() p.actIndex = a; p:Refresh() end)
        b:SetPoint("TOPLEFT", p, "TOPLEFT", 14 + (a - 1) * 65.5, -116)
        p.tabs[a] = b
    end
    p.actName = UI.Font(p, 12)
    p.actName:SetPoint("TOPLEFT", p, "TOPLEFT", 14, -150)
    p.town = UI.Button(p, 110, 22, "", function()
        if G:WaygateTravel(p.actIndex) then UI:HidePanel("waygate") end
    end)
    p.town:SetPoint("TOPRIGHT", p, "TOPRIGHT", -14, -145)
    p.zones = {}
    for z = 1, 8 do
        local b = UI.Button(p, 158, 24, "", function(self)
            if self.zoneId and G:WaygateTravel(self.zoneId) then UI:HidePanel("waygate") end
        end)
        b:SetPoint("TOPLEFT", p, "TOPLEFT", 14 + ((z - 1) % 2) * 164, -174 - floor((z - 1) / 2) * 28)
        p.zones[z] = b
    end
    -- The Sealed Chamber: one of each seal opens it.
    p.seal = UI.Button(p, 322, 26, "", function()
        if G:OpenSeal() then UI:HidePanel("waygate") else ns.Sound.Play("deny") end
    end, function()
        local lines = {
            { tr("봉인의 방", "The Sealed Chamber"), 0.85, 0.7, 1 },
            { tr("막의 군주 셋이 함께 기다리는 방입니다. 영웅 레벨 +2의 강화된 군주들을 모두 쓰러뜨리면 고유·세트 장비 2개와 정수·핵 각인석이 나옵니다.",
                "Three lords of the acts wait here together, hardier and two levels above you. Felling all three yields two unique or set items and essence and core stones."), 0.9, 0.9, 0.9 },
            { tr("여는 데 인장이 종류별로 하나씩 듭니다. 인장은 고난과 심연에서 막의 군주가 떨어뜨립니다.",
                "Opening it takes one seal of each kind. The lords of the acts drop seals on Torment and in the Abyss."), 0.5, 0.8, 1 },
        }
        for _, sl in ipairs(ns.SEALS) do
            local n = G.char.seals[sl.id] or 0
            lines[#lines + 1] = { T(sl.name) .. "  x" .. n, (n > 0) and 0.4 or 0.6, (n > 0) and 1 or 0.6, (n > 0) and 0.4 or 0.6 }
        end
        return lines
    end)
    p.seal:SetPoint("TOPLEFT", p, "TOPLEFT", 14, -298)
    p.hint = UI.Font(p, 10, "OVERLAY", "")
    p.hint:SetPoint("BOTTOMLEFT", p, "BOTTOMLEFT", 14, 12)
    p.hint:SetTextColor(0.65, 0.65, 0.65)
    p.hint:SetText(tr("??? 는 아직 발을 들이지 않은 지역입니다. 숫자는 몬스터 레벨입니다.",
        "??? marks places you have not reached yet. The number is the monster level."))
    p:SetScript("OnShow", function(self) self.fresh = true end)

    function p:Refresh()
        local char = G.char
        local top = maxTier()
        do
            local parts = {}
            for _, sl in ipairs(ns.SEALS) do parts[#parts + 1] = tostring(char.seals[sl.id] or 0) end
            self.seal.label:SetText(tr("봉인의 방", "The Sealed Chamber") .. "   |cffb0a0c8" .. tr("인장 ", "seals ")
                .. table.concat(parts, " · ") .. "|r")
            UI.SetDisabled(self.seal, not G:CanOpenSeal())
        end
        if self.fresh then
            self.fresh = false
            self.actIndex = G.zone.act or 1
            self.tier = (char.diff > 3) and (char.diff - 3) or max(1, top)
        end
        self.tier = max(1, min(max(1, top), self.tier))
        for d = 1, 3 do
            local b = self.diff[d]
            UI.SetDisabled(b, d > char.maxDiff)
            if d == char.diff then UI.TintButton(b, 1, 0.8, 0.45) else UI.TintButton(b, 1, 1, 1) end
        end
        if top < 1 then
            self.abyss.label:SetText(tr("심연 - 고난 난이도를 끝내면 열립니다", "The Abyss - finish Torment to open it"))
        else
            local D = ns.Difficulty(3 + self.tier)
            self.abyss.label:SetText(T(D.name) .. ((char.diff == 3 + self.tier) and tr("  (현재)", "  (current)") or tr("  입장", "  - enter"))
                .. "   |cffa0a0a0" .. top .. tr("단계까지 열림", " open") .. "|r")
        end
        UI.SetDisabled(self.abyss, top < 1)
        UI.SetDisabled(self.abyssPrev, top < 1 or self.tier <= 1)
        UI.SetDisabled(self.abyssNext, top < 1 or self.tier >= top)
        if char.diff > 3 then UI.TintButton(self.abyss, 0.8, 0.65, 1) else UI.TintButton(self.abyss, 1, 1, 1) end
        local D = G:Diff()
        self.info:SetText(T(D.name) .. ":  " .. tr("저항 ", "resistances ") .. D.res .. "   " .. tr("몬스터 생명력 x", "monster life x")
            .. string.format("%.1f", D.hp) .. "   " .. tr("피해 x", "damage x") .. string.format("%.1f", D.dmg)
            .. ((D.mf > 0) and ("   " .. tr("발견 +", "find +") .. D.mf .. "%") or ""))

        local ways, maxAct = G:Ways(), G:MaxAct()
        for a, b in ipairs(self.tabs) do
            UI.SetDisabled(b, a > maxAct)
            if a == self.actIndex then UI.TintButton(b, 1, 0.8, 0.45) else UI.TintButton(b, 1, 1, 1) end
        end
        local act = ns.ACTS[self.actIndex]
        local open = self.actIndex <= maxAct
        self.actName:SetText(T(act.name))
        self.actName:SetTextColor(open and 1 or 0.4, open and 0.85 or 0.4, open and 0.5 or 0.4)
        self.town.label:SetText(T(act.town.name))
        UI.SetDisabled(self.town, not open)
        for z, b in ipairs(self.zones) do
            local zone = act.zones[z]
            if zone then
                local known = open and ways[zone.id]
                b.zoneId = zone.id
                local blight = known and G:Blight() == zone.id
                b.label:SetText(known and (T(zone.name) .. "  " .. (blight and G:BlightLevel(zone) or ns.ZoneLevel(zone, char.diff))
                    .. (blight and ("  |cffff6050" .. tr("재앙", "Blighted") .. "|r") or "")) or "???")
                UI.SetDisabled(b, not known)
                b:Show()
            else
                b.zoneId = nil
                b:Hide()
            end
        end
    end
end

---------------------------------------------------------------------------
-- Auto-play settings
---------------------------------------------------------------------------
local function buildAuto()
    local p = makePanel("auto", 300, 558, tr("자동사냥과 설정", "Auto-play and settings"))
    slab(p, 10, 34, 280, 314)
    slab(p, 10, 352, 280, 136)
    local o = function() return Bot.opts end
    local y = -38
    p.checks = {}
    local function addCheck(key, label, tip)
        local c = checkBox(p, label, function() return o()[key] end, function(v) o()[key] = v end, tip)
        c:SetPoint("TOPLEFT", p, "TOPLEFT", 14, y)
        y = y - 22
        p.checks[#p.checks + 1] = c
    end
    addCheck("fight", tr("자동 전투", "Fight monsters"))
    addCheck("loot", tr("자동 줍기", "Pick up loot"))
    addCheck("potion", tr("물약 자동 사용 및 구매", "Use and buy potions"))
    addCheck("equip", tr("더 좋은 장비 자동 착용", "Equip upgrades"))
    addCheck("points", tr("능력치/기술 점수 자동 분배", "Spend attribute and skill points"))
    addCheck("sell", tr("잡템 자동 판매 (가방이 차면 귀환)", "Sell junk (recalls when bags fill)"))
    addCheck("quest", tr("퀘스트 자동 수락/진행/완료", "Run quests automatically"))
    addCheck("progress", tr("다음 액트/난이도/심연 단계 자동 진행", "Advance acts, difficulties and tiers"),
        tr("끄면 지금 열린 곳에서 파밍만 반복합니다. 켜 두면 심연 단계도 알아서 올리고, 계속 죽으면 한 단계 내려 파밍합니다.",
            "When off the bot only farms what is open. When on it also climbs Abyss tiers and steps down a tier if it keeps dying."))
    addCheck("enhance", tr("남는 금화로 장비 강화", "Enhance gear with spare gold"),
        tr("물약 값은 남겨 두고, 전투력이 가장 많이 오르는 장비부터 강화합니다.",
            "Keeps a potion reserve and enhances whatever gains the most power first."))
    addCheck("gamble", tr("남는 금화로 도박", "Gamble with spare gold"),
        tr("가장 약한 부위의 장비를 도박으로 노립니다.", "Gambles for the weakest slot."))
    addCheck("vault", tr("고유/세트 보관함 수집", "Collect uniques and sets"),
        tr("쓰지 않는 고유와 세트는 종류별로 가장 좋은 것 하나씩 보관함에 모으고 나머지는 팝니다. 세트가 모이면 자동으로 입습니다.",
            "Keeps the best copy of every unused unique and set piece in the stash and sells the rest. Wears a set once it comes together."))
    local bg = checkBox(p, tr("창을 닫아도 계속 사냥", "Keep playing while closed"),
        function() return AshenAbyssDB.background ~= false end, function(v) AshenAbyssDB.background = v end)
    bg:SetPoint("TOPLEFT", p, "TOPLEFT", 14, y); y = y - 22
    p.checks[#p.checks + 1] = bg
    local kb = checkBox(p, tr("창 위에서 키보드 단축키 사용", "Keyboard shortcuts over the window"),
        function() return AshenAbyssDB.keys ~= false end, function(v) AshenAbyssDB.keys = v end)
    kb:SetPoint("TOPLEFT", p, "TOPLEFT", 14, y); y = y - 22
    p.checks[#p.checks + 1] = kb
    local snd = checkBox(p, tr("효과음", "Sound effects"),
        function() return not AshenAbyssDB.mute end, function(v) AshenAbyssDB.mute = not v end)
    snd:SetPoint("TOPLEFT", p, "TOPLEFT", 14, y)
    p.checks[#p.checks + 1] = snd
    local mus = checkBox(p, tr("배경 음악", "Music"),
        function() return AshenAbyssDB.music ~= false end, function(v) AshenAbyssDB.music = v end)
    mus:SetPoint("TOPLEFT", p, "TOPLEFT", 150, y); y = y - 28
    p.checks[#p.checks + 1] = mus

    p.cycles = {}
    local function addCycle(label, values, get, set, fmt)
        local name = UI.Font(p, 12)
        name:SetPoint("TOPLEFT", p, "TOPLEFT", 14, y - 4)
        name:SetText(label)
        local b = UI.Button(p, 110, 22, "", function(self)
            local cur, idx = get(), 1
            for i, v in ipairs(values) do if v == cur then idx = i end end
            set(values[idx % #values + 1])
            self:Refresh()
        end)
        b:SetPoint("TOPRIGHT", p, "TOPRIGHT", -14, y)
        function b:Refresh() self.label:SetText(fmt(get())) end
        p.cycles[#p.cycles + 1] = b
        y = y - 26
    end
    local function rarName(v) return T(ns.RARITY[v].name) end
    addCycle(tr("줍기 최소 등급", "Loot tier"), { 0, 1, 2, 3, 4 }, function() return o().lootMin end,
        function(v) o().lootMin = v end, function(v) return rarName(v) .. tr(" 이상", "+") end)
    addCycle(tr("판매 등급", "Sell tier"), { 1, 2, 3, 4 }, function() return min(4, o().sellMax) end,
        function(v) o().sellMax = v end, function(v) return rarName(v) .. tr(" 이하", " & below") end)
    addCycle(tr("생명 물약 사용", "Life potion at"), { 30, 40, 50, 60, 70 }, function() return o().lifePct end,
        function(v) o().lifePct = v end, function(v) return v .. "%" end)
    addCycle(tr("마나 물약 사용", "Mana potion at"), { 10, 25, 40 }, function() return o().manaPct end,
        function(v) o().manaPct = v end, function(v) return v .. "%" end)
    addCycle(tr("물약 보유 목표", "Potions to carry"), { 5, 10, 15, 20 }, function() return o().stock end,
        function(v) o().stock = v end, function(v) return tostring(v) end)

    p.toggle = UI.Button(p, 272, 30, "", function() UI:ToggleBot(); p:Refresh() end)
    p.toggle:SetPoint("BOTTOM", p, "BOTTOM", 0, 34)
    p.status = UI.Font(p, 11, "OVERLAY", "")
    p.status:SetPoint("BOTTOM", p, "BOTTOM", 0, 14)
    p.status:SetTextColor(0.5, 1, 0.5)

    function p:Refresh()
        for _, c in ipairs(self.checks) do c:Refresh() end
        for _, c in ipairs(self.cycles) do c:Refresh() end
        self.toggle.label:SetText(Bot.enabled and tr("자동사냥 중지", "Stop auto-play") or tr("자동사냥 시작", "Start auto-play"))
        self.status:SetText(Bot.enabled and (Bot.status or "") or "")
    end
end

---------------------------------------------------------------------------
-- Start screen: saved heroes and new hero creation
---------------------------------------------------------------------------
local MAX_HEROES = 8

local function buildStart()
    local p = makePanel("start", 772, 560, tr("잿빛 심연", "Ashen Abyss"))
    p.subtitle = UI.Font(p, 12, "OVERLAY", "")
    p.subtitle:SetPoint("TOPLEFT", p, "TOPLEFT", 14, -36)
    p.subtitle:SetTextColor(0.8, 0.75, 0.65)
    p.subtitle:SetText(tr("태양이 꺼진 세계. 등불지기가 되어 다섯 개의 땅을 지나 별 없는 봉우리에서 첫 불꽃을 되살리세요.",
        "The sun has gone out. Carry the lantern across five lands and rekindle the First Flame on the Starless Peak."))
    -- Saved heroes, two columns.
    p.slots = {}
    for i = 1, MAX_HEROES do
        local row = CreateFrame("Frame", nil, p)
        row:SetSize(368, 30)
        row:SetPoint("TOPLEFT", p, "TOPLEFT", 14 + ((i - 1) % 2) * 376, -58 - floor((i - 1) / 2) * 33)
        UI.Inset(row)
        row.text = UI.Font(row, 11)
        row.text:SetPoint("LEFT", row, "LEFT", 8, 0)
        row.text:SetWidth(232)
        row.text:SetJustifyH("LEFT")
        row.play = UI.Button(row, 60, 22, tr("계속", "Play"), function()
            UI:StartChar(row.index)
            UI:HidePanel("start")
        end)
        row.play:SetPoint("RIGHT", row, "RIGHT", -62, 0)
        row.del = UI.Button(row, 54, 22, tr("삭제", "Delete"), function(self)
            if self.armed and GetTime and GetTime() - self.armed < 3 then
                table.remove(AshenAbyssDB.chars, row.index)
                if AshenAbyssDB.current == row.index then
                    AshenAbyssDB.current = nil
                    G.char = nil
                elseif AshenAbyssDB.current and AshenAbyssDB.current > row.index then
                    AshenAbyssDB.current = AshenAbyssDB.current - 1
                end
                self.armed = nil
                p:Refresh()
            else
                self.armed = GetTime and GetTime() or 0
                self.label:SetText("|cffff4040" .. tr("확인", "Sure?") .. "|r")
            end
        end)
        row.del:SetPoint("RIGHT", row, "RIGHT", -4, 0)
        p.slots[i] = row
    end
    p.newTitle = UI.Font(p, 13)
    p.newTitle:SetPoint("TOPLEFT", p, "TOPLEFT", 14, -198)
    p.newTitle:SetText(tr("새 영웅 만들기", "Create a new hero"))
    p.newTitle:SetTextColor(1, 0.82, 0.4)
    -- One life: a hero made with this ticked is gone for good on its first death.
    p.oneLife = false
    p.hardcore = checkBox(p, tr("단 하나의 목숨 (죽으면 끝)", "One life (death is final)"),
        function() return p.oneLife end, function(v) p.oneLife = v end,
        tr("이 칸을 켜고 만든 영웅은 한 번 죽으면 되살아나지 않습니다. 명부에는 남습니다.",
            "A hero made with this ticked does not come back from its first death. It stays on the roll."))
    p.hardcore:SetPoint("TOPLEFT", p, "TOPLEFT", 500, -196)
    p.hardcore:Refresh()

    -- What the class under the pointer is about.
    local info = CreateFrame("Frame", nil, p)
    info:SetSize(744, 112)
    info:SetPoint("BOTTOMLEFT", p, "BOTTOMLEFT", 14, 12)
    UI.Inset(info)
    info.socket = info:CreateTexture(nil, "BORDER")
    info.socket:SetTexture(UI.File("hud_socket"))
    info.socket:SetSize(56, 56)
    info.socket:SetPoint("TOPLEFT", info, "TOPLEFT", 10, -10)
    info.icon = UI.Icon(info, 40, "ARTWORK")
    info.icon:SetPoint("CENTER", info.socket, "CENTER", 0, 0)
    info.title = UI.TitleFont(info, 18)
    info.title:SetPoint("TOPLEFT", info, "TOPLEFT", 78, -12)
    info.title:SetTextColor(0.95, 0.8, 0.45)
    info.desc = UI.Font(info, 12, "OVERLAY", "")
    info.desc:SetPoint("TOPLEFT", info, "TOPLEFT", 78, -36)
    info.desc:SetWidth(650)
    info.desc:SetJustifyH("LEFT")
    info.desc:SetTextColor(0.88, 0.88, 0.88)
    info.trees = UI.Font(info, 12, "OVERLAY", "")
    info.trees:SetPoint("BOTTOMLEFT", info, "BOTTOMLEFT", 78, 30)
    info.trees:SetTextColor(0.6, 0.85, 1)
    info.stats = UI.Font(info, 11, "OVERLAY", "")
    info.stats:SetPoint("BOTTOMLEFT", info, "BOTTOMLEFT", 78, 11)
    info.stats:SetTextColor(0.7, 0.7, 0.7)
    p.info = info
    function p:ShowClass(id)
        local cls = CLASSES[id]
        self.pickedClass = id
        UI.SetIcon(info.icon, "class_" .. id)
        info.title:SetText(T(cls.name))
        info.desc:SetText(T(cls.desc))
        info.trees:SetText(tr("기술 갈래: ", "Skill trees: ") .. T(cls.trees[1].name) .. "  ·  " .. T(cls.trees[2].name)
            .. "  ·  " .. T(cls.trees[3].name))
        local parts = {}
        for _, k in ipairs(ns.STAT_KEYS) do parts[#parts + 1] = T(ns.STAT_NAMES[k]) .. " " .. cls.base[k] end
        info.stats:SetText(table.concat(parts, "   "))
        for i, cid in ipairs(ns.CLASS_ORDER) do
            local on = (cid == id)
            for _, e in ipairs(self.cards[i].edges) do e:SetVertexColor(on and 0.95 or 0.1, on and 0.75 or 0.1, on and 0.3 or 0.1, 1) end
        end
    end

    -- The seven heroes stand in a row.
    p.cards = {}
    for i, id in ipairs(ns.CLASS_ORDER) do
        local cls = CLASSES[id]
        local card = CreateFrame("Frame", nil, p)
        card:SetSize(102, 204)
        card:SetPoint("TOPLEFT", p, "TOPLEFT", 14 + (i - 1) * 107, -220)
        UI.Inset(card)
        card:EnableMouse(true)
        card.edges = UI.Border(card, 0.1, 0.1, 0.1, 1, 2)
        -- Firelight behind the figure, so dark leathers read against the stone.
        card.glow = card:CreateTexture(nil, "BORDER")
        card.glow:SetTexture(UI.File("light"))
        card.glow:SetBlendMode("ADD")
        card.glow:SetVertexColor(0.55, 0.42, 0.3, 0.32)      -- a dim lamp behind each hero, not a sunburst
        card.glow:SetSize(150, 170)
        card.glow:SetPoint("BOTTOM", card, "BOTTOM", 0, 44)
        card.figure = card:CreateTexture(nil, "ARTWORK")
        -- Every hero the same height, feet in the middle of the card just above the name.
        UI.PlaceFigure(card.figure, card, cls.sprite, 6, 0, 51, 74, 108)
        card.title = UI.TitleFont(card, 14)
        card.title:SetPoint("BOTTOM", card, "BOTTOM", 0, 38)
        card.title:SetText(T(cls.name))
        card:SetScript("OnEnter", function() p:ShowClass(id) end)
        card.btn = UI.Button(card, 90, 24, tr("시작", "Begin"), function()
            local db = AshenAbyssDB
            if #db.chars >= MAX_HEROES then
                p.newTitle:SetText("|cffff4040" .. tr("영웅은 8명까지 만들 수 있습니다. 먼저 하나를 삭제하세요.",
                    "You can keep up to 8 heroes. Delete one first.") .. "|r")
                return
            end
            local name = (UnitName and UnitName("player")) or T(cls.name)
            local hero = G:NewChar(id, name)
            hero.hardcore = p.oneLife or nil
            db.chars[#db.chars + 1] = hero
            UI:StartChar(#db.chars)
            UI:HidePanel("start")
        end)
        card.btn:SetPoint("BOTTOM", card, "BOTTOM", 0, 8)
        card.btn:HookScript("OnEnter", function() p:ShowClass(id) end)
        p.cards[i] = card
    end

    function p:Refresh()
        local db = AshenAbyssDB
        self:ShowClass(self.pickedClass or ns.CLASS_ORDER[1])
        for i = 1, MAX_HEROES do
            local row, c = self.slots[i], db.chars[i]
            row.index = i
            if c then
                row.text:SetText(T(CLASSES[c.class].name) .. "  " .. tr("레벨 ", "Lv ") .. c.level
                    .. (((c.rank or 0) > 0) and ("  " .. tr("초월 ", "Asc ") .. c.rank) or "")
                    .. "  ·  " .. T(ns.Difficulty(c.diff or 1).name) .. "  ·  " .. c.name)
                -- One-life heroes are named in red; a fallen one stays on the roll but cannot be played.
                if c.fallen then
                    row.text:SetText("|cff909090" .. tr("[전사] ", "[Fallen] ") .. T(CLASSES[c.class].name) .. "  "
                        .. tr("레벨 ", "Lv ") .. c.level .. "  ·  " .. c.name .. "|r")
                elseif c.hardcore then
                    row.text:SetText("|cffff5050" .. tr("[단명] ", "[One life] ") .. "|r" .. row.text:GetText())
                end
                row.text:SetTextColor(1, 1, 1)
                row.play:Show(); row.del:Show()
                if c.fallen then row.play:Hide() end
                row.del.label:SetText(tr("삭제", "Delete"))
                row.del.armed = nil
            else
                row.text:SetText(tr("(빈 슬롯)", "(empty slot)"))
                row.text:SetTextColor(0.5, 0.5, 0.5)
                row.play:Hide(); row.del:Hide()
            end
        end
        self.newTitle:SetText(tr("새 영웅 만들기", "Create a new hero"))
    end
end

---------------------------------------------------------------------------
-- Help
---------------------------------------------------------------------------
local function buildHelp()
    local p = makePanel("help", 600, 560, tr("도움말", "Help"))
    slab(p, 10, 34, 580, 212)
    -- Controls: key caps with what they do.
    local function row(x, y, keys, text)
        local kx = x
        for _, k in ipairs(keys) do
            local wide = (k == "k_space" or k == "k_shift" or k == "k_alt" or k == "k_tab" or k == "k_esc")
            local t = UI.Icon(p, 24, "ARTWORK")
            t:SetPoint("TOPLEFT", p, "TOPLEFT", kx, -y)
            UI.SetIcon(t, k)
            kx = kx + (wide and 26 or 25)
        end
        local fs = UI.Font(p, 12, "OVERLAY", "")
        fs:SetPoint("TOPLEFT", p, "TOPLEFT", max(kx + 6, x + 108), -(y + 6))
        fs:SetText(text)
    end
    local L, R = 20, 310
    row(L, 42, { "k_lmb" }, tr("이동 / 공격 / 줍기 / 대화", "Move / attack / pick up / talk"))
    row(L, 70, { "k_rmb" }, tr("두 번째 기술", "Second skill"))
    row(L, 98, { "k_shift", "k_lmb" }, tr("제자리 공격", "Attack in place"))
    row(L, 126, { "k_q", "k_w", "k_e", "k_r" }, tr("기술", "Skills"))
    row(L, 154, { "k_1", "k_2" }, tr("생명 / 마나 물약", "Life / mana potion"))
    row(L, 182, { "k_t" }, tr("마을 귀환", "Recall to town"))
    row(L, 210, { "k_space" }, tr("정지", "Stop"))
    row(R, 42, { "k_c" }, tr("캐릭터", "Character"))
    row(R, 70, { "k_i" }, tr("가방과 장비", "Bags and gear"))
    row(R, 98, { "k_k" }, tr("기술", "Skill trees"))
    row(R, 126, { "k_j" }, tr("퀘스트", "Quests"))
    row(R, 154, { "k_m", "k_tab" }, tr("지도: 구석 / 전체 / 끄기", "Map: corner / full / off"))
    row(R, 182, { "k_f" }, tr("자동사냥", "Auto-play"))
    row(L + 150, 210, { "k_u" }, tr("도가니", "Crucible"))
    row(R, 210, { "k_alt" }, tr("모든 아이템 이름 표시", "Show all item names"))

    slab(p, 10, 252, 580, 298)
    p.text = UI.Font(p, 12, "OVERLAY", "")
    p.text:SetPoint("TOPLEFT", p, "TOPLEFT", 20, -260)
    p.text:SetWidth(560)
    p.text:SetJustifyH("LEFT")
    if p.text.SetSpacing then p.text:SetSpacing(4) end
    p.text:SetText(tr(
        "마우스 휠: 확대/축소.  창 가장자리 드래그: 창 크기 조절.  제목 표시줄 드래그: 창 이동.\n\n"
        .. "|cffffd060진행|r\n"
        .. "마을의 퀘스트 주는 이(!)와 이야기해 퀘스트를 받고, 차원문으로 사냥터에 갑니다. 막은 다섯 개이고 "
        .. "막마다 지역 여덟 곳과 퀘스트 여섯 개가 있습니다. 다섯 번째 막을 끝내면 숙련, 고난 난이도가 차례로 열립니다.\n"
        .. "기술은 직업마다 세 갈래이고, 윗단 기술은 레벨과 선행 기술이 필요합니다. 시너지로 연결된 기술은 서로를 강하게 합니다.\n\n"
        .. "|cffffd060끝없는 파밍|r\n"
        .. "고난을 끝내면 |cffc0a0ff심연|r이 열립니다. 단계에는 끝이 없고, 깊을수록 몬스터가 강해지고 아이템 레벨과 발견 확률이 오릅니다. "
        .. "심연의 고유·세트는 |cffc0a0ff심연의|r 장비(능력치 +30%)로 나올 수 있습니다. 99레벨 이후의 경험치는 |cffc0a0ff초월 등급|r이 됩니다.\n"
        .. "마을에는 역할이 나뉜 주민들이 있습니다. |cffffd060상인|r은 장비·물약·두루마리를 사고팔고 |cffffd060도박|r을 받아 주며, "
        .. "|cffffd060대장장이|r는 수리와 |cffffd060강화|r를, |cffffd060용병 대장|r은 고용과 되살리기를 맡습니다. 보관함은 모든 영웅이 함께 씁니다.\n"
        .. "|cffffd060도가니|r(U)는 어디서나 열 수 있습니다. |cffffd060각인석|r을 소켓에 끼우고, 장비와 각인석을 넣어 응축·재련·벼림·분해 같은 "
        .. "조합을 합니다. 일반 장비의 소켓을 정해진 순서로 채우면 |cffffd060각인|r이 새겨지며, 각인 목록은 도가니의 도감에 있습니다. "
        .. "사냥터의 |cffffd060성소|r는 잠시 축복을 줍니다. "
        .. "용병 대장에게서 |cffffd060용병|r을 고용하면 곁에서 함께 싸웁니다. 용병은 레벨이 오르고 장비를 따로 입히며(O), 쓰러지면 용병 대장이 되살립니다. "
        .. "죽으면 잃은 금화와 경험치가 |cffff9a70시체|r에 남고, 그 지역으로 돌아가 시체를 클릭하면 되찾습니다.\n\n"
        .. "|cffffd060아이템|r\n"
        .. "등급은 |cff9d9d9d저급|r, 일반, 고급, |cff6969ff마법|r, |cffffff64희귀|r, |cff00ff00세트|r, |cffc7b377고유|r, |cffffa800제작|r(도가니)입니다. "
        .. "장비마다 일반·특급·정예 세 가지 품질이 있고, 강한 몬스터도 낡은 일반 품질을 떨어뜨립니다. "
        .. "무기와 방어구는 쓸수록 |cffffd040내구도|r가 닳고, 다 닳으면 효과가 없어지니 대장장이에게 수리를 맡기세요(활·화살통·장신구는 닳지 않습니다). "
        .. "|cff9d9d9d무형|r 장비는 기본 피해·방어도가 50% 높지만 내구도가 절반이고 수리할 수 없습니다. 반지와 목걸이는 마법 이상만 있습니다. "
        .. "무거운 장비는 힘을, 단검과 활은 민첩을 요구하며, 모자라면 입을 수 없습니다(빨갛게 보입니다). "
        .. "|cff6969ff부적|r은 입지 않고 가방에 지니고만 있으면 효과가 있습니다. "
        .. "마법 이상은 감정되지 않은 채 떨어지고, 마을에 돌아오면 현자가 모두 감정해 줍니다. "
        .. "사냥터에서는 상인에게 산 |cffffd040감정 두루마리|r로 가방의 장비를 우클릭해 감정합니다. "
        .. "마을 귀환(T)은 |cffffd040차원문 두루마리|r를 하나 쓰고, 두루마리가 없으면 6초 동안 귀환 의식을 치릅니다.\n\n"
        .. "|cffffd060자동사냥|r\n"
        .. "전투, 줍기, 장비 교체, 잡템 판매, 물약 구매, 퀘스트, 막과 난이도 진행을 전부 알아서 합니다. "
        .. "직접 클릭하면 4초 동안 양보합니다. 세부 항목은 위쪽 메뉴의 스패너 버튼에서 고릅니다.",
        "Mouse wheel: zoom.  Drag a window edge: resize.  Drag the title bar: move.\n\n"
        .. "|cffffd060Progress|r\n"
        .. "Talk to the quest giver (!) in town, then use the Waygate to reach the wilds. There are five acts of eight areas "
        .. "and six quests each. Finishing the fifth act opens Veteran, then Torment.\n"
        .. "Each class has three skill trees. Higher skills need a level and earlier skills, and linked skills strengthen each other.\n\n"
        .. "|cffffd060Endless farming|r\n"
        .. "Finishing Torment opens the |cffc0a0ffAbyss|r. Its tiers never end: deeper means tougher monsters, higher item levels "
        .. "and better finds. Uniques and sets found there can be |cffc0a0ffAbyssal|r (+30% stats). Experience past level 99 "
        .. "becomes |cffc0a0ffAscension ranks|r.\n"
        .. "Each townsman has a trade: the |cffffd060merchant|r buys and sells gear, potions and scrolls and takes |cffffd060gambles|r, "
        .. "the |cffffd060smith|r repairs and |cffffd060enhances|r, and the |cffffd060captain|r hires and revives hirelings. The stash is shared by all heroes.\n"
        .. "The |cffffd060crucible|r (U) opens anywhere. Set |cffffd060inscription stones|r into sockets there, and put items and stones in to fuse, "
        .. "reforge, forge or salvage them. Filling a plain item's sockets in the right order makes an |cffffd060inscription|r; its book lists them all. "
        .. "|cffffd060Shrines|r in the wilds bless you for a while. "
        .. "A |cffffd060hireling|r from the captain fights at your side; it gains levels, wears gear of its own (O) and, if it falls, the captain brings it back. "
        .. "Gold and experience lost to a death stay with your |cffff9a70corpse|r: go back and click it to take them again.\n\n"
        .. "|cffffd060Items|r\n"
        .. "Rarities: |cff9d9d9dlow quality|r, normal, superior, |cff6969ffmagic|r, |cffffff64rare|r, |cff00ff00set|r, |cffc7b377unique|r and "
        .. "|cffffa800crafted|r (the crucible). Every kind of gear has a normal, exceptional and elite make, and strong monsters still drop old "
        .. "normal makes. Weapons and armor wear with use and do nothing once broken: have them |cffffd040repaired|r by the smith (bows, quivers "
        .. "and jewellery never wear). |cff9d9d9dEthereal|r gear has half again the base damage or armor but half the durability, and cannot be "
        .. "repaired. Heavy gear asks for might, daggers and bows for agility; without enough it cannot be worn (it shows red). "
        .. "|cff6969ffCharms|r are not worn: they work while carried in the bags. Rings and amulets are always "
        .. "magic or better. Magic and better gear drops unidentified; the sage identifies it all when you are back in town. "
        .. "In the field, right-click it in the bags with an |cffffd040identify scroll|r from the merchant. Recall (T) uses up a "
        .. "|cffffd040town portal scroll|r; without one the rite of return takes 6 seconds.\n\n"
        .. "|cffffd060Auto-play|r\n"
        .. "Fights, loots, swaps gear, sells junk, buys potions, runs quests and advances acts and difficulties by itself. "
        .. "Clicking yourself makes it yield for 4 seconds. Fine-tune it with the wrench button in the menu bar."))
end

---------------------------------------------------------------------------
-- Credits: who made what the game is built from (CREDITS.md has it in full)
---------------------------------------------------------------------------
local function buildCredits()
    local p = makePanel("credits", 560, 520, tr("제작진", "Credits"))
    slab(p, 10, 34, 540, 474)
    local t = UI.Font(p, 12, "OVERLAY", "")
    t:SetPoint("TOPLEFT", p, "TOPLEFT", 22, -46)
    t:SetWidth(516)
    t:SetJustifyH("LEFT")
    t:SetJustifyV("TOP")
    if t.SetSpacing then t:SetSpacing(4) end
    t:SetTextColor(0.85, 0.82, 0.75)
    local y = "|cffd8c090"
    t:SetText(tr(
        y .. "잿빛 심연|r - 직접 그린 그림 없이, 자유 라이선스 에셋으로 만든 게임입니다.\n\n"
        .. y .. "영웅과 야수|r  Sketchfab: Andy Woodhead, Wolf3D, Ferocious Industries, DJMaesen, Half Brain Animations, Ali_Sha, "
        .. "Arvin-Gao, anru97580, Roo, WildMesh 3D, kenchoo, jimmyho905 (모델) / manoeldarochadeoliveira, MooKorea, ASZ Studio, "
        .. "tranb95, Jazba (동작) - CC-BY 4.0\n"
        .. y .. "몬스터|r  Engvee (itch.io), Clint Bellanger, ryan.dansie, johndh, Wciow (OpenGameArt)\n"
        .. y .. "지형·소품·벽·인터페이스·시작 화면|r  Poly Haven (CC0), Sketchfab: Dari, Yag1z, Sereib, That's Cool Jack, 3dhdscan (CC-BY 4.0)\n"
        .. y .. "타일·메뉴 일부·음악|r  Flare (Clint Bellanger와 Flare 팀, CC-BY-SA 3.0)\n"
        .. y .. "아이콘|r  Lorc, xelu, Flare / " .. y .. "이펙트|r  System G6, Kenney (CC0)\n"
        .. y .. "효과음|r  HaelDB, NoirPhantom89, Chasersgaming, Little Robot Sound Factory, Kenney, Flare\n"
        .. y .. "글꼴|r  나눔명조 (NAVER, SIL OFL 1.1)\n\n"
        .. "전체 목록과 라이선스는 애드온 폴더의 CREDITS.md에 있습니다.",
        y .. "Ashen Abyss|r - built from freely licensed assets, nothing drawn for it.\n\n"
        .. y .. "Heroes and beasts|r  Sketchfab: Andy Woodhead, Wolf3D, Ferocious Industries, DJMaesen, Half Brain Animations, Ali_Sha, "
        .. "Arvin-Gao, anru97580, Roo, WildMesh 3D, kenchoo, jimmyho905 (models) / manoeldarochadeoliveira, MooKorea, ASZ Studio, "
        .. "tranb95, Jazba (motion) - CC-BY 4.0\n"
        .. y .. "Monsters|r  Engvee (itch.io), Clint Bellanger, ryan.dansie, johndh, Wciow (OpenGameArt)\n"
        .. y .. "Ground, props, walls, interface, title|r  Poly Haven (CC0), Sketchfab: Dari, Yag1z, Sereib, That's Cool Jack, 3dhdscan (CC-BY 4.0)\n"
        .. y .. "Tiles, some menus, music|r  Flare (Clint Bellanger and the Flare team, CC-BY-SA 3.0)\n"
        .. y .. "Icons|r  Lorc, xelu, Flare / " .. y .. "Effects|r  System G6, Kenney (CC0)\n"
        .. y .. "Sounds|r  HaelDB, NoirPhantom89, Chasersgaming, Little Robot Sound Factory, Kenney, Flare\n"
        .. y .. "Font|r  Nanum Myeongjo (NAVER, SIL OFL 1.1)\n\n"
        .. "The full list with licences is in CREDITS.md in the addon's folder."))
end

---------------------------------------------------------------------------
-- Title screen: a fortress gate at night with its fires burning, the burning title above, and the
-- menu in a column of stone slabs; ash drifts down over all of it.
---------------------------------------------------------------------------
local function menuButton(parent, w, h, text, onClick)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(w, h)
    b.art = b:CreateTexture(nil, "BACKGROUND")
    b.art:SetAllPoints(b)
    b.art:SetTexCoord(0, 448 / 512, 0, 56 / 64)
    local function skin(key) b.art:SetTexture(ns.ART.File(key)) end
    skin("ui_menu")
    b.label = UI.TitleFont(b, max(12, floor(h * 0.4)))
    b.label:SetPoint("CENTER", b, "CENTER", 0, 0)
    b.label:SetText(text)
    b.label:SetTextColor(0.86, 0.84, 0.78)
    b:RegisterForClicks("LeftButtonUp")
    b:SetScript("OnClick", function(self)
        if self.off then ns.Sound.Play("deny"); return end
        ns.Sound.Play("click")
        onClick(self)
    end)
    b:SetScript("OnEnter", function(self) if not self.off then skin("ui_menu_hi") end end)
    b:SetScript("OnLeave", function(self) skin(self.off and "ui_menu_off" or "ui_menu") end)
    b:SetScript("OnMouseDown", function(self) if not self.off then skin("ui_menu_down") end end)
    b:SetScript("OnMouseUp", function(self) if not self.off then skin("ui_menu_hi") end end)
    function b:SetOff(off)
        self.off = off
        skin(off and "ui_menu_off" or "ui_menu")
        if off then self.label:SetTextColor(0.45, 0.44, 0.42) else self.label:SetTextColor(0.86, 0.84, 0.78) end
    end
    return b
end

local function buildTitle()
    local TT = ns.TITLE
    if not TT then return end
    -- A child of the window, not of the view (which clips what it holds to itself).
    local t = CreateFrame("Frame", nil, UI.frame)
    UI.title = t
    -- From under the title bar to the bottom of the window (over where the bar of orbs sits).
    t:SetPoint("TOPLEFT", UI.viewport, "TOPLEFT", 0, 0)
    t:SetPoint("BOTTOMRIGHT", UI.frame, "BOTTOMRIGHT", -9, 9)
    t:SetFrameLevel(UI.overlay:GetFrameLevel() + 6)       -- above the world, under the panels
    t:EnableMouse(true)
    t.bg = t:CreateTexture(nil, "BACKGROUND")
    t.bg:SetTexture(ns.ART.File(TT.bg))
    t.bg:SetAllPoints(t)
    t.logo = t:CreateTexture(nil, "ARTWORK")
    t.logo:SetTexture(ns.ART.File(TT.logo))
    t.logo:SetTexCoord(0, 1, 0, TT.logoH / TT.logoTexH)
    -- Flames: on the fires at the gate, the torches on the wall, and licking up behind the letters.
    local FX = ns.ART.fx.flame
    t.flames = {}
    local function flame(kind, i, layer)
        local f = t:CreateTexture(nil, layer or "BORDER")
        f:SetTexture(ns.ART.File(FX.file))
        f:SetBlendMode("ADD")
        f.what, f.i, f.phase = kind, i, #t.flames * 5
        t.flames[#t.flames + 1] = f
        return f
    end
    for i = 1, #TT.fires do flame("fire", i) end
    for i = 1, #TT.torches do flame("torch", i) end
    for i = 1, 9 do flame("logo", i, "BORDER") end
    -- Ash drifting down.
    t.ash = {}
    for i = 1, 70 do
        local a = t:CreateTexture(nil, "OVERLAY")
        a:SetTexture(ns.ART.File("p_glow"))
        a:SetBlendMode("ADD")
        a.seed = i * 7.31
        t.ash[i] = a
    end
    t.version = UI.Font(t, 11, "OVERLAY", "")
    t.version:SetPoint("BOTTOMLEFT", t, "BOTTOMLEFT", 14, 10)
    t.version:SetTextColor(0.6, 0.58, 0.55)
    t.version:SetText("v " .. ns.VERSION)
    local db = function() return AshenAbyssDB end
    t.buttons = {
        menuButton(t, 300, 40, tr("이어하기", "Continue"), function()
            local d = db()
            if d.current and d.chars[d.current] then UI:HideTitle(); UI:StartChar(d.current) end
        end),
        menuButton(t, 300, 40, tr("영웅 선택", "Choose a Hero"), function() UI:ShowPanel("start") end),
        menuButton(t, 146, 30, tr("도움말", "Help"), function() UI:ShowPanel("help") end),
        menuButton(t, 146, 30, tr("제작진", "Credits"), function() UI:ShowPanel("credits") end),
        menuButton(t, 300, 40, tr("창 닫기", "Close Window"), function() UI.frame:Hide() end),
    }
    t.clock = 0
    function t:Layout()
        local w, h = self:GetWidth(), self:GetHeight()
        if not w or w < 10 then return end
        -- The backdrop covers the view, cropped to keep its shape.
        local s = max(w / TT.bgW, h / TT.bgH)
        local uw, vh = w / (TT.bgW * s), h / (TT.bgH * s)
        local u0, v0 = (1 - uw) / 2, (1 - vh) * 0.55
        self.bg:SetTexCoord(u0, u0 + uw, v0, v0 + vh)
        self.map = function(px, py) return (px - u0) / uw * w, (py - v0) / vh * h end
        local lw = min(w * 0.62, 620)
        local lh = lw * TT.logoH / TT.logoW
        self.logo:SetSize(lw, lh)
        self.logo:ClearAllPoints()
        self.logo:SetPoint("TOP", self, "TOP", 0, -h * 0.05)
        self.logoW, self.logoH, self.logoTop = lw, lh, h * 0.05
        -- The menu: two great slabs, two small ones side by side, then the way out.
        local bw = min(300, w * 0.34)
        local B = self.buttons
        local top = h * 0.48
        B[1]:SetSize(bw, 40); B[2]:SetSize(bw, 40); B[5]:SetSize(bw, 40)
        B[3]:SetSize(bw / 2 - 4, 30); B[4]:SetSize(bw / 2 - 4, 30)
        B[1]:ClearAllPoints(); B[1]:SetPoint("TOP", self, "TOP", 0, -top)
        B[2]:ClearAllPoints(); B[2]:SetPoint("TOP", B[1], "BOTTOM", 0, -8)
        B[3]:ClearAllPoints(); B[3]:SetPoint("TOPLEFT", B[2], "BOTTOMLEFT", 0, -h * 0.12)
        B[4]:ClearAllPoints(); B[4]:SetPoint("TOPRIGHT", B[2], "BOTTOMRIGHT", 0, -h * 0.12)
        B[5]:ClearAllPoints(); B[5]:SetPoint("TOP", B[3], "BOTTOM", bw / 4 + 2, -8)
        self.w, self.h = w, h
    end
    function t:Animate(dt)
        self.clock = self.clock + dt
        if not self.map then self:Layout() end
        if not self.map then return end
        local w, h = self.w, self.h
        local frame = floor(self.clock * 14)
        for _, f in ipairs(self.flames) do
            local k = (frame + f.phase) % FX.frames
            local col, row = k % FX.cols, floor(k / FX.cols)
            f:SetTexCoord(col / FX.cols, (col + 1) / FX.cols, row / FX.rows, (row + 1) / FX.rows)
            local x, y, size, a
            if f.what == "fire" then
                x, y = self.map(TT.fires[f.i][1], TT.fires[f.i][2])
                size, a = h * 0.16, 0.95
                y = y - size * 0.32
            elseif f.what == "torch" then
                x, y = self.map(TT.torches[f.i][1], TT.torches[f.i][2])
                size, a = h * 0.07, 0.85
                y = y - size * 0.3
            else
                -- Tongues of fire licking up from the tops of the letters.
                x = w / 2 + (f.i - 5) * self.logoW * 0.085
                y = self.logoTop + self.logoH * (0.12 + 0.05 * ((f.i * 3) % 2))
                size, a = self.logoH * 0.42, 0.42 + 0.12 * math.sin(self.clock * 3 + f.i)
                y = y - size * 0.3
            end
            f:SetSize(size, size)
            f:ClearAllPoints()
            f:SetPoint("CENTER", self, "TOPLEFT", x, -y)
            f:SetVertexColor(1, 0.62, 0.32, a)
        end
        for _, ash in ipairs(self.ash) do
            local sd = ash.seed
            local fall = (self.clock * (14 + (sd % 9)) + sd * 53) % (h + 40) - 20
            local x = (sd * 97.3) % w + math.sin(self.clock * 0.7 + sd) * 18
            local s = 2 + (sd % 3)
            ash:SetSize(s, s)
            ash:ClearAllPoints()
            ash:SetPoint("CENTER", self, "TOPLEFT", x, -fall)
            ash:SetVertexColor(0.75, 0.72, 0.7, 0.35 + 0.2 * ((sd * 3) % 1))
        end
    end
    t:SetScript("OnUpdate", function(self, dt) self:Animate(dt) end)
    t:SetScript("OnSizeChanged", function(self) self:Layout() end)
    t:Hide()
end

function UI:ShowTitle()
    local t = self.title
    if not t then return end
    local d = AshenAbyssDB
    t.buttons[1]:SetOff(not (d.current and d.chars[d.current]))
    if self.hud then self.hud:Hide() end
    t:Show()
    t:Layout()
    ns.Sound.Music("title")
end

function UI:HideTitle()
    local t = self.title
    if t then t:Hide() end
    if self.hud then self.hud:Show() end
end

function UI:CreatePanels()
    buildChar(); buildInv(); buildMerc(); buildSkills(); buildQuests(); buildTalk(); buildStory(); buildVendor(); buildSmith(); buildCaptain(); buildForge(); buildVault()
    buildWaygate(); buildAuto(); buildStart(); buildHelp(); buildCredits(); buildTitle()
    G.onStory = function(title, pages) UI:ShowStory(title, pages) end
    G.onService = function(kind, o)
        -- The townsfolk greet whoever comes to them with a line of small talk.
        if o and ns.TOWNSFOLK[kind] and kind ~= "npc_quest" then UI:Say(o) end
        if kind == "npc_quest" then
            UI:ShowPanel("talk")
        elseif kind == "npc_vendor" then
            UI:ShowPanel("vendor")
            UI:ShowPanel("inv")
        elseif kind == "npc_smith" then
            UI:ShowPanel("smith")
            UI:ShowPanel("inv")
        elseif kind == "npc_captain" then
            UI:ShowPanel("captain")
        elseif kind == "waygate" then
            UI:ShowPanel("waygate")
        elseif kind == "stash" then
            UI:ShowPanel("vault")
            UI:ShowPanel("inv")
        end
    end
end
