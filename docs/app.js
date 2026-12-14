// Trip(eiro) — web app não oficial. Dados: Metro do Porto, S.A. (GTFS público).
'use strict';
{
const $ = id => document.getElementById(id);
const esc = s => String(s).replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
const MCT = 120, KEY = 'tripeiro';
let D = null, META = null;
const standalone = matchMedia('(display-mode: standalone)').matches || navigator.standalone === true;
let store = {};
try { store = JSON.parse(localStorage.getItem(KEY) || '{}') || {}; } catch (e) {}
const save = () => { try { localStorage.setItem(KEY, JSON.stringify(store)); } catch (e) {} };

const pad = n => String(n).padStart(2, '0');
const ymd = d => d.getFullYear() + pad(d.getMonth() + 1) + pad(d.getDate());
const midnight = d => new Date(d.getFullYear(), d.getMonth(), d.getDate());
const secsOf = d => d.getHours() * 3600 + d.getMinutes() * 60 + d.getSeconds();
const fmtDate = k => k ? k.slice(6, 8) + '/' + k.slice(4, 6) + '/' + k.slice(0, 4) : '';
function hm(s, plain) {
  const day = Math.floor(s / 86400), r = ((s % 86400) + 86400) % 86400;
  const t = pad(Math.floor(r / 3600)) + ':' + pad(Math.floor(r % 3600 / 60));
  return day > 0 && !plain ? t + '<span class="plus">+1</span>' : t;
}

/* ---------- Horários ---------- */
function services(d) {
  const k = ymd(d), wd = (d.getDay() + 6) % 7, act = new Set();
  for (const [sv, [w, a, b]] of Object.entries(D.C)) if (k >= a && k <= b && w[wd]) act.add(sv);
  for (const [sv, t] of D.CD[k] || []) t === 1 ? act.add(sv) : act.delete(sv);
  if (D.T.BexpU && !act.has('BU')) act.delete('BexpU'); // expresso B acompanha o serviço normal da linha B
  return act;
}
function dayType(d) {
  const k = ymd(d), wd = (d.getDay() + 6) % 7;
  if (wd < 6 && (D.CD[k] || []).some(x => x[1] === 1)) return 'Horário de feriado (igual ao domingo)';
  return wd === 5 ? 'Horário de sábado' : wd === 6 ? 'Horário de domingo e feriados' : 'Horário de dia útil';
}

let cache = {};
function net(base) {
  const key = ymd(base);
  if (cache[key]) return cache[key];
  const trips = [], C = [];
  for (const off of [-1, 0, 1]) {
    const d = new Date(base.getFullYear(), base.getMonth(), base.getDate() + off);
    for (const sv of services(d)) for (const code of D.T[sv] || []) {
      const p = Math.floor(code / 10000), st = (code % 10000) * 60 + off * 86400, f = D.P[p][2], id = trips.length;
      trips.push({ p, st });
      for (let i = 0; i + 3 < f.length; i += 3)
        C.push([f[i], f[i + 3], st + (f[i + 1] + f[i + 2]) * 60, st + f[i + 4] * 60, id, i / 3]);
    }
  }
  C.sort((a, b) => a[2] - b[2] || a[3] - b[3]);
  const Cr = C.slice().sort((a, b) => b[3] - a[3] || b[2] - a[2]);
  if (Object.keys(cache).length > 4) cache = {};
  return cache[key] = { C, Cr, trips };
}
function lowerBound(C, t, idx) { let lo = 0, hi = C.length; while (lo < hi) { const m = (lo + hi) >> 1; C[m][idx] < t ? lo = m + 1 : hi = m; } return lo; }

// Chegada mais cedo (Connection Scan).
function forward(N, o, t, t0) {
  const C = N.C, S = new Array(D.S.length).fill(Infinity), T = new Set();
  S[o] = t0;
  for (let i = lowerBound(C, t0, 2); i < C.length; i++) {
    const c = C[i];
    if (c[2] > S[t] || c[2] > t0 + 72000) break;
    if (T.has(c[4]) || S[c[0]] + (c[0] === o ? 0 : MCT) <= c[2]) {
      T.add(c[4]);
      if (c[3] < S[c[1]]) S[c[1]] = c[3];
    }
  }
  return S[t];
}
// Menos trocas primeiro (ronda k = no máximo k metros) e, dentro disso, partida mais tardia.
function backward(N, o, t, A, t0) {
  const Cr = N.Cr;
  let prevL = new Array(D.S.length).fill(-Infinity); prevL[t] = A;
  const rounds = [[]];
  let lo = 0, hi = Cr.length;
  while (lo < hi) { const m = (lo + hi) >> 1; Cr[m][3] > A ? lo = m + 1 : hi = m; }
  for (let k = 1; k <= 5; k++) {
    const L = prevL.slice(), J = rounds[k - 1].slice(), T = new Map();
    for (let i = lo; i < Cr.length; i++) {
      const c = Cr[i];
      if (c[3] < t0) break;
      if (c[2] < t0) continue;
      if (T.has(c[4]) || c[3] + (c[1] === t ? 0 : MCT) <= prevL[c[1]]) {
        if (!T.has(c[4])) T.set(c[4], c);
        if (c[2] > L[c[0]]) { L[c[0]] = c[2]; J[c[0]] = [c, T.get(c[4]), k]; }
      }
    }
    rounds.push(J);
    if (L[o] >= t0) {
      const legs = []; let s = o, r = k;
      while (s !== t && r > 0) {
        const h = rounds[r][s]; if (!h) return null;
        const [en, ex, kk] = h, tr = N.trips[en[4]];
        legs.push({ trip: tr, p: tr.p, from: en[0], to: ex[1], dep: en[2], arr: ex[3], i0: en[5], i1: ex[5] + 1 });
        s = ex[1]; r = kk - 1;
      }
      return s === t ? legs : null;
    }
    prevL = L;
  }
  return null;
}
// Metros que saem da origem antes de legs[0] e ainda apanham o mesmo 2.º troço.
function earlierFirstLegs(N, o, legs, q) {
  if (legs.length < 2) return [];
  const f = legs[0], s = legs[1], C = N.C, out = [], seen = new Set();
  for (let i = lowerBound(C, q, 2); i < C.length && C[i][2] < f.dep; i++) {
    const c = C[i];
    if (c[0] !== o || seen.has(c[4])) continue;
    seen.add(c[4]);
    const tr = N.trips[c[4]], P = D.P[tr.p][2];
    for (let k = c[5] + 1; k * 3 < P.length; k++) {
      if (P[k * 3] === f.to) {
        const arr = tr.st + P[k * 3 + 1] * 60;
        if (arr + MCT <= s.dep) out.push({ trip: tr, p: tr.p, from: o, to: f.to, dep: c[2], arr, i0: c[5], i1: k });
        break;
      }
    }
  }
  return out;
}
const MAXWAIT = 3600; // espera máxima numa troca
const sane = legs => legs.every((l, i) => i === 0 || l.dep - legs[i - 1].arr <= MAXWAIT);
function plan(o, t, base, t0, limit = 7) {
  const N = net(base), out = [];
  let q = t0, group = 0;
  for (let k = 0; k < limit * 3 && group < limit; k++) {
    const A = forward(N, o, t, q);
    if (!isFinite(A)) break;
    const legs = backward(N, o, t, A, q);
    if (!legs) break;
    const from = q;
    q = legs[0].dep + 1;
    if (!sane(legs)) continue; // troca que só se faz de manhã (rede fechada à noite): não é opção
    for (const alt of earlierFirstLegs(N, o, legs, from)) if (sane([alt, ...legs.slice(1)])) out.push(mk([alt, ...legs.slice(1)], group));
    out.push(mk(legs, group));
    group++;
  }
  return out;
}
const mk = (legs, group) => ({ legs, group, dep: legs[0].dep, arr: legs[legs.length - 1].arr,
  wait: legs.length > 1 ? Math.max(0, Math.round((legs[1].dep - legs[0].arr) / 60)) : null,
  id: legs[0].dep + '-' + legs.map(l => l.p).join('.') });

/* ---------- Apresentação ---------- */
const sel = { o: $('o'), t: $('t') };
const name = i => D.S[i] ? D.S[i][0] : '—';
const route = l => D.R[D.P[l.p][0]] || [D.P[l.p][0], '#888888', '#FFFFFF'];
const badge = (r, s) => `<span class="badge${s ? ' s' : ''}" style="background:${esc(r[1])};color:${esc(r[2])}">${esc(r[0])}</span>`;
let linesAt = [];
let mode = 'now', atDate = null;
const mins = j => Math.max(1, Math.round((j.arr - j.dep) / 60));

let order = [];
function fill() {
  const ord = D.S.map((s, i) => i).sort((a, b) => D.S[a][0].localeCompare(D.S[b][0], 'pt'));
  order = ord;
  const opts = ord.map(i => `<option value="${i}">${esc(D.S[i][0])}</option>`).join('');
  sel.o.innerHTML = opts; sel.t.innerHTML = opts;
  const find = n => D.S.findIndex(s => s[0] === n);
  const pick = (n, d) => { const i = find(n); return i >= 0 ? i : Math.max(0, find(d)); };
  sel.o.value = pick(store.o, 'Trindade');
  sel.t.value = pick(store.t, 'Aeroporto');
  const L = D.S.map(() => new Set());
  for (const p of D.P) for (let i = 0; i < p[2].length; i += 3) L[p[2][i]].add(p[0]);
  linesAt = L.map(s => [...s].filter(r => !(r.startsWith('Bexp') && s.has('B'))).sort());
}

function fare(o, t) {
  const a = D.S[o][3], b = D.S[t][3], z = D.FR[a + '|' + b] || D.FR[b + '|' + a];
  return z && z in D.F ? `Andante ${esc(z)} · ${D.F[z].toFixed(2).replace('.', ',')} €` : 'Próximos metros do Porto';
}

function strip(j, h) {
  const segs = [];
  j.legs.forEach((l, i) => {
    if (i) segs.push({ c: null, s: Math.max(60, l.dep - j.legs[i - 1].arr) });
    segs.push({ c: route(l)[1], s: Math.max(60, l.arr - l.dep) });
  });
  return `<div class="strip"${h ? ` style="height:${h}px"` : ''}>` + segs.map(s =>
    s.c ? `<i style="flex:${s.s};background:${esc(s.c)}"></i>` : `<i class="w" style="flex:${s.s}"></i>`).join('') + '</div>';
}

function context() {
  const now = new Date();
  if (mode === 'now' || !atDate) return { now, when: now, live: true };
  return { now, when: atDate, live: false };
}

function render() {
  if (!D) return;
  const o = +sel.o.value, t = +sel.t.value, ctx = context();
  store.o = name(o); store.t = name(t); save();
  const pair = name(o) + '→' + name(t);
  $('oName').textContent = name(o); $('tName').textContent = name(t);
  $('fare').innerHTML = fare(o, t);
  $('day').textContent = dayType(ctx.when);
  renderFavs(pair);

  const k = ymd(ctx.when), base = midnight(ctx.when), t0 = secsOf(ctx.when);
  const nowRef = ctx.live ? secsOf(ctx.now) : null;
  let J = [], msg = '';
  if (o === t) msg = 'Escolhe estações diferentes.';
  else if (k < D.feed[0] || k > D.feed[1]) msg = `Ainda não há horários para ${fmtDate(k)}. Os horários disponíveis vão de ${fmtDate(D.feed[0])} a ${fmtDate(D.feed[1])}.`;
  else { J = plan(o, t, base, t0); if (!J.length) msg = 'Não há mais metros para este trajeto nas próximas horas.'; }

  const first = J[0];
  const lines = (j, which) => j ? [D.P[j.legs[which === 'o' ? 0 : j.legs.length - 1].p][0]] : null;
  $('oLines').innerHTML = (lines(first, 'o') || linesAt[o] || []).map(r => badge(D.R[r] || [r, '#888', '#fff'], !first)).join('');
  $('tLines').innerHTML = (lines(first, 't') || linesAt[t] || []).map(r => badge(D.R[r] || [r, '#888', '#fff'], !first)).join('');
  document.documentElement.style.setProperty('--accent', first ? route(first.legs[0])[1] : '#E4002B');

  window.__J = J; window.__base = base;
  if (!first) { $('hero').innerHTML = `<div class="msg">${esc(msg)}</div>`; $('list').innerHTML = ''; $('depTitle').hidden = true; return; }

  const m = nowRef == null ? null : Math.ceil((first.dep - nowRef) / 60);
  const big = m != null && m < 60 ? `${m <= 0 ? 'Já' : m}<span>${m <= 0 ? 'a partir' : 'min'}</span>` : hm(first.dep, true);
  const also = J.filter(j => j.group === first.group && j !== first).map(j => hm(j.dep, true));
  const xf = first.legs.length > 1 ? name(first.legs[0].to) : null;
  $('hero').innerHTML = `<div class="card" data-id="${esc(first.id)}" role="button" tabindex="0">
    <div class="hd">${first.legs.map(l => badge(route(l))).join('')}<span>${esc(D.P[first.legs[0].p][1])}</span><span class="lbl">${ctx.live ? 'Próximo' : 'A partir das ' + hm(t0, true)}</span></div>
    <div class="big">${big}</div>
    ${strip(first)}
    <div class="lab"><span>${esc(name(o))}</span>${xf ? `<span>⇄ ${esc(xf)}</span>` : ''}<span>${esc(name(t))}</span></div>
    ${also.length ? `<p class="also">↻ Chegas à mesma hora se apanhares o ${esc(route(first.legs[0])[0])} das ${also.join(' · ')}</p>` : ''}
    <div class="stats"><span><small>Parte</small><b>${hm(first.dep)}</b></span><span><small>Chega</small><b>${hm(first.arr)}</b></span><span><small>Duração</small><b>${mins(first)} min</b></span><span><small>Trocas</small><b>${first.legs.length > 1 ? first.legs.length - 1 : 'Direto'}</b></span></div>
    <span class="btn">➤ Seguir viagem</span></div>`;

  const rest = J.slice(1), runs = [];
  for (const j of rest) { const last = runs[runs.length - 1]; last && last[0].group === j.group ? last.push(j) : runs.push([j]); }
  $('depTitle').hidden = !runs.length;
  $('list').innerHTML = runs.map(run => {
    const j0 = run[0], col = route(j0.legs[0])[1];
    const rows = run.map(j => {
      const mm = nowRef == null ? null : Math.ceil((j.dep - nowRef) / 60);
      const sub = j.wait != null ? `⇄ ${esc(name(j.legs[0].to))} · ${j.wait} min` : esc(D.P[j.legs[0].p][1]);
      return `<button class="row" data-id="${esc(j.id)}"><span class="t">${hm(j.dep)}${mm != null && mm < 60 ? `<small style="color:${esc(col)};filter:brightness(1.25)">${mm <= 0 ? 'agora' : mm + ' min'}</small>` : ''}</span>
        <span class="m"><span class="bl">${j.legs.map(l => badge(route(l), true)).join('')}<span>${sub}</span></span>${strip(j, 5)}</span>
        <span class="a">${hm(j.arr)}<small>${mins(j)} min</small></span></button>`;
    }).join('');
    let foot = '';
    if (run.length > 1 && j0.legs.length > 1)
      foot += `<p class="note">⇉ Todos apanham o ${esc(route(j0.legs[1])[0])} das ${hm(j0.legs[1].dep, true)} em ${esc(name(j0.legs[0].to))} e chegam às ${hm(j0.arr, true)}</p>`;
    return `<div class="grp">${run.length > 1 ? `<span class="bar" style="background:${esc(col)}"></span>` : ''}${rows}${foot}</div>`;
  }).join('');
}

function renderFavs(pair) {
  const favs = store.favs || [], on = favs.includes(pair);
  $('favs').innerHTML = `<button class="pill${on ? ' on' : ''}" data-fav="toggle">${on ? '★ Guardado' : '☆ Guardar'}</button>` +
    favs.filter(f => f !== pair).map((f, i) => `<button class="pill" data-fav="${esc(f)}">${esc(f.replace('→', ' → '))}</button>`).join('');
}

/* ---------- Escolher estação (com pesquisa) ---------- */
let pickTarget = 'o';
const fold = s => s.normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase();
function openPicker(target) {
  if (!D) return;
  pickTarget = target;
  $('pickTitle').textContent = target === 'o' ? 'De onde?' : 'Para onde?';
  $('q').value = '';
  renderPick();
  $('picker').showModal();
  $('q').focus(); // no mesmo toque, para o iPhone abrir logo o teclado
  $('plist').scrollTop = 0;
}
function pickRow(i, cur) {
  return `<li><button class="pitem" data-pick="${i}"><span class="ck">${i === cur ? '✓' : ''}</span><span class="nm">${esc(name(i))}</span><span class="badges">${(linesAt[i] || []).map(r => badge(D.R[r] || [r, '#888', '#fff'], true)).join('')}</span></button></li>`;
}
function renderPick() {
  const q = fold($('q').value.trim()), cur = +sel[pickTarget].value;
  const hits = order.filter(i => !q || fold(name(i)).includes(q));
  // Primeiro as que começam pelo texto escrito, depois as restantes
  if (q) hits.sort((a, b) => (fold(name(b)).startsWith(q) - fold(name(a)).startsWith(q)) || 0);
  let html = '';
  const favNames = q ? [] : [...new Set((store.favs || []).flatMap(f => f.split('→')))];
  const favIdx = favNames.map(n => D.S.findIndex(s => s[0] === n)).filter(i => i >= 0);
  if (favIdx.length) html += '<li class="pitem sec">Dos teus favoritos</li>' + favIdx.map(i => pickRow(i, cur)).join('') + '<li class="pitem sec">Todas as estações</li>';
  html += hits.map(i => pickRow(i, cur)).join('');
  $('plist').innerHTML = hits.length ? html : '<li class="empty">Nenhuma estação com esse nome.</li>';
}
$('q').addEventListener('input', renderPick);
$('q').addEventListener('keydown', e => {
  if (e.key === 'Enter') { const b = $('plist').querySelector('[data-pick]'); if (b) b.click(); }
});
$('plist').addEventListener('click', e => {
  const b = e.target.closest('[data-pick]'); if (!b) return;
  sel[pickTarget].value = b.dataset.pick;
  $('picker').close();
  render();
});
document.querySelectorAll('.stn').forEach((el, k) => el.addEventListener('click', e => { e.preventDefault(); openPicker(k === 0 ? 'o' : 't'); }));

/* ---------- Seguir viagem ---------- */
function openRide(id) {
  const j = (window.__J || []).find(x => x.id === id); if (!j) return;
  const base = window.__base, sec = d => Math.round((d - base) / 1000);
  const draw = () => {
    const now = sec(new Date());
    let title, sub;
    if (now < j.dep) { const m = Math.ceil((j.dep - now) / 60); title = m <= 1 ? 'A partir' : m < 90 ? `Parte em ${m} min` : `Parte às ${hm(j.dep, true)}`; sub = `Às ${hm(j.dep, true)} em ${esc(name(j.legs[0].from))} · chegas às ${hm(j.arr, true)}`; }
    else if (now < j.arr) { title = `Chegas em ${Math.ceil((j.arr - now) / 60)} min`; sub = `Chegada prevista às ${hm(j.arr, true)} em ${esc(name(j.legs[j.legs.length - 1].to))}`; }
    else { title = 'Chegaste'; sub = `Chegada prevista às ${hm(j.arr, true)}`; }
    const legs = j.legs.map((l, i) => {
      const P = D.P[l.p][2], r = route(l), stops = [];
      for (let s = l.i0; s <= l.i1; s++) {
        const tt = l.trip.st + (s === l.i0 ? P[s * 3 + 1] + P[s * 3 + 2] : P[s * 3 + 1]) * 60;
        const cls = [s === l.i0 ? 'first' : '', s === l.i1 ? 'last' : '', tt <= now ? 'passed' : ''].join(' ');
        stops.push(`<div class="stop ${cls}"><span class="k"><i></i></span><span>${esc(name(P[s * 3]))}</span><span class="tm">${hm(tt)}</span></div>`);
      }
      const nx = j.legs[i + 1];
      return `<div class="leg" style="--c:${esc(r[1])}"><h4>${badge(r)} direção ${esc(D.P[l.p][1])}<small>${l.i1 - l.i0} paragens</small></h4>${stops.join('')}</div>` +
        (nx ? `<div class="xfer" style="background:color-mix(in srgb,${esc(route(nx)[1])} 22%,transparent)">⇄ Troca em ${esc(name(l.to))} para a linha ${esc(route(nx)[0])} · ${Math.round((nx.dep - l.arr) / 60)} min de espera</div>` : '');
    }).join('');
    $('rideBody').innerHTML = `<div class="sheet-head"><h2>${esc(name(j.legs[0].from))} → ${esc(name(j.legs[j.legs.length - 1].to))}</h2><button class="round" data-close aria-label="Fechar">✕</button></div>
      <div class="ride-title">${title}</div><p>${sub}</p>${strip(j, 12)}${legs}`;
  };
  draw();
  clearInterval(openRide.timer); openRide.timer = setInterval(draw, 5000);
  $('ride').showModal();
}

/* ---------- Eventos ---------- */
document.addEventListener('click', e => {
  const c = e.target.closest('[data-close]'); if (c) { c.closest('dialog').close(); clearInterval(openRide.timer); return; }
  const r = e.target.closest('[data-id]'); if (r && !e.target.closest('dialog')) { openRide(r.dataset.id); return; }
  const f = e.target.closest('[data-fav]');
  if (f) {
    const pair = name(+sel.o.value) + '→' + name(+sel.t.value);
    store.favs = store.favs || [];
    if (f.dataset.fav === 'toggle') store.favs = store.favs.includes(pair) ? store.favs.filter(x => x !== pair) : [...store.favs, pair];
    else { const [a, b] = f.dataset.fav.split('→'); const i = D.S.findIndex(s => s[0] === a), k = D.S.findIndex(s => s[0] === b); if (i >= 0 && k >= 0) { sel.o.value = i; sel.t.value = k; } }
    save(); render();
  }
});
for (const d of document.querySelectorAll('dialog')) d.addEventListener('click', e => { if (e.target === d) { d.close(); clearInterval(openRide.timer); } });
$('hero').addEventListener('keydown', e => { if (e.key === 'Enter' && e.target.dataset.id) openRide(e.target.dataset.id); });
sel.o.addEventListener('change', render);
sel.t.addEventListener('change', render);
let spin = 0;
$('swap').addEventListener('click', () => { const a = sel.o.value; sel.o.value = sel.t.value; sel.t.value = a; spin += 180; $('swap').style.transform = `rotate(${spin}deg)`; render(); });
$('mNow').addEventListener('click', () => { mode = 'now'; $('mNow').classList.add('on'); $('mAt').classList.remove('on'); $('atLabel').textContent = 'Outra hora'; render(); });
$('at').addEventListener('focus', () => { if (!$('at').value) { const n = new Date(); $('at').value = `${n.getFullYear()}-${pad(n.getMonth() + 1)}-${pad(n.getDate())}T${pad(n.getHours())}:${pad(n.getMinutes())}`; } });
$('at').addEventListener('change', () => {
  const v = $('at').value; if (!v) return;
  const [d, t] = v.split('T'), [y, mo, da] = d.split('-').map(Number), [h, mi] = t.split(':').map(Number);
  atDate = new Date(y, mo - 1, da, h, mi); mode = 'at';
  $('mAt').classList.add('on'); $('mNow').classList.remove('on');
  $('atLabel').textContent = ymd(atDate) === ymd(new Date()) ? `Hoje, ${pad(h)}:${pad(mi)}` : `${pad(da)}/${pad(mo)}, ${pad(h)}:${pad(mi)}`;
  render();
});
$('near').addEventListener('click', () => {
  if (!navigator.geolocation) return;
  $('near').textContent = '➤ A localizar…';
  navigator.geolocation.getCurrentPosition(p => {
    const { latitude: la, longitude: lo } = p.coords, cl = Math.cos(la * Math.PI / 180);
    let best = 0, bd = Infinity;
    D.S.forEach((s, i) => { const d = (s[1] - la) ** 2 + ((s[2] - lo) * cl) ** 2; if (d < bd) { bd = d; best = i; } });
    sel.o.value = best; $('near').textContent = '➤ Perto'; render();
  }, () => { $('near').textContent = '➤ Perto'; }, { enableHighAccuracy: false, timeout: 10000, maximumAge: 60000 });
});
/* ---------- Sobre, termos, privacidade, aviso inicial ---------- */
const openDlg = id => { for (const d of document.querySelectorAll('dialog[open]')) if (d.id !== 'notice') d.close(); $(id).showModal(); };
$('aboutBtn').addEventListener('click', () => openDlg('about'));
document.addEventListener('click', e => {
  if (e.target.closest('[data-about]')) openDlg('about');
  else if (e.target.closest('[data-terms]')) openDlg('terms');
  else if (e.target.closest('[data-privacy]')) openDlg('privacy');
  else if (e.target.closest('[data-install]')) openInstall();
});
// Repositório: deduzido do endereço do GitHub Pages (utilizador.github.io/repositorio).
const repo = (() => {
  const h = location.hostname, seg = location.pathname.split('/').filter(Boolean)[0];
  return h.endsWith('.github.io') && seg ? `https://github.com/${h.split('.')[0]}/${seg}` : null;
})();
if (repo) $('repoLink').href = repo; else $('repoLink').removeAttribute('href');
$('reportLink').addEventListener('click', e => {
  if (!repo) { e.preventDefault(); openDlg('about'); return; }
  const when = mode === 'now' || !atDate ? new Date() : atDate;
  const body = `Trajeto: ${name(+sel.o.value)} → ${name(+sel.t.value)}\nData/hora consultada: ${when.toLocaleString('pt-PT')}\nVersão dos dados: ${META && META.sha256 ? META.sha256.slice(0, 12) : '?'}\n\nO que está errado:\n`;
  e.currentTarget.href = `${repo}/issues/new?title=${encodeURIComponent('Erro nos horários: ' + name(+sel.o.value) + ' → ' + name(+sel.t.value))}&body=${encodeURIComponent(body)}`;
});
if (!store.noticeOk) setTimeout(() => $('notice').showModal(), 300);
$('notice').addEventListener('cancel', e => e.preventDefault());
$('noticeOk').addEventListener('click', () => { store.noticeOk = 1; save(); $('notice').close(); maybeBanner(); });

/* ---------- Instalar no ecrã principal ---------- */
const isIOS = /iPhone|iPad|iPod/.test(navigator.userAgent) || (navigator.platform === 'MacIntel' && navigator.maxTouchPoints > 1);
const isAndroid = /Android/.test(navigator.userAgent);
let deferredPrompt = null;
window.addEventListener('beforeinstallprompt', e => { e.preventDefault(); deferredPrompt = e; $('nativeInstall').hidden = false; });
window.addEventListener('appinstalled', () => { deferredPrompt = null; $('installBanner').hidden = true; $('installPill').hidden = true; });
function setTab(t) {
  for (const b of document.querySelectorAll('.tab')) b.setAttribute('aria-selected', b.dataset.tab === t);
  for (const p of document.querySelectorAll('.tabpane')) p.hidden = p.dataset.pane !== t;
}
document.querySelectorAll('.tab').forEach(b => b.addEventListener('click', () => setTab(b.dataset.tab)));
function openInstall() { setTab(isAndroid ? 'android' : 'ios'); openDlg('installDlg'); }
$('nativeInstall').addEventListener('click', async () => {
  if (!deferredPrompt) return;
  deferredPrompt.prompt();
  try { await deferredPrompt.userChoice; } catch (e) {}
  deferredPrompt = null; $('nativeInstall').hidden = true;
});
function maybeBanner() {
  if (!standalone && (isIOS || isAndroid) && !store.bannerClosed && store.noticeOk) $('installBanner').hidden = false;
}
$('bannerClose').addEventListener('click', () => { store.bannerClosed = 1; save(); $('installBanner').hidden = true; });

const tick = () => { const n = new Date(); $('clock').textContent = pad(n.getHours()) + ':' + pad(n.getMinutes()); };
let lastMin = -1;
setInterval(() => { tick(); const m = new Date().getMinutes(); if (m !== lastMin) { lastMin = m; if (mode === 'now') render(); } }, 5000);
document.addEventListener('visibilitychange', () => { if (!document.hidden) { tick(); render(); } });

if (standalone) $('installPill').hidden = true;
maybeBanner();
if ('serviceWorker' in navigator && location.protocol === 'https:') navigator.serviceWorker.register('sw.js').catch(() => {});

/* ---------- Arranque ---------- */
async function load() {
  try {
    const [d, m] = await Promise.all([
      fetch('data/metro.json', { cache: 'no-cache' }).then(r => r.json()),
      fetch('data/meta.json', { cache: 'no-cache' }).then(r => r.json()).catch(() => null)
    ]);
    D = d; META = m;
    const dmy = d => `${pad(d.getDate())}/${pad(d.getMonth() + 1)}/${d.getFullYear()}`;
    const dmyhm = d => `${dmy(d)} às ${pad(d.getHours())}:${pad(d.getMinutes())}`;
    const upd = m && m.updated ? new Date(m.updated) : null;
    const src = m && m.source_modified ? new Date(m.source_modified) : null;
    // Fonte e data/hora da última atualização dos dados (Reg. Delegado (UE) 2017/1926, art. 8.º, n.º 3).
    const line = `Dados: Metro do Porto, S.A. (GTFS público), válidos de ${fmtDate(D.feed[0])} a ${fmtDate(D.feed[1])}` +
      (src ? ` · ficheiro atualizado pela Metro em ${dmyhm(src)}` : '') +
      (upd ? ` · obtido em ${dmyhm(upd)}` : '') + '.';
    $('status').textContent = line;
    $('dataInfo').textContent = line;
    fill(); tick(); render();
  } catch (e) {
    $('status').textContent = 'Não consegui carregar os horários. Verifica a ligação e volta a abrir.';
  }
}
load();
}
