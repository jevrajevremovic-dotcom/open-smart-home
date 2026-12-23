// Tickets, approvals of remote actions and the clients' accounts, on the
// staff side.
import { h, icon, api } from './dom.js';
import { t, fmtDateTime, fmtDate } from './i18n.js';
import { toast, errorText, field, input, formDialog, confirmDialog, check } from './ui.js';
import { ticketTitle } from './homes.js';
import { me, shell } from './app.js';

const stateIcon = { open: 'attention', working: 'build', done: 'ok' };
const stateClass = { open: 'attention', working: 'unknown', done: 'ok' };

export function ticketPill(x) {
  return h('span', { class: `status ${stateClass[x.state]}` }, icon(stateIcon[x.state]), t(`ticketState_${x.state}`));
}

/// The promised times: what is due next, or what was missed.
function dueLine(x) {
  if (x.state === 'done') {
    return x.respondLate || x.resolveLate ? h('span', { class: 'late' }, t('ticketWasLate')) : null;
  }
  const parts = [];
  if (x.respondBy && !x.respondedAt) {
    parts.push([x.respondLate, t(x.respondLate ? 'respondLate' : 'respondBy', { time: fmtDateTime(x.respondBy) })]);
  }
  if (x.resolveBy) parts.push([x.resolveLate, t(x.resolveLate ? 'resolveLate' : 'resolveBy', { time: fmtDateTime(x.resolveBy) })]);
  return parts.length
    ? h('div', { class: 'small' }, parts.map(([late, text]) => h('div', { class: late ? 'late' : 'muted' }, text)))
    : null;
}

function ticketRow(x, { home = true } = {}) {
  return h('li', {},
    h('div', { class: 'what' },
      h('a', { href: `#/prijava/${x.id}` }, `#${x.number} ${ticketTitle(x)}`),
      h('div', { class: 'muted small' }, [
        home ? x.homeName : null,
        x.urgent ? t('ticketUrgent') : null,
        x.source === 'client' ? t('ticketFromClient') : null,
        x.assigneeName ?? (x.state === 'done' ? null : t('ticketNobody')),
        x.state === 'done' ? t('ticketDoneAt', { time: fmtDateTime(x.doneAt) }) : t('ticketOpened', { time: fmtDateTime(x.createdAt) }),
      ].filter(Boolean).join(' · ')),
      dueLine(x)),
    ticketPill(x));
}

export async function ticketsView() {
  shell('tickets', h('p', { class: 'muted' }, t('loading')));
  let data;
  try { data = await api('GET', 'tickets'); } catch (e) {
    return shell('tickets', h('p', { class: 'error' }, errorText(e)));
  }
  const late = (x) => x.respondLate || x.resolveLate;
  // Late first, then urgent, then the oldest.
  const open = data.open.sort((a, b) => late(b) - late(a) || b.urgent - a.urgent
    || a.createdAt.localeCompare(b.createdAt));
  shell('tickets',
    h('div', { class: 'page-head' }, h('div', {},
      h('h1', {}, t('navTickets')),
      h('p', { class: 'muted lead' }, t('ticketsLead')))),
    h('section', { class: 'card' },
      h('h2', {}, t('ticketsOpen', { n: open.length })),
      open.length ? h('ul', { class: 'log' }, open.map((x) => ticketRow(x))) : h('p', { class: 'muted' }, t('ticketsNone'))),
    data.done.length ? h('section', { class: 'card' },
      h('h2', {}, t('ticketsDone')),
      h('ul', { class: 'log' }, data.done.map((x) => ticketRow(x)))) : null);
}

export async function ticketView(id) {
  shell('tickets', h('p', { class: 'muted' }, t('loading')));
  try { renderTicket(await api('GET', `tickets/${id}`)); } catch (e) {
    shell('tickets', h('p', { class: 'error' }, errorText(e)));
  }
}

function renderTicket(x) {
  const patch = async (body) => {
    try { renderTicket(await api('PATCH', `tickets/${x.id}`, body)); toast(t('saved')); } catch (e) { toast(errorText(e)); }
  };
  const open = x.state !== 'done';
  const who = h('select', {}, h('option', { value: '' }, t('ticketNobody')),
    x.people.map((p) => h('option', { value: p.id, selected: p.id === x.assignee }, p.name)));
  who.addEventListener('change', () => patch({ assignee: who.value || null }));

  const noteDialog = () => formDialog(t('noteAdd'), [
    field(t('noteText'), h('textarea', { name: 'text', required: true, maxlength: 2000 })),
    x.public ? check('public', t('notePublic'), x.source === 'client') : h('p', { class: 'muted small' }, t('ticketInternal')),
  ], {
    onSubmit: async (v) => { renderTicket(await api('POST', `tickets/${x.id}/notes`, v)); toast(t('saved')); },
  });
  const doneDialog = () => formDialog(t('ticketClose'), [
    field(t('logText'), h('textarea', { name: 'text', required: true, maxlength: 1000 }), x.public ? t('ticketCloseHint') : null),
    check('log', t('ticketCloseLog'), true),
    h('div', { class: 'two' },
      field(t('logKind'), h('select', { name: 'kind' },
        ['repair', 'visit', 'remote', 'other'].map((k) => h('option', { value: k }, t(`kind_${k}`))))),
      field(t('logMinutes'), input('minutes', { type: 'number', min: 0, step: 5 }))),
    field(t('logCharge'), input('charge', { type: 'number', min: 0, step: 1 })),
  ], {
    submit: t('ticketClose'),
    onSubmit: async (v) => { renderTicket(await api('POST', `tickets/${x.id}/done`, v)); toast(t('ticketClosed')); },
  });

  shell('tickets',
    h('div', { class: 'page-head' },
      h('div', { class: 'stack' },
        h('a', { href: '#/prijave', class: 'btn text' }, icon('back'), t('ticketsAll')),
        h('h1', {}, `#${x.number} ${ticketTitle(x)}`),
        h('div', { class: 'row' }, ticketPill(x),
          x.urgent ? h('span', { class: 'status down' }, icon('down'), t('ticketUrgent')) : null,
          h('a', { href: `#/kuca/${x.homeId}` }, x.homeName))),
      h('span', { class: 'spacer' }),
      open && x.assignee !== me.id
        ? h('button', { class: 'btn', type: 'button', onclick: () => patch({ assignee: me.id }) }, t('ack')) : null,
      open
        ? h('button', { class: 'btn primary', type: 'button', onclick: doneDialog }, t('ticketClose'))
        : h('button', { class: 'btn', type: 'button', onclick: () => patch({ state: 'working' }) }, t('ticketReopen'))),
    h('div', { class: 'columns' },
      h('section', { class: 'card' },
        h('div', { class: 'card-head' },
          h('h2', {}, t('ticketTalk')), h('span', { class: 'spacer' }),
          h('button', { class: 'btn text', type: 'button', onclick: noteDialog }, icon('add'), t('noteAdd'))),
        x.text ? h('p', { class: 'said' }, x.text) : null,
        x.source === 'auto' ? h('p', {}, x.backAt
          ? t('ticketAutoBack', { time: fmtDateTime(x.backAt) }) : t('ticketAutoText')) : null,
        x.notes.length ? h('ul', { class: 'log' }, x.notes.map((n) => h('li', {}, h('div', { class: 'what' },
          h('p', { class: 'said' }, n.text),
          h('div', { class: 'muted small' }, [
            n.byName, fmtDateTime(n.at),
            n.fromClient ? t('ticketFromClient') : n.public ? t('noteSeen') : t('noteInternal'),
          ].join(' · ')))))) : h('p', { class: 'muted small' }, t('notesNone'))),
      h('section', { class: 'card stack' },
        h('h2', {}, t('ticketAbout')),
        field(t('ticketAssignee'), who),
        dueLine(x),
        h('p', { class: 'muted small' }, `${t('ticketOpened', { time: fmtDateTime(x.createdAt) })} · ${x.createdByName === 'system' ? t('system') : x.createdByName}`),
        x.client ? h('p', {}, x.client) : null,
        x.contact ? h('p', { class: 'muted' }, x.contact) : null,
        x.public ? null : h('p', { class: 'muted small' }, t('ticketInternal')))));
}

/// The home's own tickets, on its page.
export function ticketsCard(home) {
  const add = () => formDialog(t('ticketAdd'), [
    field(t('ticketTitle'), input('title', { required: true, maxlength: 120 })),
    field(t('ticketText'), h('textarea', { name: 'text', maxlength: 2000 })),
    check('urgent', t('ticketUrgent'), false),
    check('public', t('ticketPublic'), home.hasClient),
  ], {
    onSubmit: async (v) => { location.hash = `#/prijava/${(await api('POST', `homes/${home.id}/tickets`, v)).id}`; },
  });
  return h('section', { class: 'card' },
    h('div', { class: 'card-head' },
      h('h2', {}, t('navTickets')), h('span', { class: 'spacer' }),
      h('button', { class: 'btn text', type: 'button', onclick: add }, icon('add'), t('ticketAdd'))),
    home.ticketList.length
      ? h('ul', { class: 'log' }, home.ticketList.map((x) => ticketRow(x, { home: false })))
      : h('p', { class: 'muted' }, t('ticketsNone')));
}

// ---------------------------------------------------------------- approvals

/// How the client's approval of [action] stands: `{state, line}`, where the
/// state is `ask`, `pending` or `approved`; `null` when none is needed.
export function approvalNote(home, action) {
  if (!home.contract.approvals) return null;
  const mine = home.approvals.filter((a) => a.action === action);
  const live = mine.find((a) => a.state === 'approved') ?? mine.find((a) => a.state === 'pending');
  if (live) {
    return {
      state: live.state,
      line: live.state === 'approved'
        ? t('approvalYes', { name: live.decidedByName ?? '', time: fmtDateTime(live.decidedAt) })
        : t('approvalWaits', { time: fmtDateTime(live.at) }),
    };
  }
  const last = mine[0];
  return { state: 'ask', line: last?.state === 'refused' ? t('approvalNo', { time: fmtDateTime(last.decidedAt) }) : null };
}

// ---------------------------------------------------------------- clients

/// The one-time link, shown once: only its hash is kept.
function inviteDialog(r, after) {
  const link = `${r.link ?? `${location.origin}/klijent`}#poziv=${r.invite}`;
  const box = input('link', { readonly: true, value: link, onfocus: (ev) => ev.target.select() });
  const dlg = formDialog(t('inviteTitle'), [
    h('p', {}, t('inviteBody', { name: r.client.name })),
    field(t('inviteLink'), box),
  ], {
    submit: t('copy'),
    cancel: t('close'),
    onSubmit: async () => {
      try { await navigator.clipboard.writeText(link); toast(t('copied')); } catch { box.select(); toast(t('inviteCopyByHand')); return false; }
    },
  });
  dlg.addEventListener('close', after);
}

function clientDetail(c) {
  return [
    c.email,
    c.disabled ? t('disabled') : c.active
      ? (c.lastLogin ? t('clientLast', { time: fmtDate(c.lastLogin) }) : null)
      : c.invited ? t('clientInvited') : t('clientInviteOver'),
  ].filter(Boolean).join(' · ');
}

/// Who may sign in to the client pages of this home (administrators).
export function clientsCard(home, reload) {
  const again = async () => reload(await api('GET', `homes/${home.id}`));
  const invite = async (c) => {
    try { inviteDialog(await api('POST', `clients/${c.id}/invite`), again); } catch (e) { toast(errorText(e)); }
  };
  const add = async () => {
    let all;
    try { all = (await api('GET', 'clients')).clients; } catch (e) { return toast(errorText(e)); }
    const others = all.filter((c) => !c.homeIds.includes(home.id));
    formDialog(t('clientAdd'), [
      h('p', { class: 'muted' }, t('clientAddHint')),
      others.length ? field(t('clientExisting'), h('select', { name: 'existing' },
        h('option', { value: '' }, t('clientNew')),
        others.map((c) => h('option', { value: c.id }, `${c.name} (${c.email})`))), t('clientExistingHint')) : null,
      field(t('name'), input('name', { maxlength: 80, value: home.contract.client, autocomplete: 'off' })),
      field(t('email'), input('email', { type: 'email', maxlength: 120, autocomplete: 'off' })),
    ], {
      onSubmit: async (v) => {
        const old = others.find((c) => c.id === v.existing);
        if (old) {
          await api('PATCH', `clients/${old.id}`, { homeIds: [...old.homeIds, home.id] });
          toast(t('saved'));
          return again();
        }
        inviteDialog(await api('POST', 'clients', { name: v.name, email: v.email, homeIds: [home.id] }), again);
      },
    });
  };
  const row = (c) => h('li', {}, h('div', { class: 'what' },
    h('div', {}, c.name),
    h('div', { class: 'muted small' }, clientDetail(c)),
    h('div', { class: 'row' },
      c.disabled ? null : h('button', { class: 'btn text', type: 'button', onclick: () => invite(c) }, t('clientNewLink')),
      h('button', {
        class: `btn text${c.disabled ? '' : ' danger'}`, type: 'button',
        onclick: async () => {
          try { await api('PATCH', `clients/${c.id}`, { disabled: !c.disabled }); again(); } catch (e) { toast(errorText(e)); }
        },
      }, c.disabled ? t('enable') : t('disable')),
      h('button', {
        class: 'btn text danger', type: 'button',
        onclick: () => confirmDialog(t('clientRemove'), t('clientRemoveBody', { name: c.name }), {
          submit: t('clientRemove'), danger: true,
          onConfirm: async () => { await api('DELETE', `clients/${c.id}`); again(); },
        }),
      }, t('clientRemove')))));
  return h('section', { class: 'card' },
    h('div', { class: 'card-head' },
      h('h2', {}, t('clientsTitle')), h('span', { class: 'spacer' }),
      h('button', { class: 'btn text', type: 'button', onclick: add }, icon('add'), t('clientAdd'))),
    home.clients.length ? h('ul', { class: 'log' }, home.clients.map(row)) : h('p', { class: 'muted' }, t('clientsNone')));
}
