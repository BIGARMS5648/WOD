// Ashen Abyss (web): how each area looks in 3D: ground and wall materials (Poly Haven PBR sets,
// web/assets/tex), the light and the air. Keys are the zone looks named in Data.lua.

const T = (ground, wall, extra = {}) => ({ ground, wall, ...extra });

// Moods: ambient (sky and ground colours, strength), fog, the moon (outdoors), the lantern.
export const MOODS = {
  coast:  { sky: 0x3a4a5a, earth: 0x15120e, amb: 0.55, fog: 0x0b0f13, fogD: 0.028, moon: 0x7f98b8, moonI: 0.9, lantern: 0xffb46a },
  // (on snow the lantern is near white: an orange torchlight turned the drifts to a sand beach)
  // (the white ground throws the moonlight back up: a stone's shaded side was black on the drifts)
  snow:   { sky: 0x5a6a80, earth: 0x3a404c, amb: 0.6, fog: 0x10141a, fogD: 0.03, moon: 0x9ab4d8, moonI: 1.1, lantern: 0xf2e0cc },
  moss:   { sky: 0x3a5038, earth: 0x2a2c1e, amb: 0.5, fog: 0x0a0f08, fogD: 0.034, moon: 0x7fa070, moonI: 0.6, lantern: 0xffc07a },
  ash:    { sky: 0x5a3428, earth: 0x140c08, amb: 0.55, fog: 0x160a06, fogD: 0.032, moon: 0xc8906c, moonI: 0.7, lantern: 0xf6c08c },
  peak:   { sky: 0x404870, earth: 0x2c2e3e, amb: 0.5, fog: 0x0c0d16, fogD: 0.03, moon: 0x8a90d0, moonI: 0.8, lantern: 0xeedcd0 },
  cave:   { sky: 0x34343c, earth: 0x0d0b0a, amb: 0.5, fog: 0x060505, fogD: 0.045, moon: 0, moonI: 0, lantern: 0xffb060 },
  crypt:  { sky: 0x363844, earth: 0x0d0b0a, amb: 0.48, fog: 0x050506, fogD: 0.05, moon: 0, moonI: 0, lantern: 0xffb060 },
  town:   { sky: 0x6a7488, earth: 0x2a2218, amb: 1.25, fog: 0x0c0d10, fogD: 0.014, moon: 0xa8b8d0, moonI: 1.6, lantern: 0xffc080 },
};

// ground/wall: texture names; tint: multiplies them; mood: key of MOODS; kind: outdoor, cave or
// dungeon (how walls are built); kit: a dungeon's masonry (dungeonwalls.js; the sewer brick unless named);
// lantern: the colour of the hero's light, where it is not the mood's.
export const LOOKS = {
  // Act I: the Salt Coast
  town_coast: T('dirt', 'cliff_side', { ground2: 'coast_sand_rocks_02', mood: 'town', kind: 'outdoor', tint: [1, 1, 1] }),
  shore:      T('aerial_beach_01', 'cliff_side', { ground2: 'coast_sand_rocks_02', mood: 'coast', kind: 'outdoor', tint: [1, 0.97, 0.9] }),
  marsh:      T('brown_mud_leaves_01', 'mossy_rock', { ground2: 'forest_leaves_02', mood: 'coast', kind: 'outdoor', tint: [0.85, 0.95, 0.85] }),
  cliffs:     T('aerial_grass_rock', 'cliff_side', { ground2: 'rocks_ground_02', mood: 'coast', kind: 'outdoor', tint: [0.95, 1, 0.95] }),
  // (sea caves of dark wet rock: the coast's orange sandstone boulders read as a desert canyon)
  // (a sea cave: damp sand and stones, not the shore's grass and moss, which read as a lawn under
  // the rock)
  grotto:     T('aerial_beach_01', 'rock_face_03', { ground2: 'rocks_ground_02', mood: 'cave', kind: 'cave', tint: [0.72, 0.76, 0.78], rockTint: [0.56, 0.6, 0.64], rockSat: 0.3, lantern: 0xf2d6b8 }),
  tidepool:   T('rocks_ground_02', 'rock_face_03', { mood: 'cave', kind: 'cave', tint: [0.72, 0.9, 0.88], rockTint: [0.5, 0.58, 0.58], rockSat: 0.3, lantern: 0xe8dcc4 }),
  // (damp, sea-grey stone: by the orange torch the flooded cellars were a dry, golden vault)
  cellar:     T('medieval_blocks_05', 'stone_block_wall', { mood: 'crypt', kind: 'dungeon', tint: [0.6, 0.7, 0.7], lantern: 0xe8dcc6 }),
  // (the sea's cold slate under a pale lamp: by an orange torch the lighthouse's floor read as
  // terracotta tiles, a warm villa, not a drowned tower)
  lighthouse: T('slate_floor_02', 'castle_wall_slates', { mood: 'crypt', kind: 'dungeon', tint: [0.68, 0.82, 0.9], lantern: 0xe0dccf }),
  // Act II: the Rime Highlands
  // (snow laid a little grey: under the lantern pure white burned out)
  town_snow:  T('snow_02', 'rock_face_04', { ground2: 'dirt', mood: 'town', kind: 'outdoor', tint: [0.82, 0.84, 0.9], rockTint: [0.8, 0.84, 0.94], rockSat: 0.3 }),
  snow:       T('snow_02', 'rock_face_04', { ground2: 'snow_field_aerial', mood: 'snow', kind: 'outdoor', tint: [0.74, 0.77, 0.86], rockTint: [0.8, 0.84, 0.94], rockSat: 0.3 }),
  ice:        T('snow_field_aerial', 'rock_face_04', { ground2: 'snow_02', mood: 'snow', kind: 'outdoor', tint: [0.78, 0.85, 0.95], rockTint: [0.8, 0.84, 0.94], rockSat: 0.3 }),
  ridge:      T('snow_field_aerial', 'rock_face_04', { ground2: 'rocks_ground_02', mood: 'snow', kind: 'outdoor', tint: [0.85, 0.83, 0.82], rockTint: [0.8, 0.84, 0.94], rockSat: 0.3 }),
  crystal:    T('rocks_ground_02', 'rock_face_04', { mood: 'cave', kind: 'cave', tint: [0.7, 0.88, 1.1], rockTint: [0.66, 0.74, 0.9], rockSat: 0.25, lantern: 0xd0dcf4 }),
  // (a cold light in the ice caves: a warm lantern turns rime to sand)
  // (snow underground: a little darker than its white, as bright under the lantern as the other caves;
  // stones show through it here and there, or under the lantern the floor was one flat pale sheet)
  rimecave:   T('snow_02', 'rock_face_04', { ground2: 'rocks_ground_02', mood: 'cave', kind: 'cave', tint: [0.5, 0.57, 0.72], rockTint: [0.66, 0.74, 0.88], rockSat: 0.2, lantern: 0xc4d2ee, lanternK: 0.8 }),
  ossuary:    T('granite_tile', 'granite_wall', { mood: 'crypt', kind: 'dungeon', kit: 'dungeon_kit_keep', lantern: 0xd9e2ff, tint: [0.8, 0.9, 1.05] }),
  // (the slate is a rust-brown stone: tinted against its brown, or under the torches the frozen
  // keep's floor read as terracotta between blue walls)
  keep:       T('slate_floor_02', 'castle_wall_slates', { mood: 'crypt', kind: 'dungeon', kit: 'dungeon_kit_keep', lantern: 0xd9e2ff, tint: [0.6, 0.72, 0.95] }),
  // Act III: the Mycelium Deep
  town_moss:  T('forest_leaves_02', 'mossy_rock', { ground2: 'brown_mud_leaves_01', mood: 'town', kind: 'outdoor', tint: [0.85, 1, 0.8] }),
  fungal:     T('forest_leaves_02', 'mossy_rock', { ground2: 'forrest_ground_01', mood: 'moss', kind: 'outdoor', tint: [0.8, 1, 0.8] }),
  fen:        T('brown_mud_leaves_01', 'mossy_rock', { ground2: 'forest_leaves_02', mood: 'moss', kind: 'outdoor', tint: [0.8, 0.92, 0.7] }),
  // (stony, moss between the stones: the bare forest floor under the near-white lantern read as a
  // flat green felt)
  glow:       T('rocks_ground_02', 'mossy_rock', { ground2: 'forrest_ground_01', mood: 'cave', kind: 'cave', rockSet: 'cave_moss', lantern: 0xd2dcd0, tint: [0.56, 0.7, 0.64], rockTint: [0.72, 0.8, 0.76], rockSat: 0.45 }),
  // (burrows dug in dark earth, sprouts here and there: the forest floor under them was a lawn)
  burrow:     T('dirt', 'mossy_rock', { ground2: 'brown_mud_leaves_01', mood: 'cave', kind: 'cave', rockSet: 'cave_moss', lantern: 0xd6e2c0, tint: [0.82, 0.88, 0.7] }),
  // (the Deep's halls under the pale moss-light of its caves: an orange torch on the old brick
  // floor read as a bright clay oven, nothing of rot or root)
  root:       T('cobblestone_floor_04', 'stone_block_wall', { mood: 'crypt', kind: 'dungeon', tint: [0.56, 0.6, 0.48], lantern: 0xdcd4b0 }),
  catacomb:   T('granite_tile', 'stone_block_wall', { mood: 'crypt', kind: 'dungeon', tint: [0.75, 0.92, 0.75] }),
  // (raw red earth and stones at the heart, not the same felt of forest floor gone pink)
  heart:      T('rocks_ground_02', 'mossy_rock', { ground2: 'red_laterite_soil_stones', mood: 'cave', kind: 'cave', rockSet: 'cave_moss', lantern: 0xdcc6cc, tint: [0.74, 0.6, 0.62], rockTint: [0.7, 0.6, 0.62] }),
  // (the leaf litter alone, laid over a whole cavern, showed its repeat as broad stripes)
  garden:     T('forest_leaves_02', 'mossy_rock', { ground2: 'brown_mud_leaves_01', mood: 'cave', kind: 'cave', rockSet: 'cave_moss', lantern: 0xd6eabc, tint: [0.85, 1, 0.65] }),
  // Act IV: the Dead Sun
  town_ash:   T('burned_ground_01', 'rock_06', { ground2: 'dirt', mood: 'town', kind: 'outdoor', tint: [0.9, 0.75, 0.7] }),
  // (ash and grey stone under a red sky: the red laterite soil under it turned the plain to Mars)
  cinder:     T('burned_ground_01', 'rock_06', { ground2: 'rocks_ground_02', mood: 'ash', kind: 'outdoor', tint: [0.84, 0.72, 0.66] }),
  charred:    T('burned_ground_01', 'rock_06', { ground2: 'forrest_ground_01', mood: 'ash', kind: 'outdoor', tint: [0.7, 0.62, 0.6] }),
  // (the Dead Sun's halls each in a stone of their own: lit alike by the torches, four of them in
  // one sandy beige read as one place)
  // (black glassy stone with a cold sheen, not pale lilac: a light stone kit under a violet lantern
  // read as a wedding cake)
  obsidian:   T('volcanic_rock_tiles', 'granite_wall', { mood: 'crypt', kind: 'dungeon', kit: 'dungeon_kit_keep', tint: [0.22, 0.21, 0.26], lantern: 0xcac6d6, stoneTint: [0.42, 0.4, 0.46] }),
  // (an ash mine: soot-black rock and ash underfoot, the light the lava's; under a warm lantern
  // the sandstone boulders read as a desert canyon)
  ashpit:     T('burned_ground_01', 'rock_06', { ground2: 'rocky_trail', mood: 'cave', kind: 'cave', tint: [0.58, 0.54, 0.54], rockTint: [0.42, 0.37, 0.35], rockSat: 0.3, lantern: 0xe8ccb6 }),
  rift:       T('rocks_ground_02', 'rock_06', { mood: 'cave', kind: 'cave', tint: [0.62, 0.54, 0.86], rockTint: [0.56, 0.5, 0.72], rockSat: 0.2, lantern: 0xcab8ee }),
  sanctum:    T('granite_tile', 'castle_wall_slates', { mood: 'crypt', kind: 'dungeon', kit: 'dungeon_kit_keep', tint: [1, 0.82, 0.7] }),
  stair:      T('volcanic_rock_tiles', 'granite_wall', { mood: 'crypt', kind: 'dungeon', kit: 'dungeon_kit_keep', tint: [0.64, 0.46, 0.44], lantern: 0xf0b896 }),
  altar:      T('volcanic_rock_tiles', 'castle_wall_slates', { mood: 'crypt', kind: 'dungeon', kit: 'dungeon_kit_keep', tint: [0.78, 0.4, 0.36], lantern: 0xf2ae90 }),
  // Act V: the Starless Peak
  town_peak:  T('snow_02', 'granite_wall', { ground2: 'rocks_ground_02', mood: 'town', kind: 'outdoor', tint: [0.8, 0.82, 0.95], rockTint: [0.8, 0.84, 0.94], rockSat: 0.3 }),
  slope:      T('snow_field_aerial', 'rock_face_04', { ground2: 'snow_02', mood: 'peak', kind: 'outdoor', tint: [0.76, 0.79, 0.94], rockTint: [0.8, 0.84, 0.94], rockSat: 0.3 }),
  falls:      T('snow_02', 'rock_face_04', { ground2: 'snow_field_aerial', mood: 'peak', kind: 'outdoor', tint: [0.74, 0.81, 0.94], rockTint: [0.8, 0.84, 0.94], rockSat: 0.3 }),
  // (its drifts of snow burned white under the lantern, the brightest of the caves: toned as the rime cave)
  windscar:   T('rocks_ground_02', 'rock_face_04', { ground2: 'snow_02', mood: 'cave', kind: 'cave', tint: [0.52, 0.57, 0.74], rockTint: [0.74, 0.8, 0.94], rockSat: 0.22, lantern: 0xd4def4, lanternK: 0.8 }),
  observatory: T('slate_floor_02', 'granite_wall', { mood: 'crypt', kind: 'dungeon', kit: 'dungeon_kit_keep', lantern: 0xd8d2f2, tint: [0.62, 0.68, 1.0] }),
  voidsnow:   T('snow_field_aerial', 'rock_face_04', { ground2: 'snow_02', mood: 'peak', kind: 'outdoor', tint: [0.76, 0.7, 0.94], rockTint: [0.8, 0.84, 0.94], rockSat: 0.3 }),
  hollows:    T('rocks_ground_02', 'rock_06', { ground2: 'slate_floor_02', mood: 'cave', kind: 'cave', tint: [0.62, 0.62, 0.9], rockTint: [0.58, 0.58, 0.74], rockSat: 0.18, lantern: 0xc6c8ec }),
  lightless:  T('granite_tile', 'granite_wall', { mood: 'crypt', kind: 'dungeon', kit: 'dungeon_kit_keep', lantern: 0xd8d2f2, tint: [0.62, 0.62, 0.88] }),
  summit:     T('slate_floor_02', 'castle_wall_slates', { mood: 'crypt', kind: 'dungeon', kit: 'dungeon_kit_keep', lantern: 0xd8d2f2, tint: [0.72, 0.76, 1.0] }),
  // The hidden Field of Oblivion: pale, dead grass under a violet dark.
  oblivion:   T('forest_leaves_02', 'rock_06', { ground2: 'burned_ground_01', mood: 'peak', kind: 'outdoor', tint: [0.78, 0.74, 0.92] }),
};

// What fills the pits: water, swamp, ice, lava or the void (nothing: a drop into the dark).
const LIQUID = {
  water: ['town_coast', 'shore', 'marsh', 'cliffs', 'grotto', 'tidepool', 'cellar', 'lighthouse'],
  ice: ['town_snow', 'snow', 'ice', 'ridge', 'crystal', 'rimecave', 'ossuary', 'keep', 'slope', 'falls', 'windscar'],
  swamp: ['town_moss', 'fungal', 'fen', 'glow', 'burrow', 'root', 'catacomb', 'heart', 'garden'],
  lava: ['town_ash', 'cinder', 'charred', 'obsidian', 'ashpit', 'sanctum', 'stair', 'altar'],
  void: ['town_peak', 'voidsnow', 'hollows', 'observatory', 'lightless', 'summit', 'rift', 'oblivion'],
};
for (const kind in LIQUID) for (const k of LIQUID[kind]) LOOKS[k].liquid = kind;

// The road worn through open ground, by mood: a dirt track, a stony trail, an old paved way; in
// town the streets and the square are cobbled.
// (no paving in the ash plains: neat cobbles there read as a town square)
export const ROADS = { coast: 'dirt', snow: 'rocky_trail', moss: 'rocky_trail', ash: 'rocky_trail', peak: 'cobblestone_floor_08', town: 'cobblestone_floor_04' };
// How many times a road's texture repeats over the ground's (cobbles laid at their own size).
export const ROAD_SCALE = { cobblestone_floor_04: 1.0 };
// How bright each paving is laid (the pale town cobbles burned white under the lantern).
export const ROAD_TONE = { cobblestone_floor_04: 0.66, cobblestone_floor_08: 0.8 };

// Rock walls take a little of each look's tint.
// (rockTint: the boulders' own, where the ground's tint would leave them the wrong colour)
// (rockSat: how much of the boulders' own colour is kept before the tint, 0 to 1)
for (const k in LOOKS) {
  const L = LOOKS[k];
  L.key = k;
  const t = L.rockTint || L.tint || [1, 1, 1];
  L.wallTint = { r: t[0], g: t[1], b: t[2], isColor: true, sat: L.rockSat };
  // (on the snowfields the rocks wear the ground's snow on their tops)
  if ((L.mood === 'snow' || L.mood === 'peak' || /^town_(snow|peak)$/.test(k)) && L.kind === 'outdoor') {
    const g = L.tint || [1, 1, 1];
    L.wallTint.snow = [g[0] * 0.8, g[1] * 0.8, g[2] * 0.8];
  }
  // (outdoors the scattered rocks take it too, where the area's rocks are toned)
  L.rockOnlyTint = L.rockSat !== undefined ? { ...L.wallTint, rocksOnly: true } : null;
  // (on the snowfields the firs' needles, lit from above by the lantern on white ground, glowed
  // lime: darker and colder there, as evergreens read at night in the snow)
  if (L.mood === 'snow' || L.mood === 'peak') L.treeTint = '0.44,0.56,0.6';
  // (and the snowfields under the lantern stood a third brighter than every other area at night)
  if ((L.mood === 'snow' || L.mood === 'peak') && L.kind === 'outdoor' && L.lanternK === undefined) L.lanternK = 0.62;
  // (the two snow towns, lit by their own fires, a little less so)
  if (/^town_(snow|peak)$/.test(k) && L.lanternK === undefined) L.lanternK = 0.84;
}

export function lookFor(key, gen) {
  if (LOOKS[key]) return LOOKS[key];
  if (gen === 'cave') return LOOKS.grotto;
  if (gen === 'rooms') return LOOKS.cellar;
  return LOOKS.shore;
}
