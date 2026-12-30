// The clients' pages: how their home is, reports, the agreement, faults and
// the remote actions they are asked about.
import { h, clear, icon, api } from './dom.js';
import { t, lang, setLang, fmtDateTime, fmtDate, fmtMoney } from './i18n.js';
import { toast, errorText, field, input, formValues, formDialog, confirmDialog, check, onSignedOut } from './ui.js';
import { reasonLines, knownLabels, reportCard, availabilityCard, ticketTitle } from './homes.js';
import { planAsks, clientMaintenance } from './maintenance.js';

const root = document.getElementById('app');
let me = null;
let hubName = '';
let chosen = null;
let timer = null;
// The invitation's secret is in the part of the address that is never sent.
const inviteInHash = () => (location.hash.match(/^#poziv=([\w-]+)$/) || [])[1];
let invite = inviteInHash();
window.addEventListener('hashchange', () => {
  if (inviteInHash()) { invite = inviteInHash(); boot(); }
});

onSignedOut(boot);

async function boot() {
  clearInterval(timer);
  try {
    const r = await api('GET', 'client/me');
    hubName = r.hub;
    me = r.client;
    document.title = hubName;
    if (invite) return inviteView();
    if (!me) return loginView();
    load();
  } catch (e) {
    clear(root, h('main', { class: 'narrow' }, h('p', { class: 'error' }, errorText(e))));
  }
}

const switchLang = (again) => h('button', {
  type: 'button', class: 'btn text',
  onclick: () => { setLang(lang === 'sr' ? 'en' : 'sr'); again(); },
}, t('language'));

function signForm(title, hint, fields, submit, onSubmit, again) {
  const error = h('p', { class: 'error', role: 'alert' });
  const form = h('form', { class: 'stack card' },
    h('h1', {}, title), h('p', { class: 'muted' }, hint), fields, error,
    h('div', { class: 'actions' }, switchLang(again), h('button', { class: 'btn primary', type: 'submit' }, submit)));
  form.addEventListener('submit', async (ev) => {
    ev.preventDefault();
    error.textContent = '';
    try { await onSubmit(formValues(form)); } catch (e) { error.textContent = errorText(e); }
  });
  clear(root, h('main', { class: 'narrow' }, form));
}

function inviteView() {
  signForm(t('clientWelcome', { hub: hubName }), t('clientWelcomeHint'),
    [field(t('newPassword'), input('password', { type: 'password', required: true, minlength: 10, autocomplete: 'new-password', autofocus: true }))],
    t('clientStart'), async (v) => {
      await api('POST', 'client/invite', { invite, password: v.password });
      invite = null;
      history.replaceState(null, '', location.pathname);
      boot();
    }, inviteView);
}

function loginView() {
  signForm(hubName, t('clientLoginHint'), [
    field(t('email'), input('email', { type: 'email', required: true, autocomplete: 'username', autofocus: true })),
    field(t('password'), input('password', { type: 'password', required: true, autocomplete: 'current-password' })),
  ], t('signIn'), async (v) => { await api('POST', 'client/login', v); boot(); }, loginView);
}

async function load() {
  clearInterval(timer);
  try { render(await api('GET', 'client/homes')); } catch (e) {
    clear(root, h('main', { class: 'narrow' }, h('p', { class: 'error' }, errorText(e))));
  }
}

function passwordDialog() {
  formDialog(t('changePassword'), [
    field(t('oldPassword'), input('old', { type: 'password', required: true, autocomplete: 'current-password' })),
    field(t('newPassword'), input('new', { type: 'password', required: true, minlength: 10, autocomplete: 'new-password' })),
  ], { onSubmit: async (v) => { await api('POST', 'client/password', v); toast(t('passwordChanged')); } });
}

function render(data) {
  const homes = data.homes;
  const home = homes.find((x) => x.id === chosen) ?? homes[0];
  chosen = home?.id;
  clear(root,
    h('header', { class: 'topbar' },
      h('span', { class: 'brand' }, hubName),
      homes.length > 1 ? h('nav', { class: 'nav', 'aria-label': t('navHomes') }, homes.map((x) => h('a', {
        href: '#', 'aria-current': x === home ? 'page' : null,
        onclick: (ev) => { ev.preventDefault(); chosen = x.id; render(data); },
      }, x.name))) : null,
      h('span', { class: 'spacer' }),
      h('details', { class: 'account' },
        h('summary', { class: 'btn text' }, icon('person'), me.name),
        h('div', { class: 'menu' },
          h('p', { class: 'muted small' }, me.email),
          switchLang(() => render(data)),
          h('button', { class: 'btn text', type: 'button', onclick: passwordDialog }, t('changePassword')),
          h('button', {
            class: 'btn text', type: 'button',
            onclick: async () => { await api('POST', 'client/logout').catch(() => {}); boot(); },
          }, t('signOut'))))),
    h('main', {}, home ? homePage(home, data) : h('div', { class: 'card empty' }, h('h2', {}, t('clientNoHome')))));
  clearInterval(timer);
  timer = setInterval(() => {
    if (!document.querySelector('dialog[open], details[open]') && !document.activeElement?.matches('textarea, input, select')) load();
  }, 60000);
}

function homePage(home, data) {
  const x = home.health;
  const level = !x || data.offlineSince ? 'unknown' : x.level;
  const waiting = home.approvals.filter((a) => a.state === 'pending');
  return [
    h('div', { class: 'page-head' },
      h('div', { class: 'stack' },
        h('h1', {}, home.name),
        h('div', { class: 'row' },
          h('span', { class: `status ${level}` }, icon(level), t(`clientLevel_${level}`)),
          x ? h('span', { class: 'muted small' }, t('checked', { time: fmtDateTime(x.checkedAt) })) : null)),
      h('span', { class: 'spacer' }),
      h('button', { class: 'btn primary', type: 'button', onclick: () => reportDialog(home) }, icon('build'), t('clientReport'))),
    waiting.map((a) => approvalCard(a)),
    planAsks(home, render),
    h('div', { class: 'columns' },
      h('div', {},
        h('section', { class: 'card' }, h('h2', {}, t('stateTitle')),
          !x ? h('p', { class: 'muted' }, t('levelUnknown'))
            : x.failure ? h('p', {}, t('clientDown'))
              : x.level === 'ok' ? h('ul', { class: 'lines' },
                knownLabels(home).length
                  ? h('li', {}, icon('ok'), h('span', {}, `${t('knownClient', { n: knownLabels(home).length })} (${knownLabels(home).join(', ')})`))
                  : h('li', {}, icon('ok'), h('span', {}, t('allDevicesOk'))),
                h('li', {}, icon('backup'), h('span', {}, t('backupLast', { time: fmtDateTime(x.lastBackup) }))))
                : reasonLines(home, { money: false, client: true })),
        ticketsSection(home),
        clientMaintenance(home, render),
        approvalsSection(home)),
      h('div', {}, agreementCard(home), availabilityCard(home.availability), reportCard(home, hubName, t('clientReportCard')))),
    h('p', { class: 'notice muted small spaced' }, t('clientPrivacy', { hub: hubName })),
  ];
}

function reportDialog(home) {
  formDialog(t('clientReport'), [
    field(t('clientReportTitle'), input('title', { required: true, maxlength: 120 })),
    field(t('clientReportText'), h('textarea', { name: 'text', maxlength: 2000 })),
    check('urgent', t('clientReportUrgent'), false),
  ], {
    submit: t('clientSend'),
    onSubmit: async (v) => { render(await api('POST', `client/homes/${home.id}/tickets`, v)); toast(t('clientSent')); },
  });
}

function approvalCard(a) {
  const answer = (approve) => async () => { render(await api('POST', `client/approvals/${a.id}`, { approve })); toast(t('saved')); };
  return h('section', { class: 'card stack asks' },
    h('h2', {}, t('clientAsks')),
    h('p', {}, t(`clientAction_${a.action}`)),
    a.items.length ? h('ul', { class: 'lines' }, a.items.map((i) => h('li', {}, icon('update'), h('span', {}, i)))) : null,
    h('p', { class: 'muted small' }, t('clientAsksHint')),
    h('div', { class: 'actions' },
      h('button', {
        class: 'btn', type: 'button',
        onclick: () => confirmDialog(t('clientRefuse'), t('clientRefuseBody'), { submit: t('clientRefuse'), onConfirm: answer(false) }),
      }, t('clientRefuse')),
      h('button', {
        class: 'btn primary', type: 'button',
        onclick: async (ev) => {
          const button = ev.currentTarget;
          button.disabled = true;
          try { await answer(true)(); } catch (e) { toast(errorText(e)); button.disabled = false; }
        },
      }, t('clientApprove'))));
}

function ticketsSection(home) {
  const pill = { open: ['attention', 'attention'], working: ['unknown', 'build'], done: ['ok', 'ok'] };
  const row = (x) => {
    const reply = () => formDialog(t(x.state === 'done' ? 'clientReopen' : 'clientReply'), [
      field(t('noteText'), h('textarea', { name: 'text', required: true, maxlength: 2000 })),
    ], {
      submit: t('clientSend'),
      onSubmit: async (v) => { render(await api('POST', `client/tickets/${x.id}/notes`, v)); toast(t('clientSent')); },
    });
    const due = x.state !== 'done' && (x.respondBy && !x.respondedAt
      ? t('respondBy', { time: fmtDateTime(x.respondBy) })
      : x.resolveBy ? t('resolveBy', { time: fmtDateTime(x.resolveBy) }) : null);
    return h('li', {}, h('details', { class: 'what ticket' },
      h('summary', {},
        h('span', { class: 'what' }, `#${x.number} ${ticketTitle(x)}`,
          h('span', { class: 'muted small block' }, [
            x.state === 'done' ? t('ticketDoneAt', { time: fmtDateTime(x.doneAt) }) : t('ticketOpened', { time: fmtDateTime(x.createdAt) }),
            due,
          ].filter(Boolean).join(' · '))),
        h('span', { class: `status ${pill[x.state][0]}` }, icon(pill[x.state][1]), t(`ticketState_${x.state}`)),
        icon('more', 'more')),
      x.text ? h('p', { class: 'said' }, x.text) : null,
      x.source === 'auto' ? h('p', {}, x.backAt ? t('ticketAutoBack', { time: fmtDateTime(x.backAt) }) : t('clientAutoText')) : null,
      x.notes.map((n) => h('div', { class: 'note' },
        h('p', { class: 'said' }, n.text),
        h('div', { class: 'muted small' }, `${n.fromClient ? t('clientYou') : hubName} · ${fmtDateTime(n.at)}`))),
      h('button', { class: 'btn text', type: 'button', onclick: reply }, t(x.state === 'done' ? 'clientReopen' : 'clientReply'))));
  };
  return h('section', { class: 'card' },
    h('h2', {}, t('clientTickets')),
    home.tickets.length ? h('ul', { class: 'log' }, home.tickets.map(row)) : h('p', { class: 'muted' }, t('clientTicketsNone')));
}

function approvalsSection(home) {
  const past = home.approvals.filter((a) => a.state !== 'pending');
  if (!past.length) return null;
  return h('section', { class: 'card' },
    h('h2', {}, t('clientApprovals')),
    h('ul', { class: 'log' }, past.map((a) => h('li', {}, h('div', { class: 'what' },
      h('div', {}, t(`clientAction_${a.action}`)),
      h('div', { class: 'muted small' }, [
        t(`approvalState_${a.state}`), fmtDateTime(a.usedAt ?? a.decidedAt ?? a.at),
      ].join(' · ')))))));
}

function agreementCard(home) {
  const c = home.contract;
  return h('section', { class: 'card stack' },
    h('h2', {}, t('contractTitle')),
    c.client ? h('h3', {}, c.client) : null,
    c.since ? h('p', { class: 'muted small' }, t('clientSince', { date: fmtDate(c.since) })) : null,
    c.monthlyFee ? h('p', {}, t('feeLine', { fee: fmtMoney(c.monthlyFee, c.currency) })) : h('p', { class: 'muted' }, t('noSubscription')),
    c.monthlyFee ? (home.overdue
      ? h('p', { class: 'error' }, c.paidUntil ? t('paidOverdue', { date: fmtDate(c.paidUntil) }) : t('overdue'))
      : h('p', {}, t('paidUntil', { date: fmtDate(c.paidUntil) }))) : null,
    c.respondHours ? h('p', {}, t('promiseRespond', { n: c.respondHours })) : null,
    c.resolveHours ? h('p', {}, t('promiseResolve', { n: c.resolveHours })) : null,
    c.approvals ? h('p', { class: 'muted small' }, t('clientApprovalsOn')) : null);
}

boot();
