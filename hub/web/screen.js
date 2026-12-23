// The office wall screen: every home at a glance, all day and night.
// Homes that need someone are tiles; fine ones are a quiet strip.
import { h, clear, icon, api, ApiError } from './dom.js';
import { t, locale, fmtDateTime } from './i18n.js';
import { levelOf, levelText, reasonLines } from './homes.js';

const root = document.getElementById('screen');
let data = null;
let lastOk = null;
let failing = false;
let pollMs = 15000;

// ---------------------------------------------------------------- pairing

async function pairing() {
  let code = null;
  try {
    const s = await api('GET', 'screen/status');
    if (s.paired) return start();
    code = s.code ?? (await api('POST', 'screen/pair')).code;
  } catch {
    // shown below; tried again shortly
  }
  clear(root, h('div', { class: 'pair' },
    icon('tv', 'big'),
    h('h1', {}, t('screenPairTitle')),
    code ? h('div', { class: 'code', 'aria-label': code.split('').join(' ') }, `${code.slice(0, 3)} ${code.slice(3)}`) : h('p', {}, t('error_offline')),
    h('p', {}, t('screenPairHint'))));
  setTimeout(pairing, 3000);
}

// ---------------------------------------------------------------- the wall

function clock() {
  const now = new Date();
  return h('div', { class: 'wall-clock' },
    h('div', { class: 'time' }, now.toLocaleTimeString(locale(), { hour: '2-digit', minute: '2-digit' })),
    h('div', { class: 'date' }, now.toLocaleDateString(locale(), { weekday: 'long', day: 'numeric', month: 'long' })));
}

function render() {
  if (!data) return;
  const homes = data.homes;
  const count = (l) => homes.filter((x) => levelOf(x) === l).length;
  const needing = homes.filter((x) => levelOf(x) !== 'ok' || x.overdue);
  const fine = homes.filter((x) => levelOf(x) === 'ok' && !x.overdue);
  const overdue = homes.filter((x) => x.overdue).length;
  const late = homes.reduce((n, x) => n + x.tickets.late, 0);
  const pollAge = data.lastPoll ? Date.now() - new Date(data.lastPoll) : 0;
  const stale = failing || data.offlineSince || pollAge > Math.max(3 * data.pollSeconds * 1000, 10 * 60000);

  const counts = h('div', { class: 'wall-counts' },
    count('down') ? h('span', { class: 'count down' }, icon('down'), `${levelText('down')}: ${count('down')}`) : null,
    count('attention') ? h('span', { class: 'count attention' }, icon('attention'), `${levelText('attention')}: ${count('attention')}`) : null,
    h('span', { class: 'count ok' }, icon('ok'), `${levelText('ok')}: ${count('ok')}`),
    late ? h('span', { class: 'count down' }, icon('build'), t('screenLate', { n: late })) : null,
    overdue ? h('span', { class: 'count money' }, icon('money'), t('summaryOverdue', { n: overdue })) : null);

  let body;
  if (!homes.length) {
    body = h('div', { class: 'wall-calm' }, h('p', {}, t('screenNoHomes')));
  } else if (!needing.length) {
    body = h('div', { class: 'wall-calm' },
      icon('ok'),
      h('h1', {}, t('screenAllOk')),
      h('p', {}, t('screenAllOkSub', { n: homes.length, time: fmtDateTime(data.lastPoll) })));
  } else {
    body = [
      h('div', { class: `wall-grid ${needing.length === 1 ? 'one' : needing.length <= 2 ? 'few' : needing.length <= 6 ? 'some' : ''}` }, needing.map((home) => {
        const level = levelOf(home);
        return h('article', { class: `wall-tile ${level}` },
          h('div', { class: 'top' },
            icon(level === 'ok' ? 'money' : level),
            h('span', { class: 'level' }, level === 'ok' ? t('overdue') : levelText(level)),
            home.health?.levelSince && level !== 'ok'
              ? h('span', { class: 'since' }, t('since', { time: fmtDateTime(home.health.levelSince) }))
              : null),
          h('div', { class: 'name' }, home.name),
          home.client ? h('div', { class: 'client' }, home.client) : null,
          home.alert ? h('div', { class: `ack${home.alert.ackByName ? '' : ' nobody'}` },
            home.alert.ackByName ? t('screenTaken', { name: home.alert.ackByName }) : t('screenNobody')) : null,
          level === 'ok' ? null : reasonLines(home, { max: 4, names: true }));
      })),
      fine.length
        ? h('div', { class: 'wall-ok' },
          h('span', { class: 'label' }, icon('ok'), t('screenOkStrip')),
          fine.map((x) => h('span', { class: 'pill' }, x.name)))
        : null,
    ];
  }

  clear(root, h('div', { class: 'wall' },
    h('header', { class: 'wall-head' },
      h('div', { class: 'stack' }, h('div', { class: 'hub' }, data.hub), counts),
      clock()),
    stale ? h('div', { class: 'wall-stale', role: 'alert' }, data.offlineSince && !failing
      ? t('hubOffline', { time: fmtDateTime(data.offlineSince) })
      : t('screenStale', { time: fmtDateTime(lastOk) })) : null,
    body),
    fullscreenButton());
  fit();
  drift();
}

/// Many homes at once: tiles go compact, and what still does not fit is
/// counted on a last tile instead of being cut off.
function fit() {
  const grid = root.querySelector('.wall-grid');
  if (!grid) return;
  const over = () => grid.scrollHeight > grid.clientHeight + 2;
  if (!over()) return;
  grid.className = 'wall-grid dense';
  const tiles = [...grid.children];
  let hidden = 0;
  while (over() && tiles.length > 1) {
    tiles.pop().remove();
    hidden += 1;
    grid.querySelector('.wall-more')?.remove();
    grid.append(h('article', { class: 'wall-tile wall-more' },
      h('div', { class: 'name' }, t('screenMore', { n: hidden }))));
  }
}

async function refresh() {
  try {
    data = await api('GET', 'overview');
    lastOk = new Date().toISOString();
    failing = false;
    document.title = data.hub;
  } catch (e) {
    if (e instanceof ApiError && e.status === 401) {
      data = null;
      return pairing();
    }
    failing = true;
  }
  render();
  setTimeout(refresh, pollMs);
}

function start() {
  refresh();
  // The clock moves every minute even when nothing else does.
  setInterval(render, 30000);
  keepAwake();
}

// ---------------------------------------------------------------- 24/7 care

/// A few pixels of drift each minute, against burn-in.
let step = 0;
function drift() {
  if (matchMedia('(prefers-reduced-motion: reduce)').matches) return;
  const wall = root.querySelector('.wall');
  if (!wall) return;
  step = Math.floor(Date.now() / 60000) % 8;
  const x = [0, 3, 6, 3, 0, -3, -6, -3][step];
  const y = [0, 2, 0, -2, 0, 2, 0, -2][step];
  wall.style.transform = `translate(${x}px, ${y}px)`;
}

/// Keeps the display on (needs https or localhost; otherwise the screen's
/// own power settings decide).
async function keepAwake() {
  const request = async () => {
    try { await navigator.wakeLock?.request('screen'); } catch { /* not allowed here */ }
  };
  await request();
  document.addEventListener('visibilitychange', () => {
    if (document.visibilityState === 'visible') request();
  });
}

function fullscreenButton() {
  if (!document.fullscreenEnabled || document.fullscreenElement) return null;
  return h('button', {
    class: 'btn wall-fs', type: 'button',
    onclick: () => document.documentElement.requestFullscreen().catch(() => {}),
  }, icon('fullscreen'), t('screenFullscreen'));
}

// The pointer (and the full-screen button) show only while the mouse moves.
let pointerTimer;
document.addEventListener('pointermove', () => {
  document.body.classList.add('pointer');
  clearTimeout(pointerTimer);
  pointerTimer = setTimeout(() => document.body.classList.remove('pointer'), 4000);
});
document.addEventListener('fullscreenchange', render);

pairing();
