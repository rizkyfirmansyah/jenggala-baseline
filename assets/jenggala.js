/* Jenggala baseline: draws every map, table and bar on the descriptive pages.
   It holds no figures of its own. Each .qmd page queries data/jenggala.sqlite when it is rendered and places the
   results in the page (see R/site_data.R); this file reads them from there.
   A part is drawn only when its element is on the page, so all pages share this file. */
{
const $ = id => document.getElementById(id);
const esc = s => String(s ?? '').replace(/[&<>"']/g, c => ({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));
const nf = new Intl.NumberFormat('en-US');
const num = (x, d = 0) => x == null || !isFinite(x) ? 'No data' : d ? x.toFixed(d) : nf.format(Math.round(x));
const pct = (x, d = 0) => x == null || !isFinite(x) ? 'No data' : (100 * x).toFixed(d) + '%';
const div = (a, b) => a == null || b == null || !b ? null : a / b;
const LAND = [['paddy', 'Paddy fields', 'var(--paddy)'], ['dry', 'Dryland farming', 'var(--dry)'], ['mixed', 'Mixed dryland farming', 'var(--mixed)']];
const FRAME = {timor: ['kupang', 'tts', 'ttu'], nagekeo: ['nagekeo'], takalar: ['takalar']};
const SHORT = {kupang: 'Kupang', tts: 'Timor Tengah Selatan', ttu: 'Timor Tengah Utara', nagekeo: 'Nagekeo', takalar: 'Takalar'};
const COLS = ['var(--c1)', 'var(--c2)', 'var(--c3)', 'var(--c4)', 'var(--c5)'];

/* measures: key, label, value, format, needs census? */
const M = [
  ['farmp', 'Farmland, share of area', a => div(a.farm, a.ha), pct],
  ['paddyp', 'Paddy fields, share of area', a => div(a.paddy, a.ha), pct],
  ['dryp', 'Dryland farming, share of area', a => div(a.dry, a.ha), pct],
  ['mixedp', 'Mixed dryland farming, share of area', a => div(a.mixed, a.ha), pct],
  ['fpc', 'Farmland per 100 residents (ha)', a => a.nopop ? null : div(a.farm * 100, a.pop), x => num(x, 0)],
  ['pop', 'Residents', a => a.nopop ? null : a.pop, x => num(x)],
  ['dens', 'Residents per km²', a => a.nopop ? null : div(a.pop * 100, a.ha), x => num(x)],
  ['y', 'Farmers aged 19–39', a => a.c?.y, x => num(x), 1],
  ['yw', 'Women among farmers aged 19–39', a => a.c && div(a.c.yw, a.c.y), pct, 1],
  ['gurem', 'Smallholder households (under 0.5 ha)', a => a.c && div(a.c.gurem, a.c.land), pct, 1],
  ['food', 'Farm households growing food crops', a => a.c && div(a.c.food, a.c.ahh), pct, 1],
  ['estate', 'Farm households with estate crops', a => a.c && div(a.c.estate, a.c.ahh), pct, 1],
  ['live', 'Farm households keeping livestock', a => a.c && div(a.c.live, a.c.ahh), pct, 1],
  ['fish', 'Farm households in fishery', a => a.c && div(a.c.fish, a.c.ahh), pct, 1]
];

const tip = document.createElement('div');
tip.className = 'jg-tip'; tip.hidden = true; document.body.append(tip);
const hover = (box, f) => {
  box.addEventListener('pointermove', e => {
    const t = e.target.closest('[data-i]'), h = t && f(t.dataset.i);
    if (!h) { tip.hidden = true; return; }
    tip.innerHTML = h; tip.hidden = false;
    tip.style.left = Math.min(e.clientX + 14, innerWidth - tip.offsetWidth - 8) + 'px';
    tip.style.top = Math.min(e.clientY + 14, innerHeight - tip.offsetHeight - 8) + 'px';
  });
  box.addEventListener('pointerleave', () => tip.hidden = true);
};
const landBar = (a, max = 1) => `<div class="bar" role="img" aria-label="${LAND.map(([k, l]) => l + ' ' + pct(a[k] / a.ha, 1)).join(', ')}">${LAND.map(([k, , c]) => `<i style="width:${100 * a[k] / a.ha / max}%;background:${c}"></i>`).join('')}</div>`;
const hbar = (l, v, max, t) => `<div class="hb"><span>${esc(l)}</span><span class="t"><i style="width:${100 * v / max}%"></i></span><b>${t}</b></div>`;

function start(D, G, T) {
  const V = new Map(D.villages.map(v => [v.id, v])), K = new Map(D.subdistricts.map(k => [k.id, k])), DI = new Map(D.districts.map(d => [d.id, d]));
  let S = new Map(D.sample.map(s => [s.id, s]));
  D.villages.forEach(v => { v.nopop = v.pop == null ? 1 : 0; });

  /* one map frame. o: ks districts shown, img farmland layer, fill(area) + level, dots, on, label */
  const map = (fr, o = {}) => {
    const g = G[fr], ks = o.ks || FRAME[fr];
    let vb = [0, 0, g.w, g.h];
    if (o.zoom) {
      const p = Object.keys(g.c).filter(i => ks.includes(V.get(i).d)).flatMap(i => [...g.v[i].matchAll(/([\d.-]+),([\d.-]+)/g)].map(m => [+m[1], +m[2]]));
      const xs = p.map(q => q[0]), ys = p.map(q => q[1]), mn = a => a.reduce((x, y) => Math.min(x, y)), mx = a => a.reduce((x, y) => Math.max(x, y));
      vb = [mn(xs) - 12, mn(ys) - 12, mx(xs) - mn(xs) + 24, mx(ys) - mn(ys) + 24];
    }
    const u = vb[2] / (o.px || 700), t = [];
    ks.forEach(k => t.push(`<path class="land" d="${g.d[k]}"/>`));
    const list = o.level === 'k' ? Object.entries(g.k).filter(([i]) => ks.includes(K.get(i).d)) : Object.entries(g.v).filter(([i]) => ks.includes(V.get(i).d));
    if (o.fill) list.forEach(([i, d]) => t.push(`<path class="vl hit${o.on === i ? ' on' : ''}" data-i="${i}" fill="${o.fill(i)}" d="${d}"/>`));
    if (o.img) { const id = 'clip-' + fr + '-' + ks.join('-') + (o.dots ? '-s' : ''); t.push(`<clipPath id="${id}">${ks.map(k => `<path d="${g.d[k]}"/>`).join('')}</clipPath><image clip-path="url(#${id})" href="assets/farmland_${fr}.png" x="0" y="0" width="${g.w}" height="${g.h}" preserveAspectRatio="none"/>`); }
    if (o.roads) t.push(`<clipPath id="clip-r">${ks.map(k => `<path d="${g.d[k]}"/>`).join('')}</clipPath><image clip-path="url(#clip-r)" href="assets/landslide_${fr}.png" x="0" y="0" width="${g.w}" height="${g.h}" preserveAspectRatio="none"/>`);
    if (!o.fill || o.level !== 'k') Object.entries(g.k).forEach(([i, d]) => ks.includes(K.get(i).d) && t.push(`<path class="kl" d="${d}"/>`));
    ks.forEach(k => t.push(`<path class="dl" d="${g.d[k]}"/>`));
    if (o.on && o.fill) { const d = (o.level === 'k' ? g.k : g.v)[o.on]; if (d) t.push(`<path class="on" fill="none" vector-effect="non-scaling-stroke" d="${d}"/>`); }
    if (o.towns) o.towns.forEach(q => { const flip = q.x > vb[0] + vb[2] * .7, b = 11 * u; t.push(`<rect x="${q.x - b / 2}" y="${q.y - b / 2}" width="${b}" height="${b}" fill="var(--ink)" stroke="#fff" stroke-width="${1.5 * u}"/><text x="${q.x + (flip ? -9 : 9) * u}" y="${q.y - 14 * u}" text-anchor="${flip ? 'end' : 'start'}" style="font-size:${14 * u}px;stroke-width:${4 * u}">${esc(q.n)}</text>`); });
    if (o.dots) Object.entries(g.v).forEach(([i, q]) => { const v = V.get(i); if (v.x && ks.includes(v.d)) t.push(`<path d="${q}" data-i="${i}" fill="var(--out)"/>`); });
    if (o.dots) D.sample.filter(s => ks.includes(V.get(s.id).d) && g.c[s.id]).forEach(s => {
      const [x, y] = g.c[s.id];
      t.push(`<g data-i="${s.id}" class="hit"><circle cx="${x}" cy="${y}" r="${11 * u}" fill="var(${s.a ? '--route' : '--ink'})" stroke="#fff" stroke-width="${1.5 * u}"/><text x="${x}" y="${y + 4.2 * u}" text-anchor="middle" style="font-size:${12 * u}px;fill:#fff;stroke:none">${s.o}</text></g>`);
    });
    if (o.label) ks.forEach(k => { const [x, y] = o.at?.[k] || g.dc[k]; SHORT[k].split(' ').length > 2
      ? t.push(`<text text-anchor="middle" style="font-size:${15 * u}px;stroke-width:${4 * u}"><tspan x="${x}" y="${y}">${SHORT[k].slice(0, 12)}</tspan><tspan x="${x}" dy="${16 * u}">${SHORT[k].slice(12).trim()}</tspan></text>`)
      : t.push(`<text x="${x}" y="${y}" text-anchor="middle" style="font-size:${15 * u}px;stroke-width:${4 * u}">${SHORT[k]}</text>`); });
    const km = [50, 25, 20, 10, 5, 2].find(q => q * g.km < vb[2] * .3) || 2, x1 = vb[0] + vb[2] - 8 * u, y1 = vb[1] + vb[3] - 8 * u;
    t.push(`<path d="M${x1 - km * g.km},${y1}H${x1}" stroke="var(--ink)" stroke-width="${2 * u}"/><text class="sc" x="${x1}" y="${y1 - 6 * u}" text-anchor="end" style="font-size:${13 * u}px;stroke-width:${3 * u};stroke:none">${km} km</text>`);
    return `<svg class="map" viewBox="${vb.map(q => +q.toFixed(1)).join(' ')}" role="img" aria-label="${esc(o.alt || 'Map')}">${t.join('')}</svg>`;
  };
  /* ---------- maps that zoom (Leaflet) ---------- */
  const lines = t => t.split(' ').map(r => { const o = []; let i = 0, a = [0, 0], k = 0;
    while (i < r.length) { let v = 0, s = 0, b; do { b = r.charCodeAt(i++) - 63; v |= (b & 31) << s; s += 5; } while (b >= 32); a[k] += v & 1 ? ~(v >> 1) : v >> 1; if (k) o.push([a[0] / 1e5, a[1] / 1e5]); k ^= 1; }
    return o; });
  const css = v => getComputedStyle(document.querySelector('.jg')).getPropertyValue(v).trim();
  const zoomMap = (el, street) => {
    const m = L.map(el, {scrollWheelZoom: false, zoomSnap: .25, zoomDelta: .5, wheelPxPerZoomLevel: 110, minZoom: 7, maxZoom: 18});
    m.attributionControl.setPrefix('<a href="https://leafletjs.com">Leaflet</a>').addAttribution('Boundaries: Kemendagri. Landslide index: inaRISK, BNPB');
    m.on('click focus', () => m.scrollWheelZoom.enable()).on('blur', () => m.scrollWheelZoom.disable());
    el.addEventListener('mouseleave', () => m.scrollWheelZoom.disable());
    [['land', 250], ['road', 420], ['route', 430], ['edge', 440], ['name', 640]].forEach(([n, z]) => { m.createPane(n).style.zIndex = z; });
    ['edge', 'name'].forEach(n => m.getPane(n).style.pointerEvents = 'none');
    const plain = L.layerGroup(), tiles = L.tileLayer('https://tile.openstreetmap.org/{z}/{x}/{y}.png', {maxZoom: 19, attribution: 'Street map: © <a href="https://www.openstreetmap.org/copyright">OpenStreetMap</a> contributors'});
    const ctl = L.control.layers({'Street map': tiles, 'Plain background': plain}, {}, {collapsed: true}).addTo(m), land = L.layerGroup();
    L.control.scale({imperial: false, position: 'bottomright'}).addTo(m);
    // if the street map cannot load, go on with the plain background and say so
    let bad = 0, good = 0; tiles.on('tileload', () => good++).on('tileerror', () => { if (++bad > 3 && !good && m.hasLayer(tiles)) { m.removeLayer(tiles); m.addLayer(plain); let n = el.nextElementSibling; if (!n?.classList.contains('mapnote')) { n = document.createElement('p'); n.className = 'mapnote'; n.setAttribute('role', 'status'); el.after(n); } n.textContent = 'The street map could not load, so the map has a plain background.'; } });
    m.on('baselayerchange layeradd layerremove', () => { const on = m.hasLayer(plain); if (on !== m.hasLayer(land)) on ? m.addLayer(land) : m.removeLayer(land); });
    m.setView([-9.5, 124], 8);
    let home = null;
    const back = L.control({position: 'topleft'}); back.onAdd = () => { const d = L.DomUtil.create('div', 'leaflet-bar'); d.innerHTML = '<a href="#" role="button" class="full">Whole district</a>'; L.DomEvent.disableClickPropagation(d); d.firstChild.onclick = e => { e.preventDefault(); m.fitBounds(home, {padding: [12, 12]}); }; return d; }; back.addTo(m);
    const over = {}, set = (name, layers, on = true) => { const g = over[name] ||= (() => { const x = L.layerGroup(); ctl.addOverlay(x, name); if (on) x.addTo(m); return x; })(); g.clearLayers(); layers.forEach(l => g.addLayer(l)); return g; };
    /* names: as many as fit without touching, larger areas first, more after zooming in */
    let names = [], taken = () => []; const holder = L.layerGroup();
    const place = () => { holder.clearLayers(); if (!m.hasLayer(holder)) return; const used = taken().map(([q, r]) => { const c = m.latLngToContainerPoint(q); return [c.x - r, c.y - r, c.x + r, c.y + r]; }), view = m.getBounds().pad(.05);
      names.forEach(n => { if (!view.contains(n.at)) return; const c = m.latLngToContainerPoint(n.at), w = n.t.length * (n.big ? 4.1 : 3.4) + 4, h = n.big ? 10 : 8;
        for (const dy of n.shift ? [n.shift, -n.shift] : [0]) { const b = [c.x - w, c.y + dy - h, c.x + w, c.y + dy + h]; if (used.some(u => b[0] < u[2] && b[2] > u[0] && b[1] < u[3] && b[3] > u[1])) continue;
          used.push(b); holder.addLayer(L.marker(n.at, {pane: 'name', interactive: false, keyboard: false, icon: L.divIcon({className: 'nm' + (n.big ? ' big' : ''), iconSize: [0, 0], html: `<span style="top:${dy}px">${esc(n.t)}</span>`})})); break; } }); };
    m.on('zoomend moveend resize', place);
    // a map that starts out hidden gets its view when it is first shown
    let seen = el.clientWidth > 0; new ResizeObserver(() => { m.invalidateSize({pan: false}); if (!seen && el.clientWidth && home) { seen = true; m.fitBounds(home, {padding: [12, 12], animate: false}); } }).observe(el);
    return {m, set, land, setNames: (list, busy, label) => { names = list; if (busy) taken = busy; if (!holder._in) { holder._in = 1; ctl.addOverlay(holder, label); holder.on('add', () => setTimeout(place)); holder.addTo(m); } place(); },
      fit: b => { const first = !home; home = b; m.fitBounds(b, {padding: [12, 12], animate: false}); if (first) (street ? tiles : plain).addTo(m); }};
  };
  const B = {}; (D.boundaries || []).forEach(b => (B[b.l] ||= {})[b.i] = {d: b.d, get r() { const v = lines(b.p); Object.defineProperty(this, 'r', {value: v}); return v; }});
  const edges = (level, d, o) => Object.entries(B[level]).filter(([, b]) => b.d === d).map(([i, b]) => [i, L.polygon(b.r, {interactive: false, fill: false, pane: 'edge', color: css('--ink'), ...o})]);
  const middle = i => { const r = [...(B.village[i] || B.subdistrict[i]).r].sort((a, b) => L.polygon(b).getBounds().getNorthEast().distanceTo(L.polygon(b).getBounds().getSouthWest()) - L.polygon(a).getBounds().getNorthEast().distanceTo(L.polygon(a).getBounds().getSouthWest()))[0];
    /* a point inside: the middle of the widest stretch at the area's half height */
    let best = [0, r[0]]; const ys = r.map(p => p[0]), lo = Math.min(...ys), hi = Math.max(...ys);
    for (const f of [.5, .4, .6, .3, .7]) { const y = lo + (hi - lo) * f, x = []; r.forEach((p, k) => { const n = r[(k + 1) % r.length]; if (p[0] > y !== n[0] > y) x.push(p[1] + (y - p[0]) / (n[0] - p[0]) * (n[1] - p[1])); }); x.sort((a, b) => a - b); for (let k = 0; k + 1 < x.length; k += 2) if ((x[k + 1] - x[k]) * (f === .5 ? 1.2 : 1) > best[0]) best = [(x[k + 1] - x[k]) * (f === .5 ? 1.2 : 1), [y, (x[k] + x[k + 1]) / 2]]; }
    return best[1]; };
  const mids = {}, mid = i => mids[i] ||= middle(i);
  const nameList = (list, o = {}) => [...list].sort((a, b) => b.ha - a.ha).map(a => ({t: a.n, at: o.at?.(a) || mid(a.id), ...o.more?.(a)}));
  const sized = (el, f) => { let w = 0; const go = () => { const c = Math.round(el.clientWidth / 40) * 40; if (c && c !== w) { w = c; el.innerHTML = f(el.clientWidth); } }; go(); new ResizeObserver(go).observe(el); return () => { w = 0; go(); }; };
  const gone = i => `<b>${esc(V.get(i).n)}</b>, ${esc(K.get(V.get(i).k).n)}<br>Left out of the survey`;
  const each = f => D.districts.map(f).join('');

  /* ---------- Situation page ---------- */
  if ($('m-timor')) {
    const alt = 'Map of paddy, dryland and mixed dryland farming';
    sized($('m-timor'), w => map('timor', {img: 1, label: 1, px: w, alt: alt + ' in Kupang, Timor Tengah Selatan and Timor Tengah Utara', at: {kupang: [400, 330], tts: [690, 700], ttu: [760, 165]}}));
    sized($('m-nagekeo'), w => map('nagekeo', {img: 1, px: w, alt: alt + ' in Nagekeo'}));
    sized($('m-takalar'), w => map('takalar', {img: 1, px: w, alt: alt + ' in Takalar'}));
  }
  if ($('t-dist')) $('t-dist').innerHTML = each(d => `<tr><th scope="row">${esc(d.n)}</th><td class="n">${num(d.nk)}</td><td class="n">${num(d.nv)}</td><td class="n">${num(d.pop)}${d.nopop ? '*' : ''}</td><td class="n">${num(d.ha / 100)}</td><td style="min-width:190px">${landBar(d, .56)}</td><td class="n">${pct(d.farm / d.ha)}</td><td class="n">${num(d.paddy)}</td></tr>`);
  if ($('b-top')) $('b-top').innerHTML = each(d => `<div><h3>${esc(d.n)}</h3>${d.top.map(([n, v]) => hbar(n, v / d.c.ahh, 1, num(v))).join('')}<p class="note">${num(d.c.ahh)} farm households. ${num(d.cattle)} cattle and buffalo.</p></div>`);
  if ($('t-farm')) $('t-farm').innerHTML = each(d => `<tr><th scope="row">${esc(d.n)}</th><td class="n">${num(d.c.ahh)}</td><td class="n">${pct(d.c.food / d.c.ahh)}</td><td class="n">${pct(d.c.hort / d.c.ahh)}</td><td class="n">${pct(d.c.estate / d.c.ahh)}</td><td class="n">${pct(d.c.live / d.c.ahh)}</td><td class="n">${pct(d.c.fish / d.c.ahh)}</td></tr>`);
  if ($('b-young')) $('b-young').innerHTML = each(d => hbar(d.n, d.c.y, Math.max(...D.districts.map(q => q.c.y)), num(d.c.y)));
  if ($('b-women')) $('b-women').innerHTML = each(d => hbar(d.n, d.c.yw / d.c.y, .3, pct(d.c.yw / d.c.y)));
  if ($('b-gurem')) $('b-gurem').innerHTML = each(d => hbar(d.n, d.c.gurem / d.c.land, 1, pct(d.c.gurem / d.c.land)));
  if ($('b-m15')) $('b-m15').innerHTML = each(d => hbar(d.n, (d.c.m15 + d.c.m25) / d.c.man, .3, pct((d.c.m15 + d.c.m25) / d.c.man)));

  /* ---------- Area explorer ---------- */
  if ($('x-map')) {
    const st = {d: 'takalar', l: 'k', m: 'farmp', on: null, q: '', s: 'n', up: true, all: false, p: 0};
    $('x-d').innerHTML = each(d => `<option value="${d.id}">${esc(d.n)}</option>`);
    const area = i => st.l === 'k' ? K.get(i) : V.get(i);
    const all = () => (st.l === 'k' ? D.subdistricts : D.villages);
    const mm = () => M.find(m => m[0] === st.m);
    const opts = () => { const a = M.filter(m => st.l === 'k' || !m[4]); if (!a.some(m => m[0] === st.m)) st.m = 'farmp';
      const o = m => `<option value="${m[0]}"${m[0] === st.m ? ' selected' : ''}>${m[1]}</option>`;
      $('x-m').innerHTML = `<optgroup label="Land and people">${a.filter(m => !m[4]).map(o).join('')}</optgroup>` + (st.l === 'k' ? `<optgroup label="Agricultural census 2023">${a.filter(m => m[4]).map(o).join('')}</optgroup>` : ''); };
    const breaks = m => { const v = all().map(m[2]).filter(x => x != null).sort((a, b) => a - b); return [.2, .4, .6, .8].map(q => v[Math.floor(q * (v.length - 1))]); };
    const cls = (x, b) => x == null ? -1 : b.filter(t => x > t).length;
    const profile = a => {
      const k = st.l === 'v' ? K.get(a.k) : null, r = (l, v) => `<dt>${l}</dt><dd>${v}</dd>`, c = a.c;
      return `<h3>${esc(a.n)}</h3><p class="note">${k ? esc(k.n) + ', ' : ''}${esc(DI.get(a.d).n)}</p>${landBar(a)}<ul class="key" style="font-size:14px;margin:6px 0 0">${LAND.map(([q, l, col]) => `<li><i style="background:${col}"></i>${l} ${pct(a[q] / a.ha)}</li>`).join('')}</ul><dl>` +
        r('Area (ha)', num(a.ha)) + r('Farmland (ha)', num(a.farm)) + r('Paddy fields (ha)', num(a.paddy)) + r('Residents', num(a.nopop && st.l === 'v' ? null : a.pop) + (a.nopop && st.l === 'k' ? '*' : '')) + r('Households', num(a.nopop && st.l === 'v' ? null : a.hh)) +
        (st.l === 'v' ? r('Straight line to nearest town (km)', num(a.near_km)) + r('In the sample', a.s ? 'Yes, ' + S.get(a.id).t + ' interviews' : a.x ? 'No, area left out' : 'No') : r('Villages', num(a.nv)) + r('Villages in the sample', a.x && a.x === a.nv ? 'None, area left out' : num(a.s))) +
        (c ? r('Farm households', num(c.ahh)) + r('Farmers aged 19–39', num(c.y)) + r('of whom women', pct(c.yw / c.y)) + r('Smallholder households', pct(c.gurem / c.land)) + r('Keeping livestock', pct(c.live / c.ahh)) + r('In fishery', pct(c.fish / c.ahh)) : '') + '</dl>' +
        (a.note ? `<p class="note" style="margin-top:10px">${esc(a.note)}</p>` : '') + (a.nopop && st.l === 'k' ? `<p class="note" style="margin-top:10px">* ${a.nopop} village${a.nopop > 1 ? 's have' : ' has'} no population record, so this total is too low.</p>` : '') +
        (st.l === 'v' ? '<p class="note" style="margin-top:10px">The census publishes nothing below subdistrict. Switch to subdistricts for farming figures.</p>' : '');
    };
    let Z = null, poly = {}, drawn = '';
    const redraw = () => { const m = mm(), b = breaks(m), lev = st.l === 'k' ? 'subdistrict' : 'village', key = st.d + st.l;
      Z ||= zoomMap($('x-map'), false);
      if (drawn !== key) { poly = {};
        edges(lev, st.d, {interactive: true, fill: true, pane: 'overlayPane', weight: st.l === 'k' ? 1 : .7, color: '#51656a'}).forEach(([i, p]) => { poly[i] = p.on('click', () => pick(i, 1)).bindTooltip(() => { const a = area(i), m = mm(); return `<b>${esc(a.n)}</b><br>${m[1]}: ${a.c === null && m[4] ? 'counted elsewhere' : m[3](m[2](a))}`; }, {sticky: true}); });
        Z.set('Areas, coloured by the measure', Object.values(poly));
        if (st.l === 'v') Z.set('Subdistrict boundaries', edges('subdistrict', st.d, {weight: 1.6}).map(e => e[1])); else Z.set('Subdistrict boundaries', []);
        const edge = edges('district', st.d, {weight: 2.2}).map(e => e[1]); Z.set('District boundary', edge);
        Z.setNames(nameList(all().filter(a => a.d === st.d), {more: () => ({big: st.l === 'k'})}), () => [], 'Names');
        if (!drawn.startsWith(st.d)) Z.fit(edge[0].getBounds());
        drawn = key; }
      Object.entries(poly).forEach(([i, p]) => { const c = cls(m[2](area(i)), b), on = i === st.on; p.setStyle({fillColor: c < 0 ? css('--none') : css('--c' + (c + 1)), fillOpacity: .8, color: on ? css('--route') : '#51656a', weight: on ? 3.5 : st.l === 'k' ? 1 : .7}); if (on) p.bringToFront(); }); };
    /* table: 15 rows a page. Each column: key, heading, sort value, cell, number? */
    const PER = 15, road = a => T?.ready ? T.v[a.id] : null, hm = x => { x = Math.round(x); return x < 60 ? x + ' min' : Math.floor(x / 60) + ' h ' + x % 60 + ' min'; };
    const cols = () => { const m = mm(), v = st.l === 'v';
      return [['n', v ? 'Village' : 'Subdistrict', a => a.n, a => esc(a.n)],
        st.all && ['d', 'District', a => DI.get(a.d).n, a => esc(DI.get(a.d).n)],
        v ? ['k', 'Subdistrict', a => K.get(a.k).n, a => esc(K.get(a.k).n)] : ['k', 'Villages', a => a.nv, a => a.nv, 1],
        ['m', m[1], m[2], a => a.c === null && m[4] ? 'See note' : m[3](m[2](a)), 1],
        st.m !== 'farmp' && ['f', 'Farmland share', a => div(a.farm, a.ha), a => pct(div(a.farm, a.ha)), 1],
        st.m !== 'pop' && ['p', 'Residents', a => v && a.nopop ? null : a.pop, a => v && a.nopop ? 'No data' : num(a.pop) + (a.nopop ? '*' : ''), 1],
        v && T?.ready && ['tw', 'Nearest town by road', a => road(a)?.town, a => esc(road(a)?.town || 'No road link')],
        v && T?.ready && ['t', 'Travel time', a => road(a)?.t, a => road(a)?.t != null ? hm(road(a).t) : '–', 1],
        v && T?.ready && ['km', 'Road distance (km)', a => road(a)?.km, a => road(a)?.t != null ? num(road(a).km, 1) : '–', 1],
        ['s', 'In the sample', a => a.s, a => v ? (a.s ? 'Yes' : a.x ? 'Left out' : '') : a.x && a.x === a.nv ? 'Left out' : a.s || '', 1]].filter(Boolean); };
    const rows = () => { const c = cols(), f = (c.find(q => q[0] === st.s) || c[0])[2], q = st.q.trim().toLowerCase();
      return all().filter(a => (st.all || a.d === st.d) && (!q || (a.n + ' ' + (st.l === 'v' ? K.get(a.k).n : '')).toLowerCase().includes(q))).sort((a, b) => { const x = f(a), y = f(b); if (x == null || y == null) return (x == null) - (y == null) || a.n.localeCompare(b.n); return ((typeof x === 'string' ? x.localeCompare(y) : x - y) * (st.up ? 1 : -1)) || a.n.localeCompare(b.n); }); };
    const table = find => { const c = cols(), L = rows(), n = Math.max(1, Math.ceil(L.length / PER));
      if (find) { const i = L.findIndex(a => a.id === st.on); if (i >= 0) st.p = Math.floor(i / PER); }
      st.p = Math.max(0, Math.min(st.p, n - 1));
      $('x-h').textContent = (st.l === 'v' ? 'Villages' : 'Subdistricts') + ' in ' + (st.all ? 'all five districts' : DI.get(st.d).n);
      $('x-table').innerHTML = `<thead><tr>${c.map(([k, t, , , r]) => `<th scope="col"${r ? ' class="n"' : ''} aria-sort="${st.s === k ? (st.up ? 'ascending' : 'descending') : 'none'}"><button class="srt" data-s="${k}">${t}${st.s === k ? (st.up ? ' ↑' : ' ↓') : ''}</button></th>`).join('')}</tr></thead><tbody>` +
        (L.slice(st.p * PER, (st.p + 1) * PER).map(a => `<tr class="${a.id === st.on ? 'on' : ''}">${c.map(([k, , , f, r]) => k === 'n' ? `<th scope="row"><button class="srt u" data-a="${a.id}">${f(a)}</button></th>` : `<td${r ? ' class="n"' : ''}>${f(a)}</td>`).join('')}</tr>`).join('') || `<tr><td colspan="${c.length}">No area matches that name.</td></tr>`) + '</tbody>';
      $('x-pos').textContent = L.length ? `${num(st.p * PER + 1)}–${num(Math.min(L.length, (st.p + 1) * PER))} of ${num(L.length)}` : '0 results';
      $('x-page').innerHTML = Array.from({length: n}, (_, i) => `<option value="${i}"${i === st.p ? ' selected' : ''}>${i + 1} of ${n}</option>`).join('');
      $('x-prev').disabled = st.p === 0; $('x-next').disabled = st.p >= n - 1; };
    const show = () => { const m = mm(), b = breaks(m); if (!st.on || area(st.on)?.d !== st.d) st.on = rows().find(a => a.d === st.d && m[2](a) != null)?.id || all().find(a => a.d === st.d && m[2](a) != null)?.id || null;
      redraw(); table(); $('x-prof').innerHTML = st.on ? profile(area(st.on)) : '';
      const lo = Math.min(...all().map(m[2]).filter(x => x != null)), hi = Math.max(...all().map(m[2]).filter(x => x != null)), e = [lo, ...b, hi];
      $('x-key').innerHTML = COLS.map((c, i) => `<li><i style="background:${c}"></i>${m[3](e[i])} to ${m[3](e[i + 1])}</li>`).join('') + '<li><i style="background:var(--none)"></i>No data</li>'; };
    $('x-d').onchange = e => { st.d = e.target.value; st.on = null; st.p = 0; show(); };
    $('x-all').onchange = e => { st.all = e.target.value === '1'; st.p = 0; table(); };
    $('x-prev').onclick = () => { st.p--; table(); }; $('x-next').onclick = () => { st.p++; table(); };
    $('x-page').onchange = e => { st.p = +e.target.value; table(); };
    $('x-l').onchange = e => { st.l = e.target.value; st.on = null; st.s = 'n'; st.up = true; st.p = 0; opts(); show(); };
    $('x-m').onchange = e => { st.m = e.target.value; st.s = 'm'; st.up = false; st.p = 0; show(); };
    $('x-q').oninput = e => { st.q = e.target.value; st.p = 0; table(); };
    const pick = (i, find) => { if (!i) return; st.on = i; const a = area(i); if (a.d !== st.d) { st.d = a.d; $('x-d').value = a.d; } redraw(); table(find); $('x-prof').innerHTML = profile(a); if (!find && poly[i] && !Z.m.getBounds().contains(poly[i].getBounds())) Z.m.panInsideBounds(poly[i].getBounds()); };
    $('x-table').addEventListener('click', e => { const s = e.target.closest('[data-s]')?.dataset.s, a = e.target.closest('[data-a]')?.dataset.a;
      if (s) { st.up = st.s === s ? !st.up : ['n', 'd', 'tw', 't', 'km'].includes(s) || (s === 'k' && st.l === 'v'); st.s = s; st.p = 0; table(); $('x-table').querySelector(`[data-s="${s}"]`)?.focus(); }
      if (a) { pick(a); $('x-table').querySelector(`[data-a="${a}"]`)?.focus({preventScroll: true}); if (innerWidth < 860) $('x-prof').scrollIntoView({block: 'center'}); } });
    opts(); show();
  }

  /* ---------- Accessibility ---------- */
  if ($('a-map')) {
    let d = 'tts';
    const ls = i => { const v = V.get(i); return {town: v.near, km: v.near_km, lo: v.ls_lo, me: v.ls_me, hi: v.ls_hi, t: v.ls_lo + v.ls_me + v.ls_hi}; };
    const LS = [['lo', 'Low', 'var(--ls1)'], ['me', 'Medium', 'var(--ls2)'], ['hi', 'High', 'var(--ls3)']];
    const bar = r => r.t ? `<div class="bar" role="img" aria-label="${LS.map(([k, l]) => l + ' ' + pct(r[k] / r.t)).join(', ')}">${LS.map(([k, , c]) => r[k] ? `<i style="width:${100 * r[k] / r.t}%;background:${c}"></i>` : '').join('')}</div>` : 'No rated roads';
    const mins = x => Math.round(x) < 60 ? num(x) + ' min' : Math.floor(Math.round(x) / 60) + ' h ' + Math.round(x) % 60 + ' min';
    const med = a => { a = [...a].sort((x, y) => x - y); const n = a.length; return n % 2 ? a[(n - 1) / 2] : (a[n / 2 - 1] + a[n / 2]) / 2; };
    $('a-d').innerHTML = each(q => `<option value="${q.id}"${q.id === d ? ' selected' : ''}>${esc(q.n)}</option>`);
    const list = () => D.sample.filter(s => V.get(s.id).d === d).sort((a, b) => a.o - b.o);
    let Z = null; const RISK = {Low: ['--ls1', 'Low landslide risk'], Medium: ['--ls2', 'Medium landslide risk'], High: ['--ls3', 'High landslide risk']}, canvas = {};
    const redraw = () => { if (!Z) { Z = zoomMap($('a-map'), true); ['road', 'route'].forEach(p => canvas[p] = L.canvas({pane: p, padding: .3})); }
      const S = list(), T0 = D.towns.filter(t => t.d === d), edge = edges('district', d, {weight: 2.4}).map(e => e[1]);
      Z.land.clearLayers(); edges('district', d, {fill: true, stroke: false, pane: 'land', fillColor: css('--land'), fillOpacity: 1}).forEach(e => Z.land.addLayer(e[1]));
      const R = (D.routes || []).filter(r => V.get(r.i).d === d); $('a-rkey').hidden = !(D.routes || []).length;
      if ((D.routes || []).length) Z.set('Fastest routes to selected villages', R.map(r => L.polyline(lines(r.p), {renderer: canvas.route, interactive: false, color: css('--rt'), weight: 5, opacity: .55})));
      Object.entries(RISK).forEach(([r, [c, t]]) => Z.set(t, (D.roads || []).filter(q => q.d === d && q.r === r).map(q => L.polyline(lines(q.p), {renderer: canvas.road, interactive: false, color: css(c), weight: 2.6}))));
      Z.set('Village boundaries', edges('village', d, {weight: .8, color: '#3c5158'}).map(e => e[1]));
      Z.set('Subdistrict boundaries', edges('subdistrict', d, {weight: 1.4, color: '#3c5158'}).map(e => e[1])); Z.set('District boundary', edge);
      Z.set('Towns', T0.map(t => L.marker([t.lat, t.lon], {icon: L.divIcon({className: 'tw', iconSize: [14, 14]}), title: t.n, alt: t.n + ', town', keyboard: false, zIndexOffset: -500})));
      Z.set('Selected villages', S.map(s => { const v = V.get(s.id), r = ls(s.id), q = T?.v[s.id], P = mid(s.id);
        return L.marker(P, {icon: L.divIcon({className: 'no', iconSize: [26, 26], html: s.o}), alt: v.n, title: v.n}).bindPopup(`<h3>${esc(v.n)}</h3><p>${esc(K.get(v.k).n)}. ${s.t} interview${s.t > 1 ? 's' : ''}, ${s.a ? 'from the agency list' : 'from a village listing'}.</p><p>${num(r.km, 1)} km from ${esc(r.town)} in a straight line.</p>` + (q?.t != null ? `<p><b>${mins(q.t)}</b> by road from ${esc(q.town)}, ${num(q.km, 1)} km.</p>` : '') + `<p>${r.t ? num(r.t, 1) + ' km of rated road in the village, ' + pct(r.hi / r.t) + ' high risk.' : 'No rated road in the village.'}</p>`); }));
      const pickd = new Set(S.map(s => s.id));
      Z.setNames([...T0.map(t => ({t: t.n, at: [t.lat, t.lon], big: 1, shift: 20})), ...S.map(s => ({t: V.get(s.id).n, at: mid(s.id), big: 1, shift: 26})), ...nameList(D.villages.filter(v => v.d === d && !pickd.has(v.id)))],
        () => [...S.map(s => [mid(s.id), 13]), ...T0.map(t => [[t.lat, t.lon], 7])], 'Town and village names');
      Z.fit(edge[0].getBounds()); };
    const show = () => { redraw(); const L = list().map(s => ({s, v: V.get(s.id), r: ls(s.id), q: T?.ready ? T.v[s.id] : null})), on = T?.ready;
      const far = L.reduce((a, b) => b.r.km > a.r.km ? b : a), none = L.filter(x => !x.r.t).length;
      $('a-sum').innerHTML = `Half of the ${L.length} selected villages are within <strong>${num(med(L.map(x => x.r.km)), 1)} km</strong> of the nearest town in a straight line. The farthest is ${esc(far.v.n)}, ${num(far.r.km, 1)} km from ${esc(far.r.town)}.`;
      const all = D.villages.filter(v => v.d === d).map(v => ls(v.id)).reduce((a, r) => ({hi: a.hi + r.hi, t: a.t + r.t}), {hi: 0, t: 0});
      $('a-rated').innerHTML = d === 'takalar' ? `<strong>Takalar has almost no ratings.</strong> Only about ${num(all.t)} km of its roads are in the layer. ${none === L.length ? 'None are in a selected village.' : none + ' of the ' + L.length + ' selected villages have no rated road.'}` : `About <strong>${num(all.t)} km</strong> of road in this district has a rating, and <strong>${pct(all.hi / all.t)}</strong> of that is high risk. ${none ? none + ' of the ' + L.length + ' selected villages ' + (none > 1 ? 'have' : 'has') + ' no rated road.' : 'Every selected village has some rated road.'}`;
      $('a-town').textContent = d === 'kupang' ? 'Kota Kupang is not in the town layer, so villages near the city are measured to Oelamasi or another listed town.' : d === 'takalar' ? 'Makassar is not in the town layer, so distances are to Pattallassang or Galesong.' : `Distances use the ${D.towns.length} towns in the project layer.`;
      $('a-time').innerHTML = on ? `<strong>Travel times are estimates.</strong> They assume a set speed for each type of road${T.speed_factor !== 1 ? ', multiplied by ' + T.speed_factor : ''}, with no allowance for traffic, weather or road condition. The nearest town by road can differ from the nearest in a straight line. Calculated ${esc(T.date)}.` : '<strong>Travel times are not calculated yet.</strong> The distances below are straight lines, so the journey by road will be longer.';
      const h = (t, n) => `<th scope="col"${n ? ' class="n"' : ''}>${t}</th>`;
      $('a-table').innerHTML = `<thead><tr>${h('No.', 1)}${h('Village')}${h('Subdistrict')}${h('Nearest town')}${h('Straight line (km)', 1)}${on ? h('Travel time', 1) + h('By road from') + h('Road distance (km)', 1) + h('High risk on the way (km)', 1) + h('Unrated on the way (km)', 1) + h('Road to village centre (km)', 1) : ''}${h('Rated roads in village (km)', 1)}${h('Low, medium, high')}${h('High risk', 1)}</tr></thead><tbody>` +
        L.map(({s, v, r, q}) => `<tr><td class="n">${s.o}</td><th scope="row">${esc(v.n)}</th><td>${esc(K.get(v.k).n)}</td><td>${esc(r.town)}</td><td class="n">${num(r.km, 1)}</td>${on ? (q?.t != null ? `<td class="n"><b>${mins(q.t)}</b></td><td>${esc(q.town)}</td><td class="n">${num(q.km, 1)}</td><td class="n">${num(q.hi, 1)}</td><td class="n">${num(q.un, 1)}</td><td class="n">${num(q.off / 1000, 1)}</td>` : '<td colspan="6">No road link to a town found</td>') : ''}<td class="n">${r.t ? num(r.t, 1) : '0'}</td><td style="min-width:130px">${bar(r)}</td><td class="n">${r.t ? pct(r.hi / r.t) : '–'}</td></tr>`).join('') + '</tbody>'; };
    $('a-d').onchange = e => { d = e.target.value; show(); };
    show();
  }

  /* ---------- Sampling page ---------- */
  if ($('s-map')) {
    let d = D.districts.some(q => q.id === 'takalar') ? 'takalar' : D.districts[0]?.id;
    $('s-d').innerHTML = D.districts.map(q => `<option value="${esc(q.id)}">${esc(q.n)}</option>`).join('');
    $('s-d').value = d;
    /* the sample in use (view 0) or one of the saved draws. Through scripts/sampling_server.py the buttons can also make
       new draws and keep one; on the published site they only show the saved draws. */
    let view = 0, live = false, busy = false, KEPT = D.sample;
    const set = (id, h) => { const e = $(id); if (e) e.innerHTML = h; };
    const keys = () => [...new Set((D.draws || []).map(r => r.k))].sort((a, b) => a - b);
    const rowsOf = k => k ? (D.draws || []).filter(r => r.k === k) : KEPT;
    const median = a => { a = a.filter(x => x != null).sort((x, y) => x - y); const n = a.length; return !n ? null : n % 2 ? a[(n - 1) / 2] : (a[n / 2 - 1] + a[n / 2]) / 2; };
    const minutes = x => x == null ? 'No data' : Math.round(x) < 60 ? num(x) + ' min' : Math.floor(Math.round(x) / 60) + ' h ' + Math.round(x) % 60 + ' min';
    const stale = () => !!D.settings.draws_key && D.settings.draws_key !== D.settings.frame_key;
    const facts = L => { const ag = L.filter(s => s.a), I = L.reduce((q, s) => q + s.t, 0), A = ag.reduce((q, s) => q + s.t, 0), v = L.map(s => V.get(s.id));
      return {n: L.length, av: ag.length, I, A, W: L.reduce((q, s) => q + s.w, 0), M: L.reduce((q, s) => q + s.m, 0), lo: Math.min(...L.map(s => s.t)), hi: Math.max(...L.map(s => s.t)),
        sub: new Set(v.map(x => x.k)).size, km: median(v.map(x => x.near_km)), far: Math.max(...v.map(x => x.near_km)), tt: T?.ready ? median(v.map(x => x.t)) : null,
        same: L.filter(s => KEPT.some(x => x.id === s.id)).length}; };
    const inUse = () => D.settings.kept_draw ? `draw ${esc(D.settings.kept_draw)} of seed ${esc(D.settings.kept_seed)}, kept on ${esc(D.settings.kept_on)}` : 'the first draw, seed 20261225';
    const top = () => { const f = facts(D.sample);
      set('s-showing', view ? `draw ${view} of seed ${esc(D.settings.draws_seed)}, not in use` : 'the sample in use, ' + inUse());
      set('s-showing2', view ? 'The workbook and the tracking page still follow the sample in use.' : 'The workbook and the tracking page follow this sample.');
      set('s-n-drawn', f.n); set('s-n-range', `${f.lo}–${f.hi}`); set('s-n-int', f.I);
      set('s-n-split', f.av ? `${f.av} with agency names, ${f.n - f.av} with a fresh listing.` : `${esc(D.settings.villages_per_district)} in each district.`);
      set('s-n-who', (f.A ? `${f.A} from the agency list, ${f.I - f.A} from listings. ` : '') + `${f.W} women and ${f.M} men.`);
      document.querySelectorAll('.s-own').forEach(e => e.textContent = pct(f.A / f.I));
      set('s-agi', f.A); set('s-lsi', f.I - f.A); if (f.I > f.A) set('s-wider', Math.round(10 * (Math.sqrt(f.I / (f.I - f.A)) - 1)) * 10);
      const x = D.sample.find(s => !s.a && s.p < 1);
      if (x && x.w && $('s-calc')) { const v = V.get(x.id);
        set('s-calc', `<h3>Worked example: ${esc(v.n)}, ${esc(K.get(v.k).n)}, ${esc(DI.get(v.d).n)}</h3><p>Size of the village<br><code>${num(x.f)} farmers × ${num(x.pop)} ÷ ${num(x.apop)} residents = ${num(x.z, 1)}</code></p>` +
          `<p>Chance of being drawn<br><code>${x.g} draws × ${num(x.z, 1)} ÷ ${num(x.gz, 1)} total size = ${pct(x.p)}</code></p>` +
          `<p>Weight of one interview, if 20 women are eligible and ${x.w} are interviewed (made-up numbers)<br><code>1 ÷ (${num(x.p, 3)} × ${x.w} ÷ 20) = ${num(20 / (x.p * x.w))}</code></p>` +
          '<p class="note" style="margin:0">The district score is the weighted average of the personal scores. Use the village as the cluster when calculating margins of error.</p>'); } };
    const table = () => { const h = (t, n) => `<th scope="col"${n ? ' class="n"' : ''}>${t}</th>`, K0 = keys();
      set('s-drawinfo', K0.length ? `${K0.length} draws, made on ${esc(D.settings.draws_made_on)} with seed ${esc(D.settings.draws_seed)}. The sample in use is ${inUse()}.` +
        (stale() ? ' <strong>The settings, the areas left out or the agency list changed after these draws were made. Make new draws before keeping one.</strong>' : '') : 'No draws saved yet. Make them with the button below, or run: python scripts/draw_sample.py --draws 10');
      set('s-draws', `<thead><tr>${h('Sample')}${h('Villages with agency names', 1)}${h('Agency interviews', 1)}${h('Subdistricts visited', 1)}${h('Median distance to a town (km)', 1)}${h('Farthest village (km)', 1)}${T?.ready ? h('Median travel time', 1) : ''}${h('Same villages', 1)}${h('<span class="sr-only">Show</span>')}</tr></thead><tbody>` +
        [0, ...K0].map(k => { const f = facts(rowsOf(k));
          return `<tr${k === view ? ' class="on"' : ''}><th scope="row" style="white-space:nowrap">${k ? 'Draw ' + k : 'In use'}</th><td class="n">${f.av}</td><td class="n">${f.A}</td><td class="n">${f.sub}</td><td class="n">${num(f.km, 1)}</td><td class="n">${num(f.far, 1)}</td>${T?.ready ? `<td class="n">${minutes(f.tt)}</td>` : ''}<td class="n">${f.same} of ${f.n}</td>` +
            `<td><button class="btn" type="button" data-k="${k}" aria-pressed="${k === view}"${k === view ? ' disabled' : ''}>${k === view ? 'Shown' : 'Show'}</button></td></tr>`; }).join('') + '</tbody>'); };
    let srv = {};
    const controls = () => { const off = !live || busy;
      ['s-seed', 's-new', 's-why', 's-push'].forEach(i => $(i).disabled = off);
      $('s-upload').disabled = off || !srv.drive; if (!srv.drive) $('s-upload').checked = false;
      $('s-pick').disabled = off || !keys().length || stale() || srv.fieldwork;
      $('s-keep').disabled = off || !view || stale() || srv.fieldwork; $('s-keep').textContent = view ? `Save selection: draw ${view}` : 'Save selection'; };
    const pick = k => { view = keys().includes(k) ? k : 0; D.sample = rowsOf(view); S = new Map(D.sample.map(s => [s.id, s])); table(); top(); controls(); show(); };
    const apply = st => { D.draws = st.draws; KEPT = st.sample; srv = st.server || {}; Object.assign(D.settings, st.settings); pick(view); };
    const say = h => set('s-status', h);
    const api = async (path, body) => { const r = await fetch('api/' + path, body ? {method: 'POST', headers: {'Content-Type': 'application/json'}, body: JSON.stringify(body)} : {cache: 'no-store'}); return [r.status, await r.json()]; };
    const steps = j => `<ul class="s-steps">${j.steps.map(x => `<li class="${x.ok ? '' : 'no'}">${esc(x.text)}${x.log ? `<details><summary>Details</summary><pre style="white-space:pre-wrap">${esc(x.log)}</pre></details>` : ''}</li>`).join('')}</ul>`;
    const follow = async () => { for (;;) { await new Promise(r => setTimeout(r, 1500));
        let j; try { [, j] = await api('job'); } catch { say('The local server stopped answering. Is scripts/sampling_server.py still running?'); busy = false; controls(); return; }
        say(`<p>${j.done ? esc(j.message) : 'Saving… this takes a few minutes while the pages are rendered.'}</p>` + steps(j));
        if (j.done) { busy = false; if (j.ok) { say(`<p><b>${esc(j.message)}</b> The page reloads in a moment with the saved sample.</p>` + steps(j)); setTimeout(() => location.reload(), 4000); } else controls(); return; } } };
    const save = async k => { busy = true; controls(); say('Saving…');
      try { const [code, j] = await api('save', {draw: k, reason: $('s-why').value.trim(), push: $('s-push').checked, upload: $('s-upload').checked});
        if (code !== 202) { say(esc(j.message)); busy = false; controls(); return; } follow(); }
      catch { say('The local server did not answer. Is scripts/sampling_server.py still running?'); busy = false; controls(); } };
    const what = () => ['It replaces the sample in use.', srv.workbook ? 'A new workbook is made for the field team. Names changed by hand in the old one do not carry over.' : '',
      $('s-upload').checked ? 'The workbook on Google Drive is replaced (same link).' : '', 'The pages are rendered again.',
      $('s-push').checked ? 'The sample files and pages are committed and pushed to GitHub, which publishes them.' : ''].filter(Boolean).join('\n');
    $('s-draws').onclick = e => { const b = e.target.closest('button[data-k]'); if (b) pick(+b.dataset.k); };
    $('s-new').onclick = async () => { const seed = $('s-seed').value.trim();
      if (seed && !/^[1-9]\d{0,8}$/.test(seed)) { say('Type the seed as a whole number above 0, or leave it empty for a random one.'); return; }
      busy = true; controls(); say('Making 10 draws…'); view = 0;
      try { const [, j] = await api('draws', {seed: seed ? +seed : null}); if (j.state) apply(j.state); say(esc(j.message)); }
      catch { say('The local server did not answer. Is scripts/sampling_server.py still running?'); } finally { busy = false; controls(); } };
    $('s-keep').onclick = () => { if (!$('s-why').value.trim()) { say('Type why you chose this draw first. It is saved with it.'); $('s-why').focus(); return; }
      if (confirm(`Save draw ${view} as the sample?\n\n${what()}`)) save(view); };
    $('s-pick').onclick = () => { if (confirm(`Let the script choose one of the ${keys().length} draws at random and save it as the sample?\n\n${what()}`)) save(null); };
    const probe = async () => { try { const [code, st] = await api('state'); if (code !== 200) throw 0; live = true; apply(st); $('s-choose').hidden = false;
        say(srv.fieldwork ? '<b>Fieldwork has started, so the sample can no longer be saved here.</b> You can still compare the draws.' :
          'Connected to scripts/sampling_server.py on this computer.' + (srv.workbook ? '' : ' It was started without --list, so saving makes no workbook.'));
        const [, j] = await api('job'); if (j.running) { busy = true; controls(); follow(); } } catch { /* published site: the section stays hidden */ } };
    const list = () => D.sample.filter(s => V.get(s.id).d === d).sort((a, b) => a.o - b.o);
    const redraw = sized($('s-map'), w => map(DI.get(d).frame, {ks: [d], zoom: 1, img: 1, dots: 1, px: w, alt: 'Selected villages in ' + DI.get(d).n}));
    const show = () => { redraw(); const L = list(); $('s-outkey').hidden = !D.villages.some(v => v.x && v.d === d);
      $('s-table').innerHTML = `<thead><tr><th scope="col" class="n">No.</th><th scope="col">Village</th><th scope="col">Subdistrict</th><th scope="col">People come from</th><th scope="col" class="n" style="white-space:normal">Interviews</th><th scope="col" class="n">Women</th><th scope="col" class="n">Men</th><th scope="col" class="n" style="white-space:normal">Farmland share</th><th scope="col" class="n" style="white-space:normal">Km to nearest town</th><th scope="col" class="n" style="white-space:normal">Chance of selection</th><th scope="col">Backup village</th></tr></thead><tbody>` +
        L.map(s => { const v = V.get(s.id), b = V.get(s.b); return `<tr><td class="n">${s.o}</td><th scope="row">${esc(v.n)}</th><td>${esc(K.get(v.k).n)}</td><td>${s.a ? 'Agency list' : 'Village listing'}</td><td class="n">${s.t}</td><td class="n">${s.w}</td><td class="n">${s.m}</td><td class="n">${pct(v.farm / v.ha)}</td><td class="n">${num(v.near_km)}</td><td class="n">${pct(s.p)}</td><td>${b ? esc(b.n) + (b.k !== v.k ? ' (' + esc(K.get(b.k).n) + ')' : '') : 'None left'}</td></tr>`; }).join('') +
        `</tbody><tfoot><tr><td></td><th scope="row" colspan="3">Total</th><td class="n"><b>${L.reduce((q, s) => q + s.t, 0)}</b></td><td class="n"><b>${L.reduce((q, s) => q + s.w, 0)}</b></td><td class="n"><b>${L.reduce((q, s) => q + s.m, 0)}</b></td><td colspan="4"></td></tr></tfoot>`; };
    $('s-d').onchange = e => { if (!DI.has(e.target.value)) return; d = e.target.value; show(); };
    $('s-copy').onclick = async () => { const t = [['No', 'Village', 'Village code', 'Subdistrict', 'People come from', 'Interviews', 'Women', 'Men', 'Backup village', 'Backup code'], ...list().map(s => { const v = V.get(s.id), b = V.get(s.b); return [s.o, v.n, v.id, K.get(v.k).n, s.a ? 'Agency list' : 'Village listing', s.t, s.w, s.m, b?.n || '', b?.id || '']; })].map(r => r.join('\t')).join('\n');
      try { await navigator.clipboard.writeText(t); $('s-copied').textContent = 'Copied. Paste it into a spreadsheet.'; } catch { $('s-copied').textContent = 'Copying was blocked. Select the table and copy it instead.'; } };
    hover($('s-map'), i => { if (V.get(i).x) return gone(i); const v = V.get(i), s = S.get(i); return s && `<b>${esc(v.n)}</b>, ${esc(K.get(v.k).n)}<br>${s.t} interviews: ${s.w} women, ${s.m} men<br>${s.a ? 'People on the agency list' : 'Village listing'}`; });
    pick(0); probe();
  }
  const riskLeftOut = (D.left_out || []).filter(e => e.rule);
  if ($('s-left') && riskLeftOut.length) { $('s-left').hidden = false;
    $('s-leftt').innerHTML = '<thead><tr><th scope="col">Area</th><th scope="col">District</th><th scope="col" class="n">Villages</th><th scope="col" class="n">Residents</th><th scope="col" class="n">Farmers aged 19–39</th><th scope="col" class="n">Share of the district\'s farmers aged 19–39</th><th scope="col">Reason</th></tr></thead><tbody>' +
      riskLeftOut.map(e => `<tr><th scope="row">${esc(e.k)}</th><td>${esc(DI.get(e.d).n)}</td><td class="n">${e.nv}</td><td class="n">${e.nd ? num(e.pop) + (e.nd < e.nv ? '*' : '') : 'No data'}</td><td class="n">${e.nd ? num(e.y) : 'No data'}</td><td class="n">${e.nd ? pct(e.y / e.all_y, 1) : 'No data'}</td><td>${esc(e.why)}</td></tr>`).join('') + '</tbody>' + (riskLeftOut.some(e => e.nd && e.nd < e.nv) ? '<tfoot><tr><td colspan="7" class="note">* Not every village there has a population record, so this total is too low.</td></tr></tfoot>' : ''); }
  if ($('s-opt')) $('s-opt').innerHTML = (() => { const I = +D.settings.interviews_per_district, P = +D.settings.villages_per_district, X = +D.settings.most_per_village, lo = Math.ceil(I / X); return [...new Set([lo, lo + 1, P - 2, P, P + 4])].filter(m => m >= lo).sort((a, b) => a - b).map(m => { const a = I / m; return `<tr class="${m === P ? 'on' : ''}"><th scope="row" class="n">${m}</th><td class="n">${m * D.districts.length}</td><td class="n">${a.toFixed(1)}</td><td class="n">${X * m - I}</td><td class="n">${Math.round(100 * (a - 1) / (X - 1))}%</td></tr>`; }); })().join('');
}

/* figures placed in the page by R */
const el = document.getElementById('jg-data');
if (el) {
  const D = JSON.parse(el.textContent), by = {village: 'v', subdistrict: 'k', district: 'd'}, G = {};
  for (const r of [...D.districts, ...D.subdistricts]) {      // census columns c_* become r.c, or null where the census has none
    const c = Object.entries(r).filter(([k]) => k.startsWith('c_'));
    r.c = c.every(([, v]) => v == null) ? null : Object.fromEntries(c.map(([k, v]) => [k.slice(2), v]));
    c.forEach(([k]) => delete r[k]);
  }
  D.districts.forEach(d => d.top = (D.products || []).filter(p => p.d === d.id).map(p => [p.n, p.v]));
  ['villages', 'sample', 'draws', 'left_out', 'towns'].forEach(k => D[k] ||= []);
  D.settings ||= {};
  (D.frames || []).forEach(f => G[f.f] = {...f, v: {}, k: {}, d: {}, c: {}, dc: {}});
  (D.shapes || []).forEach(s => { const g = G[s.f]; g[by[s.l]][s.i] = s.p; if (s.l === 'village') g.c[s.i] = [s.x, s.y]; if (s.l === 'district') g.dc[s.i] = [s.x, s.y]; });
  const timed = D.villages.some(v => v.t != null);
  const T = timed ? {ready: true, date: D.settings.travel_date, speed_factor: +(D.settings.travel_speed_factor ?? 1), v: Object.fromEntries(D.villages.map(v => [v.id, v]))} : null;
  document.querySelectorAll('.jg .wait').forEach(e => e.remove());
  start(D, G, T);
}
}
