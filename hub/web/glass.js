// The bent edge of real glass: what lies behind a panel is refracted near
// its rim. Chromium can do it (an SVG filter as a backdrop); elsewhere the
// stylesheet's plain frosted glass stays.
const NS = 'http://www.w3.org/2000/svg';
const canBend = !!window.chrome && CSS.supports('backdrop-filter', 'url(#a)')
  && !matchMedia('(prefers-reduced-transparency: reduce)').matches;
const SELECTOR = '.topbar, .card, .home-card, .wall-tile';
// Bending is dear without a graphics card: large panels, and any past this
// many, stay frosted so that scrolling keeps up.
const MOST = 24;
const LARGEST = 200000;
const RIM = 22;
const BEND = 60;

const made = new Map();
let defs;

/// A picture whose red and green say how far each point is moved.
function map(w, hgt, r) {
  // Half size is enough: the rim is smooth.
  const cw = Math.ceil(w / 2);
  const ch = Math.ceil(hgt / 2);
  const canvas = document.createElement('canvas');
  canvas.width = cw;
  canvas.height = ch;
  const ctx = canvas.getContext('2d');
  const img = ctx.createImageData(cw, ch);
  for (let y = 0; y < ch; y += 1) {
    for (let x = 0; x < cw; x += 1) {
      // The distance to the edge of the rounded box, and its direction.
      const px = x * 2 + 1 - w / 2;
      const py = y * 2 + 1 - hgt / 2;
      const qx = Math.abs(px) - w / 2 + r;
      const qy = Math.abs(py) - hgt / 2 + r;
      let nx = 0;
      let ny = 0;
      let inside;
      if (qx > 0 && qy > 0) {
        const len = Math.hypot(qx, qy) || 1;
        inside = r - len;
        nx = qx / len;
        ny = qy / len;
      } else if (qx > qy) { inside = r - qx; nx = 1; } else { inside = r - qy; ny = 1; }
      const k = inside >= RIM || inside < 0 ? 0 : (1 - inside / RIM) ** 2;
      const i = (y * cw + x) * 4;
      img.data[i] = 128 - Math.sign(px) * nx * k * 127;
      img.data[i + 1] = 128 - Math.sign(py) * ny * k * 127;
      img.data[i + 2] = 128;
      img.data[i + 3] = 255;
    }
  }
  ctx.putImageData(img, 0, 0);
  return canvas.toDataURL();
}

function node(name, attrs, parent) {
  const el = document.createElementNS(NS, name);
  for (const [k, v] of Object.entries(attrs)) el.setAttribute(k, v);
  parent.append(el);
  return el;
}

/// One filter per size: homes on a grid share theirs.
function lens(w, hgt, r) {
  const key = `${w}x${hgt}x${r}`;
  if (made.has(key)) return made.get(key);
  // Sizes seen while a window is dragged are not kept for ever.
  if (made.size > 60) { made.clear(); defs.replaceChildren(); }
  const id = `lens-${key}`;
  const f = node('filter', {
    id, x: 0, y: 0, width: w, height: hgt, filterUnits: 'userSpaceOnUse', 'color-interpolation-filters': 'sRGB',
  }, defs);
  node('feImage', { href: map(w, hgt, r), x: 0, y: 0, width: w, height: hgt, preserveAspectRatio: 'none', result: 'map' }, f);
  node('feDisplacementMap', { in: 'SourceGraphic', in2: 'map', scale: BEND, xChannelSelector: 'R', yChannelSelector: 'G' }, f);
  const value = `url(#${id})`;
  made.set(key, value);
  return value;
}

if (canBend) {
  const svg = node('svg', { width: 0, height: 0, 'aria-hidden': 'true', class: 'lenses' }, document.body);
  defs = node('defs', {}, svg);
  const shape = (el) => {
    const w = Math.round(el.offsetWidth);
    const hgt = Math.round(el.offsetHeight);
    if (!w || !hgt || w * hgt > LARGEST) return el.style.removeProperty('--lens');
    const r = Math.min(parseFloat(getComputedStyle(el).borderTopLeftRadius) || 0, w / 2, hgt / 2);
    el.style.setProperty('--lens', lens(w, hgt, Math.round(r)));
  };
  const sizes = new ResizeObserver((all) => all.forEach((e) => shape(e.target)));
  let queued = false;
  const look = () => {
    queued = false;
    sizes.disconnect();
    [...document.querySelectorAll(SELECTOR)].slice(0, MOST).forEach((el) => sizes.observe(el));
  };
  new MutationObserver((changes) => {
    if (queued || changes.every((c) => svg.contains(c.target))) return;
    queued = true;
    requestAnimationFrame(look);
  }).observe(document.body, { childList: true, subtree: true });
  look();
}
