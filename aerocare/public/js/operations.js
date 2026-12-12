/* =====================================================================
   AeroCare · work orders and alerts
   ===================================================================== */
'use strict';

const woState = { filter: 'Open', q: '' };
const alertState = { filter: 'Open', q: '' };

/* ---------------------------------------------------------------------
   Work orders
   --------------------------------------------------------------------- */
PAGES.workorders = async function renderWorkOrders(main) {
  const rows = await api('GET', '/resources/work_orders');
  const statuses = ['Open', 'Assigned', 'In Progress', 'Inspected', 'Closed', 'Void', 'All'];
  const canWrite = roleIn(['Admin', 'Engineer']);

  main.innerHTML = `
    <div class="page-intro">
      <div><h2>Work order register</h2>
        <p>Forward-only workflow: Open → Assigned → In Progress → Inspected → Closed. Records are never deleted; a work order can only be voided with a reason.</p></div>
      <div class="page-actions">${canWrite ? '<button class="btn btn-primary" id="new-wo">+ New work order</button>' : ''}</div>
    </div>
    <div class="toolbar">
      <div class="filter-pills">${statuses.map((s) => `<button class="pill ${woState.filter === s ? 'active' : ''}" data-filter="${s}">${s}${s !== 'All' ? ` <span class="muted">${rows.filter((r) => r.status === s).length}</span>` : ''}</button>`).join('')}</div>
      <div class="search-box"><input id="wo-search" placeholder="Search number, aircraft, title" value="${attr(woState.q)}"></div>
    </div>
    <div class="panel"><div class="panel-body flush" id="wo-table"></div></div>`;

  const paint = () => {
    const term = woState.q.toLowerCase();
    const list = rows.filter((wo) => {
      const filterOk = woState.filter === 'All' || wo.status === woState.filter;
      const searchOk = !term || [wo.wo_number, wo.registration, wo.title, wo.technician_name, wo.component_type].join(' ').toLowerCase().includes(term);
      return filterOk && searchOk;
    });
    $('#wo-table').innerHTML = list.length ? `<div class="table-wrap"><table class="data">
      <thead><tr><th>Work order</th><th>Aircraft</th><th>Type</th><th>Status</th><th>Priority</th><th>Technician</th><th class="num">Cost</th><th>Opened</th><th></th></tr></thead>
      <tbody>${list.map((wo) => `<tr>
        <td><span class="strong">${esc(wo.wo_number)}</span><span class="sub">${esc(wo.title)}</span></td>
        <td><span class="strong">${esc(wo.registration)}</span><span class="sub">${esc(wo.component_type || wo.model_name)}</span></td>
        <td>${esc(wo.wo_type)}</td>
        <td>${badge(wo.status)}</td>
        <td>${badge(wo.priority)}</td>
        <td>${esc(wo.technician_name || 'Unassigned')}<span class="sub">${wo.inspector_name ? 'Insp. ' + esc(wo.inspector_name) : ''}</span></td>
        <td class="num">${wo.total_cost ? money(wo.total_cost) : '—'}</td>
        <td class="muted">${dateFmt(wo.opened_at)}</td>
        <td class="right"><button class="btn btn-ghost btn-xs" data-wo="${wo.id}">Open</button></td>
      </tr>`).join('')}</tbody></table></div>` : emptyState('No work orders match these filters');

    $$('[data-wo]', main).forEach((button) => button.addEventListener('click', () => workOrderDetail(Number(button.dataset.wo))));
  };
  paint();

  $$('[data-filter]', main).forEach((button) => button.addEventListener('click', () => {
    woState.filter = button.dataset.filter;
    $$('[data-filter]', main).forEach((b) => b.classList.toggle('active', b === button));
    paint();
  }));
  $('#wo-search').addEventListener('input', (event) => { woState.q = event.target.value; paint(); });
  $('#new-wo')?.addEventListener('click', workOrderForm);
};

function workOrderForm() {
  openResourceForm({
    endpoint: '/work-orders',
    title: 'New work order',
    subtitle: 'The procedure inserts the work order in Open status and writes the audit entry in one transaction.',
    submitLabel: 'Create work order',
    fields: [
      { name: 'aircraft_id', label: 'Aircraft', type: 'select', required: true, empty: 'Select aircraft', options: LOOKUPS.aircraft() },
      { name: 'component_id', label: 'Component (optional)', type: 'select', empty: 'No specific component', options: LOOKUPS.components() },
      { name: 'wo_type', label: 'Work type', type: 'select', options: LOOKUPS.statuses('wo_types'), value: 'Unscheduled' },
      { name: 'priority', label: 'Priority', type: 'select', options: LOOKUPS.statuses('priority'), value: 'Normal' },
      { name: 'task_id', label: 'Maintenance task (optional)', type: 'select', empty: 'None', options: LOOKUPS.tasks() },
      { name: 'directive_id', label: 'Directive (optional)', type: 'select', empty: 'None', options: LOOKUPS.directives() },
      { name: 'title', label: 'Title', required: true, full: true, placeholder: 'e.g. Engine vibration rectification', max: 160 },
      { name: 'description', label: 'Description', type: 'textarea', full: true, rows: 3 },
    ],
    onSaved() {
      woState.filter = 'All';
      route(true);
    },
  });
}

async function workOrderDetail(id) {
  try {
    const wo = await api('GET', '/work-orders/' + id);
    const steps = ['Open', 'Assigned', 'In Progress', 'Inspected', 'Closed'];
    const stepIndex = steps.indexOf(wo.status);
    const canWrite = roleIn(['Admin', 'Engineer']);
    const canStart = canWrite || (state.user.role === 'Technician' && Number(state.user.technician_id) === Number(wo.assigned_technician_id));
    const canInspect = roleIn(['Admin', 'Engineer', 'Inspector']);
    const active = !['Closed', 'Void'].includes(wo.status);

    const body = `
      ${wo.status === 'Void' ? `<div class="form-note" style="margin-bottom:15px;border-color:#f3c2c2;background:#fff7f7;color:#a13333"><b>Void:</b> ${esc(wo.void_reason || 'no reason recorded')}</div>` : ''}
      <div class="detail-grid">
        <div class="detail-item"><span>Work order</span><b class="mono">${esc(wo.wo_number)}</b></div>
        <div class="detail-item"><span>Status</span><b>${badge(wo.status)}</b></div>
        <div class="detail-item"><span>Priority</span><b>${badge(wo.priority)}</b></div>
        <div class="detail-item"><span>Work type</span><b>${esc(wo.wo_type)}</b></div>
        <div class="detail-item"><span>Aircraft</span><b>${esc(wo.registration)}</b></div>
        <div class="detail-item"><span>Component</span><b>${esc(wo.serial_number || '—')}</b></div>
        <div class="detail-item"><span>Technician</span><b>${esc(wo.technician_name || 'Unassigned')}</b></div>
        <div class="detail-item"><span>Inspector</span><b>${esc(wo.inspector_name || 'Not inspected')}</b></div>
        <div class="detail-item"><span>Opened</span><b>${dtFmt(wo.opened_at)}</b></div>
        <div class="detail-item"><span>Closed</span><b>${wo.closed_at ? dtFmt(wo.closed_at) : '—'}</b></div>
        <div class="detail-item"><span>Labour</span><b>${num(wo.labor_hours, 2)} h @ ${money(wo.labor_rate)}</b></div>
        <div class="detail-item"><span>Total cost</span><b>${wo.total_cost ? money(wo.total_cost) : '—'}</b></div>
      </div>

      <div class="form-note" style="margin-bottom:16px">
        <b>${esc(wo.title)}</b>${wo.description ? '<br>' + esc(wo.description) : ''}
        ${wo.aircraft_health && wo.aircraft_health.blockers ? `<br><span style="color:#b45309">Airworthiness blockers: ${esc(wo.aircraft_health.blockers)}</span>` : ''}
      </div>

      ${wo.status !== 'Void' ? `<div class="section-title"><h4>Workflow</h4></div>
      <div class="timeline" style="margin-bottom:15px">${steps.map((step, index) => `<div class="timeline-item" style="opacity:${index <= stepIndex ? 1 : .45}">
        <b>${step}</b><span>${index < stepIndex ? 'Completed' : index === stepIndex ? 'Current stage' : 'Pending'}</span>
      </div>`).join('')}</div>` : ''}

      <div class="section-title"><h4>Allocated parts (${wo.parts.length})</h4>${active ? '<button class="btn btn-soft btn-xs" id="add-part">+ Add part</button>' : ''}</div>
      ${wo.parts.length ? `<div class="table-wrap"><table class="data">
        <thead><tr><th>Part</th><th class="num">Qty</th><th class="num">Unit price</th><th class="num">Line total</th><th class="num">In stock</th></tr></thead>
        <tbody>${wo.parts.map((p) => `<tr><td class="strong">${esc(p.part_number)}<span class="sub">${esc(p.part_name)}</span></td><td class="num">${p.quantity}</td><td class="num">${money(p.unit_price)}</td><td class="num">${money(Number(p.quantity) * Number(p.unit_price))}</td><td class="num">${p.stock_qty}</td></tr>`).join('')}</tbody>
      </table></div>` : emptyState('No parts allocated')}

      <div class="section-title"><h4>Inspections (${wo.inspections.length})</h4></div>
      ${wo.inspections.length ? `<div class="table-wrap"><table class="data">
        <thead><tr><th>Inspector</th><th>Result</th><th>Remarks</th><th>Date</th><th>Signature</th></tr></thead>
        <tbody>${wo.inspections.map((i) => `<tr><td class="strong">${esc(i.inspector_name)}</td><td>${badge(i.result)}</td><td>${esc(i.remarks || '—')}</td><td class="muted">${dtFmt(i.inspected_at)}</td><td class="mono small">${esc(String(i.signature_hash || '').slice(0, 18))}…</td></tr>`).join('')}</tbody>
      </table></div>` : emptyState('No inspections recorded')}

      <div class="section-title"><h4>Audit history</h4></div>
      ${wo.history.length ? `<div class="timeline">${wo.history.slice(0, 12).map((h) => `<div class="timeline-item">
        <b>${esc(h.action)}${h.field_name ? ' · ' + esc(h.field_name) : ''}</b>
        <span>${esc(h.old_value || '—')} → ${esc(h.new_value || '—')}${h.username ? ' · ' + esc(h.username) : ''}${h.reason ? ' · ' + esc(h.reason) : ''}</span>
        <time>${dtFmt(h.changed_at)}</time>
      </div>`).join('')}</div>` : emptyState('No audit entries')}`;

    const actions = [];
    if (active && canWrite && wo.status === 'Open') actions.push('<button class="btn btn-primary" id="wo-assign">Assign technician</button>');
    if (active && canStart && wo.status === 'Assigned') actions.push('<button class="btn btn-primary" id="wo-start">Start work</button>');
    if (active && canInspect && wo.status === 'In Progress') actions.push('<button class="btn btn-primary" id="wo-inspect">Record inspection</button>');
    if (active && canWrite && wo.status === 'Inspected') actions.push('<button class="btn btn-green" id="wo-close">Close work order</button>');
    if (active && canWrite) actions.push('<button class="btn btn-danger" id="wo-void">Void</button>');

    showModal({
      title: wo.wo_number,
      subtitle: `${wo.registration} · ${wo.title}`,
      size: 'xwide',
      body,
      footer: `<button class="btn btn-ghost" type="button" data-close>Close</button>${actions.join('')}`,
      onMount(root) {
        root.querySelectorAll('[data-close]').forEach((b) => b.addEventListener('click', closeModal));
        $('#wo-assign')?.addEventListener('click', () => assignWo(id));
        $('#wo-start')?.addEventListener('click', () => startWo(id));
        $('#wo-inspect')?.addEventListener('click', () => inspectWo(id, wo));
        $('#wo-close')?.addEventListener('click', () => closeWo(id));
        $('#wo-void')?.addEventListener('click', () => voidWo(id));
        $('#add-part')?.addEventListener('click', () => addPartToWo(id));
      },
    });
  } catch (error) {
    toast(error.message, 'error', 7000);
  }
}

function refreshWo(id) {
  route(true);
  setTimeout(() => workOrderDetail(id), 120);
}

function assignWo(id) {
  openResourceForm({
    endpoint: `/work-orders/${id}/assign`,
    title: 'Assign technician',
    subtitle: 'The trigger checks the licence, expiry and required skill for the component type.',
    submitLabel: 'Assign',
    fields: [{ name: 'technician_id', label: 'Technician', type: 'select', required: true, empty: 'Select technician', options: LOOKUPS.technicians(), full: true }],
    onSaved() { refreshWo(id); },
  });
}

async function startWo(id) {
  const yes = await confirmDialog('Start work', 'Move this work order to In Progress? This stage cannot be reversed.', 'Start work');
  if (!yes) return;
  try {
    await api('POST', `/work-orders/${id}/start`, {});
    toast('Work order is now In Progress', 'success');
    refreshWo(id);
  } catch (error) {
    toast(error.message, 'error', 7000);
  }
}

function inspectWo(id, wo) {
  const userTech = state.user.technician_id;
  const inspectors = LOOKUPS.inspectors();
  openResourceForm({
    endpoint: `/work-orders/${id}/inspect`,
    title: 'Independent inspection',
    subtitle: 'Dual sign-off: the inspector must be a different technician from the performing technician.',
    submitLabel: 'Sign inspection',
    fields: [
      { name: 'inspector_id', label: 'Inspector', type: 'select', required: true, empty: 'Select inspector', options: inspectors, value: state.user.role === 'Inspector' ? userTech : '' },
      { name: 'result', label: 'Result', type: 'select', required: true, options: [{ id: 'Pass', label: 'Pass' }, { id: 'Fail', label: 'Fail' }], value: 'Pass' },
      { name: 'labor_hours', label: 'Labour hours', type: 'number', step: '0.25', min: 0, max: 500, value: wo.labor_hours || '' },
      { name: 'remarks', label: 'Remarks', type: 'textarea', full: true, rows: 3, placeholder: 'Findings, measurements and signature statement' },
    ],
    onSaved() { refreshWo(id); },
  });
}

async function closeWo(id) {
  const yes = await confirmDialog(
    'Close work order',
    'The close transaction deducts stock for every allocated part, writes stock movements, computes labour and parts cost, resolves related alerts, updates component hours and writes the audit trail. This cannot be undone.',
    'Close and post costs'
  );
  if (!yes) return;
  try {
    const result = await api('POST', `/work-orders/${id}/close`, {});
    toast('Work order closed · total cost ' + money(result.total_cost), 'success');
    refreshWo(id);
  } catch (error) {
    toast(error.message, 'error', 8000);
  }
}

function voidWo(id) {
  openResourceForm({
    endpoint: `/work-orders/${id}/void`,
    title: 'Void work order',
    subtitle: 'Voiding keeps the record and requires a reason. Closed work orders cannot be voided.',
    submitLabel: 'Void work order',
    fields: [{ name: 'reason', label: 'Reason', type: 'textarea', required: true, full: true, rows: 3 }],
    onSaved() { refreshWo(id); },
  });
}

function addPartToWo(id) {
  openResourceForm({
    endpoint: `/work-orders/${id}/parts`,
    title: 'Allocate part',
    subtitle: 'The compatibility trigger checks that the part matches the component type on this work order.',
    submitLabel: 'Add part',
    fields: [
      { name: 'part_id', label: 'Part', type: 'select', required: true, empty: 'Select part', options: LOOKUPS.parts(), full: true },
      { name: 'quantity', label: 'Quantity', type: 'number', min: 1, required: true, value: 1 },
    ],
    onSaved() { refreshWo(id); },
  });
}

/* ---------------------------------------------------------------------
   Alerts
   --------------------------------------------------------------------- */
PAGES.alerts = async function renderAlerts(main) {
  const rows = await api('GET', '/resources/alerts');
  const statuses = ['Open', 'Acknowledged', 'Resolved', 'All'];
  const canResolve = roleIn(['Admin', 'Engineer', 'Inspector', 'Store Manager']);

  main.innerHTML = `
    <div class="page-intro">
      <div><h2>Alert centre</h2>
        <p>Alerts are raised automatically by triggers (sensor thresholds, component life, stock levels, maintenance due). Critical alerts ground the aircraft.</p></div>
      <div class="page-actions"><span class="chip">${rows.filter((r) => r.status !== 'Resolved').length} unresolved</span></div>
    </div>
    <div class="toolbar">
      <div class="filter-pills">${statuses.map((s) => `<button class="pill ${alertState.filter === s ? 'active' : ''}" data-filter="${s}">${s}${s !== 'All' ? ` <span class="muted">${rows.filter((r) => r.status === s).length}</span>` : ''}</button>`).join('')}</div>
      <div class="search-box"><input id="alert-search" placeholder="Search message, aircraft or serial" value="${attr(alertState.q)}"></div>
    </div>
    <div class="panel"><div class="panel-body flush" id="alert-table"></div></div>`;

  const paint = () => {
    const term = alertState.q.toLowerCase();
    const list = rows.filter((a) => {
      const filterOk = alertState.filter === 'All' || a.status === alertState.filter;
      const searchOk = !term || [a.message, a.registration, a.serial_number, a.alert_type, a.category].join(' ').toLowerCase().includes(term);
      return filterOk && searchOk;
    }).sort((a, b) => (a.status === 'Resolved') - (b.status === 'Resolved') || new Date(b.created_at) - new Date(a.created_at));

    $('#alert-table').innerHTML = list.length ? `<div class="table-wrap"><table class="data">
      <thead><tr><th>Severity</th><th>Alert</th><th>Aircraft / component</th><th>Category</th><th>Status</th><th>Linked WO</th><th>Raised</th><th class="right">Action</th></tr></thead>
      <tbody>${list.map((a) => `<tr>
        <td>${badge(a.severity)}</td>
        <td><span class="strong">${esc(a.message)}</span><span class="sub">#${a.id} · ${esc(a.alert_type || '')}</span></td>
        <td>${esc(a.registration || '—')}<span class="sub">${esc(a.serial_number || a.part_number || '')}</span></td>
        <td>${esc(a.category)}</td>
        <td>${badge(a.status)}</td>
        <td>${a.wo_number ? esc(a.wo_number) : '<span class="muted">—</span>'}</td>
        <td class="muted">${dtFmt(a.created_at)}</td>
        <td class="right">${a.status !== 'Resolved' && canResolve ? `<button class="btn btn-ghost btn-xs" data-resolve="${a.id}">Resolve</button>` : ''}</td>
      </tr>`).join('')}</tbody></table></div>` : emptyState('No alerts match these filters');

    $$('[data-resolve]', main).forEach((button) => button.addEventListener('click', () => resolveAlertFlow(Number(button.dataset.resolve))));
  };
  paint();

  $$('[data-filter]', main).forEach((button) => button.addEventListener('click', () => {
    alertState.filter = button.dataset.filter;
    $$('[data-filter]', main).forEach((b) => b.classList.toggle('active', b === button));
    paint();
  }));
  $('#alert-search').addEventListener('input', (event) => { alertState.q = event.target.value; paint(); });
};

function resolveAlertFlow(id) {
  const roleNote = roleIn(['Admin', 'Engineer', 'Inspector', 'Store Manager'])
    ? ''
    : '<div class="form-note" style="color:#a13333;border-color:#f3c2c2;background:#fff7f7">Your role cannot resolve alerts.</div>';
  showModal({
    title: 'Resolve alert #' + id,
    subtitle: 'Resolution is recorded in the audit trail with your user account.',
    body: `${roleNote}<form id="resolve-form"><label class="field"><span>Resolution note</span>
      <textarea name="note" rows="3" maxlength="200" placeholder="What was done to clear the condition?"></textarea></label>
      <div class="form-error hidden" id="resolve-error"></div></form>`,
    footer: `<button class="btn btn-ghost" type="button" data-close>Cancel</button>
             <button class="btn btn-primary" type="submit" form="resolve-form" ${roleNote ? 'disabled' : ''}>Resolve alert</button>`,
    onMount(root) {
      root.querySelector('#resolve-form').addEventListener('submit', async (event) => {
        event.preventDefault();
        try {
          await api('POST', `/alerts/${id}/resolve`, { note: root.querySelector('[name=note]').value || 'resolved from dashboard' });
          closeModal();
          toast('Alert resolved', 'success');
          route(true);
        } catch (error) {
          const box = root.querySelector('#resolve-error');
          box.textContent = error.message;
          box.classList.remove('hidden');
        }
      });
    },
  });
}
