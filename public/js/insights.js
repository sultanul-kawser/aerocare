/* =====================================================================
   AeroCare · reports, audit trail and the chapter-7 demonstration
   ===================================================================== */
'use strict';

const reportState = { key: 'component-risk', catalog: null, rows: [] };
const demoState = { running: false, steps: null, workOrderId: null };

/* ---------------------------------------------------------------------
   Reports
   --------------------------------------------------------------------- */
PAGES.reports = async function renderReports(main) {
  if (!reportState.catalog) reportState.catalog = await api('GET', '/reports');
  const catalog = reportState.catalog;

  main.innerHTML = `
    <div class="page-intro">
      <div><h2>Reports &amp; analytics</h2>
        <p>Every report is a database view using joins, subqueries, GROUP BY / HAVING or window functions — the SQL is the analysis layer.</p></div>
      <div class="page-actions">
        <button class="btn btn-ghost" id="report-export">Export CSV</button>
      </div>
    </div>
    <div class="grid-2" style="grid-template-columns:280px minmax(0,1fr)">
      <div class="panel">
        <div class="panel-head"><div><h3>Report catalogue</h3><p>${catalog.length} reporting views</p></div></div>
        <div class="panel-body flush"><div class="list" id="report-list">
          ${catalog.map((r) => `<button class="list-item" data-report="${r.key}" style="border:0;background:${r.key === reportState.key ? '#f4f8ff' : 'transparent'};text-align:left;width:100%">
            <span class="list-dot" style="background:${r.key === reportState.key ? '#2563eb' : '#cbd5e1'}"></span>
            <span class="list-item-body"><b>${esc(r.title)}</b><span>${esc(r.description)}</span></span>
          </button>`).join('')}
        </div></div>
      </div>
      <div class="panel">
        <div class="panel-head">
          <div><h3 id="report-title">${esc(catalog.find((r) => r.key === reportState.key)?.title || 'Report')}</h3>
            <p id="report-description">${esc(catalog.find((r) => r.key === reportState.key)?.description || '')}</p></div>
          <div class="panel-tools"><span class="chip" id="report-count">—</span></div>
        </div>
        <div class="panel-body flush" id="report-body">
          <div class="page-loading"><span class="spinner"></span> Running report…</div>
        </div>
      </div>
    </div>`;

  const load = async (key) => {
    reportState.key = key;
    $$('#report-list [data-report]').forEach((b) => {
      const active = b.dataset.report === key;
      b.style.background = active ? '#f4f8ff' : 'transparent';
      b.querySelector('.list-dot').style.background = active ? '#2563eb' : '#cbd5e1';
    });
    const info = catalog.find((r) => r.key === key);
    $('#report-title').textContent = info?.title || key;
    $('#report-description').textContent = info?.description || '';
    $('#report-body').innerHTML = '<div class="page-loading"><span class="spinner"></span> Running report…</div>';
    try {
      const rows = await api('GET', '/reports/' + key);
      reportState.rows = rows;
      $('#report-count').textContent = rows.length + ' rows';
      $('#report-body').innerHTML = renderReportTable(rows);
    } catch (error) {
      reportState.rows = [];
      $('#report-body').innerHTML = emptyState('Report failed', error.message);
    }
  };

  $$('#report-list [data-report]').forEach((b) => b.addEventListener('click', () => load(b.dataset.report)));
  $('#report-export').addEventListener('click', () => csvDownload('aerocare-' + reportState.key + '.csv', reportState.rows));
  await load(reportState.key);
};

function humanize(key) {
  return String(key).replace(/_/g, ' ').replace(/\b\w/g, (c) => c.toUpperCase());
}

function renderReportTable(rows) {
  if (!rows.length) return emptyState('This report returned no rows');
  const columns = Object.keys(rows[0]);
  const numeric = new Set(['id', 'aircraft_id', 'component_id', 'supplier_id', 'route_count']);
  return `<div class="table-wrap"><table class="data">
    <thead><tr>${columns.map((c) => `<th class="${isNumericColumn(c, numeric) ? 'num' : ''}">${esc(humanize(c))}</th>`).join('')}</tr></thead>
    <tbody>${rows.map((row) => `<tr>${columns.map((c) => `<td class="${isNumericColumn(c, numeric) ? 'num' : ''}">${fmtReportCell(c, row[c])}</td>`).join('')}</tr>`).join('')}</tbody>
  </table></div>`;
}

function isNumericColumn(key) {
  return /(^|_)(count|hours|cycles|cost|price|score|pct|rate|days|value|qty|total|avg|min|max|alerts|failures|components|work_orders|aircraft)$/.test(key);
}

function fmtReportCell(key, value) {
  if (value === null || value === undefined || value === '') return '<span class="muted">—</span>';
  if (/cost|price/.test(key) && !isNaN(Number(value))) return money(value);
  if (/airworthy|overdue|is_/.test(key) && (value === 0 || value === 1)) {
    const positive = /airworthy/.test(key) ? value == 1 : value == 0;
    const label = /airworthy/.test(key) ? (value == 1 ? 'Yes' : 'No') : (value == 1 ? 'Yes' : 'No');
    return `<span class="${positive ? 'severity-low' : 'severity-critical'}">${label}</span>`;
  }
  if (/at$|_date|^date/.test(key) && String(value).match(/^\d{4}-\d{2}-\d{2}/)) return dateFmt(value);
  if (!isNaN(Number(value)) && String(value).trim() !== '') {
    const decimals = /pct|score|rate|hours|cost|price/.test(key) ? 2 : 0;
    return num(value, decimals);
  }
  return esc(value);
}

/* ---------------------------------------------------------------------
   Audit trail
   --------------------------------------------------------------------- */
PAGES.audit = async function renderAudit(main) {
  const rows = await api('GET', '/resources/audit_log');

  main.innerHTML = `
    <div class="page-intro">
      <div><h2>Audit trail</h2>
        <p>Every trigger and procedure writes old/new values, the acting user and a reason. The audit table is append-only.</p></div>
      <div class="page-actions"><span class="chip">${rows.length} entries</span></div>
    </div>
    <div class="toolbar">
      <div class="filter-pills" id="audit-filters">
        ${['All', 'work_orders', 'aircraft', 'alerts', 'components', 'parts', 'users'].map((t) => `<button class="pill ${t === 'All' ? 'active' : ''}" data-table="${t}">${t === 'All' ? 'All tables' : t}</button>`).join('')}
      </div>
      <div class="search-box"><input id="audit-search" placeholder="Search user, field, value or reason"></div>
    </div>
    <div class="panel"><div class="panel-body flush" id="audit-table"></div></div>`;

  let tableFilter = 'All';
  let term = '';
  const paint = () => {
    const list = rows.filter((a) => {
      const tableOk = tableFilter === 'All' || a.table_name === tableFilter;
      const searchOk = !term || [a.username, a.changed_by_name, a.table_name, a.field_name, a.reason, a.old_value, a.new_value].join(' ').toLowerCase().includes(term);
      return tableOk && searchOk;
    });
    $('#audit-table').innerHTML = list.length ? `<div class="table-wrap"><table class="data">
      <thead><tr><th>When</th><th>User</th><th>Action</th><th>Table / record</th><th>Field</th><th>Old → new</th><th>Reason</th></tr></thead>
      <tbody>${list.slice(0, 500).map((a) => `<tr>
        <td class="muted nowrap">${dtFmt(a.changed_at)}</td>
        <td>${esc(a.username || a.changed_by_name || 'system')}</td>
        <td>${badge(a.action)}</td>
        <td><span class="strong">${esc(a.table_name)}</span><span class="sub">#${a.record_id}</span></td>
        <td class="mono">${esc(a.field_name || '—')}</td>
        <td><span class="muted">${esc(a.old_value || '—')}</span> → <span class="strong">${esc(a.new_value || '—')}</span></td>
        <td class="muted">${esc(a.reason || '')}</td>
      </tr>`).join('')}</tbody></table></div>` : emptyState('No audit entries match these filters');
  };
  paint();

  $$('#audit-filters [data-table]').forEach((b) => b.addEventListener('click', () => {
    tableFilter = b.dataset.table;
    $$('#audit-filters [data-table]').forEach((x) => x.classList.toggle('active', x === b));
    paint();
  }));
  $('#audit-search').addEventListener('input', (event) => { term = event.target.value.toLowerCase(); paint(); });
};

/* ---------------------------------------------------------------------
   Demo
   --------------------------------------------------------------------- */
PAGES.demo = async function renderDemo(main) {
  const data = await api('GET', '/demo/state');
  const canRun = roleIn(['Admin', 'Engineer']);
  const canReset = state.user.role === 'Admin' && data.allow_demo_reset !== false;

  main.innerHTML = `
    <section class="demo-banner">
      <div>
        <span class="eyebrow">Chapter 7 · demonstration</span>
        <h2>Abnormal vibration → grounded → released</h2>
        <p>The script exercises the real triggers and stored procedures: a critical reading raises an alert and grounds the aircraft, the release gate refuses, the work order runs through its full lifecycle and the close transaction restores airworthiness.</p>
        <div class="demo-run-status"><span class="live-dot"></span><span id="demo-status">${data.health?.airworthy == 1 ? 'Aircraft is currently airworthy and in service.' : 'Aircraft has active airworthiness blockers.'}</span></div>
      </div>
      <div class="page-actions" style="flex-direction:column;align-items:stretch">
        ${canRun ? '<button class="btn btn-primary" id="run-demo">▶ Run demo</button>' : ''}
        ${canReset ? '<button class="btn btn-danger btn-sm" id="reset-demo">Reset database</button>' : ''}
      </div>
    </section>

    <div id="demo-output">${demoState.steps ? renderDemoSteps() : renderDemoIntro(data)}</div>

    <div class="grid-2 equal" style="margin-top:17px">
      <div class="panel">
        <div class="panel-head"><div><h3>Demo aircraft state</h3><p id="demo-health-sub">${esc(data.health?.registration || '')} · live</p></div><span id="demo-airworthy"></span></div>
        <div class="panel-body" id="demo-health"></div>
      </div>
      <div class="panel">
        <div class="panel-head"><div><h3>Sensor history</h3><p>Component-level readings</p></div><span class="chip">moving average</span></div>
        <div class="panel-body"><div class="chart-box sm"><canvas id="chart-demo"></canvas></div></div>
      </div>
    </div>

    <div class="grid-2 equal" style="margin-top:17px">
      <div class="panel">
        <div class="panel-head"><div><h3>Latest work orders</h3><p>Demo aircraft only</p></div></div>
        <div class="panel-body flush" id="demo-work-orders"></div>
      </div>
      <div class="panel">
        <div class="panel-head"><div><h3>Audit evidence</h3><p>Automatic + manual changes</p></div></div>
        <div class="panel-body flush" id="demo-audit"></div>
      </div>
    </div>`;

  const paintState = (snapshot) => {
    const h = snapshot.health || {};
    $('#demo-health-sub').textContent = `${h.registration || 'demo aircraft'} · health ${h.health_score ?? '—'}`;
    $('#demo-airworthy').innerHTML = h.airworthy == 1 ? badge('Airworthy') : badge('Grounded');
    $('#demo-health').innerHTML = `<div class="detail-grid" style="grid-template-columns:1fr 1fr;margin:0">
      <div class="detail-item"><span>Status</span><b>${badge(h.status)}</b></div>
      <div class="detail-item"><span>Health</span><b>${num(h.health_score, 1)} / 100</b></div>
      <div class="detail-item"><span>Open alerts</span><b>${num(h.open_alerts)} (${num(h.critical_alerts)} critical)</b></div>
      <div class="detail-item"><span>Open work orders</span><b>${num(h.open_work_orders)}</b></div>
    </div>
    <div class="form-note" style="margin-top:12px;${h.airworthy == 1 ? '' : 'border-color:#f3c2c2;background:#fff7f7;color:#a13333'}">
      ${h.airworthy == 1 ? 'Release gate clear — aircraft may fly.' : esc(h.blockers || 'Blocked by an airworthiness condition')}
    </div>`;

    $('#demo-work-orders').innerHTML = (snapshot.workOrders || []).length ? `<div class="list">${snapshot.workOrders.slice(0, 5).map((wo) => `
      <div class="list-item">
        <span class="list-dot ${wo.status === 'Closed' ? 'green' : 'amber'}"></span>
        <div class="list-item-body"><b>${esc(wo.wo_number)} · ${esc(wo.title)}</b><span>${esc(wo.technician_name || 'unassigned')} · ${wo.total_cost ? money(wo.total_cost) : 'no cost yet'}</span></div>
        <div class="list-item-meta">${badge(wo.status)}<br>${timeAgo(wo.opened_at)}</div>
      </div>`).join('')}</div>` : emptyState('No work orders on the demo aircraft');

    $('#demo-audit').innerHTML = (snapshot.audit || []).length ? `<div class="list">${snapshot.audit.slice(0, 6).map((a) => `
      <div class="list-item">
        <span class="list-dot ${a.action === 'INSERT' ? 'amber' : 'green'}"></span>
        <div class="list-item-body"><b>${esc(a.table_name)} · ${esc(a.action)}${a.field_name ? ' · ' + esc(a.field_name) : ''}</b><span>${esc(a.username || 'system')} ${a.new_value ? '→ ' + esc(a.new_value) : ''}</span></div>
        <div class="list-item-meta">${timeAgo(a.changed_at)}</div>
      </div>`).join('')}</div>` : emptyState('No audit entries yet');

    const readings = [...(snapshot.readings || [])].reverse();
    chart('chart-demo', {
      type: 'line',
      data: {
        labels: readings.map((r) => new Date(String(r.recorded_at).replace(' ', 'T')).toLocaleTimeString('en-GB', { hour: '2-digit', minute: '2-digit' })),
        datasets: [{
          label: 'Vibration (mm/s)',
          data: readings.map((r) => Number(r.reading_value)),
          borderColor: '#06b6d4',
          backgroundColor: 'rgba(6,182,212,.08)',
          fill: true, tension: .3, borderWidth: 2, pointRadius: 2,
        }],
      },
      options: {
        responsive: true, maintainAspectRatio: false,
        plugins: { legend: { display: false } },
        scales: { x: { grid: { display: false }, ticks: { maxTicksLimit: 6 } }, y: { beginAtZero: false, grid: { color: '#f1f5f9' } } },
      },
    });
  };

  paintState(data);

  $('#run-demo')?.addEventListener('click', async () => {
    if (demoState.running) return;
    demoState.running = true;
    const button = $('#run-demo');
    button.disabled = true;
    button.textContent = 'Running…';
    $('#demo-status').textContent = 'Executing triggers and stored procedures…';
    try {
      const result = await api('POST', '/demo/run');
      demoState.steps = result.steps;
      demoState.workOrderId = result.work_order_id;
      $('#demo-output').innerHTML = renderDemoSteps();
      destroyCharts();
      paintState(result.state);
      await refreshLookups();
      $('#demo-status').textContent = 'Demo finished. Aircraft released and work order ' + (result.steps.find((s) => s.key === 'work-order')?.data?.wo_number || '') + ' closed.';
      toast('Demo completed end-to-end', 'success', 6000);
    } catch (error) {
      $('#demo-status').textContent = 'Demo failed: ' + error.message;
      toast(error.message, 'error', 9000);
    } finally {
      demoState.running = false;
      button.disabled = false;
      button.textContent = '▶ Run demo';
    }
  });

  $('#reset-demo')?.addEventListener('click', async () => {
    const yes = await confirmDialog(
      'Reset the database',
      'This rebuilds the AeroCare schema and reloads the seed data. Every change made during testing is discarded. Other databases on the server are not touched.',
      'Rebuild database',
      true
    );
    if (!yes) return;
    const button = $('#reset-demo');
    button.disabled = true;
    button.textContent = 'Rebuilding…';
    try {
      await api('POST', '/demo/reset');
      demoState.steps = null;
      demoState.workOrderId = null;
      await refreshLookups();
      toast('Database rebuilt from seed', 'success', 6000);
      route(true);
    } catch (error) {
      toast(error.message, 'error', 9000);
      button.disabled = false;
      button.textContent = 'Reset database';
    }
  });
};

function renderDemoIntro(data) {
  const steps = [
    ['01', 'Critical vibration reading', 'An INSERT into sensor_readings is classified as Critical by the BEFORE trigger.'],
    ['02', 'Alert + automatic grounding', 'The AFTER trigger raises a Critical alert and changes the aircraft to Grounded.'],
    ['03', 'Release refused', 'sp_release_aircraft calls fn_airworthiness_reason and aborts while the alert is open.'],
    ['04', 'Work order lifecycle', 'A Critical work order is created, a compatible part allocated, then assigned and started.'],
    ['05', 'Independent inspection', 'A different inspector signs Pass; dual sign-off is enforced by trigger.'],
    ['06', 'Close transaction', 'Stock deducted, stock movement written, labour + parts cost posted, alert resolved.'],
    ['07', 'Release succeeds', 'The same release procedure now passes and the aircraft returns to In Service.'],
    ['08', 'Audit evidence', 'Every automatic and manual change is visible with the acting user.'],
  ];
  return `<div class="demo-steps">
    ${steps.map(([n, title, detail]) => `<div class="demo-step">
      <span class="step-index">${n}</span>
      <div class="step-body"><b>${esc(title)}</b><p>${esc(detail)}</p></div>
    </div>`).join('')}
    <div class="form-note" style="margin-top:6px">
      Demo aircraft <b>${esc(data.health?.registration || '')}</b> · component #1 · technician #2 · inspector #7 · part #1. Administrative users can run and reset the scenario.
    </div>
  </div>`;
}

function renderDemoSteps() {
  if (!demoState.steps) return '';
  return `<div class="demo-steps">${demoState.steps.map((step, index) => `<div class="demo-step ${step.expected ? 'expected' : ''} ${step.success ? '' : 'fail'}">
    <span class="step-index">${String(index + 1).padStart(2, '0')}</span>
    <div class="step-body">
      <b>${esc(step.title)}</b>${step.expected ? '<span class="step-tag">expected failure / safety gate</span>' : ''}
      <p>${esc(step.detail)}</p>
      ${step.data ? `<details class="step-data"><summary>Show database result</summary><pre>${esc(JSON.stringify(step.data, null, 2))}</pre></details>` : ''}
    </div>
  </div>`).join('')}</div>`;
}
