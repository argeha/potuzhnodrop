/* Device-local presentation preferences. No account, inventory or ad access. */
(() => {
  const KEY = 'potuzhno_v79_motion';
  const modes = document.getElementById('desktopModes');
  const menu = document.getElementById('mobileMenu');
  const trigger = document.getElementById('menuToggle');
  let reduce = false;
  try { reduce = localStorage.getItem(KEY) === 'reduce'; } catch {}

  function applyMotion() {
    document.body.classList.toggle('reduce-motion', reduce);
    document.querySelectorAll('[data-motion-preference]').forEach(button => {
      button.setAttribute('aria-pressed', String((button.dataset.motionPreference === 'reduce') === reduce));
    });
  }
  function setMotion(value) {
    if (!['system', 'reduce'].includes(value)) return;
    try { localStorage.setItem(KEY, value); }
    catch {
      window.showToast?.('Не вдалося зберегти налаштування на пристрої.', 'warn');
      return;
    }
    reduce = value === 'reduce';
    applyMotion();
    window.dispatchEvent(new Event('potuzhno:motion-change'));
  }
  function closeNavigation(restoreFocus = false) {
    const wasOpen = menu && !menu.classList.contains('hidden');
    menu?.classList.add('hidden');
    trigger?.setAttribute('aria-expanded', 'false');
    if (modes?.open) { modes.open = false; if (restoreFocus) modes.querySelector('summary')?.focus(); }
    if (restoreFocus && wasOpen) trigger?.focus();
  }
  window.PotuzhnoAccessibility = { closeNavigation, reduceMotion: () => reduce };
  document.querySelectorAll('[data-motion-preference]').forEach(button => button.addEventListener('click', () => setMotion(button.dataset.motionPreference)));
  document.addEventListener('keydown', event => {
    if (event.key === 'Escape' && !document.querySelector('.modal-backdrop.flex:not(.hidden)')) closeNavigation(true);
  });
  document.addEventListener('click', event => {
    if (modes?.open && !modes.contains(event.target)) modes.open = false;
  });
  window.addEventListener('resize', () => {
    if (window.matchMedia('(min-width:1360px)').matches) closeNavigation();
  }, { passive: true });
  applyMotion();
})();
