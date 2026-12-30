// The agreed maintenance of one home: its time, the client's yes and how
// the last runs went. For the staff side and the clients' pages.
import { h, icon, api } from './dom.js';
import { t, locale, fmtDateTime } from './i18n.js';
import { toast, errorText, field, formDialog, confirmDialog, check } from './ui.js';

const hourText = (n) => `${String(n).padStart(2, '0')}:00`;
// 4 January 2027 is a Monday.
const dayName = (n) => new Date(2027, 0, 3 + n).toLocaleDateString(locale(), { weekday: 'long' });

function whenText(p) {
  return t(`planWhen_${p.every}`, { day: dayName(p.weekday), hour: hourText(p.hour) });
}

const whatText = (p) => t(p.updates ? 'planWhat_updates' : 'planWhat_backup');

function runLine(r, { client = false } = {}) {
  const busy = !r.endedAt;
  const [level, name] = busy ? ['unknown', 'build'] : r.step === 'done' ? ['ok', 'ok'] : ['attention', 'attention'];
  const label = client && r.step === 'failed' ? t('planClientFailed') : t(`planStep_${r.step}`, { name: r.current ?? '' });
  const said = [
    r.backupAt ? t('planBackupMade') : null,
    r.installed.length ? t('planInstalled', { list: r.installed.join(', ') }) : null,
    r.left ? t('planLeft', { n: r.left }) : null,
    r.reason ? t(`planWhy_${r.reason}`, { list: r.broken.join(', ') }) : null,
  ].filter(Boolean).join(' ');
  return h('li', {},
    h('div', { class: 'what' },
      h('div', {}, fmtDateTime(r.at)),
      said ? h('div', { class: 'muted small' }, said) : null,
      r.ticketId ? h('a', { class: 'small', href: `#/prijava/${r.ticketId}` }, t('planTicket')) : null),
    h('span', { class: `status ${level}` }, icon(name), label));
}

const runList = (runs, options) => (runs.length ? h('ul', { class: 'log' }, runs.map((r) => runLine(r, options))) : null);

function planDialog(home, reload) {
  const p = home.maintenance?.plan ?? { every: 'week', weekday: 2, hour: 3, updates: true };
  const pick = (name, options, chosen) => h('select', { name }, options.map(([value, label]) =>
    h('option', { value, selected: value === chosen }, label)));
  const every = pick('every', ['day', 'week', 'month'].map((e) => [e, t(`planEvery_${e}`)]), p.every);
  const day = field(t('planDay'), pick('weekday', [1, 2, 3, 4, 5, 6, 7].map((n) => [n, dayName(n)]), p.weekday), t('planDayHint'));
  const sync = () => { day.hidden = every.value === 'day'; };
  every.addEventListener('change', sync);
  sync();
  formDialog(t('planTitle'), [
    field(t('planEvery'), every),
    day,
    field(t('planHour'), pick('hour', Array.from({ length: 24 }, (_, n) => [n, hourText(n)]), p.hour), t('planHourHint')),
    check('updates', t('planUpdates'), p.updates),
    h('p', { class: 'muted small' }, t('planUpdatesHint')),
    home.contract.approvals ? h('p', { class: 'small' }, t('planAsksClient')) : null,
  ], {
    submit: home.contract.approvals ? t('approvalAsk') : t('save'),
    onSubmit: async (v) => {
      reload(await api('PUT', `homes/${home.id}/maintenance`, { ...v, weekday: Number(v.weekday), hour: Number(v.hour) }));
      toast(t('saved'));
    },
  });
}

/// On the home's service page.
export function maintenanceCard(home, reload) {
  const p = home.maintenance?.plan;
  const runs = home.maintenance?.runs ?? [];
  const blocked = home.contract.approvals && !home.hasClient;
  const state = !p ? null
    : p.state === 'pending' ? t(blocked ? 'approvalNoClient' : 'planPending', { time: fmtDateTime(p.setAt) })
      : p.state === 'refused' ? t('planRefused', { name: p.decidedByName ?? '', time: fmtDateTime(p.decidedAt) })
        : t('planNext', { time: fmtDateTime(p.next) });
  return h('section', { class: 'card' },
    h('div', { class: 'card-head' },
      h('h2', {}, t('planTitle')),
      h('span', { class: 'spacer' }),
      p ? h('button', {
        class: 'btn text', type: 'button',
        onclick: () => confirmDialog(t('planOff'), t('planOffBody'), {
          submit: t('planOff'), danger: true,
          onConfirm: async () => reload(await api('DELETE', `homes/${home.id}/maintenance`)),
        }),
      }, t('planOff')) : null,
      blocked && !p ? null : h('button', { class: 'btn text', type: 'button', onclick: () => planDialog(home, reload) }, t(p ? 'edit' : 'planSet'))),
    p ? h('div', { class: 'stack' },
      h('h3', {}, whenText(p)),
      h('p', {}, whatText(p)),
      h('p', { class: p.state === 'refused' ? 'error' : 'muted small' }, state))
      : h('p', { class: 'muted' }, t(blocked ? 'approvalNoClient' : 'planNone')),
    runList(runs));
}

function answer(home, render, approve) {
  return async () => {
    render(await api('POST', `client/homes/${home.id}/maintenance`, { approve, setAt: home.maintenance.plan.setAt }));
    toast(t('saved'));
  };
}

/// What the client is asked, above everything else on their page.
export function planAsks(home, render) {
  const p = home.maintenance?.plan;
  if (p?.state !== 'pending') return null;
  return h('section', { class: 'card stack asks' },
    h('h2', {}, t('clientAsks')),
    h('p', {}, t('planClientAsk')),
    h('h3', {}, whenText(p)),
    h('p', {}, whatText(p)),
    h('p', { class: 'muted small' }, t('planClientHint')),
    h('div', { class: 'actions' },
      h('button', {
        class: 'btn', type: 'button',
        onclick: () => confirmDialog(t('clientRefuse'), t('planClientRefuseBody'), { submit: t('clientRefuse'), onConfirm: answer(home, render, false) }),
      }, t('clientRefuse')),
      h('button', {
        class: 'btn primary', type: 'button',
        onclick: async (ev) => {
          const button = ev.currentTarget;
          button.disabled = true;
          try { await answer(home, render, true)(); } catch (e) { toast(errorText(e)); button.disabled = false; }
        },
      }, t('clientApprove'))));
}

/// The plan and its runs, for the client.
export function clientMaintenance(home, render) {
  const m = home.maintenance;
  if (!m || (m.plan?.state === 'pending' && !m.runs.length)) return null;
  const p = m.plan;
  const mine = home.contract.approvals;
  return h('section', { class: 'card' },
    h('h2', {}, t('planTitle')),
    p && p.state !== 'pending' ? h('div', { class: 'stack' },
      h('h3', {}, whenText(p)),
      h('p', {}, whatText(p)),
      h('p', { class: 'muted small' }, p.state === 'on' ? t('planNext', { time: fmtDateTime(p.next) }) : t('planClientRefused')),
      mine ? h('div', { class: 'row' }, p.state === 'on'
        ? h('button', {
          class: 'btn text', type: 'button',
          onclick: () => confirmDialog(t('planWithdraw'), t('planClientRefuseBody'), { submit: t('planWithdraw'), onConfirm: answer(home, render, false) }),
        }, t('planWithdraw'))
        : h('button', {
          class: 'btn text', type: 'button',
          onclick: () => confirmDialog(t('clientApprove'), `${whenText(p)}. ${whatText(p)}`, { submit: t('clientApprove'), onConfirm: answer(home, render, true) }),
        }, t('clientApprove'))) : null) : null,
    runList(m.runs, { client: true }));
}
