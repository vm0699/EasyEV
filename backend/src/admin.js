// Web admin dashboard API (/api/admin/*)
const express = require('express');
const DB = require('./db');
const A = require('./auth');
const U = require('./util');
const E = require('./engine');
const seed = require('./seed');

module.exports = function adminRouter({ stationSummary, progress, notify, rescueView, sessionView, bookingView }) {
  const r = express.Router();
  const db = () => DB.get();
  const fail = (res, code, msg) => res.status(code).json({ error: msg });

  r.post('/login', (req, res) => {
    const token = A.adminLogin(req.body.username, req.body.password);
    if (!token) return fail(res, 401, 'Wrong username or password');
    res.json({ token, name: req.body.username });
  });
  r.use(A.requireAdmin);

  const userName = (id) => db().users.find((u) => u.id === id)?.name || '—';
  const stName = (id) => db().stations.find((s) => s.id === id)?.name || '—';

  r.get('/overview', (req, res) => {
    const d = db(); const chargers = d.stations.flatMap((s) => s.chargers);
    const byStatus = {}; chargers.forEach((c) => (byStatus[c.status] = (byStatus[c.status] || 0) + 1));
    const revenue = []; for (let i = 13; i >= 0; i--) { const from = new Date(); from.setHours(0, 0, 0, 0); from.setDate(from.getDate() - i); const to = new Date(from.getTime() + 86400000); revenue.push({ day: from.toISOString().slice(5, 10), amount: U.round(d.payments.filter((p) => p.status === 'success' && p.purpose !== 'topup' && new Date(p.createdAt) >= from && new Date(p.createdAt) < to).reduce((a, p) => a + p.amount, 0)) }); }
    const today = new Date(); today.setHours(0, 0, 0, 0);
    res.json({
      users: d.users.filter((u) => u.role !== 'partner').length, vehicles: d.vehicles.length, pendingVerifications: d.vehicles.filter((v) => v.verification?.status === 'pending').length,
      stations: d.stations.length, chargers: chargers.length, chargerStatus: byStatus, activeSessions: d.sessions.filter((s) => s.status === 'charging').length,
      upcomingBookings: d.bookings.filter((b) => b.status === 'confirmed').length, bookingsToday: d.bookings.filter((b) => new Date(b.createdAt) >= today).length,
      revenueTotal: U.round(d.payments.filter((p) => p.status === 'success' && p.purpose !== 'topup').reduce((a, p) => a + p.amount, 0)), revenue14d: revenue,
      energyTotal: U.round(d.sessions.filter((s) => s.status === 'completed').reduce((a, s) => a + s.energyKwh, 0), 1),
      openFaults: d.faults.filter((f) => f.status !== 'resolved').length, activeRescues: d.rescue.filter((x) => ['searching', 'accepted', 'arrived'].includes(x.status)).length,
      helpers: d.users.filter((u) => u.helper?.enabled).length, communityPending: d.community.filter((c) => !c.approved).length, seededAt: d.seededAt,
    });
  });

  r.get('/users', (req, res) => res.json({ users: db().users.map((u) => ({ id: u.id, name: u.name, phone: u.phone, email: u.email, role: u.role, status: u.status, wallet: u.wallet, vehicles: db().vehicles.filter((v) => v.userId === u.id).length, sessions: db().sessions.filter((s) => s.userId === u.id).length, helper: !!u.helper?.enabled, authProvider: u.authProvider, createdAt: u.createdAt })) }));
  r.put('/users/:id', (req, res) => {
    const u = db().users.find((x) => x.id === req.params.id); if (!u) return fail(res, 404, 'User not found');
    if (['active', 'blocked'].includes(req.body.status)) u.status = req.body.status;
    if (req.body.walletCredit) { const amt = U.num(req.body.walletCredit); u.wallet = U.round(u.wallet + amt); db().walletTxns.unshift({ id: DB.id('wt'), userId: u.id, type: 'credit', amount: amt, note: 'Credit by EasyEV support', createdAt: U.nowIso() }); notify(u.id, 'wallet', 'Wallet credited', `₹${amt} added by EasyEV support.`); }
    DB.save(); res.json({ ok: true });
  });

  r.get('/verifications', (req, res) => {
    const st = req.query.status || 'pending';
    res.json({ vehicles: db().vehicles.filter((v) => (st === 'all' ? v.verification?.status !== 'not_submitted' : v.verification?.status === st)).map((v) => ({ ...v, owner: userName(v.userId), ownerPhone: db().users.find((u) => u.id === v.userId)?.phone })) });
  });
  r.post('/verifications/:vehicleId', (req, res) => {
    const v = db().vehicles.find((x) => x.id === req.params.vehicleId); if (!v || !v.verification) return fail(res, 404, 'Vehicle not found');
    const ok = req.body.decision === 'approve';
    v.verification.status = ok ? 'verified' : 'rejected'; v.verification.reviewedAt = U.nowIso(); v.verification.note = req.body.note || null;
    notify(v.userId, 'vehicle', ok ? 'Vehicle verified ✔' : 'Verification rejected', ok ? `${v.nickname} (${v.regNo}) is now verified.` : `Reason: ${req.body.note || 'Document unclear'}. Please resubmit.`);
    DB.save(); res.json({ ok: true });
  });

  r.get('/stations', (req, res) => res.json({ stations: db().stations.map((s) => stationSummary(s, {})), providers: db().providers }));
  r.put('/stations/:id', (req, res) => {
    const s = db().stations.find((x) => x.id === req.params.id); if (!s) return fail(res, 404, 'Station not found');
    const t = req.body.tariff || {};
    ['perKwhDc', 'perKwhAc', 'serviceFee', 'parkingFee', 'offPeakDiscountPct', 'idleFeePerMin'].forEach((k) => { if (t[k] !== undefined && t[k] !== '') s.tariff[k] = U.num(t[k], s.tariff[k]); });
    if (req.body.active !== undefined) s.active = !!req.body.active;
    if (req.body.name) s.name = String(req.body.name);
    DB.save(); res.json({ station: stationSummary(s, {}) });
  });
  r.put('/stations/:id/chargers/:cid', (req, res) => {
    const s = db().stations.find((x) => x.id === req.params.id); const c = s?.chargers.find((x) => x.id === req.params.cid); if (!c) return fail(res, 404, 'Charger not found');
    if (!['available', 'occupied', 'reserved', 'faulty'].includes(req.body.status)) return fail(res, 400, 'Bad status');
    c.status = req.body.status; c.statusSource = req.body.lock ? 'admin' : 'operator';
    DB.save(); res.json({ ok: true });
  });
  r.post('/stations', (req, res) => {
    const b = req.body; if (!b.name || !Number.isFinite(+b.lat) || !Number.isFinite(+b.lng)) return fail(res, 400, 'Name, lat and lng are required');
    const id = 'st_' + String(db().stations.length + 1).padStart(3, '0') + Math.random().toString(36).slice(2, 4);
    const n = U.clamp(U.num(b.chargers, 2), 1, 10); const kw = U.num(b.powerKw, 60); const dc = kw > 22;
    const s = { id, name: b.name, area: b.area || 'Chennai', lat: +b.lat, lng: +b.lng, kind: 'city', address: `${b.name}, ${b.area || 'Chennai'}`, provider: b.provider || 'zapgrid', chargers: Array.from({ length: n }, (_, i) => ({ id: `${id}_c${i + 1}`, label: `C${i + 1}`, connector: dc ? 'CCS2' : 'Type 2', type: dc ? 'DC' : 'AC', powerKw: kw, status: 'available', statusSource: 'operator' })), tariff: { perKwhDc: U.num(b.perKwhDc, 20), perKwhAc: U.num(b.perKwhAc, 14), serviceFee: 0, idleFeePerMin: 2, parkingFee: 0, offPeakDiscountPct: 0 }, amenities: ['restroom'], primaryAmenity: 'restaurant', covered: false, renewable: b.solarPct ? { solarPct: U.num(b.solarPct), source: 'Rooftop solar' } : null, reliability: { uptime30d: 99, faults30d: 0, successRate: 98 }, rating: 4.5, reviewCount: 0, queue: 0, avgSessionMin: 40, openHours: '24x7', phone: '', active: true, createdAt: U.nowIso() };
    db().stations.push(s); DB.save(); res.json({ station: stationSummary(s, {}) });
  });

  r.get('/bookings', (req, res) => res.json({ bookings: db().bookings.slice(0, 300).map((b) => ({ ...bookingView(b), userName: userName(b.userId) })) }));
  r.post('/bookings/:id/cancel', (req, res) => {
    const b = db().bookings.find((x) => x.id === req.params.id); if (!b || b.status !== 'confirmed') return fail(res, 400, 'Booking cannot be cancelled');
    b.status = 'cancelled'; b.history.push({ at: U.nowIso(), action: 'cancelled_by_operator' });
    const u = db().users.find((x) => x.id === b.userId); if (u) { u.wallet = U.round(u.wallet + b.reservationFee); db().walletTxns.unshift({ id: DB.id('wt'), userId: u.id, type: 'credit', amount: b.reservationFee, note: `Refund: booking ${b.code} cancelled by operator`, createdAt: U.nowIso() }); notify(u.id, 'booking', 'Booking cancelled by operator', `Sorry! ₹${b.reservationFee} refunded to your wallet.`); }
    DB.save(); res.json({ ok: true });
  });
  r.get('/sessions', (req, res) => res.json({ sessions: db().sessions.slice(0, 300).map((s) => ({ ...sessionView(s), userName: userName(s.userId) })) }));
  r.get('/payments', (req, res) => res.json({ payments: db().payments.slice(0, 400).map((p) => ({ ...p, userName: userName(p.userId) })), invoices: db().invoices.slice(0, 400).map((i) => ({ ...i, userName: userName(i.userId), stationName: stName(i.stationId) })) }));
  r.get('/faults', (req, res) => res.json({ faults: db().faults.map((f) => ({ ...f, stationName: stName(f.stationId), userName: userName(f.userId) })) }));
  r.put('/faults/:id', (req, res) => {
    const f = db().faults.find((x) => x.id === req.params.id); if (!f) return fail(res, 404, 'Fault not found');
    if (!['open', 'in_progress', 'resolved'].includes(req.body.status)) return fail(res, 400, 'Bad status');
    f.status = req.body.status; f.updatedAt = U.nowIso();
    if (f.status === 'resolved') { const s = db().stations.find((x) => x.id === f.stationId); const c = s?.chargers.find((x) => x.id === f.chargerId); if (c && c.status === 'faulty') { c.status = 'available'; c.statusSource = 'operator'; } if (f.userId) notify(f.userId, 'fault', 'Issue resolved', `The fault you reported at ${s?.name} has been fixed. Thank you!`); }
    DB.save(); res.json({ ok: true });
  });
  r.get('/rescue', (req, res) => res.json({ requests: db().rescue.map((x) => ({ ...rescueView(x), userName: userName(x.userId) })), helpers: db().users.filter((u) => u.helper?.enabled).map((u) => ({ id: u.id, name: u.name, phone: u.phone, role: u.role, ...u.helper })), sos: db().sos.map((s) => ({ ...s, userName: userName(s.userId) })) }));
  r.get('/community', (req, res) => res.json({ chargers: db().community, bookings: db().communityBookings }));
  r.get('/swap', (req, res) => {
    const d = db(); const model = (id) => d.swapModels.find((m) => m.id === id)?.name || id;
    res.json({
      packs: d.swapPacks.map((p) => ({ ...p, modelName: model(p.model) })),
      requests: d.swapRequests.map((q) => ({ ...q, modelName: model(q.model), requesterName: d.users.find((u) => u.id === q.userId)?.name, ownerName: d.swapPacks.find((p) => p.id === q.packId)?.ownerName })),
    });
  });
  r.put('/swap/packs/:id', (req, res) => {
    const p = db().swapPacks.find((x) => x.id === req.params.id); if (!p) return fail(res, 404, 'Not found');
    p.available = !!req.body.available; DB.save(); res.json({ ok: true });
  });
  r.put('/community/:id', (req, res) => {
    const c = db().community.find((x) => x.id === req.params.id); if (!c) return fail(res, 404, 'Not found');
    c.approved = !!req.body.approved; if (c.hostId) notify(c.hostId, 'community', c.approved ? 'Listing approved' : 'Listing hidden', `${c.name} is ${c.approved ? 'now live' : 'not visible'} on EasyEV.`);
    DB.save(); res.json({ ok: true });
  });
  r.post('/broadcast', (req, res) => {
    const { title, body } = req.body; if (!title || !body) return fail(res, 400, 'Title and message are required');
    db().users.forEach((u) => notify(u.id, 'system', String(title).slice(0, 80), String(body).slice(0, 300))); DB.save();
    res.json({ sent: db().users.length });
  });
  r.get('/reports', (req, res) => {
    const d = db(); const done = d.sessions.filter((s) => s.status === 'completed');
    const byProvider = {}; done.forEach((s) => { const st = d.stations.find((x) => x.id === s.stationId); const p = d.providers.find((x) => x.id === st?.provider)?.name || 'Other'; byProvider[p] = byProvider[p] || { provider: p, sessions: 0, energy: 0, revenue: 0 }; byProvider[p].sessions++; byProvider[p].energy = U.round(byProvider[p].energy + s.energyKwh, 1); byProvider[p].revenue = U.round(byProvider[p].revenue + s.total); });
    const byStation = {}; done.forEach((s) => { byStation[s.stationId] = byStation[s.stationId] || { station: stName(s.stationId), sessions: 0, energy: 0, revenue: 0 }; byStation[s.stationId].sessions++; byStation[s.stationId].energy = U.round(byStation[s.stationId].energy + s.energyKwh, 1); byStation[s.stationId].revenue = U.round(byStation[s.stationId].revenue + s.total); });
    const rel = d.stations.map((s) => ({ station: s.name, score: E.reliability(s).score })).sort((a, b) => a.score - b.score).slice(0, 8);
    res.json({ byProvider: Object.values(byProvider), topStations: Object.values(byStation).sort((a, b) => b.revenue - a.revenue).slice(0, 10), lowestReliability: rel, avgSessionKwh: done.length ? U.round(done.reduce((a, s) => a + s.energyKwh, 0) / done.length, 1) : 0, dcShare: done.length ? Math.round(done.filter((s) => s.chargerType === 'DC').length / done.length * 100) : 0 });
  });
  r.get('/system', (req, res) => res.json({ dataFile: DB.FILE, seededAt: db().seededAt, demoSpeed: Number(process.env.DEMO_SPEED || 60), env: { SMS_PROVIDER: process.env.SMS_PROVIDER || 'console', SHOW_DEV_OTP: process.env.SHOW_DEV_OTP || 'true', MAPBOX_TOKEN: process.env.MAPBOX_TOKEN ? 'set' : 'not set', PAYMENT_GATEWAY: process.env.PAYMENT_GATEWAY || 'simulated', NODE_ENV: process.env.NODE_ENV || 'development' }, uptimeSec: Math.round(process.uptime()) }));
  r.post('/reset', (req, res) => { DB.reset(seed); res.json({ ok: true, seededAt: DB.get().seededAt }); });
  return r;
};
