(() => {
  'use strict'

  const state = { me: null, members: [], roles: [], assignableRoles: [], audit: [], gameCapabilities: {}, players: [], playersTotal: 0, player: null, catalog: [], selectedSkinId: '', content: null, contentCatalog: null, contentSummary: null }
  let inviteCode = new URLSearchParams(window.location.search).get('invite') || ''
  const $ = selector => document.querySelector(selector)
  const headerStatus = $('#headerStatus')
  const accessNotice = $('#accessNotice')
  const teamList = $('#teamList')
  const auditList = $('#auditList')
  const roleSelect = $('#memberRole')
  const memberForm = $('#memberForm')
  const submitButton = $('#memberSubmit')
  const refreshButton = $('#refreshButton')
  const toastRegion = $('#toastRegion')
  const adminMain = $('#adminMain')
  const loginGate = $('#loginGate')
  const inviteGate = $('#inviteGate')
  const logoutButton = $('#logoutButton')
  const gamePanel = $('#gamePanel')
  const gameUnavailable = $('#gameUnavailable')
  const playerWorkspace = $('#playerWorkspace')
  const playerSummary = $('#playerSummary')
  const gameControls = $('#gameControls')
  const skinSearchResults = $('#skinSearchResults')
  const playerInventory = $('#playerInventory')
  const playerDirectoryList = $('#playerDirectoryList')
  const eventPreviewPanel = $('#eventPreviewPanel')
  const contentPanel = $('#contentPanel')
  const contentUnavailable = $('#contentUnavailable')
  const contentWorkspace = $('#contentWorkspace')
  const featureToggles = $('#featureToggles')
  const builtInCaseToggles = $('#builtInCaseToggles')
  const customCaseList = $('#customCaseList')
  const promoList = $('#promoList')
  const contentSummary = $('#contentSummary')
  const contentHistory = $('#contentHistory')
  const adminSectionNav = $('#adminSectionNav')
  let partnerCampaigns = [], partnerEditing = null, partnerLoading = false, partnerSearchTimer = null, partnerSearchGeneration = 0
  let skinSearchTimer = null
  let playerDirectorySearchTimer = null
  let editingCustomCaseId = ''
  let editingPromoId = ''
  let activeAdminSection = 'content'
  let activeContentGroup = 'content'
  const GAME_ACCOUNT_STORAGE = 'potuzhno_v6_account'
  const GAME_REFRESH_STORAGE = 'potuzhno_v6_admin_game_refresh'
  const CLOUD_PROFILE_ID = /^[a-f0-9]{8}-(?:[a-f0-9]{4}-){3}[a-f0-9]{12}$/i
  const STEAM_ID = /^\d{17}$/

  const actionLabels = {
    game_partner_attempt: 'запросив(ла) зміну партнера',
    game_partner_save: 'зберіг(ла) партнера',
    access_granted: 'створив(ла) доступ',
    role_updated: 'оновив(ла) роль',
    access_suspended: 'призупинив(ла) доступ',
    access_activated: 'відновив(ла) доступ',
    access_revoked: 'прибрав(ла) доступ',
    invite_accepted: 'активував(ла) запрошення',
    game_pc_add: 'додав(ла) PC',
    game_pc_set: 'встановив(ла) PC',
    game_xp_add: 'додав(ла) XP',
    game_xp_set: 'встановив(ла) XP',
    game_tickets_add: 'додав(ла) квитки',
    game_tickets_set: 'встановив(ла) квитки',
    game_pass_xp_add: 'додав(ла) XP Battle Pass',
    game_pass_xp_set: 'встановив(ла) XP Battle Pass',
    game_premium_enable: 'активував(ла) Battle Pass',
    game_premium_disable: 'вимкнув(ла) Battle Pass',
    game_prestige_set: 'встановив(ла) престиж',
    game_level_add: 'додав(ла) рівні',
    game_level_set: 'встановив(ла) рівень',
    game_skin_grant: 'видав(ла) скін',
    game_skin_remove: 'прибрав(ла) скін',
    game_block: 'заблокував(ла) гравця',
    game_unblock: 'зняв(ла) блокування',
    game_site_hide: 'приховав(ла) профіль із сайту',
    game_site_show: 'повернув(ла) профіль на сайт',
    content_draft_saved: 'зберіг(ла) чернетку сайту',
    content_published: 'опублікував(ла) зміни сайту',
    content_draft_reset: 'скасував(ла) чернетку сайту',
    content_scheduled: 'запланував(ла) публікацію',
    content_schedule_cancelled: 'скасував(ла) заплановану публікацію',
    content_rolled_back: 'відкотив(ла) версію сайту',
    content_announcement_removed: 'прибрав(ла) глобальне оголошення',
  }

  const escapeHtml = value => String(value ?? '').replace(/[&<>'"]/g, char => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', "'": '&#039;', '"': '&quot;' }[char]))

  function localGameAccountId() {
    try {
      const stored = JSON.parse(localStorage.getItem(GAME_ACCOUNT_STORAGE) || 'null')
      const steamId = String(stored?.steamId || '').trim()
      if (STEAM_ID.test(steamId)) return steamId
      const cloudId = String(stored?.cloud?.id || '').trim()
      return CLOUD_PROFILE_ID.test(cloudId) ? cloudId : ''
    } catch {
      return ''
    }
  }

  const isOwnPlayer = player => Boolean(player?.accountId && player.accountId === localGameAccountId())

  function showToast(message, type = 'success') {
    const toast = document.createElement('div')
    toast.className = `toast${type === 'error' ? ' error' : ''}`
    toast.textContent = message
    toastRegion.append(toast)
    window.setTimeout(() => toast.remove(), 4400)
  }

  function setHeader(text, status = 'loading') {
    headerStatus.classList.toggle('is-ready', status === 'ready')
    headerStatus.classList.toggle('is-error', status === 'error')
    headerStatus.querySelector('span:last-child').textContent = text
  }

  function setNotice(message = '') {
    accessNotice.textContent = message
    accessNotice.classList.toggle('hidden', !message)
  }

  const ADMIN_SECTIONS = new Set(['content', 'events', 'players', 'moderation', 'releases', 'access', 'audit', 'partners'])
  const CONTENT_GROUPS = new Set(['content', 'events', 'releases'])

  function applyAdminSectionView() {
    const active = ADMIN_SECTIONS.has(activeAdminSection) ? activeAdminSection : 'content'
    const contentGroup = active === 'events' ? 'events' : active === 'releases' ? 'releases' : activeContentGroup
    adminSectionNav?.querySelectorAll('[data-admin-section]').forEach(button => {
      const selected = button.dataset.adminSection === active
      button.classList.toggle('is-active', selected)
      button.setAttribute('aria-current', selected ? 'page' : 'false')
    })
    contentPanel.classList.toggle('admin-view-hidden', !['content', 'events', 'releases'].includes(active))
    $('#adminPartnersPanel').classList.toggle('admin-view-hidden', active !== 'partners')
    $('#adminPartnerForm').classList.toggle('hidden', !canGame('configure'))
    if (!canGame('configure')) $('#adminPartnerList').innerHTML = ''
    eventPreviewPanel.classList.toggle('admin-view-hidden', active !== 'events')
    gamePanel.classList.toggle('admin-view-hidden', !['players', 'moderation'].includes(active))
    gamePanel.classList.toggle('is-moderation-view', active === 'moderation')
    document.querySelectorAll('[data-admin-panel="access"]').forEach(panel => panel.classList.toggle('admin-view-hidden', active !== 'access'))
    document.querySelectorAll('[data-admin-panel="audit"]').forEach(panel => panel.classList.toggle('admin-view-hidden', active !== 'audit'))
    document.querySelectorAll('[data-content-group]').forEach(section => section.classList.toggle('content-group-hidden', section.dataset.contentGroup !== contentGroup))
    document.querySelectorAll('[data-content-group-select]').forEach(button => {
      const selected = button.dataset.contentGroupSelect === contentGroup
      button.classList.toggle('is-active', selected)
      button.setAttribute('aria-current', selected ? 'page' : 'false')
    })
  }

  function setAdminSection(section) {
    activeAdminSection = ADMIN_SECTIONS.has(section) ? section : 'content'
    if (activeAdminSection === 'events') activeContentGroup = 'events'
    if (activeAdminSection === 'releases') activeContentGroup = 'releases'
    if (activeAdminSection === 'content') activeContentGroup = 'content'
    applyAdminSectionView()
    if (activeAdminSection === 'partners') void loadPartners()
  }

  function setContentGroup(group) {
    if (!CONTENT_GROUPS.has(group)) return
    activeContentGroup = group
    activeAdminSection = group === 'events' ? 'events' : group === 'releases' ? 'releases' : 'content'
    applyAdminSectionView()
  }

  async function api(path, options = {}) {
    const response = await fetch(path, {
      credentials: 'same-origin',
      headers: { Accept: 'application/json', ...(options.body ? { 'Content-Type': 'application/json' } : {}), ...(options.headers || {}) },
      ...options,
    })
    let data = null
    try { data = await response.json() } catch {}
    if (!response.ok) {
      const error = new Error(data?.error || `Помилка сервера (${response.status}).`)
      error.status = response.status
      throw error
    }
    return data || {}
  }

  const partnerErrors = {
    partner_fields: 'Перевір назву, код, суму, ліміт і дату.', partner_owner_immutable: 'Код уже належить іншому акаунту.',
    partner_kind_immutable: 'Тип створеного коду не змінюється. Створи новий код за іншим шаблоном.',
    partner_edit_conflict: 'Код уже існує або його змінили в іншій вкладці. Онови список і вибери «Змінити».',
    partner_limit_reserved: 'Ліміт не може бути меншим за вже зарезервовані активації.', partner_campaign_limit: 'Досягнуто ліміту 100 партнерських кодів.'
  }
  function partnerNotice(message, error = false) { $('#adminPartnerStatus').textContent = message; $('#adminPartnerStatus').classList.toggle('is-error', error) }
  async function loadPartners() {
    if (partnerLoading) return
    if (!canGame('configure')) { $('#adminPartnerList').innerHTML = ''; return partnerNotice('Цей розділ доступний власнику й повному адміну.') }
    partnerLoading = true; $('#adminPartnerDays').disabled = true; partnerNotice('Завантаження…')
    try {
      const result = await api(`/api/admin/partners?days=${$('#adminPartnerDays').value}`)
      partnerCampaigns = result.campaigns || []
      $('#adminPartnerList').innerHTML = partnerCampaigns.length ? partnerCampaigns.map(c => `<article class="admin-partner-card"><div class="form-heading"><strong>${escapeHtml(c.name)} · ${escapeHtml(c.code)}</strong><span>${c.enabled ? 'Активний' : 'На паузі'}</span></div><p>${c.kind === 'promo' ? 'Промокод для всіх' : 'Партнерське запрошення'} · ${c.ownerId ? `Акаунт: ${escapeHtml(c.ownerId)}` : 'Без партнера'}</p><label>Посилання<input readonly value="https://potuzhnodrop.com/?ref=${encodeURIComponent(c.code.toLowerCase())}"></label><div class="admin-partner-metrics">${(c.kind === 'promo' ? [['Активації', c.stats.activations], ['Видано PC', c.stats.issued]] : [['Переходи', c.stats.visits], ['Браузери ≈', c.stats.uniqueBrowsers], ['Нові акаунти', c.stats.accounts], ['Активації', c.stats.activations], ['Видано PC', c.stats.issued], ['LVL 3', c.stats.level3]]).map(([label, n]) => `<span>${label}<b>${escapeHtml(n)}</b></span>`).join('')}</div><p>Бонус ${c.reward} PC · резерви ${c.reserved} / ${c.limit} · до ${c.expiresAt ? escapeHtml(formatTime(c.expiresAt)) : 'без строку'}</p><button type="button" class="small-button" data-partner-edit="${escapeHtml(c.code)}">Змінити / призупинити</button></article>`).join('') : '<p class="empty-line">Кодів ще немає. Обери шаблон і створи перший код.</p>'
      partnerNotice('Дані оновлено.')
    } catch (e) { partnerNotice(partnerErrors[e.message] || e.message, true) }
    finally { partnerLoading = false; $('#adminPartnerDays').disabled = false }
  }
  function resetPartner() {
    partnerEditing = null; $('#adminPartnerForm').reset(); $('#adminPartnerKind').disabled = false; $('#adminPartnerCode').disabled = false; $('#adminPartnerOwner').disabled = false; $('#adminPartnerSearch').disabled = false
    $('#adminPartnerOwner').innerHTML = '<option value="">Без партнера</option>'; updatePartnerKind(); partnerNotice('Новий код: обери шаблон, суму PC й ліміт активацій.')
  }
  function updatePartnerKind() { $('#adminPartnerOwner').required = $('#adminPartnerKind').value !== 'promo' }
  $('#adminPartnerKind').addEventListener('change', updatePartnerKind); updatePartnerKind()
  $('#adminPartnerForm').addEventListener('submit', async event => {
    event.preventDefault(); if (!canGame('configure')) return
    const expiresAt = $('#adminPartnerExpiry').value ? new Date($('#adminPartnerExpiry').value).getTime() : 0
    const body = { action: 'save', kind: $('#adminPartnerKind').value, name: $('#adminPartnerName').value.trim(), code: $('#adminPartnerCode').value.trim().toUpperCase(), ownerId: $('#adminPartnerOwner').value,
      reward: Number($('#adminPartnerReward').value), limit: Number($('#adminPartnerLimit').value), expiresAt, enabled: $('#adminPartnerEnabled').checked, expectedUpdatedAt: partnerEditing?.updatedAt || 0 }
    if (!window.confirm(`Зберегти ${body.code}: ${body.reward} PC ${body.kind === 'promo' ? 'для всіх гравців' : 'для нових гравців'}, ліміт ${body.limit}, ${body.enabled ? 'активний' : 'на паузі'}?`)) return
    $('#adminPartnerSave').disabled = true
    try { await api('/api/admin/partners', { method: 'POST', body: JSON.stringify(body) }); resetPartner(); await loadPartners() }
    catch (e) { partnerNotice(partnerErrors[e.message] || e.message, true) }
    finally { $('#adminPartnerSave').disabled = false }
  })
  $('#adminPartnerReset').addEventListener('click', resetPartner)
  $('#adminPartnerDays').addEventListener('change', () => void loadPartners())
  $('#adminPartnerList').addEventListener('click', event => {
    const code = event.target.closest('[data-partner-edit]')?.dataset.partnerEdit, c = partnerCampaigns.find(c => c.code === code); if (!c) return
    partnerEditing = c; $('#adminPartnerName').value = c.name; $('#adminPartnerCode').value = c.code; $('#adminPartnerCode').disabled = true
    $('#adminPartnerKind').value = c.kind || 'partner'; $('#adminPartnerKind').disabled = true; updatePartnerKind()
    $('#adminPartnerOwner').innerHTML = `<option value="${escapeHtml(c.ownerId)}">${escapeHtml(c.ownerId || 'Без партнера')}</option>`; $('#adminPartnerOwner').disabled = true; $('#adminPartnerSearch').disabled = true
    $('#adminPartnerReward').value = c.reward; $('#adminPartnerLimit').value = c.limit; $('#adminPartnerEnabled').checked = c.enabled
    $('#adminPartnerExpiry').value = c.expiresAt ? new Date(c.expiresAt - new Date(c.expiresAt).getTimezoneOffset() * 60000).toISOString().slice(0, 16) : ''
    $('#adminPartnerName').focus(); partnerNotice('Редагування. Код і акаунт залишаються незмінними.')
  })
  $('#adminPartnerSearch').addEventListener('input', () => {
    clearTimeout(partnerSearchTimer); const request = ++partnerSearchGeneration
    partnerSearchTimer = setTimeout(async () => {
      try {
        const result = await api(`/api/admin/game/players?q=${encodeURIComponent($('#adminPartnerSearch').value.trim())}`)
        if (request !== partnerSearchGeneration || partnerEditing) return
        $('#adminPartnerOwner').innerHTML = '<option value="">Без партнера</option>' + (result.players || []).map(p => `<option value="${escapeHtml(p.accountId)}">${escapeHtml(p.nick || p.name || p.accountId)} · ${escapeHtml(p.accountId)}</option>`).join('')
      } catch (e) { partnerNotice(e.message, true) }
    }, 300)
  })

  function roleName(role) {
    return role?.label || '—'
  }

  function formatTime(value) {
    const date = new Date(Number(value) || 0)
    if (!Number.isFinite(date.getTime()) || date.getTime() < 1) return '—'
    return new Intl.DateTimeFormat('uk-UA', { dateStyle: 'short', timeStyle: 'short' }).format(date)
  }

  function showGate() {
    adminMain.classList.add('hidden')
    logoutButton.classList.add('hidden')
    if (inviteCode) {
      loginGate.classList.add('hidden')
      inviteGate.classList.remove('hidden')
      setHeader('Запрошення очікує', 'loading')
    } else {
      inviteGate.classList.add('hidden')
      loginGate.classList.remove('hidden')
      setHeader('Потрібен вхід', 'loading')
    }
  }

  function showPanel() {
    loginGate.classList.add('hidden')
    inviteGate.classList.add('hidden')
    adminMain.classList.remove('hidden')
    logoutButton.classList.remove('hidden')
  }

  function renderIdentity() {
    const me = state.me
    $('#myRole').textContent = roleName(me?.role)
    $('#myEmail').textContent = me?.role?.id === 'owner' ? 'Сесія власника' : (me?.email || 'Запрошений доступ')
    $('#myRoleDescription').textContent = me?.role?.description || 'Панель очікує підтвердження особи.'
  }

  function renderRoleSelect() {
    const allowed = state.roles.filter(role => state.assignableRoles.includes(role.id))
    roleSelect.replaceChildren()
    if (!allowed.length) {
      roleSelect.add(new Option('Твоя роль не видає доступи', ''))
      roleSelect.disabled = true
      submitButton.disabled = true
      return
    }
    allowed.forEach(role => roleSelect.add(new Option(role.label, role.id)))
    roleSelect.disabled = false
    submitButton.disabled = false
  }

  function renderRoles() {
    $('#rolesOverview').innerHTML = state.roles.map(role => `
      <article class="role-card${state.assignableRoles.includes(role.id) ? ' is-assignable' : ''}">
        <div class="role-title"><span>${escapeHtml(role.label)}</span><span class="role-rank">РІВЕНЬ ${escapeHtml(role.rank)}</span></div>
        <p>${escapeHtml(role.description)}</p>
      </article>`).join('')
  }

  function rowActions(member) {
    if (member.protected) return '<span class="protected-note"><i class="fa-solid fa-lock"></i> Захищено</span>'
    if (member.isCurrent) return '<span class="current-note"><i class="fa-solid fa-circle-user"></i> Це ти</span>'
    if (!member.canManage) return '<span class="current-note">Без прав</span>'
    const suspend = member.status === 'suspended'
      ? '<button class="small-button" data-member-action="activate">Відновити</button>'
      : '<button class="small-button" data-member-action="suspend">Призупинити</button>'
    return `<div class="row-actions">${suspend}<button class="small-button danger" data-member-action="revoke">Прибрати</button></div>`
  }

  function renderTeam() {
    const count = state.members.length
    $('#teamCount').textContent = `${count} ${count === 1 ? 'учасник' : count < 5 ? 'учасники' : 'учасників'}`
    if (!count) {
      teamList.innerHTML = '<p class="empty-line">Команда ще не має доступів.</p>'
      return
    }
    teamList.innerHTML = state.members.map(member => `
      <article class="team-row" data-email="${escapeHtml(member.email)}">
        <div><strong class="member-name">${escapeHtml(member.name || (member.protected ? 'Власник' : 'Без імені'))}</strong><span class="member-email">${escapeHtml(member.email || 'Головний доступ')}</span></div>
        <span class="role-badge${member.role.id === 'owner' ? ' owner' : ''}">${escapeHtml(roleName(member.role))}</span>
        <span class="status-badge${member.status === 'suspended' ? ' suspended' : ''}">${member.status === 'suspended' ? 'Призупинено' : 'Активний'}</span>
        ${rowActions(member)}
      </article>`).join('')
  }

  function renderAudit() {
    if (!state.audit.length) {
      auditList.innerHTML = '<p class="empty-line">Поки що немає дій у журналі.</p>'
      return
    }
    auditList.innerHTML = state.audit.map(entry => `
      <article class="audit-row">
        <span class="audit-marker"></span>
        <div><strong>${escapeHtml(entry.actor)} ${escapeHtml(actionLabels[entry.action] || entry.action)}</strong><p>${entry.target ? `Для: ${escapeHtml(entry.target)}` : ''}${entry.detail ? `${entry.target ? ' · ' : ''}${escapeHtml(entry.detail)}` : ''}</p></div>
        <time datetime="${new Date(Number(entry.at) || 0).toISOString()}">${escapeHtml(formatTime(entry.at))}</time>
      </article>`).join('')
  }

  const canGame = capability => state.gameCapabilities?.[capability] === true

  // The Worker remains the only authority for every mutation. This client-side
  // fallback merely keeps an owner/full-admin UI usable during a short
  // Cloudflare Durable Object version transition when an older `/me` response
  // has not started returning the new capability field yet.
  function fallbackGameCapabilities(roleId) {
    if (roleId === 'owner' || roleId === 'full_admin') return { read: true, grant: true, configure: true, inventory: true, moderate: true }
    if (roleId === 'admin') return { read: true, grant: true, configure: false, inventory: false, moderate: false }
    if (roleId === 'moderator') return { read: true, grant: false, configure: false, inventory: false, moderate: false }
    return { read: false, grant: false, configure: false, inventory: false, moderate: false }
  }

  function resolveGameCapabilities(reported, roleId) {
    const fallback = fallbackGameCapabilities(roleId)
    if (!reported || typeof reported !== 'object') return fallback
    const fields = ['read', 'grant', 'configure', 'inventory', 'moderate']
    if (!fields.some(field => typeof reported[field] === 'boolean')) return fallback
    // During a Worker rollout, an older Durable Object can briefly return an
    // incomplete capability object. The server remains authoritative for every
    // request; this only prevents an eligible role from seeing a false red lock.
    return Object.fromEntries(fields.map(field => [field, reported[field] === true || fallback[field] === true]))
  }

  function setOptions(element, options, selected = '') {
    if (!element) return
    element.replaceChildren()
    options.forEach(option => element.add(new Option(option.label, option.value, false, option.value === selected)))
  }

  function updateProgressAmountInput() {
    const progress = $('#progressAmount')
    if (!progress) return
    const isLevel = $('#progressOperation').value.startsWith('level_')
    progress.min = isLevel ? '1' : '0'
    progress.max = isLevel ? '83334' : '100000000'
    if (isLevel && integer(progress.value) < 1) progress.value = '1'
  }

  function renderGamePermissions() {
    const canRead = canGame('read')
    eventPreviewPanel.classList.toggle('hidden', !canGame('configure'))
    gamePanel.classList.toggle('hidden', !state.me)
    gameUnavailable.classList.toggle('hidden', canRead)
    if (!canRead) {
      playerWorkspace.classList.add('hidden')
      return
    }
    const economyOptions = [{ value: 'pc_add', label: 'Додати PC' }]
    const progressOptions = [{ value: 'xp_add', label: 'Додати XP' }, { value: 'level_add', label: 'Додати рівні' }, { value: 'tickets_add', label: 'Додати квитки' }]
    const passOptions = [{ value: 'pass_xp_add', label: 'Додати XP' }]
    if (canGame('configure')) {
      economyOptions.push({ value: 'pc_set', label: 'Встановити PC' })
      progressOptions.push({ value: 'xp_set', label: 'Встановити XP' }, { value: 'level_set', label: 'Встановити рівень' }, { value: 'tickets_set', label: 'Встановити квитки' })
      passOptions.push({ value: 'pass_xp_set', label: 'Встановити XP' })
    }
    setOptions($('#economyOperation'), economyOptions)
    setOptions($('#progressOperation'), progressOptions)
    setOptions($('#passOperation'), passOptions)
    $('#premiumDisableButton').classList.toggle('hidden', !canGame('configure'))
    $('#prestigeForm').classList.toggle('hidden', !canGame('configure'))
    $('#moderationForm').classList.toggle('hidden', !canGame('moderate'))
    $('#visibilityPanel').classList.toggle('hidden', !canGame('configure'))
    $('#skinManagerTitle').closest('.skin-manager').classList.toggle('is-readonly', !canGame('grant'))
    $('#skinSearch').disabled = !canGame('grant') || !state.player?.accountId
    $('#grantSkinButton').disabled = !canGame('grant') || !state.player?.accountId || !state.selectedSkinId
    $('#openMyProfileButton').disabled = !canRead || !localGameAccountId()
    $('#openMyProfileButton').title = localGameAccountId() ? 'Відкрити свій Steam-акаунт' : 'Спершу увійди через Steam на головному сайті.'
    updateProgressAmountInput()
  }

  const integer = value => Math.max(0, Math.round(Number(value) || 0))
  const compact = value => new Intl.NumberFormat('uk-UA').format(integer(value))
  const skinImage = source => source ? `/api/skin-image?src=${encodeURIComponent(source)}` : ''

  function renderPlayer() {
    const player = state.player
    playerWorkspace.classList.toggle('hidden', !player)
    if (!player) return
    const own = isOwnPlayer(player)
    const blocked = player.moderation?.blocked === true
    const hiddenFromSite = player.visibility?.hidden === true
    playerSummary.innerHTML = `
      <div class="player-heading"><div><p class="eyebrow">${own ? 'ТВІЙ СЕРВЕРНИЙ ПРОФІЛЬ' : 'АКТИВНИЙ ПРОФІЛЬ'}</p><h3>${escapeHtml(player.name)}</h3>${own ? '<span class="player-state"><i class="fa-solid fa-user-check"></i> Це твій профіль</span>' : ''}${blocked ? `<span class="player-state"><i class="fa-solid fa-ban"></i> Заблоковано: ${escapeHtml(player.moderation?.reason || 'без причини')}</span>` : ''}${hiddenFromSite ? '<span class="player-state"><i class="fa-solid fa-eye-slash"></i> Приховано з сайту</span>' : ''}<code>${escapeHtml(player.accountId)}</code></div><span class="profile-revision">версія ${escapeHtml(player.revision)}</span></div>
      <div class="player-stats">
        <div><span>БАЛАНС</span><strong>${compact(player.balance)} PC</strong></div>
        <div><span>РІВЕНЬ</span><strong>${compact(player.level)} <small>${compact(player.xp)} XP</small></strong></div>
        <div><span>ПРЕСТИЖ</span><strong>P${compact(player.prestige)}</strong></div>
        <div><span>КВИТКИ</span><strong>${compact(player.caseTickets)}</strong></div>
        <div><span>BATTLE PASS</span><strong>${compact(player.battlePass?.xp)} XP <small>${player.battlePass?.premium ? 'активний' : 'неактивний'}</small></strong></div>
      </div>`
    $('#inventoryCount').textContent = `${compact(player.inventoryTotal)} скінів`
    $('#premiumEnableButton').classList.toggle('hidden', player.battlePass?.premium === true)
    $('#premiumDisableButton').classList.toggle('hidden', !canGame('configure') || player.battlePass?.premium !== true)
    const moderationState = $('#moderationState')
    if (moderationState) {
      moderationState.classList.toggle('is-blocked', blocked)
      moderationState.textContent = blocked
        ? `Заблоковано: ${player.moderation?.reason || 'без вказаної причини'}`
        : 'Гравець не заблокований'
    }
    $('#blockPlayerButton').classList.toggle('hidden', blocked)
    $('#unblockPlayerButton').classList.toggle('hidden', !blocked)
    $('#blockReason').value = blocked ? String(player.moderation?.reason || '') : ''
    const visibilityState = $('#visibilityState')
    if (visibilityState) {
      visibilityState.classList.toggle('is-hidden', hiddenFromSite)
      visibilityState.textContent = hiddenFromSite ? 'Профіль приховано з рейтингу й live-стрічки' : 'Профіль видно на сайті'
    }
    $('#hideFromSiteButton').classList.toggle('hidden', hiddenFromSite)
    $('#showOnSiteButton').classList.toggle('hidden', !hiddenFromSite)
    $('#grantSkinLabel').textContent = own ? 'Видати собі скін' : 'Видати скін'
    const items = Array.isArray(player.inventory) ? player.inventory : []
    playerInventory.innerHTML = items.length
      ? items.map(item => `<article class="admin-skin" data-item-id="${escapeHtml(item.id)}"><img src="${escapeHtml(skinImage(item.img))}" alt="" loading="lazy"><div><strong>${escapeHtml(item.name)}</strong><span style="color:${escapeHtml(item.rarityColor || '#b0c3d9')}">${escapeHtml(item.rarity)} · ${compact(item.price)} PC</span></div>${canGame('inventory') ? '<button class="small-button danger" type="button" data-remove-skin title="Прибрати скін"><i class="fa-solid fa-trash"></i></button>' : ''}</article>`).join('')
      : '<p class="empty-line">У профілі поки що немає скінів.</p>'
  }

  function renderCatalog() {
    const selected = state.selectedSkinId
    const items = state.catalog || []
    if (!items.length) {
      skinSearchResults.innerHTML = '<p class="empty-line">Нічого не знайдено.</p>'
      return
    }
    skinSearchResults.innerHTML = items.map(item => `<button type="button" class="catalog-skin${item.id === selected ? ' is-selected' : ''}" data-skin-id="${escapeHtml(item.id)}"><img src="${escapeHtml(skinImage(item.img))}" alt="" loading="lazy"><span><strong>${escapeHtml(item.name)}</strong><small>${escapeHtml(item.weapon)} · ${compact(item.price)} PC</small></span><i class="fa-solid ${item.id === selected ? 'fa-circle-check' : 'fa-circle'}"></i></button>`).join('')
  }

  function renderPlayerDirectory() {
    const canRead = canGame('read')
    const directory = $('#playerDirectoryList').closest('.player-directory')
    directory.classList.toggle('hidden', !canRead)
    if (!canRead) return
    $('#playerDirectoryCount').textContent = `${compact(state.playersTotal)} ${state.playersTotal === 1 ? 'гравець' : state.playersTotal < 5 ? 'гравці' : 'гравців'}`
    const players = Array.isArray(state.players) ? state.players : []
    if (!players.length) {
      playerDirectoryList.innerHTML = '<p class="empty-line">Поки що немає серверних профілів. Гравець з’явиться тут після створення хмарного профілю або входу через Steam.</p>'
      return
    }
    playerDirectoryList.innerHTML = players.map(player => {
      const profileLabel = player.accountType === 'steam' ? 'Steam-акаунт' : 'Cloud Profile'
      const detail = `${profileLabel} · LVL ${compact(player.level)}${player.prestige ? ` · P${compact(player.prestige)}` : ''} · ${compact(player.inventoryTotal)} скінів`
      const active = state.player?.accountId === player.accountId ? ' is-active' : ''
      const blocked = player.blocked === true ? ' is-blocked' : ''
      const hidden = player.hidden === true
      const card = `<i class="${player.accountType === 'steam' ? 'fa-brands fa-steam' : 'fa-solid fa-cloud'}"></i><span><strong>${escapeHtml(player.name)}</strong><small>${escapeHtml(detail)}</small></span><i class="fa-solid fa-chevron-right directory-open"></i>`
      return `<button type="button" class="directory-player${active}${blocked}" data-player-id="${escapeHtml(player.accountId)}">${card}${blocked ? '<i class="fa-solid fa-ban blocked-mark" title="Заблоковано"></i>' : ''}${hidden ? '<i class="fa-solid fa-eye-slash blocked-mark" title="Приховано з сайту"></i>' : ''}</button>`
    }).join('')
  }

  async function loadPlayerDirectory({ quiet = false } = {}) {
    if (!canGame('read')) return
    const query = $('#playerDirectorySearch').value.trim()
    if (!quiet) playerDirectoryList.innerHTML = '<p class="loading-line"><i class="fa-solid fa-spinner fa-spin"></i> Завантаження гравців…</p>'
    try {
      const data = await api(`/api/admin/game/players?q=${encodeURIComponent(query)}`)
      if ($('#playerDirectorySearch').value.trim() !== query) return
      state.players = data.players || []
      state.playersTotal = integer(data.total)
      renderPlayerDirectory()
    } catch (error) {
      playerDirectoryList.innerHTML = `<p class="empty-line">${escapeHtml(error.message)}</p>`
    }
  }

  async function loadPlayerById(accountId, { quiet = false } = {}) {
    const cleanId = String(accountId || '').trim()
    if (!cleanId) return
    $('#profileAccountId').value = cleanId
    const button = $('#profileLookupButton')
    button.disabled = true
    try {
      const data = await api(`/api/admin/game/player?accountId=${encodeURIComponent(cleanId)}`)
      state.player = data.player || null
      state.catalog = []
      state.selectedSkinId = ''
      renderGame()
      if (!quiet) showToast(isOwnPlayer(state.player) ? 'Відкрито твій серверний профіль.' : 'Профіль гравця відкрито.')
    } catch (error) {
      state.player = null
      renderGame()
      if (error.status === 401) showGate()
      if (!quiet) showToast(error.message, 'error')
    } finally {
      button.disabled = false
    }
  }

  function renderGame() {
    renderGamePermissions()
    renderPlayerDirectory()
    renderPlayer()
    renderCatalog()
  }

  const contentFeatureLabels = {
    cases: 'Каталог кейсів',
    upgrader: 'Апгрейдер',
    battle: 'Бої 1v1',
    royale: 'Battle Royale',
    contract: 'Контракти',
    tasks: 'Завдання',
    battlePass: 'Battle Pass',
    seasonalEvents: 'Сезонні події',
  }

  function copyContent(value) {
    return JSON.parse(JSON.stringify(value || {}))
  }

  function splitContentList(value, limit = 8) {
    return [...new Set(String(value || '').split(',').map(entry => entry.trim()).filter(Boolean))].slice(0, limit)
  }

  const optionList = (values, selected) => values.map(value => ({ value, label: value })).concat(selected && !values.includes(selected) ? [{ value: selected, label: selected }] : [])
  const inputDateTime = value => {
    const date = new Date(Number(value) || 0)
    if (!Number.isFinite(date.getTime()) || date.getTime() < 1) return ''
    const offset = date.getTimezoneOffset() * 60_000
    return new Date(date.getTime() - offset).toISOString().slice(0, 16)
  }
  const readDateTime = value => {
    const timestamp = new Date(String(value || '')).getTime()
    return Number.isFinite(timestamp) ? timestamp : 0
  }
  const readWindow = (startSelector, endSelector) => ({ startsAt: readDateTime($(startSelector).value), endsAt: readDateTime($(endSelector).value) })
  const writeWindow = (value, startSelector, endSelector) => {
    $(startSelector).value = inputDateTime(value?.startsAt)
    $(endSelector).value = inputDateTime(value?.endsAt)
  }
  const contentWindowLabel = value => {
    if (!value?.startsAt && !value?.endsAt) return 'без розкладу'
    const start = value?.startsAt ? `з ${formatTime(value.startsAt)}` : 'вже активно'
    return value?.endsAt ? `${start} · до ${formatTime(value.endsAt)}` : start
  }

  function renderContentSelects(catalog, draft) {
    setOptions($('#customCaseCategory'), optionList(catalog.categories || [], 'hot'), editingCustomCaseId ? (draft.customCases || []).find(entry => entry.id === editingCustomCaseId)?.category : 'hot')
    setOptions($('#customCaseTheme'), optionList(catalog.themes || [], 'gold'), editingCustomCaseId ? (draft.customCases || []).find(entry => entry.id === editingCustomCaseId)?.theme : 'gold')
    setOptions($('#customCasePoolKind'), optionList(catalog.poolKinds || [], 'weapons'), editingCustomCaseId ? (draft.customCases || []).find(entry => entry.id === editingCustomCaseId)?.poolKind : 'weapons')
    const tones = catalog.tones || ['cyan']
    const pages = catalog.pages || ['hub']
    setOptions($('#announcementTone'), optionList(tones, draft.announcement?.tone || 'cyan'), draft.announcement?.tone || 'cyan')
    setOptions($('#announcementCtaPage'), optionList(pages, draft.announcement?.ctaPage || 'hub'), draft.announcement?.ctaPage || 'hub')
    const promo = (draft.promos || []).find(entry => entry.id === editingPromoId)
    setOptions($('#promoTone'), optionList(tones, promo?.tone || 'cyan'), promo?.tone || 'cyan')
    setOptions($('#promoCtaPage'), optionList(pages, promo?.ctaPage || 'hub'), promo?.ctaPage || 'hub')
  }

  function populateCustomCaseEditor(draft) {
    const form = $('#customCaseForm')
    const editing = (draft.customCases || []).find(entry => entry.id === editingCustomCaseId)
    const cancel = $('#cancelCustomCaseEditButton')
    $('#addCustomCaseButton').innerHTML = editing ? '<i class="fa-solid fa-floppy-disk"></i> Зберегти кейс' : '<i class="fa-solid fa-plus"></i> Додати до чернетки'
    cancel.classList.toggle('hidden', !editing)
    if (!editing) return
    $('#customCaseId').value = editing.id
    $('#customCaseId').readOnly = true
    $('#customCaseName').value = editing.name || ''
    $('#customCaseDescription').value = editing.description || ''
    $('#customCaseCategory').value = editing.category || 'hot'
    $('#customCaseTheme').value = editing.theme || 'gold'
    $('#customCaseBadge').value = editing.badge || ''
    $('#customCasePoolKind').value = editing.poolKind || 'weapons'
    $('#customCaseWeapons').value = (editing.weapons || []).join(', ')
    $('#customCaseRarities').value = (editing.rarities || []).join(', ')
    $('#customCaseTerms').value = (editing.terms || []).join(', ')
    $('#customCaseArtwork').value = editing.artwork || ''
    $('#customCaseEnabled').checked = editing.enabled !== false
    writeWindow(editing, '#customCaseStartsAt', '#customCaseEndsAt')
  }

  function resetCustomCaseEditor() {
    editingCustomCaseId = ''
    const form = $('#customCaseForm')
    form.reset()
    $('#customCaseId').readOnly = false
    $('#customCaseEnabled').checked = true
    $('#cancelCustomCaseEditButton').classList.add('hidden')
    $('#addCustomCaseButton').innerHTML = '<i class="fa-solid fa-plus"></i> Додати до чернетки'
  }

  function populateOperationalForms(draft) {
    const announcement = draft.announcement || {}
    $('#announcementEnabled').checked = announcement.enabled === true
    $('#announcementTitle').value = announcement.title || ''
    $('#announcementBody').value = announcement.body || ''
    $('#announcementCtaLabel').value = announcement.ctaLabel || ''
    $('#announcementTone').value = announcement.tone || 'cyan'
    $('#announcementCtaPage').value = announcement.ctaPage || 'hub'
    writeWindow(announcement, '#announcementStartsAt', '#announcementEndsAt')

    const season = draft.season || {}
    const battlePass = draft.battlePass || {}
    const economy = draft.economy || {}
    $('#seasonTitle').value = season.title || ''
    $('#seasonSubtitle').value = season.subtitle || ''
    writeWindow(season, '#seasonStartsAt', '#seasonEndsAt')
    $('#battlePassTitle').value = battlePass.title || ''
    $('#battlePassSubtitle').value = battlePass.subtitle || ''
    writeWindow(battlePass, '#battlePassStartsAt', '#battlePassEndsAt')
    $('#economyCasePriceMultiplier').value = Number(economy.casePriceMultiplier || 1).toFixed(2)
    $('#economyTaskRewardMultiplier').value = Number(economy.taskRewardMultiplier || 1).toFixed(2)

    const promo = (draft.promos || []).find(entry => entry.id === editingPromoId)
    $('#addPromoButton').innerHTML = promo ? '<i class="fa-solid fa-floppy-disk"></i> Зберегти кампанію' : '<i class="fa-solid fa-plus"></i> Додати кампанію'
    $('#cancelPromoEditButton').classList.toggle('hidden', !promo)
    if (!promo) return
    $('#promoId').value = promo.id
    $('#promoId').readOnly = true
    $('#promoLabel').value = promo.label || ''
    $('#promoTitle').value = promo.title || ''
    $('#promoBody').value = promo.body || ''
    $('#promoTone').value = promo.tone || 'cyan'
    $('#promoCtaLabel').value = promo.ctaLabel || ''
    $('#promoCtaPage').value = promo.ctaPage || 'hub'
    $('#promoEnabled').checked = promo.enabled !== false
    writeWindow(promo, '#promoStartsAt', '#promoEndsAt')
  }

  function resetPromoEditor() {
    editingPromoId = ''
    $('#promoForm').reset()
    $('#promoId').readOnly = false
    $('#promoEnabled').checked = true
    $('#cancelPromoEditButton').classList.add('hidden')
    $('#addPromoButton').innerHTML = '<i class="fa-solid fa-plus"></i> Додати кампанію'
  }

  function renderContentRelease(draft) {
    const summary = state.contentSummary || {}
    contentSummary.innerHTML = [
      ['Активна версія', `v${Number(summary.activeRevision || 0)}`],
      ['Режимів онлайн', String(Number(summary.modesOnline || 0))],
      ['Авторських кейсів', String(Number(summary.visibleCustomCases || 0))],
      ['Приховано кейсів', String(Number(summary.hiddenBuiltInCases || 0))],
      ['Промо активні', String(Number(summary.activePromos || 0))],
      ['Чернетка', `v${Number(draft.revision || 0)}`],
    ].map(([label, value]) => `<span>${label}<strong>${escapeHtml(value)}</strong></span>`).join('')
    const scheduled = state.content?.scheduled
    $('#contentScheduleState').textContent = scheduled ? (scheduled.publishAt <= Date.now() ? 'Розклад уже активний' : `Заплановано: ${formatTime(scheduled.publishAt)}`) : 'Без розкладу'
    $('#cancelScheduleButton').classList.toggle('hidden', !scheduled)
    contentHistory.innerHTML = (state.content?.history || []).length
      ? state.content.history.map(entry => `<article class="content-history-row"><i class="fa-solid fa-clock-rotate-left"></i><div><strong>Версія ${escapeHtml(entry.revision)} · ${escapeHtml(entry.config?.customCases?.length || 0)} кейсів</strong><small>${escapeHtml(formatTime(entry.publishedAt))} · ${escapeHtml(entry.publishedBy || 'Адміністратор')}</small></div><button type="button" class="small-button" data-content-rollback="${escapeHtml(entry.revision)}">Відкотити</button></article>`).join('')
      : '<p class="empty-line">Історія з’явиться після першої публікації.</p>'
  }

  function renderContent() {
    const canConfigure = canGame('configure')
    contentPanel.classList.toggle('hidden', !state.me)
    contentUnavailable.classList.toggle('hidden', canConfigure)
    contentWorkspace.classList.toggle('hidden', !canConfigure)
    if (!state.me || !canConfigure || !state.content || !state.contentCatalog) return

    const draft = state.content.draft || {}
    const published = state.content.published || {}
    const catalog = state.contentCatalog
    $('#contentPublishedRevision').textContent = `v${Number(published.revision || 0)}`
    $('#contentDraftRevision').textContent = `v${Number(draft.revision || 0)}`
    renderContentSelects(catalog, draft)

    featureToggles.innerHTML = (catalog.features || []).map(feature => {
      const enabled = draft.features?.[feature] !== false
      return `<label class="feature-toggle${enabled ? '' : ' is-off'}"><input type="checkbox" data-content-feature="${escapeHtml(feature)}" ${enabled ? 'checked' : ''}><span>${escapeHtml(contentFeatureLabels[feature] || feature)}</span><i class="fa-solid ${enabled ? 'fa-eye' : 'fa-eye-slash'}"></i></label>`
    }).join('')

    const hidden = new Set(draft.hiddenCaseIds || [])
    builtInCaseToggles.innerHTML = (catalog.builtInCases || []).map(caseConfig => {
      const enabled = !hidden.has(caseConfig.id)
      return `<label class="built-in-case-toggle${enabled ? '' : ' is-off'}"><input type="checkbox" data-built-in-case="${escapeHtml(caseConfig.id)}" ${enabled ? 'checked' : ''}><span>${escapeHtml(caseConfig.name)}<small>${escapeHtml(caseConfig.category)}</small></span><i class="fa-solid ${enabled ? 'fa-eye' : 'fa-eye-slash'}"></i></label>`
    }).join('')

    const customCases = Array.isArray(draft.customCases) ? draft.customCases : []
    $('#customCaseCount').textContent = `${customCases.length} / 24`
    customCaseList.innerHTML = customCases.length
      ? customCases.map(caseConfig => `<article class="custom-case-row${caseConfig.enabled === false ? ' is-off' : ''}" data-custom-case="${escapeHtml(caseConfig.id)}"><i class="fa-solid fa-box-open"></i><div><strong>${escapeHtml(caseConfig.name)}</strong><small>${escapeHtml(caseConfig.id)} · ${escapeHtml(caseConfig.poolKind)} · ${escapeHtml(contentWindowLabel(caseConfig))}</small></div><div class="row-actions"><button class="small-button" type="button" data-toggle-custom-case title="${caseConfig.enabled === false ? 'Показати' : 'Архівувати'}"><i class="fa-solid ${caseConfig.enabled === false ? 'fa-eye' : 'fa-box-archive'}"></i></button><button class="small-button" type="button" data-edit-custom-case>Змінити</button><button class="small-button" type="button" data-duplicate-custom-case>Копія</button><button class="small-button danger" type="button" data-remove-custom-case title="Прибрати з чернетки"><i class="fa-solid fa-trash"></i></button></div></article>`).join('')
      : '<p class="empty-line">Власних кейсів у чернетці ще немає.</p>'

    const promos = Array.isArray(draft.promos) ? draft.promos : []
    $('#promoCount').textContent = `${promos.length} / 6`
    promoList.innerHTML = promos.length
      ? promos.map(promo => `<article class="custom-case-row${promo.enabled === false ? ' is-off' : ''}" data-promo="${escapeHtml(promo.id)}"><i class="fa-solid fa-bullhorn"></i><div><strong>${escapeHtml(promo.title)}</strong><small>${escapeHtml(promo.label)} · ${escapeHtml(contentWindowLabel(promo))}</small></div><div class="row-actions"><button class="small-button" type="button" data-toggle-promo title="${promo.enabled === false ? 'Показати' : 'Приховати'}"><i class="fa-solid ${promo.enabled === false ? 'fa-eye' : 'fa-eye-slash'}"></i></button><button class="small-button" type="button" data-edit-promo>Змінити</button><button class="small-button danger" type="button" data-remove-promo><i class="fa-solid fa-trash"></i></button></div></article>`).join('')
      : '<p class="empty-line">Промо-кампаній у чернетці ще немає.</p>'
    populateCustomCaseEditor(draft)
    populateOperationalForms(draft)
    renderContentRelease(draft)
  }

  function updateDraft(mutator) {
    if (!state.content?.draft) return
    const nextDraft = copyContent(state.content.draft)
    mutator(nextDraft)
    state.content = { ...state.content, draft: nextDraft }
    renderContent()
  }

  async function saveContent(action, successMessage, extra = {}) {
    if (!state.content?.draft || !canGame('configure')) return
    const buttons = ['#saveContentDraftButton', '#publishContentButton', '#resetContentDraftButton', '#scheduleContentButton', '#cancelScheduleButton'].map($)
    buttons.forEach(button => { if (button) button.disabled = true })
    try {
      const payload = { action, revision: state.content.draft.revision, ...extra }
      if (action === 'save_draft' || action === 'publish' || action === 'schedule_publish') payload.draft = state.content.draft
      const data = await api('/api/admin/content', { method: 'POST', body: JSON.stringify(payload) })
      state.content = data.content || state.content
      state.audit = data.audit || state.audit
      state.contentSummary = data.summary || state.contentSummary
      renderContent()
      renderAudit()
      showToast(successMessage)
    } catch (error) {
      showToast(error.message, 'error')
    } finally {
      buttons.forEach(button => { if (button) button.disabled = false })
    }
  }

  function renderAll() {
    renderIdentity()
    renderRoleSelect()
    renderRoles()
    renderTeam()
    renderAudit()
    renderGame()
    renderContent()
    applyAdminSectionView()
  }

  function renderInvite(invite) {
    if (!invite?.url) return
    $('#inviteUrl').value = invite.url
    $('#inviteExpiry').textContent = `Дійсне до ${formatTime(invite.expiresAt)} · після активації стане недійсним.`
    $('#inviteResult').classList.remove('hidden')
  }

  async function load({ quiet = false } = {}) {
    setNotice('')
    refreshButton.disabled = true
    setHeader('Оновлення…')
    try {
      const [me, team, audit] = await Promise.all([api('/api/admin/me'), api('/api/admin/team'), api('/api/admin/audit')])
      state.me = me.me
      state.roles = team.roles || me.roles || []
      state.members = team.members || []
      state.assignableRoles = team.assignableRoles || me.assignableRoles || []
      state.audit = audit.audit || []
      const roleId = me.me?.role?.id || me.me?.roleId || (typeof me.me?.role === 'string' ? me.me.role : '')
      state.gameCapabilities = resolveGameCapabilities(me.gameCapabilities, roleId)
      if (canGame('configure')) {
        const content = await api('/api/admin/content')
        state.content = content.content || null
        state.contentCatalog = content.catalog || null
        state.contentSummary = content.summary || null
      } else {
        state.content = null
        state.contentCatalog = null
        state.contentSummary = null
      }
      renderAll()
      showPanel()
      if (activeAdminSection === 'partners') void loadPartners()
      setHeader('Захищена сесія', 'ready')
      void loadPlayerDirectory({ quiet: true })
      const ownProfileId = localGameAccountId()
      if (ownProfileId) void loadPlayerById(ownProfileId, { quiet: true })
    } catch (error) {
      state.roles = []
      state.assignableRoles = []
      state.gameCapabilities = {}
      state.content = null
      state.contentCatalog = null
      state.contentSummary = null
      showGate()
      if (error.status !== 401 && !quiet) showToast(error.message, 'error')
    } finally {
      refreshButton.disabled = false
    }
  }

  async function mutateMember(payload, successMessage) {
    submitButton.disabled = true
    try {
      const data = await api('/api/admin/members', { method: 'POST', body: JSON.stringify(payload) })
      state.members = data.members || state.members
      state.audit = data.audit || state.audit
      state.assignableRoles = data.assignableRoles || state.assignableRoles
      renderAll()
      renderInvite(data.invite)
      showToast(successMessage)
      return true
    } catch (error) {
      if (error.status === 401) showGate()
      showToast(error.message, 'error')
      return false
    } finally {
      submitButton.disabled = !state.assignableRoles.length
    }
  }

  $('#ownerLoginForm').addEventListener('submit', async event => {
    event.preventDefault()
    const button = $('#ownerLoginButton')
    const password = $('#ownerPassword').value
    if (!password) return
    button.disabled = true
    try {
      await api('/api/admin/login', { method: 'POST', body: JSON.stringify({ password }) })
      $('#ownerPassword').value = ''
      await load({ quiet: true })
    } catch (error) {
      showToast(error.message, 'error')
    } finally {
      button.disabled = false
    }
  })

  $('#activateInviteButton').addEventListener('click', async () => {
    const button = $('#activateInviteButton')
    button.disabled = true
    try {
      await api('/api/admin/activate-invite', { method: 'POST', body: JSON.stringify({ invite: inviteCode }) })
      window.history.replaceState({}, document.title, '/admin')
      inviteCode = ''
      await load({ quiet: true })
    } catch (error) {
      showToast(error.message, 'error')
    } finally {
      button.disabled = false
    }
  })

  memberForm.addEventListener('submit', async event => {
    event.preventDefault()
    const email = $('#memberEmail').value.trim()
    const role = roleSelect.value
    const name = $('#memberName').value.trim()
    if (!email || !role) return
    const saved = await mutateMember({ action: 'grant', email, role, name }, 'Запрошення створено. Скопіюй посилання та передай його людині.')
    if (saved) {
      // inviteUrl is in this form too. A full reset would erase the one-time
      // URL immediately after the server returned it.
      $('#memberEmail').value = ''
      $('#memberName').value = ''
      renderRoleSelect()
    }
  })

  teamList.addEventListener('click', async event => {
    const button = event.target.closest('[data-member-action]')
    if (!button) return
    const row = button.closest('[data-email]')
    const email = row?.dataset.email
    const action = button.dataset.memberAction
    if (!email || !action) return
    const label = action === 'revoke' ? 'прибрати доступ' : action === 'suspend' ? 'призупинити доступ' : 'відновити доступ'
    if (!window.confirm(`Точно ${label} для ${email}?`)) return
    await mutateMember({ action, email }, `Дію виконано: ${label}.`)
  })

  async function refreshAuditAfterGameAction() {
    try {
      const data = await api('/api/admin/audit')
      state.audit = data.audit || state.audit
    } catch {}
  }

  async function mutateGame(operation, extra = {}, { confirmText = '' } = {}) {
    if (!state.player?.accountId) return showToast('Спочатку обери гравця зі списку або відкрий «Мій профіль».', 'error')
    if (confirmText && !window.confirm(confirmText)) return
    const buttons = [...playerWorkspace.querySelectorAll('button')]
    buttons.forEach(button => { if (button) button.disabled = true })
    try {
      const data = await api('/api/admin/game/mutate', {
        method: 'POST',
        body: JSON.stringify({ accountId: state.player.accountId, operation, ...extra })
      })
      state.player = data.player || state.player
      try {
        localStorage.setItem(GAME_REFRESH_STORAGE, JSON.stringify({ accountId: state.player.accountId, revision: state.player.revision, at: Date.now() }))
      } catch {}
      await refreshAuditAfterGameAction()
      renderAll()
      void loadPlayerDirectory({ quiet: true })
      showToast(data.detail || 'Профіль оновлено на сервері.')
    } catch (error) {
      if (error.status === 401) showGate()
      showToast(error.message, 'error')
    } finally {
      buttons.forEach(button => { if (button) button.disabled = false })
      renderGamePermissions()
    }
  }

  $('#profileLookupForm').addEventListener('submit', async event => {
    event.preventDefault()
    const accountId = $('#profileAccountId').value.trim()
    if (!accountId) return
    await loadPlayerById(accountId)
  })

  $('#playerDirectoryRefresh').addEventListener('click', () => void loadPlayerDirectory())
  $('#openMyProfileButton').addEventListener('click', () => {
    const accountId = localGameAccountId()
    if (!accountId) return showToast('Спершу увійди через Steam на головному сайті.', 'error')
    void loadPlayerById(accountId)
  })
  $('#playerDirectorySearch').addEventListener('input', () => {
    window.clearTimeout(playerDirectorySearchTimer)
    playerDirectorySearchTimer = window.setTimeout(() => void loadPlayerDirectory(), 260)
  })
  playerDirectoryList.addEventListener('click', event => {
    const card = event.target.closest('[data-player-id]')
    if (!card) return
    void loadPlayerById(card.dataset.playerId)
  })

  $('#economyForm').addEventListener('submit', event => {
    event.preventDefault()
    const operation = $('#economyOperation').value
    const amount = integer($('#economyAmount').value)
    if (!operation) return
    void mutateGame(operation, { amount }, { confirmText: operation.endsWith('_set') ? `Встановити баланс на ${compact(amount)} PC?` : '' })
  })

  $('#progressForm').addEventListener('submit', event => {
    event.preventDefault()
    const operation = $('#progressOperation').value
    const amount = integer($('#progressAmount').value)
    if (!operation) return
    const label = operation === 'level_set' ? `Встановити рівень ${compact(amount)}?` : operation.endsWith('_set') ? 'Точно замінити значення прогресу?' : ''
    void mutateGame(operation, { amount }, { confirmText: label })
  })

  $('#progressOperation').addEventListener('change', updateProgressAmountInput)

  $('#passForm').addEventListener('submit', event => {
    event.preventDefault()
    const operation = $('#passOperation').value
    const amount = integer($('#passAmount').value)
    if (!operation) return
    void mutateGame(operation, { amount }, { confirmText: operation.endsWith('_set') ? 'Точно замінити XP Battle Pass?' : '' })
  })

  $('#prestigeForm').addEventListener('submit', event => {
    event.preventDefault()
    const amount = integer($('#prestigeAmount').value)
    void mutateGame('prestige_set', { amount }, { confirmText: `Встановити престиж P${compact(amount)}?` })
  })

  $('#premiumEnableButton').addEventListener('click', () => void mutateGame('premium_enable'))
  $('#premiumDisableButton').addEventListener('click', () => void mutateGame('premium_disable', {}, { confirmText: 'Вимкнути Battle Pass у цього профілю?' }))

  $('#moderationForm').addEventListener('submit', event => {
    event.preventDefault()
    const reason = $('#blockReason').value.trim()
    if (!reason) return showToast('Вкажи причину блокування.', 'error')
    void mutateGame('block', { reason }, { confirmText: `Заблокувати гравця? Причина: ${reason}` })
  })

  $('#unblockPlayerButton').addEventListener('click', () => {
    void mutateGame('unblock', {}, { confirmText: 'Зняти блокування з цього гравця?' })
  })

  $('#hideFromSiteButton').addEventListener('click', () => {
    void mutateGame('site_hide', {}, { confirmText: 'Приховати профіль із рейтингу та live-стрічки сайту? В адмінці він залишиться доступним.' })
  })

  $('#showOnSiteButton').addEventListener('click', () => {
    void mutateGame('site_show', {}, { confirmText: 'Повернути профіль у рейтинг та live-стрічку сайту?' })
  })

  function openSeasonPreview(eventId, label, button) {
    if (!canGame('configure')) return showToast('Твоя роль не має доступу до приватного перегляду подій.', 'error')
    const previewUrl = new URL('/', window.location.origin)
    previewUrl.searchParams.set('adminPreview', eventId)
    previewUrl.hash = 'tasks'
    button.disabled = true
    button.setAttribute('aria-busy', 'true')
    button.innerHTML = `<i class="fa-solid fa-spinner fa-spin"></i><span><b>Відкриваю ${label}…</b><small>Підтверджуємо твою сесію</small></span>`
    // Navigation in the same tab cannot be blocked by a browser popup policy.
    window.location.assign(previewUrl.toString())
  }

  $('#openHalloweenPreviewButton').addEventListener('click', event => openSeasonPreview('halloween-2026', 'Nightfall', event.currentTarget))
  $('#openIcewirePreviewButton').addEventListener('click', event => openSeasonPreview('icewire-2026', 'ICEWIRE', event.currentTarget))

  $('#skinSearch').addEventListener('input', event => {
    const query = event.target.value.trim()
    state.selectedSkinId = ''
    $('#grantSkinButton').disabled = true
    window.clearTimeout(skinSearchTimer)
    if (query.length < 2) {
      state.catalog = []
      skinSearchResults.innerHTML = '<p class="empty-line">Введи щонайменше 2 символи, щоб знайти скін.</p>'
      return
    }
    skinSearchResults.innerHTML = '<p class="loading-line"><i class="fa-solid fa-spinner fa-spin"></i> Шукаємо в каталозі…</p>'
    skinSearchTimer = window.setTimeout(async () => {
      try {
        const data = await api(`/api/admin/game/catalog?q=${encodeURIComponent(query)}`)
        if ($('#skinSearch').value.trim() !== query) return
        state.catalog = data.items || []
        renderCatalog()
      } catch (error) {
        skinSearchResults.innerHTML = `<p class="empty-line">${escapeHtml(error.message)}</p>`
      }
    }, 260)
  })

  skinSearchResults.addEventListener('click', event => {
    const button = event.target.closest('[data-skin-id]')
    if (!button || !canGame('grant')) return
    state.selectedSkinId = button.dataset.skinId || ''
    renderCatalog()
    $('#grantSkinButton').disabled = !state.player?.accountId || !state.selectedSkinId
  })

  $('#grantSkinButton').addEventListener('click', () => {
    const skin = state.catalog.find(item => item.id === state.selectedSkinId)
    if (!skin) return showToast('Спочатку вибери скін зі списку.', 'error')
    void mutateGame('skin_grant', { skinId: skin.id }, { confirmText: `Видати «${skin.name}» цьому профілю?` })
  })

  playerInventory.addEventListener('click', event => {
    const button = event.target.closest('[data-remove-skin]')
    if (!button) return
    const item = button.closest('[data-item-id]')
    const itemId = item?.dataset.itemId || ''
    if (!itemId) return
    void mutateGame('skin_remove', { itemId }, { confirmText: 'Прибрати цей скін із серверного інвентарю? Цю дію не можна скасувати.' })
  })

  $('#copyInviteButton').addEventListener('click', async () => {
    const input = $('#inviteUrl')
    if (!input.value.trim()) {
      showToast('Посилання ще не згенеровано. Створи запрошення ще раз.', 'error')
      return
    }
    try {
      await navigator.clipboard.writeText(input.value)
    } catch {
      input.focus()
      input.select()
      document.execCommand('copy')
    }
    showToast('Одноразове посилання скопійовано.')
  })

  featureToggles.addEventListener('change', event => {
    const input = event.target.closest('[data-content-feature]')
    if (!input || !canGame('configure')) return
    updateDraft(draft => {
      draft.features = { ...(draft.features || {}), [input.dataset.contentFeature]: input.checked }
    })
  })

  builtInCaseToggles.addEventListener('change', event => {
    const input = event.target.closest('[data-built-in-case]')
    if (!input || !canGame('configure')) return
    updateDraft(draft => {
      const hidden = new Set(draft.hiddenCaseIds || [])
      if (input.checked) hidden.delete(input.dataset.builtInCase)
      else hidden.add(input.dataset.builtInCase)
      draft.hiddenCaseIds = [...hidden]
    })
  })

  $('#customCaseForm').addEventListener('submit', event => {
    event.preventDefault()
    if (!canGame('configure') || !state.content?.draft) return
    const id = $('#customCaseId').value.trim().toLowerCase()
    const name = $('#customCaseName').value.trim()
    if (!/^[a-z0-9][a-z0-9_-]{1,39}$/.test(id) || !name) {
      showToast('Вкажи ID латиницею, цифрами, _ або - та назву кейса.', 'error')
      return
    }
    const builtIn = new Set((state.contentCatalog?.builtInCases || []).map(entry => entry.id))
    const isEditing = Boolean(editingCustomCaseId)
    if (builtIn.has(id) || (state.content.draft.customCases || []).some(entry => entry.id === id && entry.id !== editingCustomCaseId)) {
      showToast('Цей ID кейса вже зайнятий.', 'error')
      return
    }
    if (!isEditing && (state.content.draft.customCases || []).length >= 24) {
      showToast('У чернетці може бути максимум 24 власні кейси.', 'error')
      return
    }
    const existing = (state.content.draft.customCases || []).find(entry => entry.id === editingCustomCaseId)
    const record = {
      id,
      name,
      description: $('#customCaseDescription').value.trim(),
      category: $('#customCaseCategory').value,
      theme: $('#customCaseTheme').value,
      badge: $('#customCaseBadge').value.trim(),
      poolKind: $('#customCasePoolKind').value,
      weapons: splitContentList($('#customCaseWeapons').value),
      rarities: splitContentList($('#customCaseRarities').value),
      terms: splitContentList($('#customCaseTerms').value),
      artwork: $('#customCaseArtwork').value.trim(),
      enabled: $('#customCaseEnabled').checked,
      order: Number(existing?.order ?? (state.content.draft.customCases || []).length),
      ...readWindow('#customCaseStartsAt', '#customCaseEndsAt'),
    }
    editingCustomCaseId = ''
    updateDraft(draft => {
      draft.customCases = isEditing
        ? (draft.customCases || []).map(entry => entry.id === existing?.id ? record : entry)
        : [...(draft.customCases || []), record]
    })
    resetCustomCaseEditor()
    showToast(isEditing ? 'Кейс оновлено в локальній чернетці.' : 'Кейс додано до локальної чернетки. Натисни «Зберегти чернетку».')
  })

  customCaseList.addEventListener('click', event => {
    const button = event.target.closest('[data-remove-custom-case], [data-toggle-custom-case], [data-edit-custom-case], [data-duplicate-custom-case]')
    const row = button?.closest('[data-custom-case]')
    const id = row?.dataset.customCase || ''
    if (!id || !canGame('configure')) return
    if (button.hasAttribute('data-edit-custom-case')) {
      editingCustomCaseId = id
      renderContent()
      $('#customCaseName').focus()
      return
    }
    updateDraft(draft => {
      const list = draft.customCases || []
      if (button.hasAttribute('data-remove-custom-case')) {
        draft.customCases = list.filter(entry => entry.id !== id)
        if (editingCustomCaseId === id) resetCustomCaseEditor()
      } else if (button.hasAttribute('data-toggle-custom-case')) {
        draft.customCases = list.map(entry => entry.id === id ? { ...entry, enabled: entry.enabled === false } : entry)
      } else {
        if (list.length >= 24) return
        const source = list.find(entry => entry.id === id)
        if (!source) return
        const copyBase = id.slice(0, 35)
        let copyId = `${copyBase}-copy`
        let serial = 2
        while (list.some(entry => entry.id === copyId)) copyId = `${copyBase.slice(0, Math.max(1, 34 - String(serial).length))}-copy-${serial++}`
        draft.customCases = [...list, { ...source, id: copyId, name: `${source.name} Copy`, enabled: false, order: list.length }]
      }
    })
  })

  $('#cancelCustomCaseEditButton').addEventListener('click', () => resetCustomCaseEditor())

  $('#announcementForm').addEventListener('submit', event => {
    event.preventDefault()
    updateDraft(draft => {
      draft.announcement = {
        enabled: $('#announcementEnabled').checked,
        title: $('#announcementTitle').value.trim(),
        body: $('#announcementBody').value.trim(),
        tone: $('#announcementTone').value,
        ctaLabel: $('#announcementCtaLabel').value.trim(),
        ctaPage: $('#announcementCtaPage').value,
        ...readWindow('#announcementStartsAt', '#announcementEndsAt'),
      }
    })
    showToast('Оголошення оновлено в локальній чернетці.')
  })

  $('#campaignForm').addEventListener('submit', event => {
    event.preventDefault()
    updateDraft(draft => {
      draft.season = { title: $('#seasonTitle').value.trim(), subtitle: $('#seasonSubtitle').value.trim(), ...readWindow('#seasonStartsAt', '#seasonEndsAt') }
      draft.battlePass = { title: $('#battlePassTitle').value.trim(), subtitle: $('#battlePassSubtitle').value.trim(), ...readWindow('#battlePassStartsAt', '#battlePassEndsAt') }
      draft.economy = { casePriceMultiplier: Number($('#economyCasePriceMultiplier').value), taskRewardMultiplier: Number($('#economyTaskRewardMultiplier').value) }
    })
    showToast('Сезон, Battle Pass і віртуальна економіка оновлені в чернетці.')
  })

  $('#promoForm').addEventListener('submit', event => {
    event.preventDefault()
    if (!state.content?.draft) return
    const id = $('#promoId').value.trim().toLowerCase()
    const title = $('#promoTitle').value.trim()
    if (!/^[a-z0-9][a-z0-9_-]{1,39}$/.test(id) || !title) {
      showToast('Для кампанії вкажи коректний ID і заголовок.', 'error')
      return
    }
    const isEditing = Boolean(editingPromoId)
    if ((state.content.draft.promos || []).some(entry => entry.id === id && entry.id !== editingPromoId)) {
      showToast('Такий ID кампанії вже існує.', 'error')
      return
    }
    if (!isEditing && (state.content.draft.promos || []).length >= 6) {
      showToast('У чернетці може бути максимум 6 кампаній.', 'error')
      return
    }
    const existing = (state.content.draft.promos || []).find(entry => entry.id === editingPromoId)
    const record = {
      id,
      title,
      label: $('#promoLabel').value.trim(),
      body: $('#promoBody').value.trim(),
      tone: $('#promoTone').value,
      ctaLabel: $('#promoCtaLabel').value.trim(),
      ctaPage: $('#promoCtaPage').value,
      enabled: $('#promoEnabled').checked,
      order: Number(existing?.order ?? (state.content.draft.promos || []).length),
      ...readWindow('#promoStartsAt', '#promoEndsAt'),
    }
    editingPromoId = ''
    updateDraft(draft => {
      draft.promos = isEditing
        ? (draft.promos || []).map(entry => entry.id === existing?.id ? record : entry)
        : [...(draft.promos || []), record]
    })
    resetPromoEditor()
    showToast(isEditing ? 'Кампанію оновлено в локальній чернетці.' : 'Кампанію додано до локальної чернетки.')
  })

  promoList.addEventListener('click', event => {
    const button = event.target.closest('[data-remove-promo], [data-toggle-promo], [data-edit-promo]')
    const row = button?.closest('[data-promo]')
    const id = row?.dataset.promo || ''
    if (!id || !canGame('configure')) return
    if (button.hasAttribute('data-edit-promo')) {
      editingPromoId = id
      renderContent()
      $('#promoTitle').focus()
      return
    }
    updateDraft(draft => {
      if (button.hasAttribute('data-remove-promo')) {
        draft.promos = (draft.promos || []).filter(entry => entry.id !== id)
        if (editingPromoId === id) resetPromoEditor()
      } else {
        draft.promos = (draft.promos || []).map(entry => entry.id === id ? { ...entry, enabled: entry.enabled === false } : entry)
      }
    })
  })

  $('#removeAnnouncementButton').addEventListener('click', () => {
    if (!canGame('configure')) return
    if (!window.confirm('Прибрати це оголошення з сайту й Android? Інші зміни в чернетці не будуть опубліковані.')) return
    void saveContent('remove_announcement', 'Оголошення прибрано з сайту й Android.')
  })

  $('#cancelPromoEditButton').addEventListener('click', () => resetPromoEditor())

  $('#saveContentDraftButton').addEventListener('click', () => void saveContent('save_draft', 'Чернетку збережено. Гравці її ще не бачать.'))
  $('#publishContentButton').addEventListener('click', () => {
    if (!window.confirm('Опублікувати поточну чернетку на сайті й Android?')) return
    void saveContent('publish', 'Зміни опубліковано для сайту й Android.')
  })
  $('#resetContentDraftButton').addEventListener('click', () => {
    if (!window.confirm('Скасувати всі незбережені зміни чернетки?')) return
    void saveContent('reset_draft', 'Чернетку повернено до опублікованої версії.')
  })
  $('#scheduleContentButton').addEventListener('click', () => {
    const publishAt = readDateTime($('#contentPublishAt').value)
    if (publishAt < Date.now() + 60_000) return showToast('Вкажи час щонайменше на 1 хвилину в майбутньому.', 'error')
    if (!window.confirm(`Запланувати публікацію на ${formatTime(publishAt)}?`)) return
    void saveContent('schedule_publish', 'Публікацію заплановано для сайту й Android.', { publishAt })
  })
  $('#cancelScheduleButton').addEventListener('click', () => {
    if (!window.confirm('Скасувати заплановану публікацію?')) return
    void saveContent('cancel_schedule', 'Заплановану публікацію скасовано.')
  })
  contentHistory.addEventListener('click', event => {
    const button = event.target.closest('[data-content-rollback]')
    const revision = Number(button?.dataset.contentRollback)
    if (!Number.isFinite(revision)) return
    if (!window.confirm(`Відкотити сайт і Android до вмісту версії ${revision}?`)) return
    void saveContent('rollback', `Вміст відкачено до версії ${revision}.`, { rollbackRevision: revision })
  })

  adminSectionNav?.addEventListener('click', event => {
    const button = event.target.closest('[data-admin-section]')
    if (button) setAdminSection(button.dataset.adminSection)
  })
  contentWorkspace.addEventListener('click', event => {
    const button = event.target.closest('[data-content-group-select]')
    if (button) setContentGroup(button.dataset.contentGroupSelect)
  })

  logoutButton.addEventListener('click', async () => {
    try { await api('/api/admin/logout', { method: 'POST', body: '{}' }) } catch {}
    state.me = null
    state.members = []
    state.roles = []
    state.assignableRoles = []
    state.audit = []
    state.gameCapabilities = {}
    state.players = []
    state.playersTotal = 0
    state.player = null
    state.catalog = []
    state.selectedSkinId = ''
    state.content = null
    state.contentCatalog = null
    state.contentSummary = null
    editingCustomCaseId = ''
    editingPromoId = ''
    showGate()
  })

  refreshButton.addEventListener('click', () => load({ quiet: false }))
  showGate()
  load({ quiet: true })
})()
