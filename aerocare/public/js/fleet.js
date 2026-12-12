/* =====================================================================
   AeroCare · fleet, components and condition monitoring
   ===================================================================== */
'use strict';

const fleetState = { filter: 'All', q: '' };
const componentState = { filter: 'All', q: '' };
const monitorState = { componentId: null };

/* ---------------------------------------------------------------------
   Fleet
   --------------------------------------------------------------------- */
PAGES.fleet = async function renderFleet(main) {
  const rows = await api('GET', '/resources/aircraft');
  const canWrite = roleIn(['Admin', 'Engineer']);
  const statuses = ['All', 'In Service', 'Maintenance', 'Grounded', 'Retired'];

  main.innerHTML = `
    <div class="page-intro">
      <div>
        <h2>Aircraft fleet</h2>
        <p>Registration, airworthiness state and maintenance load for every aircraft. Release and grounding run through the database procedures.</p>
      </div>
      <div class="page-actions">
        ${canWrite ? '<button class="btn btn-primary" id="new-aircraft">+ New aircraft</button>' : ''}
      </div>
    </div>
    <div class="toolbar">
      <div class="filter-pills">${statuses.map((s) => `<button class="pill ${fleetState.filter === s ? 'active' : ''}" data-filter="${s}">${s}</button>`).join('')}</div>
      <div class="search-box"><input id="fleet-search" placeholder="Search registration, model or MSN" value="${attr(fleetState.q)}"></div>
    </div>
    <div class="panel"><div class="panel-body flush" id="fleet-table"></div></div>`;

  const paint = () => {
    const term = fleetState.q.toLowerCase();
    const list = rows.filter((a) => {
      const statusOk = fleetState.filter === 'All' || a.status === fleetState.filter;
      const searchOk = !term || [a.registration, a.model_name, a.msn].join(' ').toLowerCase().includes(term);
      return statusOk && searchOk;
    });
    $('#fleet-table').innerHTML = list.length ? `<div class="table-wrap"><table class="data">
      <thead><tr><th>Aircraft</th><th>MSN</th><th>Status</th><th class="num">Hours</th><th class="num">Cycles</th><th class="num">Components</th><th class="num">Open WO</th><th class="num">Alerts</th><th class="right">Actions</th></tr></thead>
      <tbody>${list.map((a) => `<tr>
        <td><span class="strong">${esc(a.registration)}</span><span class="sub">${esc(a.manufacturer)} ${esc(a.model_name)}</span></td>
        <td class="mono">${esc(a.msn)}</td>
        <td>${badge(a.status)}</td>
        <td class="num">${num(a.flight_hours, 1)}</td>
        <td class="num">${num(a.flight_cycles)}</td>
        <td class="num">${a.component_count}</td>
        <td class="num">${a.open_work_orders}</td>
        <td class="num">${a.open_alerts ? `<span class="severity-high">${a.open_alerts}</span>` : '0'}</td>
        <td><div class="actions">
          <button class="btn btn-ghost btn-xs" data-view="${a.id}">Open</button>
          ${canWrite ? `<button class="btn btn-ghost btn-xs" data-release="${a.id}" title="Airworthiness release">Release</button>
          <button class="btn btn-danger btn-xs" data-ground="${a.id}">Ground</button>` : ''}
        </div></td>
      </tr>`).join('')}</tbody></table></div>` : emptyState('No aircraft match these filters');
  };
  paint();

  $$('[data-filter]', main).forEach((button) => button.addEventListener('click', () => {
    fleetState.filter = button.dataset.filter;
    $$('[data-filter]', main).forEach((b) => b.classList.toggle('active', b === button));
    paint();
  }));
  $('#fleet-search').addEventListener('input', (event) => { fleetState.q = event.target.value; paint(); });

  const newButton = $('#new-aircraft');
  if (newButton) newButton.addEventListener('click', () => aircraftForm());

  main.addEventListener('click', async (event) => {
    const view = event.target.closest('[data-view]');
    const release = event.target.closest('[data-release]');
    const ground = event.target.closest('[data-ground]');
    if (view) aircraftDetail(Number(view.dataset.view));
    if (release) await releaseAircraft(Number(release.dataset.release));
    if (ground) groundAircraft(Number(ground.dataset.ground));
  });
};

function aircraftForm(row = null) {
  openResourceForm({
    resource: 'aircraft',
    id: row ? row.id : null,
    title: row ? 'Edit aircraft ' + row.registration : 'New aircraft',
    subtitle: 'Registration, model and service entry are validated by the database.',
    fields: [
      { name: 'registration', label: 'Registration', required: true, value: row?.registration, placeholder: 'S2-AKA' },
      { name: 'msn', label: 'Manufacturer serial number', required: true, value: row?.msn },
      { name: 'model_id', label: 'Aircraft model', type: 'select', required: true, empty: 'Select a model', options: LOOKUPS.models(), value: row?.model_id },
      { name: 'status', label: 'Status', type: 'select', options: LOOKUPS.statuses('aircraft'), value: row?.status || 'In Service' },
      { name: 'entry_into_service', label: 'Entry into service', type: 'date', value: row?.entry_into_service },
    ],
  });
}

async function releaseAircraft(id) {
  const yes = await confirmDialog(
    'Release aircraft',
    'The airworthiness function re-checks every blocker (open critical alerts, expired components, overdue mandatory tasks, overdue directives, open work orders). If any blocker remains, the release is refused.',
    'Run release check'
  );
  if (!yes) return;
  try {
    const result = await api('POST', `/aircraft/${id}/release`);
    toast(result.registration + ' released to service', 'success');
    closeModal();
    route(true);
  } catch (error) {
    toast(error.message, 'error', 8000);
  }
}

function groundAircraft(id) {
  showModal({
    title: 'Ground aircraft',
    subtitle: 'Manual grounding is recorded in the audit trail with a reason.',
    body: `<form id="ground-form"><label class="field"><span>Reason</span>
      <input name="reason" required maxlength="200" placeholder="e.g. hydraulic leak reported by crew"></label>
      <div class="form-error hidden" id="ground-error"></div></form>`,
    footer: `<button class="btn btn-ghost" type="button" data-close>Cancel</button>
             <button class="btn btn-danger" type="submit" form="ground-form">Ground aircraft</button>`,
    onMount(root) {
      root.querySelector('#ground-form').addEventListener('submit', async (event) => {
        event.preventDefault();
        try {
          const result = await api('POST', `/aircraft/${id}/ground`, { reason: $('#ground-form [name=reason]').value });
          closeModal();
          toast(result.registration + ' grounded', 'warn');
          route(true);
        } catch (error) {
          const box = $('#ground-error');
          box.textContent = error.message;
          box.classList.remove('hidden');
        }
      });
    },
  });
}

async function aircraftDetail(id) {
  showModal({
    title: 'Aircraft history',
    subtitle: 'Loading…',
    size: 'xwide',
    body: '<div class="page-loading"><span class="spinner"></span> Loading aircraft…</div>',
  });

  try {
    const [history, worth] = await Promise.all([
      api('GET', `/aircraft/${id}/history`),
      api('GET', `/aircraft/${id}/airworthiness`),
    ]);
    const h = history.health || {};
    const airworthy = worth.airworthy;
    const components = history.components || [];
    const workOrders = history.work_orders || [];
    const alerts = history.alerts || [];
    const flights = history.flights || [];
    const audit = history.audit || [];

    const body = `
      <div class="detail-grid">
        <div class="detail-item"><span>Registration</span><b>${esc(h.registration || worth.registration)}</b></div>
        <div class="detail-item"><span>Model</span><b>${esc(h.model_name || '—')}</b></div>
        <div class="detail-item"><span>Status</span><b>${badge(h.status || worth.status)}</b></div>
        <div class="detail-item"><span>Health score</span><b>${num(h.health_score, 1)} / 100</b></div>
        <div class="detail-item"><span>Flight hours</span><b>${num(h.flight_hours, 1)}</b></div>
        <div class="detail-item"><span>Flight cycles</span><b>${num(h.flight_cycles)}</b></div>
        <div class="detail-item"><span>Open alerts</span><b>${num(h.open_alerts)} (${num(h.critical_alerts)} critical)</b></div>
        <div class="detail-item"><span>Airworthiness</span><b>${airworthy ? badge('Airworthy') : badge('Grounded')}</b></div>
      </div>

      <div class="form-note" style="margin-bottom:16px; ${airworthy ? '' : 'border-color:#f3c2c2;background:#fff7f7;color:#a13333'}">
        <b>Release gate:</b> ${airworthy ? 'No blockers. The aircraft may be released.' : esc(worth.reason || h.blockers || 'Blocked')}
      </div>

      <div class="section-title"><h4>Installed components (${components.length})</h4></div>
      ${components.length ? `<div class="table-wrap"><table class="data">
        <thead><tr><th>Serial</th><th>Type</th><th>Position</th><th>Life used</th><th>Remaining</th><th>Risk</th></tr></thead>
        <tbody>${components.map((c) => `<tr>
          <td class="strong">${esc(c.serial_number)}</td><td>${esc(c.type_name)}</td><td>${esc(c.mount_position || '—')}</td>
          <td style="min-width:110px">${progressPct(c.life_used_pct)}</td><td>${num(c.remaining_hours, 1)} h</td><td>${badge(c.risk_class || 'Low')}</td>
        </tr>`).join('')}</tbody></table></div>` : emptyState('No installed components')}

      <div class="section-title"><h4>Work orders (${workOrders.length})</h4></div>
      ${workOrders.length ? `<div class="table-wrap"><table class="data">
        <thead><tr><th>Number</th><th>Title</th><th>Status</th><th>Priority</th><th>Opened</th></tr></thead>
        <tbody>${workOrders.map((wo) => `<tr><td class="strong">${esc(wo.wo_number)}</td><td>${esc(wo.title)}</td><td>${badge(wo.status)}</td><td>${badge(wo.priority)}</td><td class="muted">${dateFmt(wo.opened_at)}</td></tr>`).join('')}</tbody>
      </table></div>` : emptyState('No work orders')}

      <div class="section-title"><h4>Alerts (${alerts.length})</h4></div>
      ${alerts.length ? `<div class="table-wrap"><table class="data">
        <thead><tr><th>Severity</th><th>Category</th><th>Message</th><th>Status</th><th>Raised</th></tr></thead>
        <tbody>${alerts.map((a) => `<tr><td>${badge(a.severity)}</td><td>${esc(a.category)}</td><td>${esc(a.message)}</td><td>${badge(a.status)}</td><td class="muted">${dtFmt(a.created_at)}</td></tr>`).join('')}</tbody>
      </table></div>` : emptyState('No alerts')}

      <div class="grid-2 equal" style="margin-top:17px">
        <div>
          <div class="section-title"><h4>Recent flights</h4></div>
          ${flights.length ? `<div class="table-wrap"><table class="data">
            <thead><tr><th>Flight</th><th>Route</th><th class="num">Hours</th><th class="num">Cycles</th><th>Date</th></tr></thead>
            <tbody>${flights.map((f) => `<tr><td class="strong">${esc(f.flight_number)}</td><td>${esc(f.departure_airport)} → ${esc(f.arrival_airport)}</td><td class="num">${num(f.flight_hours, 1)}</td><td class="num">${num(f.flight_cycles)}</td><td class="muted">${dateFmt(f.flight_date)}</td></tr>`).join('')}</tbody>
          </table></div>` : emptyState('No flights logged')}
        </div>
        <div>
          <div class="section-title"><h4>Aircraft audit trail</h4></div>
          ${audit.length ? `<div class="timeline">${audit.slice(0, 8).map((a) => `<div class="timeline-item">
            <b>${esc(a.action)}${a.field_name ? ' · ' + esc(a.field_name) : ''}</b>
            <span>${esc(a.old_value || '—')} → ${esc(a.new_value || '—')}${a.username ? ' · ' + esc(a.username) : ''}</span>
            <time>${dtFmt(a.changed_at)}</time>
          </div>`).join('')}</div>` : emptyState('No audit entries')}
        </div>
      </div>`;

    const existing = $('#modal');
    if (!existing) return;
    const dialog = $('.modal', existing);
    dialog.style.maxWidth = '1100px';
    $('.modal-head p', dialog).textContent = `${h.registration} · ${h.model_name} · ${h.status}`;
    $('.modal-body', dialog).innerHTML = body;
    const foot = document.createElement('div');
    foot.className = 'modal-foot';
    foot.innerHTML = `
      <button class="btn btn-ghost" type="button" data-close>Close</button>
      ${roleIn(['Admin', 'Engineer']) ? `<button class="btn btn-danger" id="detail-ground">Ground</button>
      <button class="btn btn-primary" id="detail-release">Release aircraft</button>` : ''}`;
    dialog.appendChild(foot);
    foot.querySelector('[data-close]').addEventListener('click', closeModal);
    $('#detail-release')?.addEventListener('click', () => releaseAircraft(id));
    $('#detail-ground')?.addEventListener('click', () => { closeModal(); groundAircraft(id); });
  } catch (error) {
    const dialog = document.querySelector('#modal .modal-body');
    if (dialog) dialog.innerHTML = emptyState('Could not load aircraft', error.message);
  }
}

/* ---------------------------------------------------------------------
   Components
   --------------------------------------------------------------------- */
PAGES.components = async function renderComponents(main) {
  const rows = await api('GET', '/resources/components');
  const canWrite = roleIn(['Admin', 'Engineer']);
  const filters = ['All', 'Serviceable', 'Due Soon', 'Expired'];

  main.innerHTML = `
    <div class="page-intro">
      <div><h2>Component register</h2>
        <p>Life consumption is calculated in SQL from installed hours/cycles and the type limits. Risk combines life, failure history and open alerts.</p></div>
      <div class="page-actions">${canWrite ? '<button class="btn btn-primary" id="new-component">+ New component</button>' : ''}</div>
    </div>
    <div class="toolbar">
      <div class="filter-pills">${filters.map((f) => `<button class="pill ${componentState.filter === f ? 'active' : ''}" data-filter="${f}">${f}</button>`).join('')}</div>
      <div class="search-box"><input id="component-search" placeholder="Search serial, type or aircraft" value="${attr(componentState.q)}"></div>
    </div>
    <div class="panel"><div class="panel-body flush" id="component-table"></div></div>`;

  const paint = () => {
    const term = componentState.q.toLowerCase();
    const list = rows.filter((c) => {
      const filterOk = componentState.filter === 'All' || c.life_state === componentState.filter;
      const searchOk = !term || [c.serial_number, c.type_name, c.registration].join(' ').toLowerCase().includes(term);
      return filterOk && searchOk;
    });
    $('#component-table').innerHTML = list.length ? `<div class="table-wrap"><table class="data">
      <thead><tr><th>Serial</th><th>Type</th><th>Installed on</th><th>Status</th><th>Life used</th><th class="num">Remaining</th><th>Risk</th><th class="right">Actions</th></tr></thead>
      <tbody>${list.map((c) => `<tr>
        <td><span class="strong">${esc(c.serial_number)}</span><span class="sub">${esc(c.category)}</span></td>
        <td>${esc(c.type_name)}</td>
        <td>${c.registration ? `<span class="strong">${esc(c.registration)}</span><span class="sub">${esc(c.mount_position || '')}</span>` : '<span class="muted">Not installed</span>'}</td>
        <td>${badge(c.component_status)}<span class="sub">${badge(c.life_state)}</span></td>
        <td style="min-width:125px">${progressPct(c.life_used_pct)}<span class="sub">${num(c.remaining_hours, 1)} h · ${c.remaining_days === null ? 'no calendar limit' : c.remaining_days + ' days'}</span></td>
        <td class="num">${c.remaining_days === null ? '—' : c.remaining_days + 'd'}</td>
        <td>${badge(c.risk_class)}<span class="sub">score ${num(c.risk_score, 1)}</span></td>
        <td><div class="actions">
          ${canWrite && c.aircraft_id ? `<button class="btn btn-ghost btn-xs" data-remove="${c.id}">Remove</button>` : ''}
          ${canWrite && !c.aircraft_id && c.component_status !== 'Scrapped' && c.component_status !== 'Expired' ? `<button class="btn btn-soft btn-xs" data-install="${c.id}">Install</button>` : ''}
          ${canWrite ? `<button class="btn btn-ghost btn-xs" data-edit="${c.id}">Edit</button>` : ''}
        </div></td>
      </tr>`).join('')}</tbody></table></div>` : emptyState('No components match these filters');

    $$('[data-edit]', main).forEach((b) => b.addEventListener('click', () => {
      const row = rows.find((r) => String(r.id) === b.dataset.edit);
      componentForm(row);
    }));
    $$('[data-install]', main).forEach((b) => b.addEventListener('click', () => installComponentForm(Number(b.dataset.install))));
    $$('[data-remove]', main).forEach((b) => b.addEventListener('click', () => removeComponent(Number(b.dataset.remove), rows.find((r) => String(r.id) === b.dataset.remove))));
  };
  paint();

  $$('[data-filter]', main).forEach((button) => button.addEventListener('click', () => {
    componentState.filter = button.dataset.filter;
    $$('[data-filter]', main).forEach((b) => b.classList.toggle('active', b === button));
    paint();
  }));
  $('#component-search').addEventListener('input', (event) => { componentState.q = event.target.value; paint(); });
  $('#new-component')?.addEventListener('click', () => componentForm());
};

function componentForm(row = null) {
  openResourceForm({
    resource: 'components',
    id: row ? row.id : null,
    title: row ? 'Edit component ' + row.serial_number : 'New component',
    subtitle: 'Serial numbers are unique. Installation is a separate, audited action.',
    fields: [
      { name: 'serial_number', label: 'Serial number', required: true, value: row?.serial_number },
      { name: 'component_type_id', label: 'Component type', type: 'select', required: true, empty: 'Select a type', options: LOOKUPS.component_types(), value: row?.component_type_id },
      { name: 'status', label: 'Status', type: 'select', options: LOOKUPS.statuses('component_status'), value: row?.component_status || 'In Stock' },
      { name: 'manufacture_date', label: 'Manufacture date', type: 'date' },
      { name: 'life_limit_date', label: 'Life limit date', type: 'date', value: row?.life_limit_date },
      { name: 'accumulated_hours', label: 'Accumulated hours', type: 'number', step: '0.1', min: 0, value: row?.accumulated_hours ?? 0 },
      { name: 'accumulated_cycles', label: 'Accumulated cycles', type: 'number', min: 0, value: row?.accumulated_cycles ?? 0 },
      { name: 'notes', label: 'Notes', type: 'textarea', full: true, value: row?.notes },
    ],
  });
}

function installComponentForm(componentId) {
  openResourceForm({
    endpoint: `/components/${componentId}/install`,
    title: 'Install component',
    subtitle: 'A component can only have one open installation. Hours and cycles are carried into the new installation.',
    submitLabel: 'Install',
    fields: [
      { name: 'aircraft_id', label: 'Aircraft', type: 'select', required: true, empty: 'Select aircraft', options: LOOKUPS.aircraft() },
      { name: 'position', label: 'Mount position', required: true, placeholder: 'e.g. Engine 1 / LH main gear' },
      { name: 'installed_at', label: 'Installed on', type: 'date', value: new Date().toISOString().slice(0, 10) },
    ],
    onSaved() { route(true); },
  });
}

async function removeComponent(componentId, row) {
  const yes = await confirmDialog('Remove component', `Remove ${row?.serial_number || 'this component'} from ${row?.registration || 'the aircraft'}?`, 'Remove');
  if (!yes) return;
  try {
    await api('POST', `/components/${componentId}/remove`, {});
    toast('Component removed and returned to stock', 'success');
    route(true);
  } catch (error) {
    toast(error.message, 'error', 7000);
  }
}

/* ---------------------------------------------------------------------
   Condition monitoring
   --------------------------------------------------------------------- */
PAGES.monitoring = async function renderMonitoring(main) {
  const components = state.lookups.components || [];
  const installed = components.filter((c) => c.aircraft_id);
  if (!monitorState.componentId && installed.length) monitorState.componentId = installed[0].id;

  main.innerHTML = `
    <div class="page-intro">
      <div><h2>Condition monitoring</h2>
        <p>Sensor readings are classified by trigger against the component type baseline. High readings warn; critical readings raise an alert and ground the aircraft.</p></div>
      <div class="page-actions">${roleIn(['Admin', 'Engineer', 'Technician']) ? '<button class="btn btn-primary" id="new-reading">+ Record reading</button>' : ''}</div>
    </div>
    <div class="panel" style="margin-bottom:16px">
      <div class="panel-body">
        <div class="flex" style="flex-wrap:wrap">
          <label class="field" style="margin:0;min-width:320px"><span>Component</span>
            <select id="monitor-component">${options(installed.map((c) => ({ id: c.id, label: c.serial_number + ' · ' + c.type_name + ' · ' + (c.registration || '') })), monitorState.componentId)}</select>
          </label>
          <div class="flex" style="margin-left:auto;gap:18px" id="monitor-summary"></div>
        </div>
      </div>
    </div>
    <div class="grid-2">
      <div class="panel">
        <div class="panel-head"><div><h3>Sensor trend</h3><p>Latest readings with 5-point moving average</p></div><span class="chip" id="trend-chip">—</span></div>
        <div class="panel-body"><div class="chart-box lg"><canvas id="chart-trend"></canvas></div></div>
      </div>
      <div class="panel">
        <div class="panel-head"><div><h3>Reading ledger</h3><p>Most recent first</p></div></div>
        <div class="panel-body flush" id="reading-table"></div>
      </div>
    </div>`;

  const paint = async () => {
    const id = monitorState.componentId;
    const readings = await api('GET', '/readings?component_id=' + id);
    const component = components.find((c) => c.id === id);
    const latest = readings[0];
    $('#monitor-summary').innerHTML = component ? `
      <div class="mini-metrics" style="margin:0">
        <div><b>${num(component.life_used_pct, 1)}%</b><span>Life used</span></div>
        <div><b>${num(component.risk_score, 1)}</b><span>Risk score</span></div>
        <div><b>${latest ? num(latest.reading_value, 2) : '—'}</b><span>Latest ${latest ? esc(latest.unit) : 'value'}</span></div>
      </div>` : '';
    $('#trend-chip').textContent = latest ? badge(latest.reading_status) : 'No readings';

    const ordered = [...readings].reverse();
    const sensors = [...new Set(ordered.map((r) => r.sensor_type))];
    const palette = { vibration: '#dc2626', temperature: '#ea580c', oil_pressure: '#2563eb', hydraulic_pressure: '#06b6d4' };
    chart('chart-trend', {
      type: 'line',
      data: {
        labels: ordered.map((r) => new Date(String(r.recorded_at).replace(' ', 'T')).toLocaleDateString('en-GB', { day: '2-digit', month: 'short' })),
        datasets: sensors.map((sensor) => ({
          label: sensor.replace(/_/g, ' '),
          data: ordered.map((r) => (r.sensor_type === sensor ? Number(r.reading_value) : null)),
          borderColor: palette[sensor] || '#7c3aed',
          backgroundColor: 'transparent',
          tension: .3, borderWidth: 2, pointRadius: 2, spanGaps: true,
        })),
      },
      options: {
        responsive: true, maintainAspectRatio: false,
        interaction: { mode: 'index', intersect: false },
        plugins: { legend: { position: 'bottom', labels: { boxWidth: 8, usePointStyle: true, pointStyle: 'circle', padding: 14 } } },
        scales: { x: { grid: { display: false }, ticks: { maxTicksLimit: 8 } }, y: { beginAtZero: false, grid: { color: '#f1f5f9' } } },
      },
    });

    $('#reading-table').innerHTML = readings.length ? `<div class="table-wrap"><table class="data">
      <thead><tr><th>Sensor</th><th class="num">Value</th><th>Status</th><th class="num">Δ</th><th>Trend</th><th>Recorded</th></tr></thead>
      <tbody>${readings.slice(0, 20).map((r) => `<tr>
        <td>${esc(r.sensor_type.replace(/_/g, ' '))}<span class="sub">${num(r.baseline_value, 2)} ${esc(r.unit)} baseline</span></td>
        <td class="num strong">${num(r.reading_value, 2)}</td>
        <td>${badge(r.reading_status)}</td>
        <td class="num">${r.delta === null ? '—' : (Number(r.delta) > 0 ? '+' : '') + num(r.delta, 2)}</td>
        <td>${badge(r.trend)}</td>
        <td class="muted">${dtFmt(r.recorded_at)}</td>
      </tr>`).join('')}</tbody></table></div>` : emptyState('No readings for this component');
  };

  await paint();

  $('#monitor-component').addEventListener('change', (event) => {
    monitorState.componentId = Number(event.target.value);
    destroyCharts();
    paint();
  });
  $('#new-reading')?.addEventListener('click', () => readingForm());
};

function readingForm() {
  const components = (state.lookups.components || []).filter((c) => c.aircraft_id);
  openResourceForm({
    endpoint: '/readings',
    title: 'Record sensor reading',
    subtitle: 'The classification trigger sets Normal / High / Critical and may raise an alert or ground the aircraft.',
    submitLabel: 'Record reading',
    fields: [
      { name: 'component_id', label: 'Component', type: 'select', required: true, empty: 'Select component', options: components.map((c) => ({ id: c.id, label: c.serial_number + ' · ' + c.type_name + ' (' + c.registration + ')' })), value: monitorState.componentId },
      { name: 'aircraft_id', label: 'Aircraft', type: 'select', required: true, empty: 'Select aircraft', options: LOOKUPS.aircraft() },
      { name: 'sensor_type', label: 'Sensor', type: 'select', required: true, options: LOOKUPS.statuses('sensor_types') },
      { name: 'reading_value', label: 'Reading value', type: 'number', step: '0.01', required: true },
      { name: 'recorded_at', label: 'Recorded at', type: 'datetime-local', full: true },
    ],
    onSaved() {
      api('GET', '/lookups').then((l) => { state.lookups = l; });
      route(true);
    },
  });
}
