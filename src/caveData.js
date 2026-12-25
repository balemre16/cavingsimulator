/**
 * DERİN KUYU — Karst cave world generation.
 * Builds the full 120x96 tile cave: entrance gallery + crawl squeeze,
 * 4 SRT pitches with rich anchor chains, surveys, bivouac camps, zones,
 * and ambient drip spawners. Everything is carved from solid rock, so
 * every floor, wall and ceiling in `grid` is exact & navigable.
 * Attaches `window.CaveSRT.CaveData`.
 */
(function () {
  var CaveSRT = (window.CaveSRT = window.CaveSRT || {});
  var TILE = CaveSRT.TILE;
  var AT = CaveSRT.ANCHOR_TYPE;
  var COLS = 120, ROWS = 96, TS = 16;

  function isSolidTile(tileId) {
    return tileId === TILE.ROCK || tileId === TILE.FLOWSTONE || tileId === TILE.RUB_ROCK;
  }

  function getTileAt(world, col, row) {
    if (!world || !world.grid) return TILE.ROCK;
    if (col < 0 || row < 0 || row >= ROWS || col >= COLS) return TILE.ROCK;
    var r = world.grid[row];
    if (!r || col < 0 || col >= r.length) return TILE.ROCK;
    return r[col];
  }

  function isSolidAtPixel(world, px, py) {
    var ts = (world && world.tileSize) || TS;
    return isSolidTile(getTileAt(world, Math.floor(px / ts), Math.floor(py / ts)));
  }

  function getZoneAt(world, px, py) {
    if (!world || !world.zones) return null;
    var ts = world.tileSize || TS;
    var col = Math.floor(px / ts), row = Math.floor(py / ts);
    for (var i = 0; i < world.zones.length; i++) {
      var z = world.zones[i];
      if (col >= z.minCol && col <= z.maxCol && row >= z.minRow && row <= z.maxRow) return z;
    }
    return world.zones[world.zones.length - 1] || null;
  }

  function revealAround(world, px, py, radiusTiles) {
    if (!world || !world.explored) return 0;
    var ts = world.tileSize || TS;
    var cx = Math.floor(px / ts), cy = Math.floor(py / ts);
    var r = Math.max(0, radiusTiles || 0), newly = 0;
    for (var row = Math.max(0, cy - r); row <= Math.min(ROWS - 1, cy + r); row++) {
      for (var col = Math.max(0, cx - r); col <= Math.min(COLS - 1, cx + r); col++) {
        var dx = col - cx, dy = row - cy;
        if (dx * dx + dy * dy <= r * r && !world.explored[row][col]) {
          world.explored[row][col] = 1; newly++;
        }
      }
    }
    return newly;
  }

  function getRopePointAt(rope, segIndex, t) {
    if (!rope || !rope.anchors || !rope.anchors.length) return { x: 0, y: 0 };
    var tt = t < 0 ? 0 : (t > 1 ? 1 : t);
    var s = segIndex;
    if (s < 0) s = 0;
    if (s > rope.anchors.length - 2) s = rope.anchors.length - 2;
    if (s < 0) { var only = rope.anchors[0]; return { x: only.x, y: only.y }; }
    var a = rope.anchors[s], b = rope.anchors[s + 1];
    return { x: a.x + (b.x - a.x) * tt, y: a.y + (b.y - a.y) * tt };
  }

  function getTraversePointAt(traverse, segIndex, t) {
    if (!traverse || !traverse.anchors || !traverse.anchors.length) return { x: 0, y: 0 };
    var tt = t < 0 ? 0 : (t > 1 ? 1 : t);
    var s = segIndex;
    if (s < 0) s = 0;
    if (s > traverse.anchors.length - 2) s = traverse.anchors.length - 2;
    if (s < 0) { var only = traverse.anchors[0]; return { x: only.x, y: only.y }; }
    var a = traverse.anchors[s], b = traverse.anchors[s + 1];
    return {
      x: a.x + (b.x - a.x) * tt,
      y: a.y + (b.y - a.y) * tt + Math.sin(tt * Math.PI) * 5
    };
  }

  function buildCave() {
    var grid = [], explored = [], r, c;
    for (r = 0; r < ROWS; r++) {
      grid.push(new Uint8Array(COLS).fill(TILE.ROCK));
      explored.push(new Uint8Array(COLS));
    }
    function set(col, row, t) { if (col >= 0 && col < COLS && row >= 0 && row < ROWS) grid[row][col] = t; }
    function R(c0, c1, r0, r1, t) {
      for (var row = r0; row <= r1; row++) for (var col = c0; col <= c1; col++) set(col, row, t);
    }
    var E = TILE.EMPTY;

    // ---- Zone 1: entrance chamber, daylight shaft, gallery, crawl squeeze
    R(2, 15, 4, 9, E);                       // entrance chamber (floor row 10)
    R(3, 6, 0, 9, TILE.ENTRANCE_LIGHT);     // daylight shaft above spawn
    R(2, 3, 9, 9, TILE.WATER);              // shallow drip pool by entrance
    R(15, 25, 6, 9, E);                     // entrance gallery (floor row 10)
    R(26, 30, 9, 9, E);                     // 1-tile crawl squeeze (ceiling row 8, floor row 10)
    R(31, 37, 6, 9, E);                     // post-squeeze room (survey #1)
    R(38, 39, 7, 10, E);                    // step down: floor row 11
    R(40, 41, 7, 11, E);                    // step down: floor row 12
    R(42, 43, 7, 12, E);                    // pitch-1 head platform: floor row 13

    // ---- Shaft 1 (Rope 1): 9-wide clear drop, floor row 33
    R(44, 52, 11, 32, E);
    R(44, 63, 30, 32, E);                   // bottom corridor (survey #2, camp #1)
    R(64, 65, 29, 31, E);                   // steps up: floor row 32
    R(66, 67, 28, 30, E);                   // floor row 31
    R(68, 69, 27, 29, E);                   // floor row 30
    R(70, 73, 26, 28, E);                   // pitch-2 head platform: floor row 29

    // ---- Shaft 2 (Rope 2): waterfall east wall, rub lip, alcove, floor row 54
    R(74, 83, 28, 53, E);                   // 10-wide shaft
    R(81, 83, 28, 49, TILE.WATERFALL);      // waterfall curtain (east side)
    R(81, 83, 53, 53, TILE.WATER);          // splash pool at shaft2 bottom
    R(82, 83, 44, 44, TILE.RUB_ROCK);       // sharp rub lip jutting from east wall
    set(83, 45, TILE.RUB_ROCK);
    R(68, 73, 40, 42, E);                   // waterfall balcony alcove (survey #3)
    R(73, 75, 40, 42, E);                   // wide-open alcove entrance above balcony floor (row 43)
    R(74, 75, 43, 43, TILE.ROCK);           // alcove ledge jutting into shaft
    R(74, 87, 51, 53, E);                   // bottom corridor (floor row 54)
    R(81, 83, 53, 53, TILE.WATER);          // splash pool (re-set after corridor carve)
    R(88, 89, 50, 52, E);                   // steps up: floor row 53
    R(90, 91, 49, 51, E);                   // floor row 52
    R(92, 98, 48, 50, E);                   // pitch-3 head platform: floor row 51

    // ---- Shaft 3 (Rope 3) + pendulum gallery (floor row 72)
    R(99, 110, 47, 71, E);                  // 12-wide shaft
    R(92, 118, 67, 71, E);                  // wide pendulum gallery
    R(119, 119, 67, 71, E);
    R(106, 109, 71, 71, TILE.FLOWSTONE);    // pendulum ledge (survey #4)
    set(111, 71, TILE.ROCK);                // fossil-gallery stair treads (1-tile rise each)
    set(112, 70, TILE.ROCK);
    set(113, 69, TILE.ROCK);
    set(114, 68, TILE.ROCK);
    set(115, 67, TILE.ROCK);
    R(110, 119, 63, 65, E);                 // fossil gallery (survey #5), floor row 66
    R(114, 116, 66, 66, E);                 // stair opening ONLY cols 114-116 row 66; cols 117-119 stay SOLID ROCK so survey_5 (1896,1050) has floor 6px below
    R(117, 119, 66, 66, TILE.ROCK);

    // ---- Zone 2 underground river (Yeraltı Deresi): long boat crossing, bed row 35
    R(51, 59, 33, 34, TILE.WATER);          // 9-wide river, surface y=528; west shore cols 44-50 row 33 / east shore cols 60-63 row 33 stay solid

    // ---- Shaft 4 (Rope 4) + Kristal Salon & Buyuk Sifon (floor row 90)
    R(85, 92, 68, 71, E);                   // wide Shaft 4 pitch head opening into Pendulum Gallery (no 1-tile pinch); floor col 93-96 row 72 stays solid
    R(85, 92, 72, 89, E);                   // shaft4 opening at gallery west end
    R(72, 118, 84, 89, E);                  // Kristal Salon air
    R(97, 109, 90, 91, TILE.WATER);         // Büyük Sifon Gölü: 13-wide deep lake, surface y=1440, bed row 92; shores cols 72-96 / 110-118 row 90 stay solid
    R(74, 75, 87, 89, TILE.FLOWSTONE);      // flowstone columns
    R(112, 113, 88, 89, TILE.FLOWSTONE);

    // ---- Camps (BIVOUAC tile sits on a flat floor tile)
    set(62, 32, TILE.BIVOUAC);
    set(117, 71, TILE.BIVOUAC);

    // ---- Decor: crystals, stalactites (under solid ceiling), stalagmites
    var crystals = [[76,89],[95,89],[116,89],[117,89],[118,88],[93,71],[96,71],[50,32],[85,53]];
    crystals.forEach(function (p) { set(p[0], p[1], TILE.CRYSTAL); });
    var stalactites = [[8,4],[12,4],[20,6],[48,11],[51,11],[55,30],[60,30],[70,40],[101,47],[108,47],[95,67],[112,63],[76,84],[98,84],[104,84],[114,84]];
    stalactites.forEach(function (p) { set(p[0], p[1], TILE.STALACTITE); });
    var stalagmites = [[13,9],[36,9],[86,53],[94,71],[80,89],[110,89]]; // none in river cols 51-59 rows 32-34 nor lake cols 97-109 rows 89-91
    stalagmites.forEach(function (p) { set(p[0], p[1], TILE.STALAGMITE); });

    // ---- SRT ropes & anchors (strictly increasing y per rope) ----
    function anchor(id, type, x, y, label, rubHazard, deviationPullX, engaged) {
      return {
        id: id, type: type, x: x, y: y, label: label,
        rubHazard: !!rubHazard, deviationPullX: deviationPullX || 0,
        engaged: !!engaged
      };
    }
    var ropes = [
      {
        id: 'rope_1', name: 'Giriş Kuyusu İpi', rigged: true, integrity: 100, maxIntegrity: 100,
        anchors: [
          anchor('r1_yhang', AT.Y_HANG, 712, 192, 'Y-Belay (Kuyu Başı)', false, 0, true),
          anchor('r1_rebelay', AT.REBELAY, 808, 360, 'Ara İstasyon (Rebelay)', false, 0, false),
          anchor('r1_bottom', AT.BOTTOM_END, 760, 512, 'İp Sonu Düğümü', false, 0, false)
        ]
      },
      {
        id: 'rope_2', name: 'Sürtünme Bacası İpi', rigged: false, integrity: 100, maxIntegrity: 100,
        anchors: [
          anchor('r2_yhang', AT.Y_HANG, 1192, 452, 'Y-Belay (Kuyu Başı)', false, 0, false),
          anchor('r2_deviation', AT.DEVIATION, 1216, 576, 'Yönlendirici (Şelaleden Uzak)', false, -28, false),
          anchor('r2_rebelay', AT.REBELAY, 1248, 720, 'Ara İstasyon (Sürtünme Kenarı)', true, 0, false),
          anchor('r2_bottom', AT.BOTTOM_END, 1240, 848, 'İp Sonu Düğümü', false, 0, false)
        ]
      },
      {
        id: 'rope_3', name: 'Düğüm Kuyusu İpi', rigged: true, integrity: 100, maxIntegrity: 100,
        anchors: [
          anchor('r3_yhang', AT.Y_HANG, 1592, 796, 'Y-Belay (Kuyu Başı)', false, 0, true),
          anchor('r3_knot', AT.KNOT, 1648, 896, 'İp Düğümü (Kelebek Düğüm)', false, 0, false),
          anchor('r3_rebelay', AT.REBELAY, 1672, 1008, 'Ara İstasyon (Rebelay)', false, 0, false),
          anchor('r3_bottom', AT.BOTTOM_END, 1648, 1136, 'İp Sonu Düğümü', false, 0, false)
        ]
      },
      {
        id: 'rope_4', name: 'Kristal Şaft İpi', rigged: false, integrity: 100, maxIntegrity: 100,
        anchors: [
          anchor('r4_yhang', AT.Y_HANG, 1480, 1136, 'Y-Belay (Kuyu Başı)', false, 0, false),
          anchor('r4_deviation', AT.DEVIATION, 1452, 1248, 'Yönlendirici (Kristal Şaft)', false, -28, false),
          anchor('r4_bottom', AT.BOTTOM_END, 1432, 1424, 'İp Sonu Düğümü', false, 0, false)
        ]
      }
    ];

    // ---- Horizontal Takılgeç traverses (strictly increasing x, loop-bolt midpoints) ----
    var traverses = [
      {
        id: 'traverse_1', name: 'Şelale Balkonu Takılgeçi', rigged: true,
        anchors: [
          anchor('t1_a0', AT.TRAVERSE_END, 1148, 664, 'Takılgeç Ucu (Şelale Balkonu)', false, 0, true),
          anchor('t1_a1', AT.TRAVERSE_BOLT, 1192, 660, 'Takılgeç Ara Spiti (Loop)', false, 0, false),
          anchor('t1_a2', AT.TRAVERSE_END, 1234, 656, 'Takılgeç Ucu (Sürtünme Bacası)', false, 0, false)
        ]
      },
      {
        id: 'traverse_2', name: 'Fosil Galerisi Takılgeçi', rigged: true,
        anchors: [
          anchor('t2_a0', AT.TRAVERSE_END, 1788, 1024, 'Takılgeç Ucu (Galeri Girişi)', false, 0, true),
          anchor('t2_a1', AT.TRAVERSE_BOLT, 1836, 1024, 'Takılgeç Ara Spiti (Loop)', false, 0, false),
          anchor('t2_a2', AT.TRAVERSE_END, 1880, 1024, 'Takılgeç Ucu (Fosil Galerisi)', false, 0, false)
        ]
      },
      {
        id: 'traverse_3', name: 'Sarkaç Galerisi Takılgeçi', rigged: true,
        anchors: [
          anchor('t3_a0', AT.TRAVERSE_END, 1654, 1102, 'Takılgeç Ucu (Düğüm Kuyusu)', false, 0, true),
          anchor('t3_a1', AT.TRAVERSE_BOLT, 1694, 1102, 'Takılgeç Ara Spiti (Loop)', false, 0, false),
          anchor('t3_a2', AT.TRAVERSE_END, 1736, 1106, 'Takılgeç Ucu (Sarkaç Oyuğu)', false, 0, false)
        ]
      }
    ];

    // ---- Survey stations: open air just above a solid, walkable floor ----
    var surveys = [
      { id: 'survey_1', name: 'Ölçüm #1 — Giriş Dar Geçidi', x: 536, y: 154, zoneName: 'Giriş Galerisi', description: 'Dar geçidin hemen sonrası: giriş galerisinin ilk ölçüm noktası.', scanned: false },
      { id: 'survey_2', name: 'Ölçüm #2 — İlk Kuyu Tabanı', x: 760, y: 522, zoneName: 'İlk Kuyu (25m)', description: 'Giriş Kuyusu tabanı; kristal parıltısı ve kamp alanı yakınında.', scanned: false },
      { id: 'survey_3', name: 'Ölçüm #3 — Şelale Balkonu', x: 1112, y: 682, zoneName: 'Sürtünme Bacası', description: 'Şelale balkonu oyuğu: sarkaçla ulaşılan yan cep.', scanned: false },
      { id: 'survey_4', name: 'Ölçüm #4 — Sarkaç Oyuğu', x: 1736, y: 1130, zoneName: 'Düğüm Kuyusu ve Sarkaç Galerisi', description: 'Sarkaç galerisindeki gizli raf: ip ucundan sallanarak ulaşılır.', scanned: false },
      { id: 'survey_5', name: 'Ölçüm #5 — Fosil Galerisi', x: 1896, y: 1050, zoneName: 'Düğüm Kuyusu ve Sarkaç Galerisi', description: 'Bivak üstündeki fosilli yan galeri.', scanned: false },
      { id: 'survey_6', name: 'Ölçüm #6 — Büyük Sifon (Derin Nokta)', x: 1784, y: 1434, zoneName: 'Kristal Salon ve Büyük Sifon', description: 'Kristal Salon tabanı: büyük sifonun yanındaki en derin ölçüm.', scanned: false }
    ];

    var camps = [
      { id: 'camp_1', name: 'Kamp 1 — İlk Kuyu Kampı (Gri Çadır)', x: 1000, y: 520 },
      { id: 'camp_2', name: 'Kamp 2 — Sarkaç Kampı (Gri Çadır)', x: 1880, y: 1144 }
    ];

    var boats = [
      { id: 'boat_1', name: 'Şişme Mağara Botu (Yeraltı Deresi)', x: 832, y: 528, minX: 824, maxX: 952, surfaceY: 528, facing: 1, spawnX: 832, spawnY: 528 },
      { id: 'boat_2', name: 'Şişme Mağara Botu (Büyük Sifon)', x: 1568, y: 1440, minX: 1560, maxX: 1744, surfaceY: 1440, facing: 1, spawnX: 1568, spawnY: 1440 }
    ];

    var zones = [
      { id: 'zone_1', name: 'Giriş Galerisi', minCol: 0, maxCol: 119, minRow: 0, maxRow: 15, ambientColor: '#2a4a6b', description: 'Gün ışığı kuyusu, giriş salonu ve ilk dar geçit (sürünme).' },
      { id: 'zone_2', name: 'İlk Kuyu (25m)', minCol: 0, maxCol: 119, minRow: 16, maxRow: 39, ambientColor: '#1d2f4a', description: 'Önceden kurulmuş Y-Belay ve yarı yolda rebelay ile ilk dikey şaft.' },
      { id: 'zone_3', name: 'Sürtünme Bacası', minCol: 0, maxCol: 119, minRow: 40, maxRow: 59, ambientColor: '#14333d', description: 'Kurulmayı bekleyen Y-Belay, şelale deviationı ve sürtünme kenarı.' },
      { id: 'zone_4', name: 'Düğüm Kuyusu ve Sarkaç Galerisi', minCol: 0, maxCol: 119, minRow: 60, maxRow: 79, ambientColor: '#33254a', description: 'Kelebek düğümlü geniş şaft, sarkaç galerisi, fosil galerisi ve bivak.' },
      { id: 'zone_5', name: 'Kristal Salon ve Büyük Sifon', minCol: 0, maxCol: 119, minRow: 80, maxRow: 95, ambientColor: '#0f3d44', description: 'Parlayan kristaller, sarkıt sütunlar ve yeraltı sifon havuzu.' }
    ];

    // ---- Ambient drip spawners: seeded pick of ceiling-drip tiles (~45) ----
    function mulberry32(seed) {
      return function () {
        seed |= 0; seed = (seed + 0x6D2B79F5) | 0;
        var t = Math.imul(seed ^ (seed >>> 15), 1 | seed);
        t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
        return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
      };
    }
    var rand = mulberry32(20261225);
    var candidates = [];
    for (var rr = 1; rr < ROWS - 1; rr++) {
      for (var cc = 1; cc < COLS - 1; cc++) {
        var tHere = grid[rr][cc];
        if ((tHere === E || tHere === TILE.STALACTITE) &&
            isSolidTile(grid[rr - 1][cc]) && !isSolidTile(grid[rr + 1][cc])) {
          candidates.push({ x: cc * TS + 8, y: (rr + 1) * TS });
        }
      }
    }
    for (var i = candidates.length - 1; i > 0; i--) {
      var j = Math.floor(rand() * (i + 1));
      var tmp = candidates[i]; candidates[i] = candidates[j]; candidates[j] = tmp;
    }
    var ambientDrops = [];
    for (var k = 0; k < candidates.length && ambientDrops.length < 45; k++) {
      var cand = candidates[k], ok = true;
      for (var m = 0; m < ambientDrops.length; m++) {
        var ddx = ambientDrops[m].x - cand.x, ddy = ambientDrops[m].y - cand.y;
        if (ddx * ddx + ddy * ddy < 48 * 48) { ok = false; break; }
      }
      if (ok) {
        ambientDrops.push({
          x: cand.x, y: cand.y,
          phase: (ambientDrops.length * 0.37) % 1,
          speed: 18 + rand() * 14
        });
      }
    }

    return {
      cols: COLS, rows: ROWS, tileSize: TS,
      grid: grid, explored: explored,
      spawn: { x: 69, y: 145 },
      zones: zones, ropes: ropes, traverses: traverses, surveys: surveys, camps: camps, boats: boats,
      ambientDrops: ambientDrops
    };
  }

  function isDeepWaterAtPixel(world, px, py) {
    var ts = (world && world.tileSize) || TS;
    var col = Math.floor(px / ts), row = Math.floor(py / ts);
    if (getTileAt(world, col, row) !== TILE.WATER) return false;
    if (getTileAt(world, col, row + 1) === TILE.WATER) return true;
    var span = 1, c = col - 1;
    while (getTileAt(world, c, row) === TILE.WATER) { span++; c--; }
    c = col + 1;
    while (getTileAt(world, c, row) === TILE.WATER) { span++; c++; }
    return span >= 6;
  }

  CaveSRT.CaveData = {
    buildCave: buildCave,
    isSolidTile: isSolidTile,
    getTileAt: getTileAt,
    isSolidAtPixel: isSolidAtPixel,
    getZoneAt: getZoneAt,
    revealAround: revealAround,
    getRopePointAt: getRopePointAt,
    getTraversePointAt: getTraversePointAt,
    isDeepWaterAtPixel: isDeepWaterAtPixel
  };
})();


