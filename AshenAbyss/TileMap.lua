-- Ashen Abyss: dresses a generated map in quarter-view tiles.
-- The logical map only knows floor / pit / wall. Each tileset comes with automapping rules
-- (see Tiles.lua) that turn a floor / pit / wall / void grid into ground and wall tiles;
-- on top of that this adds floor variety, scenery and props.
local ADDON, ns = ...
local max = math.max

local TM = {}
ns.TileMap = TM

local FLOOR_T, PIT_T, WALL_T, VOID_T = 1, 2, 3, 4
TM.FLOOR, TM.PIT, TM.WALL, TM.VOID = FLOOR_T, PIT_T, WALL_T, VOID_T

local TOWN_FALLBACK = { cart = "crate", sign = "stump", anvil = "logs", stump = "rock",
    palisade = "logs", pavilion = "tent", tent_arched = "tent", canopy = "tent", stall = "crate", wagon_covered = "cart",
    wagon = "cart", barrel = "crate", hay = "crate", forge = "fire", trough = "crate", banner = "sign", torch = "sign",
    brazier = "fire", well = "rock", guard = "stump", stonewall = "rock", ruinwall = "rock", mushroom_big = "stump",
    mushroom = "stump", boat = "logs", wreck = "logs", tower = "rock", menhir = "rock", column = "rock",
    statue = "rock", crystal = "rock", rubble = "rock", house_timber = "tent", house_stone = "tent", house_plaster = "tent",
    house_balcony = "tent", hut_log = "tent", hut_tall = "tent", hut_shed = "tent" }

-- Tileset and tint for each zone look named in Data.lua.
ns.ZONE_LOOK = {
    oblivion   = { "grassland", 0.75, 0.7, 0.9 },
    -- Act I: the Salt Coast
    town_coast = { "grassland", 1.0, 1.0, 1.0 },
    shore      = { "grassland", 1.0, 0.98, 0.9 },
    marsh      = { "grassland", 0.8, 0.95, 0.85 },
    cliffs     = { "grassland", 0.95, 1.0, 0.95 },
    grotto     = { "cave", 0.85, 0.95, 1.0 },
    tidepool   = { "cave", 0.7, 1.0, 0.95 },
    cellar     = { "dungeon", 0.8, 1.0, 0.95 },
    lighthouse = { "dungeon", 0.85, 0.95, 1.0 },
    -- Act II: the Rime Highlands
    town_snow  = { "snowplains", 1.0, 1.0, 1.0 },
    snow       = { "snowplains", 1.0, 1.0, 1.0 },
    ice        = { "snowplains", 0.85, 0.95, 1.0 },
    ridge      = { "snowplains", 0.95, 0.92, 0.9 },
    crystal    = { "cave", 0.6, 0.85, 1.0 },
    rimecave   = { "cave", 0.8, 0.9, 1.0 },
    ossuary    = { "dungeon", 0.75, 0.9, 1.0 },
    keep       = { "dungeon", 0.7, 0.85, 1.0 },
    -- Act III: the Mycelium Deep
    town_moss  = { "grassland", 0.8, 1.0, 0.75 },
    fungal     = { "grassland", 0.7, 1.0, 0.75 },
    fen        = { "grassland", 0.75, 0.9, 0.6 },
    glow       = { "cave", 0.6, 1.0, 0.8 },
    burrow     = { "cave", 0.9, 0.85, 0.6 },
    root       = { "dungeon", 0.85, 0.8, 0.6 },
    catacomb   = { "dungeon", 0.7, 0.9, 0.7 },
    heart      = { "cave", 0.9, 0.7, 0.9 },
    garden     = { "cave", 0.8, 1.0, 0.6 },
    -- Act IV: the Dead Sun
    town_ash   = { "grassland", 0.8, 0.62, 0.55 },
    cinder     = { "grassland", 0.9, 0.6, 0.5 },
    charred    = { "grassland", 0.6, 0.5, 0.48 },
    obsidian   = { "dungeon", 0.6, 0.55, 0.75 },
    ashpit     = { "cave", 1.0, 0.7, 0.55 },
    rift       = { "cave", 0.75, 0.55, 1.0 },
    sanctum    = { "dungeon", 1.0, 0.75, 0.6 },
    stair      = { "dungeon", 0.8, 0.6, 0.7 },
    altar      = { "dungeon", 1.0, 0.65, 0.55 },
    -- Act V: the Starless Peak
    town_peak  = { "snowplains", 0.8, 0.82, 1.0 },
    slope      = { "snowplains", 0.75, 0.8, 1.0 },
    falls      = { "snowplains", 0.7, 0.85, 1.0 },
    windscar   = { "cave", 0.7, 0.75, 1.0 },
    observatory = { "dungeon", 0.75, 0.75, 1.0 },
    voidsnow   = { "snowplains", 0.8, 0.7, 1.0 },
    hollows    = { "cave", 0.6, 0.6, 0.95 },
    lightless  = { "dungeon", 0.55, 0.55, 0.8 },
    summit     = { "dungeon", 0.9, 0.9, 1.0 },
}

-- Applies a tileset's rules to a set grid. Returns the four tile layers
-- (1 ground, 2 ground overlay, 3 objects, 4 drawn over objects) as flat arrays.
-- pick(ruleIndex, x, y) chooses between a rule's alternative outputs.
function TM.Automap(ts, set, w, h, pick)
    local L = { {}, {}, {}, {} }
    local L3 = L[3]
    -- Only the part of the map that is not solid void needs scanning.
    local x0, y0, x1, y1 = w, h, -1, -1
    for y = 0, h - 1 do
        for x = 0, w - 1 do
            if set[y * w + x + 1] ~= VOID_T then
                if x < x0 then x0 = x end
                if x > x1 then x1 = x end
                if y < y0 then y0 = y end
                if y > y1 then y1 = y end
            end
        end
    end
    if x1 < 0 then return L end
    x0, y0 = max(0, x0 - 3), max(0, y0 - 3)
    x1, y1 = math.min(w - 1, x1 + 3), math.min(h - 1, y1 + 3)

    local rules = ts.rules
    local hits = {}
    for ri = 1, #rules do
        local rule = rules[ri]
        local cells, region = rule.cells, rule.region
        if not rule.mx then
            local mx, my = 0, 0
            for i = 1, #region, 2 do
                if region[i] > mx then mx = region[i] end
                if region[i + 1] > my then my = region[i + 1] end
            end
            rule.mx, rule.my = mx, my
        end
        local nc = #cells
        local nh = 0
        for y = y0, y1 - rule.my do
            for x = x0, x1 - rule.mx do
                local ok = true
                for ci = 1, nc do
                    local c = cells[ci]
                    local idx = (y + c[2]) * w + x + c[1] + 1
                    local ss, oo = c[3], c[4]
                    if ss and not ss[set[idx]] then ok = false; break end
                    if oo and not oo[L3[idx] or 0] then ok = false; break end
                end
                if ok then
                    nh = nh + 1
                    hits[nh] = y * w + x
                end
            end
        end
        -- Every match of a rule is found first, then they are all written.
        local alts = rule.alts
        local na = #alts
        for k = 1, nh do
            local pos = hits[k]
            local x = pos % w
            local y = (pos - x) / w
            local alt = alts[(pick and pick(ri, x, y) or (x * 31 + y * 17 + ri)) % na + 1]
            if rule.del then
                local layers = rule.layers
                for i = 1, #region, 2 do
                    local idx = (y + region[i + 1]) * w + x + region[i] + 1
                    for li = 1, #layers do L[layers[li]][idx] = nil end
                end
            end
            for i = 1, #alt, 4 do
                L[alt[i + 2]][(y + alt[i + 1]) * w + x + alt[i] + 1] = alt[i + 3]
            end
        end
    end
    return L
end

-- Builds the tile layers for a map. lookKey names an entry of ns.ZONE_LOOK.
function TM.Build(map, lookKey, seed)
    local look = ns.ZONE_LOOK[lookKey] or ns.ZONE_LOOK.grotto
    local ts = ns.TILESETS[look[1]]
    local rng = ns.NewRNG(seed or 7)
    local w, h, tiles = map.w, map.h, map.tiles
    local outdoor = (look[1] == "grassland" or look[1] == "snowplains")
    local belt = map.belt or {}

    -- Scenery (marked by the map generator) stands on ordinary floor. Each connected cluster
    -- takes one theme from the tileset, so trees stand with trees and graves with graves.
    local propAt = {}
    local themes = ts.themeList or {}
    local sx, sy = {}, {}
    for y = 0, h - 1 do
        for x = 0, w - 1 do
            local i = y * w + x + 1
            if tiles[i] == 3 and not propAt[i] then
                if belt[i] then
                    propAt[i] = "belt"
                elseif #themes == 0 then
                    propAt[i] = "props"
                else
                    local theme = themes[rng:int(1, #themes)]
                    local top = 1
                    sx[1], sy[1] = x, y
                    propAt[i] = theme
                    while top > 0 do
                        local cx, cy = sx[top], sy[top]
                        top = top - 1
                        for dy = -1, 1 do
                            for dx = -1, 1 do
                                local nx, ny = cx + dx, cy + dy
                                if nx >= 0 and ny >= 0 and nx < w and ny < h then
                                    local ni = ny * w + nx + 1
                                    if tiles[ni] == 3 and not propAt[ni] and not belt[ni] then
                                        propAt[ni] = theme
                                        top = top + 1
                                        sx[top], sy[top] = nx, ny
                                    end
                                end
                            end
                        end
                    end
                end
            end
        end
    end
    if map.townProps then
        for _, tp in ipairs(map.townProps) do propAt[tp[2] * w + tp[1] + 1] = tp[3] end
    end

    -- Set grid: floor, pit, wall (next to something open) or void (solid, never seen).
    local set = {}
    for y = 0, h - 1 do
        for x = 0, w - 1 do
            local i = y * w + x + 1
            local t = tiles[i]
            if t == 1 or propAt[i] then
                set[i] = FLOOR_T
            elseif t == 2 then
                set[i] = PIT_T
            else
                local open = false
                for dy = -1, 1 do
                    for dx = -1, 1 do
                        local nx, ny = x + dx, y + dy
                        if nx >= 0 and ny >= 0 and nx < w and ny < h then
                            local ni = ny * w + nx + 1
                            if tiles[ni] ~= 0 then open = true end
                        end
                    end
                end
                set[i] = open and WALL_T or VOID_T
            end
        end
    end

    local L = TM.Automap(ts, set, w, h)
    local L1, L3 = L[1], L[3]
    local floors, decor = ts.floors, ts.decor
    local base = floors[1]
    -- A rendered floor set for this look: the 4 x 4 block repeats, so neighbours always match.
    local fset = ns.LOOK_FLOOR and ns.FLOOR_SETS and ns.FLOOR_SETS[ns.LOOK_FLOOR[lookKey] or ""]
    local fbase = fset and fset.base
    local decorChance = outdoor and 0.05 or 0.025
    local function from(list)
        if list and #list > 0 then return list[rng:int(1, #list)] end
        return nil
    end
    for y = 0, h - 1 do
        for x = 0, w - 1 do
            local i = y * w + x + 1
            if set[i] == FLOOR_T then
                if fbase then
                    L1[i] = fbase + (y % 4) * 4 + (x % 4)
                elseif L1[i] == base or not L1[i] then
                    L1[i] = floors[rng:int(1, #floors)]
                end
                local kind = propAt[i]
                if kind == "belt" then
                    -- The tree line: solid where it meets open ground, thinning out behind.
                    -- Deep in the forest (beyond seven cells) there is only the dark.
                    if belt[i] <= 7 and (belt[i] <= 2 or rng:chance(0.6)) then
                        L3[i] = from(ts.belt) or from(ts.props)
                    elseif belt[i] <= 7 and #decor > 0 and rng:chance(0.3) then
                        L3[i] = decor[rng:int(1, #decor)]
                    end
                elseif kind == "_" or (ns.WALK_PROPS and ns.WALK_PROPS[kind]) then
                    -- the rest of a large thing's footprint: drawn by its first tile
                elseif kind then
                    -- Camp furniture: each kind has its own tiles; a set without one uses the nearest thing.
                    local town = ts.town or {}
                    L3[i] = from(town[kind]) or from(town[TOWN_FALLBACK[kind] or ""]) or from(ts.themes and ts.themes[kind])
                        or ((kind == "tree") and from(ts.belt)) or from(ts.props)
                elseif not L3[i] and #decor > 0 and rng:chance(decorChance) then
                    L3[i] = decor[rng:int(1, #decor)]
                end
            end
        end
    end
    -- Rendered wall blocks (Props.lua) stand on every wall square in place of the tileset's own
    -- walls; the 4 x 4 group repeats, so neighbours always meet.
    if ts.wallBase then
        for y = 0, h - 1 do
            for x = 0, w - 1 do
                local i = y * w + x + 1
                if set[i] == WALL_T then
                    L3[i] = ts.wallBase + (y % 4) * 4 + (x % 4)
                    L[4][i] = nil
                end
            end
        end
    end
    -- The two near edges fade into the dark instead of ending in a hard line.
    if map.belt then
        local fade = {}
        for y = 0, h - 1 do
            for x = 0, w - 1 do
                local e = math.min(w - 1 - x, h - 1 - y)
                if e < 5 then fade[y * w + x + 1] = max(0.06, (e + 0.3) / 5.3) end
            end
        end
        map.fade = fade
    end
    map.L1, map.L2, map.L3, map.L4 = L[1], L[2], L[3], L[4]
    map.set = set
    map.look, map.ts = look, ts
    return map
end
