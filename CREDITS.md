# Art credits

All art in `AshenAbyss/Art` was built from freely licensed packs published on
[OpenGameArt.org](https://opengameart.org) and from the open-source game [Flare](https://flarerpg.org). `tools/build_art.py` and `tools/build_tiles.py` crop, recompose, resize and
convert them to TGA; the game tints some of them at runtime. Nothing here was drawn for this
project.

| Used for | Pack | Author | License |
| --- | --- | --- | --- |
| Hero and cultist sprites (`spr_hero_*`, `spr_cultist`) | [Isometric Hero and Heroine](https://opengameart.org/content/isometric-hero-and-heroine) | Clint Bellanger | CC-BY 3.0 |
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
| Interface pieces (`ui_*`) | [RPG GUI construction kit v1.0](https://opengameart.org/content/rpg-gui-construction-kit-v10) | Lamoot | CC-BY 3.0 |
| Effect flipbooks (`fx_*`) | [RPG VFX pack](https://opengameart.org/content/rpg-vfx-pack) | System G6 (Qoma) | CC0 |
| Particles (`p_*`) | [Particle Pack](https://opengameart.org/content/particle-pack-80-sprites) | Kenney (kenney.nl) | CC0 |

License texts: [CC-BY 3.0](https://creativecommons.org/licenses/by/3.0/),
[CC-BY-SA 3.0](https://creativecommons.org/licenses/by-sa/3.0/),
[CC0](https://creativecommons.org/publicdomain/zero/1.0/).

The atlases derived from CC-BY-SA works (`spr_orc_archer`, `spr_orc_heavy`, `spr_spider`,
`spr_bear`, and every `ts_*` tile atlas) stay under CC-BY-SA 3.0.

`AshenAbyss/Tiles.lua` is generated from Flare's tileset definitions and Tiled automapping rules
(`tiled/*/rules` in the Flare repository, CC-BY-SA 3.0) and stays under that license as well.
`tests/fixtures/automap_*.lua` are excerpts of Flare's test maps used to check the rule interpreter.

Skill, item and potion icons are not shipped with the addon; they are the game client's own
icon files, referenced by name.
