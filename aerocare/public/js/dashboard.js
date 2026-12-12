/* =====================================================================
   AeroCare · dashboard
   ===================================================================== */
'use strict';

PAGES.dashboard = async function renderDashboard(main) {
  const data = await api('GET', '/dashboard');
  const k = data.kpi;

  const kpis = [
    {
      label: 'Fleet health', icon: '◈', color: '#2563eb', soft: '#e8efff',
      value: num(k.fleet_health, 1) + '<small> / 100</small>',
      foot: `${k.in_service} of ${k.aircraft_total} aircraft in service`,
    },
    {
      label: 'Open alerts', icon: '⚠', color: '#dc2626', soft: '#feecec',
      value: k.open_alerts,
      foot: `<span class="up">${k.critical_alerts} critical</span> require action`,
    },
    {
      label: 'Open work orders', icon: '▤', color: '#d97706', soft: '#fff4df',
      value: k.open_work_orders,
      foot: `${k.overdue_tasks} overdue maintenance tasks`,
    },
    {
      label: 'Flight hours', icon: '✈', color: '#16a34a', soft: '#e8f7ee',
      value: num(k.flight_hours, 0),
      foot: `${num(k.incident_rate, 2)} incidents / 1000 FH`,
    },
  ];

  main.innerHTML = `
    <section class="hero-panel">
      <div class="hero-copy">
        <span class="eyebrow">Live fleet overview</span>
        <h2>Safety state of the operation</h2>
        <p>Health is computed from open alerts, overdue maintenance, expired components and component life.</p>
      </div>
      <div class="hero-stats">
        <div class="hero-stat good"><b>${k.in_service}</b><span>In service</span></div>
        <div class="hero-stat warn"><b>${k.maintenance}</b><span>Maintenance</span></div>
        <div class="hero-stat bad"><b>${k.grounded}</b><span>Grounded</span></div>
        <div class="hero-stat"><b>${money(k.total_cost).replace('.00', '')}</b><span>Closed WO cost</span></div>
      </div>
    </section>

    <section class="kpi-grid">
      ${kpis.map((kpi) => `
        <article class="kpi" style="--kpi-color:${kpi.color};--kpi-soft:${kpi.soft}">
          <div class="kpi-label"><span class="kpi-icon">${kpi.icon}</span>${esc(kpi.label)}</div>
          <div class="kpi-value">${kpi.value}</div>
          <div class="kpi-foot">${kpi.foot}</div>
        </article>`).join('')}
    </section>

    <section class="grid-2">
      <div class="panel">
        <div class="panel-head">
          <div><h3>Fleet readiness</h3><p>Health score and airworthiness blockers per aircraft</p></div>
          <div class="panel-tools"><button class="btn btn-ghost btn-xs" data-link="fleet">Full fleet</button></div>
        </div>
        <div class="panel-body flush">${fleetReadiness(data.aircraft)}</div>
      </div>

      <div class="panel">
        <div class="panel-head">
          <div><h3>Open alerts by severity</h3><p>${k.open_alerts} unresolved alert${k.open_alerts === 1 ? '' : 's'}</p></div>
          <div class="panel-tools"><button class="btn btn-ghost btn-xs" data-link="alerts">Alert centre</button></div>
        </div>
        <div class="panel-body">
          <div class="chart-box sm"><canvas id="chart-severity"></canvas></div>
        </div>
      </div>
    </section>

    <section class="grid-2">
      <div class="panel">
        <div class="panel-head">
          <div><h3>Maintenance cost trend</h3><p>Closed work orders by month</p></div>
          <div class="panel-tools"><span class="chip">Labour + parts</span></div>
        </div>
        <div class="panel-body"><div class="chart-box"><canvas id="chart-cost"></canvas></div></div>
      </div>

      <div class="panel">
        <div class="panel-head">
          <div><h3>Highest-risk components</h3><p>Life used, failure history and alerts</p></div>
          <div class="panel-tools"><button class="btn btn-ghost btn-xs" data-link="components">All components</button></div>
        </div>
        <div class="panel-body flush">${topRisk(data.riskTop)}</div>
      </div>
    </section>

    <section class="grid-2">
      <div class="panel">
        <div class="panel-head">
          <div><h3>Open work orders</h3><p>Ordered by priority and age</p></div>
          <div class="panel-tools"><button class="btn btn-ghost btn-xs" data-link="workorders">Work order register</button></div>
        </div>
        <div class="panel-body flush">${openWorkOrders(data.openWorkOrders)}</div>
      </div>

      <div class="panel">
        <div class="panel-head">
          <div><h3>Latest alerts</h3><p>Newest unresolved events</p></div>
          <div class="panel-tools"><span class="chip">${k.critical_alerts} critical</span></div>
        </div>
        <div class="panel-body flush">${latestAlerts(data.recentAlerts)}</div>
      </div>
    </section>

    <section class="grid-3">
      <div class="panel">
        <div class="panel-head"><div><h3>Upcoming maintenance</h3><p>Due date and mandatory tasks</p></div></div>
        <div class="panel-body flush">${upcoming(data.upcoming)}</div>
      </div>
      <div class="panel">
        <div class="panel-head"><div><h3>Stock attention</h3><p>Parts below or near minimum</p></div></div>
        <div class="panel-body flush">${stockAttention(data.inventory)}</div>
      </div>
      <div class="panel">
        <div class="panel-head"><div><h3>Latest sensor readings</h3><p>Condition monitoring feed</p></div></div>
        <div class="panel-body flush">${latestReadings(data.latestReadings)}</div>
      </div>
    </section>`;

  // Doughnut: open alerts by severity.
  const severityOrder = ['Critical', 'High', 'Medium', 'Low'];
  const severityColors = { Critical: '#dc2626', High: '#ea580c', Medium: '#d97706', Low: '#16a34a' };
  const severityMap = Object.fromEntries(data.alertsBySeverity.map((r) => [r.severity, Number(r.count)]));
  const severityValues = severityOrder.map((s) => severityMap[s] || 0);
  const hasSeverity = severityValues.some((v) => v > 0);

  chart('chart-severity', {
    type: 'doughnut',
    data: {
      labels: hasSeverity ? severityOrder : ['No open alerts'],
      datasets: [{
        data: hasSeverity ? severityValues : [1],
        backgroundColor: hasSeverity ? severityOrder.map((s) => severityColors[s]) : ['#e2e8f0'],
        borderWidth: 0,
        borderRadius: 3,
        spacing: 2,
      }],
    },
    options: {
      responsive: true,
      maintainAspectRatio: false,
      cutout: '66%',
      plugins: {
        legend: { position: 'right', labels: { boxWidth: 8, boxHeight: 8, usePointStyle: true, pointStyle: 'circle', padding: 14 } },
      },
    },
  });

  // Line: maintenance cost trend (labour vs parts).
  const labels = data.costTrend.map((r) => r.period);
  chart('chart-cost', {
    type: 'line',
    data: {
      labels,
      datasets: [
        {
          label: 'Labour',
          data: data.costTrend.map((r) => Number(r.labor_cost)),
          borderColor: '#2563eb',
          backgroundColor: 'rgba(37,99,235,.08)',
          fill: true, tension: .35, borderWidth: 2, pointRadius: 2,
        },
        {
          label: 'Parts',
          data: data.costTrend.map((r) => Number(r.parts_cost)),
          borderColor: '#06b6d4',
          backgroundColor: 'rgba(6,182,212,.06)',
          fill: true, tension: .35, borderWidth: 2, pointRadius: 2,
        },
      ],
    },
    options: {
      responsive: true,
      maintainAspectRatio: false,
      interaction: { mode: 'index', intersect: false },
      plugins: { legend: { position: 'bottom', labels: { boxWidth: 8, usePointStyle: true, pointStyle: 'circle', padding: 16 } } },
      scales: {
        x: { grid: { display: false }, ticks: { maxRotation: 0 } },
        y: { beginAtZero: true, grid: { color: '#f1f5f9' }, ticks: { callback: (v) => '$' + Number(v).toLocaleString() } },
      },
    },
  });

  $$('[data-link]', main).forEach((button) => {
    button.addEventListener('click', () => go(button.dataset.link));
  });

  main.addEventListener('click', (event) => {
    const target = event.target.closest('[data-aircraft], [data-wo], [data-resolve]');
    if (!target) return;
    if (target.dataset.aircraft && typeof aircraftDetail === 'function') aircraftDetail(Number(target.dataset.aircraft));
    if (target.dataset.wo && typeof workOrderDetail === 'function') workOrderDetail(Number(target.dataset.wo));
    if (target.dataset.resolve && typeof resolveAlertFlow === 'function') resolveAlertFlow(Number(target.dataset.resolve));
  });
};

function fleetReadiness(rows) {
  if (!rows.length) return emptyState('No aircraft');
  return `<div class="table-wrap"><table class="data">
    <thead><tr><th>Aircraft</th><th>Status</th><th>Health</th><th class="num">Alerts</th><th>Airworthiness</th><th></th></tr></thead>
    <tbody>${rows.map((a) => `<tr>
      <td><span class="strong">${esc(a.registration)}</span><span class="sub">${esc(a.model_name)}</span></td>
      <td>${badge(a.status)}</td>
      <td style="min-width:120px">${healthBar(a.health_score)}</td>
      <td class="num">${a.open_alerts}${a.critical_alerts ? ` <span class="badge badge-critical">${a.critical_alerts} crit</span>` : ''}</td>
      <td>${a.airworthy == 1 ? badge('Airworthy') : `<span class="badge badge-grounded" title="${attr(a.blockers || '')}">Blocked</span>`}</td>
      <td class="right"><button class="btn btn-ghost btn-xs" data-aircraft="${a.aircraft_id}">Open</button></td>
    </tr>`).join('')}</tbody>
  </table></div>`;
}

function topRisk(rows) {
  if (!rows.length) return emptyState('No component risk data');
  return `<div class="list">${rows.map((c) => `
    <div class="list-item">
      <span class="list-dot ${c.risk_class === 'Critical' ? 'red' : c.risk_class === 'High' ? 'amber' : 'green'}"></span>
      <div class="list-item-body">
        <b>${esc(c.serial_number)} · ${esc(c.type_name)}</b>
        <span>${esc(c.registration || 'Not installed')} · life used ${num(c.life_used_pct, 1)}%</span>
      </div>
      <div class="list-item-meta">${badge(c.risk_class)}<br>${num(c.risk_score, 1)}</div>
    </div>`).join('')}</div>`;
}

function openWorkOrders(rows) {
  if (!rows.length) return emptyState('No open work orders', 'The fleet has no outstanding maintenance.');
  return `<div class="table-wrap"><table class="data">
    <thead><tr><th>Work order</th><th>Status</th><th>Priority</th><th>Technician</th></tr></thead>
    <tbody>${rows.map((wo) => `<tr>
      <td><span class="strong">${esc(wo.wo_number)}</span><span class="sub">${esc(wo.registration)} · ${esc(wo.title)}</span></td>
      <td>${badge(wo.status)}</td>
      <td>${badge(wo.priority)}</td>
      <td>${esc(wo.technician_name || 'Unassigned')}</td>
    </tr>`).join('')}</tbody>
  </table></div>`;
}

function latestAlerts(rows) {
  if (!rows.length) return emptyState('No open alerts', 'Nothing requires attention right now.');
  return `<div class="list">${rows.slice(0, 6).map((a) => `
    <div class="list-item">
      <span class="list-dot ${a.severity === 'Critical' ? 'red' : a.severity === 'High' ? 'amber' : ''}"></span>
      <div class="list-item-body">
        <b>${esc(a.message)}</b>
        <span>${esc(a.registration || 'Fleet')}${a.serial_number ? ' · ' + esc(a.serial_number) : ''}</span>
      </div>
      <div class="list-item-meta">${badge(a.severity)}<br>${timeAgo(a.created_at)}</div>
    </div>`).join('')}</div>`;
}

function upcoming(rows) {
  if (!rows.length) return emptyState('No scheduled tasks');
  return `<div class="list">${rows.slice(0, 5).map((t) => {
    const days = daysUntil(t.due_date);
    return `<div class="list-item">
      <span class="list-dot ${t.due_status === 'Overdue' ? 'red' : t.due_status === 'Due Soon' ? 'amber' : 'green'}"></span>
      <div class="list-item-body"><b>${esc(t.registration)} · ${esc(t.task_code)}</b><span>${esc(t.task_name)}</span></div>
      <div class="list-item-meta">${badge(t.due_status)}<br>${days === null ? '' : days < 0 ? Math.abs(days) + 'd overdue' : 'in ' + days + 'd'}</div>
    </div>`;
  }).join('')}</div>`;
}

function stockAttention(rows) {
  if (!rows.length) return emptyState('Stock levels healthy');
  return `<div class="list">${rows.slice(0, 5).map((p) => `
    <div class="list-item">
      <span class="list-dot ${p.stock_state === 'Out of Stock' ? 'red' : 'amber'}"></span>
      <div class="list-item-body"><b>${esc(p.part_number)} · ${esc(p.part_name)}</b><span>${p.stock_qty} in stock · minimum ${p.min_stock}</span></div>
      <div class="list-item-meta">${badge(p.stock_state)}</div>
    </div>`).join('')}</div>`;
}

function latestReadings(rows) {
  if (!rows.length) return emptyState('No sensor readings');
  return `<div class="list">${rows.slice(0, 5).map((r) => `
    <div class="list-item">
      <span class="list-dot ${r.reading_status === 'Critical' ? 'red' : r.reading_status === 'Warning' ? 'amber' : 'green'}"></span>
      <div class="list-item-body"><b>${esc(r.serial_number)} · ${esc(r.sensor_type.replace(/_/g, ' '))}</b><span>${esc(r.registration)} · ${timeAgo(r.recorded_at)}</span></div>
      <div class="list-item-meta">${badge(r.reading_status)}<br>${num(r.reading_value, 2)} ${esc(r.unit)}</div>
    </div>`).join('')}</div>`;
}
