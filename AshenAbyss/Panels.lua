-- Ashen Abyss: panels (character, bags, skills, quests, vendor, waygate, auto-play, start, help).
local ADDON, ns = ...
local G, Bot, Items, T, UI = ns.Game, ns.Bot, ns.Items, ns.T, ns.UI
local floor, min, max = math.floor, math.min, math.max
local SKILLS, CLASSES = ns.SKILLS, ns.CLASSES
local ICONS = "Interface\\Icons\\"
local tr = ns.tr

local LEFT = { char = true, skills = true, quests = true, vendor = true, waygate = true }
local RIGHT = { inv = true, auto = true }
local SERVICE = { quests = "npc_quest", vendor = "npc_vendor", waygate = "waygate" }

---------------------------------------------------------------------------
-- Panel framework
---------------------------------------------------------------------------
local function makePanel(name, w, h, title)
    local p = CreateFrame("Frame", nil, UI.viewport)
    p:SetSize(w, h)
    p:SetFrameLevel(UI.overlay:GetFrameLevel() + 10)
    p:EnableMouse(true)
    p.skin = UI.NineSlice(p, "ui_panel", 16, "BACKGROUND")
    p.skin.mid:SetVertexColor(0.36, 0.36, 0.36, 1)
    p.title = UI.Font(p, 14)
    p.title:SetPoint("TOPLEFT", p, "TOPLEFT", 12, -10)
    p.title:SetText(title)
    p.title:SetTextColor(1, 0.82, 0.4)
    local close = UI.Button(p, 30, 20, "X", function() UI:HidePanel(name) end)
    close:SetPoint("TOPRIGHT", p, "TOPRIGHT", -6, -6)
    p.panelName, p.baseW, p.baseH = name, w, h
    p:Hide()
    UI.panels[name] = p
    return p
end

function UI:LayoutPanels()
    if not self.vh then return end
    for name, p in pairs(self.panels) do
        local scale = min(1, (self.vh - 16) / p.baseH, (self.vw - 16) / p.baseW)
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
    if name ~= "start" and not G.char then return end
    for other, op in pairs(self.panels) do
        if other ~= name and op:IsShown() then
            if (LEFT[name] and LEFT[other]) or (RIGHT[name] and RIGHT[other])
                or (not LEFT[name] and not RIGHT[name]) or (not LEFT[other] and not RIGHT[other]) then
                op:Hide()
            end
        end
    end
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
local function itemCell(parent, size)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(size, size)
    b.bg = UI.SlotBg(b)
    b.icon = UI.Icon(b, size - 8, "ARTWORK")
    b.icon:SetPoint("CENTER", b, "CENTER", 0, 0)
    b.edges = UI.Border(b, 0.3, 0.3, 0.3, 1)
    b.mark = UI.Font(b, 12)
    b.mark:SetPoint("TOPRIGHT", b, "TOPRIGHT", -1, -1)
    b.subText = UI.Font(b, 9)
    b.subText:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 2, 2)
    b.subText:SetTextColor(0.8, 0.8, 0.8)
    b.hl = UI.Solid(b, "HIGHLIGHT", 1, 1, 1, 0.18)
    b.hl:SetAllPoints()
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    function b:SetItem(item, mark, placeholder)
        self.item = item
        local r, g, bl = 0.3, 0.3, 0.3
        if item then
            self.icon:SetTexture(ICONS .. ns.BASES[item.base].icon)
            self.icon:SetVertexColor(1, 1, 1)
            self.icon:Show()
            local c = ns.RARITY[item.rarity].color
            if item.rarity ~= 1 then r, g, bl = c[1], c[2], c[3] end
            self.subText:SetText("")
        else
            self.icon:Hide()
            self.subText:SetText(placeholder or "")
        end
        for _, e in ipairs(self.edges) do e:SetVertexColor(r, g, bl, 1) end
        self.mark:SetText(mark or "")
    end
    return b
end

local function itemTip(owner, item, hints, compare)
    local lines = Items.Tooltip(item, G.char.class)
    if compare then
        local slot = Items.SlotOf(item)
        local eq = G.char.equip[(slot == "ring") and "ring1" or slot]
        if eq and eq ~= item then
            lines[#lines + 1] = { " " }
            lines[#lines + 1] = { tr("-- 현재 착용 --", "-- Equipped --"), 0.6, 0.6, 0.6 }
            for _, l in ipairs(Items.Tooltip(eq, G.char.class)) do lines[#lines + 1] = l end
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
end

local function checkBox(parent, label, get, set, tip)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(260, 20)
    b.box = b:CreateTexture(nil, "BACKGROUND")
    b.box:SetTexture(UI.File("ui_check_off"))
    b.box:SetSize(18, 18)
    b.box:SetPoint("LEFT", b, "LEFT", 0, 0)
    b.tick = b:CreateTexture(nil, "ARTWORK")
    b.tick:SetTexture(UI.File("ui_check_on"))
    b.tick:SetSize(20, 20)
    b.tick:SetPoint("CENTER", b.box, "CENTER", 1, 1)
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
local function buildChar()
    local p = makePanel("char", 300, 450, tr("캐릭터", "Character"))
    p.head = UI.Font(p, 13)
    p.head:SetPoint("TOPLEFT", p, "TOPLEFT", 14, -36)
    p.head:SetJustifyH("LEFT")
    p.rows = {}
    for i, key in ipairs(ns.STAT_KEYS) do
        local y = -76 - (i - 1) * 24
        local name = UI.Font(p, 12)
        name:SetPoint("TOPLEFT", p, "TOPLEFT", 14, y)
        name:SetText(T(ns.STAT_NAMES[key]))
        name:SetTextColor(0.9, 0.85, 0.7)
        local val = UI.Font(p, 12)
        val:SetPoint("TOPLEFT", p, "TOPLEFT", 100, y)
        local plus = UI.Button(p, 22, 20, "+", function()
            G:AddStat(key, (IsShiftKeyDown and IsShiftKeyDown()) and 5 or 1)
            p:Refresh()
        end, tr("능력치 올리기 (Shift: 5점)", "Raise attribute (Shift: 5 points)"))
        plus:SetPoint("TOPLEFT", p, "TOPLEFT", 160, y + 4)
        p.rows[key] = { val = val, plus = plus }
    end
    p.pts = UI.Font(p, 12)
    p.pts:SetPoint("TOPLEFT", p, "TOPLEFT", 14, -174)
    p.pts:SetTextColor(0.4, 1, 0.4)
    p.detail = UI.Font(p, 11, "OVERLAY", "")
    p.detail:SetPoint("TOPLEFT", p, "TOPLEFT", 14, -198)
    p.detail:SetJustifyH("LEFT")
    p.detail:SetWidth(272)
    if p.detail.SetSpacing then p.detail:SetSpacing(3) end
    local sw = UI.Button(p, 130, 24, tr("캐릭터 선택", "Switch hero"), function()
        Bot:SetEnabled(false)
        UI:UpdateBotButton()
        UI:ShowPanel("start")
    end)
    sw:SetPoint("BOTTOMLEFT", p, "BOTTOMLEFT", 12, 10)

    function p:Refresh()
        local char, st = G.char, G.player.st
        local cls = CLASSES[char.class]
        self.head:SetText(char.name .. "  -  " .. T(cls.name) .. "\n" .. tr("레벨 ", "Level ") .. char.level
            .. "   " .. tr("경험치 ", "XP ") .. ns.comma(char.xp) .. " / " .. ns.comma(ns.XpForLevel(char.level)))
        for _, key in ipairs(ns.STAT_KEYS) do
            local row = self.rows[key]
            local bonus = st[key] - char.stats[key]
            row.val:SetText(char.stats[key] .. ((bonus > 0) and (" |cff40ff40+" .. bonus .. "|r") or ""))
            if char.statPts > 0 then row.plus:Show() else row.plus:Hide() end
        end
        self.pts:SetText((char.statPts > 0) and (tr("남은 능력치 점수: ", "Attribute points left: ") .. char.statPts) or "")
        local dr = floor(G:ArmorReduction(st.armor, char.level) * 100 + 0.5)
        local speed = st.weaponSpeed / (1 + st.haste / 100)
        local L = {
            tr("피해", "Damage") .. ": " .. floor(st.dmgMin * (1 + st.dmgPct / 100)) .. " - " .. floor(st.dmgMax * (1 + st.dmgPct / 100)),
            tr("공격 주기", "Attack time") .. ": " .. string.format("%.2f", speed) .. tr("초", "s"),
            tr("치명타", "Critical") .. ": " .. string.format("%.1f%%", st.crit),
            tr("명중", "Accuracy") .. ": " .. floor(st.acc) .. "   " .. tr("회피", "Evasion") .. ": " .. floor(st.eva),
            tr("방어도", "Armor") .. ": " .. st.armor .. "  (" .. tr("물리 피해 -", "physical -") .. dr .. "%)",
            tr("방어 확률", "Block") .. ": " .. floor(st.block) .. "%",
            tr("저항", "Resist") .. ": |cffff9030" .. floor(st.res.fire) .. "|r / |cff70c8ff" .. floor(st.res.cold)
                .. "|r / |cffffee60" .. floor(st.res.light) .. "|r / |cff70f050" .. floor(st.res.poison) .. "|r",
            tr("생명력 재생", "Life regen") .. ": " .. string.format("%.1f", st.lifeRegen) .. "   "
                .. tr("마나 재생", "Mana regen") .. ": " .. string.format("%.1f", st.manaRegen),
            tr("이동 속도", "Move speed") .. ": " .. floor(st.moveSpeed / 5 * 100 + 0.5) .. "%",
            tr("마법 발견", "Magic find") .. ": " .. floor(st.mf) .. "%   " .. tr("금화 획득", "Gold find") .. ": " .. floor(st.gf) .. "%",
            tr("처치", "Kills") .. ": " .. ns.comma(char.kills) .. "   " .. tr("사망", "Deaths") .. ": " .. char.deaths,
        }
        self.detail:SetText(table.concat(L, "\n"))
    end
end

---------------------------------------------------------------------------
-- Bags and equipment
---------------------------------------------------------------------------
local function buildInv()
    local p = makePanel("inv", 336, 478, tr("가방과 장비", "Bags and Gear"))
    p.equip = {}
    for i, slot in ipairs(ns.EQUIP_SLOTS) do
        local c = itemCell(p, 56)
        c:SetPoint("TOPLEFT", p, "TOPLEFT", 14 + ((i - 1) % 5) * 62, -38 - floor((i - 1) / 5) * 62)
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
    p.cells = {}
    for i = 1, ns.INV_SIZE do
        local c = itemCell(p, 36)
        c:SetPoint("TOPLEFT", p, "TOPLEFT", 14 + ((i - 1) % 8) * 39, -174 - floor((i - 1) / 8) * 39)
        c.index = i
        c:SetScript("OnClick", function(self, button)
            if not self.item then return end
            if IsShiftKeyDown and IsShiftKeyDown() then
                G:DropItem(self.index)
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
                if UI.panels.vendor:IsShown() then hints[#hints + 1] = tr("우클릭: 판매", "Right-click: sell") end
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
        local cur = G:CurrentPower()
        for i = 1, ns.INV_SIZE do
            local item = char.inv[i]
            local mark
            if item and Items.Usable(item, char.class) and G:PowerWith(item) > cur * 1.02 then
                mark = "|cff40ff40+|r"
            end
            self.cells[i]:SetItem(item, mark)
        end
        self.gold:SetText(ns.comma(char.gold) .. tr(" 금화", " gold"))
        self.count:SetText(#char.inv .. " / " .. ns.INV_SIZE)
    end
end

---------------------------------------------------------------------------
-- Skills
---------------------------------------------------------------------------
local function buildSkills()
    local p = makePanel("skills", 340, 440, tr("기술", "Skills"))
    p.rows = {}
    for i = 1, 6 do
        local row = CreateFrame("Frame", nil, p)
        row:SetSize(316, 56)
        row:SetPoint("TOPLEFT", p, "TOPLEFT", 12, -38 - (i - 1) * 60)
        row.bg = UI.Solid(row, "BACKGROUND", 1, 1, 1, 0.04)
        row.bg:SetAllPoints()
        row.icon = UI.Icon(row, 44, "ARTWORK")
        row.icon:SetPoint("LEFT", row, "LEFT", 6, 0)
        row.nameText = UI.Font(row, 13)
        row.nameText:SetPoint("TOPLEFT", row, "TOPLEFT", 60, -8)
        row.info = UI.Font(row, 11, "OVERLAY", "")
        row.info:SetPoint("TOPLEFT", row, "TOPLEFT", 60, -28)
        row.info:SetTextColor(0.8, 0.8, 0.8)
        row.plus = UI.Button(row, 30, 30, "+", function()
            if row.id then G:AddSkill(row.id); p:Refresh() end
        end, tr("기술 점수 사용", "Spend a skill point"))
        row.plus:SetPoint("RIGHT", row, "RIGHT", -8, 0)
        row:EnableMouse(true)
        row:SetScript("OnEnter", function(self)
            if self.id then UI.ShowTip(self, UI.SkillTip(self.id)) end
        end)
        row:SetScript("OnLeave", UI.HideTip)
        p.rows[i] = row
    end
    p.pts = UI.Font(p, 12)
    p.pts:SetPoint("BOTTOMLEFT", p, "BOTTOMLEFT", 14, 30)
    p.pts:SetTextColor(0.4, 1, 0.4)
    p.hint = UI.Font(p, 10, "OVERLAY", "")
    p.hint:SetPoint("BOTTOMLEFT", p, "BOTTOMLEFT", 14, 12)
    p.hint:SetTextColor(0.65, 0.65, 0.65)
    p.hint:SetText(tr("하단 기술 칸을 우클릭하면 사용할 기술을 바꿀 수 있습니다.", "Right-click a skill slot on the bar to change it."))

    function p:Refresh()
        local char = G.char
        local cls = CLASSES[char.class]
        for i, id in ipairs(cls.skills) do
            local row, s = self.rows[i], SKILLS[id]
            row.id = id
            row.icon:SetTexture(ICONS .. s.icon)
            local rank = char.skills[id] or 0
            local locked = char.level < s.req
            row.icon:SetVertexColor(locked and 0.3 or 1, locked and 0.3 or 1, locked and 0.3 or 1)
            row.nameText:SetText(T(s.name) .. ((s.kind == "passive") and tr("  (지속)", "  (passive)") or ""))
            row.nameText:SetTextColor(rank > 0 and 1 or 0.6, rank > 0 and 0.85 or 0.6, rank > 0 and 0.4 or 0.6)
            if locked then
                row.info:SetText(tr("필요 레벨 ", "Requires level ") .. s.req)
            else
                local plus = (rank > 0) and G.player.st.plusSkills or 0
                row.info:SetText(tr("단계 ", "Rank ") .. rank .. ((plus > 0) and (" |cff40ff40+" .. plus .. "|r") or "") .. " / " .. s.maxRank)
            end
            if G:CanLearn(id) then row.plus:Show() else row.plus:Hide() end
        end
        self.pts:SetText(tr("남은 기술 점수: ", "Skill points left: ") .. char.skillPts)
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
        pk:SetFrameLevel(self.overlay:GetFrameLevel() + 20)
        pk:EnableMouse(true)
        pk.skin = UI.NineSlice(pk, "ui_panel", 10, "BACKGROUND")
        pk.skin.mid:SetVertexColor(0.3, 0.3, 0.3, 1)
        pk.btns = {}
        for i = 1, 8 do
            local b = CreateFrame("Button", nil, pk)
            b:SetSize(40, 40)
            b:SetPoint("LEFT", pk, "LEFT", 6 + (i - 1) * 44, 0)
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
            b.icon:SetTexture(ICONS .. SKILLS[id].icon)
            b:Show()
        else
            b:Hide()
        end
    end
    pk:SetSize(12 + #ids * 44 - 4, 52)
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
    local mul = ({ 1, 8, 30 })[G.char.diff]
    if rw.gold then parts[#parts + 1] = ns.comma(rw.gold * mul) .. tr(" 금화", " gold") end
    if rw.skill then parts[#parts + 1] = tr("기술 점수 +", "Skill point +") .. rw.skill end
    if rw.stat then parts[#parts + 1] = tr("능력치 점수 +", "Attribute points +") .. rw.stat end
    if rw.item then parts[#parts + 1] = T(ns.RARITY[rw.item].name) .. tr(" 등급 장비", " item") end
    return table.concat(parts, ", ")
end

local function buildQuests()
    local p = makePanel("quests", 350, 452, tr("퀘스트", "Quests"))
    p.actIndex = 1
    p.actName = UI.Font(p, 13)
    p.actName:SetPoint("TOP", p, "TOP", 0, -38)
    local prev = UI.Button(p, 24, 22, "<", function() p.actIndex = max(1, p.actIndex - 1); p.manual = true; p:Refresh() end)
    prev:SetPoint("TOPLEFT", p, "TOPLEFT", 12, -34)
    local nxt = UI.Button(p, 24, 22, ">", function() p.actIndex = min(#ns.ACTS, p.actIndex + 1); p.manual = true; p:Refresh() end)
    nxt:SetPoint("TOPRIGHT", p, "TOPRIGHT", -12, -34)
    p.blocks = {}
    for i = 1, 4 do
        local b = CreateFrame("Frame", nil, p)
        b:SetSize(326, 90)
        b:SetPoint("TOPLEFT", p, "TOPLEFT", 12, -64 - (i - 1) * 94)
        b.bg = UI.Solid(b, "BACKGROUND", 1, 1, 1, 0.04)
        b.bg:SetAllPoints()
        b.nameText = UI.Font(b, 13)
        b.nameText:SetPoint("TOPLEFT", b, "TOPLEFT", 8, -6)
        b.state = UI.Font(b, 11)
        b.state:SetPoint("TOPRIGHT", b, "TOPRIGHT", -8, -7)
        b.desc = UI.Font(b, 11, "OVERLAY", "")
        b.desc:SetPoint("TOPLEFT", b, "TOPLEFT", 8, -26)
        b.desc:SetWidth(310)
        b.desc:SetJustifyH("LEFT")
        b.desc:SetTextColor(0.85, 0.85, 0.85)
        b.reward = UI.Font(b, 10, "OVERLAY", "")
        b.reward:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 8, 8)
        b.reward:SetTextColor(0.6, 0.85, 1)
        b.btn = UI.Button(b, 84, 22, "", function()
            if not b.q then return end
            if G:QuestState(b.q.id) == 2 then G:QuestTurnIn(b.q.id) else G:QuestAccept(b.q.id) end
            p:Refresh()
        end)
        b.btn:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -6, 6)
        p.blocks[i] = b
    end
    p:SetScript("OnShow", function(self) self.manual = false end)

    function p:Refresh()
        local zone = G.zone
        if not self.manual then self.actIndex = zone.act or 1 end
        local act = ns.ACTS[self.actIndex]
        self.actName:SetText(T(act.name))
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
-- Vendor
---------------------------------------------------------------------------
local function buildVendor()
    local p = makePanel("vendor", 350, 330, tr("상인", "Merchant"))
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
    p.sellAll:SetPoint("TOPLEFT", p, "TOPLEFT", 14, -212)
    p.hint = UI.Font(p, 10, "OVERLAY", "")
    p.hint:SetPoint("TOPLEFT", p, "TOPLEFT", 14, -252)
    p.hint:SetWidth(322)
    p.hint:SetJustifyH("LEFT")
    p.hint:SetTextColor(0.65, 0.65, 0.65)
    p.hint:SetText(tr("가방의 아이템을 우클릭하면 하나씩 팔 수 있습니다. 상인의 물건은 마을에 올 때마다 바뀝니다.",
        "Right-click an item in your bags to sell it. The stock changes every time you come to town."))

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
        self.sellAll.label:SetText(tr("잡템 모두 판매 (", "Sell all junk (") .. T(ns.RARITY[Bot.opts.sellMax].name) .. tr(" 이하)", " and below)"))
    end
end

---------------------------------------------------------------------------
-- Waygate
---------------------------------------------------------------------------
local function buildWaygate()
    local p = makePanel("waygate", 350, 470, tr("차원문", "Waygate"))
    p.diff = {}
    for d = 1, 3 do
        local b = UI.Button(p, 104, 24, T(ns.DIFFICULTIES[d].name), function()
            if G:SetDifficulty(d) then UI:HidePanel("waygate") end
        end)
        b:SetPoint("TOPLEFT", p, "TOPLEFT", 14 + (d - 1) * 110, -38)
        p.diff[d] = b
    end
    p.acts = {}
    for a, act in ipairs(ns.ACTS) do
        local y = -74 - (a - 1) * 96
        local blk = {}
        blk.name = UI.Font(p, 12)
        blk.name:SetPoint("TOPLEFT", p, "TOPLEFT", 14, y)
        blk.name:SetText(T(act.name))
        blk.town = UI.Button(p, 110, 20, T(act.town.name), function()
            if G:WaygateTravel(a) then UI:HidePanel("waygate") end
        end)
        blk.town:SetPoint("TOPRIGHT", p, "TOPRIGHT", -14, y + 4)
        blk.zones = {}
        for z, zone in ipairs(act.zones) do
            local b = UI.Button(p, 158, 24, "", function()
                if G:WaygateTravel(zone.id) then UI:HidePanel("waygate") end
            end)
            b:SetPoint("TOPLEFT", p, "TOPLEFT", 14 + ((z - 1) % 2) * 164, y - 22 - floor((z - 1) / 2) * 28)
            blk.zones[z] = b
        end
        p.acts[a] = blk
    end

    function p:Refresh()
        local char = G.char
        for d = 1, 3 do
            local b = self.diff[d]
            UI.SetDisabled(b, d > char.maxDiff)
            if d == char.diff then UI.TintButton(b, 1, 0.8, 0.45) else UI.TintButton(b, 1, 1, 1) end
        end
        for a, act in ipairs(ns.ACTS) do
            local blk = self.acts[a]
            local open = a <= char.maxAct[char.diff]
            blk.name:SetTextColor(open and 1 or 0.4, open and 0.85 or 0.4, open and 0.5 or 0.4)
            UI.SetDisabled(blk.town, not open)
            for z, zone in ipairs(act.zones) do
                local b = blk.zones[z]
                local known = char.ways[char.diff][zone.id]
                b.label:SetText(known and (T(zone.name) .. "  " .. ns.ZoneLevel(zone, char.diff)) or "???")
                UI.SetDisabled(b, not known)
            end
        end
    end
end

---------------------------------------------------------------------------
-- Auto-play settings
---------------------------------------------------------------------------
local function buildAuto()
    local p = makePanel("auto", 300, 478, tr("자동사냥 설정", "Auto-play"))
    local o = function() return Bot.opts end
    local y = -38
    p.checks = {}
    local function addCheck(key, label, tip)
        local c = checkBox(p, label, function() return o()[key] end, function(v) o()[key] = v end, tip)
        c:SetPoint("TOPLEFT", p, "TOPLEFT", 14, y)
        y = y - 23
        p.checks[#p.checks + 1] = c
    end
    addCheck("fight", tr("자동 전투", "Fight monsters"))
    addCheck("loot", tr("자동 줍기", "Pick up loot"))
    addCheck("potion", tr("물약 자동 사용 및 구매", "Use and buy potions"))
    addCheck("equip", tr("더 좋은 장비 자동 착용", "Equip upgrades"))
    addCheck("points", tr("능력치/기술 점수 자동 분배", "Spend attribute and skill points"))
    addCheck("sell", tr("잡템 자동 판매 (가방이 차면 귀환)", "Sell junk (recalls when bags fill)"))
    addCheck("quest", tr("퀘스트 자동 수락/진행/완료", "Run quests automatically"))
    addCheck("progress", tr("다음 액트/난이도 자동 진행", "Advance acts and difficulties"),
        tr("끄면 지금 액트에서 파밍만 반복합니다.", "When off the bot only farms the current act."))
    local bg = checkBox(p, tr("창을 닫아도 계속 사냥", "Keep playing while closed"),
        function() return AshenAbyssDB.background ~= false end, function(v) AshenAbyssDB.background = v end)
    bg:SetPoint("TOPLEFT", p, "TOPLEFT", 14, y); y = y - 23
    p.checks[#p.checks + 1] = bg
    local kb = checkBox(p, tr("창 위에서 키보드 단축키 사용", "Keyboard shortcuts over the window"),
        function() return AshenAbyssDB.keys ~= false end, function(v) AshenAbyssDB.keys = v end)
    kb:SetPoint("TOPLEFT", p, "TOPLEFT", 14, y); y = y - 30
    p.checks[#p.checks + 1] = kb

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
    addCycle(tr("판매 등급", "Sell tier"), { 1, 2, 3, 4, 5 }, function() return o().sellMax end,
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
local function buildStart()
    local p = makePanel("start", 620, 430, tr("잿빛 심연", "Ashen Abyss"))
    p.subtitle = UI.Font(p, 12, "OVERLAY", "")
    p.subtitle:SetPoint("TOPLEFT", p, "TOPLEFT", 14, -36)
    p.subtitle:SetTextColor(0.8, 0.75, 0.65)
    p.subtitle:SetText(tr("태양이 꺼진 세계. 등불지기가 되어 네 개의 땅을 지나 일식의 군주를 쓰러뜨리세요.",
        "The sun has gone out. Carry the lantern across four lands and bring down the Lord of the Eclipse."))
    p.slots = {}
    for i = 1, 4 do
        local row = CreateFrame("Frame", nil, p)
        row:SetSize(592, 34)
        row:SetPoint("TOPLEFT", p, "TOPLEFT", 14, -62 - (i - 1) * 38)
        row.bg = UI.Solid(row, "BACKGROUND", 1, 1, 1, 0.05)
        row.bg:SetAllPoints()
        row.text = UI.Font(row, 13)
        row.text:SetPoint("LEFT", row, "LEFT", 10, 0)
        row.play = UI.Button(row, 100, 26, tr("계속하기", "Continue"), function()
            UI:StartChar(row.index)
            UI:HidePanel("start")
        end)
        row.play:SetPoint("RIGHT", row, "RIGHT", -104, 0)
        row.del = UI.Button(row, 92, 26, tr("삭제", "Delete"), function(self)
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
                self.label:SetText("|cffff4040" .. tr("한 번 더 클릭", "Click again") .. "|r")
            end
        end)
        row.del:SetPoint("RIGHT", row, "RIGHT", -6, 0)
        p.slots[i] = row
    end
    p.newTitle = UI.Font(p, 13)
    p.newTitle:SetPoint("TOPLEFT", p, "TOPLEFT", 14, -222)
    p.newTitle:SetText(tr("새 영웅 만들기", "Create a new hero"))
    p.newTitle:SetTextColor(1, 0.82, 0.4)
    p.cards = {}
    for i, id in ipairs(ns.CLASS_ORDER) do
        local cls = CLASSES[id]
        local card = CreateFrame("Frame", nil, p)
        card:SetSize(192, 160)
        card:SetPoint("TOPLEFT", p, "TOPLEFT", 14 + (i - 1) * 200, -246)
        card.bg = UI.Solid(card, "BACKGROUND", 1, 1, 1, 0.05)
        card.bg:SetAllPoints()
        UI.Border(card, 0.4, 0.34, 0.22, 1)
        card.icon = UI.Icon(card, 40, "ARTWORK")
        card.icon:SetPoint("TOPLEFT", card, "TOPLEFT", 8, -8)
        card.icon:SetTexture(ICONS .. cls.icon)
        card.title = UI.Font(card, 14)
        card.title:SetPoint("TOPLEFT", card, "TOPLEFT", 56, -18)
        card.title:SetText(T(cls.name))
        card.desc = UI.Font(card, 11, "OVERLAY", "")
        card.desc:SetPoint("TOPLEFT", card, "TOPLEFT", 8, -56)
        card.desc:SetWidth(176)
        card.desc:SetJustifyH("LEFT")
        card.desc:SetTextColor(0.85, 0.85, 0.85)
        card.desc:SetText(T(cls.desc))
        card.btn = UI.Button(card, 176, 26, tr("이 직업으로 시작", "Play this class"), function()
            local db = AshenAbyssDB
            if #db.chars >= 4 then
                p.newTitle:SetText("|cffff4040" .. tr("영웅은 4명까지 만들 수 있습니다. 먼저 하나를 삭제하세요.",
                    "You can keep up to 4 heroes. Delete one first.") .. "|r")
                return
            end
            local name = (UnitName and UnitName("player")) or T(cls.name)
            db.chars[#db.chars + 1] = G:NewChar(id, name)
            UI:StartChar(#db.chars)
            UI:HidePanel("start")
        end)
        card.btn:SetPoint("BOTTOM", card, "BOTTOM", 0, 8)
        p.cards[i] = card
    end

    function p:Refresh()
        local db = AshenAbyssDB
        for i = 1, 4 do
            local row, c = self.slots[i], db.chars[i]
            row.index = i
            if c then
                row.text:SetText(c.name .. "  -  " .. T(CLASSES[c.class].name) .. "  " .. tr("레벨 ", "Lv ") .. c.level
                    .. "  ·  " .. T(ns.DIFFICULTIES[c.diff or 1].name) .. "  ·  " .. T(ns.ACTS[c.act or 1].name))
                row.text:SetTextColor(1, 1, 1)
                row.play:Show(); row.del:Show()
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
    local p = makePanel("help", 520, 400, tr("도움말", "Help"))
    p.text = UI.Font(p, 12, "OVERLAY", "")
    p.text:SetPoint("TOPLEFT", p, "TOPLEFT", 16, -40)
    p.text:SetWidth(488)
    p.text:SetJustifyH("LEFT")
    if p.text.SetSpacing then p.text:SetSpacing(4) end
    p.text:SetText(tr(
        "|cffffd060조작|r\n"
        .. "좌클릭: 이동 / 공격 / 줍기 / 대화 (누르고 있으면 계속)\n"
        .. "우클릭: 두 번째 기술   Shift+좌클릭: 제자리 공격\n"
        .. "Q W E R: 기술   1 2: 물약   T: 마을 귀환   Space: 정지\n"
        .. "C 캐릭터   I 가방   K 기술   J 퀘스트   M 지도   F 자동사냥   Alt: 모든 아이템 이름 표시\n"
        .. "마우스 휠: 확대/축소   창 가장자리 드래그: 창 크기 조절   제목 표시줄 드래그: 창 이동\n\n"
        .. "|cffffd060진행|r\n"
        .. "마을의 퀘스트 주는 이(!)에게 말을 걸어 퀘스트를 받고, 차원문으로 사냥터에 갑니다.\n"
        .. "각 액트의 우두머리를 처치하고 보고하면 다음 액트가 열립니다.\n"
        .. "네 번째 액트를 끝내면 더 어려운 난이도가 열립니다.\n\n"
        .. "|cffffd060자동사냥|r\n"
        .. "제목 표시줄의 [자동사냥] 버튼(F)을 누르면 전투, 줍기, 장비 교체, 잡템 판매,\n"
        .. "물약 구매, 퀘스트, 액트 진행까지 전부 알아서 합니다. 세부 항목은 [자동] 버튼에서 고르세요.\n"
        .. "직접 클릭하면 4초 동안 자동사냥이 잠시 멈춥니다. x1~x4 버튼으로 게임 속도를 바꿉니다.",
        "|cffffd060Controls|r\n"
        .. "Left click: move / attack / pick up / talk (hold to repeat)\n"
        .. "Right click: second skill   Shift+left click: attack in place\n"
        .. "Q W E R: skills   1 2: potions   T: recall to town   Space: stop\n"
        .. "C hero   I bags   K skills   J quests   M map   F auto-play   Alt: show all item names\n"
        .. "Mouse wheel: zoom   Drag any window edge: resize   Drag the title bar: move\n\n"
        .. "|cffffd060Progress|r\n"
        .. "Talk to the quest giver (!) in town, then use the Waygate to reach the wilds.\n"
        .. "Slay each act's boss and report back to open the next act.\n"
        .. "Finishing the fourth act unlocks a harder difficulty.\n\n"
        .. "|cffffd060Auto-play|r\n"
        .. "The [AUTO] button (F) makes the hero fight, loot, swap gear, sell junk, buy potions,\n"
        .. "run quests and advance acts unattended. Fine-tune it under the [Auto] button.\n"
        .. "Clicking yourself pauses auto-play for 4 seconds. The x1-x4 button changes game speed."))
end

function UI:CreatePanels()
    buildChar(); buildInv(); buildSkills(); buildQuests(); buildVendor(); buildWaygate()
    buildAuto(); buildStart(); buildHelp()
    G.onService = function(kind)
        if kind == "npc_quest" then
            UI:ShowPanel("quests")
        elseif kind == "npc_vendor" then
            UI:ShowPanel("vendor")
            UI:ShowPanel("inv")
        elseif kind == "waygate" then
            UI:ShowPanel("waygate")
        end
    end
end
