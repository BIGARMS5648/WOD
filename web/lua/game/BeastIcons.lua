-- The browser's 2D art: which picture (web/assets/img/<file>.webp) holds what, and where on it.
-- Kept by hand now (its first packing tool was retired with the WoW addon).
-- The Wildcaller's beasts, cut from their own outlines into the icon plate.
local ADDON, ns = ...
local A = ns.ART
A.iconAtlas[4] = { "ui_icons4", 512, 64 }
A.icons.w_eagle = { 0, 0, 64, 4 }
A.icons.w_wolf = { 64, 0, 64, 4 }
A.icons.w_boar = { 128, 0, 64, 4 }
A.icons.w_bearpal = { 192, 0, 64, 4 }
A.icons.w_tiger = { 256, 0, 64, 4 }
A.icons.w_gorilla = { 320, 0, 64, 4 }
