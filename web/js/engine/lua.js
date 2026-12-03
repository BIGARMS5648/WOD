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
    -- The rules were written for Lua 5.1 (the WoW client's); what 5.4 dropped is put back.
    math.atan2 = math.atan2 or function(y, x) return math.atan(y, x) end
    math.pow = math.pow or function(a, b) return a ^ b end
    math.log10 = math.log10 or function(v) return math.log(v, 10) end
    math.fmod = math.fmod
    math.mod = math.mod or math.fmod
    math.ldexp = math.ldexp or function(m, e) return m * 2.0 ^ e end
    unpack = unpack or table.unpack
    loadstring = loadstring or load
    table.getn = table.getn or function(t) return #t end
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
  for (const name of ['json', 'bridge', 'data', 'view']) lua.global.set('__src_' + name, LUA['web/' + name]);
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
    web("view", ns, Json)
  `);
  // (wasmoon cannot pass a JS null into Lua: it throws. Every call to Web passes them as nil.)
  const raw = lua.global.get('Web');
  const wrapped = new Map();
  const Web = new Proxy(raw, {
    get(t, k) {
      const f = t[k];
      if (typeof f !== 'function') return f;
      let w = wrapped.get(k);
      if (!w || w.f !== f) {
        w = { f, call: (...a) => f(...a.map((v) => (v === null ? undefined : v))) };
        wrapped.set(k, w);
      }
      return w.call;
    },
  });
  return { lua, Web };
}
