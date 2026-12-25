/**
 * DERİN KUYU — Turkish HUD, SRT prompt panel, toasts, modals & field manual.
 * Attaches `window.CaveSRT.UI`. Wires every DOM ID declared in index.html.
 */
(function () {
  var CaveSRT = (window.CaveSRT = window.CaveSRT || {});
  var STATE = CaveSRT.STATE;
  var LABELS = CaveSRT.LABELS;

  var callbacks = {};
  var els = {};
  var promptSignature = '';
  var guideStarted = false;
  var guideDismissed = false;
  var guideLatched = [false, false, false, false, false];

  function el(id) { return document.getElementById(id); }
  function clamp(v, lo, hi) { return v < lo ? lo : (v > hi ? hi : v); }

  function on(id, ev, fn) {
    var node = els[id];
    if (node && node.addEventListener) node.addEventListener(ev, fn);
  }

  function callHook(name) {
    var fn = callbacks[name];
    if (typeof fn === 'function') { try { fn(); } catch (e) { /* UI hooks must not break UI */ } }
  }

  function isHidden(node) { return !node || node.classList.contains('hidden'); }
  function show(node) { if (node) node.classList.remove('hidden'); }
  function hide(node) { if (node) node.classList.add('hidden'); }

  // ---- Turkish SRT field manual ----

  function manualSection(title, bodyHtml) {
    return '<div class="manual-section"><h4>' + title + '</h4>' + bodyHtml + '</div>';
  }

  function buildManualHtml() {
    var s = '';
    s += manualSection('1. Y-Belay Kurulumu',
      '<p>Her kuyunun başında iki çelik spit, yükü paylaşan bir <strong>Y (V) bağlantısıyla</strong> eşlenir. ' +
      'Önce iki baklanın yük dengesini ayarla, kısa göbek bağını (cowstail) istasyona gövde boyunun ' +
      'yaklaşık yarısında tak, ardından <strong>statik SRT ipini</strong> maillon halkasından kuyuya bırak. ' +
      'İp yere sürtmemeli, su birikintisine değmemeli ve yarıkta keskin kenara oturmamalıdır. ' +
      'Bu oyunda Y-Belay, kurulu olmayan kuyu başında <kbd>E</kbd> ile 3 adımlı SRT geçişiyle kurulur.</p>');
    s += manualSection('2. Desandör ile İniş &amp; Fren Kontrolü',
      '<p><strong>Desandör</strong> iniş aleti ipe çift kelebek halkayla takılır; iniş hızı baskı koluyla değil ' +
      'serbest elin ipi tutuş şiddetiyle (fren) ayarlanır. Önce göbek bağını takılı bırak, Desandör&#8217;u ip üzerinde ' +
      'aşağı kaydır, sonra fren elini gevşeterek yumuşakça akıt. Hızlı inişte Desandör gövdesi ısınır: ısınma hissi ' +
      'varsa dur ve soğumasını bekle. Bu oyunda iniş <kbd>S</kbd> (hızlı iniş için <kbd>Shift</kbd>), ' +
      'sarkaç düzeltmesi <kbd>A</kbd>/<kbd>D</kbd> ile yapılır.</p>');
    s += manualSection('3. Cumar Sistemi ile Tırmanış (Croll + El Cumarı)',
      '<p>Cumar sisteminde gövdenin ağırlığı <strong>Croll</strong> (göğüs ascenderi) ve bir ayak halkasına bağlı ' +
      '<strong>El Cumarı</strong> el ascenderi paylaşır. Oturarak geriye yaslan, ayak halkasında yüksel, El Cumarı&#8217;ı yukarı ' +
      'kaydır, Croll&#8217;u ipe oturt ve oturma kemeriyle paylaştır. Ritmik pompa (otur-kalk) enerjiyi korur; ' +
      'tırmanışta nefesini tutma. Bu oyunda <kbd>Q</kbd> ile Desandör&#8596;Cumar arasında geçiş yapılır, ' +
      '<kbd>W</kbd> tırmandırır, <kbd>Space</kbd> Cumar pompasıdır; <kbd>A</kbd>/<kbd>D</kbd> sarkacı düzeltir.</p>');
    s += manualSection('4. Ara İstasyon (Rebelay) — 5 Adımlı Güvenli Geçiş',
      '<p>Ara istasyon ipi tek uzun parçadan iki bele böler; amaç sürtünmeyi ve şelale temasını azaltmaktır. ' +
      'Sıralama katıdır: <strong>1.</strong> kısa göbek bağını ara istasyona tak (iki kol birden kilitlenir), ' +
      '<strong>2.</strong> Desandör ya da El Cumarı/Croll&#8217;u alt ipe aktar, <strong>3.</strong> göbek bağını çöz ve harekete devam et. ' +
      'Bu oyunda rebelay adımları <kbd>1</kbd>–<kbd>5</kbd> tuşlarıyla (Rehberli modda <kbd>E</kbd>) tamamlanır: kısa göbek bağı → desandörü sökmeden üst ipe el cumarı → desandörü alt ipe bağla ve kilitle → kısa göbek bağını al → el cumarını al!</p>');
    s += manualSection('5. Takılgeç (Yatay Hat) &amp; Loop Geçişi',
      '<p>Yatay hatta <strong>uzun ve kısa göbek bağları</strong> takılı ilerlersin (<kbd>A</kbd>/<kbd>D</kbd>). ' +
      '<strong>Dikey ipten takılgeçe geçiş sırası:</strong> önce uzun ve kısa göbek bağlarını takılgeçe bağla, sonra desandörden çık ve takılgeçte ilerlemeye başla (<kbd>E</kbd>, 2 adım). ' +
      '<strong>Takılgeçten dikey ipe dönüş:</strong> desandörü dikey ipe bağla ve kilitle, sonra uzun ve kısa göbek bağlarını takılgeçten al ve dikey hatta devam et (<kbd>R</kbd> veya <kbd>E</kbd>, 2 adım). ' +
      'Ara spitteki loopa geçmek için <strong>el cumarını</strong> sonraki hatta bağla, uzun göbek bağını sonraki loopa aktar, kısa göbek bağını aktar ve el cumarını al (3 adım). ' +
      'Yerden takılgeçe <kbd>R</kbd> ile bağlanabilir, takılgeç ucunda veya sağlam balkonda <kbd>R</kbd> ile güvenle inebilirsin.</p>');
    s += manualSection('6. Yönlendirici (Deviation) &amp; Şelale Kaçışı',
      '<p><strong>Deviation</strong>, ipin ana cıltasından ayrı bir spitten yönlendirilmesidir; şelale perdesi ve ' +
      'sürtünme kenarlarından uzak durmayı sağlar. Uzun göbek bağıyla yönlendiriciye sabitle, karabin/perlonu ' +
      'sistemin diğer tarafına aktar, ipi perde dışına al ve devam et. İp şelale içinde kalırsa mağaracı üşür ve ' +
      'enerjisi tükenir. Bu oyunda deviation geçişi 3 adımlıdır; şelaleyi <kbd>A</kbd>/<kbd>D</kbd> sarkacıyla yanal olarak da kaçabilirsin.</p>');
    s += manualSection('7. İp Düğümü (Kelebek Düğüm) Geçişi',
      '<p>İki ip parçasının birleştiği <strong>kelebek düğüm</strong> (alpine butterfly) geçiş ister: düğümün üstüne ' +
      'El Cumarı ve göbek bağı takılır, iniş/tırmanış aleti düğümün öbür tarafına geçirilir, emniyet çözülür. ' +
      'Düğümü ip üzerinde asla zorlama; ağırlığı önce göbek bağına ver. Bu oyunda düğüm geçişi de ' +
      '<kbd>1</kbd>-<kbd>2</kbd>-<kbd>3</kbd> (veya Rehberli modda <kbd>E</kbd>) adımlarıyla yapılır.</p>');
    s += manualSection('8. Sarkaç (Pendulum) &amp; Dar Geçit Sürünme',
      '<p><strong>Sarkaç:</strong> ip üzerindeyken <kbd>A</kbd>/<kbd>D</kbd> ile ritmik itme yap; aşırı savrulma ' +
      'ip sürtünmesini artırır, özellikle keskin sürtünme kenarlarında ipi aşındırır. Karşı duvardaki oyuğa ' +
      'erişmek için kısa salınımlarla hedefe yaklaş ve ip ucunda beklemeden tutun. ' +
      '<strong>Dar geçit:</strong> tek karo yüksekliğindeki sürünme pasajında <kbd>S</kbd> basılı tutarak alçal ve sürün; ' +
      'sırt çantasını önde iterek ilerle. <kbd>S</kbd> bırakıldığında tavan müsaitse otomatik ayağa kalkarsın; üstte kaya varsa sürünme sürer.</p>');
    s += manualSection('9. Kafa Lambası Pil Yönetimi, Üçgen Gri Çadır (Mumlu Kamp) &amp; Ölçüm İstasyonları',
      '<p><kbd>F</kbd> kafa lambasını Düşük &#8594; Yüksek &#8594; Uzak Spot &#8594; Kapalı döngüsünde değiştirir; ' +
      'Spot uzak duvar ve ip hattını, Yüksek genel galeriyi aydınlatır. Pil tamamen biterse acil loş ışık devreye ' +
      'girerek tam karanlıkta kalmayı önler. <strong>Bivak</strong>ta <kbd>E</kbd> ile dinlen: pil ve enerji dolar, ' +
      'ipler onarılır, checkpoint güncellenir. <strong>Ölçüm istasyonları</strong> (cairn + DistoX hedefi) ' +
      '<kbd>E</kbd> ile taranır; 6 ölçüm tamamlanırsa keşif biter. Harita <kbd>M</kbd>, el kitabı <kbd>H</kbd>, ' +
      'son istasyona dönüş <kbd>Backspace</kbd> / Yeniden Başla düğmesidir.</p>');
    s += manualSection('10. Sulu Geçişler &amp; Şişme Bot',
      '<p><strong>Kısa sığ sularda</strong> tabanda yürüyerek rahatça geçersin (hafifçe yavaşlarsın, yüzme gerekmez). ' +
      '<strong>Uzun yeraltı göllerinde</strong> (derin sulu geçiş) kıyıdaki <strong>şişme bota</strong> <kbd>E</kbd> ile bin, ' +
      '<kbd>A</kbd>/<kbd>D</kbd> ile kürek çek ve karşı kıyıda <kbd>E</kbd> ile bottan in. Bot olmadan derin suya girersen ' +
      'yüzeye yakın güvenle yüzer, kıyıya geri yüzebilirsin. <strong>Üçgen Gri Çadır (Mumlu Kamp)</strong> güvenli dinlenme noktasıdır.</p>');
    return s;
  }

  // ---- modal helpers ----

  function isAnyModalOpen() {
    return !isHidden(els.overlayStart) || !isHidden(els.overlayManual) ||
           !isHidden(els.overlayMap) || !isHidden(els.overlayVictory);
  }

  function closeModals() {
    hide(els.overlayManual);
    hide(els.overlayMap);
  }

  function toggleManual(forceOpen) {
    if (!els.overlayManual) return;
    var willOpen = typeof forceOpen === 'boolean' ? forceOpen : isHidden(els.overlayManual);
    closeModals();
    if (willOpen) show(els.overlayManual);
  }

  function toggleMap(forceOpen) {
    if (!els.overlayMap) return;
    var willOpen = typeof forceOpen === 'boolean' ? forceOpen : isHidden(els.overlayMap);
    closeModals();
    if (willOpen) {
      show(els.overlayMap);
      renderMapNow();
    }
  }

  function renderMapNow() {
    var R = CaveSRT.Renderer;
    var getWorld = callbacks.getWorld, getPlayer = callbacks.getPlayer;
    if (!R || !R.renderFullMap || typeof getWorld !== 'function' || typeof getPlayer !== 'function') return;
    if (!els.mapCanvas) return;
    try { R.renderFullMap(els.mapCanvas, getWorld(), getPlayer()); } catch (e) { /* map is cosmetic */ }
  }

  function hideStart() {
    hide(els.overlayStart);
    guideStarted = true;
    if (els.tutorialGuide && !guideDismissed) show(els.tutorialGuide);
  }

  function selectStartTab(which) {
    var introActive = which === 'intro';
    if (els.tabIntro) {
      els.tabIntro.classList.toggle('active', introActive);
      els.tabIntro.setAttribute('aria-selected', introActive ? 'true' : 'false');
    }
    if (els.tabControls) {
      els.tabControls.classList.toggle('active', !introActive);
      els.tabControls.setAttribute('aria-selected', introActive ? 'false' : 'true');
    }
    if (els.panelIntro) {
      if (introActive) show(els.panelIntro);
      else hide(els.panelIntro);
    }
    if (els.panelControls) {
      if (introActive) hide(els.panelControls);
      else show(els.panelControls);
    }
  }

  function dismissGuide() {
    guideDismissed = true;
    hide(els.tutorialGuide);
  }
  function hideVictory() { hide(els.overlayVictory); }

  function formatTime(sec) {
    var s = Math.max(0, Math.floor(sec || 0));
    var m = Math.floor(s / 60), r = s % 60;
    return m + ':' + (r < 10 ? '0' : '') + r;
  }

  function statBox(label, value) {
    return '<div class="stat-box">' + label + '<strong>' + value + '</strong></div>';
  }

  function showVictory(player) {
    if (!player) return;
    var stats = player.stats || {};
    var scanned = 0, total = 0;
    var world = (typeof callbacks.getWorld === 'function') ? callbacks.getWorld() : null;
    if (world && world.surveys) {
      total = world.surveys.length;
      for (var i = 0; i < world.surveys.length; i++) if (world.surveys[i].scanned) scanned++;
    }
    if (els.victorySummary) {
      els.victorySummary.textContent =
        'DERİN KUYU tamamen haritalandı! 6 ölçüm noktası kaydedildi; ' +
        'Y-Belay, rebelay, deviation ve düğüm geçişleri tamamlandı. Keşif ekibi seni bekliyor, mağaracı.';
    }
    if (els.victoryStats) {
      els.victoryStats.innerHTML =
        statBox('Ölçüm Noktası', scanned + ' / ' + (total || 6)) +
        statBox('Keşif Süresi', formatTime(stats.elapsedSec)) +
        statBox('En Derin Nokta', '-' + Math.round(stats.maxDepthM || 0) + 'm') +
        statBox('Tamamlanan SRT Geçişi', stats.maneuversCompleted || 0) +
        statBox('Kurulan Y-Belay', stats.ropesRigged || 0) +
        statBox('Yakalanan Düşüş', stats.fallsCaught || 0);
    }
    show(els.overlayVictory);
  }

  function updateAssistButton(assistMode) {
    if (!els.btnAssist) return;
    els.btnAssist.textContent = assistMode ? 'SRT: Rehberli' : 'SRT: Uzman';
    els.btnAssist.title = assistMode
      ? 'SRT Yardım Modu: Rehberli ([E] tüm adımları ilerletir)'
      : 'SRT Yardım Modu: Uzman (sırayla 1-5 tuşları)';
  }

  function updateMuteButton(muted) {
    if (!els.btnMute) return;
    els.btnMute.textContent = muted ? '[N] Ses: Kapalı' : '[N] Ses: Açık';
  }

  // ---- HUD sync ----

  function barColor(fillEl, value, warnAt, dangerAt, okColor, warnColor, dangerColor) {
    if (!fillEl) return;
    var v = clamp(value, 0, 100);
    fillEl.style.width = v + '%';
    if (v <= dangerAt) fillEl.style.background = dangerColor;
    else if (v <= warnAt) fillEl.style.background = warnColor;
    else fillEl.style.background = '';
    // '' restores the stylesheet class color; explicit values stay as fallbacks.
    if (v > warnAt && okColor) fillEl.style.background = okColor;
  }

  function ropeIntegrityForHud(world, player) {
    if (!world || !world.ropes) return 100;
    if (player.ropeId != null) {
      for (var i = 0; i < world.ropes.length; i++) {
        if (world.ropes[i].id === player.ropeId) {
          return typeof world.ropes[i].integrity === 'number' ? world.ropes[i].integrity : 100;
        }
      }
    }
    var worst = 100;
    for (var j = 0; j < world.ropes.length; j++) {
      if (world.ropes[j].rigged && typeof world.ropes[j].integrity === 'number') {
        if (world.ropes[j].integrity < worst) worst = world.ropes[j].integrity;
      }
    }
    return worst;
  }

  function syncGuide(world, player, scannedCount) {
    if (!els.tutorialGuide || !world || !player) return;
    var stats = player.stats || {};
    if (typeof stats.elapsedSec === 'number' && stats.elapsedSec < 0.2) {
      guideLatched = [false, false, false, false, false];
      guideDismissed = false;
    }
    var crawlDone = player.state === STATE.CRAWL || player.x > 490;
    var scanDone = scannedCount >= 1;
    var rappelDone = player.state === STATE.RAPPEL_STOP;
    var maneuverDone = (player.stats && player.stats.maneuversCompleted) >= 1;
    var cumarDone = player.state === STATE.ASCEND_FROG;
    var flags = [crawlDone, scanDone, rappelDone, maneuverDone, cumarDone];
    var i;
    for (i = 0; i < flags.length; i++) {
      if (flags[i]) guideLatched[i] = true;
    }
    var stepsNode = els.tutorialGuide.querySelectorAll('.guide-step');
    var allDone = true;
    for (i = 0; i < guideLatched.length; i++) {
      if (!guideLatched[i]) allDone = false;
      var row = stepsNode && stepsNode[i] ? stepsNode[i] : null;
      if (row) {
        if (guideLatched[i]) row.classList.add('done');
        else row.classList.remove('done');
        var mark = row.querySelector('.guide-mark');
        if (mark) mark.textContent = guideLatched[i] ? '[✓]' : '[ ]';
      }
    }
    if (els.guideComplete) {
      if (allDone) show(els.guideComplete);
      else hide(els.guideComplete);
    }
    if (!guideStarted || guideDismissed || !isHidden(els.overlayStart)) {
      hide(els.tutorialGuide);
      return;
    }
    show(els.tutorialGuide);
  }

  function safetyLabel(player) {
    if (player.state === STATE.BOAT) return 'Şişme Bot';
    if (player.state === STATE.TRAVERSE) return 'Uzun+Kısa Göbek Bağı';
    if (player.cowstailAnchorId) return 'Kısa Göbek Bağı Takılı!';
    if (player.state === STATE.MANEUVER) return 'Kısa Göbek Bağı Takılı!';
    if (player.state === STATE.RAPPEL_STOP) return 'İpte (Desandör)';
    if (player.state === STATE.ASCEND_FROG) return 'İpte (Cumar)';
    if (player.state === STATE.FALLING) return 'Serbest Düşüş!';
    return 'Serbest';
  }

  function syncHud(world, player) {
    if (!world || !player) return;
    var pos = { x: player.x + (player.w || 10) / 2, y: player.y + (player.h || 15) / 2 };
    var P = CaveSRT.SRTPhysics;
    if (P && typeof P.getPlayerWorldPos === 'function') {
      try { pos = P.getPlayerWorldPos(world, player); } catch (e) { /* keep center */ }
    }
    if (els.hudZone) {
      var zone = null;
      var CD = CaveSRT.CaveData;
      if (CD && typeof CD.getZoneAt === 'function') {
        try { zone = CD.getZoneAt(world, pos.x, pos.y); } catch (e) { zone = null; }
      }
      els.hudZone.textContent = zone && zone.name ? zone.name : 'Bilinmeyen Bölge';
    }
    if (els.hudDepth) {
      var ts = world.tileSize || 16;
      var spawnY = world.spawn ? world.spawn.y : 0;
      var depthM = Math.max(0, ((player.y - spawnY) / ts) * ((CaveSRT.CONFIG && CaveSRT.CONFIG.METERS_PER_TILE) || 2.5));
      els.hudDepth.textContent = '-' + Math.round(depthM) + 'm';
    }
    if (els.hudMode) {
      var label = (LABELS && LABELS.STATE && LABELS.STATE[player.state]) || player.state || 'Yürüyüş';
      els.hudMode.textContent = label;
    }
    if (els.hudSafety) els.hudSafety.textContent = safetyLabel(player);
    barColor(els.barStamina, player.stamina, 35, 15, '#58d679', '#f5b942', '#f05a5a');
    barColor(els.barBattery, player.battery, 30, 12, '#f5b942', '#f2873f', '#f05a5a');
    barColor(els.barRope, ropeIntegrityForHud(world, player), 60, 30, '#4de1d6', '#f5b942', '#f05a5a');
    if (els.hudSurvey) {
      var done = 0, total = 0;
      var surveys = world.surveys || [];
      total = surveys.length;
      for (var i = 0; i < surveys.length; i++) if (surveys[i].scanned) done++;
      els.hudSurvey.textContent = done + ' / ' + (total || 6);
    }
    var scanned = 0;
    var allSurveys = world.surveys || [];
    for (var s = 0; s < allSurveys.length; s++) if (allSurveys[s].scanned) scanned++;
    syncGuide(world, player, scanned);
  }

  // ---- SRT prompt sync ----

  function signatureFor(player) {
    if (player.state === STATE.MANEUVER && player.activeManeuver) {
      var m = player.activeManeuver;
      var sig = 'M|' + (m.title || '') + '|' + m.currentStep + '|' + (player.assistMode ? 'A' : 'U');
      var steps = m.steps || [];
      for (var i = 0; i < steps.length; i++) sig += '|' + steps[i].key + ':' + (steps[i].done ? 1 : 0) + ':' + steps[i].label;
      return sig;
    }
    if (player.nearbyInteractable) {
      var ni = player.nearbyInteractable;
      return 'N|' + (ni.kind || '') + '|' + (ni.hint || ni.label || '');
    }
    return '';
  }

  function syncPrompt(player) {
    if (!els.srtPrompt || !player) return;
    var sig = signatureFor(player);
    if (sig === promptSignature) return;
    promptSignature = sig;

    if (player.state === STATE.MANEUVER && player.activeManeuver) {
      var m = player.activeManeuver;
      if (els.srtPromptTitle) {
        els.srtPromptTitle.textContent = m.title || 'SRT İstasyon Geçişi';
      }
      if (els.srtPromptSteps) {
        var html = '';
        var steps = m.steps || [];
        for (var i = 0; i < steps.length; i++) {
          var cls = 'step-row';
          if (steps[i].done) cls += ' done';
          else if (i === m.currentStep) cls += ' active';
          var mark = steps[i].done ? '[x]' : '[' + (steps[i].key != null ? steps[i].key : (i + 1)) + ']';
          html += '<div class="' + cls + '">' + mark + ' ' + escapeHtml(steps[i].label) + '</div>';
        }
        els.srtPromptSteps.innerHTML = html;
      }
      if (els.srtPromptHint) {
        var stepKey = m.currentStep + 1;
        els.srtPromptHint.textContent = player.assistMode
          ? 'Rehberli Mod: [E] veya [' + stepKey + '] tuşuna bas | [Esc]/[R] İptal'
          : 'Uzman Mod: Sıradaki [' + stepKey + '] tuşuna bas | [Esc]/[R] İptal';
      }
      show(els.srtPrompt);
      return;
    }

    if (player.nearbyInteractable) {
      var ni = player.nearbyInteractable;
      if (els.srtPromptTitle) els.srtPromptTitle.textContent = ni.hint || ni.label || '';
      if (els.srtPromptSteps) els.srtPromptSteps.innerHTML = '';
      if (els.srtPromptHint) els.srtPromptHint.textContent = '';
      show(els.srtPrompt);
      return;
    }
    hide(els.srtPrompt);
  }

  function escapeHtml(text) {
    return String(text == null ? '' : text)
      .replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;');
  }

  // ---- toasts ----

  function pushToast(text, level) {
    if (!els.toastFeed || !text) return;
    var lvl = (level === 'warn' || level === 'danger' || level === 'success') ? level : 'info';
    var node = document.createElement('div');
    node.className = 'toast' + (lvl === 'info' ? '' : ' ' + lvl);
    node.textContent = text;
    els.toastFeed.appendChild(node);
    while (els.toastFeed.children.length > 4) {
      els.toastFeed.removeChild(els.toastFeed.firstChild);
    }
    setTimeout(function () {
      if (node.parentNode) node.parentNode.removeChild(node);
    }, 4200);
  }

  // ---- init: cache every DOM ID from index.html & wire buttons ----

  function init(cb) {
    callbacks = cb || {};
    var ids = {
      btnManual: 'btn-manual', btnCloseManual: 'btn-close-manual',
      btnOpenManualStart: 'btn-open-manual-start', overlayManual: 'overlay-manual',
      manualContent: 'manual-content',
      btnMap: 'btn-map', btnCloseMap: 'btn-close-map', overlayMap: 'overlay-map',
      mapCanvas: 'map-canvas',
      btnAssist: 'btn-assist', btnMute: 'btn-mute', btnReset: 'btn-reset',
      overlayStart: 'overlay-start', btnStartGame: 'btn-start-game',
      overlayVictory: 'overlay-victory', victorySummary: 'victory-summary',
      victoryStats: 'victory-stats', btnContinueExplore: 'btn-continue-explore',
      btnRestartVictory: 'btn-restart-victory',
      srtPrompt: 'srt-prompt', srtPromptTitle: 'srt-prompt-title',
      srtPromptSteps: 'srt-prompt-steps', srtPromptHint: 'srt-prompt-hint',
      toastFeed: 'toast-feed',
      tabIntro: 'tab-intro', tabControls: 'tab-controls',
      panelIntro: 'panel-intro', panelControls: 'panel-controls',
      tutorialGuide: 'tutorial-guide', btnCloseGuide: 'btn-close-guide',
      guideComplete: 'guide-complete', btnHideGuide: 'btn-hide-guide',
      hudZone: 'hud-zone', hudDepth: 'hud-depth', hudMode: 'hud-mode',
      hudSafety: 'hud-safety', barStamina: 'bar-stamina', barBattery: 'bar-battery',
      barRope: 'bar-rope', hudSurvey: 'hud-survey'
    };
    for (var key in ids) {
      if (Object.prototype.hasOwnProperty.call(ids, key)) els[key] = el(ids[key]);
    }
    if (els.manualContent) els.manualContent.innerHTML = buildManualHtml();
    promptSignature = '';

    on('btnManual', 'click', function () { toggleManual(); });
    on('btnOpenManualStart', 'click', function () { toggleManual(true); });
    on('btnCloseManual', 'click', function () { hide(els.overlayManual); });
    on('btnMap', 'click', function () { toggleMap(); });
    on('btnCloseMap', 'click', function () { hide(els.overlayMap); });
    on('btnAssist', 'click', function () { callHook('onToggleAssist'); });
    on('btnMute', 'click', function () { callHook('onToggleMute'); });
    on('btnReset', 'click', function () { callHook('onReset'); });
    on('btnStartGame', 'click', function () {
      hideStart();
      callHook('onStart');
    });
    on('btnContinueExplore', 'click', function () {
      hideVictory();
      callHook('onContinueExplore');
    });
    on('btnRestartVictory', 'click', function () { callHook('onFullRestart'); });
    on('tabIntro', 'click', function () { selectStartTab('intro'); });
    on('tabControls', 'click', function () { selectStartTab('controls'); });
    on('btnCloseGuide', 'click', dismissGuide);
    on('btnHideGuide', 'click', dismissGuide);
    selectStartTab('intro');
    guideStarted = false;
    guideDismissed = false;
    guideLatched = [false, false, false, false, false];
    hide(els.tutorialGuide);
    return els;
  }

  CaveSRT.UI = {
    init: init,
    syncHud: syncHud,
    syncPrompt: syncPrompt,
    pushToast: pushToast,
    isAnyModalOpen: isAnyModalOpen,
    toggleManual: toggleManual,
    toggleMap: toggleMap,
    closeModals: closeModals,
    showVictory: showVictory,
    hideVictory: hideVictory,
    hideStart: hideStart,
    updateAssistButton: updateAssistButton,
    updateMuteButton: updateMuteButton,
    _els: els
  };
})();
