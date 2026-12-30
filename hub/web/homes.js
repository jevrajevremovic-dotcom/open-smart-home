// What both the staff app and the wall screen say about a home.
import { h, icon } from './dom.js';
import { t, locale, fmtDateTime, fmtAgo, fmtDate, fmtPercent, fmtMinutes } from './i18n.js';
import { toast } from './ui.js';

export function levelOf(home) {
  return home.health ? home.health.level : 'unknown';
}

export function levelText(level) {
  return {
    ok: t('levelOk'),
    attention: t('levelAttention'),
    down: t('levelDown'),
    unknown: t('levelUnknown'),
  }[level];
}

export function statusPill(home) {
  const level = levelOf(home);
  return h('span', { class: `status ${level}` }, icon(level), levelText(level));
}

/// The faults somebody of the firm knows about; they do not make the home
/// yellow, but it is not true either that everything works.
export function knownLabels(home) {
  const x = home.health;
  if (!x || x.failure) return [];
  return x.knownLabels ?? x.faults.filter((f) => x.known[f.key]).map((f) => f.label);
}

/// The reasons, one line each: what a technician needs to know first.
/// [max] keeps a tile short; the rest is counted. Without [faults] when the
/// devices are listed one by one beside it.
export function reasonLines(home, { max = 99, names = true, money = true, client = false, faults = true } = {}) {
  const x = home.health;
  const out = [];
  const list = (items) => {
    if (!names || !items.length) return '';
    const shown = items.slice(0, 3).join(', ');
    return items.length > 3 ? ` (${shown}, +${items.length - 3})` : ` (${shown})`;
  };
  if (!x) {
    out.push(['unknown', '', t('levelUnknown')]);
  } else if (x.failure) {
    out.push(['down', 'bad', t(`failure_${x.failure}`)]);
    out.push(['unknown', '', x.lastOk ? t('lastSeen', { time: fmtDateTime(x.lastOk) }) : t('neverSeen')]);
  } else {
    if (faults && x.openUnavailable.length) {
      out.push(['device', 'warn', t('unavailable', { n: x.openUnavailable.length }) + list(x.openUnavailable)]);
    }
    if (faults && x.openLowBatteries.length) {
      out.push(['battery', 'warn', t('lowBatteries', { n: x.openLowBatteries.length }) + list(x.openLowBatteries)]);
    }
    if (x.backupOld) {
      out.push(['backup', 'warn', x.backupKnown && x.lastBackup
        ? t('backupOld', { time: fmtAgo(x.lastBackup) })
        : t('backupNone')]);
    }
    const known = faults ? knownLabels(home) : [];
    if (known.length) out.push(['ok', '', t(client ? 'knownClient' : 'known', { n: known.length }) + list(known)]);
    if (x.updates.length) {
      out.push(['update', '', t('updatesWaiting', { n: x.updates.length }) + list(x.updates)]);
    }
  }
  if (money && home.overdue) out.push(['money', 'bad', t('overdue')]);
  return h('ul', { class: 'lines' }, out.slice(0, max).map(([i, cls, text]) =>
    h('li', { class: cls }, icon(i), h('span', {}, text))));
}

/// The plain-text monthly report for the client.
export function reportText(home, month, installer) {
  const c = home.contract;
  const x = home.health;
  const monthName = month.toLocaleDateString(locale(), { month: 'long', year: 'numeric' });
  const inMonth = home.entries.filter((e) => {
    const d = new Date(e.at);
    return d.getFullYear() === month.getFullYear() && d.getMonth() === month.getMonth();
  }).sort((a, b) => new Date(a.at) - new Date(b.at));
  const money = (v) => `${new Intl.NumberFormat(locale(), { maximumFractionDigits: 0 }).format(v)} ${c.currency}`;
  const charges = inMonth.reduce((s, e) => s + (e.charge || 0), 0);
  const lines = [t('reportHead', { home: home.name, month: monthName })];
  if (c.client) lines.push(t('reportFor', { client: c.client }));
  lines.push('', t('reportState'));
  if (!x || x.failure) {
    lines.push(`- ${levelText(levelOf(home))}`);
  } else {
    lines.push(`- ${x.unavailable.length ? t('unavailable', { n: x.unavailable.length }) + ` (${x.unavailable.join(', ')})` : t('allDevicesOk')}`);
    if (x.lowBatteries.length) lines.push(`- ${t('lowBatteries', { n: x.lowBatteries.length })} (${x.lowBatteries.join(', ')})`);
    lines.push(`- ${x.backupKnown && x.lastBackup ? t('backupLast', { time: fmtDateTime(x.lastBackup) }) : t('backupNone')}`);
    if (x.updates.length) lines.push(`- ${t('updatesWaiting', { n: x.updates.length })}`);
    if (x.haVersion) lines.push(`- ${t('haVersion', { v: x.haVersion })}`);
  }
  lines.push('', t('reportDone'));
  if (!inMonth.length) lines.push(`- ${t('reportNothing')}`);
  for (const e of inMonth) {
    lines.push(`- ${fmtDate(e.at)} · ${t(`kind_${e.kind}`)}: ${entryText(e)}${e.charge ? ` (${money(e.charge)})` : ''}`);
  }
  const key = `${month.getFullYear()}-${String(month.getMonth() + 1).padStart(2, '0')}`;
  const up = home.availability?.months.find((m) => m.month === key);
  if (up?.percent != null) {
    lines.push('', t('reportAvailability', { percent: fmtPercent(up.percent) })
      + (up.outages ? ` ${t('availabilitySum', { n: up.outages, time: fmtMinutes(up.downMinutes) })}` : ''));
  }
  // Staff have `ticketList`, the client `tickets`; internal ones stay inside.
  const solved = (home.ticketList ?? home.tickets).filter((x) => {
    const d = x.doneAt && new Date(x.doneAt);
    return d && x.public !== false && d.getFullYear() === month.getFullYear() && d.getMonth() === month.getMonth();
  });
  if (solved.length) {
    lines.push('', t('reportTickets'));
    for (const x of solved) lines.push(`- #${x.number} ${ticketTitle(x)} (${fmtDate(x.doneAt)})`);
  }
  if (charges > 0) lines.push('', t('reportCharges', { amount: money(charges) }));
  if (c.monthlyFee > 0 && c.paidUntil) {
    lines.push('', t('reportSubscription', { fee: money(c.monthlyFee), date: fmtDate(c.paidUntil) }));
  }
  lines.push('', installer);
  return lines.join('\n');
}

/// Remote actions are logged as `domain.service`; shown in words.
export function entryText(e) {
  // `maintenance|<update>|…`, written by the hub itself.
  if (e.kind === 'remote' && e.text.split('|')[0] === 'maintenance') {
    const done = e.text.split('|').slice(1);
    return done.length ? t('entryMaintenanceUpdates', { list: done.join(', ') }) : t('entryMaintenance');
  }
  const remote = {
    'backup.create_automatic': 'backup',
    'update.install': 'updates',
    'homeassistant.restart': 'restart',
  }[e.text];
  return e.kind === 'remote' && remote ? t(`remoteText_${remote}`) : e.text;
}

/// The monthly report, to read, copy or keep as a file.
export function reportCard(home, hubName, title = t('reportTitle')) {
  const now = new Date();
  const months = [0, 1, 2].map((i) => new Date(now.getFullYear(), now.getMonth() - i, 1));
  const select = h('select', { 'aria-label': t('reportMonth') }, months.map((m, i) =>
    h('option', { value: String(i) }, m.toLocaleDateString(locale(), { month: 'long', year: 'numeric' }))));
  const pre = h('pre', { class: 'report' });
  const render = () => { pre.textContent = reportText(home, months[Number(select.value)], hubName); };
  select.addEventListener('change', render);
  render();
  return h('section', { class: 'card' },
    h('h2', {}, title),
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
}

/// The words for a ticket the hub opened itself.
export function ticketTitle(x) {
  return x.source === 'auto' ? t('ticketAuto') : x.title;
}

/// How much of the time the home answered: the number, a strip of 30 days,
/// and the outages in words.
export function availabilityCard(a) {
  const last = a.last30;
  const known = last.percent != null;
  const kind = (d) => (d.percent == null ? 'none' : d.percent === 100 ? 'ok' : d.percent >= 99 ? 'some' : 'bad');
  const dayText = (d) => `${fmtDate(d.day)}: ${d.percent == null ? t('availabilityNone') : `${fmtPercent(d.percent)}${d.downMinutes ? `, ${t('availabilityDown', { time: fmtMinutes(d.downMinutes) })}` : ''}`}`;
  return h('section', { class: 'card stack' },
    h('h2', {}, t('availabilityTitle')),
    known ? h('p', { class: 'big-number' }, fmtPercent(last.percent)) : h('p', { class: 'muted' }, t('availabilityWait')),
    known ? h('p', { class: 'muted' }, last.outages
      ? t('availabilitySum', { n: last.outages, time: fmtMinutes(last.downMinutes) })
      : t('availabilityNoOutage')) : null,
    h('div', { class: 'days', role: 'img', 'aria-label': t('availabilityStrip') },
      a.days.map((d) => h('span', { class: `day ${kind(d)}`, title: dayText(d) }))),
    h('div', { class: 'row muted small' },
      h('span', {}, fmtDate(a.days[0].day)), h('span', { class: 'spacer' }), h('span', {}, t('today'))),
    a.recent.length ? h('details', {},
      h('summary', {}, t('outagesTitle')),
      h('ul', { class: 'log' }, a.recent.map((o) => h('li', {}, h('div', { class: 'what' },
        o.to
          ? `${fmtDateTime(o.from)} · ${fmtMinutes(Math.ceil((new Date(o.to) - new Date(o.from)) / 60000))}`
          : t('outageNow', { time: fmtDateTime(o.from) })))))) : null,
    a.since ? h('p', { class: 'muted small' }, t('availabilitySince', { date: fmtDate(a.since) })) : null);
}
