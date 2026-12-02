-- A strict, minimal stand-in for the WoW UI API, used to run the addon's interface headless.
-- Unknown methods raise an error, so a typo or a call that the real client lacks fails the test.
local M = { now = 0, created = 0, regions = {}, cursor = { x = 800, y = 450 }, shift = false, alt = false }

local LAYERS = { BACKGROUND = 1, BORDER = 2, ARTWORK = 3, OVERLAY = 4, HIGHLIGHT = 5 }

-- Widgets are plain tables whose methods come from a metatable, as in the real client:
-- reading a missing field gives nil, calling a method that does not exist raises an error.
local function strict(name, methods)
    return { __index = methods }
end

---------------------------------------------------------------------------
-- Region (shared by frames, textures, font strings)
---------------------------------------------------------------------------
local Region = {}
function Region:SetPoint(point, relTo, relPoint, x, y)
    assert(type(point) == "string", "SetPoint needs a point name")
    if type(relTo) == "number" then relTo, relPoint, x, y = nil, nil, relTo, relPoint end
    self.points[point] = { relTo = relTo or self.parent, relPoint = relPoint or point, x = x or 0, y = y or 0 }
    self.allPoints = nil
end
function Region:ClearAllPoints() self.points = {}; self.allPoints = nil end
function Region:SetAllPoints(other) self.points = {}; self.allPoints = other or self.parent end
function Region:SetSize(w, h) assert(type(w) == "number" and type(h) == "number", "SetSize needs numbers"); self.w, self.h = w, h end
function Region:SetWidth(w) assert(type(w) == "number"); self.w = w end
function Region:SetHeight(h) assert(type(h) == "number"); self.h = h end
function Region:Show()
    local was = self.shown
    self.shown = true
    if not was and self.scripts and self.scripts.OnShow then self.scripts.OnShow(self) end
end
function Region:Hide()
    local was = self.shown
    self.shown = false
    if was and self.scripts and self.scripts.OnHide then self.scripts.OnHide(self) end
end
function Region:SetShown(v) if v then self:Show() else self:Hide() end end
function Region:IsShown() return self.shown end
function Region:IsVisible()
    local r = self
    while r do
        if not r.shown then return false end
        r = r.parent
    end
    return true
end
function Region:SetAlpha(a) assert(type(a) == "number"); self.alpha = a end
function Region:GetAlpha() return self.alpha end
function Region:GetParent() return self.parent end
function Region:GetName() return self.name end
function Region:GetWidth() local _, _, w = M.rect(self); return w / M.effScale(self) end
function Region:GetHeight() local _, _, _, h = M.rect(self); return h / M.effScale(self) end
function Region:GetSize() return self:GetWidth(), self:GetHeight() end
function Region:GetLeft() local l = M.rect(self); return l / M.effScale(self) end
function Region:GetBottom() local _, b = M.rect(self); return b / M.effScale(self) end
function Region:GetRight() local l, _, w = M.rect(self); return (l + w) / M.effScale(self) end
function Region:GetTop() local _, b, _, h = M.rect(self); return (b + h) / M.effScale(self) end
function Region:GetCenter()
    local l, b, w, h = M.rect(self)
    local s = M.effScale(self)
    return (l + w / 2) / s, (b + h / 2) / s
end
function Region:IsMouseOver()
    if not self:IsVisible() then return false end
    local l, b, w, h = M.rect(self)
    return M.cursor.x >= l and M.cursor.x <= l + w and M.cursor.y >= b and M.cursor.y <= b + h
end

local function inherit(base)
    local t = {}
    for k, v in pairs(base) do t[k] = v end
    return t
end

local function newRegion(kind, parent, mt)
    M.created = M.created + 1
    local r = setmetatable({ kind = kind, parent = parent, points = {}, shown = true, alpha = 1, order = M.created }, mt)
    M.regions[#M.regions + 1] = r
    return r
end

---------------------------------------------------------------------------
-- Texture, Line, FontString
---------------------------------------------------------------------------
local Texture = inherit(Region)
function Texture:SetTexture(file) assert(file == nil or type(file) == "string" or type(file) == "number"); self.file = file end
function Texture:GetTexture() return self.file end
function Texture:SetColorTexture(r, g, b, a) self.file = "WHITE"; self.color = { r, g, b, a or 1 } end
function Texture:SetTexCoord(l, r, t, b)
    assert(type(l) == "number" and type(r) == "number" and type(t) == "number" and type(b) == "number", "SetTexCoord needs 4 numbers")
    self.tc = { l, r, t, b }
end
function Texture:SetVertexColor(r, g, b, a)
    assert(type(r) == "number" and type(g) == "number" and type(b) == "number", "SetVertexColor needs numbers")
    self.color = { r, g, b, a or 1 }
end
function Texture:SetBlendMode(m) assert(m == "ADD" or m == "BLEND" or m == "DISABLE" or m == "MOD" or m == "ALPHAKEY"); self.blend = m end
function Texture:SetDrawLayer(layer, sub)
    assert(LAYERS[layer], "bad draw layer " .. tostring(layer))
    assert(sub == nil or (sub >= -8 and sub <= 7), "sublevel out of range")
    self.layer, self.sub = layer, sub or 0
end
function Texture:SetRotation(r) assert(type(r) == "number"); self.rot = r end
function Texture:SetDesaturated(v) self.desat = v end
local TextureMT = strict("Texture", Texture)

local Line = inherit(Texture)
function Line:SetStartPoint(point, relTo, x, y) assert(type(point) == "string" and type(relTo) == "table"); self.p0 = { point, relTo, x or 0, y or 0 } end
function Line:SetEndPoint(point, relTo, x, y) assert(type(point) == "string" and type(relTo) == "table"); self.p1 = { point, relTo, x or 0, y or 0 } end
function Line:SetThickness(t) assert(type(t) == "number"); self.thick = t end
local LineMT = strict("Line", Line)

local FontString = inherit(Region)
function FontString:SetFont(font, size, flags)
    assert(type(font) == "string" and type(size) == "number")
    -- A font inside the addon has to be a file that ships with it.
    local rel = font:gsub("\\", "/"):match("^Interface/AddOns/(.+)$")
    if rel then
        local f = io.open(rel, "rb")
        assert(f, "missing font file " .. rel)
        f:close()
    end
    self.font, self.size, self.flags = font, size, flags
    return true
end
function FontString:GetFont() return self.font, self.size, self.flags end
function FontString:SetText(t) assert(t == nil or type(t) == "string" or type(t) == "number", "SetText needs a string"); self.text = t and tostring(t) or "" end
function FontString:GetText() return self.text end
function FontString:SetTextColor(r, g, b, a) assert(type(r) == "number" and type(g) == "number" and type(b) == "number"); self.color = { r, g, b, a or 1 } end
function FontString:SetJustifyH(j) assert(j == "LEFT" or j == "RIGHT" or j == "CENTER"); self.justify = j end
function FontString:SetJustifyV(j) self.justifyV = j end
function FontString:SetWordWrap(v) self.wrap = v end
function FontString:SetSpacing(v) self.spacing = v end
function FontString:SetShadowOffset(x, y) end
function FontString:SetShadowColor(r, g, b, a) end
function FontString:SetDrawLayer(layer, sub) assert(LAYERS[layer]); self.layer, self.sub = layer, sub or 0 end
function FontString:GetStringWidth() local w = M.textSize(self); return w end
function FontString:GetStringHeight() local _, h = M.textSize(self); return h end
local FontStringMT = strict("FontString", FontString)

---------------------------------------------------------------------------
-- Frame, Button, GameTooltip
---------------------------------------------------------------------------
local Frame = inherit(Region)
function Frame:CreateTexture(name, layer, template, sub)
    assert(layer == nil or LAYERS[layer], "bad layer " .. tostring(layer))
    local t = newRegion("Texture", self, TextureMT)
    t.layer, t.sub = layer or "ARTWORK", sub or 0
    t.color = { 1, 1, 1, 1 }
    t.blend = "BLEND"
    return t
end
function Frame:CreateFontString(name, layer, template)
    assert(layer == nil or LAYERS[layer], "bad layer " .. tostring(layer))
    local t = newRegion("FontString", self, FontStringMT)
    t.layer, t.sub = layer or "ARTWORK", 0
    t.color = { 1, 1, 1, 1 }
    t.text = ""
    t.size = 12
    return t
end
function Frame:CreateLine(name, layer)
    local t = newRegion("Line", self, LineMT)
    t.layer, t.sub = layer or "ARTWORK", 0
    t.color = { 1, 1, 1, 1 }
    t.blend = "BLEND"
    return t
end
function Frame:SetScript(event, fn)
    assert(type(event) == "string" and (fn == nil or type(fn) == "function"), "SetScript needs a handler")
    local ok = { OnUpdate = 1, OnEvent = 1, OnShow = 1, OnHide = 1, OnMouseDown = 1, OnMouseUp = 1, OnMouseWheel = 1,
        OnEnter = 1, OnLeave = 1, OnClick = 1, OnKeyDown = 1, OnKeyUp = 1, OnSizeChanged = 1, OnDragStart = 1, OnDragStop = 1 }
    assert(ok[event], "unknown script " .. event)
    if event == "OnClick" then assert(self.kind == "Button", "OnClick is only valid on Buttons") end
    self.scripts[event] = fn
end
function Frame:GetScript(event) return self.scripts[event] end
function Frame:HookScript(event, fn)
    local old = self.scripts[event]
    self.scripts[event] = function(...) if old then old(...) end; fn(...) end
end
function Frame:EnableMouse(v) self.mouse = v end
function Frame:IsMouseEnabled() return self.mouse end
function Frame:EnableMouseWheel(v) self.wheel = v end
function Frame:EnableKeyboard(v) self.keyboard = v end
function Frame:SetPropagateKeyboardInput(v) assert(type(v) == "boolean"); self.propagate = v end
function Frame:SetMovable(v) self.movable = v end
function Frame:SetResizable(v) self.resizable = v end
function Frame:SetClampedToScreen(v) end
function Frame:SetResizeBounds(minW, minH, maxW, maxH) self.minW, self.minH = minW, minH end
function Frame:StartMoving() assert(self.movable, "frame is not movable") end
function Frame:StartSizing(point) assert(self.resizable, "frame is not resizable"); assert(type(point) == "string") end
function Frame:StopMovingOrSizing() end
function Frame:SetFrameStrata(s) self.strata = s end
function Frame:SetFrameLevel(l) assert(type(l) == "number" and l >= 0, "bad frame level"); self.level = l end
function Frame:GetFrameLevel() return M.level(self) end
function Frame:SetClipsChildren(v) self.clips = v end
function Frame:SetScale(s) assert(type(s) == "number" and s > 0, "bad scale"); self.scale = s end
function Frame:GetScale() return self.scale or 1 end
function Frame:GetEffectiveScale() return M.effScale(self) end
function Frame:RegisterEvent(e) self.events = self.events or {}; self.events[e] = true end
function Frame:UnregisterEvent(e) if self.events then self.events[e] = nil end end
function Frame:SetToplevel(v) end
function Frame:Raise() end
function Frame:SetID(id) self.id = id end
function Frame:GetID() return self.id or 0 end
local FrameMT = strict("Frame", Frame)

local Button = inherit(Frame)
function Button:RegisterForClicks(...)
    for _, c in ipairs({ ... }) do
        assert(c == "LeftButtonUp" or c == "RightButtonUp" or c == "LeftButtonDown" or c == "RightButtonDown"
            or c == "AnyUp" or c == "AnyDown", "bad click type " .. tostring(c))
    end
end
function Button:Click(button) if self.scripts.OnClick then self.scripts.OnClick(self, button or "LeftButton") end end
function Button:Enable() self.enabled = true end
function Button:Disable() self.enabled = false end
local ButtonMT = strict("Button", Button)

function M.CreateFrame(kind, name, parent, template)
    if kind == "GameTooltip" then
        assert(template == "GameTooltipTemplate", "a tooltip needs GameTooltipTemplate")
        local t = setmetatable({ lines = {} }, M.TooltipMT)
        if name then _G[name] = t end
        return t
    end
    assert(kind == "Frame" or kind == "Button", "mock only supports Frame and Button, got " .. tostring(kind))
    assert(template == nil, "templates are not used by this addon")
    local f = newRegion(kind, parent, (kind == "Button") and ButtonMT or FrameMT)
    f.scripts = {}
    f.name = name
    f.isFrame = true
    if name then _G[name] = f end
    return f
end

local Tooltip = {}
Tooltip.lines = {}
function Tooltip:SetOwner(owner, anchor) assert(type(owner) == "table" and type(anchor) == "string"); self.owner = owner; self.lines = {} end
function Tooltip:ClearLines() self.lines = {} end
function Tooltip:AddLine(text, r, g, b, wrap)
    assert(type(text) == "string", "AddLine needs text, got " .. type(text))
    self.lines[#self.lines + 1] = text
end
function Tooltip:Show() self.shown = true end
function Tooltip:Hide() self.shown = false end
function Tooltip:IsShown() return self.shown end
function Tooltip:ClearAllPoints() self.points = {} end
function Tooltip:SetPoint(p, rel, rp, x, y)
    assert(type(p) == "string", "SetPoint needs a point")
    self.points = self.points or {}
    self.points[#self.points + 1] = { p, rel, rp, x, y }
end
function Tooltip:NumLines() return #self.lines end
local TooltipMT = strict("GameTooltip", Tooltip)
M.TooltipMT = TooltipMT

---------------------------------------------------------------------------
-- Layout
---------------------------------------------------------------------------
function M.effScale(r)
    local s = 1
    while r do
        if r.isFrame and r.scale then s = s * r.scale end
        r = r.parent
    end
    return s
end

function M.level(f)
    if f.level then return f.level end
    local p = f.parent
    while p and not p.isFrame do p = p.parent end
    if p then return M.level(p) + 1 end
    return 0
end

local function visibleLen(text)
    text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    local w = 0
    local i, n = 1, #text
    while i <= n do
        local b = text:byte(i)
        if b < 0x80 then w = w + 0.56; i = i + 1
        elseif b < 0xE0 then w = w + 0.6; i = i + 2
        elseif b < 0xF0 then w = w + 1.0; i = i + 3
        else w = w + 1.0; i = i + 4 end
    end
    return w
end

function M.textSize(fs)
    local size = fs.size or 12
    local text = fs.text or ""
    local lines, widest = 0, 0
    for line in (text .. "\n"):gmatch("(.-)\n") do
        local w = visibleLen(line) * size
        if fs.w and fs.w > 0 and w > fs.w then
            lines = lines + math.ceil(w / fs.w)
            w = fs.w
        else
            lines = lines + 1
        end
        if w > widest then widest = w end
    end
    return widest, lines * (size * 1.25 + (fs.spacing or 0))
end

local H = { TOPLEFT = "L", LEFT = "L", BOTTOMLEFT = "L", TOP = "C", CENTER = "C", BOTTOM = "C", TOPRIGHT = "R", RIGHT = "R", BOTTOMRIGHT = "R" }
local V = { TOPLEFT = "T", TOP = "T", TOPRIGHT = "T", LEFT = "C", CENTER = "C", RIGHT = "C", BOTTOMLEFT = "B", BOTTOM = "B", BOTTOMRIGHT = "B" }

M.pass = 0
function M.newPass() M.pass = M.pass + 1 end

-- Returns left, bottom, width, height in screen units (origin bottom-left).
function M.rect(r)
    if r == M.UIParent then return 0, 0, M.screenW, M.screenH end
    if r.rectPass == M.pass and r.rc then return r.rc[1], r.rc[2], r.rc[3], r.rc[4] end
    if r.resolving then return 0, 0, 0, 0 end
    r.resolving = true
    local s = M.effScale(r)
    local l, b, w, h
    if r.allPoints then
        l, b, w, h = M.rect(r.allPoints)
    else
        local left, right, cx, top, bottom, cy
        for point, a in pairs(r.points) do
            assert(H[point], "bad anchor point " .. tostring(point))
            assert(H[a.relPoint], "bad relative point " .. tostring(a.relPoint))
            local tl, tb, tw, th = M.rect(a.relTo or M.UIParent)
            local hx = H[a.relPoint]
            local px = (hx == "L") and tl or ((hx == "R") and (tl + tw) or (tl + tw / 2))
            local vy = V[a.relPoint]
            local py = (vy == "B") and tb or ((vy == "T") and (tb + th) or (tb + th / 2))
            px, py = px + a.x * s, py + a.y * s
            local mh, mv = H[point], V[point]
            if mh == "L" then left = px elseif mh == "R" then right = px else cx = px end
            if mv == "T" then top = py elseif mv == "B" then bottom = py else cy = py end
        end
        local ew, eh = (r.w or 0) * s, (r.h or 0) * s
        if r.kind == "FontString" then
            local tw, th = M.textSize(r)
            if not r.w or r.w == 0 then ew = tw * s end
            eh = th * s
        end
        if left and right then w = right - left else w = ew end
        if top and bottom then h = top - bottom else h = eh end
        if left then l = left elseif right then l = right - w elseif cx then l = cx - w / 2 else l = 0 end
        if bottom then b = bottom elseif top then b = top - h elseif cy then b = cy - h / 2 else b = 0 end
    end
    r.resolving = nil
    r.rc = { l, b, w, h }
    r.rectPass = M.pass
    return l, b, w, h
end

---------------------------------------------------------------------------
-- Display list
---------------------------------------------------------------------------
local function clipOf(r)
    local p = r.parent
    while p do
        if p.clips then return { M.rect(p) } end
        p = p.parent
    end
    return nil
end

local function frameOf(r)
    local p = r
    while p and not p.isFrame do p = p.parent end
    return p
end

function M.displayList()
    M.newPass()
    local out = {}
    for _, r in ipairs(M.regions) do
        if not r.isFrame and r:IsVisible() and r.layer ~= "HIGHLIGHT" then
            local f = frameOf(r)
            local alpha, p = 1, r
            while p do alpha = alpha * (p.alpha or 1); p = p.parent end
            local item = { kind = r.kind, level = M.level(f), layer = LAYERS[r.layer or "ARTWORK"], sub = r.sub or 0,
                order = r.order, color = r.color, alpha = alpha, clip = clipOf(r) }
            if r.kind == "Line" then
                if r.p0 and r.p1 then
                    local l0, b0, _, h0 = M.rect(r.p0[2])
                    local s = M.effScale(r)
                    item.x0, item.y0 = l0 + r.p0[3] * s, b0 + h0 + r.p0[4] * s
                    item.x1, item.y1 = l0 + r.p1[3] * s, b0 + h0 + r.p1[4] * s
                    item.thick = (r.thick or 4) * s
                    item.file, item.blend = r.file, r.blend
                    out[#out + 1] = item
                end
            else
                local l, b, w, h = M.rect(r)
                if w > 0.01 and h > 0.01 then
                    item.l, item.b, item.w, item.h = l, b, w, h
                    if r.kind == "Texture" then
                        if r.file then
                            item.file, item.tc, item.blend, item.rot = r.file, r.tc, r.blend, r.rot
                            out[#out + 1] = item
                        end
                    elseif r.text and r.text ~= "" then
                        item.text, item.size, item.justify = r.text, (r.size or 12) * M.effScale(r), r.justify
                        item.wrapW = (r.w and r.w > 0) and (r.w * M.effScale(r)) or nil
                        if r.justifyV == "MIDDLE" and r.h and r.h > 0 then item.middle = true end
                        if r.font and r.font:find("Myeongjo", 1, true) then item.serif = true end
                        out[#out + 1] = item
                    end
                end
            end
        end
    end
    table.sort(out, function(a, b)
        if a.level ~= b.level then return a.level < b.level end
        if a.layer ~= b.layer then return a.layer < b.layer end
        if a.sub ~= b.sub then return a.sub < b.sub end
        return a.order < b.order
    end)
    return out
end

local function esc(s)
    return (s:gsub("\\", "\\\\"):gsub('"', '\\"'):gsub("\n", "\\n"))
end

local function json(v)
    local t = type(v)
    if t == "table" then
        if #v > 0 or next(v) == nil then
            local parts = {}
            for i = 1, #v do parts[i] = json(v[i]) end
            return "[" .. table.concat(parts, ",") .. "]"
        end
        local parts = {}
        for k, val in pairs(v) do parts[#parts + 1] = '"' .. tostring(k) .. '":' .. json(val) end
        return "{" .. table.concat(parts, ",") .. "}"
    elseif t == "string" then
        return '"' .. esc(v) .. '"'
    elseif t == "number" then
        if v ~= v or v == math.huge or v == -math.huge then return "0" end
        return string.format("%.4f", v)
    elseif t == "boolean" then
        return v and "true" or "false"
    end
    return "null"
end

function M.dump(path)
    local list = M.displayList()
    local f = assert(io.open(path, "w"))
    f:write('{"w":' .. M.screenW .. ',"h":' .. M.screenH .. ',"items":' .. json(list) .. "}")
    f:close()
    return #list
end

---------------------------------------------------------------------------
-- Globals
---------------------------------------------------------------------------
function M.install(w, h, locale)
    M.screenW, M.screenH = w or 1600, h or 900
    M.UIParent = M.CreateFrame("Frame", "UIParent", nil)
    M.UIParent.w, M.UIParent.h = M.screenW, M.screenH
    _G.UIParent = M.UIParent
    _G.CreateFrame = M.CreateFrame
    _G.GameTooltip = setmetatable({ lines = {} }, TooltipMT)
    _G.GetCursorPosition = function() return M.cursor.x, M.cursor.y end
    _G.GetLocale = function() return locale or "koKR" end
    _G.STANDARD_TEXT_FONT = "Fonts\\2002.TTF"
    _G.IsShiftKeyDown = function() return M.shift end
    _G.IsAltKeyDown = function() return M.alt end
    _G.InCombatLockdown = function() return false end
    _G.GetTime = function() return M.now end
    -- Sounds are only counted: which files were asked for, and that each is a real file.
    M.sounds = {}
    _G.PlayMusic = function(path)
        assert(type(path) == "string", "PlayMusic(path)")
        local rel = path:gsub("\\", "/"):gsub("^Interface/AddOns/", "")
        local fh = io.open(rel, "rb")
        assert(fh, "missing music file " .. rel)
        fh:close()
        _G.MUSIC_PLAYS = (_G.MUSIC_PLAYS or 0) + 1
        _G.MUSIC_NOW = rel
    end
    _G.StopMusic = function() _G.MUSIC_NOW = nil end
    _G.PlaySoundFile = function(path, channel)
        assert(type(path) == "string" and channel == "SFX", "PlaySoundFile(path, \"SFX\")")
        local rel = path:gsub("\\", "/"):gsub("^Interface/AddOns/", "")
        local f = io.open(rel, "rb")
        assert(f, "missing sound file " .. rel)
        f:close()
        M.sounds[#M.sounds + 1] = rel
        return true
    end
    _G.UnitName = function() return "시험용사" end
    _G.SlashCmdList = {}
    _G.UISpecialFrames = {}
    _G.time = os.time
end

-- Fires an event at every frame that registered it.
function M.fire(event, ...)
    for _, r in ipairs(M.regions) do
        if r.isFrame and r.events and r.events[event] and r.scripts.OnEvent then
            r.scripts.OnEvent(r, event, ...)
        end
    end
end

-- Advances one rendered frame.
function M.step(dt)
    M.now = M.now + dt
    M.newPass()
    for i = 1, #M.regions do
        local r = M.regions[i]
        if r.isFrame and r.scripts.OnUpdate and r:IsVisible() then r.scripts.OnUpdate(r, dt) end
    end
end

-- Topmost mouse-enabled frame under a point.
function M.frameAt(x, y, wantScript)
    M.newPass()
    local best, bl
    for _, r in ipairs(M.regions) do
        if r.isFrame and r.mouse ~= false and r:IsVisible() and (r.mouse or r.kind == "Button") then
            local l, b, w, h = M.rect(r)
            if x >= l and x <= l + w and y >= b and y <= b + h then
                local lv = M.level(r)
                if not bl or lv >= bl then best, bl = r, lv end
            end
        end
    end
    return best
end

function M.click(x, y, button)
    M.cursor.x, M.cursor.y = x, y
    local f = M.frameAt(x, y)
    if not f then return nil end
    button = button or "LeftButton"
    if f.scripts.OnMouseDown then f.scripts.OnMouseDown(f, button) end
    if f.scripts.OnMouseUp then f.scripts.OnMouseUp(f, button) end
    if f.kind == "Button" and f.scripts.OnClick then f.scripts.OnClick(f, button) end
    return f
end

function M.hover(x, y)
    M.cursor.x, M.cursor.y = x, y
    local f = M.frameAt(x, y)
    if f and f.scripts.OnEnter then
        f.scripts.OnEnter(f)
        if f.scripts.OnLeave then f.scripts.OnLeave(f) end
    end
    return f
end

return M
