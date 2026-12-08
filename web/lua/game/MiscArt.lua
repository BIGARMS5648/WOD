-- The browser's 2D art: which picture (web/assets/img/<file>.webp) holds what, and where on it.
-- Kept by hand now (its first packing tool was retired with the WoW addon).
-- Rejuvenation potions (icons and how they lie on the ground), charms, and the 3 and 4 key prompts.
local ADDON, ns = ...
local A = ns.ART
A.iconAtlas[5] = { "ui_icons5", 512, 256 }
A.icons.potion_rejuv = { 0, 0, 64, 5 }
A.icons.potion_full = { 64, 0, 64, 5 }
A.icons.k_3 = { 128, 0, 48, 5 }
A.icons.k_4 = { 176, 0, 48, 5 }
A.icons.charm_1 = { 0, 64, 64, 5 }
A.icons.charm_2 = { 64, 64, 64, 5 }
A.icons.charm_3 = { 128, 64, 64, 5 }
A.icons.charm_4 = { 192, 64, 64, 5 }
A.icons.charm_5 = { 256, 64, 64, 5 }
A.icons.charm_6 = { 320, 64, 64, 5 }
A.icons.charm_7 = { 384, 64, 64, 5 }
A.icons.charm_8 = { 448, 64, 64, 5 }
A.itemIcons.charm_s = { "charm_1", "charm_2", "charm_3", "charm_4", "charm_5", "charm_6", "charm_7", "charm_8" }
A.itemIcons.charm_l = { "charm_1", "charm_2", "charm_3", "charm_4", "charm_5", "charm_6", "charm_7", "charm_8" }
A.itemIcons.charm_g = { "charm_1", "charm_2", "charm_3", "charm_4", "charm_5", "charm_6", "charm_7", "charm_8" }
A.icons.jewel_1 = { 256, 0, 64, 5 }
A.icons.jewel_2 = { 320, 0, 64, 5 }
A.icons.jewel_3 = { 384, 0, 64, 5 }
A.icons.jewel_4 = { 448, 0, 64, 5 }
A.icons.jewel_5 = { 0, 192, 64, 5 }
A.icons.jewel_6 = { 64, 192, 64, 5 }
A.itemIcons.jewel = { "jewel_1", "jewel_2", "jewel_3", "jewel_4", "jewel_5", "jewel_6" }
A.loot.items.rejuv = { 1, 129, 28, 30, 0.429, 0.833, 0.259, 0.278, file = "ui_icons5", W = 512, H = 256 }
A.loot.items.rejuvFull = { 41, 129, 36, 39, 0.429, 0.833, 0.337, 0.361, file = "ui_icons5", W = 512, H = 256 }
