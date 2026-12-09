const R = 6371;
const rad = (d) => (d * Math.PI) / 180;
function haversine(a, b) {
  const dLat = rad(b.lat - a.lat), dLng = rad(b.lng - a.lng);
  const x = Math.sin(dLat / 2) ** 2 + Math.cos(rad(a.lat)) * Math.cos(rad(b.lat)) * Math.sin(dLng / 2) ** 2;
  return 2 * R * Math.asin(Math.sqrt(x));
}
function bearing(a, b) {
  const y = Math.sin(rad(b.lng - a.lng)) * Math.cos(rad(b.lat));
  const x = Math.cos(rad(a.lat)) * Math.sin(rad(b.lat)) - Math.sin(rad(a.lat)) * Math.cos(rad(b.lat)) * Math.cos(rad(b.lng - a.lng));
  return ((Math.atan2(y, x) * 180) / Math.PI + 360) % 360;
}
function angleDiff(a, b) { const d = Math.abs(a - b) % 360; return d > 180 ? 360 - d : d; }
const round = (n, p = 2) => Math.round(n * 10 ** p) / 10 ** p;
const clamp = (n, a, b) => Math.max(a, Math.min(b, n));
const num = (v, d = 0) => { const n = Number(v); return Number.isFinite(n) ? n : d; };
function rng(seed) {
  return function () {
    seed |= 0; seed = (seed + 0x6d2b79f5) | 0;
    let t = Math.imul(seed ^ (seed >>> 15), 1 | seed);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}
// Project point p onto segment a-b (small-area equirectangular). Returns {t, distKm}
function projectOnSegment(p, a, b) {
  const kx = 111.32 * Math.cos(rad((a.lat + b.lat) / 2)), ky = 110.57;
  const ax = a.lng * kx, ay = a.lat * ky, bx = b.lng * kx, by = b.lat * ky, px = p.lng * kx, py = p.lat * ky;
  const dx = bx - ax, dy = by - ay; const L2 = dx * dx + dy * dy || 1;
  let t = ((px - ax) * dx + (py - ay) * dy) / L2;
  const tc = clamp(t, 0, 1);
  const cx = ax + tc * dx, cy = ay + tc * dy;
  return { t, distKm: Math.hypot(px - cx, py - cy) };
}
const nowIso = () => new Date().toISOString();
function moveToward(from, to, km) {
  const d = haversine(from, to); if (d <= km || d === 0) return { lat: to.lat, lng: to.lng };
  const f = km / d; return { lat: from.lat + (to.lat - from.lat) * f, lng: from.lng + (to.lng - from.lng) * f };
}
function inr(n) { return '₹' + Math.round(n).toLocaleString('en-IN'); }
module.exports = { haversine, bearing, angleDiff, round, clamp, num, rng, projectOnSegment, nowIso, moveToward, inr };
