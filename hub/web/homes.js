// What both the staff app and the wall screen say about a home.
import { h, icon } from './dom.js';
import { t, locale, fmtDateTime, fmtAgo, fmtDate } from './i18n.js';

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

/// The reasons, one line each: what a technician needs to know first.
/// [max] keeps a tile short; the rest is counted.
export function reasonLines(home, { max = 99, names = true, money = true } = {}) {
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
    if (x.unavailable.length) {
      out.push(['device', 'warn', t('unavailable', { n: x.unavailable.length }) + list(x.unavailable)]);
    }
    if (x.lowBatteries.length) {
      out.push(['battery', 'warn', t('lowBatteries', { n: x.lowBatteries.length }) + list(x.lowBatteries)]);
    }
    if (x.backupOld) {
      out.push(['backup', 'warn', x.backupKnown && x.lastBackup
        ? t('backupOld', { time: fmtAgo(x.lastBackup) })
        : t('backupNone')]);
    }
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
  if (charges > 0) lines.push('', t('reportCharges', { amount: money(charges) }));
  if (c.monthlyFee > 0 && c.paidUntil) {
    lines.push('', t('reportSubscription', { fee: money(c.monthlyFee), date: fmtDate(c.paidUntil) }));
  }
  lines.push('', installer);
  return lines.join('\n');
}

/// Remote actions are logged as `domain.service`; shown in words.
export function entryText(e) {
  const remote = {
    'backup.create_automatic': 'backup',
    'update.install': 'updates',
    'homeassistant.restart': 'restart',
  }[e.text];
  return e.kind === 'remote' && remote ? t(`remoteText_${remote}`) : e.text;
}
