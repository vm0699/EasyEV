// EasyEV mobile app REST API (/api/*)
const express = require('express');
const DB = require('./db');
const E = require('./engine');
const U = require('./util');
const A = require('./auth');
const assistant = require('./assistant');

const r = express.Router();
const db = () => DB.get();
const DEMO_SPEED = Number(process.env.DEMO_SPEED || 60); // 1 real second = 60 charging seconds
const fail = (res, code, msg) => res.status(code).json({ error: msg });
const wrap = (fn) => (req, res) => { try { const out = fn(req, res); if (out && out.then) out.catch((e) => fail(res, e.status || 500, e.message)); } catch (e) { console.error(e); fail(res, e.status || 400, e.message); } };
const err = (msg, status = 400) => { const e = new Error(msg); e.status = status; return e; };

// ---------- helpers ----------
const IST_MS = 330 * 60000;
const istDate = (d = new Date()) => new Date(d.getTime() + IST_MS).toISOString().slice(0, 10);
const istDayStart = (ymd) => new Date(new Date(ymd + 'T00:00:00Z').getTime() - IST_MS);
const myVehicles = (u) => db().vehicles.filter((v) => v.userId === u.id);
const activeVehicle = (u, vid) => db().vehicles.find((v) => v.userId === u.id && v.id === (vid || u.activeVehicleId)) || myVehicles(u)[0] || null;
const station = (id) => { const s = db().stations.find((x) => x.id === id); if (!s) throw err('Station not found', 404); return s; };
const providerOf = (id) => db().providers.find((p) => p.id === id) || { name: 'Community', color: '#64748b' };
function openFaultsBy() { const m = {}; db().faults.filter((f) => f.status !== 'resolved').forEach((f) => (m[f.stationId] = (m[f.stationId] || 0) + 1)); return m; }
function notify(userId, type, title, body, data) { db().notifications.unshift({ id: DB.id('n'), userId, type, title, body, data: data || null, read: false, createdAt: U.nowIso() }); }
const here = (req, u) => ({ lat: U.num(req.query.lat ?? req.body?.lat, u?.location?.lat ?? 13.0067), lng: U.num(req.query.lng ?? req.body?.lng, u?.location?.lng ?? 80.2206) });
const nowTemp = (p) => E.forecast(p.lat, p.lng, 1)[0].tempC;

function stationSummary(st, { lat, lng, vehicle } = {}) {
  const ofb = openFaultsBy();
  const comp = E.compatibleChargers(st, vehicle);
  const p = providerOf(st.provider);
  const hasAc = st.chargers.some((c) => c.type === 'AC'), hasDc = st.chargers.some((c) => c.type === 'DC');
  return {
    id: st.id, name: st.name, area: st.area, address: st.address, lat: st.lat, lng: st.lng, kind: st.kind,
    provider: st.provider, providerName: p.name, providerColor: p.color, chargers: st.chargers,
    connectors: [...new Set(st.chargers.map((c) => c.connector))], maxPowerKw: Math.max(...st.chargers.map((c) => c.powerKw)),
    priceFromKwh: Math.min(hasAc ? st.tariff.perKwhAc : 999, hasDc ? st.tariff.perKwhDc : 999), tariff: st.tariff,
    amenities: st.amenities, primaryAmenity: st.primaryAmenity, covered: st.covered, renewable: st.renewable,
    reliability: E.reliability(st, ofb[st.id] || 0), wait: E.waitTime(st, vehicle),
    freeCount: comp.filter((c) => c.status === 'available').length, compatibleCount: comp.length, totalCount: st.chargers.length,
    availableCount: st.chargers.filter((c) => c.status === 'available').length,
    rating: st.rating, reviewCount: st.reviewCount, openHours: st.openHours, phone: st.phone, active: st.active, offPeak: E.offPeak(st),
    distanceKm: lat != null ? U.round(U.haversine({ lat, lng }, st) * 1.3, 1) : null, queue: st.queue, avgSessionMin: st.avgSessionMin,
  };
}

// ---------- payments ----------
function luhn(n) { let s = 0, alt = false; for (let i = n.length - 1; i >= 0; i--) { let d = +n[i]; if (alt) { d *= 2; if (d > 9) d -= 9; } s += d; alt = !alt; } return s % 10 === 0; }
function pay(user, amount, method, purpose, refId, details = {}) {
  amount = U.round(amount);
  if (!(amount > 0)) throw err('Invalid amount');
  method = method || 'wallet';
  if (method === 'wallet') {
    if (user.wallet < amount) throw err(`Insufficient wallet balance (₹${Math.round(user.wallet)}). Top up or choose UPI/card.`, 402);
    user.wallet = U.round(user.wallet - amount);
    db().walletTxns.unshift({ id: DB.id('wt'), userId: user.id, type: 'debit', amount, note: details.note || purpose, createdAt: U.nowIso() });
  } else if (method === 'upi') {
    if (!/^[\w.\-]{2,}@[a-z]{2,}$/i.test(details.upiId || '')) throw err('Enter a valid UPI ID, e.g. name@okbank');
  } else if (method === 'card') {
    const n = String(details.cardNumber || '').replace(/\s/g, '');
    if (!/^\d{16}$/.test(n) || !luhn(n)) throw err('Card number is not valid');
    if (n === '4000000000000002') throw err('Payment declined by bank (test card). Try another card.', 402);
  } else if (method !== 'netbanking' && method !== 'applepay') throw err('Unsupported payment method');
  const p = { id: DB.id('pay'), userId: user.id, purpose, refId, amount, method, status: 'success', gatewayRef: 'SIM' + Date.now().toString().slice(-10), gateway: method === 'wallet' ? 'wallet' : 'simulated (Razorpay in Phase 2)', createdAt: U.nowIso() };
  db().payments.unshift(p);
  return p;
}
function invoice(user, kind, refId, stationId, lines, total, payment) {
  const subtotal = U.round(total / 1.18), gst = U.round(total - subtotal);
  const inv = { id: DB.id('inv'), number: `EEV/26-27/${db().counters.invoice++}`, userId: user.id, kind, refId, stationId, lines, subtotal, cgst: U.round(gst / 2), sgst: U.round(gst - U.round(gst / 2)), total: U.round(total), method: payment.method, paymentId: payment.id, createdAt: U.nowIso() };
  db().invoices.unshift(inv);
  return inv;
}
function refund(user, amount, note) {
  user.wallet = U.round(user.wallet + amount);
  db().walletTxns.unshift({ id: DB.id('wt'), userId: user.id, type: 'credit', amount: U.round(amount), note, createdAt: U.nowIso() });
}

// ---------- budget ----------
function spentFor(userId) {
  const logged = db().sessions.filter((x) => x.userId === userId && x.source === 'manual').map((x) => ({ purpose: 'charging', amount: x.total, createdAt: x.endedAt }));
  const pays = [...db().payments.filter((p) => p.userId === userId && p.status === 'success' && p.purpose !== 'topup'), ...logged];
  const today = istDate();
  const monthStart = istDayStart(today.slice(0, 8) + '01');
  const d = new Date(istDayStart(today)); const dow = (new Date(today + 'T00:00:00Z').getUTCDay() + 6) % 7; const weekStart = new Date(d.getTime() - dow * 86400000);
  const sum = (from) => U.round(pays.filter((p) => new Date(p.createdAt) >= from).reduce((a, p) => a + p.amount, 0));
  return { today: sum(istDayStart(today)), week: sum(weekStart), month: sum(monthStart), pays, monthStart };
}
function budgetInfo(user) {
  const b = user.budget || { daily: 0, weekly: 0, monthly: 0, alertPct: 80 };
  const s = spentFor(user.id);
  const today = istDate(); const day = +today.slice(8, 10); const [y, m] = today.split('-').map(Number); const dim = new Date(y, m, 0).getDate();
  const projected = U.round((s.month / Math.max(day, 1)) * dim);
  const pct = (a, b2) => (b2 ? Math.round((a / b2) * 100) : 0);
  const monthPays = s.pays.filter((p) => new Date(p.createdAt) >= s.monthStart);
  const byCategory = {}; monthPays.forEach((p) => (byCategory[p.purpose] = U.round((byCategory[p.purpose] || 0) + p.amount)));
  const sessions = db().sessions.filter((x) => x.userId === user.id && x.status === 'completed' && new Date(x.endedAt) >= s.monthStart);
  const dcCost = sessions.filter((x) => x.chargerType === 'DC').reduce((a, x) => a + x.total, 0);
  const dcKwh = sessions.filter((x) => x.chargerType === 'DC').reduce((a, x) => a + x.energyKwh, 0);
  const tips = [];
  if (dcKwh > 0) tips.push(`Switching half of your DC sessions to AC (~₹${Math.round(((dcCost / dcKwh) - 14) * 1.18)}/kWh cheaper) saves about ₹${Math.round(dcKwh * 0.5 * Math.max((dcCost / dcKwh) - 16, 2))} a month.`);
  tips.push('Charge after 10 PM at stations with off-peak pricing for 20% off energy.');
  if (projected > b.monthly && b.monthly) tips.push(`At this pace you will exceed your monthly budget by ₹${Math.round(projected - b.monthly)}.`);
  const daily = [];
  for (let i = 13; i >= 0; i--) { const ymd = istDate(new Date(Date.now() - i * 86400000)); const from = istDayStart(ymd), to = new Date(from.getTime() + 86400000); daily.push({ date: ymd, amount: U.round(s.pays.filter((p) => new Date(p.createdAt) >= from && new Date(p.createdAt) < to).reduce((a, p) => a + p.amount, 0)) }); }
  const status = (v, lim) => (!lim ? 'none' : v >= lim ? 'over' : v >= lim * (b.alertPct / 100) ? 'warning' : 'ok');
  return { budget: b, spent: { today: s.today, week: s.week, month: s.month }, pct: { today: pct(s.today, b.daily), week: pct(s.week, b.weekly), month: pct(s.month, b.monthly) }, status: { today: status(s.today, b.daily), week: status(s.week, b.weekly), month: status(s.month, b.monthly) }, projectedMonth: projected, byCategory, daily, tips, sessionsThisMonth: sessions.length };
}
function budgetAlert(user) {
  const b = budgetInfo(user);
  if (b.status.month === 'over') notify(user.id, 'budget', 'Monthly budget exceeded', `You have spent ₹${Math.round(b.spent.month)} of ₹${b.budget.monthly} this month.`);
  else if (b.status.month === 'warning') notify(user.id, 'budget', `${b.pct.month}% of monthly budget used`, `₹${Math.round(b.budget.monthly - b.spent.month)} left for this month.`);
}

// ---------- live charging progress ----------
function progress(s, at = Date.now()) {
  const v = s.vehicle; const eff = s.powerKw;
  if (s.status !== 'charging') return { soc: s.endSoc ?? s.targetSoc, energyKwh: s.energyKwh, minutes: s.minutes, remainingMin: 0, powerNowKw: 0, cost: s.total, done: true };
  let simMin = ((Math.min(at, s.stopAt || at) - new Date(s.startedAt).getTime() - (s.pausedMs || 0)) / 60000) * DEMO_SPEED;
  let soc = s.startSoc; let used = 0;
  while (soc < s.targetSoc) {
    const step = ((v.batteryKwh * 0.01) / E.powerAt(soc, eff, s.chargerType)) * 60;
    if (used + step > simMin) { soc += (simMin - used) / step; used = simMin; break; }
    used += step; soc += 1;
  }
  soc = Math.min(soc, s.targetSoc);
  const done = soc >= s.targetSoc - 0.001;
  let remaining = 0; for (let x = Math.ceil(soc); x < s.targetSoc; x++) remaining += ((v.batteryKwh * 0.01) / E.powerAt(x, eff, s.chargerType)) * 60;
  const energy = U.round(((v.batteryKwh * (soc - s.startSoc)) / 100) / (s.chargerType === 'DC' ? 0.93 : 0.9), 2);
  const energyCost = U.round(energy * s.ratePerKwh);
  const sub = energyCost + s.serviceFee; const total = U.round(sub * 1.18);
  return { soc: U.round(soc, 1), energyKwh: energy, minutes: Math.round(used), remainingMin: Math.round(remaining), powerNowKw: done ? 0 : U.round(E.powerAt(Math.floor(soc), eff, s.chargerType), 1), energyCost, cost: total, done, rangeAddedKm: Math.round(((v.batteryKwh * (soc - s.startSoc)) / 100 / v.effKwhPer100) * 100) };
}
function sessionView(s) {
  const st = db().stations.find((x) => x.id === s.stationId);
  return { ...s, vehicle: undefined, vehicleName: s.vehicle?.model, stationName: st?.name || s.stationNameManual, stationArea: st?.area || '', live: s.source === 'manual' ? null : progress(s), demoSpeed: DEMO_SPEED };
}

// =====================================================================
// AUTH (FR01)
// =====================================================================
r.post('/auth/otp/request', wrap(async (req, res) => {
  const phone = String(req.body.phone || '').replace(/\D/g, '').slice(-10);
  if (!/^[6-9]\d{9}$/.test(phone)) throw err('Enter a valid 10-digit Indian mobile number');
  const out = await A.requestOtp(phone);
  res.json({ ...out, phone, existing: !!db().users.find((u) => u.phone === phone) });
}));
r.post('/auth/otp/verify', wrap((req, res) => {
  const phone = String(req.body.phone || '').replace(/\D/g, '').slice(-10);
  const chk = A.checkOtp(phone, req.body.code);
  if (!chk.ok) throw err(chk.error, 401);
  let user = db().users.find((u) => u.phone === phone); let isNew = false;
  if (!user) {
    isNew = true;
    user = { id: DB.id('u'), phone, name: null, email: null, role: 'user', status: 'active', authProvider: 'phone', activeVehicleId: null, wallet: 500, prefs: { cost: 3, time: 3, reliability: 2, battery: 2, green: 1, dailyTargetSoc: 80 }, budget: { daily: 300, weekly: 1200, monthly: 4000, alertPct: 80 }, linkedProviders: ['zapgrid'], helper: { enabled: false, capabilities: [] }, emergencyContacts: [], location: { lat: 13.0067, lng: 80.2206 }, createdAt: U.nowIso() };
    db().users.push(user);
    db().walletTxns.unshift({ id: DB.id('wt'), userId: user.id, type: 'credit', amount: 500, note: 'Welcome bonus (demo credit)', createdAt: U.nowIso() });
    notify(user.id, 'system', 'Welcome to EasyEV', 'Add your EV to get personalised charging recommendations. ₹500 demo credit added to your wallet.');
  }
  user.phoneVerified = true; user.lastLoginAt = U.nowIso(); DB.save();
  res.json({ token: A.sign({ sub: user.id, role: 'user', phone: user.phone || undefined, name: user.name || undefined }), user, isNew: isNew || !user.name });
}));
r.post('/auth/social', wrap((req, res) => {
  // Phase 1: simulated Google/Apple sign-in. Phase 2: verify the provider ID token server-side.
  const { provider = 'google', email, name } = req.body;
  if (!/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(email || '')) throw err('Enter a valid email');
  let user = db().users.find((u) => u.email && u.email.toLowerCase() === email.toLowerCase()); let isNew = false;
  if (!user) {
    isNew = true;
    user = { id: DB.id('u'), phone: null, name: name || email.split('@')[0], email, role: 'user', status: 'active', authProvider: provider, activeVehicleId: null, wallet: 500, prefs: { cost: 3, time: 3, reliability: 2, battery: 2, green: 1, dailyTargetSoc: 80 }, budget: { daily: 300, weekly: 1200, monthly: 4000, alertPct: 80 }, linkedProviders: ['zapgrid'], helper: { enabled: false, capabilities: [] }, emergencyContacts: [], location: { lat: 13.0067, lng: 80.2206 }, createdAt: U.nowIso() };
    db().users.push(user);
  }
  DB.save();
  res.json({ token: A.sign({ sub: user.id, role: 'user', phone: user.phone || undefined, name: user.name || undefined }), user, isNew, needsPhone: !user.phone });
}));
r.get('/config', (req, res) => res.json({
  appName: 'EasyEV', phase: 1, demoSpeed: DEMO_SPEED, currency: 'INR',
  integrations: { sms: process.env.SMS_PROVIDER || 'console (OTP shown in app)', maps: 'OpenStreetMap / Mapbox (token)', payments: 'Simulated gateway (Razorpay in Phase 2)', weather: 'Sample forecast (live API in Phase 2)', chargers: 'Sample network + simulated live status (OCPI in Phase 2)', vehicleVerification: 'Manual admin review (VAHAN API in Phase 2)', ai: 'Intent engine (LLM in Phase 2)' },
  testCards: { success: '4111 1111 1111 1111', decline: '4000 0000 0000 0002' }, testUpi: 'demo@okaxis',
}));

// Everything below requires a signed-in user
r.use(A.requireUser);

r.get('/me', (req, res) => {
  const u = req.user;
  const active = db().sessions.find((s) => s.userId === u.id && s.status === 'charging');
  // A fresh token on every app start keeps the driver signed in (sliding 30-day expiry).
  res.json({ token: A.sign({ sub: u.id, role: 'user', phone: u.phone || undefined, name: u.name || undefined }), user: u, vehicles: myVehicles(u), activeVehicle: activeVehicle(u), unread: db().notifications.filter((n) => n.userId === u.id && !n.read).length, activeSessionId: active?.id || null, family: u.familyId ? db().families.find((f) => f.id === u.familyId)?.name : null });
});
r.put('/me', wrap((req, res) => {
  const u = req.user; const b = req.body;
  if (b.name !== undefined) { if (String(b.name).trim().length < 2) throw err('Name is too short'); u.name = String(b.name).trim(); }
  if (b.email !== undefined && b.email) { if (!/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(b.email)) throw err('Enter a valid email'); u.email = b.email.trim(); }
  if (b.prefs) u.prefs = { ...u.prefs, ...b.prefs };
  if (b.emergencyContacts) u.emergencyContacts = b.emergencyContacts.filter((c) => c.name && /^\d{10}$/.test(String(c.phone).replace(/\D/g, '').slice(-10))).slice(0, 3);
  if (b.location && Number.isFinite(b.location.lat)) u.location = { lat: b.location.lat, lng: b.location.lng };
  if (b.phone && !u.phone) u.phone = String(b.phone).replace(/\D/g, '').slice(-10);
  DB.save(); res.json({ user: u });
}));

// =====================================================================
// VEHICLES (FR02) + car verification
// =====================================================================
r.get('/catalog/vehicles', (req, res) => res.json({ catalog: db().catalog }));
r.get('/vehicles', (req, res) => res.json({ vehicles: myVehicles(req.user), activeVehicleId: req.user.activeVehicleId }));
const REG_RE = /^[A-Z]{2}\s?\d{1,2}\s?[A-Z]{0,3}\s?\d{1,4}$/i;
r.post('/vehicles', wrap((req, res) => {
  const b = req.body; const u = req.user;
  const cat = db().catalog.find((c) => c.make === b.make && c.model === b.model);
  const spec = cat || { make: b.make, model: b.model, batteryKwh: U.num(b.batteryKwh), connectors: b.connectors || ['CCS2', 'Type 2'], maxDcKw: U.num(b.maxDcKw), maxAcKw: U.num(b.maxAcKw, 7.2), effKwhPer100: U.num(b.effKwhPer100, 15), v2l: !!b.v2l };
  if (!spec.make || !spec.model) throw err('Choose manufacturer and model');
  if (!(spec.batteryKwh > 5 && spec.batteryKwh < 200)) throw err('Battery capacity must be between 5 and 200 kWh');
  if (!spec.connectors.length) throw err('Select at least one connector');
  if (b.regNo && !REG_RE.test(String(b.regNo).trim())) throw err('Registration number looks invalid (e.g. TN 09 EV 4521)');
  if (myVehicles(u).length >= 5) throw err('You can add up to 5 vehicles');
  const v = { id: DB.id('v'), userId: u.id, ...spec, nickname: b.nickname || spec.model, regNo: b.regNo ? String(b.regNo).toUpperCase().trim() : null, soc: U.clamp(U.num(b.soc, 50), 1, 100), purchaseYear: U.num(b.purchaseYear, 2024), odometerKm: U.num(b.odometerKm, 0), verification: { status: 'not_submitted' }, createdAt: U.nowIso() };
  db().vehicles.push(v);
  if (!u.activeVehicleId) u.activeVehicleId = v.id;
  DB.save(); res.json({ vehicle: v });
}));
r.put('/vehicles/:id', wrap((req, res) => {
  const v = myVehicles(req.user).find((x) => x.id === req.params.id); if (!v) throw err('Vehicle not found', 404);
  const b = req.body;
  if (b.nickname !== undefined) v.nickname = String(b.nickname).slice(0, 40);
  if (b.soc !== undefined) v.soc = U.clamp(Math.round(U.num(b.soc, v.soc)), 1, 100);
  if (b.regNo !== undefined) { if (!REG_RE.test(String(b.regNo).trim())) throw err('Registration number looks invalid'); v.regNo = String(b.regNo).toUpperCase().trim(); }
  if (b.odometerKm !== undefined) v.odometerKm = U.num(b.odometerKm, v.odometerKm);
  DB.save(); res.json({ vehicle: v });
}));
r.delete('/vehicles/:id', wrap((req, res) => {
  const u = req.user; const v = myVehicles(u).find((x) => x.id === req.params.id); if (!v) throw err('Vehicle not found', 404);
  if (db().sessions.some((s) => s.vehicleId === v.id && s.status === 'charging')) throw err('This vehicle is charging right now');
  db().vehicles = db().vehicles.filter((x) => x !== v);
  if (u.activeVehicleId === v.id) u.activeVehicleId = myVehicles(u)[0]?.id || null;
  DB.save(); res.json({ ok: true });
}));
r.post('/vehicles/:id/activate', wrap((req, res) => {
  const v = myVehicles(req.user).find((x) => x.id === req.params.id); if (!v) throw err('Vehicle not found', 404);
  req.user.activeVehicleId = v.id; DB.save(); res.json({ ok: true, activeVehicleId: v.id });
}));
r.post('/vehicles/:id/verification', wrap((req, res) => {
  const v = myVehicles(req.user).find((x) => x.id === req.params.id); if (!v) throw err('Vehicle not found', 404);
  const { regNo, ownerName, docImage, vin } = req.body;
  if (!REG_RE.test(String(regNo || '').trim())) throw err('Enter the registration number as on your RC');
  if (!ownerName || String(ownerName).trim().length < 3) throw err('Enter the owner name as on your RC');
  if (!docImage || String(docImage).length < 100) throw err('Upload a photo of your RC');
  if (String(docImage).length > 4_000_000) throw err('Image is too large (max ~3 MB)');
  const checks = [
    { label: 'Registration number format', ok: true },
    { label: 'Owner name matches profile', ok: !!req.user.name && String(ownerName).toLowerCase().split(' ')[0] === req.user.name.toLowerCase().split(' ')[0] },
    { label: 'Duplicate registration check', ok: !db().vehicles.some((x) => x.id !== v.id && x.regNo === String(regNo).toUpperCase().trim() && x.verification?.status === 'verified') },
  ];
  v.regNo = String(regNo).toUpperCase().trim(); if (vin) v.vin = String(vin).toUpperCase();
  v.verification = { status: 'pending', regNo: v.regNo, ownerName, docImage, checks, submittedAt: U.nowIso() };
  notify(req.user.id, 'vehicle', 'Verification submitted', `${v.nickname} (${v.regNo}) is under review. Usually approved within 24 hours.`);
  DB.save(); res.json({ vehicle: { ...v, verification: { ...v.verification, docImage: undefined } } });
}));

// =====================================================================
// STATIONS (FR03, FR04, FR05, FR13, FR17, FR18, FR21)
// =====================================================================
r.get('/stations', wrap((req, res) => {
  const u = req.user; const p = here(req, u); const q = req.query; const vehicle = activeVehicle(u);
  let list = db().stations.filter((s) => s.active);
  if (q.kind) list = list.filter((s) => s.kind === q.kind);
  if (q.connector) list = list.filter((s) => s.chargers.some((c) => c.connector === q.connector));
  if (q.minPower) list = list.filter((s) => s.chargers.some((c) => c.powerKw >= U.num(q.minPower)));
  if (q.amenity) list = list.filter((s) => s.amenities.includes(q.amenity));
  if (q.renewable === '1') list = list.filter((s) => s.renewable);
  if (q.covered === '1') list = list.filter((s) => s.covered);
  if (q.provider) list = list.filter((s) => s.provider === q.provider);
  if (q.linked === '1') list = list.filter((s) => (u.linkedProviders || []).includes(s.provider));
  if (q.q) { const t = String(q.q).toLowerCase(); list = list.filter((s) => (s.name + ' ' + s.area + ' ' + s.address).toLowerCase().includes(t)); }
  let out = list.map((s) => stationSummary(s, { ...p, vehicle: q.compatible === '0' ? null : vehicle }));
  if (q.compatible === '1') out = out.filter((s) => s.compatibleCount > 0);
  if (q.available === '1') out = out.filter((s) => s.freeCount > 0);
  if (q.radius) out = out.filter((s) => s.distanceKm <= U.num(q.radius));
  const sorts = { distance: (a, b) => a.distanceKm - b.distanceKm, price: (a, b) => a.priceFromKwh - b.priceFromKwh, reliability: (a, b) => b.reliability.score - a.reliability.score, power: (a, b) => b.maxPowerKw - a.maxPowerKw, rating: (a, b) => b.rating - a.rating };
  out.sort(sorts[q.sort] || sorts.distance);
  res.json({ stations: out, count: out.length, updatedAt: U.nowIso() });
}));
r.get('/stations/:id', wrap((req, res) => {
  const u = req.user; const st = station(req.params.id); const p = here(req, u); const vehicle = activeVehicle(u);
  const sum = stationSummary(st, { ...p, vehicle });
  const startSoc = U.num(req.query.startSoc, vehicle?.soc ?? 30); const tgt = U.num(req.query.targetSoc, u.prefs?.dailyTargetSoc || 80);
  const temp = nowTemp(st);
  const estimates = vehicle ? E.compatibleChargers(st, vehicle).map((c) => E.estimate(st, c, vehicle, startSoc, Math.max(tgt, startSoc + 1), new Date(), temp)) : [];
  const reviews = db().reviews.filter((x) => x.stationId === st.id).sort((a, b) => b.createdAt.localeCompare(a.createdAt)).slice(0, 10);
  const myQueue = db().queue.find((q) => q.stationId === st.id && q.userId === u.id && ['waiting', 'ready'].includes(q.status));
  const faults = db().faults.filter((f) => f.stationId === st.id && f.status !== 'resolved').map((f) => ({ id: f.id, chargerId: f.chargerId, category: f.category, createdAt: f.createdAt }));
  const relHistory = []; const rr = U.rng(st.id.split('').reduce((a, c) => a + c.charCodeAt(0), 0));
  for (let i = 6; i >= 0; i--) relHistory.push({ day: istDate(new Date(Date.now() - i * 86400000)), uptime: U.round(Math.min(100, st.reliability.uptime30d + (rr() - 0.5) * 6), 1) });
  res.json({ station: sum, estimates, reviews, myQueue: myQueue || null, openFaults: faults, reliabilityHistory: relHistory, temperatureC: temp, vehicle });
}));
r.get('/stations/:id/estimate', wrap((req, res) => {
  const u = req.user; const st = station(req.params.id); const v = activeVehicle(u, req.query.vehicleId); if (!v) throw err('Add a vehicle first');
  const ch = st.chargers.find((c) => c.id === req.query.chargerId) || E.bestCharger(st, v); if (!ch) throw err('No compatible charger at this station');
  const at = req.query.at ? new Date(req.query.at) : new Date();
  res.json({ estimate: E.estimate(st, ch, v, U.num(req.query.startSoc, v.soc), U.num(req.query.targetSoc, 80), at, nowTemp(st)) });
}));
r.post('/stations/:id/reviews', wrap((req, res) => {
  const st = station(req.params.id); const rating = U.clamp(Math.round(U.num(req.body.rating, 0)), 1, 5);
  const rv = { id: DB.id('rv'), stationId: st.id, userId: req.user.id, name: req.user.name || 'EasyEV user', rating, text: String(req.body.text || '').slice(0, 400), createdAt: U.nowIso() };
  db().reviews.unshift(rv); st.rating = U.round((st.rating * st.reviewCount + rating) / (st.reviewCount + 1), 1); st.reviewCount++;
  DB.save(); res.json({ review: rv });
}));
// FR05 cost comparison across stations & providers
r.get('/compare', wrap((req, res) => {
  const u = req.user; const p = here(req, u); const v = activeVehicle(u); if (!v) throw err('Add a vehicle first');
  // Drivers rarely know where they will stop, so compare per step of battery (default 10% of capacity).
  const step = U.clamp(Math.round(U.num(req.query.stepPct, 10)), 5, 100); const startSoc = U.clamp(Math.round(U.num(v.soc, 30)), 10, Math.max(10, 90 - step)); const tgt = Math.min(100, startSoc + step); const radius = U.num(req.query.radius, 12);
  const at = req.query.at ? new Date(req.query.at) : new Date();
  const rows = [];
  for (const st of db().stations.filter((s) => s.active)) {
    const d = U.haversine(p, st) * 1.3; if (d > radius) continue;
    for (const type of ['DC', 'AC']) {
      const ch = E.compatibleChargers(st, v).filter((c) => c.type === type && c.status !== 'faulty').sort((a, b) => b.powerKw - a.powerKw)[0];
      if (!ch) continue;
      const est = E.estimate(st, ch, v, startSoc, tgt, at);
      const stepCost = U.round(est.energyCost * 1.18); const sessionFee = U.round((est.serviceFee + est.parkingFee) * 1.18);
      rows.push({ stationId: st.id, name: st.name, area: st.area, providerName: providerOf(st.provider).name, providerColor: providerOf(st.provider).color, distanceKm: U.round(d, 1), chargerType: type, powerKw: E.effectivePower(ch, v), ratePerKwh: est.ratePerKwh, energyKwh: est.energyKwh, stepCost, stepMinutes: est.minutes, sessionFee, total: stepCost, minutes: est.minutes, offPeak: est.offPeak, renewable: !!st.renewable });
    }
  }
  rows.sort((a, b) => a.total - b.total);
  const byProvider = {}; rows.forEach((r2) => { const k = r2.providerName; if (!byProvider[k] || byProvider[k].total > r2.total) byProvider[k] = r2; });
  res.json({ rows, cheapest: rows[0] || null, priciest: rows[rows.length - 1] || null, byProvider: Object.values(byProvider), stepPct: step, stepKwh: U.round(v.batteryKwh * step / 100, 1), vehicle: { model: v.model, batteryKwh: v.batteryKwh } });
}));

// FR09 smart recommendations
r.post('/recommendations', wrap((req, res) => {
  const u = req.user; const p = here(req, u); const v = activeVehicle(u, req.body.vehicleId); if (!v) throw err('Add a vehicle first');
  const prefs = { ...u.prefs, ...(req.body.prefs || {}) };
  if (req.body.savePrefs) { u.prefs = prefs; DB.save(); }
  const rows = E.recommend(db().stations, { ...p, vehicle: v, prefs, radiusKm: U.num(req.body.radiusKm, 20), openFaultsBy: openFaultsBy(), tempC: nowTemp(p), sortBy: req.body.sortBy });
  res.json({ prefs, vehicle: v, results: rows.map((x) => ({ station: stationSummary(x.station, { ...p, vehicle: v }), chargerId: x.charger.id, charger: x.charger, estimate: x.est, wait: x.wait, reliability: x.rel, distanceKm: x.distanceKm, driveMin: x.driveMin, totalMin: x.totalMin, score: x.score, reasons: x.reasons })) });
}));

// FR10 smart queue
r.post('/stations/:id/queue', wrap((req, res) => {
  const u = req.user; const st = station(req.params.id); const v = activeVehicle(u);
  if (db().queue.find((q) => q.userId === u.id && ['waiting', 'ready'].includes(q.status))) throw err('You are already in a queue. Leave it first.');
  const comp = E.compatibleChargers(st, v);
  if (!comp.length) throw err('No compatible charger at this station');
  const ahead = db().queue.filter((q) => q.stationId === st.id && q.status === 'waiting').length + st.queue;
  const entry = { id: DB.id('q'), stationId: st.id, userId: u.id, vehicleId: v?.id, connector: comp[0].connector, joinedAt: U.nowIso(), status: 'waiting', aheadAtJoin: ahead };
  db().queue.push(entry); notify(u.id, 'queue', 'You joined the queue', `${st.name}: ${ahead} ahead of you. We will notify you when a charger is free.`);
  DB.save(); res.json({ entry: queueView(entry) });
}));
function queueView(q) {
  const st = db().stations.find((s) => s.id === q.stationId);
  const mine = db().queue.filter((x) => x.stationId === q.stationId && x.status === 'waiting');
  const position = q.status === 'ready' ? 0 : mine.indexOf(q) + 1 + Math.max(0, Math.min(st.queue, q.aheadAtJoin));
  const working = st.chargers.filter((c) => c.connector === q.connector && c.status !== 'faulty').length || 1;
  return { ...q, stationName: st.name, position, estWaitMin: q.status === 'ready' ? 0 : Math.max(2, Math.ceil((position * st.avgSessionMin) / working * 0.5)), freeChargers: st.chargers.filter((c) => c.connector === q.connector && c.status === 'available').length };
}
r.get('/queue', (req, res) => res.json({ entries: db().queue.filter((q) => q.userId === req.user.id && ['waiting', 'ready'].includes(q.status)).map(queueView) }));
r.delete('/queue/:id', wrap((req, res) => {
  const q = db().queue.find((x) => x.id === req.params.id && x.userId === req.user.id); if (!q) throw err('Queue entry not found', 404);
  q.status = 'left'; DB.save(); res.json({ ok: true });
}));

// FR13 fault reporting
r.post('/faults', wrap((req, res) => {
  const st = station(req.body.stationId); const ch = st.chargers.find((c) => c.id === req.body.chargerId);
  const cats = ['not_starting', 'connector_damaged', 'slow_charging', 'payment', 'blocked_bay', 'display', 'other'];
  if (!cats.includes(req.body.category)) throw err('Choose a fault category');
  const f = { id: DB.id('flt'), stationId: st.id, chargerId: ch?.id || null, userId: req.user.id, category: req.body.category, note: String(req.body.note || '').slice(0, 500), photo: req.body.photo ? String(req.body.photo).slice(0, 3_000_000) : null, status: 'open', createdAt: U.nowIso() };
  db().faults.unshift(f); st.reliability.faults30d++;
  if (ch && ['not_starting', 'connector_damaged'].includes(f.category)) { ch.status = 'faulty'; ch.statusSource = 'user'; }
  notify(req.user.id, 'fault', 'Thanks for reporting', `Your report for ${st.name} was sent to the operator. Reliability scores update live.`);
  DB.save(); res.json({ fault: { ...f, photo: undefined }, reliability: E.reliability(st, openFaultsBy()[st.id] || 0) });
}));
r.get('/faults/mine', (req, res) => res.json({ faults: db().faults.filter((f) => f.userId === req.user.id).map((f) => ({ ...f, photo: undefined, stationName: db().stations.find((s) => s.id === f.stationId)?.name })) }));

// =====================================================================
// RESERVATIONS (FR06) + PAYMENTS (FR07)
// =====================================================================
function overlaps(aStart, aMin, bStart, bMin) { const a1 = new Date(aStart).getTime(), a2 = a1 + aMin * 60000, b1 = new Date(bStart).getTime(), b2 = b1 + bMin * 60000; return a1 < b2 && b1 < a2; }
function chargerFree(chargerId, startAt, durationMin, ignoreId) {
  return !db().bookings.some((b) => b.id !== ignoreId && b.chargerId === chargerId && ['confirmed', 'active'].includes(b.status) && overlaps(b.startAt, b.durationMin, startAt, durationMin));
}
r.get('/stations/:id/slots', wrap((req, res) => {
  const st = station(req.params.id); const ch = st.chargers.find((c) => c.id === req.query.chargerId) || st.chargers[0];
  const ymd = /^\d{4}-\d{2}-\d{2}$/.test(req.query.date || '') ? req.query.date : istDate();
  const dur = U.clamp(U.num(req.query.durationMin, 60), 30, 240); const start = istDayStart(ymd); const slots = [];
  for (let i = 0; i < 48; i++) {
    const t = new Date(start.getTime() + i * 30 * 60000);
    const past = t.getTime() < Date.now() + 10 * 60000;
    const ok = !past && ch.status !== 'faulty' && chargerFree(ch.id, t.toISOString(), dur);
    if (st.openHours !== '24x7') { const h = (t.getUTCHours() * 60 + t.getUTCMinutes() + 330) % 1440; if (h < 360 || h + dur > 1380) continue; }
    slots.push({ startAt: t.toISOString(), label: new Date(t.getTime() + IST_MS).toISOString().slice(11, 16), available: ok, past });
  }
  res.json({ date: ymd, chargerId: ch.id, durationMin: dur, slots, chargerStatus: ch.status });
}));
const RES_FEE = 50;
r.post('/bookings', wrap((req, res) => {
  const u = req.user; const b = req.body; const st = station(b.stationId); const v = activeVehicle(u, b.vehicleId); if (!v) throw err('Add a vehicle first');
  const ch = st.chargers.find((c) => c.id === b.chargerId); if (!ch) throw err('Choose a charger');
  if (!v.connectors.includes(ch.connector)) throw err(`${v.model} does not support ${ch.connector}`);
  if (ch.status === 'faulty') throw err('This charger is out of service');
  const startAt = new Date(b.startAt); if (isNaN(startAt) || startAt.getTime() < Date.now() - 5 * 60000) throw err('Choose a future time slot');
  if (startAt.getTime() > Date.now() + 7 * 86400000) throw err('Bookings are open up to 7 days ahead');
  const dur = U.clamp(Math.round(U.num(b.durationMin, 60)), 30, 240);
  if (!chargerFree(ch.id, startAt.toISOString(), dur)) throw err('That slot was just taken. Pick another time.', 409);
  if (db().bookings.filter((x) => x.userId === u.id && x.status === 'confirmed').length >= 3) throw err('You can hold up to 3 upcoming bookings');
  const id = DB.id('bk'); const code = 'EEV-' + Math.random().toString(36).slice(2, 6).toUpperCase();
  const est = E.estimate(st, ch, v, U.num(b.startSoc, v.soc), U.num(b.targetSoc, 80), startAt);
  const p = pay(u, RES_FEE, b.payMethod, 'reservation', id, { ...b, note: `Reservation at ${st.name}` });
  const bk = { id, code, userId: u.id, vehicleId: v.id, stationId: st.id, chargerId: ch.id, connector: ch.connector, startAt: startAt.toISOString(), durationMin: dur, targetSoc: est.targetSoc, status: 'confirmed', reservationFee: RES_FEE, paymentId: p.id, estimate: est, createdAt: U.nowIso(), history: [{ at: U.nowIso(), action: 'created' }] };
  db().bookings.unshift(bk);
  const inv = invoice(u, 'reservation', id, st.id, [{ label: 'Reservation fee (adjusted against your session)', amount: U.round(RES_FEE / 1.18) }], RES_FEE, p);
  notify(u.id, 'booking', 'Booking confirmed', `${st.name} · ${ch.label} (${ch.connector} ${ch.powerKw} kW) · code ${code}`, { bookingId: id });
  DB.save(); res.json({ booking: bookingView(bk), payment: p, invoice: inv });
}));
function bookingView(b) {
  const st = db().stations.find((s) => s.id === b.stationId); const ch = st?.chargers.find((c) => c.id === b.chargerId);
  const mins = (new Date(b.startAt).getTime() - Date.now()) / 60000;
  return { ...b, stationName: st?.name, stationArea: st?.area, lat: st?.lat, lng: st?.lng, charger: ch, canModify: b.status === 'confirmed' && mins > 15, canCancel: b.status === 'confirmed', freeCancel: mins > 30, canStart: b.status === 'confirmed' && mins < 30 && mins > -20 };
}
r.get('/bookings', (req, res) => res.json({ bookings: db().bookings.filter((b) => b.userId === req.user.id).map(bookingView) }));
r.get('/bookings/:id', wrap((req, res) => { const b = db().bookings.find((x) => x.id === req.params.id && x.userId === req.user.id); if (!b) throw err('Booking not found', 404); res.json({ booking: bookingView(b) }); }));
r.put('/bookings/:id', wrap((req, res) => {
  const b = db().bookings.find((x) => x.id === req.params.id && x.userId === req.user.id); if (!b) throw err('Booking not found', 404);
  if (!bookingView(b).canModify) throw err('This booking can no longer be modified (less than 15 min to start)');
  const st = station(b.stationId); const ch = st.chargers.find((c) => c.id === (req.body.chargerId || b.chargerId)); if (!ch) throw err('Charger not found');
  const startAt = req.body.startAt ? new Date(req.body.startAt) : new Date(b.startAt); const dur = U.clamp(U.num(req.body.durationMin, b.durationMin), 30, 240);
  if (startAt.getTime() < Date.now()) throw err('Choose a future time');
  if (!chargerFree(ch.id, startAt.toISOString(), dur, b.id)) throw err('That slot is not available', 409);
  b.history.push({ at: U.nowIso(), action: 'modified', from: { startAt: b.startAt, durationMin: b.durationMin, chargerId: b.chargerId } });
  b.chargerId = ch.id; b.connector = ch.connector; b.startAt = startAt.toISOString(); b.durationMin = dur; if (req.body.targetSoc) b.targetSoc = U.clamp(U.num(req.body.targetSoc), 20, 100);
  notify(req.user.id, 'booking', 'Booking updated', `${st.name} · new time saved. Code ${b.code}`, { bookingId: b.id });
  DB.save(); res.json({ booking: bookingView(b) });
}));
r.post('/bookings/:id/cancel', wrap((req, res) => {
  const b = db().bookings.find((x) => x.id === req.params.id && x.userId === req.user.id); if (!b) throw err('Booking not found', 404);
  if (b.status !== 'confirmed') throw err('Only upcoming bookings can be cancelled');
  const v = bookingView(b); b.status = 'cancelled'; b.cancelReason = req.body.reason || null; b.history.push({ at: U.nowIso(), action: 'cancelled' });
  let refunded = 0; if (v.freeCancel) { refunded = b.reservationFee; refund(req.user, refunded, `Refund: booking ${b.code} cancelled`); }
  notify(req.user.id, 'booking', 'Booking cancelled', refunded ? `₹${refunded} refunded to your wallet.` : 'Cancelled within 30 min of start, so the reservation fee is not refundable.');
  DB.save(); res.json({ booking: bookingView(b), refunded });
}));

r.get('/wallet', (req, res) => res.json({ balance: req.user.wallet, txns: db().walletTxns.filter((t) => t.userId === req.user.id).slice(0, 60), payments: db().payments.filter((p) => p.userId === req.user.id).slice(0, 30) }));
r.post('/wallet/topup', wrap((req, res) => {
  const amt = U.num(req.body.amount); if (!(amt >= 100 && amt <= 10000)) throw err('Top-up must be between ₹100 and ₹10,000');
  if (req.body.method === 'wallet') throw err('Choose UPI, card, Apple Pay or net banking');
  const p = pay(req.user, amt, req.body.method, 'topup', null, req.body);
  refund(req.user, amt, `Wallet top-up (${p.method.toUpperCase()})`);
  notify(req.user.id, 'wallet', 'Wallet topped up', `₹${amt} added. New balance ₹${Math.round(req.user.wallet)}.`);
  DB.save(); res.json({ balance: req.user.wallet, payment: p });
}));
r.get('/invoices', (req, res) => res.json({ invoices: db().invoices.filter((i) => i.userId === req.user.id).map((i) => ({ ...i, stationName: db().stations.find((s) => s.id === i.stationId)?.name || (i.kind === 'rescue' ? 'EV Rescue Circle' : i.kind === 'community' ? 'Community charger' : i.kind === 'swap' ? 'C2C Battery Swap' : '') })) }));
r.get('/invoices/:id', wrap((req, res) => {
  const i = db().invoices.find((x) => x.id === req.params.id && x.userId === req.user.id); if (!i) throw err('Invoice not found', 404);
  const st = db().stations.find((s) => s.id === i.stationId);
  res.json({ invoice: { ...i, stationName: st?.name, stationAddress: st?.address, provider: st ? providerOf(st.provider).name : null }, seller: { name: 'EasyEV Mobility (Phase 1 demo)', gstin: '33AAAAA0000A1Z5 (sample)', address: 'Chennai, Tamil Nadu', sac: '998714' }, buyer: { name: req.user.name, phone: req.user.phone, email: req.user.email } });
}));

// =====================================================================
// CHARGING SESSIONS + HISTORY (FR08)
// =====================================================================
r.post('/sessions/start', wrap((req, res) => {
  const u = req.user; const b = req.body; const st = station(b.stationId); const v = activeVehicle(u, b.vehicleId); if (!v) throw err('Add a vehicle first');
  if (db().sessions.some((s) => s.userId === u.id && s.status === 'charging')) throw err('You already have an active charging session');
  const ch = st.chargers.find((c) => c.id === b.chargerId); if (!ch) throw err('Charger not found');
  if (!v.connectors.includes(ch.connector)) throw err(`${v.model} does not support ${ch.connector}`);
  const booking = db().bookings.find((x) => x.userId === u.id && x.status === 'confirmed' && x.chargerId === ch.id && Math.abs(new Date(x.startAt).getTime() - Date.now()) < 45 * 60000);
  if (ch.status === 'faulty') throw err('This charger is out of service. Please report or choose another.');
  if (ch.status === 'occupied') throw err('This charger is in use. Join the queue or pick another.');
  const held = db().queue.find((q) => q.userId === u.id && q.status === 'ready' && q.heldChargerId === ch.id);
  if (ch.status === 'reserved' && !booking && !held) throw err('This charger is reserved. Choose an available one.');
  const startSoc = U.clamp(Math.round(U.num(b.startSoc, v.soc)), 0, 99); const targetSoc = U.clamp(Math.round(U.num(b.targetSoc, 80)), startSoc + 1, 100);
  const power = E.effectivePower(ch, v); if (power <= 0) throw err('This charger cannot charge your vehicle');
  const s = { id: DB.id('ses'), userId: u.id, vehicleId: v.id, vehicle: { batteryKwh: v.batteryKwh, effKwhPer100: v.effKwhPer100, model: v.model }, stationId: st.id, chargerId: ch.id, connector: ch.connector, chargerType: ch.type, powerKw: power, startSoc, targetSoc, ratePerKwh: E.rateFor(st, ch), serviceFee: st.tariff.serviceFee || 0, status: 'charging', startedAt: U.nowIso(), bookingId: booking?.id || null, renewablePct: st.renewable ? st.renewable.solarPct : 0, notifiedDone: false };
  db().sessions.unshift(s); ch.status = 'occupied'; ch.statusSource = 'session';
  if (booking) { booking.status = 'active'; booking.history.push({ at: U.nowIso(), action: 'session_started' }); }
  db().queue.filter((q) => q.userId === u.id && ['waiting', 'ready'].includes(q.status)).forEach((q) => (q.status = 'served'));
  notify(u.id, 'charging', 'Charging started', `${st.name} · ${ch.connector} ${power} kW · ${startSoc}% → ${targetSoc}%`);
  DB.save(); res.json({ session: sessionView(s) });
}));
// Log a charge done at a station (started and paid on the charger or operator app). Feeds history, budget and battery care.
r.post('/charges/log', wrap((req, res) => {
  const u = req.user; const b = req.body; const v = activeVehicle(u, b.vehicleId); if (!v) throw err('Add a vehicle first');
  const st = b.stationId ? db().stations.find((x) => x.id === b.stationId) : null;
  const energy = U.round(U.num(b.energyKwh, 0), 2); const total = U.round(U.num(b.amount, 0));
  if (energy <= 0 || energy > 200) throw err('Enter the kWh charged (shown on the charger or receipt)');
  if (total < 0 || total > 20000) throw err('Enter the amount you paid');
  const minutes = U.clamp(Math.round(U.num(b.minutes, 0)), 0, 1440);
  // The driver's reading after charging is the truth; the start is worked back from the energy added.
  const added = energy * 0.92 / v.batteryKwh * 100;
  const hasEnd = b.endSoc !== undefined && b.endSoc !== null && b.endSoc !== '';
  const endSoc = U.clamp(Math.round(hasEnd ? U.num(b.endSoc, v.soc) : v.soc + added), 1, 100);
  const startSoc = U.clamp(Math.round(U.num(b.startSoc, hasEnd ? endSoc - added : v.soc)), 0, endSoc);
  const type = b.chargerType === 'AC' ? 'AC' : 'DC';
  const ended = new Date(); const started = new Date(ended.getTime() - minutes * 60000);
  const s = { id: DB.id('ses'), userId: u.id, vehicleId: v.id, source: 'manual', stationId: st?.id || null, stationNameManual: st ? null : String(b.stationName || 'Other charger').slice(0, 80), chargerType: type, connector: null, powerKw: minutes ? U.round(energy / (minutes / 60), 1) : null, startSoc, targetSoc: endSoc, endSoc, energyKwh: energy, minutes, ratePerKwh: U.round(total / energy, 2), energyCost: U.round(total / 1.18), serviceFee: 0, idleFee: 0, gst: U.round(total - total / 1.18), total, paid: total, status: 'completed', startedAt: started.toISOString(), endedAt: ended.toISOString(), renewablePct: st?.renewable ? st.renewable.solarPct : 0, bookingId: b.bookingId || null };
  db().sessions.unshift(s); v.soc = endSoc;
  if (s.bookingId) { const bk = db().bookings.find((x) => x.id === s.bookingId && x.userId === u.id); if (bk && ['confirmed', 'active'].includes(bk.status)) { bk.status = 'completed'; bk.history.push({ at: U.nowIso(), action: 'charge_logged' }); } }
  budgetAlert(u);
  DB.save(); res.json({ session: sessionView(s) });
}));
r.get('/sessions/active', (req, res) => { const s = db().sessions.find((x) => x.userId === req.user.id && x.status === 'charging'); res.json({ session: s ? sessionView(s) : null }); });
r.get('/sessions', (req, res) => {
  const list = db().sessions.filter((s) => s.userId === req.user.id && s.status === 'completed').sort((a, b) => b.endedAt.localeCompare(a.endedAt)).map((s) => sessionView(s));
  res.json({ sessions: list });
});
r.get('/sessions/:id', wrap((req, res) => { const s = db().sessions.find((x) => x.id === req.params.id && x.userId === req.user.id); if (!s) throw err('Session not found', 404); res.json({ session: sessionView(s) }); }));
// Freeze the meter when the driver taps Stop, so the amount shown at checkout is what gets charged.
r.post('/sessions/:id/halt', wrap((req, res) => {
  const s = db().sessions.find((x) => x.id === req.params.id && x.userId === req.user.id); if (!s) throw err('Session not found', 404);
  if (s.status !== 'charging') throw err('Session already ended');
  if (!s.stopAt) s.stopAt = Date.now();
  DB.save(); res.json({ session: sessionView(s) });
}));
// Driver backed out of checkout: continue charging (paused time is not billed).
r.post('/sessions/:id/resume', wrap((req, res) => {
  const s = db().sessions.find((x) => x.id === req.params.id && x.userId === req.user.id); if (!s) throw err('Session not found', 404);
  if (s.status === 'charging' && s.stopAt) { s.pausedMs = (s.pausedMs || 0) + (Date.now() - s.stopAt); delete s.stopAt; }
  DB.save(); res.json({ session: sessionView(s) });
}));
r.post('/sessions/:id/stop', wrap((req, res) => {
  const u = req.user; const s = db().sessions.find((x) => x.id === req.params.id && x.userId === u.id); if (!s) throw err('Session not found', 404);
  if (s.status !== 'charging') throw err('Session already ended');
  const pr = progress(s); const st = station(s.stationId); const ch = st.chargers.find((c) => c.id === s.chargerId);
  const booking = s.bookingId ? db().bookings.find((b) => b.id === s.bookingId) : null;
  const credit = booking ? booking.reservationFee : 0;
  const gross = Math.max(pr.cost, 1); const due = U.round(Math.max(gross - credit, 1));
  const method = req.body.payMethod || 'wallet';
  const p = pay(u, due, method, 'charging', s.id, { ...req.body, note: `Charging at ${st.name}` });
  Object.assign(s, { status: 'completed', endedAt: U.nowIso(), endSoc: Math.round(pr.soc), energyKwh: pr.energyKwh, minutes: pr.minutes, energyCost: pr.energyCost, idleFee: 0, gst: U.round(gross - gross / 1.18), total: gross, paid: due, reservationCredit: credit });
  const lines = [{ label: `Energy ${pr.energyKwh} kWh × ₹${s.ratePerKwh}`, amount: pr.energyCost }, { label: 'Service fee', amount: s.serviceFee }];
  if (credit) lines.push({ label: 'Less: reservation fee paid', amount: -U.round(credit / 1.18) });
  const inv = invoice(u, 'charging', s.id, st.id, lines, due, p); s.invoiceId = inv.id;
  if (ch && ch.statusSource === 'session') { ch.status = 'available'; ch.statusSource = 'operator'; }
  if (booking) { booking.status = 'completed'; booking.history.push({ at: U.nowIso(), action: 'completed' }); }
  const v = db().vehicles.find((x) => x.id === s.vehicleId); if (v) v.soc = Math.round(pr.soc);
  notify(u.id, 'charging', 'Charging complete', `${pr.energyKwh} kWh · ₹${due} paid · invoice ${inv.number}`, { invoiceId: inv.id });
  budgetAlert(u);
  DB.save(); res.json({ session: sessionView(s), invoice: inv, payment: p });
}));
r.get('/history/stats', (req, res) => {
  const u = req.user; const period = req.query.period || 'month';
  const days = period === 'week' ? 7 : period === 'year' ? 365 : 30;
  const from = Date.now() - days * 86400000;
  const list = db().sessions.filter((s) => s.userId === u.id && s.status === 'completed' && new Date(s.endedAt).getTime() >= from);
  const sum = (k) => U.round(list.reduce((a, s) => a + (s[k] || 0), 0));
  const energy = sum('energyKwh'), spend = sum('total'), minutes = sum('minutes');
  const buckets = []; const bucketDays = period === 'year' ? 30 : period === 'month' ? 5 : 1; const nb = Math.ceil(days / bucketDays);
  for (let i = nb - 1; i >= 0; i--) {
    const b1 = Date.now() - (i + 1) * bucketDays * 86400000, b2 = Date.now() - i * bucketDays * 86400000;
    const inB = list.filter((s) => { const t = new Date(s.endedAt).getTime(); return t >= b1 && t < b2; });
    buckets.push({ label: istDate(new Date(b2 - 1)).slice(5), energy: U.round(inB.reduce((a, s) => a + s.energyKwh, 0), 1), spend: U.round(inB.reduce((a, s) => a + s.total, 0)) });
  }
  const byStation = {}; list.forEach((s) => { const n = db().stations.find((x) => x.id === s.stationId)?.name || s.stationNameManual || 'Other charger'; byStation[n] = byStation[n] || { name: n, sessions: 0, spend: 0 }; byStation[n].sessions++; byStation[n].spend = U.round(byStation[n].spend + s.total); });
  const v = activeVehicle(u); const km = v ? Math.round((energy * 0.92) / v.effKwhPer100 * 100) : 0;
  const greenKwh = U.round(list.reduce((a, s) => a + s.energyKwh * (s.renewablePct || 0) / 100, 0), 1);
  res.json({ period, sessions: list.length, energyKwh: energy, spend, minutes, avgCostPerKwh: energy ? U.round(spend / energy) : 0, avgSessionMin: list.length ? Math.round(minutes / list.length) : 0, kmCharged: km, petrolSaved: Math.round(km / 15 * 103 - spend), co2SavedKg: U.round(km * 0.12 - (energy - greenKwh) * 0.71 * 0.3, 1), greenKwh, dcShare: list.length ? Math.round(list.filter((s) => s.chargerType === 'DC').length / list.length * 100) : 0, buckets, topStations: Object.values(byStation).sort((a, b) => b.sessions - a.sessions).slice(0, 5) });
});

// =====================================================================
// BATTERY (FR11), CLIMATE (FR12), WEATHER RISK (novelty), BUDGET (FR14)
// =====================================================================
r.post('/battery/advice', wrap((req, res) => {
  const u = req.user; const v = activeVehicle(u, req.body.vehicleId); if (!v) throw err('Add a vehicle first');
  const p = here(req, u); const temp = U.num(req.body.tempC, nowTemp(p));
  const adv = E.batteryAdvice(v, { startSoc: U.num(req.body.startSoc, v.soc), targetSoc: U.num(req.body.targetSoc, 100), chargerPowerKw: U.num(req.body.chargerPowerKw, 0) || undefined, tempC: temp, tripTomorrow: !!req.body.tripTomorrow, sessionsLast30: db().sessions.filter((s) => s.userId === u.id && s.status === 'completed').slice(0, 20) });
  res.json({ advice: adv, vehicle: v });
}));
r.get('/climate', wrap((req, res) => {
  const u = req.user; const p = here(req, u); const v = activeVehicle(u);
  const adv = E.climateAdvice(E.forecast(p.lat, p.lng, 24));
  const covered = db().stations.filter((s) => s.active && s.covered && s.kind === 'city').map((s) => stationSummary(s, { ...p, vehicle: v })).filter((s) => s.compatibleCount > 0).sort((a, b) => a.distanceKm - b.distanceKm).slice(0, 5);
  res.json({ ...adv, coveredStations: covered, recommendedPowerKw: v ? U.round(Math.max(v.batteryKwh * adv.maxCRate, v.maxAcKw), 1) : null });
}));
r.get('/weather', wrap((req, res) => {
  const p = here(req, req.user); const fc = E.forecast(p.lat, p.lng, 48);
  res.json({ location: p, now: fc[0], hourly: fc, source: 'EasyEV sample forecast (live weather API in Phase 2)' });
}));
r.post('/weather/drive-risk', wrap((req, res) => {
  const u = req.user; const b = req.body; const origin = here(req, u);
  let dest = b.destination; let area = b.area;
  if (!dest && area) dest = db().places.find((x) => x.name.startsWith(area)) || db().stations.find((s) => s.area === area);
  if (!dest || !Number.isFinite(dest.lat)) throw err('Choose a destination');
  area = area || Object.keys(db().floodRisk).find((a) => (dest.name || '').startsWith(a)) || dest.name || 'Destination';
  res.json(E.driveRisk({ origin, destination: dest, destArea: area, floodRisk: db().floodRisk, departAt: b.departAt, vehicle: activeVehicle(u) }));
}));
r.get('/budget', (req, res) => res.json(budgetInfo(req.user)));
r.put('/budget', wrap((req, res) => {
  const b = req.body; const cur = req.user.budget || {};
  const v = (x, d) => (x === undefined ? d : U.clamp(Math.round(U.num(x, d)), 0, 100000));
  req.user.budget = { daily: v(b.daily, cur.daily), weekly: v(b.weekly, cur.weekly), monthly: v(b.monthly, cur.monthly), alertPct: U.clamp(v(b.alertPct, cur.alertPct || 80), 50, 100) };
  DB.save(); res.json(budgetInfo(req.user));
}));

// =====================================================================
// EV RESCUE CIRCLE (novelty, C2C) + EMERGENCY (FR15)
// =====================================================================
const CAP_LABEL = { tow: 'Flat-bed tow for cars', bike_tow: 'Pickup for scooters / e-rickshaws', tyre: 'Tyre / puncture help', mechanic: 'Mechanic / 12 V jump-start', van: 'Partner rescue van' };
// What can help, by problem and vehicle class. An empty battery cannot be fixed on the spot: the EV is towed to the nearest charger.
function typeNeeds(type, cls) {
  const tow = cls === 'car' ? 'tow' : 'bike_tow';
  const base = { low_battery: [tow], flat_tyre: ['tyre'], breakdown: ['mechanic', tow], accident: [tow] }[type];
  return base ? [...base, 'van'] : null;
}
const TYPE_NEEDS = { low_battery: 1, flat_tyre: 1, breakdown: 1, accident: 1 };
function helperView(h, p) { return { id: h.id, name: h.name, vehicle: h.helper.vehicle, capabilities: h.helper.capabilities, capabilityLabels: h.helper.capabilities.map((c) => CAP_LABEL[c]), rating: h.helper.rating, rescues: h.helper.rescues, fee: h.helper.fee || 199, lat: h.helper.lat, lng: h.helper.lng, distanceKm: p ? U.round(U.haversine(p, h.helper), 1) : null, partner: h.role === 'partner' }; }
function rescueView(rq) {
  const helper = rq.helperId ? db().users.find((x) => x.id === rq.helperId) : null;
  const requester = db().users.find((x) => x.id === rq.userId);
  return { ...rq, helper: helper ? helperView(helper, rq) : null, requesterName: requester?.name, requesterPhone: rq.status === 'accepted' || rq.status === 'arrived' ? requester?.phone : undefined, distanceKm: helper ? U.round(U.haversine(rq, helper.helper), 2) : null };
}
r.get('/rescue/helpers', (req, res) => {
  const p = here(req, req.user);
  const list = db().users.filter((x) => x.helper?.enabled && x.id !== req.user.id && x.helper.lat).map((h) => helperView(h, p)).filter((h) => h.distanceKm <= 25).sort((a, b) => a.distanceKm - b.distanceKm);
  res.json({ helpers: list, capabilityLabels: CAP_LABEL });
});
r.post('/rescue/requests', wrap((req, res) => {
  const u = req.user; const p = here(req, u); const b = req.body;
  if (db().rescue.find((x) => x.userId === u.id && ['searching', 'accepted', 'arrived'].includes(x.status))) throw err('You already have an active rescue request');
  if (!TYPE_NEEDS[b.type]) throw err('Choose what help you need');
  const v = activeVehicle(u); const cls = ['car', '2w', '3w'].includes(b.vehicleClass) ? b.vehicleClass : 'car'; const needs = typeNeeds(b.type, cls);
  const rq = { id: DB.id('rsq'), userId: u.id, type: b.type, vehicleClass: cls, needs, lat: p.lat, lng: p.lng, soc: U.num(b.soc, v?.soc ?? 5), vehicle: v ? `${v.make} ${v.model}` : null, regNo: v?.regNo, note: String(b.note || '').slice(0, 300), preferredHelperId: b.helperId || null, status: 'searching', helperId: null, etaMin: null, fee: null, createdAt: U.nowIso(), timeline: [{ at: U.nowIso(), status: 'searching', text: 'Request sent to nearby helpers' }] };
  db().rescue.unshift(rq);
  const nearby = db().users.filter((x) => x.helper?.enabled && x.id !== u.id && x.helper.lat && U.haversine(p, x.helper) < 15 && x.helper.capabilities.some((c) => needs.includes(c)));
  nearby.forEach((h) => notify(h.id, 'rescue', 'EV owner needs help nearby', `${rq.vehicle || 'An EV'} · ${b.type.replace('_', ' ')} · ${U.round(U.haversine(p, h.helper), 1)} km away`, { rescueId: rq.id }));
  DB.save(); res.json({ request: rescueView(rq), notified: nearby.length });
}));
r.get('/rescue/active', (req, res) => { const rq = db().rescue.find((x) => x.userId === req.user.id && ['searching', 'accepted', 'arrived'].includes(x.status)); res.json({ request: rq ? rescueView(rq) : null }); });
r.get('/rescue/requests/:id', wrap((req, res) => { const rq = db().rescue.find((x) => x.id === req.params.id && (x.userId === req.user.id || x.helperId === req.user.id)); if (!rq) throw err('Request not found', 404); res.json({ request: rescueView(rq) }); }));
r.post('/rescue/requests/:id/cancel', wrap((req, res) => {
  const rq = db().rescue.find((x) => x.id === req.params.id && x.userId === req.user.id); if (!rq) throw err('Request not found', 404);
  if (!['searching', 'accepted'].includes(rq.status)) throw err('This request cannot be cancelled now');
  rq.status = 'cancelled'; rq.timeline.push({ at: U.nowIso(), status: 'cancelled', text: 'Cancelled by you' });
  if (rq.helperId) notify(rq.helperId, 'rescue', 'Rescue cancelled', 'The requester no longer needs help. Thank you!');
  DB.save(); res.json({ request: rescueView(rq) });
}));
r.post('/rescue/requests/:id/complete', wrap((req, res) => {
  const u = req.user; const rq = db().rescue.find((x) => x.id === req.params.id && x.userId === u.id); if (!rq) throw err('Request not found', 404);
  if (rq.status !== 'arrived') throw err('The helper has not reached you yet');
  const helper = db().users.find((x) => x.id === rq.helperId);
  const fee = rq.fee || 199;
  const p = pay(u, fee, req.body.payMethod || 'wallet', 'rescue', rq.id, { ...req.body, note: `EV Rescue Circle · ${helper?.name}` });
  const inv = invoice(u, 'rescue', rq.id, null, [{ label: `Rescue: ${rq.type.replace('_', ' ')} by ${helper?.name}`, amount: U.round(fee / 1.18) }], fee, p);
  if (helper) { helper.wallet = U.round(helper.wallet + fee * 0.85); helper.helper.rescues++; const rt = U.clamp(U.num(req.body.rating, 5), 1, 5); helper.helper.rating = U.round((helper.helper.rating * 20 + rt) / 21, 1); notify(helper.id, 'rescue', 'Rescue completed', `You earned ₹${Math.round(fee * 0.85)}. Thanks for helping!`); }
  rq.status = 'completed'; rq.rating = req.body.rating; rq.timeline.push({ at: U.nowIso(), status: 'completed', text: 'Completed and paid' });
  if (rq.type === 'low_battery') { const v = activeVehicle(u); if (v) v.soc = Math.min(100, (v.soc || 5) + 15); }
  DB.save(); res.json({ request: rescueView(rq), invoice: inv });
}));
// helper side
r.put('/rescue/helper', wrap((req, res) => {
  const u = req.user; const b = req.body; const p = here(req, u);
  const caps = (b.capabilities || u.helper?.capabilities || []).filter((c) => CAP_LABEL[c] && c !== 'van');
  if (b.enabled && !caps.length) throw err('Choose at least one way you can help');
  const v = activeVehicle(u);
  u.helper = { ...(u.helper || {}), enabled: !!b.enabled, capabilities: caps, lat: p.lat, lng: p.lng, vehicle: v ? `${v.make} ${v.model}` : 'Portable kit', rating: u.helper?.rating || 5, rescues: u.helper?.rescues || 0, fee: 199, posAt: Date.now(), sim: false };
  DB.save(); res.json({ helper: u.helper });
}));
r.get('/rescue/incoming', (req, res) => {
  const u = req.user; if (!u.helper?.enabled) return res.json({ requests: [], enabled: false });
  const list = db().rescue.filter((x) => x.userId !== u.id && ((x.status === 'searching' && U.haversine(x, u.helper) < 15 && u.helper.capabilities.some((c) => (x.needs || typeNeeds(x.type, x.vehicleClass || 'car') || []).includes(c))) || (x.helperId === u.id && ['accepted', 'arrived'].includes(x.status))))
    .map((x) => ({ ...rescueView(x), distanceKm: U.round(U.haversine(x, u.helper), 1) }));
  res.json({ requests: list, enabled: true, helper: u.helper });
});
r.post('/rescue/requests/:id/accept', wrap((req, res) => {
  const u = req.user; const rq = db().rescue.find((x) => x.id === req.params.id); if (!rq) throw err('Request not found', 404);
  if (rq.status !== 'searching') throw err('Another helper already accepted this request');
  if (!u.helper?.enabled) throw err('Turn on helper mode first');
  rq.status = 'accepted'; rq.helperId = u.id; rq.fee = u.helper.fee || 199; rq.etaMin = Math.max(3, Math.round(U.haversine(rq, u.helper) / 25 * 60)); rq.timeline.push({ at: U.nowIso(), status: 'accepted', text: `${u.name} is on the way` });
  notify(rq.userId, 'rescue', 'Helper on the way', `${u.name} accepted your request · ETA ${rq.etaMin} min`, { rescueId: rq.id });
  DB.save(); res.json({ request: rescueView(rq) });
}));
r.post('/rescue/requests/:id/arrived', wrap((req, res) => {
  const u = req.user; const rq = db().rescue.find((x) => x.id === req.params.id && x.helperId === u.id); if (!rq) throw err('Request not found', 404);
  rq.status = 'arrived'; rq.timeline.push({ at: U.nowIso(), status: 'arrived', text: 'Helper has arrived' }); u.helper.lat = rq.lat; u.helper.lng = rq.lng;
  notify(rq.userId, 'rescue', 'Helper has arrived', `${u.name} is at your location.`, { rescueId: rq.id });
  DB.save(); res.json({ request: rescueView(rq) });
}));
r.post('/rescue/location', wrap((req, res) => { const u = req.user; if (u.helper) { u.helper.lat = U.num(req.body.lat, u.helper.lat); u.helper.lng = U.num(req.body.lng, u.helper.lng); u.helper.posAt = Date.now(); DB.save(); } res.json({ ok: true }); }));
r.post('/sos', wrap((req, res) => {
  const u = req.user; const p = here(req, u); const v = activeVehicle(u);
  const sos = { id: DB.id('sos'), userId: u.id, lat: p.lat, lng: p.lng, kind: req.body.kind || 'emergency', createdAt: U.nowIso(), contactsNotified: (u.emergencyContacts || []).map((c) => c.name) };
  db().sos.unshift(sos);
  (u.emergencyContacts || []).forEach((c) => A.sendSms(c.phone, `EasyEV SOS: ${u.name} needs help at https://maps.google.com/?q=${p.lat},${p.lng}`).catch(() => {}));
  let rq = db().rescue.find((x) => x.userId === u.id && ['searching', 'accepted', 'arrived'].includes(x.status));
  if (!rq && req.body.dispatchVan) {
    const van = db().users.filter((x) => x.role === 'partner' && x.helper?.enabled).sort((a, b) => U.haversine(p, a.helper) - U.haversine(p, b.helper))[0];
    rq = { id: DB.id('rsq'), userId: u.id, type: 'low_battery', lat: p.lat, lng: p.lng, soc: v?.soc ?? 3, vehicle: v ? `${v.make} ${v.model}` : null, regNo: v?.regNo, note: 'Emergency charging requested via SOS', status: van ? 'accepted' : 'searching', helperId: van?.id || null, fee: 499, etaMin: van ? Math.max(5, Math.round(U.haversine(p, van.helper) / 25 * 60)) : null, emergency: true, createdAt: U.nowIso(), timeline: [{ at: U.nowIso(), status: 'searching', text: 'SOS raised' }].concat(van ? [{ at: U.nowIso(), status: 'accepted', text: `${van.name} dispatched` }] : []) };
    db().rescue.unshift(rq);
  }
  notify(u.id, 'sos', 'SOS sent', `Location shared with ${sos.contactsNotified.length} emergency contact(s)${rq ? ' · emergency charging dispatched' : ''}.`);
  DB.save();
  res.json({ sos, rescue: rq ? rescueView(rq) : null, shareText: `I need help with my EV. My live location: https://maps.google.com/?q=${p.lat},${p.lng}`, helpline: '112' });
}));

// =====================================================================
// COMMUNITY CHARGING (FR16)
// =====================================================================
r.get('/community/chargers', (req, res) => {
  const p = here(req, req.user);
  res.json({ chargers: db().community.filter((c) => c.approved).map((c) => ({ ...c, distanceKm: U.round(U.haversine(p, c) * 1.3, 1) })).sort((a, b) => a.distanceKm - b.distanceKm) });
});
r.get('/community/chargers/:id', wrap((req, res) => {
  const c = db().community.find((x) => x.id === req.params.id); if (!c) throw err('Charger not found', 404);
  const bookings = db().communityBookings.filter((b) => b.chargerId === c.id && b.status === 'confirmed').map((b) => ({ startAt: b.startAt, durationMin: b.durationMin }));
  res.json({ charger: c, booked: bookings });
}));
r.post('/community/chargers', wrap((req, res) => {
  const u = req.user; const b = req.body; const p = here(req, u);
  if (!b.name || String(b.name).length < 4) throw err('Give your charger a name');
  const kw = U.num(b.powerKw); if (![3.3, 7.4, 11, 22].includes(kw)) throw err('Choose charger power');
  const rate = U.num(b.perKwh); if (!(rate >= 5 && rate <= 30)) throw err('Price must be ₹5–₹30 per kWh');
  const c = { id: DB.id('cc'), hostId: u.id, hostName: u.name, name: String(b.name).slice(0, 60), area: String(b.area || 'Chennai').slice(0, 40), lat: U.num(b.lat, p.lat), lng: U.num(b.lng, p.lng), connector: b.connector || 'Type 2', powerKw: kw, perKwh: rate, bookingFee: U.clamp(U.num(b.bookingFee, 0), 0, 100), hours: b.hours || '08:00–20:00', rating: 5, reviewCount: 0, approved: false, solar: !!b.solar, notes: String(b.notes || '').slice(0, 300), createdAt: U.nowIso() };
  db().community.unshift(c); notify(u.id, 'community', 'Listing submitted', `${c.name} will be visible after a quick admin check.`);
  DB.save(); res.json({ charger: c });
}));
r.get('/community/mine', (req, res) => {
  const mine = db().community.filter((c) => c.hostId === req.user.id);
  res.json({ listings: mine, bookingsReceived: db().communityBookings.filter((b) => mine.some((c) => c.id === b.chargerId)), myBookings: db().communityBookings.filter((b) => b.userId === req.user.id).map((b) => ({ ...b, chargerName: db().community.find((c) => c.id === b.chargerId)?.name })) });
});
r.post('/community/chargers/:id/book', wrap((req, res) => {
  const u = req.user; const c = db().community.find((x) => x.id === req.params.id && x.approved); if (!c) throw err('Charger not found', 404);
  if (c.hostId === u.id) throw err('You cannot book your own charger');
  const v = activeVehicle(u); if (!v) throw err('Add a vehicle first');
  if (!v.connectors.includes(c.connector)) throw err(`${v.model} does not support ${c.connector}`);
  const startAt = new Date(req.body.startAt); if (isNaN(startAt) || startAt.getTime() < Date.now() - 5 * 60000) throw err('Choose a future time');
  const dur = U.clamp(Math.round(U.num(req.body.durationMin, 120)), 30, 480);
  if (db().communityBookings.some((b) => b.chargerId === c.id && b.status === 'confirmed' && overlaps(b.startAt, b.durationMin, startAt, dur))) throw err('That time is already booked', 409);
  const power = Math.min(c.powerKw, v.maxAcKw); const need = (v.batteryKwh * (80 - Math.min(v.soc, 79))) / 100 / 0.9;
  const energy = U.round(Math.min(power * (dur / 60), need), 2);
  const total = U.round((energy * c.perKwh + c.bookingFee) * 1.18);
  const id = DB.id('cb');
  const p = pay(u, total, req.body.payMethod, 'community', id, { ...req.body, note: `Community charger · ${c.name}` });
  const bk = { id, chargerId: c.id, userId: u.id, userName: u.name, startAt: startAt.toISOString(), durationMin: dur, energyKwh: energy, total, status: 'confirmed', paymentId: p.id, createdAt: U.nowIso() };
  db().communityBookings.unshift(bk);
  const inv = invoice(u, 'community', id, null, [{ label: `${c.name}: ${energy} kWh × ₹${c.perKwh}`, amount: U.round(energy * c.perKwh) }, { label: 'Host booking fee', amount: c.bookingFee }], total, p);
  notify(u.id, 'community', 'Community charger booked', `${c.name} · ${energy} kWh est. · ₹${total}`);
  notify(c.hostId, 'community', 'New booking for your charger', `${u.name} booked ${c.name}.`);
  DB.save(); res.json({ booking: bk, invoice: inv });
}));

// =====================================================================
// ACTIVITY (FR17), GREEN (FR18), TRIP (FR19)
// =====================================================================
r.get('/activity', wrap((req, res) => {
  const u = req.user; const p = here(req, u); const v = activeVehicle(u); if (!v) throw err('Add a vehicle first');
  const type = req.query.type || 'mall'; const dur = U.clamp(U.num(req.query.durationMin, 90), 15, 600);
  const out = db().stations.filter((s) => s.active && s.amenities.includes(type)).map((st) => {
    const ch = E.bestCharger(st, v); if (!ch) return null;
    const power = E.effectivePower(ch, v); let soc = v.soc; let t = 0;
    while (soc < 100 && t < dur) { t += ((v.batteryKwh * 0.01) / E.powerAt(soc, power, ch.type)) * 60; if (t <= dur) soc++; }
    const est = E.estimate(st, ch, v, v.soc, Math.max(soc, v.soc + 1));
    return { station: stationSummary(st, { ...p, vehicle: v }), charger: ch, socAfter: Math.min(soc, 100), gainPct: Math.min(soc, 100) - v.soc, rangeAddedKm: est.rangeAddedKm, cost: est.total, durationMin: dur };
  }).filter(Boolean).sort((a, b) => a.station.distanceKm - b.station.distanceKm);
  res.json({ type, durationMin: dur, vehicleSoc: v.soc, results: out });
}));
r.get('/green', (req, res) => {
  const u = req.user; const p = here(req, u); const v = activeVehicle(u);
  const list = db().stations.filter((s) => s.active && s.renewable).map((s) => stationSummary(s, { ...p, vehicle: v })).sort((a, b) => a.distanceKm - b.distanceKm);
  const mine = db().sessions.filter((s) => s.userId === u.id && s.status === 'completed');
  const greenKwh = U.round(mine.reduce((a, s) => a + s.energyKwh * (s.renewablePct || 0) / 100, 0), 1); const total = U.round(mine.reduce((a, s) => a + s.energyKwh, 0), 1);
  res.json({ stations: list, myGreenKwh: greenKwh, myTotalKwh: total, greenShare: total ? Math.round(greenKwh / total * 100) : 0, co2AvoidedKg: U.round(greenKwh * 0.71, 1), treesEquivalent: Math.round(greenKwh * 0.71 / 21) });
});
r.get('/places', (req, res) => res.json({ places: db().places }));
r.post('/trips/plan', wrap((req, res) => {
  const u = req.user; const b = req.body; const v = activeVehicle(u, b.vehicleId); if (!v) throw err('Add a vehicle first');
  const resolve = (x) => (x && Number.isFinite(x.lat) ? x : db().places.find((p) => p.name === (x?.name || x)));
  const from = resolve(b.from) || { ...here(req, u), name: 'Current location' }; const to = resolve(b.to);
  if (!to) throw err('Choose a destination');
  if (U.haversine(from, to) < 1) throw err('Start and destination are the same');
  const fc = E.forecast(to.lat, to.lng, 6); const penalty = Math.max(...fc.map((h) => (h.rainMm > 2 ? 7 : 0) + (h.tempC >= 34 ? 6 : h.tempC >= 31 ? 3 : 0)));
  const plan = E.planTrip(db().stations, { from, to, vehicle: v, startSoc: U.num(b.startSoc, v.soc), reservePct: U.clamp(U.num(b.limitPct ?? b.reservePct, 12), 5, 40), limitPct: U.clamp(U.num(b.limitPct, 30), 10, 60), targetPct: U.clamp(U.num(b.targetPct, 80), 60, 100), rangePenaltyPct: b.weatherAware === false ? 0 : penalty });
  res.json({ plan: { ...plan, fromName: from.name, toName: to.name, weatherPenaltyPct: b.weatherAware === false ? 0 : penalty }, vehicle: v });
}));

// =====================================================================
// FAMILY (FR20), PROVIDERS (FR21), ASSISTANT (FR22), RADAR, NOTIFICATIONS
// =====================================================================
function familyView(f) {
  const s = spentFor; const monthStart = s(f.ownerId).monthStart;
  const members = f.members.map((m) => {
    const spent = m.userId ? U.round(db().payments.filter((p) => p.userId === m.userId && p.status === 'success' && p.purpose !== 'topup' && new Date(p.createdAt) >= monthStart).reduce((a, p) => a + p.amount, 0)) : 0;
    const vehicles = m.userId ? db().vehicles.filter((v) => v.userId === m.userId).map((v) => ({ id: v.id, model: v.model, make: v.make, regNo: v.regNo, soc: v.soc, verified: v.verification?.status === 'verified' })) : [];
    const kwh = m.userId ? U.round(db().sessions.filter((x) => x.userId === m.userId && x.status === 'completed' && new Date(x.endedAt) >= monthStart).reduce((a, x) => a + x.energyKwh, 0), 1) : 0;
    return { ...m, spentMonth: spent, energyMonth: kwh, vehicles, limitPct: m.monthlyLimit ? Math.round(spent / m.monthlyLimit * 100) : null };
  });
  return { ...f, members, totalMonth: U.round(members.reduce((a, m) => a + m.spentMonth, 0)), vehicleCount: members.reduce((a, m) => a + m.vehicles.length, 0) };
}
const myFamily = (u) => (u.familyId ? db().families.find((f) => f.id === u.familyId) : null);
r.get('/family', (req, res) => { const f = myFamily(req.user); res.json({ family: f ? familyView(f) : null, isOwner: f ? f.ownerId === req.user.id : false }); });
r.post('/family', wrap((req, res) => {
  const u = req.user; if (myFamily(u)) throw err('You are already in a family account');
  const f = { id: DB.id('fam'), name: String(req.body.name || `${u.name || 'My'} Family`).slice(0, 40), ownerId: u.id, sharedWallet: true, createdAt: U.nowIso(), members: [{ id: DB.id('fm'), userId: u.id, name: u.name, phone: u.phone, role: 'owner', monthlyLimit: 0, status: 'active' }] };
  db().families.push(f); u.familyId = f.id; DB.save(); res.json({ family: familyView(f) });
}));
r.post('/family/members', wrap((req, res) => {
  const u = req.user; const f = myFamily(u); if (!f || f.ownerId !== u.id) throw err('Only the family owner can invite');
  const phone = String(req.body.phone || '').replace(/\D/g, '').slice(-10); if (!/^[6-9]\d{9}$/.test(phone)) throw err('Enter a valid mobile number');
  if (f.members.some((m) => m.phone === phone)) throw err('Already a member');
  if (f.members.length >= 6) throw err('A family can have up to 6 members');
  const existing = db().users.find((x) => x.phone === phone);
  const m = { id: DB.id('fm'), userId: existing?.id || null, name: String(req.body.name || existing?.name || 'Member').slice(0, 40), phone, role: 'member', monthlyLimit: U.clamp(U.num(req.body.monthlyLimit, 0), 0, 50000), status: 'invited' };
  f.members.push(m);
  A.sendSms(phone, `${u.name} invited you to join "${f.name}" on EasyEV.`).catch(() => {});
  if (existing) notify(existing.id, 'family', 'Family invite', `${u.name} invited you to "${f.name}".`, { familyId: f.id });
  DB.save(); res.json({ family: familyView(f) });
}));
r.put('/family/members/:mid', wrap((req, res) => {
  const u = req.user; const f = myFamily(u); if (!f || f.ownerId !== u.id) throw err('Only the family owner can edit members');
  const m = f.members.find((x) => x.id === req.params.mid); if (!m) throw err('Member not found', 404);
  if (req.body.monthlyLimit !== undefined) m.monthlyLimit = U.clamp(U.num(req.body.monthlyLimit, 0), 0, 50000);
  if (req.body.status === 'active' && m.status === 'invited') m.status = 'active';
  DB.save(); res.json({ family: familyView(f) });
}));
r.delete('/family/members/:mid', wrap((req, res) => {
  const u = req.user; const f = myFamily(u); if (!f || f.ownerId !== u.id) throw err('Only the family owner can remove members');
  const m = f.members.find((x) => x.id === req.params.mid); if (!m) throw err('Member not found', 404); if (m.role === 'owner') throw err('The owner cannot be removed');
  f.members = f.members.filter((x) => x !== m); if (m.userId) { const mu = db().users.find((x) => x.id === m.userId); if (mu && mu.familyId === f.id) mu.familyId = null; }
  DB.save(); res.json({ family: familyView(f) });
}));
r.put('/family', wrap((req, res) => { const u = req.user; const f = myFamily(u); if (!f || f.ownerId !== u.id) throw err('Only the owner can change settings'); if (req.body.sharedWallet !== undefined) f.sharedWallet = !!req.body.sharedWallet; if (req.body.name) f.name = String(req.body.name).slice(0, 40); DB.save(); res.json({ family: familyView(f) }); }));

r.get('/providers', (req, res) => res.json({ providers: db().providers.map((p) => ({ ...p, linked: (req.user.linkedProviders || []).includes(p.id), stations: db().stations.filter((s) => s.provider === p.id).length, chargers: db().stations.filter((s) => s.provider === p.id).reduce((a, s) => a + s.chargers.length, 0), avgDcRate: U.round(avg(db().stations.filter((s) => s.provider === p.id).map((s) => s.tariff.perKwhDc)), 1), avgAcRate: U.round(avg(db().stations.filter((s) => s.provider === p.id).map((s) => s.tariff.perKwhAc)), 1) })) }));
const avg = (a) => (a.length ? a.reduce((x, y) => x + y, 0) / a.length : 0);
r.post('/providers/:id/link', wrap((req, res) => {
  const p = db().providers.find((x) => x.id === req.params.id); if (!p) throw err('Provider not found', 404);
  const set = new Set(req.user.linkedProviders || []); if (req.body.link === false) set.delete(p.id); else set.add(p.id);
  req.user.linkedProviders = [...set]; DB.save(); res.json({ linkedProviders: req.user.linkedProviders });
}));

r.post('/assistant', wrap((req, res) => {
  const u = req.user; const p = here(req, u);
  const out = assistant.reply({ db: db(), user: u, vehicle: activeVehicle(u), lat: p.lat, lng: p.lng, stationSummary, budgetInfo }, req.body.message);
  res.json({ ...out, at: U.nowIso() });
}));

r.get('/radar', wrap((req, res) => {
  const u = req.user; const v = activeVehicle(u); const p = here(req, u);
  const heading = req.query.heading != null && req.query.heading !== '' ? U.num(req.query.heading) : null;
  res.json(E.radar(db().stations, { ...p, heading, vehicle: v, soc: U.num(req.query.soc, v?.soc ?? 50), radiusKm: U.num(req.query.radius, 6), limitPct: U.num(req.query.limit, 25) }));
}));
r.get('/radar/demo-route', (req, res) => res.json({ name: 'Guindy → OMR → Siruseri (demo drive)', points: E.DEMO_DRIVE }));

r.get('/notifications', (req, res) => res.json({ notifications: db().notifications.filter((n) => n.userId === req.user.id).slice(0, 80) }));
r.post('/notifications/read', (req, res) => { db().notifications.filter((n) => n.userId === req.user.id && (!req.body.ids || req.body.ids.includes(n.id))).forEach((n) => (n.read = true)); DB.save(); res.json({ ok: true }); });

// C2C Battery Swap Circle (2/3-wheeler removable packs)
require('./swap')(r, { pay, invoice, notify, err, wrap });

module.exports = { router: r, stationSummary, progress, notify, rescueView, budgetInfo, openFaultsBy, sessionView, bookingView };
