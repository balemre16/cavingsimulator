/**
 * Shared constants, enums, and interface contract for DERİN KUYU (SRT Caving Game).
 * Loaded first on window.CaveSRT so every module shares exact IDs and dimensions.
 */
(function () {
  const CaveSRT = (window.CaveSRT = window.CaveSRT || {});

  CaveSRT.CONFIG = {
    VIEW_W: 384,
    VIEW_H: 216,
    TILE_SIZE: 16,
    MAP_COLS: 120,
    MAP_ROWS: 96,
    GRAVITY: 460,
    MAX_FALL_SPEED: 310,
    SAFE_FALL_SPEED: 225,
    WALK_SPEED: 62,
    CRAWL_SPEED: 34,
    JUMP_SPEED: -168,
    RAPPEL_SPEED: 58,
    RAPPEL_FAST_SPEED: 112,
    FROG_CLIMB_SPEED: 44,
    FROG_PUMP_BOOST: 34,
    TRAVERSE_SPEED: 48,
    BOAT_SPEED: 54,
    SWING_FORCE: 130,
    PLAYER_W: 10,
    PLAYER_H: 15,
    PLAYER_CRAWL_H: 8,
    METERS_PER_TILE: 2.5
  };

  // Tile type IDs used in CaveData.grid[row][col]
  CaveSRT.TILE = {
    EMPTY: 0,         // Open cavern air
    ROCK: 1,          // Solid limestone wall/floor
    FLOWSTONE: 2,     // Solid decorative calcite/amber flowstone
    RUB_ROCK: 3,      // Solid sharp limestone edge (causes rope abrasion if unguarded)
    WATER: 4,         // Underground pool / sump (passable shallow/wade or blocks bottom)
    WATERFALL: 5,     // Falling water curtain (non-solid, drains stamina/chills unless bypassed via deviation)
    STALACTITE: 6,    // Decorative ceiling speleothem (non-solid)
    STALAGMITE: 7,    // Decorative floor speleothem (non-solid)
    CRYSTAL: 8,       // Glowing mineral cluster (non-solid, soft cyan glow)
    BIVOUAC: 9,       // Underground camp tent/lantern (non-solid, recharges battery & stamina)
    ENTRANCE_LIGHT: 10 // Daylight shaft air at top entrance (non-solid)
  };

  // SRT Anchor / Rigging Node types
  CaveSRT.ANCHOR_TYPE = {
    Y_HANG: 'y_hang',         // Y-Belay pitch-head double anchor (start of a vertical rope)
    REBELAY: 'rebelay',       // Mid-pitch anchor dividing rope into two legs (5-step pass)
    DEVIATION: 'deviation',   // Directional sling pulling rope away from waterfall/rub point
    KNOT: 'knot',             // Mid-rope join / alpine butterfly knot (requires safe knot pass)
    BOTTOM_END: 'bottom_end', // End knot (figure-8 stopper) at bottom of a pitch
    TRAVERSE_BOLT: 'traverse_bolt', // Intermediate bolt/loop on a horizontal Takılgeç line
    TRAVERSE_END: 'traverse_end'    // Start/end bolt on a horizontal Takılgeç line
  };

  // Player locomotion & SRT state machine modes
  CaveSRT.STATE = {
    GROUND: 'GROUND',                 // Walking / standing / jumping on cave floor
    CRAWL: 'CRAWL',                   // Crawling through tight 1-tile squeeze passages
    RAPPEL_STOP: 'RAPPEL_STOP',       // Descending on SRT rope with Stop desandör
    ASCEND_FROG: 'ASCEND_FROG',       // Ascending on SRT rope with Cumar system (Croll + el cumarı)
    TRAVERSE: 'TRAVERSE',             // Moving horizontally on a Takılgeç with uzun + kısa göbek bağları
    BOAT: 'BOAT',                     // Paddling inflatable cave boat across long underground water
    MANEUVER: 'MANEUVER',             // Executing step-by-step SRT maneuver
    FALLING: 'FALLING'                // Unsecured airborne fall (checked for impact or safety catch)
  };

  // Headlamp beam presets
  CaveSRT.LAMP_MODE = {
    LOW: 'LOW',
    HIGH: 'HIGH',
    SPOT: 'SPOT',
    OFF: 'OFF'
  };

  // Turkish display labels for HUD & UI
  CaveSRT.LABELS = {
    STATE: {
      GROUND: 'Yürüyüş',
      CRAWL: 'Sürünme (Dar Geçit)',
      RAPPEL_STOP: 'SRT İniş (Desandör)',
      ASCEND_FROG: 'SRT Tırmanış (Cumar)',
      TRAVERSE: 'Takılgeç (Yatay Hat)',
      BOAT: 'Bot (Sulu Geçiş)',
      MANEUVER: 'SRT İstasyon Geçişi',
      FALLING: 'Serbest Düşüş!'
    },
    LAMP: {
      LOW: 'Düşük',
      HIGH: 'Yüksek',
      SPOT: 'Uzak Spot',
      OFF: 'Kapalı'
    },
    ANCHOR: {
      y_hang: 'Y-Belay (Kuyu Başı)',
      rebelay: 'Ara İstasyon (Rebelay)',
      deviation: 'Yönlendirici (Deviation)',
      knot: 'İp Düğümü (Kelebek Düğüm)',
      bottom_end: 'İp Sonu Düğümü',
      traverse_bolt: 'Takılgeç Ara Spiti (Loop)',
      traverse_end: 'Takılgeç Ucu'
    }
  };

  // Palette shared across pixel art & renderer
  CaveSRT.PALETTE = {
    bgDark: '#06080d',
    bgCaveFar: '#0d1320',
    bgCaveMid: '#151e30',
    rockBase: '#3a4254',
    rockDark: '#232836',
    rockLight: '#58637a',
    rockEdge: '#6e7b94',
    flowDark: '#5c4328',
    flowMid: '#8f693e',
    flowLight: '#cfa263',
    rubEdge: '#9e5454',
    waterDeep: '#10354a',
    waterTop: '#2a85a8',
    waterFoam: '#84e3f2',
    crystalDark: '#1c6d7a',
    crystalGlow: '#4de1d6',
    crystalHi: '#c4fff9',
    ropeMain: '#e8e2c5',
    ropeShadow: '#9e977b',
    ropeFray: '#d9534f',
    suitRed: '#d9483b',
    suitDark: '#8c2922',
    helmetYellow: '#f5c242',
    helmetShade: '#b8821d',
    harnessBlack: '#1c2029',
    gearCyan: '#4de1d6',
    gearOrange: '#f2873f'
  };
})();
