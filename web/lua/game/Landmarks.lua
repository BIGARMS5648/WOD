-- Ashen Abyss: the places within each area.
--
-- Map.lua lays out the lie of the land; this gives it its places, as the old games' areas had
-- theirs: a walled burial ground, a ruined watchtower with raiders camped at its foot, a chapel open
-- to the sky, a ring of standing stones, a wreck on the shore; underground, groves of glowing caps
-- or crystal, smugglers' caches and black pools; in the dungeons, rooms with a purpose: crypts lined
-- with coffins, chapels, pillared halls, stores, libraries, flooded or burning pits, and torches on
-- the walls. Each place is stamped into open ground. Its scenery blocks the way as trees and rocks
-- do (drawn as 3D models), and it holds a chest, a shrine or
-- the pack that guards it. A place is kept only if every tile that could be walked to before it was
-- laid down still can be.
local ADDON, ns = ...
local floor, abs, min, max, sqrt = math.floor, math.abs, math.min, math.max, math.sqrt

local LM = {}
ns.Landmarks = LM

-- Scenery that never blocks the way.
ns.WALK_PROPS = { bones = true, rubble = true, sconce = true }

---------------------------------------------------------------------------
-- Plans. One character per tile:
--   .  open ground (cleared of scenery)      (space)  left as it is
--   #  broken wall      O  column      o  broken column      I  standing stone
--   T  grave            S  statue      F  brazier (burning)  f  camp fire
--   c  candles          b  banner      x  crate              u  barrel
--   r  rock             m  glowing cap * crystal             ~  bones (walkable)
--   z  rubble (walkable)
--   +  under one of the plan's large pieces (big: kind, x, y, width, height, turn, "ends" when only
--      its two end tiles block, as an arch's legs do)
--   C  chest            H  shrine      E  the pack that guards the place     B  barrel to break
---------------------------------------------------------------------------
local CHAR = {
    ["#"] = "ruinwall", O = "column", o = "column_broken", I = "menhir", T = "grave", S = "statue", F = "brazier",
    f = "fire", c = "candles", b = "banner", x = "crate", u = "barrel", r = "rock", m = "mushroom", ["*"] = "crystal",
    z = "rubble",
}

local PLANS = {
    -- A walled burial ground: rows of graves, an angel among them, the wall fallen in places.
    graveyard = { ruin = 0.25, grid = {
        " #.##.####.# ",
        "#...........#",
        "..T.T.T.T.T..",
        "#...........#",
        "#.T.T.S.T.T.#",
        "#.....C.....#",
        "..T.T.E.T.T..",
        "#...........#",
        " ##.###.##.# ",
    } },
    -- Standing stones in a ring round a shrine.
    stones = { grid = {
        "  ..I.I..  ",
        " .I.....I. ",
        ".I.......I.",
        "...........",
        "I....H....I",
        "...........",
        ".I.......I.",
        " .I.....I. ",
        "  ..I.I..  ",
    } },
    -- A ruined watchtower; raiders camped at its foot.
    tower = { grid = {
        "...........",
        ".+++.......",
        ".+++..f....",
        ".+++.....x.",
        "..z....E.ux",
        "...z.......",
        "....C...+++",
        ".r......+++",
        "........+++",
    }, big = { { "tower", 1, 1, 3, 3, 0 }, { "tent", 8, 6, 3, 3, 30 } } },
    -- A chapel open to the sky: columns down the nave, the altar, an arch for a door.
    chapel = { ruin = 0.2, grid = {
        "###########",
        "#c..+++..c#",
        "#O.......O#",
        "#....C....#",
        "#O.......O#",
        "#.........#",
        "#O...E...O#",
        "###+++++###",
        "...........",
    }, big = { { "altar", 4, 1, 3, 1, 0 }, { "arch", 3, 7, 5, 1, 0, "ends" } } },
    -- A camp of raiders, or of the lost.
    camp = { grid = {
        "...........",
        ".+++...+++.",
        ".+++...+++.",
        ".+++...+++.",
        "...........",
        "..u..f..b..",
        "..x.....++.",
        "....E...++.",
        "...C.......",
    }, big = { { "tent", 1, 1, 3, 3, 10 }, { "tent_arched", 7, 1, 3, 3, -15 }, { "cart", 8, 6, 2, 2, 60 } } },
    -- A wreck driven up the shore, its cargo strewn about.
    wreck = { grid = {
        "............",
        ".+++++++++..",
        ".+++++++++..",
        ".+++++++++u.",
        ".+++++++++x.",
        ".+++++++++..",
        "............",
        "..x.u.C..E..",
        "............",
    }, big = { { "wreck", 1, 1, 9, 5, 0 } } },
    -- A boat left high and dry (or frozen in).
    boat = { grid = {
        ".......",
        ".+++++.",
        ".+++++.",
        "..u.C..",
    }, big = { { "boat", 1, 1, 5, 2, 0 } } },
    -- An old road through a broken arch, columns standing and fallen.
    arches = { grid = {
        "...........",
        ".o.......O.",
        "...........",
        "..+++++....",
        "...........",
        ".O.....o...",
        "......E....",
    }, big = { { "arch", 2, 3, 5, 1, 0, "ends" } } },
    -- A roofless hall: two rows of columns.
    ruinhall = { ruin = 0.3, grid = {
        " #.#####.# ",
        "#.........#",
        "..O.O.O.O..",
        "#....C....#",
        "..O.O.O.O..",
        "#....E....#",
        " ###...### ",
    } },
    -- A ring of glowing caps.
    mushrooms = { grid = {
        "  .m.m.  ",
        " m.....m ",
        ".m.....m.",
        "....C....",
        ".m.....m.",
        " m..E..m ",
        "  .m.m.  ",
    } },
    -- Crystal grown round a shrine.
    crystals = { grid = {
        "  .*.*.  ",
        " *.....* ",
        "*...H...*",
        " *.....* ",
        "  .*E*.  ",
    } },
    -- Smugglers' (or miners') stores.
    cache = { grid = {
        "........",
        ".xxu.f..",
        ".x......",
        "..C..E..",
        ".u....x.",
        "........",
    } },
    -- Where a battle was lost: bones, fallen banners.
    bones = { grid = {
        "..~..~...",
        ".~.~...~.",
        "...b.~...",
        ".~..C..~.",
        "..~...b..",
        "...~E~...",
    } },
    -- Cairns over the dead of the high passes.
    cairns = { grid = {
        "..r...r..",
        ".T..T..T.",
        "...r.r...",
        ".T..H..T.",
        "..r...r..",
    } },
    -- A war camp: tents in a row, banners, braziers.
    legion = { grid = {
        "b.........b",
        ".+++...+++.",
        ".+++.F.+++.",
        ".+++...+++.",
        "...........",
        "F....E....F",
        "..x.....u..",
        "b...C.....b",
    }, big = { { "tent", 1, 1, 3, 3, 0 }, { "tent", 7, 1, 3, 3, 0 } } },
    -- An observatory fallen open to the stars: a ring of columns, a statue, the altar.
    observatory = { grid = {
        "  .O.O.O.  ",
        " O.......O ",
        ".....S.....",
        "O..+++....O",
        "...........",
        "O....C....O",
        " O...E...O ",
        "  .O.O.O.  ",
    }, big = { { "altar", 3, 3, 3, 1, 0 } } },
}

-- Which places each look has (several entries weigh a place more).
local OUTDOOR = {
    shore = { "wreck", "boat", "camp", "graveyard", "stones", "tower", "wreck" },
    marsh = { "graveyard", "boat", "tower", "bones", "stones", "graveyard" },
    cliffs = { "tower", "stones", "chapel", "arches", "camp", "ruinhall" },
    snow = { "camp", "cairns", "tower", "graveyard", "stones", "cairns" },
    ice = { "cairns", "stones", "crystals", "camp", "boat", "crystals" },
    ridge = { "tower", "camp", "cairns", "bones", "arches", "ruinhall" },
    fungal = { "mushrooms", "chapel", "graveyard", "arches", "camp", "mushrooms" },
    fen = { "mushrooms", "boat", "graveyard", "bones", "tower", "mushrooms" },
    cinder = { "legion", "bones", "chapel", "tower", "arches", "legion" },
    charred = { "legion", "graveyard", "bones", "chapel", "camp", "ruinhall" },
    slope = { "observatory", "stones", "cairns", "tower", "arches", "ruinhall" },
    falls = { "cairns", "observatory", "crystals", "camp", "stones" },
    voidsnow = { "observatory", "stones", "bones", "chapel", "crystals", "ruinhall" },
    oblivion = { "graveyard", "stones", "ruinhall", "bones", "observatory", "graveyard" },
}
local CAVE = {
    grotto = { "cache", "boat", "bones", "cache" }, tidepool = { "cache", "bones", "crystals" },
    crystal = { "crystals", "cache", "bones", "crystals" }, rimecave = { "crystals", "bones", "cache" },
    glow = { "mushrooms", "cache", "bones", "mushrooms" }, burrow = { "mushrooms", "bones", "cache" },
    heart = { "mushrooms", "bones", "mushrooms" }, garden = { "mushrooms", "bones", "stones" },
    ashpit = { "cache", "bones", "legion" }, rift = { "crystals", "bones", "stones" },
    windscar = { "crystals", "bones", "cairns" }, hollows = { "crystals", "bones", "stones" },
}
-- Dungeon rooms by look.
local ROOMS = {
    cellar = { "store", "store", "store", "pool", "pool", "crypt", "library" },
    lighthouse = { "store", "store", "hall", "library", "chapel", "pool" },
    ossuary = { "crypt", "crypt", "crypt", "ossuary", "ossuary", "chapel", "hall" },
    keep = { "hall", "hall", "throne", "store", "chapel", "crypt" },
    root = { "mushrooms", "mushrooms", "ossuary", "crypt", "store" },
    catacomb = { "crypt", "crypt", "crypt", "ossuary", "ossuary", "chapel", "mushrooms" },
    obsidian = { "hall", "hall", "pool", "pool", "chapel", "throne" },
    sanctum = { "chapel", "chapel", "pool", "hall", "crypt", "throne" },
    stair = { "hall", "hall", "pool", "chapel", "ossuary" },
    altar = { "chapel", "chapel", "pool", "hall", "throne" },
    observatory = { "library", "library", "hall", "pool", "chapel" },
    lightless = { "hall", "crypt", "pool", "pool", "ossuary", "library" },
    summit = { "hall", "hall", "chapel", "throne", "pool" },
}
-- Underground water, lava or nothing at all: caves of these looks have pools.
local CAVE_POOLS = { grotto = 3, tidepool = 5, rimecave = 2, crystal = 2, glow = 3, heart = 2, garden = 3,
    ashpit = 4, rift = 4, hollows = 3, windscar = 2, burrow = 1 }

---------------------------------------------------------------------------
-- Changes, kept or undone together
---------------------------------------------------------------------------
local function begin(m)
    if not m.townProps then m.townProps = {} end
    return { m = m, old = {}, nprops = #m.townProps, chests = {}, shrines = {}, guards = {}, urns = {} }
end

local function setTile(tx, x, y, v)
    local m = tx.m
    if x < 1 or y < 1 or x >= m.w - 1 or y >= m.h - 1 then return false end
    local i = y * m.w + x + 1
    if tx.old[i] == nil then tx.old[i] = m.tiles[i] end
    m.tiles[i] = v
    return true
end

local function undo(tx)
    local m = tx.m
    for i, v in pairs(tx.old) do m.tiles[i] = v end
    for k = #m.townProps, tx.nprops + 1, -1 do m.townProps[k] = nil end
end

-- A piece of scenery: blocks its footprint (all of it, only its two ends, or none of it).
local function piece(tx, kind, x, y, fw, fh, rot, block)
    local m, P = tx.m, ns.Map
    fw, fh = fw or 1, fh or 1
    local props = m.townProps
    props[#props + 1] = { x, y, kind, fw, fh, rot or 0 }
    for yy = y, y + fh - 1 do
        for xx = x, x + fw - 1 do
            local edge = (xx == x and yy == y) or (xx == x + fw - 1 and yy == y + fh - 1)
            if block == nil or block == true or (block == "ends" and edge) then
                setTile(tx, xx, yy, P.PROP)
            else
                setTile(tx, xx, yy, P.FLOOR)
            end
            if xx ~= x or yy ~= y then props[#props + 1] = { xx, yy, "_" } end
        end
    end
end

-- Tiles reachable on foot from (sx, sy), side by side only (as Map.lua joins its ground). The marks
-- and the queue are kept between calls (a stamp tells this walk's marks from the last one's).
local function reach(m, sx, sy)
    local w, h, t, FLOOR = m.w, m.h, m.tiles, ns.Map.FLOOR
    local n = w * h
    local st = m.lmReach
    if not st then
        st = { seen = {}, q = {}, stamp = 0 }
        for i = 1, n do st.seen[i] = 0 end
        m.lmReach = st
    end
    st.stamp = st.stamp + 1
    local stamp, seen, q = st.stamp, st.seen, st.q
    local s = sy * w + sx + 1
    if t[s] ~= FLOOR then return 0 end
    seen[s] = stamp
    q[1] = s
    local head, tail = 1, 1
    while head <= tail do
        local i = q[head]
        head = head + 1
        local x = (i - 1) % w
        local a = i - 1
        if x > 0 and seen[a] ~= stamp and t[a] == FLOOR then seen[a] = stamp; tail = tail + 1; q[tail] = a end
        a = i + 1
        if x < w - 1 and seen[a] ~= stamp and t[a] == FLOOR then seen[a] = stamp; tail = tail + 1; q[tail] = a end
        a = i - w
        if a >= 1 and seen[a] ~= stamp and t[a] == FLOOR then seen[a] = stamp; tail = tail + 1; q[tail] = a end
        a = i + w
        if a <= n and seen[a] ~= stamp and t[a] == FLOOR then seen[a] = stamp; tail = tail + 1; q[tail] = a end
    end
    return tail
end

-- Keeps the change if nothing that was reachable has been cut off; otherwise undoes it.
local function commit(tx, ctx)
    local m, FLOOR = tx.m, ns.Map.FLOOR
    local gained, lost = 0, 0
    for i, v in pairs(tx.old) do
        local now = m.tiles[i]
        if v == FLOOR and now ~= FLOOR then lost = lost + 1 elseif v ~= FLOOR and now == FLOOR then gained = gained + 1 end
    end
    local n = reach(m, ctx.sx, ctx.sy)
    if n < ctx.reach - lost + gained then
        undo(tx)
        return false
    end
    ctx.reach = n
    return true
end

---------------------------------------------------------------------------
-- Places in open ground and caves
---------------------------------------------------------------------------
local function tooClose(ctx, x, y, r)
    for _, p in ipairs(ctx.avoid) do
        local dx, dy = x - p[1], y - p[2]
        if dx * dx + dy * dy < (r + p[3]) * (r + p[3]) then return true end
    end
    return false
end

-- Can the plan go here? Every tile it touches must be open ground or loose scenery (never cliff,
-- water, the forest's edge or the stairs).
local function fits(m, plan, x0, y0)
    local P = ns.Map
    local belt = m.belt
    for gy, row in ipairs(plan.grid) do
        for gx = 1, #row do
            if row:sub(gx, gx) ~= " " then
                local x, y = x0 + gx - 1, y0 + gy - 1
                if x < 3 or y < 3 or x >= m.w - 3 or y >= m.h - 3 then return false end
                local i = y * m.w + x + 1
                local t = m.tiles[i]
                if t ~= P.FLOOR and not (t == P.PROP and not (belt and belt[i])) then return false end
                -- (nor the road: a place's scenery does not stand on the way through)
                if m.road and m.road[i] then return false end
            end
        end
    end
    return true
end

local function stampPlan(tx, plan, x0, y0, rng, look)
    local P = ns.Map
    local m = tx.m
    -- Ground first, then single pieces, then the large ones.
    for gy, row in ipairs(plan.grid) do
        for gx = 1, #row do
            local ch = row:sub(gx, gx)
            local x, y = x0 + gx - 1, y0 + gy - 1
            if ch ~= " " then setTile(tx, x, y, P.FLOOR) end
            local kind = CHAR[ch]
            if kind == "ruinwall" and plan.ruin and rng:chance(plan.ruin) then
                piece(tx, "rubble", x, y, 1, 1, 0, false)
            elseif kind == "banner" then
                -- (a standard turned at random showed the camera its edge: a black slat)
                piece(tx, kind, x, y, 1, 1, rng:int(-35, 35), true)
            elseif kind then
                piece(tx, kind, x, y, 1, 1, rng:int(0, 359), not ns.WALK_PROPS[kind])
            elseif ch == "~" then
                piece(tx, "bones", x, y, 1, 1, rng:int(0, 359), false)
            elseif ch == "C" then tx.chests[#tx.chests + 1] = { x, y }
            elseif ch == "H" then tx.shrines[#tx.shrines + 1] = { x, y }
            elseif ch == "E" then tx.guards[#tx.guards + 1] = { x, y }
            elseif ch == "B" then tx.urns[#tx.urns + 1] = { x, y }
            end
        end
    end
    for _, b in ipairs(plan.big or {}) do
        piece(tx, b[1], x0 + b[2], y0 + b[3], b[4], b[5], b[6] or 0, b[7] or true)
    end
end

local function placePlans(m, rng, ctx, list, count)
    local placed = 0
    for _ = 1, count do
        local name = list[rng:int(1, #list)]
        local plan = PLANS[name]
        local ph, pw = #plan.grid, #plan.grid[1]
        local r = max(pw, ph) / 2
        for _ = 1, 70 do
            local x0, y0 = rng:int(3, m.w - pw - 4), rng:int(3, m.h - ph - 4)
            local cx, cy = x0 + pw / 2, y0 + ph / 2
            if not tooClose(ctx, cx, cy, r) and fits(m, plan, x0, y0) then
                local tx = begin(m)
                stampPlan(tx, plan, x0, y0, rng)
                if commit(tx, ctx) then
                    ctx.avoid[#ctx.avoid + 1] = { cx, cy, r + 6 }
                    for _, k in ipairs({ "chests", "shrines", "guards", "urns" }) do
                        for _, p in ipairs(tx[k]) do ctx.out[k][#ctx.out[k] + 1] = p end
                    end
                    ctx.out.places[#ctx.out.places + 1] = { name = name, x = cx, y = cy }
                    placed = placed + 1
                    break
                end
            end
        end
    end
    return placed
end

-- Pools in caves: a blob of water, lava or nothing, never cutting the cave in two.
local function cavePools(m, rng, ctx, n)
    local P = ns.Map
    for _ = 1, n do
        for _ = 1, 30 do
            local x, y = rng:int(6, m.w - 8), rng:int(6, m.h - 8)
            if m.tiles[y * m.w + x + 1] == P.FLOOR and not tooClose(ctx, x, y, 3) then
                -- Only where there is room round it: ground all about.
                local room = true
                for dy = -3, 4 do
                    for dx = -3, 4 do
                        if m:get(x + dx, y + dy) ~= P.FLOOR then room = false end
                    end
                end
                if room then
                    local tx = begin(m)
                    local px, py = x, y
                    for _ = 1, rng:int(4, 9) do
                        for dy = 0, 1 do
                            for dx = 0, 1 do
                                local xx, yy = px + dx, py + dy
                                local ok = true
                                for ey = -1, 1 do
                                    for ex = -1, 1 do
                                        if m:get(xx + ex, yy + ey) == P.WALL then ok = false end
                                    end
                                end
                                if ok then setTile(tx, xx, yy, P.PIT) end
                            end
                        end
                        local d = ({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } })[rng:int(1, 4)]
                        px, py = px + d[1], py + d[2]
                    end
                    -- No pit one tile thin (the banks have no art for it).
                    for i in pairs(tx.old) do
                        if m.tiles[i] == P.PIT then
                            local xx, yy = (i - 1) % m.w, floor((i - 1) / m.w)
                            local ok = false
                            for oy = -1, 0 do
                                for ox = -1, 0 do
                                    if m:get(xx + ox, yy + oy) == P.PIT and m:get(xx + ox + 1, yy + oy) == P.PIT
                                        and m:get(xx + ox, yy + oy + 1) == P.PIT and m:get(xx + ox + 1, yy + oy + 1) == P.PIT then ok = true end
                                end
                            end
                            if not ok then m.tiles[i] = P.FLOOR end
                        end
                    end
                    if commit(tx, ctx) then
                        ctx.avoid[#ctx.avoid + 1] = { x, y, 4 }
                        break
                    end
                end
            end
        end
    end
end

---------------------------------------------------------------------------
-- Dungeon rooms
---------------------------------------------------------------------------
local function free(m, x, y)
    return m:get(x, y) == ns.Map.FLOOR
end

-- What stands between the braziers of each act's boss lair: the kinds in turn, how many, how far out
-- (inside the lair's cleared circle: further out they stood in its walls and were left out).
local LAIR_RING = {
    { kinds = { "barrel", "crate", "column_broken" }, n = 6, r = 5.6 },
    { kinds = { "crystal" }, n = 6, r = 5.6 },
    { kinds = { "mushroom" }, n = 6, r = 5.6 },
    { kinds = { "column", "statue" }, n = 6, r = 5.6 },
    { kinds = { "menhir" }, n = 6, r = 5.6 },
}

local ROOM = {}
-- Coffins in rows down the room, candles at the head of the aisle.
function ROOM.crypt(tx, r, rng)
    local m = tx.m
    for yy = r.y + 2, r.y + r.h - 4, 3 do
        for xx = r.x + 2, r.x + r.w - 3, 2 do
            if free(m, xx, yy) and free(m, xx, yy + 1) then piece(tx, "coffin", xx, yy, 1, 2, 0) end
        end
    end
    local cx = r.x + floor(r.w / 2)
    if free(m, cx, r.y + 1) then piece(tx, "candles", cx, r.y + 1) end
    if rng:chance(0.5) then tx.chests[#tx.chests + 1] = { r.x + r.w - 2, r.y + r.h - 2 } end
    tx.guards[#tx.guards + 1] = { cx, r.y + r.h - 2 }
end
-- The altar at the head of the room, braziers either side, a shrine before it.
function ROOM.chapel(tx, r, rng)
    local m = tx.m
    local cx = r.x + floor(r.w / 2)
    if free(m, cx - 1, r.y + 1) and free(m, cx, r.y + 1) and free(m, cx + 1, r.y + 1) then
        piece(tx, "altar", cx - 1, r.y + 1, 3, 1, 0)
    end
    for _, dx in ipairs({ -3, 3 }) do
        if free(m, cx + dx, r.y + 1) then piece(tx, "brazier", cx + dx, r.y + 1) end
    end
    for _, c in ipairs({ { r.x + 1, r.y + 1 }, { r.x + r.w - 2, r.y + 1 } }) do
        if free(m, c[1], c[2]) and abs(c[1] - cx) > 3 then piece(tx, "statue", c[1], c[2], 1, 1, 0) end
    end
    for _, dx in ipairs({ -2, 2 }) do
        if free(m, cx + dx, r.y + 3) then piece(tx, "candles", cx + dx, r.y + 3) end
    end
    tx.shrines[#tx.shrines + 1] = { cx, r.y + 3 }
end
-- Two rows of columns down the long sides.
function ROOM.hall(tx, r, rng)
    local m = tx.m
    for xx = r.x + 1, r.x + r.w - 2, 3 do
        for _, yy in ipairs({ r.y + 1, r.y + r.h - 2 }) do
            if free(m, xx, yy) then piece(tx, rng:chance(0.8) and "column" or "column_broken", xx, yy) end
        end
    end
    tx.guards[#tx.guards + 1] = { r.x + floor(r.w / 2), r.y + floor(r.h / 2) }
end
-- Crates and barrels in the corners, barrels to break in the middle.
function ROOM.store(tx, r, rng)
    local m = tx.m
    for _, c in ipairs({ { r.x + 1, r.y + 1, 1, 1 }, { r.x + r.w - 2, r.y + 1, -1, 1 }, { r.x + 1, r.y + r.h - 2, 1, -1 },
        { r.x + r.w - 2, r.y + r.h - 2, -1, -1 } }) do
        if rng:chance(0.75) then
            for _, o in ipairs({ { 0, 0 }, { c[3], 0 }, { 0, c[4] } }) do
                local x, y = c[1] + o[1], c[2] + o[2]
                if free(m, x, y) and rng:chance(0.8) then piece(tx, rng:chance(0.5) and "crate" or "barrel", x, y, 1, 1, rng:int(0, 359)) end
            end
        end
    end
    for _ = 1, rng:int(2, 4) do
        tx.urns[#tx.urns + 1] = { r.x + rng:int(3, r.w - 4), r.y + rng:int(2, r.h - 3) }
    end
end
-- Cabinets along the north wall, candles on the floor, a chest.
function ROOM.library(tx, r, rng)
    local m = tx.m
    for xx = r.x + 1, r.x + r.w - 2, 2 do
        if free(m, xx, r.y) then piece(tx, "cabinet", xx, r.y, 1, 1, 0) end
    end
    for _ = 1, 2 do
        local x, y = r.x + rng:int(2, r.w - 3), r.y + rng:int(3, r.h - 2)
        if free(m, x, y) then piece(tx, "candles", x, y) end
    end
    tx.chests[#tx.chests + 1] = { r.x + floor(r.w / 2), r.y + 2 }
end
-- Bones underfoot, statues keeping watch, a coffin or two.
function ROOM.ossuary(tx, r, rng)
    local m = tx.m
    for _ = 1, floor(r.w * r.h / 6) do
        local x, y = r.x + rng:int(1, r.w - 2), r.y + rng:int(1, r.h - 2)
        if free(m, x, y) then piece(tx, "bones", x, y, 1, 1, rng:int(0, 359), false) end
    end
    for _, c in ipairs({ { r.x + 1, r.y + 1 }, { r.x + r.w - 2, r.y + 1 } }) do
        if free(m, c[1], c[2]) then piece(tx, "statue", c[1], c[2], 1, 1, 0) end
    end
    local x, y = r.x + rng:int(2, r.w - 3), r.y + rng:int(2, r.h - 4)
    if free(m, x, y) and free(m, x, y + 1) then piece(tx, "coffin", x, y, 1, 2, 0) end
    tx.guards[#tx.guards + 1] = { r.x + floor(r.w / 2), r.y + floor(r.h / 2) }
end
-- A pit in the middle (water, lava or the void, as the area has), columns at its corners.
function ROOM.pool(tx, r, rng)
    local m, P = tx.m, ns.Map
    local x0, y0, x1, y1 = r.x + 3, r.y + 3, r.x + r.w - 4, r.y + r.h - 4
    if x1 - x0 < 1 or y1 - y0 < 1 then return ROOM.hall(tx, r, rng) end
    for y = y0, y1 do
        for x = x0, x1 do
            if free(m, x, y) then setTile(tx, x, y, P.PIT) end
        end
    end
    for _, c in ipairs({ { x0 - 2, y0 - 2 }, { x1 + 2, y0 - 2 }, { x0 - 2, y1 + 2 }, { x1 + 2, y1 + 2 } }) do
        if free(m, c[1], c[2]) then piece(tx, "column", c[1], c[2]) end
    end
end
-- A seat of power: a statue at the head of the room between braziers, banners, the hoard.
function ROOM.throne(tx, r, rng)
    local m = tx.m
    local cx = r.x + floor(r.w / 2)
    if free(m, cx, r.y + 1) then piece(tx, "statue", cx, r.y + 1, 1, 1, 0) end
    for _, dx in ipairs({ -2, 2 }) do
        if free(m, cx + dx, r.y + 1) then piece(tx, "brazier", cx + dx, r.y + 1) end
    end
    for _, c in ipairs({ { r.x + 1, r.y + 1 }, { r.x + r.w - 2, r.y + 1 } }) do
        if free(m, c[1], c[2]) and abs(c[1] - cx) > 2 then piece(tx, "banner", c[1], c[2], 1, 1, 0) end
    end
    tx.chests[#tx.chests + 1] = { cx, r.y + 3 }
    tx.guards[#tx.guards + 1] = { cx, r.y + floor(r.h / 2) + 1 }
end
-- Glowing caps grown through the floor.
function ROOM.mushrooms(tx, r, rng)
    local m = tx.m
    for _ = 1, floor(r.w * r.h / 12) do
        local x, y = r.x + rng:int(1, r.w - 2), r.y + rng:int(1, r.h - 2)
        if free(m, x, y) and (x - r.x) % 2 == 0 then piece(tx, "mushroom", x, y, 1, 1, rng:int(0, 359)) end
    end
end

-- Torches on the walls: along each room's far (north) wall, and now and then its sides.
local function sconces(m, rng, r)
    local P = ns.Map
    local props = m.townProps
    local start = r.x + rng:int(1, 4)
    for x = start, r.x + r.w - 2, 6 do
        if m:get(x, r.y - 1) == P.WALL and m:get(x, r.y) == P.FLOOR then
            props[#props + 1] = { x, r.y - 1, "sconce", 1, 1, 0 }
        end
    end
    for _, s in ipairs({ { r.x - 1, 90, 1 }, { r.x + r.w, -90, -1 } }) do
        if rng:chance(0.5) then
            local y = r.y + floor(r.h / 2)
            if m:get(s[1], y) == P.WALL and m:get(s[1] + s[3], y) == P.FLOOR then
                props[#props + 1] = { s[1], y, "sconce", 1, 1, s[2] }
            end
        end
    end
end

-- Doors where corridors come into a room (a corridor is three tiles wide): a run of open tiles on the
-- room's wall line with wall at both ends.
local function roomDoors(m, rng, r, out, taken, ctx)
    local P = ns.Map
    local lines = {
        { axis = "x", fixed = r.y - 1, a = r.x - 1, b = r.x + r.w },
        { axis = "x", fixed = r.y + r.h, a = r.x - 1, b = r.x + r.w },
        { axis = "y", fixed = r.x - 1, a = r.y - 1, b = r.y + r.h },
        { axis = "y", fixed = r.x + r.w, a = r.y - 1, b = r.y + r.h },
    }
    for _, L in ipairs(lines) do
        local function at(k)
            if L.axis == "x" then return m:get(k, L.fixed) end
            return m:get(L.fixed, k)
        end
        local k = L.a
        while k <= L.b do
            if at(k) == P.FLOOR then
                local s0 = k
                while k <= L.b and at(k) == P.FLOOR do k = k + 1 end
                local n = k - s0
                if n == 3 and at(s0 - 1) == P.WALL and at(k) == P.WALL and rng:chance(0.55) then
                    local x, y = (L.axis == "x") and s0 or L.fixed, (L.axis == "x") and L.fixed or s0
                    local key = y * m.w + x
                    local cx, cy = x + ((L.axis == "x") and 1.5 or 0.5), y + ((L.axis == "x") and 0.5 or 1.5)
                    if not taken[key] and not tooClose(ctx, cx, cy, 1) then
                        taken[key] = true
                        out.doors[#out.doors + 1] = { x, y, L.axis, n }
                    end
                end
            else
                k = k + 1
            end
        end
    end
end

-- A dart trap in a side wall, shooting across the room at whoever crosses its line.
local function roomTrap(m, rng, r, out, taken)
    local P = ns.Map
    for _ = 1, 4 do
        local west = rng:chance(0.5)
        local x = west and (r.x - 1) or (r.x + r.w)
        local y = r.y + rng:int(1, r.h - 2)
        local dx = west and 1 or -1
        if m:get(x, y) == P.WALL and m:get(x, y - 1) == P.WALL and m:get(x, y + 1) == P.WALL and m:get(x + dx, y) == P.FLOOR
            and not taken[y * m.w + x] then
            taken[y * m.w + x] = true
            out.traps[#out.traps + 1] = { x, y, dx, 0 }
            return
        end
    end
end

---------------------------------------------------------------------------
-- Roads: the way through open ground, worn into it.
---------------------------------------------------------------------------
local function roads(m)
    if not m.spine then return end
    local road = {}
    local w = m.w
    for _, p in ipairs(m.spine) do
        local r = p[3] or 1.35
        for y = floor(p[2] - r), floor(p[2] + r) do
            for x = floor(p[1] - r), floor(p[1] + r) do
                local dx, dy = x + 0.5 - p[1], y + 0.5 - p[2]
                if dx * dx + dy * dy <= r * r and x >= 0 and y >= 0 and x < w and y < m.h then
                    local i = y * w + x + 1
                    local t = m.tiles[i]
                    -- (a tree or rock stood in the middle of the road, the road bent round it: the
                    -- road is cleared of them, where the tree line pushes into the field as well)
                    if t == ns.Map.PROP and x > 0 and y > 0 and x < w - 1 and y < m.h - 1 then m.tiles[i] = ns.Map.FLOOR; t = ns.Map.FLOOR end
                    if t ~= ns.Map.WALL and t ~= ns.Map.PROP then road[i] = true end
                end
            end
        end
    end
    m.road = road
    m.spine = nil
end

---------------------------------------------------------------------------
-- Entry point: Map.Generate calls this once the ground, the way in and the way on are laid down.
-- avoid: { {x, y, radius}, ... } kept clear. Returns the spots the places hold.
---------------------------------------------------------------------------
function LM.Place(m, rng, zone, avoid)
    local out = { chests = {}, shrines = {}, guards = {}, urns = {}, places = {}, doors = {}, traps = {} }
    if not m.townProps then m.townProps = {} end
    local sx, sy = floor(m.spawn.x), floor(m.spawn.y)
    local ctx = { sx = sx, sy = sy, avoid = {}, out = out }
    for _, a in ipairs(avoid or {}) do ctx.avoid[#ctx.avoid + 1] = a end
    ctx.reach = reach(m, sx, sy)
    if ctx.reach == 0 then m.lmReach = nil; return out end
    local look = zone.tiles
    local scale = ns.Map.SCALE or 1
    if zone.gen == "field" then
        roads(m)
        local list = OUTDOOR[look] or OUTDOOR.shore
        placePlans(m, rng, ctx, list, floor(rng:int(2, 3) * scale + 0.5))
    elseif zone.gen == "cave" then
        cavePools(m, rng, ctx, CAVE_POOLS[look] or 2)
        local list = CAVE[look] or CAVE.grotto
        placePlans(m, rng, ctx, list, floor(rng:int(1, 2) * scale + 0.5))
    elseif m.rooms then
        local themes = ROOMS[look] or { "store", "crypt", "hall", "chapel" }
        local taken = {}
        for _, r in ipairs(m.rooms) do
            sconces(m, rng, r)
            roomDoors(m, rng, r, out, taken, ctx)
            if rng:chance(0.14) then roomTrap(m, rng, r, out, taken) end
            local cx, cy = r.x + r.w / 2, r.y + r.h / 2
            if rng:chance(0.8) and not tooClose(ctx, cx, cy, max(r.w, r.h) / 2) then
                local theme = themes[rng:int(1, #themes)]
                local tx = begin(m)
                ROOM[theme](tx, r, rng)
                if commit(tx, ctx) then
                    for _, k in ipairs({ "chests", "shrines", "guards", "urns" }) do
                        for _, p in ipairs(tx[k]) do
                            if m:get(p[1], p[2]) == ns.Map.FLOOR then out[k][#out[k] + 1] = p end
                        end
                    end
                    out.places[#out.places + 1] = { name = theme, x = cx, y = cy }
                end
            end
        end
    end
    m.rooms = nil
    -- The boss's lair: braziers burning in a ring round it, and between them what tells one lair from
    -- another (each act's boss held the same square of braziers): the drowned captain's salvage, the
    -- glacier's ice, the sporelord's caps, the eclipse's colonnade, the summit's standing stones.
    if m.bossSpot then
        local bx, by = m.bossSpot.x, m.bossSpot.y
        local tx = begin(m)
        for k = 0, 5 do
            local a = k * math.pi / 3 + 0.3
            local x, y = floor(bx + math.cos(a) * 5), floor(by + math.sin(a) * 5)
            if free(m, x, y) then piece(tx, "brazier", x, y) end
        end
        commit(tx, ctx)
        local ring = LAIR_RING[zone.act or 1]
        if ring then
            for k = 0, ring.n - 1 do
                local a = (k + 0.5) * math.pi * 2 / ring.n + 0.3
                local x, y = floor(bx + math.cos(a) * ring.r), floor(by + math.sin(a) * ring.r)
                if free(m, x, y) then
                    local t = begin(m)
                    piece(t, ring.kinds[k % #ring.kinds + 1], x, y)
                    commit(t, ctx)
                end
            end
        end
        -- Scattered about the boss's feet, nothing that blocks.
        for k = 0, 5 do
            local a = k * 1.9 + 0.7
            local d = 2.2 + (k % 3) * 0.9
            local x, y = floor(bx + math.cos(a) * d), floor(by + math.sin(a) * d)
            if free(m, x, y) then
                local t = begin(m)
                piece(t, (zone.act == 4 or zone.act == 5) and (k % 2 == 0 and "candles" or "rubble") or "bones", x, y, 1, 1, 0, false)
                commit(t, ctx)
            end
        end
    end
    m.lmReach = nil
    return out
end
