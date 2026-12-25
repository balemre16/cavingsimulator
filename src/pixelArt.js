/**
 * DERİN KUYU — Procedural pixel-art atlas.
 * Crisp 16x16 tiles drawn with integer rects (limestone autotiling,
 * calcite bands, speleothems, glowing crystals, animated water /
 * waterfall, bivouac tent), the caver sprite in every SRT pose,
 * anchor hardware, and survey cairns. No external assets.
 * Attaches `window.CaveSRT.PixelArt`.
 */
(function () {
  var CaveSRT = (window.CaveSRT = window.CaveSRT || {});
  var TILE = CaveSRT.TILE;
  var STATE = CaveSRT.STATE;
  var AT = CaveSRT.ANCHOR_TYPE;
  var P = CaveSRT.PALETTE;
  var TS = 16;

  var _cache = null;

  function hash2(a, b) {
    var h = ((a * 73856093) ^ (b * 19349663)) >>> 0;
    h = (h ^ (h >>> 13)) >>> 0;
    return h;
  }
  function px(ctx, x, y, w, h, color) {
    ctx.fillStyle = color;
    ctx.fillRect(Math.round(x), Math.round(y), Math.round(w), Math.round(h));
  }
  function line(ctx, x1, y1, x2, y2, color, thick) {
    var dx = x2 - x1, dy = y2 - y1;
    var steps = Math.max(1, Math.ceil(Math.max(Math.abs(dx), Math.abs(dy))));
    var t = thick || 1;
    for (var i = 0; i <= steps; i++) {
      px(ctx, x1 + (dx * i) / steps - (t - 1) / 2, y1 + (dy * i) / steps - (t - 1) / 2, t, t, color);
    }
  }
  function tileAt(world, col, row) {
    var CD = CaveSRT.CaveData;
    if (CD && typeof CD.getTileAt === 'function') return CD.getTileAt(world, col, row);
    if (!world || !world.grid || row < 0 || row >= world.grid.length) return TILE.ROCK;
    var r = world.grid[row];
    if (!r || col < 0 || col >= r.length) return TILE.ROCK;
    return r[col];
  }
  function isSolid(id) {
    var CD = CaveSRT.CaveData;
    if (CD && typeof CD.isSolidTile === 'function') return CD.isSolidTile(id);
    return id === TILE.ROCK || id === TILE.FLOWSTONE || id === TILE.RUB_ROCK;
  }

  function makeCanvas(w, h) {
    if (typeof document === 'undefined' || !document.createElement) return null;
    var cv = document.createElement('canvas');
    cv.width = w; cv.height = h;
    return cv;
  }

  // Idempotent: builds & caches the procedural tileset canvases once.
  function init() {
    if (_cache) return _cache;
    var cache = { tiles: {} };
    function variant(name, painter) {
      var cv = makeCanvas(TS, TS);
      if (!cv) { cache.tiles[name] = null; return; }
      var c = cv.getContext('2d');
      painter(c, 0, 0, 7);
      cache.tiles[name] = cv;
    }
    variant('rock0', function (c, x, y, s) { paintRock(c, x, y, 3, 5, true, false, false, false); });
    variant('rock1', function (c, x, y, s) { paintRock(c, x, y, 11, 2, false, true, false, false); });
    variant('flowstone', function (c, x, y) { paintFlow(c, x, y, 1, 2, true, false, false, false); });
    variant('rub', function (c, x, y) { paintRub(c, x, y, 5, 9, true, false); });
    variant('water0', function (c, x, y) { paintWater(c, x, y, 0, 3); });
    variant('water1', function (c, x, y) { paintWater(c, x, y, 0.5, 8); });
    variant('waterfall0', function (c, x, y) { paintWaterfall(c, x, y, 0, 2); });
    variant('waterfall1', function (c, x, y) { paintWaterfall(c, x, y, 0.5, 6); });
    variant('crystal0', function (c, x, y) { paintCrystal(c, x, y, 0, 4); });
    variant('crystal1', function (c, x, y) { paintCrystal(c, x, y, 0.6, 9); });
    variant('stalactite', function (c, x, y) { paintStalactite(c, x, y, 2); });
    variant('stalagmite', function (c, x, y) { paintStalagmite(c, x, y, 5); });
    variant('bivouac', function (c, x, y) { paintBivouac(c, x, y, 0); });
    _cache = cache;
    return cache;
  }

  function paintRock(ctx, dx, dy, col, row, up, down, left, right) {
    px(ctx, dx, dy, 16, 16, P.rockBase);
    var h = hash2(col, row);
    // limestone speckles & calcite flecks (deterministic per tile)
    for (var i = 0; i < 7; i++) {
      var sx = dx + ((h >> (i * 3)) & 15);
      var sy = dy + ((h >> (i * 4 + 2)) & 15);
      px(ctx, sx, sy, 1, 1, (i % 3 === 0) ? P.rockLight : P.rockDark);
    }
    px(ctx, dx + (h & 15), dy + ((h >> 5) & 15), 2, 1, P.rockDark); // crack dash
    if (up) { // exposed top edge: bright rim + jagged teeth
      px(ctx, dx, dy, 16, 2, P.rockEdge);
      px(ctx, dx, dy + 2, 16, 1, P.rockLight);
      for (var t = 0; t < 4; t++) px(ctx, dx + ((h >> (t * 2 + 4)) & 15), dy + 3, 1, 1, P.rockEdge);
    }
    if (down) px(ctx, dx, dy + 13, 16, 3, P.rockDark); // underside shadow
    if (left) px(ctx, dx, dy, 2, 16, P.rockLight);
    if (right) px(ctx, dx + 14, dy, 2, 16, P.rockDark);
    px(ctx, dx, dy + 15, 16, 1, P.rockDark);
  }

  function paintFlow(ctx, dx, dy, col, row, up, down, left, right) {
    px(ctx, dx, dy, 16, 16, P.flowMid);
    px(ctx, dx, dy + 4, 16, 2, P.flowDark);   // calcite bands
    px(ctx, dx, dy + 10, 16, 2, P.flowDark);
    px(ctx, dx, dy + 1, 16, 1, P.flowLight);
    px(ctx, dx + ((hash2(col, row) >> 3) & 13), dy + 6, 2, 5, P.flowLight); // drip streak
    if (up) px(ctx, dx, dy, 16, 2, P.flowLight);
    if (down) px(ctx, dx, dy + 14, 16, 2, P.flowDark);
    if (left) px(ctx, dx, dy, 2, 16, P.flowLight);
    if (right) px(ctx, dx + 14, dy, 2, 16, P.flowDark);
  }

  function paintRub(ctx, dx, dy, col, row, exposed, up) {
    px(ctx, dx, dy, 16, 16, P.rockDark);
    var h = hash2(col * 3, row * 5);
    for (var i = 0; i < 6; i++) {
      px(ctx, dx + ((h >> (i * 3)) & 15), dy + ((h >> (i * 4 + 1)) & 15), 1, 1, '#7a3b3b');
    }
    if (exposed) { // red-tinted jagged teeth along the exposed edge
      for (var tx = 0; tx < 16; tx += 2) {
        var th = 1 + ((h >> (tx % 8)) & 1);
        if (up) { px(ctx, dx + tx, dy, 1, th + 1, P.rubEdge); px(ctx, dx + tx, dy, 1, 1, '#d9a0a0'); }
        else { px(ctx, dx + tx, dy + 13 - th, 1, th + 2, P.rubEdge); }
      }
    }
  }

  function paintWater(ctx, dx, dy, phase, col, row, world) {
    var aboveIsWater = false;
    if (world && typeof row === 'number') aboveIsWater = tileAt(world, col, row - 1) === TILE.WATER;
    var off = Math.round(Math.sin(phase * 6.28) * 2);
    if (aboveIsWater) {
      // deep underwater tile: rich subterranean blue-teal with caustic flecks
      px(ctx, dx, dy, 16, 16, '#0b2638');
      px(ctx, dx, dy + 3, 16, 3, '#164e6b');
      for (var d = 0; d < 3; d++) {
        var dcx = dx + ((d * 6 + off + (col & 3)) & 13);
        px(ctx, dcx, dy + 4 + d * 4, 3, 1, '#3aa6c4');
      }
      px(ctx, dx + ((hash2(col, row) >> 3) & 12), dy + 13, 3, 1, '#164e6b');
    } else {
      // water surface: turquoise meniscus, shimmer, mineral teal depth below
      ctx.globalAlpha = 0.92;
      px(ctx, dx, dy, 16, 5, '#164e6b');
      px(ctx, dx, dy + 5, 16, 5, '#164e6b');
      px(ctx, dx, dy + 10, 16, 6, '#0d2f45');
      ctx.globalAlpha = 1;
      px(ctx, dx, dy, 16, 1, '#7be0ef');                    // meniscus foam line
      px(ctx, dx, dy + 1, 16, 1, '#3aa6c4');
      px(ctx, dx + ((off + 2) & 12), dy, 4, 1, '#c9f6ff');  // moving crest highlight
      for (var i = 0; i < 3; i++) {
        var rx = dx + ((i * 6 + off + (col & 3)) & 13);
        px(ctx, rx, dy + 4 + i * 3, 3, 1, P.waterFoam);
      }
      px(ctx, dx + ((off + 5) & 13), dy + 7, 3, 1, '#7be0ef');
      px(ctx, dx + ((13 - off) & 13), dy + 11, 2, 1, '#3aa6c4');
    }
  }

  function paintWaterfall(ctx, dx, dy, phase, row) {
    ctx.fillStyle = P.waterTop;
    ctx.globalAlpha = 0.75;
    ctx.fillRect(dx, dy, 16, 16);
    ctx.globalAlpha = 1;
    var off = Math.floor(phase * 16) % 16;
    for (var s = 0; s < 3; s++) {
      var sx = dx + 2 + s * 6;
      for (var yy = 0; yy < 16; yy += 4) {
        px(ctx, sx, dy + ((yy + off + s * 2) & 15), 2, 2, P.waterFoam);
      }
    }
    if ((row & 3) === 0) px(ctx, dx + ((hash2(row, 7) >> 2) & 12), dy + 14, 4, 2, P.waterFoam);
  }

  function paintCrystal(ctx, dx, dy, phase, seed) {
    var glow = 0.55 + 0.45 * Math.sin(phase * 6.28 + seed);
    ctx.fillStyle = P.crystalGlow;
    ctx.globalAlpha = 0.16 + 0.16 * glow;
    ctx.fillRect(dx - 1, dy - 1, 18, 18);
    ctx.globalAlpha = 1;
    // three shards rising from the tile base
    var shards = [[2, 9, 3], [6, 4, 4], [11, 8, 3]];
    for (var i = 0; i < shards.length; i++) {
      var sx = dx + shards[i][0], sh = shards[i][1], wdt = shards[i][2];
      for (var r = 0; r < sh; r++) {
        var shrink = Math.floor(r / 3);
        var w = Math.max(1, wdt - shrink);
        px(ctx, sx + shrink, dy + 16 - sh + r, w, 1, i === 1 ? P.crystalGlow : P.crystalDark);
      }
      px(ctx, sx + 1, dy + 16 - sh, 1, 1, P.crystalHi);
    }
    var tw = Math.sin(Date.now() / 300 + seed) > 0.75;
    if (phase > 0.4 && tw) px(ctx, dx + 7, dy + 3, 2, 2, P.crystalHi);
  }

  function paintStalactite(ctx, dx, dy, seed) {
    for (var r = 0; r < 14; r++) {
      var w = Math.max(1, 9 - Math.floor(r * 0.62));
      var lx = dx + 8 - Math.ceil(w / 2);
      px(ctx, lx, dy + r, w, 1, r < 3 ? P.rockEdge : (r % 4 === 0 ? P.rockLight : P.rockBase));
      px(ctx, lx, dy + r, 1, 1, P.rockDark);
    }
    px(ctx, dx + 7, dy + 14, 2, 2, P.rockLight);
  }

  function paintStalagmite(ctx, dx, dy, seed) {
    for (var r = 0; r < 12; r++) {
      var w = Math.max(1, 2 + Math.floor(r * 0.55));
      var lx = dx + 8 - Math.ceil(w / 2);
      px(ctx, lx, dy + 15 - r, w, 1, r > 9 ? P.rockEdge : (r % 4 === 0 ? P.rockLight : P.rockBase));
    }
  }

  function paintBivouac(ctx, dx, dy, time) {
    // Simple crisp triangular gray tent (isosceles triangle) with a candle
    // right in the middle of the dark doorway. Rows dy+2 (peak) to dy+15.
    var tt = time || 0;
    var r, inset, wdt;
    for (r = 0; r <= 13; r++) {
      inset = 7 - Math.floor(r * 0.5);
      wdt = 16 - inset * 2;
      var rowY = dy + 2 + r;
      px(ctx, dx + inset, rowY, wdt, 1, '#6e7887');                       // main gray body
      var half = Math.floor(wdt / 2);
      px(ctx, dx + inset, rowY, half, 1, '#8d97a6');                      // sunlit left slope
      px(ctx, dx + inset + half, rowY, wdt - half, 1, '#505968');         // shaded right slope
    }
    px(ctx, dx + 7, dy + 2, 2, 1, '#b0b9c7');                              // 1px peak rim
    for (r = 0; r <= 13; r++) {                                            // crisp edge rims
      inset = 7 - Math.floor(r * 0.5);
      px(ctx, dx + inset, dy + 2 + r, 1, 1, '#b0b9c7');
      px(ctx, dx + 15 - inset, dy + 2 + r, 1, 1, '#b0b9c7');
    }
    px(ctx, dx + 1, dy + 15, 14, 1, '#505968');                            // tent base line
    // dark open triangular doorway centered at the bottom-middle (dx+5..10, dy+8..14)
    var doorW = [2, 2, 4, 4, 6, 6, 6];
    for (r = 0; r < 7; r++) {
      px(ctx, dx + 5 + (6 - doorW[r]) / 2, dy + 8 + r, doorW[r], 1, '#121620');
    }
    // soft warm candle glow around the doorway
    var flick = 0.7 + 0.3 * Math.sin(tt * 10) * Math.sin(tt * 3.7 + dx * 0.3);
    ctx.fillStyle = '#ff9e2c';
    ctx.globalAlpha = 0.10 + 0.14 * flick;
    ctx.fillRect(dx + 4, dy + 7, 8, 8);
    ctx.globalAlpha = 1;
    // candle right in the middle of the tent (dx+7..8)
    px(ctx, dx + 7, dy + 11, 2, 4, '#f5eedc');                             // creamy white wax body 2x4
    px(ctx, dx + 8, dy + 12, 1, 2, '#d8ceb8');                             // melted wax drip
    px(ctx, dx + 7, dy + 11, 1, 1, '#ffffff');                             // wax highlight
    px(ctx, dx + 7, dy + 10, 1, 1, '#121620');                             // tiny dark wick
    // flickering golden-orange flame, swaying 1px with Math.sin(time * 10)
    var sway = Math.round(Math.sin(tt * 10));
    var flameX = dx + 7 + sway;
    px(ctx, flameX, dy + 8, 2, 2, '#ff9e2c');                              // outer flame
    px(ctx, flameX, dy + 9, 1, 1, '#fff3a1');                              // bright inner core
    px(ctx, dx, dy + 15, 16, 1, P.rockDark);                               // ground line
  }

  function drawTile(ctx, world, col, row, dx, dy, time) {
    var t = tileAt(world, col, row);
    var timeSec = time || 0;
    var upSolid = isSolid(tileAt(world, col, row - 1));
    var downSolid = isSolid(tileAt(world, col, row + 1));
    var leftSolid = isSolid(tileAt(world, col - 1, row));
    var rightSolid = isSolid(tileAt(world, col + 1, row));
    switch (t) {
      case TILE.ROCK:
        paintRock(ctx, dx, dy, col, row, !upSolid, !downSolid, !leftSolid, !rightSolid);
        break;
      case TILE.FLOWSTONE:
        paintFlow(ctx, dx, dy, col, row, !upSolid, !downSolid, !leftSolid, !rightSolid);
        break;
      case TILE.RUB_ROCK:
        paintRub(ctx, dx, dy, col, row, !upSolid || !leftSolid, !upSolid);
        break;
      case TILE.WATER:
        paintWater(ctx, dx, dy, timeSec * 0.35 + col * 0.3, col, row, world);
        break;
      case TILE.WATERFALL:
        paintWaterfall(ctx, dx, dy, (timeSec * 0.9 + row * 0.25) % 1, row);
        break;
      case TILE.STALACTITE:
        paintStalactite(ctx, dx, dy, col);
        break;
      case TILE.STALAGMITE:
        paintStalagmite(ctx, dx, dy, col);
        break;
      case TILE.CRYSTAL:
        paintCrystal(ctx, dx, dy, (timeSec * 0.5 + col * 0.37 + row * 0.11) % 1, col + row * 3);
        break;
      case TILE.BIVOUAC:
        paintBivouac(ctx, dx, dy, timeSec);
        break;
      case TILE.ENTRANCE_LIGHT: {
        ctx.fillStyle = '#bfe3ff';
        ctx.globalAlpha = 0.10 + 0.04 * Math.sin(timeSec * 0.8 + col);
        ctx.fillRect(dx, dy, 16, 16);
        ctx.globalAlpha = 1;
        if ((hash2(col, row) & 7) === 0) px(ctx, dx + 4 + (hash2(row, col) & 7), dy + 8, 1, 2, '#dff2ff');
        break;
      }
      default: break; // EMPTY: renderer background shows through
    }
  }

  // ---- Caver sprite: local origin at feet-center, +x = facing ----
  function drawCaverBody(ctx, opts) {
    var st = opts.state;
    var t = opts.time || 0;
    var anim = opts.animTimer || 0;
    // tackle sack on the back
    px(ctx, -7, -13, 4, 8, P.gearOrange);
    px(ctx, -7, -13, 4, 2, '#b45a24');
    px(ctx, -6, -10, 2, 2, P.harnessBlack);
    // torso: red oversuit + dark SRT harness
    px(ctx, -3, -12, 6, 7, P.suitRed);
    px(ctx, -3, -12, 6, 1, P.suitDark);
    px(ctx, -3, -7, 6, 2, P.harnessBlack);          // waist belt
    px(ctx, -1, -12, 2, 4, P.harnessBlack);         // chest strap / Croll body
    if (st === STATE.ASCEND_FROG) px(ctx, 0, -10, 3, 3, P.gearCyan); // Croll
    // head: skin + yellow helmet + headlamp
    px(ctx, -2, -15, 5, 3, '#e8b48c');
    px(ctx, -3, -18, 7, 4, P.helmetYellow);
    px(ctx, -3, -15, 7, 1, P.helmetShade);          // brim
    px(ctx, 3, -17, 2, 2, '#fff3c4');               // lamp lens
    px(ctx, 2, -18, 3, 1, P.harnessBlack);          // lamp mount

    function arm(sx, sy, ex, ey, col) {
      line(ctx, sx, sy, ex, ey, col || P.suitRed, 2);
      px(ctx, ex, ey, 2, 2, '#e8b48c');             // hand
    }
    function leg(hipX, kneeX, kneeY, footX, footY) {
      line(ctx, hipX, -5, kneeX, kneeY, P.suitDark, 2);
      line(ctx, kneeX, kneeY, footX, footY, P.suitDark, 2);
      px(ctx, footX - 1, footY, 4, 2, '#1c2029');   // boot
    }

    if (st === STATE.GROUND) {
      if (!opts.onGround) { // jump / airborne pose
        leg(-2, -3, -2, -4, 0); leg(2, 4, -3, 3, -1);
        arm(-2, -11, -5, -15); arm(2, -11, 5, -14);
      } else if (Math.abs(opts.vx || 0) > 5) { // 4-frame walk cycle
        var f = Math.floor(anim * 7) % 4;
        var swing = [3, 0, -3, 0][f], lift = [0, 1, 0, 1][f];
        leg(-2, -2 + swing, -3, -2 + swing * 2, -lift);
        leg(2, 2 - swing, -3, 2 - swing * 2, -1 + lift);
        arm(-2, -11, -2 - swing, -6 + lift); arm(2, -11, 3 - swing, -6 - lift);
      } else { // idle breathing bob
        var bob = Math.sin(t * 2.2) > 0.6 ? 1 : 0;
        leg(-2, -2, -2, -3, 0); leg(2, 2, -2, 3, 0);
        arm(-2, -11, -4, -6 - bob); arm(2, -11, 4, -6);
      }
    } else if (st === STATE.RAPPEL_STOP) {
      // one hand on the Stop descender at the hip, feet braced forward
      leg(-2, 2, -3, 6, -1); leg(2, 3, -2, 6, 0);
      px(ctx, 2, -7, 3, 4, P.gearCyan);             // Stop descender
      arm(2, -11, 4, -7);
      arm(-2, -11, -1, -17);                        // guiding hand on rope above
      line(ctx, 0, -19, 2, -8, P.ropeMain, 1);
    } else if (st === STATE.ASCEND_FROG) {
      var ph = opts.frogCycle || 0;
      var reach = Math.sin(ph) > 0 ? 2 : 0;
      var knee = Math.round(Math.sin(ph) * 2);
      arm(2, -11, 5, -18 + reach);                  // Jumar reaching up / pulling
      px(ctx, 4, -19 + reach, 3, 3, P.gearCyan);    // hand ascender body
      arm(-2, -11, -3, -8);
      leg(-2, -3 - knee, -3, -2 - knee, -1);        // knees bend in footloop
      leg(2, 3 - knee, -3, 3 - knee, 0);
      line(ctx, -4, -2, 6, -4, P.ropeShadow, 1);    // footloop sling
      line(ctx, 1, -19 + reach, 1, -9, P.ropeMain, 1);
    } else if (st === STATE.MANEUVER) {
      // clipped in by cowstails, both hands working at the anchor
      leg(-2, -3, -2, -4, 0); leg(2, 3, -3, 5, -1);
      arm(2, -11, 7, -14); arm(-2, -11, 5, -12);
      px(ctx, 6, -15, 3, 3, P.gearCyan);            // gear at the station
      line(ctx, 0, -7, 7, -13, P.gearOrange, 2);    // cowstail (orange)
      line(ctx, 0, -6, 7, -11, P.gearCyan, 1);      // cowstail (cyan)
    } else if (st === STATE.TRAVERSE) {
      // suspended under the horizontal Takılgeç rope (y near -18): both
      // cowstails clipped from the waist belt up to the rope, hands up
      // along the rope, subtle leg swing while moving.
      var tSwing = Math.abs(opts.vx || 0) > 2 ? Math.round(Math.sin((opts.animTimer || 0) * 8) * 2) : 0;
      line(ctx, 0, -7, 2, -18, '#f2873f', 2);       // uzun göbek bağı (orange)
      line(ctx, 0, -6, -3, -18, '#4de1d6', 1);       // kısa göbek bağı (cyan)
      arm(2, -11, 6, -18);                           // hands reaching up along the rope
      arm(-2, -11, -4, -18);
      leg(-2, -3 + tSwing, -2, -4 + tSwing, 1);     // dangling legs, swing when moving
      leg(2, 3 - tSwing, -2, 4 - tSwing, 0);
    } else if (st === STATE.BOAT) {
      // seated in the inflatable boat: bent seated legs, both hands on a
      // double-ended paddle rowing smoothly with animTimer
      var bStroke = Math.sin((opts.animTimer || 0) * 6);
      var dip = Math.round(bStroke * 2);
      px(ctx, -3, -6, 6, 3, P.suitDark);              // seated hips/thighs
      leg(-2, 3, -3, 6, -2); leg(2, 4, -2, 7, -1);    // bent knees forward in boat
      arm(2, -11, 6, -8 + dip);                        // hands gripping the paddle shaft
      arm(-2, -11, 5, -5 - dip);
      line(ctx, 7, -9 + dip, -4, -3 - dip, '#9aa5b5', 2);   // paddle shaft
      px(ctx, 7, -10 + dip, 3, 3, '#4de1d6');         // front blade dipping into water
      px(ctx, -5, -4 - dip, 3, 3, '#4de1d6');         // rear blade
    } else if (st === STATE.FALLING) {
      var fl = Math.sin(t * 22) > 0 ? 2 : -1;
      arm(-2, -11, -6, -16 + fl); arm(2, -11, 6, -13 - fl);
      leg(-2, -4, -2, -5, 1); leg(2, 4, -2, 5, 0);
    } else { // unknown grounded selfie fallback: standing
      leg(-2, -2, -2, -3, 0); leg(2, 2, -2, 3, 0);
      arm(-2, -11, -4, -6); arm(2, -11, 4, -6);
    }
  }

  function drawCaverCrawl(ctx, opts) {
    var t = opts.time || 0;
    var anim = opts.animTimer || 0;
    var f = Math.floor(anim * 6) % 2;
    // horizontal torso along the floor, helmet leading
    px(ctx, -8, -8, 4, 6, P.gearOrange);            // sack trailing on back
    px(ctx, -5, -7, 8, 4, P.suitRed);
    px(ctx, -4, -7, 3, 4, P.harnessBlack);          // harness over hips
    // helmet + head at the front, low
    px(ctx, 3, -9, 4, 3, '#e8b48c');
    px(ctx, 2, -11, 6, 3, P.helmetYellow);
    px(ctx, 7, -10, 2, 2, '#fff3c4');
    // crawling limbs alternate
    var a1 = f ? 5 : 8, a2 = f ? 8 : 5;
    line(ctx, 2, -4, a1, 0, P.suitRed, 2); px(ctx, a1, 0, 2, 1, '#e8b48c');
    line(ctx, -3, -4, -5, 0, P.suitDark, 2);
    line(ctx, -4, -4, a2 - 10, 0, P.suitDark, 2); px(ctx, a2 - 11, 0, 3, 1, '#1c2029');
    if (Math.sin(t * 6) > 0.7) px(ctx, 8, -11, 1, 1, '#fff3c4');
  }

  function drawCaver(ctx, player, time) {
    if (!player) return;
    var cx = player.x + (player.w || 10) / 2;
    var feet = player.y + (player.h || 15);
    var facing = player.facing === -1 ? -1 : 1;
    var state = player.state || STATE.GROUND;
    ctx.save();
    ctx.translate(Math.round(cx), Math.round(feet));
    ctx.scale(facing, 1);
    if (state === STATE.CRAWL) {
      drawCaverCrawl(ctx,SpawnOpts(player, time, state));
    } else {
      drawCaverBody(ctx, SpawnOpts(player, time, state));
    }
    ctx.restore();
  }
  function SpawnOpts(player, time, state) {
    return {
      state: state, time: time || 0,
      animTimer: player.animTimer || 0,
      frogCycle: player.frogCycle || 0,
      vx: player.vx || 0, onGround: !!player.onGround
    };
  }

  function carabiner(ctx, x, y, color) {
    px(ctx, x - 2, y - 4, 5, 1, color);
    px(ctx, x - 2, y + 3, 5, 1, color);
    px(ctx, x - 2, y - 3, 1, 6, color);
    px(ctx, x + 2, y - 3, 1, 6, color);
    px(ctx, x + 2, y - 1, 1, 2, P.harnessBlack); // gate line
  }
  function bolt(ctx, x, y) {
    px(ctx, x - 2, y - 2, 5, 5, '#9aa5b5');
    px(ctx, x - 1, y - 1, 3, 3, '#d7dee8');
    px(ctx, x, y, 1, 1, P.harnessBlack);
  }

  function drawAnchor(ctx, anchor, isNearby, time) {
    if (!anchor) return;
    var x = Math.round(anchor.x), y = Math.round(anchor.y);
    var t = time || 0;
    var type = anchor.type;
    if (type === AT.Y_HANG) {
      bolt(ctx, x - 7, y - 5); bolt(ctx, x + 7, y - 5);      // twin expansion bolts
      line(ctx, x - 7, y - 3, x, y + 3, P.helmetYellow, 2); // V-webbing
      line(ctx, x + 7, y - 3, x, y + 3, P.suitRed, 2);
      px(ctx, x - 2, y + 2, 5, 5, '#c8d2de');               // maillon
      px(ctx, x - 1, y + 3, 3, 3, '#8b98a8');
      line(ctx, x, y + 7, x, y + 12, P.ropeMain, 2);
    } else if (type === AT.DEVIATION) {
      bolt(ctx, x - 8, y - 2);                              // wall bolt
      line(ctx, x - 6, y, x + 3, y + 4, P.gearOrange, 2);   // sling
      line(ctx, x - 6, y + 2, x + 3, y + 5, P.gearOrange, 2);
      carabiner(ctx, x + 5, y + 4, '#c8d2de');
      line(ctx, x + 5, y + 8, x + 5, y + 12, P.ropeMain, 2);
    } else if (type === AT.KNOT) {
      line(ctx, x, y - 12, x, y + 12, P.ropeMain, 3);       // rope through frame
      px(ctx, x - 4, y - 4, 9, 9, P.ropeMain);              // butterfly knot body
      px(ctx, x - 4, y - 1, 9, 2, P.ropeShadow);
      px(ctx, x - 2, y - 5, 5, 2, P.ropeShadow);
      px(ctx, x - 5, y + 1, 2, 4, P.ropeMain);              // side loop
      px(ctx, x + 4, y + 1, 2, 4, P.ropeMain);
    } else if (type === AT.BOTTOM_END) {
      line(ctx, x, y - 12, x, y - 2, P.ropeMain, 2);
      px(ctx, x - 3, y - 2, 7, 6, P.ropeMain);              // stopper knot ball
      px(ctx, x - 3, y, 7, 2, P.ropeShadow);
      px(ctx, x + 1, y + 4, 4, 2, P.ropeMain);              // short tail
    } else if (type === AT.REBELAY) { // bolt + carabiner + slack loop
      bolt(ctx, x, y - 7);
      line(ctx, x, y - 5, x, y - 1, '#c8d2de', 2);
      carabiner(ctx, x, y + 2, P.gearCyan);
      ctx.strokeStyle = P.ropeMain;                          // slack loop under the biner
      ctx.lineWidth = 2;
      ctx.beginPath();
      ctx.arc(x, y + 8, 5, 0.15 * Math.PI, 0.85 * Math.PI);
      ctx.stroke();
    } else if (type === AT.TRAVERSE_BOLT) { // Takılgeç loop transition bolt
      bolt(ctx, x, y - 2);
      line(ctx, x - 3, y + 1, x + 3, y + 1, '#4de1d6', 1); // cyan accent
      carabiner(ctx, x, y + 4, '#4de1d6');                  // steel biner, cyan accent
      ctx.strokeStyle = P.ropeMain;                        // small slack hanging loop
      ctx.lineWidth = 2;
      ctx.beginPath();
      ctx.arc(x, y + 9, 5, 0.15 * Math.PI, 0.85 * Math.PI);
      ctx.stroke();
    } else if (type === AT.TRAVERSE_END) { // Takılgeç end: bolt + figure-8 knot
      bolt(ctx, x, y - 2);
      px(ctx, x - 3, y + 1, 7, 5, P.ropeMain);              // figure-8 upper loop knot
      px(ctx, x - 3, y + 3, 7, 2, P.ropeShadow);
      px(ctx, x - 2, y + 6, 5, 4, P.ropeMain);              // figure-8 lower loop knot
      px(ctx, x - 2, y + 8, 5, 2, P.ropeShadow);
      line(ctx, x, y + 10, x + 3, y + 13, P.ropeMain, 1);   // short tail
    }
    if (isNearby) {
      var bob = Math.round(Math.sin(t * 4.2) * 2);
      var ax = x, ay = y - 16 + bob;
      ctx.fillStyle = '#f5b942';                            // bobbing pixel arrow
      ctx.beginPath();
      ctx.moveTo(ax - 4, ay); ctx.lineTo(ax + 4, ay); ctx.lineTo(ax, ay + 5);
      ctx.closePath(); ctx.fill();
      var pr = 8 + Math.round(Math.sin(t * 5.1) * 1.5);     // highlight ring
      ctx.strokeStyle = '#4de1d6';
      ctx.lineWidth = 1;
      ctx.beginPath();
      ctx.arc(x, y, Math.max(6, pr), 0, Math.PI * 2);
      ctx.stroke();
    }
  }

  function drawSurveyStation(ctx, station, time) {
    if (!station) return;
    var x = Math.round(station.x);
    var baseY = Math.round(station.y) + 6; // station.y sits just above the floor
    var t = time || 0;
    // survey cairn: stacked stones
    px(ctx, x - 6, baseY - 2, 13, 3, '#5b6678');
    px(ctx, x - 4, baseY - 5, 9, 3, '#6e7b94');
    px(ctx, x - 3, baseY - 8, 7, 3, '#58637a');
    px(ctx, x - 4, baseY - 2, 3, 1, '#232836');
    px(ctx, x + 2, baseY - 5, 2, 1, '#232836');
    // tripod pole + DistoX target plate
    px(ctx, x, baseY - 17, 1, 9, '#c8d2de');
    line(ctx, x, baseY - 14, x - 4, baseY - 8, '#9aa5b5', 1);
    line(ctx, x, baseY - 14, x + 4, baseY - 8, '#9aa5b5', 1);
    var scanned = !!station.scanned;
    var blinkOn = Math.sin(t * 4.4) > -0.2;
    var plateCol = scanned ? '#35e0b0' : (blinkOn ? '#ffb347' : '#8c5a1d');
    px(ctx, x - 4, baseY - 22, 9, 6, plateCol);
    px(ctx, x - 2, baseY - 20, 5, 2, scanned ? '#083b2e' : '#4a2c08');
    px(ctx, x - 1, baseY - 19, 2, 1, '#ffffff');
    if (scanned) {
      ctx.fillStyle = '#35e0b0';
      ctx.globalAlpha = 0.18;
      ctx.fillRect(x - 7, baseY - 25, 15, 12);
      ctx.globalAlpha = 1;
    } else if (blinkOn) {
      ctx.fillStyle = '#ffb347';
      ctx.globalAlpha = 0.20;
      ctx.fillRect(x - 6, baseY - 24, 13, 10);
      ctx.globalAlpha = 1;
    }
  }

  function drawBoat(ctx, boat, occupied, time) {
    if (!boat) return;
    var tt = time || 0;
    var bob = Math.round(Math.sin(tt * 2.6) * 0.8);
    var bx = Math.round(boat.x) - 13;                 // 26px wide, centered at boat.x
    var surfY = Math.round(typeof boat.surfaceY === 'number' ? boat.surfaceY : boat.y);
    var topY = surfY - 8 + bob;
    var facing = boat.facing === -1 ? -1 : 1;
    // animated white water ripples beneath the hull (drawn first, behind boat)
    var ripOff = Math.round(Math.sin(tt * 3.1) * 2);
    for (var i = 0; i < 4; i++) {
      px(ctx, bx + 1 + i * 6 + ripOff, surfY + 2 + bob + (i % 2), 4, 1, '#8ee6f5');
    }
    px(ctx, bx - 2 + ripOff, surfY + 3 + bob, 3, 1, '#8ee6f5');
    px(ctx, bx + 24 - ripOff, surfY + 3 + bob, 3, 1, '#8ee6f5');
    // inflatable pontoon hull: expedition yellow-orange tubes, gray interior
    px(ctx, bx + 2, topY, 22, 2, '#e8a838');           // upper tubes
    px(ctx, bx + 2, topY, 22, 1, '#ffd275');           // top tube specular highlight
    px(ctx, bx, topY + 2, 26, 3, '#e8a838');           // main pontoon tube
    px(ctx, bx, topY + 5, 26, 2, '#b8761d');           // shaded underside
    px(ctx, bx + 2, topY + 7, 22, 1, '#2a3140');       // dark rubber rub-strake
    px(ctx, bx + 5, topY + 2, 16, 3, '#424d61');       // interior floor
    px(ctx, bx + 5, topY + 2, 16, 1, '#5a6779');
    px(ctx, bx, topY + 2, 4, 5, '#b8761d');            // bow/stern shading
    px(ctx, bx + 22, topY + 2, 4, 5, '#b8761d');
    px(ctx, bx + 1, topY + 2, 2, 1, '#ffd275');
    px(ctx, bx + 23, topY + 2, 2, 1, '#ffd275');
    // segmentation seams on the inflatable tubes
    px(ctx, bx + 8, topY + 2, 1, 5, '#b8761d');
    px(ctx, bx + 13, topY + 2, 1, 5, '#b8761d');
    px(ctx, bx + 18, topY + 2, 1, 5, '#b8761d');
    if (occupied) {
      // double-ended paddle dipping into the water, animated stroke
      var stroke = Math.sin(tt * 4.2);
      var dipY = Math.round(stroke * 2);
      var handX = bx + 13 + facing * 2;
      var bladeX = handX + facing * 11;
      line(ctx, handX - facing * 6, topY - 3 - dipY, bladeX, surfY + 2 + bob - dipY, '#9aa5b5', 2);
      px(ctx, bladeX - 1, surfY + 1 + bob - dipY, 3, 3, '#4de1d6');  // blade in the water
      px(ctx, handX - facing * 7, topY - 4 - dipY, 3, 2, '#4de1d6'); // rear blade raised
      px(ctx, bladeX - 2, surfY + 3 + bob - dipY, 5, 1, '#8ee6f5');  // splash ripple at blade
    }
  }

  CaveSRT.PixelArt = {
    init: init,
    drawTile: drawTile,
    drawCaver: drawCaver,
    drawAnchor: drawAnchor,
    drawSurveyStation: drawSurveyStation,
    drawBoat: drawBoat,
    paintBivouac: paintBivouac,
    paintWater: paintWater,
    _cache: null
  };
  CaveSRT.PixelArt._cache = _cache;
})();
