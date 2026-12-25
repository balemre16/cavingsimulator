/**
 * DERİN KUYU — Renderer: camera, parallax cave background, tiles, SRT ropes,
 * dynamic headlamp darkness lighting, particles, minimap & full survey map.
 * Attaches `window.CaveSRT.Renderer`.
 * NOTE: SRTPhysics.syncPlayerToRope already writes the pendulum offset into
 * player.x/player.y (and getPlayerWorldPos returns that same center), so the
 * caver is drawn at player.x/player.y with NO extra pendulum offset here.
 */
(function () {
  var CaveSRT = (window.CaveSRT = window.CaveSRT || {});
  var TILE = CaveSRT.TILE;
  var STATE = CaveSRT.STATE;
  var LAMP_MODE = CaveSRT.LAMP_MODE;
  var PALETTE = CaveSRT.PALETTE;
  var VIEW_W = 384, VIEW_H = 216, TS = 16;

  var canvas = null, ctx = null;
  var lightCanvas = null, lightCtx = null;
  var particles = [];
  var camera = { x: 0, y: 0 };
  var cameraInit = false;
  var dropState = {}; // per ambientDrops index: {y, wait}

  function clamp(v, lo, hi) { return v < lo ? lo : (v > hi ? hi : v); }

  function hash2(a, b) {
    var h = ((a * 73856093) ^ (b * 19349663)) >>> 0;
    return h;
  }

  function playerWorldPos(world, player) {
    var P = CaveSRT.SRTPhysics;
    if (P && typeof P.getPlayerWorldPos === 'function') {
      try { return P.getPlayerWorldPos(world, player); } catch (e) { /* fall through */ }
    }
    return { x: player.x + (player.w || 10) / 2, y: player.y + (player.h || 15) / 2 };
  }

  function tileAt(world, col, row) {
    var CD = CaveSRT.CaveData;
    if (CD && typeof CD.getTileAt === 'function') return CD.getTileAt(world, col, row);
    if (!world || !world.grid || row < 0 || row >= world.grid.length) return TILE.ROCK;
    var r = world.grid[row];
    if (!r || col < 0 || col >= r.length) return TILE.ROCK;
    return r[col];
  }

  function isSolidOrWater(world, px, py) {
    var id = tileAt(world, Math.floor(px / TS), Math.floor(py / TS));
    return id === TILE.ROCK || id === TILE.FLOWSTONE || id === TILE.RUB_ROCK || id === TILE.WATER;
  }

  function init(cv) {
    canvas = cv;
    if (!canvas) return;
    canvas.width = VIEW_W;
    canvas.height = VIEW_H;
    ctx = canvas.getContext('2d');
    if (ctx) ctx.imageSmoothingEnabled = false;
    if (typeof document !== 'undefined' && document.createElement) {
      lightCanvas = document.createElement('canvas');
      lightCanvas.width = VIEW_W;
      lightCanvas.height = VIEW_H;
      lightCtx = lightCanvas.getContext('2d');
      if (lightCtx) lightCtx.imageSmoothingEnabled = false;
    }
    particles = [];
    dropState = {};
    camera.x = 0; camera.y = 0;
    cameraInit = false;
  }

  // ---- particles (world space) ----

  var PARTICLE_DEFS = {
    dust:   { colors: ['#9aa5b5', '#6e7b94', '#c8d2de'], speed: 26, up: -18, grav: 30, life: [0.35, 0.7], size: 2 },
    splash: { colors: ['#84e3f2', '#2a85a8', '#dff2ff'], speed: 42, up: -42, grav: 150, life: [0.25, 0.55], size: 2 },
    spark:  { colors: ['#4de1d6', '#c4fff9', '#f5b942'], speed: 34, up: -22, grav: 12, life: [0.4, 0.9], size: 2 },
    scan:   { colors: ['#4de1d6', '#35e0b0', '#ffffff'], speed: 60, up: -10, grav: -6, life: [0.5, 1.1], size: 2 }
  };

  function spawnParticles(x, y, kind, count) {
    var def = PARTICLE_DEFS[kind] || PARTICLE_DEFS.dust;
    var n = Math.max(1, Math.min(60, count || 8));
    for (var i = 0; i < n; i++) {
      var ang = Math.random() * Math.PI * 2;
      var sp = def.speed * (0.3 + Math.random() * 0.9);
      particles.push({
        x: x, y: y,
        vx: Math.cos(ang) * sp,
        vy: Math.sin(ang) * sp * 0.6 + def.up * (0.4 + Math.random() * 0.6),
        grav: def.grav,
        life: 0,
        maxLife: def.life[0] + Math.random() * (def.life[1] - def.life[0]),
        size: def.size,
        color: def.colors[i % def.colors.length],
        kind: kind
      });
    }
    if (particles.length > 320) particles.splice(0, particles.length - 320);
  }

  function updateParticles(dt) {
    for (var i = particles.length - 1; i >= 0; i--) {
      var p = particles[i];
      p.life += dt;
      if (p.life >= p.maxLife) { particles.splice(i, 1); continue; }
      p.vy += p.grav * dt;
      p.x += p.vx * dt;
      p.y += p.vy * dt;
      p.vx *= Math.max(0, 1 - 0.6 * dt);
    }
  }

  function drawParticles(c) {
    for (var i = 0; i < particles.length; i++) {
      var p = particles[i];
      var fade = 1 - p.life / p.maxLife;
      c.globalAlpha = clamp(fade, 0, 1);
      c.fillStyle = p.color;
      var s = p.kind === 'scan' ? 2 : p.size;
      c.fillRect(Math.round(p.x - s / 2), Math.round(p.y - s / 2), s, s);
      if (p.kind === 'scan') {
        c.fillStyle = '#ffffff';
        c.fillRect(Math.round(p.x), Math.round(p.y), 1, 1);
      }
    }
    c.globalAlpha = 1;
  }

  // ---- camera ----

  function updateCamera(world, player, dt) {
    var pos = playerWorldPos(world, player);
    var cols = world.cols || 120, rows = world.rows || 96;
    var maxX = Math.max(0, cols * TS - VIEW_W);
    var maxY = Math.max(0, rows * TS - VIEW_H);
    var facing = player.facing === -1 ? -1 : 1;
    var tx = clamp(pos.x - VIEW_W / 2 + facing * 20, 0, maxX);
    var ty = clamp(pos.y - VIEW_H / 2, 0, maxY);
    if (!cameraInit) {
      camera.x = tx; camera.y = ty; cameraInit = true;
    } else {
      var k = 1 - Math.exp(-6 * Math.max(0, dt));
      camera.x += (tx - camera.x) * k;
      camera.y += (ty - camera.y) * k;
    }
    camera.x = clamp(Math.round(camera.x), 0, maxX);
    camera.y = clamp(Math.round(camera.y), 0, maxY);
    return pos;
  }

  // ---- parallax background ----

  function drawParallax(c, world, playerPos, time) {
    c.fillStyle = PALETTE.bgDark;
    c.fillRect(0, 0, VIEW_W, VIEW_H);
    var zone = null;
    var CD = CaveSRT.CaveData;
    if (CD && typeof CD.getZoneAt === 'function') {
      try { zone = CD.getZoneAt(world, playerPos.x, playerPos.y); } catch (e) { zone = null; }
    }
    // Deep cavern backdrop tinted slightly by the zone's ambient color.
    c.fillStyle = PALETTE.bgCaveFar;
    c.fillRect(0, 0, VIEW_W, VIEW_H);
    if (zone && zone.ambientColor) {
      c.globalAlpha = 0.35;
      c.fillStyle = zone.ambientColor;
      c.fillRect(0, 0, VIEW_W, VIEW_H);
      c.globalAlpha = 1;
    }
    // Two subtle parallax layers of distant limestone pillars/silhouettes.
    var layers = [
      { factor: 0.25, spacing: 96, color: PALETTE.bgCaveFar, alpha: 0.9, seed: 11 },
      { factor: 0.5, spacing: 64, color: PALETTE.bgCaveMid, alpha: 0.55, seed: 37 }
    ];
    for (var li = 0; li < layers.length; li++) {
      var L = layers[li];
      var off = -(camera.x * L.factor) % L.spacing;
      if (off > 0) off -= L.spacing;
      c.globalAlpha = L.alpha;
      c.fillStyle = L.color;
      for (var x = off - L.spacing; x < VIEW_W + L.spacing; x += L.spacing) {
        var idx = Math.round((x + camera.x * L.factor) / L.spacing);
        var h = hash2(idx, L.seed);
        var wdt = 18 + (h % 26);
        var topH = 30 + (h % 60);
        var botH = 20 + ((h >> 5) % 50);
        var px = Math.round(x);
        c.fillRect(px, 0, wdt, topH);                       // hanging pillar top
        c.fillRect(px + 3, 0, Math.max(4, wdt - 6), topH + 8);
        c.fillRect(px, VIEW_H - botH, wdt, botH);           // rising pillar bottom
        c.fillRect(px + 3, VIEW_H - botH - 8, Math.max(4, wdt - 6), botH + 8);
      }
      c.globalAlpha = 1;
    }
    // Faint far stalactite silhouettes along the top edge (slowest layer).
    c.globalAlpha = 0.25;
    c.fillStyle = PALETTE.bgCaveMid;
    var off2 = -(camera.x * 0.15) % 48;
    if (off2 > 0) off2 -= 48;
    for (var sx = off2 - 48; sx < VIEW_W + 48; sx += 48) {
      var idx2 = Math.round((sx + camera.x * 0.15) / 48);
      var hh = 14 + (hash2(idx2, 91) % 26);
      c.beginPath();
      c.moveTo(Math.round(sx), 0);
      c.lineTo(Math.round(sx) + 10, 0);
      c.lineTo(Math.round(sx) + 5, hh);
      c.closePath();
      c.fill();
    }
    c.globalAlpha = 1;
  }

  // ---- ambient water drops ----

  function updateAndDrawDrops(c, world, dt, time) {
    if (!world.ambientDrops) return;
    var CD = CaveSRT.CaveData;
    for (var i = 0; i < world.ambientDrops.length; i++) {
      var d = world.ambientDrops[i];
      var st = dropState[i];
      if (!st) { st = dropState[i] = { y: d.y, wait: (d.phase || 0) * 2 }; }
      // Only bother near the viewport.
      if (d.x < camera.x - 40 || d.x > camera.x + VIEW_W + 40 ||
          d.y < camera.y - 80 || d.y > camera.y + VIEW_H + 80) continue;
      if (st.wait > 0) {
        st.wait -= dt;
        // droplet forming at the ceiling tip
        if (st.wait <= 0.3) {
          c.fillStyle = '#84e3f2';
          c.fillRect(Math.round(d.x - camera.x), Math.round(d.y - camera.y), 2, 2);
        }
        continue;
      }
      var fallSpeed = (d.speed || 24) * 3.2;
      st.y += fallSpeed * dt;
      var hitSolid = isSolidOrWater(world, d.x, st.y + 2);
      if (hitSolid || st.y > d.y + 320) {
        spawnParticles(d.x, Math.min(st.y, d.y + 320), 'splash', 3);
        st.y = d.y;
        st.wait = 0.4 + ((d.phase || 0) * 1.6) + Math.random() * 0.5;
        continue;
      }
      var sy = Math.round(st.y - camera.y);
      c.fillStyle = '#2a85a8';
      c.fillRect(Math.round(d.x - camera.x), sy, 2, 3);
      c.fillStyle = '#84e3f2';
      c.fillRect(Math.round(d.x - camera.x), sy, 1, 1);
    }
  }

  // ---- ropes & anchors (drawn in world space) ----

  function findAnchorById(world, anchorId) {
    if (!world.ropes) return null;
    for (var i = 0; i < world.ropes.length; i++) {
      var anchors = world.ropes[i].anchors || [];
      for (var j = 0; j < anchors.length; j++) {
        if (anchors[j].id === anchorId) return anchors[j];
      }
    }
    return null;
  }

  function isNearbyAnchor(player, anchor) {
    if (!anchor) return false;
    if (player.cowstailAnchorId && player.cowstailAnchorId === anchor.id) return true;
    if (player.activeManeuver && player.activeManeuver.anchorId === anchor.id) return true;
    var ni = player.nearbyInteractable;
    if (ni && ni.obj && ni.obj.id === anchor.id) return true;
    return false;
  }

  function drawPolyline(c, pts, color, width, dashGap) {
    if (!pts || pts.length < 2) return;
    c.strokeStyle = color;
    c.lineWidth = width;
    c.lineCap = 'square';
    c.lineJoin = 'miter';
    c.beginPath();
    c.moveTo(Math.round(pts[0].x), Math.round(pts[0].y));
    for (var i = 1; i < pts.length; i++) {
      c.lineTo(Math.round(pts[i].x), Math.round(pts[i].y));
    }
    c.stroke();
  }

  function drawRopes(c, world, player, playerPos, time) {
    var PixelArt = CaveSRT.PixelArt;
    var ropes = world.ropes || [];
    for (var ri = 0; ri < ropes.length; ri++) {
      var rope = ropes[ri];
      if (!rope.anchors || !rope.anchors.length) continue;
      // Skip ropes far outside the viewport.
      var mid = rope.anchors[0];
      var anyVisible = false;
      for (var vi = 0; vi < rope.anchors.length; vi++) {
        var a = rope.anchors[vi];
        if (a.x >= camera.x - 80 && a.x <= camera.x + VIEW_W + 80 &&
            a.y >= camera.y - 80 && a.y <= camera.y + VIEW_H + 80) { anyVisible = true; break; }
      }
      if (!anyVisible) continue;

      if (rope.rigged === false) {
        // Dashed faint guide below the Y-hang anchor: unrigged pitch head.
        var head = rope.anchors[0];
        c.save();
        c.globalAlpha = 0.38;
        c.strokeStyle = PALETTE.ropeShadow;
        c.lineWidth = 2;
        c.setLineDash([4, 4]);
        c.beginPath();
        c.moveTo(Math.round(head.x), Math.round(head.y + 10));
        c.lineTo(Math.round(head.x), Math.round(head.y + 58));
        c.stroke();
        c.setLineDash([]);
        c.restore();
      } else {
        var pts = null;
        var P = CaveSRT.SRTPhysics;
        if (P && typeof P.getRopeGeometry === 'function') {
          try { pts = P.getRopeGeometry(world, rope, player); } catch (e) { pts = null; }
        }
        if (!pts || pts.length < 2) {
          pts = rope.anchors.map(function (a) { return { x: a.x, y: a.y }; });
        }
        var damaged = typeof rope.integrity === 'number' && rope.integrity < 60;
        // 1px shadow edge first, then the crisp 2px main line.
        var shadowPts = pts.map(function (p) { return { x: p.x + 1, y: p.y + 1 }; });
        drawPolyline(c, shadowPts, PALETTE.ropeShadow, 2);
        if (damaged) {
          // Reddish tint on alternating segments when the rope is frayed.
          for (var si = 0; si < pts.length - 1; si++) {
            var segColor = (si % 2 === 0) ? PALETTE.ropeFray : PALETTE.ropeMain;
            drawPolyline(c, [pts[si], pts[si + 1]], segColor, 2);
          }
        } else {
          drawPolyline(c, pts, PALETTE.ropeMain, 2);
        }
        // 1px bright highlight along the top edge.
        if (pts.length >= 2) {
          c.save();
          c.globalAlpha = 0.6;
          drawPolyline(c, pts.map(function (p) { return { x: p.x, y: p.y - 1 }; }), '#fffbe8', 1);
          c.restore();
        }
      }
      // Every anchor along the rope.
      if (PixelArt && PixelArt.drawAnchor) {
        for (var ai = 0; ai < rope.anchors.length; ai++) {
          PixelArt.drawAnchor(c, rope.anchors[ai], isNearbyAnchor(player, rope.anchors[ai]), time);
        }
      }
    }
    // Cowstail lanyard: bright orange/cyan pixel line harness -> anchor.
    if (player.cowstailAnchorId) {
      var ca = findAnchorById(world, player.cowstailAnchorId);
      if (ca) {
        var hx = playerPos.x, hy = playerPos.y + 2;
        var mx = (hx + ca.x) / 2, my = Math.max(hy, ca.y) + 6;
        c.save();
        c.strokeStyle = PALETTE.gearOrange;
        c.lineWidth = 2;
        c.beginPath();
        c.moveTo(Math.round(hx), Math.round(hy));
        c.lineTo(Math.round(mx), Math.round(my));
        c.lineTo(Math.round(ca.x), Math.round(ca.y));
        c.stroke();
        c.globalAlpha = 0.75;
        c.strokeStyle = PALETTE.gearCyan;
        c.lineWidth = 1;
        c.beginPath();
        c.moveTo(Math.round(hx), Math.round(hy - 1));
        c.lineTo(Math.round(mx), Math.round(my - 1));
        c.lineTo(Math.round(ca.x), Math.round(ca.y - 1));
        c.stroke();
        c.restore();
      }
    }
  }

  function traversePoint(tr, segIndex, t) {
    var CD = CaveSRT.CaveData;
    if (CD && typeof CD.getTraversePointAt === 'function' && tr) {
      try {
        var p = CD.getTraversePointAt(tr, segIndex, t);
        if (p && typeof p.x === 'number' && typeof p.y === 'number') return { x: p.x, y: p.y };
      } catch (e) { /* fall through */ }
    }
    if (!tr || !tr.anchors) return { x: 0, y: 0 };
    var a = tr.anchors[segIndex], b = tr.anchors[segIndex + 1];
    if (!a) return { x: 0, y: 0 };
    if (!b) return { x: a.x, y: a.y };
    return { x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t + Math.sin(t * Math.PI) * 5 };
  }

  function drawTraverses(c, world, player, playerPos, time) {
    var PixelArt = CaveSRT.PixelArt;
    var traverses = world.traverses || [];
    for (var ti = 0; ti < traverses.length; ti++) {
      var tr = traverses[ti];
      if (!tr.anchors || tr.anchors.length < 2) continue;
      var anyVisible = false;
      for (var vi = 0; vi < tr.anchors.length; vi++) {
        var va = tr.anchors[vi];
        if (va.x >= camera.x - 80 && va.x <= camera.x + VIEW_W + 80 && va.y >= camera.y - 80 && va.y <= camera.y + VIEW_H + 80) { anyVisible = true; break; }
      }
      if (!anyVisible) continue;
      for (var si = 0; si < tr.anchors.length - 1; si++) {
        var pts = [];
        for (var k = 0; k <= 12; k++) pts.push(traversePoint(tr, si, k / 12));
        drawPolyline(c, pts.map(function (p) { return { x: p.x + 1, y: p.y + 1 }; }), '#6c8c99', 2);
        drawPolyline(c, pts, '#d8e8ec', 2);
      }
      if (PixelArt && PixelArt.drawAnchor) {
        for (var ai = 0; ai < tr.anchors.length; ai++) {
          PixelArt.drawAnchor(c, tr.anchors[ai], isNearbyAnchor(player, tr.anchors[ai]), time);
        }
      }
    }
  }

  // ---- lighting ----

  function lampPreset(player) {
    var mode = player.lampMode || LAMP_MODE.HIGH;
    if (mode === LAMP_MODE.LOW) return { radius: 34, coneLen: 95, halfAngle: 0.42, coneAlpha: 0.95 };
    if (mode === LAMP_MODE.SPOT) return { radius: 26, coneLen: 215, halfAngle: 0.24, coneAlpha: 0.98 };
    if (mode === LAMP_MODE.OFF) return { radius: 24, coneLen: 0, halfAngle: 0, coneAlpha: 0 };
    return { radius: 44, coneLen: 148, halfAngle: 0.50, coneAlpha: 0.97 }; // HIGH
  }

  function coneAngle(player) {
    var facing = player.facing === -1 ? -1 : 1;
    var base = facing > 0 ? 0 : Math.PI;
    var tilt = 0;
    if (player.state === STATE.RAPPEL_STOP) tilt = 0.22;       // slightly down
    else if (player.state === STATE.ASCEND_FROG) tilt = -0.18; // up
    else tilt = 0.06;
    // Canvas y grows downward: for a left-facing cone, a downward tilt
    // subtracts from PI and an upward tilt adds to PI.
    return facing > 0 ? base + tilt : base - tilt;
  }

  function carveGlow(lc, sx, sy, radius, strength) {
    var g = lc.createRadialGradient(sx, sy, 0, sx, sy, radius);
    g.addColorStop(0, 'rgba(0,0,0,' + strength + ')');
    g.addColorStop(0.55, 'rgba(0,0,0,' + (strength * 0.55) + ')');
    g.addColorStop(1, 'rgba(0,0,0,0)');
    lc.fillStyle = g;
    lc.fillRect(sx - radius, sy - radius, radius * 2, radius * 2);
  }

  function carveCone(lc, ox, oy, angle, length, halfAngle, strength) {
    var g = lc.createRadialGradient(ox, oy, 0, ox, oy, length);
    g.addColorStop(0, 'rgba(0,0,0,' + strength + ')');
    g.addColorStop(0.6, 'rgba(0,0,0,' + (strength * 0.7) + ')');
    g.addColorStop(1, 'rgba(0,0,0,0)');
    lc.fillStyle = g;
    lc.beginPath();
    lc.moveTo(ox, oy);
    lc.arc(ox, oy, length, angle - halfAngle, angle + halfAngle);
    lc.closePath();
    lc.fill();
  }

  function drawLighting(c, world, player, playerPos, time) {
    if (!lightCanvas || !lightCtx) return;
    var lc = lightCtx;
    lc.setTransform(1, 0, 0, 1, 0, 0);
    lc.globalCompositeOperation = 'source-over';
    lc.clearRect(0, 0, VIEW_W, VIEW_H);
    lc.fillStyle = 'rgba(3, 5, 11, 0.90)';
    lc.fillRect(0, 0, VIEW_W, VIEW_H);
    lc.globalCompositeOperation = 'destination-out';

    var col0 = Math.max(0, Math.floor(camera.x / TS) - 1);
    var col1 = Math.min((world.cols || 120) - 1, Math.floor((camera.x + VIEW_W) / TS) + 1);
    var row0 = Math.max(0, Math.floor(camera.y / TS) - 1);
    var row1 = Math.min((world.rows || 96) - 1, Math.floor((camera.y + VIEW_H) / TS) + 1);
    var crystalCenters = [];
    for (var r = row0; r <= row1; r++) {
      for (var col = col0; col <= col1; col++) {
        var t = tileAt(world, col, r);
        var sx = col * TS + 8 - camera.x, sy = r * TS + 8 - camera.y;
        if (t === TILE.ENTRANCE_LIGHT) carveGlow(lc, sx, sy, 72, 0.85);
        else if (t === TILE.CRYSTAL) {
          var pulse = 0.65 + 0.25 * Math.sin(time * 2.2 + col * 0.7 + r);
          carveGlow(lc, sx, sy, 38, pulse);
          crystalCenters.push({ x: sx, y: sy });
        } else if (t === TILE.BIVOUAC) carveGlow(lc, sx, sy, 46, 0.8);
      }
    }
    // Warm flickering aura around camps (objects), survey pulse beacons.
    var camps = world.camps || [];
    for (var ci = 0; ci < camps.length; ci++) {
      var csx = camps[ci].x - camera.x, csy = camps[ci].y - camera.y;
      if (csx < -80 || csx > VIEW_W + 80 || csy < -80 || csy > VIEW_H + 80) continue;
      var flick = 0.72 + 0.18 * Math.sin(time * 9.3 + ci * 2.1) * Math.sin(time * 3.7 + ci);
      carveGlow(lc, csx, csy, 58, flick);
    }
    var surveys = world.surveys || [];
    for (var si2 = 0; si2 < surveys.length; si2++) {
      var ssx = surveys[si2].x - camera.x, ssy = surveys[si2].y - camera.y - 6;
      if (ssx < -40 || ssx > VIEW_W + 40 || ssy < -40 || ssy > VIEW_H + 40) continue;
      var sp = surveys[si2].scanned ? 0.4 : 0.55 + 0.25 * Math.sin(time * 3.2 + si2);
      carveGlow(lc, ssx, ssy, 27, sp);
    }

    // Player headlamp (continuous gradual battery dimming).
    var batteryPct = clamp((typeof player.battery === 'number' ? player.battery : 100) / 100, 0, 1);
    var dim = 0.34 + 0.66 * Math.pow(batteryPct, 0.72);
    if (batteryPct < 0.25 && batteryPct > 0) dim *= 0.90 + 0.10 * Math.sin(time * 14) * Math.sin(time * 5.1);
    var facing = player.facing === -1 ? -1 : 1;
    var ox = playerPos.x + facing * 4 - camera.x;
    var oy = playerPos.y - 6 - camera.y;
    var dead = (typeof player.battery === 'number' && player.battery <= 0);
    var preset = lampPreset(player);
    var angle = coneAngle(player);
    var beamCenters = [];
    if (dead) {
      var ef = 0.82 + 0.18 * Math.sin(time * 23) * Math.sin(time * 7.3);
      carveGlow(lc, ox, oy, 32, 0.75 * ef);
      carveCone(lc, ox, oy, angle, 65, 0.42, 0.7 * ef);
      beamCenters.push({ x: ox, y: oy, angle: angle, len: 65, half: 0.42 });
    } else if (player.lampMode === LAMP_MODE.OFF) {
      carveGlow(lc, ox, oy, preset.radius, 0.45);
    } else {
      carveGlow(lc, ox, oy, Math.max(10, preset.radius * dim), 0.92 * dim);
      carveCone(lc, ox, oy, angle, preset.coneLen * dim, preset.halfAngle, preset.coneAlpha * dim);
      beamCenters.push({ x: ox, y: oy, angle: angle, len: preset.coneLen * dim, half: preset.halfAngle });
    }
    lc.globalCompositeOperation = 'source-over';
    c.drawImage(lightCanvas, 0, 0);

    // Subtle additive tints: warm beam + cyan crystal glow.
    c.save();
    c.globalCompositeOperation = 'lighter';
    for (var bi = 0; bi < beamCenters.length; bi++) {
      var b = beamCenters[bi];
      c.fillStyle = (batteryPct < 0.25 && batteryPct > 0) ? 'rgba(255, 195, 115, 0.06)' : 'rgba(255, 232, 175, 0.08)';
      c.beginPath();
      c.moveTo(b.x, b.y);
      c.arc(b.x, b.y, b.len, b.angle - b.half, b.angle + b.half);
      c.closePath();
      c.fill();
    }
    c.fillStyle = 'rgba(77, 225, 214, 0.08)';
    for (var cri = 0; cri < crystalCenters.length; cri++) {
      c.beginPath();
      c.arc(crystalCenters[cri].x, crystalCenters[cri].y, 20, 0, Math.PI * 2);
      c.fill();
    }
    c.restore();
  }

  // ---- world-space interaction tag (screen space) ----

  function interactableWorldPos(world, player, playerPos) {
    var ni = player.nearbyInteractable;
    if (!ni) return null;
    var o = ni.obj;
    if (o && typeof o.x === 'number' && typeof o.y === 'number') return { x: o.x, y: o.y, kind: ni.kind };
    return { x: playerPos.x, y: playerPos.y, kind: ni.kind };
  }

  function defaultTagText(interactable) {
    if (!interactable) return '';
    if (interactable.hint) return interactable.hint;
    if (interactable.kind === 'survey') return '[E] Ölçüm Yap';
    if (interactable.kind === 'anchor') return '[E] Y-Belay Kur';
    if (interactable.kind === 'camp') return '[E] Kampta Dinlen (Pil Yenile)';
    if (interactable.kind === 'boat') return '[E] Şişme Bota Bin';
    if (interactable.kind === 'traverse') return '[R] Takılgeçe Bağlan';
    if (interactable.kind === 'rope') return '[R] İpe Bağlan';
    return '[E] Etkileşim';
  }

  function drawInteractTag(c, world, player, playerPos) {
    if (!player.nearbyInteractable || player.state === STATE.MANEUVER) return;
    // On a vertical rope, still show the Takılgeç entry tag near a traverse.
    if ((player.state === STATE.RAPPEL_STOP || player.state === STATE.ASCEND_FROG) &&
        !(player.nearbyInteractable.kind === 'traverse')) return;
    // In the boat, suppress the duplicate tag except the shore-exit hint.
    if (player.state === STATE.BOAT) {
      var boatText = defaultTagText(player.nearbyInteractable);
      if (!(player.nearbyInteractable.kind === 'boat' && boatText.indexOf('Bottan İn') >= 0)) return;
    }
    if (player.state === STATE.TRAVERSE &&
        !(player.nearbyInteractable &&
          (player.nearbyInteractable.kind === 'rope' || player.nearbyInteractable.kind === 'anchor'))) return;
    var pos = interactableWorldPos(world, player, playerPos);
    if (!pos) return;
    var text = defaultTagText(player.nearbyInteractable);
    if (!text) return;
    var sx = pos.x - camera.x;
    var sy = pos.y - camera.y - 26;
    c.save();
    c.font = '8px monospace';
    c.textBaseline = 'middle';
    var tw = Math.ceil(c.measureText(text).width);
    var padX = 6, h = 14;
    var w = tw + padX * 2;
    var x = clamp(Math.round(sx - w / 2), 2, VIEW_W - w - 2);
    var y = clamp(Math.round(sy - h / 2), 2, VIEW_H - h - 2);
    var isRopeKey = text.indexOf('[R]') === 0;
    c.fillStyle = 'rgba(8, 12, 20, 0.92)';
    c.fillRect(x, y, w, h);
    c.strokeStyle = isRopeKey ? '#f5b942' : '#4de1d6';
    c.lineWidth = 1;
    c.strokeRect(x + 0.5, y + 0.5, w - 1, h - 1);
    c.fillStyle = isRopeKey ? '#ffe29a' : '#d9fffb';
    c.fillText(text, x + padX, y + h / 2 + 0.5);
    // small stem toward the target
    c.strokeStyle = isRopeKey ? '#f5b942' : '#4de1d6';
    c.beginPath();
    c.moveTo(Math.round(x + w / 2), y + h);
    c.lineTo(Math.round(sx), Math.round(pos.y - camera.y - 6));
    c.stroke();
    c.restore();
  }

  // ---- corner minimap (74x58, top-right) ----

  function drawMinimap(c, world, player, playerPos, time) {
    var mw = 74, mh = 58;
    var mx = VIEW_W - mw - 6, my = 6;
    var innerX = mx + 2, innerY = my + 2;
    var mapW = mw - 4, mapH = mh - 4; // 70x54
    c.save();
    c.fillStyle = 'rgba(6, 10, 18, 0.82)';
    c.fillRect(mx, my, mw, mh);
    c.strokeStyle = '#2e3b56';
    c.lineWidth = 1;
    c.strokeRect(mx + 0.5, my + 0.5, mw - 1, mh - 1);
    var cols = world.cols || 120, rows = world.rows || 96;
    var step = 2; // 1px per 2 tiles -> 60x48, fits the frame cleanly
    var ox = innerX + Math.floor((mapW - Math.ceil(cols / step)) / 2);
    var oy = innerY + Math.floor((mapH - Math.ceil(rows / step)) / 2);
    for (var r = 0; r < rows; r += step) {
      for (var col = 0; col < cols; col += step) {
        var exploredAny = false;
        var solidAny = false;
        for (var dr = 0; dr < step; dr++) {
          for (var dc = 0; dc < step; dc++) {
            var rr = r + dr, cc = col + dc;
            if (rr < rows && cc < cols && world.explored && world.explored[rr][cc]) {
              exploredAny = true;
              var tid = tileAt(world, cc, rr);
              if (tid === TILE.ROCK || tid === TILE.FLOWSTONE || tid === TILE.RUB_ROCK) solidAny = true;
            }
          }
        }
        if (!exploredAny) continue;
        c.fillStyle = solidAny ? '#3a4254' : '#5b718f';
        c.fillRect(ox + Math.floor(col / step), oy + Math.floor(r / step), 1, 1);
      }
    }
    function toMap(wx, wy) {
      return {
        x: ox + (wx / (cols * TS)) * Math.ceil(cols / step),
        y: oy + (wy / (rows * TS)) * Math.ceil(rows / step)
      };
    }
    // Rigged ropes in beige.
    var ropes = world.ropes || [];
    c.strokeStyle = '#e8e2c5';
    c.lineWidth = 1;
    for (var ri = 0; ri < ropes.length; ri++) {
      if (!ropes[ri].rigged || !ropes[ri].anchors) continue;
      c.beginPath();
      var started = false;
      for (var ai = 0; ai < ropes[ri].anchors.length; ai++) {
        var mp = toMap(ropes[ri].anchors[ai].x, ropes[ri].anchors[ai].y);
        if (!started) { c.moveTo(mp.x, mp.y); started = true; } else c.lineTo(mp.x, mp.y);
      }
      c.stroke();
    }
    // Takılgeç lines in bright cyan-white.
    var traversesM = world.traverses || [];
    c.strokeStyle = '#d9fbff';
    c.lineWidth = 1;
    for (var tm = 0; tm < traversesM.length; tm++) {
      var tans = traversesM[tm].anchors || [];
      if (tans.length < 2) continue;
      c.beginPath();
      for (var ta = 0; ta < tans.length; ta++) {
        var tmp = toMap(tans[ta].x, tans[ta].y);
        if (ta === 0) c.moveTo(tmp.x, tmp.y); else c.lineTo(tmp.x, tmp.y);
      }
      c.stroke();
    }
    // Surveys: unscanned gold (blinking), scanned cyan. Camps green.
    var surveys = world.surveys || [];
    for (var si = 0; si < surveys.length; si++) {
      var sp2 = toMap(surveys[si].x, surveys[si].y);
      if (!surveys[si].scanned && Math.sin(time * 4) < -0.2) continue;
      c.fillStyle = surveys[si].scanned ? '#4de1d6' : '#f5b942';
      c.fillRect(Math.round(sp2.x) - 1, Math.round(sp2.y) - 1, 2, 2);
    }
    var camps = world.camps || [];
    c.fillStyle = '#58d679';
    for (var ci = 0; ci < camps.length; ci++) {
      var cp = toMap(camps[ci].x, camps[ci].y);
      c.fillRect(Math.round(cp.x) - 1, Math.round(cp.y) - 1, 2, 2);
    }
    // Inflatable boats: soft cyan/amber marks.
    var boatsM = world.boats || [];
    for (var bmi = 0; bmi < boatsM.length; bmi++) {
      var bmy = (typeof boatsM[bmi].surfaceY === 'number') ? boatsM[bmi].surfaceY : boatsM[bmi].y;
      var bmx2 = (typeof boatsM[bmi].x === 'number') ? boatsM[bmi].x : boatsM[bmi].spawnX;
      if (typeof bmx2 !== 'number' || typeof bmy !== 'number') continue;
      var bmp = toMap(bmx2, bmy);
      c.fillStyle = '#f5b942';
      c.fillRect(Math.round(bmp.x) - 2, Math.round(bmp.y) - 1, 4, 2);
      c.fillStyle = '#84e3f2';
      c.fillRect(Math.round(bmp.x) - 2, Math.round(bmp.y) - 1, 4, 1);
    }
    // Blinking yellow player dot.
    if (Math.sin(time * 5) > -0.4) {
      var pp = toMap(playerPos.x, playerPos.y);
      c.fillStyle = '#ffe252';
      c.fillRect(Math.round(pp.x) - 1, Math.round(pp.y) - 1, 2, 2);
      c.fillStyle = '#ffffff';
      c.fillRect(Math.round(pp.x), Math.round(pp.y), 1, 1);
    }
    c.restore();
  }

  // ---- full-screen survey map (480x384, 4px per tile) ----

  function drawFullMap(mapCanvas, world, player) {
    if (!mapCanvas || !world) return;
    var mc = mapCanvas.getContext('2d');
    if (!mc) return;
    var W = mapCanvas.width || 480, H = mapCanvas.height || 384;
    var cols = world.cols || 120, rows = world.rows || 96;
    var scale = Math.min(W / cols, H / rows); // 4 for 480x384 over 120x96
    mc.imageSmoothingEnabled = false;
    mc.fillStyle = '#06090f';
    mc.fillRect(0, 0, W, H);
    for (var r = 0; r < rows; r++) {
      for (var col = 0; col < cols; col++) {
        var explored = world.explored && world.explored[r][col];
        var x = Math.round(col * scale), y = Math.round(r * scale);
        var wpx = Math.max(1, Math.round(scale)), hpx = Math.max(1, Math.round(scale));
        if (!explored) {
          mc.fillStyle = '#0a0e16';
          mc.fillRect(x, y, wpx, hpx);
          continue;
        }
        var t = tileAt(world, col, r);
        var color;
        switch (t) {
          case TILE.ROCK: color = ((col + r) % 2 === 0) ? '#3a4254' : '#343d4f'; break;
          case TILE.FLOWSTONE: color = '#8f693e'; break;
          case TILE.RUB_ROCK: color = '#9e5454'; break;
          case TILE.WATER: color = '#2a85a8'; break;
          case TILE.WATERFALL: color = '#84e3f2'; break;
          case TILE.CRYSTAL: color = '#4de1d6'; break;
          case TILE.BIVOUAC: color = '#f2873f'; break;
          case TILE.ENTRANCE_LIGHT: color = '#bfe3ff'; break;
          case TILE.STALACTITE: case TILE.STALAGMITE: color = '#6e7b94'; break;
          default: color = '#151e30'; break; // EMPTY passage
        }
        mc.fillStyle = color;
        mc.fillRect(x, y, wpx, hpx);
      }
    }
    function toPx(wx, wy) { return { x: (wx / TS) * scale, y: (wy / TS) * scale }; }
    // Ropes (beige) + anchors (orange).
    var ropes = world.ropes || [];
    mc.strokeStyle = '#e8e2c5';
    mc.lineWidth = 2;
    for (var ri = 0; ri < ropes.length; ri++) {
      var anchors = ropes[ri].anchors || [];
      if (anchors.length < 2) continue;
      mc.globalAlpha = ropes[ri].rigged ? 1 : 0.45;
      mc.beginPath();
      for (var ai = 0; ai < anchors.length; ai++) {
        var ap = toPx(anchors[ai].x, anchors[ai].y);
        if (ai === 0) mc.moveTo(ap.x, ap.y); else mc.lineTo(ap.x, ap.y);
      }
      mc.stroke();
    }
    mc.globalAlpha = 1;
    mc.fillStyle = '#f2873f';
    for (var rj = 0; rj < ropes.length; rj++) {
      var ans = ropes[rj].anchors || [];
      for (var aj = 0; aj < ans.length; aj++) {
        var pp2 = toPx(ans[aj].x, ans[aj].y);
        mc.fillRect(Math.round(pp2.x) - 2, Math.round(pp2.y) - 2, 4, 4);
      }
    }
    // Takılgeç lines in bright cyan-white.
    var traversesF = world.traverses || [];
    mc.strokeStyle = '#d9fbff';
    mc.lineWidth = 2;
    for (var tf = 0; tf < traversesF.length; tf++) {
      var tfans = traversesF[tf].anchors || [];
      if (tfans.length < 2) continue;
      mc.beginPath();
      for (var tfa = 0; tfa < tfans.length; tfa++) {
        var tfp = toPx(tfans[tfa].x, tfans[tfa].y);
        if (tfa === 0) mc.moveTo(tfp.x, tfp.y); else mc.lineTo(tfp.x, tfp.y);
      }
      mc.stroke();
    }
    mc.fillStyle = '#d9fbff';
    for (var tj = 0; tj < traversesF.length; tj++) {
      var tjans = traversesF[tj].anchors || [];
      for (var tja = 0; tja < tjans.length; tja++) {
        var tjp = toPx(tjans[tja].x, tjans[tja].y);
        mc.fillRect(Math.round(tjp.x) - 2, Math.round(tjp.y) - 2, 4, 4);
      }
    }
    // Camps (green) + surveys (cyan scanned / gold unscanned).
    var camps = world.camps || [];
    mc.fillStyle = '#58d679';
    for (var ci = 0; ci < camps.length; ci++) {
      var cp = toPx(camps[ci].x, camps[ci].y);
      mc.fillRect(Math.round(cp.x) - 3, Math.round(cp.y) - 3, 6, 6);
    }
    var surveys = world.surveys || [];
    for (var si = 0; si < surveys.length; si++) {
      var sp3 = toPx(surveys[si].x, surveys[si].y);
      mc.fillStyle = surveys[si].scanned ? '#4de1d6' : '#f5b942';
      var cx = Math.round(sp3.x), cy = Math.round(sp3.y);
      mc.beginPath();
      mc.moveTo(cx, cy - 4); mc.lineTo(cx + 4, cy); mc.lineTo(cx, cy + 4); mc.lineTo(cx - 4, cy);
      mc.closePath();
      mc.fill();
    }
    // Inflatable boats: soft cyan/amber marks on the full map.
    var boatsF = world.boats || [];
    for (var bfi = 0; bfi < boatsF.length; bfi++) {
      var bfy = (typeof boatsF[bfi].surfaceY === 'number') ? boatsF[bfi].surfaceY : boatsF[bfi].y;
      var bfx = (typeof boatsF[bfi].x === 'number') ? boatsF[bfi].x : boatsF[bfi].spawnX;
      if (typeof bfx !== 'number' || typeof bfy !== 'number') continue;
      var bfp = toPx(bfx, bfy);
      mc.fillStyle = '#f5b942';
      mc.fillRect(Math.round(bfp.x) - 5, Math.round(bfp.y) - 2, 10, 5);
      mc.fillStyle = '#84e3f2';
      mc.fillRect(Math.round(bfp.x) - 5, Math.round(bfp.y) - 2, 10, 2);
    }
    // Zone names.
    var zones = world.zones || [];
    mc.font = '8px monospace';
    mc.textBaseline = 'top';
    for (var zi = 0; zi < zones.length; zi++) {
      var zx = zones[zi].minCol * scale + 4;
      var zy = zones[zi].minRow * scale + 3;
      var label = zones[zi].name || '';
      var tw2 = mc.measureText(label).width;
      mc.fillStyle = 'rgba(6, 10, 18, 0.75)';
      mc.fillRect(zx - 2, zy - 1, tw2 + 5, 11);
      mc.fillStyle = '#cdd9ee';
      mc.fillText(label, zx + 1, zy);
    }
    // Player marker (yellow, blinking outline, facing tick).
    if (player) {
      var pos = playerWorldPos(world, player);
      var pp3 = toPx(pos.x, pos.y);
      var tnow = (typeof performance !== 'undefined' && performance.now) ? performance.now() / 1000 : 0;
      mc.fillStyle = '#ffe252';
      mc.fillRect(Math.round(pp3.x) - 3, Math.round(pp3.y) - 3, 6, 6);
      if (Math.sin(tnow * 5) > 0) {
        mc.strokeStyle = '#ffffff';
        mc.lineWidth = 1;
        mc.strokeRect(Math.round(pp3.x) - 5 + 0.5, Math.round(pp3.y) - 5 + 0.5, 10, 10);
      }
      var f = player.facing === -1 ? -1 : 1;
      mc.strokeStyle = '#ffe252';
      mc.lineWidth = 2;
      mc.beginPath();
      mc.moveTo(Math.round(pp3.x), Math.round(pp3.y));
      mc.lineTo(Math.round(pp3.x) + f * 8, Math.round(pp3.y));
      mc.stroke();
    }
  }

  // ---- main render ----

  function render(world, player, time, dt) {
    if (!ctx || !world || !player) return;
    var t = typeof time === 'number' ? time : 0;
    var step = (typeof dt === 'number' && dt > 0) ? Math.min(dt, 0.05) : 0.016;
    var playerPos = updateCamera(world, player, step);
    var PixelArt = CaveSRT.PixelArt;

    ctx.setTransform(1, 0, 0, 1, 0, 0);
    ctx.imageSmoothingEnabled = false;
    drawParallax(ctx, world, playerPos, t);

    // World space: tiles, ropes, surveys, particles, caver.
    ctx.save();
    ctx.translate(-camera.x, -camera.y);
    var col0 = Math.max(0, Math.floor(camera.x / TS) - 1);
    var col1 = Math.min((world.cols || 120) - 1, Math.floor((camera.x + VIEW_W) / TS) + 1);
    var row0 = Math.max(0, Math.floor(camera.y / TS) - 1);
    var row1 = Math.min((world.rows || 96) - 1, Math.floor((camera.y + VIEW_H) / TS) + 1);
    if (PixelArt && PixelArt.drawTile) {
      for (var r = row0; r <= row1; r++) {
        for (var col = col0; col <= col1; col++) {
          PixelArt.drawTile(ctx, world, col, r, col * TS, r * TS, t);
        }
      }
    }
    drawRopes(ctx, world, player, playerPos, t);
    drawTraverses(ctx, world, player, playerPos, t);
    if (PixelArt && PixelArt.drawBoat && world.boats) {
      for (var bi2 = 0; bi2 < world.boats.length; bi2++) {
        var boat = world.boats[bi2];
        var bxp = (typeof boat.x === 'number') ? boat.x : boat.spawnX;
        var byp = (typeof boat.surfaceY === 'number') ? boat.surfaceY : boat.y;
        if (typeof bxp !== 'number' || typeof byp !== 'number') continue;
        if (bxp < camera.x - 60 || bxp > camera.x + VIEW_W + 60 ||
            byp < camera.y - 60 || byp > camera.y + VIEW_H + 60) continue;
        PixelArt.drawBoat(ctx, boat, player.boatId === boat.id, t);
      }
    }
    if (PixelArt && PixelArt.drawSurveyStation) {
      var surveys = world.surveys || [];
      for (var si = 0; si < surveys.length; si++) {
        var s = surveys[si];
        if (s.x < camera.x - 40 || s.x > camera.x + VIEW_W + 40 ||
            s.y < camera.y - 40 || s.y > camera.y + VIEW_H + 40) continue;
        PixelArt.drawSurveyStation(ctx, s, t);
      }
    }
    updateParticles(step);
    drawParticles(ctx);
    // drawCaver uses player.x/player.y directly (pendulum already synced
    // into them by SRTPhysics) — do not add playerPos/pendulum offset.
    if (PixelArt && PixelArt.drawCaver) PixelArt.drawCaver(ctx, player, t);
    ctx.restore();

    // Screen space: falling ambient droplets.
    updateAndDrawDrops(ctx, world, step, t);

    // Darkness + headlamp cone on top of the world.
    drawLighting(ctx, world, player, playerPos, t);

    drawInteractTag(ctx, world, player, playerPos);
    drawMinimap(ctx, world, player, playerPos, t);
  }

  CaveSRT.Renderer = {
    init: init,
    render: render,
    renderFullMap: drawFullMap,
    spawnParticles: spawnParticles,
    camera: camera,
    getCamera: function () { return { x: camera.x, y: camera.y }; }
  };
})();
