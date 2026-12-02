-- Ashen Abyss (web): a small JSON encoder for handing game state to the browser.
-- Numbers keep at most four decimals; tables with only 1..n keys become arrays; functions and
-- userdata are skipped.
local floor, format, concat, type, pairs, next = math.floor, string.format, table.concat, type, pairs, next
local tostring = tostring

local Json = {}

local ESC = { ['"'] = '\\"', ["\\"] = "\\\\", ["\b"] = "\\b", ["\f"] = "\\f", ["\n"] = "\\n", ["\r"] = "\\r", ["\t"] = "\\t" }
local function escChar(c) return ESC[c] or format("\\u%04x", c:byte()) end

local function str(s)
    return '"' .. s:gsub('[%c"\\]', escChar) .. '"'
end
Json.str = str

local function num(v)
    if v ~= v or v == math.huge or v == -math.huge then return "0" end
    if v == floor(v) and v > -1e15 and v < 1e15 then return format("%d", v) end
    local s = format("%.4f", v)
    s = s:gsub("0+$", ""):gsub("%.$", "")
    return s
end
Json.num = num

local encode
local function isArray(t)
    local n = #t
    if n == 0 then return next(t) == nil end
    for k in pairs(t) do
        if type(k) ~= "number" or k < 1 or k > n or k ~= floor(k) then return false end
    end
    return true
end

encode = function(v, out, depth, seen)
    local tv = type(v)
    if tv == "string" then
        out[#out + 1] = str(v)
    elseif tv == "number" then
        out[#out + 1] = num(v)
    elseif tv == "boolean" then
        out[#out + 1] = v and "true" or "false"
    elseif tv == "table" then
        if depth > 12 or seen[v] then out[#out + 1] = "null"; return end
        seen[v] = true
        if isArray(v) then
            out[#out + 1] = "["
            for i = 1, #v do
                if i > 1 then out[#out + 1] = "," end
                encode(v[i], out, depth + 1, seen)
            end
            out[#out + 1] = "]"
        else
            out[#out + 1] = "{"
            local first = true
            for k, x in pairs(v) do
                local tx = type(x)
                if tx ~= "function" and tx ~= "userdata" and tx ~= "thread" then
                    if not first then out[#out + 1] = "," end
                    first = false
                    out[#out + 1] = str(tostring(k))
                    out[#out + 1] = ":"
                    encode(x, out, depth + 1, seen)
                end
            end
            out[#out + 1] = "}"
        end
        seen[v] = nil
    else
        out[#out + 1] = "null"
    end
end

function Json.encode(v)
    local out = {}
    encode(v, out, 0, {})
    return concat(out)
end

-- Lua literal for saving: the whole table written back as source that load() can read.
local function lit(v, out, depth)
    local tv = type(v)
    if tv == "string" then
        out[#out + 1] = format("%q", v)
    elseif tv == "number" then
        if v ~= v then out[#out + 1] = "0"
        elseif v == floor(v) and v > -1e15 and v < 1e15 then out[#out + 1] = format("%d", v)
        else out[#out + 1] = format("%.17g", v) end
    elseif tv == "boolean" then
        out[#out + 1] = v and "true" or "false"
    elseif tv == "table" then
        if depth > 40 then out[#out + 1] = "nil"; return end
        out[#out + 1] = "{"
        local n = #v
        for i = 1, n do
            lit(v[i], out, depth + 1)
            out[#out + 1] = ","
        end
        for k, x in pairs(v) do
            local tk, tx = type(k), type(x)
            local inArray = tk == "number" and k >= 1 and k <= n and k == floor(k)
            if not inArray and (tk == "string" or tk == "number" or tk == "boolean")
                and tx ~= "function" and tx ~= "userdata" and tx ~= "thread" then
                out[#out + 1] = "["
                lit(k, out, depth + 1)
                out[#out + 1] = "]="
                lit(x, out, depth + 1)
                out[#out + 1] = ","
            end
        end
        out[#out + 1] = "}"
    else
        out[#out + 1] = "nil"
    end
end

function Json.literal(v)
    local out = {}
    lit(v, out, 0)
    return concat(out)
end

return Json
