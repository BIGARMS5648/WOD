-- Ashen Abyss: the game window, world rendering, HUD and input.
local ADDON, ns = ...
local G, Bot, Items, T, ART = ns.Game, ns.Bot, ns.Items, ns.T, ns.ART
local floor, ceil, min, max, sqrt, abs, sin = math.floor, math.ceil, math.min, math.max, math.sqrt, math.abs, math.sin
local SKILLS, CLASSES = ns.SKILLS, ns.CLASSES

local UI = { T = 40, cam = { x = 0, y = 0 }, panels = {}, fxList = {}, clock = 0 }
ns.UI = UI

local WHITE = "Interface\\Buttons\\WHITE8X8"
local FONT = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
local ICONS = "Interface\\Icons\\"
local MIN_W, MIN_H = 760, 540
local TITLE_H, HUD_H = 24, 62
local EDGE = 9          -- thickness of the window frame art
local SPRITE = 1.3      -- global size of character sprites relative to a tile
local STEP = 1 / 30

local function File(key) return ART.File(ART.tex[key]) end
UI.File = File

-- Ground look per zone: { texture, r, g, b } for floor, wall and pit.
local TILESETS = {
    town_coast = { floor = { "g_cobble", 0.9, 0.84, 0.72 },  wall = { "g_strata", 0.62, 0.46, 0.34 }, pit = { "g_slab", 0.25, 0.5, 0.7 } },
    shore      = { floor = { "g_rocks", 1.0, 0.9, 0.68 },    wall = { "g_slab", 0.5, 0.48, 0.46 },    pit = { "g_slab", 0.2, 0.5, 0.75 } },
    marsh      = { floor = { "g_rocks", 0.62, 0.76, 0.5 },   wall = { "g_cobble", 0.3, 0.4, 0.3 },    pit = { "g_slab", 0.2, 0.45, 0.4 } },
    grotto     = { floor = { "g_cobble", 0.62, 0.68, 0.8 },  wall = { "g_rocks", 0.3, 0.32, 0.42 },   pit = { "g_slab", 0.1, 0.2, 0.35 } },
    lighthouse = { floor = { "g_slab", 0.75, 0.82, 0.9 },    wall = { "g_cobble", 0.32, 0.38, 0.5 },  pit = { "g_slab", 0.1, 0.25, 0.4 } },
    town_snow  = { floor = { "g_cobble", 0.95, 0.97, 1.0 },  wall = { "g_strata", 0.55, 0.45, 0.4 },  pit = { "g_slab", 0.5, 0.75, 0.95 } },
    snow       = { floor = { "g_rocks", 1.0, 1.0, 1.0 },     wall = { "g_slab", 0.55, 0.65, 0.8 },    pit = { "g_slab", 0.45, 0.7, 0.95 } },
    ice        = { floor = { "g_slab", 0.85, 0.95, 1.0 },    wall = { "g_rocks", 0.5, 0.6, 0.75 },    pit = { "g_slab", 0.3, 0.6, 0.95 } },
    crystal    = { floor = { "g_cobble", 0.6, 0.85, 0.9 },   wall = { "g_slab", 0.3, 0.5, 0.6 },      pit = { "g_slab", 0.1, 0.3, 0.4 } },
    keep       = { floor = { "g_slab", 0.7, 0.8, 0.95 },     wall = { "g_cobble", 0.35, 0.42, 0.6 },  pit = { "g_slab", 0.2, 0.4, 0.7 } },
    town_moss  = { floor = { "g_cobble", 0.7, 0.85, 0.6 },   wall = { "g_strata", 0.4, 0.5, 0.3 },    pit = { "g_slab", 0.2, 0.5, 0.3 } },
    fungal     = { floor = { "g_rocks", 0.65, 0.8, 0.55 },   wall = { "g_slab", 0.35, 0.3, 0.45 },    pit = { "g_slab", 0.3, 0.2, 0.4 } },
    glow       = { floor = { "g_cobble", 0.5, 0.8, 0.7 },    wall = { "g_rocks", 0.2, 0.35, 0.35 },   pit = { "g_slab", 0.1, 0.4, 0.35 } },
    root       = { floor = { "g_slab", 0.72, 0.62, 0.46 },   wall = { "g_rocks", 0.35, 0.28, 0.2 },   pit = { "g_slab", 0.2, 0.25, 0.1 } },
    garden     = { floor = { "g_rocks", 0.75, 0.9, 0.5 },    wall = { "g_cobble", 0.35, 0.25, 0.4 },  pit = { "g_slab", 0.4, 0.6, 0.2 } },
    town_ash   = { floor = { "g_cobble", 0.75, 0.7, 0.68 },  wall = { "g_strata", 0.4, 0.3, 0.28 },   pit = { "g_slab", 0.9, 0.4, 0.15 } },
    cinder     = { floor = { "g_rocks", 0.72, 0.56, 0.5 },   wall = { "g_slab", 0.3, 0.22, 0.2 },     pit = { "g_slab", 0.95, 0.4, 0.1 } },
    obsidian   = { floor = { "g_slab", 0.5, 0.45, 0.6 },     wall = { "g_cobble", 0.2, 0.18, 0.28 },  pit = { "g_slab", 0.9, 0.35, 0.1 } },
    rift       = { floor = { "g_rocks", 0.55, 0.45, 0.75 },  wall = { "g_slab", 0.22, 0.15, 0.35 },   pit = { "g_slab", 0.4, 0.1, 0.6 } },
    altar      = { floor = { "g_slab", 0.75, 0.6, 0.5 },     wall = { "g_cobble", 0.3, 0.2, 0.2 },    pit = { "g_slab", 0.95, 0.5, 0.15 } },
}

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
    GameTooltip:SetOwner(owner, anchor or "ANCHOR_RIGHT")
    GameTooltip:ClearLines()
    for i, l in ipairs(lines) do
        GameTooltip:AddLine(l[1], l[2] or 1, l[3] or 1, l[4] or 1, i > 1)
    end
    GameTooltip:Show()
end

function UI.HideTip()
    GameTooltip:Hide()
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

local CAP = 0.156  -- width of the button art's end caps, as a texture fraction

local function skinButton(b, h)
    local file = File("ui_button")
    local cap = h * 0.62
    local l = b:CreateTexture(nil, "BACKGROUND")
    l:SetTexture(file); l:SetTexCoord(0, CAP, 0, 1); l:SetSize(cap, h); l:SetPoint("LEFT", b, "LEFT", 0, 0)
    local r = b:CreateTexture(nil, "BACKGROUND")
    r:SetTexture(file); r:SetTexCoord(1 - CAP, 1, 0, 1); r:SetSize(cap, h); r:SetPoint("RIGHT", b, "RIGHT", 0, 0)
    local m = b:CreateTexture(nil, "BACKGROUND")
    m:SetTexture(file); m:SetTexCoord(CAP, 1 - CAP, 0, 1)
    m:SetPoint("TOPLEFT", l, "TOPRIGHT", 0, 0); m:SetPoint("BOTTOMRIGHT", r, "BOTTOMLEFT", 0, 0)
    b.skin = { l, r, m }
end

function UI.TintButton(b, r, g, bl)
    UI.TintParts(b.skin, r, g, bl, 1)
end

function UI.Button(parent, w, h, text, onClick, tip)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(w, h)
    skinButton(b, h)
    b.hl = UI.Solid(b, "HIGHLIGHT", 1, 0.9, 0.6, 0.18)
    b.hl:SetPoint("TOPLEFT", b, "TOPLEFT", h * 0.3, -2)
    b.hl:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -h * 0.3, 2)
    b.label = UI.Font(b, 12)
    b.label:SetPoint("CENTER", b, "CENTER", 0, 0)
    b.label:SetText(text or "")
    b.label:SetTextColor(1, 0.92, 0.7)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:SetScript("OnClick", function(self, button)
        if self.disabled then return end
        if onClick then onClick(self, button) end
    end)
    b.tip = tip
    b:SetScript("OnEnter", function(self)
        local t = self.tip
        if type(t) == "function" then t = t(self) end
        if t then
            if type(t) == "string" then t = { { t } } end
            UI.ShowTip(self, t)
        end
    end)
    b:SetScript("OnLeave", UI.HideTip)
    return b
end

function UI.SetDisabled(b, disabled)
    disabled = disabled and true or false
    if b.disabled == disabled then return end
    b.disabled = disabled
    local file = File(disabled and "ui_button_off" or "ui_button")
    for i = 1, #b.skin do b.skin[i]:SetTexture(file) end
    b.label:SetTextColor(disabled and 0.5 or 1, disabled and 0.5 or 0.92, disabled and 0.45 or 0.7)
end

-- A square slot backed by the kit's framed tile.
function UI.SlotBg(b)
    local t = b:CreateTexture(nil, "BACKGROUND")
    t:SetTexture(File("ui_slot"))
    t:SetAllPoints(b)
    return t
end

function UI.Icon(parent, size, layer)
    local t = parent:CreateTexture(nil, layer or "ARTWORK")
    t:SetSize(size, size)
    t:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    return t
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
    f.skin = UI.NineSlice(f, "ui_panel", 18, "BACKGROUND")
    f.skin.mid:SetVertexColor(0.5, 0.5, 0.5, 1)

    -- Title bar (drag to move).
    local title = CreateFrame("Frame", nil, f)
    self.titleBar = title
    title:SetPoint("TOPLEFT", f, "TOPLEFT", EDGE, -EDGE)
    title:SetPoint("TOPRIGHT", f, "TOPRIGHT", -EDGE, -EDGE)
    title:SetHeight(TITLE_H)
    title:EnableMouse(true)
    title:SetScript("OnMouseDown", function() f:StartMoving() end)
    title:SetScript("OnMouseUp", function() f:StopMovingOrSizing(); saveWindow() end)
    title.text = UI.Font(title, 14)
    title.text:SetPoint("LEFT", title, "LEFT", 10, 0)
    title.text:SetText("|cffff8000" .. ns.tr("잿빛 심연", "Ashen Abyss") .. "|r")
    local close = UI.Button(title, 30, 20, "X", function() f:Hide() end, ns.tr("닫기", "Close"))
    close:SetPoint("RIGHT", title, "RIGHT", -4, 0)
    self.autoBtn = UI.Button(title, 118, 20, "", function() UI:ToggleBot() end,
        ns.tr("자동사냥 켜기/끄기 (F)", "Toggle auto-play (F)"))
    self.autoBtn:SetPoint("RIGHT", close, "LEFT", -6, 0)
    self.speedBtn = UI.Button(title, 52, 20, "x1", function() UI:CycleSpeed() end,
        ns.tr("게임 속도", "Game speed"))
    self.speedBtn:SetPoint("RIGHT", self.autoBtn, "LEFT", -6, 0)
    local help = UI.Button(title, 30, 20, "?", function() UI:TogglePanel("help") end, ns.tr("도움말 (H)", "Help (H)"))
    help:SetPoint("RIGHT", self.speedBtn, "LEFT", -6, 0)
    -- Panel buttons.
    local menu = {
        { "auto", ns.tr("자동설정", "Auto"), ns.tr("자동사냥 설정", "Auto-play settings") },
        { "quests", ns.tr("퀘스트", "Quests"), ns.tr("퀘스트 (J)", "Quests (J)") },
        { "skills", ns.tr("기술", "Skills"), ns.tr("기술 (K)", "Skills (K)") },
        { "inv", ns.tr("가방", "Bags"), ns.tr("가방과 장비 (I)", "Bags and gear (I)") },
        { "char", ns.tr("캐릭터", "Hero"), ns.tr("캐릭터 (C)", "Character (C)") },
    }
    local prev = help
    for _, m in ipairs(menu) do
        local mb = UI.Button(title, 66, 20, m[2], function() UI:TogglePanel(m[1]) end, m[3])
        mb:SetPoint("RIGHT", prev, "LEFT", -4, 0)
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
    local gripTex = f:CreateTexture(nil, "OVERLAY")
    gripTex:SetTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    gripTex:SetSize(16, 16)
    gripTex:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -3, 3)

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
    local worldText = CreateFrame("Frame", nil, vp)
    self.worldText = worldText
    worldText:SetAllPoints(world)
    worldText:SetFrameLevel(world:GetFrameLevel() + 3)

    local shade = CreateFrame("Frame", nil, vp)
    self.shade = shade
    shade:SetAllPoints(vp)
    shade:SetFrameLevel(world:GetFrameLevel() + 5)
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
        t:SetVertexColor(0, 0, 0, 0.55)
        t:SetPoint(c[1], shade, c[1], 0, 0)
        t:SetPoint(c[2], shade, c[2], 0, 0)
        shade.bands[i] = t
    end

    local over = CreateFrame("Frame", nil, vp)
    self.overlay = over
    over:SetAllPoints(vp)
    over:SetFrameLevel(world:GetFrameLevel() + 8)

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
    local T = self.T
    self.cols, self.rows = ceil(self.vw / T) + 2, ceil(self.vh / T) + 2
    local need = self.cols * self.rows
    for i = #self.tiles + 1, need do
        local g = self.world:CreateTexture(nil, "BACKGROUND")
        local s = self.world:CreateTexture(nil, "BORDER")
        s:SetTexture(File("glow"))
        s:SetTexCoord(0.47, 0.53, 0.5, 1.0)
        self.tiles[i] = { g = g, s = s }
    end
    for i = need + 1, #self.tiles do
        self.tiles[i].g:Hide(); self.tiles[i].s:Hide()
    end
    local bands = self.shade.bands
    bands[1]:SetHeight(self.vh * 0.34); bands[2]:SetHeight(self.vh * 0.34)
    bands[3]:SetWidth(self.vw * 0.3); bands[4]:SetWidth(self.vw * 0.3)
    self.tx0 = nil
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
        b.label:SetText("|cff40ff40" .. ns.tr("자동사냥 ON", "AUTO ON") .. "|r")
        UI.TintButton(b, 0.55, 1, 0.55)
    else
        b.label:SetText(ns.tr("자동사냥 OFF", "AUTO OFF"))
        UI.TintButton(b, 1, 1, 1)
    end
    self.speedBtn.label:SetText("x" .. (G.speed or 1))
end

function UI:ToggleBot()
    if not G.char then return end
    Bot:SetEnabled(not Bot.enabled)
    AshenAbyssDB.botOn = Bot.enabled
    self:UpdateBotButton()
    G:Log(Bot.enabled and ns.tr("자동사냥을 시작합니다.", "Auto-play enabled.")
        or ns.tr("자동사냥을 멈춥니다.", "Auto-play disabled."), 0.5, 1, 0.5)
end

function UI:CycleSpeed()
    local s = (G.speed or 1) + 1
    if s > 4 then s = 1 end
    G.speed = s
    AshenAbyssDB.speed = s
    self:UpdateBotButton()
end

---------------------------------------------------------------------------
-- Pools and world drawing primitives
---------------------------------------------------------------------------
function UI:CreatePools()
    local world, text = self.world, self.worldText
    self.tiles = {}
    self.pDecal = Pool(function() return world:CreateTexture(nil, "BORDER") end)
    self.pSprite = Pool(function() return world:CreateTexture(nil, "ARTWORK") end)
    self.pFx = Pool(function() return world:CreateTexture(nil, "OVERLAY") end)
    self.pBar = Pool(function() return text:CreateTexture(nil, "ARTWORK") end)
    self.pText = Pool(function()
        local fs = text:CreateFontString(nil, "OVERLAY")
        fs:SetFont(FONT, 12, "OUTLINE")
        return fs
    end)
    self.pLabelBg = Pool(function() return text:CreateTexture(nil, "BACKGROUND") end)
    self.pLine = Pool(function()
        if world.CreateLine then
            local l = world:CreateLine(nil, "OVERLAY")
            l:SetTexture(File("beam"))
            if l.SetBlendMode then l:SetBlendMode("ADD") end
            return l
        end
        return world:CreateTexture(nil, "OVERLAY")
    end)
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

-- One animated sprite frame. Returns the texture and its on-screen size.
function UI:DrawSprite(key, row, frame, x, y, scale, r, g, b, a, sub)
    local A = ART.sprites[key]
    if not A then return end
    local t = pget(self.pSprite)
    setFile(t, ART.File(A.file))
    local idx = row * 14 + frame
    local col = idx % A.cols
    local rw = (idx - col) / A.cols
    local l, tp = (col * A.cw + 1) / A.W, (rw * A.ch + 1) / A.H
    t:SetTexCoord(l, l + A.sw / A.W, tp, tp + A.sh / A.H)
    local T = self.T
    local w, h = A.tw * T * scale * SPRITE, A.th * T * scale * SPRITE
    t:SetSize(w, h)
    t:SetPoint("TOPLEFT", self.world, "TOPLEFT", x * T - A.ax * w, -(y * T - A.ay * h))
    t:SetVertexColor(r, g, b, a or 1)
    t:SetDrawLayer("ARTWORK", sub or 0)
    t:Show()
    return t, w, h
end

-- A single tinted texture centred on a world point (size in tiles).
function UI:DrawPart(pool, key, x, y, size, rot, r, g, b, a, blend, sub)
    local t = pget(pool)
    setFile(t, File(key))
    t:SetTexCoord(0, 1, 0, 1)
    setBlend(t, blend or "ADD")
    setRot(t, rot)
    local T = self.T
    local s = size * T
    t:SetSize(s, s)
    t:SetPoint("TOPLEFT", self.world, "TOPLEFT", x * T - s / 2, -(y * T - s / 2))
    t:SetVertexColor(r or 1, g or 1, b or 1, a or 1)
    if sub then t:SetDrawLayer(pool == self.pDecal and "BORDER" or "OVERLAY", sub) end
    t:Show()
    return t
end

-- One frame of a 4x4 flipbook centred on a world point.
function UI:DrawFlip(pool, key, frame, x, y, size, r, g, b, a, blend)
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
    local T = self.T
    local s = size * T
    t:SetSize(s, s)
    t:SetPoint("TOPLEFT", self.world, "TOPLEFT", x * T - s / 2, -(y * T - s / 2))
    t:SetVertexColor(r or 1, g or 1, b or 1, a or 1)
    t:Show()
    return t
end

function UI:DrawText(x, y, text, size, r, g, b, a)
    local fs = pget(self.pText)
    if fs.curSize ~= size then
        fs.curSize = size
        fs:SetFont(FONT, size, "OUTLINE")
    end
    fs:SetText(text)
    fs:SetTextColor(r or 1, g or 1, b or 1, a or 1)
    local T = self.T
    fs:SetPoint("CENTER", self.world, "TOPLEFT", x * T, -y * T)
    fs:Show()
    return fs
end

function UI:DrawBar(x, y, w, h, frac, r, g, b)
    local T = self.T
    local bg = pget(self.pBar)
    setFile(bg, WHITE)
    bg:SetVertexColor(0, 0, 0, 0.75)
    bg:SetSize(w + 2, h + 2)
    bg:SetPoint("TOPLEFT", self.world, "TOPLEFT", x * T - w / 2 - 1, -(y * T) + 1)
    bg:SetDrawLayer("ARTWORK", 0)
    bg:Show()
    local fill = pget(self.pBar)
    setFile(fill, WHITE)
    fill:SetVertexColor(r, g, b, 1)
    fill:SetSize(max(0.5, w * max(0, min(1, frac))), h)
    fill:SetPoint("TOPLEFT", self.world, "TOPLEFT", x * T - w / 2, -(y * T))
    fill:SetDrawLayer("ARTWORK", 1)
    fill:Show()
end

---------------------------------------------------------------------------
-- Tiles
---------------------------------------------------------------------------
function UI:RefreshTiles()
    local zone = G.zone
    local map = zone.map
    local T, cam = self.T, self.cam
    local tx0 = floor(cam.x - self.vw / 2 / T) - 1
    local ty0 = floor(cam.y - self.vh / 2 / T) - 1
    if tx0 == self.tx0 and ty0 == self.ty0 and not G.dirty.view and self.tileZone == zone then return end
    self.tx0, self.ty0, self.tileZone = tx0, ty0, zone
    G.dirty.view = nil
    local ts = TILESETS[zone.tiles] or TILESETS.grotto
    local w, h, tiles, explored, vis, stamp = map.w, map.h, map.tiles, map.explored, map.vis, map.visStamp
    local world = self.world
    local cols, rows = self.cols, self.rows
    local size = T + 0.6
    for j = 0, rows - 1 do
        local ty = ty0 + j
        for i = 0, cols - 1 do
            local tx = tx0 + i
            local cell = self.tiles[j * cols + i + 1]
            local g, s = cell.g, cell.s
            local idx = ty * w + tx + 1
            if tx < 0 or ty < 0 or tx >= w or ty >= h or not explored[idx] then
                g:Hide(); s:Hide()
            else
                local t = tiles[idx]
                local def = (t == 1) and ts.floor or ((t == 0) and ts.wall or ts.pit)
                setFile(g, File(def[1]))
                local u, v = (tx % 4) / 4, (ty % 4) / 4
                g:SetTexCoord(u, u + 0.25, v, v + 0.25)
                local lit = (vis[idx] == stamp) and 1 or 0.5
                local n = ((tx * 7919 + ty * 104729) % 23) / 23 * 0.12 + 0.94
                local k = lit * n
                if t == 0 then
                    local below = (ty + 1 < h) and tiles[idx + w] or 0
                    k = k * ((below ~= 0) and 1.25 or 0.72)
                end
                g:SetVertexColor(min(1, def[2] * k), min(1, def[3] * k), min(1, def[4] * k), 1)
                g:SetSize(size, size)
                g:SetPoint("TOPLEFT", world, "TOPLEFT", tx * T, -ty * T)
                g:Show()
                if t ~= 0 and ty > 0 and tiles[idx - w] == 0 then
                    s:SetSize(size, size * 0.8)
                    s:SetPoint("TOPLEFT", world, "TOPLEFT", tx * T, -ty * T)
                    s:SetVertexColor(0, 0, 0, lit * 0.9)
                    s:Show()
                else
                    s:Hide()
                end
            end
        end
    end
end

---------------------------------------------------------------------------
-- Frame rendering
---------------------------------------------------------------------------
local function animFrame(e, attackK)
    local a = e.anim
    if a == "run" then return 2 + floor(e.animT * 9) % 4 end
    if a == "attack" then return 6 + min(3, floor((attackK or min(0.999, e.animT / 0.45)) * 4)) end
    if a == "die" then return 10 + min(3, floor(e.animT * 7)) end
    return floor(e.animT * 1.6) % 2
end

local RARITY_AURA = { { 0.35, 0.6, 1 }, { 1, 0.75, 0.2 }, { 1, 0.3, 0.2 } }

local PROJ_LOOK = {
    arrow    = { part = "trace", size = 1.5, r = 1, g = 0.95, b = 0.8, glow = 0.5 },
    venom    = { part = "trace", size = 1.5, r = 0.5, g = 1, b = 0.3, glow = 0.8 },
    spark    = { flip = "fire_orb", size = 0.9, r = 1, g = 0.8, b = 0.5, glow = 0.9 },
    firebolt = { flip = "fire_orb", size = 1.5, r = 1, g = 1, b = 1, glow = 1.6 },
    fire_orb = { flip = "fire_orb", size = 1.2, r = 1, g = 0.9, b = 0.8, glow = 1.2 },
    ice      = { part = "star", size = 1.1, r = 0.55, g = 0.85, b = 1, glow = 1.1 },
}

function UI:Render(dt)
    local zone, p = G.zone, G.player
    if not zone or not p or not self.vw then return end
    local TS, cam, map = self.T, self.cam, zone.map
    self.clock = self.clock + dt
    local clock = self.clock

    -- Camera eases toward the player.
    if self.camZone ~= zone then
        self.camZone = zone
        cam.x, cam.y = p.x, p.y
        self.fxList = {}
        self.miniDirty = true
    else
        local k = min(1, dt * 10)
        cam.x, cam.y = cam.x + (p.x - cam.x) * k, cam.y + (p.y - 0.4 - cam.y) * k
    end
    self.world:SetPoint("TOPLEFT", self.viewport, "TOPLEFT", self.vw / 2 - cam.x * TS, -(self.vh / 2) + cam.y * TS)
    self:RefreshTiles()

    local halfW, halfH = self.vw / 2 / TS + 2, self.vh / 2 / TS + 3
    local topY = cam.y - halfH
    local function onScreen(x, y)
        return abs(x - cam.x) < halfW and abs(y - cam.y) < halfH
    end
    local function sub(y)
        local s = floor((y - topY) / (halfH * 2) * 15) - 7
        if s < -8 then s = -8 elseif s > 7 then s = 7 end
        return s
    end

    pbegin(self.pDecal); pbegin(self.pSprite); pbegin(self.pFx); pbegin(self.pBar)
    pbegin(self.pText); pbegin(self.pLabelBg); pbegin(self.pLine)

    -- Ground effects (telegraphs and lingering zones).
    for _, e in ipairs(zone.effects) do
        if onScreen(e.x, e.y) then
            local c = e.color or { 1, 0.4, 0.3 }
            if e.kind == "blast" then
                local k = 1 - max(0, e.t) / max(0.01, e.total)
                local pulse = 0.55 + 0.25 * sin(clock * 18)
                self:DrawPart(self.pDecal, "rune", e.x, e.y, e.r * 2.1, clock * 1.5, c[1], c[2], c[3], pulse, "ADD")
                self:DrawPart(self.pDecal, "glow", e.x, e.y, e.r * 2 * k, 0, c[1], c[2], c[3], 0.35, "ADD")
                if e.meteor then
                    local hgt = (1 - k) * 9
                    self:DrawFlip(self.pFx, "fire_big", floor(clock * 20) % 16, e.x + hgt * 0.35, e.y - hgt, 2.6, 1, 1, 1, 1)
                    self:DrawPart(self.pFx, "glow", e.x + hgt * 0.35, e.y - hgt, 4, 0, 1, 0.6, 0.2, 0.7)
                end
            elseif e.kind == "zone" then
                local left = e.untilT - G.time
                local a = min(1, left * 2) * 0.7
                self:DrawPart(self.pDecal, "rune2", e.x, e.y, e.r * 2.1, -clock * 0.6, c[1], c[2], c[3], a, "ADD")
                self:DrawPart(self.pDecal, "glow", e.x, e.y, e.r * 2, 0, c[1], c[2], c[3], 0.18, "ADD")
            end
        end
    end

    -- Objects.
    for _, o in ipairs(zone.objects) do
        if onScreen(o.x, o.y) and map:isExplored(floor(o.x), floor(o.y)) then
            if o.kind == "waygate" or o.kind == "exit" then
                local W = ART.objects.waygate
                local t = pget(self.pDecal)
                setFile(t, ART.File(W.file))
                setBlend(t, "BLEND"); setRot(t, 0)
                local fr = 1 + floor(clock * 6) % 4
                t:SetTexCoord(0, 1, fr * W.fh / W.H, (fr + 1) * W.fh / W.H)
                local w = 2.6 * TS
                t:SetSize(w, w / 2)
                t:SetPoint("TOPLEFT", self.world, "TOPLEFT", o.x * TS - w / 2, -(o.y * TS - w / 4))
                if o.kind == "exit" and o.back then t:SetVertexColor(1, 0.8, 0.6, 1) else t:SetVertexColor(1, 1, 1, 1) end
                t:Show()
                if o.kind == "waygate" then
                    self:DrawFlip(self.pFx, "portal", floor(clock * 14) % 16, o.x, o.y - 0.9, 2.2, 1, 1, 1, 0.9)
                end
                self:DrawText(o.x, o.y - ((o.kind == "waygate") and 2.3 or 1.0), T(o.name), 11, 0.6, 0.85, 1)
            elseif o.kind == "portal" then
                self:DrawFlip(self.pFx, "portal_gold", floor(clock * 14) % 16, o.x, o.y - 0.8, 2.6)
                self:DrawPart(self.pDecal, "ringsoft", o.x, o.y, 1.8, 0, 1, 0.8, 0.3, 0.7, "ADD")
                self:DrawText(o.x, o.y - 2.2, T(o.name), 11, 1, 0.85, 0.4)
            elseif o.kind == "chest" then
                if not o.used then
                    local c = o.quest and { 1, 0.8, 0.2 } or { 0.9, 0.75, 0.5 }
                    self:DrawPart(self.pDecal, "glow", o.x, o.y, 1.6, 0, c[1], c[2], c[3], 0.35, "ADD")
                    self:DrawPart(self.pDecal, "glow", o.x, o.y + 0.1, 1.5, 0, 0, 0, 0, 0.5, "BLEND")
                    local t = pget(self.pSprite)
                    setFile(t, ART.File(ART.objects.chest.file))
                    t:SetTexCoord(0, 1, 0, 1)
                    local s = TS * 1.25
                    t:SetSize(s, s)
                    t:SetPoint("TOPLEFT", self.world, "TOPLEFT", o.x * TS - s / 2, -(o.y * TS - s * 0.82))
                    if o.quest then t:SetVertexColor(1, 0.9, 0.55, 1) else t:SetVertexColor(1, 1, 1, 1) end
                    t:SetDrawLayer("ARTWORK", sub(o.y))
                    t:Show()
                    self:DrawPart(self.pFx, "glint", o.x + 0.3, o.y - 0.75, 0.9 + 0.3 * sin(clock * 4), clock, c[1], c[2], c[3], 0.9)
                    self:DrawText(o.x, o.y - 1.45, T(o.name), 11, c[1], c[2], c[3])
                end
            elseif o.kind == "npc_quest" or o.kind == "npc_vendor" then
                local key = (o.kind == "npc_quest") and "cultist" or "hero_stalker"
                local r, g, b = 1, 1, 1
                if o.kind == "npc_quest" then r, g, b = 1, 0.92, 0.75 end
                self:DrawPart(self.pDecal, "glow", o.x, o.y, 1.3, 0, 0, 0, 0, 0.45, "BLEND")
                local _, _, nh = self:DrawSprite(key, 6, floor(clock * 1.4) % 2, o.x, o.y, 1, r, g, b, 1, sub(o.y))
                local head = (nh or TS * 2) / TS * 0.8
                self:DrawText(o.x, o.y - head - 0.2, T(o.name), 12, 1, 0.9, 0.5)
                local mark
                if o.kind == "npc_quest" then
                    for _, q in ipairs(ns.ACTS[zone.act].quests) do
                        local st = G:QuestState(q.id)
                        if st == 2 then mark = "?" elseif st == 0 and G:QuestAvailable(q.id) and not mark then mark = "!" end
                    end
                end
                if mark then
                    self:DrawText(o.x, o.y - head - 0.75 + 0.1 * sin(clock * 4), mark, 22, 1, 0.85, 0.1)
                end
            end
        end
    end

    -- Monsters.
    local hover = self.hover
    for _, m in ipairs(zone.monsters) do
        if onScreen(m.x, m.y) and map:isVisible(floor(m.x), floor(m.y)) then
            local tint = m.tint
            local r, g, b = 1, 1, 1
            if tint then r, g, b = tint[1], tint[2], tint[3] end
            local a = 1
            if m.dead then
                a = max(0, 1 - (m.deadT - 2.5) / 1.5)
            else
                if m.hitFlash > 0 then r, g, b = 1, 0.45, 0.4 end
                if m.chillUntil > G.time then r, g, b = r * 0.6, g * 0.8, b end
                if m.rarity > 0 then
                    local c = RARITY_AURA[m.rarity]
                    self:DrawFlip(self.pDecal, "ring", floor(clock * 12) % 16, m.x, m.y, m.r * 5.5, c[1], c[2], c[3], 0.8)
                end
                if m == hover then
                    self:DrawPart(self.pDecal, "ring", m.x, m.y, m.r * 3.6, 0, 1, 0.3, 0.2, 0.9, "ADD")
                end
            end
            local k
            if m.anim == "attack" then k = min(0.999, m.animT / max(0.2, m.atkTime * 0.7)) end
            local _, sw, sh = self:DrawSprite(m.sprite, m.face, animFrame(m, k), m.x, m.y, m.scale, r, g, b, a, sub(m.y))
            if not m.dead and sh then
                local top = m.y - (sh / TS) * 0.78
                if m.life < m.maxLife or m.rarity > 0 then
                    local c = (m.rarity > 0) and RARITY_AURA[m.rarity] or { 0.85, 0.15, 0.1 }
                    self:DrawBar(m.x, top, (m.rarity == 3) and 90 or 40, (m.rarity == 3) and 6 or 4, m.life / m.maxLife, c[1], c[2], c[3])
                end
                if m.rarity > 0 then
                    local c = RARITY_AURA[m.rarity]
                    self:DrawText(m.x, top - 0.28, T(m.name), (m.rarity == 3) and 13 or 11, c[1], c[2], c[3])
                end
                if m.poison then self:DrawPart(self.pFx, "smoke", m.x, m.y - 0.8, 0.9, clock, 0.4, 1, 0.3, 0.5) end
                if m.stunUntil > G.time then self:DrawPart(self.pFx, "glint2", m.x, top - 0.1, 0.7, clock * 4, 1, 1, 0.5, 1) end
            end
        end
    end

    -- Player.
    if not p.dead or true then
        local r, g, b = 1, 1, 1
        if p.hitFlash > 0 then r, g, b = 1, 0.4, 0.35 end
        if p.chillUntil > G.time then r, g, b = r * 0.6, g * 0.8, b end
        if p.poison then r, g, b = r * 0.7, g, b * 0.6 end
        self:DrawPart(self.pDecal, "light", p.x, p.y - 0.3, 5.5, 0, 1, 0.9, 0.7, 0.16, "ADD")
        for id in pairs(p.buffs) do
            local c = (id == "s_veil") and { 0.6, 0.5, 1 } or { 1, 0.8, 0.3 }
            self:DrawFlip(self.pDecal, "ring", floor(clock * 14) % 16, p.x, p.y, 2.4, c[1], c[2], c[3], 0.9)
        end
        local k
        if p.act and p.act.dur then k = min(0.999, p.act.t / p.act.dur) end
        self:DrawSprite(p.sprite, p.face, animFrame(p, k), p.x, p.y, 1.1, r, g, b, 1, sub(p.y))
    end

    -- Drops.
    local showAll = IsAltKeyDown and IsAltKeyDown()
    for _, d in ipairs(zone.drops) do
        if onScreen(d.x, d.y) and map:isExplored(floor(d.x), floor(d.y)) then
            local text, r, g, b, rar = nil, 1, 1, 1, 1
            if d.gold then
                text, r, g, b = ns.comma(d.gold) .. ns.tr(" 금화", " gold"), 1, 0.85, 0.2
                self:DrawPart(self.pFx, "glint", d.x, d.y - 0.1, 0.5, clock * 2, 1, 0.85, 0.2, 0.9)
            elseif d.potion then
                if d.potion == "life" then
                    text, r, g, b = ns.tr("생명 물약", "Life Potion"), 1, 0.35, 0.35
                else
                    text, r, g, b = ns.tr("마나 물약", "Mana Potion"), 0.4, 0.6, 1
                end
                self:DrawPart(self.pFx, "glow", d.x, d.y - 0.1, 0.6, 0, r, g, b, 0.9)
            else
                rar = d.item.rarity
                local c = ns.RARITY[rar].color
                text, r, g, b = Items.Name(d.item), c[1], c[2], c[3]
                self:DrawPart(self.pFx, "glow", d.x, d.y - 0.1, 0.5 + rar * 0.12, 0, r, g, b, 0.8)
                if rar >= 3 then
                    local bob = 0.5 + 0.5 * sin(clock * 3 + d.uid)
                    local t = self:DrawPart(self.pFx, "trace", d.x, d.y - 1.6, 3.2, 0, r, g, b, 0.55 + 0.25 * bob)
                    t:SetSize(TS * 0.7, TS * 3.2)
                    t:SetPoint("TOPLEFT", self.world, "TOPLEFT", d.x * TS - TS * 0.35, -(d.y * TS - TS * 3.2))
                    self:DrawPart(self.pFx, "glint2", d.x, d.y - 0.2, 1.0 + 0.3 * bob, clock, r, g, b, 0.9)
                end
            end
            if rar >= 1 or showAll or d.gold or d.potion then
                local fs = self:DrawText(d.x, d.y - 0.55 - ((d.uid % 3) * 0.28), text, 11, r, g, b)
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
            if pr.side == 2 then r, g, b = c[1], c[2], c[3] end
            local y = pr.y - 0.8
            self:DrawPart(self.pFx, "glow", pr.x, y, look.glow * 1.4, 0, r, g, b, 0.75)
            if look.flip then
                self:DrawFlip(self.pFx, look.flip, floor(clock * 24 + pr.uid) % 16, pr.x, y, look.size, r, g, b, 1)
            else
                local rot = -math.atan2(pr.vy, pr.vx) - 1.5708
                self:DrawPart(self.pFx, look.part, pr.x, y, look.size, rot, r, g, b, 1)
            end
        end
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
            local ty = e.type
            if ty == "burst" then
                local c = e.color
                self:DrawFlip(self.pFx, e.key, floor(k * 16), x, y, e.size or 2, c and c[1], c and c[2], c and c[3], 1)
            elseif ty == "text" then
                local size = e.big and 17 or 12
                self:DrawText(x + ((e.big and 0.2) or 0), y - k * 1.3, e.text, size, e.r, e.g, e.b, 1 - k * k)
            elseif ty == "slash" then
                local rot = -math.atan2(e.dy, e.dx) + 1.5708
                self:DrawPart(self.pFx, "slash", x, y, (e.size or 2) * (0.8 + k * 0.5), rot, 1, 0.95, 0.85, 1 - k)
            elseif ty == "spin" then
                self:DrawPart(self.pFx, "twirl", x, y - 0.4, e.size, -e.t * 26, 1, 0.95, 0.8, 1 - k * 0.6)
                self:DrawPart(self.pFx, "twirl", x, y - 0.4, e.size * 0.7, -e.t * 34 + 2, 1, 0.8, 0.5, 1 - k)
                self:DrawFlip(self.pFx, "tornado", floor(k * 16), x, y - 1.2, e.size * 0.8, 1, 1, 1, 0.8 * (1 - k))
            elseif ty == "shock" then
                local c = e.color or { 1, 1, 1 }
                self:DrawPart(self.pDecal, "ring", x, y, e.size * (0.25 + 0.75 * k), 0, c[1], c[2], c[3], 1 - k, "ADD")
                self:DrawPart(self.pDecal, "scorch", x, y, e.size * 0.8, 0, c[1] * 0.3, c[2] * 0.3, c[3] * 0.3, 0.5 * (1 - k), "BLEND")
            elseif ty == "loop" then
                local c = e.color
                self:DrawFlip(self.pFx, e.key, floor(e.t * 16) % 16, x, y - 0.8, e.size or 2, c and c[1], c and c[2], c and c[3], min(1, (1 - k) * 3))
            elseif ty == "claw" then
                self:DrawPart(self.pFx, "claw", x, y, 1.5 + k * 0.4, 0, 1, 0.25, 0.2, 1 - k)
            elseif ty == "warn" then
                self:DrawText(x, y - 2.2, "!", 22, 1, 0.3, 0.2, 1)
            elseif ty == "beam" then
                local c = e.color or { 1, 1, 1 }
                local l = pget(self.pLine)
                if l.SetStartPoint then
                    l:SetStartPoint("TOPLEFT", self.world, e.x0 * TS, -e.y0 * TS)
                    l:SetEndPoint("TOPLEFT", self.world, e.x1 * TS, -e.y1 * TS)
                    l:SetThickness(TS * 0.9)
                    l:SetVertexColor(c[1], c[2], c[3], 1 - k)
                    l:Show()
                else
                    l:Hide()
                end
                for s = 0, 4 do
                    local f = s / 4
                    self:DrawPart(self.pFx, "elec", e.x0 + (e.x1 - e.x0) * f, e.y0 + (e.y1 - e.y0) * f, 1.1,
                        clock * 9 + s, c[1], c[2], c[3], 1 - k)
                end
            end
            i = i + 1
        end
    end

    pend(self.pDecal); pend(self.pSprite); pend(self.pFx); pend(self.pBar)
    pend(self.pText); pend(self.pLabelBg); pend(self.pLine)

    self:UpdateOverlay(dt)
    self:UpdateHUD(dt)
    if self.UpdatePanels then self:UpdatePanels() end
end

---------------------------------------------------------------------------
-- Overlay: zone banner, target bar, message log, minimap, death screen
---------------------------------------------------------------------------
function UI:CreateOverlay()
    local o = self.overlay
    o.banner = UI.Font(o, 26)
    o.banner:SetPoint("TOP", o, "TOP", 0, -70)
    o.bannerSub = UI.Font(o, 14)
    o.bannerSub:SetPoint("TOP", o.banner, "BOTTOM", 0, -4)
    o.bannerSub:SetTextColor(0.9, 0.85, 0.7)

    o.target = CreateFrame("Frame", nil, o)
    o.target:SetSize(260, 30)
    o.target:SetPoint("TOP", o, "TOP", 0, -8)
    o.target.bg = UI.Solid(o.target, "BACKGROUND", 0, 0, 0, 0.7)
    o.target.bg:SetAllPoints()
    o.target.fill = UI.Solid(o.target, "BORDER", 0.7, 0.12, 0.1, 1)
    o.target.fill:SetPoint("TOPLEFT", o.target, "TOPLEFT", 1, -1)
    o.target.fill:SetHeight(28)
    o.target.nameText = UI.Font(o.target, 12)
    o.target.nameText:SetPoint("CENTER", o.target, "CENTER", 0, 5)
    o.target.info = UI.Font(o.target, 10)
    o.target.info:SetPoint("CENTER", o.target, "CENTER", 0, -8)
    o.target.info:SetTextColor(0.9, 0.9, 0.9)
    UI.Border(o.target, 0.5, 0.42, 0.28, 1)
    o.target:Hide()

    o.zone = UI.Font(o, 12)
    o.zone:SetPoint("TOPLEFT", o, "TOPLEFT", 8, -8)
    o.zone:SetTextColor(0.95, 0.85, 0.6)
    o.zone:SetJustifyH("LEFT")
    o.status = UI.Font(o, 12)
    o.status:SetPoint("TOPLEFT", o, "TOPLEFT", 8, -26)
    o.status:SetTextColor(0.5, 1, 0.5)
    o.status:SetJustifyH("LEFT")

    o.log = {}
    for i = 1, 7 do
        local fs = UI.Font(o, 12)
        fs:SetPoint("BOTTOMLEFT", o, "BOTTOMLEFT", 8, 8 + (i - 1) * 15)
        fs:SetJustifyH("LEFT")
        o.log[i] = fs
    end

    local mini = CreateFrame("Frame", nil, o)
    o.mini = mini
    mini:SetSize(150, 150)
    mini:SetPoint("TOPRIGHT", o, "TOPRIGHT", -8, -8)
    mini.bg = UI.Solid(mini, "BACKGROUND", 0, 0, 0, 0.55)
    mini.bg:SetAllPoints()
    UI.Border(mini, 0.5, 0.42, 0.28, 0.9)
    mini.runs = Pool(function() return mini:CreateTexture(nil, "ARTWORK") end)
    mini:Hide()
    mini.dots = Pool(function() return mini:CreateTexture(nil, "OVERLAY") end)

    local dead = CreateFrame("Frame", nil, o)
    o.dead = dead
    dead:SetAllPoints(o)
    dead:SetFrameLevel(o:GetFrameLevel() + 2)
    dead.bg = UI.Solid(dead, "BACKGROUND", 0.25, 0, 0, 0.45)
    dead.bg:SetAllPoints()
    dead.text = UI.Font(dead, 30)
    dead.text:SetPoint("CENTER", dead, "CENTER", 0, 40)
    dead.text:SetText("|cffff3030" .. ns.tr("쓰러졌습니다", "You have fallen") .. "|r")
    dead.btn = UI.Button(dead, 200, 34, ns.tr("마을에서 부활", "Revive in town"), function() G:Respawn() end)
    dead.btn:SetPoint("CENTER", dead, "CENTER", 0, -20)
    dead:Hide()
end

function UI:RefreshMinimap()
    local mini, zone = self.overlay.mini, G.zone
    local map = zone.map
    local s = 150 / max(map.w, map.h)
    local runs = mini.runs
    pbegin(runs)
    local explored, tiles, w = map.explored, map.tiles, map.w
    for y = 0, map.h - 1 do
        local x = 0
        while x < w do
            local idx = y * w + x + 1
            if explored[idx] and tiles[idx] == 1 then
                local x0 = x
                while x < w and explored[y * w + x + 1] and tiles[y * w + x + 1] == 1 do x = x + 1 end
                local t = pget(runs)
                setFile(t, WHITE)
                t:SetVertexColor(0.75, 0.7, 0.6, 0.75)
                t:SetSize((x - x0) * s, s + 0.2)
                t:SetPoint("TOPLEFT", mini, "TOPLEFT", x0 * s, -y * s)
                t:Show()
            else
                x = x + 1
            end
        end
    end
    pend(runs)
    self.miniScale = s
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

    -- Hover detection under the cursor.
    local wx, wy = self:CursorWorld()
    local hover, hoverDrop, hoverObj
    if wx and not self.sizing then
        local bd = 1.0
        for _, m in ipairs(zone.monsters) do
            if not m.dead and zone.map:isVisible(floor(m.x), floor(m.y)) then
                local dx, dy = m.x - wx, (m.y - 0.8 * m.scale) - wy
                local d = sqrt(dx * dx + dy * dy) - m.r
                if d < bd then bd, hover = d, m end
            end
        end
        if not hover then
            local dd = 0.8
            for _, d in ipairs(zone.drops) do
                local dx, dy = d.x - wx, (d.y - 0.3) - wy
                local dist = sqrt(dx * dx + dy * dy)
                if dist < dd then dd, hoverDrop = dist, d end
            end
            local od = 1.3
            for _, ob in ipairs(zone.objects) do
                if not ob.used then
                    local dx, dy = ob.x - wx, (ob.y - 0.5) - wy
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
        o.target.fill:SetWidth(max(1, 258 * max(0, tgt.life) / tgt.maxLife))
        local c = (tgt.rarity > 0) and RARITY_AURA[tgt.rarity] or { 1, 1, 1 }
        o.target.nameText:SetText(T(tgt.name))
        o.target.nameText:SetTextColor(c[1], c[2], c[3])
        o.target.info:SetText(ns.tr("레벨 ", "Level ") .. tgt.level .. "   " .. ns.comma(max(0, tgt.life)) .. " / " .. ns.comma(tgt.maxLife))
    else
        o.target:Hide()
    end

    if hoverDrop and hoverDrop.item and self.frame:IsMouseOver() then
        if self.tipDrop ~= hoverDrop then
            self.tipDrop = hoverDrop
            UI.ShowTip(self.viewport, Items.Tooltip(hoverDrop.item, G.char.class), "ANCHOR_CURSOR")
        end
    elseif self.tipDrop then
        self.tipDrop = nil
        GameTooltip:Hide()
    end

    local zname = T(zone.name)
    if not zone.isTown then zname = zname .. "  (" .. ns.tr("레벨 ", "Lv ") .. zone.level .. ")" end
    o.zone:SetText(zname .. "  ·  " .. T(ns.DIFFICULTIES[G.char.diff].name))
    if Bot.enabled then
        o.status:SetText(ns.tr("자동사냥: ", "Auto: ") .. (Bot.status or ""))
    else
        o.status:SetText("")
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

    -- Minimap.
    if AshenAbyssDB.hideMap then
        o.mini:Hide()
    else
        o.mini:Show()
        self.miniT = (self.miniT or 0) - dt
        if (G.dirty.map or self.miniDirty) and self.miniT <= 0 then
            G.dirty.map = nil
            self.miniT = 0.4
            self:RefreshMinimap()
        end
        local s = self.miniScale or 2
        local dots = o.mini.dots
        pbegin(dots)
        local function dot(x, y, size, r, g, bb)
            local t = pget(dots)
            setFile(t, WHITE)
            t:SetVertexColor(r, g, bb, 1)
            t:SetSize(size, size)
            t:SetPoint("TOPLEFT", o.mini, "TOPLEFT", x * s - size / 2, -(y * s - size / 2))
            t:Show()
        end
        for _, ob in ipairs(zone.objects) do
            if zone.map:isExplored(floor(ob.x), floor(ob.y)) and not ob.used then
                if ob.kind == "exit" or ob.kind == "waygate" or ob.kind == "portal" then
                    dot(ob.x, ob.y, 5, 0.3, 0.7, 1)
                elseif ob.kind == "chest" then
                    dot(ob.x, ob.y, 4, 1, 0.8, 0.2)
                elseif ob.kind == "npc_quest" or ob.kind == "npc_vendor" then
                    dot(ob.x, ob.y, 4, 0.3, 1, 0.3)
                end
            end
        end
        for _, m in ipairs(zone.monsters) do
            if not m.dead and m.awake and m.rarity >= 2 then dot(m.x, m.y, 4, 1, 0.3, 0.2) end
        end
        dot(p.x, p.y, 5, 1, 1, 1)
        pend(dots)
    end

    if p.dead then o.dead:Show() else o.dead:Hide() end
end

---------------------------------------------------------------------------
-- HUD
---------------------------------------------------------------------------
local SLOT_KEYS = { "LMB", "RMB", "Q", "W", "E", "R" }

local function skillTip(id)
    local s = SKILLS[id]
    if not s then return nil end
    local rank = G:SkillRank(id)
    local lines = { { T(s.name), 1, 0.85, 0.4 } }
    if not s.basic then
        lines[#lines + 1] = { ns.tr("단계 ", "Rank ") .. (G.char.skills[id] or 0) .. " / " .. s.maxRank, 0.8, 0.8, 0.8 }
    end
    lines[#lines + 1] = { T(s.desc), 1, 1, 1 }
    local r = max(1, rank)
    if s.mult then
        lines[#lines + 1] = { ns.tr("무기 피해의 ", "Weapon damage: ") .. floor(s.mult(r) * 100 + 0.5) .. "%", 0.6, 1, 0.6 }
    end
    if s.mana and s.mana(r) > 0 then
        lines[#lines + 1] = { ns.tr("마나 ", "Mana ") .. string.format("%.1f", s.mana(r)), 0.5, 0.7, 1 }
    end
    local cd = G:SkillCooldown(s, r)
    if cd > 0 then
        lines[#lines + 1] = { ns.tr("재사용 대기시간 ", "Cooldown ") .. string.format("%.1f", cd) .. ns.tr("초", "s"), 0.8, 0.8, 0.8 }
    end
    if s.req > 1 then
        lines[#lines + 1] = { ns.tr("필요 레벨 ", "Requires level ") .. s.req, 0.8, 0.6, 0.6 }
    end
    return lines
end
UI.SkillTip = skillTip

function UI:CreateHUD()
    local f = self.frame
    local hud = CreateFrame("Frame", nil, f)
    self.hud = hud
    hud:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", EDGE, EDGE - 2)
    hud:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -EDGE, EDGE - 2)
    hud:SetHeight(HUD_H)

    hud.xpBg = UI.Solid(hud, "BORDER", 0, 0, 0, 1)
    hud.xpBg:SetPoint("TOPLEFT", hud, "TOPLEFT", 0, 0)
    hud.xpBg:SetPoint("TOPRIGHT", hud, "TOPRIGHT", 0, 0)
    hud.xpBg:SetHeight(5)
    hud.xp = UI.Solid(hud, "ARTWORK", 0.75, 0.55, 1, 1)
    hud.xp:SetPoint("TOPLEFT", hud, "TOPLEFT", 0, 0)
    hud.xp:SetHeight(5)

    local function bar(y, r, g, b)
        local holder = CreateFrame("Frame", nil, hud)
        holder:SetSize(174, 22)
        holder:SetPoint("TOPLEFT", hud, "TOPLEFT", 6, y + 1)
        local skin = UI.NineSlice(holder, "ui_slot", 5, "BACKGROUND", 0.11)
        skin.mid:SetVertexColor(0.25, 0.25, 0.25, 1)
        local fill = UI.Solid(holder, "ARTWORK", r, g, b, 1)
        fill:SetPoint("TOPLEFT", holder, "TOPLEFT", 3, -3)
        fill:SetHeight(16)
        local text = UI.Font(holder, 11)
        text:SetPoint("CENTER", holder, "CENTER", 0, 0)
        return fill, text
    end
    hud.life, hud.lifeText = bar(-11, 0.75, 0.1, 0.08)
    hud.mana, hud.manaText = bar(-35, 0.12, 0.3, 0.85)

    hud.levelText = UI.Font(hud, 12)
    hud.levelText:SetPoint("TOPLEFT", hud, "TOPLEFT", 186, -13)
    hud.levelText:SetTextColor(1, 0.85, 0.5)
    hud.gold = UI.Font(hud, 12)
    hud.gold:SetPoint("TOPLEFT", hud, "TOPLEFT", 186, -37)
    hud.gold:SetTextColor(1, 0.85, 0.2)

    -- Skill slots.
    hud.slots = {}
    for i = 1, 6 do
        local b = CreateFrame("Button", nil, hud)
        b:SetSize(40, 40)
        b:SetPoint("TOPLEFT", hud, "TOPLEFT", 270 + (i - 1) * 44, -14)
        b.bg = UI.SlotBg(b)
        b.icon = UI.Icon(b, 32, "ARTWORK")
        b.icon:SetPoint("CENTER", b, "CENTER", 0, 0)
        b.dim = UI.Solid(b, "OVERLAY", 0, 0, 0, 0.65)
        b.dim:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 4, 4)
        b.dim:SetWidth(32)
        b.dim:SetHeight(1)
        b.key = UI.Font(b, 9)
        b.key:SetPoint("TOPLEFT", b, "TOPLEFT", 2, -2)
        b.key:SetText(SLOT_KEYS[i])
        b.key:SetTextColor(1, 0.9, 0.6)
        b.cd = UI.Font(b, 13)
        b.cd:SetPoint("CENTER", b, "CENTER", 0, 0)
        b.hl = UI.Solid(b, "HIGHLIGHT", 1, 1, 1, 0.15)
        b.hl:SetAllPoints()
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

    local function consumable(x, icon, key, tip, onClick)
        local b = CreateFrame("Button", nil, hud)
        b:SetSize(36, 36)
        b:SetPoint("TOPLEFT", hud, "TOPLEFT", x, -16)
        b.bg = UI.SlotBg(b)
        b.icon = UI.Icon(b, 28, "ARTWORK")
        b.icon:SetPoint("CENTER", b, "CENTER", 0, 0)
        b.icon:SetTexture(ICONS .. icon)
        b.key = UI.Font(b, 9)
        b.key:SetPoint("TOPLEFT", b, "TOPLEFT", 2, -2)
        b.key:SetText(key)
        b.key:SetTextColor(1, 0.9, 0.6)
        b.count = UI.Font(b, 12)
        b.count:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -2, 2)
        b.hl = UI.Solid(b, "HIGHLIGHT", 1, 1, 1, 0.15)
        b.hl:SetAllPoints()
        b:RegisterForClicks("LeftButtonUp")
        b:SetScript("OnClick", onClick)
        b:SetScript("OnEnter", function(self2) UI.ShowTip(self2, { { tip } }, "ANCHOR_TOP") end)
        b:SetScript("OnLeave", UI.HideTip)
        return b
    end
    hud.potLife = consumable(544, "INV_Potion_54", "1", ns.tr("생명 물약 (1)", "Life Potion (1)"), function() G:UsePotion("life") end)
    hud.potMana = consumable(584, "INV_Potion_76", "2", ns.tr("마나 물약 (2)", "Mana Potion (2)"), function() G:UsePotion("mana") end)
    hud.recall = consumable(624, "Spell_Arcane_PortalStormwind", "T", ns.tr("마을로 귀환 (T)", "Recall to town (T)"), function() G:CastRecall() end)

    hud.pointsText = UI.Font(hud, 11)
    hud.pointsText:SetPoint("RIGHT", hud, "RIGHT", -26, 0)
    hud.pointsText:SetJustifyH("RIGHT")
    hud.pointsText:SetTextColor(0.4, 1, 0.4)
end

function UI:UpdateHUD()
    local hud, p, char = self.hud, G.player, G.char
    local st = p.st
    hud.life:SetWidth(max(1, 168 * max(0, p.life) / st.maxLife))
    hud.mana:SetWidth(max(1, 168 * max(0, p.mana) / st.maxMana))
    hud.lifeText:SetText(floor(max(0, p.life)) .. " / " .. st.maxLife)
    hud.manaText:SetText(floor(p.mana) .. " / " .. st.maxMana)
    local need = ns.XpForLevel(char.level)
    local frac = (char.level >= ns.MAX_LEVEL) and 1 or (char.xp / need)
    hud.xp:SetWidth(max(1, hud:GetWidth() * frac))
    hud.levelText:SetText(ns.tr("레벨 ", "Lv ") .. char.level)
    hud.gold:SetText(ns.comma(char.gold) .. " G")
    for i = 1, 6 do
        local b = hud.slots[i]
        local id = char.slots[i]
        if id and SKILLS[id] then
            local s = SKILLS[id]
            if b.skillId ~= id then
                b.skillId = id
                b.icon:SetTexture(ICONS .. s.icon)
                b.icon:Show()
            end
            local cdLeft = (p.cds[id] or 0) - G.time
            local total = G:SkillCooldown(s, max(1, G:SkillRank(id)))
            if cdLeft > 0 and total > 0 then
                b.dim:SetHeight(max(1, 32 * min(1, cdLeft / total)))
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
    local pts = ""
    if char.statPts > 0 then pts = ns.tr("능력치 +", "Attributes +") .. char.statPts end
    if char.skillPts > 0 then pts = pts .. ((pts ~= "") and "\n" or "") .. ns.tr("기술 +", "Skills +") .. char.skillPts end
    hud.pointsText:SetText(pts)
end

---------------------------------------------------------------------------
-- Input
---------------------------------------------------------------------------
function UI:CursorWorld()
    local vp = self.viewport
    if not vp or not self.vw or not GetCursorPosition then return nil end
    local cx, cy = GetCursorPosition()
    local s = vp:GetEffectiveScale()
    cx, cy = cx / s, cy / s
    local left, top = vp:GetLeft(), vp:GetTop()
    if not left then return nil end
    local px, py = cx - left, top - cy
    if px < 0 or py < 0 or px > self.vw or py > self.vh then return nil end
    return self.cam.x + (px - self.vw / 2) / self.T, self.cam.y + (py - self.vh / 2) / self.T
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
local KEY_PANEL = { C = "char", I = "inv", B = "inv", K = "skills", J = "quests", L = "quests", H = "help" }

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
        elseif key == "T" then self:UserActed(); G:CastRecall(); handled = true
        elseif key == "F" then self:ToggleBot(); handled = true
        elseif key == "M" or key == "TAB" then
            AshenAbyssDB.hideMap = not AshenAbyssDB.hideMap
            handled = true
        elseif key == "SPACE" then self:UserActed(); G:CmdStop(); handled = true
        elseif KEY_PANEL[key] then self:TogglePanel(KEY_PANEL[key]); handled = true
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
    acc = acc + elapsed * (G.speed or 1)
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
    db.window = db.window or {}
    db.bot = db.bot or {}
    for k, v in pairs(Bot.defaults) do
        if db.bot[k] == nil then db.bot[k] = v end
    end
    Bot.opts = db.bot
    G.speed = db.speed or 1
    G.hasUI = true
end

function UI:StartChar(index)
    local db = AshenAbyssDB
    local char = db.chars[index]
    if not char then return end
    db.current = index
    Bot:SetEnabled(false)
    G:Start(G:Sanitize(char))
    self.camZone = nil
    if self.frame then
        self:UpdateBotButton()
        if self.CloseAllPanels then self:CloseAllPanels() end
    end
    G:Log(ns.tr("잿빛 심연에 오신 것을 환영합니다. 도움말: H 또는 ? 버튼",
        "Welcome to the Ashen Abyss. Press H or the ? button for help."), 1, 0.85, 0.4)
end

function UI:OpenStart()
    local db = AshenAbyssDB
    if db.current and db.chars[db.current] then
        self:StartChar(db.current)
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
        if not G.char then UI:OpenStart() end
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
