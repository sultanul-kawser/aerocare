/* =====================================================================
   AeroCare · inventory, maintenance programme and people
   ===================================================================== */
'use strict';

const assetsState = { inventoryTab: 'parts', maintenanceTab: 'schedules', peopleTab: 'technicians' };

/* ---------------------------------------------------------------------
   Inventory
   --------------------------------------------------------------------- */
PAGES.inventory = async function renderInventory(main) {
  const canEdit = roleIn(['Admin', 'Store Manager']);
  const canReceive = roleIn(['Admin', 'Store Manager']);
  const tab = assetsState.inventoryTab;

  main.innerHTML = `
    <div class="page-intro">
      <div><h2>Stores &amp; inventory</h2>
        <p>Stock levels drive low-stock alerts. Work-order close deducts stock in the same transaction; receipts are written to the stock ledger.</p></div>
      <div class="page-actions">${canEdit ? '<button class="btn btn-primary" id="new-part">+ New part</button>' : ''}</div>
    </div>
    <div class="tabs">
      <button class="tab ${tab === 'parts' ? 'active' : ''}" data-tab="parts">Parts</button>
      <button class="tab ${tab === 'movements' ? 'active' : ''}" data-tab="movements">Stock ledger</button>
    </div>
    <div id="inventory-body"></div>`;

  $$('[data-tab]', main).forEach((button) => button.addEventListener('click', () => {
    assetsState.inventoryTab = button.dataset.tab;
    route(true);
  }));
  $('#new-part')?.addEventListener('click', () => partForm());

  const body = $('#inventory-body');
  if (tab === 'movements') {
    body.innerHTML = '<div class="panel"><div class="panel-body flush"><div class="page-loading"><span class="spinner"></span> Loading ledger…</div></div></div>';
    const rows = await api('GET', '/resources/stock_movements');
    body.innerHTML = `<div class="panel"><div class="panel-body flush">
      <div class="table-wrap"><table class="data">
        <thead><tr><th>When</th><th>Part</th><th>Movement</th><th class="num">Qty</th><th class="num">Unit price</th><th>Work order</th><th>Reference</th><th>User</th></tr></thead>
        <tbody>${rows.map((m) => `<tr>
          <td class="muted">${dtFmt(m.created_at)}</td>
          <td><span class="strong">${esc(m.part_number)}</span><span class="sub">${esc(m.part_name)}</span></td>
          <td>${badge(m.movement_type)}</td>
          <td class="num ${m.movement_type === 'Issue' ? 'severity-high' : 'severity-low'}">${m.movement_type === 'Issue' ? '−' : '+'}${num(m.quantity)}</td>
          <td class="num">${money(m.unit_price)}</td>
          <td class="mono">${esc(m.wo_number || '—')}</td>
          <td class="muted">${esc(m.reference_note || '—')}</td>
          <td>${esc(m.created_by_name || 'system')}</td>
        </tr>`).join('')}</tbody>
      </table></div></div></div>`;
    return;
  }

  body.innerHTML = '<div class="panel"><div class="panel-body flush"><div class="page-loading"><span class="spinner"></span> Loading parts…</div></div></div>';
  const rows = await api('GET', '/resources/parts');
  body.innerHTML = `<div class="panel"><div class="panel-body flush">
    <div class="table-wrap"><table class="data">
      <thead><tr><th>Part</th><th>Component type</th><th>Supplier</th><th class="num">Stock</th><th class="num">Minimum</th><th>Stock state</th><th class="num">Unit price</th><th class="num">Value</th><th class="right">Actions</th></tr></thead>
      <tbody>${rows.map((p) => `<tr>
        <td><span class="strong">${esc(p.part_number)}</span><span class="sub">${esc(p.part_name)}</span></td>
        <td>${esc(p.component_type)}</td>
        <td>${esc(p.supplier_name)}</td>
        <td class="num strong">${num(p.stock_qty)}</td>
        <td class="num">${num(p.min_stock)}</td>
        <td>${badge(p.stock_state)}${p.suggested_reorder_qty > 0 ? `<span class="sub">reorder ${p.suggested_reorder_qty}</span>` : ''}</td>
        <td class="num">${money(p.unit_price)}</td>
        <td class="num">${money(p.stock_value)}</td>
        <td><div class="actions">
          ${canReceive ? `<button class="btn btn-soft btn-xs" data-receive="${p.id}">Receive</button>` : ''}
          ${canEdit ? `<button class="btn btn-ghost btn-xs" data-edit="${p.id}">Edit</button>` : ''}
        </div></td>
      </tr>`).join('')}</tbody>
    </table></div></div></div>`;

  $$('[data-receive]', body).forEach((button) => button.addEventListener('click', () => receiveStock(rows.find((p) => String(p.id) === button.dataset.receive))));
  $$('[data-edit]', body).forEach((button) => button.addEventListener('click', () => partForm(rows.find((p) => String(p.id) === button.dataset.edit))));
};

function partForm(row = null) {
  openResourceForm({
    resource: 'parts',
    id: row ? row.id : null,
    title: row ? 'Edit part ' + row.part_number : 'New part',
    subtitle: 'Part numbers are unique; prices and stock are validated by CHECK constraints.',
    fields: [
      { name: 'part_number', label: 'Part number', required: true, value: row?.part_number },
      { name: 'part_name', label: 'Part name', required: true, value: row?.part_name },
      { name: 'component_type_id', label: 'Component type', type: 'select', required: true, empty: 'Select type', options: LOOKUPS.component_types(), value: row?.component_type_id },
      { name: 'supplier_id', label: 'Supplier', type: 'select', required: true, empty: 'Select supplier', options: LOOKUPS.suppliers(), value: row?.supplier_id },
      { name: 'unit_price', label: 'Unit price', type: 'number', step: '0.01', min: 0, required: true, value: row?.unit_price },
      { name: 'stock_qty', label: 'Stock quantity', type: 'number', min: 0, value: row?.stock_qty ?? 0 },
      { name: 'min_stock', label: 'Minimum stock', type: 'number', min: 0, value: row?.min_stock ?? 0 },
      { name: 'bin_location', label: 'Bin location', value: row?.bin_location },
      { name: 'is_active', label: 'Active part', type: 'checkbox', value: row ? row.is_active == 1 : true },
    ],
  });
}

function receiveStock(part) {
  if (!part) return;
  openResourceForm({
    endpoint: `/parts/${part.id}/receive`,
    title: 'Receive stock · ' + part.part_number,
    subtitle: `${part.part_name} · current stock ${part.stock_qty}, minimum ${part.min_stock}. A receipt is written to the stock ledger and clears low-stock alerts when the level recovers.`,
    submitLabel: 'Receive stock',
    fields: [
      { name: 'quantity', label: 'Quantity received', type: 'number', min: 1, required: true, value: Math.max(Number(part.suggested_reorder_qty) || 1, 1) },
      { name: 'note', label: 'Reference note', full: true, placeholder: 'Delivery note / invoice number', value: 'manual receipt' },
    ],
    onSaved() { route(true); },
  });
}

/* ---------------------------------------------------------------------
   Maintenance programme
   --------------------------------------------------------------------- */
PAGES.maintenance = async function renderMaintenance(main) {
  const tab = assetsState.maintenanceTab;
  const canEdit = roleIn(['Admin', 'Engineer']);

  main.innerHTML = `
    <div class="page-intro">
      <div><h2>Maintenance programme</h2>
        <p>Recurring tasks, aircraft schedules and airworthiness directives. Mandatory overdue items block aircraft release.</p></div>
      <div class="page-actions">
        ${canEdit ? `<button class="btn btn-primary" id="new-maintenance">${tab === 'schedules' ? '+ New schedule' : tab === 'tasks' ? '+ New task' : '+ New directive'}</button>` : ''}
      </div>
    </div>
    <div class="tabs">
      <button class="tab ${tab === 'schedules' ? 'active' : ''}" data-tab="schedules">Schedules</button>
      <button class="tab ${tab === 'tasks' ? 'active' : ''}" data-tab="tasks">Task library</button>
      <button class="tab ${tab === 'directives' ? 'active' : ''}" data-tab="directives">Directives</button>
    </div>
    <div class="panel"><div class="panel-body flush" id="maintenance-body">
      <div class="page-loading"><span class="spinner"></span> Loading…</div></div></div>`;

  $$('[data-tab]', main).forEach((button) => button.addEventListener('click', () => {
    assetsState.maintenanceTab = button.dataset.tab;
    route(true);
  }));

  const newButton = $('#new-maintenance');
  const body = $('#maintenance-body');

  if (tab === 'schedules') {
    const rows = await api('GET', '/resources/schedules');
    body.innerHTML = `<div class="table-wrap"><table class="data">
      <thead><tr><th>Aircraft</th><th>Task</th><th>Due date</th><th class="num">Due hours</th><th class="num">Due cycles</th><th>Status</th><th>Completed</th><th class="right">Actions</th></tr></thead>
      <tbody>${rows.map((s) => `<tr>
        <td class="strong">${esc(s.registration)}</td>
        <td>${esc(s.task_code)}<span class="sub">${esc(s.task_name)}${s.is_mandatory == 1 ? ' · mandatory' : ''}</span></td>
        <td>${dateFmt(s.due_date)}<span class="sub">${daysUntil(s.due_date) === null ? '' : daysUntil(s.due_date) < 0 ? Math.abs(daysUntil(s.due_date)) + 'd overdue' : 'in ' + daysUntil(s.due_date) + 'd'}</span></td>
        <td class="num">${s.due_hours === null ? '—' : num(s.due_hours, 1)}</td>
        <td class="num">${s.due_cycles === null ? '—' : num(s.due_cycles)}</td>
        <td>${badge(s.due_status)}</td>
        <td class="muted">${s.completed_at ? dtFmt(s.completed_at) : '—'}</td>
        <td><div class="actions">
          ${canEdit && !s.completed_at ? `<button class="btn btn-green btn-xs" data-complete="${s.schedule_id}" data-task="${attr(s.task_code)}">Complete</button>` : ''}
          ${canEdit ? `<button class="btn btn-ghost btn-xs" data-edit-schedule="${s.schedule_id}">Edit</button>` : ''}
        </div></td>
      </tr>`).join('')}</tbody></table>`;

    newButton?.addEventListener('click', () => scheduleForm());
    $$('[data-edit-schedule]', body).forEach((b) => b.addEventListener('click', () => scheduleForm(rows.find((r) => String(r.schedule_id) === b.dataset.editSchedule))));
    $$('[data-complete]', body).forEach((b) => b.addEventListener('click', () => completeSchedule(Number(b.dataset.complete), b.dataset.task)));
  }

  if (tab === 'tasks') {
    const rows = await api('GET', '/resources/tasks');
    body.innerHTML = `<div class="table-wrap"><table class="data">
      <thead><tr><th>Code</th><th>Task</th><th>Component type</th><th>Model</th><th class="num">Interval (h/cy/d)</th><th>Mandatory</th><th class="num">Schedules</th><th class="right">Actions</th></tr></thead>
      <tbody>${rows.map((t) => `<tr>
        <td class="mono strong">${esc(t.task_code)}</td>
        <td>${esc(t.task_name)}<span class="sub">${esc((t.description || '').slice(0, 90))}</span></td>
        <td>${esc(t.component_type || 'Any')}</td>
        <td>${esc(t.model_name || 'Any')}</td>
        <td class="num">${t.interval_hours || '—'} / ${t.interval_cycles || '—'} / ${t.interval_days || '—'}</td>
        <td>${t.is_mandatory == 1 ? badge('Mandatory') : badge('Optional')}</td>
        <td class="num">${t.schedule_count}</td>
        <td class="right">${canEdit ? `<button class="btn btn-ghost btn-xs" data-edit-task="${t.id}">Edit</button>` : ''}</td>
      </tr>`).join('')}</tbody></table>`;
    newButton?.addEventListener('click', () => taskForm());
    $$('[data-edit-task]', body).forEach((b) => b.addEventListener('click', () => taskForm(rows.find((r) => String(r.id) === b.dataset.editTask))));
  }

  if (tab === 'directives') {
    const rows = await api('GET', '/resources/directives');
    body.innerHTML = `<div class="table-wrap"><table class="data">
      <thead><tr><th>Number</th><th>Title</th><th>Type</th><th>Model</th><th>Due date</th><th>Compliance</th><th>Status</th><th class="right">Actions</th></tr></thead>
      <tbody>${rows.map((d) => `<tr>
        <td class="mono strong">${esc(d.directive_number)}</td>
        <td>${esc(d.title)}</td>
        <td>${badge(d.directive_type)}</td>
        <td>${esc(d.model_name)}</td>
        <td>${dateFmt(d.due_date)}</td>
        <td>${d.complied_aircraft} aircraft</td>
        <td>${d.overdue == 1 ? badge('Overdue') : badge('Valid')}</td>
        <td class="right">${canEdit ? `<button class="btn btn-ghost btn-xs" data-edit-directive="${d.id}">Edit</button>` : ''}</td>
      </tr>`).join('')}</tbody></table>`;
    newButton?.addEventListener('click', () => directiveForm());
    $$('[data-edit-directive]', body).forEach((b) => b.addEventListener('click', () => directiveForm(rows.find((r) => String(r.id) === b.dataset.editDirective))));
  }
};

function scheduleForm(row = null) {
  openResourceForm({
    resource: 'schedules',
    id: row ? row.schedule_id : null,
    title: row ? 'Edit schedule' : 'New maintenance schedule',
    subtitle: 'A schedule links an aircraft to a task with due date, hours and/or cycles.',
    fields: [
      { name: 'aircraft_id', label: 'Aircraft', type: 'select', required: true, empty: 'Select aircraft', options: LOOKUPS.aircraft(), value: row?.aircraft_id },
      { name: 'task_id', label: 'Task', type: 'select', required: true, empty: 'Select task', options: LOOKUPS.tasks(), value: row?.task_id },
      { name: 'due_date', label: 'Due date', type: 'date', required: true, value: row?.due_date },
      { name: 'due_hours', label: 'Due hours', type: 'number', step: '0.1', value: row?.due_hours },
      { name: 'due_cycles', label: 'Due cycles', type: 'number', value: row?.due_cycles },
    ],
    onSaved() { refreshLookups().then(() => route(true)); },
  });
}

function taskForm(row = null) {
  openResourceForm({
    resource: 'tasks',
    id: row ? row.id : null,
    title: row ? 'Edit task ' + row.task_code : 'New maintenance task',
    subtitle: 'Intervals may be hours, cycles or calendar days. Mandatory overdue tasks block release.',
    fields: [
      { name: 'task_code', label: 'Task code', required: true, value: row?.task_code },
      { name: 'task_name', label: 'Task name', required: true, value: row?.task_name },
      { name: 'component_type_id', label: 'Component type', type: 'select', empty: 'Any type', options: LOOKUPS.component_types(), value: row?.component_type_id },
      { name: 'aircraft_model_id', label: 'Aircraft model', type: 'select', empty: 'Any model', options: LOOKUPS.models(), value: row?.aircraft_model_id },
      { name: 'interval_hours', label: 'Interval hours', type: 'number', value: row?.interval_hours },
      { name: 'interval_cycles', label: 'Interval cycles', type: 'number', value: row?.interval_cycles },
      { name: 'interval_days', label: 'Interval days', type: 'number', value: row?.interval_days },
      { name: 'required_skill', label: 'Required skill', value: row?.required_skill },
      { name: 'is_mandatory', label: 'Mandatory task', type: 'checkbox', value: row ? row.is_mandatory == 1 : true, full: true },
      { name: 'description', label: 'Description', type: 'textarea', full: true, value: row?.description },
    ],
    onSaved() { refreshLookups().then(() => route(true)); },
  });
}

function directiveForm(row = null) {
  openResourceForm({
    resource: 'directives',
    id: row ? row.id : null,
    title: row ? 'Edit directive ' + row.directive_number : 'New directive / bulletin',
    subtitle: 'Overdue directives without a compliance record block the affected aircraft.',
    fields: [
      { name: 'directive_type', label: 'Type', type: 'select', required: true, options: [{ id: 'AD', label: 'Airworthiness Directive (AD)' }, { id: 'SB', label: 'Service Bulletin (SB)' }], value: row?.directive_type },
      { name: 'directive_number', label: 'Directive number', required: true, value: row?.directive_number },
      { name: 'aircraft_model_id', label: 'Aircraft model', type: 'select', required: true, empty: 'Select model', options: LOOKUPS.models(), value: row?.aircraft_model_id },
      { name: 'issue_date', label: 'Issue date', type: 'date', required: true, value: row?.issue_date },
      { name: 'due_date', label: 'Compliance due', type: 'date', required: true, value: row?.due_date },
      { name: 'title', label: 'Title', required: true, full: true, value: row?.title },
      { name: 'description', label: 'Description', type: 'textarea', full: true, value: row?.description },
    ],
    onSaved() { refreshLookups().then(() => route(true)); },
  });
}

async function completeSchedule(id, taskCode) {
  const yes = await confirmDialog('Complete scheduled task', `Mark ${taskCode || 'this task'} as completed now? This updates the schedule and clears the due condition.`, 'Mark complete');
  if (!yes) return;
  try {
    const now = new Date();
    const stamp = now.toISOString().slice(0, 19).replace('T', ' ');
    await api('PUT', '/resources/schedules/' + id, { completed_at: stamp });
    toast('Scheduled task completed', 'success');
    route(true);
  } catch (error) {
    toast(error.message, 'error', 7000);
  }
}

/* ---------------------------------------------------------------------
   People & suppliers
   --------------------------------------------------------------------- */
PAGES.people = async function renderPeople(main) {
  const tab = assetsState.peopleTab;
  const canEdit = roleIn(['Admin', 'Engineer']);
  const isAdmin = state.user.role === 'Admin';
  const allowNew = tab === 'users' ? isAdmin : canEdit;

  main.innerHTML = `
    <div class="page-intro">
      <div><h2>People &amp; suppliers</h2>
        <p>Licensed technicians, application users and approved suppliers. Skills and licence validity are enforced when a work order is assigned.</p></div>
      <div class="page-actions">
        ${allowNew ? `<button class="btn btn-primary" id="new-person">${tab === 'users' ? '+ New user' : tab === 'suppliers' ? '+ New supplier' : '+ New technician'}</button>` : ''}
      </div>
    </div>
    <div class="tabs">
      <button class="tab ${tab === 'technicians' ? 'active' : ''}" data-tab="technicians">Technicians</button>
      ${isAdmin ? `<button class="tab ${tab === 'users' ? 'active' : ''}" data-tab="users">Users</button>` : ''}
      <button class="tab ${tab === 'suppliers' ? 'active' : ''}" data-tab="suppliers">Suppliers</button>
    </div>
    <div class="panel"><div class="panel-body flush" id="people-body">
      <div class="page-loading"><span class="spinner"></span> Loading…</div></div></div>`;

  $$('[data-tab]', main).forEach((button) => button.addEventListener('click', () => {
    assetsState.peopleTab = button.dataset.tab;
    route(true);
  }));

  const body = $('#people-body');
  const newButton = $('#new-person');

  if (tab === 'technicians') {
    const rows = await api('GET', '/resources/technicians');
    body.innerHTML = `<div class="table-wrap"><table class="data">
      <thead><tr><th>Technician</th><th>Employee</th><th>Licence</th><th>Skills</th><th>Inspector</th><th class="num">Open jobs</th><th class="num">Rate</th><th class="right">Actions</th></tr></thead>
      <tbody>${rows.map((t) => `<tr>
        <td><span class="strong">${esc(t.full_name)}</span><span class="sub">${esc(t.email || '')}</span></td>
        <td class="mono">${esc(t.employee_no)}</td>
        <td>${esc(t.license_no)}<span class="sub">${dateFmt(t.license_expiry)}</span></td>
        <td>${(t.skills || '').split(',').filter(Boolean).map((s) => `<span class="chip">${esc(s.trim())}</span>`).join(' ') || '<span class="muted">—</span>'}</td>
        <td>${t.is_inspector == 1 ? badge('Inspector') : '<span class="muted">—</span>'}</td>
        <td class="num">${t.open_assignments}</td>
        <td class="num">${money(t.hourly_rate)}</td>
        <td class="right">${canEdit ? `<button class="btn btn-ghost btn-xs" data-edit-tech="${t.id}">Edit</button>` : ''}</td>
      </tr>`).join('')}</tbody></table>`;
    newButton?.addEventListener('click', () => technicianForm());
    $$('[data-edit-tech]', body).forEach((b) => b.addEventListener('click', () => technicianForm(rows.find((r) => String(r.id) === b.dataset.editTech))));
  }

  if (tab === 'users') {
    if (!isAdmin) {
      body.innerHTML = emptyState('Administrator only', 'Only an Admin can read or edit application users.');
      return;
    }
    const rows = await api('GET', '/resources/users');
    body.innerHTML = `<div class="table-wrap"><table class="data">
      <thead><tr><th>User</th><th>Role</th><th>Linked technician</th><th>Status</th><th>Created</th><th class="right">Actions</th></tr></thead>
      <tbody>${rows.map((u) => `<tr>
        <td><span class="strong">${esc(u.full_name)}</span><span class="sub mono">${esc(u.username)}</span></td>
        <td>${badge(u.role)}</td>
        <td>${esc(u.technician_name || '—')}</td>
        <td>${u.is_active == 1 ? badge('Active') : badge('Inactive')}</td>
        <td class="muted">${dateFmt(u.created_at)}</td>
        <td class="right"><button class="btn btn-ghost btn-xs" data-edit-user="${u.id}">Edit</button></td>
      </tr>`).join('')}</tbody></table>`;
    newButton?.addEventListener('click', () => userForm());
    $$('[data-edit-user]', body).forEach((b) => b.addEventListener('click', () => userForm(rows.find((r) => String(r.id) === b.dataset.editUser))));
  }

  if (tab === 'suppliers') {
    const rows = await api('GET', '/resources/suppliers');
    body.innerHTML = `<div class="table-wrap"><table class="data">
      <thead><tr><th>Supplier</th><th>Country</th><th>Contact</th><th class="num">Lead time</th><th class="num">Parts</th><th class="right">Actions</th></tr></thead>
      <tbody>${rows.map((s) => `<tr>
        <td class="strong">${esc(s.supplier_name)}</td>
        <td>${esc(s.country || '—')}</td>
        <td>${esc(s.contact_name || '—')}<span class="sub">${esc(s.email || s.phone || '')}</span></td>
        <td class="num">${s.lead_time_days} d</td>
        <td class="num">${s.part_count}</td>
        <td class="right">${canEdit || roleIn(['Store Manager']) ? `<button class="btn btn-ghost btn-xs" data-edit-supplier="${s.id}">Edit</button>` : ''}</td>
      </tr>`).join('')}</tbody></table>`;
    newButton?.addEventListener('click', () => supplierForm());
    $$('[data-edit-supplier]', body).forEach((b) => b.addEventListener('click', () => supplierForm(rows.find((r) => String(r.id) === b.dataset.editSupplier))));
  }
};

function technicianForm(row = null) {
  openResourceForm({
    resource: 'technicians',
    id: row ? row.id : null,
    title: row ? 'Edit technician ' + row.full_name : 'New technician',
    subtitle: 'Licence expiry and inspector status are checked when assigning or signing work orders.',
    fields: [
      { name: 'employee_no', label: 'Employee number', required: true, value: row?.employee_no },
      { name: 'full_name', label: 'Full name', required: true, value: row?.full_name },
      { name: 'license_no', label: 'Licence number', required: true, value: row?.license_no },
      { name: 'license_expiry', label: 'Licence expiry', type: 'date', required: true, value: row?.license_expiry },
      { name: 'hourly_rate', label: 'Hourly rate', type: 'number', step: '0.01', min: 0, value: row?.hourly_rate ?? 55 },
      { name: 'phone', label: 'Phone', value: row?.phone },
      { name: 'email', label: 'Email', type: 'email', value: row?.email },
      { name: 'skills', label: 'Skills (comma separated)', full: true, value: row?.skills },
      { name: 'is_inspector', label: 'Authorised inspector', type: 'checkbox', value: row ? row.is_inspector == 1 : false },
      { name: 'is_active', label: 'Active', type: 'checkbox', value: row ? row.is_active == 1 : true },
    ],
    onSaved() { refreshLookups().then(() => route(true)); },
  });
}

function userForm(row = null) {
  openResourceForm({
    resource: 'users',
    id: row ? row.id : null,
    title: row ? 'Edit user ' + row.username : 'New user account',
    subtitle: 'Passwords are hashed with bcrypt in the API. Roles control the visible navigation and API permissions.',
    fields: [
      { name: 'username', label: 'Username', required: true, value: row?.username },
      { name: 'full_name', label: 'Full name', required: true, value: row?.full_name },
      { name: 'role', label: 'Role', type: 'select', required: true, options: LOOKUPS.statuses('roles'), value: row?.role },
      { name: 'technician_id', label: 'Linked technician', type: 'select', empty: 'No technician link', options: LOOKUPS.technicians(), value: row?.technician_id },
      { name: 'password', label: row ? 'New password (leave blank to keep)' : 'Password', type: 'password', required: !row, full: true },
      { name: 'is_active', label: 'Active account', type: 'checkbox', value: row ? row.is_active == 1 : true },
    ],
    onSaved() { refreshLookups().then(() => route(true)); },
  });
}

function supplierForm(row = null) {
  openResourceForm({
    resource: 'suppliers',
    id: row ? row.id : null,
    title: row ? 'Edit supplier ' + row.supplier_name : 'New supplier',
    fields: [
      { name: 'supplier_name', label: 'Supplier name', required: true, value: row?.supplier_name },
      { name: 'country', label: 'Country', value: row?.country },
      { name: 'contact_name', label: 'Contact name', value: row?.contact_name },
      { name: 'email', label: 'Email', type: 'email', value: row?.email },
      { name: 'phone', label: 'Phone', value: row?.phone },
      { name: 'lead_time_days', label: 'Lead time (days)', type: 'number', min: 0, value: row?.lead_time_days ?? 14 },
    ],
    onSaved() { refreshLookups().then(() => route(true)); },
  });
}
