// The staff side of the hub: homes, one home's service page, the team and
// screens, the activity record.
import { h, clear, icon, api, ApiError } from './dom.js';
import { t, lang, setLang, locale, fmtDateTime, fmtDate, fmtMoney } from './i18n.js';
import { levelOf, levelText, statusPill, reasonLines, reportText, entryText } from './homes.js';

const root = document.getElementById('app');
let me = null;
let hubName = '';
let refreshTimer = null;

// ---------------------------------------------------------------- helpers

function toast(text) {
  const el = document.getElementById('toast');
  el.textContent = text;
  clearTimeout(toast.timer);
  toast.timer = setTimeout(() => { el.textContent = ''; }, 5000);
}

function errorText(e) {
  if (e instanceof ApiError) {
    if ((e.status === 401 && e.code === 'signed_out') || e.code === 'totp_required') { boot(); }
    const key = `error_${e.code}`;
    const s = t(key);
    return s === key ? t('error_generic') : s;
  }
  return t('error_generic');
}

function field(label, input, hint) {
  return h('label', { class: 'field' }, label, input, hint ? h('span', { class: 'hint' }, hint) : null);
}

function input(name, attrs = {}) {
  return h('input', { name, ...attrs });
}

function formValues(form) {
  const out = {};
  for (const el of form.elements) {
    if (!el.name) continue;
    if (el.type === 'checkbox') { out[el.name] = el.checked; continue; }
    out[el.name] = el.type === 'number'
      ? (el.value === '' ? null : Number(el.value))
      : el.value;
  }
  return out;
}

/// A dialog with a form. [onSubmit] returns true to close; errors show in it.
function formDialog(title, fields, { submit = t('save'), danger = false, onSubmit }) {
  const error = h('p', { class: 'error', role: 'alert' });
  const dlg = h('dialog', { 'aria-label': title });
  const form = h('form', { class: 'stack', method: 'dialog' },
    h('h2', {}, title),
    fields,
    error,
    h('div', { class: 'actions' },
      h('button', { type: 'button', class: 'btn text', onclick: () => dlg.close() }, t('cancel')),
      h('button', { type: 'submit', class: `btn primary${danger ? ' danger' : ''}` }, submit)));
  form.addEventListener('submit', async (ev) => {
    ev.preventDefault();
    error.textContent = '';
    const button = form.querySelector('[type=submit]');
    button.disabled = true;
    try {
      if (await onSubmit(formValues(form), error) !== false) dlg.close();
    } catch (e) {
      error.textContent = errorText(e);
    } finally {
      button.disabled = false;
    }
  });
  dlg.append(form);
  dlg.addEventListener('close', () => dlg.remove());
  document.body.append(dlg);
  dlg.showModal();
  return dlg;
}

function confirmDialog(title, body, { submit, danger = false, onConfirm }) {
  return formDialog(title, [h('p', {}, body)], { submit, danger, onSubmit: onConfirm });
}

// ---------------------------------------------------------------- shell

async function boot() {
  clearInterval(refreshTimer);
  try {
    const r = await api('GET', 'me');
    hubName = r.hub;
    me = r.user;
    document.title = hubName;
    if (r.setupNeeded) return setupView();
    if (!me) return loginView();
    if (me.totpRequired && !me.totp) return enrollView();
    route();
  } catch (e) {
    clear(root, h('main', { class: 'narrow' }, h('p', { class: 'error' }, errorText(e))));
  }
}

function shell(current, ...content) {
  const links = [
    ['#/', t('navHomes'), 'homes'],
    ...(me.role === 'admin'
      ? [['#/tim', t('navTeam'), 'team'], ['#/podesavanja', t('navSettings'), 'settings'], ['#/zapis', t('navAudit'), 'audit']]
      : []),
  ];
  clear(root,
    h('header', { class: 'topbar' },
      h('span', { class: 'brand' }, hubName),
      h('nav', { class: 'nav', 'aria-label': t('appName') },
        links.map(([href, label, key]) =>
          h('a', { href, 'aria-current': key === current ? 'page' : null }, label))),
      h('span', { class: 'spacer' }),
      h('details', { class: 'account' },
        h('summary', { class: 'btn text' }, icon('person'), me.name),
        h('div', { class: 'menu' },
          h('p', { class: 'muted small' }, `${me.username} · ${t(`role_${me.role}`)}`),
          h('button', {
            class: 'btn text', type: 'button',
            onclick: () => { setLang(lang === 'sr' ? 'en' : 'sr'); route(); },
          }, t('language')),
          h('a', { class: 'btn text', href: '#/nalog' }, t('myAccount')),
          h('button', {
            class: 'btn text', type: 'button',
            onclick: async () => { await api('POST', 'logout').catch(() => {}); boot(); },
          }, t('signOut'))))),
    h('main', {}, content));
  window.scrollTo(0, 0);
}

function route() {
  clearInterval(refreshTimer);
  const hash = location.hash || '#/';
  const home = hash.match(/^#\/kuca\/([\w-]+)$/);
  if (home) return homeView(home[1]);
  if (hash === '#/tim' && me.role === 'admin') return teamView();
  if (hash === '#/zapis' && me.role === 'admin') return auditView();
  if (hash === '#/podesavanja' && me.role === 'admin') return settingsView();
  if (hash === '#/nalog') return accountView();
  return overviewView();
}
window.addEventListener('hashchange', () => { if (me) route(); });

// ---------------------------------------------------------------- sign in

function setupView() {
  const error = h('p', { class: 'error', role: 'alert' });
  const form = h('form', { class: 'stack card' },
    h('h1', {}, t('setupTitle')),
    h('p', { class: 'muted' }, t('setupHint')),
    field(t('setupCode'), input('code', { required: true, autocomplete: 'off', autocapitalize: 'characters' })),
    field(t('name'), input('name', { required: true, autocomplete: 'name' })),
    field(t('username'), input('username', { required: true, autocomplete: 'username' })),
    field(t('newPassword'), input('password', { type: 'password', required: true, minlength: 10, autocomplete: 'new-password' })),
    error,
    h('div', { class: 'actions' }, h('button', { class: 'btn primary', type: 'submit' }, t('setupCreate'))));
  form.addEventListener('submit', async (ev) => {
    ev.preventDefault();
    try {
      await api('POST', 'setup', formValues(form));
      boot();
    } catch (e) { error.textContent = errorText(e); }
  });
  clear(root, h('main', { class: 'narrow' }, form));
}

function loginView() {
  const error = h('p', { class: 'error', role: 'alert' });
  const form = h('form', { class: 'stack card' },
    h('h1', {}, t('signInTitle')),
    h('p', { class: 'muted' }, hubName),
    field(t('username'), input('username', { required: true, autocomplete: 'username', autofocus: true })),
    field(t('password'), input('password', { type: 'password', required: true, autocomplete: 'current-password' })),
    error,
    h('div', { class: 'actions' },
      h('button', { type: 'button', class: 'btn text', onclick: () => { setLang(lang === 'sr' ? 'en' : 'sr'); loginView(); } }, t('language')),
      h('button', { class: 'btn primary', type: 'submit' }, t('signIn'))));
  form.addEventListener('submit', async (ev) => {
    ev.preventDefault();
    try {
      const r = await api('POST', 'login', formValues(form));
      if (r.needsCode) return codeView(r.challenge);
      boot();
    } catch (e) { error.textContent = errorText(e); }
  });
  clear(root, h('main', { class: 'narrow' }, form));
}

function passwordDialog() {
  formDialog(t('changePassword'), [
    field(t('oldPassword'), input('old', { type: 'password', required: true, autocomplete: 'current-password' })),
    field(t('newPassword'), input('new', { type: 'password', required: true, minlength: 10, autocomplete: 'new-password' })),
  ], {
    onSubmit: async (v) => {
      await api('POST', 'me/password', v);
      toast(t('passwordChanged'));
    },
  });
}

// ---------------------------------------------------------------- homes

async function overviewView() {
  shell('homes', h('p', { class: 'muted' }, t('loading')));
  let data;
  let alerts;
  try {
    [data, alerts] = await Promise.all([api('GET', 'overview'), api('GET', 'alerts')]);
  } catch (e) {
    return shell('homes', h('p', { class: 'error' }, errorText(e)));
  }
  const homes = data.homes;
  const open = homes.filter((x) => x.alert);
  const count = (l) => homes.filter((x) => levelOf(x) === l).length;
  const overdue = homes.filter((x) => x.overdue).length;
  const head = h('div', { class: 'page-head' },
    h('div', {},
      h('h1', {}, t('navHomes')),
      h('p', { class: 'muted lead' }, t('summary', {
        all: homes.length, ok: count('ok'), attention: count('attention'), down: count('down'),
      }))),
    h('span', { class: 'spacer' }),
    overdue ? h('span', { class: 'chip bad' }, icon('money'), t('summaryOverdue', { n: overdue })) : null,
    me.role === 'admin'
      ? h('button', { class: 'btn primary', type: 'button', onclick: addHomeDialog }, icon('add'), t('addHome'))
      : null);
  const onCall = h('p', { class: 'muted small' }, !alerts.enabled
    ? t('alertsOff')
    : alerts.onCall ? t('onCallNow', { name: alerts.onCall.name }) : t('onCallNone'));
  const openCard = open.length ? h('section', { class: 'card alerts-card' },
    h('h2', {}, t('openAlerts')),
    h('ul', { class: 'log' }, open.map((x) => h('li', {},
      icon(x.alert.kind === 'down' ? 'down' : 'attention', x.alert.kind === 'down' ? 'bad' : 'warn'),
      h('div', { class: 'what' },
        h('a', { href: `#/kuca/${x.id}` }, x.name),
        h('div', { class: 'muted small' }, [
          t('alertDown', { time: fmtDateTime(x.alert.notifiedAt) }),
          x.alert.ackByName ? t('alertTaken', { name: x.alert.ackByName }) : t('alertNobody'),
        ].join(' · '))),
      x.alert.ackByName ? null : ackButton(x.alert.id, overviewView))))) : null;
  const body = homes.length
    ? h('div', { class: 'grid' }, homes.map((home) =>
      h('a', { class: 'home-card', href: `#/kuca/${home.id}` },
        h('div', { class: 'row' },
          statusPill(home),
          h('span', { class: 'spacer' }),
          home.health?.levelSince ? h('span', { class: 'muted small' }, t('since', { time: fmtDateTime(home.health.levelSince) })) : null),
        h('div', {},
          h('div', { class: 'name' }, home.name),
          home.client ? h('div', { class: 'muted small' }, home.client) : null),
        levelOf(home) === 'ok' && !home.overdue
          ? h('ul', { class: 'lines' }, h('li', {}, icon('ok'), h('span', {}, t('allDevicesOk'))))
          : reasonLines(home, { max: 5 }))))
    : h('div', { class: 'card empty' },
      h('h2', {}, t('noHomes')),
      h('p', { class: 'muted' }, me.role === 'admin' ? t('noHomesAdmin') : t('noHomesTech')));
  const offline = data.offlineSince ? h('p', { class: 'error', role: 'alert' },
    t('hubOffline', { time: fmtDateTime(data.offlineSince) })) : null;
  shell('homes', head, offline, onCall, openCard, body,
    h('p', { class: 'notice muted small spaced' }, t('privacyNote')));
  // Keeps itself fresh while open.
  refreshTimer = setInterval(() => {
    if (!document.querySelector('dialog[open]')) overviewView();
  }, 60000);
}

function homeFields(home) {
  return [
    field(t('homeName'), input('name', { required: true, value: home?.name ?? '', maxlength: 80 })),
    field(t('homeUrl'), input('url', { required: true, type: 'url', value: home?.url ?? '', placeholder: 'http://100.64.0.12:8123' }), t('homeUrlHint')),
    field(t('homeRemote'), input('remoteUrl', { type: 'url', value: home?.remoteUrl ?? '' })),
    field(home ? t('homeTokenKeep') : t('homeToken'),
      h('textarea', { name: 'token', required: !home, autocomplete: 'off', spellcheck: 'false', rows: 3 }),
      t('homeTokenHint')),
  ];
}

function addHomeDialog() {
  let force = false;
  formDialog(t('addHome'), homeFields(null), {
    onSubmit: async (v, error) => {
      try {
        const r = await api('POST', 'homes', { ...v, force });
        location.hash = `#/kuca/${r.id}`;
      } catch (e) {
        if (e instanceof ApiError && e.code === 'check_failed') {
          force = true;
          error.textContent = t('homeCheckFailed', { why: t(`failure_${e.body.failure}`) });
          error.closest('form').querySelector('[type=submit]').textContent = t('saveAnyway');
          return false;
        }
        throw e;
      }
    },
  });
}

async function homeView(id) {
  shell('homes', h('p', { class: 'muted' }, t('loading')));
  let home;
  try {
    home = await api('GET', `homes/${id}`);
  } catch (e) {
    return shell('homes', h('p', { class: 'error' }, errorText(e)));
  }
  renderHome(home);
}

function renderHome(home) {
  const admin = me.role === 'admin';
  const x = home.health;
  const reload = (next) => renderHome(next);

  const head = h('div', { class: 'page-head' },
    h('div', { class: 'stack' },
      h('a', { href: '#/', class: 'btn text' }, icon('back'), t('back')),
      h('h1', {}, home.name),
      h('div', { class: 'row' },
        statusPill(home),
        x ? h('span', { class: 'muted small' }, t('checked', { time: fmtDateTime(x.checkedAt) })) : null,
        x?.viaRemote ? h('span', { class: 'muted small' }, `· ${t('viaRemote')}`) : null,
        x?.haVersion ? h('span', { class: 'muted small' }, `· ${t('haVersion', { v: x.haVersion })}`) : null),
      home.alert ? h('div', { class: 'row' },
        h('span', { class: 'small' }, [
          t('alertDown', { time: fmtDateTime(home.alert.notifiedAt) }),
          home.alert.ackByName ? t('alertTaken', { name: home.alert.ackByName }) : t('alertNobody'),
        ].join(' · ')),
        home.alert.ackByName ? null : ackButton(home.alert.id, () => homeView(home.id))) : null),
    h('span', { class: 'spacer' }),
    h('button', {
      class: 'btn', type: 'button',
      onclick: async (ev) => {
        ev.currentTarget.disabled = true;
        try { reload(await api('POST', `homes/${home.id}/check`)); } catch (e) { toast(errorText(e)); }
      },
    }, icon('restart'), t('checkNow')));

  // State, in full.
  const stateCard = h('section', { class: 'card' },
    h('h2', {}, t('stateTitle')),
    levelOf(home) === 'ok'
      ? h('ul', { class: 'lines' },
        h('li', {}, icon('ok'), h('span', {}, t('allDevicesOk'))),
        h('li', {}, icon('backup'), h('span', {}, t('backupLast', { time: fmtDateTime(x.lastBackup) }))),
        x.updates.length ? h('li', {}, icon('update'), h('span', {}, `${t('updatesWaiting', { n: x.updates.length })}: ${x.updates.join(', ')}`)) : null)
      : reasonLines(home, { money: false }),
  );

  // Remote actions: offered when this Home Assistant has them.
  const remoteBody = h('div', { class: 'row' }, h('p', { class: 'muted' }, t('remoteLoading')));
  const remoteCard = h('section', { class: 'card' }, h('h2', {}, t('remoteTitle')), remoteBody);
  if (!x || x.failure) {
    clear(remoteBody, h('p', { class: 'muted' }, x ? t('remoteFailed') : t('levelUnknown')));
  } else {
    api('GET', `homes/${home.id}/actions`).then(({ actions }) => {
      if (!actions.length) return clear(remoteBody, h('p', { class: 'muted' }, t('remoteNone')));
      clear(remoteBody, actions.map((a) => h('button', {
        class: 'btn tonal', type: 'button',
        onclick: () => confirmDialog(t(`remote_${a}`, { n: x.updates.length }),
          t(`remoteBody_${a}`, { home: home.name, list: x.updates.join(', ') }), {
            submit: t('remoteConfirm'),
            danger: a === 'restart',
            onConfirm: async () => {
              const next = await api('POST', `homes/${home.id}/actions/${a}`);
              toast(t('remoteDone'));
              reload(next);
            },
          }),
      }, icon(a === 'backup' ? 'backup' : a === 'updates' ? 'update' : 'restart'), t(`remote_${a}`, { n: x.updates.length }))));
    }).catch((e) => clear(remoteBody, h('p', { class: 'muted' }, errorText(e))));
  }

  // Agreement.
  const c = home.contract;
  const paidLine = !c.monthlyFee
    ? h('p', { class: 'muted' }, t('noSubscription'))
    : !c.paidUntil
      ? h('p', { class: 'error' }, t('notPaidYet'))
      : home.overdue
        ? h('p', { class: 'error' }, t('paidOverdue', { date: fmtDate(c.paidUntil) }))
        : h('p', {}, t('paidUntil', { date: fmtDate(c.paidUntil) }));
  const contractCard = h('section', { class: 'card' },
    h('div', { class: 'card-head' },
      h('h2', {}, t('contractTitle')),
      h('span', { class: 'spacer' }),
      admin ? h('button', { class: 'btn text', type: 'button', onclick: () => contractDialog(home, reload) }, t('edit')) : null),
    h('div', { class: 'stack' },
      h('h3', {}, c.client || t('noClient')),
      c.contact ? h('p', {}, c.contact) : null,
      c.since ? h('p', { class: 'muted small' }, t('clientSince', { date: fmtDate(c.since) })) : null,
      c.monthlyFee ? h('p', {}, t('feeLine', { fee: fmtMoney(c.monthlyFee, c.currency) })) : null,
      paidLine,
      c.notes ? h('p', { class: 'muted small' }, c.notes) : null,
      admin && c.monthlyFee
        ? h('div', { class: 'row' }, [1, 3, 12].map((m) => h('button', {
          class: 'btn', type: 'button',
          onclick: async () => {
            try { reload(await api('POST', `homes/${home.id}/paid`, { months: m })); toast(t('saved')); } catch (e) { toast(errorText(e)); }
          },
        }, t('paidMonths', { n: m }))))
        : null));

  // Service log.
  const logCard = h('section', { class: 'card' },
    h('div', { class: 'card-head' },
      h('h2', {}, t('logTitle')),
      h('span', { class: 'spacer' }),
      h('button', { class: 'btn text', type: 'button', onclick: () => entryDialog(home, reload) }, icon('add'), t('logAdd'))),
    home.entries.length
      ? h('ul', { class: 'log' }, home.entries.map((e) => h('li', {},
        h('div', { class: 'what' },
          h('div', {}, entryText(e)),
          h('div', { class: 'muted small' }, [
            fmtDate(e.at), t(`kind_${e.kind}`), e.byName,
            e.minutes ? `${e.minutes} min` : null,
            e.charge ? fmtMoney(e.charge, c.currency) : null,
          ].filter(Boolean).join(' · '))),
        (admin || e.by === me.id) ? h('button', {
          class: 'btn text danger', type: 'button', 'aria-label': `${t('delete')}: ${entryText(e)}`,
          onclick: () => confirmDialog(t('delete'), entryText(e), {
            submit: t('delete'), danger: true,
            onConfirm: async () => reload(await api('DELETE', `homes/${home.id}/entries/${e.id}`)),
          }),
        }, icon('delete')) : null)))
      : h('p', { class: 'muted' }, t('logEmpty')));

  // Monthly report.
  const now = new Date();
  const months = [0, 1, 2].map((i) => new Date(now.getFullYear(), now.getMonth() - i, 1));
  const select = h('select', { 'aria-label': t('reportMonth') }, months.map((m, i) =>
    h('option', { value: String(i) }, m.toLocaleDateString(locale(), { month: 'long', year: 'numeric' }))));
  const pre = h('pre', { class: 'report' });
  const render = () => { pre.textContent = reportText(home, months[Number(select.value)], hubName); };
  select.addEventListener('change', render);
  render();
  const reportCard = h('section', { class: 'card' },
    h('h2', {}, t('reportTitle')),
    h('div', { class: 'stack' },
      select,
      pre,
      h('div', { class: 'row' },
        h('button', {
          class: 'btn', type: 'button',
          onclick: async () => {
            try { await navigator.clipboard.writeText(pre.textContent); toast(t('copied')); } catch { toast(t('error_generic')); }
          },
        }, t('copy')),
        h('button', {
          class: 'btn', type: 'button',
          onclick: () => {
            const blob = new Blob([pre.textContent], { type: 'text/plain;charset=utf-8' });
            const a = h('a', { href: URL.createObjectURL(blob), download: `${home.name} ${select.selectedOptions[0].textContent}.txt` });
            a.click();
            setTimeout(() => URL.revokeObjectURL(a.href), 1000);
          },
        }, t('download')))));

  const settingsCard = admin ? h('section', { class: 'card' },
    h('div', { class: 'card-head' },
      h('h2', {}, t('homeSettings')),
      h('span', { class: 'spacer' }),
      h('button', { class: 'btn text', type: 'button', onclick: () => editHomeDialog(home, reload) }, t('edit'))),
    h('p', { class: 'small' }, home.url),
    home.remoteUrl ? h('p', { class: 'small muted' }, home.remoteUrl) : null,
    h('div', { class: 'actions' },
      h('button', {
        class: 'btn danger', type: 'button',
        onclick: () => confirmDialog(t('homeDelete'), t('homeDeleteBody', { home: home.name }), {
          submit: t('delete'), danger: true,
          onConfirm: async () => { await api('DELETE', `homes/${home.id}`); location.hash = '#/'; },
        }),
      }, t('homeDelete')))) : null;

  shell('homes', head,
    h('div', { class: 'columns' },
      h('div', {}, stateCard, remoteCard, logCard),
      h('div', {}, contractCard, reportCard, settingsCard)));
}

function contractDialog(home, reload) {
  const c = home.contract;
  formDialog(t('contractTitle'), [
    field(t('client'), input('client', { value: c.client, maxlength: 120 })),
    field(t('contact'), input('contact', { value: c.contact, maxlength: 120 })),
    h('div', { class: 'two' },
      field(t('monthlyFee'), input('monthlyFee', { type: 'number', min: 0, step: 1, value: c.monthlyFee ?? '' })),
      field(t('currency'), input('currency', { value: c.currency, maxlength: 8 }))),
    field(t('sinceDate'), input('since', { type: 'date', value: c.since ?? '' })),
    field(t('notes'), h('textarea', { name: 'notes', maxlength: 2000 }, c.notes)),
  ], {
    onSubmit: async (v) => { reload(await api('PUT', `homes/${home.id}/contract`, v)); toast(t('saved')); },
  });
}

function entryDialog(home, reload) {
  const today = new Date();
  const iso = `${today.getFullYear()}-${String(today.getMonth() + 1).padStart(2, '0')}-${String(today.getDate()).padStart(2, '0')}`;
  formDialog(t('logTitle'), [
    field(t('logText'), h('textarea', { name: 'text', required: true, maxlength: 1000 })),
    h('div', { class: 'two' },
      field(t('logKind'), h('select', { name: 'kind' },
        ['visit', 'repair', 'install', 'remote', 'other'].map((k) => h('option', { value: k }, t(`kind_${k}`))))),
      field(t('logDate'), input('at', { type: 'date', value: iso }))),
    h('div', { class: 'two' },
      field(t('logMinutes'), input('minutes', { type: 'number', min: 0, step: 5 })),
      field(t('logCharge'), input('charge', { type: 'number', min: 0, step: 1 }))),
  ], {
    onSubmit: async (v) => { reload(await api('POST', `homes/${home.id}/entries`, v)); toast(t('saved')); },
  });
}

function editHomeDialog(home, reload) {
  formDialog(t('homeSettings'), homeFields(home), {
    onSubmit: async (v) => {
      const body = { name: v.name, url: v.url, remoteUrl: v.remoteUrl };
      if (v.token.trim()) body.token = v.token;
      reload(await api('PATCH', `homes/${home.id}`, body));
      toast(t('saved'));
    },
  });
}

// ---------------------------------------------------------------- team

async function teamView() {
  shell('team', h('p', { class: 'muted' }, t('loading')));
  let users;
  let screens;
  try {
    [{ users }, { screens }] = await Promise.all([api('GET', 'users'), api('GET', 'screens')]);
  } catch (e) {
    return shell('team', h('p', { class: 'error' }, errorText(e)));
  }
  const userRows = users.map((u) => h('li', {},
    h('div', { class: 'what' },
      h('div', {}, u.name, u.id === me.id ? h('span', { class: 'muted' }, ` (${t('you')})`) : null),
      h('div', { class: 'muted small' }, [
        u.username,
        u.disabled ? t('disabled') : t(`role_${u.role}`),
        u.totp ? t('totpBadge') : null,
        [u.email, u.telegram ? 'Telegram' : null].filter(Boolean).join(', ') || t('noContact'),
      ].filter(Boolean).join(' · ')),
      h('div', { class: 'row' },
        h('button', {
          class: 'btn text', type: 'button',
          onclick: () => formDialog(u.name, [
            field(t('name'), input('name', { value: u.name, required: true })),
            field(t('role'), h('select', { name: 'role' }, ['tech', 'admin'].map((r) =>
              h('option', { value: r, selected: r === u.role }, t(`role_${r}`)))), t('roleHelp')),
          ], { onSubmit: async (v) => { await api('PATCH', `users/${u.id}`, v); teamView(); } }),
        }, t('edit')),
        h('button', {
          class: 'btn text', type: 'button',
          onclick: () => formDialog(`${t('resetPassword')}: ${u.name}`, [
            field(t('tempPassword'), input('password', { type: 'password', required: true, minlength: 10, autocomplete: 'new-password' })),
          ], { onSubmit: async (v) => { await api('PATCH', `users/${u.id}`, v); toast(t('saved')); } }),
        }, t('resetPassword')),
        u.totp && u.id !== me.id ? h('button', {
          class: 'btn text', type: 'button',
          onclick: () => confirmDialog(t('totpReset'), t('totpResetBody', { name: u.name }), {
            submit: t('totpReset'), danger: true,
            onConfirm: async () => { await api('PATCH', `users/${u.id}`, { resetTotp: true }); teamView(); },
          }),
        }, t('totpReset')) : null,
        u.id === me.id || u.disabled ? null : h('button', {
          class: 'btn text', type: 'button',
          onclick: () => confirmDialog(t('signOutAll'), t('signOutAllBody', { name: u.name }), {
            submit: t('signOutAll'), danger: true,
            onConfirm: async () => { await api('PATCH', `users/${u.id}`, { signOut: true }); toast(t('saved')); },
          }),
        }, t('signOutAll')),
        u.id === me.id ? null : h('button', {
          class: `btn text${u.disabled ? '' : ' danger'}`, type: 'button',
          onclick: async () => {
            try { await api('PATCH', `users/${u.id}`, { disabled: !u.disabled }); teamView(); } catch (e) { toast(errorText(e)); }
          },
        }, u.disabled ? t('enable') : t('disable'))))));

  const usersCard = h('section', { class: 'card' },
    h('div', { class: 'card-head' },
      h('h2', {}, t('usersTitle')),
      h('span', { class: 'spacer' }),
      h('button', {
        class: 'btn primary', type: 'button',
        onclick: () => formDialog(t('addUser'), [
          field(t('name'), input('name', { required: true, autocomplete: 'off' })),
          field(t('username'), input('username', { required: true, autocomplete: 'off' })),
          field(t('tempPassword'), input('password', { type: 'password', required: true, minlength: 10, autocomplete: 'new-password' })),
          field(t('role'), h('select', { name: 'role' }, ['tech', 'admin'].map((r) => h('option', { value: r }, t(`role_${r}`)))), t('roleHelp')),
        ], { onSubmit: async (v) => { await api('POST', 'users', v); teamView(); } }),
      }, icon('add'), t('addUser'))),
    h('ul', { class: 'log' }, userRows));

  const screensCard = h('section', { class: 'card' },
    h('div', { class: 'card-head' },
      h('h2', {}, t('screensTitle')),
      h('span', { class: 'spacer' }),
      h('button', {
        class: 'btn primary', type: 'button',
        onclick: () => formDialog(t('pairScreen'), [
          h('p', { class: 'muted' }, t('screensHint')),
          field(t('screenCode'), input('code', { required: true, autocomplete: 'off', autocapitalize: 'characters', maxlength: 12 })),
          field(t('screenName'), input('name', { required: true, maxlength: 60 })),
        ], { submit: t('pairScreen'), onSubmit: async (v) => { await api('POST', 'screens', v); teamView(); } }),
      }, icon('tv'), t('pairScreen'))),
    h('p', { class: 'muted small' }, `${t('screensHint')} ${location.origin}/ekran`),
    screens.length
      ? h('ul', { class: 'log' }, screens.map((s) => h('li', {},
        h('div', { class: 'what' }, h('div', {}, s.name),
          h('div', { class: 'muted small' }, s.lastSeen ? t('screenLastSeen', { time: fmtDateTime(s.lastSeen) }) : '')),
        h('button', {
          class: 'btn text danger', type: 'button',
          onclick: () => confirmDialog(t('screenRemove'), s.name, {
            submit: t('screenRemove'), danger: true,
            onConfirm: async () => { await api('DELETE', `screens/${s.id}`); teamView(); },
          }),
        }, t('screenRemove')))))
      : h('p', { class: 'muted' }, t('noScreens')));

  shell('team', h('div', { class: 'page-head' }, h('h1', {}, t('navTeam'))),
    h('div', { class: 'columns' }, usersCard, screensCard));
}

// ---------------------------------------------------------------- activity

async function auditView() {
  shell('audit', h('p', { class: 'muted' }, t('loading')));
  let events;
  try {
    ({ events } = await api('GET', 'audit'));
  } catch (e) {
    return shell('audit', h('p', { class: 'error' }, errorText(e)));
  }
  const detail = (e) => {
    if (e.action === 'home.level') {
      const [from, to] = e.detail.split('→');
      return `${e.targetName ?? ''}: ${levelText(from)} → ${levelText(to)}`;
    }
    return e.detail || e.targetName || '';
  };
  shell('audit',
    h('div', { class: 'page-head' }, h('div', {}, h('h1', {}, t('auditTitle')), h('p', { class: 'muted lead' }, t('auditHint')))),
    h('section', { class: 'card' }, h('div', { class: 'table-wrap' }, h('table', {},
      h('thead', {}, h('tr', {}, h('th', {}, t('logDate')), h('th', {}, t('name')), h('th', {}, t('logKind')), h('th', {}, ''))),
      h('tbody', {}, events.map((e) => h('tr', {},
        h('td', { class: 'small' }, fmtDateTime(e.at)),
        h('td', {}, e.by === 'system' ? t('system') : e.byName),
        h('td', {}, t(`audit_${e.action}`)),
        h('td', { class: 'muted' }, detail(e)))))))));
}

boot();

// ---------------------------------------------------------------- alerts

function ackButton(id, after) {
  return h('button', {
    class: 'btn tonal', type: 'button',
    onclick: async (ev) => {
      ev.preventDefault();
      try { await api('POST', `alerts/${id}/ack`); toast(t('acked')); after(); } catch (e) { toast(errorText(e)); }
    },
  }, t('ack'));
}

// ---------------------------------------------------------------- two-step sign-in

function codeView(challenge) {
  const error = h('p', { class: 'error', role: 'alert' });
  const form = h('form', { class: 'stack card' },
    h('h1', {}, t('codeTitle')),
    h('p', { class: 'muted' }, t('codeHint')),
    field(t('code'), input('code', {
      required: true, autocomplete: 'one-time-code', inputmode: 'text', autofocus: true, maxlength: 16,
    })),
    error,
    h('div', { class: 'actions' },
      h('button', { type: 'button', class: 'btn text', onclick: loginView }, t('cancel')),
      h('button', { class: 'btn primary', type: 'submit' }, t('signIn'))));
  form.addEventListener('submit', async (ev) => {
    ev.preventDefault();
    try {
      await api('POST', 'login/code', { challenge, code: formValues(form).code });
      boot();
    } catch (e) {
      error.textContent = errorText(e);
      if (e.code === 'code_expired' || e.code === 'too_many_attempts') setTimeout(loginView, 2500);
    }
  });
  clear(root, h('main', { class: 'narrow' }, form));
}

function recoveryList(codes, done) {
  return h('div', { class: 'stack' },
    h('h2', {}, t('recoveryTitle')),
    h('p', { class: 'muted' }, t('recoveryHint')),
    h('ul', { class: 'codes' }, codes.map((c) => h('li', {}, c))),
    h('div', { class: 'actions' },
      h('button', {
        class: 'btn', type: 'button',
        onclick: async () => {
          try { await navigator.clipboard.writeText(codes.join('\n')); toast(t('copied')); } catch { toast(t('error_generic')); }
        },
      }, t('copy')),
      h('button', { class: 'btn primary', type: 'button', onclick: done }, t('recoverySaved'))));
}

/// Turning two-step sign-in on: QR, the key by hand, the first code, then
/// the recovery codes once.
function enrollPanel(done) {
  const box = h('div', { class: 'stack' });
  const startButton = h('button', {
    class: 'btn primary', type: 'button',
    onclick: async () => {
      let start;
      try { start = await api('POST', 'me/totp/start'); } catch (e) { toast(errorText(e)); return; }
      const error = h('p', { class: 'error', role: 'alert' });
      const form = h('form', { class: 'stack' },
        h('p', {}, t('totpStep1')),
        h('img', {
          class: 'qr', alt: t('totpQrAlt'), width: 220, height: 220,
          src: `data:image/svg+xml;charset=utf-8,${encodeURIComponent(start.qr)}`,
        }),
        h('p', { class: 'muted small' }, t('totpManual')),
        h('code', { class: 'secret' }, start.secret.match(/.{1,4}/g).join(' ')),
        h('p', {}, t('totpStep2')),
        field(t('code'), input('code', { required: true, autocomplete: 'one-time-code', inputmode: 'numeric', maxlength: 6 })),
        error,
        h('div', { class: 'actions' }, h('button', { class: 'btn primary', type: 'submit' }, t('confirm'))));
      form.addEventListener('submit', async (ev) => {
        ev.preventDefault();
        try {
          const r = await api('POST', 'me/totp/confirm', formValues(form));
          me = r.user;
          clear(box, recoveryList(r.recovery, done));
        } catch (e) { error.textContent = errorText(e); }
      });
      clear(box, form);
    },
  }, t('totpEnable'));
  box.append(startButton);
  return box;
}

function enrollView() {
  clear(root, h('main', { class: 'narrow' },
    h('section', { class: 'card stack' },
      h('h1', {}, t('totpRequiredTitle')),
      h('p', { class: 'muted' }, t('totpRequiredHint')),
      enrollPanel(() => boot()),
      h('div', { class: 'actions' },
        h('button', {
          class: 'btn text', type: 'button',
          onclick: async () => { await api('POST', 'logout').catch(() => {}); boot(); },
        }, t('signOut'))))));
}

// ---------------------------------------------------------------- my account

async function accountView() {
  let sessions;
  try {
    me = (await api('GET', 'me')).user;
    ({ sessions } = await api('GET', 'me/sessions'));
  } catch (e) { return toast(errorText(e)); }
  const contactError = h('p', { class: 'error', role: 'alert' });
  const contact = h('form', { class: 'stack' },
    field(t('email'), input('email', { type: 'email', value: me.email, autocomplete: 'email', maxlength: 120 })),
    field(t('telegram'), input('telegram', { value: me.telegram, inputmode: 'numeric', maxlength: 32 }), t('telegramHint')),
    contactError,
    h('div', { class: 'actions' },
      h('button', {
        class: 'btn', type: 'button',
        onclick: async () => {
          try { await api('POST', 'me/test'); toast(t('testSent')); } catch (e) { toast(errorText(e)); }
        },
      }, t('sendTest')),
      h('button', { class: 'btn primary', type: 'submit' }, t('save'))));
  contact.addEventListener('submit', async (ev) => {
    ev.preventDefault();
    contactError.textContent = '';
    try { me = (await api('PATCH', 'me', formValues(contact))).user; toast(t('saved')); } catch (e) { contactError.textContent = errorText(e); }
  });

  const totp = me.totp
    ? h('div', { class: 'stack' },
      h('p', {}, t('totpOn', { n: me.recoveryLeft })),
      h('div', { class: 'row' },
        h('button', {
          class: 'btn', type: 'button',
          onclick: () => {
            const dlg = formDialog(t('recoveryNew'), [
              h('p', { class: 'muted' }, t('recoveryNewHint')),
              field(t('code'), input('code', { required: true, autocomplete: 'one-time-code', inputmode: 'numeric', maxlength: 6 })),
            ], {
              submit: t('confirm'),
              onSubmit: async (v) => {
                const r = await api('POST', 'me/totp/recovery', v);
                me = r.user;
                clear(dlg, recoveryList(r.recovery, () => { dlg.close(); accountView(); }));
                return false;
              },
            });
          },
        }, t('recoveryNew')),
        me.totpRequired ? null : h('button', {
          class: 'btn danger', type: 'button',
          onclick: () => formDialog(t('totpDisable'), [
            h('p', { class: 'muted' }, t('totpDisableHint')),
            field(t('password'), input('password', { type: 'password', required: true, autocomplete: 'current-password' })),
            field(t('code'), input('code', { required: true, autocomplete: 'one-time-code', maxlength: 16 })),
          ], {
            submit: t('totpDisable'), danger: true,
            onSubmit: async (v) => { me = (await api('POST', 'me/totp/off', v)).user; accountView(); },
          }),
        }, t('totpDisable'))))
    : h('div', { class: 'stack' }, h('p', { class: 'muted' }, t('totpOff')), enrollPanel(() => accountView()));

  shell('account',
    h('div', { class: 'page-head' }, h('div', {}, h('h1', {}, t('myAccount')),
      h('p', { class: 'muted lead' }, `${me.name} · ${me.username} · ${t(`role_${me.role}`)}`))),
    h('div', { class: 'columns' },
      h('div', {},
        h('section', { class: 'card' }, h('h2', {}, t('contactTitle')), h('p', { class: 'muted small' }, t('contactHint')), contact)),
      h('div', {},
        h('section', { class: 'card' }, h('h2', {}, t('totpTitle')), totp),
        h('section', { class: 'card' },
          h('h2', {}, t('password')),
          h('div', { class: 'row' },
            h('button', { class: 'btn', type: 'button', onclick: passwordDialog }, t('changePassword')),
            h('button', {
              class: 'btn text', type: 'button',
              onclick: () => { setLang(lang === 'sr' ? 'en' : 'sr'); accountView(); },
            }, t('language')))),
        sessionsCard(sessions))));
}

/// "Firefox, Windows" out of a browser's own description.
function browserName(agent) {
  const find = (list) => (list.find(([re]) => re.test(agent)) || [])[1];
  const browser = find([[/Edg/, 'Edge'], [/OPR\//, 'Opera'], [/Firefox|FxiOS/, 'Firefox'],
    [/SamsungBrowser/, 'Samsung Internet'], [/Chrome|CriOS/, 'Chrome'], [/Safari/, 'Safari']]);
  const system = find([[/iPhone|iPad/, 'iOS'], [/Android/, 'Android'], [/Windows/, 'Windows'],
    [/Mac OS/, 'macOS'], [/CrOS/, 'ChromeOS'], [/Linux/, 'Linux']]);
  return [browser, system].filter(Boolean).join(', ') || t('sessionUnknown');
}

function sessionsCard(sessions) {
  const end = async (path) => {
    try { await api('DELETE', path); toast(t('saved')); accountView(); } catch (e) { toast(errorText(e)); }
  };
  return h('section', { class: 'card' },
    h('h2', {}, t('sessionsTitle')),
    h('p', { class: 'muted small' }, t('sessionsHint')),
    h('ul', { class: 'log' }, sessions.map((s) => h('li', {},
      h('div', { class: 'what' },
        h('div', {}, browserName(s.agent), s.current ? h('span', { class: 'muted' }, ` (${t('sessionThis')})`) : null),
        h('div', { class: 'muted small' }, [t('sessionUsed', { time: fmtDateTime(s.lastUsed) }), s.address].filter(Boolean).join(' · '))),
      s.current ? null : h('button', {
        class: 'btn text danger', type: 'button', 'aria-label': `${t('signOut')}: ${browserName(s.agent)}`,
        onclick: () => end(`me/sessions/${s.id}`),
      }, t('signOut'))))),
    sessions.length > 1
      ? h('div', { class: 'actions' }, h('button', { class: 'btn', type: 'button', onclick: () => end('me/sessions') }, t('sessionsEnd')))
      : null);
}

// ---------------------------------------------------------------- settings

function check(name, label, checked) {
  return h('label', { class: 'check' }, h('input', { type: 'checkbox', name, checked }), h('span', {}, label));
}

async function settingsView() {
  shell('settings', h('p', { class: 'muted' }, t('loading')));
  let st;
  let users;
  let backups;
  try {
    [st, { users }, backups] = await Promise.all([api('GET', 'settings'), api('GET', 'users'), api('GET', 'backups')]);
  } catch (e) {
    return shell('settings', h('p', { class: 'error' }, errorText(e)));
  }
  const a = st.alerts;
  const active = users.filter((u) => !u.disabled);
  // The rotation: chosen people in order, then everyone else.
  let order = [
    ...a.rotation.map((id) => active.find((u) => u.id === id)).filter(Boolean),
    ...active.filter((u) => !a.rotation.includes(u.id)),
  ];
  const chosen = new Set(a.rotation);
  const rotationList = h('ul', { class: 'log' });
  const drawRotation = () => clear(rotationList, order.map((u, i) => h('li', {},
    h('label', { class: 'check what' },
      h('input', {
        type: 'checkbox', checked: chosen.has(u.id),
        onchange: (ev) => { if (ev.target.checked) chosen.add(u.id); else chosen.delete(u.id); },
      }),
      h('span', {}, u.name,
        h('span', { class: 'muted small' }, ` · ${[u.email, u.telegram ? 'Telegram' : null].filter(Boolean).join(', ') || t('noContact')}`))),
    h('button', {
      class: 'btn text move', type: 'button', disabled: i === 0, 'aria-label': t('moveUp', { name: u.name }),
      onclick: () => { [order[i - 1], order[i]] = [order[i], order[i - 1]]; drawRotation(); },
    }, '↑'),
    h('button', {
      class: 'btn text move', type: 'button', disabled: i === order.length - 1, 'aria-label': t('moveDown', { name: u.name }),
      onclick: () => { [order[i + 1], order[i]] = [order[i], order[i + 1]]; drawRotation(); },
    }, '↓'))));
  drawRotation();

  const num = (name, value, min, max) => input(name, { type: 'number', min, max, step: 1, value, required: true });
  const error = h('p', { class: 'error', role: 'alert' });
  const form = h('form', { class: 'stack' },
    h('div', { class: 'columns' },
      h('div', {},
        h('section', { class: 'card stack' },
          h('h2', {}, t('alertsTitle')),
          check('enabled', t('alertsEnabled'), a.enabled),
          h('p', { class: 'muted small' }, t('alertsRules')),
          h('div', { class: 'two' },
            field(t('downMinutes'), num('downMinutes', a.downMinutes, 2, 1440)),
            field(t('escalateMinutes'), num('escalateMinutes', a.escalateMinutes, 5, 1440))),
          check('attention', t('attentionAlerts'), a.attention),
          field(t('attentionHours'), num('attentionHours', a.attentionHours, 1, 720)),
          h('h3', {}, t('quietTitle')),
          h('div', { class: 'two' },
            field(t('quietFrom'), num('quietFrom', a.quietFrom, 0, 23)),
            field(t('quietTo'), num('quietTo', a.quietTo, 0, 23)))),
        h('section', { class: 'card stack' },
          h('h2', {}, t('rotationTitle')),
          h('p', { class: 'muted small' }, t('rotationHint')),
          rotationList,
          h('div', { class: 'two' },
            field(t('rotationStart'), input('rotationStart', { type: 'date', value: a.rotationStart ?? '' })),
            field(t('rotationDays'), num('rotationDays', a.rotationDays, 1, 31))))),
      h('div', {},
        h('section', { class: 'card stack' },
          h('h2', {}, t('channelsTitle')),
          h('p', { class: 'muted small' }, t('channelsHint')),
          h('div', { class: 'two' },
            field(t('smtpHost'), input('smtpHost', { value: a.smtpHost, autocomplete: 'off' })),
            field(t('smtpPort'), num('smtpPort', a.smtpPort, 1, 65535))),
          check('smtpSsl', t('smtpSsl'), a.smtpSsl),
          field(t('smtpUser'), input('smtpUser', { value: a.smtpUser, autocomplete: 'off' })),
          field(t('smtpPassword'), input('smtpPassword', {
            type: 'password', autocomplete: 'new-password', placeholder: a.smtpPasswordSet ? t('secretKeep') : '',
          })),
          a.smtpPasswordSet ? check('smtpPasswordClear', t('clearSecret'), false) : null,
          field(t('smtpFrom'), input('smtpFrom', { value: a.smtpFrom, autocomplete: 'off' })),
          field(t('telegramToken'), input('telegramToken', {
            type: 'password', autocomplete: 'off', placeholder: a.telegramSet ? t('secretKeep') : '',
          })),
          a.telegramSet ? check('telegramClear', t('clearSecret'), false) : null),
        h('section', { class: 'card stack' },
          h('h2', {}, t('securityTitle')),
          check('totpForAdmins', t('totpForAdmins'), st.totpForAdmins),
          check('totpForAll', t('totpForAll'), st.totpForAll)))),
    error,
    h('div', { class: 'actions' },
      h('button', {
        class: 'btn', type: 'button',
        onclick: async () => {
          try { await api('POST', 'me/test'); toast(t('testSent')); } catch (e) { toast(errorText(e)); }
        },
      }, t('sendTest')),
      h('button', { class: 'btn primary', type: 'submit' }, t('save'))));
  form.addEventListener('submit', async (ev) => {
    ev.preventDefault();
    error.textContent = '';
    const v = formValues(form);
    if (!v.smtpPassword) delete v.smtpPassword;
    if (!v.telegramToken) delete v.telegramToken;
    v.rotation = order.filter((u) => chosen.has(u.id)).map((u) => u.id);
    v.rotationStart = v.rotationStart || null;
    try {
      await api('PUT', 'settings', v);
      toast(t('saved'));
      settingsView();
    } catch (e) { error.textContent = errorText(e); }
  });
  shell('settings', h('div', { class: 'page-head' }, h('h1', {}, t('navSettings'))), form, backupCard(backups));
}

// ---------------------------------------------------------------- backups

function backupCard(b) {
  const change = (off) => formDialog(t(off ? 'backupTurnOff' : 'backupPasswordTitle'), [
    h('p', { class: 'muted' }, t(off ? 'backupOffHint' : 'backupPasswordHint')),
    off ? null : field(t('backupPassword'), input('password', { type: 'password', required: true, minlength: 12, autocomplete: 'new-password' })),
    field(t('accountPassword'), input('account', { type: 'password', required: true, autocomplete: 'current-password' })),
  ], {
    submit: t(off ? 'backupTurnOff' : 'save'), danger: off,
    onSubmit: async (v) => {
      await api('PUT', 'backups/password', { account: v.account, password: off ? '' : v.password });
      toast(t('saved'));
      settingsView();
    },
  });
  return h('section', { class: 'card stack spaced' },
    h('h2', {}, t('backupsTitle')),
    h('p', { class: 'muted small' }, t('backupsHint', { n: b.kept })),
    h('div', { class: 'row' },
      h('button', { class: b.on ? 'btn' : 'btn primary', type: 'button', onclick: () => change(false) },
        t(b.on ? 'backupChange' : 'backupTurnOn')),
      b.on ? h('button', {
        class: 'btn', type: 'button',
        onclick: async (ev) => {
          ev.currentTarget.disabled = true;
          try { await api('POST', 'backups'); toast(t('backupMade')); settingsView(); } catch (e) { toast(errorText(e)); }
        },
      }, icon('backup'), t('backupNow')) : null,
      b.on ? h('button', { class: 'btn text danger', type: 'button', onclick: () => change(true) }, t('backupTurnOff')) : null),
    b.files.length
      ? h('ul', { class: 'log' }, b.files.map((f) => h('li', {},
        h('div', { class: 'what' }, f.name, h('div', { class: 'muted small' }, `${Math.max(1, Math.round(f.size / 1024))} KB`)),
        h('a', { class: 'btn text', href: `/api/backups/${f.name}`, download: f.name }, t('backupDownload')))))
      : h('p', { class: 'muted' }, t('backupsNone')));
}
