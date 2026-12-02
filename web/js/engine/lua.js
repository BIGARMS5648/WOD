// Ashen Abyss (web): starts the Lua runtime and loads the game's rules into it.
// The same Lua files the addon runs (AshenAbyss/*.lua) are bundled into gen/lua_bundle.js by
// tools/build_web.py; web/lua/bridge.lua is the only way the page talks to them.
import { LUA, LUA_ORDER } from '../../gen/lua_bundle.js';

export async function startLua(lang) {
  const factory = new window.wasmoon.LuaFactory(new URL('../../vendor/wasmoon/glue.wasm', import.meta.url).href);
  const lua = await factory.createEngine({ injectObjects: false, enableProxy: true });
  const locale = lang === 'en' ? 'enUS' : 'koKR';
  await lua.doString(`
    function GetLocale() return "${locale}" end
    ns = {}
    function __load(name, src)
      local f, err = load(src, "@" .. name .. ".lua")
      if not f then error(err) end
      f("AshenAbyss", ns)
    end
  `);
  const load = lua.global.get('__load');
  for (const name of LUA_ORDER) {
    try { load(name, LUA[name]); } catch (e) { throw new Error(`Lua ${name}: ${e.message || e}`); }
  }
  for (const name of ['json', 'bridge', 'data']) lua.global.set('__src_' + name, LUA['web/' + name]);
  await lua.doString(`
    local function web(name, ...)
      local f, err = load(_G["__src_" .. name], "@web/" .. name .. ".lua")
      if not f then error(err) end
      _G["__src_" .. name] = nil
      return f(...)
    end
    Json = web("json")
    web("bridge", ns, Json)
    web("data", ns, Json)
  `);
  return { lua, Web: lua.global.get('Web') };
}
