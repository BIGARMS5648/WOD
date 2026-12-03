-- Ashen Abyss: sound effects. The game names what happened (G:Sound "hit"); this plays one of
-- that sound's recordings, unless muted or too many are already sounding.
local ADDON, ns = ...
local Sound = {}
ns.Sound = Sound

local PATH = "Interface\\AddOns\\" .. ns.ADDON .. "\\Sound\\"
-- Shortest time between two plays of the same sound, so a crowd dying is not a wall of noise.
local GAP = { hit = 0.08, swing = 0.12, shoot = 0.1, coins = 0.15, pick = 0.15, hurt = 0.5, block = 0.2, click = 0.05,
              die_beast = 0.12, die_undead = 0.12, die_slime = 0.12, die_goblin = 0.12, die_brute = 0.15, die_bug = 0.12,
              boom = 0.12, quake = 0.15, fire = 0.12, frost = 0.12, shock = 0.12, roar = 1.5, boss = 4, level = 1, quest = 1,
              effort = 0.8, shout = 1.5, grunt = 0.6, dying = 3,
              effort_f = 0.8, shout_f = 1.5, grunt_f = 0.6, hurt_f = 0.5, dying_f = 3,
              atk_beast = 0.25, atk_undead = 0.3, atk_slime = 0.25, atk_goblin = 0.25, atk_brute = 0.3, atk_bug = 0.2 }
local last = {}
local recent, recentT = 0, 0

function Sound.Play(key)
    key = key:match("^[^|]+")          -- (a sound's place, "key|x|y", is for the browser only)
    local db = AshenAbyssDB
    if (db and db.mute) or not PlaySoundFile then return end
    local n = ns.SOUNDS and ns.SOUNDS[key]
    if not n then return end
    local now = GetTime and GetTime() or 0
    if (last[key] or -10) + (GAP[key] or 0.1) > now then return end
    -- No more than six sounds start within any tenth of a second.
    if now - recentT > 0.1 then recentT, recent = now, 0 end
    if recent >= 6 then return end
    recent = recent + 1
    last[key] = now
    local i = (n > 1) and math.random(1, n) or 1
    PlaySoundFile(PATH .. key .. i .. ".ogg", "SFX")
end

-- Background music: one looping track at a time (nil stops it). Uses the client's music channel,
-- so its volume and on/off follow the client's own music settings as well.
local MUSIC = "Interface\\AddOns\\" .. ns.ADDON .. "\\Music\\"
function Sound.Music(key)
    local db = AshenAbyssDB
    if db and (db.mute or db.music == false) then key = nil end
    if key and not (ns.MUSIC and ns.MUSIC[key]) then key = nil end
    if key == Sound.musicKey then return end
    Sound.musicKey = key
    if key then
        if PlayMusic then PlayMusic(MUSIC .. key .. ".ogg") end
    elseif StopMusic then
        StopMusic()
    end
end

-- Plays what the game queued since the last frame.
function Sound.Flush(queue)
    for i = 1, #queue do Sound.Play(queue[i]) end
end
