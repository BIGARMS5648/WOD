# Art credits

All art in `AshenAbyss/Art` was built from freely licensed packs published on
[OpenGameArt.org](https://opengameart.org) and from the open-source game [Flare](https://flarerpg.org). `tools/build_art.py`, `tools/build_ui.py` and `tools/build_tiles.py` crop, recompose, resize and
convert them to TGA; the game tints some of them at runtime. Nothing here was drawn for this
project.

| Used for | Pack | Author | License |
| --- | --- | --- | --- |
| Cultist sprite (`spr_cultist`) | [Isometric Hero and Heroine](https://opengameart.org/content/isometric-hero-and-heroine) | Clint Bellanger | CC-BY 3.0 |
| `spr_zombie` | [Zombie Sprites](https://opengameart.org/content/zombie-sprites) | Clint Bellanger | CC-BY 3.0 |
| `spr_skeleton` | [Skeleton Warrior](https://opengameart.org/content/skeleton-warrior-0) | Clint Bellanger | CC-BY 3.0 |
| `spr_goblin` | [Goblin](https://opengameart.org/content/goblin) | Clint Bellanger | CC-BY 3.0 |
| `spr_ant` | [Antlion](https://opengameart.org/content/antlion) (ice ant sheet) | Clint Bellanger | CC-BY 3.0 |
| `spr_minotaur` | [Minotaur](https://opengameart.org/content/minotaur) | Clint Bellanger | CC-BY 3.0 |
| `spr_slime` | [Slime Flare sprite sheets](https://opengameart.org/content/slime-flare-sprite-sheets) | ryan.dansie | CC-BY 3.0 |
| `spr_demon` | [Demon - Flare sprite sheets](https://opengameart.org/content/demon-flare-sprite-sheets) | ryan.dansie | CC0 |
| `spr_orc_archer`, `spr_orc_heavy` | [Orc FLARE sprite sheets](https://opengameart.org/content/orc-flare-sprite-sheets) | johndh | CC-BY-SA 3.0 |
| `spr_spider` | [Spider FLARE sprite sheets](https://opengameart.org/content/spider-flare-sprite-sheets) | Wciow and johndh | CC-BY-SA 3.0 |
| `spr_bear` | [Werebear FLARE sprite sheets](https://opengameart.org/content/werebear-flare-sprite-sheets) | johndh | CC-BY-SA 3.0 |
| Map tiles (`ts_cave_*`, `ts_dungeon_*`, `ts_grassland_*`): ground, walls, cliffs, trees, props, gates, chests | [Flare](https://github.com/flareteam/flare-game) tilesets | Clint Bellanger and the Flare team | CC-BY-SA 3.0 |
| Map tiles (`ts_snowplains_*`) | [Flare](https://github.com/flareteam/flare-game) snow tileset ([OGA page](http://opengameart.org/content/isometric-snow-tileset-flare)) | rubberduck, based on Clint Bellanger's grassland tileset | CC-BY-SA 3.0 |
| HUD orbs: liquid and glass (`hud_orb_back`, `hud_orb_fill*`, `hud_orb_glass`) | [Dark ARPG UI](https://opengameart.org/content/dark-arpg-ui) | vault13dweller (uses p0ss's [Rusted Metal Texture Pack](https://opengameart.org/content/rusted-metal-texture-pack), CC-BY 3.0) | CC-BY 4.0 |
| Orb ring (`hud_orb_ring`) | [Health Orb 1.1](https://opengameart.org/content/health-orb-11) | itsmars | CC0 |
| Stash lintel (`ui_banner`) | [RPG BankStash](https://opengameart.org/content/rpg-bankstash) | itsmars | CC0 |
| The remaining Flare interface pieces: jewelled close and plus buttons, check boxes, tabs, the experience line, the enemy life bar (`ui_close`, `ui_plus`, `ui_tick`, `ui_tab_*`, `hud_xp`, `ui_foe*`) | [Flare](https://github.com/flareteam/flare-game) menu art | Clint Bellanger and the Flare team | CC-BY-SA 3.0 |
| The interface skin: panel frames, panel and field leather, title bands, buttons, slots, sockets, portrait frame and the bar along the bottom (`ui_panel`, `ui_wall`, `ui_slab`, `ui_header`, `ui_button*`, `ui_slot*`, `ui_inset`, `ui_portrait`, `hud_socket`, `hud_run`, `hud_end`, `hud_knot`), rendered by `tools/render_ui.py` and cut by `tools/build_ui_skin.py` | [Poly Haven](https://polyhaven.com): model fancy_picture_frame_02 (rendered with the rusty_metal_04 texture in place of its gilt), textures brown_leather and fabric_leather_02 | Poly Haven | CC0 |
| Skill, class and menu glyphs (carved into the icons in `ui_icons` and `ui_icons2`) | [700+ RPG Icons](https://opengameart.org/content/700-rpg-icons) | Lorc (pack posted by manwesulimo2004) | CC-BY 3.0 |
| Key and mouse prompts (in `ui_icons2`; keys 3 and 4 in `ui_icons5`) | [FREE Keyboard and controllers prompts pack](https://opengameart.org/content/free-keyboard-and-controllers-prompts-pack) | xelu | CC0 |
| Character portraits (in `ui_icons2`): details of old oil paintings by F. Yates, R. Bergh, N. Yaroshenko, A. Pike Barney, Antonello da Messina, G. B. Tiepolo, F. de Zurbarán, D. Velázquez, A. Allori and F. Hayez | [public domain portraits](https://opengameart.org/content/public-domain-portraits) | collected by qubodup from Wikimedia Commons | public domain / CC0 |
| Item, potion and gold icons (in `ui_icons3`; the rejuvenation potions in `ui_icons5`, the full one Flare's glowing potion turned purple, and the rejuvenation potions lying on the ground, Flare's life potion from `obj_loot` turned purple, the charms, Flare's paper talismans, and the jewels, Flare's white gem turned to six colours, built by `tools/build_misc_art.py`), the blank icon plate (under every glyph in `ui_icons`), empty equipment slot outlines (`ui_doll`) | [Flare](https://github.com/flareteam/flare-game) icons and menus | Clint Bellanger and the Flare team | CC-BY-SA 3.0 |
| Townsfolk (`spr_npcs`; the twenty townsfolk share six of these models, several of them tinted apart at runtime), shrine stones (`obj_shrine`) and the items that lie on the ground (`obj_loot`) | [Flare](https://github.com/flareteam/flare-game) NPC and loot renders | Clint Bellanger and the Flare team | CC-BY-SA 3.0 |
| Things in flight and effects on the ground (`fx_proj`, `fx_strike`, `fx_quake`, `fx_frost`, `fx_blast`, `fx_mend`, `fx_barrier`, `fx_spikes`, `fx_mist`, `fx_gore`, `fx_sigil`, `fx_caltrops`, `fx_trap`) | [Flare](https://github.com/flareteam/flare-game) power effects | Clint Bellanger and the Flare team | CC-BY-SA 3.0 |
| Effect flipbooks (`fx_*`) | [RPG VFX pack](https://opengameart.org/content/rpg-vfx-pack) | System G6 (Qoma) | CC0 |
| Particles (`p_*`) | [Particle Pack](https://opengameart.org/content/particle-pack-80-sprites) | Kenney (kenney.nl) | CC0 |

## Font (`AshenAbyss/Fonts/NanumMyeongjoBold.ttf`)

Nanum Myeongjo Bold, copyright 2010 NAVER Corporation, under the SIL Open Font License 1.1, shipped unmodified
(taken from Debian's `fonts-nanum` package). The licence text is in `AshenAbyss/Fonts/OFL.txt`.
Used for headings, names and the story; everything else uses the client's own font.

## Sound effects (`AshenAbyss/Sound/*.ogg`)

Trimmed, levelled and re-encoded by `tools/build_sounds.py`, which lists the source file of every sound.

| Sounds | Source | Author | License |
| --- | --- | --- | --- |
| Swings, spells, coins, gear, potions, interface clicks, shades, slimes, ogres, giants | [RPG Sound Pack](https://opengameart.org/content/rpg-sound-pack) | HaelDB | CC0 |
| Fire spells, stones, blades, metal, locks, gems, books, creatures | [80 CC0 RPG SFX](https://opengameart.org/content/80-cc0-rpg-sfx) | NoirPhantom89 | CC0 |
| Roars, hurts, bugs | [80 CC0 creature SFX](https://opengameart.org/content/80-cc0-creature-sfx) | Chasersgaming | CC0 |
| Jingles, frost and lightning spells, traps, goblins, growls, bag opening | [Fantasy Sound Effects Library](https://opengameart.org/content/fantasy-sound-effects-library) | WolfTech (Little Robot Sound Factory, www.littlerobotsoundfactory.com) | CC-BY 3.0 |
| Knives, chops, coins, doors, pages | [50 RPG sound effects](https://opengameart.org/content/50-rpg-sound-effects) | Kenney (kenney.nl) | CC0 |

License texts: [CC-BY 3.0](https://creativecommons.org/licenses/by/3.0/), [CC-BY 4.0](https://creativecommons.org/licenses/by/4.0/),
[CC-BY-SA 3.0](https://creativecommons.org/licenses/by-sa/3.0/),
[CC0](https://creativecommons.org/publicdomain/zero/1.0/).

The atlases derived from CC-BY-SA works (`spr_orc_archer`, `spr_orc_heavy`, `spr_spider`,
`spr_bear`, `spr_npcs`, `obj_loot`, `obj_shrine`, `fx_proj` and the effect textures named above, every `ts_*` tile atlas, and the interface textures still taken from Flare's menus and icons (the `ui_*` and `hud_*` files listed for Flare above, `ui_icons`, `ui_icons3`, `ui_icons5`, `ui_doll`) stay under CC-BY-SA 3.0.

`AshenAbyss/Tiles.lua` is generated from Flare's tileset definitions and Tiled automapping rules
(`tiled/*/rules` in the Flare repository, CC-BY-SA 3.0) and stays under that license as well.
`tests/fixtures/automap_*.lua` are excerpts of Flare's test maps used to check the rule interpreter.

All icons are shipped with the addon; nothing is taken from the game client's own icon files.

## Music

| Files | Source | Authors | Licence |
| --- | --- | --- | --- |
| `AshenAbyss/Music/*.ogg` (title, town, wild, cave, dungeon, boss, abyss), re-encoded | [Flare](https://github.com/flareteam/flare-game) soundtrack (`mods/fantasycore/music`) | Brandon Morris, remaxim and the Flare team (see Flare's CREDITS.txt) | CC-BY-SA 3.0 |
| `AshenAbyss/Sound/{flesh,bone,crit,gib,shatter,grunt,slam}*.ogg`, re-encoded | [Flare](https://github.com/flareteam/flare-game) sound effects (`mods/fantasycore/soundfx`) | the Flare team (see Flare's CREDITS.txt) | CC-BY-SA 3.0 |

## Pre-rendered creatures

Packed by `tools/build_creatures.py` (frames chosen, cropped and resized; nothing redrawn) into `AshenAbyss/Art/cr_*.tga`.
Each pack's page says it may be used in commercial and non-commercial projects and modified.

| Sprites | Source (itch.io) | Author |
| --- | --- | --- |
| `c_demon` | [Free Animated Isometric Demon](https://engvee.itch.io/free-animated-isometric-demon) | Engvee, with 3D artist Maksim Bugrimov |
| `c_hellbeast` | [Free Animated Isometric HellBeast](https://engvee.itch.io/free-animated-isometric-hellbeast) | Engvee |
| `c_zombie`, `c_ghoul` | [Animated Isometric Zombies](https://engvee.itch.io/animated-isometric-zombie) | Engvee, 3D by Panchenko Andrey |
| `c_icemummy` | [Free Animated Isometric Glacier Mummy](https://engvee.itch.io/free-animated-isometric-glacier-mummy) | Engvee |
| `c_firemummy` | [Free Animated Isometric Blazing Mummy](https://engvee.itch.io/free-animated-isometric-blazing-mummy) | Engvee |
| `c_icebeast` | [Free Animated Isometric Ice Beast](https://engvee.itch.io/animated-isometric-ice-beast) | Engvee |
| `c_medusa` | [Free Isometric Animated Medusa](https://engvee.itch.io/animated-isometric-medusa) | Engvee |
| `c_palespider` | [Free Animated Isometric Pale Spider](https://engvee.itch.io/animated-isometric-pale-spider) | Engvee |
| `c_spider2`, `c_spider3` | [Free Animated Isometric Spider](https://engvee.itch.io/animated-isometric-spider2), [another](https://engvee.itch.io/animated-isometric-spider3) | Engvee |
| `c_firespider` | [Animated Isometric Fiery Spider](https://engvee.itch.io/animated-isometric-yellow-spider) | Engvee |
| `c_redspider` | [Free Animated Isometric Spider (red skin)](https://engvee.itch.io/free-animated-isometric-spider) | Engvee |
| `c_beetle` | [Free Animated Isometric Angry Beetle](https://engvee.itch.io/free-animated-isometric-angry-beetle) | Engvee |
| `c_ichtian` | [Free Animated Isometric Ichtian](https://engvee.itch.io/animated-isometric-ichtian) | Engvee |
| `c_halberd` | [Free Isometric Halberd Warrior](https://engvee.itch.io/animated-isometric-halberd-warrior) | Engvee |
| `c_reptile` | [Free Animated Isometric Reptile](https://engvee.itch.io/animated-isometric-reptile) | Engvee |

## Rendered ground

`AshenAbyss/Art/fl_*.tga` are rendered with Blender by `tools/render_floors.py` and cut by `tools/build_floors.py`
from these [Poly Haven](https://polyhaven.com) textures (CC0, no attribution required; credited with thanks):
coast_sand_rocks_02, brown_mud_leaves_01, forrest_ground_01, snow_02, snow_field_aerial, rocks_ground_02, gray_rocks,
monastery_stone_floor, medieval_blocks_05, cobblestone_floor_04, forest_leaves_02, dry_ground_rocks, rock_boulder_dry,
grassy_cobblestone, lichen_rock, aerial_rocks_02.

## Rendered heroes and companions (3D models from Sketchfab)

`AshenAbyss/Art/ac_*.tga` are rendered with Blender by `tools/render_actors.py` (eight facings, quarter view)
and packed by `tools/build_actors.py`; the beasts' skill icons (`ui_icons4`) are cut by `tools/build_icons.py`
from the same models' outlines. Each model is used under
[CC-BY 4.0](https://creativecommons.org/licenses/by/4.0/) (the licence its author chose on Sketchfab), and is
reposed, re-lit and rendered; nothing is redrawn. Where a hero moves with another model's clips, the clip is
moved across skeletons (retargeted) by `tools/render_actors.py`.

| Used for | Model | Author |
| --- | --- | --- |
| Vanguard (`hero_vanguard`) | [Medieval Knight - rigged for UE4/5](https://sketchfab.com/3d-models/medieval-knight-rigged-for-ue45-1c7a83c0832a4ab28d9f1a46d282fcf9) | Andy Woodhead |
| Oathknight (`hero_oath`) | [Letholdus The Crusader](https://sketchfab.com/3d-models/letholdus-the-crusader-e318f536fd0249efae3b5e30c2a13159) | Wolf3D |
| Emberweaver (`hero_ember`) | [PBR Shadowkin Mage (Rigged)](https://sketchfab.com/3d-models/pbr-shadowkin-mage-rigged-7aab96637055455297d158584b1602cd) | Ferocious Industries |
| Gravecaller (`hero_grave`) | [cultist](https://sketchfab.com/3d-models/cultist-60f6f26ac2054b09a0b4757fbc771d18) (its gun left out) | DJMaesen |
| Stalker (`hero_stalker`) | [Deadly Assassin - Warrior Body Armor Weapons](https://sketchfab.com/3d-models/deadly-assassin-warrior-body-armor-weapons-62acff8d004948b7b99ac714c99954d7) | Half Brain Animations |
| Wildcaller (`hero_wild`) | [Viking - rigged for animation](https://sketchfab.com/3d-models/viking-rigged-for-animation-79321179bafb4d558f0cd6a4a014ba9a) | Andy Woodhead |
| Nightblade (`hero_night`) | [Stealthy_Ranger_Walking](https://sketchfab.com/3d-models/stealthy-ranger-walking-b5327e9137a04468a8d1ebce48383470) | Ali_Sha |
| Eagle (`pet_eagle`, `w_eagle`) | [Falcon](https://sketchfab.com/3d-models/falcon-ff6588d455f04291a033463925a449bf), with its own flight clips | Arvin-Gao |
| Boar (`pet_boar`, `w_boar`) | [Boar](https://sketchfab.com/3d-models/boar-30e7851e9ab14d51aff4bcd7d93836bb), with its own clips | anru97580 |
| Wolves (`pet_wolf`, `w_wolf`) | [Animated Wolf Scene](https://sketchfab.com/3d-models/animated-wolf-scene-5d55506494e5460eaadf04370e07cd5c), with its own clips | Roo |
| Bear (`pet_bear`, `w_bearpal`) | [Realistic Animated Bear 3D Model](https://sketchfab.com/3d-models/realistic-animated-bear-3d-model-bffc3c87d2d148ff8533e1cc8a11c9f1), with its own clips | WildMesh 3D |
| Tiger (`pet_tiger`, `w_tiger`) | [Tiger rebuilt](https://sketchfab.com/3d-models/tiger-rebuilt-6b5d14b2de984ffcb00ee00e404ad208), with its own clips | kenchoo |
| Gorilla (`pet_gorilla`, `w_gorilla`) | [Gorilla](https://sketchfab.com/3d-models/gorilla-ddaf72a5e07b4e65b08f1d268f81c8ac) | jimmyho905 |

Animation clips moved onto the heroes (and the gorilla):

| Clips | Model | Author |
| --- | --- | --- |
| Idles, runs, shield, great-weapon and twin-blade attacks, falls, flinches | [Solus The Knight](https://sketchfab.com/3d-models/solus-the-knight-566d1224b48e4765acad9593bd9637b8) | manoeldarochadeoliveira |
| Sword blows, jog, death, stagger | [Lucille](https://sketchfab.com/3d-models/lucille-vgdc-940ca0a626404fcd966a309c03ff2ad9) | MooKorea |
| Two-handed spell cast (a Mixamo motion, as uploaded) | [Standing 2H Cast Spell 01](https://sketchfab.com/3d-models/standing-2h-cast-spell-01-0daac04aa3f04efbbf435423b5e3d257) | ASZ Studio |
| Drawing and loosing a bow, run, idle, death | [Priestess](https://sketchfab.com/3d-models/priestess-a7556957754d428ea59f23f01c086e1f) | tranb95 |
| A blow of the staff | [Terror Engine - Old Wizard](https://sketchfab.com/3d-models/terror-engine-old-wizard-0561d94ddd46405aaea85043dbebbdaa) | Jazba |

These replace the earlier Flare-based hero sprites (`spr_hero_*`), which are no longer shipped.

## Rendered props and walls

`AshenAbyss/Art/obj_props_*.tga` hold the map's scenery and wall blocks, rendered with Blender by
`tools/render_props.py` and `tools/render_walls.py` and packed by `tools/build_props.py`.

From [Poly Haven](https://polyhaven.com) (CC0): models dead_tree_trunk, dead_tree_trunk_02, tree_stump_01,
tree_stump_02, root_cluster_01, boulder_01, namaqualand_boulder_02/03/04/05/06, rock_moss_set_01/02, rock_07,
rock_09, gothic_statue, horse_statue_01, marble_bust_01, stone_fire_pit, wooden_crate_01/02, wine_barrel_01,
barrel_03, wooden_barrels_01, treasure_chest, ceramic_pot, antique_ceramic_vase_01, wooden_bucket_02,
wicker_basket_01, Lantern_01, wooden_lantern_01, brass_candleholders, wooden_candlestick, wooden_picnic_table,
wooden_stool_01, GothicCabinet_01, wooden_axe, rusted_spade_01, fern_02, shrub_01/02/03/04, nettle_plant,
grass_medium_01, dry_branches_medium_01, bark_debris_01; wall textures rock_face_03, castle_wall_slates,
cliff_side, rock_face_04 (tops: rocks_ground_02, medieval_blocks_05, forrest_ground_01, snow_02).

From Sketchfab, under [CC-BY 4.0](https://creativecommons.org/licenses/by/4.0/):

| Used for | Model | Author |
| --- | --- | --- |
| Pines, leafy and bare trees, rock heaps (`pine*`, `leaf*`, `dead*`, `rocks*`) | [Coniferous Forest Assets Pack](https://sketchfab.com/3d-models/coniferous-forest-assets-pack-240ce9cf0ad3474f809a59f9446e63cd) | Dari |
| Old oaks (`oak*`) | [3 English Oak Set (Quercus Robur)](https://sketchfab.com/3d-models/3-english-oak-set-quercus-robur-updated-750fac732a8c453e9dd748f1396275fa) | Yag1z |
| Dead firs (`fir*`) | [4 Dead Firs Trees pack (high-Poly)](https://sketchfab.com/3d-models/4-dead-firs-trees-pack-high-poly-e844586b21d04da9a7bfded2e1b55a10) | Sereib |
| Grave angels (`angel*`) | [Scanned Angel Statue Collection](https://sketchfab.com/3d-models/scanned-angel-statue-collection-8ac9f760bc7e4931a491d56a57986199) | That's Cool Jack |
| Tombstone (`tomb`) | [Tombstone Familie Laurenz](https://sketchfab.com/3d-models/tombstone-familie-laurenz-805187f02f8e424cb11b4f7c3a63a1c3) | 3dhdscan |

## Title screen

`AshenAbyss/Art/title_bg.tga` and `title_logo.tga` are rendered with Blender by `tools/render_title.py` and
packed by `tools/build_title.py`; the game burns the effect flipbook `fx_flame` over the fires and the letters.

- The fortress gate at night: [Poly Haven](https://polyhaven.com) (CC0) models modular_fort_01, large_iron_gate,
  stone_fire_pit, mountainside, namaqualand_boulder_05 and textures forrest_ground_01, cobblestone_floor_04;
  dead trees, rocks, a grave angel and a tombstone from the Sketchfab packs listed under *Rendered props and walls*
  (Dari, Sereib, That's Cool Jack, 3dhdscan; CC-BY 4.0).
- The title letters: Nanum Myeongjo Bold (the addon's font, SIL OFL 1.1) cut from Poly Haven's rusty_metal_04 (CC0).
- The menu slabs (`ui_menu*`): Poly Haven's granite_tile in the iron moulding of the interface skin (CC0).
