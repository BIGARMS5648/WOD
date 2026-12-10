-- Ashen Abyss: map generation, field of view and pathfinding.
local ADDON, ns = ...
local floor, abs, min, max, sqrt = math.floor, math.abs, math.min, math.max, math.sqrt

local Map = {}
Map.__index = Map
ns.Map = Map

-- WALL blocks movement and sight; PIT (water, chasm) and PROP (tree, rock, pillar) block
-- movement only.
local WALL, FLOOR, PIT, PROP = 0, 1, 2, 3
-- How much larger than the first maps every area is, along each side. Areas are meant to take a
-- minute or two to cross on foot, as in the genre's classics, not a quarter of a minute.
local SCALE = 2.2
Map.SCALE = SCALE
local function scaled(n) return math.max(1, math.floor(n * SCALE + 0.5)) end
Map.WALL, Map.FLOOR, Map.PIT, Map.PROP = WALL, FLOOR, PIT, PROP

function Map.New(w, h)
    local m = setmetatable({
        w = w, h = h, tiles = {}, explored = {}, vis = {}, visStamp = 0,
        objects = {}, spawns = {},
        flow = { d = {}, s = {}, stamp = 0 },
        pf = { g = {}, from = {}, gs = {}, closed = {}, stamp = 0 },
        bfsState = { s = {}, stamp = 0 },
    }, Map)
    for i = 1, w * h do m.tiles[i] = WALL end
    return m
end

function Map:get(x, y)
    if x < 0 or y < 0 or x >= self.w or y >= self.h then return WALL end
    return self.tiles[y * self.w + x + 1]
end

function Map:set(x, y, v)
    if x < 0 or y < 0 or x >= self.w or y >= self.h then return end
    self.tiles[y * self.w + x + 1] = v
end

function Map:walkable(x, y)
    if x < 0 or y < 0 or x >= self.w or y >= self.h then return false end
    return self.tiles[y * self.w + x + 1] == FLOOR
end

function Map:opaque(x, y)
    if x < 0 or y < 0 or x >= self.w or y >= self.h then return true end
    local i = y * self.w + x + 1
    if self.tiles[i] == WALL then return true end
    -- A shut door hides what is behind it.
    local d = self.doorAt and self.doorAt[i]
    return d ~= nil and not d.used
end

-- Is there a shut door on this tile?
function Map:doorShut(x, y)
    local d = self.doorAt and self.doorAt[floor(y) * self.w + floor(x) + 1]
    return d ~= nil and not d.used
end

-- canFit for those that cannot open doors (monsters, companions): a shut door stops them.
function Map:canPass(x, y, m)
    if not self:canFit(x, y, m) then return false end
    if not self.doorAt then return true end
    m = m or 0.3
    return not (self:doorShut(x - m, y - m) or self:doorShut(x + m, y - m) or self:doorShut(x - m, y + m) or self:doorShut(x + m, y + m))
end

-- Can a point-sized entity stand at this continuous position?
function Map:canStand(x, y)
    return self:walkable(floor(x), floor(y))
end

-- Can a body of the given half-width stand here?
function Map:canFit(x, y, m)
    m = m or 0.3
    return self:walkable(floor(x - m), floor(y - m)) and self:walkable(floor(x + m), floor(y - m))
        and self:walkable(floor(x - m), floor(y + m)) and self:walkable(floor(x + m), floor(y + m))
end

function Map:isOpen(x, y)
    for dy = -1, 1 do
        for dx = -1, 1 do
            if not self:walkable(x + dx, y + dy) then return false end
        end
    end
    return true
end

---------------------------------------------------------------------------
-- Lines
---------------------------------------------------------------------------
-- Sight line between two continuous points (walls block, pits do not).
-- Exact grid traversal: every tile the segment crosses is tested, so a projectile
-- flying along the same segment can never hit a wall the check missed.
function Map:los(x0, y0, x1, y1)
    local w, h, tiles, doors = self.w, self.h, self.tiles, self.doorAt
    local tx, ty = floor(x0), floor(y0)
    local ex, ey = floor(x1), floor(y1)
    if tx == ex and ty == ey then return true end
    local dx, dy = x1 - x0, y1 - y0
    local stepX, stepY = (dx > 0) and 1 or -1, (dy > 0) and 1 or -1
    local big = 1e30
    local tDeltaX, tDeltaY, tMaxX, tMaxY = big, big, big, big
    if dx ~= 0 then
        tDeltaX = abs(1 / dx)
        tMaxX = ((dx > 0) and (tx + 1 - x0) or (x0 - tx)) * tDeltaX
    end
    if dy ~= 0 then
        tDeltaY = abs(1 / dy)
        tMaxY = ((dy > 0) and (ty + 1 - y0) or (y0 - ty)) * tDeltaY
    end
    for _ = 1, 400 do
        if tMaxX < tMaxY then
            tMaxX = tMaxX + tDeltaX
            tx = tx + stepX
        else
            tMaxY = tMaxY + tDeltaY
            ty = ty + stepY
        end
        if tx == ex and ty == ey then return true end
        if tx < 0 or ty < 0 or tx >= w or ty >= h or tiles[ty * w + tx + 1] == WALL then return false end
        local d = doors and doors[ty * w + tx + 1]
        if d and not d.used then return false end
    end
    return true
end

-- Straight walkable line for a body with the given margin.
function Map:walkLine(x0, y0, x1, y1, m)
    m = m or 0.3
    local dx, dy = x1 - x0, y1 - y0
    local d = sqrt(dx * dx + dy * dy)
    local steps = floor(d / 0.3) + 1
    local sx, sy = dx / steps, dy / steps
    for i = 1, steps do
        if not self:canFit(x0 + sx * i, y0 + sy * i, m) then return false end
    end
    return true
end

-- The walls that stop the eye. A small knot of wall standing free on the floor (a heap of rock in
-- a cave, a pillar in a hall: clear of the map's edge, a few tiles across) is looked over from
-- the camera's height, and the floor beyond it shows: a heap at the hero's side otherwise left
-- a black wedge of never-seen ground across a quarter of the view. Longer runs of wall between
-- rooms still close them off; in the built halls only a pillar's knot, as the masonry stands
-- taller than a heap. (Sight only: missiles and bodies are stopped as before.)
local KNOT_TILES, KNOT_SPAN = 40, 7
local PILLAR_TILES, PILLAR_SPAN = 16, 4
function Map:sightWalls()
    if self.eyeWall then return self.eyeWall end
    local w, h, tiles = self.w, self.h, self.tiles
    local most, span = KNOT_TILES, KNOT_SPAN
    if self.gen == "rooms" then most, span = PILLAR_TILES, PILLAR_SPAN end
    local block, seen = {}, {}
    for i = 1, w * h do
        if tiles[i] == WALL and not seen[i] then
            local knot, todo, edge = {}, { i }, false
            local x0, y0, x1, y1 = w, h, -1, -1
            seen[i] = true
            while #todo > 0 do
                local j = todo[#todo]
                todo[#todo] = nil
                knot[#knot + 1] = j
                local x, y = (j - 1) % w, floor((j - 1) / w)
                if x < x0 then x0 = x end
                if x > x1 then x1 = x end
                if y < y0 then y0 = y end
                if y > y1 then y1 = y end
                if x == 0 or y == 0 or x == w - 1 or y == h - 1 then edge = true end
                for dy = -1, 1 do
                    local yy = y + dy
                    if yy >= 0 and yy < h then
                        for dx = -1, 1 do
                            local xx = x + dx
                            local k = yy * w + xx + 1
                            if xx >= 0 and xx < w and tiles[k] == WALL and not seen[k] then
                                seen[k] = true
                                todo[#todo + 1] = k
                            end
                        end
                    end
                end
            end
            local free = not edge and #knot <= most and x1 - x0 < span and y1 - y0 < span
            if not free then
                for _, j in ipairs(knot) do block[j] = true end
            end
        end
    end
    self.eyeWall = block
    return block
end

-- Tile-to-tile sight used by the field of view (Bresenham, end tile excluded).
local function tileLine(self, x0, y0, x1, y1)
    local dx, dy = abs(x1 - x0), abs(y1 - y0)
    local sx = (x0 < x1) and 1 or -1
    local sy = (y0 < y1) and 1 or -1
    local err = dx - dy
    local x, y = x0, y0
    local w, block = self.w, self.eyeWall or self:sightWalls()
    while true do
        if x == x1 and y == y1 then return true end
        if (x ~= x0 or y ~= y0) and block[y * w + x + 1] then return false end
        local e2 = 2 * err
        if e2 > -dy then err = err - dy; x = x + sx end
        if e2 < dx then err = err + dx; y = y + sy end
    end
end

-- Marks visible tiles around (px, py). Returns true when new tiles were explored.
function Map:computeFOV(px, py, radius)
    self.visStamp = self.visStamp + 1
    local stamp = self.visStamp
    local cx, cy = floor(px), floor(py)
    local w, h = self.w, self.h
    local vis, explored = self.vis, self.explored
    local newly = false
    local r2 = radius * radius + radius
    for dy = -radius, radius do
        local ty = cy + dy
        if ty >= 0 and ty < h then
            for dx = -radius, radius do
                local tx = cx + dx
                if tx >= 0 and tx < w and dx * dx + dy * dy <= r2 then
                    local near = (dx >= -1 and dx <= 1 and dy >= -1 and dy <= 1)
                    if near or tileLine(self, cx, cy, tx, ty) then
                        local i = ty * w + tx + 1
                        vis[i] = stamp
                        if not explored[i] then explored[i] = true; newly = true end
                    end
                end
            end
        end
    end
    return newly
end

function Map:isVisible(x, y)
    if x < 0 or y < 0 or x >= self.w or y >= self.h then return false end
    return self.vis[y * self.w + x + 1] == self.visStamp
end

function Map:isExplored(x, y)
    if x < 0 or y < 0 or x >= self.w or y >= self.h then return false end
    return self.explored[y * self.w + x + 1] == true
end

function Map:revealAll()
    for i = 1, self.w * self.h do self.explored[i] = true end
end

---------------------------------------------------------------------------
-- Pathfinding (A* on the tile grid, no corner cutting)
---------------------------------------------------------------------------
local DIRS = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 }, { 1, 1 }, { 1, -1 }, { -1, 1 }, { -1, -1 } }
Map.DIRS = DIRS

local heapI, heapF, heapN = {}, {}, 0
local function heapPush(i, f)
    heapN = heapN + 1
    local n = heapN
    while n > 1 do
        local p = floor(n / 2)
        if heapF[p] <= f then break end
        heapI[n], heapF[n] = heapI[p], heapF[p]
        n = p
    end
    heapI[n], heapF[n] = i, f
end
local function heapPop()
    local top = heapI[1]
    local li, lf = heapI[heapN], heapF[heapN]
    heapN = heapN - 1
    local n = 1
    while true do
        local c = n * 2
        if c > heapN then break end
        if c < heapN and heapF[c + 1] < heapF[c] then c = c + 1 end
        if heapF[c] >= lf then break end
        heapI[n], heapF[n] = heapI[c], heapF[c]
        n = c
    end
    heapI[n], heapF[n] = li, lf
    return top
end

function Map:nearestWalkable(tx, ty, radius)
    if self:walkable(tx, ty) then return tx, ty end
    for r = 1, radius or 4 do
        local best, bd
        for dy = -r, r do
            for dx = -r, r do
                if max(abs(dx), abs(dy)) == r and self:walkable(tx + dx, ty + dy) then
                    local d = dx * dx + dy * dy
                    if not bd or d < bd then bd = d; best = { tx + dx, ty + dy } end
                end
            end
        end
        if best then return best[1], best[2] end
    end
    return nil
end

-- Returns a list of waypoints (tile centers) from (sx, sy) to (tx, ty), or nil.
function Map:findPath(sx, sy, tx, ty, maxExpand)
    sx, sy, tx, ty = floor(sx), floor(sy), floor(tx), floor(ty)
    local gx, gy = self:nearestWalkable(tx, ty, 4)
    if not gx then return nil end
    tx, ty = gx, gy
    if sx == tx and sy == ty then return {} end
    if not self:walkable(sx, sy) then
        local nx, ny = self:nearestWalkable(sx, sy, 2)
        if not nx then return nil end
        sx, sy = nx, ny
    end
    local w, tiles = self.w, self.tiles
    local pf = self.pf
    pf.stamp = pf.stamp + 1
    local stamp, g, from, gs, closed = pf.stamp, pf.g, pf.from, pf.gs, pf.closed
    heapN = 0
    local start = sy * w + sx + 1
    local goal = ty * w + tx + 1
    g[start], gs[start], from[start] = 0, stamp, 0
    heapPush(start, 0)
    local expanded, limit = 0, maxExpand or 8000
    local found = false
    while heapN > 0 do
        local cur = heapPop()
        if closed[cur] ~= stamp then
            closed[cur] = stamp
            if cur == goal then found = true; break end
            expanded = expanded + 1
            if expanded > limit then break end
            local cx = (cur - 1) % w
            local cy = (cur - 1 - cx) / w
            local cg = g[cur]
            for d = 1, 8 do
                local dx, dy = DIRS[d][1], DIRS[d][2]
                local nx, ny = cx + dx, cy + dy
                if nx >= 0 and ny >= 0 and nx < w and ny < self.h then
                    local ni = ny * w + nx + 1
                    if tiles[ni] == FLOOR and closed[ni] ~= stamp then
                        local ok = true
                        local cost = 1
                        if d > 4 then
                            cost = 1.4142
                            if tiles[cy * w + nx + 1] ~= FLOOR or tiles[ny * w + cx + 1] ~= FLOOR then ok = false end
                        end
                        if ok then
                            local ng = cg + cost
                            if gs[ni] ~= stamp or ng < g[ni] then
                                g[ni], gs[ni], from[ni] = ng, stamp, cur
                                local hx, hy = abs(nx - tx), abs(ny - ty)
                                local hh = (hx > hy) and (hx + 0.4142 * hy) or (hy + 0.4142 * hx)
                                heapPush(ni, ng + hh)
                            end
                        end
                    end
                end
            end
        end
    end
    if not found then return nil end
    local rev, n = {}, 0
    local cur = goal
    while cur ~= start and cur ~= 0 do
        n = n + 1
        rev[n] = cur
        cur = from[cur]
    end
    local path = {}
    for i = n, 1, -1 do
        local c = rev[i]
        local cx = (c - 1) % w
        local cy = (c - 1 - cx) / w
        path[#path + 1] = { x = cx + 0.5, y = cy + 0.5 }
    end
    return path
end

-- Drops waypoints that can be skipped in a straight walkable line.
function Map:smoothPath(x0, y0, path)
    local out = {}
    local cx, cy = x0, y0
    local i, n = 1, #path
    while i <= n do
        local j = min(n, i + 14)
        while j > i and not self:walkLine(cx, cy, path[j].x, path[j].y, 0.32) do j = j - 1 end
        out[#out + 1] = path[j]
        cx, cy = path[j].x, path[j].y
        i = j + 1
    end
    return out
end

---------------------------------------------------------------------------
-- Flow field toward the player (monsters walk downhill on it)
---------------------------------------------------------------------------
local qx, qy, qd = {}, {}, {}

function Map:buildFlow(px, py, radius)
    local f = self.flow
    f.stamp = f.stamp + 1
    local stamp, fd, fs = f.stamp, f.d, f.s
    local w, h, tiles = self.w, self.h, self.tiles
    local sx, sy = floor(px), floor(py)
    if not self:walkable(sx, sy) then return end
    local head, tail = 1, 1
    qx[1], qy[1], qd[1] = sx, sy, 0
    local si = sy * w + sx + 1
    fd[si], fs[si] = 0, stamp
    while head <= tail do
        local cx, cy, cd = qx[head], qy[head], qd[head]
        head = head + 1
        if cd < radius then
            for d = 1, 8 do
                local dx, dy = DIRS[d][1], DIRS[d][2]
                local nx, ny = cx + dx, cy + dy
                if nx >= 0 and ny >= 0 and nx < w and ny < h then
                    local ni = ny * w + nx + 1
                    if tiles[ni] == FLOOR and fs[ni] ~= stamp then
                        if d <= 4 or (tiles[cy * w + nx + 1] == FLOOR and tiles[ny * w + cx + 1] == FLOOR) then
                            fd[ni], fs[ni] = cd + 1, stamp
                            tail = tail + 1
                            qx[tail], qy[tail], qd[tail] = nx, ny, cd + 1
                        end
                    end
                end
            end
        end
    end
end

function Map:flowAt(x, y)
    if x < 0 or y < 0 or x >= self.w or y >= self.h then return nil end
    local i = y * self.w + x + 1
    local f = self.flow
    if f.s[i] == f.stamp then return f.d[i] end
    return nil
end

-- Next tile to step onto when walking toward the flow source.
function Map:flowStep(tx, ty)
    local best, bx, by = self:flowAt(tx, ty), nil, nil
    if not best then return nil end
    local w, tiles = self.w, self.tiles
    for d = 1, 8 do
        local dx, dy = DIRS[d][1], DIRS[d][2]
        local nx, ny = tx + dx, ty + dy
        local v = self:flowAt(nx, ny)
        if v and v < best then
            if d <= 4 or (tiles[ty * w + nx + 1] == FLOOR and tiles[ny * w + tx + 1] == FLOOR) then
                best, bx, by = v, nx, ny
            end
        end
    end
    return bx, by
end

---------------------------------------------------------------------------
-- Breadth-first helpers
---------------------------------------------------------------------------
-- Generic BFS over walkable tiles from (sx, sy). visit(x, y, dist) may return true to stop;
-- pass(x, y) limits which tiles are entered. Returns the stopping tile.
function Map:bfs(sx, sy, visit, pass, maxDist)
    local b = self.bfsState
    b.stamp = b.stamp + 1
    local stamp, bs = b.stamp, b.s
    local w, h, tiles = self.w, self.h, self.tiles
    sx, sy = floor(sx), floor(sy)
    if not self:walkable(sx, sy) then
        local nx, ny = self:nearestWalkable(sx, sy, 2)
        if not nx then return nil end
        sx, sy = nx, ny
    end
    local head, tail = 1, 1
    qx[1], qy[1], qd[1] = sx, sy, 0
    bs[sy * w + sx + 1] = stamp
    while head <= tail do
        local cx, cy, cd = qx[head], qy[head], qd[head]
        head = head + 1
        if visit(cx, cy, cd) then return cx, cy, cd end
        if not maxDist or cd < maxDist then
            for d = 1, 8 do
                local dx, dy = DIRS[d][1], DIRS[d][2]
                local nx, ny = cx + dx, cy + dy
                if nx >= 0 and ny >= 0 and nx < w and ny < h then
                    local ni = ny * w + nx + 1
                    if tiles[ni] == FLOOR and bs[ni] ~= stamp
                        and (d <= 4 or (tiles[cy * w + nx + 1] == FLOOR and tiles[ny * w + cx + 1] == FLOOR))
                        and (not pass or pass(nx, ny)) then
                        bs[ni] = stamp
                        tail = tail + 1
                        qx[tail], qy[tail], qd[tail] = nx, ny, cd + 1
                    end
                end
            end
        end
    end
    return nil
end

-- Nearest explored walkable tile that borders unexplored space.
function Map:nearestFrontier(px, py)
    local explored, w, h = self.explored, self.w, self.h
    local function visit(x, y)
        if x > 0 and not explored[y * w + x] then return true end
        if x < w - 1 and not explored[y * w + x + 2] then return true end
        if y > 0 and not explored[(y - 1) * w + x + 1] then return true end
        if y < h - 1 and not explored[(y + 1) * w + x + 1] then return true end
        return false
    end
    local function pass(x, y) return explored[y * w + x + 1] == true end
    return self:bfs(px, py, visit, pass)
end

---------------------------------------------------------------------------
-- Generation
---------------------------------------------------------------------------
local function carveRect(m, x, y, w, h)
    for yy = y, y + h - 1 do
        for xx = x, x + w - 1 do
            if xx >= 2 and yy >= 2 and xx < m.w - 2 and yy < m.h - 2 then m:set(xx, yy, FLOOR) end
        end
    end
end

local function carveCircle(m, cx, cy, r)
    for yy = cy - r, cy + r do
        for xx = cx - r, cx + r do
            local dx, dy = xx - cx, yy - cy
            if dx * dx + dy * dy <= r * r + 1 and xx >= 2 and yy >= 2 and xx < m.w - 2 and yy < m.h - 2 then
                m:set(xx, yy, FLOOR)
            end
        end
    end
end

local function corridor(m, x0, y0, x1, y1, rng)
    local function hline(xa, xb, y)
        for x = min(xa, xb) - 1, max(xa, xb) + 1 do carveRect(m, x, y - 1, 1, 3) end
    end
    local function vline(ya, yb, x)
        for y = min(ya, yb) - 1, max(ya, yb) + 1 do carveRect(m, x - 1, y, 3, 1) end
    end
    if rng:chance(0.5) then
        hline(x0, x1, y0); vline(y0, y1, x1)
    else
        vline(y0, y1, x0); hline(x0, x1, y1)
    end
end

local function genRooms(m, rng)
    local rooms, tries = {}, 0
    local want = floor(m.w * m.h / 350)
    while #rooms < want and tries < 600 do
        tries = tries + 1
        local rw, rh = rng:int(8, 13), rng:int(7, 11)
        local rx, ry = rng:int(3, m.w - rw - 4), rng:int(3, m.h - rh - 4)
        local ok = true
        for _, r in ipairs(rooms) do
            if rx < r.x + r.w + 3 and r.x < rx + rw + 3 and ry < r.y + r.h + 3 and r.y < ry + rh + 3 then
                ok = false; break
            end
        end
        if ok then
            rooms[#rooms + 1] = { x = rx, y = ry, w = rw, h = rh, cx = floor(rx + rw / 2), cy = floor(ry + rh / 2) }
            carveRect(m, rx, ry, rw, rh)
        end
    end
    for i = 2, #rooms do
        local a, best, bd = rooms[i], nil, nil
        for j = 1, i - 1 do
            local b = rooms[j]
            local d = abs(a.cx - b.cx) + abs(a.cy - b.cy)
            if not bd or d < bd then bd = d; best = b end
        end
        corridor(m, a.cx, a.cy, best.cx, best.cy, rng)
    end
    for _ = 1, 2 + floor(want / 5) do
        local a, b = rng:pick(rooms), rng:pick(rooms)
        if a ~= b then corridor(m, a.cx, a.cy, b.cx, b.cy, rng) end
    end
    m.rooms = rooms
    -- A few pillars to break up the larger rooms.
    for _, r in ipairs(rooms) do
        if r.w >= 11 and r.h >= 10 and rng:chance(0.6) then
            -- Two tiles square: the wall art has no piece for a wall one tile thin.
            for _, c in ipairs({ { r.x + 2, r.y + 2 }, { r.x + r.w - 4, r.y + 2 }, { r.x + 2, r.y + r.h - 4 }, { r.x + r.w - 4, r.y + r.h - 4 } }) do
                for dy = 0, 1 do
                    for dx = 0, 1 do m:set(c[1] + dx, c[2] + dy, WALL) end
                end
            end
        end
    end
end

-- A cave as the genre's are: chambers in the rock joined by winding passages, some of them ending
-- in a chamber of their own, a loop here and there; the rest solid rock. (Rock left as noise, at
-- the size the areas grew to, had opened the whole map into one hall pocked with pillars - three
-- quarters of it open ground, twice the walking of an area outdoors.)
local function genCave(m, rng)
    local w, h = m.w, m.h
    local t = m.tiles
    for i = 1, w * h do t[i] = WALL end
    local EDGE = 4
    local function dig(cx, cy, r)
        local r2 = r * r
        for yy = floor(cy - r), floor(cy + r) + 1 do
            for xx = floor(cx - r), floor(cx + r) + 1 do
                if xx >= EDGE and yy >= EDGE and xx < w - EDGE and yy < h - EDGE then
                    local dx, dy = xx + 0.5 - cx, yy + 0.5 - cy
                    if dx * dx + dy * dy <= r2 then t[yy * w + xx + 1] = FLOOR end
                end
            end
        end
    end
    -- The chambers, apart from one another: each a few round hollows run together.
    local halls, tries = {}, 0
    local want = max(6, floor(w * h / 1300))
    while #halls < want and tries < 3000 do
        tries = tries + 1
        local r = rng:range(5, 10.5)
        local lo = EDGE + 2 + r
        if w - lo > lo and h - lo > lo then
            local x, y = rng:range(lo, w - lo), rng:range(lo, h - lo)
            local ok = true
            for _, c in ipairs(halls) do
                local dx, dy, need = c.x - x, c.y - y, c.r + r + 7
                if dx * dx + dy * dy < need * need then ok = false; break end
            end
            if ok then halls[#halls + 1] = { x = x, y = y, r = r } end
        end
    end
    for _, c in ipairs(halls) do
        dig(c.x, c.y, c.r * 0.75)
        for _ = 1, rng:int(2, 4) do
            local a, d = rng:range(0, 6.283), rng:range(0.25, 0.6) * c.r
            dig(c.x + math.cos(a) * d, c.y + math.sin(a) * d, c.r * rng:range(0.45, 0.7))
        end
    end
    -- The passages: each wanders, leaning toward where it goes; its width swells and narrows.
    local spine = {}
    local function passage(a, b)
        local x, y = a.x, a.y
        local head = math.atan(b.y - y, b.x - x)
        local r = rng:range(2.1, 3.1)
        for _ = 1, 4000 do
            local dx, dy = b.x - x, b.y - y
            if dx * dx + dy * dy < 4 then break end
            local turn = math.atan(dy, dx) - head
            while turn > math.pi do turn = turn - 2 * math.pi end
            while turn < -math.pi do turn = turn + 2 * math.pi end
            head = head + turn * 0.16 + rng:range(-0.42, 0.42)
            x = max(EDGE + 2, min(w - EDGE - 3, x + math.cos(head) * 0.8))
            y = max(EDGE + 2, min(h - EDGE - 3, y + math.sin(head) * 0.8))
            r = max(1.9, min(3.4, r + rng:range(-0.22, 0.22)))
            dig(x, y, r)
            spine[#spine + 1] = x
            spine[#spine + 1] = y
        end
    end
    -- Joined as a tree (each chamber to the nearest already joined), then a few loops.
    local inTree, joined = { [1] = true }, {}
    for _ = 2, #halls do
        local bi, bj, bd
        for i = 1, #halls do
            if inTree[i] then
                for j = 1, #halls do
                    if not inTree[j] then
                        local dx, dy = halls[i].x - halls[j].x, halls[i].y - halls[j].y
                        local d = dx * dx + dy * dy
                        if not bd or d < bd then bi, bj, bd = i, j, d end
                    end
                end
            end
        end
        inTree[bj] = true
        joined[bi .. "," .. bj], joined[bj .. "," .. bi] = true, true
        passage(halls[bi], halls[bj])
    end
    for _ = 1, floor(#halls / 5) do
        local i = rng:int(1, #halls)
        local bj, bd
        for j = 1, #halls do
            if j ~= i and not joined[i .. "," .. j] then
                local dx, dy = halls[i].x - halls[j].x, halls[i].y - halls[j].y
                local d = dx * dx + dy * dy
                if not bd or d < bd then bj, bd = j, d end
            end
        end
        if bj and bd < 60 * 60 then
            joined[i .. "," .. bj], joined[bj .. "," .. i] = true, true
            passage(halls[i], halls[bj])
        end
    end
    -- The rock's face roughened: the edge picked at, then smoothed, as water wears it.
    for y = EDGE, h - EDGE - 1 do
        for x = EDGE, w - EDGE - 1 do
            local i = y * w + x + 1
            local edge = t[i - 1] ~= t[i + 1] or t[i - w] ~= t[i + w]
            if edge and rng:chance(0.45) then t[i] = (t[i] == WALL) and FLOOR or WALL end
        end
    end
    for _ = 1, 2 do
        local nt = {}
        for y = 0, h - 1 do
            for x = 0, w - 1 do
                local i = y * w + x + 1
                if x < EDGE or y < EDGE or x >= w - EDGE or y >= h - EDGE then
                    nt[i] = WALL
                else
                    local walls = 0
                    for dy = -1, 1 do
                        for dx = -1, 1 do
                            if t[i + dy * w + dx] == WALL then walls = walls + 1 end
                        end
                    end
                    nt[i] = (walls >= 5) and WALL or FLOOR
                end
            end
        end
        t = nt
    end
    m.tiles = t
    -- A rock or two standing in the larger chambers, open ground all round it, to fight round.
    for _, c in ipairs(halls) do
        if c.r >= 7.5 then
            for _ = 1, rng:int(1, 2) do
                local a, d = rng:range(0, 6.283), c.r * rng:range(0.3, 0.5)
                local px, py = floor(c.x + math.cos(a) * d), floor(c.y + math.sin(a) * d)
                local ok = px > EDGE + 3 and py > EDGE + 3 and px < w - EDGE - 4 and py < h - EDGE - 4
                for yy = py - 2, py + 3 do
                    for xx = px - 2, px + 3 do
                        if ok and t[yy * w + xx + 1] ~= FLOOR then ok = false end
                    end
                end
                if ok then
                    for yy = py, py + 1 do
                        for xx = px, px + 1 do t[yy * w + xx + 1] = WALL end
                    end
                end
            end
        end
    end
    -- (the smoothing may pinch a passage shut: its middle dug again, so every chamber stays reached)
    for k = 1, #spine, 2 do dig(spine[k], spine[k + 1], 1.4) end
end

local BELT = 6   -- depth of the tree line along the two near edges of an outdoor map

-- Outdoor ground. The two far edges are cliffs; the two near edges, where a cliff would only show
-- its back, are a belt of trees that thins out into the dark. Inside there are ponds, groves and
-- outcrops, and cliff spurs reaching in from the far edges.
local function genField(m, rng, pits)
    local w, h = m.w, m.h
    local t = m.tiles
    local xb, yb = w - 1 - BELT, h - 1 - BELT      -- last column / row of open ground
    m.belt = {}
    for y = 0, h - 1 do
        for x = 0, w - 1 do
            local i = y * w + x + 1
            if x < 2 or y < 2 then
                t[i] = WALL
            else
                local depth = max(x - xb, y - yb)
                if depth >= 1 then
                    t[i] = PROP
                    m.belt[i] = depth
                else
                    t[i] = FLOOR
                end
            end
        end
    end
    -- Everything is laid down in 2 x 2 stamps: the cliff and bank art has no piece for a
    -- feature one tile thin.
    local function stamp(x, y, kind)
        for dy = 0, 1 do
            for dx = 0, 1 do
                local xx, yy = x + dx, y + dy
                if xx >= 2 and yy >= 2 and xx <= xb and yy <= yb then t[yy * w + xx + 1] = kind end
            end
        end
    end
    local function blob(kind, size, x, y)
        for _ = 1, size do
            stamp(x, y, kind)
            local d = DIRS[rng:int(1, 4)]
            x = max(2, min(xb - 1, x + d[1]))
            y = max(2, min(yb - 1, y + d[2]))
        end
    end
    for _ = 1, floor((w + h) / 7) do
        if rng:chance(0.5) then
            blob(WALL, rng:int(6, 18), rng:int(2, xb - 2), 2)
        else
            blob(WALL, rng:int(6, 18), 2, rng:int(2, yb - 2))
        end
    end
    for _ = 1, floor(w * h / 520) * (pits or 1) do
        blob(PIT, rng:int(5, 14), rng:int(7, xb - 8), rng:int(7, yb - 8))
    end
    -- Water keeps a tile of open ground between itself and any cliff.
    for y = 2, yb do
        for x = 2, xb do
            local i = y * w + x + 1
            if t[i] == PIT then
                for dy = -1, 1 do
                    for dx = -1, 1 do
                        if t[i + dy * w + dx] == WALL then t[i] = FLOOR end
                    end
                end
            end
        end
    end
    -- Groves, outcrops and graveyards: scenery on ordinary ground.
    for _ = 1, floor(w * h / 75) do
        local x, y = rng:int(4, xb - 3), rng:int(4, yb - 3)
        for _ = 1, rng:int(2, 7) do
            local i = y * w + x + 1
            if t[i] == FLOOR then t[i] = PROP end
            local d = DIRS[rng:int(1, 4)]
            x = max(3, min(xb - 2, x + d[1]))
            y = max(3, min(yb - 2, y + d[2]))
        end
    end
    -- The tree line pushes into the field here and there.
    for _ = 1, floor((w + h) / 8) do
        local x, y
        if rng:chance(0.5) then x, y = rng:int(4, xb), yb else x, y = xb, rng:int(4, yb) end
        for _ = 1, rng:int(3, 9) do
            local i = y * w + x + 1
            if t[i] == FLOOR then
                t[i] = PROP
                m.belt[i] = 1
            end
            local d = DIRS[rng:int(1, 4)]
            x = max(3, min(xb, x + d[1]))
            y = max(3, min(yb, y + d[2]))
        end
    end
end

-- Joins regions of a kind that come within a tile of each other or touch only at a corner:
-- the bank art has no piece for a strip of ground one tile wide between two ponds.
local function closeGaps(m, kind)
    local w, h, t = m.w, m.h, m.tiles
    for _ = 1, 4 do
        local changed = false
        for y = 3, h - 4 do
            for x = 3, w - 4 do
                local i = y * w + x + 1
                if t[i] == FLOOR and ((t[i - 1] == kind and t[i + 1] == kind) or (t[i - w] == kind and t[i + w] == kind)) then
                    t[i] = kind
                    changed = true
                end
                -- Corner contact inside the 2 x 2 block whose top-left cell this is.
                local a, b, c, d = t[i], t[i + 1], t[i + w], t[i + w + 1]
                if a == kind and d == kind and b ~= kind and c ~= kind then
                    if b == FLOOR then t[i + 1] = kind; changed = true end
                    if c == FLOOR then t[i + w] = kind; changed = true end
                elseif b == kind and c == kind and a ~= kind and d ~= kind then
                    if a == FLOOR then t[i] = kind; changed = true end
                    if d == FLOOR then t[i + w + 1] = kind; changed = true end
                end
            end
        end
        if not changed then break end
    end
end

-- Removes cells of a kind that are not part of any 2 x 2 block of that kind.
local function pruneThin(m, kind)
    local w, h, t = m.w, m.h, m.tiles
    for _ = 1, 4 do
        local changed = false
        for y = 2, h - 3 do
            for x = 2, w - 3 do
                local i = y * w + x + 1
                if t[i] == kind then
                    local ok = false
                    for oy = -1, 0 do
                        for ox = -1, 0 do
                            local j = i + oy * w + ox
                            if t[j] == kind and t[j + 1] == kind and t[j + w] == kind and t[j + w + 1] == kind then ok = true end
                        end
                    end
                    if not ok then
                        t[i] = FLOOR
                        changed = true
                    end
                end
            end
        end
        if not changed then break end
    end
end

-- Keeps the largest connected floor region; everything else becomes wall.
local function keepLargest(m, fill)
    local w, h = m.w, m.h
    local label, sizes, n = {}, {}, 0
    local sx, sy = {}, {}
    for y = 0, h - 1 do
        for x = 0, w - 1 do
            local i = y * w + x + 1
            if m.tiles[i] == FLOOR and not label[i] then
                n = n + 1
                local count, top = 0, 1
                sx[1], sy[1] = x, y
                label[i] = n
                while top > 0 do
                    local cx, cy = sx[top], sy[top]
                    top = top - 1
                    count = count + 1
                    for d = 1, 4 do
                        local nx, ny = cx + DIRS[d][1], cy + DIRS[d][2]
                        if nx >= 0 and ny >= 0 and nx < w and ny < h then
                            local ni = ny * w + nx + 1
                            if m.tiles[ni] == FLOOR and not label[ni] then
                                label[ni] = n
                                top = top + 1
                                sx[top], sy[top] = nx, ny
                            end
                        end
                    end
                end
                sizes[n] = count
            end
        end
    end
    local best, bs = 0, 0
    for i = 1, n do if sizes[i] > bs then best, bs = i, sizes[i] end end
    for i = 1, w * h do
        if m.tiles[i] == FLOOR and label[i] ~= best then m.tiles[i] = fill or WALL end
    end
    return bs
end

-- Walking distance from (sx, sy) to every reachable floor tile.
local function distanceField(m, sx, sy)
    local dist, far, fx, fy = {}, 0, sx, sy
    m:bfs(sx, sy, function(x, y, d)
        dist[y * m.w + x + 1] = d
        if d > far and m:isOpen(x, y) then far, fx, fy = d, x, y end
        return false
    end)
    return dist, far, fx, fy
end

-- A wall one tile thick with open ground on both sides reads badly in the cave and outdoor
-- tilesets (their walls are cliffs with solid rock behind them), so such tiles are opened up.
local function openThinWalls(m)
    local w, h, t = m.w, m.h, m.tiles
    for _ = 1, 3 do
        local changed = false
        for y = 3, h - 4 do
            for x = 3, w - 4 do
                local i = y * w + x + 1
                if t[i] == WALL then
                    local n, s, e, wst = t[i - w], t[i + w], t[i + 1], t[i - 1]
                    if (n ~= WALL and s ~= WALL) or (e ~= WALL and wst ~= WALL) then
                        t[i] = FLOOR
                        changed = true
                    end
                end
            end
        end
        if not changed then break end
    end
end

-- Small free-standing wall groups become props: scenery standing on ordinary ground.
local function markProps(m, limit)
    local w, h, t = m.w, m.h, m.tiles
    local label, sx, sy = {}, {}, {}
    for y = 0, h - 1 do
        for x = 0, w - 1 do
            local i = y * w + x + 1
            if t[i] == WALL and not label[i] then
                local cells, top, touches = {}, 1, false
                sx[1], sy[1] = x, y
                label[i] = true
                while top > 0 do
                    local cx, cy = sx[top], sy[top]
                    top = top - 1
                    cells[#cells + 1] = cy * w + cx + 1
                    if cx <= 1 or cy <= 1 or cx >= w - 2 or cy >= h - 2 then touches = true end
                    for d = 1, 4 do
                        local nx, ny = cx + DIRS[d][1], cy + DIRS[d][2]
                        if nx >= 0 and ny >= 0 and nx < w and ny < h then
                            local ni = ny * w + nx + 1
                            if t[ni] == WALL and not label[ni] then
                                label[ni] = true
                                top = top + 1
                                sx[top], sy[top] = nx, ny
                            end
                        end
                    end
                end
                if not touches and #cells <= limit then
                    for _, ci in ipairs(cells) do t[ci] = PROP end
                end
            end
        end
    end
end

-- The towns. Each act has its own, as the old game's had: a harbour on the Salt Coast, a walled
-- hollow round a great hearth in the snow, a market among giant mushrooms, a fortress over a moat
-- of fire, a camp on the summit above the void. All hold the same people and things (the quest
-- giver, the merchant, the smith, the captain, the waygate, the stash), and the road out leaves
-- by the east gate (the first area is entered by its far edge).
local TOWN_INDEX = { town_coast = 1, town_snow = 2, town_moss = 3, town_ash = 4, town_peak = 5 }

local function buildTown(act, rng)
    local w, h = 50, 46
    local m = Map.New(w, h)
    m.isTown = true
    m.belt = {}
    m.townProps = {}
    m.road = {}
    local GATE_Y0, GATE_Y1 = 27, 31
    local which = TOWN_INDEX[act.town and act.town.tiles] or 1
    local function I(x, y) return y * w + x + 1 end
    local function inRect(x, y, X0, Y0, X1, Y1, cut)
        if x < X0 or y < Y0 or x > X1 or y > Y1 then return false end
        return min(x - X0, X1 - x) + min(y - Y0, Y1 - y) >= cut
    end
    local function ellipse(x, y, cx, cy, rx, ry) return ((x - cx) / rx) ^ 2 + ((y - cy) / ry) ^ 2 <= 1 end
    local function place(kind, x, y, fw, fh, rot)
        fw, fh = fw or 1, fh or 1
        for yy = y, y + fh - 1 do
            for xx = x, x + fw - 1 do
                m:set(xx, yy, PROP)
                m.belt[yy * w + xx + 1] = nil
            end
        end
        m.townProps[#m.townProps + 1] = { x, y, kind, fw, fh, rot or 0 }
        for yy = y, y + fh - 1 do
            for xx = x, x + fw - 1 do
                if xx ~= x or yy ~= y then m.townProps[#m.townProps + 1] = { xx, yy, "_" } end
            end
        end
    end
    -- A thing standing in the water (a boat) or over the drop, its tiles left as they are; lift:
    -- how high it stands (the water lies below the ground).
    local function float(kind, x, y, fw, fh, rot, lift)
        m.townProps[#m.townProps + 1] = { x, y, kind, fw or 1, fh or 1, rot or 0, lift or 0 }
    end
    -- The worn ways.
    local function track(x0, y0, x1, y1, r)
        local n = max(1, floor(sqrt((x1 - x0) ^ 2 + (y1 - y0) ^ 2) / 0.5))
        for k = 0, n do
            local cx, cy = x0 + (x1 - x0) * k / n, y0 + (y1 - y0) * k / n
            for yy = floor(cy - r), floor(cy + r) do
                for xx = floor(cx - r), floor(cx + r) do
                    local i = yy * w + xx + 1
                    if (xx + 0.5 - cx) ^ 2 + (yy + 0.5 - cy) ^ 2 <= r * r and m.tiles[i] == FLOOR then m.road[i] = true end
                end
            end
        end
    end
    -- The square round the hearth, paved as the ways are (only the open ground at the time).
    local function plaza(cx, cy, r) track(cx, cy, cx, cy, r) end
    -- The ground: inside open, sea(x, y) water (or fire, or the void), the rest the forest round
    -- the town, each tile of it knowing how far it is from the open ground (its belt).
    local function lay(inside, sea)
        for y = 1, h - 2 do
            for x = 1, w - 2 do
                local i = I(x, y)
                if inside(x, y) then
                    m.tiles[i] = FLOOR
                elseif sea and sea(x, y) then
                    m.tiles[i] = PIT
                else
                    local d = 99
                    for r = 1, 8 do
                        if inside(x - r, y) or inside(x + r, y) or inside(x, y - r) or inside(x, y + r) then d = r; break end
                    end
                    m.tiles[i] = PROP
                    m.belt[i] = (d <= 2) and 10 or d       -- (10: open ground just outside the wall)
                end
            end
        end
    end
    -- The road from the gate east to the edge of the map (over the moat or the drop, a bridge);
    -- the ground just outside the wall kept open.
    local function gateRoad(fromX)
        for x = fromX, w - 2 do
            for y = GATE_Y0, GATE_Y1 do
                local i = I(x, y)
                m.tiles[i] = FLOOR
                m.belt[i] = nil
            end
        end
        for i, d in pairs(m.belt) do
            if d == 10 then m.tiles[i] = FLOOR; m.belt[i] = nil end
        end
    end
    -- A wall of `kind` round the edge of the inside (only where it meets `outside`, if given), but
    -- for the gate; `every`: only every so many tiles.
    local function ring(inside, kind, gateX, every, outside)
        for y = 0, h - 1 do
            for x = 0, w - 1 do
                if inside(x, y) and m.tiles[I(x, y)] == FLOOR then
                    local edge = false
                    for d = 1, 4 do
                        local nx, ny = x + DIRS[d][1], y + DIRS[d][2]
                        if not inside(nx, ny) and (not outside or outside(nx, ny)) then edge = true end
                    end
                    local gate = x >= gateX and y >= GATE_Y0 - 1 and y <= GATE_Y1 + 1
                    if edge and not gate and (not every or (x * 3 + y) % every == 0) then place(kind, x, y) end
                end
            end
        end
    end
    local function pool(cx, cy, rx, ry)
        for y = floor(cy - ry), floor(cy + ry) + 1 do
            for x = floor(cx - rx), floor(cx + rx) + 1 do
                if ellipse(x + 0.5, y + 0.5, cx, cy, rx, ry) then m.tiles[I(x, y)] = PIT end
            end
        end
    end
    -- Where everyone stands; the road out at the east gate.
    local function people(at)
        m.spawn = { x = at.spawn[1], y = at.spawn[2] }
        m.portalSpot = { x = at.portal[1], y = at.portal[2] }
        m.objects = {
            { kind = "npc_quest", x = at.quest[1], y = at.quest[2], name = act.questNpc, sprite = "npc_quest" },
            { kind = "npc_vendor", x = at.vendor[1], y = at.vendor[2], name = act.vendorNpc, sprite = "npc_vendor" },
            { kind = "npc_smith", x = at.smith[1], y = at.smith[2], name = act.smithNpc, sprite = "npc_vendor" },
            { kind = "npc_captain", x = at.captain[1], y = at.captain[2], name = act.captainNpc, sprite = "npc_vendor" },
            { kind = "waygate", x = at.waygate[1], y = at.waygate[2], name = { "차원문", "Waygate" }, sprite = "obj_waygate" },
            { kind = "stash", x = at.stash[1], y = at.stash[2], name = { "보관함", "Stash" }, sprite = "obj_chest" },
            -- The road out of town: walked off the edge of the map, not stepped through.
            { kind = "exit", style = "edge", x = w - 1.5, y = (GATE_Y0 + GATE_Y1) / 2 + 0.5, to = act.zones[1].id,
              name = act.zones[1].name, arriveX = w - 3.5, arriveY = (GATE_Y0 + GATE_Y1) / 2 + 0.5 },
        }
    end
    -- The smith's corner, the captain's post and the guards: much the same in every town.
    local function smithy(x, y)
        place("anvil", x, y + 1, 1, 1, 30)
        place("forge", x + 2, y, 1, 1)
        place("trough", x + 1, y + 3, 2, 1, 0)
        place("barrel", x - 1, y - 2); place("crate", x + 3, y - 2)
    end
    local function gateGuards(x)
        place("brazier", x, GATE_Y0 - 1); place("brazier", x, GATE_Y1 + 1)
        place("guard", x - 2, GATE_Y0 - 1); place("guard", x - 2, GATE_Y1 + 1)
    end

    if which == 1 then
        -- Tidehaven: a harbour. The sea to the north and west, a quay along the shore, two
        -- jetties out into the water (the lighthouse at the end of one), boats at their moorings
        -- and a wreck further out; a palisade on the landward side, the gate to the east.
        local function jetty(x, y)
            return (y >= 12 and y <= 13 and x >= 5 and x <= 17) or (x >= 18 and x <= 19 and y >= 3 and y <= 11)
        end
        local function inside(x, y)
            return (inRect(x, y, 6, 6, 42, 38, 5) and x + y >= 28) or jetty(x, y)
        end
        local function sea(x, y) return x + y < 31 end
        lay(inside, sea)
        gateRoad(41)
        ring(inside, "palisade", 41, nil, function(x, y) return not sea(x, y) end)
        -- The quay: bollards and stores along the shore.
        for y = 6, 38 do
            for x = 6, 42 do
                local i = I(x, y)
                if m.tiles[i] == FLOOR and x + y == 28 and not jetty(x, y) then
                    local k = (x * 7 + y * 3) % 9
                    if k == 0 then place("barrel", x, y) elseif k == 4 then place("crate", x, y) elseif k == 7 then place("torch", x, y) end
                end
            end
        end
        place("tower", 18, 3, 2, 2)
        place("torch", 17, 12); place("torch", 20, 10)
        float("boat", 9, 8, 2, 3, 15, -0.42); float("boat", 7, 15, 2, 3, 100, -0.42); float("boat", 21, 4, 2, 3, -20, -0.42)
        float("wreck", 2, 2, 5, 5, 35, -0.6)
        place("fire", 24, 20, 2, 2); plaza(25, 21.5, 5.2)
        place("logs", 22, 22, 1, 1, 30); place("logs", 27, 18, 1, 1, 120)
        -- The keeper's house by the jetty, the chandler's stall on the quay, nets and fish.
        place("house_timber", 9, 20, 5, 6, 0); place("banner", 15, 24, 1, 1, 45)
        place("house_stone", 29, 13, 6, 4, 0)
        place("stall", 24, 8, 5, 3, 0); place("wagon_covered", 31, 8, 3, 5, 90)
        place("crate", 29, 8); place("barrel", 23, 11); place("hay", 35, 9)
        smithy(37, 17)
        place("banner", 34, 34, 1, 1, 0); place("tent", 29, 33, 3, 3, 20)
        gateGuards(40)
        place("cart", 17, 32, 2, 3, 70); place("barrel", 16, 29); place("crate", 20, 35)
        place("hut_log", 10, 28, 5, 6, 0)
        place("torch", 22, 15); place("torch", 30, 23); place("torch", 33, 27); place("torch", 18, 26)
        track(w - 1, 29.5, 39, 29.5, 2.1)
        track(39, 29.5, 31, 26, 1.5); track(31, 26, 25, 22.5, 1.5)
        track(25, 22.5, 27, 13, 1.3); track(28, 22, 35, 20, 1.3); track(23, 21, 19, 14, 1.3); track(19, 14, 12, 13, 1.0)
        people({ spawn = { 26.5, 23.5 }, portal = { 29.5, 26.5 }, quest = { 20.5, 19.5 }, vendor = { 26.5, 12.5 },
            smith = { 36.5, 20.5 }, captain = { 33.5, 31.5 }, waygate = { 33.0, 24.0 }, stash = { 28.5, 17.5 } })
    elseif which == 2 then
        -- Hearthhollow: a hollow walled in stone against the snow, everyone gathered round the
        -- great hearth in the middle; a frozen pond in the corner, fur tents, the forge's smoke.
        -- (square: a castle's curtain wall turns its corners square, a buttress wrapping each)
        local function inside(x, y) return inRect(x, y, 7, 7, 41, 37, 0) end
        lay(inside)
        gateRoad(40)
        ring(inside, "stonewall", 40)
        pool(14, 13.5, 3.6, 2.6)
        place("fire", 22, 19, 3, 3); plaza(23.5, 21, 5.2)
        place("menhir", 20, 17); place("menhir", 26, 17); place("menhir", 20, 23); place("menhir", 26, 23)
        place("logs", 19, 20, 1, 1, 80); place("logs", 27, 20, 1, 1, 100)
        place("house_stone", 8, 19, 6, 5, 0); place("banner", 15, 18, 1, 1, 45); place("torch", 15, 24)
        place("stall", 24, 9, 5, 3, 0); place("wagon_covered", 30, 9, 3, 5, 90); place("crate", 29, 9); place("hay", 23, 12)
        smithy(35, 15)
        place("banner", 33, 34, 1, 1, 0); place("tent", 27, 32, 3, 3, 20)
        gateGuards(39)
        place("hut_log", 9, 26, 5, 6, 0); place("tent_arched", 15, 31, 3, 3, 10); place("canopy", 20, 31, 3, 3, 60)
        place("well", 31, 27, 2, 2)
        place("statue", 9, 10); place("torch", 21, 14); place("torch", 29, 23); place("torch", 33, 27); place("torch", 17, 26)
        track(w - 1, 29.5, 38, 29.5, 2.1)
        track(38, 29.5, 31, 25, 1.5); track(31, 25, 25, 22.5, 1.5)
        track(25, 22.5, 27, 13, 1.3); track(28, 22, 34, 19, 1.3); track(21, 22, 16, 21, 1.3)
        people({ spawn = { 24.5, 24.5 }, portal = { 27.5, 26.5 }, quest = { 16.5, 20.5 }, vendor = { 26.5, 13.5 },
            smith = { 34.5, 19.5 }, captain = { 32.5, 31.5 }, waygate = { 30.0, 21.0 }, stash = { 21.5, 26.5 } })
    elseif which == 3 then
        -- Sporemarket: a round clearing among giant mushrooms, a market of stalls under awnings,
        -- dark pools of the swamp, glowing caps everywhere; no wall but the mushrooms' ring.
        local function inside(x, y) return ellipse(x, y, 24, 22, 19.5, 17) end
        lay(inside)
        gateRoad(40)
        ring(inside, "mushroom_big", 40, 4)
        pool(11.5, 28, 3, 2.4); pool(36, 11, 2.6, 2)
        place("fire", 22, 20, 2, 2); plaza(23.5, 21.5, 5.2)
        place("stall", 13, 8, 5, 3, 0); place("stall", 19, 7, 5, 3, 0); place("stall", 25, 7, 5, 3, 0)
        place("canopy", 30, 11, 3, 3, 0); place("crate", 18, 11); place("barrel", 24, 11); place("hay", 30, 8)
        place("hut_tall", 8, 16, 5, 5, 0); place("banner", 14, 15, 1, 1, 45)
        smithy(37, 18)
        place("banner", 33, 34, 1, 1, 0); place("tent", 28, 33, 3, 3, 20)
        gateGuards(39)
        place("mushroom_big", 17, 27); place("mushroom_big", 30, 16); place("mushroom_big", 14, 21)
        for _, pt in ipairs({ { 19, 15 }, { 27, 26 }, { 33, 23 }, { 10, 24 }, { 24, 32 }, { 35, 29 } }) do place("mushroom", pt[1], pt[2]) end
        place("hut_log", 19, 31, 5, 5, 0); place("cart", 15, 33, 2, 3, 70)
        place("house_plaster", 38, 12, 4, 4, 0)
        place("torch", 21, 15); place("torch", 29, 23); place("torch", 17, 25)
        track(w - 1, 29.5, 38, 29.5, 2.1)
        track(38, 29.5, 31, 26, 1.5); track(31, 26, 24, 22.5, 1.5)
        track(24, 22.5, 22, 12, 1.4); track(28, 22, 35, 21, 1.3); track(21, 21, 15, 19, 1.3)
        people({ spawn = { 25.5, 24.5 }, portal = { 28.5, 26.5 }, quest = { 15.5, 18.5 }, vendor = { 22.5, 12.5 },
            smith = { 36.5, 21.5 }, captain = { 32.5, 31.5 }, waygate = { 32.0, 18.0 }, stash = { 26.5, 18.5 } })
    elseif which == 4 then
        -- Last Lantern: a fortress of black stone with a moat of fire round it and a bridge to the
        -- gate; inside, a colonnade from the gate to the great lantern burning on its dais.
        local function inside(x, y) return inRect(x, y, 9, 8, 40, 36, 0) end
        local function moat(x, y) return not inside(x, y) and inRect(x, y, 6, 5, 43, 39, 2) end
        lay(inside, moat)
        gateRoad(39)
        ring(inside, "stonewall", 39)
        place("fire", 23, 19, 2, 2); plaza(24, 21, 5.2)
        place("brazier", 21, 17); place("brazier", 26, 17); place("brazier", 21, 22); place("brazier", 26, 22)
        -- (the colonnade lines the road and stops short of the plaza: its last pair stood over the
        -- square beside the hero as two great stumps)
        for _, pt in ipairs({ { 36, 26 }, { 36, 33 }, { 32, 24 }, { 32, 31 } }) do place("column", pt[1], pt[2]) end
        place("statue", 12, 11); place("statue", 37, 11); place("statue", 12, 33)
        place("tower", 11, 24, 3, 3)
        place("house_balcony", 10, 13, 6, 6, 0); place("banner", 17, 14, 1, 1, 45)
        place("house_stone", 10, 27, 6, 4, 0)
        place("stall", 22, 10, 5, 3, 0); place("crate", 27, 10); place("barrel", 21, 12)
        smithy(34, 14)
        place("banner", 33, 35, 1, 1, 0); place("tent", 26, 32, 3, 3, 20)
        gateGuards(38)
        place("torch", 18, 21); place("torch", 30, 18); place("torch", 19, 28)
        track(w - 1, 29.5, 37, 29.5, 2.1)
        track(37, 29.5, 30, 26, 1.5); track(30, 26, 25, 22.5, 1.5)
        track(25, 22.5, 24, 13, 1.3); track(28, 21, 33, 18, 1.3); track(22, 21, 17, 19, 1.3)
        people({ spawn = { 24.5, 24.5 }, portal = { 22.5, 27.5 }, quest = { 18.5, 17.5 }, vendor = { 24.5, 14.5 },
            smith = { 33.5, 18.5 }, captain = { 31.5, 34.5 }, waygate = { 17.0, 31.0 }, stash = { 29.5, 15.5 } })
    else
        -- Stargazer Camp: tents on the summit, the void all round below its broken edge, a ring of
        -- standing stones about the waygate, the stargazers' tower, crystals that hold the light.
        local function inside(x, y)
            local n = ((x * 7 + y * 13) % 5) / 30
            return ((x - 24) / 18.5) ^ 2 + ((y - 21) / 15.5) ^ 2 <= 1 + n
        end
        lay(inside, function() return true end)
        gateRoad(38)
        ring(inside, "rubble", 38, 3)
        local cx, cy = 31.5, 18.5
        for k = 0, 7 do
            local a = k / 8 * math.pi * 2
            place("menhir", floor(cx + math.cos(a) * 3.6), floor(cy + math.sin(a) * 3.6))
        end
        place("fire", 21, 21, 2, 2); plaza(22.5, 22.5, 5.2)
        place("tower", 11, 10, 3, 3)
        place("hut_tall", 8, 16, 6, 6, 0); place("banner", 15, 17, 1, 1, 45)
        place("hut_shed", 33, 10, 4, 4, 0)
        place("stall", 19, 8, 5, 3, 0); place("crate", 24, 8); place("barrel", 18, 10)
        smithy(35, 25)
        place("banner", 31, 33, 1, 1, 0); place("tent", 25, 31, 3, 3, 20)
        gateGuards(37)
        place("tent", 11, 26, 3, 3, 80); place("tent_arched", 16, 30, 3, 3, 10)
        for _, pt in ipairs({ { 16, 13 }, { 27, 12 }, { 9, 23 }, { 22, 34 }, { 38, 21 } }) do place("crystal", pt[1], pt[2]) end
        place("torch", 19, 17); place("torch", 27, 25); place("torch", 15, 25)
        track(w - 1, 29.5, 36, 29.5, 2.1)
        track(36, 29.5, 29, 25, 1.5); track(29, 25, 23, 23.5, 1.5)
        track(23, 23.5, 21, 12, 1.3); track(25, 22, 30, 19, 1.3); track(20, 22, 15, 20, 1.3)
        -- (the stash on the plaza's edge, clear of the ring: it stood against a standing stone)
        people({ spawn = { 24.5, 24.5 }, portal = { 26.5, 27.5 }, quest = { 16.5, 20.5 }, vendor = { 21.5, 12.5 },
            smith = { 34.5, 29.5 }, captain = { 29.5, 31.5 }, waygate = { cx, cy }, stash = { 25.5, 20.0 } })
    end
    m:revealAll()
    return m
end

-- opts: { town = act } or { zone = zoneDef, prev = id, next = id, questChest = bool, named = questDef, level = n,
--         packs = extra monster packs }
---------------------------------------------------------------------------
-- How areas join, as in the old games: outdoor areas meet at their edges and are walked from one
-- into the next; dungeons are entered and left by stairs, and their levels are joined by stairs.
-- Sides are the map's edges: x0 and y0 are the far edges (the top of the screen), x1 and y1 the near.
---------------------------------------------------------------------------
local OPP = { x0 = "x1", x1 = "x0", y0 = "y1", y1 = "y0" }
-- What the traps of each act are made of.
local TRAP_ELEMENT = { "phys", "cold", "poison", "fire", "light" }
Map.OPP = OPP

local function idHash(str)
    local hsh = 7
    for i = 1, #str do hsh = (hsh * 31 + str:byte(i)) % 1000003 end
    return hsh
end

-- The edge an outdoor area is left by (towards the next area), given the edge it is entered by.
local function exitSide(zoneId, entry)
    local choices = {}
    for _, sd in ipairs({ "x1", "y1", "x0", "y0" }) do
        if sd ~= entry then choices[#choices + 1] = sd end
    end
    return choices[idHash(zoneId) % #choices + 1]
end

-- Entry and exit edges of an outdoor area (entry is nil when it is reached by stairs). The town's
-- road leaves by its near edge, so the first area is entered by its far edge.
function Map.Sides(zone)
    local act = ns.ACTS[zone.act]
    local entry = "x0"
    for i = 1, zone.index do
        local z = act.zones[i]
        local prev = act.zones[i - 1]
        if i > 1 then
            if z.gen == "field" and prev.gen == "field" then
                entry = OPP[exitSide(prev.id, entry)]
            elseif z.gen == "field" then
                entry = nil
            end
        end
        if i == zone.index then return entry, exitSide(z.id, entry) end
    end
end

-- How one area leads to another: "edge" when both lie in the open, otherwise "stairs".
function Map.LinkKind(a, b)
    local ga = (a == "town") and "field" or ns.ZONES[a].gen
    local gb = (b == "town") and "field" or ns.ZONES[b].gen
    return (ga == "field" and gb == "field") and "edge" or "stairs"
end

local function sidePoint(m, side, rng)
    local w, h = m.w, m.h
    if side == "x0" then return 0, rng:int(floor(h * 0.3), floor(h * 0.7)) end
    if side == "x1" then return w - 1, rng:int(floor(h * 0.3), floor(h * 0.7)) end
    if side == "y0" then return rng:int(floor(w * 0.3), floor(w * 0.7)), 0 end
    return rng:int(floor(w * 0.3), floor(w * 0.7)), h - 1
end

local function inward(side, x, y, d)
    if side == "x0" then return x + d, y end
    if side == "x1" then return x - d, y end
    if side == "y0" then return x, y + d end
    return x, y - d
end

-- Outdoor land: a winding stretch of open ground from the entry to the exit, wide in places and
-- narrow in others, with side pockets, ponds, outcrops and groves. What lies outside it is cliff
-- where the cliff face would be seen (the far side of the open ground) and forest elsewhere.
local function genOverland(m, rng, entry, exit, opts)
    local w, h, t = m.w, m.h, m.tiles
    for i = 1, w * h do t[i] = WALL end
    local keep = {}           -- cells kept clear so the way through always stays open
    -- The ground stops short of the map's edge by a margin that comes and goes along it (a fixed
    -- one cut the clearings off in long straight lines, and the trees stood along them in a
    -- hedge). (Its waves are set by the map's size, not drawn from rng: the rest of the area is
    -- laid out as it was.)
    local ph1, ph2, ph3 = (w * 0.37 + h * 0.71) % 6.283, (w * 0.53 + h * 0.29) % 6.283, (w * 0.17 + h * 0.43) % 6.283
    local function margin(x, y)
        return 2 + 1.6 * (1 + math.sin(x * 0.19 + ph1) * math.cos(y * 0.17 + ph2)) + 1.0 * (1 + math.sin((x - y) * 0.11 + ph3))
    end
    local function disc(cx, cy, r, mark, edge)
        for y = floor(cy - r), floor(cy + r) do
            for x = floor(cx - r), floor(cx + r) do
                if x >= 0 and y >= 0 and x <= w - 1 and y <= h - 1
                    and (edge or min(x, y, w - 1 - x, h - 1 - y) >= margin(x, y)) then
                    local dx, dy = x + 0.5 - cx, y + 0.5 - cy
                    if dx * dx + dy * dy <= r * r then
                        local i = y * w + x + 1
                        t[i] = FLOOR
                        if mark and dx * dx + dy * dy <= 6.25 then keep[i] = true end
                    end
                end
            end
        end
    end
    local function clamp(x, y)
        return max(9, min(w - 10, x)), max(9, min(h - 10, y))
    end
    -- The two ends: on the entry and exit edges, or (for stairs) a clearing near that edge.
    local ax, ay = sidePoint(m, entry or OPP[exit], rng)
    local bx, by = sidePoint(m, exit, rng)
    local a2x, a2y = clamp(inward(entry or OPP[exit], ax, ay, 10))
    local b2x, b2y = clamp(inward(exit, bx, by, 10))
    -- The winding way between them.
    local pts = { { a2x, a2y } }
    local startX, startY = a2x, a2y
    -- When the way turns a corner (entry and exit on neighbouring edges) it swings out across
    -- the middle of the map instead of cutting the corner.
    local es = entry or OPP[exit]
    if OPP[es] ~= exit then
        local mx, my = w * 0.5, h * 0.5
        for _, sd in ipairs({ es, exit }) do
            if sd == "x0" then mx = w * rng:range(0.62, 0.75) elseif sd == "x1" then mx = w * rng:range(0.25, 0.38)
            elseif sd == "y0" then my = h * rng:range(0.62, 0.75) else my = h * rng:range(0.25, 0.38) end
        end
        mx, my = clamp(mx, my)
        local l1 = sqrt((mx - a2x) ^ 2 + (my - a2y) ^ 2)
        local n1 = max(2, floor(l1 / 16))
        for k = 1, n1 - 1 do
            local f = k / n1
            pts[#pts + 1] = { clamp(a2x + (mx - a2x) * f + rng:range(-6, 6), a2y + (my - a2y) * f + rng:range(-6, 6)) }
        end
        pts[#pts + 1] = { mx, my }
        a2x, a2y = mx, my
    end
    local len = sqrt((b2x - a2x) ^ 2 + (b2y - a2y) ^ 2)
    local n = max(3, floor(len / 16))
    local px, py = -(b2y - a2y) / max(1, len), (b2x - a2x) / max(1, len)
    local amp = min(w, h) * 0.3
    for k = 1, n - 1 do
        local f = k / n
        local off = rng:range(-amp, amp)
        pts[#pts + 1] = { clamp(a2x + (b2x - a2x) * f + px * off, a2y + (b2y - a2y) * f + py * off) }
    end
    pts[#pts + 1] = { b2x, b2y }
    local spine, track = {}, {}
    m.spine = track
    for k = 1, #pts - 1 do
        local x0, y0, x1, y1 = pts[k][1], pts[k][2], pts[k + 1][1], pts[k + 1][2]
        local segLen = sqrt((x1 - x0) ^ 2 + (y1 - y0) ^ 2)
        local base = rng:range(6.5, 11)
        local steps = max(1, floor(segLen / 0.8))
        for st = 0, steps do
            local f = st / steps
            local x, y = x0 + (x1 - x0) * f, y0 + (y1 - y0) * f
            local r = base + 1.6 * math.sin(f * 6.3 + k) + rng:range(-0.8, 0.8)
            disc(x, y, r, true)
            spine[#spine + 1] = { x, y }
            -- The road worn along the way through (Landmarks.lua), wandering a little.
            track[#track + 1] = { x + math.sin(f * 9.4 + k * 2.1) * 1.2, y + math.cos(f * 7.7 + k * 1.3) * 1.2 }
        end
    end
    -- Wide clearings along the way and pockets off to the side.
    for _ = 1, scaled(rng:int(3, 6)) do
        local c = spine[rng:int(1, #spine)]
        disc(c[1], c[2], rng:range(10, 15))
    end
    m.pockets = {}
    for _ = 1, scaled(rng:int(4, 7)) do
        local c = spine[rng:int(1, #spine)]
        local ang = rng:range(0, math.pi * 2)
        local x, y = c[1], c[2]
        local r = rng:range(4.5, 7)
        for _ = 1, rng:int(14, 30) do
            ang = ang + rng:range(-0.5, 0.5)
            x, y = clamp(x + math.cos(ang) * 0.9, y + math.sin(ang) * 0.9)
            disc(x, y, r)
        end
        disc(x, y, rng:range(6, 9))
        m.pockets[#m.pockets + 1] = { floor(x), floor(y) }
    end
    -- The road in and out runs off the edge of the map.
    local function road(side, ex, ey, tx, ty)
        local steps = 24
        for st = 0, steps do
            local f = st / steps
            disc(ex + (tx - ex) * f, ey + (ty - ey) * f, 3.2, true, true)
            track[#track + 1] = { ex + (tx - ex) * f, ey + (ty - ey) * f }
        end
    end
    if entry then road(entry, ax, ay, startX, startY) end
    if opts.edgeExit then road(exit, bx, by, b2x, b2y) end
    local outside = {}
    for i = 1, w * h do outside[i] = (t[i] ~= FLOOR) end
    -- Inside the open ground: ponds, outcrops and groves, never on the way through.
    local function blob(kind, size, x, y)
        for _ = 1, size do
            for dy = 0, 1 do
                for dx = 0, 1 do
                    local xx, yy = x + dx, y + dy
                    local i = yy * w + xx + 1
                    if xx >= 3 and yy >= 3 and xx < w - 3 and yy < h - 3 and t[i] == FLOOR and not keep[i] then t[i] = kind end
                end
            end
            local d = DIRS[rng:int(1, 4)]
            x, y = x + d[1], y + d[2]
        end
    end
    local open = {}
    for i = 1, w * h do if t[i] == FLOOR and not keep[i] then open[#open + 1] = i end end
    local function somewhere()
        if #open == 0 then return nil end
        local i = open[rng:int(1, #open)] - 1
        return i % w, floor(i / w)
    end
    -- (a marsh, a fen, a frozen mere: water or ice all through, in broad pools that keep to the
    -- open ground as they spread, where a pond's wander would take it out into the cliffs)
    local function free(x, y)
        local i = y * w + x + 1
        return x >= 3 and y >= 3 and x < w - 4 and y < h - 4 and t[i] == FLOOR and not keep[i]
    end
    local function pool(size, x, y)
        for _ = 1, size do
            for dy = 0, 1 do
                for dx = 0, 1 do
                    if free(x + dx, y + dy) then t[(y + dy) * w + x + dx + 1] = PIT end
                end
            end
            local k = rng:int(1, 4)
            for n = 0, 3 do
                local d = DIRS[(k + n - 1) % 4 + 1]
                if free(x + d[1], y + d[2]) or n == 3 then x, y = x + d[1], y + d[2]; break end
            end
        end
    end
    local wet = (opts.pits or 1) >= 2
    for _ = 1, floor(#open / 700) * (opts.pits or 1) do
        local x, y = somewhere()
        if x and wet then pool(rng:int(24, 60), x, y) elseif x then blob(PIT, rng:int(5, 14), x, y) end
    end
    for _ = 1, floor(#open / 900) + 1 do
        local x, y = somewhere()
        if x then blob(WALL, rng:int(5, 12), x, y) end
    end
    for y = 2, h - 3 do
        for x = 2, w - 3 do
            local i = y * w + x + 1
            if t[i] == PIT then
                for dy = -1, 1 do
                    for dx = -1, 1 do
                        if t[i + dy * w + dx] == WALL then t[i] = FLOOR end
                    end
                end
            end
        end
    end
    for _ = 1, floor(#open / 80) do
        local x, y = somewhere()
        if x then
            for _ = 1, rng:int(2, 7) do
                local i = y * w + x + 1
                if x >= 3 and y >= 3 and x < w - 3 and y < h - 3 and t[i] == FLOOR and not keep[i] then t[i] = PROP end
                local d = DIRS[rng:int(1, 4)]
                x, y = x + d[1], y + d[2]
            end
        end
    end
    -- Outside the open ground: cliff behind it, forest in front of it, thinning into the dark.
    local dist, behind, q = {}, {}, {}
    local head = 1
    for i = 1, w * h do
        if not outside[i] then
            dist[i] = 0
            q[#q + 1] = i
        end
    end
    while head <= #q do
        local i = q[head]
        head = head + 1
        local x, y = (i - 1) % w, floor((i - 1) / w)
        for d = 1, 4 do
            local nx, ny = x + DIRS[d][1], y + DIRS[d][2]
            if nx >= 0 and ny >= 0 and nx < w and ny < h then
                local ni = ny * w + nx + 1
                if outside[ni] and not dist[ni] then
                    dist[ni] = dist[i] + 1
                    -- Seen from the camera, a cell up and to the left of open ground shows its face.
                    if dist[i] == 0 then behind[ni] = (DIRS[d][1] < 0 or DIRS[d][2] < 0) else behind[ni] = behind[i] end
                    q[#q + 1] = ni
                end
            end
        end
    end
    m.belt = {}
    for i = 1, w * h do
        local d = dist[i]
        if d and d > 0 then
            if behind[i] then
                t[i] = WALL
            else
                t[i] = PROP
                m.belt[i] = d
            end
        end
    end
    -- Where cliff and forest meet, a sliver of cliff one cell across becomes forest: there is no
    -- art for so thin a cliff, and it would otherwise be opened into a false path.
    for _ = 1, 3 do
        for y = 0, h - 1 do
            for x = 0, w - 1 do
                local i = y * w + x + 1
                if outside[i] and t[i] == WALL then
                    local solid = false
                    for oy = -1, 0 do
                        for ox = -1, 0 do
                            local ok = true
                            for dy = 0, 1 do
                                for dx = 0, 1 do
                                    local xx, yy = x + ox + dx, y + oy + dy
                                    if xx < 0 or yy < 0 or xx >= w or yy >= h or t[yy * w + xx + 1] ~= WALL then ok = false end
                                end
                            end
                            if ok then solid = true end
                        end
                    end
                    if not solid then
                        t[i] = PROP
                        m.belt[i] = dist[i]
                    end
                end
            end
        end
    end
    return { ax = ax, ay = ay, a2x = startX, a2y = startY, bx = bx, by = by, b2x = b2x, b2y = b2y }
end

function Map.Generate(opts, seed)
    local rng = ns.NewRNG(seed)
    if opts.town then return buildTown(opts.town, rng) end
    local zone = opts.zone
    local outdoor = zone.gen == "field"
    local entry, exit
    if outdoor then entry, exit = Map.Sides(zone) end
    local edgeExit = outdoor and opts.next and Map.LinkKind(zone.id, opts.next) == "edge"
    -- Every area has its own size and shape: outdoor ground is long in the direction it is crossed.
    local w, h
    if outdoor then
        local long, short = scaled(rng:int(96, 140)), scaled(rng:int(62, 88))
        local across = (entry == "x0" or entry == "x1" or (not entry and (exit == "x0" or exit == "x1")))
        if entry and OPP[entry] ~= exit then long, short = scaled(rng:int(90, 120)), scaled(rng:int(84, 112)) end
        if across then w, h = long, short else w, h = short, long end
    elseif zone.gen == "cave" then
        w, h = scaled(rng:int(62, 104)), scaled(rng:int(62, 104))
    else
        w, h = scaled(rng:int(58, 96)), scaled(rng:int(58, 96))
    end
    -- A side dungeon is one smaller level. (a cave's passages leave most of it rock: a little less
    -- small, or the way to the hoard was a few short tunnels)
    if zone.side then
        local k = (zone.gen == "cave") and 0.7 or 0.55
        w, h = floor(w * k), floor(h * k)
    end
    -- A boss's level is a short way down to the lair, as the genre's last levels are, not the act's
    -- largest (the first act's held 16,000 tiles and some 190 creatures before its captain).
    -- (a cave's passages leave most of it rock: less shrunk)
    if zone.boss then
        local k = (zone.gen == "cave") and 0.85 or 0.75
        w, h = floor(w * k), floor(h * k)
    end
    local m, floors, ends
    for attempt = 1, 8 do
        m = Map.New(w, h)
        m.gen = zone.gen
        if outdoor then
            ends = genOverland(m, rng, entry, exit, { pits = zone.pits, edgeExit = edgeExit })
            openThinWalls(m)
        elseif zone.gen == "rooms" then
            genRooms(m, rng)
        else
            genCave(m, rng)
            openThinWalls(m)
        end
        closeGaps(m, PIT)
        if outdoor then closeGaps(m, WALL) end
        pruneThin(m, WALL)
        pruneThin(m, PIT)
        -- Ground that cannot be reached is filled in: with rock underground, with scenery outdoors.
        floors = keepLargest(m, outdoor and PROP or nil)
        if floors > w * h * (outdoor and 0.12 or zone.gen == "cave" and 0.17 or 0.3) or (zone.gen == "rooms" and floors > 800 * SCALE * SCALE) then break end
        if attempt == 8 then
            m = Map.New(w, h)
            genRooms(m, rng)
            pruneThin(m, WALL)
            floors = keepLargest(m)
            outdoor, ends = false, nil
        end
    end
    if not outdoor then markProps(m, (zone.gen == "cave") and 5 or 2) end
    m.zone = zone
    m.seed = seed
    m.outdoor = outdoor

    local function nearestOpen(tx, ty)
        local best, bx, by
        for y = 1, h - 2 do
            for x = 1, w - 2 do
                if m:isOpen(x, y) then
                    local d = (x - tx) * (x - tx) + (y - ty) * (y - ty)
                    if not best or d < best then best, bx, by = d, x, y end
                end
            end
        end
        return bx, by
    end
    -- Where the hero arrives: the road in from the edge, or (dungeons, and open ground reached by
    -- stairs) an open tile near a corner.
    local sx, sy
    if ends then
        sx, sy = nearestOpen(ends.a2x, ends.a2y)
    else
        local corner = rng:int(1, 4)
        sx, sy = nearestOpen((corner == 1 or corner == 3) and 4 or w - 5, (corner <= 2) and 4 or h - 5)
    end
    if not sx then
        for y = 2, h - 3 do
            for x = 2, w - 3 do
                if m:walkable(x, y) and not sx then sx, sy = x, y end
            end
        end
    end
    m.spawn = { x = sx + 0.5, y = sy + 0.5 }
    local dist, far, fx, fy = distanceField(m, sx, sy)
    m.maxDist = far

    local objects = {}
    m.objects = objects
    local prevId = opts.prev or "town"
    local prevName = (prevId == "town") and opts.townName or ns.ZONES[prevId].name
    -- The way back: the road off the entry edge, or stairs up.
    if ends and entry and Map.LinkKind(zone.id, prevId) == "edge" then
        local ex, ey = nearestOpen(ends.ax, ends.ay)
        objects[#objects + 1] = { kind = "exit", style = "edge", x = ex + 0.5, y = ey + 0.5, to = prevId, back = true,
            name = prevName, arriveX = sx + 0.5, arriveY = sy + 0.5 }
    else
        objects[#objects + 1] = { kind = "exit", style = "up", x = sx + 0.5, y = sy + 0.5, to = prevId, back = true,
            name = prevName }
        -- Step off the stairs.
        local ox, oy = nearestOpen(sx + 2, sy + 2)
        if ox then m.spawn = { x = ox + 0.5, y = oy + 0.5 } end
        objects[#objects].arriveX, objects[#objects].arriveY = m.spawn.x, m.spawn.y
    end

    -- A way down to the side dungeon, at the end of the side way farthest from the road in.
    if opts.side and m.pockets and #m.pockets > 0 then
        local best, bd
        for _, pk in ipairs(m.pockets) do
            local d = dist[pk[2] * w + pk[1] + 1] or 0
            if not bd or d > bd then best, bd = pk, d end
        end
        local px, py = nearestOpen(best[1], best[2])
        if px then
            carveCircle(m, px, py, 2)
            local ax, ay = nearestOpen(px + 2, py + 2)
            local sd = ns.ZONES[opts.side]
            objects[#objects + 1] = { kind = "exit", style = "down", side = true, x = px + 0.5, y = py + 0.5, to = opts.side,
                name = sd.name, arriveX = (ax or px) + 0.5, arriveY = (ay or py) + 0.5 }
        end
    end
    -- The far end holds the boss's lair, or the way onward: the road off the exit edge, or stairs down.
    if zone.boss then
        carveCircle(m, fx, fy, 6)
        m.bossSpot = { x = fx + 0.5, y = fy + 0.5 }
    elseif opts.next then
        local nextName = ns.ZONES[opts.next].name
        if edgeExit and ends then
            local ex, ey = nearestOpen(ends.bx, ends.by)
            local ix, iy = nearestOpen(ends.b2x, ends.b2y)
            objects[#objects + 1] = { kind = "exit", style = "edge", x = ex + 0.5, y = ey + 0.5, to = opts.next,
                name = nextName, arriveX = ix + 0.5, arriveY = iy + 0.5 }
            fx, fy = ix, iy
        else
            -- Outdoors the way down lies near the exit edge; underground at the far end.
            if ends then fx, fy = nearestOpen(ends.b2x, ends.b2y) end
            carveCircle(m, fx, fy, 2)
            objects[#objects + 1] = { kind = "exit", style = "down", x = fx + 0.5, y = fy + 0.5, to = opts.next,
                name = nextName }
            local ox, oy = nearestOpen(fx - 2, fy - 2)
            objects[#objects].arriveX, objects[#objects].arriveY = (ox or fx) + 0.5, (oy or fy) + 0.5
        end
    elseif opts.hoard then
        -- A side dungeon's far end: the hidden hoard.
        carveCircle(m, fx, fy, 4)
        objects[#objects + 1] = { kind = "chest", hoard = true, x = fx + 0.5, y = fy + 0.5,
            name = { "숨겨진 보물", "Hidden Hoard" }, sprite = "obj_chest_quest" }
        m.hoardSpot = { x = fx + 0.5, y = fy + 0.5 }
    end
    -- The area's places: landmarks in open ground and caves, rooms with a purpose underground.
    local marks = { chests = {}, shrines = {}, guards = {}, urns = {} }
    if ns.Landmarks then
        local avoid = { { m.spawn.x, m.spawn.y, 7 } }
        for _, o in ipairs(objects) do avoid[#avoid + 1] = { o.x, o.y, 6 } end
        if m.bossSpot then avoid[#avoid + 1] = { m.bossSpot.x, m.bossSpot.y, 8 } end
        if m.hoardSpot then avoid[#avoid + 1] = { m.hoardSpot.x, m.hoardSpot.y, 7 } end
        marks = ns.Landmarks.Place(m, rng, zone, avoid)
        m.places = marks.places
    end
    m.rooms, m.spine = nil, nil
    local size = max(w, h)
    -- Candidate tiles sorted into "anywhere" and "deep" lists.
    local anywhere, deep, past = {}, {}, {}
    for y = 2, h - 3 do
        for x = 2, w - 3 do
            local d = dist[y * w + x + 1]
            -- (in the first areas the way in is left clear a little longer: a hero with one skill
            -- has a few steps to find its feet before the first pack)
            if d and d >= (((opts.level or 1) <= 2) and 16 or 11) and m:isOpen(x, y) then
                local ex, ey = x - fx, y - fy
                if ex * ex + ey * ey > 49 then
                    anywhere[#anywhere + 1] = { x, y }
                    if d >= 32 then past[#past + 1] = { x, y } end
                    if d >= far * 0.55 then deep[#deep + 1] = { x, y } end
                end
            end
        end
    end
    if #deep == 0 then deep = anywhere end
    local taken = {}
    local function pickSpot(list, minGap)
        for _ = 1, 40 do
            if #list == 0 then return nil end
            local c = list[rng:int(1, #list)]
            local ok = true
            for _, t in ipairs(taken) do
                local dx, dy = c[1] - t[1], c[2] - t[2]
                if dx * dx + dy * dy < minGap * minGap then ok = false; break end
            end
            if ok then taken[#taken + 1] = c; return c[1], c[2] end
        end
        return nil
    end

    -- What the places hold.
    for _, c in ipairs(marks.chests) do
        objects[#objects + 1] = { kind = "chest", x = c[1] + 0.5, y = c[2] + 0.5,
            name = { "보물 상자", "Treasure Chest" }, sprite = "obj_chest" }
        taken[#taken + 1] = { c[1], c[2] }
    end
    for _, c in ipairs(marks.shrines) do
        local sh = ns.SHRINES[rng:int(1, #ns.SHRINES)]
        objects[#objects + 1] = { kind = "shrine", shrine = sh.id, make = rng:int(0, 1), x = c[1] + 0.5, y = c[2] + 0.5, name = sh.name }
        taken[#taken + 1] = { c[1], c[2] }
    end
    for _, c in ipairs(marks.urns) do
        if m:isOpen(c[1], c[2]) then
            objects[#objects + 1] = { kind = "urn", x = c[1] + 0.5, y = c[2] + 0.5, name = { "통", "Barrel" } }
        end
    end
    for _, c in ipairs(marks.guards) do taken[#taken + 1] = { c[1], c[2] } end
    -- Doors (open as the hero comes up to them) and dart traps in the walls.
    if marks.doors and #marks.doors > 0 then
        m.doors, m.doorAt = {}, {}
        for _, d in ipairs(marks.doors) do
            local x, y, axis, n = d[1], d[2], d[3], d[4]
            local o = { kind = "door", axis = axis, span = n, name = { "문", "Door" },
                x = x + ((axis == "x") and n / 2 or 0.5), y = y + ((axis == "x") and 0.5 or n / 2) }
            objects[#objects + 1] = o
            m.doors[#m.doors + 1] = o
            for k = 0, n - 1 do
                local tx, ty = (axis == "x") and (x + k) or x, (axis == "x") and y or (y + k)
                m.doorAt[ty * w + tx + 1] = o
            end
        end
    end
    local actEl = TRAP_ELEMENT[zone.act or 1] or "phys"
    if marks.traps and #marks.traps > 0 then
        m.traps = {}
        for _, t in ipairs(marks.traps) do
            local o = { kind = "trap", x = t[1] + 0.5, y = t[2] + 0.5, dx = t[3], dy = t[4], cd = rng:range(0, 1.5),
                element = actEl, name = { "화살 함정", "Dart Trap" } }
            objects[#objects + 1] = o
            m.traps[#m.traps + 1] = o
        end
    end

    if opts.questChest then
        local x, y = pickSpot(deep, 6)
        if x then
            objects[#objects + 1] = { kind = "chest", quest = true, x = x + 0.5, y = y + 0.5,
                name = { "오래된 궤짝", "Old Coffer" }, sprite = "obj_chest_quest" }
        end
    end
    for _ = 1, max(1, scaled(rng:int(3, 5)) - #marks.chests) do
        local x, y = pickSpot(anywhere, 8)
        if x then
            objects[#objects + 1] = { kind = "chest", x = x + 0.5, y = y + 0.5,
                name = { "보물 상자", "Treasure Chest" }, sprite = "obj_chest",
                -- Now and then a chest is trapped: it bursts as it opens.
                trap = rng:chance(outdoor and 0.08 or 0.16) and actEl or nil }
        end
    end

    -- A shrine or two, away from everything else.
    for _ = 1, scaled(rng:int(1, 2)) - #marks.shrines do
        local x, y = pickSpot(anywhere, 10)
        if x then
            local sh = ns.SHRINES[rng:int(1, #ns.SHRINES)]
            objects[#objects + 1] = { kind = "shrine", shrine = sh.id, make = rng:int(0, 1), x = x + 0.5, y = y + 0.5, name = sh.name }
        end
    end
    -- Barrels and crates left lying about, in twos and threes.
    for _ = 1, scaled(rng:int(5, 8)) do
        local x, y = pickSpot(anywhere, 5)
        if x then
            for _, off in ipairs({ { 0, 0 }, { 1, 0 }, { 0, 1 } }) do
                local ux, uy = x + off[1], y + off[2]
                if m:isOpen(ux, uy) and (off[1] + off[2] == 0 or rng:chance(0.6)) then
                    objects[#objects + 1] = { kind = "urn", x = ux + 0.5, y = uy + 0.5, name = { "통", "Barrel" } }
                end
            end
        end
    end

    -- Monster packs.
    local spawns = {}
    m.spawns = spawns
    local packId = 0
    local function addPack(cx, cy, mtype, count, leader)
        packId = packId + 1
        local placed = 0
        for _ = 1, count * 6 do
            if placed >= count then break end
            local x, y = cx + rng:int(-2, 2), cy + rng:int(-2, 2)
            if m:walkable(x, y) then
                placed = placed + 1
                local s = { type = mtype, x = x + 0.5, y = y + 0.5, pack = packId }
                if leader and placed == 1 then
                    for k, v in pairs(leader) do s[k] = v end
                end
                spawns[#spawns + 1] = s
            end
        end
    end
    if zone.boss then
        spawns[#spawns + 1] = { type = zone.boss, x = m.bossSpot.x, y = m.bossSpot.y, pack = 0, rarity = 3 }
    end
    if opts.named then
        local x, y = pickSpot(deep, 7)
        if not x then x, y = pickSpot(anywhere, 4) end
        if x then
            local nd = opts.named
            addPack(x, y, nd.base, 4, { rarity = 2, mods = nd.mods, named = nd.id, customName = nd.target,
                size = nd.size, hpMul = nd.hpMul, dmgMul = nd.dmgMul })
            -- (her brood about her: a pack of another kind beside the named one)
            if nd.brood then addPack(x, y, nd.brood, nd.broodCount or 6) end
        end
    end
    -- Packs by the ground there is to cover (an area of the larger maps holds about two and a half
    -- times the monsters of the first ones; Monsters.lua divides their experience to match).
    -- Each place's guards: a champion pack or a leader with its pack, standing among the ruins.
    -- The hoard's keepers: a leader of two gifts and a champion pack.
    if m.hoardSpot then
        local mtype = rng:pick(zone.monsters)
        local def = ns.MONSTERS[mtype]
        local mods = { rng:pick(ns.ELITE_MOD_LIST) }
        local second = rng:pick(ns.ELITE_MOD_LIST)
        if second ~= mods[1] then mods[2] = second end
        addPack(floor(m.hoardSpot.x) - 2, floor(m.hoardSpot.y) - 2, mtype, rng:int(def.pack[1], def.pack[2]) + 1,
            { rarity = 2, mods = mods })
        packId = packId + 1
        local ctype = rng:pick(zone.monsters)
        for _ = 1, 3 do
            local sx2, sy2 = floor(m.hoardSpot.x) + rng:int(1, 3), floor(m.hoardSpot.y) + rng:int(-2, 2)
            if m:walkable(sx2, sy2) then spawns[#spawns + 1] = { type = ctype, x = sx2 + 0.5, y = sy2 + 0.5, pack = packId, rarity = 1 } end
        end
    end
    -- (In the first areas a place is held by an ordinary pack.)
    local lvl = opts.level or 1
    -- The first areas are thinner and their packs smaller: a hero of the first levels has one skill
    -- and no potions to speak of, and met pack after pack in the first area (some forty of them).
    -- Each of those met is worth the more (Monsters.lua), so the hero still comes to each area at the
    -- level it was made for.
    local thin = (lvl <= 2 and 0.5) or (lvl <= 3 and 0.62) or (lvl <= 4 and 0.74) or (lvl <= 6 and 0.87) or 1
    local function packSize(def)
        local lo, hi = def.pack[1], def.pack[2]
        if lvl <= 2 then hi = max(lo, math.ceil((lo + hi) / 2)) elseif lvl <= 4 then hi = max(lo, hi - 1) end
        return rng:int(lo, hi)
    end
    local sizeK = (lvl <= 2 and 0.88) or (lvl <= 4 and 0.92) or 1
    m.xpMul = 1 / (thin * sizeK)
    for k, c in ipairs(marks.guards) do
        local mtype = rng:pick(zone.monsters)
        local def = ns.MONSTERS[mtype]
        if lvl < 5 or (lvl < 12 and k % 2 == 0) then
            addPack(c[1], c[2], mtype, packSize(def))
        elseif k % 2 == 1 then
            addPack(c[1], c[2], mtype, rng:int(def.pack[1], def.pack[2]), { rarity = 2, mods = { rng:pick(ns.ELITE_MOD_LIST) } })
        else
            packId = packId + 1
            for _ = 1, rng:int(2, 3) do
                local sx2, sy2 = c[1] + rng:int(-1, 1), c[2] + rng:int(-1, 1)
                if m:walkable(sx2, sy2) then
                    spawns[#spawns + 1] = { type = mtype, x = sx2 + 0.5, y = sy2 + 0.5, pack = packId, rarity = 1 }
                end
            end
        end
    end
    local packs = floor(max(14, min(80, floor(floors / 230))) * thin + 0.5) - #marks.guards + (opts.packs or 0)
    local eliteEvery = ((opts.packs or 0) >= 5) and 5 or 6
    for p = 1, packs do
        -- (in the first areas a new hero meets ordinary packs first: no leader within the first
        -- thirty-odd steps of the way in; in the first two, no leader and no band of veterans short
        -- of the area's deeper half, where a hero with one skill has a level or two behind it)
        -- (and its packs stand further apart, so that one fight does not wake the next)
        local list = anywhere
        if lvl <= 2 and (p % eliteEvery == 0 or p % eliteEvery == 3) then list = deep
        elseif lvl < 5 and p % eliteEvery == 0 and #past > 0 then list = past end
        local x, y = pickSpot(list, lvl <= 4 and 9 or 6)
        if x then
            local mtype = rng:pick(zone.monsters)
            local def = ns.MONSTERS[mtype]
            local count = packSize(def)
            if p % eliteEvery == 0 then
                local mods = { rng:pick(ns.ELITE_MOD_LIST) }
                if (opts.level or 1) >= 12 and rng:chance(0.6) then
                    local second = rng:pick(ns.ELITE_MOD_LIST)
                    if second ~= mods[1] then mods[2] = second end
                end
                -- From the second act on, a third of the leaders carry an aura.
                if (opts.level or 1) >= 9 and rng:chance(0.33) then mods[#mods + 1] = rng:pick(ns.ELITE_AURA_LIST) end
                addPack(x, y, mtype, count, { rarity = 2, mods = mods })
            elseif p % eliteEvery == 3 then
                packId = packId + 1
                for _ = 1, rng:int(2, 3) do
                    local sx2, sy2 = x + rng:int(-1, 1), y + rng:int(-1, 1)
                    if m:walkable(sx2, sy2) then
                        spawns[#spawns + 1] = { type = mtype, x = sx2 + 0.5, y = sy2 + 0.5, pack = packId, rarity = 1 }
                    end
                end
            else
                addPack(x, y, mtype, count)
            end
        end
    end
    return m
end
