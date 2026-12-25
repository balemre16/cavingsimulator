/**
 * DERİN KUYU — Bootstrap, keyboard input & fixed-timestep main loop.
 * Attaches `window.CaveSRT.Main` and exposes `window.CaveSRT.game`.
 * Input fields below match SRTPhysics.normalizeInput exactly:
 * left/right/up/down/jump/shift (held) and jumpPressed/interactPressed/
 * ropePressed/modeSwitchPressed/lampPressed/step1Pressed/
 * step2Pressed/step3Pressed/step4Pressed/step5Pressed/escapePressed (single-frame edges).
 */
(function () {
  var CaveSRT = (window.CaveSRT = window.CaveSRT || {});
  var FIXED_DT = 1 / 60;

  var world = null;
  var player = null;
  var canvas = null;
  var mapCanvas = null;
  var started = false;

  var held = {};
  var pressed = {};
  var wasInWaterfall = false;
  var lastTime = 0;
  var accumulator = 0;
  var elapsed = 0;

  var NAV_KEYS = {
    ArrowLeft: true, ArrowRight: true, ArrowUp: true, ArrowDown: true,
    Space: true, KeyA: true, KeyD: true, KeyW: true, KeyS: true,
    KeyR: true, KeyQ: true, KeyE: true, KeyF: true,
    Digit1: true, Digit2: true, Digit3: true, Digit4: true, Digit5: true,
    Numpad1: true, Numpad2: true, Numpad3: true, Numpad4: true, Numpad5: true,
    KeyH: true, KeyM: true, KeyN: true, Escape: true,
    Backspace: true, ShiftLeft: true, ShiftRight: true
  };

  function isTypingTarget(t) {
    if (!t) return false;
    var tag = (t.tagName || '').toUpperCase();
    return tag === 'INPUT' || tag === 'TEXTAREA' || tag === 'SELECT' || !!t.isContentEditable;
  }

  function unlockAudio() {
    var A = CaveSRT.Audio;
    if (A && typeof A.unlock === 'function') {
      try { A.unlock(); } catch (e) { /* audio is best-effort */ }
    }
  }

  function respawn() {
    if (!world || !player) return;
    var P = CaveSRT.SRTPhysics;
    if (P && typeof P.respawnAtCheckpoint === 'function') {
      P.respawnAtCheckpoint(world, player);
    }
    if (CaveSRT.UI) CaveSRT.UI.pushToast('Son istasyona dönüldü.');
    burstAtPlayer('dust', 8);
  }

  function burstAtPlayer(kind, count) {
    var R = CaveSRT.Renderer;
    if (!R || typeof R.spawnParticles !== 'function' || !player) return;
    R.spawnParticles(player.x + (player.w || 10) / 2, player.y + (player.h || 15) / 2, kind, count);
  }

  function restart() {
    var keepAssist = player ? !!player.assistMode : true;
    world = CaveSRT.CaveData.buildCave();
    if (world && world.boats) {
      for (var bi = 0; bi < world.boats.length; bi++) {
        var b = world.boats[bi];
        if (typeof b.spawnX === 'number') b.x = b.spawnX;
        if (typeof b.spawnY === 'number') b.y = b.spawnY;
      }
    }
    player = CaveSRT.SRTPhysics.createPlayer(world);
    player.assistMode = keepAssist;
    wasInWaterfall = false;
    accumulator = 0;
    if (canvas && CaveSRT.Renderer) CaveSRT.Renderer.init(canvas);
    if (CaveSRT.UI) {
      CaveSRT.UI.updateAssistButton(player.assistMode);
      CaveSRT.UI.hideVictory();
    }
    syncGameRef();
    if (CaveSRT.UI) CaveSRT.UI.pushToast('Yeni keşif başladı. 6 ölçüm noktasını haritala!');
  }

  function syncGameRef() {
    if (!CaveSRT.game) {
      CaveSRT.game = {
        world: world, player: player,
        restart: function () { restart(); },
        respawn: function () { respawn(); }
      };
    } else {
      CaveSRT.game.world = world;
      CaveSRT.game.player = player;
    }
  }

  function buildStepInput(consumePressed) {
    var p = consumePressed ? pressed : {};
    return {
      left: !!(held.ArrowLeft || held.KeyA),
      right: !!(held.ArrowRight || held.KeyD),
      up: !!(held.ArrowUp || held.KeyW),
      down: !!(held.ArrowDown || held.KeyS),
      jump: !!held.Space,
      shift: !!(held.ShiftLeft || held.ShiftRight),
      jumpPressed: !!p.Space,
      interactPressed: !!p.KeyE,
      ropePressed: !!p.KeyR,
      modeSwitchPressed: !!p.KeyQ,
      lampPressed: !!p.KeyF,
      step1Pressed: !!(p.Digit1 || p.Numpad1),
      step2Pressed: !!(p.Digit2 || p.Numpad2),
      step3Pressed: !!(p.Digit3 || p.Numpad3),
      step4Pressed: !!(p.Digit4 || p.Numpad4),
      step5Pressed: !!(p.Digit5 || p.Numpad5),
      escapePressed: !!p.Escape,
      escape: !!p.Escape
    };
  }

  function drainEvents() {
    if (!player || !player.events || !player.events.length) return;
    var events = player.events.splice(0, player.events.length);
    for (var i = 0; i < events.length; i++) {
      var ev = events[i];
      if (!ev) continue;
      if (ev.type === 'toast') {
        if (CaveSRT.UI) CaveSRT.UI.pushToast(ev.text, ev.level);
        var text = ev.text || '';
        if (text.indexOf('Ölçüm kaydedildi') === 0) burstAtPlayer('scan', 18);
        else if (text.indexOf('Sert düşüş') === 0) burstAtPlayer('dust', 14);
        else if (text.indexOf('Bivakta') === 0) burstAtPlayer('spark', 12);
      } else if (ev.type === 'victory') {
        burstAtPlayer('spark', 30);
        if (CaveSRT.UI) CaveSRT.UI.showVictory(player);
      }
    }
  }

  function stepPhysics(dt) {
    if (!world || !player) return;
    var prevOnGround = !!player.onGround;
    var prevVy = player.vy || 0;
    var input = buildStepInput(true);
    // Edge flags are consumed by this first fixed step in a frame.
    pressed = {};
    CaveSRT.SRTPhysics.update(world, player, input, dt);
    drainEvents();
    // Landing juice: touched ground this step after falling fast enough.
    if (!prevOnGround && player.onGround && prevVy > 70) burstAtPlayer('dust', 8);
    // Waterfall entry splash.
    if (player.inWaterfall && !wasInWaterfall) burstAtPlayer('splash', 10);
    wasInWaterfall = !!player.inWaterfall;
  }

  function mapModalOpen() {
    return !!(mapCanvas && mapCanvas.ownerDocument &&
      mapCanvas.ownerDocument.getElementById('overlay-map') &&
      !mapCanvas.ownerDocument.getElementById('overlay-map').classList.contains('hidden'));
  }

  function frame(nowMs) {
    requestAnimationFrame(frame);
    if (!started) return;
    var now = (typeof nowMs === 'number') ? nowMs : performance.now();
    if (!lastTime) lastTime = now;
    var rawDt = (now - lastTime) / 1000;
    lastTime = now;
    if (!(rawDt > 0)) rawDt = 0;
    var frameDt = Math.min(rawDt, 0.05);
    elapsed += frameDt;

    var UI = CaveSRT.UI;
    var paused = UI ? UI.isAnyModalOpen() : false;
    if (!paused) {
      accumulator += frameDt;
      var guard = 0;
      while (accumulator >= FIXED_DT && guard < 5) {
        stepPhysics(FIXED_DT);
        accumulator -= FIXED_DT;
        guard++;
      }
      if (accumulator >= FIXED_DT) accumulator = 0; // drop excess, avoid spiral
      var A = CaveSRT.Audio;
      if (A && typeof A.updateAmbient === 'function') {
        try { A.updateAmbient(frameDt, !!player.inWaterfall); } catch (e) { /* ignore */ }
      }
    } else {
      // Paused: edge presses must not queue up behind a modal.
      pressed = {};
      accumulator = 0;
    }

    if (CaveSRT.Renderer) CaveSRT.Renderer.render(world, player, elapsed, frameDt);
    if (UI) {
      UI.syncHud(world, player);
      UI.syncPrompt(player);
    }
    if (mapModalOpen() && CaveSRT.Renderer && CaveSRT.Renderer.renderFullMap) {
      CaveSRT.Renderer.renderFullMap(mapCanvas, world, player);
    }
  }

  function onKeyDown(e) {
    if (isTypingTarget(e.target)) return;
    unlockAudio();
    if (NAV_KEYS[e.code]) e.preventDefault();
    if (e.repeat) return;
    held[e.code] = true;
    pressed[e.code] = true;
    var UI = CaveSRT.UI;
    if (e.code === 'Backspace') {
      e.preventDefault();
      if (UI && UI.isAnyModalOpen()) return;
      respawn();
      pressed = {};
      return;
    }
    if (e.code === 'KeyH') {
      if (UI) UI.toggleManual();
      pressed = {};
      return;
    }
    if (e.code === 'KeyM') {
      if (UI) UI.toggleMap();
      pressed = {};
      return;
    }
    if (e.code === 'KeyN') {
      toggleMute();
      pressed = {};
      return;
    }
    if (e.code === 'Escape' && UI) {
      var manualOpen = document.getElementById('overlay-manual');
      var mapOpen = document.getElementById('overlay-map');
      var modalOpen = (manualOpen && !manualOpen.classList.contains('hidden')) ||
                      (mapOpen && !mapOpen.classList.contains('hidden'));
      if (modalOpen) {
        UI.closeModals();
        pressed = {};
      }
      // Otherwise let the Escape edge reach SRTPhysics to abort a maneuver.
    }
  }

  function onKeyUp(e) {
    held[e.code] = false;
    // Prevent a focused (now hidden) button from re-firing on Space keyup.
    if (e.code === 'Space' && !isTypingTarget(e.target)) e.preventDefault();
  }

  function toggleMute() {
    var A = CaveSRT.Audio;
    if (!A || typeof A.setMuted !== 'function') return;
    A.setMuted(!(typeof A.isMuted === 'function' && A.isMuted()));
    if (CaveSRT.UI && typeof CaveSRT.UI.updateMuteButton === 'function') {
      CaveSRT.UI.updateMuteButton(typeof A.isMuted === 'function' ? A.isMuted() : false);
    }
  }

  function initGame() {
    if (started) return;
    started = true;
    canvas = document.getElementById('game-canvas');
    mapCanvas = document.getElementById('map-canvas');

    world = CaveSRT.CaveData.buildCave();
    if (CaveSRT.PixelArt && typeof CaveSRT.PixelArt.init === 'function') CaveSRT.PixelArt.init();
    if (CaveSRT.Audio && typeof CaveSRT.Audio.init === 'function') CaveSRT.Audio.init();
    player = CaveSRT.SRTPhysics.createPlayer(world);
    if (CaveSRT.Renderer && canvas) CaveSRT.Renderer.init(canvas);

    if (CaveSRT.UI) {
      CaveSRT.UI.init({
        onStart: function () {
          unlockAudio();
          CaveSRT.UI.pushToast('Keşif başladı! [H] SRT El Kitabı, [M] Harita. 6 ölçümü haritala.');
        },
        onReset: function () { respawn(); },
        onToggleAssist: function () {
          player.assistMode = !player.assistMode;
          CaveSRT.UI.updateAssistButton(player.assistMode);
          CaveSRT.UI.pushToast(player.assistMode
            ? 'SRT Rehberli Mod: [E] veya doğru adım tuşu ilerletir.'
            : 'SRT Uzman Mod: adımları sırayla 1-5 ile tamamla.');
        },
        onToggleMute: function () { toggleMute(); },
        onContinueExplore: function () {
          if (CaveSRT.UI) CaveSRT.UI.hideVictory();
        },
        onFullRestart: function () { restart(); },
        getWorld: function () { return world; },
        getPlayer: function () { return player; }
      });
      CaveSRT.UI.updateAssistButton(player.assistMode);
      var A = CaveSRT.Audio;
      CaveSRT.UI.updateMuteButton(A && typeof A.isMuted === 'function' ? A.isMuted() : false);
    }

    syncGameRef();

    window.addEventListener('keydown', onKeyDown);
    window.addEventListener('keyup', onKeyUp);
    window.addEventListener('blur', function () { held = {}; pressed = {}; });
    window.addEventListener('pointerdown', unlockAudio, { passive: true });
    window.addEventListener('touchstart', unlockAudio, { passive: true });

    lastTime = 0;
    accumulator = 0;
    elapsed = 0;
    requestAnimationFrame(frame);
  }

  CaveSRT.Main = {
    init: initGame,
    restart: function () { restart(); },
    respawn: function () { respawn(); },
    getWorld: function () { return world; },
    getPlayer: function () { return player; }
  };

  if (document.readyState !== 'loading') {
    initGame();
  } else {
    document.addEventListener('DOMContentLoaded', initGame);
  }
})();
