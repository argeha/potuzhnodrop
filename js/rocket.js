(() => {
  const byId = id => document.getElementById(id);
  const page = document.querySelector('section[data-page="rocket"]');
  if (!page) return;
  const t = text => window.PotuzhnoI18n?.translate(text) || text;
  const put = (id, text) => { const el = byId(id); if (el.textContent !== text) el.textContent = text; };
  // Same number style as the rest of the game (follows the interface language).
  const credits = cents => typeof formatCredits === 'function'
    ? formatCredits(cents / 100)
    : `${new Intl.NumberFormat(undefined, { maximumFractionDigits: 2 }).format(cents / 100)} PC`;
  const multiplier = value => `×${(value / 100).toFixed(2)}`;
  const stake = byId('rocketStake');
  const action = byId('rocketAction');
  const scene = byId('rocketScene');
  const panoramaToggle = byId('rocketPanoramaToggle');
  const panoramaVideo = byId('rocketPanoramaVideo');
  const canvas = byId('rocketPlot');
  const ctx = canvas.getContext('2d');
  const presets = [...page.querySelectorAll('[data-rocket-stake]')];
  const narrow = matchMedia('(max-width: 860px)');
  const reducedMotion = matchMedia('(prefers-reduced-motion: reduce)');
  const IDLE_POLL_MS = 1350;
  const FLIGHT_POLL_MS = 420;
  const PLAYER_FLIGHT_POLL_MS = 280;
  const MAX_SCENE_LEAD_SECONDS = .85;
  const PANORAMA_PREFERENCE = 'potuzhno_rocket_panorama_motion';
  const PANORAMA_VIDEO_SOURCE = '/assets/rocket/orbit-loop-720p60.mp4';
  const TURN = Math.PI * 2;
  let visible = false, busy = false, timer = 0, frame = 0, polling = false, sequence = 0;
  let snapshot = null, clockAt = 0, localAt = 0, width = 0, height = 0, nextPaint = 0;
  let panoramaTime = 0, panoramaAt = 0, sceneInView = true, sceneArt, drawBackground;
  let videoShouldPlay = false;
  let videoTime = 0, videoProgressAt = 0;
  let panoramaPreference = 'auto';
  try {
    const saved = localStorage.getItem(PANORAMA_PREFERENCE);
    if (saved === 'play' || saved === 'pause') panoramaPreference = saved;
  } catch {}
  let displayedFlight = null;
  let lastPayout;
  let listKey = '', historyKey = '', drawKey = '', controlsKey = '', pendingAction = '', problem = '';
  const onScreen = () => visible && !document.hidden;
  const reduceSceneMotion = () => reducedMotion.matches || window.PotuzhnoAccessibility?.reduceMotion() === true;
  const lightMotion = () => reduceSceneMotion() || prefersLightweightMotion();
  const panoramaMoving = () => panoramaPreference === 'play' || (panoramaPreference === 'auto' && !lightMotion());

  function syncPanoramaVideo(retry = false) {
    const shouldPlay = onScreen() && sceneInView && panoramaMoving();
    if (shouldPlay === videoShouldPlay) return;
    videoShouldPlay = shouldPlay;
    if (!shouldPlay) {
      if (!panoramaVideo.paused) panoramaVideo.pause();
      return;
    }
    if (!panoramaVideo.hasAttribute('src')) {
      panoramaVideo.muted = true;
      panoramaVideo.src = PANORAMA_VIDEO_SOURCE;
    } else if (retry && panoramaVideo.error) {
      panoramaVideo.load();
    }
    videoTime = panoramaVideo.currentTime;
    videoProgressAt = performance.now();
    if (panoramaVideo.paused && (!panoramaVideo.error || retry)) {
      // Some browsers require a tap to start media. Keep the canvas fallback until playback begins.
      panoramaVideo.play()?.catch(() => {});
    }
  }

  function setPanoramaVideoReady(ready) {
    if (scene.hasAttribute('data-video-ready') === ready) return;
    scene.toggleAttribute('data-video-ready', ready);
    drawKey = '';
    nextPaint = 0;
  }

  function checkPanoramaPlayback() {
    if (!videoShouldPlay) return;
    const time = panoramaVideo.currentTime;
    const now = performance.now();
    if (!panoramaVideo.paused && panoramaVideo.readyState >= 2 && time !== videoTime) {
      videoTime = time;
      videoProgressAt = now;
      setPanoramaVideoReady(true);
    } else if (now - videoProgressAt > 1250) {
      // A frozen video frame must not cover the animated fallback.
      setPanoramaVideoReady(false);
    }
  }

  function identity() {
    if (hasSteamIdentity()) return { identity: 'steam' };
    if (isCloudProfile(account?.cloud)) return { identity: 'cloud', accountId: account.cloud.id, recoveryCode: account.cloud.recoveryCode };
    return {};
  }

  const profileRevision = () => Number(hasSteamIdentity() ? account?.steamAccount?.revision : account?.cloud?.revision) || 0;
  const profileKey = () => hasSteamIdentity() ? String(currentUser?.steamId || account?.steamId || '') : account?.cloud?.id;
  const localVersion = () => `${steamAccountAutoSyncVersion}:${cloudAutoSyncVersion}`;
  const activeProfileDirty = () => hasSteamIdentity() ? steamAccountAutoSyncDirty : cloudAutoSyncDirty;
  const isProfileClean = () => !(activeProfileDirty() || steamAccountAutoSyncInFlight
    || cloudAutoSyncInFlight || steamAccountRemoteRefreshInFlight || progressManualSaveInFlight || isInventoryMutationBusy());

  function adoptProfile(profile, key, version) {
    if (!profile || profile.revision <= profileRevision() || key !== profileKey()
        || version !== localVersion() || !isProfileClean()) return;
    applyPortableSave(profile.payload, { skipCloudAutoSync: true, skipSteamAutoSync: true });
    if (hasSteamIdentity()) setSteamAccountMeta(key, profile);
    else if (account?.cloud?.id === key) {
      account.cloud.revision = profile.revision;
      account.cloud.updatedAt = profile.updatedAt;
    }
    saveState({ skipCloudAutoSync: true, skipSteamAutoSync: true });
  }

  async function prepareBalance() {
    if (isInventoryMutationBusy() || steamAccountAutoSyncInFlight || cloudAutoSyncInFlight
        || steamAccountRemoteRefreshInFlight || progressManualSaveInFlight) return 'busy';
    if (hasSteamIdentity() && steamAccountAutoSyncDirty) await syncSteamAccountAutomatically();
    else if (!hasSteamIdentity() && cloudAutoSyncDirty) await syncCloudProfileAutomatically();
    return isProfileClean() ? '' : 'sync';
  }

  function phase() {
    if (!snapshot || performance.now() - localAt > 7000) return 'offline';
    if (snapshot.round.phase === 'open' && serverTime() >= snapshot.round.startAt) return 'flying';
    return snapshot.round.phase;
  }
  const serverTime = () => clockAt + performance.now() - localAt;

  function gain(elapsed) {
    const { rate, acceleration } = snapshot.rules;
    return Math.exp(rate * elapsed + acceleration * elapsed ** 2);
  }

  function flightFrame(mode, now = performance.now()) {
    if (mode === 'offline' || mode === 'open') {
      displayedFlight = null;
      return { seconds: 0, sceneSeconds: 0, value: 100 };
    }
    const { round } = snapshot;
    const previous = displayedFlight?.id === round.id ? displayedFlight : null;
    if (mode === 'ended') {
      const seconds = (round.endedAt - round.startAt) / 1000;
      return { seconds, sceneSeconds: Math.max(seconds, previous?.sceneSeconds ?? 0), value: round.multiplier };
    }
    const confirmed = Math.max(0, (snapshot.serverNow - round.startAt) / 1000);
    const sceneLimit = confirmed + MAX_SCENE_LEAD_SECONDS;
    const estimated = Math.min(sceneLimit, Math.max(0, (serverTime() - round.startAt) / 1000));
    const flight = previous ?? { id: round.id, frameAt: now, sceneSeconds: estimated,
      from: confirmed, to: confirmed, sampleAt: now, receivedAt: localAt, duration: 0 };
    displayedFlight = flight;

    // Keep the ship moving between polls and ease clock corrections into the flight.
    const elapsed = Math.max(0, (now - flight.frameAt) / 1000);
    const step = Math.min(elapsed * 1.25, Math.max(elapsed * .75, estimated - flight.sceneSeconds));
    flight.sceneSeconds = Math.max(flight.sceneSeconds, Math.min(sceneLimit, flight.sceneSeconds + step));
    flight.frameAt = now;

    // Only the scene can lead the server. The readout eases up to the last confirmed value.
    const progress = flight.duration ? Math.min(1, (now - flight.sampleAt) / flight.duration) : 1;
    const seconds = flight.from + (flight.to - flight.from) * progress;
    if (confirmed > flight.to) {
      flight.duration = Math.max(100, Math.min(600, localAt - flight.receivedAt));
      flight.receivedAt = localAt;
      flight.sampleAt = now;
      flight.from = seconds;
      flight.to = confirmed;
    }
    return { seconds, sceneSeconds: flight.sceneSeconds, value: Math.min(round.multiplier, Math.floor(100 * gain(seconds))) };
  }

  const errors = {
    auth: 'Увійди у Steam або відкрий Cloud-профіль.', stale: 'Раунд уже змінився.', closed: 'Старт уже відбувся.',
    full: 'У цьому раунді всі місця зайняті.', stake: 'Введи цілу кількість PC.', balance: 'Недостатньо PC для цього внеску.',
    missing: 'У тебе немає внеску в цьому раунді.', ended: 'Ракета вже зупинилась.', not_started: 'Дочекайся старту ракети.',
    network: 'Зв’язок перервався. Оновлюємо стан раунду.',
    busy: 'Дочекайся завершення поточної дії.', sync: 'Баланс оновлюється. Повтори внесок після синхронізації.'
  };

  function renderControls(mode, value) {
    const mine = snapshot?.mine;
    const balance = snapshot?.balance;
    const limit = Math.floor((balance ?? 0) / 100);
    const joining = mode === 'open' && !mine && limit > 0 && snapshot.accepting === true && snapshot.round.players.length < snapshot.rules.capacity;
    const cashing = mode === 'flying' && Boolean(mine) && mine.payout == null;
    const payout = mine?.payout ?? (cashing ? Math.floor(mine.stake * value / 100) : mine && mode === 'ended' ? 0 : null);
    if (payout !== lastPayout) {
      lastPayout = payout;
      put('rocketPayout', payout === null ? '—' : credits(payout));
    }
    const key = `${mode}:${balance}:${joining}:${cashing}:${mine?.payout}:${mine?.multiplier}:${busy}:${pendingAction}:${problem}`;
    if (controlsKey === key) return;
    controlsKey = key;
    let label = 'Чекай на наступний раунд';
    if (mode === 'offline') label = 'З’єднання…';
    else if (balance === null) label = 'Увійти для участі';
    else if (cashing) label = 'Зафіксувати';
    else if (mine?.payout != null) label = 'Зафіксовано';
    else if (joining) label = 'Зробити внесок';
    else if (mine && mode === 'open') label = 'Внесок прийнято';
    else if (limit < 1 && !mine) label = 'Недостатньо PC';
    if (pendingAction === 'cash') label = 'Фіксуємо…';
    else if (pendingAction === 'join') label = 'Підтверджуємо внесок…';

    action.disabled = busy || !(joining || cashing || (mode !== 'offline' && balance === null));
    action.dataset.action = cashing ? 'cash' : 'join';
    page.toggleAttribute('data-cash-ready', cashing);
    put('rocketAction', t(label));
    stake.disabled = !joining || busy;
    stake.max = Math.max(1, limit);
    for (const button of presets) {
      const preset = button.dataset.rocketStake;
      button.disabled = stake.disabled || (preset !== 'all' && Number(preset) > limit);
    }
    // Rocket stakes are server-side; a guest's local balance cannot be used here.
    put('rocketBalance', balance == null ? t('Потрібен вхід через Steam') : credits(balance));
    put('rocketPayoutLabel', t(cashing ? 'Поточна виплата' : 'Виплата'));
    put('rocketMessage', problem ? t(errors[problem]) : mine?.payout != null ? `${multiplier(mine.multiplier)} · ${credits(mine.payout)}` : '');
  }

  function renderList(data) {
    const players = data.round.players;
    const key = JSON.stringify([data.mine?.id, data.round.phase, players]);
    if (key !== listKey) {
      listKey = key;
      put('rocketPlayerCount', String(players.length));
      const rows = players.map(player => {
        const row = document.createElement('div');
        row.className = 'rocket-player'; row.dataset.status = player.status;
        const name = document.createElement('strong');
        name.setAttribute('data-i18n-ignore', '');
        name.textContent = player.name + (player.id === data.mine?.id ? ` · ${t('Ти')}` : '');
        const amount = document.createElement('span'); amount.textContent = credits(player.stake);
        const result = document.createElement('span');
        result.textContent = player.status === 'cashed' ? `${multiplier(player.multiplier)} · ${credits(player.payout)}`
          : t(player.status === 'lost' ? 'Внесок втрачено' : 'У польоті');
        if (player.status === 'joined' && data.round.phase === 'open') result.textContent = t('Очікує старту');
        row.append(name, amount, result);
        return row;
      });
      if (!rows.length) { const empty = document.createElement('p'); empty.textContent = t('Поки немає внесків.'); rows.push(empty); }
      byId('rocketPlayers').replaceChildren(...rows);
    }
    const history = data.round.phase === 'ended' ? [data.round, ...data.history].slice(0, 8) : data.history;
    const nextHistoryKey = JSON.stringify(history.map(entry => [entry.number, entry.multiplier]));
    if (historyKey !== nextHistoryKey) {
      historyKey = nextHistoryKey;
      const items = history.map(entry => {
        const chip = document.createElement('span');
        chip.textContent = multiplier(entry.multiplier);
        chip.toggleAttribute('data-low', entry.multiplier < 200);
        return chip;
      });
      byId('rocketHistory').replaceChildren(...(items.length ? items : [t('Ще не було польотів.') ]));
    }
  }

  function loadSceneImages(sources) {
    for (const [name, source] of Object.entries(sources)) {
      const image = new Image();
      sceneArt[name] = image;
      image.addEventListener('load', () => {
        drawKey = '';
        if (onScreen()) render();
      }, { once: true });
      if (name === 'surface') {
        image.addEventListener('error', () => { image.src = `${source}?retry=1`; }, { once: true });
      }
      image.src = source;
    }
  }

  function loadSceneArt() {
    drawBackground = createRocketBackground();
    sceneArt = {};
    loadSceneImages({ reference: '/assets/rocket/orbit-scene.jpg', ship: '/assets/rocket/ship.png' });
  }

  function drawPanorama(time, light) {
    if (sceneArt && !sceneArt.surface && panoramaMoving()) {
      loadSceneImages({ atmosphere: '/assets/rocket/orbit-atmosphere.png', surface: '/assets/rocket/orbit-surface.jpg',
        planet: '/assets/rocket/orbit-planet.jpg' });
    }
    drawBackground?.(ctx, sceneArt, time, width, height, { light, still: light && !panoramaMoving() });
  }

  // The background runs on its own clock so stars, comets and the planet keep
  // moving between rounds. The panorama toggle pauses this clock.
  function advancePanorama() {
    const now = performance.now();
    const elapsed = Math.min(.1, Math.max(0, (now - panoramaAt) / 1000));
    panoramaAt = now;
    if (panoramaMoving()) panoramaTime += elapsed;
  }

  function rocketPose(seconds, width, height) {
    const size = Math.min(132, Math.max(68, width * .155));
    const launchX = Math.max(size * .93, width * .115);
    const launchY = height * .79;
    const distance = width * .76 - launchX;
    const climb = height * (width < 400 ? .36 : .41);
    const time = Math.max(0, seconds) / 1.55;
    const progress = 1 - (1 + time) * Math.exp(-time);
    const ascent = .30 * progress + .70 * progress ** 1.48;
    const slope = climb * (.30 + 1.036 * progress ** .48);
    return {
      size,
      x: launchX + distance * progress,
      y: launchY - climb * ascent,
      angle: Math.atan2(-slope, distance),
    };
  }

  function drawTrail(start, end, engine, opacity, light) {
    const startX = start.x - Math.cos(start.angle) * engine;
    const startY = start.y - Math.sin(start.angle) * engine;
    const x = end.x - Math.cos(end.angle) * engine;
    const y = end.y - Math.sin(end.angle) * engine;
    const distance = Math.hypot(x - startX, y - startY);
    if (distance < 1) return;
    const bend = distance / 3;
    ctx.beginPath();
    ctx.moveTo(startX, startY);
    // The trail begins at launch and follows the nozzle angle at each end.
    ctx.bezierCurveTo(startX + Math.cos(start.angle) * bend, startY + Math.sin(start.angle) * bend,
      x - Math.cos(end.angle) * bend, y - Math.sin(end.angle) * bend, x, y);
    ctx.lineCap = 'round';
    const strokes = light ? [[7, '#ffab3f40', '#ffc3526b'], [2.5, '#ffb345b8', '#fff7ce']]
      : [[14, '#ff901524', '#ffb1293b'], [7, '#ffab3f4d', '#ffc35281'], [2.5, '#ffb345c9', '#fff7ce']];
    for (const [size, middle, tip] of strokes) {
      const trail = ctx.createLinearGradient(startX, 0, x, 0);
      trail.addColorStop(0, '#ff983000');
      trail.addColorStop(.60, middle);
      trail.addColorStop(1, tip);
      ctx.strokeStyle = trail;
      ctx.lineWidth = size;
      ctx.globalAlpha = opacity;
      ctx.stroke();
    }
    ctx.globalAlpha = 1;
  }

  function drawRocket(mode, seconds, light) {
    const pose = rocketPose(seconds, width, height);
    const { size, x, y, angle } = pose;
    const engine = size * .45;
    const flying = mode === 'flying';
    const ended = mode === 'ended';
    const ship = sceneArt?.ship;

    const trailOpacity = Math.min(1, seconds * 2.8) * (ended ? .46 : 1);
    if (trailOpacity > 0) drawTrail(rocketPose(0, width, height), pose, engine, trailOpacity, light);
    ctx.save();
    ctx.translate(x, y);
    ctx.rotate(angle);
    if (flying) {
      // Both layers are symmetric around the nozzle axis and meet the trail at that axis.
      const flicker = light ? 0 : .033 * Math.sin(seconds * 21) + .013 * Math.sin(seconds * 37);
      const base = -engine + 2;
      const plumeLength = size * (.37 + flicker);
      for (const [length, halfWidth, middle, hot] of [
        [plumeLength, size * .077, '#ff982dbd', '#ffd379'],
        [plumeLength * .65, size * .044, '#ffcf6e', '#fffbe1'],
      ]) {
        const flame = ctx.createLinearGradient(base - length, 0, base, 0);
        flame.addColorStop(0, '#ffad3700');
        flame.addColorStop(.54, middle);
        flame.addColorStop(1, hot);
        ctx.fillStyle = flame;
        ctx.beginPath();
        ctx.moveTo(base, -halfWidth);
        ctx.bezierCurveTo(base - length * .26, -halfWidth, base - length * .75, -halfWidth * .44, base - length, 0);
        ctx.bezierCurveTo(base - length * .75, halfWidth * .44, base - length * .26, halfWidth, base, halfWidth);
        ctx.closePath();
        ctx.fill();
      }
    }
    if (ship?.naturalWidth) {
      const shipHeight = size * ship.naturalHeight / ship.naturalWidth;
      ctx.globalAlpha = ended ? .63 : 1;
      ctx.drawImage(ship, -size / 2, -shipHeight * .535, size, shipHeight);
    } else {
      ctx.fillStyle = '#e8f4fa';
      ctx.beginPath();
      ctx.moveTo(-size * .35, -size * .12);
      ctx.bezierCurveTo(0, -size * .22, size * .29, -size * .14, size * .46, 0);
      ctx.bezierCurveTo(size * .29, size * .14, 0, size * .22, -size * .35, size * .12);
      ctx.closePath();
      ctx.fill();
      ctx.fillStyle = '#285e70';
      ctx.beginPath();
      ctx.arc(size * .14, 0, size * .075, 0, TURN);
      ctx.fill();
    }
    ctx.restore();
  }

  function draw(mode, seconds) {
    if (!ctx || !width || !height || !sceneInView) return;
    const light = lightMotion();
    const videoReady = scene.hasAttribute('data-video-ready');
    if (!videoReady) advancePanorama();
    const key = `${mode}:${seconds}:${panoramaTime}:${light}:${width}:${height}`;
    if (drawKey === key) return;
    drawKey = key;
    ctx.clearRect(0, 0, width, height);
    if (!videoReady) drawPanorama(panoramaTime, light);
    drawRocket(mode, seconds, light);
  }

  function render(now = performance.now()) {
    updatePanoramaToggle();
    syncPanoramaVideo();
    checkPanoramaPlayback();
    const mode = phase();
    const { seconds, sceneSeconds, value } = flightFrame(mode, now);
    const round = snapshot?.round;
    const left = mode === 'open' ? Math.max(0, (round.startAt - serverTime()) / 1000) : seconds;
    const stateText = { offline: 'З’єднання…', open: 'Приймаємо внески', flying: 'Ракета в польоті', ended: 'Політ завершено' };
    if (scene.dataset.phase !== mode) scene.dataset.phase = mode;
    put('rocketPhase', t(stateText[mode]));
    put('rocketReadoutLabel', t(mode === 'open' ? 'До старту' : 'Множник польоту'));
    put('rocketReadout', mode === 'open' ? left.toFixed(1).padStart(4, '0') : multiplier(value));
    byId('rocketCaption').hidden = mode !== 'ended';
    put('rocketTime', mode === 'offline' ? '—' : `${left.toFixed(1)} s`);
    renderControls(mode, value);
    draw(mode, sceneSeconds);
  }

  function resize() {
    if (!ctx || !onScreen()) return;
    const rect = canvas.getBoundingClientRect(); width = rect.width; height = rect.height;
    const ratio = lightMotion() ? 1 : Math.min(window.devicePixelRatio || 1, 2);
    canvas.width = Math.round(width * ratio); canvas.height = Math.round(height * ratio);
    ctx.setTransform(ratio, 0, 0, ratio, 0, 0);
    drawKey = '';
    render();
  }

  function paint(now) {
    if (!onScreen()) { frame = 0; return; }
    const light = lightMotion();
    const moving = sceneInView && phase() === 'flying';
    const layeredFallback = panoramaMoving() && !scene.hasAttribute('data-video-ready');
    const interval = light ? (moving ? (layeredFallback ? 50 : 1000 / 30) : 66) : 1000 / 60;
    if (now + .5 >= nextPaint) {
      nextPaint = Math.max(nextPaint + interval, now + interval / 2);
      render();
    }
    frame = requestAnimationFrame(paint);
  }

  async function load(actionName, extra = {}) {
    const order = ++sequence;
    const sentAt = performance.now();
    const key = profileKey();
    const version = localVersion();
    try {
      const data = await requestJson('/api/rocket/main', { method: 'POST', credentials: 'same-origin', headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ ...identity(), ...extra, revision: profileRevision(), includeProfile: actionName === 'status' && isProfileClean(), action: actionName }) }, 5000);
      if (sequence !== order || profileKey() !== key || !data?.round || typeof data.accepting !== 'boolean') return false;
      adoptProfile(data.profile, key, version);
      if (!onScreen()) return false;
      localAt = performance.now(); clockAt = data.serverNow + (localAt - sentAt) / 2;
      snapshot = data;
      if (actionName !== 'status' || problem === 'network') problem = data.error;
      renderList(data);
      return !data.error;
    } catch {
      if (sequence === order && onScreen()) problem = 'network';
      return false;
    }
  }

  async function poll() {
    if (!onScreen()) return;
    const startedAt = performance.now();
    if (!busy && !polling) {
      polling = true;
      try { await load('status'); } finally { polling = false; }
    }
    if (onScreen()) {
      const mode = phase();
      const nearLaunch = mode === 'open' && snapshot.round.startAt - serverTime() <= IDLE_POLL_MS;
      const interval = snapshot?.mine && snapshot.mine.payout == null ? PLAYER_FLIGHT_POLL_MS : FLIGHT_POLL_MS;
      const wait = mode === 'flying' || nearLaunch ? Math.max(150, interval - (performance.now() - startedAt)) : IDLE_POLL_MS;
      clearTimeout(timer);
      timer = setTimeout(poll, wait);
    }
  }

  byId('rocketForm').addEventListener('submit', async event => {
    event.preventDefault();
    const mode = phase();
    if (!snapshot || busy || mode === 'offline') return;
    if (snapshot.balance === null) { showPage('profile'); return; }
    const operation = mode === 'flying' ? 'cash' : mode === 'open' ? 'join' : '';
    if (!operation || (operation === 'cash' && (!snapshot.mine || snapshot.mine.payout != null))
        || (operation === 'join' && (snapshot.mine || snapshot.accepting !== true))) return;
    const value = operation === 'join' ? stake.valueAsNumber : 0;
    if (operation === 'join' && (!Number.isSafeInteger(value) || value < 1 || value > Math.floor(snapshot.balance / 100))) {
      problem = Number.isInteger(value) && value > 0 ? 'balance' : 'stake'; render(); stake.focus(); return;
    }
    problem = ''; busy = true; pendingAction = operation;
    const roundId = snapshot.round.id;
    action.disabled = true;
    put('rocketAction', t(operation === 'cash' ? 'Фіксуємо…' : 'Підтверджуємо внесок…'));
    try {
      if (operation === 'join') {
        problem = await prepareBalance();
        if (problem || !onScreen()) return;
        if (phase() !== 'open' || snapshot.round.id !== roundId) { problem = 'closed'; return; }
      }
      const joined = await load(operation, { roundId, ...(operation === 'join' ? { stake: value * 100 } : {}) });
      if (joined && operation === 'join' && narrow.matches && onScreen()) scene.scrollIntoView({ block: 'center', behavior: 'instant' });
    } catch { problem = 'sync'; }
    finally {
      busy = false; pendingAction = ''; controlsKey = '';
      if (onScreen()) {
        if (problem === 'network') { clearTimeout(timer); void poll(); }
        render();
      }
    }
  });
  for (const button of presets) button.addEventListener('click', () => {
    stake.value = button.dataset.rocketStake === 'all' ? Math.floor(snapshot.balance / 100) : button.dataset.rocketStake;
    problem = ''; render();
  });
  stake.addEventListener('input', () => { problem = ''; });
  window.addEventListener('resize', resize);

  function updatePanoramaToggle() {
    const moving = panoramaMoving();
    if (panoramaToggle.getAttribute('aria-pressed') === String(moving)) return;
    panoramaToggle.setAttribute('aria-pressed', String(moving));
    panoramaToggle.querySelector('i').className = moving ? 'fa-solid fa-pause' : 'fa-solid fa-play';
  }
  panoramaToggle.addEventListener('click', () => {
    panoramaPreference = panoramaMoving() ? 'pause' : 'play';
    try { localStorage.setItem(PANORAMA_PREFERENCE, panoramaPreference); } catch {}
    nextPaint = 0;
    updatePanoramaToggle();
    syncPanoramaVideo(true);
  });
  panoramaVideo.addEventListener('error', () => setPanoramaVideoReady(false));
  function updateMotion() {
    syncPanoramaVideo();
    resize();
  }
  reducedMotion.addEventListener('change', updateMotion);
  window.addEventListener('potuzhno:motion-change', updateMotion);
  if ('IntersectionObserver' in window) {
    sceneInView = false;
    new IntersectionObserver(([entry]) => {
      sceneInView = entry.isIntersecting;
      syncPanoramaVideo();
    }).observe(scene);
  }

  function refreshVisibility() {
    clearTimeout(timer); cancelAnimationFrame(frame); frame = 0;
    nextPaint = 0;
    syncPanoramaVideo();
    if (!onScreen()) return;
    if (ctx && !sceneArt) loadSceneArt();
    resize(); void poll(); frame = requestAnimationFrame(paint);
  }
  document.addEventListener('visibilitychange', refreshVisibility);
  window.addEventListener('potuzhno:languagechange', () => {
    if (!snapshot || !onScreen()) return;
    listKey = ''; historyKey = ''; controlsKey = '';
    renderList(snapshot); render();
  });
  window.PotuzhnoRocket = { setVisible(value) { visible = value; refreshVisibility(); } };
  if (currentPage === 'rocket') window.PotuzhnoRocket.setVisible(true);
})();
