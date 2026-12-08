-- Ashen Abyss: the game window, world rendering, HUD and input.
local ADDON, ns = ...
local G, Bot, Items, T, ART = ns.Game, ns.Bot, ns.Items, ns.T, ns.ART
local floor, ceil, min, max, sqrt, abs, sin, cos = math.floor, math.ceil, math.min, math.max, math.sqrt, math.abs, math.sin, math.cos
local SKILLS, CLASSES = ns.SKILLS, ns.CLASSES

local UI = { T = 40, cam = { x = 0, y = 0 }, panels = {}, fxList = {}, clock = 0 }
ns.UI = UI

local WHITE = "Interface\\Buttons\\WHITE8X8"
local FONT = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
local MIN_W, MIN_H = 760, 540
local TITLE_H, HUD_H = 30, 58
local EDGE = 9          -- thickness of the window frame art
local SPRITE = 1.15     -- character sprite size relative to the art's native scale
local STEP = 1 / 30

local function File(key) return ART.File(ART.tex[key]) end

-- Who the townsfolk are: story key -> sprite and tint. IDLE plays their four frames back and forth.
local NPC_LOOK = {
    maren = { "woman1" }, tobin = { "man2" }, ivar = { "man1" }, helga = { "woman2" },
    nell = { "woman2", 0.85, 1, 0.85 }, gurum = { "trader" }, oren = { "guild" },
    kara = { "woman1", 1, 0.85, 0.75 }, ilsa = { "woman2", 0.85, 0.9, 1 }, doran = { "man1", 0.9, 0.9, 1 },
    -- smiths and captains: the same few townsfolk models, tinted apart
    bram = { "man1", 0.9, 0.85, 0.8 }, sera = { "woman2", 0.85, 0.9, 1 },
    ulf = { "man2", 1, 0.9, 0.8 }, bryn = { "woman1", 0.9, 1, 0.85 },
    mor = { "man1", 0.85, 1, 0.85 }, luka = { "guild", 0.85, 0.95, 0.85 },
    tess = { "woman2", 1, 0.9, 0.85 }, hagen = { "man1", 1, 0.85, 0.8 },
    vail = { "man2", 0.85, 0.9, 1 }, jorn = { "guild", 0.8, 0.85, 1 },
}
local IDLE = { 0, 1, 2, 3, 2, 1 }
UI.File = File

---------------------------------------------------------------------------
-- Widget helpers
---------------------------------------------------------------------------
function UI.Solid(parent, layer, r, g, b, a)
    local t = parent:CreateTexture(nil, layer or "BACKGROUND")
    t:SetTexture(WHITE)
    t:SetVertexColor(r, g, b, a or 1)
    return t
end

function UI.Font(parent, size, layer, flags)
    local fs = parent:CreateFontString(nil, layer or "OVERLAY")
    fs:SetFont(FONT, size, flags or "OUTLINE")
    fs:SetTextColor(1, 1, 1)
    return fs
end

-- Headings, names and the story are set in a serif face that ships with the addon. If the client
-- cannot load it the usual font is used.
local TITLE_FONT = "Interface\\AddOns\\" .. ns.ADDON .. "\\Fonts\\NanumMyeongjoBold.ttf"
function UI.TitleFont(parent, size, layer, flags)
    local fs = parent:CreateFontString(nil, layer or "OVERLAY")
    local ok = fs:SetFont(TITLE_FONT, size, flags or "OUTLINE")
    if ok == false or not fs:GetFont() then fs:SetFont(FONT, size, flags or "OUTLINE") end
    fs:SetTextColor(1, 1, 1)
    return fs
end

function UI.Border(frame, r, g, b, a, thick)
    thick = thick or 1
    local top = UI.Solid(frame, "BORDER", r, g, b, a)
    top:SetPoint("TOPLEFT"); top:SetPoint("TOPRIGHT"); top:SetHeight(thick)
    local bot = UI.Solid(frame, "BORDER", r, g, b, a)
    bot:SetPoint("BOTTOMLEFT"); bot:SetPoint("BOTTOMRIGHT"); bot:SetHeight(thick)
    local left = UI.Solid(frame, "BORDER", r, g, b, a)
    left:SetPoint("TOPLEFT"); left:SetPoint("BOTTOMLEFT"); left:SetWidth(thick)
    local right = UI.Solid(frame, "BORDER", r, g, b, a)
    right:SetPoint("TOPRIGHT"); right:SetPoint("BOTTOMRIGHT"); right:SetWidth(thick)
    return { top, bot, left, right }
end

function UI.ShowTip(owner, lines, anchor)
    if UI.compareTip then UI.compareTip:Hide() end
    GameTooltip:SetOwner(owner, anchor or "ANCHOR_RIGHT")
    GameTooltip:ClearLines()
    for i, l in ipairs(lines) do
        GameTooltip:AddLine(l[1], l[2] or 1, l[3] or 1, l[4] or 1, i > 1)
    end
    GameTooltip:Show()
end

-- A second tooltip beside the first, for what is worn while another item is under the cursor.
function UI.ShowCompareTip(lines)
    local tip = UI.compareTip
    if not tip then
        tip = CreateFrame("GameTooltip", "AshenAbyssCompareTip", UIParent, "GameTooltipTemplate")
        UI.compareTip = tip
    end
    tip:SetOwner(UIParent, "ANCHOR_NONE")
    tip:ClearLines()
    for i, l in ipairs(lines) do
        tip:AddLine(l[1], l[2] or 1, l[3] or 1, l[4] or 1, i > 1)
    end
    tip:ClearAllPoints()
    tip:SetPoint("TOPRIGHT", GameTooltip, "TOPLEFT", -6, 0)
    tip:Show()
end

function UI.HideTip()
    GameTooltip:Hide()
    if UI.compareTip then UI.compareTip:Hide() end
end

-- Stretches a framed texture over a region as nine pieces so its border keeps its size.
function UI.NineSlice(frame, key, margin, layer, m)
    m = m or 0.125
    layer = layer or "BACKGROUND"
    local file = File(key)
    local parts = {}
    local function piece(l, r, t, b)
        local tex = frame:CreateTexture(nil, layer)
        tex:SetTexture(file)
        tex:SetTexCoord(l, r, t, b)
        parts[#parts + 1] = tex
        return tex
    end
    local tl = piece(0, m, 0, m); tl:SetSize(margin, margin); tl:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
    local tr = piece(1 - m, 1, 0, m); tr:SetSize(margin, margin); tr:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, 0)
    local bl = piece(0, m, 1 - m, 1); bl:SetSize(margin, margin); bl:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 0, 0)
    local br = piece(1 - m, 1, 1 - m, 1); br:SetSize(margin, margin); br:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 0)
    local top = piece(m, 1 - m, 0, m); top:SetPoint("TOPLEFT", tl, "TOPRIGHT", 0, 0); top:SetPoint("BOTTOMRIGHT", tr, "BOTTOMLEFT", 0, 0)
    local bot = piece(m, 1 - m, 1 - m, 1); bot:SetPoint("TOPLEFT", bl, "TOPRIGHT", 0, 0); bot:SetPoint("BOTTOMRIGHT", br, "BOTTOMLEFT", 0, 0)
    local left = piece(0, m, m, 1 - m); left:SetPoint("TOPLEFT", tl, "BOTTOMLEFT", 0, 0); left:SetPoint("BOTTOMRIGHT", bl, "TOPRIGHT", 0, 0)
    local right = piece(1 - m, 1, m, 1 - m); right:SetPoint("TOPLEFT", tr, "BOTTOMLEFT", 0, 0); right:SetPoint("BOTTOMRIGHT", br, "TOPRIGHT", 0, 0)
    local mid = piece(m, 1 - m, m, 1 - m); mid:SetPoint("TOPLEFT", tl, "BOTTOMRIGHT", 0, 0); mid:SetPoint("BOTTOMRIGHT", br, "TOPLEFT", 0, 0)
    parts.mid = mid
    return parts
end

function UI.TintParts(parts, r, g, b, a)
    for i = 1, #parts do parts[i]:SetVertexColor(r, g, b, a or 1) end
end

-- Stone wall backdrop with the gold frame around it. The wall is cropped to the frame's
-- size through texture coordinates, so the masonry keeps its scale on every panel.
function UI.Skin(frame, w, h, margin, seed)
    local wall = frame:CreateTexture(nil, "BACKGROUND")
    wall:SetTexture(File("ui_wall"))
    wall:SetPoint("TOPLEFT", frame, "TOPLEFT", 4, -4)
    wall:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -4, 4)
    local k = max(1, w / 512, h / 1024)
    local u, v = w / (512 * k), h / (1024 * k)
    local u0 = (1 - u) * (((seed or 0) * 0.37) % 1)
    local v0 = (1 - v) * (((seed or 0) * 0.61) % 1)
    wall:SetTexCoord(u0, u0 + u, v0, v0 + v)
    frame.wall = wall
    -- The iron frame stands a little outside the panel (ART.ui.frameOut), so that its heavy
    -- moulding and corner ornaments do not eat into what the panel holds.
    local out = ART.ui.frameOut or 0
    local holder = CreateFrame("Frame", nil, frame)
    holder:SetPoint("TOPLEFT", frame, "TOPLEFT", -out, out)
    holder:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", out, -out)
    holder:SetFrameLevel(frame:GetFrameLevel() + 6)
    local parts = UI.NineSlice(holder, "ui_panel", ART.ui.frameWidth or margin or 16, "OVERLAY", ART.ui.frameMargin)
    parts.mid:Hide()
    frame.frameHolder = holder
    return parts
end

-- A recessed slab of smooth stone behind a group of controls or a block of text.
-- The frame must already have its size. The slab is cropped to it, not stretched.
local insetCount = 0
function UI.Inset(frame)
    local w, h = frame:GetWidth(), frame:GetHeight()
    insetCount = insetCount + 1
    local t = frame:CreateTexture(nil, "BACKGROUND")
    t:SetTexture(File("ui_slab"))
    t:SetAllPoints(frame)
    local k = max(1, w / 512, h / 512)
    local u, v = w / (512 * k), h / (512 * k)
    local u0, v0 = (1 - u) * ((insetCount * 0.31) % 1), (1 - v) * ((insetCount * 0.53) % 1)
    t:SetTexCoord(u0, u0 + u, v0, v0 + v)
    -- A hairline of bronze all round, as on the panels' own fields.
    local function edge(a, b2, horiz, r, g, bl, al)
        local e = UI.Solid(frame, "BORDER", r, g, bl, al)
        e:SetPoint(a, frame, a, 0, 0); e:SetPoint(b2, frame, b2, 0, 0)
        if horiz then e:SetHeight(1) else e:SetWidth(1) end
    end
    edge("TOPLEFT", "TOPRIGHT", true, 0, 0, 0, 0.7)
    edge("TOPLEFT", "BOTTOMLEFT", false, 0, 0, 0, 0.7)
    edge("BOTTOMLEFT", "BOTTOMRIGHT", true, 0.5, 0.4, 0.24, 0.45)
    edge("TOPRIGHT", "BOTTOMRIGHT", false, 0.5, 0.4, 0.24, 0.45)
    frame.slab = t
    return t
end

-- A strip of dressed stone (headers, the title bar).
function UI.Strip(frame, layer)
    local t = frame:CreateTexture(nil, layer or "BACKGROUND")
    t:SetTexture(File("ui_header"))
    return t
end

-- Button art is 384 x 48 on a 512 x 64 texture: a gold cap at each end, wood between.
local BTN_U, BTN_V, BTN_CAP = 384 / 512, 48 / 64, 36 / 512

local function skinButton(b, h)
    local file = File("ui_button")
    local cap = min(b:GetWidth() * 0.3, h * 36 / 48)
    local l = b:CreateTexture(nil, "BACKGROUND")
    l:SetTexture(file); l:SetTexCoord(0, BTN_CAP, 0, BTN_V); l:SetSize(cap, h); l:SetPoint("LEFT", b, "LEFT", 0, 0)
    local r = b:CreateTexture(nil, "BACKGROUND")
    r:SetTexture(file); r:SetTexCoord(BTN_U - BTN_CAP, BTN_U, 0, BTN_V); r:SetSize(cap, h); r:SetPoint("RIGHT", b, "RIGHT", 0, 0)
    local m = b:CreateTexture(nil, "BACKGROUND")
    m:SetTexture(file); m:SetTexCoord(BTN_CAP, BTN_U - BTN_CAP, 0, BTN_V)
    m:SetPoint("TOPLEFT", l, "TOPRIGHT", 0, 0); m:SetPoint("BOTTOMRIGHT", r, "BOTTOMLEFT", 0, 0)
    b.skin = { l, r, m }
end

local function buttonArt(b, key)
    local file = File(key)
    for i = 1, #b.skin do b.skin[i]:SetTexture(file) end
end

function UI.TintButton(b, r, g, bl)
    UI.TintParts(b.skin, r, g, bl, 1)
end

-- A small jewelled button (close, add a point): four states stacked down a 64 x 256 strip, each 64 x 38.
function UI.JewelButton(parent, key, w, onClick, tip)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(w, w * 38 / 64)
    b.art = b:CreateTexture(nil, "ARTWORK")
    b.art:SetTexture(File(key))
    b.art:SetAllPoints(b)
    local function state(i) b.art:SetTexCoord(0, 1, i * 38 / 256, (i + 1) * 38 / 256) end
    state(0)
    b.state = state
    b:RegisterForClicks("LeftButtonUp")
    b:SetScript("OnClick", function(self)
        if self.disabled then ns.Sound.Play("deny"); return end
        ns.Sound.Play("click")
        if onClick then onClick(self) end
    end)
    b:SetScript("OnMouseDown", function(self) if not self.disabled then state(1) end end)
    b:SetScript("OnMouseUp", function(self) if not self.disabled then state(self.over and 2 or 0) end end)
    b:SetScript("OnEnter", function(self)
        self.over = true
        if not self.disabled then state(2) end
        local t = tip
        if type(t) == "function" then t = t(self) end
        if t then UI.ShowTip(self, (type(t) == "string") and { { t } } or t) end
    end)
    b:SetScript("OnLeave", function(self)
        self.over = false
        if not self.disabled then state(0) end
        UI.HideTip()
    end)
    function b:SetOff(off)
        self.disabled = off and true or false
        state(off and 3 or (self.over and 2 or 0))
    end
    return b
end

function UI.Button(parent, w, h, text, onClick, tip)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(w, h)
    skinButton(b, h)
    b.label = UI.Font(b, 12)
    b.label:SetPoint("CENTER", b, "CENTER", 0, 0)
    b.label:SetText(text or "")
    b.label:SetTextColor(1, 0.88, 0.6)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:SetScript("OnClick", function(self, button)
        if self.disabled then ns.Sound.Play("deny"); return end
        ns.Sound.Play("click")
        if onClick then onClick(self, button) end
    end)
    b:SetScript("OnMouseDown", function(self)
        if not self.disabled then buttonArt(self, "ui_button_down"); self.label:SetPoint("CENTER", self, "CENTER", 1, -1) end
    end)
    b:SetScript("OnMouseUp", function(self)
        if not self.disabled then buttonArt(self, self.over and "ui_button_hi" or "ui_button") end
        self.label:SetPoint("CENTER", self, "CENTER", 0, 0)
    end)
    b.tip = tip
    b:SetScript("OnEnter", function(self)
        self.over = true
        if not self.disabled then buttonArt(self, "ui_button_hi") end
        local t = self.tip
        if type(t) == "function" then t = t(self) end
        if t then
            if type(t) == "string" then t = { { t } } end
            UI.ShowTip(self, t)
        end
    end)
    b:SetScript("OnLeave", function(self)
        self.over = false
        if not self.disabled then buttonArt(self, "ui_button") end
        UI.HideTip()
    end)
    return b
end

function UI.SetDisabled(b, disabled)
    disabled = disabled and true or false
    if b.disabled == disabled then return end
    b.disabled = disabled
    buttonArt(b, disabled and "ui_button_off" or "ui_button")
    b.label:SetTextColor(disabled and 0.45 or 1, disabled and 0.45 or 0.88, disabled and 0.42 or 0.6)
end

-- A square slot backed by a stone cell.
function UI.SlotBg(b)
    local t = b:CreateTexture(nil, "BACKGROUND")
    t:SetTexture(File("ui_slot"))
    t:SetAllPoints(b)
    return t
end

function UI.Icon(parent, size, layer)
    local t = parent:CreateTexture(nil, layer or "ARTWORK")
    t:SetSize(size, size)
    return t
end

-- Shows one icon of the icon atlas (skills, items, potions). Returns false if there is none.
function UI.SetIcon(tex, key)
    local ic = key and ART.icons[key]
    if not ic then
        tex:Hide()
        return false
    end
    local at = ART.iconAtlas[ic[4]]
    tex:SetTexture(ART.File(at[1]))
    local x, y, sz = ic[1], ic[2], ic[3]
    tex:SetTexCoord((x + 0.5) / at[2], (x + sz - 0.5) / at[2], (y + 0.5) / at[3], (y + sz - 0.5) / at[3])
    tex:Show()
    return true
end

-- A picture button: one icon of the atlas, lit on hover, with a tooltip.
function UI.IconButton(parent, size, icon, tip, onClick)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(size, size)
    b.icon = UI.Icon(b, size, "ARTWORK")
    b.icon:SetAllPoints(b)
    UI.SetIcon(b.icon, icon)
    b.hl = UI.Solid(b, "HIGHLIGHT", 1, 0.9, 0.6, 0.22)
    b.hl:SetAllPoints(b)
    b:RegisterForClicks("LeftButtonUp")
    b:SetScript("OnClick", function(self, button) if onClick then onClick(self, button) end end)
    b:SetScript("OnMouseDown", function(self) self.icon:SetPoint("TOPLEFT", self, "TOPLEFT", 1, -1) end)
    b:SetScript("OnMouseUp", function(self) self.icon:SetPoint("TOPLEFT", self, "TOPLEFT", 0, 0) end)
    b.tip = tip
    b:SetScript("OnEnter", function(self)
        local t = self.tip
        if type(t) == "function" then t = t(self) end
        if t then UI.ShowTip(self, (type(t) == "string") and { { t } } or t, "ANCHOR_BOTTOM") end
    end)
    b:SetScript("OnLeave", UI.HideTip)
    return b
end

-- A framed socket holding an icon (skill bar, potions).
function UI.Socket(parent, size)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(size, size)
    b.bg = b:CreateTexture(nil, "BACKGROUND")
    b.bg:SetTexture(File("hud_socket"))
    b.bg:SetAllPoints(b)
    b.icon = UI.Icon(b, floor(size * 0.72), "ARTWORK")
    b.icon:SetPoint("CENTER", b, "CENTER", 0, 0)
    b.icon:Hide()
    b.hl = UI.Solid(b, "HIGHLIGHT", 1, 0.9, 0.6, 0.18)
    b.hl:SetPoint("TOPLEFT", b, "TOPLEFT", size * 0.14, -size * 0.14)
    b.hl:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -size * 0.14, size * 0.14)
    return b
end

---------------------------------------------------------------------------
-- Immediate-mode pools: everything drawn in the world is re-emitted each frame.
---------------------------------------------------------------------------
local function Pool(create)
    return { items = {}, n = 0, last = 0, create = create }
end
local function pbegin(pool)
    pool.last = pool.n
    pool.n = 0
end
local function pget(pool)
    local n = pool.n + 1
    pool.n = n
    local o = pool.items[n]
    if not o then
        o = pool.create()
        pool.items[n] = o
    end
    return o
end
local function pend(pool)
    for i = pool.n + 1, pool.last do pool.items[i]:Hide() end
end

---------------------------------------------------------------------------
-- Window
---------------------------------------------------------------------------
local function saveWindow()
    local f, db = UI.frame, AshenAbyssDB.window
    local cx, cy = f:GetCenter()
    local ux, uy = UIParent:GetCenter()
    if cx and ux then db.x, db.y = cx - ux, cy - uy end
    db.w, db.h = f:GetWidth(), f:GetHeight()
    db.tile = UI.T
end

local function makeGrip(f, point, w, h, cursorTex)
    local g = CreateFrame("Frame", nil, f)
    g:SetSize(w, h)
    g:SetPoint(point, f, point, 0, 0)
    g:EnableMouse(true)
    g:SetFrameLevel(f:GetFrameLevel() + 30)
    g:SetScript("OnMouseDown", function()
        f:StartSizing(point)
        UI.sizing = true
    end)
    g:SetScript("OnMouseUp", function()
        f:StopMovingOrSizing()
        UI.sizing = false
        saveWindow()
        UI.layoutDirty = true
    end)
    return g
end

function UI:Create()
    if self.frame then return end
    local db = AshenAbyssDB.window
    self.T = db.tile or 40
    local f = CreateFrame("Frame", "AshenAbyssFrame", UIParent)
    self.frame = f
    f:Hide()
    f:SetSize(max(MIN_W, db.w or 980), max(MIN_H, db.h or 680))
    f:SetPoint("CENTER", UIParent, "CENTER", db.x or 0, db.y or 0)
    f:SetFrameStrata("MEDIUM")
    f:SetMovable(true)
    f:SetResizable(true)
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    if f.SetResizeBounds then
        f:SetResizeBounds(MIN_W, MIN_H, 2800, 1900)
    elseif f.SetMinResize then
        f:SetMinResize(MIN_W, MIN_H)
    end
    f.bg = UI.Solid(f, "BACKGROUND", 0, 0, 0, 1)
    f.bg:SetPoint("TOPLEFT", f, "TOPLEFT", 4, -4)
    f.bg:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -4, 4)
    f.skin = UI.NineSlice(f, "ui_panel", 24, "BORDER", ART.ui.frameMargin)
    f.skin.mid:Hide()

    -- Title bar (drag to move).
    local title = CreateFrame("Frame", nil, f)
    self.titleBar = title
    title:SetPoint("TOPLEFT", f, "TOPLEFT", EDGE, -EDGE)
    title:SetPoint("TOPRIGHT", f, "TOPRIGHT", -EDGE, -EDGE)
    title:SetHeight(TITLE_H)
    title:EnableMouse(true)
    title.strip = UI.Strip(title)
    title.strip:SetAllPoints(title)
    title:SetScript("OnMouseDown", function() f:StartMoving() end)
    title:SetScript("OnMouseUp", function() f:StopMovingOrSizing(); saveWindow() end)
    title.text = UI.Font(title, 14)
    title.text:SetPoint("LEFT", title, "LEFT", 10, 0)
    title.text:SetText("|cffe8c070" .. ns.tr("잿빛 심연", "Ashen Abyss") .. "|r")
    -- Menu bar: picture buttons, each named with its key in the tooltip.
    local MB = TITLE_H - 4
    local close = UI.IconButton(title, MB, "k_esc", ns.tr("창 닫기", "Close the window"), function() f:Hide() end)
    close:SetPoint("RIGHT", title, "RIGHT", -3, 0)
    self.autoBtn = UI.IconButton(title, MB, "m_auto", function()
        return { { ns.tr("자동사냥 (F)", "Auto-play (F)"), 1, 0.85, 0.4 },
            { Bot.enabled and ns.tr("켜짐 - 클릭하면 멈춥니다", "On - click to stop") or ns.tr("꺼짐 - 클릭하면 시작합니다", "Off - click to start"),
              Bot.enabled and 0.4 or 0.8, Bot.enabled and 1 or 0.8, Bot.enabled and 0.4 or 0.8 } }
    end, function() UI:ToggleBot() end)
    self.autoBtn:SetPoint("RIGHT", close, "LEFT", -10, 0)
    self.autoBtn.glow = self.autoBtn:CreateTexture(nil, "OVERLAY")
    self.autoBtn.glow:SetTexture(File("glow"))
    self.autoBtn.glow:SetBlendMode("ADD")
    self.autoBtn.glow:SetVertexColor(0.3, 1, 0.3, 0.55)
    self.autoBtn.glow:SetPoint("TOPLEFT", self.autoBtn, "TOPLEFT", -7, 7)
    self.autoBtn.glow:SetPoint("BOTTOMRIGHT", self.autoBtn, "BOTTOMRIGHT", 7, -7)
    self.autoBtn.glow:Hide()
    local menu = {
        { "m_help", ns.tr("도움말 (H)", "Help (H)"), function() UI:TogglePanel("help") end },
        { "m_setup", ns.tr("자동사냥 설정", "Auto-play settings"), function() UI:TogglePanel("auto") end },
        { "m_map", ns.tr("지도: 구석 / 전체 화면 / 끄기 (M, Tab)", "Map: corner / full view / off (M, Tab)"), function()
            UI:CycleMap()
        end },
        { "m_quests", ns.tr("퀘스트 (J)", "Quests (J)"), function() UI:TogglePanel("quests") end },
        { "m_forge", ns.tr("도가니: 각인석, 소켓, 조합 (U)", "Crucible: stones, sockets, recipes (U)"), function()
            UI:TogglePanel("forge")
            if UI.panels.forge:IsShown() then UI:ShowPanel("inv") end
        end },
        { "m_skills", ns.tr("기술 (K)", "Skills (K)"), function() UI:TogglePanel("skills") end },
        { "m_inv", ns.tr("가방과 장비 (I)", "Bags and gear (I)"), function() UI:TogglePanel("inv") end },
        { "m_char", ns.tr("캐릭터 (C)", "Character (C)"), function() UI:TogglePanel("char") end },
    }
    local prev = self.autoBtn
    for i, m in ipairs(menu) do
        local mb = UI.IconButton(title, MB, m[1], m[2], m[3])
        mb:SetPoint("RIGHT", prev, "LEFT", (i == 1) and -10 or -4, 0)
        prev = mb
    end

    -- Resize handles on every edge and corner.
    makeGrip(f, "BOTTOMRIGHT", 18, 18)
    makeGrip(f, "BOTTOMLEFT", 14, 14)
    makeGrip(f, "TOPRIGHT", 10, 10)
    makeGrip(f, "TOPLEFT", 10, 10)
    local e
    e = makeGrip(f, "RIGHT", 5, 10); e:SetPoint("TOP", f, "TOP", 0, -30); e:SetPoint("BOTTOM", f, "BOTTOM", 0, 20)
    e = makeGrip(f, "LEFT", 5, 10); e:SetPoint("TOP", f, "TOP", 0, -30); e:SetPoint("BOTTOM", f, "BOTTOM", 0, 20)
    e = makeGrip(f, "BOTTOM", 10, 5); e:SetPoint("LEFT", f, "LEFT", 20, 0); e:SetPoint("RIGHT", f, "RIGHT", -20, 0)
    -- The corner handle sits above the HUD (the mana orb covers that corner) and shows where to
    -- take hold: a bronze knot that brightens under the cursor.
    local corner = CreateFrame("Button", nil, f)
    self.sizeGrip = corner
    corner:SetSize(30, 30)
    corner:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 0, 0)
    corner:SetFrameStrata("DIALOG")
    corner:EnableMouse(true)
    corner:RegisterForClicks("LeftButtonUp")
    corner.art = corner:CreateTexture(nil, "OVERLAY")
    corner.art:SetTexture(File("hud_knot"))
    corner.art:SetSize(24, 24)
    corner.art:SetPoint("BOTTOMRIGHT", corner, "BOTTOMRIGHT", -2, 2)
    corner.art:SetVertexColor(0.8, 0.7, 0.5, 0.9)
    corner:SetScript("OnMouseDown", function()
        f:StartSizing("BOTTOMRIGHT")
        UI.sizing = true
    end)
    corner:SetScript("OnMouseUp", function()
        f:StopMovingOrSizing()
        UI.sizing = false
        saveWindow()
        UI.layoutDirty = true
    end)
    corner:SetScript("OnEnter", function(self2)
        self2.art:SetVertexColor(1, 0.9, 0.6, 1)
        UI.ShowTip(self2, { { ns.tr("끌어서 창 크기 조절", "Drag to resize the window"), 1, 0.85, 0.5 } })
    end)
    corner:SetScript("OnLeave", function(self2)
        self2.art:SetVertexColor(0.8, 0.7, 0.5, 0.9)
        UI.HideTip()
    end)

    -- Viewport (clipped) and the world layers inside it.
    local vp = CreateFrame("Frame", nil, f)
    self.viewport = vp
    vp:SetPoint("TOPLEFT", f, "TOPLEFT", EDGE, -(TITLE_H + EDGE + 2))
    vp:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -EDGE, HUD_H + EDGE)
    if vp.SetClipsChildren then vp:SetClipsChildren(true) end
    vp:EnableMouse(true)
    if vp.EnableMouseWheel then vp:EnableMouseWheel(true) end
    vp.bg = UI.Solid(vp, "BACKGROUND", 0, 0, 0, 1)
    vp.bg:SetAllPoints()

    local world = CreateFrame("Frame", nil, vp)
    self.world = world
    world:SetSize(64, 64)
    world:SetPoint("TOPLEFT", vp, "TOPLEFT", 0, 0)
    local decalFrame = CreateFrame("Frame", nil, vp)
    self.decalFrame = decalFrame
    decalFrame:SetAllPoints(world)
    decalFrame:SetFrameLevel(world:GetFrameLevel() + 1)
    local fxFrame = CreateFrame("Frame", nil, vp)
    self.fxFrame = fxFrame
    fxFrame:SetAllPoints(world)
    fxFrame:SetFrameLevel(world:GetFrameLevel() + 115)
    local worldText = CreateFrame("Frame", nil, vp)
    self.worldText = worldText
    worldText:SetAllPoints(world)
    worldText:SetFrameLevel(world:GetFrameLevel() + 118)
    -- Small talk sits above every name, on a layer of its own (one voice at a time).
    local speech = CreateFrame("Frame", nil, vp)
    self.speechFrame = speech
    speech:SetAllPoints(world)
    speech:SetFrameLevel(world:GetFrameLevel() + 119)
    speech.bg = UI.Solid(speech, "BACKGROUND", 0, 0, 0, 0.62)
    speech.text = speech:CreateFontString(nil, "OVERLAY")
    speech.text:SetFont(FONT, 12, "OUTLINE")
    speech.bg:SetPoint("TOPLEFT", speech.text, "TOPLEFT", -5, 4)
    speech.bg:SetPoint("BOTTOMRIGHT", speech.text, "BOTTOMRIGHT", 5, -4)
    speech.text:Hide()
    speech.bg:Hide()

    local shade = CreateFrame("Frame", nil, vp)
    self.shade = shade
    shade:SetAllPoints(vp)
    shade:SetFrameLevel(world:GetFrameLevel() + 120)
    -- Light falloff: four gradient bands cut from the soft glow particle, tinted black.
    shade.bands = {}
    local cuts = {
        { "TOPLEFT", "TOPRIGHT", 0.47, 0.53, 0.5, 1.0 },
        { "BOTTOMLEFT", "BOTTOMRIGHT", 0.47, 0.53, 1.0, 0.5 },
        { "TOPLEFT", "BOTTOMLEFT", 0.5, 1.0, 0.47, 0.53 },
        { "TOPRIGHT", "BOTTOMRIGHT", 1.0, 0.5, 0.47, 0.53 },
    }
    for i, c in ipairs(cuts) do
        local t = shade:CreateTexture(nil, "ARTWORK")
        t:SetTexture(File("glow"))
        t:SetTexCoord(c[3], c[4], c[5], c[6])
        t:SetVertexColor(0, 0, 0, 0.4)
        t:SetPoint(c[1], shade, c[1], 0, 0)
        t:SetPoint(c[2], shade, c[2], 0, 0)
        shade.bands[i] = t
    end

    local over = CreateFrame("Frame", nil, vp)
    self.overlay = over
    over:SetAllPoints(vp)
    over:SetFrameLevel(world:GetFrameLevel() + 123)

    self:CreatePools()
    self:CreateOverlay()
    self:CreateHUD()
    if self.CreatePanels then self:CreatePanels() end

    vp:SetScript("OnMouseDown", function(_, button) UI:OnMouseDown(button) end)
    vp:SetScript("OnMouseUp", function(_, button) UI:OnMouseUp(button) end)
    vp:SetScript("OnMouseWheel", function(_, delta) UI:Zoom(delta) end)
    f:SetScript("OnSizeChanged", function() UI.layoutDirty = true end)
    f:SetScript("OnKeyDown", function(_, key) UI:OnKey(key) end)
    f:SetScript("OnHide", function()
        UI.held = nil
        ns.Sound.Music(nil)
        if UI.kbd then
            UI.kbd = false
            if not (InCombatLockdown and InCombatLockdown()) then f:EnableKeyboard(false) end
        end
        GameTooltip:Hide()
    end)
    f:EnableKeyboard(false)
    if UISpecialFrames then table.insert(UISpecialFrames, "AshenAbyssFrame") end
    self.layoutDirty = true
    self:UpdateBotButton()
end

function UI:Layout()
    local vp = self.viewport
    self.vw, self.vh = vp:GetWidth(), vp:GetHeight()
    if not self.vw or self.vw < 10 then return end
    -- T is the zoom setting; a floor diamond is 1.6 T wide and half as tall.
    local T = self.T
    self.U = T
    self.TW, self.TH = T * 1.6, T * 0.8
    self.HW, self.HH = self.TW / 2, self.TH / 2
    self.SPX = 44 * self.TW / 64 * SPRITE
    self:EnsureRows(ceil(self.vh / self.TH) + 16)
    local bands = self.shade.bands
    bands[1]:SetHeight(self.vh * 0.34); bands[2]:SetHeight(self.vh * 0.34)
    bands[3]:SetWidth(self.vw * 0.3); bands[4]:SetWidth(self.vw * 0.3)
    self.tx0, self.binBase = nil, self.binBase or 0
    self.tileZone = nil
    self.layoutDirty = false
    if self.LayoutPanels then self:LayoutPanels() end
    self.miniDirty = true
end

function UI:Zoom(delta)
    local t = self.T + delta * 4
    t = max(24, min(72, t))
    if t ~= self.T then
        self.T = t
        AshenAbyssDB.window.tile = t
        self.layoutDirty = true
    end
end

function UI:Toggle()
    self:Create()
    if self.frame:IsShown() then
        self.frame:Hide()
    else
        self.frame:Show()
        if not G.char then self:OpenStart() end
    end
end

function UI:UpdateBotButton()
    local b = self.autoBtn
    if not b then return end
    if Bot.enabled then
        b.icon:SetVertexColor(0.6, 1, 0.6)
        b.glow:Show()
    else
        b.icon:SetVertexColor(1, 1, 1)
        b.glow:Hide()
    end
end

function UI:ToggleBot()
    if not G.char then return end
    Bot:SetEnabled(not Bot.enabled)
    AshenAbyssDB.botOn = Bot.enabled
    self:UpdateBotButton()
    G:Log(Bot.enabled and ns.tr("자동사냥을 시작합니다.", "Auto-play enabled.")
        or ns.tr("자동사냥을 멈춥니다.", "Auto-play disabled."), 0.5, 1, 0.5)
end

---------------------------------------------------------------------------
-- Quarter-view world: projection, pools and drawing primitives
---------------------------------------------------------------------------
-- World (x, y) maps to screen ((x - y) * HW, (x + y) * HH): a 2:1 diamond grid.
-- Depth is x + y. Walls and sprites live in per-depth "row" frames so nearer things cover
-- farther ones; floors and ground decals sit below the rows, effects and text above.
local MAX_ROWS = 110

function UI:Proj(x, y)
    return (x - y) * self.HW, (x + y) * self.HH
end

function UI:CreatePools()
    local world, text, fxFrame = self.world, self.worldText, self.fxFrame
    self.rows = {}
    local decalFrame = self.decalFrame
    self.pFloor = Pool(function() return world:CreateTexture(nil, "BACKGROUND") end)
    self.pFloor2 = Pool(function() return world:CreateTexture(nil, "BORDER") end)
    self.pDecal = Pool(function() return decalFrame:CreateTexture(nil, "ARTWORK") end)
    self.pFx = Pool(function() return fxFrame:CreateTexture(nil, "ARTWORK") end)
    self.pBar = Pool(function() return text:CreateTexture(nil, "ARTWORK") end)
    self.pText = Pool(function()
        local fs = text:CreateFontString(nil, "OVERLAY")
        fs:SetFont(FONT, 12, "OUTLINE")
        return fs
    end)
    self.pLabelBg = Pool(function() return text:CreateTexture(nil, "BACKGROUND") end)
    self.pLine = Pool(function()
        if fxFrame.CreateLine then
            local l = fxFrame:CreateLine(nil, "OVERLAY")
            l:SetTexture(File("beam"))
            if l.SetBlendMode then l:SetBlendMode("ADD") end
            return l
        end
        return fxFrame:CreateTexture(nil, "OVERLAY")
    end)
end

function UI:EnsureRows(n)
    if n > MAX_ROWS then n = MAX_ROWS end
    local base = self.world:GetFrameLevel()
    for i = #self.rows + 1, n do
        local f = CreateFrame("Frame", nil, self.world)
        f:SetAllPoints(self.world)
        f:SetFrameLevel(base + 1 + i)
        self.rows[i] = {
            frame = f,
            walls = Pool(function() return f:CreateTexture(nil, "BORDER") end),
            sprites = Pool(function() return f:CreateTexture(nil, "ARTWORK") end),
        }
    end
    self.nRows = n
end

function UI:Row(depth)
    local i = floor(depth) - self.binBase
    if i < 1 then i = 1 elseif i > self.nRows then i = self.nRows end
    return self.rows[i]
end

local function setFile(t, file)
    if t.curFile ~= file then
        t.curFile = file
        t:SetTexture(file)
    end
end

local function setBlend(t, mode)
    if t.curBlend ~= mode then
        t.curBlend = mode
        t:SetBlendMode(mode)
    end
end

local function setRot(t, rot)
    rot = rot or 0
    if t.curRot ~= rot then
        t.curRot = rot
        if t.SetRotation then t:SetRotation(rot) end
    end
end

-- Sprite sheet row for an entity's world facing, seen in the quarter view.
local function faceRow(e)
    local fx, fy = e.fx or 0, e.fy or 1
    return G.FaceRow(fx - fy, (fx + fy) * 0.5)
end

-- One animated sprite frame standing at a world point. Returns the texture and its size.
-- Texture file, coordinates and native pixel size of one sprite frame (for use outside the world).
function UI.SpriteFrame(key, row, frame)
    local A = ART.sprites[key]
    if not A then return end
    local idx = row * (A.nf or 14) + frame
    if A.packed then
        local f = A.frames[idx + 1]
        local file = A.files and A.files[f[7] or 1] or A.file
        return ART.File(file), f[1] / A.W, (f[1] + f[3]) / A.W, f[2] / A.H, (f[2] + f[4]) / A.H, f[3], f[4]
    end
    local col = idx % A.cols
    local rw = (idx - col) / A.cols
    local l, tp = (col * A.cw + 1) / A.W, (rw * A.ch + 1) / A.H
    return ART.File(A.file), l, l + A.sw / A.W, tp, tp + A.sh / A.H, A.sw, A.sh
end

-- Puts one frame of a sprite on a texture outside the world (portraits of the hero in panels): the
-- feet go on the point (x, y) of the parent (x from its left, y up from its bottom), and the figure is
-- scaled so that the sprite's standing height (not the frame's, which holds shadow and weapons) is
-- 'stand' pixels. Works for packed and grid sprites alike.
function UI.PlaceFigure(tex, parent, key, row, frame, x, y, stand)
    local A = ART.sprites[key]
    if not A then tex:Hide(); return end
    local file, l, r, t, b, w, h = UI.SpriteFrame(key, row, frame)
    local fx, fy, k
    if A.packed then
        local f = A.frames[row * (A.nf or 14) + frame + 1]
        fx, fy = f[5], f[6]
        k = stand * A.k / A.th            -- screen pixels per atlas pixel
    else
        fx, fy = A.ax * w, A.ay * h
        k = stand / h
    end
    tex:SetTexture(file)
    tex:SetTexCoord(l, r, t, b)
    tex:SetSize(w * k, h * k)
    tex:ClearAllPoints()
    tex:SetPoint("TOPLEFT", parent, "BOTTOMLEFT", x - fx * k, y + fy * k)
    tex:Show()
end

function UI:DrawSprite(key, row, frame, x, y, scale, r, g, b, a)
    local A = ART.sprites[key]
    if not A then return end
    local depth = x + y
    local t = pget(self:Row(depth).sprites)
    local idx = row * (A.nf or 14) + frame
    local w, h = A.tw * self.SPX * scale, A.th * self.SPX * scale
    local f = A.packed and A.frames[idx + 1]
    setFile(t, ART.File(f and A.files and A.files[f[7] or 1] or A.file))
    setBlend(t, "BLEND")
    if A.packed then
        -- Each frame has its own rectangle and remembers where the feet are.
        local k = A.k * self.SPX * scale
        t:SetTexCoord(f[1] / A.W, (f[1] + f[3]) / A.W, f[2] / A.H, (f[2] + f[4]) / A.H)
        t:SetSize(f[3] * k, f[4] * k)
        t:SetPoint("TOPLEFT", self.world, "TOPLEFT", (x - y) * self.HW - f[5] * k, -((x + y) * self.HH - f[6] * k))
    else
        local col = idx % A.cols
        local rw = (idx - col) / A.cols
        local l, tp = (col * A.cw + 1) / A.W, (rw * A.ch + 1) / A.H
        t:SetTexCoord(l, l + A.sw / A.W, tp, tp + A.sh / A.H)
        t:SetSize(w, h)
        t:SetPoint("TOPLEFT", self.world, "TOPLEFT", (x - y) * self.HW - A.ax * w, -((x + y) * self.HH - A.ay * h))
    end
    t:SetVertexColor(r, g, b, a or 1)
    t:SetDrawLayer("ARTWORK", floor((depth - floor(depth)) * 15) - 7)
    t:Show()
    return t, w, h
end

-- A plain upright image (chest and the like) standing at a world point, depth sorted.
function UI:DrawProp(file, x, y, w, h, r, g, b, a)
    local depth = x + y
    local t = pget(self:Row(depth).sprites)
    setFile(t, file)
    setBlend(t, "BLEND")
    t:SetTexCoord(0, 1, 0, 1)
    t:SetSize(w, h)
    t:SetPoint("TOPLEFT", self.world, "TOPLEFT", (x - y) * self.HW - w / 2, -((x + y) * self.HH - h * 0.86))
    t:SetVertexColor(r or 1, g or 1, b or 1, a or 1)
    t:SetDrawLayer("ARTWORK", floor((depth - floor(depth)) * 15) - 7)
    t:Show()
    return t
end

-- A tinted texture at a world point. lift raises it off the ground; ground = lies flat (2:1).
function UI:DrawPart(pool, key, x, y, lift, size, rot, r, g, b, a, blend, ground)
    local t = pget(pool)
    setFile(t, File(key))
    t:SetTexCoord(0, 1, 0, 1)
    setBlend(t, blend or "ADD")
    setRot(t, rot)
    local w = size * self.U
    local h = w
    if ground then w = w * 1.13; h = w * 0.5 end
    t:SetSize(w, h)
    t:SetPoint("TOPLEFT", self.world, "TOPLEFT", (x - y) * self.HW - w / 2,
        -((x + y) * self.HH - (lift or 0) * self.U - h / 2))
    t:SetVertexColor(r or 1, g or 1, b or 1, a or 1)
    t:Show()
    return t
end

-- One frame of a 4x4 flipbook at a world point.
function UI:DrawFlip(pool, key, frame, x, y, lift, size, r, g, b, a, blend, ground)
    local F = ART.fx[key]
    if not F then return end
    local t = pget(pool)
    setFile(t, ART.File(F.file))
    if frame >= F.frames then frame = F.frames - 1 end
    local col = frame % F.cols
    local rw = (frame - col) / F.cols
    t:SetTexCoord(col / F.cols, (col + 1) / F.cols, rw / F.rows, (rw + 1) / F.rows)
    setBlend(t, blend or "ADD")
    setRot(t, 0)
    local w = size * self.U
    local h = w
    if ground then w = w * 1.13; h = w * 0.5 end
    t:SetSize(w, h)
    t:SetPoint("TOPLEFT", self.world, "TOPLEFT", (x - y) * self.HW - w / 2,
        -((x + y) * self.HH - (lift or 0) * self.U - h / 2))
    t:SetVertexColor(r or 1, g or 1, b or 1, a or 1)
    t:Show()
    return t
end

-- One frame of an effect that plays out on the ground or stands up from it (see ART.ground).
-- width is in the same units as DrawPart sizes; the frame's ground point is put on the spot.
function UI:DrawGround(key, frame, x, y, width, r, g, b, a, lift, pool)
    local F = ART.ground[key]
    if not F then return end
    if frame >= F.frames then frame = F.frames - 1 end
    local t = pget(pool or self.pFx)
    setFile(t, ART.File(F.file))
    setBlend(t, F.add and "ADD" or "BLEND")
    setRot(t, 0)
    local col = frame % F.cols
    local rw = (frame - col) / F.cols
    local l, tp = (col * F.cw + 1) / F.W, (rw * F.ch + 1) / F.H
    t:SetTexCoord(l, l + F.sw / F.W, tp, tp + F.sh / F.H)
    local w = (width or F.size * 1.3) * self.U
    local h = w * F.sh / F.sw
    t:SetSize(w, h)
    t:SetPoint("TOPLEFT", self.world, "TOPLEFT", (x - y) * self.HW - F.ax * w,
        -((x + y) * self.HH - F.ay * h - (lift or 0) * self.U))
    t:SetVertexColor(r or 1, g or 1, b or 1, a or 1)
    t:Show()
    return t
end

-- Something in flight, drawn for its heading (row: the same eight facings sprites use).
function UI:DrawProj(kind, row, frame, x, y, lift, scale, r, g, b)
    local P = ART.proj
    local K = P.kinds[kind]
    if not K then return end
    local idx = K.index * 24 + row * 3 + frame % 3
    local col = idx % P.cols
    local rw = (idx - col) / P.cols
    local t = pget(self.pFx)
    setFile(t, ART.File(P.file))
    setBlend(t, "BLEND")
    setRot(t, 0)
    t:SetTexCoord((col * P.cell + 1) / P.W, ((col + 1) * P.cell - 1) / P.W, (rw * P.cell + 1) / P.H, ((rw + 1) * P.cell - 1) / P.H)
    local w = K.size * self.SPX * (scale or 1)
    t:SetSize(w, w)
    t:SetPoint("TOPLEFT", self.world, "TOPLEFT", (x - y) * self.HW - w / 2, -((x + y) * self.HH - (lift or 0) * self.U - w / 2))
    t:SetVertexColor(r or 1, g or 1, b or 1, 1)
    t:Show()
    return t
end

function UI:DrawText(x, y, lift, text, size, r, g, b, a)
    local fs = pget(self.pText)
    if fs.curSize ~= size then
        fs.curSize = size
        fs:SetFont(FONT, size, "OUTLINE")
    end
    fs:SetWidth(0)
    fs:SetText(text)
    fs:SetTextColor(r or 1, g or 1, b or 1, a or 1)
    fs:ClearAllPoints()
    -- A name over something standing near the top of the view is kept inside it rather than cut by
    -- the edge (the title bar sits just above).
    local oy = (self.vh or 0) / 2 - (self.csy or 0)
    local gy = oy + (x + y) * self.HH
    local ly = gy - (lift or 0) * self.U
    local top = size * 0.75 + 2
    if ly < top and gy > 0 then ly = top end
    fs:SetPoint("CENTER", self.world, "TOPLEFT", (x - y) * self.HW, -(ly - oy))
    fs:Show()
    return fs
end

-- A line of small talk over someone's head: wrapped, on a dark slip, its bottom at the given lift.
function UI:DrawSpeech(x, y, lift, text, a)
    local sp = self.speechFrame
    local fs = sp.text
    -- Kept to the part of the view no side panel covers; nothing is said from behind a panel.
    local wx = (x - y) * self.HW
    local sx = self.vw / 2 - (self.csx or 0) + wx
    local left, right = (self.freeL or 0) + 4, (self.vw or 760) - (self.freeR or 0) - 4
    if sx < left or sx > right then return end
    fs:SetWidth(0)
    fs:SetText(text)
    local bw = min(220, fs:GetStringWidth() + 4)
    fs:SetWidth(bw)
    local half = bw / 2 + 6
    if sx - half < left then wx = wx + (left - (sx - half))
    elseif sx + half > right then wx = wx - ((sx + half) - right) end
    fs:SetTextColor(0.95, 0.92, 0.82, a)
    fs:ClearAllPoints()
    local oy = (self.vh or 0) / 2 - (self.csy or 0)
    local by = oy + (x + y) * self.HH - lift * self.U
    local h = fs:GetStringHeight() or 14
    if by - h < 8 then by = 8 + h end
    fs:SetPoint("BOTTOM", self.world, "TOPLEFT", wx, -(by - oy))
    fs:Show()
    sp.bg:SetVertexColor(0, 0, 0, 0.62 * a)
    sp.bg:Show()
    self.speechDrawn = true
end

-- Townsfolk small talk. Say(o) picks the next of that person's lines; they are said in turn so
-- nobody repeats themselves straight away.
local SPEECH_TIME = 6
function UI:Say(o)
    local info = ns.TOWNSFOLK[o.kind]
    local story = G.zone and ns.STORY.acts[G.zone.act or 1]
    local key = info and story and story[info.key]
    local lines = key and ns.STORY.gossip[key]
    if not lines then return end
    local pool = lines
    if info.key == "quest" and story.idle then
        pool = { story.idle }
        for _, l in ipairs(lines) do pool[#pool + 1] = l end
    end
    o.gossipI = (o.gossipI or (floor(o.x * 7 + o.y * 3) % #pool)) % #pool + 1
    -- One voice at a time: whoever spoke last falls quiet.
    if self.speaker and self.speaker ~= o then self.speaker.speech = nil end
    self.speaker = o
    o.speech, o.speechT = T(pool[o.gossipI]), G.time
end

-- Now and then, one of the townsfolk near the hero says something.
function UI:TownChatter(zone)
    if not zone.isTown then self.nextChat = nil; return end
    local now = G.time
    if not self.nextChat then self.nextChat = now + 5 end
    if now < self.nextChat or (self.speaker and self.speaker.speech) then return end
    self.nextChat = now + 14 + math.random() * 10
    local p, best, bd = G.player, nil, 81
    for _, o in ipairs(zone.objects) do
        if ns.TOWNSFOLK[o.kind] and not (o.speechT and now - o.speechT < SPEECH_TIME + 8) then
            local d = (o.x - p.x) ^ 2 + (o.y - p.y) ^ 2
            if d < bd then best, bd = o, d end
        end
    end
    if best then self:Say(best) end
end

function UI:DrawBar(x, y, lift, w, h, frac, r, g, b)
    local sx, sy = (x - y) * self.HW, (x + y) * self.HH - (lift or 0) * self.U
    local bg = pget(self.pBar)
    setFile(bg, WHITE)
    bg:SetVertexColor(0, 0, 0, 0.75)
    bg:SetSize(w + 2, h + 2)
    bg:SetPoint("TOPLEFT", self.world, "TOPLEFT", sx - w / 2 - 1, -sy + 1)
    bg:SetDrawLayer("ARTWORK", 0)
    bg:Show()
    local fill = pget(self.pBar)
    setFile(fill, WHITE)
    fill:SetVertexColor(r, g, b, 1)
    fill:SetSize(max(0.5, w * max(0, min(1, frac))), h)
    fill:SetPoint("TOPLEFT", self.world, "TOPLEFT", sx - w / 2, -sy)
    fill:SetDrawLayer("ARTWORK", 1)
    fill:Show()
end

---------------------------------------------------------------------------
-- Ground and walls: tiles laid out by the tileset rules (see TileMap.lua)
---------------------------------------------------------------------------
-- Places one tileset tile so that its anchor sits on a world-layer pixel position.
local function putTile(tex, ts, id, world, cxs, cys, k, r, g, b, a, grow)
    local t = ts.tiles[id]
    if not t then
        tex:Hide()
        return nil
    end
    local at = ts.atlas[t[1]]
    setFile(tex, ART.File(at[1]))
    setBlend(tex, "BLEND")
    setRot(tex, 0)
    tex:SetTexCoord(t[2] / at[2], (t[2] + t[4]) / at[2], t[3] / at[3], (t[3] + t[5]) / at[3])
    if t[8] then k = k / t[8] end      -- a tile drawn at a finer density than its tileset
    grow = grow or 0
    tex:SetSize(t[4] * k + grow, t[5] * k + grow * 0.5)
    tex:SetPoint("TOPLEFT", world, "TOPLEFT", cxs - t[6] * k - grow * 0.5, -(cys - t[7] * k - grow * 0.25))
    tex:SetVertexColor(r, g, b, a)
    tex:Show()
    return t
end

-- A tileset tile at a world point (chests). centred: a flat tile whose middle, not its own
-- anchor cell, belongs on the point (the gate rings, which span several cells).
function UI:DrawTile(pool, id, x, y, r, g, b, a, centred)
    local ts = G.zone.map.ts
    local t = ts and id and ts.tiles[id]
    if not t then return end
    local tex = pget(pool)
    local k = self.TW / (192 * ts.scale)
    local sx, sy = (x - y) * self.HW, (x + y) * self.HH
    if centred then sx, sy = sx - (t[4] / 2 - t[6]) * k, sy - (t[5] / 2 - t[7]) * k end
    putTile(tex, ts, id, self.world, sx, sy, k, r or 1, g or 1, b or 1, a or 1)
    return tex
end

-- One of the townsfolk, standing at a world point. Returns the texture and its size.
function UI:DrawNpc(key, frame, x, y, r, g, b)
    local A = ART.npcs
    local idx = (A.index[key] or 0) * 4 + frame
    local col = idx % A.cols
    local rw = (idx - col) / A.cols
    local depth = x + y
    local t = pget(self:Row(depth).sprites)
    setFile(t, ART.File(A.file))
    setBlend(t, "BLEND")
    local l, tp = (col * A.cw + 1) / A.W, (rw * A.ch + 1) / A.H
    t:SetTexCoord(l, l + A.sw / A.W, tp, tp + A.sh / A.H)
    local w, h = A.tw * self.SPX, A.th * self.SPX
    t:SetSize(w, h)
    t:SetPoint("TOPLEFT", self.world, "TOPLEFT", (x - y) * self.HW - A.ax * w, -((x + y) * self.HH - A.ay * h))
    t:SetVertexColor(r or 1, g or 1, b or 1, 1)
    t:SetDrawLayer("ARTWORK", floor((depth - floor(depth)) * 15) - 7)
    t:Show()
    return t, w, h
end

-- An item lying on the ground (or still falling: lift raises it).
function UI:DrawLoot(key, x, y, lift, r, g, b)
    local qr, qg, qb = self:LightAt(x, y)
    r, g, b = (r or 1) * qr, (g or 1) * qg, (b or 1) * qb
    local L = ART.loot
    local it = L.items[key] or L.items.quiver
    local depth = x + y
    local t = pget(self:Row(depth).sprites)
    -- A few lie in an atlas of their own (it.file).
    local LW, LH = it.W or L.W, it.H or L.H
    setFile(t, ART.File(it.file or L.file))
    setBlend(t, "BLEND")
    t:SetTexCoord(it[1] / LW, (it[1] + it[3]) / LW, it[2] / LH, (it[2] + it[4]) / LH)
    local w, h = it[7] * self.SPX, it[8] * self.SPX
    t:SetSize(w, h)
    t:SetPoint("TOPLEFT", self.world, "TOPLEFT", (x - y) * self.HW - it[5] * w,
        -((x + y) * self.HH - it[6] * h - (lift or 0) * self.U))
    t:SetVertexColor(r or 1, g or 1, b or 1, 1)
    t:SetDrawLayer("ARTWORK", floor((depth - floor(depth)) * 15) - 7)
    t:Show()
    return t
end

---------------------------------------------------------------------------
-- Light. The sun is out: the world is dark and cold, and whatever gives light pushes the dark
-- back around itself and warms what it touches. Ground, walls, creatures and things are all lit
-- from the same list of lights, gathered once a frame.
---------------------------------------------------------------------------
local AMBIENT = { grassland = 0.34, snowplains = 0.42, cave = 0.29, dungeon = 0.27 }
local COLD_R, COLD_G, COLD_B = 0.70, 0.80, 1.0          -- unlit
local HERO_LIT = 0.82  -- the hero and companions against the light where they stand (see Render)
local WARM_R, WARM_G, WARM_B = 1.0, 0.93, 0.80          -- lit by fire

function UI:GatherLights()
    local zone, p = G.zone, G.player
    local map = zone.map
    local L = self.lights or {}
    self.lights = L
    local n = 0
    local function add(x, y, radius, strength)
        n = n + 1
        local li = L[n]
        if not li then li = {}; L[n] = li end
        li[1], li[2], li[3], li[4] = x, y, radius, strength
    end
    local look = map.look
    local indoors = look and (look[1] == "cave" or look[1] == "dungeon")
    -- The lantern the hero carries.
    add(p.x, p.y, indoors and 7.5 or 8.5, 1)
    for _, o in ipairs(zone.objects) do
        if o.kind == "waygate" or o.kind == "portal" then add(o.x, o.y, 5.5, 0.75)
        elseif o.kind == "exit" then add(o.x, o.y, 4, 0.55)
        elseif o.kind == "shrine" and not o.used then add(o.x, o.y, 5, 0.8)
        elseif ns.TOWNSFOLK[o.kind] or o.kind == "stash" then add(o.x, o.y, 4.5, 0.6)
        elseif o.kind == "herocorpse" then add(o.x, o.y, 4, 0.55) end
    end
    if map.townProps then
        for _, tp in ipairs(map.townProps) do
            if tp[3] == "fire" then add(tp[1] + 0.5, tp[2] + 0.5, 8, 1) end
        end
    end
    -- Things burning or glowing on the ground.
    for _, e in ipairs(zone.effects) do
        if e.kind == "zone" and e.skill and e.skill.element == "fire" then add(e.x, e.y, e.r * 2.2, 0.8)
        elseif e.kind == "sentry" then add(e.x, e.y, 3.5, 0.5) end
    end
    self.nLights = n
    local amb = zone.isTown and 0.46 or (look and AMBIENT[look[1]] or 0.34)
    -- Under the open sky the day turns: a full round takes sixteen minutes, noon to midnight.
    if not indoors then
        self.daylight = 0.5 + 0.5 * math.cos(G.time / 960 * 2 * math.pi)
        amb = amb * (0.62 + 0.6 * self.daylight)
    else
        self.daylight = nil
    end
    self.ambient = amb
end

-- Colour multipliers for something standing at a world point.
function UI:LightAt(x, y)
    local L, t = self.lights, 0
    for i = 1, self.nLights or 0 do
        local li = L[i]
        local dx, dy = x - li[1], y - li[2]
        local d2, r = dx * dx + dy * dy, li[3]
        if d2 < r * r then
            local f = 1 - sqrt(d2) / r
            f = f * f * (3 - 2 * f) * li[4]
            -- Lights overlap rather than add up: two fires are not twice as bright.
            t = t + f * (1 - t)
        end
    end
    local a = self.ambient or 0.4
    local br = a + (1 - a) * t
    return br * (COLD_R + (WARM_R - COLD_R) * t), br * (COLD_G + (WARM_G - COLD_G) * t), br * (COLD_B + (WARM_B - COLD_B) * t)
end

function UI:RefreshTiles()
    local zone, p = G.zone, G.player
    local map = zone.map
    if not map.ts then
        ns.TileMap.Build(map, zone.tiles, map.seed or 1)
        self.tileZone = nil
    end
    local cam = self.cam
    local base = floor(cam.x + cam.y) - floor(self.nRows / 2)
    local cx, cy = floor(cam.x), floor(cam.y)
    if cx == self.tx0 and cy == self.ty0 and base == self.binBase and not G.dirty.view and self.tileZone == zone then
        return
    end
    self.tx0, self.ty0, self.tileZone, self.binBase = cx, cy, zone, base
    G.dirty.view = nil
    local ts, look = map.ts, map.look
    local tr, tg, tb = look[2], look[3], look[4]
    local w, h, explored, vis, stamp = map.w, map.h, map.explored, map.vis, map.visStamp
    local L1, L2, L3, L4 = map.L1, map.L2, map.L3, map.L4
    local fade = map.fade
    local world = self.world
    local HW, HH, TW, TH = self.HW, self.HH, self.TW, self.TH
    local k = TW / (192 * ts.scale)
    local tall = TW * 3.4
    -- Screen window (in world-layer pixels), with room below for tall walls and trees.
    local csx, csy = (cam.x - cam.y) * HW, (cam.x + cam.y) * HH
    local L, R = csx - self.vw / 2 - TW * 1.5, csx + self.vw / 2 + TW * 1.5
    local Tp, B = csy - self.vh / 2 - TH * 2, csy + self.vh / 2 + tall
    local function inv(px, py) return px / TW + py / TH, py / TH - px / TW end
    local x1, y1 = inv(L, Tp)
    local x2, y2 = inv(R, Tp)
    local x3, y3 = inv(L, B)
    local x4, y4 = inv(R, B)
    local xmin, xmax = floor(min(x1, x2, x3, x4)) - 1, floor(max(x1, x2, x3, x4)) + 1
    local ymin, ymax = floor(min(y1, y2, y3, y4)) - 1, floor(max(y1, y2, y3, y4)) + 1
    if xmin < 0 then xmin = 0 end
    if ymin < 0 then ymin = 0 end
    if xmax > w - 1 then xmax = w - 1 end
    if ymax > h - 1 then ymax = h - 1 end
    local pDepth = p.x + p.y
    local psx, psy = (p.x - p.y) * HW, (p.x + p.y) * HH
    local bodyW, bodyH = TW * 0.25, TW * 1.05      -- the hero's figure above his feet
    local town = zone.isTown

    pbegin(self.pFloor); pbegin(self.pFloor2)
    for i = 1, #self.rows do pbegin(self.rows[i].walls) end
    for y = ymin, ymax do
        for x = xmin, xmax do
            local idx = y * w + x + 1
            if explored[idx] then
                -- Anchor: the centre of the cell's diamond.
                local sx, sy = (x - y) * HW, (x + y + 1) * HH
                if sx + TW >= L and sx - TW <= R and sy + TH >= Tp and sy - TH <= B then
                    local lit = (town or vis[idx] == stamp) and 1 or 0.62
                    if fade and fade[idx] then lit = lit * fade[idx] end
                    local qr, qg, qb = self:LightAt(x + 0.5, y + 0.5)
                    local r, g, b = tr * lit * qr, tg * lit * qg, tb * lit * qb
                    local id = L1[idx]
                    if id then putTile(pget(self.pFloor), ts, id, world, sx, sy, k, r, g, b, 1, 1.2) end
                    id = L2[idx]
                    if id then putTile(pget(self.pFloor2), ts, id, world, sx, sy, k, r, g, b, 1) end
                    id = L3[idx]
                    if id then
                        local row = self:Row(x + y + 1)
                        local tex = pget(row.walls)
                        local t = putTile(tex, ts, id, world, sx, sy, k, r, g, b, 1)
                        -- Tall pieces standing between the camera and the hero turn see-through
                        -- wherever their picture crosses his body: a forest belt on the near side
                        -- of a path stacks dozens of trees over him, so each must all but vanish,
                        -- and those whose middle is on him the most. Those just beside him are
                        -- half faded, so the hole in the wood has no hard edge.
                        if t and t[5] > 120 and (x + y + 1) > pDepth then
                            local kk = t[8] and k / t[8] or k
                            local l, top = sx - t[6] * kk, sy - t[7] * kk
                            local half, bot = t[4] * kk * 0.5, top + t[5] * kk
                            if l < psx + bodyW and l + 2 * half > psx - bodyW and top < psy and bot > psy - bodyH then
                                tex:SetVertexColor(r, g, b, abs(l + half - psx) < half * 0.6 and 0.04 or 0.12)
                            elseif l < psx + bodyW * 5 and l + 2 * half > psx - bodyW * 5 and top < psy + bodyH * 0.5 and bot > psy - bodyH * 1.5 then
                                tex:SetVertexColor(r, g, b, 0.45)
                            end
                        end
                        tex:SetDrawLayer("BORDER", 0)
                    end
                    id = L4[idx]
                    if id then
                        local tex = pget(self:Row(x + y + 1).walls)
                        putTile(tex, ts, id, world, sx, sy, k, r, g, b, 1)
                        tex:SetDrawLayer("BORDER", 3)
                    end
                end
            end
        end
    end
    pend(self.pFloor); pend(self.pFloor2)
    for i = 1, #self.rows do pend(self.rows[i].walls) end
end

---------------------------------------------------------------------------
-- Frame rendering
---------------------------------------------------------------------------
-- Frame within a facing. Pre-rendered creatures have longer animations and a flinch of their own.
-- Rendered actors carry their own sequence (seq); the creature packs share CREATURE_SEQ. The rates
-- keep a part's playing time whatever its frame count: a death lasts 0.8 s, a stride cycle 0.73 s.
local function animFrame(e, attackK)
    local a = e.anim
    local A = ART.sprites[e.sprite]
    local Q = A and (A.seq or (A.nf == 32 and ns.CREATURE_SEQ))
    if Q then
        if e.dead or a == "die" then
            local n = Q.die[2]
            return Q.die[1] + min(n - 1, floor((e.deadT or e.animT) * n * 1.25))
        end
        if a == "attack" then
            local n = Q.attack[2]
            return Q.attack[1] + min(n - 1, floor((attackK or min(0.999, e.animT / 0.45)) * n))
        end
        if (e.flinchT or 0) > G.time then
            local n = Q.hit[2]
            return Q.hit[1] + min(n - 1, floor((0.3 - (e.flinchT - G.time)) / 0.3 * n))
        end
        if a == "run" then return Q.run[1] + floor(e.animT * Q.run[2] * 1.375) % Q.run[2] end
        -- A rendered idle is a whole breath (2.4 s); a creature pack's is a short sway (0.8 s).
        local fps = A.seq and Q.stance[2] / 2.4 or 5
        return Q.stance[1] + floor(e.animT * fps) % Q.stance[2]
    end
    if a == "run" then return 2 + floor(e.animT * 9) % 4 end
    if a == "attack" then return 6 + min(3, floor((attackK or min(0.999, e.animT / 0.45)) * 4)) end
    if a == "die" then return 10 + min(3, floor(e.animT * 7)) end
    return floor(e.animT * 1.6) % 2
end

local RARITY_AURA = { { 0.35, 0.6, 1 }, { 1, 0.75, 0.2 }, { 1, 0.3, 0.2 } }

-- How things in flight look: proj = a kind from the projectile art (drawn for its heading),
-- flip = a flipbook; glow is the light it carries.
local PROJ_LOOK = {
    arrow    = { proj = "arrow", scale = 1, r = 1, g = 1, b = 1, glow = 0.25 },
    venom    = { proj = "spit", scale = 1.1, r = 0.6, g = 1, b = 0.45, glow = 0.7 },
    spark    = { proj = "bolt", scale = 1.2, r = 1, g = 1, b = 1, glow = 0.9 },
    firebolt = { proj = "fire", scale = 1.15, r = 1, g = 1, b = 1, glow = 1.5 },
    fire_orb = { proj = "fire", scale = 1, r = 1, g = 1, b = 1, glow = 1.2 },
    ice      = { proj = "ice", scale = 1, r = 1, g = 1, b = 1, glow = 0.9 },
    bone     = { proj = "spear", scale = 0.9, r = 1, g = 0.98, b = 0.9, glow = 0.3 },
    knife    = { proj = "knife", scale = 1, r = 1, g = 1, b = 1, glow = 0.2 },
    axe      = { proj = "axe", scale = 1, r = 1, g = 1, b = 1, glow = 0.2 },
    bola     = { proj = "bola", scale = 1, r = 1, g = 1, b = 1, glow = 0.2 },
    hammer   = { proj = "axe", scale = 1.15, r = 1, g = 0.85, b = 0.45, glow = 1.3 },
    twister  = { flip = "tornado", size = 2.6, r = 0.8, g = 0.9, b = 1, glow = 0.6 },
}

function UI:Render(dt)
    local zone, p = G.zone, G.player
    if not zone or not p or not self.vw then return end
    local cam, map = self.cam, zone.map
    local U, HW, HH = self.U, self.HW, self.HH
    self.clock = self.clock + dt
    local clock = self.clock
    self:TownChatter(zone)

    -- Camera eases toward the hero.
    if self.camZone ~= zone then
        self.camZone = zone
        cam.x, cam.y = p.x, p.y
        self.fxList = {}
        self.miniDirty = true
    else
        local k = min(1, dt * 10)
        cam.x, cam.y = cam.x + (p.x - cam.x) * k, cam.y + (p.y - cam.y) * k
    end
    local csx, csy = (cam.x - cam.y) * HW, (cam.x + cam.y) * HH - U * 0.5
    -- Heavy blows shake the view for a moment.
    G.feel = true
    if G.shake and G.shake > 0 then
        local amp = G.shake * U * 0.22
        csx = csx + math.sin(clock * 71) * amp
        csy = csy + math.cos(clock * 53) * amp * 0.7
        G.shake = max(0, G.shake - dt * 3.2)
    end
    -- A hard hit reddens the dark at the edges of the view.
    local hf = G.hurtFlash or 0
    if hf > 0 or self.hurtShown then
        for _, band in ipairs(self.shade.bands) do band:SetVertexColor(0.55 * hf, 0, 0, 0.4 + 0.35 * hf) end
        self.hurtShown = hf > 0
        G.hurtFlash = max(0, hf - dt * 2.2)
    end
    self.csx, self.csy = csx, csy
    self.world:SetPoint("TOPLEFT", self.viewport, "TOPLEFT", self.vw / 2 - csx, -(self.vh / 2) + csy)
    self:GatherLights()
    self:RefreshTiles()

    local halfW, halfH = self.vw / 2 + U * 3, self.vh / 2 + U * 4
    local function onScreen(x, y)
        local sx, sy = (x - y) * HW - csx, (x + y) * HH - csy
        return sx > -halfW and sx < halfW and sy > -halfH and sy < halfH
    end

    pbegin(self.pDecal); pbegin(self.pFx); pbegin(self.pBar)
    pbegin(self.pText); pbegin(self.pLabelBg); pbegin(self.pLine)
    for i = 1, #self.rows do pbegin(self.rows[i].sprites) end

    -- Ground effects (telegraphs and lingering zones).
    for _, e in ipairs(zone.effects) do
        if onScreen(e.x, e.y) then
            local c = e.color or { 1, 0.4, 0.3 }
            if e.kind == "blast" then
                local k = 1 - max(0, e.t) / max(0.01, e.total)
                local pulse = 0.55 + 0.25 * sin(clock * 18)
                self:DrawPart(self.pDecal, "rune", e.x, e.y, 0, e.r * 2.1, clock * 1.5, c[1], c[2], c[3], pulse, "ADD", true)
                self:DrawPart(self.pDecal, "glow", e.x, e.y, 0, e.r * 2 * k, 0, c[1], c[2], c[3], 0.4, "ADD", true)
                if e.meteor then
                    local hgt = (1 - k) * 10
                    self:DrawFlip(self.pFx, "fire_big", floor(clock * 20) % 16, e.x, e.y, hgt + 0.6, 2.6, 1, 1, 1, 1)
                    self:DrawPart(self.pFx, "glow", e.x, e.y, hgt + 0.6, 4, 0, 1, 0.6, 0.2, 0.7)
                end
            elseif e.kind == "sentry" and e.skill and (e.skill.fx == "knife" or e.skill.fx == "arrow") then
                -- A sprung trap or a mounted bow: the iron itself, on the ground.
                local a = min(1, (e.untilT - G.time) * 2)
                self:DrawGround("trap", 2 + floor(clock * 2 + e.uid) % 2, e.x, e.y, 1.7, 1, 1, 1, a)
            elseif e.kind == "sentry" then
                -- A hovering orb with a rune under it.
                local left = e.untilT - G.time
                local a = min(1, left * 2)
                local bob = 1.1 + 0.15 * sin(clock * 3 + e.uid)
                self:DrawPart(self.pDecal, "rune2", e.x, e.y, 0, 1.6, clock * 0.9, c[1], c[2], c[3], 0.6 * a, "ADD", true)
                self:DrawPart(self.pFx, "glow", e.x, e.y, bob, 1.5, 0, c[1], c[2], c[3], 0.85 * a)
                self:DrawPart(self.pFx, "glint2", e.x, e.y, bob, 0.9 + 0.2 * sin(clock * 7), clock * 2, 1, 1, 1, 0.9 * a)
            elseif e.kind == "zone" then
                local left = e.untilT - G.time
                local a = min(1, left * 2) * 0.7
                local el = e.skill and e.skill.element or "phys"
                self:DrawPart(self.pDecal, "glow", e.x, e.y, 0, e.r * 2, 0, c[1], c[2], c[3], 0.2, "ADD", true)
                if el == "poison" then
                    -- A bank of fog that rolls and thins.
                    for n = 0, 2 do
                        local ang = n * 2.094 + e.uid
                        self:DrawGround("mist", 2 + floor(clock * 3 + n * 1.7) % 4, e.x + cos(ang) * e.r * 0.4, e.y + sin(ang) * e.r * 0.4,
                            e.r * 1.9, 0.75, 1, 0.6, a)
                    end
                elseif el == "phys" then
                    -- Iron or thorns strewn over the ground.
                    for n = 0, 6 do
                        local ang, d = n * 0.898 + e.uid, (n == 0) and 0 or e.r * 0.62
                        self:DrawGround("caltrops", 3, e.x + cos(ang) * d, e.y + sin(ang) * d, 1.5, 1, 1, 1, min(1, left * 2))
                    end
                else
                    self:DrawPart(self.pDecal, "rune2", e.x, e.y, 0, e.r * 2.1, -clock * 0.6, c[1], c[2], c[3], a, "ADD", true)
                    for n = 0, 4 do
                        local ang, d = n * 1.257 + e.uid, e.r * 0.55
                        self:DrawFlip(self.pFx, "flame", floor(clock * 18 + n * 5) % 16, e.x + cos(ang) * d, e.y + sin(ang) * d, 0.5,
                            1.6, c[1], c[2], c[3], a)
                    end
                end
            end
        end
    end

    -- Firelight: camp fires throw a wide, flickering pool of warm light.
    if map.townProps then
        for _, tp in ipairs(map.townProps) do
            if tp[3] == "fire" and onScreen(tp[1], tp[2]) then
                local fx, fy = tp[1] + 0.5, tp[2] + 0.5
                local flick = 0.26 + 0.04 * sin(clock * 11 + tp[1]) + 0.03 * sin(clock * 23)
                self:DrawPart(self.pDecal, "light", fx, fy, 0, 11, 0, 1, 0.62, 0.28, flick, "ADD", true)
                self:DrawFlip(self.pFx, "flame", floor(clock * 16) % 16, fx, fy, 0.75, 1.5, 1, 1, 1, 1)
                self:DrawPart(self.pFx, "glow", fx, fy, 0.8, 2.6, 0, 1, 0.6, 0.25, 0.5 + flick * 0.4)
            end
        end
    end

    -- Objects.
    local lk = map.look
    local kr, kg, kb = 1, 1, 1
    if lk then kr, kg, kb = lk[2], lk[3], lk[4] end
    for _, o in ipairs(zone.objects) do
        if onScreen(o.x, o.y) and map:isExplored(floor(o.x), floor(o.y)) then
            local qr, qg, qb = self:LightAt(o.x, o.y)
            local lr, lg, lb = kr * qr, kg * qg, kb * qb
            if o.kind == "exit" and o.style then
                local ts = map.ts
                local st = ts and ts.stairs
                if o.style == "up" and st and st[1] then
                    -- Stairs climbing out of the ground.
                    local tex = pget(self:Row(o.x + o.y).sprites)
                    putTile(tex, ts, st[1], self.world, (o.x - o.y) * HW, (o.x + o.y) * HH, self.TW / (192 * ts.scale), lr, lg, lb, 1)
                    tex:SetDrawLayer("ARTWORK", -7)
                elseif o.style == "down" and st and st[3] then
                    -- A stair well going down into the dark.
                    self:DrawTile(self.pDecal, st[3], o.x, o.y, lr, lg, lb, 1, true)
                end
                -- The way's name, as the old games put it on the ground where an area ends.
                local near = (o.x - p.x) ^ 2 + (o.y - p.y) ^ 2 < 100
                if o.style ~= "edge" or near then
                    self:DrawText(o.x, o.y, (o.style == "up") and 2.2 or 0.9, T(o.name), 11, 0.75, 0.82, 0.9)
                end
            elseif o.kind == "waygate" or o.kind == "exit" then
                -- A ring of stone lying on the ground, lit like the ground around it.
                local gate = map.ts and map.ts.gate
                if gate then
                    local k = (o.kind == "exit" and o.back) and 0.8 or 1
                    self:DrawTile(self.pDecal, gate[2] or gate[1], o.x, o.y, lr * k, lg * k, lb * k, 1, true)
                end
                self:DrawPart(self.pDecal, "light", o.x, o.y, 0, (o.kind == "waygate") and 7 or 5, 0, 0.35, 0.6, 1,
                    0.16 + 0.03 * sin(clock * 3 + o.x), "ADD", true)
                if o.kind == "waygate" then
                    self:DrawFlip(self.pFx, "portal", floor(clock * 14) % 16, o.x, o.y, 1.15, 2.2, 1, 1, 1, 0.9)
                end
                self:DrawText(o.x, o.y, (o.kind == "waygate") and 2.5 or 1.1, T(o.name), 11, 0.6, 0.85, 1)
            elseif o.kind == "portal" then
                self:DrawPart(self.pDecal, "ringsoft", o.x, o.y, 0, 1.8, 0, 1, 0.8, 0.3, 0.7, "ADD", true)
                self:DrawFlip(self.pFx, "portal_gold", floor(clock * 14) % 16, o.x, o.y, 1.0, 2.6)
                self:DrawText(o.x, o.y, 2.4, T(o.name), 11, 1, 0.85, 0.4)
            elseif o.kind == "herocorpse" then
                -- The hero's own body, fallen as it fell, with a glint to find it by.
                local key = CLASSES[G.char.class].sprite
                local e = { sprite = key, anim = "die", dead = true, deadT = 9, animT = 9, fx = 0.7, fy = 0.7 }
                self:DrawSprite(key, faceRow(e), animFrame(e), o.x, o.y, 1.1, lr * 0.8, lg * 0.72, lb * 0.72, 1)
                self:DrawPart(self.pFx, "glint", o.x, o.y, 0.5, 0.9 + 0.3 * sin(clock * 4), clock, 1, 0.8, 0.45, 0.9)
                self:DrawText(o.x, o.y, 0.95, T(o.name), 11, 1, 0.72, 0.55)
            elseif o.kind == "chest" or o.kind == "stash" then
                local ts = map.ts
                local set = ts and ((o.quest and #ts.boss > 0) and ts.boss or ts.chest)
                if set and #set > 0 then
                    local id = o.used and (set[2] or set[1]) or set[1]
                    local tex = pget(self:Row(o.x + o.y).sprites)
                    local shade = o.used and 0.7 or 1
                    putTile(tex, ts, id, self.world, (o.x - o.y) * HW, (o.x + o.y) * HH, self.TW / (192 * ts.scale),
                        shade * lr, shade * lg, shade * lb, 1)
                    tex:SetDrawLayer("ARTWORK", -7)
                end
                if o.kind == "stash" then
                    self:DrawText(o.x, o.y, 1.55, T(o.name), 12, 0.65, 0.9, 1)
                elseif not o.used then
                    local c = o.quest and { 1, 0.8, 0.2 } or { 0.9, 0.75, 0.5 }
                    self:DrawPart(self.pFx, "glint", o.x, o.y, 0.9, 0.9 + 0.3 * sin(clock * 4), clock, c[1], c[2], c[3], 0.9)
                    self:DrawText(o.x, o.y, 1.55, T(o.name), 11, c[1], c[2], c[3])
                end
            elseif o.kind == "shrine" then
                -- A standing stone; its runes glow until its blessing is taken.
                local A = ART.shrine
                local sh = ns.SHRINE_BY_ID[o.shrine]
                local c = sh.color
                local frame = o.used and 0 or (floor(clock * 4 + o.uid) % 3)
                local tex = pget(self:Row(o.x + o.y).sprites)
                setFile(tex, ART.File(A.file))
                setBlend(tex, "BLEND")
                local col = o.make * 3 + frame
                tex:SetTexCoord((col * A.cw + 1) / A.W, (col * A.cw + 1 + A.sw) / A.W, 1 / A.H, (1 + A.sh) / A.H)
                local w, h = A.tw * self.SPX, A.th * self.SPX
                tex:SetSize(w, h)
                tex:SetPoint("TOPLEFT", self.world, "TOPLEFT", (o.x - o.y) * HW - A.ax * w, -((o.x + o.y) * HH - A.ay * h))
                local k = o.used and 0.55 or 1
                tex:SetVertexColor(lr * k, lg * k, lb * k, 1)
                tex:SetDrawLayer("ARTWORK", -7)
                tex:Show()
                if not o.used then
                    self:DrawPart(self.pDecal, "rune", o.x, o.y, 0, 3.2, clock * 0.4, c[1], c[2], c[3], 0.5, "ADD", true)
                    self:DrawPart(self.pFx, "glow", o.x, o.y, 1.3, 2.4 + 0.3 * sin(clock * 3), 0, c[1], c[2], c[3], 0.55)
                    self:DrawText(o.x, o.y, 2.5, T(o.name), 11, c[1], c[2], c[3])
                end
            elseif o.kind == "urn" then
                local ts = map.ts
                local set = ts and (o.used and ts.urnOpen or ts.urn)
                if set and #set > 0 then
                    local tex = pget(self:Row(o.x + o.y).sprites)
                    putTile(tex, ts, set[o.uid % #set + 1], self.world, (o.x - o.y) * HW, (o.x + o.y) * HH,
                        self.TW / (192 * ts.scale), lr * (o.used and 0.7 or 1), lg * (o.used and 0.7 or 1), lb * (o.used and 0.7 or 1), 1)
                    tex:SetDrawLayer("ARTWORK", -7)
                elseif o.used then
                    self:DrawPart(self.pDecal, "dirt", o.x, o.y, 0, 0.9, o.uid, 0.5, 0.4, 0.3, 0.6, "BLEND", true)
                end
            elseif ns.TOWNSFOLK[o.kind] then
                -- Townsfolk, idling. Each named character has a look of their own.
                local story = ns.STORY.acts[zone.act or 1]
                local look = NPC_LOOK[story[ns.TOWNSFOLK[o.kind].key]] or NPC_LOOK.maren
                local _, _, nh = self:DrawNpc(look[1], IDLE[floor(clock * 2.2 + o.x) % 6 + 1], o.x, o.y,
                    (look[2] or 1) * qr, (look[3] or 1) * qg, (look[4] or 1) * qb)
                local head = (nh or U * 2) * ART.npcs.ay / U
                self:DrawText(o.x, o.y, head + 0.2, T(o.name), 12, 1, 0.9, 0.5)
                local mark
                if o.kind == "npc_quest" then
                    for _, q in ipairs(ns.ACTS[zone.act].quests) do
                        local st = G:QuestState(q.id)
                        if st == 2 then mark = "?" elseif st == 0 and G:QuestAvailable(q.id) and not mark then mark = "!" end
                    end
                end
                if mark then
                    self:DrawText(o.x, o.y, head + 0.75 + 0.1 * sin(clock * 4), mark, 22, 1, 0.85, 0.1)
                elseif o.speech then
                    local age = G.time - o.speechT
                    if age >= 0 and age < SPEECH_TIME then
                        self:DrawSpeech(o.x, o.y, head + 0.55, o.speech, min(1, (SPEECH_TIME - age) * 1.5, age * 6 + 0.2))
                    else
                        o.speech = nil
                    end
                end
            end
        end
    end

    -- Monsters.
    local hover = self.hover
    for _, m in ipairs(zone.monsters) do
        if onScreen(m.x, m.y) and map:isVisible(floor(m.x), floor(m.y)) then
            local tint = m.tint
            local r, g, b = self:LightAt(m.x, m.y)
            if tint then r, g, b = r * tint[1], g * tint[2], b * tint[3] end
            local a = 1
            if m.dead then
                a = max(0, min(1, (30 - m.deadT) / 3))
                -- What it bled lies under it, spreading for a moment and fading with the body.
                local c = ns.GORE[m.sprite] or { 0.5, 0.03, 0.02 }
                local grow = min(1, m.deadT / 0.8)
                local gf = m.goreF or 0
                self:DrawGround("gore", gf, m.x, m.y, (1.2 + m.r * 2.4) * (0.5 + 0.5 * grow) * (m.gibbed and 1.5 or 1),
                    c[1] * r * 0.8, c[2] * g * 0.8, c[3] * b * 0.8, 0.85 * a, nil, self.pDecal)
                if m.gibbed then a = 0 end
            else
                -- Struck: a brief warm flush, not a red silhouette.
                if m.hitFlash > 0 then r, g, b = min(1, r * 1.25 + 0.12), g * 0.85, b * 0.8 end
                if (m.frozenUntil or 0) > G.time then r, g, b = r * 0.45 + 0.25, g * 0.6 + 0.35, min(1, b * 0.8 + 0.5)
                elseif m.chillUntil > G.time then r, g, b = r * 0.6, g * 0.8, b end
                -- An aura shows as a wide, faint ring of its colour around its bearer.
                if m.aura and m.awake then
                    local ac = m.auraColor
                    self:DrawFlip(self.pDecal, "ring", floor(clock * 8) % 16, m.x, m.y, 0, ns.AURA_RADIUS * 2.2,
                        ac[1], ac[2], ac[3], 0.4 + 0.1 * sin(clock * 3), "ADD", true)
                end
                if m.rarity > 0 then
                    local c = RARITY_AURA[m.rarity]
                    self:DrawFlip(self.pDecal, "ring", floor(clock * 12) % 16, m.x, m.y, 0, m.r * 5.5, c[1], c[2], c[3], 0.8, "ADD", true)
                end
                if m == hover then
                    self:DrawPart(self.pDecal, "ring", m.x, m.y, 0, m.r * 3.6, 0, 1, 0.3, 0.2, 0.9, "ADD", true)
                end
            end
            local k
            if m.anim == "attack" then k = min(0.999, m.animT / max(0.2, m.atkTime * 0.7)) end
            local _, _, sh = self:DrawSprite(m.sprite, faceRow(m), animFrame(m, k), m.x, m.y, m.scale, r, g, b, a)
            if not m.dead and sh then
                local top = (sh / U) * 0.78
                m.uiTop = top
                if m.life < m.maxLife or m.rarity > 0 then
                    local c = (m.rarity > 0) and RARITY_AURA[m.rarity] or { 0.85, 0.15, 0.1 }
                    self:DrawBar(m.x, m.y, top, (m.rarity == 3) and 90 or 40, (m.rarity == 3) and 6 or 4, m.life / m.maxLife, c[1], c[2], c[3])
                end
                -- Names over heads only for pack leaders and act lords, and for whatever is under the
                -- cursor: a pack of champions side by side would stack its names into a blur (their
                -- name is on the target bar at the top, as in Diablo II).
                if m.rarity >= 2 or (m == self.hover and m.rarity > 0) then
                    local c = RARITY_AURA[m.rarity]
                    self:DrawText(m.x, m.y, top + 0.28, T(m.name), (m.rarity == 3) and 13 or 11, c[1], c[2], c[3])
                end
                if m.poison then self:DrawPart(self.pFx, "smoke", m.x, m.y, 0.8, 0.9, clock, 0.4, 1, 0.3, 0.5) end
                if m.stunUntil > G.time then self:DrawPart(self.pFx, "glint2", m.x, m.y, top + 0.1, 0.7, clock * 4, 1, 1, 0.5, 1) end
            end
        end
    end

    -- Companions.
    for _, a in ipairs(G.allies or {}) do
        if onScreen(a.x, a.y) and map:isExplored(floor(a.x), floor(a.y)) then
            local c = a.tint or { 1, 1, 1 }
            -- Lit by the same lights as everything else, and no glow underfoot: a beast at the
            -- hero's side stands in the dark like the rest of the world.
            local qr, qg, qb = self:LightAt(a.x, a.y)
            qr, qg, qb = qr * HERO_LIT, qg * HERO_LIT, qb * HERO_LIT
            local flash = (a.hitFlash or 0) > 0 and 1.3 or 1
            local _, _, sh = self:DrawSprite(a.sprite, faceRow(a), animFrame(a), a.x, a.y, a.scale,
                min(1, c[1] * qr * flash), c[2] * qg, c[3] * qb, a.alpha)
            -- The hireling's life, a green bar over its head when it has been hurt.
            local mc = a.hire and G:Merc()
            if mc and sh then
                local ms = G:MercStats()
                local frac = (mc.life or ms.maxLife) / ms.maxLife
                if frac < 0.999 then self:DrawBar(a.x, a.y, (sh / U) * 0.78, 40, 4, frac, 0.25, 0.85, 0.3) end
            end
        end
    end

    -- Hero. Lit like everything else: the lantern lights the ground around the hero more than the
    -- hero, who is a shade darker than the floor at their feet, never a bright cut-out on the dark.
    do
        local r, g, b = self:LightAt(p.x, p.y)
        r, g, b = r * HERO_LIT, g * HERO_LIT, b * HERO_LIT
        -- The oath in force turns slowly under the hero's feet.
        if G.char.aura then
            self:DrawPart(self.pDecal, "rune", p.x, p.y, 0, 3.4, clock * 0.5, 1, 0.8, 0.35, 0.55, "ADD", true)
        end
        -- A barrier shows as a shell of light.
        for _, bf in pairs(p.buffs) do
            if bf.shield and bf.shield > 0 then
                self:DrawGround("barrier", floor(clock * 8) % 4, p.x, p.y, 3.0, 0.7, 0.85, 1, 0.8 + 0.2 * sin(clock * 5))
            end
        end
        if p.hitFlash > 0 then r, g, b = r, g * 0.4, b * 0.35 end
        if p.chillUntil > G.time then r, g, b = r * 0.6, g * 0.8, b end
        if p.poison then r, g, b = r * 0.7, g, b * 0.6 end
        self:DrawPart(self.pDecal, "light", p.x, p.y, 0, 7.5, 0, 1, 0.82, 0.55, 0.2 + 0.015 * sin(clock * 9), "ADD", true)
        for id in pairs(p.buffs) do
            local c = (id == "s_veil") and { 0.6, 0.5, 1 } or { 1, 0.8, 0.3 }
            self:DrawFlip(self.pDecal, "ring", floor(clock * 14) % 16, p.x, p.y, 0, 2.4, c[1], c[2], c[3], 0.9, "ADD", true)
        end
        local k
        if p.act and p.act.dur then k = min(0.999, p.act.t / p.act.dur) end
        self:DrawSprite(p.sprite, faceRow(p), animFrame(p, k), p.x, p.y, 1.1, r, g, b, 1)
    end

    -- Drops.
    local showAll = IsAltKeyDown and IsAltKeyDown()
    for _, d in ipairs(zone.drops) do
        if onScreen(d.x, d.y) and map:isExplored(floor(d.x), floor(d.y)) then
            local text, r, g, b, rar = nil, 1, 1, 1, 1
            -- The thing itself lies on the ground; it lands with a short hop.
            local age = (G.time - (d.t or 0)) / 0.35
            local hop = (age < 1) and 1.6 * age * (1 - age) or 0
            if d.gold then
                text, r, g, b = ns.comma(d.gold) .. ns.tr(" 금화", " gold"), 1, 0.85, 0.2
                self:DrawLoot((d.gold >= 400) and "gold3" or (d.gold >= 60) and "gold2" or "gold1", d.x, d.y, hop)
                self:DrawPart(self.pFx, "glint", d.x, d.y, 0.2, 0.45, clock * 2, 1, 0.85, 0.2, 0.7)
            elseif d.stone then
                local def = ns.STONES[d.stone[1]]
                text, r, g, b = ns.StoneName(d.stone[1], d.stone[2]), 0.85, 0.75, 1
                self:DrawPart(self.pDecal, "glow", d.x, d.y, 0, 0.9, 0, def.color[1], def.color[2], def.color[3], 0.6, "ADD", true)
                self:DrawLoot("amulet", d.x, d.y, hop + 0.1, def.color[1], def.color[2], def.color[3])
                self:DrawPart(self.pFx, "glint2", d.x, d.y, 0.35, 0.7 + 0.2 * sin(clock * 4 + d.uid), clock, 1, 1, 1, 0.9)
            elseif d.potion then
                local look = d.potion
                if d.potion == "life" then
                    text, r, g, b = ns.tr("생명 물약", "Life Potion"), 1, 0.35, 0.35
                elseif d.potion == "rejuv" then
                    text, r, g, b = ns.tr("활력 물약", "Rejuvenation Potion"), 0.8, 0.45, 1
                elseif d.potion == "full" then
                    text, r, g, b, look = ns.tr("대량의 활력 물약", "Full Rejuvenation Potion"), 0.85, 0.5, 1, "rejuvFull"
                else
                    text, r, g, b = ns.tr("마나 물약", "Mana Potion"), 0.4, 0.6, 1
                end
                self:DrawLoot(look, d.x, d.y, hop)
                self:DrawPart(self.pDecal, "glow", d.x, d.y, 0, 0.6, 0, r, g, b, 0.5, "ADD", true)
            else
                rar = d.item.rarity
                text = Items.Name(d.item)
                r, g, b = Items.Color(d.item)
                self:DrawPart(self.pDecal, "glow", d.x, d.y, 0, 0.7 + rar * 0.15, 0, r, g, b, 0.55, "ADD", true)
                self:DrawLoot(ns.BASES[d.item.base].charm and "scroll" or d.item.base, d.x, d.y, hop)
                if rar >= 3 then
                    local bob = 0.5 + 0.5 * sin(clock * 3 + d.uid)
                    local t = self:DrawPart(self.pFx, "trace", d.x, d.y, 1.6, 3.2, 0, r, g, b, 0.55 + 0.25 * bob)
                    t:SetSize(U * 0.7, U * 3.2)
                    t:SetPoint("TOPLEFT", self.world, "TOPLEFT", (d.x - d.y) * HW - U * 0.35, -((d.x + d.y) * HH - U * 3.2))
                    self:DrawPart(self.pFx, "glint2", d.x, d.y, 0.2, 1.0 + 0.3 * bob, clock, r, g, b, 0.9)
                end
            end
            -- Plain gear is named only when it is worth a look (sockets, superior, ethereal) or with
            -- Alt held, as in Diablo II; worn-out gear only with Alt.
            local it = d.item
            local plainWorth = it and rar == 1 and ((it.sockets or 0) > 0 or it.sup or it.eth)
            if (it and rar >= 2) or plainWorth or showAll or d.gold or d.potion or d.stone then
                local fs = self:DrawText(d.x, d.y, 0.55 + ((d.uid % 3) * 0.28), text, 11, r, g, b)
                local bg = pget(self.pLabelBg)
                setFile(bg, WHITE)
                bg:SetVertexColor(0, 0, 0, 0.6)
                bg:SetPoint("TOPLEFT", fs, "TOPLEFT", -3, 2)
                bg:SetPoint("BOTTOMRIGHT", fs, "BOTTOMRIGHT", 3, -2)
                bg:Show()
            end
        end
    end

    -- Projectiles.
    for _, pr in ipairs(zone.projs) do
        if onScreen(pr.x, pr.y) then
            local look = PROJ_LOOK[pr.fx] or PROJ_LOOK.arrow
            local c = ns.ELEMENT_COLORS[pr.element or "phys"]
            local r, g, b = look.r, look.g, look.b
            -- What monsters throw takes the colour of its element.
            if pr.side == 2 and (pr.element or "phys") ~= "phys" then r, g, b = c[1], c[2], c[3] end
            if look.glow > 0.3 or pr.side == 2 then
                self:DrawPart(self.pFx, "glow", pr.x, pr.y, 0.8, max(0.5, look.glow) * 1.4, 0, c[1], c[2], c[3], 0.6)
            end
            if look.flip then
                self:DrawFlip(self.pFx, look.flip, floor(clock * 24 + pr.uid) % 16, pr.x, pr.y, 0.8, look.size, r, g, b, 1)
            else
                self:DrawProj(look.proj, G.FaceRow(pr.vx - pr.vy, (pr.vx + pr.vy) * 0.5), floor(clock * 12 + pr.uid), pr.x, pr.y,
                    0.55, look.scale, r, g, b)
            end
        end
    end

    -- Sounds the game named since the last frame.
    if #G.snd > 0 then
        ns.Sound.Flush(G.snd)
        G.snd = {}
    end
    -- Music follows the place: the town's, the wilds', the deeps', a boss's once it has woken.
    do
        local key
        if zone.isTown then
            key = "town"
        else
            local lk1 = map.look and map.look[1]
            key = (G.char.diff > 3) and "abyss" or (lk1 == "cave") and "cave" or (lk1 == "dungeon") and "dungeon" or "wild"
            local list = zone.monsters
            for i = 1, #list do
                local m = list[i]
                if m.rarity == 3 and m.awake and not m.dead then key = "boss"; break end
            end
        end
        ns.Sound.Music(key)
    end

    -- Queued visual events become timed effects.
    local q = G.fx
    if #q > 0 then
        local list = self.fxList
        for i = 1, #q do
            local e = q[i]
            e.t = 0
            if e.type == "banner" then
                self.banner = e
                e.dur = 2.8
            else
                e.dur = e.dur or ((e.type == "text") and 0.9 or ((e.type == "burst") and 0.5 or 0.3))
                if #list < 160 then list[#list + 1] = e end
            end
        end
        G.fx = {}
    end
    local list = self.fxList
    local i = 1
    while i <= #list do
        local e = list[i]
        e.t = e.t + dt
        if e.t >= e.dur then
            table.remove(list, i)
        else
            local k = e.t / e.dur
            local x, y = e.x, e.y
            if e.follow then x, y = e.follow.x, e.follow.y end
            local lift = e.lift or 0
            local ty = e.type
            if ty == "burst" and ART.ground[e.key] then
                local F = ART.ground[e.key]
                local c = e.color
                self:DrawGround(e.key, floor(k * F.frames), x, y, e.size, c and c[1], c and c[2], c and c[3], min(1, (1 - k) * 4))
            elseif ty == "burst" then
                local c = e.color
                self:DrawFlip(self.pFx, e.key, floor(k * 16), x, y, lift, e.size or 2, c and c[1], c and c[2], c and c[3], 1)
            elseif ty == "text" then
                self:DrawText(x, y, lift + k * 1.3, e.text, e.big and 17 or 12, e.r, e.g, e.b, 1 - k * k)
            elseif ty == "slash" then
                local rot = -math.atan2((e.dx + e.dy) * 0.5, e.dx - e.dy) + 1.5708
                self:DrawPart(self.pFx, "slash", x, y, lift + 0.3, (e.size or 2) * (0.8 + k * 0.5), rot, 1, 0.95, 0.85, 1 - k)
            elseif ty == "spin" then
                self:DrawPart(self.pDecal, "twirl", x, y, 0, e.size, -e.t * 26, 1, 0.95, 0.8, 1 - k * 0.6, "ADD", true)
                self:DrawPart(self.pDecal, "twirl", x, y, 0, e.size * 0.7, -e.t * 34 + 2, 1, 0.8, 0.5, 1 - k, "ADD", true)
                self:DrawFlip(self.pFx, "tornado", floor(k * 16), x, y, 1.2, e.size * 0.8, 1, 1, 1, 0.8 * (1 - k))
            elseif ty == "shock" then
                local c = e.color or { 1, 1, 1 }
                self:DrawPart(self.pDecal, "ring", x, y, 0, e.size * (0.25 + 0.75 * k), 0, c[1], c[2], c[3], 1 - k, "ADD", true)
                self:DrawPart(self.pDecal, "scorch", x, y, 0, e.size * 0.8, 0, c[1] * 0.3, c[2] * 0.3, c[3] * 0.3, 0.5 * (1 - k), "BLEND", true)
            elseif ty == "loop" then
                local c = e.color
                self:DrawFlip(self.pFx, e.key, floor(e.t * 16) % 16, x, y, 0.8, e.size or 2, c and c[1], c and c[2], c and c[3], min(1, (1 - k) * 3))
            elseif ty == "claw" then
                self:DrawPart(self.pFx, "claw", x, y, lift + 0.3, 1.5 + k * 0.4, 0, 1, 0.25, 0.2, 1 - k)
            elseif ty == "warn" then
                self:DrawText(x, y, 2.4, "!", 22, 1, 0.3, 0.2, 1)
            elseif ty == "beam" then
                local c = e.color or { 1, 1, 1 }
                local x0, y0 = (e.x0 - e.y0) * HW, (e.x0 + e.y0) * HH - lift * U
                local x1, y1 = (e.x1 - e.y1) * HW, (e.x1 + e.y1) * HH - lift * U
                local l = pget(self.pLine)
                if l.SetStartPoint then
                    l:SetStartPoint("TOPLEFT", self.world, x0, -y0)
                    l:SetEndPoint("TOPLEFT", self.world, x1, -y1)
                    l:SetThickness(U * 0.9)
                    l:SetVertexColor(c[1], c[2], c[3], 1 - k)
                    l:Show()
                else
                    l:Hide()
                end
                for s = 0, 4 do
                    local f = s / 4
                    self:DrawPart(self.pFx, "elec", e.x0 + (e.x1 - e.x0) * f, e.y0 + (e.y1 - e.y0) * f, lift, 1.1,
                        clock * 9 + s, c[1], c[2], c[3], 1 - k)
                end
            end
            i = i + 1
        end
    end

    pend(self.pDecal); pend(self.pFx); pend(self.pBar)
    pend(self.pText); pend(self.pLabelBg); pend(self.pLine)
    if not self.speechDrawn then self.speechFrame.text:Hide(); self.speechFrame.bg:Hide() end
    self.speechDrawn = false
    for r = 1, #self.rows do pend(self.rows[r].sprites) end

    self:UpdateOverlay(dt)
    self:UpdateHUD(dt)
    if self.UpdatePanels then self:UpdatePanels() end
end

---------------------------------------------------------------------------
-- Overlay: zone banner, target bar, message log, minimap, death screen
---------------------------------------------------------------------------
function UI:CreateOverlay()
    local o = self.overlay
    o.banner = UI.TitleFont(o, 28)
    o.banner:SetPoint("TOP", o, "TOP", 0, -92)          -- below the target bar and its lines
    o.bannerSub = UI.TitleFont(o, 15)
    o.bannerSub:SetPoint("TOP", o.banner, "BOTTOM", 0, -4)
    o.bannerSub:SetTextColor(0.9, 0.85, 0.7)

    o.target = CreateFrame("Frame", nil, o)
    o.target:SetSize(300, 42)
    o.target:SetPoint("TOP", o, "TOP", 0, -20)        -- room above for the name
    -- A foe's life: the bar between two bronze skulls (256 x 64 art, the trough at 30..226 x 34..58).
    o.target.bg = o.target:CreateTexture(nil, "BACKGROUND")
    o.target.bg:SetTexture(File("ui_foe"))
    o.target.bg:SetTexCoord(0, 1, 26 / 64, 1)
    o.target.bg:SetAllPoints()
    o.target.fill = o.target:CreateTexture(nil, "BORDER")
    o.target.fill:SetTexture(File("ui_foe_fill"))
    o.target.fill:SetPoint("TOPLEFT", o.target, "TOPLEFT", 300 * 30 / 256, -(42 * 8 / 38))
    o.target.fill:SetHeight(42 * 24 / 38)
    o.target.nameText = UI.Font(o.target, 12)
    o.target.nameText:SetPoint("BOTTOM", o.target, "TOP", 0, -6)
    o.target.info = UI.Font(o.target, 10)
    o.target.info:SetPoint("CENTER", o.target, "CENTER", 0, -2)
    o.target.info:SetTextColor(0.9, 0.9, 0.9)
    o.target.kind = UI.Font(o.target, 10)
    o.target.kind:SetPoint("TOP", o.target, "BOTTOM", 0, 2)
    o.target.kind:SetTextColor(0.75, 0.7, 0.6)
    o.target:Hide()

    o.zone = UI.Font(o, 12)
    o.zone:SetPoint("TOPLEFT", o, "TOPLEFT", 8, -8)
    o.zone:SetTextColor(0.95, 0.85, 0.6)
    o.zone:SetJustifyH("LEFT")
    o.status = UI.Font(o, 12)
    o.status:SetPoint("TOPLEFT", o.zone, "BOTTOMLEFT", 0, -4)
    -- The hireling's picture under the top-left lines, its life beneath (Diablo II's mercenary
    -- portrait); a click opens its panel (O).
    o.merc = UI.Socket(o, 40)
    o.merc:SetPoint("TOPLEFT", o.status, "BOTTOMLEFT", -2, -8)
    o.merc.lifeBg = UI.Solid(o.merc, "OVERLAY", 0, 0, 0, 0.85)
    o.merc.lifeBg:SetPoint("TOPLEFT", o.merc, "BOTTOMLEFT", 3, -1)
    o.merc.lifeBg:SetSize(34, 5)
    o.merc.life = UI.Solid(o.merc, "OVERLAY", 0.25, 0.85, 0.3, 1)
    o.merc.life:SetPoint("TOPLEFT", o.merc.lifeBg, "TOPLEFT", 1, -1)
    o.merc.life:SetSize(32, 3)
    o.merc:RegisterForClicks("LeftButtonUp")
    o.merc:SetScript("OnClick", function() UI:TogglePanel("merc") end)
    o.merc:SetScript("OnEnter", function(self2)
        local mc, def = G:Merc(), G.char and G.char.hire and ns.HIRE_BY_ID[G.char.hire]
        if not mc or not def then return end
        local ms = G:MercStats()
        UI.ShowTip(self2, { { T(def.name) .. ns.tr("  레벨 ", "  level ") .. mc.level, 0.6, 0.9, 1 },
            mc.dead and { ns.tr("쓰러짐: 용병 대장이 되살릴 수 있습니다", "Fallen: the captain can bring them back"), 1, 0.45, 0.35 }
                or { ns.tr("생명력 ", "Life ") .. floor(mc.life or ms.maxLife) .. " / " .. ms.maxLife },
            { ns.tr("클릭: 용병 창 (O)", "Click: hireling panel (O)"), 0.6, 0.6, 0.6 } }, "ANCHOR_RIGHT")
    end)
    o.merc:SetScript("OnLeave", UI.HideTip)
    o.merc:Hide()
    o.status:SetTextColor(0.5, 1, 0.5)
    o.status:SetJustifyH("LEFT")
    -- Both wrap within the room left of the target bar, so a long line never runs under it.
    o.zone:SetWordWrap(true)
    o.status:SetWordWrap(true)

    o.log = {}
    for i = 1, 7 do
        local fs = UI.Font(o, 12)
        fs:SetPoint("BOTTOMLEFT", o, "BOTTOMLEFT", 112, 8 + (i - 1) * 15)
        fs:SetJustifyH("LEFT")
        o.log[i] = fs
    end

    -- Worn-out gear: its picture under the map, yellow when nearly worn out and red once broken
    -- (Diablo II's durability warning).
    local dura = CreateFrame("Frame", nil, o)
    o.dura = dura
    dura:SetSize(10, 34)
    dura:SetPoint("TOPRIGHT", o, "TOPRIGHT", -10, -100)
    dura.icons = {}
    for i = 1, 9 do
        local back = dura:CreateTexture(nil, "ARTWORK")
        back:SetTexture(File("ui_slot"))
        back:SetSize(32, 32)
        back:SetPoint("TOPRIGHT", dura, "TOPRIGHT", -(i - 1) * 34, 0)
        local ic = dura:CreateTexture(nil, "OVERLAY")
        ic:SetSize(28, 28)
        ic:SetPoint("CENTER", back, "CENTER", 0, 0)
        back:Hide(); ic:Hide()
        dura.icons[i] = { back = back, icon = ic }
    end

    local mini = CreateFrame("Frame", nil, o)
    o.mini = mini
    mini:SetSize(150, 86)
    mini:SetPoint("TOPRIGHT", o, "TOPRIGHT", -8, -8)
    mini.bg = UI.Solid(mini, "BACKGROUND", 0, 0, 0, 0.6)
    mini.bg:SetPoint("TOPLEFT", mini, "TOPLEFT", 2, -2)
    mini.bg:SetPoint("BOTTOMRIGHT", mini, "BOTTOMRIGHT", -2, 2)
    mini.frame = UI.NineSlice(mini, "ui_panel", 9, "OVERLAY", ART.ui.frameMargin)
    mini.frame.mid:Hide()
    mini.runs = Pool(function() return mini:CreateTexture(nil, "ARTWORK") end)
    mini:Hide()
    mini.dots = Pool(function() return mini:CreateTexture(nil, "OVERLAY") end)
    mini.labels = Pool(function() return UI.Font(mini, 11) end)

    local dead = CreateFrame("Frame", nil, o)
    o.dead = dead
    dead:SetAllPoints(o)
    dead:SetFrameLevel(o:GetFrameLevel() + 2)
    dead.bg = UI.Solid(dead, "BACKGROUND", 0.25, 0, 0, 0.45)
    dead.bg:SetAllPoints()
    dead.text = UI.Font(dead, 30)
    dead.text:SetPoint("CENTER", dead, "CENTER", 0, 40)
    dead.text:SetText("|cffff3030" .. ns.tr("쓰러졌습니다", "You have fallen") .. "|r")
    dead.btn = UI.Button(dead, 220, 34, ns.tr("마을에서 부활", "Revive in town"), function()
        if G.char.fallen then
            -- One life only: back to the heroes.
            Bot:SetEnabled(false)
            UI:ShowPanel("start")
        else
            G:Respawn()
        end
    end)
    dead.btn:SetPoint("CENTER", dead, "CENTER", 0, -20)
    dead:Hide()
end

-- The map has three states: in the corner (1), laid over the whole view (2), off (0).
function UI:MapMode()
    local db = AshenAbyssDB
    if db.mapMode == nil then db.mapMode = db.hideMap and 0 or 1 end
    return db.mapMode
end

function UI:CycleMap()
    local db = AshenAbyssDB
    db.mapMode = (self:MapMode() + 1) % 3
    db.hideMap = (db.mapMode == 0)
    self.miniDirty = true
    self.miniT = 0
    ns.Sound.Play("page")
end

-- Minimap position of a world point (same quarter-view orientation as the screen).
function UI:MiniPos(x, y)
    local s = self.miniScale or 1
    return (x - y) * s + self.miniOX, (x + y) * s * 0.5 + 4
end

function UI:RefreshMinimap()
    local mini, zone = self.overlay.mini, G.zone
    local map = zone.map
    -- In the corner it is a small framed plate; laid over the view it is as large as fits and
    -- see-through, so the fight underneath stays visible.
    local big = (self:MapMode() == 2)
    local width = big and min(self.vw * 0.86, (self.vh - 30) * 2) or 150
    mini:ClearAllPoints()
    if big then
        mini:SetSize(width, width / 2 + 10)
        mini:SetPoint("CENTER", self.overlay, "CENTER", 0, 0)
        mini.bg:SetVertexColor(0, 0, 0, 0.18)
        for _, part in pairs(mini.frame) do if part.Hide then part:Hide() end end
    else
        mini:SetSize(150, 86)
        mini:SetPoint("TOPRIGHT", self.overlay, "TOPRIGHT", -8, -8)
        mini.bg:SetVertexColor(0, 0, 0, 0.6)
        for _, part in pairs(mini.frame) do if part.Show then part:Show() end end
        mini.frame.mid:Hide()
    end
    local s = width / (map.w + map.h)
    self.miniScale = s
    self.miniOX = map.h * s
    local runs = mini.runs
    pbegin(runs)
    local explored, tiles, w = map.explored, map.tiles, map.w
    local dw, dh = s * 2.4, s * 1.4
    local alpha = big and 0.42 or 0.75
    for y = 0, map.h - 1, 2 do
        for x = 0, w - 1, 2 do
            local idx = y * w + x + 1
            if explored[idx] and tiles[idx] == 1 then
                local t = pget(runs)
                if t.curFile ~= WHITE then t.curFile = WHITE; t:SetTexture(WHITE) end
                t:SetVertexColor(0.75, 0.7, 0.6, alpha)
                t:SetSize(dw, dh)
                t:SetPoint("TOPLEFT", mini, "TOPLEFT", (x - y) * s + self.miniOX - dw / 2, -((x + y) * s * 0.5 + 4))
                t:Show()
            end
        end
    end
    pend(runs)
    self.miniDirty = false
end

function UI:UpdateOverlay(dt)
    local o, p, zone = self.overlay, G.player, G.zone

    local b = self.banner
    if b then
        b.t = b.t + dt
        if b.t >= b.dur then
            self.banner = nil
            o.banner:SetText(""); o.bannerSub:SetText("")
        else
            local a = min(1, b.t * 4, (b.dur - b.t) * 1.5)
            o.banner:SetText(b.text or "")
            o.banner:SetTextColor(1, 0.85, 0.5, a)
            o.bannerSub:SetText(b.sub or "")
            o.bannerSub:SetAlpha(a)
        end
    end

    -- Hover detection under the cursor, in screen pixels.
    local wx = self:CursorWorld()
    local hover, hoverDrop, hoverObj
    if wx and not self.sizing then
        local U, HW, HH = self.U, self.HW, self.HH
        local cpx, cpy = self.curPX, self.curPY
        local bd = U * 0.3
        for _, m in ipairs(zone.monsters) do
            if not m.dead and zone.map:isVisible(floor(m.x), floor(m.y)) then
                local dx = (m.x - m.y) * HW - cpx
                local dy = (m.x + m.y) * HH - U * 0.7 * m.scale - cpy
                local d = sqrt(dx * dx + dy * dy) - U * (0.45 + m.r * 0.6) * m.scale
                if d < bd then bd, hover = d, m end
            end
        end
        if not hover then
            local dd = U * 0.8
            for _, d in ipairs(zone.drops) do
                local dx = (d.x - d.y) * HW - cpx
                local dy = (d.x + d.y) * HH - U * 0.3 - cpy
                local dist = sqrt(dx * dx + dy * dy * 0.6)
                if dist < dd then dd, hoverDrop = dist, d end
            end
            local od = U * 1.3
            for _, ob in ipairs(zone.objects) do
                if not ob.used then
                    local dx = (ob.x - ob.y) * HW - cpx
                    local dy = (ob.x + ob.y) * HH - U * 0.6 - cpy
                    local dist = sqrt(dx * dx + dy * dy)
                    if dist < od then od, hoverObj = dist, ob end
                end
            end
        end
    end
    self.hover, self.hoverDrop, self.hoverObj = hover, hoverDrop, hoverObj

    local tgt = hover or (Bot.enabled and Bot.target) or nil
    if tgt and not tgt.dead then
        o.target:Show()
        local frac = max(0, min(1, tgt.life / tgt.maxLife))
        o.target.fill:SetWidth(max(1, 300 * 196 / 256 * frac))
        o.target.fill:SetTexCoord(0, 196 / 256 * frac, 0, 27 / 32)
        local c = (tgt.rarity > 0) and RARITY_AURA[tgt.rarity] or { 1, 1, 1 }
        o.target.nameText:SetText(T(tgt.name))
        o.target.nameText:SetTextColor(c[1], c[2], c[3])
        o.target.info:SetText(ns.tr("레벨 ", "Level ") .. tgt.level .. "   " .. ns.comma(max(0, tgt.life)) .. " / " .. ns.comma(tgt.maxLife))
        -- What it is and what it shrugs off.
        local kind = ns.MONSTER_KINDS[tgt.kind or "beast"]
        local parts = { T(kind.name) }
        if tgt.physRes and tgt.physRes > 0 then
            local what = (tgt.physRes >= 1) and ns.tr(" 면역", " Immune") or (" " .. floor(tgt.physRes * 100) .. "%")
            parts[#parts + 1] = "|cffc8c8c8" .. T(ns.ELEMENT_NAMES.phys) .. what .. "|r"
        end
        for _, el in ipairs({ "fire", "cold", "light", "poison" }) do
            local r = tgt.res and tgt.res[el] or 0
            if r > 0 then
                local ec = ns.ELEMENT_COLORS[el]
                -- At 100 or more it is immune: said in words, as in Diablo II.
                local what = (r >= 100) and ns.tr(" 면역", " Immune") or string.format(" %d%%", r)
                parts[#parts + 1] = string.format("|cff%02x%02x%02x%s%s|r", ec[1] * 255, ec[2] * 255, ec[3] * 255, T(ns.ELEMENT_NAMES[el]), what)
            end
        end
        o.target.kind:SetText(table.concat(parts, "  "))
    else
        o.target:Hide()
    end

    if hoverDrop and hoverDrop.item and self.frame:IsMouseOver() then
        if self.tipDrop ~= hoverDrop then
            self.tipDrop = hoverDrop
            UI.ShowTip(self.viewport, Items.Tooltip(hoverDrop.item, G.char.class, G.char.equip), "ANCHOR_CURSOR")
        end
    elseif self.tipDrop then
        self.tipDrop = nil
        GameTooltip:Hide()
    end

    local room = max(120, ((self.viewport:GetWidth() or 760) - 300) / 2 - 18)
    if o.zone.room ~= room then
        o.zone.room = room
        o.zone:SetWidth(room)
        o.status:SetWidth(room)
    end
    local zname = T(zone.name)
    if not zone.isTown then zname = zname .. "  (" .. ns.tr("레벨 ", "Lv ") .. zone.level .. ")" end
    -- Where the corpse lies, while it waits to be reached.
    local cp = G.char.corpse
    local corpse = ""
    if cp and cp.diff == G.char.diff then
        corpse = "\n|cffff9a70" .. ns.tr("시체: ", "Corpse: ")
            .. ((cp.zone == zone.id) and ns.tr("이 지역", "this area") or T(ns.ZONES[cp.zone].name)) .. "|r"
    end
    o.zone:SetText(zname .. "  ·  " .. T(G:Diff().name)
        .. (G.zone.blight and ("  ·  |cffff6050" .. ns.tr("재앙", "Blighted") .. "|r") or "") .. corpse)
    if Bot.enabled then
        o.status:SetText(ns.tr("자동사냥: ", "Auto: ") .. (Bot.status or ""))
    else
        o.status:SetText("")
    end

    -- The messages keep clear of open side panels: they start right of a left panel and stop short
    -- of a right one (cut with an ellipsis rather than run under it).
    do
        local l, r = 0, 0
        for name, pn in pairs(self.panels or {}) do
            if pn:IsShown() then
                -- The iron frame stands out past the panel's edge by frameOut.
                local sc = pn:GetScale() or 1
                local w = (pn:GetWidth() + (ART.ui and ART.ui.frameOut or 0)) * sc
                if self.LEFT_PANELS and self.LEFT_PANELS[name] then l = max(l, w + 8)
                elseif self.RIGHT_PANELS and self.RIGHT_PANELS[name] then r = max(r, w + 8) end
            end
        end
        self.freeL, self.freeR = l, r
        local x = max(112, l + 12)
        local w = max(80, (self.vw or 760) - x - max(112, r + 12))
        if o.logX ~= x or o.logW ~= w then
            o.logX, o.logW = x, w
            for i, fs in ipairs(o.log) do
                fs:ClearAllPoints()
                fs:SetPoint("BOTTOMLEFT", o, "BOTTOMLEFT", x, 8 + (i - 1) * 15)
                fs:SetWidth(w)
                fs:SetWordWrap(false)
            end
        end
    end
    if G.dirty.log or self.logT ~= floor(G.time) then
        G.dirty.log = nil
        self.logT = floor(G.time)
        local msgs = G.msgs
        local n = #msgs
        for i = 1, 7 do
            local m = msgs[n - i + 1]
            local fs = o.log[i]
            if m and G.time - m[5] < 12 then
                fs:SetText(m[1])
                fs:SetTextColor(m[2], m[3], m[4])
                fs:SetAlpha(min(1, (12 - (G.time - m[5])) / 2))
            else
                fs:SetText("")
            end
        end
    end

    -- The hireling's portrait.
    do
        local mc, def = G:Merc(), G.char.hire and ns.HIRE_BY_ID[G.char.hire]
        if mc and def then
            if o.merc.icon.key ~= def.icon then o.merc.icon.key = def.icon; UI.SetIcon(o.merc.icon, def.icon) end
            o.merc:Show()
            local ms = G:MercStats()
            local frac = mc.dead and 0 or max(0, min(1, (mc.life or ms.maxLife) / ms.maxLife))
            o.merc.life:SetWidth(max(1, 32 * frac))
            if mc.dead then o.merc.icon:SetVertexColor(0.35, 0.2, 0.2) else o.merc.icon:SetVertexColor(1, 1, 1) end
            if frac < 0.3 then o.merc.life:SetVertexColor(0.9, 0.25, 0.2) else o.merc.life:SetVertexColor(0.25, 0.85, 0.3) end
        else
            o.merc:Hide()
        end
    end

    -- Durability warnings.
    if G.dirty.hud or not self.duraT or G.time - self.duraT > 0.25 then
        self.duraT = G.time
        local n = 0
        for _, slot in ipairs(ns.EQUIP_SLOTS) do
            local it = G.char.equip[slot]
            if it and (Items.Broken(it) or Items.Worn(it)) and n < #o.dura.icons then
                n = n + 1
                local d = o.dura.icons[n]
                UI.SetIcon(d.icon, Items.Icon(it))
                if Items.Broken(it) then
                    d.icon:SetVertexColor(1, 0.15, 0.1)
                    d.back:SetVertexColor(1, 0.25, 0.2)
                else
                    d.icon:SetVertexColor(1, 0.85, 0.15)
                    d.back:SetVertexColor(1, 0.8, 0.25)
                end
                d.back:Show()
            end
        end
        for i = n + 1, #o.dura.icons do
            o.dura.icons[i].back:Hide()
            o.dura.icons[i].icon:Hide()
        end
    end

    -- Minimap.
    if self:MapMode() == 0 then
        o.mini:Hide()
    else
        o.mini:Show()
        self.miniT = (self.miniT or 0) - dt
        if (G.dirty.map or self.miniDirty) and self.miniT <= 0 then
            G.dirty.map = nil
            self.miniT = 0.4
            self:RefreshMinimap()
        end
        local dots = o.mini.dots
        pbegin(dots)
        local function dot(x, y, size, r, g, bb)
            local t = pget(dots)
            if t.curFile ~= WHITE then t.curFile = WHITE; t:SetTexture(WHITE) end
            t:SetVertexColor(r, g, bb, 1)
            t:SetSize(size, size)
            local mx, my = self:MiniPos(x, y)
            t:SetPoint("TOPLEFT", o.mini, "TOPLEFT", mx - size / 2, -(my - size / 2))
            t:Show()
        end
        for _, ob in ipairs(zone.objects) do
            if zone.map:isExplored(floor(ob.x), floor(ob.y)) and not ob.used then
                if ob.kind == "exit" or ob.kind == "waygate" or ob.kind == "portal" then
                    dot(ob.x, ob.y, 5, 0.3, 0.7, 1)
                elseif ob.kind == "chest" then
                    dot(ob.x, ob.y, 4, 1, 0.8, 0.2)
                elseif ob.kind == "shrine" then
                    dot(ob.x, ob.y, 5, 1, 1, 0.7)
                elseif ob.kind == "herocorpse" then
                    dot(ob.x, ob.y, 5, 1, 0.45, 0.3)
                elseif ns.TOWNSFOLK[ob.kind] or ob.kind == "stash" then
                    dot(ob.x, ob.y, 4, 0.3, 1, 0.3)
                end
            end
        end
        for _, m in ipairs(zone.monsters) do
            if not m.dead and m.awake and m.rarity >= 2 then dot(m.x, m.y, 4, 1, 0.3, 0.2) end
        end
        dot(p.x, p.y, 5, 1, 1, 1)
        pend(dots)
        -- Laid over the view, the ways out are named.
        local labels = o.mini.labels
        pbegin(labels)
        if self:MapMode() == 2 then
            for _, ob in ipairs(zone.objects) do
                if (ob.kind == "exit" or ob.kind == "waygate" or ob.kind == "portal" or ob.kind == "stash"
                    or ns.TOWNSFOLK[ob.kind] or ob.kind == "herocorpse") and zone.map:isExplored(floor(ob.x), floor(ob.y)) then
                    local fs = pget(labels)
                    local mx, my = self:MiniPos(ob.x, ob.y)
                    fs:SetText(T(ob.name))
                    fs:SetTextColor(0.6, 0.85, 1, 0.9)
                    fs:SetPoint("CENTER", o.mini, "TOPLEFT", mx, -(my - 10))
                    fs:Show()
                end
            end
        end
        pend(labels)
    end

    if p.dead then
        o.dead:Show()
        o.dead.btn.label:SetText(G.char.fallen and ns.tr("영웅 선택으로", "Back to the heroes") or ns.tr("마을에서 부활", "Revive in town"))
    else
        o.dead:Hide()
    end
end

---------------------------------------------------------------------------
-- HUD
---------------------------------------------------------------------------
local SLOT_KEYS = { "k_lmb", "k_rmb", "k_q", "k_w", "k_e", "k_r" }

-- The key that works a socket, as a small key cap on its corner.
local function keyCap(b, icon)
    local t = UI.Icon(b, 18, "OVERLAY")
    t:SetPoint("TOPLEFT", b, "TOPLEFT", -3, 4)
    UI.SetIcon(t, icon)
    return t
end

local function skillTip(id)
    local s = SKILLS[id]
    if not s then return nil end
    local char = G.char
    local rank = G:SkillRank(id)
    local lines = { { T(s.name), 1, 0.85, 0.4 } }
    if not s.basic then
        local plus = ((char.skills[id] or 0) > 0) and G.player.st.plusSkills or 0
        lines[#lines + 1] = { ns.tr("단계 ", "Rank ") .. (char.skills[id] or 0)
            .. ((plus > 0) and (" |cff60b0ff+" .. plus .. "|r") or "") .. " / " .. s.maxRank, 0.8, 0.8, 0.8 }
    end
    lines[#lines + 1] = { T(s.desc), 1, 1, 1 }
    local r = max(1, rank)
    local syn = G:SkillSynergy(s)
    if s.mult then
        lines[#lines + 1] = { ns.tr("무기 피해의 ", "Weapon damage: ") .. floor(s.mult(r) * syn * 100 + 0.5) .. "%"
            .. ((s.hits and s.hits > 1) and (" x " .. s.hits) or ""), 0.6, 1, 0.6 }
    end
    if s.count then
        lines[#lines + 1] = { ns.tr("개수 ", "Count ") .. s.count(r), 0.6, 1, 0.6 }
    end
    if s.vuln then lines[#lines + 1] = { ns.tr("적이 받는 피해 +", "Enemies take +") .. floor(s.vuln(r)) .. "%", 0.6, 1, 0.6 } end
    if s.weak then lines[#lines + 1] = { ns.tr("적이 주는 피해 -", "Enemies deal -") .. floor(min(75, s.weak(r))) .. "%", 0.6, 1, 0.6 } end
    if s.stun then
        local v = (type(s.stun) == "function") and s.stun(r) or s.stun
        lines[#lines + 1] = { ns.tr("기절 ", "Stun ") .. string.format("%.1f", v) .. ns.tr("초", "s"), 0.6, 1, 0.6 }
    end
    if s.dur then lines[#lines + 1] = { ns.tr("지속 ", "Lasts ") .. s.dur .. ns.tr("초", "s"), 0.8, 0.8, 0.8 } end
    if s.mana and s.mana(r) > 0 then
        lines[#lines + 1] = { ns.tr("마나 ", "Mana ") .. string.format("%.1f", s.mana(r)), 0.5, 0.7, 1 }
    end
    local cd = G:SkillCooldown(s, r)
    if cd > 0 then
        lines[#lines + 1] = { ns.tr("재사용 대기시간 ", "Cooldown ") .. string.format("%.1f", cd) .. ns.tr("초", "s"), 0.8, 0.8, 0.8 }
    end
    if s.req and s.req > 1 then
        local ok = char.level >= s.req
        lines[#lines + 1] = { ns.tr("필요 레벨 ", "Requires level ") .. s.req, ok and 0.7 or 1, ok and 0.7 or 0.35, ok and 0.7 or 0.3 }
    end
    if s.pre then
        for _, pre in ipairs(s.pre) do
            local ok = (char.skills[pre] or 0) > 0
            lines[#lines + 1] = { ns.tr("선행 기술: ", "Requires: ") .. T(SKILLS[pre].name), ok and 0.7 or 1, ok and 0.7 or 0.35, ok and 0.7 or 0.3 }
        end
    end
    if s.syn then
        lines[#lines + 1] = { ns.tr("시너지 (찍은 단계마다 피해 증가)", "Synergies (more damage per point)"), 0.95, 0.8, 0.45 }
        local ids = {}
        for sid in pairs(s.syn) do ids[#ids + 1] = sid end
        table.sort(ids)
        for _, sid in ipairs(ids) do
            lines[#lines + 1] = { "  " .. T(SKILLS[sid].name) .. "  +" .. s.syn[sid] .. "%  (" .. (char.skills[sid] or 0) .. ")", 0.75, 0.85, 1 }
        end
    end
    return lines
end
UI.SkillTip = skillTip

-- The HUD art is laid out from the orb panel's source proportions: a band 129 px tall with an
-- orb 230 px across whose centre sits 115 px in from the corner and 14 px below the band's top.
local ART_K = HUD_H / 129
local ORB = 256 * ART_K         -- on-screen size of the orb layers' 256 px canvas
local ORB_C = 115 * ART_K       -- orb centre, from the HUD's bottom corner
local CUP_W = 230 * ART_K

local function makeOrb(hud, textHost, right, r, g, b)
    local o = {}
    local corner = right and "BOTTOMRIGHT" or "BOTTOMLEFT"
    local cx = right and -ORB_C or ORB_C
    local function layer(key, draw, sub)
        local t = hud:CreateTexture(nil, draw)
        t:SetTexture(File(key))
        t:SetSize(ORB, ORB)
        t:SetPoint("CENTER", hud, corner, cx, ORB_C)
        if sub then t:SetDrawLayer(draw, sub) end
        return t
    end
    o.back = layer("hud_orb_back", "BORDER")
    -- The liquid: cropped from the top through its texture coordinates as it drains.
    local function liquid(key, sub)
        local t = hud:CreateTexture(nil, "ARTWORK")
        t:SetTexture(File(key))
        t:SetDrawLayer("ARTWORK", sub)
        t:SetWidth(ORB)
        t:SetPoint("BOTTOM", hud, corner, cx, ORB_C - ORB / 2)
        return t
    end
    o.fill = liquid("hud_orb_fill0", 0)
    o.fill:SetVertexColor(r, g, b, 1)
    o.sheen = liquid("hud_orb_fill1", 1)
    o.sheen:SetBlendMode("ADD")
    o.sheen:SetVertexColor(r, g, b, 0.3)
    o.glass = layer("hud_orb_glass", "OVERLAY", 1)
    o.ring = layer("hud_orb_ring", "OVERLAY", 2)
    o.text = UI.Font(textHost, 11)
    o.text:SetPoint("CENTER", hud, corner, cx, ORB_C - 2)
    -- Hover area for exact numbers.
    o.hit = CreateFrame("Frame", nil, hud)
    o.hit:SetSize(ORB * 0.7, ORB * 0.7)
    o.hit:SetPoint("CENTER", hud, corner, cx, ORB_C)
    return o
end

local function setOrb(o, frac, pulse)
    frac = max(0, min(1, frac))
    if frac <= 0.002 then
        o.fill:Hide(); o.sheen:Hide()
        return
    end
    -- The liquid occupies rows 25..231 of the 256 px canvas.
    local top = (231 - 206 * frac) / 256
    local h = ORB * (1 - top)
    o.fill:SetTexCoord(0, 1, top, 1); o.fill:SetHeight(h); o.fill:Show()
    o.sheen:SetTexCoord(0, 1, top, 1); o.sheen:SetHeight(h); o.sheen:Show()
    o.sheen:SetAlpha(pulse)
end

function UI:CreateHUD()
    local f = self.frame
    local hud = CreateFrame("Frame", nil, f)
    self.hud = hud
    hud:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", EDGE, EDGE - 2)
    hud:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -EDGE, EDGE - 2)
    hud:SetHeight(HUD_H)
    hud:SetFrameLevel(self.overlay:GetFrameLevel() + 30)
    local textHost = CreateFrame("Frame", nil, hud)
    textHost:SetAllPoints(hud)
    textHost:SetFrameLevel(hud:GetFrameLevel() + 6)

    -- The bronze band: plain along its length, filigree where it meets the orbs, and a knot
    -- between the skills and what is drunk or read.
    local TV = 70 / 128
    local run = hud:CreateTexture(nil, "BACKGROUND")
    run:SetTexture(File("hud_run")); run:SetTexCoord(0.1, 0.9, 0, TV)
    run:SetPoint("BOTTOMLEFT", hud, "BOTTOMLEFT", 0, 0); run:SetPoint("TOPRIGHT", hud, "TOPRIGHT", 0, 0)
    local endW = 128 * HUD_H / 70
    local endL = hud:CreateTexture(nil, "BORDER")
    endL:SetTexture(File("hud_end")); endL:SetTexCoord(0, 1, 0, TV)
    endL:SetSize(endW, HUD_H); endL:SetPoint("BOTTOMLEFT", hud, "BOTTOMLEFT", CUP_W - 22, 0)
    local endR = hud:CreateTexture(nil, "BORDER")
    endR:SetTexture(File("hud_end")); endR:SetTexCoord(1, 0, 0, TV)
    endR:SetSize(endW, HUD_H); endR:SetPoint("BOTTOMRIGHT", hud, "BOTTOMRIGHT", -(CUP_W - 22), 0)
    hud.knot = hud:CreateTexture(nil, "BORDER")
    hud.knot:SetTexture(File("hud_knot")); hud.knot:SetTexCoord(0, 84 / 128, 0, TV)
    hud.knot:SetSize(84 * HUD_H / 70, HUD_H)

    hud.lifeOrb = makeOrb(hud, textHost, false, 0.86, 0.07, 0.05)
    hud.manaOrb = makeOrb(hud, textHost, true, 0.16, 0.34, 1.0)
    hud.lifeText, hud.manaText = hud.lifeOrb.text, hud.manaOrb.text
    hud.lifeOrb.hit:SetScript("OnEnter", function(self2)
        local p = G.player
        if p then UI.ShowTip(self2, { { ns.tr("생명력", "Life"), 1, 0.4, 0.35 },
            { floor(max(0, p.life)) .. " / " .. p.st.maxLife } }, "ANCHOR_TOP") end
    end)
    hud.lifeOrb.hit:SetScript("OnLeave", UI.HideTip)
    hud.manaOrb.hit:SetScript("OnEnter", function(self2)
        local p = G.player
        if p then UI.ShowTip(self2, { { ns.tr("마나", "Mana"), 0.45, 0.65, 1 },
            { floor(p.mana) .. " / " .. p.st.maxMana } }, "ANCHOR_TOP") end
    end)
    hud.manaOrb.hit:SetScript("OnLeave", UI.HideTip)

    -- Experience: a thin line along the top of the bar.
    hud.xpBg = UI.Solid(hud, "BORDER", 0, 0, 0, 0.85)
    hud.xpBg:SetPoint("TOPLEFT", hud, "TOPLEFT", CUP_W + 40, -4)
    hud.xpBg:SetPoint("TOPRIGHT", hud, "TOPRIGHT", -CUP_W - 40, -4)
    hud.xpBg:SetHeight(4)
    hud.xp = UI.Solid(hud, "ARTWORK", 0.92, 0.72, 0.25, 1)
    hud.xp:SetPoint("TOPLEFT", hud.xpBg, "TOPLEFT", 0, 0)
    hud.xp:SetHeight(4)
    -- Stamina: a pale line under the experience, as Diablo II's yellow bar; it reddens when spent.
    hud.stamBg = UI.Solid(hud, "BORDER", 0, 0, 0, 0.85)
    hud.stamBg:SetPoint("TOPLEFT", hud.xpBg, "BOTTOMLEFT", 0, 0)
    hud.stamBg:SetPoint("TOPRIGHT", hud.xpBg, "BOTTOMRIGHT", 0, 0)
    hud.stamBg:SetHeight(2)
    hud.stam = UI.Solid(hud, "ARTWORK", 0.95, 0.9, 0.55, 0.9)
    hud.stam:SetPoint("TOPLEFT", hud.stamBg, "TOPLEFT", 0, 0)
    hud.stam:SetHeight(2)

    -- Level and gold are not written on the bar (Diablo II keeps them off it too): the level shows
    -- over the experience line and in the character sheet, gold in the bags, at the merchant and
    -- at the stash.
    hud.xpHit = CreateFrame("Frame", nil, hud)
    hud.xpHit:SetPoint("TOPLEFT", hud.xpBg, "TOPLEFT", 0, 4)
    hud.xpHit:SetPoint("BOTTOMRIGHT", hud.xpBg, "BOTTOMRIGHT", 0, -4)
    hud.xpHit:EnableMouse(true)
    hud.xpHit:SetScript("OnEnter", function(self2)
        local c = G.char
        if not c then return end
        local lines
        if c.level >= ns.MAX_LEVEL then
            local need = max(1, G:RankNeed())
            lines = { { ns.tr("레벨 ", "Level ") .. c.level .. ns.tr("  ·  초월 등급 ", "  ·  Ascension rank ") .. c.rank, 0.75, 0.63, 1 },
                { ns.tr("다음 등급까지 ", "To the next rank: ") .. ns.comma(c.rankXp) .. " / " .. ns.comma(need)
                    .. string.format(" (%d%%)", floor(c.rankXp * 100 / need)) } }
        else
            local need = ns.XpForLevel(c.level)
            lines = { { ns.tr("레벨 ", "Level ") .. c.level, 1, 0.85, 0.5 },
                { ns.tr("경험치 ", "Experience ") .. ns.comma(floor(c.xp)) .. " / " .. ns.comma(need)
                    .. string.format(" (%d%%)", floor(c.xp * 100 / need)) },
                { ns.tr("다음 레벨까지 ", "To the next level: ") .. ns.comma(max(0, need - floor(c.xp))), 0.7, 0.7, 0.7 } }
        end
        UI.ShowTip(self2, lines, "ANCHOR_TOP")
    end)
    hud.xpHit:SetScript("OnLeave", UI.HideTip)

    -- Skill sockets, right after the band's left end piece.
    local SLOT, GAP = 42, 3
    local x0 = CUP_W - 22 + endW - 2
    hud.slots = {}
    for i = 1, 6 do
        local b = UI.Socket(hud, SLOT)
        b:SetPoint("LEFT", hud, "LEFT", x0 + (i - 1) * (SLOT + GAP), -3)
        b.dim = UI.Solid(b, "OVERLAY", 0, 0, 0, 0.7)
        b.dim:SetPoint("BOTTOMLEFT", b.icon, "BOTTOMLEFT", 0, 0)
        b.dim:SetWidth(floor(SLOT * 0.72))
        b.dim:SetHeight(1)
        b.dim:Hide()
        b.key = keyCap(b, SLOT_KEYS[i])
        b.cd = UI.Font(b, 13)
        b.cd:SetPoint("CENTER", b, "CENTER", 0, 0)
        b.index = i
        b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        b:SetScript("OnClick", function(self2, button)
            if button == "RightButton" then
                UI:OpenSlotPicker(self2.index, self2)
            else
                local id = G.char and G.char.slots[self2.index]
                if id then
                    local p = G.player
                    local m = G:NearestMonster(p.x, p.y, 10)
                    G:CmdSkill(id, m, m and m.x or p.x + p.fx * 3, m and m.y or p.y + p.fy * 3)
                else
                    UI:OpenSlotPicker(self2.index, self2)
                end
            end
        end)
        b:SetScript("OnEnter", function(self2)
            local id = G.char and G.char.slots[self2.index]
            local lines = id and skillTip(id) or { { ns.tr("빈 슬롯", "Empty slot"), 0.7, 0.7, 0.7 } }
            lines[#lines + 1] = { ns.tr("우클릭: 기술 지정", "Right-click: assign a skill"), 0.5, 0.8, 1 }
            UI.ShowTip(self2, lines, "ANCHOR_TOP")
        end)
        b:SetScript("OnLeave", UI.HideTip)
        hud.slots[i] = b
    end

    local function consumable(n, icon, key, tip, onClick)
        local b = UI.Socket(hud, SLOT)
        b:SetPoint("LEFT", hud, "LEFT", x0 + 6 * (SLOT + GAP) + 44 + (n - 1) * (SLOT + GAP), -3)
        UI.SetIcon(b.icon, icon)
        b.key = keyCap(b, key)
        b.count = UI.Font(b, 12)
        b.count:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -3, 3)
        b:RegisterForClicks("LeftButtonUp")
        b:SetScript("OnClick", onClick)
        b:SetScript("OnEnter", function(self2) UI.ShowTip(self2, { { tip } }, "ANCHOR_TOP") end)
        b:SetScript("OnLeave", UI.HideTip)
        return b
    end
    -- The rejuvenation slot takes the place of the iron knot that parted skills from potions.
    hud.knot:Hide()
    local cx0 = x0 + 6 * (SLOT + GAP) + 2
    local function at(b, n) b:ClearAllPoints(); b:SetPoint("LEFT", hud, "LEFT", cx0 + (n - 1) * (SLOT + GAP), -3) end
    hud.potLife = consumable(1, "potion_life", "k_1", ns.tr("생명 물약 (1)", "Life Potion (1)"), function() G:UsePotion("life") end)
    hud.potMana = consumable(2, "potion_mana", "k_2", ns.tr("마나 물약 (2)", "Mana Potion (2)"), function() G:UsePotion("mana") end)
    hud.potRejuv = consumable(3, "potion_rejuv", "k_3", "", function() G:UseRejuv() end)
    hud.potRejuv:SetScript("OnEnter", function(self2)
        local c = G.char
        UI.ShowTip(self2, {
            { ns.tr("활력 물약 (3)", "Rejuvenation (3)"), 0.8, 0.45, 1 },
            { ns.tr("활력 물약 ", "Rejuvenation ") .. (c.potions.rejuv or 0) .. ns.tr("개: 생명력·마나 35% 즉시", ": 35% life and mana at once") },
            { ns.tr("대량의 활력 물약 ", "Full rejuvenation ") .. (c.potions.full or 0) .. ns.tr("개: 생명력·마나 100% 즉시", ": all life and mana at once") },
            { ns.tr("생명력이나 마나가 30% 아래면 대량부터 마십니다. 상점에서는 팔지 않습니다.",
                "Below 30% life or mana a full one is drunk first. Merchants never sell them."), 0.6, 0.6, 0.6 },
        }, "ANCHOR_TOP")
    end)
    hud.recall = consumable(4, "recall", "k_t", "", function() G:CastRecall() end)
    hud.recall:SetScript("OnEnter", function(self2)
        local c = G.char
        UI.ShowTip(self2, {
            { ns.tr("마을로 귀환 (T)", "Recall to town (T)"), 0.55, 0.75, 1 },
            { ns.tr("마을 차원문 두루마리 ", "Town portal scrolls ") .. (c.scrolls.tp or 0) .. ns.tr("개", "") },
            { ns.tr("감정 두루마리 ", "Identify scrolls ") .. (c.scrolls.id or 0) .. ns.tr("개 (가방의 미확인 장비 우클릭)", " (right-click an unidentified item)") },
            { ns.tr("두루마리는 상점에서 팝니다. 없으면 6초 동안 귀환 의식을 치릅니다.",
                "Merchants sell scrolls. Without one the rite of return takes 6 seconds."), 0.6, 0.6, 0.6 },
        }, "ANCHOR_TOP")
    end)
    at(hud.potLife, 1); at(hud.potMana, 2); at(hud.potRejuv, 3); at(hud.recall, 4)

    -- Unspent points: a glowing button beside each orb, as Diablo II's "new stats" and "new skill"
    -- buttons; a click opens the sheet to spend them.
    local function pointsButton(icon, right, panel, tipKo, tipEn, field)
        local b = UI.Socket(hud, 34)
        if right then
            b:SetPoint("BOTTOMRIGHT", hud, "TOPRIGHT", -(CUP_W + 2), 2)
        else
            b:SetPoint("BOTTOMLEFT", hud, "TOPLEFT", CUP_W + 2, 2)
        end
        UI.SetIcon(b.icon, icon)
        b.glow = b:CreateTexture(nil, "OVERLAY")
        b.glow:SetTexture(File("ui_slot_on"))
        b.glow:SetAllPoints(b)
        b.glow:SetBlendMode("ADD")
        b.count = UI.Font(b, 12)
        b.count:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -2, 2)
        b.count:SetTextColor(0.6, 1, 0.6)
        b:RegisterForClicks("LeftButtonUp")
        b:SetScript("OnClick", function() UI:TogglePanel(panel) end)
        b:SetScript("OnEnter", function(self2)
            UI.ShowTip(self2, { { ns.tr(tipKo, tipEn) .. " " .. (G.char and G.char[field] or 0), 0.6, 1, 0.6 },
                { ns.tr("눌러서 나누기", "Click to spend them"), 0.7, 0.7, 0.7 } }, "ANCHOR_TOP")
        end)
        b:SetScript("OnLeave", UI.HideTip)
        b:Hide()
        return b
    end
    hud.statBtn = pointsButton("m_char", false, "char", "남은 능력치 점수", "Unspent attribute points", "statPts")
    hud.skillBtn = pointsButton("m_skills", true, "skills", "남은 기술 점수", "Unspent skill points", "skillPts")
end

function UI:UpdateHUD()
    local hud, p, char = self.hud, G.player, G.char
    local st = p.st
    local lifeFrac = max(0, p.life) / st.maxLife
    -- The sheen breathes slowly, and faster when life runs low.
    local slow = 0.22 + 0.08 * sin(self.clock * 1.6)
    local lifePulse = (lifeFrac < 0.3) and (0.35 + 0.3 * sin(self.clock * 9)) or slow
    setOrb(hud.lifeOrb, lifeFrac, lifePulse)
    setOrb(hud.manaOrb, max(0, p.mana) / st.maxMana, slow)
    hud.lifeText:SetText(floor(max(0, p.life)))
    hud.manaText:SetText(floor(p.mana))
    -- Past the level cap the bar shows progress to the next Ascension rank.
    local frac
    if char.level >= ns.MAX_LEVEL then
        frac = min(1, char.rankXp / max(1, G:RankNeed()))
        hud.xp:SetVertexColor(0.75, 0.63, 1, 1)         -- Ascension: the line turns violet
    else
        frac = char.xp / ns.XpForLevel(char.level)
        hud.xp:SetVertexColor(0.92, 0.72, 0.25, 1)
    end
    hud.xp:SetWidth(max(1, hud.xpBg:GetWidth() * min(1, frac)))
    local sfrac = (p.stamina or st.maxStamina) / st.maxStamina
    hud.stam:SetWidth(max(1, hud.stamBg:GetWidth() * min(1, sfrac)))
    if p.walking then hud.stam:SetVertexColor(0.9, 0.35, 0.25, 0.9) else hud.stam:SetVertexColor(0.95, 0.9, 0.55, 0.9) end
    for i = 1, 6 do
        local b = hud.slots[i]
        local id = char.slots[i]
        if id and SKILLS[id] then
            local s = SKILLS[id]
            if b.skillId ~= id then
                b.skillId = id
                UI.SetIcon(b.icon, id)
            end
            local cdLeft = (p.cds[id] or 0) - G.time
            local total = G:SkillCooldown(s, max(1, G:SkillRank(id)))
            if cdLeft > 0 and total > 0 then
                b.dim:SetHeight(max(1, b.icon:GetHeight() * min(1, cdLeft / total)))
                b.dim:Show()
                b.cd:SetText(string.format("%.0f", cdLeft + 0.5))
            else
                b.dim:Hide()
                b.cd:SetText("")
            end
            local rank = max(1, G:SkillRank(id))
            if p.mana < s.mana(rank) then b.icon:SetVertexColor(0.35, 0.4, 0.9) else b.icon:SetVertexColor(1, 1, 1) end
        else
            b.skillId = nil
            b.icon:Hide()
            b.dim:Hide()
            b.cd:SetText("")
        end
    end
    hud.potLife.count:SetText(char.potions.life)
    hud.potMana.count:SetText(char.potions.mana)
    -- Plain rejuvenations, and full ones after a plus; the picture is the full one's when only those are left.
    local rj, fu = char.potions.rejuv or 0, char.potions.full or 0
    hud.potRejuv.count:SetText((fu > 0) and (rj .. "+" .. fu) or rj)
    local pic = (rj == 0 and fu > 0) and "potion_full" or "potion_rejuv"
    if hud.potRejuv.pic ~= pic then hud.potRejuv.pic = pic; UI.SetIcon(hud.potRejuv.icon, pic) end
    hud.potRejuv.icon:SetVertexColor(1, 1, 1, (rj + fu > 0) and 1 or 0.35)
    local tp = char.scrolls and char.scrolls.tp or 0
    hud.recall.count:SetText(tp)
    hud.recall.icon:SetVertexColor(1, 1, 1, (tp > 0) and 1 or 0.35)
    local pulse = 0.45 + 0.35 * sin(self.clock * 4)
    for _, e in ipairs({ { hud.statBtn, char.statPts }, { hud.skillBtn, char.skillPts } }) do
        local b, n = e[1], e[2]
        if n > 0 then
            b:Show()
            b.count:SetText(n)
            b.glow:SetAlpha(pulse)
        else
            b:Hide()
        end
    end
end

---------------------------------------------------------------------------
-- Input
---------------------------------------------------------------------------
function UI:CursorWorld()
    local vp = self.viewport
    if not vp or not self.vw or not self.csx or not GetCursorPosition then return nil end
    local cx, cy = GetCursorPosition()
    local s = vp:GetEffectiveScale()
    cx, cy = cx / s, cy / s
    local left, top = vp:GetLeft(), vp:GetTop()
    if not left then return nil end
    local px, py = cx - left, top - cy
    if px < 0 or py < 0 or px > self.vw or py > self.vh then return nil end
    -- Pixel position on the world layer, then back to tile coordinates.
    local wpx, wpy = self.csx + px - self.vw / 2, self.csy + py - self.vh / 2
    self.curPX, self.curPY = wpx, wpy
    return wpx / self.TW + wpy / self.TH, wpy / self.TH - wpx / self.TW
end

function UI:UserActed()
    if Bot.enabled then Bot.pauseUntil = G.time + 4 end
end

function UI:LeftAction(wx, wy, fresh)
    local char = G.char
    local m = self.hover
    if fresh then self.heldTarget = m end
    local tgt = self.heldTarget
    if tgt and tgt.dead then tgt, self.heldTarget = nil, nil end
    if tgt then
        G:CmdSkill(char.slots[1] or CLASSES[char.class].basic, tgt, tgt.x, tgt.y)
    elseif IsShiftKeyDown and IsShiftKeyDown() then
        G:CmdSkill(char.slots[1] or CLASSES[char.class].basic, nil, wx, wy)
    elseif fresh and self.hoverDrop then
        G:CmdPickup(self.hoverDrop)
    elseif fresh and self.hoverObj then
        G:CmdInteract(self.hoverObj)
    elseif fresh or not G.player.intent or G.player.intent.kind == "move" then
        G:CmdMove(wx, wy)
    end
end

function UI:OnMouseDown(button)
    if not G.char or G.player.dead then return end
    local wx, wy = self:CursorWorld()
    if not wx then return end
    self:ClosePicker()
    self:UserActed()
    self.held = button
    self.heldT = 0
    if button == "LeftButton" then
        self:LeftAction(wx, wy, true)
    elseif button == "RightButton" then
        local id = G.char.slots[2] or G.char.slots[1]
        if id then G:CmdSkill(id, self.hover, wx, wy) end
    end
end

function UI:OnMouseUp(button)
    if self.held == button then self.held = nil end
    self.heldTarget = nil
end

function UI:HeldInput(dt)
    if not self.held or not G.char or G.player.dead then return end
    self.heldT = (self.heldT or 0) + dt
    if self.heldT < 0.12 then return end
    self.heldT = 0
    local wx, wy = self:CursorWorld()
    if not wx then return end
    self:UserActed()
    if self.held == "LeftButton" then
        self:LeftAction(wx, wy, false)
    elseif self.held == "RightButton" and not G.player.act then
        local id = G.char.slots[2] or G.char.slots[1]
        if id then G:CmdSkill(id, self.hover, wx, wy) end
    end
end

local KEY_SLOT = { Q = 3, W = 4, E = 5, R = 6 }
local KEY_PANEL = { C = "char", I = "inv", B = "inv", K = "skills", J = "quests", L = "quests", H = "help", U = "forge", O = "merc" }

function UI:OnKey(key)
    local handled = false
    if G.char then
        if KEY_SLOT[key] then
            local id = G.char.slots[KEY_SLOT[key]]
            if id then
                local wx, wy = self:CursorWorld()
                local p = G.player
                self:UserActed()
                G:CmdSkill(id, self.hover, wx or p.x + p.fx * 3, wy or p.y + p.fy * 3)
            end
            handled = true
        elseif key == "1" then G:UsePotion("life"); handled = true
        elseif key == "2" then G:UsePotion("mana"); handled = true
        elseif key == "3" then G:UseRejuv(); handled = true
        elseif key == "T" then self:UserActed(); G:CastRecall(); handled = true
        elseif key == "X" then G:SwapWeapons(); handled = true
        elseif key == "F" then self:ToggleBot(); handled = true
        elseif key == "M" or key == "TAB" then
            self:CycleMap()
            handled = true
        elseif key == "SPACE" then self:UserActed(); G:CmdStop(); handled = true
        elseif KEY_PANEL[key] then
            self:TogglePanel(KEY_PANEL[key])
            if key == "U" and self.panels.forge:IsShown() then self:ShowPanel("inv") end
            handled = true
        elseif key == "ESCAPE" then
            if self:CloseTopPanel() then handled = true end
        end
    end
    local f = self.frame
    if f.SetPropagateKeyboardInput and not (InCombatLockdown and InCombatLockdown()) then
        f:SetPropagateKeyboardInput(not handled)
    end
end

function UI:UpdateKeyboard()
    local f = self.frame
    local want = f:IsShown() and f:IsMouseOver() and AshenAbyssDB.keys ~= false
    if want ~= self.kbd and not (InCombatLockdown and InCombatLockdown()) then
        self.kbd = want
        f:EnableKeyboard(want)
    end
end

---------------------------------------------------------------------------
-- Driver
---------------------------------------------------------------------------
local acc = 0
local function onUpdate(_, elapsed)
    local f = UI.frame
    local visible = f and f:IsShown()
    -- The window has to lay itself out even before a hero exists (start screen).
    if visible and UI.layoutDirty then UI:Layout() end
    if not G.char then return end
    if not visible and not (Bot.enabled and AshenAbyssDB.background ~= false) then return end
    if elapsed > 0.25 then elapsed = 0.25 end
    acc = acc + elapsed          -- the game runs at one speed only, as the genre does
    local steps = 0
    while acc >= STEP and steps < 12 do
        acc = acc - STEP
        steps = steps + 1
        G:Update(STEP)
    end
    if acc > STEP * 4 then acc = 0 end
    if visible then
        UI:UpdateKeyboard()
        UI:HeldInput(elapsed)
        UI:Render(elapsed)
    else
        if #G.fx > 0 then G.fx = {} end
    end
end

local function initDB()
    AshenAbyssDB = AshenAbyssDB or {}
    local db = AshenAbyssDB
    db.version = 1
    db.chars = db.chars or {}
    db.vault = db.vault or {}       -- stash shared by every hero
    db.window = db.window or {}
    db.bot = db.bot or {}
    for k, v in pairs(Bot.defaults) do
        if db.bot[k] == nil then db.bot[k] = v end
    end
    Bot.opts = db.bot
    db.speed = nil               -- (a game-speed setting existed once; it is gone)
    G.hasUI = true
end

function UI:StartChar(index)
    if self.HideTitle then self:HideTitle() end
    local db = AshenAbyssDB
    local char = db.chars[index]
    if not char or char.fallen then return end
    db.current = index
    Bot:SetEnabled(false)
    G.vault = db.vault
    -- Panels close before the game starts: a new hero's first step opens the prologue.
    if self.frame and self.CloseAllPanels then self:CloseAllPanels() end
    G:Start(G:Sanitize(char))
    self.camZone = nil
    if self.frame then self:UpdateBotButton() end
    G:Log(ns.tr("잿빛 심연에 오신 것을 환영합니다. 도움말: H 또는 ? 버튼",
        "Welcome to the Ashen Abyss. Press H or the ? button for help."), 1, 0.85, 0.4)
end

-- Opening the window before any hero is in play shows the title screen; Continue there picks up
-- the hero last played.
function UI:OpenStart()
    if G.char then return end
    ns.Sound.Music("title")
    if self.ShowTitle and self.title then
        self:ShowTitle()
    elseif self.ShowPanel then
        self:ShowPanel("start")
    end
end

local driver = CreateFrame("Frame", "AshenAbyssDriver", UIParent)
driver:RegisterEvent("ADDON_LOADED")
driver:RegisterEvent("PLAYER_REGEN_DISABLED")
driver:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" and arg1 == ns.ADDON then
        initDB()
        driver:SetScript("OnUpdate", onUpdate)
        print("|cffff8000" .. ns.tr("잿빛 심연", "Ashen Abyss") .. "|r " .. ns.VERSION .. " - "
            .. ns.tr("/abyss 를 입력해 게임 창을 여세요.", "type /abyss to open the game window."))
    elseif event == "PLAYER_REGEN_DISABLED" then
        local f = UI.frame
        if f and f.SetPropagateKeyboardInput then f:SetPropagateKeyboardInput(true) end
    end
end)

SLASH_ASHENABYSS1 = "/abyss"
SLASH_ASHENABYSS2 = "/ashenabyss"
SLASH_ASHENABYSS3 = "/심연"
SlashCmdList["ASHENABYSS"] = function(msg)
    msg = (msg or ""):lower()
    if msg == "auto" then
        UI:Create()
        if not G.char then
            -- Straight back to the hero last played, past the title screen.
            local d = AshenAbyssDB
            if d.current and d.chars[d.current] then UI:StartChar(d.current) else UI:OpenStart() end
        end
        UI:ToggleBot()
    elseif msg == "reset" then
        AshenAbyssDB.window = {}
        if UI.frame then
            UI.frame:ClearAllPoints()
            UI.frame:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
            UI.frame:SetSize(980, 680)
            UI.layoutDirty = true
        end
    else
        UI:Toggle()
    end
end
