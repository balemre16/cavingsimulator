/**
 * Core SRT physics: ground/crawl movement, Stop rappel, Cumar ascent,
 * pendulum swing, and step-by-step SRT maneuvers (rebelay/deviation/knot/Y-Belay).
 * Player x/y is the top-left of the AABB; getPlayerWorldPos returns its center.
 */
(function () {
  var CaveSRT = (window.CaveSRT = window.CaveSRT || {});
  var CONFIG = CaveSRT.CONFIG;
  var TILE = CaveSRT.TILE;
  var STATE = CaveSRT.STATE;
  var LAMP_MODE = CaveSRT.LAMP_MODE;
  var ANCHOR_TYPE = CaveSRT.ANCHOR_TYPE;

  var EPS = 0.01;
  var PENDULUM_LEN = 12; // gear point -> harness center distance

  function clamp(v, lo, hi) { return v < lo ? lo : (v > hi ? hi : v); }
  function dist(x1, y1, x2, y2) { var dx = x2 - x1, dy = y2 - y1; return Math.sqrt(dx * dx + dy * dy); }

  function sfx(name, arg) {
    try {
      var A = CaveSRT.Audio;
      if (A && typeof A[name] === 'function') A[name](arg);
    } catch (e) { /* audio must never break physics */ }
  }

  function toast(player, text, level) {
    if (!player.events) player.events = [];
    player.events.push({ type: 'toast', text: text, level: level || 'info' });
  }

  // ---- world / tile helpers (prefer CaveData, fall back to raw grid) ----

  function tileSize(world) { return (world && world.tileSize) || CONFIG.TILE_SIZE || 16; }

  function getTile(world, col, row) {
    if (!world || !world.grid) return TILE.ROCK;
    if (col < 0 || row < 0 || row >= world.grid.length) return TILE.ROCK;
    var r = world.grid[row];
    if (!r || col < 0 || col >= r.length) return TILE.ROCK;
    return r[col];
  }

  function isSolidTileId(id) {
    var CD = CaveSRT.CaveData;
    if (CD && typeof CD.isSolidTile === 'function') {
      try { return !!CD.isSolidTile(id); } catch (e) { /* fall through */ }
    }
    return id === TILE.ROCK || id === TILE.FLOWSTONE || id === TILE.RUB_ROCK;
  }

  function tileAtPixel(world, px, py) {
    var ts = tileSize(world);
    return getTile(world, Math.floor(px / ts), Math.floor(py / ts));
  }

  function isSolidAtPixel(world, px, py) {
    var CD = CaveSRT.CaveData;
    if (CD && typeof CD.isSolidAtPixel === 'function') {
      try { return !!CD.isSolidAtPixel(world, px, py); } catch (e) { /* fall through */ }
    }
    return isSolidTileId(tileAtPixel(world, px, py));
  }

  function rectCollides(world, x, y, w, h) {
    var ts = tileSize(world);
    var c0 = Math.floor(x / ts), c1 = Math.floor((x + w - EPS) / ts);
    var r0 = Math.floor(y / ts), r1 = Math.floor((y + h - EPS) / ts);
    for (var r = r0; r <= r1; r++) {
      for (var c = c0; c <= c1; c++) {
        if (isSolidTileId(getTile(world, c, r))) return true;
      }
    }
    return false;
  }

  function rectOverlapsTile(world, x, y, w, h, tileId) {
    var ts = tileSize(world);
    var c0 = Math.floor(x / ts), c1 = Math.floor((x + w - EPS) / ts);
    var r0 = Math.floor(y / ts), r1 = Math.floor((y + h - EPS) / ts);
    for (var r = r0; r <= r1; r++) {
      for (var c = c0; c <= c1; c++) {
        if (getTile(world, c, r) === tileId) return true;
      }
    }
    return false;
  }

  function playerCenter(player) {
    return { x: player.x + player.w / 2, y: player.y + player.h / 2 };
  }

  // ---- rope helpers ----

  function findRope(world, ropeId) {
    if (!world || !world.ropes || ropeId == null) return null;
    for (var i = 0; i < world.ropes.length; i++) {
      if (world.ropes[i].id === ropeId) return world.ropes[i];
    }
    return null;
  }

  function ropePoint(rope, segIndex, t) {
    var CD = CaveSRT.CaveData;
    if (CD && typeof CD.getRopePointAt === 'function' && rope) {
      try {
        var p = CD.getRopePointAt(rope, segIndex, t);
        if (p && typeof p.x === 'number' && typeof p.y === 'number') return { x: p.x, y: p.y };
      } catch (e) { /* fall through to lerp */ }
    }
    var a = rope.anchors[segIndex], b = rope.anchors[segIndex + 1];
    if (!a) return { x: 0, y: 0 };
    if (!b) return { x: a.x, y: a.y };
    return { x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t };
  }

  function segLength(rope, segIndex) {
    var a = rope.anchors[segIndex], b = rope.anchors[segIndex + 1];
    if (!a || !b) return 1;
    return Math.max(1, dist(a.x, a.y, b.x, b.y));
  }

  function pointSegClosest(px, py, ax, ay, bx, by) {
    var dx = bx - ax, dy = by - ay;
    var len2 = dx * dx + dy * dy;
    var t = len2 > 0 ? ((px - ax) * dx + (py - ay) * dy) / len2 : 0;
    t = clamp(t, 0, 1);
    var qx = ax + dx * t, qy = ay + dy * t;
    return { t: t, x: qx, y: qy, d: dist(px, py, qx, qy) };
  }

  function closestOnRopes(world, px, py, riggedOnly) {
    var best = null;
    if (!world || !world.ropes) return null;
    for (var i = 0; i < world.ropes.length; i++) {
      var rope = world.ropes[i];
      if (riggedOnly && !rope.rigged) continue;
      if (!rope.anchors || rope.anchors.length < 2) continue;
      for (var s = 0; s < rope.anchors.length - 1; s++) {
        var a = rope.anchors[s], b = rope.anchors[s + 1];
        var c = pointSegClosest(px, py, a.x, a.y, b.x, b.y);
        if (!best || c.d < best.d) {
          best = { rope: rope, segIndex: s, t: c.t, d: c.d, x: c.x, y: c.y };
        }
      }
    }
    return best;
  }

  function findTraverse(world, traverseId) {
  if (!world || !world.traverses || traverseId == null) return null;
  for (var i = 0; i < world.traverses.length; i++) {
    if (world.traverses[i].id === traverseId) return world.traverses[i];
  }
  return null;
}

function traversePoint(tr, segIndex, t) {
  var CD = CaveSRT.CaveData;
  if (CD && typeof CD.getTraversePointAt === 'function' && tr) {
    try {
      var p = CD.getTraversePointAt(tr, segIndex, t);
      if (p && typeof p.x === 'number' && typeof p.y === 'number') return { x: p.x, y: p.y };
    } catch (e) { /* fall through to catenary fallback */ }
  }
  if (!tr || !tr.anchors) return { x: 0, y: 0 };
  var a = tr.anchors[segIndex], b = tr.anchors[segIndex + 1];
  if (!a) return { x: 0, y: 0 };
  if (!b) return { x: a.x, y: a.y };
  return {
    x: a.x + (b.x - a.x) * t,
    y: a.y + (b.y - a.y) * t + Math.sin(t * Math.PI) * 5
  };
}

function traverseSegLength(tr, segIndex) {
  if (!tr || !tr.anchors) return 1;
  var a = tr.anchors[segIndex], b = tr.anchors[segIndex + 1];
  if (!a || !b) return 1;
  return Math.max(1, dist(a.x, a.y, b.x, b.y));
}

function closestOnTraverses(world, px, py) {
  var best = null;
  if (!world || !world.traverses) return null;
  for (var i = 0; i < world.traverses.length; i++) {
    var tr = world.traverses[i];
    if (!tr.anchors || tr.anchors.length < 2) continue;
    for (var sg = 0; sg < tr.anchors.length - 1; sg++) {
      var a = tr.anchors[sg], b = tr.anchors[sg + 1];
      var c = pointSegClosest(px, py, a.x, a.y, b.x, b.y);
      if (!best || c.d < best.d) {
        best = { traverse: tr, segIndex: sg, t: c.t, d: c.d, x: c.x, y: c.y };
      }
    }
  }
  return best;
}

function isDeepWaterAtPixel(world, px, py) {
  var CD = CaveSRT.CaveData;
  if (CD && typeof CD.isDeepWaterAtPixel === 'function') {
    try { return !!CD.isDeepWaterAtPixel(world, px, py); } catch (e) { /* fallback below */ }
  }
  var ts = tileSize(world);
  var col = Math.floor(px / ts), row = Math.floor(py / ts);
  if (getTile(world, col, row) !== TILE.WATER) return false;
  var lo = col, hi = col;
  while (getTile(world, lo - 1, row) === TILE.WATER) lo--;
  while (getTile(world, hi + 1, row) === TILE.WATER) hi++;
  return (hi - lo + 1) >= 6;
}

function waterSurfaceAt(world, px, py) {
  var ts = tileSize(world);
  var row = Math.floor(py / ts);
  var guard = 0;
  while (row > 0 && guard++ < 40 && getTile(world, Math.floor(px / ts), row - 1) === TILE.WATER) row--;
  return row * ts;
}

function findBoatById(world, boatId) {
  if (!world || !world.boats || boatId == null) return null;
  for (var i = 0; i < world.boats.length; i++) {
    if (world.boats[i].id === boatId) return world.boats[i];
  }
  return null;
}

function findBoatNear(world, player, maxD) {
  if (!world || !world.boats) return null;
  var c = playerCenter(player), best = null, bd = maxD;
  for (var i = 0; i < world.boats.length; i++) {
    var b = world.boats[i];
    var bx = (typeof b.x === 'number') ? b.x : b.spawnX;
    var by = (typeof b.surfaceY === 'number') ? b.surfaceY : b.y;
    if (typeof bx !== 'number' || typeof by !== 'number') continue;
    var d = dist(c.x, c.y, bx, by);
    if (d <= bd) { bd = d; best = b; }
  }
  return best;
}

function syncPlayerToTraverse(world, player) {
  var tr = findTraverse(world, player.traverseId);
  if (!tr) return null;
  var pt = traversePoint(tr, player.traverseSegIndex, player.traverseT);
  player.x = pt.x - player.w / 2;
  player.y = pt.y + 4;
  return pt;
}

function syncPlayerToRope(world, player) {
    var rope = findRope(world, player.ropeId);
    if (!rope) return null;
    var pt = ropePoint(rope, player.segIndex, player.ropeT);
    var cx = pt.x + Math.sin(player.swingAngle) * PENDULUM_LEN;
    var cy = pt.y + Math.cos(player.swingAngle) * PENDULUM_LEN;
    player.x = cx - player.w / 2;
    player.y = cy - player.h / 2;
    return { x: cx, y: cy, ropePoint: pt };
  }

  function lampRadiusTiles(player) {
    if (player.battery <= 0) return 2.5; // faint emergency glow, never pitch black
    if (player.lampMode === LAMP_MODE.LOW) return 5;
    if (player.lampMode === LAMP_MODE.SPOT) return 10;
    if (player.lampMode === LAMP_MODE.OFF) return 2.5;
    return 8; // HIGH
  }

  function createPlayer(world) {
    var sx = world.spawn.x, sy = world.spawn.y;
    return {
      x: sx, y: sy, vx: 0, vy: 0,
      w: CONFIG.PLAYER_W, h: CONFIG.PLAYER_H,
      facing: 1, onGround: false,
      state: STATE.GROUND, animTimer: 0, frogCycle: 0,
      stepTimer: 0, rappelSoundTimer: 0,
      stamina: 100, battery: 100, lampMode: LAMP_MODE.HIGH, overheat: 0,
      assistMode: true,
      ropeId: null, segIndex: 0, ropeT: 0,
      traverseId: null, traverseSegIndex: 0, traverseT: 0,
      boatId: null, deepWaterToastTimer: 0,
      batteryWarn35: false, batteryWarn15: false,
      swingAngle: 0, swingVel: 0, pendulumX: 0, pendulumY: 0,
      cowstailAnchorId: null,
      activeManeuver: null,
      checkpoint: { x: sx, y: sy },
      nearbyInteractable: null,
      inWaterfall: false, rubWarning: false, fallStartY: 0, victoryShown: false,
      stats: { maxDepthM: 0, maneuversCompleted: 0, ropesRigged: 0, fallsCaught: 0, elapsedSec: 0, surveysDone: 0 },
      events: [],
      // internal timers (extra fields, safe for renderers to ignore)
      coyoteTimer: 0, warnTimer: 0, rubToastTimer: 0, overheatToastTimer: 0, ratchetTimer: 0
    };
  }

  function respawnAtCheckpoint(world, player) {
    player.x = player.checkpoint.x;
    player.y = player.checkpoint.y;
    // Nudge up out of any solid (e.g. checkpoint taken at a rope anchor).
    for (var lift = 0; lift <= 20; lift += 4) {
      if (!rectCollides(world, player.x, player.y - lift, player.w, player.h)) {
        player.y -= lift;
        break;
      }
    }
    player.vx = 0; player.vy = 0;
    player.ropeId = null; player.segIndex = 0; player.ropeT = 0;
    player.traverseId = null; player.traverseSegIndex = 0; player.traverseT = 0;
    player.boatId = null;
    player.swingAngle = 0; player.swingVel = 0;
    player.pendulumX = 0; player.pendulumY = 0;
    player.cowstailAnchorId = null; player.activeManeuver = null;
    player.overheat = 0;
    if (player.h <= CONFIG.PLAYER_CRAWL_H) {
      player.state = STATE.CRAWL;
    } else {
      player.state = STATE.GROUND;
    }
    player.stamina = Math.max(player.stamina, 60);
    player.inWaterfall = false; player.rubWarning = false;
    player.onGround = false; player.coyoteTimer = 0;
    player.fallStartY = player.y;
  }

  function getPlayerWorldPos(world, player) {
    var isTravLoop = player.state === STATE.MANEUVER && player.activeManeuver &&
                     player.activeManeuver.type === 'traverse_loop';
    if (player.state === STATE.TRAVERSE || isTravLoop) {
      var tid = player.traverseId || (player.activeManeuver && player.activeManeuver.traverseId);
      var trv = findTraverse(world, tid);
      if (trv) {
        var tpt = traversePoint(trv, player.traverseSegIndex || 0, player.traverseT || 0);
        player.pendulumX = tpt.x; player.pendulumY = tpt.y;
        return { x: tpt.x, y: tpt.y + 4 + player.h / 2 };
      }
    }
    if (player.ropeId != null &&
        (player.state === STATE.RAPPEL_STOP || player.state === STATE.ASCEND_FROG ||
         player.state === STATE.MANEUVER)) {
      var rope = findRope(world, player.ropeId);
      if (rope) {
        var pt = ropePoint(rope, player.segIndex, player.ropeT);
        player.pendulumX = pt.x; player.pendulumY = pt.y;
        return {
          x: pt.x + Math.sin(player.swingAngle) * PENDULUM_LEN,
          y: pt.y + Math.cos(player.swingAngle) * PENDULUM_LEN
        };
      }
    }
    return playerCenter(player);
  }

  function getRopeGeometry(world, rope, player) {
    var pts = [];
    if (!rope || !rope.anchors) return pts;
    var i, a;
    for (i = 0; i < rope.anchors.length; i++) {
      a = rope.anchors[i];
      pts.push({ x: a.x, y: a.y });
    }
    if (player && player.ropeId === rope.id && rope.anchors.length >= 2) {
      var pp = getPlayerWorldPos(world, player);
      var insertAt = clamp(player.segIndex + 1, 1, pts.length - 1);
      var prev = pts[insertAt - 1], next = pts[insertAt];
      var farEnough = dist(pp.x, pp.y, prev.x, prev.y) > 1.5 && dist(pp.x, pp.y, next.x, next.y) > 1.5;
      if (farEnough) pts.splice(insertAt, 0, { x: pp.x, y: pp.y });
    }
    return pts;
  }

  // ---- maneuvers ----

  function makeSteps(labels) {
    var steps = [];
    for (var i = 0; i < labels.length; i++) {
      steps.push({ key: i + 1, label: labels[i], done: false });
    }
    return steps;
  }

  function maneuverDef(type) {
    if (type === 'rig_yhang') {
      return {
        title: 'Y-Belay Kurulumu',
        labels: [
          'İki spiti eşitleyip Y-Belay düğümünü kur',
          'Kısa göbek bağını Y-Belay istasyonuna bağla',
          'Statik SRT ipini kuyuya bırak ve desandörü bağla'
        ]
      };
    }
    if (type === 'rebelay_down') {
      return {
        title: 'Ara İstasyon Geçişi (5 Adım)',
        labels: [
          'Göbek bağı: Kısa göbek bağını istasyona bağla',
          'El cumarı: Desandörü sökmeden el cumarını üstteki ipe bağla',
          'Desandör: Desandörü alt ipe bağla ve kilitle',
          'Göbek bağı alma: Kısa göbek bağını istasyondan al',
          'Cumar alma: El cumarını üstteki ipten al ve inişe devam et'
        ]
      };
    }
    if (type === 'rebelay_up') {
      return {
        title: 'Ara İstasyon Tırmanış Geçişi',
        labels: [
          'Kısa göbek bağını istasyona bağla',
          'El cumarını üst ipe tak',
          "Croll'u üst ipe aktar",
          'Kısa göbek bağını al ve tırmanışa devam et'
        ]
      };
    }
    if (type === 'deviation') {
      return {
        title: 'Yönlendirici (Deviation)',
        labels: [
          'Uzun göbek bağıyla yönlendiriciyi sabitle',
          'Karabin/perlonu sistemin diğer tarafına aktar',
          'İpi şelaleden uzaklaştır ve devam et'
        ]
      };
    }
    if (type === 'enter_traverse') {
      return {
        title: 'Dikey İpten Takılgeçe Geçiş',
        labels: [
          'Uzun ve kısa göbek bağlarını takılgeçe bağla',
          'Desandörden çık ve takılgeçte ilerlemeye başla'
        ]
      };
    }
    if (type === 'exit_traverse_to_rope') {
      return {
        title: 'Takılgeçten Dikey İpe Geçiş',
        labels: [
          'Desandörü dikey ipe bağla ve kilitle',
          'Uzun ve kısa göbek bağlarını takılgeçten al, dikey hatta devam et'
        ]
      };
    }
    if (type === 'traverse_loop') {
      return {
        title: 'Takılgeç Loop Geçişi',
        labels: [
          'El cumarı: Sonraki loopa geçmek için el cumarını sonraki hatta bağla',
          'Uzun göbek bağını sonraki loopa aktar',
          'Kısa göbek bağını aktar, el cumarını al ve devam et'
        ]
      };
    }
    // knot
    return {
      title: 'İp Düğümü (Kelebek Düğüm)',
      labels: [
        'Düğüm üstüne el cumarı ve kısa göbek bağı bağla',
        "Desandör/Croll'u düğümün öbür tarafına geçir",
        'Göbek bağını ve el cumarını al, devam et'
      ]
    };
  }

  function startManeuver(world, player, opts) {
    var def = maneuverDef(opts.type);
    var m = {
      type: opts.type,
      kind: opts.type,
      ropeId: opts.ropeId,
      anchorId: opts.anchorId,
      targetSegIndex: opts.targetSegIndex,
      targetT: opts.targetT,
      direction: opts.direction,
      title: def.title,
      steps: makeSteps(def.labels),
      currentStep: 0,
      fromSegIndex: player.segIndex,
      fromT: player.ropeT,
      fromTraverseSegIndex: player.traverseSegIndex || 0,
      fromTraverseT: player.traverseT || 0,
      traverseId: opts.traverseId || null,
      traverseSegIndex: (typeof opts.traverseSegIndex === 'number') ? opts.traverseSegIndex : opts.targetSegIndex,
      traverseT: (typeof opts.traverseT === 'number') ? opts.traverseT : opts.targetT,
      safeX: player.x,
      safeY: player.y,
      prevState: opts.prevState
    };
    player.activeManeuver = m;
    player.state = STATE.MANEUVER;
    player.swingVel *= 0.3;
    if (opts.type === 'rig_yhang') {
      // Stand safely at the Y-Belay pitch head; never sync to the new rope yet.
      player.segIndex = 0;
      player.ropeT = 0;
      player.swingAngle = 0;
      player.swingVel = 0;
    } else if (opts.type === 'traverse_loop') {
      if (opts.traverseId != null) player.traverseId = opts.traverseId;
    } else if (opts.type === 'enter_traverse') {
      // Stay on the desandör rope until step 2 completes the transfer.
      if (opts.ropeId != null) { player.ropeId = opts.ropeId; syncPlayerToRope(world, player); }
    } else if (opts.type === 'exit_traverse_to_rope') {
      // Stay on the Takılgeç until step 2 completes the transfer to the rope.
      if (opts.traverseId != null) player.traverseId = opts.traverseId;
    } else if (opts.ropeId != null) {
      player.ropeId = opts.ropeId;
      syncPlayerToRope(world, player);
    }
    return m;
  }

  function anchorById(rope, anchorId) {
    if (!rope || !rope.anchors) return null;
    for (var i = 0; i < rope.anchors.length; i++) {
      if (rope.anchors[i].id === anchorId) return rope.anchors[i];
    }
    return null;
  }

  function completeManeuver(world, player) {
    var m = player.activeManeuver;
    if (!m) return;
    var rope = findRope(world, m.ropeId);
    var anchor = rope ? anchorById(rope, m.anchorId) : null;

    if (m.type === 'rig_yhang') {
      if (rope) rope.rigged = true;
      if (anchor) anchor.engaged = true;
      player.checkpoint = { x: m.safeX, y: m.safeY };
      player.stats.ropesRigged++;
      player.stats.maneuversCompleted++;
      player.ropeId = rope ? rope.id : null;
      player.segIndex = 0;
      player.ropeT = 0.02;
      player.swingAngle = 0;
      player.swingVel = 0;
      player.state = STATE.RAPPEL_STOP;
      syncPlayerToRope(world, player);
      toast(player, 'Y-Belay kuruldu! İpe bağlandın — S ile inişe devam edebilirsin.');
    } else if (m.type === 'enter_traverse') {
      player.traverseId = m.traverseId || player.traverseId;
      player.traverseSegIndex = (typeof m.traverseSegIndex === 'number') ? m.traverseSegIndex : m.targetSegIndex;
      player.traverseT = (typeof m.traverseT === 'number') ? m.traverseT : m.targetT;
      player.ropeId = null;
      player.cowstailAnchorId = null;
      player.stats.maneuversCompleted++;
      player.state = STATE.TRAVERSE;
      player.vx = 0; player.vy = 0; player.onGround = false;
      syncPlayerToTraverse(world, player);
      toast(player, 'Takılgeçe geçildi — A/D ile ilerle, ara spitlerde el cumarıyla loop geç!');
    } else if (m.type === 'exit_traverse_to_rope') {
      player.ropeId = m.ropeId;
      player.segIndex = m.targetSegIndex;
      player.ropeT = m.targetT;
      player.traverseId = null;
      player.cowstailAnchorId = null;
      player.stats.maneuversCompleted++;
      player.state = STATE.RAPPEL_STOP;
      player.swingAngle = 0; player.swingVel = 0;
      player.vx = 0; player.vy = 0; player.onGround = false;
      syncPlayerToRope(world, player);
      toast(player, "Dikey hatta geçildi (Desandör) — S ile inebilir veya Q ile Cumar'a geçebilirsin.");
    } else if (m.type === 'traverse_loop') {
      player.traverseId = m.traverseId || player.traverseId;
      player.traverseSegIndex = m.targetSegIndex;
      player.traverseT = m.targetT;
      player.stats.maneuversCompleted++;
      syncPlayerToTraverse(world, player);
      toast(player, 'Loop geçildi! Takılgeçte ilerlemeye devam et (A/D).');
    } else {
      player.segIndex = m.targetSegIndex;
      player.ropeT = m.targetT;
      player.stats.maneuversCompleted++;
      if (m.type === 'rebelay_down' || m.type === 'rebelay_up') {
        if (anchor) {
          player.checkpoint = { x: anchor.x - player.w / 2, y: anchor.y - player.h / 2 };
        }
        toast(player, 'Ara istasyon geçildi! Emniyet tamam, geçiş başarılı.');
      } else if (m.type === 'deviation') {
        toast(player, 'Deviation geçildi — ip şelaleden uzaklaştırıldı.');
      } else if (m.type === 'knot') {
        toast(player, 'İp düğümü geçildi!');
      }
      syncPlayerToRope(world, player);
    }

    player.cowstailAnchorId = null;
    player.activeManeuver = null;
    if (m.type === 'rig_yhang' || m.type === 'exit_traverse_to_rope') {
      player.state = STATE.RAPPEL_STOP; // already attached to the vertical rope
    } else if (m.type === 'enter_traverse') {
      player.state = STATE.TRAVERSE;
    } else {
      player.state = m.prevState || STATE.RAPPEL_STOP;
    }
    if (player.state === STATE.MANEUVER) player.state = STATE.RAPPEL_STOP;
  }

  function abortManeuver(world, player) {
    var m = player.activeManeuver;
    if (!m) return;
    player.cowstailAnchorId = null;
    player.activeManeuver = null;
    if (m.type === 'rig_yhang') {
      if (m.prevState === STATE.TRAVERSE && m.traverseId) {
        player.traverseId = m.traverseId;
        player.traverseSegIndex = m.fromTraverseSegIndex;
        player.traverseT = m.fromTraverseT;
        player.ropeId = null;
        player.state = STATE.TRAVERSE;
        syncPlayerToTraverse(world, player);
      } else {
        if (typeof m.safeX === 'number') player.x = m.safeX;
        if (typeof m.safeY === 'number') player.y = m.safeY;
        player.ropeId = null;
        player.state = STATE.GROUND;
      }
    } else if (m.type === 'traverse_loop' || m.type === 'exit_traverse_to_rope') {
      player.traverseId = m.traverseId || player.traverseId;
      player.traverseSegIndex = m.fromTraverseSegIndex;
      player.traverseT = m.fromTraverseT;
      player.ropeId = null;
      player.state = STATE.TRAVERSE;
      syncPlayerToTraverse(world, player);
    } else if (m.type === 'enter_traverse') {
      player.segIndex = m.fromSegIndex;
      player.ropeT = m.fromT;
      player.ropeId = m.ropeId || player.ropeId;
      player.traverseId = null;
      player.state = m.prevState || STATE.RAPPEL_STOP;
      syncPlayerToRope(world, player);
    } else {
      player.segIndex = m.fromSegIndex;
      player.ropeT = m.fromT;
      player.state = m.prevState || STATE.RAPPEL_STOP;
      syncPlayerToRope(world, player);
    }
    toast(player, 'Geçiş iptal edildi. İpe geri dönüldü.');
  }

  function updateManeuver(world, player, input) {
    var m = player.activeManeuver;
    if (!m) { player.state = STATE.GROUND; return; }

    // Settle the swing softly while clipped to the station.
    player.swingVel *= 0.92;
    player.swingAngle += player.swingVel * 0.016;
    player.swingAngle *= 0.98;
    if (m.type === 'traverse_loop' || m.type === 'exit_traverse_to_rope') syncPlayerToTraverse(world, player);
    else if (m.type !== 'rig_yhang') syncPlayerToRope(world, player);

    var esc = input.escapePressed || input.escape;
    if (input.ropePressed || esc) { abortManeuver(world, player); return; }

    var idx = m.currentStep;
    var need = idx + 1;
    var correct = (need === 1 && input.step1Pressed) ||
                  (need === 2 && input.step2Pressed) ||
                  (need === 3 && input.step3Pressed) ||
                  (need === 4 && input.step4Pressed) ||
                  (need === 5 && input.step5Pressed);
    var advance = correct || (player.assistMode && input.interactPressed);

    if (advance) {
      m.steps[idx].done = true;
      var isLast = idx >= m.steps.length - 1;
      if (m.type === 'rig_yhang') {
        if (idx === 1) player.cowstailAnchorId = m.anchorId;
      } else if (idx === 0) {
        player.cowstailAnchorId = m.anchorId;
      }
      if (m.type === 'rebelay_down' && idx === 3) {
        player.cowstailAnchorId = null; // göbek bağı alma (step 4 of 5)
      } else if (isLast && m.type !== 'rebelay_down' && m.type !== 'rig_yhang') {
        player.cowstailAnchorId = null;
      }
      if (idx === 0) {
        sfx('playCarabiner');
      } else if (idx === 1) {
        sfx('playAscendClick');
        sfx('playCarabiner');
      } else {
        sfx('playCarabiner');
      }
      m.currentStep = idx + 1;
      if (m.currentStep >= m.steps.length) completeManeuver(world, player);
    } else if (!player.assistMode &&
               ((need !== 1 && input.step1Pressed) || (need !== 2 && input.step2Pressed) || (need !== 3 && input.step3Pressed) || (need !== 4 && input.step4Pressed) || (need !== 5 && input.step5Pressed))) {
      if (player.warnTimer <= 0) {
        toast(player, 'Sıralamayı takip et: önce ' + need + " tuşuna bas!", 'warn');
        sfx('playWarn');
        player.warnTimer = 1.5;
      }
    }
    player.vx = 0; player.vy = 0;
  }

  // ---- ground movement ----

  function tryStandUp(world, player) {
    var feetY = player.y + player.h;
    var standY = feetY - CONFIG.PLAYER_H;
    if (rectCollides(world, player.x, standY, player.w, CONFIG.PLAYER_H)) return false;
    player.y = standY;
    player.h = CONFIG.PLAYER_H;
    player.state = STATE.GROUND;
    return true;
  }

  function enterCrawl(world, player) {
    var feetY = player.y + player.h;
    player.h = CONFIG.PLAYER_CRAWL_H;
    player.y = feetY - player.h;
    player.state = STATE.CRAWL;
  }

  // Axis-separated AABB move. Returns {landed, vyBefore}.
  function moveBody(world, player, dx, dy) {
    var ts = tileSize(world);
    var vyBefore = player.vy;
    var wasOnGround = player.onGround;

    // --- X axis (with small-lip step-up) ---
    player.x += dx;
    if (rectCollides(world, player.x, player.y, player.w, player.h)) {
      var stepped = false;
      if (wasOnGround || player.coyoteTimer > 0) {
        for (var lift = 1; lift <= 4 && !stepped; lift++) {
          if (!rectCollides(world, player.x, player.y - lift, player.w, player.h)) {
            player.y -= lift;
            stepped = true;
          }
        }
      }
      if (!stepped) {
        if (dx > 0) player.x = Math.floor((player.x + player.w) / ts) * ts - player.w - EPS;
        else if (dx < 0) player.x = (Math.floor(player.x / ts) + 1) * ts + EPS;
        player.vx = 0;
      }
    }

    // --- Y axis ---
    var landed = false;
    player.y += dy;
    if (rectCollides(world, player.x, player.y, player.w, player.h)) {
      if (dy > 0) {
        player.y = Math.floor((player.y + player.h) / ts) * ts - player.h;
        landed = true;
      } else if (dy < 0) {
        player.y = (Math.floor(player.y / ts) + 1) * ts + EPS;
      }
      player.vy = 0;
    }
    player.onGround = rectCollides(world, player.x, player.y + 1, player.w, player.h);
    return { landed: landed, vyBefore: vyBefore };
  }

  function handleLanding(world, player, vyBefore) {
    if (vyBefore > CONFIG.SAFE_FALL_SPEED) {
      player.stats.fallsCaught++;
      sfx('playLand', true);
      sfx('playWarn');
      toast(player, 'Sert düşüş! Ekipman kontrol edildi, son istasyona dönülüyor...', 'warn');
      respawnAtCheckpoint(world, player);
      return true;
    }
    if (vyBefore > 170) sfx('playLand', true);
    else if (vyBefore > 60) sfx('playLand', false);
    return false;
  }

  function attachToRope(world, player, input) {
    var c = playerCenter(player);
    var hit = closestOnRopes(world, c.x, c.y, true);
    if (!hit) return false;
    var head = hit.rope.anchors[0];
    var nearHead = dist(c.x, c.y, head.x, head.y) <= 34;
    if (hit.d > 34 && !nearHead) return false;

    player.ropeId = hit.rope.id;
    player.segIndex = hit.segIndex;
    player.ropeT = hit.t;
    player.swingAngle = 0; player.swingVel = 0;
    player.cowstailAnchorId = null;
    if (nearHead || hit.t <= 0.3) {
      player.state = STATE.RAPPEL_STOP;
    } else if (input.up) {
      player.state = STATE.ASCEND_FROG;
    } else {
      player.state = STATE.RAPPEL_STOP;
    }
    player.vx = 0; player.vy = 0;
    syncPlayerToRope(world, player);
    sfx('playCarabiner');
    if (player.state === STATE.ASCEND_FROG) sfx('playAscendClick');
    toast(player, player.state === STATE.ASCEND_FROG ? 'Cumar tırmanışına geçildi.' : 'İpe bağlandın: Desandör ile iniş (S: in, Q: Cumar).');
    return true;
  }

  function findSurveyNear(world, player, maxD) {
    if (!world.surveys) return null;
    var c = playerCenter(player), best = null, bd = maxD;
    for (var i = 0; i < world.surveys.length; i++) {
      var s = world.surveys[i];
      if (s.scanned) continue;
      var d = dist(c.x, c.y, s.x, s.y);
      if (d <= bd) { bd = d; best = s; }
    }
    return best;
  }

  function findCampNear(world, player, maxD) {
    if (!world.camps) return null;
    var c = playerCenter(player), best = null, bd = maxD;
    for (var i = 0; i < world.camps.length; i++) {
      var s = world.camps[i];
      var d = dist(c.x, c.y, s.x, s.y);
      if (d <= bd) { bd = d; best = s; }
    }
    return best;
  }

  function findYHangNear(world, player, maxD, rigged) {
    if (!world.ropes) return null;
    var c = playerCenter(player), best = null, bd = maxD;
    for (var i = 0; i < world.ropes.length; i++) {
      var rope = world.ropes[i];
      if (rope.rigged !== rigged) continue;
      if (!rope.anchors || !rope.anchors[0]) continue;
      var a = rope.anchors[0];
      var d = dist(c.x, c.y, a.x, a.y);
      if (d <= bd) { bd = d; best = rope; }
    }
    return best;
  }

  function scanSurvey(world, player, survey) {
    survey.scanned = true;
    sfx('playSurveyScan');
    var done = 0, total = world.surveys ? world.surveys.length : 0;
    for (var i = 0; i < (world.surveys || []).length; i++) {
      if (world.surveys[i].scanned) done++;
    }
    player.stats.surveysDone = done;
    player.checkpoint = { x: player.x, y: player.y };
    toast(player, 'Ölçüm kaydedildi: ' + (survey.name || 'Ölçüm noktası') + ' (' + done + '/' + total + ')');
    if (done >= 6 && total >= 6 && !player.victoryShown) {
      player.victoryShown = true;
      player.events.push({ type: 'victory' });
    }
  }

  function restAtCamp(world, player, camp) {
    player.battery = 100;
    player.stamina = 100;
    if (world.ropes) {
      for (var i = 0; i < world.ropes.length; i++) {
        world.ropes[i].integrity = world.ropes[i].maxIntegrity || 100;
      }
    }
    player.checkpoint = { x: player.x, y: player.y };
    player.batteryWarn35 = false;
    player.batteryWarn15 = false;
    toast(player, 'Kampta dinlenildi (Üçgen Gri Çadır): piller %100 yenilendi, enerji doldu, ipler onarıldı!');
  }

  function boardBoat(world, player, boat) {
    player.boatId = boat.id;
    player.state = STATE.BOAT;
    player.vx = 0; player.vy = 0; player.onGround = false;
    if (typeof boat.surfaceY === 'number') {
      player.x = boat.x - player.w / 2;
      player.y = boat.surfaceY - player.h - 2;
    }
    sfx('playFootstep', true);
    toast(player, 'Bota bindin! A/D ile kürek çek, karşı kıyıda E ile in.');
    return true;
  }

  function groundInteract(world, player) {
    var survey = findSurveyNear(world, player, 24);
    if (survey) { scanSurvey(world, player, survey); return true; }
    var camp = findCampNear(world, player, 28);
    if (camp) { restAtCamp(world, player, camp); return true; }
    var boat = findBoatNear(world, player, 44);
    if (boat) { return boardBoat(world, player, boat); }
    var unrigged = findYHangNear(world, player, 32, false);
    if (unrigged) {
      var head = unrigged.anchors[0];
      startManeuver(world, player, {
        type: 'rig_yhang', ropeId: unrigged.id, anchorId: head.id,
        targetSegIndex: 0, targetT: 0, direction: 'down', prevState: STATE.GROUND
      });
      player.ropeId = null; // not attached until rigging completes
      toast(player, 'Y-Belay kurulumu: istasyon adımlarını sırayla tamamla.');
      return true;
    }
    // E: traverse if no survey/camp/unrigged Y-Belay is nearer (handled above).
    if (attachToTraverse(world, player)) return true;
    // Near a rigged rope / pitch head: E also attaches (R is the primary key).
    return attachToRope(world, player, {});
  }

  function updateGround(world, player, input, dt) {
    var crawling = (player.state === STATE.CRAWL);
    var inWaterNow = rectOverlapsTile(world, player.x, player.y, player.w, player.h, TILE.WATER);
    var pc0 = playerCenter(player);
    var deepWater = inWaterNow && isDeepWaterAtPixel(world, pc0.x, pc0.y);
    if (typeof player.deepWaterToastTimer !== 'number') player.deepWaterToastTimer = 0;
    player.deepWaterToastTimer -= dt;
    if (deepWater && player.deepWaterToastTimer <= 0) {
      toast(player, 'Burası derin sulu geçiş! Kıyıdaki şişme bota [E] ile binip kürek çekebilirsin.', 'warn');
      player.deepWaterToastTimer = 6;
    }

    // S (hold) = crouch/crawl on ground; release S to auto-stand when clear.
    if (input.down && !crawling && (player.onGround || player.coyoteTimer > 0)) {
      enterCrawl(world, player);
      crawling = true;
      sfx('playFootstep', true);
    } else if (!input.down && crawling) {
      if (tryStandUp(world, player)) {
        crawling = false;
        sfx('playCarabiner');
      }
      // Ceiling rock above: stay crouched; tryStandUp retries every frame.
    }

    if (input.interactPressed) {
      if (groundInteract(world, player)) return; // state may have changed
    }
    if (input.ropePressed) {
      if (attachToTraverse(world, player)) return;
      if (attachToRope(world, player, input)) return;
    }

    // Horizontal movement.
    var speed = crawling ? CONFIG.CRAWL_SPEED : CONFIG.WALK_SPEED;
    if (deepWater) speed *= 0.35;
    else if (inWaterNow) speed *= 0.85;
    var dir = 0;
    if (input.left) dir -= 1;
    if (input.right) dir += 1;
    var targetVx = dir * speed;
    var accel = player.onGround ? 900 : 480;
    if (targetVx > player.vx) player.vx = Math.min(targetVx, player.vx + accel * dt);
    else if (targetVx < player.vx) player.vx = Math.max(targetVx, player.vx - accel * dt);
    if (dir !== 0) player.facing = dir;

    // Gravity / swimming. Shallow puddles: walk through on the floor.
    // Deep water: float safely near the surface, slow wade back to shore.
    if (deepWater) {
      player.vy += CONFIG.GRAVITY * 0.22 * dt;
      player.vy *= Math.max(0, 1 - 2.4 * dt);
      player.vy = clamp(player.vy, -160, 45);
      if (!player.onGround && player.vy > -40) {
        var surfY = waterSurfaceAt(world, player.x + player.w / 2, player.y + player.h / 2);
        var feetNow = player.y + player.h;
        player.vy += clamp((surfY + 10 - feetNow) * 4, -220, 220) * dt;
      }
    } else {
      player.vy += CONFIG.GRAVITY * dt;
      player.vy = Math.min(player.vy, CONFIG.MAX_FALL_SPEED);
    }

    // Jumping (coyote time; strong shore-exit jump in deep water; no jump while crawling).
    var wasFalling = (player.state === STATE.FALLING);
    if (!crawling && input.jumpPressed) {
      if (deepWater) {
        player.vy = -148;
        sfx('playJump');
      } else if (player.onGround || player.coyoteTimer > 0) {
        player.vy = CONFIG.JUMP_SPEED;
        player.onGround = false;
        player.coyoteTimer = 0;
        sfx('playJump');
      }
    }

    if (!player.onGround && player.vy > 70 && !wasFalling) {
      player.fallStartY = player.y;
    }

    player.animTimer += dt * (Math.abs(player.vx) > 5 ? 1 : 0.25);
    var res = moveBody(world, player, player.vx * dt, player.vy * dt);

    if (res.landed && (wasFalling || res.vyBefore > 60)) {
      if (handleLanding(world, player, res.vyBefore)) return; // respawned
    }

    // Ground/airborne state + coyote.
    if (player.onGround) {
      player.coyoteTimer = 0.10;
      if (player.state === STATE.FALLING) player.state = crawling ? STATE.CRAWL : STATE.GROUND;
      else if (!crawling && player.state === STATE.CRAWL) player.state = STATE.CRAWL;
      else if (crawling) player.state = STATE.CRAWL;
      else player.state = STATE.GROUND;
      // Mild stamina recovery while standing/walking; crawling costs a little.
      if (crawling && dir !== 0) player.stamina -= 1.6 * dt;
      else player.stamina += (dir === 0 ? 4.5 : 1.8) * dt;
    } else {
      player.coyoteTimer -= dt;
      if (player.vy > 90) player.state = STATE.FALLING;
      else if (player.state !== STATE.FALLING) player.state = crawling ? STATE.CRAWL : STATE.GROUND;
      if (crawling) player.state = STATE.CRAWL;
    }

    // Footstep audio cadence (gentle splash while wading shallow water).
    if ((player.onGround || deepWater) && Math.abs(player.vx) > 5) {
      player.stepTimer -= dt;
      if (player.stepTimer <= 0) {
        sfx('playFootstep', crawling || inWaterNow);
        player.stepTimer = crawling ? 0.36 : 0.24;
      }
    } else {
      player.stepTimer = 0;
    }
  }

  // Distance below the feet to solid ground (Infinity if none within 20px).
  function groundBelowWithin(world, player, maxPx) {
    var feetY = player.y + player.h;
    var xs = [player.x + player.w / 2, player.x + 2, player.x + player.w - 2];
    for (var d = 4; d <= maxPx; d += 4) {
      for (var i = 0; i < xs.length; i++) {
        if (isSolidAtPixel(world, xs[i], feetY + d)) return d;
      }
    }
    return Infinity;
  }

  function canDetachSafely(world, player, rope) {
    if (player.onGround) return true;
    if (groundBelowWithin(world, player, 20) < Infinity) return true;
    var c = playerCenter(player);
    if (rope && rope.anchors && rope.anchors[0]) {
      var head = rope.anchors[0];
      if (dist(c.x, c.y, head.x, head.y) <= 28) return true;
    }
    // At the very bottom end of the pitch, stepping off is intended.
    if (rope && rope.anchors) {
      var last = rope.anchors[rope.anchors.length - 1];
      if (last && last.type === ANCHOR_TYPE.BOTTOM_END && player.ropeT >= 0.95 &&
          player.segIndex === rope.anchors.length - 2) return true;
    }
    return false;
  }

  function detachFromRope(world, player, leap) {
    var vx = Math.sin(player.swingAngle) * 140 + player.swingVel * 18;
    var vy = 0;
    if (leap) {
      var dirv = player.facing || 1;
      vx = dirv * 95 + Math.sin(player.swingAngle) * 120;
      vy = -72;
      sfx('playJump');
    } else {
      sfx('playCarabiner');
    }
    player.ropeId = null;
    player.swingAngle = 0; player.swingVel = 0;
    player.cowstailAnchorId = null;
    player.vx = clamp(vx, -160, 160);
    player.vy = vy;
    player.fallStartY = player.y;
    player.state = leap ? STATE.FALLING : STATE.GROUND;
    player.onGround = false;
    player.coyoteTimer = 0;
  }

  // Find a solid floor top with open standing space above it near (cx, cy).
  function findFloorSpotNear(world, w, h, cx, cy, maxDownPx) {
    var ts = tileSize(world);
    var offsets = [0, -16, 16, -24, 24, -32, 32, -40, 40];
    for (var oi = 0; oi < offsets.length; oi++) {
      var candX = cx + offsets[oi] - w / 2;
      var col = Math.floor((cx + offsets[oi]) / ts);
      var rowTop = Math.floor(cy / ts) - 2;
      var rowBot = Math.floor((cy + Math.max(0, maxDownPx)) / ts) + 1;
      for (var row = rowTop; row <= rowBot; row++) {
        if (!isSolidTileId(getTile(world, col, row))) continue;
        var topY = row * ts;
        var candY = topY - h;
        if (!rectCollides(world, candX, candY, w, h)) return { x: candX, y: candY };
      }
    }
    return null;
  }

  function attachToTraverse(world, player, hit) {
    var c = playerCenter(player);
    var h = hit || closestOnTraverses(world, c.x, c.y);
    if (!h || h.d > 34) return false;
    if (player.state === STATE.CRAWL || player.h <= CONFIG.PLAYER_CRAWL_H) {
      if (!tryStandUp(world, player)) return false;
    }
    player.traverseId = h.traverse.id;
    player.traverseSegIndex = h.segIndex;
    player.traverseT = h.t;
    player.ropeId = null;
    player.cowstailAnchorId = null;
    player.state = STATE.TRAVERSE;
    player.vx = 0; player.vy = 0;
    player.onGround = false;
    syncPlayerToTraverse(world, player);
    sfx('playCarabiner');
    toast(player, 'Takılgeçe bağlandın: uzun ve kısa göbek bağları takılı (A/D: yatay hareket, R: çık).');
    return true;
  }

  function nearTraverseEnd(world, player, tr) {
    if (!tr || !tr.anchors) return false;
    var c = playerCenter(player);
    for (var i = 0; i < tr.anchors.length; i++) {
      var a = tr.anchors[i];
      if (a.type === ANCHOR_TYPE.TRAVERSE_END && dist(c.x, c.y, a.x, a.y) <= 28) return true;
    }
    return false;
  }

  function updateTraverse(world, player, input, dt) {
    var tr = findTraverse(world, player.traverseId);
    if (!tr) { player.traverseId = null; player.state = STATE.GROUND; return; }

    if (input.ropePressed || input.interactPressed) {
      var c0 = playerCenter(player);
      if (input.ropePressed && input.shift) {
        var dirv = player.facing || 1;
        player.traverseId = null;
        player.vx = dirv * 95;
        player.vy = -72;
        player.fallStartY = player.y;
        player.state = STATE.FALLING;
        player.onGround = false;
        player.coyoteTimer = 0;
        sfx('playJump');
        return;
      }
      // Takılgeç -> dikey hat: 2-step maneuver (R or E within 48px of a rigged rope).
      var rh = closestOnRopes(world, c0.x, c0.y, true);
      if (rh && rh.d <= 48) {
        var anchorAtSeg = rh.rope.anchors[rh.segIndex];
        startManeuver(world, player, {
          type: 'exit_traverse_to_rope', ropeId: rh.rope.id,
          anchorId: anchorAtSeg ? anchorAtSeg.id : null,
          targetSegIndex: rh.segIndex, targetT: rh.t,
          traverseId: tr.id, direction: 'down', prevState: STATE.TRAVERSE
        });
        toast(player, 'Dikey hatta geçiş: önce desandörü ipe bağla ve kilitle.');
        return;
      }
      // Near an unrigged Y-Belay while on a traverse: E rigs it directly.
      if (input.interactPressed) {
        var unrigged = findYHangNear(world, player, 48, false);
        if (unrigged) {
          var uHead = unrigged.anchors[0];
          startManeuver(world, player, {
            type: 'rig_yhang', ropeId: unrigged.id, anchorId: uHead.id,
            targetSegIndex: 0, targetT: 0, traverseId: tr.id,
            direction: 'down', prevState: STATE.TRAVERSE
          });
          player.traverseId = null;
          player.ropeId = null;
          toast(player, 'Y-Belay kurulumu: istasyon adımlarını sırayla tamamla.');
          return;
        }
      }
      // Step off safely onto a solid ledge/balcony (R, near end or floor <=44px).
      if (input.ropePressed &&
          (nearTraverseEnd(world, player, tr) || groundBelowWithin(world, player, 44) <= 44)) {
        var spot = findFloorSpotNear(world, player.w, player.h, c0.x, c0.y, 60);
        player.traverseId = null;
        player.cowstailAnchorId = null;
        if (spot) { player.x = spot.x; player.y = spot.y; }
        player.vx = 0; player.vy = 0;
        player.state = STATE.GROUND;
        player.onGround = false;
        sfx('playCarabiner');
        toast(player, 'Takılgeçten sağlam zemine çıktın.');
        return;
      }
      toast(player, 'Boşluktasın! Takılgeç ucuna, sağlam balkona veya dikey ipe ulaş (R/E: dikey hat, Shift+R: atla).', 'warn');
      sfx('playWarn');
      return;
    }

    var dir = 0;
    if (input.left) dir -= 1;
    if (input.right) dir += 1;
    var moving = dir !== 0;
    if (moving) {
      player.facing = dir;
      var segLen = traverseSegLength(tr, player.traverseSegIndex);
      var spd = CONFIG.TRAVERSE_SPEED || 48;
      player.traverseT += dir * spd * dt / segLen;
      player.stepTimer -= dt;
      if (player.stepTimer <= 0) {
        sfx('playAscendClick');
        sfx('playCarabiner');
        player.stepTimer = 0.22;
      }
    } else {
      player.stepTimer = 0;
    }
    player.animTimer += dt * (moving ? 1 : 0.2);

    // Auto-pause at intermediate traverse bolts -> traverse_loop maneuver.
    if (dir > 0 && player.traverseT >= 0.98) {
      var aNext = tr.anchors[player.traverseSegIndex + 1];
      if (aNext && aNext.type === ANCHOR_TYPE.TRAVERSE_BOLT &&
          player.traverseSegIndex + 1 < tr.anchors.length - 1) {
        player.traverseT = 0.98;
        syncPlayerToTraverse(world, player);
        startManeuver(world, player, {
          type: 'traverse_loop', traverseId: tr.id, anchorId: aNext.id,
          targetSegIndex: player.traverseSegIndex + 1, targetT: 0.02,
          direction: 'right', prevState: STATE.TRAVERSE
        });
        toast(player, 'Takılgeç loopu: ' + (aNext.label || 'Ara spit') + ' — geçiş adımlarını uygula (1-5).');
        return;
      }
    } else if (dir < 0 && player.traverseT <= 0.02) {
      var aPrev = tr.anchors[player.traverseSegIndex];
      if (aPrev && aPrev.type === ANCHOR_TYPE.TRAVERSE_BOLT && player.traverseSegIndex > 0) {
        player.traverseT = 0.02;
        syncPlayerToTraverse(world, player);
        startManeuver(world, player, {
          type: 'traverse_loop', traverseId: tr.id, anchorId: aPrev.id,
          targetSegIndex: player.traverseSegIndex - 1, targetT: 0.98,
          direction: 'left', prevState: STATE.TRAVERSE
        });
        toast(player, 'Takılgeç loopu: ' + (aPrev.label || 'Ara spit') + ' — geçiş adımlarını uygula (1-5).');
        return;
      }
    }

    player.traverseT = clamp(player.traverseT, 0, 1);
    syncPlayerToTraverse(world, player);
    player.vx = 0; player.vy = 0;
    player.onGround = false;
  }

  function isIntermediate(anchor) {
    return anchor.type === ANCHOR_TYPE.REBELAY ||
           anchor.type === ANCHOR_TYPE.DEVIATION ||
           anchor.type === ANCHOR_TYPE.KNOT;
  }

  // After ropeT moves, clamp ends and auto-pause at intermediate anchors.
  function checkRopeEnds(world, player, rope, deltaT) {
    var a0 = rope.anchors[player.segIndex];
    var a1 = rope.anchors[player.segIndex + 1];
    if (!a0 || !a1) return;
    if (deltaT > 0 && player.ropeT >= 0.98) {
      if (isIntermediate(a1)) {
        player.ropeT = 0.98;
        var type = a1.type === ANCHOR_TYPE.DEVIATION ? 'deviation'
                 : a1.type === ANCHOR_TYPE.KNOT ? 'knot' : 'rebelay_down';
        startManeuver(world, player, {
          type: type, ropeId: rope.id, anchorId: a1.id,
          targetSegIndex: player.segIndex + 1, targetT: 0.02,
          direction: 'down', prevState: STATE.RAPPEL_STOP
        });
        toast(player, 'İstasyon: ' + a1.label + ' — geçiş adımlarını uygula (1-5).');
      } else if (a1.type === ANCHOR_TYPE.BOTTOM_END) {
        player.ropeT = 1;
      }
    } else if (deltaT < 0 && player.ropeT <= 0.02) {
      if (isIntermediate(a0)) {
        player.ropeT = 0.02;
        var utype = a0.type === ANCHOR_TYPE.DEVIATION ? 'deviation'
                  : a0.type === ANCHOR_TYPE.KNOT ? 'knot' : 'rebelay_up';
        startManeuver(world, player, {
          type: utype, ropeId: rope.id, anchorId: a0.id,
          targetSegIndex: player.segIndex - 1, targetT: 0.98,
          direction: 'up', prevState: STATE.ASCEND_FROG
        });
        toast(player, 'İstasyon: ' + a0.label + ' — geçiş adımlarını uygula (1-5).');
      } else if (a0.type === ANCHOR_TYPE.Y_HANG) {
        player.ropeT = 0;
      }
    }
    player.ropeT = clamp(player.ropeT, 0, 1);
  }

  function updateRope(world, player, input, dt) {
    var rope = findRope(world, player.ropeId);
    if (!rope) { player.ropeId = null; player.state = STATE.GROUND; return; }

    // Transfer from vertical rope onto a nearby horizontal Takılgeç (E, 2 steps).
    if (input.interactPressed) {
      var tc = playerCenter(player);
      var th = closestOnTraverses(world, tc.x, tc.y);
      if (th && th.d <= 48) {
        var tAnchor = th.traverse.anchors[th.segIndex];
        startManeuver(world, player, {
          type: 'enter_traverse', ropeId: rope.id,
          anchorId: tAnchor ? tAnchor.id : null,
          targetSegIndex: th.segIndex, targetT: th.t,
          traverseId: th.traverse.id, traverseSegIndex: th.segIndex, traverseT: th.t,
          direction: 'down', prevState: player.state
        });
        toast(player, 'Takılgeçe geçiş: önce uzun ve kısa göbek bağlarını takılgeçe bağla.');
        return;
      }
    }

    // Mode switch Desandör <-> Cumar.
    if (input.modeSwitchPressed) {
      if (player.state === STATE.RAPPEL_STOP) {
        player.state = STATE.ASCEND_FROG;
        sfx('playCarabiner'); sfx('playAscendClick');
        toast(player, 'Geçiş: Cumar Tırmanış');
      } else {
        player.state = STATE.RAPPEL_STOP;
        sfx('playCarabiner');
        toast(player, 'Geçiş: Desandör ↔ Cumar');
      }
    }

    // Detach (R), with Shift+R intentional leap.
    if (input.ropePressed) {
      if (input.shift) {
        detachFromRope(world, player, true);
        return;
      }
      // Pitch-head exit: at the top Y-Belay, step onto the side ledge, never drop.
      if (player.segIndex === 0 && player.ropeT <= 0.14 && rope.anchors && rope.anchors[0]) {
        var headA = rope.anchors[0];
        var headSpot = null;
        var headOffsets = [-16, 16, -24, 24, -32, 32];
        for (var ho = 0; ho < headOffsets.length && !headSpot; ho++) {
          headSpot = findFloorSpotNear(world, player.w, player.h,
            headA.x + headOffsets[ho], headA.y, 48);
        }
        if (headSpot) {
          player.x = headSpot.x; player.y = headSpot.y;
          player.ropeId = null;
          player.swingAngle = 0; player.swingVel = 0;
          player.cowstailAnchorId = null;
          player.vx = 0; player.vy = 0;
          player.state = STATE.GROUND;
          player.onGround = false;
          player.coyoteTimer = 0;
          player.fallStartY = player.y;
          sfx('playCarabiner');
          toast(player, 'Kuyu başına güvenli balkona çıktın.');
          return;
        }
      }
      if (canDetachSafely(world, player, rope)) {
        detachFromRope(world, player, false);
        return;
      }
      toast(player, 'Boşluktasın! İpten çıkmak için sağlam bir çıkıntıya veya tabana ulaş (veya Shift+R ile atla).', 'warn');
      sfx('playWarn');
      return;
    }

    // Pendulum swing: A/D torque + damped gravity pendulum, wall-clamped.
    var torque = 0;
    if (input.left) { torque -= 1; player.facing = -1; }
    if (input.right) { torque += 1; player.facing = 1; }
    var L = Math.max(10, PENDULUM_LEN);
    var angAcc = -(CONFIG.GRAVITY / (L * 9)) * Math.sin(player.swingAngle)
                 - 0.55 * player.swingVel
                 + torque * (CONFIG.SWING_FORCE / 130) * 1.9;
    player.swingVel += angAcc * dt;
    player.swingVel = clamp(player.swingVel, -2.6, 2.6);
    player.swingAngle += player.swingVel * dt;
    player.swingAngle = clamp(player.swingAngle, -1.15, 1.15);

    var segLen = segLength(rope, player.segIndex);
    var deltaT = 0;
    var moving = false;
    var fastDescend = false;

    if (player.state === STATE.RAPPEL_STOP) {
      player.overheat = clamp(player.overheat - 16 * dt, 0, 100);
      if (input.down) {
        fastDescend = !!input.shift;
        var sp = fastDescend ? CONFIG.RAPPEL_FAST_SPEED : CONFIG.RAPPEL_SPEED;
        deltaT = (sp * dt) / segLen;
        moving = true;
        if (fastDescend) {
          player.overheat = clamp(player.overheat + 26 * dt, 0, 100);
          if (player.overheat > 85 && player.overheatToastTimer <= 0) {
            toast(player, 'Desandör ısındı! Yavaşla', 'warn');
            sfx('playWarn');
            player.overheatToastTimer = 3;
          }
        }
        player.rappelSoundTimer -= dt;
        if (player.rappelSoundTimer <= 0) {
          sfx('playRappelTick', fastDescend);
          player.rappelSoundTimer = fastDescend ? 0.11 : 0.20;
        }
      } else {
        player.rappelSoundTimer = 0;
      }
      player.stamina += 7 * dt; // resting brake-locked on rope
    } else { // ASCEND_FROG
      if (input.up) {
        var climb = player.stamina > 0 ? CONFIG.FROG_CLIMB_SPEED : CONFIG.FROG_CLIMB_SPEED * 0.35;
        deltaT = -(climb * dt) / segLen;
        moving = true;
        player.frogCycle += dt * 2.2;
        player.stamina -= 4.2 * dt;
        player.ratchetTimer -= dt;
        if (player.ratchetTimer <= 0) {
          sfx('playAscendClick');
          player.ratchetTimer = 0.17;
        }
      } else {
        player.ratchetTimer = 0;
        player.stamina += 9 * dt; // Croll holds weight while you rest
      }
      // Cumar sit-up pump in rhythm (Space).
      if (input.jumpPressed) {
        deltaT -= (CONFIG.FROG_PUMP_BOOST * 0.45) / segLen;
        moving = true;
        player.frogCycle += 0.8;
        player.stamina -= 1;
        sfx('playAscendClick');
        sfx('playJump');
      }
    }

    if (deltaT !== 0) {
      player.ropeT = clamp(player.ropeT + deltaT, 0, 1);
    }
    player.animTimer += dt * (moving ? 1.4 : 0.4);

    // Rub-point abrasion on hazard-adjacent segments.
    var a0 = rope.anchors[player.segIndex], a1 = rope.anchors[player.segIndex + 1];
    var hazard = (a0 && a0.rubHazard) || (a1 && a1.rubHazard);
    var swingingHard = Math.abs(player.swingVel) > 0.9 || Math.abs(player.swingAngle) > 0.55;
    player.rubWarning = false;
    if (hazard && (fastDescend || swingingHard) && (moving || swingingHard)) {
      if (typeof rope.integrity === 'number') {
        rope.integrity = clamp(rope.integrity - (fastDescend ? 3.4 : 1.8) * dt * (swingingHard ? 1.6 : 1), 0, rope.maxIntegrity || 100);
      }
      player.rubWarning = true;
      if (player.rubToastTimer <= 0) {
        toast(player, 'İp sürtünme noktasında aşınıyor! Yavaşla ve sallanmayı azalt.', 'warn');
        sfx('playWarn');
        player.rubToastTimer = 2.5;
      }
    }

    syncPlayerToRope(world, player);

    // Wall clamp: shrink swing toward the rope line until clear of rock.
    var guard = 0;
    while (guard++ < 6 && rectCollides(world, player.x, player.y, player.w, player.h)) {
      player.swingAngle *= 0.6;
      player.swingVel *= 0.4;
      syncPlayerToRope(world, player);
    }

    checkRopeEnds(world, player, rope, deltaT);
    if (player.state === STATE.MANEUVER) syncPlayerToRope(world, player);
    player.vx = 0; player.vy = 0;
    player.onGround = false;
  }

  function boatNearShore(boat) {
    return boat.x <= boat.minX + 18 || boat.x >= boat.maxX - 18;
  }

  function disembarkBoat(world, player, boat) {
    var westDist = Math.abs(boat.x - boat.minX);
    var eastDist = Math.abs(boat.x - boat.maxX);
    var shoreX = (westDist <= eastDist) ? boat.minX - 16 : boat.maxX + 16;
    var spot = findFloorSpotNear(world, player.w, player.h, shoreX,
      (typeof boat.surfaceY === 'number' ? boat.surfaceY : boat.y), 32);
    if (spot) { player.x = spot.x; player.y = spot.y; }
    else {
      player.x = shoreX - player.w / 2;
      if (typeof boat.surfaceY === 'number') player.y = boat.surfaceY - player.h - 2;
    }
    player.boatId = null;
    player.state = STATE.GROUND;
    player.vx = 0; player.vy = 0;
    player.onGround = false;
    player.coyoteTimer = 0;
    player.fallStartY = player.y;
    sfx('playFootstep', true);
    toast(player, 'Şişme bottan indin — sulu geçiş tamam!');
  }

  function updateBoat(world, player, input, dt) {
    var boat = findBoatById(world, player.boatId);
    if (!boat) {
      player.boatId = null;
      player.state = STATE.GROUND;
      return;
    }
    var dir = 0;
    if (input.left) dir -= 1;
    if (input.right) dir += 1;
    if (dir !== 0) {
      player.facing = dir;
      boat.facing = dir;
    }
    var spd = CONFIG.BOAT_SPEED || 54;
    boat.x = clamp(boat.x + dir * spd * dt, boat.minX, boat.maxX);
    player.animTimer += dt * (dir !== 0 ? 1 : 0.2);
    if (dir !== 0) {
      player.stepTimer -= dt;
      if (player.stepTimer <= 0) {
        sfx('playFootstep', true);
        player.stepTimer = 0.28;
      }
    } else {
      player.stepTimer = 0;
    }
    if (typeof boat.surfaceY === 'number') {
      player.x = boat.x - player.w / 2;
      player.y = boat.surfaceY - player.h - 2;
    }
    player.vx = 0; player.vy = 0;
    player.onGround = false;
    if (input.interactPressed || (input.jumpPressed && boatNearShore(boat))) {
      if (!boatNearShore(boat)) {
        toast(player, 'Kıyıya yaklaş (A/D) ve kıyıda E tuşuyla bottan in!', 'warn');
        sfx('playWarn');
        return;
      }
      disembarkBoat(world, player, boat);
    }
  }

  function updateNearby(world, player) {
    player.nearbyInteractable = null;
    if (player.state === STATE.MANEUVER) return;

    var c = playerCenter(player);

    if (player.state === STATE.BOAT && player.boatId != null) {
      var boatNow = findBoatById(world, player.boatId);
      if (boatNow) {
        var atShore = boatNearShore(boatNow);
        player.nearbyInteractable = {
          kind: 'boat', obj: boatNow, rope: null,
          label: boatNow.name || 'Şişme Bot',
          hint: atShore ? '[E] Bottan İn (Kıyı)' : '[A/D] Kürek Çek — kıyıda [E] in'
        };
        return;
      }
    }

    if (player.state === STATE.TRAVERSE && player.traverseId != null) {
      var trNow = findTraverse(world, player.traverseId);
      var nearVert = closestOnRopes(world, c.x, c.y, true);
      if (nearVert && nearVert.d <= 48) {
        player.nearbyInteractable = {
          kind: 'rope', obj: nearVert.rope, rope: nearVert.rope,
          label: nearVert.rope.name || 'İp',
          hint: '[R] veya [E] Dikey İpe Geç  [A/D] Takılgeçte İlerle'
        };
      } else if (findYHangNear(world, player, 48, false)) {
        var uHeadNow = findYHangNear(world, player, 48, false);
        player.nearbyInteractable = {
          kind: 'anchor', obj: uHeadNow.anchors[0], rope: uHeadNow,
          label: 'Y-Belay (Kuyu Başı)',
          hint: '[E] Y-Belay Kur (Dikey Hat)'
        };
      } else {
        player.nearbyInteractable = {
          kind: 'traverse', obj: trNow, rope: null,
          label: trNow ? trNow.name : 'Takılgeç',
          hint: '[A/D] Takılgeçte İlerle (Uzun+Kısa Göbek Bağı)  [R] Çık'
        };
      }
      return;
    }

    if (player.ropeId != null &&
        (player.state === STATE.RAPPEL_STOP || player.state === STATE.ASCEND_FROG)) {
      var ropeNow = findRope(world, player.ropeId);
      var nearTr = closestOnTraverses(world, c.x, c.y);
      if (nearTr && nearTr.d <= 48) {
        player.nearbyInteractable = {
          kind: 'traverse', obj: nearTr.traverse, rope: ropeNow,
          label: nearTr.traverse.name || 'Takılgeç',
          hint: '[E] Takılgeçe Geç (Yatay Hat)  [Q] Desandör/Cumar'
        };
      } else {
        player.nearbyInteractable = {
          kind: 'rope', obj: ropeNow, rope: ropeNow,
          label: ropeNow ? ropeNow.name : 'İp',
          hint: '[Q] Desandör/Cumar  [R] İpten çık  [A/D] Sarkaç'
        };
      }
      return;
    }

    var survey = findSurveyNear(world, player, 24);
    if (survey) {
      player.nearbyInteractable = {
        kind: 'survey', obj: survey, rope: null,
        label: survey.name || 'Ölçüm noktası',
        hint: '[E] Ölçümü kaydet'
      };
      return;
    }
    var camp = findCampNear(world, player, 28);
    if (camp) {
      player.nearbyInteractable = {
        kind: 'camp', obj: camp, rope: null,
        label: camp.name || 'Kamp',
        hint: '[E] Kampta dinlen (Pil %100 yenile)'
      };
      return;
    }
    var boatNear = findBoatNear(world, player, 44);
    if (boatNear) {
      player.nearbyInteractable = {
        kind: 'boat', obj: boatNear, rope: null,
        label: boatNear.name || 'Şişme Bot',
        hint: '[E] Şişme Bota Bin (Sulu Geçiş)'
      };
      return;
    }
    var unrigged = findYHangNear(world, player, 34, false);
    if (unrigged) {
      var head = unrigged.anchors[0];
      player.nearbyInteractable = {
        kind: 'anchor', obj: head, rope: unrigged,
        label: 'Y-Belay (Kuyu Başı)',
        hint: '[E] Y-Belay kur'
      };
      return;
    }
    var hit = closestOnRopes(world, c.x, c.y, true);
    if (hit && hit.d <= 34) {
      player.nearbyInteractable = {
        kind: 'rope', obj: hit.rope, rope: hit.rope,
        label: hit.rope.name || 'İp',
        hint: '[R] İpe bağlan'
      };
      return;
    }
    var trHit = closestOnTraverses(world, c.x, c.y);
    if (trHit && trHit.d <= 34) {
      player.nearbyInteractable = {
        kind: 'traverse', obj: trHit.traverse, rope: null,
        label: trHit.traverse.name || 'Takılgeç',
        hint: '[R] Takılgeçe bağlan (Uzun+Kısa Göbek Bağı)'
      };
    }
  }

  var LAMP_ORDER = [LAMP_MODE.LOW, LAMP_MODE.HIGH, LAMP_MODE.SPOT, LAMP_MODE.OFF];
  var LAMP_DRAIN = { LOW: 0.14, HIGH: 0.30, SPOT: 0.48, OFF: 0 };

  function updateLampAndMeters(world, player, input, dt) {
    if (input.lampPressed) {
      var idx = 0;
      for (var li = 0; li < LAMP_ORDER.length; li++) {
        if (LAMP_ORDER[li] === player.lampMode) { idx = li; break; }
      }
      player.lampMode = LAMP_ORDER[(idx + 1) % LAMP_ORDER.length];
      sfx('playLampToggle');
    }
    var drain = LAMP_DRAIN[player.lampMode] || 0;
    var prevBattery = player.battery;
    player.battery = clamp(player.battery - drain * dt, 0, 100);
    if (prevBattery > 35 && player.battery <= 35 && !player.batteryWarn35) {
      player.batteryWarn35 = true;
      toast(player, 'Kafa lambası pili azalıyor — ışık zayıflıyor, kampta yenileyebilirsin.', 'warn');
    }
    if (prevBattery > 15 && player.battery <= 15 && !player.batteryWarn15) {
      player.batteryWarn15 = true;
      toast(player, 'Pil çok düşük! Kampa (gri tarp çadır) dönüp pilleri yenile.', 'warn');
    }
    player.stamina = clamp(player.stamina, 0, 100);
    player.overheat = clamp(player.overheat, 0, 100);
  }

  function normalizeInput(input) {
    var i = input || {};
    return {
      left: !!i.left, right: !!i.right, up: !!i.up, down: !!i.down,
      jump: !!i.jump, shift: !!i.shift,
      jumpPressed: !!i.jumpPressed, interactPressed: !!i.interactPressed,
      ropePressed: !!i.ropePressed, modeSwitchPressed: !!i.modeSwitchPressed,
      lampPressed: !!i.lampPressed,
      step1Pressed: !!i.step1Pressed, step2Pressed: !!i.step2Pressed,
      step3Pressed: !!i.step3Pressed, step4Pressed: !!i.step4Pressed,
      step5Pressed: !!i.step5Pressed,
      escapePressed: !!i.escapePressed, escape: !!i.escape
    };
  }

  function update(world, player, input, dt) {
    if (!world || !player) return;
    var step = (typeof dt === 'number' && dt > 0) ? Math.min(dt, 0.05) : 0.016;
    var inp = normalizeInput(input);
    if (!player.events) player.events = [];
    if (!player.stats) {
      player.stats = { maxDepthM: 0, maneuversCompleted: 0, ropesRigged: 0, fallsCaught: 0, elapsedSec: 0, surveysDone: 0 };
    }
    player.stats.elapsedSec += step;
    if (typeof player.coyoteTimer !== 'number') player.coyoteTimer = 0;
    if (typeof player.warnTimer !== 'number') player.warnTimer = 0;
    if (typeof player.rubToastTimer !== 'number') player.rubToastTimer = 0;
    if (typeof player.overheatToastTimer !== 'number') player.overheatToastTimer = 0;
    if (typeof player.ratchetTimer !== 'number') player.ratchetTimer = 0;
    player.warnTimer -= step;
    player.rubToastTimer -= step;
    player.overheatToastTimer -= step;

    updateLampAndMeters(world, player, inp, step);

    if (player.state === STATE.MANEUVER) {
      updateManeuver(world, player, inp);
    } else if (player.state === STATE.RAPPEL_STOP || player.state === STATE.ASCEND_FROG) {
      updateRope(world, player, inp, step);
    } else if (player.state === STATE.TRAVERSE) {
      updateTraverse(world, player, inp, step);
    } else if (player.state === STATE.BOAT) {
      updateBoat(world, player, inp, step);
    } else {
      if (player.state !== STATE.GROUND && player.state !== STATE.CRAWL && player.state !== STATE.FALLING) {
        player.state = STATE.GROUND;
      }
      updateGround(world, player, inp, step);
    }

    // Waterfall overlap + chill drain (why Deviations matter).
    player.inWaterfall = rectOverlapsTile(world, player.x, player.y, player.w, player.h, TILE.WATERFALL);
    if (player.inWaterfall) player.stamina = clamp(player.stamina - 5 * step, 0, 100);

    // Fog-of-war reveal around the lamp.
    var CD = CaveSRT.CaveData;
    if (CD && typeof CD.revealAround === 'function') {
      try {
        var cc = getPlayerWorldPos(world, player);
        CD.revealAround(world, cc.x, cc.y, lampRadiusTiles(player));
      } catch (e) { /* fog is cosmetic to physics */ }
    }

    // Depth record (meters below spawn pitch).
    var ts2 = tileSize(world);
    var spawnY = world.spawn ? world.spawn.y : 0;
    var depthM = Math.max(0, ((player.y - spawnY) / ts2) * (CONFIG.METERS_PER_TILE || 2.5));
    if (depthM > player.stats.maxDepthM) player.stats.maxDepthM = depthM;

    updateNearby(world, player);
  }

  CaveSRT.SRTPhysics = {
    createPlayer: createPlayer,
    update: update,
    getPlayerWorldPos: getPlayerWorldPos,
    getRopeGeometry: getRopeGeometry,
    respawnAtCheckpoint: respawnAtCheckpoint
  };
})();
