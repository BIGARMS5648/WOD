-- Headless check of the web bridge: lua5.4 web/lua/test_bridge.lua (from the repository root).
local ns = {}
for _, f in ipairs({ "Core", "Sounds", "Data", "Classes", "Loot", "Story", "Art", "Creatures", "Actors", "UIArt", "BeastIcons",
    "MiscArt", "UISkin", "TitleArt", "Tiles", "Props", "Map", "Items", "Game", "Monsters", "Skills", "Bot" }) do
    assert(loadfile("AshenAbyss/" .. f .. ".lua"))("AshenAbyss", ns)
end
local Json = dofile("web/lua/json.lua")
assert(loadfile("web/lua/bridge.lua"))(ns, Json)
local Web = _G.Web
assert(Web.Boot("", "ko"))
assert(Web.NewHero("vanguard", "Tester", false))
local clock = os.clock()
local bytes, frames = 0, 0
for i = 1, 600 do
    local s = Web.Frame(1 / 60)
    bytes, frames = bytes + #s, frames + 1
end
local map = Web.Map()
print("frame avg bytes", bytes // frames, "map bytes", #map, "time", os.clock() - clock)
ns.Game:EnterZone("a1z1", nil)
Web.Bot(true)
local maxb = 0
for i = 1, 60 * 120 do
    local s = Web.Frame(1 / 60)
    if #s > maxb then maxb = #s end
end
print("field max frame bytes", maxb, "kills", ns.Game.char.kills, "time", os.clock() - clock)
local sv = Web.Save()
print("save bytes", #sv)
assert(Web.Boot(sv, "ko"))
print(Web.Heroes())
local s = Web.Frame(1/60)
print(s:sub(1, 300))
assert(loadfile("web/lua/data.lua"))(ns, Json)
local st = Web.Static()
print("static bytes", #st)
assert(loadfile("web/lua/view.lua"))(ns, Json)
ns.Game:EnterTown(1)
for _, f in ipairs({ "Inv", "Char", "Skills", "Quests", "Talk", "Vendor", "Smith", "Captain", "Vault", "Waygate", "Options" }) do
    local s = Web[f]()
    assert(type(s) == "string" and #s > 2, f)
end
print("views ok", #Web.Inv(), #Web.Skills())
print(Web.ItemTip("equip", "weapon", true):sub(1, 200))
