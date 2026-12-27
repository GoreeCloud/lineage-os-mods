// The GoreeCloud boot animation. Every number comes from the official logo.svg (1024 x 1024).
// at(t) gives the picture at t seconds: 0 to 1.8 build, 1.8 to 4.2 loop, 4.2 to 5.0 ending.
const clamp = (x) => Math.max(0, Math.min(1, x));
const span = (t, a, b) => clamp((t - a) / (b - a));
const out = (x) => 1 - Math.pow(1 - x, 3);
const both = (x) => x < .5 ? 4 * x * x * x : 1 - Math.pow(-2 * x + 2, 3) / 2;
const back = (x) => Math.max(0, 1 + 2.2 * Math.pow(x - 1, 3) + 1.2 * Math.pow(x - 1, 2));
const LOOP0 = 1.8, LOOP1 = 4.2, END = 5;
function at(t) {
  const field = back(span(t, 0, .45)), disc = 84 * back(span(t, .15, .55)), hole = 26 * out(span(t, .4, .7));
  const arm = 316 * both(span(t, .45, .95)), ring = both(span(t, .8, 1.65));
  const u = t < LOOP0 || t >= LOOP1 ? -1 : (t - LOOP0) / (LOOP1 - LOOP0);
  let lx = 512, ly = 512, on = 0, trail = 0, turn = 0;
  if (u >= 0) {
    on = Math.min(clamp(u / .05), clamp((1 - u) / .05));
    if (u < .2) lx = 512 + 249 * both(u / .2);
    else if (u < .82) { const a = both((u - .2) / .62) * 2 * Math.PI; lx = 512 + 249 * Math.cos(a); ly = 512 + 249 * Math.sin(a); turn = a * 180 / Math.PI; trail = .16 * Math.min(1, (u - .2) / .12, (.82 - u) / .12); }
    else lx = 512 + 249 * (1 - both((u - .82) / .18));
  }
  const e = span(t, LOOP1, END), size = 1 + .05 * Math.sin(Math.PI * clamp(e / .5)), show = 1 - span(t, 4.75, END);
  return { field, disc, hole, arm, ring, lx, ly, on, trail, turn, size, show };
}
function svg(t, tile) {
  const s = at(t), g = (k, x) => `<g transform="translate(512 512) scale(${k}) translate(-512 -512)">${x}</g>`;
  const logo = `<circle cx="512" cy="512" r="249" fill="none" stroke="#3B82F6" stroke-width="134" pathLength="1" stroke-dasharray="${s.ring >= 1 ? '2 0' : s.ring + ' 2'}" stroke-opacity="${s.ring > .001 ? 1 : 0}"/>`
    + `<circle cx="512" cy="512" r="249" fill="none" stroke="#F7FAFF" stroke-opacity=".34" stroke-width="44" stroke-linecap="round" pathLength="1" stroke-dasharray="${Math.max(s.trail, .0001)} 2" transform="rotate(${s.turn - s.trail * 360} 512 512)" opacity="${s.trail > .002 ? 1 : 0}"/>`
    + `<circle cx="512" cy="512" r="${s.disc}" fill="#3B82F6"/>` + (s.arm > .5 ? `<path d="M512 462H${512 + s.arm}a50 50 0 0 1 0 100H512a50 50 0 0 1 0-100Z" fill="#174EA6"/>` : '')
    + `<circle cx="512" cy="512" r="${s.hole}" fill="#F7FAFF"/><circle cx="${s.lx}" cy="${s.ly}" r="24" fill="#F7FAFF" opacity="${s.on}"/>`;
  const f = tile ? g(s.field, `<rect width="1024" height="1024" rx="236" fill="#F7FAFF"/>`) : '';
  return `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024" width="100%" height="100%" style="overflow: visible"><g opacity="${s.show}">${g(s.size, f + logo)}</g></svg>`;
}
