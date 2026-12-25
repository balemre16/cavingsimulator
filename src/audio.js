/**
 * Procedural cave audio (Web Audio API, no assets).
 * Graceful no-op when audio is unavailable, locked, or muted.
 */
(function () {
  var CaveSRT = (window.CaveSRT = window.CaveSRT || {});

  var ctx = null;
  var master = null;
  var muted = false;
  var noiseBuffer = null;
  var dripTimer = 1.5;
  var waterfallSrc = null;
  var waterfallGain = null;

  function now() { return ctx ? ctx.currentTime : 0; }

  function init() {
    if (ctx) {
      if (ctx.state === 'suspended') { try { ctx.resume(); } catch (e) { /* locked */ } }
      return true;
    }
    try {
      var AC = window.AudioContext || window.webkitAudioContext;
      if (!AC) return false;
      ctx = new AC();
      master = ctx.createGain();
      master.gain.value = muted ? 0 : 0.9;
      master.connect(ctx.destination);
      return true;
    } catch (e) {
      ctx = null; master = null;
      return false;
    }
  }

  function unlock() {
    if (!init()) return false;
    try { if (ctx.state === 'suspended') ctx.resume(); } catch (e) { return false; }
    return true;
  }

  function setMuted(m) {
    muted = !!m;
    try { if (master && ctx) master.gain.setValueAtTime(muted ? 0 : 0.9, ctx.currentTime); } catch (e) { /* ignore */ }
  }

  function isMuted() { return muted; }

  // Returns a usable context or null (unavailable / locked / muted).
  function ensure() {
    if (muted) return null;
    if (!ctx) { if (!init()) return null; }
    if (!ctx || ctx.state !== 'running') {
      try { if (ctx && ctx.state === 'suspended') ctx.resume(); } catch (e) { /* ignore */ }
      if (!ctx || ctx.state !== 'running') return null;
    }
    return ctx;
  }

  function getNoise() {
    if (noiseBuffer) return noiseBuffer;
    var len = Math.floor(ctx.sampleRate * 1);
    noiseBuffer = ctx.createBuffer(1, len, ctx.sampleRate);
    var data = noiseBuffer.getChannelData(0);
    for (var i = 0; i < len; i++) data[i] = Math.random() * 2 - 1;
    return noiseBuffer;
  }

  function tone(freq, dur, type, vol, slideTo, delay) {
    if (!ensure()) return;
    try {
      var t = now() + (delay || 0);
      var osc = ctx.createOscillator();
      var g = ctx.createGain();
      osc.type = type || 'sine';
      osc.frequency.setValueAtTime(freq, t);
      if (slideTo) osc.frequency.exponentialRampToValueAtTime(Math.max(20, slideTo), t + dur);
      g.gain.setValueAtTime(vol || 0.2, t);
      g.gain.exponentialRampToValueAtTime(0.0001, t + dur);
      osc.connect(g); g.connect(master);
      osc.start(t); osc.stop(t + dur + 0.02);
    } catch (e) { /* ignore */ }
  }

  function noise(dur, filterType, freq, q, vol, delay, freqEnd) {
    if (!ensure()) return;
    try {
      var t = now() + (delay || 0);
      var src = ctx.createBufferSource();
      src.buffer = getNoise();
      src.loop = true;
      var f = ctx.createBiquadFilter();
      f.type = filterType || 'lowpass';
      f.frequency.setValueAtTime(freq || 800, t);
      if (freqEnd) f.frequency.exponentialRampToValueAtTime(Math.max(40, freqEnd), t + dur);
      f.Q.value = q || 0.8;
      var g = ctx.createGain();
      g.gain.setValueAtTime(vol || 0.2, t);
      g.gain.exponentialRampToValueAtTime(0.0001, t + dur);
      src.connect(f); f.connect(g); g.connect(master);
      src.start(t, Math.random() * 0.5);
      src.stop(t + dur + 0.02);
    } catch (e) { /* ignore */ }
  }

  function playCarabiner() {
    // Crisp metallic double-clink.
    tone(3300, 0.07, 'square', 0.10, 2600, 0);
    tone(4700, 0.05, 'triangle', 0.12, 3800, 0);
    noise(0.05, 'highpass', 4000, 0.7, 0.16, 0);
    tone(2900, 0.07, 'square', 0.09, 2200, 0.055);
    tone(4100, 0.06, 'triangle', 0.10, 3200, 0.055);
    noise(0.04, 'highpass', 3500, 0.7, 0.12, 0.055);
  }

  function playAscendClick() {
    // Mechanical Croll/Jumar cam ratchet click.
    noise(0.045, 'bandpass', 1900, 4, 0.28, 0);
    tone(950, 0.04, 'square', 0.10, 700, 0);
    noise(0.035, 'bandpass', 2400, 4, 0.18, 0.035);
  }

  function playRappelTick(fast) {
    // Filtered rope-friction whoosh through the Stop.
    if (fast) noise(0.13, 'bandpass', 1500, 1.1, 0.20, 0, 900);
    else noise(0.20, 'bandpass', 900, 1.1, 0.13, 0, 600);
  }

  function playFootstep(crawling) {
    if (crawling) {
      noise(0.18, 'bandpass', 420, 1.4, 0.14, 0, 260);
      noise(0.08, 'lowpass', 500, 0.8, 0.08, 0.02);
    } else {
      noise(0.07, 'lowpass', 520, 0.8, 0.15, 0, 240);
      tone(140, 0.05, 'sine', 0.06, 90, 0);
    }
  }

  function playJump() {
    tone(300, 0.14, 'sine', 0.12, 540, 0);
    noise(0.08, 'bandpass', 700, 1, 0.06, 0, 1200);
  }

  function playLand(hard) {
    if (hard) {
      noise(0.28, 'lowpass', 320, 0.7, 0.45, 0, 120);
      tone(95, 0.22, 'sine', 0.35, 55, 0);
    } else {
      noise(0.12, 'lowpass', 420, 0.7, 0.22, 0, 180);
      tone(130, 0.10, 'sine', 0.14, 85, 0);
    }
  }

  function playSurveyScan() {
    // Retro 3-note rising chime.
    tone(660, 0.20, 'triangle', 0.18, null, 0);
    tone(880, 0.20, 'triangle', 0.18, null, 0.09);
    tone(1320, 0.32, 'triangle', 0.20, null, 0.18);
    tone(1980, 0.18, 'sine', 0.07, null, 0.18);
  }

  function playLampToggle() {
    noise(0.035, 'highpass', 2500, 0.7, 0.22, 0);
    tone(2100, 0.035, 'square', 0.10, 1500, 0);
    noise(0.03, 'highpass', 2500, 0.7, 0.14, 0.04);
  }

  function playWarn() {
    // Urgent double low beep.
    tone(220, 0.13, 'square', 0.16, 200, 0);
    tone(220, 0.13, 'square', 0.16, 200, 0.18);
  }

  function playDrip() {
    if (!ensure()) return;
    try {
      var t = now();
      var osc = ctx.createOscillator();
      var g = ctx.createGain();
      osc.type = 'sine';
      osc.frequency.setValueAtTime(950, t);
      osc.frequency.exponentialRampToValueAtTime(340, t + 0.13);
      g.gain.setValueAtTime(0.16, t);
      g.gain.exponentialRampToValueAtTime(0.0001, t + 0.16);
      osc.connect(g); g.connect(master);
      // Simple cavern echo: feedback delay tap.
      var delay = ctx.createDelay(0.6);
      delay.delayTime.value = 0.19;
      var fb = ctx.createGain(); fb.gain.value = 0.34;
      var wet = ctx.createGain(); wet.gain.value = 0.30;
      g.connect(delay); delay.connect(fb); fb.connect(delay);
      delay.connect(wet); wet.connect(master);
      osc.start(t); osc.stop(t + 0.2);
      osc.onended = function () { try { delay.disconnect(); } catch (e) { /* ignore */ } };
    } catch (e) { /* ignore */ }
  }

  function setWaterfall(on) {
    if (!ctx || !master || muted) return;
    try {
      if (on) {
        if (!waterfallSrc) {
          var src = ctx.createBufferSource();
          src.buffer = getNoise();
          src.loop = true;
          var f = ctx.createBiquadFilter();
          f.type = 'bandpass'; f.frequency.value = 750; f.Q.value = 0.6;
          var g = ctx.createGain();
          g.gain.value = 0;
          src.connect(f); f.connect(g); g.connect(master);
          src.start();
          waterfallSrc = src; waterfallGain = g;
        }
        waterfallGain.gain.setTargetAtTime(0.11, ctx.currentTime, 0.25);
      } else if (waterfallSrc && waterfallGain) {
        var s = waterfallSrc; var gnode = waterfallGain;
        waterfallSrc = null; waterfallGain = null;
        gnode.gain.setTargetAtTime(0, ctx.currentTime, 0.18);
        try { s.stop(ctx.currentTime + 0.8); } catch (e) { /* ignore */ }
      }
    } catch (e) { /* ignore */ }
  }

  function updateAmbient(dt, inWaterfall) {
    var step = (typeof dt === 'number' && dt > 0) ? Math.min(dt, 0.1) : 0;
    setWaterfall(!!inWaterfall);
    if (!ctx || muted || ctx.state !== 'running') return;
    dripTimer -= step;
    if (dripTimer <= 0) {
      playDrip();
      dripTimer = 1.1 + Math.random() * 3.4;
    }
  }

  CaveSRT.Audio = {
    init: init,
    unlock: unlock,
    setMuted: setMuted,
    isMuted: isMuted,
    playCarabiner: playCarabiner,
    playAscendClick: playAscendClick,
    playRappelTick: playRappelTick,
    playFootstep: playFootstep,
    playJump: playJump,
    playLand: playLand,
    playSurveyScan: playSurveyScan,
    playLampToggle: playLampToggle,
    playWarn: playWarn,
    playDrip: playDrip,
    updateAmbient: updateAmbient
  };
})();
