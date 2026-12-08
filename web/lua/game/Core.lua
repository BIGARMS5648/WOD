-- Ashen Abyss: core namespace, language selection and small utilities.
local ADDON, ns = ...
ns = ns or {}
ns.ADDON = ADDON or "AshenAbyss"
ns.VERSION = "1.0.0"

local floor, sqrt = math.floor, math.sqrt

-- Language: 1 = Korean, 2 = English. Every user-facing string is a {ko, en} pair.
local clientLocale = (type(GetLocale) == "function") and GetLocale() or "koKR"
ns.lang = (clientLocale == "koKR") and 1 or 2

function ns.T(t)
    if type(t) ~= "table" then return t end
    return t[ns.lang] or t[2] or t[1]
end

function ns.tr(ko, en)
    if ns.lang == 1 then return ko end
    return en or ko
end

-- Deterministic Park-Miller generator, so maps can be rebuilt from a seed.
local RNG = {}
RNG.__index = RNG

function ns.NewRNG(seed)
    seed = floor(seed or 1) % 2147483647
    if seed <= 0 then seed = seed + 2147483646 end
    local r = setmetatable({ s = seed }, RNG)
    r:next(); r:next()
    return r
end

function RNG:next()
    self.s = (self.s * 16807) % 2147483647
    return (self.s - 1) / 2147483646
end

function RNG:int(a, b)
    if b < a then return a end
    return a + floor(self:next() * (b - a + 1))
end

function RNG:range(a, b)
    return a + self:next() * (b - a)
end

function RNG:chance(p)
    return self:next() < p
end

function RNG:pick(t)
    return t[self:int(1, #t)]
end

local startSeed = 12345
if type(time) == "function" then
    startSeed = time()
elseif type(os) == "table" and os.time then
    startSeed = os.time()
end
ns.rng = ns.NewRNG(startSeed)

function ns.clamp(v, lo, hi)
    if v < lo then return lo end
    if v > hi then return hi end
    return v
end

function ns.dist(x0, y0, x1, y1)
    local dx, dy = x1 - x0, y1 - y0
    return sqrt(dx * dx + dy * dy)
end

function ns.round(v)
    return floor(v + 0.5)
end

function ns.deepcopy(t)
    if type(t) ~= "table" then return t end
    local out = {}
    for k, v in pairs(t) do out[k] = ns.deepcopy(v) end
    return out
end

-- 1234567 -> "1,234,567"
function ns.comma(n)
    local s = tostring(floor(n))
    local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
    if out:sub(1, 1) == "," then out = out:sub(2) end
    return out
end

function ns.colorize(hex, text)
    return "|cff" .. hex .. text .. "|r"
end
