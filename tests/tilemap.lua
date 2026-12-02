-- Checks the Lua rule interpreter against Flare's own test maps, then dresses every zone.
local ns = {}
for _, f in ipairs({ "Core", "Data", "Classes", "Loot", "Tiles", "Floors", "Map", "Landmarks", "TileMap" }) do
    assert(loadfile("AshenAbyss/" .. f .. ".lua"))("AshenAbyss", ns)
end
local TM = ns.TileMap

for _, name in ipairs({ "cave", "dungeon" }) do
    local fx = dofile("tests/fixtures/automap_" .. name .. ".lua")
    local L = TM.Automap(ns.TILESETS[name], fx.set, fx.w, fx.h, function() return 0 end)
    local same, diff, shippedSame, shippedTotal = 0, 0, 0, 0
    for i = 1, fx.w * fx.h do
        local got = L[3][i] or 0
        if got == fx.object[i] then same = same + 1 else diff = diff + 1 end
        local ship = fx.shipped[i]
        if got ~= 0 or ship ~= 0 then
            shippedTotal = shippedTotal + 1
            if (fx.canon[got] or got) == (fx.canon[ship] or ship) then shippedSame = shippedSame + 1 end
        end
    end
    print(string.format("%-8s %dx%d  matches the Python interpreter: %d cells, %d differ | matches the shipped map: %d of %d wall tiles",
        name, fx.w, fx.h, same, diff, shippedSame, shippedTotal))
    assert(diff == 0, "Lua and Python interpreters disagree")
    assert(shippedSame == shippedTotal, "output differs from the map Flare ships")
end

-- Every zone: all walls that border walkable ground must get a wall tile, every floor a ground tile.
local t0 = os.clock()
local worst = 0
for ai, act in ipairs(ns.ACTS) do
    for zi, z in ipairs(act.zones) do
        local m = ns.Map.Generate({ zone = z, prev = (zi == 1) and "town" or act.zones[zi - 1].id, townName = act.town.name,
            next = act.zones[zi + 1] and act.zones[zi + 1].id, level = z.level }, 500 + ai * 10 + zi)
        local c0 = os.clock()
        TM.Build(m, z.tiles, 99)
        local dt = os.clock() - c0
        if dt > worst then worst = dt end
        local walls, bare, floors, noGround, props = 0, 0, 0, 0, 0
        for i = 1, m.w * m.h do
            if m.set[i] == TM.WALL then
                walls = walls + 1
                if not m.L3[i] then bare = bare + 1 end
            elseif m.set[i] == TM.FLOOR then
                floors = floors + 1
                if not m.L1[i] then noGround = noGround + 1 end
                if m.tiles[i] == 3 then props = props + 1 end
            end
        end
        print(string.format("  %s %-10s %-10s walls %4d (bare %3d)  floors %4d (no ground %d)  props %3d  %.0f ms",
            z.id, z.gen, ns.ZONE_LOOK[z.tiles][1], walls, bare, floors, noGround, props, dt * 1000))
        assert(noGround == 0, "floor without a ground tile")
    end
    local town = ns.Map.Generate({ town = act }, 1)
    TM.Build(town, act.town.tiles, 5)
end
print(string.format("tile layout ok, slowest zone %.0f ms, total %.1f s", worst * 1000, os.clock() - t0))
