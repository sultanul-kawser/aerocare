/* =====================================================================
   AeroCare · core
   Shell, authentication, router, UI primitives and generic form helpers.
   ===================================================================== */
'use strict';

const state = {
  user: null,
  permissions: [],
  lookups: null,
  page: null,
  charts: [],
  busy: false,
};

const PAGES = {};
const TITLES = {
  dashboard: 'Dashboard',
  fleet: 'Fleet',
  components: 'Components',
  workorders: 'Work orders',
  alerts: 'Alerts',
  monitoring: 'Condition monitoring',
  inventory: 'Inventory',
  maintenance: 'Maintenance',
  people: 'People & suppliers',
  reports: 'Reports',
  audit: 'Audit trail',
  demo: 'Demo scenario',
};
const CRUMBS = {
  dashboard: 'Operations / Overview',
  fleet: 'Operations / Fleet',
  components: 'Operations / Components',
  workorders: 'Operations / Work orders',
  alerts: 'Operations / Alerts',
  monitoring: 'Operations / Condition monitoring',
  inventory: 'Resources / Inventory',
  maintenance: 'Resources / Maintenance',
  people: 'Resources / People',
  reports: 'Insights / Reports',
  audit: 'Insights / Audit trail',
  demo: 'Showcase / Demo',
};

const NAV = [
  { title: 'Operations', items: ['dashboard', 'fleet', 'components', 'workorders', 'alerts', 'monitoring'] },
  { title: 'Resources', items: ['inventory', 'maintenance', 'people'] },
  { title: 'Insights', items: ['reports', 'audit'] },
  { title: 'Showcase', items: ['demo'] },
];

const ICONS = {
  dashboard: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.7"><rect x="3" y="3" width="7" height="7" rx="1.4"/><rect x="14" y="3" width="7" height="7" rx="1.4"/><rect x="3" y="14" width="7" height="7" rx="1.4"/><rect x="14" y="14" width="7" height="7" rx="1.4"/></svg>',
  fleet: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.7"><path d="M10.5 3.2c.4-1 1.5-1 1.9 0l1.4 4.4 6.4 3.5c.6.3.9.9.9 1.5v1.2l-6.7-1.7v4.1l2.3 1.7v1.4l-3.9-.9-3.9.9v-1.4l2.3-1.7v-4.1L3 14.2v-1.2c0-.6.3-1.2.9-1.5l6.4-3.5 1.2-4.8Z"/></svg>',
  components: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.7"><circle cx="12" cy="12" r="3.2"/><path d="M12 2.6v3M12 18.4v3M2.6 12h3M18.4 12h3M5.4 5.4l2.1 2.1M16.5 16.5l2.1 2.1M18.6 5.4l-2.1 2.1M7.5 16.5l-2.1 2.1"/></svg>',
  workorders: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.7"><rect x="4" y="3.5" width="16" height="17" rx="2"/><path d="M8 8h8M8 12h8M8 16h5"/></svg>',
  alerts: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.7"><path d="M12 3.2 22 20.5H2L12 3.2Z"/><path d="M12 9.4v5M12 17.6v.1"/></svg>',
  monitoring: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.7"><path d="M2.5 12h4l2.4-6 4.2 12 2.4-6h6"/></svg>',
  inventory: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.7"><path d="M3.5 7.5 12 3l8.5 4.5v9L12 21l-8.5-4.5v-9Z"/><path d="m3.5 7.5 8.5 4.5 8.5-4.5M12 12v9"/></svg>',
  maintenance: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.7"><path d="M14.5 6.5a4 4 0 0 0 5 5L20 14l-6 6-3.5-3.5L4 10l2.5-2.5a4 4 0 0 0 5 5l3-3Z"/></svg>',
  people: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.7"><circle cx="9" cy="8" r="3.4"/><path d="M2.8 20c.5-3.4 3-5.5 6.2-5.5s5.7 2.1 6.2 5.5"/><circle cx="17.5" cy="9" r="2.6"/><path d="M16 14.6c2.8.2 4.7 2 5.2 4.9"/></svg>',
  reports: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.7"><path d="M4 20V4M4 20h16"/><rect x="7.5" y="11" width="3" height="6" rx=".6"/><rect x="12.5" y="7.5" width="3" height="9.5" rx=".6"/><rect x="17.5" y="13.5" width="3" height="3.5" rx=".6"/></svg>',
  audit: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.7"><circle cx="11" cy="11" r="7"/><path d="m16.2 16.2 4.3 4.3M8 11h6M11 8v6"/></svg>',
  demo: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.7"><circle cx="12" cy="12" r="9"/><path d="m10 8.5 5.5 3.5L10 15.5v-7Z"/></svg>',
};

/* ---------------------------------------------------------------------
   Utilities
   --------------------------------------------------------------------- */
const $ = (selector, root = document) => root.querySelector(selector);
const $$ = (selector, root = document) => Array.from(root.querySelectorAll(selector));

function esc(value) {
  if (value === null || value === undefined) return '';
  return String(value)
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;')
    .replace(/'/g, '&#39;');
}
const attr = esc;

function isBlank(value) {
  return value === null || value === undefined || value === '';
}

function num(value, digits = 0) {
  if (isBlank(value) || isNaN(Number(value))) return '—';
  return Number(value).toLocaleString('en-US', {
    minimumFractionDigits: digits,
    maximumFractionDigits: digits,
  });
}

function money(value) {
  if (isBlank(value) || isNaN(Number(value))) return '—';
  return '$' + Number(value).toLocaleString('en-US', {
    minimumFractionDigits: 2,
    maximumFractionDigits: 2,
  });
}

function parseDate(value) {
  if (!value) return null;
  const normal = String(value).includes('T') ? String(value) : String(value).replace(' ', 'T');
  const date = new Date(normal);
  return isNaN(date.getTime()) ? null : date;
}

function dateFmt(value) {
  const date = parseDate(value);
  if (!date) return '—';
  return date.toLocaleDateString('en-GB', { day: '2-digit', month: 'short', year: 'numeric' });
}

function dtFmt(value) {
  const date = parseDate(value);
  if (!date) return '—';
  return date.toLocaleString('en-GB', {
    day: '2-digit', month: 'short', year: 'numeric', hour: '2-digit', minute: '2-digit',
  });
}

function timeAgo(value) {
  const date = parseDate(value);
  if (!date) return '—';
  const seconds = Math.round((Date.now() - date.getTime()) / 1000);
  if (seconds < 60) return 'just now';
  const minutes = Math.round(seconds / 60);
  if (minutes < 60) return minutes + 'm ago';
  const hours = Math.round(minutes / 60);
  if (hours < 24) return hours + 'h ago';
  const days = Math.round(hours / 24);
  if (days < 30) return days + 'd ago';
  return dateFmt(value);
}

function daysUntil(value) {
  const date = parseDate(value);
  if (!date) return null;
  const today = new Date();
  today.setHours(0, 0, 0, 0);
  date.setHours(0, 0, 0, 0);
  return Math.round((date - today) / 86400000);
}

function badge(value, extra = '') {
  if (isBlank(value)) return '<span class="muted">—</span>';
  const text = String(value);
  const slug = text.toLowerCase().replace(/[^a-z0-9]+/g, '-').replace(/^-|-$/g, '');
  return `<span class="badge badge-${slug} ${extra}">${esc(text)}</span>`;
}

function severityCell(value) {
  const slug = String(value || '').toLowerCase();
  return `<span class="severity-${slug}">${badge(value)}</span>`;
}

function progressPct(value, warn = 70, danger = 90) {
  const pct = Math.max(0, Math.min(100, Number(value) || 0));
  const cls = pct >= danger ? 'danger' : pct >= warn ? 'warn' : '';
  return `<div class="progress-row"><div class="progress"><span class="${cls}" style="width:${pct}%"></span></div><small>${num(pct, 1)}%</small></div>`;
}

/** Health bars are inverted: a high score is good. */
function healthBar(value) {
  const pct = Math.max(0, Math.min(100, Number(value) || 0));
  const cls = pct < 50 ? 'danger' : pct < 75 ? 'warn' : '';
  return `<div class="progress-row"><div class="progress"><span class="${cls}" style="width:${pct}%"></span></div><small>${num(pct, 1)}</small></div>`;
}

function initials(name) {
  return String(name || '?').split(/\s+/).filter(Boolean).slice(0, 2).map((w) => w[0].toUpperCase()).join('');
}

function csvDownload(filename, rows) {
  if (!rows || !rows.length) {
    toast('There is nothing to export', 'warn');
    return;
  }
  const columns = Object.keys(rows[0]);
  const escapeCsv = (v) => {
    const s = v === null || v === undefined ? '' : String(v);
    return /[",\n]/.test(s) ? '"' + s.replace(/"/g, '""') + '"' : s;
  };
  const lines = [columns.join(',')].concat(rows.map((row) => columns.map((c) => escapeCsv(row[c])).join(',')));
  const blob = new Blob([lines.join('\r\n')], { type: 'text/csv;charset=utf-8;' });
  const link = document.createElement('a');
  link.href = URL.createObjectURL(blob);
  link.download = filename;
  link.click();
  setTimeout(() => URL.revokeObjectURL(link.href), 3000);
}

/* ---------------------------------------------------------------------
   API client
   --------------------------------------------------------------------- */
async function api(method, path, body) {
  const options = {
    method,
    credentials: 'same-origin',
    headers: { Accept: 'application/json' },
  };
  if (body !== undefined) {
    options.headers['Content-Type'] = 'application/json';
    options.body = JSON.stringify(body);
  }
  let response;
  try {
    response = await fetch('/api' + path, options);
  } catch (error) {
    throw new Error('Cannot reach the API. Is start.bat running?');
  }
  let payload = null;
  const text = await response.text();
  if (text) {
    try { payload = JSON.parse(text); } catch { payload = { error: text }; }
  }
  if (!response.ok) {
    if (response.status === 401 && state.user) {
      state.user = null;
      showLogin();
      toast('Your session expired. Please sign in again.', 'warn');
    }
    throw new Error((payload && payload.error) || ('Request failed (' + response.status + ')'));
  }
  return payload && payload.ok === true ? payload.data : payload;
}

/* ---------------------------------------------------------------------
   Toasts & modal
   --------------------------------------------------------------------- */
function toast(message, type = 'info', ms = 4200) {
  const root = $('#toast-root');
  const el = document.createElement('div');
  el.className = 'toast ' + type;
  el.textContent = message;
  root.appendChild(el);
  setTimeout(() => {
    el.style.opacity = '0';
    el.style.transform = 'translateY(6px)';
    el.style.transition = '.2s';
    setTimeout(() => el.remove(), 220);
  }, ms);
}

function showModal({ title, subtitle = '', body = '', footer = '', size = '', onMount = null }) {
  closeModal();
  const backdrop = document.createElement('div');
  backdrop.className = 'modal-backdrop';
  backdrop.id = 'modal';
  backdrop.innerHTML = `
    <div class="modal ${size}" role="dialog" aria-modal="true" aria-label="${attr(title)}">
      <div class="modal-head">
        <div><h3>${esc(title)}</h3>${subtitle ? `<p>${esc(subtitle)}</p>` : ''}</div>
        <button class="modal-close" type="button" data-close aria-label="Close">×</button>
      </div>
      <div class="modal-body">${body}</div>
      ${footer ? `<div class="modal-foot">${footer}</div>` : ''}
    </div>`;
  $('#modal-root').appendChild(backdrop);
  document.body.style.overflow = 'hidden';
  backdrop.addEventListener('click', (event) => {
    if (event.target === backdrop || event.target.closest('[data-close]')) closeModal();
  });
  document.addEventListener('keydown', modalEscape);
  if (onMount) onMount(backdrop);
  return backdrop;
}

function modalEscape(event) {
  if (event.key === 'Escape') closeModal();
}

function closeModal() {
  const existing = $('#modal');
  if (existing) existing.remove();
  document.body.style.overflow = '';
  document.removeEventListener('keydown', modalEscape);
}

function confirmDialog(title, message, confirmLabel = 'Confirm', danger = false) {
  return new Promise((resolve) => {
    showModal({
      title,
      body: `<p style="margin:0;color:#53627a;font-size:12px;line-height:1.65">${esc(message)}</p>`,
      footer: `<button class="btn btn-ghost" type="button" data-close>Cancel</button>
               <button class="btn ${danger ? 'btn-danger' : 'btn-primary'}" type="button" id="confirm-yes">${esc(confirmLabel)}</button>`,
      onMount(root) {
        root.querySelector('#confirm-yes').addEventListener('click', () => { closeModal(); resolve(true); });
        root.querySelectorAll('[data-close]').forEach((b) => b.addEventListener('click', () => resolve(false)));
      },
    });
  });
}

/* ---------------------------------------------------------------------
   Charts
   --------------------------------------------------------------------- */
Chart.defaults.font.family = '"Inter","Segoe UI",system-ui,sans-serif';
Chart.defaults.font.size = 10;
Chart.defaults.color = '#7b8aa0';
Chart.defaults.borderColor = '#eef2f7';

function destroyCharts() {
  state.charts.forEach((chart) => { try { chart.destroy(); } catch { /* ignore */ } });
  state.charts = [];
}

function chart(canvasId, config) {
  const canvas = document.getElementById(canvasId);
  if (!canvas) return null;
  const instance = new Chart(canvas, config);
  state.charts.push(instance);
  return instance;
}

/* ---------------------------------------------------------------------
   Form helpers
   --------------------------------------------------------------------- */
function options(list, selected, valueKey = 'id', labelKey = 'label') {
  const chosen = String(selected ?? '');
  return list.map((item) => {
    const value = typeof item === 'object' ? item[valueKey] : item;
    const label = typeof item === 'object' ? item[labelKey] : item;
    return `<option value="${attr(value)}" ${String(value) === chosen ? 'selected' : ''}>${esc(label)}</option>`;
  }).join('');
}

function fieldHtml(field) {
  const value = field.value ?? '';
  const required = field.required ? 'required' : '';
  const full = field.full ? 'full' : '';
  const placeholder = field.placeholder ? `placeholder="${attr(field.placeholder)}"` : '';
  const hint = field.hint ? `<div class="form-note" style="margin-top:6px">${esc(field.hint)}</div>` : '';
  let control = '';

  if (field.type === 'select') {
    control = `<select name="${attr(field.name)}" ${required}>
      ${field.empty ? `<option value="">${esc(field.empty)}</option>` : ''}
      ${options(field.options || [], value, field.valueKey || 'id', field.labelKey || 'label')}
    </select>`;
  } else if (field.type === 'textarea') {
    control = `<textarea name="${attr(field.name)}" rows="${field.rows || 3}" ${required} ${placeholder}>${esc(value)}</textarea>`;
  } else if (field.type === 'checkbox') {
    return `<label class="check-field ${full}"><input type="checkbox" name="${attr(field.name)}" ${value ? 'checked' : ''}> <span>${esc(field.label)}</span></label>`;
  } else {
    const step = field.step ? `step="${field.step}"` : '';
    const min = field.min !== undefined ? `min="${field.min}"` : '';
    const max = field.max !== undefined ? `max="${field.max}"` : '';
    control = `<input type="${field.type || 'text'}" name="${attr(field.name)}" value="${attr(value)}" ${required} ${placeholder} ${step} ${min} ${max}>`;
  }
  return `<label class="${full}"><span>${esc(field.label)}${field.required ? ' *' : ''}</span>${control}${hint}</label>`;
}

function collectForm(form) {
  const data = {};
  new FormData(form).forEach((value, key) => { data[key] = value; });
  $$('input[type="checkbox"]', form).forEach((box) => { data[box.name] = box.checked ? 1 : 0; });
  return data;
}

/**
 * Open a create/edit modal for a generic CRUD resource.
 * fields: [{name,label,type,options,required,full,value,...}]
 */
function openResourceForm({ resource, id = null, title, subtitle = '', fields, submitLabel = 'Save', endpoint = null, method = null, onSaved = null }) {
  const body = `<form id="resource-form" autocomplete="off"><div class="form-grid">${fields.map(fieldHtml).join('')}</div>
    <div class="form-error hidden" id="form-error"></div></form>`;
  showModal({
    title,
    subtitle,
    body,
    footer: `<button class="btn btn-ghost" type="button" data-close>Cancel</button>
             <button class="btn btn-primary" type="submit" form="resource-form">${esc(submitLabel)}</button>`,
    onMount(root) {
      const form = root.querySelector('#resource-form');
      form.addEventListener('submit', async (event) => {
        event.preventDefault();
        const errorBox = root.querySelector('#form-error');
        const button = root.querySelector('.modal-foot .btn-primary');
        errorBox.classList.add('hidden');
        button.disabled = true;
        try {
          const payload = collectForm(form);
          let result;
          if (endpoint) {
            result = await api(method || 'POST', endpoint, payload);
          } else if (id === null) {
            result = await api('POST', '/resources/' + resource, payload);
          } else {
            result = await api('PUT', '/resources/' + resource + '/' + id, payload);
          }
          closeModal();
          toast((id === null ? title.replace(/^New /, 'Created ') : 'Changes saved'), 'success');
          if (onSaved) onSaved(result);
          else route(true);
        } catch (error) {
          errorBox.textContent = error.message;
          errorBox.classList.remove('hidden');
          button.disabled = false;
        }
      });
    },
  });
}

async function refreshLookups() {
  state.lookups = await api('GET', '/lookups');
}

async function deleteResource(resource, id, label) {
  const yes = await confirmDialog('Delete record', `Delete ${label}? This cannot be undone.`, 'Delete', true);
  if (!yes) return;
  try {
    await api('DELETE', '/resources/' + resource + '/' + id);
    toast('Record deleted', 'success');
    route(true);
  } catch (error) {
    toast(error.message, 'error', 7000);
  }
}

function emptyState(title, detail = '') {
  return `<div class="empty-state"><b>${esc(title)}</b><span>${esc(detail)}</span></div>`;
}

function table(headers, rows, emptyTitle = 'No records') {
  if (!rows || !rows.length) return emptyState(emptyTitle, 'Adjust the filters or create a new record.');
  return `<div class="table-wrap"><table class="data">
    <thead><tr>${headers.map((h) => `<th class="${h.cls || ''}">${esc(h.label ?? h)}</th>`).join('')}</tr></thead>
    <tbody>${rows.map((row) => `<tr>${row.map((cell) => `<td>${cell === null || cell === undefined ? '<span class="muted">—</span>' : cell}</td>`).join('')}</tr>`).join('')}</tbody>
  </table></div>`;
}

function can(permission) {
  return state.permissions.includes(permission);
}

function roleIn(roles) {
  return !!state.user && roles.includes(state.user.role);
}

const LOOKUPS = {
  aircraft: () => (state.lookups.aircraft || []).map((a) => ({ id: a.id, label: a.registration + ' · ' + a.model_name })),
  components: () => (state.lookups.components || []).map((c) => ({
    id: c.id,
    label: c.serial_number + ' · ' + c.type_name + (c.registration ? ' (' + c.registration + ')' : ''),
  })),
  technicians: () => (state.lookups.technicians || []).filter((t) => t.is_active == 1).map((t) => ({
    id: t.id,
    label: t.full_name + (t.is_inspector == 1 ? ' · inspector' : '') + (t.license_expired == 1 ? ' · licence expired' : ''),
  })),
  inspectors: () => (state.lookups.technicians || []).filter((t) => t.is_inspector == 1 && t.is_active == 1).map((t) => ({ id: t.id, label: t.full_name })),
  parts: () => (state.lookups.parts || []).map((p) => ({ id: p.id, label: p.part_number + ' · ' + p.part_name + ' (' + p.stock_qty + ' in stock)' })),
  suppliers: () => (state.lookups.suppliers || []).map((s) => ({ id: s.id, label: s.supplier_name })),
  models: () => (state.lookups.models || []).map((m) => ({ id: m.id, label: m.manufacturer + ' ' + m.model_name })),
  component_types: () => (state.lookups.component_types || []).map((c) => ({ id: c.id, label: c.type_name })),
  tasks: () => (state.lookups.tasks || []).map((t) => ({ id: t.id, label: t.task_code + ' · ' + t.task_name })),
  directives: () => (state.lookups.directives || []).map((d) => ({ id: d.id, label: d.directive_number + ' · ' + d.title })),
  users: () => (state.lookups.users || []).map((u) => ({ id: u.id, label: u.full_name + ' · ' + u.role })),
  statuses: (key) => (state.lookups.statuses[key] || []).map((s) => ({ id: s, label: s })),
};

/* ---------------------------------------------------------------------
   Shell
   --------------------------------------------------------------------- */
function showLogin() {
  closeModal();
  destroyCharts();
  state.user = null;
  state.permissions = [];
  $('#app').classList.add('hidden');
  $('#login-screen').classList.remove('hidden');
  const password = $('#login-password');
  if (password) password.value = '';
  setTimeout(() => $('#login-username')?.focus(), 60);
}

function showApp() {
  $('#login-screen').classList.add('hidden');
  $('#app').classList.remove('hidden');
  const user = state.user;
  const name = user.full_name || user.username;
  $('#user-name').textContent = name;
  $('#user-role').textContent = user.role;
  $('#user-avatar').textContent = initials(name);
  $('#dropdown-name').textContent = name;
  $('#dropdown-username').textContent = user.username + ' · ' + user.role;
  $('#quick-demo').classList.toggle('hidden', !can('demo'));
  renderNav();
  startClock();
  route();
}

function renderNav() {
  const nav = $('#nav');
  nav.innerHTML = NAV.map((group) => {
    const items = group.items.filter((key) => can(key));
    if (!items.length) return '';
    return `<div class="nav-group">
      <div class="nav-title">${esc(group.title)}</div>
      ${items.map((key) => `<button class="nav-item" data-page="${key}">
        <span class="nav-icon">${ICONS[key] || ''}</span>
        <span>${esc(TITLES[key])}</span>
      </button>`).join('')}
    </div>`;
  }).join('');
  nav.onclick = (event) => {
    const button = event.target.closest('[data-page]');
    if (button) {
      go(button.dataset.page);
      closeSidebar();
    }
  };
}
function setActiveNav(page) {
  $$('#nav .nav-item').forEach((item) => item.classList.toggle('active', item.dataset.page === page));
}

function go(page) {
  if (location.hash === '#/' + page) {
    route(true);
  } else {
    location.hash = '#/' + page;
  }
}

function parseRoute() {
  const hash = (location.hash || '').replace(/^#\/?/, '');
  return hash.split('?')[0] || 'dashboard';
}

async function route(force = false) {
  if (!state.user) return;
  let page = parseRoute();
  if (!PAGES[page]) page = 'dashboard';
  if (!can(page)) {
    toast('Your role does not have access to that page', 'warn');
    go('dashboard');
    return;
  }
  if (state.page === page && !force) return;
  state.page = page;
  setActiveNav(page);
  $('#page-title').textContent = TITLES[page] || page;
  $('#crumb').textContent = CRUMBS[page] || '';
  document.title = TITLES[page] + ' · AeroCare';
  closeSidebar();
  destroyCharts();
  const previous = $('#main');
  const main = document.createElement('main');
  main.id = 'main';
  main.className = 'main';
  previous.replaceWith(main);
  main.innerHTML = `<div class="page-loading"><span class="spinner"></span> Loading ${esc(TITLES[page])}…</div>`;
  try {
    await PAGES[page](main);
  } catch (error) {
    console.error(error);
    main.innerHTML = `<div class="panel"><div class="panel-body">${emptyState('Could not load this page', error.message)}</div></div>`;
  }
}

function startClock() {
  const tick = () => {
    const now = new Date();
    $('#clock-text').textContent = now.toLocaleTimeString('en-GB', { hour: '2-digit', minute: '2-digit', second: '2-digit' }) + ' UTC' + (now.getTimezoneOffset() > 0 ? '+' : '-') + Math.abs(now.getTimezoneOffset() / 60);
  };
  tick();
  clearInterval(window.__clock);
  window.__clock = setInterval(tick, 1000);
}

function closeSidebar() {
  $('#sidebar')?.classList.remove('open');
  const overlay = $('.sidebar-overlay');
  if (overlay) overlay.remove();
}

/* ---------------------------------------------------------------------
   Boot
   --------------------------------------------------------------------- */
async function start() {
  bindLogin();
  bindShell();
  window.addEventListener('hashchange', () => route());

  try {
    const session = await api('GET', '/me');
    state.user = session.user;
    state.permissions = session.permissions;
    state.lookups = await api('GET', '/lookups');
    showApp();
  } catch {
    showLogin();
  }
}

function bindLogin() {
  const form = $('#login-form');
  form.addEventListener('submit', async (event) => {
    event.preventDefault();
    const errorBox = $('#login-error');
    const button = $('#login-submit');
    errorBox.classList.add('hidden');
    button.disabled = true;
    button.querySelector('span').textContent = 'Signing in…';
    try {
      const session = await api('POST', '/login', {
        username: $('#login-username').value.trim(),
        password: $('#login-password').value,
      });
      state.user = session.user;
      state.permissions = session.permissions;
      state.lookups = await api('GET', '/lookups');
      form.reset();
      showApp();
      toast('Signed in as ' + session.user.full_name, 'success');
    } catch (error) {
      errorBox.textContent = error.message;
      errorBox.classList.remove('hidden');
    } finally {
      button.disabled = false;
      button.querySelector('span').textContent = 'Sign in';
    }
  });

  $$('.account-chip').forEach((chip) => {
    chip.addEventListener('click', () => {
      $('#login-username').value = chip.dataset.user;
      $('#login-password').value = chip.dataset.pass;
      $('#login-form').requestSubmit();
    });
  });
}

function bindShell() {
  $('#mobile-menu').addEventListener('click', () => {
    $('#sidebar').classList.add('open');
    if (!$('.sidebar-overlay')) {
      const overlay = document.createElement('div');
      overlay.className = 'sidebar-overlay open';
      overlay.addEventListener('click', closeSidebar);
      document.body.appendChild(overlay);
    }
  });
  $('#sidebar-close').addEventListener('click', closeSidebar);
  $('#user-button').addEventListener('click', (event) => {
    event.stopPropagation();
    $('#user-dropdown').classList.toggle('open');
  });
  document.addEventListener('click', (event) => {
    if (!event.target.closest('#user-menu')) $('#user-dropdown').classList.remove('open');
  });
  $('#logout-button').addEventListener('click', async () => {
    try { await api('POST', '/logout'); } catch { /* ignore */ }
    state.page = null;
    location.hash = '';
    showLogin();
    toast('Signed out');
  });
  $('#quick-demo').addEventListener('click', () => go('demo'));
}

document.addEventListener('DOMContentLoaded', start);
