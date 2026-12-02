-- Ashen Abyss: map generation, field of view and pathfinding.
local ADDON, ns = ...
local floor, abs, min, max, sqrt = math.floor, math.abs, math.min, math.max, math.sqrt

local Map = {}
Map.__index = Map
ns.Map = Map

-- WALL blocks movement and sight; PIT (water, chasm) and PROP (tree, rock, pillar) block
-- movement only.
local WALL, FLOOR, PIT, PROP = 0, 1, 2, 3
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
    return self.tiles[y * self.w + x + 1] == WALL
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
    local w, h, tiles = self.w, self.h, self.tiles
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

-- Tile-to-tile sight used by the field of view (Bresenham, end tile excluded).
local function tileLine(self, x0, y0, x1, y1)
    local dx, dy = abs(x1 - x0), abs(y1 - y0)
    local sx = (x0 < x1) and 1 or -1
    local sy = (y0 < y1) and 1 or -1
    local err = dx - dy
    local x, y = x0, y0
    local w, tiles = self.w, self.tiles
    while true do
        if x == x1 and y == y1 then return true end
        if (x ~= x0 or y ~= y0) and tiles[y * w + x + 1] == WALL then return false end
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

local function genCave(m, rng)
    local w, h = m.w, m.h
    local t = m.tiles
    for y = 0, h - 1 do
        for x = 0, w - 1 do
            local border = x < 2 or y < 2 or x >= w - 2 or y >= h - 2
            t[y * w + x + 1] = (border or rng:chance(0.43)) and WALL or FLOOR
        end
    end
    for _ = 1, 5 do
        local nt = {}
        for y = 0, h - 1 do
            for x = 0, w - 1 do
                local walls = 0
                for dy = -1, 1 do
                    for dx = -1, 1 do
                        local nx, ny = x + dx, y + dy
                        if nx < 2 or ny < 2 or nx >= w - 2 or ny >= h - 2 or t[ny * w + nx + 1] == WALL then
                            walls = walls + 1
                        end
                    end
                end
                nt[y * w + x + 1] = (walls >= 5) and WALL or FLOOR
            end
        end
        t = nt
    end
    -- Widen: walls mostly surrounded by floor are removed.
    local nt = {}
    for y = 0, h - 1 do
        for x = 0, w - 1 do
            local i = y * w + x + 1
            nt[i] = t[i]
            if t[i] == WALL and x >= 2 and y >= 2 and x < w - 2 and y < h - 2 then
                local floors = 0
                for dy = -1, 1 do
                    for dx = -1, 1 do
                        if t[(y + dy) * w + x + dx + 1] == FLOOR then floors = floors + 1 end
                    end
                end
                if floors >= 5 then nt[i] = FLOOR end
            end
        end
    end
    m.tiles = nt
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

-- The town: open ground between cliffs at the back and the tree line at the front.
local function buildTown(act, rng)
    local w, h = 34, 30
    local m = Map.New(w, h)
    m.isTown = true
    m.belt = {}
    local xb, yb = w - 1 - BELT, h - 1 - BELT
    for y = 2, h - 1 do
        for x = 2, w - 1 do
            local i = y * w + x + 1
            local depth = max(x - xb, y - yb)
            if depth >= 1 then
                m.tiles[i] = PROP
                m.belt[i] = depth
            else
                m.tiles[i] = FLOOR
            end
        end
    end
    -- The camp is laid out around the line that runs straight down the screen (x - y = 2): the gate at
    -- the back, the fire in the middle, and the trail out through a gap in the tree line at the front.
    for y = 2, h - 1 do
        for x = 2, w - 1 do
            local i = y * w + x + 1
            if m.belt[i] and abs((x - y) - 2) <= 2 then
                m.tiles[i] = FLOOR
                m.belt[i] = nil
            end
        end
    end
    m.spawn = { x = 16.0, y = 15.0 }
    m.objects = {
        { kind = "npc_quest", x = 8.5, y = 14.5, name = act.questNpc, sprite = "npc_quest" },
        { kind = "npc_vendor", x = 16.5, y = 6.5, name = act.vendorNpc, sprite = "npc_vendor" },
        { kind = "waygate", x = 10.0, y = 8.0, name = { "차원문", "Waygate" }, sprite = "obj_waygate" },
        { kind = "exit", x = 24.5, y = 22.5, to = act.zones[1].id, name = act.zones[1].name, sprite = "obj_exit" },
        { kind = "stash", x = 20.5, y = 11.5, name = { "보관함", "Stash" }, sprite = "obj_chest" },
    }
    -- Camp furniture and trees: block movement, drawn from the tileset's town props. A tent is two
    -- tiles (tentA with tentA2 north of it, tentB with tentB2 west of it).
    m.townProps = {
        -- the quest giver's tent on the left, the merchant's on the right with wares beside it
        { 6, 11, "tentA" }, { 6, 10, "tentA2" }, { 16, 3, "tentB" }, { 15, 3, "tentB2" },
        { 18, 5, "crate" }, { 19, 5, "crate" }, { 20, 7, "cart" }, { 18, 8, "anvil" },
        -- two more at the back of the camp
        { 4, 6, "tentA" }, { 4, 5, "tentA2" }, { 10, 3, "tentB" }, { 9, 3, "tentB2" },
        -- the fire, with seats either side
        { 15, 13, "fire" }, { 17, 11, "logs" }, { 13, 15, "logs" },
        -- stores beside the stash
        { 22, 11, "crate" }, { 22, 12, "crate" },
        -- the edges of the clearing
        { 3, 3, "tree" }, { 3, 13, "tree" }, { 3, 20, "tree" }, { 22, 3, "tree" }, { 26, 6, "tree" },
        { 26, 14, "tree" }, { 9, 21, "tree" }, { 6, 17, "rock" }, { 24, 10, "rock" }, { 10, 18, "stump" },
        { 21, 22, "sign" },
    }
    for _, tp in ipairs(m.townProps) do m:set(tp[1], tp[2], PROP) end
    m.portalSpot = { x = 12.5, y = 18.5 }
    m:revealAll()
    return m
end

-- opts: { town = act } or { zone = zoneDef, prev = id, next = id, questChest = bool, named = questDef, level = n,
--         packs = extra monster packs }
function Map.Generate(opts, seed)
    local rng = ns.NewRNG(seed)
    if opts.town then return buildTown(opts.town, rng) end
    local zone = opts.zone
    local size = (zone.gen == "field") and 74 or 78
    local m, floors
    for attempt = 1, 8 do
        m = Map.New(size, size)
        if zone.gen == "rooms" then
            genRooms(m, rng)
        elseif zone.gen == "cave" then
            genCave(m, rng)
            openThinWalls(m)
        else
            genField(m, rng, zone.pits)
            openThinWalls(m)
        end
        closeGaps(m, PIT)
        if zone.gen == "field" then closeGaps(m, WALL) end
        pruneThin(m, WALL)
        pruneThin(m, PIT)
        -- Ground that cannot be reached is filled in: with rock underground, with scenery outdoors.
        floors = keepLargest(m, (zone.gen == "field") and PROP or nil)
        if floors > size * size * 0.3 or (zone.gen == "rooms" and floors > 800) then break end
        if attempt == 8 then
            m = Map.New(size, size)
            genRooms(m, rng)
            pruneThin(m, WALL)
            floors = keepLargest(m)
        end
    end
    if zone.gen ~= "field" then markProps(m, (zone.gen == "cave") and 5 or 2) end
    m.zone = zone
    m.seed = seed

    -- Entrance: an open tile close to a random corner.
    local corner = rng:int(1, 4)
    local tx = (corner == 1 or corner == 3) and 4 or size - 5
    local ty = (corner <= 2) and 4 or size - 5
    local sx, sy, sd
    for y = 2, size - 3 do
        for x = 2, size - 3 do
            if m:isOpen(x, y) then
                local d = (x - tx) * (x - tx) + (y - ty) * (y - ty)
                if not sd or d < sd then sd, sx, sy = d, x, y end
            end
        end
    end
    if not sx then
        for y = 2, size - 3 do
            for x = 2, size - 3 do
                if m:walkable(x, y) and not sx then sx, sy = x, y end
            end
        end
    end
    m.spawn = { x = sx + 0.5, y = sy + 0.5 }
    local dist, far, fx, fy = distanceField(m, sx, sy)
    m.maxDist = far

    local objects = {}
    m.objects = objects
    local prevName = opts.prev and ((opts.prev == "town") and opts.townName or ns.ZONES[opts.prev].name)
    objects[#objects + 1] = { kind = "exit", x = sx + 0.5, y = sy + 0.5, to = opts.prev or "town", back = true,
        name = prevName, sprite = "obj_exit" }

    -- The far end holds either the boss arena or the way onward.
    if zone.boss then
        carveCircle(m, fx, fy, 6)
        m.bossSpot = { x = fx + 0.5, y = fy + 0.5 }
    elseif opts.next then
        objects[#objects + 1] = { kind = "exit", x = fx + 0.5, y = fy + 0.5, to = opts.next,
            name = ns.ZONES[opts.next].name, sprite = "obj_exit" }
    end

    -- Candidate tiles sorted into "anywhere" and "deep" lists.
    local anywhere, deep = {}, {}
    for y = 2, size - 3 do
        for x = 2, size - 3 do
            local d = dist[y * size + x + 1]
            if d and d >= 11 and m:isOpen(x, y) then
                local ex, ey = x - fx, y - fy
                if ex * ex + ey * ey > 49 then
                    anywhere[#anywhere + 1] = { x, y }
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

    if opts.questChest then
        local x, y = pickSpot(deep, 6)
        if x then
            objects[#objects + 1] = { kind = "chest", quest = true, x = x + 0.5, y = y + 0.5,
                name = { "오래된 궤짝", "Old Coffer" }, sprite = "obj_chest_quest" }
        end
    end
    for _ = 1, rng:int(3, 5) do
        local x, y = pickSpot(anywhere, 8)
        if x then
            objects[#objects + 1] = { kind = "chest", x = x + 0.5, y = y + 0.5,
                name = { "보물 상자", "Treasure Chest" }, sprite = "obj_chest" }
        end
    end

    -- A shrine or two, away from everything else.
    for _ = 1, rng:int(1, 2) do
        local x, y = pickSpot(anywhere, 10)
        if x then
            local sh = ns.SHRINES[rng:int(1, #ns.SHRINES)]
            objects[#objects + 1] = { kind = "shrine", shrine = sh.id, make = rng:int(0, 1), x = x + 0.5, y = y + 0.5, name = sh.name }
        end
    end
    -- Barrels and crates left lying about, in twos and threes.
    for _ = 1, rng:int(5, 8) do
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
            addPack(x, y, opts.named.base, 4, { rarity = 2, mods = opts.named.mods, named = opts.named.id,
                customName = opts.named.target })
        end
    end
    local packs = max(14, min(30, floor(floors / 115))) + (opts.packs or 0)
    local eliteEvery = ((opts.packs or 0) >= 5) and 5 or 6
    for p = 1, packs do
        local x, y = pickSpot(anywhere, 6)
        if x then
            local mtype = rng:pick(zone.monsters)
            local def = ns.MONSTERS[mtype]
            local count = rng:int(def.pack[1], def.pack[2])
            if p % eliteEvery == 0 then
                local mods = { rng:pick(ns.ELITE_MOD_LIST) }
                if (opts.level or 1) >= 12 and rng:chance(0.6) then
                    local second = rng:pick(ns.ELITE_MOD_LIST)
                    if second ~= mods[1] then mods[2] = second end
                end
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
